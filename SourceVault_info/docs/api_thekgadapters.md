# SourceVault_thekgadapters API リファレンス

## 概要
SourceVault の各ストアを公開関数経由で読み、行（ノードとハイパーエッジ）を SourceVault_thekg.wl（コア）に渡す組み込みアダプタ群。SourceVault_thekg.wl の後にロードする。コンテキストは `SourceVault``。
アダプタ一覧（名前: 対象 / Cost）
- kg: スライド知識グラフ / Fast
- slideproject: スライドノートブックの索引 / Fast
- registries: 翻訳ノートブック・計算ノートブック・デッキ / Fast
- sources: 論文などのソース / Fast（他の行が名指す Eagle 項目は Slow）
- onwork: `$onWork` 以下のノートブック / Fast
- mail: メールのメタデータ索引 / Fast（スレッド・シリーズ・ビジネスは Slow）
- oops: メーリングリストのアーカイブ（所有者がロード済みの場合）/ NeedsLoaded、tier l のみ

規則
- 弱結合: 他ファイルの関数は定義されている場合のみ呼ぶ。失敗は "Status" と "Reason" になる。
- パス・フォルダ・メールボックス名・件名を Id・"Ref"・alias に入れない。
- Stamp はストアを読めないとき {"Unavailable", reason} を返し、Read は "Unavailable" と reason を返す（Stamp が Missing[...] を返すと呼び出し側のオプション判定前に読込が終わるため使わない）。
- アダプタの全関数はコア内（`SourceVault`TheKGPrivate`$iTKGInCore` が True）でのみ動作し、それ以外では何も読まず "Refused"（`Missing["Refused"]`）を返す。例外として、ビュー用の `iTKAOOPSState`（メモリ上の状態）と `iTKAKGNodeNow`（グラフの 1 ノード）はコア外でも答える。
- アダプタのオプション（ctx["Options"]）に何か入力があると、実ストアは一切読まない。未指定は空扱い。
  - kg: "Graphs", "Background" / slideproject: "Rows" / registries: "Paper", "Compute", "Decks" / sources: "Rows", "EagleRows", "Online" / onwork: "Tasks", "TasksLow", "FileLevels"（<|path -> ファイルのレベル|>。未指定なら行のレベルのまま）/ mail: "IndexRows", "WorkItems", "SeriesRows", "SeriesDecisions" / oops: "OOPSState"
  - 全アダプタ共通: "SourceRows"（スナップショット URI → ソースの対応）, "Roots"（<|"$onWork" -> dir|>）

## 公開変数
### $SourceVaultTheKGNotebookLinks
型: Boolean, 初期値: True
メールから、それを元に作られたノートブックへのリンクを、プライバシーレベル 0.7 以上で KG に表示する。False ならこのリンクは作らない。
### $SourceVaultTheKGGraphDefaultPL
型: Automatic | Number, 初期値: Automatic
PrivacyLevel を宣言しない知識グラフファイルに KG が与えるレベル。Automatic は知識グラフ層の値（0）。数値ならそのレベル。

## 公開関数
（公開関数はなく、コアへの登録のみ）パッケージは公開関数を定義しない。ロード時に `iTKARegister[]` が `SourceVault`TheKGPrivate`iTKGPutAdapter` で下記アダプタを登録し、`iTKGRegisterPublic` に `<|"Module" -> "SourceVault_thekgadapters.wl", "Settings" -> {"$SourceVaultTheKGNotebookLinks", "$SourceVaultTheKGGraphDefaultPL"}|>` を申告する。コア未ロード時は `Missing["ModuleNotLoaded"]`。

## アダプタ仕様（`$iTKAAdapters`）
各アダプタは Association: Kinds, Home, Prefixes, GroupTypes, Cost, Phase(=1), Stamp, Read, Normalize, Resolve, (Locate)。登録時に Stamp は `iTKAStampOf` で包まれ、"Done" -> `iTKADone` が加わる。
- kg: Kinds {"KGNode","KGBackground"}, Home "knowledgegraph", Prefixes {"kgn","kgb"}, GroupTypes {"graph","subgraph","section"}, Cost "Fast"。Normalize は常に `Missing["Unrecognized"]`（`iTKANone`）。Resolve は `Open -> "Set"`。
- slideproject: Kinds {"Notebook"}, Home "slideproject", Prefixes {"nb"}, GroupTypes {"project"}, Cost "Fast"。Locate あり。
- registries: Kinds {"PaperNotebook","ComputeNotebook","Deck"}, Home "registries", Prefixes {"pnb","cnb","deck"}, GroupTypes {}, Cost "Fast"。Locate あり。
- sources: Kinds {"Source","EagleItem"}, Home "sources", Prefixes {"src","eagle"}, GroupTypes {}, Cost "Fast"。
- onwork: Kinds {"Notebook"}, Home "onwork", Prefixes {"nb"}, GroupTypes {}, Cost "Fast"。Locate あり。
- mail: Kinds {"Mail"}, Home "mail", Prefixes {"svmail"}, GroupTypes {"thread","series","business"}, Cost "Fast"。
- oops: Kinds {"OOPSMail"}, Home "oops", Prefixes {"oopsmail"}, GroupTypes {"topic","thread"}, Cost "NeedsLoaded"。

## 共通規約
- Read の戻り値: <|"Status" -> "OK"|"Partial"|"Unavailable", "Reason" -> str, "Nodes" -> {...}, "Edges" -> {...}, "Warnings" -> {<|"Warning" -> name, "Count" -> n|>, ...}|>
- `TierCeiling`（既定 0.95）以上のノード・エッジはコアに渡さず、Warnings に "AboveCeiling" として件数を記す。ストア呼出中のメッセージ数は "MessageInStore"。
- Stamp: `{$iTKAVersion(=5), ...}` の形（変更検知用）。読めない場合 `{"Unavailable", reason}`。Stamp が保持した値（`iTKAHold`）は直後の Read（`iTKATake`）が再利用（120 秒以内）し、Read で破棄。ビルド終了時 "Done" が残りを破棄。
- ctx キー: "Options"（入力注入）, "TierCeiling", "Slow"（True で mail の Thread/Series/Business を読む）。"Slow" でなければ mail は Status "Partial", Reason "SlowSkipped"。
- Reason 値: "ModuleNotLoaded", "NoData", "NoIndex", "Error", "NotLoaded", "Refused", "Offline", "SlowSkipped"。
- ノードは Id, Kind, Label（パス風タイトルはファイル名に短縮）, Text, Surface, Tags, Date, PrivacyLevel, Ref, Aliases, Home など。
- ハイパーエッジは Type, Layer("D" 既定/"S"), Basis("Deterministic"/"Similarity"), Members, PrivacyLevel, Provenance(Source を含む), Id, Label, T0/T1 など。メンバーが Id を持たない、または 2 メンバーが同一のとき作られない。
- Resolve の戻り: <|"PrivacyLevel" -> pl, "Open" -> <|"Action" -> action, "Args" -> args|>|>。見つからない場合 "Open" -> Missing["NotFound"]（PL 0）。Action は "Set", "Notebook", "Eagle", "Source", "Mail", "URL", "OOPSMail", "OOPSThread" など。
- Locate はコアの直接呼出（`iTKGDirectQ[]`、`iTKALocateQ[]`）でのみ有効。<|"Path" -> p|> か Missing["NotFound"]。

## アダプタ別
### kg
知識グラフ（`SourceVaultKGList` / `SourceVaultKGLoad` / `SourceVaultKGRoot` / `SourceVaultKGBackgroundList`）を読む。ノード Kind "KGNode", 背景は "KGBackground"。
- Stamp: graphs/ と background/ の json のファイル状態（8MB 以下は SHA256 含む）と `$SourceVaultTheKGGraphDefaultPL`。
- GraphId に "#" を含むものは除外（Warnings "GraphIdWithHash"）。
- PrivacyLevel: ファイルが宣言しないグラフは `$SourceVaultTheKGGraphDefaultPL`（数値ならそれ、Automatic なら 0）。Subgraph は親のレベル以上（親が無い・環は 1）。ノードは max(グラフ, 自身)。クラスタ・Toc 節ノードは配下ノードのレベル以上。Gist は、グラフと親の自前レベルが高いノードが無い場合のみ表示（Origin コピーは Gist なし）。Origin（`SourceVaultKGImportNodes` のコピー）は元のレベルを引き継ぐ。背景ノードは max(自身, 使用ノード, 所属グラフ)。
- Edges: "Graph"（root/member 役）, "Subgraph"（Selection で親から選んだノード。Id は alias に "Graph" Id）, "Section"（Parts）, 各 EdgeKind のリンク, "SameConcept"（Origin, source "KGOrigin"）, "Supports"（Links の "graph#node"）, "Derives"（Compute: source "KGCompute", Sources: source "KGSources"）, "SameConcept"（BackgroundRef, Layer "S", Basis "Similarity", Status "Proposed", Weight 0.3）。
- Warnings: "GraphIdWithHash", "BackgroundOfUnknownGraph"。
- Resolve: `Open -> "Set"`, Args <|"Id" -> id|>, PL 0。
- `iTKAKGNodeNow[<|"GraphId","NodeId"|>]`: ビュー用。コア外でも 1 ノードを読み <|"PrivacyLevel","Graph","Label","Parts"（{キー, 文字列}。キーは $iTKAKGNodeKeys = Lead, Points, Details, Summary, Gist, Talk, Cite, Text。各 $iTKAKGPartMax = 4000 字まで）,"Slides"|> を返す。失敗は {"Failed","BadArguments"} / {"Unavailable","ModuleNotLoaded"} / {"NotFound","FileNotFound"}。
### slideproject
`SourceVaultSlideNotebooks["", "IncludeSlides" -> True, "Rescan" -> False]`（索引は作らない）を読む。
- 各行のファイルヘッダを `NBAccess`NBFileHeaderPeek`（AccessLevel 1.0, WithoutHeader）で読み、レベルを max で引き上げる。読めない行は除外（"StaleIndexRow"）。
- ノード: Kind "Notebook", Id は `NotebookByPathHash`, Ref <|"PathHash", "NotebookId"?, "ProjectId"? ("slp-" 始まりのみ)|>, Aliases {"nbpath:<hash>", "nbid:<id>"}。
- Edges: "Project"（ProjectId が同じ 2 件以上, By "Folder"|"ProjectId"）, 引用（Sources）。
- Normalize: `iTKASlideNormalize`（"slp-" / "dir:" 始まり → Project Id）。Resolve: `iTKANotebookResolve`。Locate: `iTKANotebookLocate`。
### registries
`SourceVaultPaperNotebooks`, `SourceVaultComputeNotebooks`, `SourceVaultSlideDeckRegistry` を読む。全部が非リストなら Unavailable、一部なら Status "Partial"。
- PaperNotebook: Id は `PaperNotebook`(SourceId, 言語。未設定は "und")。Home "papernb"。SourceId がパス風のときは Id を作らず "PaperSourceIsPath" を警告。
- ComputeNotebook: Home "computenb", Aliases {URI}。
- Deck: Home "slidedeck", Surface = Aliases, Aliases {SlideURL}。
- Edges: "Derives"（ソース→PaperNotebook, source "PaperNotebook"）, "Cites"（ComputeNotebook→Sources, source "ComputeSources"）, "Derives"（DeckFile のノートブック→Deck, source "DeckFile"）。
- Normalize: SourceId を持つ Association → PaperNotebook の Id。それ以外 `Missing["Unrecognized"]`。
- Resolve: `iTKARegistryResolve`。SlideURL が http(s) なら Action "URL" Args <|"URL"|>、.nb ファイルがあれば Action "Notebook" Args <|"Path"|>（PL は行の値）、他は Open -> Missing["NotFound"]。Locate: `iTKARegistryLocate`（登録行のファイルパス）。
### sources
論文などのソース行（`iTKASourceRows`）と、他の行（グラフ・スライド・計算ノートブック・論文ノートブック）が名指す Eagle 項目（"eagle:<id>" / "sv://object/eagle-<id>"）を読む。
- 行のキー: Id, URI, URL, Title, Summary, Date, PrivacyLevel, Tags。
- Eagle 項目は `SourceVaultEagleItem` と `SourceVaultEagleSummaryRow` が定義されているとき読む。未ロードなら Status "Partial", Reason "ModuleNotLoaded"、オフライン（`SourceVaultEagleLibraryOnlineQ`）なら "Offline"。Slow ビルドでのみ読み直す。以前の読込結果の行は、要約ファイルの現在のレベルが高ければそれに引き上げる（`iTKAEagleKeep`）。
- Stamp: ソース行のキー抜粋、Eagle Id 群、Eagle 状態（ライブラリの mtime、要約ファイルの状態、`$SourceVaultEagleLibrary`, `$SourceVaultEaglePrivacyLevel`, `$SourceVaultEagleCloudPublishablePL`, `$SourceVaultEagleCloudPublishableTag`）。
- Resolve: Ref に "EagleId" → Action "Eagle" Args <|"Id"|>、URI が "sv://" 始まり → Action "Source" Args <|"URI"|>、他は Open -> Missing["NotFound"]。いずれも PL 0。
### onwork
`NBAccess`NBOnWorkTasks`（IncludeDone True, MaxFiles 20000）で `$onWork` 以下のノートブックを読む。AccessLevel 1.0（全体）と 0.7（`iTKAOnWorkLow`、射影）の 2 回読む。KG で唯一 0.95 以上を読む場所。
- ノートブックのレベルは行（宣言）とファイル（`iTKAFileLevel`: 状態セルの印も含む）の高い方。ファイルは行が 0.95 未満のときのみ読む。読めない・状態セルが無いものは 0.95 以上扱い（"HeldToLowReading" に数える）。入力注入時はファイルを読まず、"FileLevels" があればそれを使い、無ければ 0。
- 0.95 未満のノートブック: 自身のレベルでタイトル・キーワード。0.95 以上: レベル 0.7 の射影（`$iTKAProjectedPL = 0.7`）のみ、レベル 0.7、Ref に "Projected" -> True。パス等は捨てる。
- ノード: Kind "Notebook", Ref <|"PathHash", "FileDigest", "Projected"?|>, Aliases {"nbpath:<hash>", "nbdigest:<digest>"}。
- Edges: "Derives"（メール→ノートブック、`$SourceVaultTheKGNotebookLinks` が False でなければ。PL は max(ノートブック, 0.7)。source "NotebookMailLink"）, "Prerequisite"（DependsOn の TaskId。同じ TaskId を 2 冊が持つ場合は作らない。source "DependsOn"）。
- Warnings: "OutsideRoot", "NoLowReading", "HeldToLowReading"。
- Stamp: `{$iTKAVersion, リンク設定, 行の {FileDigest, ModificationDate} の整列}`。NBOnWorkTasks 未定義は "ModuleNotLoaded"。
- Resolve (`iTKANotebookResolve`): id が "sv://object/nb-" 以外は Set。Projected は Action "Notebook" Args <|"PathHash"|> PL 0.7。それ以外はファイルを探して Action "Notebook" Args <|"Path"|> PL 0。見つからなければ `Open -> Missing["NotFound"]`。
### mail
`SourceVaultMailSearchIndex` のメタデータ索引を読む。
- ノード: Kind "Mail", Id は `Mail`(RecordId), Label = Subject, Text = Summary, Tags {Category}, Date, PrivacyLevel（無ければ 1.）, Ref <|"RecordId"|>。
- Stamp: メール索引ファイル（*.svmailidx）とシリーズ層レジャー（events-*.jsonl）のファイル状態。索引なしなら {"Unavailable","NoIndex"}、`SourceVaultMailSearchIndex` 未定義なら "ModuleNotLoaded"。
- Slow（ctx "Slow" -> True）のとき Thread / Series / Business / RelatedTo を `SourceVaultMailWorkItems`, `SourceVaultSeriesDiscover`, `SourceVaultSeriesDecisions` から作る。window は `$SourceVaultSeriesWindow`。タイトル埋め込みは行わない（`$SourceVaultSeriesEmbedAutoMax = 0`）。
  - Thread: 1 つの work item（長い中断のないスレッド）。1 通のみは Series / Business に属す場合だけ。Id は `MailThread`(WorkId)、Aliases {"threadof:<first record id>"}。
  - Series: "SeriesMemberId" が同じパターンのスレッドと、所有者がまとめたパターン。ラベルは件名、または局所モデルのラベル（件数一致・レベル条件を満たす場合）。
  - Business: 所有者が確認した業務。Provenance <|"NamedBy" -> "Owner"|>。
  - RelatedTo: 類似で結合したパターン間（Layer "S", Basis "Similarity", Status "Proposed", Weight 0.3）。
  - Warnings: "BadWorkItem", "JoinedPatternWithoutSet"。
  - 以前の Slow 読込の結果は `iTKGCache["mail"]` から再利用（`iTKAMailKept`）。SourceVaultMailWorkItems 未定義は Partial/"ModuleNotLoaded"、work items 読込失敗は Partial/"Error"（古い集合を維持）。
- Resolve: RecordId 無しは Action "Set"。`SourceVaultMailIndexGet` から MBox（または ShardKey 先頭）を求め Action "Mail" Args <|"RecordId", "MBox"|> を返す。PL は行の値。
### oops
OOPS メーリングリストのアーカイブ。`iTKAOOPSState[]`（`$svOOPSState` の Loaded -> True が必要。オプション "OOPSState" でも可）と `SourceVault`Private`iSVOOPSEnsureTopicMailIndex` を使う。ロードされていなければ Unavailable, Reason "NotLoaded"。
- Stamp: `SourceVaultOOPSStatus`（MailCount, SessionCount, TopicCount, Files）と Mails/Sessions/QuoteEdges の件数。
- ノード: Kind "OOPSMail", Id は `OOPSMail`(Counter), Ref <|"Counter"|>, Date は `iTKAMailDate` で ISO 化。PL は max(`$iTKAOOPSLevel` = 0.85, メールの値)。
- Edges: "Thread"（Sessions。2 通以上、Id は `OOPSThread`、Provenance Method "SameSubjectOrQuotation"）, "Cites"（QuoteEdges, source "OOPSQuoteEdges"）, "Topic"（辞書が名指す `[ns id]` 印、source "OOPSTopicMark..."）。
- Mail の "sv://mail/<n>" 参照は `iTKACounter` で数値化。
- Resolve (`iTKAOOPSResolve`): Topic・"sv://relation/" は Action "Set"。未ロードは Open -> Missing["NotLoaded"]。OOPSMail は Action "OOPSMail" Args <|"Counter"|>、セッションは Action "OOPSThread" Args <|"Id" -> MailSessionId|>（最終メールで名が変わるため都度検索）。PL は `$iTKAOOPSLevel`。

## 実装上の注意
- 秘匿レベルが高い読み（onwork の AccessLevel 1.0、slideproject のヘッダ読み）は `iTKAInCoreQ[]` を各関数が自分で検査する（ラッパで外せないため）。`:PolicyWaiver` コメントが該当箇所にある。
- 参照解決 `iTKARef`: `iTKGReadRef` の結果、"nbid:" alias、"sv://snapshot/" 参照（"SourceRows" 由来の対応表）、".nb" で終わるパス（`iTKAPathId`）の順。解決不能は `Missing["Unrecognized"]`。
- パスのハッシュ表 `$iTKATables` は 30 秒カーネル内にのみ保持し、ディスクには書かない。ハッシュが 2 秒より古い表に無ければ新しく探す。検索元は索引（"Slides"）、次に `$onWork` / `$offWork` 以下のファイル名（"Files"）。ファイルは開かない。
- `iTKADone[]` はコア内でのみ有効。保持行（`$iTKAHeld`, `$iTKAShared`, `$iTKASourceIds`, `$iTKATables`）を破棄して Null を返す。
- `$iTKAVersion`（現在 5）は全 Stamp に含まれる。アダプタ行の内容が変わったら上げる。