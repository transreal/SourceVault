## Root 解決

### $SourceVaultCoreRoot
型: String | Automatic, 初期値: 未設定 (Automatic)
core storage の root directory override。未設定の場合 `SourceVault`$SourceVaultRoots["PrivateVault"]` を使う。どちらも未解決なら core API は fail-closed する。

### $SourceVaultInjectedRoots
型: Association | (未設定)
service kernel 起動時に `run.wls` から注入される root snapshot。main kernel では通常未設定。設定時は root 解決で最優先される (start-time snapshot)。

### $SourceVaultInjectedRootHash
型: String | (未設定)
注入された root 構成の hash。health check で main kernel と比較する。

### SourceVaultCoreRoot[] → String | Failure
core storage root の絶対パスを返す (ディレクトリが無ければ作成する)。解決できなければ `Failure["SourceVaultCoreRootUnresolved", ...]`。

### SourceVaultRootAssociation[] → Association
現在有効な root 解決結果を返す。`$SourceVaultInjectedRoots` (service kernel) を最優先し、次に `SourceVault`$SourceVaultRoots` (main kernel) を読む。両方未設定なら `<||>`。

### SourceVaultResolveRoots[] → Association
`SourceVaultRootAssociation[]` の別名。

### SourceVaultRoot[key] → String | Missing
root key (`"PrivateVault"` / `"Tmp"` / `"LocalState"` 等) のパスを返す。未解決なら `Missing["NotResolved", key]`。

