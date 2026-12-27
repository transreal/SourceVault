# 調査メモ: マイニング層・記憶の代謝・Cane / Knowledge Home (the KG の下調べ)

- 調べた日: 2026-12-26。読み取りだけ。Wolfram のカーネルは起動していない。所有者の実データ (udb、LocalState、メール・成績) の中身は読んでいない。
- 対象 (MyPackages 直下の正本): `SourceVault_mining.wl` (3081 行)、`SourceVault_cognition.wl` (945 行)、`SourceVault_knowledgehome.wl` (1040 行)、`SourceVault_anomaly.wl` (1000 行)、`SourceVault_adjudication.wl` (489 行)、`SourceVault_identity.wl` (1025 行。うち 370〜893 行が identity 本体)。
- あわせて読んだもの: `SourceVault_core.wl` のイベントログ、`SourceVault_crosslink.wl` / `SourceVault_searchview.wl` / `SourceVault_webingest.wl` の操作ログの部分、仕様 `ドキュメント/sourcevault_self_organizing_mining_identity_tag_spec_v0_1.md`、`ドキュメント/sourcevault_llmwiki_datastore_requirements_draft.md`、`SourceVault_info/design/sourcevault_cane_knowledge_home_mining_spec_v0_1.md`・`v0_2.md`、`SourceVault_info/docs/api_mining.md` (章立てだけ)。
- 以下、行番号は `ファイル名:行`。「0 件」は MyPackages 直下の全 `*.wl` に対する `grep -c` の結果。

---

## 1. 概要

1. マイニング層は「イベントを積む → 再生 (replay) して射影 (projection) を作る → 所有者の決定イベントで状態が変わる」という部品の集まりである。対象は `TargetURI` / `ObjectURI` という文字列で指す。**オブジェクト同士を結ぶ辺・超辺・グラフ構造は実装されていない** (仕様 §9.1 にはあるが、`ObjectRelation|object_relations|RelationAsserted|"cites"|derivedFrom|coauthorWith|cooccursWith|EntityMergeProposal|MiningAnnotation` は全 `*.wl` で 0 件)。
2. 「提案 → 所有者の確認 → 確定」は `EntityLinkProposal` (識別子 → 実体) と `TagAssertion` (オブジェクト → タグ) の 2 つに実装済み。純関数の replay、reject は負の証拠として残る、自動確定は既定で off。型は the KG の「グラフをまたぐ辺の提案」にそのまま写せるが、引数が (識別子, 実体) の 2 項に固定されているので、辺用の新しいレコードが要る。
3. 「所有者のいまの関心」の信号は 3 系統に分かれて記録されている: (a) mining の `ObjectInteractionRecorded` (本番の書き手は crosslink のクリックだけ)、(b) searchview の `TopicItemInteraction` (Knowledge Home の View からは既定 off)、(c) webingest の参照イベント (機ローカルの月別 JSONL + Dropbox への rollup、半減期 90 日の重要度。書き手は Web の検索と取り込み)。ノートブックを開いた・編集した、スライドを作った、メールを読んだ、という記録の結線は無い。
4. 「現在地」に最も近い既存の部品は `SourceVaultKnowledgeHomeTopicPosition` (生テキストも受け、topic の重みベクトル・根拠・`UnknownMass` を返す、決定的・LLM 不使用) と `SourceVaultKnowledgeHomeSuggestNextNodes` (3 リングの提案)。ただし対象の空間は OOPS の topic 語彙だけ。仕様上の `ThinkingContext` / `SourceVaultThinkingContextEstimate` (開いているノートブックも入力) は設計済みで未実装 (0 件)。
5. イベントログは 1 件 1 ファイル (JSON + `.sha256`)。4.5 万件規模で、EventClass を渡さない読みは 20〜225 秒かかる。仕様が求める rollup はイベントログには無い。
6. cognition・anomaly・adjudication は Cane の安全側の層 (機微な状態の保存境界、観測だけの異常検知、複数 LLM の裁定) で、the KG の部品というより「守るべき決まり」と「転用できる手続き」を与える。

---

## 2. データモデル

### 2.1 TagAssertion (オブジェクト → タグ)

`SourceVaultMakeTagAssertion[targetURI, tag, opts]` (`SourceVault_mining.wl:567`、Options は 559-566)。

| キー | 内容 |
|---|---|
| `TagAssertionID` | `"tag:" <> UUID` |
| `TargetURI` | 対象の URI (文字列) |
| `Tag`, `TagNamespace` | タグと名前空間 |
| `TagClass` | `UserTag` / `TopicTag` / `AccessTag` / `DenyTag` / `Facet` |
| `SourceKind` | `Manual` / `Imported` / `Mining` / `System` |
| `SourceRef`, `EvidenceRefs`, `Confidence` | 由来・根拠・確信度 |
| `Status`, `ReviewState` | 状態。緩める方向 (`AccessImpact` が MayLoosen) で Manual 以外は `NeedsHumanReview` を強制 (576) |
| `AccessImpact`, `ExpiresAtUTC`, `PinnedByProbeRefs`, `ErrorBookRefs`, `AuditState` | 記憶の代謝との結び付き |
| `AccessLevel` | 既定 0.85 |
| `CreatedBy`, `CreatedAtUTC` | 作成者・時刻 |

イベント: `TagAsserted` (595)、`TagDecisionRecorded` (601。accept / reject / snooze)、`TagAssertionSuperseded` (608)。
射影: `SourceVaultReplayTagAssertions[events]` (628) → `SourceVaultObjectTags[assertions, targetURI]` (661-682)。active だけを残し、reject されたものは同じ (SourceKind, Tag) を抑える。Tombstoned なら空。戻り値は `Tags / TopicTags / AccessTags / PendingAccessTags / DenyTags / Assertions`。

### 2.2 AuthorshipAssertion (オブジェクト → 識別子)

`SourceVaultMakeAuthorshipAssertion[objectURI, opts]` (`mining.wl:723`)。
`AuthorshipID ("auth:"<>UUID)`, `ObjectURI`, `ObjectClass`, `Role`, `IdentifierRef`, `EntityRef` (既定 `Missing["Unlinked"]`), `DisplayName`, `SourceField`, `ExtractionSource`, `Confidence`, `EvidenceRefs`, `AccessLevel`, `CreatedAtUTC`, `Status`。イベントは `AuthorshipObserved`。

`IdentifierRef` の書式は mining 側で `"idf:personname:" <> 正規化した名前` (866、1611、2781) と `"idf:email:" <> 小文字のアドレス` (880)。

