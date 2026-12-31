# SourceVault_thekgengine API リファレンス

## 概要
統合知識グラフ「theKG」のエンジン（仕様 03_theKG v0.1 の 11〜15 節）。コンテキストは `SourceVault``。ファイルは ASCII のみ。リポジトリ: https://github.com/transreal/SourceVault_thekgengine
依存: SourceVault_thekg（ストア。`SourceVault`TheKGPrivate`` の関数経由でのみ呼ぶ。未ロードなら Failure["TheKGStoreMissing"]）、SourceVault_privacy、NBAccess（承認シンボル登録）。
構成: Part 1 は小道具、歩行行列、PPR、Lift、Descent、1 呼び出しの文脈（Tier/MaxPL/Projection/時間/メモリ）、行列上の行・質量・経路、語彙インデックス（文字 n-gram BM25 を 1 つの疎行列に持つ）、Seeds。Part 2 は行・クラス・結び付き、共有語、候補のゲート、候補生成器、Related/Search、Sets、Where、CandidateDecide、ChatContext。末尾に privacy 契約とヘッドの登録。
不変条件:
- 1 呼び出しは 1 つの Tier のみ読む。メモリは Tier ごとに持ち、"l" の計算結果を "c" に流用しない。
- レイヤ S の超辺と Accepted でない超辺は、行列に入らず、シードにならず、歩行上のメンバーにもならない。通すオプションはない。
- クエリとシードはメモリ、ファイル、ログのいずれにも残さない。
- "Linked" は名指しされたシード（Basis Deterministic）から到達したものだけ。語から到達したものは "Suggested"。
- 候補は Tier "l" のみ。Tier "c" では "Suggested" は常に {}。
- 候補は人に見せる前と決定前の 2 回、ゲート（9 節）を通る。
- Where の結果は直接評価するオーナーにのみ返し（PrivacyLevel 1.0）、どこにも保存しない。
- ChatContext は LLM を呼ばない。候補は入らない。
共通規約:
- オプション名は文字列キー（例 "Tier" -> "c"）。未知のオプションや不正値は Failure["TheKGBadArgument", <|"Reason"->...|>] を返す。
- 共通オプション: "Tier" -> "c"（"c" または "l"）、"MaxPL"（数値。これを超える PrivacyLevel の行は除く）、"Projection" -> Automatic（呼び出し側が射影を渡すと内部の射影取得を省く）、"TimeBudget" -> 1（秒）。
- 行番号は 1..N が節点、N+1..N+M が超辺（超辺 m の行は N+m）。
- 純関数（WalkMatrix, PPR, Lift, Descend）はストアを読まない。

## 純関数（歩行）

### SourceVaultTheKGWalkMatrix[proj, opts]
KG の射影上のランダムウォークの行列を作る（純関数）。レイヤ S（候補）は常に除く。
→ <|"N", "M", "PT" (転置遷移行列), "RowSum", "Dangling", "Skipped" -> <|"Layer", "Status", "Size"|> (除外した超辺の行), "Params", "Tier", "ContentKey"|> | Failure
Options: "TypeWeights" -> Automatic ($SourceVaultTheKGTypeWeights の上に重ねる Association), "RoleWeights" -> Automatic ($SourceVaultTheKGRoleWeights の上に重ねる), "SizeExponent" -> 0.5 (超辺の重みを Size^-exp で割る), "MaxEdgeSize" -> 500 (これより大きい超辺は端点としてのみ残す。Infinity 可)
proj は Tier, N, M, Ids, Ix, Codes, Node, Edge, Inc, Text を持つ Association。

### SourceVaultTheKGPPR[matrix, s, opts]
開始ベクトル s（長さ N+M）、または列ごとの行列 s に対する個人化 PageRank（純関数）。各列は和 1 に正規化され、結果も和 1。行き場のない行の質量はシードに戻る。
→ ベクトル（s がベクトル）| 行列（列ごと）| Failure
Options: "Restart" -> 0.25 (0 < r <= 1), "MaxIterations" -> 40 (整数 >= 0), "Tolerance" -> 1.*^-6
matrix は WalkMatrix の結果（"N","M","PT","Dangling" が必要）。s は非負で各列の和が正。

### SourceVaultTheKGLift[x, pi0] → List
x/(pi0 + 1/Length[x])。シードから、どこからでも到達するより何倍多く到達するか（純関数）。x はベクトル、または群ごとに 1 列の行列。Length[x] === Length[pi0] が必要。

### SourceVaultTheKGDescend[children, mass, root, opts]
root から、親の質量の指定割合を保つ最大質量の子へ降りる（純関数）。children は <|id -> {id...}|>、mass は <|id -> number|>。
→ {<|"Id", "Share"|>...}（root が先頭で Share は 1）
Options: "Ratio" -> 0.6

## 語彙インデックス

### SourceVaultTheKGLexicalBuild[opts]
Tier の語彙インデックスを作り、KG のローカルフォルダに書く（同期。5 万行で最大 1 分）。現在の射影に合うインデックスは作り直さない。オーナー限定の書き込み。
→ <|"Status", "Tiers", "Seconds"|>
Options: "Tier" -> "c" ("c" | "l" | All)

### SourceVaultTheKGLexicalRank[query, opts]
クエリの語で KG の行を順位付けする。クエリはどこにも残さない。
→ {<|"Id", "Row", "Score"|>...} | <|"Status" -> "NoLexicalIndex", "Hint"|>
Options: "Limit" -> 30, "Tier" -> "c", "MaxPL", "Projection" -> Automatic, "TimeBudget" -> 1

## シード

### SourceVaultTheKGSeeds[focus | refs, opts]
フォーカス、または参照のリストを KG 内のシード群にする。項目は Id、または <|"Ref", "Weight", "Role", "Group", "Text"|>。同じ "Group"（1 つの窓）の項目は 1 群になる。
→ <|"Tier", "Empty", "Unresolved", "PrivacyLevel", "Groups"|>
Options: "Query" -> None, "Tier" -> "c", "MaxPL", "Projection" -> Automatic, "TimeBudget" -> 1

## 関連・検索

### SourceVaultTheKGRelated[seeds, opts]
シード（SourceVaultTheKGSeeds が受け取る形）に関連するものを返す。
→ <|"Status" -> "OK" | "NoSeeds" | "Weak" | "NoProjection", "Hits", "Linked" (ストアとオーナーの超辺で到達), "Suggested" (候補。未確認。Tier "l" のみ), "Sections", "Unread", "Truncated", "PrivacyLevel"|>
Options: "Query" -> None, "Classes" -> All, "PerClass" -> {6, 5}, "Restart" -> 0.25, "LiftMin" -> 3, "Tier" -> "c", "MaxPL", "Projection" -> Automatic, "TimeBudget" -> 1
タイトルの語で行を探すときは、項目に "Text" を付けて渡す。SourceVaultTheKGSeeds の結果は語を持たず、語だけで見つけた群（Basis Implicit）はここでは使われない。

### SourceVaultTheKGSearch[query, opts]
クエリの語だけから SourceVaultTheKGRelated と同じ束を返す。"Hits" は語が最もよく合う行。クエリはどこにも残さない。
→ Related と同形。Options は Related と同系（"Tier", "MaxPL", "Projection", "TimeBudget" ほか）。

### SourceVaultTheKGSets[seeds, opts]
名指しされたシードをメンバーに持つ、ストアとオーナーの超辺を、質量の大きい順に返す。
→ {<|"Id", "Type", "Label", "Tags", "Summary", "SummaryPL", "T0", "T1", "Size", "Status", "Layer", "PrivacyLevel", "Mass"|>...}
Options: "Limit" -> 8, "Tier" -> "c", "MaxPL", "Projection" -> Automatic

## 位置推定

### SourceVaultTheKGWhere[seeds, opts]
オーナーが KG のどこにいるかを推定する。直接評価するオーナーにのみ答え、PrivacyLevel 1.0。何も保存しない。
→ <|"Certainty" -> "Sure" | "Roughly" | "Unknown", "Measures", "Regions", "TopByType", "Alternatives", "Descent", "Point", "Reason", "Seeds"|>
"Unknown" のときは領域を返さず "Reason" のみ。
Options: "Exclude" -> {Id...} (今回除く領域), "Restart" -> 0.4, "LiftMin" -> 3, "Ratio" -> 0.6, "Tier" -> "c", "MaxPL", "Projection" -> Automatic

## LLM 用文脈

### SourceVaultTheKGChatContext[<|"Question", "Seeds", "SessionLevel"|>, opts]
LLM への質問用に、KG の関連行を番号付き資料とプロンプト文にまとめる。LLM は呼ばない。Role が "Front" のシードだけを使い（"Text" は使わない）、候補は入らない。
→ <|"Status" -> "OK" | "Empty" | "RouteDenied", "Route" -> "Local" (Tier "l") | "Cloud" (Tier "c"), "Tier", "PrivacyLevel", "QueryPrivacyLevel", "Front", "Citations" -> {<|"N", "Id", "Kind", "Class", "Title", "Date", "Why", "Excerpt", "PrivacyLevel"|>...}, "Prompt" (Id を含まない), "Dropped" -> <|reason -> number|>|> | <|"Status" -> "NoProjection", "Reason"|>
"Status" が "OK" 以外のとき "Prompt" は ""。Tier "c" で 0.5 以上のものがあると "RouteDenied"。
Options: "MaxChars" -> 6000 (プロンプト全体), "MaxItems" -> 12, "Tier" -> "c", "MaxPL", "Projection" -> Automatic, "TimeBudget" -> 1

## 候補

### SourceVaultTheKGCandidates[target, opts]
target（Id またはシード、最大 50）の超辺の候補を返す。未確認で、どこにも保存しない。Tier "l" のみ（Tier "c" では {}）。他に決定的な結び付きがあるものは候補にならない。
→ {<|"CandidateKey", "Type", "Members", "Layer" -> "S", "Basis", "Generator", "Score", "Evidence", "PrivacyLevel"|>...}
Options: "Generators" -> Automatic, "PerPartnerClass" -> 8, "PerPartner" -> 20, "Limit" -> 30, "MutualK" -> 8

### SourceVaultTheKGRegisterCandidateGenerator[name, assoc]
候補生成器を追加する。直接評価するオーナーのみ登録できる。承認が必要な書き込み。
assoc: <|"Fn", "Type", "Basis", "Default" -> False, "Tiers" -> {"l"}|>
Fn[<|"Projection", "Matrix", "Targets", "Lexical", "Limit"|>] は候補のリストを返す。他の候補は見えず、返したものも同じゲートを通る。
例: SourceVaultTheKGRegisterCandidateGenerator["myGen", <|"Fn" -> (fn), "Type" -> "RelatedTo", "Basis" -> "Implicit", "Default" -> False, "Tiers" -> {"l"}|>]

### SourceVaultTheKGCandidateDecide[x, decision, opts]
候補に対するオーナーの決定を記録する。x は "Suggested" の 1 行、または <|"Id", "Front"|>（行と先頭のシード。隠すとき）。ペアは再度ゲートを通る。承認が必要な書き込み。
decision: "Accept" | "Reject" | "Defer" (180 日表示しない) | "Hide" | "Clear"
→ SourceVaultTheKGDecide の応答に "Undo" を加えたもの。"Undo" は "Clear" で再度渡せる。
Options: "Reason" -> None ("Unrelated" | "SimilarOnly" | "WrongType" | "Duplicate"), "Type" -> Automatic

## 設定変数

### $SourceVaultTheKGTypeWeights
型: Association, 初期値: <|"Prerequisite" -> 0.6, "LeadsTo" -> 0.6, "Derives" -> 0.8, "Motivates" -> 0.7, "Contains" -> 1.0, "Cites" -> 0.7, "Precedes" -> 0.4, "RelatedTo" -> 0.4, "Supports" -> 0.9, "Explains" -> 0.9, "Contrasts" -> 0.6, "Graph" -> 0.3, "Thread" -> 0.9, "Project" -> 0.9, "Section" -> 0.8, "Subgraph" -> 0.7, "Series" -> 0.7, "Business" -> 0.5, "Topic" -> 0.6, "SameConcept" -> 1.0, "DiscussedIn" -> 0.9, "Collection" -> 1.0|>
歩行における超辺の型ごとの重み。載っていない型は 1。WalkMatrix の "TypeWeights" で呼び出しごとに上書きできる。

### $SourceVaultTheKGRoleWeights
型: Association, 初期値: <|type -> <|"Up" -> <|role -> w|>, "Down" -> <|role -> w|>|>|>（Prerequisite/LeadsTo は to 0.7 / from 0.7、Derives/Motivates は 0.8、Contains は Up from 0.6 / Down to 0.6、Cites は Up cited 0.8 / Down citing 0.8、Graph は Down root 2.0、Thread は Down first 2.0）
型ごとのメンバーの役割に依存する重み。Up はメンバーから超辺へ、Down は超辺からメンバーへ。載っていないものは 1。

### $SourceVaultTheKGLexicalInlineMax
型: Integer, 初期値: 5000
語彙インデックスのファイルがないとき、その場で作る行数の上限。

### $SourceVaultTheKGKindClass
型: Association, 初期値: <|"Deck" -> "Slide", "Notebook@slideproject" -> "Slide", "KGNode" -> "Slide", "KGBackground" -> "Slide", "Source" -> "Paper", "EagleItem" -> "Paper", "PaperNotebook" -> "Paper", "Notebook" -> "Notebook", "ComputeNotebook" -> "Notebook", "Mail" -> "Mail", "OOPSMail" -> "Discussion"|>
行の種別（Kind）からクラス（"Slide" | "Paper" | "Notebook" | "Mail" | "Discussion" | "Set"）への対応。"Kind@Home" を "Kind" より先に引く。載っていない超辺の型は通常のクラス（ストア側の既定）になる。

### $SourceVaultTheKGClassPrior
型: Association, 初期値: <|front -> <|class -> number|>|>（front は "Paper" | "Mail" | "Slide" | "Notebook" | "Discussion"。例 "Paper" -> <|"Slide" -> 1.5, "Paper" -> 1.0, "Notebook" -> 1.0, "Mail" -> 0.7, "Discussion" -> 0.8|>）
先頭のシードのクラスごとに、関連行の中で各クラスが得る枠の倍率。載っていないものは 1。

### $SourceVaultTheKGGenericLabels
型: List[String], 初期値: 背景・手法・結果・background・method・results・conclusion・introduction・summary などの汎用ラベル（日本語・英語）
それだけでは意味を持たないラベル。候補を作らない。

### $SourceVaultTheKGNonExclusive
型: List, 初期値: {}
{class, class, type} のリスト。決定的な結び付きがあっても、この組については別の候補になり得る。既定は空（なし）。

## プライバシー契約
- 読み取り系（Result 契約）: SourceVaultTheKGLexicalRank, Seeds, Related, Search, Sets, Where, Candidates, ChatContext。Where のみ Confidential レベル 1.0、他は通常の PrivacyLevel を返す。
- 承認が必要な書き込み: SourceVaultTheKGLexicalBuild, SourceVaultTheKGCandidateDecide, SourceVaultTheKGRegisterCandidateGenerator。
- データを読まない関数: WalkMatrix, PPR, Lift, Descend（呼び出し側が渡した値の計算のみ）。
- 設定として登録: 上記の `$SourceVaultTheKG*` 変数すべて。
- ロード時に SourceVault`TheKGPrivate`iTKGRegisterPublic が使えれば自動登録する。内部の $iTKEGenerators と $iTKEOwnGenerators は NBAccess の承認対象シンボルにも登録され、モデルが提案したコードが生成器表を直接書き換えることを防ぐ。

## 使用上の注意
- Tier "c" で Candidates は {}、Related の "Suggested" は {}。
- SourceVaultTheKGSeeds の結果をそのまま Related に渡せるが、語（"Text"）による探索には項目に "Text" を付けて渡す。
- 射影を呼び出し側が持っているときは "Projection" に渡して再取得を避ける。
- ChatContext には Role "Front" のシードを渡す。"Text" は無視される。