(* ::Package:: *)

(* ============================================================
   SourceVault_mcp.wl -- MCP tool schema / dispatch / provenance helper

   This file is encoded in UTF-8.
   Load via: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_mcp.wl"]]

   仕様書: sourcevault_searxng_mcp_spec_v6.md §13, §14

   位置づけ (spec v6 §14.6):
     SourceVault_mcp.wl は MCP protocol endpoint ではない。WL 側補助ライブラリであり、
     - MCP tool schema 定義
     - tools/list / tools/call / initialize の dispatch
     - argument validation / provenance 付与
     を担う。実際の HTTP / JSON-RPC transport は Python proxy 側 (Increment 6b) に置く。
     proxy は HTTP POST /mcp で受けた JSON-RPC を file command queue 経由で
     service kernel に渡し、service が SourceVaultMCPDispatch を呼ぶ。

   service-loadable 制約: FrontEnd / Notebook / NBAccess 非依存。
   結果は JSON 安全 (string / assoc-of-string / list / bool) に保つ。
   ============================================================ *)

BeginPackage["SourceVault`"]

SourceVaultMCPDispatch::usage =
  "SourceVaultMCPDispatch[method, params] は MCP JSON-RPC の method (initialize/tools/list/\n" <>
  "tools/call/ping) を処理し、JSON-RPC result に相当する Association を返す。\n" <>
  "未知 method は Failure[\"MCPMethodNotFound\", ...] (proxy が JSON-RPC error に変換)。";

SourceVaultMCPTools::usage =
  "SourceVaultMCPTools[] は MCP tool 定義 (name/description/inputSchema) のリストを返す。\n" <>
  "全クライアントで無効なツール ($iSVMCPDisabledTools、2026-11-09 時点 sourcevault_workflow_write) は含まない (02 v1.2 A-1)。";

SourceVaultMCPCallTool::usage =
  "SourceVaultMCPCallTool[name, args] は tool を実行し MCP result <|\"content\",\"isError\"|> を返す。\n" <>
  "主体の束縛点 (3): 未束縛なら $SourceVaultPrincipal を MCP (Channel = 接続経路、ClaimedClient = _mcpClient の自己申告) に Block で束縛する。Model / OwnerCode / OwnerFE が既に束縛されたカーネル内呼び出しはそのまま (03 v0.4 §6.1、2026-11-09)。";

SourceVaultMCPRegisterTools::usage =
  "SourceVaultMCPRegisterTools[id, spec] は外部パッケージの MCP tool 群を登録する (package-neutral な拡張点、2026-09-22)。\n" <>
  "spec: <|\"Tools\" -> {tool 定義 (name/description/inputSchema) ...}, \"Handler\" -> Function[{name, args}, MCP result | String | Failure],\n" <>
  "  \"AllowedTools\" -> {headless CLI で pre-allow する tool 名}, \"PromptDirective\" -> String | Function|>。\n" <>
  "登録簿は $SourceVaultMCPExternalTools (id -> spec)。SourceVault より先にロードされる側はこの連想へ直接書いてもよい (ロード時に保持される)。";
$SourceVaultMCPExternalTools::usage =
  "$SourceVaultMCPExternalTools は外部登録された MCP tool 群 (id -> <|\"Tools\",\"Handler\",\"AllowedTools\",\"PromptDirective\"|>)。\n" <>
  "SourceVaultMCPTools[] / SourceVaultMCPCallTool は組み込み tool の後にこれを見る。";

SourceVaultMCPServerInfo::usage =
  "SourceVaultMCPServerInfo[] は MCP serverInfo (<|\"name\",\"version\"|>) を返す。";

SourceVaultPackageCommitLog::usage =
  "SourceVaultPackageCommitLog[packageName] は本システムのパッケージのコミット履歴を\n" <>
  "GitHubREST`GitHubCommitLog 経由で取得し、JSON-safe なコンパクト形式\n" <>
  "<|\"Status\", \"Package\", \"Count\", \"Commits\" -> {<|sha,date,author,message|>..}, \"PrivacyLevel\"|>\n" <>
  "で返す SourceVault ラッパー。コミットメタデータのみ (コード本文なし) で cloud-safe (PL 0.0)。\n" <>
  "MCP tool sourcevault_commit_log の実体。GithubRepositories/ は .git を持たないミラーのため\n" <>
  "履歴の正本は GitHub API。オプション: \"Since\" -> None, \"Until\" -> None, \"MaxItems\" -> 50。\n" <>
  "例: SourceVaultPackageCommitLog[\"SourceVault\", \"Since\" -> \"2026-06-20\"]";

$SourceVaultMCPProtocolVersion::usage =
  "$SourceVaultMCPProtocolVersion は initialize で返す MCP protocol version。";

(* ---- Universal MCP Access: URI 層 (universal spec §3.1 / §3.1.1, Phase A) ---- *)

$SourceVaultURINamespaces::usage =
  "$SourceVaultURINamespaces は sv:// URI の予約 identity namespace のリスト。\n" <>
  "object / chunk / artifact / hash / group / relation / snapshot / record / citation。\n" <>
  "mail / web / pdf などの data class は URI namespace ではなく Class / MediaType / Kind sidecar に持つ。";

SourceVaultParseURI::usage =
  "SourceVaultParseURI[uri] は sv:// URI または legacy ref (blob:sha256:.. / snapshot:class:hex) を\n" <>
  "解析し <|Valid, Form, Scheme, Namespace, Segments, Id, CanonicalURI, ...|> を返す。\n" <>
  "未知 namespace / arity 不一致は Valid->False で fail-closed。純関数 (NBAccess 非依存)。";

SourceVaultBuildURI::usage =
  "SourceVaultBuildURI[namespace, id] / [namespace, {seg..}] は予約 namespace と arity を検証し、\n" <>
  "各 segment を percent-encoding した正準 sv:// URI 文字列を返す。namespace/arity 不正は Failure。";

SourceVaultValidURIQ::usage =
  "SourceVaultValidURIQ[uri] は uri が well-formed な sv:// URI または解決可能な legacy ref なら True。";

SourceVaultResolveURI::usage =
  "SourceVaultResolveURI[uri, opts] は URI を正規化し <|CanonicalURI, AlternateURIs, Namespace,\n" <>
  "Class, Kind, Adapter, InternalStableId, ObjectSnapshotRef, ContentHash, ResolutionConfidence|> を返す。\n" <>
  "ResolutionConfidence: Exact (正準) / Alias (legacy ref) / Ambiguous / NotFound。\n" <>
  "opts \"Return\"->\"CanonicalURI\" で canonical 文字列のみ、\"AccessRequest\"->req で将来 gate に渡す。\n" <>
  "Phase A skeleton: 構文正規化のみ (adapter による実 object 解決・access gate は後続 increment)。";

SourceVaultCanonicalURI::usage =
  "SourceVaultCanonicalURI[uri, accessRequest:Automatic] は uri の canonical sv:// URI 文字列を返す\n" <>
  "(SourceVaultResolveURI[..., \"Return\"->\"CanonicalURI\"] の薄い wrapper)。URI を key / edge /\n" <>
  "group member / SourceRef として保存する前に必ずこれで正規化する。";

SourceVaultURIForObject::usage =
  "SourceVaultURIForObject[objectOrRef, opts] は object / 内部 ref から canonical sv:// URI を返す\n" <>
  "adapter hook。Phase A skeleton では legacy ref 文字列や CanonicalURI/Ref/BlobRef を持つ assoc を\n" <>
  "正規化する。adapter registry 経由の実 object 解決は後続 increment。";

(* ---- Universal MCP Access: adapter registry / access model (universal spec §4.1 / §2, Phase A) ---- *)

SourceVaultRegisterMCPDataAdapter::usage =
  "SourceVaultRegisterMCPDataAdapter[name, spec] は data adapter を登録する。spec 必須: \"Kinds\" ({_String..})。\n" <>
  "任意: \"Capabilities\" (Search/ReadMetadata/ReadSummary/ReadContext/ReadBody/DepositArtifact/\n" <>
  "ResolveObjectURI/SemanticSearch/MetadataFilter -> bool)、\"Search\"/\"Resolve\"/\"Read\"/\"SummaryRow\"/\n" <>
  "\"Metadata\"/\"Authorize\"/\"URIForObject\" 関数。Capabilities は未指定 key を False で補完する。";

SourceVaultListMCPDataAdapters::usage =
  "SourceVaultListMCPDataAdapters[] は登録済み adapter 名のリストを返す。";

SourceVaultResolveMCPDataAdapter::usage =
  "SourceVaultResolveMCPDataAdapter[name] は登録済み adapter spec を返す。未登録は Missing[\"AdapterNotRegistered\"]。";

SourceVaultNormalizePrincipal::usage =
  "SourceVaultNormalizePrincipal[input, opts] は MCP request 主体を Principal 連想に正規化する。\n" <>
  "ClientName / ProviderClass が tool 引数由来なら自己申告 (provenance) 扱いで、authoritative\n" <>
  "ProviderClass は opts \"Trusted\" (transport/grant/main-kernel で確立) からのみ採用し、無ければ \"Unknown\"。";

SourceVaultNormalizeAccessRequest::usage =
  "SourceVaultNormalizeAccessRequest[spec, opts] は MCP tool call を AccessRequest 連想 (spec §2.2) に\n" <>
  "正規化する。\"AccessLevel\" を正準とし \"MaxPrivacyLevel\" は入力互換 alias。ScopePolicy は既定\n" <>
  "(RequireAccessTags {}, AllowAccessTags All, DenyAccessTags {}, Untagged \"MetadataOnly\") を補完。";

SourceVaultEffectiveAccessLevel::usage =
  "SourceVaultEffectiveAccessLevel[{ceiling..}] は指定された access ceiling 群の最も厳しい値 (Min) を返す\n" <>
  "(spec §2.4)。numeric でない要素 (Automatic/Missing/None) は無視する。alias を重複して渡してよい (Min は冪等)。\n" <>
  "numeric が皆無なら opts \"Default\" (既定 0.5 = cloud 安全境界) を返す。";

SourceVaultMCPCatalog::usage =
  "SourceVaultMCPCatalog[opts] は登録済み adapter の catalog を JSON 安全な連想で返す。\n" <>
  "各 adapter は name/kinds/available/capabilities/requiresGrantFor を持ち、unavailable なら\n" <>
  "unavailableReason を付ける。トップに defaultReturnFormats。opts \"IncludeUnavailable\"->False で\n" <>
  "unavailable adapter を除外。MCP tool sourcevault_catalog の実体 (spec §9.2 / §16)。";

(* ---- Universal MCP Access: model AccessProfile (universal spec §2.5, AccessProfileRef 方式) ---- *)

SourceVaultSetModelAccessProfile::usage =
  "SourceVaultSetModelAccessProfile[provider, intent, modelId, profile] は model 別 AccessProfile (§2.5) を\n" <>
  "PrivateVault/config/mcp-access-profiles.json に永続化する (AccessProfileRef 方式・GitHub 非公開)。profile:\n" <>
  "MaxAccessLevel / AllowedSinks / AllowedProjections / DeniedProjections / ScopePolicy / RequireGrantFor 等。\n" <>
  "modelId に \"*\" を渡すと provider/intent の wildcard profile。戻り値は正規化済み profile。";

SourceVaultGetModelAccessProfile::usage =
  "SourceVaultGetModelAccessProfile[provider, intent, modelId] は保存済み AccessProfile を返す。\n" <>
  "未登録は Missing[\"AccessProfileNotFound\"]。";

SourceVaultResolveAccessProfile::usage =
  "SourceVaultResolveAccessProfile[request] は request (Provider/ModelId/ModelIntent/TrustDomain) に対する\n" <>
  "実効 AccessProfile を解決する。exact (provider:intent:modelId) -> wildcard (provider:intent:* / provider:*:*)\n" <>
  "-> default の順。default は trust-domain cap (cloud 0.49 / local 1.0) と安全側 ScopePolicy で、profile 未登録\n" <>
  "時に既存 ceiling を変えない。戻り値 <|AccessProfileRef, Source(Exact/Wildcard/Default), Profile|>。";

SourceVaultListModelAccessProfiles::usage =
  "SourceVaultListModelAccessProfiles[] は保存済み AccessProfile の ProfileId リストを返す。";

(* ---- Universal MCP Access: prompt delivery / runtime capability (universal spec §2.5a, Phase A) ---- *)

SourceVaultResolvePromptDeliveryProfile::usage =
  "SourceVaultResolvePromptDeliveryProfile[request, opts] は model / 実行環境 / MCP 可否から\n" <>
  "PromptDeliveryProfile (spec §2.5a) を返す。request key: provider / modelId / clientKind /\n" <>
  "mcpToolsVisible / sourcevaultMcpEnabled / canCallMcpDuringInference / localFolderReadableByTool /\n" <>
  "localPackageDirectoryReadable (いずれも client 申告は advisory)。TrustDomain / TrustCeiling は\n" <>
  "opts \"Trusted\" と provider 級 cap (NBGetProviderMaxAccessLevel, guarded) から server 側で決め、\n" <>
  "自己申告では緩めない。返値は PromptStrategy (MCPDeferred/InlineContext/Hybrid/LocalToolRefs/\n" <>
  "NoSourceVault)、UnknownInputFloor (常に数値)、RequireReviewOnUnmediatedInput、Warnings を含む。\n" <>
  "route / model 解決は prompt router に委譲する薄い planning layer (re-implement しない)。";

SourceVaultMCPRuntimeCapabilities::usage =
  "SourceVaultMCPRuntimeCapabilities[args] は MCP tool sourcevault_runtime_capabilities の実体。\n" <>
  "SourceVaultResolvePromptDeliveryProfile を JSON 安全な camelCase 出力 (deliveryProfileId / trustDomain /\n" <>
  "promptStrategy / outputTrustCeiling / canCallMcpDuringInference / warnings ...) に整形する (spec §16)。";

(* ---- Universal MCP Access: LLM job / MCPCall trace + output privacy (universal spec §13.3 / §13.4) ---- *)

SourceVaultMintTraceId::usage =
  "SourceVaultMintTraceId[kind] は trace 用の opaque correlation id を生成する\n" <>
  "(kind: batch/job/trace/session/work/call -> svbatch-/svjob-/svtrace-/svsession-/svwork-/svmcp-)。\n" <>
  "capability ではなく、漏れても権限を与えない (spec §13.3)。trusted host が mint する想定。";

SourceVaultNormalizeMCPCallRecord::usage =
  "SourceVaultNormalizeMCPCallRecord[spec] は MCP call 監査 record (spec §13.3) を既定補完して正規化する。\n" <>
  "MaxReleasedPrivacy は released projection 自身の privacy (§4.1)。ProjectionPrivacyBasis は\n" <>
  "Recomputed | SourcePrivacyFallback (§6 / r4 C2)。LinkConfidence は Explicit/Metadata/Heuristic/Unlinked。";

SourceVaultObservedReadMax::usage =
  "SourceVaultObservedReadMax[records, opts] は privacy 会計の安全側 observed-read 上限 (max) を返す。\n" <>
  "opts \"BatchId\" / \"SessionId\" で trusted grouping に filter (無指定なら全件)。heuristic link も\n" <>
  "過小評価回避のため Max の上側に含める (spec §13.4 / P3 / P4)。numeric 皆無なら opts \"Default\" (既定 0.0)。";

SourceVaultEstimateOutputPrivacy::usage =
  "SourceVaultEstimateOutputPrivacy[jobSpec, opts] は LLM 出力の OutputPrivacyEstimate (spec §13.4) を\n" <>
  "純関数で返す。jobSpec: DeliveryProfile / PromptPrivacyMax / Batch(Session)ObservedReadMax /\n" <>
  "LocalToolReadPrivacyMax 等。opts \"Records\"->{MCPCall..}。PrivacyLevel は intrinsic = 観測入力の Max\n" <>
  "(監視外 channel 時は UnknownInputFloor へ引き上げ)。TrustCeiling では削らない (T1: sink/env は egress 時の\n" <>
  "NBAuthorize で加える)。NBAccess EffectiveRiskScore の ObservedInputRisk 項に相当。Confidence (High/\n" <>
  "Medium/Low) と RequireReview を §13.4 判定表どおり付与。declassification ではない (egress で再 gate)。";

SourceVaultStartBatch::usage =
  "SourceVaultStartBatch[spec] は prospective な BatchId を mint する (spec §13.3 / N2)。trusted host\n" <>
  "(main kernel / orchestrator) が呼ぶ前提で、client tool 引数からは mint させない。spec: SessionId /\n" <>
  "Title / DeliveryProfileId / ExpectedJobCount。LocalState/hotlog/mcp_batches へ marker を記録し、\n" <>
  "<|BatchId, SessionId, Status->\"Running\", StartedAtUTC, MintAuthority->\"TrustedHost\"|> を返す。";

SourceVaultRecordMCPCall::usage =
  "SourceVaultRecordMCPCall[spec] は MCP call 監査 record を正規化し LocalState/hotlog/mcp_calls/\n" <>
  "YYYY-MM.jsonl へ append-only 記録する (spec §13.3)。best-effort instrumentation で、LocalState 未解決や\n" <>
  "書込失敗でも応答を壊さない。戻り値 <|CallId, Recorded(bool), MaxReleasedPrivacy|>。単一書き手は service kernel。\n" <>
  "Decision は Permit | Redacted | Denied (Denied は無効ツールの呼び出し。spec に \"Reason\" があれば record に付く)。";

$SourceVaultMCPCallReport::usage =
  "$SourceVaultMCPCallReport は tools/call 1 回の放出 PL の返し口 (W1、文書 11 §5.1)。呼び出し元 (claudecode のツールループ) が Block で <||> にしておくと、\n" <>
  "SourceVaultMCPCallTool が <|Tool, ObservedPL, MaxReleasedPrivacy, SelfPL, FloorPL, Empty, Error|> を入れる。ObservedPL はモデルに渡した中身の PL の見積もりで、\n" <>
  "Max[結果に付いた PL (MaxReleasedPrivacy)、結果そのものの PL (fs_read の PrivacyLevel・kb_answer の MaxPrivacyLevel)、ツールごとの下限]。\n" <>
  "エラーの応答は 0、0 件・見つからないときは下限を使わない。Block していなければ何も書かない (MCP の dispatch など)。";
$SourceVaultMCPToolReadFloorPL::usage =
  "$SourceVaultMCPToolReadFloorPL はツールごとの放出 PL の下限 <|tool -> pl|> (W1)。件ごとの PL を返さないメール・OOPS の読取に使う\n" <>
  "(既定: mail_thread / mail_search_threads 0.7、oops_thread / oops_search_threads 0.5)。表に無い組み込みツールは 0、組み込みでないツール (外部登録) は 0.5。\n" <>
  "代入は NBAccess の承認対象 (下限を下げると機密を読んだ後も外部検索が残る)。";

SourceVaultMCPCallsRecent::usage =
  "SourceVaultMCPCallsRecent[opts] は記録済み MCPCall を時刻順に返す (main/service helper)。\n" <>
  "opts \"BatchId\" / \"SessionId\" で trusted grouping に filter、\"Limit\"。SourceVaultObservedReadMax の入力。";

(* ---- Universal MCP Access: search 契約層 (universal spec §5 / §6 / §8, Phase B) ---- *)

SourceVaultNormalizeSearchSpec::usage =
  "SourceVaultNormalizeSearchSpec[spec] は MCP の SearchSpec (spec §5.1) を既定補完して正規化する。\n" <>
  "kinds に \"all\" があれば個別指定を無視。filters の accessLevelMax を正準、privacyMax を alias とする。\n" <>
  "return.format 既定 compactText、scope.untagged 既定 MetadataOnly。";

SourceVaultNormalizeSearchResult::usage =
  "SourceVaultNormalizeSearchResult[row, opts] は adapter の生 result row を SearchResult (spec §6) に\n" <>
  "正規化する。URI を canonical 化し、Summary/Snippet を MaxChars で truncation、未開示は\n" <>
  "Missing[\"NotReleased\"] 等で示す。opts: \"Adapter\"/\"Kind\"/\"ReleasedProjection\"/\n" <>
  "\"IncludeSnippets\"/\"IncludeMetadata\"/\"MaxChars\"。release gate 判定は呼び出し側で行う。";

SourceVaultRenderSearchResults::usage =
  "SourceVaultRenderSearchResults[results, format] は正規化済み SearchResult のリストを返却形式に整える。\n" <>
  "\"compactText\" (LLM 可読 text)、\"referencesOnly\" (URI+citation のみ text)、\"structuredJson\"\n" <>
  "(structured list をそのまま返し tool 層で JSON 化) (spec §8)。";

SourceVaultMCPSearch::usage =
  "SourceVaultMCPSearch[searchSpec, opts] は SearchSpec を正規化し、kinds に適合する available な\n" <>
  "search adapter を選び、各 adapter search → SearchResult 正規化 → limit/offset → render する横断検索の\n" <>
  "orchestration (spec §11.1)。戻り値 <|Results, Count, TotalBeforeLimit, Adapters, Format, Rendered,\n" <>
  "AccessRequest|>。opts \"Principal\" / \"Trusted\"。sourcevault_search tool の実体。\n" <>
  "結果は per-result release gate (SourceVaultMCPReleaseGate) を通し、戻り値に ReleaseGated 件数を含む。";

$SourceVaultKBVoiceMinScore::usage =
  "$SourceVaultKBVoiceMinScore は音声ルータが KB のヒットを採用する生 BM25 の下限 (既定 2.0)。\n" <>
  "これを下回るヒットは KB の担当範囲外と見なし、従来の adapter 横断検索へ落とす。";

SourceVaultLocalVoiceSearch::usage =
  "SourceVaultLocalVoiceSearch[spec] はローカル音声ブリッジ専用の read-only 検索を行い、\n" <>
  "全結果の Privacy.Level が 0.5 未満なら Route->OpenAI と安全な短い検索文を返す。\n" <>
  "0.5 以上または PL 不明の結果を一つでも含む場合は Route->LocalTTS とローカル読み上げ文を返す。\n" <>
  "まず KB (SourceVaultKBAnswer。spec \"kb\" または $SourceVaultKBDefaultId) を引き、ヒットすれば\n" <>
  "そこで返す (Source->KB。数十 ms)。ヒットしない時だけ従来の adapter 横断検索へ落ちる。\n" <>
  "MCP tool 一覧には公開せず、SourceVault service のローカル command queue からのみ呼ぶ。";

SourceVaultMCPGet::usage =
  "SourceVaultMCPGet[uri, opts] は単一の sv:// URI を解決し、所有 adapter の Resolve で低漏洩\n" <>
  "メタ/サマリー projection を取り、SourceVaultMCPReleaseGate (B3) で出口 gate して返す (spec §11.2)。\n" <>
  "戻り値 <|URI, Found, Released, Adapter, Result(Permit時のみ), Access, RequiresGrantFor, Why,\n" <>
  "AccessRequest|>。body/raw/attachment は含めず requiresGrant を示す (実 grant は Phase D)。\n" <>
  "例外: adapter が \"BodyGrantRequired\"->False を宣言する PublicDoc 系 (packageapi 等) と、\n" <>
  "\"BodyGrantRequired\" 判定関数が公開と判定した URI (pdfindex で privacy 0.0 / storageType\n" <>
  "public と宣言済みドキュメントの sv://chunk/) は view=body を grant なしで解放する\n" <>
  "(release gate は通す)。adapter の \"ExtraViews\" に\n" <>
  "登録された view 名 (packageapi: contract/scaffolded/guided) はその projection を返す。\n" <>
  "opts \"Principal\" / \"Trusted\" / \"View\"。sourcevault_get tool の実体。\n" <>
  "出口の関所で止めたとき (Released -> False) は、判定に加えて \"Schema\" (あること・型・欄の名前と大きさ・件数・更新日。値は入れない) と\n" <>
  "\"Refusal\" (理由と次に取れる手段) を返す (文書 12 の 5.3 節)。水準は $SourceVaultMCPSchemaDisclosure。";

$SourceVaultMCPSchemaDisclosure::usage =
  "$SourceVaultMCPSchemaDisclosure は、SourceVaultMCPGet が出口の関所で止めた対象について返す「形」の設定 <|\"Enabled\" -> True, \"TypeOnlyPL\" -> 0.9|>。\n" <>
  "Enabled が False なら形を返さない (判定だけ)。PL が TypeOnlyPL 以上の対象は、欄の名前や件数を返さず、型と見るための手続きだけを返す\n" <>
  "(欄の名前や件数そのものが機密になりうる対象のため)。PL が分からない対象・AccessTags の範囲で止めた対象・受け手がクラウドの LLM のときも型だけ。\n" <>
  "adapter は \"SchemaDisclosure\" -> \"TypeOnly\" | \"None\" で、自分の対象の水準を下げられる。値 (題名・要約・本文・メタデータの値) はどの水準でも返さない。\n" <>
  "代入は NBAccess の承認対象 (TypeOnlyPL を上げると、機密の高い対象の欄の名前が出る)。";

SourceVaultMCPReleaseGate::usage =
  "SourceVaultMCPReleaseGate[result, accessRequest] は正規化済み SearchResult を返却してよいか判定し\n" <>
  "<|\"Decision\"->\"Permit\"|\"Deny\", \"Why\"->{...}, ...|> を返す (spec §11, §2.4)。判定: DenyTag 交差、\n" <>
  "Privacy.Level > EffectiveAccessLevel、cloud sink (ProviderClass CloudLLM/Unknown + Sink MCPResponse) で\n" <>
  "Level>=0.5 は Deny。Privacy.Level が数値でない (web/Public, search 自己 gate 済) は Permit。\n" <>
  "release context の MaxPrivacyLevel と request AccessLevel の最小を実効上限にする。";

(* ---- Phase D / Increment D1: AccessGrant + 申請/承認 (spec §2.3, §11.3) ---- *)
SourceVaultMCPEnsureGrantKey::usage =
  "SourceVaultMCPEnsureGrantKey[] は LocalState/secrets/sourcevault-grant-signing-key.json に grant 署名用の\n" <>
  "shared secret (HMAC 鍵) が無ければ生成する (main↔service 共有・MCP transport token とは別物)。\n" <>
  "戻り値 <|KeyId, Created(bool), Path|>。LocalState 未解決なら Failure。";

SourceVaultMCPMintAccessGrant::usage =
  "SourceVaultMCPMintAccessGrant[spec] は §2.3 の AccessGrant を発行し HMAC 署名して返す (main kernel)。\n" <>
  "spec: Principal/AllowedActions/AllowedKinds/AllowedObjectRefs/MaxAccessLevel/AllowedFields/Purpose/Sink/\n" <>
  "TTLSeconds。Digest=正準JSON の SHA256、Signature=同 HMAC。署名鍵が無ければ Failure。";

SourceVaultMCPVerifyAccessGrant::usage =
  "SourceVaultMCPVerifyAccessGrant[grant] は grant の Digest/Signature/期限/RevocationEpoch を検証し\n" <>
  "<|Valid->True|False, Why->{...}, ...|> を返す (service-loadable; 純 crypto, NBAccess 非依存)。";

SourceVaultMCPRevokeAllGrants::usage =
  "SourceVaultMCPRevokeAllGrants[] は revocation epoch を +1 し、これ以前に mint した全 grant を無効化する。";

SourceVaultMCPRequestAccess::usage =
  "SourceVaultMCPRequestAccess[spec] は access grant 申請を LocalState の承認 queue に append-only 保存し\n" <>
  "<|RequestId, Status->\"Pending\"|> を返す (service)。spec: Principal/Action/ObjectRefs/Kinds/Fields/Purpose/\n" <>
  "Sink/RequestedAccessLevel/TTLSeconds。MCP client は status を poll する (sourcevault_request_access tool)。";

SourceVaultMCPAccessStatus::usage =
  "SourceVaultMCPAccessStatus[requestId] は申請の状態 <|Status->Pending|Granted|Denied|Expired, Grant(Granted時)|>\n" <>
  "を返す (service; sourcevault_access_status tool)。grant 期限切れは Expired 扱い。";

SourceVaultMCPPendingAccessRequests::usage =
  "SourceVaultMCPPendingAccessRequests[opts] は未決 (Pending・未期限) の申請一覧を返す (main kernel helper)。";

SourceVaultMCPApproveAccessRequest::usage =
  "SourceVaultMCPApproveAccessRequest[requestId, opts] は申請を承認して AccessGrant を mint し status sidecar に\n" <>
  "記録する (main kernel helper)。opts で発行 scope (MaxAccessLevel/AllowedActions/AllowedKinds/Sink/TTLSeconds 等) を\n" <>
  "申請値より厳しく上書きできる (緩めることはしない想定)。戻り値は発行 grant。";

SourceVaultMCPDenyAccessRequest::usage =
  "SourceVaultMCPDenyAccessRequest[requestId, reason_:\"\"] は申請を却下し status sidecar に記録する (main kernel helper)。";

(* ---- Phase F / §12: ClaudeOrchestrator feedback bridge (MVP=記録のみ) ---- *)
SourceVaultMCPSubmitFeedback::usage =
  "SourceVaultMCPSubmitFeedback[spec] は §12.3 FeedbackEnvelope を LocalState/hotlog/mcp_feedback へ\n" <>
  "append-only 記録し <|EventId, Status->\"Queued\", Kind|> を返す (service)。spec: Kind (HelpRequest|\n" <>
  "SubtaskProposal|AccessRequest|Critique|Correction|SessionNote) / Principal / Payload(Text/Goal/\n" <>
  "SuggestedRole/SuggestedCapabilities/RequestedData/EvidenceRefs) / SessionId / BatchId / PrivacyLevel / RequireApproval。\n" <>
  "PrivacyLevel は自己申告だけでなく同一 Session/Batch の observed-read max (Inc6 hotlog) を継承し Max 合成 (§12.3)。\n" <>
  "effective PrivacyLevel >= 0.5 は cloud participant 再送前 review が要るため RequireReview=True とし、戻り値と\n" <>
  "PrivacyBasis に記録する。MVP は記録のみ。Orchestrator 側の queue/accept/subtask 昇格は将来。";
SourceVaultMCPFeedbackQueue::usage =
  "SourceVaultMCPFeedbackQueue[opts] は記録済み feedback event を時刻順に返す (main kernel helper)。\n" <>
  "opts \"Kind\" / \"Status\" / \"Limit\"。";

SourceVaultMCPDeposit::usage =
  "SourceVaultMCPDeposit[spec] は LLM 生成 artifact の append-only deposit (spec §10.7 / §11.5)。\n" <>
  "spec: mode (\"plan\"|\"commit\") / kind / mediaType / content / policy(privacyLevel/accessTags/denyTags) /\n" <>
  "provenance(authoredBy/inputRefs/citationRefs/promptRefs) / SessionId / BatchId / idempotencyKey。\n" <>
  "mode \"plan\" は書き込まず、§10.7.2 継承後の予定 policy を返す: PrivacyLevel = Max[要求, Session/Batch の\n" <>
  "observed-read max]。自己申告 SourceRefs が observed read で裏付けられない場合は fail-closed で 0.75 floor。\n" <>
  "戻り値に EffectivePolicy / NormalizedSourceRefs / SourceRefRoles / PrivacyBasis / RequiresApproval。\n" <>
  "mode \"commit\" は append-only 保存: text は DerivedArtifact、binary(base64) は CommitBlob + DerivedArtifact。\n" <>
  "commit は request-gate (§11.5/§15.3): DepositArtifact 権限 (有効 grant の AllowedActions、または endpoint\n" <>
  "AccessProfile の AllowedOperations に DepositArtifact) が無ければ RequireGrant を返し書込まない。spec\n" <>
  "\"Grant\" に AccessGrant を渡す。既定 profile の AllowedOperations は DepositArtifact を含まない (fail-closed)。\n" <>
  "contentSHA256 + idempotencyKey で idempotent、per-session/batch quota、低 weight \"Deposited\" 参照イベント。\n" <>
  "RequiresApproval (high-privacy / 未裏付け ref) は spec \"Approved\"->True か grant/profile の MaxAccessLevel >=\n" <>
  "effPL 無しで RequireApproval を返し書込まない。\n" <>
  "戻り値 <|Status, ArtifactUri(sv://artifact/..), DerivedArtifactRef, ContentUri, Existed, EffectivePolicy|>。";

(* ---- Universal MCP Access: WorkSession layer (universal spec §13.5) ---- *)

SourceVaultListWorkSessions::usage =
  "SourceVaultListWorkSessions[opts] は hotlog (mcp_calls / mcp_batches / mcp_deposits) を\n" <>
  "SessionId (無ければ BatchId, 無ければ heuristic) 単位の WorkSession に集約して返す (spec §13.5;\n" <>
  "既存 trace の view であり新 source of truth ではない)。各 record: WorkId / SessionId / BatchIds /\n" <>
  "Title / StartedAtUTC / EndedAtUTC / MCPCallCount / DepositCount / RelatedURIs / OutputURIs /\n" <>
  "MaxObservedPrivacy (観測下限・監視外含まず §13.4) / UnlinkedCallCount / LinkConfidence(Explicit/Heuristic)。\n" <>
  "opts: \"SessionId\" / \"DateFrom\" / \"DateTo\" (YYYY-MM-DD) / \"MaxRows\"。新しい順。";

SourceVaultWorkSessionRecord::usage =
  "SourceVaultWorkSessionRecord[workId] は単一 WorkSession を返す。未存在は Missing[\"WorkSessionNotFound\"]。";

SourceVaultWorkSessionDataset::usage =
  "SourceVaultWorkSessionDataset[opts] は WorkSession 一覧を notebook 俯瞰用 Dataset で返す。\n" <>
  "MaxObservedPrivacy は観測ベースの下限推定で監視外読み取りを含まない (§13.4); release 判断に使わない。";

SourceVaultWorkSessionGraph::usage =
  "SourceVaultWorkSessionGraph[workId] は WorkSession -> MCPCall / RelatedURI / OutputArtifact の\n" <>
  "nodes / edges を返す (履歴ブラウズ用; raw 本文や引数は含めない)。";

Begin["`MCPPrivate`"]

If[! StringQ[SourceVault`$SourceVaultMCPProtocolVersion],
  SourceVault`$SourceVaultMCPProtocolVersion = "2024-11-05"];

SourceVaultMCPServerInfo[] := <|"name" -> "sourcevault", "version" -> "0.1.0"|>;

(* ============================================================
   Universal MCP Access -- URI 層 (universal spec §3.1 / §3.1.1)
   Phase A / Increment 1。純関数・service-loadable (NBAccess/FrontEnd 非依存)。

   設計 (review r7/r8 U1-U3):
   - 第 1 segment は identity namespace に固定 dispatch。data class は URI でなく sidecar。
   - 正規化の唯一の入口は SourceVaultResolveURI / SourceVaultCanonicalURI /
     SourceVaultURIForObject。adapter が独自に URI 文字列を組み立て永続化しない。
   - legacy 内部 ref (blob:sha256:.. / snapshot:class:hex) は alternate とし canonical へ正規化。
   - 本 increment は構文正規化のみ。adapter による実 object 解決・access gate は後続。
   ============================================================ *)

(* 予約 namespace と arity (namespace の後に来る path segment 数) *)
SourceVault`$SourceVaultURINamespaces = {
  "object", "chunk", "artifact", "hash", "group",
  "relation", "snapshot", "record", "citation", "file",
  "packageapi", "directive"};

iSVURIArity = <|
  "object" -> 1, "chunk" -> 1, "artifact" -> 1, "relation" -> 1,
  "record" -> 1, "citation" -> 1, "file" -> 1,
  (* retrieval spec v0.3 §7.2: package API / directive の stable opaque id *)
  "packageapi" -> 1, "directive" -> 1,
  "hash" -> 2, "snapshot" -> 2, "group" -> 2|>;

(* percent-encoding。opaque id 内の "/" ":" "#" "?" 空白等を 1 segment に収める *)
iSVURIEnc[s_String] := URLEncode[s];
iSVURIEnc[x_] := URLEncode[ToString[x]];
iSVURIDec[s_String] := URLDecode[s];
iSVURIDec[x_] := x;

(* ---- parse ---- *)
iSVParseSv[uri_String] := Module[{rest, parts, ns, arity, segs, dec},
  rest = StringDrop[uri, StringLength["sv://"]];
  parts = StringSplit[rest, "/"];
  If[parts === {},
    Return[<|"Valid" -> False, "Form" -> "Invalid", "Input" -> uri, "Reason" -> "EmptyURI"|>]];
  ns = First[parts];
  arity = Lookup[iSVURIArity, ns, $Failed];
  If[arity === $Failed,
    Return[<|"Valid" -> False, "Form" -> "Invalid", "Input" -> uri,
      "Namespace" -> ns, "Reason" -> "UnknownNamespace"|>]];
  segs = Rest[parts];
  If[Length[segs] =!= arity || ! AllTrue[segs, StringQ[#] && # =!= "" &],
    Return[<|"Valid" -> False, "Form" -> "Invalid", "Input" -> uri,
      "Namespace" -> ns, "Reason" -> "ArityMismatch",
      "Expected" -> arity, "Got" -> Length[segs]|>]];
  dec = iSVURIDec /@ segs;
  <|"Valid" -> True, "Form" -> "Canonical", "Scheme" -> "sv", "Namespace" -> ns,
    "Segments" -> dec, "Id" -> Last[dec],
    "CanonicalURI" -> ("sv://" <> ns <> "/" <> StringRiffle[iSVURIEnc /@ dec, "/"]),
    "Input" -> uri|>
];

iSVParseLegacyBlob[ref_String] := Module[{hex},
  hex = StringDrop[ref, StringLength["blob:sha256:"]];
  If[hex === "",
    Return[<|"Valid" -> False, "Form" -> "Invalid", "Input" -> ref, "Reason" -> "EmptyHash"|>]];
  <|"Valid" -> True, "Form" -> "LegacyInternal", "Scheme" -> "blob", "Namespace" -> "hash",
    "Segments" -> {"sha256", hex}, "Id" -> hex,
    "CanonicalURI" -> ("sv://hash/sha256/" <> iSVURIEnc[hex]), "Input" -> ref|>
];

(* core の "snapshot:<class>:<hex>" を最後の ":" で class/hex に分ける (core iResolveRef と同型) *)
iSVParseLegacySnapshot[ref_String] := Module[{rest, pos, class, hex},
  rest = StringDrop[ref, StringLength["snapshot:"]];
  pos = StringPosition[rest, ":"];
  If[pos === {},
    Return[<|"Valid" -> False, "Form" -> "Invalid", "Input" -> ref, "Reason" -> "MalformedSnapshotRef"|>]];
  pos = pos[[-1, 1]];
  class = StringTake[rest, pos - 1];
  hex = StringDrop[rest, pos];
  If[class === "" || hex === "",
    Return[<|"Valid" -> False, "Form" -> "Invalid", "Input" -> ref, "Reason" -> "MalformedSnapshotRef"|>]];
  <|"Valid" -> True, "Form" -> "LegacyInternal", "Scheme" -> "snapshot", "Namespace" -> "snapshot",
    "Segments" -> {class, hex}, "Id" -> hex,
    "CanonicalURI" -> ("sv://snapshot/" <> iSVURIEnc[class] <> "/" <> iSVURIEnc[hex]), "Input" -> ref|>
];

SourceVaultParseURI[uri_String] := Which[
  StringStartsQ[uri, "sv://"], iSVParseSv[uri],
  StringStartsQ[uri, "blob:sha256:"], iSVParseLegacyBlob[uri],
  StringStartsQ[uri, "snapshot:"], iSVParseLegacySnapshot[uri],
  True, <|"Valid" -> False, "Form" -> "Invalid", "Input" -> uri, "Reason" -> "UnknownScheme"|>
];
SourceVaultParseURI[x_] := <|"Valid" -> False, "Form" -> "Invalid", "Input" -> x, "Reason" -> "NotAString"|>;

(* ---- build ---- *)
SourceVaultBuildURI[ns_String, seg_String] := SourceVaultBuildURI[ns, {seg}];
SourceVaultBuildURI[ns_String, segs_List] := Module[{arity},
  arity = Lookup[iSVURIArity, ns, $Failed];
  Which[
    arity === $Failed,
      Failure["UnknownURINamespace", <|"Namespace" -> ns|>],
    Length[segs] =!= arity,
      Failure["URIArityMismatch", <|"Namespace" -> ns, "Expected" -> arity, "Got" -> Length[segs]|>],
    ! AllTrue[segs, StringQ[#] && # =!= "" &],
      Failure["URIEmptySegment", <|"Namespace" -> ns, "Segments" -> segs|>],
    True,
      "sv://" <> ns <> "/" <> StringRiffle[iSVURIEnc /@ segs, "/"]
  ]];

(* ---- predicate ---- *)
SourceVaultValidURIQ[uri_String] := TrueQ[Lookup[SourceVaultParseURI[uri], "Valid", False]];
SourceVaultValidURIQ[_] := False;

(* ---- resolve / canonical ---- *)
Options[SourceVaultResolveURI] = {"Return" -> "Association", "AccessRequest" -> Automatic};
SourceVaultResolveURI[uri_String, OptionsPattern[]] := Module[{p, conf, res, ns, intSnap},
  p = SourceVaultParseURI[uri];
  If[! TrueQ[Lookup[p, "Valid", False]],
    res = <|"CanonicalURI" -> Missing["NotResolved"], "AlternateURIs" -> {},
      "Namespace" -> Lookup[p, "Namespace", Missing[]], "Class" -> Missing["Unknown"],
      "Kind" -> Missing["Unknown"], "Adapter" -> Missing[],
      "InternalStableId" -> Missing[], "ObjectSnapshotRef" -> Missing[],
      "ContentHash" -> Missing[], "ResolutionConfidence" -> "NotFound",
      "Reason" -> Lookup[p, "Reason", "Invalid"], "Input" -> uri|>,
    (* --- valid --- *)
    ns = Lookup[p, "Namespace"];
    conf = If[Lookup[p, "Form"] === "Canonical", "Exact", "Alias"];
    intSnap = If[ns === "snapshot",
      "snapshot:" <> StringRiffle[Lookup[p, "Segments"], ":"], Missing[]];
    res = <|"CanonicalURI" -> Lookup[p, "CanonicalURI"],
      "AlternateURIs" -> If[conf === "Alias", {uri}, {}],
      "Namespace" -> ns, "Class" -> Missing["Unknown"], "Kind" -> Missing["Unknown"],
      "Adapter" -> Missing[], "InternalStableId" -> Missing[],
      "ObjectSnapshotRef" -> intSnap,
      "ContentHash" -> If[ns === "hash", Lookup[p, "Id"], Missing[]],
      "ResolutionConfidence" -> conf, "Input" -> uri|>
  ];
  Switch[OptionValue["Return"],
    "CanonicalURI", Lookup[res, "CanonicalURI"],
    _, res]
];

SourceVaultCanonicalURI[uri_String, accessRequest_: Automatic] :=
  SourceVaultResolveURI[uri, "Return" -> "CanonicalURI", "AccessRequest" -> accessRequest];

(* ---- object -> canonical URI hook (skeleton) ---- *)
SourceVaultURIForObject[ref_String, opts___] :=
  With[{c = SourceVaultCanonicalURI[ref]}, If[MissingQ[c], Missing["NoCanonicalURI"], c]];
SourceVaultURIForObject[obj_Association, opts___] := Which[
  StringQ[Lookup[obj, "CanonicalURI", Null]], SourceVaultCanonicalURI[obj["CanonicalURI"]],
  StringQ[Lookup[obj, "URI", Null]], SourceVaultCanonicalURI[obj["URI"]],
  StringQ[Lookup[obj, "Ref", Null]], SourceVaultCanonicalURI[obj["Ref"]],
  StringQ[Lookup[obj, "BlobRef", Null]], SourceVaultCanonicalURI[obj["BlobRef"]],
  True, Missing["NoAdapterURIHook"]  (* adapter registry hook は後続 increment *)
];
SourceVaultURIForObject[_, opts___] := Missing["UnsupportedObject"];

(* ============================================================
   Universal MCP Access -- adapter registry (universal spec §4.1)
   Phase A / Increment 2。純関数 + module-level registry。
   ============================================================ *)

If[! AssociationQ[$svMCPAdapters], $svMCPAdapters = <||>];

iSVAdapterCapabilityKeys = {
  "Search", "ReadMetadata", "ReadSummary", "ReadContext", "ReadBody",
  "DepositArtifact", "ResolveObjectURI", "SemanticSearch", "MetadataFilter"};

iSVNormalizeCapabilities[capsIn_] := Module[{caps = If[AssociationQ[capsIn], capsIn, <||>]},
  Association[(# -> TrueQ[Lookup[caps, #, False]]) & /@ iSVAdapterCapabilityKeys]];

SourceVaultRegisterMCPDataAdapter[name_String, spec_Association] := Module[{kinds, caps, norm},
  kinds = Lookup[spec, "Kinds", $Failed];
  If[! MatchQ[kinds, {___String}],
    Return[Failure["AdapterMissingKinds",
      <|"MessageTemplate" -> "adapter `1` の \"Kinds\" は {_String..} 必須です。", "Name" -> name|>]]];
  caps = iSVNormalizeCapabilities[Lookup[spec, "Capabilities", <||>]];
  norm = Join[<|"Authorize" -> Automatic|>, spec, <|"Name" -> name, "Capabilities" -> caps|>];
  $svMCPAdapters[name] = norm;
  <|"Status" -> "OK", "Name" -> name, "Kinds" -> kinds, "Capabilities" -> caps|>
];
SourceVaultRegisterMCPDataAdapter[name_String, _] :=
  Failure["AdapterSpecNotAssociation", <|"Name" -> name|>];

SourceVaultListMCPDataAdapters[] := Sort @ Keys[$svMCPAdapters];

SourceVaultResolveMCPDataAdapter[name_String] :=
  Lookup[$svMCPAdapters, name, Missing["AdapterNotRegistered"]];

(* ============================================================
   Universal MCP Access -- access model 正規化 (universal spec §2.1 / §2.2 / §2.4)
   Phase A / Increment 2。純関数。
   ============================================================ *)

(* 自己申告でない authoritative ProviderClass のみ採用 (spec §2.1: release 判定に
   client 自己申告を使わない)。trusted が無ければ Unknown に落とす。 *)
Options[SourceVaultNormalizePrincipal] = {"Trusted" -> <||>};
SourceVaultNormalizePrincipal[input_Association, OptionsPattern[]] := Module[
  {trusted, pcTrusted, validClasses = {"CloudLLM", "LocalLLM", "PrivateLLM"}},
  trusted = OptionValue["Trusted"]; If[! AssociationQ[trusted], trusted = <||>];
  pcTrusted = Lookup[trusted, "ProviderClass", Missing[]];
  <|
    "Kind" -> Lookup[trusted, "Kind", Lookup[input, "Kind", "MCPClient"]],
    (* ClientName は provenance (自己申告可)。release 判定に使わない。 *)
    "ClientName" -> Lookup[trusted, "ClientName",
      Lookup[input, "ClientName", Lookup[input, "_mcpClient", Missing["Unknown"]]]],
    "ProviderClass" -> If[MemberQ[validClasses, pcTrusted], pcTrusted, "Unknown"],
    "ProviderClassTrusted" -> MemberQ[validClasses, pcTrusted],
    "AssertedProviderClass" -> Lookup[input, "ProviderClass", Missing[]],
    "SessionId" -> Lookup[trusted, "SessionId", Lookup[input, "SessionId", Missing["Unknown"]]],
    "UserPresent" -> Lookup[trusted, "UserPresent", Lookup[input, "UserPresent", Missing["Unknown"]]]
  |>
];
SourceVaultNormalizePrincipal[input_, opts___] :=
  SourceVaultNormalizePrincipal[<||>, opts] /; ! AssociationQ[input];

(* 最初の numeric (Automatic/Missing/None でない) を返す *)
iSVCoalesceLevel[vals__] := Module[{nums = Cases[{vals}, _?NumericQ]},
  If[nums === {}, Automatic, First[nums]]];

Options[SourceVaultNormalizeAccessRequest] = {"Principal" -> Automatic};
SourceVaultNormalizeAccessRequest[spec_Association, OptionsPattern[]] := Module[
  {principal, accessLevel, scopeIn, scope},
  principal = OptionValue["Principal"];
  principal = Which[
    AssociationQ[principal], principal,
    AssociationQ[Lookup[spec, "Principal", Null]], Lookup[spec, "Principal"],
    True, SourceVaultNormalizePrincipal[<||>]];
  accessLevel = iSVCoalesceLevel[
    Lookup[spec, "AccessLevel", Automatic], Lookup[spec, "MaxPrivacyLevel", Automatic]];
  scopeIn = Lookup[spec, "ScopePolicy", <||>]; If[! AssociationQ[scopeIn], scopeIn = <||>];
  scope = <|
    "RequireAccessTags" -> Lookup[scopeIn, "RequireAccessTags", {}],
    "AllowAccessTags" -> Lookup[scopeIn, "AllowAccessTags", All],
    "DenyAccessTags" -> Lookup[scopeIn, "DenyAccessTags", {}],
    "Untagged" -> Lookup[scopeIn, "Untagged", "MetadataOnly"]|>;
  <|
    "Action" -> Lookup[spec, "Action", Missing["Required"]],
    "Principal" -> principal,
    "Purpose" -> Lookup[spec, "Purpose", Missing[]],
    "Sink" -> Lookup[spec, "Sink", "MCPResponse"],
    "ReleaseContext" -> Lookup[spec, "ReleaseContext", None],
    "Provider" -> Lookup[spec, "Provider", Automatic],
    "ModelId" -> Lookup[spec, "ModelId", Automatic],
    "ModelIntent" -> Lookup[spec, "ModelIntent", Automatic],
    "AccessLevel" -> accessLevel,
    "MaxPrivacyLevel" -> Lookup[spec, "MaxPrivacyLevel", Missing["LegacyAlias"]],
    "ScopePolicy" -> scope,
    "RequestedProjection" -> Lookup[spec, "RequestedProjection", Missing[]],
    "RequestedKinds" -> Lookup[spec, "RequestedKinds", {}],
    "SessionGrant" -> Lookup[spec, "SessionGrant", None],
    "CreatedAtUTC" -> Lookup[spec, "CreatedAtUTC", Missing[]]
  |>
];

(* 実効上限 = 指定 ceiling の Min。alias 重複可 (Min は冪等)。numeric 皆無なら安全側既定 (0.5)。 *)
Options[SourceVaultEffectiveAccessLevel] = {"Default" -> 0.5};
SourceVaultEffectiveAccessLevel[vals_List, OptionsPattern[]] := Module[{nums},
  nums = Cases[vals, _?NumericQ];
  If[nums === {}, OptionValue["Default"], Min[N /@ nums]]];

(* ============================================================
   Universal MCP Access -- sourcevault_catalog (universal spec §9.2 / §16)
   Phase A / Increment 3。registry (Inc2) を反映する catalog builder。
   adapter の実 Search/Read 関数の wiring は Phase B 以降。
   ============================================================ *)

(* 内部 Capability key -> catalog 公開名 (spec §16 の短い名前) *)
iSVCatalogCapMap = <|
  "Search" -> "search", "ReadMetadata" -> "metadata", "ReadSummary" -> "summary",
  "ReadContext" -> "context", "ReadBody" -> "body", "DepositArtifact" -> "deposit",
  "ResolveObjectURI" -> "resolve_uri", "SemanticSearch" -> "semantic",
  "MetadataFilter" -> "metadataFilter"|>;

(* 可用性: spec の "AvailableProbe" (Function[]) があれば動的評価、無ければ静的 "Available"。
   eagle/mail のような main-kernel でのみ使える adapter は probe で headless 時に unavailable になる。 *)
iSVAdapterAvailableQ[aspec_Association] := With[{p = Lookup[aspec, "AvailableProbe", None]},
  If[p === None, TrueQ[Lookup[aspec, "Available", True]], TrueQ[Quiet[p[]]]]];

iSVCatalogRow[name_String] := Module[{spec, caps, capList, avail, row},
  spec = SourceVaultResolveMCPDataAdapter[name];
  If[! AssociationQ[spec],
    Return[<|"name" -> name, "kinds" -> {}, "available" -> False,
      "capabilities" -> {}, "requiresGrantFor" -> {}|>]];
  caps = Lookup[spec, "Capabilities", <||>];
  capList = (iSVCatalogCapMap[#] &) /@
    Select[iSVAdapterCapabilityKeys, TrueQ[Lookup[caps, #, False]] &];
  avail = iSVAdapterAvailableQ[spec];
  row = <|"name" -> name, "kinds" -> Lookup[spec, "Kinds", {}], "available" -> avail,
    "capabilities" -> capList, "requiresGrantFor" -> Lookup[spec, "RequireGrantFor", {}]|>;
  (* adapter の用途説明 (LLM がどの kind を選ぶべきか catalog から判断できるように) *)
  If[StringQ[Lookup[spec, "Description", None]],
    row["description"] = Lookup[spec, "Description"]];
  (* R2 B-2: adapter 固有の filter discovery を露出 (packageapi の packages 等) *)
  If[ListQ[Lookup[spec, "FilterKeys", None]],
    row["filterKeys"] = Lookup[spec, "FilterKeys"]];
  If[ListQ[Lookup[spec, "FilterExamples", None]],
    row["filterExamples"] = Lookup[spec, "FilterExamples"]];
  If[! avail, row["unavailableReason"] = ToString @ Lookup[spec, "UnavailableReason", "Unavailable"]];
  row
];

Options[SourceVaultMCPCatalog] = {"IncludeUnavailable" -> True};
SourceVaultMCPCatalog[OptionsPattern[]] := Module[{rows},
  rows = iSVCatalogRow /@ SourceVaultListMCPDataAdapters[];
  If[! TrueQ[OptionValue["IncludeUnavailable"]],
    rows = Select[rows, TrueQ[Lookup[#, "available", True]] &]];
  <|"adapters" -> rows,
    "defaultReturnFormats" -> {"compactText", "structuredJson", "referencesOnly"}|>
];

(* ============================================================
   Universal MCP Access -- prompt delivery / runtime capability (universal spec §2.5a)
   Phase A / Increment 4。純関数。MCP 可否に応じた PromptStrategy と、自己申告で緩めない
   server 側 TrustCeiling を決める薄い planning layer。route/model 解決は prompt router に委譲。
   ============================================================ *)

(* provider -> trust domain の server 側分類。client 申告 clientKind では緩めない (spec §2.5a / F3)。
   cloud model (anthropic/openai/claude-code/codex 等) は Cloud、ローカル推論は Local、不明は Unknown。 *)
iSVClassifyTrustDomain[provider_String] := Module[{p = ToLowerCase[provider]},
  Which[
    (* 2026-08-30: zai (z.ai/GLM) と kimi (Moonshot) が漏れていて "Unknown" に
       落ちていた。Unknown も cloudish 扱いなので実効上限 (0.25) は正しかったが、
       既知のクラウド provider に「未知の信頼ドメイン」警告が毎回出ていた。
       freetoken はローカル推論サーバなので Local 側へ。 *)
    StringContainsQ[p, "anthropic" | "claude" | "openai" | "gpt" | "codex" | "chatgpt" |
      "gemini" | "google" | "azure" | "bedrock" | "cohere" | "mistral" |
      "zai" | "z.ai" | "glm" | "kimi" | "moonshot" | "deepseek" | "groq" |
      "together" | "fireworks" | "openrouter" | "perplexity" | "xai" | "grok"], "Cloud",
    StringContainsQ[p, "lmstudio" | "ollama" | "llamacpp" | "llama.cpp" | "vllm" |
      "koboldcpp" | "localai" | "freetoken" | "textgenwebui" | "local"], "Local",
    True, "Unknown"]];
iSVClassifyTrustDomain[_] := "Unknown";

(* provider 級 access ceiling。NBAccess 非依存で guarded: 未ロード/未登録時は trust domain の安全側既定。
   (NBAccess` シンボル未定義時は未評価が返り NumericQ False -> 既定に落ちる。) *)
iSVProviderAccessCeiling[provider_String, trustDomain_String] := Module[{v},
  v = Quiet @ Check[NBAccess`NBGetProviderMaxAccessLevel[ToLowerCase[provider]], Missing[]];
  Which[
    NumericQ[v], N[v],
    MemberQ[{"Cloud", "Unknown"}, trustDomain], 0.49,
    True, 1.0]];
iSVProviderAccessCeiling[_, trustDomain_String] :=
  If[MemberQ[{"Cloud", "Unknown"}, trustDomain], 0.49, 1.0];

(* PromptStrategy 決定 (spec §2.5a の boolean tuple 優先順位)。
   1) MCP を推論中に使える: 基本 MCPDeferred、local tool も併用でき cloud sink なら Hybrid。
   2) 使えない: local folder を tool で読めれば LocalToolRefs、それ以外は host が
      release gate 済み projection を inline する InlineContext を既定 fallback とする。
   NoSourceVault は SourceVault が全く関与しない場合の enum 値であり、本 resolver の既定にはしない。 *)
iSVPromptStrategy[canCallDuring_, svMcpEnabled_, localFolder_, cloudish_] :=
  Module[{mcpUsable = TrueQ[canCallDuring] && TrueQ[svMcpEnabled]},
    Which[
      mcpUsable && TrueQ[localFolder] && TrueQ[cloudish], "Hybrid",
      mcpUsable, "MCPDeferred",
      TrueQ[localFolder], "LocalToolRefs",
      True, "InlineContext"]];

Options[SourceVaultResolvePromptDeliveryProfile] = {"Trusted" -> <||>, "ResolveAccessProfile" -> True};
SourceVaultResolvePromptDeliveryProfile[request_Association, OptionsPattern[]] := Module[
  {trusted, provider, modelId, intent, clientKind, mcpToolsVisible, svMcpEnabled, mcpAvailable,
   canCallDuring, localFolder, localPkg, trustDomain, cloudish, providerCap, ap, apMax, apRef,
   trustCeiling, fullyMediated, unknownFloor, requireReviewUnmediated, canUseUri, strategy,
   warnings, profileId},
  trusted = OptionValue["Trusted"]; If[! AssociationQ[trusted], trusted = <||>];

  (* provenance (自己申告許可) *)
  provider = ToString @ Lookup[request, "provider", Lookup[request, "Provider", "unknown"]];
  modelId = ToString @ Lookup[request, "modelId", Lookup[request, "ModelId", "unknown"]];
  intent = ToString @ Lookup[request, "modelIntent", Lookup[request, "ModelIntent", "default"]];
  clientKind = Lookup[request, "clientKind", Lookup[request, "ClientKind", Missing["Unknown"]]];

  (* MCP 可否 (self-report だが advisory; hard cap は緩めない) *)
  mcpToolsVisible = With[{t = Lookup[request, "mcpToolsVisible", {}]}, If[ListQ[t], t, {}]];
  svMcpEnabled = TrueQ[Lookup[request, "sourcevaultMcpEnabled", mcpToolsVisible =!= {}]];
  mcpAvailable = TrueQ[Lookup[request, "mcpAvailable", mcpToolsVisible =!= {}]];
  canCallDuring = TrueQ[Lookup[request, "canCallMcpDuringInference", mcpAvailable && svMcpEnabled]];
  localFolder = TrueQ[Lookup[request, "localFolderReadableByTool", False]];
  localPkg = TrueQ[Lookup[request, "localPackageDirectoryReadable", False]];

  (* trust domain: trusted host が与えた authoritative 値を優先、無ければ server 側分類。 *)
  trustDomain = With[{td = Lookup[trusted, "TrustDomain", Missing[]]},
    If[StringQ[td], td, iSVClassifyTrustDomain[provider]]];
  cloudish = MemberQ[{"Cloud", "Unknown"}, trustDomain];

  (* AccessProfile を解決 (§2.5) し MaxAccessLevel を ceiling に Min 合成、AccessProfileRef を付与。
     profile 未登録時の default は trust-domain cap (cloud0.49/local1.0) なので既存 ceiling を変えない。 *)
  providerCap = iSVProviderAccessCeiling[provider, trustDomain];
  ap = If[TrueQ[OptionValue["ResolveAccessProfile"]],
    Quiet @ SourceVaultResolveAccessProfile[<|"Provider" -> provider, "ModelId" -> modelId,
      "ModelIntent" -> intent, "TrustDomain" -> trustDomain|>], <||>];
  apMax = With[{m = Lookup[Lookup[ap, "Profile", <||>], "MaxAccessLevel", Missing[]]},
    If[NumericQ[m], N[m], If[cloudish, 0.49, 1.0]]];
  apRef = Lookup[ap, "AccessProfileRef",
    Lookup[trusted, "AccessProfileRef", Lookup[request, "accessProfileRef", Missing[]]]];
  (* TrustCeiling: cloud/unknown は <=0.49、local/private は provider cap (<=1.0)。Min 合成 (§2.4)。 *)
  trustCeiling = If[cloudish,
    SourceVaultEffectiveAccessLevel[{providerCap, apMax, 0.49}],
    SourceVaultEffectiveAccessLevel[{providerCap, apMax, 1.0}]];

  (* InputsFullyMediated: 監視外 read channel (local tool / local pkg) が無いとき True (§13.4)。 *)
  fullyMediated = ! (localFolder || localPkg);
  (* UnknownInputFloor は常に数値 (§13.4)。local/private は 1.0、cloud/unknown は 0.0 (review flag が担う)。 *)
  unknownFloor = If[cloudish, 0.0, 1.0];
  (* cloud profile + 監視外 channel → RequireReview 必須 (§13.4: 数値だけで表さない)。 *)
  requireReviewUnmediated = cloudish && ! fullyMediated;
  canUseUri = canCallDuring;  (* 推論中に sourcevault_get で sv:// を解決できるなら prompt 内で有用 *)

  strategy = iSVPromptStrategy[canCallDuring, svMcpEnabled, localFolder, cloudish];

  warnings = {};
  If[cloudish && localFolder, AppendTo[warnings,
    "Cloud/remote model sink: local tool reads are NOT a grant to send >=0.49 raw/private " <>
    "content to the model context (local execution != model release)."]];
  If[mcpAvailable && ! svMcpEnabled, AppendTo[warnings,
    "MCP tools visible but SourceVault MCP not enabled; falling back to " <> strategy <> "."]];
  If[trustDomain === "Unknown", AppendTo[warnings,
    "Unknown trust domain; treated as cloud-equivalent (TrustCeiling capped at 0.49)."]];
  If[strategy === "InlineContext" && cloudish, AppendTo[warnings,
    "InlineContext fallback is a safe-side capability reduction, not an equivalent of MCPDeferred: " <>
    "only EffectiveAccessLevel<0.5 materials can be inlined for a cloud sink."]];

  profileId = StringRiffle[{ToLowerCase[provider], modelId,
    If[canCallDuring && svMcpEnabled, "mcp", "nomcp"], "v1"}, ":"];

  <|
    "DeliveryProfileId" -> profileId,
    "Provider" -> provider, "ModelId" -> modelId, "ClientKind" -> clientKind,
    "TrustDomain" -> trustDomain,
    "LocalPackageDirectoryReadable" -> localPkg,
    "LocalFolderReadableByTool" -> localFolder,
    "MCPAvailable" -> mcpAvailable,
    "SourceVaultMCPEnabled" -> svMcpEnabled,
    "SourceVaultMCPTools" -> mcpToolsVisible,
    "CanCallMCPDuringInference" -> canCallDuring,
    "CanUseSVURIInPrompt" -> canUseUri,
    "InputsFullyMediatedBySourceVault" -> fullyMediated,
    "PromptStrategy" -> strategy,
    "TrustCeiling" -> trustCeiling,
    "UnknownInputFloor" -> unknownFloor,
    "RequireReviewOnUnmediatedInput" -> requireReviewUnmediated,
    "AccessProfileRef" -> apRef,
    "AccessProfileSource" -> Lookup[ap, "Source", Missing[]],
    "Warnings" -> warnings
  |>
];
SourceVaultResolvePromptDeliveryProfile[req_, opts___] :=
  SourceVaultResolvePromptDeliveryProfile[<||>, opts] /; ! AssociationQ[req];

(* sourcevault_runtime_capabilities tool 整形 (spec §16) *)
SourceVaultMCPRuntimeCapabilities[args_Association] := Module[{p = SourceVaultResolvePromptDeliveryProfile[args]},
  <|
    "deliveryProfileId" -> Lookup[p, "DeliveryProfileId"],
    "provider" -> Lookup[p, "Provider"], "modelId" -> Lookup[p, "ModelId"],
    "trustDomain" -> Lookup[p, "TrustDomain"],
    "mcpAvailable" -> Lookup[p, "MCPAvailable"],
    "sourcevaultMcpEnabled" -> Lookup[p, "SourceVaultMCPEnabled"],
    "canCallMcpDuringInference" -> Lookup[p, "CanCallMCPDuringInference"],
    "canUseSvUriInPrompt" -> Lookup[p, "CanUseSVURIInPrompt"],
    "promptStrategy" -> Lookup[p, "PromptStrategy"],
    "inputsFullyMediatedBySourceVault" -> Lookup[p, "InputsFullyMediatedBySourceVault"],
    "outputTrustCeiling" -> Lookup[p, "TrustCeiling"],
    "unknownInputFloor" -> Lookup[p, "UnknownInputFloor"],
    "requireReviewOnUnmediatedInput" -> Lookup[p, "RequireReviewOnUnmediatedInput"],
    "accessProfileRef" -> Lookup[p, "AccessProfileRef"],
    "warnings" -> Lookup[p, "Warnings", {}]
  |>];

(* ============================================================
   Universal MCP Access -- LLM job / MCPCall trace + output privacy (universal spec §13.3 / §13.4)
   Phase A/B / Increment 5。純関数 (id mint / MCPCall record 正規化 / observed-read 集計 / 出力 privacy 推定)。
   永続化 (LocalState hotlog) と search/get への配線・BatchId plumbing は後続 increment。
   trace 系は host-facing instrumentation であり model tool には露出しない (spec §9.2 / N3)。
   ============================================================ *)

$SourceVaultTraceIdPrefix = <|
  "batch" -> "svbatch", "job" -> "svjob", "trace" -> "svtrace",
  "session" -> "svsession", "work" -> "svwork", "call" -> "svmcp"|>;
SourceVaultMintTraceId[kind_String] := Module[
  {pfx = Lookup[$SourceVaultTraceIdPrefix, ToLowerCase[kind], "svid"]},
  pfx <> "-" <> StringReplace[CreateUUID[], "-" -> ""]];
SourceVaultMintTraceId[] := SourceVaultMintTraceId["trace"];

(* §13.3 MCP call 監査 record 正規化。MaxReleasedPrivacy は released projection 自身の privacy (§4.1)。 *)
SourceVaultNormalizeMCPCallRecord[spec_Association] := <|
  "CallId" -> Lookup[spec, "CallId", SourceVaultMintTraceId["call"]],
  "BatchId" -> Lookup[spec, "BatchId", Missing[]],
  "JobId" -> Lookup[spec, "JobId", Missing[]],
  "TraceToken" -> Lookup[spec, "TraceToken", Missing[]],
  "SessionId" -> Lookup[spec, "SessionId", Missing[]],
  "Tool" -> Lookup[spec, "Tool", Missing[]],
  "ArgumentURIs" -> Lookup[spec, "ArgumentURIs", {}],
  "ReleasedURIs" -> Lookup[spec, "ReleasedURIs", {}],
  "ReleasedProjection" -> Lookup[spec, "ReleasedProjection", "metadata"],
  "MaxReleasedPrivacy" -> Lookup[spec, "MaxReleasedPrivacy", 0.0],
  "ProjectionPrivacyBasis" -> Lookup[spec, "ProjectionPrivacyBasis", "Recomputed"],
  "AccessGrantId" -> Lookup[spec, "AccessGrantId", Missing[]],
  "Decision" -> Lookup[spec, "Decision", "Permit"],
  "LinkConfidence" -> Lookup[spec, "LinkConfidence", "Explicit"],
  "StartedAtUTC" -> Lookup[spec, "StartedAtUTC", Missing[]],
  "FinishedAtUTC" -> Lookup[spec, "FinishedAtUTC", Missing[]]|>;

(* §13.4 / P3 / N2: privacy 会計の安全側 observed-read max。trusted grouping (Batch/Session) で filter。
   heuristic link も過小評価回避のため Max の上側に含める。 *)
Options[SourceVaultObservedReadMax] = {"BatchId" -> Missing[], "SessionId" -> Missing[], "Default" -> 0.0};
SourceVaultObservedReadMax[records_List, OptionsPattern[]] := Module[{bid, sid, sel, nums},
  bid = OptionValue["BatchId"]; sid = OptionValue["SessionId"];
  sel = Select[records, AssociationQ];
  sel = Select[sel, Function[r, Which[
    StringQ[bid], Lookup[r, "BatchId", Missing[]] === bid,
    StringQ[sid], Lookup[r, "SessionId", Missing[]] === sid,
    True, True]]];
  nums = Cases[Lookup[#, "MaxReleasedPrivacy", Missing[]] & /@ sel, _?NumericQ];
  If[nums === {}, OptionValue["Default"], Max[N /@ nums]]];

(* §13.4 Confidence 判定表。prompt 未申告 or Heuristic/Unlinked link -> Low、監視外 channel -> Medium。 *)
iSVEstimateConfidence[fullyMediated_, promptKnown_, linkConfidences_List] := Which[
  ! TrueQ[promptKnown], "Low",
  MemberQ[linkConfidences, "Heuristic"] || MemberQ[linkConfidences, "Unlinked"], "Low",
  ! TrueQ[fullyMediated], "Medium",
  True, "High"];

(* §13.4 OutputPrivacyEstimate (純関数)。PrivacyLevel は intrinsic = 観測入力の Max
   (監視外 channel 時は UnknownInputFloor へ引き上げ)。TrustCeiling では削らない (T1)。
   sink/environment は焼き込まず egress 時の NBAuthorize で加える。declassification ではない。 *)
Options[SourceVaultEstimateOutputPrivacy] = {"Records" -> {}};
SourceVaultEstimateOutputPrivacy[jobSpec_Association, OptionsPattern[]] := Module[
  {deliv, promptMax, promptKnown, batchMax, sessionMax, localMax, uploadMax, userPromptMax,
   records, recNums, candidateNums, observedMax, fullyMediated, unknownFloor, trustCeiling,
   cloudish, floorApplied, requireReview, linkConfs, confidence, fallbackQ, basis},
  deliv = Lookup[jobSpec, "DeliveryProfile", <||>]; If[! AssociationQ[deliv], deliv = <||>];
  records = OptionValue["Records"]; If[! ListQ[records], records = {}];
  promptMax = Lookup[jobSpec, "PromptPrivacyMax", Missing[]]; promptKnown = NumericQ[promptMax];
  batchMax = Lookup[jobSpec, "BatchObservedReadMax", Missing[]];
  sessionMax = Lookup[jobSpec, "SessionObservedReadMax", Missing[]];
  localMax = Lookup[jobSpec, "LocalToolReadPrivacyMax", Missing[]];
  uploadMax = Lookup[jobSpec, "UserUploadPrivacyMax", Missing[]];
  userPromptMax = Lookup[jobSpec, "ExplicitUserPromptPrivacyMax", Missing[]];
  recNums = Cases[
    Lookup[#, "MaxReleasedPrivacy", Missing[]] & /@ Select[records, AssociationQ], _?NumericQ];
  candidateNums = Join[
    Cases[{promptMax, batchMax, sessionMax, localMax, uploadMax, userPromptMax}, _?NumericQ],
    recNums, {0.0}];
  observedMax = Max[candidateNums];
  fullyMediated = TrueQ[Lookup[deliv, "InputsFullyMediatedBySourceVault",
    Lookup[jobSpec, "InputsFullyMediatedBySourceVault", True]]];
  unknownFloor = Lookup[deliv, "UnknownInputFloor", Lookup[jobSpec, "UnknownInputFloor", 0.0]];
  If[! NumericQ[unknownFloor], unknownFloor = 0.0];
  trustCeiling = Lookup[deliv, "TrustCeiling", Lookup[jobSpec, "TrustCeiling", Missing[]]];
  cloudish = MemberQ[{"Cloud", "Unknown"},
    Lookup[deliv, "TrustDomain", Lookup[jobSpec, "TrustDomain", "Unknown"]]];
  (* T1: TrustCeiling では削らない。監視外 channel があれば floor で安全側に引き上げのみ。 *)
  floorApplied = If[! fullyMediated, Max[observedMax, unknownFloor], observedMax];
  (* §13.4 / P1: cloud + 監視外 channel は数値では cloud<0.5 を超えられないため RequireReview 必須。 *)
  requireReview = TrueQ[Lookup[deliv, "RequireReviewOnUnmediatedInput", False]] ||
    (cloudish && ! fullyMediated);
  linkConfs = Lookup[#, "LinkConfidence", "Explicit"] & /@ Select[records, AssociationQ];
  confidence = iSVEstimateConfidence[fullyMediated, promptKnown, linkConfs];
  fallbackQ = MemberQ[
    Lookup[#, "ProjectionPrivacyBasis", "Recomputed"] & /@ Select[records, AssociationQ],
    "SourcePrivacyFallback"];
  basis = DeleteCases[{
    If[promptKnown, "PromptPrivacyMax", Nothing],
    If[NumericQ[batchMax], "BatchObservedReadMax", Nothing],
    If[NumericQ[sessionMax], "SessionObservedReadMax", Nothing],
    If[recNums =!= {}, "MCPCall.MaxReleasedPrivacy", Nothing],
    If[! fullyMediated, "UnknownInputFloor", Nothing],
    If[fallbackQ, "SourcePrivacyFallback(may over-classify)", Nothing],
    "EffectiveRiskScore(ObservedInputRisk)"}, Nothing];
  <|
    "PrivacyLevel" -> N[floorApplied],
    "TrustCeiling" -> trustCeiling,
    "UnknownInputFloor" -> unknownFloor,
    "InputsFullyMediatedBySourceVault" -> fullyMediated,
    "RequireReview" -> requireReview,
    "Confidence" -> confidence,
    "ObservedInputMax" -> N[observedMax],
    "Basis" -> basis,
    "PrivacyInheritancePolicy" -> "MaxObservedInput"
  |>];

(* ============================================================
   Universal MCP Access -- MCPCall 永続化 + batch mint (universal spec §13.3 / §13.5)
   Phase A/B / Increment 6。MCPCall を LocalState hotlog へ append-only 記録し、per-batch /
   per-session の observed-read 集計を可能にする。BatchId は trusted host が mint (N2)。
   永続化 helper (iSVLocalStateDir / iSVAppendJSONL / iSVReadJSONLFile / iSVUTCNowString) は
   Phase D 節で定義済み (runtime 解決)。trace 系は host-facing で model tool には出さない (§9.2 / N3)。
   ============================================================ *)

iSVMCPCallsDir[] := With[{ls = iSVLocalStateDir[]},
  If[StringQ[ls], FileNameJoin[{ls, "hotlog", "mcp_calls"}], $Failed]];
iSVMCPCallsMonthFile[] := With[{d = iSVMCPCallsDir[]},
  If[StringQ[d],
    FileNameJoin[{d, DateString[TimeZoneConvert[Now, 0], {"Year", "-", "Month"}] <> ".jsonl"}], $Failed]];
iSVMCPCallsFiles[] := With[{dir = iSVMCPCallsDir[]},
  If[! StringQ[dir] || ! DirectoryQ[dir], {}, FileNames["*.jsonl", dir, 1]]];

iSVBatchesDir[] := With[{ls = iSVLocalStateDir[]},
  If[StringQ[ls], FileNameJoin[{ls, "hotlog", "mcp_batches"}], $Failed]];
iSVBatchesMonthFile[] := With[{d = iSVBatchesDir[]},
  If[StringQ[d],
    FileNameJoin[{d, DateString[TimeZoneConvert[Now, 0], {"Year", "-", "Month"}] <> ".jsonl"}], $Failed]];

(* trusted host が呼ぶ batch mint。client tool 引数からは mint させない (§13.3 / N2)。 *)
SourceVaultStartBatch[spec_Association] := Module[{bid, sid, marker, path},
  bid = SourceVaultMintTraceId["batch"];
  sid = With[{s = Lookup[spec, "SessionId", Missing[]]},
    If[StringQ[s], s, SourceVaultMintTraceId["session"]]];
  marker = <|
    "BatchId" -> bid, "SessionId" -> sid,
    "Title" -> Lookup[spec, "Title", Missing[]],
    "DeliveryProfileId" -> Lookup[spec, "DeliveryProfileId", Missing[]],
    "ExpectedJobCount" -> Lookup[spec, "ExpectedJobCount", Missing[]],
    "Status" -> "Running", "StartedAtUTC" -> iSVUTCNowString[],
    "MintAuthority" -> "TrustedHost"|>;
  path = iSVBatchesMonthFile[];
  If[StringQ[path], Quiet @ iSVAppendJSONL[path, marker]];
  marker];
SourceVaultStartBatch[] := SourceVaultStartBatch[<||>];

(* MCPCall を正規化し hotlog へ append。best-effort (失敗は応答を壊さない)。 *)
SourceVaultRecordMCPCall[spec_Association] := Module[{rec, path},
  rec = SourceVaultNormalizeMCPCallRecord[spec];
  (* A-1 (2026-11-09): 拒否の理由は拒否 record にだけ付ける (既存 record の schema は変えない) *)
  If[StringQ[Lookup[spec, "Reason", Null]], rec["Reason"] = spec["Reason"]];
  If[! StringQ[Lookup[rec, "StartedAtUTC", Missing[]]], rec["StartedAtUTC"] = iSVUTCNowString[]];
  If[! StringQ[Lookup[rec, "FinishedAtUTC", Missing[]]], rec["FinishedAtUTC"] = rec["StartedAtUTC"]];
  path = iSVMCPCallsMonthFile[];
  If[StringQ[path], Quiet @ iSVAppendJSONL[path, rec]];
  (* 2026-12-09: 書いた CallId を tools/call 1 回の記録点 (iSVMCPCallToolRecorded) に渡す。渡さないと、記録点の Execute は CallId を持たず、
     mcp_calls の adapter が hotlog の同じ呼び出しを「まだ無い分」として 2 回目の Execute を作る。無効ツールの拒否
     (iSVMCPDenyDisabledTool) と web 本文の解放 (iMCPRecordWebRelease) が渡していなかった。ここで渡せば、記録の箇所を足しても漏れない。
     記録点の外で呼ばれたときは大域の値が残るだけで、次の記録点の Block が None に戻す *)
  If[StringQ[Lookup[rec, "CallId", None]], $iSVMCPLastCallId = rec["CallId"]];
  <|"CallId" -> Lookup[rec, "CallId"], "Recorded" -> StringQ[path],
    "MaxReleasedPrivacy" -> Lookup[rec, "MaxReleasedPrivacy"]|>];

(* 記録済み MCPCall を読み出し (observed-read 集計の入力)。 *)
Options[SourceVaultMCPCallsRecent] = {"BatchId" -> All, "SessionId" -> All, "Limit" -> Automatic};
SourceVaultMCPCallsRecent[OptionsPattern[]] := Module[{all, bid, sid, lim},
  all = Join @@ (iSVReadJSONLFile /@ iSVMCPCallsFiles[]);
  bid = OptionValue["BatchId"]; sid = OptionValue["SessionId"]; lim = OptionValue["Limit"];
  If[StringQ[bid], all = Select[all, Lookup[#, "BatchId", Missing[]] === bid &]];
  If[StringQ[sid], all = Select[all, Lookup[#, "SessionId", Missing[]] === sid &]];
  (* 2026-11-09: 関数を {f} の形で渡すと同点 (同じ秒の StartedAtUTC) は元の順 = JSONL の追記順に残る。
     SortBy[all, f] は同点を要素の正準順 (CallId の UUID 順) で並べ、同じ秒の記録の前後が不定だった。 *)
  all = SortBy[all, {Lookup[#, "StartedAtUTC", ""] &}];
  If[IntegerQ[lim] && lim >= 0, all = Take[all, -Min[Length[all], lim]]];
  all];

(* release 済み結果集合から MaxReleasedPrivacy (released projection 自身の privacy) を取り出す。 *)
iSVMaxReleasedPrivacy[results_List] := Module[{nums},
  nums = Cases[Lookup[Lookup[#, "Privacy", <||>], "Level", Missing[]] & /@ Select[results, AssociationQ],
    _?NumericQ];
  If[nums === {}, 0.0, Max[N /@ nums]]];

(* tool dispatch から呼ぶ recording 配線。search/get の出力から MCPCall を作り記録 (best-effort)。 *)
iSVRecordToolCall[tool_String, args_Association, out_Association] := Quiet @ Module[
  {results, projection, idGiven},
  results = Which[
    ListQ[Lookup[out, "Results", Null]], Lookup[out, "Results"],
    AssociationQ[Lookup[out, "Result", Null]], {Lookup[out, "Result"]},
    True, {}];
  projection = With[{v = Lookup[args, "view", Missing[]]}, If[StringQ[v], v, "metadata"]];
  idGiven = StringQ[Lookup[args, "batchId", Null]] || StringQ[Lookup[args, "jobId", Null]] ||
    StringQ[Lookup[args, "traceToken", Null]];
  (* Inc2: 記録点 (iSVMCPCallToolRecorded) が CallId と放出 PL を Execute Activity に写す *)
  $iSVMCPLastMaxPL = iSVMaxReleasedPrivacy[results];
  (* W1: 結果そのものの PL と、0 件・見つからないか (ツールループの高水位の材料、iSVMCPCallReport) *)
  $iSVMCPLastOutPL = iSVMCPOutSelfPL[out];
  $iSVMCPLastOutEmpty = (IntegerQ[Lookup[out, "Count", None]] && out["Count"] === 0) || Lookup[out, "Found", Null] === False;
  With[{rec = SourceVaultRecordMCPCall[<|
    "Tool" -> tool,
    "BatchId" -> Lookup[args, "batchId", Missing[]],
    "JobId" -> Lookup[args, "jobId", Missing[]],
    "TraceToken" -> Lookup[args, "traceToken", Missing[]],
    "SessionId" -> Lookup[args, "sessionId", Missing[]],
    "ReleasedURIs" -> Cases[Lookup[#, "URI", Missing[]] & /@ Select[results, AssociationQ], _String],
    "ReleasedProjection" -> projection,
    "MaxReleasedPrivacy" -> iSVMaxReleasedPrivacy[results],
    "Decision" -> If[TrueQ[Lookup[out, "Released", Null]] ||
      (IntegerQ[Lookup[out, "Count", Null]] && Lookup[out, "Count"] > 0), "Permit", "Redacted"],
    "LinkConfidence" -> If[idGiven, "Explicit", "Heuristic"]|>]},
    If[AssociationQ[rec], $iSVMCPLastCallId = Lookup[rec, "CallId", None]];
    (* Inc2 (03 v0.4 §6.2 供給点): 文脈へ渡した結果を ServedToContext として記録 *)
    iSVMCPProvServed[tool, out];
    rec]];

(* A-1 最小形 (02 v1.2 §7.1 / R-01, 2026-11-09): 無効ツールの呼び出しを MCP calls ログに
   Decision "Denied" / Reason "ToolDisabled" で残し、isError 応答を返す。記録は best-effort
   (記録に失敗しても拒否は返す)。全クライアント共通 (LM Studio / claudecode tool loop / 直接呼び出し)。 *)
iSVMCPDenyDisabledTool[tool_String, args_Association] := Module[{rec},
  rec = Quiet @ Check[SourceVaultRecordMCPCall[<|
    "Tool" -> tool,
    "BatchId" -> Lookup[args, "batchId", Missing[]],
    "JobId" -> Lookup[args, "jobId", Missing[]],
    "SessionId" -> Lookup[args, "sessionId", Missing[]],
    "ReleasedURIs" -> {}, "ReleasedProjection" -> "none", "MaxReleasedPrivacy" -> 0.0,
    "Decision" -> "Denied", "Reason" -> "ToolDisabled",
    "LinkConfidence" -> If[StringQ[Lookup[args, "sessionId", Null]] ||
      StringQ[Lookup[args, "batchId", Null]], "Explicit", "Heuristic"]|>], $Failed];
  (* V2 (文書 12 の 5 章、2026-11-12): 理由に加えて、次に取れる手段を返す *)
  iMCPError[tool <> " is disabled on this server (SourceVault A-1: file writes need an owner " <>
    "ticket, which is not available yet). The call was recorded" <>
    If[AssociationQ[rec] && StringQ[Lookup[rec, "CallId", Null]], " as " <> rec["CallId"], ""] <>
    ". What you can do: put the content you wanted to write into your answer, so that the owner can save it. Do not retry."]];
iSVMCPDenyDisabledTool[tool_, _] := iMCPError[ToString[tool] <> " is disabled on this server."];

(* ============================================================
   Universal MCP Access -- model AccessProfile (universal spec §2.5 / §17.7)
   Phase A/C / Increment 7。AccessProfileRef 方式: profile 本体は PrivateVault/config に保存し
   (machine 間共有・GitHub 非公開)、registry には ref のみ。SourceVaultResolvePromptDeliveryProfile (Inc4)
   と access request の ceiling 解決に使う。scope の search/get への enforcement 配線は後続 increment。
   ============================================================ *)

iSVPrivateVaultDir[] := With[{r = Quiet @ SourceVault`SourceVaultRoot["PrivateVault"]},
  If[StringQ[r], r, $Failed]];
iSVAccessProfilesFile[] := With[{r = iSVPrivateVaultDir[]},
  If[StringQ[r], FileNameJoin[{r, "config", "mcp-access-profiles.json"}], $Failed]];

iSVNormalizeScopePolicy[s_] := Module[{sc = If[AssociationQ[s], s, <||>]},
  <|"RequireAccessTags" -> Lookup[sc, "RequireAccessTags", {}],
    "AllowAccessTags" -> Lookup[sc, "AllowAccessTags", All],
    "DenyAccessTags" -> Lookup[sc, "DenyAccessTags", {}],
    "Untagged" -> Lookup[sc, "Untagged", "MetadataOnly"]|>];

iSVAPId[provider_, intent_, modelId_] :=
  ToLowerCase[ToString[provider]] <> ":" <> ToString[intent] <> ":" <> ToString[modelId];

iSVNormalizeAccessProfile[provider_String, intent_String, modelId_String, p_Association] := <|
  "ProfileId" -> iSVAPId[provider, intent, modelId],
  "Provider" -> provider, "ModelIntent" -> intent, "ModelId" -> modelId,
  "EndpointRef" -> Lookup[p, "EndpointRef", Missing[]],
  "TrustDomain" -> Lookup[p, "TrustDomain", iSVClassifyTrustDomain[provider]],
  "MaxAccessLevel" -> With[{m = Lookup[p, "MaxAccessLevel", Missing[]]},
    If[NumericQ[m], N[m],
      If[MemberQ[{"Cloud", "Unknown"}, iSVClassifyTrustDomain[provider]], 0.49, 1.0]]],
  "AllowedSinks" -> Lookup[p, "AllowedSinks", {"LocalOnly", "MCPResponse"}],
  "AllowedOperations" -> Lookup[p, "AllowedOperations", {"Search", "ReadSummary", "ReadContext"}],
  "AllowedProjections" -> Lookup[p, "AllowedProjections", {"metadata", "summary", "snippet"}],
  "DeniedProjections" -> Lookup[p, "DeniedProjections", {"raw", "downloadOriginal"}],
  "ScopePolicy" -> iSVNormalizeScopePolicy[Lookup[p, "ScopePolicy", <||>]],
  "PurposeAllowed" -> Lookup[p, "PurposeAllowed", All],
  "RequireGrantFor" -> Lookup[p, "RequireGrantFor", {"body", "raw", "notebookCell", "mailBody"}],
  "Audit" -> Lookup[p, "Audit", <|"LogLevel" -> "DecisionOnly"|>],
  "CreatedAtUTC" -> iSVUTCNowString[]|>;

(* profile 未登録時の default。MaxAccessLevel = trust-domain cap なので既存 ceiling を変えない。 *)
iSVDefaultAccessProfile[provider_, intent_, modelId_, trustDomain_] := <|
  "ProfileId" -> iSVAPId[provider, intent, modelId],
  "Provider" -> provider, "ModelIntent" -> intent, "ModelId" -> modelId,
  "TrustDomain" -> trustDomain,
  "MaxAccessLevel" -> If[MemberQ[{"Cloud", "Unknown"}, trustDomain], 0.49, 1.0],
  "AllowedProjections" -> {"metadata", "summary", "snippet"},
  "DeniedProjections" -> {"raw", "downloadOriginal"},
  "ScopePolicy" -> <|"RequireAccessTags" -> {}, "AllowAccessTags" -> All,
    "DenyAccessTags" -> {"NoExternal", "StudentPrivate", "Personal"}, "Untagged" -> "MetadataOnly"|>,
  "RequireGrantFor" -> {"body", "raw", "notebookCell", "mailBody"}|>;

iSVLoadAccessProfiles[] := With[{path = iSVAccessProfilesFile[]},
  If[StringQ[path], With[{a = iSVReadJSONFile[path]}, If[AssociationQ[a], a, <||>]], <||>]];

SourceVaultSetModelAccessProfile[provider_String, intent_String, modelId_String, profile_Association] :=
  Module[{norm, all, path},
    norm = iSVNormalizeAccessProfile[provider, intent, modelId, profile];
    path = iSVAccessProfilesFile[];
    If[! StringQ[path], Return[Failure["PrivateVaultUnresolved", <|"Key" -> "PrivateVault"|>]]];
    all = iSVReadJSONFile[path]; If[! AssociationQ[all], all = <||>];
    all[norm["ProfileId"]] = norm;
    If[iSVWriteJSONFile[path, all] === $Failed, Return[Failure["AccessProfileWriteFailed", <||>]]];
    norm];

SourceVaultGetModelAccessProfile[provider_String, intent_String, modelId_String] :=
  Lookup[iSVLoadAccessProfiles[], iSVAPId[provider, intent, modelId],
    Missing["AccessProfileNotFound"]];

SourceVaultListModelAccessProfiles[] := Keys[iSVLoadAccessProfiles[]];

SourceVaultResolveAccessProfile[request_Association] := Module[
  {provider, intent, modelId, td, all, exact, wild, prof, src},
  provider = ToString @ Lookup[request, "Provider", Lookup[request, "provider", "unknown"]];
  intent = ToString @ Lookup[request, "ModelIntent", Lookup[request, "modelIntent", "default"]];
  modelId = ToString @ Lookup[request, "ModelId", Lookup[request, "modelId", "unknown"]];
  td = With[{t = Lookup[request, "TrustDomain", Missing[]]},
    If[StringQ[t], t, iSVClassifyTrustDomain[provider]]];
  all = iSVLoadAccessProfiles[]; If[! AssociationQ[all], all = <||>];
  exact = Lookup[all, iSVAPId[provider, intent, modelId], Missing[]];
  wild = Lookup[all, iSVAPId[provider, intent, "*"],
    Lookup[all, iSVAPId[provider, "*", "*"], Missing[]]];
  {prof, src} = Which[
    AssociationQ[exact], {exact, "Exact"},
    AssociationQ[wild], {wild, "Wildcard"},
    True, {iSVDefaultAccessProfile[provider, intent, modelId, td], "Default"}];
  <|"AccessProfileRef" -> Lookup[prof, "ProfileId", iSVAPId[provider, intent, modelId]],
    "Source" -> src, "Profile" -> prof|>];

(* ============================================================
   Universal MCP Access -- search 契約層 (universal spec §5 / §6 / §8)
   Phase B / Increment 1。純関数 (SearchSpec/SearchResult 正規化 + 返却 render)。
   実 adapter 接続・release gate 適用は Phase B Inc2 以降。
   ============================================================ *)

(* ---- SearchSpec 正規化 (§5.1) ---- *)
SourceVaultNormalizeSearchSpec[spec_Association] := Module[
  {kinds, scope, filters, ret, accessLevelMax},
  kinds = Lookup[spec, "kinds", {"all"}];
  If[! ListQ[kinds] || kinds === {}, kinds = {"all"}];
  If[MemberQ[kinds, "all"], kinds = {"all"}];  (* all は個別指定を上書き *)
  scope = Lookup[spec, "scope", <||>]; If[! AssociationQ[scope], scope = <||>];
  (* 既定を補完しつつ、index 指定 (pdfIndexProfile / index / collection) 等の追加 key は保持する *)
  scope = Join[<|
    "releaseContext" -> None, "topicTags" -> {}, "objectRefs" -> {},
    "requireAccessTags" -> {}, "denyAccessTags" -> {}, "untagged" -> "MetadataOnly"|>,
    scope];
  filters = Lookup[spec, "filters", <||>]; If[! AssociationQ[filters], filters = <||>];
  accessLevelMax = iSVCoalesceLevel[
    Lookup[filters, "accessLevelMax", Automatic], Lookup[filters, "privacyMax", Automatic]];
  filters = Join[filters, <|"accessLevelMax" -> accessLevelMax|>];
  ret = Lookup[spec, "return", <||>]; If[! AssociationQ[ret], ret = <||>];
  ret = <|
    "format" -> Lookup[ret, "format", "compactText"],
    "includeSnippets" -> TrueQ[Lookup[ret, "includeSnippets", True]],
    "includeMetadata" -> TrueQ[Lookup[ret, "includeMetadata", True]],
    "maxCharsPerResult" -> Lookup[ret, "maxCharsPerResult", 800]|>;
  <|
    "query" -> ToString @ Lookup[spec, "query", ""],
    "kinds" -> kinds, "scope" -> scope,
    "targetFields" -> Lookup[spec, "targetFields", {"title", "metadata", "summary"}],
    "methods" -> Lookup[spec, "methods", {"keyword", "metadata"}],
    "filters" -> filters,
    "limit" -> Lookup[spec, "limit", 20], "offset" -> Lookup[spec, "offset", 0],
    "sortBy" -> Lookup[spec, "sortBy", "score"], "return" -> ret,
    "purpose" -> Lookup[spec, "purpose", Missing[]],
    "sessionGrant" -> Lookup[spec, "sessionGrant", None]
  |>
];

(* ---- SearchResult 正規化 (§6) ---- *)
iSVTrunc[Missing[r___], _] := Missing[r];
iSVTrunc[s_String, n_Integer] := If[StringLength[s] > n, StringTake[s, n] <> "\[Ellipsis]", s];
iSVTrunc[x_, _] := x;

iSVResultId[uri_String] := "res-" <> StringTake[IntegerString[Hash[uri, "SHA256"], 16, 64], -12];
iSVResultId[_] := "res-unknown";

(* 匿名化拡張の系譜参照キー: 低 PL projection には決して出さない (anonymize spec §15.3)。
   AccessTags は scope gate に必要なので blocklist に含めない。 *)
$iSVLineageProjectionBlocklist = {"OriginRef", "OriginRefs", "MapRef",
  "LineageManifestRef", "ArtifactBindingRef", "SourceUnitID", "DerivedUnitID",
  "PublicationRef", "EvaluationPlanManifestRef", "EvaluationResultManifestRef",
  "ContentRef", "ProfileRef", "BindingDigest"};

Options[SourceVaultNormalizeSearchResult] = {
  "Adapter" -> Missing[], "Kind" -> Missing[], "ReleasedProjection" -> "metadata",
  "IncludeSnippets" -> True, "IncludeMetadata" -> True, "MaxChars" -> 800};
SourceVaultNormalizeSearchResult[row_Association, OptionsPattern[]] := Module[
  {uri, maxc, inclSnip, inclMeta},
  maxc = OptionValue["MaxChars"];
  inclSnip = TrueQ[OptionValue["IncludeSnippets"]];
  inclMeta = TrueQ[OptionValue["IncludeMetadata"]];
  uri = Which[
    StringQ[Lookup[row, "URI", Null]], SourceVaultCanonicalURI[row["URI"]],
    StringQ[Lookup[row, "ObjectRef", Null]], SourceVaultCanonicalURI[row["ObjectRef"]],
    True, SourceVaultURIForObject[row]];
  If[MissingQ[uri], uri = Missing["NoURI"]];
  <|
    "ResultId" -> ToString @ Lookup[row, "ResultId", iSVResultId[uri]],
    "ObjectRef" -> uri, "URI" -> uri,
    "Adapter" -> OptionValue["Adapter"],
    "Kind" -> Lookup[row, "Kind", OptionValue["Kind"]],
    "Title" -> Lookup[row, "Title", Missing["NotReleased"]],
    "Summary" -> iSVTrunc[Lookup[row, "Summary", Missing["NotReleased"]], maxc],
    "Snippet" -> If[inclSnip, iSVTrunc[Lookup[row, "Snippet", Missing["NotReleased"]], maxc],
      Missing["NotRequested"]],
    "Citation" -> Lookup[row, "Citation", <||>],
    "Score" -> Lookup[row, "Score", Missing["NotScored"]],
    "MatchedFields" -> Lookup[row, "MatchedFields", {}],
    (* metadata 非要求でも AccessTags は scope gate (§2.6) のため必ず保持する。
       匿名化拡張の系譜参照 (OriginRef/MapRef/LineageManifestRef/SourceUnitID/
       DerivedUnitID 等) は低 PL projection に決して出さない (anonymize spec §15.3)。
       inclMeta=True でも strip する二重防御。 *)
    "Metadata" -> With[{md = With[{m = Lookup[row, "Metadata", <||>]},
        If[AssociationQ[m], KeyDrop[m, $iSVLineageProjectionBlocklist], <||>]]},
      If[inclMeta, md,
        With[{at = Lookup[md, "AccessTags", Missing[]]},
          If[MissingQ[at], Missing["NotRequested"], <|"AccessTags" -> at|>]]]],
    "Privacy" -> <|
      "Level" -> Lookup[row, "PrivacyLevel", Missing["Hidden"]],
      "Class" -> Lookup[row, "PrivacyClass", "Private"],
      "ReleasedProjection" -> OptionValue["ReleasedProjection"]|>,
    "Access" -> <|
      "Decision" -> Lookup[row, "Decision", "Permit"],
      "Why" -> Lookup[row, "Why", {}],
      "AccessHandle" -> Lookup[row, "AccessHandle", None]|>,
    "Provenance" -> <|
      "RequestTimeGateReevaluated" -> TrueQ[Lookup[row, "RequestTimeGateReevaluated", False]],
      "PolicyDigestAtRequest" -> Lookup[row, "PolicyDigestAtRequest", Missing[]]|>
  |>
];

(* ---- 返却 render (§8) ---- *)
iSVDispStr[Missing[___]] := "";
iSVDispStr[None] := "";
iSVDispStr[s_String] := s;
iSVDispStr[x_] := ToString[x];

(* 参照表示: canonical URI を優先、無ければ Citation.url (web 候補など外部 URL) *)
iSVResultRef[r_Association] := Module[{ref},
  ref = iSVDispStr[Lookup[r, "ObjectRef", Lookup[r, "URI", ""]]];
  If[ref === "", ref = iSVDispStr[Lookup[Lookup[r, "Citation", <||>], "url", ""]]];
  ref];

iSVRenderCompact[results_List] := StringRiffle[
  MapIndexed[Function[{r, i},
    Module[{title, snip, ref, dec},
      title = iSVDispStr[Lookup[r, "Title", ""]];
      snip = iSVDispStr[Lookup[r, "Snippet", ""]];
      ref = iSVResultRef[r];
      dec = iSVDispStr[Lookup[Lookup[r, "Access", <||>], "Decision", ""]];
      ToString[First[i]] <> ". " <> title <>
        If[ref =!= "", "\n   " <> ref, ""] <>
        If[snip =!= "", "\n   " <> snip, ""] <>
        If[dec =!= "" && dec =!= "Permit", "\n   [access: " <> dec <> "]", ""]]],
    results], "\n\n"];

iSVRenderRefs[results_List] := StringRiffle[
  MapIndexed[Function[{r, i},
    ToString[First[i]] <> ". " <> iSVResultRef[r] <>
      With[{lbl = iSVDispStr[Lookup[Lookup[r, "Citation", <||>], "label", ""]]},
        If[lbl =!= "", "  " <> lbl, ""]]],
    results], "\n"];

SourceVaultRenderSearchResults[results_List, format_String] := Switch[format,
  "structuredJson", results,
  "referencesOnly", iSVRenderRefs[results],
  _, iSVRenderCompact[results]];

(* JSON-safe 化 (Missing/None/Automatic -> Null, DateObject -> ISO)。structuredJson の前段。 *)
iSVJSONSafe[a_Association] := Map[iSVJSONSafe, a];
iSVJSONSafe[l_List] := iSVJSONSafe /@ l;
iSVJSONSafe[Missing[___]] := Null;
iSVJSONSafe[None] := Null;
iSVJSONSafe[Automatic] := Null;
iSVJSONSafe[d_DateObject] := DateString[d, "ISODateTime"];
iSVJSONSafe[s_String] := s;
iSVJSONSafe[b : (True | False | Null)] := b;
iSVJSONSafe[x_?NumericQ] := x;
iSVJSONSafe[x_] := ToString[x];

(* ============================================================
   Universal MCP Access -- search orchestration + search adapter
   (universal spec §11.1 / §10.2)。Phase B / Increment 2。
   ============================================================ *)

(* ---- search adapter: 既存 SourceVaultSearch (release gate 内蔵) に接続 ---- *)
(* SourceVaultSearch row -> universal SearchResult の共通 key へ写像。raw path は持ち込まない。 *)
(* #3: pdfGetChunk 用 collection 名を scope から解決 (servicemanager iWebProfileCollection と同型)。 *)
iSVPdfCollectionForScope[scope_Association] := Module[{coll, prof, p, cr},
  coll = Lookup[scope, "collection", Automatic];
  If[StringQ[coll] && coll =!= "", Return[coll]];
  prof = Lookup[scope, "pdfIndexProfile", Automatic];
  If[! StringQ[prof], Return["default"]];
  p = Quiet @ Check[SourceVault`SearchIndexPrivate`iResolve["PDFIndexProfile", prof], $Failed];
  If[! AssociationQ[p], Return["default"]];
  cr = Lookup[p, "CollectionRoot", Automatic];
  If[StringQ[cr] && cr =!= "", cr, "default"]];

(* native row は durable な SourceVaultObjectId を object URI に。legacy PDF chunk は整数 index を
   collection 込みで chunk URI に (sv://chunk/<collection>:<index>) → sourcevault_get で解決/本文取得可。 *)
iSVSearchRowURI[r_Association, coll_String : "default"] := Module[{cid, oid, ci},
  cid = ToString @ Lookup[r, "ChunkId", "?"];
  oid = Lookup[r, "SourceVaultObjectId", Missing[]];
  ci = Quiet @ Check[ToExpression[cid], $Failed];
  Which[
    StringQ[oid] && oid =!= "", SourceVaultBuildURI["object", oid],
    IntegerQ[ci], SourceVaultBuildURI["chunk", coll <> ":" <> ToString[ci]],
    cid =!= "?" && cid =!= "", SourceVaultBuildURI["chunk", cid],
    True, Missing["NoURI"]]];

iSVSearchAdapterSearch[spec_Association, accessRequest_Association] := Module[
  {scope, rc, q, lim, prof, idx, coll, chunkColl, opts, rows, methods, bm25Idx, grp, gs},
  scope = Lookup[spec, "scope", <||>]; If[! AssociationQ[scope], scope = <||>];
  (* scope.group: 登録済み search group (SourceVaultRegisterSearchGroup) から
     releaseContext / pdfIndexProfile を解決する (明示指定があればそちら優先)。 *)
  grp = Lookup[scope, "group", None];
  If[StringQ[grp] && ! StringQ[Lookup[scope, "releaseContext", None]],
    gs = Quiet @ Check[SourceVault`SourceVaultSearchGroupSpec[grp], $Failed];
    If[AssociationQ[gs],
      scope = Join[<|"pdfIndexProfile" -> grp|>, scope,
        <|"releaseContext" -> Lookup[gs, "ReleaseContext", grp]|>]]];
  rc = Lookup[scope, "releaseContext", None];
  If[! StringQ[rc], Return[{}]];  (* §10.2: release context 必須。無ければ fail-closed で空。 *)
  chunkColl = iSVPdfCollectionForScope[scope];  (* chunk URI / 後続 pdfGetChunk 用 collection 名 *)
  q = ToString @ Lookup[spec, "query", ""];
  lim = Lookup[spec, "limit", 20];
  (* どの index を引くか: PDFIndexProfile (例 "student-handbook") / native Index / Collection *)
  prof = Lookup[scope, "pdfIndexProfile", Automatic];
  idx = Lookup[scope, "index", Automatic];
  coll = Lookup[scope, "collection", Automatic];
  (* §8.2: methods に "bm25" があれば KeywordBM25V1 index を選ぶ。明示 scope.index が最優先、
     無ければ scope.bm25Index、それも無ければ context 慣習 "<rc>-bm25"。実際の BM25/bigram は
     index の IndexKind で iNativeSearch が dispatch する (method は advisory)。 *)
  methods = Lookup[spec, "methods", {"keyword"}];
  If[ListQ[methods] && MemberQ[methods, "bm25"] && ! StringQ[idx],
    bm25Idx = Lookup[scope, "bm25Index", Automatic];
    idx = If[StringQ[bm25Idx], bm25Idx, rc <> "-bm25"]];
  opts = {"ReleaseContext" -> rc, "Limit" -> lim,
    If[StringQ[prof], "PDFIndexProfile" -> prof, Nothing],
    If[StringQ[idx], "Index" -> idx, Nothing],
    If[StringQ[coll], "Collection" -> coll, Nothing]};
  (* 注意: Check[expr, $Failed] は expr が message を出しただけで $Failed を返す
     (戻り値が正常でも)。SourceVaultSearch は一部 deny 等で warning message を出すため、
     Check を使うと valid な結果を取りこぼす。message 表示は Quiet で抑え、成否は型で判定する。 *)
  rows = Quiet @ SourceVault`SourceVaultSearch[q, Sequence @@ opts];
  If[! ListQ[rows], Return[{}]];
  Function[r, <|
    "URI" -> iSVSearchRowURI[r, chunkColl], "Kind" -> "search",
    "Title" -> Lookup[Lookup[r, "Citation", <||>], "Title", Missing["NotReleased"]],
    "Snippet" -> Lookup[r, "Snippet", Missing["NotReleased"]],
    "Citation" -> Lookup[r, "Citation", <||>],
    "Score" -> Lookup[r, "Score", Missing["NotScored"]],
    "MatchedFields" -> {"snippet"},
    "Metadata" -> <|"EvidenceRef" -> Lookup[r, "EvidenceRef", Missing[]],
      "SourceVaultObjectId" -> Lookup[r, "SourceVaultObjectId", Missing[]],
      "RetrievalKind" -> Lookup[r, "RetrievalKind", Missing[]]|>,
    (* 2026-12-26: PDFIndex の行が秘匿 (0.5 超) なら値を載せ、下の関所にクラウド宛の行を落とさせる *)
    If[! StringQ[idx] && ! TrueQ[Lookup[r, "PrivacyLevel", 0.] <= 0.5], "PrivacyLevel" -> With[{p = Lookup[r, "PrivacyLevel"]}, If[NumericQ[p], p, 1.0]], Nothing],
    "PrivacyClass" -> "Mixed",
    "Decision" -> Lookup[r, "ReleaseDecision", "Permit"],
    "RequestTimeGateReevaluated" -> TrueQ[Lookup[r, "RequestTimeGateReevaluated", False]],
    "PolicyDigestAtRequest" -> Lookup[r, "PolicyDigestAtRequest", Missing[]],
    "Why" -> Lookup[r, "Why", {}]|>] /@ rows
];

(* #3: search/PDF chunk の単一 URI 解決 + 本文 (chunk 全文) 解放。
   chunk URI = sv://chunk/<collection>:<index> (index は安定整数; pdfGetChunk で全文取得)。
   resolve は identity(metadata)のみ、本文は ReadBody (grant 必須・非cloud)。
   chunk が grant scope (AllowedObjectRefs) に在ることが arbitrary chunk 取得を防ぐ。
   PDFIndex は service-loadable なので、本文も local sink へなら service kernel で供給可。 *)
iSVPdfChunkParse[parsed_Association] := Module[{id, parts, idx, coll},
  If[Lookup[parsed, "Namespace", ""] =!= "chunk", Return[$Failed]];
  id = ToString @ Lookup[parsed, "Id", ""];
  parts = StringSplit[id, ":"];
  If[Length[parts] < 2, Return[$Failed]];
  idx = Quiet @ Check[ToExpression[Last[parts]], $Failed];
  If[! IntegerQ[idx], Return[$Failed]];
  coll = StringRiffle[Most[parts], ":"];
  <|"Collection" -> If[coll === "", "default", coll], "ChunkIndex" -> idx|>];

iSVPdfOwnsURIQ[parsed_Association] := AssociationQ[iSVPdfChunkParse[parsed]];

iSVPdfChunkResolve[parsed_Association, accessRequest_Association] := Module[{p},
  p = iSVPdfChunkParse[parsed];
  If[! AssociationQ[p], Return[Missing["NotChunkURI"]]];
  (* identity のみ。citation/Title は元の検索結果側にある (chunkIndex からは引けない)。
     PrivacyLevel は載せない → B3 は identity metadata を permit。本文は ReadBody で grant gate。 *)
  <|"Kind" -> "search", "Title" -> Missing["UseSearchResultCitation"],
    "Citation" -> <|"label" -> "PDF chunk " <> ToString[p["ChunkIndex"]] <> " @" <> p["Collection"]|>,
    "MatchedFields" -> {},
    "Metadata" -> <|"Collection" -> p["Collection"], "ChunkIndex" -> p["ChunkIndex"]|>,
    "PrivacyClass" -> "Mixed"|>];

iSVPdfReadBodyReadyQ[] := Length[DownValues[PDFIndex`pdfGetChunk]] > 0;

(* ---- chunk -> 所属ドキュメントの privacy 解決 (公開ドキュメント判定の根拠) ----
   PDFIndex は ingest 時にドキュメント単位で "privacy" と "storageType" を確定させ、
   privacy > 0.5 のものだけ pdfindex_private/ に置く。公開ドキュメントの索引は
   claude_attachments/pdfindex/ (= クラウド LLM 処理可を前提とした置き場) に入る。
   この **doc 単位の宣言が本文公開可否の正本** なので、chunk からその doc meta を引いて
   判定する (collection 単位や search group の AssignPrivacyLevel では判定しない:
   collection には公開/非公開が混在しうる)。
   pdfLoadIndex は collection ごとにキャッシュされ、本文取得 (pdfGetChunk) が同じ
   index を必ずロードするので追加コストは無い。PDFIndex 未ロード / chunk 不明 /
   doc meta 不明はすべて Missing を返し、呼び出し側で fail-closed に倒す。 *)
iSVPdfChunkDocMeta[coll_String, ci_Integer] := Module[{idx, chunks, docs, did},
  If[! iSVPdfReadBodyReadyQ[], Return[Missing["PDFIndexUnavailable"]]];
  idx = Quiet @ Check[PDFIndex`pdfLoadIndex[coll], $Failed];
  If[! MatchQ[idx, _PDFIndex`PDFIndexObject], Return[Missing["IndexUnavailable"]]];
  chunks = Quiet @ Check[idx["chunks"], $Failed];
  If[! ListQ[chunks] || ci < 1 || ci > Length[chunks], Return[Missing["ChunkNotFound"]]];
  did = ToString @ Lookup[chunks[[ci]], "docId", ""];
  If[did === "", Return[Missing["DocIdUnknown"]]];
  docs = Quiet @ Check[idx["docs"], $Failed];
  If[! ListQ[docs], Return[Missing["DocsUnavailable"]]];
  SelectFirst[docs,
    AssociationQ[#] && ToString[Lookup[#, "docId", ""]] === did &,
    Missing["DocMetaNotFound"]]];
iSVPdfChunkDocMeta[___] := Missing["NotChunkURI"];

(* 公開ドキュメント判定の閾値。既定 0.0 = 「完全公開と宣言されたものだけ」。
   PDFIndex の private 振り分けは 0.5 超なので、0.3 等の中間値は公開扱いにしない。 *)
If[! NumericQ[$svPdfPublicBodyMaxLevel], $svPdfPublicBodyMaxLevel = 0.0];

(* doc meta が「公開刊行物」を宣言しているか。privacy 数値と storageType の両方を要求する
   (どちらか欠落・非数値なら False = grant 必須)。 *)
iSVPdfDocPublicQ[m_Association] := Module[{p, st},
  p = Lookup[m, "privacy", Missing[]];
  st = ToString @ Lookup[m, "storageType", "private"];
  NumericQ[p] && N[p] <= $svPdfPublicBodyMaxLevel && st === "public"];
iSVPdfDocPublicQ[_] := False;

(* adapter hook "BodyGrantRequired": chunk の所属 doc が公開宣言済みなら False
   (grant 不要 = release gate のみ)。判定不能はすべて True (grant 必須) に倒す。 *)
iSVPdfChunkBodyGrantRequiredQ[parsed_Association, view_, accessRequest_] := Module[{p},
  If[view =!= "body", Return[True]];
  p = iSVPdfChunkParse[parsed];
  If[! AssociationQ[p], Return[True]];
  ! iSVPdfDocPublicQ[iSVPdfChunkDocMeta[p["Collection"], p["ChunkIndex"]]]];
iSVPdfChunkBodyGrantRequiredQ[___] := True;

(* grant_ は非 Association (公開 doc 経路の None) も受ける。grant 検証は呼び出し側が済ませている。
   公開 doc のときは Privacy.Level / Title / Citation も返し、監査 (MaxReleasedPrivacy) と
   引用が実際の doc meta に基づくようにする。
   引数 pattern を grant_Association から grant_ へ広げたので、旧定義が同一カーネルに残ると
   grant 経路で旧 rule が先に match してしまう。再ロード時に明示的に消す。 *)
Quiet @ ClearAll[iSVPdfChunkReadBody];
iSVPdfChunkReadBody[parsed_Association, grant_, accessRequest_Association, view_ : "body"] :=
  Module[{p, full, meta, out},
    If[! iSVPdfReadBodyReadyQ[], Return[Missing["PDFIndexUnavailable"]]];
    p = iSVPdfChunkParse[parsed];
    If[! AssociationQ[p], Return[Missing["NotChunkURI"]]];
    full = Quiet @ Check[PDFIndex`pdfGetChunk[p["ChunkIndex"], p["Collection"]], $Failed];
    If[! (StringQ[full] && StringTrim[full] =!= ""), Return[Missing["ChunkNotFound"]]];
    out = <|"Body" -> full, "Kind" -> "pdfchunk"|>;
    meta = iSVPdfChunkDocMeta[p["Collection"], p["ChunkIndex"]];
    If[iSVPdfDocPublicQ[meta],
      out = Join[out, <|
        "Privacy" -> <|"Level" -> N @ Lookup[meta, "privacy", 0.0]|>,
        "Title" -> ToString @ Lookup[meta, "title", ""],
        "Citation" -> <|"label" -> ToString @ Lookup[meta, "title", ""],
          "chunk" -> p["ChunkIndex"], "docId" -> ToString @ Lookup[meta, "docId", ""]|>|>]];
    out];

(* ---- web adapter: 既存 SourceVaultWebSearch (SearXNG 候補) に接続 ---- *)
(* web 検索結果は外部 URL 候補 (未 ingest)。canonical sv:// object は持たず、URL は Citation に載せる。
   SourceVaultWebSearch は List でなく <|"Results"->{...}|> を返す点が search adapter と異なる。 *)
iSVUrlId[u_String] := StringTake[IntegerString[Hash[u, "SHA256"], 16, 64], -12];
iSVUrlId[_] := "unknown";

iSVWebAdapterSearch[spec_Association, accessRequest_Association] := Module[{q, lim, run, results},
  q = ToString @ Lookup[spec, "query", ""];
  lim = Lookup[spec, "limit", 20];
  run = Quiet @ SourceVault`SourceVaultWebSearch[q, "MaxResults" -> lim,
    "RequestChannel" -> "MCP", "InitiationType" -> "MCPIngest"];
  If[! AssociationQ[run], Return[{}]];   (* Failure (SearXNG 不可) → fail-closed で空 *)
  results = Lookup[run, "Results", {}];
  If[! ListQ[results], Return[{}]];
  Function[r, <|
    "URI" -> Missing["NotStored"],   (* 外部 URL 候補。ingest 後に sv://object/snapshot 化 *)
    "Kind" -> "web",
    "Title" -> Lookup[r, "Title", Missing["NotReleased"]],
    "Snippet" -> Lookup[r, "Snippet", Missing["NotReleased"]],
    "Citation" -> <|"label" -> Lookup[r, "Title", ""], "url" -> Lookup[r, "Url", ""]|>,
    "Score" -> Lookup[r, "Score", Missing["NotScored"]],
    "MatchedFields" -> {"title", "snippet"},
    "Metadata" -> <|"Url" -> Lookup[r, "Url", Missing[]], "Engine" -> Lookup[r, "Engine", Missing[]],
      "Rank" -> Lookup[r, "Rank", Missing[]], "PublishedDate" -> Lookup[r, "PublishedDate", Missing[]]|>,
    "PrivacyClass" -> "Public",
    "ResultId" -> "web-" <> iSVUrlId[Lookup[r, "Url", ""]]|>] /@ results
];

(* ---- eagle adapter: 既存 SourceVaultEagleSummaryRow (低漏洩 row) に接続 ---- *)
(* SummaryRow は "File" (ローカルパス) を含むが、結果には絶対に含めない (raw path 非返却 §1.2)。
   PrivacyLevel を載せるので B3 gate が cloud 宛の private item を自動で落とす。
   eagle は NBAccess/eagle ライブラリ依存 → headless では AvailableProbe で unavailable。 *)
(* SummaryRow → MCP SearchResult row。search/get 共用。"File" (ローカルパス) は除外。 *)
(* Eagle の user 管理 Tags + Folders を scope 用 AccessTags にする (§2.6: ローカル user 管理 metadata)。
   暗号認証ではないが local 自己管理データなので scope filtering の信頼ソースにできる。
   SummaryRow の Tags はカンマ結合 string (SourceVault_eagle.wl: StringRiffle[..,", "]) なので
   string/list の両方を吸収する。 *)
iSVEGTagsToList[x_] := Which[
  ListQ[x], Cases[x, _String],
  StringQ[x], Select[StringTrim /@ StringSplit[x, ","], # =!= "" &],
  True, {}];
iSVEagleAccessTags[r_Association] := DeleteDuplicates @ Join[
  iSVEGTagsToList[Lookup[r, "Tags", {}]],
  iSVEGTagsToList[Lookup[r, "Folders", {}]]];

iSVEagleRowToResult[r_Association] := Module[{id = ToString @ Lookup[r, "Id", ""]},
  <|
  "URI" -> If[id =!= "", SourceVaultBuildURI["object", "eagle-" <> id], Missing["NoURI"]],
  "Kind" -> "eagle",
  "Title" -> Lookup[r, "Title", Missing["NotReleased"]],
  "Summary" -> Lookup[r, "Summary", Missing["NotReleased"]],
  "Citation" -> <|"label" -> Lookup[r, "Title", ""], "url" -> Lookup[r, "URL", ""]|>,
  "Score" -> Missing["NotScored"],
  "MatchedFields" -> {"title", "annotation", "tags"},
  (* 低漏洩 metadata のみ。"File" (ローカルパス) は意図的に除外。AccessTags を scope gate 用に surface。 *)
  "Metadata" -> <|"Ext" -> Lookup[r, "Ext", Missing[]], "Size" -> Lookup[r, "Size", Missing[]],
    "Tags" -> Lookup[r, "Tags", Missing[]], "Folders" -> Lookup[r, "Folders", Missing[]],
    "AccessTags" -> iSVEagleAccessTags[r], "AccessTagsTrust" -> "Managed",
    "Date" -> Lookup[r, "Date", Missing[]], "Annotation" -> Lookup[r, "Annotation", Missing[]],
    "Authors" -> Lookup[r, "Authors", Missing[]], "Published" -> Lookup[r, "Published", Missing[]]|>,
  "PrivacyLevel" -> Lookup[r, "PrivacyLevel", Missing["Hidden"]],
  "PrivacyClass" -> "Private",
  "ResultId" -> "eagle-" <> If[id =!= "", id, iSVUrlId[ToString[r]]]|>];

iSVEagleAdapterSearch[spec_Association, accessRequest_Association] := Module[{q, lim, items, rows},
  q = ToString @ Lookup[spec, "query", ""];
  lim = Lookup[spec, "limit", 20];
  items = Quiet @ SourceVault`SourceVaultEagleSearch[q, "Limit" -> lim];
  If[! ListQ[items], Return[{}]];
  rows = Select[(Quiet @ SourceVault`SourceVaultEagleSummaryRow[#] &) /@ items, AssociationQ];
  iSVEagleRowToResult /@ rows
];

(* Phase C2: sv://object/eagle-<id> を Eagle item metadata から解決 (原本ファイルは開かない)。 *)
iSVEagleAdapterResolve[parsed_Association, accessRequest_Association] := Module[{seg, eid, item, row},
  seg = ToString @ Lookup[parsed, "Id", ""];
  If[! StringStartsQ[seg, "eagle-"], Return[Missing["NotEagleURI"]]];
  eid = StringDrop[seg, StringLength["eagle-"]];
  If[eid === "", Return[Missing["NoId"]]];
  item = Quiet @ SourceVault`SourceVaultEagleItem[eid];
  If[! AssociationQ[item], Return[Missing["NotFound"]]];
  row = Quiet @ SourceVault`SourceVaultEagleSummaryRow[item];
  If[! AssociationQ[row], Return[Missing["NotFound"]]];
  iSVEagleRowToResult[row]
];

iSVEagleOwnsURIQ[parsed_Association] :=
  Lookup[parsed, "Namespace", ""] === "object" &&
    StringQ[Lookup[parsed, "Id", Null]] && StringStartsQ[parsed["Id"], "eagle-"];

(* D3(eagle 拡張): body/context は原本から抽出テキストを返す (grant 必須・非cloud sink)。
   raw(原本ファイル)は LLM へ返さない (§906 raw path 非返却) → RawNotReleased。
   eagle ライブラリ依存 → headless/service では MainKernelOnly。grant 検証は呼び出し側で実施済。 *)
iSVEagleReadBodyReadyQ[] :=
  Length[DownValues[SourceVault`SourceVaultEagleExtractText]] > 0 &&
   Length[DownValues[SourceVault`SourceVaultEagleItem]] > 0;
iSVEagleAdapterReadBody[parsed_Association, grant_Association, accessRequest_Association, view_:"body"] :=
  Module[{seg, eid, ext},
    If[! iSVEagleReadBodyReadyQ[], Return[Missing["MainKernelOnly"]]];
    seg = ToString @ Lookup[parsed, "Id", ""];
    If[! StringStartsQ[seg, "eagle-"], Return[Missing["NotEagleURI"]]];
    eid = StringDrop[seg, StringLength["eagle-"]];
    If[eid === "", Return[Missing["NoId"]]];
    If[view === "raw", Return[Missing["RawNotReleased"]]];  (* 原本パスは返さない *)
    ext = Quiet @ SourceVault`SourceVaultEagleExtractText[eid, "MaxChars" -> 8000];
    If[AssociationQ[ext] && Lookup[ext, "Status", ""] === "OK" && StringQ[Lookup[ext, "Text", Null]],
      <|"Body" -> ext["Text"], "Kind" -> Lookup[ext, "Kind", Missing[]], "Chars" -> Lookup[ext, "Chars", Missing[]]|>,
      Missing["ExtractFailed"]]];

(* ---- mail adapter: ディスク上の軽量メタデータ索引 (.svmailidx) に接続 ---- *)
(* SourceVaultMailSearchIndex は snapshot 本体 (本文暗号文) をメモリへロードせず、
   shard sidecar の低漏洩メタ/サマリー行 (SummaryRow 形 + Summary) だけを走査する。
   → 年単位のメールを EnsureLoaded で常駐させなくても検索できる。
   本文 (body 復号)・添付は含めない (grant 必須, Phase D/E)。
   **mail は PL 欠落を 1.0 扱い (fail-closed)** にして B3 で確実に gate する。
   maildb 依存 (索引関数は main kernel のみ) → headless では AvailableProbe で unavailable。
   privacy gate は B3 (SourceVaultMCPReleaseGate) に一本化する (source 段の MaxPrivacy 前段
   フィルタは B3 の cloud-cap と同一閾値の二重チェックで冗長 + ReleaseGated 件数を曖昧にするため
   行わない)。索引はメタのみで安価なので、gate 後に公開結果が枯れないよう source は多めに取得し、
   最終的な limit は orchestration の post-gate Take が担う。
   索引が未生成だと 0 件 → SourceVaultMailRebuildMetadataIndex で一括生成 (保存時は自動更新)。 *)
(* 索引行 (SummaryRow 形 + Summary) → MCP SearchResult row。search/get 共用。 *)
iSVMailRowToResult[r_Association] := Module[{rid = Lookup[r, "RecordId", Missing[]], pl = Lookup[r, "PrivacyLevel", Missing[]]},
  <|
  "URI" -> If[StringQ[rid] && rid =!= "", SourceVaultBuildURI["record", rid], Missing["NoURI"]],
  "Kind" -> "mail",
  "Title" -> Lookup[r, "Subject", Missing["NotReleased"]],
  (* 低 PL (B3 が permit) の mail のみ要約を開示。eagle と挙動を揃える。
     PL>=0.5 は B3 が結果ごと gate するので要約も漏れない (§2.4: PL<0.5 は summary 可)。 *)
  "Summary" -> Lookup[r, "Summary", Missing["NotGenerated"]],
  "Citation" -> <|"label" -> iSVDispStr[Lookup[r, "Subject", ""]],
    "from" -> iSVDispStr[Lookup[r, "From", ""]], "date" -> iSVDispStr[Lookup[r, "Date", ""]]|>,
  "Score" -> Missing["NotScored"],
  "MatchedFields" -> {"subject"},
  (* 低漏洩 metadata のみ。body / 添付 / 復号は含めない。AccessTags は index が認証済みタグを
     surface していれば scope gate に使う (暗号 record の AAD 認証タグ; 無ければ {} = untagged)。 *)
  "Metadata" -> <|"From" -> Lookup[r, "From", Missing[]], "Date" -> Lookup[r, "Date", Missing[]],
    "Category" -> Lookup[r, "Category", Missing[]], "Deadline" -> Lookup[r, "Deadline", Missing[]],
    "Priority" -> Lookup[r, "Priority", Missing[]], "Attach" -> Lookup[r, "Attach", 0],
    "MBox" -> Lookup[r, "MBox", Missing[]], "BodyEncrypted" -> Lookup[r, "BodyEncrypted", Missing[]],
    "AccessTags" -> iSVEGTagsToList[Lookup[r, "AccessTags", Lookup[r, "Tags", {}]]],
    "AccessTagsTrust" -> "Authenticated"|>,
  (* fail-closed: PL 欠落は 1.0 (B3 で cloud 宛に必ず gate) *)
  "PrivacyLevel" -> If[NumericQ[pl], pl, 1.0],
  "PrivacyClass" -> "Private",
  "ResultId" -> "mail-" <> If[StringQ[rid], rid, iSVUrlId[ToString[r]]]|>];

iSVMailAdapterSearch[spec_Association, accessRequest_Association] := Module[
  {q, lim, srcLim, rows, filt, dateFrom, dateTo},
  q = ToString @ Lookup[spec, "query", ""];
  lim = Lookup[spec, "limit", 20];
  srcLim = If[IntegerQ[lim] && lim > 0, Max[5*lim, 100], 200];
  filt = Lookup[spec, "filters", <||>]; If[! AssociationQ[filt], filt = <||>];
  dateFrom = Lookup[filt, "dateFrom", Automatic];
  dateTo = Lookup[filt, "dateTo", Automatic];
  rows = Quiet @ SourceVault`SourceVaultMailSearchIndex[q,
    "DateFrom" -> dateFrom, "DateTo" -> dateTo,
    "SortBy" -> "Date", "SortOrder" -> "Desc", "Limit" -> srcLim];
  If[! ListQ[rows], Return[{}]];
  iSVMailRowToResult /@ Select[rows, AssociationQ]
];

(* Phase C: 単一 URI 解決。sv://record/<recordId> を索引から引く (本文はロードしない)。 *)
iSVMailAdapterResolve[parsed_Association, accessRequest_Association] := Module[{rid, row},
  rid = ToString @ Lookup[parsed, "Id", ""];
  If[rid === "", Return[Missing["NoId"]]];
  row = Quiet @ SourceVault`SourceVaultMailIndexGet[rid];
  If[! AssociationQ[row], Return[Missing["NotFound"]]];
  iSVMailRowToResult[row]
];

(* mail URI を所有するか: sv://record/svmail-... *)
iSVMailOwnsURIQ[parsed_Association] :=
  Lookup[parsed, "Namespace", ""] === "record" &&
    StringQ[Lookup[parsed, "Id", Null]] && StringStartsQ[parsed["Id"], "svmail-"];

(* D3: 本文解放 (grant 検証は呼び出し側 iSVMCPGetBody が実施済み)。
   maildb (LoadShard/SnapshotGet/DecryptBody) は main kernel のみ → service では MainKernelOnly。
   索引行の ShardKey で該当 shard を on-demand ロードし、snapshot の暗号化 body を復号して返す。 *)
iSVMailReadBodyReadyQ[] :=
  Length[DownValues[SourceVault`SourceVaultMailLoadShard]] > 0 &&
   Length[DownValues[SourceVault`SourceVaultMailSnapshotGet]] > 0 &&
   Length[DownValues[SourceVault`SourceVaultMailSnapshotDecryptBody]] > 0;
iSVMailAdapterReadBody[parsed_Association, grant_Association, accessRequest_Association, view_:"body"] :=
  Module[{rid, row, sk, snap, dec},
    If[! iSVMailReadBodyReadyQ[], Return[Missing["MainKernelOnly"]]];
    rid = ToString @ Lookup[parsed, "Id", ""];
    If[rid === "", Return[Missing["NoId"]]];
    row = Quiet @ SourceVault`SourceVaultMailIndexGet[rid];
    If[! AssociationQ[row], Return[Missing["NotFound"]]];
    sk = Lookup[row, "ShardKey", Missing[]];
    If[StringQ[sk], Quiet @ SourceVault`SourceVaultMailLoadShard[sk]];
    snap = Quiet @ SourceVault`SourceVaultMailSnapshotGet[rid];
    If[! AssociationQ[snap], Return[Missing["NotFound"]]];
    dec = Quiet @ SourceVault`SourceVaultMailSnapshotDecryptBody[snap];
    If[AssociationQ[dec] && Lookup[dec, "Status", ""] === "Ok",
      <|"Body" -> Lookup[dec, "Body", Missing[]], "RecordId" -> rid, "View" -> "body"|>,
      Missing["DecryptFailed"]]];

(* ---- adapter 選択 ---- *)
iSVAdapterMatchesKinds[name_String, kinds_List] := If[MemberQ[kinds, "all"], True,
  Module[{aspec = SourceVaultResolveMCPDataAdapter[name]},
    AssociationQ[aspec] &&
      (IntersectingQ[Lookup[aspec, "Kinds", {}], kinds] || MemberQ[kinds, name])]];

iSVAdapterAvailableSearchable[name_String] := Module[{aspec = SourceVaultResolveMCPDataAdapter[name]},
  AssociationQ[aspec] && iSVAdapterAvailableQ[aspec] &&
    TrueQ[Lookup[Lookup[aspec, "Capabilities", <||>], "Search", False]]];

(* ---- 重い読み取りを別カーネルで済ませておく継ぎ目 (2026-12-24) ----
   claudecode のローカル LLM のツールループは、ツールを FE のカーネルの中で実行する。横断検索は冷えていると 1 回で 16〜60 秒かかり
   (eagle 13 s・llmlog 9 s・packageapi 7 s・mail 6 s。メールのスレッド検索は索引作りに 42 s)、その間 FE が固まった (2026-12-24)。
   そこで、時間のかかる部分だけを作業用のサブカーネルで先に済ませ (iSVMCPToolPlan → iSVMCPWorkerRun)、FE のカーネルは結果の行を
   受け取って続きをする。release gate・検索フィルタ・unlisted の除外・来歴と PL の返し口は、今までどおりこのカーネルで行う。
   - $iSVMCPPrefetched: ツール 1 件の間だけ claudecode が Block で置く <|鍵 -> <|"Rows" -> …|> か <|"Failed" -> 理由|>|>。None = 使わない。
   - web は会話の状態 (関所) を使うので作業用カーネルに出さない。directive・filesystem などの軽いものも出さない。
   - 作業用カーネルで動くのは読み取りだけで、行・応答はここの gate を通るまでモデルに渡らない。 *)
If[! ValueQ[$iSVMCPPrefetched], $iSVMCPPrefetched = None];
$iSVMCPWorkerAdapters = {"eagle", "mail", "llmlog", "packageapi", "search"};
(* 本体ごと作業用カーネルで動かすツール: ローカルの索引を読むだけで、会話の状態 (関所) に触れないもの。CloudSafe / KB の gate は本体の中にある *)
$iSVMCPWorkerBodyTools = {"sourcevault_kb_answer", "sourcevault_mail_status", "sourcevault_mail_search_threads",
  "sourcevault_mail_thread", "sourcevault_oops_status", "sourcevault_oops_search_threads", "sourcevault_oops_thread"};
iSVMCPWorkKey[parts__] := Hash[{parts}, "SHA256", "HexString"];
iSVMCPPrefetchGet[key_String] := If[AssociationQ[$iSVMCPPrefetched],
  Lookup[$iSVMCPPrefetched, key, Missing["NotPrefetched"]], Missing["NotPrefetched"]];
(* 時間内に終わらなかった・作業用カーネルが落ちた種類を、0 件と取り違えさせない *)
iSVMCPPrefetchWarnings[adapters_List, spec_Association] := With[{bad = Select[adapters,
    With[{p = iSVMCPPrefetchGet[iSVMCPWorkKey["Search", #, spec]]}, AssociationQ[p] && KeyExistsQ[p, "Failed"]] &]},
  If[bad === {}, {}, {<|"Code" -> "KindsNotSearched (time limit or background failure; this is not a no-match)", "Values" -> bad|>}]];
(* ツール 1 件のうち、作業用カーネルに出す仕事の並び ({} = このカーネルでそのまま実行してよい) *)
iSVMCPToolPlan[name_String, args_Association] := Which[
  iSVMCPDisabledToolQ[name], {},
  name === "sourcevault_search",
    Module[{p = iSVMCPSearchPrepare[args, SourceVaultNormalizePrincipal[args], <||>, Automatic]},
      Function[a, <|"Key" -> iSVMCPWorkKey["Search", a, p["Spec"]], "Kind" -> "Search", "Adapter" -> a, "Limit" -> 120,   (* 冷えた eagle は 13〜60 秒。途中で切ると次も冷えたままになる *)
          "Spec" -> p["Spec"], "AccessRequest" -> p["AccessRequest"]|>] /@
        Select[p["Selected"], MemberQ[$iSVMCPWorkerAdapters, #] &]],
  MemberQ[$iSVMCPWorkerBodyTools, name],
    {<|"Key" -> iSVMCPWorkKey["Body", name, args], "Kind" -> "Body", "Tool" -> name, "Limit" -> 180, "Args" -> args|>},
  True, {}];
iSVMCPToolPlan[___] := {};
(* 作業用カーネルを起こしたときに先に読ませておくもの (最初の検索を待たせないため) *)
iSVMCPWarmPlan[] := With[{spec = SourceVaultNormalizeSearchSpec[<|"query" -> "SourceVault"|>]},
  Function[a, <|"Key" -> "warm-" <> a, "Kind" -> "Search", "Adapter" -> a, "Limit" -> 90, "Spec" -> spec, "AccessRequest" -> <||>|>] /@
    Select[Complement[$iSVMCPWorkerAdapters, {"search"}], iSVAdapterAvailableSearchable]];
(* 仕事 1 つを実行する (作業用カーネルの中で。使えないときは claudecode がこのカーネルで 1 つずつ呼ぶ)。
   ctx = <|"Principal", "SessionKey"|>: 主体と来歴の鍵は呼び出し元のものを使う *)
iSVMCPWorkerRun[work_Association, ctx_Association] :=
  Block[{SourceVault`$SourceVaultPrincipal = Lookup[ctx, "Principal", <|"Kind" -> "Model", "Channel" -> "claudecode:toolloop"|>],
      SourceVault`$SourceVaultProvSessionKey = Lookup[ctx, "SessionKey", None],
      SourceVault`$SourceVaultWebGuardSession = None, $iSVMCPPrefetched = None},
    Switch[Lookup[work, "Kind", ""],
      "Search",
        Module[{aspec = SourceVaultResolveMCPDataAdapter[work["Adapter"]], fn, rows},
          fn = If[AssociationQ[aspec], Lookup[aspec, "Search", None], None];
          If[fn === None, Return[<|"Failed" -> "AdapterMissing"|>, Module]];
          rows = Quiet @ fn[work["Spec"], work["AccessRequest"]];
          If[ListQ[rows], <|"Rows" -> rows|>, <|"Rows" -> {}|>]],
      "Body",
        If[! MemberQ[$iSVMCPWorkerBodyTools, work["Tool"]], <|"Failed" -> "ToolNotOffloadable"|>,
          Block[{SourceVault`ProvenancePrivate`$iProvServedCollector = {}, $iSVMCPLastCallId = None, $iSVMCPLastMaxPL = Null,
              $iSVMCPIntegrityWithheld = 0, $iSVMCPLastOutPL = Null, $iSVMCPLastOutEmpty = False},
            With[{r = iSVMCPCallToolBody[work["Tool"], work["Args"]]},
              <|"Result" -> r, "CallId" -> $iSVMCPLastCallId, "MaxPL" -> $iSVMCPLastMaxPL, "OutPL" -> $iSVMCPLastOutPL,
                "OutEmpty" -> $iSVMCPLastOutEmpty, "Withheld" -> $iSVMCPIntegrityWithheld,
                "Served" -> SourceVault`ProvenancePrivate`$iProvServedCollector|>]]],
      (* HTML の本文抽出 (webingest)。割り込めない区間が長いので、これも外で行う *)
      "Extract",
        With[{x = SourceVault`WebIngestPrivate`iWebExtractClean[work["Bytes"], work["ContentType"], work["Url"]]},
          If[AssociationQ[x], <|"Value" -> x|>, <|"Failed" -> "ExtractFailed"|>]],
      _, <|"Failed" -> "UnknownWork"|>]];
(* リンクを渡る形 (ByteArray から ByteArray へ)。時間制限と失敗はここで <|"Failed" -> 理由|> にする *)
iSVMCPWorkerRunBytes[in_ByteArray] := Module[{w, r, t},
  w = Quiet @ Check[BinaryDeserialize[in], $Failed];
  If[! MatchQ[w, {_Association, _Association}], Return[BinarySerialize[<|"Failed" -> "BadWork"|>], Module]];
  {t, r} = AbsoluteTiming[CheckAbort[
    TimeConstrained[Catch[Quiet @ iSVMCPWorkerRun[w[[1]], w[[2]]], _, Function[{v, tag}, <|"Failed" -> "Throw"|>]],
      Lookup[w[[1]], "Limit", 60], <|"Failed" -> "Timeout"|>], <|"Failed" -> "Aborted"|>]];
  If[! AssociationQ[r], r = <|"Failed" -> "NoResult"|>];
  BinarySerialize[Append[r, "Seconds" -> Round[t, 0.01]]]];
$iSVMCPLoadedAt = AbsoluteTime[];   (* このカーネルで読み直したら、作業用カーネルも起こし直す目印 *)
(* 受け渡しの置き場は呼び出しごとの文脈。提案コードが書き換えると検索結果を差し替えられるので、代入は承認の対象にする *)
If[Length[DownValues[NBAccess`NBRegisterApprovalSetSymbols]] > 0,
  Quiet @ NBAccess`NBRegisterApprovalSetSymbols[{"$iSVMCPPrefetched"}]];

iSVRunAdapterSearch[name_String, spec_Association, accessRequest_Association] := Module[
  {aspec, fn, rows, ret},
  aspec = SourceVaultResolveMCPDataAdapter[name];
  If[! AssociationQ[aspec], Return[{}]];
  fn = Lookup[aspec, "Search", None];
  If[fn === None, Return[{}]];
  (* 2026-12-24: 作業用カーネルで済んでいれば、その行を使う (iSVMCPToolPlan の注) *)
  rows = With[{p = iSVMCPPrefetchGet[iSVMCPWorkKey["Search", name, spec]]},
    If[AssociationQ[p], Lookup[p, "Rows", {}],
      Quiet @ fn[spec, accessRequest]]];  (* Check は使わない (message=失敗の誤判定を避ける) *)
  If[! ListQ[rows], Return[{}]];
  (* unlisted (匿名化成果物等) は索引・一覧・検索結果に載せない (anonymize spec §15.1)。
     弱結合: anonymize 未ロードなら no-op。projection より前で落とす *)
  If[Length[Names["SourceVault`SourceVaultAnonymizeFilterUnlisted"]] > 0,
    rows = Quiet @ Check[
      SourceVault`SourceVaultAnonymizeFilterUnlisted[rows], rows]];
  If[! ListQ[rows], Return[{}]];
  ret = Lookup[spec, "return", <||>];
  Function[row, SourceVaultNormalizeSearchResult[row,
    "Adapter" -> name, "ReleasedProjection" -> "summary",
    "IncludeSnippets" -> TrueQ[Lookup[ret, "includeSnippets", True]],
    "IncludeMetadata" -> TrueQ[Lookup[ret, "includeMetadata", True]],
    "MaxChars" -> Lookup[ret, "maxCharsPerResult", 800]]] /@ rows
];

(* adapter が任意で公開する "SearchWarnings" フックを実行する (無ければ空)。
   検索応答の metadata に非致命の注意 (UnknownPackage 等) を載せるため。 *)
iSVRunAdapterSearchWarnings[name_String, spec_Association] := Module[
  {aspec, fn, w},
  aspec = SourceVaultResolveMCPDataAdapter[name];
  If[! AssociationQ[aspec], Return[{}]];
  fn = Lookup[aspec, "SearchWarnings", None];
  If[fn === None, Return[{}]];
  w = Quiet @ fn[spec];
  If[ListQ[w], w, {}]];

(* 検索 warnings を compactText 応答へ人が読める 1 行に整形 (空なら "") *)
iSVFormatSearchWarnings[ws_List] := If[ws === {}, "",
  "\n\n[warnings] " <> StringRiffle[
    Function[w, ToString @ Lookup[w, "Code", "Warning"] <>
      If[ListQ[Lookup[w, "Values", Null]],
        ": " <> StringRiffle[Lookup[w, "Values"], ", "], ""] <>
      If[ListQ[Lookup[w, "Known", Null]],
        " (known: " <> StringRiffle[Lookup[w, "Known"], ", "] <> ")", ""]] /@ ws,
    "; "]];
iSVFormatSearchWarnings[_] := "";

(* ============================================================
   Universal MCP Access -- per-result release gate (universal spec §11 / §2.4)
   Phase B / Increment B3。service-loadable (NBAccess 非依存の baseline gate)。
   - cloud sink hard cap: ProviderClass CloudLLM/Unknown + Sink MCPResponse は Level>=0.5 を Deny
   - EffectiveAccessLevel 上限: Privacy.Level > min(AccessLevel, releaseContext.MaxPrivacyLevel, 既定0.5) は Deny
   - DenyTag: result の AccessTags が request.ScopePolicy.DenyAccessTags と交差したら Deny
   web(Public, Level 非数値)/ search(SourceVaultSearch が release context で自己 gate 済) は通過。
   NBAuthorize/SourceVaultEvaluateReleasePolicy のフル統合 (object spec/label) は将来 (grant/Phase D 以降)。
   ============================================================ *)

iSVResolveReleaseContextMax[ctxName_] := If[! StringQ[ctxName], Missing[],
  Module[{spec = Quiet @ SourceVault`SourceVaultReleaseContextSpec[ctxName]},
    If[AssociationQ[spec], Lookup[spec, "MaxPrivacyLevel", Missing[]], Missing[]]]];

iSVCloudSinkQ[accessRequest_Association] := Module[{sink, pc},
  sink = Lookup[accessRequest, "Sink", "MCPResponse"];
  pc = Lookup[Lookup[accessRequest, "Principal", <||>], "ProviderClass", "Unknown"];
  sink === "MCPResponse" && MemberQ[{"CloudLLM", "Unknown"}, pc]];

iSVEffectiveLevel[accessRequest_Association] :=
  SourceVaultEffectiveAccessLevel[{
    Lookup[accessRequest, "AccessLevel", Automatic],
    iSVResolveReleaseContextMax[Lookup[accessRequest, "ReleaseContext", None]]},
    "Default" -> 0.5];

(* ---- AccessTag scope policy (§2.6 AccessTagPolicyWrapper) ---- *)
(* Untagged の厳しさ順 (Deny > MetadataOnly > Allow) で厳しい方を採る *)
iSVScopeStricterUntagged[a_, b_] := Module[{rank = <|"Deny" -> 3, "MetadataOnly" -> 2, "Allow" -> 1|>},
  If[Lookup[rank, a, 2] >= Lookup[rank, b, 2], a, b]];
(* AllowAccessTags 合成 = 最も制限的 (intersection)。All は無制限。 *)
iSVScopeAllowCompose[a_, b_] := Which[
  a === All && b === All, All, a === All, b, b === All, a,
  ListQ[a] && ListQ[b], Intersection[a, b], ListQ[a], a, ListQ[b], b, True, All];
(* client scope と profile scope を合成 (profile が制約を追加; deny-wins, require-narrows)。 *)
iSVComposeScopePolicy[client_Association, profile_Association] := <|
  "RequireAccessTags" -> Union[Lookup[client, "RequireAccessTags", {}], Lookup[profile, "RequireAccessTags", {}]],
  "DenyAccessTags" -> Union[Lookup[client, "DenyAccessTags", {}], Lookup[profile, "DenyAccessTags", {}]],
  "AllowAccessTags" -> iSVScopeAllowCompose[Lookup[client, "AllowAccessTags", All], Lookup[profile, "AllowAccessTags", All]],
  "Untagged" -> iSVScopeStricterUntagged[Lookup[client, "Untagged", "MetadataOnly"], Lookup[profile, "Untagged", "MetadataOnly"]]|>;

(* material の AccessTags を scope policy で判定 -> {Permit|Deny, reason}。 *)
iSVScopeDecision[tags0_, scope_Association] := Module[
  {tags = If[ListQ[tags0], tags0, {}], require, deny, allow, untagged},
  require = Lookup[scope, "RequireAccessTags", {}]; If[! ListQ[require], require = {}];
  deny = Lookup[scope, "DenyAccessTags", {}]; If[! ListQ[deny], deny = {}];
  allow = Lookup[scope, "AllowAccessTags", All];
  untagged = Lookup[scope, "Untagged", "MetadataOnly"];
  Which[
    deny =!= {} && IntersectingQ[deny, tags], {"Deny", "DenyTagIntersect"},
    require =!= {} && ! SubsetQ[tags, require], {"Deny", "MissingRequiredTags"},
    tags === {} && untagged === "Deny", {"Deny", "UntaggedDenied"},
    ListQ[allow] && tags =!= {} && ! SubsetQ[allow, tags], {"Deny", "TagNotInAllow"},
    tags === {} && untagged === "MetadataOnly", {"Screen", "UntaggedMetadataOnly"},
    True, {"Permit"}]];

(* §2.6 MetadataOnly: untagged 結果を summary/snippet 抜きの metadata-only 投影に降格する。
   Title / metadata / Privacy.Level は保持し、ReleasedProjection を metadata にする。 *)
iSVDowngradeResult[r_Association] := Module[{priv = Lookup[r, "Privacy", <||>]},
  Join[r, <|
    "Summary" -> Missing["ScreenedMetadataOnly"],
    "Snippet" -> Missing["ScreenedMetadataOnly"],
    "Privacy" -> Join[If[AssociationQ[priv], priv, <||>], <|"ReleasedProjection" -> "metadata"|>]|>]];

(* search/get の request scope を解決: client scope に、登録済み (Exact/Wildcard) AccessProfile の
   ScopePolicy を合成する。Default profile は合成しない (= 既存挙動を変えない / 非破壊)。
   apOption に明示 profile (ScopePolicy or Profile を持つ assoc) を渡せば resolution を省く。 *)
iSVResolveScopeForRequest[specIn_, scopeAssoc_Association, apOption_] := Module[{client, ap, profScope},
  client = <|
    "RequireAccessTags" -> Lookup[scopeAssoc, "requireAccessTags", Lookup[scopeAssoc, "RequireAccessTags", {}]],
    "DenyAccessTags" -> Lookup[scopeAssoc, "denyAccessTags", Lookup[scopeAssoc, "DenyAccessTags", {}]],
    "AllowAccessTags" -> Lookup[scopeAssoc, "allowAccessTags", Lookup[scopeAssoc, "AllowAccessTags", All]],
    (* unscoped の既定は Allow (非破壊: profile が MetadataOnly/Deny を明示した時のみ降格/拒否)。 *)
    "Untagged" -> Lookup[scopeAssoc, "untagged", Lookup[scopeAssoc, "Untagged", "Allow"]]|>;
  profScope = Which[
    AssociationQ[apOption] && AssociationQ[Lookup[apOption, "ScopePolicy", Null]],
      Lookup[apOption, "ScopePolicy"],
    AssociationQ[apOption] && AssociationQ[Lookup[apOption, "Profile", Null]],
      Lookup[Lookup[apOption, "Profile", <||>], "ScopePolicy", <||>],
    True,
      (ap = SourceVaultResolveAccessProfile[<|
        "provider" -> Lookup[specIn, "provider", Missing[]],
        "modelId" -> Lookup[specIn, "modelId", Missing[]],
        "modelIntent" -> Lookup[specIn, "modelIntent", "default"]|>];
       If[MemberQ[{"Exact", "Wildcard"}, Lookup[ap, "Source", "Default"]],
         Lookup[Lookup[ap, "Profile", <||>], "ScopePolicy", <||>], <||>])];
  If[! AssociationQ[profScope] || profScope === <||>, client, iSVComposeScopePolicy[client, profScope]]];

SourceVaultMCPReleaseGate[result_Association, accessRequest_Association] := Module[
  {plevel, effLevel, cloudSink, scope, rTags, scopeDec},
  effLevel = iSVEffectiveLevel[accessRequest];
  cloudSink = iSVCloudSinkQ[accessRequest];
  plevel = Lookup[Lookup[result, "Privacy", <||>], "Level", Missing[]];
  scope = Lookup[accessRequest, "ScopePolicy", <||>]; If[! AssociationQ[scope], scope = <||>];
  rTags = Lookup[Lookup[result, "Metadata", <||>], "AccessTags", {}];
  scopeDec = iSVScopeDecision[rTags, scope];
  Which[
    First[scopeDec] === "Deny",
      <|"Decision" -> "Deny", "Why" -> {Last[scopeDec]}|>,
    NumericQ[plevel] && plevel > effLevel,
      <|"Decision" -> "Deny", "Why" -> {"PrivacyExceedsAccessLevel"},
        "Level" -> plevel, "EffectiveAccessLevel" -> effLevel|>,
    NumericQ[plevel] && cloudSink && plevel >= 0.5,
      <|"Decision" -> "Deny", "Why" -> {"CloudSinkHardCap"}, "Level" -> plevel|>,
    First[scopeDec] === "Screen",
      <|"Decision" -> "Screen", "Why" -> {Last[scopeDec]}, "ReleasedProjection" -> "metadata"|>,
    True,
      <|"Decision" -> "Permit", "Why" -> {}|>]];

(* ---- orchestration ---- *)
Options[SourceVaultMCPSearch] = {"Principal" -> Automatic, "Trusted" -> <||>, "AccessProfile" -> Automatic};
(* 検索の前半 (条件の正規化とアダプタの選択)。検索の本体と、作業用カーネルに出す仕事の組み立て (iSVMCPToolPlan) が同じものを使う *)
iSVMCPSearchPrepare[specIn_Association, principal0_, trusted_, accessProfile_] := Module[
  {spec, scope, filt, principal = principal0, composedScope, accessRequest, kinds, selected},
  spec = SourceVaultNormalizeSearchSpec[specIn];
  scope = Lookup[spec, "scope", <||>]; filt = Lookup[spec, "filters", <||>];
  If[! AssociationQ[principal],
    principal = SourceVaultNormalizePrincipal[
      With[{p = Lookup[specIn, "principal", <||>]}, If[AssociationQ[p], p, <||>]],
      "Trusted" -> trusted]];
  (* client scope に登録済み AccessProfile の ScopePolicy を合成 (§2.6; Default は非合成=非破壊)。
     raw scope を渡し未指定 Untagged は Allow 既定 (profile が MetadataOnly を入れた時のみ降格)。 *)
  composedScope = iSVResolveScopeForRequest[specIn, Lookup[specIn, "scope", <||>], accessProfile];
  accessRequest = SourceVaultNormalizeAccessRequest[<|
    "Action" -> "Search", "Principal" -> principal,
    "Purpose" -> Lookup[spec, "purpose", Missing[]],
    "ReleaseContext" -> Lookup[scope, "releaseContext", None],
    "AccessLevel" -> Lookup[filt, "accessLevelMax", Automatic],
    "ScopePolicy" -> composedScope,
    "RequestedKinds" -> Lookup[spec, "kinds", {"all"}]|>];
  kinds = Lookup[spec, "kinds", {"all"}];
  selected = Select[SourceVaultListMCPDataAdapters[],
    iSVAdapterMatchesKinds[#, kinds] && iSVAdapterAvailableSearchable[#] &];
  <|"Spec" -> spec, "AccessRequest" -> accessRequest, "Selected" -> selected|>];
SourceVaultMCPSearch[specIn_Association, OptionsPattern[]] := Module[
  {prep, spec, accessRequest, selected, normalized, gated, off, lim, limited, fmt, warnings},
  prep = iSVMCPSearchPrepare[specIn, OptionValue["Principal"], OptionValue["Trusted"], OptionValue["AccessProfile"]];
  spec = prep["Spec"]; accessRequest = prep["AccessRequest"]; selected = prep["Selected"];
  normalized = Flatten[
    Function[aname, iSVRunAdapterSearch[aname, spec, accessRequest]] /@ selected, 1];
  warnings = Join[Flatten[
    Function[aname, iSVRunAdapterSearchWarnings[aname, spec]] /@ selected, 1],
    iSVMCPPrefetchWarnings[selected, spec]];
  (* B3: 返却直前に per-result release gate を再評価。Permit はそのまま、Screen は metadata-only へ
     降格 (§2.6 MetadataOnly: summary/snippet 抜き)、Deny は除外。 *)
  gated = DeleteCases[
    Map[Function[r, With[{g = SourceVaultMCPReleaseGate[r, accessRequest]},
      Switch[Lookup[g, "Decision"],
        "Permit", r,
        "Screen", iSVDowngradeResult[r],
        _, Nothing]]], normalized],
    Nothing];
  (* 03 v0.4 §9.2 (2026-11-10 Inc3): 検索フィルタ (描画の前。MCP は Purpose RAG に固定)。fail-closed の Failure なら結果を出さない *)
  gated = iSVMCPIntegrityKeep["sourcevault_search", gated];
  off = Lookup[spec, "offset", 0]; lim = Lookup[spec, "limit", 20];
  limited = Take[Drop[gated, Min[Length[gated], Max[0, off]]], UpTo[Max[0, lim]]];
  fmt = Lookup[Lookup[spec, "return", <||>], "format", "compactText"];
  <|"Results" -> limited, "Count" -> Length[limited],
    "TotalBeforeLimit" -> Length[normalized],
    "Warnings" -> warnings,
    "ReleaseGated" -> (Length[normalized] - Length[gated]),
    "Screened" -> Count[limited,
      _?(MatchQ[Lookup[#, "Summary", Null], Missing["ScreenedMetadataOnly"]] &)],
    "EffectiveAccessLevel" -> iSVEffectiveLevel[accessRequest],
    "Adapters" -> selected,
    "Format" -> fmt, "Rendered" -> SourceVaultRenderSearchResults[limited, fmt],
    "AccessRequest" -> accessRequest|>
];

(* ============================================================
   Local voice privacy router
   ------------------------------------------------------------
   OpenAI と接続された worker に PL>=0.5 の本文を返さないためのローカル専用入口。
   public MCP tool には登録しない。service command queue から、API key を持たない
   private TTS broker が呼ぶ。PL 不明は 1.0 として fail-closed に LocalTTS へ送る。
   ============================================================ *)

$iSVLocalVoiceKinds = {
  "search", "pdf", "packageapi", "api", "llmlog", "claudecode",
  "mail", "eagle", "image", "snapshot", "file", "filesystem"};
$iSVLocalVoiceDefaultKinds = {
  "search", "packageapi", "llmlog", "mail", "eagle", "snapshot"};

iSVVoiceString[Missing[___]] := "";
iSVVoiceString[None] := "";
iSVVoiceString[s_String] := StringTrim[s];
iSVVoiceString[x_] := StringTrim @ ToString[x];

iSVVoicePrivacyLevel[r_Association] := Module[{v},
  v = Lookup[Lookup[r, "Privacy", <||>], "Level", Missing["Unknown"]];
  If[NumericQ[v], N[v], 1.0]
];

iSVVoiceResultText[r_Association] := Module[{title, body},
  title = iSVVoiceString @ Lookup[r, "Title", ""];
  body = SelectFirst[
    iSVVoiceString /@ {Lookup[r, "Snippet", ""], Lookup[r, "Summary", ""]},
    StringLength[#] > 0 &, ""];
  StringTrim @ Which[
    title =!= "" && body =!= "", title <> "。" <> body,
    body =!= "", body,
    title =!= "", title,
    True, ""]
];

iSVVoiceReportText[results_List] := Module[{parts},
  parts = DeleteCases[iSVVoiceResultText /@ results, ""];
  If[parts === {},
    "SourceVaultに検索結果はありますが、読み上げ可能な要約がありません。",
    "SourceVaultで次の情報が見つかりました。" <>
      StringRiffle[MapIndexed[ToString[First[#2]] <> "件目。" <> #1 &, parts], " "]]
];

(* ---- KB (Graph-RAG) 先行ルート ----
   spec の "kb" (broker の Command "KB")、無ければ $SourceVaultKBDefaultId を引く。
   KB が無い / 未構築 / ヒット無しなら Null を返して従来の横断検索へ落とす。
   ヒットしたら PL で経路を分ける (<0.5 はクラウド可、>=0.5 はローカル TTS)。 *)
$iSVVoiceKBLimit = 3;
(* 生 BM25 の下限。これを下回るヒットは「KB の担当範囲ではない」と見なし、
   従来の横断検索へ落とす (例: メールの質問が資料スライドに吸われるのを防ぐ)。 *)
If[! NumericQ[SourceVault`$SourceVaultKBVoiceMinScore],
  SourceVault`$SourceVaultKBVoiceMinScore = 2.0];
(* KB を試してよい kind。明示的に mail 等だけを指定された要求は KB を飛ばす *)
$iSVVoiceKBKinds = {"search", "kb", "all", "pdf", "snapshot"};

(* KB を採らなかったときは理由を文字列で返す。Null を返すだけだと、索引が
   未構築の環境で音声が黙って adapter 横断検索 (llmlog = コーディング作業ログ等)
   へ落ち、講演の質問に別件を答える — しかもどこにも痕跡が残らない。
   実測 2026-08-15: 「第9回の計算と自然」に VRCPilot の作業ログを返した。 *)
iSVVoiceKBAnswer[spec_Association] := Module[{kbId, q, out, pl, route, kinds, minScore},
  If[Length[DownValues[SourceVault`SourceVaultKBAnswer]] === 0,
    Return["KBLayerUnavailable"]];
  q = iSVVoiceString @ Lookup[spec, "query", ""];
  If[StringLength[q] === 0, Return["EmptyQuery"]];
  kinds = Lookup[spec, "kinds", Automatic];
  If[ListQ[kinds] && kinds =!= {} &&
     Intersection[kinds, $iSVVoiceKBKinds] === {}, Return["KindsExcludeKB"]];
  kbId = With[{k = Lookup[spec, "kb", Automatic]},
    Which[
      StringQ[k] && StringLength[k] > 0, k,
      StringQ[SourceVault`$SourceVaultKBDefaultId], SourceVault`$SourceVaultKBDefaultId,
      True, Return["NoDefaultKB", Module]]];
  out = Quiet @ Check[
    SourceVault`SourceVaultKBAnswer[kbId, q, "Limit" -> $iSVVoiceKBLimit], $Failed];
  If[! AssociationQ[out],
    Return["KBNotBuilt:" <> kbId, Module]];
  If[Lookup[out, "Route", ""] =!= "KB", Return["KBNoRoute", Module]];
  If[StringLength[StringTrim[Lookup[out, "ContextText", ""]]] === 0,
    Return["KBNoContext", Module]];
  minScore = With[{m = SourceVault`$SourceVaultKBVoiceMinScore},
    If[NumericQ[m], N[m], 2.0]];
  If[N[Lookup[out, "TopBM25", 0.]] < minScore, Return["KBBelowMinScore", Module]];
  pl = With[{v = Lookup[out, "MaxPrivacyLevel", 1.0]}, If[NumericQ[v], N[v], 1.0]];
  route = If[pl < 0.5, "OpenAI", "LocalTTS"];
  Join[
    <|"Status" -> "OK", "Route" -> route, "Source" -> "KB", "KBId" -> kbId,
      "Count" -> Lookup[out, "Count", 0], "MaxPrivacyLevel" -> pl,
      "ElapsedMs" -> Lookup[out, "ElapsedMs", 0]|>,
    If[route === "OpenAI",
      <|"OpenAIText" -> Lookup[out, "ContextText", ""]|>,
      <|"LocalSpeechText" -> StringJoin["保存資料から次の内容が見つかりました。",
        Lookup[out, "AnswerText", ""]]|>]]];

SourceVaultLocalVoiceSearch[specIn_Association] := Module[
  {requestedKinds, kinds, scope, filters, ret, lim, forced, principal,
   out, results, levels, maxPL, report, kbRoute, publicResults, privateResults},
  (* --- KB (Graph-RAG) 先行ルート ---
     索引はサービスカーネル常駐なので数十 ms で返る。ヒットしたらここで終了し、
     数十秒かかりうる adapter 横断検索には降りない。KB は build 時 + request 時の
     release gate 済みなので、ここでは PL による経路分岐だけ行う (既存と同じ規則)。 *)
  kbRoute = iSVVoiceKBAnswer[specIn];
  If[AssociationQ[kbRoute], Return[Append[kbRoute, "KBStatus" -> "Hit"]]];
  requestedKinds = Lookup[specIn, "kinds", $iSVLocalVoiceDefaultKinds];
  If[! ListQ[requestedKinds] || requestedKinds === {},
    requestedKinds = $iSVLocalVoiceDefaultKinds];
  kinds = If[MemberQ[requestedKinds, "all"],
    $iSVLocalVoiceDefaultKinds,
    Intersection[requestedKinds, $iSVLocalVoiceKinds]];
  If[kinds === {}, kinds = $iSVLocalVoiceDefaultKinds];
  scope = Lookup[specIn, "scope", <||>]; If[! AssociationQ[scope], scope = <||>];
  filters = Lookup[specIn, "filters", <||>]; If[! AssociationQ[filters], filters = <||>];
  ret = Lookup[specIn, "return", <||>]; If[! AssociationQ[ret], ret = <||>];
  lim = Lookup[specIn, "limit", 3];
  If[! IntegerQ[lim], lim = 3]; lim = Clip[lim, {1, 5}];
  forced = Join[specIn, <|
    "kinds" -> kinds,
    "scope" -> Join[scope, <|"untagged" -> "Allow"|>],
    "filters" -> Join[filters, <|"accessLevelMax" -> 1.0|>],
    "return" -> Join[ret, <|
      "format" -> "structuredJson", "includeSnippets" -> True,
      "includeMetadata" -> True, "maxCharsPerResult" -> 600|>],
    "limit" -> lim,
    "purpose" -> "Local privacy-routed VRChat speech"|>];
  principal = SourceVaultNormalizePrincipal[<||>, "Trusted" -> <|
    "Kind" -> "LocalTTS", "ClientName" -> "VRCRealtimePrivateTTS",
    "ProviderClass" -> "PrivateLLM", "UserPresent" -> True|>];
  out = Quiet @ Check[
    SourceVaultMCPSearch[forced, "Principal" -> principal], $Failed];
  If[! AssociationQ[out],
    Return[<|"Status" -> "Error", "Reason" -> "SearchFailed"|>]];
  results = Lookup[out, "Results", {}]; If[! ListQ[results], results = {}];
  If[results === {},
    Return[<|"Status" -> "OK", "Route" -> "NoResults", "Count" -> 0,
      "MaxPrivacyLevel" -> Null, "Source" -> "Adapter",
      "KBStatus" -> If[StringQ[kbRoute], kbRoute, "Skipped"],
      "OpenAIText" -> "SourceVaultに該当する情報は見つかりませんでした。"|>]];
  levels = iSVVoicePrivacyLevel /@ results;
  maxPL = Max[levels];
  (* 公開分を先に答え、非公開分は「続き」として保留する。max PL 一件で全部を
     ローカル読み上げへ回すと、同じ質問に対する公開資料の答えまでモデルへ渡らず、
     利用者は聞かなくてよい非公開の朗読を待たされる。 *)
  publicResults = Pick[results, # < 0.5 & /@ levels];
  privateResults = Pick[results, # >= 0.5 & /@ levels];
  report = If[privateResults === {}, "", iSVVoiceReportText[privateResults]];
  Which[
    privateResults === {},
      <|"Status" -> "OK", "Route" -> "OpenAI", "Count" -> Length[results],
        "MaxPrivacyLevel" -> maxPL, "Source" -> "Adapter",
        "KBStatus" -> If[StringQ[kbRoute], kbRoute, "Skipped"],
        "OpenAIText" -> SourceVaultRenderSearchResults[results, "compactText"]|>,
    publicResults === {},
      <|"Status" -> "OK", "Route" -> "LocalTTS", "Count" -> Length[results],
        "MaxPrivacyLevel" -> maxPL, "Source" -> "Adapter",
        "KBStatus" -> If[StringQ[kbRoute], kbRoute, "Skipped"],
        "LocalSpeechText" -> report|>,
    True,
      <|"Status" -> "OK", "Route" -> "Mixed",
        "Count" -> Length[publicResults], "PrivateCount" -> Length[privateResults],
        "MaxPrivacyLevel" -> Max[iSVVoicePrivacyLevel /@ publicResults],
        "PrivateMaxPrivacyLevel" -> maxPL, "Source" -> "Adapter",
        "KBStatus" -> If[StringQ[kbRoute], kbRoute, "Skipped"],
        "OpenAIText" -> SourceVaultRenderSearchResults[publicResults, "compactText"],
        "LocalSpeechText" -> report|>]
];

(* ============================================================
   Universal MCP Access -- 単一 URI 解決 (universal spec §11.2 / sourcevault_get)
   Phase C / Increment C1。adapter の OwnsURIQ で所有 adapter を選び、Resolve で
   低漏洩 projection を取り、B3 (SourceVaultMCPReleaseGate) で出口 gate して返す。
   body/raw/attachment は含めず RequiresGrantFor を示す (実 grant は Phase D)。
   ============================================================ *)

iSVAdapterOwnsURIQ[name_String, parsed_Association] := Module[
  {aspec = SourceVaultResolveMCPDataAdapter[name], fn},
  If[! AssociationQ[aspec], Return[False]];
  fn = Lookup[aspec, "OwnsURIQ", None];
  TrueQ[fn =!= None && fn[parsed]]];

iSVResolveOwningAdapter[parsed_Association] :=
  SelectFirst[SourceVaultListMCPDataAdapters[],
    iSVAdapterOwnsURIQ[#, parsed] &&
      iSVAdapterAvailableQ[SourceVaultResolveMCPDataAdapter[#]] &,
    Missing["NoOwningAdapter"]];

(* ---- V10 (文書 12 の 5.3 節、2026-11-13): 出口の関所で止めた対象の「形」 ----
   所有者の方針: AccessLevel が PL に届かないときも、データのスキーマは提供する (文書 12 の P3)。
   以前は、止めたときに判定だけを返していた。モデルには、対象があるのかも、形も、何をすれば見られるのかも分からなかった。
   止めたときに返すもの (iSVDeniedGet): (a) あること、(b) 形 ("Schema")、(c) 理由と次に取れる手段 ("Refusal"。文書 12 の 5.1 節の契約)。
   形には水準がある (iSVSchemaLevel)。
   - "Shape": 型 (adapter・Kind)、欄の名前と型と大きさ (文字数は桁の幅、件数はそのまま。値は入れない)、メタデータの欄の名前、
     件数の欄の値 (…Count など)、更新日 (日まで)、見られる view。
   - "TypeOnly": 型と、見るための手続きだけ。欄の名前や件数そのものが機密になりうる対象に使う: PL が TypeOnlyPL (既定 0.9) 以上、
     PL が分からない (fail-closed)、AccessTags の範囲で止めた、受け手がクラウドの LLM と分かっている (ProviderClass CloudLLM)、
     adapter が "SchemaDisclosure" -> "TypeOnly" を宣言。受け手の分類が不明 (Unknown) のときは型だけにしない: ローカルのツールループと
     LM Studio の MCP は Unknown なので、そこで型だけにすると、形を返す水準が実際には使われない。値はどの水準でも返さない。
   - "None": 形は返さない (adapter が "SchemaDisclosure" -> "None" を宣言)。あることと手続きだけ。
   値 (題名・要約・抜粋・本文・メタデータの値) は、どの水準でも返さない。欄の名前は、識別子の形 (英字と _ だけ、40 字まで) のものに限る:
   データから作られた鍵 (人名や番号) が、欄の名前として出ないようにするため。それ以外の鍵は数だけを返す。
   設定は $SourceVaultMCPSchemaDisclosure (代入は NBAccess の承認対象)。 *)
If[! AssociationQ[SourceVault`$SourceVaultMCPSchemaDisclosure],
  SourceVault`$SourceVaultMCPSchemaDisclosure = <|"Enabled" -> True, "TypeOnlyPL" -> 0.9|>];
If[Length[DownValues[NBAccess`NBRegisterApprovalSetSymbols]] > 0,
  Quiet @ NBAccess`NBRegisterApprovalSetSymbols[{"$SourceVaultMCPSchemaDisclosure"}]];
iSVSchemaSetting[k_String, default_] := With[{s = SourceVault`$SourceVaultMCPSchemaDisclosure},
  If[AssociationQ[s], Lookup[s, k, default], default]];
$iSVSchemaScopeWhy = {"DenyTagIntersect", "MissingRequiredTags", "UntaggedDenied", "TagNotInAllow"};
iSVSchemaLevel[gate_Association, aspec_, accessRequest_Association] := Module[{why, pl, decl, cap},
  If[iSVSchemaSetting["Enabled", True] === False, Return["Off", Module]];
  decl = If[AssociationQ[aspec], Lookup[aspec, "SchemaDisclosure", Automatic], Automatic];
  If[MemberQ[{"None", None, False}, decl], Return["None", Module]];
  why = Replace[Lookup[gate, "Why", {}], Except[_List] -> {}];
  pl = Lookup[gate, "Level", Missing[]];
  cap = With[{v = iSVSchemaSetting["TypeOnlyPL", 0.9]}, If[NumericQ[v], v, 0.9]];
  Which[
    decl === "TypeOnly", "TypeOnly",
    IntersectingQ[why, $iSVSchemaScopeWhy], "TypeOnly",
    ! NumericQ[pl], "TypeOnly",
    pl >= cap, "TypeOnly",
    Lookup[Replace[Lookup[accessRequest, "Principal", <||>], Except[_Association] -> <||>], "ProviderClass", "Unknown"] === "CloudLLM", "TypeOnly",
    True, "Shape"]];
iSVSchemaLevel[___] := "TypeOnly";
iSVSchemaNameQ[k_] := StringQ[k] && StringMatchQ[k, RegularExpression["[A-Za-z][A-Za-z_]{0,39}"]];
iSVSchemaType[v_] := Which[
  MissingQ[v] || v === None || v === Null, "Missing",
  StringQ[v], "String", IntegerQ[v], "Integer", NumericQ[v], "Number", BooleanQ[v], "Boolean",
  ListQ[v], "List", AssociationQ[v], "Association", Head[v] === DateObject, "Date", True, "Other"];
(* 文字列の長さは桁の幅だけ (正確な長さは値の手がかりになる) *)
iSVSchemaChars[n_Integer] := Which[n < 100, "<100", n < 1000, "<1000", n < 10000, "<10000", True, ">=10000"];
iSVSchemaField[k_String, v_] := Join[<|"Name" -> k, "Type" -> iSVSchemaType[v]|>,
  Which[StringQ[v], <|"Chars" -> iSVSchemaChars[StringLength[v]]|>, ListQ[v], <|"Count" -> Length[v]|>,
    AssociationQ[v], <|"Keys" -> Length[v]|>, True, <||>]];
iSVSchemaFields[a_Association] := Module[{present = Select[Keys[a], iSVSchemaType[a[#]] =!= "Missing" &], named},
  named = Select[present, iSVSchemaNameQ];
  <|"Fields" -> (iSVSchemaField[#, a[#]] & /@ Take[named, UpTo[40]]), "OtherFields" -> Length[present] - Length[Take[named, UpTo[40]]]|>];
iSVSchemaFields[_] := <|"Fields" -> {}, "OtherFields" -> 0|>;
(* 件数の欄 (…Count・Size・Pages など、0 以上の整数) は値を返す。更新日は日までを返す *)
$iSVSchemaCountRegex = "(?i).*(count|size|bytes|length|pages|chars|words|lines|items|messages|attachments)$";
$iSVSchemaDateKeys = {"UpdatedAtUTC", "UpdatedAt", "Updated", "ModifiedAtUTC", "ModifiedAt", "Modified", "LastModified",
  "DateUTC", "Date", "ReceivedAtUTC", "ReceivedAt", "SentAtUTC", "SentAt", "CreatedAtUTC", "CreatedAt", "Created", "AtUTC", "Timestamp"};
iSVSchemaDate[v_] := Which[
  Head[v] === DateObject, With[{s = Quiet @ Check[DateString[v, "ISODate"], $Failed]}, If[StringQ[s], s, Missing["NoDate"]]],
  StringQ[v] && StringLength[v] <= 40 && StringMatchQ[v, RegularExpression["\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}.*"]],
    First @ StringCases[v, RegularExpression["^\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}"], 1],
  True, Missing["NoDate"]];
iSVSchemaUpdated[as_List] := Module[{hit},
  hit = SelectFirst[Flatten[Function[a, (iSVSchemaDate[Lookup[a, #, Missing[]]] &) /@ $iSVSchemaDateKeys] /@ Select[as, AssociationQ]], StringQ, Missing["NoDate"]];
  hit];
iSVSchemaViews[aspec_, reqGrant_] := Module[{caps, ev, need = If[ListQ[reqGrant], ToLowerCase /@ Select[reqGrant, StringQ], {}], vs},
  caps = If[AssociationQ[aspec], Replace[Lookup[aspec, "Capabilities", <||>], Except[_Association] -> <||>], <||>];
  ev = If[AssociationQ[aspec], Replace[Lookup[aspec, "ExtraViews", <||>], Except[_Association] -> <||>], <||>];
  vs = Join[{"metadata", "summary"}, If[TrueQ[Lookup[caps, "ReadBody", False]], {"body"}, {}],
    If[TrueQ[Lookup[caps, "ReadContext", False]], {"context"}, {}], Select[Keys[ev], StringQ]];
  (<|"View" -> #, "NeedsGrant" -> MemberQ[need, ToLowerCase[#]]|> &) /@ DeleteDuplicates[vs]];
iSVDeniedSchema[level_String, canonical_String, aname_String, aspec_, parsed_Association, normalized_Association, reqGrant_] := Module[
  {kind, md, base, content, mdf, counts},
  kind = With[{k = Lookup[normalized, "Kind", Missing[]]}, If[StringQ[k], k, ToString @ Lookup[parsed, "Namespace", "unknown"]]];
  base = <|"Level" -> level, "Exists" -> True, "Adapter" -> aname, "Kind" -> kind,
    "Namespace" -> With[{n = Lookup[parsed, "Namespace", Missing[]]}, If[StringQ[n], n, Missing["Unknown"]]]|>;
  If[level =!= "Shape", Return[base, Module]];
  md = Replace[Lookup[normalized, "Metadata", <||>], Except[_Association] -> <||>];
  content = iSVSchemaFields[KeyTake[normalized, {"Title", "Summary", "Snippet", "Citation"}]];
  mdf = iSVSchemaFields[md];
  counts = Association @ KeyValueMap[
    If[iSVSchemaNameQ[#1] && IntegerQ[#2] && #2 >= 0 && StringMatchQ[#1, RegularExpression[$iSVSchemaCountRegex]], #1 -> #2, Nothing] &, md];
  Join[base, <|
    "Fields" -> content["Fields"],
    "MetadataFields" -> mdf["Fields"], "OtherMetadataFields" -> mdf["OtherFields"],
    "Counts" -> counts,
    "Updated" -> iSVSchemaUpdated[{md, Replace[Lookup[normalized, "Citation", <||>], Except[_Association] -> <||>]}],
    "Views" -> iSVSchemaViews[aspec, reqGrant]|>]];
iSVDeniedSchema[___] := <|"Level" -> "TypeOnly", "Exists" -> True|>;
(* 理由と、次に取れる手段 (モデル向けの英文。文書 12 の 5.1 節の契約: Outcome・Reason・WhatYouCanDo・Provided・Retry・OwnerNotified) *)
iSVDeniedRefusal[gate_Association, level_String, canonical_String, accessRequest_Association] := Module[
  {why = Replace[Lookup[gate, "Why", {}], Except[_List] -> {}], code, pl, eff, reason, can, cloud, pc},
  code = ToString @ First[why, "Denied"];
  pl = Lookup[gate, "Level", Missing[]]; eff = Lookup[gate, "EffectiveAccessLevel", Missing[]];
  pc = Lookup[Replace[Lookup[accessRequest, "Principal", <||>], Except[_Association] -> <||>], "ProviderClass", "Unknown"];
  (* 受け手がクラウドか不明 (Unknown) で、対象が機密 (PL 0.5 以上): 申請しても、本文も要約もこの接続には出ない
     (取得の上限も、許可証の本文の解放も、クラウドかもしれない受け手には効かない)。申請は勧めない *)
  cloud = code === "CloudSinkHardCap" || (iSVCloudSinkQ[accessRequest] && NumericQ[pl] && pl >= 0.5);
  reason = Which[
    code === "PrivacyExceedsAccessLevel",
      "the object's privacy level" <> If[NumericQ[pl], " (" <> ToString[Round[N[pl], 0.01]] <> ")", ""] <>
        " is above the access level of this connection" <> If[NumericQ[eff], " (" <> ToString[Round[N[eff], 0.01]] <> ")", ""],
    code === "CloudSinkHardCap",
      "the object is private" <> If[pc === "CloudLLM", " and this connection is a cloud model",
        " and SourceVault cannot confirm that this connection is a local model"] <>
        "; private content is not sent to a model that may be in the cloud",
    MemberQ[$iSVSchemaScopeWhy, code], "the object is outside the access scope (access tags) of this connection",
    True, "the release gate did not permit it"];
  can = If[cloud,
    {"go on without this object and say in the answer that " <> canonical <> " exists but could not be read here",
     "the owner can open it in Mathematica, or run the task with a model that SourceVault knows to be local",
     "do not guess the content"},
    {"if the tool sourcevault_request_access is available to you, call it with objectRefs [\"" <> canonical <>
       "\"] and a purpose; a human decides, and you poll sourcevault_access_status",
     "otherwise go on without this object: say in the answer that " <> canonical <>
       " exists but is above your access level, and that the owner can grant access",
     "do not guess the content"}];
  <|"Outcome" -> "NotReleased", "Reason" -> reason, "WhatYouCanDo" -> can,
    "Provided" -> Switch[level,
      "Shape", "that the object exists, and its shape (type, field names, sizes, counts, update date). No values.",
      "TypeOnly", "that the object exists, and its type. Field names and counts are not given for this object.",
      _, "that the object exists."],
    "Retry" -> "Do not retry with the same arguments; the result will be the same until access is granted.",
    "OwnerNotified" -> False, "Code" -> code|>];
iSVDeniedRefusal[___] := <|"Outcome" -> "NotReleased", "Code" -> "Denied"|>;
(* 出口の関所で止めたときの応答。値は入れない *)
iSVDeniedGet[canonical_String, aname_String, aspec_, parsed_Association, normalized_Association, gate_Association,
    accessRequest_Association, reqGrant_, view_ : None] := Module[{level, out},
  level = Quiet @ Check[iSVSchemaLevel[gate, aspec, accessRequest], "TypeOnly"];
  out = <|"URI" -> canonical, "Found" -> True, "Released" -> False, "Adapter" -> aname|>;
  If[StringQ[view], out["View"] = view];
  out = Join[out, <|"Access" -> gate, "RequiresGrantFor" -> reqGrant, "Why" -> Lookup[gate, "Why", {"Denied"}],
    "EffectiveAccessLevel" -> iSVEffectiveLevel[accessRequest]|>];
  If[level === "Off", Return[out, Module]];
  Join[out, <|
    "Schema" -> Quiet @ Check[iSVDeniedSchema[level, canonical, aname, aspec, parsed, normalized, reqGrant],
      <|"Level" -> "TypeOnly", "Exists" -> True|>],
    "Refusal" -> Quiet @ Check[iSVDeniedRefusal[gate, level, canonical, accessRequest], <|"Outcome" -> "NotReleased"|>]|>]];
(* compactText の描画 (sourcevault_get)。止めたときの形と手段を、読める 1 かたまりにする *)
iSVDeniedText[out_Association] := Module[{sc = Lookup[out, "Schema", None], rf = Lookup[out, "Refusal", None], lines = {}, fld},
  fld = Function[f, ToString @ Lookup[f, "Name", "?"] <> " (" <> ToString @ Lookup[f, "Type", "?"] <>
    Which[KeyExistsQ[f, "Chars"], ", " <> ToString[f["Chars"]] <> " chars", KeyExistsQ[f, "Count"], ", " <> ToString[f["Count"]] <> " items",
      KeyExistsQ[f, "Keys"], ", " <> ToString[f["Keys"]] <> " keys", True, ""] <> ")"];
  If[AssociationQ[rf] && StringQ[Lookup[rf, "Reason", None]],
    AppendTo[lines, "Not released. Reason: " <> rf["Reason"] <> "."]];
  If[AssociationQ[rf] && StringQ[Lookup[rf, "Provided", None]], AppendTo[lines, "Provided: " <> rf["Provided"]]];
  If[AssociationQ[sc],
    AppendTo[lines, "Type: " <> ToString @ Lookup[sc, "Kind", "?"] <> " (adapter " <> ToString @ Lookup[sc, "Adapter", "?"] <> ")"];
    If[Lookup[sc, "Level", ""] === "Shape",
      With[{f = Replace[Lookup[sc, "Fields", {}], Except[_List] -> {}]},
        If[f =!= {}, AppendTo[lines, "Fields: " <> StringRiffle[fld /@ f, ", "]]]];
      With[{f = Replace[Lookup[sc, "MetadataFields", {}], Except[_List] -> {}], o = Lookup[sc, "OtherMetadataFields", 0]},
        If[f =!= {} || (IntegerQ[o] && o > 0),
          AppendTo[lines, "Metadata fields: " <> StringRiffle[fld /@ f, ", "] <>
            If[IntegerQ[o] && o > 0, If[f =!= {}, ", ", ""] <> "and " <> ToString[o] <> " more (names not given)", ""]]]];
      With[{c = Replace[Lookup[sc, "Counts", <||>], Except[_Association] -> <||>]},
        If[Length[c] > 0, AppendTo[lines, "Counts: " <> StringRiffle[KeyValueMap[ToString[#1] <> " = " <> ToString[#2] &, c], ", "]]]];
      With[{u = Lookup[sc, "Updated", Missing[]]}, If[StringQ[u], AppendTo[lines, "Updated: " <> u]]];
      With[{v = Replace[Lookup[sc, "Views", {}], Except[_List] -> {}]},
        If[v =!= {}, AppendTo[lines, "Views: " <> StringRiffle[
          (ToString @ Lookup[#, "View", "?"] <> If[TrueQ[Lookup[#, "NeedsGrant", False]], " (needs a grant)", ""]) & /@ v, ", "]]]]]];
  If[AssociationQ[rf] && ListQ[Lookup[rf, "WhatYouCanDo", None]],
    AppendTo[lines, "What you can do: " <> StringRiffle[MapIndexed["(" <> ToString[First[#2]] <> ") " <> ToString[#1] &, rf["WhatYouCanDo"]], "; "] <> "."]];
  If[AssociationQ[rf] && StringQ[Lookup[rf, "Retry", None]], AppendTo[lines, rf["Retry"]]];
  StringRiffle[lines, "\n"]];
iSVDeniedText[_] := "";

Options[SourceVaultMCPGet] = {"Principal" -> Automatic, "Trusted" -> <||>,
  "AccessLevel" -> Automatic, "ReleaseContext" -> None, "Grant" -> None, "View" -> Automatic,
  "AccessProfile" -> Automatic};
SourceVaultMCPGet[uriIn_, OptionsPattern[]] := Module[
  {uri, parsed, canonical, principal, composedScope, accessRequest, aname, aspec, fn, row,
   normalized, gate, reqGrant, vw},
  uri = If[StringQ[uriIn], uriIn, ToString[uriIn]];
  parsed = SourceVaultParseURI[uri];
  If[! TrueQ[Lookup[parsed, "Valid", False]],
    Return[<|"URI" -> uri, "Found" -> False, "Released" -> False,
      "Why" -> {"InvalidURI"}, "Reason" -> Lookup[parsed, "Reason", Missing[]]|>]];
  canonical = With[{c = SourceVaultCanonicalURI[uri]}, If[StringQ[c], c, uri]];
  principal = OptionValue["Principal"];
  If[! AssociationQ[principal],
    principal = SourceVaultNormalizePrincipal[<||>, "Trusted" -> OptionValue["Trusted"]]];
  (* AccessProfile の ScopePolicy を enforcement (明示 profile option 時; 既定は default=非破壊) *)
  composedScope = iSVResolveScopeForRequest[<||>, <||>, OptionValue["AccessProfile"]];
  accessRequest = SourceVaultNormalizeAccessRequest[<|
    "Action" -> "Get", "Principal" -> principal,
    "AccessLevel" -> OptionValue["AccessLevel"],
    "ReleaseContext" -> OptionValue["ReleaseContext"],
    "ScopePolicy" -> composedScope,
    "RequestedKinds" -> {Lookup[parsed, "Namespace", "all"]}|>];
  aname = iSVResolveOwningAdapter[parsed];
  If[! StringQ[aname],
    Return[<|"URI" -> canonical, "Found" -> False, "Released" -> False,
      "Why" -> {"NoResolver"}, "Namespace" -> Lookup[parsed, "Namespace", Missing[]]|>]];
  aspec = SourceVaultResolveMCPDataAdapter[aname];
  fn = Lookup[aspec, "Resolve", None];
  reqGrant = Lookup[aspec, "RequireGrantFor", {}];
  If[fn === None,
    Return[<|"URI" -> canonical, "Found" -> False, "Released" -> False,
      "Adapter" -> aname, "Why" -> {"ResolveNotImplemented"}, "RequiresGrantFor" -> reqGrant|>]];
  row = Quiet @ fn[parsed, accessRequest];
  If[! AssociationQ[row],
    Return[<|"URI" -> canonical, "Found" -> False, "Released" -> False,
      "Adapter" -> aname, "Why" -> {"NotFound"}, "RequiresGrantFor" -> reqGrant|>]];
  normalized = SourceVaultNormalizeSearchResult[row,
    "Adapter" -> aname, "ReleasedProjection" -> "summary",
    "IncludeSnippets" -> True, "IncludeMetadata" -> True, "MaxChars" -> 800];
  (* D3: body/raw/context は grant 必須。grant 検証+scope+非cloud sink+PL上限を通ったら
     adapter の ReadBody で本文を解放 (mail は該当 shard を on-demand 復号; main-kernel のみ)。 *)
  vw = With[{x = OptionValue["View"]}, If[StringQ[x], ToLowerCase[x], "summary"]];
  (* adapter 固有 view (packageapi: contract/scaffolded/guided 等)。
     PublicDoc 前提の projection なので release gate は PL で自明に通る。 *)
  With[{ev = If[AssociationQ[aspec], Lookup[aspec, "ExtraViews", <||>], <||>]},
    If[AssociationQ[ev] && KeyExistsQ[ev, vw],
      Module[{row2 = Quiet @ ev[vw][parsed, accessRequest]},
        Return[If[AssociationQ[row2],
          <|"URI" -> canonical, "Found" -> True, "Released" -> True,
            "Adapter" -> aname, "View" -> vw, "Result" -> row2,
            "RequiresGrantFor" -> reqGrant|>,
          <|"URI" -> canonical, "Found" -> False, "Released" -> False,
            "Adapter" -> aname, "View" -> vw, "Why" -> {"NotFound"},
            "RequiresGrantFor" -> reqGrant|>]]]]];
  If[MemberQ[{"body", "raw", "context"}, vw],
    Return[iSVMCPGetBody[normalized, parsed, aspec, aname, vw,
      OptionValue["Grant"], accessRequest, canonical, reqGrant]]];
  gate = SourceVaultMCPReleaseGate[normalized, accessRequest];
  If[! MemberQ[{"Permit", "Screen"}, Lookup[gate, "Decision"]],
    (* gate で落ちたら内容は返さない。V10 (文書 12 の 5.3 節): 判定に加えて、あること・形 ("Schema")・理由と次の手段 ("Refusal") を返す *)
    Return[iSVDeniedGet[canonical, aname, aspec, parsed, normalized, gate, accessRequest, reqGrant]]];
  (* Screen は summary/snippet を抜いた metadata-only へ降格して返す (§2.6 MetadataOnly)。 *)
  With[{outR = If[Lookup[gate, "Decision"] === "Screen", iSVDowngradeResult[normalized], normalized]},
    <|"URI" -> canonical, "Found" -> True, "Released" -> True, "Adapter" -> aname,
      "Result" -> outR, "Access" -> gate, "RequiresGrantFor" -> reqGrant,
      "EffectiveAccessLevel" -> iSVEffectiveLevel[accessRequest], "AccessRequest" -> accessRequest|>]
];

(* ---- D3: 本文系 view (body/raw/context) の grant gate + 解放 ---- *)
(* grant が当該 URI/kind/view を許可し、かつ sink が非 cloud、PL <= grant.MaxAccessLevel なら Permit。
   本文は grant があっても cloud/Codex sink へは出さない (標準制約)。 *)
iSVGrantPermitsView[grant_Association, canonicalURI_String, kind_String, view_String,
    plevel_, accessRequest_Association] := Module[{v, fields, actions, kinds, refs, maxAL},
  v = SourceVaultMCPVerifyAccessGrant[grant];
  If[! TrueQ[Lookup[v, "Valid", False]],
    Return[<|"Permit" -> False, "Why" -> Prepend[Lookup[v, "Why", {}], "GrantInvalid"]|>]];
  fields = Lookup[v, "AllowedFields", {}]; actions = Lookup[v, "AllowedActions", {}];
  If[! (MemberQ[fields, view] || (view === "body" && MemberQ[actions, "ReadBody"])),
    Return[<|"Permit" -> False, "Why" -> {"ViewNotInGrant"}|>]];
  kinds = Lookup[v, "AllowedKinds", {}];
  If[! (MemberQ[kinds, kind] || MemberQ[kinds, "all"]),
    Return[<|"Permit" -> False, "Why" -> {"KindNotInGrant"}|>]];
  refs = Lookup[v, "AllowedObjectRefs", {}];
  If[! (refs === "All" || (ListQ[refs] && MemberQ[refs, canonicalURI])),
    Return[<|"Permit" -> False, "Why" -> {"ObjectRefNotInGrant"}|>]];
  (* 本文は cloud sink へ出さない (grant があっても hard cap) *)
  If[iSVCloudSinkQ[accessRequest],
    Return[<|"Permit" -> False, "Why" -> {"CloudSinkBlockedForBody"}|>]];
  maxAL = Lookup[v, "MaxAccessLevel", 0.5];
  If[NumericQ[plevel] && NumericQ[maxAL] && plevel > maxAL,
    Return[<|"Permit" -> False, "Why" -> {"PrivacyExceedsGrant"},
      "Level" -> plevel, "MaxAccessLevel" -> maxAL|>]];
  <|"Permit" -> True, "Why" -> {}, "GrantId" -> Lookup[v, "GrantId", Missing[]]|>];

(* adapter hook "BodyGrantRequired" の評価。
   False        -> adapter 全体で grant 不要 (packageapi 等の PublicDoc adapter)
   True / 未指定 -> grant 必須 (既定)
   関数          -> fn[parsed, view, accessRequest] を URI 単位で評価し、**厳密に False を
                   返したときだけ** grant 不要 (pdfindex の公開ドキュメント chunk 等)。
   fail-closed: 判定関数が非 boolean を返す / message を出す / 例外を投げる / そもそも
   評価できない場合はすべて grant 必須 (True) に倒す。 *)
iSVBodyGrantRequiredQ[aspec_, parsed_, view_, accessRequest_] := Module[{v},
  If[! AssociationQ[aspec], Return[True]];
  v = Lookup[aspec, "BodyGrantRequired", True];
  Which[
    v === False, False,
    v === True, True,
    (* 判定関数: 厳密に False を返したときだけ grant 不要。message/例外は Check が True にする *)
    True, (Quiet @ Check[v[parsed, view, accessRequest], True]) =!= False]];

(* ReadBody が公開メタ (Privacy / Title / Citation) を返したら projection に反映する。
   監査の MaxReleasedPrivacy と引用が実データに基づくようにするため。返さない adapter では
   normalized のまま (既存 adapter 非破壊)。 *)
iSVMergeBodyProjection[normalized_Association, body_Association] :=
  Join[normalized, KeyTake[body, {"Privacy", "Title", "Citation"}]];
iSVMergeBodyProjection[normalized_Association, _] := normalized;

iSVMCPGetBody[normalized_Association, parsed_Association, aspec_, aname_String, view_String,
    grant_, accessRequest_Association, canonical_String, reqGrant_] := Module[{plevel, kind, gate, fn, body},
  plevel = Lookup[Lookup[normalized, "Privacy", <||>], "Level", Missing[]];
  kind = ToString @ Lookup[normalized, "Kind", ""];
  (* R-spec §5.6: BodyGrantRequired が grant 不要と判定した view=body は grant なしで解放する
     (packageapi 等の PublicDoc adapter、および pdfindex で公開宣言済みドキュメントの chunk)。
     release gate は通す (PL 0 なので cloud 可)。 *)
  If[view === "body" && AssociationQ[aspec] &&
     ! iSVBodyGrantRequiredQ[aspec, parsed, view, accessRequest],
    Module[{g2, fn2, body2},
      g2 = SourceVaultMCPReleaseGate[normalized, accessRequest];
      If[! MemberQ[{"Permit", "Screen"}, Lookup[g2, "Decision"]],
        (* V10: 止めたときは、形と次の手段も返す (下の iSVDeniedGet) *)
        Return[iSVDeniedGet[canonical, aname, aspec, parsed, normalized, g2, accessRequest, reqGrant, view]]];
      fn2 = If[AssociationQ[aspec], Lookup[aspec, "ReadBody", None], None];
      If[fn2 === None,
        Return[<|"URI" -> canonical, "Found" -> True, "Released" -> False,
          "Adapter" -> aname, "View" -> view, "Why" -> {"BodyNotSupported"}|>]];
      body2 = Quiet @ fn2[parsed, None, accessRequest, view];
      Return[If[AssociationQ[body2],
        Join[<|"URI" -> canonical, "Found" -> True, "Released" -> True,
          "Adapter" -> aname, "View" -> view,
          "Result" -> iSVMergeBodyProjection[normalized, body2],
          "Access" -> <|"Decision" -> "Permit", "Why" -> {"GrantFreePublicDoc"}|>|>,
          KeyTake[body2, {"Body", "Kind", "Chars"}]],
        <|"URI" -> canonical, "Found" -> True, "Released" -> False,
          "Adapter" -> aname, "View" -> view, "Why" -> {"BodyUnavailable"}|>]]]];
  If[! AssociationQ[grant],
    Return[<|"URI" -> canonical, "Found" -> True, "Released" -> False, "Adapter" -> aname,
      "View" -> view, "Why" -> {"GrantRequired"}, "RequiresGrantFor" -> reqGrant,
      "HowToProceed" -> "call sourcevault_request_access for this URI/view, then pass the granted AccessGrant."|>]];
  gate = iSVGrantPermitsView[grant, canonical, kind, view, plevel, accessRequest];
  If[! TrueQ[Lookup[gate, "Permit", False]],
    Return[<|"URI" -> canonical, "Found" -> True, "Released" -> False, "Adapter" -> aname,
      "View" -> view, "Access" -> <|"Decision" -> "Deny", "Why" -> Lookup[gate, "Why", {}]|>,
      "RequiresGrantFor" -> reqGrant|>]];
  fn = If[AssociationQ[aspec], Lookup[aspec, "ReadBody", None], None];
  If[fn === None,
    Return[<|"URI" -> canonical, "Found" -> True, "Released" -> False, "Adapter" -> aname,
      "View" -> view, "Why" -> {"BodyNotSupported"}, "RequiresGrantFor" -> reqGrant|>]];
  body = Quiet @ fn[parsed, grant, accessRequest, view];
  If[! AssociationQ[body],
    Return[<|"URI" -> canonical, "Found" -> True, "Released" -> False, "Adapter" -> aname,
      "View" -> view,
      "Why" -> {Which[
        MatchQ[body, Missing["MainKernelOnly"]], "BodyRequiresMainKernel",
        MatchQ[body, Missing["RawNotReleased"]], "RawNotReleased",
        True, "BodyUnavailable"]},
      "RequiresGrantFor" -> reqGrant|>]];
  Join[<|"URI" -> canonical, "Found" -> True, "Released" -> True, "Adapter" -> aname, "View" -> view,
    "Result" -> normalized,
    "Access" -> <|"Decision" -> "Permit", "Why" -> {}, "GrantId" -> Lookup[gate, "GrantId", Missing[]]|>,
    "GrantId" -> Lookup[gate, "GrantId", Missing[]]|>,
    KeyTake[body, {"Body", "Kind", "Chars"}]]];

(* ============================================================
   Phase D / Increment D1 -- AccessGrant (HMAC) + 申請/承認 poll
   (universal spec §2.3 / §11.3)
   配置前提 (2026-06-17 ユーザー決定): **MCP service と grant 承認 (NB) は同一マシン**。
   よって署名鍵・申請 queue とも machine-local の LocalState (%LOCALAPPDATA%, Dropbox 非同期)
   に置き、同一マシン内で mint→verify が完結する。
   - 署名鍵: LocalState/secrets/sourcevault-grant-signing-key.json は **machine-local の
     ローカル秘密** (web サーバのセッション署名鍵に相当)。Dropbox には出さず、既存の
     SourceVaultExportKeyBundle/ImportKeyBundle (共有データ復号用 master 鍵の移送) には
     **意図的に含めない** (grant は短命かつマシン内完結で可搬不要、非可搬の方が安全)。
     各マシンが SourceVaultMCPEnsureGrantKey[] で自分用を生成する。MCP transport token とも別。
     crypto は SourceVault_crypto.wl の公開ラッパー使用。
   - 署名対象は iSVJSONSafe → JSON round-trip → SourceVaultCanonicalJSONBytes に正規化し、
     JSON serialize/deserialize 境界 (status sidecar / tool 応答) で署名が壊れないようにする。
   - 申請 queue: LocalState/hotlog/mcp_access_requests/YYYY-MM.jsonl (append-only)、
     決定 sidecar: .../status/<requestId>.json。
   - D1 は grant の発行・検証・申請/承認フローまで。本文の実解放は D3。
   ============================================================ *)

iSVCryptoReadyQ[] := Length[DownValues[SourceVault`SourceVaultHMACSHA256Hex]] > 0 &&
  Length[DownValues[SourceVault`SourceVaultCanonicalJSONBytes]] > 0;

iSVLocalStateDir[] := With[{r = Quiet @ SourceVault`SourceVaultRoot["LocalState"]},
  If[StringQ[r], r, $Failed]];
iSVSecretsDir[] := With[{ls = iSVLocalStateDir[]}, If[StringQ[ls], FileNameJoin[{ls, "secrets"}], $Failed]];

(* ---- UTC 時刻ヘルパー (AbsoluteTime は TZ 非依存の絶対時刻) ---- *)
iSVUTCNowString[] := DateString[TimeZoneConvert[Now, 0], "ISODateTime"] <> "Z";
iSVUTCPlusString[sec_] := DateString[TimeZoneConvert[DatePlus[Now, {sec, "Second"}], 0], "ISODateTime"] <> "Z";
iSVNowAbs[] := AbsoluteTime[TimeZoneConvert[Now, 0]];
iSVParseUTCAbs[s_] := If[! StringQ[s], $Failed,
  Quiet @ Check[AbsoluteTime[DateObject[StringTrim[s, "Z"], TimeZone -> 0]], $Failed]];
iSVUTCExpiredQ[iso_] := With[{a = iSVParseUTCAbs[iso]}, ! NumericQ[a] || a <= iSVNowAbs[]];

(* ---- JSON file I/O ---- *)
iSVReadJSONFile[path_] := If[StringQ[path] && FileExistsQ[path],
  Quiet @ Check[Import[path, "RawJSON"], $Failed], $Failed];
iSVWriteJSONFile[path_String, assoc_] := Module[{dir = DirectoryName[path]},
  If[! DirectoryQ[dir], Quiet@CreateDirectory[dir, CreateIntermediateDirectories -> True]];
  Quiet @ Check[Export[path, iSVJSONSafe[assoc], "RawJSON"]; path, $Failed]];
(* 旧形式 (2026-07-03 以前の iSVAppendJSONL) は ExportString["RawJSON"] の戻り
   (UTF-8 バイトが Latin-1 codepoint 展開された String) を StringToByteArray["UTF-8"]
   で書いていたため、ディスク上の日本語は二重 UTF-8 エンコード。
   一度 decode した行の codepoint が全て <256 で、codepoint 列を byte 列として
   再解釈すると valid UTF-8 になる行は旧形式とみなして復号する。
   codepoint >255 (日本語等) を含む行は単一エンコード (現行形式) 確定。
   旧形式の行は単一エンコードとしても JSON parse 自体は成功してしまう
   (化けた文字列が黙って返る) ため、parse 失敗ではなく codepoint 判定で分岐する。 *)
iSVJSONLDecodeLegacyLine[line_String] := Module[{codes, s},
  codes = ToCharacterCode[line];
  If[codes === {} || Max[codes] < 128 || Max[codes] > 255, Return[line]];
  s = Quiet @ Check[ByteArrayToString[ByteArray[codes], "UTF-8"], $Failed];
  If[StringQ[s], s, line]];
(* parse は ImportByteArray 経由 (テキスト→UTF-8 バイト→RawJSON)。
   ImportString[s, "RawJSON"] は codepoint >255 (日本語等) を含む String だと
   $Failed になるため使えない (wolframscript 実測)。 *)
iSVParseJSONLLine[line_String] := With[{txt = iSVJSONLDecodeLegacyLine[line]},
  Quiet @ Check[
    ImportByteArray[StringToByteArray[txt, "UTF-8"], "RawJSON"],
    (* 最終 fallback: 旧 read 経路そのまま (byte 再解釈 parse) *)
    Quiet @ Check[ImportString[line, "RawJSON"], Nothing]]];
iSVReadJSONLFile[path_] := Module[{raw, lines},
  raw = Quiet @ Check[ByteArrayToString[ReadByteArray[path], "UTF-8"], ""];
  If[! StringQ[raw], Return[{}]];
  lines = Select[StringSplit[raw, "\n"], StringTrim[#] =!= "" &];
  Select[iSVParseJSONLLine[StringTrim[#]] & /@ lines, AssociationQ]];
iSVAppendJSONL[path_String, assoc_] := Module[{dir = DirectoryName[path], ba},
  If[! DirectoryQ[dir], Quiet@CreateDirectory[dir, CreateIntermediateDirectories -> True]];
  (* ExportByteArray で単一 UTF-8 エンコード (iSMAppendJSONL / iMCPJSONText と同方式)。
     ExportString["RawJSON"] は日本語 Windows で UTF-8 バイトを Latin-1 codepoint
     展開した String を返すため、StringToByteArray["UTF-8"] と組むと二重エンコード
     してディスク上の JSONL が外部ツール (Python / jq / iSMReadJSONL) から
     文字化けして見える。旧形式ファイルは iSVReadJSONLFile が fallback 復号する。 *)
  ba = Quiet @ Check[ExportByteArray[iSVJSONSafe[assoc], "RawJSON", "Compact" -> True], $Failed];
  If[! ByteArrayQ[ba], Return[$Failed]];
  Quiet @ Check[Module[{strm = OpenAppend[path, BinaryFormat -> True]},
    If[Head[strm] =!= OutputStream, $Failed,
      WithCleanup[
        BinaryWrite[strm, ba]; BinaryWrite[strm, StringToByteArray["\n", "UTF-8"]]; path,
        Quiet @ Close[strm]]]], $Failed]];

(* ---- 署名鍵 ---- *)
iSVGrantKeyFile[] := With[{d = iSVSecretsDir[]},
  If[StringQ[d], FileNameJoin[{d, "sourcevault-grant-signing-key.json"}], $Failed]];
SourceVaultMCPEnsureGrantKey[] := Module[{path, cur},
  path = iSVGrantKeyFile[];
  If[! StringQ[path], Return[Failure["LocalStateUnresolved", <|"Key" -> "LocalState"|>]]];
  cur = iSVReadJSONFile[path];
  If[AssociationQ[cur] && StringQ[Lookup[cur, "Key", Null]],
    Return[<|"KeyId" -> Lookup[cur, "KeyId", "grant-hmac-v1"], "Created" -> False, "Path" -> path|>]];
  iSVWriteJSONFile[path, <|"KeyId" -> "grant-hmac-v1",
    "Key" -> BaseEncode[ByteArray[RandomInteger[{0, 255}, 32]]],
    "Algorithm" -> "HMAC-SHA256", "CreatedAtUTC" -> iSVUTCNowString[]|>];
  <|"KeyId" -> "grant-hmac-v1", "Created" -> True, "Path" -> path|>];
iSVGrantKeyRecord[] := iSVReadJSONFile[iSVGrantKeyFile[]];
iSVGrantKeyBytes[] := Module[{rec = iSVGrantKeyRecord[], b},
  If[! AssociationQ[rec], Return[Missing["NoKey"]]];
  b = Lookup[rec, "Key", Missing[]];
  If[! StringQ[b], Return[Missing["NoKey"]]];
  With[{d = Quiet@Check[BaseDecode[b], $Failed]}, If[Head[d] === ByteArray, d, Missing["BadKey"]]]];
iSVGrantKeyId[] := With[{rec = iSVGrantKeyRecord[]},
  If[AssociationQ[rec], Lookup[rec, "KeyId", "grant-hmac-v1"], "grant-hmac-v1"]];

(* ---- revocation epoch (revoke-all) ---- *)
iSVRevEpochFile[] := With[{d = iSVSecretsDir[]},
  If[StringQ[d], FileNameJoin[{d, "sourcevault-grant-revocation-epoch.json"}], $Failed]];
iSVCurrentRevEpoch[] := With[{rec = iSVReadJSONFile[iSVRevEpochFile[]]},
  If[AssociationQ[rec] && IntegerQ[Lookup[rec, "Epoch", Null]], rec["Epoch"], 0]];
SourceVaultMCPRevokeAllGrants[] := Module[{path = iSVRevEpochFile[], e},
  If[! StringQ[path], Return[Failure["LocalStateUnresolved", <||>]]];
  e = iSVCurrentRevEpoch[] + 1;
  iSVWriteJSONFile[path, <|"Epoch" -> e, "BumpedAtUTC" -> iSVUTCNowString[]|>];
  <|"Status" -> "Revoked", "Epoch" -> e|>];

(* ---- grant 署名: JSON 境界で安定するよう round-trip 後に canonical 化 ---- *)
iSVStableBytes[g_] := Module[{rt},
  rt = Quiet @ Check[ImportString[ExportString[iSVJSONSafe[g], "RawJSON"], "RawJSON"], iSVJSONSafe[g]];
  SourceVault`SourceVaultCanonicalJSONBytes[rt]];
iSVGrantDigest[g_] := Hash[iSVStableBytes[KeyDrop[g, {"Digest", "Signature"}]], "SHA256", "HexString"];
iSVGrantSignature[g_, keyBytes_ByteArray] :=
  SourceVault`SourceVaultHMACSHA256Hex[keyBytes, iSVStableBytes[KeyDrop[g, {"Signature"}]]];
iSVGrantExpiredQ[g_] := iSVUTCExpiredQ[Lookup[g, "ExpiresAtUTC", ""]];

SourceVaultMCPMintAccessGrant[spec_Association] := Module[{keyBytes, g, ttl},
  If[! iSVCryptoReadyQ[], Return[Failure["CryptoUnavailable", <||>]]];
  keyBytes = iSVGrantKeyBytes[];
  If[Head[keyBytes] =!= ByteArray,
    Return[Failure["GrantKeyUnavailable", <|"Hint" -> "SourceVaultMCPEnsureGrantKey[] を先に実行"|>]]];
  (* 既定 900s。負値も許す (即期限切れ grant は DOA で害がなく、期限ロジックの検証に使える) *)
  ttl = With[{t = Lookup[spec, "TTLSeconds", 900]}, If[IntegerQ[t], t, 900]];
  g = <|
    "GrantId" -> "grant-" <> StringReplace[CreateUUID[], "-" -> ""],
    "IssuedBy" -> ToString @ Lookup[spec, "IssuedBy", "NBAccess"],
    "Principal" -> Lookup[spec, "Principal", <||>],
    "AllowedActions" -> Lookup[spec, "AllowedActions", {}],
    "AllowedKinds" -> Lookup[spec, "AllowedKinds", {}],
    "AllowedObjectRefs" -> Lookup[spec, "AllowedObjectRefs", {}],
    "MaxAccessLevel" -> N @ With[{m = Lookup[spec, "MaxAccessLevel", 0.5]}, If[NumericQ[m], m, 0.5]],
    "AllowedFields" -> Lookup[spec, "AllowedFields", {}],
    "Purpose" -> ToString @ Lookup[spec, "Purpose", ""],
    "Sink" -> ToString @ Lookup[spec, "Sink", "LocalOnly"],
    "ExpiresAtUTC" -> iSVUTCPlusString[ttl],
    "RevocationEpoch" -> iSVCurrentRevEpoch[],
    "KeyId" -> iSVGrantKeyId[]|>;
  (* MaxPrivacyLevel は数値指定時のみ含める (Missing を JSON に残さない) *)
  If[NumericQ[Lookup[spec, "MaxPrivacyLevel", Null]],
    g = Append[g, "MaxPrivacyLevel" -> N[spec["MaxPrivacyLevel"]]]];
  (* grant 本体を JSON-native 化 (Principal 等の Missing→Null)。返す grant をそのまま
     serialize でき、署名も保存/復元境界と一致する (iSVStableBytes も round-trip するので冪等)。 *)
  g = iSVJSONSafe[g];
  g = Append[g, "Digest" -> iSVGrantDigest[g]];
  g = Append[g, "Signature" -> iSVGrantSignature[g, keyBytes]];
  g];

SourceVaultMCPVerifyAccessGrant[grant_Association] := Module[{keyBytes, e},
  If[! iSVCryptoReadyQ[], Return[<|"Valid" -> False, "Why" -> {"CryptoUnavailable"}|>]];
  keyBytes = iSVGrantKeyBytes[];
  If[Head[keyBytes] =!= ByteArray, Return[<|"Valid" -> False, "Why" -> {"KeyUnavailable"}|>]];
  If[ToString@Lookup[grant, "KeyId", ""] =!= iSVGrantKeyId[],
    Return[<|"Valid" -> False, "Why" -> {"KeyIdMismatch"}|>]];
  If[! SourceVault`SourceVaultConstantTimeEqualQ[ToString@Lookup[grant, "Digest", ""], iSVGrantDigest[grant]],
    Return[<|"Valid" -> False, "Why" -> {"DigestMismatch"}|>]];
  If[! SourceVault`SourceVaultConstantTimeEqualQ[ToString@Lookup[grant, "Signature", ""],
       iSVGrantSignature[grant, keyBytes]],
    Return[<|"Valid" -> False, "Why" -> {"SignatureMismatch"}|>]];
  If[iSVGrantExpiredQ[grant],
    Return[<|"Valid" -> False, "Why" -> {"Expired"}, "ExpiresAtUTC" -> Lookup[grant, "ExpiresAtUTC", Missing[]]|>]];
  e = Lookup[grant, "RevocationEpoch", 0];
  If[! IntegerQ[e] || e < iSVCurrentRevEpoch[], Return[<|"Valid" -> False, "Why" -> {"Revoked"}|>]];
  <|"Valid" -> True, "Why" -> {}, "GrantId" -> Lookup[grant, "GrantId", Missing[]],
    "Principal" -> Lookup[grant, "Principal", <||>],
    "AllowedActions" -> Lookup[grant, "AllowedActions", {}],
    "AllowedKinds" -> Lookup[grant, "AllowedKinds", {}],
    "AllowedObjectRefs" -> Lookup[grant, "AllowedObjectRefs", {}],
    "AllowedFields" -> Lookup[grant, "AllowedFields", {}],
    "MaxAccessLevel" -> Lookup[grant, "MaxAccessLevel", Missing[]],
    "Sink" -> Lookup[grant, "Sink", Missing[]],
    "ExpiresAtUTC" -> Lookup[grant, "ExpiresAtUTC", Missing[]]|>];
SourceVaultMCPVerifyAccessGrant[_] := <|"Valid" -> False, "Why" -> {"NotAssociation"}|>;

(* ---- 申請 queue / status sidecar ---- *)
iSVAccessReqDir[] := With[{ls = iSVLocalStateDir[]},
  If[StringQ[ls], FileNameJoin[{ls, "hotlog", "mcp_access_requests"}], $Failed]];
iSVAccessReqMonthFile[] := With[{d = iSVAccessReqDir[]},
  If[StringQ[d], FileNameJoin[{d, DateString[TimeZoneConvert[Now, 0], {"Year", "-", "Month"}] <> ".jsonl"}], $Failed]];
iSVAccessStatusFile[reqId_String] := With[{d = iSVAccessReqDir[]},
  If[StringQ[d], FileNameJoin[{d, "status", reqId <> ".json"}], $Failed]];
iSVReadAllRequests[] := Module[{dir = iSVAccessReqDir[]},
  If[! StringQ[dir] || ! DirectoryQ[dir], Return[{}]];
  Join @@ (iSVReadJSONLFile /@ FileNames["*.jsonl", dir, 1])];
iSVFindRequest[reqId_String] :=
  SelectFirst[iSVReadAllRequests[], Lookup[#, "RequestId", ""] === reqId &, Missing["NotFound"]];
iSVReadStatus[reqId_String] := iSVReadJSONFile[iSVAccessStatusFile[reqId]];
iSVReqExpiredQ[req_] := iSVUTCExpiredQ[Lookup[req, "ExpiresAtUTC", ""]];

SourceVaultMCPRequestAccess[spec_Association] := Module[{reqId, ttl, rec, path},
  reqId = "req-" <> StringReplace[CreateUUID[], "-" -> ""];
  ttl = With[{t = Lookup[spec, "TTLSeconds", 3600]}, If[IntegerQ[t] && t > 0, t, 3600]];
  rec = <|
    "RequestId" -> reqId, "Type" -> "MCPAccessRequest",
    "RequestedAtUTC" -> iSVUTCNowString[], "ExpiresAtUTC" -> iSVUTCPlusString[ttl],
    "Principal" -> Lookup[spec, "Principal", <||>],
    "Action" -> ToString @ Lookup[spec, "Action", "ReadBody"],
    "ObjectRefs" -> Lookup[spec, "ObjectRefs", {}],
    "Kinds" -> Lookup[spec, "Kinds", {}],
    "Fields" -> Lookup[spec, "Fields", {}],
    "Purpose" -> ToString @ Lookup[spec, "Purpose", ""],
    "Sink" -> ToString @ Lookup[spec, "Sink", "LocalOnly"],
    "RequestedAccessLevel" -> With[{r = Lookup[spec, "RequestedAccessLevel", Missing[]]},
      If[NumericQ[r], N[r], Missing["NotSpecified"]]],
    "ReleaseContext" -> With[{c = Lookup[spec, "ReleaseContext", None]}, If[StringQ[c], c, Null]],
    "Status" -> "Pending"|>;
  path = iSVAccessReqMonthFile[];
  If[! StringQ[path], Return[Failure["LocalStateUnresolved", <||>]]];
  If[iSVAppendJSONL[path, rec] === $Failed, Return[Failure["QueueWriteFailed", <||>]]];
  <|"RequestId" -> reqId, "Status" -> "Pending", "ExpiresAtUTC" -> rec["ExpiresAtUTC"],
    "HowToProceed" -> "poll sourcevault_access_status with this RequestId; a human approves in Mathematica."|>];

SourceVaultMCPAccessStatus[requestId_String] := Module[{st, req, grant},
  st = iSVReadStatus[requestId];
  If[AssociationQ[st],
    Which[
      Lookup[st, "Status", ""] === "Granted",
        grant = Lookup[st, "Grant", Missing[]];
        If[AssociationQ[grant] && iSVGrantExpiredQ[grant],
          <|"Status" -> "Expired", "RequestId" -> requestId|>,
          <|"Status" -> "Granted", "RequestId" -> requestId, "Grant" -> grant|>],
      Lookup[st, "Status", ""] === "Denied",
        <|"Status" -> "Denied", "RequestId" -> requestId, "Reason" -> Lookup[st, "Reason", ""]|>,
      True, <|"Status" -> ToString@Lookup[st, "Status", "Unknown"], "RequestId" -> requestId|>],
    (* 未決 *)
    req = iSVFindRequest[requestId];
    If[! AssociationQ[req], Return[<|"Status" -> "NotFound", "RequestId" -> requestId|>]];
    If[iSVReqExpiredQ[req],
      <|"Status" -> "Expired", "RequestId" -> requestId|>,
      <|"Status" -> "Pending", "RequestId" -> requestId|>]]];

(* ---- main kernel helpers (承認 UI) ---- *)
Options[SourceVaultMCPPendingAccessRequests] = {"IncludeExpired" -> False};
SourceVaultMCPPendingAccessRequests[OptionsPattern[]] := Module[{all, inclExp},
  inclExp = TrueQ[OptionValue["IncludeExpired"]];
  all = iSVReadAllRequests[];
  Select[all, (! AssociationQ[iSVReadStatus[Lookup[#, "RequestId", ""]]]) &&
    (inclExp || ! iSVReqExpiredQ[#]) &]];

(* #4 承認時ポリシーゲート: 要求 objectRef のうち revoke 済みのものを返す (best-effort)。
   objectId は URI の Id segment (mail=svmail-.., eagle=eagle-..)。revocation API 未ロード or
   "All"/非リストなら検査せず {} (= fail-open; 一致した revoked のみ拒否するので誤拒否しない)。 *)
iSVApprovalRevokedRefs[refs_] :=
  If[refs === "All" || ! ListQ[refs] ||
     Length[DownValues[SourceVault`SourceVaultObjectRevocationStatus]] == 0, {},
   Select[refs, Function[uri,
     Module[{p, oid, st},
       p = SourceVaultParseURI[ToString[uri]];
       oid = If[AssociationQ[p], ToString @ Lookup[p, "Id", ""], ""];
       If[oid === "", False,
         st = Quiet @ SourceVault`SourceVaultObjectRevocationStatus[oid];
         AssociationQ[st] && TrueQ[Lookup[st, "Revoked", False]]]]]]];

Options[SourceVaultMCPApproveAccessRequest] = {"MaxAccessLevel" -> Automatic,
  "AllowedActions" -> Automatic, "AllowedKinds" -> Automatic, "AllowedObjectRefs" -> Automatic,
  "AllowedFields" -> Automatic, "Sink" -> Automatic, "TTLSeconds" -> 900,
  "ReleaseContext" -> Automatic};
SourceVaultMCPApproveAccessRequest[requestId_String, OptionsPattern[]] := Module[
  {req, gspec, grant, sf, refs, revoked, rc, ctxMax, revChecked, requested},
  req = iSVFindRequest[requestId];
  If[! AssociationQ[req], Return[Failure["RequestNotFound", <|"RequestId" -> requestId|>]]];
  (* 申請値を既定に、opts で厳しく上書き (緩める想定はしない)。human 承認 + policy gate の二段。 *)
  requested = With[{o = OptionValue["MaxAccessLevel"]},
    If[NumericQ[o], o, With[{r = Lookup[req, "RequestedAccessLevel", Missing[]]}, If[NumericQ[r], r, 0.5]]]];
  gspec = <|
    "Principal" -> Lookup[req, "Principal", <||>],
    "AllowedActions" -> With[{o = OptionValue["AllowedActions"]},
      If[o === Automatic, {Lookup[req, "Action", "ReadBody"]}, o]],
    "AllowedKinds" -> With[{o = OptionValue["AllowedKinds"]}, If[o === Automatic, Lookup[req, "Kinds", {}], o]],
    "AllowedObjectRefs" -> With[{o = OptionValue["AllowedObjectRefs"]},
      If[o === Automatic, Lookup[req, "ObjectRefs", {}], o]],
    "AllowedFields" -> With[{o = OptionValue["AllowedFields"]}, If[o === Automatic, Lookup[req, "Fields", {}], o]],
    "MaxAccessLevel" -> requested,
    "Sink" -> With[{o = OptionValue["Sink"]}, If[o === Automatic, Lookup[req, "Sink", "LocalOnly"], o]],
    "Purpose" -> Lookup[req, "Purpose", ""], "TTLSeconds" -> OptionValue["TTLSeconds"]|>;
  sf = iSVAccessStatusFile[requestId];
  If[! StringQ[sf], Return[Failure["LocalStateUnresolved", <||>]]];
  refs = Lookup[gspec, "AllowedObjectRefs", {}];
  revChecked = Length[DownValues[SourceVault`SourceVaultObjectRevocationStatus]] > 0;
  (* (a) revoke 済み objectRef は承認拒否 *)
  revoked = iSVApprovalRevokedRefs[refs];
  If[revoked =!= {},
    iSVWriteJSONFile[sf, <|"RequestId" -> requestId, "Status" -> "Denied",
      "DecidedAtUTC" -> iSVUTCNowString[], "Reason" -> "RevokedObjectRefs",
      "PolicyGate" -> <|"RevocationChecked" -> True, "RevokedRefs" -> revoked|>|>];
    Return[Failure["RevokedObjectRefs", <|"RequestId" -> requestId, "RevokedRefs" -> revoked|>]]];
  (* (b) ReleaseContext 指定時は grant の MaxAccessLevel を context の MaxPrivacyLevel で cap *)
  rc = With[{o = OptionValue["ReleaseContext"]},
    If[StringQ[o], o, With[{r = Lookup[req, "ReleaseContext", None]}, If[StringQ[r], r, None]]]];
  ctxMax = iSVResolveReleaseContextMax[rc];
  If[NumericQ[ctxMax],
    gspec = Append[gspec, "MaxAccessLevel" -> Min[requested, ctxMax]]];
  grant = SourceVaultMCPMintAccessGrant[gspec];
  If[! AssociationQ[grant], Return[grant]];
  iSVWriteJSONFile[sf, <|"RequestId" -> requestId, "Status" -> "Granted",
    "DecidedAtUTC" -> iSVUTCNowString[], "Grant" -> grant,
    "PolicyGate" -> <|"RevocationChecked" -> revChecked, "RevokedRefs" -> {},
      "ReleaseContext" -> If[StringQ[rc], rc, Null],
      "AppliedLevelCap" -> If[NumericQ[ctxMax], ctxMax, Null]|>|>];
  grant];

SourceVaultMCPDenyAccessRequest[requestId_String, reason_String : ""] := Module[{sf},
  sf = iSVAccessStatusFile[requestId];
  If[! StringQ[sf], Return[Failure["LocalStateUnresolved", <||>]]];
  iSVWriteJSONFile[sf, <|"RequestId" -> requestId, "Status" -> "Denied",
    "DecidedAtUTC" -> iSVUTCNowString[], "Reason" -> reason|>];
  <|"Status" -> "Denied", "RequestId" -> requestId|>];

(* ============================================================
   Phase F / §12 -- ClaudeOrchestrator feedback bridge (MVP = 記録のみ)
   feedback event を LocalState/hotlog/mcp_feedback/YYYY-MM.jsonl へ append-only。
   service kernel が単一書き手 (tool dispatch は service 内で走る)。
   Orchestrator 側の queue/accept/reject/subtask 昇格は将来 (本実装に含めない)。
   ============================================================ *)

$svFeedbackKinds = {"HelpRequest", "SubtaskProposal", "AccessRequest",
  "Critique", "Correction", "SessionNote"};

iSVFeedbackDir[] := With[{ls = iSVLocalStateDir[]},
  If[StringQ[ls], FileNameJoin[{ls, "hotlog", "mcp_feedback"}], $Failed]];
iSVFeedbackMonthFile[] := With[{d = iSVFeedbackDir[]},
  If[StringQ[d], FileNameJoin[{d, DateString[TimeZoneConvert[Now, 0], {"Year", "-", "Month"}] <> ".jsonl"}], $Failed]];
iSVFeedbackFiles[] := With[{dir = iSVFeedbackDir[]},
  If[! StringQ[dir] || ! DirectoryQ[dir], {}, FileNames["*.jsonl", dir, 1]]];

SourceVaultMCPSubmitFeedback[spec_Association] := Module[
  {kind, eid, self, sid, bid, sessMax, batchMax, effPL, payloadIn, payload, env, path},
  kind = ToString @ Lookup[spec, "Kind", "SessionNote"];
  If[! MemberQ[$svFeedbackKinds, kind],
    Return[Failure["InvalidFeedbackKind", <|"Kind" -> kind, "Allowed" -> $svFeedbackKinds|>]]];
  eid = "fb-" <> StringReplace[CreateUUID[], "-" -> ""];
  self = With[{p = Lookup[spec, "PrivacyLevel", 0.5]}, If[NumericQ[p], N[p], 0.5]];
  sid = ToString @ Lookup[spec, "SessionId",
    Lookup[Lookup[spec, "Target", <||>], "SessionId", "Unknown"]];
  bid = Lookup[spec, "BatchId", Missing[]];
  (* §12.3: Payload.Text は LLM 出力。自己申告だけに依存せず、同一 session / batch の observed-read max
     (Inc6 hotlog) を継承して privacy を引き上げる。best-effort (hotlog 無 -> 0)。 *)
  sessMax = Quiet @ SourceVaultObservedReadMax[
    SourceVaultMCPCallsRecent["SessionId" -> sid], "Default" -> 0.0];
  batchMax = If[StringQ[bid],
    Quiet @ SourceVaultObservedReadMax[
      SourceVaultMCPCallsRecent["BatchId" -> bid], "Default" -> 0.0], 0.0];
  If[! NumericQ[sessMax], sessMax = 0.0]; If[! NumericQ[batchMax], batchMax = 0.0];
  effPL = Max[self, sessMax, batchMax];
  payloadIn = With[{p = Lookup[spec, "Payload", <||>]}, If[AssociationQ[p], p, <||>]];
  payload = <|
    "Text" -> ToString @ Lookup[payloadIn, "Text", Lookup[spec, "Text", ""]],
    "Goal" -> Lookup[payloadIn, "Goal", Lookup[spec, "Goal", Missing["NotSpecified"]]],
    "SuggestedRole" -> Lookup[payloadIn, "SuggestedRole", Lookup[spec, "SuggestedRole", Missing["NotSpecified"]]],
    "SuggestedCapabilities" -> Lookup[payloadIn, "SuggestedCapabilities", Lookup[spec, "SuggestedCapabilities", {}]],
    "RequestedData" -> Lookup[payloadIn, "RequestedData", Lookup[spec, "RequestedData", {}]],
    "EvidenceRefs" -> Lookup[payloadIn, "EvidenceRefs", Lookup[spec, "EvidenceRefs", {}]]|>;
  env = <|
    "EventId" -> eid, "Type" -> "MCPFeedbackEvent", "Kind" -> kind,
    "From" -> Lookup[spec, "Principal", <||>],
    "Target" -> <|"System" -> "ClaudeOrchestrator", "SessionId" -> sid|>,
    "BatchId" -> bid,
    "Payload" -> payload, "PrivacyLevel" -> effPL,
    "PrivacyBasis" -> <|"SelfReported" -> self,
      "SessionObservedReadMax" -> sessMax, "BatchObservedReadMax" -> batchMax,
      "Policy" -> "MaxObservedInput"|>,
    (* feedback は cloud/remote participant へ再送され得るため、>=0.5 は送信前 review を要求 (§12.3)。 *)
    "RequireReview" -> (effPL >= 0.5),
    "CreatedAtUTC" -> iSVUTCNowString[],
    "RequireApproval" -> TrueQ[Lookup[spec, "RequireApproval", False]],
    "Status" -> "Queued"|>;
  path = iSVFeedbackMonthFile[];
  If[! StringQ[path], Return[Failure["LocalStateUnresolved", <||>]]];
  If[iSVAppendJSONL[path, env] === $Failed, Return[Failure["FeedbackWriteFailed", <||>]]];
  <|"EventId" -> eid, "Status" -> "Queued", "Kind" -> kind,
    "PrivacyLevel" -> effPL, "RequireReview" -> (effPL >= 0.5)|>];

Options[SourceVaultMCPFeedbackQueue] = {"Kind" -> All, "Status" -> All, "Limit" -> Automatic};
SourceVaultMCPFeedbackQueue[OptionsPattern[]] := Module[{all, kind, status, lim},
  all = Join @@ (iSVReadJSONLFile /@ iSVFeedbackFiles[]);
  kind = OptionValue["Kind"]; status = OptionValue["Status"]; lim = OptionValue["Limit"];
  If[StringQ[kind], all = Select[all, Lookup[#, "Kind", ""] === kind &]];
  If[StringQ[status], all = Select[all, Lookup[#, "Status", ""] === status &]];
  all = SortBy[all, Lookup[#, "CreatedAtUTC", ""] &];
  If[IntegerQ[lim] && lim >= 0, all = Take[all, -Min[Length[all], lim]]];
  all];

(* ============================================================
   Universal MCP Access -- artifact deposit (universal spec §10.7 / §10.7.2 / §11.5)
   b Part A / deposit。mode "plan" は §10.7.2 の privacy/tag 継承を計算し書き込まない。
   PrivacyLevel = Max[要求, Session/Batch observed-read max]、自己申告 SourceRefs が observed read で
   裏付けられない場合は fail-closed 0.75 floor。mode "commit" (実書込) は後続 increment。
   ============================================================ *)

(* inputRefs/citationRefs/promptRefs を canonical sv:// URI 集合に正規化する。 *)
iSVDepositCanonRefs[refs_] := If[! ListQ[refs], {},
  DeleteCases[
    Map[Function[u,
      If[StringQ[u],
        With[{c = Quiet @ SourceVaultCanonicalURI[u]}, If[StringQ[c], c, u]],
        Nothing]], refs],
    Nothing]];

(* ---- deposit commit のストレージ / quota / content (§11.5) ---- *)
$svDepositMaxBytes = 5*1024*1024;              (* 単一 deposit payload 上限 5MB *)
$svDepositMaxItemsPerSession = 200;            (* per-session / per-batch 件数上限 *)
$svDepositMaxBytesPerSession = 50*1024*1024;   (* per-session / per-batch 総バイト上限 *)

iSVDepositsDir[] := With[{ls = iSVLocalStateDir[]},
  If[StringQ[ls], FileNameJoin[{ls, "hotlog", "mcp_deposits"}], $Failed]];
iSVDepositsMonthFile[] := With[{d = iSVDepositsDir[]},
  If[StringQ[d],
    FileNameJoin[{d, DateString[TimeZoneConvert[Now, 0], {"Year", "-", "Month"}] <> ".jsonl"}], $Failed]];
iSVDepositsFiles[] := With[{dir = iSVDepositsDir[]},
  If[! StringQ[dir] || ! DirectoryQ[dir], {}, FileNames["*.jsonl", dir, 1]]];
iSVDepositIdempotencyFile[] := With[{d = iSVDepositsDir[]},
  If[StringQ[d], FileNameJoin[{d, "idempotency.json"}], $Failed]];

(* per-session / per-batch の deposit 使用量 (件数・バイト)。shared principal 下では session/batch が主キー。 *)
iSVDepositUsage[sid_, bid_] := Module[{recs},
  recs = Select[Join @@ (iSVReadJSONLFile /@ iSVDepositsFiles[]),
    AssociationQ[#] && (Lookup[#, "SessionId", ""] === sid ||
      (StringQ[bid] && Lookup[#, "BatchId", ""] === bid)) &];
  <|"Items" -> Length[recs],
    "Bytes" -> Total[Cases[Lookup[#, "Bytes", 0] & /@ recs, _?NumericQ]]|>];

(* content -> <|Bytes(ByteArray), Text(artifact 用), Binary|>。utf-8 は text 本体、base64 は decode。 *)
iSVDepositContentBytes[content_Association, title_] := Module[{enc, text, bytes},
  enc = ToLowerCase[ToString[Lookup[content, "encoding", "utf-8"]]];
  Which[
    enc === "base64",
      bytes = Quiet @ Check[
        BaseDecode[ToString @ Lookup[content, "data", Lookup[content, "text", ""]]], $Failed];
      If[Head[bytes] =!= ByteArray, Return[$Failed]];
      <|"Bytes" -> bytes,
        "Text" -> If[StringQ[title] && title =!= "", title, "[binary deposit]"], "Binary" -> True|>,
    True,
      text = ToString @ Lookup[content, "text", ""];
      <|"Bytes" -> StringToByteArray[text, "UTF-8"], "Text" -> text, "Binary" -> False|>]];

(* deposit の request-gate (§11.5 / §15.3): commit に DepositArtifact 権限があるか判定する。
   (1) spec["Grant"] が HMAC 有効かつ AllowedActions に DepositArtifact を含む、または
   (2) endpoint AccessProfile の AllowedOperations に DepositArtifact を含む。
   既定 profile の AllowedOperations は {Search, ReadSummary, ReadContext} で DepositArtifact を
   含まない → 既定 fail-closed (RequireGrant)。
   MaxAccessLevel は privacy approval gate の ceiling 判定に流用する。 *)
iSVDepositAuthorized[spec_Association] := Module[
  {grant, gv, prov, ab, modelId, provider, prof, ops, profMax},
  grant = Lookup[spec, "Grant", None];
  If[AssociationQ[grant],
    gv = SourceVaultMCPVerifyAccessGrant[grant];
    If[TrueQ[Lookup[gv, "Valid", False]] &&
       MemberQ[Lookup[gv, "AllowedActions", {}], "DepositArtifact"],
      Return[<|"Authorized" -> True, "Via" -> "Grant",
        "GrantId" -> Lookup[gv, "GrantId", Missing[]],
        "MaxAccessLevel" -> With[{m = Lookup[gv, "MaxAccessLevel", 0.0]}, If[NumericQ[m], N[m], 0.0]]|>,
      Module]]];
  prov = With[{p = Lookup[spec, "provenance", <||>]}, If[AssociationQ[p], p, <||>]];
  ab = With[{a = Lookup[prov, "authoredBy", <||>]}, If[AssociationQ[a], a, <||>]];
  modelId = ToString @ Lookup[ab, "modelId", Lookup[spec, "ModelId", "unknown"]];
  provider = ToString @ Lookup[ab, "provider",
    Lookup[With[{pr = Lookup[spec, "Principal", <||>]}, If[AssociationQ[pr], pr, <||>]],
      "Provider", "unknown"]];
  prof = Quiet @ SourceVaultResolveAccessProfile[
    <|"Provider" -> provider, "ModelId" -> modelId, "ModelIntent" -> "deposit"|>];
  ops = If[AssociationQ[prof],
    With[{o = Lookup[Lookup[prof, "Profile", <||>], "AllowedOperations", {}]},
      If[ListQ[o], o, {}]], {}];
  If[MemberQ[ops, "DepositArtifact"],
    profMax = With[{m = Lookup[Lookup[prof, "Profile", <||>], "MaxAccessLevel", 0.0]},
      If[NumericQ[m], N[m], 0.0]];
    Return[<|"Authorized" -> True, "Via" -> "Profile",
      "ProfileRef" -> Lookup[prof, "AccessProfileRef", Missing[]],
      "MaxAccessLevel" -> profMax|>, Module]];
  <|"Authorized" -> False, "Via" -> None, "MaxAccessLevel" -> 0.0|>];

SourceVaultMCPDeposit[spec_Association] := Module[
  {mode, prov, policyIn, inputRefs, citationRefs, promptRefs, sourceRefs, roles,
   sid, bid, sessMax, batchMax, observedMax, reqPL, base, unevaluated, effPL,
   tags, denyTags, cloudOK, requiresApproval, warnings},
  mode = ToLowerCase[ToString[Lookup[spec, "mode", "plan"]]];
  prov = With[{p = Lookup[spec, "provenance", <||>]}, If[AssociationQ[p], p, <||>]];
  policyIn = With[{p = Lookup[spec, "policy", <||>]}, If[AssociationQ[p], p, <||>]];

  (* MCP 入力 refs を canonical SourceRefs + SourceRefRoles に正規化 (§10.7.2)。 *)
  inputRefs = iSVDepositCanonRefs[Lookup[prov, "inputRefs", {}]];
  citationRefs = iSVDepositCanonRefs[Lookup[prov, "citationRefs", {}]];
  promptRefs = iSVDepositCanonRefs[Lookup[prov, "promptRefs", {}]];
  sourceRefs = DeleteDuplicates[Join[inputRefs, citationRefs, promptRefs]];
  roles = <|"Input" -> inputRefs, "Citation" -> citationRefs, "Prompt" -> promptRefs|>;

  (* 同一 Session / Batch の observed-read max (Inc6 hotlog) *)
  sid = ToString @ Lookup[spec, "SessionId", Lookup[spec, "sessionId", "Unknown"]];
  bid = Lookup[spec, "BatchId", Lookup[spec, "batchId", Missing[]]];
  sessMax = Quiet @ SourceVaultObservedReadMax[
    SourceVaultMCPCallsRecent["SessionId" -> sid], "Default" -> 0.0];
  batchMax = If[StringQ[bid],
    Quiet @ SourceVaultObservedReadMax[
      SourceVaultMCPCallsRecent["BatchId" -> bid], "Default" -> 0.0], 0.0];
  If[! NumericQ[sessMax], sessMax = 0.0]; If[! NumericQ[batchMax], batchMax = 0.0];
  observedMax = Max[sessMax, batchMax];

  (* §10.7.2: 要求 privacy は下限。observed-read max を継承して Max 合成。 *)
  reqPL = With[{p = Lookup[policyIn, "privacyLevel", Lookup[spec, "PrivacyLevel", Missing[]]]},
    If[NumericQ[p], N[p], Missing[]]];
  base = Max[Join[Cases[{reqPL, sessMax, batchMax}, _?NumericQ], {0.0}]];
  (* 自己申告 SourceRefs があるが observed read で裏付けが無い = service で評価不能 → fail-closed 0.75。 *)
  unevaluated = sourceRefs =!= {} && observedMax == 0.0;
  effPL = If[unevaluated, Max[base, 0.75], base];

  tags = With[{t = Lookup[policyIn, "accessTags", {}]}, If[ListQ[t], Cases[t, _String], {}]];
  denyTags = With[{t = Lookup[policyIn, "denyTags", {}]}, If[ListQ[t], Cases[t, _String], {}]];
  cloudOK = effPL < 0.5;
  requiresApproval = unevaluated || effPL >= 0.5;
  warnings = {};
  If[unevaluated, AppendTo[warnings,
    "Declared SourceRefs are not corroborated by observed MCP reads in this session/batch; " <>
    "privacy floored to 0.75 (fail-closed, §10.7.2)."]];

  Which[
    mode === "plan",
      <|"Status" -> "Planned", "WouldWrite" -> False,
        "EffectivePolicy" -> <|"PrivacyLevel" -> effPL, "AccessTags" -> tags,
          "DenyTags" -> denyTags, "CloudSendAllowed" -> cloudOK,
          "ReleaseContext" -> Lookup[policyIn, "releaseContext", None]|>,
        "NormalizedSourceRefs" -> sourceRefs,
        "SourceRefRoles" -> roles,
        "PrivacyBasis" -> <|"Requested" -> reqPL,
          "SessionObservedReadMax" -> sessMax, "BatchObservedReadMax" -> batchMax,
          "FailClosedFloorApplied" -> unevaluated, "Policy" -> "MaxObservedInput"|>,
        "RequiresApproval" -> requiresApproval,
        "ArtifactURIForm" -> "sv://artifact/<artifactId>",
        "Warnings" -> warnings|>,
    mode === "commit",
      Module[{auth, grantCeil, approvedQ, title, content, cb, bytes, artText, binaryQ, usage,
              contentSHA, idempKey, idxFile, idx, cached, blobRes, blobRef, contentUri,
              saveRes, artUri, depRec},
        (* request-gate (§11.5 / §15.3): commit は DepositArtifact 権限を要求 (grant か endpoint profile)。
           既定 profile は権限を持たない → fail-closed RequireGrant。 *)
        auth = iSVDepositAuthorized[spec];
        If[! TrueQ[Lookup[auth, "Authorized", False]],
          Return[<|"Status" -> "RequireGrant",
            "Reason" -> "commit requires DepositArtifact authorization: a grant from sourcevault_request_access " <>
              "(action=DepositArtifact) or an endpoint profile capability.",
            "RequiredAction" -> "DepositArtifact", "AuthDetail" -> auth,
            "HowToProceed" -> "sourcevault_request_access action=DepositArtifact -> poll sourcevault_access_status " <>
              "-> pass the granted grant in the deposit 'grant' field."|>]];
        (* privacy approval gate (§10.7.2): high-privacy / 未裏付け SourceRefs は明示 approval 無しに commit しない。
           ただし明示 Approved、または grant/profile の MaxAccessLevel が effPL 以上なら承認済み扱い。 *)
        grantCeil = With[{m = Lookup[auth, "MaxAccessLevel", 0.0]}, If[NumericQ[m], m, 0.0]];
        approvedQ = TrueQ[Lookup[spec, "Approved", False]] || grantCeil >= effPL;
        If[requiresApproval && ! approvedQ,
          Return[<|"Status" -> "RequireApproval",
            "Reason" -> "High-privacy or uncorroborated-source deposit requires approval (§10.7.2 / §11.5).",
            "EffectivePolicy" -> <|"PrivacyLevel" -> effPL, "CloudSendAllowed" -> cloudOK|>,
            "RequiresApproval" -> True, "AuthVia" -> Lookup[auth, "Via", None], "Warnings" -> warnings|>]];
        title = ToString @ Lookup[spec, "title", Lookup[spec, "filename", ""]];
        content = With[{c = Lookup[spec, "content", <||>]}, If[AssociationQ[c], c, <||>]];
        cb = iSVDepositContentBytes[content, title];
        If[cb === $Failed, Return[<|"Status" -> "InvalidContent", "Reason" -> "base64 decode failed"|>]];
        bytes = cb["Bytes"]; artText = cb["Text"]; binaryQ = cb["Binary"];
        If[Length[bytes] > $svDepositMaxBytes,
          Return[<|"Status" -> "PayloadTooLarge", "Bytes" -> Length[bytes],
            "MaxBytes" -> $svDepositMaxBytes|>]];
        If[! binaryQ && (! StringQ[artText] || StringTrim[artText] === ""),
          Return[<|"Status" -> "EmptyText", "Reason" -> "text deposit requires non-empty content.text"|>]];
        (* quota (§11.5): per-session/batch 件数・バイト超過は fail-closed *)
        usage = iSVDepositUsage[sid, bid];
        If[usage["Items"] >= $svDepositMaxItemsPerSession ||
           usage["Bytes"] + Length[bytes] > $svDepositMaxBytesPerSession,
          Return[<|"Status" -> "QuotaExceeded", "Usage" -> usage,
            "MaxItems" -> $svDepositMaxItemsPerSession, "MaxBytes" -> $svDepositMaxBytesPerSession|>]];
        (* idempotency: contentSHA256 + idempotencyKey。同一 key+同一 content は既存を返す。 *)
        contentSHA = "sha256:" <> ToLowerCase @ IntegerString[Hash[bytes, "SHA256"], 16, 64];
        idempKey = With[{k = Lookup[spec, "idempotencyKey", Missing[]]}, If[StringQ[k], k, contentSHA]];
        idxFile = iSVDepositIdempotencyFile[];
        idx = With[{a = If[StringQ[idxFile], iSVReadJSONFile[idxFile], $Failed]},
          If[AssociationQ[a], a, <||>]];
        cached = Lookup[idx, idempKey, Missing[]];
        If[AssociationQ[cached],
          If[Lookup[cached, "ContentSHA256", ""] === contentSHA,
            Return[Join[cached, <|"Status" -> "OK", "Existed" -> True|>]],
            Return[<|"Status" -> "IdempotencyCollision",
              "Reason" -> "different content for same idempotencyKey"|>]]];
        (* binary は content-addressed blob、text は DerivedArtifact 本文 *)
        blobRef = Missing[]; contentUri = Null;
        If[binaryQ,
          blobRes = SourceVault`SourceVaultCommitBlob[bytes,
            "Meta" -> <|"MediaType" -> Lookup[spec, "mediaType", Missing[]],
              "Filename" -> Lookup[spec, "filename", Missing[]], "Channel" -> "MCPDeposit"|>];
          If[AssociationQ[blobRes] && StringQ[Lookup[blobRes, "BlobRef", Null]],
            blobRef = blobRes["BlobRef"];
            (* hash 露出は cloud-safe な場合のみ (高 privacy は opaque artifactUri が正準, §3.1/§17.10) *)
            If[cloudOK, contentUri = "sv://hash/sha256/" <> ToString @ Lookup[blobRes, "Hash", ""]],
            Return[<|"Status" -> "BlobCommitFailed", "Detail" -> blobRes|>]]];
        (* DerivedArtifact として append-only 保存。ArtifactType "MCPDeposit" で低 weight "Deposited"
           参照イベント (weight 0.1, channel MCPDeposit) を SourceRefs ごと自動発行 + 逆引き用に保存。 *)
        saveRes = SourceVault`SourceVaultSaveDerivedArtifact[<|
          "Text" -> artText, "ArtifactType" -> "MCPDeposit", "SourceRefs" -> sourceRefs,
          "Model" -> ToString @ Lookup[Lookup[prov, "authoredBy", <||>], "modelId",
            Lookup[spec, "ModelId", ""]],
          "Provenance" -> <|"RequestChannel" -> "MCPDeposit",
            "AuthoredBy" -> Lookup[prov, "authoredBy", <||>],
            "DepositedBy" -> Lookup[spec, "Principal", <||>],
            "SessionId" -> sid, "BatchId" -> bid, "SourceRefRoles" -> roles,
            "ContentSHA256" -> contentSHA, "BlobRef" -> blobRef,
            "MediaType" -> Lookup[spec, "mediaType", Missing[]],
            "EffectivePolicy" -> <|"PrivacyLevel" -> effPL, "AccessTags" -> tags,
              "DenyTags" -> denyTags, "CloudSendAllowed" -> cloudOK|>|>|>];
        If[! AssociationQ[saveRes] || Lookup[saveRes, "Status", ""] =!= "OK",
          Return[<|"Status" -> "DepositWriteFailed", "Detail" -> saveRes|>]];
        artUri = "sv://artifact/" <> ToString @ Lookup[saveRes, "ArtifactId", ""];
        depRec = <|"ArtifactUri" -> artUri, "DerivedArtifactRef" -> Lookup[saveRes, "Ref"],
          "ContentSHA256" -> contentSHA, "ContentUri" -> contentUri,
          "SessionId" -> sid, "BatchId" -> bid, "Bytes" -> Length[bytes],
          "PrivacyLevel" -> effPL, "CreatedAtUTC" -> iSVUTCNowString[]|>;
        (* idempotency index 更新 + 監査ログ (quota 集計) append *)
        If[StringQ[idxFile], Quiet @ iSVWriteJSONFile[idxFile, Append[idx, idempKey -> depRec]]];
        With[{dp = iSVDepositsMonthFile[]}, If[StringQ[dp], Quiet @ iSVAppendJSONL[dp, depRec]]];
        <|"Status" -> "OK", "ArtifactUri" -> artUri,
          "DerivedArtifactRef" -> Lookup[saveRes, "Ref"], "ContentUri" -> contentUri,
          "Existed" -> Lookup[saveRes, "Existed", False],
          "EffectivePolicy" -> <|"PrivacyLevel" -> effPL, "AccessTags" -> tags,
            "DenyTags" -> denyTags, "CloudSendAllowed" -> cloudOK|>,
          "ReleasedProjection" -> "metadata", "RequiresApproval" -> requiresApproval|>],
    True,
      Failure["InvalidDepositMode", <|"Mode" -> mode|>]]];

(* ============================================================
   Universal MCP Access -- WorkSession layer (universal spec §13.5)
   c。Inc6/feedback/deposit の hotlog を SessionId/BatchId 単位に集約する view。
   新しい source of truth は作らず、既存 trace を束ねて notebook で俯瞰する (§17.22)。
   MaxObservedPrivacy は観測下限 (監視外含まず) で release 判断には使わない。
   ============================================================ *)

iSVBatchesFiles[] := With[{dir = iSVBatchesDir[]},
  If[! StringQ[dir] || ! DirectoryQ[dir], {}, FileNames["*.jsonl", dir, 1]]];

iSVWorkId[key_] := "svwork-" <> StringTake[IntegerString[Hash[key, "SHA256"], 16, 64], -12];

iSVWSGroupKey[ev_] := With[{sid = Lookup[ev, "SessionId", Missing[]], bid = Lookup[ev, "BatchId", Missing[]]},
  Which[
    StringQ[sid] && sid =!= "" && sid =!= "Unknown", sid,
    StringQ[bid] && bid =!= "", bid,
    True, "unlinked-heuristic"]];

(* mcp_calls + mcp_deposits を共通 event 形に正規化 (各 SessionId/BatchId/At/URIs/Privacy/LinkConfidence)。 *)
iSVCollectWorkEvents[] := Join[
  Map[Function[c, <|
    "Kind" -> "MCPCall", "Id" -> Lookup[c, "CallId", Missing[]],
    "SessionId" -> Lookup[c, "SessionId", Missing[]], "BatchId" -> Lookup[c, "BatchId", Missing[]],
    "At" -> Lookup[c, "StartedAtUTC", Lookup[c, "FinishedAtUTC", ""]],
    "URIs" -> Lookup[c, "ReleasedURIs", {}], "OutputURIs" -> {},
    "Privacy" -> Lookup[c, "MaxReleasedPrivacy", 0.0], "Tool" -> Lookup[c, "Tool", Missing[]],
    "LinkConfidence" -> Lookup[c, "LinkConfidence", "Explicit"]|>],
    Select[Join @@ (iSVReadJSONLFile /@ iSVMCPCallsFiles[]), AssociationQ]],
  Map[Function[d, <|
    "Kind" -> "Deposit", "Id" -> Lookup[d, "ArtifactUri", Missing[]],
    "SessionId" -> Lookup[d, "SessionId", Missing[]], "BatchId" -> Lookup[d, "BatchId", Missing[]],
    "At" -> Lookup[d, "CreatedAtUTC", ""], "URIs" -> {},
    "OutputURIs" -> {Lookup[d, "ArtifactUri", Missing[]]},
    "Privacy" -> Lookup[d, "PrivacyLevel", 0.0], "Tool" -> "sourcevault_deposit",
    "LinkConfidence" -> "Explicit"|>],
    Select[Join @@ (iSVReadJSONLFile /@ iSVDepositsFiles[]), AssociationQ]]];

iSVBatchTitleMap[] := Association @@ Cases[
  Join @@ (iSVReadJSONLFile /@ iSVBatchesFiles[]),
  b_?AssociationQ :> (ToString @ Lookup[b, "BatchId", ""] -> ToString @ Lookup[b, "Title", ""])];

iSVBuildWorkSession[key_, evs_, batchTitles_] := Module[
  {sids, bids, ats, callEvs, depEvs, uris, outUris, maxP, unlinked, heuristic, title},
  sids = DeleteDuplicates @ Cases[Lookup[#, "SessionId", Missing[]] & /@ evs, _String];
  bids = DeleteDuplicates @ Cases[Lookup[#, "BatchId", Missing[]] & /@ evs, _String];
  ats = Sort @ Cases[Lookup[#, "At", ""] & /@ evs, _String?(# =!= "" &)];
  callEvs = Select[evs, Lookup[#, "Kind"] === "MCPCall" &];
  depEvs = Select[evs, Lookup[#, "Kind"] === "Deposit" &];
  uris = DeleteDuplicates @ Cases[Flatten[Lookup[#, "URIs", {}] & /@ evs], _String];
  outUris = DeleteDuplicates @ Cases[Flatten[Lookup[#, "OutputURIs", {}] & /@ evs], _String];
  maxP = Max[Join[Cases[Lookup[#, "Privacy", 0.0] & /@ evs, _?NumericQ], {0.0}]];
  unlinked = Count[evs,
    _?(MemberQ[{"Heuristic", "Unlinked", "Metadata"}, Lookup[#, "LinkConfidence", "Explicit"]] &)];
  heuristic = (key === "unlinked-heuristic") || unlinked > 0;
  title = With[{bt = Lookup[batchTitles, First[bids, ""], ""]},
    Which[StringQ[bt] && bt =!= "", bt, sids =!= {}, First[sids], True, key]];
  <|"WorkId" -> iSVWorkId[key], "GroupKey" -> key,
    "SessionId" -> If[sids === {}, Missing[], First[sids]], "SessionIds" -> sids, "BatchIds" -> bids,
    "Title" -> title,
    "StartedAtUTC" -> If[ats === {}, Missing[], First[ats]],
    "EndedAtUTC" -> If[ats === {}, Missing[], Last[ats]],
    "MCPCallCount" -> Length[callEvs], "DepositCount" -> Length[depEvs],
    "MCPCallIds" -> Cases[Lookup[#, "Id", Missing[]] & /@ callEvs, _String],
    "RelatedURIs" -> uris, "OutputURIs" -> outUris, "RelatedURICount" -> Length[uris],
    "MaxObservedPrivacy" -> maxP,
    "MaxObservedPrivacyNote" -> "観測ベースの下限推定。監視外読み取りは含まない (§13.4)。",
    "UnlinkedCallCount" -> unlinked, "LinkConfidence" -> If[heuristic, "Heuristic", "Explicit"]|>];

iSVWSDateOK[at_, from_, to_] := Module[
  {day = If[StringQ[at] && StringLength[at] >= 10, StringTake[at, 10], ""]},
  And[! StringQ[from] || day === "" || day >= from,
    ! StringQ[to] || day === "" || day <= to]];

Options[SourceVaultListWorkSessions] = {
  "SessionId" -> All, "DateFrom" -> Automatic, "DateTo" -> Automatic, "MaxRows" -> Automatic};
SourceVaultListWorkSessions[OptionsPattern[]] := Module[{evs, titles, ws, sidF, fromF, toF, maxRows},
  evs = iSVCollectWorkEvents[];
  titles = iSVBatchTitleMap[];
  ws = KeyValueMap[iSVBuildWorkSession[#1, #2, titles] &, GroupBy[evs, iSVWSGroupKey]];
  sidF = OptionValue["SessionId"];
  If[StringQ[sidF], ws = Select[ws, MemberQ[Lookup[#, "SessionIds", {}], sidF] &]];
  fromF = With[{f = OptionValue["DateFrom"]}, If[StringQ[f], f, Null]];
  toF = With[{t = OptionValue["DateTo"]}, If[StringQ[t], t, Null]];
  If[StringQ[fromF] || StringQ[toF],
    ws = Select[ws, iSVWSDateOK[Lookup[#, "StartedAtUTC", ""], fromF, toF] &]];
  ws = Reverse @ SortBy[ws, Lookup[#, "StartedAtUTC", ""] &];
  maxRows = OptionValue["MaxRows"];
  If[IntegerQ[maxRows] && maxRows >= 0, ws = Take[ws, UpTo[maxRows]]];
  ws];

SourceVaultWorkSessionRecord[workId_String] :=
  SelectFirst[SourceVaultListWorkSessions[], Lookup[#, "WorkId", ""] === workId &,
    Missing["WorkSessionNotFound"]];

SourceVaultWorkSessionDataset[opts:OptionsPattern[SourceVaultListWorkSessions]] := Dataset @ Map[
  KeyTake[#, {"StartedAtUTC", "Title", "SessionId", "MCPCallCount", "DepositCount",
    "RelatedURICount", "MaxObservedPrivacy", "UnlinkedCallCount", "LinkConfidence", "WorkId"}] &,
  SourceVaultListWorkSessions[opts]];

SourceVaultWorkSessionGraph[workId_String] := Module[{ws = SourceVaultWorkSessionRecord[workId]},
  If[! AssociationQ[ws], Return[ws]];
  <|"WorkId" -> workId,
    "Nodes" -> Join[
      {<|"Id" -> workId, "Type" -> "WorkSession", "Label" -> Lookup[ws, "Title", workId]|>},
      Map[<|"Id" -> #, "Type" -> "MCPCall"|> &, Lookup[ws, "MCPCallIds", {}]],
      Map[<|"Id" -> #, "Type" -> "URI"|> &, Lookup[ws, "RelatedURIs", {}]],
      Map[<|"Id" -> #, "Type" -> "Artifact"|> &, Lookup[ws, "OutputURIs", {}]]],
    "Edges" -> Join[
      Map[<|"From" -> workId, "To" -> #, "Rel" -> "contains"|> &, Lookup[ws, "MCPCallIds", {}]],
      Map[<|"From" -> workId, "To" -> #, "Rel" -> "related"|> &, Lookup[ws, "RelatedURIs", {}]],
      Map[<|"From" -> workId, "To" -> #, "Rel" -> "output"|> &, Lookup[ws, "OutputURIs", {}]]]|>];

(* ============================================================
   Filesystem read access (read-only, allow-listed, cloud privacy)
   $packageDirectory / $ClaudeWorkingDirectory / $ClaudeAccessibleDirs are
   readable at PrivacyLevel 0.0 (cloud-ok). Everything else is denied.
   Secret-looking files are denied even inside allowed roots. Never writes.
   Service-loadable: no FrontEnd / NBAccess dependency.
   ============================================================ *)

$svFSMaxBytes = 524288;        (* per-file read cap (512 KiB) *)
$svFSMaxListEntries = 2000;    (* directory listing cap *)
$svFSMaxWriteBytes = 1048576;  (* per-file write cap (1 MiB) *)

iSVFSCanon[p_String] := With[{e = Quiet @ Check[ExpandFileName[p], p]},
  StringReplace[If[StringQ[e], e, p], "\\" -> "/"]];
iSVFSCanon[_] := "";

(* secret-looking files: denied to any sink even inside allowed roots.
   "token" matches credential-ish names only, not the bare substring
   (so e.g. tokenizer.wl stays readable). Adjustable list. *)
iSVFSSecretQ[canonPath_String] := Module[{low = ToLowerCase[canonPath], base},
  base = ToLowerCase[FileNameTake[canonPath]];
  Or[
    base === ".env", StringEndsQ[base, ".env"], StringStartsQ[base, ".env."],
    StringContainsQ[base, "secret"], StringContainsQ[base, "credential"],
    StringContainsQ[base, "password"], StringContainsQ[base, "apikey"],
    StringContainsQ[base, "api_key"], StringContainsQ[base, "privatekey"],
    StringContainsQ[base, "private_key"], StringContainsQ[base, "access_token"],
    StringContainsQ[base, "auth_token"], StringContainsQ[base, "refresh_token"],
    StringEndsQ[base, ".token"],
    StringEndsQ[base, ".pem"], StringEndsQ[base, ".key"], StringEndsQ[base, ".p12"],
    StringEndsQ[base, ".pfx"], StringEndsQ[base, ".crt"], StringEndsQ[base, ".cer"],
    StringEndsQ[base, ".der"],
    StringMatchQ[base, "id_rsa" ~~ ___], StringMatchQ[base, "id_dsa" ~~ ___],
    StringMatchQ[base, "id_ecdsa" ~~ ___], StringMatchQ[base, "id_ed25519" ~~ ___],
    StringContainsQ[low, "/.ssh/"], StringContainsQ[low, "/.aws/"],
    StringContainsQ[low, "/.gnupg/"], StringContainsQ[low, "/secrets/"],
    StringContainsQ[low, "/.git/"]]];
iSVFSSecretQ[_] := True;

iSVFSAllowedRoots[] := Module[{roots = {}},
  If[ValueQ[Global`$packageDirectory] && StringQ[Global`$packageDirectory],
    AppendTo[roots, Global`$packageDirectory]];
  If[ValueQ[ClaudeCode`$ClaudeWorkingDirectory] && StringQ[ClaudeCode`$ClaudeWorkingDirectory],
    AppendTo[roots, ClaudeCode`$ClaudeWorkingDirectory]];
  If[ValueQ[ClaudeCode`$ClaudeAccessibleDirs] && ListQ[ClaudeCode`$ClaudeAccessibleDirs],
    roots = Join[roots, Select[ClaudeCode`$ClaudeAccessibleDirs, StringQ]]];
  DeleteDuplicates[iSVFSCanon /@ Select[roots, StringQ[#] && # =!= "" &]]];

iSVFSUnderRootQ[canon_String] := AnyTrue[iSVFSAllowedRoots[],
  (canon === # || StringStartsQ[canon <> "/", # <> "/"]) &];

iSVFSAccessQ[pathIn_String] := Module[{canon = iSVFSCanon[pathIn]},
  Which[
    canon === "", <|"Allowed" -> False, "Reason" -> "BadPath"|>,
    ! iSVFSUnderRootQ[canon],
      <|"Allowed" -> False, "Reason" -> "OutsideAllowedRoots", "Path" -> canon|>,
    iSVFSSecretQ[canon],
      <|"Allowed" -> False, "Reason" -> "SecretFileDenied", "Path" -> canon|>,
    True, <|"Allowed" -> True, "Path" -> canon|>]];
iSVFSAccessQ[_] := <|"Allowed" -> False, "Reason" -> "BadPath"|>;

(* ---- declared PrivacyLevel of a file (2026-11-07) ----
   The fs tools are documented as cloud-accessible, so they must not label
   everything PL 0.0. Rules (shared with ClaudeDirectives`ClaudeDirectivePrivacyLevel,
   spec claude_directives_privacy_spec_v1_0.md section 4.2):
     - a path inside a directory named *_private is 1.0 unless it declares a level
       (pdfindex_private, "Claude Directives_private", ...)
     - line-start stamp (* :CodePrivacyLevel: x *) / <!-- ... --> in the first 4 KB
     - .md frontmatter privacyLevel (a malformed value counts as 1.0)
     - otherwise 0.0
   The weakly coupled ClaudeDirectives function is preferred when loaded; the
   local fallback implements the same rules for the service kernel. *)
iSVFSPrivateSegmentQ[canon_String, includeLast_:False] := Module[{segs},
  segs = Select[StringSplit[canon, "/"], # =!= "" &];
  If[! TrueQ[includeLast], segs = Most[segs /. {} -> {""}]];
  AnyTrue[segs, StringEndsQ[ToLowerCase[#], "_private"] &]];

iSVFSParsePL[v_] := Module[{x = v},
  If[StringQ[x], x = StringTrim[StringReplace[x, "\r" -> ""]];
    x = If[StringMatchQ[x, NumberString], ToExpression[x], Missing["BadValue"]]];
  If[NumericQ[x], N @ Clip[x, {0, 1}], Missing["BadValue"]]];

iSVFSStampPL[head_String] := Replace[StringCases[head,
    StartOfLine ~~ (" " | "\t") ... ~~ ("(*" | "<!--") ~~ WhitespaceCharacter ... ~~
      ":CodePrivacyLevel:" ~~ WhitespaceCharacter ... ~~ lvl : NumberString ~~
      WhitespaceCharacter ... ~~ ("*)" | "-->") :> lvl, 1],
  {{l_String, ___} :> iSVFSParsePL[l], _ -> Missing["NoStamp"]}];

iSVFSDeclaredPLLocal[canon_String] := Module[
  {priv, ext, bytes, head, text, st, fmv = Missing["NotDeclared"], nums},
  priv = iSVFSPrivateSegmentQ[canon];
  ext = ToLowerCase[FileExtension[canon]];
  If[! MemberQ[{"md", "txt", "wl", "m", "wls"}, ext], Return[If[priv, 1., 0.]]];
  bytes = Quiet @ Check[ReadByteArray[canon], $Failed];
  If[bytes === EndOfFile, Return[If[priv, 1., 0.]]];
  If[! ByteArrayQ[bytes], Return[If[priv, 1., 0.]]];
  (* the stamp is ASCII: Latin-1 fallback keeps a cut multibyte char from hiding it *)
  head = Quiet @ Check[ByteArrayToString[ByteArray[Take[Normal[bytes], UpTo[4096]]], "UTF-8"], $Failed];
  If[! StringQ[head], head = Quiet @ Check[
    ByteArrayToString[ByteArray[Take[Normal[bytes], UpTo[4096]]], "ISO8859-1"], ""]];
  st = iSVFSStampPL[head];
  If[ext === "md",
    text = Quiet @ Check[ByteArrayToString[bytes, "UTF-8"], $Failed];
    If[StringQ[text],
      fmv = Lookup[iSVFSFrontmatter[text], "privacyLevel",
        Lookup[iSVFSFrontmatter[text], "privacy_level", Missing["NotDeclared"]]];
      If[! MissingQ[fmv], fmv = iSVFSParsePL[fmv]]]];
  nums = Select[{st, fmv}, NumericQ];
  Which[
    nums =!= {}, Max[nums],
    priv, 1.,
    MatchQ[fmv, Missing["BadValue"]], 1.,
    True, 0.]];

iSVFSDeclaredPL[canon_String] := Module[{r},
  If[Length[Names["ClaudeDirectives`ClaudeDirectivePrivacyLevel"]] > 0,
    r = Quiet @ Check[ToExpression["ClaudeDirectives`ClaudeDirectivePrivacyLevel"][canon], $Failed];
    If[NumericQ[r], Return[N[r]]]];
  iSVFSDeclaredPLLocal[canon]];
iSVFSDeclaredPL[_] := 1.;

iSVFSListDir[pathIn_String] := Module[{acc, canon, entries},
  acc = iSVFSAccessQ[pathIn];
  If[! TrueQ[Lookup[acc, "Allowed", False]],
    Return[<|"Status" -> "Denied", "Reason" -> Lookup[acc, "Reason", "Denied"], "Path" -> pathIn|>]];
  canon = acc["Path"];
  If[! DirectoryQ[canon], Return[<|"Status" -> "NotADirectory", "Path" -> canon|>]];
  (* *_private directories hold content that is not cloud-safe: even the
     file names stay local *)
  If[iSVFSPrivateSegmentQ[canon, True],
    Return[<|"Status" -> "Denied", "Reason" -> "PrivateDirDenied", "Path" -> canon|>]];
  entries = Take[Quiet @ Check[FileNames["*", canon], {}], UpTo[$svFSMaxListEntries]];
  <|"Status" -> "OK", "Path" -> canon, "PrivacyLevel" -> 0.0, "Count" -> Length[entries],
    "Entries" -> Map[Function[f, <|
      "name" -> FileNameTake[f],
      "type" -> If[DirectoryQ[f], "directory", "file"],
      "bytes" -> If[DirectoryQ[f], Missing["Directory"], Quiet @ Check[FileByteCount[f], Missing[]]],
      "secret" -> iSVFSSecretQ[iSVFSCanon[f]],
      "private" -> iSVFSPrivateSegmentQ[iSVFSCanon[f], True]|>], entries]|>];
iSVFSListDir[_] := <|"Status" -> "Denied", "Reason" -> "BadPath"|>;

iSVFSReadFile[pathIn_String, maxBytesIn_:Automatic] := Module[
  {acc, canon, maxB, bytes, trunc, text, pl},
  acc = iSVFSAccessQ[pathIn];
  If[! TrueQ[Lookup[acc, "Allowed", False]],
    Return[<|"Status" -> "Denied", "Reason" -> Lookup[acc, "Reason", "Denied"], "Path" -> pathIn|>]];
  canon = acc["Path"];
  If[DirectoryQ[canon], Return[<|"Status" -> "IsDirectory", "Path" -> canon|>]];
  If[! FileExistsQ[canon], Return[<|"Status" -> "NotFound", "Path" -> canon|>]];
  (* 2026-11-07: report the declared PL instead of a fixed 0.0; PL >= 0.5 is
     never released through this cloud-accessible tool (use sourcevault_get
     with a grant from a local principal) *)
  pl = iSVFSDeclaredPL[canon];
  (* this tool has no principal / access level: anything inside a *_private
     directory stays local whatever it declares (sourcevault_get applies the
     per-principal gate instead) *)
  If[iSVFSPrivateSegmentQ[canon] || ! NumericQ[pl] || pl >= 0.5,
    Return[<|"Status" -> "Denied", "Reason" -> "PrivateFileDenied", "Path" -> canon,
      "PrivacyLevel" -> If[NumericQ[pl], pl, 1.]|>]];
  maxB = If[IntegerQ[maxBytesIn] && maxBytesIn > 0, Min[maxBytesIn, $svFSMaxBytes], $svFSMaxBytes];
  bytes = Quiet @ Check[ReadByteArray[canon], $Failed];
  If[bytes === EndOfFile,
    Return[<|"Status" -> "OK", "Path" -> canon, "Bytes" -> 0, "Truncated" -> False,
      "Text" -> "", "PrivacyLevel" -> pl|>]];
  If[Head[bytes] =!= ByteArray, Return[<|"Status" -> "ReadFailed", "Path" -> canon|>]];
  trunc = Length[bytes] > maxB;
  text = Quiet @ Check[ByteArrayToString[If[trunc, Take[bytes, maxB], bytes], "UTF-8"], $Failed];
  If[! StringQ[text],
    Return[<|"Status" -> "NotUTF8Text", "Path" -> canon, "Bytes" -> Length[bytes]|>]];
  <|"Status" -> "OK", "Path" -> canon, "Bytes" -> Length[bytes],
    "Truncated" -> trunc, "Text" -> text, "PrivacyLevel" -> pl|>];
iSVFSReadFile[_, ___] := <|"Status" -> "Denied", "Reason" -> "BadPath"|>;

(* ============================================================
   パッケージコミット履歴 (GitHubREST`GitHubCommitLog の SourceVault ラッパー)
   目的: (1) プライバシー統制の側で履歴を提供する (コミットメッセージ/日付/
   作者のみでコード本文を含まない cloud-safe メタデータ、PrivacyLevel 0.0)。
   (2) $packageDirectory へ直接アクセスできない LLM (LM Studio 等) にも
   MCP 経由で同じ情報を提供する。
   GithubRepositories/ は .git を持たない REST ミラーなので履歴の正本は
   GitHub API。github.wl (と依存 NBAccess) は service カーネルへ常駐させず、
   初回呼び出し時に遅延ロードする (SourceVault_mcp 自体の service-loadable
   制約を load 時には保つ)。
   ============================================================ *)

iSVEnsureGitHubREST[] := Module[{pkgDir},
  If[Length[Names["GitHubREST`GitHubCommitLog"]] > 0 &&
     Length[DownValues[GitHubREST`GitHubCommitLog]] > 0, Return[True]];
  pkgDir = If[ValueQ[Global`$packageDirectory] && StringQ[Global`$packageDirectory],
    Global`$packageDirectory, None];
  If[!StringQ[pkgDir] || !FileExistsQ[FileNameJoin[{pkgDir, "github.wl"}]],
    Return[False]];
  Quiet @ Check[
    Block[{$CharacterEncoding = "UTF-8"},
      Needs["NBAccess`", FileNameJoin[{pkgDir, "NBAccess.wl"}]];
      Needs["GitHubREST`", FileNameJoin[{pkgDir, "github.wl"}]]];
    Length[Names["GitHubREST`GitHubCommitLog"]] > 0 &&
      Length[DownValues[GitHubREST`GitHubCommitLog]] > 0,
    False]];

Options[SourceVaultPackageCommitLog] = {
  "Since" -> None, "Until" -> None, "MaxItems" -> 50};

SourceVaultPackageCommitLog[pkg_String, OptionsPattern[]] := Module[
  {maxN, res},
  If[pkg === "" || StringContainsQ[pkg, "/" | "\\" | ".."],
    Return[<|"Status" -> "Denied", "Reason" -> "BadPackageName",
      "Package" -> pkg|>]];
  If[! iSVEnsureGitHubREST[],
    Return[<|"Status" -> "Unavailable", "Reason" -> "GitHubRESTNotLoadable",
      "Package" -> pkg|>]];
  maxN = With[{m = OptionValue["MaxItems"]},
    If[IntegerQ[m] && m > 0, Min[m, 300], 50]];
  (* MaxItems は System`MaxItems (github.wl の Options キーは組み込みシンボル)。
     旧コードの GitHubREST`MaxItems という修飾は存在しない別シンボルを parse 時に
     生成し、GitHubREST` が $ContextPath 上で System` より前に来るため
     System`MaxItems (Dataset 等の表示件数オプション) を shadow していた
     (NB で MaxItems が赤くなり Dataset[ds, MaxItems -> {r, c}] が効かない)。
     他パッケージの option シンボルは絶対にパッケージ名で修飾しないこと。 *)
  res = Quiet @ Check[
    GitHubREST`GitHubCommitLog[pkg,
      "Since" -> OptionValue["Since"],
      "Until" -> OptionValue["Until"],
      MaxItems -> maxN], $Failed];
  Which[
    ListQ[res],
      <|"Status" -> "OK", "Package" -> pkg, "Count" -> Length[res],
        (* Date は DateObject → ISO 文字列 (JSON-safe) *)
        "Commits" -> Map[Function[c, <|
          "sha" -> ToString @ Lookup[c, "SHA", ""],
          "date" -> With[{d = Lookup[c, "Date", ""]},
            If[DateObjectQ[d], DateString[d, "ISODateTime"], ToString[d]]],
          "author" -> ToString @ Lookup[c, "Author", ""],
          "message" -> ToString @ Lookup[c, "Message", ""]|>], res],
        (* コミットメタデータはコード本文を含まない公開可能メタデータとして
           cloud-safe 扱い *)
        "PrivacyLevel" -> 0.0|>,
    MatchQ[res, _Failure],
      <|"Status" -> "Failed", "Package" -> pkg,
        "Reason" -> ToString @ Quiet @ Check[res[[1]], "Failure"],
        "Message" -> StringTake[ToString[res], UpTo[300]]|>,
    True,
      <|"Status" -> "Failed", "Package" -> pkg,
        "Reason" -> "UnexpectedResult",
        "Message" -> StringTake[ToString[Short[res, 3]], UpTo[300]]|>]];
SourceVaultPackageCommitLog[___] :=
  <|"Status" -> "Denied", "Reason" -> "BadArguments"|>;

(* ============================================================
   Filesystem WRITE relay (SourceVault_workflows only)
   For API / LM Studio models that cannot edit files directly (Claude Code and
   Codex edit $packageDirectory files directly and do not need this). Enforces the
   same access principle as reads -- only under an allowed root ($packageDirectory
   / $ClaudeWorkingDirectory / $ClaudeAccessibleDirs) -- AND additionally scopes
   writes to paths inside a "SourceVault_workflows/" subtree, and never to
   secret-looking files. UTF-8 text only, size-capped, creates parent dirs.
   ============================================================ *)

iSVFSWorkflowWriteAccessQ[pathIn_String] := Module[{canon = iSVFSCanon[pathIn]},
  Which[
    canon === "", <|"Allowed" -> False, "Reason" -> "BadPath"|>,
    ! iSVFSUnderRootQ[canon],
      <|"Allowed" -> False, "Reason" -> "OutsideAllowedRoots", "Path" -> canon|>,
    ! StringContainsQ[canon, "/SourceVault_workflows/"],
      <|"Allowed" -> False, "Reason" -> "WriteScopeIsSourceVaultWorkflowsOnly", "Path" -> canon|>,
    iSVFSSecretQ[canon],
      <|"Allowed" -> False, "Reason" -> "SecretFileDenied", "Path" -> canon|>,
    True, <|"Allowed" -> True, "Path" -> canon|>]];
iSVFSWorkflowWriteAccessQ[_] := <|"Allowed" -> False, "Reason" -> "BadPath"|>;

iSVFSWriteFile[pathIn_String, contentIn_] := Module[
  {acc, canon, bytes, dir, strm, existed},
  acc = iSVFSWorkflowWriteAccessQ[pathIn];
  If[! TrueQ[Lookup[acc, "Allowed", False]],
    Return[<|"Status" -> "Denied", "Reason" -> Lookup[acc, "Reason", "Denied"], "Path" -> pathIn|>]];
  canon = acc["Path"];
  If[DirectoryQ[canon], Return[<|"Status" -> "IsDirectory", "Path" -> canon|>]];
  If[! StringQ[contentIn],
    Return[<|"Status" -> "BadContent", "Reason" -> "content must be a UTF-8 string", "Path" -> canon|>]];
  bytes = Quiet @ Check[StringToByteArray[contentIn, "UTF-8"], $Failed];
  If[Head[bytes] =!= ByteArray, Return[<|"Status" -> "EncodeFailed", "Path" -> canon|>]];
  If[Length[bytes] > $svFSMaxWriteBytes,
    Return[<|"Status" -> "TooLarge", "Path" -> canon, "Bytes" -> Length[bytes],
      "MaxBytes" -> $svFSMaxWriteBytes|>]];
  dir = DirectoryName[canon];
  If[StringQ[dir] && dir =!= "" && ! DirectoryQ[dir],
    Quiet @ Check[CreateDirectory[dir, CreateIntermediateDirectories -> True], Null]];
  existed = FileExistsQ[canon];
  strm = Quiet @ Check[OpenWrite[canon, BinaryFormat -> True], $Failed];
  If[Head[strm] =!= OutputStream, Return[<|"Status" -> "OpenFailed", "Path" -> canon|>]];
  If[Quiet @ Check[WithCleanup[BinaryWrite[strm, bytes]; True, Quiet @ Close[strm]], False] =!= True,
    Return[<|"Status" -> "WriteFailed", "Path" -> canon|>]];
  <|"Status" -> "OK", "Path" -> canon, "Bytes" -> Length[bytes],
    "Created" -> ! existed, "Overwritten" -> existed, "PrivacyLevel" -> 0.0|>];
iSVFSWriteFile[_, ___] := <|"Status" -> "Denied", "Reason" -> "BadPath"|>;

(* ---- Claude Directives listing (rules / skills / CLAUDE.md), read live ---- *)
(* 2026-09-08: share the canonical root resolution with ClaudeDirectives when it
   is loaded (weak coupling), so the MCP tool and the prompt builder can never
   disagree about which "Claude Directives" is authoritative. *)
iSVFSDirectivesRoot[] := Module[{base, r},
  If[Length[Names["ClaudeDirectives`ClaudeResolveDirectiveRoot"]] > 0,
    r = Quiet @ Check[ToExpression["ClaudeDirectives`ClaudeResolveDirectiveRoot"][Automatic], $Failed];
    If[StringQ[r] && DirectoryQ[r], Return[r]]];
  base = If[ValueQ[Global`$packageDirectory] && StringQ[Global`$packageDirectory],
    Global`$packageDirectory, Directory[]];
  SelectFirst[{FileNameJoin[{base, "Claude Directives"}], FileNameJoin[{base, ".claude"}]},
    DirectoryQ, Missing["NoDirectivesRoot"]]];

(* Frontmatter: delegate to the canonical parser when ClaudeDirectives is
   loaded; otherwise a local YAML subset that understands CRLF, block scalars
   (`description: |` / `>`), and `- item` lists. The old one-line splitter
   returned the literal "|" as the description for 11 skills. *)
iSVFSFrontmatter[text_String] := Module[{t, m, lines, kvs = <||>, curKey = None,
    curList = {}, blockKey = None, blockLines = {}, i, n, line, trimmed, kv, k, v},
  If[Length[Names["ClaudeDirectives`ClaudeDirectivesParseFrontmatter"]] > 0,
    m = Quiet @ Check[
      ToExpression["ClaudeDirectives`ClaudeDirectivesParseFrontmatter"][text], $Failed];
    If[AssociationQ[m] && AssociationQ[Lookup[m, "Frontmatter", None]],
      Return[m["Frontmatter"]]]];
  t = StringReplace[text, "\r\n" -> "\n"];
  m = StringCases[t, StartOfString ~~ "---\n" ~~ Shortest[b___] ~~ "\n---" :> b, 1];
  If[m === {}, Return[<||>]];
  lines = StringSplit[First[m], "\n", All];
  n = Length[lines];
  Do[
    line = lines[[i]];
    trimmed = StringTrim[line];
    Which[
      (* inside a block scalar: indented (or blank) lines belong to it *)
      StringQ[blockKey] && (trimmed === "" || StringStartsQ[line, " " | "\t"]),
        AppendTo[blockLines, trimmed],
      (* list item under the current key *)
      StringQ[curKey] && StringStartsQ[trimmed, "- "],
        AppendTo[curList, StringTrim[StringDrop[trimmed, 2], "\"" | "'" | " "]],
      trimmed === "", Null,
      True,
        If[StringQ[blockKey], kvs[blockKey] = StringRiffle[blockLines, "\n"];
          blockKey = None; blockLines = {}];
        If[StringQ[curKey] && curList =!= {}, kvs[curKey] = curList];
        curKey = None; curList = {};
        kv = StringSplit[line, ":", 2];
        If[Length[kv] === 2,
          k = StringTrim[kv[[1]]]; v = StringTrim[kv[[2]]];
          Which[
            StringMatchQ[v, RegularExpression["^[|>][+-]?\\d*$"]],
              blockKey = k; blockLines = {},
            v === "", curKey = k; curList = {},
            True, kvs[k] = StringTrim[v, "\"" | "'"]]]],
    {i, n}];
  If[StringQ[blockKey], kvs[blockKey] = StringRiffle[blockLines, "\n"]];
  If[StringQ[curKey] && curList =!= {}, kvs[curKey] = curList];
  kvs];

iSVFSDirectiveTier[fm_Association, name_String] := Module[{t},
  t = Lookup[fm, "tier", Lookup[fm, "Tier", None]];
  Which[
    StringQ[t] && t =!= "", ToLowerCase[StringTrim[t]],
    StringStartsQ[name, "evolved-turn-"], "evolved",
    True, "guardrail"]];

(* ---- sv://directive/<opaqueId> (retrieval spec v0.3 section 7.2; directive
   privacy spec 2026-11-07 section 4.3). opaqueId = first 24 hex of
   SHA-256("directive|" <> role <> "|" <> name); same algorithm as
   ClaudeDirectives`ClaudeDirectiveOpaqueId. role/name:
     root -> "CLAUDE", rule -> file stem, skill -> skill folder name,
     private -> note stem under <root>_private/notes/. ---- *)
iSVDirectiveOpaqueId[role_String, name_String] :=
  StringTake[ToLowerCase @ Hash[
    StringToByteArray["directive|" <> role <> "|" <> name, "UTF-8"],
    "SHA256", "HexString"], 24];
iSVDirectiveURI[role_String, name_String] :=
  "sv://directive/" <> iSVDirectiveOpaqueId[role, name];

(* role/name of a file of the directive root (for the URI) *)
iSVDirectiveRoleName[file_String, role_String] := Switch[role,
  "root", "CLAUDE",
  "skill", FileNameTake[DirectoryName[file]],
  _, FileBaseName[file]];

iSVDirectivePrivateRoot[root_String] := Module[{segs = FileNameSplit[ExpandFileName[root]]},
  If[Length[segs] < 2, Missing["NoPrivateRoot"],
    FileNameJoin[Append[Most[segs], Last[segs] <> "_private"]]]];

(* relative path under the root with "/" separators (never absolute: the
   absolute path carries the OS user name, which is not PL 0.0) *)
iSVDirectiveRelPath[root_String, file_String] := Module[{r, f},
  r = FileNameSplit[ExpandFileName[root]]; f = FileNameSplit[ExpandFileName[file]];
  If[Length[f] > Length[r] && Take[f, Length[r]] === r,
    StringRiffle[Drop[f, Length[r]], "/"], FileNameTake[file]]];

iSVFSDirectiveEntry[file_String, role_String] := Module[{text, fm, title, name, desc, models, root, pl},
  text = Quiet @ Check[ByteArrayToString[ReadByteArray[file], "UTF-8"], ""];
  If[! StringQ[text], text = ""];
  fm = iSVFSFrontmatter[text];
  title = First[StringCases[text, StartOfLine ~~ "# " ~~ t : Except["\n" | "\r"] .. :> t, 1], Missing[]];
  (* CRLF rule files leave "\r" on every frontmatter value; strip it everywhere *)
  fm = Map[If[StringQ[#], StringTrim[StringReplace[#, "\r" -> ""]], #] &, fm];
  name = StringTrim[StringReplace[ToString @ Lookup[fm, "name", FileBaseName[file]], "\r" -> ""]];
  desc = Lookup[fm, "description", title];
  desc = If[StringQ[desc], StringTrim[StringReplace[desc, "\r" -> ""]], desc];
  (* long block-scalar descriptions: first paragraph only for the listing *)
  If[StringQ[desc] && StringLength[desc] > 600,
    desc = StringTake[First[StringSplit[desc, "\n\n"], desc], UpTo[600]]];
  models = Lookup[fm, "models", Missing[]];
  root = iSVFSDirectivesRoot[];
  pl = iSVFSDeclaredPL[iSVFSCanon[file]];
  (* the listing itself is PL 0.0: a file that declares PL > 0 shows no description *)
  If[! (NumericQ[pl] && pl == 0), desc = "(restricted: declared privacyLevel " <> ToString[pl] <> ")"];
  <|"role" -> role, "name" -> name,
    "description" -> desc,
    "tier" -> If[role === "rule", iSVFSDirectiveTier[fm, name], Missing[]],
    "models" -> If[ListQ[models] || StringQ[models], models, Missing[]],
    "uri" -> iSVDirectiveURI[role, iSVDirectiveRoleName[file, role]],
    "path" -> If[StringQ[root], iSVDirectiveRelPath[root, file], FileNameTake[file]],
    "privacyLevel" -> pl,
    "bytes" -> Quiet @ Check[FileByteCount[file], Missing[]]|>];

iSVFSDirectivesList[kindIn_:"all"] := Module[{root, kind, items, claudemd},
  root = iSVFSDirectivesRoot[];
  If[! StringQ[root], Return[<|"Status" -> "NoDirectivesRoot"|>]];
  kind = ToLowerCase[ToString[kindIn]]; items = <||>;
  If[MemberQ[{"all", "rules"}, kind],
    items["Rules"] = iSVFSDirectiveEntry[#, "rule"] & /@
      Quiet @ Check[FileNames["*.md", FileNameJoin[{root, "rules"}]], {}]];
  If[MemberQ[{"all", "skills"}, kind],
    items["Skills"] = iSVFSDirectiveEntry[#, "skill"] & /@
      Quiet @ Check[FileNames["SKILL.md", FileNameJoin[{root, "skills"}], Infinity], {}]];
  If[MemberQ[{"all", "root"}, kind],
    claudemd = FileNameJoin[{root, "CLAUDE.md"}];
    If[FileExistsQ[claudemd], items["Root"] = {iSVFSDirectiveEntry[claudemd, "root"]}]];
  (* I6: no absolute path in a PL 0.0 payload. "RootName" is a display name
     ("Root" is the CLAUDE.md entry list when kind is all/root). *)
  (* :PolicyWaiver: PRIV-LEVEL-LITERAL the listing carries only names, relative paths and descriptions of public directives; a file that declares PL > 0 has its description masked above, so the payload is PL 0.0 by construction *)
  Join[<|"Status" -> "OK", "RootName" -> FileNameTake[root], "PrivacyLevel" -> 0.0,
    "Count" -> Total[Length /@ Values[items]]|>, items]];

(* ---- one directive body by name (2026-09-08) ----
   The on-demand half of the directive tool pair. Scoped to the canonical
   directives root (never an arbitrary path), PL 0.0, so it is safe to expose
   to cloud API models through the client-side tool loop where
   sourcevault_fs_read (any allowed root) is not. *)
If[! IntegerQ[$iSVFSDirectiveBodyMaxChars], $iSVFSDirectiveBodyMaxChars = 40000];

iSVFSDirectiveBody[nameIn_, kindIn_:"any", maxCharsIn_:Automatic] := Module[
  {root, name, kind, cands, file, text, maxc, fm, body, truncated = False},
  root = iSVFSDirectivesRoot[];
  If[! StringQ[root], Return[<|"Status" -> "NoDirectivesRoot"|>]];
  name = StringTrim[ToString[nameIn]];
  name = StringReplace[name, {".md" ~~ EndOfString -> "", "/SKILL" ~~ EndOfString -> ""}];
  If[name === "" || StringContainsQ[name, ".." | "\\" | "/" | ":"],
    Return[<|"Status" -> "Denied", "Reason" -> "BadName"|>]];
  kind = ToLowerCase[ToString[kindIn]];
  cands = Flatten[{
    If[MemberQ[{"any", "rule", "rules"}, kind],
      FileNameJoin[{root, "rules", name <> ".md"}], {}],
    If[MemberQ[{"any", "skill", "skills"}, kind],
      FileNameJoin[{root, "skills", name, "SKILL.md"}], {}],
    If[MemberQ[{"any", "root"}, kind] && MemberQ[{"claude", "claude.md"}, ToLowerCase[name]],
      FileNameJoin[{root, "CLAUDE.md"}], {}]}];
  file = SelectFirst[cands, FileExistsQ, Missing[]];
  (* rules are numbered: allow "80-package-operations" or just "package-operations" *)
  If[MissingQ[file] && MemberQ[{"any", "rule", "rules"}, kind],
    file = SelectFirst[
      Quiet @ Check[FileNames["*-" <> name <> ".md", FileNameJoin[{root, "rules"}]], {}],
      FileExistsQ, Missing[]]];
  If[MissingQ[file], Return[<|"Status" -> "NotFound", "Name" -> name, "Kind" -> kind|>]];
  With[{role = Which[StringContainsQ[file, FileNameJoin[{root, "rules"}]], "rule",
        StringContainsQ[file, FileNameJoin[{root, "skills"}]], "skill", True, "root"],
      pl = iSVFSDeclaredPL[iSVFSCanon[file]]},
    (* 2026-11-07: this tool is handed to cloud models (incl. zai/kimi) as
       PL 0.0. A directive that declares PL > 0 is not released here. *)
    If[! (NumericQ[pl] && pl == 0),
      Return[<|"Status" -> "PrivacyRestricted", "Name" -> name, "Kind" -> role,
        "Uri" -> iSVDirectiveURI[role, iSVDirectiveRoleName[file, role]],
        "PrivacyLevel" -> If[NumericQ[pl], pl, 1.],
        "HowToProceed" -> "Not released through this tool. A local principal can read it with sourcevault_get on the Uri."|>]]];
  text = Quiet @ Check[ByteArrayToString[ReadByteArray[file], "UTF-8"], $Failed];
  If[! StringQ[text], Return[<|"Status" -> "ReadFailed", "Name" -> name|>]];
  fm = iSVFSFrontmatter[text];
  maxc = If[IntegerQ[maxCharsIn] && maxCharsIn > 0, Min[maxCharsIn, $iSVFSDirectiveBodyMaxChars],
    $iSVFSDirectiveBodyMaxChars];
  body = text;
  If[StringLength[body] > maxc, body = StringTake[body, maxc]; truncated = True];
  With[{role = Which[StringContainsQ[file, FileNameJoin[{root, "rules"}]], "rule",
        StringContainsQ[file, FileNameJoin[{root, "skills"}]], "skill", True, "root"]},
  <|"Status" -> "OK", "Name" -> name,
    "Kind" -> role,
    "Tier" -> If[role === "rule", iSVFSDirectiveTier[fm, FileBaseName[file]], Missing[]],
    "Description" -> Lookup[fm, "description", Missing[]],
    "Models" -> Lookup[fm, "models", Missing[]],
    "Uri" -> iSVDirectiveURI[role, iSVDirectiveRoleName[file, role]],
    "Chars" -> StringLength[text], "Truncated" -> truncated,
    (* the declared PL, already checked to be 0 above *)
    "PrivacyLevel" -> N @ iSVFSDeclaredPL[iSVFSCanon[file]], "Text" -> body|>]];

(* ---- sv://file/<abs-path> adapter (read-only; content in summary at PL 0.0) ---- *)
iSVFileOwnsURIQ[parsed_Association] := Lookup[parsed, "Namespace", ""] === "file";

iSVFileResolve[parsed_Association, accessRequest_Association] := Module[{path, r, d},
  path = ToString @ Lookup[parsed, "Id", ""];
  If[path === "", Return[Missing["NoPath"]]];
  r = iSVFSReadFile[path];
  If[Lookup[r, "Status", ""] === "OK",
    Return[<|"URI" -> ("sv://file/" <> iSVURIEnc[r["Path"]]), "Kind" -> "file",
      "Title" -> FileNameTake[r["Path"]], "Summary" -> r["Text"],
      (* declared PL (2026-11-07); PL >= 0.5 never reaches here (PrivateFileDenied) *)
      "PrivacyLevel" -> Lookup[r, "PrivacyLevel", 1.],
      "Metadata" -> <|"AccessTags" -> {}, "Bytes" -> Lookup[r, "Bytes", Missing[]],
        "Truncated" -> Lookup[r, "Truncated", False], "Type" -> "file"|>|>]];
  d = iSVFSListDir[path];
  If[Lookup[d, "Status", ""] === "OK",
    Return[<|"URI" -> ("sv://file/" <> iSVURIEnc[d["Path"]]), "Kind" -> "file",
      "Title" -> FileNameTake[d["Path"]],
      "Summary" -> ("directory (" <> ToString[d["Count"]] <> " entries): " <>
        StringRiffle[Lookup[#, "name"] & /@ Take[d["Entries"], UpTo[80]], ", "]),
      "PrivacyLevel" -> 0.0, "Metadata" -> <|"AccessTags" -> {}, "Type" -> "directory"|>|>]];
  Missing["NotAccessible"]];

(* ---- directive adapter (2026-11-07): sv://directive/<opaqueId> ----
   Resolves public directives (canonical root) and private notes
   (<root>_private/notes/*.md). Privacy.Level = declared PL (iSVFSDeclaredPL).
   Public directives (PL 0) are PublicDoc: body grant-free. Private notes with
   PL < 0.5 are released by the ordinary release gate (principal AccessLevel,
   e.g. zai/kimi 0.25); PL >= 0.5 needs a grant and a non-cloud sink. *)
iSVDirectiveOwnsURIQ[parsed_Association] := Lookup[parsed, "Namespace", ""] === "directive";

iSVDirectiveCatalog[] := Module[{root, priv, items = {}},
  root = iSVFSDirectivesRoot[];
  If[! StringQ[root], Return[<||>]];
  With[{c = FileNameJoin[{root, "CLAUDE.md"}]},
    If[FileExistsQ[c], AppendTo[items, {"root", "CLAUDE", c}]]];
  Scan[AppendTo[items, {"rule", FileBaseName[#], #}] &,
    Quiet @ Check[FileNames["*.md", FileNameJoin[{root, "rules"}]], {}]];
  Scan[AppendTo[items, {"skill", FileNameTake[DirectoryName[#]], #}] &,
    Quiet @ Check[FileNames["SKILL.md", FileNameJoin[{root, "skills"}], Infinity], {}]];
  priv = iSVDirectivePrivateRoot[root];
  If[StringQ[priv] && DirectoryQ[FileNameJoin[{priv, "notes"}]],
    Scan[AppendTo[items, {"private", FileBaseName[#], #}] &,
      Quiet @ Check[FileNames["*.md", FileNameJoin[{priv, "notes"}]], {}]]];
  Association[Map[
    (iSVDirectiveOpaqueId[#[[1]], #[[2]]] ->
      <|"Role" -> #[[1]], "Name" -> #[[2]], "File" -> #[[3]]|>) &, items]]];

iSVDirectiveEntryFor[parsed_Association] :=
  Lookup[iSVDirectiveCatalog[], ToString @ Lookup[parsed, "Id", ""], Missing["NotFound"]];

iSVDirectivePL[e_Association] := With[{pl = iSVFSDeclaredPL[iSVFSCanon[e["File"]]]},
  If[NumericQ[pl], N[pl], 1.]];

iSVDirectiveResolve[parsed_Association, accessRequest_Association] := Module[{e, text, pl, fm, desc},
  e = iSVDirectiveEntryFor[parsed];
  If[! AssociationQ[e], Return[Missing["NotFound"]]];
  text = Quiet @ Check[ByteArrayToString[ReadByteArray[e["File"]], "UTF-8"], $Failed];
  If[! StringQ[text], Return[Missing["ReadFailed"]]];
  pl = iSVDirectivePL[e];
  fm = iSVFSFrontmatter[text];
  desc = Lookup[fm, "description", ""];
  desc = If[StringQ[desc], StringTrim[StringReplace[desc, "\r" -> ""]], ""];
  <|"URI" -> ("sv://directive/" <> iSVDirectiveOpaqueId[e["Role"], e["Name"]]),
    "Kind" -> "directive",
    "Title" -> (e["Role"] <> ": " <> e["Name"]),
    (* summary projection: the text itself below 0.5, the description at/above *)
    "Summary" -> If[pl < 0.5, text, desc],
    "PrivacyLevel" -> pl,
    "PrivacyClass" -> Which[pl == 0, "PublicDoc", pl < 0.5, "Private", True, "LocalOnly"],
    "Metadata" -> <|"AccessTags" -> {}, "Role" -> e["Role"], "Name" -> e["Name"],
      "Chars" -> StringLength[text], "Type" -> "directive"|>|>];

(* grant-free only when the declared PL is strictly below 0.5 (fail-closed) *)
iSVDirectiveBodyGrantRequiredQ[parsed_Association, view_, accessRequest_] := Module[{e},
  e = iSVDirectiveEntryFor[parsed];
  If[! AssociationQ[e], Return[True]];
  ! (iSVDirectivePL[e] < 0.5)];

iSVDirectiveReadBody[parsed_Association, grant_, accessRequest_Association, view_String] :=
  Module[{e, text, pl},
    e = iSVDirectiveEntryFor[parsed];
    If[! AssociationQ[e], Return[$Failed]];
    pl = iSVDirectivePL[e];
    (* second line of defence: never hand PL >= 0.5 to a cloud sink *)
    If[pl >= 0.5 && iSVCloudSinkQ[accessRequest], Return[Missing["RawNotReleased"]]];
    text = Quiet @ Check[ByteArrayToString[ReadByteArray[e["File"]], "UTF-8"], $Failed];
    If[! StringQ[text], Return[$Failed]];
    <|"Body" -> text, "Kind" -> "directive", "Chars" -> StringLength[text]|>];

(* ---- snapshot adapter: content-addressed 不変スナップショットを
   sv://snapshot/<class>/<hex> で解決し、privacy サイドレコードの level (既定 0.85) を
   Privacy.Level に載せて release gate を通す。これが無いと snapshot URI は NoResolver で
   ゲートを素通りしていた (privacy invariant phase 1)。 *)
iSVSnapshotOwnsURIQ[parsed_Association] := Lookup[parsed, "Namespace", ""] === "snapshot";

iSVSnapshotResolve[parsed_Association, accessRequest_Association] := Module[
  {segs, class, hex, ref, rec, level, summary},
  segs = Lookup[parsed, "Segments", {}];
  If[! (ListQ[segs] && Length[segs] === 2), Return[Missing["BadSnapshotURI"]]];
  {class, hex} = segs;
  ref = "snapshot:" <> ToString[class] <> ":" <> ToString[hex];
  rec = Quiet @ SourceVaultLoadImmutableSnapshot[ref];
  If[! AssociationQ[rec], Return[Missing["NotFound"]]];
  level = SourceVaultSnapshotPrivacyLevel[ref];
  summary = Which[
    StringQ[Lookup[rec, "Text", Null]], StringTake[rec["Text"], UpTo[800]],
    StringQ[Lookup[rec, "Summary", Null]], rec["Summary"],
    True, Missing["NoSummary"]];
  <|"URI" -> ("sv://snapshot/" <> iSVURIEnc[ToString[class]] <> "/" <> iSVURIEnc[ToString[hex]]),
    "Kind" -> "snapshot",
    "Title" -> Lookup[rec, "Title", ToString[class] <> " snapshot"],
    "Summary" -> summary,
    "PrivacyLevel" -> level,
    "Metadata" -> <|"AccessTags" -> {}, "Class" -> class, "Type" -> "snapshot",
      "Role" -> Lookup[rec, "Role", Missing[]],
      "Project" -> Lookup[rec, "Project", Missing[]],
      "PrivacySource" -> Lookup[SourceVaultSnapshotPrivacyRecord[ref], "Source", "Default"]|>|>
];

(* ============================================================
   packageapi adapter (retrieval spec v0.3 Inc3 / wiring spec F6)
   api.md chunk 索引 (SourceVault_packageapi.wl) を MCP へ露出する。
   chunk 本文は PublicDoc (PrivacyLevel 0) — body も grant 不要
   (R-spec §5.6 BodyGrantRequired->False)。契約 view は registry 投影
   (評価可能式なし = W10)。tier 描画は view=scaffolded/guided で提供。
   ============================================================ *)

iSVPackageApiAvailableQ[] :=
  Length[DownValues[SourceVault`SourceVaultPackageApiSearch]] > 0;

iSVPackageApiUri[parsed_Association] :=
  "sv://packageapi/" <> ToString @ Lookup[parsed, "Id", ""];

iSVPackageApiOwnsURIQ[parsed_Association] :=
  Lookup[parsed, "Namespace", ""] === "packageapi";

iSVPackageApiRow[h_Association] := <|
  "URI" -> Lookup[h, "Uri", Lookup[h, "URI", Missing[]]],
  "Kind" -> "packageapi",
  "Title" -> Lookup[h, "Signature", Lookup[h, "Symbol", "?"]],
  "Summary" -> ("pkg " <> Lookup[h, "Pkg", "?"] <>
    With[{aux = Lookup[h, "AuxName", ""]},
      If[aux =!= "", " (api_" <> aux <> ".md)", " (api.md)"]] <>
    " | section: " <> ToString @ Lookup[h, "Section", ""] <>
    " | freshness: " <> ToString @ Lookup[h, "Freshness", "Fresh"]),
  "Score" -> Lookup[h, "Score", Missing[]],
  "MatchedFields" -> Lookup[h, "Reasons", {}],
  "PrivacyLevel" -> 0., "PrivacyClass" -> "PublicDoc",
  "Metadata" -> <|
    "Pkg" -> Lookup[h, "Pkg", Missing[]],
    "Symbol" -> Lookup[h, "Symbol", Missing[]],
    "AuxName" -> Lookup[h, "AuxName", ""],
    "Section" -> Lookup[h, "Section", ""],
    "SymbolKind" -> Lookup[h, "Kind", "function"],
    "Freshness" -> Lookup[h, "Freshness", "Fresh"]|>|>;

iSVPackageApiAdapterSearch[spec_Association, accessRequest_Association] :=
  Module[{q, lim, filt, pkgs, hits},
    If[!iSVPackageApiAvailableQ[], Return[{}]];
    q = Lookup[spec, "query", ""];
    If[!StringQ[q] || StringTrim[q] === "", Return[{}]];
    lim = Lookup[spec, "limit", 10];
    (* R2 B-2/B-3: filters.packages (別名 package) を Packages scope へ委譲。
       未知名は SourceVaultPackageApiSearch 側で canonical 正規化・除外され、
       警告は SearchWarnings フック (iSVPackageApiSearchWarnings) が別途返す。 *)
    filt = Lookup[spec, "filters", <||>];
    pkgs = If[AssociationQ[filt],
      Lookup[filt, "packages", Lookup[filt, "package", All]], All];
    If[pkgs =!= All && !ListQ[pkgs], pkgs = {pkgs}];
    hits = Quiet @ Check[
      SourceVault`SourceVaultPackageApiSearch[q, "MaxResults" -> lim,
        "Packages" -> pkgs], {}];
    If[!ListQ[hits], Return[{}]];
    Map[
      Function[h,
        Module[{row = iSVPackageApiRow[h], snip},
          (* snippet = Expert 要約 (PublicDoc なので本文由来でも解放可) *)
          snip = Quiet @ Check[
            SourceVault`SourceVaultPackageApiGet[h["Uri"],
              "View" -> "summary"]["Text"], Missing[]];
          If[StringQ[snip], row["Snippet"] = snip];
          row]],
      hits]
  ];

(* R2 B-3: filters.packages に canonical で解決できない名があれば警告を返す
   (静かな 0 件で LLM を grep に戻さない)。SearchWarnings フックとして登録。 *)
iSVPackageApiSearchWarnings[spec_Association] :=
  Module[{filt, req, canon, unknown},
    filt = Lookup[spec, "filters", <||>];
    If[!AssociationQ[filt], Return[{}]];
    req = Lookup[filt, "packages", Lookup[filt, "package", Missing[]]];
    If[MissingQ[req], Return[{}]];
    req = Select[Flatten @ {req}, StringQ];
    If[req === {}, Return[{}]];
    canon = SourceVault`$SourceVaultPackageApiPackages;
    unknown = Select[req, !MemberQ[ToLowerCase /@ canon, ToLowerCase[#]] &];
    If[unknown === {}, {},
      {<|"Code" -> "UnknownPackage", "Adapter" -> "packageapi",
         "Values" -> unknown, "Known" -> canon|>}]
  ];

iSVPackageApiResolve[parsed_Association, accessRequest_Association] :=
  Module[{g},
    If[!iSVPackageApiAvailableQ[], Return[$Failed]];
    g = Quiet @ Check[
      SourceVault`SourceVaultPackageApiGet[iSVPackageApiUri[parsed],
        "View" -> "summary"], $Failed];
    If[!AssociationQ[g], Return[$Failed]];
    Append[iSVPackageApiRow[g], "Snippet" -> Lookup[g, "Text", Missing[]]]
  ];

(* body: chunk 全文。PublicDoc のため grant 不要 (BodyGrantRequired->False 経由) *)
iSVPackageApiReadBody[parsed_Association, grant_, accessRequest_Association,
    view_String] :=
  Module[{g},
    If[!iSVPackageApiAvailableQ[], Return[Missing["MainKernelOnly"]]];
    g = Quiet @ Check[
      SourceVault`SourceVaultPackageApiGet[iSVPackageApiUri[parsed],
        "View" -> "body"], $Failed];
    If[!AssociationQ[g], Return[$Failed]];
    <|"Body" -> Lookup[g, "Text", ""], "Kind" -> "packageapi",
      "Chars" -> StringLength @ ToString @ Lookup[g, "Text", ""]|>
  ];

(* 追加 view: contract (W-spec §8.1) / scaffolded / guided (§8.3 tier 描画) *)
iSVPackageApiExtraView[view_String][parsed_Association,
    accessRequest_Association] :=
  Module[{uri = iSVPackageApiUri[parsed], g},
    If[!iSVPackageApiAvailableQ[], Return[$Failed]];
    g = Switch[view,
      "contract",
        Quiet @ Check[SourceVault`SourceVaultPackageApiGet[uri,
          "View" -> "contract"], $Failed],
      "scaffolded" | "guided",
        Quiet @ Check[SourceVault`SourceVaultPackageApiGet[uri,
          "View" -> "summary",
          "Tier" -> Capitalize[view]], $Failed],
      _, $Failed];
    If[AssociationQ[g], g, $Failed]
  ];

(* ---- built-in adapter のデフォルト登録 (load 時) ---- *)
iSVRegisterDefaultAdapters[] := (
  SourceVaultRegisterMCPDataAdapter["packageapi", <|
    "Kinds" -> {"packageapi", "api"},
    "AvailableProbe" -> Function[iSVPackageApiAvailableQ[]],
    "UnavailableReason" -> "SourceVault_packageapi.wl (chunk index) required",
    "Capabilities" -> <|"Search" -> True, "ReadMetadata" -> True,
      "ReadSummary" -> True, "ResolveObjectURI" -> True, "ReadBody" -> True|>,
    "RequireGrantFor" -> {},
    (* R-spec §5.6: api doc chunk 本文は PublicDoc・grant 不要 *)
    "BodyGrantRequired" -> False,
    "Search" -> iSVPackageApiAdapterSearch,
    "SearchWarnings" -> iSVPackageApiSearchWarnings,
    (* R2 B-2: LLM が発見できるよう packageapi 固有 filter を catalog に露出 *)
    "FilterKeys" -> {"packages", "package", "symbolKind", "freshness"},
    "FilterExamples" -> {
      "filters.packages=[\"SourceVault\",\"ClaudeOrchestrator\"]"},
    "OwnsURIQ" -> iSVPackageApiOwnsURIQ,
    "Resolve" -> iSVPackageApiResolve,
    "ReadBody" -> iSVPackageApiReadBody,
    "ExtraViews" -> <|
      "contract" -> iSVPackageApiExtraView["contract"],
      "scaffolded" -> iSVPackageApiExtraView["scaffolded"],
      "guided" -> iSVPackageApiExtraView["guided"]|>|>];
  SourceVaultRegisterMCPDataAdapter["search", <|
    "Kinds" -> {"search", "pdf"}, "Available" -> True,
    "Description" -> "PDF/document search index (PDFIndex collections, e.g. the student handbook). " <>
      "Bodies of documents that PDFIndex itself marks public (privacy 0.0, public storage) are " <>
      "grant-free via sourcevault_get view=body; non-public documents still need a grant.",
    "Capabilities" -> <|"Search" -> True, "ReadMetadata" -> True,
      "ReadSummary" -> True, "MetadataFilter" -> True,
      "ResolveObjectURI" -> True, "ReadBody" -> True|>,
    "RequireGrantFor" -> {"body", "raw"},
    "Search" -> iSVSearchAdapterSearch,
    (* #3: sv://chunk/<collection>:<index> を解決 (resolve=identity, ReadBody=pdfGetChunk 全文)。
       本文は既定 grant 必須だが、所属ドキュメントが PDFIndex 側で公開宣言済み
       (privacy <= 0.0 かつ storageType=public。学生便覧のような web 公開刊行物) なら
       BodyGrantRequired 判定関数が False を返し、release gate のみで解放する。
       判定不能 (PDFIndex 未ロード等) は fail-closed で grant 必須。 *)
    "OwnsURIQ" -> iSVPdfOwnsURIQ, "Resolve" -> iSVPdfChunkResolve,
    "BodyGrantRequired" -> iSVPdfChunkBodyGrantRequiredQ,
    "ReadBody" -> iSVPdfChunkReadBody|>];
  SourceVaultRegisterMCPDataAdapter["snapshot", <|
    "Kinds" -> {"snapshot"}, "Available" -> True,
    "Capabilities" -> <|"ReadMetadata" -> True, "ReadSummary" -> True,
      "ResolveObjectURI" -> True|>,
    "RequireGrantFor" -> {},
    "OwnsURIQ" -> iSVSnapshotOwnsURIQ, "Resolve" -> iSVSnapshotResolve|>];
  SourceVaultRegisterMCPDataAdapter["web", <|
    "Kinds" -> {"web"}, "Available" -> True,
    "Capabilities" -> <|"Search" -> True, "ReadMetadata" -> True, "ReadSummary" -> True|>,
    "RequireGrantFor" -> {"body", "raw"},
    "Search" -> iSVWebAdapterSearch|>];
  SourceVaultRegisterMCPDataAdapter["eagle", <|
    "Kinds" -> {"eagle", "image", "pdf"},
    (* Names ではなく DownValues で判定: mcp.wl 自身が SourceVaultEagleSearch を参照するため
       headless でも symbol は存在する。実定義 (DownValues) の有無で可用性を見る。 *)
    "AvailableProbe" -> Function[Length[DownValues[SourceVault`SourceVaultEagleSearch]] > 0 &&
      Length[DownValues[SourceVault`SourceVaultEagleSummaryRow]] > 0],
    "UnavailableReason" -> "MainKernelOnly (eagle library required)",
    "Capabilities" -> <|"Search" -> True, "ReadMetadata" -> True, "ReadSummary" -> True,
      "MetadataFilter" -> True, "ResolveObjectURI" -> True, "ReadBody" -> True|>,
    "RequireGrantFor" -> {"body", "raw", "context"},
    "Search" -> iSVEagleAdapterSearch,
    (* Phase C2: sv://object/eagle-... を Eagle item metadata から解決 (原本は開かない) *)
    "OwnsURIQ" -> iSVEagleOwnsURIQ, "Resolve" -> iSVEagleAdapterResolve,
    (* D3 拡張: body/context は抽出テキスト解放 (grant 必須・非cloud・main kernel のみ) *)
    "ReadBody" -> iSVEagleAdapterReadBody|>];
  SourceVaultRegisterMCPDataAdapter["mail", <|
    "Kinds" -> {"mail"},
    (* maildb は main kernel のみ。索引検索関数の実定義 (DownValues) の有無で probe。 *)
    "AvailableProbe" -> Function[Length[DownValues[SourceVault`SourceVaultMailSearchIndex]] > 0],
    "UnavailableReason" -> "MainKernelOnly (maildb metadata index required)",
    "Capabilities" -> <|"Search" -> True, "ReadMetadata" -> True, "ReadSummary" -> True,
      "MetadataFilter" -> True, "ResolveObjectURI" -> True, "ReadBody" -> True|>,
    "RequireGrantFor" -> {"body", "raw", "attachment"},
    "Search" -> iSVMailAdapterSearch,
    (* Phase C: sv://record/svmail-... を索引から解決 (本文はロードしない) *)
    "OwnsURIQ" -> iSVMailOwnsURIQ, "Resolve" -> iSVMailAdapterResolve,
    (* D3: 本文解放 (grant 必須・非cloud sink・main kernel のみ) *)
    "ReadBody" -> iSVMailAdapterReadBody|>];
  (* directive: sv://directive/<opaqueId> (2026-11-07). Public directives are
     PublicDoc; private notes carry their declared PL. *)
  SourceVaultRegisterMCPDataAdapter["directive", <|
    "Kinds" -> {"directive"}, "Available" -> True,
    "Description" -> "Claude Directives (rules / skills / CLAUDE.md) and the owner's private directive notes, by sv://directive/<id>. Public directives are PL 0.0; private notes carry their declared PrivacyLevel.",
    "Capabilities" -> <|"ReadMetadata" -> True, "ReadSummary" -> True,
      "ResolveObjectURI" -> True, "ReadBody" -> True|>,
    "RequireGrantFor" -> {"body", "raw"},
    "OwnsURIQ" -> iSVDirectiveOwnsURIQ, "Resolve" -> iSVDirectiveResolve,
    "BodyGrantRequired" -> iSVDirectiveBodyGrantRequiredQ,
    "ReadBody" -> iSVDirectiveReadBody|>];
  (* filesystem: read-only, allow-listed; content released at its declared PL
     (PL >= 0.5 and *_private paths are denied, 2026-11-07). *)
  SourceVaultRegisterMCPDataAdapter["filesystem", <|
    "Kinds" -> {"file", "filesystem"}, "Available" -> True,
    "Capabilities" -> <|"ReadMetadata" -> True, "ReadSummary" -> True,
      "ResolveObjectURI" -> True|>,
    "RequireGrantFor" -> {},
    "OwnsURIQ" -> iSVFileOwnsURIQ, "Resolve" -> iSVFileResolve|>];
);

iSVRegisterDefaultAdapters[];

(* ---- 外部登録 (2026-09-22): 他パッケージ (例: ResoLoop_mcp.wl) が tool を足す拡張点。
   registry は SourceVault`$SourceVaultMCPExternalTools。ロード順に依存しないよう、既に
   Association なら保持する (SourceVault より先にロードした側が直接書いている場合)。
   組み込み tool と名前が衝突したら組み込みが勝つ (Switch が先に評価される)。 ---- *)
If[!AssociationQ[SourceVault`$SourceVaultMCPExternalTools],
  SourceVault`$SourceVaultMCPExternalTools = <||>];

SourceVaultMCPRegisterTools[id_String, spec_Association] :=
  (SourceVault`$SourceVaultMCPExternalTools[id] = spec; id);

iSVMCPExternalSpecs[] :=
  If[AssociationQ[SourceVault`$SourceVaultMCPExternalTools],
    Select[Values[SourceVault`$SourceVaultMCPExternalTools], AssociationQ], {}];

iSVMCPExternalTools[] :=
  Flatten[Map[Function[s, Select[Replace[Lookup[s, "Tools", {}], Except[_List] -> {}], AssociationQ]],
    iSVMCPExternalSpecs[]], 1];

iSVMCPExternalToolNames[spec_Association] :=
  Map[Lookup[#, "name", ""] &, Select[Replace[Lookup[spec, "Tools", {}], Except[_List] -> {}], AssociationQ]];

(* 外部 tool の実行。handler は MCP result <|"content",...|> / String / Failure のどれを返してもよい。 *)
iSVMCPCallExternalTool[name_String, args_Association] :=
  Module[{spec, handler, r},
    spec = SelectFirst[iSVMCPExternalSpecs[], MemberQ[iSVMCPExternalToolNames[#], name] &, None];
    If[spec === None, Return[iMCPError["Unknown tool: " <> name]]];
    handler = Lookup[spec, "Handler", None];
    If[handler === None, Return[iMCPError["No handler registered for tool: " <> name]]];
    r = Quiet @ Check[handler[name, args], $Failed];
    Which[
      AssociationQ[r] && KeyExistsQ[r, "content"], r,
      StringQ[r], iMCPText[r],
      FailureQ[r],
        iMCPError[name <> " failed: " <> ToString[Lookup[r[[2]], "MessageTemplate", ToString[r[[1]]]]]],
      True, iMCPError[name <> " failed: " <> StringTake[ToString[r, InputForm], UpTo[500]]]]];

(* A-1 最小形 (02 v1.2 §7.1 / R-01, 2026-11-09): 全クライアントで無効なツール。tools/list から外し、
   tools/call (SourceVaultMCPCallTool) は実行せず拒否を MCP calls ログに残す (iSVMCPDenyDisabledTool)。
   sourcevault_workflow_write は書いた .wl が後で Get される (書込 + 実行) ので、所有者 ticket 付きの
   書込 (P0-11) ができるまで無効。緩める公開ノブは置かない (緩める方向は所有者のコード変更)。
   定義 (inputSchema) は iSVMCPBuiltinTools に残す (将来の ticket 付き版の文書として)。 *)
$iSVMCPDisabledTools = {"sourcevault_workflow_write"};
iSVMCPDisabledToolQ[name_String] := MemberQ[$iSVMCPDisabledTools, name];
iSVMCPDisabledToolQ[_] := False;

SourceVaultMCPTools[] := Select[Join[iSVMCPBuiltinTools[], iSVMCPExternalTools[]],
  ! iSVMCPDisabledToolQ[Lookup[#, "name", ""]] &];

(* ---- tool 定義 (JSON Schema inputSchema) ---- *)
iSVMCPBuiltinTools[] := {
  <|"name" -> "sourcevault_web_search",
    "description" -> "Search the local web via SearXNG and return candidate results " <>
      "(title, url, snippet). Does NOT fetch page bodies. To read a result's page, " <>
      "pass its url to sourcevault_get_document.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "query" -> <|"type" -> "string", "description" -> "Search query. A site: filter takes a " <>
          "bare domain only (site:example.com) — adding a path makes the query match nothing."|>,
        "maxResults" -> <|"type" -> "integer", "description" -> "Max results (default 10)."|>|>,
      "required" -> {"query"}|>|>,
  <|"name" -> "sourcevault_submit_web_search",
    "description" -> "Submit an asynchronous web search job. Optionally fetch and clean-text " <>
      "the top results (fetchPages). Returns a jobId; poll with sourcevault_job_status / " <>
      "sourcevault_job_result.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "query" -> <|"type" -> "string", "description" -> "Search query. A site: filter takes a " <>
          "bare domain only (site:example.com) — adding a path makes the query match nothing."|>,
        "maxResults" -> <|"type" -> "integer", "description" -> "Max search results (default 10)."|>,
        "fetchPages" -> <|"type" -> "boolean", "description" -> "Fetch & clean-text top pages (default false)."|>,
        "maxFetch" -> <|"type" -> "integer", "description" -> "Max pages to fetch when fetchPages (default 3)."|>|>,
      "required" -> {"query"}|>|>,
  <|"name" -> "sourcevault_job_status",
    "description" -> "Get the status of a web search job (Queued/Running/Succeeded/Failed).",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|"jobId" -> <|"type" -> "string", "description" -> "Job id from submit."|>|>,
      "required" -> {"jobId"}|>|>,
  <|"name" -> "sourcevault_job_result",
    "description" -> "Get the result of a completed web search job. Returns the search results AND, " <>
      "for each fetched page, its snapshot ref plus the first ~1000 characters of the page text. " <>
      "Read that text before searching again — it is the content you asked to fetch. " <>
      "Use sourcevault_get_document with the ref when you need the rest of a page.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|"jobId" -> <|"type" -> "string", "description" -> "Job id from submit."|>|>,
      "required" -> {"jobId"}|>|>,
  <|"name" -> "sourcevault_get_document",
    "description" -> "Read a web page: url, title, hash, and the page text " <>
      "(up to ~20000 characters). Accepts a WebDocument snapshot ref (as printed by " <>
      "sourcevault_job_result) OR a plain http(s) URL, e.g. one returned by " <>
      "sourcevault_web_search; a URL is fetched and ingested on demand.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|"snapshotRef" -> <|"type" -> "string",
        "description" -> "WebDocument snapshot ref, or an http(s) page URL to fetch."|>|>,
      "required" -> {"snapshotRef"}|>|>,
  <|"name" -> "sourcevault_catalog",
    "description" -> "List available SourceVault data adapters: their kinds, capabilities, " <>
      "and which views require an access grant. Call this first to discover what data can be searched or read.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|"includeUnavailable" -> <|"type" -> "boolean",
        "description" -> "Include adapters that are currently unavailable (default true)."|>|>|>|>,
  <|"name" -> "sourcevault_runtime_capabilities",
    "description" -> "Report how this client/model connects to SourceVault: trust domain, whether SourceVault " <>
      "MCP can be called during inference, the recommended prompt strategy (MCPDeferred | InlineContext | " <>
      "Hybrid | LocalToolRefs | NoSourceVault), and the output trust ceiling. Client-reported fields are " <>
      "advisory and do NOT raise hard caps.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "provider" -> <|"type" -> "string", "description" -> "Model provider, e.g. lmstudio | anthropic | openai."|>,
        "modelId" -> <|"type" -> "string", "description" -> "Model id."|>,
        "clientKind" -> <|"type" -> "string", "description" -> "Client kind, e.g. desktop-chat | cli | api."|>,
        "mcpToolsVisible" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>,
          "description" -> "SourceVault MCP tool names visible to the client."|>,
        "sourcevaultMcpEnabled" -> <|"type" -> "boolean",
          "description" -> "Whether SourceVault MCP is enabled for this client."|>,
        "canCallMcpDuringInference" -> <|"type" -> "boolean",
          "description" -> "Whether the client can call MCP tools mid-inference."|>,
        "localFolderReadableByTool" -> <|"type" -> "boolean",
          "description" -> "Whether the client can read local files with its own tools."|>,
        "localPackageDirectoryReadable" -> <|"type" -> "boolean",
          "description" -> "Whether the client can read the package directory."|>|>|>|>,
  <|"name" -> "sourcevault_search",
    "description" -> "Search across SourceVault data adapters (web, search index, ...). Returns URIs " <>
      "with title/snippet/citation. Use sourcevault_catalog to see available kinds. High-privacy bodies " <>
      "are NOT returned here; resolve a URI with sourcevault_get (a grant may be required).",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "query" -> <|"type" -> "string", "description" -> "Search query. A site: filter takes a " <>
          "bare domain only (site:example.com) — adding a path makes the query match nothing."|>,
        "kinds" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>,
          "description" -> "Data kinds to search, e.g. [\"search\"], [\"packageapi\"] " <>
            "(Wolfram package API docs: function signatures/options), [\"llmlog\"] " <>
            "(Claude Code session/work logs from ALL machines: what was implemented/discussed " <>
            "in past coding sessions -- NOT git commit history), or [\"all\"] (default [\"all\"])."|>,
        "scope" -> <|"type" -> "object",
          "description" -> "releaseContext (string), requireAccessTags, denyAccessTags, untagged. " <>
            "For kinds [\"search\"] also: group (string) = registered search group name " <>
            "(e.g. \"student-handbook\"); resolves releaseContext/pdfIndexProfile automatically."|>,
        "filters" -> <|"type" -> "object",
          "description" -> "accessLevelMax (number), dateFrom, dateTo, ext, tags, etc. " <>
            "For kinds [\"packageapi\"] also: packages (or package) = canonical package " <>
            "names to scope the search, e.g. [\"SourceVault\",\"ClaudeOrchestrator\"]; " <>
            "symbolKind; freshness. See sourcevault_catalog packageapi filterKeys."|>,
        "limit" -> <|"type" -> "integer", "description" -> "Max results (default 20)."|>,
        "offset" -> <|"type" -> "integer", "description" -> "Result offset (default 0)."|>,
        "return" -> <|"type" -> "object",
          "description" -> "format: compactText | structuredJson | referencesOnly; maxCharsPerResult."|>,
        "purpose" -> <|"type" -> "string", "description" -> "Why the data is needed."|>|>,
      "required" -> {"query"}|>|>,
  <|"name" -> "sourcevault_kb_answer",
    "description" -> "FAST (tens of ms) grounded lookup over the prebuilt local knowledge base: the " <>
      "owner's lecture slide decks (text AND figure descriptions) and imported PDF collections such as " <>
      "the university student handbook. Prefer this over sourcevault_search whenever the question is " <>
      "about that material and a quick answer is needed (e.g. realtime voice). Returns contextText with " <>
      "numbered citations to quote from, a short answerText, and the citation list. It does NOT call an " <>
      "LLM and never returns local file paths; results are release-gated.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "question" -> <|"type" -> "string", "description" -> "The question, in natural language."|>,
        "kb" -> <|"type" -> "string", "description" -> "Knowledge base id (default: the configured one)."|>,
        "limit" -> <|"type" -> "integer", "description" -> "Max passages to ground on (default 3, max 10)."|>,
        "sourceId" -> <|"type" -> "string",
          "description" -> "Restrict to one source document (e.g. a single deck)."|>,
        "maxContextCharacters" -> <|"type" -> "integer",
          "description" -> "Cap on contextText length (default 1200)."|>,
        "includeResults" -> <|"type" -> "boolean",
          "description" -> "Include the per-passage records too (default false)."|>,
        "purpose" -> <|"type" -> "string", "description" -> "Why the data is needed."|>|>,
      "required" -> {"question"}|>|>,
  <|"name" -> "sourcevault_slidedeck",
    "description" -> "Look up one of the owner's registered presentations (talks) by title and get " <>
      "everything needed to give it: the Sliden MP4 slide URL, per-slide timing, and the prepared " <>
      "narration scenario (opening / per-slide script / closing) written by the owner. Titles match " <>
      "loosely (\"計算と自然集会31\" finds \"計算と自然31\"), but a differing trailing number never " <>
      "matches. action=list enumerates registered talks. Registration is done from Mathematica " <>
      "(SlideWorkflow palette); this tool is read-only.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "action" -> <|"type" -> "string",
          "description" -> "lookup (default) | list. lookup requires title."|>,
        "title" -> <|"type" -> "string",
          "description" -> "Presentation title as spoken/written, e.g. \"計算と自然31\"."|>,
        "includeTalk" -> <|"type" -> "boolean",
          "description" -> "Include the narration scenario text (default true). High-privacy " <>
            "entries are withheld regardless (talkWithheld=true)."|>,
        "purpose" -> <|"type" -> "string", "description" -> "Why the data is needed."|>|>|>|>,
  <|"name" -> "sourcevault_get",
    "description" -> "Resolve a single sv:// URI (e.g. from sourcevault_search results) to its low-privacy " <>
      "metadata/summary projection. Bodies/raw/attachments are NOT returned (they require an access grant); " <>
      "the response lists requiresGrantFor. High-privacy items may be release-gated (released=false): the response " <>
      "then gives the reason, the item's shape (type, field names, sizes, counts - no values) and what you can do next.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "uri" -> <|"type" -> "string", "description" -> "The sv:// URI to resolve."|>,
        "view" -> <|"type" -> "string",
          "description" -> "metadata | summary (default) | body. body/raw/context need a valid grant " <>
            "and a non-cloud sink; mail body is main-kernel only. Exceptions (body is grant-free, " <>
            "just try view=body first): sv://packageapi/ chunks, and sv://chunk/ chunks of PDF " <>
            "documents that PDFIndex marks public (e.g. the university student handbook and other " <>
            "published PDFs) — for those, requiresGrantFor is advisory only. sv://packageapi/ also " <>
            "offers extra views contract (machine-readable function contract: options/arguments/" <>
            "requires) / scaffolded / guided (doc granularity tiers for smaller models)."|>,
        "grant" -> <|"type" -> "object",
          "description" -> "An AccessGrant from sourcevault_access_status (required for body/raw/context)."|>,
        "scope" -> <|"type" -> "object", "description" -> "releaseContext (string)."|>,
        "filters" -> <|"type" -> "object", "description" -> "accessLevelMax (number)."|>,
        "return" -> <|"type" -> "object",
          "description" -> "format: compactText | structuredJson."|>,
        "purpose" -> <|"type" -> "string", "description" -> "Why the data is needed."|>|>,
      "required" -> {"uri"}|>|>,
  <|"name" -> "sourcevault_request_access",
    "description" -> "Request an access grant for high-privacy content (body/raw/attachment/context) that " <>
      "sourcevault_get / sourcevault_search would not release. Returns a RequestId; a human approves it in " <>
      "Mathematica. Poll sourcevault_access_status. Does NOT itself grant access.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "objectRefs" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>,
          "description" -> "sv:// URIs to request access to."|>,
        "kinds" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>,
          "description" -> "Data kinds, e.g. [\"mail\"]."|>,
        "fields" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>,
          "description" -> "Views requested, e.g. [\"body\"]."|>,
        "action" -> <|"type" -> "string", "description" -> "e.g. ReadBody (default)."|>,
        "sink" -> <|"type" -> "string", "description" -> "Where the data goes (e.g. LocalOnly). Cloud sinks cannot get high-privacy bodies."|>,
        "accessLevelMax" -> <|"type" -> "number", "description" -> "Requested ceiling (not binding; approver caps it)."|>,
        "purpose" -> <|"type" -> "string", "description" -> "Why the data is needed."|>|>,
      "required" -> {"purpose"}|>|>,
  <|"name" -> "sourcevault_access_status",
    "description" -> "Poll the status of an access request created by sourcevault_request_access. " <>
      "Returns Pending | Granted | Denied | Expired (and the grant when Granted).",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "requestId" -> <|"type" -> "string", "description" -> "The RequestId from sourcevault_request_access."|>|>,
      "required" -> {"requestId"}|>|>,
  <|"name" -> "sourcevault_feedback_submit",
    "description" -> "Record a feedback event for ClaudeOrchestrator (help request, subtask proposal, " <>
      "critique/correction, session note). Recorded only — does NOT run any workflow or grant access. " <>
      "A human/orchestrator may act on it later.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "kind" -> <|"type" -> "string",
          "description" -> "HelpRequest | SubtaskProposal | AccessRequest | Critique | Correction | SessionNote."|>,
        "text" -> <|"type" -> "string", "description" -> "The feedback message."|>,
        "goal" -> <|"type" -> "string", "description" -> "Optional goal/intent."|>,
        "evidenceRefs" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>,
          "description" -> "Optional sv:// URIs this feedback refers to."|>,
        "sessionId" -> <|"type" -> "string", "description" -> "Optional session id."|>,
        "purpose" -> <|"type" -> "string", "description" -> "Why."|>|>,
      "required" -> {"kind", "text"}|>|>,
  <|"name" -> "sourcevault_orchestrator_help",
    "description" -> "Convenience: record a HelpRequest feedback event (e.g. 'this scope can't answer; " <>
      "please do additional exploration'). Recorded only.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "text" -> <|"type" -> "string", "description" -> "What help is needed."|>,
        "goal" -> <|"type" -> "string", "description" -> "Optional goal."|>,
        "evidenceRefs" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>|>,
        "sessionId" -> <|"type" -> "string"|>|>,
      "required" -> {"text"}|>|>,
  <|"name" -> "sourcevault_orchestrator_subtask",
    "description" -> "Convenience: record a SubtaskProposal feedback event (e.g. 'summarize this paper set " <>
      "with a local worker'). Recorded only — does NOT spawn a worker.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "text" -> <|"type" -> "string", "description" -> "The proposed subtask."|>,
        "goal" -> <|"type" -> "string", "description" -> "Optional goal."|>,
        "suggestedRole" -> <|"type" -> "string", "description" -> "Optional worker role."|>,
        "suggestedCapabilities" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>|>,
        "evidenceRefs" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>|>,
        "sessionId" -> <|"type" -> "string"|>|>,
      "required" -> {"text"}|>|>,
  <|"name" -> "sourcevault_deposit",
    "description" -> "Append-only deposit of an LLM-generated artifact (markdown / .wl / text / JSON / PDF / " <>
      "image) into SourceVault as an immutable DerivedArtifact, addressed by a returned sv://artifact/<id> URI. " <>
      "Create-only: never overwrites, deletes, or declassifies existing data (those need separate approval). " <>
      "mode 'plan' previews the inherited policy / URI form without writing; mode 'commit' writes and REQUIRES " <>
      "DepositArtifact authorization (a grant from sourcevault_request_access action=DepositArtifact, or an " <>
      "endpoint profile capability) -- otherwise it returns RequireGrant. Privacy is inherited from same-session/" <>
      "batch reads (Max composition, no laundering); high-privacy or uncorroborated deposits return RequireApproval. " <>
      "Per-session/batch item and byte quotas apply (QuotaExceeded). Same content + idempotencyKey is idempotent.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "mode" -> <|"type" -> "string", "description" -> "plan (preview, no write) | commit (write). Default plan."|>,
        "title" -> <|"type" -> "string", "description" -> "Artifact title."|>,
        "content" -> <|"type" -> "object",
          "description" -> "{text: string} for text/markdown/wl/json, or {base64: string} for binary."|>,
        "mediaType" -> <|"type" -> "string",
          "description" -> "e.g. text/markdown, application/vnd.wolfram.wl, application/pdf, image/png."|>,
        "filename" -> <|"type" -> "string", "description" -> "Optional filename for binary content."|>,
        "provenance" -> <|"type" -> "object",
          "description" -> "{inputRefs, citationRefs, promptRefs: [sv:// URIs], authoredBy: {modelId, provider}}."|>,
        "policy" -> <|"type" -> "object",
          "description" -> "{privacyLevel (lower bound only), accessTags, denyTags, releaseContext}. Privacy is only raised."|>,
        "grant" -> <|"type" -> "object",
          "description" -> "An AccessGrant (from sourcevault_access_status) whose AllowedActions includes DepositArtifact. Required for commit unless the endpoint profile permits deposit."|>,
        "sessionId" -> <|"type" -> "string", "description" -> "Session id (privacy inheritance + quota)."|>,
        "batchId" -> <|"type" -> "string", "description" -> "Optional batch id."|>,
        "idempotencyKey" -> <|"type" -> "string", "description" -> "Optional; same key + content returns the existing artifact."|>,
        "purpose" -> <|"type" -> "string", "description" -> "Why this artifact is being stored."|>|>,
      "required" -> {"content"}|>|>,
  <|"name" -> "sourcevault_fs_list",
    "description" -> "List a directory under an allow-listed root ($packageDirectory, $ClaudeWorkingDirectory, or a $ClaudeAccessibleDirs entry). Read-only. Returns entries (name, type, bytes, secret-flag). Paths outside the allowed roots are not accessible.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "path" -> <|"type" -> "string", "description" -> "Absolute directory path under an allowed root."|>|>,
      "required" -> {"path"}|>|>,
  <|"name" -> "sourcevault_fs_read",
    "description" -> "Read a UTF-8 text file under an allow-listed root. Read-only and size-capped. Returns the file's declared PrivacyLevel (CodePrivacyLevel stamp / frontmatter privacyLevel; 0.0 when undeclared). Files declaring PL >= 0.5, anything inside a *_private directory, secret-looking files (.env, *secret*, *credential*, keys/certs, .ssh, etc.) and paths outside the allowed roots are denied. Write is not supported.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "path" -> <|"type" -> "string", "description" -> "Absolute file path under an allowed root."|>,
        "maxBytes" -> <|"type" -> "integer", "description" -> "Optional read cap in bytes; clamped to the server max."|>|>,
      "required" -> {"path"}|>|>,
  <|"name" -> "sourcevault_directives",
    "description" -> "List Claude Directives (rules/, skills/, CLAUDE.md) with name, description, tier (rules: safety | guardrail | procedure | style | evolved), model scope, relative path, declared privacyLevel and an sv://directive URI for each, so CLI and API agents share the same directive set. Read live from the canonical Claude Directives directory. Use sourcevault_directive_body (name) to fetch a directive's full text.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "kind" -> <|"type" -> "string", "description" -> "rules | skills | root | all (default all)."|>|>,
      "required" -> {}|>|>,
  <|"name" -> "sourcevault_directive_body",
    "description" -> "Return the full text of ONE Claude Directive by name: a rule (e.g. '80-package-operations' or 'package-operations'), a skill (e.g. 'wolfram-general') or 'CLAUDE' (CLAUDE.md). Scoped to the canonical directives root only; cloud-safe (privacyLevel 0.0). Use after sourcevault_directives to read a directive that the system prompt listed by name only, before doing work it governs.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "name" -> <|"type" -> "string", "description" -> "Directive name (rule file stem, skill folder name, or CLAUDE)."|>,
        "kind" -> <|"type" -> "string", "description" -> "rule | skill | root | any (default any)."|>,
        "maxChars" -> <|"type" -> "integer", "description" -> "Optional cap on returned text (server max applies)."|>|>,
      "required" -> {"name"}|>|>,
  <|"name" -> "sourcevault_commit_log",
    "description" -> "Get the commit history of one of THIS SYSTEM's packages (e.g. SourceVault, claudecode, github, NBAccess) as compact metadata: {sha, date, author, message} per commit. Answer 'what changed / what was added since <date>?', 'update history', 'changelog' questions with THIS -- do NOT try to run git yourself (the mirror folder has no .git; history lives in the GitHub API). Commit metadata only (no code bodies), cloud-safe (privacyLevel 0.0). Use since/until to bound the range.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "package" -> <|"type" -> "string", "description" -> "Package name, e.g. \"SourceVault\", \"claudecode\", \"github\", \"NBAccess\"."|>,
        "since" -> <|"type" -> "string", "description" -> "Only commits on/after this date. \"2026-06-20\" form. Optional."|>,
        "until" -> <|"type" -> "string", "description" -> "Only commits on/before this date. \"2026-06-20\" form. Optional."|>,
        "maxItems" -> <|"type" -> "integer", "description" -> "Max commits (default 50, cap 300)."|>|>,
      "required" -> {"package"}|>|>,
  <|"name" -> "sourcevault_workflow_write",
    "description" -> "Relay a UTF-8 text WRITE to a SourceVault_workflows file under an allow-listed root ($packageDirectory / $ClaudeWorkingDirectory / $ClaudeAccessibleDirs). Intended for API / LM Studio models that cannot edit files directly (Claude Code and Codex edit files directly and do NOT need this). Write is SCOPED to paths inside a 'SourceVault_workflows/' subtree; paths outside the allowed roots, non-SourceVault_workflows paths, and secret-looking files are denied. Creates parent directories, overwrites existing files, size-capped (1 MiB). To READ workflow files use sourcevault_fs_read / sourcevault_fs_list.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "path" -> <|"type" -> "string", "description" -> "Absolute file path under <allowed-root>/SourceVault_workflows/ (parent dirs are created)."|>,
        "content" -> <|"type" -> "string", "description" -> "Full UTF-8 text content to write (replaces the file)."|>|>,
      "required" -> {"path", "content"}|>|>,
  <|"name" -> "sourcevault_oops_status",
    "description" -> "Load (idempotent) and report the OOPS mailing-list corpus state: mailCount, sessionCount (threads), topicCount. Call once to initialize before searching threads. Scope is a bounded recent slice by default ($svOOPSMCPScope).",
    "inputSchema" -> <|"type" -> "object", "properties" -> <||>, "required" -> {}|>|>,
  <|"name" -> "sourcevault_oops_search_threads",
    "description" -> "Search OOPS mailing-list threads (mail sessions) by query (Japanese or English). Returns thread id, subject, score, snippet. A thread is a quote-connected mail cluster with topic structure. Use sourcevault_oops_thread to get a thread's digest.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "query" -> <|"type" -> "string", "description" -> "Search query. A site: filter takes a " <>
          "bare domain only (site:example.com) — adding a path makes the query match nothing."|>,
        "limit" -> <|"type" -> "integer", "description" -> "Max threads (default 10)."|>|>,
      "required" -> {"query"}|>|>,
  <|"name" -> "sourcevault_oops_thread",
    "description" -> "Get one OOPS thread (mail session) detail: subject, kind, mail numbers, a deterministic digest (LLM-free summary with per-mail timeline), and topic labels. session id looks like 'svmailsession:4431-4449' (from sourcevault_oops_search_threads).",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "session" -> <|"type" -> "string", "description" -> "The svmailsession:... id."|>|>,
      "required" -> {"session"}|>|>,
  <|"name" -> "sourcevault_mail_status",
    "description" -> "Load (idempotent) and report the general-mail structuring state for the bounded scope ($svMailStructMCPScope = {mbox, period}): mailCount, sessionCount (threads), vocabSize, indexId. General mail (e.g. university/univ inbox) is structured into reply/quote sessions with topic items. Call once before searching. Private mail is gated (cloud-safe).",
    "inputSchema" -> <|"type" -> "object", "properties" -> <||>, "required" -> {}|>|>,
  <|"name" -> "sourcevault_mail_search_threads",
    "description" -> "Search general-mail threads (quote/subject-connected mail sessions) by query (Japanese or English). Returns session id, subject, score, snippet. Use sourcevault_mail_thread for a session's digest. Private/third-party mail is excluded (cloud-safe release gate).",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "query" -> <|"type" -> "string", "description" -> "Search query. A site: filter takes a " <>
          "bare domain only (site:example.com) — adding a path makes the query match nothing."|>,
        "limit" -> <|"type" -> "integer", "description" -> "Max threads (default 10)."|>|>,
      "required" -> {"query"}|>|>,
  <|"name" -> "sourcevault_mail_thread",
    "description" -> "Get one general-mail session detail: subject, mail count, topics, a deterministic digest that separates the CURRENT session conclusion from HISTORICAL references (past mails cited as evidence / template / annual reuse). session id looks like 'svmailsess:...' (from sourcevault_mail_search_threads). Private sessions return Released=false.",
    "inputSchema" -> <|"type" -> "object",
      "properties" -> <|
        "session" -> <|"type" -> "string", "description" -> "The svmailsess:... id."|>|>,
      "required" -> {"session"}|>|>
  };

(* ---- text content helper ---- *)
iMCPText[s_String] := <|"content" -> {<|"type" -> "text", "text" -> s|>}, "isError" -> False|>;
iMCPError[s_String] := <|"content" -> {<|"type" -> "text", "text" -> s|>}, "isError" -> True|>;

(* structured な連想を JSON-safe text block にして返す (structuredJson 用)。
   ExportString[..,"RawJSON"] は日本語 Windows ($CharacterEncoding=ShiftJIS) で日本語を
   「UTF-8 バイト→Latin-1 codepoint」に展開した String を返すため、そのまま "text" に
   載せると transport 側 (iSMWriteJSON の ExportByteArray) の再エンコードで二重 UTF-8 化
   する (SourceVault.wl Stage 9 P1 Step 4 utf8fix と同病理)。ExportByteArray →
   ByteArrayToString["UTF-8"] で正しい codepoint の String に戻してから返す。 *)
iMCPJSONText[expr_] := Module[{ba, s},
  ba = Quiet @ ExportByteArray[iSVJSONSafe[expr], "RawJSON", "Compact" -> True];
  s = If[ByteArrayQ[ba], Quiet @ Check[ByteArrayToString[ba, "UTF-8"], $Failed], $Failed];
  If[StringQ[s], iMCPText[s], iMCPError["JSON encode failed"]]];

iMCPFormatResults[results_List] := StringRiffle[
  MapIndexed[Function[{r, i},
    ToString[First[i]] <> ". " <> ToString @ Lookup[r, "Title", ""] <> "\n   " <>
      ToString @ Lookup[r, "Url", ""] <> "\n   " <>
      StringTake[ToString @ Lookup[r, "Snippet", ""], UpTo[200]]],
    results], "\n"];

(* ---- 取得済み WebDocument 本文の解放 (2026-07-28) ----
   これが無かったため fetchPages は取得コストだけ払って本文が誰にも届かず、
   モデルは「1916 chars ある」とだけ告げられて中身を貰えず、クエリを変えて
   延々と検索し直していた (LM Studio 実測: 同一質問で web_search 10 回超のループ)。
   本文は B3 の per-result release gate を必ず通す。web snapshot は Privacy.Level を
   持たない (=非数値) のが通常なので実際にはほぼ Permit だが、
     - 監査線 (mcp_calls の ReleasedURIs / Decision) に本文解放が載る
     - 将来 web snapshot に privacy level を付けたら即座に効く
   という二点のために素通しにはしない。blob 読み出し (SourceVaultReadBlob) は
   main kernel storage primitive なので MCP へは公開せず、ここで gate 済みの
   1 文書ぶんの clean text に変換してからテキストとして返す。 *)

$iMCPWebPreviewChars = 1000;    (* job_result に載せる各文書のプレビュー上限 *)
$iMCPWebBodyChars = 20000;      (* get_document で返す本文上限 *)

iMCPWebDocURI[doc_Association] := With[
  {ref = Lookup[doc, "SnapshotRef", Missing[]], h = Lookup[doc, "ContentHash", Missing[]]},
  Which[StringQ[ref], ref, StringQ[h], "sv://web/" <> h, True, Missing["NoURI"]]];

(* WebDocument (job の Documents 要素 or snapshot 本体) を gate にかける。
   Privacy.Level は snapshot 側に在れば拾う (無ければ Missing = 非数値 = 通過)。 *)
iMCPWebGate[doc_Association, args_Association] := Module[{result, accessRequest},
  result = <|
    "URI" -> iMCPWebDocURI[doc], "Kind" -> "WebDocument",
    "Privacy" -> <|"Level" -> Lookup[Lookup[doc, "Privacy", <||>], "Level",
      Lookup[doc, "AccessLevel", Missing[]]]|>,
    "Metadata" -> <|"AccessTags" -> Lookup[doc, "AccessTags", {}]|>|>;
  (* scope は search/get と同じ解決を通す。ここを省くと未タグ material の既定が
     MetadataOnly になり、公開 web 本文まで Screen で落ちる (§2.6 の非破壊既定は
     iSVResolveScopeForRequest 側の Untagged -> "Allow")。 *)
  accessRequest = SourceVaultNormalizeAccessRequest[<|
    "Action" -> "Get", "Principal" -> SourceVaultNormalizePrincipal[args],
    "ReleaseContext" -> Lookup[Lookup[args, "scope", <||>], "releaseContext", None],
    "AccessLevel" -> Lookup[Lookup[args, "filters", <||>], "accessLevelMax", Automatic],
    "ScopePolicy" -> iSVResolveScopeForRequest[args, Lookup[args, "scope", <||>], Automatic],
    "RequestedKinds" -> {"web"}|>];
  <|"Result" -> result, "Gate" -> SourceVaultMCPReleaseGate[result, accessRequest]|>];

(* clean text を上限つきで取り出す。CleanTextRef が読めないときは
   fetch 時に載る CleanTextPreview (300字) に縮退する。 *)
iMCPWebCleanText[doc_Association, maxChars_Integer] := Module[{ref, blob, text},
  ref = Lookup[doc, "CleanTextRef", Missing[]];
  text = If[StringQ[ref],
    blob = Quiet @ Check[SourceVault`SourceVaultReadBlob[ref], $Failed];
    If[AssociationQ[blob] && ByteArrayQ[Lookup[blob, "Bytes", Null]],
      Quiet @ Check[ByteArrayToString[blob["Bytes"], "UTF-8"], $Failed], $Failed],
    $Failed];
  If[! StringQ[text], text = ToString @ Lookup[doc, "CleanTextPreview", ""]];
  If[! StringQ[text], text = ""];
  If[StringLength[text] > maxChars,
    StringTake[text, maxChars] <> "\n…(truncated; " <> ToString[StringLength[text]] <>
      " chars total, use sourcevault_get_document for more)",
    text]];

(* job_result 用: 1 文書ぶんの表示ブロック (ref + プレビュー本文、または不解放理由) *)
iMCPWebDocBlock[doc_Association, args_Association] := Module[{g, uri},
  g = iMCPWebGate[doc, args];
  uri = iMCPWebDocURI[doc];
  "- " <> ToString @ Lookup[doc, "Title", Lookup[doc, "Url", "?"]] <> " [" <>
  ToString @ Lookup[doc, "ExtractionStatus", "?"] <> ", " <>
  ToString @ Lookup[doc, "CleanTextLength", 0] <> " chars]\n" <>
  "  url: " <> ToString @ Lookup[doc, "Url", "?"] <> "\n" <>
  If[StringQ[uri], "  ref: " <> uri <> "\n", ""] <>
  Which[
    MemberQ[{"Denied", "Pending"}, ToString @ Lookup[doc, "ExtractionStatus", ""]],
      "  guard: " <> ToString @ Lookup[doc, "Message", Lookup[doc, "Reason", "denied by the SourceVault web guard"]],
    Lookup[Lookup[g, "Gate", <||>], "Decision", "Deny"] === "Permit",
      "  text: " <> iMCPWebCleanText[doc, $iMCPWebPreviewChars],
    True,
      "  released=false (" <>
        StringRiffle[ToString /@ Lookup[Lookup[g, "Gate", <||>], "Why", {}], ", "] <> ")"]];

(* web 本文解放の監査記録 (gate を通って実際に本文を出した URI だけ載せる) *)
iMCPRecordWebRelease[tool_String, args_Association, gated_List] :=
  Quiet @ SourceVaultRecordMCPCall[<|
    "Tool" -> tool,
    "JobId" -> Lookup[args, "jobId", Missing[]],
    "ReleasedURIs" -> Cases[Lookup[Lookup[#, "Result", <||>], "URI", Missing[]] & /@
      Select[gated, Lookup[Lookup[#, "Gate", <||>], "Decision", ""] === "Permit" &], _String],
    "ReleasedProjection" -> "body",
    "MaxReleasedPrivacy" -> 0.0,
    "Decision" -> If[AnyTrue[gated, Lookup[Lookup[#, "Gate", <||>], "Decision", ""] === "Permit" &],
      "Permit", "Redacted"],
    "LinkConfidence" -> If[StringQ[Lookup[args, "jobId", Null]], "Explicit", "Heuristic"]|>];

(* MCP 経由の最小 provenance (spec v6 §9.3) *)
iMCPProvenance[args_Association] := <|
  "InitiationType" -> "MCPIngest",
  "RequestChannel" -> "MCP",
  "UrlOrigin" -> "SearchResult",
  "UserSpecifiedUrl" -> "Unknown",
  "Actor" -> <|"Type" -> "MCPClient",
    "ClientName" -> Lookup[args, "_mcpClient", "LM Studio"]|>|>;

(* ---- OOPS メールスレッド検索 (thin wrapper over SourceVault_oopsseed) ----
   全コーパス (161 ファイル / 数千 session) を service カーネルで on-demand build すると
   重すぎる (session index = per-session TopicEnrichment)。既定は最新 1 ファイルの bounded
   scope に絞る ($svOOPSMCPScope で拡張可)。SourceVaultOOPSEnsureLoaded は冪等なので、この
   scope で先にロードしておけば SearchThreads/Thread が内部で呼ぶ引数なし EnsureLoaded[] は
   no-op になる (既定 All での全ロードを回避)。 *)
If[! ListQ[SourceVault`$svOOPSMCPScope],
  SourceVault`$svOOPSMCPScope = {"oops 200506.txt"}];

iSVOOPSMCPEnsureLoaded[] := Module[{st},
  st = SourceVault`SourceVaultOOPSEnsureLoaded["MailFiles" -> SourceVault`$svOOPSMCPScope];
  If[AssociationQ[st], Append[st, "Scope" -> SourceVault`$svOOPSMCPScope], st]];

(* ---- tool 実行 ---- *)
(* I-01 (03 v0.4 §6.1、2026-11-09): 主体の束縛点 (3) MCP。主体は接続経路で決める: SourceVaultMCPDispatch
   (proxy -> service の command queue) 経由なら Channel "MCP:dispatch"、カーネル内から直接呼ばれたら "MCP:direct"。
   _mcpClient の自己申告は ClaimedClient として記録するだけで、主体の判定には使わない (02 C1・C2)。
   既に Model (claudecode の tool loop) / OwnerCode (NBExecuteHeldExpr) / OwnerFE が束縛されているカーネル内呼び出しは
   そのまま (呼び出し元の束縛点が正)。未束縛と Service hook の中からの呼び出しは MCP に束縛する
   (service の権限を MCP クライアントに渡さない)。 *)
If[! ValueQ[$iSVMCPDispatchChannel], $iSVMCPDispatchChannel = None];
iSVMCPBoundPrincipalKind[] := Module[{p},
  p = If[ValueQ[SourceVault`$SourceVaultPrincipal], SourceVault`$SourceVaultPrincipal, Missing[]];
  If[AssociationQ[p], Lookup[p, "Kind", Missing[]], Missing[]]];
iSVMCPPrincipal[args_Association] := <|"Kind" -> "MCP",
  "Channel" -> If[StringQ[$iSVMCPDispatchChannel], $iSVMCPDispatchChannel, "MCP:direct"],
  "ClaimedClient" -> Lookup[args, "_mcpClient", Missing["NotClaimed"]],
  "SessionId" -> Lookup[args, "sessionId", Missing[]], "Ticket" -> Missing[]|>;
SourceVaultMCPCallTool[name_String, args_Association] :=
  If[MemberQ[{"Model", "OwnerCode", "OwnerFE"}, iSVMCPBoundPrincipalKind[]],
    iSVMCPCallToolRecorded[name, args],
    Block[{SourceVault`$SourceVaultPrincipal = iSVMCPPrincipal[args]}, iSVMCPCallToolRecorded[name, args]]];

(* Inc2 (03 v0.4 §6.2、2026-11-10 第 4 週): tools/call 1 回の記録点。本体の間、供給点 (SourceVaultProvServed) の ActivityId を集め、
   本体が返ったら Execute Activity (ツール名・引数の鍵付き digest・結果の SHA-256 (放出 PL < 0.5 のみ)・判定・CallId・結果に含めた Entity) を
   SourceVaultProvRecordToolCall (SourceVault_integrity.wl) に渡す。provenance / integrity 未ロードなら何もしない。記録の失敗は本体の結果を変えない。
   mcp_calls の adapter は ExternalRefs の CallId を見て補完専用 (無い分だけ) になる。 *)
If[! ValueQ[$iSVMCPLastCallId], $iSVMCPLastCallId = None];
If[! ValueQ[$iSVMCPLastMaxPL], $iSVMCPLastMaxPL = Null];
iSVMCPCallToolRecorded[name_String, args_Association] :=
  Block[{SourceVault`ProvenancePrivate`$iProvServedCollector = {}, $iSVMCPLastCallId = None, $iSVMCPLastMaxPL = Null, $iSVMCPIntegrityWithheld = 0,
         $iSVMCPLastOutPL = Null, $iSVMCPLastOutEmpty = False},
    Module[{r = iSVMCPCallToolBodyPrefetched[name, args]},
      If[Length[DownValues[SourceVault`SourceVaultProvRecordToolCall]] > 0,
        Quiet @ Check[SourceVault`SourceVaultProvRecordToolCall[name, args, r, "CallId" -> $iSVMCPLastCallId,
          "ServedActivityIds" -> SourceVault`ProvenancePrivate`$iProvServedCollector, "MaxReleasedPrivacy" -> $iSVMCPLastMaxPL], Null]];
      (* 03 v0.4 §9.2 (2026-11-10 Inc3): 1 件を返すツールで、その版が隔離中・利用不可 (検索フィルタ、Purpose RAG) なら応答を差し替える *)
      If[$iSVMCPIntegrityWithheld > 0 && MemberQ[$iSVMCPSingleItemTools, name],
        r = iMCPError["The requested item is quarantined or not usable for automatic use (03 v0.4 9.2); it was withheld. Ask the owner to review it."]];
      (* W1 (文書 11 §5.1): 呼び出し元 (ツールループ) が返し口を Block していれば、モデルに渡した中身の PL を返す。
         見積もりに失敗したら 0.5 (fail-closed)。 *)
      If[AssociationQ[SourceVault`$SourceVaultMCPCallReport],
        SourceVault`$SourceVaultMCPCallReport = Quiet @ Check[iSVMCPCallReport[name, r],
          <|"Tool" -> name, "ObservedPL" -> 0.5, "Error" -> "ReportFailed"|>]];
      r]];
(* 2026-12-24: 本体が作業用カーネルで済んでいれば、その応答と、記録に要る値 (呼び出し番号・PL・配った項目) を引き取る *)
iSVMCPCallToolBodyPrefetched[name_String, args_Association] := Module[
  {p = If[MemberQ[$iSVMCPWorkerBodyTools, name], iSVMCPPrefetchGet[iSVMCPWorkKey["Body", name, args]], Missing[]]},
  Which[
    ! AssociationQ[p], iSVMCPCallToolBody[name, args],
    KeyExistsQ[p, "Failed"],
      iMCPError[name <> " did not finish in the background (" <> ToString[p["Failed"]] <>
        "). This is not a no-match result. Continue without it, or retry once with a narrower request."],
    True,
      $iSVMCPLastCallId = Lookup[p, "CallId", None]; $iSVMCPLastMaxPL = Lookup[p, "MaxPL", Null];
      $iSVMCPLastOutPL = Lookup[p, "OutPL", Null]; $iSVMCPLastOutEmpty = TrueQ[Lookup[p, "OutEmpty", False]];
      $iSVMCPIntegrityWithheld = Replace[Lookup[p, "Withheld", 0], Except[_Integer] -> 0];
      SourceVault`ProvenancePrivate`$iProvServedCollector = Replace[Lookup[p, "Served", {}], Except[_List] -> {}];
      Lookup[p, "Result", iMCPError["empty background result"]]]];
$iSVMCPSingleItemTools = {"sourcevault_get", "sourcevault_get_document", "sourcevault_fs_read", "sourcevault_directive_body", "sourcevault_directives"};

(* W1 (文書 11 §5.1、2026-11-12): tools/call 1 回が文脈へ渡した中身の PL を呼び出し元 (ツールループ) へ返す。
   G1: 以前はループの開始時の申告だけで文脈 PL が決まり、ループの途中でメールを読んでもその後の検索・取得は低い PL で判定された。
   MaxReleasedPrivacy (released projection の PL) は search / get / kb_answer では付くが、メール・OOPS のツールは件の PL を
   返さず 0 で記録されていた。そこでツールごとの下限を足す (既定の値は usage)。 *)
If[! ValueQ[SourceVault`$SourceVaultMCPCallReport], SourceVault`$SourceVaultMCPCallReport = None];
If[! AssociationQ[SourceVault`$SourceVaultMCPToolReadFloorPL],
  SourceVault`$SourceVaultMCPToolReadFloorPL = <|
    "sourcevault_mail_thread" -> 0.7, "sourcevault_mail_search_threads" -> 0.7,
    "sourcevault_oops_thread" -> 0.5, "sourcevault_oops_search_threads" -> 0.5|>];
If[Length[DownValues[NBAccess`NBRegisterApprovalSetSymbols]] > 0,
  Quiet @ NBAccess`NBRegisterApprovalSetSymbols[{"$SourceVaultMCPToolReadFloorPL"}]];
If[! ValueQ[$iSVMCPLastOutPL], $iSVMCPLastOutPL = Null];
If[! ValueQ[$iSVMCPLastOutEmpty], $iSVMCPLastOutEmpty = False];
(* iSVMCPCallToolBody の Switch にある組み込みツール (表に無ければ下限 0)。これ以外 (外部登録) は 0.5 *)
$iSVMCPBuiltinToolNames = {
  "sourcevault_web_search", "sourcevault_submit_web_search", "sourcevault_job_status", "sourcevault_job_result",
  "sourcevault_get_document", "sourcevault_catalog", "sourcevault_runtime_capabilities", "sourcevault_search",
  "sourcevault_kb_answer", "sourcevault_slidedeck", "sourcevault_get", "sourcevault_request_access",
  "sourcevault_access_status", "sourcevault_feedback_submit", "sourcevault_orchestrator_help",
  "sourcevault_orchestrator_subtask", "sourcevault_deposit", "sourcevault_fs_list", "sourcevault_fs_read",
  "sourcevault_directives", "sourcevault_directive_body", "sourcevault_commit_log", "sourcevault_workflow_write",
  "sourcevault_oops_status", "sourcevault_oops_search_threads", "sourcevault_oops_thread",
  "sourcevault_mail_status", "sourcevault_mail_search_threads", "sourcevault_mail_thread"};
iSVMCPToolFloorPL[name_String] := Module[{t = SourceVault`$SourceVaultMCPToolReadFloorPL, v},
  v = If[AssociationQ[t], Lookup[t, name, Missing[]], Missing[]];
  Which[NumericQ[v], Clip[N[v], {0., 1.}], MemberQ[$iSVMCPBuiltinToolNames, name], 0., True, 0.5]];
iSVMCPToolFloorPL[_] := 0.5;
(* 結果そのものに付いた PL: fs_read / fs_list の PrivacyLevel (Status OK のときだけ。拒否のときの値は出していない中身の PL)、
   kb_answer の MaxPrivacyLevel (1 件以上のとき) *)
iSVMCPOutSelfPL[out_Association] := Module[{st = ToString @ Lookup[out, "Status", ""], p = Lookup[out, "PrivacyLevel", None],
    m = Lookup[out, "MaxPrivacyLevel", None], c = Lookup[out, "Count", 1]},
  Clip[Max[0., If[st === "OK" && NumericQ[p], N[p], 0.], If[NumericQ[m] && ! (IntegerQ[c] && c <= 0), N[m], 0.]], {0., 1.}]];
iSVMCPOutSelfPL[_] := 0.;
iSVMCPCallReport[name_String, r_] := Module[{err, rel, own, empty, floor},
  err = ! AssociationQ[r] || TrueQ[Lookup[r, "isError", False]];
  rel = If[NumericQ[$iSVMCPLastMaxPL], N[$iSVMCPLastMaxPL], 0.];
  own = If[NumericQ[$iSVMCPLastOutPL], N[$iSVMCPLastOutPL], 0.];
  empty = TrueQ[$iSVMCPLastOutEmpty];
  floor = If[empty, 0., iSVMCPToolFloorPL[name]];
  <|"Tool" -> name, "ObservedPL" -> If[err, 0., Clip[Max[rel, own, floor], {0., 1.}]],
    "MaxReleasedPrivacy" -> rel, "SelfPL" -> own, "FloorPL" -> floor, "Empty" -> empty, "Error" -> err|>];
If[! IntegerQ[$iSVMCPIntegrityWithheld], $iSVMCPIntegrityWithheld = 0];
(* 検索フィルタ (MCP の候補は Purpose RAG に固定、主体 MCP)。SourceVault_integrity.wl 未ロードなら全部残す。fail-closed の Failure なら全部除く *)
iSVMCPIntegrityKeep[name_String, items_List] := If[items === {} || Length[DownValues[SourceVault`SourceVaultIntegrityRetrievalFilter]] === 0, items,
  With[{f = Quiet @ Check[SourceVault`SourceVaultIntegrityRetrievalFilter[items, "Purpose" -> "RAG", "SupplyPoint" -> "mcp:" <> name,
      "KeyFunction" -> Function[it, <|"LogicalRefs" -> Select[{Lookup[it, "SnapshotRef", None], Lookup[it, "Path", None]}, StringQ[#] && # =!= "" &],
        "BlobIds" -> Select[{With[{h = Lookup[it, "ContentHash", None]}, If[StringQ[h] && StringMatchQ[h, RegularExpression["^(sha256:)?[0-9a-f]{64}$"]],
          "blob:sha256:" <> StringReplace[h, "sha256:" -> ""], None]]}, StringQ]|>]], items]},
    Which[ListQ[f], f, FailureQ[f], {}, True, items]]];

(* 供給点 (MCP 側): search / get / kb_answer (Context)、fs_read / get_document / directive_body (Quote)、directives (Instruction) が
   文脈へ渡したものを ServedToContext として記録する。渡した本文 (Text / Body / Snippet / Summary) が内容、無ければ ContentHash を申告 *)
iSVMCPProvRole[name_String] := Which[
  MemberQ[{"sourcevault_fs_read", "sourcevault_get_document", "sourcevault_directive_body"}, name], "Quote",
  name === "sourcevault_directives", "Instruction",
  True, "Context"];
iSVMCPProvSpec[item_Association] := Module[{uri, text, hash, pl},
  uri = SelectFirst[{Lookup[item, "URI", None], Lookup[item, "Uri", None], Lookup[item, "ObjectURI", None], Lookup[item, "SnapshotRef", None],
    Lookup[item, "SourceId", None], Lookup[item, "Path", None]}, StringQ[#] && # =!= "" &, None];
  text = SelectFirst[{Lookup[item, "Text", None], Lookup[item, "Body", None], Lookup[item, "Snippet", None], Lookup[item, "Summary", None]}, StringQ[#] && # =!= "" &, None];
  hash = SelectFirst[{Lookup[item, "ContentHash", None], Lookup[item, "Digest", None], Lookup[item, "Hash", None]}, StringQ[#] && # =!= "" &, ""];
  pl = Lookup[item, "PrivacyLevel", Automatic];
  Join[<|"Kind" -> "PrimarySource", "LogicalRef" -> uri, "PrivacyLevel" -> If[NumericQ[pl], pl, Automatic],
    "Refs" -> DeleteCases[<|"URI" -> uri, "SourceId" -> With[{s = Lookup[item, "SourceId", None]}, If[StringQ[s], s, Null]],
      "Kind" -> With[{k = Lookup[item, "Kind", None]}, If[StringQ[k], k, Null]]|>, Null],
    "Context" -> <|"Channel" -> "MCP"|>|>,
    If[StringQ[text], <|"Content" -> text, "ContentKind" -> "Text"|>, <|"ClaimedContentHash" -> hash|>]]];
iSVMCPProvServed[name_String, out_] := Quiet @ Check[
  If[Length[DownValues[SourceVault`SourceVaultProvServed]] > 0,
    Module[{items},
      items = Which[
        AssociationQ[out] && ListQ[Lookup[out, "Results", None]], Select[out["Results"], AssociationQ],
        AssociationQ[out] && AssociationQ[Lookup[out, "Result", None]] && TrueQ[Lookup[out, "Released", True]], {out["Result"]},
        AssociationQ[out] && ListQ[Lookup[out, "Items", None]], Select[out["Items"], AssociationQ],
        AssociationQ[out] && MemberQ[{"OK", "Succeeded"}, ToString @ Lookup[out, "Status", Lookup[out, "ExtractionStatus", "OK"]]] &&
          (StringQ[Lookup[out, "Text", None]] || StringQ[Lookup[out, "Body", None]] || StringQ[Lookup[out, "ContentHash", None]]), {out},
        True, {}];
      (* Inc3: 隔離中・利用不可の版は文脈へ渡さない (1 件を返すツールは iSVMCPCallToolRecorded が応答を差し替える) *)
      With[{kept = iSVMCPIntegrityKeep[name, items]},
        If[Length[kept] < Length[items], $iSVMCPIntegrityWithheld += Length[items] - Length[kept]];
        items = kept];
      If[items =!= {},
        SourceVault`SourceVaultProvServed[iSVMCPProvSpec /@ items, "SupplyPoint" -> "mcp:" <> name, "Role" -> iSVMCPProvRole[name], "Channel" -> "MCP"]]]], Null];
iSVMCPProvServed[___] := Null;

(* A-4 (02 v1.2 §7.1, 2026-11-09): job 側の SourceVaultWebSearch に関所を再問い合わせさせない印は True ではなく、
   webingest が発行する内部 token (query と関所の判定 LogEventId に HMAC で束縛、15 分)。任意の呼び出しの
   "GuardChecked" -> True では飛ばせない。webingest 未ロードなら False (job 側で fail-closed)。 *)
iSVMCPGuardCheckedToken[query_String, guard_Association] :=
  If[Length[DownValues[SourceVault`WebIngestPrivate`iWebGuardCheckedToken]] > 0,
    Quiet @ Check[SourceVault`WebIngestPrivate`iWebGuardCheckedToken[query, guard], False], False];
iSVMCPGuardCheckedToken[___] := False;

iSVMCPCallToolBody[name_String, args_Association] := Module[{prov, r},
  (* A-1 最小形: 無効ツールは実行せず、拒否を記録して返す (tools/list に無くても名前指定で来る) *)
  If[iSVMCPDisabledToolQ[name], Return[iSVMCPDenyDisabledTool[name, args], Module]];
  prov = iMCPProvenance[args];
  Switch[name,
    "sourcevault_web_search",
      r = SourceVault`SourceVaultWebSearch[Lookup[args, "query", ""],
        "MaxResults" -> Lookup[args, "maxResults", 10],
        "RequestChannel" -> "MCP", "InitiationType" -> "MCPIngest",
        (* SearchRun の監査記録に MCP クライアント識別を残す (Actor=MCPClient) *)
        "Actor" -> Lookup[prov, "Actor", Automatic]];
      If[FailureQ[r],
        If[r[[1]] === "WebAccessGuard",
          (* 関所 (SourceVault_webguard) の Pending / Deny はモデルへの次の行動指示としてそのまま返す *)
          iMCPError[ToString @ Lookup[r[[2]], "MessageTemplate", "Denied by the SourceVault web guard."]],
          (* 2026-11-12: SearXNG に届かないときも、検索の障害として理由と次の手段を返す (webingest の iWebSearchFailureNote) *)
          With[{fn = If[Length[DownValues[SourceVault`WebIngestPrivate`iWebSearchFailureNote]] > 0,
              Quiet @ Check[SourceVault`WebIngestPrivate`iWebSearchFailureNote[r], ""], ""]},
            iMCPError[If[StringQ[fn] && fn =!= "", fn, "Search failed: " <> ToString[r]]]]],
        (* 2026-11-12 (文書 12 §6): 「0 件」と「検索の障害」を分けて伝える。先の検索エンジンがすべて応答しないとき
           (BackendStatus EnginesUnresponsive) は、0 件の結果ではなく障害として返す。以前は "Found 0 results" だけで、
           モデルは情報が無いと受け取り、URL を推測して記憶から答えた。文面は webingest の iWebSearchBackendNote。 *)
        Module[{note, st = ToString @ Lookup[r, "BackendStatus", "OK"]},
          note = If[Length[DownValues[SourceVault`WebIngestPrivate`iWebSearchBackendNote]] > 0,
            Quiet @ Check[SourceVault`WebIngestPrivate`iWebSearchBackendNote[r], ""], ""];
          If[! StringQ[note], note = ""];
          If[st === "EnginesUnresponsive" && note =!= "",
            iMCPError[note],
            iMCPText["Found " <> ToString @ Lookup[r, "ResultCount", 0] <> " results for \"" <>
              Lookup[args, "query", ""] <> "\"" <> If[note =!= "", ". " <> note, ""] <> ":\n\n" <>
              iMCPFormatResults[Lookup[r, "Results", {}]]]]]],
    "sourcevault_submit_web_search",
      (* 関所 (SourceVault_webguard): query は job (サブカーネル, FE 無し) に入る前に service 側で通し、
         job 内の SourceVaultWebSearch には GuardChecked で二重問い合わせさせない。関所未ロード時は
         GuardChecked を立てず、job 側の iWebGuardGate が fail-closed で LLM 主体を止める。 *)
      Module[{gq = Length[DownValues[SourceVault`SourceVaultWebGuardCheck]] > 0, g},
        g = If[gq,
          Quiet @ Check[SourceVault`SourceVaultWebGuardCheck[<|"Kind" -> "Search",
            "Query" -> Lookup[args, "query", ""], "Actor" -> Lookup[prov, "Actor", <||>], "Channel" -> "MCP"|>],
            <|"Decision" -> "Deny", "Message" -> "SourceVault web guard failed; access denied (fail-closed)."|>],
          <|"Decision" -> "Allow"|>];
        If[Lookup[g, "Decision", "Deny"] =!= "Allow",
          Return[iMCPError[ToString @ Lookup[g, "Message", "Denied by the SourceVault web guard."]], Module]];
        r = SourceVault`SourceVaultWebSearchSubmit[<|
          "Query" -> Lookup[args, "query", ""],
          "MaxResults" -> Lookup[args, "maxResults", 10],
          "FetchPages" -> TrueQ[Lookup[args, "fetchPages", False]],
          "MaxFetch" -> Lookup[args, "maxFetch", 3],
          "GuardChecked" -> If[gq, iSVMCPGuardCheckedToken[Lookup[args, "query", ""], g], False],
          (* V11 (文書 12 の 8.18 節): 関所が「検索エンジンだけ」と決めた検索は、job でも送り先を絞る *)
          "Engines" -> If[Lookup[g, "SearchRoute", None] === "EnginesOnly", Replace[Lookup[g, "SearchEngines", {}], Except[_List] -> {}], Automatic],
          "RequestChannel" -> "MCP", "InitiationType" -> "MCPIngest",
        (* SearchRun にも MCP Actor を通す ("Actor" は SourceVaultWebSearch のオプションなので
           iWebRunSearchJob の FilterRules で SearchRun の provenance に乗る)。
           "Provenance" は文書 fetch (WebDocument) 側の provenance。 *)
        "Actor" -> Lookup[prov, "Actor", Automatic],
        "Provenance" -> prov|>];
        If[! AssociationQ[r], iMCPError["Submit failed: " <> ToString[r]],
          iMCPText["Submitted job " <> ToString @ Lookup[r, "JobId", "?"] <>
            " (status: " <> ToString @ Lookup[r, "Status", "?"] <>
            "). Use sourcevault_job_result with this jobId to get results."]]],
    "sourcevault_job_status",
      r = SourceVault`SourceVaultWebJobStatus[Lookup[args, "jobId", ""]];
      iMCPText["Job " <> ToString @ Lookup[r, "JobId", "?"] <> ": " <> ToString @ Lookup[r, "Status", "?"]],
    "sourcevault_job_result",
      r = SourceVault`SourceVaultWebJobResult[Lookup[args, "jobId", ""]];
      Which[
        ! TrueQ[Lookup[r, "Ready", False]],
          iMCPText["Job not ready: " <> ToString @ Lookup[r, "Status", "?"]],
        Lookup[r, "Status", ""] === "Failed",
          iMCPError["Job failed: " <> ToString @ Lookup[r, "FailureReason", "?"]],
        True,
          Module[{res = Lookup[r, "Result", <||>], docs},
            docs = Select[Lookup[res, "Documents", {}], AssociationQ];
            (* 本文プレビューを載せる (gate 経由)。ここで本文が返らないと、
               モデルは取得したページの中身を永久に見られない。 *)
            If[docs =!= {}, iMCPRecordWebRelease["sourcevault_job_result", args,
              iMCPWebGate[#, args] & /@ docs]];
            iMCPText["Results (" <> ToString @ Lookup[res, "ResultCount", 0] <> "):\n\n" <>
              iMCPFormatResults[Lookup[res, "Results", {}]] <>
              If[docs =!= {},
                "\n\nFetched documents (" <> ToString[Length[docs]] <> "):\n" <>
                  StringRiffle[iMCPWebDocBlock[#, args] & /@ docs, "\n\n"],
                ""]]]],
    "sourcevault_get_document",
      Module[{ref = ToString @ Lookup[args, "snapshotRef", Lookup[args, "url", ""]], es},
        (* URL は searxng web_url_read 相当のライブ取得に落とす (2026-07-28)。
           sourcevault_web_search がモデルに渡すのは title/url/snippet だけなので、
           snapshot ref 必須のままだとモデルは検索結果の全 URL で "Document not found"
           を貰い、クエリを変えた再検索を永久に繰り返す (LM Studio 実測の堂々巡り。
           searxng MCP が成功したのは web_url_read が URL 直読みできるため)。
           fetch は通常の WebDocument ingest (snapshot/provenance/EvidenceGap/hook)
           を通し、本文は従来どおり下の release gate 経由でのみ出す。hook は対話
           応答内で走るので短く区切る (service ループ占有事故 2026-07-28 の再発防止)。 *)
        r = If[StringStartsQ[ref, "http://" | "https://", IgnoreCase -> True],
          Block[{SourceVault`$SourceVaultWebIngestHookTimeoutSeconds = 10},
            SourceVault`SourceVaultWebFetch[ref,
              "Provenance" -> prov, "TimeoutSeconds" -> 20]],
          SourceVault`SourceVaultLoadImmutableSnapshot[ref]];
        es = If[AssociationQ[r], ToString @ Lookup[r, "ExtractionStatus", ""], ""];
        Which[
          ! AssociationQ[r],
            iMCPError["Document not found: " <> ref <>
              " -- pass a snapshot ref printed by sourcevault_job_result, or an " <>
              "http(s) URL to fetch the page live."],
          MemberQ[{"Denied", "Pending"}, es],
            (* 関所 (SourceVault_webguard) の判定。文面はモデルへの次の行動指示を含む *)
            iMCPError[ToString @ Lookup[r, "Message",
              "Web access denied by the SourceVault web guard (" <> ToString @ Lookup[r, "Reason", "?"] <> ")."]],
          MemberQ[{"FetchFailed", "Failed", "Skipped"}, es],
            (* 本文が無い文書を「成功」で返すとモデルは空本文を延々読み直す。
               明示エラー + 再試行抑止の文言で次の行動 (別 URL) に誘導する。 *)
            iMCPError["No page text for " <> ToString @ Lookup[r, "Url", ref] <>
              " (" <> es <> ": " <>
              ToString @ Lookup[r, "Reason", Lookup[r, "ExtractionReason", "?"]] <>
              "). Do not retry this URL; use the search snippet or a different result."],
          True,
            Module[{g = iMCPWebGate[r, args]},
              iMCPRecordWebRelease["sourcevault_get_document", args, {g}];
              (* Inc2 (03 v0.4 §6.2 供給点): 放出した本文 (Quote) を ServedToContext として記録 (ContentHash = BlobId) *)
              If[Lookup[Lookup[g, "Gate", <||>], "Decision", "Deny"] === "Permit",
                iSVMCPProvServed["sourcevault_get_document", KeyTake[r, {"SnapshotRef", "ContentHash", "ExtractionStatus", "PrivacyLevel"}]]];
              iMCPText["WebDocument:\n  Url: " <> ToString @ Lookup[r, "Url", "?"] <>
                "\n  Title: " <> ToString @ Lookup[r, "Title", ""] <>
                "\n  ContentHash: " <> ToString @ Lookup[r, "ContentHash", "?"] <>
                If[StringQ[Lookup[r, "SnapshotRef", Null]],
                  "\n  SnapshotRef: " <> Lookup[r, "SnapshotRef"], ""] <>
                "\n  CleanTextLength: " <> ToString @ Lookup[r, "CleanTextLength", 0] <>
                "\n  ExtractionStatus: " <> ToString @ Lookup[r, "ExtractionStatus", "?"] <>
                If[Lookup[Lookup[g, "Gate", <||>], "Decision", "Deny"] === "Permit",
                  "\n\n" <> iMCPWebCleanText[r, $iMCPWebBodyChars],
                  "\n  released=false (" <>
                    StringRiffle[ToString /@ Lookup[Lookup[g, "Gate", <||>], "Why", {}], ", "] <> ")"]]]]],
    "sourcevault_catalog",
      iMCPJSONText[SourceVaultMCPCatalog[
        "IncludeUnavailable" -> TrueQ[Lookup[args, "includeUnavailable", True]]]],
    "sourcevault_runtime_capabilities",
      iMCPJSONText[SourceVaultMCPRuntimeCapabilities[args]],
    "sourcevault_search",
      Module[{out, fmt},
        out = SourceVaultMCPSearch[args, "Principal" -> SourceVaultNormalizePrincipal[args]];
        iSVRecordToolCall["sourcevault_search", args, out];
        fmt = Lookup[out, "Format", "compactText"];
        If[fmt === "structuredJson",
          iMCPJSONText[<|"count" -> Lookup[out, "Count", 0],
            "results" -> Lookup[out, "Results", {}],
            "warnings" -> Lookup[out, "Warnings", {}]|>],
          iMCPText["Found " <> ToString @ Lookup[out, "Count", 0] <> " result(s):\n\n" <>
            Lookup[out, "Rendered", ""] <>
            iSVFormatSearchWarnings[Lookup[out, "Warnings", {}]]]]],
    (* KB (Graph-RAG) 高速応答。索引はサービスカーネル常駐なので数十 ms で返る。
       KB 側で build 時 + request 時の release gate を通っているので、ここでは
       追加の adapter gate は掛けずに監査記録だけ行う。 *)
    "sourcevault_kb_answer",
      Module[{kbId, q, lim, out},
        q = ToString @ Lookup[args, "question", ""];
        If[StringLength[StringTrim[q]] === 0,
          Return[iMCPError["question is required."], Module]];
        kbId = With[{k = Lookup[args, "kb", Automatic]},
          If[StringQ[k] && StringLength[k] > 0, k, SourceVault`$SourceVaultKBDefaultId]];
        lim = With[{l = Lookup[args, "limit", 3]}, If[IntegerQ[l], Clip[l, {1, 10}], 3]];
        out = Quiet @ Check[
          SourceVault`SourceVaultKBAnswer[kbId, q, "Limit" -> lim,
            "SourceId" -> With[{s = Lookup[args, "sourceId", All]},
              If[StringQ[s] && StringLength[s] > 0, s, All]],
            "MaxContextCharacters" -> With[{m = Lookup[args, "maxContextCharacters", 1200]},
              If[IntegerQ[m], Clip[m, {200, 4000}], 1200]]],
          $Failed];
        Which[
          FailureQ[out],
            (* Failure は Association ではないので Lookup ではなく Part で読む *)
            iMCPError["Knowledge base \"" <> kbId <> "\" is not available: " <>
              ToString @ Quiet @ Check[out[[2]]["MessageTemplate"], ToString[out]] <>
              " Available: " <> ToString @ Quiet @ SourceVault`SourceVaultKBList[]],
          ! AssociationQ[out],
            iMCPError["Knowledge base lookup failed."],
          True,
            iSVRecordToolCall["sourcevault_kb_answer", args, out];
            iMCPJSONText[<|
              "kb" -> kbId, "route" -> Lookup[out, "Route", "?"],
              "count" -> Lookup[out, "Count", 0],
              "answerText" -> Lookup[out, "AnswerText", ""],
              "contextText" -> Lookup[out, "ContextText", ""],
              "citations" -> Lookup[out, "Citations", {}],
              "maxPrivacyLevel" -> Lookup[out, "MaxPrivacyLevel", Null],
              "elapsedMs" -> Lookup[out, "ElapsedMs", 0],
              "results" -> If[TrueQ[Lookup[args, "includeResults", False]],
                Lookup[out, "Results", {}], {}]|>]]],
    (* 発表登録簿 (SourceVault_slidedeck.wl)。read-only。gate は
       SourceVaultSlideDeckPresentationSpec 自身が fail-closed で行う。 *)
    "sourcevault_slidedeck",
      Module[{action, title, out},
        If[Length[DownValues[SourceVault`SourceVaultSlideDeckPresentationSpec]] === 0,
          Return[iMCPError["Slide deck registry is not available on this kernel."], Module]];
        action = ToLowerCase @ ToString @ Lookup[args, "action", "lookup"];
        If[action === "list",
          Return[iMCPJSONText[<|"decks" -> SourceVault`SourceVaultSlideDeckList[]|>], Module]];
        title = ToString @ Lookup[args, "title", ""];
        If[StringTrim[title] === "",
          Return[iMCPError["title is required for action=lookup (use action=list to enumerate)."],
            Module]];
        out = Quiet @ Check[
          SourceVault`SourceVaultSlideDeckPresentationSpec[StringTrim[title],
            "IncludeTalk" -> TrueQ[Lookup[args, "includeTalk", True]]], $Failed];
        If[! AssociationQ[out],
          iMCPError["Slide deck lookup failed for: " <> title],
          iSVRecordToolCall["sourcevault_slidedeck", args, out];
          iMCPJSONText[out]]],
    "sourcevault_get",
      Module[{out, fmt},
        out = SourceVaultMCPGet[Lookup[args, "uri", ""],
          "Principal" -> SourceVaultNormalizePrincipal[args],
          "AccessLevel" -> Lookup[Lookup[args, "filters", <||>], "accessLevelMax", Automatic],
          "ReleaseContext" -> Lookup[Lookup[args, "scope", <||>], "releaseContext", None],
          "View" -> Lookup[args, "view", Automatic],
          "Grant" -> With[{g = Lookup[args, "grant", None]}, If[AssociationQ[g], g, None]]];
        iSVRecordToolCall["sourcevault_get", args, out];
        fmt = Lookup[Lookup[args, "return", <||>], "format", "structuredJson"];
        If[fmt === "compactText",
          iMCPText[
            "URI: " <> ToString @ Lookup[out, "URI", "?"] <>
            "\nFound: " <> ToString @ Lookup[out, "Found", False] <>
            "  Released: " <> ToString @ Lookup[out, "Released", False] <>
            If[TrueQ[Lookup[out, "Released", False]],
              "\n" <> SourceVaultRenderSearchResults[{Lookup[out, "Result", <||>]}, "compactText"],
              (* V10 (文書 12 の 5.3 節): 止めたときは、理由・形・次に取れる手段を書く *)
              With[{t = iSVDeniedText[out]}, If[t === "", "", "\n" <> t]] <>
              "\nWhy: " <> ToString @ Lookup[out, "Why", {}]] <>
            "\nrequiresGrantFor: " <> ToString @ Lookup[out, "RequiresGrantFor", {}]],
          (* structuredJson: AccessRequest は内部情報なので返却から落とす *)
          iMCPJSONText[KeyDrop[out, "AccessRequest"]]]],
    "sourcevault_request_access",
      iMCPJSONText[SourceVaultMCPRequestAccess[<|
        "Principal" -> SourceVaultNormalizePrincipal[args],
        "Action" -> Lookup[args, "action", "ReadBody"],
        "ObjectRefs" -> Lookup[args, "objectRefs", {}],
        "Kinds" -> Lookup[args, "kinds", {}],
        "Fields" -> Lookup[args, "fields", {}],
        "Sink" -> Lookup[args, "sink", "LocalOnly"],
        "RequestedAccessLevel" -> Lookup[args, "accessLevelMax", Missing[]],
        "ReleaseContext" -> Lookup[Lookup[args, "scope", <||>], "releaseContext", None],
        "Purpose" -> Lookup[args, "purpose", ""]|>]],
    "sourcevault_access_status",
      iMCPJSONText[SourceVaultMCPAccessStatus[ToString @ Lookup[args, "requestId", ""]]],
    "sourcevault_feedback_submit",
      iMCPJSONText[SourceVaultMCPSubmitFeedback[<|
        "Principal" -> SourceVaultNormalizePrincipal[args],
        "Kind" -> Lookup[args, "kind", "SessionNote"],
        "SessionId" -> Lookup[args, "sessionId", "Unknown"],
        "Payload" -> <|"Text" -> Lookup[args, "text", ""], "Goal" -> Lookup[args, "goal", Missing[]],
          "EvidenceRefs" -> Lookup[args, "evidenceRefs", {}]|>|>]],
    "sourcevault_orchestrator_help",
      iMCPJSONText[SourceVaultMCPSubmitFeedback[<|
        "Principal" -> SourceVaultNormalizePrincipal[args], "Kind" -> "HelpRequest",
        "SessionId" -> Lookup[args, "sessionId", "Unknown"],
        "Payload" -> <|"Text" -> Lookup[args, "text", ""], "Goal" -> Lookup[args, "goal", Missing[]],
          "EvidenceRefs" -> Lookup[args, "evidenceRefs", {}]|>|>]],
    "sourcevault_orchestrator_subtask",
      iMCPJSONText[SourceVaultMCPSubmitFeedback[<|
        "Principal" -> SourceVaultNormalizePrincipal[args], "Kind" -> "SubtaskProposal",
        "SessionId" -> Lookup[args, "sessionId", "Unknown"],
        "Payload" -> <|"Text" -> Lookup[args, "text", ""], "Goal" -> Lookup[args, "goal", Missing[]],
          "SuggestedRole" -> Lookup[args, "suggestedRole", Missing[]],
          "SuggestedCapabilities" -> Lookup[args, "suggestedCapabilities", {}],
          "EvidenceRefs" -> Lookup[args, "evidenceRefs", {}]|>|>]],
    "sourcevault_deposit",
      (* deposit は append-only write。自己の監査ログ (mcp_deposits) を持つので iSVRecordToolCall
         (mcp_calls = read 観測) には記録せず、observed-read-max を汚染しない。 *)
      iMCPJSONText[SourceVaultMCPDeposit[<|
        "mode" -> Lookup[args, "mode", "plan"],
        "title" -> Lookup[args, "title", Lookup[args, "filename", ""]],
        "content" -> With[{c = Lookup[args, "content", <||>]}, If[AssociationQ[c], c, <||>]],
        "mediaType" -> Lookup[args, "mediaType", Missing[]],
        "filename" -> Lookup[args, "filename", Missing[]],
        "provenance" -> With[{p = Lookup[args, "provenance", <||>]}, If[AssociationQ[p], p, <||>]],
        "policy" -> With[{p = Lookup[args, "policy", <||>]}, If[AssociationQ[p], p, <||>]],
        "Grant" -> With[{g = Lookup[args, "grant", None]}, If[AssociationQ[g], g, None]],
        "Principal" -> SourceVaultNormalizePrincipal[args],
        "SessionId" -> Lookup[args, "sessionId", "Unknown"],
        "BatchId" -> Lookup[args, "batchId", Missing[]],
        "idempotencyKey" -> Lookup[args, "idempotencyKey", Missing[]]|>]],
    "sourcevault_fs_list",
      Module[{o = iSVFSListDir[ToString @ Lookup[args, "path", ""]]},
        iSVRecordToolCall["sourcevault_fs_list", args, o]; iMCPJSONText[o]],
    "sourcevault_fs_read",
      Module[{o = iSVFSReadFile[ToString @ Lookup[args, "path", ""], Lookup[args, "maxBytes", Automatic]]},
        iSVRecordToolCall["sourcevault_fs_read", args, o]; iMCPJSONText[o]],
    "sourcevault_directives",
      Module[{o = iSVFSDirectivesList[Lookup[args, "kind", "all"]]},
        iSVRecordToolCall["sourcevault_directives", args, o]; iMCPJSONText[o]],
    "sourcevault_directive_body",
      Module[{o = iSVFSDirectiveBody[Lookup[args, "name", ""], Lookup[args, "kind", "any"],
          Lookup[args, "maxChars", Automatic]]},
        iSVRecordToolCall["sourcevault_directive_body", args, o]; iMCPJSONText[o]],
    "sourcevault_commit_log",
      Module[{o = SourceVaultPackageCommitLog[
          ToString @ Lookup[args, "package", ""],
          "Since" -> With[{s = Lookup[args, "since", None]},
            If[StringQ[s] && s =!= "", s, None]],
          "Until" -> With[{u = Lookup[args, "until", None]},
            If[StringQ[u] && u =!= "", u, None]],
          "MaxItems" -> With[{m = Lookup[args, "maxItems", 50]},
            If[IntegerQ[m] && m > 0, m, 50]]]},
        iSVRecordToolCall["sourcevault_commit_log", args,
          <|"Package" -> Lookup[args, "package", ""],
            "Status" -> Lookup[o, "Status", "?"],
            "Count" -> Lookup[o, "Count", 0]|>];
        iMCPJSONText[o]],
    "sourcevault_workflow_write",
      (* A-1 最小形 (2026-11-09): 無効。先頭の iSVMCPDisabledToolQ で止まるが二重に拒否する。
         iSVFSWriteFile (SourceVault_workflows 配下への書込) は ticket 付き書込 P0-11 が入るまで
         どこからも呼ばれない。 *)
      iSVMCPDenyDisabledTool[name, args],
    "sourcevault_oops_status",
      Module[{o},
        o = Quiet @ Check[iSVOOPSMCPEnsureLoaded[], $Failed];
        iSVRecordToolCall["sourcevault_oops_status", args, o];
        If[AssociationQ[o],
          iMCPJSONText[KeyTake[o, {"Loaded", "MailCount", "SessionCount", "TopicCount", "Files", "SessionIndexBuilt", "Scope"}]],
          iMCPError["OOPS corpus load failed (check $svOOPSMCPScope / archive path)."]]],
    "sourcevault_oops_search_threads",
      Module[{load, rows},
        load = Quiet @ Check[iSVOOPSMCPEnsureLoaded[], $Failed];
        If[! AssociationQ[load],
          iMCPError["OOPS corpus load failed (check $svOOPSMCPScope / archive path)."],
          (* CloudSafe: MCP は cloud 到達し得るので §6.5.3 私的リストスレッドを gate する *)
          rows = Quiet @ Check[
            Normal @ SourceVault`SourceVaultOOPSSearchThreads[
              ToString @ Lookup[args, "query", ""],
              "Limit" -> With[{n = Lookup[args, "limit", 10]}, If[IntegerQ[n] && n > 0, n, 10]],
              "CloudSafe" -> True],
            {}];
          rows = If[ListQ[rows], rows, {}];
          iSVRecordToolCall["sourcevault_oops_search_threads", args, <|"Count" -> Length[rows]|>];
          iMCPJSONText[<|"count" -> Length[rows], "threads" -> rows|>]]],
    "sourcevault_oops_thread",
      Module[{sid, o},
        sid = ToString @ Lookup[args, "session", ""];
        Quiet @ Check[iSVOOPSMCPEnsureLoaded[], Null];
        (* CloudSafe: 私的リストスレッドは digest を出さず Released->False を返す *)
        o = Quiet @ Check[SourceVault`SourceVaultOOPSThread[sid, "CloudSafe" -> True], $Failed];
        iSVRecordToolCall["sourcevault_oops_thread", args, <|"Session" -> sid, "Found" -> AssociationQ[o]|>];
        Which[
          ! AssociationQ[o], iMCPError["Thread not found: " <> sid],
          TrueQ[! Lookup[o, "Released", True]],
            iMCPJSONText[<|"Session" -> sid, "Subject" -> Lookup[o, "Subject", ""],
              "Released" -> False, "Why" -> Lookup[o, "Why", {"PrivateList"}]|>],
          True,
            iMCPJSONText[Append[
              KeyTake[o, {"Session", "Subject", "SessionKind", "MailCounters", "Digest", "TopicLabels"}],
              "MailCount" -> Length[Lookup[o, "MailCounters", {}]]]]]],
    "sourcevault_mail_status",
      Module[{o},
        o = Quiet @ Check[SourceVault`SourceVaultMailStructEnsureIndex[], $Failed];
        iSVRecordToolCall["sourcevault_mail_status", args, o];
        Which[
          AssociationQ[o] && TrueQ[Lookup[o, "Loaded", False]],
            iMCPJSONText[KeyTake[o, {"Loaded", "Scope", "MailCount", "SessionCount", "VocabSize", "IndexId"}]],
          (* B2 (2026-11-30): サービスでは要求の中で作らない。作成中なら状態として答える (失敗とは分ける) *)
          AssociationQ[o] && Lookup[o, "Status", ""] === "Building",
            iMCPJSONText[<|"Loaded" -> False, "Status" -> "Building",
              "RetryAfterSeconds" -> Lookup[o, "RetryAfterSeconds", 60], "Scope" -> Lookup[o, "Scope", {}],
              "Message" -> "The general-mail index is being built in the background (about 1 minute). Retry in about 60 seconds."|>],
          True,
            iMCPError["General-mail structuring load failed (check $svMailStructMCPScope / mail shard loaded)."]]],
    "sourcevault_mail_search_threads",
      Module[{load, rows},
        load = Quiet @ Check[SourceVault`SourceVaultMailStructEnsureIndex[], $Failed];
        Which[
         AssociationQ[load] && Lookup[load, "Status", ""] === "Building",
          (* B2 (2026-11-30): 作成中。「メールが無い」と取り違えさせない文にする *)
          iMCPError["The general-mail index is being built in the background (about 1 minute). " <>
            "Retry this tool in about 60 seconds; this is not a no-match result."],
         ! (AssociationQ[load] && TrueQ[Lookup[load, "Loaded", False]]),
          iMCPError["General-mail structuring load failed (check $svMailStructMCPScope / mail shard loaded)."],
         True,
          (* CloudSafe: 私的/第三者メールを release gate する *)
          rows = Quiet @ Check[
            SourceVault`SourceVaultMailStructSearchThreads[
              ToString @ Lookup[args, "query", ""],
              "Limit" -> With[{n = Lookup[args, "limit", 10]}, If[IntegerQ[n] && n > 0, n, 10]],
              "CloudSafe" -> True], {}];
          rows = If[ListQ[rows], rows, {}];
          iSVRecordToolCall["sourcevault_mail_search_threads", args, <|"Count" -> Length[rows]|>];
          iMCPJSONText[<|"count" -> Length[rows], "threads" -> rows|>]]],
    "sourcevault_mail_thread",
      Module[{sid, o, load},
        sid = ToString @ Lookup[args, "session", ""];
        load = Quiet @ Check[SourceVault`SourceVaultMailStructEnsureIndex[], Null];
        (* B2 (2026-11-30): 作成中なら「Session not found」と取り違えさせない *)
        If[AssociationQ[load] && Lookup[load, "Status", ""] === "Building",
          Return[iMCPError["The general-mail index is being built in the background (about 1 minute). " <>
            "Retry this tool in about 60 seconds; the session id is not known to be missing."], Module]];
        (* CloudSafe: 私的メールを含む session は digest を出さず Released->False *)
        o = Quiet @ Check[SourceVault`SourceVaultMailStructThread[sid, "CloudSafe" -> True], $Failed];
        iSVRecordToolCall["sourcevault_mail_thread", args, <|"Session" -> sid, "Found" -> AssociationQ[o]|>];
        Which[
          ! AssociationQ[o], iMCPError["Session not found: " <> sid],
          TrueQ[! Lookup[o, "Released", True]],
            iMCPJSONText[<|"Session" -> sid, "Subject" -> Lookup[o, "Subject", ""],
              "Released" -> False, "Why" -> Lookup[o, "Why", {"PrivateMail"}]|>],
          True,
            iMCPJSONText[KeyTake[o, {"SessionId", "Subject", "MailCount", "Topics",
              "CurrentDigest", "HistoricalReferences", "Released"}]]]],
    _,
      (* 組み込みに無い名前は外部登録 (SourceVaultMCPRegisterTools) を見る。無ければ Unknown tool *)
      iSVMCPCallExternalTool[name, args]
  ]];

(* ---- JSON-RPC method dispatch ---- *)
SourceVaultMCPDispatch[method_String, params_Association] := Switch[method,
  "initialize",
    <|"protocolVersion" -> SourceVault`$SourceVaultMCPProtocolVersion,
      "capabilities" -> <|"tools" -> <||>|>,
      "serverInfo" -> SourceVaultMCPServerInfo[]|>,
  "tools/list",
    <|"tools" -> SourceVaultMCPTools[]|>,
  "tools/call",
    (* 接続経路の印 (I-01): proxy -> command queue -> ここ。SourceVaultMCPCallTool が主体 MCP の Channel に使う *)
    Block[{$iSVMCPDispatchChannel = "MCP:dispatch"},
      SourceVaultMCPCallTool[Lookup[params, "name", ""],
        With[{a = Lookup[params, "arguments", <||>]}, If[AssociationQ[a], a, <||>]]]],
  "ping",
    <||>,
  "notifications/initialized",
    <||>,
  _,
    Failure["MCPMethodNotFound", <|"Method" -> method|>]
];
SourceVaultMCPDispatch[method_String] := SourceVaultMCPDispatch[method, <||>];

(* privacy contracts for the 2026-09-22 extension point (model: iSVMDRegisterPrivacyContracts in
   SourceVault_maildb.wl). The older MCP functions are declared in SourceVault_privacy.wl section 7b;
   tool calls themselves go through SourceVaultMCPCallTool / SourceVaultMCPDispatch (Private, Head). *)
iSVMCPRegisterPrivacyContracts[] :=
  Quiet @ Check[
    If[Length[DownValues[SourceVault`SourceVaultRegisterPrivacyContract]] > 0,
      Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
          <|"Class" -> "Internal", "Module" -> "SourceVault_mcp.wl", "NoDataFlow" -> Last[#]|>] &,
        {{"SourceVaultMCPRegisterTools", "Stores another package's tool definitions and handler; returns the id. Data only flows when a tool is called, through SourceVaultMCPCallTool (Private)."},
         {"$SourceVaultMCPExternalTools", "Registry of tool definitions / handlers (code and schemas, no stored data)."}}]];
    Null, Null];
iSVMCPRegisterPrivacyContracts[];

End[]  (* `MCPPrivate` *)


(* ============================================================
   sv:// object resolution -- merged from SourceVault_objectview.wl (2026-06-21).
   NBAccess / FrontEnd independent; eagle enrichment is DownValues-guarded.
   Cell output (SourceVaultObjectToCell) lives in SourceVault_eagle.wl (FE side).
   Note: ObjectData/Properties may return Image/Dataset, but are NOT registered
   as MCP tools, so the MCP JSON-safety contract is unaffected.
   ============================================================ *)

SourceVaultObjectPrivacyLevel::usage =
  "SourceVaultObjectPrivacyLevel[uri] は sv:// オブジェクトの privacy level (0.0-1.0) を返す。\n" <>
  "snapshot は privacy サイドレコード (既定 0.85)、eagle は item の PrivacyLevel、\n" <>
  "file は 0.0 (allow-list bridge)、それ以外は既定 0.85。";

SourceVaultObjectData::usage =
  "SourceVaultObjectData[uri] は sv:// が指す実オブジェクトデータを返す。\n" <>
  "snapshot -> 検証済み assoc / eagle 画像 -> Image / eagle 他 -> <|FilePath, Item|> /\n" <>
  "file -> 内容 (text/bytes/Image)。解決できなければ Failure。";

SourceVaultObjectProperties::usage =
  "SourceVaultObjectProperties[uri] は sv:// オブジェクトの全プロパティを Association で返す。\n" <>
  "共通: URI / Namespace / Kind / PrivacyLevel / PrivacySource。\n" <>
  "eagle: Id/Name/Ext/Tags/Folders/Annotation/URL/Size/FilePath(このマシンの絶対パス)/\n" <>
  "FilePathPortable({\"$dropbox\",...} のシンボリックパス。別 PC でも解決可。FilePath が\n" <>
  "$dropbox/$onWork 等の外ならルート外を示す {\"<ABS>\",..})、画像なら ImageDimensions/\n" <>
  "FileFormat/FileByteCount、写真なら Exif、生データ EagleRaw。\n" <>
  "snapshot: スナップショット record 全フィールド + PrivacyRecord。";

Begin["`ObjectViewPrivate`"]

(* ---- 画像拡張子判定 ---- *)
iSVOVImageExtQ[ext_String] := MemberQ[
  {"jpg", "jpeg", "png", "gif", "bmp", "tif", "tiff", "webp", "heic", "heif"},
  ToLowerCase[StringTrim[ext, "."]]];
iSVOVImageExtQ[_] := False;

(* ---- eagle がロードされているか ---- *)
iSVOVEagleAvailableQ[] :=
  Length[DownValues[SourceVault`SourceVaultEagleItem]] > 0;

(* ---- uri -> parsed (sv:// / legacy snapshot: 両対応) ---- *)
iSVOVParse[uri_String] := SourceVaultParseURI[uri];

(* ---- snapshot uri/ref -> "snapshot:class:hex" ---- *)
iSVOVSnapshotRef[parsed_Association] := Module[{segs},
  segs = Lookup[parsed, "Segments", {}];
  If[ListQ[segs] && Length[segs] === 2,
    "snapshot:" <> ToString[segs[[1]]] <> ":" <> ToString[segs[[2]]],
    $Failed]];

(* ---- eagle uri (sv://object/eagle-<id>) -> id ---- *)
iSVOVEagleId[parsed_Association] := Module[{seg},
  seg = ToString @ Lookup[parsed, "Id", ""];
  If[StringStartsQ[seg, "eagle-"], StringDrop[seg, StringLength["eagle-"]], $Failed]];

(* ============================================================
   privacy level
   ============================================================ *)
SourceVaultObjectPrivacyLevel[uri_String] := Module[{p, ns, ref, eid, item, lv},
  p = iSVOVParse[uri];
  If[! TrueQ[Lookup[p, "Valid", False]], Return[SourceVault`$SourceVaultDefaultObjectPrivacyLevel]];
  ns = Lookup[p, "Namespace", ""];
  Which[
    ns === "snapshot",
      SourceVault`SourceVaultSnapshotPrivacyLevel[uri],
    ns === "object" && StringStartsQ[ToString @ Lookup[p, "Id", ""], "eagle-"],
      eid = iSVOVEagleId[p];
      If[eid === $Failed || ! iSVOVEagleAvailableQ[],
        Return[SourceVault`$SourceVaultDefaultObjectPrivacyLevel]];
      item = Quiet @ SourceVault`SourceVaultEagleItem[eid];
      If[! AssociationQ[item], Return[SourceVault`$SourceVaultDefaultObjectPrivacyLevel]];
      lv = Quiet @ Lookup[
        If[Length[DownValues[SourceVault`SourceVaultEagleSummaryRow]] > 0,
          SourceVault`SourceVaultEagleSummaryRow[item], <||>],
        "PrivacyLevel", SourceVault`$SourceVaultDefaultObjectPrivacyLevel];
      If[NumericQ[lv], N[Clip[lv, {0.0, 1.0}]], SourceVault`$SourceVaultDefaultObjectPrivacyLevel],
    ns === "file",
      0.0,
    True,
      SourceVault`$SourceVaultDefaultObjectPrivacyLevel]];
SourceVaultObjectPrivacyLevel[_] := SourceVault`$SourceVaultDefaultObjectPrivacyLevel;

(* ---- ローカル絶対パス -> 移植可能なシンボリックパス ($dropbox 等基準) ----
   eagle がロード済みなら本家 iSVEGSymbolizePath を使う ($dropbox/$onWork 等の
   ルートに一致すれば {"$dropbox", "Eagle", ...} を返し、別 PC でも
   iSVEGResolvePathSpec で解決できる)。ルート外は {"<ABS>", 絶対パス} を返す
   (=移植不可の明示)。FilePath (絶対) はこのマシン用の live 値であり、出力を
   別環境へ持ち越すときは sv:// URI を再解決するか、この FilePathPortable を使う。 *)
iSVOVPortablePath[path_] :=
  If[StringQ[path] &&
     Length[DownValues[SourceVault`Private`iSVEGSymbolizePath]] > 0,
    Quiet @ Check[SourceVault`Private`iSVEGSymbolizePath[path], Missing["NotPortable"]],
    Missing["NoFile"]];

(* ============================================================
   実データ
   ============================================================ *)
SourceVaultObjectData[uri_String] := Module[{p, ns, ref, rec, eid, item, path, ext, fid},
  p = iSVOVParse[uri];
  If[! TrueQ[Lookup[p, "Valid", False]],
    Return[Failure["InvalidURI", <|"URI" -> uri|>]]];
  ns = Lookup[p, "Namespace", ""];
  Which[
    ns === "snapshot",
      ref = iSVOVSnapshotRef[p];
      If[ref === $Failed, Return[Failure["BadSnapshotURI", <|"URI" -> uri|>]]];
      rec = Quiet @ SourceVault`SourceVaultLoadImmutableSnapshot[ref];
      If[AssociationQ[rec], rec, Failure["SnapshotNotFound", <|"URI" -> uri|>]],
    ns === "object" && StringStartsQ[ToString @ Lookup[p, "Id", ""], "eagle-"],
      eid = iSVOVEagleId[p];
      If[eid === $Failed || ! iSVOVEagleAvailableQ[],
        Return[Failure["EagleUnavailable", <|"URI" -> uri|>]]];
      item = Quiet @ SourceVault`SourceVaultEagleItem[eid];
      If[! AssociationQ[item], Return[Failure["EagleItemNotFound", <|"Id" -> eid|>]]];
      path = Quiet @ SourceVault`SourceVaultEagleItemPath[item];
      ext = ToString @ Lookup[item, "ext", ""];
      If[StringQ[path] && iSVOVImageExtQ[ext],
        With[{img = Quiet @ Check[Import[path], $Failed]},
          If[ImageQ[img], img,
            <|"FilePath" -> path, "FilePathPortable" -> iSVOVPortablePath[path],
              "Item" -> item|>]],
        <|"FilePath" -> If[StringQ[path], path, Missing["NoFile"]],
          "FilePathPortable" -> iSVOVPortablePath[path], "Item" -> item|>],
    ns === "file",
      fid = ToString @ Lookup[p, "Id", ""];
      If[fid === "", Return[Failure["NoPath", <|"URI" -> uri|>]]];
      If[iSVOVImageExtQ[FileExtension[fid]] && FileExistsQ[fid],
        With[{img = Quiet @ Check[Import[fid], $Failed]},
          If[ImageQ[img], img, Quiet @ Check[Import[fid, "Text"], Missing["Unreadable"]]]],
        Quiet @ Check[Import[fid, "Text"], Missing["Unreadable"]]],
    True,
      Failure["UnsupportedKind", <|"URI" -> uri, "Namespace" -> ns|>]]];
SourceVaultObjectData[_] := Failure["NotAString", <||>];

(* ============================================================
   全プロパティ (連想)
   ============================================================ *)
iSVOVFileProps[path_String, level_] := Module[{ex, base},
  base = <|"FilePath" -> path, "PrivacyLevel" -> level, "PrivacySource" -> "Default",
    "FileByteCount" -> Quiet @ Check[FileByteCount[path], Missing[]],
    "FileFormat" -> Quiet @ Check[FileFormat[path], Missing[]],
    "FileDate" -> Quiet @ Check[DateString @ FileDate[path], Missing[]]|>;
  ex = FileExtension[path];
  If[iSVOVImageExtQ[ex] && FileExistsQ[path],
    base = Join[base, <|
      "ImageDimensions" -> Quiet @ Check[Import[path, "ImageSize"], Missing[]],
      "Exif" -> Quiet @ Check[Import[path, "Exif"], Missing[]]|>]];
  base];

SourceVaultObjectProperties[uri_String] := Module[
  {p, ns, ref, rec, pr, level, eid, item, path, ext, base, img},
  p = iSVOVParse[uri];
  If[! TrueQ[Lookup[p, "Valid", False]],
    Return[<|"URI" -> uri, "Valid" -> False, "Reason" -> Lookup[p, "Reason", "InvalidURI"]|>]];
  ns = Lookup[p, "Namespace", ""];
  level = SourceVaultObjectPrivacyLevel[uri];
  Which[
    ns === "snapshot",
      ref = iSVOVSnapshotRef[p];
      rec = If[ref =!= $Failed, Quiet @ SourceVault`SourceVaultLoadImmutableSnapshot[ref], $Failed];
      pr = If[ref =!= $Failed, Quiet @ SourceVault`SourceVaultSnapshotPrivacyRecord[ref], <||>];
      Join[
        <|"URI" -> uri, "Namespace" -> "snapshot", "Kind" -> "snapshot",
          "Ref" -> If[StringQ[ref], ref, Missing[]],
          "PrivacyLevel" -> level,
          "PrivacySource" -> Lookup[If[AssociationQ[pr], pr, <||>], "Source", "Default"],
          "PrivacyRecord" -> pr|>,
        If[AssociationQ[rec], KeyMap["Snapshot" <> # &, rec],
          <|"Snapshot" -> Missing["NotFound"]|>]],
    ns === "object" && StringStartsQ[ToString @ Lookup[p, "Id", ""], "eagle-"],
      eid = iSVOVEagleId[p];
      If[eid === $Failed || ! iSVOVEagleAvailableQ[],
        Return[<|"URI" -> uri, "Namespace" -> "object", "Kind" -> "eagle",
          "PrivacyLevel" -> level, "Reason" -> "EagleUnavailable", "Id" -> eid|>]];
      item = Quiet @ SourceVault`SourceVaultEagleItem[eid];
      If[! AssociationQ[item],
        Return[<|"URI" -> uri, "Namespace" -> "object", "Kind" -> "eagle",
          "PrivacyLevel" -> level, "Reason" -> "ItemNotFound", "Id" -> eid|>]];
      path = Quiet @ SourceVault`SourceVaultEagleItemPath[item];
      ext = ToString @ Lookup[item, "ext", ""];
      base = <|"URI" -> uri, "Namespace" -> "object", "Kind" -> "eagle",
        "Id" -> eid, "Name" -> Lookup[item, "name", Missing[]], "Ext" -> ext,
        "Tags" -> Lookup[item, "tags", {}], "Folders" -> Lookup[item, "folders", {}],
        "Annotation" -> Lookup[item, "annotation", Missing[]],
        "URL" -> Lookup[item, "url", Missing[]], "Size" -> Lookup[item, "size", Missing[]],
        "ModificationTime" -> Lookup[item, "modificationTime", Lookup[item, "mtime", Missing[]]],
        "FilePath" -> If[StringQ[path], path, Missing["NoFile"]],
        (* 移植可能なシンボリックパス: 別環境では FilePath(絶対) ではなくこれ
           (または sv:// URI 再解決) を使う。{"$dropbox",...} は別 PC で解決可。 *)
        "FilePathPortable" -> iSVOVPortablePath[path],
        "PrivacyLevel" -> level, "PrivacySource" -> "Default",
        "EagleRaw" -> item|>;
      If[StringQ[path] && iSVOVImageExtQ[ext],
        base = Join[base, <|
          "ImageDimensions" -> Quiet @ Check[Import[path, "ImageSize"], Missing[]],
          "FileFormat" -> Quiet @ Check[FileFormat[path], Missing[]],
          "FileByteCount" -> Quiet @ Check[FileByteCount[path], Missing[]],
          "Exif" -> If[Length[DownValues[SourceVault`SourceVaultEagleExif]] > 0,
            With[{er = Quiet @ SourceVault`SourceVaultEagleExif[item]},
              If[AssociationQ[er] && TrueQ[Lookup[er, "HasExif", False]],
                Lookup[er, "Exif", Missing[]], Missing["NoExif"]]],
            Quiet @ Check[Import[path, "Exif"], Missing[]]]|>]];
      base,
    ns === "file",
      With[{fp = ToString @ Lookup[p, "Id", ""]},
        Join[<|"URI" -> uri, "Namespace" -> "file", "Kind" -> "file"|>,
          iSVOVFileProps[fp, level]]],
    True,
      <|"URI" -> uri, "Namespace" -> ns, "Kind" -> ns,
        "PrivacyLevel" -> level, "Parsed" -> p,
        "Note" -> "properties not enriched for this namespace"|>]];
SourceVaultObjectProperties[_] := <|"Valid" -> False, "Reason" -> "NotAString"|>;

End[]  (* `ObjectViewPrivate` *)

EndPackage[]  (* SourceVault` *)