### 2.3 EntityLinkProposal (識別子 → 実体。提案 → 確認 → 確定)

`SourceVaultMakeEntityLinkProposal[identifierRef_String, entityRef_String, opts]` (`mining.wl:748`、Options 742-747)。

| キー | 内容 |
|---|---|
| `ProposalID` | `"elp:" <> UUID` |
| `CandidateIdentifierRef`, `CandidateEntityRef` | 結ぶ 2 項 (どちらも文字列) |
| `CandidateKind` | 既定 `SamePerson` |
| `Score`, `ScoreVersion` (`"EntityScorer-v0"`), `FeatureVector` | 採点 |
| `PositiveEvidenceRefs`, `NegativeEvidenceRefs` | 根拠 (正・負) |
| `ProposedByRunID`, `ProposedAtUTC`, `LastScoredAtUTC` | 由来 |
| `Status` | 既定 `pending`。決定で `accepted` / `rejected` |
| `Decision`, `AuditState`, `AccessLevel` | 決定・監査・アクセスレベル |

イベント: `EntityLinkProposed`、`EntityLinkDecisionRecorded` (766。accept → accepted、reject → rejected、snooze → pending のまま)。
射影: `SourceVaultReplayEntityLinkProposals[events]` (780-788。決定を `DecidedAtUTC` の順に Fold)。
自動確定の関門: `SourceVaultEntityLinkAutoConfirmEligibleQ[p, allProposals, policy, opts]` (806-811)。`policy["Enabled"]` 既定 False、`Threshold` 既定 0.98、同じ組の reject の履歴が無い (`iSVMPriorRejectedQ` 800-802)、blocking で open の ErrorBook が無い、監査の停止が無い、をすべて満たすときだけ True。
I/O: `SourceVaultProposeEntityLink` (826)、`SourceVaultDecideEntityLink` (836)。

### 2.4 Identifier / Entity (identity の 2 層のアドレス帳)

`SourceVault_identity.wl:370-381` の設計: 第 1 層 Identifier (生の email / SNS / URI を 1 レコード、メール取込で自動登録)、第 2 層 Entity (人・組織・Bot・ML・サービス。識別子を束ねる)。

- Identifier (`identity.wl:474-481`): `Type "SourceVaultIdentifier"`, `SchemaVersion 1`, `IdentifierId`, `Kind`, `Value` (正規化値), `ObservedNames`, `Token` (AddressBook の MAC 鍵の HMAC。鍵が無ければ `Missing["NoKey"]`), `FirstSeen`, `LastSeen`, `Count`, `Provenance` (メールボックス名), `EntityRef` (既定 `Missing["Unlinked"]`)。
  `IdentifierId` は `"idf-" <> 小文字の kind <> "-" <> SHA-256 の先頭 16 桁` で、(kind, 正規化値) から決定的 (442-443)。
- Entity (`identity.wl:530-556`): `Type "SourceVaultEntity"`, `EntityUid` (整数。所有者は 1), `EntityId` (`"ent-" <> uid`), `Kind` (既定 Person), `Identifiers` (IdentifierId のリスト), `MemberOf`, `Categories`, `Group`, `PriorityWeight`, `ContactAccessProfile` (既定は fail-closed: `EstimatedAccessPL 0.0`, `MaxPlaintextPL 0.0`, `DenyTags {"NoEmailUnlessDeclassified"}` — 518-521), `DisplayName`, `Names`。
- 双方向リンク: 順方向 `Identifier.EntityRef`、逆方向 `Entity.Identifiers`。`SourceVaultLinkIdentifierToEntity` (577-593) が両側を同時に更新。`SourceVaultRecomputeOwnershipLinks` (793-876) が全走査で答え合わせと修復をし、食い違いは Identifier 側を正とする (787)。同じ関数の pass 3 が `EntityLinkProposal` のイベントから Entity の `SuggestedIdentifierRefs` / `RejectedIdentifierRefs` / `EvidenceSummary` を作り直す (839-866)。
- 保存: `<PrivateVault>/identity/identifiers.jsonl` と `entities.jsonl` (421-427)。全件を書き直す方式 (706-711)。メモリ上は `$iSVIDIdentifiers` / `$iSVIDEntities` (416-417)。

### 2.5 ObjectInteraction / ObjectSignals (操作の記録と重要度)

`SourceVaultMakeObjectInteraction[targetURI, actorKind, interactionKind, opts]` (`mining.wl:1261-1269`)。
`InteractionID ("oint:"<>UUID)`, `TargetURI`, `ObjectClass`, `ActorKind`, `ActorID`, `InteractionKind`, `Weight`, `QueryRef`, `RunID`, `ContextRef`, `CreatedAtUTC`, `AccessLevel` (0.85)。

重み (`iSVMInteractionWeight`、1248-1256): Open 0.3 / Read 0.3 / MarkRead 0.1 / MarkUnread 0.1 / SearchClick 0.4 / Retrieve 0.2 / ContextInclude 1.0 / Cite 1.0 / Edit 1.0 / Annotate 0.8 / Tag 0.8 / Pin 1.0 / Star 0.8 / Accept 0.7 / Reject 0.3 / Dismiss 0.2 / その他 0.5。

イベント: `ObjectInteractionRecorded` (1271)、`ObjectImportanceSet` (1275)。
射影: `SourceVaultReplayObjectSignals[events, targetURI]` (1297-1318)。

```
eff = Max[ownerImp, 0.7 llmImp, If[pin =!= "none", 0.95, 0.],
          1 - Exp[-0.15 ownerRC], 0.7 (1 - Exp[-0.10 llmRC])]
```

戻り値: `TargetURI, OwnerRefCount, LLMRefCount, OwnerImportance, LLMImportance, PinState, OwnerReadState, OwnerDismissed, EffectiveImportance`。
**時刻を使わない** (最後に触った時刻・時間減衰が無い)。仕様の表 (`llmwiki` §8.8.4、678-773 行) にある `SearchClickCount`, `LastOwnerInteractionAtUTC`, `LastLLMInteractionAtUTC`, `SignalVersion` などは実装に無い。1 つの `targetURI` ごとの計算で、「最近よく触ったもの上位」のような横断の集計も無い。

### 2.6 記憶の代謝のレコード (`mining.wl:1135-1420`)

