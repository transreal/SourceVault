# 種類の違う個人の文書群から知識グラフを作る方式 — GraphRAG の系譜と個人知識グラフ (調査メモ)

調査日 2026-12-26。WebSearch 18 回 (上限 18)。WebFetch で一次情報 (arXiv の abstract / HTML 版、公式文書、README) を読んで確かめた。
本文中の印: **[確]** = 取得したページで中身を確かめた、**[検]** = 検索結果の題名・要約で存在を確かめた (本文は未読)、**[記]** = 記憶だけ (今回は確かめていない)。
数値は断りのない限り、その論文の著者自身の報告である。

---

## 1. 要点

1. **「全段落に LLM で entity と関係を抽出 → Leiden → コミュニティ要約を先に全部書く」(Microsoft GraphRAG の元の形) は採らない。** 索引のトークン量が桁違いに大きく (HippoRAG 2 論文の表で 1 passage あたり入力 約 1 万トークン)、文書が足されるたびにコミュニティ要約を作り直す必要があり、権限の段ごとに要約を複製する必要まで出る。2025〜2026 年の比較評価は、単純な事実の検索では素の RAG と同等か劣り、効くのは多段の推論と広い要約だけ、と揃って報告している。
2. **骨格は「断片 (passage) ノードと概念ノードの 2 部グラフ + Personalized PageRank」(HippoRAG 2 / LinearRAG) にする。** 断片を第一級のノードとして残し、概念ノードは断片どうしを橋渡しするハブとして使う。LinearRAG は関係 (triple) の抽出をやめても精度が落ちず、索引時の LLM トークンが 0 であることを示した。
3. **LLM の使用は「索引時は使わない、問い合わせ時と所有者が注目した領域だけで使う」(LazyGraphRAG) を基本にする。** これは権限の段の問題とも相性がよい (先に書いた要約が無ければ、段ごとに複製するものが少ない)。
4. **既存のスライド用 KG (1 つ 150〜200 ノード) は抽出をやり直さず、そのまま「概念の語彙 (lexicon) の種」として使う。** メール段落・ML トピックへは、その語彙の辞書照合 (既存の BM25 / n-gram 索引を使う) で `Mentions` の辺を張る。概念ノードを新しく作るのは「2 つ以上の入れ物 (deck・スレッド・トピック) をまたいで現れる語」だけに絞る。
5. **同定 (entity resolution) は「統合」でなく「SameAs の辺」で表す。** HippoRAG の synonym edge と同じ考えで、誤りを取り消せる。候補は 正規化 → 別名表 → 埋め込み近傍 で安く作り、灰色の帯だけ LLM に判定させる (Zep / KGGen の 2 段構え)。日本語と英語の対応は、翻訳ノートの「日本語 (English)」の括弧書きと対訳段落の共起から規則で採れる。
6. **時間と来歴は Graphiti / Zep の形を借りる。** 生の入力 (episode) を失わずに持ち、辺に「事実の有効期間」と「記録した時刻」の 2 本の時間軸を付け、消さずに無効化する。これは「イベントログ (JSON) + 作り直せる索引 (WXF)」という既存の保管方式そのものである。
7. **超辺は「集合ノード + 所属の辺」(2 部グラフ = 接続行列) で持つ。** HyperGraphRAG も超グラフを 2 部グラフとして保管している。コミュニティ・タグ・作業セッション (開いているノートブックの集合 + 時刻)・SameAs の束はすべて同じ「集合ノード」で表せ、要約とタグを付けられる。
8. **KG をまたぐ辺は「候補生成 (LLM なし) → 上位 K 件だけ LLM で種類を判定 → 提案として記録 → 所有者が採否」の流れにする。** 採否そのものがログに残り、しきい値の較正と評価の正解データになる。提案から提案を作らない (連鎖させない)。
9. **グラフを使わない経路 (BM25 + 埋め込み) を必ず残し、結果を融合する。** Han ら (2025) は RAG と GraphRAG が相補的で、両方の結果を合わせると最良の単独方式より +6.4 点と報告している。グラフの段は hold-out の辺の再現率で効果を測り、効かなければ外す。

---

## 2. 主な方式・システム・論文の一覧

### 2.1 GraphRAG の系譜 (LLM で entity グラフを作る)

| 名前 (年) | 出典 | 何をするか | 長所 | 短所 | 規模・計算量の目安 |
|---|---|---|---|---|---|
| GraphRAG (Edge ら, 2024) **[確]** | https://arxiv.org/abs/2404.16130 ・ https://microsoft.github.io/graphrag/index/default_dataflow/ | 断片 (既定 1200 トークン) ごとに LLM で entity・関係を抽出 → 同名を併合して記述を要約 → 階層 Leiden → コミュニティごとに LLM で報告を書く → 問い合わせは報告の map-reduce (global) か entity 起点 (local) | コーパス全体を問う質問 (sensemaking) に答えられる | 索引が高い。増分に弱い。global はトークンを大量に使う | 評価は 100 万トークン級。HippoRAG 2 論文の表では 11,656 passage で入力 115.5 M・出力 36.1 M トークン、277 分 |
| DRIFT search (2024) **[確]** | https://microsoft.github.io/graphrag/query/drift_search/ | 問いを上位 K 件のコミュニティ報告と照らして粗い答えと追い質問を作り (primer)、追い質問を local search で深める。結果は問いと答えの階層 | global と local の中間 | 問い合わせごとに LLM を多数回呼ぶ | — |
| LazyGraphRAG (2024-11) **[確]** | https://www.microsoft.com/en-us/research/blog/lazygraphrag/ | 索引時に LLM を使わない。名詞句の抽出と共起で概念グラフを作り、グラフの統計でコミュニティの階層を出す。問い合わせ時に、断片を埋め込みで順位づけ → コミュニティを best-first で辿り、LLM の関連判定を「予算」の回数だけ行う → 関連断片から claim を抽出して答える | 索引コストは vector RAG と同じ (GraphRAG の 0.1%)。予算 1 つで品質とコストを調節 | 問い合わせ時の LLM 呼び出しが必要。公開実装の範囲は未確認 | AP ニュース 5,590 本で評価。global 質問で GraphRAG global と同等品質を 1/700 以下の問い合わせコスト |
| GraphRAG の FastGraphRAG 索引 **[確]** | 同 default_dataflow | entity・関係の抽出を LLM でなく NLP で行う選択肢 | 安い | 品質は LLM 抽出より落ちる (文書の記述) | — |
| LightRAG (2024, EMNLP 2025 Findings) **[確]** | https://arxiv.org/html/2410.05779v3 ・ https://github.com/HKUDS/LightRAG | LLM で entity・関係を抽出し、各ノード・辺に key-value の profile を書く。問いから low-level (具体の entity) と high-level (主題) のキーワードを作り、前者を entity、後者を関係に当てる。増分は新文書のノード・辺の和集合を取るだけ | コミュニティを持たないので増分が軽い。文書の削除と KG の再生成に対応 (2025-08) | 抽出は全断片に LLM。HippoRAG 2 論文の表では QA の F1 が極端に低い (平均 6.6)。埋め込みモデルを替えると全部作り直し | 同表で 11,656 passage に入力 68.5 M・出力 18.3 M トークン、235 分。ローカルは Qwen3-30B 級が下限、と README |
| nano-graphrag **[確]** | https://github.com/gusye1234/nano-graphrag | GraphRAG の約 1,100 行の再実装。local / global / naive、差し替え可能な保管 | 読める・改造できる | **挿入のたびにコミュニティを再計算し報告を再生成する**。global は上位 K コミュニティだけ | — |
| fast-graphrag **[確]** | https://github.com/circlemind-ai/fast-graphrag | LLM で作ったグラフを Personalized PageRank で辿る (HippoRAG を背景に挙げる)。増分更新、entity の型と例題を与えて抽出を導く | GraphRAG の 1/6 のコスト、と README | 抽出は LLM | — |
| HippoRAG (2024, NeurIPS 2024 **[記]**) **[検]** | https://arxiv.org/html/2405.14831v3 | OpenIE の triple で KG を作り、問いの概念を種に PPR を回して passage を順位づけ | 多段の検索が 1 回で済む | passage そのものがグラフに無い | — |
| **HippoRAG 2** (2025, ICML 2025) **[確]** | https://arxiv.org/html/2502.14802 ・ https://github.com/OSU-NLP-Group/HippoRAG | phrase ノード (triple の主語・目的語) に加えて **passage もノード**にし、`contains` の辺で結ぶ。埋め込みの類似 ≥ 0.8 の phrase 対に synonym edge。問いに近い triple 上位 5 件を LLM で絞り (recognition memory)、その phrase と全 passage を種に PPR (damping 0.5、passage の種の重み 0.05) | 単純な QA を落とさず多段を伸ばす (7 データセット平均 F1 59.8、NV-Embed-v2 単独 57.0、GraphRAG 49.6、RAPTOR 48.8)。増分・削除に対応 (README) | 全 passage に OpenIE (LLM) | 11,656 passage で入力 9.2 M・出力 3.0 M トークン、99.5 分 (H100 × 4) |
| RAPTOR (2024, ICLR 2024 **[記]**) **[確]** | https://arxiv.org/abs/2401.18059 | 断片を埋め込み → クラスタ → LLM で要約、を再帰して木を作る。検索は木の全段を 1 つの索引として引く | 長い文書の全体像に強い | 文書が足されると木の上が崩れる。クラスタは内容で決まり文書の構造を使わない | 同表で入力 1.7 M・出力 0.2 M、100.5 分 |
| KAG (2024) **[確]** | https://arxiv.org/abs/2409.13731 ・ https://github.com/openspg/kag | スキーマあり・なしの知識を 1 つに持ち、**グラフと元の断片の相互索引 (mutual index)**、論理式に導かれた推論 | 専門領域で多段 QA が伸びる (2wiki で F1 相対 +19.6%、HotpotQA +33.5%) | OpenSPG の基盤が要る。重い | — |
| GFM-RAG (2025, NeurIPS 2025) **[確]** | https://arxiv.org/abs/2502.01113 | 800 万パラメータの GNN を 60 個の KG (1,400 万 triple) で学習し、見たことのないグラフで問いに依存した検索をする | 微調整なしで別データに移せる、と主張 | Python の学習済みモデルが要る。KG は別途作る | — |
| HyperGraphRAG (2025, NeurIPS 2025) **[検]** | https://arxiv.org/abs/2503.21322 | LLM で n 項の事実を抽出して超辺にする。**超グラフを 2 部グラフの DB に入れ**、entity と超辺を別々にベクトル検索 | 3 つ以上の entity が絡む事実を失わない | 抽出は LLM | 医学・農学・計算機・法律で評価 |

