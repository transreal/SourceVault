# 調査メモ: 保管の土台 (イベント・スナップショット・URI)・読み込み順・試験と文書の決まり

- 調査日: 2026-12-26。対象は `C:/Users/imai_/Dropbox/Mathematica-oneDrive/MyPackages` 直下の正本 (`GithubRepositories/`・`bak/`・`*_info/history/` は読んでいない)。
- 方法: Grep と Read だけ。Wolfram のカーネルは起動していない。所有者の実データの保管先 (`Dropbox/udb/`、`%LOCALAPPDATA%/SourceVault`、`%APPDATA%/Wolfram`) の中身は開いていない。
- 行番号は 2026-12-26 時点の直下のファイルのもの。`file:行` の形で書く (ファイル名の `SourceVault_` は省くことがある。例 `core.wl:1069` = `SourceVault_core.wl` の 1069 行)。
- 「the KG」= これから仕様を書く、1 つにまとめた知識グラフ。

---

## 1. 概要

SourceVault は 1 つの文脈 ``SourceVault` `` に、本体 `SourceVault.wl` (899 KB) と 60 本あまりのサブファイル `SourceVault_xxx.wl` (直下に 67 本) が公開記号を足していく作りである。サブファイルどうしは「相手の関数に定義があるかを `DownValues` で確かめてから完全修飾で呼ぶ」弱い結合で、読み込みの並びは `SourceVault.wl` の末尾 (EndPackage の後) の 1 つのリストで決まる (`SourceVault.wl:16751-16819`)。

保管の土台は `SourceVault_core.wl` にある。原則は「上書きしない」。

- 出来事は 1 件 1 ファイルの追記 (`SourceVaultAppendEvent`)。
- 中身は内容のハッシュで名前を決める blob (`SourceVaultCommitBlob`) と、変えないスナップショット (`SourceVaultSaveImmutableSnapshot`)。
- 「いまの版」は、スナップショットを指すポインタのイベントを足して表す (`SourceVaultAtomicUpdatePointer`)。
- 置き場は 2 つに分かれる。Dropbox で同期する正本 `PrivateVault` (= CoreRoot) と、PC ごとで作り直せる `LocalState`。

参照は `sv://` の URI で書く決まりだが、実態は「予約した 12 種」と「予約の外で各サブファイルが勝手に作った 11 種」と「`sv://` でない独自の ID」が混ざっている。the KG がノードを指すには、ここを先に整える必要がある (4 節・7 節)。

定期の仕事は別プロセスの service カーネル (`SourceVault_servicemanager.wl`) のループに 1 段ずつ手で書き足す形で、登録の API は無い。FE のカーネルでは長い同期処理をしない。

試験は `test codes/` に置き、ASCII の `.wls` を `wolfram.exe -noinit -noprompt -script` で 1 本ずつ流す。読み込みの前に一時の root と spool へ差し替えるのが必須で、走査の試験が番をしている。

---

## 2. データモデル

### 2.1 root (置き場)

`$SourceVaultRoots` は Association。解決は `SourceVault.wl:1513-1566` (`iResolveRoots`)。ロード時に既に値があれば尊重する (`SourceVault.wl:1569-1570`)。

| キー | 既定の場所 | 性質 | 根拠 |
|---|---|---|---|
| `PrivateVault` | `<Dropbox>/udb/sourcevault` (無ければ `$ClaudeWorkingDirectory/sourcevault` → `$TemporaryDirectory`) | 正本。Dropbox で同期。クラウド LLM に見せない | `SourceVault.wl:1513-1566`、usage `:141-145` |
| `LocalState` | `%LOCALAPPDATA%/SourceVault` | PC ごと。Dropbox 非同期の hot state・索引・キャッシュ | `SourceVault.wl:1544` (usage の Keys には書かれていない) |
| `Tmp` | `<cwd>/tmp` | 一時 | 同上 |
| `CloudMirror` | `<cwd>/sourcevault-public` | 公開してよい写し | 同上 |
| `AttachmentMirror` | `$packageDirectory/claude_attachments` | 添付の写し | 同上 |
| `ExternalOwned` | `Automatic` | 他のアプリが持つ場所 | 同上 |

- CoreRoot = `$SourceVaultCoreRoot`、無ければ `$SourceVaultRoots["PrivateVault"]`。どちらも無ければ `Failure["SourceVaultCoreRootUnresolved"]` で止まる (`core.wl:400-413`)。
- service カーネルは、起動時に焼き込まれた `$SourceVaultInjectedRoots` を最優先する (`core.wl:143`、`servicemanager.wl:2615-2619`)。
- 取り出し口: `SourceVaultRootAssociation[]` (`core.wl:420`)、`SourceVaultRoot[key]` (`:430`)、`SourceVaultStorageDir[class]` (`:506`、class = Raw / Meta / Parsed / Attachments / Compiled / LocalState)。

### 2.2 core の保管物 (CoreRoot からの相対パス)

| 種類 | パス | 中身 (スキーマ) | 根拠 |
|---|---|---|---|
| イベント | `events/YYYY/MM/DD/<evt_UUID>.json` + `.sha256` | 呼び側の Association + `EventID`・`Digest`。日付のフォルダは `$TimeZone` の日付 | `core.wl:1062`、`:1069`、`:1116-1118` |
| イベントの読みの索引 | `LocalState/events-index/<sha256 先頭 16>.json` | EventClass ごとの読みの索引 (2026-11-28) | `core.wl:1128-1150` |
| スナップショット | `snapshots/<class>/<hex 先頭 2>/<hex>.json` (暗号化時は `.sve` が付く) | 元の Association + `SnapshotClass`・`Digest`・`StoredAtUTC` | `core.wl:685`、`:692`、`:703-706` |
| スナップショットの別名 | `snapshot-alias/<class>/<alias>.ref.json` | `<|Alias, Class, Ref, CreatedAtUTC|>`。別の Ref は NameCollision、`"Overwrite"` で張り替え | `core.wl:688`、`:740` |
| スナップショットの PL | `snapshot-privacy/<class>/<2>/<hex>.json` | `<|Level, Source, PrivacyLevelSetAt, Encrypted, Class, Hex, Ref, UpdatedAtUTC|>`。変えられる脇の記録 | `core.wl:831`、`:855`、`:899` |
| blob | `blobs/sha256/<2>/<3-4>/<hex>.blob` + `.meta.json` | バイト列。create-only | `core.wl:1267`、`:1286` |
| 暗号化しない blob | `openblobs/…` | 分類 `"ThesisBlob"` 用 (2026-12-23) | `core.wl:1275` |
| ポインタ | `pointers/<name>/events/<stamp>-<uuid8>.json` と `pointers/<name>/active.json` | `<|EventClass -> "PointerUpdated", EventID, PointerName, Sequence, Value, CreatedAtUTC, Digest|>`。`active.json` はキャッシュ | `core.wl:1551-1552`、`:1560` |
| ロック | `runtime/locks/<名前>.lockdir/{owner.json, heartbeat.json}` | フォルダの作成で排他。TTL 既定 30 秒。別の host のロックは `NeedsOperatorRecovery` | `core.wl:927`、`:959` |
| 取り出した写し | `materialized/<hex>.<ext>` (暗号化 blob は `LocalState/atrest/view`) | 外部アプリに渡す平文の写し | `core.wl:1416` |

`SourceVaultAppendEvent` の戻り値は `<|Status, EventID, Digest, Path, Idempotent, Ref -> "event:" <> eid|>`。同じ EventID で digest が違えば `"EventIdCollision"` (`core.wl:1069-`)。書き込みは `"vault-write-event"` のロックの下で、一時ファイル → create-only の改名。

digest から外す揮発の項目 (`core.wl:642-646`): `CreatedAtUTC, StoredAtUTC, CreatedBy, BuildHost, RuntimeResolved, LocalPath, ResolvedCredential, ProcessID, LastAccessedAtUTC, Digest`。

### 2.3 識別子の形