| レコード | ID の頭 | 対象の指し方 | 定義 |
|---|---|---|---|
| DiagnosticProbe | `probe:` | `TargetURI` (1 つ) | 1140 付近 |
| ProbeRun | `prun:` | `ProbeID` | 1155 付近 |
| ErrorBookEntry | `err:` | **`TargetRefs` (リスト)** | 1171 |
| PinnedFact | `pin:` | `TargetURI` | 1225 |
| MemoryBranch | `branch:` | **`TargetRefs` (リスト)** + `BranchKind`, `Rationale`, `Gravity` | 1326 |
| AuditRecord | `audit:` | `TargetRef` | 1338 付近 |
| CompilationConstraint | `cc:` | — | 1390 付近 |
| MetacognitiveAssessment | `metacog:` | `TargetRef` | 2424-2552 |

`SourceVaultMemoryVitalityScore[scopeRef, opts]` (1373) は probe の合格率・ErrorBook の再オープン率などから健全度を出す。

### 2.7 MiningObject (仕様上の統一の抽象)

仕様 `identity_tag_spec` §0.1 (42-61) と §4.1 (314-345)、`llmwiki` §8.8 (543-585) は、要約・タグ・関係・クラスタ・可視化などマイニングの成果物をすべて MiningObject として扱うと定める。
実装にあるのは `SourceVaultMetacognitiveAssessmentToMiningObject` (`mining.wl:2498-2512`) だけで、`MiningObjectID, MiningObjectType, Scope, TargetRefs (リスト), Result, ScoreVector, Confidence, ReviewState, Status, CreatedAtUTC, AccessLevel` を作る。イベントは `SourceVaultMiningObjectAddedEvent` (2514)。汎用の `SourceVaultMakeMiningObject` は無い (0 件)。

### 2.8 対象 URI と ID の体系

| 書式 | 作る場所 | 指すもの |
|---|---|---|
| `sv://mail/<RecordId>` | `mining.wl:916` (`iSVMMailObjectURI`) | maildb のメール |
| `sv://mail/<Counter>` | `knowledgehome.wl:213` (`iKHMailRef`) | **OOPS アーカイブの通し番号のメール** (同じ接頭辞で別物) |
| `sv://eagle/<ItemId>` | `mining.wl:955` 付近 | Eagle の項目 |
| `sv://web/<ContentHash の先頭 64 字まで>` | `mining.wl:2841-2845` | 取り込んだ Web 文書 (無ければ `sv://web/unknown`) |
| `sv://snapshot/sha256/<hex>`、`src-...`、URL | `SourceVault.wl:3933-` (`SourceVaultResolveReference`) | source の解決 |
| `svtopic:oops:<ns>:<id>` | oopsseed | OOPS の topic |
| `svtopic:kh:<ULID>` | `knowledgehome.wl:608-631` | 所有者が作った topic |
| `svkhpara:<ULID>` | `knowledgehome.wl:647-669` | 所有者が追記した段落 |
| `svtext:<hash>` | `knowledgehome.wl:787-813` | 位置づけに渡した生テキスト (保存しない) |
| `svcase:` / `svcand:` / `svclaim:` | `adjudication.wl:96-120` | 裁定の案件・候補・主張 |
| `cogev:<ULID>` | `cognition.wl:274-315` | 認知系のイベント |
| `evt:<UUID>` | `core.wl:1069-1109` | 汎用イベント |

`sv://<種類>/` の出現数 (SourceVault*.wl ほか): object 39 / snapshot 36 / mail 33 / computenb 20 / record 12 / artifact 12 / hash 11 / release 7 / directive 6 / packageapi 5 / chunk 5 / web 4 / kb 3 / file 3 / slidetalk 2 / nbcell 2 / mailsession 2 / workflow 1 / kg 1 / eagle 1。**全体を束ねる登録簿や正規化の関数は無い。**

### 2.9 Knowledge Home の状態とイベント

- 状態 `$svKHState` (`SourceVaultKnowledgeHomeBuildState[mails, opts]`、`knowledgehome.wl:222-288`): `Loaded, MailByCounter, Counters, SurfaceIndex, RefLabel, RelationGraph, MailTopics, TopicTimeline (topicRef → Counter の昇順), TopicLabel, QuoteOut, QuoteIn (引用・被引用の双方向), ExtensionEntries, Extension, TopicKHTimeline, MailToItem, TopicAssignMode`。topic の割り当ては Gold / Explicit / Auto (`$svKHAutoTagMailLimit = 300`)。
- 追記のイベント (`<PrivateVault>/knowledgehome/kh-events.jsonl`、577-602。JSONL の追記、`SourceVaultWithLock`):
  - `KnowledgeHomeTopicItemMinted` (608-631): `EventId "khev:"`, `TopicItemRef`, `CanonicalLabel`, `OwnerRef`, `PrivacyLevel 0.6`, `AliasKi`, `Alias "ki N"`, `AliasHistory`, `CreatedAtUTC`, `DeviceID`
  - `KnowledgeHomeParagraphAdded` (647-669): `ParagraphRef`, `Body`, `TopicRefs`, `QuoteRefs`, `ExplicitTopics`, `PrivacyLevel`, `Tags`, `Author`, `CognitiveContextRef`, `SupersedesRef`
  - `KnowledgeHomeParagraphSuperseded` (694)
- 位置づけ `SourceVaultKnowledgeHomeTopicPosition[entry, opts]` (823-882) の戻り値: `ObjectClass, ObjectURI, Released, TopicWeights (L2 正規化した topicRef → 重み), TopicEvidence ({TopicRef, Weight, Method (OwnerConfirmed | SeedMatched | RelationExpanded), SourceSegmentRef, Confidence, PrivacyLevel}), AnchorTopicRefs, UnknownMass, Space (OOPSSeed | KHExtension | Mixed), MaxInputPrivacyLevel, VocabularyVersion, PipelineVersion "kh-pos-v1", InputDigest, DerivedAtUTC`。

### 2.10 認知系 (SensitiveLocalVault)

`SourceVaultCognitionAppendEvent` (`cognition.wl:274-315`): 必須 `SubjectRef`, `OccurredAtUTC`。`EventId "cogev:"<>ULID`, `ObservedAtUTC`。保存は `<LocalState>/sensitive/cognition/` (183-187) の shard (subject × 月、`<token>-<yyyy-mm>.cogx`、行ごとに暗号化、鍵の参照 `"svcog:<token>:<period>"`)。

### 2.11 汎用イベントログ (`SourceVault_core.wl`)