### 2.2 抽出を省く・軽くする系譜 (2025〜2026)

| 名前 (年) | 出典 | 何をするか | 長所 | 短所 | 目安 |
|---|---|---|---|---|---|
| **LinearRAG** (2025, ICLR 2026) **[確]** | https://arxiv.org/html/2510.10114v4 | 関係を抽出しない。passage・文・entity の 3 種のノード (Tri-Graph) を、軽い NER (spaCy) と 2 つの疎行列 C (passage–entity)・M (文–entity) だけで作る。検索は ① 問いの entity から文を介して活性を数回広げる ② passage–entity の 2 部グラフで PPR (damping 0.85、passage の初期値の係数 0.05 前後) | 索引の LLM トークン 0。追加は 分割 + NER + 辺の追加だけ。HippoRAG 2 より高い精度を報告 (HotpotQA 66.5 対 64.3 ほか) | NER の質に依存。日本語は別の手が要る | 2Wiki の索引 250 秒 (HippoRAG 2 は 1,147 秒・入力 4.98 M トークン) |
| E²GraphRAG (2025) **[確]** | https://arxiv.org/html/2505.24226v4 | LLM は要約の木だけ。entity グラフは spaCy と文内の共起で作る。entity→断片・断片→entity の双方向の索引で木とグラフを結ぶ。問いの entity 対が h ホップ以内なら局所、そうでなければ要約の木へ | 索引は GraphRAG の約 10 倍速、検索は LightRAG の 100 倍速 | 精度は「競合する」水準 | — |
| ContextRAG (2026-05) **[確]** | https://arxiv.org/abs/2605.19735 | 抽出なし。断片の埋め込みを residual-quantization k-means で符号化し、ファジィな形式概念分析 (FCA) の束から文脈ノードを作る | UltraDomain 130 課題の索引が LLM 30 回・約 2.2 万トークン | 精度は F1 33.6% で、束のノードの効果は相関の報告にとどまる | — |
| 依存構造による KG (2025) **[検]** | https://arxiv.org/html/2507.03226v2 | 産業用の NLP ライブラリだけで entity・関係を抽出 | LLM で作った KG の 94% の性能 (61.87 対 65.83) | 英語向け | — |
| G2ConS (2025) **[検]** | https://arxiv.org/html/2510.24120v1 | LLM に依らない概念グラフで「中核の断片」を選び、そこだけ既存の GraphRAG に渡す | コスト 80% 減、と報告 | — | — |
| EffiRAG /「構造の値段」(2026-09) **[確]** | https://arxiv.org/abs/2609.18099 | グラフは**関連する断片の場所を見つけるためだけ**に使い、答えは元の文から作る。顕著でない断片は LLM を使わない篩で飛ばす | LightRAG-hybrid に 120 問中 93 問で勝ち、コスト 57% 減 | 小規模の評価 | — |
| KET-RAG **[未確認]** | (検索結果の要約に名前が出ただけ。一次情報は読んでいない) | entity–文書の 2 部グラフと KG の併用、とされる | — | — | — |

### 2.3 KG の構築そのもの (抽出・同定・スキーマ)

| 名前 (年) | 出典 | 何をするか | 設計に効く点 |
|---|---|---|---|
| KGGen (2025) **[確]** | https://arxiv.org/html/2502.09956v2 | ① LLM で entity → 関係 を抽出 ② LLM なしで集約 ③ entity と辺を別々に同定: S-BERT で埋め込み → k-means で 128 個ずつの束 → 各項目に BM25 + 埋め込みの融合で上位 16 件を引き、LLM が重複 (時制・複数形・大文字・略語) を判定して代表名を選ぶ | 「安い候補生成 → LLM の判定」の 2 段。**過剰な統合と統合漏れは残る**、と著者自身が書く。MINE-1 で 66.07% (GraphRAG 47.80%、OpenIE 29.84%) |
| iText2KG (2024, WISE 2024) **[確: abstract]** | https://arxiv.org/abs/2409.03284 | 文書を 1 つずつ足す。Document Distiller → Incremental Entity Extractor → Incremental Relation Extractor → Graph Integrator | 新しい entity を既存の全体と先に照合してから関係を取る順序。照合のしきい値の詳細は未確認 |
| AutoSchemaKG (2025) **[確: abstract]** | https://arxiv.org/abs/2505.23628 | スキーマを与えず、entity と**出来事 (event)** の triple を取り、conceptualization で実例を型へまとめてスキーマを誘導 | 「型は後から誘導する」。5,000 万文書・9 億ノード・59 億辺の規模。人手のスキーマと 92% の一致 |
| DIAL-KG (2026, DASFAA 2026) **[確: abstract]** | https://arxiv.org/abs/2603.20059 | 増分・スキーマなし。triple と event の 2 系統の抽出 → 忠実さと新しさの審査 → スキーマの更新、の閉じた輪 | 「取り込む前に審査する」段を置く |
| LLM による KG 構築のサーベイ (2025-10) **[確: abstract]** | https://arxiv.org/abs/2510.20345 | ontology engineering・knowledge extraction・knowledge fusion の 3 層、schema-based 対 schema-free | 全体の見取り図 |