- core (`core.wl:20-34`): `evt:<UUID>`、`blob:sha256:<hex64>`、`snapshot:<class>:<hex64>`、`sha256:<hex64>`。`SourceVaultULID[]` は UnixTime 基準 (`core.wl:445`)。
- 来歴 (`provenance.wl:85-96`): `ent-<ULID>` (版 = Entity)、`act-<ULID>` (処理 = Activity)、`blob:sha256:<hex64>` (BlobId)。
- 資料: `src-…` (SourceId)。スライドのノート: `sln-…` (NotebookId)、`slp-…` (プロジェクト) (`slideproject.wl` のヘッダの項目、`docs/api_slideproject.md:9-20`)。
- 発表用 KG: グラフは `<root>/graphs/<graphId>.json`、背景ノードは `bg:<slug>` (`knowledgegraph.wl:60`、`:171-173`)。
- ノートブックのセル: `CellUUID` (`nbindex.wl:9`)。
- ほかに `cnb-…` (計算ノート)、`eagle:<id>`、`svmailpara:` (メールのパラグラフ、`searchview.wl:214`)、`svmailsession:` (`crosslink.wl:283`)、`svtopic:kh:*`、`kb:`・`pdfindex:`・`instr://` (integrity) が並んでいる。

### 2.4 sv:// URI

予約 namespace と、後ろに続く segment の数 (`mcp.wl:396-406`):

| namespace | segment 数 | 直下 .wl での出現 (リテラルの数) | 使い方の例 |
|---|---|---|---|
| `object` | 1 | 46 | `sv://object/eagle-<id>` (`mcp.wl:1554`)、SourceId の資料 |
| `chunk` | 1 | 5 | `sv://chunk/<collection>:<index>` (`mcp.wl:1351-1352`、`:4044`) |
| `artifact` | 1 | 13 | MCP の deposit の成果物 |
| `hash` | 2 | 15 | `sv://hash/sha256/<hex>` (`blob:sha256:` の正規形、`mcp.wl:437-444`) |
| `snapshot` | 2 | 52 | `sv://snapshot/<class>/<hex>` (`snapshot:class:hex` の正規形、`mcp.wl:446-460`) |
| `record` | 1 | 12 | `sv://record/<recordId>` (maildb `maildb.wl:1617`、todo、llmlog、`mcp.wl:1631`) |
| `file` | 1 | 5 | 許可されたファイル |
| `packageapi` | 1 | 6 | `sv://packageapi/<opaque16>` (`packageapi.wl:119-123`) |
| `directive` | 1 | 15 | `sv://directive/<opaqueId>` (`mcp.wl:4091-4101`) |
| `group` | 2 | **0** | 予約だけ |
| `relation` | 1 | **0** | 予約だけ |
| `citation` | 1 | **0** | 予約だけ |

予約の外なのに使われているもの (`SourceVaultParseURI` では `"Reason" -> "UnknownNamespace"` で `Valid -> False` になる。`mcp.wl:421-424`):

| namespace | 形 | 書いている所 |
|---|---|---|
| `mail` (33) | `sv://mail/<RecordId>` と `sv://mail/<Counter 整数>` の 2 系統 | 前者: `mailstructure.wl:210/426`、`mining.wl:916/2582`、`crosslink.wl:230`、`mailbrowse.wl:144`。後者: `knowledgehome.wl:213`、`mailsuggest.wl:140`、`oopsseed.wl:959/1047` (= oops のメッセージ) |
| `mailsession` (2) | スレッド | `crosslink.wl:283`、`oopsseed.wl:1361` |
| `computenb` (20) | 計算ノート | `SlideWorkflow.wl:1417/15820/15841`、papernb |
| `kb` (3) | `sv://kb/<kbId>/<chunkId>` (segment 2 つ) | `kb.wl:979/1006/1043` |
| `slidetalk` (2) | 発表の登録簿 | `slidedeck.wl:438/454` |
| `nbcell` (2) | `sv://nbcell/<CellUUID>` | `nbindex.wl:833` |
| `kg` (1) | `"LogicalRef" -> "sv://kg/" <> gid` (グラフ単位。ノードではない) | `integrity.wl:1480` |
| `web` (4)、`eagle` (1)、`release` (7)、`workflow` (1) | | `mcp.wl:4531`、`mining.wl:2845/960`、`anonymize.wl:764`、workflowcatalog |

決まり (`mcp.wl:387-392`、usage `:89-92`): 正規化の入口は `SourceVaultResolveURI` / `SourceVaultCanonicalURI` / `SourceVaultURIForObject` の 3 つだけ。アダプタが自分で URI の文字列を組み立てて保存しない。URI をキー・辺・グループの成員・SourceRef として保存する前に必ず正規化する。データの種類 (class) は URI に入れず、脇の記録に持つ。opaque な ID の中の `/ : # ?` や空白は percent-encoding で 1 segment に収める (`mcp.wl:408-412`)。

### 2.5 資料の共通の行と参照の解決

- `iSVSourceRowOf` の行 (`SourceVault.wl:3849-3892`): `<|Kind, Id, URI, Title, Authors, Published, Summary, URL, File, Date, PrivacyLevel|>`。PL が無い行は 1.0。
- `SourceVaultResolveReference[ref]` (`SourceVault.wl:3933-3983`、usage `:356-361`): ref は `sv://snapshot/sha256/<hex>`・SourceId `src-…`・取り込み済みの URL。戻り値は `<|Status -> "OK" | "NotFound", SourceId, URI, File, URL, Title, Authors, Published, Kind, PrivacyLevel, Notebook|>`。SourceId は自分のメタだけを読む速い道 (2026-11-25。全件を見る道では 200 行の描画が 172 秒になった)。古いスナップショットの URI も解決し、PL は高い方を取る (2026-12-18)。`"Notebook"` は翻訳ノート (papernb) から。

### 2.6 来歴の台帳 (provenance) の要点

- 記録の流れ (`provenance.wl:15-21`): どのカーネルも spool に 1 行追記するだけ (emit、1 回 0.2 ms ほど `:84`) → service カーネルだけが台帳へ取り込む (60 秒ごと) → 索引へ反映。状態は Spooled → Ingested → Durable → Committed。
- spool: `$UserBaseDirectory/ApplicationData/SourceVault/prov-spool/producer-<pid>-<yyyymmdd>[-k].jsonl`、20 MB で回転 (`provenance.wl:44-48`)。
- 台帳: `LocalState/provenance/ledger/YYYY-MM.jsonl`。行は `{"Seq","PrevHash","EventId","Record","LineHash","Mac"}` (`provenance.wl:23-26`、`:112`、`:455-456`)。台帳と索引は同期しない LocalState に置く (`:34`)。
- Entity の spec (`provenance.wl:85-91`): `Kind`、`Content` | `ContentRef` | `BlobId`、`LogicalRef`、`VersionOf`、`Refs -> <|SourceId / ArtifactId ..|>`、`Context`、`PrivacyLevel`、`Origin`、`ProducedBy`。
- Activity の spec (`provenance.wl:92-96`): `Inputs -> {EntityId | <|"EntityId", "Role"|>..}`。Role は `Instruction / Context / Quote / Code / AttachmentOf / Contains / Cite` (既定 Context)。
- 本文・URL・送信者は台帳に書かない。外部の識別子は鍵付き digest (`provenance.wl:33-35`、`:104-107`)。PL >= 0.5 の版の BlobId は Model / MCP への応答に出さない。
- FE は `usability.wxf` (EntityId → Usability と Seq だけの小さな索引) を、Seq が進んだときだけ読み直す (`provenance.wl:17`、`:1857-1865`)。

---

## 3. 公開 API

### 3.1 SourceVault_core.wl (`BeginPackage` `:41`、`Begin["`CorePrivate`"]` `:321`、`End` `:1831`)

