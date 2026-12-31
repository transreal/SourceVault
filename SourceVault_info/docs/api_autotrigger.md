## バージョン / 定数

### $SourceVaultAutoTriggerVersion
型: String, 初期値: `"0.1-phase1.4"`
パッケージバージョン文字列。

## レジストリ操作

### SourceVaultAutoTriggerStatus[] → Association
自動トリガーサブシステムのステータス（バージョン・レジストリディレクトリ・登録トリガー数）を返す。

### SourceVaultNewAutoTriggerId[] → String
`"autotrg-XXXXXXXXXXXX"` 形式の新規トリガーIDを生成して返す。

### SourceVaultValidateAutoTrigger[spec_Association] → Association
TriggerSpec を構造的にバリデートする（必須キー・Type / TargetType / Owner.Mode / Schedule.Kind / ExecutionPlacement.Mode 列挙値・Enabled 真偽値）。TargetType は `"PromptRoute"`/`"WorkflowRoute"`/`"WorkflowTemplate"`/`"PureComputation"`/`"CatalogWorkflow"` のいずれか。ライブターゲット存在確認・URI解決はディスパッチ時層に委ねる。
`ExecutionPlacement.Mode -> "SpecificMachine"` の場合は `RequiredMachineTags` 非空が必須（空/欠如は Issue `"SpecificMachineRequiresMachineTags"` → `Valid -> False`, spec 3.1）。既知マシン（自マシン + `SourceVault_diagnostics` の machine registry）に無いタグは Warning `"RequiredMachineTagUnknown:<tag>"` のみ（対象PCが後から登録する場合があるため）。照合は大文字小文字を無視する（Windows の `$MachineName` は小文字、spec/プロンプトは `ProArtPX13` 等の表示ケース）。
→ `<|"Valid" -> Bool, "Issues" -> {...}, "Warnings" -> {...}, "TriggerId" -> _|>`

### SourceVaultAutoTriggerKnownMachineTags[] → List
このバルトが認識するマシンタグを返す。内訳（すべて弱参照・union）: 自マシンのタグ + `SourceVaultListRuntimeMachines[]`（権威=実際に vault を共有している PC。`runtime/` ツリー由来）+ `SourceVault_diagnostics` の machine registry の全 `MachineTag`（任意・古いテストエントリを含みうるので正本にしない）。servicemanager/diagnostics 不在時は自マシンのみ。`SpecificMachine` 配置バリデーションの未知タグ警告と `SourceVaultParseAutoTriggerPrompt` のプロンプト内マシン名検出に使う。

共有 PC 一覧の正本は `SourceVaultListRuntimeMachines[]`（`SourceVault_servicemanager.wl`）: `runtime/<machineTag>/` サブディレクトリのうち共有/レガシー予約名（`locks`/`proxies`/`services`）を除いたもの + 自機。手動レジストリ（`diagnostics/machines`）は健全性・heartbeat 用の別レイヤーで、登録漏れや実在しないテストエントリを含みうるため PC 一覧の権威にはしない。`"Details" -> True` で `<|MachineTag, IsSelf, HasServices, HasProxies|>` の一覧を返す。

### SourceVaultRegisterAutoTrigger[spec_Association, opts]
TriggerSpec をバリデートし、`"DryRun" -> False` のときのみ `compiled/auto-triggers/<TriggerId>.wxf` にアトミック書き込みする。`$SourceVaultAutoTriggerEnforcePermit -> True` のとき、`"DryRun" -> False` での書き込みには有効な一発パーミット（Option `"Permit"`。`SourceVaultAutoTriggerMintPermit`/`Verify`/`Consume` 参照）が必須で、さらに `Enabled -> True` で登録・更新する場合は非空の `EnabledAudit` も必須になる（AT-1、spec v0.4 8.3 / P0-6）。`$SourceVaultAutoTriggerEnforcePermit` が既定の False のままなら従来どおりゲートなしで動作する。
→ Association（ステータス）
Options: `"DryRun" -> True` (True のときバリデートと対象パス報告のみ・書き込みなし), `"Permit" -> None`（`$SourceVaultAutoTriggerEnforcePermit -> True` のときのみ参照される一発パーミット Association）

### SourceVaultListAutoTriggers[opts] → List
登録済みトリガーのサマリー（TriggerId / Name / Enabled / TargetType / UpdatedAt）を per-trigger レジストリファイルから読み取ってリストで返す。

### SourceVaultGetAutoTrigger[triggerId_String] → Association | Missing
指定 triggerId の完全な TriggerSpec Association を返す。存在しない場合は `Missing["NotFound"]`。

## 実行許可（AT-1: 一発パーミット + ExpiresAt + EnabledAudit）

routine spec v0.4 8.3 / P0-6 に対応する追加レイヤー。既定オフ（`$SourceVaultAutoTriggerEnforcePermit -> False`）で、有効化しない限り既存の登録/有効化フローに影響しない。オーナー（人間）が署名する一発パーミットを `SourceVaultAutoTriggerMintPermit` で発行し、`SourceVaultRegisterAutoTrigger` の書き込み境界がそれを検証・消費する。LLM/外部コンテンツはパーミット発行経路に到達できない（オーナー専用）。AutoTrigger の permit は下記オーナーチケット核の 1 用途（Action = `"Trigger"`、KeyId = `"autotrigger-permit"`）であり、公開 API と戻り値の形は変わらない。

### $SourceVaultAutoTriggerEnforcePermit
型: Bool, 初期値: `False`
AT-1 パーミットゲートの有効/無効。True のとき `SourceVaultRegisterAutoTrigger["DryRun" -> False]` に有効・未消費・未失効・対象一致のパーミットを要求し、`Enabled -> True` での登録/更新には非空の `EnabledAudit` も要求する。False のままなら AT-1 導入前の挙動を維持する。

### $SourceVaultAutoTriggerPermitKeyRef
型: `Missing["None"] | String`, 初期値: `Missing["None"]`
AT-1 パーミットの署名（HMAC）に使う鍵を保持する `SystemCredential` のキー参照（他の鍵とは別枠）。未設定（既定）だと「無鍵」の決定論的署名になる（開発/テスト専用）。本番では偽造不能にするため必ず実鍵を設定すること。

### $SourceVaultAutoTriggerPermitStore
型: `Automatic | String`, 初期値: `Automatic`
消費済みパーミット nonce の追記専用ストアへのパス。`Automatic` は `<registry>/permits/consumed.jsonl` に解決される。テストでは一時ファイルを指す。

### SourceVaultAutoTriggerSpecHash[spec_Association] → String
TriggerSpec の意味的部分（`UpdatedAt`/`CreatedAt`/`LastSeen`/`LastError`/`LastDoctor`/`Validation`/`EnabledAudit` などの揮発フィールドを除く）から安定ハッシュを計算する。パーミットをこの spec に厳密に束縛するために使う（SpecHash 不一致は拒否、AC-027）。

### SourceVaultAutoTriggerMintPermit[req_Association, opts] → Association
一発パーミットを発行・署名する（オーナー専用。LLM/外部コンテンツからは到達不可）。`Nonce`（ULID）と `ExpiresAtAbs`、HMAC `Sig` を付与して返す。返り値をそのまま `SourceVaultRegisterAutoTrigger` の `"Permit"` オプションに渡す。
→ Association（パーミット本体）
Options: `"OwnerAuthorization" -> True`（オーナー権限確認フラグ）
req キー: `"SpecHash"`, `"ProposalId"`, `"Action" -> "Register" | "Enable"`, `"ExpiresInSeconds"`（既定300）

