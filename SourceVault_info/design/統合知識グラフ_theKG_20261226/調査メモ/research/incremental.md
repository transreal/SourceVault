# 増え続ける知識グラフの保守 — 調査メモ

主題: イベントソーシング・時間・来歴・重複の解消・要約の更新・保管の方式
調査日: 2026-12-26。WebSearch 18 回 (上限 18 回)。一次情報は WebFetch で読んで確かめた。

出典の印: **[確]** = この調査で取得したページで確かめた / **[検]** = 検索結果の要約に出ただけで本文は未読 / **[記]** = 記憶だけ (この調査では確かめていない)。

---

## 1. 要点

1. **正本は追記だけのイベントログ、グラフと索引はすべて作り直せる projection** という今の前提は、先行システムと合っている。Graphiti は矛盾した辺を消さずに無効化し、XTDB / Datomic は履歴を不変に保ち、Lightfoot (2026) は「派生物を 1 件ごとの抽出結果の決定的な関数にする」ことで文書の削除を LLM 呼び出しなしで行う。足すべきものは 1 つで、**畳み込み (fold) を順序に依らない形にする**こと。そうすると Dropbox の遅れた到着・競合コピー・再生のどれでも同じ状態になる。
2. **時刻は 2 種で足りる**。記録時刻 `tx` (書き手が付け、変えない) と有効期間 `valid` (from / to、後のイベントで訂正できる)。Graphiti の 4 つの時刻のうち「記録として失効した時刻」はログから導けるので、レコードには持たせない。文書どうしの辺 (引用・議論した・似ている) は「有効期間」より「端点の中身の版に縛られている」ことが本質なので、**端点の内容ハッシュを辺に持たせ、版が変わったら無効ではなく「要再確認」にする**。
3. **重複の統合はノードを書き換えない**。「同一である」という超辺を足し、取り消しはその超辺の撤回で表す。辺は元のノード ID を持ち続けるので、split は厳密に元へ戻る。自動で統合するのは決定的な鍵 (DOI、Message-ID、内容ハッシュ) が一致したときだけにし、類似は提案で止める。自動統合を連鎖させない。
4. **要約の新旧は「入力の内容ハッシュの集合 + プロンプトのハッシュ + モデルの段」の鍵で判定する**。汚れは上の階層へ伝えるが、作り直した要約が実質変わらなければそこで止める (早期打ち切り)。作り直しは取り込み時ではなく、表示の時か休止時間のバッチで行う。
5. **コミュニティは「明示の集合」を主、「派生クラスタ」を従にする**。増分 Leiden の効果は静的な Leiden に対して数倍にとどまり、Zep も Leiden をやめて近傍の多数決 + 定期の全体作り直しにしている。派生クラスタは作り直すたびに ID が変わると要約が全滅するので、Jaccard で旧 ID を引き継ぐ。
6. **外部の DB は足さない**。Kuzu は 2025-10-10 に archive された (確認済み)。DuckPGQ は DuckDB の版に縛られる community extension。プロパティグラフ DB と TypeDB は常駐サーバーで、プライバシーの段ごとに DB を分ける運用が重い。数十万〜数百万要素は WL のメモリ上の列指向の構造に収まる。SQLite を使うなら Dropbox の外に置く projection としてだけ。
7. **記憶の自己増幅を防ぐ**。利用回数で確信度を上げない。派生物 (要約・未確認の辺) を新しい辺の根拠にしない。確信度を動かすのは所有者の採否・独立した元データ・元の文面への再照合だけにする。
8. **プライバシーの段**。ログを段ごとに分け、projection は「下の段 + 上の段の overlay」。辺や要約の実効の段は、書いた時の値ではなく**端点の今の段から毎回計算する**。こうしておくと、元データが後から暗号化されても派生物が下の段に残らない。
9. **所有者の確認の待ち行列**。決定的な辺は自動、類似は提案、提案は作業の文脈の中で出す、まとめての採否、行列の上限と期限切れ、生成器ごとの採用率で自動採用を許す・取り消す。

---

## 2. 主な方式・システム・論文の一覧

### 2.1 時間つきの KG・イベントソーシング・版管理

| 名前 (年) | 出典 | 何をするか | 長所 | 短所 | 規模・計算量の目安 |
|---|---|---|---|---|---|
| Zep / Graphiti (2025) [確] | https://arxiv.org/html/2501.13956 、https://github.com/getzep/graphiti | 3 層 (episode / 意味エンティティ / コミュニティ) の時間つき KG。辺に 4 つの時刻 (記録の作成・失効 t'、世界での有効 t_valid・t_invalid)。新しい辺と似た既存の辺を LLM に見せ、矛盾なら古い辺の t_invalid を新しい辺の t_valid にする | 消さずに無効化、時点の問い合わせ、episode への来歴、バッチ再計算なし | 辺 1 本ごとに LLM 呼び出し (抽出・ノード解決・辺解決・無効化)。Python + グラフ DB (README の記載は Neo4j / FalkorDB / Amazon Neptune) が要る | LongMemEval (gpt-4o): 全文 60.2% / 28.9 s → 71.2% / 2.58 s (自己申告) |
| XTDB v2 [確] | https://docs.xtdb.com/about/time-in-xtdb.html | bitemporal な SQL DB。`_system_from/_system_to` は DB が管理し利用者は変えられない。`_valid_from/_valid_to` は利用者が上書きでき、`FOR PORTION OF VALID_TIME` で過去・未来の訂正 | 2 つの時間軸の意味が明快 | JVM のサーバー。グラフ専用ではない | — |
| Datomic [検] | https://docs.datomic.com/transactions/model.html | datom (E, A, V, tx, added?) の追記。tx ごとに単調な t と壁時計 txInstant | 「事実の追加と撤回」という最小の形 | 記録時刻だけ (有効時間は自前)。JVM | — |
| TerminusDB [検] | https://en.wikipedia.org/wiki/TerminusDB | git に似た版管理つきグラフ DB (差分符号化、branch / merge / time-travel) | KG の版管理そのもの | サーバー。小さな利用者層 | — |
| イベントソーシングのスキーマ進化 (Overeem ら 2021) [確] | https://arxiv.org/abs/2104.01146 | 19 システム・25 人の調査。進化の手段は versioned events / weak schema / upcasting / in-place transformation / copy-and-transform の 5 つ。課題に「projection の作り直し」「データのプライバシー」も挙がる | 実務の整理 | — | — |
| G. Young "Versioning in an Event Sourced System" の Weak Schema 章 [確] | https://leanpub.com/read/esversioning/leanpub-auto-weak-schema | JSON を型へ写す規則: 両方にあれば使う / JSON にだけあれば無視 / 型にだけあれば既定値。フィールドは改名しない、意味を変えない | 版ごとの型と upcaster の山を避けられる | 必須フィールドの検査は自前 | — |
| ファイル同期を運び手にする local-first (tonsky 2024) [確] | https://tonsky.me/blog/crdt-filesync/ | Dropbox などを同期の運び手に使う 3 案: 単一ファイル + 競合の併合 / クライアントごとのファイル / クライアントごとの追記ログを塊に分ける | 1 ファイル 1 書き手なら同期の競合が起きない | 同期は遅く、イベントを受け取れない。競合ファイルの名前は業者ごとに違う | — |
| CRDT のグラフ (OR-Set、2P2P-Graph; Shapiro ら 2011) [記] | — | 追加に一意の印を付け、削除はその印を指す。順序に依らず収束 | 併合が可換・冪等 | 墓標が溜まる | — |