| 関数 | usage / 実装 | 一言 |
|---|---|---|
| `SourceVaultCoreRoot[]` | `:49` / `:413` | CoreRoot。未解決は Failure |
| `SourceVaultRoot[key]`・`SourceVaultRootAssociation[]`・`SourceVaultSetRoot[key, path]` | `:63/:430`・`:55/:420`・`:132/:493` | root の読み書き |
| `SourceVaultStorageDir[class]` | `:140` / `:506` | 種類ごとの置き場 |
| `SourceVaultMachineTag[]`・`SourceVaultULID[]` | `:67/:437`・`:72/:445` | PC の名前・時刻順の ID |
| `$SourceVaultPrincipal`・`SourceVaultPrincipal[]`・`SourceVaultPrincipalOwnerQ[]` | `:79`・`:98/:451`・`:105/:458` | 主体 (OwnerFE / OwnerCode / Service / Model / MCP) |
| `SourceVaultAppendEvent[assoc]` | `:236` / `:1069` | 追記イベント。冪等 |
| `SourceVaultTransactionLog[opts]` | `:241` / `:1235` | イベントの読み (`"Since"`・EventClass で絞る) |
| `SourceVaultCanonicalizeForDigest`・`SourceVaultSnapshotDigest` | `:168/:661`・`:173/:673` | digest 用の正準化 |
| `SourceVaultSaveImmutableSnapshot[class, assoc]`・`SourceVaultLoadImmutableSnapshot`・`SourceVaultReadSnapshot`・`SourceVaultVerifyImmutableSnapshot` | `:176/:692`・`:181/:788`・`:207/:803`・`:210/:805` | 変えないスナップショット |
| `SourceVaultAllocateSnapshotAlias` | `:213` / `:740` | 別名 |
| `$SourceVaultDefaultObjectPrivacyLevel` (0.85)・`SourceVaultSnapshotPrivacyLevel`・`SourceVaultSnapshotPrivacyRecord`・`SourceVaultSetImmutableSnapshotPrivacyLevel` | `:185/:829`・`:189/:874`・`:195/:855`・`:202/:899` | スナップショットの PL |
| `SourceVaultCommitBlob`・`SourceVaultReadBlob`・`SourceVaultBlobRefs`・`SourceVaultResolveArtifactContent` | `:247/:1286`・`:257/:1368`・`:254/:1337`・`:264/:1488` | blob |
| `SourceVaultAtomicUpdatePointer[name, value]`・`SourceVaultPointerReplay`・`SourceVaultPointerHistory` | `:283/:1560`・`:288/:1587`・`:292/:1608` | 「いまの版」のポインタ |
| `SourceVaultTryLock`・`SourceVaultWithLock`・`SourceVaultReleaseLock`・`SourceVaultRecoverLocks` | `:218/:959`・`:223/:1023`・`:228/:991`・`:231/:1041` | フォルダ作成によるロック |
| `SourceVaultFileStreams`・`SourceVaultReleaseFileStreams` | `:151/:554`・`:157/:581` | 開いたままの stream の片づけ (`"MinAgeSeconds"`) |
| `$SourceVaultRateLimits`・`SourceVaultRateLimit` | `:272/:1461`・`:276/:1468` | 回数の上限 |
| GC・`SourceVaultCheckVaultConsistency`・`SourceVaultConcurrentWriteTest` | `:297-316` | 片づけと検査 |

### 3.2 URI (SourceVault_mcp.wl)

| 関数 | 行 | 一言 |
|---|---|---|
| `$SourceVaultURINamespaces` | `:396-399` | 予約 namespace の一覧 (定数。登録 API は無い) |
| `SourceVaultParseURI[uri]` | `:462-468` | `<|Valid, Form, Namespace, Segments, Id, CanonicalURI, Input|>` |
| `SourceVaultBuildURI[ns, seg | {segs}]` | `:471-483` | 組み立て。未知は `Failure["UnknownURINamespace"]`、数が違えば `"URIArityMismatch"` |
| `SourceVaultValidURIQ` | `:486` | 妥当か |
| `SourceVaultResolveURI[uri, "Return" -> ..]` | `:490-516` | **構文の正規化だけ**。`Class`・`Kind`・`Adapter`・`InternalStableId` は常に Missing |
| `SourceVaultCanonicalURI[uri]` | `:518-519` | 正規形の文字列 |
| `SourceVaultURIForObject[ref | assoc]` | `:522-531` | Association の `CanonicalURI`/`URI`/`Ref`/`BlobRef` から。アダプタのフックは「後続」 |

### 3.3 MCP (SourceVault_mcp.wl。`Begin["`MCPPrivate`"]` `:376`)

- `SourceVaultMCPTools[]` (`:4159`)、組み込みの定義 `iSVMCPBuiltinTools[]` (`:4163-`、30 個: `sourcevault_search`・`sourcevault_get`・`sourcevault_kb_answer`・`sourcevault_slidedeck`・`sourcevault_oops_search_threads`・`sourcevault_mail_thread` など)。
- `SourceVaultMCPCallTool[name, args]` (`:4636`)、`SourceVaultMCPDispatch` (usage `:26`)。
- `SourceVaultMCPRegisterTools[id, spec]` (`:4121`): 外部パッケージがツールを足す口。spec は `Tools`・`Handler`・`AllowedTools`・`PromptDirective`。handler は `handler[name, args]` で、MCP の結果 `<|"content", ..|>`・文字列・Failure のどれを返してもよい (`:4135-4148`)。名前がぶつかれば組み込みが勝つ (`:4117`)。実例は `ResoLoop_mcp.wl:272`。
- `SourceVaultRegisterMCPDataAdapter[name, spec]` (usage `:101`): 検索と取得のアダプタ。組み込みの登録は `:4011-4110` (packageapi・search・snapshot・web・eagle・mail・directive・filesystem)、llmlog は自分のファイルから (`llmlog.wl:1268`)。spec のキー: `Kinds`、`Available` | `AvailableProbe`、`UnavailableReason`、`Description`、`Capabilities` (Search / ReadMetadata / ReadSummary / ReadContext / ReadBody / DepositArtifact / ResolveObjectURI / SemanticSearch / MetadataFilter)、`RequireGrantFor`、`Search`、`OwnsURIQ`、`Resolve`、`ReadBody`、`BodyGrantRequired`、`FilterKeys`、`ExtraViews`。
- アクセス: `SourceVaultNormalizeAccessRequest` (`:118`、`"AccessLevel"` が正準)、`SourceVaultEffectiveAccessLevel` (`:123`、Min、既定 0.5)、`SourceVaultSetModelAccessProfile` (`:136`)。

### 3.4 privacy・契約・配線・API 文書の索引・ワークフロー

- `SourceVault_privacy.wl` (`Begin["`PrivacyPrivate`"]` `:198`): `SourceVaultNotePrivacy` `:48`、`SourceVaultNotePrivacyOf` `:54`、`SourceVaultEvaluationPrivacy` `:61`、`SourceVaultWithPrivacyScope` `:67`、`SourceVaultPrivateResult` `:72` (core の出口)、`SourceVaultPrivateView` `:76` (View の出口)、`SourceVaultDeclarePrivacySource` `:119`、`SourceVaultRegisterPrivacyContract` `:128`、`SourceVaultDeclareModulePrivacy` `:143`、`SourceVaultPrivacyAudit` `:152` (`"Mode" -> "Runtime" | "Source"`)、`SourceVaultPrivacyWriteReview` `:174`、`SourceVaultRegisterPrivacyProbe` `:180`、`SourceVaultPrivacyConformanceTest` `:190`。
- `SourceVault_contracts.wl` (`ContractsPrivate` `:130`): `SourceVaultRegisterFunctionContract` `:48`、`SourceVaultFunctionContract(s)` `:56/:60`、`SourceVaultEnsureInitialized` `:78`、`SourceVaultValidateCallExpression` `:89`、`SourceVaultRepairCallExpression` `:104`、`SourceVaultAuditFunctionContracts` `:123`。原則: 契約は外付けの宣言で、無い関数は素通し。登録簿に Hold 式を置かない (記号名の文字列で持つ)。
- `SourceVault_wiring.wl` (`WiringPrivate` `:232`): URI の封筒 (`Status`/`URI`/`PrivacyLevel` が必須、PL が無ければ 0.85)、`SourceVaultBindingFromURI` ほか、`SourceVaultRegisterPortAdapter`、`SourceVaultFindAdapterPath` (費用つきの経路探索)、`SourceVaultRegisterWiringWorkflow` `:174`、`SourceVaultRunWorkflow` `:178`、`SourceVaultExecuteWiringPlan` `:224`。PL は Max で伝える。
- `SourceVault_packageapi.wl` (`PackageApiPrivate` `:95`): `SourceVaultPackageApiIndexBuild` `:47`、`…Search` `:65`、`…Get` `:78` (`"View" -> metadata | summary | body | contract`)、`…Related` `:86` (Composable / AliasCanonical / UseInsteadOf / SameCapability / SameSection / RequiresNeighbor / SimilarUsage)。対象は `<pkg>_info/docs/api.md` と `api_*.md` を `## 節` / `### 記号` で割った断片 (`:18-21`)。
- `SourceVault_workflowregistry.wl` (`WorkflowRegistryPrivate` `:111`): `SourceVaultWorkflows[]` `:62`、`SourceVaultLoadWorkflow[slug]` `:66` (読み込みの前に `SourceVaultIntegrityLoadVerify`。未受け入れの版は `LoadDenied`)、`SourceVaultRunWorkflowAsync` `:75` (子プロセスで実行、結果は `output.wxf`、既定で機密ジョブとして封印、64 MB 上限)。ワークフローは `SourceVault_workflows/(testing|production|)/<slug>/` に置き、文脈は ``SourceVaultWorkflow`<Slug>` `` (`:10-25`)。

