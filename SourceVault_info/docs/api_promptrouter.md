# SourceVault_promptrouter API リファレンス

パッケージ: `SourceVault`` (拡張モジュール)
GitHub: https://github.com/transreal/SourceVault_promptrouter
SourceVault.wlのGet[]ブートストラップから読み込まれる。単独パッケージではなくSourceVault`コンテキストの拡張。ClaudeRuntime/ClaudeOrchestrator不在でも読み込み可能。読み込みは冪等。ソースは全ASCII(日本語は\:XXXXリテラル)。

## ステータス・可用性

### $SourceVaultPromptRouterVersion
型: String
このextensionのバージョン文字列。

### SourceVaultPromptRouterStatus[] → Association
PromptRouter extensionの状態を返す。キー: Version, Phase, claudecode/SourceVault/ClaudeRuntime/ClaudeOrchestrator可用性, ClaudeEval自動ディスパッチの有効状態。

### SourceVaultPromptRouterAvailableQ[] → True|False
PromptRouter extensionがSourceVault`コンテキストに読み込まれているときTrueを返す。ClaudeRuntime/ClaudeOrchestratorの存在は含意しない。

### SourceVaultPromptRouterActiveQ[caller] → True|False
callerからのリクエストをPromptRouterが処理すべきときTrueを返す。caller: "Manual"|"ClaudeEval"|Automatic (デフォルトAutomatic、"ClaudeEval"として扱われる)。Manual APIはextension読み込み済みなら常にアクティブ。ClaudeEval自動ディスパッチはClaudeOrchestratorが読み込まれているときのみアクティブ。

## ルート解決・実行

### SourceVaultResolvePromptRoute[prompt, opts]
プロンプトをルート決定Associationに解決する（実行しない）。決定論的FunctionRouteマッチング(Matcher KeywordsAnyセット)+ 語彙的逆引きインデックス検索フォールバックで解決し、Order 3aの正規パラメータを付与する。レジストリ(コンパイル済み+ビルトインシード)からルートをロード。レジストリルートがRouteIdでシードに優先。
→ Association
Options: "DryRun" -> False, "AllowLLMRouter" -> Automatic, "AllowWorkflow" -> Automatic, "PrivacyLevel" -> Automatic, "StorePrompt" -> "HashOnly", "FallbackToClaudeEval" -> True, "Caller" -> Automatic

### SourceVaultExecutePromptRoute[prompt, opts]
プロンプトルートを解決して実行する。resolve → adapter → allowlistチェック → dispatch(ReadOnly callableのみ) → PromptRun記録。手動/テスト/診断API(評価してよい)。ClaudeEval向けの非評価提案パスはSourceVaultProposePromptRouteが担う。ルート未解決時は<|"Status"->"NotDispatched",...|>を返しClaudeEval弱呼び出しパスが既存ルートにフォールバック。
→ Association
Options: "DryRun" -> False, "AllowLLMRouter" -> Automatic, "AllowWorkflow" -> Automatic, "PrivacyLevel" -> Automatic, "StorePrompt" -> "HashOnly", "FallbackToClaudeEval" -> True, "Caller" -> Automatic

### SourceVaultRouteExplain[prompt, opts]
プロンプトがどのようにルーティングされるかの人間可読な説明を返す。現在のルーターステータスをエコーする。
→ Association

### SourceVaultProposePromptRoute[prompt_String, opts]
ClaudeEval向けPromptRouter API (spec v11 5.3)。スケジュールプロンプトをUNEVALUATEDな提案式に解決する。R9分岐 (2026-07-17): 素の予定/スケジュールプロンプト(「今日の予定」等)は統合日別アジェンダ HoldComplete[SourceVaultRoutineAgendaView[Quantity[n,"Days"]]] を提案(カレンダー+ノートブック〆切+要対応メール)。プロンプトが「ノートブック」/notebook を含む・FilterSpec の絞り込みがある・明示スコープ($onWork/仕事)がある場合は従来のノートブック一覧ダッシュボード HoldComplete[SourceVaultUpcomingSchedule["Scope"->..., "Period"->Quantity[n,"Days"], "Refresh"->"Never", "FallbackToCloud"->"Deny", "FilterSpec"-><|...|>]] を提案。式は評価しない。ClaudeEvalブリッジはそのフィールドのみをRuntimeに渡しhead検証する。プロンプトの日付範囲がPeriod、他の絞り込みがFilterSpec(閉じたDSL: Kind And/Or/Not/Field、ホワイトリストOp、スキーマフィールド名のみ、任意コード不可)になる。スケジュール以外のプロンプトはStatus NotDispatched。
→ PromptRouteProposal Association
Options: "Caller" -> "ClaudeEval"

ノートブック〆切一覧の入口 (2026-07-22): 「日付語 + ノートブック」(今日/本日/明日/明後日/今週/来週/今月 + 「ノートブック」または notebook) はノートブック一覧ダッシュボード SourceVaultUpcomingSchedule にルーティングされ、その日付語が Period になる (今日=1日, 明日=2日, 明後日=3日, 今週=7日, 来週=14日, 今月=31日)。「今日から3日間のノートブック」のように明示の日数・日付があればそちらが優先。「新規/新しい/作成/作って/作る/new notebook/create」を含む作成要求は除外され、従来どおり SourceVaultNewNotebook ルートに残る。この日付語→Periodの上書きはノートブック側のみで、素の「今日の予定」等のアジェンダの窓 (既定7日) は変えない。

例: SourceVaultProposePromptRoute["今日の予定"] → <|"Status"->"Proposed", "ProposedExpression"->HoldComplete[SourceVaultRoutineAgendaView[Quantity[7,"Days"]]], ...|>
例: SourceVaultProposePromptRoute["今日のノートブックリスト"] → <|"Status"->"Proposed", "ProposedExpression"->HoldComplete[SourceVaultUpcomingSchedule["Period"->Quantity[1,"Days"],...]], ...|>
例: SourceVaultProposePromptRoute["今日のノートブック"] → <|"Status"->"Proposed", "ProposedExpression"->HoldComplete[SourceVaultUpcomingSchedule["Scope"->Automatic,"Period"->Quantity[1,"Days"],...]], ...|>
例: SourceVaultProposePromptRoute["今週のノートブック"] → Period Quantity[7,"Days"] / ["来週のノートブック"] → Quantity[14,"Days"]

予定の依頼かどうかの判定 (2026-12-02): 予定系の語 (予定/スケジュール/アジェンダ/ノートブック/schedule など) を含むだけではルーティングしない。SourceVaultSchedulePromptQ が True のプロンプトだけがアジェンダ・ノートブック一覧に進み、それ以外は NotDispatched になって通常の LLM 経路へ流れる。SourceVaultResolvePromptRoute でも、組み込みの予定・アジェンダ・新規ノートブックのルート (RouteId で判別) は、SourceVaultPromptRequestQ が True のときだけ候補になる。所有者が独自の語で登録したルートは対象外。

### SourceVaultPromptRequestQ[prompt_String, intent_String]
プロンプトが、その定型の依頼そのものなら True、依頼の語を含むだけの別の用件なら False。intent は "Schedule" (予定・ノートブック一覧) | "NewNotebook" (新規ノートブック) | "NewMail" (新着メールの取得・一覧) | "RefreshSummary" (全ノートブックの概要の作り直し)。知らない intent は Missing["UnknownIntent"]。80 文字を超えるものは False。決定論で、データは読まない。claudecode の自然言語ディスパッチも弱い呼び出しで使う。SourceVaultProposePromptRoute / SourceVaultResolvePromptRoute からも使われる。
→ True | False | Missing["UnknownIntent"]
"NewNotebook": "新規ノートブックを作って"・"教務委員会用の新規ノートブックを作って" → True / "新規ノートブックの作り方を説明して"・"フォルダの新しいノートブックを開いて" → False
"NewMail": "univの新着メールを30件表示して" → True / "新着メールに返信して"・"新着メールの通知を止める方法を教えて" → False
"RefreshSummary": "ノートブックの概要を更新して" → True / "この論文の概要を更新したので読んで"・"メールの概要を更新して" → False (配下全件を作り直す処理なので、ノートブック以外の対象を書いたものは拾わない)

### SourceVaultSchedulePromptQ[prompt_String]
SourceVaultPromptRequestQ[prompt, "Schedule"] と同じ。
プロンプトが予定そのものを見せてほしいという依頼なら True。予定の語の後ろに表示の依頼・丁寧な言い回し・日付・絞り込みの語しか無く、前にも同じ語か「教務委員会の」のような名詞の修飾 (2 つまで) しか無いときに True になる。それ以外の用件が書かれているものは False。
→ True | False
例: "今日の予定"・"7日間のスケジュールのうちTodoが残っているものを"・"教務委員会の予定を教えて" → True
例: "ハイブリッドを予定されている研究会のメールを検索して"・"予定を変更して"・"会議のアジェンダを作成して" → False

### SourceVaultAddSavedPrompt[prompt_String, targetExprString_String, opts]
(プロンプト, 式) ペアを直接保存 PromptRoute として登録する(事前の ClaudeEval 実行不要)。
「特定プロンプトへの対応の再定義」を一覧パネルの「新規プロンプト定義を追加」行またはコードから行う正準入口。
例: `SourceVaultAddSavedPrompt["今日の予定", "SourceVaultRoutineAgendaView[Quantity[3, \"Days\"]]"]`。
SaveLastPrompt 機構(正規化/バージョングループ/privacy/暗号化)を通し、直近実行のノートブックコンテキストは遮断して ReplaySafety を汚染しない。既定で "Primary"->True(グループの PRIMARY 化=Order-9 完全一致で起動)+"AutoExecute"->True(確認なし自動実行)。式は InputForm 構文チェック(非評価)され、実行時安全は SourceVaultRunPrimaryRoute の ReadOnly/SafeCreate+deny-list 再チェックが担保。
→ SaveLastPrompt の戻り値+ "PrimaryResult"
Options: "Primary" -> True, "AutoExecute" -> True, "Memo" -> "", "Channel" -> Automatic, "Encrypt" -> False, "DryRun" -> False

## PromptRunログ（追記専用JSONLストア）

### SourceVaultPromptRunRecord[prompt, routeDecision, result, opts]
PromptRunレコードを<PrivateVault>/promptrouter/runs/prompt-runs.jsonlに追記する。実行履歴でありコンパイル済みレジストリには書かない(spec 9.0, 24.1)。claims.jsonl/source-events.jsonlと同じ追記専用パターン。デフォルトでは生プロンプトは保存せずハッシュのみ。
→ <|"Status"->"OK"|"DryRun"|"Skipped"|"Failed", "RunId"->_, "Record"->_|>
Options: "StorePrompt" -> "HashOnly" ("PrivateRaw"|"Off"も可), "PrivacyLevel" -> 0.0, "PrivacyOrigin" -> {}, "AllowedTrustDomains" -> Automatic, "CloudFallback" -> "Ask", "Dependencies" -> <||>, "ModelResolution" -> <||>, "DryRun" -> False

### SourceVaultPromptRunHistory[opts]
追記専用ストアからPromptRunレコードのリストを返す（新着順）。
→ List
Options: "MaxResults" -> Automatic, "RouteId" -> Automatic, "Decision" -> Automatic, "Since" -> Automatic (ISO日時文字列; Timestamp >= Sinceのレコードのみ保持)

### SourceVaultCaptureLastPromptRun[opts]
追記専用履歴から最新のPromptRunを返す。履歴が空の場合はStatus "NoPromptRun"。オプションなし(Options[...]={})。
→ <|"Status"->"OK","PromptRun"->_|> または <|"Status"->"NoPromptRun",...|>

## PromptRouteレジストリ

### SourceVaultCallableAllowlistRegistry[] → Association
SourceVault所有の呼び出し許可リスト(コード常駐定数テーブル)。キー: FunctionId。値: Symbol(生シンボル), UseAsFunctionRoute/UseAsHandlerRefフラグ, SideEffectClass, OwnerPackage。生シンボルを持つためJSONレジストリには書かない(spec 7.3)。登録: SourceVaultUpcomingSchedule (ReadOnly), SourceVaultFindNotebooks (ReadOnly), SourceVaultNewNotebook (SafeCreate), SourceVaultRoutineAgendaView (ReadOnly, SourceVault_routineplan 所有・R9)。SourceVaultReviewQueue/SourceVaultOpenTodoListはIntentIdとして扱うため未登録(spec 7.3/25)。

### SourceVaultCallableAllowlistView[] → Association
SourceVault所有許可リストとClaudeOrchestrator所有ハンドラー許可リスト(弱呼び出し)のマージビューを返す。FunctionRouteディスパッチとHandlerRef解決はこのビューを参照。キー衝突時はSourceVault所有エントリが優先。

### SourceVaultRegisterPromptRoute[route_Association, opts]
PromptRouteをコンパイル済みprompt-route-registryに追加または置換する。DryRun -> True(デフォルト、rule 103)は計画(Topic/RouteId/アクション)を報告するだけで書き込まない。DryRun -> Falseは原子書き込み(encode→verify round-trip→tmp→Windows安全rename)。廃止は物理削除でなくLifecycleStatusマーク(この層はルートエントリを削除しない)。
→ <|"WrittenCount"->_, "SkippedCount"->_, "ByAction"->_, "Topic"->_, "Channel"->_, "Path"->_|>
Options: "DryRun" -> True, "Confirm" -> False, "Channel" -> "public"

### SourceVaultListPromptRoutes[opts]
チャンネルのPromptRouteリストを返す。
→ List
Options: "IncludeSeed" -> True (Trueのとき、レジストリにないRouteIdについてビルトインシードルートを追加), "Channel" -> "public"

### SourceVaultGetPromptRoute[routeId_String, opts]
指定RouteIdのPromptRouteを返す。見つからない場合はStatus NotFoundのAssociationを返す。
→ Association

### SourceVaultDeletePromptRoute[routeId_String, opts]
保存済みPromptRouteをチャンネルレジストリから削除する(原子書き換え)。非破壊的デフォルト: DryRun -> True(デフォルト)は計画のみ報告。実際の削除はDryRun -> FalseかつConfirm -> Trueが必要。
→ <|"Status"->_, "RouteId"->_, "Channel"->_, "Removed"->_, "WasPrimary"->_|>
Options: "DryRun" -> True, "Confirm" -> False

## PromptRun促進・キャプチャ

### SourceVaultPromotePromptRun[runId_String, opts]
記録済みPromptRunを分類し(spec 10.3)、決定論的ルートヒットの場合そのルートのMatcherを実行のフィンガープリントと生例で強化する(PromptExample)。DryRun -> True(デフォルト)は計画を報告のみ。促進書き込みはOrder 5aレジストリAPI経由(原子書き込み・rule 103継承)。ClaudeOrchestratorトレースはWorkflowRouteDraft分類のみ、LLMワンショット/ルート無しはNeedsReviewで自動促進しない。
→ Association
Options: "DryRun" -> True, "Confirm" -> False, "Channel" -> "public"

## プライバシー

### SourceVaultResolvePromptPrivacy[components_Association, opts]
プロンプトのプライバシー寄与を結合してPrivacyLevel(各コンポーネントのMax、spec 11.2)とAllowedTrustDomains/CloudFallback/CloudRouterAllowedメタデータを返す。SecretCellまたはPrivateModelExecutionコンポーネントでlevel >= 0.75に引き上げ、AllowedTrustDomainsをLocal/Privateに制限、CloudFallbackをDenyに設定(spec 11.3/11.4)。0.5境界はクラウド送信閾値(spec 11.5)。生プロンプトは保存しない。オプションなし(Options[...]={})。
→ Association
コンポーネントキー(全て数値0.0～1.0): "PromptCellPrivacyLevel", "PromptTextPrivacyLevel", "NotebookDependencyPrivacyLevel", "ModelExecutionPrivacyFloor", "ResultPrivacyLevel", "UserSpecifiedPrivacyLevel"。ブール特殊キー: "SecretCell", "PrivateModelExecution"

### SourceVaultPromptPrivacyAllowsCloudRouter[level] → True|False
PrivacyLevelが0.5(クラウド送信境界)未満のときのみTrueを返す(spec 11.5)。Associationも受け付ける。非数値入力は安全でないとみなしFalse。

## モデル解決

### SourceVaultResolveModelForPromptRouter[query_Association, opts]
モデルリゾルバーcontract層(spec 12)。PromptRouteは具体モデル名でなくモデルINTENTを持つ(spec 12.1)。クエリをModelIntent/WeightClass/PrivacyLevel/AllowedTrustDomains/CloudFallback/RequiredCapabilities/DegradationPolicyの完全contractに正規化し、SourceVaultResolve["Model", query]をシンボル実在時のみ弱呼び出し。リゾルバー不在または結果が空/未分類ならNeedsModelClassification。PrivacyLevel >= 0.5でLocal/Private未確認モデルはNeedsPrivateModel(クラウドフォールバック不可、spec 12.4)。結果はPromptRun ModelResolution形状を反映。
→ Association (Requested/Resolved/FallbackKind/CloudFallbackUsed)
Options: opts

### SourceVaultClassifyProviderTrustDomain[label] → "Cloud"|"Local"|"Private"|Missing["UnclassifiedTrustDomain"]
プロバイダー/ルートラベルをTrustDomainにマップする(spec 12.2)。ホストリゾルバーがTrustDomainを明示しないときのみ使うフォールバック分類(明示TrustDomainが常に優先)。"chatgptcodex"/"codex"/"chatgpt codex cli"/"chatgpt-codex"/"ChatGPTCodexCLI"/"ClaudeCodeCLI"/"CloudLLM"/"anthropic"/"openai" -> "Cloud"; "LocalOnly"/"local only"/"local"/"LocalOnlyLLM" -> "Local"; "PrivateLLM"/"private llm"/"private" -> "Private"。曖昧または不明なラベル(LocalOpenAICompatible, ExternalAPI等)はMissing["UnclassifiedTrustDomain"]でホストリゾルバーがTrustDomainを明示する必要がある。ChatGPT CodexはクラウドバックCLI(ファイルシステムはローカルだがLLM推論はクラウド)。

## 再処理計画

### SourceVaultPromptReprocessPlan[opts]
PromptRouteレジストリをスキャンして陳腐化ルートの再処理計画を返す(spec 14.2/14.3)。読み取り専用。再処理は実行しない。陳腐化判定: SchemaVersion不一致、CompiledRegistryVersion不一致、またはStaleRouteIdsに直接指定。分類ポリシー: FunctionRoute(ReadOnly callable) -> "AutoRecomputable", Intentルート/TabularQuery -> "OnDemandRefresh", WorkflowRoute/WorkflowTemplate -> "NeedsApproval"。即時自動再処理はデフォルトでなくキューのみ。
→ Association (計画のみ、キュー)
Options: "StaleRouteIds" -> {} (直接指定する陳腐化RouteIdのリスト), "Channel" -> "public"

## プロンプト保存・検索・UI

### SaveLastPrompt[memo_String, opts]
最新の成功したClaudeEval/ContinueEvalプロンプト実行を名前付きPromptRouteとして保存する。memoはRouteのMemoフィールドに格納される自由記述メモ(プロンプトテーブルに表示)。Encrypt -> Trueは生プロンプト/TargetExprStringをSourceVaultEncryptedPut(encrypt-then-MAC、鍵はNBAccess経由)で暗号化しEncryptedPayloadとして埋め込み、Examplesを空に、PromptStorageClassを"Encrypted"に設定(Memoは表示ラベルとして平文保持)。SourceVault暗号化モジュールのロードとSourceVaultInitializeEncryption[]実行が必要。マスターキー基盤未整備のため現状Status NotImplementedを返す(生プロンプトをサイレントに平文保存しない)。Encrypt -> Falseは生プロンプト/関数を平文保存し、PrivacyLevel(SourceVaultResolvePromptPrivacy追跡)とCloudFallbackをルートに記録。SourceVaultDecryptPromptRoute[route]で暗号化ルートを復元。
→ Association
Options: "Channel" -> Automatic ("public"|"private"|"local"; プライバシーから解決), "Encrypt" -> False, "DryRun" -> False, "RouteId" -> Automatic, "ReplayClass" -> Automatic, "PromptText" -> Automatic, "TargetExprString" -> Automatic, "ForceNewVersion" -> False, "Auto" -> False

### AddPromptMemo[memo_String, opts]
最新のClaudeEval/ContinueEvalプロンプトに自由記述メモを付与する。SourceVaultAutoSaveLastPromptで自動保存された最新バージョンのMemoをSourceVaultUpdatePromptRouteMemo経由でインプレース更新する(SaveLastPromptと違い冗長な新バージョンを作らない)。対象プロンプトは最終実行から解決("PromptText"で上書き)、プロンプトグループ内最新バージョンを対象("RouteId"で上書き)。保存バージョンが存在しない場合(auto-saveがスキップするHeavyLLMワンショット等)はSaveLastPromptにフォールバック。
→ <|"Status"->_, "RouteId"->_, "Memo"->_, "Action"->"MemoUpdated"|"MemoSavedNewVersion"|>
Options: "PromptText" -> Automatic, "RouteId" -> Automatic

### SourceVaultDecryptPromptRoute[route_Association]
暗号化PromptRouteのEncryptedPayloadを復号する(SaveLastPrompt Encrypt->Trueで作成)。復号前にMACを検証。失敗時はplaintextを返さない。
→ <|"Status"->"Ok","Plaintext"->_|> またはエラーAssociation

### SourceVaultSearchPromptRoutes[query_String, opts]
保存済みPromptRouteのうちプロンプト例またはmemoにqueryを部分一致するものを返す(SourceVaultFindNotebooks Keywordsと同様)。query ""は全件マッチ。実行しない。
→ List (routeのAssociationのリスト)
Options: "Channel" -> All|"public"|"private"|"local", "IncludeSeed" -> True, "CreatedAt" -> Missing[] (<|"From"->_,"To"->_|>形式で日付範囲フィルタ; notebookクエリAPIと同じ形式), "UpdatedAt" -> Missing[] (同様、最終更新日でフィルタ)

### SourceVaultFormatPromptRouteList[routes_List, opts]
保存済みPromptRouteをGridでレンダリングする。列: Prompt, Memo, Target, CreatedAt, UpdatedAt, Privacy。各行に3ボタン: Preview(ドライラン、実行せず何が実行されるか表示)/Run(即実行)/ToInput(保存された関数呼び出し式を新Input cellに書き込み)。SourceVaultFormatNotebookListに準ずる。プロンプトルートリストのデフォルト表示形式。
→ Grid
Options: "MaxRows" -> Infinity

### SourceVaultReplayRoute[route_Association, opts]
保存済みPromptRouteを再実行クラスに応じて再構成し、評価用の式文字列を返す。Replayable: TargetExprStringをそのまま返す。LightLLM: 新プロンプトなしは元のTargetExprStringを復元、新プロンプト文字列を与えると軽量LLM("ExtractModel" -> AutomaticはSourceVault既定モデル)で各パラメータスロットの新InputForm値を抽出してParameterTemplateを埋めた式文字列を返す。HeavyLLMまたは式が記録されていないルートはClaudeEval[...]形式の式を返す。
→ <|"Status"->_, "ReplayClass"->_, "ExprString"->_, "SlotValues"->_|>
Options: "NewPrompt" -> Automatic, "ExtractModel" -> Automatic

### SourceVaultPromptRoutePanel[opts]
保存済みPromptRouteのUIパネルを返す。キーワード/memoで検索、チャンネルフィルタ、各ルートのPreview/Run/ToInput/Primary/Memo/削除管理(SourceVaultFormatPromptRouteList経由)。SourceVaultWorkflowPanelに準ずる(手動リフレッシュ、FEフリーズセーフ)。デフォルト(検索なし)では上位$SourceVaultPromptPanelMaxRows件のみ表示し長い保存プロンプトライブラリでもパネルが高速に開く。キーワード検索は全マッチを表示し、「全件」ボタンで無制限リストを強制表示。
→ Dynamic UI Panel
Options: "Channel" -> All|"public"|"private"|"local" (初期チャンネルフィルタ), "MaxRows" -> Automatic|_Integer|Infinity (デフォルト表示の行数上限。Automaticは$SourceVaultPromptPanelMaxRowsを使用)

## 自動保存・バージョン管理

### $SourceVaultPromptAutoSave
型: True|False, 初期値: True
ClaudeEvalが実行するnotebookプロンプトをSourceVaultAutoSaveLastPromptで新バージョンとして自動保存するかどうかを制御する。Falseで自動キャプチャを無効化。リロードで維持される(defaultは一度だけ)。

### $SourceVaultPromptSavedProposalActive
型: True|False, 初期値: True
ClaudeEvalがLLM呼び出し前に保存済みプロンプトの完全一致(正規化)を参照して提案するかどうかを制御する。FalseでClaudeEvalエントリの保存済みプロンプト提案を無効化。

### $SourceVaultPromptBypassOnce
型: String|Missing["None"], 初期値: Missing["None"]
ワンショット正規化プロンプトキー。SourceVaultProposeSavedPromptRouteがこれにマッチするプロンプトを検出するとキーを消費(Missing["None"]にリセット)して提案を拒否し、ClaudeEvalがLLMパスにフォールスルーする。保存済みプロンプトリストの「LLMに再度聞く」ボタンがセットする。

### $SourceVaultContextPlannerEnabled
型: True|False, 初期値: True
Trueのとき、SourceVaultがClaudeCode`$ClaudeEvalContextPlannerにコンテキストプランナーを登録する。プランナーはSourceVaultClassifyPromptContextDependencyを使って各プロンプトのContextPlanを絞り込む。FalseでプランナーをNo-opにする(ベースパッケージがデフォルトプランにフォールバック)。リロード不要。