- `SourceVaultAppendEvent[event, opts]` (1069-1109): `EventID` が無ければ `"evt:"<>UUID`、`CreatedAtUTC` を補い、`Digest` を付ける。置き場は `events/YYYY/MM/DD/` (1062-1067)、ファイル名は EventID の `:` を `_` に替えた `.json` と `.sha256`。`SourceVaultWithLock["vault-write-event", ..., "TimeoutSeconds" -> 5]`。同じ EventID は digest が一致すれば成功 (冪等)、違えば `EventIdCollision`。
- `SourceVaultTransactionLog` (1234-1261): Options `"Limit" -> 100, "EventClass" -> All, "Since" -> All`。新しい順。
- EventClass つきの読みの索引 (1128-1232): `LocalState/events-index/<hash16>.json` (機ごと)。日フォルダの更新時刻で差分を取る。`EventClass` が文字列で `Since` が無いときだけ使い、失敗すれば全件読みに戻る。

---

## 3. 公開 API (the KG に関係するもの)

### 3.1 mining (`SourceVault_mining.wl`。公開シンボルは 130 個ほど、usage は 34-530)

| 関数 | 行 | 一言 |
|---|---|---|
| `SourceVaultMakeTagAssertion` / `SourceVaultAssertTag` | 567 / 701 | タグの主張を作る / イベントとして書く |
| `SourceVaultTagDecisionEvent` | 601 | タグの accept / reject / snooze |
| `SourceVaultReplayTagAssertions` / `SourceVaultObjectTags` | 628 / 661 | タグの replay と対象ごとの射影 |
| `SourceVaultMakeAuthorshipAssertion` / `SourceVaultAssertAuthorship` | 723 / — | 著者・送信者の観測 |
| `SourceVaultMakeEntityLinkProposal` / `SourceVaultProposeEntityLink` | 748 / 826 | 識別子と実体の結び付けの提案 |
| `SourceVaultDecideEntityLink` | 836 | 提案の決定 |
| `SourceVaultReplayEntityLinkProposals` | 780 | 提案と決定の replay |
| `SourceVaultEntityLinkAutoConfirmEligibleQ` | 806 | 自動確定してよいかの関門 |
| `SourceVaultExtractAllMail` / `SourceVaultExtractAllEagle` | 932 / 955 | メール・Eagle からの決定的な抽出 (一括) |
| `SourceVaultCommitAssertions` | 893 | 主張のリストをまとめてイベントに |
| `SourceVaultSecurityPreScan` / `SourceVaultSafetyQuarantinedQ` | 1012 / 1036 | 抽出の前の安全の下調べ |
| `SourceVaultMiningBoost` / `SourceVaultMiningRerank` | 1066 / 1077 | タグ・著者・重要度による上限つきの加点と並べ替え |
| `SourceVaultMinedSearch` | 1106 | 検索 + replay + 並べ替え |
| `SourceVaultMakeObjectInteraction` | 1261 | 操作の記録を作る |
| `SourceVaultObjectInteractionRecordedEvent` / `SourceVaultObjectImportanceSetEvent` | 1271 / 1275 | 操作・重要度のイベント |
| `SourceVaultReplayObjectSignals` | 1297 | 対象 1 つの信号の射影 |
| `SourceVaultMakeErrorBookEntry` / `SourceVaultReplayErrorBook` | 1171 / 1201 | 誤りの帳簿 |
| `SourceVaultMakePinnedFact` | 1225 | 留めた事実 |
| `SourceVaultMakeMemoryBranch` | 1326 | 記憶の枝 (TargetRefs はリスト) |
| `SourceVaultMemoryVitalityScore` | 1373 | 記憶の健全度 |
| `SourceVaultRunMiningPipeline` / `SourceVaultIterateUntilStable` | 1448 / 1489 | 下調べ → 隔離 → 抽出の骨組み / 不動点までの反復 |
| `SourceVaultReasoningRetrieve` / `SourceVaultRunWikiCompileRefine` | 1719 / 1947 | 不確かさを見ながらの検索 / WiCER |
| `SourceVaultSubmitReasoningRetrieve` ほか非同期ジョブ | 2093-2265 | submit / status / result / await / cancel |
| `SourceVaultRunIdentityTagMining` | 2314 | Orchestrator の WorkflowNet で (無ければ直接) |
| `SourceVaultMiningWireProductionHooks` | 2366 | 本番フックの登録 |
| `SourceVaultMetacognitiveAssessmentToMiningObject` | 2498 | MiningObject の唯一の作り手 |
| `SourceVaultMiningWebIngestExtract` | 2879 | Web 取り込みのあとの著者・タグ抽出 |

### 3.2 Knowledge Home (`SourceVault_knowledgehome.wl`)

| 関数 | 行 | 一言 |
|---|---|---|
| `SourceVaultKnowledgeHomeBuildState` / `EnsureLoaded` | 222 / 292 | 状態の組み立て / 遅延読み込み |
| `SourceVaultKnowledgeHomeTopicField` | 341 | topic の時系列 |
| `SourceVaultKnowledgeHomeParagraphs` / `Mail` | 365 / 406 | 段落・メール (前後、引用・被引用つき) |
| `SourceVaultKnowledgeHomeFollowLink` | 447 | リンクをたどる |
| `SourceVaultKnowledgeHomeView` | 466 | 閲覧の View (`"Window" -> True` で別窓、`"RecordInteraction" -> False` 既定) |
| `SourceVaultKnowledgeHomeMintTopic` / `AddParagraph` 系 | 608-700 | 所有者の topic と段落の追記 |
| `SourceVaultKnowledgeHomeMergeExtensions` | 731 | 機をまたぐオフラインのマージ |
| `SourceVaultKnowledgeHomeSearch` | 761 | BM25 の検索 |
| `SourceVaultKnowledgeHomeTopicPosition` | 823 | **位置づけ (topic の重み + 根拠 + UnknownMass)** |
| `SourceVaultKnowledgeHomeNeighborhoodSearch` | 890 | 位置の近いメールを探す |
| `SourceVaultKnowledgeHomeSuggestNextNodes` | 938 | **3 リングの次の候補** |
| `SourceVaultKnowledgeHomeDismissSuggestion` / `SuggestView` | 930 / 998 | 候補の却下 (セッション内) / 候補の View |

読み取り・検索の API はすべて `ReleaseContext` を明示の引数に取り、未登録・None は fail-closed (ヘッダー 3-32)。

### 3.3 cognition / adjudication / anomaly / identity

