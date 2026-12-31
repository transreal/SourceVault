## 概要
Context: `SourceVault``。SourceVault_series (https://github.com/transreal/SourceVault_series) の表示層 (front end のみ。文書 04 §11.9 の core / view 分離、文書 15)。
ビューは core 関数の返す値を描くだけである。ボタンは core の所有者関数 (作業台帳) と SourceVault_mailagenda (https://github.com/transreal/SourceVault_mailagenda) の既存関数を呼ぶ。ここから送信・提出・公開はしない。
表示するのは件名・差出人・日付・状態のみ。メール本文はクリック時に既存のメール窓で開く。
ソースは ASCII のみで、UTF-8 の下書き `SourceVault_seriesview_draft.wl` から変換して生成する。直接編集すると次回変換で失われる。

## 設計メモ
- データは Dynamic の外で計算する。FE は DynamicEvaluationTimeout 後に $Aborted を出すためである。計算はビュー関数 (メイン評価) とボタン (Queued) が行う。
- 計算結果は内部ストア `$iSVSVStore` にビュー id (kind + options のハッシュ) で保持する。保持するのは最新 6 件 ($iSVSVStoreMax)。
- ビューの Dynamic はストアを描くだけである。ストアが空 (カーネル再起動後) なら「一覧を作る」、最後の所有者操作より古いならその旨と「一覧を更新」ボタンを出し、自ら計算しない。
- $iSVSVTick はデータ版で、所有者操作ごとに上がる。$iSVSVDraw は再描画要求のみ。操作元ビューはキュー内ボタンで再計算し、他ビューは古い旨を表示する。
- 所有者操作後の再計算では `SeriesPrivate`$iSVSRStructTTL = 900.` を Block し、メール索引から作った構造を長めに再利用する (操作が変えるのは台帳でメールではないため)。
- ボタンは全て Method -> "Queued" で、描画されたビューの id を保持して実行する。ボタンには文字列リテラル等の小さい値のみを持たせる。
- 描画上限: 1 一覧 200 行 ($iSVSVMaxRows)、1 系列内の過去回 12 行 ($iSVSVMaxOccLines)。超過分は注記に件数で出す。
- 一覧の行内ボタンに渡すオプションは "MBox", "Window", "MaxPrivacyLevel" のみ (注入されたメール一覧は渡さない)。系列・業務の確定/却下ボタンはオプションを渡さない。内容比較・ラベル更新ボタンは "MBox" のみ渡す。
- 機密度: ビューは枠作成時のデータの PrivacyLevel で包む (0 以下なら包まない)。SourceVaultPrivateView があれば使い、なければ 0.5 以上で警告枠を出す。再描画で機密度が上がれば「機密 / Confidential」警告行を出す。判定できないときは 1.0 とする。
- 描画用の計算では SeriesPrivate`$iSVSRNoExit = True を Block して core を呼ぶ。
- 計算の種別 (iSVSVCompute): "Series" → SourceVaultSeriesDiscover、"Items" → <|"Open" -> SourceVaultMailTaskProposals["States" -> "Open"], "All" -> SourceVaultMailWorkItems["States" -> All]|>、"Businesses" → SourceVaultBusinessDiscover ("Ref" / "Match" は除く)、"Business" → SourceVaultBusinessInfo[ref, ...] ("Ref" は除く)。

## 公開関数
### SourceVaultMailTaskProposalsView[opts]
メールを起点にした提案タスクの一覧を表示する。
→ Dynamic を含む Column (機密度に応じ SourceVaultPrivateView 等で包まれる)
行は 1 件の用件 (作業項目)。列は 状態 / 受信 / 〆切 / 差出人 / 件名 / 業務・過去の回 / 対応の案 / 操作。
- 状態: 提案中 (Proposed)・再提案 (Reproposed)・処理中 (InProgress, 本人 / LLM)・保留 (Pending)・処理済み (Done)・却下 (Rejected)・対応不要 (NoAction)・未判定 (Unclassified)。状態の理由と保留の期限は Tooltip に出る。
- 〆切の色: 過去は赤、今から 2 日以内は青、それ以降は黒。
- 件名はクリックでメール窓を開く (Tooltip は概要)。複数通の用件は「(n 通)」を添える。
- 業務・過去の回: 定型業務の系列と過去の回 (前回の対応つき)。確定した上位の業務があれば業務名と昨年度の対応する段階も出す。件名が用件を表さない同報は「単発 (同報の件名…)」と出す。閉じた項目の一覧では「同種のメール n 回」か「単発」のみ。
- 行を開いた中の操作: 系列として確定 (未確認時)、このメールを系列から外す、内容の近い系列に入れる ([＋ 系列名])、題名の近い作業ノート (未確認) を開く。
- 対応の案: SuggestedAction (返信 / ノート / Todo / 確認のみ) と根拠 (前回と同じ / 昨年度の同じ段階と同じ / 分類から)。予測期日の根拠が前回の間隔なら「目安 日付」を出す。
- 操作ボタンは状態で変わる:
  - 提案中・再提案・未判定: 返信 / ノート / Todo / 保留 (ActionMenu: 明日まで・3 日・1 週間・2 週間・1 か月) / 却下 / 済。SuggestedAction に当たるボタンは強調する ("Confirm" は 済)。
  - 処理中: 開く (追跡中のノート / Todo。どちらもなければ返信)、新着を確認済み (NewMailSinceTracked 時のみ)、済、戻す。
  - 保留: 再開 / 済。
  - 対応不要: タスクにする。
  - 処理済み・却下: 戻す。
- 上の SetterBar で絞る。値: "Open" (未処理) / "Untracked" (未反映: 提案・未判定) / "InProgress" / "Pending" / "Done" / "Rejected" / "NoAction" / All。状態の集合は SourceVaultMailWorkStatesFor[filter] で決まる。
- 先頭の件数は全状態の合計で、どのメールも数から漏れない。機密度の上限で非表示の件数があれば併記する。
Options: "Filter" -> "Open" (初期の絞り込み), "Mails" -> Automatic, "Interactions" -> Automatic, "Resolutions" -> Automatic, "Events" -> Automatic, "Todos" -> Automatic, "OwnerEmails" -> Automatic, "OrgEmails" -> Automatic, "NotebookStatusFunction" -> Automatic, "NotebookLinks" -> Automatic, "Now" -> Automatic, "Window" -> Automatic (日数。Automatic は $SourceVaultMailWorkWindow), "MBox" -> Automatic, "MaxPrivacyLevel" -> 1.0, "Notebooks" -> Automatic, "MaxPrevious" -> 3
(Options[SourceVaultMailTaskProposals] から "States" を除き "Filter" を加えたもの)
- "Filter" と "States" は計算側へは渡されない。内部では States -> "Open" の提案 (SourceVaultMailTaskProposals) と States -> All の全項目 (SourceVaultMailWorkItems) の 2 呼び出しを 1 回の評価で行う。

### SourceVaultSeriesCandidatesView[opts]
メール索引から見つけた定型業務の系列の候補を表示する (名前・周期・回数・各回の日付・次回の予測)。
→ Dynamic を含む Column
件名が違っても件名と概要の内容が近いものは 1 つの系列にまとめて出す。
列: 状態 (確定 / 候補) / 業務 (直近の件名) / 周期 / 回数 (対応済み件数つき) / 直近の回 (最新 4 回) / 次回の予測 / 操作。
周期: 月次・四半期・学期・年次・頻繁・不定期・単発。
行を開くと次が出る:
- 件名の型 (ラベル・回数・確定/未確認・自動で加わった根拠。型が複数なら [この型を外す])
- 各回 (最新 12 回まで。[外す] でそのメールだけ外す)
- 内容の近い別の系列 ([統合する])
操作: [系列にする] で確定 (候補、または未確認の型があるとき)、[却下] で以後の提案から外す。
上部に内容比較方式 (意味: ローカル埋め込み / 部分 / 語の一致) の行と業務ラベル (ローカル LLM) の行を出し、有効なら [内容の比較を更新] / [業務のラベルを更新] ("TimeLimit" -> 240) ボタンを付ける。どちらもクラウドに送らない。
Options: Options[SourceVaultSeriesDiscover] を継承: "IncludeNotifications" -> False (通知メールを含めるか), "IncludeRejected" -> False, "Mails" -> Automatic, "Interactions" -> Automatic, "Resolutions" -> Automatic, "Events" -> Automatic, "Todos" -> Automatic, "OwnerEmails" -> Automatic, "OrgEmails" -> Automatic, "NotebookStatusFunction" -> Automatic, "NotebookLinks" -> Automatic, "Now" -> Automatic, "Window" -> Automatic, "MBox" -> Automatic, "States" -> All, "MaxPrivacyLevel" -> 1.0

### SourceVaultBusinessView[opts]
上位の業務 (件名の違う多くのメールが 1 年を通して属す定型業務) の一覧を表示する。
→ Dynamic を含む Column
所有者が確定した業務と、最近のメールの件名から読んだ候補 (3 種類以上の違う件名に現れ 2 年度以上にまたがる名前) を出す。
列: 状態 / 業務 (件名の語、除く語、例) / 年度ごとの通数 (直近 3 年度 + それ以前) / 全体 (通数・件名の種類数) / 直近 / 操作。
[業務として確定] で確定、[業務ではない] で以後の候補から外す (確定済みの行は [確定を取り消す])。[木を開く] で 1 つの業務の木を別窓で開く。
Options: "Match" -> Automatic (一覧の計算には渡されない), "MaxCandidates" -> 30, "RecentDays" -> 120, および SourceVaultSeriesRelated 等と共通の "Mails", "Interactions", "Resolutions", "Events", "Todos", "OwnerEmails", "OrgEmails", "NotebookStatusFunction", "NotebookLinks", "Now", "Window", "MBox" (各 Automatic), "States" -> All, "MaxPrivacyLevel" -> 1.0
(Options[SourceVaultBusinessView] = Join[{"Match" -> Automatic}, Options[SourceVaultBusinessDiscover]])

### SourceVaultBusinessView[nameOrId, opts]
1 つの業務の木 (業務 → 年度 → 段階) を表示する。nameOrId は String。
→ Dynamic を含む Column
- 見出しに確定/未確定を出し、[確定を取り消す] か [この業務を確定する] / [業務ではない] を付ける。年度は 4 月始まり。
- 昨年度の段階 (メールの 1 回分) を日付順に並べ、その右に今年度の対応するメール (状態つき) を出す。
- まだなら「これから (昨年は MM/DD)」(期日超過なら「そろそろ」) か「今年度はまだ届いていません」を出す。
- 続いて今年度だけの段階と過去の年度 (折りたたみ) を出す。
- 到着した今年度の未処理メールには [ノート] / [Todo] / [済] (昨年度が返信なら [返信] も) を出す。昨年度の対応種別に当たるボタンを強調し (記録がなければノート)、「昨年度は: …」を添える。処理中は [開く] / [済]、対応不要は [タスクにする]。
- 確定済みの業務では各段階の [外す] でそのメールを業務から外し (件名に語を含むが別用件のもの)、入力欄の [この語を含む件名を除く] / [除く語を消す] で除く語を管理する。
- 確定していない名前でも、その語を件名に含むメールで同じ木を見られる。"Match" で検索の語を指定する。
→ 内部では Options に "Ref" -> nameOrId が加わり、SourceVaultBusinessInfo[ref, ...] で計算する。
Options: "Match" -> Automatic, ほか SourceVaultBusinessView[opts] と同じ
例: SourceVaultBusinessView["大学入学共通テスト", "Match" -> "共通テスト"]

### SourceVaultSeriesRelatedFilesRefresh[nb, opts] / [nb, recordId, opts]
タスクのノートブックの「関連ファイル」の部分を作り直す。所有者の操作である。
→ <|"Status" -> "OK"|"Failed", "RecordId", "Count", "Groups" -> {group -> ファイル数, ...}, "Notes", "Where" -> "FrontEnd"|"File"|>
nb は NotebookObject またはノートブックのパス (String)。recordId は String | Automatic (既定 Automatic)。
SourceVaultSeriesRelatedFiles で $onWork と Eagle (ScanSnap) を探し直し、前の「関連ファイル」のセル (CellTags "SVSeriesRelatedFiles") を外して新しいものを末尾に書く。関連メール (上位の業務・過去の回、CellTags "SVSeriesRelatedMails") も SourceVaultSeriesRelated から書き直す。
開いているノートブックは FE を通して NBAccess (NBDeleteCellsByTag / NBWriteCell) で書き換え (NBAccess 未読み込みなら "Failed")、開いていないものはファイルを書き換える。
recordId を省くと、ノートブックの状態セルの MailRecordId を使う (SourceVault_mailagenda が必要)。
ノートブック内の [関連ファイルを更新] ボタンがこれを呼ぶ。
失敗時の戻り値:
- 所有者でない: <|"Status" -> "Refused", "Reason" -> "OwnerOnly", "Actor" -> actor|>
- nb が不正: <|"Status" -> "Failed", "Reason" -> "expects a notebook (NotebookObject or path)"|>
- 未保存: "Reason" -> "NotebookNotSaved" (+ "Hint")
- メールへのリンクなし: "Reason" -> "NoMailLink" (+ "Hint": RecordId を第 2 引数に渡す)
- 検索失敗: "Reason" -> "RelatedFilesFailed", "Result" -> 検索結果
- 引数の形が合わない: <|"Status" -> "Failed", "Reason" -> "expects [notebook] or [notebook, recordId_String]"|>
Options: Options[SourceVaultSeriesRelatedFiles] を継承: "MaxPrevious" -> 6, "NotebookPath" -> Automatic (内部で nb のパスに上書きされ、渡しても除かれる), "OnWorkRoot" -> Automatic, "EagleRows" -> Automatic, "Mails", "Interactions", "Resolutions", "Events", "Todos", "OwnerEmails", "OrgEmails", "NotebookStatusFunction", "NotebookLinks", "Now", "Window", "MBox" (各 Automatic), "States" -> All, "MaxPrivacyLevel" -> 1.0。SourceVaultSeriesRelated が受けるオプションはそちらにも渡す。

### ShowRoutineWorkPalette[] → NotebookObject
メールを起点にした定型業務の機能 (文書 15) を並べた浮動パレットを開く (ShowClaudePalette / ShowSystemDoctorPalette と同じ形)。
既に開いていれば閉じて作り直す。WindowTitle "Routine Work", WindowSize {105, All}, WindowFloating -> True, WindowClickSelect -> False, Saveable -> False。位置は開いている "Claude Code" パレットの左隣・同じ高さ (間隔 $iSVSPPaletteGap = 4)。それが開いていないか FE がなければ WindowMargins -> {{Automatic, 113}, {Automatic, 4}}。メニューの パレット > Routine Work からも開ける。
ラベルは $Language が "Japanese" なら日本語、他は英語。パレットの項目:
- 一覧: 提案タスク ("proposals")、予定 ("agenda", SourceVaultRoutineAgendaView)、系列の候補 ("series")、上位の業務 ("business")
- 検索: 検索欄の付いた一覧を開くボタンを並べる節。いまは「論文・資料」("search:sources", SourceVaultSourcesView[]) の 1 つ。ボタンは $iSVSPSearch (SeriesViewPrivate) の 1 項目 = 1 個で、key -> <|"Label" -> {日, 英}, "Title" -> {日, 英}, "Color", "View" -> {"関数名", 引数..}, "Tip" -> {日, 英}|> を足すと、ボタン・窓・使い方の行が増える。
- メールの一覧: 未反映 ("mail-untracked", SourceVaultMailSearchIndexView "Work" -> "Untracked")、未処理 ("mail-open", "Work" -> "Open")。どちらも "DateFrom" は $SourceVaultMailWorkWindow (既定 60) 日前から。新着メール: SourceVaultMailEnsureLoaded + SourceVaultMailView で一覧を開き、ClaudeCode`ClaudeSubmitMailJob でバックグラウンドジョブを送信して SourceVaultMailFetchNew + SourceVaultMailAddSummaries を実行する。同じメールボックスのジョブが実行中かつ窓が開いていれば、その窓を前面に出す。ジョブ終了時の OnDone で iSVSPNewMailEnded を呼び、MailDB のシャードを再読み込みして $iSVSPNewMailJobs から除く。ジョブ進捗は NBAccess`NBWritePrintNotice で窓に書き込む。
- 業務: 木を開く… / 確定… (名前・件名の語・除く語 (確定時のみ) を入力するダイアログ。確定済みの業務は選択メニューから選べる。除く語は「、」「,」「，」「;」区切り)
- ノート: 関連を更新 (InputNotebook に SourceVaultSeriesRelatedFilesRefresh)
- 比較 (ローカル): 比較更新 (SourceVaultSeriesEmbedRefresh[]) とラベル更新 (SourceVaultSeriesLabelRefresh["TimeLimit" -> 240])
- 記録: 状態 ("status": 件数・系列と業務の判断・同報の件名・ローカルモデル・台帳・直近の操作 8 件・読み込んだコードがディスク上のコードと同じか)、台帳 ("ledger": SourceVaultMailWorkEvents を新しい順に最大 200 件)
- 使い方 ("help": $iSVSPHelpNames と $iSVSPSearch の View 関数の usage)
パレット自身は計算せず (Dynamic・タイマーなし)、ボタンを押したときだけ計算する。一覧は別窓 (キーごとに 1 窓、WindowSize {1280, 780}) に開き、同じボタンをもう一度押すと窓を作り直す。窓は保存できない。
ボタン実行時の挙動:
- ClaudeCode`ClaudeHoldFrontEnd (claudecode が読み込まれている場合) で共有ポーリングを止める。
- 一覧・業務の木・関連更新・比較/ラベル更新の計算中は「計算中」の小窓を出し、終了 (中断含む) で閉じる。
- 実行中に押されキューに入った同じボタンは再実行しない (直前の実行終了から $iSVSPQueuedGap 秒未満で、その連続実行に $iSVSPQueuedMin 秒以上のものがあった場合)。
- 各実行の時刻・ボタン名・秒数・完了可否・性能内訳・メモリを記録する (カーネル内は最新 40 件、`$SourceVaultRoots["LocalState"]`/series/palette-runs.jsonl。500000 バイト超で .old に退避。メール内容は含まない)。

