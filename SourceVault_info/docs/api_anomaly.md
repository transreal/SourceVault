# SourceVault_anomaly.wl API

Cane Phase 1H-A: 異常分析ワークフロー(**observe-only**)。
spec v0.5/v0.6/v0.7 §5.14 / §4.20 / §4.23 / §5.14 追補 / §5.15 改訂、不変条件 I-15 / I-16。決定的・LLM 不使用。

**最重要(I-16)**: これは明示的に実行する観測専用ワークフローで、enforcement(通知・Warning 昇格・isolation
変更・policy freeze・taint 変更・containment)を**一切行わない**。出力(event/hypothesis/report)は別の昇格
ゲートが消費する。store は local-only(`<LocalState>/cane/anomaly/`。PrivateVault/CoreRoot 配下は I-1 sink guard で拒否)。

### SourceVaultAnomalyInitialize[opts] / SourceVaultAnomalyStatus[opts]
store(runs/events/baselines/profile)と MAC 鍵を初期化(冪等)。Options: `"Root"`(Automatic=<LocalState>/cane/anomaly)。
→ Initialize は `<|Status->"Initialized", Root, ModelVersion|>`。PrivateVault/CoreRoot 配下は Failure。診断 probe 登録(SourceVaultRegisterCaneDiagnostics)も内部で呼ぶ。
Status は初期化・run 件数・active baseline 数・profile version・OwnerStateOptIn・active pair 数を返す。

### SourceVaultDetectStreamAnomalies[streamData, opts]
1 stream の逸脱を決定的に検知(observe-only)。`streamData=<|"StreamKind","Points"->{<|WindowStart,WindowEnd,
EventCount,ExposureCount,MissingCount,(InputRefs),(RunRefs),(SourceGroups)|>...}|>`。
**rate=EventCount/ExposureCount・CoverageRatio・ConfidenceInterval(Wilson)・DataQualityFlags 必須**。
collection 停止による rate 低下は `PossibleCollectionGap` として flag(改善と誤認しない)。
**cold start**(reference < MinBaselineSamples)は `Missing["InsufficientBaseline"]` を返し何も通知しない(I-15)。
Options: `"Baseline"`(Automatic|record)、`"ReferenceCount"`(Automatic)、`"DeviationThreshold"`(3.0)、`"MinBaselineSamples"`(8)、`"Method"`("MADControl"|"EWMAControl")、`"EWMALambda"`(0.3)、`"EWMAL"`(3.0)、`"LowCoverageThreshold"`(0.8)、`"CoverageDropFactor"`(0.5)、`"BaselineEpochRef"`(Missing[])。
→ `<|ObjectClass->"SourceVaultStreamAnomalyResult", StreamKind, StreamKindClass, Method, Baseline, BaselineSampleCount, BaselineEpochRef, BaselineMeanCoverage,
Evaluations(per window: Rate/DeviationScore/ConfidenceInterval/CoverageRatio/DataQualityFlags/IsAnomaly/Direction ほか WindowStart/WindowEnd/EventCount/ExposureCount/MissingCount/InputRefs/RunRefs/SourceGroups),
Anomalies(StateAnomalyDetected|InputAnomalyDetected events), ModelVersion|>`。
DataQualityFlags: ZeroExposure, ZeroDispersion, LowCoverage, CoverageDrop, PossibleCollectionGap。
Baseline に明示 record(Median を持つ Association)を渡すと N/EpochRef をそれから取る。EWMAControl は EWMA 系列を逸脱スコアとする。

### SourceVaultClassifyLineageDependence[eventA, eventB]
相関の**前に必須**の provenance 依存分類(§4.20)。共有 InputRef/RunRef → `DirectLineage`(機械的共起=相関仮説に
しない)、SourceGroup 共有 → `SharedUpstream`、provenance 独立 → `IndependentStreams`、参照不明 → `UnknownDependence`。

