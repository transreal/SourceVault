## 概要
SourceVault のクロスパッケージ診断 / SIEM レイヤ。Phase 0 minimal core 実装。本ファイルは SIEM の *collector / store / doctor* 層であり、ドメイン診断を所有しない。プロデューサ各パッケージ（[NBAccess](https://github.com/transreal/NBAccess), [claudecode](https://github.com/transreal/claudecode), [ClaudeOrchestrator](https://github.com/transreal/ClaudeOrchestrator), [service manager](https://github.com/transreal/SourceVault_servicemanager), [auto-trigger](https://github.com/transreal/SourceVault_autotrigger)）が自身のプローブを所有し、このシンクが存在するときのみ emit する（rule 11: プロデューサは SourceVault への hard dependency を持たない）。

設計上の制約:
- 独立パッケージではない。[SourceVault](https://github.com/transreal/SourceVault) コンテキストの拡張であり Get[] でロード可能。単体ロードでも検証可能。
- `Needs["ClaudeRuntime`"]` / `Needs["ClaudeOrchestrator`"]` を行わない。プロデューサのプローブには public-symbol 名で弱く到達する。
- プロデューサ / vault root が不在でもロードできる。
- 冪等。Get[] の再実行はクリーンに再定義する。
- 全 ASCII ソース（rule 30 / #11、`\:XXXX` リテラル回避）。日本語 usage テキストは後続バルク変換へ延期。

Phase 0 スコープ: シンク可用性の弱検出 / 構造化 append-only 診断ログ / Wolfram ライセンス容量プローブ（宣言値でなく実測）/ kernel プロセストポロジ分類（Windows CIM, best-effort）/ 再利用可能容量検出（重複 MCP-server kernel）/ SourceVaultSystemDoctor による集約ヘルス（OK/Degraded/Failing）/ machine-local heartbeat（per-machine path, atomic write）/ minimal status / panel。

延期（一部は後続増分で実装済み。下記 Cloud comms 参照）: プローブレジストリの全プロデューサへの fan-out, comprehensive-doctor 自動トリガ。

慣習: 全関数は Read-only を基本とする（Doctor 系は副作用なし）。マルチ PC 集約では Dropbox 書き込み衝突を避けるため per-machine path + atomic write を使う。Cloud comms は best-effort で、非接続時は必ず SourceVault polling へ fallback し、協調がクラウドに hard-depend しない。受信メッセージ内容は決して評価せず DATA としてのみ扱う。

## バージョン変数
### $SourceVaultDiagnosticsVersion
型: String, 初期値: "0.1-phase0"
診断レイヤのバージョン。

## シンク可用性
### SourceVaultDiagnosticsSinkAvailableQ[] → True|False
この診断シンク（本レイヤ）がロード済みなら True。プロデューサが emit 前に弱くテストし、不在なら no-op する。

## 診断ログ
### $SourceVaultDiagnosticsCanonicalWriter
型: True | Automatic, 初期値: Automatic
True のカーネル（service kernel が起動時に立てる）だけが正準診断ログ `<CoreRoot>/diagnostics/machines/<tag>/diagnostics-log.jsonl` に直接書く。それ以外（FE・headless、既定 Automatic）の SourceVaultDiagnosticsLog は自機 spool（`diagnostics-<pid>-<yyyymmdd>.jsonl`）に書き、service の SourceVaultDiagnosticsIngestSpool が転記と issue fan-out を行う（03 v0.4 §2.1 Inc0-c / SIEM 仕様 05 Inc5, 2026-11-09）。
### SourceVaultDiagnosticsLog[record_Association] → Association | Failure
構造化診断レコード（reason code / component / severity / health / machine tag）を machine-local append-only 診断ログに追記する（AtUTC / MachineTag を付加）。非 canonical writer のカーネルでは自機 spool に書く（上記変数参照）。格納したレコードを返す。vault root が解決できない場合は Failure["VaultRootUnresolved"]、ディレクトリ作成不可は Failure["LogDirUnwritable"]、open 失敗は Failure["LogOpenFailed"]。非 JSON 値（Missing 等）を含むレコードは JSON-safe コピーで再書き込みする。
### SourceVaultDiagnosticsPublish[event_Association] → Association
診断 event の bus 入口（issues spec v0.4 §4.2）。canonical diagnostics-log へ記録し、issue DB へ弱結合 fan-out（machine-local outbox への enqueue のみ・登録/分析は writer 側 reconciler が担当）する。mail/FE escalation は行わない（それは SourceVaultDiagnosticsEscalate = Publish + mail policy）。返り値は "IssueSignalQueued" を含む。issues 層自身の障害 event は再投入しない（reentrancy guard）。
### SourceVaultDiagnosticsIngestSpool[] → Association
producer per-process spool（`$UserBaseDirectory/ApplicationData/ClaudeRuntime/diag-spool/*.jsonl`）の DiagnosticsEvent を正準 diagnostics-log へ転記する（hardening 05 Inc2）。service kernel の低頻度 hook からのみ呼ぶ（単一書き手原則）。offset sidecar（`<file>.ingest.json`）で差分読み・EventId dedup により冪等。消化済みの過去日 shard は削除。hardening 05 Inc4 で watchdog.log.jsonl（PS watchdog が書く DiagnosticsEvent schema 行）も取り込み対象、issue-outbox への fan-out も同時に行う（sink 別 receipt により二重転記を防止。全 sink 完了行のみ offset を進める）。件数集計を返す。
### $SourceVaultDiagIngestIntervalSeconds
型: Integer, 初期値: 60
service ループの spool ingest 周期（秒）。
### $SourceVaultDiagSpoolRoot
型: Automatic | String, 初期値: Automatic
producer spool directory の上書き（既定 Automatic = `$UserBaseDirectory/ApplicationData/ClaudeRuntime/diag-spool`）。テストシーム。

## ライセンス / トポロジ / 容量プローブ
### SourceVaultDiagnosticsLicenseProbe[] → Association
Wolfram ライセンス容量を実測（$LicenseProcesses / $MaxLicenseProcesses / $MaxLicenseSubprocesses / $LicenseType）。宣言値を信頼しない。ProcessSlotsFree と SubprocessSlotsFree を含む Association（LicenseType, MaxLicenseProcesses, LicenseProcesses, ProcessSlotsFree, MaxLicenseSubprocesses, Subprocesses, SubprocessSlotsFree, MeasuredAtUTC, MachineTag）を返す。取得不能値は Missing["Unavailable"]。
### SourceVaultDiagnosticsKernelProcessTopology[] → Association
稼働中の Wolfram kernel プロセスを列挙し各々を分類（Service / MCPServer / FEKernel / Subkernel / PlayerSandbox / FrontEndUI / Other）。ClassCounts を含む。Windows は CIM 経由の best-effort、他環境では name-only count に degrade。
### SourceVaultDiagnosticsReclaimableCapacity[topo_Association] → Association
### SourceVaultDiagnosticsReclaimableCapacity[] → Association
kernel トポロジ（省略時は SourceVaultDiagnosticsKernelProcessTopology[] を計算）を検査し再利用可能なプロセススロット（主に重複した AgentTools MCP-server kernel）を検出。MCPServerKernels, ReclaimableMCPKernels (= max(0, MCP-1)), ReclaimableProcessSlots, Recommendation, MeasuredAtUTC を返す。回収できる kernel があるときの Recommendation は、Wolfram MCP クライアントを StartMCPServer kernel ではなく SourceVault サービスのエンドポイント（MCP proxy 上の `/wl/mcp`）へ向けるよう勧める。

## システムドクター
### SourceVaultSystemDoctor[opts] → Association
Phase 0 のクロスパッケージヘルス集約: ライセンスプール, 再利用可能 MCP 容量, （弱く）既存 service-manager ヘルス, 登録済みプローブ。component スコープのヘルスと GlobalHealth（"OK" | "Degraded" | "Failing"）を返す。"Emit" -> True を除き Read-only。プローブの throw / 遅延 / Abort / $Failed / 不正結果は Degraded の "ProbeError" / "ProbeTimeout" / "ProbeBadResult" などの ReasonCode を持つコンポーネントとなり doctor を落とさない。
返り値のキー: "Type" ("SystemDoctor"), "SchemaVersion", "GeneratedAtUTC", "MachineTag", "GlobalHealth", "ComponentHealth" (component 名 -> <|"Health", "Detail"(任意)|>), "RegisteredProbeIds", "License", "SeatAccounting", "Topology" (Processes を除く), "Reclaimable"
Options: "Emit" -> False (True で diagnostics-log に Type "DoctorRun" を記録), "IncludeTopology" -> True (kernel-topology CIM プローブを含めるか。False で shell-out を回避)
core コンポーネントは "LicensePool" / "SubprocessPool" / "MCPKernels"（同名の登録プローブでは上書きされない）。ライセンスのプロセス使用数は license API が正で、トポロジの数は概算（"SeatAccounting"）。
service-manager のヘルスは `SourceVaultServiceHealthDetail["sourcevault"]` を doctor 1 回につき 1 度だけ読み（pid 確認の shell-out を伴うため）、`Service:sourcevault` コンポーネントと `MCPKernels` で共有する。servicemanager が無いときは `Service:sourcevault` を出さない。
コンポーネント `MCPKernels` は Wolfram MCP バックエンド (WLMCP) の状態と重複 MCP カーネルの数を合わせて示す。状態はサービスの heartbeat から読み、`WLMCPStatus` コマンドの往復は待たない（Service ヘルスの L2 ping は `PingIntervalSeconds` のキャッシュ経由で従来どおり）。バックエンドが Failing ならそれが優先され、そうでなく重複カーネルがあれば Degraded で `ReasonCode` は DuplicateMCPKernels になる。`Detail` には `ReasonCode` / `Message` のほか、`ReclaimableMCPKernels`、バックエンド側の判定 `WLMCPReasonCode`、サービスが報告した値そのもの `WLMCP`（報告があるときだけ）が入る。監視対象 (`$iSVDiagWatchedComponents`) に入っているので、Degraded / Failing は共有 tick から警告される。Unknown は GlobalHealth に数えず、警告もしない。`Detail` の `ReasonCode` は次のいずれか。

| ReasonCode | Health | 意味 |
|---|---|---|
| WLMCPReady | OK | Wolfram MCP が使える |
| WLMCPRecycled | OK | 評価の打ち切りでサブカーネルを作り直した。次の要求で再初期化する |
| WLMCPDisabled | OK | そのサービスでは無効 |
| WLMCPNotApplicable | OK | そのカーネルからサービスの状態を確認できない |
| WLMCP<Status> (WLMCPInitFailed など) | Failing | 使えない。`Message` に理由と AgentTools の版が出る |
| WLMCPNotReported | Unknown | 状態を報告しない古いサービスが動いている。再起動後に反映される |
| WLMCPServiceDown | Unknown | サービスが動いていないので確認できない (`Service:sourcevault` が報告する) |
| DuplicateMCPKernels | Degraded | 回収できる StartMCPServer カーネルがある (完全診断のときだけ数える) |

### SourceVaultDiagnosticsLightweightDoctor[] → Association
安価な doctor: ライセンスプローブ + service health + 登録済みプローブを実行し kernel-topology CIM プローブをスキップ（shell-out なし）。共有 polling tick 向け。`SourceVaultSystemDoctor["IncludeTopology" -> False]` と等価。

## Heartbeat / Machine レジストリ / 集約
### SourceVaultDiagnosticsMachineHeartbeat[opts] → Association
本マシンの heartbeat（liveness + 軽量 component snapshot）を per-machine path へ書き込み、マルチ PC 集約での Dropbox 書き込み衝突を回避する。Atomic write。レコードを返す。vault root 不明時は Failure["VaultRootUnresolved"]、書き込み失敗は Failure["HeartbeatWriteFailed"]。
Options: "IncludeTopology" -> True (内部で呼ぶ SourceVaultSystemDoctor に渡す)
### SourceVaultDiagnosticsRegisterMachine[assoc_Association] → Association
machine-registry レコード（spec 3.4.1）を当該マシン自身の per-machine path（衝突なし）へ書き込む。レコードを返す。
デフォルト: Roles {Worker}, AggregatorPriority 0, ExpectedAvailability AlwaysOn, Stale 300s, Failover 600s。
### SourceVaultDiagnosticsMachineRegistry[] → List
共有 diagnostics/machines ツリーから登録済み全マシンの registry.json を読む。
### SourceVaultDiagnosticsReadHeartbeats[] → List
各マシンの registry + heartbeat を読み per-machine liveness（OK | Stale | OfflineOrSleeping | Failing | NoHeartbeat。age 不明は Unknown）を返す。各要素は <|"MachineTag", "Registry", "Heartbeat", "AgeSeconds", "Liveness", "GlobalHealth"|>。ExpectedAvailability を尊重し、Intermittent な laptop の stale は Failing でなく OfflineOrSleeping。クロスマシン age は heartbeat monotonic seconds を使用（clock skew の影響を受ける）。
### SourceVaultDiagnosticsActiveAggregator[] → Association
active aggregator を選出: 最高 AggregatorPriority を持つ fresh（Liveness OK）な AggregatorCandidate と standby candidates。
### SourceVaultDiagnosticsAggregatorRollup[] → Association
全マシン heartbeat を読み global rollup（worst-of health, per-machine liveness, problem machines, active aggregator）を返す。cloud peer liveness を fold-in し（CloudPeersConsidered を付加）、cloud channel 経由で見えた peer は Dropbox-synced file heartbeat が遅延していても live として数える。Read-only。共有 rollup ファイルは owner maintenance task のみが書く。

## Cloud comms（Wolfram Cloud 協調チャネル）
非接続時は必ず polling fallback。受信メッセージは DATA としてのみ記録し内容を評価しない。
### SourceVaultDiagnosticsCloudHeartbeat[opts] → Association
Wolfram Cloud comms ヘルスを弱く報告し、opt "Send"->True で協調チャネル経由に Heartbeat メッセージを送る。$CloudConnected でなければ Channel->Unavailable, Fallback->SourceVaultPolling を返し、協調がクラウドに hard-depend しないようにする。
Options: "Send" -> True (True で Heartbeat メッセージを送信)
### SourceVaultDiagnosticsCloudChannel[] → Association
共有 Wolfram Cloud 協調 ChannelObject を ensure して返す（同一 Wolfram アカウントの全マシンが共有）。非接続時は Available->False と polling fallback を返す。
### SourceVaultDiagnosticsCloudSend[message_Association] → Association
message（this MachineTag / AtUTC / Type を付加。既定 Type "Message"）を協調チャネルへ ChannelSend する。inter-machine の heartbeat / wakeup / negotiation 用。offline 時は <|"Sent"->False, "Reason"->"NotCloudConnected", "Fallback"->"SourceVaultPolling"|>。チャネル解決失敗は "ChannelUnresolved"、送信失敗は "ChannelSendFailed"。成功時は <|"Sent"->True, "Channel", "Type"|>。
### SourceVaultDiagnosticsCloudListen[] → Association
協調チャネルへ冪等に ChannelListen を開始する。受信パケットは DATA ONLY として bounded inbox に記録し（メッセージ内容は決して評価しない）、MessageID で dedup する。Status: "Listening" | "AlreadyListening" | "Skipped" | "Failed"。
### SourceVaultDiagnosticsCloudStopListen[] → Association
本セッションのチャネルリスナを解除する。Status: "Stopped" | "NotListening"。
### SourceVaultDiagnosticsCloudInbox[opts] → List
受信済みチャネルメッセージ（MessageID / FromWolframID / FromMachineTag / Type / Message / ReceivedAtUTC）を返す。
Options: "Type" -> All (Type でフィルタ), "MaxItems" -> All (返却件数上限)
### SourceVaultDiagnosticsCloudCommsStatus[] → Association
cloud-connected 状態（CloudConnected）, ChannelName, ListenerAlive（watchdog）, InboxCount, Fallback, AtUTC を報告する。
### SourceVaultDiagnosticsCloudPeerLiveness[] → Association
各 machine tag から最後に受信した cloud Heartbeat メッセージから per-peer liveness を導出（$iSVDiagCloudPeerStaleSeconds (180s) 内なら OK, それ以外は Stale）。SourceVaultDiagnosticsAggregatorRollup がこれを fold-in する。
### SourceVaultDiagnosticsCloudConsume[] → Association
SAFE な inbox consumer。<|"PeerHeartbeats", "WakeupRequested", "WakeupCount", "InboxCount"|> を返し、Wakeup メッセージを受けていれば wakeup flag を立てる。cloud メッセージ内容は決して評価しない。caller は WakeupRequested を見て自前の local tick を走らせ flag を reset してよい。

## ステータス / パネル
### SourceVaultDiagnosticsStatus[] → Association
compact な status を返す。呼ぶたびに SourceVaultSystemDoctor[]（トポロジ込みの完全診断）を実行する。オプションは定義されていない。
キー: "Version", "SinkAvailable", "MachineTag", "GlobalHealth", "LicenseProcessesUsed", "MaxLicenseProcesses", "ProcessSlotsFree", "MaxLicenseSubprocesses", "ReclaimableMCPKernels"
### SourceVaultDiagnosticsPanel[] → Grid
現状の Phase 0 診断（license pool, kernel topology, reclaimable capacity, doctor health）の最小限の人間可読パネル（Grid）を返す。
### SourceVaultDiagnosticsStatusBand[] → Framed
workflow / saved-prompt リスト先頭用のコンパクトな framed status band（spec 9.0）を返す。global SystemDoctor health, per-component health badges, license process / subprocess pool summary、（マシン登録時は）multi-machine rollup + active aggregator 行を含む。

## SystemDoctor パレットと View (2026-11-01)
### ShowSystemDoctorPalette[] → NotebookObject
SystemDoctor のパレットを開く（ShowClaudePalette / ShowDocPalette と同じ浮動パレット。幅もそれらと同じ 105、右端から 222 の位置）。開き直すと前のパレットは閉じる。FE のカーネルで SourceVault を読み込むと、「パレット」メニューに「System Doctor」が登録され、そこからも開ける（読み込み時に自動では開かない）。同じ登録で「Routine Work」（[SourceVault_seriesview](https://github.com/transreal/SourceVault_seriesview) の ShowRoutineWorkPalette。項目を選んだ時点で解決する）もメニューに追加する。
- 状態: 全体の健康状態と時刻（開いた時点では直近の定期診断の結果。[診断を実行] で更新）。
- 診断: [診断を実行]（軽量診断を実行して状態を更新し、SourceVaultSystemDoctorView のウインドウを開く）、[完全診断]（プロセス構成込み）、[診断ログ]（SourceVaultDiagnosticsLogView）、[SIEM]（ClaudeCode`ClaudeDiagEvents）、[イシュー]（SourceVaultIssuePanel）、[プロセス]（ClaudeCode`ClaudeProcessList）、[ライセンス]（SourceVaultDiagnosticsPanel）。
- 分離検査: [検査…]（対象をダイアログで選ぶ）、[全体検査]、[修正…]（ファイルを選んで確認）、[実行一覧]（ClaudeCode`ClaudeSeparationRunsView のウインドウ）、[検出一覧…]（パッケージを選んで ClaudePackageManager`ClaudeSeparationView）。実行は ClaudeCode`ClaudeSeparationRunStart (Caller "SystemDoctor") で記録され、開始すると実行一覧を開く。
- Web アクセス: [Web アクセス集計]。関所（webguard）が読み込まれているとき、Web アクセスの集計（SourceVaultWebAccessSummaryView）を開く。
- リポジトリ: [リポジトリ状況]（SourceVaultRepositoryStatusView のウインドウ）。
- 監視: [定期診断: 稼働中/停止中]（SourceVaultDiagnosticsStartTick (300 秒) / StopTick の切替）、[シャドウ監視]（SourceVaultShadowWatchStart / Stop の切替）、[シャドウ検査]（SourceVaultShadowedSystemSymbols の結果）。
常駐の自動更新はしない（状態はパレット内の DynamicModule 変数をボタンが更新する）。ボタンの処理は ClaudeCode`ClaudeHoldFrontEnd で包み、その間は claudecode の共有 polling tick がフロントエンドに触れない。ウインドウは種類ごとに 1 つで、開き直すと前のものは閉じる。claudecode / ClaudePackageManager / SourceVault_issues が無い機能はダイアログで知らせる。
### SourceVaultSystemDoctorView[opts] → DynamicModule
SourceVaultSystemDoctor の結果を表で表示する: 全体の状態、部品ごとの状態・理由 (ReasonCode)・メッセージ、ライセンス、（完全診断時）カーネルの種類と回収できる MCP カーネル、登録済み probe。部品の行には関連ウインドウを開くボタンが付く（Separation → 実行一覧、SupervisedProcesses → プロセス一覧、LogCoverage / Codex / WebAccessReview → 診断ログ）。問題への対応もこの表から始められる:
- Instructions [監査・受入]: 指示ファイルの変更を見て、所有者 ticket で基準に受け入れる。
- Policy [監査・受入] (2026-12-24): この FE とサービスのそれぞれについて、受け入れた基準と違う項目と、増えた・消えた名前、値の変わった変数を示し、選んだ役割の基準を所有者 ticket で受け入れる。サービスが古いコードのまま・起動より後に更新されたパッケージがあるときは、先に再起動するよう知らせる（受け入れても再起動のあとにまた障害になるため。止めはしない）。窓を見ている間に設定が動いていたら受け入れない。表の Policy の行はこの FE の分。
- PolicyProposals [確認・回答] (2026-12-24): SourceVaultPolicyProposalsView["Answer" -> "Direct"] の窓を開き、ボタンでその場で答える。
- Models [監査・受入] (2026-12-24): 新しい・消えたモデル、テンプレートと版の変化を示し、所有者 ticket で ModelManifest の基準に受け入れる。差が無ければモデルの一覧を開く。
- Egress [Web 集計]、KnowledgeHealth [健全性]、Integrity [検出一覧]、Provenance [来歴の充足]: それぞれの表示を開く。

[再診断]（軽量）、[完全診断 (プロセス構成込み)]、[診断を記録]（"Emit" -> True で diagnostics-log に DoctorRun を残す）で描き直す。状態 Unknown は灰色の「不明」として表示する。
Options: "IncludeTopology" -> False
### SourceVaultRepositoryStatus[opts] → List | Failure
$packageDirectory にソース (`<pkg>.wl` または Paclet) があり github.wl が管理する (GitHubREST`GitHubManagedRepositories) パッケージごとに (ほかのパッケージの upload_manifest.json の files に `<そのパッケージ>_*.wl` として入っている補助モジュールと、名前に空白を含む競合コピーは除く。補助モジュールの変更はその親パッケージの行に入る)、ドキュメントの鮮度 (GitHubREST`PackageDocsFreshnessGate) と前回コミットからの変更 (GitHubREST`PackageCommitDiff、GithubRepositories のミラーとの差) を返す。読み取りだけで、ネットワークは使わない (30 件で約 6 秒)。要対応 (古いドキュメント・変更あり・ミラーなし・判定失敗) の行が先。
各行: "Package", "Repository", "Owner", "DocsStatus" ("OK"|"Stale"|"NoDocs"|"Failed"), "StaleDocs" (古いドキュメント名), "StaleDetail" (<|Doc, Wl, DocDate, WlDate|>), "TooLargeDocs" (ClaudeCode`$ClaudeDocApiMaxBytes を超え、差分更新もできない古いドキュメント = 手で直すもの), "PatchDocs" ($ClaudeDocApiMaxBytes を超えるが差分更新できる古いドキュメント: ClaudeDocApiPatchableQ), "DocsDir", "DocUpdateActive" (ClaudeUpdateDocumentation が進行中), "DiffStatus", "SnapshotExists", "Added", "Changed", "Removed", "ChangeCount", "NeedsAttention"
Options: "Packages" -> All (名前のリストで絞る)
github.wl が読み込まれていなければ Failure["GitHubUnavailable", ...]。
### SourceVaultRepositoryStatusView[opts] → DynamicModule | Style
SourceVaultRepositoryStatus を表で表示する。既定は要対応の行だけ ([すべて表示] で全件)。列: パッケージ (ツールチップにリポジトリ名)、ドキュメント (OK / 古い n (大きすぎるものがあれば「大」) / docs なし / 更新中)、前回コミットからの変更 (件数と追加・変更・削除の内訳 / なし / 未コミット)。行のボタン:
- [詳細]: 古いドキュメントと対応するソース、追加・変更・削除のファイル名。
- [ドキュメント更新]: 確認ダイアログのあと、新しいノートブック「ドキュメント更新: <pkg>」を開き、そこで `ClaudeUpdateDocumentation["<pkg>", TargetFiles -> {古いドキュメント}]` を評価する (NBAccess`NBInsertAndEvaluateInput。進捗はそのノートブックに出る)。古いドキュメントが無いときは自動判定 (TargetFiles なし)。128 KB ($ClaudeDocApiMaxBytes) を超えるものは、差分更新できるもの (PatchDocs) を除き対象から外す。それしか無いときは再生成せず「大きすぎて自動では更新できません」のダイアログを出す: 各ドキュメントの大きさ・ドキュメントとソースの更新時刻 (ソースより後に書き換えられていれば緑で「そのまま記録できます」) と、ボタン「手で直した」(GitHubREST`PackageDocsMarkCurrent でいまのソースを最新として記録し、その行を計算し直す) / 「ファイルを開く」/ 「やめる」(2026-11-08。鮮度は内容ハッシュ基準なので、手で直しただけでは「古い」が消えずコミットも止まったままだった)。更新中なら始めない。
- [コミット…] (変更があるか、ミラーが無いとき): GitHubREST`PackageCommitPlan でメッセージ案・ポリシー検査を作り (1 分ほどかかる)、ダイアログで変更ファイル・増えた検出・メッセージ (直せる) を確認してから `PackageCommit[pkg, "DryRun" -> False, "MessageGenerator" -> メッセージ]`。ドキュメントが古くて止められたら、その場でドキュメント更新に回せる。変更が無ければそう知らせる。
- [履歴]: 新しいノートブックで `GitHubCommitDataset["<pkg>"]` を評価する (ネットワーク)。
一覧は開いたときと [更新] のときに計算し、表示の描き直しでは計算しない。コミットの後はその行だけ計算し直す。ボタンの処理は ClaudeCode`ClaudeHoldFrontEnd で包む。
Options: "ShowAll" -> False
### SourceVaultDiagnosticsLogView[n] → DynamicModule
このマシンの diagnostics-log.jsonl の末尾 n 件（既定 200）を新しい順に表で表示する（時刻 (ローカル)・種類 (EventClass / Type)・部品/発生元・状態/重さ・理由・要約 (Summary / Message / Payload)）。ファイルの末尾 1 MB だけを読む。[すべて] / [Degraded 以上] で絞り込み、[更新] で読み直す。

## プローブレジストリ
### SourceVaultDiagnosticsRegisterProbe[id_String, probeFn_] → id
### SourceVaultDiagnosticsRegisterProbe[id_String, probeFn_, stepFn_] → id
プロデューサヘルスプローブを id で登録。probeFn は SourceVaultSystemDoctor から 0-arg で呼ばれ、health string / "Health" キーを持つ Association（"Component" キーがあればそれを component 名にする）/ component-name -> <|"Health"->...|> の Association のいずれかを返さねばならない。同一 id の再登録は置換（2 引数形での再登録は既存の stepFn を破棄する）。レジストリは本ファイルの Get[] 再実行を生き残る（プロデューサは自身のロード時に弱く登録）。id を返す。
3 引数形（2026-12-24）: stepFn[seconds] は同じプローブを約 seconds 秒ずつの短い回に分けて走らせるもので、バックグラウンド tick の段階実行に使う。完了するまで Missing["Continue"] を返し、完了時に probeFn[] と同じ結果を返す。
ロード時に組込み登録: "LogCoverage"（SourceVaultDiagnosticsLogCoverageProbe）, "Codex"（ClaudeCode`ClaudeCodexHealthProbe を弱く呼ぶ; claudecode 未ロードなら OK/NotApplicable、lookup 失敗（一時的障害）なら OK/ProbeSkipped）, "Separation"（2026-11-01。ClaudeCode`ClaudeSeparationHealthProbe を同じ形で弱く呼ぶ。ClaudeCheckSeparation / ClaudeFixSeparation の実行記録だけを読み、閉じられていない途切れた実行があれば Degraded / SeparationRunAbandoned、24 時間以内の失敗があれば Degraded / SeparationRunFailed）, "system-symbol-shadow"（SourceVaultShadowedSystemSymbols が非空なら Degraded / SystemSymbolShadowed、スキャン失敗は Degraded / ProbeError）。
### SourceVaultDiagnosticsListProbes[] → List
登録済み診断プローブ id のリストを返す。
### SourceVaultDiagnosticsLogCoverageProbe[opts] → Association
SystemDoctor プローブ "LogCoverage"。PC 上の LLM 活動の独立証拠（Claude Code project フォルダ claude-project-<unixtime>-*, Codex codex_project_* フォルダ）を、canonical diagnostics log + local spool の LLMCall レコードと provider × ローカル日で突き合わせる（直近 WindowDays）。活動 >= MinActivity かつ records < MinCoverage × 活動 の日は gap（Degraded, ReasonCode "LLMLogGap"）。spool が IngestStallHours 以上 un-ingested なら Degraded（"LogIngestStalled"）、ingest が報告した corrupt 行でも Degraded（"LogCorruptLines"）。canonical log が 30 日間空の PC（SourceVault service なし）では NotApplicable。Read-only、10 分キャッシュ。
Options: "WindowDays" -> 7 (対象日数), "MinActivity" -> 3 (gap 判定の最小活動数), "MinCoverage" -> 0.25 (最小カバレッジ比), "IngestStallHours" -> 6 (ingest 停滞判定時間), "UseCache" -> True (キャッシュ使用; 下記 override 指定時は無効), "LogPath" -> Automatic, "SpoolDir" -> Automatic, "ClaudeProjectsDir" -> Automatic, "CodexWorkingDir" -> Automatic, "Now" -> Automatic (テスト用 override。LogPath / SpoolDir / ClaudeProjectsDir / CodexWorkingDir / Now のいずれかを指定するとキャッシュを使わない)

## シンボル shadow 診断
### SourceVaultShadowedSystemSymbols[opts] → List
本 kernel 内で System` シンボルを shadow しているシンボルを列挙する。すなわち、built-in と同じ短名を持つ Ctx`Name（Ctx != System`）で、$ContextPath 上で Ctx が System` より前にあるもの（$ContextPath は順に検索される。$Context / Global`（最後）は built-in を shadow しない）。この状態ではノートブック中の `Name` が Ctx`Name に解決され（Front End では赤表示）、built-in のオプション / 関数が黙って効かなくなる。典型的原因は他パッケージ内に書かれた `GitHubREST`MaxItems` のような修飾参照で、parse 時にそのシンボルが生成される（`Dataset[..., MaxItems -> ...]` を壊した実例）。
→ `<|"Name", "Context", "Active", "Defined"|>` のリスト（健全なら空。"Defined" が False なら偶発生成された空シンボル）
Options: "Contexts" -> Automatic (検査対象コンテキスト。{ctx..} で指定可), "IncludeInactive" -> False (System` より後ろのコンテキストにある同名シンボルも列挙)
診断プローブ "system-symbol-shadow" として登録済み（非空なら Degraded, 直近スキャン結果を $ContextPath キーで 600 秒キャッシュ）。修正はソースの修飾参照を削除して kernel 再起動するか、SourceVaultRepairShadowedSystemSymbols[] を実行（再起動不要）。永続化されたファイル/キャッシュ内のトークンは SourceVaultShadowScanFiles で検出し SourceVaultShadowSanitizeFile / SourceVaultShadowSanitizeNotebook で書き換える。
### SourceVaultRepairShadowedSystemSymbols[opts] → Association
SourceVaultShadowedSystemSymbols[] が列挙する、System` built-in を shadow している「定義を持たない偶発シンボル」を Remove[] し、kernel 再起動なしで built-in を復旧する（例: `Dataset[..., MaxItems -> ...]` や Front End の赤色表示が次の評価で回復）。定義を持つシンボルは既定では削除せず "KeptDefined" として報告する。
→ `<|"Removed", "KeptDefined", "Failed"|>`
Options: "IncludeDefined" -> False (True で定義済みシンボルも削除対象に含める), "IncludeInactive" -> False (True で System` より後ろのコンテキストにある同名の空シンボルも削除対象。built-in には無害だが Front End は赤表示のまま)
Repair はセッション内の症状のみを直す。根本原因は SourceVaultShadowWatchLog[] の "File" / "Stack" で特定する（"Stack" はヒット時点の評価スタック: Import/BinaryDeserialize/Get なら永続化された WXF/Put キャッシュが shadow を再生成している可能性がある）。ソース中の修飾参照を削除するか、永続キャッシュそのものを SourceVaultShadowSanitizeFile / SourceVaultShadowSanitizeNotebook で書き換えること。
### SourceVaultShadowScanFiles[path | {paths..}, opts] → List
notebook / パッケージファイル / Put・WXF キャッシュ（ディレクトリを渡すと *.nb, *.m, *.wl, *.wls, *.wxf, *.mx を再帰探索）を、永続化された shadow シンボル（built-in と同名の完全修飾トークン Ctx`Name, 例: 評価済み Dataset 出力セル内の `GitHubREST`MaxItems`）についてバイトレベルのトークン検索でスキャンする。評価は一切行わずシンボルも生成しない。
→ `<|"File", "Symbol", "Context", "Name", "Count", "Active"|>` のリスト。"Active" -> True は当該 context が現在の $ContextPath 上で System` より前にあること（= そのファイルをロード/表示すると shadow が再生成される。Front End は保存済み出力を描画のたびに kernel へ送る）を意味する。"Active" -> False（OutputSizeLimit`Skeleton 等）は WL 内部由来で無害。
Options: "Names" -> Automatic (走査対象を特定の short name に限定)
### SourceVaultShadowSanitizeFile[file_String, opts] → Association | Failure
SourceVaultShadowScanFiles が検出した永続 shadow トークンを file 内で書き換える（Ctx`Name -> Name）。テキストファイル（.nb/.m/.wl/.wls）はトークン部分以外バイト完全一致で書き換え、.wxf は長さを考慮したバイト列書き換え（再 Import で検証、非圧縮 WXF のみ対応）。既定で書き換え前に `<file>.shadowbak-<timestamp>` バックアップを作成。既定では Active なトークンのみ書き換える。Front End で開いているノートブックは Failure["NotebookOpen"]（代わりに SourceVaultShadowSanitizeNotebook を使う）。.mx（DumpSave）は Failure["Unsupported"]。
→ `<|"File", "Replaced" -> <|token -> count|>, "Backup"|>`
Options: "Contexts" -> Automatic (Active なトークンのみ; {ctx..} で明示指定（github.wl 未ロードの headless kernel 等）または All), "Backup" -> True (False でバックアップをスキップ), "Names" -> Automatic (対象 short name を限定)
### SourceVaultShadowSanitizeNotebook[nbObject, opts] → Association
### SourceVaultShadowSanitizeNotebook[opts] → Association
Front End 上で開いている（省略時は EvaluationNotebook[] の）ノートブックを in-place で消毒する: 永続 shadow シンボルを含むセル（典型例: `"Meta" -> <|GitHubREST`MaxItems -> ...|>` を保持する Dataset 出力セル）を NotebookRead/NotebookWrite で System` シンボルへ書き換え、続けて kernel を SourceVaultRepairShadowedSystemSymbols で修復する。スキャンはメモリ上のノートブックに対して行うため未保存の汚染出力にも対応。書き換え後はノートブックを保存すること。
→ `<|"Notebook", "Cells" -> 書き換えセル数, "Symbols"|>`
Options: "Contexts" -> Automatic, "Names" -> Automatic (意味は SourceVaultShadowSanitizeFile と同じ)
### SourceVaultShadowWatchStart[] → "Installed" | "AlreadyInstalled" | "SkippedForeignNewSymbolHook"
$NewSymbol フックをインストールし、System` built-in を即座に shadow するシンボル生成（生成先 ctx が現在の $ContextPath 上で System` より前）をリアルタイム検知する。検知時は SourceVaultShadowWatchLog[] に生成元ファイル（$InputFileName; 空文字なら対話/実行時評価、例えば LLM 生成コード）と、そのヒット時点の評価スタック見出し（"Stack"; Import/BinaryDeserialize/Get なら永続化された WXF/Put キャッシュが原因、ToExpression なら生成コード評価が原因、等の特定に使う）付きで記録し、shadow probe のキャッシュを無効化して SourceVaultShadowWatchStart::sysshadow warning を即時発行する。Global` / Private` を含むコンテキスト / off-path context での生成は silent（WL 自身の paclet ロードが off-path context に作る同名シンボルを誤検知しないため）。$NewSymbol が空なら Get[] 時に自動インストール済み。既存の無関係な $NewSymbol フックは絶対に上書きしない。
### SourceVaultShadowWatchStop[] → "Stopped"
shadow watch を無効化し、（自分がインストールしたものであれば）$NewSymbol フックを解除する。
### SourceVaultShadowWatchLog[] → List
本 kernel で記録された shadow-watch ヒットを返す: `<|"Symbol", "File", "Stack", "Date"|>` のリスト（新しい順は末尾, 上限 200 件）。"File" -> "" は対話/実行時評価（例: LLM 生成コード）による生成を意味し、パッケージファイルのロードではない。"Stack" はヒット時点の評価スタック見出し（構造的ヘッドは除去、連続重複は畳み込み、直近フレームを最大30件保持）で、原因特定に使う（Import/BinaryDeserialize/Get なら永続キャッシュが原因の可能性）。

## Polling Tick
### SourceVaultDiagnosticsTick[opts] → Association
共有 polling tick から呼ばれる軽量 body。throttle あり（default 60s; 期間内は <|"Status"->"Throttled", "SinceLastSeconds"->..|>）。実行時の返り値は <|"Status"->"Ticked", "AtUTC", "HeartbeatWritten", "ComprehensiveStale", "GlobalHealth"|>。kernel を spawn せず Front End のオブジェクトを操作しない（警告の通知 Print のみ）。手動呼び出しも安全。各実行の処理:
- 軽量 machine heartbeat（topology なし）を書く。
- heartbeat の doctor 結果から監視対象コンポーネント（`$iSVDiagWatchedComponents`: LogCoverage, Codex, WebAccessReview, MCPKernels, Provenance, MonitorSelf, Instructions, Policy, Integrity, Models, Egress, KnowledgeHealth。MCPKernels 以降は既定一覧と別に追加されるので、稼働中のカーネルで読み直しても入る。Provenance / MonitorSelf / Instructions / Policy のプローブは [SourceVault_integrity](https://github.com/transreal/SourceVault_integrity) が登録し state.json を読むだけ（03 v0.4 §7））の Degraded / Failing を警告へ escalate する（(component, reason) ごとに 24h に 1 回、Severity High の issue DB signal・status band/mail・FE 通知。回復でキーを忘れ再発時は再警告。プローブ自身の異常は ProbeFault として別文言）。重複抑止状態は `<LocalState>/diagnostics/warn-state.json` に永続化し（7 日より古い項目は保存時に削除）、FE 再起動後も抑止が続く。tick の doctor はプロセス構成を見ないので、重複 MCP カーネルだけではここから警告しない。
- aborted write により開いたままの stray vault file stream を解放する（SourceVaultReleaseFileStreams の "MinAgeSeconds" -> 600: 10 分アイドルのストリームのみ。tick は main evaluation を interrupt するため使用中ストリームを閉じると kernel がクラッシュする; 開いたハンドルは Dropbox sync をブロックし conflicted copy を招くため。解放時は StrayStreamsReleased を記録）。
- comprehensive doctor が freshness window（90000 秒 = 24h+1h grace）内に走っていなければ ReasonCode "DoctorStale"（一度も走っていなければ "DoctorNotRunning"）を記録する（ログは 1 日 1 回まで）。
- 遅いプローブは stepFn 付きで登録されていれば短い回に分けて段階実行される（`$iSVDiagStepSeconds` = 0.4 秒/回、`$iSVDiagSlowProbeSeconds` = 0.5 秒超を遅いと見なす、キャッシュ上限 `$iSVDiagSlowProbeMaxAge` = 1800 秒、`$iSVDiagStepperMaxTurns` = 600 回で打ち切り）。
Options: "IntervalSeconds" -> 60 (body の throttle 秒数), "Force" -> False (True で throttle を無視)
### SourceVaultDiagnosticsStartTick[opts] → Association
claudecode の共有 polling base（ClaudeRegisterPollingTick）に SourceVaultDiagnosticsTick を弱く登録する（Phase "SourceVaultDiagnostics", Priority 1, Suppressible, RunInline, DueFn）。"DueFn" は tick 本体と同じ throttle を kernel 内だけで判定し、False の間は共有 tick が FE への問い合わせなしにこのハンドラを飛ばす（FE との同期要求の衝突によるフリーズを避ける, 2026-11-28）。claudecode 不在時は <|"Status"->"ClaudeCodeAbsent"|> で no-op。成功時は <|"Status"->"Registered", "Key", "IntervalSeconds"|>。独自の ScheduledTask は作らない（rule 95）。Front End kernel（$Notebooks True）ではロード後フックが "IntervalSeconds" -> 300 で自動 start する（service / script kernel は対象外。ロード前に Global`$SourceVaultDiagnosticsDisableAutoTick = True で無効化）。
Options: "IntervalSeconds" -> 60 (body の throttle 秒数)
### SourceVaultDiagnosticsStopTick[] → Association
共有 polling base から軽量診断 tick を解除する（Status "Unregistered" | "ClaudeCodeAbsent"）。

## エスカレーション / メール
### SourceVaultDiagnosticsEscalate[event_Association] → Association
診断イベントにエスカレーションポリシーを適用。常にイベントを記録し（Type "DiagnosticsEscalation"）、issue DB へ fan-out（"IssueSignalQueued"）、High / Critical / Failing（または Escalate->True）イベントは（(Component, ReasonCode) 単位の dedup window を条件に）通知を route する。非通知時は <|"Escalated"->False, "Reason"->"CoalescedWithinWindow"|"BelowThreshold", "FEPresent", "Recorded", "IssueSignalQueued"|>。Front End 存在時はイベントを status-band / message-window reader 向けに記録しメールは deferred fallback 扱い（event の "ForceMail"->True で上書き）、なければメールが primary チャネル。メールは SourceVaultDiagnosticsConfigureMail で実送信が有効になるまで DRY-RUN がデフォルト（intent のみ記録、SMTP なし）。メール body は cloud-safe metadata のみ（reason code / component / machine / time / SummaryURI）で raw error text や private data を含まない。実送信は per-event dedup に加えグローバル rate limit（最小送信間隔 60 秒・1 時間あたり 6 通; 違反時は "RateLimited:MinInterval" / "RateLimited:MaxPerHour"）を課す。routing summary を返す。
### SourceVaultDiagnosticsConfigureMail[config_Association] → Association
診断通知メール設定を vault config（config/diagnostics-mail.json）に set & persist し、recipient をソースにハードコードしない（rule 03）。effective config を返す。
Keys: "Recipient"（operator 自身の固定アドレス）, "Enabled"（default False; 実 SMTP 送信を gate）, "DedupWindowSeconds"（初期値 1800）
### SourceVaultDiagnosticsMailConfig[] → Association
effective な通知メール設定（Recipient / Enabled / DedupWindowSeconds / Source）を返す。