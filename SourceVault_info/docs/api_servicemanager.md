## ローカル init / config (§5.2, §5.3)

### SourceVaultLocalConfigRoot[] → String | Failure
`<PrivateVault>/config/local` を返す。`$SourceVaultCoreRoot` または `$SourceVaultRoots["PrivateVault"]` で解決。未解決なら `Failure["PrivateVaultUnresolved", ...]`。

### SourceVaultLoadLocalInit[opts]
`<PrivateVault>/config/local/SourceVaultLocalInit.wl` を UTF-8 で読み込む。存在しなければ fail-closed せず `<|"Status"->"NotFound"|>` を返す(推測 fallback はしない)。
→ `<|"Status" -> "Loaded"|"NotFound"|"LoadError", "Path" -> ...|>`
Options: "Path" -> Automatic (Automatic で標準パス使用、明示パスも可)

### SourceVaultLocalConfigStatus[] → Association
local init の有無と登録済みプロファイル summary を返す。キー: `Status`, `LocalConfigRoot`, `LocalInitPath`, `LocalInitExists`, `SearchProfiles`, `ServiceProfiles`。

### SourceVaultLocalConfigDoctor[opts] → Association
必須 registry (ReleaseContext / SearchBackend / WebServiceEndpoint) の登録状況を点検し不足を報告する。
→ `<|"Status" -> "OK"|"Incomplete", "Missing" -> {...}, "ReleaseContexts", "SearchBackends", "WebServiceEndpoints"|>`

## サービス / エンドポイント / チャネル registry (§5.3, §9.x, §16.8)

### SourceVaultRegisterWebServiceEndpoint[name, spec] → Association
WebService endpoint を登録する。spec 必須キー: `"BindAddress"`, `"Port"`。proxy が参照する任意キー: `"RoutePrefix"`, `"ReleaseContext"`, `"PDFIndexProfile"`, `"AppTitle"`, `"AskPrompt"`, `"ChatModel"`。
→ `<|"Status"->"OK", "Kind", "Name"|>` または `Failure["InvalidSpec", ...]`

### SourceVaultResolveWebServiceEndpoint[name] → Association | Failure
登録済み WebService endpoint を解決する。未登録なら `Failure["UnregisteredProfile", ...]`(fail-closed)。

### SourceVaultRegisterChannelEndpoint[name, spec] → Association
mail / Discord 等のチャネル endpoint を登録する。

### SourceVaultRegisterVoiceBackend[name, spec] → Association
STT/TTS/realtime voice backend を登録する。

### SourceVaultRegisterVRSNSAdapter[name, spec] → Association
VRSNS adapter を登録する。

### SourceVaultRegisterCapabilityProfile[name, spec] → Association
avatar/world capability profile を登録する。ActionGate は `"AllowedActions"`, `"AllowWorldControl"`, `"RequireActionGate"` を参照する。

### SourceVaultRegisterLLMBackend[name, spec] → Association
headless LLM backend を登録する (§16.9.1)。既定は API 直叩き / trusted local server。CLI は HeadlessSafe test 合格時のみ登録可。

### SourceVaultRegisterCaptureSource[name, spec] → Association
audio/camera/screen capture source を登録する (§17.3)。DeviceRef / WindowRef は symbolic ref とし、実デバイス名は private local init で解決する。

### SourceVaultRegisterOutputAdapter[name, spec] → Association
Discord 等の output adapter を登録する (§17.9)。OutputGate / Dispatch が参照するキー: `"Kind"`, `"PrivacyMax"`(既定 0.5), `"ReleaseContextRequired"`(既定 {}), `"AllowedEventKinds"`(既定 All), `"RequireApproval"`, `"AllowRawVisualExport"`, `"WebhookURL"`/`"WebhookRef"`。

### SourceVaultResolveServiceProfile[kind, name] → Association | Failure
ServiceManager registry のプロファイルを解決する。
kind: `"WebServiceEndpoint"` / `"ChannelEndpoint"` / `"VoiceBackend"` / `"VRSNSAdapter"` / `"CapabilityProfile"` / `"LLMBackend"` / `"CaptureSource"` / `"OutputAdapter"`。
未登録なら `Failure["UnregisteredProfile", ...]`(fail-closed)。

### SourceVaultListServiceProfiles[] → Association
全 kind の登録名リストを `<|"WebServiceEndpoint"->{...}, ...|>` で返す。

### SourceVaultListServiceProfiles[kind] → List
指定 kind の登録名リストのみ返す。

### SourceVaultClearServiceRegistry[] → Association
ServiceManager registry を全消去する (テスト / 再 init 用)。→ `<|"Status"->"OK"|>`

## PDFGroupSearchProfile (§19)

### SourceVaultCreatePDFGroupSearchProfile[groupAlias, spec] → Association
PDF グループの検索 service 設定を一つの data object として registry に登録する。spec に QueryScopeResolver / EvidencePolicy / AnswerPolicy 等を inline field として持つ。`"GroupAlias"->groupAlias` が自動付与される。`SourceVaultStartHTTPProxy` の `"PDFGroupProfile"` は `"Port"`, `"ReleaseContext"`, `"PDFIndexProfile"`, `"AppTitle"`, `"AskPrompt"`, `"ChatModel"` を参照する。

### SourceVaultResolvePDFGroupSearchProfile[groupAlias] → Association | Failure
登録済み PDFGroupSearchProfile を解決する。未登録なら Failure(fail-closed)。

### SourceVaultListPDFGroupSearchProfiles[] → List
登録済み PDFGroupSearchProfile の alias リストを返す。

### SourceVaultClonePDFGroupSearchProfile[srcAlias, newAlias, overrides] → Association
`srcAlias` のプロファイルを `newAlias` としてコピーし、`overrides`(Association、省略可 既定 `<||>`)でフィールドを上書きして登録する。src が未登録なら Failure。

## パーソナル config doctor (§5.5)

### SourceVaultNoPersonalConfigDoctor[filesOrDirs, opts]
repository / 配布対象ファイルに個人情報・環境依存値が混入していないか検査する。
検出対象: IPv4 literal (octet 検証, `0.0.0.0`/`255.255.255.255` は除外), localhost:port, Windows/macOS ユーザパス, credential らしき token, 実メールアドレス, private vault root。
ファイル先頭付近(4000字以内)に `doctor:private-design-doc` マーカーがあるファイルは検査対象外。
→ `<|"Status" -> "OK"|"FindingsFound", "Findings" -> {<|"File","Line","Kind","Match"|>...}, "FilesScanned" -> n, "Skipped" -> {...}, "FindingCount" -> n|>`
Options: "MailAllowlist" -> {} (許可するメールアドレスリスト), "Extensions" -> Automatic (既定: {".wl",".wls",".m",".md",".json",".toml",".yaml",".yml"}), "Mask" -> True (マッチ文字列を先頭2文字+`*`に隠す)
例: `SourceVaultNoPersonalConfigDoctor[{"src/", "config.wl"}, "MailAllowlist" -> {"admin@example.com"}, "Mask" -> False]`

## detached service ライフサイクル (§9.3-9.6, §17.8, Phase 2)

