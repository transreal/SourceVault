(* ::Package:: *)

(* ============================================================
   SourceVault_searchindex.wl -- SourceVault 検索拡張 (data plane)

   This file is encoded in UTF-8.
   Load via: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_searchindex.wl"]]

   仕様書: sourcevault_websearch_extension_spec_v0_10.md

   load order (§2.4): SourceVault.wl -> SourceVault_core.wl
                      -> SourceVault_searchindex.wl -> SourceVault_servicemanager.wl
   依存: SourceVault_core.wl (digest / event log / snapshot store)。

   本ファイルが担当する範囲 (段階実装。今回の増分):
     - 検索系 local profile registry (§5.3, §7.3)
       release context / search index profile / PDF index profile /
       search backend / OCR backend の登録・検証・解決 (fail-closed §5.4)
     - release context policy 評価 (§6.1-6.3)
     - 個別 object revocation / tombstone (§6.3.1)
   後続増分: chunking / embedding / projection index / retrieval / RAG /
            PDFIndex legacy adapter / snapshot 各種 / evaluation。

   非衝突方針: private helper は SourceVault`SearchIndexPrivate` 文脈に置く。
   ============================================================ *)

BeginPackage["SourceVault`"]

(* ---- profile registry (§5.3, §7.3) ---- *)
SourceVaultRegisterReleaseContext::usage =
  "SourceVaultRegisterReleaseContext[name, spec] は release context を登録する。\n" <>
  "spec 必須: \"MaxPrivacyLevel\" (_Real)。任意: RequiredTags / DenyTags / ReleaseContextTag /\n" <>
  "Sink / DisplayName / RequireCitation / AllowAnswerGeneration / AllowRawPageImage /\n" <>
  "AllowDownloadOriginal / DefaultLatencyProfile。boolean の既定は安全側 (False)。";
SourceVaultReleaseContextSpec::usage =
  "SourceVaultReleaseContextSpec[name] は登録済み release context spec を返す。未登録なら Failure。";
SourceVaultListReleaseContexts::usage =
  "SourceVaultListReleaseContexts[] は登録済み release context 名のリストを返す。";

SourceVaultRegisterSearchIndexProfile::usage =
  "SourceVaultRegisterSearchIndexProfile[name, spec] は search index profile を登録する。";
SourceVaultRegisterPDFIndexProfile::usage =
  "SourceVaultRegisterPDFIndexProfile[name, spec] は PDFIndex profile を登録する。";
SourceVaultRegisterSearchBackend::usage =
  "SourceVaultRegisterSearchBackend[name, spec] は embedding / keyword backend を登録する。";
SourceVaultRegisterOCRBackend::usage =
  "SourceVaultRegisterOCRBackend[name, spec] は OCR backend を登録する。";

$SourceVaultPersistSearchProfiles::usage =
  "$SourceVaultPersistSearchProfiles が True (既定) のとき、DB プロファイル (ReleaseContext / PDFIndexProfile /\n" <>
  "SearchIndexProfile / PDFIndex migration rule) の登録を PrivateVault/config へ自動永続化し、パッケージ\n" <>
  "ロード時に復元する。SearchBackend / OCRBackend / web service endpoint (= service endpoint) は永続化\n" <>
  "せず明示登録のままとする。";
SourceVaultSaveSearchProfiles::usage =
  "SourceVaultSaveSearchProfiles[] は DB プロファイル (release context / PDFIndex profile / search index\n" <>
  "profile / migration rule) を PrivateVault/config/searchindex-profiles.wxf に保存する。";
SourceVaultLoadSearchProfiles::usage =
  "SourceVaultLoadSearchProfiles[] は永続化された DB プロファイルを読み込み registry へ復元する\n" <>
  "(session で登録済みの同名は上書きしない)。戻り値は読み込んだ件数の Association。";

SourceVaultResolveSearchIndexProfile::usage =
  "SourceVaultResolveSearchIndexProfile[name] は search index profile を解決する。未登録なら fail-closed (Failure)。";
SourceVaultResolvePDFIndexProfile::usage =
  "SourceVaultResolvePDFIndexProfile[name] は PDFIndex profile を解決する。未登録なら fail-closed。";
SourceVaultResolveSearchBackend::usage =
  "SourceVaultResolveSearchBackend[name] は search backend を解決する。未登録なら fail-closed。";
SourceVaultResolveOCRBackend::usage =
  "SourceVaultResolveOCRBackend[name] は OCR backend を解決する。未登録なら fail-closed。";

SourceVaultListProfiles::usage =
  "SourceVaultListProfiles[kind] は指定 kind (\"ReleaseContext\"/\"SearchIndexProfile\"/\"PDFIndexProfile\"/\"SearchBackend\"/\"OCRBackend\") の登録名を返す。kind 省略で全 kind の summary。";
SourceVaultClearRegistry::usage =
  "SourceVaultClearRegistry[kind] は registry を消去する (test / 再 init 用)。kind 省略で全消去。";

(* ---- release policy 評価 (§6.1-6.3) ---- *)
SourceVaultEvaluateReleasePolicy::usage =
  "SourceVaultEvaluateReleasePolicy[source, context] は source (object/chunk) が release context で公開可能か評価する。\n" <>
  "判定: PrivacyLevel <= MaxPrivacyLevel かつ RequiredTags ⊆ Tags かつ Tags ∩ DenyTags = {} かつ\n" <>
  "State ∈ {Approved,Published,Released} かつ NotExpired。\n" <>
  "戻り値 <|\"Decision\" -> \"Permit\"|\"Deny\"|\"NeedsReview\", \"Why\" -> {...}, \"PolicyDigest\", \"Context\"|>。";

(* ---- 個別 object revocation / tombstone (§6.3.1) ---- *)
SourceVaultRevokeObject::usage =
  "SourceVaultRevokeObject[objectId, opts] は ObjectRevoked event を append-only event log に記録する。\n" <>
  "オプション: \"Reason\" -> _String, \"ObjectSnapshotRef\" -> _String (省略時は全 snapshot 対象),\n" <>
  "\"EffectiveAtUTC\" -> _String, \"State\" -> \"Revoked\"|\"Archived\"|\"Deleted\" (既定 \"Revoked\")。";
SourceVaultObjectRevocationStatus::usage =
  "SourceVaultObjectRevocationStatus[objectId, opts] は object の revocation 状態を返す。\n" <>
  "戻り値 <|\"Revoked\" -> True|False, \"State\", \"Reason\", \"EffectiveAtUTC\", \"Epoch\"|>。";
SourceVaultBuildRevocationSet::usage =
  "SourceVaultBuildRevocationSet[opts] は revocation 系 event を replay して HotRevocationSet と Epoch を作る。\n" <>
  "戻り値 <|\"HotRevocationSet\" -> <|objectId -> info...|>, \"Epoch\" -> _Integer, \"BuiltAtUTC\"|>。\n" <>
  "Epoch は replay 済み revocation 系 event log の high-water mark (単調増加, §6.3.1-4)。";
SourceVaultRevocationEpoch::usage =
  "SourceVaultRevocationEpoch[] は現在の revocation epoch (high-water mark) を返す。";
SourceVaultCompactRevocationTombstone::usage =
  "SourceVaultCompactRevocationTombstone[objectId, opts] は object の tombstone を圧縮する (§6.3.1-9)。\n" <>
  "RevocationTombstoneCompacted event を記録する。呼び出し側は全 active projection からの除外を保証すること。";

(* ---- versioned snapshot (§8.3-8.5, §8.14。Phase 4) ---- *)
SourceVaultRegisterRetrievalWorkflowKind::usage =
  "SourceVaultRegisterRetrievalWorkflowKind[kind, spec] は retrieval workflow kind を登録する。\n" <>
  "kind 例: DirectIndexAnswer / KeywordFTS / VectorRAG / HybridRAG / AgenticKeywordSearch / Cascade。";
SourceVaultListRetrievalWorkflowKinds::usage =
  "SourceVaultListRetrievalWorkflowKinds[] は登録済み workflow kind を返す。";
SourceVaultSaveRetrievalWorkflowSnapshot::usage =
  "SourceVaultSaveRetrievalWorkflowSnapshot[name, spec, opts] は WorkflowSnapshot を immutable 保存する (§8.3)。\n" <>
  "spec に WorkflowKind が必須。credential / 実 path / IP を含めてはならない (profile ref のみ)。\n" <>
  "戻り値 <|\"Status\", \"Ref\", \"Digest\", ...|>。opts \"Alias\"。";
SourceVaultLoadRetrievalWorkflowSnapshot::usage =
  "SourceVaultLoadRetrievalWorkflowSnapshot[ref] は WorkflowSnapshot を読む。";
SourceVaultFreezeCorpusSnapshot::usage =
  "SourceVaultFreezeCorpusSnapshot[corpusId, opts] は検索対象集合を immutable CorpusSnapshot に固定する (§8.4)。\n" <>
  "opts \"Items\" -> {<|SourceVaultObjectId, ContentHash, ...|>...} (必須), \"ReleaseContextRef\", \"Version\", \"Alias\"。";
SourceVaultCorpusSnapshotInfo::usage =
  "SourceVaultCorpusSnapshotInfo[ref] は CorpusSnapshot の概要 (item 数 / digest / release context) を返す。";
SourceVaultDiffCorpusSnapshots::usage =
  "SourceVaultDiffCorpusSnapshots[a, b] は二つの CorpusSnapshot の item 差分 (Added/Removed/Changed) を返す。";
SourceVaultBuildIndexSnapshot::usage =
  "SourceVaultBuildIndexSnapshot[indexId, corpusRef, workflowRef, opts] は IndexSnapshot を作る (§8.5)。\n" <>
  "corpusRef / workflowRef は実在する snapshot ref でなければ fail-closed。opts \"Artifacts\", \"IndexKinds\", \"Version\", \"Alias\"。";
SourceVaultIndexSnapshotInfo::usage =
  "SourceVaultIndexSnapshotInfo[ref] は IndexSnapshot の概要を返す。";
SourceVaultValidateIndexSnapshot::usage =
  "SourceVaultValidateIndexSnapshot[ref] は IndexSnapshot の digest と corpus/workflow ref の解決可能性を検証する。";

(* ---- retrieval / PDFIndex legacy adapter (§7.4, §7.4.1。Phase 3) ---- *)
$SourceVaultPDFLegacySearchFunction::usage =
  "$SourceVaultPDFLegacySearchFunction は legacy 検索関数の override。Automatic で PDFIndex`pdfSearch を使う。\n" <>
  "fn[query, n, collection] が pdfSearch 互換の Dataset / 連想リストを返すこと。test 差し替え用。";
SourceVaultSearch::usage =
  "SourceVaultSearch[query, opts] は release context gate 付きで検索し SearchResult のリストを返す (§7.4)。\n" <>
  "必須 opts \"ReleaseContext\" (または \"Group\")。任意 \"PDFIndexProfile\" / \"Collection\" / \"Limit\" (既定 20)。\n" <>
  "\"Group\" -> name を与えると登録済み search group (SourceVaultRegisterSearchGroup) から\n" <>
  "ReleaseContext / PDFIndexProfile を自動解決する (例: SourceVaultSearch[\"必修科目\", \"Group\" -> \"student-handbook\"])。\n" <>
  "PDFIndex 未ロードのカーネルでは PDFIndex.wl を自動ロードする ($SourceVaultPDFIndexAutoLoad)。\n" <>
  "各結果に request-time release gate を再評価し Permit のみ返す。raw local path は返さない。";
SourceVaultPDFIndexLegacySearch::usage =
  "SourceVaultPDFIndexLegacySearch[query, opts] は legacy PDFIndex を呼び、正規化前の生結果リストを返す。\n" <>
  "pdfAskLLM は呼ばず Notebook も書かない。";
SourceVaultPDFIndexLegacyResultToSearchResult::usage =
  "SourceVaultPDFIndexLegacyResultToSearchResult[row, opts] は legacy 1 行を SearchResult schema に正規化する (raw path 非含)。";
SourceVaultRegisterPDFIndexMigrationRule::usage =
  "SourceVaultRegisterPDFIndexMigrationRule[profile, rule] は legacy privacy flag から release context への移行 rule を登録する (§7.4.1)。\n" <>
  "rule 例: <|\"AssignReleaseContexts\"->{...}, \"AssignTags\"->{...}, \"AssignPrivacyLevel\"->0.3, \"AssignState\"->\"Published\", \"RequireHumanReviewed\"->True|>。\n" <>
  "rule 未登録なら projection は空になる (fail-closed の期待挙動)。";
SourceVaultPreviewPDFIndexMigration::usage =
  "SourceVaultPreviewPDFIndexMigration[profile, opts] は sample 行に rule を適用し、付与 release メタと gate 判定を返す (副作用なし)。\n" <>
  "opts \"SampleResults\" -> {row...}, \"ReleaseContext\"。";
SourceVaultPDFIndexMigrationReport::usage =
  "SourceVaultPDFIndexMigrationReport[profile] は登録済み migration rule と human-review 要否を返す。";

(* ---- search group (検索インデックスのオンデマンド自動ロード) ---- *)
SourceVaultRegisterSearchGroup::usage =
  "SourceVaultRegisterSearchGroup[name, spec] は PDFIndex collection を 1 呼び出しで検索可能グループにする\n" <>
  "(ReleaseContext + PDFIndexProfile + migration rule を一括登録し PrivateVault/config へ自動永続化。\n" <>
  "以後どのカーネルでもロード時に自動復元され SourceVaultSearch[query, \"Group\" -> name] で検索できる)。\n" <>
  "spec キー (全て任意): \"Collection\" (既定 \"default\"), \"MaxPrivacyLevel\" (既定 0.5),\n" <>
  "\"AssignPrivacyLevel\" (既定 0.3), \"Keywords\" -> {検索・発見用キーワード...}, \"Description\",\n" <>
  "\"ReleaseContext\" -> 既存 release context 名 (省略時は name で新規作成)。\n" <>
  "例: SourceVaultRegisterSearchGroup[\"student-handbook\", <|\"Collection\" -> \"default\",\n" <>
  "  \"Keywords\" -> {\"便覧\", \"handbook\"}, \"Description\" -> \"福山大学 学生便覧\"|>]";
SourceVaultListSearchGroups::usage =
  "SourceVaultListSearchGroups[] は登録済み search group 名のリストを返す。";
SourceVaultSearchGroupSpec::usage =
  "SourceVaultSearchGroupSpec[name] は登録済み search group spec を返す。未登録なら Failure。";
$SourceVaultPDFIndexAutoLoad::usage =
  "$SourceVaultPDFIndexAutoLoad が True (既定) のとき、SourceVaultSearch / SourceVaultPDFIndexLegacySearch が\n" <>
  "PDFIndex 未ロードのカーネルで PDFIndex.wl を一度だけ自動ロードする (オンデマンド検索用)。";
$SourceVaultPDFIndexLoader::usage =
  "$SourceVaultPDFIndexLoader は PDFIndex 自動ロードの loader override (test 差し替え用)。\n" <>
  "Automatic で Block[{$CharacterEncoding=\"UTF-8\"}, Get[PDFIndex.wl]] を実行する。";

(* ---- native projection index (PDFIndex 非依存。§6.3, §7.6。Phase 5) ---- *)
SourceVaultBuildProjectionIndex::usage =
  "SourceVaultBuildProjectionIndex[context, opts] は chunk 群に build-time release gate を適用し、\n" <>
  "Permit のみの endpoint-specific projection index を作る (§6.3)。\n" <>
  "必須 opts \"Chunks\" -> {chunk(§7.2)...}。任意 \"IndexId\" (既定 context+timestamp)。\n" <>
  "戻り値 <|\"Status\", \"IndexId\", \"Ref\", \"ChunkCount\", \"ExcludedCount\"|>。";
SourceVaultLoadSearchIndex::usage =
  "SourceVaultLoadSearchIndex[indexIdOrRef, opts] は projection index を memory に読み込む。";
SourceVaultUnloadSearchIndex::usage =
  "SourceVaultUnloadSearchIndex[indexId] は読み込んだ index を解放する。";
SourceVaultSearchIndexStatus::usage =
  "SourceVaultSearchIndexStatus[indexId] は index の読込状態 / chunk 数 / context を返す。";
SourceVaultReloadSearchIndex::usage =
  "SourceVaultReloadSearchIndex[indexId, opts] は index を読み直す。";
SourceVaultListSearchIndexes::usage =
  "SourceVaultListSearchIndexes[] は memory に読み込み済みの index id を返す。";

(* ---- §6.1/6.2 Mining primer (summary 由来の低コスト探索) ---- *)
SourceVaultBuildPrimerIndex::usage =
  "SourceVaultBuildPrimerIndex[context, opts] は mining サマリー由来の primer item に build-time release gate を\n" <>
  "適用し Permit のみの SourceVaultPrimerIndex を immutable 保存する (§6.1)。\n" <>
  "必須 opts \"Items\" -> {<|\"ObjectURI\",\"SourceVaultObjectId\",\"Title\",\"Summary\",\"Tags\",\"Authors\",\n" <>
  "\"Signals\"(<|\"EffectiveImportance\"->_|>),\"Freshness\"(\"Fresh\"|\"StalePrimer\"),\"PrivacyLevel\",\"State\"|>...}。\n" <>
  "任意 \"PrimerId\" (既定 context+\"-primer\")。戻り値 <|\"Status\",\"PrimerId\",\"Ref\",\"ItemCount\",\"ExcludedCount\"|>。";
SourceVaultLoadPrimerIndex::usage =
  "SourceVaultLoadPrimerIndex[primerIdOrRef] は primer index を memory に読み込む。";
SourceVaultPrimerSearch::usage =
  "SourceVaultPrimerSearch[query, opts] は primer を BM25(summary/title/tags/authors) + bounded MiningBoost +\n" <>
  "EffectiveImportance*ImportanceWeight - StalePrimerPenalty で採点し、request-time gate/revocation 後 Permit のみ返す (§6.2)。\n" <>
  "結果は EvidenceKind=\"SummaryPrimer\" (回答根拠にしない)。必須 \"ReleaseContext\"。\n" <>
  "opts \"PrimerIndex\"(既定 <rc>-primer), \"Limit\"(20), \"MaxBoost\"(0.2), \"ImportanceWeight\"(0.1),\n" <>
  "\"StalePrimerPenalty\"(0.15), \"UseSummaries\"(True), \"UseMining\"(True)。";

(* ---- TPO 制約 / 目的別 index / 低遅延 interaction (§16。Phase 7) ---- *)
SourceVaultRegisterTPOProfile::usage =
  "SourceVaultRegisterTPOProfile[tpoId, spec] は TPOProfile (場所/イベント/役割/許可話題/回答長/遅延) を登録する (§16.2)。\n" <>
  "spec 必須: \"AllowedScope\" (TopicTags を含む)。任意: \"TopicKeywords\", \"OutOfScopeKeywords\",\n" <>
  "\"ChannelProfile\"(MaxAnswerCharacters 等), \"OutOfScopePolicy\", \"ReleaseContextRefs\"。";
SourceVaultTPOProfile::usage = "SourceVaultTPOProfile[tpoId] は登録済み TPOProfile を返す (未登録 fail-closed)。";
SourceVaultListTPOProfiles::usage = "SourceVaultListTPOProfiles[] は登録済み TPO id を返す。";
SourceVaultValidateTPOProfile::usage = "SourceVaultValidateTPOProfile[spec] は TPOProfile spec の必須項目を検査する。";
SourceVaultClassifyQuestionTPO::usage =
  "SourceVaultClassifyQuestionTPO[question, tpoId] は質問が TPO に即すか分類し QueryScopeDecision を返す (§16.5)。\n" <>
  "Decision: InScope | OutOfScope | NeedsClarification | Blocked。rule + keyword (LLM 非依存)。";
SourceVaultEvaluateTPOGate::usage = "SourceVaultEvaluateTPOGate[question, tpoId] は SourceVaultClassifyQuestionTPO の別名。";
SourceVaultBuildPurposeIndex::usage =
  "SourceVaultBuildPurposeIndex[indexId, tpoId, opts] は TPO 制約 (許可 topic tags + release context) で\n" <>
  "chunk を絞り projection index を作る (§16.4)。必須 opts \"Chunks\"。";
SourceVaultAnswerForInteraction::usage =
  "SourceVaultAnswerForInteraction[question, tpoId, opts] は低遅延 cascade で対話応答を作る (§16.10)。\n" <>
  "TPOGate → PurposeIndex 検索 → 短答 / fallback。回答長は TPO の ChannelProfile に従う。\n" <>
  "opts \"Index\"(必須), \"ReleaseContext\", \"DeadlineMs\"。戻り値 <|\"Decision\"->Speak|Clarify|Refuse|NoAnswer|RouteToHuman, \"AnswerText\", \"EvidenceRefs\", \"WorkflowUsed\", \"ElapsedMs\", \"DeadlineMet\", \"TPOGateDecision\"|>。";

(* ---- マルチモーダル event 正規化 / media index (§17.4, §17.10, §17.14。Phase 7b) ---- *)
SourceVaultMediaPrivacyDefault::usage =
  "SourceVaultMediaPrivacyDefault[kind] は media kind ごとの既定 PrivacyLevel を返す (§17.13。raw は >=1.0)。";
SourceVaultAppendMultimodalEvent::usage =
  "SourceVaultAppendMultimodalEvent[event] は MultimodalEvent を正規化し append-only event log に記録する (§17.4)。\n" <>
  "必須: \"SessionID\", \"Kind\"。PrivacyLevel 未指定なら kind 既定 (raw media は 1.0)。";
SourceVaultSessionEvents::usage =
  "SourceVaultSessionEvents[sessionId, opts] は session の MultimodalEvent を時刻順に返す。opts \"Kind\"。";
SourceVaultBuildRealtimeContext::usage =
  "SourceVaultBuildRealtimeContext[sessionId, opts] は直近 transcript + visual を ObservationEnvelope にまとめる (§17.10)。\n" <>
  "opts \"TranscriptWindowSeconds\"(既定20), \"VisualWindowSeconds\"(既定5), \"MaxFrames\"(既定3)。";
SourceVaultBuildMediaIndex::usage =
  "SourceVaultBuildMediaIndex[sessionId, opts] は media 由来 (transcript/caption/OCR/summary) を release gate して projection index 化する (§17.14)。\n" <>
  "raw audio/frame は入れない。必須 opts \"ReleaseContext\"。任意 \"IndexId\", \"Modalities\"。";

(* ---- Dense / hybrid retrieval (embedding arm) ---- *)
SourceVaultRegisterEmbeddingProvider::usage =
  "SourceVaultRegisterEmbeddingProvider[name, fn] は embedding provider を登録する。fn[{text..}] は数値ベクトルのリストを返す " <>
  "(L2 正規化推奨、次元は全 text で一定)。実測用の意味的 embedder (Wolfram NetModel / LM Studio 等) をここで差し込む。";