### 2.4 エージェントの記憶・時間つきの KG

| 名前 (年) | 出典 | 何をするか | 設計に効く点 |
|---|---|---|---|
| **Zep / Graphiti** (2025) **[確]** | https://arxiv.org/html/2501.13956 ・ https://github.com/getzep/graphiti | 3 つの部分グラフ: **episode** (生の入力を失わず保存) ・ **semantic entity** (同定済みの entity と事実の辺) ・ **community** (密に結ばれた entity の束と要約)。事実に 4 つの時刻 (`t_valid` / `t_invalid` = 事実の時間、`t'_created` / `t'_expired` = 記録の時間)。同定は「名前の埋め込みの近傍 + 全文検索」で候補 → LLM が判定。矛盾する新事実が来たら古い辺の `t_invalid` を埋める (消さない)。コミュニティは Leiden でなく **label propagation** (新ノードは隣の多数派に入れ、ときどき全体を作り直す)。検索は cosine + BM25 + 幅優先、並べ替えは RRF・MMR・言及回数・中心ノードからの距離・cross-encoder | 既存の「イベントログ + 作り直せる索引」と同じ思想。LongMemEval で全文投入 60.2% → 71.2%、遅延 約 90% 減。**小さいローカルモデルは構造化出力に失敗しうる**、と README が警告 |
| Mem0 / Mem0^g (2025) **[確: abstract]** | https://arxiv.org/abs/2504.19413 | 会話から要点を抽出・統合・検索。グラフ版は関係の構造を持つ | グラフ版の上乗せは約 2% にとどまる。全文投入に対して p95 遅延 91% 減・トークン 90% 減。ADD / UPDATE / DELETE / NOOP の判定の詳細は未確認 **[記]** |
| A-MEM (2025, NeurIPS 2025) **[確: abstract]** | https://arxiv.org/abs/2502.12110 | Zettelkasten 風。記憶 1 件ごとに文脈の説明・キーワード・タグを LLM が書き、過去の記憶と比べてリンクを張る。新しい記憶が古い記憶の属性を書き換える (memory evolution) | 「入れる時にリンクを張る」。ただし時間・忘却・置き換えの扱いが無い、との後続の批判あり **[検]** |
| MemGPT (2023) → Letta **[確: abstract / Letta は記]** | https://arxiv.org/abs/2310.08560 | OS の仮想記憶にならい、文脈窓の中 (主記憶) と外 (保管) を LLM 自身が出し入れ | チャット欄の「いまの作業文脈」と「保管」の 2 層の考え方 |
| Cognee **[確: README]** | https://github.com/topoteretes/cognee | remember / recall / improve / forget の 4 操作。独自のデータモデルと ontology、GLiNER による LLM なしの抽出、データセット単位の権限 | 「取り込み」と「あとからの強化 (improve)」を別の段にする |

### 2.5 比較評価 —「GraphRAG は本当に効くか」

| 名前 (年) | 出典 | 結論 |
|---|---|---|
| When to use Graphs in RAG / GraphRAG-Bench (Xiang ら, 2025, ICLR 2026) **[確]** | https://arxiv.org/abs/2506.05690 ・ https://arxiv.org/html/2506.05690v3 | **単純な事実の検索**は rerank 付きの素の RAG が同等以上 (小説コーパスで 60.92 対 HippoRAG 2 60.14)。**複雑な推論**は GraphRAG が明確に上 (53.38 対 42.93)。要約・生成は混在。最良は総じて HippoRAG 2。問い合わせ 1 回の文脈トークン: 素の RAG 約 879、HippoRAG 2 約 1,008、Fast-GraphRAG 約 4,204、MS-GraphRAG local 約 3.9 万、global 約 33 万、LightRAG 約 10 万 |
| RAG vs. GraphRAG (Han ら, 2025) **[確]** | https://arxiv.org/html/2502.11371v2 | 1 ホップは RAG、多ホップと時間の問いは GraphRAG。**相補的** (MultiHop-RAG で GraphRAG だけ正解 13.6%、RAG だけ正解 11.6%)。両方の結果を連結すると最良の単独より +6.4 点。**triple だけの KG には答えの entity の約 34% が入っていない**。global search は詳細を失い、答えの無い問いで幻覚する。LLM による判定は提示の順序で結果がひっくり返る |
| In-depth Analysis of Graph-based RAG in a Unified Framework (Zhou ら, 2025, VLDB) **[確: abstract]** | https://arxiv.org/abs/2503.04338 | 12 方式を同じ枠組みで比較し、既存の部品の組み合わせから新しい変種を得た。PDF 本文は読めなかった |
| GraphRAG-Bench (領域別の推論) (2025) **[検]** | https://arxiv.org/pdf/2506.02404 | 上と同名の別論文。GraphRAG の効き目は問いの種類で変わる |
| HippoRAG 2 の索引コストの表 **[確]** | https://arxiv.org/html/2502.14802 | 2.1 の各行に記載 |

### 2.6 個人知識グラフ・PIM・semantic desktop・Zettelkasten の道具

| 名前 (年) | 出典 | 何をするか・何が分かったか |
|---|---|---|
| Personal Knowledge Graphs: A Research Agenda (Balog & Kenter, ICTIR 2019) **[確: abstract]** | https://research.google/pubs/personal-knowledge-graphs-a-research-agenda/ | 公開 KG に載らない「その人に関わる entity」の構造化された資源、という定義。利用者を中心にした蜘蛛の巣の形 |
| An Ecosystem for Personal Knowledge Graphs (Skjæveland ら, AI Open 2024) **[確]** | https://arxiv.org/html/2304.09572v2 | 定義を「所有者 1 人が読み書きの全権と、他者へ見せる権利を持つ KG」に改めた。population / representation & management / utilization の 3 面。未解決: 自由文から新しい述語を見つけること、**文についての文** (来歴・文脈。RDF-star・named graph)、矛盾を含んだままの推論、ノード・関係の単位の細かいアクセス制御 |
| Gnowsis / PIMO (Sauermann ら, ISWC 2006) **[確: abstract]** | https://av.dfki.de/publications/semantic-desktop-2-0-the-gnowsis-experience/ | 教訓: 安定したサービスであること、**利用者個人の見方 (PIMO) を映すこと**、継続した評価。個人の概念の層 (PIMO) と資源の層を**別の保管に分けた**のが重要な決定 **[検]** |
| NEPOMUK (2006〜2008) **[検 + 記]** | https://www-live.dfki.de/fileadmin/user_upload/import/4261_Sauermann2009phd.pdf | DFKI ほか 16 機関の Social Semantic Desktop。RDF・対応付けサービス・アクセス制御。長期の利用評価は少ない |
| Haystack (MIT, 1999〜2004 ごろ) **[確: Wikipedia]** | https://en.wikipedia.org/wiki/Haystack_(MIT_project) | 種類の違う個人情報を RDF で一元化し、利用者が見せ方を組み替える PIM |
| MyLifeBits (Bell・Gemmell・Lueder, 2001〜) **[確: Wikipedia]** | https://en.wikipedia.org/wiki/MyLifeBits | 文書・メール・閲覧した Web・通話・写真を全部ためる。全文検索・注釈・リンク。「ためるのは易しく、使うのが難しい」**[記]** |
| Roam / Logseq / Obsidian / Tana **[検: 多くは製品比較の記事]** | https://thesweetsetup.com/obsidian-vs-roam/ ・ https://www.glukhov.org/post/2025/11/obsidian-vs-logseq-comparison/ ・ https://dev.to/pickuma/tana-review-an-outliner-based-pkm-tool-that-thinks-in-graphs-8l8 | Roam: **ブロックが参照と埋め込みの単位**で、どのブロックにも番地がある。バックリンクは保存せず索引から出す。Logseq: 同じモデルをローカルのファイルで。Obsidian: ファイルが単位、ブロック参照は `^id` で従。Tana: **supertag = ノードに型 (スキーマ) を付ける** |