### 3.5 SourceVault_servicemanager.wl (`ServiceManagerPrivate` `:334`)

`SourceVaultStartService` `:81`、`StopService` `:86`、`RestartService` `:88`、`ServiceStatus` `:90`、`ServiceHealth` `:92`、`SendServiceCommand` `:145`、`ServiceCommandResult` `:148`、`SourceVaultServiceMain` `:155` (実装 `:2149-`)、`ServiceInteractiveLease` `:162`、`StartMCP` `:198`、`$SourceVaultServiceExtraPackages` `:329` (service が SourceVault 群の後に読むファイル名のリスト。反映には service の再起動が要る)。

### 3.6 SourceVault_provenance.wl (`ProvenancePrivate` `:240`)

`SourceVaultProvEmit` `:81`、`SourceVaultProvEntity` `:85`、`SourceVaultProvActivity` `:92`、`SourceVaultProvDerive` `:97`、`SourceVaultProvAwaitCommitted` `:101`、`SourceVaultProvKeyedDigest` `:104`、`SourceVaultProvIngestSpool` `:110`、`SourceVaultProvRegisterAdapter` `:123`、`SourceVaultProvVerifyLedger` `:126`、`SourceVaultProvResolve` `:166`、`SourceVaultProvUsability` `:172`、`SourceVaultProvServed` `:185`。

---

## 4. グラフ・リンク・類似度・索引の仕組み (この領域にあるもの)

この領域はグラフそのものではなく、その下の「書き方・指し方・回し方」である。グラフに関わる仕組みは次のとおり。

1. **イベントの読みの索引** (`core.wl:1128-1150`): `LocalState/events-index/` に EventClass ごとの索引を持ち、全件を読まずに済ませる。全件読みの実測は 45,106 件で 20 秒 (`:1129`)、冷えたキャッシュで 42,617 件が 225 秒ほど (`:1237`)、17,448 件の全件パースが 100 秒ほどで service を 300 秒占有して自滅した (`:1247-1253`)。対策は `"Since"`・EventClass の索引・パース前の部分一致の絞り込み。
2. **ポインタの再生** (`core.wl:1587`): ポインタのイベントを順に読み直せば「いまの版」が作り直せる。`active.json` が壊れても正本はイベント。
3. **来歴のグラフ** (`provenance.wl:9-11`): 台帳から graph / logical / labels / effective / usability の索引を作る。入力の役割に `Cite`・`Contains`・`Quote` があり、これは「引用・包含」の有向の辺として読める (`:93-94`)。ただし本文も URL も入らないので、内容で引くグラフではない。
4. **API 文書の関連** (`packageapi.wl:86-93`): 契約から決まる関連 (出力ポートが相手の入力に合う) と、節・別名による関連。順位は固定の重みで決定的。
5. **配線の経路探索** (`wiring.wl` の `SourceVaultFindAdapterPath`): 型の間のアダプタを費用つきでたどる。
6. **横断検索の provider** (`SourceVault.wl:307-312`、`:4708-4716`、`:4737-`): `SourceVaultRegisterSummaryProvider[name, fn]` で `SourceVaultSummaries` に行を出す口を足す。行は 2.5 の共通スキーマ。nbindex は provider `"notebookcells"` として I0 の行だけを出す (`nbindex.wl:28-29`)。
7. **MCP のデータのアダプタ** (`mcp.wl:4011-4110`): `OwnsURIQ` と `Resolve` で「この URI は自分のもの」を名乗る。URI の実体の解決は、いまのところここにだけある (`SourceVaultResolveURI` 本体には無い)。

類似度の計算・埋め込み・グラフの辺の保存は、この領域のファイルには無い (kb・searchindex・series・crosslink・knowledgegraph の側。別の調査の担当)。

---

## 5. PrivacyLevel・AccessLevel・暗号化

