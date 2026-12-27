# 13 UI — フォーカスの観測・補助 View・集合の一覧・一望・現在地・チャット欄・入口

2026-12-26。骨格 `00-backbone.md` が前提。file:line は MyPackages 直下の正本を Grep / Read で確かめたもの。
カーネルは起動していないので、FE の挙動に関わる点はすべて「隠れた FE / 実機で確かめる項目」である。
core の関数は、ほかの担当の文書がまだ無いので**仮の名前**で書き、View からは名前の表 (2.6) を通して引く。

## 1. 決定の一覧

- D1 観測で読むのは窓のオプションだけ (パス・WindowTitle・TaggingRules・CellTags・スタイル)。セルの本文は読まない。窓 → 参照は View、参照 → Id は core の対応表 (2.2・4.1)
- D2 決定的に取れる窓は、保存済みのノート・デッキ・登録簿にある翻訳 / 計算ノート・題名に Id のある窓 2 種。メール本文・スレッド・OOPS の窓は取れないので窓に印を足す (4.1・9.2)
- D3 手前のノートは latch 方式 (`InputNotebook[]` が the KG の窓やパレットなら、直前に覚えたノートを使う) (4.2)
- D4 追従は P2 ではボタンを押したときだけ。P3 で共有 tick に低頻度で登録 (5 秒・既定は切)。独自の ScheduledTask は作らない (4.9)
- D5 FE を読むのは Queued のボタンと tick だけ。tick は冒頭で `Stack[]` を見る。Dynamic と Preemptive の中では FE も core も呼ばない (4.3・4.9)
- D6 補助 View の窓はパレット枠 (`CreatePalette`) + `WindowClickSelect -> True`。通常の窓のモードも持つ (4.4)
- D7 入力の確定は `EventHandler` の `"ReturnKeyDown"` (`Method -> "Queued"`) と [検索] ボタン。入力欄の設定関数は代入だけ (4.4)
- D8 store 1 つ + 描き直しの合図 1 つ。Dynamic は描くだけ。store に無いときは計算せずボタンを出す (2.5・4.3)
- D9 一覧は Grid (Dataset を使わない)。種類ごとに確定 6 行・提案 5 行、全体 60 行。OpenerView を使わない。ボタンに入れるのは viewId と Id だけ (4.5)
- D10 「リンク済み」と「提案 (未確認)」は別の区画。提案は地色と印を変え、根拠の 1 行を必ず出す (4.5)
- D11 [リンクを足す] は式テンプレートを作業ノートに挿す (既定)。[違う] [隠す] はその場で記録し [取り消す] を出す (4.6)
- D12 PL は行の小さい印と窓の枠。枠は自分で描き、View の経路で PL を記録する関数を呼ばない。作れなかったら 1.0 (4.5)
- D13 空の表示は「まだ読んでいない」「関連が無い」「読めていない出どころがある」「the KG に無いノート」を分ける (4.5)
- D14 種類を固定した複製は viewId が別の同じ View (`"Kinds"`) (3.2)
- D15 集合の一覧は表、超辺のカードは別の窓。タグ・要約・名前は式テンプレートで付ける (4.7)
- D16 一望は `Graphics` の 2.5 次元 (斜投影を自前で描く)。タイル 240 まで。当たり判定は `EventHandler` 1 個 + 点内判定。図は store に置く (4.8)
- D17 現在地は「観測 → core → 帯」。不明のときは印を出さず理由だけ。「ここではない」はその場で記録 (4.10)
- D18 チャット欄は P3。入口は `ClaudeQueryAsyncSilent`。段は送る前に決めて表示し、0.5 ちょうどは手元へ (4.12)
- D19 検索語・チャット文・題名・パスは記録に書かない。store とチャットの履歴はメモリだけ (2.8・4.11)
- D20 フォーカスの記録 (P3) は `<LocalState>/sensitive/thekg/`。Session の超辺は自動では関係ログに書かず、候補を採用したら O 層に書く (4.11)
- D21 入口は RoutineWork パレット (下書きにボタン 2 個)・発表パレット (1 個)・式 (4.13)
- D22 claudecode・SlideWorkflow・NBAccess・core は弱結合。無ければその機能が「使えない」と出るだけ (4.14)
- D23 ファイルは `SourceVault_thekgview.wl` 1 本 (UTF-8・生成物にしない)。読み込みは seriesview の後 (6)
- D24 試験は headless 1 本 + 隠れた FE 1 本。キー入力と IME は実機の確認項目 (7)

## 2. データ構造

### 2.1 窓の印 (ノートブックの TaggingRules)

- the KG の窓: `{"SourceVault" -> {"TheKG" -> {"Role" -> "Assist" | "Map" | "Card", "ViewId" -> "tkv-…"}}}`。この印のある窓は種から外す。
- 中身のある窓 (ほかの View に足してもらう。the KG が開いた窓には後付け): `{"SourceVault" -> {"TheKGRef" -> {"Scheme" -> "MailRecordId", "Value" -> "<RecordId>"}}}`。mbox の名前は入れない。

### 2.2 参照 (Ref) と窓の記述 (Win)

`Ref = <|"Scheme" -> s, "Value" -> v, "Certainty" -> "Deterministic" | "Default"|>`