### SourceVaultStartService[serviceId, opts]
detached WolframScript service を Windows Task Scheduler 経由で起動する。メイン Mathematica 終了後も service process は heartbeat を更新し続ける。既に Running かつ pid alive なら二重起動しない。それ以外は旧 pid を kill し、未処理 command を削除し、旧 `pid.json`/`heartbeat.json` を `*.prev.json` へ退避してから起動、新 PID の self-report を最大 60 秒待つ。ClaudeRuntime の SeatBroker がロード済みなら起動窓の間だけ席を取る。
→ `<|"Status" -> "Started"|"AlreadyRunning", "ServiceId", "PID", "PreviousPID", "HeartbeatFresh", "RuntimeDir", "Task"|>`(AlreadyRunning 時は Status/ServiceId/PID/RuntimeDir) | `Failure["NoSeat"|"ScheduledTaskRunFailed", ...]`
Options: "Kind" -> "heartbeat" (サービス種別), "HeartbeatIntervalSeconds" -> 1, "PackageRoot" -> Automatic, "PreludeCode" -> "" (run.wls で ServiceMain 直前に実行する任意コード文字列。manifest にも保存)
生成される `run.wls` は `NBAccess`$NBCredentialBackend="SystemCredential"` を設定後、NBAccess_crypto, SourceVault_core, _crypto, _lexical, _searchindex, _kb, _diagnostics, _issues, _anomaly, _slidedeck, _servicemanager, _webingest, _webguard, _contracts, _packageapi, _mcp, _llmlog, _ownerkey, _autotrigger, _provenance, _integrity, _mining, ClaudeOrchestrator_turnwiki の順にロードする(core/searchindex/servicemanager 以外は欠落時 fail-soft)。その後 `$SourceVaultServiceExtraPackages` の追加パッケージを順にロードする。よって service kernel 内では WLMCP・autotrigger・mining 等も利用可能。main kernel の current roots は snapshot として run.wls に注入される(`InjectedRootHash` で検証可能)。

### $SourceVaultServiceExtraPackages
型: List, 初期値: {}
service kernel の起動スクリプトが SourceVault 群の後に追加でロードするパッケージファイル名(`MyPackages` 直下からの相対)のリスト。他パッケージ(例: ResoLoop.wl)がロード時に自分を追加する形で使う。存在しないファイルは黙って飛ばす。反映には service の再起動が必要。

### $SourceVaultWolframScript
型: String, 初期値: 未設定
service 起動に使う wolframscript のパス override。未設定なら環境変数 `WOLFRAMSCRIPT`、`$InstallationDirectory` 配下、PATH の `wolframscript` の順。

### SourceVaultStopService[serviceId, opts]
Stop command を queue に入れて停止を待ち、必要なら Wolfram プロセスであることを検証後に kill する。scheduled task も削除する。
→ `<|"Status" -> "Stopped", "ServiceId", "Killed", "FinalState"|>`
Options: "TimeoutSeconds" -> 10, "Force" -> True (graceful 停止失敗時に kill)

### SourceVaultRestartService[serviceId, opts]
stop してから manifest の `Kind` / `HeartbeatIntervalSeconds` / `PreludeCode` を引き継いで start する。prelude は、`SourceVaultIntegrityLoadVerify` がロード済みなら `"Allow"` のときだけ引き継ぐ(未ロード時は、`$SourceVaultIntegrityLoadVerifyEnforce` が True かつ `$SourceVaultIntegrityBaselineAsAuthorization` が False でない限り引き継ぐ)。root 設定が異なるカーネルから呼ぶと run.wls が誤った roots で再生成される点に注意。
→ start の戻り値。prelude があった場合は `"PreludeDropped"`, `"ManifestVerify"` を追加

### SourceVaultServiceStatus[serviceId] → Association
`pid.json` / `status.json` / `heartbeat.json` から状態を返す。runtime dir が無ければ `<|"ServiceId", "State"->"Unknown", "Exists"->False|>`。
キー: `ServiceId`, `State`, `PID`, `PidAlive`, `HeartbeatCounter`, `HeartbeatAgeSeconds`, `Health`, `Dispatch`, `DispatchTickAgeSeconds`, `DispatchStalled`, `WLMCP`, `RuntimeDir`, `Exists`。
pid が死んでいる/heartbeat が読めなければ `Health` は "Failing"。配車(Dispatch)有効で tick が interval×3+30 秒より古いか直近が Error/TimedOut/ExecStackUnavailable なら "OK" を "Degraded" に落とす。`"WLMCP"` は heartbeat に載る Wolfram MCP バックエンドの状態 (`Enabled` / `Ready` / `Pending` / `Status` / `Tools` / `Layout` / `PacletVersion` / `Reason`)。報告のない古いサービスでは `Missing["NotReported"]`。

### SourceVaultServiceHealth[serviceId] → String
`"OK"` / `"Degraded"` / `"Failing"` を返す(`SourceVaultServiceHealthDetail` の `"Health"`)。閾値は `$SourceVaultHealthThresholds`。`$SourceVaultHealthRequireL2` が True なら `"OK"` は L2(Ping 応答)必須。

### SourceVaultServiceHealthDetail[serviceId] → Association
health 判定の内訳を返す (hardening 02 Inc3)。
→ `<|"Health", "Layer" -> "L2"|"L3"|"L1", "Ping" -> <|"L2", "RTTms" | "Detail"|>, "Base", "WLMCP"|>`(L1 では Ping 無し。L2 必須で不応答なら `"Note"->"QueueUnresponsive"`)
L2 = command queue が実際に応答(真の生存証明)。L3 = heartbeat 進行のみ。L1 = base health が非 OK。ping は `PingIntervalSeconds` キャッシュ (health 連打で queue を叩かない)。`WLMCP` は `SourceVaultServiceStatus` と同じ値で、`SourceVaultSystemDoctor` の `MCPKernels` が読む。

### $SourceVaultHealthRequireL2
型: True | False, 初期値: False
True にすると `SourceVaultServiceHealth` の `"OK"` は L2(Ping 応答)必須になる。heartbeat が進むのに queue 不応答(busy/wedge)なら `"Degraded"`。移行期は False で L3 OK を許す(spec 02 §3.2)。

### $SourceVaultHealthThresholds
型: Association, 初期値: `<|"OKSeconds"->15, "DegradedSeconds"->60, "WatchdogStaleSeconds"->90, "EvalTimeoutSeconds"->5, "EvalCacheSeconds"->30, "PingTimeoutSeconds"->10, "PingIntervalSeconds"->60|>`
health 判定閾値の単一定義 (hardening 02)。WL 側 (ServiceStatus/Health)・watchdog PS1・Python proxy health() の全てがこの値から生成/参照される。生成物 (watchdog.ps1 / proxy config.json) への反映には watchdog 再インストール / proxy 再起動が必要。

### SourceVaultInstallWatchdog[serviceId, opts]
軽量 PowerShell ウォッチドッグを常駐起動する。wscript hidden launcher 経由で一度だけ起動し、while ループで自前 sleep しながら常駐する(フリッカなし)。WL カーネルを spawn しない。heartbeat 失効または crash 検知時に wedge ログを `stdout.wedge-*.log` へ退避し pid kill して既存サービスタスクを再実行(run.wls 再利用=root 再注入なし)。再起動は指数バックオフ(上限 3600 秒)で、5 回連続失敗で GivenUp(健全確認で自動解除)。意図停止(status.State=Stopped)は復活させない。多重常駐は named mutex で 1 本に抑止する。生成した `watchdog.ps1` は `-Once` で単発診断できる。
→ `<|"Status" -> "Installed"|"Error", "ServiceId", "Task", "ServiceTask", "StaleSeconds", "IntervalMinutes", "IntervalSeconds", "Resident", "WatchdogPID", "PS1", "Launcher", "ExitCode"|>` | `Failure["ServiceNotInstalled", ...]`
Options: "StaleSeconds" -> Automatic (`WatchdogStaleSeconds`=90), "IntervalMinutes" -> 2 (ループ巡回間隔)

### SourceVaultUninstallWatchdog[serviceId] → Association
watchdog scheduled task を削除し、常駐 PowerShell プロセスを kill する。

### SourceVaultWatchdogStatus[serviceId] → Association
キー: `ServiceId`, `Task`, `Installed`, `Resident`, `ProcessAlive`, `WatchdogPID`, `RestartCount`(`watchdog.log.jsonl` の件数), `LastRestarts`(末尾最大 5 件)。

### SourceVaultServiceRootHealth[serviceId] → Association
service の root/ユーザが main kernel と整合しているかを返す(spec v6 §3.6/§3.10)。
キー: `ServiceId`, `Exists`, `RootHashMatch`, `MainRootHash`, `ServiceRootHash`, `UserMatch`, `MainUser`, `ServiceUser`, `LocalStatePath`, `LocalStateWritable`, `CoreRootPath`, `Warnings`, `Healthy`。
`RootHashMismatch` = root 変更後の未再起動、`UserMismatch` = `%LOCALAPPDATA%` 分裂の恐れを示す。

### SourceVaultServicePing[serviceId, opts]
Ping command を送り、command queue 経由で Pong を待つ。
→ `<|"Status"->"OK", "Pong"->True, "Result"|>` | `Failure["PingTimeout", ...]`
Options: "TimeoutSeconds" -> 10

### SourceVaultListServices[] → List
自機の `runtime/<MachineTag>/services` 配下の service の状態 (`SourceVaultServiceStatus`) を返す。

### SourceVaultListRuntimeMachines[opts] → List
この共有 vault を実際に使っている PC の machine tag 一覧を返す。根拠は `runtime/` ツリー: 各 PC は services/proxies を `runtime/<machineTag>/` 配下に namespacing するため、`runtime/` 直下のサブディレクトリのうち共有/レガシー予約名(`locks` / `proxies` / `services`)を除いたものが実 PC。自機 tag は runtime dir が未生成でも必ず含める。手動レジストリ(diagnostics/machines)ではなく実在の runtime を正本とするので、登録漏れや古いテストエントリを返さない。
Options: "Details" -> False (True で `<|"MachineTag", "IsSelf", "HasServices", "HasProxies"|>` の一覧)

### SourceVaultServiceLogs[serviceId, opts] → List
`service.log.jsonl` の event を先頭(古い順)から返す。
Options: "Limit" -> 100 (整数以外なら全件)

### SourceVaultTailServiceLog[serviceId, n:20] → List
`service.log.jsonl` の末尾 n 件を返す。

### SourceVaultSendServiceCommand[serviceId, command] → Association | Failure
command(Association、`"Command"` キー必須)を queue に書く。
→ `<|"Status" -> "Queued", "CommandId", "ServiceId"|>`
service が受け付ける `"Command"`: "Ping", "Echo"("Payload"), "Stop", "Http", "Search"("ReleaseContext" 必須, "Query", "PDFIndexProfile", "Limit"), "MCP"("Method", "Params"), "WLMCP", "WLMCPStatus", "MCPGrantSelfTest", "LocalVoiceSearch"("Query", "Kinds", "ReleaseContext", "Group", "Filters", "Limit"->3, "KB"), "LocalVoiceWebSearch"("Query", "MaxResults"->5, 1-10 に clip), "SlideDeckLookup"("Title"|"Query", "IncludeTalk"->True), "SlideDeckList", "WebSearchSubmit", "WebJobStatus"("JobId"), "WebJobResult"("JobId"), "AddReferenceEvent"。未知は `<|"Status"->"UnknownCommand"|>`。

### SourceVaultServiceCommandResult[serviceId, commandId] → Association
→ `<|"Status" -> "Done", "Result"|>` または `<|"Status" -> "Pending"|>`

### SourceVaultPruneServiceCommands[serviceId, opts]
処理済みの命令(runtime の `commands/done`)のうち保持日数より古いものと、1 時間より古い書きかけの一時ファイルを消し、件数を返す。ファイル名と更新時刻のみを見て内容は読まない。service のループが `$SourceVaultCommandPruneIntervalSeconds` 秒ごとに同じ処理を自動で行う。
→ `<|"Status" -> "OK"|"Partial"|"NoDoneDir", "Deleted", "Failed", "Kept", "Remaining", "Seen", "DryRun", "RetentionDays", "Seconds"|>`(NoDoneDir 時は Status/Deleted) | `Failure["BadRetention", ...]`(1 未満)
Options: "RetentionDays" -> Automatic (`$SourceVaultCommandRetentionDays`), "MaxSeconds" -> 20 (1 回の作業の上限秒), "DryRun" -> False (True で削除せず件数のみ)

### $SourceVaultCommandRetentionDays
型: Number, 初期値: 3
処理済みの命令を残す日数。

### $SourceVaultCommandPruneIntervalSeconds
型: Number, 初期値: 600
service のループが処理済みの命令を片づける間隔の秒数(初回は起動の約 2 分後)。

### SourceVaultRecoverServices[opts]
status が Running だが pid が死んでいる孤児 service を Crashed に更新する。
→ `<|"Status"->"OK", "Recovered"->{serviceId...}|>`
Options: "Kill" -> False (定義のみで、現実装は参照しない。usage 文では True で pid 同一性確認後に kill とあるが未実装)

### SourceVaultServiceDoctor[serviceId] → Association
runtime dir / manifest / run.wls の有無を点検する。
→ `<|"Status"->"OK"|"Issues", "ServiceId", "Issues"->{"RuntimeDirMissing"|"ManifestMissing"|"RunWlsMissing"...}, "Detail"->ServiceStatus|>`

### SourceVaultServiceMain[kind, serviceId, opts]
detached service process 側の runner entrypoint。生成された `run.wls` から呼ばれる。pid/status/heartbeat を書き、command queue を処理し、Stop で終了する。メインカーネルから直接呼ばない(`SourceVaultStartService` 経由)。
Options: "HeartbeatIntervalSeconds" -> 1, "MaxSeconds" -> Automatic (安全弁。Automatic は無制限)

### SourceVaultServiceRuntimeDir[serviceId] → String | Failure
service の runtime directory `<CoreRoot>/runtime/<MachineTag>/services/<serviceId>` を返す。machine tag は `$MachineName` の英数・`-`・`_` 以外を `-` に置換したもの。マシン固有状態を machine 層で分け、Dropbox 共有 vault でも別マシンと衝突しない。`runtime/locks` はクロスマシン排他のため共有。
自機の毎回の heartbeat と `stdout.log` は Dropbox 外の `<LocalState>/runtime/<hash>/(services|proxies)/<id>/` に置き、runtime dir 側の `heartbeat.json` は内部変数 `$SourceVaultHeartbeatSyncSeconds`(既定 10)秒ごとの写し。読む側は新しい方を読む。LocalState 未解決時は runtime dir のみ。

### SourceVaultServiceInteractiveLease[opts] → Association | Failure
低遅延の応答が要る対話クライアントが居ることを service へ知らせる lease(runtime dir の `interactive.lease.json`)を張り直す。lease が生きている間、service loop は長時間の保守フック(reference rollup / llmlog ingest / diagnostics ingest / 来歴台帳 tick / issue 転送 / Cane anomaly / capbroker prune / TurnWiki 維持)を見送り、`commands/` の処理を優先する。service loop は単一スレッドで保守フック中は `commands/` が読まれないため。見送られたフックは `last*Abs` を進めないので、lease が切れた次の tick で発火する。
→ `<|"Status" -> "Held" | "Released", "ServiceId", "Path", "TTLSeconds"(Held のみ)|>`
Options: "ServiceId" -> Automatic (`$SourceVaultMCPServiceId`), "Seconds" -> 120 (TTL。10-600 に clip), "Holder" -> "Interactive" (名乗り), "Release" -> False (True で即時解放 = ファイル削除)
TTL は短く、保持者が張り直し続ける前提。保持者が落ちれば TTL 経過で自動的に切れる。鮮度判定は lease ファイルの更新時刻で行う。

### SourceVaultServiceInteractiveLeaseActiveQ[opts] → True | False
対話 lease が生きているかを返す。
Options: "ServiceId" -> Automatic

### $SourceVaultStreamSweepIntervalSeconds
型: Number, 初期値: 未設定(既定 300)
service loop が `SourceVaultReleaseFileStreams[]` を呼び vault 配下の開きっぱなし stream を強制 Close する間隔秒。開いたハンドルは Dropbox 同期を止め conflicted copy の原因になる。

### $SourceVaultServiceFastPoll
型: True | False, 初期値: True
True のとき service loop は heartbeat 間隔の待ち時間に `commands/` を短周期で覗き、届いた command を即処理する(取り込み遅延が最大 1 秒から ~50ms)。False で tick 境界でのみ処理する。

### $SourceVaultServiceFastPollSeconds
型: Number, 初期値: 0.05
fast poll の周期秒。

## service loop の周期処理(内部動作)

各フックは所有パッケージがロード済みのときのみ呼ばれ、TimeConstrained と Abort 吸収で保護される。フック内の `$SourceVaultPrincipal` は Service。反映には service 再起動が必要。
- 起動時: stale web job の回収、reference rollup、Claude Code ログ ingest、WLMCP サブカーネル起動、メール構造化索引の事前構築(`$SourceVaultServiceMailStructWarm`)、配車有効機では実行 stack の preload。
- 毎 tick: command 処理、WLMCP poll、web job pump。
- lease 中は見送り: reference rollup(`$SourceVaultRollupIntervalSeconds`)、llmlog ingest(`$SourceVaultClaudeCodeIngestIntervalSeconds`)、診断 spool ingest・来歴台帳 `SourceVaultIntegrityServiceTick`・issue outbox 転送(`$SourceVaultDiagIngestIntervalSeconds`、既定 60)、Cane anomaly、capbroker prune、TurnWiki 維持。
- lease に関係なく実行: headless dispatch、stream sweep、処理済み command の片づけ。
- 停止時: `SourceVaultProvCheckpoint["Reason"->"ServiceStop"]`。

### $SourceVaultCaneAnomalyTickIntervalSeconds
型: Number, 初期値: 未設定(既定 600)
`SourceVaultCaneAnomalyScheduleTick`(SourceVault_anomaly.wl)を呼ぶ判定周期。実行間隔は anomaly profile の ScheduleSpec(owner 登録・既定 off)が決める。observe-only(I-16)、300 秒で打ち切り。Ran/Reused/RunFailed/Error/TimedOut のみ `CaneAnomalyScheduleTick` として log。

### $SourceVaultCapBrokerPruneIntervalSeconds
型: Number, 初期値: 未設定(既定 3600)
`SourceVaultPruneCapBroker["DryRun"->False, "GraceSeconds"->300]` を呼ぶ間隔。用済みの prepared(consumed/期限切れ)と lease(consumed|revoked かつ期限切れ)を GC し、TotalPruned>0 のときだけ `CapBrokerPruned` を log。

### $SourceVaultTurnWikiTickIntervalSeconds
型: Number, 初期値: 未設定(既定 600)
`ClaudeOrchestrator`TurnWiki`ClaudeTurnWikiMaintainTick["MaxFail"->3, "MaxPass"->2]` を呼ぶ判定周期(720 秒で打ち切り、初回は起動 1 周期後)。発火可否は tick 内部が判定する。LLM 呼び出し中は heartbeat が最大 8 分止まる。状態は heartbeat の `"TurnWiki"` に載る。

### $SourceVaultHeadlessDispatchIntervalSeconds
型: Number, 初期値: 未設定(既定 60)
headless dispatch(opt-in マシンのみ。`SourceVaultAutoTriggerHeadlessDispatchTick`、120 秒で打ち切り)の間隔。状態は heartbeat の `"Dispatch"`(Enabled, LastTickAtUTC, Counter, IntervalSeconds, LastStatus, EligibleJobs)に載る。

## Python HTTP リバースプロキシ

SocketListen が headless で不可なため Python proxy を edge に置く。proxy code は SourceVault data として保存し、起動時に materialize + digest 検証して実行する。

### $SourceVaultPython
型: String | Automatic, 初期値: Automatic
python 実行ファイルのオーバーライド。Automatic で PATH 上の `python3`/`python` を解決する(WindowsApps の stub より実体を優先)。

### SourceVaultPublishProxyCodeSnapshot[opts] → Association
組込みの proxy Python ソースを immutable snapshot(`SourceVaultProxyCode`)として vault に保存する。alias: `"sv-http-proxy"`。
→ `<|"Status", "Ref", "Digest", "CodeSHA256"|>`

### SourceVaultMaterializeProxyCode[targetDir, opts]
proxy code を `targetDir/proxy.py` へ出力し SHA256 を検証する。不一致なら fail-closed。
→ `<|"Status"->"OK", "Path", "CodeSHA256"|>` | `Failure["ProxyCodeMissing"|"ProxyCodeDigestMismatch", ...]`
Options: "CodeRef" -> Automatic (Automatic で組込みソース、snapshot ref 指定も可)

### SourceVaultStartHTTPProxy[serviceId, opts]
serviceId の WL service を front する Python HTTP proxy を detached 起動する(旧 proxy は kill)。stdlib のみで `/sv/health` `/sv/search` `/sv/admin/status` 等を提供する。gate は WL service 側。proxy は status/heartbeat の直読みと command queue 中継のみで raw vault を公開しない。
→ `<|"Status"->"Started", "ServiceId", "PID", "Port", "ProxyDir", "Python", "CodeSHA256", "HealthURL"|>` | `Failure["ProxyPortRequired"|"ProxyTaskRunFailed", ...]`
Options: "Port" -> None (整数。"EndpointProfile" か "PDFGroupProfile" でも供給可), "EndpointProfile" -> None (WebServiceEndpoint 名。指定時は profile の Port/RoutePrefix/BindAddress が直接指定より優先), "RoutePrefix" -> "/sv", "ReleaseContext" -> None, "PDFIndexProfile" -> None, "Bind" -> "127.0.0.1", "CodeRef" -> Automatic, "SearchTimeoutMs" -> 8000, "AppTitle" -> Automatic, "AskPrompt" -> Automatic, "ChatModel" -> Automatic, "PDFGroupProfile" -> None (未設定項目を埋める。優先順は 直接 > endpoint > group > 既定), "OwnerIPs" -> Automatic (`$SourceVaultOwnerIPs`), "BillingAllowed" -> Automatic (`$SourceVaultBillingAllowed`), "AllowOwnerSubscription" -> False (True かつ Bind が 127.0.0.1/::1/localhost のときのみサブスク CLI 可), "MCPToken" -> None (None/Automatic はトークン無し), "MCPTimeoutMs" -> 60000

### SourceVaultStopHTTPProxy[serviceId] → Association
proxy を pid と設定 port の LISTENING プロセスの両方で kill し、scheduled task を削除する。→ `<|"Status", "ServiceId", "Killed"|>`

### SourceVaultHTTPProxyStatus[serviceId] → Association
→ `<|"ServiceId", "PID", "PidAlive", "State" -> "Running"|"Stopped", "Port", "RoutePrefix", "ProxyDir", "Exists"|>`(dir が無ければ State "Unknown", Exists False)

### SourceVaultProxyRuntimeDir[serviceId] → String
proxy の runtime directory `<CoreRoot>/runtime/<MachineTag>/proxies/<serviceId>` を返す。

## MCP サーバ起動/停止 ラッパー

WL service + HTTP/MCP proxy を一括制御する便利ラッパー。claudecode がロード済みならパレットのサービストグル(Id `"sourcevault-mcp"`)も自己登録する。

### $SourceVaultMCPServiceId
型: String, 初期値: "sourcevault"
MCP サーバの既定 serviceId。

### $SourceVaultMCPPort
型: Integer | Automatic, 初期値: Automatic
MCP proxy の既定ポート。Automatic で既存 `proxy.config.json` から解決、無ければ 8731。SearXNG(8888)/LM Studio(1234) と衝突しない値を設定する。

### $SourceVaultMCPToken
型: String | None | Automatic, 初期値: Automatic
`/sv/mcp` の既定トークン。Automatic で既存設定から解決、無ければ None(localhost 無認証)。文字列なら `X-SourceVault-Token` ヘッダで要求する。

### $SourceVaultServiceMailStructWarm
型: Automatic | True | False, 初期値: Automatic
service の起動時(ループの前)にメールの構造化の索引を作るかのトグル(2026-11-30 B2)。Automatic = serviceId `"sourcevault"` のみ / True = 常に / False = 作らない(最初の MCP 要求で予約し、ループの保守フックが作る)。どの設定でも service では MCP の要求の中で索引を作らない(`$SourceVaultMailStructDeferBuild`)。

### $SourceVaultServiceWLMCPEnabled
型: Automatic | True | False, 初期値: Automatic
Wolfram AgentTools MCP(`/wl/mcp`)を SourceVault サービスに集約する機能のトグル。Automatic = serviceId `"sourcevault"` のみ有効 / True = 常に有効 / False = 無効。有効時、サービスは起動時に永続サブカーネル(サブプロセス枠。プロセス席を消費しない)を温め、proxy の `/wl/mcp` への JSON-RPC を AgentTools handleMethod で処理する。評価はサブカーネル内(非ブロッキング・資格情報カーネルから隔離)。状態確認は command `"WLMCPStatus"`、または `SourceVaultServiceStatus[serviceId]["WLMCP"]`(無効なら `<|"Enabled" -> False|>`)。

### SourceVaultStartMCP[opts] → Association
WL service を確保し(State Running かつ PidAlive でなければ起動)、`/sv/mcp` を公開する Python proxy を起動する。
→ `<|"Status"->"Started", "ServiceId", "Port", "Url", "TokenRequired", "Service", "Proxy"|>`
Options: "ServiceId" -> Automatic (`$SourceVaultMCPServiceId`), "Port" -> Automatic (`$SourceVaultMCPPort`), "MCPToken" -> Automatic (`$SourceVaultMCPToken`), "RestartService" -> False

### SourceVaultStopMCP[opts] → Association
MCP の proxy と WL service を停止する。→ `<|"Status"->"Stopped", "ServiceId", "Proxy", "Service"|>`
Options: "ServiceId" -> Automatic

### SourceVaultMCPRunningQ[opts] → True | False
proxy の `/sv/health` が `ok` かつ `healthState=="OK"` を返すか(背後の service kernel まで健全か)を判定する。proxy が listen しているだけでは False。pid は見ない。
Options: "ServiceId" -> Automatic

### SourceVaultMCPStatus[opts] → Association
→ `<|"ServiceId", "Running", "ServiceState", "ProxyState", "ProxyPidAlive", "Port", "Url"|>`
`"Running"` は `SourceVaultMCPRunningQ`。`"ProxyState"` / `"ProxyPidAlive"` は pid ベース。PidAlive だが Running 偽なら stale/再利用 pid か service kernel の不調。
Options: "ServiceId" -> Automatic

### claudecode CLI MCP 自己登録(内部動作)
パッケージロード時、SourceVault MCP は claudecode の package-neutral CLI MCP レジストリ(`ClaudeRegisterCLIMCPServer`)へ自己登録される(claudecode は SourceVault に依存しない弱参照)。`SourceVaultMCPRunningQ` が真の間だけ `/sv/mcp` の URL(+トークンがあれば `X-SourceVault-Token` ヘッダ)を返し、停止中は None(CLI は MCP なし)。headless `claude --print` は対話承認できないため、pre-allow される情報取得系 tool のみが有効: `sourcevault_catalog/search/get/commit_log/directives/fs_list/fs_read/web_search/request_access/access_status/oops_status/oops_search_threads/oops_thread/mail_status/mail_search_threads/mail_thread`(各 `sourcevault_` 接頭辞)。deposit/workflow_write 等の書き込み系は含まれない。
外部パッケージが `SourceVaultMCPRegisterTools` で tool を `$SourceVaultMCPExternalTools` に登録している場合、その `AllowedTools` と `PromptDirective`(String または 0 引数 Function)がこの登録に合流する。

### SourceVaultRefreshCLIMCP[]
headless claude CLI 向けの MCP 登録をやり直す。外部パッケージが `SourceVaultMCPRegisterTools` で tool を足した後に呼ぶと、その `AllowedTools` / `PromptDirective` が合流する。claudecode 未ロードなら `Missing["NoClaudeCode"]`。

## Wolfram AgentTools MCP 集約(WLMCP、プロセス席 3→2 統合)

proxy は `/sv/mcp` に加えて **`/wl/mcp`**(+`/wl/health`)を公開する。`/wl/mcp` への JSON-RPC は Command `"WLMCP"` としてファイルキュー経由でサービスカーネルへ渡り、サービスカーネルが抱える**永続サブカーネル**内の AgentTools `handleMethod` で処理される。旧 wlmcp-gateway(9701、専用 `StartMCPServer` カーネル=独立プロセス 1 席)の置換で、定常のプロセス席は FE + サービス = **2 席**になる。
- **仕組み**: AgentTools の `startMCPServer` は init 部と stdio While ループが分離可能(paclet 2.1.21 / 2.2.0 実測)。init をサブカーネル内で再現し(AgentTools 内部は完全修飾参照。Begin トリックは別コンテキストのヘルパに空シンボルを intern するため不可)、メッセージごとに `handleMethod` を呼ぶ。paclet のレイアウトは起動時に判定する: `"Server"`(2.2.0 以降。`StartMCPServer`` 文脈が無くなり、`Wolfram`AgentTools`Common`` の `initializeServerState` / `handleMethod` を使い、応答は `sanitizeResponse` を通して返す)、`"StartMCPServer"`(2.1.x。実装は `Wolfram`AgentTools`StartMCPServer`Private``)。どちらでもなければ init は Ready=False(fail-soft)。
- **init の結果**: `<|"Status" -> "Initialized"|"InitFailed", "Tools" -> ツール数(取れなければ -1), "Layout" -> "Server"|"StartMCPServer"|"Unknown", "PacletVersion" -> AgentTools の版|>`。失敗時は `"Reason"`: `"UnknownPacletLayout"` / `"NoTools"` / `"StateInitFailed"`。サブカーネルを起動できなければ `"Status" -> "LaunchFailed"`、init が値を返さなければ `"InitException"`、未試行は `"NotAttempted"`。結果はサービスログ(`WLMCPInitialized` / `WLMCPInitFailed`)に残る。
- **非ブロッキング**: WLMCP command は deferred(受付時に done を書かず `ParallelSubmit`、tick の poll が結果 WXF を検出して done を書く)。評価中も `/sv/health`・`/sv/mcp` は応答する。サブカーネルの状態は評価間で維持される。
- **隔離/回復**: 任意コード評価は資格情報を持つサービスカーネルでなくサブカーネルで走る。pending が `$iSMWLMCPHardTTLSeconds`(内部、240 秒)超で wedge 扱い=タイムアウトエラー応答+サブカーネル再生成(次のリクエストで再初期化。それまで heartbeat の `Ready` は False、`Status` は前回の `"Initialized"` のまま)。init 失敗時は Ready=False で各リクエストに明示エラー。エラーは JSON-RPC code -32000、文面は `WLMCP backend unavailable: <Status>`、init が Reason を返していれば ` (<Reason>, AgentTools <版>)` が付く。
- **トグル/観測**: `$SourceVaultServiceWLMCPEnabled`。Command `"WLMCPStatus"` → `<|"Status", "Ready", "Init", "Pending", "Kernels", "AtUTC"|>`(`Init` は init の結果)。heartbeat の `"WLMCP"` には有効時 `<|"Enabled" -> True, "Ready", "Pending", "Status", "Tools", "Layout", "PacletVersion", "Reason"|>`(init 結果にあるキーのみ)、無効時 `<|"Enabled" -> False|>`。`SourceVaultServiceStatus` / `SourceVaultServiceHealthDetail` / `SourceVaultSystemDoctor` はこれを読むのでラウンドトリップ不要。
- **クライアント**: `.claude.json` / `.codex/config.toml` の Wolfram MCP を `http://127.0.0.1:8731/wl/mcp` へ。
- **運用注意**: `SourceVaultStopService` は scheduled task も削除する。run.wls を再生成せずに再起動するには task を再作成して `/Run` する(run.wls は roots 注入済みスナップショット。root 設定が異なるカーネルから `RestartService` すると誤った roots で再生成される)。

