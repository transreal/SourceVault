# 作業ノートブックの文脈・todo・パレット・View の決まり・LLM チャットの部品 — 現状の実装の調査メモ

- 調査日: 2026-12-26。読み取りだけ。Wolfram のカーネルは起動していない (コードを読んだだけで、動かして確かめてはいない)。
- 対象: `C:/Users/imai_/Dropbox/Mathematica-oneDrive/MyPackages` 直下の .wl (GithubRepositories/・bak/・*_info/history/ は読んでいない)。
- 所有者の実データ (udb、%LOCALAPPDATA%/SourceVault、メール・成績) の中身は読んでいない。`$onWork` はファイルの個数だけ数えた。
- 行番号は 2026-12-26 時点の直下のファイルのもの。`SourceVault_seriesview.wl`・`SourceVault_taskdates.wl`・`SourceVault_slideproject.wl` は draft から生成されるので、直すときは draft の側 (各ファイルの冒頭のコメント)。

---

## 1 概要

作業ノートブックのまわりには、the KG の「ノートのノード」「現在地」「補助 View」の材料がすでにかなりある。ただし「所有者がどのノートを開いた・編集した・評価した」という操作の記録は無い。

| 問い | 答え (詳しくは下の節) |
|---|---|
| フォーカス中のノートの判定 | `InputNotebook[]` が中心 (パレット自身と浮動窓を除く)。`SelectedNotebook[]` を読む箇所は SourceVault / claudecode / NBAccess / SlideWorkflow には無い (2.1 節) |
| ノートの種類の判定 | 先頭の状態セル (スタイル `NotebookStatus`) の `Keywords` と、フォルダ (`$onWork` / `$offWork`) と、登録簿 (papernb / computenb / slideproject)。スタイルシートは種類の判定には使われていない (2.2・2.6 節) |
| KG のノードへの手がかり | `NotebookRef` (`nb-src-<16 hex>`、パス由来)、`NotebookUUID` (TaggingRules、移動に強い)、`FileDigest`、状態セルの `MailRecordId`・`TaskId`・`NotebookId`・`SlideProject`・`Sources`、todo の `svtodo-…`、`sv://record/<id>`・`sv://computenb/<Id>` (2 節) |
| 操作の記録 | ノートを開いた・編集した・評価したの記録は無い。あるのは、関連リンクのクリック (`ObjectInteraction` の SearchClick、1 か所だけ)、tick とジョブの記録 (freeze log)、パレットのボタンの実行記録、Claude Code のセッションの要約 (llmlog)、LLM の turn (TurnWiki)、ファイルの更新日時 (2.8 節) |
| View の決まり | 計算は Dynamic の外・store に置いて描くだけ・`Method -> "Queued"`・行数の上限・正準の出口 (機密の枠)。実例は 6.2 節 |
| ノートの横の補助窓 | `AttachedCell` を使った実装は無い (直下の .wl で 0 件)。あるのは、浮動パレット・別窓 (`CreateDocument`)・他の窓の隣への位置合わせ・`DockedCells` のバッジ・ノート末尾に関連を書き込む方式 (6.3 節) |
| LLM チャットの部品 | ChatCell (`ClaudeInput` スタイルのセル → `ClaudeEval`)、`ClaudeQueryAsync` / `ClaudeQueryAsyncSilent` / `$NBLLMQueryFunc` (コールバック)、`ClaudeQueryBg` (同期・FE に触らない)、`ClaudeAttach` (`sv://`)。View の中に入力欄と答えを持つチャットの部品は、この領域では見つけていない (6.4 節) |
| FE に触る tick の決まり | 共有 tick は 1 本 (3 秒)。`ClaudeRegisterPollingTick` に `DueFn` と `UsesFE` を付ける。FE を呼ぶ前に `Stack[]` に `MathLink``CallFrontEnd` があれば飛ばす (6.5 節) |

規模 (2026-12-26 に個数だけ数えた): `$onWork` (= `<Dropbox>/On Work`、localInit.wl:20-23) の .nb は全階層で 737 個、直下のフォルダ 187 個、直下の .nb 51 個。

---

## 2 データモデル

### 2.1 「どのノートか」をコードが決める方法

| 意味 | 使う式 | 実例 (file:line) |
|---|---|---|
| 所有者がいま使っているノート | `InputNotebook[]`。パレット自身なら断る | SourceVault_seriesview.wl:1045-1052 (`iSVSPRefreshNotebook`) |
| 同上 (浮動窓を除く念入り版) | `InputNotebook[]` が `WindowClickSelect =!= False` ならそれ。違えば `Notebooks[]` から、`WindowClickSelect =!= False` で「`Saveable === False` かつ `WindowFloating`」でない最初の窓 | claudecode.wl:36804-36814 (`iUserNotebook`) |
| スライドの対象のノート | `$SlideTargetNotebook` がまだ `Notebooks[]` にあればそれ、無ければ `InputNotebook[]` | SlideWorkflow.wl:3236-3238 (`iSWResolveTargetNb`) |
| 評価中のノート・セル | `EvaluationNotebook[]`・`EvaluationCell[]` | claudecode.wl:24947-24949、:24972 (`iCaptureEvalCell`)、:39112-39118 |
| ボタンが置かれた窓 | `ButtonNotebook[]` | SourceVault_todo.wl:1392-1402、SourceVault_mailagenda.wl:582-588 |
| あるファイルが開いているか | `Notebooks[]` を回して `NotebookFileName` を正規化して比べる | SourceVault_todo.wl:1300-1303、SourceVault_seriesview.wl:1299-1301 |
| 特定の窓を探す | `Notebooks[]` から `AbsoluteCurrentValue[#, WindowTitle]` で選ぶ | SourceVault_seriesview.wl:1264-1279 (「Claude Code」パレット) |

- `SelectedNotebook[]` を読む箇所は、直下の .wl では NotebookExtensions.wl (9 行) と ClaudeOrchestrator.wl (2 行、「使うな」と書いたプロンプトの文) だけ (`(^|[^t])SelectedNotebook\[\]` の grep)。ほかは `SetSelectedNotebook` (前面に出す)。
- NBAccess.wl の中は `Notebooks[]` 20・`EvaluationNotebook[]` 13・`InputNotebook[]` 1 (個別の用途は未読)。
- 「いま開いているノートの集合」を返す公開関数は無い。使うたびに `Notebooks[]` を回している。

### 2.2 状態セル (ノートのヘッダー)

作業ノートの先頭に、スタイル `NotebookStatus` のセルで連想を 1 つ書く。正本はノート自身。

```wolfram
<|"Keywords" -> {"mail"}, "Deadline" -> DateObject[{y,m,d}], "Eventdate" -> DateObject[{y,m,d}],
  "NextReview" -> Quantity[1, "Weeks"], "Status" -> "Todo", "Title" -> "…", "MailRecordId" -> "…"|>
```