| Scheme | Value | 取り方 |
|---|---|---|
| `"Path"` | 絶対パス | `NotebookFileName[nb]` |
| `"NotebookUUID"` | 文字列 | `CurrentValue[nb, {TaggingRules, "SourceVault", "NotebookUUID"}]` |
| `"GraphId"` | 文字列 | `SlideWorkflow`SlideGraphSpec[nb]["Graph"]` |
| `"KGNode"` | `{graphId, nodeId}` | 選択セルの属する枚の題目セルの CellTags `KGNode:<id>` |
| `"MailRecordId"` `"OOPSCounter"` `"OOPSSession"` `"MailThread"` `"Topic"` | Id | 印 `TheKGRef`、題名 `"Mail: <rid>"`・`"oops: <n>"` |

`Win = <|"Notebook" -> NotebookObject (メモリだけ), "Path" -> _String | None, "Frame" -> "Normal" | "Palette", "Own" -> True | False, "Refs" -> {Ref…}|>`。題名は Ref を取ったら捨てる。

### 2.3 焦点 (Focus)

```wl
<|"Status" -> "OK", "At" -> t, "Front" -> Win | None, "Open" -> {Win…}, "Selection" -> {Ref…},
  "Seeds" -> {<|"Ref" -> Ref, "Weight" -> 1., "Role" -> "Front"|>, <|…, "Weight" -> 0.3, "Role" -> "Open"|>, <|…, "Role" -> "Selection"|>},
  "Skipped" -> 2 (参照を取れなかった窓の数), "OpenHash" -> "9f3c…" (参照の集合の SHA256 の先頭 16 桁)|>
```
失敗は `<|"Status" -> "NoFrontEnd" | "Busy" | "NoNotebook"|>`。重みは骨格 8 節 (手前 1、ほか 0.3)。

### 2.4 core から受け取る形 (前提。足りないものは 9.2)

- 関連の行: `<|"Kind", "Id", "Title", "Date", "PrivacyLevel", "Score", "Layer" -> "D" | "O" | "S", "Basis", "Why" -> "1 行の根拠", "Via"|>`
- 関連の束: `<|"Status", "Linked" -> {行…}, "Suggested" -> {行…}, "Unread" -> {<|"Adapter", "Reason"|>…}, "Truncated", "MaxPL"|>`
- 集合の行: `<|"Id", "Type", "Label", "Tags", "Summary", "SummaryPL", "T0", "T1", "Size", "Status", "Layer", "PrivacyLevel"|>`
- 現在地: `<|"Certainty" -> "Sure" | "Roughly" | "Unknown", "Regions" -> {<|"Type", "Id", "Label", "Mass"|>…}, "Alternatives" (3 件まで), "Reason" -> {"1 行"…}|>`
- 開く動作の記述: `<|"Action" -> {"Notebook", path} | {"View", "SourceVault`…View", args…} | {"URL", u}, "CellTag", "Ref"|>` (core は窓を開かない)

### 2.5 store (カーネルのメモリだけ)

```wl
$iTKVStore["tkv-all"] = <|"Kinds" -> All, "Tier" -> "Local", "State" -> "Empty" | "Busy" | "Ready" | "Failed",
  "Focus" -> Focus | None, "FrontLabel" -> "題 (28 字)", "Query" -> "", "Related" -> 関連の束, "Sets" -> {集合…},
  "Where" -> 現在地 | None, "WhereOpen" -> False, "MaxPL" -> 1.0, "Message" -> None, "Undo" -> None,
  "At" -> t, "Seconds" -> 0.4, "Chat" -> {…20 件まで (P3)}|>
```
`$iTKVDraw` (描き直しの合図)、`$iTKVWindows` (viewId → NotebookObject)、`$iTKVLatched` (直前の普通のノート)、`$iTKVRunning` (連打よけ)、`$iTKVMap[viewId]` (2.7)。
viewId は `"tkv-" <> 種類の並びの鍵` (`"tkv-all"`・`"tkv-mail"`)。store は 8 個まで。

### 2.6 core の名前の表 (弱結合の 1 か所)

```wl
$iTKVCoreNames = <|"Related" -> "SourceVault`SourceVaultTheKGRelated", "Sets" -> "…TheKGSets", "SetDetail" -> "…TheKGSet",
  "Where" -> "…TheKGWhere", "Decide" -> "…TheKGDecide", "OpenAction" -> "…TheKGOpenAction",
  "MapRows" -> "…TheKGSourceGroups", "ChatContext" -> "…TheKGChatContext"|>
iTKVCore[key_, args___] := With[{n = $iTKVCoreNames[key]}, If[iTKVDefinedQ[n], Symbol[n][args], Missing["CoreUnavailable", key]]]
```
名前はすべて仮。確定したら表だけ直す。試験は表を作り物の関数に差し替える。式テンプレートに書く `SourceVaultTheKGLink`・`SourceVaultTheKGAnnotate` も仮。

### 2.7 地図

```wl
tile = <|"Id" -> 集合の Id, "Kind", "Label", "Count", "Activity" -> 0〜1, "T1", "PrivacyLevel", "Top" -> {4 点}, "Sides" -> {{4 点}, {4 点}}|>
$iTKVMap[vid] = <|"Tiles" -> {tile…手前から}, "Groups" -> {<|"Kind", "Label", "Box"|>…}, "Graphics" -> Graphics[…],
  "Selected" -> None | Id, "Here" -> None | <|"Id", "Certainty"|>, "MaxPL"|>
```

### 2.8 フォーカスの記録 (P3)

`<LocalState>/sensitive/thekg/focus/<機械名>-<yyyy-mm>.jsonl`。1 行 = `{"v":1,"t":"2026-12-26T01:00:00Z","kind":"focus","id":"<Id>","open":"<OpenHash>","n":4,"via":"direct"}`。
`kind` は `focus` `open` `close` `viewopen` `accept` `reject` `hide` `wherefix` `query` `chat`。`query`・`chat` は長さ `"ql"` だけ。
題名・パス・検索語・チャット文・セルの文は書かない。Id を取れない窓は数だけ。

## 3. 公開 API

すべて `SourceVault`` 文脈・`SourceVault_thekgview.wl`。引数が合わなければ `Failure["BadArguments", …]`。

### 3.1 観測とデータ (描かない関数)