## チャネルパイプライン / mail / Discord / OutputGate (§9.8, §13, §17.9)

### SourceVaultMakeQuestionEnvelope[channel, inputText, opts] → Association | Failure
統一入力 QuestionEnvelope を作る(§9.8)。channel: `"Web"` / `"Mail"` / `"Discord"` / `"Voice"` / `"VRSNS"`
→ `<|"EnvelopeId", "InterfaceVersion"->"QuestionEnvelope/1", "Channel", "InputText", "Requester", "Audience", "ReleaseContextRef", "LatencyProfile", "AllowedIndexes", "PDFIndexProfile", "CreatedAtUTC"|>`
Options: "ReleaseContext" -> None (必須。文字列以外なら `Failure["ReleaseContextRequired", ...]`), "Audience" -> Missing["Anonymous"], "LatencyProfile" -> Automatic (Web→"RealtimeWeb", Mail→"MailReplyDraft", Discord→"ChatReply", Voice→"VoiceUltraLowLatency", VRSNS→"VRSNSRealtime", 他→"RealtimeWeb"), "AllowedIndexes" -> {}, "PDFIndexProfile" -> None, "Requester" -> Missing["Anonymous"]

### SourceVaultAnswerChannelQuery[envelope, opts] → Association | Failure
envelope を gate 済み `SourceVaultSearch` で検索し evidence draft 化する。LLM は呼ばない。検索対象は `AllowedIndexes` の最初の文字列、無ければ `PDFIndexProfile`(どちらも無ければ `Failure["NoSearchTarget", ...]`)。Decision は Mail が `"NeedsHumanReview"`、他は結果ありで `"Answered"`、なしで `"NoAnswer"`。
→ `<|"Decision", "Channel", "ReleaseContextRef", "AnswerDraft" -> <|"Text", "RequiresHumanReview", "Generator", "LLMUsed"->False|>, "Evidence", "Citations", "ResultCount", "EnvelopeId"|>`
Options: "Limit" -> 10