- cognition: `SourceVaultCognitionInitialize` (238)、`SourceVaultCognitionAppendEvent` (274)、`SourceVaultCognitionEvents` (319)、`SourceVaultCognitionErase` (351、既定 DryRun)、`SourceVaultCognitionPruneExpired` (409)、`SourceVaultOperationalSignalEstimate` (504-551)、`SourceVaultActionRiskClassify` (602)、`SourceVaultGuardEvaluate` (623)。
- adjudication: `SourceVaultOpenDecisionCase` (96)、`SourceVaultAddCandidate` (103)、`SourceVaultEvaluateClaims` (120)、`SourceVaultDecideCase` (156)、`SourceVaultRunMultiModelDecision`、`SourceVaultSubmitMultiModelDecision`。
- anomaly: `SourceVaultCollectCaneAnomalyStreams` (816)、`SourceVaultCaneAnomalyScheduleTick` (847 付近)。
- identity: `SourceVaultObserveIdentifier` (455)、`SourceVaultIngestAddressHeader` (501)、`SourceVaultPutEntity` (530)、`SourceVaultGetEntity` (566)、`SourceVaultLinkIdentifierToEntity` (577)、`SourceVaultRecomputeOwnershipLinks` (793)、`SourceVaultScheduleOwnershipRefresh` (883)、`SourceVaultOwnerEntity` (usage 397)。

### 3.4 受け持ちの外だが関係の深いもの

- `SourceVaultCrossLinkRecordInteraction[targetURI, interactionKind:"SearchClick", queryRef]` (`SourceVault_crosslink.wl:383-395`)、`SourceVaultCrossLinkAssertTopics` (397-412)。
- `SourceVaultRecordTopicItemInteraction` (`SourceVault_searchview.wl:179-187`)、`SourceVaultAppendGraphAnnotation` (192-203)、`SourceVaultBuildInteractionMetaGraph` (233-260)。
- `SourceVaultAddReferenceEvent` (`SourceVault_webingest.wl:1115-1128`)、`SourceVaultRecordImportance` (1339-1353)、`SourceVaultRollupReferenceEvents` (usage 121-127)。
- `SourceVaultClaudeCodeSessions[]` (`SourceVault_llmlog.wl:62-65`。全機の rollup からセッションの digest)。

---

## 4. いまあるグラフ・リンク・類似度・索引の仕組み

### 4.1 辺に当たるもの

| 仕組み | 端点 | 向き | 確定 / 候補 | 保存 |
|---|---|---|---|---|
| TagAssertion | オブジェクト → タグ | 片方向 (2 部グラフ) | `ReviewState` と決定イベント | イベントログ |
| AuthorshipAssertion | オブジェクト → 識別子 | 片方向 | 観測 | イベントログ |
| EntityLinkProposal | 識別子 → 実体 | 片方向 | pending / accepted / rejected | イベントログ |
| identity の所有リンク | 識別子 ⇄ 実体 | **双方向** (両側に持つ) | 確定 | `identity/*.jsonl` |
| KH の `QuoteOut` / `QuoteIn` | メール ⇄ メール (引用) | **双方向** | 決定的 | メモリ上の状態 |
| KH の `RelationGraph` | topic ⇄ topic | oopsseed 由来 | 決定的 | メモリ上の状態 |
| KH の `TopicTimeline` | topic → メールの列 | — | Gold / Explicit / Auto | メモリ上の状態 |
| `ErrorBookEntry.TargetRefs`・`MemoryBranch.TargetRefs`・`MiningObject.TargetRefs` | レコード → **ノードの集合** | 超辺に近い | — | イベントログ |

仕様が定める辺 (`identity_tag_spec` §9.1、946-961 行) のうち、`Object --cites / derivedFrom / mentions--> Object`、`Tag --cooccursWith--> Tag`、`Entity --coauthorWith--> Entity` は実装されていない。`llmwiki` §8.6 の Links 表 (`LinkID, FromID, ToID, LinkType (wikilink / cites / derivedFrom / contradicts / supports / mentions), Evidence, CreatedAt, Confidence, AccessLevel`、513-527 行) も未実装 (`"LinkType"` は NotebookExtensions.wl の別の用途の 2 件だけ、`"LinkID"` は 0 件)。§15.6.5 の `SourceVaultBuildMiningGraph` ほか 7 つの API (2022-2052 行) も 0 件。

### 4.2 類似度・順位づけ

- `SourceVaultMiningBoost` (`mining.wl:1066-1073`): `MaxBoost * Max[tagS, authS, ImportanceWeight * impS]`。`MaxBoost` 既定 0.2 で、gate を通ったあとの結果にだけ足す。`OwnerDismissed` なら重要度は 0。出どころの重みは Manual 1.0 / Imported 0.8 / Mining 0.5 / System 0.3 (1045-1049)。
- `SourceVaultKnowledgeHomeNeighborhoodSearch` (`knowledgehome.wl:890-925`): 共有する topic の重みの和。全メールを線形に走査する。
- `SourceVaultKnowledgeHomeSuggestNextNodes` (938-995): リング 1 = 似た topic + 新しいものへの加点 (`$svKHNewerBoost = 0.2`)、リング 2 = 引用・被引用、リング 3 = relation graph の 1 つ先。各候補に理由を付ける。
- `SourceVaultBuildInteractionMetaGraph` (`searchview.wl:233-260`): 操作ログから重みつきの辺 (行為者 Owner 1.0 / Tool 0.5 / LLM 0.3、行為 Cited 1.0 〜 Rejected -0.4、頻度で正規化)。
- crosslink の横断検索 (`crosslink.wl:1-40`、342-350): メール・OOPS・要約の 3 つの provider を RRF で融合し、そのあと `SourceVaultMiningRerank`。
- 埋め込みベクトルによる類似は、受け持ちの 6 ファイルには無い (未確認: 他のモジュール)。

### 4.3 索引・キャッシュ

- イベントログの EventClass 索引 (`core.wl:1128-1232`、機ごと、日フォルダ単位)。
- KH の状態はカーネルのメモリ上だけ (`$svKHState`)。初回の読み込みは全 corpus で数分 (`knowledgehome.wl:292-316`、進捗を `Print`)。
- 位置づけの結果は保存していない (`InputDigest` を返すだけ)。Cane 仕様 v0.2 §2 は、保存するなら Dropbox の外・「低機密とみなさない」・`MaxInputPrivacyLevel` を保持、と決めている。
- 参照イベントは `LocalState/hotlog/reference_events/YYYY-MM.jsonl` (機ローカル) と `<CoreRoot>/rollup/reference_events/<host>/<shard>.jsonl` (Dropbox、6 時間ごと、watermark で増分)。

### 4.4 操作ログの 3 系統 (関心の信号)