### $SourceVaultContextPlannerTrimSelfContained
型: True|False, 初期値: False
Trueのとき、プランナーはSELF-CONTAINED(マーカーなし)プロンプトのnotebookコンテキストをNoneにトリムする(デフォルトのbounded Tailではなく)。軽量モデルが些細なプロンプトで前のセルを模倣するのを防ぐが、マーカーなしのnotebook依存プロンプトが文脈を失うリスクがある。Historyはこのフラグでトリムされない。保守的なデフォルトFalse。

### $SourceVaultPromptPanelMaxRows
型: Integer|Infinity, 初期値: 30
SourceVaultPromptRoutePanelがデフォルト(検索なし)状態で表示する保存プロンプト行数の上限。長いライブラリでもパネルが高速に開く。キーワード検索は全マッチを表示し、「全件」ボタンは常に全リストを表示する。リロードで維持される(defaultは一度だけ)。Infinityに設定すると常に全行表示。

### SourceVaultAutoSaveLastPrompt[prompt_String, opts]
最新の成功したClaudeEval/ContinueEval実行を新しい保存済みPromptRouteバージョンとして保存する(既存バージョンを上書きしない)。ClaudeEvalが自動的に呼び出すデフォルトオンキャプチャパス(手動・memo付きの対応物はSaveLastPrompt)。同一(正規化)プロンプトのバージョンはPromptGroupIdを共有する。TargetExprStringがグループの最新バージョンと重複する場合はスキップ。$SourceVaultPromptAutoSaveでゲート制御。
→ SaveLastPromptの結果 または <|"Status"->"Skipped"|>
Options: "Memo" -> "", "TurnId" -> Automatic, "ExprString" -> Automatic (加えてSaveLastPromptのオプションも受け付ける)