- 読んでよいキー (ホワイトリスト): `Title Status Deadline NextReview EventDate Eventdate Keywords Effort Movable DependsOn TaskId MailRecordId` (NBAccess.wl:14890-14891。所有者の綴りは `Eventdate` :14889)。
- 値として受ける形: 文字列・整数・実数・True/False・`DateObject[{整数…}, (粒度)]`・`Quantity[数, 単位]`・文字列のリスト (NBAccess.wl:14894-14906)。式は評価しない (`HoldComplete` + リテラルの組み立て直し、:14921-14935)。
- 状態セルの探し方の順: (0) `NotebookStatus` スタイル (1) InitializationCell (2) 最初の BoxData の Input セル (NBAccess.wl:15072-15076)。
- 3 つの日付の意味: `Deadline` 実際の締切 / `Eventdate` 行事の日 / `NextReview` 次に見る日 (SourceVault_taskdates.wl:3-27)。`NextReview` が `Quantity` のときはファイルの更新日時 + その長さ (NBAccess.wl:15105-15122)。
- ヘッダーに書く順: `{"Keywords","Deadline","Eventdate","NextReview","Status","Title"}` + その他 (SourceVault_taskdates.wl:192-200、`SourceVaultTaskHeaderString`)。
- `Title` は所有者が書くもの。自動で付ける題名はファイル名だけ (SourceVault_mailagenda.wl:544-545)。
- `Status` から読む状態: Done / Pass / Keep / Open (NBAccess.wl:15091-15096)。
- スライドのノートはさらに `NotebookId` (`sln-…`)・`SlideProject` (`slp-…`)・`Sources` (SourceId か `sv://object/eagle-…`)・`Variant Audience Slides Minutes Language` を持つ (SourceVault_slideproject.wl:17-21)。これらは上のホワイトリストには無く、`NBFileHeaderPeek` の側で読む (ホワイトリストが別かどうかは未確認)。
- `SourceVaultNewNotebook` の `"SessionID"` は、取り込みのセッションへの逆リンクを状態セルに入れる (SourceVault.wl:900-914)。

### 2.3 `NBOnWorkTasks` のレコード (ノート 1 冊 = 1 行)

NBAccess.wl:15173-15197 (`iNBOnwRecord`)。キー:

`TaskId, Title, Keywords, Effort, Movable, DependsOn, Due, DueKind, DeadlineDue, ReviewDue, EventDue, ReviewKind, State, ModificationDate, FileDigest, MailRecordId, Path, ParseFailed`

- `FileDigest` = パスの SHA256 を 36 進にした 16 文字 (NBAccess.wl:15124-15126)。パスを出せないアクセスレベルで、ノートを指す ID になる。
- `MailRecordId` は「ノート ↔ メールの決定的なリンク」(:15191-15193 のコメント)。
- 解析のキャッシュ: `%LOCALAPPDATA%/NBAccess/onwork_parse_cache.wxf`、1 件 `<|"D" -> ファイルの日時, "H" -> held, "PL" -> 宣言の PL, "V" -> 2|>` (NBAccess.wl:14953-14958、:15085)。一致の判定はファイルの最終更新時刻の完全一致。
- 走査のログ: `onwork_scan_log.txt` (256 KB で回す、:14992-15006)。中身は件数と秒数 (`Files/Hits/Misses/Seconds/CacheLoad/FrontEnd/ProcessID`)。

### 2.4 ノートの索引 (NotebookSource と NotebookSnapshot)

`<PrivateVault>/notebooks/sources/<NotebookRef>.json` と `…/snapshots/<SnapshotId>.json` (SourceVault.wl:8442-8461)。

- `NotebookRef` = `"nb-src-"` + シンボリックパス (PC によらない `$onWork/…` の形) の SHA256 の先頭 16 桁 (SourceVault.wl:8775-8781)。**パスから作るので、ノートを移動・改名すると変わる。**
- NotebookSource (SourceVault.wl:10245-10262): `Type "NotebookSource", NotebookRef, OriginalPath, SymbolicPath, Title (= ファイル名), FileMTime, CurrentSnapshotId, SourceUUID, RegisteredAt, LastIndexedAt`。
- NotebookSnapshot (SourceVault.wl:10285-10325): `Type "NotebookSnapshot", SnapshotId, NotebookRef, RawContentHash, SemanticHash, CellCount, LifecycleStatus, SourceMTime, SourceSize, PrivacyLevel, PrivacyLevelSource, AcquisitionContext, HeaderCompressed, TodosCompressed, Slimmed, Assets, AssetCount, AssetBytes, CreatedAt`。
- 移動に強い ID: `TaggingRules > "SourceVault" > "NotebookUUID"` (SourceVault.wl:14095-14122)。`SourceVaultRelinkSources` は UUID → 内容ハッシュ → ファイル名の順で移動先を探す (SourceVault.wl:1150-1151)。UUID を全ノートに付けてあるかは未確認。
- スライドのノートは別に `NotebookId` をヘッダーに持ち、移動・改名を追う (SourceVault_slideproject.wl:18、:42-43)。

### 2.5 todo

SourceVault_todo.wl の冒頭 :3-27。

- ノート由来の todo: ID `svtodo-nb-<refHex>-<文のハッシュ 12 桁>[-n]` (:714)。行のキー `TodoId, Origin "notebook", Source, Text, CellStatus, StatusSource, StrikeThrough, CellStyle, LastChanged, NotebookPath, NotebookRef, NotebookTitle, NotebookStatus, PrivacyLevel, AddedAt` (:668-734)。snapshot の `TodosCompressed` から読み、.nb を読み直さない。
- 単独の todo: ID `svtodo-<ハッシュ 12 桁>` (:1038)、`<PrivateVault>/todo/items/<id>.json`。`MailRecordId`、`LinkKind`/`LinkId`、`EventDate` を持てる (:866-912)。PrivacyLevel の既定は 1.0。
- 上書き (ノートに書かない変更): `<PrivateVault>/todo/overlays/<id>.json` (Done・締切の修正・LLM の要約・Recur)。
- URI: `sv://record/<id>` (:862、:911)。
- 手元のキャッシュ: `LocalState/todo_nb_cache.wxf` (:642-643)。source json の更新時刻の差分で更新、30 秒は読み直さない (:737-761)。

### 2.6 ノートの種類ごとの登録簿

