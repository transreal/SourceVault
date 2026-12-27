# 調査メモ: グラフと合わせた検索の順位付け・日本語の混在・権限の段ごとの索引

- 作成日: 2026-12-26
- 調べ方: WebSearch 17 回 (うち 1 回は内部で 2 本の検索が走ったので、上限の勘定では 18 本として扱う) と、一次情報 (arXiv の abstract / 本文、公式文書、モデルカード) の WebFetch。
- 印の意味: 【確】= 今回の検索結果か取得したページで確かめた。【記】= 記憶だけ (今回は確かめていない)。【未】= 確かめようとして確かめられなかった。
- 数値のうち「見積もり」と書いたものは計算上の目安で、実測ではない。

---

## 1. 要点

1. **検索の流れは 4 段にする**: 候補 (自前 BM25 ∪ bge-m3 dense ∪ 決定的なリンク) → 融合 (初めは RRF k=60、評価用の問いが 50 件ほど貯まったら重み 1 個の凸結合に替える) → グラフでの展開 (Personalized PageRank、再開確率 0.5) → 再順位付け (ローカルの cross-encoder、上位 50〜100 件) → 種類ごとの枠と MMR。HippoRAG 2・Bruch ら・Contextual Retrieval の結果がこの組み合わせを支える【確】。
2. **グラフの使い方は PPR が合う**。検索のときに LLM を呼ばず、疎行列とベクトルの積だけで済み、辺が増えても作り直しが要らない。同じ計算で「現在地」(フォーカス集合を種にした分布) も出せる。GraphRAG の community summary を前もって全部作る方式は、費用と「段ごとの作り直し」の両方で合わない。要約は LazyGraphRAG のように問いが来てから予算つきで作る【確】。
3. **日本語は文字 n-gram の BM25 を続けてよい**。dense が意味の近さを受け持つので、BM25 の役目は「固有名・識別子・珍しい語の一致」で、辞書の要らない n-gram はこの役目に合う。文字 n-gram と形態素解析の BM25 を検索の精度でじかに比べた公開の結果は見つからなかった【未】。手元のデータで測って決める。
4. **埋め込みは bge-m3 の dense を共通の 1 本にする**。日英をまたぐ検索と 8192 トークンを 1 つのモデルで扱える【確】。日本語だけの精度は ruri-v3-310m が JMTEB 平均 77.24・Retrieval 81.89 で multilingual-e5-large (71.65 / 70.98) より高い【確】が、日英をまたぐ性能は確かめられていない【未】。再順位付けは ruri-v3-reranker-310m (JQaRA nDCG@10 86.9、bge-reranker-v2-m3 は 67.3)【確】を日本語の候補に使う案を測る。
5. **権限は「先に絞る」だけが安全**。取ってから落とす方式では 86.1% の問いで権限外の文脈がモデルの入力に入り、答えへの漏れは 29.5〜41.3% だった (TrustNLP 2026)【確】。今回は段ごとに索引のファイルを分け、低い段の検索では高い段のファイルを開かない (復号もしない)。
6. **派生物は元と同じ段**。埋め込みは 32 トークンの文の 92% を一字一句復元できる (Vec2Text)【確】ので平文と同じに扱う。要約・抽出した語・辺・クラスタ・配置座標・キャッシュ・検索語の記録も、入力のうち最も高い段を受け継ぐ。
7. **段をまたぐ辺は高い方の段にだけ置く**。低い段には端点の ID も件数も残さない。辺を消して公開したグラフから、形だけで隠した辺の最大 74% を当てられる (PSD 2026)【確】ので、低い段のグラフの形・統計・配置が高い段のデータで変わらないこと (非干渉) を試験で確かめる。
8. **近似最近傍 (HNSW) は要らない**。30 万 × 1024 次元の総当たりは 1 問い合わせ 0.05〜0.2 秒の見積もり。絞り込みつきの HNSW は recall が大きく落ちることがあり (1% の絞り込みで 0.1%)【確】、総当たりならこの問題が無い。
9. **暗号化したまま検索する方式 (searchable encryption) は 1 人用では釣り合わない**。段のファイルごと暗号化し、所有者の認証のあとメモリに復号すれば足りる。

---

## 2. 主な方式・システム・論文の一覧

### 2.1 ハイブリッド検索・融合・再順位付け

| 名前 | 年 | 出典 | 何をするか | 長所 | 短所 | 規模・計算量の目安 |
|---|---|---|---|---|---|---|
| BGE M3-Embedding | 2024 | https://arxiv.org/abs/2402.03216 【確】 | 1 つのモデルで dense ([CLS])・sparse (トークンの重み)・multi-vector (ColBERT 型) を出す。100 言語超、8192 トークン、言語をまたぐ検索 | 日英混在を 1 本で扱える。ローカルで動く | sparse と multi-vector は FlagEmbedding で動かさないと出ない【記】 | dense 1024 次元【記】。multi-vector は 1 段落あたりトークン数 × 1024 次元で、保管は現実的でない |
| Reciprocal Rank Fusion | 2009 | http://cormack.uwaterloo.ca/cormacksigir09-rrf.pdf (取得したが本文は機械で読めず。内容は Bruch らの記述で間接に確認) | 順位だけで融合: Σ 1/(k+rank)、k=60 | 学習データ不要、スコアの尺度が違っても使える | スコアの大きさを捨てる。k と重みに実は敏感 | O(候補数) |
| An Analysis of Fusion Functions for Hybrid Retrieval (Bruch, Gai, Ingber) | 2022 (ACM TOIS) | https://arxiv.org/abs/2210.11934 【確】 | RRF と凸結合 (CC) を比べる | CC は正規化の選び方に鈍感で、少数の例で重み 1 個を合わせれば RRF より良い。領域外でも良い | 重みを合わせる例が要る。著者はベクトル DB の会社 | 重み 1 個 |
| ColBERT | 2020 (SIGIR) | https://arxiv.org/abs/2004.12832 【確】 | 問いと文書を別々に符号化し、トークンどうしの照合を後で行う (late interaction) | 文書側を前計算できる | 保管が大きい | トークン数 × 次元 |
| Jina-ColBERT-v2 | 2024 | https://arxiv.org/abs/2408.16672 【確】 | 多言語の late interaction。次元を縮められる【記】 | 多言語 | 日本語の数値は abstract に無い【未】 | — |
| JaColBERTv2.5 | 2024 (自然言語処理 32(1), 2025) | https://arxiv.org/abs/2407.20750 【確】 | 日本語の multi-vector。1.1 億パラメータ。平均 0.754、MIRACL で BGE-M3 を上回る。教師は BGE-Reranker-M3 が最良 | 小さい・日本語に強い | 日本語専用。保管が大きい | 110M |
| bge-reranker-v2-m3 | 2024 | https://huggingface.co/BAAI/bge-reranker-v2-m3 【確】 | 多言語の cross-encoder (0.6B、bge-m3 が土台、Apache-2.0) | 日英混在の再順位付け | 例は max_length 512 | 1 組ごとに推論 |
| ruri-v3-reranker-310m | 2025 | https://huggingface.co/cl-nagoya/ruri-v3-reranker-310m 【確】 | 日本語の cross-encoder (ModernBERT-Ja、8192 トークン、Apache-2.0)。JQaRA 86.9 / JaCWIR 95.4 / MIRACL R@30 97.3 | 日本語で bge-reranker-v2-m3 (67.3 / 93.4 / 94.9) を上回る | 英語・日英またぎは不明【未】。llama.cpp で動くか不明【未】 | 315M |
| Contextual Retrieval | 2024 | https://www.anthropic.com/news/contextual-retrieval 【確】 | 各チャンクに「文書の中での位置づけ」50〜100 トークンを前置きしてから埋め込みと BM25 の両方に入れる | 上位 20 件の取りこぼし 5.7% → 3.7% (埋め込みだけ) → 2.9% (+BM25) → 1.9% (+再順位付け、150 件 → 20 件) | 前置きを LLM で作る費用。高い段はローカル LLM でしか作れない | 文書 100 万トークンあたり 1.02 ドル (同記事の前提) |