### 2.7 言語をまたぐ同定

| 名前 (年) | 出典 | 設計に効く点 |
|---|---|---|
| MaGiX (EMNLP 2025 Findings) **[確: abstract]** | https://aclanthology.org/2025.findings-emnlp.279/ | 英語–ベトナム語の GraphRAG。entity に細かい**属性の記述**を付け、言語をまたぐ **cross-synonym edge** で結ぶ。多言語の埋め込みを対照学習で調整。「多言語での graph 検索はほぼ未踏」と著者 |
| Graph Fusion Across Languages using LLMs (2026-03) **[確: abstract]** | https://arxiv.org/abs/2603.21248 | triple を自然文に直して LLM に entity と関係の対応を取らせ、グラフを 1 つずつ足し込む。DBP15K。定量値は abstract に無い |
| MDER-DR (2026-03) **[確: abstract]** | https://arxiv.org/abs/2603.11223 | triple の記述と **entity ごとの要約**を索引時に作り、辺を辿らずに検索。言語をまたいでも頑健、と主張 |
| mGENRE (TACL) **[検]** | https://doi.org/10.1162/tacl_a_00460 | 言語に依らない KB (言語ごとの名前を entity にまとめる)。日本語 Wikinews のリンクの約 25% は対応する英語ページが無い |
| MELO (2024) **[検]** | https://arxiv.org/pdf/2410.08319 | 多言語の entity linking の評価で bge-m3 を基準の 1 つに使う。課題ごとの差が大きい |
| 日本語 EL の資源 (NICT, 2026-03) **[検]** | https://arxiv.org/html/2603.29336v1 | 日本語の entity linking の評価資源はまだ少ない |

### 2.8 コミュニティの増分更新

| 名前 (年) | 出典 | 要点 |
|---|---|---|
| DF Leiden (Sahu, 2024) **[検]** | https://arxiv.org/html/2405.11658v4 ・ https://arxiv.org/html/2410.15451v1 | 辺の追加・削除の束に対して、影響を受ける頂点だけを処理。最も単純な Naive-dynamic (前回の所属から始める) でも静的 Leiden の 1.14 倍速 |
| HIT-Leiden (2026) **[確: abstract]** | https://arxiv.org/abs/2601.08554 | 既存の増分 Leiden は小さな更新でも仕事量に上限が無い、と解析。階層を保って影響範囲を絞り、最大 5 桁の高速化を主張 |
| Zep の label propagation **[確]** | https://arxiv.org/html/2501.13956 | 新ノードを隣の多数派のコミュニティに入れる。ずれが溜まるので定期的に作り直す |

---

## 3. 比較と選び方

### 3.1 今回の前提から出る判断の基準

- **1 人・ローカル**: 索引のコストはローカル LLM の時間で払う。PL の高いデータはクラウドに出せないので、「全断片に LLM」の方式は最も量の多いデータ (メール段落) でいちばん使えない。
- **構造のある部分グラフをすでに持っている**: スライド用 KG の概念ノードは LLM と人手を経た質の高い抽出結果である。これを捨てて全体を抽出し直すのは損である。RAPTOR の「内容のクラスタで木を作る」も不要で、文書の節・スレッド・トピックという自然な木がすでにある。
- **増え続ける**: 追加のたびに全体を作り直す部分があってはならない。nano-graphrag は挿入のたびにコミュニティ報告を作り直し、GraphRAG は LightRAG 論文の見積りでコミュニティ報告の再生成に 約 1,399 × 2 × 5,000 トークンが要る。
- **段ごとの権限**: LLM が書いた派生物 (要約・profile・triple) は、入力のうち最も高い PL を引き継ぐ。先に書いておく派生物が多いほど、段ごとの複製が増える。
- **WL**: Python の学習済みモデルに依る方式 (GFM-RAG、spaCy の NER) は直接は使えない。疎行列の積と PPR は WL の `SparseArray` で素直に書ける。

### 3.2 採るもの・採らないもの

| 方式 | 採る部分 | 採らない部分と理由 |
|---|---|---|
| GraphRAG | 「集合 (コミュニティ) に要約を付け、広い問いはそこから答える」という考え。local search の「entity から関連する断片へ」 | 全断片の LLM 抽出、要約の先書き、global の map-reduce。コスト・増分・権限の 3 つで合わない |
| LazyGraphRAG | **索引時は LLM なし**。問い合わせ時の関連判定を回数の予算で縛る。コミュニティを best-first で辿る | — (これを既定の方針にする) |
| DRIFT | チャット欄で「集合の要約から粗い答え + 追い質問 → 局所検索」 | 既定の検索経路にはしない (LLM の回数が多い) |
| LightRAG | 増分 = 和集合。問いを low-level (概念) と high-level (集合・主題) の 2 種のキーワードに分ける | 全断片の LLM 抽出と profile の先書き |
| HippoRAG 2 | **passage をノードにして PPR に入れる**。synonym edge。種の重みづけ (概念の種 + 全 passage に小さい重み)。種が取れなければ埋め込み検索へ落とす | 全 passage の OpenIE。recognition memory (LLM の絞り込み) は任意の追加 |
| LinearRAG | **関係を抽出しない**。passage–概念・文–概念の疎行列。追加は行と列を足すだけ | spaCy の NER (日本語と WL に合わない → 4.4 の辞書照合に置き換える) |
| E²GraphRAG | entity→断片・断片→entity の双方向の索引。「問いの概念どうしが近ければ局所、遠ければ要約へ」の切り替え | LLM の要約の木の先書き (既存の文書構造で代える) |
| RAPTOR | 木の全段を 1 つの索引で引く (collapsed tree) | 内容のクラスタによる木 |
| KAG | グラフと断片の相互索引。スキーマあり (スライド KG) とスキーマなし (メール) の同居 | 論理式の推論、OpenSPG |
| GFM-RAG | なし (動向を見るだけ) | WL から使えない。KG は別に要る |
| KGGen | 同定の 2 段 (融合検索で候補 → LLM が判定)。別名の表 | グラフ全体の再クラスタ |
| iText2KG | 新しい entity を先に既存の全体と照合する順序 | 全文書の LLM 抽出 |
| AutoSchemaKG / DIAL-KG | 型はあとから誘導する。取り込む前に審査する段 | Web 規模の仕掛け |
| Graphiti / Zep | episode / entity / community の 3 層。2 本の時間軸。消さずに無効化。同定の 2 段。label propagation。RRF・MMR・中心からの距離による並べ替え | Neo4j への依存。episode ごとの LLM 抽出 |
| A-MEM | 入れる時に近傍と比べてリンクの候補を作る。ノードにキーワード・タグ・文脈の説明 | **古いノードの書き換え** (追記だけのログと合わない。取り消せない) |
| Mem0 | 候補に対する「足す・改める・無効にする・何もしない」の判定をイベントの種類にする | グラフ版そのもの (上乗せが小さい) |
| MemGPT / Letta | チャット欄の文脈を「いまの焦点 (窓の中)」と「保管」に分ける | LLM に記憶の出し入れを任せきること |
| PKG の研究 | 所有者の管理、来歴、文についての文 (辺を第一級にする) | OWL の推論 |
| semantic desktop | 個人の概念の層と資源の層を分ける (PIMO)。資源に安定した番地 | 重い ontology と手作業の注釈 |
| Roam / Tana | ブロック単位の安定した番地。バックリンクは索引から導く。集合ノードに型 | — |
| HyperGraphRAG | 超辺 = ノード、所属 = 2 部グラフ | LLM による n 項の抽出の全面適用 |