### SourceVaultMakeMailReplyDraft[envelope, opts] → Association | Failure
Channel を Mail にして draft を作り `"AutoSend"->False` を付ける。自動送信は一切しない(§13 Phase 6)。opts は `SourceVaultAnswerChannelQuery` へ渡る。

### SourceVaultEvaluateOutputGate[draft, adapterName, opts] → Association | Failure
登録済み OutputAdapter 名に対し出力可否を判定する(§17.9)。draft の `"PrivacyLevel"`(既定 0.)と `"ReleaseContexts"`/`"ReleaseContextRef"` を参照。
→ `<|"Decision" -> "Permit"|"NeedsApproval"|"Deny"|"RedactRequired", "Why", "Adapter", "EventKind"|>`
Options: "EventKind" -> "ResponseDraft", "HasRawMedia" -> False

### SourceVaultDispatchOutput[draft, adapterName, opts] → Association | Failure
OutputGate を通して出力する。adapter Kind が "Mail"/"MailDraft" なら送信しない。実送信は Kind `"DiscordWebhook"` かつ (gate Permit または "Approved") かつ "ReallySend" のときのみ。本文は draft の `"Text"` か `"AnswerDraft"` の `"Text"`。
→ `<|"Status" -> "Denied"|"RedactRequired"|"DraftOnly"|"NeedsApproval"|"NoWebhookURL"|"Sent"|"SendFailed"|"Prepared", "Sent", "Gate"|>`(DraftOnly は "Draft" 付き)
Options: "Approved" -> False, "ReallySend" -> False, "EventKind" -> "ResponseDraft", "HasRawMedia" -> False