## ボタンが呼ぶ core 関数
- 返信 / ノート / Todo → SourceVaultMailWorkAccept[rid, "Reply"|"Notebook"|"Todo"]
- 保留 → SourceVaultMailWorkAct[rid, "Defer", "Until" -> 日数]
- 却下 / 済 / 戻す・再開 / タスクにする / 新着を確認済み → SourceVaultMailWorkAct[rid, "Reject"|"Done"|"Reopen"|"Propose"|"Seen"]
- 系列: SourceVaultSeriesConfirm / SourceVaultSeriesReject (id または id のリスト), SourceVaultSeriesMerge[{a, b}], SourceVaultSeriesDetach[sid], SourceVaultSeriesAddMail[sid, rid], SourceVaultSeriesRemoveMail[rid]
- 業務: SourceVaultBusinessConfirm[name, "Match" -> m] / SourceVaultBusinessReject[name, "Match" -> m], SourceVaultBusinessRemoveMail[bizId, rid], 除く語は SourceVaultBusinessConfirm[bizId, "Exclude" -> words]

## 機密性の契約
SourceVaultRegisterPrivacyContract があれば読み込み時に登録する (Sources {"mail"}, Module "SourceVault_seriesview.wl")。
- SourceVaultMailTaskProposalsView, SourceVaultSeriesCandidatesView, SourceVaultBusinessView: Class "Private", Exit "View"
- ShowRoutineWorkPalette, SourceVaultSeriesRelatedFilesRefresh: Class "Internal", Exit "None"

