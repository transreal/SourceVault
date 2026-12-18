# SourceVault_series API リファレンス
Context: `SourceVault``。ソースは ASCII のみで、UTF-8 草稿から生成される。このファイル (SourceVault_series.wl) は直接編集しない。

## 概要
作業系列モジュール(文書 04「定型業務の検出と自動化」v0.4 のメール入口部分)。文書 15 に基づき、仕事の多くはメールから始まるものとして扱う。
(1) メール索引を作業項目に分ける。1 件の用件はスレッドの 1 回分で、同じ件名が数か月後に再び来た場合は新しい項目になる。全項目にちょうど 1 つの業務状態を付け、黙って落とす項目を作らない。
(2) 送信元ドメイン × 件名の正規形から、定型業務の系列(周期 Month / Quarter / Term / Year ほか)を索引だけで検出する。新しい項目を過去の回と、所有者がその回をどう処理したかに結び付ける(文書 04 6.1 節)。
(3) 所有者の判断を追記専用の台帳に残す。台帳は機械・月ごとに 1 ファイルで、ID と状態などのみを持ち、メール本文は持たない。
決定的に動く。状態の判定と系列の検出は LLM、ネットワーク、メール本文を使わず、索引の行を読む。例外は、回数(第N回)で呼ばれるイベントの開催日の読み取りで、件名と概要に日付が無いときは保存済みの本文をカーネル内で読む(日付とフラグだけを保存し、外へ送らない)。
副作用は E0(読み取り)が基本。E1/E2a は所有者の操作時だけで、台帳 1 行の追記と、既存 mailagenda 関数によるノートブックまたは todo の作成(プロジェクトのフォルダの作成を含む)である。
状態を変える関数は所有者の操作(NBAccess の承認ヘッド)。束縛された Model / MCP / Service 主体は提案と自分の進捗報告しかできない。それ以外の所有者専用操作は <|"Status" -> "Refused", "Reason" -> "OwnerOnly", "Actor" -> ...|> を返す。主体は引数ではなく束縛された principal から決まる。
モデルを使うのは SeriesLabelRefresh(ローカル LLM)と埋め込み(ローカル埋め込みモデル)だけ。送り先はローカルのみで、クラウドには送らない。ラベルは SeriesLabelRefresh を呼んだときだけ付ける。埋め込みは SeriesEmbedRefresh のほか、未計算が少ないとき($SourceVaultSeriesEmbedAutoMax 以下)は一覧作成時に自動計算する。

## 作業状態
Proposed(提案中) / Reproposed(再提案) / InProgress(処理中。Actor は "Owner" か "LLM") / Pending(保留) / Done(処理済み) / Rejected(却下) / NoAction(対応不要) / Unclassified(未判定)
`SourceVaultMailWorkStatesFor` の指定: "Open" = 未処理(Reproposed, Proposed, Unclassified, InProgress, Pending)、"Untracked" = 業務に未反映(Reproposed, Proposed, Unclassified)、"Closed" = Done, Rejected, NoAction。
却下した項目は、新着が届くか、〆切の $SourceVaultMailWorkDeadlineLeadDays 日前になると "Reproposed" になる。保留は期限切れか新着で "Proposed" に戻る。

## 共通オプション
作業項目を読む関数の多くは次を受け付ける(以下「共通オプション」)。
"Mails" -> Automatic, "Interactions" -> Automatic, "Resolutions" -> Automatic, "Events" -> Automatic, "Todos" -> Automatic, "OwnerEmails" -> Automatic, "OrgEmails" -> Automatic, "NotebookStatusFunction" -> Automatic, "NotebookLinks" -> Automatic, "Now" -> Automatic (以上は主に試験用の差し替え), "Window" -> Automatic (日数), "MBox" -> Automatic, "States" -> All, "MaxPrivacyLevel" -> 1.0

## 作業項目・状態

### SourceVaultMailWorkItems[opts]
メール索引を作業項目に分け、全項目に状態を 1 つ付けて返す。
→ <|"Items", "Counts", "Total", "HiddenByPrivacy", "MaxPrivacyLevel"|>
"Counts" と "Total" は "MaxPrivacyLevel" 以下の全項目が対象で、Counts の合計 = Total。"Items" は "States" で絞った後のもの。"HiddenByPrivacy" は機密度で隠した件数。
Options: 共通オプション。"States" -> All (All | "Open" | "Untracked" | "Closed" | 状態名 | そのリスト), "Window" の既定は $SourceVaultMailWorkWindow
項目のキー: "WorkId", "RecordId", "RecordIds", "Subject", "From", "Date", "FirstDate" (日時は AbsoluteTime), "MailCount", "InboundCount", "Category", "Priority", "Deadline", "Summary", "MBox", "ShardKey", "PrivacyLevel", "Attachments", "State", "StateLabel", "Actor", "Reasons", "Score", "Flags", "Until", "Track" (<|"Kind" -> "Notebook" | "Todo" | "Reply" | None, ...|>), "Tracked", "SeriesId", "SeriesMemberId", "SeriesKey", "SeriesCount", "PreviousCount", "SeriesStatus" ("Confirmed" | "Proposed" | "None"), "GenericTitle", "Business" (<|"BusinessId", "Name"|> か Missing), "WorkKind" ("Recurring" | "OneOff")
引数が合わないときは空の結果を返す。

### SourceVaultMailWorkStateMap[rids | All, opts] → Association
RecordId -> <|"State", "Label", "Short", "Actor", "WorkId", "Tracked", "Flags"|>。メール一覧の「業務」列と絞り込みが使う。
Options: 共通オプション。"Window" の既定は $SourceVaultSeriesWindow。

### SourceVaultMailWorkStateMap[rows, opts] → Association
rows は "RecordId" と "Date" を持つメール行のリスト。期間は最も古い行から決め、索引に無い行は rows 自体から判定する。

### SourceVaultMailWorkBadge[e] → Expr
業務状態の短い印を返す。e は StateMap の値か作業項目。LLM 処理中は "L"、Flags があれば "+" が付き、状態名は Tooltip に出る。

### SourceVaultMailWorkStatesFor[spec] → {状態名...}
絞り込みの指定(All / Automatic / "Open" / "Untracked" / "Closed" / 状態名 / そのリスト)を状態名のリストにする。解釈できない指定は全状態。

### SourceVaultMailWorkAct[ref, action, opts]
作業項目(ref は RecordId か WorkId)に所有者の判断を記録する。
action: "Accept" (採用), "Reject" (却下), "Defer" (保留), "Done" (処理済み), "Reopen" (判断を取り消す), "Propose" (対応不要と判定された項目をタスクにする), "NoAction" (対応不要), "Seen" (追跡中の項目の新着を確認した。処理中のまま新着の印を次の着信まで消す), "LLMStart", "LLMDone"
モデルが呼べるのは "Propose"・"LLMStart"・"LLMDone" だけ。
記録先は追記専用の台帳 `<mail store>/work/events-<機械>-<年月>.jsonl`。
→ <|"Status" -> "OK", "Action", "RecordId", "WorkId", "EventId", "Actor"|>。失敗は "Status" -> "Failed" ("Reason": "UnknownAction" | "UnknownWorkId" | "LedgerWriteFailed")、権限外は "Refused"。
Options: "Via" -> None ("Accept" 時: "Notebook" | "Todo" | "Reply" | "Manual"。省略は "Manual"), "Until" -> Automatic ("Defer" の期限: 日数 | Quantity | DateObject | 日付文字列。既定は 7 日後), "Reason" -> None, "NotebookPath" -> None, "TodoId" -> None, "SyncAgenda" -> True (所有者の Done / Reject / NoAction / Reopen を旧 mailagenda の層にも反映する), 共通オプション
例: SourceVaultMailWorkAct[rid, "Defer", "Until" -> 3]

### SourceVaultMailWorkAccept[ref, via, opts]
提案を採用し、実際の作業の入れ物を作る。台帳に Accept を記録し、項目は「処理中」になる。所有者の操作。
via "Notebook": 継承ノートブックを $onWork に作る。過去の回の関連資料と関連ファイルの一覧付き。添付のあるメール、繰り返す業務の項目、日付のあるイベントは、<日付>-<題名> のフォルダを作ってその中に置く。同じ年度の上位業務のフォルダが $onWork にあれば再利用する。
会議のように年に何度も開かれる業務(件名に開催日か回数「第N回」が書かれる。$SourceVaultSeriesEventMinPerYear)は、イベントごとのフォルダ <開催日>-<名前>(例 20261120-全学教授会)に置き、同じイベントのメール(再送・資料・議事要旨)だけが同じフォルダを使う。別の回のフォルダは使わない。回数だけが件名にある会議の開催日は、その回のメールの概要と本文から読む(どこにも無ければ <メールの日付>-第N回<名前>)。$onWork のフォルダが業務のイベントを「第N回 …」のサブフォルダで持つときは、その回のサブフォルダに置く。
via "Todo": 単独の todo を作る。
via "Reply": 返信ノートブックを開く。
via "Manual": 台帳への記録だけを行う。
→ "Notebook": <|"Status", "Via", "RecordId", "NotebookPath", "RelatedCellsAdded", "RelatedFiles" (件数), "Business", "Folder", "FolderReused", "Event" (イベントのキー)|>。"Todo": <|"Status", "Via", "RecordId", "TodoId"|>。ほか: <|"Status", "Via", "RecordId"|>。失敗の "Reason": "UnknownWorkId" | "MailAgendaUnavailable" | "InheritFailed" | "InheritTodoFailed"
Options: "Open" -> True (作ったノートブック / 返信を開く), "Notebooks" -> Automatic, "Folder" -> Automatic (True: 必ずプロジェクトフォルダ, False: 作らない), "Directory" -> Automatic (置き場の基点。既定は $onWork), "EagleRows" -> Automatic, 共通オプション

### SourceVaultMailWorkEvents[] → {Association...}
台帳の出来事(全機械分)を時刻順に返す。各行は "EventId", "At", "AtUnix", "AtAbs", "Machine", "Type" などを持つ。

### SourceVaultMailTaskProposals[opts]
未処理の作業項目に、系列(定型業務)の照合・過去の回の一覧・前回の対応・対応の案を付けて返す。表示は SourceVaultMailTaskProposalsView。
→ SourceVaultMailWorkItems と同じ形。各項目に "Series", "WorkKind" ("Routine" | "Recurring" | "OneOff"), "MatchStatus" ("Confirmed" | "Proposed" | "None"), "OccurrenceKey", "Previous", "Notebooks", "Similar", "Counterpart" (昨年度の対応する段階), "Plan" (<|"SuggestedAction" -> "Reply" | "Notebook" | "Todo" | "Confirm", "Basis", "PredictedDue"|>) が加わる。
Options: "States" -> "Open", "Notebooks" -> Automatic, "MaxPrevious" -> 3, ほかは共通オプション

### SourceVaultWorkPathResolve[path] → String | Missing["NotFound"]
ノートブックや台帳に書かれたパス(ファイルかフォルダ)が今どこにあるかを返す。見つからなければ Missing["NotFound"]。
$onWork は未処理のノートや Todo が残っているあいだの置き場で、済んだものは $offWork の年度のフォルダ(名前の先頭の日付の年度、4 月始まり)へ移る。
書かれた場所に無ければ、$onWork、$offWork のその年度、ほかの年度の順に同じ相対パスを探し、同じ先頭を持つより長い名前に改名されたファイル(一意の場合)も調べ、最後にファイル名で $onWork と $offWork を探す(フォルダへ移したノート)。
ほかのコンピュータのパス(別のドライブ)は、根のフォルダの名前(On Work / Off Work)で読み替える。

### SourceVaultWorkPathOpen[path] → String | Missing["NotFound"]
path を開く。書かれた場所に無ければ SourceVaultWorkPathResolve で今の場所を探して開き、見つからなければそう知らせる。非表示で開かれているノートブックは表示して前面に出す。
タスクのノートブックの「イベント」「関連資料」「関連ファイル」のボタンはこれを呼ぶので、フォルダが $offWork へ移ってもリンクは切れない。

## 系列(定型業務)

### SourceVaultSeriesDiscover[opts]
メール索引から定型業務の系列の候補を決定的に探す(文書 04 4.2 節のメール部分)。LLM は呼ばない。確定は所有者(SourceVaultSeriesConfirm)。
まとめる鍵は、差出人のドメイン × 件名の正規形(年度・日付・番号を除く)。件名が違っても、件名と概要の内容が近いもの(保存済みの埋め込み・ラベルがあればそれも使う)は 1 つの系列にまとめる。
間隔の中央値から周期を推定する: Frequent(20 日未満。4 回以上で規則的なもの)、Month(3 回以上)、Quarter(3 回以上)、Term / Year(2 回以上)。不規則な間隔は、同じ季節に繰り返すものを除き候補にしない。
→ 系列のリスト(対応した回数・回数・規則性の順)。各要素: "Type", "SeriesId", "Name", "Kind", "Source", "Period" (<|"Unit", "MedianDays", "Seasonal"|>), "Periodic", "Regularity", "Count", "SenderDomain", "Occurrences" (<|"Key", "Date", "RecordId", "Subject", "From", "MailCount", "WorkId", "ShardKey", "Handling"|>), "HandledCount", "Actionable", "NextPredicted", "PrivacyLevel", "Status" ("Proposed" | "Confirmed" | "Rejected"), "AutomationLevel", "InputAuthentication", "Members" (<|"SeriesId", "Name", "Count", "Status", "Label", "JoinedBy"|>), "Label", "MemberIds", "Similar"
Options: "IncludeNotifications" -> False (True なら所有者の対応も依頼らしいメールも無い系列を含める), "IncludeRejected" -> False, 共通オプション

### SourceVaultSeriesRelated[ref, opts]
作業項目(RecordId か WorkId)に対応する過去の回、その回の対応(返信・ノート・todo・確認のみ)、題名の近い作業ノートを返す(文書 04 6.1 節)。確認していない系列による対応には "MatchStatus" -> "Proposed" が付く。
→ <|"Status", "RecordId", "WorkId", "State", "PrivacyLevel", "Subject", "Date", "Attachments", "Business", "Series", "WorkKind", "MatchStatus", "OccurrenceKey", "Previous", "Notebooks", "Similar", "Counterpart", "Plan", "Topic" (上位業務の要約か Missing), "Event"|>。見つからなければ "Status" -> "NotFound"。
"Event" はこのメールのイベント(件名の開催日か回数「第N回」と、名前で決まる。上位業務の名前が読めないときは Missing): <|"Kind" -> "Dated" | "Year", "Name", "Date", "DateFrom", "Year", "Key", "DatesPerYear", "Events", "Ordinal", "DateKnown"|>("Ordinal" と "DateKnown" は "Dated" のみ。"Year" では "Events" は {})。
"DateFrom" は開催日の出どころ: "Title"(件名)、"Announced"(開催の知らせの概要・本文)、"LookedBack"(後のメールの概要・本文)、"Sequence"(前後の回のあいだにある既存のフォルダ)、"Nearest"(日付も回数も無いメール: 同じ名前の近いイベント)、"MailDate"(メールの日付)、"Unknown"(どこにも無い。"DateKnown" -> False)。
"Dated"(年に何度も開かれる会議など)では "Events" に同じ名前のイベントを新しい順に並べる。各要素は "Key", "Date", "Name", "Indices", "Current", "Mails" (<|"RecordId", "Subject", "Date", "Handling"|>), "Ordinal", "DateKnown", "Folder" (<|"Path", "Where" -> "OnWork" | "OffWork", ...|> か Missing。今年度と前年度のイベントだけ探す)。
そのとき "OccurrenceKey" は開催日(例 "2026-11-20"。開催日不明なら "第7回 (2026-11-25 着)" の形)、"Previous" の "Key" も開催日か回数になる。
Options: "Notebooks" -> Automatic (照合するノートブック行), "MaxPrevious" -> 3, 共通オプション

### SourceVaultSeriesConfirm[seriesId]
系列の候補を所有者が確定する(L0 の記録)。→ <|"Status", "SeriesId", "Decision", "EventId"|>

### SourceVaultSeriesConfirm[{seriesId, ...}]
複数の件名の型を 1 つにまとめたうえで(2 件以上の場合)、それぞれを確定する。→ <|"Status", "SeriesIds", "Decision"|>

### SourceVaultSeriesReject[seriesId | {seriesId, ...}]
系列の候補を却下する。却下した候補は再提案されず、関連の提示にも使われない。

### SourceVaultSeriesMerge[{seriesId, seriesId, ...}]
件名の型の違う系列(2 件以上)を 1 つにまとめる(所有者の操作)。

### SourceVaultSeriesDetach[seriesId]
自動でまとめられた件名の型を系列から外す(所有者の操作)。以後は内容が近くても自動ではまとめない。

### SourceVaultSeriesAddMail[seriesId, ref, opts]
メール(ref は RecordId か WorkId。作業項目全体)を系列に加える(所有者の操作)。
→ <|"Status", "SeriesId", "RecordId", "Generalized"|>
Options: "Generalize" -> True (True ならそのメールの件名の型も系列に加えて確定し、以後同じ件名のメールは自動で系列に入る), 共通オプション

### SourceVaultSeriesRemoveMail[ref, opts]
メールを系列から外す(所有者の操作)。外すのはそのメール(作業項目)だけで、同じ件名の新着は引き続き系列に入る。
→ <|"Status", "RecordId"|>
Options: 共通オプション

### SourceVaultSeriesInfo[seriesId, opts]
1 つの系列の中身を返す。
→ SourceVaultSeriesDiscover の要素と同じ形: 件名の型 ("Members"。自動で加わった未確認のものを含む)、各回 ("Occurrences") と対応、周期、内容の近い別の系列 ("Similar")。"Status" は "OK" で上書きされる(確定状態は "Members" の "Status" で見る)。無ければ <|"Status" -> "NotFound", "SeriesId"|>。
Options: 共通オプション

### SourceVaultSeriesDecisions[] → Association
SeriesId -> "Confirmed" | "Rejected"。

### SourceVaultSeriesGenericTitles[opts] → {Association...}
件名が用件を表さない(通知の語だけでできている)ため系列にしないメールの件名を返す。「お知らせ」「同報」のように、あらゆる通知が同じ件名で届くものが当たる。
行: <|"Title", "Sender" (差出人のドメイン), "Count" (用件の数), "Mails", "FirstDate", "LastDate", "PrivacyLevel"|>
こういう件名のメールは、系列にも「前回に対応した」の持ち上げにもならず、新しいメール 1 通ごとに別の用件として扱う(返信は元のメールの用件に入る)。判定の語は $SourceVaultSeriesGenericTitleWords。
Options: 共通オプション

## 上位業務(Business)
複数の件名にまたがる上位の定型業務(例:「大学入学共通テスト」)を扱う。

### SourceVaultBusinessConfirm[name, opts]
上位業務を所有者が確定する。業務に属するのは、件名に "Match" の語(既定は name。短い形「共通テスト」を指定できる)を含み "Exclude" の語を含まないメールと、SourceVaultBusinessAddMail で加えたメールで、SourceVaultBusinessRemoveMail で外したメールは除く。
2 つの業務の語を両方含む件名は、語の長い方の業務に入る。
name に BusinessId (biz-...) か確定済みの名前を渡すと、その業務の "Match"・"Exclude" を書き換える。
確定した業務の新着メールは点数によらず提案に上がり、「予定」の帯に出る(昨年度の対応する段階を確認のみ・却下にしていたものは除く)。
→ <|"Status", "BusinessId", "Name", "Match", "Exclude", "EventId"|>。失敗の "Reason": "UnknownBusiness" | "MatchTooShort" (語は 2 字以上) | "LedgerWriteFailed"
Options: "Match" -> Automatic (検索の語), "Exclude" -> Automatic (除外する語。文字列かリスト)
例: SourceVaultBusinessConfirm["大学入学共通テスト", "Match" -> "共通テスト"]

### SourceVaultBusinessReject[nameOrId, opts]
業務の候補を「業務ではない」と記録する(以後は候補に出さない)。確定済みの業務には確定を取り消す。所有者の操作。
→ <|"Status", "BusinessId", "Name", "Decision", "EventId"|>
Options: "Match" -> Automatic (検索の語)

### SourceVaultBusinessAddMail[nameOrId, ref, opts]
件名に業務の語を含まないメール(ref は RecordId か WorkId)を、確定した業務に加える。所有者の操作。
→ <|"Status", "BusinessId", "RecordId", "Type", "EventId"|>。未確定の業務は "UnknownBusiness"。
Options: 共通オプション

### SourceVaultBusinessRemoveMail[nameOrId, ref, opts]
件名に業務の語を含むが別の用件のメールを、確定した業務から外す。所有者の操作。戻り値は AddMail と同じ。
Options: 共通オプション

### SourceVaultBusinessInfo[nameOrId, opts]
1 つの業務の木を返す。業務 → 年度の回 ("Years"、4 月始まり、新しい順) → 段階 ("Steps")。
段階はメールの 1 回分ごとに、日付・件名・添付・対応・業務の状態・ノートブック ("Track")・前の年度の対応する段階 ("Counterpart") を持つ。
"Progress" は昨年度の段階を日付順に並べ(<|"Last", "ExpectedAt", "This", "Status"|>)、今年度に対応するメールが届いたか ("Arrived")、これからか ("Upcoming"。昨年の日付の 1 年後が目安 "ExpectedAt"。14 日前まで過ぎたものを含む)、時期を過ぎても届いていないか ("NotArrived") を示す。
"New" は今年度だけの段階。"Upcoming" は今後 "UpcomingDays" 日に時期が来る段階。
確定していない名前を渡すと、その語("Match" で短い形を指定できる)を件名に含むメールで同じ形の木を作る ("Confirmed" -> False)。
木は保存せず、呼ぶたびに索引と台帳から計算する。
→ <|"Status", "BusinessId", "Name", "Match", "Exclude", "Confirmed", "DefinitionStatus", "Count", "ThisYear", "Years" ({<|"Year", "Key", "Count", "Steps"|>...}), "Progress", "New", "Upcoming", "OpenCount", "MaxPrivacyLevel"|>。該当メールが無ければ "Status" -> "NotFound"。
Options: "Match" -> Automatic, "Exclude" -> {} (未確定の業務の除外語), "UpcomingDays" -> 45, 共通オプション

### SourceVaultBusinessDiscover[opts]
確定した業務 ("Confirmed") と、最近 ("RecentDays") のメールの件名から読んだ業務の候補 ("Candidates") を返す。
候補は、2 つ以上の年度にまたがって同じ名前(4 字以上)が件名に現れるもので、"MaxCandidates" 件まで。
候補にするのは、3 種類以上の違う件名が同じ名前で始まるものだけ。同じ件名が繰り返し届くだけのものは系列であって上位の業務ではない。多くの件名の末尾に現れる一般的な語も候補にしない。
→ <|"Confirmed", "Candidates", "ThisYear", "MaxPrivacyLevel"|>。各行は "BusinessId", "Name", "Match", "Status", "Count", "Patterns" (件名の種類の数), "ByYear", "ThisYear", "LastYear", "LastDate", "PrivacyLevel" と、確定行は "Exclude"、候補行は "Sample" (件名の例)。却下した候補と確定した業務に含まれる名前は出さない。LLM は使わない。
Options: "MaxCandidates" -> 30, "RecentDays" -> 120, 共通オプション

## 予定・関連ファイル

### SourceVaultSeriesAgendaItems[opts]
所有者が確定した系列(定型業務)または確定した上位業務に届いた新着メールのうち、所有者の確認が要るものを「予定」の一覧用に返す。
→ <|"Items", "Count", "MaxPrivacyLevel"|>
項目の "Need":
- "CreateNotebook": 新着があり、タスクのノートブックがまだ無い(確認して作る)。
- "ReviewNewMail": ノートブックや Todo で進行中の回に、その後で新着が届いた(確認する)。
"DueT" はメールの〆切。無ければ前回の対応までの日数から出した目安("DueBasis": "MailDeadline" | "LastLag")。
項目のキー: "Kind" ("SeriesMail"), "Need", "RecordId", "WorkId", "Subject", "From", "Date", "Deadline", "DueT", "DueBasis", "State", "MailCount", "SeriesId", "SeriesName", "BusinessId", "BusinessName", "SeriesLabel", "SeriesUnit", "OccurrenceKey", "PatternStatus" ("Confirmed" | "Proposed" | "Business" | "None"), "NotebookPath", "TodoId", "Summary", "PrivacyLevel"
確定した系列の新着は、分類や重要度の点数によらず提案に上がる(理由 "SeriesConfirmed")。
SourceVaultRoutineAgendaData / View がこれを読み、期日のある項目を日ごとの一覧に、全部を「定型業務の新着」の帯に出す。
状態は保存せず、呼ぶたびに索引と台帳から計算する。
Options: 共通オプション ("Window" の既定は $SourceVaultMailWorkWindow)

### SourceVaultSeriesRelatedFiles[ref, opts]
作業項目(RecordId か WorkId)に関連するファイルを探して返す。
→ <|"Status", "RecordId", "Subject", "NotebookPath", "Groups", "Count", "Notes", "MaxPrivacyLevel"|>
グループ ("Group") は 4 種:
- "Own": この業務のノートブックが入っているプロジェクトのフォルダのファイル。
- "Previous": 過去の回のノートブックが入っているフォルダのファイル(ノートブックとメールのリンクで決まる)。
- "OnWork": $onWork の直下で、業務の名前を含むか名前の中身が近いフォルダとファイル(未確認の候補)。
- "Eagle": Eagle の $SourceVaultSeriesRelatedEagleFolders のフォルダ(既定 ScanSnap)で、題名・要約・タグが系列のメールの内容と近いもの(未確認の候補)。
"Own"・"Previous" は決定的なリンクで "Confirmed" -> True。"OnWork"・"Eagle" は候補で False。
各グループは "Files" と "Total" を持ち、フォルダ系は "Folder"(Eagle は "Folders")を持つ。
"Notes" は取得できなかった理由("OnWorkUnavailable", "EagleUnavailable", "EagleOffline")。
ファイルの中身は読まない(名前だけ。Eagle は保存済みの要約とタグ)。
SourceVaultMailWorkAccept[ref, "Notebook"] がノートブックを作るときにこの一覧を「関連ファイル」として書き込む。ノートブック中の [関連ファイルを更新] (SourceVaultSeriesRelatedFilesRefresh) で作り直せる。
Options: "MaxPrevious" -> 6, "NotebookPath" -> Automatic, "OnWorkRoot" -> Automatic (既定は $onWork), "EagleRows" -> Automatic (Eagle の行の差し替え), 共通オプション

## 埋め込み(意味の近さ)

### SourceVaultSeriesEmbedRefresh[opts]
件名の型ごとの「件名 + 概要」を、ローカルの埋め込みモデル (Global`$embeddingEndpoint / Global`$embeddingModel) でベクトルにして保存する(同期しない LocalState/series/embeddings.wxf)。
保存済みの分は計算しない。送る前に距離の上限の検査 (ClaudeLocalLLMAccessCheck) を通し、クラウドには送らない。
モデルに届かないときは何も変えず、理由と対処を返す(系列の結び付けは語の一致に落ちる)。所有者の操作。
→ <|"Status" -> "OK" | "Partial" | "Unavailable", "Documents", "Embedded", "Remaining", "Model", "Reason", "Hint", "Fallback"|>
Options: "TimeLimit" -> 300 (秒), 共通オプション

### SourceVaultSeriesEmbedStatus[] → Association
意味による比較の状態を返す: "Enabled", "Model", "Endpoint", "Available", "Reason", "Hint", "CheckedAt", "StoredVectors", "Documents", "DocumentsWithVectors", "Mode" ("Semantic" | "Partial" | "Lexical")。

## ラベル(業務ラベル)

### SourceVaultSeriesLabelRefresh[opts]
件名の型ごとの「件名 + 概要」に、ローカルの LLM で業務のラベル(「学生の欠席指導」のような短い名詞句)を付けて保存する(同期しない LocalState/series/labels.wxf)。
既にあるラベルの一覧を見せ、同じ業務なら同じラベルを使わせるので、語を共有しない言い換えも同じラベルになる。繰り返す業務から先に付ける。
ラベルが同じで差出人のドメインが同じ件名の型は、未確認の型として 1 つの系列にまとまる(まとめるかどうかは決定的な規則で、モデルは判定しない)。
モデルはツールなし・思考なしの補完で呼び、送り先はローカルだけ(距離の上限の検査つき)。使えないときは理由と対処を返し、結び付けは埋め込みと語の一致に落ちる。
所有者の操作。
→ <|"Status" -> "OK" | "Partial" | "Unavailable", "Documents", "Labelled", "Moved", "Remaining", "Unchecked", "Reason", "Hint", "Fallback"|>
Options: "TimeLimit" -> 600 (秒), "MaxDocuments" -> 300, 共通オプション

### SourceVaultSeriesLabelStatus[] → Association
業務のラベルの状態を返す: "Enabled", "Available", "Reason", "Hint", "CheckedAt", "StoredLabels", "Documents", "DocumentsWithLabels", "Unlabelled" (未ラベルの件名の型の数)。

## 変数・パラメータ

### $SourceVaultMailWorkRoot
型: String, 初期値: 未設定(文字列でなければ <mail store>/work)
台帳の置き場。試験で差し替える。

### $SourceVaultMailWorkWindow
型: Number(日), 初期値: 60
作業項目として一覧に出す期間。

### $SourceVaultSeriesWindow
型: Number(日), 初期値: 1100
系列の検出と過去の回の照合に使う期間。

### $SourceVaultMailWorkProposeThreshold
型: Number, 初期値: 0.5
この点数以上を提案にする。

### $SourceVaultMailWorkEpisodeGapDays
型: Number(日), 初期値: 10
同じ件名の新しい (Re: でない) メールがこの日数より後に届いたら別の回にする。

### $SourceVaultMailWorkMaxReplyGapDays
型: Number(日), 初期値: 45
Re: でもこの日数より空いたら別の回にする。

### $SourceVaultMailWorkMinPriority
型: Number, 初期値: 0.25
重要度がこれ未満のメールは、過去に対応した系列でなければ提案にしない。

### $SourceVaultMailWorkDeadlineLeadDays
型: Number(日), 初期値: 3
却下した項目を、〆切のこの日数前に再提案する。

### $SourceVaultMailWorkSubjectCues
型: {String...}, 初期値: {"依頼", "お願い", "相談", "ご確認", "確認依頼", "回答", "提出", "締切", "〆切", "出欠", "調査", "照会", "要返信", "ご意見", "査読", "推薦", "申請", "至急", "リマインド", "request", "please", "action required", "reminder", "rsvp", "review"}
件名にあれば依頼の手がかりにする語のリスト。

### $SourceVaultMailWorkOneTimeCodeTitles
型: {String...} (正規表現の文字列。小文字・半角 (NFKC) にした件名と比べる)
ワンタイムパスワード・認証コードを届けるメールの件名の型。当たるメールは、分類・点数・系列の確定によらず状態を NoAction (対応不要)、理由を "OneTimeCode" にし、提案タスクと「予定」に出さない。件数には数える。
型の後ろに「設定」「導入」「手順」「について」などの語が続く件名 (コードの配信でなく、コードについての用件) と、返信・転送 (Re: / Fw:) には当てはめない。所有者が [タスクにする]・採用・保留・処理済みにした項目は、その判断のとおりになる。{} にすると判定しない。
例: AppendTo[$SourceVaultMailWorkOneTimeCodeTitles, "example の合言葉"]

### $SourceVaultMailWorkStateLabels
型: Association, 初期値: 状態名 -> <|"Label", "Short"|>
状態名から表示名と短い印への対応。Proposed(提案中/提), Reproposed(再提案/再), InProgress(処理中/中), Pending(保留/留), Done(処理済み/済), Rejected(却下/却), NoAction(対応不要/不), Unclassified(未判定/未), Unknown(不明/?)。

### $SourceVaultSeriesEventMinPerYear
型: Integer, 初期値: 3
業務の同じ名前のメールの件名が、1 つの年度にこの数以上の違う日付(開催日)か回数(第N回)を書いていれば、その業務を「日付のあるイベント」(会議のように年に何度も開かれるもの)として扱い、フォルダをイベントごと(<開催日>-<名前>)に作る。
それより少ない業務(年に 1 度の共通テストなど)は、年度ごとに 1 つのフォルダを使う。

### $SourceVaultSeriesGenericTitleWords
型: {String...}
件名からこれらの語(と年度・番号・ひらがな・記号)を除いて 2 字未満しか残らなければ、その件名は用件を表さないとみなし、系列の鍵にしない。
既定は通知・連絡の語(お知らせ・同報・通知・連絡・案内・配信・報告・相談・依頼・確認 など、および notice, notification, news, announcement, newsletter などの英語)。語を足す・減らすことができる。

### $SourceVaultSeriesLinkThreshold
型: Number, 初期値: 0.35
件名と概要の内容がこの類似度以上で、共通の語が 3 つ以上、差出人のドメインが同じ件名の型を、自動で 1 つの系列にまとめる。

### $SourceVaultSeriesSuggestThreshold
型: Number, 初期値: 0.15
この類似度以上の系列を「内容の近い系列」として示す。Eagle の候補の下限にも使う。

### $SourceVaultSeriesEmbedding
型: Automatic | False, 初期値: Automatic
Automatic なら、保存済みのベクトルがあれば意味の近さも系列の結び付けに使い、無ければ語の一致だけを使う。False なら埋め込みを使わない。

### $SourceVaultSeriesSemanticThreshold
型: Number, 初期値: 0.40
埋め込みの類似度(全体の平均を引いたベクトルのコサイン)がこの値以上で、差出人のドメインが同じ件名の型を、自動で 1 つの系列にまとめる。0.30 以上で共通の語が 2 つあるものもまとめる。

### $SourceVaultSeriesSemanticSuggestThreshold
型: Number, 初期値: 0.25
埋め込みの類似度がこの値以上の系列を「内容の近い系列」として示す。

### $SourceVaultSeriesEmbedAutoMax
型: Integer, 初期値: 40
未計算の件名の型がこの数以下なら、一覧を作るときに自動で埋め込みを計算する。0 で自動の計算をしない。多いときは SourceVaultSeriesEmbedRefresh か一覧のボタンで行う。

### $SourceVaultSeriesRelatedEagleFolders
型: {String...}, 初期値: {"ScanSnap"}
関連ファイルを探す Eagle のフォルダ名のリスト(子フォルダも含む)。{} なら Eagle を見ない。

### $SourceVaultSeriesEagleAutoLoad
型: Automatic | True | False, 初期値: Automatic
関連ファイルを探すときに Eagle の層 (SourceVault_eagle.wl) が読み込まれていなければ、一度だけ読み込むかどうか。Automatic は FE のあるカーネルでだけ読み込む。True は常に、False は読み込まない(そのときは Notes に "EagleUnavailable" が入る)。

### $SourceVaultSeriesRelatedMaxFiles
型: Integer, 初期値: 12
関連ファイルの 1 グループに載せる件数の上限。

### $SourceVaultSeriesLabeling
型: Automatic | False, 初期値: Automatic
Automatic なら、保存済みの業務のラベルを系列の結び付けに使う。False なら使わない。ラベルを付けるのは SourceVaultSeriesLabelRefresh を呼んだときだけ。

## 補足
- RecordId と WorkId は互換で、WorkId は "wrk-" + 最初のメールの RecordId。SeriesId は "ser-"、BusinessId は "biz-" で始まる。
- 引数の形が合わない呼び出しは、評価されないまま残るのではなく、空の結果か <|"Status" -> "Failed", "Reason" -> "expects ..."|> を返す(SourceVaultWorkPathResolve / Open は Missing["NotFound"])。
- 作業項目の分割は、同じスレッドキー(MBox|正規化件名)を時刻順に見て、$SourceVaultMailWorkEpisodeGapDays と $SourceVaultMailWorkMaxReplyGapDays で回を切る。
- 一般的な件名(通知の語だけ)のスレッドは、返信でなければ近い時刻でも別の回になる。
- 系列の鍵は "<送信元ドメイン>|<件名の正規形>"。語が無い場合や一般件名では鍵を持たない。
- 「前回の対応」による持ち上げと過去の回は、同じ件名の型と所有者がまとめた型だけを使う。自動で結び付いた型は提案であり、履歴を引き継がない。
- 年度は 4 月始まり。回のキーは周期により "2026-11" / "2026-Q4" / "2026後期" / "2026年度" / "2026-11-20" の形。
- メール由来のデータを返す関数は、SourceVaultPrivateResult があれば結果の機密度を記録して返す(値は変えない)。
- 索引の構造と判定結果はキャッシュする。索引ファイル・台帳・設定が変わらなければ構造は最長 1 時間再利用する(変化が無くても 120 秒以内は検査なしで再利用)。差し替えオプションを渡した呼び出しは判定結果をキャッシュしない。
- 台帳のイベント ID は "wev-" で始まり、時刻 → 機械内カウンタ → 乱数の順に整列する。
- 埋め込みの保存先は LocalState/series/embeddings.wxf、ラベルは LocalState/series/labels.wxf、メールから読んだ開催日は LocalState/series/eventdays.wxf(いずれも同期しない)。
- 埋め込みは他モデルのベクトルを無効にし、モデルが使えないときは 10 分間は自動の再試行をしない。
- 台帳やノートブックに書かれるパスは $onWork / $offWork 間の移動やドライブの違いで変わるため、開くときは SourceVaultWorkPathOpen(解決だけなら SourceVaultWorkPathResolve)を使う。