### SourceVaultSetRoot[key, path] → String
root 設定を変更し (`SourceVault`$SourceVaultRoots` を更新) `path` を返す。設定変更のみで既存データの移動は行わない (移行は別 migration command を使う)。service kernel では restart まで反映されない。

### SourceVaultRootConfigHash[] → String
現在の root 構成の SHA256 hex を返す。main kernel と service kernel の root 一致検証に使う。root が空なら `""`。

### SourceVaultStorageDir[class] → String | Failure
storage class の絶対パスを返す。
`class` の値: `"Raw"` (pv/raw/by-hash) / `"Meta"` (pv/raw/meta) / `"Parsed"` (pv/parsed) / `"Attachments"` (pv/attachments) / `"Compiled"` (pv/compiled/public) / `"LocalState"` (`SourceVaultRoot["LocalState"]`。未解決なら `Missing`)。
`"LocalState"` 以外で PrivateVault が未解決なら `Failure["SourceVaultRootUnresolved", ...]`、不明な class は `Failure["SourceVaultUnknownStorageClass", ...]`。

## Machine / ID

### SourceVaultMachineTag[] → String
この機の正準 MachineTag を返す。`$MachineName` の英数字・`-`・`_` 以外の文字 (連続はまとめて) を `-` に置換したもので、大小文字は保持する。診断 spool・正準診断ログ・issues の inbox/outbox・Writer 刻印はすべてこの表記を使う。
### SourceVaultMachineTag[name] → String
与えた名前を同じ規則で正規化する (純関数)。

### SourceVaultULID[] → String
ULID (48 bit の UNIX ミリ秒 + 80 bit の乱数を Crockford base32 で 26 文字、辞書順 = 時刻順。同一ミリ秒内の単調性は保証しない) を返す。来歴台帳の EntityId (`"ent-" <> ULID`) / ActivityId (`"act-" <> ULID`) / EventId の採番はこれに統一する。時刻は `UnixTime[]` 基準 (正しい UTC ミリ秒)。他モジュールの private 実装 (iTaintULID / iAnomULID / iKHULID / iSVRtnULID) は同じ形式だが JST 機では時刻が 18 時間進んでいる。

## Principal (主体)

### $SourceVaultPrincipal
型: Association | (未束縛), 初期値: 未束縛
いま評価しているコードの主体を表す動的変数。値は `<|"Kind" -> "OwnerFE" | "OwnerCode" | "Service" | "Model" | "MCP", "Channel" -> _, "Ticket" -> _|>`。
`Block` で束縛するのは次の 5 か所だけで、それ以外では束縛しない。
(1) `SourceVaultOwnerTicketDialog` (FE の所有者操作) が OwnerFE。
(2) `NBExecuteHeldExpr` (ノートで評価する提案コード) が OwnerCode。
(3) `SourceVaultMCPCallTool` (MCP クライアント。`_mcpClient` の自己申告は ClaimedClient に記録するだけ) が MCP。
(4) claudecode の tool loop (`iExecSourceVaultToolCall`) が Model。
(5) service の hook (`iSMSafeHook` / issue forward) が Service。
未束縛は最も制限的な Model として扱う。webguard の "Actor" / DeclareContext、MCP の authoredBy などの自己申告は、この変数から導く。同一カーネルのコードがこの変数を書き換えられる限界があり、代入は NBAccess の `$NBApprovalSetSymbols` で承認対象。

### SourceVaultPrincipal[] → Association
現在の主体を正規化した Association で返す。束縛が有効なら元の値に `"Channel"` / `"Ticket"` の欠落分 (`Missing["Unknown"]` / `Missing[]`) と `"Bound" -> True` を補う。`$SourceVaultPrincipal` が未束縛か不正なら `<|"Kind" -> "Model", "Channel" -> Missing["Unbound"], "Ticket" -> Missing[], "Bound" -> False|>` (fail-closed)。
### SourceVaultPrincipal["Kind"] → String
Kind だけを返す。
### SourceVaultPrincipal[key] → value | Missing
正規化した Association の任意の key を返す。無ければ `Missing["KeyAbsent", key]`。

### SourceVaultPrincipalOwnerQ[] → True | False
現在の主体が所有者 (Kind が OwnerFE か OwnerCode) のとき True。未束縛は False。

## Security Profile

### $SourceVaultSecurityProfile
型: String, 初期値: `"production"`
`"production"` (既定) か `"development"`。development は試験専用で、所有者 ticket の development 発行器 (`$SourceVaultOwnerTicketDevelopmentKeyRef`、SourceVault_autotrigger.wl) を有効にする。production でその鍵が設定されていると `SourceVaultSecurityProfileCheck[]` が Violations に出す。不正な値は production として扱う。代入は NBAccess の承認対象。

### SourceVaultSecurityProfileCheck[] → Association
現在の profile と登録済みの検査を評価する。
→ `<|"Profile", "Status" -> "OK" | "Violations", "Violations" -> {<|"Code", "Severity", "Message", "Check"|>, ...}, "Checks" -> n|>`
`"Status"` は Severity が Error の項目があるときだけ `"Violations"` (Warning のみなら `"OK"` だが `"Violations"` リストには載る)。評価に失敗した検査は `"CheckFailed"` (Error) になる。
組み込みの検査: production で development 鍵が設定されている (Error, `DevelopmentTicketKeyInProduction`)、production で所有者 ticket の鍵 (`$SourceVaultOwnerTicketKeyRef`) が未設定 (Warning, `OwnerTicketKeyUnset`)、profile の値が不正 (Error, `InvalidSecurityProfile`)。

### SourceVaultRegisterSecurityProfileCheck[name, f] → name | $Failed
検査 `f[profile] -> {<|"Code", "Severity" -> "Error" | "Warning", "Message"|>, ...}` を name (String) で登録する (冪等。モジュールがロード時に呼ぶ)。`SourceVaultSecurityProfileCheck[]` が評価する。引数が不正なら `$Failed`。

## File Handles (Dropbox 競合対策)

実測: WL のメッセージ系失敗は評価を止めないので Close まで到達するが、Abort / Throw / TimeConstrained 打ち切りが Open〜Close の間に当たると stream がカーネル終了まで残る。開いた write ハンドルは Dropbox 同期を止め、複数マシンが同じ shard を書く mail store 等で conflicted copy を生む (kernel kill で一斉同期する現象の正体)。

### SourceVaultFileStreams[] → List[stream]
vault 配下 (全 root + core root + mail store) のファイルを指す開きっぱなしの stream (InputStream/OutputStream) を列挙する。正常時は常に `{}` (読み書き完了後に stream は残らない)。残っていれば handle リーク。
### SourceVaultFileStreams[path] → List[stream]
path (ファイルまたはディレクトリ) 配下の stream に限定する。

### SourceVaultReleaseFileStreams[opts] → Association
vault 配下の開きっぱなし stream を全て Close して OS ファイルハンドルを解放する。書込み操作の途中では呼ばないこと (呼び出し元が使用中の stream も閉じてしまうため、top-level / tick 境界でのみ呼ぶ)。
→ `<|"Status" -> "OK", "Released" -> n, "Files" -> {path, ...}|>`
Options: `"MinAgeSeconds" -> 0` (n 秒以上、読み書き位置が動いていない stream だけを閉じる。繰り返し呼ぶ間の位置変化で判定するので、初回に見た stream は閉じない)
ScheduledTask / polling tick から呼ぶときは `"MinAgeSeconds"` 指定が必須。tick は評価中のメインカーネルに割り込むため、使用中の stream を閉じるとカーネルが落ちる。
### SourceVaultReleaseFileStreams[path, opts] → Association
対象を path (ファイル/ディレクトリ) 配下に限定して解放する。Options は同上。
例: `SourceVaultReleaseFileStreams["MinAgeSeconds" -> 60]`

## Digest / Canonicalization

### SourceVaultCanonicalizeForDigest[assoc, opts]
assoc を digest 用 canonical JSON 文字列に正規化する。Association key を再帰 sort し、DateObject を UTC ISO-8601 文字列化し、揮発 field を除外する。JSON 化時に `None` / `Missing` は null になる。
→ String | Failure
Options: `"DropFields" -> {}` (追加除外する key のリスト)

### SourceVaultSnapshotDigest[assoc, opts]
canonical JSON の UTF-8 bytes の SHA256 を `"sha256:<hex>"` 形式で返す。
→ String | Failure
Options: `"DropFields" -> {}` (`SourceVaultCanonicalizeForDigest` と同じ)

揮発 field (digest 計算から自動除外): `CreatedAtUTC`, `StoredAtUTC`, `CreatedBy`, `BuildHost`, `RuntimeResolved`, `LocalPath`, `ResolvedCredential`, `ProcessID`, `LastAccessedAtUTC`, `Digest`。

## Immutable Snapshot Store (§8.2a)

### SourceVaultSaveImmutableSnapshot[class, assoc, opts]
assoc を immutable snapshot として content-addressed store に保存する。同一内容の再保存は idempotent。保存時に `SnapshotClass` / `Digest` / `StoredAtUTC` が付与される (digest 計算対象外)。分類の鍵の組が強制されている class は暗号化 (`.sve`) して書き、平文は書かない。
→ `<|"Status" -> "OK", "Ref" -> "snapshot:class:hex", "Digest" -> "sha256:...", "Path" -> path, "Class" -> class, "Existed" -> True|False|>` | Failure
Options: `"Alias" -> None` (文字列を指定すると alias も同時に割り当てる), `"AliasOverwrite" -> False` (`True` で既存 alias を新 ref に張り替える＝同 alias で内容更新する rebuildable snapshot 用。既定は create-only で別 ref なら `NameCollision`)
例: `SourceVaultSaveImmutableSnapshot["parsed", <|"Title" -> "foo", "Body" -> "bar"|>, "Alias" -> "latest"]`

### SourceVaultLoadImmutableSnapshot[ref] → Association | Failure
snapshot ref または `"class/alias"` 形式を読み、保存された assoc を返す (digest の再検証は `SourceVaultVerifyImmutableSnapshot` で行う。暗号化分は atrest が復号時に検証する)。
ref 形式: `"snapshot:class:hex"` または `"class/alias"`。
失敗: `SnapshotRefUnresolved` / `SnapshotNotFound` / `SnapshotCorrupt` / atrest の Failure。

### SourceVaultReadSnapshot[id] → Association | Failure
`SourceVaultLoadImmutableSnapshot` の別名。

### SourceVaultVerifyImmutableSnapshot[ref] → Association | Failure
保存済み snapshot の digest を再計算して整合を検証する。読めなければ Failure。
→ `<|"Status" -> "Valid"|"Mismatch", "Ref" -> ref, "StoredDigest" -> ..., "Recomputed" -> ..., "Valid" -> True|False|>`

### SourceVaultAllocateSnapshotAlias[class, alias, ref, opts] → Association | Failure
alias → ref の割り当てを行う。同 alias に異なる ref を割り当てようとすると `Failure["NameCollision", ...]` で拒否する (idempotent: 同じ ref なら成功)。
alias 名はファイル名にするとき、Windows で使えない文字 (コロン含む。制御文字と `" % * / : < > ? \ |`) を `%` + 大文字 2 桁の 16 進 (コロンは `%3A`) に置換する。日本語等その他の文字はそのまま。これらを含まない alias のファイル名は従来と同じ。記録の `"Alias"` は元の名前 (`svlatency:<id>` のような alias も保存できる)。
→ `<|"Status" -> "OK", "Alias" -> alias, "Ref" -> ref, "Existed" -> True|False, "Updated" -> True|False|>`
Options: `"Overwrite" -> False` (`True` で既存 alias を新 ref に張り替える。immutable blob は残し alias ポインタのみ更新)

### SourceVaultImmutableSnapshotExistsQ[ref] → True | False
不変スナップショット本体がストアに存在するか判定する (暗号化 `.sve` も含む)。
ref 形式: `"snapshot:class:hex"` / `"class/alias"` / `"sv://snapshot/class/hex"`。

## Privacy (privacy invariant phase 1)

### $SourceVaultDefaultObjectPrivacyLevel
型: Real, 初期値: 0.85
privacy 未指定オブジェクトの既定 privacy level。クラウド閾値 (0.5) を超えるため、明示ダウングレードしない限りクラウド sink へ出ない (fail-closed)。

### SourceVaultSnapshotPrivacyLevel[ref] → Real
不変スナップショットの privacy level を返す。privacy サイドレコードがあればその `Level`、無ければ `$SourceVaultDefaultObjectPrivacyLevel` (0.85)。`[0.0, 1.0]` に clip される。read-only。変更は `NBAccess`NBSetSnapshotPrivacyLevel` 経由のみ。ref 形式は `SourceVaultImmutableSnapshotExistsQ` と同じ。

### SourceVaultSnapshotPrivacyRecord[ref] → Association
不変スナップショットの privacy サイドレコードを返す。
キー: `Level` / `Source` / `Present` / `Class` / `Hex` / `Ref` / `Encrypted`。
サイドレコード未設定でも既定値 (`Level -> 0.85`, `Source -> "Default"`, `Present -> False`) で返す。`Encrypted` は記録の値でなく、本体が `.sve` で置かれているかで決まる。

### SourceVaultSetImmutableSnapshotPrivacyLevel[ref, level] → Association
不変スナップショットの privacy サイドレコードを設定する (本体は不変なので別ファイル)。`level` は数値で `[0.0, 1.0]` に clip される。
→ `<|"Status" -> "OK", "Ref" -> ref, "SnapshotKind" -> "Immutable", "OldPrivacyLevel" -> old, "NewPrivacyLevel" -> new, "Lowered" -> True|False, "PrivacyLevelSource" -> "Manual", "SetAt" -> ts|>`
→ 失敗: `<|"Status" -> "Failed", "Reason" -> "SnapshotNotFound"|"PrivacyWriteFailed", "Ref" -> ref, ...|>`
サンクションされた呼び出し経路: `NBAccess`NBSetSnapshotPrivacyLevel` → `SourceVault`SourceVaultSetSnapshotPrivacyLevel` → この関数。直接呼び出しは承認ゲートを迂回する。

## Lock primitive (§17.12.2)

### SourceVaultTryLock[name, opts]
atomic directory creation で lock を一度だけ試みる (指数 backoff なし)。同一 host の期限切れ lock は自動回収する。異 host の lock は `"NeedsOperatorRecovery"` として返す。
→ 取得: `<|"Acquired" -> True, "Handle" -> <|"LockName", "LockDir", "Owner", "PID", "Host"|>, "Reason" -> "Created"|"RecoveredStale"|>`
→ 不可: `<|"Acquired" -> False, "Reason" -> "Held"|"NeedsOperatorRecovery", "Owner" -> assoc|>`
Options: `"TTLSeconds" -> 30` (lock の有効期間)

### SourceVaultWithLock[name, body, opts]
`SetAttributes[HoldRest]`。lock を取得して body を評価し、必ず lock を解放する。取得できなければ `Failure["LockTimeout", ...]` (異 host の lock なら `Failure["LockNeedsOperatorRecovery", ...]`) を返す。body は lock 取得まで評価されない。body は `Check[body, $Failed]` で評価されるため、body 内でメッセージが出ると結果は `$Failed` になる。Abort 時も lock を解放してから再 Abort する。
→ body の評価結果 | $Failed | Failure
Options: `"TimeoutSeconds" -> 5` (取得タイムアウト秒), `"TTLSeconds" -> 30` (lock TTL 秒)
例: `SourceVaultWithLock["my-lock", doSomething[], "TimeoutSeconds" -> 10]`

### SourceVaultReleaseLock[handle] → Association | Failure
`SourceVaultTryLock` が返した `Handle` Association を渡して lock を解放する。成功は `<|"Status" -> "Released", "LockName" -> name|>`。他プロセスの lock は解放しない (Owner 同一性確認、不一致なら `<|"Status" -> "NotOwner", "LockDir" -> dir|>`)。handle が不正なら `Failure["BadLockHandle", ...]`。

### SourceVaultRecoverLocks[] → Association
同一 host の期限切れ (stale) lock を回収する。異 host の lock は回収せず `NeedsOperatorRecovery` として報告する。オプションは無い。
→ `<|"Status" -> "OK", "Recovered" -> {lockName, ...}, "NeedsOperatorRecovery" -> {<|"LockDir", "Owner"|>, ...}|>`

## Event log (§17.12.5)

### SourceVaultAppendEvent[event] → Association | Failure
event を append-only event directory に one-event-one-file で commit する。`EventID` が無ければ `"evt:"<>CreateUUID[]` を付与。`Digest` と `CreatedAtUTC` を補う。同一 `EventID` の再 commit は digest 一致なら idempotent 成功、不一致なら `"EventIdCollision"` (digest は揮発 field を除いて比較する)。同一 `EventID` の判定は `CreatedAtUTC` の日付フォルダ内で行うので、再試行時は同じ `CreatedAtUTC` を渡すのが安全。内部で `"vault-write-event"` lock を取得する。event ファイルは作成後に書き換えないこと (読みの索引が不変を前提にする)。
→ OK: `<|"Status" -> "OK", "EventID" -> eid, "Digest" -> "sha256:...", "Path" -> path, "Idempotent" -> True|False, "Ref" -> "event:evt:..."|>`
→ EventIdCollision: `<|"Status" -> "EventIdCollision", "EventID" -> eid, "Existing" -> "sha256:...", "New" -> "sha256:..."|>`
→ CommitFailed: `<|"Status" -> "CommitFailed", "EventID" -> eid|>`
例: `SourceVaultAppendEvent[<|"EventClass" -> "MyEvent", "Value" -> 1|>]`

### SourceVaultTransactionLog[opts]
event directory の event を `CreatedAtUTC` の新しい順に返す。
→ List[Association]
Options: `"Limit" -> 100` (取得上限; `All` で全件), `"EventClass" -> All` (class でフィルタ。厳密一致), `"Since" -> All` (`"YYYY-MM-DD"` を渡すと CreatedAtUTC の日付がこの日以降の event だけ返す)
`"EventClass"` が文字列の場合、JSON パース前にクラス名を含まない本文を捨てる (粗い部分一致の事前絞り込み。厳密判定は後段で行うので取りこぼしは無い)。
`"EventClass"` が文字列で `"Since"` が無いときは、索引を使って候補のファイルだけを読む。索引は日フォルダごとに更新時刻とファイルごとの EventClass を持ち、変化したフォルダの新しいファイルだけを追加で読む。`LocalState/events-index/` に機ごとの JSON で保存する (保存できなければメモリのみ)。結果は全件読みと同じで、索引の処理に失敗すれば全件読みに戻る。索引が無い初回は全ファイルを読む。
`"EventClass"` も `"Since"` も指定しないと全 event ファイルを読む。全件読みは数万件規模で温まった状態でも十数秒以上、OS のファイルキャッシュが冷えていると数分かかるので、`"EventClass"` か `"Since"` で絞る。
`"Since"` を渡すと索引は使わず、その日より前の日付フォルダを読まない。日付フォルダは `$TimeZone` の日付で切られていて CreatedAtUTC の日付と 1 日ずれうるため、指定日の前日のフォルダから読み、そのうえで CreatedAtUTC の日付 (先頭 10 文字) で厳密に絞る。CreatedAtUTC の無い event は `"Since"` 指定時には返らない。文字列以外の値は `All` と同じ扱い。`"Limit"` は絞り込み後に新しい順で適用される。
例: `SourceVaultTransactionLog["EventClass" -> "PointerUpdated", "Since" -> "2026-11-01", "Limit" -> All]`

## Blob store (§17.12.6)

### SourceVaultCommitBlob[data, opts]
`ByteArray` または `String` (UTF-8) を content-addressed blob として create-only で保存する。同一内容の再保存は idempotent。hash 不一致の既存 blob は `Failure["BlobCorruption", ...]` で fail-closed。それ以外の型は `Failure["UnsupportedBlobData", ...]`。"Blob" の鍵の組が強制されていれば本体と `.meta.json` を暗号化して書く (平文は書かない)。
暗号化しない分類 (`SourceVaultAtRestExemptClassQ[cls]` が True。今は卒論関連の `"ThesisBlob"`) を `"AtRestClass"` に渡すと、暗号化する `blobs/` とは別の置き場 `openblobs/` に平文で書く (`.meta.json` に `"AtRestClass"` を記録)。それ以外の名前や atrest 未ロードの場合は `"Blob"` と同じ扱い (暗号化の強制に従い `blobs/` に書く)。
→ `<|"Status" -> "OK", "Hash" -> hex, "BlobRef" -> "blob:sha256:hex", "Path" -> path, "Existed" -> True|False, "Open" -> True|False|>` | Failure
Options: `"Meta" -> <||>` (meta.json に保存するメタデータ Association。既存の meta.json は上書きしない), `"AtRestClass" -> "Blob"` (保存時の暗号化の分類。`"Open" -> True` は openblobs/ に書いたことを示す)

### SourceVaultReadBlob[hashOrRef] → Association
`SourceVaultCommitBlob` の読み出し対。content-addressed blob を読み、読み出し時に hash を再計算して検証した bytes を返す。不一致は `"BlobCorruption"` で fail-closed。暗号化 blob (`.sve`) は atrest で検証・復号する。暗号化しない分類の置き場 `openblobs/` に同じ hash があればそちらを優先して読む (解錠が不要。`"Open" -> True`)。main kernel 用 storage primitive であり MCP / 低trust へは公開しない。
`hashOrRef` 形式: `"blob:sha256:<hex>"` / `"sha256:<hex>"` / `<hex64>` / `"sv://hash/sha256/<hex>"`。
→ `<|"Status" -> "OK", "Hash" -> hex, "Bytes" -> ByteArray, "Path" -> path, "Encrypted" -> True|False, "Open" -> True|False, "Meta" -> assoc|>` | `<|"Status" -> "Error", "Reason" -> "BadHash"|"BlobNotFound"|"BlobReadFailed"|"BlobCorruption"|(atrest の tag), ...|>`

### SourceVaultBlobRefs[hash, opts] → Association
blob hash を参照する snapshot / event を走査して参照元を返す。暗号化 snapshot (`.json.sve`) も復号して見る。読めなかったファイルは `Unreadable` に数え、`Complete -> False` になる。全 snapshot / event を読むので重い。
`hash` 形式: hex / `"sha256:hex"` / `"blob:sha256:hex"`。
→ `<|"Hash" -> hex, "RefCount" -> n, "Refs" -> {path, ...}, "Unreadable" -> n, "Complete" -> True|False|>`

## Artifact content resolve (sanctioned reader)

### SourceVaultResolveArtifactContent[uriOrId, opts]
deposit 済み artifact の内容を PrivacyLevel 付きで解決する main-kernel sanctioned reader。`sv://artifact/<id>` / bare `<id>` は DerivedArtifact snapshot → blob を辿り、`sv://hash/sha256/<hex>` / `"blob:sha256:<hex>"` は blob 直接参照する (この場合 PrivacyLevel は fail-closed 既定)。生データを PrivacyLevel なしで返すことはなく、PrivacyLevel 欠落時は既定値 (0.85) に fail-closed。サンクションされた表示経路は `NBAccess`NBInsertArtifactCell` (privacy marking 付きノートブック表示) であり、MCP / 低trust projection へは公開しない。
→ `<|"Status" -> "OK", "ArtifactId" -> id|Missing, "Ref" -> ref, "MediaKind" -> "Image"|"Video"|"Text"|"Binary", "MediaType" -> mt, "PrivacyLevel" -> level, "Bytes" -> ByteArray | "Text" -> str, "File" -> path|Missing, "Filename" -> name|Missing|>` (blob を持たない text artifact は `"Text"`、他は `"Bytes"`)
→ 失敗: `<|"Status" -> "Error", "Reason" -> "BadURI"|"ArtifactNotFound"|(ReadBlob の Reason), ...|>`
Options: `"Materialize" -> Automatic` (`Automatic` は Video/Binary のみ vault 内 `materialized/` へ content-addressed にファイル化。`True` で常にファイル化、`False` でしない。blob を持たない text artifact はファイル化しない)
MediaKind 判定: `image/gif` は Video 扱い、`image/*` → Image、`video/*` → Video、`text/*` / `application/json` → Text、他は Binary。
元の blob が暗号化されている場合、ファイル化は Dropbox 下ではなく atrest の表示用置き場 (`SourceVaultAtRestViewFile`、期限切れで削除) に置く。atrest が無ければ `Missing["MaterializeFailed"]`。

## Rate limit (過剰実行対策)

NBAccess は `SourceVault*` head を承認不要 (trusted package) として扱う。その代償として、高コスト/副作用のある公開関数は entry でこの sliding-window limiter を通し、runaway loop や LLM 生成コードの暴走を止める。

### $SourceVaultRateLimits
型: Association, 初期値: `<|"Ingest" -> <|"Limit" -> 120, "WindowSeconds" -> 3600|>, "ComfyUISubmit" -> <|"Limit" -> 60, "WindowSeconds" -> 3600|>, "Default" -> <|"Limit" -> 600, "WindowSeconds" -> 3600|>|>`
key 別 rate limit 設定。既定: Ingest 120/h, ComfyUISubmit 60/h, Default 600/h。未定義 key は `"Default"` を使う。意図的な一括処理は window を待つか limit を上げる。

### SourceVaultRateLimit[key] → Association
key の sliding-window 実行回数を記録し、上限内なら許可、超過なら拒否を返す (カーネル内 in-memory)。`SourceVaultIngest` / `SourceVaultComfyUIQueuePrompt` 等の高コスト公開関数が entry で呼ぶ。key が String でない呼び出しは `<|"Allowed" -> True, "Key" -> "?", "Count" -> 0|>`。
→ 許可: `<|"Allowed" -> True, "Key" -> key, "Count" -> n, "Limit" -> lim, "WindowSeconds" -> win|>`
→ 超過: `<|"Allowed" -> False, "Key" -> key, "Count" -> n, "Limit" -> lim, "WindowSeconds" -> win, "Hint" -> ...|>`

## Pointer (§17.12.7)

### SourceVaultAtomicUpdatePointer[name, value] → Association | Failure
pointer を更新する。内部で `"active-pointer:<name>"` lock を取得し、pointer event を追加して `active.json` cache を更新する。`value` は JSON 化できる値にする。正本は event で、event ファイルが実際に作れたときだけ OK を返す。作れなければ cache には触らず Failure を返す。cache の書き込み失敗は致命ではなく `"CacheUpdated" -> False` で知らせる。
→ `<|"Status" -> "OK", "Name" -> name, "Sequence" -> n, "Value" -> value, "EventRef" -> "evt:...", "CacheUpdated" -> True|False|>`
→ 失敗: `Failure["WriteFailed", <|"Path", "Pointer"|>]` / `Failure["CommitFailed", <|"Path", "Pointer"|>]` / lock 取得失敗の `Failure["LockTimeout", ...]`

### SourceVaultPointerReplay[name] → Association | Failure
pointer event を replay し、最大 `Sequence` の digest 検証済み値を返す。全 event が破損していれば `Failure["PointerAllEventsCorrupt", ...]`。
→ `<|"Status" -> "OK", "Value" -> v, "Sequence" -> n, "EventCount" -> total, "ValidCount" -> valid, "CacheConsistent" -> True|False, "SequenceDuplicated" -> True|False|>`
→ event 無し: `<|"Status" -> "Empty", "Value" -> Missing["NoPointer"], "Sequence" -> 0, "EventCount" -> 0, "CacheConsistent" -> True|>`

### SourceVaultPointerHistory[name] → List[Association]
pointer の digest 検証済み event 履歴を `Sequence` 昇順で返す。各要素: `<|"Sequence" -> n, "Value" -> v, "CreatedAtUTC" -> s|>`。rollback 等で前版を辿るのに使う。

## GC / Retention (§17.12.10)

### SourceVaultGCGracePeriod[] → Integer
in-flight blob 保護の既定 grace period (秒) を返す。既定値 86400 (24 時間)。

### SourceVaultGCDryRun[opts] → Association
削除せずに GC 候補 blob を報告する。`SourceVaultRunGC["ConfirmDelete" -> False, opts]` と同じ。

### SourceVaultRunGC[opts]
未参照かつ retention 期限切れの blob を回収する (既定は dry-run)。対象は `blobs/` 配下のみ (`openblobs/` は走査しない)。grace period 内の blob / in-flight write / replay 失敗 vault は削除しない (fail-closed)。実行前に `SourceVaultCheckVaultConsistency["Quick" -> True]` を実行し、不健全な vault では GC しない。暗号化した snapshot / blob (`.sve`) が 1 つでもある間は GC を止める (参照走査が暗号文を取りこぼして、暗号化 snapshot からしか参照されない blob を消すのを防ぐため)。
→ `<|"Status" -> "DryRun"|"Deleted", "Candidates" -> {<|"Hash", "Path", "AgeSeconds"|>, ...}, "Deleted" -> {hex, ...}, "ProtectedByInFlightWrite" -> {...}, "GraceSeconds" -> n, "Confirmed" -> True|False|>`
→ Skipped: `<|"Status" -> "Skipped", "Reason" -> "VaultNotHealthy"|"AtRestGCPaused", ...|>` (VaultNotHealthy では `"Consistency"` を含む)
Options: `"ConfirmDelete" -> False` (True にしないと実削除しない), `"GraceSeconds" -> Automatic` (Automatic は `SourceVaultGCGracePeriod[]` の値)

### SourceVaultRetentionPlan[scope] → Association
blob 群の参照状態と retention 判定の計画を返す (削除しない)。`scope` は既定 `All`。現状は判定処理には使われず戻り値にそのままエコーされるのみ (常に全 blob が計画対象)。
→ `<|"Status" -> "OK", "Scope" -> scope, "BlobCount" -> n, "Plan" -> {<|"Hash", "RefCount", "Referenced", "AgeSeconds"|>, ...}|>`

## Consistency / Test (§17.12.11)

### SourceVaultCheckVaultConsistency[opts]
vault の不変条件を検査し報告を返す。検査項目: event digest 一致 / EventID 一意 / pointer sequence 単調 / cache 整合 / blob hash 整合 (quick でない場合) / orphan tmp / stale lock。`"Healthy"` は EventID 一意・digest 一致・collision 無し・blob hash 一致・pointer 問題無しで決まる (SidecarMissing / OrphanTmp / StaleLocks は影響しない)。全 event を読むので重い。
→ `<|"Status" -> "OK", "Healthy" -> True|False, "EventCount" -> n, "EventIdUnique" -> True|False, "EventDigestMismatches" -> {...}, "EventIdCollisions" -> {...}, "SidecarMissing" -> {...}, "PointerIssues" -> {<|"Pointer", "Issue" -> "ReplayFailed"|"SequenceDuplicated"|"CacheInconsistent"|>, ...}, "BlobHashMismatches" -> {...}, "OrphanTmp" -> {...}, "StaleLocks" -> {...}, "Quick" -> True|False|>`
Options: `"Quick" -> False` (True にすると blob hash 整合チェックをスキップして高速化)

### SourceVaultConcurrentWriteTest[opts]
append / blob / pointer の並行書込と idempotency / collision 検出を検証する。内部で `SourceVaultCheckVaultConsistency[]` を実行する。現在の vault に試験用の event / blob / pointer を実際に書くので、試験用 root で実行する。
→ `<|"Status" -> "OK", "Passed" -> True|False, "Criteria" -> <|"NoEventIdCollisionInBulk", "IdempotentRetry", "CollisionDetected", "BlobIdempotent", "PointerSequenceOK", "ConsistencyHealthy"|>, "Processes" -> n, "PerProcessEvents" -> n, "Parallel" -> True|False, "BulkEventsWritten" -> n, "Consistency" -> ...|>` | Failure (root 未解決)
Options: `"Processes" -> 2` (仮想プロセス数), `"PerProcessEvents" -> 100` (プロセスあたり event 数), `"Parallel" -> False` (True かつ parallel kernel 存在時に `ParallelTable` を使用)

## 識別子フォーマット

| 種類 | フォーマット |
|------|-------------|
| event id | `"evt:" <> CreateUUID[]` |
| blob ref | `"blob:sha256:" <> hex` |
| snapshot ref | `"snapshot:" <> class <> ":" <> hex` |
| digest | `"sha256:" <> hex` |
| ULID | `SourceVaultULID[]` (26 文字 Crockford base32。EntityId は `"ent-" <> ULID`、ActivityId は `"act-" <> ULID`) |

## 設計上の注意点

- LLM / HTTP 等の長時間処理中は data lock を保持しない (§17.12.1)。
- 書き込みは append-only (one-event-one-file)。既存 object の破壊的更新は禁止。
- lock 取得は atomic directory creation を使う (advisory file lock に依存しない)。
- `CommandID` / `EventID` の既定は `CreateUUID[]`。
- 異 host の stale lock は自動回収せず operator review が必要 (`NeedsOperatorRecovery`)。
- root が未解決な場合、core API は fail-closed する (推測 fallback しない)。
- blob 読み出し (`SourceVaultReadBlob`) / artifact 内容解決 (`SourceVaultResolveArtifactContent`) は main-kernel sanctioned reader であり、MCP / 低trust projection へは公開しない。生データは必ず PrivacyLevel を伴わせ、欠落時は既定 0.85 に fail-closed する。
- 開いたままの write stream は Dropbox 同期を止め conflicted copy を生む。top-level / tick 境界で `SourceVaultReleaseFileStreams[]` を呼べる状態を保つこと (書込み操作の途中では呼ばない)。ScheduledTask / polling tick から呼ぶ場合は `"MinAgeSeconds"` を指定し、使用中の stream を閉じてカーネルを落とさないこと。
- 主体 (`$SourceVaultPrincipal`) は未束縛なら最も制限的な Model 扱い (fail-closed)。自己申告ではなくこの変数から権限を導く。
- 暗号化 (`.sve`) 済みの snapshot / blob がある間は `SourceVaultRunGC` が停止する (`AtRestGCPaused`)。
- 暗号化しない分類 (`"AtRestClass"` が exempt) の blob は `openblobs/` に平文で置かれ、`SourceVaultRunGC` の走査対象外。どの分類を暗号化しないかは atrest の表 (`$SourceVaultAtRestExemptClasses`) だけが決め、呼び出し側の指定だけでは外れない。
- 暗号化ファイル (`.sve`) の読み出しには SourceVault_atrest.wl が必要で、平文へ黙って戻らない。書き込みは強制対象の分類だけを暗号化する (atrest 未ロードなら平文)。
- event の読み出しは `SourceVaultTransactionLog` を `"EventClass"` か `"Since"` で絞って呼ぶ。
- pointer 更新は event の作成成功が正本。cache (`active.json`) だけが進んで Replay の値と食い違うことはない (`"CacheUpdated"` で確認できる)。