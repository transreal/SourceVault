# SourceVault_cognition.wl API

Cane Phase 0: SensitiveLocalVault 契約(認知系データの保存境界・暗号化・crypto-shredding 消去)。
仕様: `sourcevault_cane_knowledge_home_mining_spec_v0_7.md` §2 I-1/I-3b/I-9・§4.11。
decision record: `SourceVault_info/design/sourcevault_cane_phase0_decisions_v1.md`。

人間 subject の認知系 event(OperationalSignalSampled / CognitiveSelfReported / RecallAssessed /
ThinkingContextSnapshotted 等)の**唯一の書込み口**。root は `<LocalState>/sensitive/cognition/`
(同期対象外)。PrivateVault/CoreRoot 配下は sink guard が実行時拒否(fail-closed)。
shard(subject×月)毎の AES256 鍵(NBAccess KeyRef、backend=SystemCredential/DPAPI)で行単位暗号化し、
消去=鍵削除(crypto-shredding)+ファイル削除+削除後検査。鍵喪失=復元不能(設計どおり)。

### $SourceVaultCognitionEnabled
型: Boolean, 既定 True。マスタースイッチ。False で全書込み拒否(「全推定を停止」の保存層実体)。

### $SourceVaultCognitionRetentionDays
型: Integer, 既定 730。retention 上限日数(§2 I-3b)。

### SourceVaultCognitionInitialize[opts]
SensitiveLocalVault を初期化(冪等)。sink guard / 鍵 backend 検査(SystemCredential 必須。
`"AllowMemoryBackend"->True` はテスト専用)/ 除外チェックリスト README 生成。
→ `<|Status, Root, Backend, MemoryBackendAllowed|>` / Failure
Options: `"Root"`(Automatic)、`"AllowMemoryBackend"`(False)。

### SourceVaultCognitionStatus[]
→ `<|Initialized, Root, Backend, Enabled, SubjectCount, ShardCount|>`

### SourceVaultCognitionAppendEvent[event, opts]
認知系 event を暗号化追記(専用 API)。必須: `"SubjectRef"`, `"OccurredAtUTC"`(bitemporal)。
`"ObservedAtUTC"` / `"EventId"`("cogev:<ULID>")自動補完。停止中/未初期化/検証失敗/sink 違反は Failure。
→ EventId 付き event / Failure
Options: `"Root"`(Automatic)。

### SourceVaultCognitionEvents[subjectRef, opts]
復号読み出し(OccurredAtUTC 昇順)。crypto-shred 済み shard は `Notes` に `"Shredded:<period>"`
として報告され本文は返らない(復活しない)。
→ `<|Events, Notes|>`
Options: `"Period"`(All | "yyyy-mm")、`"Root"`。

### SourceVaultCognitionSubjects[opts]
shard index にある subject ref 一覧(local のみ)。

### SourceVaultCognitionErase[subjectRef|All, opts]
物理消去(crypto-shredding)。削除 manifest(shard ファイル+KeyRef+bytes 列挙)→(実行時)
鍵削除→ファイル削除→index 更新→削除後検査(ファイル不存在+鍵 Missing+読み戻し空)→
metadata のみの監査行(subjectToken ハッシュ・件数。値/subject 平文なし)。**既定 DryRun=True**(impact report)。
→ `<|Manifest, Executed, Inspection(<|FilesGone,KeysGone,ReplayEmpty,Passed|>), BestEffortNote|>`
Options: `"Period"`(All | "yyyy-mm")、`"DryRun"`(True)、`"Root"`。

### SourceVaultCognitionPruneExpired[opts]
retention 超過 shard を消去機構で処理。→ `<|Cutoff, ExpiredShards, Results|>`
Options: `"DryRun"`(True)、`"Root"`。

### SourceVaultCognitionSetEnabled[True|False]
マスタースイッチ切替(即時)。

## Phase 1D: OperationalSupportSignal v0(観測専用 shadow)