### 2.2 要約・コミュニティの増分更新

| 名前 (年) | 出典 | 何をするか | 長所 | 短所 | 目安 |
|---|---|---|---|---|---|
| GraphRAG 1.0 の `update` (2024-12) [確] | https://www.microsoft.com/en-us/research/blog/moving-to-graphrag-1-0-streamlining-ergonomics-for-developers-and-users/ | 既存の索引と新しい内容の差分を計算して併合。LLM 呼び出しのキャッシュで再実行を安くする | 公式の増分 | 同じ記事が「新しい内容でコミュニティ構造が変わり、索引の多くを計算し直すことがある」と書く。公式文書の index の頁 (overview / methods) には update の説明が無かった | 記事に数値なし |
| Zep のコミュニティ更新 [確] | 上と同じ | Leiden ではなく label propagation。新ノードは近傍の最多のコミュニティへ入れ、その要約だけ更新。ずれるので定期の全体作り直しが要る | 単純、局所 | 品質は徐々に劣化 | — |
| Dynamic Frontier Louvain / Leiden (Sahu 2024) [確 / 検] | https://arxiv.org/abs/2410.15451 、https://www.arxiv.org/abs/2404.19634 | 辺の追加・削除の束から影響を受ける頂点を近似的に求めて再計算 | 並列で速い | Leiden は refinement で小さく割れるので素朴な移植は失敗する [検]。技術報告で査読なし | 64 コアで静的 Leiden 比 ND 3.9× / DS 4.4× / DF 6.1× [確]。Louvain は 183× [検] |
| RAPTOR (2024) [記] | arXiv 2401.18059 | 埋め込み → GMM クラスタ → 要約を再帰して木を作る | 階層の検索 | クラスタが全体に依存し、追加で木が変わる | — |
| adRAP (2024) [確: 題と要旨] | https://arxiv.org/abs/2410.01736 | RAPTOR の木を動く文書集合で保つ算法 | 全作り直しを避ける | 大量の追加では全作り直しが要る [検] | — |
| EraRAG (2025) [確] | https://arxiv.org/abs/2506.20963 | 超平面 LSH で塊をバケツに入れ、大きさの下限・上限で merge / split。**超平面を保存しておく**ので新しい塊は全作り直しと同じバケツに落ちる。触れた区画だけ要約し直し、上の層へ伝える | 局所・再現可能・決定的 | LSH のバケツは意味のまとまりとして粗い | 更新 O(Δ(nd + S_LLM))。RAPTOR 比でトークン最大 57.6% 減、小さな 1 件の追加で GraphRAG 比 約 100× |
| LightRAG (2024) [確: 要旨] | https://arxiv.org/abs/2410.05779 | グラフ + ベクトルの 2 段の検索、増分更新をうたう | コミュニティ要約を持たないので追加が安い | 削除が重い (下の Lightfoot の比較) | — |
| Lightfoot (2026-11) [確: 要旨] | https://arxiv.org/abs/2611.11010 | 派生レコードを塊ごとの抽出の決定的な関数にし、塊単位の来歴を持つ。削除は残りの抽出から再計算 | 削除にモデル呼び出しが要らない。作り直しと一致 | 単著のプレプリント、数値は自己申告 | 11,402 塊の 10% 削除が 14 秒・呼び出し 0 回。LightRAG は 2,187 回・3.7 時間 |
| HippoRAG 2 (2025, ICML) [確: 要旨] | https://arxiv.org/abs/2502.14802 | 文と句のグラフ + Personalized PageRank。要約を作らない非パラメトリックな継続学習 | 追加が安い、連想に強い | 厳密な削除は不得手 (Lightfoot の比較) | — |

### 2.3 エージェントの長期記憶の「代謝」

| 名前 (年) | 出典 | 何をするか | 設計への示唆 |
|---|---|---|---|
| Generative Agents (2023) [確] | https://ar5iv.labs.arxiv.org/html/2304.03442 | 検索 = recency (1 時間ごとに 0.995 倍) + importance (LLM が 1〜10) + relevance (余弦) を [0,1] に揃えて足す。重要度の和が 150 を超えると reflection。洞察は「(because of 1, 5, 3)」の形で**根拠の記憶への参照**を持ち、木になる (葉は観測) | 要約・洞察は必ず根拠への参照を持つ。葉まで辿れる |
| MemoryBank (2023) [確: 要旨] | https://arxiv.org/abs/2305.10250 | Ebbinghaus の忘却曲線に倣い、経過時間と重要度で忘却・強化 | 減衰は順位に効かせる。削除には使わない |
| A-MEM (2025, NeurIPS) [確] | https://arxiv.org/abs/2502.12110 | Zettelkasten 風のノート。新しい記憶が既存ノートの説明・属性を更新する (memory evolution) | 既存ノートを書き換える方式は来歴を壊しやすい。採るなら追記のイベントとして |
| Mem0 (2025) [確: 要旨] | https://arxiv.org/abs/2504.19413 | 会話から抽出・統合・検索。グラフ版は全体で約 2% 上 | LOCOMO で全文比 p95 遅延 91% 減、トークン 90% 超の節約 (自己申告) |
| Sleep-time Compute (2025) [確] | https://arxiv.org/abs/2504.13171 、https://letta.com/blog/sleep-time-compute [検] | 問いが来る前の空き時間に文脈を先読みして整理する。同じ精度に要る推論時の計算が約 5 分の 1、問いが予測しやすいほど効く | 休止時間のバッチで要約の作り直し・辺の再確認・「次に見そうなもの」の先回り |
| 記憶の管理と experience-following (Xiong ら 2025; ACL 2026 [検]) [確: 要旨] | https://arxiv.org/abs/2505.16067 | 似た入力で取り出された記憶に出力が引きずられる。誤った記録が次の実行に効き、その結果がまた記憶に入って**誤りが伝播**する。正しそうでも役に立たない記録もある。対策は入れる前の品質の検査と、後の課題の評価を品質の札に使うこと | 自己増幅の防止 (4.6 節) の根拠 |
| エージェント記憶のサーベイ (Du 2026) [確: 要旨] | https://arxiv.org/abs/2603.07670 | write–manage–read の輪。未解決の問題に continual consolidation / trustworthy reflection / learned forgetting | 「反省が信頼できるか」は未解決という位置づけ |

### 2.4 保管の方式