- `SourceVaultTheKGFocus[opts]`: `"Selection" -> True`、`"MaxWindows" -> 40`。戻りは Focus (2.3)。パスを含むので、式で呼んだときは `SourceVaultPrivateResult[…, 0.85]` で返す。View は内部の `iTKVObserve[]` を使う。
- `SourceVaultTheKGFocusResolve[win]`: win = `<|"Path", "WindowTitle", "Tagged", "NotebookUUID", "GraphId", "CellTags"|>`。戻りは `{Ref…}`。純関数 (FE 無し)。PL は入力と同じ。
- `SourceVaultTheKGMapData[opts]`: `"Tier" -> Automatic`、`"MaxTiles" -> 240`、`"PerKind" -> 40`。戻りは `<|"Status", "Groups", "MaxPL"|>`、core 無しは `"Unavailable"`。段で先に絞った行だけ。
- (P3) `SourceVaultTheKGFollow[True | False]`: 戻りは `<|"Status" -> "Following" | "Stopped" | "Unavailable"|>`。
- (P3) `SourceVaultTheKGFocusLog["Days" -> 7]`: 行のリスト (PL 1.0)。`SourceVaultTheKGFocusLogPurge["Before" -> All]`: `<|"Status", "Removed"|>`。
- (P3) `SourceVaultTheKGSessionCandidates["Days" -> 30]`: `{<|"Key", "T0", "T1", "Minutes", "Members"|>…}` (PL 1.0)。

### 3.2 View

- `SourceVaultTheKGAssistView[opts]`: `"Kinds" -> All`、`"Tier" -> Automatic` (`"Local"`)、`"Window" -> "Palette"` (`"Document"` / `False`)、`"PerKind" -> {6, 5}`、`"Query" -> None`、`"LinkMode" -> "Template"` (`"Direct"`)、`"Chat" -> False`。窓のときの戻りは `<|"Status" -> "Opened" | "Refreshed", "ViewId"|>` (viewId ごとに 1 枚。開いていれば前に出して更新)、`False` のときは式。
- `SourceVaultTheKGSetsView[spec, opts]`: spec = `Automatic` (焦点を含む集合) / `{Id…}` / `<|"Type", "Tag"|>`。`"Limit" -> 50`。式 (表)。
- `SourceVaultTheKGSetView[edgeId, opts]`: `"Members" -> 50`、`"Window" -> True`。超辺のカード。
- `SourceVaultTheKGMapView[opts]`: `"Tier" -> Automatic`、`"Layout" -> "Source"`、`"Window" -> True`。出どころの地図。
- `SourceVaultTheKGWhereView[opts]`: `"Tier" -> Automatic`。現在地の帯だけの式。

FE 無しで窓を頼むと `<|"Status" -> "NoFrontEnd"|>`。core が無くても View は開き、その旨を 1 行出す。
View の PL: 中身の最大が 0.5 以上なら赤い枠と「機密 PL x.xx」の見出し (自分で描く)。privacy の契約は View を `"Class" -> "Private", "Exit" -> "View"` で登録する (型は `SourceVault_seriesview.wl:1352-1364`、登録の関数は `SourceVault_privacy.wl:667-688`)。

## 4. 内部の処理

### 4.1 観測 `iTKVObserve[]` (FE のカーネル。Queued のボタンと tick の中だけ)

```wl
iTKVObserve[] := Module[{nbs, wins, front, sel},
  If[! TrueQ[$Notebooks], Return[<|"Status" -> "NoFrontEnd"|>]];
  If[iTKVFETalkingQ[], Return[<|"Status" -> "Busy"|>]];           (* Stack[] に MathLink`CallFrontEnd / CallFrontEndHeld *)
  nbs  = Take[Quiet @ Check[Notebooks[], {}], UpTo[40]];           (* 1 往復 *)
  wins = Select[iTKVWin /@ nbs, ! #Own && #Frame =!= "Palette" &]; (* 1 窓 2 往復: NotebookFileName と Options[nb, {WindowTitle, TaggingRules, WindowFrame}] *)
  front = iTKVLatch[Quiet[InputNotebook[]], wins];                 (* 4.2 *)
  sel  = If[front === None, {}, iTKVSelectionRefs[front]];         (* 4 往復まで *)
  iTKVFocus[front, wins, sel]]
```
- 窓の数に比例 (40 枚で 80 往復、0.1〜0.3 秒の見積もり)。窓の記述は NotebookObject を鍵にキャッシュする。
- デッキ: 手前のノートに `SlideStory` のセルがあり SlideWorkflow が読み込まれていれば `SlideGraphSpec[nb]["Graph"]`。`Graph:` が無いと題からの既定値が返る (`SlideWorkflow.wl:12990`) ので、core の対応表に無い GraphId は `"Default"`。
- 選択セル: `SelectedCells[front]` の先頭の CellTags。`KGNode:` が無ければ直前の題目セル 1 つの CellTags。全セルは回さない (`iSWKGDeckSlideNodes` `SlideWorkflow.wl:16329-16342` は使わない)。

| 窓 | 窓にあるもの | 判定 | P2 での扱い |
|---|---|---|---|
| 作業ノート (保存済み) | パス、NotebookUUID (`SourceVault.wl:14110-14122`) | 決定的 | `"Path"` + `"NotebookUUID"` |
| 未保存のノート | 無し | 取れない | `Skipped` に数える |
| デッキ | `Graph:` (`SlideWorkflow.wl:12977-12991`)、`KGNode:<id>` (`16324-16326`)、パス | `Graph:` があれば決定的 | 手前以外はパスだけ |
| 翻訳ノート | パス = 登録簿の `"Notebook"` (`SourceVault_papernb.wl:303-318, 338-339`) | 登録簿にあれば決定的 | `"Path"` |
| 計算ノート | 同じ (`papernb.wl:608-614, 628-629`) | 同上 | `"Path"` |
| メールのヘッダだけの窓 | `"Mail: " <> recordId` (`SourceVault_maildb.wl:1660-1673`) | 決定的 | 題名の接頭辞 |
| メール本文の窓 | 題名は件名だけ (`maildb.wl:4572-4577`) | 取れない | 件名から推定しない。印の結線 |
| mailbrowse の本文窓 | 題名なし、セルに PL だけ (`SourceVault_mailbrowse.wl:641-656`) | 取れない | NotebookObject が返るので、the KG から開いたら印を後付け |
| スレッドの窓 | `"Thread: " <> 件名` (`maildb.wl:5205-5206`) | 取れない | 印の結線 |
| OOPS の本文・一覧 | 題名なし (`SourceVault_oopsseed.wl:1539, 1684-1701`) | 取れない | 印の結線 |
| Knowledge Home | `"oops: " <> counter`、`"Topic: " <> ラベル` (`SourceVault_knowledgehome.wl:487, 493`) | counter は決定的、ラベルは「だいたい」 | 題名の接頭辞 |
| 知識グラフの窓 | 題だけ (`SlideWorkflow.wl:18022-18026`) | 取れない | 種にしない |
| the KG の窓・パレット | 印 `TheKG`、`WindowFrame -> "Palette"` | 決定的 | 種から外す |

### 4.2 手前のノート (latch)

```wl
iTKVLatch[inb_, wins_] := With[{ok = Lookup[wins, "Notebook"]}, Which[
  MemberQ[ok, inb], $iTKVLatched = inb,                    (* 普通のノートが入力先 *)
  MemberQ[ok, $iTKVLatched], $iTKVLatched,                 (* 補助 View に打っている間は直前のノート *)
  ok =!= {}, $iTKVLatched = First[ok],                     (* Notebooks[] の先頭の普通の窓 *)
  True, $iTKVLatched = None]]