| 種類 | 目印 | 登録簿 | ID / URI | file:line |
|---|---|---|---|---|
| 作業ノート | `$onWork` の下、状態セルあり | 上の 2.3・2.4 | `NotebookRef`・`FileDigest` | NBAccess.wl:15203-15277 |
| メールから作ったノート | `Keywords {"mail"}` と `MailRecordId` | メールの側の台帳に `NotebookPath` | RecordId | SourceVault_mailagenda.wl:546-643 |
| スライドのノート | `Keywords` に `SlideWorkflow` (古いものは `Slides`) | `<LOCALAPPDATA>/SourceVault/slideproject/index.json`・`seen.wxf` | `sln-…`・`slp-…` | SourceVault_slideproject.wl:3-29、:33-34 |
| 翻訳ノート | 登録簿だけ | `<CoreRoot>/papernb/registry.json` (`SourceId, URI, File, Title, PrivacyLevel, CloudPublishable, TargetLanguage, SourceLanguage, Translated, Format, Status`) | SourceId ごと・言語ごと | SourceVault_papernb.wl:3-31、:38 |
| 計算ノート | 登録簿だけ | `<CoreRoot>/computenb` | `cnb-<8 桁>`、`sv://computenb/<Id>`。`Sources` ({`Key`,`Ref`})、`Graph` (ノートの KG) | SourceVault_papernb.wl:48-56 |
| ワークフローの元ノート | 不変の snapshot (クラス `WorkflowSourceNotebook`: `Title, SymbolicPath, RegisteredAtUTC`) | カタログの `SourceNotebookURI` | snapshot の URI | SourceVault_workflowcatalog.wl:188-224、:530 |
| Todo のノート | `todo/notes/*.nb` | todo の側 | `svtodo-…` | SourceVault_todo.wl:1333-1409 |

### 2.7 ノートの TaggingRules (grep で数えたキー)

- `"SourceVault"`: `CloudPublishable` (公開の宣言)、`NotebookUUID`、`NBEnc` (セルの暗号化)、`WorkflowInputBlocks`・`PortName`・`InputBlockId`。ほかに `SourceVaultSpecProjectId`。
- `"claudecode"`: `LLMGraph` (2.9 節)、`confidential`・`privacyLevel`・`plOrigin`・`dependent` (セルの印)、`paidAPIAllowed`、パレットの設定 `paletteProvider paletteModelName paletteModel paletteEffort palettePrivateEffort paletteAllowTraining paletteUpdateApiMd paletteBreakPtr palettePrivateProvider palettePrivateModelName` (claudecode.wl:1381-1428)。
- SlideWorkflow: `SWSyncNodes SWSyncHashes SWSyncTime SWSyncUndo SWOrigText SWOrigContent SWTalkMeta SWTalkView SWTalkLang SWTalkKind SWSlideView SWRendition SWVideoEdition SWTransContent SWSavedDockedCells SWSavedToolbars`。
- セルの側: メール本文の窓は `TaggingRules -> {"claudecode" -> {"privacyLevel" -> pl, "confidential" -> (pl > 0.5)}}` (SourceVault_mailbrowse.wl:647-650)。
- **KG のノード ID をノートやセルの TaggingRules に入れる決まりはまだ無い** (`SWSyncNodes` はスライドと KG のノードの対応らしいが、中身は未読)。

### 2.8 操作の記録 (関心の推定に使えるもの)

| 記録 | 何が入るか | 置き場 | ノートを開いた・編集したが分かるか | file:line |
|---|---|---|---|---|
| ObjectInteraction | `InteractionID ("oint:"+UUID), TargetURI, ObjectClass, ActorKind (Owner/LLM/Workflow/System), ActorID, InteractionKind, Weight, QueryRef, RunID, ContextRef, CreatedAtUTC, AccessLevel (既定 0.85)` | event log (`SourceVaultAppendEvent`) | 型はある (`Open Read Edit Annotate Tag Pin Cite ContextInclude SearchClick Dismiss …`) が、**書いているのは関連リンクを開いたときの `Owner`/`SearchClick` だけ** | SourceVault_mining.wl:235-244、:1243-1272。書き手 SourceVault_crosslink.wl:383-396 |
| freeze log | tick・ジョブ・ツールの開始と終了。`ClaudeEval` の入口では依頼文の先頭 40 文字 | `$ClaudeWorkingDirectory/claude_freeze_log.txt` (2 MB で .old) | 分からない (`ClaudeEval` を呼んだ時刻は分かる) | claudecode.wl:6623-6665、:24965 |
| パレットの実行記録 | ボタン名・秒・件数 | `LocalState/series/palette-runs.jsonl` (500 KB で回す) | 分からない (どの一覧を開いたかは分かる) | SourceVault_seriesview.wl:766-785 |
| 走査のログ | 件数と秒数 | `%LOCALAPPDATA%/NBAccess/onwork_scan_log.txt` | 分からない | NBAccess.wl:14992-15006 |
| llmlog | Claude Code のセッションの要約 (`SessionId, MachineTag, Project, StartedAtUTC, LastAtUTC, ToolCounts, FilesTouched, UserPreviews`) | `<CoreRoot>/rollup/claudecode_sessions/<MachineTag>/YYYY-MM.jsonl` | Claude Code が触ったファイルは分かる。FE での所有者の操作は入らない | SourceVault_llmlog.wl:3-31、:43-48 |
| TurnWiki | LLM の turn の実行の記録 (`raw/`)・パターン集 (`wiki/`)・手順書 (`skills/`) | `<MyPackages>/Claude TurnWiki/` | 分からない (LLM の改善のためのもの) | ClaudeOrchestrator_turnwiki.wl:12-48 |
| メールの台帳のイベント | `Type "MailInheritedByNotebook", RecordId, NotebookPath, At` | メールの側 | メールからノートを作った時刻だけ | SourceVault_mailagenda.wl:636-637 |
| ファイルの更新日時 | `ModificationDate` | ファイルシステム | 最後に保存した時刻だけ | NBAccess.wl:15173-15197 |
| セルの `LastChanged` | todo のセルの変更時刻 | snapshot | セル単位で分かる (索引し直したときだけ) | SourceVault_todo.wl:668-734 |
| ノートごとの LLM の履歴 | 2.9 節 | ノートの TaggingRules | そのノートで LLM を呼んだ時刻が分かる | claudecode.wl:6225-6259、:42501-42514 |

直下の .wl で `ObjectInteraction` を含むのは SourceVault_crosslink.wl (6 行) と SourceVault_mining.wl (10 行) の 2 つだけ。

### 2.9 NotebookLLMGraph (ノートごとの LLM 呼び出しの DAG)

- 入れ物: `<|"NotebookID" -> "nb-<yyyymmdd>", "NotebookPath", "CreatedAt", "LastModified", "SessionTags", "Nodes" -> <|NodeID -> node|>|>` (claudecode.wl:42501-42514)。`NotebookID` は日付だけで、一意ではない。
- 辺: ノードの `"OutEdges" -> {<|"To", "Type" -> "ContextInheritance"|>}` (:42533-42538)。NodeID は `<tag>-<i>`。
- 保存: `Compress` して `TaggingRules > "claudecode" > "LLMGraph"` (:42582-42586)。無ければセッションの履歴 (`NBAccess``NBHistoryEntries`) から作る (:42588-42599)。
- 公開: `NotebookLLMGraph[nb]`・`NotebookLLMGraphPlot` (usage :1855-1869、定義 :42866-)。ノードの中身のキーは未読。

