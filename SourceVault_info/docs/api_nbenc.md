# SourceVault_nbenc API リファレンス

## 概要
ノートブックのセル単位の暗号化 (文書 16)。パッケージ: SourceVault_nbenc (https://github.com/transreal/SourceVault_nbenc)。コンテキストは `SourceVault``、依存は NBAccess (https://github.com/transreal/NBAccess)、NBAccess_crypto (https://github.com/transreal/NBAccess_crypto)、SourceVault_crypto (https://github.com/transreal/SourceVault_crypto)、SourceVault_atrest (https://github.com/transreal/SourceVault_atrest)。
読み込み: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_nbenc.wl"]]。前提として NBAccess_crypto・SourceVault_crypto・SourceVault_atrest が読み込み済みであること。
- 原則 N1: ファイルを持つノートブックの式に段 1 の平文を置かない。置くのは置物 (暗号文とスキーマ) だけ。
- 鍵は持ち続けない。復号した中身は解錠の期間の間だけカーネルのメモリの表に持つ (ファイル・ノートブックの式には置かない)。
- 閉じたファイルの書き換えは NBAccess`NBFileMapCells だけ。FE に依らない道具は鍵なし・式の評価なしで動く。
- 戻り値の失敗は Failure[tag, <|"MessageTemplate" -> 文|>]。

## 置物セルの形
- 暗号文を持つ置物: Cell[BoxData[TemplateBox[{uuid, 見出し, 手がかり}, "SourceVaultEncryptedCell", DisplayFunction -> …]], 元のスタイル, CellTags -> {"SourceVaultEncrypted"}, Editable -> False, …, TaggingRules -> <|"claudecode" -> <|"privacyLevel", "confidential" -> True, "plOrigin"|>, "SourceVault" -> <|"NBEnc" -> <|"SchemaVersion", "CellUUID", "KeyGroup", "KeyVersion", "KeyFingerprint", "PrivacyLevel", "PLOrigin", "OriginalStyle", "Schema", "Label", "CreatedAt", "ModifiedAt", "PayloadDigest", "Payload"|>|>|>]。
- 中身は元の Cell 式から揮発項目 (CellChangeTimes・ExpressionUUID・CellLabel) を外して BinarySerialize したもの。暗号文は SourceVaultAtRestEncodeBytes (鍵の組 nbcell、論理パス "nbcell/<CellUUID>") の SVEF v2 を Base64 にしたもの。論理パスはセルの身元だけでファイルの場所に結ばない。
- 編集の時刻 (CellChangeTimes) は置物セルのオプションへ引き継ぐ (平文、MAC の外)。復号したセルには時刻を戻す。
- 平文の側 (TaggingRules) は MAC の外。PL・出どころ・鍵の組・版は SVEF の見出し (MAC の内) にも入り、確かめ・復号時に突き合わせる。平文の側は判定を厳しくする向きにだけ信じる。
- 置物かどうか・スキーマは TaggingRules だけで決まる。箱 (TemplateBox) は表示用で作り直せる。#3 の手がかりは暗号文ハッシュ先頭 16 桁か "Pending:<理由の名前>"。
- 保留の置物 (D9): 暗号化できなかった評価の出力 (Derived) 用。"State" -> "Pending"、"PendingReason" (Failure の種類の名前だけ) を持ち、"Payload"・"PayloadDigest"・"KeyVersion"・"KeyFingerprint" は無い。"PLOrigin" -> "Derived"。中身は作ったカーネルのメモリにだけある。所有者が書いたセル (Declared) は保留にしない。確かめは平文の側だけで結果 "Pending"。あとで SourceVaultNBEncEncodeCell[中身, "Replacing" -> 保留の置物] で普通の置物にする。

## 置物の生成・復号・確認
### SourceVaultNBEncEncodeCell[cell, opts]
Cell 式を暗号化して置物セルを返す。セキュリティキー不要 (公開鍵で書く)。対象は PL 0.95 以上で出どころが Declared か Derived のセルだけ (D4)。見出しのセル・すでに置物のセルは断る。鍵の組 nbcell の準備ができていなければ Failure (次の手つき)。平文のままの置物にする道は無い。
→ <|"Status" -> "Encoded" | "Unchanged", "Cell" -> 置物, "CellUUID", "PayloadDigest", "KeyVersion", "Schema", "PlaintextLength"|> か Failure
Options: "PrivacyLevel" -> (必須: 0.95〜1 の数), "PLOrigin" -> "Declared" | "Derived", "Label" -> None (所有者の説明。平文で残る), "Schema" -> None で残さない, "Value" -> 式 (出力の値。スキーマの取り出しに使う), "Replacing" -> 前の置物 (CellUUID・作った時刻・説明を引き継ぐ。保留の置物も可), "PreviousCell" -> 前の中身 (同じなら暗号文を変えず "Unchanged")
CellChangeTimes は暗号文に入れず置物の CellChangeTimes に引き継ぐ (グループは中のセルの時刻を合わせる)。"Replacing" では前の置物の時刻と合わせ、中身を替えたのに新しい時刻が無ければ今の時刻を足す (中身が同じ・保留からの暗号化では足さない)。
例: SourceVaultNBEncEncodeCell[cell, "PrivacyLevel" -> 1.0, "PLOrigin" -> "Declared"]

### SourceVaultNBEncPendingCell[cell, opts]
暗号化できなかった評価の出力を置き換える保留の置物を返す (D9)。暗号文を持たない。中身はどこにも入らないので呼び出し側がカーネルのメモリに持つ。PL 0.95 以上で出どころが Derived のセルだけ。Declared・見出し・置物・置物を含むセル (グループ) は断る。
→ <|"Status" -> "Pending", "Cell" -> 保留の置物, "CellUUID", "PendingReason", "Schema", "PlaintextLength"|> か Failure
Options: "PrivacyLevel" -> Automatic, "PLOrigin" -> "Derived", "Reason" -> Automatic (暗号化を断った Failure か種類の名前。英字で始まる英数字 64 字まで。置物には名前だけ残る), "Label" -> None, "Schema" -> Automatic (None で残さない), "Value" -> None

### SourceVaultNBEncPendingQ[cell] → True | False
保留の置物 ("State" -> "Pending" で暗号文を持たない) なら True。SourceVaultNBEncPlaceholderQ とは重ならない。

### SourceVaultNBEncPlaceholderQ[cell] → True | False
TaggingRules の {"SourceVault", "NBEnc"} に暗号文を持つ置物なら True。それ以外の引数も False。

### SourceVaultNBEncDecodeCells[{置物..}, opts]
置物セルをまとめて復号し元の Cell 式を返す。窓 1 回 + PIN + タッチ 1 回 (SourceVaultAtRestDecodeBytes)。尋ねてよいのは FE の通常の評価だけ。形の壊れた置物・平文の側と見出しが食い違う置物は尋ねる前に断る。復号した中身は PL 1.0 扱いで、モデルの提案コードからは承認が要る。編集の時刻は復号した Cell 式に戻す (グループには戻さない)。
→ <|"Status" -> "Decoded" | "Partial" | "Failed", "Cells" -> {Cell か Failure ..}, "Decoded", "Failed", "Method", "KeyName", "Reasons"|>
Options: "Purpose" -> "nbcell-read" | "nbcell-edit"
例: SourceVaultNBEncDecodeCells[{ph1, ph2}, "Purpose" -> "nbcell-read"]

### SourceVaultNBEncVerifyCell[置物] → Association | Failure
セキュリティキーなしで形・暗号文のハッシュ・MAC と論理パス・平文の側 (PL・出どころ・鍵の組・版・機密の印) と見出しの食い違いを確かめる。
→ <|"Status" -> "Verified" | "Unverified" | "Invalid" | "Pending", "CellUUID", "Findings" -> {<|"Code", "Detail"|>..}, "Header"|>
MAC の鍵が無いとき (2 台目で 1 度も復号していない) は "Unverified"。保留の置物は平文の側だけで形と段 1 の印を確かめ "Pending" ("PendingReason" つき)、壊れていれば "Invalid"。

### SourceVaultNBEncCellInfo[置物] → Association | Failure
置物の平文の情報 (CellUUID・鍵の組・版・PL・出どころ・元のスタイル・スキーマ・説明・時刻・暗号文のハッシュと大きさ) を返す。鍵不要、暗号文は含めない。保留の置物では "State" -> "Pending" と "PendingReason" が付き、鍵の版・暗号文のハッシュは Missing、"PayloadBytes" は 0。置物でなければ Failure "NotEncryptedCell"。

### SourceVaultNBEncSchema[cell] / SourceVaultNBEncSchema[cell, value] → Association
平文で残すスキーマ <|"Kind", "Dimensions", "Columns", "Symbols", "ByteCount"|> を取り出す (5.2.1 節)。value を渡すと出力の値から形を取り出す。列名はどの行にも現れる文字列キーだけ (30 列まで)。一番外の連想のキー・Text セルの文は出さない。

### SourceVaultNBEncFileCells[path, opts]
閉じた .nb ファイルの置物セルの一覧。鍵不要、ノートブックの式は評価しない (TaggingRules のデータだけ取り出す)。置物の無いファイルは式にせず "Count" -> 0。保留の置物は "Cells"・"Count" に入れず "Pending" -> {情報 ..} に分ける (式にしたファイルのときだけ付く)。
→ <|"Status" -> "OK", "Count", "Cells" -> {SourceVaultNBEncCellInfo の形 ..}, "DuplicateUUIDs"|> か Failure
Options: "IncludeCells" -> False (True で各項目に "Cell" (確かめ・復号に渡せる置物) を付ける)

## 解錠・表示・バー
### SourceVaultNBEncUnlock[nb, opts]
開いているノートブック nb の置物セルをまとめて復号し、中身をこのカーネルのメモリの表に入れる (5.5 節)。窓 1 回 + PIN + タッチ 1 回。尋ねてよいのは FE の通常の評価と Method -> "Queued" のボタンだけ。秘密鍵は残さない。ノートブックの式・ファイルは置物のまま変わらない。期間はそのノートブックだけで、最長 2 時間・使わない 30 分・画面ロック・スリープ・ノートブックを閉じたとき・SourceVaultNBEncLock で終わる (D8)。
→ <|"Status" -> "Unlocked" | "Partial" | "AlreadyUnlocked" | "NoEncryptedCells", "Cells", "Decoded", "Failed", "Pending", "PendingLost", "ExpiresInSeconds"|> か Failure (中身は返さない)
Options: "AskAgain" -> False (True でこの評価で 1 度取り消したあともう一度尋ねる), "Notify" -> False (True で開けなかった理由を窓で知らせる。ボタン用)

### SourceVaultNBEncLock[nb, opts] / SourceVaultNBEncLock[]
nb の解錠の期間を終わらせメモリの表からそのセルの中身を消す。引数なしは全ノートブックを施錠 (SourceVaultAtRestLock[] もこれを呼ぶ)。保留の置物の中身 (ファイルに無い) も消える。
→ <|"Status" -> "Locked" | "NotUnlocked" | "Kept", "Cells", "PendingDropped"|>
Options: "Confirm" -> False (True なら保留の中身があるとき消す前に尋ねる。バーのボタン用。やめれば "Kept")

### SourceVaultNBEncStatus[] / SourceVaultNBEncStatus[nb]
引数なし: 解錠中の一覧 <|"Sessions" -> {<|"Notebook", "Id", "Cells", "Pending", "OpenedAt", "Method", "ExpiresInSeconds"|>..}, "Epoch", "Caps"|>。中身は返さない。
nb 指定: <|"State" -> "Locked" | "Unlocked" | "Partial" | "NoEncryptedCells", "Encrypted", "Unlocked", "Pending", "PendingInMemory", "PendingLost", "ExpiresInSeconds"|> (暗号文は FE から読まない)。

### SourceVaultNBEncDisplay[uuid, 手がかり]
置物セルの表示 (5.4 節)。置物の箱の DynamicBox が呼ぶ。メモリの表と時刻を見るだけで、復号・FE の読み書き・窓を出すことをしない。解錠の期間中は元のセルの見た目 (復号した中身。PL 1.0 扱いでモデルの提案コードからは承認が要る)、無ければ錠の表示と「開く」ボタン。保留の置物は、メモリに中身があればそれと「保存されていません」の印、無ければ理由と「もう一度評価してください」。手がかりは暗号文ハッシュ先頭 16 桁か "Pending:<理由の名前>"。

### SourceVaultNBEncInstallBar[nb] → Association | Failure
置物・保留の置物のあるノートブックの上 (DockedCells) にバーを 1 行置く (無くなっていれば外す)。ほかの DockedCells は触らない。「機密セル n 個・施錠中 [開く]」「表示中 [閉じる]」と保存されていない機密セルの数を出す。変わらないときはノートブックに触れない。
→ <|"Status" -> "Installed" | "Present" | "Removed" | "Absent", "Encrypted", "Pending"|>

### SourceVaultNBEncBarDisplay[nb]
バーの表示 (バーの DynamicBox が呼ぶ)。メモリの表と主リンクで数えた数を見るだけ。セルの中身は返さない。

### $SourceVaultNBEncEpoch
型: Integer, 初期値: 0
置物セルの表示とバーが追う記号。解錠・施錠・期限切れで 1 つ進む。

### $SourceVaultNBEncDisplayMaxBytes
型: Integer, 初期値: 1000000
解錠したセルをすぐに描く大きさの上限 (メモリ上のバイト数)。超えるセルは「描く」ボタンを押すまで描かない。

### $SourceVaultNBEncMaxBytes
型: Integer, 初期値: 5000000
1 つのセルの中身 (BinarySerialize したもの) の上限バイト数 (TaggingRules での往復を確かめた大きさ)。

## 既存セルの移行 (Inc7、FE に依らない道具)
流れ: Inventory (一覧) → Backup (BitLocker の別ドライブ) → Migrate (既定は試し) → VerifyMigration (照合) → 必要なら Restore。選ぶのは所有者で既定は何も選ばない。ファイルの今の SHA-256 がバックアップの目録と写しの両方と一致するときだけ書く (D11、この確かめを外す道は無い)。

### SourceVaultNBEncInventory[] / SourceVaultNBEncInventory[パス, opts]
引数なしは $onWork・$offWork、パス指定はフォルダか .nb のパス (かその一覧) の閉じた .nb を、式にせず (評価せず) 読んで機密の印のあるセルを振り分けの一覧にする (D4)。何も変えない。セルの中身は返さない。印の無いファイルは式にせず "Files" に入れない。
候補 ("Candidates") は PL 0.95 以上 (数の印か confidential -> True のみなし 1.0) で、構造を担わず (先頭のメタデータ・見出し・todo・ヘッダ)、Input でなく、大きすぎないセル。各候補 <|"CellPath", "Style", "PrivacyLevel", "PLOrigin", "Bytes", "ExpressionUUID"|>。候補でない印のセルは "Excluded" に理由ごとの数で入る。
→ <|"Status" -> "OK", "Files" -> {<|"Path", "SHA256", "Bytes", "NotebookPrivate", "Candidates", "Excluded", "Encrypted", "Pending"|>..}, "Totals", "Skipped"|>
Options: "MaxFiles"
この戻り値 (か "Files" を減らしたもの) を SourceVaultNBEncMigrate に渡す。

### SourceVaultNBEncBackup[{ファイル..}, "Destination" -> フォルダ]
既存のファイルを暗号化する前のバックアップを取る (D11)。置き場は BitLocker で守られた、ファイルとは別のドライブ (USB) でなければならない (System.Volume.BitLockerProtection が 1。ロック中・BitLocker なし・同じドライブは断る)。フォルダの下に <時刻> のフォルダを作り、バイト列をそのまま写し、写しを読み直して SHA-256 を確かめ、目録 MANIFEST.json (元のパス・写しの場所・SHA-256) とその自己ハッシュ (.sha256) を書く。Inventory の戻り値を渡すと候補のあるファイルだけ写す。
→ <|"Status" -> "Done" | "Partial", "Stamp", "Directory", "Files", "Bytes", "Failed" -> {<|"Path", "Reason"|>..}, "BitLockerProtection"|> か Failure
Options: "Destination" -> (必須)

### SourceVaultNBEncMigrate[一覧, "Backup" -> フォルダ, opts]
振り分けの一覧 (Inventory の戻り値か <|"Path", "SHA256", "Cells" -> {CellPath..}|> の一覧) のセルを、閉じたファイルの中で置物に替える。既定は試し: ファイルは変えず、ファイルごとに移せるか・バックアップの確かめに通るかを返す。本番は所有者の FE で評価し、鍵の組 nbcell が準備でき、"Backup" の置き場が BitLocker で守られ (解錠済み)、ファイルの今の SHA-256 が目録と写しの両方と一致するものだけ書き換える。FE で開いているファイルは書き換えない。書いたあと置物を鍵なしで確かめ、合わなければバックアップの写しで戻す。移行の記録 (パス・ハッシュ・CellUUID) はバックアップの置き場の MIGRATED.jsonl に書く。
→ 数とファイルごとの結果 (セルの中身は入らない)
Options: "Backup" -> None (必須), "DryRun" -> True (False で本番), "Index" -> Automatic (鍵の組 nbindex の準備ができていれば移したセルの索引の断片も書く), "MaxFiles"
例: SourceVaultNBEncMigrate[inv, "Backup" -> "E:\\bk", "DryRun" -> False]

### SourceVaultNBEncVerifyMigration[{ファイル..} | ファイル | 一覧, "Backup" -> フォルダ]
移行したファイルの置物をまとめて復号し (窓 1 回 + PIN + タッチ 1 回)、バックアップの写しの元のセルと比べる。
→ <|"Status" -> "Verified" | "Problems", "Files", "Cells" -> <|"Match", "Mismatch", ..|>, "PerFile"|> (数だけ)
Options: "Backup" -> None (必須)

### SourceVaultNBEncRestore[ファイル, "Backup" -> フォルダ, opts]
移行したファイルをバックアップの写し (移行前の平文) で置き換えて戻す。移行のあとで変わっていないファイル (今の SHA-256 が移行の記録と一致) だけ戻す。既定は試し ("DryRun" -> True)。FE で開いているファイルは戻さない。戻すと機密セルは平文でファイルに戻る (同期フォルダにも上がる)。
Options: "Backup" -> None (必須), "DryRun" -> True

## 一覧を別のカーネルで作る (Inc7)
別のカーネル (素のカーネル、別のプロセス) で作り、このカーネルは待たない。進み・結果は手元の LocalState (Dropbox の外) の atrest\nbinventory\<JobId> に書く (セルの中身は書かない、結果は JSON)。新しい 3 回分だけ残る。起こせない・結果を残さず終わったときはライセンスの席不足の可能性と孤児カーネル停止を知らせる。

### SourceVaultNBEncInventoryStart[] / SourceVaultNBEncInventoryStart[フォルダ, opts]
$onWork・$offWork の (フォルダ指定は渡した場所の) 振り分けの一覧を別のカーネルで作り始めてすぐ戻る。
→ <|"Status" -> "Started" | "AlreadyRunning", "JobId", "Next"|> か Failure
Options: "MaxFiles", "DeadlineSeconds" -> 10800 (超えたら ProcessSupervisor が止める)

### SourceVaultNBEncInventoryStatus[] / SourceVaultNBEncInventoryStatus[JobId]
いちばん新しい (または指定の) 回の様子。"Status" -> "Running" ("Done"・"Total" = 読んだ冊数・全体) | "Done" ("Totals") | "Failed" | "Exited" (結果を残さず終わった) | "Cancelled" | "Unknown" | "None" と次の手 "Next"。パスとセルの中身は返さない。回が無ければ Failure "NotFound"。

### SourceVaultNBEncInventoryCancel[] / SourceVaultNBEncInventoryCancel[JobId]
作っている最中の一覧 (別のカーネル) を止める。このカーネルが起こしたものでなければ止められない (Failure "NotInThisKernel")。→ <|"Status" -> "Cancelled" | "NotRunning", "JobId"|>

### SourceVaultNBEncInventoryLoad[] / SourceVaultNBEncInventoryLoad[JobId]
いちばん新しい、できあがった一覧 (または指定の回) を SourceVaultNBEncInventory と同じ形 (と "JobId"・"StartedAt"・"Roots") で返す。

### SourceVaultNBEncInventoryView[] / [一覧] / [JobId]
振り分けの View を出す。一覧が無い・作成中なら作り始めるボタンと進みを出す。できあがった一覧では移すノートブックとセルにチェックを付けて選ぶ (既定は何も選ばない。選ぶだけでは何も変わらない)。[選んだものを保存して、次の式を出す] で選択を保存し、バックアップ (SourceVaultNBEncBackup) と移行の試し (SourceVaultNBEncMigrate) の式のセルを置く。一覧は Inventory・InventoryLoad の戻り値を渡せる。

### SourceVaultNBEncInventorySelection["JobId"]
View で保存した選択を Backup・Migrate・VerifyMigration に渡せる形 <|"Status" -> "OK", "Files" -> {<|"Path", "SHA256", "Candidates" -> {<|"CellPath"|>..}|>..}, "Totals"|> で返す。

## Doctor の検出 (文書 16 の 11.13 節)
### SourceVaultNBEncDoctorScan[] / SourceVaultNBEncDoctorScan[パス, opts]
$onWork・$offWork (パス指定はフォルダか .nb のパス、かその一覧) の閉じた .nb を評価せずに読み Doctor の検出をする。何も変えない。数えるもの: 段 1 の平文セル (出どころ Declared か Derived で PL 0.95 以上なのに置物でない。Input・構造を担うセルは除く)・確かめに通らない置物 (VerifyCell が Invalid)・保留の置物。lint として機密の印 (PL 0.5 超) の付いた構造を担うセル (先頭のメタデータ・見出し・todo・ヘッダ。段 1 の宣言は "Tier1"、ほかは "Marked")。
前の結果 (手元の cache.json) を、大きさと更新時刻が同じファイルに使い回し、変わったファイルだけ読む。印の名前 (plOrigin・NBEnc・confidential・privacyLevel) の無いファイルは式にしない。渡した場所の外のファイルの前の結果は残す。結果を手元 (LocalState、Dropbox の外) の cache.json と summary.json に書く。長いのでふだんは SourceVaultNBEncDoctorScanStart[] で別のカーネルに走らせる。
→ <|"Status" -> "OK", "Complete", "Totals", "Files" -> {<|"Path", "Tier1Plain", "Invalid", "Pending", "Structural", "Skipped", "Stale"|>..}|> (見つけたことのあるファイルだけ。セルの中身は返さない)
Options: "BudgetSeconds" (超えたら残りを次の回へ), "MaxParseBytes" -> 300000000 (超えるファイルは式にしない), "Directory"

### SourceVaultNBEncDoctorScanStart[] → Association | Failure
DoctorScan を別のカーネルで走らせ始めてすぐ戻る。→ <|"Status" -> "Started" | "AlreadyRunning", "JobId", "Next"|>。起こせないときは Failure (席不足の可能性)。最初の 1 回は所有者がこれで始める。以後は SystemDoctor の検査 "NBEnc" も、結果が 1 日より古ければ FE につながったカーネルから、席が 2 つ以上空いているときに限り 1 回起こす ($SourceVaultNBEncDoctorAutoScan)。

### SourceVaultNBEncDoctorStatus[] → Association
Doctor の検出結果を数だけで返す (SystemDoctor の検査 "NBEnc" と同じ判定)。"Health" ("OK" | "Degraded")、"ReasonCode" (NBEncPlaintextTier1・NBEncInvalidPlaceholder・NBEncPendingLeft・NBEncStructuralTier1・NBEncDoctorScanFailed・NBEncDoctorStale・NBEncStructuralMarked・NBEncNotScanned など)、"Message"、段 1 の平文セル・確かめに通らない置物・残った保留の置物・機密の印の付いた構造を担うセルの数、調べた時刻、別のカーネルの様子 "Job"、次の手 "Remediation"。パスとセルの中身は返さない。

### SourceVaultNBEncDoctorReport[] → Association
最後に調べた結果のうち見つけたことのあるファイルの一覧 (ノートブックのパスとセルの位置 CellPath、置物の確かめの理由のコード、保留の置物の CellUUID、構造を担うセルの Role・PL・出どころ・Level) と種類ごとの次の手を返す。調べ直さない (cache.json を読むだけ)。セルの中身は返さない。

### $SourceVaultNBEncDoctorAutoScan
型: True | False, 初期値: True
True なら SystemDoctor の検査 "NBEnc" が、結果が 1 日より古いとき FE につながったカーネルから SourceVaultNBEncDoctorScanStart を 1 回起こす (席が 2 つ以上空いているときだけ。起こしたら 6 時間は起こさない)。まだ 1 度も調べていない (結果が無い) ときは起こさない。False なら起こさない (結果を読むだけ)。