### SourceVaultAutoTriggerVerifyPermit[permit_Association, action_String, specHash_String] → Association
HMAC署名・`ExpiresAtAbs > now`・`Action === action`・`SpecHash === specHash`・Nonce 未消費を検証する（消費はしない、`SourceVaultAutoTriggerConsumePermit` 参照）。偽造/失効/リプレイ/不一致のパーミットを拒否する（AC-027）。
→ `<|"Valid" -> Bool, "Reason" -> _|>`

### SourceVaultAutoTriggerConsumePermit[permit_Association] → Bool
パーミットの Nonce を消費済みとして追記記録し、再利用不能にする（一発性）。初回消費なら True、署名不正または消費済みなら False を返す。

### SourceVaultAutoTriggerExpiredQ[spec_Association, now_] → Bool
spec の `ExpiresAt` が過去のタイムスタンプなら True（`Missing`/`None` は「無期限」で常に False）。`iSVATLoadEnabledSpecs`（`SourceVaultAutoTriggerTick` が使う登録読み込み層）はこれが True の spec を除外するため、`Enabled -> True` のままでも期限切れトリガーはディスパッチされない（AC-031）。`ExpiresAt` を持たない従来のトリガー（AT-1導入前の既定）には影響しない。

## オーナーチケット（AT-1 permit の一般化）

