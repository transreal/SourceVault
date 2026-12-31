# SourceVault_nbindex API リファレンス

## 概要
ノートブックの暗号化セル (置物セル) の索引。FE に依らない。依存: [NBAccess](https://github.com/transreal/NBAccess)、[SourceVault_atrest](https://github.com/transreal/SourceVault_atrest) (鍵の組 nbindex・ByteArray の入口)、[SourceVault_nbenc](https://github.com/transreal/SourceVault_nbenc) (置物の読み取り)。コンテキストは `SourceVault``。補助ファイルとして UTF-8 で読まれる。
索引は引ける人ごとの段に分かれる。
- I0 (スキーマの段): 置物セルの場所 (ノートブック・CellUUID)・PL・種類・列名・代入する記号・ラベル。鍵なしで作る平文。この機の LocalState/nbindex/i0.json (ノートブックから作り直せる派生データ)。
- I3 (セキュリティキーの段): 段 1 のセルの文 (氏名・学籍番号・点数を含む)。鍵の組 nbindex の公開鍵で暗号化 (SVEF v2)。
  - PrivateVault/nbindex/shards/<CellUUID>-<暗号文のハッシュ先頭16桁>.sve (セル 1 個 = 断片 1 個)
  - PrivateVault/nbindex/segments/seg-<時刻>-<乱数>.sve (断片をまとめた区画) と同名 .json (中の断片名。平文)

## 設計メモ・決めごと
- 行の PL: スキーマの PL (0.3、D6) とノートブックの PL の高い方。ノートブックの PL は公開可と宣言 0.4 / 宣言なし 0.5 / Private と宣言 1.0。宣言を確かめられない記録も 1.0。
- 書く (WriteShard) のにキーは要らない (公開鍵)。セルを暗号化した所が、平文が手元にあるうちに呼ぶ。
- 引く (SourceVaultNotebookSearch): AccessLevel < 0.95 なら I0 だけ。0.95 以上なら用途 nbindex-search で窓 1 回 + PIN + タッチ 1 回で I3 を復号しメモリ内で引く。鍵は atrest が呼び出しの中で捨てる。
- 復号した索引は、開いた評価の中だけ・使わない 60 秒・最長 10 分、このカーネルのメモリに置く (D7)。尋ねられない評価 (Dynamic・既定の Button・裏のタスク・FE の無いカーネル = MCP や service) では I3 を引けず、メモリの索引も使えない。FE のセルの評価か Method -> "Queued" の Button から呼ぶ。
- 復号した断片は JSON として読む (式として評価しない)。断片・区画のファイル名は決まった形だけを受ける (Dropbox の競合コピー名は読まない)。
- 生きているセルは I0 で分かる (CellUUID と暗号文ハッシュがどこかのノートブックにある)。対応する置物が見つからない断片は結果に出さない。Merge は既定で断片を落とさない。落とすのは、この機でフォルダ全体の走査が 24 時間以内に済み "DropAbsent" -> True のときだけ。さらに断片を書いてから 7 日未満のもの (書いた時刻が読めないものも) は、置物が無くても落とさない。
- 横断検索 (SourceVaultSummaries・関連リンク) には provider "notebookcells" として I0 の行だけを出す (種別 notebookcell、URI sv://nbcell/<CellUUID>)。I3 は開かず、セキュリティキーも求めない。セルの中身で引くのは SourceVaultNotebookSearch だけ。
- 検索語はどこにも記録しない (氏名でありうる)。atrest の記録に残るのは用途・鍵の名前・件数だけ。
- 検索語の規則: 空白区切りの語の全部を含むセルに当たる。全角と半角・大文字と小文字・語の中の空白の違いは無視 (NFKC 正規化)。語は 8 語まで、1 語 100 文字まで (超えると BadQuery)。
- 失敗は Failure[tag, <|"MessageTemplate" -> ...|>]。主なタグ: BadArguments, BadQuery, NoRoots, NoLocalState, WriteFailed, AtRestModuleAbsent, NBEncModuleAbsent, NotEncryptedCell, BadPlaceholder, NoVault, ScanNotFresh, IndexUnreadable, ReadFailed, DecodeFailed, VerifyFailed。
- WriteFailed は保存先 (または一時ファイル) のパスが Windows の上限 (260 字) に近いとき、メッセージに長さを入れ、追加キー "Reason" -> "PathTooLong", "PathLength" -> 字数 を持つ。書き込みは同じフォルダの一時ファイル (<パス>.tmp.<8 桁>。長すぎれば .tmp.<8 桁>) → 読み直して一致確認 → 改名の順で行う。
- 承認ヘッドに SourceVaultNotebookSearch, SourceVaultNBIndexMerge, SourceVaultCoursePersonLookup を登録。privacy 契約も登録する (Private・Head 出口: SourceVaultCoursePersonLookup, SourceVaultNotebookSearch。Private・Result 出口: Cells, Missing, SchemaSearch, Scan。Internal: NoteNotebook, WriteShard, Status, Merge, Close, SearchView, 設定変数)。Scan は読めなかったファイルのパス ("Failed") を返したときだけ PL 1.0 を記録する。
- 検索の View (SourceVaultNotebookSearchView) は結果と検索語をこのカーネルのメモリにだけ置いて Dynamic で描く。検索から 10 分か、索引を閉じたときに消す。View を作る評価は何も読まない。

## I0 (スキーマの段)
### SourceVaultNBIndexNoteNotebook[path, opts] → Association | Failure
閉じた .nb を読み直し、置物セルの平文の情報を I0 に記録する。鍵は要らない。式を評価しない。
Options: "IfChanged" -> False (True で、前回読んだ時から更新時刻と大きさが変わっていなければ読まない。SourceVaultIndexNotebook がこの形で呼ぶ)
→ <|"Status" -> "OK"|"Removed"|"Unchanged", "Path", "Key", "Count", "Skipped", "DuplicateUUIDs"|>

### SourceVaultNBIndexScan[dir | file | {..}, opts] → Association | Failure
フォルダ (下も) の .nb を回して I0 を更新する。変わっていないファイル (更新時刻と大きさ) は読まない。引数なし SourceVaultNBIndexScan[] は $onWork と $offWork を回す (無ければ Failure "NoRoots")。大きいフォルダの最初の走査は時間がかかるので、FE のセル評価に長い予算で入れない。
Options: "TimeBudget" -> 20 (秒。正の数。超えると途中で止まり "Complete" -> False。再呼び出しで続きから), "Force" -> False (True で全部読み直す), "Exclude" -> {} (ファイル名 StringMatchQ パターンの一覧。大文字小文字無視で除外)
→ <|"Status" -> "OK", "Complete", "Files", "Scanned", "Unchanged", "Remaining", "Notebooks", "EncryptedCells", "Removed", "Failed" -> {<|"Path","Reason"|>..}, "Seconds", "Next"|>
フォルダ全体を読み終え、読めないファイルが無いとき、そのフォルダの FullScans 時刻を記録する。無くなったファイルの記録は外す。

### SourceVaultNBIndexCells[opts] → {行..} | Failure
I0 の行 (ノートブック・CellUUID・PL・スキーマ・ラベル・I3 にあるか) の一覧。PL が AccessLevel より高い行は返さない。
Options: "AccessLevel" -> 0.5 (0〜1), "Notebook" -> All (path でそのノートブックの分だけ)

### SourceVaultNBIndexSchemaSearch[検索語, opts] → Association | Failure
I0 だけを引く。キーに触れず何も尋ねない。当てる先はノートブック名・種類・列名・代入する記号・ラベル。
Options: "AccessLevel" -> 0.5, "Limit" -> 50
→ <|"Status", "AccessLevel", "Results" -> {行..}, "Total", "Withheld"|>
行に "MatchedIn" (当たった項目名: Notebook/Kind/Columns/Symbols/Label) が付く。

### SourceVaultNBIndexMissing[] / SourceVaultNBIndexMissing[path] → {行..}
I0 にあり I3 に断片の無い置物セルの一覧。path でそのノートブックの分だけ。キーは要らない。

### SourceVaultNBIndexStatus[opts] → Association
索引の数と、メモリに開いている索引の残り時間。パスや中身は返さない。
Options: "KeyVersions" -> False (True で断片と区画のファイルを鍵の版ごとに数え "KeyVersions" (版 -> ファイル数) と今の版 "CurrentKeyVersion" を足す。暗号文の見出しだけを読みキーは要らない。確かめに通らないファイルは "Unknown")
→ <|"KeyGroupReady", "Notebooks", "EncryptedCells", "Indexed", "Unindexed", "Shards", "Segments", "StrayFiles", "FilesSeen", "FullScans", "FullScanFresh", "Open", "OpenExpiresInSeconds"|> (+ "KeyVersions", "CurrentKeyVersion")

## I3 (セキュリティキーの段)
### SourceVaultNBIndexWriteShard[平文のセル, 置物セル, opts] → Association | Failure
セルの文を I3 の断片として鍵の組 nbindex の公開鍵で暗号化して書く。キーは要らない。1 つ目は復号した平文の Cell、2 つ目は置物セル。鍵の組が未準備なら Failure で、平文はどこにも書かない。索引がメモリに開いていればそこにも入れる。
Options: "Value" -> None (値を渡すと、箱でなく値から文を作る), "Overwrite" -> False (False では同じ断片が既にあれば書かず "Exists")
→ <|"Status" -> "Written", "Name", "Chars", "Truncated", "KeyVersion"|> | <|"Status" -> "Exists", "Name"|>
文の上限は $SourceVaultNBIndexMaxChars。断片の PL は置物の PL を 0.95〜1.0 に丸めた値。

### SourceVaultNBIndexMerge[opts] → Association | Failure
I3 の断片を区画にまとめる。用途 nbindex-merge で窓 1 回 + PIN + タッチ 1 回 (検索で開いている間なら尋ねない)。新しい区画を書いて確かめてから、まとめた断片と古い区画を消す。物が無ければキーに触れず "NothingToDo"。読めない・復号できないファイルがあれば IndexUnreadable で何も消さない。
Options: "DropAbsent" -> False (True でどのノートブックにも置物の無い断片を落とす。この機でフォルダ全体の走査が 24 時間以内に済んでいるときだけ。さもなくば ScanNotFresh。書いてから 7 日未満の断片は落とさない), "AskAgain" -> False, "Rekey" -> False (True で区画が 1 つしか無くても全部を書き直す。鍵の組 nbindex の鍵を新しい版に替えたあと、古い版の区画と断片を今の版で書き直すのに使う。結果に "KeyVersion" が付く)
→ <|"Status" -> "Merged", "Segments", "Docs", "Dropped", "RemovedFiles"|> | <|"Status" -> "NothingToDo", "Shards", "Segments"|>

### SourceVaultNBIndexClose[] → <|"Status" -> "Closed"|"NotOpen"|>
メモリに開いている I3 (復号した文) を捨てる。検索 View の結果と検索語も消す。

## 検索
### SourceVaultNotebookSearch[検索語, opts] → Association | Failure
ノートブックの暗号化セルを引く。
- AccessLevel < 0.95 (または検索語が空): I0 だけ。"Secure" に上の段に引いていない索引があることを返す (Status は "NotRequested" | "EmptyQuery")。
- AccessLevel >= 0.95: セキュリティキーで I3 を復号し (窓 1 回 + PIN + タッチ 1 回) セルの文を引く。復号できなければ I0 の結果だけ返し "Secure" -> <|"Status" -> "Locked"|"Declined"|"NotReady"|"Failed", "Reason", "Hint"..|>。引けたときの "Secure" の Status は "Searched"。
Options: "AccessLevel" -> 0.5, "Limit" -> 50, "AskAgain" -> False, "Merge" -> Automatic (検索で I3 を開いたとき断片数が $SourceVaultNBIndexMergeThreshold 以上なら自動でまとめる。False で無効)
→ <|"Status", "AccessLevel", "Tiers" -> {"I0"} | {"I0","I3"}, "Results" -> {<|"Tier", "Notebook", "CellUUID", "PrivacyLevel", "Line", "Snippet", "Hits", ..|>..}, "Counts" -> <|"I0", "I3"|>, "Secure", "PrivacyLevel"|>
例: SourceVaultNotebookSearch["山田 太郎", "AccessLevel" -> 0.98]  (* FE のセルの評価から *)

### SourceVaultNotebookSearchView[opts] → 式
暗号化したセルを引く検索の View (検索語の欄・段の選択・[検索]・[閉じる]・結果の表・[開く]) を描く式を返す。View を作る評価は何も読まない。
検索は [検索] ボタン (Method -> "Queued") の評価で SourceVaultNotebookSearch を呼ぶ。中身の段 (0.98・1.0) は最初の検索で窓 1 回 + PIN + タッチ 1 回を求め、続けて検索する間は尋ねない (D7)。
結果と検索語はこのカーネルのメモリにだけ置き (ノートには保存しない)、検索から 10 分か、[閉じる]・SourceVaultNBIndexClose[]・SourceVaultAtRestLock[] で消える。[開く] はノートを開いてそのセル (置物) を選ぶ。
Options: "AccessLevel" -> 0.5 (段の初めの選択。0.5 = スキーマだけ・キーなし。中身まで探すときは View の段で 0.98・1.0 を選ぶ), "Limit" -> 50 (段ごとの行の上限)

### SourceVaultCoursePersonLookup[氏名か学籍番号, opts] → Association | Failure
学生を名簿 (履修者)・成績簿・ノートブックの暗号化セルから引いて並べる。名簿・成績は SourceVault_course の公開関数 (SourceVaultCourseEnrollments / SourceVaultCourseEnrollment / SourceVaultCourseGradebook) だけで読む。無ければ該当部分は "Unavailable"。空の検索語は BadQuery。検索語は記録しない。
- AccessLevel >= 1: 全科目の名簿から学籍番号か氏名に語の全部が当たる人を探し、科目ごとの成績簿の行を付ける。ノートブックも引くときは名簿を読む前に索引を開き (用途 person-lookup。成績を引かないときは person-lookup-roster)、索引・名簿・成績の鍵を 1 つの窓と 1 回の PIN + タッチでほどく (名簿と成績の鍵は、この評価の中・使わない 60 秒・最長 10 分だけ持つ)。索引の断片が無い・ノートブックを引かないときは、名簿・成績の鍵の組ごとに尋ねる。
- AccessLevel < 1: 名簿と成績 (PL 1.0) は読まない ("Course" -> "NotRequested")。ノートブック側は SourceVaultNotebookSearch と同じ。
- ノートブックは、検索語そのものと当たった人 (最大 5 人) の学籍番号・氏名で引く。
Options: "AccessLevel" -> 0.5, "Lectures" -> All (科目名の一覧で絞る), "Gradebook" -> True (False で成績を付けない), "Notebooks" -> True (False でノートブックを引かない), "Limit" -> 20 (返す人数。1 以上の整数)
→ <|"Status" -> "OK", "AccessLevel", "People" -> {<|"StudentID", "StudentName", "Lectures" -> {<|"Lecture", "Status", "Gradebook"|>..}, "PrivacyLevel"|>..}, "Course" -> <|"Status" -> "Searched"|"NotRequested"|"Unavailable", "Hint", ..|>, "Notebooks" -> {行..}, "Secure", "PrivacyLevel"|>
"Gradebook" は <|"Section","Team","Scores","Components","MissingItems","Total"|> か Missing["Unreadable"] / Missing["NoRow"]。"Course" (Searched) には "Lectures", "Unreadable", "GradebooksUnreadable", "Matched", "Returned" も入る。

## 変数
### $SourceVaultNBIndexMaxChars
型: Integer, 初期値: 60000
I3 の断片 1 個に入れるセルの文の上限の文字数。

### $SourceVaultNBIndexMergeThreshold
型: Integer, 初期値: 16
検索で I3 を開いたときに自動でまとめる断片の数 (これ以上あればまとめる)。

## 横断検索の連携 (内部登録)
- $SourceVaultSummaryProviders["notebookcells"] に I0 の行を返す関数を登録する。行は <|"Kind" -> "notebookcell", "Id", "URI" -> "sv://nbcell/<CellUUID>", "Title", "Summary", "File", "Date", "PrivacyLevel", ..|>。セルの中身は入らない。URI は CellUUID だけ (クリック記録にパスを残さない)。検索語が空なら全行、語が多すぎる・長すぎるときは空を返す。
- 行のタイトル操作 (セル情報ダイアログ) と開く操作 (ノートブックを SystemOpen) を種別 notebookcell に登録する。同じ CellUUID が複数ノートブックにあれば PL の低い方を使う。