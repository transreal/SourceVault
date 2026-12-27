# Wolfram Language 15 のグラフ・ハイパーグラフ・意味検索・ノートブック UI — 調査メモ

- 調査日: 2026-12-26。WebSearch 13 回 (上限 18 回)。公式文書・リポジトリのページは WebFetch で読んだ。
- 実カーネルでの確認: `$Version` = "15.0.1 for Microsoft Windows (64-bit) (July 2, 2026)"。`Names`・`Options`・`PacletFind` と、数頂点の小さな式だけを評価した (2.5 節)。
- 印の意味: **[確]** = 取得したページか実カーネルで確かめた。**[記]** = 記憶だけ (未確認)。**[推]** = 確かめた事実からの見積もり・推論 (未計測)。

## 1. 要点

1. **15.0.1 のシステムにハイパーグラフの関数は無い** (`Names["System`*Hypergraph*"]` = `{}`) [確]。ハイパーグラフはパクレット (WolframInstitute/Hypergraph 1.3.0、2026-11-12) か Function Repository (WolframModelPlot、HypergraphPlot) か SetReplace で、どれも小さな対象 (Wolfram model の研究) 向け。大きさの限界は文書に無い。
2. **the KG の正本を `Graph` 型にしない**。`Graph` は対の辺しか持てず、注釈 (`AnnotationValue`) を 1 つずつ書くと極端に遅い事例がある (7,000 頂点で 5,000 回の代入に 15 時間という報告) [確]。正本は「連想 + 接続行列 (SparseArray)」とし、`Graph` は必要な部分だけをその場で作る「計算と表示の器」として使う。
3. `Graph` は多重辺とタグを持てる (`DirectedEdge[u, v, tag]`)。タグ付きの辺に独自の注釈も付く。`PageRankCentrality[g, α, β]` は β にベクトルを渡すと個人化 PageRank になる。どちらも実カーネルで確かめた [確]。
4. **ベクトル索引は 2 系統ある**。組み込みの `CreateVectorDatabase` / `VectorDatabaseSearch` (14.1〜、近似、ディスク上、メタデータで絞り込み可、距離は Cosine など 5 種、精度は Integer8 / Real32 / Real64) と、自前の行列 + `Nearest` / 内積。`NearestFunction` は `BinarySerialize` で往復できた [確]。暗号化が要る段 (高い PL) は自前、低い段は VectorDatabase も選べる、という分け方が合う。
5. `CreateSemanticSearchIndex` の `FeatureExtractor` は既定が "MiniLM" だが、**「文字列のリスト → ベクトルのリスト」の関数を渡せる** [確]。ローカルの bge-m3 をここに差せる。14.3 から `RerankingMethod` (既定は `SemanticRanking`) が入った [確]。
6. **ローカルの OpenAI 互換サーバーは公式の LLM サービスに無い**。`LLMConfiguration` の文書にある接続先は OpenAI・Anthropic・GoogleGemini・Cohere・DeepSeek・Groq・MistralAI・TogetherAI (サービス一覧には xAI・AlephAlpha も) で、BaseURL の指定は文書に無い [確]。ローカルは自前の HTTP クライアント (`URLRead` / `URLSubmit`) を続ける。
7. **補助 View はパレット型の別窓が第一候補**。`AttachCell` は親の窓の外へ出られず、中身で動くのはコントロールだけ [確]。15.0 のサイドバーは Notebook Properties と AI Assistant の 2 用途だけで、自作はできない (「将来の版で一般的な仕組み」と予告) [確]。
8. **フォーカスの切り替えは FE の Dynamic で受ける**。`EventHandler` / `NotebookEventActions` に窓の活性化のイベントは無く、窓の事象は "WindowClose" だけ [確]。公式の例は `NotebookDynamicExpression -> Dynamic[If[InputNotebook[] === EvaluationNotebook[], …]]` で、`InputNotebook[]` は Dynamic が追跡する [確]。パレットは InputNotebook になれないので、補助 View を触っていても `InputNotebook[]` は作業ノートを指し続ける [確]。
9. **大量の点は 1 個の `Point[{…}]` にまとめ、Tooltip を点ごとに付けない**。多要素の形は FE が速く描く (公式の解説) [確]。当たり判定は `EventHandler` 1 個 + `MousePosition` + `Nearest` で行う [推]。14.3 から `PlotInteractivity -> False` がある [確]。
10. デスクトップのノートブックに HTML / WebGL を埋め込む手段は無い。`EmbeddedHTML` はクラウド用で、デスクトップでは外部ブラウザを開くボタンになる [確]。WebGL が要るなら外部ブラウザを別プロセスとして使う。

## 2. 主な方式・システム・関数の一覧

### 2.1 ハイパーグラフ

| 名前 | 版・年 | 何をするか | 長所 | 短所・限界 | 出典 |
|---|---|---|---|---|---|
| システム組み込み | 15.0.1 | なし。`IncidenceMatrix` / `IncidenceGraph` / `IncidenceList` は通常のグラフ用 | — | 有向ハイパーグラフに当たる型も無い | 実カーネル [確] |
| WolframInstitute/Hypergraph | 1.3.0 (2026-11-12)、WL 13.2 以上、MIT | `Hypergraph` 型。超辺は頂点リスト + 対称性 ("Ordered" / "Unordered" / "Cyclic" / "Directed")。`HypergraphIncidenceMatrix`、`IncidenceHypergraph`、`HypergraphToGraph`、`HypergraphEmbedding` (2D / 3D)、`Hypergraph3D`、`HypergraphDraw`、`SimpleHypergraphPlot`、`HypergraphRule`、`Hypermatrix`、`CanonicalHypergraph` など 58 記号。`EdgeLabels` / `VertexLabels` の例あり | 型として扱える。描画・同型判定・書き換えまでそろう | 大きさ・速さの記述なし (`HypergraphLargeQ`、`SetHypergraphSummaryThresholds` は大きいものを要約表示にする仕組み)。文書の一部は書きかけ。手元の PC には未導入 (`PacletFind` が空) | https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ [確] |
| `HypergraphEmbedding` (同パクレット) | 同上 | 頂点の座標を返す。`SimpleHypergraphPlot` と同じ配置で、辺の重み付きのばね埋め込み | 座標だけ取り出して自前で描ける | 規模の記述なし | https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ref/HypergraphEmbedding.html [確] |
| `ResourceFunction["WolframModelPlot"]` | 6.0.1 (2025-10-03)、Wolfram Research | 超辺のリストを描く。超辺は多角形 (既定) か部分グラフ ("HyperedgeRendering")。"Ordered" / "Cyclic"。`VertexCoordinates`、`GraphHighlight`、`EdgeStyle` | 導入が要らない (ResourceFunction)。座標を外から渡せる | 配置の方式は非公開。重なる超辺は見分けにくいと明記。規模の記述なし | https://resources.wolframcloud.com/FunctionRepository/resources/WolframModelPlot/ [確] |
| `ResourceFunction["HypergraphPlot"]` | 2.1.0 (2022-09-12)、Jaebum Jung | 超辺を「頂点集合を囲む半透明の領域」で描く (`SubsetBoundary`、`SubsetBoundaryScale`)。`BaseLayout` は "SpringEmbedding" (既定) か "RadialEmbedding" | 集合らしい見た目。the KG の「ノード集合」に近い | 例は小さいものだけ。2022 年から更新なし | https://resources.wolframcloud.com/FunctionRepository/resources/HypergraphPlot/ [確] |
| SetReplace (maxitg/SetReplace) | WL 12.3 以上、C++17 のコンパイラ、MIT | 集合の書き換え系。`WolframModel`、`HypergraphPlot`、`RulePlot`、`HypergraphToGraph`、`IsomorphicHypergraphQ`、`GeneralizedGridGraph` | 中核が C++ | リポジトリから `./install.wls` でビルドして入れる。書き換えの研究用で、知識グラフの用途には過剰。リリースの日付は確認できず | https://github.com/maxitg/SetReplace [確] |

### 2.2 グラフ

| 関数 | 版 | 確かめたこと | 出典 |
|---|---|---|---|
| `Graph` + タグ付きの辺 | `EdgeTaggedGraph` は 12.1 | `Graph[{…}, {DirectedEdge["a","b","cites"], DirectedEdge["a","b","discussed"], …}]` で多重辺 + タグ。`EdgeTags`・`EdgeIndex`・`IncidenceMatrix`・`IndexGraph` (タグを保つ)・`NeighborhoodGraph`・`FindGraphCommunities`・`PageRankCentrality` が動く。`EdgeTaggedGraph[{e…}]` はタグを自動で 1, 2, … と振る。`EdgeTaggedGraph[{辺…}, {タグ…}]` の形は評価されなかったので、タグは辺の第 3 引数に書く | 実カーネル [確]、https://reference.wolfram.com/language/ref/EdgeTaggedGraph.html |
| `Annotate` / `AnnotationValue` | 12.1 [記] | タグ付きの辺に独自のキー ("Evidence" -> …) を付けて読めた。ただし 1 件ずつの代入は非常に遅い事例 (141×141 の格子から約 7,000 頂点、辺の重み 5,000 回の代入で約 15 時間。`Graph[edges, EdgeWeight -> w]` で一括なら 1 秒未満) | 実カーネル [確]、https://community.wolfram.com/groups/-/m/t/3349757 [確] |
| `PageRankCentrality[g, α, β]` | 8.0、更新 10.3 / 14.1 (15.0 の新機能の一覧にも名前がある) | β は「初期の中心性」。c = α Aᵀ D⁻¹ c + β を解く。文書に personalization の語は無いが、5 頂点の路で β = {1,0,0,0,0} とすると {0.290, 0.330, 0.195, 0.130, 0.055} (一様なら {0.135, 0.246, 0.239, 0.246, 0.135})。結果は正規化される。オプションは `Method`・`PerformanceGoal`・`WorkingPrecision` | 実カーネル [確]、https://reference.wolfram.com/language/ref/PageRankCentrality.html |
| `FindGraphCommunities` | 9.0、更新 10.0 / 10.3 | `Method`: "Modularity" (既定)・"Centrality"・"CliquePercolation"・"Hierarchical"・"Spectral" (例に "VertexMoving")。Louvain / Leiden の名前・解像度のパラメータ・重なりのあるコミュニティは文書に無い。重み付き・有向・多重に対応。例は 10⁴ 頂点 | https://reference.wolfram.com/language/ref/FindGraphCommunities.html [確] |
| `FindGraphPartition` | — | オプションなし (`Options` = `{}`)。k 個のほぼ等しい大きさに分ける | 実カーネル [確] |
| `GraphLayout` | 8.0、更新 14.2 / 14.3 | 頂点の配置 25 種: SpringElectricalEmbedding (ほとんどのグラフに最適)、HighDimensionalEmbedding (大きいグラフに最適)、SpectralEmbedding、LayeredEmbedding、RadialEmbedding、HyperbolicRadialEmbedding / HyperbolicSpringEmbedding (14.3)、SymmetricLayeredEmbedding (14.2) ほか。辺の束ね "DividedEdgeBundling" / "HierarchicalEdgeBundling"。ばね系の下位設定に Multilevel・Octree・MaxIteration・Tolerance など。`GraphLayout -> None` は配置を計算しない | https://reference.wolfram.com/language/ref/GraphLayout.html [確] |
| `NeighborhoodGraph` | — | 既定では表示しなくても配置を計算する。50,000 頂点の BA グラフで 61.2 秒、`GraphLayout -> None` で 0.019 秒 (11.1 での報告) | https://community.wolfram.com/groups/-/m/t/1071528 [確] |
| 配置と描画の時間 | 2013 年の計測 | `RandomGraph[{10000, 20000}]`: `GraphEmbedding` 約 4.45 秒、`ToBoxes` 5.64 秒 (2 回目 1.31 秒)、`Rasterize` 3.38 秒。`GraphEmbedding` の座標 + `GraphicsComplex` + `Line` で描くと 1 秒未満 | https://community.wolfram.com/groups/-/m/t/44114 [確] |
| 配置は遅延 | 2024 年 | `Graph[…, GraphLayout -> …]` は設定を持つだけで、座標は必要になったときに計算される (`GraphEmbedding[g]` の 1 回目が重い)。40 万頂点・2,400 万辺で座標の取り出しに 67.7 秒 | https://community.wolfram.com/groups/-/m/t/3331113 [確] |
| コミュニティ検出の速さ | 2014 年 | `RandomGraph[{15000, 75000}]` の生成 0.033 秒、`FindGraphCommunities` 1.18 秒 (14 個)。同じ規模の `LayeredGraphPlot` は 1 時間たっても終わらず | https://community.wolfram.com/groups/-/m/t/255345 [確] |
| `GraphValuePlot` | 15.0 | 頂点・辺の値を大きさ・色・形・不透明度で描く。注釈名や中心性の名前 ("PageRankCentrality" など) も渡せる | https://reference.wolfram.com/language/ref/GraphValuePlot.html [確] |
| `TaggedNestGraph`、ハイライト (halo)、`VertexShapeFunction` の連想引数 | 15.0 | タグ付きの辺を持つグラフを作る。タグごとに色分け。GPU による中核のグラフ計算の高速化 (実験的) の記述もある | https://writings.stephenwolfram.com/2026/06/launching-version-15-of-wolfram-language-mathematica-built-in-useful-ai-lots-of-new-core-functionality/ [確] |
| `CommunityGraphPlot` | — | `CommunityRegionStyle`・`CommunityBoundaryStyle`・`CommunityLabels` がある。重なる集合を渡せるかは未確認 | 実カーネル (オプション名) [確] |

### 2.3 意味検索・ベクトル・LLM

| 関数 | 版 | 確かめたこと | 出典 |
|---|---|---|---|
| `CreateVectorDatabase` | 14.1 | `{vec…} -> {val…}`。値は文字列のラベルか、タグ・メタデータの連想。`DistanceFunction`: Euclidean (既定)・SquaredEuclidean・Cosine・JaccardDissimilarity・Hamming。`WorkingPrecision`: "Integer8"・"Real32"・"Real64"。`GeneratedAssetLocation` で保存先 (`File[…]`・`CloudObject`・`None`)。`FeatureExtractor` 既定 `Identity`。要素ごとの削除・更新は文書に無い (追加は `AddToVectorDatabase`、全体は `DeleteObject`) | https://reference.wolfram.com/language/ref/CreateVectorDatabase.html [確] |
| `VectorDatabaseSearch` | 14.1、更新 14.2 | `[db, vec, n]`、`[db, vec, prop, n]`、`[db, vec -> f, …]` (f はメタデータを受ける絞り込み関数)。prop: "Distance"・"Element"・"Index"・"Metadata"・`All`。絞り込むと要求した件数より少なく返ることがある。オプションなし。ガイドの説明は「近似の最近傍探索」。アルゴリズム名・規模の数字は文書に無い | https://reference.wolfram.com/language/ref/VectorDatabaseSearch.html、https://reference.wolfram.com/language/guide/LLMFunctions.html [確] |
| `VectorDatabaseObject` | 14.1、更新 14.2 | 情報は WXF、ベクトルは別ファイル。`VectorDatabaseObject[File[…]]` で読み直す (移動後は `OverwriteTarget -> True`)。性質: "Dimensions"・"DistanceFunction"・"ID"・"Location"・"Metadata"・"Vectors"・"WorkingPrecision" | https://reference.wolfram.com/language/ref/VectorDatabaseObject.html [確] |
| `CreateSemanticSearchIndex` | 14.1、更新 14.2 | 入力は文字列・`File`・`URL`・`ContentObject` など。長い入力は自動で分割 (`Method` の "MaximumItemLength"・"MinimumItemLength"・"ContextPadding"・"SplitPattern")。`FeatureExtractor`: "MiniLM" (既定、ローカルの SentenceBERT 系)・`LLMConfiguration`・**独自の関数** (文字列のリスト → 同じ長さのベクトルのリスト)。`index["Database"]` でベクトル DB を取り出せる。`WorkingPrecision` 既定 "Real32" | https://reference.wolfram.com/language/ref/CreateSemanticSearchIndex.html [確] |
| `SemanticSearch` | 14.1、更新 14.3 | `[index, query -> f, prop]`。prop: "Item"・"Distance"・"ItemEmbedding"・"QueryEmbedding"・"Label"・"Tags"。`MaxItems` 既定 10。`RerankingMethod` (既定は `SemanticRanking`、候補数は Max[MinItems, k·MaxItems])。語彙検索との併用 (hybrid) は無い | https://reference.wolfram.com/language/ref/SemanticSearch.html [確] |
| `TextSearch` / `CreateSearchIndex` | 10.2、更新 12.0 | `Method`: "BM25"・"TFIDF"。`Language` オプションはあるが、日本語・CJK の分かち書きや n-gram の記述は無い | https://reference.wolfram.com/language/ref/CreateSearchIndex.html [確] |
| `Nearest` / `NearestFunction` | 6.0、更新 11.1 | `Method`: "KDtree" ("LeafSize")・"Octree"・"Scan"。例では 3 次元 10⁶ 点は KDtree が、20 次元 10⁵ 点は Scan が速い。`data -> "Index"` と `DistanceFunction -> CosineDistance` は動き、`BinaryDeserialize[BinarySerialize[nf]]` の往復後も同じ結果。追加の API は無い (作り直し) | https://reference.wolfram.com/language/ref/Nearest.html、実カーネル [確] |
| `DimensionReduce` | 10.1、更新 11.3 | `Method`: "UMAP"・"TSNE" ("Perplexity"・"LinearPrereduction")・"PrincipalComponentsAnalysis"・"LatentSemanticAnalysis"・"Isomap"・"LLE"・"MultidimensionalScaling"・"Autoencoder"・"Hadamard"・"Linear"。`TargetDevice`、`RandomSeeding` 既定 1234。UMAP の下位設定は文書に無い | https://reference.wolfram.com/language/ref/DimensionReduce.html [確] |
| `FeatureSpacePlot` | 更新 14.3 / 15.0 | 14.3 で `LabelingTarget` (ラベルを付ける点の数)。14.3 でテキスト用の学習済み `FeatureExtract` | https://writings.stephenwolfram.com/2025/08/new-features-everywhere-launching-version-14-3-of-wolfram-language-mathematica/ [確] |
| `LLMConfiguration` | 13.3、更新 14.1 / 14.3 / 15.0 | キー: "Model" (名前・`{service, name}`)・"Prompts"・"Temperature"・"MaxTokens"・"StopTokens"・"Reasoning"・"Tools"・"ToolMethod" ("Service" / "Textual")。名前付き: "WolframAIAccess"・"WolframAIAssistant"・"AgentOne"。BaseURL・ローカルのサーバーの記述は無い | https://reference.wolfram.com/language/ref/LLMConfiguration.html [確] |
| 対応サービス | 15.0 | OpenAI・Anthropic・GoogleGemini・xAI・TogetherAI・DeepSeek・MistralAI・Cohere・Groq・AlephAlpha。Ollama・LM Studio・llama.cpp は無い | https://reference.wolfram.com/language/guide/ListingOfSupportedExternalServices.html [確] |
| ローカル LLM の実例 | 2024 | Ollama へ `HTTPRequest` + `URLSubmit` でストリーム受信する手順 (Windows 向け、Community)。「LLM* の関数の既定にできるか」という質問には答えが付いていない | https://community.wolfram.com/groups/-/m/t/3201543、https://community.wolfram.com/groups/-/m/t/3235028 [確] |
| `LLMGraph` / `LLMGraphSubmit` | 14.3 | ノードは `LLMFunction`・`Function` (カーネルで評価)・連想 ("EvaluationFunction"・"LLMFunction"・"ListableLLMFunction"・"Input"・"TestFunction")。依存がそろったノードから非同期に走る。循環は不可 | https://reference.wolfram.com/language/ref/LLMGraph.html [確] |
| `ChatObject` / `ChatEvaluate` / `ChatSubmit` | `ChatSubmit`・`LLMSynthesizeSubmit` は 14.2 | 非同期のチャット。`LLMEvaluator -> <|"Model" -> {"OpenAI", "gpt-4"}|>` の形で接続先を選ぶ | https://writings.stephenwolfram.com/2025/01/launching-version-14-2-of-wolfram-language-mathematica-big-data-meets-computation-ai/ [確] |
| Chat Notebook (Chatbook) | 手元は Wolfram/Chatbook 2.7.0、Wolfram/LLMFunctions 2.3.2 | `'` でチャット入力セル、`~` でチャットブロック。設定はセル・節・ノートブック・全体の 4 段。15.0 で chatbar (`ShowChatbar`) と AI Assistant のサイドチャット。公開リポジトリの README は OpenAI だけに触れる | https://github.com/WolframResearch/Chatbook、実カーネル [確] |
| Agent Tools | 15.0 | `DeployAgentTools` で外の AI 環境 (Claude Code など) から Wolfram の道具を使う。`LLMEvaluator` に "AgentOne" | 15.0 の発表記事 [確] |

### 2.4 ノートブックの UI

| 機能 | 版 | 確かめたこと | 出典 |
|---|---|---|---|
| `AttachCell` | 12.2、更新 14.1 | 親は `BoxObject`・`CellObject` (一緒にスクロール)・`NotebookObject` (窓の中で固定)・`NotebookSelection[…]`。位置 `{hor, ver}`、距離 `Offset` など。**保存されない。親の窓の外へは出ない。中で動くのはコントロールだけ**。`RemovalConditions`: "EvaluatorQuit"・"MouseExit"・"MouseClickOutside"・"ParentChanged"・"SelectionExit"。消すのは `NotebookDelete` | https://reference.wolfram.com/language/ref/AttachCell.html [確] |
| サイドバー | 15.0 | Notebook Properties と AI Assistant のサイドチャットの 2 つだけ。「将来の版で一般的な仕組みを」。`System`*Sidebar*` の記号は無い | 15.0 の発表記事、実カーネル [確] |
| `FrontEndDynamicExpression` | 8.0 | FE 全体のオプション。`Dynamic[expr]` を画面に出さずに追跡して更新する。`$FrontEnd` にも `$FrontEndSession` にも置ける。例は開いているノートブックの数を `Print` するもの。`Refresh[…, UpdateInterval -> 5]` で間引ける | https://reference.wolfram.com/language/ref/FrontEndDynamicExpression.html [確] |
| `NotebookDynamicExpression` | 8.0 | そのノートブックが見えているあいだ更新される。公式の例: `Dynamic[If[InputNotebook[] === EvaluationNotebook[], Print["Selected at ", Now]]]` (選ばれたら印字) | https://reference.wolfram.com/language/ref/NotebookDynamicExpression.html [確] |
| `EventHandler` / `NotebookEventActions` | 6.0 | 事象はマウス・キー・`{"MenuCommand", name}`・"WindowClose"。**窓の活性化・フォーカスの事象は無い**。マウスホイールも一覧に無い。`Method` の既定 "Preemptive" は 5 秒で打ち切り、"Queued" は主リンクで打ち切りなし | https://reference.wolfram.com/language/ref/EventHandler.html、https://reference.wolfram.com/language/ref/NotebookEventActions.html [確] |
| `Dynamic` | 6.0 | 既定: `SynchronousUpdating -> True`・`TrackedSymbols -> All`・`UpdateInterval -> Infinity`。画面に出るまで評価されない。同期の Dynamic は DynamicEvaluationTimeout で打ち切り。`SynchronousUpdating -> False` は打ち切られない | https://reference.wolfram.com/language/ref/Dynamic.html、実カーネル [確] |
| `SelectedNotebook` / `InputNotebook` | 3.0 | パレットは SelectedNotebook になれるが、ふつう InputNotebook にはなれない。`Dynamic[CurrentValue["NotebookSelected"]]` という例がある。`Dynamic[Notebooks[]]` は 6.0.2 から自動で更新される (Wolfram 社員の投稿) | https://reference.wolfram.com/language/ref/SelectedNotebook.html、https://forums.wolfram.com/mathgroup/archive/2007/Nov/msg00093.html [確] |
| 窓のオプション | — | `WindowFloating`・`WindowClickSelect`・`WindowFrame`・`WindowMargins`・`WindowSize`・`WindowElements`・`WindowOpacity`・`WindowSelected`、`CreatePalette`・`PaletteNotebook` がある | 実カーネル (名前) [確] |
| 多数の図形 | — | `Point[{pt…}]`・`Line[{…}]`・`Polygon[{…}]` の多要素の形は FE が速く描く。100,000 点で `Point /@ data` は遅く `Point[data]` は速い (2008 年の MathGroup)。14.3 に `PlotInteractivity -> False` | https://reference.wolfram.com/language/tutorial/EfficientRepresentationOfManyPrimitives.html [確]、https://forums.wolfram.com/mathgroup/archive/2008/Jan/msg00340.html (検索結果の要約) |
| `EmbeddedHTML` | 10.0 | クラウドでは iframe。デスクトップでは外部ブラウザを開くボタンになることがある | https://reference.wolfram.com/language/ref/EmbeddedHTML.html [確] |
| `WebExecute` / `StartWebSession` | 12.0 | WebDriver で外のブラウザ (例は Chrome、`Visible -> False` でヘッドレス) を操作する。"JavascriptExecute"・"CapturePage" など。ノートブックの中には埋め込まれない | https://reference.wolfram.com/language/ref/WebExecute.html [確] |
| ソケット | `SocketConnect` 10.3、更新 15.0 | 15.0 で WebSocket ("WS" / "WSS") のクライアント。サーバー側になれるかは文書から分からない | https://reference.wolfram.com/language/ref/SocketConnect.html [確] |
| その他 15.0 | 15.0 | ギガバイト級のノートブックと実時間の検索、`NotebookTheme`、`DarkModePane`、1 引数の `Monitor`、`IncrementalObject` (14.3 の `IncrementalFunction` の上) | 15.0 の発表記事 [確] |

### 2.5 実カーネル (15.0.1) で確かめたこと

- `Names["System`*Hypergraph*"]` = `{}`。`Names["System`*Sidebar*"]` = `{}`。
- `System`*SemanticSearch*`: CreateSemanticSearchIndex・SemanticSearch・SemanticSearchIndex・SemanticSearchIndices・UpdateSemanticSearchIndex。
- `System`*VectorDatabase*`: AddToVectorDatabase・CreateVectorDatabase・VectorDatabaseObject・VectorDatabaseObjects・VectorDatabaseSearch。
- `System`LLM*`: LLMConfiguration・LLMEvaluator・LLMEvaluatorNames・LLMExampleFunction・LLMFunction・LLMGraph・LLMGraphSubmit・LLMPrompt・LLMPromptGenerator・LLMResourceFunction・LLMResourceTool・LLMSkill・LLMSynthesize・LLMSynthesizeSubmit・LLMTool・LLMToolRequest・LLMToolResponse。
- `System`*EventActions`: CellEventActions・FrontEndEventActions・NotebookEventActions。`*DynamicExpression*`: Cell / FrontEnd / Notebook の 3 つ。
- `Options[CreateSemanticSearchIndex]`: FeatureExtractor -> "MiniLM"、WorkingPrecision -> "Real32"。`Options[SemanticSearch]`: MaxItems -> 10、RerankingMethod -> Automatic。`Options[AttachCell]`: RemovalConditions -> {}。
- 導入済みのパクレット: Wolfram/Chatbook 2.7.0、Wolfram/LLMFunctions 2.3.2、ServiceConnection_OpenAI 13.4.2。Hypergraph・SetReplace は無い。
- 小さな式: タグ付きの多重辺の Graph、タグ付きの辺への `Annotate`、β がベクトルの `PageRankCentrality`、`CosineDistance` の `Nearest`、`NearestFunction` の `BinarySerialize` 往復 (結果は 2.2・2.3 節)。

## 3. 比較と選び方

前提は、利用者 1 人・ローカル・WL 15.0・段ごとの権限・増え続ける、である。

### (1) 保管と計算: `Graph` 型か、連想 + 疎行列か

**採る: 連想 + SparseArray の接続行列を正本にし、`Graph` は使うときに作る。**

- `Graph` は超辺を持てない。超辺を「超辺ノード」に直した 2 部グラフ (star expansion) なら持てるが、それは派生物である。
- 段 (PL) ごとに見える範囲を変えるには、行と列をマスクするだけで済む疎行列が向く。`Graph` だと段ごとに部分グラフを作り直す。
- 注釈を 1 件ずつ書く経路は遅い事例がある。属性は連想や詰めた配列の列で持つ。
- 追加が続くので、イベントログから索引 (WXF) を作り直せる形がよい。`Graph` の式を保存物にすると、版の違いと大きさの問題を抱える。
- ただし `FindGraphCommunities`・`GraphEmbedding`・`NeighborhoodGraph`・`GraphValuePlot` は使いたい。整数の頂点 (行番号) と `GraphLayout -> None` で都度作る。

**採らない**: `Graph` の注釈に本文・要約・PL を載せる設計。WolframInstitute/Hypergraph の `Hypergraph` 型を正本にする設計 (規模の裏付けが無く、パクレットの更新に縛られる)。

### (2) ハイパーグラフの描画

**採る: 2 段構え。**

- 局所の図 (ノード 50 個・超辺 10 個くらいまで): 自前の `Graphics`。2 部グラフの `GraphEmbedding` で座標を取り、超辺は「凸包をふくらませた半透明の領域」で描く。発想は WFR の HypergraphPlot と同じ。試作や見比べには `ResourceFunction["HypergraphPlot"]` と `WolframModelPlot` (`VertexCoordinates` を渡す) を使う。
- 大きな図: 超辺を領域で描かない。超辺は一覧の行やラベルとして出し、選んだときだけ所属ノードを強調する。

**採らない**: 全体図で超辺を多角形で描くこと (重なりで読めない。WolframModelPlot の文書にも重なりは見分けにくいとある)。SetReplace の導入 (C++ のビルドが要り、目的が違う)。

### (3) 埋め込みの索引

**採る: 段ごとに分けた自前の行列 (正本) + 総当たりの内積。低い段で件数が大きくなったら VectorDatabase に切り替えられるよう、呼び出しの口を 1 つにする。**

- 高い段は暗号化して保存する必要がある。VectorDatabase は `GeneratedAssetLocation` に WXF とベクトルのファイルを平文で置くので、暗号化の層と合わない。
- 要素の削除・更新が VectorDatabase の文書に無い。メールの再分解や匿名化のやり直しで困る。
- 1,024 次元では木の索引が効かない (文書の例でも 20 次元で Scan が速い)。10⁵ 件までは総当たりで足りる [推]。
- VectorDatabase の良い点は、ディスク上で大きな集合を扱えること、Integer8 に落とせること、メタデータの絞り込み関数である。低い段が 10⁶ 件に近づいたら使う。

**採らない**: `CreateSemanticSearchIndex` に本文を丸ごと渡して分割も任せる形 (分割と PL の管理は既にあるので二重になる)。ただし `FeatureExtractor` に関数を渡せること、`RerankingMethod` があることは、試作や比較の基準として使える。

### (4) 補助 View の作り方

**採る: パレット型の別窓 (`CreatePalette`、`WindowFloating -> True`)。作業ノートには必要なら小さな `AttachCell` か `DockedCells` で「現在地」のボタンだけを足す。**

| 方式 | 良い点 | 悪い点 | 判断 |
|---|---|---|---|
| パレット型の別窓 | 窓の外に置ける。触っても `InputNotebook[]` が変わらない。1 枚で全ノートブックに付き添える。保存しない設定が普通 | 画面の場所を取る。作業ノートの窓と連動して動かない | **主** |
| 通常のノートブックの別窓 | 文字を選べる、セルを貼れる | クリックすると InputNotebook が移り、フォーカスの推定が狂う | 検索結果を「ノートに書き出す」ときだけ |
| `AttachCell` (NotebookObject に固定) | 作業ノートの窓に貼り付く | 窓の外に出ない。本文を覆う。コントロールしか動かない。ノートブックごとに貼り直す。保存されない | 小さな印・ボタンだけ |
| `DockedCells` | 上の帯に常時出せる | 縦長の一覧に向かない。ノートブックの設定を変えると保存物に残る | 現在地ボタン・状態表示だけ |
| 15.0 のサイドバー | 見た目が最も良い | 15.0 では自作できない | 将来の移行先として口だけ用意 |

### (5) フォーカスの切り替えの検知

**採る: FE の Dynamic に `InputNotebook[]` を追跡させ、カーネルには「変わった」という記録だけを渡す。** ScheduledTask での見張りは予備にとどめる。

| 方法 | 版 | 可否 | 注 |
|---|---|---|---|
| パレットの中の `Dynamic[…InputNotebook[]…]` | 6.0〜 | ○ (`NotebookDynamicExpression` の公式の例と同じ仕組み) | パレットが見えているあいだだけ動く |
| `NotebookDynamicExpression` (各ノートブック) | 8.0〜 | ○ (公式の例) | ノートブックごとに設定が要る |
| `FrontEndDynamicExpression` (`$FrontEndSession`) | 8.0〜 | △ 文書の例は `Notebooks[]` の数。`InputNotebook[]` で再評価されるかは実機で確かめる | 窓に依らない。値は 1 つなので他の用途と合成する |
| `CurrentValue["NotebookSelected"]` | — | ○ (文書の例) | そのノートブックの中でしか使えない |
| 窓の活性化のイベント | — | × 存在しない | — |
| カーネルの ScheduledTask で `InputNotebook[]` を読む | — | △ | カーネルから FE を呼ぶので、FE が忙しいと詰まる。予備 |
| 15.0 の新しい仕組み | 15.0 | × 見当たらない | — |

## 4. 設計への具体的な提案

以下のコードは疑似コードで、未実行である (確かめた部分は 2.5 節のものだけ)。

### 4.1 データモデル

ノードも超辺も「安定な文字列 ID ↔ 行番号」の対応を持ち、計算は行番号で行う。

```wl
kg = <|
  "NodeId" -> {"deck:a#n12", "mail:…#p3", "nb:…", …},   (* 行番号 i → ID *)
  "NodeIx" -> <|"deck:a#n12" -> 1, …|>,                  (* ID → i *)
  "NodeKind" -> {…整数コード…}, "NodePL" -> {…0.〜1.…},   (* 詰めた配列 *)
  "EdgeId" -> {…}, "EdgeType" -> {…}, "EdgePL" -> {…},
  "EdgeW" -> {…}, "EdgeT0" -> {…}, "EdgeT1" -> {…},
  "Bt" -> SparseArray[…, {n, m}],   (* tail / 出どころ側の所属 0/1 *)
  "Bh" -> SparseArray[…, {n, m}]    (* head / 先の側の所属 0/1 *)
|>
```

- 向きの無い集合 (タグ付きのノード集合、同時に開いていたノートブック): `Bt` と `Bh` に同じ列を入れる。
- 対の有向辺 (引用): tail = {u}、head = {v}。被引用は `Bt` と `Bh` を入れ替えて読むだけなので、逆向きの辺を別に持たない。
- 超辺そのものの要約・タグは `"EdgeAttr"` の連想 (ID → 連想) に置き、行列には入れない。
- 段 τ で見える範囲: `maskE = UnitStep[τ - kg["EdgePL"]]`、`maskV = UnitStep[τ - kg["NodePL"]]`。重み `w = kg["EdgeW"] * maskE` として以下の式に渡す。
- 保存: イベントログ (JSON) が正本。上の連想は段ごとに `BinarySerialize` した WXF で置く。段をまたぐ超辺の PL は所属ノードの最大値以上にする。
- 追加: ログに 1 行足す → `Bt`・`Bh` に列を足す。SparseArray は列の追加で作り直しになるので、追加分は小さな「差分の行列」にためておき、一定数で本体に合流させる。

派生物 (どれも作り直せる)。`B = Bt + Bh` を 0/1 にしたものを使う。

- star expansion: `ArrayFlatten[{{0, B}, {Transpose[B], 0}}]`。超辺もノードになる 2 部グラフ。配置と局所の図に使う。
- clique expansion: `A = B . DiagonalMatrix[SparseArray[w/de]] . Transpose[B]` (対角は捨てる)。コミュニティ検出に使う。大きい超辺 (ML の過去ログの 1 トピックに数百件など) は辺の数が二乗で増えるので、`de` に上限を置くか、star expansion を使う。

### 4.2 アルゴリズム

超辺の上の個人化 PageRank (ノード → 所属する超辺を重みで選ぶ → その中のノードを一様に選ぶ)。

```wl
kgPPR[B_, w_, seed_, alpha_ : 0.85, iters_ : 30] :=
 Module[{Btr = Transpose[B], de, dv, s, p},
  de = Normal[Total[B]] /. 0 -> 1;    (* 超辺の大きさ (長さ m) *)
  dv = Normal[B . w] /. 0. -> 1.;     (* ノードの重み付き次数 (長さ n) *)
  s = seed/Total[seed]; p = s;
  Do[p = alpha (B . ((w/de) (Btr . (p/dv)))) + (1 - alpha) s, {iters}];
  p]
kgEdgeScore[B_, w_, p_] := (w/(Normal[Total[B]] /. 0 -> 1)) (Transpose[B] . p)   (* 超辺の近さ *)
```

- 有向の辺を向きどおりに歩くなら、行き先に `Bh`、出どころに `Bt` を使う。「関連を探す」用途では向きを無視した `B` でよい。
- 小さな部分 (数千ノード) なら `PageRankCentrality[g, 0.85, (1 - 0.85) s]` でも同じことができる [確]。全体では上の疎行列の反復のほうが、重み・段のマスクを入れやすい。
- 計算量: 1 回の反復は nnz(B) に比例する。nnz が 10⁶〜10⁷ なら 30 回で 1 秒前後かそれ以上と見積もる [推]。**主カーネルの Dynamic の中では走らせない**。作業用のサブカーネルか別プロセスで走らせ、結果の記号を書き換えて View を更新する。
- コミュニティ: `g = Graph[Range[n], UndirectedEdge @@@ pairs, EdgeWeight -> ws, GraphLayout -> None]; FindGraphCommunities[g]`。重みは `EdgeWeight` で一括して渡す (1 件ずつ注釈しない)。15,000 頂点・75,000 辺で約 1.2 秒という古い計測があるので、10⁵〜10⁶ では分の単位と見て、夜間の作り直しに回す [推]。解像度を変えられないので、階層は「コミュニティごとにもう一度分ける」再帰で作る。
- 近傍: `NeighborhoodGraph[g, v, 2, GraphLayout -> None]`。または行列で `Unitize[A . e_v]`。

### 4.3 埋め込みの索引

```wl
(* 段ごとに 1 組。ベクトルは長さ 1 に正規化しておく *)
emb[tier] = <|"Ids" -> {…}, "V" -> 行列 (N × d, 詰めた実数), "Meta" -> <|"Kind" -> {…}, "Time" -> {…}|>|>
kgVecSearch[tier_, q_, k_, keep_ : All] := Module[{s = emb[tier]["V"] . q, ix},
  If[keep =!= All, s = s keep - 2. (1 - keep)];      (* keep は 0/1 のマスク *)
  ix = Reverse[Ordering[s, -Min[k, Length[s]]]];
  Transpose[{emb[tier]["Ids"][[ix]], s[[ix]]}]]
```

- 問い合わせの段が τ のときは、τ 以下の段の索引をすべて引いて合わせる (段の数は 3〜4 に抑える)。
- 保存は `NumericArray[…, "Real32"]` を `BinarySerialize` したもの (高い段は既存の暗号化の層を通す)。メモリ上では詰めた実数の行列に戻す。1,024 次元・10⁵ 件で Real32 が約 0.4 GB、Real64 が約 0.8 GB [推]。
- 10⁵ 件を超えたら次のどれかにする: (a) PCA (`DimensionReduction[…, 256, Method -> "PrincipalComponentsAnalysis"]`) で 256 次元の粗い索引を作り、上位 200 件だけ元のベクトルで並べ直す。(b) 低い段を `CreateVectorDatabase[vecs -> metas, DistanceFunction -> CosineDistance, WorkingPrecision -> "Real32", GeneratedAssetLocation -> File[…]]` に移す。
- 索引はサブカーネルに常駐させ、主カーネルからは問い合わせだけを送る。
- 語彙検索 (既存の BM25、文字 n-gram) と合わせるときは順位の融合 (RRF: Σ 1/(60 + 順位)) にする。組み込みの `TextSearch` は日本語の扱いが文書に無いので、置き換えない。
- 並べ直しに `SemanticRanking` を使うかは、日本語での質を測ってから決める (多言語対応と発表記事にある)。高い段ではローカルで動くことを先に確かめる。

### 4.4 補助 View (パレット型の別窓)

```wl
kgOpenCompanion[] := CreatePalette[
  DynamicModule[{q = "", tab = 1},
   Column[{
     Dynamic[$kgFocusHeader],                              (* いまのフォーカス。計算済みの式を出すだけ *)
     InputField[Dynamic[q, (q = #; kgQueueSearch[#]) &], String, ContinuousAction -> False],
     TabView[{"関連" -> Dynamic[$kgRelatedView], "検索" -> Dynamic[$kgSearchView],
       "チャット" -> Dynamic[$kgChatView]}, Dynamic[tab]],
     Button["現在地", kgQueueWhereAmI[], Method -> "Queued"]}],
   Initialization :> kgCompanionInit[], SynchronousInitialization -> False],
  WindowTitle -> "KG", WindowFloating -> True, Saveable -> False,
  WindowSize -> {420, 900}, WindowMargins -> {{Automatic, 0}, {Automatic, 0}}]
```

- **Dynamic の中で一覧を組み立てない**。`$kgRelatedView` などは非同期の仕事が作った「描くだけの式」で、Dynamic はそれを表示するだけにする。これで 6 秒の打ち切りに触れない。
- ボタンは `Method -> "Queued"` にする (既定の "Preemptive" は 5 秒で切られる)。重い処理は Queued の中でも走らせず、サブカーネルに投げて戻る。
- 関連の一覧は、種類ごと (スライド・KG のノード・メール・トピック) に上位 5〜8 件、理由 (どの超辺でつながったか) を 1 行で添える。行を押すと、対象を開く・局所の図を出す・「この辺を採用 / 却下」を記録する。
- チャット欄は `InputField` + 自前の非同期クライアント。段に応じてローカルかクラウドかを選び、選んだ先を欄の横に常に表示する。Chatbook のチャットセルは接続先が公式のサービスに限られるので使わない。
- 作業ノートの側には、`AttachCell[nb, 小さなボタン, {Right, Top}, 0, {Right, Top}]` で「現在地」「補助 View を開く」を置ける。保存されないので、ノートブックを汚さない。

### 4.5 フォーカスの検知と「現在地」

```wl
(* 1. FE が InputNotebook[] の変化で呼ぶ。カーネル側は代入だけ *)
kgFocusNote[nb_NotebookObject] := ($kgFocusRaw = {nb, AbsoluteTime[]};)
kgFocusNote[_] := Null
(* 2. 置き場所の第一候補: 補助 View の中の見えない Dynamic *)
DynamicWrapper[view, kgFocusNote[InputNotebook[]]]
(* 3. 第二候補 (補助 View を閉じていても動かしたいとき。要実機確認) *)
CurrentValue[$FrontEndSession, FrontEndDynamicExpression] := kgFocusNote[InputNotebook[]]
```

- `kgFocusNote` の中で FE を呼び返さない (ファイル名の問い合わせなどをしない)。記録だけして戻る。
- 落ち着き待ち: `$kgFocusRaw` が 1.5 秒変わらなかったら「フォーカスが移った」と確定する。窓を次々にめくる動きを捨てるためである。
- 確定したら Queued の評価で、ノートブックの素性 (ファイルのパス → KG のノード ID) と開いている窓の集合 (`Notebooks[]` から補助 View・パレット・ヘルプを除く) を読み、ログに 1 行足す。
  `{"type": "focus", "t": …, "nb": id, "open": [id, …]}`
- 「同時に開いていた」超辺: 開いている集合が同じあいだは 1 つの超辺の区間 (`EdgeT0`〜`EdgeT1`) を伸ばし、変わったら新しい超辺を作る。重みは滞在時間で付ける。
- 未保存のノートブックはセッション限りの ID にし、保存されたら付け替える。ノートブックの `TaggingRules` に ID を書く方法は、ファイルを変えてしまうので既定にしない。
- 現在地の推定: 種のベクトル s を、フォーカス中のノートブックのノード (重み 1)、ほかに開いているもの (0.3)、直近に見たもの (半減期 20 分の減衰)、選択中のセルの文面を埋め込んで引いた上位 k 件 (類似度)、直近の検索語、の和にする。`kgPPR` で p を求め、上位のノードと `kgEdgeScore` の上位の超辺 (= ノード集合) を「現在地」として示す。地図の上では該当のコミュニティへ視点を移す。
- 予備: 補助 View が閉じていて第二候補も使えないときだけ、5〜10 秒おきの ScheduledTask で `InputNotebook[]` を読む。FE を呼んでいる最中なら何もしないで戻る。

### 4.6 一望の UI

- 座標は前もって作る (サブカーネル、夜間)。コミュニティを 1 個の超ノードにまとめたグラフ (数百〜2,000 個) を `GraphEmbedding[gc, "SpringElectricalEmbedding"]` で配置し、各コミュニティの中は埋め込みの `DimensionReduce[…, 2, Method -> "UMAP"]` か小さなばね配置で置く。結果は WXF に保存する。全ノードを一度にばね配置しない (10,000 頂点で配置 4 秒台 + 箱の生成 + 描画という古い計測がある)。
- 描画は `Graph` の表示を使わず、`Graphics` を自分で組む。
  `Graphics[{PointSize[…], Point[pts, VertexColors -> cols], 辺は Line[{…}] 1 個, 上位のラベル}, PlotRange -> Dynamic[view]]`
- 1 画面に送る点は 2 万個くらいまでに間引く [推]。視野の外は送らない。引いた視点ではコミュニティの円とラベルだけ、寄ると個々のノード、という 3 段くらいの詳細度にする。密度の下地は `Image` (2 次元の度数を色にしたもの) を 1 枚敷く。
- 当たり判定: `EventHandler[graphics, {"MouseClicked" :> kgPick[MousePosition["Graphics"]]}]` と、2 次元の `Nearest[pts -> "Index"]`。点ごとの `Tooltip`・`Button` は使わない。ホバーの表示は "MouseMoved" を 0.1 秒に間引いて同じ `Nearest` を引く。
- 拡大縮小はボタンとキー (`{"KeyDown", "+"}` など) とドラッグで行う。マウスホイールは `EventHandler` の事象の一覧に無い。
- 局所の図 (選んだノードの 1〜2 歩の近傍) は `Graph` をそのまま使ってよい。値の塗り分けは 15.0 の `GraphValuePlot`、超辺は 3 章 (2) の領域で描く。
- ラベルは視野の中の PPR か中心性の上位 30〜60 個だけにする。
- どうしても 10⁵ 点以上を滑らかに動かしたいときだけ、外部ブラウザ (WebGL) を別プロセスで開く。カーネルとのやり取りはローカルの HTTP かファイルにする。PL の高いデータを渡す経路が 1 つ増えるので、既定にはしない。

### 4.7 LLM の接続

- クラウド: `LLMSynthesize[…, LLMEvaluator -> <|"Model" -> {"Anthropic", name}|>]` のようにサービスを明示する。モデル名だけを渡さない。
- ローカル: 自前の `URLRead` / `URLSubmit` で `/v1/chat/completions` と `/v1/embeddings` を呼ぶ。公式の LLM 関数からは届かない。
- 辺の候補の検証を何段かに分けるなら、`LLMGraph` をスケジューラとして使える。ノードを `Function` にすれば中で自前のクライアントを呼べる。ただし利点は並行の管理だけなので、既存の非同期の仕組みがあれば要らない。
- 送る前に、問い合わせに含まれるノードの最大の PL と接続先の上限を比べる関所を 1 か所に置く。索引の段と同じ値を使う。

### 4.8 評価の方法

- 時間の予算: フォーカスの記録 50 ms 未満、関連の一覧の更新 (キャッシュあり) 300 ms 未満、地図の再描画 100 ms 未満、ベクトル検索 100 ms 未満、現在地 2 秒未満 (非同期)。`AbsoluteTiming` で測る (`Timing` は FE の描画を含まない)。
- 規模の試験: 合成データで n = 10⁴・10⁵・10⁶、nnz = 10 n として、`kgPPR`・`Graph` の生成・`FindGraphCommunities`・配置・WXF の読み書きを測る。測る前に 4 章の [推] の数字を信じない。
- 索引: 総当たりを正解として、VectorDatabase と PCA 粗索引の recall@10・recall@50 と遅延を比べる。日本語の問い合わせ 100 件 (メール・スライド・ML のトピックから作る) を固定の試験集合にする。
- FE の挙動: 隠れた FE (`UsingFrontEnd`) と実機の両方で、(a) 補助 View を触っても `InputNotebook[]` が変わらないこと、(b) 窓を切り替えると `kgFocusNote` が 1 回だけ呼ばれること、(c) `FrontEndDynamicExpression` が `InputNotebook[]` の変化で再評価されること、(d) ノートブックを 30 枚開いた状態での遅延、を確かめる。
- 辺の質: 補助 View の「採用 / 却下」をログに取り、種類ごとの採用率と、提示順位ごとの採用率を週ごとに見る。

## 5. 落とし穴と未解決の問題

1. **`Graph` は表示しなくても配置を計算することがある**。`NeighborhoodGraph` などには `GraphLayout -> None` を必ず付ける。出力セルに `Graph` を出さない (箱の生成が重い)。
2. **`Graph` の注釈を 1 件ずつ書かない**。重みは `EdgeWeight` で一括、その他の属性は外の連想に置く。
3. `PageRankCentrality` の β は文書上「初期の中心性」で、個人化という保証の言葉は無い。小さな例では期待どおりだったが、版が変わったら同じ試験を回す。
4. VectorDatabase の探索アルゴリズム・規模の上限・要素の削除は文書に無い。絞り込み関数を付けると件数が減ることがある。保存先のファイルは平文である。
5. `CreateSemanticSearchIndex` の既定 "MiniLM" を日本語の本文にそのまま使わない。独自の関数を渡した索引を別のセッションで読み直せるかは未確認である。
6. `AttachCell` は窓の外に出ず、本文を覆い、保存されない。親が編集されると消える設定もある。主な表示面にしない。
7. パレットの中の入力欄 (`InputField`) で日本語の入力 (IME) が安定して動くかは実機で確かめる。
8. `FrontEndDynamicExpression` は値が 1 つである。ほかの仕組みが使っていたら合成が要る。`$FrontEndSession` に置けば FE を閉じると消える。
9. Dynamic からカーネルへの呼び出しは割り込みで入る。中で FE を呼び返したり、重い処理をしたりすると固まる。記録だけにする。
10. `Dynamic[InputNotebook[]]` の追跡は、公式の例と古い社員の投稿から成り立つと判断したが、15.0 の新しいノートブックの基盤 (マルチスレッド) で同じかは実機の試験に回す。
11. サブカーネルや別プロセスはライセンスの席とメモリを使う。索引の常駐は 1 本にまとめる。
12. 15.0 の発表記事にある「中核のグラフ計算の GPU 化 (実験的)」は、対象の関数が分からない。当てにしない。
13. 配置の座標は、ノードが増えるたびに全体をやり直すと地図が毎回変わる。既存の座標を固定して新しい分だけ置く方式が要る (組み込みのばね配置に「一部固定」の指定があるかは未確認。自前の少数回の反復で足りる可能性が高い)。
14. 超辺を領域で描く方法は、重なりが 3〜4 個を超えると読めない。局所の図でも上位の超辺だけに絞る。
15. デスクトップのノートブックに HTML を埋め込めないので、WebGL の地図はノートブックの UI と別の窓になり、段ごとの権限の検査が二重になる。

## 6. 参考文献

### 確かめたもの (取得したページ)

- Stephen Wolfram, "Launching Version 15 of Wolfram Language & Mathematica" (2026-06): https://writings.stephenwolfram.com/2026/06/launching-version-15-of-wolfram-language-mathematica-built-in-useful-ai-lots-of-new-core-functionality/
- 同 14.3 (2025-08-05): https://writings.stephenwolfram.com/2025/08/new-features-everywhere-launching-version-14-3-of-wolfram-language-mathematica/
- 同 14.2 (2025-01-23): https://writings.stephenwolfram.com/2025/01/launching-version-14-2-of-wolfram-language-mathematica-big-data-meets-computation-ai/
- 同 14.1 (2024-07): https://writings.stephenwolfram.com/2024/07/yet-more-new-ideas-and-new-functions-launching-version-14-1-of-wolfram-language-mathematica/
- 15.0 の新機能の一覧: https://reference.wolfram.com/language/guide/SummaryOfNewFeaturesIn150.html
- WolframInstitute/Hypergraph (1.3.0): https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ 、`Hypergraph`: https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ref/Hypergraph.html 、`HypergraphEmbedding`: https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ref/HypergraphEmbedding.html
- WolframModelPlot: https://resources.wolframcloud.com/FunctionRepository/resources/WolframModelPlot/ 、HypergraphPlot: https://resources.wolframcloud.com/FunctionRepository/resources/HypergraphPlot/
- SetReplace: https://github.com/maxitg/SetReplace
- グラフ: https://reference.wolfram.com/language/ref/PageRankCentrality.html 、https://reference.wolfram.com/language/ref/FindGraphCommunities.html 、https://reference.wolfram.com/language/ref/GraphLayout.html 、https://reference.wolfram.com/language/ref/EdgeTaggedGraph.html 、https://reference.wolfram.com/language/ref/GraphValuePlot.html
- ベクトル・検索: https://reference.wolfram.com/language/ref/CreateVectorDatabase.html 、https://reference.wolfram.com/language/ref/VectorDatabaseSearch.html 、https://reference.wolfram.com/language/ref/VectorDatabaseObject.html 、https://reference.wolfram.com/language/ref/CreateSemanticSearchIndex.html 、https://reference.wolfram.com/language/ref/SemanticSearch.html 、https://reference.wolfram.com/language/ref/CreateSearchIndex.html 、https://reference.wolfram.com/language/ref/Nearest.html 、https://reference.wolfram.com/language/ref/DimensionReduce.html
- LLM: https://reference.wolfram.com/language/ref/LLMConfiguration.html 、https://reference.wolfram.com/language/ref/LLMGraph.html 、https://reference.wolfram.com/language/guide/LLMFunctions.html 、https://reference.wolfram.com/language/guide/ListingOfSupportedExternalServices.html 、https://github.com/WolframResearch/Chatbook 、https://resources.wolframcloud.com/PacletRepository/resources/Wolfram/Chatbook/
- ローカル LLM の事例: https://community.wolfram.com/groups/-/m/t/3201543 (Ollama、2024-06-29)、https://community.wolfram.com/groups/-/m/t/3235028 (Llama、2024-07-26)
- UI: https://reference.wolfram.com/language/ref/AttachCell.html 、https://reference.wolfram.com/language/ref/FrontEndDynamicExpression.html 、https://reference.wolfram.com/language/ref/NotebookDynamicExpression.html 、https://reference.wolfram.com/language/ref/EventHandler.html 、https://reference.wolfram.com/language/ref/NotebookEventActions.html 、https://reference.wolfram.com/language/ref/Dynamic.html 、https://reference.wolfram.com/language/ref/SelectedNotebook.html 、https://reference.wolfram.com/language/tutorial/CreatingPalettes.html 、https://reference.wolfram.com/language/ref/WindowClickSelect.html
- 描画・外部: https://reference.wolfram.com/language/tutorial/EfficientRepresentationOfManyPrimitives.html 、https://reference.wolfram.com/language/ref/EmbeddedHTML.html 、https://reference.wolfram.com/language/ref/WebExecute.html 、https://reference.wolfram.com/language/ref/SocketConnect.html
- 速さの事例 (Wolfram Community): https://community.wolfram.com/groups/-/m/t/44114 (2013、10,000 頂点の配置と描画)、https://community.wolfram.com/groups/-/m/t/1071528 (2017、NeighborhoodGraph)、https://community.wolfram.com/groups/-/m/t/255345 (2014、15,000 頂点)、https://community.wolfram.com/groups/-/m/t/3331113 (2024、40 万頂点)、https://community.wolfram.com/groups/-/m/t/3349757 (2025、注釈の遅さ)

### 検索結果に出たが中身を読んでいないもの

- OllamaSynthesize (Function Repository): https://resources.wolframcloud.com/FunctionRepository/resources/OllamaSynthesize/
- llamafile でローカル LLM を動かす投稿 (2024-01): https://community.wolfram.com/groups/-/m/t/3103787
- "Dynamic palette of open notebooks" (MathGroup、2007-11): https://forums.wolfram.com/mathgroup/archive/2007/Nov/msg00093.html
- 多数の点の描画 (MathGroup、2008-01): https://forums.wolfram.com/mathgroup/archive/2008/Jan/msg00340.html

### 記憶だけのもの (URL なし、未確認)

- `Annotate` / `AnnotationValue` の導入は 12.1。
- `Point[pts, VertexColors -> cols]` で点ごとに色を付けられる。
- `DockedCells` を `$FrontEndSession` の段で設定すると、ファイルを変えずに全ノートブックへ帯を出せる。
- `Button` の `Method` の既定は "Preemptive"。DynamicEvaluationTimeout の既定は 6 秒 (文書のページには既定値が無かった)。
- SetReplace の `HypergraphToGraph` に距離を保つ変換などの種類がある。
- 超辺の上のランダムウォーク・正規化ラプラシアンは Zhou, Huang, Schölkopf (2006) "Learning with Hypergraphs"、局所的な近似 PPR は Andersen, Chung, Lang (2006)。