| 系統 | イベント | 置き場 | 本番の書き手 | 時間減衰 |
|---|---|---|---|---|
| mining | `ObjectInteractionRecorded` / `ObjectImportanceSet` | 汎用イベントログ (1 件 1 ファイル) | `SourceVaultCrossLinkRecordInteraction` だけ (Owner / SearchClick)。全 `*.wl` で該当の語は crosslink 5 件 + mining 17 件。`ObjectImportanceSet` の呼び出し元は無い | 無い |
| searchview | `TopicItemInteraction`、`GraphAnnotation` | 汎用イベントログ | searchview の View、KH の View (既定 off) | 無い (頻度で正規化) |
| webingest | 参照イベント (`eventType`) | 機ローカルの月別 JSONL + rollup | Web の検索 (`Searched`) と取り込み (`Ingested`)、service の `AddReferenceEvent` コマンド (`servicemanager.wl:2053-2058`) | **ある** (`2^(-日数 / 半減期)`、半減期 90 日、`webingest.wl:1317-1353`) |

このほかの信号の源: `SourceVaultClaudeCodeSessions[]` (Claude Code のセッションの digest、全機の rollup)。cognition の `SourceVaultOperationalSignalEstimate` はこれを入力にするが、出すのは「支援の必要度」で、関心の対象ではない (`cognition.wl:504-551`)。

本番のフック (`mining.wl:2366-2407`、`$SourceVaultMiningProductionHooksEnabled` 既定 True、`SourceVault.wl:16826-16832` から呼ぶ) が登録するのは、メールの安全の下調べ・メタ認知・メール取得後の著者抽出・Web 取り込み後の抽出の 4 つ。**操作を記録するフックは含まれない。**

---

## 5. PrivacyLevel・AccessLevel・暗号化

1. マイニングのレコードはすべて `AccessLevel` を持ち、既定は 0.85 (`mining.wl:559-566`、1261-1269 ほか)。タグが gate を緩める方向のとき、Manual 以外は人の確認を待つ (576)。重要度の加点は gate を通ったあとにだけ効き、上限つき (I-5)。
2. 素の ObjectInteractions は高機微で、MCP では既定で deny (`llmwiki` 761-764 行)。
3. Knowledge Home はすべての読み取りで gate を通る。`iKHMailSource` (`knowledgehome.wl:154-162`) が宛先から PL を決め、ML 名が裏のもの (ura / underground) なら PL 0.6 以上とタグ `PrivateML / NoCloudLLM / NoPublicExport`。ReleaseContext は `"oops-corpus"` (MaxPrivacyLevel 1.0) と `"oops-corpus-cloud"` (DenyTags つき) (177-182)。位置づけは gate で止まると `Released -> False` だけを返し、根拠を漏らさない。
4. 所有者の追記 (topic・段落) は既定 PL 0.6 で `<PrivateVault>/knowledgehome/` に置く (577-631)。
5. 認知系は SensitiveLocalVault: `<LocalState>/sensitive/cognition/`、subject × 月の shard ごとに AES256、鍵は NBAccess の資格情報 (`iCogBackendOK` は `SystemCredential` を要求、`cognition.wl:201`)、置き場が PrivateVault / CoreRoot の下なら拒む (`iCogSinkGuard` 189-199)。消去は鍵を捨てる方式 (351)。**汎用の `SourceVaultAppendEvent` を認知系に使わない** (ヘッダー 3-24)。
6. Cane 仕様 v0.2 §2 の保存境界 (I-1): 人についての ThinkingContext・位置の推定は SensitiveLocalVault に置く (Dropbox・CoreRoot・PrivateVault に置かない、LLM のプロンプトに出さない = I-12 / I-13)。機をまたぐ同期は Phase 1 から外す。
7. 異常分析は観測だけ (I-15 / I-16)。置き場は `<LocalState>/cane/anomaly/` (`anomaly.wl:165`)、所有者の状態に関わる stream は opt-in (`"IncludeOwnerState" -> False`、814-815)。
8. identity: Entity の `ContactAccessProfile` は既定で fail-closed (PL 0.0、`identity.wl:518-521`)。所有者だけ 1.0 / Verified (768-770)。Token は MAC 鍵の HMAC で、鍵は NBAccess の外に出さない (380)。
9. 汎用イベントログの保存時の暗号化: core の読み書きは `.sve` があれば atrest で復号する弱結合を持つ (`core.wl:607-633`)。**イベントのファイルが実際にどの分類で暗号化されるかは未確認** (`SourceVault_atrest.wl` を読んでいない)。
10. アクセスレベル別の索引は、受け持ちの範囲には無い (EventClass 索引は 1 つ)。文書 16 のアクセスレベル別のノートブック索引は別のモジュール (未確認)。

---

## 6. the KG に再利用できる部品