## 内部変数 (参考)
### $iSVSVTick / $iSVSVDraw
型: Integer, 初期値: 0
データ版 / 再描画要求。

### $iSVSVStore
型: Association, 初期値: <||>
ビュー id → <|"Kind", "Opts", "Data", "Tick", "At", "Seconds"|>。Kind は "Items" | "Series" | "Businesses" | "Business"。

### $iSVSVStoreMax / $iSVSVMaxRows / $iSVSVMaxOccLines
型: Integer, 初期値: 6 / 200 / 12
ストアに残すビュー数 / 1 一覧の描画行数 / 1 系列内の描画過去回数。

### $iSVSVViewNow / $iSVSVFrom
型: String | None, 初期値: None
描画中のビュー id (作られたボタンが保持する) / ボタン実行中の操作元ビュー id。

### $iSVSVLoadedAt / $iSVSVPackageDir
型: Real / String | None
読み込み時刻 (AbsoluteTime) / ソースのあるディレクトリ ($InputFileName の親。なければ None)。状態ビューが「ディスク上のコードと同じか」の判定に使う。

### $iSVSPPalette / $iSVSPWindows
型: NotebookObject | None / Association, 初期値: None / <||>
開いているパレット / パレットが開いた窓 (キーごとに 1 窓)。

### $iSVSPViews
型: Association
一覧キー ("proposals", "agenda", "series", "business", "mail-untracked", "mail-open", "status", "ledger", "help") → {日本語タイトル, 英語タイトル}。