### 3.3 コストの見積り (著者の表からの外挿。仮定つき)

HippoRAG 2 論文の表 (11,656 passage) を 1 passage あたりに直すと、入力 / 出力トークンは GraphRAG 約 9,900 / 3,100、LightRAG 約 5,900 / 1,600、HippoRAG 2 約 790 / 260、RAPTOR 約 150 / 17、LinearRAG・LazyGraphRAG 0 となる。
メール段落を仮に 25 万 passage とすると (この数は仮定)、GraphRAG は入力 約 25 億・出力 約 7.7 億トークン、HippoRAG 2 でも入力 約 2 億・出力 約 6,400 万トークンになる。ローカル LLM の出力を毎秒 50 トークンとすると、HippoRAG 2 の出力だけで約 15 日、GraphRAG は約 180 日の連続運転に当たる。
これに対し、提案する方式で LLM を使うのは「概念ノード (1 万の桁) の別名づけ」「同定の灰色の帯」「deck 1 つあたり数百件のリンク候補の判定」だけで、deck 1 つの追加につき 10〜20 万トークンの桁に収まる (1 判定 600 トークン × 250 件の見積り)。

---

## 4. 設計への具体的な提案

### 4.1 ノードの層

| 層 | ノードの種類 | 例 | 作り方 | LLM |
|---|---|---|---|---|
| L0 Source | 原本 | PDF、mbox、ML の過去ログ、.nb ファイル | 取り込み時に決まる | なし |
| L1 Container | 入れ物 | 論文、deck、ノートブック、メールのスレッド、ML のトピック | 既存の構造 | なし |
| L2 Fragment | 断片 | 節、スライド、セルの群、メッセージ、段落、図、式 | 既存の構造 (スライド KG の節・図・式、メールの段落分解) | なし |
| L3 Concept | 概念・実体 | 概念、手法、人、組織、論文 (実体として)、記号 | ① スライド KG の概念ノードをそのまま ② 2 つ以上の入れ物にまたがる語の候補 | ①は済み。②は昇格の判定だけ任意 |
| L4 Set | 集合 (超辺) | タグ、プロジェクト、SameAs の束、コミュニティ、作業セッション、引用の文脈 | 規則・統計・所有者の操作 | 要約だけ、要る時に |

- L1・L2 は文書の木 (`Contains`・`Precedes`) で、**やり直しの要らない決定的な層**である。Zep の episode、PIMO の資源の層に当たる。
- L3 は PIMO の「個人の概念の層」に当たる。スライド KG の概念ノードは deck ごとの局所ノードのまま残し、deck をまたぐ同一性は L4 の SameAs の束で表す。
- L2 と L3 は `Mentions` の 2 部グラフで結ぶ (HippoRAG 2 の `contains`、LinearRAG の行列 C・M、KAG の相互索引)。
- ノードの番地は入れ物の中で安定なものにする (Roam のブロック UID に当たる)。ノートブックのセルは `CellTags` か `CellID`、無ければ内容のハッシュ + 位置。`ExpressionUUID` が保存をまたいで安定かは要確認 **[記]**。

### 4.2 辺と超辺 — イベントログの形

辺はすべて「役割つきの成員を持つ集合」として 1 つの形で持つ。2 項の辺は成員 2 つの特別な場合である。こうすると辺そのものにタグ・要約・来歴を付けられる (PKG サーベイの「文についての文」)。

```json
{"ev":"EdgeAdded", "id":"e:…", "kind":"Cites|Mentions|SameAs|Supports|DiscussedIn|Session|Community|Tag|…",
 "members":[{"node":"kg://deckA/c12","role":"src"},{"node":"kg://mail/2019/…#p3","role":"dst"}],
 "status":"Deterministic|Suggested|Accepted|Rejected|Invalidated",
 "weight":1.0, "conf":0.82,
 "tValid":"2019-05-10", "tInvalid":null,          // 事実の時間 (メールの日付、発表日、セッションの時刻)
 "tCreated":"2026-12-26T10:00", "tExpired":null,  // 記録の時間
 "prov":{"by":"rule|model|owner","rule":"doi-match","model":"…","evidence":["…#p3:120-180"]},
 "pl":0.6}                                         // = 成員と根拠の PL の最大値
```

- **追記だけ。** 取り消しは `EdgeInvalidated` (`tInvalid`・`tExpired` を埋める)、所有者の不採用は `EdgeRejected` として残す (同じ候補を二度出さないための負の記憶)。
- **双方向の辺は 1 本だけ保存する。** 引用と被引用は同じ `Cites` の辺の 2 つの読み方で、逆向きは接続行列の転置から出す (Roam のバックリンクと同じ)。
- 索引 (WXF) は疎な接続行列 `B` (行 = ノード、列 = 辺・集合) と、種類ごとの重みの表。`B` の 3 つ組 (行・列・値) を追記し、`SparseArray` を作り直す。

### 4.3 LLM を使う段と使わない段

| 段 | いつ | 中身 | LLM | PL の扱い |
|---|---|---|---|---|
| A. 構造の取り込み | 取り込み時、必ず | 文書の木、断片、決定的なリンク (DOI・arXiv 番号・URL・Message-ID・In-Reply-To・内部 URI・同じ SourceId) | なし | 原本の PL |
| B. 語彙の照合 | 取り込み時、必ず | 概念の語彙 (ラベル + 別名) を断片に辞書照合 → `Mentions`。語の候補の統計 | なし | 断片の PL |
| C. 埋め込み | 取り込み後、背景で | bge-m3 (ローカル) で概念・集合・節・断片 | 生成 LLM なし | ローカルなので全段で可。保管は段ごと |
| D. グラフの統計 | 追加のたび (軽い) + 夜間 (全体) | 共起、label propagation、コミュニティ、PPR 用の行列 | なし | 段ごとのマスク |
| E. 別名づけ | 概念ノードが増えた時、まとめて | 概念ラベルの日英の別名・略語の候補 | 軽い (概念 1 つ 1 回) | ラベルの PL でローカル / クラウドを分ける |
| F. 同定の判定 | 灰色の帯だけ | 候補の対が同じものか | 軽い | 対の PL の最大値 |
| G. リンク候補の判定 | deck・ノートの追加後、背景で | 上位 K 件の候補に関係の種類と根拠を付ける | 軽い (K ≤ 5〜10) | 同上 |
| H. 集合の要約 | 所有者が開いた時 | コミュニティ・セッション・束の要約。キャッシュ | 遅延 | 成員の PL の最大値ごとに別のキャッシュ |
| I. 深掘り | 所有者が「ここを詳しく」と指示した領域だけ | その領域の断片から triple・n 項の事実を抽出 | 遅延 | 同上 |
| J. チャット欄 | 問い合わせ時 | 関連判定を予算の回数だけ (LazyGraphRAG)、追い質問 (DRIFT) | 遅延 | 文脈に入る断片の PL で送り先を決める |

A〜D だけで the KG は成立し、検索も「現在地」も動く。E〜J は足し算で、止めても壊れない。

### 4.4 構造のある部分グラフと、構造のない断片 (メール段落・トピック) の融合

**語彙 (lexicon) の作り方**