| 方式 | 出典 | 状況 (2026-12 時点) | 今回の前提での評価 |
|---|---|---|---|
| Kuzu | https://github.com/kuzudb/kuzu [確]、https://www.theregister.com/2025/10/14/kuzudb_abandoned/ [検] | **2025-10-10 に所有者が archive (読み取り専用)**。README は「Kuzu is working on something new!」、最後の版は 0.11.3。fork は RyuGraph (https://github.com/predictable-labs/ryugraph ) など [検]。Apple が買収したという話は二次情報だけ [検] | 採らない。埋め込み型のグラフ DB に正本や主要な索引を預ける危うさの実例 |
| DuckDB + DuckPGQ | https://duckdb.org/docs/2.0/guides/sql_features/graph_queries.html [確] | 「community extension で開発中、DuckDB の全部の版にあるとは限らない」。DuckDB 2.0 では文法を明示して有効にする | 採らない (版に縛られる)。DuckDB 本体を分析用の projection にするのは可 |
| SQLite (+ 再帰 CTE、sqlite-vec) | https://sqlite.org/howtocorrupt.html [確]、https://github.com/asg017/sqlite-vec [確] | SQLite 本体は安定。sqlite-vec は「pre-v1, expect breaking changes」。Windows 対応 | **Dropbox の外に置く PC ごとの projection** としては有力な次点。正本にはしない |
| LanceDB | https://github.com/lancedb/lancedb [確] | 埋め込み型 (「SQLite のように」)、Lance 列指向、表の版管理、ベクトル + 全文 + ハイブリッド。SDK は Python / TypeScript / Rust | WL から直接使えない。採らない |
| Neo4j / Memgraph / FalkorDB [記] | — | 常駐サーバー (JVM / C++ / Redis 系) | 段ごとに DB を分ける運用・バックアップ・WL との接続が重い。採らない |
| Oxigraph (RDF) | https://github.com/oxigraph/oxigraph [確] | RocksDB の上の SPARQL。RDF 1.2 / SPARQL 1.2 草案は「preliminary support」、README は「heavy development」 | 採らない。RDF 1.2 の triple term の考え方だけ借りる |
| TypeDB / HyperGraphDB | https://typedb.com/docs/use-cases/hypergraph/index.md [検]、https://www.ime.usp.br/~jmstern/wp-content/uploads/2020/04/Iordanov00.pdf [検] | n 項の関係と役割、関係の入れ子を型つきで持つ。ハイパーグラフは 2 部グラフと同型 | 採らない (サーバー)。**「関係 + 役割つきの参加者」というモデルは採る** |
| ファイルだけ (JSON Lines + メモリ上の索引) | https://tonsky.me/blog/crdt-filesync/ [確] | — | **採る** (4.5 節) |
| WL の内蔵の部品 | https://reference.wolfram.com/language/ref/CreateDataStructure 、https://reference.wolfram.com/language/ref/SemanticSearchIndex 、https://reference.wolfram.com/language/guide/DatabaseConnectivity [確] | `$DataStructures` に "HashTable"・"DisjointSet"・"PriorityQueue"・"SortedKeyStore"・"BloomFilter"・"LeastRecentlyUsedCache" ほか。`SemanticSearchIndex` は `VectorDatabaseObject` (USearch) が裏で、ファイル (WXF + .usearch) に置ける。SQL の書き込みは DatabaseLink (JDBC) | メモリ上の構造と近傍検索は WL の内で足りる |

### 2.5 来歴・重複の解消・品質

| 名前 (年) | 出典 | 何をするか | 示唆 |
|---|---|---|---|
| W3C PROV-DM (2013 勧告) [確] | https://www.w3.org/TR/prov-dm/ 、https://w3.org/TR/prov-o/ | Entity / Activity / Agent、wasGeneratedBy / used / wasDerivedFrom / wasAttributedTo / wasAssociatedWith (plan つき) / wasInvalidatedBy、Revision / Quotation / PrimarySource、Bundle | 最小のスキーマはこの 3 種 + 5 関係で足りる (4.2 節) |
| RDF 1.2 Concepts (CR 草案 2026-11-16) [確] | https://www.w3.org/TR/rdf12-concepts/ | triple term (項として使う triple。主張はされない) と `rdf:reifies` (reifier が命題を指す) | 「辺そのものを ID つきの物にして、それについて述べる」が標準になった。辺・超辺に ID を付ける設計の裏付け |
| FAMER の増分クラスタリング (Saeedi ら, ESWC 2020) [検] | https://link.springer.com/doi/10.1007/978-3-030-49461-2_23 | 新しい実体を既存クラスタへ足し、近くのクラスタだけ作り直す (n-depth reclustering)。結果が追加の順序に依らず、バッチと同等の品質という主張 | 増分の重複解消は「影響するクラスタだけ再計算」で足りる |
| owl:sameAs による統合 (Hogan ら) [検] | https://www.aidanhogan.com/docs/entcons_jws_final.pdf | sameAs の閉包で統合。統合したグラフを元へ戻せるかは示されないという指摘がある | sameAs をただ足すだけでは戻せない |
| resolver tree による merge / unmerge (米国特許) [検] | https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/12210510 | merge ごとに ID・時刻・理由の記録を持ち、unmerge はその ID で元の木を復元 | merge を第一級の記録にする |
| KG refinement のサーベイ (Paulheim 2017) [記] | Semantic Web Journal | 補完 (足りないものを足す) と誤りの検出を分け、内部の方法と外部の方法を分ける | 監査の項目の分類に使う |
| LLM 時代の KG の品質 (Huaman 2026) [確: 要旨] | https://arxiv.org/abs/2610.31684 | 品質の次元 24 個の目録 | 鮮度・追跡可能性を指標に入れる |
| LLM + 人による KG の検証 (Tsaneva ら 2025) [検] | https://oro.open.ac.uk/103792 | 人と LLM の併用が最良、少ない人手で F1 +5% | 所有者の確認は標本でよい |
| CleanGraph (2024) [検] / Saga (2022, SIGMOD) [確: 要旨] | https://arxiv.org/html/2405.03932v2 、https://arxiv.org/abs/2204.07309 | 人が入る refinement の UI / バッチと増分の混成で KG を作り続ける基盤 (疑わしい事実を隔離して人が見る、は [検]) | 隔離 (quarantine) の考え方 |

---

## 3. 比較と選び方

前提: 利用者 1 人・ローカル・WL 15・段ごとの権限・増え続ける・Dropbox の上・カーネル 1 本。

**採るもの**

- **追記だけのログ + 順序に依らない fold** (Datomic の datom と CRDT の考え方)。理由: PC が複数あり Dropbox が運び手なので、到着の順序を保証できない。順序に依らなければ「増分の適用の結果 = 全部の作り直しの結果」が成り立ち、試験で確かめられる。
- **書き手ごとのログファイル** (tonsky の第 3 案)。理由: 1 ファイル 1 書き手なら競合コピーが原理的に起きない。起きても追記ログの競合コピーは同じイベントの部分集合なので、ID で重複を除けば無害。
- **bitemporal の 2 軸** (XTDB の意味づけ) と **無効化で消さない** (Graphiti)。
- **関係 + 役割つきの参加者** (TypeDB のモデル) を辺と超辺の共通の形にする。2 項の辺は参加者 2 個の特別な場合。
- **辺・超辺・要約に ID を付けて、それについて述べる** (RDF 1.2 の reifier、PROV)。
- **派生物は元の抽出の決定的な関数** (Lightfoot)。LLM の出力は「入力のハッシュ → 出力」のキャッシュとして持ち、projection はそこから決定的に組む。削除・暗号化・版上げが LLM 呼び出しなしで反映できる。
- **近傍の多数決 + 定期の全体作り直し** (Zep) と **固定した超平面の LSH** (EraRAG)。前者は関係のあるノード、後者は関係の薄い大量の断片 (メールのパラグラフ) の階層の要約に使う。
- **休止時間のバッチ** (sleep-time compute)。FE の Dynamic 6 秒・カーネル 1 本という制約に合う。
- **weak schema + 読む時の upcast** (Young)。ログは書き換えない。

