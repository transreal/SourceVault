# api_thekgchat.md — SourceVault_thekgchat
## 概要
the KG (統合知識グラフ) の補助 View (SourceVault_thekgview.wl) のチャット欄。SourceVault_thekgview.wl の後に読み込む。
公開シンボルは無い。全てを `SourceVault`TheKGChatPrivate`` に置く (仕様: 03_theKG仕様 v0.1 の 18 節)。
外部から使う口は 1 つで、`SourceVault`TheKGViewPrivate`$iTKVChatPort` (<|"Row", "Body", "PL"|>) を View が読む。
流れ: 質問 → the KG から束 (資料とプロンプト) を作る → LLM に聞く (段 l はローカル、段 c はクラウド) → 答えと根拠の資料の一覧を View に出す。
文脈は `SourceVault`` で、接頭辞 `iTKV*` は `SourceVault`TheKGViewPrivate`` の記号、`iTKC*` はこのファイルの記号。
## 設計上の決まり (破ると機密が外へ出るか、FE が固まる)
- 段は "l" と "c" を値で見分け、ほかは断る。「l でなければクラウド」と書かない。
- 段 l が送るのは、この機械か信頼する LAN のローカルの LLM へだけ (iTKCTarget・$iTKCSend)。段 c が送るのは Anthropic か OpenAI の API へだけ (iTKCTargetCloud・$iTKCSendCloud)。
- provider の列は iTKCTarget と iTKCCloudQ の中に値で書いてある。変数にも設定にもしない。NBGetProviderMaxAccessLevel の上限表は所有者が上げられるので、見分けには使わず追加の条件にだけ使う。
- クラウドの道の確かめ (課金 API の許可・日次上限・送り先・PL) は全て iTKCPlanCloud でする。1 つでも外れたら送らない。送るのは PL 0.5 未満の束だけ。束の "SessionLevel" は 0 で、段 l の対話の PL も中身も持ち込まない。
- 確かめた spec (ローカルは URL つきの 3 要素、クラウドは 2 要素) をそのまま Model に渡す。オプション記号には必ず `ClaudeCode`` を付ける。
- 送る呼び出しは、`ClaudeCode`$ClaudeWorkingDirectory` を専用フォルダ (`<iTKGLocalRoot>/chat-tmp`) に替えた Block の中だけ。
- FE を読むのは [聞く] の操作の中 (iTKCPlanCloud の観測と許可) だけ。
- 答えは時限の処理の中で届く。そこで呼んでよいのは iTKVFE["Talking"]・iTKVGet・iTKVOkQ・iTKVPut・$iTKVLater・iTKVRedraw と専用フォルダの掃除だけ。
- 失敗の文 ("Error: …") はサーバーの応答を含みうるので、種類だけを出す。文字列でない答え (Failure はパスを含む) は届いた時点で印に替え、中身を捨てる。
- ローカルの答えは束の外のもの (LLM が道具で読んだもの) を含みうるので、出している間は PL 1.0 と数える。クラウドの答えは束と質問だけから作られるので束の PL と数える (iTKCPL)。
- 送れなかったときは理由によらず質問を欄に戻す (戻すのは iTKCAsk の 1 か所だけ)。下書きを空にするのも戻すのも iTKVRun の外で行う。
## 公開 API
なし。以下は View との結合に必要な内部記号 (`SourceVault`TheKGChatPrivate``) の一覧である。
## 口 (6. 登録と口)
### SourceVault`TheKGViewPrivate`$iTKVChatPort
型: Association, 初期値: <|"Row" -> iTKCRow, "Body" -> iTKCBody, "PL" -> iTKCPL|>
View が読む口。ファイルの最後に 1 回で代入する (途中で読み込みが失敗したときに口だけがある View にしない)。
Row[vid] は入力欄の行、Body[vid, state] は答えの区画、PL[state] は表示中の答えの PL を返す。
### NBAccess`NBRegisterApprovalSetSymbols
読み込み時に `{"$iTKCSend", "$iTKCSendCloud"}` を登録する (iTKCDef で存在を確かめてから)。提案されたコードが送る口を所有者の承認なしに書き換えないため。
## 状態のキー (iTKCState[vid] に iTKVPut で書く)
- "ChatDraft": 欄の文字列。
- "ChatWait": None | <|"Token", "Until", "Seconds", "At", "Question" (1500 字まで), "Tier", "Route" ("Local"|"Cloud"), "Model" ("provider / モデル"), "Citations", "Bare", "PL"|>。
- "ChatLevel": この View の対話で使った PL の最大。下げない (iTKCLevel)。
- "Chat": None | 最後の問答。"Question", "Model", "Tier", "Route", "Citations", "Bare", "At", "PL" と、"Answer" か "Error" のどちらか。
- "Citations" の各要素は 7 つの鍵だけ: "N", "Id", "Kind", "Class", "Title", "Date" (yyyy-mm-dd), "PrivacyLevel"。抜粋は残さない。
- "Bare": 抜粋が空だった (題だけを渡した) 資料の番号の列。
- 読むだけのもの: "Phase" ("Ready" | "NotBuilt" | ほか), "Tier" ("l" | "c"), "Focus" (<|"Seeds" -> …|>), "FrontNb", "Busy"。
## 1. 欄の行
### iTKCDraft[vid] → String
欄に出す文字列。直接の評価でない間は "" を返し、$iTKVFieldStale を True にする。
### iTKCSetDraft[vid, x]
欄の入力を状態へ書く。直接の評価でない間に打った文字は断り、$iTKCMissed に vid を記録する (打った文字は覚えない)。
### $iTKCMissed
型: Association (viewId → True), 初期値: <||>
直接の評価でない間に文字を断った View。次の [聞く] では送らず、欄を戻す。`If[! AssociationQ[...]]` で再読み込みしても保持する。
### iTKCRow[vid] → Row
InputField (BoxID "TheKGChatField", FieldHint "LLM に聞く", FieldSize 24, ContinuousAction True) と [聞く] ボタン。
ReturnKeyDown は Method -> "Queued" で iTKVHold[iTKCAsk[v]] を呼ぶ。MouseDown は iTKVArm で欄を打てる状態に戻す。
## 2. [聞く]
### iTKCAsk[vid_String] → "Sent" | 理由の語 | Missing["Refused"|"FieldRestored"|"NoQuestion"]
[聞く] の入口。iTKVGate["Direct"] が None でなければ Missing["Refused"] を返す。
$iTKCMissed に vid があれば欄を元に戻して Missing["FieldRestored"] を返す。
質問が空なら Missing["NoQuestion"] を返す。
送れなかったときは質問を欄に戻す。iTKVRun が中止された ($Failed) ときは待ちも消す。
### iTKCWorkOr[vid, q] → "Sent" | 理由の語
iTKCWork の途中の Throw を iTKVCaught で受ける。"Stopped" を返し、"聞く途中で止まりました。" を置く。
### iTKCSay[vid, text, word] → word
理由の 1 行を iTKVNote で置き、理由の語を返す。
### iTKCWork[vid, q] → "Sent" | 理由の語
計画を作って送る本体。返す語は次のとおり。
- "NotReady": Phase が Ready でない。
- "Waiting": 前の問いの答えを待っている。
- "NoTier": Tier が "l" でも "c" でもない。
- "Others": ほかのローカルの問いが動いている。
- "NoFolder": 専用フォルダを用意できない。
- "SendFailed": 送る関数が $Failed か Failure を返した。
- 計画の断りの語 (下記)。
待ちは送る前に置く (答えが送る関数の戻る前に届くことがある)。
$iTKVLater[secs + 0.2, HoldComplete[iTKCExpire[v, t]]] で期限を予約する。
答えの関数は必ず Null を返す。
### iTKCBundle[s, q, tier, session, text] → {束, None} | {None, {理由の語, 1 行}}
`iTKVCore["ChatContext", <|"Question", "Seeds", "SessionLevel"|>, "Tier" -> tier]` で束を作る。
Seeds は Focus["Seeds"] から取る。Status が "OK" 以外なら、Status の語をそのまま理由の語にする (文字列でなければ "NoBundle")。
### iTKCPlanLocal[s, q] → <|"Bundle", "Spec", "PL", "Route" -> "Local", "Send" -> $iTKCSend, "Seconds" -> $iTKCSeconds|> | {語, 1 行}
段 l の計画。SessionLevel は "ChatLevel" (既定 0.)。
束は Route "Local"・Tier "l"・QueryPrivacyLevel が 0.51 以上 1. 以下・Prompt が空でない、を満たす必要がある。満たさなければ "NotLocalBundle"。
spec は iTKCTarget[qpl] で決める。
### iTKCPlanCloud[s, q] → <|"Bundle", "Spec", "PL", "Route" -> "Cloud", "Send" -> $iTKCSendCloud, "Seconds" -> $iTKCCloudSeconds|> | {語, 1 行}
段 c の計画。確かめの順序は次のとおり。
1. 必要な関数 (ClaudeQueryAsyncSilent, NBModelCanHandleAccessLevel, NBGetProviderMaxAccessLevel, NBGetNotebookPaidAPIAllowed) が無ければ "NoLLM"。
2. `$ClaudeLLMBreakpoint` が真なら "Breakpoint"。
3. iTKVObserveOr[None, None] で手前のノートを観測する。取れなければ "NoFront"。一覧を作ったときの "FrontNb" と違えば "FrontChanged"。
4. iTKCTargetCloud[] の断りの語。
5. iTKCPaidWhy[nb, spec] の断りの語。
6. 束を作る (SessionLevel 0.、Tier "c")。
7. 束の検査: Route "Cloud"・Tier "c"・qpl と全 Citations の PrivacyLevel が iTKCLowQ・Prompt が空でない。外れたら "NotCloudBundle"。
8. iTKCStaleWhy の断りの語。
9. `NBModelCanHandleAccessLevel[spec, qpl] =!= True` なら "AccessDenied"。
### iTKCLevel[s, pl] → Real
`Max[iTKVPL[s["ChatLevel"]], iTKVPL[pl]]`。
### 断りの文の表
`$iTKCBundleText` と `$iTKCCloudText` は Association (理由の語 → 1 行)。
$iTKCBundleText のキーは "Empty", "RouteDenied", "NoProjection"。
$iTKCCloudText = Join[$iTKCBundleText, …] で、次のキーを持つ。
- "Empty" (上書き), "NoLLM", "Breakpoint", "NoFront", "FrontChanged"
- "CloudCLI", "NotCloudAPI", "CloudURL", "NoModel", "ProviderLimit"
- "PaidNotAllowed", "PaidPaletteDenied", "SpendLimit"
- "NotCloudBundle", "StaleLevel", "MembersUnchecked", "AccessDenied"
## 3. 送り先と送り方
### iTKCUrlQ[x] → True|False
ローカルの接続先の形。http(s)、ホストは localhost・[::1]・IPv4 の数字だけ、任意のポート、パスに空白・@・?・#・逆斜線を含まない。
### iTKCTarget[qpl] → {spec, None} | {None, {語, 1 行}}
ローカルの送り先 (spec = {provider, モデル, URL})。確かめた spec をそのまま送る。
- 必要な関数が無ければ "NoLLM"。
- `$ClaudePrivateModel` が {_String, _String, ___} でない、モデル名が空、または "http" で始まれば "NoModel"。
- provider が "lmstudio"・"freetoken"・"llamacpp" 以外なら "NotLocal"。
- NBGetProviderMaxAccessLevel[provider] が 0.95 未満なら "ProviderLimit"。
- 3 要素目が iTKCUrlQ ならそれを使い、無ければ ClaudeResolvedModelSpec[Take[m, 2]] で解決する。URL が決まらないか先頭 2 要素が食い違えば "NoURL"。
- NBModelCanHandleAccessLevel[spec, qpl] が True でない、または ClaudeLocalLLMAccessCheck (あれば) が True でなければ "AccessDenied"。
### iTKCOthersQ[] → True|False
ほかのローカルの問いが動いているか。`ClaudeCode`Private`$iFallbackActiveTasks` を読むだけで、書かない (:PolicyWaiver: SEP-PRIVATE)。
ScheduledTaskObject は Internal`ScheduledTaskActiveQ で見る。見たことのない形は動いていると数える。ScheduledTasks[] は使わない。
### iTKCFolder[] → String | None
`<SourceVault`TheKGPrivate`iTKGLocalRoot[]>/chat-tmp`。
### iTKCFolderReady[] → String | None
フォルダを作って返す。同名のファイルがあるか作れなければ None。
### iTKCTidy[]
前の問いの残りのサブフォルダを消す (直下の freeze log は残す)。どれかの View が待っている間は消さない。FE に触らない。
### iTKCSendLocal[prompt, callback, spec : {_String, _String, _String}, qpl, secs] → 送る関数の値 | $Failed
`ClaudeQueryAsyncSilent[prompt, callback, ClaudeCode`Model -> spec, ClaudeCode`PrivacyLevel -> qpl, ClaudeCode`Fallback -> False, ClaudeCode`Timeout -> secs, ClaudeCode`Integrations -> {"mcp/sourcevault"}]` を、`ClaudeCode`$ClaudeWorkingDirectory` を専用フォルダにした Block の中で呼ぶ。
Integrations は道具を SourceVault のものに限る (LM Studio の道でだけ効く)。空の列では限れないので必ず名前を書く。
形が合わない引数やフォルダが無いときは $Failed。
### $iTKCSend
型: Function, 初期値: iTKCSendLocal
段 l の送る口。承認なしに書き換えられない (NBRegisterApprovalSetSymbols 登録済み)。
### iTKCCloudQ[p] → True|False
provider が "anthropic" か "openai" (大文字小文字を問わない) か。文字列以外は False。列はここだけに書く。
### iTKCLowQ[x] → True|False
x が数で 0 <= x < 0.5 か (0.5 ちょうどは出せない)。
### iTKCTargetCloud[] → {spec, None} | {None, 語}
パレットの `ClaudeCode`$ClaudeModel` を 1 回だけ読む。判定の順序は次のとおり。
- リストでない → "CloudCLI"
- {_String, _String, ___} でない → "NoModel"
- provider が "claudecode"・"chatgptcodex"・"codex" → "CloudCLI"
- iTKCCloudQ でない → "NotCloudAPI"
- 要素数が 2 でない (URL つき) → "CloudURL"
- モデル名が `[A-Za-z0-9][A-Za-z0-9._:-]{0,99}` に合わない、または "automatic" → "NoModel"
- NBGetProviderMaxAccessLevel[provider] が 0.5 未満 → "ProviderLimit"
- それ以外は {provider, モデル}
### iTKCPaidWhy[nb, spec] → None | 語
- NBGetNotebookPaidAPIAllowed[nb] が True でない → "PaidNotAllowed"
- `ClaudeCode`$iPaletteFallback` が True でない → "PaidPaletteDenied"
- `$ClaudeSpendLimit` が "DailyUSD" を持つ連想で、`ClaudeCode`Private`iClaudeSpendBlockedQ[spec]` が False でない → "SpendLimit" (:PolicyWaiver: SEP-PRIVATE)
### iTKCStaleWhy[s, c] → None | "StaleLevel" | "MembersUnchecked"
構築の後で機密になったものが束にあるかを調べる。ファイルの頭からいまの PL を読み直す。保存していない変更は見えない。
対象は束の全 Citations の Id と、束に題が入った手前の種 (iTKCFrontRefs)、およびその集まりの要素。
### iTKCMembersWhy[refs] → None | 断りの語
集まり (プロジェクト・スレッドなど) の要素が全て出せる段か、を調べる。
- $iTKCMemberSeconds の期限、深さ $iTKCMemberDepth、1 ページ $iTKCMemberPage で走査する。期限は要素の間で見る。
- メールは iTKCMailLevels の表で見る。
- "KGNode"・"KGBackground"・"Source"・"EagleItem" は行の PL だけで見る。
- 集まりが読めない、または PL が低くない要素があれば "StaleLevel"。期限切れか深さ超過は "MembersUnchecked"。
### iTKCMailLevels[] → Association (RecordId → PL)
メール索引を 1 度だけ読んで作る表。同じ RecordId は高いほうを採り、PL の無い行は 1.0 (iTKGPL)。読めなければ <||>。
### iTKCMailLevel[levels, id] → PL | None
メールの Id (iTKGParse が {"object", {rid}}) の表の PL。
### iTKCMembersAt[ref, from_Integer]
`iTKVCore["Edge", ref, "Tier" -> "c", "MemberLimit" -> $iTKCMemberPage, "MemberOffset" -> from]`。集まりの要素の 1 ページ。
### iTKCFrontRefs[s] → {参照...} | {None}
Focus["Seeds"] のうち "Role" が "Front" のものの "Ref"。分からなければ {None} (→ 送らない)。
### iTKCStaleOneQ[ref] → True|False
True なら送らない。.nb のパスが分かれば iTKCFileLevel で読む。
- ノートなのに場所が引けない、または元の記録が AboveTier のとき True。
- Kind "Deck" は、配信 URL (Action "URL") があれば通す。
- 場所の無いもの (知識グラフの点・メール・論文など) は False。
- ref が文字列でも連想でもなければ True。
### iTKCHeadedQ[ref] → True|False
状態セルが見つからないとき読めなかったと数えるか。Adapter が "slideproject" で "Ref" に "FileDigest" が無いものだけ False。
### iTKCFileLevel[path, headed] → PL | None
`SourceVault`TheKGAdaptersPrivate`iTKAFileLevel` を使う (NBFileHeaderPeek も必要)。無ければ None。
### iTKCSendCloud[prompt, callback, spec : {p_String, _String}, qpl, secs] /; iTKCCloudQ[p] && iTKCLowQ[qpl] → 送る関数の値 | $Failed
`ClaudeCode`$ClaudeWorkingDirectory` を専用フォルダにし、`$ClaudeCloudToolLoop = False` にした Block の中で `ClaudeQueryAsyncSilent[prompt, callback, ClaudeCode`Model -> spec, ClaudeCode`PrivacyLevel -> qpl, ClaudeCode`Fallback -> False, ClaudeCode`Timeout -> Round[secs]]` を呼ぶ。
フォルダが無いか `$ClaudeLLMBreakpoint` が真なら $Failed。条件に合わない引数も $Failed。
### $iTKCSendCloud
型: Function, 初期値: iTKCSendCloud
段 c の送る口 (承認登録済み)。
## 4. 受け取りと時間切れ
### iTKCWaitOf[vid, token] → 待ち | None
Token が一致し、Tier が待ちの Tier と同じときだけ待ちを返す。
### iTKCNotNowQ[vid] → True|False
`iTKVFE["Talking"]` が真か、"Busy" が真のときは書けない。
### iTKCFinish[vid, w, more_Association]
"ChatWait" を None にし、"ChatLevel" を更新し、"Chat" に <|w の "Question", "Model", "Tier", "Route", "Citations", "Bare"; "At"; more|> を置く。その後 iTKVRedraw と iTKCTidy を呼ぶ。
### iTKCHttp[r_String] → {番号} | {}
StatusCode や HTTP の後、または括弧内の 400〜599 の番号だけを取る。
### iTKCWhy[r] → String
ローカルの失敗の種類。
- "HTTP nnn"
- "時間切れ"
- "接続できない"
- "そのほかの理由"
文字列以外は "そのほかの理由"。
### iTKCWhyCloud[r] → String
クラウドの失敗の種類。
- 空 → "答えが空だった"
- "HTTP nnn"
- "時間切れ"
- "料金か残高"
- "混雑か回数の上限"
- "認証 (API の鍵)"
- "モデル名"
- "接続できない"
- "そのほかの理由"
Failure なら「質問の中に、外へ出せないノートの場所 (.nb のパス) がありました」。そのほか (文字列でも Failure でもない) は「API の鍵が登録されていないか、送る準備ができなかった」。
単独の credit・billing・quota・insufficient・permission は判定に使わない。
### iTKCAnswer[vid, token, r]
答えの受け口。文字列でなければ、Failure は Failure["Refused", <||>]、それ以外は $Failed に替える。
- 待ちが合わなければ黙って捨てる。
- 書けない間は 0.5 秒後に再試行する (待ちが生きている間だけ)。
- 空でなく "Error" で始まらない文字列なら "Answer" に iTKVClip[…, $iTKCAnswerMax] を置く。"PL" はクラウドの道なら w["PL"]、そうでなければ 1.。
- それ以外は "Error" に「答えをもらえませんでした: 」と種類を置く。"PL" は w["PL"]。
### iTKCExpire[vid, token]
期限の処理。待ちが無ければ iTKCTidy。書けなければ 0.5 秒後に再試行。まだ待っていれば残りの時間で再予約。期限が過ぎていれば iTKCRouteText[w, "Late"] の文を "Error" に置く。
### iTKCCancel[vid]
[やめる]。印を消すだけで LLM は止まらない。後から届いた答えは捨てられる。「(長くて n 分)」を添えて iTKVNote で知らせる。
### iTKCForget[vid]
[消す]。"Chat" を None にする。
## 5. 答えの区画
本体の Dynamic の中で呼ぶので、core も FE も送る口も呼ばない。
### iTKCShown[s] → {"Wait", w} | {"Chat", c} | {"None", None}
Tier が現在の段と同じ待ち、次に問答の順で選ぶ。待っている間は前の答えを出さない。区画と PL の両方がこれを見る。
### iTKCPL[s_Association] → Real
必ず数を返す。None は 0.。答えがあれば iTKCAnswerPL。そうでなければ iTKVPL[PL (既定 1.)]。Association 以外は 1.。
### iTKCAnswerPL[c] → Real
束の PL にするのは、クラウドの道・Tier "c"・PL 0.5 未満の 3 つがそろったときだけ。ほかは 1.。
### iTKCClock[t] → String
`HH:mm`。数でなければ "-"。
### iTKCModelText[x] → String
`iTKCRouteText[x, "Name"] <> " (" <> モデル (80 字まで) <> ")"`。
### iTKCQuestion[x, n]
「質問: …」を太字の iTKVPara で出す。
### iTKCNumbers[a_String] → {Integer...}
答えの中の `[1]`・`[1, 3]`・`［2］` (全角、読点区切りも可) の番号の集合。
### iTKCCiteGrid[vid, cites, used, bare : {}] → Grid
資料の行。[開く] ボタン (iTKVOpenBtn)、`[n] 種類  日  題`、PL の部品を並べる。bare に含まれる番号には「題だけ」を添える。
答えに番号が出てくるものを先に並べ、その題は太字にする。
### iTKCAnswerView[vid, c] → Column
質問・答え・メタ行を並べる。
- 答えが $iTKCLongAnswer 字を超えれば、320 px の縦スクロールにする。
- メタ行は「モデル・時刻・資料 n 件 (うち題だけ m 件)」。
- 資料の一覧と [消す] ボタンを付ける。
- 答えの番号が渡した資料に無ければ警告の 1 行を出す (8 個まで)。
### iTKCFailView[vid, c] → Column
"Error" の文 (警告色)、質問、[消す]。
### iTKCWaitView[vid, w] → Column
「<モデル> に聞いています (HH:mm から)」、質問 (70 字まで)、[やめる]。
### $iTKCCloudLine
型: String, 初期値: "段 c: パレットで選んだ Anthropic か OpenAI の API に聞きます。質問と、資料の題・抜粋が外へ出ます。従量課金です。"
段 c の区画の先頭に出す固定の 1 行。モデル名は入れない (本体は選択が替わっても描き直されない)。
### iTKCBody[vid, s_Association] → 式 | Nothing
Tier が "c" で Phase が "Ready" のときだけ $iTKCCloudLine の行を先頭に足す。それ以外は iTKCBox の結果をそのまま返す。Association 以外の引数は Nothing (未評価のまま返ると状態の全体が本体に入ってしまう)。
### iTKCBox[vid, x] → 式 | Nothing
iTKCShown の結果から、Wait → iTKCWaitView、Chat で "Answer" が文字列 → iTKCAnswerView、Chat → iTKCFailView、それ以外 → Nothing を選ぶ。
## 他ファイルで定義される記号 (このファイルの本文には現れない)
- iTKCState[vid]: View の状態の連想を返す。
- iTKCDef[sym]: 記号が定義済みかの確認。
- iTKCWaitingQ[w]: 待ちがまだ生きているか。
- iTKCRouteText[w, key]: key は "Name", "Others", "SendFailed", "Late", "Cancel"。経路 (Local/Cloud) ごとの文を返す。
- iTKCCloudRouteQ[x]: 待ちか問答の "Route" が "Cloud" か。
- $iTKCSeconds, $iTKCCloudSeconds: 送る関数に渡す制限秒数。ローカルとクラウド。
- $iTKCMemberSeconds, $iTKCMemberDepth, $iTKCMemberPage: iTKCMembersWhy の期限・深さ・1 ページの件数。
- $iTKCAnswerMax: 答えの最大文字数。$iTKCLongAnswer: スクロール枠にする閾値の文字数。