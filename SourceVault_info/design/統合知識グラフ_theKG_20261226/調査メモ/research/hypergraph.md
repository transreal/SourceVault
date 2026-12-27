# ハイパーグラフによる知識表現と検索 — 調査メモ

- 調査日: 2026-12-26。受け持ち: n 項関係・超辺への属性・ハイパーグラフ RAG。
- WebSearch は 18 回 (上限どおり)。ほかに WebFetch で一次情報 (arXiv の abstract / 本文、W3C、公式文書、README) を読み、WL 15.0.1 のカーネルで小さな実測を 2 つした (4.3 節)。
- 凡例: 【確】= 今回の検索結果か取得したページで確かめた。【記】= 記憶だけで、今回は確かめていない。
- 数値はことわりのない限り各論文の著者の報告で、判定に LLM を使っているものが多い。

## 1. 要点

1. **保管は「ノード表・超辺表・incidence 表」の 3 表に決めてよい。** HyperGraphRAG (2 部グラフで保管)、HIF (交換形式の必須フィールドは incidences だけ)、TypeDB (relation と role player)、Topic Maps (association と role)、Wikidata (statement と qualifier) が、どれも「関係そのものに ID を与え、要素との結び付きを 1 行ずつ持つ」形に収束している。
2. **2 項の辺は「要素 2 個の超辺」として同じ表に入れる。** 別の仕組みを作らない。2 項へ潰す clique expansion は元に戻せない (どの集合だったかが消える) ので保管には使わず、star expansion (incidence の 2 部グラフ) を唯一の正本にする。
3. **探索と順位付けは 2 部グラフ上の Personalized PageRank (PPR) で足りる。** ただし要素の重みが超辺ごとに変わらないランダムウォークは clique graph 上のウォークと同値で、高次の情報を使っていない (Chitra & Raphael 2019)。役割・滞在時間などで決まる超辺ごとの重み γ_e(v) を必ず持たせる。
4. **規模の心配は当面いらない。** 30 万ノード・12 万超辺・84 万 incidence の乱数データで、WL 15.0.1 の SparseArray だけで索引の構築 0.29 秒、PPR 40 反復 0.45 秒だった (実測)。ライブラリも学習も要らない。
5. **ハイパーグラフ RAG の共通の型は「超辺 = 自然文の記述を持つ検索対象」。** 超辺とエンティティを別々に索引し、当たったものから双方向に 1 段広げ、元のチャンクと合わせて LLM に渡す。HyperGraphRAG の ablation では超辺の検索を外したときの落ち方が最も大きい (F1 35.4 → 26.4)。
6. **グラフ系は単純な事実の検索で素の RAG に負けることがある。** 独立のベンチ (GraphRAG-Bench) と、HyperGraphRAG 自身の表 (StandardRAG が GraphRAG・LightRAG・HippoRAG2 を上回る) の両方がそう示す。語彙検索 (BM25) を常に併走させ、超辺は「関係をたどる・集合を示す」用途に使う。
7. **入れ子 (超辺を超辺の要素にする) は許す。** ubergraph・TypeDB の nested relation・RDF 1.2 の reifier・Topic Maps の reification と同じ考え。非循環を不変条件にし、探索は「ノードと超辺の両方を頂点にした有向グラフ (uber-Levi graph)」の上で同じ PPR を回す。
8. **超辺のプライバシーレベルは要素の最大値以上。** 要約は別のレベルを持つ。段ごとの索引は、その段で全要素が見える超辺だけで作る (一部の要素を伏せた超辺を低い段に出さない)。
9. **セッション (同時に開いていたノートブックと時刻) はそのまま超辺になる。** 先行例は Connections / Confluence (2008)、TaskTracer、UMEA。自動で入る超辺は弱い重み・提案の状態で入れ、ほかの自動提案の種にしない。
10. **WL 15.0.1 に組み込みの Hypergraph は無い** (`Names["System`*Hypergraph*"]` が空)。WolframInstitute/Hypergraph パクレットは書き換え系 (Wolfram model) 向けなので、小さな部分の描画に限って任意で使い、本体は SparseArray で自前に持つ。

## 2. 主な方式・システム・論文の一覧

### 2.1 ハイパーグラフ RAG と比較対象

| 名前 | 年 | 出典 | 何をするか | 長所 | 短所 | 規模・コストの目安 |
|---|---|---|---|---|---|---|
| HyperGraphRAG (Luo ほか) 【確】 | 2025 (NeurIPS 2025) | https://arxiv.org/abs/2503.21322 | LLM が文書を知識の断片に分け、断片 1 つ = 超辺 1 つ (自然文の記述 + 確信度) とし、その中のエンティティ (名前・型・説明・確信度) を結ぶ。保管は普通のグラフ DB 上の 2 部グラフ + 超辺用とエンティティ用の 2 つのベクトル索引。検索は両方を引いて双方向に 1 段広げ、チャンク検索の結果と合わせる | 構造が単純。超辺を文として検索できる。増分更新ができる | 抽出が LLM 頼み。判定も LLM | Medicine で 7,675 エンティティ・4,818 超辺、CS で 19,913・26,902。構築 3.08 秒 / 1k トークン・0.0063 ドル / 1k トークン (GPT-4o-mini)。k = 60 で飽和 |
| Hyper-RAG (Feng ほか、清華大) 【確】 | 2025 | https://arxiv.org/abs/2504.08758 | チャンク (1,200 トークン) からエンティティ・2 項の相関・3 個以上の高次の相関を取り出す。高次の相関は詳しい記述・短い一般化・キーワード・強さを持つ。質問からエンティティ用と相関用の 2 種のキーワードを作り、それぞれ頂点・超辺をベクトル検索して 1 段拡散する。Lite 版は頂点だけを引く | 2 項と高次を同じ器に入れる。元のチャンク文も渡して要約の誤りを減らす | 効果の数字に本文内で食い違いがある (6.3% / 6.0% の対象) | 検索の平均時間: RAG 0.033 秒、GraphRAG 2.83 秒、LightRAG 0.676 秒、Hyper-RAG 0.723 秒、Lite 0.315 秒 |
| Cog-RAG (Hu ほか) 【確】 | 2025 (AAAI 2026) | https://arxiv.org/abs/2511.13201v1 | 2 つのハイパーグラフを持つ。theme hypergraph (チャンクをまたぐ主題) と entity hypergraph (チャンク内の細かい高次関係)。まず主題を当て、それで細部の想起と拡散を導く | 大域 (主題) と局所 (細部) の 2 段。「集合に主題の名前と要約を付ける」設計の直接の先行例 | 数値は今回確かめていない | 未確認 |
| HGMem (Zhou ほか) 【確】 | 2025 (ICML 2026) | https://arxiv.org/abs/2512.23959v1 | 多段 RAG の作業記憶をハイパーグラフにする。超辺 = 記憶の 1 単位 (関係の記述 + 結ぶ頂点)。操作は update (記述だけ直す)・insertion・merging (2 つの超辺を LLM が 1 つの高次の超辺にまとめ、頂点は和集合)。次の検索は local investigation (超辺の頂点の近傍) と global exploration (記憶に無い所) を LLM が選ぶ | 事前に全部を抽出せず、問いに応じてその場で超辺を作る。merging が効く (外すと update を外すより落ちる) | merging は単純な問いで冗長を増やす。判定は GPT-4o | 3 段目あたりで頭打ち。コストは DeepRAG・ComoRAG と同程度 |
| HyperRAG (Lien ほか) 【確】 | 2026 (WWW '26) | https://arxiv.org/abs/2602.14470 | n 項の事実のハイパーグラフの上で多段推論。HyperRetriever (構造と意味から問いに応じた関係の鎖を学習で組む) と HyperMemory (LLM の内部知識でビーム探索を導く) | n 項のままだと推論の経路が短くなる | 学習が要る。超辺の作り方は abstract では分からない | 最強の比較対象に対し MRR +2.95%、Hits@10 +1.23% |
| HippoRAG 2 (Gutiérrez ほか) 【確】 | 2025 (ICML 2025) | https://arxiv.org/abs/2502.14802v2 | 通常の KG (OpenIE のトリプル) + passage ノード。句と passage の両方を種にして PPR を回し、passage ノードの得点で順位を決める | 学習なし。密なグラフで再現率が高い。トークンの増加が小さい | 2 項だけ | GraphRAG-Bench での平均トークン 1,008 (素の RAG 879、LightRAG 約 10 万) |
| GraphRAG-Bench 【確】 | 2025 (ICLR 2026 poster) | https://arxiv.org/pdf/2506.05690 | グラフ系 RAG がどの課題で効くかを測る | 独立の比較 | HyperGraphRAG は対象外 | 複雑な推論・要約ではグラフ系が勝ち (例: 小説の推論 53.38 対 42.93)、事実の検索では互角か負け。グラフの展開が冗長な情報を足すため |

HyperGraphRAG の表 (F1、Medicine / Agriculture / CS / Legal / Mix) 【確】: StandardRAG 27.90 / 27.43 / 28.93 / 37.34 / 43.20、GraphRAG 17.60 / 21.28 / 23.33 / 30.11 / 19.27、LightRAG 12.79 / 18.24 / 22.72 / 31.64 / 27.03、HippoRAG2 21.34 / 12.63 / 17.34 / 18.53 / 21.53、HyperGraphRAG 35.35 / 33.89 / 31.30 / 43.81 / 48.71。ablation (Medicine): 全部 35.4、エンティティ検索なし 29.8、超辺検索なし 26.4、チャンクとの融合なし 29.2。

### 2.2 n 項関係の知識表現

| 名前 | 年 | 出典 | n 項をどう持つか | 長所 | 短所 |
|---|---|---|---|---|---|
| Wikidata の statement + qualifier 【確】 | 2012〜 | https://www.wikidata.org/wiki/Help:Qualifiers | 主となる (項目, プロパティ, 値) に、プロパティと値の組 (開始・終了の時刻など) を足す。rank と出典も statement に付く | 主の 3 項だけでも意味が通る。大規模な実績 | 主の 3 項と修飾が非対称。集合を対等な要素の集まりとして表せない |
| hyper-relational KG / StarE (Galkin ほか) 【確】 | 2020 (EMNLP) | https://arxiv.org/abs/2009.10847 | 主トリプル + qualifier をそのまま符号化するメッセージ伝播。WD50K を作成 | qualifier を使うと link prediction が最大 25 MRR ポイント良くなる | 学習が要る |
| n 項 KRL のサーベイ 【確】 | 2025 | https://arxiv.org/html/2506.05626v2 | 形を 3 つに分ける: hyper-relational (主トリプル + 修飾)、role-value (役割と値の組の集合)、knowledge hypergraph (順序つきの組)。star-to-clique は不可逆で情報を失う、reification の補助エンティティは疎になる、と整理 | 形と失う情報の対応が分かる | 学習の手法が中心 |
| RDF 1.2 の triple term / `rdf:reifies` 【確】 | 2026-11-16 時点で W3C Candidate Recommendation Draft (取得したページの記載) | https://www.w3.org/TR/rdf12-concepts/ | トリプルを別のトリプルの目的語に置ける (triple term)。述語が `rdf:reifies` で目的語が triple term のトリプルを reifying triple と呼び、その主語 (reifier) に注釈を付ける | 「関係に ID を与えて注釈する」ことの標準化。1 つのトリプルに reifier を複数持てる | triple term は主語に置けない (generalized RDF でだけ可)。n 項は結局 reifier を中心にした複数トリプルになる |
| 従来の reification・named graph・singleton property 【記】 | 2004 / 2005 / 2014 | — | 文を表すノードに subject / predicate / object を張る。または文の集まりに名前 (第 4 の要素) を付ける。または文ごとに固有のプロパティを作る | 既存のトリプルストアで動く | トリプルが 4 倍、問い合わせが複雑、プロパティが爆発 |
| property graph の「関係ノード」【記】 | — | — | 関係を中間ノードにして、要素へ役割つきの辺を張る (= star expansion) | どのグラフ DB でも動く | 関係とものの区別がスキーマに無い |
| TypeDB (PERA モデル) 【確】 | 現行 3 系 | https://typedb.com/docs/use-cases/hypergraph/index.md | relation が役割 (`relates`) を宣言し、型が `plays` で役割を担う。役割の数は自由、同じ役割を複数の要素が担える。relation が属性を持ち、relation が別の relation の役割を担える (入れ子) | 役割と型の制約をスキーマで強制。n 項・入れ子・属性が全部そろう | 外部のサーバーが要る。資料は開発元のもの |
| OpenCog AtomSpace / Hyperon 【確】 | 2008〜 / 2023 | https://github.com/opencog/atomspace 、https://arxiv.org/abs/2310.18318 | Node と Link から成る metagraph (一般化したハイパーグラフ)。Atom は不変で一意 (同じ式は 1 つだけ)。変わる値は Atom に付く Value に置く | 「不変の構造」と「変わる注釈」を分ける設計。入れ子が自然 | 推論系が前提で重い。Link が Link を含むことは README に明記が無い (入れ子・合成ができるとだけ書いてある) |
| Datomic の datom 【確】 | 2012〜 | https://docs.datomic.com/datomic-overview.html | 事実 1 つ = (E, A, V, Tx, 追加か撤回か)。トランザクション自身がエンティティで、時刻と任意の事実を持てる | 追記だけの履歴と来歴の置き場が同じ仕組み | n 項は中間エンティティで表す |
| Topic Maps (ISO/IEC 13250-2, TMDM) 【確】 | 2006 | https://www.isotopicmaps.org/tmdm | association は 1 個以上の association role を持ち、各 role に型 (role type) と担い手がある。scope (その文が有効な文脈) を name・occurrence・association に付ける。topic が association や role を reify できる | n 項・役割・文脈・「関係についての関係」を 20 年前に標準化。型つきの役割の語彙の手本 | 実装が廃れた |
| conceptual graphs (Sowa) 【記】 | 1976 / 1984 | — | 概念ノードと関係ノードの 2 部グラフ。関係ノードの項数は自由、文脈 (入れ子のグラフ) を持つ | star expansion の源流。論理との対応が明確 | 実装は少ない |
| ubergraph (Joslyn & Nowak) 【確】 | 2017 | https://arxiv.org/pdf/1704.05547 | 超辺が超辺を要素に持てるようにハイパーグラフを再帰的に一般化。uber-Levi graph (基本の頂点と超辺を 1 頂点ずつ、所属を有向辺) に下ろす。非循環なら DAG | 入れ子の数理の定義がある | 自己参照を許すと基礎の公理に反する。アルゴリズムの実装はほぼ無い |

### 2.3 数理と道具

| 名前 | 年 | 出典 | 内容 | ライブラリなしで実装できるか |
|---|---|---|---|---|
| Zhou・Huang・Schölkopf 【確 (abstract)】 | 2006 (NIPS) | https://papers.nips.cc/paper/2006/hash/dff8e9c2ac33381546d96deea9922999-Abstract.html | スペクトラルクラスタリングをハイパーグラフへ拡張。Laplacian は Δ = I − D_v^{-1/2} H W D_e^{-1} Hᵀ D_v^{-1/2} (式は【記】) | できる。疎行列と `Eigensystem` の Arnoldi |
| Agarwal・Branson・Belongie 【記】 | 2006 (ICML) | — | clique expansion と star expansion の Laplacian が互いに近い関係にあることを示した | — |
| Chitra & Raphael 【確】 | 2019 (ICML) | https://arxiv.org/abs/1905.08287 | 超辺ごとの頂点の重み γ_e(v)。遷移確率 p(v,w) = Σ_{e∋v} (ω(e)/d(v)) (γ_e(w)/δ(e))、行列で P = D_V⁻¹ W D_E⁻¹ R。重みが超辺によらないと clique graph 上のウォークと同値。順位付けは再出発つきランダムウォーク (β = 0.4) | できる。疎行列の積 2 回 |
| Aksoy ほか (s-walk) 【確】 | 2020 (EPJ Data Science) | https://arxiv.org/abs/1906.11295 | s-walk = 隣り合う超辺が s 個以上の頂点を共有する超辺の列。s-線グラフ、s-距離、s-連結成分、s-closeness (調和平均の形)、dual (頂点と超辺を入れ替える) | 局所ならできる (Hᵀ·h_e)。全体の線グラフは密になる |
| IRMM (Kumar ほか) 【確 (abstract)】 | 2018 / 2020 | https://arxiv.org/abs/1812.10869 | 次数を保つ縮約でグラフに落として Louvain、切れた超辺の重みを繰り返し直す。縮約の重み w(e)/(δ(e)−1) は【記】 | できる (Louvain は組み込みで代用) |
| h-Louvain (Kamiński ほか) 【確】 | 2024 | https://arxiv.org/abs/2406.17556 | hypergraph modularity (クラスタに完全に入った超辺だけを数える) を Louvain で直接最適化すると失敗しやすいので、2-section の modularity との線形結合から始めて重みを移す | 自前で 200〜400 行。後回しでよい |
| hMETIS 【記】 | 1997〜 | — | 多段のハイパーグラフ分割 (回路設計が出自) | 外部の実行ファイル。採らない |
| HGNN / HyperGCN / AllSet 【確】 | 2019 / 2019 / 2022 | https://arxiv.org/abs/1809.09401 、https://arxiv.org/abs/1809.02589 、https://arxiv.org/abs/2106.13264 | 超辺の畳み込み / ハイパーグラフ上の GCN (共著・共引用・メールが例) / 2 つの多重集合関数として一般化 | 学習とラベルが要る。採らない |
| HyperNetX 【確】 | 2.3 | https://hypernetx.readthedocs.io/en/latest/overview/ | Python。s に基づく指標が中心。IncidenceStore と PropertyStore。HIF の主な提供元 | 検算用 |
| HypergraphX 【確】 | 2023 | https://arxiv.org/abs/2303.15356 | Python。表現の変換 (2 部・線グラフ・dual・clique)、高次の指標、疎化の統計フィルタ、生成モデル。重み・向き・符号・時間つきに対応 | 検算用 |
| XGI・SimpleHypergraphs.jl 【確 (名前と位置づけ)】 | 2020〜2023 | https://arxiv.org/pdf/2002.04654 (SimpleHypergraphs.jl) | Python / Julia。HIF に対応 | 検算用 |
| HIF (Hypergraph Interchange Format) 【確】 | 2024〜 | https://github.com/pszufe/HIF-standard | JSON。必須は incidences (edge・node、任意で weight・direction = head / tail・attrs)。nodes と edges は孤立・空のものや属性のための任意の欄 | 書き出しの形式として採る |
| Hypergraph-DB (iMoonLab) 【確】 | 2024〜 | https://github.com/iMoonLab/Hypergraph-DB | Python の軽量 DB。超辺 = 頂点 ID の組 + 属性の辞書。pickle か HIF で保存 | 設計の参考。100 万頂点の追加 1.75 秒、20 万超辺 1.82 秒 (README の自己申告) |
| WolframInstitute/Hypergraph 【確】 | 1.3.0 (2026-11-12) | https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ | WL のパクレット (MIT、WL 13.2 以上、58 シンボル)。辺ごとの対称性 (Ordered / Unordered / Cyclic / Directed)、`HypergraphIncidenceMatrix`、`HypergraphToGraph`、`HypergraphTransitionMatrix`、`SimpleHypergraphPlot`、`HypergraphDraw`、正準形と同型判定 | 描画と小さな検査に任意で使う |

### 2.4 集合への注釈とセッションの先行例

| 名前 | 年 | 出典 | 内容 | 今回への示唆 |
|---|---|---|---|---|
| Confluence (Gyllstrom・Soules・Veitch) 【確】 | 2008 (IIiX) | https://techreports.cs.unc.edu/papers/08-007.pdf | デスクトップ検索に task context を足す。ファイルシステムの操作を受け身で監視する Connections の上に、UI 上の操作の追跡を足し、タスクの同定の再現率が 25〜30% 良くなった | 「一緒に触ったもの」は内容を見なくても関係の手がかりになる。ファイルの開閉だけより UI の操作 (フォーカス) を足すほうが良い |
| TaskTracer 【確 (検索結果の要約)】 | 2005 (IUI) | https://web.engr.oregonstate.edu/~tgd/publications/iui2005-tasktracer.pdf | 利用者が宣言したタスクに、開いた・保存した資源を結び付ける。後に操作からタスクを推定。開いた回数と新しさ (指数減衰) でフォルダを並べる | 宣言 (所有者が名付けた集合) と推定 (自動のセッション) の両方を持つ。減衰つきの頻度 |
| UMEA 【確 (検索結果の要約)】・Connections・Stuff I've Seen 【記】 | 2003〜2005 | — | 作業の文脈ごとに資源をまとめる / アクセスの時間的な近さから関係を作る / 見たものすべての索引 | 同上 |
| 共引用・共著・メールのハイパーグラフ 【確 (HyperGCN の abstract)】 | — | https://arxiv.org/abs/1809.02589 | 引用する側の 1 文書 = それが引く文書の集合の超辺。メール 1 通 = 送受信者の超辺 | 「1 つのスライド KG が参照した資料の集合」「1 スレッドの段落の集合」をそのまま超辺にできる |
| Topic Maps の scope 【確】 | 2006 | https://www.isotopicmaps.org/tmdm | 文が有効な文脈を topic の集合で表す | 超辺に「どの文脈で有効か」を持たせる欄の手本 |
| Zotero の collection・Roam のページとブロック参照・Notion の relation・Web Annotation の複数 target 【記】 | — | — | 1 項目が複数の集合に属する / 任意の単位に ID を与えて参照する / 双方向の関係の欄 / 注釈の対象を複数にできる | 集合は「入れ物」でなく「所属の関係」として持つ (1 ノードが多数の集合に属する) |

## 3. 比較と選び方

前提: 利用者 1 人、ローカル、WL、段ごとの権限、増え続ける、イベントログ (JSON) + 作り直せる索引 (WXF)。

**採るもの**

- **incidence 3 表 (役割・向き・重みつき)。** 2.2 節の方式の共通部分で、JSON のイベントにも WXF の疎行列にもそのまま落ちる。HIF とほぼ同じ形なので、検算のために Python のライブラリへ書き出せる。
- **Topic Maps / TypeDB 流の「型ごとに閉じた役割の語彙」。** 役割が無いと有向の 2 項辺 (引用する側・される側) と無向の集合 (同時に開いた) を同じ表に入れられない。
- **AtomSpace / Datomic 流の「構造は不変、注釈は追記」。** 超辺の要素は作ったら変えない (変えるなら新しい超辺を作り、古いものを撤回する)。タグ・要約・状態は追記のイベントで変える。これで入れ子の非循環が自動的に保たれ、複数の PC のログの併合も単純になる。
- **2 部グラフ上の PPR (超辺ごとの重みつき)。** HippoRAG 2 が通常グラフで実証した「学習なし・種を混ぜる・passage も頂点にする」やり方の、ハイパーグラフ版に当たる。
- **超辺の記述文の索引 (BM25 と bge-m3)。** HyperGraphRAG・Hyper-RAG・HGMem が共通に持つ。既存の BM25 に「超辺の文書」を足すだけで済む。
- **HGMem 流の「必要になった時に作る・まとめる」。** 全メールから LLM で n 項関係を取り出すことはしない (高いレベルのものはローカル LLM だけになり時間がかかる)。作業中の問いに応じて超辺を提案し、受け入れられたものだけ残す。
- **Cog-RAG 流の 2 層 (主題の超辺と細部の超辺)。** コミュニティ検出の結果を「主題」の超辺として登録し、所有者が名前と要約を付ける。これが入れ子の主な使い道になる。

**採らないもの**

- **clique expansion での保管。** 不可逆。2 項の表示が要る所 (既存の Graph 表示、Louvain) では、その場で投影して使い捨てる。
- **RDF のトリプルストア・TypeDB・グラフ DB。** 外部のサーバーと別の問い合わせ言語が増え、段ごとの暗号化と合わない。RDF 1.2 はまだ勧告前で、triple term を主語に置けない。考え方 (reifier) だけ借りる。
- **HGNN・HyperGCN・AllSet・HyperRetriever などの学習する手法。** ラベルが無く、増え続けるたびに学習し直すことになる。テキストの埋め込み (bge-m3) を超辺の上で平均するだけの、学習なしの平滑化で代える (4.3 節)。
- **s-線グラフ全体の構築。** 次数 k の頂点 1 つで C(k,2) 本の辺ができ、疎なハイパーグラフでも密になる。必要な超辺 1 本ぶんだけを計算する。
- **hMETIS などの外部の分割器、hypergraph modularity の直接の最適化。** 最初は 2-section + 組み込みの `FindGraphCommunities` で足り、h-Louvain の報告でも直接の最適化は失敗しやすい。
- **WolframInstitute/Hypergraph パクレットへの依存。** 正準形・書き換え規則・列挙が主で、数十万の規模の索引・検索の道具ではない。読み込みの検証 (LoadVerify) の対象も増える。

## 4. 設計への具体的な提案

### 4.1 保管のスキーマ

ID の空間はノードと超辺で共有する (例: `sv://node/…`、`sv://hedge/…`)。incidence の要素はどちらでもよい。

**ノード表** (既存の各 KG のノード・メールの段落・ML のトピック・ノートブックへの参照。中身は複製せず、元の保管先を指す)

| 欄 | 内容 |
|---|---|
| `Id` | 安定した ID。再 ingest で変わらないこと (内容ハッシュか元の SourceId + 位置) |
| `Kind` | Concept / Section / Figure / Formula / MailParagraph / Topic / Notebook / Cell / Paper … |
| `Home` | 属する個別の KG やメールボックス (その KG 全体を表す超辺の ID でもよい) |
| `Label`・`Text` | 表示名と検索用の文 (索引の側だけに置き、ログには元への参照を書く) |
| `PL`・`AL` | プライバシーレベルとアクセスレベル |

**超辺表**

| 欄 | 内容 |
|---|---|
| `Id` | 安定した ID |
| `Type` | 4.6 節の語彙のどれか |
| `Directed` | True なら役割に tail / head の区別がある |
| `Label`・`Summary`・`Tags` | 集合そのものへの注釈。追記のイベントで変わる |
| `T0`・`T1` | 有効な期間、またはセッションの開始と終了 |
| `Weight` | 型の既定値 ω に掛ける個別の重み |
| `Status` | Proposed / Accepted / Rejected / Retracted |
| `Provenance` | 作り手 (Owner / Rule / LocalLLM / CloudLLM)、方法、確信度、根拠への参照、作った PC |
| `PL`・`SummaryPL` | 4.5 節 |
| `Key` | 重複の検出用: (Type, 役割つきの要素を整列したもの) のハッシュ。セッションは時刻も含める |

**incidence 表** (1 行 = 1 つの所属)

| 欄 | 内容 |
|---|---|
| `Edge`・`Member` | 超辺の ID と要素の ID (ノードか超辺) |
| `Role` | 型ごとに決めた役割の名前 |
| `Dir` | tail / head / none (HIF の direction と同じ) |
| `Pos` | 順序がある型での位置 (Precedes の列など)。無ければ欠損 |
| `Up`・`Down` | 探索用の重み。Up = 要素から超辺へ上る強さ c(v,e)、Down = 超辺から要素へ下りる強さ γ_e(v) |
| `Attrs` | 滞在の秒数、根拠の箇所など |

**イベントログ (JSON、追記だけ)** — Datomic の datom と同じく「何を・誰が・いつ・追加か撤回か」を 1 行に書く。

```json
{"ev":"HEdgeAdded","id":"sv://hedge/9f3a…","type":"Cites","directed":true,
 "members":[{"m":"sv://node/deckA/sec3","role":"citing","dir":"tail"},
            {"m":"sv://node/mail/2024…/p2","role":"cited","dir":"head"}],
 "pl":0.8,"status":"Proposed","prov":{"by":"LocalLLM","method":"ppr+bm25","conf":0.62},
 "t":"2026-12-26T10:15:00+09:00","host":"…"}
{"ev":"HEdgeAnnotated","id":"sv://hedge/9f3a…","tags":["不変量"],"summary":"…","summaryPL":0.8,"t":"…"}
{"ev":"HEdgeStatus","id":"sv://hedge/9f3a…","status":"Accepted","by":"Owner","t":"…"}
```

**索引 (WXF、段ごとに 1 組、作り直せる)**

- `Ids`: 行番号 ↔ ID (ノードを先、超辺を後)。
- `A`: (n+m)×(n+m) の SparseArray。要素 → 超辺に Up、超辺 → 要素に Down (4.3 節)。
- `H`: n'×m の 0/1 の incidence 行列 (s-overlap と 2-section 用)。
- `ByType`・`ByRole`: 型・役割ごとの超辺と行の番号。
- 超辺の文書 (Label + Summary + Tags + 要素の Label の先頭いくつか) の BM25 と bge-m3 の埋め込み。

### 4.2 2 項の辺と超辺を同じ仕組みで扱う

- 既存の Contains / Precedes / Supports は、同じ名前の Type で要素 2 個の有向超辺にする。incidence は `{Role: "src", Dir: tail}` と `{Role: "dst", Dir: head}`。
- 2 項の表示が要る所には投影の関数を 1 つ用意する: `BinaryView[type]` = その型で要素が 2 個の超辺を `src → dst` の辺の一覧に直す。既存の Graph 表示はこの出力をそのまま受け取れる。
- 引用と被引用は 1 本の有向超辺で持ち、逆向きは索引から引く。2 本を別々に保管しない (片方だけ消える事故を避ける)。
- 同じ 2 ノードの間に型の違う辺・根拠の違う辺が何本あってもよい (超辺が ID を持つので多重辺が自然に入る)。
- 「2 項か n 項か」で分岐するコードを書かない。違いは要素の数だけ。Wikidata の qualifier に当たるもの (根拠の段落・時刻など) は、属性で足りるなら `Attrs`、それ自体をたどりたいなら役割つきの要素 (例: `evidence`) にする。

### 4.3 超辺の上の探索と順位付け

**(a) 基本の式 (入れ子なし)。** Chitra & Raphael の記法で、W は |V|×|E| で W[v,e] = ω(e)·c(v,e)、R は |E|×|V| で R[e,v] = γ_e(v)、D_V と D_E は行の和。

- 遷移: P = D_V⁻¹ W D_E⁻¹ R。成分で書くと p(v,w) = Σ_{e∋v} (ω(e) c(v,e) / d(v)) · (γ_e(w) / δ(e))。
- PPR: x ← (1−α) s + α Pᵀ x。s は種の分布。
- 超辺の得点: y = Wᵀ D_V⁻¹ x (超辺を通る質量)。ノード集合への近さはこれで測る。

**(b) 入れ子も含む一般の形 (実装はこれ 1 つ)。** ノードと超辺を合わせた集合 M の上に重みつきの有向グラフを作る: 要素 i が超辺 j に属するとき、A[i,j] = Up(i,j)、A[j,i] = Down(j,i)。行で正規化して P = D⁻¹A とし、x ← (1−α) s + α Pᵀ x を回す。ノードの行の値がノードの得点、超辺の行の値が超辺の得点になる。入れ子がなく種がノードだけのとき、ノードの得点は (a) で減衰を α² にしたものと厳密に一致し、超辺の得点は α·y になる (下の実測で 4 桁まで一致を確認)。

```wolfram
(* ids: ノードの ID の後に超辺の ID を並べたもの。inc: <|"E"->超辺, "M"->要素, "Up"->c, "Down"->γ|> の一覧 *)
hgBuild[ids_List, inc_List] := Module[{pos, n, agg, i, j, A, d},
  pos = AssociationThread[ids -> Range[Length[ids]]]; n = Length[ids];
  agg = KeyValueMap[Append[#1, #2] &,            (* 同じ要素が同じ超辺に複数の役割で入る場合は足す *)
    GroupBy[inc, ({#M, #E} &) -> ({#Up, #Down} &), Total]];
  i = Lookup[pos, agg[[All, 1]]]; j = Lookup[pos, agg[[All, 2]]];
  A = SparseArray[Join[Transpose[{i, j}], Transpose[{j, i}]] ->
        N[Join[agg[[All, 3, 1]], agg[[All, 3, 2]]]], {n, n}];
  d = Clip[Normal[Total[A, {2}]], {$MinMachineNumber, Infinity}];
  <|"Pos" -> pos, "Ids" -> ids, "PT" -> Transpose[A/d]|>];

hgPPR[idx_, seeds_Association, alpha_ : 0.85, iters_ : 40] := Module[{s, x},
  s = Normal[SparseArray[Lookup[idx["Pos"], Keys[seeds]] -> N[Values[seeds]], Length[idx["Ids"]]]];
  s = s/Total[s]; x = s;
  Do[x = (1 - alpha) s + alpha idx["PT"] . x, {iters}];
  AssociationThread[idx["Ids"] -> x]];
```

**実測 (WL 15.0.1、今回の調査で実行)。**

- 乱数のデータ (ノード 30 万、超辺 12 万、超辺の大きさ 2〜12、incidence 839,989): 疎行列の構築 0.29 秒、PPR 40 反復 0.45 秒。対話には十分だが、FE の Dynamic の中では回さず、別のカーネルで計算して結果だけ渡す。
- 小さな例 (ノード a〜f、e1 = {a,b,c}、e2 = {c,d}、e3 = {d,e,f}、種 a): 上のコードのノードの得点は、(a) の 2 段のウォークを減衰 0.85² で回したものと一致した。さらに s1 = {e1, e3} という入れ子の超辺を足すと、e3 の得点が 0.033 → 0.085 に上がった (集合どうしを結ぶ超辺を通って関連が伝わる)。

**(c) 重みの決め方。**

- ω(e) = ω_type · Weight · |e|^(−β) · decay(e)。β は 0.5 から始める。大きな超辺 (KG 全体・長いスレッド) が質量を集めて薄くばらまくのを抑える。要素が上限 (例: 500) を超える超辺はウォークから外し、参照だけに使う。
- ω_type の初期値: 所有者が受け入れた辺 1.0、決定的な規則で入った辺 (スレッド・Contains) 1.0、主題のクラスタ 0.5、提案の状態の辺 0.3、セッション 0.2。decay はセッションだけ exp(−経過日数/τ) (現在地の用途で τ = 90 日。長期の関連を見る索引では減衰なし)。
- Down = γ_e(v) は役割と超辺ごとの量で決める: Session なら滞在の秒数の割合 (focus は open の 2 倍など)、Cites なら head 側 1.0・tail 側 ρ (逆向きにたどる強さ、0.5 から)、Thread なら根の段落を重く。**ここを一律 1 にすると clique expansion と同じ順位になる** (要点 3)。
- Up = c(v,e) は通常 1。「この要素からはこの集合へ上ってほしくない」場合 (常に開いている Todo ノートなど) に 0 へ近づける。

**(d) 種 s の作り方。** フォーカス中のノートブックのノード (重み 1)、ほかに開いているノートブック (0.3)、選択中のセルや直近に編集したセルに対応するノード (2)、検索欄の語の BM25 上位 (得点に比例)、チャットの直近の発話の埋め込み近傍。種は超辺でもよい (「このセッション」「このデッキ」から探す)。

**(e) 現在地 (ノード集合への近さ)。** 超辺 e の得点 x_e(s) を、種を一様にしたときの得点 x_e(一様) で割った比 (lift) で並べる。比を使わないと、いつも大きなハブ (よく開くノート、大きな KG) が 1 位になる。型ごとに上位を出す: 主題のクラスタの 1 位 = 「いまの関心の領域」、デッキの 1 位 = 「いちばん近いスライド」、スレッドの 1 位 = 「いちばん近い議論」。

**(f) 安い代替と段階。** 2 反復で止めた PPR は、HyperGraphRAG や Hyper-RAG の「当たった要素 → 超辺 → その要素」という双方向の 1 段の展開に当たる。最初の実装は 2〜3 反復の展開 + BM25 の併走でよく、PPR は反復の回数を増やすだけで得られる。局所だけを計算する forward push 【記: Andersen・Chung・Lang 2006】は、全体の反復が遅くなってから入れる。

**(g) s-overlap (超辺どうしの近さ)。** 0/1 の H について (HᵀH)[e,f] = |e ∩ f|。超辺 1 本ぶんは `Transpose[H] . H[[All, e]]` の 1 回で出る。使いどころ: 似たセッションを探す、2 つのデッキが共有する周辺知識の数。dual (Hᵀ を incidence と見る) の側では「s 回以上同じセッションで開いたノートブックの組」が出る。s ≥ 3 にすると偶然の同時オープンを落とせる。常時開いているノートの影響は PMI = log(n_ab·N / (n_a·n_b)) で割り引く。

**(h) コミュニティと主題の超辺。** 2-section の重み A₂ = H W_e (D_e − I)⁻¹ Hᵀ (対角は 0) を作り、組み込みの `FindGraphCommunities` に渡す。得たコミュニティを Type = Theme・Status = Proposed の超辺として登録し、所有者 (か LLM の下書き) が名前と要約を付ける。メールの段落まで含めると大きくなりすぎるので、最初は各 KG の概念ノードと、受け入れ済みの KG 間の辺だけで行う。

**(i) 学習なしの埋め込みの平滑化 (提案、先行の結果ではない)。** 超辺の埋め込み = 要約の埋め込みと要素の埋め込みの γ 重みつき平均の混合。ノードの埋め込みを「自分 + 属する超辺の平均」で 1 回だけ平滑化すると、HGNN の伝播 1 層から学習の重みを抜いたものになる。段ごとに別々に計算する。

### 4.4 入れ子の超辺を許すか

**許す。** 理由は 3 つ: (1) 「このセッションはあの会議の準備だった」「この 3 つのデッキは同じ主題」のような、集合についての関係がこの仕様の中心の要求である。(2) 入れ子を禁じて「集合を表すノード」を別に作ると ID が二重になり、同じ集合の注釈が 2 か所に分かれる。(3) 4.3 (b) のとおり探索の式は変わらない。

**条件。**

- **非循環。** 超辺の要素は作成の時に確定し、すでにある ID しか指せない (4.1 の「構造は不変」)。これで循環は作れない。要素の追加を許す型 (Theme など) では、追加のたびに「追加する要素の子孫に自分が居ないこと」を検査する。循環があると 4.3 (b) の A で上りと下りの重みが同じ位置にぶつかる。
- **注釈と関係を分ける。** タグ・要約・時刻は超辺の属性。別のものとの関係は、その超辺を要素にした新しい超辺。属性に ID の一覧を書いて関係の代わりにしない (索引から見えなくなる)。
- **深さ。** 保管では制限しない。UI で開くのは 2〜3 段まで。想定する層: ノード → 個別の関係・スレッド・デッキ・セッション → 主題・プロジェクト・期間。
- **レベルの伝播。** 4.5 の規則を再帰的に適用する (超辺を要素に持つ超辺の PL は、その超辺の PL 以上)。

### 4.5 プライバシーレベルと段ごとの索引

- 不変条件: PL(e) ≥ max(要素の PL)。これより下げられるのは、所有者の明示の匿名化の手続きを通ったときだけ。
- `Summary` は、作るときに読んだ要素の PL の最大値を `SummaryPL` として持つ。クラウドの LLM に作らせてよいのは、読ませる要素がすべてその段の上限以下のときだけ。高い段の要約を低い段の索引の文書に入れない。
- 段 k の索引に入れるもの: PL(e) ≤ k で、**すべての要素が段 k で見える**超辺と、その incidence。要素の一部だけが高い超辺を「見える要素だけに切り詰めて」低い段に出すことはしない (超辺があること自体と要素の数が、伏せた側の存在を示してしまう)。
- 価値が高いのは段をまたぐ辺 (公開のスライドの節 ↔ 機密のメールの段落) で、これは高い段の索引にだけ現れる。低い段の View では「この先に上の段で見える関連がある」という件数も出さない。
- lift の分母 (一様な種での得点) も段ごとに計算する。段をまたいで使い回すと、高い段の構造が得点の差として漏れる。

### 4.6 超辺の型の初期の語彙

| Type | 役割 | 向き | 例 | 作り手と状態 |
|---|---|---|---|---|
| Contains・Precedes・Supports | src・dst | 有向 | 個別の KG の中の既存の辺 | 既存のワークフロー (Accepted) |
| Deck | member・source・derived | 無向 | 1 つのスライド KG 全体と、元の論文・翻訳ノート・計算ノート | 決定的 (Accepted) |
| Thread | root・reply | 無向 | メールのスレッド、ML のトピックの段落の集合 | 決定的 (Accepted) |
| Cites | citing・cited・evidence | 有向 | スライドの節 → メールの段落、節 → 別のデッキの概念 | 所有者か提案 |
| SameConcept | member | 無向 | 別々の KG にある同じ概念の 2〜n 個のノード | 提案 → 受け入れ |
| DiscussedIn | topic・discussion | 有向 | 概念 (の集合) ↔ それを議論したスレッド (の集合) | 提案 → 受け入れ |
| Session | focus・open・edited | 無向 | ある時間に同時に開いていたノートブック、触ったセルのノード | 自動 (弱い重み、提案の種にしない) |
| Theme | member | 無向 | コミュニティ検出で得た主題。要素は概念ノードやデッキ・スレッドの超辺 | 自動の提案 → 所有者が名付ける |
| Collection | member | 無向 | 所有者が手で集めた集合 (タグと要約を付けるためのもの) | 所有者 |

決定的なつながり (スレッド、Contains、明示の引用) があるものは、それを先に使い、類似での提案は決定的なつながりの無いものだけに出す。自動で入った超辺 (Session・提案の状態のもの) は、ほかの自動の提案の種に使わない (連鎖を止める)。

### 4.7 UI への含意 (この主題の範囲)

- 補助の View の単位を「超辺のカード」にする: 型、名前、タグ、要約、期間、要素の数、状態 (受け入れ / 却下のボタン)、開くと要素の一覧。ノードの一覧より、集合のカードの一覧のほうが少ない行で文脈を示せる。
- 並べ方は 4.3 (e) の lift の順。型ごとの欄 (関連するデッキ / 議論 / 主題 / 過去のセッション) に分ける。
- 小さな部分 (超辺が数十本まで) の図示は 2 通り: 2 部グラフとして描く (超辺を小さな四角のノードにする。既存の Graph 表示がそのまま使える) か、凸包で囲む (WolframInstitute/Hypergraph の `SimpleHypergraphPlot` が使えるが、重なりが多いと読めない)。一望の UI は 2 部グラフを主題の超辺で畳んだ地図にする。
- 検索欄は超辺の文書とノードの文書の両方を引き、当たりを種にして PPR を回す。チャット欄は当たった超辺の要約と、要素の元の文 (チャンク) の両方を LLM に渡す (HyperGraphRAG・Hyper-RAG がともに元の文を併せている)。

### 4.8 評価の方法

1. **辺の復元。** 受け入れ済みの KG 間の超辺を 1 本ずつ隠し、その要素の一部を種にして残りの要素が上位に戻るかを測る (MRR、Hits@10)。同じ種で、2-section 上の PPR (clique expansion)・γ を一律にした PPR・γ を役割で変えた PPR の 3 つを比べる。差が出なければ、重みの設計が効いていない。
2. **提案の精度。** 提案した超辺の受け入れ / 却下のログから precision@k を型ごとに出す。却下が多い型は ω_type を下げるか提案をやめる。
3. **現在地。** セッションのログで、時刻 t までの状態から「次に開いたノートブック」が上位 5 件に入る割合。比較の相手は「最近開いた順」と「BM25 だけ」。
4. **素の検索との比較。** 単純な事実の問い (特定のメールの内容など) では BM25 だけの結果と比べ、超辺の展開を足して悪くならないことを確かめる (GraphRAG-Bench の教訓)。
5. **速度。** 段ごとの索引の構築、PPR 1 回、s-overlap 1 回の時間を、実データの規模で記録する。
6. **検算。** PL 0 の部分だけを HIF で書き出し、HyperNetX か HypergraphX で次数・s-連結成分・2-section を計算して自前の実装と突き合わせる。

## 5. 落とし穴と未解決の問題

- **巨大な超辺。** KG 全体・長いスレッド・「2024 年度」のような集合はウォークの質量を吸って全体にばらまく。|e|^(−β)、大きさの上限、lift での正規化の 3 つを最初から入れる。
- **重みが一律だと高次の情報を使っていない。** 保管がハイパーグラフでも、γ が超辺によらなければ順位は clique expansion と同じになる。評価 1 で必ず確かめる。
- **著者の報告の数字をそのまま信じない。** HyperGraphRAG・Hyper-RAG・HGMem は判定に LLM を使い、データも小さいものがある。Hyper-RAG は本文の中で改善の幅の書き方が食い違う。独立のベンチに HyperGraphRAG は入っていない。
- **LLM による n 項関係の抽出のコスト。** HyperGraphRAG の構築は 1k トークンあたり約 3 秒 (クラウドの小型モデル)。数万通のメールを高いレベルのままローカルの LLM で処理すると現実的でない。全件の抽出はせず、決定的な超辺 (スレッド・デッキ・セッション) と、作業の時の提案に限る。
- **要約からの漏洩。** 高いレベルの要素から作った要約・タグ・主題の名前が、低い段の索引や View に出ると漏れる。`SummaryPL` を索引の作成の時に必ず見る。超辺の存在と要素の数も情報である。
- **ID の安定性。** 再 ingest やセルの削除で要素の ID が変わると、超辺が宙に浮く。撤回の印 (tombstone) と、ID の付け替えのイベント (旧 → 新) を用意する。浮いた超辺は消さずに「要素を失った」状態で残す。
- **重複と同一性。** 同じ要素の集合に型の違う超辺が付くのは正常。同じ型・同じ要素の重複は `Key` で検出する。ただし「同じ概念」を表す SameConcept が部分的に重なって増えると推移的な併合の問題になる (併合は自動でせず、所有者に見せる)。
- **役割の語彙の発散。** 役割を自由な文字列にすると、探索の重みが決められなくなる。型ごとに閉じた列挙にし、足すときは型の定義を変える。
- **入れ子の読みにくさ。** 数理は簡単でも、3 段を超えると所有者が何を見ているか分からなくなる。UI では段を限る。
- **セッションの雑音。** 常時開いているノート、起動しただけで触っていない窓、複数の作業の同時進行。滞在の秒数で γ を決め、PMI と s ≥ 3 で落とす。それでも「同時に開いていた」は弱い証拠なので、受け入れ済みの辺と同じ重みにしない。
- **s-線グラフと 2-section の密化。** どちらも全体を作ると密になる。局所か、大きさの上限つきで作る。
- **hypergraph modularity。** 直接の最適化は失敗しやすいという報告がある。2-section の結果で不満が出てから h-Louvain を検討する。
- **RDF 1.2 への書き出し。** いまは Candidate Recommendation Draft。外部と交換する必要が出たら HIF を先に使う。
- **未解決。** (1) 超辺の適切な粒度 (1 つの議論を 1 本にするか、論点ごとに分けるか) の基準。(2) 提案の状態のまま放置された超辺の忘却。(3) 有効な期間を持つ関係 (ある時期だけ正しかった関連) の探索での扱い。(4) 複数の PC のイベントログの併合での同じ超辺の重複。(5) 段ごとに別の索引を持つときの、lift や主題のクラスタの段の間での不一致の見せ方。

## 6. 参考文献

### 確かめたもの (今回の検索結果か取得したページ)

- Luo ほか, HyperGraphRAG, NeurIPS 2025. https://arxiv.org/abs/2503.21322 / https://proceedings.neurips.cc/paper_files/paper/2025/hash/df55ee6e59f8ac4a625219e11fe9ddba-Abstract-Conference.html (本文 v3 を取得: 構築・保管・検索・表・コスト)
- Feng ほか, Hyper-RAG, 2025. https://arxiv.org/abs/2504.08758 (本文 v1 を取得)。Nature Communications 掲載という書誌レコードが検索結果にあった (本文は未確認)
- Hu ほか, Cog-RAG, AAAI 2026. https://arxiv.org/abs/2511.13201v1 / https://ojs.aaai.org/index.php/AAAI/article/view/40363/44324 (検索結果の要約まで)
- Zhou ほか, HGMem, ICML 2026. https://arxiv.org/abs/2512.23959v1 / https://proceedings.mlr.press/v306/zhou26bk.html (本文 v1 を取得)
- Lien ほか, HyperRAG, WWW '26. https://arxiv.org/abs/2602.14470 (abstract)
- Gutiérrez ほか, HippoRAG 2, ICML 2025. https://arxiv.org/abs/2502.14802v2 / https://proceedings.mlr.press/v267/gutierrez25a.html
- GraphRAG-Bench (When to use Graphs in RAG), ICLR 2026 poster. https://arxiv.org/pdf/2506.05690 (本文 v3 を取得)
- Galkin ほか, StarE, EMNLP 2020. https://arxiv.org/abs/2009.10847
- n 項の知識表現学習のサーベイ, 2025. https://arxiv.org/html/2506.05626v2
- W3C, RDF 1.2 Concepts and Abstract Syntax. https://www.w3.org/TR/rdf12-concepts/
- Wikidata Help:Qualifiers. https://www.wikidata.org/wiki/Help:Qualifiers
- TypeDB の文書. https://typedb.com/docs/use-cases/hypergraph/index.md / https://typedb.com/fundamentals/pera-model-guide
- OpenCog AtomSpace の README. https://github.com/opencog/atomspace 、Goertzel ほか, OpenCog Hyperon, 2023. https://arxiv.org/abs/2310.18318 (abstract)
- Datomic Overview. https://docs.datomic.com/datomic-overview.html
- ISO/IEC 13250-2 Topic Maps Data Model. https://www.isotopicmaps.org/tmdm
- Joslyn & Nowak, Ubergraphs, 2017. https://arxiv.org/pdf/1704.05547
- Zhou・Huang・Schölkopf, Learning with Hypergraphs, NIPS 2006. https://papers.nips.cc/paper/2006/hash/dff8e9c2ac33381546d96deea9922999-Abstract.html (abstract。Laplacian の式は記憶)
- Chitra & Raphael, ICML 2019. https://arxiv.org/abs/1905.08287 / https://proceedings.mlr.press/v97/chitra19a.html (式と定理を本文で確認)
- Aksoy ほか, Hypernetwork Science via High-Order Hypergraph Walks, 2020. https://arxiv.org/abs/1906.11295 (定義を本文で確認)
- Hypergraph Random Walks, Laplacians, and Clustering, 2020. https://arxiv.org/pdf/2006.16377 (検索結果の要約)
- Kumar ほか, Hypergraph Clustering: A Modularity Maximization Approach, 2018. https://arxiv.org/abs/1812.10869 / https://link.springer.com/doi/10.1007/s41109-020-00300-3 (abstract)
- Kamiński ほか, Modularity Based Community Detection in Hypergraphs (h-Louvain), 2024. https://arxiv.org/abs/2406.17556
- Feng ほか, HGNN, AAAI 2019. https://arxiv.org/abs/1809.09401 / Yadati ほか, HyperGCN. https://arxiv.org/abs/1809.02589 / Chien ほか, AllSet, ICLR 2022. https://arxiv.org/abs/2106.13264
- HNN のサーベイ. https://arxiv.org/pdf/2404.01039 / Adaptive Expansion for Hypergraph Learning. https://arxiv.org/html/2502.15564v1 (展開の種類と情報の損失、検索結果の要約)
- HyperNetX. https://hypernetx.readthedocs.io/en/latest/overview/ / https://joss.theoj.org/papers/10.21105/joss.06016
- Lotito ほか, Hypergraphx, 2023. https://arxiv.org/abs/2303.15356
- SimpleHypergraphs.jl. https://arxiv.org/pdf/2002.04654 / 高次の線グラフの並列計算. https://arxiv.org/pdf/2010.11448
- HIF. https://github.com/pszufe/HIF-standard / Hypergraph-DB. https://github.com/iMoonLab/Hypergraph-DB
- WolframInstitute/Hypergraph パクレット. https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/
- Gyllstrom・Soules・Veitch, Activity put in context (Confluence), IIiX 2008. https://techreports.cs.unc.edu/papers/08-007.pdf (冒頭を読んで確認)
- TaskTracer, IUI 2005. https://web.engr.oregonstate.edu/~tgd/publications/iui2005-tasktracer.pdf (検索結果の要約まで)
- 手元の確認: WL 15.0.1 で `Names["System`*Hypergraph*"]` と `Names["System`*Hyperedge*"]` は空。`IncidenceMatrix`・`IncidenceGraph`・`IncidenceList`・`PageRankCentrality`・`LinkRankCentrality`・`FindGraphCommunities` はある (通常のグラフ用)

### 記憶だけのもの (今回は確かめていない)

- Agarwal・Branson・Belongie, Higher order learning with graphs, ICML 2006。Zien ほか 1999 (clique / star expansion の出自)
- Karypis ほか, hMETIS, 1997〜1999
- Andersen・Chung・Lang, Local graph partitioning using PageRank vectors, FOCS 2006 (forward push)
- Sowa の conceptual graphs (1976 / 1984)、ISO/IEC 24707 Common Logic
- RDF の従来の reification、Carroll ほか named graphs (2005)、Nguyen ほか singleton property (WWW 2014)、RDF-star の Community Group の報告
- Soules & Ganger, Connections (SOSP 2005)、Kaptelinin, UMEA (CHI 2003)、Dumais ほか Stuff I've Seen (SIGIR 2003)
- Zotero の collection、Roam Research のブロック参照、Notion の relation、W3C Web Annotation Data Model の複数 target
- HGNN の伝播の式 X' = σ(D_v^{-1/2} H W D_e^{-1} Hᵀ D_v^{-1/2} X Θ)、Kumar の縮約の重み w(e)/(δ(e)−1)
- `PageRankCentrality[g, α, β]` の第 3 引数で種の分布を与えられること (関数の存在だけ確認)
- XGI の論文 (JOSS 2023)、Wolfram Physics 系の `WolframModel` などの ResourceFunction と SetReplace