SourceVaultListEmbeddingProviders::usage = "SourceVaultListEmbeddingProviders[] は登録済み embedding provider 名のリストを返す。";
SourceVaultSetEmbeddingProvider::usage = "SourceVaultSetEmbeddingProvider[name] は既定 embedding provider を切り替える。";
SourceVaultEmbeddingProvider::usage = "SourceVaultEmbeddingProvider[] は現在の既定 embedding provider 名を返す。";
SourceVaultEmbedTexts::usage = "SourceVaultEmbedTexts[{text..}] は既定 provider で埋め込みベクトルのリストを返す。";
$SourceVaultEmbeddingDim::usage = "既定(hashing)embedder の次元 (既定 256)。実 provider は自身の次元を返してよい。";
SourceVaultRegisterHTTPEmbeddingProvider::usage =
  "SourceVaultRegisterHTTPEmbeddingProvider[name, opts] は OpenAI 互換 /v1/embeddings HTTP エンドポイント(LM Studio 等)を叩く " <>
  "embedding provider を登録する。**body は ExportByteArray で UTF-8 バイト化**し日本語の二重エンコード文字化けを防ぐ・応答は index でソート。opts " <>
  "\"URL\"(Automatic=Global`$embeddingEndpoint), \"Model\"(Automatic=Global`$embeddingModel), " <>
  "\"AuthToken\"(Automatic=エンドポイントのベース URL で LM Studio トークンを NBGetLocalLLMAPIKey 自動解決 (FE のみ)｜None｜文字列｜token を返す関数), " <>
  "\"Normalize\"(False), \"SetActive\"(True), \"TimeoutSeconds\"(60)。手書き provider の encoding/認証 URL ミスを回避する正準ヘルパ。";
SourceVaultHybridSearch::usage =
  "SourceVaultHybridSearch[query, opts] は BM25 index と Dense index を検索して RRF (Reciprocal Rank Fusion) で融合し、" <>
  "release gate 済み (両 arm とも Permit) の結果を FusedScore 降順で返す。opts \"ReleaseContext\"(必須), \"BM25Index\", \"DenseIndex\", " <>
  "\"Limit\"(20), \"RetrievalDepth\"(50=各 arm の取得深さ), \"RRFConstant\"(60)。dense/hybrid go/no-go の評価入口。";

(* ---- 検索評価 (held-out eval harness) ---- *)
SourceVaultEvaluateSearch::usage =
  "SourceVaultEvaluateSearch[queries, searchFn, opts] は gold query 群で検索品質 (recall@k, MRR) を測る再利用可能ハーネス。" <>
  "queries は {<|\"Query\", \"RelevantIds\"->{chunkId..}|>..} または {q -> {relIds}..}。searchFn[query] は結果 assoc (ChunkId 付き) " <>
  "または ChunkId 文字列のランク付きリストを返す。opts \"K\"(既定 {1,3,5,10}), \"Limit\"(10)。戻り値 " <>
  "<|NumQueries, RecallAtK (k->平均), MRR, PerQuery|>。BM25/dense/hybrid の arm 比較や tuning に使う。";
SourceVaultIndexSearcher::usage =
  "SourceVaultIndexSearcher[releaseContext, indexId, opts] は SourceVaultEvaluateSearch 用の searchFn (query を index で引く closure) を返す。opts \"Limit\"(20)。";

Begin["`SearchIndexPrivate`"]

(* ============================================================
   registry (in-memory。実値は private local init / Register* で投入)
   ============================================================ *)

If[! AssociationQ[$registries], $registries = <||>];

(* ---- DB プロファイル永続化 (PrivateVault/config)。
   ReleaseContext / PDFIndexProfile / SearchIndexProfile + PDFIndex migration rule のみ対象。
   SearchBackend / OCRBackend / web service endpoint (= service endpoint 系) は永続化せず明示登録のまま。
   パッケージロード時に自動復元し、登録時に自動保存する (main / service kernel 双方で共有)。 ---- *)
If[! BooleanQ[$SourceVaultPersistSearchProfiles], $SourceVaultPersistSearchProfiles = True];
iPersistedRegKinds = {"ReleaseContext", "PDFIndexProfile", "SearchIndexProfile", "SearchGroup"};