決定的・LLM 不使用。入力は Claude Code セッション digest のみ(返信遅延・締切見落としは使わない=循環回避)。
出力は SensitiveLocalVault のみで、**LLM prompt / 下流 action / authorization へ一切接続しない**(ShadowOnly)。
SupportNeedTier は「操作支援を増やす必要性」であり能力・認知レベルではない。共通 Tier は存在しない(ExecutionRiskTier と相互変換しない)。

### $SourceVaultCognitionMinBaselineDays
型: Integer, 既定 14。tier 算出に必要な最小ベースライン日数。未満は `Missing["InsufficientBaseline"]`
(cold start 不変条件: 通知・下流利用なし)。

### SourceVaultOperationalSignalEstimate[opts]
日次特徴(Sessions / UserMessages / LateHourRate / RetrySimilarityRate=連続プロンプト類似率)を
個人内ベースライン(median+MAD、悪化方向のみ+量は絶対偏差 0.5 重み)と比較し DeviationScore と
SupportNeedTier(Low<0.8 / Medium<1.6 / High)を出す。日次 sample を冪等に永続(当日 partial は永続しない。既存 SignalDate はスキップ)。
→ `<|Days, PersistedDates, MinBaselineDays, Method="opsig-v0", Status("OK"|"NoDigests")|>`
Days 各要素: `<|Day, Features, Covariates, DeviationScore, SupportNeedTier, Partial|>`
Options: `"Digests"`(Automatic=`SourceVaultClaudeCodeSessions[]`)、`"Subject"`("ent-owner")、
`"WindowDays"`(30)、`"TimeZoneOffsetHours"`(9)、`"Persist"`(True)、`"Root"`(Automatic)。

### SourceVaultHumanSupportProfile[subjectRef, opts]
typed projection(§4.5.2)。→ `<|SubjectRef, ObservableSignalsLatest, SupportNeedEstimate(<|SupportNeedTier,
Confidence->"Low", AsOfDate|> | Missing["InsufficientBaseline"] | Missing["NoSignals"]), SelfReports, SignalSamples,
Window, BaselineVersion, ShadowOnly->True|>`
Options: `"WindowDays"`(90)、`"Root"`(Automatic)。

### SourceVaultRecordCognitiveSelfReport[score, opts]
自己申告(score は 1..5 の整数)を記録(shadow 比較のアンカー)。→ EventId 付き event / Failure
Options: `"Subject"`("ent-owner")、`"OccurredAtUTC"`(Automatic)、`"Note"`("")、`"Root"`(Automatic)。

### SourceVaultCognitionCompareView[opts]
日次 DeviationScore/SupportNeedTier と self-report を並べる local 専用 Dataset(shadow 評価面)。列: Date, DeviationScore, SupportNeedTier, SelfReport。
Options: `"Subject"`("ent-owner")、`"WindowDays"`(30)、`"Root"`(Automatic)。

## 不変条件(実装で担保)

- I-1: 書込み先は SensitiveLocalVault のみ。PrivateVault/CoreRoot 配下 root は実行時拒否。
  平文は vault 内にも残らない(行単位暗号化)。監査行は metadata のみ。
- I-3b: retention 上限+owner による停止/消去。消去後の replay で復活しない(検査で保証)。
- I-9: bitemporal(OccurredAtUTC 必須・ObservedAtUTC 自動)。欠落 fail-closed。

## Phase 1E: action risk taxonomy + Guard shadow(enforce しない)

決定的。認知系推定は入力に含まれない(1D の §8 昇格ゲート前)。Deny という decision class は存在しない(I-2)。
Commitment は認知推定の入力に使わない(循環回避)。event は通常 store・内容最小化(本文/宛先/認知数値なし)。

### SourceVaultActionRiskClassify[actionSpec] → Association
taxonomy から RiskLevel を決定的に分類。
actionSpec: `<|ActionKind, Reversibility(Draft|Undoable|Irreversible。既定 Undoable), Reach(Self|KnownRecipients|Organization|Public。既定 Self), SensitivityGap(privacy降下量。既定 0.), ImpactDomains(Financial|Legal|Health|Safety のリスト。既定 {}), TimeConstraint, RecipientCount|>`
High: Irreversible かつ(Reach が Organization/Public or gap>0 or ImpactDomains 非空)。Medium: gap>0 / Irreversible / 広い Reach / ImpactDomains 非空のいずれか。他は Low。
→ `<|RiskLevel(Low|Medium|High), Taxonomy, ReasonCodes("Irreversible","WideReach:<reach>","PrivacyDowngrade","Impact:<domains>")|>`