```
`InputNotebook[]` が補助 View を返しても返さなくても同じ答えになる。型の元は `iUserNotebook` (`claudecode.wl:36804-36814`)。

### 4.3 更新の流れ ([更新]・Enter・入口。どれも `Method -> "Queued"`、`iTKVHoldFE` で包む)

1. `$iTKVRunning[vid]` が立っていれば捨てる。`State = "Busy"`、`$iTKVDraw++`。
2. `iTKVObserve[]`。`Busy` / `NoFrontEnd` なら前の Focus を使い Message に 1 行。
3. `iTKVCore["Related", seeds, "Query" -> q, "Kinds" -> k, "Tier" -> t, "PerKind" -> {6, 5}]` と `iTKVCore["Sets", seeds, "Tier" -> t]`。
4. 行を上限で切り、`MaxPL` を行と集合の PL の最大にして (数でなければ 1.0) store に置く。
5. `State = "Ready"`、`$iTKVDraw++`。P3 では記録を 1 行。

目安は 1 秒。遅いときは core が打ち切って `"Truncated"` を返す (View は TimeConstrained で切らない)。
Dynamic は `Dynamic[$iTKVDraw; iTKVBody[vid], TrackedSymbols :> {$iTKVDraw}, SynchronousUpdating -> False]` の 1 個。`iTKVBody` は store から式を組むだけ。store に vid が無ければ「まだ読んでいない」と [更新] を返す。

### 4.4 窓と入力欄

```wl
CreatePalette[iTKVFrame[vid], WindowTitle -> "the KG", WindowSize -> {440, h}, WindowFloating -> True, WindowClickSelect -> True,
  Saveable -> False, WindowMargins -> iTKVBeside[$iTKVLatched],
  TaggingRules -> {"SourceVault" -> {"TheKG" -> {"Role" -> "Assist", "ViewId" -> vid}}}]
