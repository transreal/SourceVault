# SourceVault_routineplan API

routine の **extension**(計画層 RX-2)。core([SourceVault_routine](https://github.com/transreal/SourceVault_routine).wl)に依存し、identity 以外は純粋数学。
IO なし・FE 非依存(可視化 RX-1 は別)。日次は UTC(TimeZone オプション既定 0。AgendaData/AgendaView のみ Automatic=$TimeZone)。context は ``SourceVault` ``。
仕様 = `sourcevault_routine_planview_ext_spec_v0_1.md` §3。
時刻引数は絶対時刻(数値)または DateObject 等 `AbsoluteTime` 可能な値。工数は時間(数値)または Quantity。

## 準備見積(§2 / P1-9)

### SourceVaultRoutinePreparationTasks[event, prepSpec] → {task...}
会議/講演の PreparationSpec 各 Step から PrepTask を導出。**identity は不変**(`prep:` + HMAC(親 StableId +
不変 StepId)。Effort/ChunkMax 変更で再 identify しない=AC-031 基盤)。Due=event Start − MinLeadDays(既定 1)、
EarliestStart=event Start − WindowDays(既定 7)、Effort、DependsOn は Step の DependsOnStepId を prep StableId へ写像、
Movable→True、ParentRef=event。event: `<|"EventId","OriginalStart","Start",("Summary"|"Label"),("PrivacyLevel")|>`(Start が無ければ OriginalStart を使う)。prepSpec: `<|"MinLeadDays",
"WindowDays","Steps"->{<|"StepId","Effort",("Label"),("DependsOnStepId")|>...}|>`。PlacePlan に渡せる形。
出力 task: `<|"Kind"->"PrepTask","TaskId","StepId","Label","Identity"-><|"StableId","OccurrenceToken"|>,"DueAtUTC","EarliestStart","Effort","DependsOn","Movable","PrivacyLevel","ParentRef"|>`。
Label は "event 名: step Label(無ければ StepId)"。`SourceVaultRoutineIdentity` 未ロード時の TaskId は `"prep:"<>StepId`。開始時刻不明や Steps が空なら `{}`。

## procrastination 予防(§3.6)

### SourceVaultRoutineLatestSafeStart[due, effortHours, capacityFn, opts]
締切から実効容量を逆算し、「これ以上遅らせると間に合わない」最遅開始日を返す(容量不足は
`Missing["Infeasible"]`、due 不正は `Missing["BadDue"]`、effort ≤ 0 は due 日)。capacityFn[dayStartAbs]→その日の可用時間。**先延ばし防止の時計**。
→ dayStartAbs (Real) | Missing
Options: TimeZone -> 0, HorizonDays -> 365 (この日数を超えても effort が入らなければ Infeasible)

### SourceVaultRoutineSlack[due, effortHours, capacityFn, now, opts]
LatestSafeStart − now(秒)。負=既に手遅れ、算出不能なら `Missing["Infeasible"]`。小/負の Slack が SlackLow/Infeasible
nudge の発火条件。
→ Real (seconds) | Missing
Options: TimeZone -> 0, HorizonDays -> 365

## 配置アルゴリズム(§3.2・純関数・決定的)

### SourceVaultRoutinePlacePlan[tasks, capacityFn, opts]
tasks を日次 chunk に配置。
- **hard**: (1) DependsOn の DAG 検証(**cycle は Infeasible**=AC-044・CycleDetected True)、
  (2) Kahn 位相順で**最早 Due の ready タスクを優先**(安定 tie-break=TaskId)、(3) 各タスクは
  max(EarliestStart, 依存の finish+1日, plan 開始)から Due 日まで容量を**前倒し**充填。
- Due までに残工数が入らないタスクは **Infeasible として報告**(**静かに落とさない**=AC-023)。
- Effort キー欠落(Missing)は DefaultEffortHours(明示の 0 は 0 時間のまま)。**同一入力→同一 plan**(決定的=AC-041。PlanStart を固定した場合)。
- DueAtUTC の無いタスクは開始可能日の 1 日だけに配置を試みる。tasks に無い TaskId への依存は無視。
tasks: `{<|"TaskId","DueAtUTC","Effort"(hours or Quantity),("DependsOn"->{ids}),("EarliestStart")|>...}`。
capacityFn[dayStartAbs]→hours。
→ `<|"Chunks"->{<|"TaskId","DayAbs","Hours"|>...}, "Infeasible"->{<|"TaskId","ShortfallHours"|>...},
"Order"->{ids}, "CycleDetected"->Bool|>` (cycle 時は Infeasible に `<|"Reason"->"DependencyCycle","TaskIds"->{未順序化 ids}|>` が加わる)
Options: TimeZone -> 0, PlanStart -> Automatic (=now), DefaultEffortHours -> 1,
Pins -> {} ({<|"TaskId","DayAbs","Hours"|>...} — owner pin/FocusReservation/immovable を固定 chunk として
容量先消費し再配置しない。pinned 依存も finishDay に反映)

## CapacityModel / リスケジューリング(RX-2b・§3.1/3.4/3.5/3.7)

### SourceVaultRoutineDefaultCapacityModel[] → CapacityModel
既定 CapacityModel: `<|"WeekdayHours"-><|"Monday"->4,...,"Friday"->4,"Saturday"->0,"Sunday"->0|>, "FrontLoad"->0.7, "AllowedWindows"->All|>`。

### SourceVaultRoutineDayCapacityFn[capModel, opts] → Function[dayStartAbs -> hours]
capacityFn を構築: WeekdayHours − calendar busy − 未束縛(unbound) FocusReservation hold(下限 0)。Away 日=0。
束縛済み reservation chunk は Pins として配置され二重減算されない(AC-045)。
Options: BusyHoursByDay -> <||> (dayKey="YYYY-MM-DD"→hours), ReservationHoursByDay -> <||>,
AwayDays -> {} ({dayKeys}), TimeZone -> 0

### SourceVaultRoutineReplan[tasks, capacityFn, opts]
**progress 差引で残工数を roll-forward**・pins 固定・diff report(Moved/Added/Dropped/NewInfeasible)。
**InputFresh->False(stale)は前 plan 保持+Degraded->True、Report-><|"Reason"->"PlanInputDegraded"|>**(silent 再配置しない=AC-046。PriorPlan 無しなら空 plan)。
PriorPlan 無しの場合は Added=配置された全 TaskId。
→ `<|"Plan", "Report"-><|"Moved","Added","Dropped","NewInfeasible"|>, "Degraded"->Bool|>`
Options: PriorPlan -> Missing["None"], Pins -> {}, Progress -> <||> (`<|taskId->completedHours|>`),
InputFresh -> True, TimeZone -> 0, PlanStart -> Automatic, DefaultEffortHours -> 1

### SourceVaultRoutineFocusRequest[request, tasks, capacityFn, opts]
**特定作業優先スロット確保**: immovable(Movable->False)を prior-plan 日に pin(Effort を日数で均等割)・focus window 内の容量を 0 にして予約・
**movable を後回しにして再配置**・入らない movable は Conflicts+**escalation メニュー
{Defer/Waive/Automate/NegotiateDeadline}**(締切を勝手に破らない・非 silent=AC-023)。
request: `<|"WindowStart","WindowEnd"(abs),"Hours"|>` (予約は window 全体で、Hours の値は配置に影響しない)。
PriorPlan に日が無い immovable タスクは plan に現れない。window 不正は Feasible->False, "Reason"->"BadWindow"。
→ `<|"Plan", "Conflicts"->{taskIds}, "Feasible"->Bool, "Options"->{"Defer"|"Waive"|"Automate"|
"NegotiateDeadline"}|>` (Options = Conflicts がある時に出す escalation メニュー。無ければ {})
Options: PriorPlan -> Missing["None"], TimeZone -> 0, PlanStart -> Automatic, DefaultEffortHours -> 1 (Pins オプションは無い)

## 検証

全 headless(routine core+plan 両ロード):
- `SourceVault_routineplan_test.wls` **28/28**(準備見積/LSS/Slack/front-load/Infeasible/DAG/決定性/Due優先/prep chain)。
- `SourceVault_routineplan_reschedule_test.wls` **20/20**(CapacityModel/pins/replan auto-heal/PlanInputDegraded/
  FocusRequest/Conflict+escalation/immovable pin)。**合計 48 green**。
- **罠**: `used` の日キーは Round[dayAbs] 整数化必須(浮動小数 bit 不一致で二重予約)。
- **罠**: 弱結合シンボル解決には `Symbol[Identity["Ctx`name"]]` を使うこと。`Symbol["Ctx`name"]` のリテラル形式は WL 15 で一度 unevaluated を返すと以後も unevaluated のまま固着し、後から DownValues が増えても呼び出せなくなる(2026-10-30 確認)。
- **罠**: live データ源(NBOnWorkTasks/NBCalendarEvents/todo items)の読み取りは「メッセージが出たか」でなく**結果が List か**で判定する(内部 `iSVRPReadList`)。`Quiet@Check[src, {}]` は無害な stray message(例: 初回 $onWork スキャンの r$::shdw)で成功した読み取りを捨て、初回表示で締切/レビューが欠落する(2026-11-07)。
- **罠**: mailagenda の `SourceVaultMailAgendaItems`/`SourceVaultMailAgendaOpen` はパッケージ context 側で前方宣言済み(load 順に依らず public symbol に固定。未宣言だと Private の別 symbol を参照しメール帯が空になる)。
- **罠**: overdue 項目の todo 読み取り(ノート全体の parse)は path ごとに file size+更新時刻をキーとしてカーネル内にキャッシュする(上限超 400 件で全消去・ディスク書き込みなし。2026-11-25)。
- **罠**: `iSVRPWrapConfidential` の L3 (notebook scan の ScheduledTask) は `iSVRPWhenFEFree` でガード済み。バックグラウンドタスクが評価中の FE に `CallFrontEnd` を呼ぶと FE とカーネル双方がフリーズする(`Stack[]` に `MathLink`CallFrontEnd` または `MathLink`CallFrontEndHeld` が含まれれば 0.5 秒後に再試行。機密マークなので諦めない)。同パターンを他 FE 操作に適用する際は `iClaudeFETalkingQ`(claudecode.wl)を参照(2026-12-16 確認)。

## プライバシー継承原則(全 view/data 共通)

**出力のプライバシーレベル = 入力データの PrivacyLevel の最大値**。
- item/task レベル: FabricTasks の OnWorkTask/PrepTask、AgendaData の day item(calendar/deadline/
  review/NoteEvent/MailDeadline/SeriesMail/Todo)は全て `"PrivacyLevel"` を運ぶ(欠落/非数値は **1.0 扱い= fail-safe**。
  prep task はラベルに event summary を埋め込むため event の PL を継承)。
- 集約レベル: AgendaData は `"MaxPrivacyLevel"` = max(day items, overdue, mail items, standalone
  todos, series items) を返す(空= 0.0、計算失敗= 1.0)。メールと series 新着は加えて `MailMaxPrivacyLevel` オプション(既定 1.0)と
  AccessLevel の Min が実効上限となり、上限超の項目はリストから**除外**される(wrap ではなく除外。オプションで AccessLevel より上げることはできない)。
- view レベル: AgendaView/GanttView/LoadView は集約 PL ≥ 0.5 で**秘匿 wrap**
  (`iSVRPWrapConfidential`: L1 自己マーキング badge 付き Framed + L2 ClaudeCode`Confidential +
  L3 NB スキャン予約(`iSVRPWhenFEFree` ガード付き) + L4 共有 registry)。wrap 時の返り値 Head は Graphics/Grid でなく Framed になる。
- ProcessGraph は**合成用データ**(Graph)なので wrap しない。描画する caller が
  `iSVRPMaxPL[tasks]` で wrap する責務を持つ。

## 可視化 suite(RX-1・§4・data=headless / view=FE)

各可視化は pure な data 関数 + view renderer(Graphics/Graph・表示は要 FE)。TaskId は identity として保持、
表示ラベルは Label/StepId/TaskId の順で解決(内部 `iSVRPLabel`)。

### SourceVaultRoutineGanttData[plan, tasks] → {row...}
タスク別タイムライン行を返す(FirstDay 昇順、TaskId で安定 tie-break)。固有オプションなし。引数不正は `{}`。
→ `{<|"TaskId","Label","Days"->{dayAbs...},"HoursByDay","TotalHours","DueAtUTC","FirstDay","LastDay"|>...}`

### SourceVaultRoutineGanttView[plan, tasks, opts]
Gantt/timeline Graphics を描画(バー=スケジュール日・赤線=Due マーカー・バーは「ラベル (時間, 月/日)」のツールチップ付き)。
クリック導線は BoardView/ActionGate と同型。要 FE。配置が無ければ `Style["No scheduled work.", Italic]`。各 task には DueAtUTC を与えること。
→ Graphics(max task PL ≥ 0.5 なら秘匿 wrap で Framed)
Options: TimeZone -> 0

### SourceVaultRoutineLoadData[plan, capacityFn, from, to, opts] → {day...}
日毎の load を [from, to] 区間で返す。**todo が特定日に集中しているか一目で見える procrastination 計器**。
→ `{<|"DayAbs","DayKey","Planned"(hours),"Capacity","Ratio","Over"->Bool,"Tasks"->{<|"TaskId","Label",
"Hours"|>...}|>...}` (容量 0 で Planned > 0 の日は Ratio=Infinity)
Options: TimeZone -> 0, Tasks -> {} (ラベル解決用に元 tasks リストを渡す)

### SourceVaultRoutineLoadView[plan, capacityFn, from, to, opts]
**負荷ヒートマップ**(日毎 planned/capacity 比のカレンダーグリッド・7 列・over=赤/0.75 以上=橙/正=緑/0=灰・セルに task ラベル+
ツールチップ)。要 FE。
→ Grid(max task PL ≥ 0.5 なら秘匿 wrap で Framed。"Tasks" 未指定は開示ラベルなし= plain)
Options: TimeZone -> 0, Tasks -> {}

### SourceVaultRoutineProcessGraph[tasks, opts]
DependsOn 依存を **Graph** で構築(頂点=TaskId・辺=依存先→依存元)。汎用 DAG は Graph で描き Petri と誤称しない
(形式 Petri は [ClaudeOrchestrator_observability](https://github.com/transreal/ClaudeOrchestrator_observability) adapter の scope)。headless でも使える。
→ Graph
Options: VertexLabels -> Automatic (Label/StepId/TaskId に解決したラベルを表示。None で無効化)

検証: `SourceVault_routineplan_view_test.wls`(**20/20**)= data 関数 + view が Graphics/Grid/Graph object を
返すことを headless 確認。**視覚描画は NB 実機で要確認**(GanttView=Graphics/LoadView=Grid/ProcessGraph=Graph)。

## ScheduleFabric 連携(実カレンダー + $onWork → plan tasks/capacity)

[NBAccess](https://github.com/transreal/NBAccess) の `NBOnWorkTasks`/`NBCalendarEvents`/`NBCalendarFreeBusy`
に**弱結合**(未ロードなら空 `{}`/既定 capacityFn を返す。ハード依存しない)。

### SourceVaultRoutineFabricTasks[from, to, opts] → {task...}
実データから plan tasks を構築: $onWork の notebook 締切(NBAccess`NBOnWorkTasks、[from−1日, to] に Due がある
open task を Title(無ければ FileDigest)でラベル、TaskId(無ければ FileDigest)が文字列のもの。Effort はメタデータか既定値。State が Done/Pass/Keep は IncludeDone->True でない限り除外)+
PreparationSpecs にマッチする calendar meeting([from, to+60日] を読む)から導出した準備タスク(SourceVaultRoutinePreparationTasks 経由)。
Match: Patterns を event の Summary+Categories に大小無視で照合(空なら全件)、MandatoryOnly->True は "Mandatory" が True の event のみ。
→ `{<|"Kind"->"OnWorkTask","TaskId"->"nb:"<>id,"Label","DueAtUTC","Effort","Movable","PrivacyLevel",
"DependsOn"->{}|>...}` (+ prep task 由来のエントリ)。SourceVaultRoutinePlacePlan / 各 view にそのまま渡せる。
Options: PrivacySpec -> `<|"AccessLevel"->1.0|>` (LOCAL FE view は Title/Summary ラベルに 1.0 が必要),
OnWorkTasks -> Automatic (live NBAccess 読み取り。テスト時はリストを注入可), CalendarEvents -> Automatic,
PreparationSpecs -> {} (`{<|"Match"-><|"Patterns","MandatoryOnly"|>,"Prep"->PreparationSpec|>...}`),
DefaultEffortHours -> 2, IncludeDone -> False

### SourceVaultRoutineFabricCapacityFn[from, to, opts] → Function[dayStartAbs -> hours]
CapacityModel からオーナーの実カレンダー busy 時間を差し引いた capacityFn を構築(NBAccess`
NBCalendarFreeBusy、free/busy メタデータのみで AccessLevel 0.5 で動作)。実際の会議を避けて配置される。
busy block(`<|"Start","End"|>`)は開始日に全時間を計上。引数不正時は既定 CapacityModel の capacityFn。
Options: CapacityModel -> Automatic (=SourceVaultRoutineDefaultCapacityModel[]), FreeBusy -> Automatic
(live 読み取り。注入可), AwayDays -> {}, TimeZone -> 0

## 日次アジェンダ統合(calendar events + $onWork deadlines/reviews/event dates + 要対応メール + 未処理 todo + 確認済み series の新着メール)

### SourceVaultRoutineAgendaData[from, to, opts] / [Quantity[n,"Days"], opts] / [] → agenda
オーナーの calendar events(NBAccess`NBCalendarEvents)と $onWork の notebook 締切/NextReviews/Eventdate
(NBAccess`NBOnWorkTasks)、要対応メール([SourceVault_mailagenda](https://github.com/transreal/SourceVault_mailagenda)
に弱結合)、ノートブックに属さない未処理 todo([SourceVault_todo](https://github.com/transreal/SourceVault_todo)
に弱結合)、確認済み series の新着メール([SourceVault_series](https://github.com/transreal/SourceVault_series)
に弱結合)を日ごとにグループ化した統合アジェンダ。各 notebook item は "Path" を持ち、view から
ワンクリックで開ける。引数なし呼び出しは `Quantity[7,"Days"]` 既定(Quantity 形は now からの期間)。NBAccess/mailagenda/todo/series 未ロード時は
それぞれ空。
**Deadline・NextReview・Eventdate は独立した別件として配置**(NBOnWorkTasks の `"DeadlineDue"` /
`"ReviewDue"` / `"EventDue"` を使用): 〆切は〆切の日、レビューはレビューの日、ノートが扱う出来事(Eventdate)は
その日に出る。Kind は `"Deadline"` / `"Review"` / `"NoteEvent"`(all-day band の item。`"Event"` は timed calendar item)。
Deadline が Eventdate と同日なら重複せず、NoteEvent item が `"AlsoDeadline"->True` を持つ。Review が Deadline 日または
Eventdate 日と同日なら Review は出さない(〆切/Event 優先、重複行なし)。
`Due`/`DueKind`("NextReview"/"Eventdate"/その他=Deadline)しか持たないレガシー/注入レコードは従来どおり1件。
これがないと**遠い将来の Deadline が窓内の NextReview を隠し**、「今週のノートブック」
(SourceVaultUpcomingSchedule は Deadline 列と NextReview 列を両方出す)と食い違う。
State が `Done`/`Pass`/`Keep` のタスクは日リストにも overdue バンドにも出ない(`Keep` = 意図的に
保留中; リマインダー不要)。
calendar event は "AllDay"(Bool)があればそれに従い、無ければ現地 0 時開始で整数日長なら all-day。Summary(無ければ Title)が無い event のラベルは "(予定あり)"。
締切のあるメールは `"MailDeadline"` として該当日の AllDay にも合流(クリックで対応ウィンドウを開く)。
締切のある standalone todo(ノートブックに属さない todo)は `"Todo"` として該当日の AllDay に、
過去日なら Overdue に合流する(締切のない todo は day/Overdue に出ず、別バンド="Todos" に集計)。
series 新着メールは `"Series"` に集計され、DueT が期間内のものは Kind `"SeriesMail"` として該当日の AllDay にも入る(期限超過分は Overdue に入らない)。series 帯に出るメール(RecordId または ThreadRecordIds が一致)は "Mail" から除く。
series 層の live 読み取りは時間制限付き(内部 `SourceVault`Private`$svRPSeriesTimeLimit`、既定 60 秒)。超過時は Series={} かつ `"SeriesNote"->"TimedOut"`。
AllDay 内の並びは NoteEvent→Deadline→{MailDeadline,SeriesMail,Todo}→Review→AllDayEvent→その他 のランク順
(同ランク内は Label)。"Days" は item がある日だけを含む。
→ `<|"From","To","TimeZone","Overdue"->{期限超過の deadline/review/NoteEvent/Todo item(DueT 昇順)、各 item は "OpenTodos"->
{open (not Done/Pass) todo Associations} を付加(注入 "Todos" フィールド優先、なければ弱結合
SourceVaultExtractNotebookTodos 読み取り、path なし item は {} = 開示なし)},
"Mail"->{mail agenda item...}, "MailPendingCount",
"Days"->{<|"DayAbs","DayKey","Weekday"(日本語1文字),"AllDay"->{NoteEvent/deadline/review/all-day-event/MailDeadline/SeriesMail/Todo item...},
"Timed"->{timed event...}|>...}, "Todos"->{締切のない standalone todo item...},
"Series"->{series 新着メール item...}, "SeriesNote"->None|"TimedOut", "MaxPrivacyLevel"->Real|>`
(各 item は "PrivacyLevel" を運ぶ。"MaxPrivacyLevel" = day items/Overdue/Mail/Todos/Series 全開示成分の max、
空 0.0/失敗 1.0。from/to が数値化できない場合は "SeriesNote" を持たない空の agenda(MaxPrivacyLevel 0.0)を返す)。
notebook item: `<|"Kind","DueT","Label","Path","State","PrivacyLevel","DayAbs",("AlsoDeadline"),("Todos")|>`。
calendar item: `<|"Kind"->"Event"|"AllDayEvent","StartT","EndT","Label","Mandatory","PrivacyLevel","DayAbs"|>`。
Mail item(mailagenda 由来): `<|"RecordId","Subject","From","Summary","Date","Deadline",
"Category","ThreadCount","PrivacyLevel"|>`。MailDeadline day item: `<|"Kind","DueT","Label","MailRecordId","PrivacyLevel","DayAbs"|>`。
standalone todo item: `<|"Kind"->"Todo","DueT"(無ければ Missing["None"]),
"Label","TodoId","State","PrivacyLevel",("DayAbs")|>`。series item(参照するキー): `"RecordId","Subject",
"SeriesName","Need"("CreateNotebook"/"ReviewNewMail" 等),"DueT","DueBasis"("MailDeadline" 等),"Date","NotebookPath","PatternStatus"("Proposed" 等),"PrivacyLevel"`。
SeriesMail day item: `<|"Kind","DueT","Label"("series名 — 必要な対応"),"MailRecordId","Path","PrivacyLevel","DayAbs"|>`。
入力レコード(注入用): OnWorkTasks=`<|"Title","Path","State","DeadlineDue","ReviewDue","EventDue",("Due","DueKind"),("Todos"),"PrivacyLevel"|>`、TodoItems=`<|"DueT"(abs 数値),"Label","TodoId","State","PrivacyLevel"|>`、MailItems/SeriesItems=上記 item のリスト。
Options: PrivacySpec -> `<|"AccessLevel"->1.0|>`, CalendarEvents -> Automatic, OnWorkTasks -> Automatic,
ModifiedWithinDays -> 120 (task スキャン窓), IncludeOverdue -> True, TimeZone -> Automatic (=$TimeZone),
IncludeMail -> Automatic (=True。要対応メールバンドを含めるか), MailItems -> Automatic
(live SourceVaultMailAgendaItems 読み取り。テスト時はリスト注入可), MailMaxPrivacyLevel -> 1.0
(Min[この値, AccessLevel] が実効上限。上限超のメール/series 項目は除外=非表示ではなく除外),
IncludeTodos -> Automatic (=True。standalone todo を含めるか), TodoItems -> Automatic
(live SourceVault`SourceVaultTodoAgendaItems 読み取り。未ロードなら {}。テスト時はリスト注入可),
IncludeSeries -> Automatic (=True。series 新着メールバンドを含めるか), SeriesItems -> Automatic
(live SourceVault`SourceVaultSeriesAgendaItems 読み取り。テスト時はリスト注入可)

### SourceVaultRoutineAgendaView[from, to, opts] / [Quantity[n,"Days"], opts] / []
SourceVaultRoutineAgendaData を縦型タイムラインとして描画: 日毎に all-day band(NoteEvent=青緑(タグ"開催"、AlsoDeadline なら"開催・〆")・notebook Deadline=赤・
MailDeadline=赤褐色・締切付き standalone Todo=紫(タグ"Todo")・SeriesMail=紫(タグ"定型")・NextReview=青・all-day event=緑)→timed
event、続いて overdue バナー(期限超過・赤枠。notebook 由来に加え締切付き standalone todo も対象)、
続いて series バンド
(series 名・新着メール(クリックで本文)・受信日・〆切/目安日・必要な対応ボタン。series 名が件名と同一なら
名前自体がメール本文を開くリンクになる。Need が CreateNotebook なら
「ノートを作る」ボタン=SourceVaultMailWorkAccept[rid,"Notebook"]、NotebookPath があれば「ノートを開く」、Need が ReviewNewMail なら「新着を確認済み」=SourceVaultMailWorkAct[rid,"Seen"](いずれも弱結合でクリック時に解決)。PatternStatus "Proposed" は「未確認の件名の型」と表示。SeriesNote "TimedOut" なら計算できなかった旨の枠を出す)、
続いて要対応メールバンド(締切超過→今後の締切→締切なし の3グループ、件数見出し付き。MailPendingCount > 0 なら未分類件数と SourceVaultMailAddSummaries の案内)、最後に締切のない
standalone todo バンド(紫枠・件数見出し・クリックで todo ノート/サマリーウィンドウ=
SourceVaultTodoShowSummary、弱結合)。
notebook 行/メール行/todo 行はクリック可能(notebook=SystemOpen — Dropbox online-only ファイルもダウンロードして
開く。行末のフォルダアイコンは格納ディレクトリを SystemOpen する。mail=SourceVaultMailAgendaOpen で
対応ウィンドウ)。overdue 行は時刻列に missed date を赤表示し、
notebook の open (not Done/Pass) todo items をインデント箇条書きで列挙する。メール期限色は
過去=赤・今日/明日=青・それ以降=黒。全セクション空(かつ series の TimedOut でない)なら
「予定・締切・要対応メールはありません。」を返す。要 FE。集約 PL ≥ 0.5 なら秘匿 wrap。引数不正は赤字の Style。
→ column layout (Framed/Column)
Options: SourceVaultRoutineAgendaData と同一(PrivacySpec, CalendarEvents, OnWorkTasks, ModifiedWithinDays, IncludeOverdue, TimeZone, IncludeMail, MailItems, MailMaxPrivacyLevel, IncludeTodos, TodoItems, IncludeSeries, SeriesItems。内部で FilterRules して Data に転送)

## 未実装(次以降)

- durable PlanningConstraint/PlanningIntent/PlanChunkProgress の ledger 結線(§1/3.3)。
- Petri view の [ClaudeOrchestrator](https://github.com/transreal/ClaudeOrchestrator) plotPetriNetDetail adapter(形式 workflow scope)/ Plan diff view。