1. 種: すべてのスライド KG の概念ノードのラベル。
2. 別名: (a) 翻訳ノートと本文の「日本語 (English)」「English (日本語)」の括弧書きを正規表現で採る。(b) 論文の段落とその翻訳の段落の対応から、片方の語ともう片方の語の共起 (Dice 係数など) で対訳の候補を出す。(c) 段 E の LLM の提案。(c) は**コーパスに 1 回以上現れるものだけ**を採り、来歴に `by: model` を残す。
3. 新しい語の候補 (LazyGraphRAG の名詞句抽出の日本語版): カタカナの連続 (3 字以上)、漢字の連続 (2 字以上)、英字の語の列・頭字語、「〜法」「〜モデル」の型。入れ物をまたぐ文書頻度で採点し、**2 つ以上の入れ物に現れたものだけ**を概念の候補にする。入れ物の中だけで閉じる語は、KG をまたぐ辺の役に立たないので作らない。

**照合**

- 既存の n-gram の BM25 索引の postings を使う。別名の文字列の n-gram の postings の積集合を取り、該当する断片だけ `StringContainsQ` で確かめる。照合のコストは一致の数に比例する。
- 英字は大文字小文字を無視し語の境界で照合する。日本語は最長一致を優先し、包含される語 (「知識グラフ」⊂「個人知識グラフ」) は両方に張って短い方の重みを下げる。
- 重み: `w(p,c) = tf(p,c) · log(N / df(c))` を断片の長さで正規化する。`df` が大きすぎる語 (どの入れ物にも出る語) は橋にならないので、上限を置くか外す。
- メールは**引用された本文・署名・定型文を先に除く**。同じ段落が何十通にも現れると、その段落に含まれる語が PPR のハブになる。

**スライド KG の辺** (`Supports`・`Precedes` など) は L2・L3 の中の辺としてそのまま入れる。メール段落には関係の辺を作らない (LinearRAG の relation-free)。必要になった領域だけ段 I で深掘りする。

### 4.5 entity の同定 — 日本語と英語が混じる場合

統合はしない。対を `SameAs` の辺で結び、連結成分を L4 の「同一の束」として扱う。誤りは辺 1 本の無効化で戻せる。

```
Canon(s)      = 小文字化 ∘ NFKC ∘ 長音・中黒・空白の統一 ∘ 全角/半角の統一
段 1 (決定的)  : DOI・arXiv 番号・URL・メールアドレス・Canon が完全に一致           → status = Deterministic
段 2 (別名表)  : 括弧書きと対訳段落から採った日英の対                              → Deterministic (規則の名前を来歴に)
段 3 (候補)    : cand(c) = RRF( BM25(ラベル + 別名), 埋め込み近傍(ラベル + 1 行の説明) ) の上位 16 件
                 s ≥ θ_hi → Suggested (高)    θ_lo ≤ s < θ_hi → 段 4 へ    s < θ_lo → 捨てる
段 4 (LLM)     : 「同じ概念か / 上位・下位か / 別か」を、両方の説明と出現例 1〜2 文を見せて判定  → Suggested + conf + 根拠
段 5 (所有者)  : 束の単位で採否。採用された束だけを PPR の重み 1 の辺として使う。Suggested は重み = conf × 係数
```

- 埋め込みは**ラベルだけでなく「ラベル + 1 行の説明」**に対して取る (MaGiX の属性の記述、Zep の名前 + 要約)。短いラベルだけでは多言語の埋め込みが不安定である。
- しきい値 `θ_hi`・`θ_lo` は言語の対 (日–日、英–英、日–英) ごとに較正する。HippoRAG 2 の 0.8 は NV-Embed-v2 の値で、bge-m3 にそのまま使えない。較正は段 1・2 の決定的な対を正解にして行える。
- 公開の概念は、多言語のラベルを持つ外部の ID (Wikidata の QID) に留める手もある。ただし外部への照会になるので PL の低いラベルに限る。WL の `WikidataSearch`・`WikidataData` で引けるはずだが今回は確かめていない **[記]**。
- 同姓同名や一般名詞の人名は、メールアドレスや所属の文脈が合う時だけ結ぶ。

### 4.6 KG をまたぐ辺 — 候補生成と判定

```
OnContainerAdded(K):                      # deck・ノートブック・スレッドが足された / 変わった
  units = K の節ノードと概念ノード          # 段落 1 つずつではなく、意味のまとまりの単位で
  for u in units:
     if 決定的なリンクがすでにある相手は除く
     cand = RRF( BM25(u), Dense(u), PPR(seed = u) )  ただし K の外、PL の段 ≤ 判定に使う LLM の上限
     cand = MMR で入れ物ごとの偏りを抑える → 上位 K 件 (5〜10)
     cand から、過去に Rejected だった対を除く
     for v in cand:  (LLM の予算がある時だけ)
        judge(u, v) → {kind ∈ {SameConcept, Elaborates, UsesSameMethod, DiscussedIn, Contradicts, None},
                        conf, evidence = 両側の文の範囲}
        kind ≠ None なら EdgeAdded(status = Suggested, …)
```

- 候補の計算に使ってよい辺は `Deterministic` と `Accepted` と内容だけにする。**`Suggested` の辺を種にして次の候補を作らない** (類似の連鎖でまとまりが崩れるのを防ぐ。既存の運用方針「決定的なリンクを優先・類似は候補止まり・連鎖させない」と同じ)。
- メールと ML トピックは、段落でなく**スレッド・トピックの単位**で `DiscussedIn` の候補にし、根拠として段落の番地を持たせる。「まとまりのない段落を直接見せない」という要件に合う。
- 入れ物の対ごと (deck↔deck、deck↔メール、deck↔トピック) に採用率を記録し、K としきい値を別々に調節する。
- LLM の出力は列挙値と短い JSON に限り、検証に落ちたら「判定なし」として捨てる (小さいローカルモデルは構造化出力に失敗しうる)。

### 4.7 検索 — 異種グラフの上の Personalized PageRank

ノード集合 `V = F ∪ C ∪ S` (断片・概念・集合)。重みつきの隣接行列 `A` を次の塊から組む。

| 塊 | 中身 | 重み |
|---|---|---|
| `A_FC` | `Mentions` | 4.4 の `w(p,c)` |
| `A_FF` | `Contains`・`Precedes`・返信・`Cites` | 種類ごとの係数 |
| `A_CC` | スライド KG の関係の辺、`SameAs` | 係数 × conf |
| `A_·S` | 集合への所属 (超辺の星形展開) | `1 / log(1 + |e|)` (大きい集合が支配しないように) |

`P = D⁻¹A` (行の正規化) として `π = (1 − α) r + α Pᵀ π` を反復する。`α` は 0.5 (HippoRAG 2) から 0.85 (LinearRAG) の間で、hold-out の再現率で決める。

- 種 `r`: 問いに一致した概念 (BM25・埋め込みの得点) + 全断片に小さい重み (埋め込みの類似 × 0.05) + **いま開いているノートブックの集合** (作業セッションの超辺)。最後の項だけにすれば「現在地」の推定になる。
- 種が 1 つも取れない時は PPR を回さず、BM25 + 埋め込みの結果を返す (HippoRAG 2 の退避)。
- 最終の順位は `RRF(BM25, Dense, PPR)`。グラフの段は足し算で、外せる。
- 権限: 段 τ の検索は、PL > τ の行と列を落とした `A` で回す。クラウドの LLM に渡す文脈は、必ずその段の行列で計算した結果だけから作る。
- 規模の目安 (仮定): ノード 5 × 10⁵、非零 5 × 10⁶ なら、疎行列とベクトルの積は 1 回 数十 ms、α = 0.5 で 20 回反復して 1 秒以内。サブカーネルで回し、FE には結果だけ渡す。局所だけを触る近似 (push 法 **[記]**) にすれば焦点の移動に追従しやすい。

### 4.8 集合・コミュニティ