### 2.2 日本語の埋め込みとトークン化

| 名前 | 年 | 出典 | 内容 |
|---|---|---|---|
| JMTEB / JMTEB-lite | 2024〜2026 | https://github.com/sbintuitions/JMTEB 【確】、https://aclanthology.org/2026.lrec-1.588/ (検索結果のみ) | 日本語の埋め込みの評価。検索は 11 データセット (JAQKET・Mr.TyDi・JaGovFaqs・NLP Journal 4 種・JaCWIR・MIRACL・Mintaka・MLDR)。順位表は MTEB の Leaderboard (https://huggingface.co/spaces/mteb/leaderboard) へ移った |
| Ruri / Ruri v3 | 2024〜2025 | https://arxiv.org/abs/2409.07737 【確】、https://huggingface.co/cl-nagoya/ruri-v3-310m 【確】 | 日本語の汎用埋め込み。v3-310m は 768 次元・8192 トークン・Apache-2.0。接頭辞は「検索クエリ: 」「検索文書: 」「トピック: 」と無しの 4 通り |
| multilingual-e5 | 2024 | (URL は確かめていない)【記】 | 多言語。JMTEB では large が平均 71.65・Retrieval 70.98 (ruri のカードの表)【確】 |
| jina-embeddings-v3 | 2024 | https://huggingface.co/jinaai/jina-embeddings-v3 (取得は容量超過で失敗) | 仕事ごとの LoRA・8192 トークン・次元を縮められる・ライセンスは CC BY-NC【記】。JMTEB の数値は確かめられず【未】 |
| Better Than Whitespace (Ogundepo, Zhang, Lin) | 2022 | https://arxiv.org/abs/2210.05481 【確】 | BM25 のトークン化に WordPiece を使うと空白区切りより良く、言語専用のトークナイザと**併用するとさらに良いことが多い** (Mr. TyDi の 11 言語) |
| 日本語トークナイザの比較 (分類の仕事) | 2024 | https://arxiv.org/abs/2412.17361 【確】 | MeCab・Sudachi・SentencePiece を感情分類で比べた。検索の比較ではない |
| 日本語トークナイザと下流の仕事 | 2023 | https://arxiv.org/abs/2306.09572 (検索結果のみ) | 事前学習モデルのトークナイザの比較。BM25 の比較ではない |
| Vaporetto | 2024 | https://arxiv.org/pdf/2406.17185 (検索結果のみ) | 速い日本語の分かち書き (MeCab の 6.8 倍、sudachi.rs の 7.1 倍と報告)。速度の話で、検索の精度ではない |

JMTEB の主な数値 (ruri-v3-310m のモデルカードの表、著者の自己申告)【確】:

| モデル | パラメータ | 平均 | Retrieval |
|---|---|---|---|
| Ruri-v3-310m | 315M | 77.24 | 81.89 |
| Ruri-v3-130m | 132M | 76.55 | 81.89 |
| Ruri-v3-30m | 37M | 74.51 | 78.08 |
| PLaMo-Embedding-1B | 1.05B | 76.10 | 79.94 |
| sarashina-embedding-v1-1b | 1.22B | 75.50 | 77.61 |
| OpenAI text-embedding-3-large | — | 73.97 | 74.48 |
| multilingual-e5-large | 560M | 71.65 | 70.98 |

bge-m3 と jina-embeddings-v3 はこの表に無く、JMTEB での数値は今回確かめられなかった【未】。

### 2.3 グラフを使った順位付け

| 名前 | 年 | 出典 | 何をするか | 長所 | 短所 | 規模・費用 |
|---|---|---|---|---|---|---|
| HippoRAG | 2024 (NeurIPS) | https://arxiv.org/abs/2405.14831 【確】 | LLM で抜いた三つ組のグラフの上で PPR。1 回の検索で multi-hop | IRCoT より 10〜30 倍安く 6〜13 倍速い | 三つ組の抽出が要る | — |
| HippoRAG 2 | 2025 (ICML) | https://arxiv.org/abs/2502.14802 【確】、https://proceedings.mlr.press/v267/gutierrez25a.html | 句ノードと段落ノードを同じグラフに入れる。問いに近い三つ組 上位 5 件を LLM で絞り、句ノード + **全段落ノード** を種にして PPR。段落ノードの重み係数 0.05、damping 0.5、同義の辺は類似度 0.8 以上 | 埋め込みだけ (NV-Embed-v2) より QA の F1 平均 57.0 → 59.8、2Wiki の recall@5 で +13.9 | 索引づくりが重い (MuSiQue 1.17 万段落で入力 920 万トークン・99.5 分)。問い合わせ 1.2 秒・GPU 9.9 GB。誤りの 26% は絞り込みで手がかりの句が残らないため | 評価は 4 千〜2.3 万段落 |
| GraphRAG | 2024 | https://arxiv.org/abs/2404.16130 【確】 | 実体のグラフ → コミュニティ → 要約を前もって作り、全体についての問いに map-reduce で答える | 「全体の主題は」に答えられる | 索引の費用が大きい。評価は 100 万トークン級 | — |
| GraphRAG local search | 2024 | https://microsoft.github.io/graphrag/query/local_search/ 【確】 | 問いに近い実体を入口にし、結び付いたテキスト・コミュニティの報告・実体・関係を種類ごとに順位付けして、決まった大きさの文脈に詰める | 種類ごとの枠で文脈を作る実例 | 順位付けの式は文書に無い | — |
| DRIFT search | 2024 | https://microsoft.com/en-us/research/blog/introducing-drift-search-combining-global-and-local-search-methods-to-improve-quality-and-efficiency (検索結果のみ) | 上位のコミュニティの報告で仮の答えと追加の問いを作り、local search で掘る | 網羅性で local search に 78% 勝つ (自社評価、LLM 判定) | 要約の前計算が前提 | — |
| LazyGraphRAG | 2024 | https://www.microsoft.com/en-us/research/blog/lazygraphrag-setting-a-new-standard-for-quality-and-cost/ 【確】 | 索引では LLM を使わない (名詞句の共起 + コミュニティ)。問いが来てから、関連の判定を予算 (100 / 500 / 1500 回) の中で行い、主張を抜いてまとめる | 索引の費用がベクトル RAG と同じ (GraphRAG の 0.1%) | 問い合わせのたびに LLM の費用 | — |
| G-Retriever | 2024 (NeurIPS) | https://arxiv.org/abs/2402.07630 【確】 | 部分グラフの抽出を Prize-Collecting Steiner Tree として解く | 連結した説明できる部分グラフが取れる | GNN + soft prompt の学習が前提。PCST はノードの属性しか見ないとの後続の指摘 | — |
| Graph RAG のサーベイ (Peng ら) | 2024 | https://arxiv.org/abs/2408.08921 【確】 | 索引 → 検索 → 生成の 3 段で整理 | 全体の地図 | — | — |
| GraphRAG のサーベイ (Han ら / Zhu ら) | 2025 | https://arxiv.org/pdf/2501.00309、https://arxiv.org/html/2504.10499 (検索結果のみ) | 問いの処理・検索器・整理器・生成器の枠組み / 200 本超の整理 | — | — | — |
| Sufficient Context | 2024〜2025 | https://arxiv.org/abs/2411.06037 【確】 | 文脈が「答えるのに十分か」を判定。強いモデルは不十分でも棄権せず誤答しがち。選択的生成で正答の割合 +2〜10% | 打ち切りの判定の根拠 | — | — |
| Stop-RAG / HALT | 2025 / 2026 | https://arxiv.org/abs/2510.14337 【確】、https://arxiv.org/abs/2608.02009 【確】 | 反復検索をいつ止めるか。HALT は「必要な主張ごとに証拠があるか」で止める (全体として十分か、ではない) | 余計な検索を減らす | QA の評価が中心 | — |

