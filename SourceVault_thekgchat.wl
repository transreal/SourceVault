(* ::Package:: *)

(* :CodePrivacyLevel: 0.0 *)

(* SourceVault_thekgchat.wl -- the KG (統合知識グラフ) の補助 View のチャット欄 (2 回目、2026-12-30)。UTF-8 (BOM なし、LF)。
   仕様: SourceVault_info/design/.../03_theKG仕様 v0.1 の 18 節。View (SourceVault_thekgview.wl) の後に読み込む。公開の名前は作らない。

   質問 → the KG から束 (資料とプロンプト) を作る → LLM に聞く (手元の段 l はローカル、出せる段 c はクラウド) → 答えと、根拠の資料の一覧を View に出す。
   節の並び:
     1. 欄の行      2. [聞く]      3. 送り先と送り方      4. 受け取りと時間切れ      5. 答えの区画      6. 登録と口

   決まり (破ると、機密が外へ出るか、FE が固まる):
     - 段は "l" と "c" を値で見分け、ほかは断る (「l でなければクラウド」と書くと、状態が壊れたときに外へ出る)。
     - 手元の段 (l) が送るのは、この機械か信頼する LAN のローカルの LLM へだけ (iTKCTarget・$iTKCSend)。出せる段 (c) が送るのは、Anthropic か OpenAI の API へだけ (iTKCTargetCloud・$iTKCSendCloud)。
       provider の列は、iTKCTarget と iTKCCloudQ の中に値で書いてある (変数にも設定にもしない)。上限の表 (NBGetProviderMaxAccessLevel) は所有者が上げられるので、見分けには使わず、追加の条件にだけ使う。
     - クラウドの道の確かめ (課金 API の許可・日次上限・送り先・PL) は、全部 iTKCPlanCloud でする (送る関数の側の確かめに頼らない)。1 つでも外れたら送らない。送るのは 0.5 未満の束だけで、段 l の対話の PL も中身も持ち込まない。
     - 確かめた spec (ローカルは URL つきの 3 要素、クラウドは 2 要素) を、そのまま Model に渡す。オプションの記号には必ず ClaudeCode` を付ける (このファイルの私的な記号を作らない。いまの OptionValue は名前だけで合わせるが、それに頼らない。届かなければ、既定のモデル = クラウドへ行きうる)。
     - 送る呼び出しは、作業フォルダの変数を専用のフォルダに替えた Block の中だけ (送る関数は、束と答えを一時ファイルに書く。それを the KG の専用のフォルダに置くため)。
     - FE を読むのは、[聞く] の操作の中 (iTKCPlanCloud の観測と許可) だけ。
     - 答えは時限の処理の中で届く。そこで呼んでよいのは iTKVFE["Talking"]・iTKVGet・iTKVOkQ・iTKVPut・$iTKVLater・iTKVRedraw と、専用のフォルダの掃除だけ。
     - 失敗の文 ("Error: …") はサーバーの応答の一部を含みうるので、種類だけを出す。文字列でない答え (Failure はパスを含む) は、届いた時点で印に替え、中身を捨てる。
     - ローカルの答えは束の外のもの (ローカルの LLM が道具で読んだもの) を含みうるので、出している間は PL 1.0 と数える。クラウドの答えは束と質問だけから作られるので、束の PL と数える (iTKCPL)。 *)

BeginPackage["SourceVault`"];

Begin["`TheKGChatPrivate`"];

$iTKCSeconds = 600;         (* 答えを待つ秒数 (ローカル)。送るときの Timeout も同じ *)
$iTKCCloudSeconds = 300;    (* クラウドの答えを待つ秒数。過ぎると claudecode が送信を止めて答えを捨てる (料金はかかったまま) *)
$iTKCAnswerMax = 6000;      (* 残す答えの字数 *)
$iTKCLongAnswer = 600;      (* これより長い答えは、高さを限った枠に入れる *)
$iTKCMemberPage = 500;      (* 集まりの要素を 1 回に取り出す数 *)
$iTKCMemberDepth = 3;       (* 集まりの中の集まりをたどる深さ (資料の集まりの要素が 1)。もっと深ければ送らない *)
$iTKCMemberSeconds = 4;     (* 集まりの要素の確かめにかける秒数。終わらなければ送らない *)

SetAttributes[iTKCDef, HoldFirst];
iTKCDef[f_] := Length[DownValues[f]] > 0;
(* 状態の連想。無ければ <||> *)
iTKCState[vid_] := Replace[SourceVault`TheKGViewPrivate`iTKVGet[vid], Except[_Association] -> <||>];
(* 待ちの印が期限内か *)
iTKCWaitingQ[w_] := AssociationQ[w] && NumericQ[Lookup[w, "Until", None]] && AbsoluteTime[] < w["Until"];
(* 待ち・問答がクラウドのものか。"Route" の無い古いものはローカルと数える *)
iTKCCloudRouteQ[x_] := AssociationQ[x] && Lookup[x, "Route", None] === "Cloud";
(* 道で違う文。ローカルの文は 1 回目のまま *)
iTKCRouteText[x_, key_] := If[iTKCCloudRouteQ[x], $iTKCRouteText["Cloud"], $iTKCRouteText["Local"]][key];
$iTKCRouteText = <|
  "Local" -> <|"Name" -> "ローカルの LLM", "Others" -> "ローカルの LLM が、ほかの仕事か、前にやめた問いの答えをまだ作っています。終わってから聞いてください。", "SendFailed" -> "ローカルの LLM に送れませんでした。",
    "Late" -> "答えが来ませんでした。時間切れか、ほかのローカルの LLM の仕事が後から始まったためです。", "Cancel" -> "聞くのをやめました。LLM の側の仕事は止まらないので、終わるまでは次を聞けません"|>,
  "Cloud" -> <|"Name" -> "クラウドの LLM", "Others" -> "LLM が、ほかの仕事か、前にやめた問いの答えをまだ作っています。終わってから聞いてください。", "SendFailed" -> "クラウドの LLM に送れませんでした。",
    "Late" -> "答えが来ませんでした。時間切れか、ほかの LLM の仕事が後から始まったためです。", "Cancel" -> "聞くのをやめました。送った問いは取り消せず、料金がかかることがあります。届いた答えは捨てます。終わるまでは次を聞けません"|>|>;

(* ================================================================
   1. 欄の行 (殻に 1 回だけ入る。値は Dynamic が状態から読む)
   ================================================================ *)

(* 所有者の直接の評価でない間に打った文字を断った View (viewId → True)。画面の欄と状態の文字が違うので、次の [聞く] では送らない。打った文字は覚えない *)
If[! AssociationQ[$iTKCMissed], $iTKCMissed = <||>];
iTKCDraft[vid_] := If[SourceVault`TheKGViewPrivate`iTKVGate["Direct"] =!= None, SourceVault`TheKGViewPrivate`$iTKVFieldStale = True; "", SourceVault`TheKGViewPrivate`iTKVStr[Lookup[iTKCState[vid], "ChatDraft", ""]]];
iTKCSetDraft[vid_, x_] := Which[! StringQ[x], Null,
  SourceVault`TheKGViewPrivate`iTKVGate["Direct"] === None, KeyDropFrom[$iTKCMissed, vid]; SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatDraft" -> x|>],
  KeyExistsQ[SourceVault`TheKGViewPrivate`$iTKVStore, vid],
    $iTKCMissed = Append[KeyTake[$iTKCMissed, Keys[SourceVault`TheKGViewPrivate`$iTKVStore]], vid -> True];
    SourceVault`TheKGViewPrivate`$iTKVFieldStale = True; SourceVault`TheKGViewPrivate`iTKVRedrawLater[];];

(* 検索欄 (iTKVSearchRow) と同じ 2 重の包み。BoxID は、手放したパレットの欄を打てる状態に戻すとき (iTKVArm) の名前 *)
iTKCRow[vid_] := With[{v = vid}, Row[{
  EventHandler[EventHandler[InputField[Dynamic[SourceVault`TheKGViewPrivate`$iTKVField; iTKCDraft[v], (iTKCSetDraft[v, #]) &, TrackedSymbols :> {SourceVault`TheKGViewPrivate`$iTKVField}], String,
      ContinuousAction -> True, FieldSize -> 24, FieldHint -> "LLM に聞く", BoxID -> "TheKGChatField"],
    {"ReturnKeyDown" :> SourceVault`TheKGViewPrivate`iTKVHold[iTKCAsk[v]]}, Method -> "Queued"],
    {"MouseDown" :> SourceVault`TheKGViewPrivate`iTKVArm[v, "TheKGChatField"]}, Method -> "Preemptive", PassEventsDown -> True],
  SourceVault`TheKGViewPrivate`iTKVBtn["聞く", iTKCAsk[v]]}, " "]];

(* ================================================================
   2. [聞く] (Queued のボタンか Enter)
   ================================================================ *)

(* 送れなかったときは、理由によらず、質問を欄に戻す (戻すのは、ここの 1 か所だけ)。
   下書きを空にするのも戻すのも iTKVRun の外 (中で変えると「操作の間に打っていた」と数えられ、入力が作業ノートへ戻らない)。
   iTKVRun が中止されたとき (r が $Failed のまま) は、置いた待ちも消す *)
iTKCAsk[vid_String] := Module[{q, r = $Failed},
  If[SourceVault`TheKGViewPrivate`iTKVGate["Direct"] =!= None, Return[Missing["Refused"], Module]];
  If[KeyExistsQ[$iTKCMissed, vid],
    KeyDropFrom[$iTKCMissed, vid]; SourceVault`TheKGViewPrivate`$iTKVField++;
    If[SourceVault`TheKGViewPrivate`iTKVOkQ[iTKCState[vid]],
      SourceVault`TheKGViewPrivate`iTKVNote[vid, "コードの評価中に打った文字は受け取れなかったので、欄を元に戻しました。確かめてから、もう一度聞いてください。"]; SourceVault`TheKGViewPrivate`iTKVRedraw[]];
    Return[Missing["FieldRestored"], Module]];
  q = SourceVault`TheKGViewPrivate`iTKVNoBreak[iTKCDraft[vid]];
  If[q === "", Return[Missing["NoQuestion"], Module]];
  SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatDraft" -> ""|>]; SourceVault`TheKGViewPrivate`$iTKVField++;
  WithCleanup[
    r = SourceVault`TheKGViewPrivate`iTKVRun[vid, {"Ask", q}, iTKCWorkOr[vid, q]],
    If[r =!= "Sent", With[{s = iTKCState[vid]}, If[SourceVault`TheKGViewPrivate`iTKVOkQ[s],
      If[r === $Failed, SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatWait" -> None|>]];
      If[Lookup[s, "ChatDraft", ""] === "", SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatDraft" -> q|>]; SourceVault`TheKGViewPrivate`$iTKVField++]]]]];
  r];

(* 途中の Throw は、ここで受ける。iTKVRun まで抜けると、関連の一覧とカードまで消える *)
iTKCWorkOr[vid_, q_] := With[{x = SourceVault`TheKGViewPrivate`iTKVCaught[iTKCWork[vid, q], "Stopped"]},
  If[x === "Stopped", SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatWait" -> None|>]; iTKCSay[vid, "聞く途中で止まりました。", x], x]];
(* 送らなかった理由の 1 行を置いて、理由の語を返す *)
iTKCSay[vid_, text_String, word_String] := (SourceVault`TheKGViewPrivate`iTKVNote[vid, text]; word);

$iTKCBundleText = <|"Empty" -> "関連するものが見つからなかったので、聞いていません。", "RouteDenied" -> "出せない資料が混ざったので、聞いていません。", "NoProjection" -> "the KG を読めないので、聞いていません。"|>;

(* クラウドの道で、送らないときの 1 行 *)
$iTKCCloudText = Join[$iTKCBundleText, <|
  "Empty" -> "出せる段には、関連するものが見つからなかったので、聞いていません。",
  "NoLLM" -> "LLM に聞く関数 (claudecode) が読み込まれていないので、聞いていません。",
  "Breakpoint" -> "LLM のブレークポイントが有効なので、聞いていません。パレットの [BreakPtr] を切ると聞けます。",
  "NoFront" -> "手前の作業ノートが分からないので、聞いていません。作業ノートを手前にして [更新] を押してください。",
  "FrontChanged" -> "手前のノートが替わっているので、聞いていません。[更新] を押してから聞いてください。",
  "CloudCLI" -> "パレットのモデルが CLI のものなので、聞いていません。パレットの [P:] で Anthropic か OpenAI を選ぶか、手元の段 (l) に替えてください。",
  "NotCloudAPI" -> "パレットのモデルが Anthropic・OpenAI の API のものでないので、聞いていません。パレットの [P:] で Anthropic か OpenAI を選んでください。",
  "CloudURL" -> "選ばれているモデルに接続先の URL が付いているので、聞いていません。パレットの [P:] でモデルを選び直してください。",
  "NoModel" -> "パレットでモデルが選ばれていないので、聞いていません。パレットの [P:] で選んでください。",
  "ProviderLimit" -> "この送り先には、出せる段のものを渡せない設定なので、聞いていません。",
  "PaidNotAllowed" -> "見出しに出ている手前のノートで課金 API が許可されていないので、聞いていません (従量課金です)。そのノートをクリックしてから、パレットの [Paid API] を Allowed にしてください。すでに Allowed と出ているときは、1 度 Denied にしてから Allowed に戻してください。",
  "PaidPaletteDenied" -> "パレットの [Paid API] が Denied と出ているので、聞いていません。Allowed にすると聞けます。",
  "SpendLimit" -> "今日の料金の上限に達しているので、聞いていません。",
  "NotCloudBundle" -> "資料の束が出せる段のものでないので、聞いていません。",
  "StaleLevel" -> "資料の中に、いまも出せる段のものだと確かめられないものがあるので、聞いていません。[構築] してから聞いてください。それでも同じなら、登録したノートに公開の宣言 (パレットの ☁ Public) が無いか、スライドのファイルの場所が登録されていません。",
  "MembersUnchecked" -> "資料の中の集まり (プロジェクト・スレッドなど) が大きく、中のものがいまも出せる段のものかを確かめきれなかったので、聞いていません。もう 1 度 [聞く] を押すか、質問の語を替えてください。手元の段 (l) なら聞けます。",
  "AccessDenied" -> "この送り先には、この資料を渡せないので、聞いていません。"|>];

(* 束を作る → {束, None} | {None, {理由の語, 1 行}}。session = この段の対話で使った PL。text = 断りの文の表 *)
iTKCBundle[s_, q_, tier_String, session_, text_] := Module[{c, status},
  c = SourceVault`TheKGViewPrivate`iTKVCore["ChatContext",
    <|"Question" -> q, "Seeds" -> With[{f = Lookup[s, "Focus", None]}, If[AssociationQ[f], Lookup[f, "Seeds", {}], {}]], "SessionLevel" -> session|>, "Tier" -> tier];
  status = If[AssociationQ[c], Lookup[c, "Status", None], None];
  If[status === "OK", {c, None}, {None, {If[StringQ[status], status, "NoBundle"], Lookup[text, status, "資料を集められなかったので、聞いていません。"]}}]];

(* 計画 (手元の段) → <|"Bundle", "Spec", "PL", "Route", "Send", "Seconds"|> | {理由の語, 1 行} *)
iTKCPlanLocal[s_, q_] := Module[{c, bad, qpl, spec},
  iTKCTidy[];
  {c, bad} = iTKCBundle[s, q, "l", Lookup[s, "ChatLevel", 0.], $iTKCBundleText];
  If[bad =!= None, Return[bad, Module]];
  qpl = Lookup[c, "QueryPrivacyLevel", None];
  If[! (Lookup[c, {"Route", "Tier"}, None] === {"Local", "l"} && NumericQ[qpl] && 0.51 <= qpl <= 1. && StringQ[Lookup[c, "Prompt", None]] && c["Prompt"] =!= ""),
    Return[{"NotLocalBundle", "資料の束が手元の段のものでないので、聞いていません。"}, Module]];
  {spec, bad} = iTKCTarget[qpl];
  If[bad =!= None, Return[bad, Module]];
  <|"Bundle" -> c, "Spec" -> spec, "PL" -> qpl, "Route" -> "Local", "Send" -> $iTKCSend, "Seconds" -> $iTKCSeconds|>];

(* 計画 (出せる段)。課金と送り先の確かめを先に済ませ、断るなら束を作らない。
   手前のノートは観測し直し、一覧を作ったときのもの (見出しと種のもの) と同じときだけ進む: 許可を読むノートと、種のノートを食い違わせない。
   束の "SessionLevel" は 0: 段 l の対話の PL は段 c に持ち込まない (前の問答は束に渡らないので、中身も混ざらない) *)
iTKCPlanCloud[s_, q_] := Module[{no, nb, spec, bad, c, qpl},
  no[word_] := {word, $iTKCCloudText[word]};
  If[! (iTKCDef[ClaudeCode`ClaudeQueryAsyncSilent] && iTKCDef[NBAccess`NBModelCanHandleAccessLevel] && iTKCDef[NBAccess`NBGetProviderMaxAccessLevel] && iTKCDef[NBAccess`NBGetNotebookPaidAPIAllowed]), Return[no["NoLLM"], Module]];
  If[TrueQ[ClaudeCode`$ClaudeLLMBreakpoint], Return[no["Breakpoint"], Module]];
  nb = Replace[SourceVault`TheKGViewPrivate`iTKVObserveOr[None, None], {{_, _, n_NotebookObject} :> n, _ -> None}];
  If[nb === None, Return[no["NoFront"], Module]];
  If[nb =!= Lookup[s, "FrontNb", None], Return[no["FrontChanged"], Module]];
  {spec, bad} = iTKCTargetCloud[];
  If[bad =!= None, Return[no[bad], Module]];
  bad = iTKCPaidWhy[nb, spec];
  If[bad =!= None, Return[no[bad], Module]];

  iTKCTidy[];
  {c, bad} = iTKCBundle[s, q, "c", 0., $iTKCCloudText];
  If[bad =!= None, Return[bad, Module]];
  qpl = Lookup[c, "QueryPrivacyLevel", None];
  If[! (Lookup[c, {"Route", "Tier"}, None] === {"Cloud", "c"} && iTKCLowQ[qpl] && StringQ[Lookup[c, "Prompt", None]] && c["Prompt"] =!= "" &&
      MatchQ[Lookup[c, "Citations", None], {___Association}] && AllTrue[c["Citations"], iTKCLowQ[Lookup[#, "PrivacyLevel", None]] &]), Return[no["NotCloudBundle"], Module]];
  bad = iTKCStaleWhy[s, c];
  If[bad =!= None, Return[no[bad], Module]];
  If[NBAccess`NBModelCanHandleAccessLevel[spec, qpl] =!= True, Return[no["AccessDenied"], Module]];
  <|"Bundle" -> c, "Spec" -> spec, "PL" -> qpl, "Route" -> "Cloud", "Send" -> $iTKCSendCloud, "Seconds" -> $iTKCCloudSeconds|>];

(* → "Sent" | 送らなかった理由の語。"Draft" と "ChatDraft" は書かない *)
iTKCWork[vid_, q_] := Module[{s = iTKCState[vid], plan, c, spec, qpl, secs, token, now, r},
  If[Lookup[s, "Phase", None] =!= "Ready", Return[iTKCSay[vid, If[Lookup[s, "Phase", None] === "NotBuilt", "the KG がまだ構築されていないので、聞いていません。", "the KG をまだ読めていないので、聞いていません。[更新] を押してから聞いてください。"], "NotReady"], Module]];
  If[iTKCWaitingQ[Lookup[s, "ChatWait", None]], Return[iTKCSay[vid, "前の問いの答えを待っています。", "Waiting"], Module]];
  plan = Switch[Lookup[s, "Tier", None], "l", iTKCPlanLocal[s, q], "c", iTKCPlanCloud[s, q], _, {"NoTier", "表示の段が分からないので、聞いていません。段を選び直してから聞いてください。"}];
  If[! AssociationQ[plan], Return[iTKCSay[vid, Last[plan], First[plan]], Module]];
  {c, spec, qpl, secs} = Lookup[plan, {"Bundle", "Spec", "PL", "Seconds"}];
  If[iTKCOthersQ[], Return[iTKCSay[vid, iTKCRouteText[plan, "Others"], "Others"], Module]];
  If[iTKCFolderReady[] === None, Return[iTKCSay[vid, "一時ファイルを置く専用のフォルダを用意できないので、聞いていません。", "NoFolder"], Module]];

  (* 答えは送る関数が戻る前に届くことがあるので、待ちは送る前に置く *)
  token = CreateUUID[]; now = AbsoluteTime[];
  SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatWait" -> <|"Token" -> token, "Until" -> now + secs, "Seconds" -> secs, "At" -> now, "Question" -> StringTake[q, UpTo[1500]], "Tier" -> c["Tier"], "Route" -> plan["Route"], "Model" -> spec[[1]] <> " / " <> spec[[2]],
      (* 資料は 7 つの鍵だけ。日付は日 (yyyy-mm-dd) だけにする *)
      "Citations" -> (KeyTake[Append[#, "Date" -> SourceVault`TheKGViewPrivate`iTKVDay[Lookup[#, "Date", ""]]], {"N", "Id", "Kind", "Class", "Title", "Date", "PrivacyLevel"}] & /@ Select[Lookup[c, "Citations", {}], AssociationQ]),
      (* 抜粋が空だった (題だけを渡した) 資料の番号。抜粋そのものは残さない *)
      "Bare" -> Cases[Lookup[c, "Citations", {}], a_Association /; Lookup[a, "Excerpt", None] === "" :> Lookup[a, "N", 0]], "PL" -> N[qpl]|>,
    "ChatLevel" -> iTKCLevel[s, qpl]|>];
  With[{v = vid, t = token}, SourceVault`TheKGViewPrivate`$iTKVLater[secs + 0.2, HoldComplete[iTKCExpire[v, t]]]];
  (* 答えの関数は必ず Null を返す (列を返すと、呼び手がその要素を関数として呼ぶ) *)
  r = plan["Send"][c["Prompt"], With[{v = vid, t = token}, Function[x, iTKCAnswer[v, t, x]; Null]], spec, qpl, secs];
  (* Null を含むほかの値からは、受け付けたかどうか分からない。答えか期限を待つ *)
  If[r === $Failed || Head[r] === Failure,
    If[iTKCWaitOf[vid, token] =!= None, SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatWait" -> None|>]];
    iTKCSay[vid, iTKCRouteText[plan, "SendFailed"], "SendFailed"], "Sent"]];
(* この View の対話で使った PL の最大。下げない *)
iTKCLevel[s_, pl_] := Max[SourceVault`TheKGViewPrivate`iTKVPL[Lookup[s, "ChatLevel", 0.]], SourceVault`TheKGViewPrivate`iTKVPL[pl]];

(* ================================================================
   3. 送り先と送り方 (仕様 18 節。ローカル、その後にクラウド)
   ================================================================ *)

(* 接続先の形。ホストは localhost・[::1]・IPv4 の数字だけで、@・?・#・逆斜線を許さない。読み方が分かれうる形の URL
   (判定の見る機械と、実際の行き先が違いうるもの) を、ここで落とす *)
iTKCUrlQ[x_] := StringQ[x] && StringMatchQ[x, RegularExpression["https?://(?:(?i:localhost)|\\[::1\\]|[0-9]{1,3}(?:\\.[0-9]{1,3}){3})(?::[0-9]{1,5})?(?:/[^\\s@?#\\\\]*)?"]];
(* → {spec, None} | {None, {理由の語, 1 行}}。spec = {provider, モデル, URL}。確かめるのも送るのも、この spec *)
iTKCTarget[qpl_] := Module[{m, max, spec, no},
  no[word_, text_] := {None, {word, text}};
  If[! (iTKCDef[ClaudeCode`ClaudeQueryAsyncSilent] && iTKCDef[ClaudeCode`ClaudeResolvedModelSpec] && iTKCDef[NBAccess`NBModelCanHandleAccessLevel] && iTKCDef[NBAccess`NBGetProviderMaxAccessLevel]),
    Return[no["NoLLM", "LLM に聞く関数 (claudecode) が読み込まれていないので、聞いていません。"], Module]];
  m = ClaudeCode`$ClaudePrivateModel;
  (* 自動の解決は、モデルの名前が分からないと、2 番目に URL を入れることがある *)
  If[! MatchQ[m, {_String, _String, ___}] || StringTrim[m[[2]]] === "" || StringStartsQ[StringTrim[m[[2]]], "http", IgnoreCase -> True],
    Return[no["NoModel", "ローカルの LLM のモデルが選ばれていないので、聞いていません。パレットで選んでください。"], Module]];
  If[! MemberQ[{"lmstudio", "freetoken", "llamacpp"}, ToLowerCase[m[[1]]]],
    Return[no["NotLocal", "機密用に選ばれているモデルがローカルの LLM でないので、聞いていません。"], Module]];
  max = NBAccess`NBGetProviderMaxAccessLevel[m[[1]]];
  If[! (NumericQ[max] && max >= 0.95), Return[no["ProviderLimit", "このローカルの LLM には、手元の段のものを渡せない設定なので、聞いていません。"], Module]];
  spec = If[Length[m] >= 3 && iTKCUrlQ[m[[3]]], Take[m, 3], ClaudeCode`ClaudeResolvedModelSpec[Take[m, 2]]];
  If[! (MatchQ[spec, {_String, _String, _String, ___}] && iTKCUrlQ[spec[[3]]] && Take[spec, 2] === Take[m, 2]),
    Return[no["NoURL", "ローカルの LLM の接続先が分からないので、聞いていません。"], Module]];
  spec = Take[spec, 3];
  If[NBAccess`NBModelCanHandleAccessLevel[spec, qpl] =!= True || (iTKCDef[ClaudeCode`ClaudeLocalLLMAccessCheck] && ClaudeCode`ClaudeLocalLLMAccessCheck[spec, qpl] =!= True),
    Return[no["AccessDenied", "このローカルの LLM の接続先には、手元の段のものを渡せないので、聞いていません。"], Module]];
  {spec, None}];

(* ほかのローカルの問いが動いているか。ClaudeQueryAsync のローカルの問いは全体で 1 本で、新しい問いは前の問いの監視を止めてしまう。
   一覧の中の、いま動いている時限の処理だけを数える (止まったものが残っていても、断り続けない)。
   ScheduledTasks[] は使わない: Wolfram 15.0 では CreateScheduledTask の処理を返さず、クラウドへ問い合わせる (claudecode.wl の iSharedPollingTasksAlive の注と、この機械での確かめ)。
   見たことのない形のものは、動いていると数える。一覧が読めなければ、確かめずに進む *)
iTKCOthersQ[] := With[{l = ClaudeCode`Private`$iFallbackActiveTasks}, (* :PolicyWaiver: SEP-PRIVATE ほかの問いを消さないために内部の一覧を読むだけで、書かない (同じことが分かる公開の口が無い) *)
  ListQ[l] && AnyTrue[l, If[Head[#] === ScheduledTaskObject, TrueQ[Quiet[Internal`ScheduledTaskActiveQ[#]]], True] &]];

(* 一時ファイルの専用のフォルダ (the KG の手元の置き場の下) | None *)
iTKCFolder[] := If[iTKCDef[SourceVault`TheKGPrivate`iTKGLocalRoot], With[{r = SourceVault`TheKGPrivate`iTKGLocalRoot[]}, If[StringQ[r] && r =!= "", FileNameJoin[{r, "chat-tmp"}], None]], None];
iTKCFolderReady[] := With[{d = iTKCFolder[]}, Which[d === None, None, DirectoryQ[d], d, FileExistsQ[d], None, True, Quiet[CreateDirectory[d, CreateIntermediateDirectories -> True]]; If[DirectoryQ[d], d, None]]];
(* 前の問いの残り (サブフォルダだけ。直下の freeze log は残す) を消す。どれかの View が待っている間は消さない。ファイルの操作だけで、FE に触らない *)
iTKCTidy[] := With[{d = iTKCFolder[]}, If[StringQ[d] && DirectoryQ[d] && NoneTrue[Values[SourceVault`TheKGViewPrivate`$iTKVStore], AssociationQ[#] && iTKCWaitingQ[Lookup[#, "ChatWait", None]] &],
  Scan[Quiet[DeleteDirectory[#, DeleteContents -> True]] &, Select[FileNames["*", d], DirectoryQ]]];];

(* 送る口。引数は prompt・答えの関数・spec・PL・秒 → 送る関数の値 | $Failed。
   Block が要るのは、送る準備 (一時フォルダを作る) の間だけ。監視はフォルダの絶対パスを持つ。
   Integrations は、渡す道具を SourceVault のものだけに限るため。空の列では限れないので、必ず名前を書く (LM Studio の道でだけ効く) *)
iTKCSendLocal[prompt_String, callback_, spec : {_String, _String, _String}, qpl_?NumericQ, secs_?NumericQ] := With[{dir = iTKCFolderReady[]}, If[dir === None, $Failed,
  Block[{ClaudeCode`$ClaudeWorkingDirectory = dir},
    ClaudeCode`ClaudeQueryAsyncSilent[prompt, callback, ClaudeCode`Model -> spec, ClaudeCode`PrivacyLevel -> qpl, ClaudeCode`Fallback -> False, ClaudeCode`Timeout -> secs, ClaudeCode`Integrations -> {"mcp/sourcevault"}]]]];
iTKCSendLocal[___] := $Failed;
$iTKCSend = iTKCSendLocal;

(* ---------------- クラウド (出せる段) ---------------- *)
(* 送ってよい provider。列はここだけに書く。列の外のものは、ここで断る (どこへ行くかを、送る関数に任せない) *)
iTKCCloudQ[p_String] := MemberQ[{"anthropic", "openai"}, ToLowerCase[p]];
iTKCCloudQ[_] := False;
(* 出せる段の PL か (0.5 ちょうどは出せない) *)
iTKCLowQ[x_] := NumericQ[x] && TrueQ[0 <= x < 0.5];
(* パレットでいま選ばれているモデル → {{provider, モデル}, None} | {None, 理由の語}。読むのは 1 回だけで、後で選択が替わっても、送るのは確かめた spec。
   3 要素 (URL つき) は断る: 送り先を、公式の 2 つの API に限る。モデル名は、英数字で始まる短い名前に限る *)
iTKCTargetCloud[] := With[{m = ClaudeCode`$ClaudeModel}, Which[
  ! ListQ[m], {None, "CloudCLI"},
  ! MatchQ[m, {_String, _String, ___}], {None, "NoModel"},
  MemberQ[{"claudecode", "chatgptcodex", "codex"}, ToLowerCase[m[[1]]]], {None, "CloudCLI"},
  ! iTKCCloudQ[m[[1]]], {None, "NotCloudAPI"},
  Length[m] =!= 2, {None, "CloudURL"},
  ! StringMatchQ[m[[2]], RegularExpression["[A-Za-z0-9][A-Za-z0-9._:-]{0,99}"]] || ToLowerCase[m[[2]]] === "automatic", {None, "NoModel"},
  With[{max = NBAccess`NBGetProviderMaxAccessLevel[m[[1]]]}, ! (NumericQ[max] && TrueQ[max >= 0.5])], {None, "ProviderLimit"},
  True, {m, None}]];
(* 課金してよいか → None | 理由の語。手前のノートの許可と、パレットに出ている値の両方が要る (画面に Denied と出ているときには送らない。2 つは食い違うことがある)。
   日次上限は、所有者が決めているときだけ見る *)
iTKCPaidWhy[nb_, spec_] := Which[
  NBAccess`NBGetNotebookPaidAPIAllowed[nb] =!= True, "PaidNotAllowed",
  ClaudeCode`$iPaletteFallback =!= True, "PaidPaletteDenied",
  With[{l = ClaudeCode`$ClaudeSpendLimit}, AssociationQ[l] && NumberQ[Lookup[l, "DailyUSD", None]]] && iTKCDef[ClaudeCode`Private`iClaudeSpendBlockedQ] && (* :PolicyWaiver: SEP-PRIVATE 所有者の決めた日次上限を見るだけ (同じことが分かる公開の口が無い) *)
    ClaudeCode`Private`iClaudeSpendBlockedQ[spec] =!= False, "SpendLimit", (* :PolicyWaiver: SEP-PRIVATE 上に同じ *)
  True, None];

(* 構築の後で機密になったものが束にあるか。投影の PL は構築したときの値なので、ノートは、送る前にファイルの頭からいまの PL を読み直す (使うのは PL の数だけ)。
   見るのは、資料の全部と、束に題が入った手前のものと、その中の集まりの要素。保存していない変更は見えない。
   → None (送ってよい) | 断りの語 ("StaleLevel" | "MembersUnchecked") *)
iTKCStaleWhy[s_, c_] := With[{refs = DeleteDuplicates[Join[Lookup[#, "Id", None] & /@ c["Citations"], If[Lookup[c, "Front", None] === None, {}, iTKCFrontRefs[s]]]]},
  If[AnyTrue[refs, iTKCStaleOneQ], "StaleLevel", iTKCMembersWhy[refs]]];
(* 集まり (プロジェクト・スレッドなど) の題と要約は要素から作られるので、要素が全部いまも出せるときだけ送る (保管が段 c に入れる決まりと同じ)。
   メールは、索引を 1 度だけ読んで作った表で見る (iTKCMailLevels)。ほかは、資料の行と同じ iTKCStaleOneQ。1 つの Id は 1 度だけ見る。
   知識グラフの点と取り込んだ資料は、行の PL で見分ける (大きい集まりで core を何千回も呼ばない)。
   期限は要素と要素の間で見る (TimeConstrained は、ファイルを読む途中で止めて、開いたままにしうる) *)
iTKCMembersWhy[refs_List] := Module[{t0 = AbsoluteTime[], seen = AssociationThread[refs, False], mails = None, late, stop, walk, member},   (* seen: Id → 表でも見たか *)
  late[] := AbsoluteTime[] - t0 >= $iTKCMemberSeconds;
  stop[word_] := Throw[word, "MembersStop"];
  (* ref が集まりなら、その要素 (深さ depth) を全部見る。点なら何もしない。どちらとも分からなければ送らない *)
  walk[ref_, depth_] := Module[{e = iTKCMembersAt[ref, 0], from = 0},
    If[e === Missing["NotFound"], Return[Null, Module]];
    While[True,
      If[! (AssociationQ[e] && IntegerQ[Lookup[e, "Size", None]] && ListQ[Lookup[e, "Members", None]]), stop["StaleLevel"]];
      If[depth > $iTKCMemberDepth, stop["MembersUnchecked"]];
      Scan[member[#, depth] &, e["Members"]];
      from += Length[e["Members"]];
      If[from >= e["Size"], Break[]];
      If[e["Members"] === {}, stop["StaleLevel"]];
      If[late[], stop["MembersUnchecked"]];
      e = iTKCMembersAt[ref, from]]];
  member[row_, depth_] := With[{id = If[AssociationQ[row], Lookup[row, "Id", None], None]}, Which[
    ! (StringQ[id] && iTKCLowQ[Lookup[row, "PrivacyLevel", None]]), stop["StaleLevel"],
    MemberQ[{"KGNode", "KGBackground", "Source", "EagleItem"}, Lookup[row, "Kind", None]], Null,
    KeyExistsQ[seen, id] && (seen[id] || Lookup[row, "Kind", None] =!= "Mail"), Null,
    late[], stop["MembersUnchecked"],
    If[Lookup[row, "Kind", None] === "Mail", If[mails === None, mails = iTKCMailLevels[]]; ! iTKCLowQ[iTKCMailLevel[mails, id]], iTKCStaleOneQ[id]], stop["StaleLevel"],
    True, seen[id] = True; walk[id, depth + 1]]];
  Catch[Scan[walk[#, 1] &, refs]; None, "MembersStop"]];
(* メールの索引のいまの行 → <|RecordId → PL|>。同じ RecordId の行が 2 つあれば高いほう、PL の無い行は 1.0 (adapter と同じ)。読めなければ <||> (→ どのメールも送らない)。
   1 通ずつ引くと、通数だけ索引を読み直すので、集まりが大きいと期限に間に合わない。
   公開の一覧の関数は、同じメールの行を先に 1 つに落とすので、ここでは使わない。使うのは PL の数だけで、行の中身は外へ出さない *)
iTKCMailLevels[] := If[! (iTKCDef[SourceVault`Private`iSVMDIndexFiles] && iTKCDef[SourceVault`Private`iSVMDReadIndexFile]), <||>,
  Replace[First[SourceVault`TheKGPrivate`iTKGRun[Function[
    GroupBy[Cases[Join @@ (SourceVault`Private`iSVMDReadIndexFile /@ SourceVault`Private`iSVMDIndexFiles[]), a_Association :> {Lookup[a, "RecordId", None], SourceVault`TheKGPrivate`iTKGPL[Lookup[a, "PrivacyLevel", None]]}], First -> Last, Max]]]],
    Except[_Association] -> <||>]];
(* メールの Id → 表の PL | None (表に無い) *)
iTKCMailLevel[levels_, id_] := Replace[SourceVault`TheKGPrivate`iTKGParse[id], {{"object", {rid_String}} :> Lookup[levels, rid, None], _ -> None}];
(* 集まりの要素の 1 ページ → 連想 | Missing["NotFound"] (集まりでない) | ほか (分からない) *)
iTKCMembersAt[ref_, from_Integer] := SourceVault`TheKGViewPrivate`iTKVCore["Edge", ref, "Tier" -> "c", "MemberLimit" -> $iTKCMemberPage, "MemberOffset" -> from];
(* 束が題を取った、手前の種の参照。分からなければ {None} (→ 送らない) *)
iTKCFrontRefs[s_] := Replace[Cases[Replace[Lookup[Replace[Lookup[s, "Focus", None], Except[_Association] -> <||>], "Seeds", {}], Except[_List] -> {}], a_Association /; Lookup[a, "Role", None] === "Front" :> Lookup[a, "Ref", None]], {} -> {None}];
(* .nb の場所が分かれば読む。ノートなのに場所を引けない・読めないときと、元の記録がもう出せない水準のとき (AboveTier) は True。ほかの場所の無いもの (知識グラフの点・メール・論文など) は False。
   "Notebook" は、構築のときと同じ読み方で読む (iTKCHeadedQ) *)
iTKCStaleOneQ[ref : (_String | _Association)] := Module[{r = SourceVault`TheKGViewPrivate`iTKVCore["Resolve", ref, "Tier" -> "c"], open, args, path},
  If[! AssociationQ[r], Return[True, Module]];
  open = Lookup[r, "Open", None]; args = If[AssociationQ[open], Lookup[open, "Args", None], None]; path = If[AssociationQ[args], Lookup[args, "Path", None], None];
  Which[
    StringQ[path] && StringEndsQ[path, ".nb", IgnoreCase -> True], ! iTKCLowQ[iTKCFileLevel[path, r["Kind"] === "Notebook" && iTKCHeadedQ[ref]]],
    open === Missing["AboveTier"], True,
    (* 登録したスライドも元は .nb。配信の URL があるものは、ファイルを引けなくても通す *)
    r["Kind"] === "Deck", ! (AssociationQ[open] && Lookup[open, "Action", None] === "URL"),
    True, MemberQ[{"Notebook", "PaperNotebook", "ComputeNotebook"}, r["Kind"]]]];
iTKCStaleOneQ[_] := True;
(* 状態のセルがファイルの頭に見つからないとき、読めなかったと数えるか。数えないのは、スライドの一覧 (slideproject) だけから来たノート。
   作業ノートの一覧 (onwork) からも来たもの ("Ref" に "FileDigest" がある) と、出所の分からないものは数える (どちらも adapter と同じ) *)
iTKCHeadedQ[ref_] := With[{n = SourceVault`TheKGViewPrivate`iTKVCore["Node", ref, "Tier" -> "c"]},
  ! (AssociationQ[n] && Lookup[n, "Adapter", None] === "slideproject" && AssociationQ[Lookup[n, "Ref", None]] && ! KeyExistsQ[n["Ref"], "FileDigest"])];
(* adapter の読み方をそのまま使う → PL | None *)
iTKCFileLevel[path_String, headed_] := If[iTKCDef[SourceVault`TheKGAdaptersPrivate`iTKAFileLevel] && iTKCDef[NBAccess`NBFileHeaderPeek], SourceVault`TheKGAdaptersPrivate`iTKAFileLevel[path, headed], None];

(* 送る口 (クラウド)。引数と値は iTKCSendLocal と同じ。provider と PL は、ここでも見る (確かめが 1 つ壊れても、列の外・0.5 以上・3 要素では送らない)。
   ブレークポイントが有効な間は送らない。直前にもう 1 度見る (パレットが途中で値を変えうる)。
   道具ループは切る (束と質問だけから答えさせる)。Timeout は整数でないと、送る準備が評価されない *)
iTKCSendCloud[prompt_String, callback_, spec : {p_String, _String}, qpl_?NumericQ, secs_?NumericQ] /; iTKCCloudQ[p] && iTKCLowQ[qpl] := With[{dir = iTKCFolderReady[]}, If[dir === None || TrueQ[ClaudeCode`$ClaudeLLMBreakpoint], $Failed,
  Block[{ClaudeCode`$ClaudeWorkingDirectory = dir, ClaudeCode`$ClaudeCloudToolLoop = False},
    ClaudeCode`ClaudeQueryAsyncSilent[prompt, callback, ClaudeCode`Model -> spec, ClaudeCode`PrivacyLevel -> qpl, ClaudeCode`Fallback -> False, ClaudeCode`Timeout -> Round[secs]]]]];
iTKCSendCloud[___] := $Failed;
$iTKCSendCloud = iTKCSendCloud;

(* ================================================================
   4. 受け取りと時間切れ (時限の処理の中で走る)
   ================================================================ *)

(* いまの待ち | None (窓の状態が無い・別の問い・段が替わった) *)
iTKCWaitOf[vid_, token_] := With[{s = SourceVault`TheKGViewPrivate`iTKVGet[vid]}, If[! SourceVault`TheKGViewPrivate`iTKVOkQ[s], None,
  With[{w = Lookup[s, "ChatWait", None]}, If[AssociationQ[w] && Lookup[w, "Token", None] === token && Lookup[s, "Tier", None] === Lookup[w, "Tier", 0], w, None]]]];
(* いまは書けない: カーネルが FE へ書いている途中か、View がほかの操作の途中 *)
iTKCNotNowQ[vid_] := TrueQ[SourceVault`TheKGViewPrivate`iTKVFE["Talking"]] || TrueQ[Lookup[iTKCState[vid], "Busy", False]];
(* 待ちを終わりにして、結果を置く *)
iTKCFinish[vid_, w_, more_Association] := (
  SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatWait" -> None, "ChatLevel" -> iTKCLevel[iTKCState[vid], w["PL"]],
    "Chat" -> Join[KeyTake[w, {"Question", "Model", "Tier", "Route", "Citations", "Bare"}], <|"At" -> AbsoluteTime[]|>, more]|>];
  SourceVault`TheKGViewPrivate`iTKVRedraw[]; iTKCTidy[];);

(* 失敗の種類。文そのものは出さない。HTTP の番号は 400〜599 だけ *)
iTKCHttp[r_String] := StringCases[r, RegularExpression["(?:StatusCode\\s*=\\s*|HTTP(?:/[0-9.]+)?\\s+)([45][0-9]{2})(?![0-9])|\\(([45][0-9]{2})\\)"] -> "$1$2", 1];
iTKCWhy[r_String] := With[{n = iTKCHttp[r]}, Which[
  n =!= {}, "HTTP " <> First[n],
  StringContainsQ[r, "timeout" | "timed out" | "タイムアウト", IgnoreCase -> True], "時間切れ",
  StringContainsQ[r, "connect" | "接続" | "preflight", IgnoreCase -> True], "接続できない",
  True, "そのほかの理由"]];
iTKCWhy[_] := "そのほかの理由";
(* クラウドの失敗の種類。API のエラーは応答の本文 (JSON) で届き、ふつう番号は付かないので、語で見る。単独の credit・billing・quota・insufficient・permission は使わない
   (回数の上限の文に billing の URL が付くことなどがある) *)
iTKCWhyCloud[r_String] := With[{n = iTKCHttp[r], has = Function[p, StringContainsQ[r, p, IgnoreCase -> True]]}, Which[
  StringTrim[r] === "", "答えが空だった",
  n =!= {}, "HTTP " <> First[n],
  has["timeout" | "timed out" | "タイムアウト"], "時間切れ",
  has["billing_error" | "insufficient_quota" | "credit balance" | "exceeded your current quota" | "enforced_spend_limit_reached" | "spend limit"], "料金か残高",
  has["rate_limit" | "rate limit" | "overloaded"], "混雑か回数の上限",
  has["authentication_error" | "invalid_api_key" | "incorrect api key" | "x-api-key" | "unauthorized" | "permission_error"], "認証 (API の鍵)",
  has["model_not_found" | "not_found_error"] || has["model"] && has["does not exist" | "not found"], "モデル名",
  has["connect" | "接続" | "preflight" | "sending the request"], "接続できない",
  True, "そのほかの理由"]];
iTKCWhyCloud[_Failure] := "質問の中に、外へ出せないノートの場所 (.nb のパス) がありました";
iTKCWhyCloud[_] := "API の鍵が登録されていないか、送る準備ができなかった";

(* 合わないもの (別の問い・段が替わった・閉じた窓) は黙って捨てる。出直すのは期限まで。文字列でないものは、中身の無い印に替えてから進む (Failure は、質問の中のパスを持つ) *)
iTKCAnswer[vid_, token_, r_] := With[{w = iTKCWaitOf[vid, token], x = Which[StringQ[r], r, Head[r] === Failure, Failure["Refused", <||>], True, $Failed]}, Which[
  w === None, Null,
  iTKCNotNowQ[vid], If[iTKCWaitingQ[w], SourceVault`TheKGViewPrivate`$iTKVLater[0.5, HoldComplete[iTKCAnswer[vid, token, x]]]];,
  StringQ[x] && StringTrim[x] =!= "" && ! StringStartsQ[StringTrim[x], "Error"], iTKCFinish[vid, w, <|"Answer" -> SourceVault`TheKGViewPrivate`iTKVClip[StringTrim[x], $iTKCAnswerMax], "PL" -> If[iTKCCloudRouteQ[w], w["PL"], 1.]|>],
  True, iTKCFinish[vid, w, <|"Error" -> "答えをもらえませんでした: " <> If[iTKCCloudRouteQ[w], iTKCWhyCloud[x], iTKCWhy[x]], "PL" -> w["PL"]|>]]];

(* 待ちがもう無い (閉じた窓・やめた問い) ときも、残りの一時ファイルは消す *)
(* 期限は claudecode の側の時間切れより必ず先に来るので、本当の時間切れのときにもこの文が出る。そのため、文は時間切れにも触れる *)
iTKCExpire[vid_, token_] := With[{w = iTKCWaitOf[vid, token]}, Which[
  w === None, iTKCTidy[],
  iTKCNotNowQ[vid], SourceVault`TheKGViewPrivate`$iTKVLater[0.5, HoldComplete[iTKCExpire[vid, token]]];,
  iTKCWaitingQ[w], With[{secs = Max[0.5, w["Until"] - AbsoluteTime[] + 0.2]}, SourceVault`TheKGViewPrivate`$iTKVLater[secs, HoldComplete[iTKCExpire[vid, token]]]];,
  True, iTKCFinish[vid, w, <|"Error" -> iTKCRouteText[w, "Late"], "PL" -> w["PL"]|>]]];

(* [やめる]: 印を消すだけで、LLM は止まらない。後から届いた答えは捨てられる *)
iTKCCancel[vid_] := SourceVault`TheKGViewPrivate`iTKVRun[vid, {"ChatCancel"}, With[{w = Lookup[iTKCState[vid], "ChatWait", None]}, If[AssociationQ[w],
  SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"ChatWait" -> None|>];
  SourceVault`TheKGViewPrivate`iTKVNote[vid, iTKCRouteText[w, "Cancel"] <> " (長くて " <> ToString[Ceiling[Lookup[w, "Seconds", $iTKCSeconds]/60]] <> " 分)。"]]]];
iTKCForget[vid_] := SourceVault`TheKGViewPrivate`iTKVRun[vid, {"ChatForget"}, SourceVault`TheKGViewPrivate`iTKVPut[vid, <|"Chat" -> None|>]];

(* ================================================================
   5. 答えの区画 (状態 → 式。本体の Dynamic の中なので、core も FE も送る口も呼ばない)
   ================================================================ *)

(* いま出すもの: {"Wait", 待ち} | {"Chat", 最後の問答} | {"None", None}。待っている間は、前の答えを出さない。段の違うものは出さない。
   区画と PL は、どちらもこれを見る *)
iTKCShown[s_] := With[{w = Lookup[s, "ChatWait", None], c = Lookup[s, "Chat", None], t = Lookup[s, "Tier", None]}, Which[
  AssociationQ[w] && Lookup[w, "Tier", None] === t, {"Wait", w}, AssociationQ[c] && Lookup[c, "Tier", None] === t, {"Chat", c}, True, {"None", None}]];
(* 必ず数を返す (止まると、View は 0 と数える) *)
iTKCPL[s_Association] := With[{x = iTKCShown[s]}, Which[First[x] === "None", 0., First[x] === "Chat" && KeyExistsQ[Last[x], "Answer"], iTKCAnswerPL[Last[x]], True, SourceVault`TheKGViewPrivate`iTKVPL[Lookup[Last[x], "PL", 1.]]]];
iTKCPL[___] := 1.;
(* 答えの PL。束の PL にするのは、クラウドの道・段 c・0.5 未満の 3 つがそろったときだけ。ほかは (古い状態も) 1.0 *)
iTKCAnswerPL[c_] := With[{pl = SourceVault`TheKGViewPrivate`iTKVPL[Lookup[c, "PL", 1.]]}, If[iTKCCloudRouteQ[c] && Lookup[c, "Tier", None] === "c" && pl < 0.5, pl, 1.]];

iTKCClock[t_?NumericQ] := DateString[t, {"Hour24", ":", "Minute"}];
iTKCClock[_] := "-";
iTKCModelText[x_] := iTKCRouteText[x, "Name"] <> " (" <> SourceVault`TheKGViewPrivate`iTKVShort[Lookup[x, "Model", ""], 80] <> ")";
iTKCQuestion[x_, n_] := SourceVault`TheKGViewPrivate`iTKVPara["質問: " <> SourceVault`TheKGViewPrivate`iTKVShort[Lookup[x, "Question", ""], n], SourceVault`TheKGViewPrivate`$iTKVWidth, Bold];

(* 答えの中の番号: [1]・[1, 3]・［2］ *)
iTKCNumbers[a_String] := Union[Flatten[StringCases[a, RegularExpression["[\\[［]\\s*([0-9]{1,3}(?:\\s*[,、，]\\s*[0-9]{1,3})*)\\s*[\\]］]"] :> (FromDigits /@ StringCases["$1", RegularExpression["[0-9]+"]])]]];
(* 資料の行: [カード]・[開く] (行のボタンは View のもの)、[n] 種類 日 題 (種類と日は、無ければ出さない)。答えに番号の出てくるものを先に、題を太字で。bare = 題だけを渡した資料の番号 *)
iTKCCiteGrid[vid_, cites_List, used_List, bare_List : {}] := Grid[Map[With[{t = SourceVault`TheKGViewPrivate`iTKVShort[Lookup[#, "Title", ""], 70], k = SourceVault`TheKGViewPrivate`iTKVKindLabel[#], day = SourceVault`TheKGViewPrivate`iTKVDay[Lookup[#, "Date", ""]], on = MemberQ[used, #["N"]]},
    {SourceVault`TheKGViewPrivate`iTKVOpenBtn[vid, #["Id"], Lookup[#, "Kind", ""]], Pane[SourceVault`TheKGViewPrivate`iTKVText[Join[{{"[" <> ToString[#["N"]] <> "] " <> If[k === "", "", k <> "  "] <> If[day === "", "", day <> "  "], 10, SourceVault`TheKGViewPrivate`$iTKVGray},
      With[{name = If[t === "", "(題なし)", t]}, If[on, {name, Bold}, name]]}, SourceVault`TheKGViewPrivate`iTKVPLParts[Lookup[#, "PrivacyLevel", 1.]], If[MemberQ[bare, #["N"]], {{" 題だけ", 9, SourceVault`TheKGViewPrivate`$iTKVGray}}, {}]], 11], SourceVault`TheKGViewPrivate`iTKVRowWidth[cites, 370]]}] &,
  SortBy[cites, {Boole[! MemberQ[used, #["N"]]] &, #["N"] &}]], Alignment -> {Left, Top}, Spacings -> {0.4, 0.3}];

iTKCAnswerView[vid_, c_] := With[{v = vid, a = c["Answer"], cites = Select[Lookup[c, "Citations", {}], AssociationQ[#] && StringQ[Lookup[#, "Id", None]] && IntegerQ[Lookup[#, "N", None]] &]},
  With[{used = iTKCNumbers[a], para = SourceVault`TheKGViewPrivate`iTKVPara[a, SourceVault`TheKGViewPrivate`$iTKVWidth - 24]}, With[{lost = Complement[used, #["N"] & /@ cites], bare = Select[Replace[Lookup[c, "Bare", {}], Except[_List] -> {}], MemberQ[#["N"] & /@ cites, #] &]}, Column[{
    iTKCQuestion[c, 120],
    If[StringLength[a] > $iTKCLongAnswer, Pane[para, {SourceVault`TheKGViewPrivate`$iTKVWidth, 320}, Scrollbars -> {False, True}], para],
    Pane[SourceVault`TheKGViewPrivate`iTKVGrayText[iTKCModelText[c] <> "・" <> iTKCClock[Lookup[c, "At", None]] <> "・資料 " <> ToString[Length[cites]] <> " 件" <> If[bare === {}, "", " (うち題だけ " <> ToString[Length[bare]] <> " 件)"], 9], SourceVault`TheKGViewPrivate`$iTKVWidth],
    If[cites === {}, Nothing, iTKCCiteGrid[v, cites, used, bare]],
    If[lost === {}, Nothing, SourceVault`TheKGViewPrivate`iTKVPara["答えの中の " <> StringRiffle["[" <> ToString[#] <> "]" & /@ Take[lost, UpTo[8]], " "] <> " は、渡した資料に無い番号です。", SourceVault`TheKGViewPrivate`$iTKVWidth, SourceVault`TheKGViewPrivate`$iTKVWarn]],
    SourceVault`TheKGViewPrivate`iTKVBtn["消す", iTKCForget[v]]}, Spacings -> 0.5]]]];
iTKCFailView[vid_, c_] := With[{v = vid}, Column[{SourceVault`TheKGViewPrivate`iTKVPara[Lookup[c, "Error", ""], SourceVault`TheKGViewPrivate`$iTKVWidth, SourceVault`TheKGViewPrivate`$iTKVWarn], iTKCQuestion[c, 120],
  SourceVault`TheKGViewPrivate`iTKVBtn["消す", iTKCForget[v]]}, Spacings -> 0.5]];
iTKCWaitView[vid_, w_] := With[{v = vid}, Column[{SourceVault`TheKGViewPrivate`iTKVPara[iTKCModelText[w] <> " に聞いています (" <> iTKCClock[Lookup[w, "At", None]] <> " から)"], iTKCQuestion[w, 70],
  SourceVault`TheKGViewPrivate`iTKVBtn["やめる", iTKCCancel[v]]}, Spacings -> 0.5]];

(* 出せる段の区画の先頭の 1 行。決まった文だけにする (本体は選択が替わっても描き直されないので、モデル名を出すと古い名前が残る) *)
$iTKCCloudLine = "段 c: パレットで選んだ Anthropic か OpenAI の API に聞きます。質問と、資料の題・抜粋が外へ出ます。従量課金です。";
iTKCBody[vid_, s_Association] := With[{b = iTKCBox[vid, iTKCShown[s]]}, If[Lookup[s, {"Tier", "Phase"}, None] === {"c", "Ready"},
  Column[Append[{SourceVault`TheKGViewPrivate`iTKVPara[$iTKCCloudLine, SourceVault`TheKGViewPrivate`$iTKVWidth, SourceVault`TheKGViewPrivate`$iTKVGray]}, b], Spacings -> 0.5], b]];
iTKCBox[vid_, x_] := Which[
  First[x] === "Wait", iTKCWaitView[vid, Last[x]],
  First[x] === "Chat" && StringQ[Lookup[Last[x], "Answer", None]], iTKCAnswerView[vid, Last[x]],
  First[x] === "Chat", iTKCFailView[vid, Last[x]],
  True, Nothing];
(* 未評価のまま返ると、状態の全体が本体に入ってしまう *)
iTKCBody[___] := Nothing;

(* ================================================================
   6. 登録と口
   ================================================================ *)

(* 提案されたコードが、送る口を所有者の承認なしに書き換えないように *)
If[iTKCDef[NBAccess`NBRegisterApprovalSetSymbols], NBAccess`NBRegisterApprovalSetSymbols[{"$iTKCSend", "$iTKCSendCloud"}]];

(* 最後に、表の全体を 1 回で代入する (途中で読み込みが失敗したときに、口だけがある View にしない) *)
SourceVault`TheKGViewPrivate`$iTKVChatPort = <|"Row" -> iTKCRow, "Body" -> iTKCBody, "PL" -> iTKCPL|>;

End[];

EndPackage[];