---

## 3 公開 API

### 3.1 ノートを読む・書く (NBAccess.wl)

| 関数 | ひとこと | file:line |
|---|---|---|
| `NBOnWorkTasks[opts]` | `$onWork` の .nb を回して状態セルを読み、アクセスレベルに合わせた行を返す。Options `"Directory" "ModifiedWithinDays" "IncludeDone" PrivacySpec "MaxFiles" (2000) "Files"` | usage :1722-1743、定義 :15203-15277 |
| `NBFileHeaderPeek[path, opts]` | ファイルの先頭 262144 バイトだけから状態セルを読む (Import しない)。戻り `<|"Status","Path","Header","CloudPublishable","PrivacyLevel","FileSize",("StyleCounts"),("TaggedCells")|>` | usage :1693-1709、定義 :15279-15446 |
| `NBOnWorkTaskSafeExtract[held]` | 状態セルの式を評価せずに連想にする | :1711-1720、:14921-14935 |
| `NBFileSetStatusFields` | 閉じたノートの状態セルのキーを書き換える。`"DockedCellsFunction"` も受ける | :1381-1382、:13112-13173 |
| `$NBLLMQueryFunc` / `NBRegisterLLMQueryFunc` | NBAccess から LLM を非同期で呼ぶ継ぎ目 | :130-136、:5445-5447 |
| `NBCellTransformWithLLM` | セルに印を付けて LLM に渡し、答えが来たら印でセルを探して書く | :2555-2620 |

### 3.2 日付・todo・予定

| 関数 | ひとこと | file:line |
|---|---|---|
| `SourceVaultTaskDates[spec]` | 題名・本文から `Deadline Eventdate NextReview Basis` を決める | SourceVault_taskdates.wl:157-189 |
| `SourceVaultTaskDateCandidates[text, ref]` | 文の中の日付の候補 (`Date YMD Role HasTime Weekday Position`) | :124-149 |
| `SourceVaultTaskDatesBackfill` | 既存のノートに日付を書く (DryRun が既定) | :243-261 |
| `SourceVaultTodos[opts]` | todo の一覧 (core)。Options `Status Origin Source HasDeadline DueWithinDays MinPriority SortBy Limit` | SourceVault_todo.wl:945-991 |
| `SourceVaultTodoGet[id]` | 1 件だけ組み立てる | :1001-1024 |
| `SourceVaultNewTodo`・`SourceVaultTodoShowSummary`・`SourceVaultTodoEditPanel` | 単独の todo を作る・Todo ノートの窓・編集の板 | :1030-、:1333-1409 |
| `SourceVaultRoutineAgendaData[from, to, opts]` | カレンダー + `$onWork` の期日 + メール + todo + 提案を日ごとにまとめる (core)。戻り `From To TimeZone Overdue Mail MailPendingCount Days Todos Series MaxPrivacyLevel` | SourceVault_routineplan.wl:774-794 |
| `SourceVaultRoutineAgendaView` | 「今日の予定」の View | :1462-1553 |
| `SourceVaultRoutineProcessGraph` | `DependsOn` の Graph | usage :114-119 |

### 3.3 パレット・関連・ノートを開く

| 関数 | ひとこと | file:line |
|---|---|---|
| `ShowRoutineWorkPalette[]` | 「Routine Work」パレット (計算はしない。ボタンが View を別窓に開く) | SourceVault_seriesview.wl:42-46、:1281-1290 |
| `SourceVaultSeriesRelatedFilesRefresh` | ノートの末尾に「関連ファイル」「上位の業務」のセルを書き直す | :1303-1348 |
| `SourceVaultMailAgendaInherit[rid, opts]` | メールから作業ノートを作る (状態セルに `MailRecordId`) | SourceVault_mailagenda.wl:590-643 |
| `SourceVaultRegisterSourceNotebook`・`SourceVaultSourceNotebookPath`・`SourceVaultOpenSourceNotebook` | ノートを URI にする・URI をこの PC のパスに戻す・開く | SourceVault_workflowcatalog.wl:188-224 |
| `SourceVaultIndexNotebook`・`SourceVaultNotebookUUID`・`SourceVaultEnsureNotebookUUID`・`SourceVaultRelinkSources` | ノートの索引・UUID・移動の追跡 | SourceVault.wl:669-677、:1150-1151、:1203-1210、:10146-、:14110- |
| `SourceVaultSlideNotebooks`・`SourceVaultSlideNotebooksFor[ref]`・`SourceVaultOpenSlideNotebook` | スライドのノートの一覧・論文から引く・開く | SourceVault_slideproject.wl:45-51 |
| `SourceVaultPaperNotebook[ref]`・`SourceVaultComputeNotebook[ref]` | 論文から翻訳ノート・計算ノートのパス | SourceVault_papernb.wl:37、:53 |
| `SourceVaultCrossLinks[anchor]`・`…View`・`SourceVaultCrossLinkOpen`・`SourceVaultCrossLinkRecordInteraction` | 横断の関連リンク・開く・クリックの記録 | SourceVault_crosslink.wl:60-86、:383-396 |
| `SlideGraphViewer[nb｜graphId]`・`SlideGraphVisualize` | スライドの KG を見る窓・図 | SlideWorkflow.wl:313、:17794-、:18011-18026 |

### 3.4 LLM と裏の処理 (claudecode.wl)

| 関数 | ひとこと | file:line |
|---|---|---|
| `ClaudeEval[task, opts]` | ノートのセルから LLM に頼む入口 | usage :1497-1507、定義 :24961- |
| ChatCell (`iInsertChatCell`) | `InputNotebook[]` に `Cell["", "ClaudeInput"]` を入れる。評価すると `ClaudeEval` | :39028-39118 |
| `ClaudeQueryAsync[prompt, callback, nb]` | 止めずに LLM を呼び、答えを callback に渡す | usage :1473-1487、定義 :21684-21739 |
| `ClaudeQueryAsyncSilent[prompt, callback, opts]` | ノートなしの非同期 | usage :2735-2742 |
| `ClaudeQueryBg[prompt, opts]` | 同期・FE に触らない (裏のタスクや別プロセス向け) | usage :1455-1463、定義 :20741-20804 |
| `ClaudeAttach[…]` | ファイル・URL・`sv://…` をノートのセッションに添付 | usage :1532-、定義 :36091-36095 |
| `ClaudeRegisterPollingTick[key, fn, opts]` | 共有 tick に登録。Options `Phase Caller Priority Suppressible RunInline DueFn UsesFE` | usage :2692-2701、定義 :8044-8074 |
| `ClaudeHoldFrontEnd[expr]` | FE との往復を tick から守って評価 | usage :1847-1850、定義 :8305-8306 |
| `ClaudeSubmitMailJob[HoldComplete[expr], opts]` | 重い式を別プロセスに出す。Options `"Notebook" "Label" "OnDone" "FollowUp" "DeadlineSeconds"` | :7678-7693 |
| `ClaudeToolWorkerStatus[]`・`ClaudeToolWorkerStop[]` | 作業用サブカーネル | :16324-16409 |
| `NotebookLLMGraph[nb]` | ノートごとの LLM の DAG | :1855-1869、:42866- |
| `ClaudeFreezeReport[n]` | freeze log の末尾 | :6623-6665 |