### 2.4 種類の違う対象の混ぜ方

| 名前 | 年 | 出典 | 内容 |
|---|---|---|---|
| Federated Search (Shokouhi & Si) | 2011 | https://khoury.northeastern.edu/home/vip/teach/IRcourse/IR_surveys/FnTIR_2011.pdf (検索結果のみ) | 資源の記述・資源の選択・結果の併合の 3 課題 |
| Federated Search for Heterogeneous Environments (Arguello) | 2011 | https://www.lti.cs.cmu.edu/people/alumni/alumni-thesis/arguello-jaime-thesis.pdf (検索結果のみ) | 種類が違うと併合をスコアの正規化としては解けない。ブロック単位の順位付け (block ranking) に言い直す |
| TREC FedWeb | 2013〜2014 | https://www.pure.ed.ac.uk/ws/files/33402092/overview_federated.pdf (検索結果のみ) | 結果の併合と vertical selection |
| MMR (Carbonell & Goldstein) / xQuAD (Santos ら) | 1998 / 2010 | 【記】 | 関連度と既に選んだものとの重なりの釣り合い / 側面ごとの被覆 |

### 2.5 権限・機密度つきの検索と派生物からの漏洩

| 名前 | 年 | 出典 | 内容 |
|---|---|---|---|
| Authorization-First Retrieval | 2026 (TrustNLP) | https://aclanthology.org/2026.trustnlp-main.15/ 【確】 | 取ってから落とす方式は 86.1% の問いで権限外の文脈を入力に入れ、答えへの漏れは Gemini 2.0 Flash で 41.3%、GPT-4o-mini で 29.5%。学習した部品が触る前に権限で候補を絞れば構造として漏れない。印 (metadata) は古くなると効かなくなる |
| Protection Is Not One Event | 2026 | https://arxiv.org/abs/2610.30193 【確】 | RAG の防御 118 本を「何を測ったか」で整理。8-gram の写しを 0.0% にしても、3 問の適応的な攻撃者が隠した事実の 48.3% を取り出した |
| Towards Secure RAG | 2026 | https://arxiv.org/abs/2603.21654 【確】 | 脅威 (汚染・敵対的攻撃・membership inference) と防御 (動的なアクセス制御、差分プライバシーなど) の総説 |
| Text Embeddings Reveal (Almost) As Much As Text | 2023 (EMNLP) | https://arxiv.org/abs/2310.06816 【確】 | 埋め込みから 32 トークンの入力の 92% を一字一句復元。診療記録から氏名も |
| 多言語の埋め込みの逆変換 | 2024 | https://arxiv.org/abs/2401.12192 【確】 | 多言語モデルはより弱い可能性。英語向けの防御は効きにくい |
| Zero2Text | 2026 | https://arxiv.org/html/2602.01757 (検索結果のみ) | 学習なしの逆変換。差分プライバシーなどの防御では止まらないと主張 |
| RAG への membership inference | 2024〜2025 | https://arxiv.org/abs/2405.20446 【確】、https://arxiv.org/html/2502.00306v2 (検索結果のみ) | 出力から「この文書が保管庫にあるか」を当てる |
| Link inference attack on privacy-preserving KGs | 2026 (PSD) | https://www.eurecom.edu/en/node/4941106 【確】 | 機微な関係を消して公開した KG から、形だけで隠した辺を当てる。AP 0.949、現実的な設定で最大 74% |
| GNNBleed | 2023 | https://arxiv.org/pdf/2311.16139 (検索結果のみ) | アクセス制御のもとでの辺の推定 |
| 多段セキュリティ (MLS) の推論と集約 | 1990 年代〜 | https://www.utc.edu/sites/default/files/2021-04/4670-lecture5-mls-inference-aggregation.pdf、https://arxiv.org/pdf/1405.5628、https://www.profsandhu.com/confrnc/esorics/e92_pcs.pdf、https://packetstormsecurity.com/files/14030/NCSC-TR-005-1.txt.html (いずれも検索結果のみ) | Bell-LaPadula (上を読まない・下に書かない)、低い段のデータから高い段を推し量る推論の問題、集めると機密になる集約の問題、段ごとに違う値を持つ polyinstantiation と cover story |
| Searchable encryption への leakage-abuse attack | 2012〜2024 | https://www.ndss-symposium.org/wp-content/uploads/2020/02/23103-paper.pdf、https://arxiv.org/pdf/2010.03465 (検索結果のみ) | アクセスの型・検索の型・大きさの漏れから問いを復元する攻撃 |
| ACORN | 2024 | https://arxiv.org/abs/2403.04871 【確】 | 絞り込みつきの HNSW。固定の recall で 2〜1000 倍のスループット |
| Qdrant の ACORN の測定 | 2025〜2026 | https://qdrant.tech/articles/filtered-vector-search-acorn/ 【確】 | 100 万ベクトル。絞り込み 1% で素の HNSW の recall@10 は 0.1%、絞り込みが小さいときは全走査へ切り替える |
| Faiss の索引の選び方 | — | https://github.com/facebookresearch/faiss/wiki/Guidelines-to-choose-an-index 【確】 | 検索が少数なら Flat が最も効率的。厳密な結果を保証するのは Flat だけ。HNSW は 1 ベクトルあたり d×4 + M×2×4 バイト |
| Wolfram Language のベクトル DB | 14.1〜 | https://reference.wolfram.com/language/ref/CreateVectorDatabase.html 【確】、https://reference.wolfram.com/language/ref/CreateSemanticSearchIndex.html 【確】 | CreateVectorDatabase (Real32 / Integer8、距離関数、ファイルへの保管)、CreateSemanticSearchIndex (特徴抽出に自前の関数を渡せる)。索引の型と絞り込みは文書に無い |

---

## 3. 比較と選び方 (1 人・ローカル・WL・段ごとの権限・増え続ける)