## ActionDraft / ActionGate (§9.9, §16.2)

### SourceVaultMakeActionDraft[kind, payload, opts] → Association
ActionDraft を作る(§9.9)。kind: `"Speak"` / `"Gesture"` / `"Expression"` / `"Move"` / `"ShowPanel"` / `"CallTool"`
→ `<|"ActionId", "Kind", "Payload", "Target", "Audience", "ReleaseContextRef", "CapabilityProfileRef", "EvidenceRefs", "RequiresApproval", "CreatedAtUTC"|>`
Options: "CapabilityProfile" -> None, "Audience" -> Missing["Anonymous"], "ReleaseContext" -> None, "Target" -> <||>, "EvidenceRefs" -> {}

### SourceVaultEvaluateActionGate[actionDraft, opts] → Association | Failure
capability profile に基づき action 可否を判定する(opts は受理するが現実装は参照しない)。profile 未指定、`AllowedActions` 外、world 変更(Move/CallTool/WorldControl)で `AllowWorldControl` 無しは Deny。許可された world 変更、および `RequireActionGate`(既定 True)下の Speak 以外は RequiresApproval。
→ `<|"Decision" -> "Permit"|"RequiresApproval"|"Deny", "Why", "Kind", "ActionId", "CapabilityProfileRef"|>`