---

## 4 いまあるグラフ・リンク・類似度・索引

### 4.1 決定的なリンク (すでにある)

| 辺 | 持ち方 | 向き | file:line |
|---|---|---|---|
| ノート → メール | 状態セルの `MailRecordId` | ノートの側だけ。メールの側は台帳に `NotebookPath` | NBAccess.wl:15191-15193、SourceVault_mailagenda.wl:636-637、SourceVault_seriesview.wl:1295-1296 |
| todo → ノート | `NotebookRef`・`NotebookPath` | 片方向 | SourceVault_todo.wl:668-734 |
| todo → メール・要約の行 | `MailRecordId`、`LinkKind`/`LinkId` | 片方向 | :866-912 |
| ノート → 業務・行事 | フォルダ (`<開催日>-<名前>`、「第N回」の下位フォルダ) | フォルダの親子 | SourceVault_series.wl:2375-2388、:3668-3712 |
| ノート → 関連ファイル・上位の業務 | ノートの末尾のセル (CellTags) | ノートに書く | SourceVault_seriesview.wl:1303-1348 |
| 作業 → 作業 | 状態セルの `DependsOn` | `SourceVaultRoutineProcessGraph` で Graph に | SourceVault_routineplan.wl:114-119 |
| スライドのノート → 論文 | ヘッダーの `Sources` | 逆引きは `SourceVaultSlideNotebooksFor[ref]` | SourceVault_slideproject.wl:20、:50 |
| 版 → プロジェクト | ヘッダーの `SlideProject` | 同じ値 = 同じプロジェクト | :19 |
| 翻訳ノート → 論文 | papernb の登録簿 (SourceId, 言語) | 両方から引ける | SourceVault_papernb.wl:37-38 |
| 計算ノート → 素材・KG | 登録の `Sources`・`Graph` | 片方向 | :51 |
| ワークフロー → 元ノート | `SourceNotebookURI` | 片方向 | SourceVault_workflowcatalog.wl:530、:690-699 |
| LLM の呼び出し → 次の呼び出し | NotebookLLMGraph の `OutEdges` | ノートの中だけ | claudecode.wl:42533-42538 |
| スライド → KG のノード | `SWSyncNodes` ほか (中身は未読) | — | SlideWorkflow.wl (TaggingRules の grep) |

### 4.2 横断検索と類似

- 横断検索の provider (登録の grep で 7 つ): `sources` (SourceVault.wl:4716)、`eagle` (SourceVault_eagle.wl:3792)、`mail` (SourceVault_maildb.wl:1704)、`notebookcells` (SourceVault_nbindex.wl:876)、`pdfindex` (SourceVault_searchindex.wl:959)、`todo` (SourceVault_todo.wl:2371)、`workflow` (SourceVault_workflowcatalog.wl:1086)。**作業ノートそのもの (NotebookSource やノートの要約) を出す provider の登録は見つからない。**
- 関連リンクの provider (4 つ): `oops`・`mailbrowse`・`summaries` (SourceVault_crosslink.wl:342-348)、`talkqa` (SourceVault_talkqa.wl:1536)。
- 関連リンクの順位: provider をまたぐ RRF のあと、mining の TagAssertion・Authorship・ObjectSignals で持ち上げる (SourceVault_crosslink.wl:11-22)。ObjectSignals の `EffectiveImportance` は `Max[所有者の重要度, 0.7 × LLM の重要度, ピンなら 0.95, 1 - Exp[-0.15 × 所有者の参照], 0.7 × (1 - Exp[-0.10 × LLM の参照])]` (SourceVault_mining.wl:1297-1315)。
- ノートの要約: `SourceVaultNotebookSummary` (SourceVault.wl:820-)。要約の PL は Public 0.0 / 宣言なし 0.2 / Private 0.4。

### 4.3 索引とキャッシュ

| 索引 | 置き場 | 鮮度の決め方 | file:line |
|---|---|---|---|
| `$onWork` の解析 | `%LOCALAPPDATA%/NBAccess/onwork_parse_cache.wxf` | 更新時刻の完全一致 | NBAccess.wl:14953-14958 |
| ノートの索引 | `<PrivateVault>/notebooks/{sources,snapshots,assets}` | 更新時刻 + 大きさ | SourceVault.wl:8442-8467、:10299-10304 |
| todo | `LocalState/todo_nb_cache.wxf` | source json の更新時刻、30 秒 | SourceVault_todo.wl:642-643、:737-761 |
| スライドのノート | `<LOCALAPPDATA>/SourceVault/slideproject/{index.json,seen.wxf}` | 日付と大きさ、600 秒で走査し直す | SourceVault_slideproject.wl:25-26、:38 |
| 暗号化セル (I0 / I3) | `LocalState/nbindex/i0.json`、`PrivateVault/nbindex/{shards,segments}` | 更新時刻 + 大きさ | SourceVault_nbindex.wl:8-14 |
| KG の図 | カーネルのメモリ (`$iSWVizCache`) | KG のファイルの日付と大きさ | SlideWorkflow.wl:17774-17783 |
| View の store | カーネルのメモリ (`$iSVSVStore`、6 個まで) | 版 `$iSVSVTick` | SourceVault_seriesview.wl:50-105 |

---

## 5 PrivacyLevel・AccessLevel・暗号化

- ノートの PL の宣言: `TaggingRules > "SourceVault" > "CloudPublishable"`。True → 0.0、False → 1.0、宣言なし → 1.0 扱い (NBAccess.wl:15012-15021)。`NBFileHeaderPeek` は、宣言が False かヘッダーに `"confidential" -> True` なら 1.0、True なら 0.0、ほかはフォルダで決める (:15436)。
- `NBOnWorkTasks` の射影 (NBAccess.wl:15155-15170):
  - アクセスレベル 1.0、またはノートの PL ≤ レベル → 全部 + `PrivacyLevel`
  - 0.5 → `Due DueKind DeadlineDue ReviewDue EventDue ReviewKind State FileDigest ModificationDate ParseFailed` だけ
  - 0.7 → さらに `Title Keywords TaskId Effort Movable DependsOn`
  - `Path` と `MailRecordId` は 1.0 だけ