### SourceVaultCorrelateAnomalies[pairSpec, evalA, evalB, opts]
lag 付きクロス相関から `AnomalyCorrelationHypothesis` を生成(observe-only)。**DirectLineage は
`Missing["MechanicallyCoupled"]`**(相関仮説にしない)。HypothesisStatus は association/causality 分離で、
workflow は最大 `AssociationSupported`(`SharedUpstream` も同上限)。`CausalEvidenceSupported` へは到達しない。
`RecommendedResponse` は observe-only 語彙("None"|"LocalReviewSuggested")のみ。Options: `"MaxLagWindows"`(3)、
`"MinEffectSize"`(0.5)、`"MinOverlapWindows"`(5)、`"DeviationThreshold"`(3.0)。→ Hypothesis に
`ObjectClass->"SourceVaultAnomalyCorrelationHypothesis", HypothesisId, PairId, StreamA, StreamB, StateAnomalyRefs, InputAnomalyRefs, LineageDependence, LagEstimate, CorrelationScore, CooccurrenceWindows, OverlapWindows, DependenceAdjustment, EffectiveSampleSize, AttributionConfidence,
CandidateCauseRefs, HypothesisStatus, RecommendedResponse, ResponseDecisionRefs, GeneratedAtUTC, ModelVersion`。
DependenceAdjustment: IndependentStreams=1.0 / SharedUpstream=0.5 / UnknownDependence=0.7 / DirectLineage=0.0。EffectiveSampleSize=overlap×調整係数。
HypothesisStatus: |corr|>=MinEffectSize かつ overlap>=MinOverlapWindows かつ lineage が IndependentStreams|SharedUpstream → `AssociationSupported`、他は `Hypothesized`。

### SourceVaultAdjudicateAnomalyHypothesis[hypothesis, decision]
裁定で HypothesisStatus を更新(**containment はしない**)。`decision=<|"By","Verdict"->"Coincidental"|"CommonCause"|
"Association"|"Causal",("CausalEvidence")|>`。Verdict→Status: Coincidental→AssociationRefuted、CommonCause→CommonCauseLikely、Association→AssociationSupported。**Verdict Causal** は `CausalEvidence` in
{ControlledReplay,DeterministicAttackChain,IsolationStoppedRecurrence} **かつ** LineageDependence=IndependentStreams
のときのみ `CausalEvidenceSupported`(owner 確認単独・SharedUpstream では到達不可=I-15。不足は `Failure["InsufficientCausalEvidence"]`、未知 Verdict は `Failure["UnknownVerdict"]`)。SharedUpstream は
AssociationSupported を超えない。ResponseDecisionRefs に `<|By,Verdict,DecidedAtUTC|>` を追記。RecommendedResponse は CausalEvidenceSupported→"EscalateToSeparateGate"(別ゲート向け推奨のみ)、AssociationSupported→"LocalReviewSuggested"、他→"None"。

### SourceVaultGenerateCaneBaselineCandidate[streamData, opts]
baseline 候補を生成する(三段階の第 1 段)。異常 window(既知 anomaly または robust z が閾値超)と suspected/pending window(point の `"Pending"`/`"Suspected"` が True)を除外して
median/MAD を推定する(baseline poisoning 対策=I-15)。state は "candidate"。activate は別 API。
Options: `"ExcludeThreshold"`(3.0)、`"MinBaselineSamples"`(8)、`"ExcludeWindows"`({}。除外する WindowStart のリスト)。
→ record `<|ObjectClass->"SourceVaultCaneBaseline", BaselineId("svanombase:..."), StreamKind, StreamKindClass, State, EpochRef, Median, MAD, Mean, SD, N, SampleCount, PeriodSpanDays, ExcludedWindowCount, MinBaselineSamples, InsufficientBaseline, ValidationReport, CreatedAtUTC, ModelVersion|>`。store 未解決は `Failure["AnomalyRootUnresolved"]`。