### $iSVSPSearch
型: Association
検索節のボタン定義 (key -> <|"Label", "Title", "Color", "View", "Tip"|>)。

### $iSVSPCreateWindow
型: Automatic | Function, 初期値: Automatic
テスト用。CreateDocument の代わりに Function[{title, content}] を指定する。

### $iSVSPBusyWindow
型: Automatic | None | Function, 初期値: Automatic
テスト用。None は計算中の窓なし。Function[text] は窓の代わりに呼ぶ。

### $iSVSPBusyNb / $iSVSPInRun
型: NotebookObject | None / True|False, 初期値: None / False
表示中の計算中の窓 / パレットボタンの実行中フラグ。

### $iSVSPBusyMail
型: True|False
計算中の窓に「新着後の最初の 1 回は構造の作り直しで数十秒かかる」旨を加えるか。

### $iSVSPRuns / $iSVSPBurst
型: List, 初期値: {}
実行記録 (最新 40 件) / 連続したキュー実行で走ったボタン名。

### $iSVSPRunEndedAt / $iSVSPRunSeconds
型: Real, 初期値: 0.
直前の実行終了時刻 / 連続実行中の最長秒数。

### $iSVSPQueuedGap / $iSVSPQueuedMin
型: Real, 初期値: 2.0 / 1.5
二重実行を抑止する判定の秒数。