### SourceVaultGuardEvaluate[actionSpec, opts]
shadow 評価: High→TimedDefer / Medium→Confirm / Low→Standard の**推奨のみ**。
`GuardDecisionRecorded`(ShadowMode→True, PolicyVersion="guard-shadow-v0")を通常 event store に記録(内容最小化)。
→ `<|Decision, RiskLevel, ReasonCodes, ShadowMode->True|>`
Options: `"Persist"`(True)。

### SourceVaultCommitmentObserve[spec] → Association
Commitment 観測記録(§4.8)。spec キー: Kind(MailReply|Todo|EventPreparation|Deadline|Recurring)、SourceRefs、Deadline、ReminderAt、PreparationLeadTime、GracePeriod、DetectionBasis、Title。
CommitmentId("svcommit:<ULID>")・Status->"Open"・ObservedAtUTC を補完し `CommitmentObserved` を記録。補完済み record を返す。

### SourceVaultCommitmentSetStatus[cid, status, opts] → Association
状態遷移(Done|NotNeeded|HandledElsewhere|Delegated|Snoozed|Open)を `CommitmentStatusChanged` として記録し event を返す。
Options: `"OwnerCorrection"`(Missing[]。owner 訂正=ground truth)、`"FalseAlarm"`(False。検出誤り)。

### SourceVaultCommitments[opts] → List
event replay で Commitment 一覧(最新状態)を返す。
Options: `"Status"`(All | _String)、`"Limit"`(200)。

### SourceVaultGuardRecordParallel[gateResult, actionSpec, opts]
既存 gate の判定と shadow 推奨の**並走記録**(enforce しない)。gateResult は Association(Decision キー)または文字列。`GuardParallelRecorded` を記録。
Agreement=(Permit∧Standard)∨(Deny∧非Standard)。
→ `<|GateDecision, ShadowDecision, RiskLevel, Agreement|>`
Options: `"Persist"`(True)。

### SourceVaultGuardShadowStats[opts]
記録(GuardDecisionRecorded / GuardParallelRecorded / GuardMailParallelRecorded)の集計(false intervention 評価=§8 昇格材料)。
→ `<|ShadowCount, DecisionByAction, ParallelCount, ParallelAgreementRate, ParallelDisagreements(最大20), MailParallelCount, MailAlignmentRate, MailMisaligned(最大20)|>`
Options: `"Limit"`(2000)。

### SourceVaultPlanMessageReleaseWithGuardShadow[spec, opts]
1E 結線。既存 `SourceVaultPlanMessageRelease`(正準ゲート)を**一切変えずに**呼び、同じ action の
Guard shadow 推奨(action risk taxonomy: MailSend/Irreversible/Reach(list-like 宛先で Organization、他は KnownRecipients)/
SensitivityGap(redaction/capsule 発生で 0.3、他は 0))を並走記録する(enforce しない)。既存 plan に `"GuardShadow"`
キー(`<|Decision, RiskLevel, ReasonCodes, Aligned, ShadowMode|>`)を additive に付与(既存 caller 無影響)。plan が Association でなければそのまま返す。
`GuardMailParallelRecorded`(内容最小)を記録。Aligned=ゲート(常に確認要)と shadow がともに慎重か。
→ plan + "GuardShadow"
Options: `"Persist"`(True)。

## Phase 1G: owner 入力支援(決定的コア)

I-12: SupportNeedTier を prompt error 判定に使わない(input 固有 signal のみ)。original prompt は
SensitiveLocalVault に immutable 保存。不可逆 action は常に commit 前 owner 確認(権限は広がらない)。
無応答は承認ではない。I-13: ModelFacingPolicy には mode 指示のみ(支援状態・理由・signal を LLM に渡さない)。