### 3.1 採るもの

| 項目 | 採るもの | 理由 |
|---|---|---|
| 語彙検索 | 自前 BM25 (CJK は文字 2-gram、ラテン文字は語) を続ける | 辞書と外部プロセスが要らない。未知語・人名・識別子に強い。dense と役目が分かれる |
| 意味検索 | bge-m3 dense、総当たり | 日英またぎ・長文・ローカル。既にある |
| 融合 | RRF (k=60) で始め、後で凸結合 | 例が無くても使える → 例が貯まったら Bruch らの結果に従う |
| グラフ | PPR (種 = 融合の上位 + フォーカス集合) | LLM 不要・増分に強い・現在地と共通 |
| 再順位付け | ローカルの cross-encoder を上位 50〜100 件に | 種類の違う対象に**同じ尺度**のスコアを付けられる唯一の段。外へ何も出ない |
| 混ぜ方 | 種類ごとのブロック表示 + 「すべて」では枠つきの MMR | Arguello の block ranking。スコアの正規化だけに頼らない |
| 権限 | 段ごとの索引ファイル + union で読む | 低い段のファイルに高い段の情報が物理的に無い |
| 要約 | 問いが来てから作り、段ごとに持つ | 前計算の費用と段ごとの作り直しを避ける |
| 最近傍 | 厳密 (総当たり) | 規模が小さい。絞り込みで recall が落ちない |

### 3.2 採らないもの

| 項目 | 採らない理由 |
|---|---|
| HippoRAG 2 の三つ組の抽出を全メール段落に | 1.17 万段落で 920 万トークン・99.5 分。数十万段落をローカル LLM で回すのは月単位になる。スライド用の KG (既に LLM で作った辺がある) にだけ使い、メールとトピックは名詞句・固有名の共起 (LLM なし) で結ぶ |
| GraphRAG の community summary の全件前計算 | 費用が大きく、辺が増えるたび・段ごとに作り直しになる |
| G-Retriever (GNN + soft prompt) | 学習が要る。PCST の考え方だけを「説明用の部分グラフ」に借りる |
| multi-vector (ColBERT 型) の保管 | 1 段落 300 トークン × 1024 次元 × 4 バイト ≈ 1.2 MB、30 万段落で約 370 GB (見積もり)。上位の再順位付けでその場で計算するなら cross-encoder と同じ手間なので cross-encoder でよい |
| HNSW / ACORN | 30 万件では総当たりで足りる。絞り込みつきの近似は recall の穴が出る |
| 1 つの索引に段の印を付ける方式 | フィルタの誤り 1 つで全段が漏れる。idf・平均長・クラスタ・近似グラフの形に高い段が混ざる。暗号化を段ごとに分けられない |
| 取ってから落とす (post-filtering) | 86.1% の問いで権限外の文脈が入力に入る。再順位付けや件数・「該当なし」の出方から漏れる |
| Searchable encryption | 想定する相手 (ディスクの持ち出し、同期先のクラウド) には段のファイルごとの暗号化で足りる。アクセスの型が漏れる弱さは残り、実装が重い |
| 形態素解析を初めから入れる | 精度の差の公開データが無い。外部プロセスが増える。測ってから第 2 のフィールドとして足す |
| クラウドの埋め込み API | 高い段の文を出せない。モデルが 2 つになるとスコアを比べられない |

### 3.3 1 つの索引 + 印 と 段ごとの索引

| 観点 | 1 つの索引 + 段の印 | 段ごとの索引 (採用) |
|---|---|---|
| 漏れ方 | フィルタの抜け 1 か所で全段。統計に高い段が混ざる | 低い段のファイルに無いものは漏れようがない |
| 暗号化 | 全体か無しか | 段ごとに鍵。低い段は平文で速い |
| 検索 | 1 回 | 段の数だけ引いて併合 (同じモデルなのでスコアは比べられる) |
| 保管量 | 最小 | 本体は重複なし。要約・コミュニティ・配置だけ段の数ぶん |
| PL の変更 | 印を書き換える | 段の間の移動と、低い段の派生物の消去 |
| MLS との対応 | — | 要約を段ごとに持つのは polyinstantiation に当たる |

---

## 4. 設計への具体的な提案

### 4.1 記号

- ノード v: 種類 τ(v) ∈ {Slide, KGNode, MailPara, MailThread, Topic, Cell, Notebook, NodeSet (超辺)}、プライバシーレベル λ(v) ∈ [0,1]。
- 段 (band): 既存の閾値 2 つで 3 段にする。θ_cloud = クラウドの LLM に出せる上限、θ_enc = 暗号化が要る下限。
  L = {λ ≤ θ_cloud}、M = {θ_cloud < λ < θ_enc}、H = {λ ≥ θ_enc}。閾値が同じなら 2 段。段を増やすほど要約・配置・キャッシュが増えるので 3 段までを勧める。
- 権限 c ∈ {L, M, H}: クラウドの LLM が呼ぶ検索ツールは c = L、解錠なしのローカルは c = M、所有者が解錠したら c = H。
- 派生物の段: label(x) = max{label(入力)}。

### 4.2 検索の流れと各段の式

```
TheKGSearch[q, focus, c]:
  shards  = 段が c 以下のもの            (* 高い段は開かない *)
  qv      = EmbedLocal[q]                 (* 検索語はローカルでだけ埋め込む *)
  cand    = 段 × 種類 × 経路 {bm25, dense, link} ごとの上位 K (K = 200)
  fused   = RRF[cand, 60]
  seeds   = fused の上位 40 件 ⊕ フォーカス集合
  ppr     = PPR[UnionGraph[shards], seeds, α = 0.5, 15 回]
  pool    = 融合とグラフの点数を合わせた上位 100 件
  ---- ここで第一報を返す (目標 0.3 秒以内) ----
  rer     = CrossEncode[q, pool]          (* 非同期、1〜5 秒 *)
  final   = MMRWithQuota[rer, 0.7, 種類ごとの枠]
```

**段 0: 問いの準備**
- 問いの段 λ(q) = max(フォーカスしているノートブックから取った文の段、手で打った文は c の下限)。λ(q) > θ_cloud なら、問いの言い換えも再順位付けもローカルだけ。
- フォーカスからの問い: 開いているノートブックのセルの埋め込み (キャッシュ済み) の重み付き平均を使えば、埋め込みを新しく計算しない。
  e_focus = normalize( Σ_i w_i e_i )、w = 1.0 (いまのセル)、0.5 (前後のセル)、0.7 (題・見出し)、ほかの開いているノートブックは exp(−Δt/τ) で減らす。
- 正規化: NFKC、全角半角、カタカナの長音と小書き、英字の小文字化。