### $iSVSPRunLog
型: True|False, 初期値: True
False なら実行記録はカーネル内のみ。

### $iSVSPLedgerMax
型: Integer, 初期値: 200
台帳ビューの最大表示件数。

### $iSVSPPaletteGap
型: Integer, 初期値: 4
Claude Code パレットとの間隔。

### $iSVSPWarnColor
型: RGBColor, 初期値: RGBColor[0.8, 0.4, 0]
警告表示の色。

### $iSVSPNewMailJobs
型: Association, 初期値: <||>
実行中の新着メールジョブを mbox_String → <|"StartedAt" -> AbsoluteTime, "JobID" -> id, "Window" -> ...|> で保持する。iSVSPNewMailRunningQ が参照し、ジョブ終了時の OnDone (iSVSPNewMailEnded) で該当エントリを KeyDrop する。

### $iSVSPNewMailDeadline
型: Real
ジョブが実行中とみなす秒数の閾値。StartedAt から (この秒数 + 60) 秒以内なら実行中と判断する。

### $iSVSPNewMailSummaryDays / $iSVSPNewMailLimit
型: Integer
要約を付ける遡り日数 (0 以上の整数なら "DateFrom" -> DatePlus[Today, -日数] を SourceVaultMailAddSummaries に渡す。それ以外は絞らない) / 新着メール一覧窓の SourceVaultMailView "Limit"。