- core の出口は `SourceVaultPrivateResult[expr, pl]` (値の形を変えず、PL を評価スコープに記録)、View の出口は `SourceVaultPrivateView[expr, pl]` (閾値以上なら赤枠 + PL のバッジ)。SourceVault_privacy.wl:72-80、:605-608。一覧の共通の形は `iSVCatalogPrivateResult`・`iSVCatalogPrivateView` (SourceVault.wl:4327-4346)。
- 「今日の予定」は機密の印を 4 重にしている (自分で枠を描く / `ClaudeCode``Confidential` / ノートの走査 / 機密 View の登録簿)。判定できない入力は機密として扱う (SourceVault_routineplan.wl:1183-1217、:1232-1254)。
- 暗号化セルの索引は段で分かれる: I0 (スキーマだけ、平文、行の PL は 公開可 0.4 / 宣言なし 0.5 / Private 1.0) と I3 (セルの文、鍵の組 nbindex で暗号化)。アクセスレベルが 0.95 未満なら I0 だけ。Dynamic・既定の Button・裏のタスク・FE の無いカーネルからは I3 を引けない。検索語は記録しない (SourceVault_nbindex.wl:3-31)。
- todo は出口で `iSVCatalogPrivateResult` を通る (SourceVault_todo.wl:994-999)。LLM の要約は PL ≥ 0.5 なら `$ClaudePrivateModel` だけ (:1415-)。
- ObjectInteraction は 1 件ごとに `AccessLevel` (既定 0.85) を持つ。重要度はアクセスの関門を緩めない (順位だけ) (SourceVault_mining.wl:1243-1262)。
- アクセスレベルを選ばせるボタンの仕組み: `$ClaudeAccessLevelChoiceHeads` / `…Levels` (0.5 スキーマだけ / 0.98 / 1.0) (claudecode.wl:6601-6611)。
- パレットの設定のうち `$NBTrustCurrentSubnet` はノートに保存しない (claudecode.wl:1407-1411)。
- ワークフローのカタログは、ノートのパスを書かず URI にしている (SourceVault_workflowcatalog.wl:96-100)。

---

## 6 the KG に再利用できる部品

### 6.1 ノートをノードにする

1. `NBFileHeaderPeek` — 先頭だけ読むので 2000 冊規模の走査に使える。slideproject の索引がこの形 (SourceVault_slideproject.wl:23)。
2. `NBOnWorkTasks` のレコードとアクセスレベルの射影 — 「段ごとに出すキーを変える」形がそのまま KG のノードの属性の段分けの手本になる。`"Files" -> batch` で 1 冊ずつに分けられる (SourceVault_taskdates.wl:285-311)。
3. `NotebookRef` + `NotebookUUID` + `SourceVaultRelinkSources` — ノードの ID と移動の追跡。
4. `SourceVaultRegisterSourceNotebook` — ノートを「PC によらない URI」にする既存の形 (不変の snapshot + シンボリックパス)。
5. `iSVSVNotebookRid` / `iSVSVOpenNotebook` (SourceVault_seriesview.wl:1295-1301) — ノート → MailRecordId、パス → 開いている NotebookObject。
6. `SourceVaultCrossLinks` の provider の登録 — 「現在のノートを anchor にして関連を引く」入口。ノートを anchor にできるかは未確認。

### 6.2 View の決まり (実例つき)