- **既存の入れ物がそのまま第 1 段のコミュニティである** (deck・節・スレッド・トピック)。全ノードに Leiden をかける必要はない。
- 入れ物をまたぐコミュニティは **L3 の概念の層だけ**で求める。辺の重みは「同じ断片・同じ節に現れた回数」と `SameAs`・関係の辺。ノード数は 1 万〜10 万の桁で、夜間に全体を計算し直しても軽い。
- 追加の時は、新しい概念を隣の多数派のコミュニティに入れる (label propagation)。夜間の全体計算の後、前回の集合との Jaccard 係数で対応を取り、**ID を引き継ぐ** (ID が変わると、付けたタグと要約が迷子になる)。
- 要約は先に書かない。開いた時に作り、キー `(集合の ID, 成員のハッシュ, PL の段, モデル)` でキャッシュする。成員の変化が小さい (Jaccard ≥ 0.8 など) 間は古い要約を「古い」印つきで見せる。
- WL の `FindGraphCommunities` にどの方式があるか (Leiden の有無) は今回確かめていない **[記]**。無ければ Louvain 系か自前の label propagation で足りる。

### 4.9 増分更新

| 対象 | 追加の時 | 定期 |
|---|---|---|
| イベントログ | 追記。内容のハッシュが同じ断片は飛ばす | — |
| BM25 | postings の追記 | 断片化が進んだら作り直し |
| `Mentions` | 新しい断片 × 既存の語彙、新しい語彙 × 既存の断片 (postings 経由) | — |
| 埋め込み | 新しいノードだけ。モデル名をキーに含める | モデルを替えた時は全部 |
| 接続行列 | 3 つ組の追記 → `SparseArray` を組み直す (数秒) | — |
| コミュニティ | label propagation で差し込む | 夜間に全体 + ID の引き継ぎ |
| LLM の派生物 | 触れた集合だけ「古い」印 | 開かれた時に作り直す |
| 変更・削除 | 無効化のイベント。影響する `Mentions` と候補を引き直す | — |

### 4.10 権限の段

- ノード・辺・集合・派生物のすべてに PL を持たせ、**派生物の PL = 入力の PL の最大値**とする。`SameAs` の辺 1 本でも、PL の高い断片の存在を漏らしうる。
- 物理的な保管は 1 つにし、段ごとのマスク (どの行・列を使うか) で見え方を作る。段ごとに別に持つのは、(a) 埋め込みの配列、(b) LLM の派生物のキャッシュ、(c) クラウドに出してよい段の統計 (文書頻度・PPR の得点) の 3 つ。
- 文書頻度や PPR の得点は、隠れているノードの存在を数値として漏らす。クラウドの LLM に渡す順位と数値は、その段のマスクの下で計算し直したものに限る。
- 先書きの派生物を減らす方針 (4.3) が、段ごとの複製の量をそのまま減らす。

### 4.11 UI への含意 (この主題から言える範囲)

- 補助 View の既定の中身は、焦点の入れ物から見た (1) 決定的なリンク、(2) 採用済みの辺、(3) 提案 (採否のボタンつき)、の 3 段にする。提案は入れ物の単位 (deck・スレッド・トピック) でまとめ、根拠の段落は開いた時に見せる。
- 検索欄 = 4.7 の融合検索。チャット欄 = LazyGraphRAG の予算つきの関連判定 + DRIFT 風の追い質問。文脈は「焦点の集合」と「保管」の 2 層 (MemGPT) にし、文脈に入った断片の PL で送り先の LLM を決める。
- 「ここを詳しく」のボタンが段 I (その領域だけの triple 抽出) を起動する。全体図の上では、深掘り済みの領域が濃く見える。

### 4.12 評価の方法

| 番号 | 測るもの | 方法 | 目安 |
|---|---|---|---|
| E1 | 候補生成の再現率 | 入れ物をまたぐ決定的・採用済みの辺の 2 割を隠し、BM25 / 埋め込み / PPR / RRF の recall@10 を比べる | グラフの段が融合に上乗せを出さなければ外す |
| E2 | 提案の採用率 | 所有者の採否のログを、関係の種類と入れ物の対ごとに集計 | K = 5 で 5 割以上を目標に、しきい値を動かす |
| E3 | 同定の適合率 | `SameAs` を段・言語の対ごとに 100 件抜き取り | 自動で `Suggested (高)` に入れる帯は 95% 以上 |
| E4 | 構造の値段 | 採用された辺 1 本あたりの LLM トークンと秒数。取り込み 1 件あたりの時間 | 月ごとに記録 |
| E5 | 応答 | View の更新、PPR、検索の時間 | キャッシュからは 1 秒以内、FE の 6 秒に触れない |
| E6 | 切り分け | 概念の層あり / なし (断片の近傍だけ)、`SameAs` あり / なしで E1 を比べる | 効かない層は持たない |

LLM に優劣を判定させる評価は、提示の順序で結果が変わる (Han ら) ので主にしない。

---

## 5. 落とし穴と未解決の問題

1. **ハブ。** 一般的な語の概念ノードと、何度も引用されるメール段落が PPR を支配する。文書頻度による減衰、次数の上限、引用・署名の除去が要る。LinearRAG もしきい値による刈り込みを入れている。
2. **過剰な同定は統合漏れより害が大きい。** KGGen の著者も過不足が残ると書いている。束に入れるのは提案止まりにし、所有者の採用で確定させる。
3. **グラフは万能でない。** 単純な検索では素の RAG が勝つ (GraphRAG-Bench、Han ら)。グラフなしの経路を既定に残す。
4. **LLM が書いた triple は事実を落とす。** triple だけの KG には答えの entity の約 34% が無い (Han ら)。元の断片を必ず手元に残し、答えは元の文から作る (EffiRAG の主張も同じ)。
5. **ローカル LLM の構造化出力。** Graphiti の README は小さいモデルで取り込みが失敗しうると警告する。判定は列挙値に絞り、失敗は「判定なし」にする。
6. **埋め込みモデルの入れ替え。** 入れ替えると全ベクトルを作り直す (LightRAG の README)。キャッシュのキーにモデル名を入れ、しきい値も較正し直す。
7. **コミュニティの不安定さ。** 作り直しのたびに集合が変わると、タグと要約の付け先が動く。ID の引き継ぎの規則 (分裂・併合の扱い) は未解決で、実データで決める必要がある。
8. **時間。** メールの内容は「その時点での理解」である。事実の時間 (`tValid`) を検索の絞り込みと並べ替えに使う設計は、まだ評価の裏づけが薄い。
9. **日本語の語の切り出し。** 文字種の連続と統計だけでは、ひらがなを含む術語や複合語の境界を取りこぼす。語彙の種 (スライド KG) が届かない領域では再現率が落ちる。
10. **日英の埋め込みの類似度。** 言語をまたぐ対の類似度の分布は同一言語の対と違う (経験則 **[記]**)。日本語の entity linking の評価資源は少ない (NICT 2026) ので、自分のデータで較正するしかない。
11. **派生物からの漏れ。** `SameAs`・コミュニティ・統計値が PL の高いデータの存在を示す。段ごとのマスクで計算し直す原則を、すべての派生物に適用する必要がある。
12. **超辺の大きさの偏り。** 成員が数千のタグと数個のセッションを同じ重みで扱うと PPR が歪む。`1 / log(1 + |e|)` は出発点で、較正が要る。
13. **A-MEM 型の「古いノードの書き換え」は入れない。** 置き換え・忘却の規則が無いと、誤りが静かに広がる (後続の批判)。
14. **評価データの偏り。** E1 の正解は決定的な辺なので、「言葉は違うが同じ考え」という本当に欲しい辺を過小評価する。E2 (所有者の採否) を並行して溜める必要がある。

---

## 6. 参考文献

### 6.1 取得して中身を確かめたもの