### SourceVaultValidateCaneBaseline[candidateRef, opts]
候補(BaselineId 文字列)を検証する(第 2 段: 更新前後 diff + holdout backtest)。backtest 劣化(false-alarm 率 > MaxFalseAlarmRate)または InsufficientBaseline 時は state を "rejected"、良好なら "validated"。
Options: `"HoldoutPoints"`({})、`"MaxFalseAlarmRate"`(0.2)、`"DeviationThreshold"`(3.0)。
→ 更新後 record(ValidationReport=<|FalseAlarmRate, MaxFalseAlarmRate, HoldoutCount, Diff(MedianDelta/MADDelta。前 active が無ければ Missing), Passed, ValidatedAtUTC|>)。record 無しは `Failure["NoBaselineRecord"]`、State が candidate 以外は `Failure["NotCandidate"]`。

### SourceVaultActivateCaneBaseline[candidateRef, opts]
検証済み候補のみ有効化する(第 3 段)。未検証(candidate/rejected)は `Failure["BaselineNotValidated"]`。無条件自動 activate はしない(I-16)。有効化で epoch を切替える(旧 active は "superseded")。
`ConfigUnchanged` が False または InsufficientBaseline のときは `Failure["ActivationReviewRequired"]`(review 待ち)。
Options: `"RequireCoverage"`(True)、`"ConfigUnchanged"`(True)。→ State="active" の record(ActivatedAtUTC 付き)。

### SourceVaultCaneActiveBaseline[streamKind] → Association|Missing
現在 active な baseline record を返す(無ければ Missing)。

### SourceVaultCaneBaselineCandidates[opts] → List
保存済み baseline 候補/検証済/有効を CreatedAtUTC の新しい順で返す。Options: `"StreamKind"`(All)、`"State"`(All)。

### SourceVaultAnomalyWorkflowProfile[opts] / SourceVaultSetAnomalyWorkflowProfile[profile, opts] / SourceVaultProposeAnomalyProfileChange[proposal, opts] / SourceVaultRegisterCaneAnomalySchedule[spec, opts]
`AnomalyWorkflowProfile` は**署名付き trusted config**(I-16)。Set は `"OwnerAuthorization"->True` 必須
(無しは `Failure["OwnerAuthorizationRequired"]`。LLM/external content 不到達)、versioned+history(rollback 可)、MAC 署名、baseline epoch 切替(`BaselineEpoch`)。改ざん検出時は既定へ
fail-closed(`ProfileIntegrity->"TamperedFellBackToDefault"`)。未設定時は built-in 既定 profile を返す。Propose は external content 由来の変更提案を
`PendingReview` に保存(自動適用しない。owner が別途 Set で承認)。Options: AnomalyWorkflowProfile は {}、Set は `"OwnerAuthorization"`(False)、Propose は `"Source"`("ExternalContent")。
RegisterCaneAnomalySchedule は owner 登録の ScheduleSpec(**分析権限のみ・
enforcement 権限なし**=`EnforcementPermission->"None"`、OS ScheduledTask は作らない)。spec=`<|("Enabled"),("Paused"),("IntervalSeconds"),("MaxCatchupWindows")|>`(既定 Mode="Scheduled", Enabled=True, Paused=False, IntervalSeconds=86400, MaxCatchupWindows=7)。Options: `"OwnerAuthorization"`(False)。
既定 profile のキー: ProfileId="svanomprofile:default", Version, SchemaVersion, OwnerStateOptIn(False), MinBaselineSamples(8), DeviationThreshold(3.0), FreshnessSeconds(86400), Pairs, Schedule(Mode="Manual", Enabled=False)。
Pair のキー: PairId, StreamA, StreamB, MaxLagWindows, MinEffectSize, MinOverlapWindows, FDRFamily, CooldownWindows, HoldoutWindows, Active, ResearchOnly, InvolvesOwnerState。
**既定 profile**: 初期 active pair は LLM 系(InjectionSignalRate×RunIntegrityRate)+ system 系(PreScanFailureRate×
UnexpectedToolRequestRate)のみ。owner 状態 pair(MailSenderNovelty×OwnerOperationalSignal)は `Active->False,
ResearchOnly->True`(§5.14 追補)。
owner 状態 stream: OwnerOperationalSignal, CommitmentMissRate, GuardOverrideRate, LoopRate。State 系 stream はこれに LLMRiskSignalRate, RunIntegrityRate を加えたもの(StreamKindClass="State"、他は "Input")。