**採らないもの**

- **Graphiti をそのまま使う**: Python + グラフ DB のサーバーが要り、辺ごとに LLM を複数回呼ぶ。数十万のメールのパラグラフに掛けられない。考え方 (時刻 4 つ、episode への来歴、無効化) だけ借りる。
- **GraphRAG のパイプライン**: バッチ前提で、追加でコミュニティが組み替わると要約の多くを作り直す。
- **増分 Leiden を主構造にする**: 効果が数倍で、実装が重く、クラスタの ID が安定しない。
- **A-MEM 式に既存ノートの記述を書き換える**: 来歴が切れ、取り消せない。
- **Automerge などの CRDT ライブラリ**: WL から使えず、過剰。原理だけ使う。
- **外部の DB 全般**: 2.4 節のとおり。
- **1 イベント 1 ファイル**: Dropbox の上で数十万ファイルになり、同期と列挙が遅い。

**判断が分かれるところ**

- SQLite を projection に使うか。メモリ上の構造で始め、(a) projection が 1 GB を超える、(b) FE のカーネル・常駐のカーネル・MCP の複数プロセスから同時に読みたい、のどちらかが現実になったら、LocalState (Dropbox の外) に SQLite の projection を足す。ログの形は変えなくてよい。
- 近傍検索。10 万本までは段ごとの行列の総当たり (内積 1 回) で足りる見込み。それを超えたら `VectorDatabaseObject` (USearch) のファイル索引へ。どちらも要計測。

---

## 4. 設計への具体的な提案

### 4.1 正本 (イベントログ) と projection

**ログの置き方 (Dropbox の上)**

```
thekg/log/<tier>/<yyyymm>/<writer>.jsonl      追記だけ。1 ファイル 1 書き手
thekg/log/<tier>/<yyyymm>/<writer>.sealed     月が閉じたら {Count, SHA256, LastSeq} を書く。以後そのファイルは不変
```

- `tier` はプライバシーの段 (例: `t0` = クラウドの LLM に出せる、`t1` = ローカルの LLM まで、`t2` = 暗号化)。段の数と境目は既存のアクセスレベル別の索引に合わせる。
- `writer` = PC 名 + 役割 (`strix-fe`、`strix-svc`、`rapter-fe` など)。同じ PC でも FE のカーネルと常駐のカーネルは別の書き手にする。
- 追記は「開く → 書く → 閉じる」を 1 束ごとに行い、ハンドルを持ち続けない。束は 1 秒か N 件でまとめる (Dropbox の同期の回数を減らす)。
- 利用の記録 (何を取り出した・開いた・無視した) は**別のログ** `thekg/usage/…` に分ける。量が多く、真実の一部ではなく、自己増幅の入口になるため。

**イベントの封筒 (全部の段・全部の種類で共通、変えない)**

```json
{"v":1, "id":"ev_01JG…", "op":"rel.assert", "w":"strix-fe", "seq":18233,
 "tx":"2026-12-26T03:14:15.123Z", "pl":0.4, "body":{ … }}
```

`id` は時刻順に並ぶ一意の ID (ULID 風)。`seq` は書き手ごとの連番で、欠番 = 同期がまだ届いていない、の検出に使う。暗号化する段では `body` だけを行ごとに封じ、封筒は平文のままにする (カーソルと重複の除去が復号なしで動く)。

**操作の種類 (閉じた小さな集合。型の語彙は開いている)**

| op | 中身 |
|---|---|
| `node.assert` | 外にある物 (スライド KG のノード、メールのパラグラフ、トピック、ノートブック、セル) を参照 URI・種類・内容ハッシュで登録。中身は写さない |
| `rel.assert` | 辺・超辺 (4.2 節) |
| `rel.status` | 状態の変更・有効期間の訂正・置き換え・再束縛 |
| `ann.assert` | ノード / 関係に付くタグ・要約 (要約は来歴つきの別レコード) |
| `act.record` | 来歴の Activity (モデル・プロンプト・入力) |
| `type.declare` / `type.alias` | 型の語彙の追加・別名 |
| `redact` | 中身を消す墓標 (4.7 節) |

重複の統合は専用の op を作らず、型 `same-as` の `rel.assert` と `rel.status` で表す (4.3 節)。

**fold を順序に依らなくする規則**

- `rel.assert` は不変。同じ `rid` が 2 度来たら中身が同じはず (違えば監査の警告)。
- 状態は「状態イベントの集合」から決定的に決める:
  `status(rid) = 最大の (権限の順位, tx, id) を持つ状態イベントの値`。権限の順位は 所有者 > 検証器 > 生成器。自動の処理は所有者の決定を覆せず、`flag` を足すだけ (確認の待ち行列に出る)。
- 取り消しは「どのイベントを取り消すか」を ID で指す (OR-Set と同じ)。対象がまだ届いていなくても、届いた時点で効く。
- 「古くなった」「端点が無い」「段が上がった」は**イベントにせず projection で計算する**。

こうすると `fold(並べ替えたイベント列) == fold(イベント列)` が成り立つ。これを性質の試験にする。

**projection (PC ごと、`%LOCALAPPDATA%`、WXF)**

```
nodes      : id → 行番号、列 = {種類の符号, 今の PL, 内容ハッシュ, 正準 ID}
rels       : rid → 行番号、列 = {型の符号, 状態, conf, validFrom, validTo, tx, 活動 ID, ログ上の位置 {file, offset, len}}
members    : CSR 形式 (relPtr, nodeIdx, roleCode)       超辺の参加者
incidence  : CSR 形式 (nodePtr, relIdx) + 追加分の HashTable
canon      : 正準 ID の表 (active な same-as から計算)
dirty      : 作り直しが要る要約・再確認が要る関係の PriorityQueue
lexical    : BM25 (既存)。vectors : 段ごと・種類ごとの Real32 の行列
cursor     : <|ファイル → {Offset, LastSeq, LastId}|>、ProjectorVersion、Digest
```

ラベル・注記・根拠の文面はメモリに持たず、ログ上の位置から必要な時に読む。100 万関係・平均 2.5 参加者で、参加者の配列が約 20 MB、属性の列が約 60〜100 MB の見込み (要計測)。

**増分更新の手順**

```
1. ログのファイルを列挙する。名前が ^[a-z0-9-]+\.jsonl$ のものが正規。
   それ以外 (競合コピー) も読んでよい (ID で重複を除くので無害) が、数を監査に出す。
2. ファイルごとに: 大きさ < Offset、または Offset の直前の行の id ≠ LastId なら
   そのファイルは入れ替わった → 先頭から読み直す (適用が冪等なので安全)。
3. [Offset, 最後の改行] だけ読む。最後の不完全な行は読まない (同期の途中)。
4. 行を解釈 → upcast[op, v] → 段でふるう → apply。知らない op は「未知」の箱に入れて数える (落とさない)。
5. 影響を受けた範囲だけ二次の索引を直す: incidence、canon (触れた成分だけ)、BM25、ベクトル、dirty の印。
6. N 件ごとか休止時に、snapshot を一時ファイルへ書いて改名する。
```