**段 1: 候補** (段ごと・種類ごとに引く。少ない種類が多い種類に埋もれないため)
- BM25。統計は段ごとに持ち、権限 c の値は足し合わせで作る (高い段の統計が低い段の順位に混ざらない)。
  N_c = Σ_{b≤c} N_b、df_c(t) = Σ_{b≤c} df_b(t)
  idf_c(t) = ln( 1 + (N_c − df_c(t) + 0.5) / (df_c(t) + 0.5) )
  s_bm25(q,d) = Σ_{t∈q} idf_c(t) · tf(t,d)(k1+1) / ( tf(t,d) + k1(1 − b + b·|d|/avgdl_{band(d)}) )、k1 = 1.2、b = 0.75
  - トークン: CJK は文字 2-gram、英数字は語 (識別子は丸ごと 1 語 + 文字 3-gram)。1 文字の問いは 1-gram に落とす。
  - ひらがなだけの 2-gram で df/N > 0.2 のものは索引に入れない (投稿リストの長さを半分近く減らせる見込み。見積もり)。
  - 問いの文字列がそのまま出る文書には加点 (部分文字列の一致 +δ)。「京都」が「東京都」に当たる類の誤りは dense と再順位付けで落とす。
  - 題・見出し・件名は別フィールドにして重みを掛ける (BM25F)【記】。
- dense: s_dense = cos(e_q, e_d)。段ごとの行列との積 (総当たり)。
- link: フォーカス集合から決定的な辺 (同じスレッド、スライドとその元の段落、同じイベントのフォルダ) で 1 ホップのもの。類似より先に入れる。

**段 2: 融合**
- 初期: s_RRF(d) = Σ_{ch} w_ch / (60 + rank_ch(d))、w_ch = 1 (link の経路は w = 2)。
- 評価用の問いが 50 件ほど貯まったら: s_CC(d) = α·n(s_dense) + (1−α)·n(s_bm25)、n(s) = (s − m) / (M − m)、m は理論上の下限 (BM25 は 0、cos は −1)、M は候補の中の最大 (Bruch らの TM2C2【記】)。α は 0.1 刻みで nDCG@10 が最大のものを選ぶ。

**段 3: グラフでの展開 (PPR)**
- グラフ G_c = 段 c 以下の辺の和集合。超辺 h は補助ノードとして入れ (star expansion)、u → h → v の 2 歩で歩く:
  P(u→v) = Σ_h ω(h) · H(u,h)/d(u) · H(v,h)/|h| 【記: Zhou ら 2006 の超グラフ上のランダムウォーク】。大きい超辺は 1/|h| で自動的に薄まる。
- 辺の重み (初期値、評価で直す): Supports・Cites 1.0、Mentions (共有の概念) 0.8、SameThread 0.6、Contains 0.5、CoOpen (同時に開いていた) 0.3、Precedes 0.2、自動の SimilarTo は 0.3 × 類似度。所有者が確かめた辺は 1.5 倍、提案のままの辺は 0.5 倍。
- ハブ対策: 概念ノードへの辺は 1/√deg を掛ける (HippoRAG の「珍しいノードほど重い」に当たる)。
- 種の分布: p(v) = (1−η)·ŝ_fuse(v) + η·φ(v)、φ はフォーカス集合の重み、η = 0.2。HippoRAG 2 は段落ノードを全部種にして重み係数 0.05 を掛ける。ここでは融合の上位 40 件だけを種にする (全件を種にすると dense の雑音が広がる)。
- 反復: π ← (1−α)·p + α·Pᵀπ、α = 0.5、15 回。種から 2 ホップの誘導部分グラフ (上限 2 万ノード) の上で回す。
- 点数: s_G(d) = (1−μ)·ŝ_fuse(d) + μ·π̂(d)、μ = 0.3。融合に無くても π の上位 50 件は候補に入れる。
- 道の説明: グラフで入ってきた結果ごとに、種からの最短路 (長さ 3 まで、重みの逆数を距離) を 1〜2 本求めて「[いまのスライド] —Supports→ [概念 X] ←Mentions— [メール段落]」の形で出す。上位 N 件をつなぐ部分グラフは、最良の種からの最短路の和集合で近似する (PCST の簡易版)。
- 現在地との共通化: 種をフォーカス集合だけにした π が現在地の分布になる。ノード集合 h の近さは Σ_{v∈h} π(v) / |h|^β (β = 0.5)。

**段 4: 再順位付け**
- 上位 100 件を cross-encoder に通す: s_CE(q,d) = σ(f(q, 見出し ⊕ 本文の先頭 512 トークン))。
- 最終点: s = 0.6·s_CE + 0.25·π̂ + 0.1·ŝ_fuse + 0.05·prior(τ(d) | フォーカスの種類)。重みは初期値。
- cross-encoder は種類をまたいで同じ尺度になるので、種類ごとの正規化はこの段より前だけで要る (前の段は順位に基づくので尺度の違いが出ない)。
- モデルの候補: 日本語が主の候補に ruri-v3-reranker-310m、英語と日英またぎに bge-reranker-v2-m3。どちらが良いかは 4.6 の評価で決める。

**段 5: 混ぜ方と表示**
- View はブロック (種類ごとの面) を基本にする: スライド / KG のノード / メール / トピック / ノートブック。面の並び順は prior(τ | フォーカスの種類) で決める (論文を開いていればスライドが先、メールを開いていればトピックとスライドが先)。
- 「すべて」の一覧は枠つきの MMR:
  d* = argmax_{d ∈ R∖S} [ λ·s(d) − (1−λ)·max_{d'∈S} sim(d,d') ]、λ = 0.7
  - 同じスレッドの段落は 2 件まで、同じデッキのスライドは 3 件まで。残りは「ほか n 件」にたたむ。
  - 上位 10 件には、点が閾値を超えた種類を最低 1 件ずつ入れる。
- 件数の表示は権限 c の範囲だけで数える (高い段の件数を出さない)。

**段 6: 深く調べる (ボタン、エージェント型)**
- 最大 3 周: 上位を読む → 追加の問いか、たどる辺を決める → 「必要な主張ごとに証拠があるか」を見る (HALT の方式。全体として十分かを LLM に聞くより確か) → 揃うか、関連の判定の予算 (100 回) が尽きたら止める。
- 出力は、出典つきの答えと「段をまたぐ辺の提案」。提案は所有者が確かめるまで提案のままにし、提案の辺から次の提案を連鎖させない。

### 4.3 段ごとの索引・グラフ・キャッシュ

置き場所 (索引は PC ごとのローカルに置く。同期フォルダに置くと競合コピーが出る):

```
thekg/
  events/   b-L.jsonl  b-M.jsonl  b-H.jsonl(暗号化)        ← 正本 (イベントログ)
  index/
    L/  nodes.wxf edges.wxf hyper.wxf bm25.wxf emb.bin summaries.wxf layout.wxf manifest.json
    M/  同じ
    H/  同じ (ファイルごと暗号化。解錠のあとメモリに復号)
  cache/<段>/<種別>/<鍵>.wxf
```

決まり:

| 番号 | 決まり | 理由 |
|---|---|---|
| R1 | 派生物 (埋め込み・要約・抜いた語・辺・クラスタ・配置・キャッシュ) の段 = 入力の段の最大 | 埋め込みは平文と同じだけ漏らす |
| R2 | 権限 c の検索は c 以下の段だけを開く | 上を読まない。高い段は復号もしない |
| R3 | 段 ℓ のデータを持つ処理は ℓ 以上の段にだけ書く | 下に書かない |
| R4 | 段をまたぐ辺は高い方の段に、両端の ID ごと置く。低い段には端点も件数も置かない | 辺があること自体が漏れになる |
| R5 | 超辺は成員の段の最大に置く。低い段への写し (低い成員だけに絞ったもの) は、成員が 2 個以上残り、札と要約を低い成員だけから作り直し、所有者が許したときだけ | 集合があること自体が漏れになりうる |
| R6 | 2 つの低いノードの間の辺でも、根拠 (LLM が読んだ文脈) が高ければ高い段に置く。低い段に出すのは所有者の明示の操作だけ | 根拠からの漏れ |
| R7 | 統計 (N、df、平均長、次数) は段ごとに持ち、c の値は足し合わせで作る | 高い段が低い段の順位を動かさない |
| R8 | 要約は段ごとに作る。段 b の要約は b 以下の成員だけから、b を扱ってよい LLM で作る。見せるのは c 以下で最も高い版 | 要約への混入を防ぐ |
| R9 | コミュニティと全体図の配置は段ごと。低い段の配置を先に決めて固定し、高い段のノードはその上に足す | 低い段の座標が高い段の辺で動かない |
| R10 | キャッシュの鍵 = Hash[種別、c、LLM の経路、正規化した問い、c 以下の manifest のハッシュ]。置き場は max(c, λ(q)) の段 | 段をまたいだ再利用を防ぐ。索引が変われば自動で無効 |
| R11 | 検索語の記録・開いていたノートブックの集合 (現在地の記録) は、関わったノートブックの段の最大に置く | 関心の記録も機微 |
| R12 | 高い段のノードの ID は、中身のハッシュそのものでなく HMAC(段の鍵, 中身)。連番を使わない | ハッシュの当て推量による所属の確認と、件数の漏れを防ぐ |
| R13 | PL を上げたら、ノード・埋め込み・辺を上の段へ移し、下の段の索引・キャッシュ・それを使った要約を消して作り直す。下げるのは既存の匿名化 / 解除の手続きだけ | 取り残しを防ぐ |
| R14 | 個人についての集約 (ある学生についての段落の集合など) の要約は、成員の最大より 1 段上げる設定を持つ | 集めると機密になる (MLS の集約の問題) |
| R15 | 概念ノードは、低い段の文書に 1 度でも出れば低い段に置く。高い段の文書からの Mentions の辺は高い段。高い段の根拠による同一視 (SameAs) も高い段 | 低い段のグラフを高い段で書き換えない |

漏れる経路と手当て:

| 経路 | 手当て |
|---|---|
| 埋め込みの逆変換 | R1。θ_cloud を超える文はローカルの bge-m3 でだけ埋め込む (運用を単純にするなら全部ローカル) |
| 要約への混入 | R8、R14 |
| 辺・超辺の存在 | R4〜R6 |
| 統計・順位の副作用 (idf、PPR が高いノードを通る) | R2、R7。c の順位は c 以下だけで計算 |
| 配置・コミュニティ | R9 |
| キャッシュ・ログ | R10、R11 |
| 「隠れた関連 n 件」の表示 | 出さない。高い段を開かないと数えられないので、数える = R2 違反。「解錠すると増えることがあります」の固定の文だけ |
| 対話の履歴 | 4.4 の C3 (履歴の段は上がる一方) |

### 4.4 ローカルの LLM とクラウドの LLM に渡してよい文脈

| 番号 | 決まり |
|---|---|
| C1 | 文脈の段 Λ = max(λ(q)、渡す各項目の段、対話の段)。Λ ≤ θ_cloud のときだけクラウドへ。それ以外はローカル |
| C2 | クラウドの LLM が呼ぶ検索ツールは、ツールの側で c = L に固定する。指示文で頼まない (振る舞いによる防御は 29.5〜41.3% 漏れた) |
| C3 | 対話の段は上がる一方 (high-water mark)。高い項目を 1 度でも入れた対話は、以後クラウドへ送らない |
| C4 | ローカルの LLM で要約して段を下げてクラウドへ送る、を自動でしない。要約は入力と同じ段 (R1)。下げるのは所有者の解除の操作だけ |
| C5 | View のチャット欄は 2 つの状態を持ち、札で示す: 「クラウド可 (c = L の検索だけ)」と「ローカルのみ (c = M か H)」。切り替えは所有者 |
| C6 | 混ぜない答え方: クラウドが低い段の文脈で答え、ローカルが高い段の補足を別の枠に出す。補足はクラウド側の履歴に入れない (履歴を低い版と全部の版の 2 本持つ) |
| C7 | 問いの言い換え・翻訳・再順位付け・前置きの文の生成も C1 に従う。高い段のものはローカルだけ |
| C8 | 検索で取ってきたメールや Web 由来の文は「データ」として包み、中の指示には従わせない。ツールを持つ LLM に読ませるときは C2 の上限と外向き通信の関所が効いていること |
| C9 | 送ったものの記録 (送り先・段・項目の ID・ハッシュ) を、送った文脈の段に残す。カナリア試験 (4.6) の照合に使う |

### 4.5 数十万ノードでの計算量 (N = 30 万。段落 25 万 + そのほか 5 万を想定。すべて見積もり)

| 部品 | 保管 | 1 問い合わせ | 備考 |
|---|---|---|---|
| dense (1024 次元、Real32) | N×1024×4 B ≈ 1.2 GB (Integer8 なら 0.3 GB、768 次元の ruri なら 0.9 GB) | 積和 3.1×10^8 回。BLAS で 0.05〜0.2 秒 (メモリ帯域で決まる) | 段と種類で分かれるので実際はこれより少ない。遅ければ Integer8 で 1 次選抜 → 上位 1000 件を Real32 で採点 |
| BM25 (文字 2-gram) | (語, 文書) の組 ≈ 5×10^7。自前の CSR (文書番号 4 B + tf 1 B) で 0.25 GB、SparseArray なら 0.8 GB | 問いの 2-gram 10〜30 個の投稿リストの長さの和 5×10^4〜10^6。数〜50 ミリ秒 | 疎行列と問いベクトルの積で書ける。df の小さい語から処理し、df/N > 0.2 の語は情報のある語が 3 個以上あれば飛ばす |
| PPR | 辺 300 万本として疎行列 0.05 GB | 誘導部分グラフ (2 万ノード・20 万辺) で 15 回 = 3×10^6 回、数ミリ秒。全体でも 5×10^7 回、0.05〜0.2 秒 | push 法 (局所の PPR【記】) は当面要らない |
| 再順位付け | モデル 0.6〜1.2 GB | 100 組 × 300 トークン。GPU で 0.3〜1 秒、CPU で 5〜20 秒 | CPU なら上位 30 件に減らす。必ず非同期 |
| 埋め込みの初回 | — | GPU で 毎秒 100〜500 段落なら 10〜50 分、CPU で 毎秒 5〜20 段落なら 4〜16 時間 | 中身のハッシュでキャッシュし、2 回目以降は差分だけ |
| LLM (要約・深く調べる) | — | 数秒〜数十秒 | 非同期だけ。Dynamic の中で呼ばない |

