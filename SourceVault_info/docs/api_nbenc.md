# SourceVault_nbenc API リファレンス

## 概要
ノートブックのセル単位の暗号化 (文書 16)。パッケージ: SourceVault_nbenc (https://github.com/transreal/SourceVault_nbenc)。コンテキストは `SourceVault``、依存は NBAccess (https://github.com/transreal/NBAccess)、NBAccess_crypto (https://github.com/transreal/NBAccess_crypto)、SourceVault_crypto (https://github.com/transreal/SourceVault_crypto)、SourceVault_atrest (https://github.com/transreal/SourceVault_atrest)。
読み込み: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_nbenc.wl"]]。前提として NBAccess_crypto・SourceVault_crypto・SourceVault_atrest が読み込み済みであること。
- 原則 N1: ファイルを持つノートブックの式に段 1 の平文を置かない。置くのは置物 (暗号文とスキーマ) だけ。
- 鍵は持ち続けない。復号した中身は解錠の期間の間だけカーネルのメモリの表に持つ (ファイル・ノートブックの式には置かない)。
- 閉じたファイルの書き換えは NBAccess`NBFileMapCells だけ。FE に依らない道具は鍵なし・式の評価なしで動く。
- 開いているノートのセルの書き換えは NBAccess の口 (NBCellReplaceEncrypted / NBCellInsertEncrypted / NBCellDeleteEncrypted / NBCellUnsealEncrypted) だけ。主リンクの評価 (FE の通常の評価・Queued のボタン) からだけ行う。
- 戻り値の失敗は Failure[tag, <|"MessageTemplate" -> 文|>]。
- 段 (11.40 節、2026-12-12): PL 0.95 以上は段 1 (鍵の組 nbcell、セキュリティキーで守る)、0 より大きく 0.95 未満で PL が保管先の AccessLevel を超えるものは段 2 (鍵の組 nbcell2、OS の鍵、見出し「秘匿 2 PL x」)、PL が AccessLevel 以下は段 3 (暗号化せず Declared の印だけ)。段の式は SourceVaultAtRestTier[pl, al] の 1 か所だけにあり (端数は丸めない)、置物側はこれを呼ぶだけ。AccessLevel: LocalState は 0.94、ほかの場所と保存していないノートは 0.5 (11.47 節、2026-12-20。前は、表に無い場所と保存していないノートは 0)。画面の語は「秘匿 1・2・3」。
- 保留の置物・評価の出力の置き換え・新しい機密セル・暗号化し直し・古い版を外すことは段 1 (nbcell) だけ。

## 置物セルの形
- 暗号文を持つ置物: Cell[BoxData[TemplateBox[{uuid, 見出し, 手がかり}, "SourceVaultEncryptedCell", DisplayFunction -> …]], 元のスタイル, CellTags -> {"SourceVaultEncrypted"}, Editable -> False, …, TaggingRules -> <|"claudecode" -> <|"privacyLevel", "confidential" -> True, "plOrigin"|>, "SourceVault" -> <|"NBEnc" -> <|"SchemaVersion", "CellUUID", "KeyGroup", "KeyVersion", "KeyFingerprint", "PrivacyLevel", "PLOrigin", "OriginalStyle", "Schema", "Label", "CreatedAt", "ModifiedAt", "PayloadDigest", "Payload"|>|>|>]。
- Input の置物は TemplateBox に 4 つ目の引数 "\"<uuid>\"" と InterpretationFunction を持ち、評価すると SourceVaultNBEncRun["<uuid>"] になる。
- 見出しは "PL 0.98"。段 2 の新しい置物は "秘匿 2 PL 0.90" (2026-12-13 以前に作った段 2 の置物は "段 2 PL 0.90" のまま。確かめは見出しの文字を見ない)。表示の関数の頭に、手がかりから作る EncryptedObject 風のアイコン (説明「暗号化セル」) を置く。
- 宣言したセルの置物は消せない設定 (Editable -> False。V13。評価が作る出力スタイル (Output・Print・Message・MSG・Echo) の置物には Deletable -> False を付けない。代わりに GeneratedCell -> True, CellAutoOverwrite -> True を付け、同じ入力の再評価で上書きされる形にする)。消すのは SourceVaultNBEncDeleteCell から。
- 保留の置物の CellTags は {"SourceVaultEncrypted", "SourceVaultPending"} (置物の目印も付ける)。
- 中身は元の Cell 式から揮発項目 (CellChangeTimes・ExpressionUUID・CellLabel) を外して BinarySerialize したもの。暗号文は SourceVaultAtRestEncodeBytes (鍵の組 nbcell か nbcell2、論理パス "<鍵の組>/<CellUUID>") の SVEF v2 を Base64 にしたもの。論理パスはセルの身元だけでファイルの場所に結ばない。
- 編集の時刻 (CellChangeTimes) は置物セルのオプションへ引き継ぐ (平文、MAC の外)。復号したセルには時刻を戻す。
- 平文の側 (TaggingRules) は MAC の外。PL・出どころ・鍵の組・版は SVEF の見出し (MAC の内) にも入り、確かめ・復号時に突き合わせる。平文の側は判定を厳しくする向きにだけ信じる。
- 置物かどうか・スキーマは TaggingRules だけで決まる。箱 (TemplateBox) は表示用で作り直せる。#3 の手がかりは暗号文ハッシュ先頭 16 桁か "Pending:<理由の名前>"。
- 保留の置物 (D9): 暗号化できなかった評価の出力 (Derived) 用。"State" -> "Pending"、"PendingReason" (Failure の種類の名前だけ) を持ち、"Payload"・"PayloadDigest"・"KeyVersion"・"KeyFingerprint" は無い。"PLOrigin" -> "Derived"。中身は作ったカーネルのメモリにだけある。所有者が書いたセル (Declared) は保留にしない。確かめは平文の側だけで結果 "Pending"。あとで SourceVaultNBEncEncodeCell[中身, "Replacing" -> 保留の置物] で普通の置物にする。

## 置物の生成・復号・確認
### SourceVaultNBEncEncodeCell[cell, opts]
Cell 式を暗号化して置物セルを返す。セキュリティキー不要 (公開鍵で書く)。対象は出どころが Declared か Derived のセルだけ (D4)。PL 0.95 以上は鍵の組 nbcell (段 1)、0 より大きく 0.95 未満は nbcell2 (段 2)。段 3 (平文のまま) にするかは呼び出し側が決める。見出しのセル・すでに置物のセルは断る。鍵の組の準備ができていなければ Failure (次の手つき)。平文のままの置物にする道は無い。
→ <|"Status" -> "Encoded" | "Unchanged", "Cell" -> 置物, "CellUUID", "PayloadDigest", "KeyVersion", "Schema", "PlaintextLength"|> か Failure
Options: "PrivacyLevel" -> Automatic (実際には 0〜1 の数が必須。0.95 以上が段 1), "PLOrigin" -> Automatic ("Declared" | "Derived" を渡す), "Label" -> Automatic (None か文字列。所有者の説明。平文で残る), "Schema" -> Automatic (None で残さない), "Value" -> None (式。出力の値。スキーマの取り出しに使う), "Replacing" -> None (前の置物。CellUUID・作った時刻・説明を引き継ぐ。保留の置物も可), "PreviousCell" -> None (前の中身。同じなら暗号文を変えず "Unchanged")
CellChangeTimes は暗号文に入れず置物の CellChangeTimes に引き継ぐ (グループは中のセルの時刻を合わせる)。"Replacing" では前の置物の時刻と合わせ、中身を替えたのに新しい時刻が無ければ今の時刻を足す (中身が同じ・保留からの暗号化では足さない)。
例: SourceVaultNBEncEncodeCell[cell, "PrivacyLevel" -> 1.0, "PLOrigin" -> "Declared"]

### SourceVaultNBEncPendingCell[cell, opts]
暗号化できなかった評価の出力を置き換える保留の置物を返す (D9)。暗号文を持たない。中身はどこにも入らないので呼び出し側がカーネルのメモリに持つ。PL 0.95 以上で出どころが Derived のセルだけ。Declared・見出し・置物・置物を含むセル (グループ) は断る。
→ <|"Status" -> "Pending", "Cell" -> 保留の置物, "CellUUID", "PendingReason", "Schema", "PlaintextLength"|> か Failure
Options: "PrivacyLevel" -> Automatic (0.95〜1 の数が必須), "PLOrigin" -> "Derived", "Reason" -> Automatic (暗号化を断った Failure か種類の名前。英字で始まる英数字 64 字まで。置物には名前だけ残る), "Label" -> None, "Schema" -> Automatic (None で残さない), "Value" -> None

### SourceVaultNBEncPendingQ[cell] → True | False
保留の置物 ("State" -> "Pending" で暗号文を持たない) なら True。SourceVaultNBEncPlaceholderQ とは重ならない。

### SourceVaultNBEncPlaceholderQ[cell] → True | False
TaggingRules の {"SourceVault", "NBEnc"} に暗号文を持つ置物なら True。それ以外の引数も False。

### SourceVaultNBEncDecodeCells[{置物..}, opts] / SourceVaultNBEncDecodeCells[置物, opts]
置物セルをまとめて復号し元の Cell 式を返す。単一セルを渡すと {cell} として扱う。窓 1 回 + PIN + タッチ 1 回 (SourceVaultAtRestDecodeBytes)。尋ねてよいのは FE の通常の評価だけ。形の壊れた置物・平文の側と見出しが食い違う置物・保留の置物は尋ねる前に断る。復号した中身は PL 1.0 扱いで、モデルの提案コードからは承認が要る。編集の時刻は復号した Cell 式に戻す (グループには戻さない)。
→ <|"Status" -> "Decoded" | "Partial" | "Failed", "Cells" -> {Cell か Failure ..}, "Decoded", "Failed", "Method", "KeyName", "Reasons"|>
Options: "Purpose" -> "nbcell-read" ("nbcell-read" | "nbcell-edit"), "Description" -> None (確認の窓に出す説明), "AskAgain" -> False (True でこの評価で 1 度取り消したあともう一度尋ねる)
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
開いているノートブック nb の置物セルをまとめて復号し、中身をこのカーネルのメモリの表に入れる (5.5 節)。窓 1 回 + PIN + タッチ 1 回。尋ねてよいのは FE の通常の評価と Method -> "Queued" のボタンだけ。秘密鍵は残さない。ノートブックの式・ファイルは置物のまま変わらない。期間はそのノートブックだけで、最長 2 時間・使わない 30 分・画面ロック・スリープ・ノートブックを閉じたとき・SourceVaultNBEncLock で終わる (D8)。復号したセルのうち索引 I3 に断片の無いものは、その場で断片を書く (公開鍵で書くのでキー不要。索引の部品か鍵の組 nbindex が無ければ Missing)。
→ <|"Status" -> "Unlocked" | "Partial" | "AlreadyUnlocked" | "NoEncryptedCells", "Cells", "Decoded", "Failed", "Pending", "PendingLost", "ExpiresInSeconds", "Index" -> <|"Written", "Exists", "Failed"|>|> か Failure (中身は返さない)
Options: "AskAgain" -> False (True でこの評価で 1 度取り消したあともう一度尋ねる), "Notify" -> False (True で開けなかった理由を窓で知らせる。ボタン用), "Cell" -> CellUUID (置物の [開く] が渡す。その置物が段 2 (nbcell2) なら、このノートの段 2 の置物だけを尋ねずに開く。段 1 なら全部)

### SourceVaultNBEncLock[nb, opts] / SourceVaultNBEncLock[]
nb の解錠の期間を終わらせメモリの表からそのセルの中身を消す。引数なしは全ノートブックを施錠 (SourceVaultAtRestLock[] もこれを呼ぶ)。保留の置物の中身 (ファイルに無い) も消える。
→ <|"Status" -> "Locked" | "NotUnlocked" | "Kept", "Cells", "PendingDropped"|>
Options: "Confirm" -> False (True なら保留の中身があるとき消す前に尋ねる。バーのボタン用。やめれば "Kept")

### SourceVaultNBEncStatus[] / SourceVaultNBEncStatus[nb]
引数なし: 解錠中の一覧 <|"Sessions" -> {<|"Notebook", "Id", "Cells", "Pending", "OpenedAt", "Method", "ExpiresInSeconds"|>..}, "Epoch", "Caps"|>。中身は返さない。
nb 指定: <|"State" -> "Locked" | "Unlocked" | "Partial" | "NoEncryptedCells", "Encrypted", "Unlocked", "Pending", "PendingInMemory", "PendingLost", "ExpiresInSeconds"|> (暗号文は FE から読まない)。

### SourceVaultNBEncDisplay[uuid, 手がかり]
置物セルの表示 (5.4 節)。置物の箱の DynamicBox が呼ぶ。メモリの表と時刻を見るだけで、復号・FE の読み書き・窓を出すことをしない。解錠の期間中は元のセルの見た目 (復号した中身。PL 1.0 扱いでモデルの提案コードからは承認が要る)、無ければ錠の表示と「開く」ボタン (と中身を開かずに消す [削除])。保留の置物は、メモリに中身があればそれと「保存されていません」の印、無ければ理由と「もう一度評価してください」。手がかりは暗号文ハッシュ先頭 16 桁か "Pending:<理由の名前>"。

### SourceVaultNBEncInstallBar[nb] → Association | Failure
置物・保留の置物・宣言したが暗号化できていないセルのあるノートブックの上 (DockedCells) にバーを 1 行置く (無くなっていれば外す)。ほかの DockedCells は触らない。「機密セル n 個・施錠中 [開く]」「表示中 [閉じる]」と保存されていない機密セルの数を出す。バーには [機密セルを作る]・[選んだセルを機密にする]・[もう一度暗号化する] のボタンも出る。変わらないときはノートブックに触れない。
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

## 評価の出力の置き換え・保留の再暗号化 (Inc4)
### $SourceVaultNBEncReplaceOutputs
型: True | False, 初期値: False
True のとき、評価の終わりの印付けは、透かしが 0.95 以上の評価の出力を、印を付ける代わりに置物 (暗号化できなければ保留の置物) に替え、出力に出どころ "Derived"、評価した入力セルに "Evaluation" を記録する (5.1 節・5.6 節)。段 2 の置物の入力 (秘匿2 で暗号化した Input・Code) を評価した出力も、評価の終わりに段 2 の置物 (nbcell2) に替える (2026-12-20、11.42 節)。既定が False なのは、評価の終わりの置き換えが所有者の FE で動くこと (Inc0 の U4) をまだ確かめていないため。False の間は印だけ。

### SourceVaultNBEncSealOutputCell[nb, cellIdx, pl] / SourceVaultNBEncSealOutputCell[nb, cellIdx, pl, inputIdx]
評価の出力セル (Output・Print・Message・Echo。cellIdx は NBAccess のセルの番号) を置物に替える (5.6 節)。評価の終わりの印付け (SourceVault_privacy.wl の CellEpilog) が、透かし 0.95 以上の出力ごとに呼ぶ。暗号化できればその置物に、できなければ保留の置物 (D9) に替え、中身はこのカーネルのメモリの表に入れる。替えるのは $SourceVaultNBEncReplaceOutputs が True で、セルの暗号化を始めた保管先 (台帳に鍵の組 nbcell がある・台帳が読めない・そのノートに置物がある。D10) のときだけ。FE を書き換えるのは FE の通常の評価からだけ (Dynamic・タスク・tick からは替えない)。
pl が 0.95 未満のときは、評価した入力セルの番号 inputIdx を渡す (11.42 節)。その入力が段 2 の置物 (鍵の組 nbcell2) で、pl がノートの保管先で段 2 になるときだけ、出力を nbcell2 で暗号化する。それ以外は "NotTier1" (普通の入力の、検索の表示などの 0.85 の出力は印だけ)。段 2 で暗号化できなかった出力は保留の置物にせず、"Status" -> "Mark", "Reason" -> "Tier2NotEncrypted", "EncodeReason" を返して平文のまま残す (パレットの [スキャン] であとから暗号化できる)。
→ <|"Status" -> "Replaced", "Kind" -> "Encoded" | "Pending", "CellUUID", "PendingReason", "Index"|>。替えなかったときは "Status" -> "Off" | "NotTier1" | "NotMainLink" | "Mark" | "Skip" | "WriteFailed" | "Unreadable" と "Reason" ("Mark"・"WriteFailed" は呼び出し側が今までどおり印を付ける)。中身は返さない。

### SourceVaultNBEncRetryPending[nb, opts]
nb の保留の置物を、メモリの表にある中身でもう一度暗号化し、普通の置物に替える (5.6 節)。中身がメモリに無いもの (カーネルの再起動・期間の終わりで消えたもの) は数えるだけ (入力セルをもう一度評価する)。バーの [もう一度暗号化する] と、評価の終わり ("OnlyIfReady" -> True) が呼ぶ。
→ <|"Status" -> "Encrypted" | "Partial" | "StillPending" | "NothingToDo" | "NotReady", "Encrypted", "StillPending", "Lost", "Reasons"|> か Failure。中身は返さない。
Options: "Notify" -> False (True で替えられなかった理由を窓で知らせる。ボタン用), "OnlyIfReady" -> False (True はこのノートの保留の中身がメモリにあり、鍵の組 nbcell の準備ができているときだけ動く)

## 編集の窓・新しい機密セル・置物の実行 (Inc5)
### SourceVaultNBEncEdit[nb, uuid, hint, opts]
解錠した置物 (CellUUID uuid・表示の手がかり hint) の編集の窓を開く (5.9 節)。窓はファイルを持たない作業用のノートで、保存できず、閉じるときに尋ねない (× は破棄と同じ。反映していない編集は失われ、平文はどこにも残らない)。[反映] か Ctrl+S で SourceVaultNBEncReflect。解錠した置物の表示の [編集] が呼ぶ。主リンクの評価からだけ開く。同じセルの窓がもう開いていれば開かない。
→ <|"Status" -> "Opened", "EditNotebook", "CellUUID"|> か Failure。中身は返さない。
Options: "Notify" -> False (True で開けなかった理由を窓で知らせる)

### SourceVaultNBEncNewCell[nb, opts]
nb に新しい機密セルを書くための空の編集の窓を開く (5.9 節。バーの [機密セルを作る] が呼ぶ)。反映すると、元のノートのカーソルの位置に所有者が宣言した置物 (Declared・消せない設定) が入る。元のノートに平文は 1 度も入らない。鍵の組 nbcell の準備ができていなければ開かない。
→ <|"Status" -> "Opened", "EditNotebook"|> か Failure
Options: "PrivacyLevel" -> 1.0 (0.95〜1), "Style" -> "Text", "Notify" -> False

### SourceVaultNBEncReflect[editNb, opts]
編集の窓のセルを暗号化して、元の置物を同じ CellUUID の新しい置物に替える (新しい機密セルの窓なら元のノートのカーソルの位置に挿す)。窓の [反映]・[反映して閉じる] と Ctrl+S が呼ぶ。置物・評価の出力 (元のセルが出力でなければ) は中身に入れない。中身が変わっていなければ書かない ("Unchanged")。編集を始めたあとで元の置物が替わっていれば書かない。暗号化と書き込みが確かめられるまで窓は閉じない (W3)。元のノートが閉じていれば、同じファイルを開き直したノートへ、どこにも開いていなければ閉じたファイルへ書く (新しい機密セルは元のノートを開いてから)。
→ <|"Status" -> "Reflected" | "Unchanged", ...|> か Failure。中身は返さない。
Options: "Close" -> False (True で反映できたら窓を閉じる)

### SourceVaultNBEncDiscard[editNb, opts]
編集の窓を反映せずに閉じる。
→ <|"Status" -> "Discarded" | "Kept"|> か Failure
Options: "Confirm" -> False (True (窓の [破棄]) なら反映していない変更があるとき先に尋ねる)

### SourceVaultNBEncDeleteCell[editNb, opts] / SourceVaultNBEncDeleteCell[nb, uuid, 手がかり, opts]
editNb 形: 編集の窓の元の置物を元のノートから消し、窓を閉じる (5.10 節: 宣言した置物は消せない設定なので消すのはこの口から)。元のノートは変更ありになり、保存するまでファイルは変わらない。
nb, uuid, 手がかり 形: ノート nb の置物 (CellUUID と手がかりが合う 1 つ) を、中身を開かずに消す (置物の [削除] が呼ぶ。施錠中でも消せる。復号しない・キー不要。そのセルの編集の窓があれば閉じる。主リンクの評価からだけ)。
→ <|"Status" -> "Deleted" | "Kept", "CellUUID"|> か Failure
Options: "Confirm" -> True (消す前に確認の窓を出す), "Notify" -> False

### SourceVaultNBEncRun[uuid]
評価しているノートブックの Input の置物 (CellUUID uuid) の中身の式を評価して最後の式の値を返す (5.8 節)。Input の置物を評価すると FE とカーネルがこの式に読み替える (InterpretationFunction)。中身はメモリの表から読み、施錠中なら解錠を尋ねる (主リンクの評価のときだけ)。評価の前に置物の PL を評価の透かしに記録する (出力は評価の終わりに置物になる)。複数の行・セルは順に評価する。値は段 1 の中身から作られる (Private)。

### SourceVaultNBEncSourceDirectory[] → String | Failure
評価しているノートブックのフォルダを返す。編集の窓 (ファイルを持たない) で評価したときは元のノートのフォルダ (NotebookDirectory[] の代わり)。元のノートが未保存なら Failure。

### SourceVaultNBEncDeclare[nb, sel, opts]
選んだ平文のセル (本文・入力) に所有者の宣言で PL (既定 1.0) を付け、その場で暗号化した置物に替える (5.9 節の最後・Inc5b)。sel: 省略 (選択中のセル)・n (セルの番号)・{n1, n2, ...}・"Previous" (評価しているセルのすぐ上。帯の無いノートで最初に宣言するとき SourceVaultNBEncDeclare[EvaluationNotebook[], "Previous"])・"Unsealed" (宣言したが暗号化できていないセルをもう一度暗号化。バーの [もう一度暗号化する])。バーの [選んだセルを機密にする] が呼ぶ。主リンクの評価からだけ行う。
見出し・先頭のメタデータ・todo・ヘッダ (構造を担うセル) と評価の出力は替えない。置物と空のセルは飛ばす。暗号化できなかったセル (鍵の組の準備がまだ・大きすぎる・書けなかった) は替えず、保留の置物にもせず、宣言の印 (Declared) と目印のタグを付けて残す (バーに数と理由を出す)。宣言の前に平文のまま保存されたことがあるセル (セルを書いた時刻がファイルの保存より前) を "PlainSaved" に数える (ファイルは保存するまで前の平文のまま)。
段は PL と保管先の AccessLevel で決める: 段 1 (PL 0.95 以上) は nbcell、段 2 は nbcell2 (OS の鍵)、段 3 (PL が AccessLevel 以下。PL 0 の公開を含む) は暗号化せず Declared の印 (NBMarkCellConfidential) だけを付ける ("Result" -> "Marked")。段 3 の印は評価の出力・構造を担うセルにも付ける。
2026-12-13 (11.40 節): 選んだ置物の段か PL が渡した PL で変わるときは SourceVaultOwnerTicketDialog でセキュリティキーを確かめてから変える (1 回の呼び出しに 1 回。"Confirm" に依らず必ず。下げる置物があれば "Level" -> "H2" = 触れて PIN、確かさ HardwareVerified の ticket だけ受ける。上げるだけなら触れるだけで HardwarePresence 以上を受ける)。段 1・段 2 へは同じ CellUUID の新しい鍵の組の置物に ("Result" -> "Resealed")、段 3・公開へは平文のセルに戻して出どころ Declared の印を付ける ("Unsealed"。保存するとファイルに平文で入る)。中身は解錠の表にあればそれを使い、無ければ復号する (段 1 は窓 1 回 + PIN + タッチ)。変えられなかった置物は "NotChanged" と "Reason"。取り消せば "Kept"。段も PL も同じ置物は飛ばす ("AlreadyEncrypted")。
→ <|"Status" -> "Declared" | "Partial" | "NotEncrypted" | "Nothing" | "Kept", "Sealed", "SealedTier2", "Marked", "NotEncrypted", "Refused", "Skipped", "PlainSaved", "Store", "AccessLevel", "Tier", "Resealed", "Unsealed", "NotChanged", "Cells" -> {<|"CellIdx", "Result", ...|>..}, ...|> か Failure。セルの中身は返さない。
Options: "PrivacyLevel" -> Automatic (= 1.0。0〜1), "Confirm" -> False (True で暗号化する前に尋ねる), "Notify" -> False (True で結果を窓で知らせる)

### SourceVaultNBEncDeclare[nb, "Marked", opts]
機密の印の付いた平文のセルをまとめて暗号化する (11.41 節。パレットの [スキャン] が、ScanConfidentialCells のあとに呼ぶ)。PL はセルの印の数で決まり ("PrivacyLevel" は渡せない)、段 1 は nbcell、段 2 は nbcell2 の鍵を使う。評価の出力 (Output・Print・Message・MSG・Echo) も置物に替える (出どころ Derived)。
替えない: 置物、見出しなど構造を担うセル ("Structural")、評価が触れただけの入力 ("EvaluationOnly")、PL が保管先の AccessLevel 以下のセル ("BelowStore")、鍵の組の準備がまだの段のセル ("NotReady")。出どころの記録の無い入力と、元の変数をたどれない依存の出力・機密を返す関数の出力は「印だけでは決められない」("Unsure") とし、窓で「すべて」を選んだときだけ替える ("Confirm" -> False なら替えない)。暗号化できなかったセルは、印の付いた平文のまま残る。
→ <|"Status" -> "Sealed" | "Partial" | "NotEncrypted" | "NotReady" | "OnlyUnsure" | "Nothing" | "Kept", "Marked", "Sealed", "SealedTier2", "SealedOutputs", "NotEncrypted", "NotReady", "Unsure", "UnsureLeft", "Excluded", "AlreadyEncrypted", "Pending", "PlainSaved", "Cells", ...|> か Failure。セルの中身は返さない。
Options: "Confirm" -> False, "Notify" -> False

## 既存セルの移行 (Inc7、FE に依らない道具)
流れ: Inventory (一覧) → Backup (BitLocker の別ドライブ) → Migrate (既定は試し) → VerifyMigration (照合) → 必要なら Restore。選ぶのは所有者で既定は何も選ばない。ファイルの今の SHA-256 がバックアップの目録と写しの両方と一致するときだけ書く (D11、この確かめを外す道は無い)。

### SourceVaultNBEncInventory[] / SourceVaultNBEncInventory[パス, opts]
引数なしは $onWork・$offWork、パス指定はフォルダか .nb のパス (かその一覧) の閉じた .nb を、式にせず (評価せず) 読んで機密の印のあるセルを振り分けの一覧にする (D4)。何も変えない。セルの中身は返さない。印の無いファイルは式にせず "Files" に入れない。
候補 ("Candidates") は PL 0.95 以上 (数の印か confidential -> True のみなし 1.0) で、構造を担わず (先頭のメタデータ・見出し・todo・ヘッダ)、Input でなく、大きすぎないセル。各候補 <|"CellPath", "Style", "PrivacyLevel", "PLOrigin", "Bytes", "ExpressionUUID"|>。候補でない印のセルは "Excluded" に理由ごとの数で入る。印のある入力セル (D3) は候補にせず "InputCandidates" に同じ形 (と "Mark") で並べる (大きすぎるものは入れない)。所有者が View で選んだものだけを宣言として移す (11.39 節)。
→ <|"Status" -> "OK", "Files" -> {<|"Path", "SHA256", "Bytes", "NotebookPrivate", "Candidates", "InputCandidates", "Excluded", "Encrypted", "Pending"|>..}, "Totals", "Skipped"|>
Options: "MaxFiles"
この戻り値 (か "Files" を減らしたもの) を SourceVaultNBEncMigrate に渡す。

### SourceVaultNBEncBackup[{ファイル..} | 一覧, opts]
既存のファイルを暗号化する前のバックアップを取る (D11)。置き場は BitLocker で守られた、ファイルとは別のドライブ (USB) でなければならない (System.Volume.BitLockerProtection が 1。ロック中・BitLocker なし・同じドライブは断る)。フォルダの下に <時刻> のフォルダを作り、バイト列をそのまま写し、写しを読み直して SHA-256 を確かめ、目録 MANIFEST.json (元のパス・写しの場所・SHA-256) とその自己ハッシュ (.sha256) を書く。Inventory の戻り値を渡すと候補 (か入力セルの選び) のあるファイルだけ写す。SourceVaultNBEncRekey の試しの戻り値を渡すと書き換えるファイル (WouldRekey) だけ写す。写す前に置き場の空きを確かめ、合計 (と余裕) に足りなければ断る ("DestinationTooSmall")。多くのファイルは SourceVaultNBEncBackupStart で別のカーネルに写させる。
→ <|"Status" -> "Done" | "Partial", "Stamp", "Directory", "Files", "Bytes", "Failed" -> {<|"Path", "Reason"|>..}, "BitLockerProtection"|> か Failure
Options: "Destination" -> None (必須), "ProgressFunction" -> None (f[写した数, 全体の数])

### SourceVaultNBEncBackupStart[opts] / SourceVaultNBEncBackupStart[{フォルダか .nb..}, opts]
$onWork・$offWork のすべての .nb (指定時は渡した場所の .nb) を、別のカーネルで SourceVaultNBEncBackup に渡して写し始めすぐ戻る (D11・11.34 節)。このカーネルは待たない。始める前に置き場が BitLocker で守られて解錠されていること・写す場所と別のドライブであることを確かめる。空きは別のカーネルがファイルの大きさを数えてから確かめる。
→ <|"Status" -> "Started" | "AlreadyRunning", "JobId", "Destination", "Next"|> か Failure
Options: "Destination" -> (必須), "DeadlineSeconds" -> 21600

### SourceVaultNBEncBackupStatus[] → Association
BackupStart の回の様子。"Status" -> "None" | "Running" ("Done"・"Total" = 写した冊数・全体) | "Done" ("Result" -> "Done" | "Partial"、"Stamp"・"Files"・"Bytes"・"FailedCount"・"Failed" (理由ごとの数)・"Destination") | "Failed" ("Reason") | "Cancelled" | "Exited" | "Unknown" と次の手 "Next"。パスとセルの中身は返さない (写せなかったファイルのパスは置き場の <Stamp>\MANIFEST.json の Failed)。

### SourceVaultNBEncBackupCancel[] → Association
写している最中の別のカーネルを止める (このカーネルが起こした回だけ)。写しかけのフォルダは目録が無いので移行の確かめには使われない。

### SourceVaultNBEncMigrate[一覧, "Backup" -> フォルダ, opts]
振り分けの一覧 (Inventory の戻り値か <|"Path", "SHA256", "Cells" -> {CellPath..}|> の一覧) のセルを、閉じたファイルの中で置物に替える。既定は試し: ファイルは変えず、ファイルごとに移せるか・バックアップの確かめに通るかを返す。本番は所有者の FE で評価し、鍵の組 nbcell が準備でき、"Backup" の置き場が BitLocker で守られ (解錠済み)、ファイルの今の SHA-256 が目録と写しの両方と一致するものだけ書き換える。FE で開いているファイルは書き換えない。書いたあと置物を鍵なしで確かめ、合わなければバックアップの写しで戻す。移行の記録 (パス・ハッシュ・CellUUID) はバックアップの置き場の MIGRATED.jsonl に書く。同じ書き込みで、ノートの DockedCells に機密セルのバー (開くと「施錠中 [開く]」) を置く (ほかのドッキングしたセルは残す。戻り値の "Bar")。
入力セル (D3) は、一覧の要素の "InputCells" -> {CellPath..} に挙げたもの (所有者が View で選んだもの) だけを所有者の宣言 (PLOrigin Declared) として移す。"Candidates"・"Cells" に入力セルを入れても移さない (11.39 節)。
→ 数とファイルごとの結果 (セルの中身は入らない。"Bar" 含む)
Options: "Backup" -> None (必須), "DryRun" -> True (False で本番), "MaxFiles" -> Infinity, "Index" -> Automatic (鍵の組 nbindex の準備ができていれば移したセルの索引の断片も書く), "AllowScript" -> False
例: SourceVaultNBEncMigrate[inv, "Backup" -> "E:\\bk", "DryRun" -> False]

### SourceVaultNBEncVerifyMigration[{ファイル..} | ファイル | 一覧, "Backup" -> フォルダ]
移行したファイルの置物をまとめて復号し (窓 1 回 + PIN + タッチ 1 回)、バックアップの写しの元のセルと比べる。
→ <|"Status" -> "Verified" | "Problems", "Files", "Cells" -> <|"Match", "Mismatch", ..|>, "PerFile"|> (数だけ)
Options: "Backup" -> None (必須)

### SourceVaultNBEncRestore[ファイル, "Backup" -> フォルダ, opts]
移行したファイルをバックアップの写し (移行前の平文) で置き換えて戻す。移行のあとで変わっていないファイル (今の SHA-256 が移行の記録と一致) だけ戻す。既定は試し。FE で開いているファイルは戻さない。戻すと機密セルは平文でファイルに戻る (同期フォルダにも上がる)。
Options: "Backup" -> None (必須), "DryRun" -> True

### SourceVaultNBEncMigratedFiles[フォルダ] → {パス..}
バックアップの置き場の移行の記録 (MIGRATED.jsonl) から、移したノートブックのパスの一覧 (重なりなし・並べたもの) を返す。Dropbox の版の履歴を消すファイルを知るのに使う (11.34.3 節の 10 番)。古い行 (日本語が二重に符号化された行) も読む。何も変えない。

## 鍵の入れ替え (Inc7、11.4.4・11.17 節)
### SourceVaultNBEncRekey[パス, opts] / SourceVaultNBEncRekey[]
鍵の組 nbcell の鍵を新しい版に替えたあと、古い版で暗号化した置物を、閉じたファイルの中で今の版で暗号化し直す。引数なしは Doctor の走査の結果 (SourceVaultNBEncDoctorScanStart) で古い版の置物があったファイルを回す。パスはフォルダか .nb (かその一覧)。変えるのは置物の暗号文・そのハッシュ・鍵の版と指紋・表示の手がかりだけで、中身・CellUUID・PL・出どころ・スキーマ・説明・編集の時刻・セルのほかのオプションは変えない。
既定は試し: キーに触れず、ファイルごとに古い版の置物の数と版ごとの数を返す。本番は所有者の FE で評価し、"Backup" -> BitLocker で守られた置き場 (SourceVaultNBEncBackup の "Destination") が要る (D11)。置き場に今のバイト列と同じ写しのあるファイルだけ書き換える (試しの結果を SourceVaultNBEncBackup[結果, "Destination" -> 置き場] に渡すと書き換えるファイルだけ写す)。選んだ冊の古い版の置物をまとめて復号し (用途 nbcell-edit、窓 1 回 + PIN + タッチ 1 回)、今の版の公開鍵で暗号化し直す。FE で開いているファイル・読んだあとで変わったファイルは書き換えない。書いたあと鍵なしで確かめ、合わなければバックアップの写しで戻す。古い版の鍵を外すのはこの関数の役目でなく、暗号化し直し・索引の書き直しのあとで SourceVaultNBEncPurgeOldKeys を使う。
→ <|"Status" -> "DryRun" | "Done" | "NothingToDo", "KeyVersion" (今の版), "Totals", "Cells", "Deferred", "PerFile" -> {<|"Path", "Result" ("WouldRekey" など), "Cells", "Versions", "Backup"|>..}, "Backup", "Index", "Next"|>。セルの中身は返さない。
Options: "DryRun" -> True, "Backup" -> None (本番で必須), "Index" -> Automatic (nbindex の準備ができていれば暗号化し直したセルの索引の断片も書き、索引 I0 を読み直す), "MaxFiles", "MaxCells" -> 2000 (1 回に回す数。残りは "Deferred" に数え、もう一度評価すると続きを回す)

### SourceVaultNBEncPurgeOldKeys[opts]
鍵の組 nbcell と nbindex の退役した版の鍵を、その版で書いた暗号文がどこにも残っていないと数えてから外す (11.17 節。取り消せない)。nbcell は $onWork・$offWork のすべての .nb を Doctor の走査の結果と照らす: 走査のあとで大きさも更新時刻も変わっていない・読めた・置物の版を数えてあるファイルだけで数え、1 冊でも照らせない (走査が古い・読めなかった)、確かめに通らない置物や読めない印がある、ときは外さない。nbindex は索引の断片と区画のファイルを見出しの版ごとに数える (読めない・名前の合わないファイルがあれば外さない)。
既定は試し: キーに触れず、版ごとに "WouldPurge" か外せない理由 (InUse・ScanNotCurrent など) と数を返す。nbcell の本番には "Backup" -> BitLocker で守られた置き場が要り、置物のあるすべての .nb に今のファイルと同じ写しがあること (外すと、暗号化し直す前に取った写しの古い版の置物は読めなくなるため)。試しに "Backup" -> 置き場を付けると写しの要るファイルを "NeedBackup" に返す (SourceVaultNBEncBackup[結果["NeedBackup"], "Destination" -> 置き場] で写す)。本番は所有者の FE で評価し、SourceVaultAtRestPurgeRetiredKeys に数えた結果を渡して外す (確認の窓、PIN + タッチ 1 回)。もう 1 台の機では、台帳の同期を待ってから SourceVaultAtRestPurgeRetiredKeys["DryRun" -> False] を評価する (タッチ不要)。
→ <|"Status" -> "DryRun" | "Purged" | "NothingToDo", "Versions" -> {<|"KeyGroup", "KeyVersion", "Uses", "Result"|>..}, "Evidence" (組ごとの数), "Backup", "NeedBackup" (パス), "Next"|>。セルの中身は返さない。
Options: "DryRun" -> True, "Backup" -> None, "Groups" -> 全部 ({"nbcell"} などで絞る)

## 一覧を別のカーネルで作る (Inc7)
別のカーネル (素のカーネル、別のプロセス) で作り、このカーネルは待たない。進み・結果は手元の LocalState (Dropbox の外) の atrest\nbinventory\<JobId> に書く (セルの中身は書かない、結果は JSON)。新しい 3 回分だけ残る。起こせない・結果を残さず終わったときはライセンスの席不足の可能性と孤児カーネル停止を知らせる。

### SourceVaultNBEncInventoryStart[] / SourceVaultNBEncInventoryStart[フォルダ, opts]
$onWork・$offWork の (フォルダ指定は渡した場所の) 振り分けの一覧を別のカーネルで作り始めてすぐ戻る。
→ <|"Status" -> "Started" | "AlreadyRunning", "JobId", "Next"|> か Failure
Options: "MaxFiles", "DeadlineSeconds" -> 10800 (超えたら ProcessSupervisor が止める)

### SourceVaultNBEncInventoryStatus[] / SourceVaultNBEncInventoryStatus[JobId]
いちばん新しい (または指定の) 回の様子。"Status" -> "Running" ("Done"・"Total" = 読んだ冊数・全体) | "Done" ("Totals") | "Failed" | "Exited" (結果を残さず終わった) | "Cancelled" | "Unknown" | "None" と次の手 "Next"。パスとセルの中身は返さない。回が無ければ Failure "NotFound"。

### SourceVaultNBEncInventoryCancel[] / SourceVaultNBEncInventoryCancel[JobId]
作っている最中の振り分けの一覧 (別のカーネル) を止める。このカーネルが起こしたものでなければ止められない (Failure "NotInThisKernel")。→ <|"Status" -> "Cancelled" | "NotRunning", "JobId"|>

### SourceVaultNBEncInventoryLoad[] / SourceVaultNBEncInventoryLoad[JobId]
いちばん新しい、できあがった一覧 (または指定の回) を SourceVaultNBEncInventory と同じ形 (と "JobId"・"StartedAt"・"Roots") で返す。

### SourceVaultNBEncInventoryView[] / [一覧] / [JobId]
振り分けの View を出す。一覧が無い・作成中なら作り始めるボタンと進みを出す。できあがった一覧では移すノートブックとセルにチェックを付けて選ぶ (既定は何も選ばない。選ぶだけでは何も変わらない)。印のある入力セル (D3) は ▸ セル の下に別に並び、ファイルのチェックやまとめての選択では選ばれない。チェックしたものだけを所有者の宣言として移す。[選んだものを保存して、次の式を出す] で選択を保存し、バックアップ (SourceVaultNBEncBackup) と移行の試し (SourceVaultNBEncMigrate) の式のセルを置く。一覧は Inventory・InventoryLoad の戻り値を渡せる。

### SourceVaultNBEncInventorySelection["JobId"]
View で保存した選択を Backup・Migrate・VerifyMigration に渡せる形 <|"Status" -> "OK", "Files" -> {<|"Path", "SHA256", "Candidates" -> {<|"CellPath"|>..}, "InputCells" -> {CellPath..} (選んだ入力セルがあるとき)|>..}, "Totals"|> で返す。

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