### SourceVaultListCaptureSources[] → List
登録済み capture source 名を返す。

### SourceVaultTestCaptureSource[name] → Association | Failure
capture source プロファイルの解決可否を fail-closed で点検する(実 capture はしない)。→ `<|"Status", "Name", "Kind", "HasSymbolicDeviceRef", "Note"|>`

## マルチモーダル ingest / live session (§17, Phase 7b)

### SourceVaultIngestCapturedMedia[sessionId, kind, data, opts]
capture 由来データを vault に取り込み MultimodalEvent を append する(§17.4, §17.11)。data が `ByteArray` なら content-addressed blob に commit(PersistRaw->True 時。False なら BlobRef は `Missing["NotPersisted"]`)、`String` なら Text として記録、他は `Failure["UnsupportedMediaData", ...]`。実 ffmpeg/ASR driver はこの関数を呼ぶ。
Options: "PersistRaw" -> True, "SourceRef" -> None, "Tags" -> {}, "State" -> "Captured", "PrivacyLevel" -> Automatic (`SourceVaultMediaPrivacyDefault[kind]`)

### SourceVaultUpdateLiveSummary[sessionId, summary] → Association
live summary pointer を更新し `SystemSummary` event を残す(§17.6)。→ `<|"Status", "SessionID", "Sequence"|>`