- 近似最近傍の要否: Faiss の手引きは「検索が少数なら Flat が最も効率的」「厳密なのは Flat だけ」とする。1 人が手で打つ問い合わせは 1 日に数百回の桁なので、100 万件までは総当たりでよい。N が 100〜200 万を超えるか、0.3 秒を守れなくなったら、まず IVF (重心 4√N〜16√N 個) を段ごとに作る。
- 置き場: 索引を持つ専用のプロセス (サブカーネルか外部の小さいサーバ) を 1 本立て、主カーネルと FE からは非同期で問い合わせる。メモリは 30 万件で 2〜3 GB の見積もり。
- WL での実装の選択肢: (A) CreateVectorDatabase ("Real32" / "Integer8"、14.1〜。索引の型が文書に無いので厳密かどうかを先に測る)、(B) サブカーネルで詰めた配列の Dot、(C) 外部プロセス (numpy)。段ごとに別の DB にする。
- 増分: イベントログを PC ごとの透かし (watermark) から読み、新しい文書は小さい差分セグメントに入れる。差分が本体の 10% を超えたら併合。df は足し算なので、セグメントが分かれていても BM25 は正しい。
- 埋め込みのキャッシュの鍵: HMAC(鍵, モデル名 ‖ モデルの版 ‖ 接頭辞 ‖ 正規化した本文)。モデルを替えたら全件作り直しになるので、モデルの版を manifest に書く。

### 4.6 評価の方法

1. **銀の正解を決定的な辺から作る**: スライド → 元の論文の段落、メール → 同じスレッド、ノートブック → 同じイベントのフォルダ。問い = スライドの題と要旨、正解 = 元の段落、の形で数百件。
2. **所有者が確かめた段をまたぐ辺**を金の正解に足していく (採否がそのまま学習データになる)。
3. 指標: 候補の段で Recall@50、最終で nDCG@10 と MRR、上位 10 件の種類の数、日英またぎの部分集合 (日本語の問い → 英語の論文の段落)、遅延の p50 / p95。
4. 切り分け: BM25 だけ / dense だけ / RRF / + PPR / + 再順位付け。n-gram と形態素解析。bge-m3 と ruri-v3。
5. **非干渉の試験 (自動)**: 権限 c の検索・要約・配置を、(a) 全部の段がある保管庫と (b) c より高い段を消した保管庫で実行し、結果・点数・座標がビット単位で同じことを確かめる。
6. **カナリア試験**: 高い段に目印の文字列を入れ、低い段の索引・キャッシュ・ログ・クラウドへ送った文に出ないことを確かめる。目印の埋め込みに近いベクトルが低い段に無いことも見る。
7. 辺の提案の精度: 提案のうち所有者が採った割合 (precision@k) を週ごとに記録する。

---

## 5. 落とし穴と未解決の問題

1. **段の這い上がり**: max の決まりでは、高い段のものに触れた辺・要約が全部高い段に集まり、低い段 (クラウド可) のグラフが疎になる。意図どおりだが、クラウドの LLM から見える関連は減る。辺の単位で所有者が低い段へ出す操作 (R6) を用意しないと、使われなくなる。
2. **RRF はスコアの大きさを捨てる**。経路 × 種類でリストが増えると、どのリストでも中位のものが上がる。再順位付けを必ず後ろに置く。
3. **文字 n-gram の弱点**: 語の境をまたぐ誤一致、短い問い、ありふれた 2-gram の長い投稿リスト。形態素解析との差は公開データで確かめられなかった【未】。
4. **メール段落の雑音**: 引用の重複、署名、定型文。中身のハッシュで重複を落とし、引用と署名は索引の前に除く。段落だけでは文脈が足りないので、件名・差出人の種別・日付を前置きにする (LLM を使わない決定的な前置きなら段の問題が出ない)。
5. **PPR のハブ**: 「大学」「講義」のような概念ノードに確率が集まる。次数での割り引きと、α = 0.5 の強い再開で抑えるが、種類の違う個人の KG での公開の評価は無い【未】。
6. **HippoRAG 2 の弱点は絞り込み**: 誤りの 26% は、LLM による三つ組の絞り込みで手がかりが 1 つも残らなかった場合。三つ組が残らないときは埋め込みだけの検索に落ちる。同じ退避の道を必ず作る。
7. **十分かどうかの判定は当てにならない**: 強いモデルほど、文脈が足りなくても棄権せずに答える。「深く調べる」の停止は主張ごとの証拠で見る。
8. **前計算した要約は古くなる**: 辺が増え続けるので、要約には作った時点の成員のハッシュを付け、成員が 2 割以上変わったら古いと印を付ける (作り直しは開いたとき)。
9. **埋め込みへの雑音は防御にならない**: ガウス雑音や差分プライバシーは適応的な逆変換を止められないとの報告がある。段での分離と暗号化で守る。
10. **集約**: 低い段の段落を数十個まとめた要約が、どの 1 つよりも機微になることがある。R14 の格上げは粗い手当てで、どの集合に効かせるかは所有者が決めるしかない。
11. **取得できず確かめていない点 (実装前に測る)**:
    - bge-m3 と jina-embeddings-v3 の JMTEB の数値、ruri-v3 の日英またぎの性能。
    - llama.cpp / LM Studio で bge-m3 の sparse・multi-vector が出せるか、ModernBERT 系の再順位付けモデルが動くか。
    - CreateVectorDatabase の索引の型 (厳密か近似か) と 30 万件での速さ。
    - 4.5 の時間はすべて計算上の見積もり。
12. **未解決**: 段をまたぐ「適切な辺」を自動で付ける精度。検索は候補を出すところまでで、採否は所有者が決める前提にしている。採否の記録から重み (α、辺の重み、種類の prior) を学ぶ仕組みは、数百件貯まってから設計する。

---

## 6. 参考文献

### 6.1 今回確かめたもの (取得したページで内容を読んだ)