### SourceVaultCollectCaneAnomalyStreams[opts](2026-07-15 追加)
既存の observe-only event store から**決定的に**(LLM 不使用)rate stream(CreatedAtUTC 日次ビン化)を
構築する。既定 stream: `LLMBoundaryMismatchRate`(LLMBoundaryGateRecorded/LLMBoundaryShadowRecorded の mismatch 系 Status 率。Status in RequestMismatch/TokenExpired/BadMAC/TokenAlreadyUsed/NoLedgerRecord/BadToken/ShadowVerifyError/VerifyError)、
`GuardMailMisalignedRate`(GuardMailParallelRecorded の非 aligned 率)。**owner 状態系は opt-in**:
`"IncludeOwnerState"->True` で `OwnerInputHighRiskRate`(OwnerInputShadowRecorded の Risk="High" 率)を追加。
Options: `"WindowDays"`(14。この期間の日付フォルダだけ読む=`SourceVaultTransactionLog` の `"Since"`。正の整数以外なら期間で絞らず全件読む)、`"Limit"`(5000。event class ごとに、期間で絞った後の新しい順で数える)、`"IncludeOwnerState"`(False)。→ RunCaneAnomalyWorkflow の "Streams" にそのまま渡せる
Association(`<|streamKind-><|"Points"->{<|WindowStart,WindowEnd,EventCount,ExposureCount,MissingCount->0|>...}|>...|>`)。**実データが無い stream は含めない**(空捏造しない=I-15)。分子/分母を数え Wilson CI と
baseline は DetectStreamAnomalies が付ける(cold start=MinBaselineSamples 未満は InsufficientBaseline)。
schedule tick の既定 RunFn がこれを呼んで実 stream を供給する(owner 状態は profile の OwnerStateOptIn に従う)。
罠: 文字列の日付比較は `>=` でなく `OrderedQ`(WL の `>=` は文字列を評価しない)。

### SourceVaultCaneAnomalyScheduleTick[opts](2026-07-14 追加)
service 低頻度 hook 用の due 判定+実行 tick(servicemanager の service ループから弱結合で定期呼び出し。
判定周期は `$SourceVaultCaneAnomalyTickIntervalSeconds`(既定 600s)、実行間隔は profile 内 ScheduleSpec の
IntervalSeconds)。Enabled/Scheduled/非 Paused かつ前回 run から IntervalSeconds 経過のときだけ
`SourceVaultRunCaneAnomalyWorkflow[]` を **1 回**実行(catch-up は遅延分を多重実行しない)。多重 tick は
run の idempotency(同一 idemKey→Reused)で安全。**Reused でも pipeline-status の liveness を更新**
(LastScheduleOutcome 付き。空 streams の縮退で probe が偽 PipelineStale にならないように)。決して throw せず
`<|Status: Disabled|NotDue|Ran|Reused|RunFailed|ProfileUnavailable|>`。NotDue は `NextDueInSeconds`、Ran/Reused は `RunId, AnomalyCount, HypothesisCount`、RunFailed は `Detail` を付ける。Options: `"RunFn"`(Automatic、注入シーム=テスト用。引数なしの関数で Completed な run record を返す)。
IntervalSeconds が数値でないか 60 未満なら 86400 とみなす(probe の PipelineStale 判定も同じ値を使う)。
有効化手順: owner が `SourceVaultRegisterCaneAnomalySchedule[<|"IntervalSeconds"->86400|>,
"OwnerAuthorization"->True]` → service 再起動(rule105 §8)で反映。

