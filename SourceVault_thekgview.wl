(* ::Package:: *)

(* :CodePrivacyLevel: 0.0 *)

(* SourceVault_thekgview.wl -- the KG (統合知識グラフ) の View (P2 前半、2026-12-28)。UTF-8 (BOM なし、LF)。
   仕様: SourceVault_info/design/.../03_theKG仕様 v0.1 の 15.1・16・17.2・10.5・20 節。

   core (SourceVault_thekg.wl・thekgadapters.wl・thekgengine.wl) の返すものを描くだけの層。core が無くても読み込める。
   節の並び:
     1. 小さな道具              5. [開く]
     2. core を呼ぶ口と主体      6. 別プロセスの構築
     3. 状態と描く部品          7. 状態の表
     4. 観測 (窓 → 種)          8. 補助 View の本体   9. 現在地の帯   10. 登録

   決まり (破ると FE が固まるか、機密が漏れる):
     - 計算と FE の読みは、Queued のボタン (iTKVBtn) と関数の主評価の中だけ。Dynamic・tick の中では FE も core も呼ばない。
       Dynamic は $iTKVDraw を合図に、$iTKVStore に置いたものから式を組むだけ。
     - FE に触るのは $iTKVFE の表の関数だけ (試験はこの表を差し替える)。セルの本文は読まない。
     - 対象のノートを、確かめずにボタンの時点の InputNotebook[] から取らない (普通の窓で開いた View では、その窓自身になる)。普通のノートでなければ、一番手前の普通の窓を使う (iTKVLatchNext)。
       キー入力を持つ窓は表の "Selected" で見る。WindowClickSelect -> True のパレットは、入力欄がキーを持つ間、選ばれた窓にも入力先にもなる
       (2026-12-29 に所有者の実機の値で確かめた。公式の文書の「パレットは通常は入力先にならない」は、この作りには当てはまらない)。
       ノートを選び直すだけでは、FE の答えが変わるだけで、キーはパレットに残る。戻ったのは、パレットを WindowClickSelect -> False のままにしたときだけ (2026-12-30 の実機)。
       だから、操作の後にパレットを手放し ("Release")、検索欄をクリックしたときに True に戻す ("Arm"。この部分は実機でまだ確かめていない)。
     - 窓の題・件名・要約は、文字列の中の箱の印を外してから描く (iTKVBare。文を組む iTKVText が必ず通す)。
     - 式を挿す先は、いまの一覧を作ったときの手前のノート (状態の "FrontNb")。$iTKVLatch は全部の View で共有なので使わない。
     - パスは観測の結果 (Focus の Ref) の外に出さない。[開く] の戻り値・状態・窓の印・メッセージにも入れない。 *)

BeginPackage["SourceVault`"];

SourceVaultTheKGFocusResolve::usage = "SourceVaultTheKGFocusResolve[win] は、窓の属性の連想 win (\"Title\"、\"Path\"、\"Frame\"、\"Floating\"、\"Saveable\"、\"Visible\"、\"AutoTitle\"、\"Ref\"、\"TheKG\") から、その窓が指すものへの参照 <|\"Scheme\", \"Value\"|> (か the KG の Id) を返す。純関数で FE に触らない。取れないときは Missing[\"TheKGWindow\" | \"Palette\" | \"Hidden\" | \"System\" | \"Unsaved\"]。件名やラベルだけの題名からは推定しない。";
SourceVaultTheKGFocus::usage = "SourceVaultTheKGFocus[opts] は、いま開いている窓を 1 回だけ観測して焦点 <|\"Status\", \"At\", \"Front\", \"Open\", \"Skipped\", \"OpenHash\", \"Seeds\", \"PrivacyLevel\" -> 1.|> を返す (SourceVaultTheKGRelated などにそのまま渡せる)。ノートブックのパスを含むので、所有者の直接の評価にだけ答える。窓の属性だけを読み、本文は読まない。何も保存しない。Options: \"MaxWindows\" -> 40。";
SourceVaultTheKGAssistView::usage = "SourceVaultTheKGAssistView[opts] は、いまの作業に関連するものを the KG から並べる補助の窓を開く。もう開いていれば、同じ窓を読み直す。Options: \"Query\" -> \"\" (探す語)、\"Tier\" -> \"l\" (手元の段。\"c\" は人に見せてよいものだけ。もう開いている窓があれば、省くとその窓の段のまま。その段が分からなければ \"c\")、\"Classes\" -> All (\"Slide\"、\"Paper\"、\"Notebook\"、\"Mail\"、\"Discussion\"、\"Set\" の並び)、\"PerClass\" -> {6, 5}、\"LinkMode\" -> \"Template\" ([採用] で式を挿す。\"Direct\" はその場で記録)、\"Window\" -> \"Palette\" (\"Document\" は普通の窓、False は式。所有者の直接の評価にだけ返す)。所有者の操作。";
SourceVaultTheKGOpen::usage = "SourceVaultTheKGOpen[id] は、the KG の Id が指すもの (ノートブック・メール・OOPS・論文・Eagle・URL) を、それぞれの既存の「開く」で開く。集合と知識グラフの点は、補助 View の行の [カード] で、その View の中にカードを出す (式から直に呼ぶと \"Unavailable\")。返り値は <|\"Status\" -> \"Opened\" | \"NotFound\" | \"Unavailable\" | \"Failed\" | \"Refused\" | \"NoFrontEnd\", \"Id\", \"Action\", \"Reason\", \"Marked\"|> で、パスや題名は含まない。所有者の操作。";
SourceVaultTheKGStatusView::usage = "SourceVaultTheKGStatusView[] は、the KG の状態の表 (構築の時刻と大きさ、書きかけ、古いもの、読めていない出どころ、語彙索引の有無、後から登録した adapter と生成器) を返す。ストアは読まない。";
SourceVaultTheKGBuildAsync::usage = "SourceVaultTheKGBuildAsync[opts] は、the KG の構築 (SourceVaultTheKGBuild と SourceVaultTheKGLexicalBuild) を別のプロセスで始め、すぐに返る。返り値は <|\"Status\" -> \"Submitted\", \"JobID\"|>、<|\"Status\" -> \"Busy\", ...|> (前に始めた構築がまだ動いている)、<|\"Status\" -> \"Unavailable\", \"Reason\"|> (別プロセスを使えない)。Options: \"Adapters\" -> All、\"Slow\" -> False、\"Force\" -> False。所有者の操作。";
SourceVaultTheKGWhereView::usage = "SourceVaultTheKGWhereView[opts] は、いまの作業が the KG のどこに当たるか (現在地) の帯だけを表示する。所有者の直接の評価にだけ答え、何も記録しない。Options: \"Tier\" -> \"l\"。";

Begin["`TheKGViewPrivate`"];

(* ================================================================
   1. 小さな道具
   ================================================================ *)

(* 相手の関数があるか。名前の一覧でなく定義で見る *)
SetAttributes[iTKVDef, HoldFirst];
iTKVDef[f_] := Length[DownValues[f]] > 0;