03 v0.4 §5.4 / §11.5、04 v0.4 §12.5、レビュー 07 I-02 / I-08。HMAC・nonce 消費記録・KeyRef・偽造/期限切れ/再利用/不一致の拒否は permit と共有し、SpecHash の束縛を `Bind`（digest の Association）に広げたもの。
セキュリティキー署名チケット（文書 13 の Y1）: KeyId `"owner-hw"`（H1: キーに触れる）/ `"root-hw"`（H2: 触れる + PIN）。`"Version" -> 2`、`"Scheme" -> "webauthn-es256"`（WebAuthn ES256）で、追加キー `"Machine"`, `"SignerFingerprint"`, `"AuthFlags"`, `"Counter"` を持ち、`"Signature"` は Association（AuthData, ClientDataJSON, Sig, CredentialId の Base64 文字列）。署名と検証は [SourceVault_ownerkey](https://github.com/transreal/SourceVault_ownerkey) に弱結合し、未ロード時は `KeyUnavailable`（受理しない）。検証は登録簿の公開鍵で行いカーネルにも service にも秘密は無い。HMAC チケット（KeyId `"owner"`）は確かさ `SoftwareDialog` の「仮の承認」として残る。
確かさの順位: `"SoftwareDialog"` < `"PlatformPresence"` < `"HardwarePresence"` < `"HardwareVerified"`。`"Development"`（development 発行鍵）は順位付けせず下限検査を通る。

### $SourceVaultOwnerTicketKeyRef
型: `Missing["None"] | String`, 初期値: `Missing["None"]`
オーナーチケット署名（KeyId `"owner"`）の HMAC 鍵を指す NBAccess 資格情報名（`NBGetCredential` / SystemCredential）。AT-1 permit と異なり無鍵フォールバックなし: 鍵が無いと mint/verify は fail closed（`OwnerTicketKeyUnavailable`）。代入は NBAccess の承認ゲート（`$NBApprovalSetSymbols`）対象。

### $SourceVaultOwnerTicketDevelopmentKeyRef
型: `Missing["None"] | String`, 初期値: `Missing["None"]`
テスト専用発行鍵（KeyId `"development"`）。`$SourceVaultSecurityProfile === "development"`（SourceVault_core.wl）のときのみ有効。解決順: ``NBAccess`NBGetCredential[ref]`` が文字列を返せばそれ、無ければ `"literal:<key>"` 形式の ref の `<key>` を鍵素材とする（テスト用）。本番での存在は `SourceVaultSecurityProfileCheck[]` が Violation として報告する（I-08）。代入は NBAccess 承認ゲート対象。

### $SourceVaultOwnerTicketStore
型: `Automatic | String`, 初期値: `Automatic`
消費済み Nonce の追記専用ストア（1 行 1 Nonce のテキスト）。`Automatic` は `<LocalState>/owner-tickets/consumed.jsonl`（マシン別）。以前の共有 `<registry>/tickets/consumed.jsonl` も読み取り対象で（そこで消費済みなら消費済みのまま）、LocalState が解決できないときのみストアとして使われる。テストでは一時ファイルを指す。検証と消費は 1 つのロック（`<store>.lock`、アトミックなディレクトリ作成）内で実行される。同じディレクトリに仮の承認の `provisional.jsonl` と追認の `ratified.jsonl`（機ごと）を置く。

### $SourceVaultOwnerTicketDefaultTTLSeconds
型: Number, 初期値: `1800`（30 分）
mint spec に `ExpiresInSeconds` が無いときのチケット有効期間。

### $SourceVaultOwnerTicketMinAssurance
型: Association, 初期値: `<|"Default" -> "SoftwareDialog", "AcceptBaseline" | "AuthorizeInstruction" | "Release" | "ResolveFinding" | "RegisterVerifier" | "RecordOwnerReview" | "ProvChainRestart" -> "HardwarePresence"|>`（`|` はキーごとに同じ値の略記）
Action ごとに要る確かさの下限の表。下限に届かないオーナーチケットは Verify/Consume が `AssuranceTooLow` で断る。表に無い Action は `"Default"`。知らない値は `HardwareVerified` 扱い。Action `"RatifyProvisional"` は表の内容にかかわらず `HardwarePresence` 以上。`ResolveFinding` は Acknowledged も同じ Action。代入は NBAccess の承認対象。AutoTrigger permit には適用されない。

### SourceVaultOwnerTicketDigest[expr] → String
`"sha256:<hex>"` を返す（String はそのまま、それ以外は `ToString[expr, InputForm]` をハッシュ）。Bind エントリの構築と、Verify/Consume 前の再計算に使う。

### SourceVaultOwnerTicketMint[spec_Association] → Association | Failure
署名付き一発オーナーチケット `<|"Type" -> "SourceVaultOwnerTicket", "Version", "Action", "Principal", "Subject", "Bind", "Nonce", "KeyId", "IssuedAtUTC", "ExpiresAtUTC", "Signature"|>` を発行する。Bind は digest 文字列の非空 Association で `"Display"`（オーナーが見た内容の digest）を必ず含む。発行者は `SourceVaultOwnerTicketDialog`（FE、KeyId owner / owner-hw / root-hw、Principal OwnerFE）か、development セキュリティプロファイル時のみ development 鍵（KeyId development、Principal Development）。それ以外は `Failure["OwnerTicketIssuerUnavailable"]`。NBAccess の承認ヘッドでもある。
その他の Failure: `"OwnerTicketBadSpec"`, `"OwnerTicketKeyUnavailable"`, `"OwnerTicketSignatureInvalid"`（キー署名を直後に検証できない場合。自動再試行なし）。
spec キー: `"Action"`(String 必須、例 `"ResolveFinding"`), `"Subject"`(Association), `"Bind"`(Association), `"ExpiresInSeconds"`(既定 1800)

### SourceVaultOwnerTicketVerify[ticket, bind, opts] → Association
チケットを検証する（消費しない）。bind は呼び出し側が現状態から再計算した digest の Association で、チケットの Bind と完全一致が必要（差異・欠落・余剰は拒否）。Type `SourceVaultOwnerTicket` かつ KeyId `owner`|`development`|`owner-hw`|`root-hw` のみ受理し、AutoTrigger permit / MCP AccessGrant / Issue 承認署名などは `BadTicket`。ハードウェアチケットは署名者が Active で、発行した機でのみ有効。
→ `<|"Valid" -> Bool, "Reason" -> "OK" | "BadTicket" | "KeyUnavailable" | "BadSignature" | "Expired" | "ActionMismatch" | "SubjectMismatch" | "BindMismatch" | "AssuranceTooLow" | "AlreadyConsumed" | "UnknownSigner" | "SignerRevoked" | "SignerRetired" | "PresenceMissing" | "VerificationMissing" | "WrongMachine" | "BadArguments"|>`。有効時は `"Assurance"` を含み、`AssuranceTooLow` 時は `"Assurance"` と `"Required"` を含む。
Options: `"Action" -> Automatic` (String 指定で一致必須), `"Subject" -> Automatic` (Association 指定で全エントリ一致必須)

### SourceVaultOwnerTicketConsume[ticket, bind, opts] → Association
Verify と同じ検証（同オプション）を行い Nonce を消費済みに記録する。両者を 1 つの排他区間（ストアロック）内で行うため、並行呼び出しでも最大 1 回しか償還されない。`SourceVaultOwnerTicketConsume[ticket]`（1 引数）は Bind を比較しない（Bind/Action/Subject を指定せず署名・期限・リプレイと確かさの下限を検査）。消費後、ハードウェアチケットはキーの署名カウンタを記録し、キー登録済みの機で `SoftwareDialog` チケットを使うと仮の承認として記録する（記録の失敗は消費を取り消さない）。
→ `<|"Consumed" -> Bool, "Reason" -> _, "Assurance" -> _, "Required" -> _|>`（`"Assurance"`/`"Required"` は該当時のみ。`"LockUnavailable"`/`"StoreUnavailable"`/`"StoreWriteFailed"` は fail-closed）
Options: `"Action" -> Automatic`, `"Subject" -> Automatic`

### SourceVaultOwnerTicketDialog[spec_Association] → Association | Failure
オーナーチケットの唯一の本番発行経路。Action・Subject・Display テキストを ChoiceDialog で提示し、確認時に `Bind["Display"] = SourceVaultOwnerTicketDigest[表示テキスト]` で mint する（`$SourceVaultPrincipal` を OwnerFE に Block 束縛。03 v0.4 6.1 の 5 束縛点の第 1）。FE なし（`$Notebooks` False・-script・サービスカーネル）は `Failure["NoFrontEnd"]`、キャンセルは `Failure["OwnerCancelled"]`。NBAccess 承認ヘッド。
セキュリティキーがこの機で使える場合（`SourceVaultOwnerKeyStatus[]` で確認）は第 1 選択肢がキー署名（`owner-hw`。`"Level" -> "H2"` か下限が `HardwareVerified` の Action は `root-hw`）。下限が `SoftwareDialog` で `"Level"` が `"H2"` でなければ、第 2 選択肢として HMAC チケットの仮の承認も選べる。下限がキーを要し、キーが使えないときは `Failure["OwnerTicketHardwareRequired"]`。キー未登録でソフトウェア可の場合は従来の窓になる。
spec キー: `"Action"`, `"Subject"`, `"Display"`(text | {text..}、必須), `"Bind"`(任意・追加 digest), `"ExpiresInSeconds"`, `"Level"`(Automatic | `"H2"`)

### SourceVaultOwnerTicketCheckRecord[ticket, action, bind] → Association
台帳レコードが持つオーナーチケットを事後に読み取り専用で再検査する（03 v0.4 7.1 Registry）。消費しない。期限は検査しない（消費＝償還時に有効だった証拠）。ハードウェアチケットは登録簿の公開鍵で検査し（機の一致は問わない）、retired な署名者は OK、revoked な署名者は失効前に発行されたチケットのみ OK。
→ `<|"Type" -> Bool, "Action" -> Bool, "Bind" -> Bool (bind の全キーがチケットの Bind と一致・Display は再計算しない), "Consumed" -> Bool | Missing["StoreUnavailable"], "Signature" -> "OK" | "Bad" | "KeyUnavailable", "Issuer" -> チケットの Principal (OwnerFE | Development), "Nonce" -> _, "Assurance" -> _, "SignatureReason" -> _ (ハードウェア以外は None)|>`

### SourceVaultOwnerTicketAssurance[ticket_Association] → String | None
KeyId と署名の印から確かさ（`"HardwareVerified"` | `"HardwarePresence"` | `"SoftwareDialog"` | `"Development"`）を返す。署名は検証しない（検証は `SourceVaultOwnerTicketVerify`）。未知の KeyId・非 Association は None。

### SourceVaultOwnerTicketProvisional[] → List | Failure
キー登録後に仮の承認（`SoftwareDialog`）で消費され、未追認の判断の一覧（この機の分のみ）。各要素 `<|"Nonce", "Action", "ConsumedAtUTC", "RatifyByUTC"（消費の 7 日後）, "Overdue"|>`。まだファイルに書けていない項目には `"Unsaved" -> True` が付く。記録ファイルを読めないとき・置き場が決まらないときは `{}` でなく Failure を返す。

### SourceVaultOwnerTicketRatify[] → Association | Failure
仮の承認の一覧を窓に表示し、セキュリティキーの署名 1 回（Action `"RatifyProvisional"`）でまとめて追認する。FE 専用。追認するものが無ければ何もしない。NBAccess の承認対象。
→ `<|"Status" -> "NothingToRatify", "Count" -> 0|>` | `<|"Status" -> "Ratified", "Count" -> n, "Assurance" -> _|>` | `<|"Status" -> "RatifiedNotSaved", ...|>`（追認記録をファイルに書けなかった。同じカーネルで再評価すると署名を求めずに書き直す）| Failure（ダイアログの Failure、`"OwnerTicketRatifyFailed"`、または一覧を読めないとき）

## スケジュール照合

純粋関数・副作用なし。spec 4 / 4.7 の半開区間オーバーラップ意味論を実装する。タイムゾーンはヘッドレス環境の罠を避けるため全コンポーネント抽出で明示する。

### SourceVaultAutoTriggerScheduleMatch[schedule_Association, lastCheck, now] → Association
`(lastCheck, now]` 半開区間内に発火時刻が存在するかを判定する。`lastCheck` / `now` は ISO日付文字列・DateObject・AbsoluteTime のいずれか。Schedule Kind `"Alarm"` / `"CalendarPattern"`（Fields + N週 Interval）/ `"Timer"`（アンカー必須）をサポートする。`"Cron"` も列挙値として受理されるが、`Schedule.NormalizedTo` に事前正規化された `"Alarm"`/`"CalendarPattern"`/`"Timer"` を持たせない限り不一致（Notes: `"CronNotNormalized"`）。
→ `<|"Matched" -> Bool, "FireTimes" -> {ISO...}, "Capped" -> Bool, "Notes" -> {...}|>`

### SourceVaultAutoTriggerNextFire[schedule_Association, from, opts] → String | Missing
`from`（ISO文字列）より後の次回発火時刻を返す。ホライズン内に発火がなければ `Missing["NoFireWithinHorizon"]`。純粋関数・プレビュー用。
→ ISO String | Missing
Options: `"HorizonDays" -> 366` (前向き探索上限日数)

## 条件照合

読み取り専用。spec 5 の Condition DSL を評価する。

### SourceVaultAutoTriggerConditionMatch[condition_Association, context_Association] → Association
Condition DSL ノード（AllOf / AnyOf / Not ブール結合子 + アトム）を評価する。空の AllOf = True、空の AnyOf = False。`SourceVaultEvent` アトムは `context["Events"]`（テスト用合成イベントリスト）または不在時はライブ `SourceVaultSourceEvents[]` ログに対して評価する。spec の EventType 語彙（Updated/Deleted/...）を実際のログ語彙（VersionedUpdate/Retraction/...）にマップし SourceId でフィルタし `context["WatermarkEventId"]` でウィンドウする。他アトム型（SourceVaultPredicate / OrchestratorEvent / ApprovalState / QueueState）と URI→SourceId 解決は未実装（"Notes" に報告）。
→ `<|"Matched" -> Bool, "Notes" -> {...}|>`

context キー: `"Events"` (List, 省略時はライブログ), `"WatermarkEventId"` (String, 省略可・このEventId より後のイベントのみ照合)

EventType マッピング: `"Updated"/"Ingested"` → `{"VersionedUpdate"}`, `"Deleted"` → `{"SourceDeletion","Retraction"}`, `"Retracted"` → `{"Retraction"}`, `"MetadataChanged"` → `{"SchemaChange"}`, `"ClaimChanged"` → `{"ClaimChanged"}`, `"RegistryChanged"` → `{"RegistryChanged"}`, その他 → そのまま（前方互換）

URI→SourceId 解決: `SourceVaultAutoTriggerSourceIdResolver` フックが `Automatic` の場合は組み込みリゾルバーなし（`Missing["NoDefaultResolver"]`）。`SourceVaultAutoTriggerSourcesURIResolver` を割り当てるとオプトインで `SourceVaultSources` 経由の URI→SourceId 解決が有効になる。

例:
```
cond = <|"Combinator" -> "AllOf", "Children" -> {
  <|"Atom" -> "SourceVaultEvent", "SourceId" -> "src-001", "EventType" -> "Updated"|>}|>;
SourceVaultAutoTriggerConditionMatch[cond, <|"WatermarkEventId" -> "evt-42"|>]
```

## 診断ゲート

spec 3.3 に基づくディスパッチ許可判定。判定のみで実行しない。機械ローカル doctor を安全フォールバックとして使用（マルチPC集約は未接続）。

### SourceVaultAutoTriggerDiagnosticsGate[spec_Association, context_Association : <||>] → Association
トリガーがディスパッチしてよいかを診断健全性に基づいて判定する。コンポーネントスコープ（ワークフローが実際に必要とするコンポーネントのみ確認、`DiagnosticsPolicy.RequiredComponents` で明示可能）。`RequiredHealth "OK"` は全コンポーネント OK を要求、`"DegradedAccepted"` は Degraded も許容するが Failing は拒否する。`context["Doctor"]`（テスト用 Association）またはライブ `SourceVaultDiagnosticsLightweightDoctor` を使用する。`RequireDiagnosticsReady -> False` またはシステムドクターワークフロー（`CreatedBy "System"` / `context["Exempt"] -> True`）はゲートをバイパスする。
→ `<|"Allowed" -> Bool, "Reason" -> _, "RequiredComponents" -> {...}, "BlockingComponents" -> {...}, "RequiredHealth" -> _, "DoctorGlobalHealth" -> _|>`

TargetType 別デフォルト RequiredComponents（`DiagnosticsPolicy.RequiredComponents` 未指定時）: `"PureComputation"` → `{"SubprocessPool"}`, `"PromptRoute"` → `{"LicensePool"}`, `"WorkflowTemplate"`/`"WorkflowRoute"` → `{}`（メインカーネル共有ポーリングで動作しプロセス/サブプロセスのスロットを消費しないため）, その他（`"CatalogWorkflow"` を含む） → `{"LicensePool"}`

context キー: `"Doctor"` (Association, 省略時はライブ doctor), `"Exempt"` (Bool)

## per-trigger 評価

### SourceVaultAutoTriggerEvaluateTrigger[spec_Association, context_Association : <||>] → Association
spec 11.1 の完全な per-trigger 決定パイプラインを構成する（Enabled → Owner → Schedule → Condition → DiagnosticsGate → Placement）。純粋関数・IO なし・ディスパッチなし。全チェック通過時にジョブレコード（`Status "Built"`, `Dispatched False`）を構築して返す（実行しない）。最初に失敗したステージで短絡する。`Owner`（trigger 判定/job 作成を所有するPC）と `ExecutionPlacement`（実行できるPC）は別物であることに注意。ジョブ構築は実行PCに限定しない（owner PC が他PC実行のジョブも作る）。実行抑止はディスパッチ側の実行PCゲートで行う。
→ `<|"WouldFire" -> Bool, "Stage" -> _, "Reason" -> _, "Job" -> _ (WouldFireのとき), "ConditionNotes" -> {...}|>`

context キー（全て省略可・安全なデフォルトあり）: `"Now"` (ISO), `"LastCheck"` (ISO), `"MachineTag"` (String), `"Events"` (List), `"WatermarkEventId"` (String), `"Doctor"` (Association)

ステージと短絡条件:
1. `"Enabled"` — `Enabled -> False` で終了（Reason: `"NotEnabled"`）
2. `"Owner"` — OwnerMachineTag 不一致で終了（Reason: `"NotOwnerMachine"`）
3. `"Schedule"` — スケジュール不一致で終了（Reason: `"NoScheduleMatch"`）
4. `"Condition"` — 条件未達で終了（Reason: `"ConditionNotMet"`）
5. `"DiagnosticsGate"` — 診断ゲート拒否で終了
6. `"Placement"` — `SpecificMachine` かつ `RequiredMachineTags` 空で終了（Reason: `"SpecificMachineRequiresMachineTags"`）
7. `"Built"` — 全通過・ジョブ構築（Reason: `"AllChecksPassed"`）

ジョブレコード主要キー: `Type("AutoTriggerJob")`, `TriggerId`, `Target`, `FireTimes`, `DispatchSlotKey`(triggerId@firstFireTime), `MachineTag`, `PlacementMode`, `RequiredMachineTags`（`SpecificMachine` 指定タグ・それ以外は `{}`）, `EligibleHere`（このPCで実行可能か・`EnvironmentIndependent`/自PC指定は True）, `Priority`, `Status("Built")`, `BuiltAtUTC`, `Dispatched(False)`

## ティック / ジョブ管理

### SourceVaultAutoTriggerTick[opts]
有効かつ未失効（AT-1: `ExpiresAt` が未到来。`SourceVaultAutoTriggerExpiredQ` 参照）のトリガーをレジストリから読み込み、ライブコンテキスト（now / per-trigger LastCheck 状態 / ライブソースイベント / 機械ローカル doctor）に対して各トリガーを `SourceVaultAutoTriggerEvaluateTrigger` で評価し、通過したトリガーのジョブを追記専用ジョブログ（`autotrigger/jobs/<machineTag>.jsonl`）に追記し、per-trigger LastCheck 状態を進める。ディスパッチ・実行は行わない。同一 DispatchSlotKey は既存ログに対してデデュープされる。AsyncActive 中は no-op（defers）。初回ティックでは評価ウィンドウが空のため発火しない（`LastCheckOverride` で過去ウィンドウを指定可能）。
→ ティックサマリー Association
Options: `"DryRun" -> False` (True のとき評価のみ・書き込みなし), `"LastCheckOverride" -> Automatic` (ISO文字列で全トリガーの評価ウィンドウ下限を強制・テスト/手動キャッチアップ用)

### SourceVaultAutoTriggerJobQueue[opts] → List
追記専用ジョブログ（自マシン分の `autotrigger/jobs/<machineTag>.jsonl` 全ファイル + 旧共有 `autotrigger/jobs.jsonl`（読み取り専用の履歴）を統合）から構築済みジョブを返す。
Options: `"Status" -> All` (例: `"Built"` でフィルタ)

### SourceVaultAutoTriggerRunHistory[opts] → List
実行ログ（`autotrigger/runs/<machineTag>.jsonl` 全ファイル + 旧共有 `autotrigger/runs.jsonl` を統合）から実行レコードを返す。
Options: `"Status" -> All` (例: `"Completed"` でフィルタ)

## カタログワークフローを特定 PC で実行（CatalogWorkflow）

ワークフロー一覧パネルの slug（生成カタログワークフロー）を選択した PC 上で実行する経路。パネルの実行ボタンは自機なら即時 `SourceVaultRunWorkflowAsync`（外部プロセス・ローカル）、他 PC なら下記でキュー投入し、対象 PC のスケジューラが placement gate で拾って `SourceVaultRunWorkflowAsync` をそのローカルで実行する。WorkflowRoute/WorkflowTemplate（ClaudeRunWorkflow 経路）とは別 executor（カタログ slug は生成 Launch entry で走るため）。TargetType は `"CatalogWorkflow"`（`Target` は `<|"TargetType","TargetId"(=slug),"Form"(既定"run")|>`）。他ディスパッチャは target-type フィルタで CatalogWorkflow を無視し、`SourceVaultAutoTriggerDispatchCatalogRuns` だけが実行する。

### SourceVaultEnqueueWorkflowRun[slug_String, machineTag_String, opts] → Association
「slug を machineTag で実行」の一発ジョブを共有ジョブログに投入する（自己完結・登録トリガー不要・SpecificMachine placement）。パネルの実行ボタンが非自機選択時に呼ぶ。
→ `<|"Status" -> "Enqueued" | "EnqueueFailed", "Slug", "MachineTag", "DispatchSlotKey", "EligibleHere", "Note"|>`
Options: `"Form" -> "run"`
前提: 対象 PC で `SourceVaultAutoTriggerStartScheduler[]` が稼働しているか、下記のヘッドレスディスパッチ（`SourceVaultEnableHeadlessDispatch[machineTag]`）が有効になっていること（どちらも無ければジョブは拾われず待機）。

### SourceVaultRemoteWorkflowResult[dispatchSlotKey_String] → 結果 | Failure | Missing
リモート実行(他PCで実行された CatalogWorkflow)の結果を取り出す。実行PC側は外部ジョブ完了時に output.wxf を共有 `autotrigger/results/<safe-slot>-result.wxf` へ publish し(`iSVATPollCatalogRuns`、tick/Poll 結線)、per-machine runs に `CatalogRunCompleted` / `CatalogRunFailed`(Reason 付き。status.json Failed/Expired・起動後180s status 未出現・TTL 7200s 超)を記録する。ディスパッチ時の失敗（`SubmitFailed`/`NoSlug`、ジョブが起動しなかった場合）で追記される `"Failed"` レコードも終端扱いで、`CatalogRunFailed` と同様に失敗として読まれる（待ち続けて NotFinished にならない）。本関数はどのPCからでも共有結果を import して返す。失敗時は `Failure["CatalogRunFailed", <|Reason, MachineTag, Slug, FinishedAtUTC|>]`（実行PCでの submit 失敗は Reason `"SubmitFailed"` + `"Detail"`、あれば日本語 `"Message"` を持つ）、未完了は `Missing["StillRunning"|"ResultSyncing"|"NotFinished"|"NotFound", slot]`。

### SourceVaultAutoTriggerWatchRemoteRun[dispatchSlotKey, meta] → Association
依頼元PCでリモート実行を監視登録する(ワークフロー一覧パネルがリモート「実行」時に自動登録)。スケジューラ tick(`iSVATPollRemoteWatches`)が統合 runs から終端記録を検出すると、NBAccess final action queue(WriteNotebookCell + TargetNotebook、single committer、CellPrint フォールバック)経由で発行元ノートブックへ書き込む: 完了=評価可能な `SourceVaultRemoteWorkflowResult["<slot>"]` セル、失敗(実行PCでの submit 失敗の Reason/Message を含む)/タイムアウト(`$iSVATRemoteWatchTTLSeconds` 既定 7200s)=赤の Text レポート。tick から生 `NotebookWrite` はしない(externalrunner と同じ single-committer 経路)。meta: `"Notebook"`(NotebookObject)/`"Slug"`/`"MachineTag"`。watch はセッションローカル(FE 再起動で消えるが、結果は Retriever でいつでも取得可)。

### SourceVaultAutoTriggerDispatchCatalogRuns[opts]
このマシンが実行を許可された（placement gate: `RequiredMachineTags` に自機を含む）CatalogWorkflow ジョブを `SourceVaultRunWorkflowAsync` で非ブロッキング起動し、`autotrigger/runs.jsonl` に `CatalogRunSubmitted`（spoken-for な終端 status＝再ディスパッチ抑止）として記録する。オーケストレータ非依存。スケジューラ tick に結線済み（スケジューラ稼働 PC は自機宛の run を自動で拾う）。同一マシン上で FE スケジューラとヘッドレスディスパッチ（下記）が並走しても、per-slot のアトミッククレーム（`autotrigger/claims/<slot>/` ディレクトリのアトミック作成、既存なら失敗＝二重実行しない。TTL 超過時のみスチール可）で二重実行を防ぐ。
Options: `"MaxRuns" -> 4`

プロセス枠ガード: 外部エグゼキュータは独立 wolframscript プロセス＝プロセスライセンス枠を消費する（サブカーネル枠ではない）。枠が満杯（`SourceVaultDiagnosticsLicenseProbe[]["ProcessSlotsFree"] == 0`）だと子プロセスが起動直後に落ち、`status.json`/`output.wxf` を書けず無言の NotReady になる。これを防ぐため、dispatch は claim/実行の前に空き枠を確認し、0 なら claim も run 記録もせず defer（結果に `DeferredLicenseSeatUnavailable` を返し、ジョブは Built のまま＝枠が空いた次の tick で自動再試行、ログもスパムしない）。`iSVATExecuteCatalogWorkflow` にも同じ二重ガードあり。パネルのローカル実行ボタンも実行前に枠 0 を検出してダイアログで停止する。診断未ロード時（`Missing["Unknown"]`）はガードしない（不明で止めない）。

### SourceVaultAutoTriggerPublishCatalogRuns[opts]
このマシンで投入した CatalogWorkflow 実行のための、ステートレスな回収用パブリッシャ。統合実行ログを走査し、終端記録が無く、かつこのカーネルのインメモリ pending マップにも含まれない `CatalogRunSubmitted` スロット（＝ディスパッチ元カーネルが投入後に死亡/再起動した孤児）を検出し、各ジョブディレクトリ（`output.wxf`/`status.json`）を調べて結果を共有バルトへ publish し、終端 `CatalogRunCompleted`/`CatalogRunFailed` レコードを追記する（インメモリのファイナライザ `iSVATPollCatalogRuns` と同じロジックを共有）。実行マシン上のどのカーネルから呼んでも安全。
→ サマリー Association
Options: `"MinAgeSeconds" -> 600` (この秒数未満の新しい submit は対象外・稼働中のライブディスパッチャが先に publish する猶予を確保しリカバリ専用にする), `"MaxRuns" -> 8`

## ディスパッチ

ジョブ/実行ログの多重マシン安全化（phase1.3、spec 3.1.1）: 旧実装の単一共有 `jobs.jsonl`/`runs.jsonl` は複数PCの同時追記で Dropbox 競合コピー→リモート追記の消失を起こした（2026-07-07 実測）。現在は heartbeat と同じ単一ライター原則: 各PCは自分専用の `autotrigger/jobs/<machineTag>.jsonl`（`runs/<machineTag>.jsonl`）にのみ追記し、読み側は全マシンのファイル+旧共有ファイル（読み取り専用の履歴）を統合して読む。ファイル間の順序は問わない（dedup は DispatchSlotKey キー）。

実行PCゲート（spec 7.2.1）: ジョブログは共有バルトルート上にあり全PCのディスパッチャが全 Built ジョブを見る。`PlacementMode -> "SpecificMachine"` のジョブは `RequiredMachineTags` に自マシンのタグを含むPCだけが実行する（大文字小文字無視）。他PCはスキップ（`DispatchJobs` は `"NotEligibleMachine:SpecificMachine"`、`DispatchAsync`/`DispatchWorkflows` は Select で除外）し、ジョブは対象PCのディスパッチャのために Built のまま残る。タグ無しの `SpecificMachine` はどのPCでも実行不可（フェイルセーフ・バリデーションが拒否）。旧バージョンのジョブレコードには `RequiredMachineTags` フィールドが無いため、その場合は trigger spec の `ExecutionPlacement` にフォールバックする。`EnvironmentIndependent` / `WorkerPool` は全PCで実行可能（WorkerPool の負荷分散・failover は未実装）。

### SourceVaultAutoTriggerDispatchJobs[opts]
完了していない Built ジョブ（TargetType によるフィルタなし・全種を対象）を DispatchSlotKey で実行ログデデュープ後にディスパッチする。各ジョブに対して診断ゲートとサブプロセスシート残量（`iSVATSubprocessSlotsFree`、TargetType に関わらず一律チェック）を再確認し、スロットを確保して実行する。TargetType 別の実際の実行方式:
- `"PureComputation"`: サブカーネル（サブプロセスプール、メインカーネル外）でタイムコンストレイント付き実行し、サブカーネルの `$ProcessID` を返してアウトオブプロセス実行を証明する（有界純粋計算のみ）。
- `"PromptRoute"`: SourceVault_promptrouter の既存ゲート済み安全機構（ルート取得 → `iSVPRRouteAutoExecutableQ` による EnvironmentIndependent + head allowlist チェック → 暗号化ペイロードなら復号 → `ReplaySafety` 再検証）を通してからメインカーネルで `ReleaseHold` をタイムコンストレイント付き実行する（Backend `"MainKernelGated"`）。ゲート拒否は `"Blocked"`(Reason `"NotAutoExecutable"`/`"HeadOrSafetyRejected"`)。結果はメタデータのみ記録（Head/Length/ByteCount、内容は保存しない・プライバシー）。promptrouter 未ロード時は `"Skipped"`(Reason `"PromptRouterUnavailable"`)。
- `"WorkflowRoute"`/`"WorkflowTemplate"`: `ClaudeRunWorkflow Async` で非ブロッキングに起動する（`SourceVaultAutoTriggerDispatchWorkflows` と同じ実行経路）。FE 必須ターゲットは `"Deferred"`(Reason `"FrontendRequired"`)。
- それ以外（`"CatalogWorkflow"` 等）: `"ExecutorNotWired:<TargetType>"` として記録するのみ（実行しない・`SourceVaultAutoTriggerDispatchCatalogRuns` 等の専用ディスパッチャを使うこと）。

No LLM / FrontEnd / network / dangerous side effects（PromptRoute はローカル読み取り専用ゲートを通過したものだけを実行）。Placement gate: `ExecutionPlacement` が `"SpecificMachine"` のジョブは `RequiredMachineTags` に自マシンのタグを含むPCのみ実行し（大文字小文字無視）、他マシンはスキップする（`"NotEligibleMachine:SpecificMachine"`、jobs は共有バルトルート経由で全PCに見える）。注意: この関数はスケジューラ tick からは呼ばれない（tick は Poll → Tick → DispatchAsync → DispatchWorkflows → DispatchCatalogRuns の順で、DispatchJobs は含まれない）ため、`"PromptRoute"` の実行にはこの関数の手動呼び出しが必要。
→ ディスパッチサマリー Association
Options: `"DryRun" -> False`, `"MaxJobs" -> 1` (1呼び出しあたりジョブ上限), `"TimeConstraintSeconds" -> 30`

### SourceVaultAutoTriggerDispatchAsync[opts]
非同期対応の Built ジョブをメインカーネルをブロックせずにディスパッチする。各ジョブを持続的クリーンサブカーネル（`ParallelSubmit`、サブプロセスプール）に投入してバックグラウンド実行させ結果ファイルに書き込む。呼び出しは即時リターン。`TargetType "PureComputation"` のみ非同期対応（PromptRoute はメインカーネルゲート・手動のみ）。`SpecificMachine` で `RequiredMachineTags` に自機を含まないジョブは拾わない。完了確認は `SourceVaultAutoTriggerPoll[]` で行う。
→ サブミットサマリー Association
Options: `"MaxConcurrent" -> 1`, `"TimeConstraintSeconds" -> 120`

### SourceVaultAutoTriggerPoll[] → Association
サブカーネルキュー・ワークフロー・カタログ実行・リモート監視を進め、結果が出現したジョブをファイナライズする（Completed/Failed 等を runs に記録してサブカーネルを回収）。TimeConstraint を超えたジョブは TimedOut として記録する。ノンブロッキング。共有ポーリングティックから呼ばれる。
→ `<|"Finalized" -> {...}, "StillRunning" -> {...}, "Subkernel" -> _, "Workflow" -> _, "CatalogPending" -> {...}, "RemoteWatches" -> {...}|>`

### SourceVaultAutoTriggerRunningJobs[] → List
現在実行中の非同期ジョブ（slot / trigger / 経過秒 / time constraint）を返す。

## スケジューラ

claudecode 共有ポーリングベース（`ClaudeRegisterPollingTick`）に乗る。ロード時は起動しない（オプトイン）。`ScheduledTask` は作成しない（ルール 95）。FE main kernel 向けの経路であり、FE を持たないコンピュートノードでは下記のヘッドレスディスパッチモードを使う。

### SourceVaultAutoTriggerStartScheduler[opts]
自動トリガースケジューラを claudecode の共有ポーリングベースに登録する。各発火（`"IntervalSeconds"` でスロットル）は非ブロッキングで: Poll（完了済みジョブ/ワークフロー/カタログ実行/リモート監視のファイナライズ） → Tick（有効トリガー評価・ジョブ構築） → DispatchAsync（非同期対応ジョブをサブカーネルに投入） → DispatchWorkflows（オーケストレータが存在する場合） → DispatchCatalogRuns（自機宛の CatalogWorkflow 実行） → PollCatalogRuns（実行側: 完了結果の共有vaultへの publish） → PollRemoteWatches（依頼側: 完了/失敗の発行元ノートブックへの通知）の順で実行する。`"PromptRoute"`（メインカーネルブロッキング）と `SourceVaultAutoTriggerDispatchJobs`（PureComputation/PromptRoute/Workflow を手動ディスパッチする別関数）はこのティックには含まれない。AsyncActive 中は defers。サブカーネルプールをここで事前起動してティック中のカーネル起動ブロックを防ぐ。claudecode の共有ポーリングベースが不在の場合は登録せず `"ClaudeCodeAbsent"` を返す。
→ `<|"Status" -> "Registered" | "ClaudeCodeAbsent", "Key" -> _, "IntervalSeconds" -> _|>`
Options: `"IntervalSeconds" -> 60`

### SourceVaultAutoTriggerStopScheduler[] → Association
自動トリガースケジューラを共有ポーリングベースから登録解除する。停止時に完了済み非同期ジョブをベストエフォートでファイナライズする（実行中ジョブは次回 Poll / StartScheduler まで追跡継続）。
→ `<|"Status" -> _, "Key" -> _, "StillRunning" -> {...}, "StillRunningWorkflows" -> {...}|>`

### SourceVaultAutoTriggerSchedulerStatus[] → Association
スケジューラが共有ティックに登録されているか・インターバル・最終スケジューラティックサマリー・実行中非同期ジョブを報告する。

## ヘッドレスディスパッチモード（FEなしコンピュートノード向け）

上記スケジューラは FE メインカーネル限定（SourceVault.wl のロードガード）なので、FE を持たないコンピュートノード宛に `SourceVaultEnqueueWorkflowRun` でキューされたジョブは、そのままでは永遠に拾われなかった（2026-07-08 実測）。本レイヤーは SourceVault サービスカーネル（または任意のヘッドレスカーネル）がそれらを安全に拾えるようにする: サブカーネルプール保持なし・登録トリガー評価なし・独自 `ScheduledTask` 登録なし（呼び出し側がペーシング）。実行は `SourceVaultRunWorkflowAsync`（外部プロセス、SeatPriority 90）に委譲し FE 経路と同じ。並走する FE スケジューラとの二重ディスパッチは `SourceVaultAutoTriggerDispatchCatalogRuns` 内の per-slot アトミッククレームで防止する。per-machine オプトイン（既定 off）で、プレーンなサービスカーネルには影響しない。実行スタック（workflowregistry + ClaudeOrchestrator workflow engine、claudecode を連鎖ロード）は該当ジョブが実際に pending のときだけ遅延ロードする。

### SourceVaultAutoTriggerHeadlessDispatchTick[opts]
FEなしカーネル（SourceVault サービス／wolframscript）向けのディスパッチ専用ティック。このマシン宛にキューされた CatalogWorkflow ジョブ（`SourceVaultEnqueueWorkflowRun` 経由）を拾って `SourceVaultRunWorkflowAsync` に委譲し、完了済み実行のファイナライズ/publish も行う。`SourceVaultHeadlessDispatchEnabledQ[]` でゲートされる（`"Force" -> True` でテスト用に上書き可）。該当ジョブが無ければ実行スタックはロードしない（軽量アイドル）。エグゼキュータが登録する外部ジョブ poll のバックグラウンドティックはディスパッチ後に登録解除する（このティック自身が poll を回すため、サービスカーネルに余計な `ScheduledTask` を残さない）。各内部フェーズは個別に `TimeConstrained` される（非中断I/Oでフェーズがハングした場合の事後解析用に、活動中のみ `autotrigger/headless/<machineTag>.stage.json` へ最終到達フェーズを記録する）。
→ ティックサマリー Association（`"EligibleJobs"`, `"ExecStack"`, `"Dispatch"`, `"PendingRuns"`, `"Publish"` を含む）
Options: `"MaxRuns" -> 4`, `"Force" -> False` (`SourceVaultHeadlessDispatchEnabledQ[]` を無視して強制実行・テスト用)

### SourceVaultHeadlessDispatchEnabledQ[] → Bool
このマシンでヘッドレスディスパッチが有効かを返す。優先順位: セッションオーバーライド `$SourceVaultHeadlessDispatch`（True/False）> 共有バルトの per-machine opt-in ファイル `autotrigger/headless/<machineTag>.json`（`SourceVaultEnableHeadlessDispatch` が書き込み、他PCから対象マシンを有効化できる）> False。

### SourceVaultEnableHeadlessDispatch[machineTag_String] / SourceVaultEnableHeadlessDispatch[]
指定マシン（引数省略時は自マシン）をヘッドレスディスパッチにオプトインし、共有バルトに `autotrigger/headless/<machineTag>.json` を書き込む。対象マシンの SourceVault サービスは次回ディスパッチティックでフラグを検知するが、実行スタックはサービス起動時ロードが望ましいため、初回有効化後は対象マシンのサービスを再起動する（`SourceVaultRestartService`）ことを推奨する。
→ ステータス Association

### SourceVaultDisableHeadlessDispatch[machineTag_String] / SourceVaultDisableHeadlessDispatch[]
指定マシン（引数省略時は自マシン）のヘッドレスディスパッチを無効化する。オプトインファイルを `Enabled -> False` で書き換える（監査のため削除ではなく上書き）。次回ティックから反映。
→ ステータス Association

### $SourceVaultHeadlessDispatch
型: `True | False | 未設定`, 初期値: 未設定
ヘッドレスディスパッチのセッションレベルオーバーライド。True/False で強制、未設定なら per-machine opt-in ファイル（`SourceVaultEnableHeadlessDispatch`）に従う。リロードで意図的にクリアされない。

### $SourceVaultHeadlessDispatchIntervalSeconds
型: Number, 初期値: `60`
オプトイン済みマシン上で SourceVault サービスループが `SourceVaultAutoTriggerHeadlessDispatchTick` を呼ぶペーシング（秒）。`SourceVault_servicemanager.wl` が参照する。サービスの PreludeCode で変更する。

## ワークフロー統合

[ClaudeOrchestrator](https://github.com/transreal/ClaudeOrchestrator) へのアダプタ層。オーケストレータシンボルは完全コンテキストパス（``ClaudeOrchestrator`Workflow`...``）で参照する（このファイルはオーケストレータより先にロードされるため）。

### SourceVaultStartWorkflowForAutoTrigger[wid_String, metadata_Association : <||>] → Association
既存の wid を非ブロッキングで起動する（`ClaudeRunWorkflow[wid, "Async"->True]`、即時リターン・共有ポーリングティックで進行）。`SourceVaultStartWorkflowForAutoTrigger[spec_Association, metadata]` は `ClaudeCreateWorkflowNet[spec]` でネットをインスタンス化してから起動する。完了をブロックしない。完了確認は `SourceVaultAutoTriggerPoll[]` / `ClaudeAsyncJobInfo` で行う。
→ `<|"Status" -> _, "WorkflowId" -> _, ...|>`

### SourceVaultAutoTriggerDispatchWorkflows[opts]
Built の WorkflowRoute / WorkflowTemplate ジョブを `ClaudeRunWorkflow Async` で非ブロッキングに起動する（メインカーネル、LicensePool ゲート）。FE 必須ターゲットは延期（ティックから自動実行しない）。SpecificMachine ジョブで自マシンが RequiredMachineTags に含まれないものは対象外。
→ ディスパッチサマリー Association
Options: `"MaxConcurrent" -> 1`, `"TimeConstraintSeconds" -> 600`

### SourceVaultAutoTriggerRunningWorkflows[] → List
自動トリガーが起動しポーリング中のワークフロー実行（wid / trigger / 経過秒）を返す。

## プロンプト → TriggerSpec 変換

spec 10。自然文（日本語 / 英語）を TriggerSpec に変換する。決定論優先で、一般的な形式は LLM 不要（監査可能・ヘッドレステスト可能・プライバシー中立）。

### SourceVaultParseAutoTriggerPrompt[prompt_String, target_Association, opts] → Association
自然文のトリガー依頼を TriggerSpec に変換する。返る TriggerSpec は常に `Enabled -> False`（パース → ユーザー確認 → `SourceVaultRegisterAutoTrigger` → 有効化）。元プロンプトは `PromptSource.OriginalPromptStorage -> "HashOnly"`（SHA256 ハッシュのみ・プライバシー既定）。
→ `<|"Status" -> "OK" | "NeedsClarification" | "Failed", "TriggerSpec" -> spec, "Explanation" -> String, "Questions" -> {...}, "Warnings" -> {...}, "Notes" -> {...}, "Validation" -> _, "NextFirePreview" -> _|>`
Options: `"TimeZone" -> "Asia/Tokyo"`, `"KnownMachineTags" -> Automatic`（Automatic は `SourceVaultAutoTriggerKnownMachineTags[]`）, `"LLMFunction" -> Automatic`, `"Now" -> Automatic`（ISO文字列で再現可能テスト）

`target` は UI 行から渡す（`<|"TargetType" -> "WorkflowTemplate", "TargetId" -> slug|>` 等）。TargetType/TargetId が無い場合は Question `"TargetMissing"` を積む。

決定論レイヤーが解釈する形式:
- スケジュール: `毎週<曜日>HH:MM`・`隔週`/`2週間おき`（anchor 必要・無ければ Question）・`毎日`・`毎朝`(07:00 と仮定・確認 Question)・`毎月D日`・`N時間ごと`・`N分ごと`・ISO datetime/`YYYY年M月D日`（Alarm）・`N時間後`(Timer, anchor=パース時刻)・weekly/daily/every N hours
- 条件: プロンプト内の `sv://` URI（+ `更新`/updated）→ `SourceVaultEvent` Updated 条件（複数 URI は `AnyOf`）
- 配置: 既知マシンタグがプロンプト内に出現、または `<tag>で実行`/`<tag>上で`/`run on <tag>` → `ExecutionPlacement` `SpecificMachine` + `RequiredMachineTags`。sv:// URI の一部であるトークンは除外
- RunPolicy: 優先度語（最優先/critical→Critical、高優先/重要→High、低優先→Low）、`1回だけ`/only once → `MaxRunsPerWindow` 1/Day

スケジュールが解釈できず LLM フックがある場合（Option `"LLMFunction" -> fn` またはフック `SourceVaultAutoTriggerPromptLLM`）のみ、LLM が欠けたスロットだけを埋める。LLM 出力は JSON（spec 10.2）で、RawJSON パース + キーホワイトリスト + `SourceVaultValidateAutoTrigger` を通す（`ToExpression` は絶対に使わない）。

Status 判定: TriggerSpec が invalid かスケジュール未解決 → Question があれば `NeedsClarification`、無ければ `Failed`。Question があれば `NeedsClarification`。それ以外 `OK`。

### SourceVaultAutoTriggerPromptLLM
型: `Automatic | (String -> String)`, 初期値: `Automatic`
設定可能フック（リロードで ClearAll されない）。決定論レイヤーがスケジュールを解釈できない時に `SourceVaultParseAutoTriggerPrompt` が使う `fullPrompt -> jsonString` 関数。プライバシー: プロンプトは private な sv:// URI を含みうるため、クラウドセーフと分かっている場合を除きローカルモデルに配線すること（spec 10.2）。

例:
```
SourceVaultParseAutoTriggerPrompt[
  "毎週金曜日の03:00に、sv://source/blog/foo が更新されていたら起動。ProArtPX13で実行して",
  <|"TargetType" -> "WorkflowTemplate", "TargetId" -> "daily-blog-summary"|>]
(* Schedule=CalendarPattern(Friday 3:00), Condition=SourceVaultEvent(Updated),
   ExecutionPlacement=SpecificMachine{ProArtPX13}, Enabled=False *)
```

## UI 層

### SourceVaultAutoTriggerCapability[spec_Association] → Association
トリガーのリスト表示分類を導出する（spec section 8）。
→ `<|"AutoRunCapability" -> _, "ExecutionMode" -> _, "AutoEligible" -> Bool|>`

TargetType | AutoRunCapability | ExecutionMode | AutoEligible
--- | --- | --- | ---
`"PureComputation"` | `"HeadlessAsync"` | `"別プロセス非ブロック"` | True
`"WorkflowRoute"`/`"WorkflowTemplate"`（FE不要）| `"HeadlessAsync"` | `"別カーネル非ブロック(workflow)"` | True
`"WorkflowRoute"`/`"WorkflowTemplate"`（FE必要）| `"FrontendRequired"` | `"FE必要"` | False
`"CatalogWorkflow"` | `"HeadlessAsync"` | `"別プロセス(カタログ)"` | True
`"PromptRoute"` | `"BlockingSyncUserInitiated"` | `"主カーネル(手動起動)"` | False
その他 | `"Unknown"` | `"不明"` | False

### SourceVaultAutoTriggerListData[] → List
登録済みトリガーごとに UI 用の行 Association を返す（純読み取り・ディスパッチなし）。
各行キー: `TriggerId`, `Name`, `Enabled`, `TargetType`, `TargetId`, `ExecutionMode`, `Placement`（実行PCラベル: `環境非依存` | `pool: <name>` | `固定: <tags>` | `未判定`）, `AutoRunCapability`, `AutoToggle`(ON|OFF|不可), `Priority`, `NextFire`, `LastRunStatus`, `HasError`, `ErrorSummary`（クラウドセーフなメタデータのみ・ルール 90）

### SourceVaultAutoTriggerForTarget[targetType, targetId] → Association | Missing
ターゲットが一致する登録済みトリガーの `SourceVaultAutoTriggerListData` 行を返す（例: カタログスラッグに対する WorkflowTemplate トリガー）。一致するトリガーがない場合は `Missing["NoTrigger"]`。既存のワークフロー / 保存プロンプトリストが per-row で自動実行ステータスを表示するために使用する。NextFire は常に `Missing["NotComputed"]`（`SourceVaultAutoTriggerNextFire` はスケジュールホライズンスキャンで1トリガーあたり~3.5秒かかり、リスト行 × Dynamic 経由で呼ぶと FE 評価予算を超えて `$Aborted` になるため、意図的にスキップしている）。

### SourceVaultAutoTriggerStatusCell[targetType, targetId] → 表示式
そのターゲットのトリガーのコンパクトセル（自動トグルバッジ + 優先度 + 警告アイコン）を描画する。トリガーが登録されていない場合はグレーのダッシュを返す。既存リスト Grid に埋め込む用途向け。`targetType -> "Workflow"` は複合タイプとして扱い、`WorkflowTemplate` → `WorkflowRoute` の順で最初に一致したトリガーを使う（カタログ slug がどちらの TargetType で登録されているか不定なため）。

### SourceVaultAutoTriggerPanel[] → 表示式
登録済みトリガーの Grid を描画する（名前 / 実行モード / 実行PC / 自動実行可否 / 自動トグル状態 / 色付き優先度バッジ / 次回発火 / 最終実行、最終実行失敗時に警告アイコン → クリックでエラーサマリーダイアログ）。[SourceVault_diagnostics](https://github.com/transreal/SourceVault_diagnostics) がロード済みの場合はトップに診断ステータスバンドを表示する。

## フック / 設定可能変数

### SourceVaultAutoTriggerSourceIdResolver
型: `Automatic | (String -> String)`, 初期値: `Automatic`
設定可能フック。`uri -> SourceId` 変換関数。`SourceVaultEvent` 条件が正規 `sv://` URI をイベントログが使う内部 SourceId に照合するために使用する。`Automatic` のとき組み込みリゾルバーなし（URI は URI を直接保持するイベントとのみ一致）。プロデューサーが `SourceVaultAutoTriggerSourceIdResolver = (myResolver[#] &)` で配線する。opt-in で `SourceVaultAutoTriggerSourcesURIResolver` を割り当てることで SourceVaultSources 経由の URI→SourceId 解決が有効になる。

### SourceVaultAutoTriggerSourcesURIResolver[uri_String] → String | Missing
正規 `sv://` URI を `SourceVaultSources` 経由で SourceId に解決する（オプトイン）。URI が見つからない場合・sources listing が利用不可の場合は `Missing` を返す。`SourceVaultAutoTriggerSourceIdResolver = SourceVaultAutoTriggerSourcesURIResolver` で配線することで `SourceVaultEvent` 条件が URI で照合できるようになる（SourceId と URI の対応がバルトで成立することを確認してから有効化すること）。

### SourceVaultAutoTriggerWorkflowResolver
型: `Automatic | (String -> String | Association | $Failed)`, 初期値: `Automatic`
設定可能フック。`slug -> (wid_String | spec_Association | $Failed)` 変換関数。`WorkflowTemplate` の TargetId を `ClaudeRunWorkflow` が実行できる形式に解決する。`Automatic` のとき [SourceVault_workflowcatalog](https://github.com/transreal/SourceVault_workflowcatalog) の `SourceVaultWorkflowCatalogRecord` を参照する。カタログレコードが `"WorkflowId"`（String）を持てば既存 wid として解決、`"WorkflowSpec"`（Association）を持てばインラインスペックとして解決、どちらもなければ FE 必須ノートブックベーステンプレートとして `$Failed` を返す。