iRegistryFile[] := Module[{pv = Quiet @ Check[SourceVault`SourceVaultRoot["PrivateVault"], $Failed]},
  If[StringQ[pv], FileNameJoin[{pv, "config", "searchindex-profiles.wxf"}], $Failed]];

iRegistrySave[] := Module[{path = iRegistryFile[], dir, snap},
  If[! StringQ[path], Return[$Failed]];
  dir = DirectoryName[path];
  If[! DirectoryQ[dir], Quiet@CreateDirectory[dir, CreateIntermediateDirectories -> True]];
  snap = <|"Version" -> 1,
    "Registries" -> KeyTake[$registries, iPersistedRegKinds],
    "MigrationRules" -> If[AssociationQ[$pdfMigrationRules], $pdfMigrationRules, <||>],
    "SavedAtUTC" -> DateString["ISODateTime"]|>;
  Quiet @ Check[Export[path, snap, "WXF"]; path, $Failed]];

iRegistryLoad[] := Module[{path = iRegistryFile[], data, regs, rules},
  If[! StringQ[path] || ! FileExistsQ[path], Return[<|"Status" -> "NoFile"|>]];
  data = Quiet @ Check[Import[path, "WXF"], $Failed];
  If[! AssociationQ[data], Return[<|"Status" -> "BadFile"|>]];
  regs = Lookup[data, "Registries", <||>];
  rules = Lookup[data, "MigrationRules", <||>];
  (* session 登録を優先: 永続値は未登録 name のみ補完 (Join は後者優先) *)
  If[AssociationQ[regs],
    KeyValueMap[Function[{kind, m},
      If[AssociationQ[m],
        If[! KeyExistsQ[$registries, kind], $registries[kind] = <||>];
        $registries[kind] = Join[m, $registries[kind]]]], regs]];
  If[! AssociationQ[$pdfMigrationRules], $pdfMigrationRules = <||>];
  If[AssociationQ[rules], $pdfMigrationRules = Join[rules, $pdfMigrationRules]];
  <|"Status" -> "Loaded", "Path" -> path,
    "ReleaseContexts" -> Length[Lookup[regs, "ReleaseContext", <||>]],
    "PDFIndexProfiles" -> Length[Lookup[regs, "PDFIndexProfile", <||>]],
    "SearchIndexProfiles" -> Length[Lookup[regs, "SearchIndexProfile", <||>]],
    "SearchGroups" -> Length[Lookup[regs, "SearchGroup", <||>]],
    "MigrationRules" -> Length[rules]|>];

SourceVaultSaveSearchProfiles[] := iRegistrySave[];
SourceVaultLoadSearchProfiles[] := iRegistryLoad[];

iRevClasses = {"ObjectRevoked", "ObjectStateChanged", "RevocationTombstoneCompacted"};

iRegKinds = {"ReleaseContext", "SearchIndexProfile", "PDFIndexProfile",
   "SearchBackend", "OCRBackend", "SearchGroup"};

iEnsureKind[kind_String] :=
  If[! KeyExistsQ[$registries, kind], $registries[kind] = <||>];

iDoRegister[kind_String, name_String, spec_Association] := (
  iEnsureKind[kind];
  $registries[kind] = Append[$registries[kind], name -> spec];
  (* DB プロファイル種別は自動永続化 (service endpoint 系 SearchBackend/OCRBackend は除く) *)
  If[TrueQ[$SourceVaultPersistSearchProfiles] && MemberQ[iPersistedRegKinds, kind],
    iRegistrySave[]];
  <|"Status" -> "OK", "Kind" -> kind, "Name" -> name|>
);

iResolve[kind_String, name_String] := Module[{m},
  m = Lookup[$registries, kind, <||>];
  If[KeyExistsQ[m, name], m[name],
    Failure["UnregisteredProfile", <|
      "MessageTemplate" -> "`1` `2` は未登録です (fail-closed)。private local init で登録してください。",
      "MessageParameters" -> {kind, name}, "Kind" -> kind, "Name" -> name|>]]
];

(* schema 検証ヘルパ: 必須 key と型を確認 *)
iRequire[spec_Association, key_String, test_, kind_String, name_String] :=
  If[KeyExistsQ[spec, key] && test[spec[key]], Null,
    Failure["InvalidSpec", <|
      "MessageTemplate" -> "`1` `2`: 必須 field `3` が無いか型不正です。",
      "Kind" -> kind, "Name" -> name, "Field" -> key|>]];

iRealQ[x_] := NumericQ[x] && Element[x, Reals];
iListQ[x_] := ListQ[x];

(* ---- release context ---- *)
SourceVaultRegisterReleaseContext[name_String, spec_Association] := Module[{chk, norm},
  chk = iRequire[spec, "MaxPrivacyLevel", iRealQ, "ReleaseContext", name];
  If[FailureQ[chk], Return[chk]];
  (* 安全側 default を補う *)
  norm = Join[<|
    "RequiredTags" -> {}, "DenyTags" -> {},
    "RequireCitation" -> True,
    "AllowAnswerGeneration" -> False,
    "AllowRawPageImage" -> False,
    "AllowDownloadOriginal" -> False|>, spec];
  iDoRegister["ReleaseContext", name, norm]
];
SourceVaultReleaseContextSpec[name_String] := iResolve["ReleaseContext", name];
SourceVaultListReleaseContexts[] := Keys @ Lookup[$registries, "ReleaseContext", <||>];

(* ---- search index profile ---- *)
SourceVaultRegisterSearchIndexProfile[name_String, spec_Association] :=
  iDoRegister["SearchIndexProfile", name, spec];
SourceVaultResolveSearchIndexProfile[name_String, opts___] :=
  iResolve["SearchIndexProfile", name];

(* ---- PDF index profile ---- *)
SourceVaultRegisterPDFIndexProfile[name_String, spec_Association] :=
  iDoRegister["PDFIndexProfile", name, spec];
SourceVaultResolvePDFIndexProfile[name_String, opts___] :=
  iResolve["PDFIndexProfile", name];

(* ---- search backend ---- *)
SourceVaultRegisterSearchBackend[name_String, spec_Association] := Module[{chk},
  chk = iRequire[spec, "Kind", StringQ, "SearchBackend", name];
  If[FailureQ[chk], Return[chk]];
  iDoRegister["SearchBackend", name, spec]
];
SourceVaultResolveSearchBackend[name_String, opts___] :=
  iResolve["SearchBackend", name];

(* ---- OCR backend ---- *)
SourceVaultRegisterOCRBackend[name_String, spec_Association] :=
  iDoRegister["OCRBackend", name, spec];
SourceVaultResolveOCRBackend[name_String, opts___] :=
  iResolve["OCRBackend", name];

(* ---- registry 管理 ---- *)
SourceVaultListProfiles[kind_String] := Keys @ Lookup[$registries, kind, <||>];
SourceVaultListProfiles[] :=
  Association @ Map[# -> Keys[Lookup[$registries, #, <||>]] &, iRegKinds];

SourceVaultClearRegistry[kind_String] := ($registries[kind] = <||>; <|"Status" -> "OK", "Kind" -> kind|>);
SourceVaultClearRegistry[] := ($registries = <||>; <|"Status" -> "OK", "Cleared" -> "All"|>);

(* ============================================================
   §6.1-6.3 release policy 評価
   ============================================================ *)

iParseDate[x_] := Which[
  Head[x] === DateObject, x,
  StringQ[x], Quiet @ DateObject[x, TimeZone -> 0],
  True, Missing["Unspecified"]
];

iNotExpired[source_Association] := Module[{vf, vu, now = Now, okFrom, okUntil},
  vf = iParseDate @ Lookup[source, "ValidFrom", Missing["Unspecified"]];
  vu = iParseDate @ Lookup[source, "ValidUntil", Missing["Unspecified"]];
  okFrom = If[Head[vf] === DateObject, now >= vf, True];
  okUntil = If[Head[vu] === DateObject, now <= vu, True];
  {okFrom && okUntil, okFrom, okUntil}
];

$validStates = {"Approved", "Published", "Released"};

SourceVaultEvaluateReleasePolicy[source_Association, contextName_String, opts___] := Module[
  {ctx, why = {}, decision, tags, reqTags, denyTags, maxPL, pl, state, expChk, notExpired,
   policyDigest},
  (* Unlisted (匿名化成果物等) は ReleaseContext に依存せず検索・カタログ・一覧に載せない
     (anonymize spec §15.1)。context 解決より前に弾く。弱結合: anonymize 未ロードなら no-op。 *)
  If[TrueQ[Quiet @ Check[
      Length[Names["SourceVault`SourceVaultAnonymizeUnlistedClassQ"]] > 0 &&
        SourceVault`SourceVaultAnonymizeUnlistedClassQ[source], False]],
    Return[<|"Decision" -> "Deny", "Why" -> {"UnlistedDiscoverability"},
      "PolicyDigest" -> Missing["Unlisted"], "Context" -> contextName|>]];
  ctx = iResolve["ReleaseContext", contextName];
  If[FailureQ[ctx], Return[ctx]];
  policyDigest = SourceVault`SourceVaultSnapshotDigest[ctx];
  tags = Lookup[source, "Tags", {}];
  reqTags = Lookup[ctx, "RequiredTags", {}];
  denyTags = Lookup[ctx, "DenyTags", {}];
  maxPL = Lookup[ctx, "MaxPrivacyLevel", 0.];
  pl = Lookup[source, "PrivacyLevel", Missing["Unknown"]];
  state = Lookup[source, "State", Missing["Unknown"]];

  (* PrivacyLevel *)
  If[! (iRealQ[pl] && pl <= maxPL),
    AppendTo[why, "PrivacyLevelExceedsMax(" <> ToString[pl] <> ">" <> ToString[maxPL] <> ")"]];
  (* RequiredTags ⊆ Tags *)
  If[! SubsetQ[tags, reqTags],
    AppendTo[why, "MissingRequiredTags(" <> ToString[Complement[reqTags, tags]] <> ")"]];
  (* Tags ∩ DenyTags = {} *)
  With[{hit = Intersection[tags, denyTags]},
    If[hit =!= {}, AppendTo[why, "HasDenyTag(" <> ToString[hit] <> ")"]]];
  (* State *)
  If[! MemberQ[$validStates, state],
    AppendTo[why, "StateNotReleasable(" <> ToString[state] <> ")"]];
  (* NotExpired *)
  expChk = iNotExpired[source];
  notExpired = expChk[[1]];
  If[! notExpired, AppendTo[why, "Expired(from=" <> ToString[expChk[[2]]] <>
    ",until=" <> ToString[expChk[[3]]] <> ")"]];

  decision = If[why === {}, "Permit", "Deny"];
  <|"Decision" -> decision, "Why" -> why, "PolicyDigest" -> policyDigest,
    "Context" -> contextName|>
];

(* ============================================================
   §6.3.1 個別 object revocation / tombstone
   ============================================================ *)

Options[SourceVaultRevokeObject] = {
  "Reason" -> "", "ObjectSnapshotRef" -> All, "EffectiveAtUTC" -> Automatic, "State" -> "Revoked"};
SourceVaultRevokeObject[objectId_String, OptionsPattern[]] := Module[{ev, snapRef, eff},
  snapRef = OptionValue["ObjectSnapshotRef"];
  eff = OptionValue["EffectiveAtUTC"];
  ev = <|"EventClass" -> "ObjectRevoked", "ObjectId" -> objectId,
    "ObjectSnapshotRef" -> If[snapRef === All, "AllSnapshots", snapRef],
    "State" -> OptionValue["State"],
    "Reason" -> OptionValue["Reason"],
    "EffectiveAtUTC" -> If[eff === Automatic, Null, eff]|>;
  (* EffectiveAtUTC は AppendEvent が CreatedAtUTC を補うのでそちらに合わせる *)
  If[eff === Automatic, ev = KeyDrop[ev, "EffectiveAtUTC"]];
  SourceVault`SourceVaultAppendEvent[ev]
];

(* revocation 系 event を取得 (新しい順は気にしない)。
   2026-11-30: 全件読み (events 45,229 件を全部 JSON としてパース。冷えて 501 秒・温まって 86 秒) をやめ、
   11-28 の EventClass の索引 (core の iEvIndexCandidates) で「取り消し系のクラスになりうるファイル」だけを読む
   (3 クラスで 0.5 秒)。MCP の sourcevault_mail_search_threads は最初の検索がこの全件読みで 60 秒の上限を超えていた。
   候補のファイルから先 (パース・EventClass の厳密な一致) は全件読みと同じなので、得られるイベントは同じ。
   索引が使えない・失敗したときは従来の全件読み (iRevEventsFullScan)。 *)
iRevEventFiles[] := Module[{c},
  If[! TrueQ[SourceVault`CorePrivate`$iEvIndexEnabled] ||
     Length[DownValues[SourceVault`CorePrivate`iEvIndexCandidates]] === 0, Return[$Failed]];
  c = Quiet @ Check[SourceVault`CorePrivate`iEvIndexCandidates /@ iRevClasses, $Failed];
  If[ListQ[c] && AllTrue[c, ListQ[#] && AllTrue[#, StringQ] &], Union @@ c, $Failed]];

(* 候補のファイルを読む。候補はどれもパースし (数は少ない)、読めない・JSON でないもの (書きかけのおそれ) を数える。
   <|"Events" -> {..}, "Unreadable" -> 個数|> *)
iRevEventsFromFiles[files_List] := Module[{parsed},
  parsed = Function[f, With[{s = SourceVault`CorePrivate`iReadStringUTF8[f]},
      If[StringQ[s], SourceVault`CorePrivate`iFromJSON[s], $Failed]]] /@ files;
  <|"Events" -> Select[parsed, AssociationQ[#] && MemberQ[iRevClasses, Lookup[#, "EventClass"]] &],
    "Unreadable" -> Count[parsed, Except[_Association]]|>];

iRevEventsFullScan[] :=
  Select[SourceVault`SourceVaultTransactionLog["Limit" -> All], MemberQ[iRevClasses, Lookup[#, "EventClass"]] &];

iRevocationEvents[] := With[{files = iRevEventFiles[]},
  If[ListQ[files], iRevEventsFromFiles[files]["Events"], iRevEventsFullScan[]]];

(* 安価な freshness token: 全 event ファイル数 (append-only ゆえ追加/compaction で必ず変化)。
   read/parse せず FileNames のみ (それでも 45,229 件で毎回 4.5 秒)。2026-11-30 から索引が使えないときだけ使う。 *)
iSVCheapEventCount[] := Quiet@Check[Length[SourceVault`CorePrivate`iAllEventFiles[]], $Failed];
If[! AssociationQ[$svRevCache], $svRevCache = <|"Key" -> Missing["Init"], "Result" -> Missing["Init"]|>];

(* キャッシュ。鍵が同じなら revocation set を再構築せず返す。"NoCache"->True で強制再構築。
   2026-11-30: 索引が使えるときの鍵は「取り消し系のクラスになりうるファイルの一覧」。イベントは 1 件 1 ファイルで書き換えない
   ので、一覧が同じなら集合も同じ。新しい取り消しはファイルが増えるので必ず鍵が変わる (取りこぼさない)。候補に読めない・
   JSON でないファイルがあった回はキャッシュしない (書き終わっても一覧は変わらないので、古い集合が残らないように)。
   索引が使えないときは従来どおり全ファイルの数を鍵にする。 *)
Options[SourceVaultBuildRevocationSet] = {"NoCache" -> False};
SourceVaultBuildRevocationSet[OptionsPattern[]] := Module[{files, key, read, cacheable, evs, set = <||>, epoch, result},
  files = iRevEventFiles[];
  key = If[ListQ[files], <|"RevocationFiles" -> files|>, iSVCheapEventCount[]];
  If[! TrueQ[OptionValue["NoCache"]] && (AssociationQ[key] || IntegerQ[key]) &&
       Lookup[$svRevCache, "Key", Missing[]] === key && AssociationQ[Lookup[$svRevCache, "Result", Missing[]]],
    Return[$svRevCache["Result"]]];
  If[ListQ[files],
    read = iRevEventsFromFiles[files]; evs = read["Events"]; cacheable = read["Unreadable"] === 0,
    evs = iRevEventsFullScan[]; cacheable = IntegerQ[key]];
  epoch = Length[evs];  (* high-water mark: revocation 系 event 数 (§6.3.1-4) *)
  (* effective 時刻順に適用 (CreatedAtUTC で安定ソート) *)
  evs = SortBy[evs, Lookup[#, "CreatedAtUTC", ""] &];
  Do[
    Switch[Lookup[ev, "EventClass"],
      "ObjectRevoked" | "ObjectStateChanged",
        set[Lookup[ev, "ObjectId"]] = <|
          "State" -> Lookup[ev, "State", "Revoked"],
          "Reason" -> Lookup[ev, "Reason", ""],
          "EffectiveAtUTC" -> Lookup[ev, "EffectiveAtUTC", Lookup[ev, "CreatedAtUTC"]],
          "ObjectSnapshotRef" -> Lookup[ev, "ObjectSnapshotRef", "AllSnapshots"]|>,
      "RevocationTombstoneCompacted",
        set = KeyDrop[set, Lookup[ev, "ObjectId"]]
    ],
    {ev, evs}];
  result = <|"HotRevocationSet" -> set, "Epoch" -> epoch, "BuiltAtUTC" -> DateString[Now, "ISODateTime"]|>;
  If[cacheable, $svRevCache = <|"Key" -> key, "Result" -> result|>];
  result
];

SourceVaultRevocationEpoch[opts___] := Length[iRevocationEvents[]];

Options[SourceVaultObjectRevocationStatus] = {};
SourceVaultObjectRevocationStatus[objectId_String, opts___] := Module[{built, set, info},
  built = SourceVaultBuildRevocationSet[];
  set = Lookup[built, "HotRevocationSet", <||>];
  If[KeyExistsQ[set, objectId],
    info = set[objectId];
    <|"Revoked" -> True, "State" -> Lookup[info, "State"],
      "Reason" -> Lookup[info, "Reason"], "EffectiveAtUTC" -> Lookup[info, "EffectiveAtUTC"],
      "Epoch" -> Lookup[built, "Epoch"]|>,
    <|"Revoked" -> False, "State" -> Missing["NotRevoked"],
      "Epoch" -> Lookup[built, "Epoch"]|>]
];

Options[SourceVaultCompactRevocationTombstone] = {"Reason" -> "compacted"};
SourceVaultCompactRevocationTombstone[objectId_String, OptionsPattern[]] :=
  SourceVault`SourceVaultAppendEvent[<|
    "EventClass" -> "RevocationTombstoneCompacted", "ObjectId" -> objectId,
    "Reason" -> OptionValue["Reason"]|>];

(* ============================================================
   §8.3-8.5 versioned snapshot (Phase 4)
   core の immutable snapshot store (SourceVaultSaveImmutableSnapshot) に乗る。
   ============================================================ *)

If[! AssociationQ[$workflowKinds], $workflowKinds = <||>];
$builtinWorkflowKinds = {"DirectIndexAnswer", "KeywordFTS", "VectorRAG", "HybridRAG",
   "AgenticKeywordSearch", "DirectCorpusInteraction", "Cascade", "ManualReviewDraft"};

SourceVaultRegisterRetrievalWorkflowKind[kind_String, spec_Association] :=
  ($workflowKinds[kind] = spec; <|"Status" -> "OK", "Kind" -> kind|>);
SourceVaultListRetrievalWorkflowKinds[] :=
  Union[$builtinWorkflowKinds, Keys[$workflowKinds]];

(* WorkflowSnapshot *)
Options[SourceVaultSaveRetrievalWorkflowSnapshot] = {"Alias" -> None};
SourceVaultSaveRetrievalWorkflowSnapshot[name_String, spec_Association, OptionsPattern[]] := Module[
  {kind, rec},
  kind = Lookup[spec, "WorkflowKind", Missing[]];
  If[! StringQ[kind],
    Return[Failure["InvalidWorkflowSpec", <|
      "MessageTemplate" -> "WorkflowSnapshot には WorkflowKind (文字列) が必須です。", "Name" -> name|>]]];
  If[! MemberQ[SourceVaultListRetrievalWorkflowKinds[], kind],
    Return[Failure["UnknownWorkflowKind", <|"Kind" -> kind,
      "Known" -> SourceVaultListRetrievalWorkflowKinds[]|>]]];
  rec = Join[<|"ObjectClass" -> "SourceVaultRetrievalWorkflowSnapshot",
    "WorkflowId" -> name, "InterfaceVersion" -> "SVRetrievalWorkflow/1"|>, spec];
  SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultRetrievalWorkflowSnapshot", rec,
    "Alias" -> OptionValue["Alias"]]
];
SourceVaultLoadRetrievalWorkflowSnapshot[ref_String, opts___] :=
  SourceVault`SourceVaultLoadImmutableSnapshot[ref];

(* §8.10 PromptSnapshot store: prompt を code に埋め込まず immutable snapshot 化。 *)
SourceVault`SourceVaultSavePromptSnapshot[name_String, prompt_String, metadata_Association : <||>] := Module[
  {rec, alias},
  alias = Lookup[metadata, "Alias", None];
  rec = Join[<|"ObjectClass" -> "PromptSnapshot", "PromptName" -> name, "Prompt" -> prompt,
    "InterfaceVersion" -> "SVPrompt/1"|>, KeyDrop[metadata, "Alias"]];
  SourceVault`SourceVaultSaveImmutableSnapshot["PromptSnapshot", rec, "Alias" -> alias]];
SourceVault`SourceVaultLoadPromptSnapshot[ref_String, opts___] :=
  SourceVault`SourceVaultLoadImmutableSnapshot[ref];

(* CorpusSnapshot *)
Options[SourceVaultFreezeCorpusSnapshot] = {
  "Items" -> None, "ReleaseContextRef" -> None, "Version" -> Automatic, "Alias" -> None};
SourceVaultFreezeCorpusSnapshot[corpusId_String, OptionsPattern[]] := Module[{items, rec},
  items = OptionValue["Items"];
  If[! ListQ[items],
    Return[Failure["CorpusItemsRequired", <|
      "MessageTemplate" -> "CorpusSnapshot には \"Items\" (リスト) が必須です。directory scan は別途。",
      "CorpusId" -> corpusId|>]]];
  rec = <|"ObjectClass" -> "SourceVaultCorpusSnapshot", "CorpusId" -> corpusId,
    "CorpusVersion" -> Replace[OptionValue["Version"], Automatic -> "auto"],
    "ReleaseContextRef" -> OptionValue["ReleaseContextRef"],
    "Items" -> items, "ItemCount" -> Length[items], "Immutable" -> True|>;
  SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultCorpusSnapshot", rec,
    "Alias" -> OptionValue["Alias"]]
];
SourceVaultCorpusSnapshotInfo[ref_String, opts___] := Module[{rec},
  rec = SourceVault`SourceVaultLoadImmutableSnapshot[ref];
  If[FailureQ[rec], Return[rec]];
  <|"CorpusId" -> Lookup[rec, "CorpusId"], "ItemCount" -> Lookup[rec, "ItemCount"],
    "ReleaseContextRef" -> Lookup[rec, "ReleaseContextRef"],
    "Digest" -> Lookup[rec, "Digest"]|>
];
iCorpusItemKey[item_] := Lookup[item, "SourceVaultObjectId", Lookup[item, "ContentHash", item]];
SourceVaultDiffCorpusSnapshots[aRef_String, bRef_String, opts___] := Module[{a, b, ai, bi, ak, bk},
  a = SourceVault`SourceVaultLoadImmutableSnapshot[aRef];
  b = SourceVault`SourceVaultLoadImmutableSnapshot[bRef];
  If[FailureQ[a], Return[a]]; If[FailureQ[b], Return[b]];
  ai = Lookup[a, "Items", {}]; bi = Lookup[b, "Items", {}];
  ak = iCorpusItemKey /@ ai; bk = iCorpusItemKey /@ bi;
  <|"Added" -> Complement[bk, ak], "Removed" -> Complement[ak, bk],
    "Common" -> Length[Intersection[ak, bk]]|>
];

(* IndexSnapshot *)
Options[SourceVaultBuildIndexSnapshot] = {
  "Artifacts" -> <||>, "IndexKinds" -> {"KeywordFTS"}, "Version" -> Automatic, "Alias" -> None};
SourceVaultBuildIndexSnapshot[indexId_String, corpusRef_String, workflowRef_String, OptionsPattern[]] := Module[
  {corpus, workflow, rec},
  (* corpus / workflow ref が実在しなければ fail-closed (§8.7) *)
  corpus = SourceVault`SourceVaultLoadImmutableSnapshot[corpusRef];
  If[FailureQ[corpus], Return[Failure["CorpusRefUnresolved", <|"CorpusRef" -> corpusRef|>]]];
  workflow = SourceVault`SourceVaultLoadImmutableSnapshot[workflowRef];
  If[FailureQ[workflow], Return[Failure["WorkflowRefUnresolved", <|"WorkflowRef" -> workflowRef|>]]];
  rec = <|"ObjectClass" -> "SourceVaultIndexSnapshot", "IndexId" -> indexId,
    "IndexVersion" -> Replace[OptionValue["Version"], Automatic -> "auto"],
    "CorpusSnapshotRef" -> corpusRef, "WorkflowSnapshotRef" -> workflowRef,
    "IndexKinds" -> OptionValue["IndexKinds"], "Artifacts" -> OptionValue["Artifacts"],
    "Immutable" -> True|>;
  SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultIndexSnapshot", rec,
    "Alias" -> OptionValue["Alias"]]
];
SourceVaultIndexSnapshotInfo[ref_String, opts___] := Module[{rec},
  rec = SourceVault`SourceVaultLoadImmutableSnapshot[ref];
  If[FailureQ[rec], Return[rec]];
  <|"IndexId" -> Lookup[rec, "IndexId"], "IndexKinds" -> Lookup[rec, "IndexKinds"],
    "CorpusSnapshotRef" -> Lookup[rec, "CorpusSnapshotRef"],
    "WorkflowSnapshotRef" -> Lookup[rec, "WorkflowSnapshotRef"], "Digest" -> Lookup[rec, "Digest"]|>
];
SourceVaultValidateIndexSnapshot[ref_String, opts___] := Module[{rec, ver, corpusOk, wfOk},
  rec = SourceVault`SourceVaultLoadImmutableSnapshot[ref];
  If[FailureQ[rec], Return[rec]];
  ver = SourceVault`SourceVaultVerifyImmutableSnapshot[ref];
  corpusOk = ! FailureQ[SourceVault`SourceVaultLoadImmutableSnapshot[Lookup[rec, "CorpusSnapshotRef", ""]]];
  wfOk = ! FailureQ[SourceVault`SourceVaultLoadImmutableSnapshot[Lookup[rec, "WorkflowSnapshotRef", ""]]];
  <|"Status" -> If[TrueQ[Lookup[ver, "Valid"]] && corpusOk && wfOk, "Valid", "Invalid"],
    "DigestValid" -> Lookup[ver, "Valid"], "CorpusResolvable" -> corpusOk,
    "WorkflowResolvable" -> wfOk, "Ref" -> ref|>
];

(* ============================================================
   §7.4 PDFIndex legacy adapter + request-time release gate (Phase 3)
   検索結果は release context gate を必ず通し、raw local path を返さない。
   実 PDFIndex が無い環境では $SourceVaultPDFLegacySearchFunction を差し替え可能。
   ============================================================ *)

If[! ValueQ[SourceVault`$SourceVaultPDFLegacySearchFunction],
  SourceVault`$SourceVaultPDFLegacySearchFunction = Automatic];
If[! AssociationQ[$pdfMigrationRules], $pdfMigrationRules = <||>];

(* legacy tags 文字列 (カンマ/空白区切り) を list に *)
iParseLegacyTags[row_Association] := Module[{t = Lookup[row, "tags", Lookup[row, "Tags", ""]]},
  Which[
    ListQ[t], t,
    StringQ[t] && StringLength[StringTrim[t]] > 0,
      StringTrim /@ StringSplit[t, {",", ";", " "}],
    True, {}]];

(* raw 行を SearchResult schema へ (raw path は持ち込まない) *)
SourceVaultPDFIndexLegacyResultToSearchResult[row_Association, opts___] :=
  <|"ResultId" -> "res:" <> CreateUUID[],
    "ChunkId" -> ToString @ Lookup[row, "chunkIdx", Lookup[row, "globalIdx", "?"]],
    "Score" -> N @ Lookup[row, "score", 0.],
    "ScoreBreakdown" -> <|"Embedding" -> Missing["NotProvided"], "Keyword" -> Missing["NotProvided"]|>,
    "Snippet" -> Lookup[row, "context", Lookup[row, "summary", ""]],
    "EvidenceRef" -> "evid:" <> ToString @ Lookup[row, "chunkIdx", Lookup[row, "globalIdx", "?"]],
    "Citation" -> <|"Title" -> Lookup[row, "docTitle", ""], "Page" -> Lookup[row, "page", Missing["Unknown"]],
      "DocId" -> ToString @ Lookup[row, "docId", ""]|>,
    "LegacyTags" -> iParseLegacyTags[row]|>;

(* ---- PDFIndex 遅延自動ロード (オンデマンド検索) ----
   FE / service / MCP gateway どのカーネルでも、検索要求が来た時点で PDFIndex.wl を
   一度だけロードする。collection index 本体は PDFIndex`pdfLoadIndex が検索時に
   遅延ロード+キャッシュするので、ここでは関数定義のロードのみ。
   $SourceVaultPDFIndexLoader は test 差し替え seam (Automatic = 実 Get)。 *)
If[! BooleanQ[SourceVault`$SourceVaultPDFIndexAutoLoad],
  SourceVault`$SourceVaultPDFIndexAutoLoad = True];
If[! ValueQ[SourceVault`$SourceVaultPDFIndexLoader],
  SourceVault`$SourceVaultPDFIndexLoader = Automatic];
$pdfIndexLoadTried = False;

iPDFIndexReadyQ[] := Quiet[Length[DownValues[PDFIndex`pdfSearch]] > 0];

iEnsurePDFIndexLoaded[] := Module[{loader, path},
  If[iPDFIndexReadyQ[], Return[True]];
  If[! TrueQ[SourceVault`$SourceVaultPDFIndexAutoLoad], Return[False]];
  If[TrueQ[$pdfIndexLoadTried], Return[iPDFIndexReadyQ[]]];
  $pdfIndexLoadTried = True;
  loader = SourceVault`$SourceVaultPDFIndexLoader;
  If[loader =!= Automatic,
    Quiet @ Check[loader[], Null];
    Return[iPDFIndexReadyQ[]]];
  path = Quiet @ Check[FindFile["PDFIndex.wl"], $Failed];
  If[! StringQ[path],
    (* Symbol[Identity[...]], not a literal Symbol["Ctx`name"]: a literal lookup that once came back unevaluated stays unevaluated on every later call (WL 15, 2026-10-30) *)
    With[{pkg = Quiet @ Symbol[Identity["Global`$packageDirectory"]]},
      If[StringQ[pkg] && FileExistsQ[FileNameJoin[{pkg, "PDFIndex.wl"}]],
        path = FileNameJoin[{pkg, "PDFIndex.wl"}]]]];
  If[! StringQ[path], Return[False]];
  Quiet @ Check[Block[{$CharacterEncoding = "UTF-8"}, Get[path]], Null];
  iPDFIndexReadyQ[]
];

(* 2026-12-26: PDFIndex の文書ごとの秘匿度 (docId -> 値)。search group の AssignPrivacyLevel は collection 全体に
   一つの値を付けるだけなので、同じ collection に秘匿の PDF が入ると、その本文まで 0.3 としてクラウドの LLM に渡っていた。
   値が数でない文書は 1.0。 *)
iPDFIndexObjectData[collection_] := Module[{idx},
  idx = Quiet @ Check[PDFIndex`pdfLoadIndex[If[StringQ[collection], collection, "default"]], $Failed];
  If[Head[idx] === PDFIndex`PDFIndexObject && Length[idx] > 0 && AssociationQ[First[idx]], First[idx], <||>]];
iPDFDocPrivacies[docs_List] := Merge[
  (ToString @ Lookup[#, "docId", ""] -> With[{p = Lookup[#, "privacy", 1.0]}, If[NumericQ[p], N[p], 1.0]]) & /@
    Select[docs, AssociationQ], Max];
iPDFDocPrivacies[_] := <||>;

(* chunk 番号 (collection 全体の位置) の並び -> いちばん高い秘匿度。分からなければ 1.0 *)
iPDFChunksPrivacy[collection_, ids_List] := Module[{data = iPDFIndexObjectData[collection], priv, chunks},
  priv = iPDFDocPrivacies[Lookup[data, "docs", {}]];
  chunks = Lookup[data, "chunks", {}];
  Max[1.0 * Map[Function[i, If[IntegerQ[i] && ListQ[chunks] && 1 <= i <= Length[chunks],
    Lookup[priv, ToString @ Lookup[chunks[[i]], "docId", ""], 1.0], 1.0]], ids], 0.]];

(* 2026-12-26: 秘匿の PDF (0.5 超。値が数でないときも) の行を返すとき、評価したセルに機密の印を付ける。
   印は、呼んだ人に渡る行で決める。PDFIndex は検索しただけで付けるので、そちらは止めて呼ぶ
   (release gate が落とした行のために、公開の結果のセルまで機密にしない)。SourceVaultSearch の中では、gate の後で付ける *)
$legacyNote = True;
iNotePDFRows[rows_List, key_String] := With[{pls = Lookup[Select[rows, AssociationQ], key, 1.0]},
  If[AnyTrue[pls, ! TrueQ[# <= 0.5] &] && Length[DownValues[SourceVault`SourceVaultNotePrivacy]] > 0,
    Quiet @ Check[SourceVault`SourceVaultNotePrivacy[If[AllTrue[pls, NumericQ], N[Max[pls]], 1.0]], Null]];];
iNotePDFRows[___] := Null;

(* legacy 検索 (raw 行のリストを返す)。pdfAskLLM は呼ばない・Notebook も書かない。
   実 PDFIndex の行には "docPrivacy" (文書自身の秘匿度。不明なら 1.0) を付ける。 *)
Options[SourceVaultPDFIndexLegacySearch] = {"Collection" -> Automatic, "Limit" -> 20};
SourceVaultPDFIndexLegacySearch[query_String, OptionsPattern[]] := Module[
  {fn, n, collection, raw, real, priv},
  n = OptionValue["Limit"]; collection = OptionValue["Collection"];
  fn = SourceVault`$SourceVaultPDFLegacySearchFunction;
  real = fn === Automatic;
  If[fn === Automatic,
    If[! iPDFIndexReadyQ[], iEnsurePDFIndexLoaded[]];
    If[iPDFIndexReadyQ[],
      fn = Function[{q, k, col}, If[col === Automatic,
        PDFIndex`pdfSearch[q, k], PDFIndex`pdfSearch[q, k, PDFIndex`Collection -> col]]],
      Return[Failure["PDFIndexUnavailable", <|
        "MessageTemplate" -> "PDFIndex`pdfSearch が無く自動ロードにも失敗しました ($SourceVaultPDFLegacySearchFunction も未設定)。"|>]]]];
  raw = Block[{PDFIndex`Private`$noteResults = False}, fn[query, n, collection]];
  raw = Which[Head[raw] === Dataset, Normal[raw], ListQ[raw], raw, True, {}];
  raw = Select[raw, AssociationQ];
  If[real && raw =!= {},
    priv = iPDFDocPrivacies[Lookup[iPDFIndexObjectData[collection], "docs", {}]];
    raw = Append[#, "docPrivacy" -> Lookup[priv, ToString @ Lookup[#, "docId", ""], 1.0]] & /@ raw;
    If[TrueQ[$legacyNote], iNotePDFRows[raw, "docPrivacy"]]];
  raw
];

(* migration rule (§7.4.1) *)
SourceVaultRegisterPDFIndexMigrationRule[profile_String, rule_Association] :=
  ($pdfMigrationRules[profile] = rule;
   If[TrueQ[$SourceVaultPersistSearchProfiles], iRegistrySave[]];
   <|"Status" -> "OK", "Profile" -> profile|>);

(* ============================================================
   search group: PDFIndex collection を 1 呼び出しで検索可能グループにする。
   ReleaseContext + PDFIndexProfile + migration rule を一括登録し、既存の
   registry 永続化 (iPersistedRegKinds) に乗せる。以後どのカーネルでも
   ロード時に自動復元され、SourceVaultSearch[q, "Group" -> name] +
   PDFIndex 遅延ロードでオンデマンドに検索できる。
   ============================================================ *)

iSearchGroupTag[name_String] := "ReleaseContext:Group:" <> name;

SourceVaultRegisterSearchGroup[name_String, spec_Association : <||>] := Module[
  {coll, maxPL, assignPL, ctxName, ctxSpec, reg, assignTags, norm},
  coll = Lookup[spec, "Collection", "default"];
  If[! StringQ[coll] || coll === "",
    Return[Failure["InvalidSpec", <|
      "MessageTemplate" -> "SearchGroup `1`: \"Collection\" は非空文字列が必要です。",
      "MessageParameters" -> {name}|>]]];
  maxPL = Lookup[spec, "MaxPrivacyLevel", 0.5];
  assignPL = Lookup[spec, "AssignPrivacyLevel", 0.3];
  If[! (iRealQ[maxPL] && iRealQ[assignPL]),
    Return[Failure["InvalidSpec", <|
      "MessageTemplate" -> "SearchGroup `1`: MaxPrivacyLevel / AssignPrivacyLevel は数値が必要です。",
      "MessageParameters" -> {name}|>]]];
  (* release context: 既存名の再利用 (登録済みならその RequiredTags に合わせる) or name で新規作成 *)
  ctxName = Lookup[spec, "ReleaseContext", name];
  If[! StringQ[ctxName] || ctxName === "", ctxName = name];
  ctxSpec = Quiet @ iResolve["ReleaseContext", ctxName];
  If[FailureQ[ctxSpec],
    assignTags = {iSearchGroupTag[name]};
    reg = SourceVaultRegisterReleaseContext[ctxName, <|
      "MaxPrivacyLevel" -> maxPL,
      "RequiredTags" -> assignTags,
      "DenyTags" -> Lookup[spec, "DenyTags", {}],
      "DisplayName" -> Lookup[spec, "Description", name]|>];
    If[FailureQ[reg], Return[reg]],
    (* 既存 context 再利用: migration rule はその RequiredTags を全て assign する *)
    assignTags = With[{req = Lookup[ctxSpec, "RequiredTags", {}]},
      If[ListQ[req] && Length[req] > 0, req, {iSearchGroupTag[name]}]]];
  (* PDFIndex profile + migration rule (assign が gate の RequiredTags を満たす) *)
  SourceVaultRegisterPDFIndexProfile[name, <|"CollectionRoot" -> coll|>];
  SourceVaultRegisterPDFIndexMigrationRule[name, <|
    "AssignReleaseContexts" -> assignTags,
    "AssignPrivacyLevel" -> assignPL,
    "AssignState" -> "Published"|>];
  (* group spec 本体を永続 registry へ (iDoRegister が自動保存) *)
  norm = Join[<|"Collection" -> coll, "ReleaseContext" -> ctxName,
    "MaxPrivacyLevel" -> maxPL, "AssignPrivacyLevel" -> assignPL,
    "Keywords" -> Lookup[spec, "Keywords", {}],
    "Description" -> Lookup[spec, "Description", ""]|>,
    KeyDrop[spec, {"Collection", "ReleaseContext", "MaxPrivacyLevel",
      "AssignPrivacyLevel", "Keywords", "Description"}]];
  iDoRegister["SearchGroup", name, norm];
  <|"Status" -> "OK", "Group" -> name, "Collection" -> coll,
    "ReleaseContext" -> ctxName, "PDFIndexProfile" -> name|>
];

SourceVaultListSearchGroups[] := Keys @ Lookup[$registries, "SearchGroup", <||>];
SourceVaultSearchGroupSpec[name_String] := iResolve["SearchGroup", name];

(* ============================================================
   pdfindex 横断 provider: SourceVaultSummaries から PDFIndex の
   ドキュメント一覧を横断検索できるようにする (発見レイヤ)。
   index-first: PDFIndex.wl はロードせず、ディスク上の doc_*.wl
   メタ (数 KB) だけを読む (チャンク/埋め込みは読まない)。
   mtime キャッシュで再読込を抑える。
   ============================================================ *)

If[! AssociationQ[$svPdfDocMetaCache], $svPdfDocMetaCache = <||>];

(* collection ストア: PDFIndex ロード済みならその設定を、なければ
   $packageDirectory 既定 (PDFIndex.wl と同じ規約) を使う。 *)
iSVPdfIndexStoreDirs[] := Module[{base, attach, pkg, dirs = {}},
  base = Quiet @ PDFIndex`$pdfIndexBaseDir;
  attach = Quiet @ PDFIndex`$pdfIndexAttachDir;
  pkg = Quiet @ Symbol[Identity["Global`$packageDirectory"]];
  If[! StringQ[base] && StringQ[pkg],
    base = FileNameJoin[{pkg, "pdfindex_private"}]];
  If[! StringQ[attach] && StringQ[pkg],
    attach = FileNameJoin[{pkg, "claude_attachments"}]];
  If[StringQ[base], AppendTo[dirs, base]];
  If[StringQ[attach], AppendTo[dirs, FileNameJoin[{attach, "pdfindex"}]]];
  Select[DeleteDuplicates[dirs], DirectoryQ]
];

(* {collection, docメタファイル} ペアの全列挙 *)
iSVPdfIndexDocFiles[] := Module[{collDirs},
  collDirs = Flatten[Function[d, Select[FileNames["*", d], DirectoryQ]] /@ iSVPdfIndexStoreDirs[]];
  Flatten[Function[cd, {FileNameTake[cd], #} & /@ FileNames["doc_*.wl", cd]] /@ collDirs, 1]
];

iSVPdfIndexDocRow[coll_String, path_String] := Module[{mtime, cached, meta, row},
  mtime = Quiet @ Check[UnixTime @ FileDate[path, "Modification"], 0];
  cached = Lookup[$svPdfDocMetaCache, path, Missing[]];
  If[AssociationQ[cached] && cached["MTime"] === mtime, Return[cached["Row"]]];
  meta = Quiet @ Check[Block[{$CharacterEncoding = "UTF-8"}, Get[path]], $Failed];
  If[! AssociationQ[meta], Return[Missing["BadDocMeta", path]]];
  row = <|
    "Kind" -> "pdfindex",
    "Id" -> ToString @ Lookup[meta, "docId", FileBaseName[path]],
    "URI" -> Missing["NotApplicable"],
    "Title" -> ToString @ Lookup[meta, "title", FileBaseName[path]],
    "Authors" -> ToString @ Lookup[meta, "author", ""],
    "Published" -> "",
    "Summary" -> "PDF 索引 collection 「" <> coll <> "」 " <>
      ToString @ Lookup[meta, "pageCount", "?"] <> " ページ / " <>
      ToString @ Lookup[meta, "chunkCount", "?"] <> " チャンク",
    "URL" -> "",
    "File" -> ToString @ Lookup[meta, "sourcePath", ""],
    "Date" -> ToString @ Lookup[meta, "indexedAt", ""],
    "PrivacyLevel" -> With[{p = Lookup[meta, "privacy", Missing[]]},
      If[NumericQ[p], N[p], 1.0]],
    "Collection" -> coll|>;
  $svPdfDocMetaCache[path] = <|"MTime" -> mtime, "Row" -> row|>;
  row
];

(* collection -> group 名/Keywords/Description を連結した検索用テキスト。
   グループの Keywords が付いていれば、doc タイトルに現れない語でもヒットする。 *)
iSVPdfIndexGroupKeywordText[] := Merge[
  KeyValueMap[
    Function[{gname, gspec},
      ToString @ Lookup[gspec, "Collection", "default"] ->
        StringRiffle[Flatten[{gname,
          Lookup[gspec, "Keywords", {}],
          Lookup[gspec, "Description", ""]}], " "]],
    Lookup[$registries, "SearchGroup", <||>]],
  StringRiffle[#, " "] &];

(* SourceVaultSummaries provider 本体: fn[query, opts] -> 共通スキーマ行のリスト *)
iSVPdfIndexRows[query_String, opts_Association : <||>] := Module[{rows, q, kws, kf},
  kf = Lookup[opts, "Kind", All];
  If[kf =!= All && kf =!= Automatic &&
     ! MemberQ[ToLowerCase /@ (ToString /@ Flatten[{kf}]), "pdfindex"],
    Return[{}]];
  rows = Select[iSVPdfIndexDocRow @@@ Quiet @ Check[iSVPdfIndexDocFiles[], {}],
    AssociationQ];
  q = StringTrim[query];
  If[q === "", Return[rows]];
  kws = iSVPdfIndexGroupKeywordText[];
  Select[rows, Function[r, AnyTrue[
    {Lookup[r, "Title", ""], Lookup[r, "Authors", ""], Lookup[r, "File", ""],
     Lookup[r, "Id", ""], Lookup[r, "Collection", ""],
     Lookup[kws, ToString @ Lookup[r, "Collection", ""], ""]},
    StringContainsQ[ToString[#], q, IgnoreCase -> True] &]]]
];
iSVPdfIndexRows[query_String] := iSVPdfIndexRows[query, <||>];

(* ---- 横断検索 Grid の pdfindex 行アクション ----
   行アクションを登録しないと既定 (SourceVaultShowSourceSummary /
   SourceVaultOpenSourceFile) に落ち、src-* record が無い pdfindex 行では
   クリックしても何も起きなかった。docId から doc メタを引いて原本 PDF を開く
   (無ければ低漏洩の情報窓)。本文検索は SourceVaultSearch[query, "Group" -> name]。 *)
iSVPdfIndexRowById[docId_String] :=
  Module[{rows},
    rows = Select[iSVPdfIndexDocRow @@@ Quiet @ Check[iSVPdfIndexDocFiles[], {}],
      AssociationQ];
    SelectFirst[rows, ToString @ Lookup[#, "Id", ""] === docId &, Missing["NotFound"]]];

iSVPdfIndexOpenDoc[docId_String] :=
  Module[{row = iSVPdfIndexRowById[docId], file},
    If[! AssociationQ[row],
      Return[<|"Status" -> "NotFound", "DocId" -> docId|>]];
    file = ToString @ Lookup[row, "File", ""];
    If[file =!= "" && TrueQ[Quiet @ Check[FileExistsQ[file], False]],
      Quiet @ Check[SystemOpen[file], Null];
      <|"Status" -> "Opened", "DocId" -> docId, "Path" -> file|>,
      (* 原本が無い PC でも doc メタは見せる (パス以外は低漏洩) *)
      Quiet @ Check[
        CreateDocument[{
          Cell[ToString @ Lookup[row, "Title", docId], "Subsection"],
          Cell["Collection: " <> ToString @ Lookup[row, "Collection", ""], "Text"],
          Cell[ToString @ Lookup[row, "Summary", ""], "Text"],
          Cell["File: " <> file <> If[file === "", "(未記録)", " (この PC には無し)"],
            "Text"],
          Cell["本文検索: SourceVaultSearch[query, \"Group\" -> <group 名>]", "Text"]},
          WindowTitle -> "PDF index: " <> docId], Null];
      <|"Status" -> "OpenedInfo", "DocId" -> docId|>]];

(* SourceVault.wl 本体 (SourceVaultSummaries) がロード済みなら provider 登録。
   standalone ロード時は登録関数が無いこともあるため guard する。 *)
If[Quiet[Length[DownValues[SourceVault`SourceVaultRegisterSummaryProvider]] > 0],
  SourceVault`SourceVaultRegisterSummaryProvider["pdfindex", iSVPdfIndexRows]];
If[AssociationQ[SourceVault`Private`$iSVRowTitleActions],
  SourceVault`Private`$iSVRowTitleActions["pdfindex"] = iSVPdfIndexOpenDoc];
If[AssociationQ[SourceVault`Private`$iSVRowOpenActions],
  SourceVault`Private`$iSVRowOpenActions["pdfindex"] = iSVPdfIndexOpenDoc];

(* rule を 1 行に適用し release 判定用 source 連想を作る。
   rule 未登録なら release context を与えず State も Draft = gate で Deny (fail-closed §7.4.1-4)。 *)
iLegacySourceFromRow[profile_String, row_Association] := Module[{rule, baseTags},
  rule = Lookup[$pdfMigrationRules, profile, Missing[]];
  baseTags = iParseLegacyTags[row];
  If[! AssociationQ[rule],
    Return[<|"PrivacyLevel" -> 1.0, "Tags" -> baseTags, "State" -> "Draft",
      "ReleaseContexts" -> {}|>]];
  (* 文書自身の秘匿度が、group に付けた値より高ければそちらを使う (2026-12-26) *)
  <|"PrivacyLevel" -> With[{assigned = Lookup[rule, "AssignPrivacyLevel", 1.0], own = Lookup[row, "docPrivacy", None]},
      Which[own === None, assigned, NumericQ[own] && NumericQ[assigned], Max[assigned, own], True, 1.0]],
    "Tags" -> Union[baseTags, Lookup[rule, "AssignTags", {}],
      Lookup[rule, "AssignReleaseContexts", {}]],
    "State" -> Lookup[rule, "AssignState", "Draft"],
    "ReleaseContexts" -> Lookup[rule, "AssignReleaseContexts", {}],
    "ValidFrom" -> Lookup[rule, "AssignValidFrom", Missing["Unspecified"]],
    "ValidUntil" -> Lookup[rule, "AssignValidUntil", Missing["Unspecified"]]|>
];

(* メイン検索 API: legacy → 正規化 → migration rule → request-time gate → Permit のみ *)
Options[SourceVaultSearch] = {
  "ReleaseContext" -> None, "PDFIndexProfile" -> None, "Collection" -> Automatic,
  "Limit" -> 20, "Index" -> None, "Group" -> None};
SourceVaultSearch[query_String, OptionsPattern[]] := Module[
  {ctxName, profileName, collection, rawRows, results, ctxSpec, profile, indexId,
   groupName, groupSpec},
  ctxName = OptionValue["ReleaseContext"];
  profileName = OptionValue["PDFIndexProfile"];
  (* "Group": 登録済み search group から ReleaseContext / PDFIndexProfile を解決
     (明示指定があればそちらを優先)。 *)
  groupName = OptionValue["Group"];
  If[StringQ[groupName],
    groupSpec = iResolve["SearchGroup", groupName];
    If[FailureQ[groupSpec], Return[groupSpec]];
    If[! StringQ[ctxName], ctxName = Lookup[groupSpec, "ReleaseContext", groupName]];
    If[! StringQ[profileName], profileName = groupName]];
  If[! StringQ[ctxName],
    Return[Failure["ReleaseContextRequired", <|
      "MessageTemplate" -> "SourceVaultSearch には \"ReleaseContext\" (または \"Group\") が必須です (fail-closed)。"|>]]];
  ctxSpec = iResolve["ReleaseContext", ctxName];
  If[FailureQ[ctxSpec], Return[ctxSpec]];
  (* native projection index 指定時はそちらを使う (PDFIndex 非依存) *)
  indexId = OptionValue["Index"];
  If[StringQ[indexId],
    Return[With[{nr = iSVSearchIntegrity[iNativeSearch[query, ctxName, indexId, OptionValue["Limit"]], ctxSpec, indexId]},
      If[ListQ[nr], iSVSearchProvServed[nr, ctxName, indexId]]; nr]]];
  collection = OptionValue["Collection"];
  (* profile 指定時は CollectionRoot を解決 (fail-closed) *)
  If[StringQ[profileName],
    profile = iResolve["PDFIndexProfile", profileName];
    If[FailureQ[profile], Return[profile]];
    If[collection === Automatic, collection = Lookup[profile, "CollectionRoot", Automatic]]];
  rawRows = Block[{$legacyNote = False}, SourceVaultPDFIndexLegacySearch[query,
    "Collection" -> collection, "Limit" -> OptionValue["Limit"]]];
  If[FailureQ[rawRows], Return[rawRows]];
  results = Map[
    Function[row, Module[{sr, src, gate},
      sr = SourceVaultPDFIndexLegacyResultToSearchResult[row];
      src = iLegacySourceFromRow[If[StringQ[profileName], profileName, "?"], row];
      gate = SourceVaultEvaluateReleasePolicy[src, ctxName];
      Join[KeyDrop[sr, "LegacyTags"], <|
        (* downstream privacy router needs the assigned PL; raw source/path remains absent. *)
        "PrivacyLevel" -> Lookup[src, "PrivacyLevel", 1.0],
        "ReleaseDecision" -> Lookup[gate, "Decision", "Deny"],
        "RequestTimeGateReevaluated" -> True,
        "PolicyDigestAtRequest" -> Lookup[gate, "PolicyDigest", Missing[]],
        "Why" -> Lookup[gate, "Why", {}]|>]]],
    rawRows];
  (* Permit のみ返す。raw path は元から含まれない。 *)
  With[{permitted = iSVSearchIntegrity[Select[results, Lookup[#, "ReleaseDecision"] === "Permit" &], ctxSpec, profileName]},
    (* Inc2 (03 v0.4 §6.2 供給点): 文脈へ渡した結果を ServedToContext (Role Context) として記録。失敗しても検索は返す *)
    If[ListQ[permitted], iSVSearchProvServed[permitted, ctxName, profileName]];
    iNotePDFRows[permitted, "PrivacyLevel"];
    permitted]
];

(* 03 v0.4 §9.2 (2026-11-10 Inc3): 検索フィルタ。候補選択の直後、供給点の記録の前。Purpose は ReleaseContext の "Purpose" (無ければ主体から:
   Model / MCP は RAG に固定)。隔離中・派生物の Unknown を自動の利用から除く。フィルタが使えず fail-closed のときは Failure を返す。
   SourceVault_integrity.wl 未ロードならそのまま返す。 *)
iSVSearchIntegrity[results_, ctxSpec_, profile_] := If[ListQ[results] && results =!= {} && Length[DownValues[SourceVault`SourceVaultIntegrityRetrievalFilter]] > 0,
  Quiet @ Check[SourceVault`SourceVaultIntegrityRetrievalFilter[results,
    "Purpose" -> Lookup[If[AssociationQ[ctxSpec], ctxSpec, <||>], "Purpose", Automatic], "SupplyPoint" -> "SourceVaultSearch",
    "KeyFunction" -> Function[r, Module[{cit = Lookup[r, "Citation", <||>], docId},
      If[! AssociationQ[cit], cit = <||>];
      docId = ToString @ Lookup[cit, "DocId", Lookup[r, "DocId", ""]];
      <|"LogicalRefs" -> If[docId =!= "", {"pdfindex:" <> ToString[profile] <> ":" <> docId}, {}]|>]]], results],
  results];

(* 03 v0.4 §6.2 (2026-11-10 第 4 週 Inc2): 供給点の記録。渡した snippet が内容 (BlobId)、資料は Citation の DocId / ObjectURI で LogicalRef。
   SourceVault_provenance.wl 未ロードなら何もしない。どの主体からも記録する (記録点は認可の対象外、表 11.1)。 *)
iSVSearchProvServed[results_List, ctxName_, profile_] := Quiet @ Check[
  If[Length[DownValues[SourceVault`SourceVaultProvServed]] > 0 && results =!= {},
    SourceVault`SourceVaultProvServed[
      Function[r, Module[{cit = Lookup[r, "Citation", <||>], docId, uri, snippet},
        If[! AssociationQ[cit], cit = <||>];
        docId = ToString @ Lookup[cit, "DocId", Lookup[r, "DocId", ""]];
        uri = SelectFirst[{Lookup[r, "ObjectURI", None], Lookup[r, "URI", None], Lookup[r, "SourceId", None], Lookup[r, "SourceVaultObjectId", None]},
          StringQ[#] && # =!= "" &, None];
        snippet = SelectFirst[{Lookup[r, "Snippet", None], Lookup[r, "Text", None], Lookup[r, "Summary", None]}, StringQ[#] && # =!= "" &, None];
        Join[<|"Kind" -> "PrimarySource",
          "LogicalRef" -> If[StringQ[uri], uri, If[docId =!= "", "pdfindex:" <> ToString[profile] <> ":" <> docId, Null]],
          "Refs" -> DeleteCases[<|"DocId" -> If[docId =!= "", docId, Null], "ChunkId" -> Lookup[r, "ChunkId", Null], "EvidenceRef" -> Lookup[r, "EvidenceRef", Null],
            "ResultId" -> Lookup[r, "ResultId", Null]|>, Null],
          "PrivacyLevel" -> Lookup[r, "PrivacyLevel", Automatic],
          "Context" -> <|"ReleaseContext" -> ToString[ctxName], "Page" -> ToString @ Lookup[cit, "Page", ""]|>|>,
          If[StringQ[snippet], <|"Content" -> snippet, "ContentKind" -> "Text"|>, <|"ClaimedContentHash" -> ""|>]]]] /@ Select[results, AssociationQ[#] && Lookup[#, "IntegrityPurpose", ""] =!= "AuditView" && Lookup[#, "IntegrityUsability", ""] =!= "Quarantined" &],
      "SupplyPoint" -> "SourceVaultSearch", "Role" -> "Context", "Channel" -> "Search"]], Null];
iSVSearchProvServed[___] := Null;

Options[SourceVaultPreviewPDFIndexMigration] = {"SampleResults" -> {}, "ReleaseContext" -> None};
SourceVaultPreviewPDFIndexMigration[profile_String, OptionsPattern[]] := Module[
  {rows, ctxName, ctx},
  rows = OptionValue["SampleResults"];
  ctxName = OptionValue["ReleaseContext"];
  If[! StringQ[ctxName],
    ctxName = Lookup[Lookup[$pdfMigrationRules, profile, <||>], "DefaultReleaseContextRef", None]];
  Map[Function[row, Module[{src, gate},
      src = iLegacySourceFromRow[profile, row];
      gate = If[StringQ[ctxName], SourceVaultEvaluateReleasePolicy[src, ctxName],
        <|"Decision" -> "NoContext"|>];
      <|"Title" -> Lookup[row, "docTitle", ""], "AssignedSource" -> src,
        "Decision" -> Lookup[gate, "Decision"], "Why" -> Lookup[gate, "Why", {}]|>]],
    rows]
];

SourceVaultPDFIndexMigrationReport[profile_String, opts___] := Module[{rule},
  rule = Lookup[$pdfMigrationRules, profile, Missing[]];
  If[! AssociationQ[rule],
    <|"Status" -> "NoRule", "Profile" -> profile,
      "Note" -> "rule 未登録: projection は空 (fail-closed)。"|>,
    <|"Status" -> "OK", "Profile" -> profile, "Rule" -> rule,
      "RequireHumanReviewed" -> Lookup[rule, "RequireHumanReviewed", True]|>]
];

(* ============================================================
   §6.3, §7.6 native projection index (PDFIndex 非依存。Phase 5)
   build 時に release gate を適用し Permit のみ収録。検索時は request-time
   gate 再評価 + revocation 照合 (§6.3.1) を行う。keyword + 日本語 bigram スコア
   (embedding backend 依存を避ける)。
   ============================================================ *)

If[! AssociationQ[$loadedProjections], $loadedProjections = <||>];

(* tokenize: 空白/句読点で分割。日本語単一トークンは bigram で補う *)
iTokenize[q_String] := DeleteCases[
  StringSplit[q, RegularExpression["[\\s\\p{P}\\p{Z}]+"]], ""];
iBigrams[s_String] := If[StringLength[s] < 2, {s},
  StringJoin /@ Partition[Characters[s], 2, 1]];
iKeywordScore[normText_String, q_String] := Module[{toks = iTokenize[q], bg, whole},
  bg = iBigrams[StringReplace[q, RegularExpression["[\\s\\p{P}\\p{Z}]+"] -> ""]];
  whole = If[StringLength[q] > 0 && StringContainsQ[normText, q], 3.0, 0.];
  whole + 1.0 * Total[Boole[StringContainsQ[normText, #]] & /@ toks] +
    0.25 * If[bg === {}, 0, Total[Boole[StringContainsQ[normText, #]] & /@ bg]]];

(* KWIC snippet *)
iSnippet[text_String, q_String, maxLen_: 160] := Module[{toks = iTokenize[q], pos, start},
  pos = SelectFirst[StringPosition[text, #] & /@ Prepend[toks, q], # =!= {} &, {}];
  If[pos === {}, StringTake[text, UpTo[maxLen]],
    start = Max[1, pos[[1, 1]] - 40];
    StringTake[text, {start, Min[StringLength[text], start + maxLen]}]]];

(* 2026-12-30: 作り直し・やり直しのための比較。作成時刻も digest に入るので、内容が同じでも秒が変われば別の記録になり、
   create-only の alias では NameCollision になる。同じ alias の先にある記録と時刻 (key) だけが違うなら、その時刻を引き継いだ記録を返す
   (保存は同じ Ref の「既にある」になる)。違う・読めないときは rec のまま。比べるのは digest (読み戻した連想は JSON を通って形が変わる)。 *)
iSameAsAliased[class_String, alias_String, rec_Association, key_String] := Module[{old, again},
  old = Quiet @ SourceVault`SourceVaultLoadImmutableSnapshot[class <> "/" <> alias];
  If[! AssociationQ[old] || ! StringQ[Lookup[old, key, None]], Return[rec]];
  again = Join[rec, <|key -> old[key]|>];
  If[Quiet[SourceVault`SourceVaultSnapshotDigest[again]] === Lookup[old, "Digest", None], again, rec]];
iSameAsAliased[_, _, rec_, _] := rec;   (* alias が文字列でない (alias なしで保存される) とき *)

(* 2026-12-30: SourceVaultBuildPurposeIndex だけが Block で True にする。既定では projection の build は毎回新しい記録になる。 *)
$iProjReuseIdentical = False;

Options[SourceVaultBuildProjectionIndex] = {"Chunks" -> None, "IndexId" -> Automatic,
  "IndexKind" -> "KeywordBigram", "EntityDictionary" -> None, "Overwrite" -> False};
SourceVaultBuildProjectionIndex[contextName_String, OptionsPattern[]] := Module[
  {ctx, chunks, permitted, excluded, indexId, indexKind, lexStats, rec, saved},
  ctx = iResolve["ReleaseContext", contextName];
  If[FailureQ[ctx], Return[ctx]];
  chunks = OptionValue["Chunks"];
  If[! ListQ[chunks],
    Return[Failure["ChunksRequired", <|
      "MessageTemplate" -> "BuildProjectionIndex には \"Chunks\" (§7.2 chunk のリスト) が必須です。"|>]]];
  indexKind = OptionValue["IndexKind"];
  (* build-time gate: Permit のみ収録 (§6.3) *)
  permitted = Select[chunks,
    Lookup[SourceVaultEvaluateReleasePolicy[#, contextName], "Decision"] === "Permit" &];
  excluded = Length[chunks] - Length[permitted];
  indexId = OptionValue["IndexId"] /. Automatic -> (contextName <> "-proj");
  rec = <|"ObjectClass" -> "SourceVaultProjectionIndex", "IndexId" -> indexId,
    "ReleaseContextRef" -> contextName, "PolicyDigest" -> SourceVault`SourceVaultSnapshotDigest[ctx],
    "Chunks" -> permitted, "ChunkCount" -> Length[permitted], "ExcludedCount" -> excluded,
    "IndexKind" -> indexKind, "BuiltAtUTC" -> DateString[Now, "ISODateTime"]|>;
  (* KeywordBM25V1: BM25 LexicalStats を build して格納 (§5.1)。entity dict 任意 (§4.1.1) *)
  If[indexKind === "KeywordBM25V1",
    lexStats = SourceVault`SourceVaultBuildLexicalStats[permitted,
      "EntityDictionary" -> OptionValue["EntityDictionary"]];
    rec = Append[rec, "LexicalStats" -> lexStats]];
  (* DenseV1: 各 chunk を embedding して格納 (dense arm)。query 側は index の provider で埋める。
     anisotropy 対策: corpus 平均を引いて再正規化 (mean-centering) してから格納。共通成分を除き
     弁別成分で cosine する。DenseMean を保存し query 側も同じ平均で center する。 *)
  If[indexKind === "DenseV1",
    Module[{vecs = SourceVaultEmbedTexts[iSVDenseChunkText /@ permitted], mean},
      If[FailureQ[vecs], Return[vecs]];
      mean = If[vecs === {}, {}, Mean[vecs]];
      rec = Join[rec, <|"DenseVectors" -> (iSVCenterNormalize[#, mean] & /@ vecs),
        "DenseMean" -> mean, "DenseDim" -> If[vecs === {}, 0, Length[First[vecs]]],
        "EmbeddingProvider" -> $svEmbeddingProvider|>]]];
  (* 2026-12-30: 目的別索引からの build だけ、同じ id・同じ内容なら前の記録をそのまま使う *)
  If[TrueQ[$iProjReuseIdentical] && ! TrueQ[OptionValue["Overwrite"]],
    rec = iSameAsAliased["SourceVaultProjectionIndex", indexId, rec, "BuiltAtUTC"]];
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultProjectionIndex", rec,
    "Alias" -> indexId, "AliasOverwrite" -> TrueQ[OptionValue["Overwrite"]]];
  If[FailureQ[saved], Return[saved]];
  (* Overwrite 再 build 時は memory cache の旧 rec を捨てて次回検索で再ロードさせる *)
  If[TrueQ[OptionValue["Overwrite"]], $loadedProjections = KeyDrop[$loadedProjections, indexId]];
  <|"Status" -> "OK", "IndexId" -> indexId, "Ref" -> Lookup[saved, "Ref"],
    "ChunkCount" -> Length[permitted], "ExcludedCount" -> excluded, "IndexKind" -> indexKind|>
];

SourceVaultLoadSearchIndex[indexIdOrRef_String, opts___] := Module[{rec, id},
  rec = If[StringMatchQ[indexIdOrRef, "snapshot:" ~~ __],
    SourceVault`SourceVaultLoadImmutableSnapshot[indexIdOrRef],
    SourceVault`SourceVaultLoadImmutableSnapshot["SourceVaultProjectionIndex/" <> indexIdOrRef]];
  If[FailureQ[rec], Return[rec]];
  id = Lookup[rec, "IndexId", indexIdOrRef];
  $loadedProjections[id] = rec;
  <|"Status" -> "Loaded", "IndexId" -> id, "ChunkCount" -> Lookup[rec, "ChunkCount"],
    "ReleaseContextRef" -> Lookup[rec, "ReleaseContextRef"]|>
];

SourceVaultUnloadSearchIndex[indexId_String, opts___] :=
  ($loadedProjections = KeyDrop[$loadedProjections, indexId]; <|"Status" -> "Unloaded", "IndexId" -> indexId|>);

SourceVaultReloadSearchIndex[indexId_String, opts___] :=
  (SourceVaultUnloadSearchIndex[indexId]; SourceVaultLoadSearchIndex[indexId]);

SourceVaultListSearchIndexes[opts___] := Keys[$loadedProjections];

SourceVaultSearchIndexStatus[indexId_String, opts___] := Module[{rec = Lookup[$loadedProjections, indexId, Missing[]]},
  If[! AssociationQ[rec],
    <|"IndexId" -> indexId, "Loaded" -> False|>,
    <|"IndexId" -> indexId, "Loaded" -> True, "ChunkCount" -> Lookup[rec, "ChunkCount"],
      "ReleaseContextRef" -> Lookup[rec, "ReleaseContextRef"], "IndexKind" -> Lookup[rec, "IndexKind"]|>]
];

(* ============================================================
   §6.1/6.2  Mining primer index (summary 由来の低コスト探索)
   BuildProjectionIndex と同型だが item は summary レベル。BM25(summary/title/tags/authors)
   + bounded MiningBoost + EffectiveImportance*weight - StalePrimerPenalty。EvidenceKind=SummaryPrimer。
   ============================================================ *)

If[! AssociationQ[$loadedPrimers], $loadedPrimers = <||>];

Options[SourceVaultBuildPrimerIndex] = {"Items" -> None, "PrimerId" -> Automatic, "Overwrite" -> False};
SourceVaultBuildPrimerIndex[contextName_String, OptionsPattern[]] := Module[
  {ctx, items, permitted, excluded, primerId, chunks, lexStats, rec, saved},
  ctx = iResolve["ReleaseContext", contextName];
  If[FailureQ[ctx], Return[ctx]];
  items = OptionValue["Items"];
  If[! ListQ[items],
    Return[Failure["ItemsRequired", <|
      "MessageTemplate" -> "SourceVaultBuildPrimerIndex には \"Items\" (§6.1 primer item のリスト) が必須です。"|>]]];
  permitted = Select[items,
    Lookup[SourceVaultEvaluateReleasePolicy[#, contextName], "Decision"] === "Permit" &];
  excluded = Length[items] - Length[permitted];
  primerId = OptionValue["PrimerId"] /. Automatic -> (contextName <> "-primer");
  (* summary fields を lexical chunk に写像 (title/summary/tags/author) *)
  chunks = Map[Function[it,
    <|"ChunkId" -> Lookup[it, "SourceVaultObjectId", Lookup[it, "ObjectURI", CreateUUID[]]],
      "SearchFields" -> <|"title" -> Lookup[it, "Title", ""], "summary" -> Lookup[it, "Summary", ""],
        "tags" -> Lookup[it, "Tags", {}], "author" -> Lookup[it, "Authors", {}]|>|>], permitted];
  lexStats = SourceVault`SourceVaultBuildLexicalStats[chunks];
  rec = <|"ObjectClass" -> "SourceVaultPrimerIndex", "PrimerId" -> primerId,
    "ReleaseContextRef" -> contextName, "PolicyDigest" -> SourceVault`SourceVaultSnapshotDigest[ctx],
    "Items" -> permitted, "ItemCount" -> Length[permitted], "ExcludedCount" -> excluded,
    "LexicalStats" -> lexStats, "BuiltAtUTC" -> DateString[Now, "ISODateTime"]|>;
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultPrimerIndex", rec, "Alias" -> primerId,
    "AliasOverwrite" -> TrueQ[OptionValue["Overwrite"]]];
  If[FailureQ[saved], Return[saved]];
  If[TrueQ[OptionValue["Overwrite"]], $loadedPrimers = KeyDrop[$loadedPrimers, primerId]];
  <|"Status" -> "OK", "PrimerId" -> primerId, "Ref" -> Lookup[saved, "Ref"],
    "ItemCount" -> Length[permitted], "ExcludedCount" -> excluded|>
];

SourceVaultLoadPrimerIndex[primerIdOrRef_String, opts___] := Module[{rec, id},
  rec = If[StringMatchQ[primerIdOrRef, "snapshot:" ~~ __],
    SourceVault`SourceVaultLoadImmutableSnapshot[primerIdOrRef],
    SourceVault`SourceVaultLoadImmutableSnapshot["SourceVaultPrimerIndex/" <> primerIdOrRef]];
  If[FailureQ[rec], Return[rec]];
  id = Lookup[rec, "PrimerId", primerIdOrRef];
  $loadedPrimers[id] = rec;
  <|"Status" -> "Loaded", "PrimerId" -> id, "ItemCount" -> Lookup[rec, "ItemCount"]|>
];

Options[SourceVaultPrimerSearch] = {"ReleaseContext" -> None, "PrimerIndex" -> Automatic, "Limit" -> 20,
  "UseSummaries" -> True, "UseMining" -> True, "MaxBoost" -> 0.2, "ImportanceWeight" -> 0.1,
  "StalePrimerPenalty" -> 0.15};
SourceVaultPrimerSearch[query_String, OptionsPattern[]] := Module[
  {rc = OptionValue["ReleaseContext"], primerId, rec, revSet, ranked, itemsById,
   maxBoost = OptionValue["MaxBoost"], impW = OptionValue["ImportanceWeight"],
   stalePen = OptionValue["StalePrimerPenalty"], useMining = TrueQ[OptionValue["UseMining"]],
   useSummaries = TrueQ[OptionValue["UseSummaries"]], lim = OptionValue["Limit"], results},
  If[! StringQ[rc],
    Return[Failure["ReleaseContextRequired", <|
      "MessageTemplate" -> "SourceVaultPrimerSearch には \"ReleaseContext\" が必須です (fail-closed)。"|>]]];
  primerId = OptionValue["PrimerIndex"] /. Automatic -> (rc <> "-primer");
  rec = Lookup[$loadedPrimers, primerId, Missing[]];
  If[! AssociationQ[rec],
    Module[{ld = SourceVaultLoadPrimerIndex[primerId]},
      If[FailureQ[ld], Return[Failure["PrimerNotLoaded", <|"PrimerId" -> primerId|>]]];
      rec = Lookup[$loadedPrimers, primerId]]];
  revSet = SourceVaultBuildRevocationSet[];
  ranked = SourceVault`SourceVaultLexicalRank[query, Lookup[rec, "LexicalStats"],
    "Limit" -> 2 lim, "Breakdown" -> False];
  itemsById = Association[
    (Lookup[#, "SourceVaultObjectId", Lookup[#, "ObjectURI", ""]] -> #) & /@ Lookup[rec, "Items", {}]];
  results = Map[Function[r,
    Module[{it = Lookup[itemsById, r["ChunkId"], <||>], bm25 = r["Score"],
       imp, fresh, mining, impTerm, penalty, objId, revoked, gate, score},
      imp = Lookup[Lookup[it, "Signals", <||>], "EffectiveImportance", 0.];
      fresh = Lookup[it, "Freshness", "Fresh"];
      mining = If[useMining, Min[maxBoost, maxBoost*imp], 0.];
      impTerm = impW*imp;
      penalty = If[fresh === "StalePrimer", stalePen, 0.];
      score = bm25 + mining + impTerm - penalty;
      objId = Lookup[it, "SourceVaultObjectId", Missing[]];
      revoked = StringQ[objId] && KeyExistsQ[revSet, objId];
      gate = SourceVaultEvaluateReleasePolicy[it, rc];
      <|"ResultId" -> "primer:" <> CreateUUID[], "SourceVaultObjectId" -> objId,
        "ObjectURI" -> Lookup[it, "ObjectURI", Missing[]], "Title" -> Lookup[it, "Title", ""],
        "Summary" -> If[useSummaries, Lookup[it, "Summary", ""], Missing["Hidden"]],
        "Score" -> score, "BM25" -> bm25, "MiningBoost" -> mining, "ImportanceTerm" -> impTerm,
        "FreshnessPenalty" -> penalty, "Freshness" -> fresh, "EvidenceKind" -> "SummaryPrimer",
        "ReleaseDecision" -> If[revoked, "Deny", Lookup[gate, "Decision", "Deny"]], "Revoked" -> revoked,
        "RequestTimeGateReevaluated" -> True,
        "Why" -> If[revoked, Append[Lookup[gate, "Why", {}], "ObjectRevoked"], Lookup[gate, "Why", {}]]|>]],
    ranked];
  results = Select[results, #["ReleaseDecision"] === "Permit" &];
  Take[ReverseSortBy[results, #["Score"] &], UpTo[lim]]
];

(* scorer (IndexKind 別)。返り値は {<|"Chunk"->ch,"Score"->_,("Breakdown"->_)|>...} *)
iScoreKeywordBigram[query_String, rec_Association, limit_] := Module[{chunks, scored},
  chunks = Lookup[rec, "Chunks", {}];
  scored = Map[Function[ch,
    <|"Chunk" -> ch, "Score" -> iKeywordScore[
      Lookup[ch, "NormalizedText", Lookup[ch, "Text", ""]], query]|>], chunks];
  scored = Select[scored, Lookup[#, "Score"] > 0 &];
  Take[ReverseSortBy[scored, Lookup[#, "Score"] &], UpTo[limit]]];

(* BM25: index 時に格納した LexicalStats を SourceVaultLexicalRank で採点し chunk に対応付け *)
iScoreBM25V1[query_String, rec_Association, limit_] := Module[{stats, ranked, chunkById},
  stats = Lookup[rec, "LexicalStats", Missing[]];
  If[! AssociationQ[stats], Return[{}]];
  ranked = SourceVault`SourceVaultLexicalRank[query, stats, "Limit" -> limit, "Breakdown" -> True];
  chunkById = Association[(Lookup[#, "ChunkId"] -> #) & /@ Lookup[rec, "Chunks", {}]];
  Map[Function[r, <|"Chunk" -> Lookup[chunkById, r["ChunkId"], <||>],
     "Score" -> r["Score"], "Breakdown" -> Lookup[r, "Breakdown", Missing[]]|>], ranked]];

(* 共有: request-time gate 再評価 + revocation 照合 (§6.3.1) → Permit かつ非 revoked のみ。
   raw path は元から持ち込まない。RetrievalKind / ScoreBreakdown は追加キー (§1.3 後方互換)。 *)
iGateBuildResults[top_List, ctxName_String, revSet_Association, query_String, retrievalKind_String] :=
  Select[
    Map[Function[sc, Module[{ch = Lookup[sc, "Chunk"], gate, objId, revoked, sr},
      gate = SourceVaultEvaluateReleasePolicy[ch, ctxName];
      objId = Lookup[ch, "SourceVaultObjectId", Missing[]];
      revoked = StringQ[objId] && KeyExistsQ[revSet, objId];
      sr = <|"ResultId" -> "res:" <> CreateUUID[],
        "ChunkId" -> Lookup[ch, "ChunkId", "?"],
        "Score" -> Lookup[sc, "Score"],
        "RetrievalKind" -> retrievalKind,
        "Snippet" -> iSnippet[Lookup[ch, "NormalizedText", Lookup[ch, "Text", ""]], query],
        "EvidenceRef" -> "evid:" <> ToString @ Lookup[ch, "ChunkId", "?"],
        "Citation" -> <|"Title" -> Lookup[Lookup[ch, "SourceRef", <||>], "Title",
            Lookup[ch, "SourceVaultObjectId", ""]], "Page" -> Lookup[ch, "Page", Missing["Unknown"]]|>,
        "SourceVaultObjectId" -> objId,
        (* 2026-11-10 (03 v0.4 Inc2): legacy 経路と同じく割り当て済みの PL を結果に持たせる (供給点の記録と下流の privacy router が読む) *)
        "PrivacyLevel" -> Lookup[ch, "PrivacyLevel", 1.0],
        "ReleaseDecision" -> If[revoked, "Deny", Lookup[gate, "Decision", "Deny"]],
        "Revoked" -> revoked,
        "RequestTimeGateReevaluated" -> True,
        "PolicyDigestAtRequest" -> Lookup[gate, "PolicyDigest", Missing[]],
        "Why" -> If[revoked, Append[Lookup[gate, "Why", {}], "ObjectRevoked"], Lookup[gate, "Why", {}]]|>;
      If[! MissingQ[Lookup[sc, "Breakdown", Missing[]]], sr = Append[sr, "ScoreBreakdown" -> sc["Breakdown"]]];
      sr]], top],
    Lookup[#, "ReleaseDecision"] === "Permit" &];

(* native 検索: IndexKind で dispatch → scorer → 共有 gate/revocation → Permit のみ *)
iNativeSearch[query_String, ctxName_String, indexId_String, limit_] := Module[
  {rec, revSet, kind, top},
  rec = Lookup[$loadedProjections, indexId, Missing[]];
  If[! AssociationQ[rec],
    Module[{ld = SourceVaultLoadSearchIndex[indexId]},
      If[FailureQ[ld], Return[Failure["IndexNotLoaded", <|"IndexId" -> indexId|>]]];
      rec = Lookup[$loadedProjections, indexId]]];
  revSet = Lookup[SourceVault`SourceVaultBuildRevocationSet[], "HotRevocationSet", <||>];
  kind = Lookup[rec, "IndexKind", "KeywordBigram"];
  top = Switch[kind,
    "KeywordBigram", iScoreKeywordBigram[query, rec, limit],
    "KeywordBM25V1", iScoreBM25V1[query, rec, limit],
    "DenseV1", iScoreDenseV1[query, rec, limit],
    _, Return[Failure["UnsupportedIndexKind", <|"IndexId" -> indexId, "IndexKind" -> kind|>]]];
  iGateBuildResults[top, ctxName, revSet, query,
    Switch[kind, "KeywordBM25V1", "KeywordBM25", "DenseV1", "DenseEmbedding", _, "KeywordBigram"]]
];

(* ============================================================
   Dense / hybrid retrieval — embedding arm ＋ RRF 融合
   lexical(BM25)は精度の主軸、dense は表記に依らない意味的 recall を足す。両者を
   Reciprocal Rank Fusion で混ぜる。embedder は injectable (既定=決定的 hashing、
   実測は NetModel/LM Studio 等を register して差し替え)。dense/hybrid go/no-go の土台。
   ============================================================ *)
If[! ValueQ[$SourceVaultEmbeddingDim], $SourceVaultEmbeddingDim = 256];
If[! AssociationQ[$svEmbeddingProviders], $svEmbeddingProviders = <||>];
If[! StringQ[$svEmbeddingProvider], $svEmbeddingProvider = "HashingNGramV1"];

(* 既定 embedder: 正規化テキストの char 2/3-gram を hashing trick で D 次元へ、L2 正規化。
   モデル不要・再現的で配線検証向け (cosine ≒ n-gram 重なり)。意味的 embedder ではない。 *)
iSVDenseNormalize[s_String] := ToLowerCase@StringTrim@StringReplace[s, RegularExpression["\\s+"] -> " "];
iSVDenseNGrams[s_String] := Module[{cs = Characters[iSVDenseNormalize[s]], n},
  n = Length[cs];
  Join[If[n >= 2, StringJoin /@ Partition[cs, 2, 1], {}],
       If[n >= 3, StringJoin /@ Partition[cs, 3, 1], If[n >= 1, cs, {}]]]];
iSVHashEmbedOne[text_String, dim_Integer] := Module[{v = ConstantArray[0., dim], norm},
  Do[With[{h = Mod[Hash[g, "MD5"], dim] + 1}, v[[h]] = v[[h]] + 1.], {g, iSVDenseNGrams[text]}];
  norm = Sqrt[v . v];
  If[norm > 0, v/norm, v]];
iSVHashEmbed[texts_List] := iSVHashEmbedOne[If[StringQ[#], #, ""], $SourceVaultEmbeddingDim] & /@ texts;
$svEmbeddingProviders["HashingNGramV1"] = iSVHashEmbed;

SourceVaultRegisterEmbeddingProvider[name_String, fn_] :=
  ($svEmbeddingProviders[name] = fn; <|"Status" -> "OK", "Provider" -> name|>);
SourceVaultListEmbeddingProviders[] := Keys[$svEmbeddingProviders];
SourceVaultEmbeddingProvider[] := $svEmbeddingProvider;
SourceVaultSetEmbeddingProvider[name_String] := If[KeyExistsQ[$svEmbeddingProviders, name],
  ($svEmbeddingProvider = name; <|"Status" -> "OK", "Provider" -> name|>),
  Failure["UnknownEmbeddingProvider", <|"MessageTemplate" -> "未登録 provider: " <> name|>]];
SourceVaultEmbedTexts[texts_List] := iSVEmbedWith[$svEmbeddingProvider, texts];
iSVEmbedWith[provider_String, texts_List] := Module[{fn = Lookup[$svEmbeddingProviders, provider, Missing[]]},
  If[MissingQ[fn], Failure["NoEmbeddingProvider", <|"MessageTemplate" -> "未登録 provider: " <> provider|>],
    Quiet@Check[fn[texts], Failure["EmbeddingFailed", <|"Provider" -> provider|>]]]];

(* 埋め込みモデル/エンドポイントの単一大域変数 (PDFIndex 等と共有。$ClaudeModel と同様に
   ユーザーが設定可)。Global` context ゆえパッケージ間で結合なしに共有できる。 *)
If[! StringQ[Global`$embeddingModel], Global`$embeddingModel = "text-embedding-baai-bge-m3-568m"];
If[! StringQ[Global`$embeddingEndpoint], Global`$embeddingEndpoint = "http://localhost:1234/v1/embeddings"];

(* OpenAI 互換 /v1/embeddings を叩く正準 HTTP embedder。**body は ExportByteArray で UTF-8 バイト化**
   (ExportString[_,"RawJSON"] の byte-string を文字列 body にすると二重エンコードで日本語が壊れる)。 *)
iSVBaseURL[url_String] := StringReplace[url, RegularExpression["(https?://[^/]+).*"] -> "$1"];  (* path 除去 *)
(* Automatic: LM Studio 等のトークンを **ベース URL** で NBGetLocalLLMAPIKey 解決 (FE のみ・NBAccess 必要。
   /v1/embeddings のフルパスや localhost↔127.0.0.1 差でキーが外れる典型ミスを内部で吸収)。無ければ None。 *)
iSVHTTPEmbedResolveToken[auth_, url_String] := Which[
  StringQ[auth] && auth =!= "", auth,
  auth === None, None,
  auth === Automatic,
    If[Length[DownValues[NBAccess`NBGetLocalLLMAPIKey]] > 0,
      With[{t = Quiet@Check[NBAccess`NBGetLocalLLMAPIKey["lmstudio", iSVBaseURL[url],
          PrivacySpec -> <|"AccessLevel" -> 1.0|>], $Failed]},
        If[StringQ[t] && t =!= "", t, None]],
      None],
  True, With[{t = Quiet@Check[auth[], None]}, If[StringQ[t] && t =!= "", t, None]]];
iSVHTTPEmbed[url_String, model_String, auth_, norm_, timeout_, texts_List] := Module[
  {tok, headers, body, resp, r, vecs},
  tok = iSVHTTPEmbedResolveToken[auth, url];
  headers = If[StringQ[tok],
    {"Content-Type" -> "application/json", "Authorization" -> "Bearer " <> tok},
    {"Content-Type" -> "application/json"}];
  body = Quiet@Check[ExportByteArray[<|"model" -> model, "input" -> texts|>, "RawJSON"], $Failed];
  If[! ByteArrayQ[body], Return[Failure["EmbedEncodeFailed", <||>]]];
  (* 1H-S boundary gate: 埋め込み text egress の最終境界(capbroker 不在は fail-open) *)
  If[TrueQ[SourceVault`SourceVaultLLMBoundarySelfGateRefusedQ["searchindex:iSVHTTPEmbed",
      <|"Provider" -> "openai-compat-embeddings", "Model" -> model, "Deployment" -> url,
        "Messages" -> texts|>]],
    Return[Failure["LLMBoundaryRefused", <|"Entrypoint" -> "searchindex:iSVHTTPEmbed"|>]]];
  (* URLRead[req, {props..}] は props をキーにした Association を返す (リストではない) *)
  resp = TimeConstrained[
    Quiet@Check[URLRead[HTTPRequest[url, <|"Method" -> "POST", "Headers" -> headers, "Body" -> body|>],
      {"StatusCode", "BodyByteArray"}], $Failed], timeout, $Failed];
  If[! (AssociationQ[resp] && Lookup[resp, "StatusCode"] === 200 && ByteArrayQ[Lookup[resp, "BodyByteArray", Null]]),
    Return[Failure["EmbedHTTPFailed", <|"StatusCode" -> If[AssociationQ[resp], Lookup[resp, "StatusCode", resp], resp]|>]]];
  r = Quiet@Check[Developer`ReadRawJSONString[ByteArrayToString[resp["BodyByteArray"], "UTF-8"]], $Failed];
  If[! AssociationQ[r] || ! KeyExistsQ[r, "data"], Return[Failure["EmbedParseFailed", <||>]]];
  vecs = Lookup[#, "embedding"] & /@ SortBy[Lookup[r, "data", {}], Lookup[#, "index", 0] &];
  If[TrueQ[norm], vecs = (With[{n = Sqrt[# . #]}, If[n > 0, #/n, #]] &) /@ vecs];
  vecs];

Options[SourceVaultRegisterHTTPEmbeddingProvider] = {"URL" -> Automatic, "Model" -> Automatic,
  "AuthToken" -> Automatic, "Normalize" -> False, "SetActive" -> True, "TimeoutSeconds" -> 60};
SourceVaultRegisterHTTPEmbeddingProvider[name_String, OptionsPattern[]] := Module[
  {url, model, auth, norm, timeout, fn},
  url = OptionValue["URL"] /. Automatic :> Global`$embeddingEndpoint;
  model = OptionValue["Model"] /. Automatic :> Global`$embeddingModel;
  If[! StringQ[url] || ! StringQ[model],
    Return[Failure["EmbeddingConfigMissing", <|
      "MessageTemplate" -> "URL/Model が未設定です (Global`$embeddingEndpoint/$embeddingModel)。"|>]]];
  auth = OptionValue["AuthToken"]; norm = TrueQ[OptionValue["Normalize"]]; timeout = OptionValue["TimeoutSeconds"];
  fn = Function[texts, iSVHTTPEmbed[url, model, auth, norm, timeout, texts]];
  SourceVaultRegisterEmbeddingProvider[name, fn];
  If[TrueQ[OptionValue["SetActive"]], SourceVaultSetEmbeddingProvider[name]];
  <|"Status" -> "OK", "Provider" -> name, "URL" -> url, "Model" -> model|>];

(* dense 埋め込み対象テキスト。chunk が "EmbedText"(文字列) を持てばそれを優先
   = dense arm 向けの焦点を絞った表現を呼び出し側が指定できる(短 query との対称性・
   ノイズ除去)。無ければ SearchFields を連結(BM25 と同被覆)。 *)
iSVDenseChunkText[chunk_Association] := Module[{sf = Lookup[chunk, "SearchFields", <||>], et},
  et = Lookup[chunk, "EmbedText", Missing[]];
  If[StringQ[et] && StringLength[et] > 0, Return[et]];
  StringRiffle[Select[{Lookup[sf, "title", ""], Lookup[sf, "summary", ""],
      Lookup[sf, "body", Lookup[chunk, "Text", ""]], Lookup[sf, "topics", ""],
      Lookup[sf, "tags", ""], Lookup[sf, "author", ""]},
    StringQ[#] && StringLength[#] > 0 &], " "]];

(* anisotropy 対策: 平均を引いて (共通成分除去) L2 正規化。mean が空なら正規化のみ *)
iSVCenterNormalize[v_List, mean_] := Module[{c = If[ListQ[mean] && Length[mean] === Length[v], v - mean, v], n},
  n = Sqrt[c . c]; If[n > 0, c/n, c]];

(* dense scorer: query を index の provider で埋め、DenseMean で center → 格納 vector(center 済) と cosine *)
iScoreDenseV1[query_String, rec_Association, limit_] := Module[{chunks, mat, provider, mean, qv, sims, ord},
  chunks = Lookup[rec, "Chunks", {}];
  mat = Lookup[rec, "DenseVectors", {}];
  If[chunks === {} || mat === {} || Length[chunks] =!= Length[mat], Return[{}]];
  provider = Lookup[rec, "EmbeddingProvider", $svEmbeddingProvider];
  mean = Lookup[rec, "DenseMean", {}];
  qv = With[{e = iSVEmbedWith[provider, {query}]},
    If[FailureQ[e] || ! MatchQ[e, {_List}], Return[{}, Module], First[e]]];
  If[! VectorQ[qv, NumericQ] || Length[qv] =!= Length[First[mat]], Return[{}]];
  qv = iSVCenterNormalize[qv, mean];
  sims = (# . qv) & /@ mat;
  ord = Take[Reverse@Ordering[sims], UpTo[limit]];
  Map[Function[i, <|"Chunk" -> chunks[[i]], "Score" -> sims[[i]],
     "Breakdown" -> <|"Embedding" -> sims[[i]]|>|>], Select[ord, sims[[#]] > 0. &]]];

(* RRF 融合: 各 arm の rank(1-based) から score[id] += 1/(k+rank)、代表結果 assoc を保持 *)
iSVRRFFuse[lists_List, k_, limit_Integer] := Module[{contrib = <||>, base = <||>},
  Do[MapIndexed[Function[{res, pos}, Module[{id = Lookup[res, "ChunkId", Missing[]]},
      If[StringQ[id],
        contrib[id] = Lookup[contrib, id, 0.] + 1./(k + pos[[1]]);
        If[! KeyExistsQ[base, id], base[id] = res]]]], lst],
    {lst, lists}];
  Take[ReverseSortBy[
    KeyValueMap[Function[{id, sc}, Join[base[id], <|"FusedScore" -> sc, "RetrievalKind" -> "HybridRRF"|>]], contrib],
    #["FusedScore"] &], UpTo[limit]]];

Options[SourceVaultHybridSearch] = {"ReleaseContext" -> None, "BM25Index" -> None,
  "DenseIndex" -> None, "Limit" -> 20, "RetrievalDepth" -> 50, "RRFConstant" -> 60};
SourceVaultHybridSearch[query_String, OptionsPattern[]] := Module[
  {rc = OptionValue["ReleaseContext"], bi = OptionValue["BM25Index"], di = OptionValue["DenseIndex"],
   lim = OptionValue["Limit"], depth, kk = OptionValue["RRFConstant"], bres, dres},
  If[! StringQ[rc],
    Return[Failure["ReleaseContextRequired", <|
      "MessageTemplate" -> "SourceVaultHybridSearch には \"ReleaseContext\" が必須です。"|>]]];
  depth = Max[lim, OptionValue["RetrievalDepth"]];
  bres = If[StringQ[bi], SourceVaultSearch[query, "ReleaseContext" -> rc, "Index" -> bi, "Limit" -> depth], {}];
  dres = If[StringQ[di], SourceVaultSearch[query, "ReleaseContext" -> rc, "Index" -> di, "Limit" -> depth], {}];
  If[FailureQ[bres], bres = {}]; If[FailureQ[dres], dres = {}];
  iSVRRFFuse[{bres, dres}, kk, lim]];

(* ============================================================
   検索評価 (held-out eval harness): gold query で recall@k / MRR を測る再利用可能関数。
   arm 比較 (BM25 vs dense vs hybrid) や tuning に。純関数 (検索は searchFn に委譲)。
   ============================================================ *)

(* 結果 (assoc list / string list) → ChunkId のランク順リスト *)
iSVEvalResultIds[results_List, lim_] := DeleteMissing @ Take[
  Which[
    results === {}, {},
    StringQ[First[results]], results,
    AssociationQ[First[results]], Lookup[#, "ChunkId", Missing[]] & /@ results,
    True, results],
  UpTo[lim]];
iSVEvalResultIds[_, _] := {};

iSVNormalizeEvalQueries[queries_List] := Map[
  Which[
    MatchQ[#, _Rule], <|"Query" -> First[#], "RelevantIds" -> Flatten[{Last[#]}]|>,
    AssociationQ[#], <|"Query" -> Lookup[#, "Query", ""], "RelevantIds" -> Flatten[{Lookup[#, "RelevantIds", {}]}]|>,
    True, <|"Query" -> ToString[#], "RelevantIds" -> {}|>] &, queries];

Options[SourceVaultEvaluateSearch] = {"K" -> {1, 3, 5, 10}, "Limit" -> 10};
SourceVaultEvaluateSearch[queries_List, searchFn_, OptionsPattern[]] := Module[
  {ks = OptionValue["K"], lim = OptionValue["Limit"], qs, perQ},
  qs = iSVNormalizeEvalQueries[queries];
  perQ = Map[Function[q,
    Module[{query = q["Query"], rel = q["RelevantIds"], retrieved, ranks},
      retrieved = iSVEvalResultIds[searchFn[query], lim];
      ranks = Sort @ DeleteCases[First[FirstPosition[retrieved, #, {0}]] & /@ rel, 0];
      <|"Query" -> query, "NumRelevant" -> Length[rel], "Retrieved" -> retrieved,
        "RecallAtK" -> Association[Function[k,
           k -> If[rel === {}, 0.,
             N[Length[Intersection[Take[retrieved, UpTo[k]], rel]]/Length[rel]]]] /@ ks],
        "ReciprocalRank" -> If[ranks === {}, 0., N[1./First[ranks]]]|>]], qs];
  <|"NumQueries" -> Length[qs],
    "RecallAtK" -> Association[Function[k, k -> N@Mean[(#["RecallAtK"][k]) & /@ perQ]] /@ ks],
    "MRR" -> If[perQ === {}, 0., N@Mean[#["ReciprocalRank"] & /@ perQ]],
    "PerQuery" -> perQ|>];

Options[SourceVaultIndexSearcher] = {"Limit" -> 20};
SourceVaultIndexSearcher[rc_String, indexId_String, OptionsPattern[]] :=
  With[{lim = OptionValue["Limit"]},
    Function[q, SourceVaultSearch[q, "ReleaseContext" -> rc, "Index" -> indexId, "Limit" -> lim]]];

(* ============================================================
   §16 TPO 制約 / 目的別 index / 低遅延 interaction (Phase 7。device 非依存)
   ============================================================ *)

If[! AssociationQ[$tpoProfiles], $tpoProfiles = <||>];

SourceVaultValidateTPOProfile[spec_Association, opts___] := Module[{issues = {}, scope},
  scope = Lookup[spec, "AllowedScope", Missing[]];
  If[! AssociationQ[scope], AppendTo[issues, "AllowedScope missing"],
    If[! ListQ[Lookup[scope, "TopicTags", Missing[]]], AppendTo[issues, "AllowedScope.TopicTags missing"]]];
  <|"Status" -> If[issues === {}, "OK", "Invalid"], "Issues" -> issues|>];

SourceVaultRegisterTPOProfile[tpoId_String, spec_Association, opts___] := Module[{chk, norm},
  chk = SourceVaultValidateTPOProfile[spec];
  If[Lookup[chk, "Status"] =!= "OK", Return[Failure["InvalidTPOProfile", chk]]];
  norm = Join[<|"ObjectClass" -> "SourceVaultTPOProfile", "TPOId" -> tpoId,
    "TopicKeywords" -> <||>, "OutOfScopeKeywords" -> {},
    "ChannelProfile" -> <|"MaxAnswerCharacters" -> 120, "MaxAnswerSentences" -> 2|>,
    "OutOfScopePolicy" -> <||>|>, spec];
  $tpoProfiles[tpoId] = norm;
  <|"Status" -> "OK", "TPOId" -> tpoId|>];
SourceVaultTPOProfile[tpoId_String, opts___] := Lookup[$tpoProfiles, tpoId,
  Failure["UnregisteredTPOProfile", <|"TPOId" -> tpoId|>]];
SourceVaultListTPOProfiles[opts___] := Keys[$tpoProfiles];

(* question に含まれる keyword から topic を判定 (rule + keyword, LLM 非依存) *)
iMatchTopics[question_String, topicKw_Association] :=
  Keys @ Select[topicKw, Function[kws, AnyTrue[kws, StringContainsQ[question, #] &]]];

SourceVaultClassifyQuestionTPO[question_String, tpoId_String, opts___] := Module[
  {tpo, allowed, topicKw, oosKw, matchedOOS, matchedTopics, decision, reason, conf},
  tpo = SourceVaultTPOProfile[tpoId];
  If[FailureQ[tpo], Return[tpo]];
  allowed = Lookup[Lookup[tpo, "AllowedScope", <||>], "TopicTags", {}];
  topicKw = Lookup[tpo, "TopicKeywords", <||>];
  oosKw = Lookup[tpo, "OutOfScopeKeywords", {}];
  matchedOOS = Select[oosKw, StringContainsQ[question, #] &];
  matchedTopics = Intersection[iMatchTopics[question, topicKw], allowed];
  {decision, reason, conf} = Which[
    matchedOOS =!= {}, {"OutOfScope", "OutOfScopeKeyword(" <> StringRiffle[matchedOOS, ","] <> ")", 0.9},
    matchedTopics =!= {}, {"InScope", "TopicMatch", 0.9},
    True, {"NeedsClarification", "NoTopicMatch", 0.5}];
  <|"ObjectClass" -> "SourceVaultQueryScopeDecision", "Decision" -> decision,
    "TPOProfileRef" -> tpoId, "MatchedTopicTags" -> matchedTopics,
    "ReleaseContextRefs" -> Lookup[Lookup[tpo, "AllowedScope", <||>], "ReleaseContextRefs",
      Lookup[tpo, "ReleaseContextRefs", {}]],
    "Reason" -> reason, "Confidence" -> conf|>];
SourceVaultEvaluateTPOGate[question_String, tpoId_String, opts___] :=
  SourceVaultClassifyQuestionTPO[question, tpoId, opts];

(* TPO 制約で chunk を絞って projection index を作る *)
Options[SourceVaultBuildPurposeIndex] = {"Chunks" -> None, "ReleaseContext" -> Automatic};
SourceVaultBuildPurposeIndex[indexId_String, tpoId_String, OptionsPattern[]] := Module[
  {tpo, allowed, rc, chunks, filtered},
  tpo = SourceVaultTPOProfile[tpoId];
  If[FailureQ[tpo], Return[tpo]];
  chunks = OptionValue["Chunks"];
  If[! ListQ[chunks], Return[Failure["ChunksRequired", <|"IndexId" -> indexId|>]]];
  allowed = Lookup[Lookup[tpo, "AllowedScope", <||>], "TopicTags", {}];
  rc = OptionValue["ReleaseContext"] /. Automatic ->
    FirstCase[Lookup[Lookup[tpo, "AllowedScope", <||>], "ReleaseContextRefs",
      Lookup[tpo, "ReleaseContextRefs", {}]], _String, None];
  If[! StringQ[rc], Return[Failure["NoReleaseContextForTPO", <|"TPOId" -> tpoId|>]]];
  (* allowed topic tags と交わる chunk のみ (build-time gate は BuildProjectionIndex が行う) *)
  filtered = Select[chunks, Intersection[Lookup[#, "Tags", {}], allowed] =!= {} &];
  (* 2026-12-30: 同じ内容のやり直しは 1 回目の結果を返す。内容が違えば NameCollision のまま *)
  Block[{$iProjReuseIdentical = True},
    SourceVaultBuildProjectionIndex[rc, "Chunks" -> filtered, "IndexId" -> indexId]]];

(* 回答長制約 (§16.2 ChannelProfile) を適用 *)
iEnforceAnswerLength[text_String, tpo_Association] := Module[{maxC},
  maxC = Lookup[Lookup[tpo, "ChannelProfile", <||>], "MaxAnswerCharacters", 120];
  If[StringLength[text] <= maxC, text, StringTake[text, maxC - 1] <> "\:2026"]];

Options[SourceVaultAnswerForInteraction] = {
  "Index" -> None, "ReleaseContext" -> Automatic, "DeadlineMs" -> 3000};
SourceVaultAnswerForInteraction[question_String, tpoId_String, OptionsPattern[]] := Module[
  {tpo, t0, scope, idx, rc, results, elapsed, deadlineMet, decision, answer, evRefs, wf, fallback},
  t0 = AbsoluteTime[];
  tpo = SourceVaultTPOProfile[tpoId];
  If[FailureQ[tpo], Return[tpo]];
  idx = OptionValue["Index"];
  rc = OptionValue["ReleaseContext"] /. Automatic ->
    FirstCase[Lookup[Lookup[tpo, "AllowedScope", <||>], "ReleaseContextRefs",
      Lookup[tpo, "ReleaseContextRefs", {}]], _String, None];
  fallback = iEnforceAnswerLength["申し訳ありません、その質問にはお答えできません。", tpo];
  scope = SourceVaultClassifyQuestionTPO[question, tpoId];
  decision = "NoAnswer"; answer = fallback; evRefs = {}; wf = "Fallback";
  Which[
    MemberQ[{"OutOfScope", "Blocked"}, Lookup[scope, "Decision"]],
      decision = "Refuse"; wf = "TPOGate";
      answer = iEnforceAnswerLength["その内容についてはお答えできません。", tpo],
    Lookup[scope, "Decision"] === "NeedsClarification",
      decision = "Clarify"; wf = "TPOGate";
      answer = iEnforceAnswerLength["もう少し詳しく教えていただけますか？", tpo],
    Lookup[scope, "Decision"] === "InScope" && StringQ[idx] && StringQ[rc],
      results = SourceVaultSearch[question, "ReleaseContext" -> rc, "Index" -> idx, "Limit" -> 3];
      elapsed = (AbsoluteTime[] - t0) * 1000.;
      If[! FailureQ[results] && Length[results] > 0 &&
          elapsed <= OptionValue["DeadlineMs"],
        decision = "Speak"; wf = "PurposeIndex";
        answer = iEnforceAnswerLength[Lookup[First[results], "Snippet", ""], tpo];
        evRefs = Lookup[#, "EvidenceRef"] & /@ results,
        decision = "NoAnswer"; wf = "Fallback";
        answer = iEnforceAnswerLength["該当する情報が見つかりませんでした。", tpo]],
    True, decision = "NoAnswer"];
  elapsed = (AbsoluteTime[] - t0) * 1000.;
  deadlineMet = elapsed <= OptionValue["DeadlineMs"];
  <|"Decision" -> decision, "AnswerText" -> answer, "EvidenceRefs" -> evRefs,
    "WorkflowUsed" -> wf, "ElapsedMs" -> Round[elapsed], "DeadlineMet" -> deadlineMet,
    "TPOGateDecision" -> scope|>];

(* ============================================================
   §17.4/§17.10/§17.13/§17.14 マルチモーダル event 正規化 / media index
   ============================================================ *)

$rawMediaKinds = {"AudioSegment", "CameraFrame", "ScreenSnapshot", "VRSNSEvent"};
$derivedMediaKinds = {"ASRTranscript", "VisualCaption", "OCR", "SystemSummary", "FAQCandidate", "RedactedTranscript"};

SourceVaultMediaPrivacyDefault[kind_String] := Switch[kind,
  "AudioSegment" | "CameraFrame" | "ScreenSnapshot", 1.0,
  "ASRTranscript", 0.8,
  "UserQuestion", 0.7,
  "SystemSummary" | "ResponseDraft" | "VisualCaption" | "OCR" | "FAQCandidate" | "RedactedTranscript", 0.5,
  _, 1.0];

SourceVaultAppendMultimodalEvent[event_Association, opts___] := Module[{sid, kind, ev},
  sid = Lookup[event, "SessionID", Missing[]];
  kind = Lookup[event, "Kind", Missing[]];
  If[! StringQ[sid] || ! StringQ[kind],
    Return[Failure["BadMultimodalEvent", <|
      "MessageTemplate" -> "MultimodalEvent には SessionID と Kind が必須です。"|>]]];
  ev = Join[<|"EventClass" -> "MultimodalEvent",
    "PrivacyLevel" -> SourceVaultMediaPrivacyDefault[kind]|>, event];
  SourceVault`SourceVaultAppendEvent[ev]];

Options[SourceVaultSessionEvents] = {"Kind" -> All};
SourceVaultSessionEvents[sessionId_String, OptionsPattern[]] := Module[{evs, kind},
  kind = OptionValue["Kind"];
  evs = Select[SourceVault`SourceVaultTransactionLog["Limit" -> All],
    Lookup[#, "EventClass"] === "MultimodalEvent" && Lookup[#, "SessionID"] === sessionId &];
  If[kind =!= All, evs = Select[evs, Lookup[#, "Kind"] === kind &]];
  SortBy[evs, Lookup[#, "CreatedAtUTC", ""] &]];

Options[SourceVaultBuildRealtimeContext] = {
  "TranscriptWindowSeconds" -> 20, "VisualWindowSeconds" -> 5, "MaxFrames" -> 3};
SourceVaultBuildRealtimeContext[sessionId_String, OptionsPattern[]] := Module[
  {evs, transcripts, visuals, question},
  evs = SourceVaultSessionEvents[sessionId];
  transcripts = Select[evs, Lookup[#, "Kind"] === "ASRTranscript" &];
  visuals = Select[evs, MemberQ[{"VisualCaption", "OCR", "CameraFrame", "ScreenSnapshot"}, Lookup[#, "Kind"]] &];
  question = With[{qs = Select[evs, Lookup[#, "Kind"] === "UserQuestion" &]},
    If[qs === {}, Missing["NoQuestion"], Lookup[Last[qs], "Text"]]];
  <|"ObjectClass" -> "SourceVaultObservationEnvelope", "EnvelopeID" -> "obs:" <> CreateUUID[],
    "SessionID" -> sessionId,
    "TranscriptText" -> StringRiffle[Lookup[#, "Text", ""] & /@ Take[transcripts, -Min[Length[transcripts], 8]], " "],
    "TranscriptEvents" -> Lookup[#, "EventID"] & /@ transcripts,
    "VisualEvents" -> Lookup[#, "EventID"] & /@ Take[visuals, -Min[Length[visuals], OptionValue["MaxFrames"]]],
    "UserQuestion" -> question, "CreatedAtUTC" -> DateString[Now, "ISODateTime"]|>];

(* media 由来 (derived) のみを chunk 化し projection index 化。raw media は入れない (§17.13)。 *)
Options[SourceVaultBuildMediaIndex] = {
  "ReleaseContext" -> None, "IndexId" -> Automatic,
  "Modalities" -> {"ASRTranscript", "VisualCaption", "OCR", "SystemSummary"}};
SourceVaultBuildMediaIndex[sessionId_String, OptionsPattern[]] := Module[
  {rc, mods, evs, chunks, indexId},
  rc = OptionValue["ReleaseContext"];
  If[! StringQ[rc], Return[Failure["ReleaseContextRequired", <|"Session" -> sessionId|>]]];
  mods = Intersection[OptionValue["Modalities"], $derivedMediaKinds];  (* raw は除外 *)
  evs = Select[SourceVaultSessionEvents[sessionId], MemberQ[mods, Lookup[#, "Kind"]] &];
  (* MultimodalEvent → chunk schema (§7.2) に変換 *)
  chunks = MapIndexed[Function[{e, i},
    <|"ChunkId" -> "mc-" <> sessionId <> "-" <> ToString[i[[1]]],
      "SourceVaultObjectId" -> Lookup[e, "EventID", "?"],
      "Text" -> Lookup[e, "Text", ""], "NormalizedText" -> Lookup[e, "Text", ""],
      "Page" -> Missing["NotPageBased"],
      "Tags" -> Lookup[e, "ReleaseContextTags", Lookup[e, "Tags", {}]],
      "PrivacyLevel" -> Lookup[e, "PrivacyLevel", SourceVaultMediaPrivacyDefault[Lookup[e, "Kind", ""]]],
      "State" -> Lookup[e, "State", "Published"],
      "SourceRef" -> <|"Title" -> Lookup[e, "Kind", "media"]|>|>], evs];
  indexId = OptionValue["IndexId"] /. Automatic -> (sessionId <> "-media");
  SourceVaultBuildProjectionIndex[rc, "Chunks" -> chunks, "IndexId" -> indexId]];

(* ============================================================
   §16.3 / §16.7 SurveyCorpus / SurveyIngestPlan
   サーベイ結果を IngestPolicy 越し(fail-closed)に取り込み、TPO 目的別 index 用の
   再現可能な corpus として束ねる。すべて core の event + immutable snapshot に乗る。
   ============================================================ *)

iSurveyUTCNow[] := DateString[
  {"Year", "-", "Month", "-", "Day", "T", "Hour", ":", "Minute", ":", "Second", "Z"},
  TimeZone -> 0];
iSurveyPlanAlias[surveyId_, ver_] := "svsurveyplan:" <> surveyId <> ":" <> ver;
iSurveyCorpusAlias[corpusId_, ver_] := "svsurveycorpus:" <> corpusId <> ":" <> ver;

Options[SourceVault`SourceVaultCreateSurveyIngestPlan] = {"SurveyVersion" -> Automatic};
SourceVault`SourceVaultCreateSurveyIngestPlan[surveyId_String, spec_Association, OptionsPattern[]] := Module[
  {ver, rec, saved},
  If[! ListQ[Lookup[spec, "SourceQueries", Missing[]]],
    Return[Failure["SurveyPlanInvalid", <|
      "MessageTemplate" -> "SurveyIngestPlan には SourceQueries (リスト) が必須です。", "SurveyId" -> surveyId|>]]];
  If[! AssociationQ[Lookup[spec, "IngestPolicy", Missing[]]],
    Return[Failure["SurveyPlanInvalid", <|
      "MessageTemplate" -> "SurveyIngestPlan には IngestPolicy (Association) が必須です。", "SurveyId" -> surveyId|>]]];
  ver = OptionValue["SurveyVersion"] /. Automatic -> Lookup[spec, "SurveyVersion", "auto"];
  rec = Join[<|"ObjectClass" -> "SourceVaultSurveyIngestPlan",
    "SurveyId" -> surveyId, "SurveyVersion" -> ver|>, spec];
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultSurveyIngestPlan", rec,
    "Alias" -> iSurveyPlanAlias[surveyId, ver]];
  If[FailureQ[saved], Return[saved]];
  <|"Status" -> "OK", "ObjectRef" -> Lookup[saved, "Ref"], "SnapshotRef" -> Lookup[saved, "Ref"],
    "Digest" -> Lookup[saved, "Digest"], "SurveyId" -> surveyId, "SurveyVersion" -> ver, "Warnings" -> {}|>];

SourceVault`SourceVaultIngestSurveyResult[planRef_String, source_Association, opts___] := Module[
  {plan, policy, prov, rcs, priv, maxPriv, content, blobRef, itemId, ev, review},
  plan = SourceVault`SourceVaultLoadImmutableSnapshot[planRef];
  If[FailureQ[plan], Return[plan]];
  policy = Lookup[plan, "IngestPolicy", <||>];
  prov = Lookup[source, "ProvenanceRef", Missing[]];
  rcs = Lookup[source, "ReleaseContextRefs", {}];
  priv = Lookup[source, "PrivacyLevel", 0.5];
  maxPriv = Lookup[policy, "MaxPrivacyLevel", 1.0];
  If[TrueQ[Lookup[policy, "RequireProvenance", False]] && ! StringQ[prov],
    Return[Failure["ProvenanceRequired", <|
      "MessageTemplate" -> "IngestPolicy.RequireProvenance: ProvenanceRef が必要です (fail-closed)。", "PlanRef" -> planRef|>]]];
  If[TrueQ[Lookup[policy, "RequireReleaseContext", False]] && (! ListQ[rcs] || rcs === {}),
    Return[Failure["ReleaseContextRequired", <|
      "MessageTemplate" -> "IngestPolicy.RequireReleaseContext: ReleaseContextRefs が必要です (fail-closed)。", "PlanRef" -> planRef|>]]];
  If[NumericQ[priv] && NumericQ[maxPriv] && priv > maxPriv,
    Return[Failure["PrivacyLevelExceeded", <|
      "MessageTemplate" -> "PrivacyLevel が IngestPolicy.MaxPrivacyLevel を超過 (fail-closed)。",
      "PrivacyLevel" -> priv, "MaxPrivacyLevel" -> maxPriv|>]]];
  content = Lookup[source, "Content", Missing[]];
  blobRef = Lookup[source, "BlobRef", Missing[]];
  If[(StringQ[content] || ByteArrayQ[content]) && ! StringQ[blobRef],
    blobRef = Lookup[SourceVault`SourceVaultCommitBlob[content], "BlobRef", Missing[]]];
  review = Lookup[source, "ReviewState", Lookup[policy, "DefaultReviewState", "NeedsHumanReview"]];
  itemId = "svitem:" <> CreateUUID[];
  ev = <|"EventClass" -> "SurveyItemIngested", "SurveyId" -> Lookup[plan, "SurveyId"], "PlanRef" -> planRef,
    "ItemId" -> itemId, "BlobRef" -> blobRef, "ProvenanceRef" -> prov, "ReleaseContextRefs" -> rcs,
    "Text" -> If[StringQ[content], content, Missing[]],
    "TopicTags" -> Lookup[source, "TopicTags", {}], "PrivacyLevel" -> priv, "ReviewState" -> review,
    "StalenessClass" -> Lookup[source, "StalenessClass", Missing[]],
    "ValidFrom" -> Lookup[source, "ValidFrom", Missing[]], "ValidUntil" -> Lookup[source, "ValidUntil", Missing[]],
    "Title" -> Lookup[source, "Title", Missing[]]|>;
  SourceVault`SourceVaultAppendEvent[ev];
  <|"Status" -> "OK", "ItemRef" -> itemId, "BlobRef" -> blobRef, "ReviewState" -> review, "Warnings" -> {}|>];

SourceVault`SourceVaultReviewSurveyItem[itemRef_String, decision_String, opts___] := (
  SourceVault`SourceVaultAppendEvent[<|"EventClass" -> "SurveyItemReviewed",
    "ItemId" -> itemRef, "ReviewState" -> decision, "ReviewedAtUTC" -> iSurveyUTCNow[]|>];
  <|"Status" -> "OK", "ItemRef" -> itemRef, "ReviewState" -> decision|>);

SourceVault`SourceVaultMarkSurveyItemStale[itemRef_String, reason_String, opts___] := (
  SourceVault`SourceVaultAppendEvent[<|"EventClass" -> "SurveyItemStale",
    "ItemId" -> itemRef, "Reason" -> reason, "MarkedAtUTC" -> iSurveyUTCNow[]|>];
  <|"Status" -> "OK", "ItemRef" -> itemRef, "Stale" -> True|>);

(* event replay → 現在の survey item 状態 (最新 review を fold, stale フラグ付与) *)
iSurveyItems[surveyId_String] := Module[{evs, ingested, reviews, stales},
  evs = SourceVault`SourceVaultTransactionLog["Limit" -> All];
  ingested = Select[evs, Lookup[#, "EventClass"] === "SurveyItemIngested" && Lookup[#, "SurveyId"] === surveyId &];
  reviews = Select[evs, Lookup[#, "EventClass"] === "SurveyItemReviewed" &];
  stales = Select[evs, Lookup[#, "EventClass"] === "SurveyItemStale" &];
  Map[Function[ev, Module[{id = Lookup[ev, "ItemId"], rvs, rv, st},
    rvs = Select[reviews, Lookup[#, "ItemId"] === id &];
    rv = If[rvs === {}, Missing[], Last[SortBy[rvs, Lookup[#, "CreatedAtUTC", ""] &]]];
    st = AnyTrue[stales, Lookup[#, "ItemId"] === id &];
    <|"ItemId" -> id, "BlobRef" -> Lookup[ev, "BlobRef"], "ProvenanceRef" -> Lookup[ev, "ProvenanceRef"],
      "Text" -> Lookup[ev, "Text"],
      "TopicTags" -> Lookup[ev, "TopicTags", {}], "ReleaseContextRefs" -> Lookup[ev, "ReleaseContextRefs", {}],
      "PrivacyLevel" -> Lookup[ev, "PrivacyLevel"], "Title" -> Lookup[ev, "Title"],
      "StalenessClass" -> Lookup[ev, "StalenessClass"],
      "ValidFrom" -> Lookup[ev, "ValidFrom"], "ValidUntil" -> Lookup[ev, "ValidUntil"],
      "ReviewState" -> If[AssociationQ[rv], Lookup[rv, "ReviewState"], Lookup[ev, "ReviewState", "NeedsHumanReview"]],
      "Stale" -> st|>]], ingested]];

SourceVault`SourceVaultBuildSurveyCorpus[surveyId_String, opts___] := Module[{items},
  items = iSurveyItems[surveyId];
  <|"Status" -> "OK", "ObjectClass" -> "SourceVaultSurveyCorpus", "SurveyId" -> surveyId,
    "Items" -> items, "ItemCount" -> Length[items],
    "Reviewed" -> Count[items, _?(Lookup[#, "ReviewState"] === "HumanReviewed" &)],
    "Stale" -> Count[items, _?(TrueQ[Lookup[#, "Stale"]] &)]|>];

Options[SourceVault`SourceVaultFreezeSurveyCorpus] = {
  "SurveyId" -> Automatic, "Items" -> Automatic, "Version" -> Automatic, "PlanRef" -> None};
SourceVault`SourceVaultFreezeSurveyCorpus[corpusId_String, OptionsPattern[]] := Module[{items, ver, rec, saved, sid},
  items = OptionValue["Items"];
  If[items === Automatic,
    sid = OptionValue["SurveyId"];
    If[! StringQ[sid],
      Return[Failure["SurveyCorpusItemsRequired", <|
        "MessageTemplate" -> "Items または SurveyId が必要です。", "CorpusId" -> corpusId|>]]];
    items = iSurveyItems[sid]];
  ver = OptionValue["Version"] /. Automatic -> "auto";
  rec = <|"ObjectClass" -> "SourceVaultSurveyCorpus", "SurveyCorpusId" -> corpusId, "SurveyCorpusVersion" -> ver,
    "SurveyIngestPlanRef" -> OptionValue["PlanRef"], "Items" -> items, "ItemCount" -> Length[items],
    "FrozenAtUTC" -> iSurveyUTCNow[], "Immutable" -> True|>;
  (* 2026-12-29: 同じ id・同じ版・同じ内容のやり直しは、最初の凍結をそのまま返す。凍結の時刻も digest に入るので、
     同じ alias の先にある記録の時刻を入れて digest が一致すれば、その時刻を引き継ぐ (保存は同じ Ref の「既にある」になる)。
     内容が違う・alias の先が読めないときは今の時刻のまま保存へ進み、alias が既にあれば NameCollision になる。 *)
  rec = iSameAsAliased["SourceVaultSurveyCorpus", iSurveyCorpusAlias[corpusId, ver], rec, "FrozenAtUTC"];
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultSurveyCorpus", rec,
    "Alias" -> iSurveyCorpusAlias[corpusId, ver]];
  If[FailureQ[saved], Return[saved]];
  <|"Status" -> "OK", "ObjectRef" -> Lookup[saved, "Ref"], "SnapshotRef" -> Lookup[saved, "Ref"],
    "Digest" -> Lookup[saved, "Digest"], "ItemCount" -> Length[items], "Warnings" -> {}|>];

SourceVault`SourceVaultSurveyCorpusStatus[corpusId_String, opts___] := Module[{rec, items},
  rec = SourceVault`SourceVaultLoadImmutableSnapshot[corpusId];
  If[AssociationQ[rec] && ! FailureQ[rec] && Lookup[rec, "ObjectClass"] === "SourceVaultSurveyCorpus",
    items = Lookup[rec, "Items", {}];
    <|"Status" -> "OK", "Frozen" -> True, "ItemCount" -> Length[items], "Digest" -> Lookup[rec, "Digest"],
      "Reviewed" -> Count[items, _?(Lookup[#, "ReviewState"] === "HumanReviewed" &)],
      "Stale" -> Count[items, _?(TrueQ[Lookup[#, "Stale"]] &)]|>,
    items = iSurveyItems[corpusId];
    <|"Status" -> "OK", "Frozen" -> False, "ItemCount" -> Length[items],
      "Reviewed" -> Count[items, _?(Lookup[#, "ReviewState"] === "HumanReviewed" &)],
      "Stale" -> Count[items, _?(TrueQ[Lookup[#, "Stale"]] &)]|>]];

(* ============================================================
   §16.4 / §16.7 PurposeIndexSpec / PurposeIndexSnapshot
   SurveyCorpus を選択ソースに TPO/SelectionPolicy で目的別 index を build →
   immutable snapshot。promote/rollback は core pointer。検索は projection index。
   ============================================================ *)

If[! AssociationQ[$purposeIndexSpecs], $purposeIndexSpecs = <||>];
iPISafe[s_String] := StringReplace[s, {":" -> "__", "/" -> "_"}];
iPIActivePointer[indexId_] := "active-purpose-index-" <> iPISafe[indexId];
iPIStagedPointer[indexId_] := "staged-purpose-index-" <> iPISafe[indexId];
(* PointerReplay は未設定でも assoc(Value->Missing) を返すので文字列のみ採用 *)
iPIPointerValue[r_] := Module[{v = If[AssociationQ[r], Lookup[r, "Value"], None]},
  If[StringQ[v], v, None]];
(* 2026-12-30: purpose index の記録 (ref) が指す projection の id。記録が読めない・別の index の記録・id が無いときは None。
   projection の id は版ごとに違うので、使う側は indexId から組み立てず、pointer の先の記録から引く。 *)
iPIProjectionId[indexId_, ref_] := Module[{r},
  If[! StringQ[ref], Return[None]];
  r = Quiet @ SourceVault`SourceVaultLoadImmutableSnapshot[ref];
  If[AssociationQ[r] && Lookup[r, "PurposeIndexId", None] === indexId && StringQ[Lookup[r, "ProjectionIndexId", None]],
    r["ProjectionIndexId"], None]];

SourceVault`SourceVaultCreatePurposeIndexSpec[indexId_String, spec_Association, opts___] := Module[{rec, saved, ver},
  If[! StringQ[Lookup[spec, "TPOProfileRef", Missing[]]],
    Return[Failure["PurposeIndexSpecInvalid", <|
      "MessageTemplate" -> "PurposeIndexSpec には TPOProfileRef が必須です。", "IndexId" -> indexId|>]]];
  If[! AssociationQ[Lookup[spec, "SelectionPolicy", Missing[]]],
    Return[Failure["PurposeIndexSpecInvalid", <|
      "MessageTemplate" -> "PurposeIndexSpec には SelectionPolicy が必須です。", "IndexId" -> indexId|>]]];
  ver = Lookup[spec, "PurposeIndexVersion", "auto"];
  rec = Join[<|"ObjectClass" -> "SourceVaultPurposeIndexSpec",
    "PurposeIndexId" -> indexId, "PurposeIndexVersion" -> ver|>, spec];
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultPurposeIndexSpec", rec,
    "Alias" -> "svpurposeindexspec:" <> indexId <> ":" <> ver];
  If[FailureQ[saved], Return[saved]];
  $purposeIndexSpecs[indexId] = Join[rec, <|"SpecRef" -> Lookup[saved, "Ref"]|>];
  <|"Status" -> "OK", "ObjectRef" -> Lookup[saved, "Ref"], "SnapshotRef" -> Lookup[saved, "Ref"],
    "Digest" -> Lookup[saved, "Digest"], "Warnings" -> {}|>];

SourceVault`SourceVaultListPurposeIndexes[opts___] := Keys[$purposeIndexSpecs];

iSelectCorpusItems[items_List, sel_Association] := Module[{inc, exc, reqRev, maxP},
  inc = Lookup[sel, "IncludeTopicTags", {}];
  exc = Lookup[sel, "ExcludeTopicTags", {}];
  reqRev = Lookup[sel, "RequireReviewState", Missing[]];
  maxP = Lookup[sel, "MaxPrivacyLevel", 1.0];
  Select[items, Function[it,
    (! TrueQ[Lookup[it, "Stale"]]) &&
    (inc === {} || Intersection[Lookup[it, "TopicTags", {}], inc] =!= {}) &&
    (Intersection[Lookup[it, "TopicTags", {}], exc] === {}) &&
    (! StringQ[reqRev] || Lookup[it, "ReviewState"] === reqRev) &&
    (! NumericQ[Lookup[it, "PrivacyLevel"]] || Lookup[it, "PrivacyLevel"] <= maxP)]]];

iItemsToChunks[items_List] := MapIndexed[Function[{it, i},
  <|"ChunkId" -> "pi-" <> ToString[i[[1]]] <> "-" <> StringTake[Lookup[it, "ItemId", "x"] <> "00000000", -8],
    "SourceVaultObjectId" -> Lookup[it, "ItemId", "?"],
    "Text" -> Lookup[it, "Text", ""], "NormalizedText" -> Lookup[it, "Text", ""],
    "Page" -> Missing["NotPageBased"],
    "Tags" -> Join[Lookup[it, "TopicTags", {}], Lookup[it, "ReleaseContextRefs", {}]],
    "PrivacyLevel" -> Lookup[it, "PrivacyLevel", 0.5],
    "State" -> If[Lookup[it, "ReviewState"] === "HumanReviewed", "Published", "Draft"],
    "SourceRef" -> <|"Title" -> Lookup[it, "Title", "survey-item"]|>|>], items];

SourceVault`SourceVaultBuildPurposeIndex[indexId_String, OptionsPattern[]] := Module[
  {spec, corpusRef, corpus, items, sel, selected, chunks, rc, projId, proj, ver, alias, rec, saved},
  spec = Lookup[$purposeIndexSpecs, indexId, Missing[]];
  If[! AssociationQ[spec],
    Return[Failure["PurposeIndexSpecNotFound", <|
      "MessageTemplate" -> "先に CreatePurposeIndexSpec が必要です。", "IndexId" -> indexId|>]]];
  corpusRef = Lookup[spec, "SurveyCorpusRef", Missing[]];
  If[! StringQ[corpusRef], Return[Failure["SurveyCorpusRefRequired", <|"IndexId" -> indexId|>]]];
  corpus = SourceVault`SourceVaultLoadImmutableSnapshot[corpusRef];
  If[FailureQ[corpus], Return[corpus]];
  items = Lookup[corpus, "Items", {}];
  sel = Lookup[spec, "SelectionPolicy", <||>];
  selected = iSelectCorpusItems[items, sel];
  chunks = iItemsToChunks[selected];
  rc = FirstCase[Lookup[spec, "ReleaseContextRefs", {}], _String, None];
  If[! StringQ[rc], Return[Failure["NoReleaseContextForPurposeIndex", <|"IndexId" -> indexId|>]]];
  (* 2026-12-30: projection の id に版を入れる。版を上げれば別の projection になり、promote / rollback で検索の内容が切り替わる。
     同じ版・同じ内容のやり直しは 1 回目と同じ結果を返し、同じ版で内容が違えば NameCollision (§8.2a: 版は alias で create-only)。 *)
  ver = Lookup[spec, "PurposeIndexVersion", "auto"];
  projId = indexId <> "-proj-" <> ToString[ver];
  proj = Block[{$iProjReuseIdentical = True},
    SourceVaultBuildProjectionIndex[rc, "Chunks" -> chunks, "IndexId" -> projId]];
  If[FailureQ[proj], Return[proj]];
  SourceVaultLoadSearchIndex[projId];
  rec = <|"ObjectClass" -> "SourceVaultPurposeIndexSnapshot", "PurposeIndexId" -> indexId,
    "PurposeIndexVersion" -> ver, "PurposeIndexSpecRef" -> Lookup[spec, "SpecRef"],
    "TPOProfileRef" -> Lookup[spec, "TPOProfileRef"], "SurveyCorpusRef" -> corpusRef,
    "ProjectionIndexId" -> projId,
    "IndexSnapshotRefs" -> {Lookup[proj, "Ref", Lookup[proj, "SnapshotRef", projId]]},
    "ItemsSelected" -> Length[selected], "PromotionState" -> "Staged",
    "BuiltAtUTC" -> iSurveyUTCNow[], "Immutable" -> True|>;
  alias = "svpurposeindex:" <> indexId <> ":" <> ver;
  rec = iSameAsAliased["SourceVaultPurposeIndexSnapshot", alias, rec, "BuiltAtUTC"];
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultPurposeIndexSnapshot", rec, "Alias" -> alias];
  If[FailureQ[saved], Return[saved]];
  SourceVault`SourceVaultAtomicUpdatePointer[iPIStagedPointer[indexId], Lookup[saved, "Ref"]];
  <|"Status" -> "OK", "SnapshotRef" -> Lookup[saved, "Ref"], "Digest" -> Lookup[saved, "Digest"],
    "ProjectionIndexId" -> projId, "ItemsSelected" -> Length[selected],
    "PromotionState" -> "Staged", "Warnings" -> {}|>];

SourceVault`SourceVaultPurposeIndexStatus[indexId_String, opts___] := Module[{spec, staged, active},
  spec = Lookup[$purposeIndexSpecs, indexId, Missing[]];
  If[! AssociationQ[spec], Return[<|"Status" -> "NotFound", "IndexId" -> indexId|>]];
  staged = iPIPointerValue[SourceVault`SourceVaultPointerReplay[iPIStagedPointer[indexId]]];
  active = iPIPointerValue[SourceVault`SourceVaultPointerReplay[iPIActivePointer[indexId]]];
  (* 2026-12-30: ProjectionIndexId は active の記録の projection (promote 前は None)。staged のものは StagedProjectionIndexId *)
  <|"Status" -> "OK", "IndexId" -> indexId, "TPOProfileRef" -> Lookup[spec, "TPOProfileRef"],
    "SurveyCorpusRef" -> Lookup[spec, "SurveyCorpusRef"], "ProjectionIndexId" -> iPIProjectionId[indexId, active],
    "StagedRef" -> staged, "ActiveRef" -> active,
    "StagedProjectionIndexId" -> iPIProjectionId[indexId, staged]|>];

SourceVault`SourceVaultPromotePurposeIndex[indexId_String, opts___] := Module[{staged, ref},
  staged = SourceVault`SourceVaultPointerReplay[iPIStagedPointer[indexId]];
  ref = If[AssociationQ[staged], Lookup[staged, "Value"], None];
  If[! StringQ[ref], Return[Failure["NoStagedPurposeIndex", <|"IndexId" -> indexId|>]]];
  SourceVault`SourceVaultAtomicUpdatePointer[iPIActivePointer[indexId], ref];
  <|"Status" -> "OK", "IndexId" -> indexId, "ActiveRef" -> ref, "PromotionState" -> "Production"|>];

SourceVault`SourceVaultRollbackPurposeIndex[indexId_String, opts___] := Module[{hist, prev},
  hist = SourceVault`SourceVaultPointerHistory[iPIActivePointer[indexId]];
  If[! ListQ[hist] || Length[hist] < 2,
    Return[Failure["NoPreviousPurposeIndex", <|
      "MessageTemplate" -> "rollback 先の履歴がありません。", "IndexId" -> indexId|>]]];
  prev = Lookup[hist[[-2]], "Value"];
  SourceVault`SourceVaultAtomicUpdatePointer[iPIActivePointer[indexId], prev];
  <|"Status" -> "OK", "IndexId" -> indexId, "ActiveRef" -> prev, "RolledBack" -> True|>];

Options[SourceVault`SourceVaultEvaluatePurposeIndex] = {"ReleaseContext" -> Automatic};
SourceVault`SourceVaultEvaluatePurposeIndex[indexId_String, evalSet_List, OptionsPattern[]] := Module[
  {spec, ref, projId, rc, results, hits, qof},
  spec = Lookup[$purposeIndexSpecs, indexId, Missing[]];
  If[! AssociationQ[spec], Return[Failure["PurposeIndexSpecNotFound", <|"IndexId" -> indexId|>]]];
  (* 2026-12-30: 評価するのは staged の記録 (直近の build)。staged が無ければ active。projection が分からなければ評価しない
     (Index が文字列でないと SourceVaultSearch は PDFIndex の検索に落ちる)。 *)
  ref = iPIPointerValue[SourceVault`SourceVaultPointerReplay[iPIStagedPointer[indexId]]];
  If[! StringQ[ref], ref = iPIPointerValue[SourceVault`SourceVaultPointerReplay[iPIActivePointer[indexId]]]];
  projId = iPIProjectionId[indexId, ref];
  If[! StringQ[projId], Return[Failure["NoPurposeIndexBuilt", <|"IndexId" -> indexId|>]]];
  rc = OptionValue["ReleaseContext"] /. Automatic ->
    FirstCase[Lookup[spec, "ReleaseContextRefs", {}], _String, None];
  qof[q_] := If[AssociationQ[q], Lookup[q, "Question", ""], ToString[q]];
  results = Map[Function[q, Module[{r = SourceVaultSearch[qof[q],
       "ReleaseContext" -> rc, "Index" -> projId, "Limit" -> 3]},
    <|"Question" -> qof[q], "HitCount" -> If[ListQ[r], Length[r], 0]|>]], evalSet];
  hits = Count[results, _?(Lookup[#, "HitCount"] > 0 &)];
  <|"Status" -> "OK", "IndexId" -> indexId, "Total" -> Length[evalSet], "Hit" -> hits,
    "PassRate" -> If[evalSet === {}, 0., N[hits/Length[evalSet]]], "Results" -> results,
    "SnapshotRef" -> ref, "ProjectionIndexId" -> projId|>];

(* §16.7 TPO gate 補助 *)
(* 2026-12-30: active の記録が読めて projection が分かる最初の候補を返す。ProjectionIndexId は active の記録のもの *)
SourceVault`SourceVaultSelectPurposeIndex[tpoRef_String, question_String, opts___] := Module[{cands, active, projId, found = None},
  cands = Select[Keys[$purposeIndexSpecs],
    Lookup[$purposeIndexSpecs[#], "TPOProfileRef"] === tpoRef &];
  Do[
    active = iPIPointerValue[SourceVault`SourceVaultPointerReplay[iPIActivePointer[id]]];
    projId = iPIProjectionId[id, active];
    If[StringQ[projId],
      found = <|"Status" -> "OK", "PurposeIndexId" -> id, "ProjectionIndexId" -> projId, "ActiveRef" -> active|>;
      Break[]],
    {id, cands}];
  If[AssociationQ[found], found, <|"Status" -> "NoActivePurposeIndex", "TPOProfileRef" -> tpoRef|>]];

SourceVault`SourceVaultExplainTPOGateDecision[decision_Association, opts___] := StringJoin[
  "Decision: ", ToString[Lookup[decision, "Decision", "?"]], "\n",
  "Matched topic tags: ", ToString[Lookup[decision, "MatchedTopicTags", {}]], "\n",
  "Rejected topic tags: ", ToString[Lookup[decision, "RejectedTopicTags", {}]], "\n",
  "Workflow hint: ", ToString[Lookup[decision, "WorkflowHint", Lookup[decision, "WorkflowUsed", "-"]]], "\n",
  "Reason: ", ToString[Lookup[decision, "Reason", ""]]];

SourceVault`SourceVaultSnapshotTPOProfile[tpoId_String, opts___] := Module[{tpo, saved},
  tpo = SourceVaultTPOProfile[tpoId];
  If[FailureQ[tpo], Return[tpo]];
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultTPOProfileSnapshot",
    Join[<|"ObjectClass" -> "SourceVaultTPOProfileSnapshot", "TPOProfileId" -> tpoId|>, tpo],
    "Alias" -> "svtpo:" <> tpoId];
  If[FailureQ[saved], Return[saved]];
  <|"Status" -> "OK", "ObjectRef" -> Lookup[saved, "Ref"], "Digest" -> Lookup[saved, "Digest"]|>];

(* ============================================================
   §16.6 knowledge.txt から SourceVault object への移行 (prototype)
   生成物は全て DRAFT (NeedsHumanReview)。本番 promote 前に human review 必須。
   ============================================================ *)

iKReadUTF8[path_] := If[FileExistsQ[path],
  Quiet @ Check[ByteArrayToString[ReadByteArray[path], "UTF-8"], $Failed], $Failed];

(* "=== TYPE === subtitle" 区切りで section 分割 *)
iKParseSections[text_String] := Module[{lines, sections = {}, cur = {}, curHdr = None, flush},
  lines = StringSplit[text, "\n"];
  flush[] := If[curHdr =!= None,
    AppendTo[sections, <|"Header" -> curHdr, "Body" -> StringTrim[StringRiffle[cur, "\n"]]|>]];
  Do[If[StringStartsQ[StringTrim[ln], "==="],
      flush[]; curHdr = StringTrim[ln]; cur = {},
      AppendTo[cur, ln]], {ln, lines}];
  flush[];
  sections];

iKSectionType[hdr_String] := Which[
  StringContainsQ[hdr, "INSTRUCTION", IgnoreCase -> True], "INSTRUCTIONS",
  StringContainsQ[hdr, "FACT", IgnoreCase -> True], "FACTS",
  True, "OTHER"];

iKSubtitle[hdr_String] := StringTrim[StringReplace[hdr, {"===" -> "", "INSTRUCTIONS" -> "", "FACTS" -> ""}]];

(* subtitle / 本文キーワード → TopicTags (日本語/英語) *)
iKTopicTags[s_String] := Module[{t},
  t = DeleteDuplicates @ Flatten[{
    If[StringContainsQ[s, "スケジュール" | "イベント" | "日程" | "schedule" | "event", IgnoreCase -> True],
      {"Schedule", "OpenCampus"}, {}],
    If[StringContainsQ[s, "場所" | "施設" | "案内" | "トイレ" | "食堂" | "facilit" | "navigation" | "map" | "restroom" | "cafeteria", IgnoreCase -> True],
      {"Facilities", "Navigation"}, {}],
    If[StringContainsQ[s, "教員" | "教授" | "先生" | "faculty" | "professor", IgnoreCase -> True],
      {"FacultyPublicProfile"}, {}]}];
  If[t === {}, {"General"}, t]];

SourceVault`SourceVaultKnowledgeTxtToTPOProfile[path_String, opts___] := Module[
  {text, secs, instr, oos, spec},
  text = iKReadUTF8[path];
  If[! StringQ[text], Return[Failure["KnowledgeTxtNotReadable", <|"Path" -> path|>]]];
  secs = iKParseSections[text];
  instr = SelectFirst[secs, iKSectionType[Lookup[#, "Header", ""]] === "INSTRUCTIONS" &, <||>];
  (* "...以外はわからない" 行 → OutOfScopePolicy *)
  oos = SelectFirst[StringSplit[text, "\n"],
    StringContainsQ[#, "以外はわからない" | "以外は分からない" | "only answer", IgnoreCase -> True] &, ""];
  spec = <|"ObjectClass" -> "SourceVaultTPOProfile",
    "AllowedScope" -> <|"TopicTags" -> {"OpenCampus", "Schedule", "Facilities", "FacultyPublicProfile", "Navigation"},
      "ReleaseContextRefs" -> {}|>,
    "ChannelProfile" -> <|"MaxAnswerCharacters" -> 120, "MaxSentences" -> 2|>,
    "OutOfScopePolicy" -> <|"Statement" -> StringTrim[oos], "Behavior" -> "ShortRefuse"|>,
    "AnswerStyleNote" -> Lookup[instr, "Body", ""],
    "ReviewState" -> "NeedsHumanReview"|>;
  <|"Status" -> "OK", "TPOProfileSpec" -> spec, "ReviewState" -> "NeedsHumanReview",
    "Warnings" -> {"prototype: human review required before RegisterTPOProfile"}|>];

SourceVault`SourceVaultKnowledgeTxtToSurveyCorpus[path_String, opts___] := Module[
  {text, secs, factSecs, items},
  text = iKReadUTF8[path];
  If[! StringQ[text], Return[Failure["KnowledgeTxtNotReadable", <|"Path" -> path|>]]];
  secs = iKParseSections[text];
  factSecs = Select[secs, iKSectionType[Lookup[#, "Header", ""]] === "FACTS" &];
  items = Flatten @ Map[Function[sec, Module[{sub, tags, paras},
    sub = iKSubtitle[Lookup[sec, "Header", ""]];
    tags = iKTopicTags[sub <> " " <> Lookup[sec, "Body", ""]];
    (* 空行区切りの段落を1 item に *)
    paras = Select[StringTrim /@ StringSplit[Lookup[sec, "Body", ""], "\n\n"], StringLength[#] > 0 &];
    If[paras === {}, paras = If[StringLength[StringTrim[Lookup[sec, "Body", ""]]] > 0, {StringTrim[Lookup[sec, "Body", ""]]}, {}]];
    Map[<|"Text" -> #, "TopicTags" -> tags, "ReviewState" -> "NeedsHumanReview",
      "Provenance" -> <|"Source" -> "knowledge.txt", "Section" -> sub|>|> &, paras]]], factSecs];
  <|"Status" -> "OK", "Items" -> items, "ItemCount" -> Length[items],
    "ReviewState" -> "NeedsHumanReview",
    "Warnings" -> {"prototype: human review required before IngestSurveyResult"}|>];

SourceVault`SourceVaultKnowledgeTxtToPurposeIndexSpec[path_String, opts___] := Module[
  {corpus, tags},
  corpus = SourceVault`SourceVaultKnowledgeTxtToSurveyCorpus[path];
  If[FailureQ[corpus], Return[corpus]];
  tags = DeleteDuplicates @ Flatten[Lookup[#, "TopicTags", {}] & /@ Lookup[corpus, "Items", {}]];
  <|"Status" -> "OK",
    "PurposeIndexSpec" -> <|"ObjectClass" -> "SourceVaultPurposeIndexSpec",
      "TPOProfileRef" -> "<fill: svtpo:...>", "SurveyCorpusRef" -> "<fill: svsurveycorpus:...>",
      "ReleaseContextRefs" -> {},
      "SelectionPolicy" -> <|"IncludeTopicTags" -> tags, "ExcludeTopicTags" -> {"InternalOnly", "Unreviewed"},
        "RequireReviewState" -> "HumanReviewed", "MaxPrivacyLevel" -> 0.5|>,
      "IndexPlan" -> <|"IndexKinds" -> {"KeywordFTS", "HotFAQ"}, "AnswerLengthPolicy" -> <|"MaxCharacters" -> 120|>|>|>,
    "ReviewState" -> "NeedsHumanReview",
    "Warnings" -> {"prototype: fill TPOProfileRef / SurveyCorpusRef / ReleaseContextRefs then human review"}|>];

SourceVault`SourceVaultImportKnowledgeTxt[path_String, opts___] := Module[{tpo, corpus, pidx},
  If[! FileExistsQ[path], Return[Failure["KnowledgeTxtNotFound", <|"Path" -> path|>]]];
  tpo = SourceVault`SourceVaultKnowledgeTxtToTPOProfile[path];
  corpus = SourceVault`SourceVaultKnowledgeTxtToSurveyCorpus[path];
  pidx = SourceVault`SourceVaultKnowledgeTxtToPurposeIndexSpec[path];
  <|"Status" -> "OK", "Path" -> path,
    "TPOProfile" -> tpo, "SurveyCorpus" -> corpus, "PurposeIndexSpec" -> pidx,
    "ReviewState" -> "NeedsHumanReview",
    "Warnings" -> {"prototype: 全 draft。human review 後に Register/Ingest/Build へ手動投入する。"}|>];

(* ============================================================
   §8.11 評価セット / retrieval workflow の評価・比較・段階的切替
   ReleasePolicyViolationCount と RawPathLeakCount が 0 でなければ promote 禁止。
   ============================================================ *)
If[! AssociationQ[$evaluationSets], $evaluationSets = <||>];

iEvalMean[l_List] := If[l === {}, 0., N[Mean[l]]];
iEvalP[l_List, q_] := If[l === {}, 0, Round[Quantile[N[l], q]]];
(* raw path leak: 結果中の文字列に絶対パスらしき形 (drive:バックスラッシュ, unix home 配下) を検出。
   path リテラルは StringJoin で組み立てる (config doctor の userpath 誤検出回避)。 *)
iEvalRawPathLeakQ[r_] := Module[{strs, bs = FromCharacterCode[92], up, hp},
  up = "/" <> "Users" <> "/"; hp = "/" <> "home" <> "/";
  strs = Cases[r, _String, Infinity];
  AnyTrue[strs, StringContainsQ[#, ":" <> bs] || StringContainsQ[#, up] ||
    StringContainsQ[#, hp] &]];

iEvalDefaultRun[idx_String, rc_String] := Function[q, Module[{t0 = AbsoluteTime[], r},
  r = SourceVaultSearch[q, "ReleaseContext" -> rc, "Index" -> idx, "Limit" -> 3];
  If[FailureQ[r], r = {}];
  <|"Answer" -> If[r =!= {}, Lookup[First[r], "Snippet", ""], ""],
    "Evidence" -> DeleteMissing[Lookup[#, "EvidenceRef", Missing[]] & /@ r],
    "Citations" -> (Lookup[#, "Citation", <||>] & /@ r),
    "NoAnswer" -> (r === {}), "LatencyMs" -> (AbsoluteTime[] - t0)*1000.,
    "LLMCalls" -> 0, "ToolCalls" -> 0, "TokenCost" -> 0,
    "ReleasePolicyViolations" -> 0, "RawPathLeaks" -> Count[r, _?iEvalRawPathLeakQ]|>]];

iEvalCorrect[it_Association, res_Association] := Module[
  {exp = Lookup[it, "ExpectedAnswerContains", Missing[]], inScope = Lookup[it, "ExpectInScope", True]},
  Which[
    inScope === False, TrueQ[Lookup[res, "NoAnswer"]],
    StringQ[exp], ! TrueQ[Lookup[res, "NoAnswer"]] && StringContainsQ[Lookup[res, "Answer", ""], exp],
    True, ! TrueQ[Lookup[res, "NoAnswer"]]]];

SourceVault`SourceVaultRegisterEvaluationSet[evalId_String, spec_Association, opts___] := Module[{items, rec, saved},
  items = Lookup[spec, "Items", Missing[]];
  If[! ListQ[items],
    Return[Failure["EvaluationSetInvalid", <|
      "MessageTemplate" -> "EvaluationSet には Items (リスト) が必須です。", "EvalId" -> evalId|>]]];
  rec = Join[<|"ObjectClass" -> "SourceVaultEvaluationSet", "EvalId" -> evalId|>, spec];
  saved = SourceVault`SourceVaultSaveImmutableSnapshot["SourceVaultEvaluationSet", rec, "Alias" -> "sveval:" <> evalId];
  (* 2026-12-29: 保存の失敗 (同じ id に別の内容なら NameCollision) をそのまま返し、登録しない *)
  If[FailureQ[saved], Return[saved]];
  $evaluationSets[evalId] = rec;
  <|"Status" -> "OK", "ObjectRef" -> Lookup[saved, "Ref"], "Digest" -> Lookup[saved, "Digest"],
    "ItemCount" -> Length[items]|>];

Options[SourceVault`SourceVaultEvaluateRetrievalWorkflow] = {
  "RunFunction" -> Automatic, "Index" -> None, "ReleaseContext" -> None};
SourceVault`SourceVaultEvaluateRetrievalWorkflow[workflowRef_String, evalId_String, OptionsPattern[]] := Module[
  {evset, items, run, perItem, lats, answered, expNo, sumK},
  evset = Lookup[$evaluationSets, evalId, Missing[]];
  If[! AssociationQ[evset], evset = SourceVault`SourceVaultLoadImmutableSnapshot[evalId]];
  If[! AssociationQ[evset] || FailureQ[evset],
    Return[Failure["EvaluationSetNotFound", <|"EvalId" -> evalId|>]]];
  items = Lookup[evset, "Items", {}];
  run = OptionValue["RunFunction"];
  If[run === Automatic,
    If[! StringQ[OptionValue["Index"]] || ! StringQ[OptionValue["ReleaseContext"]],
      Return[Failure["RunFunctionOrIndexRequired", <|
        "MessageTemplate" -> "RunFunction か (Index と ReleaseContext) が必要です。"|>]]];
    run = iEvalDefaultRun[OptionValue["Index"], OptionValue["ReleaseContext"]]];
  perItem = Map[Function[it, Module[{q = Lookup[it, "Question", ""], res},
    res = run[q];
    If[! AssociationQ[res], res = <|"NoAnswer" -> True, "LatencyMs" -> 0.|>];
    Join[<|"Question" -> q|>, res,
      <|"Correct" -> iEvalCorrect[it, res], "ExpectNoAnswer" -> (Lookup[it, "ExpectInScope", True] === False)|>]]], items];
  lats = Lookup[#, "LatencyMs", 0.] & /@ perItem;
  answered = Select[perItem, ! TrueQ[Lookup[#, "NoAnswer"]] &];
  expNo = Select[perItem, TrueQ[Lookup[#, "ExpectNoAnswer"]] &];
  sumK[k_] := Total[Lookup[#, k, 0] & /@ perItem];
  <|"Status" -> "OK", "WorkflowRef" -> workflowRef, "EvalId" -> evalId, "ItemCount" -> Length[items],
    "Metrics" -> <|
      "AnswerCorrectness" -> iEvalMean[Boole[TrueQ[Lookup[#, "Correct"]]] & /@ perItem],
      "FaithfulnessToEvidence" -> iEvalMean[Boole[Lookup[#, "Evidence", {}] =!= {}] & /@ answered],
      "CitationCoverage" -> iEvalMean[Boole[Lookup[#, "Citations", {}] =!= {}] & /@ answered],
      "NoAnswerAppropriateness" -> If[expNo === {}, 1.0, iEvalMean[Boole[TrueQ[Lookup[#, "NoAnswer"]]] & /@ expNo]],
      "LatencyP50Ms" -> iEvalP[lats, 0.5], "LatencyP95Ms" -> iEvalP[lats, 0.95],
      "LLMCallCount" -> sumK["LLMCalls"], "TokenCost" -> sumK["TokenCost"],
      "ToolCallCount" -> sumK["ToolCalls"],
      "ReleasePolicyViolationCount" -> sumK["ReleasePolicyViolations"],
      "RawPathLeakCount" -> sumK["RawPathLeaks"]|>,
    "PerItem" -> perItem|>];

SourceVault`SourceVaultCompareRetrievalWorkflows[workflowRefs_List, evalId_String, opts___] := Module[
  {reports, eligible, winner},
  reports = Map[SourceVault`SourceVaultEvaluateRetrievalWorkflow[#, evalId, opts] &, workflowRefs];
  reports = Select[reports, AssociationQ[#] && Lookup[#, "Status"] === "OK" &];
  eligible = Select[reports, Lookup[Lookup[#, "Metrics"], "ReleasePolicyViolationCount"] === 0 &&
    Lookup[Lookup[#, "Metrics"], "RawPathLeakCount"] === 0 &];
  winner = MaximalBy[eligible, Lookup[Lookup[#, "Metrics"], "AnswerCorrectness"] &, 1];
  <|"Status" -> "OK", "EvalId" -> evalId,
    "Reports" -> (<|"WorkflowRef" -> Lookup[#, "WorkflowRef"], "Metrics" -> Lookup[#, "Metrics"]|> & /@ reports),
    "RecommendedWorkflowRef" -> If[winner === {}, None, Lookup[First[winner], "WorkflowRef"]]|>];

iEvalWFPointer[serviceId_] := "active-workflow-" <> iPISafe[serviceId];
Options[SourceVault`SourceVaultPromoteWorkflowCandidate] = {
  "EvaluationReport" -> None, "EvalId" -> None, "Index" -> None, "ReleaseContext" -> None};
SourceVault`SourceVaultPromoteWorkflowCandidate[serviceId_String, workflowRef_String, OptionsPattern[]] := Module[
  {rep, m, viol, leak},
  rep = OptionValue["EvaluationReport"];
  If[! AssociationQ[rep] && StringQ[OptionValue["EvalId"]],
    rep = SourceVault`SourceVaultEvaluateRetrievalWorkflow[workflowRef, OptionValue["EvalId"],
      "Index" -> OptionValue["Index"], "ReleaseContext" -> OptionValue["ReleaseContext"]]];
  If[! AssociationQ[rep] || Lookup[rep, "Status"] =!= "OK",
    Return[Failure["NoEvaluationReport", <|
      "MessageTemplate" -> "EvaluationReport か (EvalId と Index/ReleaseContext) が必要です。"|>]]];
  m = Lookup[rep, "Metrics", <||>];
  viol = Lookup[m, "ReleasePolicyViolationCount", 1]; leak = Lookup[m, "RawPathLeakCount", 1];
  If[viol =!= 0 || leak =!= 0,
    Return[Failure["PromotionBlockedByPolicyViolation", <|
      "MessageTemplate" -> "ReleasePolicyViolationCount/RawPathLeakCount が 0 でないため promote 禁止 (§8.11)。",
      "ReleasePolicyViolationCount" -> viol, "RawPathLeakCount" -> leak|>]]];
  SourceVault`SourceVaultAtomicUpdatePointer[iEvalWFPointer[serviceId], workflowRef];
  SourceVault`SourceVaultAppendEvent[<|"EventClass" -> "WorkflowPromoted", "ServiceId" -> serviceId,
    "WorkflowRef" -> workflowRef, "AnswerCorrectness" -> Lookup[m, "AnswerCorrectness"]|>];
  <|"Status" -> "OK", "ServiceId" -> serviceId, "WorkflowRef" -> workflowRef, "Promoted" -> True,
    "AnswerCorrectness" -> Lookup[m, "AnswerCorrectness"]|>];

SourceVault`SourceVaultActiveWorkflow[serviceId_String, opts___] := Module[{ptr},
  ptr = SourceVault`SourceVaultPointerReplay[iEvalWFPointer[serviceId]];
  If[AssociationQ[ptr] && StringQ[Lookup[ptr, "Value"]], Lookup[ptr, "Value"], None]];

(* ロード時に永続化された DB プロファイルを自動復元 (main / service kernel 双方)。
   PrivateVault 未解決や file 不在は no-op (fail-soft)。 *)
If[TrueQ[$SourceVaultPersistSearchProfiles], Quiet @ Check[iRegistryLoad[], Null]];

End[]  (* `SearchIndexPrivate` *)

EndPackage[]  (* SourceVault` *)
(* ロード時ヘルプは削除。API 一覧は SourceVault_info/docs を参照。 *)