- **PL の値**: 0.0〜1.0。分からないときは 0.85 (`core.wl:829`、fail-closed)。0.5 がクラウドに出せるかの境。資料の行で PL が無ければ 1.0 (`SourceVault.wl:3849-3892`)。
- **伝え方** (`privacy.wl:22-37`): P1 評価の間の「透かし」で伝える (`SourceVaultNotePrivacy`)。P2 Max で伝え、分からなければ 0.85。P3 View は赤枠とバッジ。P4 静的な監査と動的な適合試験。P5 新しい公開関数は必ずレビュー済み一覧に載せる (載っていなければ監査 FAIL → コミット拒否)。
- **契約** (`privacy.wl:128`): 公開関数ごとに `Class` (Private / Public / Internal) と `Exit` (View / Result / Head / None)、`Sources` を登録する。私的なストアに届くのに Public / Internal と宣言するなら `"NoDataFlow"` に理由が要る。手本は `slideproject.wl:1324-1340` (Private・Internal・Public の 3 群をまとめて登録)。
- **レビュー済み一覧**: `SourceVault_info/privacy/privacy_reviewed.m` (`<|"SourceVault_xxx.wl" -> {"名前", ..}, ..|>`、`privacy.wl:873`)。関門は `test codes/SourceVault_privacy_gate.wls` (検査 1 = 一覧に無い公開記号、検査 2 = 私的ストアに届く公開関数の宣言。`:1-22`)。
- **スナップショットの PL** (`core.wl:831-899`): 本体は変えず、脇の記録 `snapshot-privacy/` に持つ。書き込みは `NBAccess`NBSetSnapshotPrivacyLevel` 経由だけ。
- **保存時の暗号化** (`SourceVault_atrest.wl`、core からは弱結合 `core.wl:607-633`): 暗号化するときは同じ名前に `.sve` が付く。blob は `"ThesisBlob"` のように暗号化しない分類を `openblobs/` に分ける (`core.wl:1275`)。
- **アクセスレベル別の索引の実例** (`nbindex.wl:8-32`): 段を分ける。I0 = スキーマの段 (平文、`LocalState/nbindex/i0.json`、鍵なし、ノートブックから作り直せる)。I3 = 中身の段 (`PrivateVault/nbindex/shards/*.sve` と `segments/*.sve`、公開鍵で暗号化)。行の PL はノートブックの宣言で決まる (公開可 0.4 / 宣言なし 0.5 / Private 1.0)。0.95 未満は I0 だけ、0.95 以上はセキュリティキーで I3 を復号してメモリの中で引く (`:19-21`、`:98`)。復号した索引は「開いた評価の中だけ・使わない 60 秒・最長 10 分」(`:21`、`:99`)。Dynamic・既定の Button・裏のタスク・service・MCP からは I3 を引けない (`:22`)。検索語は記録しない (`:30`)。
- **主体** (`core.wl:79-105`): `$SourceVaultPrincipal`。束縛が無ければ Model 扱い。service のフックは `iSMServicePrincipal[]` を束ねて走る (`servicemanager.wl:2086-2088`)。
- **MCP** (`mcp.wl:118-136`、`:4420`): 実効のアクセスレベルは Min、既定 0.5。本文は grant が要る (`RequireGrantFor`)。`fs_read` は PL >= 0.5・`*_private`・秘密らしいファイルを拒む。
- **コードの PL**: 行頭の `(* :CodePrivacyLevel: x *)` を先頭 4 KB の中に置く (`mcp.wl:3338/3355`)。直下で刻印があるのは `SourceVault_course_private.wl:3` (0.1) だけ。ほかは刻印なし = 0.0 = GitHub に出る。

---

## 6. the KG に再利用できる部品

### 6.1 新しいサブモジュール SourceVault_xxx.wl の雛形

最新の実例は `SourceVault_slideproject.wl` (2026-12-25) と `SourceVault_knowledgegraph.wl`。

```wl
(* ::Package:: *)

(* SourceVault_xxx.wl -- <one-line purpose> (<design doc>, <date>)
   GENERATED from test codes/_xxx_drafts/..._draft_*.wl by build.py   <- ASCII + \:XXXX のとき
   service-loadable: FrontEnd / Notebook / NBAccess 非依存 (core の層のとき)
   保存: <どこに何を>。privacy: <どの出口を通すか> *)

BeginPackage["SourceVault`"];              (* NBAccess の記号を直接使うなら {"NBAccess`"} を足す *)

SourceVaultXxxFoo::usage = "SourceVaultXxxFoo[..] は ..";      (* 1 記号 1 つの文字列。戻り値とオプションまで書く *)
$SourceVaultXxxRoot::usage = "... Automatic = ...。テストでは隔離ディレクトリを与える";

Begin["`XxxPrivate`"];                     (* 専用の Private 文脈。共有の `Private` は使わない *)

If[! ValueQ[SourceVault`$SourceVaultXxxRoot], SourceVault`$SourceVaultXxxRoot = Automatic];   (* 再読込で上書きしない *)

SetAttributes[iXDef, HoldFirst];
iXDef[f_] := Length[DownValues[f]] > 0;    (* 他のサブファイルは定義を確かめてから完全修飾で呼ぶ *)

(* ... 実装 ... *)

iXRegisterPrivacyContracts[] := If[iXDef[SourceVault`SourceVaultRegisterPrivacyContract], ...];
iXRegisterPrivacyContracts[];

End[];
EndPackage[];
```

決まりと根拠:

| 項目 | 決まり | 根拠 |
|---|---|---|
| 文脈 | `BeginPackage["SourceVault`"]`。NBAccess を直接使うものだけ `{"NBAccess`"}` | `core.wl:41`、`knowledgegraph.wl:42`、`slideproject.wl:31`、`nbindex.wl:34`、`atrest.wl:38` |
| Private 文脈 | ``Begin["`XxxPrivate`"]`` の専用の名前。古い `Begin["`Private`"]` の共有 (mining・oopsseed・todo・knowledgehome・routine・maildb など) はまねない | `core.wl:36-38`・`contracts.wl:33-35` (「private helper は専用文脈に置き隔離する」)、`slideproject.wl:64`、`knowledgegraph.wl:117` |
| usage | 公開記号ごとに 1 つ。戻り値のキーとオプションを書く | `slideproject.wl:33-62`、`nbindex.wl:36-90` |
| 設定の変数 | `If[! ValueQ[..], .. = Automatic]`。root は「Automatic = 既定。テストでは隔離ディレクトリ」 | `slideproject.wl:67-81`、`knowledgegraph.wl:119-121` |
| 他のファイルを呼ぶ | `Length[DownValues[SourceVault`Sym]] > 0` で確かめてから完全修飾 | `slideproject.wl:87`、`knowledgegraph.wl:159-160`、`nbindex.wl:113-114` |
| 出口 | core は `SourceVaultPrivateResult`、View は `SourceVaultPrivateView` を通す | `slideproject.wl:97-98` |
| privacy 契約 | ファイルの末尾でまとめて登録 | `slideproject.wl:1324-1340`、`knowledgegraph.wl:3170` |
| 文字コード | 2026-11 以降の新しいモジュールは純 ASCII (日本語は `\:xxxx`)。UTF-8 の下書きから `build.py` / `to_ascii_wl.py` で作る。UTF-8 のままの古いファイル (core・mcp・servicemanager など) は `Block[{$CharacterEncoding = "UTF-8"}, Get[..]]` で読む | `slideproject.wl:3-5`、`test codes/_slideproject_drafts/build.py`、`SourceVault.wl:16643` (EndPackage の後の追記部分は「all-ASCII (rule 30 / trap #11)」)、`core.wl` の冒頭 |
| CodePrivacyLevel | 公開するコードは刻印なし。非公開にするなら 1 行目付近に `(* :CodePrivacyLevel: 0.1 *)` を置き、ファイル名を `_private` にする | `course_private.wl:3-12`、`course.wl:9118-9123` |
| 読み込みの並び | `SourceVault.wl:16751-16819` のリストに、依存の理由を日付つきのコメントで書いてファイル名を足す | 例 `SourceVault.wl:16792`、`:16814` |
| service で使う | `servicemanager.wl:2518-2525` (manifest の `"Packages"`) と `:2543-2606` (`run.wls` の本文) の両方に足す。または自分のロード時に `$SourceVaultServiceExtraPackages` に足す | `servicemanager.wl:329`、`:2607-2613` |

**the KG を足す位置の案**: いまの並びは `… kb → talkqa → oopsseed → knowledgegraph → mailstructure → mailbrowse → crosslink → … → mcp → llmlog → workflowregistry → workflowcatalog → course → issues → provenance → integrity → integrityview → series → seriesview`。the KG の core は、材料 (knowledgegraph・mailstructure・oopsseed・crosslink・nbindex・papernb・slideproject) と mcp・provenance の後、つまり `integrity` の後に置く。ロード時に MCP のアダプタを登録するなら mcp の後でなければならない (llmlog が同じ理由で mcp の後。`servicemanager.wl:2580-2581`)。View は別のファイルにして末尾 (`seriesview` の後) に置き、「FE 専用 (service の読込一覧には入れない)」と書く (`integrityview`・`seriesview` と同じ型。`SourceVault.wl:16814`)。

### 6.2 保管先の選び方

| 置くもの | 置き場 | 形式 | 手本 |
|---|---|---|---|
| 作り直せない正本 (所有者が足した辺・タグ・要約・超辺) | CoreRoot (PrivateVault)。追記イベントか、スナップショット + ポインタ | JSON | `core.wl:1069`、`:692`、`:1560` |
| ほかの PC でも要る、作るのが高い派生物 | PrivateVault の専用フォルダ | JSON (暗号化するなら `.sve`) | `knowledgegraph.wl:156-173` (`<CoreRoot>/knowledgegraph/graphs`)、`kb.wl:212-219`、`nbindex.wl:13-15` |
| この PC で作り直せる索引・キャッシュ | LocalState の専用フォルダ | JSON。読み直しを省くための小さな表は WXF | `nbindex.wl:10`・`:121`、`slideproject.wl:24-26` (index.json + seen.wxf)、`provenance.wl:17` (usability.wxf) |
| 非公開のノートの題名を含む一覧 | LocalState (Dropbox に置かない) | JSON | `slideproject.wl:24-26` |
| 毎回変わる状態 (心拍・現在地) | LocalState。Dropbox へは間引いた写しだけ | JSON | `servicemanager.wl:2215` (`$SourceVaultHeartbeatSyncSeconds`) |
| 記録の流れ (多くのカーネルが書く) | spool に 1 行追記 → service が単一の書き手 | JSONL | `provenance.wl:15-21`、`:44-48` |

小さいファイルを増やさない工夫として既にあるもの: 日付のフォルダで切る (`core.wl:1062`)、月ごとの JSONL (`provenance.wl:112`)、断片を区画にまとめる (`nbindex.wl:14-15`、`:59-63`)、処理済みを日数で片づける (`servicemanager.wl:2090-2094`。37,779 件・212 MB たまって Dropbox が 1 件ずつ同期していた)、rollup (`SourceVaultRollupReferenceEvents`、`servicemanager.wl:2274`)。

JSON の読み書きの決まり: 書くのは `ExportByteArray[.., "RawJSON", "Compact" -> True]` → `ByteArrayToString[.., "UTF-8"]` (`core.wl:392`。`ExportString` は二重に encode する)。読むのは毎回新しい stream で、読んだ長さを `FileByteCount` と照らす (`core.wl:349`、`nbindex.wl:124-133`)。保存は一時ファイル → 改名、Dropbox の一時的な握りに備えて数回やり直す (`slideproject.wl:144-152`)。壊れた索引は `.broken-<日時>` に退避して作り直す (`slideproject.wl:155-173`)。復号した断片は JSON として読み、式として評価しない (`nbindex.wl:23`、`core.wl:1140`)。

### 6.3 URI にノード ID を乗せる案

いまある指し方と、足りないもの:

| 指したいもの | いまの指し方 | 予約の中か |
|---|---|---|
| 論文・資料 | `sv://snapshot/sha256/<hex>`、SourceId `src-…`、`sv://object/eagle-<id>` | 中 |
| 翻訳ノート・計算ノート | `sv://computenb/…`、`cnb-…` | 外 |
| ノートブックのセル | `sv://nbcell/<CellUUID>` (暗号化したセルだけ) | 外 |
| ノートブックそのもの | `sln-…` (スライドのノートだけ)、パスの鍵 `"$onWork/…"` | URI なし |
| スライド 1 枚 | なし (`sv://slidetalk/…` は発表の単位) | URI なし |
| 発表用 KG のグラフ | `sv://kg/<graphId>` (来歴の LogicalRef として 1 か所) | 外 |
| 発表用 KG のノード | グラフの中の ID、`bg:<slug>` | URI なし |
| メール | `sv://mail/<RecordId>`、`sv://record/<recordId>` (maildb) | 外 / 中 |
| メールのパラグラフ | `svmailpara:…` | URI なし |
| oops のメッセージ | `sv://mail/<Counter 整数>` (一般メールと同じ namespace に混ざる) | 外 |
| oops のトピック | `svtopic:kh:*` ほか | URI なし |
| 辺・超辺・引用 | なし | `relation`・`group`・`citation` が予約済みで未使用 |

案 (どちらも `mcp.wl:401-406` の表が要):

- **案 A (予約の中だけで済ませる)**: ノードは `sv://object/<kind>-<id>` (例 `kgn-…`、`nb-…`、`slide-…`、`mailpara-…`、`oops-…`)。辺は `sv://relation/<id>`、ノードの集合 (超辺) は `sv://group/<kind>/<id>`、引用は `sv://citation/<id>`。`mcp.wl` を変えずに `SourceVaultBuildURI` / `SourceVaultCanonicalURI` が通る。既存の「予約の外」の URI は、the KG に入れるときに対応表で `object` に写す。
- **案 B (namespace を足す)**: `mail`・`nbcell`・`computenb`・`kg` などを `$SourceVaultURINamespaces` と `iSVURIArity` に足して、既存の文字列をそのまま正規にする。`kb` は segment が 2 つなので arity 2。`mail` の 2 系統 (RecordId と Counter) は namespace を分ける必要がある。変えるのは `mcp.wl` の定数 2 つだが、service も同じファイルを読むので再起動が要る。

どちらでも、the KG がノードや辺の端点として URI を保存する前に `SourceVaultCanonicalURI` を通す決まり (`mcp.wl:389-390`) は守る。ID に `/` を含む可能性があるもの (パスの鍵など) は percent-encoding で 1 segment にする (`mcp.wl:408-412`)。URI の実体の解決は MCP のデータのアダプタの `OwnsURIQ` / `Resolve` に書く (`mcp.wl:4027-4028` ほか)。

### 6.4 service カーネルで定期的に動かす仕事

登録の API は無い (`RegisterServiceHook` の類は直下の `SourceVault*.wl` で 0 件)。`SourceVaultServiceMain` のループ (`servicemanager.wl:2229-`) に 1 段を手で書く。型:

```wl
If[! leased && Length[DownValues[SourceVault`SourceVaultXxxServiceTick]] > 0 &&
   (AbsoluteTime[] - lastXxxAbs) > 600,
  xr = iSMSafeHook[SourceVault`SourceVaultXxxServiceTick["BudgetSeconds" -> 20], 40,
    <|"Status" -> "TimedOut"|>, <|"Status" -> "Error"|>];
  lastXxxAbs = AbsoluteTime[];
  (* 実行・失敗のときだけ iServiceLog *)];
```

- `iSMSafeHook` (`servicemanager.wl:2084-2088`) は `CheckAbort` + `TimeConstrained` + `Check` + service の主体の束縛。`TimeConstrained` だけだと割り込めない区間を抜けてから Abort が出て、ループごと落ちた (2026-07-22、`:2073-2078`)。
- 既にある段と上限: WebJobPump 20 秒 (`:2262`)、RollupReferenceEvents 30 (`:2274`)、DiagnosticsIngestSpool 30 (`:2293`)、IntegrityServiceTick 予算 20・上限 40 (`:2304`)、CaneAnomalyScheduleTick 300 (`:2341`)、TurnWiki (`:2384`)、HeadlessDispatch (`:2410`)、MailStructServiceTick 180 (`:1687`)、IssueForwardOutbox 30 (`:2495`)。
- 仕事の側の決まり: 予算つきにして途中で止まり、次の回に続きをやる (`"BudgetSeconds"`、`provenance.wl:61-62`、`nbindex.wl:42`)。初回は 1 周期遅らせる (`servicemanager.wl:2197-2210`。起動直後の長い仕事で心拍が止まり、パレットが「MCP 停止中」になった)。対話の lease の間は見送る (`:2244-2248`)。MCP の要求の中で索引を作らない (`:2192`)。長い実行体はサブカーネルへ (`:2256-2260`)。
- service が読むファイルは限られる (`servicemanager.wl:2518-2525`): NBAccess_crypto・core・crypto・atrest・lexical・searchindex・kb・diagnostics・issues・anomaly・slidedeck・servicemanager・webingest・webguard・contracts・packageapi・mcp・llmlog・ownerkey・autotrigger・provenance・integrity・mining・ClaudeOrchestrator_turnwiki。**knowledgegraph・nbindex・papernb・slideproject・mailstructure・oopsseed・crosslink・todo・series は入っていない**。the KG の索引作りを service に置くなら、the KG の core は「FE・Notebook・NBAccess に依らない」ように書き (`knowledgegraph.wl:30-35` と同じ制約)、材料のファイルも service から読めるかを 1 つずつ確かめる必要がある。
- 命令で呼ぶ道もある: `SourceVaultSendServiceCommand` (`:145`) → `iDispatchServiceCommand` の `Switch` (`:1917-`、Search・SlideDeckLookup・MCP など)。これも手で 1 つ足す形。

**FE のカーネルでやってはいけないこと** (コードのコメントで確かめた範囲):

- 全件読み (`SourceVaultTransactionLog` を絞らずに呼ぶ。`core.wl:1237`、`:1247-1253`)。
- tick から使用中の stream を閉じる (カーネルが落ちた。2026-11-02、`core.wl:521-532`。`"MinAgeSeconds"` が必須)。
- フォルダ全体の最初の走査を、FE のセルの評価に長い予算で入れる (`nbindex.wl:43`)。
- View を作る評価の中で読む・計算する (`nbindex.wl:31-32` は「View を作る評価は何も読まない」)。
- 正準の診断ログを直接書く (service だけが書き手。ほかは spool へ。`servicemanager.wl:2163`)。

### 6.5 試験の雛形と走らせ方

冒頭の決まり (番をするのは `test codes/test_spool_isolation_scan_test.wls` の S1〜S11。説明は `:1-22`):

```wl
(* run (from MyPackages): "C:\Program Files\Wolfram Research\Wolfram\15.0\wolfram.exe" -noinit -noprompt -script "test codes\SourceVault_xxx_test.wls" *)
(* Synthetic data only. Temp roots only; no network, no FE, no LLM, no real store. *)
$HistoryLength = 0; $pass = 0; $fail = 0; $failed = {};
tChk[label_, cond_] := If[TrueQ[cond], $pass++; Print["PASS  " <> label],
  $fail++; AppendTo[$failed, label]; Print["FAIL  " <> label]];
If[! TrueQ[$Notebooks],
  Module[{t = FileNameJoin[{$TemporaryDirectory, "svtest_roots_" <> StringReplace[CreateUUID[], "-" -> ""]}], mk},
    mk[p_] := (Quiet @ CreateDirectory[p, CreateIntermediateDirectories -> True]; p);
    SourceVault`$SourceVaultCoreRoot = mk[FileNameJoin[{t, "core"}]];
    SourceVault`$SourceVaultRoots = <|"PrivateVault" -> mk[FileNameJoin[{t, "pv"}]],
      "LocalState" -> mk[FileNameJoin[{t, "ls"}]], "Tmp" -> mk[FileNameJoin[{t, "t"}]]|>];
  SourceVault`$SourceVaultProvSpoolRoot = FileNameJoin[{$TemporaryDirectory, "svtest_spool"}]];
(* ここから必要なサブファイルだけを Get。モジュール専用の root ($SourceVaultXxxRoot) も読み込みの前に差し替える *)
...
Print["RESULT  ", $pass, " passed, ", $fail, " failed"]; Exit[If[$fail === 0, 0, 1]];
```

- 一時の root のブロックの実例: `test codes/SourceVault_acceptance_tests.wls:11-19` (同じ形を使う試験は 74 本)。
- root と spool は **最初の読み込みの前**に置く。読み込みの後の `SourceVaultSetRoot` では遅い (`test_spool_isolation_scan_test.wls:1-22`、`SourceVault.wl:1569-1570`)。
- サブファイルだけを読む型: `SourceVault_knowledgegraph_test.wls:11-16` (`$SourceVaultKGRoot` を一時フォルダへ)、`slideproject_test.wls:10-14` (NBAccess.wl だけ Get、`$SourceVaultSlideProjectRoot` と `Roots` を差し替え)、`SourceVault_taskdates_test.wls:23-33`。
- 読み込みで警告が出ないことを最初に確かめる (`slideproject_test.wls:15-17` の「T0 loads without a message」)、最後にも確かめる (「Z no unexpected message」)。
- private の関数は `Symbol["SourceVault`XxxPrivate`" <> name]` で取り、外へ出る関数 (URL を開く・資料を解決する) は差し替える (`slideproject_test.wls:19-28`)。
- 日本語を含む試験は UTF-8 の下書き (`_test_src.wls` や `_xxx_drafts/`) から ASCII の双子を作る。`-script` はこの機ではファイルをシステムのコードページ (ShiftJIS) で読む (`SourceVault_knowledgegraph_test.wls:1-3`、`test_spool_isolation_scan_test.wls:92-93`)。
- FE を使う試験は `wolframscript -file "test codes/…_fe_test.wls"` (`wolfram -noinit -script` では `UsingFrontEnd` が止まる。`SourceVault_integrityview_fe_test.wls:1-10`)。所有者の init が読まれるので、一時の root を置いてから SourceVault のファイルを読み直す。
- カーネルは同時に 2 つまで (席の数。文書 14 の `:540`)。

回帰の一式:

- 道具は `test codes/_llmdefense_handoff_20261114/` (文書 14 の 5.1 節、`14_引き継ぎ_…_20261114.md:515-533`)。
- `bash regress.sh <出力の絶対パス> $(cat regress_names.txt)`。`regress_names.txt` は FE を使わない 44 本 (空白区切りの 1 行)。`regress.sh` は 1 本ずつ `wolfram.exe -noinit -noprompt -script "test codes/$t"` で流し、`^ *(PASS|ok) ` と `^ *(FAIL|NG|ng) ` の行数、`^(RESULT|PASSED:|FAILED:|ALL PASS|Summary|passed:|failed:)` の要約行を 1 行にまとめる。
- FE と privacy は `bash after_fe_privacy.sh <出力の絶対パス>` (隠れた FE の試験 5 本、`SourceVault_privacy_test.wls`、`SourceVault_privacy_conformance_test.wls`、`SourceVault_privacy_gate.wls`)。
- 構文は `syntax_check.wls`。
- 新しい試験を回帰に入れる手順: (1) 名前に `test` を入れて `test codes/` に置く (走査の対象は名前に test / smoke / repro を含むもの。`test_spool_isolation_scan_test.wls:34-36`)、(2) 冒頭に run の行、(3) root と spool のブロックを読み込みの前に、(4) `PASS  ` / `FAIL  ` の行と `RESULT  n passed, m failed` の行を出す (`regress.sh` が数えられる形)、(5) `regress_names.txt` に名前を足す、(6) 公開関数を足したら privacy の契約 → 適合試験の probe → `SourceVaultPrivacyWriteReview[]` → 関門、(7) `test_spool_isolation_scan_test.wls` を流して S1〜S11 が通ることを見る。

### 6.6 文書の書き方

- **API 文書**: `SourceVault_info/docs/api_<サブファイル名>.md` を 1 サブファイルに 1 本 (68 本ほど)。形は `## 節` → `### 記号[引数] → 戻り値の型` → 説明 → `Options:` → `戻り値:`。変数は `### $Var` に「型:」「初期値:」。この見出しの形は `packageapi` の断片化が頼っている (`packageapi.wl:18-21`、`:125-130`) ので崩さない。冒頭に YAML の `---` を置かない (全部の文書が見出しか本文で始まる)。`api_slideproject.md` は H1 の題と 3 段落の前置き (位置づけ・使い方の入口・考え方) の後に節が続く。`api_core.md` は `## Root 解決` から直に始まる。
- **使い方の例**: `SourceVault_info/docs/examples/` に、読み物の `*_example.md` (基本 → 応用、出力例つき、冒頭に「0. 実運用シナリオ」) と、走らせる `NN_名前.wl` (UTF-8、先頭にコメントの説明、`$dropbox`・`$packageDirectory` は init の定義を使い再定義しない)。一覧は `examples/README.md`。
- **設計文書**: `SourceVault_info/design/` に `sourcevault_<主題>_spec_v<主>_<副>.md`。LLM 防御の一連は `design/LLM防御サーベイとリスク評価_20261108/` に通し番号つきで `NN_<題名>_<yyyymmdd>.md`:
  - 01 LLM防御サーベイ (pdf)、02 リスク評価 v1.2 / v1.3 (pdf)、03 SystemDoctor拡張仕様 v0.4 (pdf)、04 定型業務の自動検出・自動化仕様 v0.4 (pdf)
  - 05 批判的レビューと改訂提案、06 レビュー対応表、07 実装前提の批判的レビュー、08 レビュー対応表_07
  - 09 A-2 LMStudio設定手順、10 A-3 allowlist 導出結果
  - 11 ローカルLLMの外部アクセス_情報フロー設計、12 仕様の見直し_受け入れて検証する安全設計
  - 13 YubiKeyによる所有者認証と鍵保護、14 引き継ぎ_LLM防御の残りの作業
  - 15 メール起点の作業項目と提案タスク_04の追補と最初の増分、16 ノートブックのセル暗号化とアクセスレベル別の索引_実現可能性と仕様
  - 次の番号は **17**。H1 は「17. …」の形 (11 の H1 が「11. ローカル LLM の外部アクセス: …」)。
  - the KG がこの一連に入るのか、`design/` の直下の `sourcevault_…_spec_v0_1.md` の形にするのかは所有者が決めること。発表用 KG の仕様は `SlideWorkflow_info/design/slide_knowledge_graph_spec_v0_1.md` にある。

---

## 7. 欠けているもの (the KG から見て)

1. **ノードを指す統一の URI が無い**。ノートブックそのもの・スライド 1 枚・発表用 KG のノード・メールのパラグラフ・oops のトピックには `sv://` の URI が無い。メール・計算ノート・セル・KB の断片は予約の外の namespace で、`SourceVaultCanonicalURI` を通すと `Missing["NotResolved"]` になる (`mcp.wl:493-499`)。
2. **`sv://mail/` の ID が 2 系統** (RecordId と oops の Counter の整数) で、同じ namespace にぶつかりうる。
3. **`SourceVaultResolveURI` は構文の正規化だけ** (`mcp.wl:392`、`:507-508`)。URI から実体・種類・PL・持ち主のアダプタを引く共通の入口が無い。`SourceVaultResolveReference` は資料 (snapshot・SourceId・URL) だけ。
4. **namespace を足す登録の API が無い** (定数の表を直す形)。
5. **辺・超辺・引用の保管が無い**。`relation`・`group`・`citation` は予約だけで、書いている所は 0 件。双方向の引用の逆引きの索引も、この領域には無い。
6. **イベントの中身で引く索引は EventClass だけ** (`core.wl:1128-1150`)。「このノードに触れたイベント」を引く索引は無い。
7. **service の定期の仕事の登録簿が無い**。足すたびに `servicemanager.wl` を直し、manifest が変わる (8 節)。
8. **service が読めないファイルが多い**。the KG の材料 (knowledgegraph・nbindex・papernb・slideproject・mailstructure・oopsseed・crosslink・series) は service の一覧に無い。メールの関数は `localInit.wl` が読む SourceVault 全体から来る (`servicemanager.wl:1669`)。
9. **アクセスレベル別に索引を分ける仕組みは nbindex に 1 つあるだけ** (I0 / I3 の 2 段)。段の数を増やす・グラフやキャッシュを段ごとに持つための共通の部品は無い。
10. **「現在地」(開いているノートブックの集合と時刻) を記録する部品は、この領域には無い**。FE の状態を service に渡す道は spool か命令キューになる。
11. **回帰の一覧が 1 か所にまとまっていない**。`regress_names.txt` は 2026-11-14 時点の 44 本で、文書 14 は 12-22〜23 に 102〜104 本を流したと書くが、その一覧の置き場は見つけていない。`SourceVault_knowledgegraph_test.wls` と `slideproject_test.wls` は要約の行の形が `regress.sh` の正規表現に合わない (`==== pass: …` / `pass N  fail M`)。
12. **`SourceVault_slideproject.wl` が `privacy_reviewed.m` に載っていない** (grep 0 件)。契約の登録はあるが、レビュー済み一覧の更新 (`SourceVaultPrivacyWriteReview[]`) が済んでいないと見える。関門を流すと検査 1 で止まる見込み (流してはいない)。

---

## 8. 罠 (実装のときに踏みやすいもの)

1. **試験が所有者の本物の置き場に書く**。`$SourceVaultRoots` は既に値があれば保たれ、無ければ本物を解決する。root と spool の差し替えは最初の読み込みの前に置く。モジュール専用の root (`$SourceVaultKGRoot` など) も同じ。読み込みの後に `SourceVaultSetRoot` で切り替える試験では `$SourceVaultCoreRoot` を固定しない (文書 14 の 4.2 (a)。固定すると前のイベントを拾う)。
2. **`-script` は ShiftJIS で読む**。日本語をそのまま書いた `.wls` / `.wl` は化ける。ASCII + `\:xxxx` にするか、1 行の包み (`$CharacterEncoding = "UTF-8"; Get[file]`) で読む。日本語の語で Grep して 0 件でも、`\:xxxx` で書かれているだけのことがある。
3. **共有の `Private` 文脈に関数を足すと名前がぶつかる**。専用の `XxxPrivate` にする。反対に、別のファイルの private を完全修飾で書くと、文脈を間違えたとき空の記号ができるだけで警告が出ない (所有者のメモ: `iSVResolvePath` は ``SourceVault` ``、`iSVLooksLikeLLMError` は ``SourceVault`Private` ``)。
4. **公開関数を足すと privacy の関門で止まる**。契約の登録・適合試験の probe・`SourceVaultPrivacyWriteReview[]` までが 1 組。
5. **全件読み**。`SourceVaultTransactionLog` を絞らずに呼ぶと数十秒〜数分かかり、service では自滅につながった。`SourceVaultResolveReference` も全件を見る道では 200 行で 172 秒になった。the KG の View で 1 行ごとに解決を呼ばない。
6. **イベントの日付のフォルダは `$TimeZone` の日付** (`core.wl:1116-1118`)。UTC の日付で探すとずれる。taint・anomaly・knowledgehome・routine の private な ULID は、JST の機では 18 時間進んでいる (`core.wl:72-76` の usage の注記)。ULID の時刻の順で別のファイルの ID と並べない。
7. **`ExportString[.., "RawJSON"]` は二重に encode する** (`core.wl:392`)。JSON を読み直して書き直すと `1.0e2` が整数に戻る (`provenance.wl:25-26`)。digest を取るものは原文を保つ。
8. **stream を tick から閉じるとカーネルが落ちる** (`core.wl:521-532`)。開いたままの stream は Dropbox の競合コピーの元になるので、読み書きは毎回開いて閉じる。
9. **Dropbox に小さいファイルを大量に置くと同期が詰まる** (`servicemanager.wl:2090-2094`)。1 辺 1 ファイル・1 ノード 1 ファイルにしない。競合コピーのような名前のファイルは読まない (`nbindex.wl:23-24`)。
10. **LocalState は環境によって他のプロセスから見えないことがあった** (`kb.wl:213-214`、2026-08-23 の実測)。別プロセス (service・MCP・サンドボックスの中の CLI) が読むものを LocalState だけに置くと届かないことがある。
11. **service の読込一覧を変えると manifest が変わる**。manifest は内容のハッシュで監視されていて (`servicemanager.wl:2530-2531`)、変えると SystemDoctor の Instructions が基準の受け入れ待ちになる。再起動も要る (`$SourceVaultServiceExtraPackages` も同じ。`:329`)。
12. **service のフックに `TimeConstrained` だけを使う**と、割り込めない区間の後の Abort でループが落ちる。必ず `iSMSafeHook`。起動直後に長い仕事を走らせない。
13. **service では `DownValues` の判定で黙って飛ばされる**。ファイルが読込一覧に無いと、フックは毎回何もせずに通る (anomaly が実際にそうなっていた。`servicemanager.wl:2560-2562`)。足したら実行の記録で確かめる。
14. **予約の外の URI を正規化に通すと Missing になる**。the KG が既存の `sv://mail/…` などをそのままキーにすると、決まり (保存前に正規化) と両立しない。先に 6.3 の案を決める。
15. **スナップショットの digest と来歴の BlobId は別物** (`provenance.wl:75-78`)。`SourceVaultSnapshotDigest` (CanonVersion 0) の hex と `SourceVaultProvBlobId` (CanonVersion 1) の hex は一致しないので、同じキーとして使わない。blob (`SourceVaultCommitBlob`) の hex は CanonVersion 1 の Bytes と一致する。
16. **スナップショットは変えられない**。PL を上げたいときは脇の記録を変える。中身を直したいときは新しいスナップショットを作ってポインタか別名を張り替える。同じ別名に別の Ref を割り当てると NameCollision。
17. **生成物を直接直すと下書きとずれる**。`SourceVault_slideproject.wl` と一部の試験は生成物 (冒頭に GENERATED の注記)。下書きを直して `python -I build.py`。
18. **ワークフローは受け入れまで読み込めない** (`workflowregistry.wl:71-73`)。the KG の処理をワークフローとして書くと、PC ごと・版ごとの受け入れが要る。
19. **コードにも個人の情報を書かない**。刻印の無いファイルと `docs/` は GitHub に出る。試験は作り物のデータだけ (`SourceVault_taskdates_test.wls:8`)。

---

## 9. 未確認の点

- `SourceVault_core.wl` の GC 系 (`:297-309`) と `SourceVaultCheckVaultConsistency` の中身。
- `SourceVault_contracts.wl`・`SourceVault_wiring.wl`・`SourceVault_workflowregistry.wl`・`SourceVault_packageapi.wl` の実装の本文 (usage とヘッダだけ読んだ)。
- `SourceVault_provenance.wl` の索引 (graph / logical / labels / effective) のスキーマと、`SourceVaultProvResolve` の戻り値。
- MCP の組み込みツール 1 つ 1 つの `inputSchema` と、`SourceVaultMCPCallTool` の中での主体の束縛の詳細 (`mcp.wl:4636-`)。
- コミットの関所 (github.wl / claudecode.wl) が privacy の監査をどう呼ぶか。この 2 つのファイルに `PrivacyAudit` の呼び出しは 0 件で、関門は試験 (`SourceVault_privacy_gate.wls`) として流す形に見える。
- 12-22〜23 の回帰 102〜104 本の一覧の置き場。
- `SourceVault_eagle.wl` がどこから読まれるか (`SourceVault.wl` の一覧に無い。`ResoniteRealtime_docboard.wl:1281` 以外は見ていない)。
- 実データの規模 (イベントの件数・グラフの数・索引の大きさ)。保管先を開いていないので、コードのコメントにある実測値だけを書いた。
- `SourceVault_slideproject.wl` が関門で実際に止まるか (カーネルを起動していないので流していない)。
- Wolfram 15.0 の `-script` の文字コードの扱いは、試験のコメントの記述による (自分では確かめていない)。