### SourceVaultMatchSavedPromptVersions[prompt_String, opts]
正規化プロンプトが完全一致する保存済みPromptRouteを全チャンネルから返す(PromptHash正規化と同じ正規化を使用)。primaryを先頭に、その後新着順。マッチなしは{}。
→ List
Options: "Channel" -> All, "IncludeSeed" -> False

### SourceVaultPrimaryPromptRoute[prompt_String]
プロンプトグループのプライマリ保存済みPromptRouteを返す。"Primary"フィールドがTrueのルートがプライマリ(SourceVaultSetPrimaryPromptRouteでセット)。
→ Association|Missing["NoPrimary"]

### SourceVaultSetPrimaryPromptRoute[routeId_String, opts]
ルートをPromptGroupId内のプライマリバージョンとしてマークし、兄弟ルートのPrimaryをクリアする(チャンネル横断)。AutoExecute -> TrueのときClaudeEvalは確認ダイアログなしにルートの凍結式をリリース評価できる(ReplaySafety "EnvironmentIndependent"のルートのみ有効)。AutoExecute -> Automatic(デフォルト)は既存ルートのAutoExecute値を継承する。可逆なメタデータトグルのためDryRunデフォルトFalse。
→ <|"Status"->_, "RouteId"->_, "Channel"->_, "ClearedSiblings"->_|>
Options: "AutoExecute" -> Automatic, "DryRun" -> False