**作り直し**

- きっかけ: ProjectorVersion (projection を作るコードの版) が変わった、Digest が合わない、snapshot が無い・壊れた。
- 別プロセス (wolframscript かサブカーネル) で行い、封じた月のファイルは並列に読む。できたら原子的に差し替える。古い snapshot は新しいものの検査が済むまで残す。
- **定期の照合**: 週 1 回、別プロセスで全部を作り直し、増分で育てた projection と Digest (並べ替えた (rid, 状態, validTo) の列のハッシュ) を比べる。違えば警告して作り直しの方を採る。
- JSON の行ごとの解釈は遅いので、ファイルを 1 つの文字列で読み、`"[" <> 行を "," でつなぐ <> "]"` にして 1 度で解釈する (速度は要計測)。

**段ごとの projection**

`P(t0)` は t0 のログだけから作る。`P(t1) = P(t0) + overlay(t1 のログ)`。問い合わせは利用者の今の段以下の overlay を重ねる。上の段の overlay は解錠している間だけメモリに載せる。

### 4.2 辺・超辺のレコードの最小のスキーマ

```json
{"op":"rel.assert", "pl":0.4, "body":{
  "rid":"r_01JG…",
  "type":"discussed-in",
  "members":[
    {"n":"sv://deck/…#node/12", "role":"subject", "snap":"sha256:…"},
    {"n":"sv://mail/para/…",    "role":"object",  "snap":"sha256:…"}],
  "valid":{"from":"2024-05-01", "to":null, "basis":"source-date"},
  "conf":0.72, "confBasis":"link-judge@v3",
  "status":"proposed",
  "evidence":[{"n":"sv://mail/para/…", "span":[120,260], "quoteHash":"sha256:…"}],
  "depth":0,
  "prov":"act_01JG…",
  "label":"…", "note":"…"}}
```

| 欄 | 意味 | 備考 |
|---|---|---|
| `tx` (封筒) | 記録時刻 | 書き手が付ける。変えない |
| `valid.from/to/basis` | 有効期間 | `basis`: `world` (世界の事実) / `source-date` (元の文書の日付) / `session` (作業の区間) |
| `members[].role` | 役割 | 2 項は subject / object。集合は member。向きは役割で表す。引用と被引用は 1 レコードで、projection が両向きに索引する |
| `members[].snap` | 書いた時の端点の内容ハッシュ | 今のハッシュと違えば「要再確認」(計算) |
| `status` | proposed / accepted / rejected / retracted / superseded / expired | 変更は `rel.status` で |
| `conf`, `confBasis` | 確信度と、それを出した採点器の版 | 版が違う値を比べない |
| `evidence[]` | 根拠 (元データの範囲と引用のハッシュ) | 要約や未確認の辺は根拠にできない |
| `depth` | 0 = 元の文面から直接 / 1 = 採用済みの辺からの推論 | 自動は 1 まで |
| `prov` | Activity の ID | 下 |

Graphiti の `t'_expired` に当たるものは、置き換え・撤回のイベントの `tx` から導く。「最後に確かめた時刻」は確認のイベントから、「最後に使った時刻」は利用のログから導く。どれもレコードに持たせない。

**来歴の最小のスキーマ (PROV の写し)**

```json
{"op":"act.record", "body":{
  "aid":"act_01JG…", "kind":"llm-link-judge",
  "agent":{"model":"…", "provider":"lmstudio", "tier":"t1"},
  "plan":{"promptId":"link-judge", "promptHash":"sha256:…", "code":"thekg-links@1.4"},
  "used":[{"n":"sv://…", "snap":"sha256:…"}],
  "params":{"temperature":0}, "started":"…", "ended":"…"}}
```

対応: Activity = `act`、Agent = `agent` (モデル・所有者・規則)、Plan = `plan`、used = `used`、wasGeneratedBy = 関係や要約の `prov`、wasDerivedFrom = `evidence` と `members[].snap`、wasInvalidatedBy = `rel.status` の原因。1 回の実行が多くの辺を作るので、Activity を 1 件書いて辺から指す。プロンプトの本文は内容ハッシュで別に 1 度だけ保存する。

**超辺の例**

- 作業の区間: `type:"work-session"`、`members` = 開いていたノートブック (role: open) とフォーカスのあったもの (role: focus)、`valid` = 区間、`basis:"session"`。数分おきに 1 件ではなく、開いている集合が変わった時にだけ書く。
- 所有者が名前を付けた集合: `type:"topic-set"`。タグと要約は `ann.assert` で集合の `rid` に付ける。

### 4.3 重複の統合と取り消し

- 統合 = 型 `same-as` の超辺。`members` は同一とみなすノード (role: member、うち 1 つに role: canonical)。`status` が accepted のものだけが projection でノードを 1 つに畳む。proposed は UI で「同じかもしれない」と出すだけ。
- ノードの ID は書き換えない。辺は元の ID を持ち続け、読む時に `canon` を通す。
- 取り消し = その `rid` を `retracted` にする。`canon` はその成分に属する残りの active な same-as から計算し直す ("DisjointSet" は分離ができないので、触れた成分だけ作り直す)。辺が元の ID を持つので、split で辺の帰属は自動で戻る。
- 統合した後に、畳んだノードに対して付けた辺は、所有者が見ていた具体的な元のノードを端点にし、`viaMerge: <rid>` を持たせる。取り消しの時に、その印のある辺を確認の待ち行列へ出す。
- 否定の知識: 却下・取り消しの時に型 `different-from` の関係を残す。同じ対を二度と提案しない (cannot-link)。
- 弱い関係を別の型にする: `near-duplicate` (UI でまとめて見せるが畳まない)、`version-of` (版違い)、`translation-of` (翻訳)。畳むのは `same-as` だけ。

**増分の手順**

```
新しいノード n が来たら:
 1. 決定的な鍵 (DOI、Message-ID、URL、内容ハッシュ、正規化した題名 + 年) が一致 → same-as を accepted で自動 (根拠 = 鍵)
 2. 候補の絞り込み: BM25 の上位 k + 埋め込みの近傍 k + 同じ種類
 3. 対の採点: 語彙の類似、余弦、種類の整合、共通の近傍。different-from がある対は除く
 4. 高い → proposed の same-as を 1 件 (所有者の確認へ)。中間 → near-duplicate。低い → 何もしない
 5. 自動で畳んだ成分を、別の自動の統合の入力にしない (連鎖の禁止)。成分の大きさの上限を超える統合は必ず確認へ
```

### 4.4 要約の更新の範囲

**新旧の判定 (LLM を使わない)**

```
inputKey(S) = SHA256( 並べ替えた {入力の id, 内容ハッシュ} ‖ promptHash ‖ モデルの段 )
要約 S は新しい  ⇔  今の inputKey == S に記録した inputKey
```