### SourceVaultGetLiveSummary[sessionId] → Association
→ `<|"SessionID", "Summary", "Sequence"|>`(未設定なら Summary は `Missing["NoSummary"]`、Sequence 無し)

### SourceVaultGetLiveEvents[sessionId, opts] → List
session の MultimodalEvent を返す(§17.7)。opts は `SourceVaultSessionEvents` へ渡る。

### SourceVaultGetLiveTranscript[sessionId] → String
Kind "ASRTranscript" の event の Text を空白で連結して返す。

### SourceVaultAskLiveSession[sessionId, question, opts]
UserQuestion を記録し SessionCommand event を enqueue する(§17.7)。メインカーネルは LLM を直接呼ばず service 側が処理する。→ `<|"Status"->"Queued", "SessionID", "CommandRef"|>`
Options: "ReplyTarget" -> "MainKernelQueue", "UseRecentSeconds" -> 600

### SourceVaultRegisterMultimodalWorkflow[name, spec] → Association
multimodal workflow を登録する(§17.6)。既定で `"PresentationListenerCompat-v1"` が登録済み(Input: Audio->"SegmentedWhisper", Visual->"PeriodicFrameWithChangeDetection"; TranscriptPostprocess->"ASRCorrection"; Output->{"SourceVaultEvent","NotebookSummary"}; LatencyProfile->"PresentationSummary")。

### SourceVaultListMultimodalWorkflows[] → List
登録済み multimodal workflow 名を返す。

### SourceVaultSchedulePostprocess[sessionId, spec]
後処理(ASRImprove / Summary / PurposeIndexBuild 等)を `PostprocessScheduled` event(既定 `"Priority"->"Batch"`)として記録する(§17.11)。

## ServiceVersionSnapshot / version switching (§8.6-8.7, §8.14, Phase 4)

### SourceVaultCreateServiceVersionSnapshot[serviceId, spec] → Association | Failure
ServiceVersionSnapshot を immutable 保存する(§8.6)。spec に `ServiceVersion`(一覧の版名。省略時は Digest) / `WorkflowSnapshotRef` / `CorpusSnapshotRef` / `IndexSnapshotRefs` / `ReleaseContextRef` / `LatencyProfile` 等を持つ。credential / 実パス / IP を含めてはならない(profile ref のみ)。

### SourceVaultListServiceVersions[serviceId] → List
作成済み service version の `<|"Version", "Ref", "CreatedAtUTC"|>` を作成順で返す。

### SourceVaultServiceVersionInfo[serviceId, version:Automatic] → Association | Failure
指定 version(版名か `"snapshot:..."` ref)の snapshot を返す。省略で active。解決不能なら `Failure["VersionNotFound", ...]`。

### SourceVaultActivateServiceVersion[serviceId, versionOrRef, opts]
active service version を切り替える(§8.7)。digest 検証 + IndexSnapshotRefs の解決可能性を確認し fail-closed。active pointer を pointer event で更新する。
→ `<|"Status"->"Activated", "ServiceId", "Ref", "Sequence"|>` | `Failure["VersionNotFound"|"ServiceVersionDigestMismatch"|"IndexArtifactsUnresolved", ...]`
Options: "VerifyArtifacts" -> True (IndexSnapshotRefs の解決確認)

### SourceVaultActiveServiceVersion[serviceId] → Association
active pointer の `SourceVaultPointerReplay` 結果を返す(`"Value"` が snapshot ref)。

### SourceVaultRollbackServiceVersion[serviceId, opts]
一つ前の active version へ戻し rollback event を残す。→ `<|"Status"->"RolledBack", "ServiceId", "Ref", "Reason"|>` | `Failure["NoPreviousVersion", ...]`
Options: "Reason" -> ""

### SourceVaultCompareServiceVersions[serviceId, v1, v2] → Association
→ `<|"ServiceId", "Diff" -> <|key -> <|"V1", "V2", "Changed"|>|>|>`(key: WorkflowSnapshotRef, CorpusSnapshotRef, IndexSnapshotRefs, ReleaseContextRef, LatencyProfile)

## Latency baseline / deadline cascade (§10.1-10.2)

deadlineMs は固定断定値でなく実測 baseline から導く budget hint。host fingerprint は個人情報を含めない非識別 system 値のハッシュ。

### SourceVaultMeasureServiceLatency[serviceId, opts] → Association
probe ごとの P50/P95 を実測する。service が Running かつ pid alive なら `"IPC"` probe(command queue 経由の Ping 往復)を自動追加する。
→ `<|"Status", "ServiceId", "Measurements" -> <|"<Probe>.P50Ms", "<Probe>.P95Ms", ...|>, "RawSamples", "HostFingerprint"|>`(未計測は `Missing["NotMeasured"]`)
Options: "Probes" -> <||> (probe 名 -> 事前計測 ms のリスト、または 0 引数関数), "Repeats" -> 7 (関数 probe の計測回数)

### SourceVaultLatencyBaselineReport[serviceId, measurements] → Association
`Measurements` の `IPC`/`TPOGate`/`HotFAQ`/`Vector`/`LLM` の `.P95Ms` を累積して budget を導く(未計測は 0)。
→ `<|"SnapshotKind", "ServiceId", "HostFingerprint", "Measurements", "RecommendedBudgets" -> <|"FastPathDeadlineMs", "AllowVectorBeforeMs", "AllowLLMBeforeMs"|>, "VectorMeasured", "LLMMeasured", "CreatedAtUTC"|>`

### SourceVaultSaveLatencyBaselineSnapshot[serviceId, report] → Association
report を immutable snapshot(alias `"svlatency:<serviceId>"`)として保存し baseline pointer を更新する。→ `<|"Status", "ObjectRef", "Digest", "RecommendedBudgets"|>`

### SourceVaultLatencyBaseline[serviceId] → Association | Failure
保存済み baseline を返す。無ければ `Failure["NoLatencyBaseline", ...]`。

### SourceVaultDeadlineDecision[remainingMs, budgets] → Association
残り budget から許可段階を決める。budgets は `RecommendedBudgets` 形式。空(budget 欠落)の場合は HotFAQ に制限される。
→ `<|"Allowed" -> "SafeFallback"|"HotFAQ"|"Vector"|"LLM", "SkippedByDeadline" -> {...}|>`