```
- パレット枠にする理由: 作業ノートの上に残る。`WindowFrame === "Palette"` の窓は機密の印の対象から外れる (`SourceVault_privacy.wl:260-262`、`claudecode.wl:5407-5409`)。
- キー入力: 既存のパレットは `WindowClickSelect -> False` (`seriesview.wl:1284-1289`) で打てない。補助 View は `True`。直下の .wl に先例が無い (Grep 0 件) ので、打てるか・IME で確定できるかは実機で確かめる。だめなら既定を `"Document"` (`CreateDocument[ExpressionCell[…, "Output"], Saveable -> False]`) に替える。式 `SourceVaultTheKGAssistView["Query" -> "…"]` でも検索語を渡せる。
- 検索欄: `EventHandler[InputField[Dynamic[iTKVGet[vid, "Query"], iTKVSet[vid, "Query", #] &], String, ContinuousAction -> True], {"ReturnKeyDown" :> iTKVRefresh[vid], "EscapeKeyDown" :> iTKVBackToNote[]}, Method -> "Queued"]` と [検索] [×]。設定関数は代入だけ (型は `SourceVault_nbindex.wl:1081-1082`)。
- 位置: 手前のノートの右隣 (`AbsoluteCurrentValue[nb, WindowMargins]` と `WindowSize` から。型は `seriesview.wl:1269-1279`)。はみ出すなら左隣。
- 影響: 補助 View に打っている間は `InputNotebook[]` が補助 View になりうる。`InputNotebook[]` をそのまま使う箇所 (`claudecode.wl:36804-36809`、`SlideWorkflow.wl:3025-3027, 3236-3238`、`seriesview.wl:1045-1052`) のボタンをその間に押すと、補助 View が対象になるおそれがある (9.2 の 12)。

### 4.5 中身 (`iTKVBody[vid]`、上から)

1. 見出しの行: 追従ノートの題・[更新]・[現在地]・追従 (P3)・段 ([出せる段] [手元の段]、押すと再計算)・最終の時刻と秒数・「計算中」。
2. 現在地の帯 (4.10)。 3. 検索欄。
4. 「リンク済み」: 種類ごとに 6 行。[開く]・種類の印・題 (40 字)・日付・PL の印・根拠 1 行・[隠す]。D 層と O 層は印で分ける。
5. 「提案 (未確認)」: 種類ごとに 5 行。薄い地色と「未確認」の印。[開く]・題・根拠 1 行・[リンクを足す] [違う] [隠す]。
6. 「集合」: 8 行。型・名前・タグ・大きさ・期間・状態・[カード]。要約は名前の下に 60 字。
7. 「読めていない出どころ」: adapter と理由。 8. チャット欄 (P3)。

- Grid で組む。種類ごとの [全部] は、その種類に固定した複製 (`"Kinds" -> {kind}`、`"PerKind" -> {30, 20}`) を開く。
- ボタンは `With[{v = vid, i = id}, Button[…, iTKVOpen[v, i], Method -> "Queued"]]` (型は `nbindex.wl:1068-1069`)。
- PL: 行は 0.5 以上で小さい赤い印。窓は `MaxPL >= 0.5` で赤い枠 (見た目は `privacy.wl:610-622`)。`SourceVaultPrivateView` (`privacy.wl:634-644`)・`SourceVaultNotePrivacy`・`ClaudeCode`Confidential` は呼ばない (評価に PL を記録する。枠を自分で描く型は `nbindex.wl:1143-1150`)。
- 空のとき: `Empty` →「まだ読んでいない」+ [更新]。行が 0 で Unread も空 →「関連するものは見つからなかった」。Unread があれば 7 を必ず出し「関連が無い」と言わない。参照が 0 →「このノートは the KG にまだ無い。検索欄を使う」。`Failed` → 理由 + [もう一度]。

### 4.6 行のボタン

- [開く]: `iTKVCore["OpenAction", id]` の記述を受けて View が開く。ノートは開いていれば前へ。View は式を `CreateDocument[ExpressionCell[…, "Output"], Saveable -> False, TaggingRules -> 印 TheKGRef]` で開く。既存の「開く」が NotebookObject を返すなら `SetOptions` で印を後付け。
- [リンクを足す] (`"Template"`): `$iTKVLatched` の選択位置の後に Input セルを 1 つ挿す。`SourceVaultTheKGLink[<|"From" -> "<焦点の Id>", "To" -> "<行の Id>", "Type" -> "RelatedTo", "Note" -> ""|>]`。挿し方は `SourceVault_integrityview.wl:48-56` (`NBAccess`NBInsertInputTemplate`、`NBAccess.wl:959`)。評価は所有者。挿せなければ式を View に出して [コピー]。`"Direct"` はその場で記録して [取り消す]。
- [違う] [隠す]: `iTKVCore["Decide", <|"Id", "Seeds", "Decision" -> "Reject" | "Hide"|>]` をその場で呼び、行を消して「隠した [取り消す]」を 8 秒出す (時間切れで何もしない)。

### 4.7 集合の一覧と超辺のカード

- 一覧: [カード]・型・名前・タグ・大きさ・期間・状態・層。50 行。計算は評価のときに 1 回で、式に Dynamic を入れない。
- カード: 型・名前・タグ・要約 (SummaryPL の印)・期間・要素の数・状態・来歴と、要素の一覧 (役割つき・50 行・[開く])。普通の窓 (`Saveable -> False`、印 `"Card"`)。
- [タグを付ける] [要約を書く] [名前を変える]: カードのセルの直後に、いまの値を入れた式 `SourceVaultTheKGAnnotate["<edgeId>", <|"Tags" -> {…}, "Summary" -> "…"|>]` を挿す (`integrityview.wl:48-59` の型)。

### 4.8 一望 (出どころの地図)

1. データ: `iTKVCore["MapRows", "Tier" -> t]` の行 (種類・集合 Id・名前・件数・直近 30 日の件数・T1・PL) を種類ごとに 40 個・全体で 240 個に切る。
2. 配置 `iTKVMapLayout` (純関数): 種類ごとの帯に同じ大きさの正方形を格子で並べる。高さ = `Activity`、濃さ = 新しさ、色 = 種類、縁 = PL 0.5 以上で赤。
3. 描画: 斜投影 `{x, y, z} -> {x + 0.4 y, 0.55 y + z}` で上面 1 枚と側面 2 枚の Polygon を奥から並べた `Graphics` (720 個 + ラベル 40 個)。作るのは Queued のボタンと関数の評価のときだけ。`Graphics3D` は使わない (回転で重くなり、当たり判定を取りにくい)。
4. 当たり判定: `EventHandler[Graphics[{静的な部分, Dynamic[iTKVMapMarks[vid], TrackedSymbols :> {$iTKVMapSel}]}], {"MouseClicked" :> iTKVMapClick[vid, MousePosition["Graphics"]]}, Method -> "Queued"]`。`iTKVMapClick` は点内判定をして `"Selected"` に代入するだけ。タイルごとの Tooltip・Button は付けない (既存の KG 図はノードごとに付けている `SourceVault_knowledgegraph.wl:2857-2859`)。
5. 選ぶと右の欄 (store を読むだけの Dynamic) に名前・型・件数・期間・タグと [詳細の窓] [ここを焦点に補助 View]。
6. 現在地の印: `"Sure"` は輪、`"Roughly"` は破線の輪、`"Unknown"` は出さない。
7. P4 の意味の地図: 「静的な図 + Dynamic の印 + EventHandler 1 個」は同じで、配置の関数を表 `$iTKVMapLayouts` に足して替える。点が増えたら `Nearest`。

### 4.9 追従 (P3)

```wl
ClaudeCode`ClaudeRegisterPollingTick["thekg-follow", iTKVFollowTick, "DueFn" -> iTKVFollowDueQ, "UsesFE" -> True]
iTKVFollowDueQ[] := TrueQ[$iTKVFollowOn] && Length[$iTKVWindows] > 0 && AbsoluteTime[] - $iTKVFollowLast >= 5.
iTKVFollowTick[] := (If[iTKVFETalkingQ[] || iTKVFEHeldQ[], Return[Null]];  (* Stack[] と SourceVault`$SourceVaultRealtimeHoldFE *)
  $iTKVFollowLast = AbsoluteTime[];  f = iTKVObserve[] (選択セルは見ない);
  If[焦点の鍵が前回と同じ, Return[Null]];  同じ鍵が 2 回続くまで待つ;
  「リンク済み」だけを core の軽い入口 ("Layers" -> {"D", "O"}、50 ms 以内) で差し替え、「提案」は「焦点が変わった [更新]」にする; $iTKVDraw++)
```
- P2 が (i) の理由: 観測は FE 往復で、押したときだけなら待ち合いが起きない。P3 の (ii) は既にある共有 tick (3 秒 `claudecode.wl:8033-8034`) に乗せ、`"DueFn"` で仕事の無い回は probe も回さない (`8044-8057`)。
- tick の中で PPR・BM25 を回さない。検索欄に文字がある間は差し替えない。claudecode が無ければ追従を出さない。
- `TimeConstrained` は FE のリンク待ちを切れない (`claudecode.wl:8224-8232, 8259-8264`) ので守りに使わない。

### 4.10 現在地のボタン

[現在地] (Queued): 観測 → `iTKVCore["Where", seeds, "Tier" -> t]` → `store["Where"]` → `$iTKVDraw++`。
- `"Sure"`:「● デッキ『…』› 節『…』／ 議論『…』／ 主題『…』」。`"Roughly"`:「◐ だいたい: …」。`"Unknown"`: 印を出さず「現在地は分からない: <理由>」。
- [理由] で Reason を開閉する (PaneSelector)。
- [ここではない]: Alternatives 3 件と「どれでもない」を並べ、選ぶと `iTKVCore["Decide", <|"Decision" -> "WhereFix", "Seeds", "Wrong", "Right"|>]` を記録して帯を差し替える。選ばなければ 20 秒で閉じる。

### 4.11 記録と Session (P3)

- 書くのは焦点の鍵が変わったとき・窓の開閉・View での操作だけ。90 日より古い月のファイルは消す。
- 置き場は Cane の境界 (`SourceVault_cognition.wl:11, 21-22`) に合わせ `<LocalState>/sensitive/` の下。専用 API `SourceVaultCognitionAppendEvent` (`cognition.wl:42-46`) に載せられるかは未確認。だめなら平文の JSONL。
- セッションの境界: 焦点の変化が 30 分無い、または開いている集合の Jaccard が 0.3 未満。
- 候補の条件: 10 分以上・the KG の対象が 2 つ以上・各要素が 60 秒以上手前にあった (View から開いたものは 120 秒)。
- Session の超辺は自動では関係ログに書かない (同期するログに「一緒に開いていたもの」が出る)。候補を待ち行列に出し、採用したら O 層で書く。PL は要素の最大と 0.85 の大きい方。
- 記録と候補はどの LLM のプロンプトにも入れない (Cane I-13)。

### 4.12 チャット欄 (P3)

- P3 に回す理由: (1) 骨格 11 節。(2) 止めずに呼べる入口は `ClaudeQueryAsyncSilent` だけ (`claudecode.wl:21971-22006`。`ClaudeQueryBg` は同期で PrivacyLevel を受けない `20756-20764`、`$NBLLMQueryFunc` は nb が要る `47063-47071`)。(3) 振り分けは `privLevel <= 0.5` ならクラウド (`21753-21789`) で、骨格 7 節と 0.5 ちょうどで食い違う。(4) 問いと答えがログに残らないかが未確認。
- 流れ: `iTKVCore["ChatContext", <|"Rows", "Question", "Tier"|>]` → `<|"Prompt", "MaxPL", "Sources" -> {<|"N", "Id"|>…}|>` → 送り先を先に表示 →
  `ClaudeQueryAsyncSilent[prompt, cb, PrivacyLevel -> If[maxPL >= 0.5, Max[maxPL, 0.51], maxPL], AutoCellize -> False, "ResponseFormat" -> "PlainText"]`。
- callback は store に足して `$iTKVDraw++` だけ。`"Error: …"` はそのまま出す。手元のモデルが無ければ送らない。
- 出典: 答えの `[n]` を Sources と照合し、無い番号は落とす。番号に [開く]。履歴は段ごと・20 件・メモリだけ。

### 4.13 入口

- RoutineWork パレット: `SourceVault_seriesview.wl` は生成物 (`:12-14`)。下書き `test codes/_series_drafts/SourceVault_seriesview_draft.wl` の `iSVSPPaletteContent[]` (生成物の `:1204-1262`) の「検索」の節 (`:1224` の後) に `iSVSPButton` (`:1193-1202`) で「関連 (the KG)」を足し、登録簿 `$iSVSPSearch` (`:857-877`) に `"search:thekgmap"` (`SourceVaultTheKGMapView`、`"Window" -> False`) を足す。変換は `python -I "test codes/_llmdefense_handoff_20261114/to_ascii_wl.py" <下書き> SourceVault_seriesview.wl`。
- 発表パレット: `ShowSlideTalkPalette[]` (`SlideWorkflow.wl:12778-12884`) の「プロジェクト一覧 …」(`12787-12790`) の後に `iSWNavButton` (`12508-12515`) で 1 個。処理 `iSWShowTheKG[]` は `iSWShowProjects[]` (`12763-12775`) と同じ弱結合で、`"Tier" -> "Cloud"` で開く (発表中の画面に機密の題を出さない)。直す前に bak/ へ退避。
- 式: `SourceVaultTheKGAssistView[]`・`SourceVaultTheKGMapView[]`・`SourceVaultTheKGSetsView[]`。

### 4.14 弱結合

- `iTKVDefinedQ[name]` = `Names[name] =!= {} && Length[DownValues[Symbol[name]]] > 0` (`seriesview.wl:713-716`。名前は引数で渡す `claudecode.wl:8273-8282`)。
- `iTKVHoldFE[expr]`: `ClaudeCode`ClaudeHoldFrontEnd` (`claudecode.wl:8305-8306`) があれば包む (型は `privacy.wl:237-242`)。
- 無いとき: core →「読み込まれていない」。claudecode → 追従とチャットを出さない。SlideWorkflow → デッキはパスだけ。NBAccess → [リンクを足す] は式の表示と [コピー]。

## 5. 既存コードとの接続点 (4 節に書いたもの以外)

| 使うもの | 場所 | 使い方 |
|---|---|---|
| `ClaudeRegisterPollingTick` | `claudecode.wl:8059-8074` | P3 の追従の登録 |
| `iClaudeFETalkingQ`・`iClaudeFEHeldExternallyQ` | `claudecode.wl:8231-8232`・`8287-8290` | private。同じ判定を自前で持つ |
| `ClaudeQueryAsync` の Options | `claudecode.wl:21561-21572` | チャットに渡すオプション |
| store と描き直しの型 | `seriesview.wl:50-105` | 2.5 |
| 連打よけ・窓・パレット本体 | `seriesview.wl:787-804, 808-821, 1281-1290` | `iTKVRun`・カードの窓・入口 |
| メモリだけの View | `nbindex.wl:1125-1158` | 「もう一度使う」・枠 |
| 読み込み順 | `SourceVault.wl:16751-16819` | 6 節 |
| `SlideGraphSpec` の usage | `SlideWorkflow.wl:283` | 公開記号であること |
| パレットのボタン | `SlideWorkflow.wl:12445-12453` | `InputNotebook[]` に選択を戻す型 |
| Dynamic の中で図を作る既存例 | `SlideWorkflow.wl:17974-17994` | まねしない |
| `SourceVaultSlideNotebooks` | `SourceVault_slideproject.wl:482-492` | core の対応表の元 |
| 既存の「開く」の表 | `SourceVault_crosslink.wl:496-515` | 開く動作の記述の元 |
| FE 試験の雛形 | `test codes/SourceVault_integrityview_fe_test.wls:1-45` | 7 節 |

## 6. ファイルの配置・読み込み順・結線

- `SourceVault_thekgview.wl` (新規・UTF-8・見積もり 90〜110 KB)。私的文脈 `SourceVault`TheKGViewPrivate``、内部の接頭辞 `iTKV` (`TheKG`・`iTKV` は全 .wl で 0 件)。FE 専用で service の読み込み一覧には入れない (integrityview と同じ `SourceVault.wl:16814-16815`)。
- 読み込み順: `SourceVault.wl:16819` の `"SourceVault_seriesview.wl"` の後ろに `"SourceVault_thekg.wl", "SourceVault_thekgview.wl"`。読み込みのときは定義と契約の登録だけ (FE に触らない・tick を登録しない)。
- P3 の追従と記録が 30 KB を超えるなら `SourceVault_thekgfocus.wl` に分ける (4 本の枠の相談)。
- 結線: 下書き `SourceVault_seriesview_draft.wl` (4.13)、`SlideWorkflow.wl:12763-12790` の付近、窓の印 (9.2 の 10)、`SourceVault_info/docs/api_thekgview.md`、`SourceVault_info/privacy/privacy_reviewed.m`。

## 7. 試験の計画

共通: 一時フォルダ `$TemporaryDirectory/thekgv_<uuid>`。読み込み前に `$SourceVaultRoots` と `SourceVault`$SourceVaultProvSpoolRoot` を向ける。claudecode を読むなら `ClaudeCode`$ClaudeFreezeLogEnabled = False`。.wls は ASCII。1 本ずつ。core は `$iTKVCoreNames` を、呼ばれた回数を数える作り物に差し替える。

1. `test codes/SourceVault_thekgview_test.wls` (`wolfram.exe -noinit -script`)
   - `SourceVaultTheKGFocusResolve`: 4.1 の表の各行を作り物の Win で。 `iTKVLatch`: 入力先が普通の窓 / 補助 View / 無し。
   - store: 行の上限・`MaxPL` (数でなければ 1.0)・8 個の上限。 `iTKVBody`: 空の 5 通り、「未確認」の印、ボタンの式の文字列が viewId と Id だけ。
   - 地図: 240 個の上限、各タイルの上面の重心で `iTKVMapClick` がそのタイルを返す。
   - 弱結合: core・claudecode・NBAccess が無くても各 View が式を返しメッセージが出ない。公開名の衝突が無い。
   - (P3) 記録の行に題名・パス・検索語が無い。セッションの境界。`iTKVFETalkingQ` が真なら tick が FE を読まない。
2. `test codes/SourceVault_thekgview_fe_test.wls` (`wolframscript -file`、`UsingFrontEnd`)
   - 一時フォルダの .nb を 3 つ開く (SlideStory と `KGNode:` のあるもの・普通のノート・印 `TheKGRef` のある窓) → `iTKVObserve[]` の参照。
   - `iTKVBody[vid]` の式を Rasterize してメッセージ 0 (Dynamic を含む式は Rasterize しない)。
   - Dynamic の中身を `FirstCase` で取り出して評価し、core の呼び出しが 0 回。[更新] の式を評価し、core が 1 回ずつ・`"Ready"`。
   - 塗られないこと: 補助 View を `Visible -> False` で開き、`Block[{EvaluationNotebook, EvaluationCell}, …]` でそのセルを指して更新を走らせ、`CurrentValue[cell, Background]`・`CellDingbat` が前後で同じ (`test codes/claudecode_confidential_palette_test.wls` の型)。`"Document"` でも同じ。
   - [リンクを足す]: Input セルが 1 つ増え、出力セルは無く、記録の関数は呼ばれない。 時間: [更新] 1 秒・地図 3 秒 (値を残す)。
3. 既存の回帰: `test codes/_llmdefense_handoff_20261114/regress.sh`、`test codes/SourceVault_privacy_gate.wls`、series の View の試験。
4. 実機 (所有者の FE): 入力欄に打てる・IME・Enter・`InputNotebook[]` の値・窓の位置・ほかのパレットとの干渉・地図のクリック。

使い方のノート `SourceVault_info/docs/examples/thekg_assist_usage.nb` (入力セルだけ・ユーザー名の入ったパスを書かない): 開く / 種類を固定して開く / 検索語を式で渡す / 集合の一覧とカード / 地図 / 現在地 / リンクとタグ・要約の式 / 実機で確かめる項目 / (P3) 追従と記録。

## 8. 段階

| 段 | 入れるもの | 受け入れ条件 |
|---|---|---|
| P1 | 種の形 (2.3) と Scheme (2.2) の合意、`SourceVaultTheKGFocusResolve` と試験 | core が Seeds をそのまま受ける |
| P2 | 押したときの観測、補助 View、種類を固定した複製、集合の一覧とカード、地図、現在地のボタンと訂正、入口 2 つ、隠れた FE の試験、使い方のノート | 試験 1・2 が通る。実機の項目を所有者が確かめる。[更新] 1 秒・地図 3 秒。パレットが塗られない。core・claudecode が無くても開く |
| P3 | 追従、記録、Session の候補、チャット欄 | 追従を入れて 1 日使い FE が固まらない。記録に本文が無い。0.5 以上の文脈がクラウドに出ない (所有者の runtime の経路で確かめる) |
| P4 | 意味の地図、`Nearest` の当たり判定 | 実データで 3 秒以内 |

## 9. 骨格への異議・未確認・所有者の判断

### 9.1 異議 (根拠と代案)

1. 骨格 11 節は「現在地のボタン」を P2、「開いているノートブックの集合の観測」を P3 に置くが、現在地の種は開いている集合を含む (骨格 8 節)。代案: 押したときの観測は P2、自動の観測と記録が P3。
2. Session の超辺を自動で関係ログ (同期する) に書くと、骨格 6 節の「フォーカスの記録は同期しない」と衝突する。代案: 候補に留め、採用したものだけ O 層で書く。
3. 骨格 7 節の「0.5 以上はクラウドに出さない」に対し、`ClaudeQueryAsync` は 0.5 ちょうどをクラウドへ送る。the KG の側で 0.51 に上げて渡す (claudecode は変えない)。
4. 骨格 9 節の Dataset の規約は、補助 View を Grid で組むことで満たす (Dataset を使わない)。

### 9.2 ほかの領域への要求

1. core の関数の名前と引数の確定 (2.6)。Seeds (2.3) をそのまま受けること。
2. 参照 → Id の正規化。Scheme (2.2) を受け、メモリの対応表だけで引く (ファイルを読まない・解錠を尋ねない)。パスの正規化も。
3. 関連: `"Linked"` と `"Suggested"` を分ける。行に `Layer`・`Basis`・`Why` (本文を含まない 1 行)・`Via`・`PrivacyLevel`。既リンク・同じ文書・隠したものは除く。`"Unread"`。オプション `"Kinds"`・`"Tier"`・`"PerKind"`・`"Query"`・`"Layers"`。1 秒で打ち切り。FE に触らない。
4. View 用の入口は `SourceVaultNotePrivacy` を呼ばず、PL を値で返す。
5. 現在地: `Regions`・`Alternatives`・`Reason`・`Certainty` と、訂正 (`WhereFix`) の受け口。
6. 集合: 焦点を含む超辺の行、1 件の詳細 (役割つきの要素・上限と offset)、注釈の関数。
7. 採否・隠す・リンクの追加と、その取り消しのイベント。
8. 開く動作は記述 (2.4) で返す。
9. 地図の行を projection から数 ms で。段で見える分だけ。
10. 窓の印 `TheKGRef` を既存の View の窓に足す (CreateDocument に 1 オプション): `maildb.wl:4572-4577, 5205-5206`、`mailbrowse.wl:641-656`、`oopsseed.wl:1539, 1684-1701`、`knowledgehome.wl:487, 493`、`SlideWorkflow.wl:18022-18026`。
11. 保管: フォーカスの記録の置き場と書き込みの関数、検索語を core のログ・キャッシュにも残さないこと、チャットの文脈の束 (P3)、3 本目のファイルの可否。
12. 「ユーザーのノート」の判定に the KG の窓の除外を足す: `claudecode.wl:36804-36809`、`SlideWorkflow.wl:3025-3027, 3236-3238`、下書きの `iSVSPRefreshNotebook`。

### 9.3 未確認

- 補助 View に打てるか、IME、Enter、そのとき `InputNotebook[]` が何を返すか。`Notebooks[]` の順が手前からか。
- `Options[nb, {…}]` が 1 往復で返すか。観測の所要時間 (見積もりだけ)。
- `EventHandler` の `Method -> "Queued"` と `MousePosition["Graphics"]`。
- デッキの TaggingRules に GraphId が無いこと。`SourceVaultCognitionAppendEvent` に載せられるか。`ClaudeQueryAsyncSilent` が問いと答えをログに残すか。
- 契約の `"Class"`・`"Exit"` の値の組。series の View の試験がボタンの数を数えているか。

### 9.4 所有者の判断が要る点

1. [リンクを足す] の既定: 式テンプレートを挿す (案) か、その場で記録するか。
2. 補助 View にキー入力を許すこと (4.4 の影響) と、9.2 の 12 の変更。
3. 9.2 の 10 の、既存の View 5 ファイルに印を足す変更。
4. 入口を作成パレットと Claude Code パレットにも置くか。発表パレットからは「出せる段」で開く案でよいか。
5. 追従と記録 (P3) の既定を切にする案、生の記録 90 日、Session を自動で書かない案でよいか。
6. 地図の高さ = 直近 30 日の更新件数でよいか (P2 では参照回数の記録が無い)。
7. チャット欄を P3 に回す案でよいか。