要約のレコードは `inputs`・`inputKey`・`basis` (`full` か `delta`)・`deltaDepth`・`prov`・`pl` を持つ。**段ごとに別の要約**を持つ: 段 t の要約は PL が t 以下の入力だけから、段 t で許されるモデルで作る。

**汚れの伝播**

```
入力の中身・集合の参加者・統合が変わる → その集合の要約に dirty の印
要約を作り直したら:
   変化が小さい (新旧の要約の埋め込みの余弦 ≥ 0.92 かつ 参加者の Jaccard の変化 ≤ 0.2)
       → 親には伝えない (早期打ち切り)。親の inputKey には「子の要約の版」を入れ、小さい変化では版を上げない
   それ以外 → 親に dirty の印
```

**作り直す時機**: 取り込みの時には作らない。(a) 表示の時 (古い要約に「古い」の印を付けて先に見せ、裏で作り直す)、(b) 休止時間のバッチ。順番は `古さ × 最近の利用 × 参加者数`、1 回の予算 (呼び出し回数・時間) を決める。

**差分の要約**: 追加が少ない (k 件以下) なら「前の要約 + 新しい参加者」で更新し、`deltaDepth` を 1 増やす。`deltaDepth` が 3 を超えるか参加者の 3 割が入れ替わったら、参加者の原文から作り直す (要約の要約を重ねるとずれるため)。

**集合の作り方**

- 主 = 明示の集合: デッキ、節、メールのスレッド、トピック、作業の区間、所有者が名付けた集合。ID が安定している。
- 従 = 派生クラスタ: 新しいノードは近傍の最多のクラスタへ入れる。週 1 回、別プロセスで全体をクラスタリングし直し、新しいクラスタを古いものと Jaccard で対応づける (0.5 以上なら古い ID と要約を引き継ぎ、未満なら新しい ID を出して古いものを superseded にする)。
- 関係の薄い断片 (メールのパラグラフ) の階層の要約が要るなら EraRAG の方式: 乱数の種を `type.declare` と同じ扱いでログに残し、超平面を固定する。どの PC で作り直しても同じバケツになる。

### 4.5 保管の方式の推奨

**推奨: ファイル + WL のメモリ上の構造。外部の DB は足さない。**

| 層 | 置き場 | 形 | 同期 |
|---|---|---|---|
| 正本のログ | Dropbox | 段・月・書き手ごとの JSON Lines | する。1 ファイル 1 書き手 |
| LLM の出力のキャッシュ (入力のハッシュ → 出力) | Dropbox (段ごと) | 追記の JSON Lines。ログの `act.record` と対 | する。高くつく計算の結果なので共有する |
| projection (グラフ・索引・ベクトル) | `%LOCALAPPDATA%` | WXF + Real32 の行列 (+ 必要なら .usearch) | しない。PC ごとに作り直す |
| 利用のログ | Dropbox (別の木) | 書き手ごとの JSON Lines | する。真実のログとは混ぜない |

理由:

1. 規模が収まる。数十万〜数百万要素は列指向の packed array で数百 MB。
2. 段ごとの権限と相性がよい。ファイルの木を段で分ければ、暗号化・解錠・索引の分離がファイル単位で済む。DB では段ごとにインスタンスが要る。
3. 寿命。Kuzu の archive が示すとおり、埋め込み型のグラフ DB は開発元の都合で止まる。JSON Lines は 10 年後も読める。
4. Dropbox との相性。SQLite の文書は「トランザクションの最中の写し」「ジャーナルと本体の組の取り違え」「ロックの壊れたファイルシステム」を破損の原因に挙げる。同期の道具はこの 3 つを全部起こしうる。
5. 既存の構成 (イベントログ + WXF の索引、索引を常駐のカーネルに置く) をそのまま延ばせる。

**Dropbox の上での決まり**

- 列挙は名前の許可リストで行う。競合コピーは別に数えて監査に出す (追記ログなので読んでも無害だが、放置しない)。
- 最後の行が不完全なら読まない。カーソルは最後の改行まで。
- ハンドルを持ち続けない。常駐プロセスの出力や心拍を Dropbox に置かない。
- 月が閉じたら封じる。封じたファイルは二度と書かない (同期が 1 回で済む)。
- 新しい PC は、ログから作り直す (基本)。遅ければ、封じた月までの checkpoint (WXF) を 1 つの書き手が Dropbox に出す (任意)。
- 時計のずれ: 状態の決定に壁時計を使うので、2 台で同時に同じ関係を採否した時だけ順序が怪しい。所有者は 1 人なので実害は小さいが、`tx` が自分の最後の `tx` より前にならないようにする (単調にする) ことだけは守る。

**SQLite を足す条件**: 3 節のとおり。足す時は LocalState に置き、WAL、書き手は常駐のカーネル 1 つ。

### 4.6 記憶の代謝と自己増幅の防止

- **主張と利用を分ける**。取り出された回数は `conf` を上げない。順位に効かせるのは上限つきの小さな項だけ。
  `rank = base(status) × conf × 2^(−(now − tRef)/h(type)) + min(0.1, 0.02·log(1 + uses30d))`、`tRef = max(tx, 最後の確認)`。「最後に使った時刻」で減衰を巻き戻さない。
- **半減期は型ごと** (`type.declare` に持つ)。作業の区間 30 日、採否されないままの提案 90 日 (180 日で `expired`)、世界の事実と引用は減衰なし (端点の版が変わった時に再確認)。減衰は順位と表示だけで、削除はしない。
- **根拠は一次の文面だけ**。`evidence` に要約・未確認の辺・ほかの提案を入れない。生成器の入力にも、未確認の辺は入れない (隔離)。
- **再照合**。休止時間に、採用済みの自動の辺から標本を取り、根拠の範囲が今の元データにまだあるか (完全一致 → あいまい一致) を確かめる。無ければ別のモデルか別のプロンプトで判定し直し、だめなら `flag`。
- **生成器ごとの較正**。(生成器の版, 関係の型) ごとに所有者の採否を数え、採用率の Wilson の下限が 0.95 以上・50 件以上なら自動採用を許す。下回ったら取り消す。許した後も 5% を標本で確認へ回す。
- **独立した元データの数**を関係に出す。同じ元データから何度抽出しても 1 と数える。
- **反省 (洞察) は葉まで辿れること**。洞察のレコードは根拠への参照を持ち、参照先が洞察なら、その先の一次の根拠の和集合を計算して出す。葉が 1 つの元データに偏っていれば印を付ける。

### 4.7 元データが消えた・暗号化された・版が上がった時

- **実効の段は計算する**: `plEff(rel) = Max[封筒の pl, 参加者の今の PL, 根拠の元データの今の PL]`、`plEff(要約) = Max[入力の今の PL]`。段 t の projection は `plEff ≤ t` のものだけを載せる。
- **PL が上がった**: 下の段の projection からは次の更新で自動的に落ちる。ログに残った文面 (ラベル・注記) は、`redact` を下の段のログに足し、元のイベントを上の段のログへ写し、封じた月のファイルは中身を消した形に書き直す (書き直しを許すのはこの場合だけ。ID と墓標は残す)。Dropbox の版の履歴には残るので、その扱いは別に決める。
- **消えた**: 関係は消さず、計算上 `orphaned` にして既定の表示から外す。一定の日数の後に `retracted`。要約はその入力を除いて dirty にする。
- **版が上がった**: `members[].snap` が今のハッシュと違う関係は `needs-recheck`。根拠の引用が新しい版にそのままあれば自動で再束縛 (`rel.status` に `rebind`)。無ければ再判定し、通らなければ確認へ。