## curated 補足知識 / EvidenceGap

curated は `<CoreRoot>/curated/curated_knowledge.wl` に永続化し、/pdfask が HumanReviewed・ReleaseContext 一致・年度 scope 一致の項目(最大 3 件)を根拠に追加する。

### SourceVaultRegisterCuratedKnowledge[id, spec] → Association
curated 項目を登録する。既定: "Years"->{}, "Unit"->All, "QuestionClasses"->All, "ReleaseContexts"->{}(空だと /pdfask で採用されない), "ReviewState"->"HumanReviewed", "AllowedUse"->"EvidenceOnly", "SourceRefs"->{}, "Text"->""。凡例は `"ProvidesLegend"->True` か `"LegendMap"` で示すと分類回答が解禁される。→ `<|"Status", "Id", "Persisted"|>`

### SourceVaultListCuratedKnowledge[] → List
`id -> spec` の rule リストを返す。

### SourceVaultDraftCuratedTranscription[query, opts] → Association | Failure
OCR で崩れた表チャンクを LLM で転記したドラフトを返す。自動登録しない。
→ `<|"Status", "CleanText", "SourceChunkIds", "ReviewState"->"NeedsHumanReview", "Note", "ProposedCuratedSpec"|>` | `Failure["NoSourceChunks"|"TranscriptionFailed", ...]`
Options: "Collection" -> "default", "ChunkIds" -> Automatic (Automatic は `PDFIndex`pdfSearch` で取得), "Limit" -> 4, "ChatModel" -> "cloud", "Years" -> {}, "Unit" -> All, "ReleaseContexts" -> {}

### SourceVaultRecordEvidenceGap[gap] → String (GapId)
EvidenceGap を `<CoreRoot>/curated/evidence_gaps.wl` に記録し `"gap:<hex 12 桁>"` を返す。gap は `<|"GapKind", "Question", "ReleaseContext", ...|>`。同じ {GapKind, Question, ReleaseContext} は dedup され、既存が "Closed" のときだけ "Open" で記録し直す。

### SourceVaultListEvidenceGaps[] → List
`gapId -> gap` の rule リストを返す。

### SourceVaultCloseEvidenceGap[gapId] → Association
State を "Closed" にする。→ `<|"Status" -> "OK"|"NotFound", "GapId"|>`

## Web UI / LLM バックエンド設定

Web UI の HTTP は service 側で処理し、検索は必ず gate 越し(`SourceVaultSearch`)。LLM ライセンス/課金ポリシー: ClaudeCode/Codex(サブスク CLI)は契約者本人のみ = リクエスト元 IP がオーナー PC のときだけ許可、非オーナーは LM Studio(ローカル)一択(課金 OK なら課金 API も可)。client IP は proxy が実 TCP peer から付与する(X-Forwarded-For は非採用)。
バックエンド選択は要求 ChatModel spec と policy から決まる: `"cloud"` / `"cloud:<model>"` = サブスク(オーナー かつ `"SubscriptionAllowed"` が真のときのみ。不可なら課金許可時は課金 API、他は LM Studio へ降格)、`"api"` / `"api:<model>"` = 課金 API(課金許可またはオーナー、他はローカル)、その他の文字列 / Automatic = 常に LM Studio。proxy は「AllowOwnerSubscription かつローカルバインド」のときだけ `"SubscriptionAllowed"->True` を渡す(web 経路の既定は False)。サブスク/課金 API 失敗時は常に local へフォールバックし、非オーナーがサブスクへ昇格することはない。

### $SourceVaultWebLLMBase
型: String, 初期値: "http://localhost:1234"
LM Studio (ローカル LLM) のエンドポイント base URL。

### $SourceVaultWebChatModel
型: String | Automatic, 初期値: Automatic
Web UI チャット用の既定モデル。Automatic で LM Studio `/api/v0/models` から state=loaded かつ type=llm/vlm・非 thinking のモデルを自動選択する(未ロードモデルは JIT ロードで timeout するため選ばない)。取得不能なら `/v1/models` から非 embed・非 thinking の instruct を優先し、最終 fallback は `"local-model"`。

### $SourceVaultOwnerIPs
型: List, 初期値: {"127.0.0.1", "::1", "localhost"}
オーナー PC の IP リスト。サブスク CLI の使用可否判定に使う。client IP が空/未指定(proxy を介さない直接呼び出し)もオーナー扱い。

### $SourceVaultBillingAllowed
型: True | False, 初期値: False
課金 API(Anthropic Messages API 従量課金)の使用許可フラグ。

### $SourceVaultWebBilledModel
型: String, 初期値: "claude-sonnet-4-6"
課金 API 使用時の既定モデル ID。

### SourceVaultRegisterOwnerIP[ip] → List
`$SourceVaultOwnerIPs` に IP を追加する(重複は無視)。更新後のリストを返す。

### SourceVaultSetBillingAllowed[b] → True | False
`$SourceVaultBillingAllowed` を設定する。引数は True か False。

### /pdfask チェーンの上流 mint(内部動作)
/pdfask の回答合成(内部 iWebChat)は、backend plan(subscription/api/local)確定後・dispatch 前に LLM boundary が active なら最終 envelope を `SourceVaultPrepareLLMInput` で mint し、各 backend の boundary gate へ caller token として渡す(RunRef "svrun:pdfask:iWebChat")。plan→dispatch 間の request 改変も検出対象。local fallback は backend が変わるため上流 token の対象外(境界の self-prepare に委ねる)。off 時は挙動不変。
boundary endpoint id は `servicemanager:iWebChatCloud`(Provider claudecode) / `servicemanager:iWebChatBilledAPI`(Provider anthropic, Deployment `https://api.anthropic.com/v1/messages`) / `servicemanager:iWebChatLocal`(Provider openai-compat, Deployment `<$SourceVaultWebLLMBase>/v1/chat/completions`)。capbroker 不在時は fail-open(Shadow=記録 / Warn=Message / Enforce=拒否)。

## Web UI ルート(service 側 HTTP レンダラ、内部動作)

proxy は汎用中継で、service 側レンダラが `{StatusCode, ContentType, Body}` を返す。すべて `charset=utf-8`、リンク/フォームは RoutePrefix(base)を前置する。CSS は `WebServer`Private`iCSS[]` があれば再利用し、無ければ組込み dark テーマ。未知パスは 404。
- `<base>/` — トップ(検索フォーム)。
- `<base>/pdfsearch`(`/search`) — gate 済み検索(`ReleaseContext` 必須。未指定は fail-closed)。クエリ固有語+年度で再ランクし上位 20 件をカード表示。
- `<base>/pdfsearch/api`(`/search.json`) — 検索の JSON 版(`q`、POST は body の `query`)。
- `<base>/pdfask` — evidence + curated + LLM 合成回答。非同期生成しブラウザがポーリングする(240 秒超の pending は error)。LLM 失敗時は evidence のみへ degrade。凡例の無い分類質問は断定させず EvidenceGap(`TableLegendMissing`)を記録する。
- `<base>/pdfpage` — PDF 1 ページを `Import[path,{"PageImages",n}]`(headless 可、3 回リトライ)で JPEG base64 埋め込み表示。`p`(ページ)か `q`(検索上位のページ)、`doc`(docId 優先→title)。文書を特定できなければ別 PDF へフォールバックせず明示エラー。
- `<base>/style.css` — CSS。