1. **builder → event → replay → projection → decision の型** (`mining.wl:567-709`、748-845)。辺の提案 (`EdgeProposal` のような新しいレコード) を同じ型で足せる。純関数なので一時の vault で試験できる (`test codes/SourceVault_mining_integration-test.wl`)。
2. **自動確定の関門** `SourceVaultEntityLinkAutoConfirmEligibleQ` (806-811) の条件の組 (既定 off、しきい値、reject の履歴、ErrorBook、監査の停止、メタ認知) を辺の自動確定にそのまま使える。
3. **reject を負の証拠として残す扱い** (`iSVMPriorRejectedQ` 800-802、`SourceVaultObjectTags` の抑制 661-682)。同じ辺を何度も提案しない仕組みになる。
4. **TagAssertion** をノードとノード集合へのタグ付けに使う (`TargetURI` に集合の ID を入れればよい)。`TagClass`・`SourceKind`・`EvidenceRefs` がそろっている。
5. **`TargetRefs` (リスト) を持つ MiningObject / MemoryBranch** (2498-2512、1326)。ノード集合に要約 (`Result`)・点数 (`ScoreVector`)・確認の状態を付ける器として、超辺のレコードの原型になる。
6. **`SourceVaultKnowledgeHomeTopicPosition`** (`knowledgehome.wl:823-882`) の出力の形 (疎な重みベクトル + 根拠の一覧 + `UnknownMass` + 入力の最大 PL + 語彙とパイプラインの版 + 入力の digest)。「現在地」の戻り値の型としてそのまま使える。生テキストを受けるので、開いているノートブックのセルの文章も渡せる。
7. **3 リングの提案** `SourceVaultKnowledgeHomeSuggestNextNodes` (938-995) と理由の表示、空のときの説明 (`iKHSuggestEmptyExplain` 1008)。補助 View の「関連するもの」の並べ方の原型。
8. **双方向リンクの答え合わせ** `SourceVaultRecomputeOwnershipLinks` (`identity.wl:793-876`)。順方向を正として逆方向を作り直す、宙に浮いた参照を除く、という手続きは、引用・被引用の辺の整合の点検に写せる。
9. **参照イベントの方式** (`webingest.wl:1115-1128`、1296-1353、usage 121-141): 機ローカルの月別 JSONL に追記 → 低頻度で Dropbox へ rollup → 全機ぶんを読んで EventId で重複を除く → 半減期つきの重要度。高頻度の操作ログ (ノートブックを開いた、など) と recency の計算は、汎用イベントログではなくこの方式に乗せるのがよい。
10. **`SourceVaultMiningRerank` / `SourceVaultMiningBoost`** (1066-1091): 上限つきの加点。the KG の近さを検索の順位に足すときの安全な入れ方。
11. **複数 LLM の裁定** (`adjudication.wl:96-200`): 決定的な検査 > 検証役 > 根拠 > 未解決、の優先順と、危険度が高いものは所有者の確認が無ければ下書き止まり、という扱い。辺の候補を LLM に出させるときの審査に転用できる。
12. **異常分析の規律** (`anomaly.wl` ヘッダー 3-39): 候補 → 検証 → 有効化の 3 段階、統計には分母・被覆・信頼区間を必ず付け、立ち上がりは `Missing` を返す。関心の推定の品質の扱いに使える。
13. **`SourceVaultRunMiningPipeline`** (1448-1486): 下調べで隔離されたものは抽出に渡さない。外から来た文章 (Web・メール) から辺を抽出するときの入口。
14. **非同期ジョブの API** (2093-2265) と Orchestrator の WorkflowNet (`SourceVaultRunIdentityTagMining` 2314): 辺の一括の提案をカーネルを止めずに回す土台。
15. **EventClass 索引つきの `SourceVaultTransactionLog`** (`core.wl:1128-1261`): 提案・決定のような低頻度のイベントの読みに使える。

---

## 7. the KG から見て欠けているもの

1. **ノード同士の辺のレコードが無い。** Object → Object の cites / derivedFrom / mentions、Links 表、`object_relations/` のどれも未実装 (§4.1)。
2. **超辺 (ノード集合) の正式なレコードが無い。** `TargetRefs` を持つレコードはあるが、集合そのものの ID・構成員の版・集合へのタグと要約を定めた型は無い。
3. **辺の提案が (識別子, 実体) 専用。** `SourceVaultMakeEntityLinkProposal` の引数は 2 つの文字列で、関係の種類は `CandidateKind` (既定 SamePerson) だけ。n 項・向き・逆向きの名前を持てない。
4. **提案の確認の画面が無い。** 仕様 §8 (873-942 行) の `SourceVaultEntityResolutionQueueView`・`SourceVaultTagReviewQueueView` は 0 件。あるのは `SourceVaultEntityView` (`SourceVault_maildb.wl:5301`) だけ。`SourceVaultProposeEntityLink` / `SourceVaultDecideEntityLink` を呼ぶ本番のコードも無い (mining.wl の外では 0 件)。
5. **accept が identity に届かない。** mining.wl は `SourceVaultLinkIdentifierToEntity` を呼ばない (0 件)。確定はイベントログの中で終わり、アドレス帳の `EntityRef` は変わらない。identity 側は要約 (`SuggestedIdentifierRefs` など) を読むだけ。
6. **ノード ID の共通の体系が無い。** `sv://mail/` が 2 つの意味を持つ、Web が `sv://web/<hash>` と `sv://snapshot/sha256/<hex>` の 2 通り、スライドの KG・ノートブックのセル・計算ノートを指す決まりがマイニング層に無い (§2.8)。
7. **関心の信号がほとんど記録されていない。** ノートブックを開いた・編集した、スライドを作った、メールを読んだ、論文を開いた、の記録が無い。ObjectSignals は時刻を見ない。操作ログが 3 系統に分かれ、互いに読み合わない。
8. **現在地の推定が無い。** `ThinkingContext|EstimatedPosition|ProgressScore|LoopScore|RetrievalFamiliarity|ExposureHistory` は 0 件。位置づけは OOPS の topic 空間に限られ、スライドの KG・ノートブック・論文の語彙に広がっていない (仕様 v0.1 §5.3 は P2 での拡張を予定)。
9. **開いているノートブックの集合 + 時刻を 1 つのノードとして扱う仕組みが無い** (受け持ちの範囲では。仕様 v0.1 §5.4 は `$onWork` を入力に挙げるだけ)。
10. **イベントログの rollup が無い。** 仕様 `llmwiki` §9.1 (967-974 行) は「1 run / 1 session = 1 JSON Lines file」と高頻度イベントの rollup を求めるが、core は 1 件 1 ファイルのまま (core.wl の `rollup|compact` は JSON の `"Compact" -> True` の 2 件だけ)。
11. **アクセスレベル別・PL 別の射影や索引が無い。** 射影はすべて呼び出しのたびにイベントから作り直す。
12. **KH の却下が残らない。** `SourceVaultKnowledgeHomeDismissSuggestion` (930) はセッション内だけ。
13. **グラフの可視化の API が無い** (§15.6.5 の 7 つ)。
14. **Entity の併合の提案が無い** (`EntityMergeProposal` 0 件)。提案の採点のやり直し (`EntityLinkProposalRescored`) も 0 件。

---

## 8. 罠