- Chen ら, BGE M3-Embedding, 2024. https://arxiv.org/abs/2402.03216
- Bruch, Gai, Ingber, An Analysis of Fusion Functions for Hybrid Retrieval, 2022. https://arxiv.org/abs/2210.11934
- Khattab, Zaharia, ColBERT, SIGIR 2020. https://arxiv.org/abs/2004.12832
- Jha ら, Jina-ColBERT-v2, 2024. https://arxiv.org/abs/2408.16672
- Clavié, JaColBERTv2.5, 2024. https://arxiv.org/abs/2407.20750
- BAAI/bge-reranker-v2-m3 モデルカード. https://huggingface.co/BAAI/bge-reranker-v2-m3
- cl-nagoya/ruri-v3-310m モデルカード. https://huggingface.co/cl-nagoya/ruri-v3-310m
- cl-nagoya/ruri-v3-reranker-310m モデルカード. https://huggingface.co/cl-nagoya/ruri-v3-reranker-310m
- Tsukagoshi, Sasano, Ruri: Japanese General Text Embeddings, 2024. https://arxiv.org/abs/2409.07737
- JMTEB リポジトリ. https://github.com/sbintuitions/JMTEB
- Anthropic, Contextual Retrieval, 2024. https://www.anthropic.com/news/contextual-retrieval
- Ogundepo, Zhang, Lin, Better Than Whitespace, 2022. https://arxiv.org/abs/2210.05481
- Rusli, Shishido, 日本語トークナイザの比較 (分類), 2024. https://arxiv.org/abs/2412.17361
- Gutiérrez ら, HippoRAG, NeurIPS 2024. https://arxiv.org/abs/2405.14831
- Gutiérrez ら, From RAG to Memory (HippoRAG 2), ICML 2025. https://arxiv.org/abs/2502.14802 (本文: https://arxiv.org/html/2502.14802)
- Edge ら, From Local to Global (GraphRAG), 2024. https://arxiv.org/abs/2404.16130
- GraphRAG Local Search の文書. https://microsoft.github.io/graphrag/query/local_search/
- Microsoft Research, LazyGraphRAG, 2024. https://www.microsoft.com/en-us/research/blog/lazygraphrag-setting-a-new-standard-for-quality-and-cost/
- He ら, G-Retriever, NeurIPS 2024. https://arxiv.org/abs/2402.07630
- Peng ら, Graph Retrieval-Augmented Generation: A Survey, 2024. https://arxiv.org/abs/2408.08921
- Joren ら, Sufficient Context, 2024. https://arxiv.org/abs/2411.06037
- Park ら, Stop-RAG, 2025. https://arxiv.org/abs/2510.14337
- Roh, Han, HALT, 2026. https://arxiv.org/abs/2608.02009
- Namboothiri, Authorization-First Retrieval, TrustNLP 2026. https://aclanthology.org/2026.trustnlp-main.15/
- Liu ら, Protection Is Not One Event, 2026. https://arxiv.org/abs/2610.30193
- Mu ら, Towards Secure Retrieval-Augmented Generation, 2026. https://arxiv.org/abs/2603.21654
- Morris ら, Text Embeddings Reveal (Almost) As Much As Text, EMNLP 2023. https://arxiv.org/abs/2310.06816
- Chen, Lent, Bjerva, Text Embedding Inversion Security for Multilingual Language Models, 2024. https://arxiv.org/abs/2401.12192
- Anderson, Amit, Goldsteen, Is My Data in Your Retrieval Database?, 2024. https://arxiv.org/abs/2405.20446
- Bouguerra ら, Link inference attack on privacy-preserving knowledge graphs, PSD 2026. https://www.eurecom.edu/en/node/4941106
- Patel ら, ACORN, 2024. https://arxiv.org/abs/2403.04871
- Qdrant, Filtered vector search と ACORN の測定. https://qdrant.tech/articles/filtered-vector-search-acorn/
- Faiss wiki, Guidelines to choose an index. https://github.com/facebookresearch/faiss/wiki/Guidelines-to-choose-an-index
- Wolfram Language, CreateVectorDatabase. https://reference.wolfram.com/language/ref/CreateVectorDatabase.html
- Wolfram Language, CreateSemanticSearchIndex. https://reference.wolfram.com/language/ref/CreateSemanticSearchIndex.html

### 6.2 検索結果に出たが、本文は読んでいないもの (要約と題だけで確認)

- JMTEB / JMTEB-lite の論文, LREC 2026. https://aclanthology.org/2026.lrec-1.588/
- 日本語トークナイザと下流の仕事, 2023. https://arxiv.org/abs/2306.09572
- Vaporetto, 2024. https://arxiv.org/pdf/2406.17185
- DRIFT Search, Microsoft Research, 2024. https://microsoft.com/en-us/research/blog/introducing-drift-search-combining-global-and-local-search-methods-to-improve-quality-and-efficiency
- Han ら, Retrieval-Augmented Generation with Graphs (GraphRAG), 2025. https://arxiv.org/pdf/2501.00309
- Zhu ら, Graph-based Approaches and Functionalities in RAG, 2025. https://arxiv.org/html/2504.10499
- Singh ら, Agentic RAG のサーベイ, 2025. https://arxiv.org/pdf/2501.09136v4
- Agentic RAG の SoK, 2026. https://arxiv.org/html/2603.07379
- Shokouhi, Si, Federated Search, 2011. https://khoury.northeastern.edu/home/vip/teach/IRcourse/IR_surveys/FnTIR_2011.pdf
- Arguello, Federated Search for Heterogeneous Environments. https://www.lti.cs.cmu.edu/people/alumni/alumni-thesis/arguello-jaime-thesis.pdf
- TREC FedWeb の概要. https://www.pure.ed.ac.uk/ws/files/33402092/overview_federated.pdf
- Zero2Text, 2026. https://arxiv.org/html/2602.01757
- Naseh ら, Riddle Me This!, 2025. https://arxiv.org/html/2502.00306v2
- GNNBleed, 2023. https://arxiv.org/pdf/2311.16139
- MLS の講義資料 (推論と集約). https://www.utc.edu/sites/default/files/2021-04/4670-lecture5-mls-inference-aggregation.pdf
- Cuppens, Gabillon, Cover Story Management. https://arxiv.org/pdf/1405.5628
- Sandhu, Jajodia, Polyinstantiation for cover stories, ESORICS 1992. https://www.profsandhu.com/confrnc/esorics/e92_pcs.pdf
- NCSC TR-005 Inference and Aggregation Issues in Secure DBMS. https://packetstormsecurity.com/files/14030/NCSC-TR-005-1.txt.html
- Blackstone, Kamara, Moataz, Revisiting Leakage Abuse Attacks, NDSS 2020. https://www.ndss-symposium.org/wp-content/uploads/2020/02/23103-paper.pdf
- Oya, Kerschbaum, Hiding the Access Pattern is Not Enough. https://arxiv.org/pdf/2010.03465
- 権限つき RAG の実務の記事 (先に絞る / 後で落とすの違い、候補の枯渇). https://dev.to/venkathub/permission-aware-rag-enforcing-document-acls-at-retrieval-time-54a7、https://www.descope.com/blog/post/rebac-rag
- Elastic, Filtered HNSW (ACORN-1 の採用). https://www.elastic.co/jp/search-labs/blog/filtered-hnsw-knn-search
- Cormack, Clarke, Büttcher, Reciprocal Rank Fusion, SIGIR 2009. http://cormack.uwaterloo.ca/cormacksigir09-rrf.pdf (PDF は取得できたが本文を機械で読めなかった。k=60 は Bruch らの記述で確認)

### 6.3 記憶だけのもの (今回は確かめていない。URL は書かない)

- Robertson ら, BM25 / BM25F。Broder ら, WAND (2003)。
- Carbonell, Goldstein, MMR (SIGIR 1998)。Santos ら, xQuAD (2010)。
- Haveliwala, Topic-sensitive PageRank (2002)。Jeh, Widom, Personalized PageRank (2003)。Andersen, Chung, Lang, 局所の PageRank の push 法 (2006)。
- Zhou, Huang, Schölkopf, 超グラフ上の学習とランダムウォーク (2006)。
- Hegde, Indyk, Schmidt, PCST の高速な近似 (2015)。
- Malkov, Yashunin, HNSW (2016〜2018)。
- Bell, LaPadula (1973〜1976)。Denning, 情報の流れの束モデル (1976)。
- Islam, Kuzu, Kantarcioglu (NDSS 2012)、Cash ら (CCS 2015): searchable encryption への攻撃。
- Trivedi ら, IRCoT (2023)。Asai ら, Self-RAG (2023)。
- Wang ら, multilingual-e5 (2024)。Sturua ら, jina-embeddings-v3 (2024)。
- bge-m3 の論文での融合の重み、llama.cpp の再順位付けの口、Sudachi の分割の 3 つのモード、vibrato、Lucene の CJK 2-gram と kuromoji の併用。