### SourceVaultRunPrimaryRoute[groupId_String, opts]
プライマリルートの凍結式のゲート付きエグゼキュータ。TargetExprStringを評価なしにパースし、(a)headがReadOnly/SafeCreate SourceVault callableで(b)ReplaySafety "EnvironmentIndependent"のときのみ評価する。Set/SetDelayed/AppendTo/ClaudeAttach/SystemCredentialおよび未分類headは拒否(AutoEvaluate禁止rule準拠)。ClaudeEvalはHoldComplete[SourceVaultRunPrimaryRoute[..]]提案経由でのみ到達する(ClaudeEvalが保存式を直接リリースすることはない)。オプションなし(Options[...]={})。
→ Association

### SourceVaultPromptVersionsUI[normKey_String, prompt_String, opts]
プロンプトグループの保存済みバージョン(SourceVaultFormatPromptRouteList経由)をヘッダーと「LLMに再度聞く」ボタン付きでレンダリングする(バイパスキーをワンショットセットしてLLM経由で再実行)。保存済みバージョンが存在するが自動実行プライマリが未設定のときClaudeEvalがLLMの代わりにこれを表示する。
→ Dynamic UI

### SourceVaultProposeSavedPromptRoute[prompt_String, opts]
ClaudeEvalエントリの保存済みプロンプト提案器(claudecodeからLLM呼び出し前に弱呼び出し)。"ProposedExpression"として、AutoExecuteありEnvironmentIndependentプライマリのときHoldComplete[SourceVaultRunPrimaryRoute[groupId]]、保存バージョンがあるときHoldComplete[SourceVaultPromptVersionsUI[..]]を返す。機能がオフ・ワンショットバイパスキーマッチ・保存バージョン不一致のときStatus NotDispatched。
→ PromptRouteProposal Association
Options: "Caller" -> Automatic