- Edge et al. (2024) From Local to Global: A Graph RAG Approach to Query-Focused Summarization — https://arxiv.org/abs/2404.16130
- Microsoft GraphRAG 文書: Default Dataflow — https://microsoft.github.io/graphrag/index/default_dataflow/ / DRIFT Search — https://microsoft.github.io/graphrag/query/drift_search/
- Microsoft Research (2024-11-25) LazyGraphRAG: Setting a new standard for quality and cost — https://www.microsoft.com/en-us/research/blog/lazygraphrag/
- Guo et al. (2024) LightRAG — https://arxiv.org/html/2410.05779v3 / README — https://github.com/HKUDS/LightRAG
- nano-graphrag README — https://github.com/gusye1234/nano-graphrag
- fast-graphrag README — https://github.com/circlemind-ai/fast-graphrag
- Gutiérrez et al. (2025, ICML) From RAG to Memory (HippoRAG 2) — https://arxiv.org/html/2502.14802 / README — https://github.com/OSU-NLP-Group/HippoRAG
- Sarthi et al. (2024) RAPTOR — https://arxiv.org/abs/2401.18059
- Liang et al. (2024) KAG — https://arxiv.org/abs/2409.13731
- Luo et al. (2025, NeurIPS) GFM-RAG — https://arxiv.org/abs/2502.01113
- Zhuang et al. (2025, ICLR 2026) LinearRAG — https://arxiv.org/html/2510.10114v4
- E²GraphRAG (2025) — https://arxiv.org/html/2505.24226v4
- Prosvirnin et al. (2026) ContextRAG — https://arxiv.org/abs/2605.19735
- Zhang et al. (2026) When Is Graph Structure Worth Its Cost? — https://arxiv.org/abs/2609.18099
- Mo et al. (2025) KGGen — https://arxiv.org/html/2502.09956v2
- Lairgi et al. (2024, WISE) iText2KG — https://arxiv.org/abs/2409.03284
- Bai et al. (2025) AutoSchemaKG — https://arxiv.org/abs/2505.23628
- Bao et al. (2026, DASFAA) DIAL-KG — https://arxiv.org/abs/2603.20059
- Bian (2025) LLM-empowered knowledge graph construction: A survey — https://arxiv.org/abs/2510.20345
- Rasmussen et al. (2025) Zep: A Temporal Knowledge Graph Architecture for Agent Memory — https://arxiv.org/html/2501.13956 / Graphiti README — https://github.com/getzep/graphiti
- Mem0 (2025) — https://arxiv.org/abs/2504.19413
- Xu et al. (2025, NeurIPS) A-MEM — https://arxiv.org/abs/2502.12110
- Packer et al. (2023) MemGPT — https://arxiv.org/abs/2310.08560
- Cognee README — https://github.com/topoteretes/cognee
- Xiang et al. (2025, ICLR 2026) When to use Graphs in RAG (GraphRAG-Bench) — https://arxiv.org/abs/2506.05690 / https://arxiv.org/html/2506.05690v3
- Han et al. (2025) RAG vs. GraphRAG: A Systematic Evaluation and Key Insights — https://arxiv.org/html/2502.11371v2
- Zhou et al. (2025) In-depth Analysis of Graph-based RAG in a Unified Framework — https://arxiv.org/abs/2503.04338 (abstract のみ)
- Lin et al. (2026) Maintaining Leiden Communities in Large Dynamic Graphs (HIT-Leiden) — https://arxiv.org/abs/2601.08554
- Balog & Kenter (2019, ICTIR) Personal Knowledge Graphs: A Research Agenda — https://research.google/pubs/personal-knowledge-graphs-a-research-agenda/
- Skjæveland et al. (2024, AI Open) An Ecosystem for Personal Knowledge Graphs — https://arxiv.org/html/2304.09572v2
- Sauermann et al. (2006, ISWC) Semantic Desktop 2.0: The Gnowsis Experience — https://av.dfki.de/publications/semantic-desktop-2-0-the-gnowsis-experience/
- MyLifeBits — https://en.wikipedia.org/wiki/MyLifeBits / Haystack — https://en.wikipedia.org/wiki/Haystack_(MIT_project)
- MaGiX (EMNLP 2025 Findings) — https://aclanthology.org/2025.findings-emnlp.279/
- Kyaw et al. (2026) Graph Fusion Across Languages using LLMs — https://arxiv.org/abs/2603.21248
- Campi et al. (2026) MDER-DR — https://arxiv.org/abs/2603.11223

### 6.2 検索結果で存在を確かめたもの (本文は未読)

- HippoRAG (2024) — https://arxiv.org/html/2405.14831v3
- HyperGraphRAG (2025, NeurIPS) — https://arxiv.org/abs/2503.21322
- GraphRAG-Bench: Challenging Domain-Specific Reasoning (2025) — https://arxiv.org/pdf/2506.02404
- Efficient Knowledge Graph Construction and Retrieval from Unstructured Text for Large-Scale RAG Systems (2025) — https://arxiv.org/html/2507.03226v2
- Graph-Guided Concept Selection for Efficient RAG (G2ConS, 2025) — https://arxiv.org/html/2510.24120v1
- DyG-RAG (2025) — https://arxiv.org/pdf/2507.13396
- Sahu (2024) A Starting Point for Dynamic Community Detection with Leiden Algorithm — https://arxiv.org/html/2405.11658v4 / Heuristic-based Dynamic Leiden — https://arxiv.org/html/2410.15451v1
- VLDB 版 (Zhou et al.) — https://www.vldb.org/pvldb/vol18/p5623-zhou.pdf (PDF を読めなかった)
- Sauermann (2009) 博士論文 (NEPOMUK・PIMO の記述) — https://www-live.dfki.de/fileadmin/user_upload/import/4261_Sauermann2009phd.pdf
- mGENRE (TACL) — https://doi.org/10.1162/tacl_a_00460 / mLUKE — https://arxiv.org/pdf/2110.08151 / MELO — https://arxiv.org/pdf/2410.08319
- 日本語の entity linking の注釈つきコーパス (NICT, 2026) — https://arxiv.org/html/2603.29336v1
- Roam・Logseq・Obsidian・Tana の比較記事 — https://thesweetsetup.com/obsidian-vs-roam/ ・ https://www.glukhov.org/post/2025/11/obsidian-vs-logseq-comparison/ ・ https://dev.to/pickuma/tana-review-an-outliner-based-pkm-tool-that-thinks-in-graphs-8l8 ・ https://discuss.logseq.com/t/what-are-the-biggest-differences-between-tana-and-logeq/13579

### 6.3 記憶だけで書いたもの (URL なし。使う前に確かめること)

- Leiden 法 (Traag・Waltman・van Eck, 2019)、label propagation (Raghavan ら, 2007)、Personalized PageRank (Haveliwala, 2002)、push 法による局所 PageRank (Andersen・Chung・Lang, 2006)、Reciprocal Rank Fusion (Cormack ら, 2009)、MMR (Carbonell & Goldstein, 1998)、C-value による術語抽出 (Frantzi & Ananiadou)
- Memex (Bush, 1945)、Zettelkasten (Luhmann)、MyLifeBits の「ためるのは易しく使うのが難しい」という教訓、Roam / Logseq の内部のデータベースの形
- HippoRAG が NeurIPS 2024、RAPTOR が ICLR 2024 であること。RAPTOR のクラスタ法 (GMM + UMAP)
- Letta (MemGPT の後継) の現在の構成、Mem0 の ADD / UPDATE / DELETE / NOOP の判定の詳細
- GraphRAG の増分索引 (`graphrag update`) の存在と中身
- WL の `FindGraphCommunities` の方式の一覧、`PageRankCentrality` の第 3 引数、`WikidataSearch`・`WikidataData`、ノートブックの `CellID`・`ExpressionUUID` の安定性
- KET-RAG (検索結果の要約に名前が出ただけ)