### 4.8 スキーマの進化

- 封筒は固定。`body` は weak schema: 知らない欄は保存して通す、無い欄は既定値、改名しない、意味を変えない。
- 型は**データ**: `type.declare {name, kind: node|rel, roles, symmetric, inverseLabel, parent, validBasis, halfLife, plRule, autoAcceptKeys}`。知らない型は親の型 (無ければ `related`) として扱い、名前はそのまま持つ。UI は既定の見た目で出す。
- 改名は `type.alias {old, new}`。ログの中の古い名前は書き換えない。
- 読む時の `upcast[op, v]` は純粋な関数にして外部を呼ばない。変えたら ProjectorVersion を上げて作り直す。
- 知らない `op` は落とさず「未知」の箱へ。数を監査に出す (古いコードの PC が新しいログを読んだ印)。古いコードが snapshot を書く時に未知のイベントを失わないよう、snapshot には「未知を何件読み飛ばしたか」を入れ、新しいコードはそれを見て作り直す。

### 4.9 監査と健全性の指標

| 指標 | 求め方 | 目安 |
|---|---|---|
| 行き先の無い辺 | `members[].n` が解決できない関係の割合 | 0 に近い |
| 孤立ノード | 次数 0 で一定の日数を過ぎたノード | 種類ごとに推移を見る |
| 重複の候補 | 正規化した鍵が同じで same-as も different-from も無い対 | 待ち行列へ |
| 古い要約の割合 | inputKey が合わない要約 / 全部 | 表示されるものは 5% 未満 |
| 要再確認の関係の割合 | `snap` が合わない関係 / 全部 | 推移を見る |
| 提案の滞留 | proposed の件数と年齢の中央値 | 上限 200 件 |
| 生成器ごとの採用率 | 採用 / (採用 + 却下) | 自動採用の条件に使う |
| ログの健全性 | 書き手ごとの seq の欠番、同じ id で中身が違うもの、競合コピーの数、未知の op の数 | 欠番は一時的、ほかは 0 |
| projection の一致 | 増分の Digest == 作り直しの Digest | 常に一致 |
| 段の漏れ | 段 t の projection に plEff > t のものが無い | 0 |

### 4.10 所有者の確認の待ち行列

- 入口を絞る: 決定的な鍵は自動、類似は提案。1 日に作る提案の数に上限。
- 出す場所: 全体の受信箱ではなく、いま開いているノートブックに関係する提案を補助 View に出す。ブロックしない。
- 順番: `いまのフォーカスとの近さ × 新しさ (違う KG・違う種類をつなぐか) × 較正した確信度`。較正のために、確信度が中間のものを少数まぜる。
- まとめての採否: (生成器, 型, 元データの対) でまとめ、標本を数件見せて「この 12 本を採る / 捨てる」。まとめて捨てた時は理由を選ばせ、抑制の規則 (この型をこの元データには提案しない) を作る。
- 期限: 180 日で `expired`。上限を超えたら順位の低いものから期限切れにする。

### 4.11 評価の方法

- 性質の試験: 並べ替え (順序に依らない)、同じファイルを 2 度読む (冪等)、最後の行を切る (途中の同期)、競合コピーを置く、統合 → 取り消しで元の状態に戻る、PL を上げると下の段から消える。
- 費用: 取り込み 1 件あたりの LLM 呼び出しの数 (変更の量に比例すること)、作り直しの時間、増分の適用の遅れ。
- 品質: 提案の採用率、自動採用の標本の誤り率、古い要約が表示された割合、取り消された統合の数。

---

## 5. 落とし穴と未解決の問題

1. **GraphRAG の `update` がコミュニティをどこまで作り直すか**は一次情報で確かめられなかった。Microsoft の記事は「多くを計算し直すことがある」と書くだけで、公式文書の index の頁には説明が無く、第三者の写しは取得できなかった (HTTP 410)。
2. **有効時間の意味が関係の種類で違う**。世界の事実・文書の日付・作業の区間を 1 つの欄に入れるので、`basis` を見ない問い合わせは誤る。
3. **所有者の決定が古くなる**。採用した辺の端点の版が変わった時、所有者の決定を自動で覆さない設計にしたので、「要再確認」が溜まる。再束縛の自動化の精度しだい。
4. **段をまたぐ辺の存在そのものが漏れ**になる。「このスライドに関係するメールがある」ことは、文面を隠しても下の段に出せない。実効の段を最大値にする設計では、段をまたぐ辺は下の段から一切見えない。「関係するものが上の段にある」という印だけ出すかは方針の問題。
5. **redact とログの不変性の衝突**。封じた月を書き直すと `.sealed` のハッシュが変わる。書き直しの記録を別に残す必要がある。Dropbox の版の履歴には平文が残る。
6. **派生クラスタの ID の引き継ぎ**。Jaccard 0.5 の閾値は根拠が薄い。分裂・合流の時にどちらが旧 ID を継ぐかで要約の作り直しの量が変わる。
7. **早期打ち切りの閾値** (余弦 0.92 など) は仮の値。埋め込みモデルに依る。
8. **較正の標本が少ない**。利用者 1 人では、型 × 生成器ごとに 50 件の採否が集まるまで時間がかかる。集まるまでは全部が提案になる。
9. **LLM の非決定性**。同じ入力でも出力が変わるので、「派生物は抽出の決定的な関数」は、LLM の出力をキャッシュとして固定して初めて成り立つ。キャッシュを失うと作り直しで違う辺が出る。キャッシュは Dropbox に置いて共有する。
10. **メモリ**。bge-m3 の 1024 次元は 1 本 4 KB。50 万本で 2 GB。段ごと・種類ごとに分けても、FE のカーネルに全部は載せられない。常駐のカーネルに置くか、量子化するか、ファイル索引にするかは計測してから。
11. **WL の `FindGraphCommunities` に Leiden があるか**は確かめていない。100 万ノードで実用の速さかも未計測。
12. **反省・統合の信頼性は研究上も未解決** (Du 2026 が open challenge に挙げる)。自動の洞察を所有者の確認なしでグラフの構造に反映しない方が安全。
13. **Dropbox が追記をどの単位で送るか** (ブロック単位の差分かどうか) は確かめていない。大きな月のファイルへの追記が毎回全体の再送になるなら、ファイルを日ごとか大きさで切る必要がある。

---

## 6. 参考文献

### 6.1 この調査で取得して確かめたもの [確]

