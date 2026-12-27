(* ::Package:: *)

(* ============================================================
   SourceVault_privacy.wl -- privacy 伝達の正準層 (watermark / 宣言 / 監査 / 適合テスト)

   This file is encoded in UTF-8.
   Load via: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_privacy.wl"]]

   背景 (2026-07-21):
     SourceVaultMailSearchIndexView の出力セルが機密マークされない事象の調査で、
     privacy が「値」ではなく「セル」に付き、伝達経路が「入力セルのテキスト正規表現」に
     依存していることが判明した。別名 (例: ユーザー定義の `その他のメール`)・変数・Map・
     ClaudeEval など間接が一枚挟まると必ず落ちる。

     旧来の 3 層:
       (1) ClaudeCode`Confidential[] -> 評価セルは同期マーク、出力セルは 4.5 秒
           ポーリング 1 本 (落ちると無言で終わる)
       (2) SourceVaultMarkConfidentialViewCells -> 入力セルのテキスト正規表現
           (別名では原理的に一致しない)
       (3) NBAccess の機密生成ヘッド表 -> 登録は maildb の 13 個 + Cerezo 1 個のみ

   本モジュールの方針:
     P1 伝達はテキストではなく「評価スコープの透かし (watermark)」で行う。
        私的データを読む関数は必ず SourceVaultNotePrivacy を通る。以降の
        セルマークは透かし由来なので、別名・変数・Map を挟んでも必ず伝わる。
     P2 Max 伝搬・fail-closed。判定不能は $SourceVaultPrivacyDefaultLevel (0.85)。
        レベルは上げるだけで、下げない (non-decreasing)。
     P3 View 系 (UI オブジェクトを返す関数) は返り値自体に赤枠 + PL バッジを焼き込む。
        セルマークが race で落ちても視認できる二重防御。Core 系 (生データを返す
        関数) は値を変えず透かしのみ (下流計算を壊さない)。
     P4 「形式を守っているか」は機械チェックする:
          - 静的: 呼び出しグラフで私的ストアに到達する public 関数が
            privacy 宣言 Class->"Private" を持つか (SourceVaultPrivacyAudit)
          - 動的: 合成データの PL を入れて出力側の観測 PL >= 入力 PL か
            (SourceVaultPrivacyConformanceTest)
     P5 新規 public 関数は必ずレビュー済み一覧に載っていなければならない
        (fail-closed)。載っていなければ監査 FAIL -> コミット拒否。

   依存方向: SourceVault -> NBAccess (弱結合)。NBAccess/claudecode 未ロードでも
   透かしと監査は動く (セルマークだけ no-op になる)。

   非衝突方針: private helper は SourceVault`PrivacyPrivate` 文脈。
   ============================================================ *)

BeginPackage["SourceVault`"]

(* ---- 1. 評価スコープ透かし (runtime) ---- *)
SourceVaultNotePrivacy::usage =
  "SourceVaultNotePrivacy[pl] は現在の評価に PrivacyLevel pl を記録する (Max 伝搬)。\n" <>
  "私的データを読む関数は必ずこれを通ること。戻り値は clip 後の pl。\n" <>
  "FE があり pl >= $SourceVaultPrivacyMarkThreshold なら、評価セルを即座に機密マークし、\n" <>
  "出力セルは CellObject 同一性ベースの遅延マーカーに登録する (index 依存なし)。";

SourceVaultNotePrivacyOf::usage =
  "SourceVaultNotePrivacyOf[data] は data (Association / リスト / snapshot 群) から\n" <>
  "PrivacyLevel を収集して最大値を SourceVaultNotePrivacy へ渡す。\n" <>
  "\"PrivacyLevel\" キー、\"Derived\" -> \"PrivacyLevel\"、URI envelope の PrivacyLevel を見る。\n" <>
  "1 件でも数値が取れない要素があれば fail-closed で $SourceVaultPrivacyDefaultLevel 扱い。\n" <>
  "空リストは 0.0 (何も読んでいない)。戻り値は記録した最大 PL。";

SourceVaultEvaluationPrivacy::usage =
  "SourceVaultEvaluationPrivacy[] は現在の評価スコープで記録された PrivacyLevel の最大値を返す。";

SourceVaultResetEvaluationPrivacy::usage =
  "SourceVaultResetEvaluationPrivacy[] は評価スコープの透かしを 0.0 に戻す (テスト用)。";

SourceVaultWithPrivacyScope::usage =
  "SourceVaultWithPrivacyScope[expr] は透かしを Block して expr を評価し、\n" <>
  "<|\"Value\" -> 結果, \"Privacy\" -> スコープ内の最大 PL|> を返す (HoldFirst)。\n" <>
  "適合テストと入れ子呼び出しの計測に使う。外側の透かしは Max で更新される。";

SourceVaultPrivateResult::usage =
  "SourceVaultPrivateResult[expr, pl] は Core 系 (生データを返す関数) の正準 exit。\n" <>
  "pl を記録しセルをマークしたうえで expr をそのまま返す (値の形は変えない)。";

SourceVaultPrivateView::usage =
  "SourceVaultPrivateView[expr, pl] は View 系 (UI オブジェクトを返す関数) の正準 exit。\n" <>
  "pl を記録しセルをマークし、pl >= 閾値なら SourceVaultPrivate[expr, pl] で包んで返す\n" <>
  "(赤枠 + PL バッジ表示)。データを返す Core 系には使わないこと (返り値の形が変わるため。\n" <>
  "Core 系は SourceVaultPrivateResult)。\n" <>
  "$SourceVaultPrivacyViewBadge = False でバッジのみ無効化できる (透かしは常に有効)。";

SourceVaultPrivate::usage =
  "SourceVaultPrivate[expr, pl] は privacy ラベル付きの表示ラッパ。値の隣に PL を持ち、\n" <>
  "赤枠 + \"機密 / Confidential PrivacyLevel x.xx\" バッジとして表示される。\n" <>
  "中身は SourceVaultPrivacyUnwrap で取り出せる。セルマークが race で落ちても\n" <>
  "機密であることが必ず視認できる二重防御。";

SourceVaultPrivacyUnwrap::usage =
  "SourceVaultPrivacyUnwrap[x] は SourceVaultPrivate ラッパを剥がして中身を返す\n" <>
  "(ラッパでなければそのまま返す)。構造を検査するテスト/下流コード用。";

SourceVaultPrivacyLevelOf::usage =
  "SourceVaultPrivacyLevelOf[x] は SourceVaultPrivate ラッパの PL を返す (無ければ Missing)。";

SourceVaultMarkEvaluationPrivacyCells::usage =
  "SourceVaultMarkEvaluationPrivacyCells[nb] は透かし由来の未処理マークを流し込む backstop。\n" <>
  "入力セルのテキストは一切見ない。NBMakeContextPacket フック等から呼ぶ。\n" <>
  "戻り値はマークしたセルの記述リスト。";

SourceVaultPendingPrivacyMarks::usage =
  "SourceVaultPendingPrivacyMarks[] は未処理の出力セルマーク要求一覧を返す (診断用)。";

$SourceVaultPrivacyMarkThreshold::usage =
  "$SourceVaultPrivacyMarkThreshold はセル機密マークの閾値 (既定 0.5、以上でマーク)。";

$SourceVaultPrivacyCellEpilog::usage =
  "$SourceVaultPrivacyCellEpilog が True (既定) のとき、SourceVaultNotePrivacy は評価中の入力セルに\n" <>
  "CellEpilog :> SourceVaultMarkEvaluationPrivacyCells[] を付け、評価完了後 (出力セルが存在する時点) に\n" <>
  "出力セルのマークを確実に流す。ScheduledTask による遅延 flush が走らない環境の保険。";

$SourceVaultPrivacyDefaultLevel::usage =
  "$SourceVaultPrivacyDefaultLevel は PL 判定不能時の fail-closed 既定値 (0.85)。";

$SourceVaultPrivacyViewBadge::usage =
  "$SourceVaultPrivacyViewBadge が True (既定) のとき View 系の返り値に赤枠 + PL バッジを焼き込む。";

(* ---- 2. 宣言レジストリ ---- *)
SourceVaultDeclarePrivacySource::usage =
  "SourceVaultDeclarePrivacySource[name, spec] は私的データの一次ストア (読み出し口) を宣言する。\n" <>
  "spec: <|\"Level\" -> 0.85, \"Readers\" -> {\"シンボル名\"...}, \"Description\" -> _|>。\n" <>
  "Readers に挙げた関数へ (呼び出しグラフ上で) 到達する public 関数は\n" <>
  "Class -> \"Private\" の privacy 契約を持たねばならない (SourceVaultPrivacyAudit)。";

SourceVaultPrivacySources::usage =
  "SourceVaultPrivacySources[] は宣言済みの私的ストア表を返す。";

SourceVaultRegisterPrivacyContract::usage =
  "SourceVaultRegisterPrivacyContract[symbolName, spec] は関数の privacy 契約を登録する。\n" <>
  "spec: <|\"Class\" -> \"Private\"|\"Public\"|\"Internal\",\n" <>
  "        \"Level\" -> Automatic|数値 (Private の宣言上限。Automatic はデータ由来),\n" <>
  "        \"Exit\" -> \"View\"|\"Result\"|\"Head\"|\"None\",\n" <>
  "        \"Sources\" -> {私的ストア名...}, \"Note\" -> _|>。\n" <>
  "Class の意味: Private = 私的データを出力に載せる / Public = 載せない (公開値のみ) /\n" <>
  "Internal = 非 user-facing の内部関数。";

SourceVaultPrivacyContract::usage =
  "SourceVaultPrivacyContract[symbolName] は登録済み privacy 契約を返す。無ければ Missing。";

SourceVaultPrivacyContracts::usage =
  "SourceVaultPrivacyContracts[] は登録済み privacy 契約表を返す。";

SourceVaultDeclareModulePrivacy::usage =
  "SourceVaultDeclareModulePrivacy[file, spec] はモジュール単位の既定を宣言する。\n" <>
  "spec: <|\"DefaultClass\" -> \"Internal\", \"Sources\" -> {...}, \"Note\" -> _|>。\n" <>
  "個別契約が無い symbol はこの既定が適用される。";

SourceVaultModulePrivacyDeclarations::usage =
  "SourceVaultModulePrivacyDeclarations[] はモジュール宣言表を返す。";

(* ---- 3. 監査 ---- *)
SourceVaultPrivacyAudit::usage =
  "SourceVaultPrivacyAudit[opts] は privacy 形式の遵守を検査する。\n" <>
  "\"Mode\" -> \"Runtime\" (既定): ロード済み SourceVault シンボルの呼び出しグラフを作り、\n" <>
  "  私的ストアに到達する public 関数が Class->\"Private\" を宣言しているかを検査する\n" <>
  "  (未宣言 = \"UndeclaredLeak\")。\n" <>
  "\"Mode\" -> \"Source\": .wl ソースの ::usage を数えて、レビュー済み一覧に無い\n" <>
  "  新規 public シンボルを \"Unreviewed\" として報告する (headless / コミットゲート用)。\n" <>
  "\"Files\" -> Automatic | {パス...}、\"Directory\" -> Automatic。\n" <>
  "戻り値 <|\"Status\" -> \"OK\"|\"Failed\", \"Mode\", \"UndeclaredLeak\", \"Unreviewed\",\n" <>
  "        \"MissingExit\", \"Counts\"|>。";

SourceVaultPrivacyCallGraph::usage =
  "SourceVaultPrivacyCallGraph[] は SourceVault` 系シンボルの参照グラフ\n" <>
  "<|シンボル名 -> {参照しているシンボル名...}|> を DownValues/SubValues/OwnValues から作る。";

SourceVaultPrivacyReachesSource::usage =
  "SourceVaultPrivacyReachesSource[symbolName] は symbolName が呼び出しグラフ上で\n" <>
  "どの私的ストアに到達するかを返す (到達経路つき)。";

SourceVaultPrivacyReviewedSymbols::usage =
  "SourceVaultPrivacyReviewedSymbols[] はレビュー済み public シンボル一覧 (<|file -> {name..}|>) を返す。";

SourceVaultPrivacyWriteReview::usage =
  "SourceVaultPrivacyWriteReview[opts] は現在のソースの public シンボル一覧を\n" <>
  "レビュー済みファイルへ書き出す。新規シンボルを privacy 宣言したうえで実行すること。\n" <>
  "\"Directory\" -> Automatic、\"Path\" -> Automatic。";

(* ---- 4. 適合テスト ---- *)
SourceVaultRegisterPrivacyProbe::usage =
  "SourceVaultRegisterPrivacyProbe[symbolName, probe] は動的適合テスト用の probe を登録する。\n" <>
  "probe: <|\"Setup\" -> Function[level, _], \"Call\" -> Function[setupResult, _],\n" <>
  "         \"Teardown\" -> Function[setupResult, _] (省略可),\n" <>
  "         \"Levels\" -> {0.0, 1.0} (省略可)|>。\n" <>
  "Setup は「PL = level の合成データを見えるようにする」責務、Call は対象関数を呼ぶ責務。";

SourceVaultPrivacyProbes::usage =
  "SourceVaultPrivacyProbes[] は登録済み probe 表を返す。";

SourceVaultPrivacyConformanceTest::usage =
  "SourceVaultPrivacyConformanceTest[symbolName] は登録 probe を使って\n" <>
  "「入力/インポートデータの最大 PL が出力に伝わるか」を実測する。\n" <>
  "高 PL (>= 閾値) の入力では観測 PL >= 入力 PL であること、\n" <>
  "低 PL (< 閾値) の入力では観測 PL < 閾値であること (過剰マーク防止) を検査する。\n" <>
  "SourceVaultPrivacyConformanceTest[All] は登録済み全 probe を実行する。\n" <>
  "戻り値 <|\"Status\", \"Symbol\", \"Cases\" -> {...}|>。";

Begin["`PrivacyPrivate`"]

(* ============================================================
   0. 定数・低レベルユーティリティ
   ============================================================ *)

If[! NumberQ[SourceVault`$SourceVaultPrivacyMarkThreshold],
  SourceVault`$SourceVaultPrivacyMarkThreshold = 0.5];
If[! NumberQ[SourceVault`$SourceVaultPrivacyDefaultLevel],
  SourceVault`$SourceVaultPrivacyDefaultLevel = 0.85];
If[! BooleanQ[SourceVault`$SourceVaultPrivacyViewBadge],
  SourceVault`$SourceVaultPrivacyViewBadge = True];

(* 罠: iPClip[x_] の後に iPClip[_] を書くと同一パターンとみなされ定義が置き換わる
   (常に既定値 0.85 を返すようになる)。非数値の fail-closed は 1 定義の中で処理する。 *)
iPClip[x_] :=
  If[NumericQ[x], N[Clip[x, {0., 1.}]], SourceVault`$SourceVaultPrivacyDefaultLevel];

iPThreshold[] := N[SourceVault`$SourceVaultPrivacyMarkThreshold];

(* FE 有無。headless では常に False (透かしと監査だけが動く)。 *)
iPFrontEndQ[] := TrueQ[$Notebooks] && ($FrontEnd =!= Null);

iPEvalNotebook[] :=
  If[iPFrontEndQ[], Quiet @ Check[EvaluationNotebook[], $Failed], $Failed];
iPEvalCell[] :=
  If[iPFrontEndQ[], Quiet @ Check[EvaluationCell[], $Failed], $Failed];

(* FE と続けて往復する区間 (セルの印付け・出力セルの flush) の間は、claudecode の共有 tick に
   FE を触らせない (2026-11-20)。tick は ScheduledTask でメインの評価に割り込み、handler の前に
   FE probe (CurrentValue[$FrontEnd, "MachineID"]) を送る。評価が FE と往復している最中に
   それが重なると、FE とカーネルが互いを待って止まる (TimeConstrained ではリンク待ちを切れない)。
   strixhalo128 で Zelkova取得 の入口 (Zelkova の iZKNotePrivacy → ここの SourceVaultNotePrivacy)
   がこれで止まった: freeze log は tick の区切りで途切れ、FE とカーネルはどちらも CPU 0 のまま、
   Zelkova の記録・lock・chromedriver はどれも無かった (取得に入る前)。そのノートは約 1,800 セルで、
   未処理の印 1 件ごとに全セルの様式を 1 つずつ問い合わせていた (下の iPFlushEntry、同日に直した)。
   claudecode が読み込まれていれば ClaudeHoldFrontEnd (パレットのボタンと同じ数) で包み、
   無ければそのまま評価する。名前は引数で渡して毎回引き直す (直書きの Symbol["Ctx`x"] は
   一度未評価で返ると固まる、WL 15.0)。NameQ で見るのは記号を作らないため *)
SetAttributes[iPHoldFE, HoldAll];
iPHoldFE[expr_] :=
  With[{h = iPHoldFEHead["ClaudeCode`ClaudeHoldFrontEnd"]},
    If[h === None, expr, h[expr]]];
iPHoldFEHead[name_String] :=
  If[NameQ[name] && Length[DownValues @@ {Symbol[name]}] > 0, Symbol[name], None];

(* セル 1 つの様式 (FE 往復 1 回)。NBAccess`NBCellStyle と同じ読み方 (リストなら先頭)。 *)
iPCellStyleOf[c_CellObject] :=
  With[{s = Quiet @ Check[CurrentValue[c, CellStyle], ""]},
    Which[
      StringQ[s], s,
      ListQ[s] && Length[s] > 0 && StringQ[First[s]], First[s],
      True, ""]];
iPCellStyleOf[_] := "";

(* パレット型ノートブックはコントロール置き場でありコンテンツを持たないので、
   セル機密マークの対象にしない。パレットのボタンから機密 View を開くと
   EvaluationNotebook[]/EvaluationCell[] がパレット自身に解決され、パレット全体が
   赤背景に塗られていた (2026-09-01 実機報告)。機密コンテンツ自体は表示先で
   L1 バッジ (SourceVaultPrivate 赤枠) を必ず伴うので、ここで抑止しても
   機密表示が消えることはない (セルマークという副作用だけを止める)。
   CurrentValue 失敗時はマーク可扱い (マークする側へ倒す fail-safe)。 *)
iPMarkableNotebookQ[nb_NotebookObject] :=
  Quiet @ Check[CurrentValue[nb, WindowFrame] =!= "Palette", True];
iPMarkableNotebookQ[___] := False;

(* ============================================================
   1. 評価スコープ透かし
   ------------------------------------------------------------
   $svPMax は「今の評価セル」に紐づく累積最大値。CellProlog に依存せず、
   評価セル (CellObject) が変わったら遅延リセットする。headless では
   $svPScopeKey が Null のまま単調累積するので、テストは
   SourceVaultWithPrivacyScope / ResetEvaluationPrivacy で明示的に区切る。
   ============================================================ *)

If[! NumberQ[$svPMax], $svPMax = 0.];
If[! ValueQ[$svPScopeKey], $svPScopeKey = Null];

(* 現在の評価スコープ鍵: FE があれば評価セル、無ければ $Line (セル相当) *)
iPScopeKey[] :=
  With[{c = iPEvalCell[]},
    If[MatchQ[c, _CellObject], c, Null]];

iPSyncScope[] :=
  Module[{k = iPScopeKey[]},
    If[k =!= Null && k =!= $svPScopeKey,
      $svPScopeKey = k; $svPMax = 0.];
    k];

(* 2026-11-12 (文書 12 の P7): 読むときにも評価セルの切り替わりを見る。以前は $svPMax をそのまま返していたので、
   リセット (iPSyncScope) は次に SourceVaultNotePrivacy が呼ばれるまで起きなかった。機密の View (PL 1.0) を表示したセルの後で、
   別のセルから ClaudeEval / ClaudeQuery を始めると、関所への申告 (claudecode の iWebGuardContextPL) が前のセルの 1.0 を読み、
   何も読んでいない会話が「機密を読んだ会話」として始まった (外部検索が外れる)。透かしの範囲は「今の評価セル」なので、
   別のセルから読んだら 0 から始める。FE の無いカーネルでは評価セルが無く、従来どおり累積する。 *)
SourceVault`SourceVaultEvaluationPrivacy[] := (iPSyncScope[]; N[$svPMax]);

SourceVault`SourceVaultResetEvaluationPrivacy[] := ($svPMax = 0.; $svPScopeKey = Null; 0.);

SetAttributes[SourceVault`SourceVaultWithPrivacyScope, HoldFirst];
SourceVault`SourceVaultWithPrivacyScope[expr_] :=
  Module[{val, inner},
    (* 2026-11-12: 外側の範囲を、先に今の評価セルに合わせる。合わせないと、新しいセルの最初の操作がこの関数のとき、
       中で切り替わった範囲の鍵が Block の終わりで前のセルに戻り、外側への Max が前のセルの値と混ざる。 *)
    iPSyncScope[];
    inner = Block[{$svPMax = 0., $svPScopeKey = $svPScopeKey},
      val = expr;
      N[$svPMax]];
    (* 外側スコープへは Max で伝搬 (P2: 非降下) *)
    $svPMax = Max[N[$svPMax], inner];
    <|"Value" -> val, "Privacy" -> inner|>];

(* NBAccess の評価スコープ透かしへの合流 (2026-09-18)。
   LLM が提案したコードは NBAccess`NBExecuteHeldExpr の中で評価され、その結果を
   LLM に返すか (スキーマのみに落とすか) は NBAccess の透かし "EvaluationPrivacy"
   だけで決まる。SourceVault の読み取りがそこに載らないと、PL 0.85 の View / record
   が ToString のまま LLM (クラウド含む) に渡る。NBAccess は SourceVault 非依存の
   設計なので、合流はデータ層であるこちらから押し込む。NBAccess 未ロードなら何もしない。 *)
iPBridgeToNBAccess[lv_] :=
  If[Length[DownValues[NBAccess`NBNoteEvaluationPrivacy]] > 0,
    Quiet @ Check[NBAccess`NBNoteEvaluationPrivacy[lv], Null]];

SourceVault`SourceVaultNotePrivacy[pl_] :=
  Module[{lv = iPClip[pl], cell, nb},
    iPSyncScope[];
    $svPMax = Max[N[$svPMax], lv];
    iPBridgeToNBAccess[lv];
    (* FE と往復する区間は iPHoldFE で包む (claudecode の tick の FE probe と重ねない。上の注) *)
    If[lv >= iPThreshold[] && iPFrontEndQ[], iPHoldFE[
      cell = iPEvalCell[]; nb = iPEvalNotebook[];
      If[MatchQ[cell, _CellObject] && MatchQ[nb, _NotebookObject] &&
          iPMarkableNotebookQ[nb],
        (* 入力セルは同期でマーク (確実に効く)。評価の出力の置き換え (Inc4) が入っているときは、出どころ "Evaluation" も書く *)
        Quiet @ Check[iPMarkCellObject[nb, cell, lv, If[iPSealOnQ[], "Evaluation", Automatic]], Null];
        (* 出力セルは CellObject 同一性ベースの遅延マーカーへ登録 *)
        Quiet @ Check[iPRegisterPending[nb, cell, lv], Null];
        iPFlushStale[cell];
        (* 評価完了後に flush する正規路は CellEpilog。これが張れたときは
           0.4 秒ポーリングの ScheduledTask を動かさない。長い評価 (初期化 で
           10 秒超) の最中、tick ごとに Cells[nb]/CurrentValue の FE 往復が
           走って本評価と取り合い、「実行中のまま終わらない」症状になっていた
           (2026-10-06 実機報告)。epilog を張れない環境だけ従来の遅延タスクに戻す。 *)
        If[! TrueQ[Quiet @ Check[iPArmEpilog[nb, cell], False]],
          Quiet @ Check[iPScheduleFlush[], Null]]]]];
    lv];
SourceVault`SourceVaultNotePrivacy[___] :=
  SourceVault`SourceVaultNotePrivacy[SourceVault`$SourceVaultPrivacyDefaultLevel];

(* ---- データから PL を収集 (fail-closed) ---- *)

(* 1 要素の PL: 明示キー -> Derived -> URI envelope の順。数値が無ければ既定 (0.85)。 *)
iPLevelOfElement[x_] :=
  Which[
    NumericQ[x], iPClip[x],
    AssociationQ[x],
      Module[{p},
        p = Lookup[x, "PrivacyLevel", Missing[]];
        If[! NumericQ[p],
          p = Lookup[Replace[Lookup[x, "Derived", <||>],
                Except[_Association] -> <||>], "PrivacyLevel", Missing[]]];
        If[NumericQ[p], iPClip[p], SourceVault`$SourceVaultPrivacyDefaultLevel]],
    True, SourceVault`$SourceVaultPrivacyDefaultLevel];

iPMaxLevelOf[data_] :=
  Which[
    data === {} || data === <||>, 0.,
    ListQ[data], If[data === {}, 0., Max[iPLevelOfElement /@ data]],
    AssociationQ[data] && KeyExistsQ[data, "PrivacyLevel"], iPLevelOfElement[data],
    AssociationQ[data] && KeyExistsQ[data, "Derived"], iPLevelOfElement[data],
    AssociationQ[data], If[Length[data] === 0, 0., Max[iPLevelOfElement /@ Values[data]]],
    True, SourceVault`$SourceVaultPrivacyDefaultLevel];

SourceVault`SourceVaultNotePrivacyOf[data_] :=
  SourceVault`SourceVaultNotePrivacy[iPMaxLevelOf[data]];

(* ============================================================
   2. セルマーク (CellObject 同一性ベース)
   ------------------------------------------------------------
   旧 iDeferOutputMark は「入力セル index + 1」を 4.5 秒ポーリングしていた。
   index はセル挿入で簡単にずれ、1 本落ちると無言で終わる。ここでは
   - CellObject を鍵にして index ずれの影響を受けない
   - 入力セルに続く Output/Print/Message を「次の入力セルまで」全部マークする
   - 監視窓を広げ、backstop (NBMakeContextPacket フック) からも flush できる
   - PL は上げるだけ (non-decreasing)
   ============================================================ *)

If[! ListQ[$svPPending], $svPPending = {}];
If[! BooleanQ[$svPFlushScheduled], $svPFlushScheduled = False];

(* CellObject -> Cells[nb] 上の index。見つからなければ 0。 *)
iPCellIndex[nb_NotebookObject, cell_CellObject] :=
  Module[{cells = Quiet @ Check[Cells[nb], $Failed]},
    If[! ListQ[cells], Return[0]];
    iPIndexIn[cells, cell]];
iPCellIndex[___] := 0;

(* Cells[nb] で取った一覧の中の位置。無ければ 0。 *)
iPIndexIn[cells_List, cell_CellObject] :=
  With[{pos = FirstPosition[cells, cell, Missing["NotFound"], {1}]},
    If[MatchQ[pos, {_Integer?Positive}], First[pos], 0]];
iPIndexIn[___] := 0;

(* セルの現在 PL (タグ由来)。取れなければ 0。 *)
iPCellCurrentLevel[nb_NotebookObject, idx_Integer] :=
  If[Length[DownValues[NBAccess`NBCellPrivacyLevel]] === 0, 0.,
    With[{v = Quiet @ Check[NBAccess`NBCellPrivacyLevel[nb, idx], 0.]},
      If[NumericQ[v], N[v], 0.]]];
iPCellCurrentLevel[___] := 0.;

(* 単一セルを PL でマーク。既存 PL 以下なら何もしない (非降下)。
   origin は PL の出どころ ("Evaluation" | "Derived")。Automatic なら書かない (今までの印付け。文書 16 の Inc4 の切り替えが False のとき) *)
iPMarkCellIndex[nb_NotebookObject, idx_Integer, lv_?NumericQ, origin_ : Automatic] :=
  Module[{cur},
    If[idx < 1, Return[False]];
    If[Length[DownValues[NBAccess`NBMarkCellConfidential]] === 0, Return[False]];
    cur = iPCellCurrentLevel[nb, idx];
    If[cur >= lv, Return[False]];
    Quiet @ Check[If[origin === Automatic, NBAccess`NBMarkCellConfidential[nb, idx, lv],
      NBAccess`NBMarkCellConfidential[nb, idx, lv, "PLOrigin" -> origin]], Null];
    True];
iPMarkCellIndex[___] := False;

iPMarkCellObject[nb_NotebookObject, cell_CellObject, lv_?NumericQ, origin_ : Automatic] :=
  Module[{idx},
    Quiet @ Check[NBAccess`NBInvalidateCellsCache[nb], Null];
    idx = iPCellIndex[nb, cell];
    iPMarkCellIndex[nb, idx, lv, origin]];
iPMarkCellObject[___] := False;

(* ---- 評価の出力を置物に替える (文書 16 の Inc4、2026-12-09) ----
   SourceVault_nbenc.wl の切り替え $SourceVaultNBEncReplaceOutputs (既定 False) が True のときだけ動く。False の間は今までと同じ (印だけ)。
   替えるのは評価の終わり (CellEpilog) の流し込みからだけ ($svPSealContext)。0.4 秒後のタスクと、次の評価のついでの流し込み
   (iPFlushStale) は今までどおり印だけを付ける (タスク・Dynamic から FE のセルを書き換えない。文書 16 の R1)。
   替えられなかった出力 (書き込みの失敗・始める前の保管先など) には、出どころ "Derived" の印を付ける (Doctor の検出が数える) *)
If[! BooleanQ[$svPSealContext], $svPSealContext = False];
iPSealOnQ[] := TrueQ[SourceVault`$SourceVaultNBEncReplaceOutputs] &&
  Length[DownValues[SourceVault`SourceVaultNBEncSealOutputCell]] > 0;
(* 評価した入力が暗号化したセル (置物) か (2026-12-20、文書 16 の 11.42 節)。置物なら、透かしが 0.95 未満でも出力の置き換えを尋ねる。
   替えるかどうか (段 2 の置物か・保管先) は SourceVault_nbenc.wl が決める *)
iPEncryptedInputQ[nb_NotebookObject, idx_Integer] :=
  StringQ[Quiet @ Check[NBAccess`NBCellGetTaggingRule[nb, idx, {"SourceVault", "NBEnc", "CellUUID"}], None]];
iPEncryptedInputQ[___] := False;
(* 出力セル 1 つ: 置物に替えられたら True。替えなかったら印を付け、付けたら True。
   input は、透かしが 0.95 未満で、評価した入力が置物のときの、その入力のセルの番号 (ほかは 0) *)
iPSealOrMarkOutput[nb_NotebookObject, cells_List, i_Integer, lv_?NumericQ, input_Integer : 0] :=
  Module[{on = iPSealOnQ[], r},
    If[on && TrueQ[$svPSealContext] && (lv >= 0.95 || input > 0),
      (* セルは NBAccess のセルの番号で渡す (flush の前に NBAccess のキャッシュを捨てたので、cells の位置と同じ) *)
      r = Quiet @ Check[If[lv >= 0.95, SourceVault`SourceVaultNBEncSealOutputCell[nb, i, lv],
        SourceVault`SourceVaultNBEncSealOutputCell[nb, i, lv, input]], $Failed];
      If[AssociationQ[r] && Lookup[r, "Status", ""] === "Replaced", Return[True]]];
    iPMarkCellIndex[nb, i, lv, If[on, "Derived", Automatic]]];

iPRegisterPending[nb_NotebookObject, cell_CellObject, lv_?NumericQ] :=
  Module[{hit},
    (* 既定値を {0} にしていたため、未登録時に {0} が {_Integer} に一致して
       $svPPending[[0, "Level"]] への代入で失敗し、要求が一度も登録されなかった
       (= 出力セルが決して赤くならない)。2026-09-11 実機で判明。 *)
    hit = FirstPosition[$svPPending, e_Association /; Lookup[e, "Cell", Null] === cell,
      Missing["NotFound"], {1}];
    If[MatchQ[hit, {_Integer?Positive}],
      With[{i = First[hit]},
        $svPPending[[i, "Level"]] = Max[$svPPending[[i, "Level"]], lv]],
      AppendTo[$svPPending,
        <|"Notebook" -> nb, "Cell" -> cell, "Level" -> lv,
          "At" -> AbsoluteTime[], "Marked" -> 0|>]];
    Length[$svPPending]];
iPRegisterPending[___] := 0;

SourceVault`SourceVaultPendingPrivacyMarks[] := $svPPending;

(* 入力セルに属する出力セル群 (次の Input/Code/ClaudeInput セルの手前まで) をマークする。
   マークできた出力セル数を返す。 *)
iPFlushEntry[entry_Association] :=
  Module[{nb, cell, lv, cells, idx, marked = 0, style, input = 0},
    nb = Lookup[entry, "Notebook", Null];
    cell = Lookup[entry, "Cell", Null];
    lv = Lookup[entry, "Level", SourceVault`$SourceVaultPrivacyDefaultLevel];
    If[! MatchQ[nb, _NotebookObject] || ! MatchQ[cell, _CellObject], Return[0]];
    Quiet @ Check[NBAccess`NBInvalidateCellsCache[nb], Null];
    cells = Quiet @ Check[Cells[nb], $Failed];
    If[! ListQ[cells], Return[0]];
    idx = iPIndexIn[cells, cell];
    If[idx < 1, Return[0]];
    (* 入力セル自身も念のため (同期マークが落ちていた場合の保険) *)
    iPMarkCellIndex[nb, idx, lv, If[iPSealOnQ[], "Evaluation", Automatic]];
    (* 2026-12-20: 入力が置物かは 1 回だけ、置き換えてよい流し込みで透かしが 0.95 未満のときだけ読む (FE との往復を増やさない) *)
    If[lv < 0.95 && TrueQ[$svPSealContext] && iPSealOnQ[] && iPEncryptedInputQ[nb, idx], input = idx];
    (* 評価セルの出力は必ず直後に連続する。Output/Print/Message 以外が現れたら
       そこで打ち切る (無関係なセルを巻き込んで機密化しないため)。
       2026-11-20: 様式は直後のセルから 1 つずつ読む (iPCellStyleOf)。以前は NBAccess`NBCellStyle
       を使い、これは初回に全セルの様式を 1 つずつ FE に問い合わせてキャッシュする。flush の前に
       キャッシュを捨てるので、約 1,800 セルのノートでは要求 1 件ごとに 1,800 回 FE と往復していた
       (評価の終わりの CellEpilog で毎回、未処理が残っていれば次の評価の入口でも)。
       隠れた FE の合成ノート (1,800 セル) で、入口が 0.14 秒 → 他のセルの未処理 1 件で 1.4〜2.1 秒。
       その往復の最中に claudecode の tick の FE probe が重なって FE が止まった (iPHoldFE の注) *)
    (* 2026-12-09 (文書 16 の Inc4): Echo の出力も評価の出力として扱う (以前はそこで打ち切っていた)。
       置き換えが入っているときは、評価の終わりの流し込みでは出力を置物に替える (iPSealOrMarkOutput)。
       置き換えでそのセルの CellObject は変わるが、ほかのセルの CellObject と並びの位置は変わらない (書き込みの口が NBAccess のキャッシュを捨てる) *)
    Do[
      style = iPCellStyleOf[cells[[i]]];
      If[MemberQ[{"Output", "Print", "Message", "MSG", "Echo"}, style],
        If[iPSealOrMarkOutput[nb, cells, i, lv, input], marked++],
        Break[]],
      {i, idx + 1, Length[cells]}];
    marked];
iPFlushEntry[_] := 0;

(* 出力セルを待つ上限秒数。出力は通常 1 秒以内に現れる。抑制評価 (末尾 ;) では
   永遠に現れないので、この秒数で諦めて破棄する (無限ポーリング防止)。 *)
If[! NumberQ[$svPPendingTTL], $svPPendingTTL = 20.];

(* ---- CellEpilog による確実な flush ----
   出力セルは評価が終わるまで存在しないので、カーネル側からは「評価完了後」に
   マークするしかない。ScheduledTask (iPScheduleFlush) は FE/セッション状態に
   よっては走らず「入力セルだけ赤い」状態になる (2026-09-11 実機報告: Zelkova の
   学生リスト[4] の Dataset 出力)。入力セルの CellEpilog は FE が評価完了後に
   カーネルへ送る後処理で、そのとき出力セルは既に挿入済み。ここから flush する。
   同一セルへの SetOptions は 1 回だけ (FE 往復の節約)。 *)
If[! BooleanQ[SourceVault`$SourceVaultPrivacyCellEpilog],
  SourceVault`$SourceVaultPrivacyCellEpilog = True];
If[! MatchQ[$svPEpilogArmed, _CellObject], $svPEpilogArmed = Null];

iPArmEpilog[nb_NotebookObject, cell_CellObject] :=
  Which[
    ! TrueQ[SourceVault`$SourceVaultPrivacyCellEpilog], False,
    cell === $svPEpilogArmed, True,   (* 既に武装済み: 同じセルへ SetOptions しない *)
    True,
      TrueQ @ Quiet @ Check[
        SetOptions[cell, CellEpilog :> SourceVault`SourceVaultMarkEvaluationPrivacyCells[]];
        $svPEpilogArmed = cell; True,
        False]];
iPArmEpilog[___] := False;

(* 前の評価で出力セルが取れなかった要求を、次の評価のついでに流す。
   そのときには前の出力セルは既に存在するので、タイマーに頼らずに済む。
   NotePrivacy は 1 回の 初期化 で何十回も呼ばれるため、FE 往復が増えないよう
   「他セルの未処理がある」ときだけ、かつ 2 秒に 1 回までに絞る。 *)
If[! NumberQ[$svPLastStaleFlush], $svPLastStaleFlush = 0.];

iPFlushStale[cell_] :=
  Module[{now = AbsoluteTime[]},
    If[$svPPending === {} || now - $svPLastStaleFlush < 2., Return[Null]];
    If[AnyTrue[$svPPending,
        MatchQ[Lookup[#, "Cell", Null], _CellObject] && Lookup[#, "Cell", Null] =!= cell &],
      $svPLastStaleFlush = now;
      Quiet @ Check[iPFlushPending[], Null]]];

(* そのセルの評価がまだ終わっていないか (FE 往復 1 回、約 0.2 ミリ秒。順番待ちも True、CellEpilog の時点では False)。
   複数行のセルでは、最後の行が終わるまで True。セルが無い・読めないときは False *)
iPCellBusyQ[cell_CellObject] :=
  TrueQ[Quiet @ Check[Lookup[Developer`CellInformation[cell], "Evaluating", False], False]];
iPCellBusyQ[___] := False;

(* 未処理要求を流す。期限切れの要求は破棄する。
   2026-12-27: 評価がまだ終わっていないセルの要求は、印が付いても期限が過ぎても捨てない。評価の途中の流し込み
   (前のセルの要求が残っているときの iPFlushStale、NBMakeContextPacket のフック、0.4 秒のタスク) が、その時点の Print に
   印を付けて (または 20 秒を過ぎて) 要求を捨てていたので、評価の終わりに現れる Output に印が付かなかった
   ("Marked" は、それまでに印を付けた数。評価が終わっていて 1 つでも付いていれば、もう待たない)
   (再現: test codes/SourceVault_privacy_midflush_fe_test.wls) *)
iPFlushPending[] :=
  Module[{now = AbsoluteTime[], results = {}, keep = {}},
    If[$svPPending === {}, Return[{}]];
    Scan[
      Function[e,
        Module[{m = Quiet @ Check[iPFlushEntry[e], 0], done},
          If[IntegerQ[m] && m > 0,
            AppendTo[results,
              <|"Cell" -> Lookup[e, "Cell", Null], "Level" -> Lookup[e, "Level", 0.],
                "MarkedOutputs" -> m|>]];
          (* 出力セルがまだ無い / 途中なら監視を続ける。期限切れは破棄 *)
          done = Lookup[e, "Marked", 0] + If[IntegerQ[m], m, 1];
          If[(done === 0 && now - Lookup[e, "At", now] < $svPPendingTTL) || iPCellBusyQ[Lookup[e, "Cell", Null]],
            AppendTo[keep, Append[e, "Marked" -> done]]]]],
      $svPPending];
    $svPPending = keep;
    results];

(* flush の定期実行。タスクの積み上がりを避けるため 1 本だけ走らせ、
   未処理が残っている限り自分で次の一発を予約する (maildb と同じ one-shot
   ScheduledTask[expr, {t}] イディオム。{t, n} 形式は「t 秒後と n 秒後」の意味に
   なってしまうので使わない)。 *)
iPScheduleFlush[] :=
  If[! iPFrontEndQ[] || TrueQ[$svPFlushScheduled], Null,
    $svPFlushScheduled = True;
    Quiet @ Check[
      SessionSubmit[ScheduledTask[iPFlushTick[], {0.4}]],
      $svPFlushScheduled = False]];

(* 2026-12-16: 割り込まれた側の評価が FE へ書いている途中 (外側が CallFrontEnd) なら、この回は流し込まずに次の回へ回す。
   途中で FE を呼ぶと、カーネルは返事を、FE は書きかけの式の残りを待って、どちらも進まない (claudecode.wl の
   iClaudeFETalkingQ の注。再現: test codes/fe_write_interrupt_test.wls)。未処理の要求は残るので、印は次の回に付く *)
iPFETalkingQ[] := IntersectingQ[Stack[], {MathLink`CallFrontEnd, MathLink`CallFrontEndHeld}];
iPFlushTick[] :=
  Quiet @ Check[
    (If[! iPFETalkingQ[], iPFlushPending[]];
     If[$svPPending === {},
       $svPFlushScheduled = False,
       (* 2026-12-27: 評価が長引いて要求が期限より長く残っているときは、間隔を空ける (FE との往復を増やさない) *)
       Quiet @ Check[
         With[{t = If[AnyTrue[$svPPending, AbsoluteTime[] - Lookup[#, "At", 0.] < $svPPendingTTL &], 0.4, 2.]},
           SessionSubmit[ScheduledTask[iPFlushTick[], {t}]]],
         $svPFlushScheduled = False]]),
    $svPFlushScheduled = False];

(* CellEpilog から呼ばれる flush も FE と往復するので iPHoldFE で包む (2026-11-20)。
   2026-12-09 (文書 16 の Inc4): ここ (評価の終わり) の流し込みだけが、評価の出力を置物に替えてよい ($svPSealContext)。
   置き換えが入っているときは、流したノートブックの保留の置物 (暗号化できなかった出力) を、鍵の組の準備ができていればもう一度暗号化する *)
SourceVault`SourceVaultMarkEvaluationPrivacyCells[nb_NotebookObject] := iPHoldFE[iPEpilogFlush[]];
SourceVault`SourceVaultMarkEvaluationPrivacyCells[] := iPHoldFE[iPEpilogFlush[]];
iPEpilogFlush[] := Module[{on = iPSealOnQ[], nbs, res},
  (* Lookup[{}, ...] は既定値を返すので、要求ごとに取り出す *)
  nbs = If[on, DeleteDuplicates[Cases[Append[Cases[$svPPending, e_Association :> Lookup[e, "Notebook", Null]], iPEvalNotebook[]], _NotebookObject]], {}];
  res = Block[{$svPSealContext = True}, iPFlushPending[]];
  If[on && Length[DownValues[SourceVault`SourceVaultNBEncRetryPending]] > 0,
    Scan[Quiet @ Check[SourceVault`SourceVaultNBEncRetryPending[#, "OnlyIfReady" -> True], Null] &, nbs]];
  res];

(* ============================================================
   3. 正準 exit
   ============================================================ *)

SourceVault`SourceVaultPrivateResult[expr_, pl_] :=
  (SourceVault`SourceVaultNotePrivacy[pl]; expr);
SourceVault`SourceVaultPrivateResult[expr_] :=
  SourceVault`SourceVaultPrivateResult[expr, SourceVault`$SourceVaultPrivacyDefaultLevel];

iPBadge[expr_, lv_?NumericQ] :=
  Framed[
    Column[{
      Row[{
        Style["\[WarningSign] ", FontColor -> RGBColor[0.75, 0.1, 0.1], FontSize -> 13],
        Style["\:6a5f\:5bc6 / Confidential  PrivacyLevel " <>
            ToString[NumberForm[N[lv], {3, 2}]],
          FontColor -> RGBColor[0.75, 0.1, 0.1], FontSize -> 11,
          FontWeight -> Bold, FontFamily -> "Segoe UI"]}],
      expr}, Spacings -> 0.6],
    Background -> RGBColor[1, 0.94, 0.94],
    FrameStyle -> RGBColor[0.75, 0.1, 0.1],
    FrameMargins -> 8, RoundingRadius -> 4];

(* 表示ラッパ。Format 定義なので値の構造は SourceVaultPrivate[payload, pl] のまま残り、
   Unwrap で決定的に剥がせる (生の Framed で包むと剥がし方が場当たりになる)。 *)
Format[SourceVault`SourceVaultPrivate[e_, pl_]] := iPBadge[e, pl];

SourceVault`SourceVaultPrivacyUnwrap[SourceVault`SourceVaultPrivate[e_, _]] := e;
SourceVault`SourceVaultPrivacyUnwrap[x_] := x;

SourceVault`SourceVaultPrivacyLevelOf[SourceVault`SourceVaultPrivate[_, pl_]] := pl;
SourceVault`SourceVaultPrivacyLevelOf[_] := Missing["NoPrivacyLabel"];

SourceVault`SourceVaultPrivateView[expr_, pl_] :=
  Module[{lv = iPClip[pl]},
    SourceVault`SourceVaultNotePrivacy[lv];
    Which[
      lv < iPThreshold[], expr,
      ! TrueQ[SourceVault`$SourceVaultPrivacyViewBadge], expr,
      (* 二重包みしない (冪等) *)
      MatchQ[expr, SourceVault`SourceVaultPrivate[_, _]], expr,
      True, SourceVault`SourceVaultPrivate[expr, lv]]];
SourceVault`SourceVaultPrivateView[expr_] :=
  SourceVault`SourceVaultPrivateView[expr, SourceVault`$SourceVaultPrivacyDefaultLevel];

(* ============================================================
   4. 宣言レジストリ
   ============================================================ *)

If[! AssociationQ[$svPSources], $svPSources = <||>];
If[! AssociationQ[$svPContracts], $svPContracts = <||>];
If[! AssociationQ[$svPModules], $svPModules = <||>];

$svPClasses = {"Private", "Public", "Internal"};
$svPExits = {"View", "Result", "Head", "None"};

SourceVault`SourceVaultDeclarePrivacySource[name_String, spec_Association] :=
  ($svPSources[name] = <|
     "Name" -> name,
     "Level" -> iPClip[Lookup[spec, "Level", SourceVault`$SourceVaultPrivacyDefaultLevel]],
     "Readers" -> Select[Replace[Lookup[spec, "Readers", {}], Except[_List] -> {}], StringQ],
     "Description" -> Lookup[spec, "Description", ""]|>;
   $svPSources[name]);

SourceVault`SourceVaultPrivacySources[] := $svPSources;

SourceVault`SourceVaultRegisterPrivacyContract[sym_String, spec_Association] :=
  Module[{class, exit},
    class = Lookup[spec, "Class", "Internal"];
    If[! MemberQ[$svPClasses, class],
      Return[Failure["InvalidPrivacyClass",
        <|"MessageTemplate" -> "Class must be one of Private/Public/Internal.",
          "Symbol" -> sym, "Class" -> class|>]]];
    exit = Lookup[spec, "Exit", If[class === "Private", "Result", "None"]];
    If[! MemberQ[$svPExits, exit], exit = "None"];
    (* Public/Internal と宣言しながら私的ストアへ到達する関数は、なぜ出力に
       データが載らないのかを "NoDataFlow" に理由で書かねばならない (fail-closed。
       理由なしは監査 FAIL)。 *)
    $svPContracts[sym] = <|
      "Symbol" -> sym, "Class" -> class, "Exit" -> exit,
      "Level" -> Lookup[spec, "Level", Automatic],
      "Sources" -> Select[Replace[Lookup[spec, "Sources", {}], Except[_List] -> {}], StringQ],
      "Module" -> Lookup[spec, "Module", Missing["NotSet"]],
      "NoDataFlow" -> Lookup[spec, "NoDataFlow", Missing["NotSet"]],
      "Note" -> Lookup[spec, "Note", ""]|>;
    $svPContracts[sym]];

SourceVault`SourceVaultRegisterPrivacyContract[sym_String, class_String] :=
  SourceVault`SourceVaultRegisterPrivacyContract[sym, <|"Class" -> class|>];

SourceVault`SourceVaultPrivacyContract[sym_String] :=
  Lookup[$svPContracts, sym, Missing["NoPrivacyContract", sym]];

SourceVault`SourceVaultPrivacyContracts[] := $svPContracts;

SourceVault`SourceVaultDeclareModulePrivacy[file_String, spec_Association] :=
  ($svPModules[file] = <|
     "Module" -> file,
     "DefaultClass" -> Lookup[spec, "DefaultClass", "Internal"],
     "Sources" -> Select[Replace[Lookup[spec, "Sources", {}], Except[_List] -> {}], StringQ],
     "Note" -> Lookup[spec, "Note", ""]|>;
   $svPModules[file]);

SourceVault`SourceVaultModulePrivacyDeclarations[] := $svPModules;

(* ============================================================
   5. 呼び出しグラフと静的監査 (Runtime mode)
   ============================================================ *)

$svPContexts = {"SourceVault`", "SourceVault`Private`",
  "SourceVault`ContractsPrivate`", "SourceVault`WiringPrivate`",
  "SourceVault`PrivacyPrivate`"};

(* SourceVault` 系の全シンボル名 (public + Private/PrivacyPrivate 等の下位文脈)。
   罠: SourceVault` が $ContextPath に載っていると Names["SourceVault`*"] は
   短縮名 (文脈なし) を返す。iPRefsOf が返すのは完全名なので、そのままだと
   グラフの節点名が食い違い BFS が 1 歩も進まない (監査が常に OK になる)。
   ここで文脈を付け直して完全名に正規化する。 *)
iPAllSourceVaultSymbols[] :=
  DeleteDuplicates @ Flatten @ Map[
    Function[ctx,
      (ctx <> Last[StringSplit[#, "`"]]) & /@ Names[ctx <> "*"]],
    $svPContexts];

iPShortName[full_String] := Last[StringSplit[full, "`"]];

(* 1 シンボルが参照する SourceVault 系シンボルの短縮名リスト。
   NBAccess.wl:6906 と同じ Cases イディオム (Unevaluated で名前だけ取る)。 *)
(* 罠: DownValues/SubValues/OwnValues は HoldAll。ローカル変数を渡すと
   そのローカル変数自身の定義 (=空) を見てしまう。With で実シンボルを
   本体へ字句的に注入すること。 *)
iPRefsOf[full_String] :=
  Quiet @ Check[
    With[{sym = Symbol[full]},
      DeleteDuplicates @ Cases[
        {DownValues[sym], SubValues[sym], OwnValues[sym]},
        s_Symbol /; StringStartsQ[Context[Unevaluated[s]], "SourceVault`"] :>
          Context[Unevaluated[s]] <> SymbolName[Unevaluated[s]],
        {0, Infinity}, Heads -> True]],
    {}];

SourceVault`SourceVaultPrivacyCallGraph[] :=
  Module[{syms},
    syms = iPAllSourceVaultSymbols[];
    Association[Function[s, s -> iPRefsOf[s]] /@ syms]];

(* 私的ストアの Readers (短縮名) -> full 名の集合 *)
iPSourceReaderFullNames[graph_Association] :=
  Module[{short, all = Keys[graph]},
    short = DeleteDuplicates @ Flatten[Lookup[#, "Readers", {}] & /@ Values[$svPSources]];
    Association @ Map[
      Function[nm,
        nm -> Select[all, iPShortName[#] === nm &]],
      short]];

(* full 名 -> ストア名 の逆引き (readerMap から 1 回だけ作る) *)
iPReaderIndex[readerMap_Association] :=
  Association @ Flatten[
    Function[nm, (# -> nm) & /@ Lookup[readerMap, nm, {}]] /@ Keys[readerMap]];

(* full 名 -> 到達可能な私的ストア名の集合 (BFS、深さ制限つき) *)
iPReachSources[graph_Association, readerOf_Association, start_String, maxDepth_Integer] :=
  Module[{seen = <|start -> True|>, frontier = {start}, hits = {}, d = 0, next},
    While[frontier =!= {} && d < maxDepth,
      next = {};
      Scan[
        Function[f,
          Scan[
            Function[r,
              If[KeyExistsQ[readerOf, r], AppendTo[hits, readerOf[r]]];
              If[! KeyExistsQ[seen, r], seen[r] = True; AppendTo[next, r]]],
            Lookup[graph, f, {}]]],
        frontier];
      frontier = next; d++];
    DeleteDuplicates[hits]];

SourceVault`SourceVaultPrivacyReachesSource[sym_String] :=
  Module[{graph = SourceVault`SourceVaultPrivacyCallGraph[], readerOf, full},
    readerOf = iPReaderIndex[iPSourceReaderFullNames[graph]];
    full = If[StringContainsQ[sym, "`"], sym, "SourceVault`" <> sym];
    <|"Symbol" -> sym,
      "Sources" -> iPReachSources[graph, readerOf, full, 8]|>];

(* public シンボル = SourceVault` 直下かつ ::usage を持つ (= 明示 export)。
   罠: MessageName は HoldFirst なので MessageName[Symbol[full], "usage"] は
   Symbol::usage を見てしまう。ToExpression で名前から直接評価する。 *)
iPPublicSymbolQ[full_String] :=
  StringStartsQ[full, "SourceVault`"] &&
  ! StringContainsQ[StringDrop[full, StringLength["SourceVault`"]], "`"] &&
  Quiet @ Check[
    With[{m = ToExpression[full <> "::usage"]},
      StringQ[m] && StringLength[m] > 0],
    False];

iPEffectiveClass[shortName_String] :=
  Module[{c = Lookup[$svPContracts, shortName, Missing[]]},
    If[AssociationQ[c], Lookup[c, "Class", "Internal"], Missing["Undeclared"]]];

Options[SourceVault`SourceVaultPrivacyAudit] = {
  "Mode" -> "Runtime", "Files" -> Automatic, "Directory" -> Automatic,
  "MaxDepth" -> 8};

SourceVault`SourceVaultPrivacyAudit[opts : OptionsPattern[]] :=
  Switch[OptionValue["Mode"],
    "Source", iPAuditSource[opts],
    _, iPAuditRuntime[opts]];

iPAuditRuntime[opts : OptionsPattern[SourceVault`SourceVaultPrivacyAudit]] :=
  Module[{graph, readerOf, publics, leaks = {}, missingExit = {}, undeclared = {},
      maxDepth = OptionValue[SourceVault`SourceVaultPrivacyAudit, {opts}, "MaxDepth"]},
    graph = SourceVault`SourceVaultPrivacyCallGraph[];
    readerOf = iPReaderIndex[iPSourceReaderFullNames[graph]];
    publics = Select[Keys[graph], iPPublicSymbolQ];
    Scan[
      Function[full,
        Module[{short = iPShortName[full], reach, class},
          reach = iPReachSources[graph, readerOf, full, maxDepth];
          class = iPEffectiveClass[short];
          Which[
            reach === {}, Null,
            MissingQ[class],
              AppendTo[leaks,
                <|"Symbol" -> short, "Sources" -> reach, "Reason" -> "Undeclared"|>],
            class =!= "Private" &&
              ! StringQ[Lookup[Lookup[$svPContracts, short, <||>], "NoDataFlow", Missing[]]],
              AppendTo[leaks,
                <|"Symbol" -> short, "Sources" -> reach,
                  "Reason" -> "DeclaredAs" <> class <> "WithoutNoDataFlowReason"|>],
            class =!= "Private",   (* 理由付きの明示例外 *)
              Null,
            True,
              If[Lookup[Lookup[$svPContracts, short, <||>], "Exit", "None"] === "None",
                AppendTo[missingExit,
                  <|"Symbol" -> short, "Sources" -> reach|>]]];
          If[MissingQ[class] && reach === {}, AppendTo[undeclared, short]]]],
      publics];
    <|"Status" -> If[leaks === {}, "OK", "Failed"],
      "Mode" -> "Runtime",
      "UndeclaredLeak" -> leaks,
      "MissingExit" -> missingExit,
      "Unreviewed" -> {},
      "Counts" -> <|"Public" -> Length[publics], "Declared" -> Length[$svPContracts],
        "Sources" -> Length[$svPSources], "UndeclaredNoLeak" -> Length[undeclared]|>|>];

(* ---- Source mode: headless / コミットゲート用 ---- *)

iPSourceDirectory[dirOpt_] :=
  Which[
    StringQ[dirOpt] && DirectoryQ[dirOpt], dirOpt,
    True,
      With[{d = Quiet @ Check[DirectoryName[$svPThisFile], ""]},
        If[StringQ[d] && DirectoryQ[d], d, Directory[]]]];

iPSourceFiles[dir_String] :=
  Sort @ Select[FileNames["SourceVault*.wl", dir], ! StringContainsQ[#, "_info"] &];

(* ファイル内の export シンボル名 (Sym::usage の宣言)。
   行頭だけでなく `"...";Sym::usage` のような同一行連結も拾う。 *)
iPExportedSymbolsOfFile[path_String] :=
  Quiet @ Check[
    Module[{text},
      text = Import[path, "Text", CharacterEncoding -> "UTF-8"];
      If[! StringQ[text], Return[{}, Module]];
      Sort @ DeleteDuplicates @ Map[
        (* 前後の ";"/空白を落とし "::usage" を切り離して名前だけにする *)
        StringTrim[StringDrop[#, -StringLength["::usage"]], RegularExpression["^[;\\s]+"]] &,
        StringCases[text,
          RegularExpression["(?m)(?:^|;)[ \\t]*[A-Za-z$][A-Za-z0-9$]*::usage"]]]],
    {}];

iPReviewPath[dir_String, pathOpt_] :=
  If[StringQ[pathOpt], pathOpt,
    FileNameJoin[{dir, "SourceVault_info", "privacy", "privacy_reviewed.m"}]];

SourceVault`SourceVaultPrivacyReviewedSymbols[] :=
  Module[{dir = iPSourceDirectory[Automatic], p},
    p = iPReviewPath[dir, Automatic];
    If[! FileExistsQ[p], Return[<||>]];
    With[{r = Quiet @ Check[Get[p], <||>]},
      If[AssociationQ[r], r, <||>]]];

iPAuditSource[opts : OptionsPattern[SourceVault`SourceVaultPrivacyAudit]] :=
  Module[{dir, files, reviewed, unreviewed = {}, total = 0},
    dir = iPSourceDirectory[
      OptionValue[SourceVault`SourceVaultPrivacyAudit, {opts}, "Directory"]];
    files = With[{f = OptionValue[SourceVault`SourceVaultPrivacyAudit, {opts}, "Files"]},
      If[ListQ[f], f, iPSourceFiles[dir]]];
    reviewed = SourceVault`SourceVaultPrivacyReviewedSymbols[];
    Scan[
      Function[path,
        Module[{base = FileNameTake[path], syms, known},
          syms = iPExportedSymbolsOfFile[path];
          total += Length[syms];
          known = Replace[Lookup[reviewed, base, {}], Except[_List] -> {}];
          With[{news = Complement[syms, known]},
            If[news =!= {},
              AppendTo[unreviewed, <|"Module" -> base, "Symbols" -> news|>]]]]],
      files];
    <|"Status" -> If[unreviewed === {}, "OK", "Failed"],
      "Mode" -> "Source",
      "UndeclaredLeak" -> {},
      "MissingExit" -> {},
      "Unreviewed" -> unreviewed,
      "Counts" -> <|"Files" -> Length[files], "Exported" -> total,
        "Reviewed" -> Total[Length /@ Values[reviewed]]|>|>];

Options[SourceVault`SourceVaultPrivacyWriteReview] = {
  "Directory" -> Automatic, "Path" -> Automatic};

SourceVault`SourceVaultPrivacyWriteReview[opts : OptionsPattern[]] :=
  Module[{dir, files, p, data},
    dir = iPSourceDirectory[OptionValue["Directory"]];
    files = iPSourceFiles[dir];
    p = iPReviewPath[dir, OptionValue["Path"]];
    If[! DirectoryQ[DirectoryName[p]],
      Quiet @ CreateDirectory[DirectoryName[p], CreateIntermediateDirectories -> True]];
    data = Association @ Map[
      Function[path, FileNameTake[path] -> iPExportedSymbolsOfFile[path]], files];
    Quiet @ Check[Put[data, p], Return[Failure["PrivacyReviewWriteFailed", <|"Path" -> p|>]]];
    <|"Status" -> "Written", "Path" -> p,
      "Files" -> Length[data], "Symbols" -> Total[Length /@ Values[data]]|>];

(* ============================================================
   6. 動的適合テスト
   ------------------------------------------------------------
   「入力変数や内部でインポートするデータの PL 最大値が出力に伝わるか」を
   合成データで実測する。FE 不要 (透かしを観測する)。
   ============================================================ *)

If[! AssociationQ[$svPProbes], $svPProbes = <||>];

SourceVault`SourceVaultRegisterPrivacyProbe[sym_String, probe_Association] :=
  ($svPProbes[sym] = probe; probe);

SourceVault`SourceVaultPrivacyProbes[] := $svPProbes;

iPRunProbeCase[sym_String, probe_Association, level_?NumericQ] :=
  Module[{setup, call, teardown, ctx, res, observed, expected, ok, err = Missing[]},
    setup = Lookup[probe, "Setup", Function[l, l]];
    call = Lookup[probe, "Call", Function[c, Null]];
    teardown = Lookup[probe, "Teardown", Function[c, Null]];
    ctx = Quiet @ Check[setup[level], $Failed];
    If[ctx === $Failed,
      Return[<|"Level" -> level, "Status" -> "Error", "Reason" -> "SetupFailed"|>]];
    res = Quiet @ Check[
      SourceVault`SourceVaultWithPrivacyScope[call[ctx]],
      $Failed];
    Quiet @ Check[teardown[ctx], Null];
    If[! AssociationQ[res],
      Return[<|"Level" -> level, "Status" -> "Error", "Reason" -> "CallFailed"|>]];
    observed = Lookup[res, "Privacy", 0.];
    (* 判定:
       高 PL 入力 (>= 閾値) -> 観測 PL >= 入力 PL であること (伝達)
       低 PL 入力 (< 閾値)  -> 観測 PL < 閾値であること (過剰マーク防止) *)
    If[level >= iPThreshold[],
      expected = ">= " <> ToString[N[level]];
      ok = TrueQ[observed >= level - 1.*^-9],
      expected = "< " <> ToString[iPThreshold[]];
      ok = TrueQ[observed < iPThreshold[]]];
    <|"Level" -> N[level], "Observed" -> N[observed], "Expected" -> expected,
      "Status" -> If[ok, "Pass", "Fail"]|>];

SourceVault`SourceVaultPrivacyConformanceTest[sym_String] :=
  Module[{probe, levels, cases},
    probe = Lookup[$svPProbes, sym, Missing[]];
    If[! AssociationQ[probe],
      Return[<|"Status" -> "Skipped", "Symbol" -> sym, "Reason" -> "NoProbe",
        "Cases" -> {}|>]];
    levels = Replace[Lookup[probe, "Levels", {0.0, 1.0}], Except[_List] -> {0.0, 1.0}];
    cases = iPRunProbeCase[sym, probe, #] & /@ Select[levels, NumericQ];
    <|"Status" -> If[AllTrue[cases, Lookup[#, "Status", "Fail"] === "Pass" &],
        "Pass", "Fail"],
      "Symbol" -> sym, "Cases" -> cases|>];

SourceVault`SourceVaultPrivacyConformanceTest[All] :=
  Module[{results},
    results = SourceVault`SourceVaultPrivacyConformanceTest /@ Keys[$svPProbes];
    <|"Status" -> If[AllTrue[results, MemberQ[{"Pass", "Skipped"}, Lookup[#, "Status", "Fail"]] &],
        "Pass", "Fail"],
      "Results" -> results,
      "Counts" -> <|"Total" -> Length[results],
        "Pass" -> Count[results, r_ /; Lookup[r, "Status", ""] === "Pass"],
        "Fail" -> Count[results, r_ /; Lookup[r, "Status", ""] === "Fail"],
        "Skipped" -> Count[results, r_ /; Lookup[r, "Status", ""] === "Skipped"]|>|>];

(* ============================================================
   7. 既定の宣言 (私的ストア)
   ------------------------------------------------------------
   ここは「一次ストアの読み出し口」だけを列挙する。派生関数は呼び出しグラフで
   自動的に到達判定されるので、増えても書き足す必要はない。
   ============================================================ *)

SourceVault`SourceVaultDeclarePrivacySource["mail", <|
  "Level" -> 0.85,
  "Description" -> "\:30e1\:30fc\:30eb snapshot / \:7d22\:5f15 sidecar (\:672c\:6587\:30fb\:4ef6\:540d\:30fb\:5dee\:51fa\:4eba\:30fb\:8981\:7d04)",
  "Readers" -> {
    "SourceVaultSearchMailSnapshots", "SourceVaultMailSnapshotGet",
    "SourceVaultMailSnapshotList", "SourceVaultMailSearchIndex",
    "SourceVaultMailIndexGet", "SourceVaultMailGetBody",
    "SourceVaultMailSnapshotDecryptBody", "SourceVaultMailAttachments",
    "SourceVaultMailDerivedPending", "SourceVaultMailAgendaItems"}|>];

SourceVault`SourceVaultDeclarePrivacySource["notebook", <|
  "Level" -> 0.85,
  "Description" -> "\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:672c\:4f53\:306e\:751f\:30bb\:30eb\:5185\:5bb9 (CloudPublishable \:672a\:5ba3\:8a00\:3092\:542b\:3080)",
  "Readers" -> {"SourceVaultFindTodos"}|>];

SourceVault`SourceVaultDeclarePrivacySource["eagle", <|
  "Level" -> 0.85,
  "Description" -> "Eagle \:30e9\:30a4\:30d6\:30e9\:30ea\:306e item \:30e1\:30bf/\:6ce8\:91c8",
  (* 2026-09-01: 実在しない "SourceVaultEagleSearchItems"/"SourceVaultEagleItemGet" を
     実 reader に修正 (旧名では runtime 監査がこのソースに対して盲目だった)。
     一次読み出し口 = 各サブストアを直接読む public 関数:
     Items/Item (item メタキャッシュ + metadata.json), LibraryInfo (ライブラリ
     metadata.json = フォルダ木), Tags (tags.json), Summary (summary sidecar),
     Exif (exifindex), ExtractText (原本本文), Thumbnail (サムネイル/原本画像),
     APICall (Eagle アプリ API 直読), IngestInfo (ingest 対応表 = Name/Path 入り)。
     Search/IndexSearch/View 系は Items 経由の派生なので列挙不要
     (呼び出しグラフで自動到達判定)。 *)
  "Readers" -> {
    "SourceVaultEagleItems", "SourceVaultEagleItem",
    "SourceVaultEagleLibraryInfo", "SourceVaultEagleTags",
    "SourceVaultEagleSummary", "SourceVaultEagleExif",
    "SourceVaultEagleExtractText", "SourceVaultEagleThumbnail",
    "SourceVaultEagleAPICall", "SourceVaultEagleIngestInfo"}|>];

SourceVault`SourceVaultDeclarePrivacySource["oops", <|
  "Level" -> 0.85,
  "Description" -> "OOPS \:30b9\:30ec\:30c3\:30c9 (\:500b\:4eba\:30e1\:30e2/\:5b66\:5185\:60c5\:5831)",
  (* 2026-09-01: 実在しない "SourceVaultOops*" を実名 (OOPS 大文字) に修正。
     旧名では runtime 監査がこのソースに対して盲目だった。 *)
  "Readers" -> {"SourceVaultOOPSSearchThreads", "SourceVaultOOPSThread"}|>];

SourceVault`SourceVaultDeclarePrivacySource["llmlog", <|
  "Level" -> 0.85,
  "Description" -> "LLM \:5b9f\:884c\:30ed\:30b0 digest (\:30d7\:30ed\:30f3\:30d7\:30c8\:672c\:6587\:3092\:542b\:307f\:3046\:308b)",
  (* 2026-09-01: 実在しない "SourceVaultLLMLogSearch"/"SourceVaultLLMLogGet" を
     実 reader に修正 (旧名では runtime 監査がこのソースに対して盲目だった)。
     llmlog の内部文脈 SourceVault`PrivateLLMLog` は監査グラフ ($svPContexts) の
     外なので、内部ヘルパー経由でストアを直接読む public 関数を漏れなく列挙する:
     Sessions/SessionGet (rollup digest + summary sidecar),
     SessionTranscript (生 transcript local/mirror), SessionDigest (生 JSONL -> digest)。
     SessionSearch/View/Summary 系は上記 public 経由の派生。LogStatus/Mirror は
     ストアを読むが返すのは件数のみ (データ非搬送) なので reader 扱いしない。 *)
  "Readers" -> {
    "SourceVaultClaudeCodeSessions", "SourceVaultClaudeCodeSessionGet",
    "SourceVaultClaudeCodeSessionTranscript", "SourceVaultClaudeCodeSessionDigest"}|>];

(* ============================================================
   7b. 既定の関数宣言 (横断表)
   ------------------------------------------------------------
   規約: 新しいモジュールは「自分のモジュール内で」自分の関数を登録すること
   (SourceVault_maildb.wl の iSVMDRegisterPrivacyContracts が手本)。
   ここに置くのは、まだ自前登録を持たない既存モジュール分の暫定表。
   自前登録に移した関数はここから削除してよい (登録は冪等・後勝ち)。

   2026-07-21 の初回監査 (SourceVaultPrivacyAudit["Mode"->"Runtime"]) が
   検出した「私的ストアへ到達するのに未宣言だった public 関数」41 件を分類した。

   Class -> "Private"          : 私的データが出力に載る。正準 exit を通す義務あり。
   Class -> "Internal"/"Public": 載らない。理由を "NoDataFlow" に必ず書く
                                 (書かないと監査 FAIL = fail-closed)。
   ============================================================ *)

iPDeclareMany[class_String, exitOrReason_String, entries_List] :=
  Scan[
    Function[e,
      SourceVault`SourceVaultRegisterPrivacyContract[First[e],
        Join[
          <|"Class" -> class, "Module" -> Last[e]|>,
          If[class === "Private",
            <|"Exit" -> exitOrReason|>,
            <|"NoDataFlow" -> exitOrReason|>]]]],
    entries];

(* ---- Private: 表示オブジェクトを返す (バッジ付き exit を通すべきもの) ---- *)
iPDeclareMany["Private", "View", {
  {"SourceVaultRoutineAgendaView", "SourceVault_routineplan.wl"},
  {"SourceVaultRoutineGanttView", "SourceVault_routineplan.wl"},
  {"SourceVaultRoutineLoadView", "SourceVault_routineplan.wl"},
  {"SourceVaultMailThreadPanel", "SourceVault_maildb.wl"},
  {"SourceVaultMailRowActions", "SourceVault_maildb.wl"},
  {"SourceVaultMailSessionSuggestView", "SourceVault_mailsuggest.wl"}}];

(* ---- Private: 生データ/連想を返す (透かしのみ。値の形は変えない) ---- *)
iPDeclareMany["Private", "Result", {
  {"SourceVaultRoutineAgendaData", "SourceVault_routineplan.wl"},
  {"SourceVaultMailAgendaItems", "SourceVault_mailagenda.wl"},
  {"SourceVaultMailForNotebook", "SourceVault_mailagenda.wl"},
  {"SourceVaultFindTodos", "SourceVault.wl"},
  {"SourceVaultExtractAllMail", "SourceVault_maildb.wl"},
  {"SourceVaultMailToGenericRecord", "SourceVault_mailstructure.wl"},
  {"SourceVaultMailRecordsForStructuring", "SourceVault_mailstructure.wl"},
  {"SourceVaultRunPrimaryRoute", "SourceVault_promptrouter.wl"},
  {"SourceVaultExecutePromptRoute", "SourceVault_promptrouter.wl"}}];

(* ---- Private: ノートブック/ウィンドウを開く (egress は開いた先の NB 側) ---- *)
iPDeclareMany["Private", "Head", {
  {"SourceVaultMailAgendaOpen", "SourceVault_mailagenda.wl"},
  {"SourceVaultMailThreadWindow", "SourceVault_maildb.wl"},
  {"SourceVaultMailReplyDraft", "SourceVault_maildb.wl"},
  {"SourceVaultMailOpenReplyNotebook", "SourceVault_maildb.wl"},
  {"SourceVaultMailOpenAttachment", "SourceVault_maildb.wl"},
  (* MCP は別 egress。承認/scope gate は universal MCP access 層が持つが、
     privacy 分類としては「私的データを外へ出す」= Private が正しい。 *)
  {"SourceVaultMCPCallTool", "SourceVault_mcp.wl"},
  {"SourceVaultMCPDispatch", "SourceVault_mcp.wl"}}];

(* ---- Internal: 取込み/派生生成パイプライン。返すのは件数と状態のみ ---- *)
iPDeclareMany["Internal",
  "\:53d6\:8fbc\:307f/\:6d3e\:751f\:751f\:6210\:30d1\:30a4\:30d7\:30e9\:30a4\:30f3\:3002\:672c\:6587\:3092\:8aad\:3080\:304c\:8fd4\:308a\:5024\:306f <|Status, Count|> \:7b49\:306e\:96c6\:8a08\:306e\:307f\:3002", {
  {"SourceVaultMailFetchNew", "SourceVault_maildb.wl"},
  {"SourceVaultBackfillMailBodies", "SourceVault_maildb.wl"},
  (* 2026-11-17: the shape of a stored body (counts and labels, no character of it) and its repair (counts) *)
  {"SourceVaultMailBodyProfile", "SourceVault_maildb.wl"},
  {"SourceVaultMailBodyRepair", "SourceVault_maildb.wl"},
  {"SourceVaultMailAddSummaries", "SourceVault_maildb.wl"},
  {"SourceVaultInferMailDerivedBatch", "SourceVault_maildb.wl"},
  {"SourceVaultMailRecomputePriorities", "SourceVault_maildb.wl"},
  {"SourceVaultMailStructEnsureIndex", "SourceVault_mailstructure.wl"},
  (* 2026-11-30 B2: サービスの起動時と保守フックで EnsureIndex と同じ作成を行う。返すのは Status と件数だけ *)
  {"SourceVaultMailStructServiceWarm", "SourceVault_mailstructure.wl"},
  {"SourceVaultMailStructServiceTick", "SourceVault_mailstructure.wl"},
  {"SourceVaultIdentityBackfillFromMail", "SourceVault_identity.wl"},
  {"SourceVaultLearnMailDeliveryBaselines", "SourceVault_mining.wl"},
  {"SourceVaultMiningAuthorshipFetchHook", "SourceVault_mining.wl"},
  {"SourceVaultMiningWireProductionHooks", "SourceVault_mining.wl"},
  {"SourceVaultAutoTriggerDispatchJobs", "SourceVault_autotrigger.wl"}}];

(* ---- Internal: 機密マーク機構そのもの (メタデータしか返さない) ---- *)
iPDeclareMany["Internal",
  "\:6a5f\:5bc6\:30de\:30fc\:30af\:6a5f\:69cb\:81ea\:8eab\:3002\:5224\:5b9a\:306e\:305f\:3081 probe \:3092\:547c\:3076\:304c\:3001\:8fd4\:3059\:306e\:306f\:30bb\:30eb\:756a\:53f7\:3068 PL \:306e\:307f\:3002", {
  {"SourceVaultMarkConfidentialViewCells", "SourceVault_maildb.wl"},
  {"SourceVaultMailMarkViewCells", "SourceVault_maildb.wl"},
  {"SourceVaultMailEnableAutoConfidential", "SourceVault_maildb.wl"}}];

(* ---- Internal: ルーティング提案層 (候補式/表を返すだけで本文は返さない) ---- *)
iPDeclareMany["Internal",
  "\:63d0\:6848\:30fb\:8a31\:53ef\:8868\:5c64\:3002\:5230\:9054\:53ef\:80fd\:306a\:306e\:306f allowlist \:7d4c\:7531\:3067\:3001\:8fd4\:308a\:5024\:306f\:5019\:88dc\:5f0f\:3068\:95a2\:6570\:540d\:306e\:307f\:3002", {
  {"SourceVaultProposePromptRoute", "SourceVault_promptrouter.wl"},
  {"SourceVaultProposeSavedPromptRoute", "SourceVault_promptrouter.wl"},
  {"SourceVaultPromptReprocessPlan", "SourceVault_promptrouter.wl"},
  {"SourceVaultCallableAllowlistRegistry", "SourceVault_promptrouter.wl"},
  {"SourceVaultCallableAllowlistView", "SourceVault_promptrouter.wl"}}];

(* ---- 2026-12-04 Source review: the request predicates of the prompt router (added 2026-12-02 without a contract) ----
   iSVPRRequestQ normalizes the prompt string and matches it against fixed regular expressions. No store, file or network
   is read (SourceVaultPrivacyReachesSource gives no source for either), and the value is True / False /
   Missing["UnknownIntent"]: nothing of the prompt is carried in it. *)
iPDeclareMany["Public",
  "Deterministic predicate over the prompt string itself (fixed regular expressions). Reads no store, file or network; returns True / False / Missing[\"UnknownIntent\"] only.", {
  {"SourceVaultPromptRequestQ", "SourceVault_promptrouter.wl"},
  {"SourceVaultSchedulePromptQ", "SourceVault_promptrouter.wl"}}];

(* ---- 2026-09-01 Source 監査レビューで追加: mailbrowse / crosslink / oopsseed ----
   mailbrowse は SourceVaultMailRecordsForStructuring 経由で mail ストアに、
   crosslink は provider (mail/oops/eagle サマリー) 経由で、oopsseed は oops
   ストアに到達するのに契約が無かった。自前登録へ移したらここから削除してよい。 *)

iPDeclareMany["Private", "Result", {
  {"SourceVaultMailBrowseMail", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseSearchThreads", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseSessions", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseThread", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseTopicMails", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseTopicRelated", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseTopicSessions", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseTopicStep", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseSetState", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseStatus", "SourceVault_mailbrowse.wl"},
  {"SourceVaultCrossLinks", "SourceVault_crosslink.wl"},
  {"SourceVaultCrossLinkAnchor", "SourceVault_crosslink.wl"},
  {"SourceVaultCrossLinkAssertTopics", "SourceVault_crosslink.wl"},
  {"SourceVaultOOPSSearchThreads", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSThread", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSSessions", "SourceVault_oopsseed.wl"}}];

iPDeclareMany["Private", "View", {
  {"SourceVaultMailBrowseMailView", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseSearchThreadsView", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseThreadView", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseThreadList", "SourceVault_mailbrowse.wl"},
  {"SourceVaultMailBrowseTopicThreadList", "SourceVault_mailbrowse.wl"},
  {"SourceVaultCrossLinksView", "SourceVault_crosslink.wl"},
  {"SourceVaultOOPSThreadView", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSThreadList", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSMailView", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSSearchThreadsView", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSTopicThreadList", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSThreadGraph", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSTopicGraphPlot", "SourceVault_oopsseed.wl"}}];

(* ---- 2026-09-01 eagle/llmlog Reader 幽霊名修正に伴う追加 ----
   §7 の eagle/llmlog Readers を実在シンボルへ差し替えた結果、runtime 監査
   (SourceVaultPrivacyAudit["Mode"->"Runtime"]) が初めてこの 2 ソースへの到達を
   検出した 69 件 + IngestInfo を分類する。自前登録へ移したらここから削除してよい。 *)

(* eagle: 生データ/連想を返す core (item メタ・サマリー・Exif・原本内容) *)
iPDeclareMany["Private", "Result", {
  {"SourceVaultEagleItems", "SourceVault_eagle.wl"},
  {"SourceVaultEagleItem", "SourceVault_eagle.wl"},
  {"SourceVaultEagleItemPath", "SourceVault_eagle.wl"},
  {"SourceVaultEagleThumbnailPath", "SourceVault_eagle.wl"},
  {"SourceVaultEagleThumbnail", "SourceVault_eagle.wl"},
  {"SourceVaultEagleItemsInFolder", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSearch", "SourceVault_eagle.wl"},
  {"SourceVaultEagleIndexSearch", "SourceVault_eagle.wl"},
  {"SourceVaultEagleIndexRecord", "SourceVault_eagle.wl"},
  {"SourceVaultEagleLibraryInfo", "SourceVault_eagle.wl"},
  {"SourceVaultEagleFolders", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSmartFolders", "SourceVault_eagle.wl"},
  {"SourceVaultEagleFindFolder", "SourceVault_eagle.wl"},
  {"SourceVaultEagleTags", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSummary", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSummaries", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSummaryRow", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSummarize", "SourceVault_eagle.wl"},
  {"SourceVaultEagleExtractText", "SourceVault_eagle.wl"},
  {"SourceVaultEagleExtractBibMeta", "SourceVault_eagle.wl"},
  {"SourceVaultEagleExif", "SourceVault_eagle.wl"},
  {"SourceVaultEagleAPICall", "SourceVault_eagle.wl"},
  {"SourceVaultEagleIngest", "SourceVault_eagle.wl"},
  {"SourceVaultEagleIngestInfo", "SourceVault_eagle.wl"}}];

(* eagle: 表示オブジェクト (View/Dataset)。ObjectToCell は confidential マーク付き
   セル出力 (正準 exit 内蔵) *)
iPDeclareMany["Private", "View", {
  {"SourceVaultEagleFolderList", "SourceVault_eagle.wl"},
  {"SourceVaultEagleFolderView", "SourceVault_eagle.wl"},
  {"SourceVaultEagleGeoView", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSummariesView", "SourceVault_eagle.wl"},
  {"SourceVaultEagleView", "SourceVault_eagle.wl"},
  {"SourceVaultEagleDataset", "SourceVault_eagle.wl"},
  {"SourceVaultEagleIndexDataset", "SourceVault_eagle.wl"},
  {"SourceVaultObjectToCell", "SourceVault_eagle.wl"}}];

(* eagle: ノートブック/外部アプリを開く (egress は開いた先) *)
iPDeclareMany["Private", "Head", {
  {"SourceVaultEagleOpenItem", "SourceVault_eagle.wl"},
  {"SourceVaultEagleShowFolder", "SourceVault_eagle.wl"},
  {"SourceVaultEagleShowSummary", "SourceVault_eagle.wl"}}];

(* eagle: 変更系 (タグ/注釈/フォルダ/ゴミ箱/追加) *)
iPDeclareMany["Internal",
  "\:5909\:66f4\:7cfb\:3002item/\:30d5\:30a9\:30eb\:30c0\:3092\:89e3\:6c7a\:3059\:308b\:305f\:3081\:30b9\:30c8\:30a2\:3078\:5230\:9054\:3059\:308b\:304c\:3001\:8fd4\:308a\:5024\:306f Status/Method/Id \:7b49\:306e\:72b6\:614b\:306e\:307f\:3002", {
  {"SourceVaultEagleSetTags", "SourceVault_eagle.wl"},
  {"SourceVaultEagleAddTags", "SourceVault_eagle.wl"},
  {"SourceVaultEagleRemoveTags", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSetAnnotation", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSetURL", "SourceVault_eagle.wl"},
  {"SourceVaultEagleMoveToFolder", "SourceVault_eagle.wl"},
  {"SourceVaultEagleTrashItem", "SourceVault_eagle.wl"},
  {"SourceVaultEagleCreateFolder", "SourceVault_eagle.wl"},
  {"SourceVaultEagleRenameFolder", "SourceVault_eagle.wl"},
  {"SourceVaultEagleAddItem", "SourceVault_eagle.wl"}}];

(* eagle: バッチ/状態/マーク機構系 *)
iPDeclareMany["Internal",
  "\:30d0\:30c3\:30c1/\:72b6\:614b/\:30de\:30fc\:30af\:6a5f\:69cb\:7cfb\:3002\:8fd4\:308a\:5024\:306f\:4ef6\:6570\:30fb\:72b6\:614b\:30fb\:30bb\:30eb\:756a\:53f7\:30fbPL \:7b49\:306e\:96c6\:8a08\:306e\:307f\:3002", {
  {"SourceVaultEagleSaveCache", "SourceVault_eagle.wl"},
  {"SourceVaultEagleStatus", "SourceVault_eagle.wl"},
  {"SourceVaultEagleAPIAvailable", "SourceVault_eagle.wl"},
  {"SourceVaultEagleIngestFolder", "SourceVault_eagle.wl"},
  {"SourceVaultEagleSummarizeBatch", "SourceVault_eagle.wl"},
  {"SourceVaultEagleExtractBibMetaBatch", "SourceVault_eagle.wl"},
  {"SourceVaultEagleBuildExifIndex", "SourceVault_eagle.wl"},
  {"SourceVaultEagleMarkViewCells", "SourceVault_eagle.wl"},
  {"SourceVaultEagleEnableAutoConfidential", "SourceVault_eagle.wl"}}];

(* llmlog: digest/生 transcript を返す core。SummarizeSessions/Ingest も
   PerSession に Title (digest 内容) が載るので Result 扱い *)
iPDeclareMany["Private", "Result", {
  {"SourceVaultClaudeCodeSessions", "SourceVault_llmlog.wl"},
  {"SourceVaultClaudeCodeSessionGet", "SourceVault_llmlog.wl"},
  {"SourceVaultClaudeCodeSessionSearch", "SourceVault_llmlog.wl"},
  {"SourceVaultClaudeCodeSessionTranscript", "SourceVault_llmlog.wl"},
  {"SourceVaultClaudeCodeSessionDigest", "SourceVault_llmlog.wl"},
  {"SourceVaultClaudeCodeSessionSummary", "SourceVault_llmlog.wl"},
  {"SourceVaultClaudeCodeSummarizeSessions", "SourceVault_llmlog.wl"},
  {"SourceVaultIngestClaudeCodeLogs", "SourceVault_llmlog.wl"}}];

iPDeclareMany["Private", "View", {
  {"SourceVaultClaudeCodeSessionView", "SourceVault_llmlog.wl"},
  {"SourceVaultClaudeCodeSessionSearchView", "SourceVault_llmlog.wl"},
  {"SourceVaultKnowledgeHomeView", "SourceVault_knowledgehome.wl"}}];

(* 横断: sv:// URI オブジェクト解決層 (eagle item/画像へ到達) *)
iPDeclareMany["Private", "Result", {
  {"SourceVaultObjectData", "SourceVault_mcp.wl"},
  {"SourceVaultObjectProperties", "SourceVault_mcp.wl"}}];

iPDeclareMany["Internal",
  "PL \:89e3\:6c7a\:306e\:307f\:3002item \:3092\:8aad\:3080\:304c\:8fd4\:3059\:306e\:306f privacy level \:6570\:5024\:306e\:307f\:3002", {
  {"SourceVaultObjectPrivacyLevel", "SourceVault_mcp.wl"}}];

iPDeclareMany["Internal",
  "digest \:3092\:8aad\:3080\:304c\:8fd4\:3059\:306e\:306f\:5b9f\:884c\:72b6\:614b/\:65e5\:6b21\:96c6\:8a08\:7279\:5fb4 (\:4ef6\:6570\:30fb\:7387) \:306e\:307f\:3067\:672c\:6587\:306f\:975e\:642c\:9001\:3002", {
  {"SourceVaultServiceMain", "SourceVault_servicemanager.wl"},
  {"SourceVaultOperationalSignalEstimate", "SourceVault_cognition.wl"}}];

iPDeclareMany["Private", "Head", {
  {"SourceVaultMailBrowseOpenMail", "SourceVault_mailbrowse.wl"},
  {"SourceVaultCrossLinkOpen", "SourceVault_crosslink.wl"}}];

iPDeclareMany["Internal",
  "\:72b6\:614b\:69cb\:7bc9\:30fb\:767b\:9332\:30fb\:30a4\:30d9\:30f3\:30c8\:8a18\:9332\:306e\:307f\:3002\:8fd4\:308a\:5024\:306f\:4ef6\:6570/\:72b6\:614b/PL \:6570\:5024\:3067\:672c\:6587\:306f\:8f09\:3089\:306a\:3044\:3002", {
  {"SourceVaultMailBrowseEnsureLoaded", "SourceVault_mailbrowse.wl"},
  {"SourceVaultOOPSEnsureLoaded", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSStatus", "SourceVault_oopsseed.wl"},
  {"SourceVaultOOPSMailPrivacyLevel", "SourceVault_oopsseed.wl"},
  {"SourceVaultCrossLinkRecordInteraction", "SourceVault_crosslink.wl"},
  {"SourceVaultRegisterCrossLinkProvider", "SourceVault_crosslink.wl"}}];

(* ============================================================
   8. ロード時: 自己参照パス記憶
   ============================================================ *)

If[! StringQ[$svPThisFile],
  $svPThisFile = Quiet @ Check[$InputFileName, ""]];

End[];
EndPackage[];