### $iSVSPNewMailLastNote
型: Association | None, 初期値: None
直前の新着メール送信結果のノート (<|"Ok", "Note", "Color", ...|>。実行中の窓を前面に出したときは <|"Ok" -> True, "Shown" -> "RunningWindow"|>)。テスト用。

## 内部の表示ラベル
- $iSVSVAction: Reply→返信, Notebook→ノート, Todo→Todo, Confirm→確認のみ
- $iSVSVBasis: SameAsLast→前回と同じ, BusinessLastYear→昨年度の同じ段階と同じ, Category→分類から
- $iSVSVHandling: Replied→返信, Notebook→ノートブック, Todo→Todo, MarkedDone→処理済みにした, Dismissed→確認のみ, Rejected→却下, None→記録なし
- $iSVSVFilters: 絞り込み値→表示名。$iSVSVUnit: 周期→表示名。$iSVSVReason: 状態の理由コード→表示文。
- 日付表示は "月/日(曜) HH:MM"。曜日は 月火水木金土日。

## 利用上の注意
- ビュー関数は評価時にメイン評価でデータを計算するため、実メールストアでは時間がかかる (メール索引の構造を作り直すときは数十秒)。表示は Dynamic (DynamicEvaluationTimeout -> 60) がストアを描くだけである。
- ボタン操作の結果の "Status" が "OK" でない場合 (所有者でないアクターの Refused 等) は「操作を記録できませんでした」のダイアログが出る。内容比較・ラベル更新ボタンは "Refused" の場合のみ出す。
- 関連パッケージの依存: SourceVault_series (https://github.com/transreal/SourceVault_series, core)、SourceVault_mailagenda (https://github.com/transreal/SourceVault_mailagenda, SourceVaultMailAgendaOpen / SourceVaultMailShowBody / ノートブックの MailRecordId 読み取り)、NBAccess (https://github.com/transreal/NBAccess, 開いているノートブックの書き換え / 新着メール窓への進捗書き込み)、SourceVault_todo (https://github.com/transreal/SourceVault_todo, SourceVaultTodoShowSummary, 任意)、SourceVault_searchview (https://github.com/transreal/SourceVault_searchview, SourceVaultMailSearchIndexView, 任意)、SourceVault_routine (https://github.com/transreal/SourceVault_routine, SourceVaultRoutineAgendaView, 任意)、SourceVault_maildb (https://github.com/transreal/SourceVault_maildb, SourceVaultMailView / SourceVaultMailEnsureLoaded / SourceVaultMailFetchNew / SourceVaultMailAddSummaries, 任意: 新着メール機能)、claudecode (https://github.com/transreal/claudecode, ClaudeHoldFrontEnd / ClaudeSubmitMailJob, 任意)。ノートブックのパスは SourceVaultWorkPathOpen で開く。