1. **計算は Dynamic の外、store に置いて描くだけ** — SourceVault_seriesview.wl:50-105。`$iSVSVStore[viewId] = <|"Kind","Opts","Data","Tick","At","Seconds"|>`、Dynamic は `$iSVSVTick` だけを見る。Dynamic の中で計算すると `DynamicEvaluationTimeout` で `$Aborted` になった (2026-11-16)。store は 6 個まで、行は 200 まで。
2. **ボタンは `Method -> "Queued"`、押したらすぐ「計算中」の小窓、連打は捨てる、実行を記録** — SourceVault_seriesview.wl:718-804 (`iSVSPRun`、`iSVSPBusyWindowOpen` は Dynamic もタイマーも無い素の窓)、:1193-1200。
3. **素の Dynamic は読んだ記号を全部追う → `TrackedSymbols` と `SynchronousUpdating -> False`** — SourceVault_todo.wl:1273-1296。
4. **検索欄つきの一覧: もとの表は箱のまま、結果だけ Dynamic で差し替える** — SourceVault.wl:4400-4455 (`iSVSourcesSearchView`)。開いただけでは何も評価しない。結果は作り終えてから代入。検索は View の PL の中の行だけを探す。
5. **切り替え式の大きい図: `PaneSelector` で見えている表示だけ描く、入力欄は `ContinuousAction -> False`、`SaveDefinitions -> False`** — SlideWorkflow.wl:17948-18009。
6. **Dataset のボタンは小さいタグ + `ItemDisplayFunction`** — SourceVault_maildb.wl:4840-4878。セルの値の LeafCount が 32 を超えると `...` になる。表示の関数は可変長引数で受ける。SourceVault_integrityview.wl:12 に「1 列目のタグ + ItemDisplayFunction (maildb の正準の規約)」。
7. **ボタンには小さい文字列だけを `With` で焼き込む** — SourceVault_mailbrowse.wl:658、SourceVault_crosslink.wl:27-28。保存されるノートのボタンは System` の記号だけ (SourceVault_todo.wl:1392-1402)。
8. **行数の上限は View の層で** — `$SourceVaultCatalogViewMaxRows` 200 (SourceVault.wl:4324-4358)、`$SourceVaultTodoViewMaxRows` 200、`$SourceVaultCrossLinkViewMaxRows` 20。
9. **ノートを開くのは `SystemOpen`** (Dropbox のオンライン専用のファイルも開く) — SourceVault_routineplan.wl:1099-1109。`NotebookOpen` を使うなら `\` 区切りのパスで (`/` 区切りで開いた窓は保存に失敗する、SourceVault_workflowcatalog.wl:222-223)。

### 6.3 ノートの横に出す窓

| 方式 | 実例 | 特徴 |
|---|---|---|
| 浮動パレット | `ShowRoutineWorkPalette` (SourceVault_seriesview.wl:1281-1290): `CreatePalette[…, WindowSize -> {105, All}, WindowFloating -> True, WindowClickSelect -> False, Saveable -> False]` | フォーカスを奪わないので `InputNotebook[]` が元のノートのまま |
| 他の窓の隣への位置合わせ | SourceVault_seriesview.wl:1264-1279 (`iSVSPMarginsLeftOf`): 相手の `WindowMargins`・`WindowSize` を読んで左隣に同じ高さで置く | 補助 View を作業ノートの右に置くときの手本 |
| key ごとに 1 窓の別窓 | `iSVSPOpenWindow` (SourceVault_seriesview.wl:806-821): 古い窓を閉じて `CreateDocument[…, WindowSize -> {1280, 780}, Saveable -> False]` | 窓が増えない |
| KG を見る窓 | `SlideGraphViewer` (SlideWorkflow.wl:18011-18026): `CreateDocument`、`WindowSize -> {1280, 900}`、`WindowMargins -> {{40, Automatic}, {Automatic, 30}}` | 窓からデッキへ「スライドへ」「調整に書く」(:17925-17946) |
| メール本文の窓 | SourceVault_mailbrowse.wl:640-656: `CreateDocument[ExpressionCell[view, "Output", TaggingRules -> 機密の印, 機密の見た目]]` | 窓を作るときに機密の印を付ける |
| Todo ノートの窓 | SourceVault_todo.wl:1333-1409 | 1 件だけ組み立てる (:1001-1024)。以前は全件約 2000 を組み立てて 1 回約 6 秒 |
| `DockedCells` のバッジ | `iSyncCloudBadgeDockedCell` (claudecode.wl:36728-36756): 既存の docked cell を壊さずに CellTags 付きのセルを足す・外す | ノートの上に「現在地」や関連の件数を出す帯に使える |
| ノートの末尾に書く | `SourceVaultSeriesRelatedFilesRefresh` (SourceVault_seriesview.wl:1303-1348) | ノートを書き換える (未保存になる)。所有者だけ |

`AttachedCell` を使う実装は直下の .wl に無い (grep の 2 件は SourceVault_maildb.wl のコメントの中の `iSVUIAttachCell` という名前で、添付ファイルのこと)。

### 6.4 LLM チャットの部品

- 入力: ChatCell (claudecode.wl:39041-39051。`ClaudeInput` スタイルが無ければスタイルシートを `"SourceVault default.nb"` に替える :39033-39038) か、`InputField[Dynamic[q], String]` + Queued のボタン (SourceVault.wl:4437-4454 の形)。
- 答えを止めずに返す道:
  1. `ClaudeQueryAsync[prompt, callback, nb]` / `ClaudeQueryAsyncSilent[prompt, callback]` — callback で store の変数に入れ、Dynamic (`TrackedSymbols`、`SynchronousUpdating -> False`) が描く。
  2. `$NBLLMQueryFunc[prompt, callback, nb, Model -> …, Fallback -> …]` — NBAccess の側から呼ぶ継ぎ目。実体は `ClaudeQueryAsync` に `AutoCellize -> False` (claudecode.wl:47046-47071)。SlideWorkflow が 20 か所以上で使う。
  3. 重い下ごしらえ (検索・索引の読み) は `ClaudeSubmitMailJob` の形の別プロセス (done.json を DueFn つきの tick が見る、claudecode.wl:7542-7548、:7603-7693) か、作業用サブカーネル (:16324-16409)。
- 文脈の渡し方: `ClaudeAttach["sv://…"]` (claudecode.wl:1532-、:36091-36095)。添付はノートのセッションから読む (`iGetResolvedAttachments[nb, iSessionTag[]]`、:35945)。選択したセルを文脈にする `iRunClaudeEvalFromCells` (:36831-、機密のセルは除く)。
- 関門: `ClaudeEval` は入口で、課金 API の許可 (:24943-24958) と、ノートの PL に対するモデルの検査 (:24982-24993) をする。

### 6.5 FE に触る裏の処理の決まり

- ScheduledTask は共有の 1 本 (3 秒)。新しい定期処理は `ClaudeRegisterPollingTick` に足す (claudecode.wl:7923-8086)。`ScheduledTasks[]` を生存の判定に使わない (WL 15 ではクラウドへの照会になる、:7937-7955)。
- `DueFn` を必ず付ける: 仕事の無い回は probe も tickFn も回さない (:8354-8372、実例 :7542-7548)。
- FE を呼ぶ前に確かめる (claudecode.wl:8231-8232):
  ```wolfram
  iClaudeFETalkingQ[] :=
    IntersectingQ[Stack[], {MathLink`CallFrontEnd, MathLink`CallFrontEndHeld}];
  ```
  カーネルが FE へ式を書いている途中に割り込んだタスクが FE を呼ぶと、相互に待って止まる。`TimeConstrained` では切れない (:8224-8230)。1 回きりのタスクは `iClaudeWhenFEFree` で包む (途中なら 0.5 秒後にやり直す、:8239-8248)。同じ形の写しが SourceVault_mailbrowse.wl:620-625 と SourceVault_routineplan.wl:1223-1229 にある。
- FE の応答の probe は `CurrentValue[$FrontEnd, "MachineID"]` を 0.5 秒 (:8250-8257)。`Notebooks[]` は `TimeConstrained` 0.3 (:8407)。
- `WindowStatusArea` は空のときは書かない (書くだけで全ノートが未保存になる、:8409-8410)。
- View のボタンや Dynamic の評価は `ClaudeHoldFrontEnd` で包む (SourceVault_seriesview.wl:715-716)。
- 定期の診断は 1 冊ずつに分ける (SourceVault_taskdates.wl:285-311。5 分ごとの診断が `$onWork` 全体を読んで 3 秒、初回 7 秒止めた)。
- FE カーネルで長い同期処理をしない (同じ段を FE カーネルで評価して 14 分止めた、claudecode.wl:7674-7677。ローカル LLM のツール 3 件で 80 秒、:16324-)。

---

## 7 the KG から見て欠けているもの

1. **所有者の操作の記録が無い。** ノートを開いた・フォーカスした・編集した・評価した・閉じたを書く所が無い。`ObjectInteraction` の型 (Open / Read / Edit …) はあるが、書き手は関連リンクのクリックだけ。「現在地」の推定には、まずここの結線が要る。
2. **「いま開いているノートの集合」と時刻を取る関数が無い。** その集合をハイパーグラフのノードにする仕組みも無い。取るなら tick の中になるので、6.5 節の決まりに従う (`Notebooks[]` と `NotebookFileName` は FE との往復)。
3. **ノートの一意で安定な ID が統一されていない。** `NotebookRef` (パス由来)・`NotebookUUID` (TaggingRules)・`FileDigest` (パス由来)・`NotebookId` (スライドだけ)・`cnb-…` (計算ノートだけ)・NotebookLLMGraph の `NotebookID` (日付だけ) が並んでいる。
4. **作業ノートが横断検索に出ない。** provider は 7 つで、ノートそのものは無い (todo と暗号化セルのスキーマだけ)。
5. **逆向きの辺を引く共通の仕組みが無い。** ノート → メールは状態セル、メール → ノートは台帳、論文 → スライドは slideproject の関数、と個別。
6. **ノートの種類の語彙が決まっていない。** `Keywords` は自由な文字列。`"mail"`・`"SlideWorkflow"`・`"Slides"` 以外に何があるかは未確認。
7. **ノートの横に貼り付く補助窓が無い。** フォーカスが変わったら中身が替わる View も無い (パレットは `InputNotebook[]` を押したときに読むだけ)。
8. **View に入れるチャットの部品が無い。** 入力欄 + 答え + 文脈 (現在のノートと関連のノード) を 1 つの View に持つ既存の部品は、この領域では見つけていない。
9. **ノードの集合に辺・タグ・要約を付ける入れ物が無い。** 近いものは、行事のフォルダ (ノートの集合)、スライドのプロジェクト (版の集合)、NotebookLLMGraph の `SessionTags`。
10. **アクセスレベルごとに分けたキャッシュは一部だけ。** `NBOnWorkTasks` は読むたびに射影、nbindex は I0 / I3 に分離。todo・slideproject・NotebookSource の索引は 1 つで、出口で PL を記録する形。
11. **セルの単位のノード ID が無い。** 暗号化セルは CellUUID を持つが、ふつうのセルには安定な ID が無い (todo はノートの Ref + 文のハッシュ)。

---

## 8 罠

1. `NotebookRef` と `FileDigest` はパスから作る。`$onWork` → `$offWork` の移動や改名で変わる。KG のノード ID にそのまま使うと、辺が切れる。
2. `$onWork` の初回の走査は遅い (`Import[path, "Notebook"]` が 1 冊約 0.3 秒、キャッシュなしで約 2 分、NBAccess.wl:15040-15088)。キャッシュは更新時刻の完全一致。ヘッダーを書くと時刻が変わる。Dropbox の同期でも変わりうる。
3. FE カーネルで全件を読まない。定期処理は 1 冊ずつ。パレットのボタンは別プロセスか Queued + 計算中の窓。
4. 素の `Dynamic` は中で読んだグローバルを全部追う。どこかで todo を引くたびに再描画になり、同期の評価で FE が固まった (SourceVault_todo.wl:1273-1284)。
5. ScheduledTask から FE を呼ぶ前に `Stack[]` を見る。`TimeConstrained` では守れない。
6. `ScheduledTasks[]`・`WindowStatusArea` への書き込み・`Notebooks[]` は、どれも止まるか副作用がある (6.5 節)。
7. Dataset のセルの値は LeafCount 32 まで。ボタンを増やすとボタンが `...` になる。
8. `SelectedNotebook[]` は使われていない。浮動パレットを作るときは `WindowClickSelect -> False` にして、`InputNotebook[]` が元のノートを指すようにする。別窓 (`CreateDocument`) を開くと、その窓が `InputNotebook[]` になる (`iUserNotebook` は `Saveable === False` かつ `WindowFloating` の窓しか除かない)。**補助 View を別窓にすると、補助 View 自身が「現在のノート」になってしまう。**
9. 状態セルのキーは `Eventdate` (所有者の綴り)。`EventDate` も読むが、書くのは `Eventdate`。
10. ヘッダーの `Title` を自動で書かない (所有者のもの)。
11. ノートの末尾に関連を書く方式はノートを未保存にする。閉じているノートはファイルを書き換える。表示だけなら別窓か `DockedCells`。
12. 定義の右辺に直に書いた `Symbol["Ctx`x"]` は、一度未評価で返ると固まる (WL 15.0、claudecode.wl:8279-8282)。読み込み順で Private の双子ができる (SourceVault_routineplan.wl:168-175)。
13. `SourceVault_seriesview.wl`・`SourceVault_taskdates.wl`・`SourceVault_slideproject.wl` は生成物。直に直すと次の変換で消える。
14. 検索語・依頼文を記録に書くときは注意。freeze log は検索語を書かない (claudecode.wl:16340) が、`ClaudeEval` の入口は依頼文の先頭 40 文字を書く (:24965)。nbindex は検索語をどこにも記録しない。「現在地」の記録に検索語やノートの題名を入れるなら PL を付ける。
15. 機密の View は 1 つの仕組みに頼らない (「今日の予定」は 4 重)。`ClaudeEval` の経路では評価セルが取れず、印が付かないことがあった (SourceVault_routineplan.wl:1197-1217)。
16. `.wl` の中の日本語は `\:XXXX` で書かれていることが多い。日本語で grep して 0 件でも無いとは限らない。
17. 所有者のメモにある決まり (コードでは確かめていない): 長い処理のステータス欄は `InputNotebook[]` を毎回見ない / 隠れた FE はカーネルへ折り返さない / FE の動きに関わる変更は渡す前に隠れた FE で確かめる / claudecode を読み込む試験は spool と freeze log を所有者のものから外す。

---

## 9 未確認の点と次に確かめること

1. `NBFileHeaderPeek` の `Header` が 2.2 節のホワイトリストで絞られるのか、スライドのキー (`NotebookId`・`SlideProject`・`Sources`) をどう通すのか (NBAccess.wl:15279-15446 を読む)。
2. `NotebookUUID` が実際にどれだけのノートに付いているか (ファイルの中身を読まずには数えられない。所有者に `SourceVaultEnsureNotebookUUIDFolder` の実行の有無を聞く)。
3. `SourceVaultCrossLinks` の anchor にノートのパスや `NotebookRef` を渡せるか (SourceVault_crosslink.wl の anchor の解決を読む)。
4. `SWSyncNodes`・`SWSyncHashes` の中身 (スライド ↔ KG のノードの対応)。別の調査の領域。
5. NotebookLLMGraph のノードのキー (`iLLMGraphNode`、claudecode.wl:44348-) と、`ClaudeNetPlot.wl` (11 行) の描き方。
6. `ClaudeEval` の本体の先 (:25004-) — 答えをどのセルに、どの tick で書くか。ChatCell が無言で終わる件 (:51046-) の受け皿。
7. `SourceVault_routine.wl` の本体 (Ledger・Occurrence・AttentionPolicy・BoardData)。usage だけ読んだ。「現在地」に近い考え (`SourceVaultRoutineFocusRequest`、AttentionPolicy) がありそう。
8. `SourceVault_searchview.wl`・`SourceVault_knowledgegraph.wl` の View (`SourceVaultKGVisualize`・`SourceVaultKGView`) の作り。別の調査の領域。
9. NBAccess.wl の `Notebooks[]` 20 か所・`EvaluationNotebook[]` 13 か所の用途。
10. View の中にチャットを持つ実装が `SlideWorkflow.wl` (SlideQA)・`ResoniteRealtime_chat.wl`・`PresentationListener.wl` にあるか。
11. `Keywords` に実際に使われている語の一覧 (索引から件数だけ取る方法を所有者と決める)。
12. event log (`SourceVaultAppendEvent`) の置き場と大きさ、`"EventLimit" -> 3000` (SourceVault_crosslink.wl:64) で足りるか。
13. `DockedCells` に Dynamic を置いたときの重さ (既存のバッジは静的なセル)。隠れた FE で確かめる。
14. `$onWork` の個数は 2026-12-26 に数えた 737。コードのコメントには 629 冊 (2026-11-26、NBAccess.wl:12688-12729) とある。`$offWork`・`$packageDirectory` は数えていない。