### SourceVaultOwnerInputRiskAssess[input] → Association
決定的評価: InputSegments(`<|Text, Role|>`。Role=OwnerInstruction|QuotedData。`>`始まり/Quote/From:等ヘッダ/URL は untrusted data)、
Signals(AmbiguousReferent/RecipientUnspecified/PotentialQuotedDataRelease/IrreversibleActionRequested)、
PromptInterpretationRisk(IrreversibleActionRequested 以外の signal 数 0→Low / 1→Medium / 2以上→High)。
→ `<|InputSegments, Signals, PromptInterpretationRisk, IrreversibleActionRequested, OriginalPromptDigest|>`

### SourceVaultAssistOwnerInput[input, opts]
支援 case を開く。AssistanceMode: 不可逆+High→DraftOnly(+結果を分ける最小の一問)/不可逆→
ConfirmBeforeCommit/不明瞭(Risk≠Low)→ReviewEnhanced/明確+可逆→Normal。case(`OwnerInputAssistanceCase`、OriginalInput 含む)は SensitiveLocalVault に永続。
→ `<|AssistanceCaseId("svassist:<ULID>"), AssistanceMode, ClarificationQuestion(String | Missing["NoQuestion"]), Assessment, ModelFacingPolicy(<|Mode,
CommitRequiresOwnerConfirm|> のみ)|>`
Options: `"Persist"`(True)、`"Root"`(Automatic)、`"Subject"`("ent-owner")。

### SourceVaultAssistanceRecordOutcome[caseId, outcome, opts]
`OwnerInputAssistanceOutcome` を SensitiveLocalVault に記録(intent preservation 測定=§8)。outcome: Association(ChosenIntentRef/OwnerCorrection/IntentPreserved(True|False))。
Options: `"Root"`(Automatic)、`"Subject"`("ent-owner")。

## 1G ClaudeEval 入口 shadow recorder(非侵襲 hook・opt-in。2026-07-15)

ClaudeCode`ClaudeEval に **DownValues swap hook**(skill package-hook-installation-patterns 準拠:
Block 不使用/opts___ pass-through/CheckAbort 復元/Enable-Disable 冪等/非 String 形は素通し)を装着し、
owner prompt を `AssistOwnerInput["Persist"->False]`(決定的・LLM 不使用)で評価して内容最小化 event
`OwnerInputShadowRecorded`(AssistanceMode/Risk/Signals 名/IrreversibleActionRequested/HasClarificationQuestion/SegmentCount/QuotedSegments/PromptChars/PromptDigest のみ。**prompt 本文は記録しない**=I-13、PolicyVersion="ownerinput-shadow-v0")
を残してから必ず原本を無変更引数で呼ぶ。side 処理は TimeConstrained 2s+Quiet=hot path 影響ゼロ、
判定は一切 enforce しない。**自動 enable しない**(課金・対話ホットパスの安全側=owner が FE で明示的に
Enable する opt-in)。

### SourceVaultEnableOwnerInputShadow[opts]
hook 装着(冪等)。→ `<|Status("Enabled"|"AlreadyEnabled"|"MissingDependency"), HookTarget, PersistCases|>`(ClaudeEval 未ロードは MissingDependency)
Options: `"PersistCases"`(False。True で 1G の SensitiveLocalVault case も併 record=要 cognition 初期化)。

### SourceVaultDisableOwnerInputShadow[]
hook を外し DownValues を原状復元(冪等)。→ `<|Status("Disabled"|"AlreadyDisabled")|>`

### SourceVaultOwnerInputShadowStatus[]
→ `<|Enabled, HookTarget, OriginalDVCount, PersistCases|>`

### SourceVaultOwnerInputShadowStats[opts]
`OwnerInputShadowRecorded` を集計(1G 本結線の昇格判断材料=§8)。
→ `<|CallCount, ByMode, ByRisk, SignalCounts, IrreversibleRate(Missing["NoData"] あり)|>`
Options: `"Limit"`(2000)。