### SourceVaultRunCaneAnomalyWorkflow[input, opts] / SourceVaultRunCaneAnomalyWorkflow[] / SourceVaultCaneAnomalyWorkflowRuns[opts]
観測専用ワークフロー本体。`input=<|"Streams"-><|streamKind->streamData...|>, ("Window")|>`。段階: baseline 維持(active baseline があれば使用)→
stream 別逸脱検知 → lineage 分類 → 事前登録 active pair のみ相関 → hypothesis → report。**owner 状態ストリームは
OwnerStateOptIn 無しに読まない**(SkippedOwnerStateStreams。受入 100)。`ProfileVersion x InputSnapshotDigest x Window`
の idempotency key で**冪等**(再実行は既存 completed run を再利用し `Reused->True`、event/baseline を二重更新しない=§4.23)。
引数なし形式 `SourceVaultRunCaneAnomalyWorkflow[]` は空 streams で実行する簡便形。
Options: `"Window"`(Automatic=入力 streams から自動導出)、`"Profile"`(Automatic=SourceVaultAnomalyWorkflowProfile[])。
戻り値 `CaneAnomalyWorkflowRun`(ObjectClass="SourceVaultCaneAnomalyWorkflowRun")は `WorkflowRunId, ProfileRef, ProfileVersion, InputSnapshotDigest, IdempotencyKey, BaselineEpochRefs, WindowStart, WindowEnd, Watermarks, ProcessedStreams, SkippedOwnerStateStreams, InsufficientBaselineStreams, OutputEventRefs, AnomalyCount, HypothesisCount, MechanicalCouplingCount, Status->"Completed", StartedAt, CompletedAt, ModelVersion` を持ち、`Enforcement->"ObserveOnly", EnforcementActions->{}`(Notifications/Containments
キーを持たない)。DirectLineage pair は MechanicalCouplings として run の event record に記録(仮説にしない)。Runs は run record を CompletedAt の新しい順に返す。Options for Runs: `"Limit"`(20)。

### SourceVaultCaneDiagnosticsProbe[] / SourceVaultCaneSensitiveDoctor[opts] / SourceVaultRegisterCaneDiagnostics[]
**二層分離**(§5.15)。通常 probe は `<|"Health"->"OK"|"Degraded"|"Failing","ReasonCode"->"PipelineHealthy"|
"PipelineStale"|"PipelineFailed"|>` **のみ**。Health は検知 pipeline の liveness だけで決まり、**sensitive alert の
有無で変化しない**(PendingSensitiveAlerts/owner 状態/hypothesis id/SLV ref を出さない)。未実行(pipeline-status 無し)は schedule 有効かつ非 Paused なら Degraded/PipelineStale、manual なら OK。前回 run が Completed でなければ Failing/PipelineFailed。`PipelineStale` は schedule が有効で、実行予定(前回 + IntervalSeconds)から profile の FreshnessSeconds(既定 86400)を超えて遅れているとき(毎日実行なら前回から 48 時間超)。SensitiveDoctor(Options: {})は local UI
限定の詳細(`ObjectClass->"SourceVaultCaneSensitiveDoctor", PendingSensitiveAlerts, PendingSensitiveAlertCount, RecentHypotheses, RecentAnomalies, MechanicalCouplings, Note`。逸脱・仮説・lineage・分母/coverage を含む。heartbeat/cloud/mail に出してはならない)。
Register は `SourceVaultDiagnosticsRegisterProbe` へ弱く冪等に登録(未ロードなら no-op=rule 11)。→ `<|Status->"Registered", ProbeId->"CaneAnomalyPipeline"|>` または `<|Status->"Skipped", Reason->"DiagnosticsUnavailable"|"RegisterException"|>`。