iTKVBadArg[why_String] := Failure["TheKGBadArgument", <|"MessageTemplate" -> "The argument does not have the expected form.", "Reason" -> why|>];
(* 既定の上に渡されたものを重ねる | Failure *)
iTKVOpts[defaults_List, args_List] := Module[{o = Flatten[args]},
  Which[
    ! AllTrue[o, MatchQ[#, _Rule | _RuleDelayed] &], iTKVBadArg["Options"],
    ! SubsetQ[defaults[[All, 1]], o[[All, 1]]], iTKVBadArg["UnknownOption"],
    True, Association[Join[defaults, Rule @@@ Reverse[o]]]]];

iTKVStr[s_String] := s;
iTKVStr[_] := "";
iTKVClip[s_String, n_Integer] := If[StringLength[s] > n, StringTake[s, n - 1] <> "…", s];
iTKVClip[s_, n_] := iTKVClip[iTKVStr[s], n];
iTKVOneLine[s_] := StringTrim[StringReplace[iTKVStr[s], RegularExpression["\\s+"] -> " "]];

(* x を評価する。途中の Throw (印の有る無しによらず) で抜けたら else を返す *)
SetAttributes[iTKVCaught, HoldFirst];
iTKVCaught[x_, else_] := Module[{r = else}, Catch[Catch[r = x, _, Null &]]; r];

(* 規則の並びでも連想でも連想にする (TaggingRules は両方の形で返る) *)
iTKVAssoc[a_Association] := a;
iTKVAssoc[l : {(_Rule | _RuleDelayed) ..}] := Association[l];
iTKVAssoc[_] := None;

(* 0〜1 の数でない PL は 1 と数える *)
iTKVPL[x_?NumericQ] := With[{v = Quiet[N[x]]}, If[Head[v] === Real && 0. <= v <= 1., v, 1.]];
iTKVPL[_] := 1.;
iTKVPLText[pl_] := ToString[NumberForm[iTKVPL[pl], {3, 2}]];

(* "2026-12-28T01:02:03Z" → この機械の時刻の AbsoluteTime | None *)
iTKVFromUTC[s_String] := With[{c = StringCases[s, RegularExpression["^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})(?:\\.\\d+)?Z$"] :> {"$1", "$2", "$3", "$4", "$5", "$6"}, 1]},
  If[c === {}, None, N[AbsoluteTime[FromDigits /@ First[c]] + 3600 $TimeZone]]];
iTKVFromUTC[_] := None;
iTKVWhen[t_?NumericQ] := DateString[t, {"Year", "/", "Month", "/", "Day", " ", "Hour24", ":", "Minute"}];
iTKVWhen[_] := "-";
iTKVAgo[t_?NumericQ] := With[{d = AbsoluteTime[] - t}, Which[
  d < 60, "たった今", d < 3600, ToString[Floor[d/60]] <> " 分前", d < 86400, ToString[Floor[d/3600]] <> " 時間前", True, ToString[Floor[d/86400]] <> " 日前"]];
iTKVAgo[_] := "";

(* ================================================================
   2. core を呼ぶ口と主体 (仕様 16.1)
   ================================================================ *)

(* 鍵 → core の公開関数。ここに無い鍵も、読み込まれていない関数も Missing["CoreUnavailable", 鍵] になる。
   仕様の表にある Bridges は core にまだ無い。無い名前をここに書くと公開の文脈に空の記号ができるので、core に入ってから足す。 *)
$iTKVCoreNames = <|
  "Id" -> SourceVault`SourceVaultTheKGId, "Seeds" -> SourceVault`SourceVaultTheKGSeeds,
  "Related" -> SourceVault`SourceVaultTheKGRelated, "Sets" -> SourceVault`SourceVaultTheKGSets, "Where" -> SourceVault`SourceVaultTheKGWhere,
  "Decide" -> SourceVault`SourceVaultTheKGCandidateDecide, "Edge" -> SourceVault`SourceVaultTheKGEdge, "Incident" -> SourceVault`SourceVaultTheKGIncident, "Resolve" -> SourceVault`SourceVaultTheKGResolve,
  "Node" -> SourceVault`SourceVaultTheKGNode, "AddEdge" -> SourceVault`SourceVaultTheKGAddEdge,
  "MapRows" -> SourceVault`SourceVaultTheKGMapRows, "Status" -> SourceVault`SourceVaultTheKGStatus, "Adapters" -> SourceVault`SourceVaultTheKGAdapters,
  "Build" -> SourceVault`SourceVaultTheKGBuild, "LexicalBuild" -> SourceVault`SourceVaultTheKGLexicalBuild,
  "LexicalRank" -> SourceVault`SourceVaultTheKGLexicalRank, "ChatContext" -> SourceVault`SourceVaultTheKGChatContext|>;

(* core の出口 (PL の記録) を止めて呼ぶ。View は PL の印を自分で描く。止まるのは所有者の直接の評価のときだけで、ほかの主体では core が必ず記録する。 *)
iTKVCore[key_String, args___] := With[{f = Lookup[$iTKVCoreNames, key, None]},
  If[f === None || ! iTKVDef[f], Missing["CoreUnavailable", key], Block[{SourceVault`TheKGPrivate`$iTKGNoExit = True}, f[args]]]];
iTKVCoreQ[key_String] := With[{f = Lookup[$iTKVCoreNames, key, None]}, f =!= None && iTKVDef[f]];

(* 主体の判定は core のもの。core が無ければ判定できないので、どの主体にも行わない。
   iTKVGate["Direct" | "Owner"] → None (よい) か、そのまま返せる連想 *)
iTKVGate[level : ("Direct" | "Owner")] := Which[
  ! iTKVDef[SourceVault`TheKGPrivate`iTKGDirectQ], <|"Status" -> "Unavailable", "Reason" -> "CoreUnavailable", "Hint" -> "the KG の core (SourceVault_thekg.wl) が読み込まれていない。"|>,
  level === "Direct" && ! TrueQ[SourceVault`TheKGPrivate`iTKGDirectQ[]],
    <|"Status" -> "Refused", "Reason" -> "OwnerDirectOnly", "Actor" -> SourceVault`TheKGPrivate`iTKGActor[], "Hint" -> "開いている窓と場所の情報なので、所有者が直接評価したときだけ答える。"|>,
  level === "Owner" && ! TrueQ[SourceVault`TheKGPrivate`iTKGOwnerQ[]], SourceVault`TheKGPrivate`iTKGRefused[SourceVault`TheKGPrivate`iTKGActor[]],
  True, None];

(* ボタンの処理の間は、claudecode の共有の tick に FE を触らせない *)
SetAttributes[iTKVHold, HoldAll];
iTKVHold[expr_] := If[iTKVDef[ClaudeCode`ClaudeHoldFrontEnd], ClaudeCode`ClaudeHoldFrontEnd[expr], expr];

(* ================================================================
   3. 状態と描く部品 (仕様 16.1)
   ================================================================ *)

(* viewId → 描くもの全部。カーネルのメモリだけに置く。$iTKVDraw は描き直しの合図で、Dynamic が追うのはこれだけ。 *)
If[! AssociationQ[$iTKVStore], $iTKVStore = <||>];
If[! IntegerQ[$iTKVDraw], $iTKVDraw = 0];
If[! AssociationQ[$iTKVRunning], $iTKVRunning = <||>];
$iTKVStoreMax = 8;

iTKVViewId[kind_String, o_] := kind <> "-" <> IntegerString[Hash[{kind, o}], 36];
iTKVGet[vid_] := Lookup[$iTKVStore, vid, None];
(* 渡したキーだけを書き換える。多すぎれば、触っていないものから消す *)
iTKVPut[vid_String, new_Association] := (
  $iTKVStore[vid] = Join[Replace[iTKVGet[vid], None -> <||>], new, <|"Touched" -> AbsoluteTime[]|>];
  If[Length[$iTKVStore] > $iTKVStoreMax,
    $iTKVStore = KeyTake[$iTKVStore, Append[Keys[TakeLargestBy[KeyDrop[$iTKVStore, vid], #["Touched"] &, $iTKVStoreMax - 1]], vid]]; iTKVTrimRunning[]];
  vid);
iTKVDrop[vid_] := ($iTKVStore = KeyDrop[$iTKVStore, vid]; iTKVTrimRunning[]);
(* チャット (SourceVault_thekgchat.wl) の口: "Row"[viewId] 欄の行、"Body"[viewId, 状態] 答えの区画、"PL"[状態]。そのファイルが読み込みの最後に表全体を代入する。
   空なら View は何も足さない。口が途中で抜けたら else *)
If[! AssociationQ[$iTKVChatPort], $iTKVChatPort = <||>];
iTKVChat[name_String, else_, args___] := If[KeyExistsQ[$iTKVChatPort, name], iTKVCaught[$iTKVChatPort[name][args], else], else];
(* 連打よけの記録 (検索した語を含む) も、状態のあるものと動いている途中のものだけにする *)
iTKVTrimRunning[] := ($iTKVRunning = Association[Select[Normal[$iTKVRunning], KeyExistsQ[$iTKVStore, First[#]] || Last[#]["EndedAt"] === None &]]; $iTKVMissed = KeyTake[$iTKVMissed, Keys[$iTKVStore]];);
(* 閉じた窓の状態 (ノートのパス・検索した語・現在地を含む) を消す。式で使う View (Window が None) は残す。
   FE を読むので、Queued のボタンか関数の主評価の中だけ。窓の列を読めないときは何も消さない *)
iTKVSweep[keep_ : None] := Module[{has, all},
  has = Select[KeyDrop[$iTKVStore, keep], MatchQ[Lookup[#, "Window", None], _NotebookObject] &];
  If[has === <||> || TrueQ[iTKVFE["Talking"]] || ! TrueQ[iTKVFE["Ready"]], Return[Null]];
  all = iTKVFE["Windows"];
  If[MatchQ[all, {__}], Scan[iTKVDrop, Keys[Select[has, ! MemberQ[all, #["Window"]] &]]]]];
(* 描く所 (iTKVBody) は所有者の直接の評価にだけ中身を出す。提案コードの評価の途中に描き直しが割り込むと、所有者の窓も 1 行の断りになる。
   それが残らないように、その評価が終わったころにもう一度だけ合図を変える (約 5 分で諦める。断りの 1 行にもボタンがある)。
   FE へ書いている途中なら、残りの回数によらず合図を変えずに出直す (上限は別に数え、尽きたら合図を変えずに終わる)。
   $iTKVAgain = 最後に予約した時刻 | None。時限の処理が失われたときのために、10 秒より古いものは無いものと数える *)
$iTKVAgain = None;
iTKVRedraw[] := ($iTKVDraw++; iTKVRedrawLater[];);
iTKVRedrawLater[] := If[iTKVGate["Direct"] =!= None && ! (NumericQ[$iTKVAgain] && AbsoluteTime[] - $iTKVAgain < 10), iTKVRedrawAgain[150, 150]];
(* n = 評価の終わりを待つ残り、busy = FE へ書き終わるのを待つ残り *)
iTKVRedrawAgain[n_Integer, busy_Integer] := ($iTKVAgain = AbsoluteTime[]; $iTKVLater[2, HoldComplete[iTKVRedrawDue[n, busy]]];);
iTKVRedrawDue[n_, busy_] := Which[
  TrueQ[iTKVFE["Talking"]], If[busy > 0, iTKVRedrawAgain[n, busy - 1], $iTKVAgain = None],
  iTKVGate["Direct"] === None, $iTKVAgain = None; iTKVRestoreField[]; $iTKVDraw++,
  n > 0, iTKVRedrawAgain[n - 1, busy],
  True, $iTKVAgain = None; $iTKVDraw++];
(* 所有者の直接の評価でない間は、検索欄は空で描かれ、打った文字は状態に入らない (iTKVDraft・iTKVSetDraft)。それを覚えておき、終わってから欄を状態の語に戻す。
   $iTKVMissed = viewId → "Pending" (打った文字を断った。欄はまだ戻していない) | "Told" (戻した。View に 1 行出す)。打った文字そのものは覚えない。
   iTKVRestoreField は所有者の直接の評価のときだけ呼ぶ (ほかのときに描き直すと空になる) *)
If[! AssociationQ[$iTKVMissed], $iTKVMissed = <||>];
$iTKVFieldStale = False;
iTKVRestoreField[] := If[$iTKVFieldStale || MemberQ[$iTKVMissed, "Pending"], $iTKVMissed = Map["Told" &, $iTKVMissed]; $iTKVFieldStale = False; $iTKVField++;];

(* ボタンは全部これで作る: Queued で、処理の間は tick を止める。値は呼ぶ側が With で入れる (viewId と Id だけ) *)
SetAttributes[iTKVBtn, HoldRest];
iTKVBtn[label_, action_, opts___] := Button[Style[label, 11], iTKVHold[action], opts, Method -> "Queued", ImageSize -> Automatic, FrameMargins -> 3];

$iTKVRed = RGBColor[0.8, 0.1, 0.1];
$iTKVWarn = RGBColor[0.8, 0.4, 0];
$iTKVOk = RGBColor[0.15, 0.45, 0.3];
$iTKVGray = GrayLevel[0.4];
(* 行の印: 0.5 以上だけ *)
iTKVPLMark[pl_] := If[iTKVPL[pl] >= 0.5, Style["PL " <> iTKVPLText[pl], 9, Bold, $iTKVRed], ""];
(* 窓の枠: 中身の最大が 0.5 以上なら赤い枠と「機密 PL x.xx」 *)
iTKVFrame[expr_, pl_] := If[iTKVPL[pl] >= 0.5,
  Framed[Column[{Style["機密 PL " <> iTKVPLText[pl], 10, Bold, $iTKVRed], expr}, Spacings -> 0.5], FrameStyle -> Directive[$iTKVRed, AbsoluteThickness[2]], FrameMargins -> 6], expr];

(* ================================================================
   4. 観測: 窓 → 種 (仕様 15.1・16.2)
   ================================================================ *)

(* ---------------- FE に触る関数の表 (触るのはここだけ) ----------------
   "Ready"[]      FE があるか                      "Talking"[]     時限の処理の中にいて、割り込まれた側が FE へ書いている途中か (このとき FE を呼ぶと固まる)
   "Windows"[]    窓の列 (手前から)                 "Input"[]       入力先の窓 (WindowClickSelect -> True のパレットは、入力欄がキーを持つ間はなる)
   "Selected"[]   選ばれた窓 (キー入力を持つ窓。パレットもなる)
   "Read"[nb]     窓の属性の連想 (本文は読まない)     "OpenFile"[path] ノートブックを開く
   "Document"[cell, title] 新しい窓                "Browse"[url]   ブラウザで開く
   "Select"[nb]   窓を入力先にする                   "Place"[nb]     窓の {WindowMargins, WindowSize}
   "Release"[p]   パレットを、クリックで選べない窓にして、そのままにする (キーを手放させる)
   "Armed"[p]     クリックで選べる窓か (WindowClickSelect の値)     "Arm"[p, id]    パレットを、クリックで選べる窓に戻して選び、BoxID が id の欄にカーソルを入れる
   "Palette" / "Window"[式, 題, 印, 大きさ, 位置]     補助 View の窓 (浮く窓 / 普通の窓)
   "Insert"[nb, 箱]  選択位置の後に Input セルを挿す → 挿せたか     "Copy"[文字列]   クリップボードへ *)
iTKVFEReady[] := Head[$FrontEnd] === FrontEndObject;
(* 見分けたいのは、カーネルが自分で起こした割り込み (時限の処理) が FE への書き込みの途中に走ったときだけ。FE が起こした評価 (Queued のボタン・セル) は当てはまらない。
   実機では Queued のボタンの処理は外側に CallFrontEnd の枠を持つので、Stack だけでは見分けられない (ボタンから窓を読めなくなる)。
   時限の処理の中では、SessionSubmit のものは $CurrentTask が、RunScheduledTask・CreateScheduledTask のもの (claudecode の共有の tick) は $ScheduledTask が None でない *)
iTKVFETalking[] := (Head[$CurrentTask] === TaskObject || Head[$ScheduledTask] === ScheduledTaskObject) &&
  IntersectingQ[Stack[], {MathLink`CallFrontEnd, MathLink`CallFrontEndHeld}];
iTKVFEWindows[] := Cases[Replace[Quiet[Notebooks[]], Except[_List] -> {}], _NotebookObject];
iTKVFEInput[] := Quiet[InputNotebook[]];
iTKVFESelected[] := Quiet[SelectedNotebook[]];
iTKVFERead[nb_NotebookObject] := Quiet[<|
  "Title" -> AbsoluteCurrentValue[nb, WindowTitle], "Path" -> CurrentValue[nb, "NotebookFullFileName"],
  "Frame" -> CurrentValue[nb, WindowFrame], "Floating" -> CurrentValue[nb, WindowFloating], "Saveable" -> CurrentValue[nb, Saveable],
  "Visible" -> CurrentValue[nb, Visible], "AutoTitle" -> (CurrentValue[nb, WindowTitle] === Automatic),
  "Ref" -> iTKVTag[nb, "TheKGRef"], "TheKG" -> iTKVTag[nb, "TheKG"]|>];
iTKVFEOpenFile[path_String] := Quiet[NotebookOpen[path]]; (* :PolicyWaiver: PRIV-NB-READ 所有者の操作で窓に表示するだけで、中身はカーネルに読まない *)
iTKVFEDocument[cell_, title_String] := Quiet[CreateDocument[cell, WindowTitle -> title]];
iTKVFEBrowse[url_String] := Quiet[SystemOpen[url]];
iTKVFESelect[nb_NotebookObject] := Quiet[SetSelectedNotebook[nb]]; (* :PolicyWaiver: SEP-CELL 窓を入力先に戻すだけで、セルには触らない (NBAccess に同じ口が無い) *)
(* 入力欄に文字を入れるには WindowClickSelect -> True が要る。そのとき、入力欄がキーを持つ間は、選ばれた窓 ("Selected") も入力先 ("Input") もこの窓になる
   (2026-12-29 に所有者の実機の値で確かめた)。操作の後に入力を戻すかどうかは、両方を見て決める (iTKVSelectFront)。
   ただし、ノートを選び直す ("Select") だけでは、"Selected" と "Input" の答えがノートに変わるだけで、キーはパレットに残る。戻ったのは、先に選択位置を欄の外へ出し、
   パレットを WindowClickSelect -> False のままにしたときだけ (2026-12-30 の実機。一瞬だけ False にして戻すのでは戻らない)。それが "Release"。
   False の間は欄に打てないので、欄をクリックしたときに "Arm" で True に戻す (iTKVArm。この部分は実機でまだ確かめていない) *)
iTKVFERelease[p_NotebookObject] := Quiet[SelectionMove[p, After, Notebook, AutoScroll -> False]; SetOptions[p, WindowClickSelect -> False]]; (* :PolicyWaiver: SEP-CELL 補助 View の窓の選択位置と窓のオプションを変えるだけで、セルの中身には触らない (NBAccess に同じ口が無い) *)
iTKVFEArmed[p_NotebookObject] := Quiet[CurrentValue[p, WindowClickSelect]];
iTKVFEArm[p_NotebookObject, id_String] := Quiet[SetOptions[p, WindowClickSelect -> True]; SetSelectedNotebook[p]; FrontEndExecute[FrontEnd`MoveCursorToInputField[p, id]]]; (* :PolicyWaiver: SEP-CELL 補助 View の窓のオプションを変えて入力先にし、検索欄にカーソルを入れるだけで、セルの中身には触らない (NBAccess に同じ口が無い) *)
iTKVFEPalette[expr_, title_String, tags_, size_, margins_, more___] := Quiet[CreatePalette[expr, WindowTitle -> title, TaggingRules -> tags, WindowSize -> size, WindowMargins -> margins, WindowFloating -> True, WindowClickSelect -> True,
  Saveable -> False, WindowElements -> {"VerticalScrollBar"}, WindowFrameElements -> {"CloseBox", "ResizeArea"}, more]];
iTKVFEWindow[expr_, title_String, tags_, size_, margins_, more___] := Quiet[CreateDocument[ExpressionCell[expr, "Output"], WindowTitle -> title, TaggingRules -> tags, WindowSize -> size, WindowMargins -> margins, Saveable -> False, more]];
iTKVFEPlace[nb_NotebookObject] := Quiet[{AbsoluteCurrentValue[nb, WindowMargins], AbsoluteCurrentValue[nb, WindowSize]}];
iTKVFEWritableQ[nb_] := Quiet[CurrentValue[nb, Editable] =!= False && CurrentValue[nb, Saveable] =!= False];
iTKVFEInsert[nb_NotebookObject, boxes_] := If[! (iTKVDef[NBAccess`NBInsertInputTemplate] && iTKVDef[NBAccess`NBSelectedCellIndices] && iTKVDef[NBAccess`NBMoveAfterCell] && iTKVFEWritableQ[nb]), False,
  (* セルの中か括弧を選んでいれば、そのセルの後ろへ出る (中に書くと文の中に式が埋まる)。セルの間ならその場所 *)
  With[{i = Quiet[NBAccess`NBSelectedCellIndices[nb, "CursorFallback" -> False]]}, If[MatchQ[i, {__Integer}], NBAccess`NBMoveAfterCell[nb, Max[i]]]]; NBAccess`NBInsertInputTemplate[nb, boxes]; True];
iTKVFECopy[s_String] := Quiet[CopyToClipboard[s]];
$iTKVFE = <|"Ready" -> iTKVFEReady, "Talking" -> iTKVFETalking, "Windows" -> iTKVFEWindows, "Input" -> iTKVFEInput, "Selected" -> iTKVFESelected, "Read" -> iTKVFERead,
  "OpenFile" -> iTKVFEOpenFile, "Document" -> iTKVFEDocument, "Browse" -> iTKVFEBrowse, "Select" -> iTKVFESelect,
  "Release" -> iTKVFERelease, "Armed" -> iTKVFEArmed, "Arm" -> iTKVFEArm,
  "Palette" -> iTKVFEPalette, "Window" -> iTKVFEWindow, "Place" -> iTKVFEPlace, "Insert" -> iTKVFEInsert, "Copy" -> iTKVFECopy|>;
iTKVFE[name_String, args___] := $iTKVFE[name][args];

(* 窓の印は NBAccess の公開の口で読み書きする。口が無ければ印は無いものとして動く *)
iTKVTag[nb_, key_String] := If[iTKVDef[NBAccess`NBGetTaggingRule], NBAccess`NBGetTaggingRule[nb, {"SourceVault", key}], Missing["NBAccess"]];
iTKVMark[nb_NotebookObject, id_String] := If[! (iTKVDef[NBAccess`NBSetTaggingRule] && iTKVDef[NBAccess`NBGetTaggingRule]), False,
  Quiet[NBAccess`NBSetTaggingRule[nb, {"SourceVault", "TheKGRef"}, <|"Scheme" -> "Id", "Value" -> id|>]];
  iTKVMarkRef[iTKVTag[nb, "TheKGRef"]] === id];
iTKVMark[___] := False;

(* ---------------- 窓 1 枚の判定 (純関数) ---------------- *)
iTKVField[w_, k_] := Lookup[w, k, Missing["NotGiven"]];
iTKVTheKGWindowQ[w_] := With[{t = iTKVField[w, "TheKG"]}, ! (MissingQ[t] || MemberQ[{None, Inherited, "", {}, <||>}, t])];
iTKVPaletteQ[w_] := MemberQ[{"Palette", "ModelessDialog", "ModalDialog", "MovableModalDialog"}, iTKVField[w, "Frame"]] ||
  (iTKVField[w, "Saveable"] === False && TrueQ[iTKVField[w, "Floating"]]);
iTKVPath[w_] := With[{p = iTKVField[w, "Path"]}, If[StringQ[p] && StringTrim[p] =!= "", p, None]];
(* ヘルプのページなど、Wolfram が入れたもの *)
iTKVUnder[p_, dir_] := StringQ[dir] && dir =!= "" && StringStartsQ[ToLowerCase[StringReplace[p, "\\" -> "/"]], ToLowerCase[StringReplace[dir, "\\" -> "/"]] <> "/"];
iTKVSystemQ[w_] := With[{p = iTKVPath[w]}, p =!= None && AnyTrue[{$InstallationDirectory, FileNameJoin[{$BaseDirectory, "Paclets"}], FileNameJoin[{$UserBaseDirectory, "Paclets"}]}, iTKVUnder[p, #] &]];

(* FE のメッセージの窓: 保存先が無く、題を誰も付けていない (WindowTitle が Automatic) のに、題がこの語になる窓。利用者の未保存の窓は「無題-1」になる。
   MessagesNotebook[] と比べると、無いときに窓ができうるので使わない *)
iTKVMessagesQ[w_] := TrueQ[iTKVField[w, "AutoTitle"]] && iTKVPath[w] === None && MemberQ[{"メッセージ", "Messages"}, iTKVField[w, "Title"]];

(* the KG の Id の形 *)
$iTKVIdForm = RegularExpression["sv://(?:object|group|relation)/\\S+"];
(* 印 TheKGRef → 参照 | None。"Id" は the KG の Id そのもの (この層の [開く] が付ける)。ほかは core の TheKGId が読む書式 *)
$iTKVSchemes = {"GraphId", "KGNode", "MailRecordId", "OOPSCounter", "OOPSSession", "MailThread", "Topic"};
iTKVMarkRef[t_] := Module[{a = iTKVAssoc[t], s, v},
  If[a === None, Return[None]];
  s = Lookup[a, "Scheme", None]; v = Lookup[a, "Value", None];
  Which[
    s === "Id", If[StringQ[v] && StringMatchQ[v, $iTKVIdForm], v, None],
    ! MemberQ[$iTKVSchemes, s], None,
    s === "KGNode", If[MatchQ[v, {_String, _String}], <|"Scheme" -> s, "Value" -> v|>, None],
    (StringQ[v] && StringTrim[v] =!= "") || IntegerQ[v], <|"Scheme" -> s, "Value" -> v|>,
    True, None]];
(* 既存の「開く」が付ける題名の接頭辞。形が全部合うときだけ *)
iTKVTitleRef[title_] := Module[{t = iTKVStr[title], c},
  c = StringCases[t, RegularExpression["^Mail: (svmail-[0-9A-Za-z._-]+)$"] -> "$1"];
  If[c =!= {}, Return[<|"Scheme" -> "MailRecordId", "Value" -> First[c]|>]];
  c = StringCases[t, RegularExpression["^oops: (\\d+)$"] -> "$1"];
  If[c =!= {}, <|"Scheme" -> "OOPSCounter", "Value" -> FromDigits[First[c]]|>, None]];

SourceVaultTheKGFocusResolve[w_Association] := Module[{r},
  Which[
    iTKVTheKGWindowQ[w], Missing["TheKGWindow"],
    iTKVPaletteQ[w], Missing["Palette"],
    (* 見えない窓 (claudecode などが裏で使う) は、手前のノートにも種にもしない *)
    iTKVField[w, "Visible"] === False, Missing["Hidden"],
    (r = iTKVMarkRef[iTKVField[w, "Ref"]]) =!= None, r,
    (r = iTKVTitleRef[iTKVField[w, "Title"]]) =!= None, r,
    iTKVSystemQ[w] || iTKVMessagesQ[w], Missing["System"],
    iTKVPath[w] =!= None, <|"Scheme" -> "Path", "Value" -> iTKVPath[w]|>,
    True, Missing["Unsaved"]]];
SourceVaultTheKGFocusResolve[___] := iTKVBadArg["win"];

(* ---------------- 手前のノート (latch。純関数) ----------------
   パレットの補助 View では、入力欄がキーを持つ間は、入力先もその View になる (2026-12-29 の実機の値)。そうでなければ、入力先の作業ノートが手前になる。普通の窓で開いた補助 View では、入力先は補助 View 自身になる。
   観測は押したときだけなので、そのときは、その前にどのノートで作業していたかを窓の並び (手前から) で決める。覚えている窓を使うのは、並びから決められないときだけ (先に見ると、ノートを替えても前のノートのままになる)。
   普通の窓 = the KG の窓・パレット・ダイアログ・ヘルプ・メッセージの窓・見えない窓でなく、参照が取れるか、保存できる窓 (保存できない一覧の窓は外す) *)
iTKVOrdinaryQ[w_Association] := With[{r = SourceVaultTheKGFocusResolve[w]},
  ! MissingQ[r] || (r === Missing["Unsaved"] && iTKVField[w, "Saveable"] =!= False)];
iTKVOrdinaryQ[_] := False;
(* last = 覚えている窓 | None、input = 観測した入力先、win = その属性 | None、open = {{窓, 属性}…} (手前から) → {窓 | None, 決め方} *)
iTKVLatchNext[last_, input_, win_, open_List] := Module[{known = open[[All, 1]], usual = Select[open, iTKVOrdinaryQ[Last[#]] &]},
  Which[
    iTKVOrdinaryQ[win] && MemberQ[known, input], {input, "Input"},
    (* 一番手前の 1 枚をそのまま使う。未保存でも飛ばさない (飛ばすと、後ろのノートのものが手前のものとして出る) *)
    usual =!= {}, {First[First[usual]], "Topmost"},
    last =!= None && AnyTrue[open, First[#] === last && iTKVField[Last[#], "Visible"] =!= False &], {last, "Latched"},
    True, {None, "None"}]];

(* 覚えている窓。記録はメモリだけ *)
If[! MatchQ[$iTKVLatch, _NotebookObject], $iTKVLatch = None];
(* いまも開いていて、見えているノート | None (Queued のボタンと関数の主評価の中だけで呼ぶ) *)
iTKVStillOpen[nb_, read_ : iTKVReadWindow] := If[MatchQ[nb, _NotebookObject] && ! TrueQ[iTKVFE["Talking"]] && TrueQ[iTKVFE["Ready"]] && MemberQ[iTKVFE["Windows"], nb] && iTKVField[read[nb], "Visible"] =!= False, nb, None];
iTKVFrontNotebook[] := iTKVStillOpen[$iTKVLatch];
iTKVReadWindow[nb_] := Replace[iTKVFE["Read", nb], Except[_Association] -> <||>];
(* 窓の種類。この 4 つの語だけ (題・パス・NotebookObject は出さない)。read = 窓 → 属性 *)
iTKVWindowWord[nb_, read_] := If[! MatchQ[nb, _NotebookObject], "None",
  With[{w = read[nb]}, Which[w === <||>, "Other", iTKVTheKGWindowQ[w], "TheKG", iTKVOrdinaryQ[w], "Ordinary", True, "Other"]]];
(* 診断: iTKVSelectFront が最後に見たもの | None。<|"At" -> 時刻, "Input"・"Selected"・"Target" -> 窓の種類, "Did" -> 戻したか, "Released" -> 手放した窓の数|>。
   入力が戻らないときに、所有者がノートで評価して見る。記録はメモリだけ *)
$iTKVLastSelect = None;
(* 検索やボタンの後に、入力を作業ノートへ戻す (仕様 16.2)。戻すのは、選ばれた窓か入力先のどちらかが、まだ the KG の窓のときだけ
   (パレットの View で入力欄がキーを持つ間は、選ばれた窓も入力先も the KG の窓になる = 2026-12-29 の実機の値。普通の窓の View では、入力先がその窓になる。
   計算の間に別のノートへ移っていたら、どちらも the KG の窓でないので、入力を奪わない。ノートの中の帯を押したときも、そのノートのまま)。
   戻す先は want (開いていれば)、無ければ手前のノート。手前の決め方は観測 (iTKVLatchNext) と同じ: 入力先が普通の窓ならそれ、違えばいま一番手前の普通の窓
   (並びだけで決めると、見出しに出ているのと違うノートへ入力が移りうる)。同じ窓の属性は 1 回だけ読む。
   注意: ノートを選び直すだけでは、FE の答えが変わるだけでキーはパレットに残る (2026-12-30 の実機)。だから、選び直す前に、入力先か選ばれた窓になっている the KG のパレットを手放す
   ("Release" = WindowClickSelect -> False のままにする)。欄をクリックしたときに True に戻す (iTKVArm。この部分は実機でまだ確かめていない)。普通の窓の View と、戻す先が無いときは手放さない。
   release -> False なら、選び直すだけで手放さない (入口の関数。開いた直後のパレットは、今までどおり 1 回のクリックで打てる) *)
iTKVSelectFront[want_ : None, release_ : True] := Module[{input, selected, words, seen, open, nb = None, held = {}},
  If[TrueQ[iTKVFE["Talking"]] || ! TrueQ[iTKVFE["Ready"]], Return[False]];
  seen[n_] := seen[n] = iTKVReadWindow[n];
  input = iTKVFE["Input"]; selected = iTKVFE["Selected"];
  words = iTKVWindowWord[#, seen] & /@ {input, selected};
  If[MemberQ[words, "TheKG"],
    nb = iTKVStillOpen[want, seen];
    If[nb === None, open = iTKVFE["Windows"];
      nb = If[words[[1]] === "Ordinary" && MemberQ[open, input], input, SelectFirst[Take[open, UpTo[$iTKVMaxWindows]], iTKVOrdinaryQ[seen[#]] &, iTKVStillOpen[$iTKVLatch, seen]]]];
    If[nb =!= None,
      If[release, held = Select[DeleteDuplicates[Pick[{input, selected}, words, "TheKG"]], iTKVPaletteQ[seen[#]] &]];
      Scan[iTKVFE["Release", #] &, held]; iTKVFE["Select", nb]]];
  $iTKVLastSelect = <|"At" -> AbsoluteTime[], "Input" -> words[[1]], "Selected" -> words[[2]], "Target" -> iTKVWindowWord[nb, seen], "Did" -> (nb =!= None), "Released" -> Length[held]|>;
  nb =!= None];
(* [開く] で窓が出た後: ノートは選ばずに、その View のパレットだけを手放す。欄をクリックした後のパレットは「クリックで選べる窓」のまま残り、次に空いた所を押したときにキーを取るため *)
iTKVLetGo[vid_] := Module[{seen, p},
  seen[n_] := seen[n] = iTKVReadWindow[n];
  p = iTKVStillOpen[Lookup[Replace[iTKVGet[vid], None -> <||>], "Window", None], seen];
  If[p =!= None && iTKVPaletteQ[seen[p]] && iTKVFE["Armed", p] =!= False, iTKVFE["Release", p]];];
(* 検索欄の BoxID (欄と iTKVArm が同じものを使う) *)
$iTKVFieldId = "TheKGSearchField";
(* 検索欄をクリックしたとき: 手放したパレットを、打てる状態に戻して、欄にカーソルを入れる (クリックが欄に渡るのが先でも、もう 1 回押さずに打てるように)。
   もう打てる状態なら何もしない (欄の中のふつうのクリックでは、カーソルを動かさない)。
   クリックのたびに FE が終わりを待つので、状態の Lookup と FE への読み 1 回だけにする (窓の列・core・ファイルを読まない)。id = 押した欄の BoxID *)
iTKVArm[vid_, id_String : $iTKVFieldId] := If[iTKVGate["Direct"] === None && ! TrueQ[iTKVFE["Talking"]] && TrueQ[iTKVFE["Ready"]],
  With[{p = Lookup[Replace[iTKVGet[vid], None -> <||>], "Window", None]}, If[MatchQ[p, _NotebookObject] && iTKVFE["Armed", p] === False, iTKVFE["Arm", p, id]];]];

(* ---------------- 窓の列 → 焦点 (純関数) ---------------- *)
$iTKVMaxWindows = 40;
$iTKVOpenWeight = 0.3;
(* 題の語で種を探すのは、保存したファイルの窓だけ (ほかの題は記録番号) *)
iTKVSeedText[w_, ref_] := If[AssociationQ[ref] && ref["Scheme"] === "Path",
  With[{t = iTKVOneLine[StringReplace[iTKVStr[iTKVField[w, "Title"]], RegularExpression["(?i)\\.nb$"] -> ""]]}, If[t === "", <||>, <|"Text" -> t|>]], <||>];
iTKVWinOut[w_, ref_, group_] := <|"Group" -> group, "Title" -> iTKVOneLine[iTKVField[w, "Title"]], "Ref" -> ref|>;
(* front = 手前の窓 | None、open = {{窓, 属性}…}、over = 上限を超えて読まなかった枚数。
   "AutoTitle" = 手前の窓の題を誰も付けていない (FE が付けた題)。見出しの名前 (iTKVFrontName) にだけ使い、SourceVaultTheKGFocus の答えには入れない *)
iTKVMakeFocus[front_, open_List, over_Integer : 0] := Module[{rows, first, rest, skipped, seeds},
  rows = {#[[1]], #[[2]], SourceVaultTheKGFocusResolve[#[[2]]]} & /@ open;
  skipped = over + Count[rows[[All, 3]], Missing["Unsaved"]];
  first = SelectFirst[rows, First[#] === front &, None];
  rest = Select[rows, First[#] =!= front && ! MissingQ[Last[#]] &];
  rest = DeleteDuplicatesBy[Select[rest, first === None || Last[#] =!= Last[first] &], Last];
  first = If[first === None, None, iTKVWinOut[first[[2]], first[[3]], "w1"] -> first];
  rest = MapIndexed[iTKVWinOut[#1[[2]], #1[[3]], "w" <> ToString[First[#2] + 1]] -> #1 &, rest];
  seeds = Map[Function[r, With[{o = First[r], raw = Last[r]}, If[MissingQ[o["Ref"]], Nothing,
    Join[<|"Ref" -> o["Ref"], "Weight" -> If[o["Group"] === "w1", 1., $iTKVOpenWeight], "Role" -> If[o["Group"] === "w1", "Front", "Open"], "Group" -> o["Group"]|>, iTKVSeedText[raw[[2]], o["Ref"]]]]]],
    If[first === None, rest, Prepend[rest, first]]];
  <|"Front" -> If[first === None, None, First[first]], "AutoTitle" -> (first =!= None && TrueQ[iTKVField[Last[first][[2]], "AutoTitle"]]), "Open" -> (First /@ rest), "Skipped" -> skipped,
    "OpenHash" -> StringTake[Hash[BinarySerialize[Sort[#["Ref"] & /@ seeds]], "SHA256", "HexString"], 16], "Seeds" -> seeds|>];

(* ---------------- 観測 (FE を読む。Queued のボタンか、関数の主評価の中だけ) ----------------
   → 焦点 ("Status" -> "OK") か <|"Status" -> "Busy" | "NoFrontEnd" | "NoNotebook" | "Refused" | "Unavailable", …|>。
   戻り値はノートブックのパスを含むので、入口で主体を見る。 *)
iTKVObserve[max_Integer : $iTKVMaxWindows] := Module[{gate = iTKVGate["Direct"], all, input, take, open, win, front, how},
  If[gate =!= None, Return[gate]];
  If[TrueQ[iTKVFE["Talking"]], Return[<|"Status" -> "Busy"|>]];
  If[! TrueQ[iTKVFE["Ready"]], Return[<|"Status" -> "NoFrontEnd"|>]];
  all = iTKVFE["Windows"]; input = iTKVFE["Input"];
  (* 入力先と覚えている窓は、上限の外にあっても見る *)
  take = DeleteDuplicates[Join[Take[all, UpTo[max]], Select[{input, $iTKVLatch}, MemberQ[all, #] &]]];
  open = Select[{#, iTKVFE["Read", #]} & /@ take, AssociationQ[Last[#]] &];
  win = Replace[SelectFirst[open, First[#] === input &, None], {_, w_} :> w];
  {front, how} = iTKVLatchNext[$iTKVLatch, input, win, open];
  $iTKVLatch = front;
  If[front === None && AllTrue[open, MissingQ[SourceVaultTheKGFocusResolve[Last[#]]] &], Return[<|"Status" -> "NoNotebook"|>]];
  Join[<|"Status" -> "OK", "At" -> AbsoluteTime[], "FrontBasis" -> how|>, iTKVMakeFocus[front, open, Length[all] - Length[take]]]];

$iTKVFocusOptions = {"MaxWindows" -> 40};
SourceVaultTheKGFocus[opts___] := Module[{o = iTKVOpts[$iTKVFocusOptions, {opts}], gate = iTKVGate["Direct"], f},
  If[! AssociationQ[o], Return[o]];
  If[! (IntegerQ[o["MaxWindows"]] && 1 <= o["MaxWindows"] <= 200), Return[iTKVBadArg["MaxWindows"]]];
  If[gate =!= None, Return[gate]];
  f = iTKVHold[iTKVObserve[o["MaxWindows"]]];
  If[! AssociationQ[f] || f["Status"] =!= "OK", Return[f]];
  SourceVault`TheKGPrivate`iTKGExit[Append[KeyDrop[f, "AutoTitle"], "PrivacyLevel" -> 1.], 1.]];

(* ================================================================
   5. [開く] (仕様 16.6)
   ================================================================ *)

(* 開く関数の表: 動作 → f[引数, Id, PL] → 開いた窓 | "Opened" (窓は分からない) | {"Unavailable" | "Failed" | "Refused" | "NotFound", 理由}。
   約束: 窓か "Opened" を返すのは、本物を出せたときだけ。出せないときは、窓を作らずに {状態, 理由} を返す。相手の関数は「未ロード」などと書いただけの窓を自分で作ることがあり、
   ここで "Opened" にすると、その窓に印が付いて手前のものとして扱われる。相手がそうする条件は、呼ぶ前に確かめる (メモリを見るだけで分かるもの)。
   残り: 要約も保存したノートも無い Eagle の項目では、相手が「サマリー未生成」の窓を作る (前もって知るには要約のファイルを読むので、ここでは確かめない)。
   メールと Eagle は、相手が窓を作れなかったこと (CreateDocument・NotebookOpen の失敗) を答えに出さないので、窓が無くても "Opened" になりうる (そのとき印は付かない)。
   自前の素の窓でなく既存の「開く」を呼ぶ (メール本文のセルの機密の印を落とさないため)。
   閲覧の記録を書く SourceVaultCrossLinkOpen は呼ばない。メールだけは、相手が開いた回数と時刻を書く (iTKVOpenMail)。
   "Set" (集合と知識グラフの点) だけは窓を作らず、押された View にカードを出す。そのため f[viewId | None] で開く関数になる。 *)
$iTKVNoModule = {"Unavailable", "ModuleNotLoaded"};

iTKVOpenPath[p_] := Which[
  ! StringQ[p] || ! TrueQ[Quiet[FileExistsQ[p]]], {"NotFound", "FileNotFound"},
  (* 区切りが / のまま開くと、その窓のメニューの「保存」が失敗する *)
  True, With[{nb = iTKVFE["OpenFile", Quiet[AbsoluteFileName[p]]]}, If[MatchQ[nb, _NotebookObject], nb, {"Failed", "NotebookOpen"}]]];
iTKVOpenNotebook[a_, id_, _] := Module[{r},
  If[StringQ[Lookup[a, "Path", None]], Return[iTKVOpenPath[a["Path"]]]];
  If[! iTKVDef[SourceVault`TheKGPrivate`iTKGLocate], Return[{"Unavailable", "CoreUnavailable"}]];
  (* 題とキーワードだけを写したノート: パスは所有者の直接の評価の中でだけ解ける *)
  r = Block[{SourceVault`TheKGPrivate`$iTKGNoExit = True}, SourceVault`TheKGPrivate`iTKGLocate[id]];
  Which[
    AssociationQ[r], iTKVOpenPath[Lookup[r, "Path", None]],
    r === Missing["Refused"], {"Refused", "OwnerDirectOnly"},
    r === Missing["NotFound"], {"NotFound", "FileNotFound"},
    True, {"Unavailable", "NoLocation"}]];
(* メールは、ほかの画面 (横断検索・索引の表・要対応メール・提案タスク) と同じ maildb の本文の窓で開く。この窓は開いた回数と最後に開いた時刻を記録する (所有者の決定 2026-12-29)。
   本文はその月のファイルが読み込まれていないと出ないので、索引の ShardKey ("置き場/yyyymm") でその月だけを読む。置き場の名前は、ここから外へ出さない。
   相手は本文を読めないとき診断の窓を作るので、先に本文の状態だけを見る (本文は変数にも状態にも入れない) *)
iTKVOpenMail[a_, _, _] := Module[{rid = iTKVStr[Lookup[a, "RecordId", ""]], row, key},
  If[! (iTKVDef[SourceVault`SourceVaultMailShowBody] && iTKVDef[SourceVault`SourceVaultMailGetBody] && iTKVDef[SourceVault`SourceVaultMailSnapshotGet] &&
    iTKVDef[SourceVault`SourceVaultMailIndexGet] && iTKVDef[SourceVault`SourceVaultMailEnsureLoaded]), Return[$iTKVNoModule]];
  If[rid === "", Return[{"Failed", "BadArguments"}]];
  If[! AssociationQ[SourceVault`SourceVaultMailSnapshotGet[rid]],
    row = SourceVault`SourceVaultMailIndexGet[rid];
    If[! AssociationQ[row], Return[{"NotFound", "FileNotFound"}]];
    key = StringSplit[iTKVStr[Lookup[row, "ShardKey", ""]], "/", All];
    If[Length[key] =!= 2 || MemberQ[key, ""], Return[{"Unavailable", "NotLoaded"}]];
    SourceVault`SourceVaultMailEnsureLoaded @@ key;
    If[! AssociationQ[SourceVault`SourceVaultMailSnapshotGet[rid]], Return[{"Unavailable", "NotLoaded"}]]];
  If[Lookup[Replace[SourceVault`SourceVaultMailGetBody[rid], Except[_Association] -> <||>], "Status", ""] =!= "Ok", Return[{"Failed", "BodyUnreadable"}]];
  If[Lookup[Replace[SourceVault`SourceVaultMailShowBody[rid], Except[_Association] -> <||>], "Status", ""] === "Shown", "Opened", {"Failed", "NoWindow"}]];
(* OOPS のアーカイブの表 key に、欄 field が value の行があるか → None (ある) | {状態, 理由}。メモリにあるものだけを見る。
   読み込まれていないときに相手を呼ぶと、アーカイブ全部の読み込みが始まる。行が無いときは、相手の答え (Missing) を書いただけの窓ができる *)
iTKVOOPSWhy[key_, field_, value_] := Which[
  ! iTKVHasOOPSQ[], {"Unavailable", "NotLoaded"},
  AnyTrue[Replace[Lookup[SourceVault`TheKGAdaptersPrivate`iTKAOOPSState[], key, {}], Except[_List] -> {}], AssociationQ[#] && Lookup[#, field, None] === value &], None,
  True, {"NotFound", "FileNotFound"}];
iTKVOpenOOPSMail[a_, _, pl_] := With[{c = Lookup[a, "Counter", None]}, Which[
  ! IntegerQ[c], {"Failed", "BadArguments"},
  ! (iTKVDef[SourceVault`Private`iSVOOPSOpenMailDoc] || iTKVDef[SourceVault`SourceVaultOOPSMailView]), $iTKVNoModule,
  iTKVOOPSWhy["Mails", "Counter", c] =!= None, iTKVOOPSWhy["Mails", "Counter", c],
  iTKVDef[SourceVault`Private`iSVOOPSOpenMailDoc], SourceVault`Private`iSVOOPSOpenMailDoc[c],
  True, iTKVWindow[SourceVault`SourceVaultOOPSMailView[c], "oops: " <> ToString[c], pl]]];
iTKVOpenOOPSThread[a_, _, pl_] := With[{s = iTKVStr[Lookup[a, "Id", ""]]}, Which[
  ! iTKVDef[SourceVault`SourceVaultOOPSThreadView], $iTKVNoModule,
  iTKVOOPSWhy["Sessions", "MailSessionId", s] =!= None, iTKVOOPSWhy["Sessions", "MailSessionId", s],
  True, iTKVWindow[SourceVault`SourceVaultOOPSThreadView[s], "OOPS のスレッド", pl]]];
(* Id が空だと、相手は保存したノートのうちの最初の 1 つ (別の項目のもの) を開く *)
iTKVOpenEagle[a_, _, _] := With[{i = iTKVStr[Lookup[a, "Id", ""]]}, Which[
  ! iTKVDef[SourceVault`SourceVaultEagleShowSummary], $iTKVNoModule,
  i === "", {"Failed", "BadArguments"},
  True, SourceVault`SourceVaultEagleShowSummary[i]; "Opened"]];
(* 読めなかったときも、相手は URI と理由だけの連想を返す: 形の悪い URI ("Valid" -> False)・Eagle の項目が無い ("Reason")・中身の無い種類 ("Note")・無いスナップショット・無いファイル *)
iTKVNoPropsQ[r_] := ! AssociationQ[r] || r["Valid"] === False || KeyExistsQ[r, "Reason"] || KeyExistsQ[r, "Note"] || MissingQ[Lookup[r, "Snapshot", ""]] ||
  (Lookup[r, "Namespace", ""] === "file" && MissingQ[Lookup[r, "FileByteCount", ""]]);
iTKVOpenSource[a_, _, pl_] := If[! iTKVDef[SourceVault`SourceVaultObjectProperties], $iTKVNoModule,
  With[{r = SourceVault`SourceVaultObjectProperties[iTKVStr[Lookup[a, "URI", ""]]]},
    If[iTKVNoPropsQ[r], {"Failed", "NoProperties"}, iTKVWindow[Dataset[r], "資料の情報", If[KeyExistsQ[r, "PrivacyLevel"], Max[pl, iTKVPL[r["PrivacyLevel"]]], pl]]]]];
iTKVOpenURL[a_, _, _] := With[{u = iTKVStr[Lookup[a, "URL", ""]]},
  If[StringMatchQ[u, RegularExpression["https?://\\S+"]], iTKVFE["Browse", u]; "Opened", {"Failed", "BadURL"}]];
(* 式から直に呼ばれたとき (vid が None) は、出す所が無い。所有者の直接の操作かどうかは iTKVCardNow が見る *)
iTKVOpenSet[vid_][_, id_, _] := If[! StringQ[vid], {"Unavailable", "CardInView"},
  iTKVCardNow[vid, id, 0, Lookup[Replace[iTKVGet[vid], None -> <||>], "CardTrail", {}]]];
$iTKVOpeners = <|"Notebook" -> iTKVOpenNotebook, "Mail" -> iTKVOpenMail, "OOPSMail" -> iTKVOpenOOPSMail, "OOPSThread" -> iTKVOpenOOPSThread,
  "Eagle" -> iTKVOpenEagle, "Source" -> iTKVOpenSource, "URL" -> iTKVOpenURL, "Set" -> iTKVOpenSet|>;

(* 式を 1 つ見せる窓。0.5 以上なら、セルに NBAccess の機密の印を付ける *)
iTKVWindow[expr_, title_String, pl_] := With[{p = iTKVPL[pl], o = NBAccess`$NBConfidentialCellOpts},
  iTKVFE["Document", If[p >= 0.5,
    ExpressionCell[expr, "Output", TaggingRules -> {"claudecode" -> {"privacyLevel" -> p, "confidential" -> True}}, Sequence @@ If[ListQ[o], o, {}]],
    ExpressionCell[expr, "Output"]], title]];

(* 開いた窓に「何の窓か」の印を付ける (次の観測で種になる)。保存したファイルの窓には付けない: 利用者のファイルを書き換えることになり、
   ノートブックはパスから分かる *)
iTKVMarkOpened[action_, nb0_, before_List, id_] := Module[{nb = nb0, new},
  If[MemberQ[{"Notebook", "URL", "Set"}, action], Return[False]];
  If[! MatchQ[nb, _NotebookObject],
    new = Complement[iTKVFE["Windows"], before];
    If[Length[new] =!= 1, Return[False]]; nb = First[new]];
  If[iTKVPath[Replace[iTKVFE["Read", nb], Except[_Association] -> <||>]] =!= None, False, iTKVMark[nb, id]]];

(* 戻り値の "Id": the KG の Id の形のものだけを写す (渡された文字列がパスのことがある) *)
iTKVIdOut[id_] := If[StringQ[id] && StringMatchQ[id, $iTKVIdForm], id, Missing["NotAnId"]];
(* その段に無いときの理由。段 c では、手元の段にならあるかどうかを言わない *)
iTKVNotInWhy[tier_] := If[tier === "c", "NotInThisTier", "NotInTheKG"];
(* vid = 行のボタンを押された View | None (式から直に) *)
iTKVOpenNow[id_, vid_ : None] := Module[{r = iTKVCore["Resolve", id, "Tier" -> "l"], open, action, f, before, res, nid, out},
  out[status_, more_ : <||>] := Join[<|"Status" -> status, "Id" -> If[StringQ[nid], nid, iTKVIdOut[id]]|>, more];
  Which[
    MatchQ[r, Missing["CoreUnavailable", _]], Return[out["Unavailable", <|"Reason" -> "CoreUnavailable"|>]],
    r === Missing["NotFound"], Return[out["NotFound", <|"Reason" -> iTKVNotInWhy[Lookup[Replace[iTKVGet[vid], None -> <||>], "Tier", "l"]]|>]],
    MissingQ[r], Return[out["Unavailable", <|"Reason" -> First[r]|>]],
    ! AssociationQ[r], Return[out["Failed", <|"Reason" -> If[Head[r] === Failure, First[r], "Resolve"]|>]]];
  nid = r["Id"]; open = r["Open"];
  If[open === Missing["NotFound"], Return[out["NotFound", <|"Reason" -> "FileNotFound"|>]]];
  If[! AssociationQ[open], Return[out["Unavailable", <|"Reason" -> If[MissingQ[open] && Length[open] > 0, First[open], "NoOpener"]|>]]];
  action = Lookup[open, "Action", ""]; f = Lookup[$iTKVOpeners, action, None];
  If[f === None, Return[out["Unavailable", <|"Action" -> action, "Reason" -> "NoOpener"|>]]];
  If[action === "Set", f = f[vid]];
  before = iTKVFE["Windows"];
  (* 相手の関数のメッセージはパスや件名を含みうるので出さない *)
  res = Quiet[iTKVCaught[f[Replace[Lookup[open, "Args", <||>], Except[_Association] -> <||>], nid, iTKVPL[r["PrivacyLevel"]]], {"Failed", "Throw"}]];
  Which[
    MatchQ[res, {_String, _String}], out[First[res], <|"Action" -> action, "Reason" -> Last[res]|>],
    MatchQ[res, _NotebookObject] || res === "Opened", out["Opened", <|"Action" -> action, "Marked" -> TrueQ[iTKVMarkOpened[action, res, before, nid]]|>],
    True, out["Failed", <|"Action" -> action, "Reason" -> "NoWindow"|>]]];

(* ---- 知識グラフの点の中身の窓と [元を開く] ----
   どちらも、押された View の段で core を読み直してから開く。中身は adapter がいまの知識グラフから読む (the KG の行には、中身の全部は無い)。
   点の PL は、行のものと、いま読んだものの大きいほう。段 c では、それが 0.5 以上なら出さない *)
$iTKVPartName = <|"Lead" -> "リード文", "Points" -> "箇条書き", "Details" -> "補足", "Summary" -> "要約", "Gist" -> "要点", "Talk" -> "話す文", "Cite" -> "出典", "Text" -> "元の文"|>;
iTKVTierOf[vid_] := Lookup[Replace[iTKVGet[vid], Except[_Association] -> <||>], "Tier", "c"];
iTKVBodyView[a_] := Module[{l = Function[k, Replace[Lookup[a, k, {}], Except[_List] -> {}]], g = iTKVPlain[Lookup[a, "Graph", ""]], t = iTKVPlain[Lookup[a, "Label", ""]], parts, sl},
  parts = Select[Cases[l["Parts"], {_String, _String}], StringTrim[Last[#]] =!= "" &]; sl = Cases[l["Slides"], _Integer];
  Column[Flatten[{If[g === "", {}, iTKVPara["知識グラフ: " <> g, $iTKVWidth, $iTKVGray]], iTKVPara[If[t === "", "(題なし)", t], $iTKVWidth, 13, Bold],
    If[sl === {}, {}, iTKVPara["スライドの番号: " <> StringRiffle[ToString /@ sl, ", "], $iTKVWidth, $iTKVGray]],
    If[parts === {}, iTKVGrayText["この点には文が無い。"], {iTKVHeadText[Lookup[$iTKVPartName, First[#], iTKVPlain[First[#]]]], iTKVPara[Last[#]]} & /@ parts]}], Spacings -> 0.6]];
(* → {"Opened", 印を付けたか} | {状態, 理由} *)
iTKVBodyShow[id_, vid_] := Module[{tier = iTKVTierOf[vid], n, a, pl, before, nb},
  If[iTKVGate["Direct"] =!= None, Return[{"Refused", "OwnerDirectOnly"}]];
  n = iTKVCore["Node", id, "Tier" -> tier];
  If[! AssociationQ[n], Return[iTKVCardMiss[tier, {n}]]];
  If[iTKVShowable[{n}, tier] === {}, Return[{"NotFound", iTKVNotInWhy[tier]}]];
  If[Lookup[n, "Kind", ""] =!= "KGNode", Return[{"Unavailable", "NoOpener"}]];
  If[! iTKVDef[SourceVault`TheKGAdaptersPrivate`iTKAKGNodeNow], Return[$iTKVNoModule]];
  a = Quiet[iTKVCaught[SourceVault`TheKGAdaptersPrivate`iTKAKGNodeNow[Replace[Lookup[n, "Ref", None], Except[_Association] -> <||>]], {"Failed", "Throw"}]];
  If[MatchQ[a, {_String, _String}], Return[a]];
  If[! AssociationQ[a], Return[{"Failed", "BodyUnreadable"}]];
  pl = Max[iTKVPL[n["PrivacyLevel"]], iTKVPL[Lookup[a, "PrivacyLevel", 1.]]];
  If[tier === "c" && pl >= 0.5, Return[{"Unavailable", "AboveTier"}]];
  before = iTKVFE["Windows"]; nb = iTKVWindow[iTKVBodyView[a], "知識グラフの点", pl];
  If[MatchQ[nb, _NotebookObject], {"Opened", TrueQ[iTKVMarkOpened["Body", nb, before, n["Id"]]]}, {"Failed", "NoWindow"}]];
(* 部分グラフの集合には「もとになった」の辺が無い (adapter は母体にだけ付ける)。来歴の "Parent" を 10 段までたどって、母体の集合の Id を返す。
   読むのは View の段だけなので、この段に無い母体と、輪では、そこで止まる *)
iTKVMotherOf[tier_, g_] := Module[{p = g, seen = {}, e},
  While[StringQ[p] && ! MemberQ[seen, p] && Length[seen] <= 10,
    AppendTo[seen, p]; e = iTKVCore["Edge", p, "Tier" -> tier, "MemberLimit" -> 1];
    p = If[iTKVShowable[{e}, tier] =!= {} && Lookup[e, "Type", ""] === "Subgraph",
      iTKVCore["Id", <|"Scheme" -> "GraphId", "Value" -> Lookup[Replace[Lookup[e, "Provenance", None], Except[_Association] -> <||>], "Parent", ""]|>], None]];
  Last[seen]];
(* 知識グラフ (集合の Id か、その点の Id) の「もとになった」の相手。0 件・2 件以上は、理由の語で知らせる → 連想 | {状態, 理由} *)
iTKVOriginGo[id_, vid_] := Module[{tier = iTKVTierOf[vid], n, g, inc, from, r},
  If[iTKVGate["Direct"] =!= None, Return[{"Refused", "OwnerDirectOnly"}]];
  n = iTKVCore["Node", id, "Tier" -> tier];
  g = If[AssociationQ[n], iTKVCore["Id", <|"Scheme" -> "GraphId", "Value" -> Lookup[Replace[Lookup[n, "Ref", None], Except[_Association] -> <||>], "GraphId", ""]|>], id]; If[StringQ[g], g = iTKVMotherOf[tier, g]];
  inc = If[StringQ[g], iTKVCore["Incident", g, "Tier" -> tier], {}];
  (* その段に知識グラフが無いときも、元が無いときと同じに答える *)
  If[! ListQ[inc] && inc =!= Missing["NotFound"], Return[iTKVCardMiss[tier, {inc}]]];
  inc = Select[iTKVShowable[inc, tier], Lookup[#, "Type", ""] === "Derives" && Lookup[#, "Dir", ""] === "head" && Lookup[#, "Layer", "S"] =!= "S" && Lookup[#, "Status", ""] === "Accepted" &];
  from = DeleteDuplicates[#["Id"] & /@ Select[iTKVShowable[Flatten[Lookup[#, "Members", {}] & /@ iTKVShowable[iTKVCore["Edge", #["Id"], "Tier" -> tier] & /@ inc, tier]], tier], Lookup[#, "Dir", ""] === "tail" &]];
  Switch[Length[from],
    0, {"NotFound", "NoOrigin"},
    1, iTKVOpenNow[First[from], vid],
    _, r = iTKVCardNow[vid, g, 0, Lookup[iTKVGet[vid], "CardTrail", {}]];
      If[r === "Opened", <|"Status" -> "Opened", "Id" -> g, "Action" -> "Set", "Reason" -> "ManyOrigins", "Marked" -> False|>, r]]];
iTKVAnswer[r_Association, _, _] := r;
iTKVAnswer[{status_, x_}, id_, action_] := Append[<|"Status" -> status, "Id" -> iTKVIdOut[id], "Action" -> action|>, If[status === "Opened", "Marked", "Reason"] -> x];
iTKVBodyNow[id_, vid_] := iTKVAnswer[iTKVCaught[iTKVBodyShow[id, vid], {"Failed", "Throw"}], id, "Body"];
iTKVOriginNow[id_, vid_] := iTKVAnswer[iTKVCaught[iTKVOriginGo[id, vid], {"Failed", "Throw"}], id, "Origin"];

(* f = 開く関数 (iTKVOpenNow | iTKVBodyNow | iTKVOriginNow) *)
iTKVOpenIn[vid_, id_, f_ : iTKVOpenNow] := With[{gate = iTKVGate["Owner"]}, Which[
  gate =!= None, gate,
  TrueQ[iTKVFE["Talking"]], <|"Status" -> "Failed", "Id" -> iTKVIdOut[id], "Reason" -> "Busy"|>,
  ! TrueQ[iTKVFE["Ready"]], <|"Status" -> "NoFrontEnd", "Id" -> iTKVIdOut[id]|>,
  True, iTKVHold[f[id, vid]]]];
SourceVaultTheKGOpen[id : (_String | _Integer | _Association)] := iTKVOpenIn[None, id];
SourceVaultTheKGOpen[___] := iTKVBadArg["id"];

(* 開けなかったときに View が出す 1 行 *)
$iTKVOpenReason = <|"NotInTheKG" -> "the KG に無い", "NotInThisTier" -> "この段の the KG に無い", "FileNotFound" -> "元のものが見つからない (移動か削除)", "OwnerDirectOnly" -> "所有者が直接押したときだけ開ける",
  "ModuleNotLoaded" -> "開くための機能が読み込まれていない", "NotLoaded" -> "元のデータがこのカーネルに読み込まれていない", "CardInView" -> "集合と知識グラフの点は、補助 View の行の [カード] でカードを出す", "ViewNotRead" -> "この View は読み直しが要る ([更新])",
  "AboveTier" -> "表示できる水準より高い", "NotBuilt" -> "the KG が構築されていない", "CoreUnavailable" -> "the KG の core が読み込まれていない",
  "Busy" -> "フロントエンドが書き込みの途中。少し待ってもう一度", "Unavailable" -> "いまは元のデータを読めない", "Refused" -> "断られた", "NoOpener" -> "開く方法が無い", "NoLocation" -> "置き場所が分からない",
  "NoWindow" -> "窓ができなかった", "NotebookOpen" -> "ノートブックを開けなかった", "Throw" -> "開く途中で止まった", "BadURL" -> "開いてよいアドレスの形でない", "BadArguments" -> "開くための情報が足りない",
  "NoProperties" -> "資料の情報を読めなかった", "BodyUnreadable" -> "本文を読めなかった"|>;
(* [元を開く] で、1 つに決まらなかったときの 1 行 *)
$iTKVOriginText = <|"NoOrigin" -> "元になったものは、この段の the KG に無い。", "ManyOrigins" -> "元になったものが複数ある。「つながるもの」から選ぶ。"|>;
iTKVOpenMessage[r_] := Which[
  ! AssociationQ[r], "開けなかった",
  KeyExistsQ[$iTKVOriginText, Lookup[r, "Reason", ""]], $iTKVOriginText[r["Reason"]],
  r["Status"] === "Opened", "",
  r["Status"] === "NoFrontEnd", "フロントエンドが無いので開けない",
  True, "開けなかった: " <> Lookup[$iTKVOpenReason, Lookup[r, "Reason", ""], "理由は分からない"]];

(* ================================================================
   6. 別プロセスの構築 (仕様 10.5)
   ================================================================ *)

(* いま動いている (か、最後に終わった) 構築 <|"Token", "JobID", "StartedAt", "Generation", "Ended"|> | None。この窓のカーネルが始めたものだけ *)
If[! AssociationQ[$iTKVJob], $iTKVJob = None];
$iTKVJobSeconds = 3600;     (* 子のプロセスの締め切り *)
$iTKVBusyTries = 20;        (* 子のプロセスが、ほかの構築の終わりを待つ回数と間隔 (秒) *)
$iTKVBusyPause = 15;

(* 構築の本体。子のプロセスと、View の [この場で構築] が使う。返すのは状態の語だけ (子では台帳のファイルに書かれるため)。
   "Failed" の数は claudecode の仕事の通知が読む。"Batch" は View では読まない: 無いと、子の台本が作る done.json が JSON にできず 0 バイトになる *)
iTKVBuildSteps[o_List, wait : (True | False) : False] := Module[{x, r, lex = "Skipped", n = 0, word},
  word[a_] := Which[AssociationQ[a], iTKVStr[Lookup[a, "Status", "Failed"]], MissingQ[a], "Unavailable", True, "Failed"];
  r = word[x = iTKVCore["Build", Sequence @@ o]];
  While[r === "Busy" && wait && n < $iTKVBusyTries, n++; Pause[$iTKVBusyPause]; r = word[x = iTKVCore["Build", Sequence @@ o]]];
  If[MemberQ[{"OK", "Partial", "MemoryOnly"}, r], lex = word[iTKVCore["LexicalBuild", "Tier" -> All]]];
  (* 子のメモリにだけ作ったものは、子と一緒に消える *)
  <|"Status" -> r, "Lexical" -> lex, "Incomplete" -> (AssociationQ[x] && TrueQ[Lookup[x, "Incomplete", False]]),
    "Failed" -> Count[{MemberQ[If[wait, {"OK", "Partial"}, {"OK", "Partial", "MemoryOnly"}], r], MemberQ[{"OK", "Skipped"}, lex]}, False],
    "Batch" -> <|"Processed" -> 0, "RemainingPending" -> 0|>|>];

iTKVJobRunningQ[] := AssociationQ[$iTKVJob] && ! TrueQ[$iTKVJob["Ended"]] && AbsoluteTime[] - $iTKVJob["StartedAt"] < $iTKVJobSeconds + 60;
(* 仕事の終わり。claudecode の tick の中で走るので、印を変え、「始めた」の 1 行を消して、描き直しを頼むだけにする (core も FE も呼ばない) *)
iTKVJobEnded[token_] := If[AssociationQ[$iTKVJob] && $iTKVJob["Token"] === token, $iTKVJob = Join[$iTKVJob, <|"Ended" -> True, "EndedAt" -> AbsoluteTime[]|>];
  With[{t = iTKVBuildMessage[<|"Status" -> "Submitted"|>]}, $iTKVStore = Map[If[Lookup[#, "Note", ""] === t, Append[#, "Note" -> ""], #] &, $iTKVStore]]; iTKVRedraw[]];
(* 終わった後、まだ [更新] していないか (s = View の状態) *)
iTKVJobNewsQ[s_] := ! iTKVJobRunningQ[] && AssociationQ[$iTKVJob] && NumericQ[Lookup[$iTKVJob, "EndedAt", None]] && (s["At"] === None || $iTKVJob["EndedAt"] > s["At"]);
iTKVGeneration[st_] := If[AssociationQ[st], Lookup[st, "Generation", Missing["NotShown"]], Missing["NotShown"]];
(* → "None" | "Running" | "Overdue" (終わりの知らせが来ない) | "Done" | "NotLanded" (終わったが the KG は変わっていない) *)
iTKVJobState[st_] := Which[
  ! AssociationQ[$iTKVJob], "None",
  iTKVJobRunningQ[], "Running",
  ! TrueQ[$iTKVJob["Ended"]], "Overdue",
  IntegerQ[iTKVGeneration[st]] && iTKVGeneration[st] === $iTKVJob["Generation"], "NotLanded",
  True, "Done"];

$iTKVBuildOptions = {"Adapters" -> All, "Slow" -> False, "Force" -> False};
SourceVaultTheKGBuildAsync[opts___] := Module[{o = iTKVOpts[$iTKVBuildOptions, {opts}], gate = iTKVGate["Owner"], token, sub, no},
  no[why_, more_ : <||>] := Join[<|"Status" -> "Unavailable", "Reason" -> why|>, more];
  If[! AssociationQ[o], Return[o]];
  (* 値は子のプロセスで所有者として評価される式に入る。決まった形の値だけを通す *)
  If[! MatchQ[o["Adapters"], All | None | {___String}], Return[iTKVBadArg["Adapters"]]];
  If[! BooleanQ[o["Slow"]] || ! BooleanQ[o["Force"]], Return[iTKVBadArg["Slow, Force"]]];
  If[gate =!= None, Return[gate]];
  If[! iTKVCoreQ["Build"], Return[no["CoreUnavailable"]]];
  If[iTKVJobRunningQ[], Return[<|"Status" -> "Busy", "Reason" -> "BuildRunning", "JobID" -> $iTKVJob["JobID"], "StartedAt" -> $iTKVJob["StartedAt"]|>]];
  If[! iTKVDef[ClaudeCode`ClaudeSubmitMailJob], Return[no["JobFunctionNotLoaded"]]];
  token = CreateUUID["thekg-"];
  sub = With[{r = Normal[o], t = token},
    Quiet[ClaudeCode`ClaudeSubmitMailJob[HoldComplete[SourceVault`TheKGViewPrivate`iTKVBuildSteps[r, True]],
      "Notebook" -> None, "Label" -> "the KG の構築", "OnDone" -> HoldComplete[SourceVault`TheKGViewPrivate`iTKVJobEnded[t]], "DeadlineSeconds" -> $iTKVJobSeconds]]];
  Which[
    ! AssociationQ[sub], no["SubmitFailed"],
    StringQ[Lookup[sub, "Error", None]], no[sub["Error"]],
    ! TrueQ[Lookup[sub, "Submitted", False]], no["NotSubmitted"],
    (* メールの仕事と合わせて同時に 1 本。ほかの仕事が動いている *)
    TrueQ[Lookup[sub, "AlreadyRunning", False]], no["AlreadyRunning"],
    True,
      $iTKVJob = <|"Token" -> token, "JobID" -> Lookup[sub, "JobID", Missing["NoJobID"]], "StartedAt" -> AbsoluteTime[], "Generation" -> iTKVGeneration[iTKVCore["Status"]], "Ended" -> False|>;
      iTKVRedraw[];
      <|"Status" -> "Submitted", "JobID" -> $iTKVJob["JobID"]|>]];

$iTKVBuildReason = <|"AlreadyRunning" -> "ほかの別プロセスの仕事 (メールの取得か要約) が動いている。終わってからもう一度始める",
  "NoSeat" -> "ライセンスの席が空いていない", "JobFunctionNotLoaded" -> "claudecode が読み込まれていない", "StartProcessFailed" -> "別のプロセスを起動できなかった",
  "CoreUnavailable" -> "the KG の core が読み込まれていない", "BuildRunning" -> "前に始めた構築がまだ動いている"|>;
(* BuildAsync の返り値を 1 行で *)
iTKVBuildMessage[r_] := Which[
  ! AssociationQ[r], "構築を始められなかった",
  r["Status"] === "Submitted", "別のプロセスで構築を始めた。その間も作業できる",
  r["Status"] === "Refused", "この操作は所有者だけが行える",
  True, "構築を始められない: " <> Lookup[$iTKVBuildReason, Lookup[r, "Reason", ""], iTKVStr[Lookup[r, "Reason", ""]]]];

(* ================================================================
   7. 状態の表 (仕様 16.4 の (1)・(7)、10.2)
   ================================================================ *)

$iTKVAdapterName = <|"kg" -> "スライドの知識グラフ", "slideproject" -> "スライドのノート", "registries" -> "翻訳ノート・計算ノート・発表", "sources" -> "論文・資料",
  "onwork" -> "作業ノート", "mail" -> "メール", "oops" -> "OOPS アーカイブ"|>;
$iTKVStatusName = <|"OK" -> "読めた", "Partial" -> "一部だけ", "Stale" -> "前に読んだもの", "Unavailable" -> "読めない", "NotRead" -> "まだ読んでいない"|>;
$iTKVReasonName = <|"ModuleNotLoaded" -> "モジュールが読み込まれていない", "NoData" -> "データが無い", "NoIndex" -> "索引が無い", "NotLoaded" -> "このカーネルに読み込まれていない",
  "Offline" -> "つながっていない", "SlowSkipped" -> "時間のかかる分は飛ばした (\"Slow\" -> True で読む)", "Locked" -> "鍵が無くて読まなかった", "Refused" -> "断られた", "Error" -> "読むときに失敗した",
  "WriteFailed" -> "書き込みが途中で失敗した"|>;
iTKVAdapterLabel[a_] := Lookup[$iTKVAdapterName, a, iTKVStr[a]];
(* 状態と理由が同じ語のことがある (core は理由が無いと状態を写す) *)
iTKVUnreadText[u_] := With[{s = iTKVStr[Lookup[u, "Status", ""]], r = iTKVStr[Lookup[u, "Reason", ""]]},
  Lookup[$iTKVStatusName, s, s] <> If[r === "" || r === s, "", ": " <> Lookup[$iTKVReasonName, r, r]]];

iTKVCustomAdapters[ads_] := With[{b = SourceVault`TheKGPrivate`$iTKGBuiltinAdapters}, If[ListQ[ads] && ListQ[b], Complement[#["Adapter"] & /@ ads, b], {}]];
iTKVCustomGenerators[] := With[{g = SourceVault`TheKGEnginePrivate`$iTKEGenerators, b = SourceVault`TheKGEnginePrivate`$iTKEOwnGenerators},
  If[AssociationQ[g] && AssociationQ[b], Complement[Keys[g], Keys[b]], {}]];

(* 書きかけの印の 1 行。もう一度構築して消えるのは、次に読める出どころのものだけ。書き込みの失敗の印 (WriteFailed) がもう無いのに残っているときは、
   読めない出どころが原因なので、それを言う (同じ構築を何度しても消えない) *)
iTKVIncompleteText[unread_List] := With[{s = Select[unread, MemberQ[{"Stale", "Unavailable"}, Lookup[#, "Status", ""]] &]},
  If[s === {} || MemberQ[Lookup[#, "Reason", ""] & /@ s, "WriteFailed"], "構築が書き込みの途中か、途中で終わっている。動いている構築が無ければ、もう一度構築する",
    "前に途中で終わった構築の後、まだ読み直せていない出どころがある: " <> StringJoin["『" <> iTKVAdapterLabel[#["Adapter"]] <> "』" & /@ s] <> "。それを読み直すまで残る (いまのまま構築しても消えない)。その間、所有者の直接の評価のほかには「構築されていない」と答える" <>
      If[AnyTrue[s, #["Adapter"] === "oops" && Lookup[#, "Reason", ""] === "NotLoaded" &], "。OOPS は、アーカイブを読み込んでから補助 View の [更新] を押すと、[OOPS を集める] が出る", ""]]];

(* core の Status の戻り値 → {<|"Key", "Level" -> "OK" | "Warn" | "Info", "Label", "Text"|>…}。補助 View の見出しも同じ行を使う *)
iTKVStatusRows[st_, custom_List : {}, gens_List : {}, job_String : "None"] := Module[{row, built, unread, tiers, lex},
  row[k_, l_, label_, text_] := <|"Key" -> k, "Level" -> l, "Label" -> label, "Text" -> text|>;
  If[! AssociationQ[st] || ! KeyExistsQ[st, "Built"], Return[{row["Core", "Warn", "the KG", "core が使えない (SourceVault_thekg.wl が読み込まれていないか、失敗を返した)"]}]];
  built = TrueQ[st["Built"]]; unread = Select[Replace[Lookup[st, "Unread", {}], Except[_List] -> {}], AssociationQ];
  tiers = Replace[Lookup[st, "Tiers", <||>], Except[_Association] -> <||>]; lex = Replace[Lookup[st, "Lexical", <||>], Except[_Association] -> <||>];
  DeleteCases[{
    If[TrueQ[Lookup[st, "Incomplete", False]], row["Incomplete", "Warn", "書きかけ", iTKVIncompleteText[unread]], None],
    If[built, With[{t = iTKVFromUTC[st["BuiltAtUTC"]]}, row["Built", "OK", "構築", iTKVWhen[t] <> If[t === None, "", " (" <> iTKVAgo[t] <> ")"]]],
      If[Lookup[st, "LocalRoot", None] === Missing["NotVisible"], row["Visible", "Warn", "見えない", "このカーネルからは the KG の置き場が見えない"],
      row["Built", "Warn", "未構築", "まだ構築されていない。SourceVaultTheKGBuildAsync[] で始める"]]],
    If[built, row["Size", "Info", "大きさ", StringRiffle[KeyValueMap[Lookup[$iTKVTierName, #1, #1] <> ": もの " <> ToString[Lookup[#2, "N", "?"]] <> "・集合 " <> ToString[Lookup[#2, "M", "?"]] &, tiers], " / "]], None],
    If[TrueQ[Lookup[st, "LogNewer", False]], row["LogNewer", "Warn", "古い", "足した関係がまだ一覧に入っていない。SourceVaultTheKGBuild[\"Adapters\" -> None] で入る (数秒)"], None],
    With[{s = Select[unread, Lookup[#, "Status", ""] === "Stale" &]}, If[s === {}, None, row["Stale", "Warn", "古い出どころ", StringRiffle[iTKVAdapterLabel[#["Adapter"]] & /@ s, "、"] <> " は、前に読んだものを使っている"]]],
    If[unread === {}, If[built, row["Unread", "OK", "出どころ", "全部読めている"], None],
      row["Unread", "Warn", "読めていない出どころ", StringRiffle[(iTKVAdapterLabel[#["Adapter"]] <> " (" <> iTKVUnreadText[#] <> ")") & /@ unread, "\n"]]],
    If[! built || lex === <||>, None, With[{none = Keys[Select[lex, ! TrueQ[#] &]]}, If[none === {}, row["Lexical", "OK", "語彙索引", "ある"],
      row["Lexical", "Warn", "語彙索引", "段 " <> StringRiffle[none, "・"] <> " に無い (語での検索が使えないか遅い)。SourceVaultTheKGLexicalBuild[\"Tier\" -> All] で作る"]]]],
    Switch[job,
      "Running", row["Job", "Info", "別プロセスの構築", "動いている (" <> iTKVWhen[$iTKVJob["StartedAt"]] <> " に開始)"],
      "Overdue", row["Job", "Warn", "別プロセスの構築", "終わりの知らせが来ていない"],
      "NotLanded", row["Job", "Warn", "別プロセスの構築", "終わったが、the KG は新しくなっていない (失敗したか、ほかの構築とぶつかった)"],
      "Done", row["Job", "OK", "別プロセスの構築", "終わった"], _, None],
    If[custom === {}, None, row["CustomAdapters", "Info", "後から登録した adapter", StringRiffle[custom, "、"]]],
    If[gens === {}, None, row["CustomGenerators", "Info", "後から登録した生成器", StringRiffle[gens, "、"]]]}, None]];

iTKVLevelMark[l_] := Style["●", 10, Switch[l, "OK", $iTKVOk, "Warn", $iTKVWarn, _, GrayLevel[0.6]]];
iTKVAdapterTable[ads_List] := Grid[Prepend[
    Map[{iTKVAdapterLabel[#["Adapter"]], iTKVUnreadText[#], iTKVWhen[iTKVFromUTC[Lookup[#, "ReadAtUTC", ""]]],
      With[{s = Lookup[#, "Seconds", None]}, If[NumericQ[s], ToString[NumberForm[N[s], {8, 1}]] <> " 秒", "-"]]} &, ads],
    Style[#, Bold, $iTKVGray] & /@ {"出どころ", "状態", "読んだ時刻", "かかった時間"}],
  Alignment -> {Left, Center}, Spacings -> {1.5, 0.6}, Dividers -> {None, {2 -> GrayLevel[0.8]}}, BaseStyle -> {FontSize -> 11}];

(* 構築の仕事と、登録した生成器は core の口を通らずに読むので、所有者の直接の評価でない主体には出さない *)
SourceVaultTheKGStatusView[] := Module[{st = iTKVCore["Status"], ads = iTKVCore["Adapters"], direct = iTKVGate["Direct"] === None, rows},
  ads = Select[Replace[ads, Except[_List] -> {}], AssociationQ];
  rows = iTKVStatusRows[st, iTKVCustomAdapters[ads], If[direct, iTKVCustomGenerators[], {}], If[direct, iTKVJobState[st], "None"]];
  Column[{
    Style["the KG (統合知識グラフ) の状態", Bold, 14],
    Grid[{iTKVLevelMark[#["Level"]], Style[#["Label"], Bold, 11], Pane[Style[#["Text"], 11, LineBreakWithin -> Automatic], 520]} & /@ rows, Alignment -> {Left, Top}, Spacings -> {1, 0.7}],
    If[ads === {}, Nothing, iTKVAdapterTable[ads]]}, Spacings -> 1.2]];
SourceVaultTheKGStatusView[___] := iTKVBadArg["no argument"];

(* ================================================================
   8. 補助 View の本体 (仕様 16.2〜16.5)
   窓の殻 (iTKVShell) は検索欄と Dynamic 1 個だけ。Dynamic は iTKVBody (状態 → 式) を呼ぶだけで、計算は全部 iTKVRun の中で行う。
   検索欄を Dynamic の外に置くのは、時間切れなどの描き直しで入力の途中の欄が作り直されないようにするため。
   ================================================================ *)

$iTKVWidth = 440;
$iTKVRowMax = 60;           (* 1 枚に描く行の上限 *)
$iTKVSetMax = 8;
$iTKVRepeat = 0.3;          (* 同じ操作が、終わってからこの秒数の内にまた来たら捨てる (連打で並んだ分) *)
$iTKVUndoSeconds = 8;
$iTKVFixSeconds = 20;

(* ---------------- 文字 ---------------- *)
(* メールの件名などに入りうる「文字列の中の箱」(\!\(…\) の印) を外す。外さないと、表示しただけで中の式が FE で動きうる *)
iTKVBare[s_] := StringReplace[iTKVStr[s], RegularExpression["[\\x{F7C0}-\\x{F7CF}]"] -> ""];
iTKVPlain[s_] := iTKVBare[iTKVOneLine[s]];
iTKVShort[s_, n_Integer] := iTKVClip[iTKVPlain[s], n];
(* 時差つきの時刻 (…Z、+09:00 など) は、カーネルの時間帯の日にする。core の 2 つの関数が無ければ、書いてある日のまま *)
iTKVClock[s_] := If[StringMatchQ[s, RegularExpression[".*(Z|[+-]\\d{2}:?\\d{2})"]] && iTKVDef[SourceVault`TheKGPrivate`iTKGTime] && iTKVDef[SourceVault`TheKGPrivate`iTKGIso],
  With[{t = SourceVault`TheKGPrivate`iTKGTime[s]}, If[TrueQ[t > 0], SourceVault`TheKGPrivate`iTKGIso[t], s]], s];
iTKVDay[d_] := With[{s = iTKVClock[iTKVStr[d]]}, If[StringMatchQ[s, RegularExpression["\\d{4}-\\d{2}-\\d{2}.*"]], StringTake[s, 10], ""]];
(* 折り返す文は TextData のセルで組む。Style の文字列 (BoxData) だと、FE は日本語の途中で折らず、空白の所で早く折る。
   parts = 文字列か {文字列, 書式…} の並び。書式は Style と同じ書き方 (大きさ・Bold・色・規則)。箱の印はここで必ず外す (改行は残す) *)
iTKVFontOpt[x_] := Which[NumericQ[x], FontSize -> x, x === Bold, FontWeight -> Bold, ColorQ[x], FontColor -> x, True, x];
iTKVText[parts_List, style___] := RawBoxes[Cell[TextData[Map[If[ListQ[#], StyleBox[iTKVBare[First[#]], Sequence @@ (iTKVFontOpt /@ Rest[#])], iTKVBare[#]] &, parts]], Sequence @@ (iTKVFontOpt /@ {style})]];
iTKVText[s_, style___] := iTKVText[{s}, style];
(* 題の後ろに付ける PL の印 (iTKVPLMark と同じ見え方) → iTKVText の部分の並び *)
iTKVPLParts[pl_] := If[iTKVPL[pl] >= 0.5, {" ", {"PL " <> iTKVPLText[pl], 9, Bold, $iTKVRed}}, {}];
iTKVLayerParts[layer_] := If[MemberQ[{"D", "O"}, layer], {{" " <> layer, 9, $iTKVGray}}, {}];
iTKVGrayText[s_, size_ : 10] := iTKVText[s, size, $iTKVGray];
iTKVPara[s_, w_ : $iTKVWidth, more___] := Pane[iTKVText[s, 11, more], w];
iTKVHeadText[s_] := Style[s, 12, Bold, RGBColor[0.2, 0.3, 0.45]];

$iTKVClassName = <|"Slide" -> "スライド", "Paper" -> "論文・資料", "Notebook" -> "作業ノート・計算ノート", "Mail" -> "メール", "Discussion" -> "議論", "Set" -> "集合"|>;
$iTKVTypeName = <|"Graph" -> "知識グラフ", "Subgraph" -> "部分グラフ", "Section" -> "節", "Project" -> "プロジェクト", "Thread" -> "議論", "Topic" -> "主題", "Series" -> "系列",
  "Business" -> "業務", "Collection" -> "集合", "Session" -> "作業の時間帯", "Cites" -> "引用", "SameConcept" -> "同じ概念", "DiscussedIn" -> "議論された", "Derives" -> "もとになった",
  "Contains" -> "含む", "Prerequisite" -> "前提", "RelatedTo" -> "関連", "Supports" -> "支える", "Explains" -> "説明する", "LeadsTo" -> "次へ", "Motivates" -> "動機", "Contrasts" -> "対比", "Precedes" -> "先立つ"|>;
iTKVTypeLabel[t_] := Lookup[$iTKVTypeName, t, iTKVPlain[t]];
(* 行のものの種類 (R15-2)。区分の分からないノートは「ノート」とだけ言う (集合の要素には区分が無い)。表に無い種類は出さない *)
$iTKVKindName = <|"Deck" -> "発表", "ComputeNotebook" -> "計算ノート", "PaperNotebook" -> "翻訳ノート", "KGNode" -> "知識グラフの点", "KGBackground" -> "背景の点",
  "Source" -> "資料", "EagleItem" -> "Eagle の資料", "Mail" -> "メール", "OOPSMail" -> "OOPS のメール"|>;
iTKVKindLabel[r_] := With[{k = Lookup[r, "Kind", ""]}, If[k === "Notebook", Switch[Lookup[r, "Class", None], "Slide", "スライドのノート", _String, "作業ノート", _, "ノート"], Lookup[$iTKVKindName, k, Lookup[$iTKVTypeName, k, ""]]]];
(* 要素の役割。表に無いものは出さない *)
$iTKVRoleName = <|"root" -> "根", "member" -> "要素", "part" -> "部分", "first" -> "はじまり", "from" -> "元", "to" -> "先", "citing" -> "引用する側", "cited" -> "引用される側", "subject" -> "話題", "discussion" -> "議論"|>;
$iTKVTierName = <|"c" -> "出せる段 (c)", "l" -> "手元の段 (l)"|>;

(* ---------------- 状態 ----------------
   "Kind" "Assist" | "Where"、"Opts"、"Tier"、"Query" (確定した語)、"Draft" (入力の途中)、"Busy"、"Focus" (パスを含む。描かない)、"FrontNb" ("Focus" を観測したときの手前のノート)、"Window"、"Note"、"Undo"・"Fix" (時間切れ付き)、"Expr"
   と、下の $iTKVNoContent のキー (1 回の更新の結果)。"FrontWhy" は手前のノートが the KG に無い理由のうち、窓の属性だけで分かるもの ("Unsaved" | "Outside" | None)。
   "Card" は一覧の代わりに出すカード (iTKVCardRead) | None、"CardTrail" はたどってきたカードの Id の列 (最後がいまのカード)、"CardAt" はその Id → 要素の何件目からを見ていたか。
   "FrontName" は見出しに出してよい窓の名前 (iTKVFrontName。保存した窓と、誰かが題を付けた窓の題は入らない) | "" *)
$iTKVNoContent = <|"Phase" -> "NotRead", "Reason" -> "", "At" -> None, "Checks" -> {}, "Unread" -> {}, "Hits" -> {}, "Linked" -> {}, "Suggested" -> {}, "Sections" -> {}, "Sets" -> {},
  "Cut" -> 0, "Truncated" -> False, "NoIndex" -> False, "Named" -> False, "HasSeeds" -> False, "BuildHere" -> False, "HasOOPS" -> False, "FrontId" -> None, "FrontWhy" -> None, "FrontName" -> "", "FrontIds" -> {}, "FrontTitle" -> "", "FrontPL" -> 0., "PL" -> 0.,
  "Card" -> None, "CardTrail" -> {}, "CardAt" -> <||>|>;
$iTKVNoWhere = <|"Where" -> None, "WhereFocus" -> None, "WhereOpen" -> False, "Exclude" -> {}, "Fix" -> None|>;
(* チャットの下書き・待ちの印・最後の問答。"ChatLevel" (対話で使った PL の最大) は、入口でだけ 0 に戻す *)
$iTKVNoChat = <|"ChatDraft" -> "", "ChatWait" -> None, "Chat" -> None|>;
$iTKVAssistOptions = {"Query" -> "", "Tier" -> "l", "Classes" -> All, "PerClass" -> {6, 5}, "LinkMode" -> "Template", "Window" -> "Palette"};
iTKVBlank[kind_String, o_] := Join[<|"Kind" -> kind, "Opts" -> KeyTake[o, {"Classes", "PerClass", "LinkMode"}], "Tier" -> o["Tier"], "Query" -> StringTrim[Lookup[o, "Query", ""]], "Draft" -> Lookup[o, "Query", ""],
  "Busy" -> False, "Focus" -> None, "FrontNb" -> None, "Window" -> None, "Note" -> "", "Undo" -> None, "Expr" -> None|>, $iTKVNoContent, $iTKVNoWhere, $iTKVNoChat, <|"ChatLevel" -> 0.|>];
iTKVOkQ[s_] := AssociationQ[s] && KeyExistsQ[s, "Opts"] && KeyExistsQ[s, "Phase"];
iTKVKindOf[vid_] := If[StringStartsQ[vid, "Where-"], "Where", "Assist"];

(* 状態が消えた窓の、作り直しの状態。段は、窓が人に見えているかもしれないので低い側の "c" にする (現在地の帯は viewId から元の段が分かる)。
   設定は窓の印から戻す。viewId は設定のハッシュなので、合わない印は使わない *)
iTKVRestored[vid_] := Module[{o = Association[$iTKVAssistOptions], nb = None, saved = None, keys = {"Classes", "PerClass", "LinkMode"}},
  If[iTKVKindOf[vid] === "Where", Return[iTKVBlank["Where", Append[o, "Tier" -> If[vid === iTKVViewId["Where", <|"Tier" -> "l"|>], "l", "c"]]]]];
  If[! TrueQ[iTKVFE["Talking"]] && TrueQ[iTKVFE["Ready"]], nb = iTKVFindWindow[vid]];
  If[nb =!= None, saved = iTKVAssoc[Lookup[Replace[iTKVAssoc[iTKVField[iTKVReadWindow[nb], "TheKG"]], None -> <||>], "Opts", None]]];
  If[AssociationQ[saved] && AnyTrue[{"Palette", "Document"}, vid === iTKVViewId["Assist", Append[KeyTake[saved, keys], "Window" -> #]] &], o = Join[o, KeyTake[saved, keys]]];
  Append[iTKVBlank["Assist", Append[o, "Tier" -> "c"]], "Window" -> nb]];

(* ---------------- 操作 1 回の枠 (Queued のボタンか、関数の主評価の中) ----------------
   work が "KeepWindow" を返したら、入力先を作業ノートへ戻さない ([開く] で出た窓を隠さないため。このときは自分のパレットを手放すだけ = iTKVLetGo。
   断った語を知らせる検索も "KeepWindow" を返すが、入力先を欄に残すので手放さない)。ノートを返したら、そのノートへ戻す (式を挿した先)。
   始める時と終わりで下書きが違えば (操作の間に欄へ打っていた)、戻すことも手放すこともしない (打っている人からキーを取らない)。work は "Draft" を書かないこと ("ChatDraft" は段の切り替えだけが空にする)。
   入口の関数 ("Entry") の終わりでは、ノートを選び直すだけで、パレットを手放さない。
   途中で止まったとき (Throw・中止) は、新しい語に前の結果が付いて見えないように、中身と現在地を消して「失敗した」にする。
   所有者の直接の評価 (押したボタンか、入口の関数) でなければ何もしない: ボタンの中身は、提案コードが式から取り出して評価できる (承認ヘッドの登録を通らない) *)
$iTKVDrafts = {"Draft", "ChatDraft"};
SetAttributes[iTKVRun, HoldRest];
iTKVRun[vid_String, what_, work_] := Module[{w = what, last = Lookup[$iTKVRunning, vid, None], r = $iTKVStopped, draft},
  If[iTKVGate["Direct"] =!= None, Return[Missing["Refused"]]];
  If[AssociationQ[last] && (last["EndedAt"] === None || (last["What"] === w && AbsoluteTime[] - last["EndedAt"] < $iTKVRepeat)), Return[Missing["Repeated"]]];
  If[Lookup[$iTKVMissed, vid, None] === "Told", KeyDropFrom[$iTKVMissed, vid]]; iTKVRestoreField[];
  If[! iTKVOkQ[iTKVGet[vid]], iTKVPut[vid, Join[iTKVRestored[vid], KeyTake[Replace[iTKVGet[vid], None -> <||>], $iTKVDrafts]]]; $iTKVField++];
  draft = Join[<|"Draft" -> "", "ChatDraft" -> ""|>, KeyTake[iTKVGet[vid], $iTKVDrafts]];
  WithCleanup[
    $iTKVRunning[vid] = <|"What" -> w, "EndedAt" -> None|>; iTKVPut[vid, <|"Busy" -> True, "Note" -> ""|>]; iTKVRedraw[],
    r = iTKVCaught[work, $iTKVStopped],
    If[r === $iTKVStopped, iTKVPut[vid, Join[$iTKVNoContent, $iTKVNoWhere, <|"Phase" -> "Failed", "Reason" -> "Throw"|>]]; r = $Failed];
    $iTKVRunning[vid] = <|"What" -> w, "EndedAt" -> AbsoluteTime[]|>; iTKVPut[vid, <|"Busy" -> False|>]; iTKVRedraw[]];
  (* 途中で状態が消えていたら (欄の鍵が無い)、違わないと数える *)
  Which[Join[draft, KeyTake[Replace[iTKVGet[vid], None -> <||>], $iTKVDrafts]] =!= draft, Null,
    r =!= "KeepWindow", iTKVSelectFront[r, First[w] =!= "Entry"], First[w] === "Open", iTKVLetGo[vid]];
  iTKVSweep[vid];
  r];

(* 時間切れ付きの表示 ("Undo"・"Fix")。描く側も時刻を見るので、消す合図が遅れても古いものは出ない。
   時限の処理は状態と合図だけを変える (core も FE も呼ばない。FE へ書いている途中なら出直す) *)
iTKVLaterTask[secs_, HoldComplete[x_]] := Quiet[SessionSubmit[ScheduledTask[x, {secs}]]];
$iTKVLater = iTKVLaterTask;
iTKVTimed[vid_, key_String, a_Association, secs_] := With[{token = CreateUUID[]},
  iTKVPut[vid, <|key -> Join[a, <|"Token" -> token, "Until" -> AbsoluteTime[] + secs|>]|>];
  $iTKVLater[secs + 0.2, HoldComplete[iTKVExpire[vid, key, token]]];];
iTKVExpire[vid_, key_, token_] := If[TrueQ[iTKVFE["Talking"]], $iTKVLater[0.5, HoldComplete[iTKVExpire[vid, key, token]]],
  With[{x = Lookup[Replace[iTKVGet[vid], None -> <||>], key, None]}, If[AssociationQ[x] && x["Token"] === token, iTKVPut[vid, <|key -> None|>]; iTKVRedraw[]]]];
iTKVLiveQ[x_, grace_ : 0] := AssociationQ[x] && AbsoluteTime[] < x["Until"] + grace;

(* ---------------- 更新の流れ (仕様 16.3) ---------------- *)
$iTKVBuiltWords = {"OK", "Partial", "MemoryOnly"};
$iTKVObserveText = <|"NoFrontEnd" -> "フロントエンドが無い", "Busy" -> "フロントエンドが書き込みの途中", "NoNotebook" -> "作業ノートが開いていない", "Refused" -> "所有者が直接操作したときだけ読める"|>;
(* → {焦点 | None, 1 行, その焦点の手前のノート | None}。読めなければ前の焦点と、そのときのノートを使う *)
iTKVObserveOr[prior_, nb_] := With[{f = iTKVObserve[]}, If[AssociationQ[f] && f["Status"] === "OK", {f, "", $iTKVLatch},
  With[{why = Lookup[$iTKVObserveText, If[AssociationQ[f], f["Status"], ""], "窓を読めなかった"]}, {prior, why <> If[prior === None, "。", "。前に読んだ窓を使った。"], nb}]]];
(* 見出しに出す注意。読めていない出どころは一番下の区画に出す *)
iTKVChecks[st_] := If[! AssociationQ[st], {}, Select[iTKVStatusRows[st, {}, {}, iTKVJobState[st]], #["Level"] === "Warn" && ! MemberQ[{"Built", "Visible", "Unread"}, #["Key"]] &]];
(* 語彙索引がファイルはあるのに使えない (足した関係で the KG の語が変わり、大きくてその場では作れない)。core の Status はファイルの有無しか見ないので、
   語で引いてみる (core の中のメモリに残る)。小さければ core がその場で作るので、引かない *)
iTKVNoLexQ[st_, t_, b_] := Lookup[b, "Reason", ""] === "NoLexicalIndex" || With[{x = Replace[Lookup[Lookup[st, "Tiers", <||>], t, <||>], Except[_Association] -> <||>], max = SourceVault`$SourceVaultTheKGLexicalInlineMax},
  NumericQ[max] && TrueQ[Total[Cases[Lookup[x, {"N", "M"}, 0], _Integer]] > max] && With[{r = iTKVCore["LexicalRank", "x", "Tier" -> t, "Limit" -> 1]}, AssociationQ[r] && Lookup[r, "Status", ""] === "NoLexicalIndex"]];
iTKVLexCheck[checks_List, gone_] := If[! gone, checks, Append[DeleteCases[checks, a_ /; a["Key"] === "Lexical"],
  <|"Key" -> "Lexical", "Level" -> "Warn", "Label" -> "語彙索引", "Text" -> "無いか古い (語での検索が使えない)。[構築] で作り直す"|>]];
(* このカーネルに OOPS のアーカイブが読み込まれているか (別プロセスの構築からは見えない) *)
iTKVHasOOPSQ[] := iTKVDef[SourceVault`TheKGAdaptersPrivate`iTKAOOPSState] && AssociationQ[SourceVault`TheKGAdaptersPrivate`iTKAOOPSState[]];
iTKVUnreadOf[st_] := If[AssociationQ[st], Select[Replace[Lookup[st, "Unread", {}], Except[_List] -> {}], AssociationQ], {}];
iTKVReasonOf[x_] := Which[MissingQ[x] && Length[x] > 0, iTKVStr[First[x]], Head[x] === Failure, iTKVStr[First[x]], AssociationQ[x], iTKVStr[Lookup[x, "Reason", Lookup[x, "Status", ""]]], True, "BadAnswer"];

(* 手前の種 (その段で見えるものだけ) *)
iTKVFrontSeeds[sd_] := Module[{g = If[AssociationQ[sd], Select[Replace[Lookup[sd, "Groups", {}], Except[_List] -> {}], #["Role"] === "Front" && #["Basis"] === "Deterministic" &], {}]}, If[g === {}, {}, g[[1]]["Seeds"]]];
(* 作業ノートとして the KG に入るのは $onWork の下の .nb だけ (adapters の onwork が使う NBOnWorkTasks の走査の範囲)。その場所 | None (分からない) *)
iTKVWorkRoot[] := If[iTKVDef[SourceVault`TheKGPrivate`iTKGDefaultRoots], Replace[Lookup[SourceVault`TheKGPrivate`iTKGDefaultRoots[], "$onWork", None], Except[_String] -> None], None];
(* 焦点 f の手前のノートが the KG に入らない理由 → "Unsaved" | "Outside" | None (分からない・当てはまらない)。root = $onWork の場所 | None。
   純関数で、FE も the KG の一覧も読まない。「下にある」の判定は、ノードの Id を作る core の関数にそのまま任せる *)
iTKVFrontWhy[f_, root_] := With[{r = If[AssociationQ[f] && AssociationQ[Lookup[f, "Front", None]], Lookup[f["Front"], "Ref", None], None]}, Which[
  r === Missing["Unsaved"], "Unsaved",
  AssociationQ[r] && Lookup[r, "Scheme", None] === "Path" && StringQ[root] && root =!= "" && iTKVDef[SourceVault`TheKGPrivate`iTKGPathKey] &&
    SourceVault`TheKGPrivate`iTKGPathKey[Lookup[r, "Value", None], <|"$onWork" -> root|>] === Missing["OutsideRoot"], "Outside",
  True, None]];
(* 焦点 f の手前の窓の、見出しに出してよい名前 | ""。出すのは、未保存で、題を誰も付けていない窓の、FE が付けた題 (名称未定義-3 の形で、中身を何も表さない) だけ。
   保存した窓の題 (ファイル名) と、誰かが付けた題は、段 c に出せないものの名前でありうるので出さない。保存先を読めなかった窓のファイル名が混ざらないように、題の形も見る。純関数 *)
$iTKVAutoNameForm = RegularExpression["[^./\\\\:]+-\\d+"];
iTKVFrontName[f_] := With[{t = If[iTKVFrontWhy[f, None] === "Unsaved" && TrueQ[Lookup[f, "AutoTitle", False]], iTKVOneLine[Lookup[f["Front"], "Title", ""]], ""]}, If[StringMatchQ[t, $iTKVAutoNameForm], t, ""]];
(* 手前の種のうちの 1 つ。[隠す] と [リンクを足す] に使う *)
iTKVFrontId[seeds_List] := If[seeds === {}, None, First[MaximalBy[seeds, #["W"] &]]["Id"]];
(* その段での題と PL。窓の題をそのまま出すと、段 c の表示に段 l のものの題が出る *)
iTKVLabelOf[None, _] := {"", 0.};
iTKVLabelOf[id_, tier_] := Module[{r = iTKVCore["Node", id, "Tier" -> tier]},
  If[! AssociationQ[r], r = iTKVCore["Edge", id, "Tier" -> tier, "MemberLimit" -> 1]];
  If[AssociationQ[r], {iTKVStr[Lookup[r, "Label", ""]], iTKVPL[Lookup[r, "PrivacyLevel", 1.]]}, {"", 0.}]];

$iTKVRowKeys = {"Kind", "Class", "Id", "Title", "Date", "PrivacyLevel", "Layer", "Basis", "Score", "Via", "SeedBasis", "Direct", "Why", "CandidateKey", "CandidateType", "Members"};
(* 段 c には 0.5 以上の行を置かない。core も落としているが、段の表示を間違えないためにここでも見る *)
iTKVRowsOf[b_, key_, tier_] := With[{r = Select[Replace[Lookup[b, key, {}], Except[_List] -> {}], AssociationQ[#] && StringQ[Lookup[#, "Id", None]] &]},
  KeyTake[#, $iTKVRowKeys] & /@ If[tier === "c", Select[r, iTKVPL[Lookup[#, "PrivacyLevel", 1.]] < 0.5 &], r]];
(* 上から順に、全部で max 行まで → {切った列…, 落とした数} *)
iTKVCut[lists_List, max_Integer] := Module[{left = max, out},
  out = Map[With[{t = Take[#, UpTo[left]]}, left -= Length[t]; t] &, lists]; {out, Total[Length /@ lists] - Total[Length /@ out]}];

iTKVFail[vid_, phase_String, why_String, st_, note_String : ""] := (iTKVPut[vid, Join[$iTKVNoContent, $iTKVNoWhere, <|"Phase" -> phase, "Reason" -> why, "Checks" -> iTKVChecks[st], "Unread" -> iTKVUnreadOf[st], "At" -> AbsoluteTime[], "Note" -> note|>]]; phase);

(* 観測から後は 1 回だけ (given = もう観測してある焦点) *)
iTKVUpdateNow[vid_, given_ : None] := Module[{s = iTKVGet[vid], t, q, st, light = "", f, why, nb, seeds, b, sets, front, fronts, sd, noLex, title, hits, linked, sug, cut},
  t = s["Tier"]; q = s["Query"];
  st = iTKVCore["Status"];
  If[! AssociationQ[st] || ! KeyExistsQ[st, "Built"], Return[iTKVFail[vid, "Failed", iTKVReasonOf[st], None]]];
  (* 見えなくても、このカーネルのメモリに作ったものがあれば読める *)
  If[! TrueQ[st["Built"]] && Lookup[st, "LocalRoot", None] === Missing["NotVisible"], Return[iTKVFail[vid, "Failed", "NotVisible", st]]];
  If[! TrueQ[st["Built"]], Return[iTKVFail[vid, "NotBuilt", "", st]]];
  (* 足した関係を一覧に入れる軽い作り直し (数秒) *)
  If[TrueQ[Lookup[st, "LogNewer", False]],
    With[{r = iTKVReasonOf[KeyDrop[Replace[iTKVCore["Build", "Adapters" -> None], Except[_Association] -> <|"Status" -> "Failed"|>], "Reason"]]},
      light = Which[MemberQ[$iTKVBuiltWords, r], "", r === "Busy", "ほかの構築が動いているので、足した関係はまだ入っていない。", True, "足した関係を一覧に入れられなかった。"]];
    st = iTKVCore["Status"]];
  {f, why, nb} = If[given === None, iTKVObserveOr[s["Focus"], s["FrontNb"]], given];
  seeds = If[AssociationQ[f], f["Seeds"], {}];
  b = iTKVCore["Related", seeds, "Query" -> If[q === "", None, q], "Classes" -> s["Opts"]["Classes"], "PerClass" -> s["Opts"]["PerClass"], "Tier" -> t];
  If[! AssociationQ[b] || ! MemberQ[{"OK", "NoSeeds", "Weak"}, Lookup[b, "Status", ""]],
    Return[iTKVFail[vid, If[iTKVReasonOf[b] === "NotBuilt", "NotBuilt", "Failed"], iTKVReasonOf[b], st, light <> why]]];
  sets = iTKVCore["Sets", seeds, "Tier" -> t, "Limit" -> 60]; If[! ListQ[sets], sets = {}; light = light <> "集合を読めなかった。"];
  sets = iTKVShowable[sets, t];
  (* 名前の無い 2 つ組 (引用・前提などの辺) は、相手が上の一覧に行として出るので、集合には並べない *)
  sets = Take[Select[sets, StringTrim[iTKVStr[Lookup[#, "Label", ""]]] =!= "" || TrueQ[Lookup[#, "Size", 0] > 2] &], UpTo[$iTKVSetMax]];
  sd = iTKVCore["Seeds", seeds, "Tier" -> t]; fronts = iTKVFrontSeeds[sd]; front = iTKVFrontId[fronts]; noLex = iTKVNoLexQ[st, t, b]; title = iTKVLabelOf[front, t];
  {{hits, linked, sug}, cut} = iTKVCut[{iTKVRowsOf[b, "Hits", t], iTKVRowsOf[b, "Linked", t], If[t === "c", {}, iTKVRowsOf[b, "Suggested", t]]}, $iTKVRowMax];
  iTKVPut[vid, Join[$iTKVNoContent, <|"Phase" -> "Ready", "At" -> AbsoluteTime[], "Checks" -> iTKVLexCheck[iTKVChecks[st], noLex], "Unread" -> iTKVUnreadOf[st], "HasOOPS" -> iTKVHasOOPSQ[], "Focus" -> f, "FrontNb" -> nb, "Note" -> light <> why,
    "Hits" -> hits, "Linked" -> linked, "Suggested" -> sug, "Sections" -> Replace[Lookup[b, "Sections", {}], Except[_List] -> {}],
    "Sets" -> (KeyTake[#, $iTKVSetKeys] & /@ sets), "Cut" -> cut, "Truncated" -> TrueQ[Lookup[b, "Truncated", False]], "NoIndex" -> noLex,
    "Named" -> (AssociationQ[sd] && AnyTrue[Replace[Lookup[sd, "Groups", {}], Except[_List] -> {}], #["Basis"] === "Deterministic" &]), "HasSeeds" -> seeds =!= {},
    "FrontId" -> front, "FrontWhy" -> iTKVFrontWhy[f, iTKVWorkRoot[]], "FrontName" -> iTKVFrontName[f], "FrontIds" -> (#["Id"] & /@ fronts), "FrontTitle" -> First[title], "FrontPL" -> Last[title],
    "PL" -> Max[Last[title], iTKVPL[Lookup[b, "PrivacyLevel", 1.]], iTKVPL[Lookup[#, "PrivacyLevel", 1.]] & /@ Join[hits, linked, sug, sets]], "Undo" -> None|>,
    (* 窓が変わっていたら、前の現在地は消す *)
    If[AssociationQ[s["WhereFocus"]] && s["WhereFocus"]["Seeds"] === seeds, <||>, $iTKVNoWhere]]];
  "Ready"];

(* ---------------- 集合と知識グラフの点のカード (仕様 17.1 の最初の版。補助 View の中に、一覧の代わりに出す) ----------------
   core を呼ぶのはここだけで、段はその View の段。描く所 (iTKVCardView) は状態だけを見る *)
$iTKVCardTrailMax = 12;
$iTKVCardMembers = 50;      (* 1 度に出す要素 *)
$iTKVCardSets = 8;
$iTKVCardLinks = 12;        (* つながるもの。1 本ごとに core を 1 回呼ぶ *)
$iTKVSetTypes = {"Graph", "Subgraph", "Section", "Project", "Thread", "Series", "Business", "Topic", "Collection", "Session"};
$iTKVEdgeStatusName = <|"Retracted" -> "取り下げ済み", "Superseded" -> "置き換え済み", "Proposed" -> "未確認"|>;
(* 段 c には 0.5 以上のものを置かない (iTKVRowsOf と同じ) *)
iTKVShowable[rows_, tier_] := Select[Replace[rows, Except[_List] -> {}], AssociationQ[#] && StringQ[Lookup[#, "Id", None]] && (tier =!= "c" || iTKVPL[Lookup[#, "PrivacyLevel", 1.]] < 0.5) &];
(* 集合の行に残す鍵 *)
$iTKVSetKeys = {"Id", "Type", "Label", "Tags", "T0", "T1", "Size", "Layer", "PrivacyLevel"};
(* Edge も Node も答えなかったとき → {状態, 理由} *)
iTKVCardMiss[tier_, answers_List] := With[{a = SelectFirst[answers, # =!= Missing["NotFound"] &, None]}, Which[
  a === None, {"NotFound", iTKVNotInWhy[tier]}, MissingQ[a], {"Unavailable", iTKVReasonOf[a]}, True, {"Failed", iTKVReasonOf[a]}]];
(* 対の辺 edge の、own でない方 → 行 | Nothing (相手が取れない)。向きは own の側から見る *)
iTKVCardLink[tier_, own_, edge_] := Module[{x = iTKVCore["Edge", edge["Id"], "Tier" -> tier, "MemberLimit" -> 4], dir = Lookup[edge, "Dir", "none"], mates, others, to = None, way = "", n, end = None},
  If[iTKVShowable[{x}, tier] === {}, Return[Nothing]];
  mates[a_] := Select[iTKVShowable[If[AssociationQ[a], Lookup[a, "Members", {}], {}], tier], #["Id"] =!= own &]; others = mates[x]; n = Lookup[x, "Size", 2];
  If[MemberQ[{"tail", "head"}, dir], With[{far = Function[l, SelectFirst[l, Lookup[#, "Dir", ""] === If[dir === "tail", "head", "tail"] &, None]]}, to = far[others];
    (* 同じ側のものが多いと、向こう側が初めの 4 件に入らない。終わりの 4 件も見る。その答えの辺の PL も、初めの答えと同じに見る *)
    If[to === None && IntegerQ[n] && n > 4, end = First[iTKVShowable[{iTKVCore["Edge", edge["Id"], "Tier" -> tier, "MemberLimit" -> 4, "MemberOffset" -> n - 4]}, tier], None]; to = far[mates[end]]; If[to === None, end = None]]];
   If[to =!= None, way = If[dir === "tail", " (これ → 相手)", " (相手 → これ)"]]];
  If[to === None, If[others === {}, Return[Nothing]]; to = First[others]];
  <|"Id" -> to["Id"], "Kind" -> Lookup[to, "Kind", ""], "Title" -> iTKVStr[Lookup[to, "Label", ""]], "Layer" -> Lookup[edge, "Layer", ""],
    "PrivacyLevel" -> Max[iTKVPL[Lookup[#, "PrivacyLevel", 1.]] & /@ Join[{to, edge, x}, If[end === None, {}, {end}]]], "Why" -> iTKVTypeLabel[Lookup[edge, "Type", ""]] <> way <> If[IntegerQ[n] && n > 2, "、相手はほかに " <> ToString[n - 2] <> " 件", ""]|>];
(* → カード (描くのに要るものだけ。来歴は入れない) | {状態, 理由}。"PL" = 出すもの全部の最大 *)
iTKVCardRead[tier_, id_, offset_Integer] := Module[{e, n = None, edgeQ, row, own, raw, members, text, textPL, tags, inc, in, sets, pairs, links},
  e = iTKVCore["Edge", id, "Tier" -> tier, "MemberLimit" -> $iTKVCardMembers, "MemberOffset" -> offset]; edgeQ = AssociationQ[e];
  (* 前に見ていた所より要素が減っていたら、初めから *)
  If[edgeQ && offset > 0 && Lookup[e, "Members", {}] === {}, Return[iTKVCardRead[tier, id, 0]]];
  If[! edgeQ, n = iTKVCore["Node", id, "Tier" -> tier]];
  row = If[edgeQ, e, n];
  If[! AssociationQ[row], Return[iTKVCardMiss[tier, {e, n}]]];
  (* 段 c には、未確認の候補 (層 S) そのもののカードも出さない (一覧と同じ) *)
  If[iTKVShowable[{row}, tier] === {} || (tier === "c" && edgeQ && Lookup[row, "Layer", "S"] === "S"), Return[{"NotFound", iTKVNotInWhy[tier]}]];
  own = row["Id"]; raw = If[edgeQ, Replace[Lookup[row, "Members", {}], Except[_List] -> {}], {}];
  members = <|"Id" -> #["Id"], "Kind" -> Lookup[#, "Kind", ""], "Title" -> iTKVStr[Lookup[#, "Label", ""]], "PrivacyLevel" -> Lookup[#, "PrivacyLevel", 1.], "Why" -> Lookup[$iTKVRoleName, Lookup[#, "Role", ""], ""]|> & /@ iTKVShowable[raw, tier];
  (* 要約は、集合そのものより高い PL を持ちうる *)
  text = iTKVPlain[Lookup[row, If[edgeQ, "Summary", "Text"], ""]]; textPL = iTKVPL[Lookup[row, If[edgeQ, "SummaryPL", "PrivacyLevel"], 1.]];
  If[tier === "c" && textPL >= 0.5, text = ""];
  tags = Select[Replace[Lookup[row, "Tags", {}], Except[_List] -> {}], StringQ];
  (* 確定の辺だけ。未確認の候補 (層 S) と、取り下げたものは出さない *)
  inc = iTKVCore["Incident", own, "Tier" -> tier];
  in = Select[iTKVShowable[inc, tier], Lookup[#, "Layer", "S"] =!= "S" && Lookup[#, "Status", ""] === "Accepted" &];
  sets = SortBy[Select[in, MemberQ[$iTKVSetTypes, #["Type"]] &], {First[FirstPosition[$iTKVSetTypes, #["Type"]]] &}];
  (* 出すのは初めの $iTKVCardLinks 本だけなので、元の側への「もとになった」の辺 (これが作られた側 = head) を先頭に寄せる (ほかの順は変えない。これから作られたものへの辺も寄せない)。[元を開く] が「つながるもの」から選ばせるため *)
  pairs = SortBy[Select[in, ! MemberQ[$iTKVSetTypes, #["Type"]] &], {Boole[! (#["Type"] === "Derives" && Lookup[#, "Dir", ""] === "head")] &}];
  links = iTKVCardLink[tier, own, #] & /@ Take[pairs, UpTo[$iTKVCardLinks]];
  <|"Shape" -> If[edgeQ, "Edge", "Node"], "Id" -> own, "Kind" -> Lookup[row, If[edgeQ, "Type", "Kind"], ""], "Label" -> iTKVStr[Lookup[row, "Label", ""]], "Tags" -> DeleteCases[tags, "stale-summary"], "Text" -> text, "Stale" -> MemberQ[tags, "stale-summary"],
    "T0" -> If[edgeQ, Lookup[row, "T0", ""], ""], "T1" -> Lookup[row, If[edgeQ, "T1", "Date"], ""], "Size" -> If[edgeQ, Lookup[row, "Size", Length[raw]], None], "Layer" -> Lookup[row, "Layer", ""], "Status" -> Lookup[row, "Status", "Accepted"], "PrivacyLevel" -> iTKVPL[Lookup[row, "PrivacyLevel", 1.]],
    "Offset" -> offset, "Read" -> Length[raw], "Members" -> members, "Sets" -> (KeyTake[#, $iTKVSetKeys] & /@ Take[sets, UpTo[$iTKVCardSets]]), "MoreSets" -> Max[0, Length[sets] - $iTKVCardSets],
    "Links" -> links, "MoreLinks" -> Max[0, Length[pairs] - $iTKVCardLinks], "Unread" -> ! ListQ[inc],
    "PL" -> Max[iTKVPL[Lookup[#, "PrivacyLevel", 1.]] & /@ Join[{row}, members, Take[sets, UpTo[$iTKVCardSets]], links], If[text === "", 0., textPL]]|>];
(* カードを出す → "Opened" | {状態, 理由} (そのとき状態は変えない)。trail = その前までの Id の列 *)
iTKVCardNow[vid_, id_, offset_, trail_List] := Module[{s = iTKVGet[vid], c, l},
  If[iTKVGate["Direct"] =!= None, Return[{"Unavailable", "CardInView"}]];
  If[! (iTKVOkQ[s] && s["Kind"] === "Assist" && s["Phase"] === "Ready"), Return[{"Unavailable", "ViewNotRead"}]];
  c = iTKVCardRead[s["Tier"], id, offset];
  If[! AssociationQ[c], Return[c]];
  l = If[trail =!= {} && Last[trail] === c["Id"], trail, Append[trail, c["Id"]]]; l = Take[l, -Min[Length[l], $iTKVCardTrailMax]];
  iTKVPut[vid, <|"Card" -> c, "CardTrail" -> l, "CardAt" -> Append[KeyTake[Lookup[s, "CardAt", <||>], l], c["Id"] -> c["Offset"]]|>]; "Opened"];
$iTKVNoCard = <|"Card" -> None, "CardTrail" -> {}, "CardAt" -> <||>|>;
(* いま描くカード | None *)
iTKVCardOf[s_] := With[{c = Lookup[s, "Card", None]}, If[Lookup[s, "Phase", None] === "Ready" && AssociationQ[c], c, None]];

(* ---------------- ボタンの処理 (引数は viewId と Id と決まった語だけ) ---------------- *)
iTKVUpdate[vid_] := iTKVRun[vid, {"Update", Lookup[Replace[iTKVGet[vid], None -> <||>], "Query", ""]}, iTKVUpdateNow[vid]];
(* 打った文字を断ったままなら、画面の欄と状態の語が違う。前の語では探さず、欄を戻して知らせるだけにする (戻すのは iTKVRun。入力先は欄に残す)。
   欄がもう戻っていたら ("Told"。待っていた Enter より時限の描き直しやほかの View の操作が先に動いた)、欄の語で探すが、知らせの 1 行は残す:
   iTKVRun が消した印を付け直す。検索の前に付けるので、検索の間に打ち直して消えた印は戻らない *)
(* 欄にキーがある間に Shift+Enter を押すと、欄に改行が入る。改行とその前後の空白は空白 1 つにして探し、そのときだけ欄も描き直す (ほかの空白は打ったまま。題を 1 行にする iTKVOneLine とは別) *)
$iTKVBreak = "\r\n" | "\n" | "\r" | "\[IndentingNewLine]";
iTKVNoBreak[s_String] := StringTrim[StringReplace[s, (WhitespaceCharacter | $iTKVBreak) ... ~~ $iTKVBreak ~~ (WhitespaceCharacter | $iTKVBreak) ... -> " "]];
iTKVSearch[vid_] := With[{d = iTKVDraft[vid], was = Lookup[$iTKVMissed, vid, None]}, {q = iTKVNoBreak[d]},
  If[! StringFreeQ[d, $iTKVBreak], iTKVPut[vid, <|"Draft" -> q|>]; $iTKVField++];
  iTKVRun[vid, {"Update", q}, If[was === "Pending", "KeepWindow", If[was === "Told", $iTKVMissed[vid] = "Told"]; iTKVPut[vid, <|"Query" -> q|>]; iTKVUpdateNow[vid]]]];
iTKVClear[vid_] := If[iTKVGate["Direct"] === None, iTKVPut[vid, <|"Draft" -> "", "Query" -> ""|>]; KeyDropFrom[$iTKVMissed, vid]; $iTKVField++; iTKVRun[vid, {"Clear"}, iTKVUpdateNow[vid]]];
(* 段を替える: 前の段の中身を先に消す。途中で失敗しても、別の段のものが残らない。
   打ちかけの質問は iTKVRun の前に消して欄を描き直す (中で消すと「打っていた」と数えられ、画面の欄の文字も残る) *)
iTKVSetTier[vid_, t : ("c" | "l")] := (
  If[iTKVGate["Direct"] === None && Lookup[Replace[iTKVGet[vid], None -> <||>], "ChatDraft", ""] =!= "", iTKVPut[vid, <|"ChatDraft" -> ""|>]; $iTKVField++];
  iTKVRun[vid, {"Tier", t}, iTKVPut[vid, Join[$iTKVNoContent, $iTKVNoWhere, $iTKVNoChat, <|"Tier" -> t, "Undo" -> None, "Expr" -> None|>]]; iTKVRedraw[]; iTKVUpdateNow[vid]]);
iTKVNote[vid_, s_String] := iTKVPut[vid, <|"Note" -> s|>];
(* 別のプロセスを使えないときは [この場で構築] も出す (仕様 10.5) *)
iTKVDoBuild[vid_] := iTKVRun[vid, {"Build"}, With[{r = SourceVaultTheKGBuildAsync[]},
  iTKVPut[vid, <|"Note" -> iTKVBuildMessage[r], "BuildHere" -> (AssociationQ[r] && r["Status"] === "Unavailable" && r["Reason"] =!= "CoreUnavailable")|>]]];
(* このカーネルで構築して読み直す (その間はカーネルがふさがる) *)
iTKVBuildThen[vid_, which_] := Module[{r, note},
  If[iTKVGate["Direct"] =!= None, Return[iTKVNote[vid, "この操作は所有者だけが行える。"]]];
  r = iTKVBuildSteps[{"Adapters" -> which, "Slow" -> False, "Force" -> False}];
  note = Which[r["Status"] === "Busy", "ほかの構築が動いているので、構築しなかった。", ! MemberQ[$iTKVBuiltWords, r["Status"]], "構築できなかった。",
    r["Status"] === "MemoryOnly", "置き場に書けないので、このカーネルのメモリにだけ作った (カーネルを終えると消える)。",
    r["Incomplete"], "構築したが、書きかけの印が残った (見出しの「書きかけ」)。", ! MemberQ[{"OK", "Skipped"}, r["Lexical"]], "語彙索引を作れなかった。", True, ""];
  iTKVUpdateNow[vid];
  If[note =!= "", iTKVNote[vid, note <> iTKVGet[vid]["Note"]]]];
iTKVBuildHere[vid_] := iTKVRun[vid, {"BuildHere"}, iTKVBuildThen[vid, All]];
iTKVReadOOPS[vid_] := iTKVRun[vid, {"ReadOOPS"}, iTKVBuildThen[vid, {"oops"}]];
(* 窓が開いたら、それを手前に残す。カードはこの View に出るので、入力は作業ノートへ戻す *)
iTKVDoOpen[vid_, id_] := iTKVOpenRun[vid, id, iTKVOpenNow, {"Open", id}];
iTKVDoBody[vid_, id_] := iTKVOpenRun[vid, id, iTKVBodyNow, {"Open", id, "Body"}];
iTKVDoOrigin[vid_, id_] := iTKVOpenRun[vid, id, iTKVOriginNow, {"Open", id, "Origin"}];
iTKVOpenRun[vid_, id_, f_, what_] := iTKVRun[vid, what, With[{r = iTKVOpenIn[vid, id, f]}, iTKVNote[vid, iTKVOpenMessage[r]]; If[AssociationQ[r] && r["Status"] === "Opened" && r["Action"] =!= "Set", "KeepWindow", None]]];
(* カードを読み直す。読めなければ else を状態に重ね、1 行を出す *)
iTKVCardStep[vid_, id_, offset_, trail_List, else_Association] := With[{r = iTKVCaught[iTKVCardNow[vid, id, offset, trail], {"Failed", "Throw"}]},
  If[ListQ[r], iTKVPut[vid, else]; iTKVNote[vid, iTKVOpenMessage[<|"Status" -> First[r], "Reason" -> Last[r]|>]]]];
(* 1 つ前のカードへ (無ければ一覧へ)。要素の何件目からを見ていたかも戻す。前のカードがもう読めなければ、列から外す (次の [戻る] は、その前へ) *)
iTKVCardBack[vid_] := iTKVRun[vid, {"CardBack"}, With[{t = Lookup[iTKVGet[vid], "CardTrail", {}]},
  If[Length[t] < 2, iTKVPut[vid, $iTKVNoCard], iTKVCardStep[vid, t[[-2]], Lookup[Lookup[iTKVGet[vid], "CardAt", <||>], t[[-2]], 0], Drop[t, -2], <|"CardTrail" -> Delete[t, -2]|>]]]];
iTKVCardClose[vid_] := iTKVRun[vid, {"CardClose"}, iTKVPut[vid, $iTKVNoCard]];
(* 要素の続き / 前 *)
iTKVCardPage[vid_, d : ("Next" | "Previous")] := iTKVRun[vid, {"CardPage", d}, With[{c = iTKVCardOf[iTKVGet[vid]]}, If[c =!= None,
  With[{k = c["Offset"] + If[d === "Next", 1, -1] $iTKVCardMembers}, If[k >= 0 && (d === "Previous" || TrueQ[k < c["Size"]]), iTKVCardStep[vid, c["Id"], k, iTKVGet[vid]["CardTrail"], <||>]]]]]];

iTKVRowIn[s_, keys_List, id_] := SelectFirst[Flatten[Map[Function[k, {k, #} & /@ Lookup[s, k, {}]], keys], 1], #[[2]]["Id"] === id &, None];
iTKVCandidateQ[row_] := StringQ[Lookup[row, "CandidateKey", None]] && MatchQ[Lookup[row, "Members", None], {__Association}];
(* 候補が手前のノートとの組か。候補には、ほかに開いている窓との組もある。それは [採用] [違う] で記録しない *)
iTKVFrontPairQ[s_, row_] := IntersectingQ[Lookup[s, "FrontIds", {}], Cases[Replace[Lookup[row, "Members", {}], Except[_List] -> {}], a_Association :> Lookup[a, "Id", None]]];
$iTKVOtherPair = "ほかに開いている窓との候補なので、記録していない。その窓を手前にして [更新] を押すと、採否を決められる。";
$iTKVDecideText = <|"Accept" -> "採用した", "Reject" -> "候補から外した", "Hide" -> "隠した"|>;
iTKVDecideFail[r_] := If[AssociationQ[r] && StringQ[Lookup[r, "Hint", None]] && r["Hint"] =!= "", "記録できなかった: " <> r["Hint"], "記録できなかった (" <> iTKVReasonOf[r] <> ")"];
(* その場で記録して行を消し、8 秒だけ [取り消す] を出す。[隠す] が記録するのは行と手前の種 1 つだけ (ほかに開いている窓は渡さない) *)
iTKVDecideNow[vid_, id_, d_String] := Module[{s = iTKVGet[vid], at, row, x, r},
  at = iTKVRowIn[s, If[d === "Hide", {"Linked", "Suggested"}, {"Suggested"}], id];
  If[at === None, Return[iTKVNote[vid, "その行はもう無い。"]]];
  row = Last[at];
  x = Which[d =!= "Hide", If[iTKVCandidateQ[row], KeyTake[row, {"CandidateKey", "CandidateType", "Members", "Basis", "Score", "Via"}], None], StringQ[s["FrontId"]], <|"Id" -> id, "Front" -> s["FrontId"]|>, True, None];
  If[x === None, Return[iTKVNote[vid, "手前のノートが the KG に無いので、記録できない。"]]];
  If[d =!= "Hide" && ! iTKVFrontPairQ[s, row], Return[iTKVNote[vid, $iTKVOtherPair]]];
  r = iTKVCore["Decide", x, d];
  If[! (AssociationQ[r] && MemberQ[{"Added", "Exists"}, Lookup[r, "Status", ""]]), Return[iTKVNote[vid, iTKVDecideFail[r]]]];
  With[{k = First[at], n = First[FirstPosition[#["Id"] & /@ s[First[at]], id]]},
    iTKVPut[vid, <|k -> Delete[s[k], n]|>];
    iTKVTimed[vid, "Undo", <|"Text" -> $iTKVDecideText[d], "Undo" -> Lookup[r, "Undo", None], "List" -> k, "At" -> n, "Row" -> row|>, $iTKVUndoSeconds]]];
iTKVDecide[vid_, id_, d : ("Reject" | "Hide" | "Accept")] := iTKVRun[vid, {"Decide", id, d}, iTKVDecideNow[vid, id, d]];
iTKVUndo[vid_] := iTKVRun[vid, {"Undo"}, Module[{s = iTKVGet[vid], u, r}, u = s["Undo"];
  Which[
    (* 押してから順番が回るまでの遅れを 2 秒みる *)
    ! iTKVLiveQ[u, 2], iTKVPut[vid, <|"Undo" -> None, "Note" -> "取り消しの時間が過ぎた。何もしていない。"|>],
    ! AssociationQ[u["Undo"]], iTKVNote[vid, "取り消せなかった。"],
    True, r = iTKVCore["Decide", u["Undo"], "Clear"];
      If[AssociationQ[r] && MemberQ[{"Added", "Exists"}, Lookup[r, "Status", ""]],
        iTKVPut[vid, <|"Undo" -> None, "Note" -> "取り消した。", u["List"] -> Insert[s[u["List"]], u["Row"], Min[u["At"], Length[s[u["List"]]] + 1]]|>],
        iTKVNote[vid, iTKVDecideFail[r]]]]]];

(* 式を、いまの一覧を作ったときの手前のノートへ挿す → 挿したノート | None。評価するのは所有者。箱は名前と引数から組む (ここで式そのものを作ると評価されてしまう)。挿せなければ View に出す *)
iTKVInsert[vid_, key_String, args_List] := Module[{name = SymbolName[$iTKVCoreNames[key]], nb = iTKVStillOpen[iTKVGet[vid]["FrontNb"]], ok},
  ok = nb =!= None && TrueQ[iTKVFE["Insert", nb, RowBox[{name, "[", RowBox[Riffle[ToBoxes[#, StandardForm] & /@ args, ","]], "]"}]]];
  If[ok, iTKVPut[vid, <|"Expr" -> None, "Note" -> "見出しに出ている手前のノートに式を挿した。確かめて評価すると記録される。"|>]; nb,
    iTKVPut[vid, <|"Expr" -> name <> "[" <> StringRiffle[ToString[#, InputForm] & /@ args, ", "] <> "]", "Note" -> "見出しに出ている手前のノートに挿せなかった。下の式を写して使う。"|>]; None]];
iTKVLink[vid_, id_] := iTKVRun[vid, {"Link", id}, With[{f = iTKVGet[vid]["FrontId"]},
  If[StringQ[f], iTKVInsert[vid, "AddEdge", {"RelatedTo", {f, id}, "Label" -> ""}], iTKVNote[vid, "手前のノートが the KG に無いので、リンクの式を作れない。"]]]];
iTKVAccept[vid_, id_] := iTKVRun[vid, {"Accept", id}, Module[{s = iTKVGet[vid], at}, at = iTKVRowIn[s, {"Suggested"}, id];
  Which[
    at === None || ! iTKVCandidateQ[Last[at]], iTKVNote[vid, "その候補はもう無い。"],
    ! iTKVFrontPairQ[s, Last[at]], iTKVNote[vid, $iTKVOtherPair],
    s["Opts"]["LinkMode"] === "Direct", iTKVDecideNow[vid, id, "Accept"],
    (* 札 (Label) は式に入れない。挿した先のノートに題が残るため *)
    True, iTKVInsert[vid, "Decide", {Append[KeyTake[Last[at], {"CandidateKey", "CandidateType"}], "Members" -> (KeyTake[#, {"Id", "Role", "Pos"}] & /@ Last[at]["Members"])], "Accept"}]]]];
iTKVCopy[vid_] := iTKVRun[vid, {"Copy"}, With[{e = iTKVGet[vid]["Expr"]}, If[StringQ[e], iTKVFE["Copy", e]; iTKVNote[vid, "写した。"]]]];
iTKVCloseExpr[vid_] := iTKVRun[vid, {"CloseExpr"}, iTKVPut[vid, <|"Expr" -> None|>]];

(* ---------------- 描く (状態 → 式。core も FE も呼ばない) ---------------- *)
(* 候補の、手前と行のほかのメンバーの題。採否はメンバー全部の組として記録されるので、画面に出ていない相手を黙って含めない *)
iTKVPartner[s_, r_] := If[! iTKVCandidateQ[r], "", Module[{pair = iTKVFrontPairQ[s, r], o, l},
  o = Select[r["Members"], With[{i = Lookup[#, "Id", None]}, i =!= r["Id"] && ! (pair && MemberQ[Lookup[s, "FrontIds", {}], i])] &];
  l = DeleteCases[iTKVShort[Lookup[#, "Label", ""], 40] & /@ o, ""]; l = StringJoin["『" <> # <> "』" & /@ Take[l, UpTo[3]]] <> If[l =!= {} && Length[o] > Min[3, Length[l]], "など " <> ToString[Length[o]] <> " 件", ""];
  Which[
    pair && o === {}, "",
    pair, "ほかに" <> If[l === "", "題の無いもの " <> ToString[Length[o]] <> " 件", l] <> "も含む候補",
    l === "", "ほかに開いている窓との候補",
    True, "ほかに開いている" <> l <> "との候補"]]];
iTKVRowMain[r_, w_, partner_String : ""] := With[{t = iTKVShort[Lookup[r, "Title", ""], 70], day = iTKVDay[Lookup[r, "Date", ""]], why = iTKVShort[Lookup[r, "Why", ""], 80]},
  Pane[Column[{
    iTKVText[Join[{If[t === "", "(題なし)", t]}, iTKVPLParts[Lookup[r, "PrivacyLevel", 1.]], If[TrueQ[Lookup[r, "Direct", False]], {{" 直接", 9, Bold, $iTKVOk}}, {}], iTKVLayerParts[Lookup[r, "Layer", ""]]], 11],
    iTKVGrayText[StringRiffle[DeleteCases[{iTKVKindLabel[r], day, why}, ""], "  "], 9], If[partner === "", Nothing, iTKVGrayText[partner, 9]]}, Spacings -> 0.1], w]];
(* 行の左のボタン。押すとカードを出すだけのもの (集合・知識グラフの点・背景の点) は [カード]。OOPS のスレッドは窓が開くので [開く]。
   知識グラフの点だけは、中身の窓を出す [開く] も並べる。字は、行の Id と種類だけで決める *)
iTKVCardOnlyQ[id_, kind_] := MemberQ[{"KGNode", "KGBackground"}, kind] || StringStartsQ[iTKVStr[id], "sv://group/" | "sv://relation/"] && ! StringStartsQ[iTKVStr[id], "sv://group/thread/oops-"];
iTKVOpenBtn[vid_, id_, kind_ : ""] := With[{v = vid, i = id}, With[{b = iTKVBtn[If[iTKVCardOnlyQ[i, kind], "カード", "開く"], iTKVDoOpen[v, i]]}, If[kind === "KGNode", Row[{b, iTKVBodyBtn[v, i]}], b]]];
iTKVBodyBtn[vid_, id_] := With[{v = vid, i = id}, iTKVBtn["開く", iTKVDoBody[v, i]]];
(* 行の文の幅。ボタンが 2 つの行がある表では、その分だけ狭くする (行の全体の幅は同じ) *)
iTKVRowWidth[rows_, w_] := If[MemberQ[Lookup[#, "Kind", ""] & /@ rows, "KGNode"], w - 30, w];
(* mode: "Hits" | "Linked" | "Suggested" *)
iTKVRowButtons[vid_, r_, s_, mode_] := With[{v = vid, i = r["Id"], front = s["FrontId"], pair = mode === "Suggested" && iTKVCandidateQ[r] && iTKVFrontPairQ[s, r]}, Row[DeleteCases[{
    If[mode =!= "Suggested" && StringQ[front] && front =!= i, iTKVBtn["リンクを足す", iTKVLink[v, i]], None],
    If[pair, iTKVBtn["採用", iTKVAccept[v, i]], None],
    If[pair, iTKVBtn["違う", iTKVDecide[v, i, "Reject"]], None],
    If[mode =!= "Hits" && StringQ[front], iTKVBtn["隠す", iTKVDecide[v, i, "Hide"]], None]}, None]]];
iTKVRowsGrid[vid_, rows_List, s_, mode_, more___] := Grid[Map[{iTKVOpenBtn[vid, #["Id"], Lookup[#, "Kind", ""]], iTKVRowMain[#, iTKVRowWidth[rows, 310], If[mode === "Suggested", iTKVPartner[s, #], ""]], iTKVRowButtons[vid, #, s, mode]} &, rows], Alignment -> {Left, Top}, Spacings -> {0.4, 0.5}, more];
(* 区分ごとに分ける。順は prior の大きい順 (core の "Sections") *)
iTKVByClass[vid_, s_, key_String, more___] := Module[{g = GroupBy[s[key], Lookup[#, "Class", ""] &], order},
  order = Join[Select[s["Sections"], KeyExistsQ[g, #] &], Complement[Keys[g], s["Sections"]]];
  Flatten[{Style[Lookup[$iTKVClassName, #, iTKVPlain[#]], 11, Bold, $iTKVGray], iTKVRowsGrid[vid, g[#], s, key, more]} & /@ order]];
iTKVCount[n_] := If[IntegerQ[n], ToString[n] <> " 件", ""];
iTKVSpan[r_] := StringRiffle[DeleteCases[DeleteDuplicates[{iTKVDay[Lookup[r, "T0", ""]], iTKVDay[Lookup[r, "T1", ""]]}], ""], "〜"];
iTKVTagText[tags_, n_] := StringRiffle["#" <> iTKVShort[#, 20] & /@ Take[Select[Replace[tags, Except[_List] -> {}], StringQ], UpTo[n]], " "];
(* 行の字の下の線をそろえる。名前が折れたときは、その 1 行目にそろえる *)
iTKVSetsGrid[vid_, sets_List] := Grid[Map[{iTKVOpenBtn[vid, #["Id"]], Style[iTKVTypeLabel[#["Type"]], 10, $iTKVGray],
    With[{t = iTKVShort[Lookup[#, "Label", ""], 60], g = iTKVTagText[Lookup[#, "Tags", {}], 4]},
      Pane[iTKVText[Join[{If[t === "", "(名前なし)", t]}, iTKVPLParts[Lookup[#, "PrivacyLevel", 1.]], If[g === "", {}, {{"  " <> g, 9, $iTKVGray}}]], 11], 160, BaselinePosition -> Baseline]],
    Style[iTKVCount[Lookup[#, "Size", None]], 10],
    Style[iTKVSpan[#], 9, $iTKVGray]} &, sets], Alignment -> {Left, Baseline}, Spacings -> {0.8, 0.4}];

(* 手前のノートが the KG に無い理由の、見出しの字と空の表示の 1 文目。窓の題とパスは描かない (段 c に段 l のものの名前を出さない)。
   例外は、未保存の窓に FE が付けた題だけ (iTKVFrontName)。見出しで、この字の前に出す *)
$iTKVFrontWhyName = <|"Unsaved" -> "(保存していないノート)", "Outside" -> "(作業フォルダの外のノート)"|>;
$iTKVFrontWhyText = <|"Unsaved" -> "手前のノートは保存していないので、the KG に無い (作業ノートとして入るのは、作業フォルダ ($onWork) の下に保存したノート)。",
  "Outside" -> "手前のノートは作業フォルダ ($onWork) の外にあるので、作業ノートとして the KG に入らない。"|>;
(* 空の表示の区別 → 鍵 | None (行がある) *)
iTKVEmptyKind[s_] := Which[
  s["Phase"] =!= "Ready", s["Phase"],
  s["Linked"] =!= {} || s["Suggested"] =!= {}, None,
  ! StringQ[s["FrontId"]] && KeyExistsQ[$iTKVFrontWhyText, Lookup[s, "FrontWhy", None]], "FrontKeptOut",
  ! s["HasSeeds"], "NoFocus",
  ! StringQ[s["FrontId"]], "NotInTheKG",
  s["Unread"] =!= {}, "UnreadSources",
  s["Truncated"] || s["NoIndex"] || s["Cut"] > 0, "Partial",
  True, "Nothing"];
$iTKVEmptyText = <|"NotRead" -> "まだ読んでいない。[更新] で、手前のノートに関連するものを探す。",
  "NotBuilt" -> "the KG はまだ構築されていない。[構築] で、別のプロセスで作り始める (その間も作業できる)。",
  "Building" -> "the KG を別のプロセスで構築している。終わると、ここに知らせが出る。",
  "NoFocus" -> "見るノートが無い。作業ノートを開いて [更新] を押すか、語で検索する。",
  "UnreadSources" -> "読めた範囲には、関連するものが無い。まだ読めていない出どころがある (下)。",
  "Partial" -> "読めた範囲には、関連するものが無い。途中までしか調べていない。",
  "Nothing" -> "関連するものは見つからなかった。"|>;
$iTKVFailText = Join[$iTKVReasonName, $iTKVOpenReason, <|"NotVisible" -> "このカーネルからは the KG の置き場が見えない", "Throw" -> "計算の途中で止まった"|>];
iTKVEmptyText[kind_, s_] := Switch[kind,
  "FrontKeptOut", Lookup[$iTKVFrontWhyText, s["FrontWhy"], ""] <> If[TrueQ[s["HasSeeds"]], "ほかの手がかり (開いている窓・題の語) からも、関連するものは見つからなかった。", "保存した作業ノートを手前にして [更新] を押すか、語で検索する。"],
  "NotInTheKG", If[TrueQ[s["Named"]], "手前のノートが無いか、the KG の " <> $iTKVTierName[s["Tier"]] <> " に無い。ほかに開いている窓からも見つからなかった。手前のノートは、",
    "開いているノートは、the KG の " <> $iTKVTierName[s["Tier"]] <> " に無い。"] <> If[s["Tier"] === "c", "まだ入っていないか、手元の段にだけある。", "作業フォルダ ($onWork) の下の .nb なら、次の構築で入る。"],
  "Failed", "失敗した: " <> Lookup[$iTKVFailText, s["Reason"], iTKVShort[s["Reason"], 80]],
  _, Lookup[$iTKVEmptyText, kind, ""]];
(* 未構築の表示は、構築が動いている間は「構築している」だけ、終わって [更新] を待つ間は無し (見出しの 1 行だけにする) *)
iTKVEmptyView[vid_, s_] := With[{k = Replace[iTKVEmptyKind[s], "NotBuilt" :> Which[iTKVJobRunningQ[], "Building", iTKVJobNewsQ[s], None, True, "NotBuilt"]], v = vid}, If[k === None, Nothing, Column[{iTKVPara[iTKVEmptyText[k, s]],
  Switch[k, "Failed", iTKVBtn["もう一度", iTKVUpdate[v]], "NotBuilt", iTKVBtn["構築", iTKVDoBuild[v]], _, Nothing]}, Spacings -> 0.5]]];

iTKVTierSwitch[vid_, t_] := Row[Map[With[{v = vid, x = #}, If[x === t, Style[$iTKVTierName[x], 11, Bold, Underlined], iTKVBtn[$iTKVTierName[x], iTKVSetTier[v, x]]]] &, {"c", "l"}], "  "];
(* いま動いている構築と、表示の後に終わった構築 *)
iTKVJobLine[s_] := Which[
  iTKVJobRunningQ[], iTKVGrayText["別のプロセスで構築している (" <> iTKVWhen[$iTKVJob["StartedAt"]] <> " に開始)"],
  iTKVJobNewsQ[s], iTKVPara["構築が終わった。[更新] で読み直す。", $iTKVWidth, Bold, $iTKVOk],
  True, Nothing];
(* 見出しの [構築]。未構築のときは空の表示の方に出る。置き場か core が無ければ、押しても始められない *)
iTKVCanBuildQ[s_] := ! iTKVJobRunningQ[] && s["Phase"] =!= "NotBuilt" && ! (s["Phase"] === "Failed" && MemberQ[{"NotVisible", "CoreUnavailable"}, s["Reason"]]);
(* 見出しに出す、the KG に無い手前の窓の名前 | "" ("FrontName" の無い古い状態でも "") *)
iTKVHeadName[s_] := If[! StringQ[s["FrontId"]] && s["Phase"] === "Ready" && Lookup[s, "FrontWhy", None] === "Unsaved", iTKVShort[Lookup[s, "FrontName", ""], 60], ""];
iTKVHeader[vid_, s_] := With[{v = vid}, Sequence @@ {
  Row[{Style["手前: ", 10, $iTKVGray], Which[s["FrontTitle"] =!= "", Style[iTKVShort[s["FrontTitle"], 60], 12, Bold],
    iTKVHeadName[s] =!= "", Row[{Style[iTKVHeadName[s], 12, Bold], " ", iTKVGrayText[$iTKVFrontWhyName["Unsaved"], 11]}],
    True, iTKVGrayText[Which[StringQ[s["FrontId"]], "(題なし)", s["Phase"] === "Ready", Lookup[$iTKVFrontWhyName, Lookup[s, "FrontWhy", None], "(この段の the KG に無い)"], True, "(まだ読んでいない)"], 11]], With[{m = iTKVPLMark[s["FrontPL"]]}, If[m === "", Nothing, Row[{" ", m}]]]}],
  Row[{iTKVBtn["更新", iTKVUpdate[v]], iTKVBtn["現在地", iTKVWhere[v]], If[iTKVCanBuildQ[s], iTKVBtn["構築", iTKVDoBuild[v]], Nothing], iTKVTierSwitch[v, s["Tier"]], If[TrueQ[s["Busy"]], Style["計算中…", 11, Bold, $iTKVWarn], iTKVGrayText[If[s["At"] === None, "", iTKVWhen[s["At"]]], 9]]}, "  "],
  If[s["Checks"] === {}, Nothing, Column[Map[Row[{iTKVLevelMark[#["Level"]], " ", Style[#["Label"] <> ": ", 10, Bold], Pane[iTKVGrayText[#["Text"]], 340]}] &, s["Checks"]], Spacings -> 0.3]],
  iTKVJobLine[s]}];
iTKVMessages[vid_, s_] := With[{v = vid}, Sequence @@ {
  If[Lookup[$iTKVMissed, v, None] === "Told", iTKVPara["コードの評価中に打った文字は受け取れなかったので、検索欄を元の語に戻した。もう一度打つ。", $iTKVWidth, $iTKVWarn], Nothing],
  If[s["Note"] === "", Nothing, iTKVPara[s["Note"], $iTKVWidth, $iTKVWarn]],
  If[TrueQ[s["BuildHere"]], iTKVBtn["この場で構築 (数分ふさがる)", iTKVBuildHere[v]], Nothing],
  If[iTKVLiveQ[s["Undo"]], Row[{Style[s["Undo"]["Text"], 11], iTKVBtn["取り消す", iTKVUndo[v]]}, "  "], Nothing],
  If[StringQ[s["Expr"]], Column[{Framed[iTKVPara[s["Expr"], $iTKVWidth - 20, FontFamily -> "Consolas"], FrameStyle -> GrayLevel[0.8]], Row[{iTKVBtn["コピー", iTKVCopy[v]], iTKVBtn["閉じる", iTKVCloseExpr[v]]}, " "]}, Spacings -> 0.3], Nothing]}];

iTKVLists[vid_, s_] := {
  If[s["Query"] === "" || s["Phase"] =!= "Ready", Nothing, Column[{iTKVHeadText["検索の結果"], If[s["Hits"] =!= {}, iTKVRowsGrid[vid, s["Hits"], s, "Hits"],
    iTKVPara[If[s["NoIndex"], "語彙索引が無いか古いので、語では探せない。[構築] で作る。", If[s["Truncated"], "時間切れで、語を探し終えていない。", "語に当たるものは無い。"]]]]}, Spacings -> 0.5]],
  iTKVEmptyView[vid, s],
  If[s["Linked"] === {}, Nothing, Column[Prepend[iTKVByClass[vid, s, "Linked"], iTKVHeadText["確定の辺でつながるもの"]], Spacings -> 0.5]],
  If[s["Tier"] =!= "l" || s["Suggested"] === {}, Nothing, Column[Prepend[iTKVByClass[vid, s, "Suggested", Background -> RGBColor[1, 0.985, 0.92]], iTKVHeadText["候補 (未確認)"]], Spacings -> 0.5]],
  If[s["Cut"] > 0, iTKVGrayText["ほかに " <> ToString[s["Cut"]] <> " 行ある (1 枚に出すのは " <> ToString[$iTKVRowMax] <> " 行まで)"], Nothing],
  If[s["Truncated"], iTKVGrayText["時間切れで、途中までの結果を出している"], Nothing],
  If[s["Sets"] === {}, Nothing, Column[{iTKVHeadText["集合"], iTKVSetsGrid[vid, s["Sets"]]}, Spacings -> 0.5]],
  If[s["Unread"] === {} || (s["Phase"] === "NotBuilt" && iTKVJobNewsQ[s]), Nothing, Column[{iTKVHeadText["読めていない出どころ"], iTKVGrayText[StringRiffle[(iTKVAdapterLabel[Lookup[#, "Adapter", ""]] <> " (" <> iTKVUnreadText[#] <> ")") & /@ s["Unread"], "\n"]],
    If[TrueQ[s["HasOOPS"]] && MemberQ[Lookup[#, "Adapter", ""] & /@ s["Unread"], "oops"], With[{v = vid}, iTKVBtn["OOPS を集める", iTKVReadOOPS[v]]], Nothing]}, Spacings -> 0.3]]};

(* カードの行。[カード] と [開く] だけを出す (手前のノートとの操作は一覧の行にある) *)
iTKVCardRows[vid_, rows_List] := iTKVRowsGrid[vid, rows, <|"FrontId" -> None, "FrontIds" -> {}|>, "Hits"];
iTKVMoreText[n_] := If[TrueQ[n > 0], iTKVGrayText["ほか " <> ToString[n] <> " 件"], Nothing];
iTKVCardView[vid_, s_, c_] := With[{v = vid, name = iTKVPlain[c["Label"]], kind = iTKVKindLabel[c], from = c["Offset"], n = c["Size"]}, With[{left = If[IntegerQ[n], n - c["Read"], 0]}, {
  Row[{iTKVBtn["戻る", iTKVCardBack[v]], If[Length[Lookup[s, "CardTrail", {}]] > 1, iTKVBtn["閉じる", iTKVCardClose[v]], Nothing],
    If[c["Kind"] === "KGNode", iTKVBodyBtn[v, c["Id"]], Nothing], If[MemberQ[{"KGNode", "Graph"}, c["Kind"]], With[{i = c["Id"]}, iTKVBtn["元を開く", iTKVDoOrigin[v, i]]], Nothing]}, " "],
  Column[{
    Pane[iTKVText[Join[If[kind === "", {}, {{kind <> "  ", 10, $iTKVGray}}], {{If[name === "", "(名前なし)", name], Bold}}, iTKVPLParts[c["PrivacyLevel"]], iTKVLayerParts[c["Layer"]]], 12], $iTKVWidth],
    With[{t = StringRiffle[DeleteCases[{iTKVCount[n], iTKVSpan[c], iTKVTagText[c["Tags"], 6], Lookup[$iTKVEdgeStatusName, c["Status"], ""]}, ""], "  "]}, If[t === "", Nothing, Pane[iTKVGrayText[t], $iTKVWidth]]],
    If[c["Text"] === "", Nothing, Pane[iTKVText[Join[{c["Text"]}, If[TrueQ[c["Stale"]], {{" (古い要約)", 10, $iTKVGray}}, {}]], 11], $iTKVWidth]]}, Spacings -> 0.3],
  If[c["Members"] === {} && left <= 0, Nothing, Column[{iTKVHeadText["要素"], If[c["Members"] === {}, Nothing, iTKVCardRows[v, c["Members"]]],
    If[left <= 0, Nothing, Row[{iTKVGrayText["ほか " <> ToString[left] <> " 件 (いまは " <> ToString[from + 1] <> "〜" <> ToString[from + c["Read"]] <> " 件目)"],
      If[from > 0, iTKVBtn["前へ", iTKVCardPage[v, "Previous"]], Nothing], If[from + c["Read"] < n, iTKVBtn["続き", iTKVCardPage[v, "Next"]], Nothing]}, " "]]}, Spacings -> 0.5]],
  If[c["Sets"] === {}, Nothing, Column[{iTKVHeadText["属する集合"], iTKVSetsGrid[v, c["Sets"]], iTKVMoreText[c["MoreSets"]]}, Spacings -> 0.5]],
  If[c["Links"] === {} && c["MoreLinks"] === 0, Nothing, Column[{iTKVHeadText["つながるもの"], If[c["Links"] === {}, Nothing, iTKVCardRows[v, c["Links"]]], iTKVMoreText[c["MoreLinks"]]}, Spacings -> 0.5]],
  Which[TrueQ[c["Unread"]], iTKVGrayText["属する集合とつながるものを読めなかった。"], c["Members"] === {} && c["Sets"] === {} && c["Links"] === {} && c["MoreLinks"] === 0 && left <= 0, iTKVGrayText["要素もつながりも、この段には無い。"], True, Nothing]}]];

(* 窓の枠の PL。いま画面に出ているものの最大: カードが出ている間は、カードと見出しの手前のノート (一覧は描かない)。現在地が出ている間は 1.0 (仕様 13) *)
iTKVStatePL[s_] := Max[With[{c = iTKVCardOf[s]}, If[c === None, iTKVPL[Lookup[s, "PL", 1.]], Max[iTKVPL[Lookup[c, "PL", 1.]], iTKVPL[Lookup[s, "FrontPL", 1.]]]]], If[Lookup[s, "Where", None] === None, 0., 1.], iTKVPL[iTKVChat["PL", 0., s]]];
iTKVLost[vid_] := With[{v = vid}, Column[{iTKVPara["この窓の中身はもう無い (カーネルが起動し直されたか、開いた窓が多すぎた)。"], If[iTKVKindOf[v] === "Where", iTKVBtn["現在地", iTKVWhere[v]], iTKVBtn["読み直す", iTKVUpdate[v]]]}]];
(* 所有者の直接の評価でないとき (提案コードが、殻の Dynamic の中身を取り出して評価したとき) に出す 1 行。状態は読まない *)
iTKVNotShown[vid_] := With[{v = vid}, Column[{iTKVPara["この表示は、所有者の直接の操作のときだけ出る。"], iTKVBtn["表示し直す", iTKVShowAgain[v]]}]];
iTKVShowAgain[vid_] := If[iTKVGate["Direct"] === None, iTKVRestoreField[]; iTKVRedraw[]];
(* Dynamic が呼ぶのはこれだけ。主体を見てから状態を読む *)
iTKVBody[vid_] := If[iTKVGate["Direct"] =!= None, iTKVNotShown[vid], iTKVBodyOf[vid]];
iTKVBodyOf[vid_] := With[{s = iTKVGet[vid]}, Which[
  ! iTKVOkQ[s], iTKVLost[vid],
  s["Kind"] === "Where", iTKVFrame[iTKVWhereBody[vid, s], iTKVStatePL[s]],
  True, iTKVFrame[Column[{iTKVHeader[vid, s], iTKVMessages[vid, s], iTKVBand[vid, s], iTKVChat["Body", Nothing, vid, s], Sequence @@ With[{c = iTKVCardOf[s]}, If[c === None, iTKVLists[vid, s], iTKVCardView[vid, s, c]]]}, Spacings -> 0.9], iTKVStatePL[s]]]];
iTKVDynamic[vid_] := With[{v = vid}, Dynamic[$iTKVDraw; iTKVBody[v], TrackedSymbols :> {$iTKVDraw}, DynamicEvaluationTimeout -> 30]];

(* 検索欄。Dynamic は入力の途中の文字を置くだけで、計算しない。欄を外から書き換えるとき ([×]・式の "Query"・iTKVRestoreField) だけ $iTKVField を変える *)
If[! IntegerQ[$iTKVField], $iTKVField = 0];
iTKVDraft[vid_] := If[iTKVGate["Direct"] =!= None, $iTKVFieldStale = True; "", iTKVStr[Lookup[Replace[iTKVGet[vid], None -> <||>], "Draft", ""]]];
iTKVSetDraft[vid_, x_] := Which[! StringQ[x], Null,
  iTKVGate["Direct"] === None, KeyDropFrom[$iTKVMissed, vid]; iTKVPut[vid, <|"Draft" -> x|>],
  KeyExistsQ[$iTKVStore, vid], $iTKVMissed[vid] = "Pending"; iTKVRedrawLater[];];
(* 外側の "MouseDown": 手放したパレットの欄は打てないので、クリックが欄に渡る前に、打てる状態に戻す (Preemptive = FE が処理の終わりを待つ。実機ではまだ確かめていない)。
   マウスが乗っただけでは戻さない (True に戻した時点で、ノートからキーを取りうる) *)
iTKVSearchRow[vid_] := With[{v = vid}, Row[{
  EventHandler[EventHandler[InputField[Dynamic[$iTKVField; iTKVDraft[v], (iTKVSetDraft[v, #]) &, TrackedSymbols :> {$iTKVField}], String, ContinuousAction -> True, FieldSize -> 24, FieldHint -> "語で探す", BoxID -> $iTKVFieldId],
    {"ReturnKeyDown" :> iTKVHold[iTKVSearch[v]]}, Method -> "Queued"],
    {"MouseDown" :> iTKVArm[v]}, Method -> "Preemptive", PassEventsDown -> True],
  iTKVBtn["検索", iTKVSearch[v]], iTKVBtn["×", iTKVClear[v]]}, " "]];
(* チャットの欄の行は検索欄のすぐ下。本体の Dynamic はいつも 2 番目 *)
iTKVShell[vid_] := With[{row = iTKVChat["Row", None, vid]}, Column[{If[row === None, iTKVSearchRow[vid], Column[{iTKVSearchRow[vid], row}, Spacings -> 0.5]], iTKVDynamic[vid]}, Spacings -> 0.8]];

(* ---------------- 窓 ---------------- *)
(* 手前のノートの右隣。余白が足りなければ画面の右端。g = {WindowMargins, WindowSize} (純関数) *)
iTKVPlace[{{{l_?NumericQ, r_?NumericQ}, {_, t_?NumericQ}}, {w_?NumericQ, _}}, width_] := {If[r >= width + 8, {Round[l + w + 4], Automatic}, {Automatic, 4}], {Automatic, Max[0, Round[t]]}};
iTKVPlace[_, _] := {{Automatic, 4}, {Automatic, 40}};
iTKVViewIdOf[w_] := With[{t = iTKVAssoc[iTKVField[Replace[w, Except[_Association] -> <||>], "TheKG"]]}, If[t === None, None, Lookup[t, "ViewId", None]]];
(* その viewId の開いている窓 | None *)
iTKVFindWindow[vid_] := With[{all = iTKVFE["Windows"], nb = Lookup[Replace[iTKVGet[vid], None -> <||>], "Window", None]},
  If[MemberQ[all, nb], nb, SelectFirst[all, iTKVViewIdOf[iTKVFE["Read", #]] === vid &, None]]];
(* viewId ごとに 1 枚: もう開いていれば (open)、それを使う (位置を変えない)。普通の窓は後ろに隠れていることがあるので、一度前に出す
   (入力先は、この後の iTKVRun の終わりに作業ノートへ戻る) *)
iTKVShowWindow[vid_, kind_String, open_] := Module[{nb = open, front},
  If[nb === None, front = iTKVFrontNotebook[];
    nb = iTKVFE[kind, iTKVShell[vid], "the KG", {"SourceVault" -> {"TheKG" -> {"Role" -> "Assist", "ViewId" -> vid, "Opts" -> Normal[iTKVGet[vid]["Opts"]]}}}, {$iTKVWidth + 60, 720},
      iTKVPlace[If[front === None, None, iTKVFE["Place", front]], $iTKVWidth + 60]],
    If[kind === "Window", iTKVFE["Select", nb]]];
  If[MatchQ[nb, _NotebookObject], iTKVPut[vid, <|"Window" -> nb|>]; nb, $Failed]];

iTKVBadAssist[o_] := Which[
  ! StringQ[o["Query"]], "Query", ! MemberQ[{"c", "l"}, o["Tier"]], "Tier",
  ! (o["Classes"] === All || (MatchQ[o["Classes"], {__String}] && SubsetQ[Keys[$iTKVClassName], o["Classes"]])), "Classes",
  ! MatchQ[o["PerClass"], {_Integer?NonNegative, _Integer?NonNegative}], "PerClass", ! MemberQ[{"Template", "Direct"}, o["LinkMode"]], "LinkMode",
  ! MemberQ[{"Palette", "Document", False}, o["Window"]], "Window", True, None];
SourceVaultTheKGAssistView[opts___] := Module[{o = iTKVOpts[$iTKVAssistOptions, {opts}], bad, gate, direct, vid, given = {None, "", None}, nb, old, open},
  If[! AssociationQ[o], Return[o]];
  If[(bad = iTKVBadAssist[o]) =!= None, Return[iTKVBadArg[bad]]];
  If[(gate = iTKVGate["Owner"]) =!= None, Return[gate]];
  If[o["Window"] =!= False, Which[
    TrueQ[iTKVFE["Talking"]], Return[<|"Status" -> "Failed", "Reason" -> "Busy"|>],
    ! TrueQ[iTKVFE["Ready"]], Return[<|"Status" -> "NoFrontEnd", "Hint" -> "窓を作れない。\"Window\" -> False なら式を返す。"|>]]];
  (* 所有者の承認で動くコードは窓を開くだけ。開いている窓を読むのは、所有者が [更新] を押したとき *)
  direct = iTKVGate["Direct"] === None;
  (* 式の View は所有者の直接の評価にだけ返す。式の中のボタンと Dynamic は、取り出して評価できる *)
  If[! direct && o["Window"] === False, Return[iTKVGate["Direct"]]];
  vid = iTKVViewId["Assist", KeyTake[o, {"Classes", "PerClass", "LinkMode", "Window"}]];
  open = iTKVHold[iTKVSweep[]; If[o["Window"] === False, None, iTKVFindWindow[vid]]]; old = iTKVGet[vid];
  (* 所有者がもう開いている View は、承認で動くコードからは変えない (段 c で人に見せている窓が段 l になり、次の [更新] で高いものが出るため) *)
  If[! direct && open =!= None, Return[open]];
  (* 所有者の View の状態を追い出さない *)
  If[! direct && ! iTKVOkQ[old] && Length[$iTKVStore] >= $iTKVStoreMax, Return[<|"Status" -> "Failed", "Reason" -> "TooManyViews", "Hint" -> "所有者の View の中身がもう " <> ToString[$iTKVStoreMax] <> " 個あり、開くと 1 つ消える。所有者が SourceVaultTheKGAssistView[] を直接評価すれば開ける。"|>]];
  (* 段を渡していなければ、開いている View の段のまま。状態が消えていて分からなければ低い側 *)
  If[direct && ! MemberQ[Flatten[{opts}][[All, 1]], "Tier"], Which[iTKVOkQ[old], o["Tier"] = old["Tier"], open =!= None, o["Tier"] = "c"]];
  iTKVPut[vid, Join[iTKVBlank["Assist", o], If[iTKVOkQ[old], KeyTake[old, {"Focus", "FrontNb", "Window"}], <||>]]]; KeyDropFrom[$iTKVMissed, vid]; $iTKVField++; iTKVRedraw[];
  iTKVHold[
    (* 窓を作る前に観測する (作った窓が入力先になりうる) *)
    If[direct, given = iTKVObserveOr[iTKVGet[vid]["Focus"], iTKVGet[vid]["FrontNb"]]];
    nb = If[o["Window"] === False, None, iTKVShowWindow[vid, If[o["Window"] === "Document", "Window", "Palette"], open]];
    If[direct, iTKVRun[vid, {"Entry", CreateUUID[]}, iTKVUpdateNow[vid, given]], iTKVRedraw[]]];
  Which[o["Window"] === False, iTKVShell[vid], nb === $Failed, <|"Status" -> "Failed", "Reason" -> "NoWindow"|>, True, nb]];

(* ================================================================
   9. 現在地の帯 (仕様 17.2)
   ================================================================ *)

(* [現在地]: 観測し直して推定する。exclude を付けた呼び直しは同じ焦点で行う。何も保存しない *)
iTKVWhereNow[vid_, exclude_List : {}, again : (True | False) : False] := Module[{s = iTKVGet[vid], f, why = "", w},
  {f, why} = If[again, {s["WhereFocus"], ""}, Most[iTKVObserveOr[s["Focus"], None]]];
  w = If[AssociationQ[f], iTKVCore["Where", f["Seeds"], "Tier" -> s["Tier"], "Exclude" -> exclude], <|"Status" -> "NoFocus"|>];
  iTKVPut[vid, <|"Where" -> If[AssociationQ[w] && MemberQ[{"OK", "NoSeeds"}, Lookup[w, "Status", ""]], KeyTake[w, {"Certainty", "TopByType", "Alternatives", "Descent", "Point", "Reason"}],
      <|"Certainty" -> "Unknown", "Reason" -> {Switch[iTKVReasonOf[w], "NoFocus", "見るノートが無い", "NotBuilt", "the KG がまだ構築されていない", _, Lookup[$iTKVFailText, iTKVReasonOf[w], iTKVReasonOf[w]]]}|>],
    "WhereFocus" -> f, "Exclude" -> exclude, "Fix" -> None, "Note" -> why|>]];
iTKVWhere[vid_] := iTKVRun[vid, {"Where"}, iTKVPut[vid, $iTKVNoWhere]; iTKVWhereNow[vid]];
iTKVWhyToggle[vid_] := iTKVRun[vid, {"Why", CreateUUID[]}, iTKVPut[vid, <|"WhereOpen" -> ! TrueQ[iTKVGet[vid]["WhereOpen"]]|>]];
iTKVNotHere[vid_] := iTKVRun[vid, {"NotHere"}, iTKVTimed[vid, "Fix", <||>, $iTKVFixSeconds]];
(* id = 選んだ別の場所、None = どれでもない。選ばれなかったものを外して呼び直す (その場の表示だけで、記録も学習もしない) *)
iTKVFixTo[vid_, id_] := iTKVRun[vid, {"Fix", id}, Module[{s = iTKVGet[vid], ids},
  ids = Cases[Lookup[Join[Take[Lookup[s["Where"], "Descent", {}], UpTo[1]], Lookup[s["Where"], "Alternatives", {}]], "Id"], _String];
  If[AssociationQ[s["WhereFocus"]], iTKVWhereNow[vid, Union[s["Exclude"], DeleteCases[ids, id]], True]]]];

(* 推定 → {印, 1 行} (純関数) *)
$iTKVPlaceTypes = {"Project", "Graph", "Thread", "Topic", "Series", "Business", "Collection"};
iTKVPlaceName[r_] := iTKVTypeLabel[r["Type"]] <> "『" <> iTKVShort[Lookup[r, "Label", ""], 40] <> "』";
iTKVWhereText[w_] := Module[{d = Lookup[w, "Descent", {}], p = Lookup[w, "Point", None], top = Lookup[w, "TopByType", <||>], first, rest},
  If[! MemberQ[{"Sure", "Roughly"}, Lookup[w, "Certainty", "Unknown"]] || d === {}, Return[{"", "現在地は分からない: " <> iTKVShort[First[Lookup[w, "Reason", {}], "手がかりが足りない"], 120]}]];
  first = StringRiffle[Join[iTKVPlaceName /@ d, If[AssociationQ[p], {"「" <> iTKVShort[Lookup[p, "Label", ""], 40] <> "」"}, {}]], " › "];
  rest = Select[Lookup[top, $iTKVPlaceTypes, None], AssociationQ[#] && ! MemberQ[#["Type"] & /@ d, #["Type"]] &];
  {If[w["Certainty"] === "Sure", "●", "◐"], If[w["Certainty"] === "Sure", "", "だいたい: "] <> StringRiffle[Prepend[iTKVPlaceName /@ Take[rest, UpTo[3]], first], " ／ "]}];

iTKVBand[vid_, s_] := With[{w = s["Where"], v = vid}, If[! AssociationQ[w], Nothing, Module[{t = iTKVWhereText[w], known, alts},
  known = First[t] =!= ""; alts = Select[Lookup[w, "Alternatives", {}], AssociationQ];
  Framed[Column[{
    iTKVPara[If[known, First[t] <> " ", ""] <> Last[t], $iTKVWidth - 20],
    Row[{iTKVBtn[If[TrueQ[s["WhereOpen"]], "理由を閉じる", "理由"], iTKVWhyToggle[v]], If[known, iTKVBtn["ここではない", iTKVNotHere[v]], Nothing]}, " "],
    If[TrueQ[s["WhereOpen"]], iTKVGrayText[StringRiffle[iTKVShort[#, 200] & /@ Lookup[w, "Reason", {}], "\n"]], Nothing],
    If[known && iTKVLiveQ[s["Fix"]], Column[Append[Map[With[{i = #["Id"]}, iTKVBtn[iTKVPlaceName[#], iTKVFixTo[v, i]]] &, Take[alts, UpTo[3]]], iTKVBtn["どれでもない", iTKVFixTo[v, None]]], Spacings -> 0.2], Nothing]}, Spacings -> 0.4],
    FrameStyle -> GrayLevel[0.8], Background -> RGBColor[0.95, 0.97, 1], RoundingRadius -> 4, FrameMargins -> 6]]]];
iTKVWhereBody[vid_, s_] := With[{v = vid}, Column[{
  Row[{iTKVBtn["現在地", iTKVWhere[v]], If[TrueQ[s["Busy"]], Style["計算中…", 11, Bold, $iTKVWarn], Nothing]}, "  "],
  If[s["Note"] === "", Nothing, iTKVPara[s["Note"], $iTKVWidth, $iTKVWarn]],
  If[s["Phase"] === "Failed" && ! TrueQ[s["Busy"]] && ! AssociationQ[s["Where"]], iTKVPara[iTKVEmptyText["Failed", s]], Nothing], iTKVBand[v, s]}, Spacings -> 0.5]];

$iTKVWhereOptions = {"Tier" -> "l"};
SourceVaultTheKGWhereView[opts___] := Module[{o = iTKVOpts[$iTKVWhereOptions, {opts}], gate = iTKVGate["Direct"], vid, old},
  If[! AssociationQ[o], Return[o]];
  If[! MemberQ[{"c", "l"}, o["Tier"]], Return[iTKVBadArg["Tier"]]];
  If[gate =!= None, Return[gate]];
  vid = iTKVViewId["Where", o];
  iTKVHold[iTKVSweep[]];
  iTKVPut[vid, iTKVBlank["Where", Join[Association[$iTKVAssistOptions], o]]];
  iTKVHold[iTKVRun[vid, {"Entry", CreateUUID[]}, iTKVWhereNow[vid]]];
  iTKVDynamic[vid]];

(* ================================================================
   10. 登録 (仕様 20): 契約・承認ヘッド・機密ヘッド。core の口を使い、core か privacy の層が無ければ何もしない
   ================================================================ *)
$iTKVPublic = <|"Module" -> "SourceVault_thekgview.wl",
  "View" -> {"SourceVaultTheKGAssistView", "SourceVaultTheKGOpen", "SourceVaultTheKGStatusView", "SourceVaultTheKGWhereView"},
  "Result" -> {"SourceVaultTheKGFocus"},
  "None" -> {
    {"SourceVaultTheKGFocusResolve", "Reads the attributes of a window that the caller gave; it reads nothing else."},
    {"SourceVaultTheKGBuildAsync", "Starts the build in a separate process; returns a state and the id of the job."}},
  "Approval" -> {"SourceVaultTheKGBuildAsync"},
  (* 開いている窓とノートブックのパス *)
  "Confidential" -> {{"SourceVaultTheKGFocus", 1.0}}|>;
iTKVRegister[] := If[iTKVDef[SourceVault`TheKGPrivate`iTKGRegisterPublic],
  (* 提案されたコードが、呼び先の表を所有者の承認なしに書き換えないように *)
  If[iTKVDef[NBAccess`NBRegisterApprovalSetSymbols], NBAccess`NBRegisterApprovalSetSymbols[{"$iTKVFE", "$iTKVCoreNames", "$iTKVOpeners", "$iTKVLater", "$iTKVChatPort"}]];
  SourceVault`TheKGPrivate`iTKGRegisterPublic[$iTKVPublic], None];
Quiet @ Check[iTKVRegister[], Null];

End[];

EndPackage[];
