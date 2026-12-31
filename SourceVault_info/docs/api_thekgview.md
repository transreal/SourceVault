# SourceVault_thekgview API リファレンス

## 概要
the KG（統合知識グラフ）の View 層（P2 前半）。core（SourceVault_thekg.wl・thekgadapters.wl・thekgengine.wl）の返すものを描くだけの層で、core が無くても読み込める。Context は `SourceVault``。内部は `SourceVault`TheKGViewPrivate``。
- 公開 View は所有者の操作。所有者の直接の評価以外（提案コードなど）には Refused または 1 行の断りを返す。
- パス・題名は観測結果（Focus の Ref）の外に出さない。[開く] の戻り値・状態・窓の印・メッセージにも入れない。
- Options は未知のキーを渡すと `Failure["TheKGBadArgument", <|"Reason" -> "UnknownOption"|>]`。非連想・非規則も `"Options"` で同 Failure。

## 設計上の決まり
- 計算と FE の読みは Queued のボタンと関数の主評価の中だけ。Dynamic・tick の中では FE も core も呼ばない。
- Dynamic は描き直しの合図 `$iTKVDraw` で、`$iTKVStore` の状態から式を組むだけ。
- 窓の題・件名・要約は箱の印を外してから描く。
- 式を挿す先は一覧を作ったときの手前のノート（状態の `"FrontNb"`）。
- パレット（WindowClickSelect -> True）は入力欄がキーを持つ間、選ばれた窓にも入力先にもなる。操作後に `"Release"` で手放し、検索欄クリックで `"Arm"` で戻す。
- 機密: `SourceVaultTheKGFocus` は PrivacyLevel 1.0（ノートブックのパスを含む）。行の PL が 0.5 以上なら赤い印、窓の枠は最大 PL 0.5 以上で赤枠「機密 PL x.xx」。
- 窓の属性だけを読み、セルの本文は読まない。何も保存しない。

## 公開関数

### SourceVaultTheKGFocusResolve[win] → Association | Missing
窓の属性の連想 win（"Title"、"Path"、"Frame"、"Floating"、"Saveable"、"Visible"、"AutoTitle"、"Ref"、"TheKG"）から、その窓が指す参照 `<|"Scheme", "Value"|>`（か the KG の Id）を返す。純関数で FE に触らない。
取れないときは `Missing["TheKGWindow" | "Palette" | "Hidden" | "System" | "Unsaved"]`。件名やラベルだけの題名からは推定しない。

### SourceVaultTheKGFocus[opts]
いま開いている窓を 1 回だけ観測して焦点を返す。SourceVaultTheKGRelated などにそのまま渡せる。パスを含むので所有者の直接の評価にだけ答える。
→ `<|"Status", "At", "Front", "Open", "Skipped", "OpenHash", "Seeds", "PrivacyLevel" -> 1.|>`
Options: "MaxWindows" -> 40 (観測する窓の上限)

### SourceVaultTheKGAssistView[opts]
いまの作業に関連するものを the KG から並べる補助の窓を開く。もう開いていれば同じ窓を読み直す。所有者の操作。
→ 窓の NotebookObject（"Window" -> False では式。所有者の直接の評価にだけ返す）
Options: "Query" -> "" (探す語), "Tier" -> "l" (手元の段。"c" は人に見せてよいものだけ。開いている窓があれば省くとその窓の段のまま。段が不明なら "c"), "Classes" -> All ("Slide"、"Paper"、"Notebook"、"Mail"、"Discussion"、"Set" の並び), "PerClass" -> {6, 5} (区分ごとの件数), "LinkMode" -> "Template" ([採用] で式を挿す。"Direct" はその場で記録), "Window" -> "Palette" ("Document" は普通の窓、False は式)
例: SourceVaultTheKGAssistView["Query" -> "熱方程式", "Classes" -> {"Paper", "Slide"}, "Window" -> "Document"]

### SourceVaultTheKGOpen[id] → Association
the KG の Id が指すもの（ノートブック・メール・OOPS・論文・Eagle・URL）を、それぞれの既存の「開く」で開く。所有者の操作。
集合と知識グラフの点は補助 View の行の [カード] でその View の中にカードを出す（式から直に呼ぶと "Unavailable"）。
→ `<|"Status" -> "Opened" | "NotFound" | "Unavailable" | "Failed" | "Refused" | "NoFrontEnd", "Id", "Action", "Reason", "Marked"|>`。パスや題名は含まない。
閲覧の記録を書く SourceVaultCrossLinkOpen は呼ばない。メールだけは相手が開いた回数と時刻を記録する。

### SourceVaultTheKGStatusView[] → Expression
the KG の状態の表（構築の時刻と大きさ、書きかけ、古いもの、読めていない出どころ、語彙索引の有無、後から登録した adapter と生成器）を返す。ストアは読まない。

### SourceVaultTheKGBuildAsync[opts]
the KG の構築（SourceVaultTheKGBuild と SourceVaultTheKGLexicalBuild）を別プロセスで始め、すぐに返る。所有者の操作（承認ヘッド）。同時に 1 本（メールの仕事とも共有）。
→ `<|"Status" -> "Submitted", "JobID"|>` | `<|"Status" -> "Busy", "Reason" -> "BuildRunning", "JobID", "StartedAt"|>` | `<|"Status" -> "Unavailable", "Reason"|>`
Reason: "CoreUnavailable" | "JobFunctionNotLoaded" | "SubmitFailed" | "NotSubmitted" | "AlreadyRunning" | 送信側のエラー文字列（"NoSeat"、"StartProcessFailed" など）
Options: "Adapters" -> All (All | None | {___String}), "Slow" -> False (時間のかかる分も読む。True/False のみ), "Force" -> False (True/False のみ)
不正な値は `iTKVBadArg` の Failure（"Adapters" / "Slow, Force"）。

### SourceVaultTheKGWhereView[opts]
いまの作業が the KG のどこに当たるか（現在地）の帯だけを表示する。所有者の直接の評価にだけ答え、何も記録しない。
→ 窓の式（Dynamic）。Tier が "c" | "l" 以外は BadArgument。
Options: "Tier" -> "l"

## 戻り値の共通形
- 拒否: `<|"Status" -> "Refused", "Reason" -> "OwnerDirectOnly", "Actor", "Hint"|>`（Direct 要求の関数）
- core 未ロード: `<|"Status" -> "Unavailable", "Reason" -> "CoreUnavailable", "Hint"|>`

## 内部の構成（参考）
- `$iTKVCoreNames`: 鍵 → core 公開関数（Id, Seeds, Related, Sets, Where, Decide, Edge, Incident, Resolve, Node, AddEdge, MapRows, Status, Adapters, Build, LexicalBuild, LexicalRank, ChatContext）。未ロードは `Missing["CoreUnavailable", 鍵]`。
- `$iTKVFE`: FE に触る関数の表（Ready, Talking, Windows, Input, Selected, Read, OpenFile, Document, Browse, Select, Place, Release, Armed, Arm, Palette, Window, Insert, Copy）。試験はこの表を差し替える。
- `$iTKVStore` / `$iTKVDraw`: 描く状態とその合図（カーネルのメモリのみ、上限 `$iTKVStoreMax` = 8）。
- `$iTKVOpeners`: 開く関数の表。`$iTKVChatPort`: チャット（SourceVault_thekgchat.wl）の口。`$iTKVLater`: 時限処理。
- `$iTKVPublic`: 登録用の契約。View = {AssistView, Open, StatusView, WhereView}、Result = {Focus}、None = {FocusResolve, BuildAsync}、Approval = {BuildAsync}、Confidential = {{Focus, 1.0}}。読み込み時に `iTKGRegisterPublic` で登録し、承認対象のシンボル（`$iTKVFE`、`$iTKVCoreNames`、`$iTKVOpeners`、`$iTKVLater`、`$iTKVChatPort`）を `NBRegisterApprovalSetSymbols` に渡す。
- 定数: `$iTKVWidth` = 440, `$iTKVRowMax` = 60, `$iTKVSetMax` = 8, `$iTKVRepeat` = 0.3, `$iTKVUndoSeconds` = 8, `$iTKVFixSeconds` = 20, `$iTKVJobSeconds` = 3600, `$iTKVBusyTries` = 20, `$iTKVBusyPause` = 15。

## 状態の表（StatusView の行）
Key: Core, Incomplete, Built, Visible, Size, LogNewer, Stale, Unread, Lexical, Job, CustomAdapters, CustomGenerators。Level: "OK" | "Warn" | "Info"。
adapter 名: kg, slideproject, registries, sources, onwork, mail, oops。
別プロセスの構築の状態: "None" | "Running" | "Overdue" | "Done" | "NotLanded"。

## 現在地の帯
Certainty: "Sure"（●）| "Roughly"（◐、「だいたい: 」）| "Unknown"。ボタン: [現在地]・[理由]・[ここではない]・[どれでもない]。選ばれなかったものを Exclude して呼び直す（表示だけで記録も学習もしない）。