- Rasmussen ら, "Zep: A Temporal Knowledge Graph Architecture for Agent Memory", 2025. https://arxiv.org/html/2501.13956
- Graphiti (README). https://github.com/getzep/graphiti
- Microsoft Research, "Moving to GraphRAG 1.0", 2024-12-16. https://www.microsoft.com/en-us/research/blog/moving-to-graphrag-1-0-streamlining-ergonomics-for-developers-and-users/
- GraphRAG 公式文書 (index の overview / methods。update の記述は無かった). https://microsoft.github.io/graphrag/index/overview/ 、https://microsoft.github.io/graphrag/index/methods/
- Kuzu のリポジトリ (2025-10-10 archive). https://github.com/kuzudb/kuzu
- SQLite, "How To Corrupt An SQLite Database File". https://sqlite.org/howtocorrupt.html
- N. Prokopov, "Local, first, forever", 2024-06-24. https://tonsky.me/blog/crdt-filesync/
- Huang ら, "EraRAG", 2025. https://arxiv.org/abs/2506.20963 (本文 https://arxiv.org/html/2506.20963v2 )
- Chucri ら, "Recursive Abstractive Processing for Retrieval in Dynamic Datasets", 2024. https://arxiv.org/abs/2410.01736
- Lin ら, "Sleep-time Compute", 2025. https://arxiv.org/abs/2504.13171
- Xiong ら, "How Memory Management Impacts LLM Agents", 2025. https://arxiv.org/abs/2505.16067
- Sahu, "Heuristic-based Dynamic Leiden Algorithm", 2024. https://arxiv.org/abs/2410.15451
- Park ら, "Generative Agents", 2023. https://arxiv.org/abs/2304.03442 (本文 https://ar5iv.labs.arxiv.org/html/2304.03442 )
- Xu ら, "A-MEM", 2025. https://arxiv.org/abs/2502.12110
- Chhikara ら, "Mem0", 2025. https://arxiv.org/abs/2504.19413
- Zhong ら, "MemoryBank", 2023. https://arxiv.org/abs/2305.10250
- Gutiérrez ら, "From RAG to Memory" (HippoRAG 2), 2025. https://arxiv.org/abs/2502.14802
- Guo ら, "LightRAG", 2024. https://arxiv.org/abs/2410.05779
- Allu, "Lightfoot", 2026. https://arxiv.org/abs/2611.11010
- Du, "Memory for Autonomous LLM Agents", 2026. https://arxiv.org/abs/2603.07670
- XTDB, "Time in XTDB". https://docs.xtdb.com/about/time-in-xtdb.html
- DuckDB の文書 (Graph Queries、DuckPGQ の注意書き). https://duckdb.org/docs/2.0/guides/sql_features/graph_queries.html
- sqlite-vec. https://github.com/asg017/sqlite-vec / LanceDB. https://github.com/lancedb/lancedb / Oxigraph. https://github.com/oxigraph/oxigraph
- W3C, "RDF 1.2 Concepts and Abstract Data Model" (CR 草案 2026-11-16). https://www.w3.org/TR/rdf12-concepts/
- W3C, "PROV-DM: The PROV Data Model" (勧告 2013-04-30). https://www.w3.org/TR/prov-dm/
- Overeem ら, "An Empirical Characterization of Event Sourced Systems and Their Schema Evolution", 2021. https://arxiv.org/abs/2104.01146
- G. Young, "Versioning in an Event Sourced System" (Weak Schema). https://leanpub.com/read/esversioning/leanpub-auto-weak-schema
- Huaman, "Knowledge Graphs Quality Assessment in the Era of LLMs", 2026. https://arxiv.org/abs/2610.31684
- Ilyas ら, "Saga", SIGMOD 2022. https://arxiv.org/abs/2204.07309
- Wolfram Language の文書 (データ構造、SemanticSearchIndex、VectorDatabaseObject、Database Connectivity). https://reference.wolfram.com/language/ref/CreateDataStructure 、https://reference.wolfram.com/language/ref/SemanticSearchIndex 、https://reference.wolfram.com/language/ref/VectorDatabaseObject 、https://reference.wolfram.com/language/guide/DatabaseConnectivity

### 6.2 検索結果に出たが本文は読んでいないもの [検]

- The Register, "KuzuDB abandoned", 2025-10-14. https://www.theregister.com/2025/10/14/kuzudb_abandoned/
- RyuGraph (Kuzu の fork). https://github.com/predictable-labs/ryugraph
- Sahu, DF Louvain. https://www.arxiv.org/abs/2404.19634 / "A Starting Point for Dynamic Community Detection". https://arxiv.org/html/2405.11658v4
- Letta, "Sleep-time Compute" (2025-04-21). https://letta.com/blog/sleep-time-compute
- Xiong らの ACL 2026 採録. https://aclanthology.org/2026.acl-long.27/
- Saeedi ら, 増分の多ソース実体解決 (ESWC 2020). https://link.springer.com/doi/10.1007/978-3-030-49461-2_23
- Hogan ら, sameAs による統合. https://www.aidanhogan.com/docs/entcons_jws_final.pdf
- resolver tree による merge / unmerge (米国特許). https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/12210510
- Datomic の transaction model. https://docs.datomic.com/transactions/model.html / TerminusDB. https://en.wikipedia.org/wiki/TerminusDB / XTDB v2 の発表. https://www.xtdb.com/blog/launching-xtdb-v2
- DuckPGQ. https://duckdb.org/community_extensions/extensions/duckpgq.html 、https://www.vldb.org/pvldb/vol16/p4034-wolde.pdf
- SQLite と同期フォルダについての Zotero のフォーラム. https://forums.zotero.org/discussion/comment/282766/
- PROV-O. https://w3.org/TR/prov-o/
- Ink & Switch, "Local-first software". https://inkandswitch.com/local-first/
- TypeDB のハイパーグラフの文書. https://typedb.com/docs/use-cases/hypergraph/index.md 、https://typedb.com/blog/the-case-for-a-structured-hypergraph
- Iordanov, HyperGraphDB. https://www.ime.usp.br/~jmstern/wp-content/uploads/2020/04/Iordanov00.pdf
- Apache Pekko, "Schema Evolution for Event Sourced Actors". https://pekko.apache.org/docs/pekko/1.2/persistence-schema-evolution.html
- Huaman, "Steps to Knowledge Graphs Quality Assessment". https://arxiv.org/pdf/2208.07779
- Tsaneva ら, LLM と人による KG の検証. https://oro.open.ac.uk/103792
- CleanGraph. https://arxiv.org/html/2405.03932v2
- エージェント記憶のサーベイ 2 本 (題は未確認). https://arxiv.org/pdf/2512.13564 、https://arxiv.org/html/2505.00675v2

### 6.3 記憶だけ (この調査では確かめていない) [記]

- Sarthi ら, RAPTOR (ICLR 2024, arXiv 2401.18059)。
- Edge ら, GraphRAG の論文 (2024, arXiv 2404.16130)。
- Traag ら, Leiden 法 (2019)。
- Paulheim, "Knowledge graph refinement: A survey of approaches and evaluation methods" (Semantic Web Journal, 2017)。
- Shapiro ら, CRDT の総覧 (2011、OR-Set と 2P2P-Graph)。
- Fellegi & Sunter, レコード連結の理論 (1969、自動・保留・却下の 3 区分)。
- Mokhov ら, "Build Systems à la Carte" (2018、早期打ち切り)。
- Packer ら, MemGPT (2023)。
- Neo4j / Memgraph / FalkorDB の構成 (常駐サーバー)、TypeDB 3 系の詳細、bge-m3 の次元数 (1024)。