1. **EventClass を渡さない `SourceVaultTransactionLog` は全件読み。** 45,106 件で 1 回 20 秒 (温まった状態、`core.wl:1129`)、冷えた状態では 42,617 件で約 225 秒 (1237)。`SourceVaultMinedSearch` (`mining.wl:1106-1133`) と `SourceVaultRecomputeOwnershipLinks` (`identity.wl:844-845`) は EventClass 無しで `Limit 5000` を読む。`Limit` は「新しい 5000 件」なので、古い提案や決定が replay から落ちる。
2. **Web 取り込みのフックで全イベントを 2 回走査し、MCP が 12 分止まった事故** (2026-07-28、`mining.wl:2890-2893` のコメント)。フックの中でイベントログを走査しない。抽出が 0 件なら走査を避ける。既存キーの確認は EventClass を必ず渡す (918-921)。
3. **1 件 1 ファイル + `.sha256` の 2 ファイル。** 高頻度の操作 (ノートブックを開く、クリック) をこのまま積むと Dropbox の小ファイルが急に増える。書き込みごとに `vault-write-event` のロック (5 秒で時間切れ) を取る。
4. **`sv://mail/<RecordId>` (maildb) と `sv://mail/<Counter>` (OOPS) が同じ接頭辞。** そのまま 1 つのグラフに入れると別のメールが同じノードになる。
5. **識別子の ID が 2 通り。** identity は `idf-email-<hex16>` (ハッシュ)、mining は `idf:email:<アドレスそのもの>` と `idf:personname:<名前>`。mining の ID は個人情報を含み、identity のレコードと突き合わせるには変換が要る。
6. **KH の View の操作の記録はキーが合っていない。** `iKHMaybeRecord` (`knowledgehome.wl:480-482`) は `"TargetRef"` と文字列の `"Actor"` を渡すが、`iSVSVEnsureEvent` (`searchview.wl:163-176`) は `"ToNodeRef"` と Association の `"Actor"` (`Kind`, `Ref`) を読む。`TargetRef` は出力に残らないので、opt-in しても対象が記録されない (コードの読みで確認。実行では未確認。文字列への `Lookup` はメッセージを出し、`Quiet@Check` が Null を返す見込み)。
7. **KH の初回の読み込みは数分で、進捗を `Print` する** (292-316)。View の Dynamic の中や tick から呼ぶと固まる。ボタンは状態の全体 `st` をクロージャに持ち `CreateDocument` で開く (484-495) ので、ノートブックに大きな式が入る。
8. **`SourceVaultKnowledgeHomeNeighborhoodSearch` は全メールの線形走査** (890-925)。ノードが増えるとそのままでは使えない。
9. **読み込みの順** (`SourceVault.wl:16756-16819`): mining は oopsseed・knowledgegraph・crosslink・searchview・knowledgehome・cognition より前。あとから読まれるシンボルは `SourceVault`` で完全修飾し、`Length[DownValues[...]] > 0` で有無を見る弱結合にする。文脈を取り違えると空の双子ができる。
10. **認知系・位置の推定を汎用イベントログや Dropbox に書かない。** 専用の `SourceVaultCognitionAppendEvent` を使う。置き場が PrivateVault / CoreRoot の下だと拒まれる。資格情報の backend が `SystemCredential` でないと初期化できない。
11. **ObjectInteractions は MCP で既定 deny、重要度は gate を緩めない。** the KG の関心の信号を LLM のプロンプトにそのまま入れない (I-12 / I-13)。
12. **identity の保存は全件の書き直し** (`identity.wl:706-711`)。2 つのカーネルが同時に Save すると後勝ち。読み込みは 1 行ずつだと数千件で 3〜6 秒かかるので 1 回で読む形に直してある (698-704)。
13. **`SourceVaultScheduleOwnershipRefresh`** (883-890) はカーネル内の ScheduledTask で全イベント読みを含む処理を回す。FE のカーネルで使うと定期的に固まる恐れがある (本番で使われているかは未確認)。
14. **replay は決定を `DecidedAtUTC` の文字列の順に畳む** (780-788)。機ごとの時計のずれで順が入れ替わりうる。
15. **試験は所有者の実データに書かない。** カーネルを読み込む前に `$SourceVaultCoreRoot`・`$SourceVaultRoots`・`$SourceVaultProvSpoolRoot` を一時フォルダへ向ける (`test codes/SourceVault_knowledgehome_position_test.wls` の冒頭)。
16. **.wl の日本語は `\:XXXX` のことがある** (`SourceVault_maildb.wl:3867` の usage)。日本語の Grep で 0 件でも無いとは限らない。
17. **`GithubRepositories/` の古い写しを Grep が拾う。** MyPackages 全体に glob を掛けず、直下のファイルを名指しする。

---

## 9. 未確認の点と次に確かめるとよいこと

1. **実データの規模。** イベントの件数 (4.5 万件はコードのコメントの値)、`ObjectInteractionRecorded`・`TopicItemInteraction`・`EntityLinkProposed`・`TagAsserted` がそれぞれ何件あるか。EventClass 索引 (`LocalState/events-index/`) の件数を見れば本文を読まずに分かる。
2. **イベントのファイルが保存時に暗号化されているか** (`SourceVault_atrest.wl` の分類の表)。辺の提案を汎用イベントログに積んでよいかに関わる。
3. **KH の View の記録** (§8 の 6) を実行で確かめる。直すなら `ToNodeRef` と `Actor -> <|"Kind" -> "Owner", "Ref" -> ...|>`。
4. **`SourceVault_anomaly.wl` の本体** (150〜800 行: profile の署名、baseline の 3 段階、検定) は読んでいない。usage と stream の収集・tick だけ読んだ。
5. **`SourceVault_adjudication.wl` の 200 行以降** (Orchestrator での実行、LLM の提案役・検証役) は読んでいない。
6. **`SourceVault_info/docs/api_mining.md`** は章立てだけ。本文がコードと合っているかは見ていない。
7. **Cane 仕様 v0.3〜v0.7** は読んでいない (v0.7 は差分仕様)。位置づけの決まりは v0.7 §4.1 と §5.3-5.4 が最新 (試験の冒頭の記述による)。
8. **`llmwiki` 仕様の §8.5 Claims** (主語・述語・目的語 + `ValidFrom` / `ValidUntil` + `Status`) は表だけ確かめた。Claims を the KG の辺の根拠に使うかは仕様の側で決める。
9. **`SourceVaultClaudeCodeSessions` の digest にどの項目があるか** (開いていたファイル、プロジェクト名など)。関心の信号として最も量がありそうだが、`SourceVault_llmlog.wl` は usage の頭しか読んでいない。
10. **ノートブックを開いた・保存した、の記録がほかのモジュールにあるか** (`SourceVault_nbindex.wl`、`SourceVault_routine.wl`、`$onWork` の走査)。受け持ちの外。
11. **スライドの KG (`SourceVault_knowledgegraph.wl`、SlideWorkflow) のノード ID** と、ここでの URI の対応。受け持ちの外。
12. **service の側で mining のフックが動いているか。** `$SourceVaultMiningProductionHooksEnabled` は既定 True だが、MCP の service カーネルで結線が呼ばれるかは `SourceVault.wl:16826-16832` を読んだだけ。
13. **`SourceVaultScheduleOwnershipRefresh` が本番で登録されているか** (呼び出し元を数えていない)。
14. **埋め込みベクトルの索引の有無** (`SourceVault_searchindex.wl`・`SourceVault_kb.wl`)。受け持ちの外。