### SourceVaultUpdatePromptRouteMemo[routeId_String, memo_String]
保存済みPromptRouteのMemoフィールドを設定し(チャンネル原子書き換え)、UpdatedAtを更新する。暗号化ルートでもMemoはプレーンテキストで保存される(表示ラベルのため)。SourceVaultFormatPromptRouteListの編集可能Memoセルが使用する。
→ <|"Status"->_, "RouteId"->_, "Channel"->_, "Memo"->_|>

## コンテキスト依存分類

### SourceVaultClassifyPromptReplaySafety[prompt_String, exprString_, contextBinding_]
生成済み式を凍結定数として再生可能かどうかを分類する。ContextBound条件: 式にキャプチャされたnotebookコンテキストが直接埋め込まれている、セッション過渡シンボル(%/Out/In/SelectedCells/NotebookRead/...)を参照、またはプロンプトに指示詞("cell above"等)を含む。EnvironmentIndependentルートのみ自動実行可能。ContextBoundルートはReplayClass HeavyLLMに強制(フレッシュコンテキストでLLM再解決)。
→ <|"ReplaySafety"->"EnvironmentIndependent"|"ContextBound"|"Unknown", "ContextBinding"-><|...|>|>

### SourceVaultClassifyPromptContextDependency[prompt_String]
LLMフリー・プロンプトのみの事前フィルタ。新プロンプトが式生成前に必要とするコンテキストを推論する(SourceVaultClassifyPromptReplaySafetyとは異なり生成済み式を対象としない)。iSVPRDeicticQと指示詞パターンテーブルを共有。notebookの参照と会話履歴の参照を混同しない。何も検出されない場合はfloor空(DependencyKinds {"SelfContained"}, Confidence "Low")。RequiredContextは必要な最低限(floor)。コンテキストプランナーがこれとリクエスト/デフォルトプランを組み合わせる。
→ <|"DependencyKinds"->{...}, "RequiredContext"-><|"Notebook"-><|"Mode"->"None"|"PreviousCellGroup"|"Tail"|"Full"|>, "SelectedCells"->True|False, "History"-><|"Mode"->"None"|"Recent"|>|>, "Confidence"->"High"|"Low", "Reasons"->{...}|>