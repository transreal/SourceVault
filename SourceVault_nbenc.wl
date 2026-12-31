(* ::Package:: *)

(* ============================================================
   SourceVault_nbenc.wl -- ノートブックのセル単位の暗号化 (文書 16)

   This file is encoded in UTF-8.
   Load via: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_nbenc.wl"]]
   (前提: NBAccess_crypto.wl・SourceVault_crypto.wl・SourceVault_atrest.wl が読み込み済み)

   文書: ドキュメント/LLM防御サーベイとリスク評価_20261108/16_ノートブックのセル暗号化とアクセスレベル別の索引_実現可能性と仕様_20261204.md

   Inc2 (2026-12-04): FE に依らない核。
     - セル ⇄ 置物 (SourceVaultNBEncEncodeCell / SourceVaultNBEncDecodeCells)
     - 置物を鍵なしで読む・確かめる (SourceVaultNBEncPlaceholderQ / CellInfo / VerifyCell)
     - 平文で残すスキーマの取り出し (SourceVaultNBEncSchema)
     - 閉じたファイルの置物の一覧 (SourceVaultNBEncFileCells)
   Inc3 の核 (2026-12-05): 復号した中身を期間の間だけ持つメモリの表と、その表示。
     - ノートブック単位の解錠・施錠・状態 (SourceVaultNBEncUnlock / Lock / Status)。期間は所有者の決定 D8
     - 置物セルの表示 (SourceVaultNBEncDisplay) とバー (SourceVaultNBEncInstallBar / BarDisplay)
   評価の結果の暗号化・編集の窓は後の段 (Inc4・Inc5)。開いているノートブックで書き換えるのは、バーの DockedCells だけ
   (呼ばれたときだけ)。セルは書き換えない。
   Inc7 のうち FE に依らない道具 (2026-12-05): 既存のセルの振り分けの一覧・BitLocker の USB へのバックアップ・閉じたファイルの移行
     (既定は試し。バックアップの目録と写しが今のファイルと一致するときだけ書く = D11)・照合・戻す
     (SourceVaultNBEncInventory / Backup / Migrate / VerifyMigration / Restore)。閉じたファイルの書き換えは NBAccess`NBFileMapCells だけ。
     一覧を別のカーネルで作る道具 (SourceVaultNBEncInventoryStart / Status / Cancel / Load) と振り分けの View
     (SourceVaultNBEncInventoryView / Selection)。選ぶのは所有者、既定は何も選ばない。
     Doctor の検出 (SourceVaultNBEncDoctorScan / ScanStart / Status / Report と SystemDoctor の検査 "NBEnc"): 同期フォルダの段 1 の平文セル・
     確かめに通らない置物・保留のまま残った置物を数える。走査は別のカーネルで、変わったファイルだけ読む。検査は手元の要約を読むだけ。
   Inc5 (2026-12-09): 編集の窓・反映・新しい機密セル・置物の実行 (5.8 節・5.9 節・5.10 節)。
     - [編集] (解錠した置物の表示) で、ファイルを持たない作業用のノート (保存できない・閉じるときに尋ねない) を開き、復号したセルを置く
       (SourceVaultNBEncEdit)。Ctrl+S と窓の上の [反映] で、置物を同じ CellUUID の新しい置物に替える (SourceVaultNBEncReflect)。
       元のノートが閉じていれば、同じファイルを開き直したノートへ、どこにも開いていなければ閉じたファイルへ (NBAccess`NBFileMapCells) 書く。
     - バーの「機密セルを作る」で、空の編集の窓を開く (SourceVaultNBEncNewCell)。反映すると、元のノートのカーソルの位置に置物が入る。
     - [破棄] (SourceVaultNBEncDiscard)・[元のセルを削除] (SourceVaultNBEncDeleteCell、確認つき)。
     - Input の置物は評価すると SourceVaultNBEncRun["<CellUUID>"] になり、メモリの中身 (施錠中なら解錠を尋ねる) を評価する。
     - セルの書き換えは NBAccess の口 (NBCellReplaceEncrypted / NBCellInsertEncrypted / NBCellDeleteEncrypted、2026-12-13 から NBCellUnsealEncrypted も) だけ。主リンクの評価からだけ。

   原則 (文書 16 の 4 章)
     N1  ファイルを持つノートブックの式に、段 1 の平文を置かない。置くのは置物 (暗号文とスキーマ) だけ。
     鍵は持ち続けない。復号した中身は、解錠の期間の間だけカーネルのメモリの表に持つ (ファイルにもノートブックの式にも置かない)。

   置物セル (5.2 節)
     Cell[BoxData[TemplateBox[{uuid, 見出し, 表示の手がかり}, "SourceVaultEncryptedCell", DisplayFunction -> …]], 元のスタイル,
     (Input の置物は 4 つ目の引数 "\"<uuid>\"" と InterpretationFunction を持ち、評価すると SourceVaultNBEncRun["<uuid>"] になる。Inc5)
     (暗号化した置物の見出しは "PL 0.98" で、表示の関数の頭に、手がかりから作る EncryptedObject 風のアイコン (説明「暗号化セル」) を置く。
      2026-12-12、文書 16 の 11.35 節。それより前の置物は「暗号化セル PL 0.98」の文字のまま)
       CellTags -> {"SourceVaultEncrypted"}, Editable -> False, …,
       TaggingRules -> <|"claudecode" -> <|"privacyLevel", "confidential" -> True, "plOrigin"|>,
                         "SourceVault" -> <|"NBEnc" -> <|"SchemaVersion", "CellUUID", "KeyGroup", "KeyVersion", "KeyFingerprint",
                            "PrivacyLevel", "PLOrigin", "OriginalStyle", "Schema", "Label", "CreatedAt", "ModifiedAt",
                            "PayloadDigest", "Payload"|>|>|>]
     - 中身は、元の Cell 式から揮発する項目 (CellChangeTimes・ExpressionUUID・CellLabel) を外して BinarySerialize したもの。
     - 編集の時刻 (CellChangeTimes) は捨てずに、置物セルのオプションへ引き継ぐ (2026-12-05 所有者の決定。文書 16 の 9.4 節)。
       置物だけ時刻が無い、という例外を作らない。中身を替えると時刻が増え、復号したセルには時刻を戻す。平文で、MAC の外。
     - 暗号文は SourceVaultAtRestEncodeBytes (鍵の組 nbcell、論理パス "nbcell/<CellUUID>") の SVEF v2 を Base64 にしたもの。
       論理パスはセルの身元だけで、ファイルの場所には結ばない (名前の変更・複製・貼り付けで読めなくならない)。
     - 平文の側 (TaggingRules) は MAC の外にある。PL・出どころ・鍵の組・版は SVEF の見出し (MAC の内) にも入っていて、
       確かめるとき・復号するときに突き合わせる。平文の側は、判定を厳しくする向きにだけ信じる。
     - 置物かどうか・スキーマは TaggingRules だけで決まる。箱 (TemplateBox) は表示のためのもので、作り直せる。

   保留の置物 (5.6 節、所有者の決定 D9。2026-12-05 に形と確かめだけを足した)
     暗号化できなかった評価の出力を、平文のセルのままノートブックに残さないための置物。暗号文を持たない。
       "SourceVault" -> <|"NBEnc" -> <|"SchemaVersion", "CellUUID", "KeyGroup", "State" -> "Pending", "PendingReason",
          "PrivacyLevel", "PLOrigin" -> "Derived", "OriginalStyle", "Schema", "Label", "CreatedAt", "ModifiedAt"|>|>
     - "Payload"・"PayloadDigest"・"KeyVersion"・"KeyFingerprint" は無い。中身は置物にもファイルにも入らず、
       作ったカーネルのメモリにだけある (持つのは後の段の役目。この核は持たない)。
     - 対象は評価の出力 (Derived) だけ。所有者が書いたセル (Declared) は保留にしない (元のセルを残す)。
     - "PendingReason" は、暗号化を断った Failure の種類の名前だけ (文は入れない)。
     - MAC の内の見出しが無いので、確かめは平文の側だけで行う (段 1 の印が保たれているか・形)。結果は "Pending"。
     - あとで暗号化できたら、SourceVaultNBEncEncodeCell[中身, "Replacing" -> 保留の置物] で普通の置物にする。
   ============================================================ *)

BeginPackage["SourceVault`", {"NBAccess`"}];

SourceVaultNBEncEncodeCell::usage =
  "SourceVaultNBEncEncodeCell[cell, \"PrivacyLevel\" -> pl, \"PLOrigin\" -> \"Declared\" | \"Derived\"] は Cell 式を暗号化して置物セルを返す。セキュリティキーは要らない (公開鍵で書く)。" <>
  "戻り値は <|\"Status\" -> \"Encoded\", \"Cell\" -> 置物, \"CellUUID\", \"PayloadDigest\", \"KeyVersion\", \"Schema\", \"PlaintextLength\"|> か Failure。" <>
  "対象は出どころが Declared か Derived のセルだけ (文書 16 の D4)。PL 0.95 以上は鍵の組 nbcell (段 1、セキュリティキーで守る)、" <>
  "0 より大きく 0.95 未満は鍵の組 nbcell2 (段 2、OS の鍵。2026-12-12、11.40 節) で暗号化する。段 3 (平文のまま) にするかは呼び出し側が決める。" <>
  "見出しのセルと、すでに置物のセルは断る。" <>
  "鍵の組の準備ができていなければ Failure で、次の手を返す (平文のまま置物にする道は無い)。" <>
  "オプション: \"Label\" (所有者の説明。平文で残る)、\"Schema\" -> None (スキーマを残さない)、\"Value\" -> 式 (出力の値。スキーマの取り出しに使う)、" <>
  "\"Replacing\" -> 前の置物 (CellUUID・作った時刻・説明を引き継ぐ。保留の置物も渡せる)、\"PreviousCell\" -> 前の中身 (同じなら暗号文を変えず \"Status\" -> \"Unchanged\")。" <>
  "セルの編集の時刻 (CellChangeTimes) は、暗号文には入れず、置物セルの CellChangeTimes に引き継ぐ (グループは中のセルの時刻を合わせる)。" <>
  "\"Replacing\" では前の置物の時刻と合わせ、中身を替えたのに新しい時刻が無ければ今の時刻を足す (中身が同じ・保留の置物からの暗号化では足さない)。";
SourceVaultNBEncPendingCell::usage =
  "SourceVaultNBEncPendingCell[cell, \"PrivacyLevel\" -> pl, \"Reason\" -> 理由] は、暗号化できなかった評価の出力を置き換える「保留の置物」を返す (文書 16 の D9)。" <>
  "保留の置物は暗号文を持たない。中身はどこにも入らないので、呼び出し側がカーネルのメモリに持つ (ファイルには平文も暗号文も残らない)。" <>
  "戻り値は <|\"Status\" -> \"Pending\", \"Cell\" -> 保留の置物, \"CellUUID\", \"PendingReason\", \"Schema\", \"PlaintextLength\"|> か Failure。" <>
  "対象は PL 0.95 以上で、出どころが Derived (評価の出力) のセルだけ。所有者が書いたセル (Declared) は保留にしない (元のセルを残す)。見出し・置物・置物を含むセルは断る。" <>
  "\"Reason\" は、暗号化を断った Failure か、その種類の名前 (英字で始まる英数字 64 字まで)。置物に残るのは名前だけで、文は残さない。" <>
  "オプション: \"Schema\" -> None (スキーマを残さない)、\"Value\" -> 式 (スキーマの取り出しに使う)、\"Label\"。" <>
  "あとで暗号化できたら SourceVaultNBEncEncodeCell[中身, \"Replacing\" -> 保留の置物] で普通の置物にする (CellUUID・作った時刻を引き継ぐ)。";
SourceVaultNBEncPendingQ::usage =
  "SourceVaultNBEncPendingQ[cell] は、Cell 式が保留の置物 (TaggingRules の {\"SourceVault\", \"NBEnc\"} が \"State\" -> \"Pending\" で、暗号文を持たない) なら True。" <>
  "暗号文を持つ置物 (SourceVaultNBEncPlaceholderQ) とは重ならない。";
SourceVaultNBEncDecodeCells::usage =
  "SourceVaultNBEncDecodeCells[{置物..}, \"Purpose\" -> \"nbcell-read\" | \"nbcell-edit\"] は置物セルをまとめて復号し、元の Cell 式を返す。" <>
  "窓 1 回 + PIN + タッチ 1 回 (SourceVaultAtRestDecodeBytes)。尋ねてよいのは FE の通常の評価だけ。" <>
  "戻り値は <|\"Status\" -> \"Decoded\" | \"Partial\" | \"Failed\", \"Cells\" -> {Cell か Failure ..}, \"Decoded\", \"Failed\", \"Method\", \"KeyName\", \"Reasons\"|>。" <>
  "形の壊れた置物・平文の側と見出しが食い違う置物は、尋ねる前に断る。復号した中身 (PL 1.0 扱い) を返すので、モデルの提案コードからは承認が要る。" <>
  "置物セルが持つ編集の時刻 (CellChangeTimes) は、復号した Cell 式に戻す (グループには戻さない)。";
SourceVaultNBEncVerifyCell::usage =
  "SourceVaultNBEncVerifyCell[置物] は、セキュリティキーなしで置物を確かめる: 形・暗号文のハッシュ・MAC と論理パス・平文の側 (PL・出どころ・鍵の組・版・機密の印) と見出しの食い違い。" <>
  "戻り値は <|\"Status\" -> \"Verified\" | \"Unverified\" | \"Invalid\" | \"Pending\", \"CellUUID\", \"Findings\" -> {<|\"Code\", \"Detail\"|>..}, \"Header\"|>。" <>
  "この機に MAC の鍵が無いとき (2 台目で、まだ 1 度も復号していない) は \"Unverified\"。" <>
  "保留の置物 (暗号文を持たない) は、平文の側だけで形と段 1 の印を確かめ、\"Pending\" (\"PendingReason\" つき) を返す。壊れていれば \"Invalid\"。";
SourceVaultNBEncPlaceholderQ::usage =
  "SourceVaultNBEncPlaceholderQ[cell] は、Cell 式が置物セル (TaggingRules に {\"SourceVault\", \"NBEnc\"} の暗号文を持つ) なら True。";
SourceVaultNBEncCellInfo::usage =
  "SourceVaultNBEncCellInfo[置物] は、置物の平文の情報 (CellUUID・鍵の組・版・PL・出どころ・元のスタイル・スキーマ・説明・時刻・暗号文のハッシュと大きさ) を返す。鍵は要らない。暗号文そのものは含めない。" <>
  "保留の置物では \"State\" -> \"Pending\" と \"PendingReason\" が付き、鍵の版・暗号文のハッシュは Missing、\"PayloadBytes\" は 0。";
SourceVaultNBEncSchema::usage =
  "SourceVaultNBEncSchema[cell] は、Cell 式から平文で残すスキーマ <|\"Kind\", \"Dimensions\", \"Columns\", \"Symbols\", \"ByteCount\"|> を取り出す (文書 16 の 5.2.1 節)。" <>
  "SourceVaultNBEncSchema[cell, value] は、出力の値 value から形を取り出す。" <>
  "列名は、どの行にも現れる文字列のキーだけ (30 列まで)。一番外の連想のキー・Text セルの文は出さない。";
SourceVaultNBEncFileCells::usage =
  "SourceVaultNBEncFileCells[path] は、閉じた .nb ファイルの置物セルの一覧を返す。鍵は要らない。ノートブックの式は評価しない (TaggingRules のデータだけを取り出す)。" <>
  "戻り値は <|\"Status\" -> \"OK\", \"Count\", \"Cells\" -> {SourceVaultNBEncCellInfo の形 ..}, \"DuplicateUUIDs\"|> か Failure。" <>
  "\"IncludeCells\" -> True で、各項目に \"Cell\" (確かめ・復号に渡せる置物) を付ける。置物の無いファイルは式にせず \"Count\" -> 0 を返す。" <>
  "保留の置物 (暗号文を持たない) は \"Cells\"・\"Count\" に入れず、\"Pending\" -> {情報 ..} に分けて返す (式にしたファイルのときだけ付く)。";
SourceVaultNBEncDisplay::usage =
  "SourceVaultNBEncDisplay[uuid, 手がかり] は置物セルの表示 (文書 16 の 5.4 節)。置物の箱の DynamicBox が呼ぶ。メモリの表と時刻を見るだけで、復号・FE の読み書き・窓を出すことをしない。" <>
  "そのセルが解錠の期間の中にあれば元のセルの見た目を、無ければ錠の表示と「開く」ボタンを返す。保留の置物は、メモリに中身があればそれと「保存されていません」の印を、無ければ理由と「もう一度評価してください」を返す。" <>
  "手がかりは、暗号文のハッシュの先頭 16 桁か \"Pending:<理由の名前>\" (置物を作るときに箱に入る)。解錠している間は復号した中身 (PL 1.0 扱い) を返すので、モデルの提案コードからは承認が要る。";
SourceVaultNBEncUnlock::usage =
  "SourceVaultNBEncUnlock[nb] は、開いているノートブック nb の置物セルをまとめて復号し、中身をこのカーネルのメモリの表に入れる (文書 16 の 5.5 節)。" <>
  "窓 1 回 + PIN + タッチ 1 回。尋ねてよいのは FE の通常の評価と Method -> \"Queued\" のボタンだけ。秘密鍵は残さない。ノートブックの式・ファイルは置物のまま変わらない。" <>
  "期間はそのノートブックだけで、最長 2 時間・使わない 30 分・画面ロック・スリープ・ノートブックを閉じたとき・SourceVaultNBEncLock で終わる (所有者の決定 D8)。" <>
  "戻り値は <|\"Status\" -> \"Unlocked\" | \"Partial\" | \"AlreadyUnlocked\" | \"NoEncryptedCells\", \"Cells\", \"Decoded\", \"Failed\", \"Pending\", \"PendingLost\", \"ExpiresInSeconds\", \"Index\"|> か Failure (中身は返さない)。" <>
  "復号したセルのうち索引 I3 に断片の無いものは、その場で断片を書く (公開鍵で書くのでキーは要らない。\"Index\" -> <|\"Written\", \"Exists\", \"Failed\"|>。索引の部品か鍵の組 nbindex が無ければ Missing。2026-12-09、Inc3)。" <>
  "オプション: \"AskAgain\" -> True (この評価で 1 度取り消したあとにもう一度尋ねる)、\"Notify\" -> True (開けなかった理由を窓で知らせる。ボタン用)、" <>
  "\"Cell\" -> CellUUID (置物の [開く] が渡す。その置物が段 2 (鍵の組 nbcell2) なら、このノートの段 2 の置物だけを尋ねずに開く。段 1 なら、今までどおり全部。2026-12-12、11.40 節)。";
SourceVaultNBEncLock::usage =
  "SourceVaultNBEncLock[nb] は、ノートブック nb の解錠の期間を終わらせ、メモリの表からそのセルの中身を消す。SourceVaultNBEncLock[] は全部のノートブックを施錠する (SourceVaultAtRestLock[] も、これを呼んで一緒に閉じる)。" <>
  "保留の置物の中身 (暗号化できなかった評価の出力。ファイルに無い) も消える。戻り値は <|\"Status\" -> \"Locked\" | \"NotUnlocked\" | \"Kept\", \"Cells\", \"PendingDropped\"|>。" <>
  "\"Confirm\" -> True なら、保留の中身があるときに消す前に尋ねる (バーのボタン用。やめれば \"Kept\")。";
SourceVaultNBEncStatus::usage =
  "SourceVaultNBEncStatus[] は、解錠しているノートブックの一覧 <|\"Sessions\" -> {<|\"Notebook\", \"Id\", \"Cells\", \"Pending\", \"OpenedAt\", \"Method\", \"ExpiresInSeconds\"|>..}, \"Epoch\", \"Caps\"|> を返す。中身は返さない。" <>
  "SourceVaultNBEncStatus[nb] は、そのノートブックの <|\"State\" -> \"Locked\" | \"Unlocked\" | \"Partial\" | \"NoEncryptedCells\", \"Encrypted\", \"Unlocked\", \"Pending\", \"PendingInMemory\", \"PendingLost\", \"ExpiresInSeconds\"|> を返す (暗号文は FE から読まない)。";
SourceVaultNBEncInstallBar::usage =
  "SourceVaultNBEncInstallBar[nb] は、置物・保留の置物のあるノートブックの上 (DockedCells) にバーを 1 行置く (無くなっていれば外す)。ほかの DockedCells は触らない。" <>
  "バーは「機密セル n 個・施錠中 [開く]」「表示中 [閉じる]」と、保存されていない機密セルの数を出す。変わらないときはノートブックに触れない。" <>
  "戻り値は <|\"Status\" -> \"Installed\" | \"Present\" | \"Removed\" | \"Absent\", \"Encrypted\", \"Pending\"|> か Failure。";
SourceVaultNBEncBarDisplay::usage =
  "SourceVaultNBEncBarDisplay[nb] はバーの表示 (バーの DynamicBox が呼ぶ)。メモリの表と、主リンクで数えた数を見るだけ。セルの中身は返さない。";
SourceVaultNBEncSealOutputCell::usage =
  "SourceVaultNBEncSealOutputCell[nb, cellIdx, pl] は、評価の出力セル (Output・Print・Message・Echo。cellIdx は NBAccess のセルの番号) を置物に替える (文書 16 の 5.6 節・Inc4)。" <>
  "評価の終わりの印付け (SourceVault_privacy.wl の CellEpilog) が、透かしが 0.95 以上の評価の出力ごとに呼ぶ。" <>
  "SourceVaultNBEncSealOutputCell[nb, cellIdx, pl, inputIdx] は、評価した入力セル inputIdx が段 2 の置物のとき、0.95 未満の PL の出力を段 2 の鍵の組 nbcell2 で暗号化する " <>
  "(2026-12-20、11.42 節。入力が段 2 の置物でなければ \"NotTier1\"。暗号化できなければ保留の置物にせず \"Mark\")。" <>
  "暗号化できればその置物に、できなければ保留の置物 (暗号文も中身も持たない。所有者の決定 D9) に替え、中身はこのカーネルのメモリの表に入れる (所有者は結果をそのまま見続けられる)。" <>
  "替えるのは $SourceVaultNBEncReplaceOutputs が True で、セルの暗号化を始めた保管先 (台帳に鍵の組 nbcell がある・台帳が読めない・そのノートに置物がある。D10) のときだけ。" <>
  "FE を書き換えるのは FE の通常の評価からだけ (Dynamic・タスク・tick からは替えない)。" <>
  "戻り値は <|\"Status\" -> \"Replaced\", \"Kind\" -> \"Encoded\" | \"Pending\", \"CellUUID\", \"PendingReason\", \"Index\"|>、" <>
  "替えなかったときは \"Status\" -> \"Off\" | \"NotTier1\" | \"NotMainLink\" | \"Mark\" | \"Skip\" | \"WriteFailed\" | \"Unreadable\" と \"Reason\"。\"Mark\"・\"WriteFailed\" のときは、呼び出し側が今までどおり印を付ける。中身は返さない。";
SourceVaultNBEncRetryPending::usage =
  "SourceVaultNBEncRetryPending[nb] は、ノートブック nb の保留の置物 (暗号化できなかった評価の出力) を、メモリの表にある中身でもう一度暗号化し、普通の置物に替える (5.6 節)。" <>
  "中身がメモリに無いもの (カーネルの再起動・期間の終わりで消えたもの) は数えるだけで、何もしない (入力セルをもう一度評価する)。" <>
  "バーの「もう一度暗号化する」と、評価の終わり (\"OnlyIfReady\" -> True: このノートの保留の中身がメモリにあり、鍵の組 nbcell の準備ができているときだけ) が呼ぶ。" <>
  "戻り値は <|\"Status\" -> \"Encrypted\" | \"Partial\" | \"StillPending\" | \"NothingToDo\" | \"NotReady\", \"Encrypted\", \"StillPending\", \"Lost\", \"Reasons\"|> か Failure。中身は返さない。" <>
  "\"Notify\" -> True で、替えられなかった理由を窓で知らせる (ボタン用)。";
SourceVaultNBEncEdit::usage =
  "SourceVaultNBEncEdit[nb, uuid, hint] は、ノートブック nb の解錠した置物 (CellUUID uuid・表示の手がかり hint) の編集の窓を開く (文書 16 の 5.9 節・Inc5)。" <>
  "編集の窓はファイルを持たない作業用のノートで、保存できず、閉じるときに尋ねない (× は破棄と同じ。反映していない編集は失われ、平文はどこにも残らない)。" <>
  "窓の上の [反映] か Ctrl+S で元の置物に反映する (SourceVaultNBEncReflect)。解錠した置物の表示の [編集] が呼ぶ。主リンクの評価 (Queued のボタン・FE の通常の評価) からだけ開く。" <>
  "同じセルの窓がもう開いていれば開かない。戻り値は <|\"Status\" -> \"Opened\", \"EditNotebook\", \"CellUUID\"|> か Failure。中身は返さない。\"Notify\" -> True で、開けなかった理由を窓で知らせる。";
SourceVaultNBEncNewCell::usage =
  "SourceVaultNBEncNewCell[nb] は、ノートブック nb に新しい機密セルを書くための空の編集の窓を開く (5.9 節・Inc5。バーの「機密セルを作る」が呼ぶ)。" <>
  "反映すると、元のノートのカーソルの位置 (カーソルのあるセルの後ろ・セルの間ならその場所) に、所有者が宣言した置物 (出どころ Declared・消せない設定) が入る。元のノートに平文は 1 度も入らない。" <>
  "\"PrivacyLevel\" (既定 1.0、0.95〜1)・\"Style\" (既定 \"Text\") を選べる。鍵の組 nbcell の準備ができていなければ開かない。戻り値は <|\"Status\" -> \"Opened\", \"EditNotebook\"|> か Failure。";
SourceVaultNBEncReflect::usage =
  "SourceVaultNBEncReflect[editNb] は、編集の窓 editNb のセルを暗号化して、元の置物を同じ CellUUID の新しい置物に替える (新しい機密セルの窓なら、元のノートのカーソルの位置に挿す。5.9 節・Inc5)。" <>
  "窓の [反映]・[反映して閉じる] と Ctrl+S が呼ぶ。置物・評価の出力 (元のセルが出力でなければ) は中身に入れない。中身が変わっていなければ書かない (\"Unchanged\")。" <>
  "編集を始めたあとで元の置物が替わっていれば書かない。暗号化と書き込みが確かめられるまで、窓は閉じない (W3)。" <>
  "元のノートが閉じていれば、同じファイルを開き直したノートへ、どこにも開いていなければ閉じたファイルへ書く (新しい機密セルは、元のノートを開いてから)。" <>
  "\"Close\" -> True で、反映できたら窓を閉じる。戻り値は <|\"Status\" -> \"Reflected\" | \"Unchanged\", ...|> か Failure。中身は返さない。";
SourceVaultNBEncDiscard::usage =
  "SourceVaultNBEncDiscard[editNb] は、編集の窓を反映せずに閉じる (5.9 節・Inc5)。\"Confirm\" -> True (窓の [破棄]) なら、反映していない変更があるときに先に尋ねる。戻り値は <|\"Status\" -> \"Discarded\" | \"Kept\"|> か Failure。";
SourceVaultNBEncDeleteCell::usage =
  "SourceVaultNBEncDeleteCell[editNb] は、編集の窓の元の置物セルを元のノートから消し、窓を閉じる (5.10 節: 宣言した置物は消せない設定なので、消すのはこの口から。Inc5)。" <>
  "既定で、消す前に確認の窓を出す (\"Confirm\" -> True)。元のノートは変更ありになり、保存するまでファイルは変わらない。戻り値は <|\"Status\" -> \"Deleted\" | \"Kept\", \"CellUUID\"|> か Failure。" <>
  "SourceVaultNBEncDeleteCell[nb, uuid, 手がかり] は、ノート nb の置物 (CellUUID と表示の手がかりが合うもの 1 つ) を、中身を開かずに消す (置物の [削除] が呼ぶ。施錠中でも消せる。復号しない・キーは要らない。" <>
  "そのセルの編集の窓があれば閉じる。主リンクの評価からだけ。2026-12-12、11.40 節)。オプションは同じ。";
SourceVaultNBEncRun::usage =
  "SourceVaultNBEncRun[uuid] は、評価しているノートブックの Input の置物 (CellUUID uuid) の中身の式を評価して、最後の式の値を返す (5.8 節・Inc5)。" <>
  "Input の置物を評価すると、FE とカーネルがこの式に読み替える (置物の InterpretationFunction)。中身はメモリの表から読み、施錠中なら解錠を尋ねる (主リンクの評価のときだけ)。" <>
  "評価の前に、置物の PL を評価の透かしに記録する (出力は評価の終わりに置物になる)。複数の行・セルは順に評価する。値は段 1 の中身から作られる (Private)。";
SourceVaultNBEncDeclare::usage =
  "SourceVaultNBEncDeclare[nb] は、ノートブック nb で選んだ平文のセル (本文・入力) に、所有者の宣言で段 1 (既定 PL 1.0) を付けて、その場で暗号化した置物に替える (文書 16 の 5.9 節の最後・Inc5b)。" <>
  "SourceVaultNBEncDeclare[nb, n]・SourceVaultNBEncDeclare[nb, {n1, n2, ...}] はセルの番号で、SourceVaultNBEncDeclare[nb, \"Previous\"] は評価しているセルのすぐ上のセルを選ぶ " <>
  "(帯の無いノートで最初に宣言するときは、そのセルの下で SourceVaultNBEncDeclare[EvaluationNotebook[], \"Previous\"] を評価する)。バーの [選んだセルを機密にする] が呼ぶ。" <>
  "見出し・先頭のメタデータ・todo・ヘッダ (構造を担うセル) と評価の出力は替えない。置物と空のセルは飛ばす。主リンクの評価 (Queued のボタン・FE の通常の評価) からだけ行う。" <>
  "暗号化できなかったセル (鍵の組 nbcell の準備がまだ・大きすぎる・書けなかった) は替えず、保留の置物にもせず、宣言の印 (出どころ Declared) と目印のタグを付けて残す。" <>
  "バーに「宣言したが暗号化できていないセル」の数と理由を出し、SourceVaultNBEncDeclare[nb, \"Unsealed\"] (バーの [もう一度暗号化する]) でもう一度暗号化する。" <>
  "宣言の前に平文のまま保存されたことがあるセル (セルを書いた時刻がファイルの保存より前) を数える (\"PlainSaved\")。ファイルは、保存するまで前の平文のまま。" <>
  "\"PrivacyLevel\" (既定 Automatic = 1.0。0〜1)・\"Confirm\" (既定 False。True で、暗号化する前に尋ねる)・\"Notify\" (既定 False。True で結果を窓で知らせる) を選べる。" <>
  "2026-12-12 (文書 16 の 11.40 節): 段は PL とノートブックの保管先の AccessLevel で決める (LocalState は 0.94、ほかの場所と保存していないノートは 0.5)。" <>
  "段 1 (PL 0.95 以上) は鍵の組 nbcell、段 2 は鍵の組 nbcell2 (OS の鍵) で暗号化する。段 3 (PL が AccessLevel 以下。PL 0 の公開を含む) は暗号化せず、" <>
  "出どころ Declared の印 (NBMarkCellConfidential) だけを付ける (\"Result\" -> \"Marked\")。段 3 の印は評価の出力・構造を担うセルにも付ける。" <>
  "戻り値は <|\"Status\" -> \"Declared\" | \"Partial\" | \"NotEncrypted\" | \"Nothing\" | \"Kept\", \"Sealed\", \"SealedTier2\", \"Marked\", \"NotEncrypted\", \"Refused\", \"Skipped\", \"PlainSaved\", " <>
  "\"Store\", \"AccessLevel\", \"Tier\", \"Cells\" -> {<|\"CellIdx\", \"Result\", ...|>, ...}, ...|> か Failure。セルの中身は返さない。" <>
  "2026-12-13 (11.40 節の末尾): 選んだ置物 (暗号化したセル) の段か PL が、渡した PL で変わるときは、セキュリティキーで確かめてから変える " <>
  "(SourceVaultOwnerTicketDialog。1 回の呼び出しに 1 回。\"Confirm\" に依らず必ず。下げる置物があれば \"Level\" -> \"H2\" = 触れて PIN を入れ、確かさ HardwareVerified の ticket だけを受ける。" <>
  "上げるだけなら触れるだけで、HardwarePresence 以上を受ける)。" <>
  "段 1・段 2 へは同じ CellUUID の新しい鍵の組の置物に (\"Result\" -> \"Resealed\")、段 3・公開へは平文のセルに戻して出どころ Declared の印を付ける (\"Unsealed\"。保存するとファイルに平文で入る)。" <>
  "中身は解錠の表にあればそれを使い、無ければ復号する (段 1 は窓 1 回 + PIN + タッチ)。変えられなかった置物は \"NotChanged\" と \"Reason\"。取り消せば \"Kept\"。" <>
  "段も PL も同じ置物は今までどおり飛ばす (\"AlreadyEncrypted\")。戻り値に \"Resealed\"・\"Unsealed\"・\"NotChanged\" の数が入る。\n" <>
  "SourceVaultNBEncDeclare[nb, \"Marked\"] (2026-12-20、文書 16 の 11.41 節。パレットの [スキャン] が呼ぶ) は、機密の印の付いた平文のセルをまとめて暗号化する。" <>
  "PL はセルの印の数で決まり、評価の出力 (Output・Print・Message・MSG・Echo) も段 1・段 2 の置物に替える。見出しなどの構造を担うセル・評価が触れただけの入力 (出どころ Evaluation)・" <>
  "PL が保管先の AccessLevel 以下のセルは替えない。出どころの記録の無い入力と、元の変数をたどれない依存の出力は、窓で所有者が「すべて暗号化する」を選んだときだけ替える (\"Confirm\" -> False なら替えない)。" <>
  "暗号化できなかったセルは、印の付いた平文のまま残る。戻り値は <|\"Status\" -> \"Sealed\" | \"Partial\" | \"NotEncrypted\" | \"NotReady\" | \"OnlyUnsure\" | \"Nothing\" | \"Kept\", " <>
  "\"Marked\", \"Sealed\", \"SealedTier2\", \"SealedOutputs\", \"NotEncrypted\", \"NotReady\", \"Unsure\", \"UnsureLeft\", \"Excluded\", \"AlreadyEncrypted\", ...|> か Failure。";
SourceVaultNBEncSourceDirectory::usage =
  "SourceVaultNBEncSourceDirectory[] は、評価しているノートブックのフォルダを返す。編集の窓 (ファイルを持たない) で評価したときは、元のノートのフォルダを返す (5.9 節・Inc5。NotebookDirectory[] の代わり)。" <>
  "元のノートがまだ保存されていなければ Failure。";
$SourceVaultNBEncReplaceOutputs::usage =
  "$SourceVaultNBEncReplaceOutputs (既定 False) が True のとき、評価の終わりの印付けは、透かしが 0.95 以上の評価の出力を、印を付ける代わりに置物 (暗号化できなければ保留の置物) に替え、" <>
  "評価の出力に出どころ \"Derived\"、評価した入力セルに \"Evaluation\" を記録する (文書 16 の 5.1 節・5.6 節)。" <>
  "段 2 の置物の入力 (秘匿 2) を評価した出力も、段 2 の置物に替える (11.42 節)。" <>
  "既定が False なのは、評価の終わりの置き換えが所有者の FE で動くこと (Inc0 の U4) をまだ確かめていないため。False の間は、評価の終わりの動きは今までと同じ (印だけ)。";
$SourceVaultNBEncEpoch::usage =
  "$SourceVaultNBEncEpoch は置物セルの表示とバーが追う記号。解錠・施錠・期限切れで 1 つ進む。";
$SourceVaultNBEncDisplayMaxBytes::usage =
  "$SourceVaultNBEncDisplayMaxBytes は、解錠したセルをすぐに描く大きさの上限 (メモリ上のバイト数、既定 1000000)。超えるセルは「描く」ボタンを押すまで描かない。";
$SourceVaultNBEncMaxBytes::usage =
  "$SourceVaultNBEncMaxBytes は 1 つのセルの中身 (BinarySerialize したもの) の上限のバイト数。既定は 5000000 (TaggingRules での往復を確かめた大きさ)。";
SourceVaultNBEncInventory::usage =
  "SourceVaultNBEncInventory[] は $onWork・$offWork の、SourceVaultNBEncInventory[フォルダか .nb のパス (か、その一覧)] は渡した場所の、閉じた .nb を式にせずに (評価せずに) 読み、" <>
  "機密の印のあるセルを振り分けの一覧にする (文書 16 の Inc7・D4)。何も変えない。セルの中身は返さない。" <>
  "候補 (\"Candidates\") は、PL 0.95 以上 (数の印か、confidential -> True のみなし 1.0) で、構造を担わず (先頭のメタデータ・見出し・todo・ヘッダ)、Input でなく、大きすぎないセル。" <>
  "それぞれ <|\"CellPath\", \"Style\", \"PrivacyLevel\", \"PLOrigin\" (移すときの出どころ), \"Bytes\", \"ExpressionUUID\"|>。候補でない印のセルは \"Excluded\" に理由ごとの数で入る。" <>
  "印のある入力セル (D3) は候補にしないが、\"InputCandidates\" に同じ形 (と \"Mark\") で並べる。所有者が View で選んだものだけを、宣言として移す (2026-12-12、文書 16 の 11.39 節)。" <>
  "戻り値は <|\"Status\" -> \"OK\", \"Files\" -> {<|\"Path\", \"SHA256\", \"Bytes\", \"NotebookPrivate\", \"Candidates\", \"InputCandidates\", \"Excluded\", \"Encrypted\", \"Pending\"|>..}, \"Totals\", \"Skipped\"|>。" <>
  "印の無いファイルは式にせず、\"Files\" に入れない。この戻り値 (か、\"Files\" を所有者が選んで減らしたもの) を SourceVaultNBEncMigrate に渡す。オプション: \"MaxFiles\"。";
SourceVaultNBEncBackup::usage =
  "SourceVaultNBEncBackup[{ファイル..}, \"Destination\" -> フォルダ] は、既存のファイルを暗号化する前のバックアップを取る (文書 16 の D11)。" <>
  "置き場は BitLocker で守られた、ファイルとは別のドライブ (USB) でなければならない (System.Volume.BitLockerProtection が 1。ロック中・BitLocker なし・同じドライブは断る)。" <>
  "フォルダの下に <時刻> のフォルダを作り、ファイルのバイト列をそのまま写し、写しを読み直して SHA-256 を確かめ、目録 MANIFEST.json (元のパス・写しの場所・SHA-256) と、その自己ハッシュを書く。" <>
  "戻り値は <|\"Status\" -> \"Done\" | \"Partial\", \"Stamp\", \"Directory\", \"Files\", \"Bytes\", \"Failed\" -> {<|\"Path\", \"Reason\"|>..}, \"BitLockerProtection\"|> か Failure。" <>
  "SourceVaultNBEncInventory の戻り値を渡すと、候補のあるファイルだけを写す。SourceVaultNBEncRekey の試しの戻り値を渡すと、書き換えるファイル (WouldRekey) だけを写す。" <>
  "写す前に置き場の空きを確かめ、写すファイルの合計 (と余裕) に足りなければ断る (\"DestinationTooSmall\"、2026-12-12)。オプション: \"ProgressFunction\" (f[写した数, 全体の数])。" <>
  "多くのファイル (2 つのフォルダの全部など) は、SourceVaultNBEncBackupStart で別のカーネルに写させる。";
SourceVaultNBEncBackupStart::usage =
  "SourceVaultNBEncBackupStart[\"Destination\" -> フォルダ] は、$onWork・$offWork のすべての .nb (SourceVaultNBEncBackupStart[{フォルダか .nb..}, \"Destination\" -> フォルダ] は渡した場所の .nb) を、" <>
  "別のカーネル (素のカーネル、別のプロセス) で SourceVaultNBEncBackup に渡して写し始め、すぐに戻る (文書 16 の D11・11.34 節)。このカーネルは待たない。" <>
  "始める前に、置き場が BitLocker で守られて解錠されていること・写す場所と別のドライブであることを確かめる。空きが足りるかは、別のカーネルがファイルの大きさを数えてから確かめる。" <>
  "戻り値は <|\"Status\" -> \"Started\", \"JobId\", \"Destination\", \"Next\"|>。写している最中なら \"AlreadyRunning\"。オプション: \"DeadlineSeconds\" (既定 21600)。";
SourceVaultNBEncBackupStatus::usage =
  "SourceVaultNBEncBackupStatus[] は、SourceVaultNBEncBackupStart の回の様子を返す: \"None\"・\"Running\" (\"Done\"・\"Total\" = 写した冊数・全体)・" <>
  "\"Done\" (\"Result\" -> \"Done\" | \"Partial\"、\"Stamp\"・\"Files\"・\"Bytes\"・\"FailedCount\"・\"Failed\" (理由ごとの数)・\"Destination\")・\"Failed\" (\"Reason\")・\"Cancelled\"・\"Exited\"・\"Unknown\" と、次の手 \"Next\"。" <>
  "ノートブックのパスとセルの中身は返さない (写せなかったファイルのパスは、置き場の <Stamp>\\MANIFEST.json の Failed にある)。";
SourceVaultNBEncBackupCancel::usage =
  "SourceVaultNBEncBackupCancel[] は、写している最中の別のカーネルを止める (このカーネルが起こした回だけ)。写しかけのフォルダは目録が無いので、移行の確かめには使われない。";
SourceVaultNBEncMigrate::usage =
  "SourceVaultNBEncMigrate[一覧, \"Backup\" -> フォルダ] は、振り分けの一覧 (SourceVaultNBEncInventory の戻り値か、<|\"Path\", \"SHA256\", \"Cells\" -> {CellPath..}|> の一覧) のセルを、閉じたファイルの中で置物 (暗号化したセル) に替える (文書 16 の Inc7)。" <>
  "既定は試し (\"DryRun\" -> True): ファイルは変えず、ファイルごとに移せるか・バックアップの確かめに通るかを返す。" <>
  "本番 (\"DryRun\" -> False) は、所有者の FE で評価し、鍵の組 nbcell の準備ができていて、\"Backup\" の置き場が BitLocker で守られ (解錠済み)、" <>
  "ファイルの今の SHA-256 が、バックアップの目録と写しの両方と一致するファイルだけを書き換える (D11。この確かめを外す道は無い)。FE で開いているファイルは書き換えない。" <>
  "書いたあと置物を鍵なしで確かめ、合わなければバックアップの写しで戻す。移行の記録 (パス・ハッシュ・CellUUID) はバックアップの置き場の MIGRATED.jsonl に書く。" <>
  "\"Index\" -> Automatic (既定) は、鍵の組 nbindex の準備ができていれば、移したセルの索引の断片も書く。" <>
  "入力セル (D3) は、一覧の要素の \"InputCells\" -> {CellPath..} に挙げたもの (所有者が View で選んだもの) だけを、所有者の宣言 (PLOrigin Declared) として移す。" <>
  "\"Candidates\"・\"Cells\" に入力セルを入れても移さない (2026-12-12、文書 16 の 11.39 節)。" <>
  "同じ書き込みで、ノートの DockedCells に機密セルのバー (開くと「施錠中 [開く]」) を置く (2026-12-09、Inc3。ほかのドッキングしたセルは残す。戻り値の \"Bar\")。" <>
  "戻り値は数と、ファイルごとの結果 (セルの中身は入らない)。オプション: \"MaxFiles\"。";
SourceVaultNBEncVerifyMigration::usage =
  "SourceVaultNBEncVerifyMigration[{ファイル..}, \"Backup\" -> フォルダ] は、移行したファイルの置物をまとめて復号し (窓 1 回 + PIN + タッチ 1 回)、バックアップの写しの元のセルと比べる。" <>
  "戻り値は <|\"Status\" -> \"Verified\" | \"Problems\", \"Files\", \"Cells\" -> <|\"Match\", \"Mismatch\", ..|>, \"PerFile\"|> (数だけ。中身は返さない)。";
SourceVaultNBEncRestore::usage =
  "SourceVaultNBEncRestore[ファイル, \"Backup\" -> フォルダ] は、移行したファイルをバックアップの写し (移行の前の平文) で置き換えて戻す。" <>
  "移行のあとで変わっていないファイル (今の SHA-256 が移行の記録と一致する) だけを戻す。既定は試し (\"DryRun\" -> True)。FE で開いているファイルは戻さない。" <>
  "戻すと、機密セルは平文でファイルに戻る (同期フォルダにも上がる)。";
SourceVaultNBEncMigratedFiles::usage =
  "SourceVaultNBEncMigratedFiles[フォルダ] は、バックアップの置き場の移行の記録 (MIGRATED.jsonl) から、移したノートブックのパスの一覧 (重なりなし・並べたもの) を返す。" <>
  "Dropbox の版の履歴を消すファイルを知るのに使う (文書 16 の 11.34.3 節の 10 番)。記録の古い行 (2026-12-12 までの、日本語が二重に符号化された行) も読む。何も変えない。";
SourceVaultNBEncInventoryStart::usage =
  "SourceVaultNBEncInventoryStart[] は $onWork・$offWork の (SourceVaultNBEncInventoryStart[フォルダ] は渡した場所の) 振り分けの一覧を、別のカーネル (素のカーネル、別のプロセス) で作り始めて、すぐに戻る (文書 16 の Inc7)。" <>
  "このカーネルは待たない。進み・結果は手元の置き場 (LocalState、Dropbox の外) に書く。セルの中身は書かない。" <>
  "戻り値は <|\"Status\" -> \"Started\", \"JobId\", \"Next\"|>。作っている最中なら \"AlreadyRunning\"。別のカーネルを起こせないときは Failure (ライセンスの席が足りない可能性と、孤児のカーネルを止めてからやり直すことを返す)。" <>
  "オプション: \"MaxFiles\"、\"DeadlineSeconds\" (既定 10800。超えたら ProcessSupervisor が止める)。";
SourceVaultNBEncInventoryStatus::usage =
  "SourceVaultNBEncInventoryStatus[] は、いちばん新しい振り分けの一覧の様子を返す: \"Status\" -> \"Running\" (\"Done\"・\"Total\" = 読んだ冊数・全体)・\"Done\" (\"Totals\")・\"Failed\"・\"Exited\" (結果を残さずに終わった)・\"Cancelled\"・\"Unknown\"・\"None\"、と次の手 \"Next\"。" <>
  "SourceVaultNBEncInventoryStatus[JobId] はその回。パスとセルの中身は返さない。";
SourceVaultNBEncInventoryCancel::usage =
  "SourceVaultNBEncInventoryCancel[] は、作っている最中の振り分けの一覧 (別のカーネル) を止める。SourceVaultNBEncInventoryCancel[JobId] はその回。";
SourceVaultNBEncInventoryLoad::usage =
  "SourceVaultNBEncInventoryLoad[] は、いちばん新しい、できあがった振り分けの一覧を読み、SourceVaultNBEncInventory と同じ形 (と \"JobId\"・\"StartedAt\"・\"Roots\") で返す。SourceVaultNBEncInventoryLoad[JobId] はその回。";
SourceVaultNBEncInventoryView::usage =
  "SourceVaultNBEncInventoryView[] は、振り分けの一覧の View を出す (文書 16 の Inc7)。一覧がまだ無い・作っている最中なら、作り始めるボタンと進みを出す。" <>
  "できあがった一覧では、移すノートブックとセルにチェックを付けて選ぶ (既定は何も選ばない。選ぶだけでは何も変わらない)。" <>
  "印のある入力セル (D3) は ▸ セル の下に別に並び、ファイルのチェックやまとめての選択では選ばれない。チェックしたものだけを所有者の宣言として移す (2026-12-12)。" <>
  "[選んだものを保存して、次の式を出す] で選択を保存し、その下にバックアップ (SourceVaultNBEncBackup) と移行の試し (SourceVaultNBEncMigrate) の式のセルを置く。" <>
  "SourceVaultNBEncInventoryView[一覧] は、SourceVaultNBEncInventory・SourceVaultNBEncInventoryLoad の戻り値を出す。SourceVaultNBEncInventoryView[JobId] はその回。";
SourceVaultNBEncInventorySelection::usage =
  "SourceVaultNBEncInventorySelection[\"JobId\"] は、振り分けの View で保存した選択を、SourceVaultNBEncBackup・SourceVaultNBEncMigrate・SourceVaultNBEncVerifyMigration に渡せる一覧の形" <>
  " (<|\"Status\" -> \"OK\", \"Files\" -> {<|\"Path\", \"SHA256\", \"Candidates\" -> {<|\"CellPath\"|>..}, \"InputCells\" -> {CellPath..} (選んだ入力セルがあるとき)|>..}, \"Totals\"|>) で返す。View の [選んだものを保存して、次の式を出す] が置く式から使う。";
SourceVaultNBEncDoctorScan::usage =
  "SourceVaultNBEncDoctorScan[] は $onWork・$offWork の、SourceVaultNBEncDoctorScan[フォルダか .nb のパス (か、その一覧)] は渡した場所の閉じた .nb を評価せずに読み、Doctor の検出をする (文書 16 の 11.13 節)。何も変えない。" <>
  "数えるのは、段 1 の平文セル (出どころが Declared か Derived で PL 0.95 以上なのに置物でないセル。Input・構造を担うセルは除く)・確かめに通らない置物 (SourceVaultNBEncVerifyCell が Invalid)・保留の置物と、" <>
  "lint として、機密の印 (PL 0.5 超) の付いた構造を担うセル (先頭のメタデータ・見出し・todo・ヘッダ。暗号化しないセル。段 1 の宣言は \"Tier1\"、ほかは \"Marked\")。" <>
  "前の結果 (手元の cache.json) を、大きさと更新時刻が同じファイルに使い回し、変わったファイルだけ読む。印の名前 (plOrigin・NBEnc・confidential・privacyLevel) の無いファイルは式にしない。" <>
  "渡した場所の外のファイルの前の結果は残す (1 冊だけ調べ直しても全体の結果を消さない)。" <>
  "結果を手元 (LocalState、Dropbox の外) の cache.json と summary.json に書き、<|\"Status\" -> \"OK\", \"Complete\", \"Totals\", \"Files\" -> {<|\"Path\", \"Tier1Plain\", \"Invalid\", \"Pending\", \"Structural\", \"Skipped\", \"Stale\"|>..}|> を返す (見つけたことのあるファイルだけ。セルの中身は返さない)。" <>
  "長いので、ふだんは SourceVaultNBEncDoctorScanStart[] で別のカーネルに走らせる。オプション: \"BudgetSeconds\" (超えたら残りを次の回へ)、\"MaxParseBytes\" (既定 3 億バイト。超えるファイルは式にしない)、\"Directory\"。";
SourceVaultNBEncDoctorScanStart::usage =
  "SourceVaultNBEncDoctorScanStart[] は SourceVaultNBEncDoctorScan を別のカーネル (素のカーネル、別のプロセス) で走らせ始めて、すぐに戻る。このカーネルは待たない。" <>
  "戻り値は <|\"Status\" -> \"Started\" | \"AlreadyRunning\", \"JobId\", \"Next\"|>。別のカーネルを起こせないときは Failure (ライセンスの席が足りない可能性と、孤児のカーネルを止めてからやり直すことを返す)。" <>
  "最初の 1 回は所有者がこれで始める。そのあとは SystemDoctor の検査 \"NBEnc\" も、結果が 1 日より古ければ FE につながったカーネルから、席が 2 つ以上空いているときに限り、これを 1 回起こす ($SourceVaultNBEncDoctorAutoScan)。";
SourceVaultNBEncDoctorStatus::usage =
  "SourceVaultNBEncDoctorStatus[] は Doctor の検出の結果を数だけで返す: \"Health\" (\"OK\" | \"Degraded\")、\"ReasonCode\" (NBEncPlaintextTier1・NBEncInvalidPlaceholder・NBEncPendingLeft・NBEncStructuralTier1・NBEncDoctorScanFailed・NBEncDoctorStale・NBEncStructuralMarked・NBEncNotScanned など)、" <>
  "\"Message\"、段 1 の平文セル・確かめに通らない置物・残った保留の置物・機密の印の付いた構造を担うセルの数、調べた時刻、別のカーネルの様子 \"Job\"、次の手 \"Remediation\"。パスとセルの中身は返さない (SystemDoctor の検査 \"NBEnc\" と同じ判定)。";
SourceVaultNBEncDoctorReport::usage =
  "SourceVaultNBEncDoctorReport[] は、最後に調べた結果のうち、見つけたことのあるファイルの一覧 (ノートブックのパスとセルの位置 CellPath、置物の確かめの理由のコード、保留の置物の CellUUID、" <>
  "機密の印の付いた構造を担うセルの役割 Role・PL・出どころ・Level) と、種類ごとの次の手を返す。" <>
  "調べ直さない (手元の cache.json を読むだけ)。セルの中身は返さない。";
SourceVaultNBEncRekey::usage =
  "SourceVaultNBEncRekey[フォルダか .nb のパス (か、その一覧)] は、鍵の組 nbcell の鍵を新しい版に替えたあと、古い版で暗号化した置物 (暗号化したセル) を、閉じたファイルの中で今の版で暗号化し直す (文書 16 の 11.4.4 節・Inc7)。" <>
  "SourceVaultNBEncRekey[] は、Doctor の走査の結果 (SourceVaultNBEncDoctorScanStart) で古い版の置物があったファイルを回す。" <>
  "変えるのは置物の暗号文・そのハッシュ・鍵の版と指紋・表示の手がかりだけで、中身・CellUUID・PL・出どころ・スキーマ・説明・編集の時刻・セルのほかのオプションは変えない。" <>
  "既定は試し (\"DryRun\" -> True): キーに触れず、ファイルごとに古い版の置物の数と版ごとの数を返す。" <>
  "本番 (\"DryRun\" -> False) は所有者の FE で評価し、\"Backup\" -> BitLocker で守られた置き場 (SourceVaultNBEncBackup の \"Destination\") が要る (文書 16 の D11。移行と同じ関所)。" <>
  "置き場に今のバイト列と同じ写しのあるファイルだけを書き換える (試しの結果を SourceVaultNBEncBackup[結果, \"Destination\" -> 置き場] に渡すと、書き換えるファイルだけを写す)。" <>
  "選んだ冊の古い版の置物をまとめて復号し (用途 nbcell-edit で窓 1 回 + PIN + タッチ 1 回)、今の版の公開鍵で暗号化し直す。" <>
  "FE で開いているファイル・読んだあとで変わったファイルは書き換えない。書いたあと鍵なしで確かめ、合わなければバックアップの写しで戻す。" <>
  "\"Index\" -> Automatic (既定) は、鍵の組 nbindex の準備ができていれば、暗号化し直したセルの索引の断片も書き、索引 I0 を読み直す。" <>
  "1 回に回す数は \"MaxFiles\" と \"MaxCells\" (既定 2000) で決め、残りは \"Deferred\" に数える (もう一度評価すると続きを回す)。" <>
  "古い版の鍵を外すのは、この関数の役目ではない (暗号化し直し、索引も書き直したあとで SourceVaultNBEncPurgeOldKeys を使う)。" <>
  "戻り値は <|\"Status\" -> \"DryRun\" | \"Done\" | \"NothingToDo\", \"KeyVersion\" (今の版), \"Totals\", \"Cells\", \"Deferred\", \"PerFile\" -> {<|\"Path\", \"Result\", \"Cells\", \"Versions\", \"Backup\"|>..}, \"Backup\", \"Index\", \"Next\"|>。セルの中身は返さない。";
SourceVaultNBEncPurgeOldKeys::usage =
  "SourceVaultNBEncPurgeOldKeys[opts] は、鍵の組 nbcell (ノートブックのセル) と nbindex (その索引) の退役した版の鍵を、その版で書いた暗号文がどこにも残っていないと数えてから外す (文書 16 の 11.17 節・Inc7。取り消せない)。" <>
  "nbcell は、$onWork・$offWork のすべての .nb を Doctor の走査の結果 (SourceVaultNBEncDoctorScanStart) と照らす: 走査のあとで大きさも更新時刻も変わっていない・読めた・置物の版を数えてあるファイルだけで数え、" <>
  "1 冊でも照らせない (走査が古い・読めなかった)、確かめに通らない置物や読めない印がある、ときは外さない (直すのに古い版の鍵が要りうるため)。" <>
  "nbindex は、索引の断片と区画のファイルを見出しの版ごとに数える (読めないファイル・名前の合わないファイルがあれば外さない)。" <>
  "既定は試し (\"DryRun\" -> True): キーに触れず、版ごとに「外せる (WouldPurge)」か、外せない理由 (InUse・ScanNotCurrent など) と数を返す。" <>
  "nbcell の版を外す本番には \"Backup\" -> BitLocker で守られた置き場 (SourceVaultNBEncBackup の \"Destination\") が要り、置物のあるすべての .nb に、今のファイルと同じ写しがあること (外すと、暗号化し直す前に取った写しの古い版の置物は読めなくなるため。文書 16 の D11 の趣旨)。" <>
  "試しに \"Backup\" -> 置き場 を付けると、写しの要るファイルを \"NeedBackup\" に返す (SourceVaultNBEncBackup[結果[\"NeedBackup\"], \"Destination\" -> 置き場] で写す)。" <>
  "本番 (\"DryRun\" -> False) は所有者の FE で評価し、SourceVaultAtRestPurgeRetiredKeys に数えた結果を渡して外す (確認の窓に、数えた範囲と、外すと読めなくなる写しを出す。PIN + タッチ 1 回)。" <>
  "\"Groups\" -> {\"nbcell\"} などで組を絞れる。もう 1 台の機では、台帳の同期を待ってから SourceVaultAtRestPurgeRetiredKeys[\"DryRun\" -> False] を評価する (その機に残る鍵を外す。タッチは要らない)。" <>
  "戻り値は <|\"Status\" -> \"DryRun\" | \"Purged\" | \"NothingToDo\", \"Versions\" -> {<|\"KeyGroup\", \"KeyVersion\", \"Uses\", \"Result\"|>..}, \"Evidence\" (組ごとの数), \"Backup\", \"NeedBackup\" (パス), \"Next\"|>。セルの中身は返さない。";
$SourceVaultNBEncDoctorAutoScan::usage =
  "$SourceVaultNBEncDoctorAutoScan (既定 True) が True なら、SystemDoctor の検査 \"NBEnc\" が、結果が 1 日より古いときに FE につながったカーネルから SourceVaultNBEncDoctorScanStart を 1 回起こす" <>
  " (ライセンスの席が 2 つ以上空いているときだけ。起こしたら 6 時間は起こさない)。まだ 1 度も調べていない (結果が無い) ときは起こさない (最初の走査は所有者が始める)。False なら起こさない (結果を読むだけ)。";

Begin["`NBEncPrivate`"];

$iNBEGroup = "nbcell";
(* 2026-12-12 (文書 16 の 11.40 節): 段 2 のセル (OS の鍵、共通鍵の版)。置物の形は同じで、"KeyGroup" と論理パスの頭だけが違う。
   PL 0.95 以上は nbcell、それ未満は nbcell2。保留の置物・評価の出力の置き換え・新しい機密セル・暗号化し直し・古い版を外すことは段 1 (nbcell) だけ *)
$iNBEGroup2 = "nbcell2";
$iNBEGroups = {$iNBEGroup, $iNBEGroup2};
iNBEGroupForPL[pl_?NumericQ] := If[N[pl] >= 0.95, $iNBEGroup, $iNBEGroup2];
(* 置物の論理パス (暗号文の見出しに入る)。鍵の組は置物に書いた値 (確かめで、見出しの組と合うことを見る) *)
iNBELogicalPath[group_String, uuid_String] := group <> "/" <> uuid;
(* 段: 式は atrest の SourceVaultAtRestTier の 1 か所だけに置く (2026-12-29。前はここだけ 10^-9 の許容差があり、ファイルと食い違った)。
   PL 0.95 以上は段 1、PL が保管先の AccessLevel 以下は段 3、ほかは段 2。端数は丸めない *)
iNBETier[pl_?NumericQ, al_?NumericQ] := SourceVaultAtRestTier[pl, al];
$iNBESchemaVersion = 1;
$iNBETemplateTag = "SourceVaultEncryptedCell";
$iNBECellTag = "SourceVaultEncrypted";
$iNBEPendingCellTag = "SourceVaultPending";
$iNBEMediaType = "application/vnd.wolfram.wxf";
If[! IntegerQ[$SourceVaultNBEncMaxBytes], $SourceVaultNBEncMaxBytes = 5000000];
If[! IntegerQ[$SourceVaultNBEncEpoch], $SourceVaultNBEncEpoch = 0];

iNBEFail[tag_String, msg_String, extra_Association : <||>] := Failure[tag, Join[<|"MessageTemplate" -> msg|>, extra]];

(* ------------------------------------------------------------
   Cell 式の読み方 (FE に依らない)
   ------------------------------------------------------------ *)
(* TaggingRules は連想でも規則の一覧でも来る (FE を通ると形が変わることがある) *)
iNBEAssoc[x_Association] := x;
iNBEAssoc[x : {(_Rule | _RuleDelayed) ...}] := Association[x];
iNBEAssoc[_] := <||>;

iNBECellOpt[c_Cell, name_, default_] := FirstCase[List @@ c, Rule[name, v_] :> v, default];

iNBERaw[c_Cell] := iNBEAssoc[Lookup[iNBEAssoc[Lookup[iNBEAssoc[iNBECellOpt[c, TaggingRules, <||>]], "SourceVault", <||>]], "NBEnc", <||>]];
iNBERaw[_] := <||>;
iNBEClaudeTags[c_Cell] := iNBEAssoc[Lookup[iNBEAssoc[iNBECellOpt[c, TaggingRules, <||>]], "claudecode", <||>]];

iNBEUUIDQ[s_String] := StringMatchQ[s, RegularExpression["[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"]];
iNBEUUIDQ[_] := False;

iNBEPlaceholderRawQ[e_Association] := IntegerQ[Lookup[e, "SchemaVersion", None]] && StringQ[Lookup[e, "CellUUID", None]] && StringQ[Lookup[e, "Payload", None]];
iNBEPlaceholderRawQ[_] := False;

SourceVaultNBEncPlaceholderQ[c_Cell] := iNBEPlaceholderRawQ[iNBERaw[c]];
SourceVaultNBEncPlaceholderQ[___] := False;

(* 保留の置物 (D9): "State" -> "Pending" で、暗号文を持たない。暗号文を持つものは、State に何が書いてあっても普通の置物として扱う *)
iNBEPendingRawQ[e_Association] := IntegerQ[Lookup[e, "SchemaVersion", None]] && StringQ[Lookup[e, "CellUUID", None]] &&
  Lookup[e, "State", None] === "Pending" && ! StringQ[Lookup[e, "Payload", None]];
iNBEPendingRawQ[_] := False;

SourceVaultNBEncPendingQ[c_Cell] := iNBEPendingRawQ[iNBERaw[c]];
SourceVaultNBEncPendingQ[___] := False;

(* 置物・保留の置物を中に含むか (セルのグループ・行内のセル) *)
iNBEContainsPlaceholderQ[c_Cell] := ! FreeQ[c, x_Cell /; (SourceVaultNBEncPlaceholderQ[x] || SourceVaultNBEncPendingQ[x]), {1, Infinity}];

(* 保留の理由: Failure の種類の名前だけを残す (文は中身に触れうるので残さない) *)
iNBEReasonTagQ[s_String] := StringMatchQ[s, RegularExpression["[A-Za-z][A-Za-z0-9]{0,63}"]];
iNBEReasonTagQ[_] := False;
iNBEReasonTag[f_Failure] := With[{t = First[f]}, If[iNBEReasonTagQ[t], t, "Other"]];
iNBEReasonTag[s_String] := If[iNBEReasonTagQ[s], s, $Failed];
iNBEReasonTag[_] := $Failed;

iNBECellStyle[Cell[_, s_String, ___]] := s;
iNBECellStyle[Cell[CellGroupData[{first_Cell, ___}, ___], ___]] := iNBECellStyle[first];
iNBECellStyle[_] := "Text";

(* 見出しのセルは構造を担う (要約・todo・今日の予定の取り込みが読む)。暗号化しない (5.1 節) *)
$iNBEHeadingStyles = {"Title", "Subtitle", "Subsubtitle", "Chapter", "Subchapter", "Section", "Subsection", "Subsubsection",
  "Subsubsubsection", "Subsubsubsubsection"};
iNBEHeadingStyles[] := With[{f = Symbol[Identity["NBAccess`NBStructuralHeadingStyles"]]},
  With[{l = If[Length[DownValues[f]] > 0, Quiet @ Check[f[], $Failed], $Failed]}, If[MatchQ[l, {__String}], l, $iNBEHeadingStyles]]];

(* 揮発する項目を外す (どの深さの Cell からも)。同じ中身なら同じバイト列になるようにする *)
iNBECanonicalCell[c_Cell] := c //. Cell[a___, (Rule | RuleDelayed)[CellChangeTimes | ExpressionUUID | CellLabel, _], b___] :> Cell[a, b];
iNBECanonicalBytes[c_Cell] := Quiet @ Check[BinarySerialize[iNBECanonicalCell[c]], $Failed];

(* ------------------------------------------------------------
   編集の時刻 (CellChangeTimes) の引き継ぎ (2026-12-05 所有者の決定。文書 16 の 9.4 節)
   置物に替えたセルも、ほかの平文のセルと同じように編集の時刻を数えられるようにする (置物だけ例外にしない)。
   - 時刻は、置物セルの CellChangeTimes (平文のオプション) に持つ。暗号文には入れない (入れると、鍵なしで読めず、同じ中身で暗号文が変わる)。
   - MAC の外にあるので、書き換えは防がない (ほかの平文のセルの CellChangeTimes と同じ扱い)。
   - FE は、カーネルからの書き込み (NotebookWrite・SetOptions) では CellChangeTimes を足さない (隠れた FE で測った)。
     置物に時刻を持たせるのは、ここ (置物を作るとき) だけ。
   形は FE と同じ: 時刻 (AbsoluteTime の数) か {始まり, 終わり} の組の一覧。形の合わない項目は捨てる
   ------------------------------------------------------------ *)
iNBETimeNumQ[t_] := MatchQ[t, _Real | _Integer | _Rational] && t >= 0;
iNBETimeItemQ[{a_, b_}] := iNBETimeNumQ[a] && iNBETimeNumQ[b];
iNBETimeItemQ[t_] := iNBETimeNumQ[t];
iNBETimeStart[{a_, _}] := a;
iNBETimeStart[t_] := t;
iNBETimeEnd[{_, b_}] := b;
iNBETimeEnd[t_] := t;
iNBETimesClean[l_List] := Select[l, iNBETimeItemQ];
iNBETimesClean[_] := {};
(* 重なりは除き、始まりの順に並べる *)
iNBETimesMerge[ls___List] := SortBy[DeleteDuplicates[Join @@ (iNBETimesClean /@ {ls})], {iNBETimeStart[#], iNBETimeEnd[#]} &];
iNBETimesLatest[l_List] := If[l === {}, -Infinity, Max[iNBETimeEnd /@ l]];
(* セルの持つ時刻。グループは、中のセルの時刻を合わせる (置物は 1 つのセルになるので) *)
iNBECellTimes[c_Cell] := iNBETimesMerge @@ Cases[c, Cell[___, (Rule | RuleDelayed)[CellChangeTimes, t_List], ___] :> t, {0, Infinity}];
iNBECellTimes[_] := {};
(* 置物セル (外側) の持つ時刻 *)
iNBEShellTimes[c_Cell] := iNBETimesClean[iNBECellOpt[c, CellChangeTimes, {}]];
iNBEShellTimes[_] := {};
iNBEWithTimes[c_Cell, {}] := c;
iNBEWithTimes[c_Cell, t_List] := Append[DeleteCases[c, (Rule | RuleDelayed)[CellChangeTimes, _]], CellChangeTimes -> t];
(* 復号した Cell に、置物セルが持っていた時刻を戻す。グループには戻さない (中のセルごとの時刻は残っていない) *)
iNBERestoreTimes[c_Cell, ph_Cell] := If[MatchQ[First[c, None], _CellGroupData], c, iNBEWithTimes[c, iNBEShellTimes[ph]]];
iNBERestoreTimes[x_, _] := x;

iNBENowUTC[] := DateString[Now, "ISODateTime", TimeZone -> 0] <> "Z";
iNBEPLText[pl_?NumericQ] := ToString[NumberForm[N[pl], {4, 2}, NumberPadding -> {"", "0"}]];
iNBEPLText[_] := "?";

(* ------------------------------------------------------------
   スキーマ (5.2.1 節): 平文で残す形の情報。中身 (値・文) は入れない
   ------------------------------------------------------------ *)
iNBECleanName[s_String] := StringTake[StringReplace[s, RegularExpression["[\\x00-\\x1f\\x7f]"] -> " "], UpTo[40]];

(* どの行にも現れる文字列のキー (最初の行の順)。30 を超える・1 つも無いときは出さない *)
iNBECommonColumns[rows : {__Association}] := Module[{ks = Select[Keys[First[rows]], StringQ]},
  ks = Select[ks, Function[k, AllTrue[Rest[rows], KeyExistsQ[#, k] &]]];
  If[1 <= Length[ks] <= 30, iNBECleanName /@ ks, None]];
iNBECommonColumns[_] := None;

iNBEWithColumns[a_Association, rows_] := With[{cols = iNBECommonColumns[rows]}, If[ListQ[cols], Append[a, "Columns" -> cols], a]];
iNBERowDims[rows_List] := If[Equal @@ (Length /@ rows), {Length[rows], Length[First[rows]]}, {Length[rows]}];

iNBESystemHeadName[h_Symbol] := If[Context[h] === "System`", SymbolName[Unevaluated[h]], "Expression"];
iNBESystemHeadName[_] := "Expression";

iNBESchemaOfValue[v_] := Which[
  Head[Unevaluated[v]] === Dataset,
    With[{n = Quiet @ Check[Normal[v], $Failed]},
      If[n === $Failed || Head[n] === Dataset, <|"Kind" -> "Dataset"|>, Append[iNBESchemaOfValue[n], "Kind" -> "Dataset"]]],
  ListQ[v] && v =!= {} && AllTrue[v, AssociationQ], iNBEWithColumns[<|"Kind" -> "List", "Dimensions" -> iNBERowDims[v]|>, v],
  ListQ[v] && v =!= {} && AllTrue[v, ListQ], <|"Kind" -> "List", "Dimensions" -> iNBERowDims[v]|>,
  ListQ[v], <|"Kind" -> "List", "Dimensions" -> {Length[v]}|>,
  (* 外の連想のキーは氏名や学籍番号でありうるので出さない。内側の行のキー (列名) だけ *)
  AssociationQ[v] && Length[v] > 0 && AllTrue[Values[v], AssociationQ],
    iNBEWithColumns[<|"Kind" -> "Association", "Dimensions" -> iNBERowDims[Values[v]]|>, Values[v]],
  AssociationQ[v], <|"Kind" -> "Association", "Dimensions" -> {Length[v]}|>,
  StringQ[v], <|"Kind" -> "String"|>,
  NumberQ[v], <|"Kind" -> "Number"|>,
  True, <|"Kind" -> iNBESystemHeadName[Head[v]]|>];

(* 箱から戻した式は評価しない。データの構成子だけでできているときに限って値に戻す *)
$iNBEInertNames = {"System`HoldComplete", "System`List", "System`Association", "System`Rule", "System`True", "System`False", "System`None",
  "System`Null", "System`Missing", "System`Rational", "System`Complex", "System`Times", "System`Plus", "System`Minus"};
iNBEHeldSymbols[h_HoldComplete] := DeleteDuplicates @ Cases[h, s_Symbol :> (Context[s] <> SymbolName[Unevaluated[s]]), {0, Infinity}, Heads -> True];
iNBEInertQ[h_HoldComplete] := SubsetQ[$iNBEInertNames, iNBEHeldSymbols[h]];

iNBEHeldKind[h_HoldComplete] := Replace[h, {
  HoldComplete[(f_Symbol)[___]] :> If[Context[f] === "System`", SymbolName[Unevaluated[f]], "Expression"],
  HoldComplete[_String] -> "String",
  HoldComplete[_Integer | _Real | _Rational | _Complex] -> "Number",
  _ -> "Expression"}];

iNBESchemaOfHeld[h : HoldComplete[_]] := Which[
  MatchQ[h, HoldComplete[Dataset[_, ___]]],
    With[{inner = Replace[h, HoldComplete[Dataset[d_, ___]] :> HoldComplete[d]]},
      If[iNBEInertQ[inner], Append[iNBESchemaOfValue[ReleaseHold[inner]], "Kind" -> "Dataset"], <|"Kind" -> "Dataset"|>]],
  iNBEInertQ[h], iNBESchemaOfValue[ReleaseHold[h]],
  True, <|"Kind" -> iNBEHeldKind[h]|>];
iNBESchemaOfHeld[_] := <|"Kind" -> "Expression"|>;

iNBEBoxKind[b_] := Switch[Head[b], GraphicsBox, "Graphics", Graphics3DBox, "Graphics3D", _, "Boxes"];
iNBEBoxLines[b_] := DeleteCases[Flatten[{b}], s_String /; StringMatchQ[s, Whitespace | ""]];
iNBEMakeExpression[b_] := Quiet @ Check[TimeConstrained[MakeExpression[b, StandardForm], 10, $Failed], $Failed];

iNBESchemaOfBoxes[b_] := With[{lines = iNBEBoxLines[b]},
  If[Length[lines] =!= 1, <|"Kind" -> "Boxes"|>,
    With[{h = iNBEMakeExpression[First[lines]]},
      If[MatchQ[h, HoldComplete[_]] && ! MatchQ[h, HoldComplete[$Failed | _ErrorBox]], iNBESchemaOfHeld[h], <|"Kind" -> iNBEBoxKind[First[lines]]|>]]]];

(* Input セルが代入する記号の名前 (一番外の文だけ。関数の定義は関数の名前) *)
iNBEHeldParts[h_Hold] := Cases[h, x_ :> HoldComplete[x], {1}];
iNBELhsNames[HoldComplete[s_Symbol]] := {SymbolName[Unevaluated[s]]};
iNBELhsNames[HoldComplete[(s_Symbol)[___]]] := {SymbolName[Unevaluated[s]]};
iNBELhsNames[HoldComplete[{xs___}]] := Join @@ (iNBELhsNames /@ iNBEHeldParts[Hold[xs]]);
iNBELhsNames[HoldComplete[Condition[l_, _]]] := iNBELhsNames[HoldComplete[l]];
iNBELhsNames[_] := {};
iNBEAssigned[HoldComplete[CompoundExpression[es___]]] := Join @@ (iNBEAssigned /@ iNBEHeldParts[Hold[es]]);
iNBEAssigned[HoldComplete[(Set | SetDelayed)[lhs_, _]]] := iNBELhsNames[HoldComplete[lhs]];
iNBEAssigned[_] := {};
iNBEInputSymbols[b_] := Module[{hs = iNBEMakeExpression /@ iNBEBoxLines[b]},
  Take[DeleteDuplicates[iNBECleanName /@ (Join @@ (iNBEAssigned /@ Cases[hs, HoldComplete[_]]))], UpTo[20]]];

(* 入力のスタイル (置物を評価できる形にする・移行の対象から外す・評価の中身を読む)。2026-12-09 に 1 か所にまとめた
   (以前は移行の節にも {"Input", "Code", "InputOnly"} の定義があり、読み込みの後のほうが効いていた) *)
$iNBEInputStyles = {"Input", "Code", "InputOnly"};

iNBESchemaCore[c_Cell, value_] := Module[{style = iNBECellStyle[c], content = First[c, None]},
  Which[
    MatchQ[content, _CellGroupData], <|"Kind" -> "CellGroup", "Dimensions" -> {Count[content, _Cell, Infinity]}|>,
    MemberQ[$iNBEInputStyles, style] && MatchQ[content, BoxData[_]],
      With[{syms = iNBEInputSymbols[First[content]]}, If[syms === {}, <|"Kind" -> "Input"|>, <|"Kind" -> "Input", "Symbols" -> syms|>]],
    MemberQ[$iNBEInputStyles, style], <|"Kind" -> "Input"|>,
    MatchQ[value, HoldComplete[_]], iNBESchemaOfHeld[value],
    value =!= None, iNBESchemaOfValue[value],
    MatchQ[content, BoxData[_]], iNBESchemaOfBoxes[First[content]],
    True, <|"Kind" -> "Text"|>]];

iNBESchemaChecked[c_Cell, value_, bytes_] := Module[{s = Quiet @ Check[iNBESchemaCore[c, value], $Failed]},
  If[! AssociationQ[s] || ! StringQ[Lookup[s, "Kind", None]], s = <|"Kind" -> "Expression"|>];
  Append[s, "ByteCount" -> If[ByteArrayQ[bytes], Length[bytes], 0]]];

SourceVaultNBEncSchema[c_Cell, value_ : None] := iNBESchemaChecked[c, value, iNBECanonicalBytes[c]];
SourceVaultNBEncSchema[___] := iNBEFail["BadArguments", "SourceVaultNBEncSchema[cell] か SourceVaultNBEncSchema[cell, 値] の形で渡してください。"];

(* ------------------------------------------------------------
   置物の情報 (鍵なし)
   ------------------------------------------------------------ *)
iNBESchemaField[x_] := With[{a = iNBEAssoc[x]}, If[a === <||>, None, a]];

iNBEInfo[e_Association] := Module[{p = Lookup[e, "Payload", ""]},
  Join[
    Association[# -> Lookup[e, #, Missing["NotInPlaceholder"]] & /@ {"SchemaVersion", "CellUUID", "KeyGroup", "KeyVersion", "KeyFingerprint",
      "PrivacyLevel", "PLOrigin", "OriginalStyle"}],
    <|"Schema" -> iNBESchemaField[Lookup[e, "Schema", None]], "Label" -> Replace[Lookup[e, "Label", None], Except[_String] -> None]|>,
    Association[# -> Lookup[e, #, Missing["NotInPlaceholder"]] & /@ {"CreatedAt", "ModifiedAt", "PayloadDigest"}],
    <|"PayloadBytes" -> If[StringQ[p], Quotient[3 StringLength[p], 4], 0]|>]];

(* 保留の置物: 鍵の版・暗号文のハッシュは無い (Missing)。暗号文の大きさは 0 *)
iNBEPendingInfo[e_Association] := Join[iNBEInfo[e],
  <|"State" -> "Pending", "PendingReason" -> Lookup[e, "PendingReason", Missing["NotInPlaceholder"]]|>];

SourceVaultNBEncCellInfo[c_Cell] := With[{e = iNBERaw[c]},
  Which[
    iNBEPlaceholderRawQ[e], iNBEInfo[e],
    iNBEPendingRawQ[e], iNBEPendingInfo[e],
    True, iNBEFail["NotEncryptedCell", "置物セル (暗号化したセル) ではありません。"]]];
SourceVaultNBEncCellInfo[___] := iNBEFail["BadArguments", "SourceVaultNBEncCellInfo[cell] の形で渡してください。"];

(* ------------------------------------------------------------
   置物を作る
   ------------------------------------------------------------ *)
(* 箱: 静的な見出し (#2) は Dynamic の外。SourceVault を読み込んでいない環境でも、何のセルかは読める (5.4 節)。
   #3 は表示のための手がかり (Inc3): 暗号文のハッシュの先頭 16 桁か、保留の置物なら "Pending:<理由の名前>"。
   表示の関数は CellUUID しか受け取れない (割り込みの評価から FE を読まない) ので、同じ CellUUID で中身の違う置物
   (ファイルの写しを片方だけ編集したもの) と、保留の置物を、この手がかりで見分ける。
   置物かどうか・中身は TaggingRules で決まり、この手がかりが決めるのは「何を表示するか」だけ。
   暗号化した置物の見出しは、錠のアイコン + "PL 0.98" (2026-12-12、所有者の「暗号化セルの文字をアイコンに」。11.35 節)。
   アイコンは Mathematica の EncryptedObject にならった 8×8・4 色の点の絵で、手がかり (暗号文のハッシュの先頭) から作る
   (平文・鍵からは作らない。手がかりはもともと箱にある)。静的な箱なので SourceVault の無い環境でも描け、
   ポインタを載せると「暗号化セル」と出る。保留の置物 (暗号文が無い) は、文字の見出しのまま *)
(* EncryptedObject のアイコンの 4 色 (Wolfram 15.0.1 の ToBoxes[EncryptedObject] の RasterBox から読んだ値を 0〜255 にしたもの) *)
$iNBEIconPalette = {{112, 128, 158}, {151, 227, 234}, {128, 128, 128}, {168, 168, 168}};
(* 1 行の見出しに合わせた高さ (ポイント。ノートの拡大率には従う)。EncryptedObject の要約は字の高さの 3.5 倍の Dynamic だが、
   隠れた FE で描くと Dynamic の大きさは計算されなかった (FE だけでは決まらず、置物ごとにカーネルへ尋ねることになる) ので、決まった値にする *)
$iNBEIconHeight = 17;
iNBEIconRaster[hint_String] := Module[{b = Take[Normal[Hash["SourceVaultEncryptedCell:" <> hint, "SHA256", "ByteArray"]], 16]},
  Partition[$iNBEIconPalette[[1 + Flatten[IntegerDigits[#, 4, 4] & /@ b]]], 8]];
(* GraphicsBox・DynamicBox は引数を評価しない (HoldAll)。点の絵と高さは With で値を差し込む (カーネルにも SourceVault にも頼らない) *)
iNBEIconBoxes[hint_String] := With[{r = iNBEIconRaster[hint], h = $iNBEIconHeight},
  TooltipBox[
    GraphicsBox[RasterBox[r, {{0, 0}, {8, 8}}, {0, 255}],
      ImageSize -> {Automatic, h}, BaselinePosition -> Scaled[0.2],
      PlotRangePadding -> None, ImagePadding -> None, Frame -> None, Axes -> False],
    "暗号化セル"]];
iNBEIconQ[hint_String] := StringMatchQ[hint, RegularExpression["[0-9a-f]{16}"]];
iNBEIconQ[_] := False;
(* 見出しの頭: 暗号化した置物はアイコン、保留の置物と古い手がかりは何も足さない *)
iNBELabelHead[hint_String] := If[iNBEIconQ[hint], {iNBEIconBoxes[hint], " "}, {}];
(* 表示の関数: 見出しの頭 + #2 (静的な見出し) + 表示の関数の Dynamic を、カーネルの側で 1 つの RowBox のリストに組んでから
   関数の本体に差し込む (本体は評価されないので、Join などを本体に残すと FE で描けない) *)
iNBEDisplayFunction[hint_String] := With[{items = Join[iNBELabelHead[hint], {Slot[2], "  ",
    DynamicBox[ToBoxes[SourceVault`SourceVaultNBEncDisplay[#1, #3], StandardForm], TrackedSymbols :> {SourceVault`$SourceVaultNBEncEpoch}]}]},
  FrameBox[RowBox[items]] &];
iNBEPlaceholderBoxes[uuid_String, label_String, hint_String] :=
  TemplateBox[{uuid, label, hint}, $iNBETemplateTag, DisplayFunction -> iNBEDisplayFunction[hint]];
(* Input の置物 (5.8 節・Inc5、2026-12-09): 評価すると SourceVault`SourceVaultNBEncRun["<CellUUID>"] になる。
   4 つ目の引数は、引用符を付けた CellUUID (箱の中の文字列の書き方)。InterpretationFunction は引数を差し込むだけにする
   (FE が自分で式にしても、カーネルの MakeExpression が式にしても同じになる。どちらも 2026-12-09 に隠れた FE で確かめた)。
   CellUUID は暗号化し直しでも変わらないので、4 つ目の引数は書き直さなくてよい。表示 (#1・#2・#3) はほかの置物と同じ *)
iNBEPlaceholderBoxes[uuid_String, label_String, hint_String, style_String] :=
  If[! MemberQ[$iNBEInputStyles, style], iNBEPlaceholderBoxes[uuid, label, hint],
    TemplateBox[{uuid, label, hint, "\"" <> uuid <> "\""}, $iNBETemplateTag,
      DisplayFunction -> iNBEDisplayFunction[hint],
      InterpretationFunction -> (RowBox[{"SourceVault`SourceVaultNBEncRun", "[", #4, "]"}] &)]];

iNBEHintOfDigest[d_String] := If[StringMatchQ[d, RegularExpression["sha256:[0-9a-f]{64}"]], StringTake[d, {8, 23}], "0000000000000000"];
iNBEHintOfDigest[_] := "0000000000000000";
iNBEHintOfRec[e_Association] := Which[
  iNBEPlaceholderRawQ[e], iNBEHintOfDigest[Lookup[e, "PayloadDigest", None]],
  iNBEPendingRawQ[e], "Pending:" <> With[{r = Lookup[e, "PendingReason", None]}, If[iNBEReasonTagQ[r], r, "Other"]],
  True, "0000000000000000"];
iNBEHintQ[h_String] := StringMatchQ[h, RegularExpression["[0-9a-f]{16}"]] || (StringStartsQ[h, "Pending:"] && iNBEReasonTagQ[StringDrop[h, 8]]);
iNBEHintQ[_] := False;

(* 2026-12-13 所有者: 画面に出す語は「段」でなく「秘匿」(秘匿 1・2・3。設計の段 1〜3 と同じもの。置物の見出し・確認・知らせ・理由の文)。
   前に作った秘匿 2 の置物の見出し「段 2 PL 0.90」は、ファイルの箱にあるので替わらない (確かめは見出しの文字を見ない)。
   暗号化した置物の静的な見出し。「暗号化セル」の語は、頭のアイコン (ポインタを載せた説明) が受け持つ (2026-12-12) *)
iNBEStaticLabel[pl_] := "PL " <> iNBEPLText[pl];
(* 段 2 の置物 (鍵の組 nbcell2) は「段 2 PL 0.90」(2026-12-12、11.40 節)。セキュリティキーなしで開けることが見出しで分かる *)
iNBEStaticLabel[pl_, group_] := If[group === $iNBEGroup2, "秘匿 2 " <> iNBEStaticLabel[pl], iNBEStaticLabel[pl]];
(* 保留の置物の静的な見出し。SourceVault を読み込んでいない環境でも、保存されていないことが読める *)
iNBEPendingStaticLabel[pl_] := "保存されていない機密セル PL " <> iNBEPLText[pl];

$iNBEGeneratedStyles = {"Output", "Print", "Message", "MSG", "Echo"};

iNBEBuildPlaceholder[rec_Association, times_List : {}] := Module[
  {pl = rec["PrivacyLevel"], origin = rec["PLOrigin"], style = rec["OriginalStyle"], pending = iNBEPendingRawQ[rec], extra},
  extra = Join[
    (* 宣言したセルの置物は消せなくする (V13)。ただし評価が作るスタイル (出力) の置物には付けない: 消せない置物は同じ入力の
       再評価で上書きされず、新しい出力が隣に残り、NotebookWrite でも置き換えられない (文書 16 の U7 の逃げ道。2026-12-09 に
       所有者の FE で Inc0 を走らせ、消せない置物の側は置物 2 個 + 平文の出力 1 個が残った) *)
    If[origin === "Declared" && ! MemberQ[$iNBEGeneratedStyles, style], {Deletable -> False}, {}],
    (* 評価が作るスタイルの置物は、同じ入力の再評価で上書きされる形にする (U7。2026-12-09 に Inc0 で確定: 置物 1 個・平文 0 個)。
       所有者が宣言した出力も同じ (宣言は消えるが、新しい出力は評価の終わりの置き換え (Inc4) か印の側で扱う) *)
    If[MemberQ[{"Derived", "Declared"}, origin] && MemberQ[$iNBEGeneratedStyles, style], {GeneratedCell -> True, CellAutoOverwrite -> True}, {}],
    (* 編集の時刻 (9.4 節)。無ければ、オプションそのものを付けない *)
    If[times === {}, {}, {CellChangeTimes -> times}]];
  Cell[BoxData[iNBEPlaceholderBoxes[rec["CellUUID"], If[pending, iNBEPendingStaticLabel[pl], iNBEStaticLabel[pl, Lookup[rec, "KeyGroup", None]]], iNBEHintOfRec[rec],
      If[StringQ[style] && ! pending, style, "Output"]]], style,
    (* 目印は探すためのもの。保留の置物にも置物の目印を付け (今ある読み手が 1 回の問い合わせで拾える)、保留の目印を足す *)
    CellTags -> If[pending, {$iNBECellTag, $iNBEPendingCellTag}, {$iNBECellTag}], Editable -> False, Sequence @@ extra,
    TaggingRules -> <|
      "claudecode" -> <|"privacyLevel" -> pl, "confidential" -> True, "plOrigin" -> origin|>,
      "SourceVault" -> <|"NBEnc" -> rec|>|>]];

If[! ValueQ[$iNBEChangeTierOK], $iNBEChangeTierOK = False];
Options[SourceVaultNBEncEncodeCell] = {"PrivacyLevel" -> Automatic, "PLOrigin" -> Automatic, "Label" -> Automatic, "Schema" -> Automatic,
  "Value" -> None, "Replacing" -> None, "PreviousCell" -> None};

SourceVaultNBEncEncodeCell[cell_Cell, OptionsPattern[]] := Module[
  {pl = OptionValue["PrivacyLevel"], origin = OptionValue["PLOrigin"], label = OptionValue["Label"], schemaOpt = OptionValue["Schema"],
   value = OptionValue["Value"], old = OptionValue["Replacing"], prev = OptionValue["PreviousCell"],
   oe = <||>, uuid, created, now, style, bytes, enc, schema, rec, ph, chk, same, times, oldTimes, group},
  If[SourceVaultNBEncPlaceholderQ[cell],
    Return[iNBEFail["AlreadyEncrypted", "このセルはすでに置物 (暗号化したセル) です。中身を替えるときは、復号した Cell 式を \"Replacing\" -> 前の置物 と一緒に渡してください。"]]];
  If[SourceVaultNBEncPendingQ[cell],
    Return[iNBEFail["PendingCell", "このセルは保留の置物です (暗号文も中身も持ちません)。暗号化するときは、メモリに持っている中身の Cell 式を \"Replacing\" -> 保留の置物 と一緒に渡してください。"]]];
  If[iNBEContainsPlaceholderQ[cell],
    Return[iNBEFail["NestedPlaceholder", "置物セルを中に含むセル (グループ) は暗号化しません。置物でないセルを 1 つずつ渡してください。"]]];
  If[old =!= None,
    (* 前の置物は、暗号文を持つ置物か、保留の置物 (D9: あとで暗号化できたときに、同じ CellUUID の普通の置物にする) *)
    If[! (SourceVaultNBEncPlaceholderQ[old] || SourceVaultNBEncPendingQ[old]),
      Return[iNBEFail["BadArguments", "\"Replacing\" には前の置物セル (保留の置物でもよい) を渡してください。"]]];
    oe = iNBERaw[old];
    If[pl === Automatic, pl = Lookup[oe, "PrivacyLevel", Automatic]];
    If[origin === Automatic, origin = Lookup[oe, "PLOrigin", Automatic]];
    If[label === Automatic, label = Lookup[oe, "Label", None]];
    (* 前の置物でスキーマを消してあれば、消したままにする *)
    If[schemaOpt === Automatic && KeyExistsQ[oe, "Schema"] && iNBESchemaField[oe["Schema"]] === None, schemaOpt = None]];
  If[label === Automatic, label = None];
  If[! (NumericQ[pl] && 0 <= pl <= 1),
    Return[iNBEFail["BadArguments", "\"PrivacyLevel\" に 0 より大きく 1 以下の数を渡してください (0.95 以上は秘匿 1、それ未満は秘匿 2 の鍵の組で暗号化します)。"]]];
  pl = N[pl];
  (* 2026-12-12 (11.40 節): 0.95 未満は段 2 の鍵の組 nbcell2 で暗号化する (前は NotTier1 で断った)。段 3 にするか (平文のまま) は
     ノートブックの保管先で決まるので、呼び出し側 (宣言) が決める。PL 0 (公開) は暗号化しない *)
  If[pl <= 0,
    Return[iNBEFail["NotConfidential", "PL 0 (公開) のセルは暗号化しません。", <|"PrivacyLevel" -> pl|>]]];
  (* 置き換え (編集・反映・保留の置物の暗号化) では段を変えない: 前の置物と同じ鍵の組だけ。保留の置物は段 1 (nbcell) だけ。
     平文の側の PL を書き換えた置物を渡されても、段を下げて書き直さない *)
  (* 例外は、所有者がセキュリティキーで確かめて PL を変える道 (iNBEChangeOne、2026-12-13) だけ: そこが $iNBEChangeTierOK を Block で立てる *)
  If[old =!= None && ! (TrueQ[$iNBEChangeTierOK] && SourceVaultNBEncPlaceholderQ[old]),
    With[{og = If[SourceVaultNBEncPendingQ[old], $iNBEGroup, Lookup[oe, "KeyGroup", $iNBEGroup]]},
      If[iNBEGroupForPL[pl] =!= og,
        Return[iNBEFail[If[og === $iNBEGroup, "NotTier1", "TierMismatch"],
          "PL " <> iNBEPLText[pl] <> " は、前の置物の秘匿の区分 (鍵の組 " <> ToString[og] <> ") と合いません。置き換えでは秘匿の区分を変えません。", <|"PrivacyLevel" -> pl|>]]]]];
  If[! MemberQ[{"Declared", "Derived"}, origin],
    Return[iNBEFail["OriginRequired", "\"PLOrigin\" に \"Declared\" (所有者がこのセルに宣言した) か \"Derived\" (秘匿 1 のデータに触れた評価の出力) を渡してください。" <>
      "出どころの無いセルは、自動では暗号化しません (文書 16 の D4)。"]]];
  If[! (label === None || StringQ[label]) || ! MemberQ[{Automatic, None}, schemaOpt] || ! (prev === None || MatchQ[prev, _Cell]),
    Return[iNBEFail["BadArguments", "\"Label\" は文字列か None、\"Schema\" は Automatic か None、\"PreviousCell\" は Cell 式か None です。"]]];
  style = iNBECellStyle[cell];
  If[MemberQ[iNBEHeadingStyles[], style],
    Return[iNBEFail["StructuralCell", "見出しのセル (" <> style <> ") は暗号化しません。見出しは、要約・todo・今日の予定の取り込みが読みます。" <>
      "機密の中身は本文のセルに分けて、そのセルを暗号化してください。", <|"Style" -> style|>]]];
  bytes = iNBECanonicalBytes[cell];
  If[! ByteArrayQ[bytes], Return[iNBEFail["SerializeFailed", "セルをバイト列にできませんでした。セルは変えていません。"]]];
  If[Length[bytes] > $SourceVaultNBEncMaxBytes,
    Return[iNBEFail["TooLarge", "セルの中身が " <> ToString[Length[bytes]] <> " バイトあり、上限 ($SourceVaultNBEncMaxBytes = " <> ToString[$SourceVaultNBEncMaxBytes] <>
      ") を超えています。大きいデータは SourceVault の保管先に置き、ノートブックには読み込む式だけを書いてください。", <|"Bytes" -> Length[bytes]|>]]];
  (* 中身が変わらなければ暗号文を変えない (5.2 節)。比べられるのは、呼び出し側が前の中身を持っているときだけ *)
  same = MatchQ[prev, _Cell] && iNBECanonicalBytes[prev] === bytes;
  If[old =!= None && SourceVaultNBEncPlaceholderQ[old] && same && Lookup[oe, "PrivacyLevel", None] === pl &&
      Lookup[oe, "PLOrigin", None] === origin && Replace[Lookup[oe, "Label", None], Except[_String] -> None] === label &&
      ! (schemaOpt === None && iNBESchemaField[Lookup[oe, "Schema", None]] =!= None),
    Return[<|"Status" -> "Unchanged", "Cell" -> old, "CellUUID" -> oe["CellUUID"], "PayloadDigest" -> Lookup[oe, "PayloadDigest", Missing[]],
      "KeyVersion" -> Lookup[oe, "KeyVersion", Missing[]], "Schema" -> iNBESchemaField[Lookup[oe, "Schema", None]], "PlaintextLength" -> Length[bytes]|>]];
  uuid = If[old =!= None && iNBEUUIDQ[Lookup[oe, "CellUUID", None]], oe["CellUUID"], CreateUUID[]];
  group = iNBEGroupForPL[pl];
  enc = SourceVaultAtRestEncodeBytes[bytes, group, iNBELogicalPath[group, uuid],
    "PL" -> pl, "PLProvenance" -> origin, "ClassId" -> "NotebookCell", "MediaType" -> $iNBEMediaType];
  If[! AssociationQ[enc] || Lookup[enc, "Status", ""] =!= "Encrypted",
    Return[If[FailureQ[enc], enc, iNBEFail["EncodeFailed", "暗号化できませんでした。セルは変えていません。"]]]];
  schema = If[schemaOpt === None, None, iNBESchemaChecked[cell, value, bytes]];
  now = iNBENowUTC[];
  created = With[{t = Lookup[oe, "CreatedAt", None]}, If[StringQ[t], t, now]];
  rec = <|"SchemaVersion" -> $iNBESchemaVersion, "CellUUID" -> uuid, "KeyGroup" -> group, "KeyVersion" -> enc["KeyVersion"],
    "KeyFingerprint" -> enc["KeyFingerprint"], "PrivacyLevel" -> pl, "PLOrigin" -> origin, "OriginalStyle" -> style, "Schema" -> schema|>;
  If[StringQ[label], rec["Label"] = label];
  rec = Join[rec, <|"CreatedAt" -> created, "ModifiedAt" -> now, "PayloadDigest" -> enc["Digest"], "Payload" -> BaseEncode[enc["Bytes"]]|>];
  (* 編集の時刻 (9.4 節): 渡されたセルの時刻を引き継ぐ。前の置物があれば、その時刻と合わせる。
     暗号文を持つ置物の中身を替えたのに、新しい時刻が 1 つも来なかったとき (カーネルが作った中身など) は、今の時刻を足す。
     初めて暗号化するとき・保留の置物を暗号化するとき・中身が前と同じ (PL や説明だけを替えた) ときは足さない: 編集ではない *)
  times = iNBECellTimes[cell];
  If[old =!= None,
    oldTimes = iNBEShellTimes[old];
    times = iNBETimesMerge[oldTimes, times];
    If[SourceVaultNBEncPlaceholderQ[old] && ! same && iNBETimesLatest[times] <= iNBETimesLatest[oldTimes],
      (* FE がセルに付ける時刻と同じく、機械精度の実数で書く (AbsoluteTime[] は桁の多い実数を返す) *)
      times = Append[times, N[AbsoluteTime[]]]]];
  ph = iNBEBuildPlaceholder[rec, times];
  (* 返す前に、作った置物を鍵なしの確かめに通す (W3: 確かめが済むまで、呼び出し側は元のセルを置き換えない) *)
  chk = SourceVaultNBEncVerifyCell[ph];
  If[! AssociationQ[chk] || chk["Status"] =!= "Verified",
    Return[iNBEFail["PlaceholderCheckFailed", "作った置物を確かめられませんでした。置物は返しません (セルは変えていません)。",
      <|"Findings" -> If[AssociationQ[chk], Lookup[chk, "Findings", {}], {}]|>]]];
  <|"Status" -> "Encoded", "Cell" -> ph, "CellUUID" -> uuid, "PayloadDigest" -> enc["Digest"], "KeyVersion" -> enc["KeyVersion"],
    "Schema" -> schema, "PlaintextLength" -> Length[bytes]|>];
SourceVaultNBEncEncodeCell[___] := iNBEFail["BadArguments", "SourceVaultNBEncEncodeCell[cell, \"PrivacyLevel\" -> pl, \"PLOrigin\" -> \"Declared\" | \"Derived\"] の形で渡してください。"];

(* ------------------------------------------------------------
   保留の置物を作る (5.6 節、所有者の決定 D9)
   暗号化できなかった評価の出力を、平文のセルのままノートブックに残さないための置物。中身も暗号文も入れない。
   中身をメモリに持つこと・ノートブックのセルを置き換えることは、呼び出し側 (Inc4) の役目
   ------------------------------------------------------------ *)
Options[SourceVaultNBEncPendingCell] = {"PrivacyLevel" -> Automatic, "PLOrigin" -> "Derived", "Reason" -> Automatic, "Label" -> None,
  "Schema" -> Automatic, "Value" -> None};

SourceVaultNBEncPendingCell[cell_Cell, OptionsPattern[]] := Module[
  {pl = OptionValue["PrivacyLevel"], origin = OptionValue["PLOrigin"], reason = iNBEReasonTag[OptionValue["Reason"]], label = OptionValue["Label"],
   schemaOpt = OptionValue["Schema"], value = OptionValue["Value"], style, bytes, schema, now, rec, ph, chk},
  If[SourceVaultNBEncPlaceholderQ[cell],
    Return[iNBEFail["AlreadyEncrypted", "このセルはすでに置物 (暗号化したセル) です。保留の置物にはしません。"]]];
  If[SourceVaultNBEncPendingQ[cell], Return[iNBEFail["AlreadyPending", "このセルはすでに保留の置物です。"]]];
  If[iNBEContainsPlaceholderQ[cell],
    Return[iNBEFail["NestedPlaceholder", "置物セルを中に含むセル (グループ) は保留の置物にしません。置物でないセルを 1 つずつ渡してください。"]]];
  If[! (NumericQ[pl] && 0 <= pl <= 1),
    Return[iNBEFail["BadArguments", "\"PrivacyLevel\" に 0.95〜1 の数を渡してください。"]]];
  pl = N[pl];
  If[pl < 0.95,
    Return[iNBEFail["NotTier1", "PL " <> iNBEPLText[pl] <> " のセルは暗号化の対象ではないので、保留の置物にもしません。" <>
      "今までどおり機密の印 (NBMarkCellConfidential) で扱ってください。", <|"PrivacyLevel" -> pl|>]]];
  (* 所有者が書いたセルを、メモリだけに移すことはしない (W3)。保留の置物は、作り直せる評価の出力だけに使う *)
  If[origin === "Declared",
    Return[iNBEFail["DeclaredNotPending", "所有者が書いたセル (出どころが Declared) は保留の置物にしません。保留の置物は中身をファイルに残さないので、" <>
      "カーネルが終わると中身が失われます。元のセルを残し、鍵の組の準備ができてから暗号化してください。"]]];
  If[origin =!= "Derived",
    Return[iNBEFail["OriginRequired", "保留の置物にできるのは、出どころが \"Derived\" (秘匿 1 のデータに触れた評価の出力) のセルだけです。"]]];
  If[reason === $Failed,
    Return[iNBEFail["BadArguments", "\"Reason\" に、暗号化を断った Failure か、その種類の名前 (英字で始まる英数字 64 字まで) を渡してください。"]]];
  If[! (label === None || StringQ[label]) || ! MemberQ[{Automatic, None}, schemaOpt],
    Return[iNBEFail["BadArguments", "\"Label\" は文字列か None、\"Schema\" は Automatic か None です。"]]];
  style = iNBECellStyle[cell];
  If[MemberQ[iNBEHeadingStyles[], style],
    Return[iNBEFail["StructuralCell", "見出しのセル (" <> style <> ") は保留の置物にしません。見出しは、要約・todo・今日の予定の取り込みが読みます。", <|"Style" -> style|>]]];
  (* 大きさの上限では断らない: 暗号化できない理由が TooLarge のときも、平文のセルは残さない。バイト列にできないセルは大きさ 0 とする *)
  bytes = iNBECanonicalBytes[cell];
  schema = If[schemaOpt === None, None, iNBESchemaChecked[cell, value, bytes]];
  now = iNBENowUTC[];
  rec = <|"SchemaVersion" -> $iNBESchemaVersion, "CellUUID" -> CreateUUID[], "KeyGroup" -> $iNBEGroup, "State" -> "Pending", "PendingReason" -> reason,
    "PrivacyLevel" -> pl, "PLOrigin" -> origin, "OriginalStyle" -> style, "Schema" -> schema|>;
  If[StringQ[label], rec["Label"] = label];
  rec = Join[rec, <|"CreatedAt" -> now, "ModifiedAt" -> now|>];
  (* 元の出力セルの編集の時刻は、保留の置物にも引き継ぐ (9.4 節) *)
  ph = iNBEBuildPlaceholder[rec, iNBECellTimes[cell]];
  chk = SourceVaultNBEncVerifyCell[ph];
  If[! AssociationQ[chk] || chk["Status"] =!= "Pending",
    Return[iNBEFail["PlaceholderCheckFailed", "作った保留の置物を確かめられませんでした。置物は返しません (セルは変えていません)。",
      <|"Findings" -> If[AssociationQ[chk], Lookup[chk, "Findings", {}], {}]|>]]];
  <|"Status" -> "Pending", "Cell" -> ph, "CellUUID" -> rec["CellUUID"], "PendingReason" -> reason, "Schema" -> schema,
    "PlaintextLength" -> If[ByteArrayQ[bytes], Length[bytes], 0]|>];
SourceVaultNBEncPendingCell[___] := iNBEFail["BadArguments", "SourceVaultNBEncPendingCell[cell, \"PrivacyLevel\" -> pl, \"Reason\" -> 理由] の形で渡してください。"];

(* ------------------------------------------------------------
   確かめる (鍵なし)
   ------------------------------------------------------------ *)
iNBEPayloadBytes[e_Association] := With[{p = Lookup[e, "Payload", None]},
  If[! StringQ[p], $Failed, Quiet @ Check[With[{b = BaseDecode[p]}, If[ByteArrayQ[b] && Length[b] > 0, b, $Failed]], $Failed]]];
iNBEDigest[b_ByteArray] := "sha256:" <> ToLowerCase[Hash[b, "SHA256", "HexString"]];
iNBEHeaderPL[s_String] := If[StringMatchQ[s, RegularExpression["[0-9]+(\\.[0-9]*)?"]], N[ToExpression[s]], Missing["BadHeaderPL"]];
iNBEHeaderPL[x_?NumericQ] := N[x];
iNBEHeaderPL[_] := Missing["BadHeaderPL"];

iNBEFinding[code_String, detail_String] := <|"Code" -> code, "Detail" -> detail|>;

(* 形と暗号文のハッシュ (MAC の鍵が要らない所)。<|"Bytes", "UUID", "Group", "Findings"|>。
   鍵の組は nbcell (段 1) か nbcell2 (段 2、2026-12-12)。段 2 の置物が平文の側で 0.95 以上の PL を名乗るのは食い違い (Invalid) *)
iNBEStructure[c_Cell] := Module[{e = iNBERaw[c], f = {}, uuid, bytes, group, ppl},
  uuid = Lookup[e, "CellUUID", None];
  If[! iNBEUUIDQ[uuid], AppendTo[f, iNBEFinding["BadCellUUID", "CellUUID の形が正しくありません。"]]];
  If[Lookup[e, "SchemaVersion", None] =!= $iNBESchemaVersion,
    AppendTo[f, iNBEFinding["UnknownSchemaVersion", "この版の SourceVault が知らない置物の版です。SourceVault を新しくしてから開いてください。"]]];
  group = Lookup[e, "KeyGroup", None];
  If[! MemberQ[$iNBEGroups, group], AppendTo[f, iNBEFinding["KeyGroupMismatch", "鍵の組が nbcell でも nbcell2 でもありません。"]]];
  ppl = Lookup[e, "PrivacyLevel", None];
  If[group === $iNBEGroup2 && NumericQ[ppl] && ppl >= 0.95,
    AppendTo[f, iNBEFinding["TierMismatch", "秘匿 2 の鍵の組 (nbcell2) の置物が、秘匿 1 の PL を名乗っています。"]]];
  bytes = iNBEPayloadBytes[e];
  If[! ByteArrayQ[bytes],
    AppendTo[f, iNBEFinding["BadPayload", "暗号文を Base64 から戻せません。"]],
    If[Lookup[e, "PayloadDigest", None] =!= iNBEDigest[bytes],
      AppendTo[f, iNBEFinding["DigestMismatch", "暗号文のハッシュが、置物に書かれた値と合いません。"]]]];
  <|"Bytes" -> bytes, "UUID" -> uuid, "Group" -> If[MemberQ[$iNBEGroups, group], group, $iNBEGroup], "Findings" -> f|>];

(* 平文の側 (TaggingRules) と MAC の内の見出しの突き合わせ。平文の側が緩いときだけ Finding にする *)
iNBECrossCheck[c_Cell, v_Association] := Module[{e = iNBERaw[c], cc = iNBEClaudeTags[c], f = {}, hpl, ppl, cpl},
  hpl = iNBEHeaderPL[Lookup[v, "PL", None]];
  ppl = Lookup[e, "PrivacyLevel", None];
  cpl = Lookup[cc, "privacyLevel", None];
  If[! NumericQ[hpl], AppendTo[f, iNBEFinding["BadHeaderPL", "暗号文の見出しの PL を読めません。"]]];
  If[NumericQ[hpl] && ! (NumericQ[ppl] && ppl >= hpl - 10^-6),
    AppendTo[f, iNBEFinding["PLLowered", "置物に書かれた PL が、暗号文の見出しの PL より低くなっています。"]]];
  If[NumericQ[hpl] && ! (NumericQ[cpl] && cpl >= hpl - 10^-6 && TrueQ[Lookup[cc, "confidential", False]]),
    AppendTo[f, iNBEFinding["MarkLowered", "セルの機密の印 (privacyLevel・confidential) が、暗号文の見出しの PL より緩くなっています。"]]];
  If[Lookup[v, "PLProvenance", None] =!= Lookup[e, "PLOrigin", None],
    AppendTo[f, iNBEFinding["OriginMismatch", "置物に書かれた出どころが、暗号文の見出しと合いません。"]]];
  If[Lookup[v, "KeyGroup", None] =!= Lookup[e, "KeyGroup", None] || Lookup[v, "KeyVersion", None] =!= Lookup[e, "KeyVersion", None],
    AppendTo[f, iNBEFinding["KeyVersionMismatch", "置物に書かれた鍵の組・版が、暗号文の見出しと合いません。"]]];
  f];

(* 保留の置物の確かめ (D9)。暗号文が無く、MAC の内の見出しも無いので、平文の側だけを見る:
   形と、段 1 の印 (PL 0.95 以上・機密の印・出どころ Derived) が保たれていること。印が緩められていれば Invalid *)
iNBEPendingFindings[c_Cell] := Module[{e = iNBERaw[c], cc = iNBEClaudeTags[c], f = {}, pl, cpl},
  If[! iNBEUUIDQ[Lookup[e, "CellUUID", None]], AppendTo[f, iNBEFinding["BadCellUUID", "CellUUID の形が正しくありません。"]]];
  If[Lookup[e, "SchemaVersion", None] =!= $iNBESchemaVersion,
    AppendTo[f, iNBEFinding["UnknownSchemaVersion", "この版の SourceVault が知らない置物の版です。SourceVault を新しくしてから開いてください。"]]];
  If[Lookup[e, "KeyGroup", None] =!= $iNBEGroup, AppendTo[f, iNBEFinding["KeyGroupMismatch", "鍵の組が nbcell ではありません。"]]];
  pl = Lookup[e, "PrivacyLevel", None];
  cpl = Lookup[cc, "privacyLevel", None];
  If[! (NumericQ[pl] && pl >= 0.95 - 10^-6),
    AppendTo[f, iNBEFinding["PLLowered", "保留の置物に書かれた PL が 0.95 未満です。"]]];
  If[! (NumericQ[cpl] && cpl >= 0.95 - 10^-6 && (! NumericQ[pl] || cpl >= pl - 10^-6) && TrueQ[Lookup[cc, "confidential", False]]),
    AppendTo[f, iNBEFinding["MarkLowered", "セルの機密の印 (privacyLevel・confidential) が、保留の置物の PL より緩くなっています。"]]];
  If[Lookup[e, "PLOrigin", None] =!= "Derived",
    AppendTo[f, iNBEFinding["OriginMismatch", "保留の置物の出どころが Derived (評価の出力) ではありません。"]]];
  If[! iNBEReasonTagQ[Lookup[e, "PendingReason", None]],
    AppendTo[f, iNBEFinding["BadPendingReason", "保留の理由が、種類の名前の形ではありません。"]]];
  f];

iNBEVerifyPending[c_Cell] := With[{f = iNBEPendingFindings[c], e = iNBERaw[c]},
  <|"Status" -> If[f === {}, "Pending", "Invalid"], "CellUUID" -> Lookup[e, "CellUUID", None], "Findings" -> f, "Header" -> Missing["NotVerified"],
    "PendingReason" -> Replace[Lookup[e, "PendingReason", None], Except[_String?iNBEReasonTagQ] -> None]|>];

SourceVaultNBEncVerifyCell[c_Cell] := Module[{st, f, v, header = Missing["NotVerified"], status},
  If[SourceVaultNBEncPendingQ[c], Return[iNBEVerifyPending[c]]];
  If[! SourceVaultNBEncPlaceholderQ[c], Return[iNBEFail["NotEncryptedCell", "置物セル (暗号化したセル) ではありません。"]]];
  st = iNBEStructure[c];
  f = st["Findings"];
  If[f =!= {}, Return[<|"Status" -> "Invalid", "CellUUID" -> st["UUID"], "Findings" -> f, "Header" -> header|>]];
  v = SourceVaultAtRestVerifyBytes[st["Bytes"], iNBELogicalPath[st["Group"], st["UUID"]]];
  Which[
    AssociationQ[v] && Lookup[v, "Status", ""] === "Verified",
      header = KeyTake[v, {"KeyGroup", "KeyVersion", "Scheme", "Tier", "PL", "PLProvenance", "ClassId", "PlaintextLength", "CreatedAtUTC"}];
      f = iNBECrossCheck[c, v];
      status = If[f === {}, "Verified", "Invalid"],
    FailureQ[v] && First[v] === "KeyUnavailable",
      (* この機に MAC の鍵が無い (2 台目で、まだ 1 度も復号していない)。壊れているとは言えない *)
      status = "Unverified";
      f = {iNBEFinding["MacKeyUnavailable", "この機には MAC の鍵がまだ無いので、MAC を確かめられません。1 度復号すると (セキュリティキーのタッチで) 鍵が取り込まれます。"]},
    True,
      status = "Invalid";
      f = {iNBEFinding[If[FailureQ[v], First[v], "VerifyFailed"], If[FailureQ[v], ToString @ Lookup[v[[2]], "MessageTemplate", "確かめに失敗しました。"], "確かめに失敗しました。"]]}];
  <|"Status" -> status, "CellUUID" -> st["UUID"], "Findings" -> f, "Header" -> header|>];
SourceVaultNBEncVerifyCell[___] := iNBEFail["BadArguments", "SourceVaultNBEncVerifyCell[cell] の形で渡してください。"];

(* ------------------------------------------------------------
   復号する (まとめて 1 回)
   ------------------------------------------------------------ *)
iNBEDeserialize[b_ByteArray] := Module[{h = Quiet @ Check[BinaryDeserialize[b, HoldComplete], $Failed]},
  If[MatchQ[h, HoldComplete[_Cell]], First[h], iNBEFail["BadPlaintext", "復号した中身が Cell 式ではありません。"]]];
iNBEDeserialize[_] := iNBEFail["BadPlaintext", "復号した中身が Cell 式ではありません。"];

iNBEInvalidFail[chk_Association] := iNBEFail["PlaceholderInvalid",
  "置物が壊れているか、書き換えられています (" <> StringRiffle[Lookup[Lookup[chk, "Findings", {}], "Code", "?"], ", "] <> ")。復号しません。",
  <|"Findings" -> Lookup[chk, "Findings", {}]|>];

Options[SourceVaultNBEncDecodeCells] = {"Purpose" -> "nbcell-read", "Description" -> None, "AskAgain" -> False};
SourceVaultNBEncDecodeCells[cell_Cell, opts : OptionsPattern[]] := SourceVaultNBEncDecodeCells[{cell}, opts];
SourceVaultNBEncDecodeCells[cells : {__Cell}, OptionsPattern[]] := Module[
  {purpose = OptionValue["Purpose"], n = Length[cells], out, pre, good, sts, r, res, reasons},
  If[! MemberQ[{"nbcell-read", "nbcell-edit"}, purpose],
    Return[iNBEFail["BadArguments", "\"Purpose\" は \"nbcell-read\" (表示) か \"nbcell-edit\" (編集) です。"]]];
  out = ConstantArray[None, n];
  (* 尋ねる前の確かめ: 置物でないもの・形の壊れたもの・平文の側が見出しより緩いものは、復号に回さない *)
  pre = Function[c,
    Which[
      (* 保留の置物 (D9) には暗号文が無い。尋ねる前に断る *)
      SourceVaultNBEncPendingQ[c],
        iNBEFail["PendingCell", "保留の置物です。暗号文が無いので、復号するものがありません。中身は、作ったカーネルのメモリにだけあります。"],
      ! SourceVaultNBEncPlaceholderQ[c], iNBEFail["NotEncryptedCell", "置物セル (暗号化したセル) ではありません。"],
      True, With[{chk = SourceVaultNBEncVerifyCell[c]}, If[AssociationQ[chk] && chk["Status"] =!= "Invalid", chk, iNBEInvalidFail[chk]]]]] /@ cells;
  good = Flatten[Position[pre, _Association, {1}, Heads -> False]];
  Do[If[! MemberQ[good, i], out[[i]] = pre[[i]]], {i, n}];
  If[good =!= {},
    sts = iNBEStructure /@ cells[[good]];
    (* 論理パスは置物ごとの鍵の組で (段 1 は nbcell、段 2 は nbcell2。段 2 は共通鍵の版なので、atrest が尋ねずに読む) *)
    r = SourceVaultAtRestDecodeBytes[Lookup[sts, "Bytes"], MapThread[iNBELogicalPath, {Lookup[sts, "Group"], Lookup[sts, "UUID"]}],
      "Purpose" -> purpose, "Description" -> OptionValue["Description"], "AskAgain" -> OptionValue["AskAgain"]];
    If[! AssociationQ[r], Return[If[FailureQ[r], r, iNBEFail["DecodeFailed", "復号できませんでした。"]]]];
    res = Lookup[r, "Results", {}];
    Do[
      With[{i = good[[k]], b = If[k <= Length[res], res[[k]], iNBEFail["DecodeFailed", "復号できませんでした。"]]},
        out[[i]] = Which[
          ! ByteArrayQ[b], b,
          (* MAC の鍵が無かった機では、復号のときに鍵が取り込まれる。ここで見出しとの突き合わせをやり直す *)
          pre[[i]]["Status"] === "Unverified",
            With[{chk = SourceVaultNBEncVerifyCell[cells[[i]]]},
              If[AssociationQ[chk] && chk["Status"] === "Verified", iNBERestoreTimes[iNBEDeserialize[b], cells[[i]]],
                iNBEInvalidFail[If[AssociationQ[chk], chk, <||>]]]],
          (* 置物セルが持っていた編集の時刻を、復号したセルに戻す (9.4 節) *)
          True, iNBERestoreTimes[iNBEDeserialize[b], cells[[i]]]]],
      {k, Length[good]}],
    r = <||>];
  reasons = Counts[First /@ Select[out, FailureQ]];
  <|"Status" -> Which[NoneTrue[out, FailureQ], "Decoded", AnyTrue[out, MatchQ[#, _Cell] &], "Partial", True, "Failed"],
    "Cells" -> out, "Decoded" -> Count[out, _Cell], "Failed" -> Count[out, _?FailureQ],
    "Method" -> Lookup[r, "Method", Null], "KeyName" -> Lookup[r, "KeyName", Null], "Reasons" -> reasons|>];
SourceVaultNBEncDecodeCells[___] := iNBEFail["BadArguments", "SourceVaultNBEncDecodeCells[{置物..}, \"Purpose\" -> \"nbcell-read\"] の形で渡してください。"];

(* ------------------------------------------------------------
   閉じたファイルの置物の一覧 (鍵なし・式を評価しない)
   ------------------------------------------------------------ *)
(* 開いたままの流れを使い回さない (ReadByteArray[パス] は途中から読むことがある)。読んだ長さをファイルの大きさと照らす *)
iNBEReadFileBytes[path_String] := Module[{s, b, n},
  n = Quiet @ Check[FileByteCount[path], $Failed];
  If[! IntegerQ[n], Return[$Failed]];
  If[n === 0, Return[ByteArray[{}]]];
  s = Quiet @ Check[OpenRead[path, BinaryFormat -> True], $Failed];
  If[Head[s] =!= InputStream, Return[$Failed]];
  b = Quiet @ Check[ReadByteArray[s], $Failed];
  Quiet @ Close[s];
  If[ByteArrayQ[b] && Length[b] === n, b, $Failed]];

(* TaggingRules の値がデータの構成子だけでできているときに限って、値に戻す *)
iNBEHeldTagging[HoldComplete[Cell[___, Rule[TaggingRules, t_], ___]]] := With[{h = HoldComplete[t]}, If[iNBEInertQ[h], ReleaseHold[h], None]];
iNBEHeldTagging[_] := None;
iNBEHeldStyle[HoldComplete[Cell[_, s_String, ___]]] := s;
iNBEHeldStyle[_] := "Text";
(* 置物セルの編集の時刻 (9.4 節)。数と、数の組の一覧として読めるときだけ値に戻す (それ以外は、時刻なしとして扱う) *)
iNBEHeldTimes[HoldComplete[Cell[___, Rule[CellChangeTimes, t_], ___]]] := With[{h = HoldComplete[t]}, If[iNBEInertQ[h], iNBETimesClean[ReleaseHold[h]], {}]];
iNBEHeldTimes[_] := {};

(* ノートブック全体が Private (TaggingRules の {"SourceVault", "CloudPublishable"} が False) と宣言されているか。
   索引 (SourceVault_nbindex.wl) が、ノートブックの名前を低い PL の行に出してよいかを決めるのに使う。
   ノートブックの TaggingRules を値に戻せないときは True (厳しい向き) *)
iNBEHeldNotebookPrivateQ[held_HoldComplete] := Module[
  {h = FirstCase[held, Notebook[_, ___, Rule[TaggingRules, t_], ___] :> HoldComplete[t], None, {1}]},
  Which[
    h === None, False,
    ! iNBEInertQ[h], True,
    True, Lookup[iNBEAssoc[Lookup[iNBEAssoc[ReleaseHold[h]], "SourceVault", <||>]], "CloudPublishable", None] === False]];
iNBEHeldNotebookPrivateQ[_] := True;

Options[SourceVaultNBEncFileCells] = {"IncludeCells" -> False};
SourceVaultNBEncFileCells[path_String, OptionsPattern[]] := Module[{bytes, text, held, hcs, all, cells, pend, infos, pinfos, uu},
  If[! FileExistsQ[path] || DirectoryQ[path], Return[iNBEFail["FileNotFound", "ファイルがありません。"]]];
  bytes = iNBEReadFileBytes[path];
  If[! ByteArrayQ[bytes], Return[iNBEFail["ReadFailed", "ファイルを読めませんでした (ほかのプロセスが書いている途中かもしれません)。"]]];
  (* FE が書く .nb は ASCII (ASCII でない文字は 16 進の符号で書かれる)。カーネルが書いた UTF-8 のファイルも読めるようにする *)
  text = Quiet @ Check[ByteArrayToString[bytes, "UTF-8"], $Failed];
  If[! StringQ[text], text = ByteArrayToString[bytes, "ISO8859-1"]];
  (* 置物の印が無いファイルは、式にしない (大きいノートブックを読み込まない) *)
  If[! StringContainsQ[text, "\"NBEnc\""], Return[<|"Status" -> "OK", "Count" -> 0, "Cells" -> {}, "DuplicateUUIDs" -> {}|>]];
  (* FE は Windows で行末を CR LF で書き、長い文字列を「\ + 行末」で折り返す (暗号文の Base64・ハッシュ・長い説明)。
     ToExpression は CR LF のままだと LF を文字列の中に残す: 暗号文に改行が入り、確かめが DigestMismatch になる
     (2026-12-05 に隠れた FE で実測)。式にする前に行末を LF にそろえる。文字列の中の本物の CR は、FE が \r と書くので変わらない *)
  text = StringReplace[text, "\r\n" -> "\n"];
  (* Check で包まない (iNBEHeldNotebook と同じ。記号の名前の重なりの警告で失敗にしない。文書 16 の 11.37 節) *)
  held = Quiet[ToExpression[text, InputForm, HoldComplete]];
  (* 先頭と末尾の注釈の行は Null として並ぶ (HoldComplete[Null, Notebook[...], Null] の形)。Notebook が 1 つあればよい *)
  If[! MatchQ[held, HoldComplete[___, _Notebook, ___]], Return[iNBEFail["NotANotebook", "ノートブックの式として読めませんでした。"]]];
  hcs = Cases[held, c : Cell[___, Rule[TaggingRules, _], ___] :> HoldComplete[c], Infinity];
  all = DeleteCases[
    Function[hc, With[{t = iNBEHeldTagging[hc]},
      If[t === None, None,
        With[{c = iNBEWithTimes[Cell["", iNBEHeldStyle[hc], TaggingRules -> t], iNBEHeldTimes[hc]]},
          If[SourceVaultNBEncPlaceholderQ[c] || SourceVaultNBEncPendingQ[c], c, None]]]]] /@ hcs, None];
  (* 保留の置物 (D9) は暗号文を持たないので、"Cells"・"Count" には入れない (索引・復号の側が、暗号文のある置物だけを受け取る)。
     閉じたファイルに残った保留の置物は、中身がどこにも無い。"Pending" に分けて返す *)
  cells = Select[all, SourceVaultNBEncPlaceholderQ];
  pend = Select[all, SourceVaultNBEncPendingQ];
  {infos, pinfos} = Function[cs, If[TrueQ[OptionValue["IncludeCells"]],
    MapThread[Append[#1, "Cell" -> #2] &, {SourceVaultNBEncCellInfo /@ cs, cs}],
    SourceVaultNBEncCellInfo /@ cs]] /@ {cells, pend};
  (* 1 件ずつ引く: Lookup[{}, key, 既定] は空の規則の一覧と読まれて既定の値をそのまま返す (保留の置物だけのファイル) *)
  uu = Lookup[#, "CellUUID", Missing[]] & /@ infos;
  <|"Status" -> "OK", "Count" -> Length[infos], "Cells" -> infos, "DuplicateUUIDs" -> Keys[Select[Counts[uu], # > 1 &]],
    "NotebookPrivate" -> iNBEHeldNotebookPrivateQ[held], "Pending" -> pinfos|>];
SourceVaultNBEncFileCells[___] := iNBEFail["BadArguments", "SourceVaultNBEncFileCells[path] の形で渡してください。"];

(* ------------------------------------------------------------
   メモリの表と、ノートブック単位の期間 (Inc3。文書 16 の 5.3〜5.5 節、所有者の決定 D2・D8)

   $iNBEMem      表の鍵 (CellUUID と表示の手がかり) → <|"Cell" -> 復号した Cell 式, "Kind" -> "Decoded" | "Pending",
                 "Notebooks" -> {持ち主のノートブック ..}, "Bytes", "At"|>
   $iNBESessions ノートブック → <|"Id", "OpenedAt", "OpenedAtUTC", "LastUse", "LastProbeAt", "Method", "KeyName"|>

   - 平文があるのは、このカーネルのメモリだけ。ノートブックの式・ファイルには置物しか無い (N1)。
     秘密鍵は持たない (SourceVaultAtRestDecodeBytes が、復号に使ってすぐ捨てる)。
   - 期間はノートブックごと。最長 2 時間・使わない 30 分・画面ロック・スリープ・ノートブックを閉じたとき・施錠の操作で終わる (D8)。
     終わると、そのノートブックのセルの中身 (保留の置物の中身も) を表から消し、$SourceVaultNBEncEpoch を進める。
   - 「使った」に数えるのは、解錠の操作と、後の段 (評価の終わり・編集) が呼ぶ iNBETouch だけ。表示の描き直しは数えない
     (読んでいるだけで 30 分たてば錠に戻る)。
   - 時刻の上限は 20 秒ごとのタスクで閉じる。タスクからは FE もプロセスの一覧も読まない (割り込みで外のプロセスを走らせない)。
     画面ロック・スリープ・ノートブックを閉じたことは、主リンクの呼び出し (解錠・状態・後の段の評価の終わり) のときに確かめる。
     タスクが 2 分より長く回らなかったとき (スリープか、カーネルが止まっていた) は、確かめずに全部閉じる (閉じる側に倒す)。
   - 同じ暗号文 (同じ CellUUID・同じハッシュ) を持つ写しのノートブックは、表の同じ項目を使う。片方を施錠しても、
     もう片方の期間が続いていれば消さない。
   ------------------------------------------------------------ *)
If[! AssociationQ[$iNBESessions], $iNBESessions = <||>];
If[! AssociationQ[$iNBEMem], $iNBEMem = <||>];
If[! AssociationQ[$iNBEBarState], $iNBEBarState = <||>];   (* ノートブック → <|"Encrypted", "Pending"|> (主リンクで数えた数。バーの表示が引く) *)
If[! AssociationQ[$iNBEDrawn], $iNBEDrawn = <||>];         (* 大きいセルを「描く」と押した項目 *)
If[! AssociationQ[$iNBEEdits], $iNBEEdits = <||>];         (* Inc5: 編集の窓 (NotebookObject) → <|"Source", "SourcePath", "Mode", "CellUUID", "Digest", ...|> *)
(* Inc5c (2026-12-11): × で閉じた編集の窓の、反映していない中身。番号 → 窓の記録 + "Cells" (窓のセル)・"ClosedAt"。カーネルのメモリだけに置き、
   ファイル・記録には書かない。閉じてから $iNBEEditRescueSeconds 秒で消す。施錠でも消える *)
If[! AssociationQ[$iNBEEditRescued], $iNBEEditRescued = <||>];
If[! IntegerQ[$iNBEEditRescueSeq], $iNBEEditRescueSeq = 0];
(* × のフックの呼び出しの控え (新しい 20 件): 時刻・主リンクか・先読みか・結果の名前・拾ったセルの数だけ。所有者の FE で、
   フックがカーネルに届いたか・窓がまだ読めたかを見分けるため *)
If[! ListQ[$iNBEEditCloseCalls], $iNBEEditCloseCalls = {}];
(* 反映の呼び出しの控え (新しい 20 件): 時刻・主リンクか・結果の名前だけ (中身・セルの id は持たない)。所有者の FE で、保存のキーが
   フックに届いたか・どのリンクで走ったかを見分けるため (2026-12-09 の Inc5 の確かめで、Ctrl+S が何も起こさなかった) *)
If[! ListQ[$iNBEReflectCalls], $iNBEReflectCalls = {}];
If[! ValueQ[$iNBESweepTask], $iNBESweepTask = None];
If[! ValueQ[$iNBELastTickAt], $iNBELastTickAt = None];
(* 試験 (Memory の鍵ストア) だけが使う継ぎ目: 時計のずれ・知らせの窓・確認の窓 *)
If[! ValueQ[$iNBETestClockSkew], $iNBETestClockSkew = 0];
If[! ValueQ[$iNBENotify], $iNBENotify = Automatic];
If[! ValueQ[$iNBEConfirm], $iNBEConfirm = Automatic];
$iNBESessionCaps = <|"MaxSeconds" -> 7200, "IdleSeconds" -> 1800|>;   (* 2026-12-04 所有者の決定 D8 (文書 13 の 14.1 節の決定 2 と同じ数字) *)
$iNBEEditRescueSeconds = 1800;   (* Inc5c: × で閉じた編集の窓の中身を残す長さ (使わないと閉じる長さと同じ 30 分) *)
$iNBESweepSeconds = 20;
$iNBESweepGapSeconds = 120;
$iNBEProbeSeconds = 120;
$iNBEBarTag = "SourceVaultNBEncBar";
If[! IntegerQ[$SourceVaultNBEncDisplayMaxBytes], $SourceVaultNBEncDisplayMaxBytes = 1000000];

iNBESeamQ[] := NBAccess`$NBCredentialBackend === "Memory";
iNBESkew[] := If[iNBESeamQ[] && NumericQ[$iNBETestClockSkew], $iNBETestClockSkew, 0];
iNBENowAbs[] := AbsoluteTime[] + iNBESkew[];
(* ノートブックの身元: 開いているノートブックの NotebookObject。文字列は、FE に依らない呼び出し (試験) のための名前 *)
iNBEKeyQ[k_] := MatchQ[k, _NotebookObject | _String];

iNBEMemKey[uuid_String, hint_String] := uuid <> "|" <> If[StringStartsQ[hint, "Pending:"], "Pending", hint];
iNBEMemKeyOfCell[c_Cell] := With[{e = iNBERaw[c]}, iNBEMemKey[ToString @ Lookup[e, "CellUUID", ""], iNBEHintOfRec[e]]];

(* 記録に残す身元は、パスのハッシュの先頭だけ (ノートブックの名前を記録に書かない) *)
iNBEHash16[s_String] := StringTake[ToLowerCase[Hash[s, "SHA256", "HexString"]], 16];
iNBENotebookId[nb_NotebookObject] := With[{f = Quiet @ Check[NotebookFileName[nb], $Failed]}, If[StringQ[f], "nb:" <> iNBEHash16[f], "nb:unsaved"]];
iNBENotebookId[s_String] := "nb:" <> iNBEHash16[s];
iNBENotebookId[_] := "nb:unknown";

iNBEJournal[rec_Association] := Quiet @ Check[
  If[Length[DownValues[SourceVault`AtRestPrivate`iATJournal]] > 0,
    SourceVault`AtRestPrivate`iATJournal[SourceVault`AtRestPrivate`iATUnlockLog[],
      Join[<|"At" -> SourceVault`AtRestPrivate`iATNowIso[]|>, rec, <|"Machine" -> SourceVault`AtRestPrivate`iATMachine[]|>]]], Null];

iNBEExpiryReason[key_] := With[{s = Lookup[$iNBESessions, key, None], now = iNBENowAbs[]},
  Which[
    ! AssociationQ[s], None,
    now - s["OpenedAt"] > $iNBESessionCaps["MaxSeconds"], "MaxReached",
    now - s["LastUse"] > $iNBESessionCaps["IdleSeconds"], "Idle",
    True, None]];
(* 時刻だけで見る (表示の関数からも呼ぶので、FE もプロセスも読まない) *)
iNBESessionLiveQ[key_] := AssociationQ[Lookup[$iNBESessions, key, None]] && iNBEExpiryReason[key] === None;

iNBEMemOwned[key_] := Select[$iNBEMem, MemberQ[#["Notebooks"], key] &];
iNBEMemLiveQ[k_String] := With[{e = Lookup[$iNBEMem, k, None]}, AssociationQ[e] && AnyTrue[e["Notebooks"], iNBESessionLiveQ]];

iNBESessionInfo[key_] := With[{s = $iNBESessions[key], now = iNBENowAbs[], mine = iNBEMemOwned[key]},
  <|"Notebook" -> key, "Id" -> s["Id"], "Cells" -> Count[mine, e_ /; e["Kind"] === "Decoded"], "Pending" -> Count[mine, e_ /; e["Kind"] === "Pending"],
    "OpenedAt" -> s["OpenedAtUTC"], "Method" -> s["Method"],
    "ExpiresInSeconds" -> Max[0, Round[Min[s["LastUse"] + $iNBESessionCaps["IdleSeconds"], s["OpenedAt"] + $iNBESessionCaps["MaxSeconds"]] - now]]|>];

(* 期間を閉じる: そのノートブックの中身を表から消す (ほかの期間も持っている項目は残す)。記録に残すのは身元のハッシュと数だけ *)
iNBESessionClose[key_, reason_String] := Module[{s = Lookup[$iNBESessions, key, None], mine, nDec, nPend},
  If[! AssociationQ[s], Return[False]];
  mine = iNBEMemOwned[key];
  nDec = Count[mine, e_ /; e["Kind"] === "Decoded"]; nPend = Count[mine, e_ /; e["Kind"] === "Pending"];
  $iNBEMem = DeleteCases[
    Map[Function[e, If[MemberQ[e["Notebooks"], key], Append[e, "Notebooks" -> DeleteCases[e["Notebooks"], key]], e]], $iNBEMem],
    e_ /; e["Notebooks"] === {}];
  $iNBEDrawn = KeyTake[$iNBEDrawn, Keys[$iNBEMem]];
  $iNBESessions = KeyDrop[$iNBESessions, key];
  iNBEJournal[<|"Event" -> "Closed", "Kind" -> "Notebook", "Reason" -> reason, "Notebook" -> s["Id"], "OpenedAt" -> s["OpenedAtUTC"],
    "Method" -> s["Method"], "Cells" -> nDec, "PendingDropped" -> nPend|>];
  $SourceVaultNBEncEpoch++;
  iNBEDisarmSweep[];
  True];

iNBESessionProbe[] := If[Length[DownValues[SourceVault`AtRestPrivate`iATSessionProbe]] > 0,
  Replace[Quiet @ Check[SourceVault`AtRestPrivate`iATSessionProbe[], <||>], Except[_Association] -> <||>], <||>];

(* 終わった期間を閉じる。probeQ が True (主リンクからだけ) なら、画面ロック・スリープ・ノートブックを閉じたことも確かめる *)
iNBESweep[probeQ_ : False] := Module[{now = iNBENowAbs[], pr = None, open = None, closed = 0},
  Scan[Function[key, Module[{s = Lookup[$iNBESessions, key, None], why},
      If[AssociationQ[s],
        why = iNBEExpiryReason[key];
        If[why === None && TrueQ[probeQ],
          If[now - s["LastProbeAt"] >= $iNBEProbeSeconds,
            If[pr === None, pr = iNBESessionProbe[]];
            $iNBESessions[key, "LastProbeAt"] = now;
            why = Which[
              TrueQ[Lookup[pr, "Locked", False]], "ScreenLocked",
              NumericQ[Lookup[pr, "LastSleepAt", Missing[]]] && pr["LastSleepAt"] > s["OpenedAt"], "Slept",
              True, None]];
          If[why === None && Head[key] === NotebookObject,
            If[open === None, open = Quiet @ Check[Notebooks[], $Failed]];
            If[ListQ[open] && ! MemberQ[open, key], why = "NotebookClosed"]]];
        If[why =!= None, iNBESessionClose[key, why]; closed++]]]], Keys[$iNBESessions]];
  (* 閉じたノートブックの数 (バーの表示用) と、閉じた編集の窓 (Inc5。× で閉じたもの) を残さない *)
  If[TrueQ[probeQ] && open === None && (AnyTrue[Keys[$iNBEBarState], MatchQ[#, _NotebookObject] &] || Length[$iNBEEdits] > 0),
    open = Quiet @ Check[Notebooks[], $Failed]];
  If[ListQ[open], $iNBEBarState = KeySelect[$iNBEBarState, ! MatchQ[#, _NotebookObject] || MemberQ[open, #] &]];
  If[ListQ[open] && Length[$iNBEEdits] > 0, $iNBEEdits = KeySelect[$iNBEEdits, MemberQ[open, #] &]];
  (* Inc5c: × で閉じた編集の窓の中身は、時間で消す。主リンクからは、元のノートを開き直したノート (同じファイル) へつなぎ替える *)
  If[Length[$iNBEEditRescued] > 0, iNBERescueSweep[now, TrueQ[probeQ], open]];
  iNBEDisarmSweep[];
  closed];

(* タスクの入口。回る間隔が大きく空いたら (スリープか、カーネルが止まっていた)、確かめずに全部閉じる *)
iNBESweepTick[] := Module[{now = iNBENowAbs[], gap},
  gap = NumericQ[$iNBELastTickAt] && now - $iNBELastTickAt > $iNBESweepGapSeconds;
  $iNBELastTickAt = now;
  If[gap, Scan[iNBESessionClose[#, "Suspended"] &, Keys[$iNBESessions]]];
  iNBESweep[False];];

iNBEArmSweep[] := If[TrueQ[$Notebooks] && ! iNBESeamQ[] && $iNBESweepTask === None && (Length[$iNBESessions] > 0 || Length[$iNBEEditRescued] > 0),
  $iNBELastTickAt = iNBENowAbs[];
  $iNBESweepTask = Quiet @ Check[SessionSubmit[ScheduledTask[Quiet @ Check[iNBESweepTick[], Null], $iNBESweepSeconds]], None]];
iNBEDisarmSweep[] := If[Length[$iNBESessions] === 0 && Length[$iNBEEditRescued] === 0 && $iNBESweepTask =!= None,
  Quiet @ Check[TaskRemove[$iNBESweepTask], Null]; $iNBESweepTask = None; $iNBELastTickAt = None];

(* 期間を作る・延ばす。fresh が True (セキュリティキーで開き直した) なら、最長の時間も数え直す。
   since は、キーに触れずに開いたとき (ほかのノートブックの期間が持っている中身を使う・広い解錠の鍵を使う) の、もとの認証の時刻。
   最長の時間はそこから数える (キーに触れた時刻より後ろへ、中身の寿命を延ばさない)。"OpenedAtUTC" は、この期間を作った時刻 *)
iNBESessionEnsure[key_, method_String, keyName_, fresh_ : False, since_ : Automatic] := Module[{now = iNBENowAbs[], s = Lookup[$iNBESessions, key, None]},
  If[AssociationQ[s] && ! iNBESessionLiveQ[key], iNBESessionClose[key, iNBEExpiryReason[key]]; s = None];
  If[! AssociationQ[s],
    $iNBESessions[key] = <|"Id" -> iNBENotebookId[key], "OpenedAt" -> If[NumericQ[since], Min[now, since], now], "OpenedAtUTC" -> iNBENowUTC[],
      "LastUse" -> now, "LastProbeAt" -> now, "Method" -> method, "KeyName" -> keyName|>;
    Return["Opened"]];
  If[TrueQ[fresh],
    $iNBESessions[key] = Join[s, <|"OpenedAt" -> now, "OpenedAtUTC" -> iNBENowUTC[], "Method" -> method, "KeyName" -> keyName|>]];
  $iNBESessions[key, "LastUse"] = now;
  If[TrueQ[fresh], "Renewed", "Touched"]];

(* もとの認証の時刻: 表の項目 ks を持っている生きた期間のうち、いちばん早く始まったもの *)
iNBEMemSince[ks_List] := With[{ts = Flatten[Function[k, With[{e = Lookup[$iNBEMem, k, None]},
      If[AssociationQ[e], Lookup[Lookup[$iNBESessions, #, <||>], "OpenedAt", Nothing] & /@ Select[e["Notebooks"], iNBESessionLiveQ], {}]]] /@ ks]},
  If[ts === {}, Automatic, Min[ts]]];
(* 広い解錠 (SourceVaultAtRestUnlock[]) が始まった時刻。atrest の時計はずらさないので、こちらの時計に合わせる *)
iNBELeaseSince[] := With[{l = SourceVault`AtRestPrivate`$iATLease},
  If[AssociationQ[l] && NumericQ[Lookup[l, "OpenedAt", None]], l["OpenedAt"] + iNBESkew[], Automatic]];
iNBEEarliest[ts_List] := With[{n = Select[ts, NumericQ]}, If[n === {}, Automatic, Min[n]]];

(* そのノートブックを「使った」と数える (後の段の評価の終わり・編集の操作から呼ぶ)。期間が無ければ何もしない *)
iNBETouch[key_] := If[iNBESessionLiveQ[key], $iNBESessions[key, "LastUse"] = iNBENowAbs[]; True, False];

(* 置物 ph (暗号文を持つ置物か、保留の置物) の中身 content を表に入れる。期間は呼び出し側が先に作る *)
iNBEMemPut[key_, ph_Cell, content_Cell] := Module[{k = iNBEMemKeyOfCell[ph], old, e = iNBERaw[ph]},
  old = Lookup[$iNBEMem, k, None];
  (* PL・出どころ・元のスタイルは置物の平文の側の写し (Inc5: 置物の実行が評価の透かしに PL を記録し、編集の窓が見出しに使う) *)
  $iNBEMem[k] = <|"Cell" -> content, "Kind" -> If[SourceVaultNBEncPendingQ[ph], "Pending", "Decoded"],
    "Notebooks" -> Union[If[AssociationQ[old], old["Notebooks"], {}], {key}], "Bytes" -> ByteCount[content], "At" -> iNBENowAbs[],
    "PL" -> With[{p = Lookup[e, "PrivacyLevel", 1.0]}, If[NumericQ[p], N[p], 1.0]], "Origin" -> Lookup[e, "PLOrigin", None],
    "Style" -> Lookup[e, "OriginalStyle", None]|>;
  k];
iNBEMemAddOwner[k_String, key_] := With[{e = Lookup[$iNBEMem, k, None]},
  If[AssociationQ[e] && ! MemberQ[e["Notebooks"], key], $iNBEMem[k] = Append[e, "Notebooks" -> Append[e["Notebooks"], key]]];];

(* 評価が作った中身を表に入れる入口 (Inc4 の評価の終わりが使う): セキュリティキーは要らない (カーネルが今作った中身)。
   期間が無ければ作る ("Evaluation")。ph は、その中身の代わりにノートブックに置く置物・保留の置物 *)
(* Inc5: 編集の窓の反映も同じ入口を使う (method "Edit"。所有者が今その窓に書いた中身を、カーネルが FE から受け取ったもの) *)
iNBERemember[key_, ph_Cell, content_Cell, method_String : "Evaluation"] := Module[{st},
  If[! iNBEKeyQ[key] || ! (SourceVaultNBEncPlaceholderQ[ph] || SourceVaultNBEncPendingQ[ph]), Return[$Failed]];
  st = iNBESessionEnsure[key, method, Null];
  iNBEMemPut[key, ph, content];
  If[st === "Opened",
    iNBEJournal[<|"Event" -> "Opened", "Kind" -> "Notebook", "Method" -> method, "Notebook" -> $iNBESessions[key]["Id"], "Cells" -> 1|>]];
  $SourceVaultNBEncEpoch++;
  iNBEArmSweep[];
  iNBEMemKeyOfCell[ph]];

(* 解錠の核 (FE に依らない): cells はそのノートブックの置物・保留の置物の Cell 式 *)
(* Inc3 (11.4 節の表の 4・6.4 節): 解錠で復号したセルのうち、索引 I3 に断片の無いものの断片を書く。
   断片は公開鍵で書くのでキーに触れない。索引の部品が無い・鍵の組 nbindex の準備ができていないときは書かない (平文はどこにも書かない) *)
iNBEUnlockShards[phs_List, plains_List] := Module[{c = <|"Written" -> 0, "Exists" -> 0, "Failed" -> 0|>, s},
  If[Length[DownValues[SourceVault`SourceVaultNBIndexWriteShard]] === 0, Return[Missing["NoIndex"]]];
  If[! TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ["nbindex"], False]], Return[Missing["NotReady"]]];
  MapThread[Function[{ph, pl}, If[MatchQ[pl, _Cell],
    s = iNBEWriteShard[pl, ph];
    Which[s === "Written", c["Written"]++, s === "Exists", c["Exists"]++, True, c["Failed"]++]]], {phs, plains}];
  c];

iNBEUnlockCells[key_, cells_List, desc_, askAgain_ : False] := Module[
  {phs, pend, lost, need, have, r, out, firstFail, st, fresh, method, idx},
  iNBESweep[True];
  phs = Select[cells, SourceVaultNBEncPlaceholderQ];
  pend = Select[cells, SourceVaultNBEncPendingQ];
  lost = Count[pend, c_ /; ! iNBEMemLiveQ[iNBEMemKeyOfCell[c]]];
  If[phs === {},
    Return[<|"Status" -> "NoEncryptedCells", "Cells" -> 0, "Decoded" -> 0, "Failed" -> 0, "Pending" -> Length[pend], "PendingLost" -> lost|>]];
  (* すでに表にあるもの (このノートブックの期間か、同じ暗号文を持つ写しの期間) は、復号し直さない *)
  have = Select[phs, iNBEMemLiveQ[iNBEMemKeyOfCell[#]] &];
  need = Select[phs, ! iNBEMemLiveQ[iNBEMemKeyOfCell[#]] &];
  If[need === {},
    st = iNBESessionEnsure[key, "Memory", Null, False, iNBEMemSince[iNBEMemKeyOfCell /@ have]];
    Scan[iNBEMemAddOwner[iNBEMemKeyOfCell[#], key] &, have];
    If[st === "Opened",
      iNBEJournal[<|"Event" -> "Opened", "Kind" -> "Notebook", "Method" -> "Memory", "Notebook" -> $iNBESessions[key]["Id"], "Cells" -> Length[have]|>];
      $SourceVaultNBEncEpoch++; iNBEArmSweep[]];
    Return[<|"Status" -> "AlreadyUnlocked", "Cells" -> Length[phs], "Decoded" -> 0, "Failed" -> 0, "Pending" -> Length[pend], "PendingLost" -> lost,
      "ExpiresInSeconds" -> iNBESessionInfo[key]["ExpiresInSeconds"]|>]];
  r = SourceVaultNBEncDecodeCells[need, "Purpose" -> "nbcell-read", "Description" -> desc, "AskAgain" -> TrueQ[askAgain]];
  If[! AssociationQ[r], Return[If[FailureQ[r], r, iNBEFail["DecodeFailed", "復号できませんでした。"]]]];
  out = r["Cells"];
  If[r["Decoded"] === 0,
    firstFail = FirstCase[out, _Failure, None];
    Return[If[FailureQ[firstFail], firstFail, iNBEFail["DecodeFailed", "復号できませんでした。"]]]];
  method = Replace[r["Method"], Except[_String] -> "Store"];
  fresh = StringContainsQ[method, "Key"];
  (* キーに触れずに開いた分 (広い解錠の鍵・表にあった中身) は、もとの認証の時刻から数える *)
  st = iNBESessionEnsure[key, method, r["KeyName"], fresh,
    If[fresh, Automatic, iNBEEarliest[{If[method === "Lease", iNBELeaseSince[], Automatic], iNBEMemSince[iNBEMemKeyOfCell /@ have]}]]];
  MapThread[If[MatchQ[#2, _Cell], iNBEMemPut[key, #1, #2]] &, {need, out}];
  Scan[iNBEMemAddOwner[iNBEMemKeyOfCell[#], key] &, have];
  iNBEJournal[<|"Event" -> Switch[st, "Opened", "Opened", "Renewed", "Renewed", _, "Extended"], "Kind" -> "Notebook", "Method" -> method, "Key" -> r["KeyName"],
    "Notebook" -> $iNBESessions[key]["Id"], "Cells" -> Length[have] + r["Decoded"], "Failed" -> r["Failed"]|>];
  $SourceVaultNBEncEpoch++;
  iNBEArmSweep[];
  (* 表示を先に戻してから (上の $SourceVaultNBEncEpoch++)、索引の欠けを埋める *)
  idx = iNBEUnlockShards[need, out];
  <|"Status" -> If[r["Failed"] === 0, "Unlocked", "Partial"], "Cells" -> Length[phs], "Decoded" -> r["Decoded"], "Failed" -> r["Failed"],
    "Reasons" -> r["Reasons"], "Pending" -> Length[pend], "PendingLost" -> lost, "Method" -> method,
    "ExpiresInSeconds" -> iNBESessionInfo[key]["ExpiresInSeconds"], "Index" -> idx|>];

(* Inc5: 施錠の操作は、そのノートの編集の窓も閉じる (窓の平文も消える)。バーのボタンからは、反映していない編集が失われることを先に尋ねる。
   閉じた窓の数は、窓があったときだけ "EditWindowsClosed" に返す *)
(* Inc5c: × で閉じた編集の窓の中身 (カーネルのメモリだけ) も消す。窓と同じく、消す前に尋ねる。消した数は "RescueDropped" に返す *)
iNBELockKey[key_, confirm_ : False] := Module[{mine, nDec, nPend, eds = iNBEEditWindowsOf[key], resc = iNBERescuedOf[key], closed, dropped},
  If[! AssociationQ[Lookup[$iNBESessions, key, None]],
    If[eds === {} && resc === {}, Return[<|"Status" -> "NotUnlocked", "Cells" -> 0, "PendingDropped" -> 0|>]];
    If[TrueQ[confirm] && ! iNBEConfirmEdits[Length[eds], Length[resc]],
      Return[Join[<|"Status" -> "Kept", "Cells" -> 0, "Pending" -> 0, "EditWindows" -> Length[eds]|>, If[resc === {}, <||>, <|"Rescued" -> Length[resc]|>]]]];
    dropped = iNBERescueDrop[resc, "Locked"];
    Return[Join[<|"Status" -> "NotUnlocked", "Cells" -> 0, "PendingDropped" -> 0, "EditWindowsClosed" -> iNBEEditCloseWindows[eds]|>,
      If[resc === {}, <||>, <|"RescueDropped" -> dropped|>]]]];
  mine = iNBEMemOwned[key];
  nDec = Count[mine, e_ /; e["Kind"] === "Decoded"]; nPend = Count[mine, e_ /; e["Kind"] === "Pending"];
  (* 保留の置物の中身は、施錠すると消える (ファイルに無い)。バーのボタンからは、消す前に尋ねる *)
  If[TrueQ[confirm] && nPend > 0 && ! iNBEConfirmDrop[nPend], Return[<|"Status" -> "Kept", "Cells" -> nDec, "Pending" -> nPend|>]];
  If[TrueQ[confirm] && (eds =!= {} || resc =!= {}) && ! iNBEConfirmEdits[Length[eds], Length[resc]],
    Return[Join[<|"Status" -> "Kept", "Cells" -> nDec, "Pending" -> nPend, "EditWindows" -> Length[eds]|>, If[resc === {}, <||>, <|"Rescued" -> Length[resc]|>]]]];
  iNBESessionClose[key, "Owner"];
  closed = iNBEEditCloseWindows[eds];
  dropped = iNBERescueDrop[resc, "Locked"];
  Join[<|"Status" -> "Locked", "Cells" -> nDec, "PendingDropped" -> nPend|>, If[eds === {}, <||>, <|"EditWindowsClosed" -> closed|>],
    If[resc === {}, <||>, <|"RescueDropped" -> dropped|>]]];

(* 窓は SourceVault_autotrigger.wl の共通の窓 (幅 560 で折り返す・Esc は「やめる」。文書 16 の 11.32.14 節)。
   autotrigger が読まれていないと評価されずに残り、TrueQ で「やめる」になる *)
iNBEConfirmDrop[n_Integer] := If[iNBESeamQ[] && $iNBEConfirm =!= Automatic, TrueQ[$iNBEConfirm[n]],
  TrueQ[Quiet @ Check[SourceVault`Private`iSVChoiceWindow[
    "保存されていない機密セルが " <> ToString[n] <> " 個あります。\n閉じると、その中身は消えます (暗号化できなかったので、ファイルにはありません)。" <>
    "入力セルをもう一度評価すれば作り直せます。\n\n閉じますか?", {"閉じる" -> True, "やめる" -> False}, WindowTitle -> "SourceVault: 機密セル"], False]]];

(* ボタンから呼んだときに、結果を黙って捨てない (取消は所有者が選んだことなので知らせない) *)
iNBENotifyResult[r_] := Module[{msg},
  msg = Which[
    FailureQ[r] && First[r] === "AtRestDeclined", None,
    FailureQ[r], ToString @ Lookup[r[[2]], "MessageTemplate", "機密セルを開けませんでした。"],
    ! AssociationQ[r], None,
    r["Status"] === "Partial",
      "機密セル " <> ToString[r["Cells"]] <> " 個のうち " <> ToString[r["Failed"]] <> " 個を開けませんでした (" <>
        StringRiffle[KeyValueMap[ToString[#1] <> " " <> ToString[#2] <> " 個" &, Lookup[r, "Reasons", <||>]], "、"] <> ")。",
    r["Status"] === "NoEncryptedCells", "このノートブックに、暗号化したセルはありません。",
    True, None];
  If[StringQ[msg],
    If[iNBESeamQ[] && $iNBENotify =!= Automatic, $iNBENotify[msg], Quiet @ Check[MessageDialog[msg, WindowTitle -> "SourceVault: 機密セル"], Null]]];];

(* ------------------------------------------------------------
   開いているノートブックから読む (FE。主リンクの評価からだけ呼ぶ)
   ------------------------------------------------------------ *)
(* セルの読みは NBAccess の公開 API を通す (rules/10。セルは NBAccess のセルの番号で指す) *)
iNBENotebookOpenQ[nb_NotebookObject] := MemberQ[Replace[Quiet @ Check[Notebooks[], {}], Except[_List] -> {}], nb];

(* 置物の目印が付いたセルの番号。閉じたノートブックは $Failed。
   NBAccess はセルの並びを覚えているので、番号を取る前に捨てさせる (番号と読むセルがずれないように) *)
iNBENotebookTaggedIndices[nb_NotebookObject] := If[! iNBENotebookOpenQ[nb], $Failed,
  Quiet @ Check[NBAccess`NBInvalidateCellsCache[nb]; NBAccess`NBCellIndicesByTag[nb, $iNBECellTag], $Failed]];

(* 置物の目印が付いたセルの Cell 式 (暗号文ごと読む。解錠のときだけ) *)
iNBENotebookTagged[nb_NotebookObject] := Module[{idx = iNBENotebookTaggedIndices[nb], exprs},
  If[! ListQ[idx], Return[$Failed]];
  exprs = Quiet @ Check[NBAccess`NBCellRead[nb, #] & /@ idx, $Failed];
  If[ListQ[exprs], Cases[exprs, _Cell], $Failed]];

(* 数えるだけのとき: 暗号文 (大きい) を FE から読まず、小さい項目だけを読む *)
iNBENotebookTagInfo[nb_NotebookObject] := Module[{idx = iNBENotebookTaggedIndices[nb], get},
  If[! ListQ[idx], Return[$Failed]];
  get[i_, k_String] := Quiet[NBAccess`NBCellGetTaggingRule[nb, i, {"SourceVault", "NBEnc", k}]];
  DeleteCases[Function[i, Module[{u = get[i, "CellUUID"], d},
      If[! StringQ[u], None,
        d = get[i, "PayloadDigest"];
        Which[
          StringQ[d], <|"CellUUID" -> u, "Kind" -> "Encrypted", "MemKey" -> iNBEMemKey[u, iNBEHintOfDigest[d]]|>,
          get[i, "State"] === "Pending",
            With[{rs = get[i, "PendingReason"]},
              <|"CellUUID" -> u, "Kind" -> "Pending", "MemKey" -> iNBEMemKey[u, "Pending:"], "Reason" -> If[iNBEReasonTagQ[rs], rs, "Other"]|>],
          True, None]]]] /@ idx, None]];

iNBENotebookTitle[nb_NotebookObject] := Module[{t = Quiet @ Check[CurrentValue[nb, WindowTitle], $Failed], f},
  If[StringQ[t] && StringTrim[t] =!= "", Return[StringTake[t, UpTo[80]]]];
  f = Quiet @ Check[NotebookFileName[nb], $Failed];
  If[StringQ[f], StringTake[FileNameTake[f], UpTo[80]], "無題"]];

iNBESetBarState[key_, st0_Association] := With[{st = If[KeyExistsQ[st0, "Unsealed"], st0,
      (* Inc5b: 置物を数える書き手は「宣言したが暗号化できていないセル」の数を知らないので、前の数を残す *)
      Join[st0, KeyTake[Lookup[$iNBEBarState, key, <||>], {"Unsealed"}]]]},
  If[Lookup[$iNBEBarState, key, None] =!= st, $iNBEBarState[key] = st; $SourceVaultNBEncEpoch++;]];

(* ------------------------------------------------------------
   解錠・施錠・状態 (公開の入口)
   ------------------------------------------------------------ *)
(* 置物の鍵の組 (TaggingRules の KeyGroup。無い・知らない名前は段 1 の nbcell として扱う) *)
iNBECellGroup[c_Cell] := With[{g = Lookup[iNBERaw[c], "KeyGroup", $iNBEGroup]}, If[MemberQ[$iNBEGroups, g], g, $iNBEGroup]];
(* 押された置物 (CellUUID) の鍵の組。見つからない・CellUUID を渡されていないときは None (ノート全部を開く) *)
iNBEPressedGroup[cells_List, uuid_String] := With[{c = SelectFirst[cells, SourceVaultNBEncPlaceholderQ[#] && Lookup[iNBERaw[#], "CellUUID", None] === uuid &, None]},
  If[Head[c] === Cell, iNBECellGroup[c], None]];
iNBEPressedGroup[_, _] := None;

Options[SourceVaultNBEncUnlock] = {"AskAgain" -> False, "Notify" -> False, "Cell" -> None};
SourceVaultNBEncUnlock[nb_NotebookObject, OptionsPattern[]] := Module[{cells, n, r, sel},
  cells = iNBENotebookTagged[nb];
  If[cells === $Failed,
    r = iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"],
    n = Count[cells, _?SourceVaultNBEncPlaceholderQ];
    (* 2026-12-12 (11.40 節): 段 2 の置物の [開く] からは、このノートの段 2 の置物だけを開く。段 2 は OS の鍵なので尋ねない
       (前は、どの置物のボタンもノートの全部を開いたので、段 1 のセルがあると段 2 のセルを読むだけでもセキュリティキーを求めた)。
       段 1 の置物の [開く] とバーの [開く] は、今までどおり全部 (段 1 があれば 1 回のタッチ) *)
    r = If[iNBEPressedGroup[cells, OptionValue["Cell"]] === $iNBEGroup2,
      sel = Select[cells, SourceVaultNBEncPlaceholderQ[#] && iNBECellGroup[#] === $iNBEGroup2 &];
      iNBEUnlockCells[nb, sel, "ノートブック「" <> iNBENotebookTitle[nb] <> "」の秘匿 2 の機密セル " <> ToString[Length[sel]] <> " 個", OptionValue["AskAgain"]],
      iNBEUnlockCells[nb, cells, "ノートブック「" <> iNBENotebookTitle[nb] <> "」の機密セル " <> ToString[n] <> " 個", OptionValue["AskAgain"]]];
    iNBESetBarState[nb, <|"Encrypted" -> n, "Pending" -> Count[cells, _?SourceVaultNBEncPendingQ]|>]];
  If[TrueQ[OptionValue["Notify"]], iNBENotifyResult[r]];
  r];
SourceVaultNBEncUnlock[___] := iNBEFail["BadArguments", "SourceVaultNBEncUnlock[nb] の形で、開いているノートブックを渡してください。"];

Options[SourceVaultNBEncLock] = {"Confirm" -> False};
(* Inc5: 期間の無いノートの編集の窓も閉じる (編集の窓の元のノートも数える)。閉じた窓があれば "EditWindowsClosed" に数を返す *)
SourceVaultNBEncLock[OptionsPattern[]] := Module[
  {rs = iNBELockKey[#, OptionValue["Confirm"]] & /@ Union[Keys[$iNBESessions], DeleteDuplicates[Lookup[Values[$iNBEEdits], "Source", {}]],
     DeleteDuplicates[Lookup[Values[$iNBEEditRescued], "Source", {}]]], ew},
  ew = Total[Lookup[#, "EditWindowsClosed", 0] & /@ rs];
  Join[<|"Status" -> If[AnyTrue[rs, #["Status"] === "Kept" &], "Kept", "Locked"], "Notebooks" -> Count[rs, a_ /; a["Status"] === "Locked"],
    "Cells" -> Total[Lookup[#, "Cells", 0] & /@ Select[rs, #["Status"] === "Locked" &]],
    "PendingDropped" -> Total[Lookup[#, "PendingDropped", 0] & /@ rs]|>, If[ew > 0, <|"EditWindowsClosed" -> ew|>, <||>]]];
SourceVaultNBEncLock[nb_NotebookObject, OptionsPattern[]] := iNBELockKey[nb, OptionValue["Confirm"]];
SourceVaultNBEncLock[___] := iNBEFail["BadArguments", "SourceVaultNBEncLock[nb] か SourceVaultNBEncLock[] の形で呼んでください。"];

SourceVaultNBEncStatus[] := (iNBESweep[True];
  <|"Sessions" -> (iNBESessionInfo /@ Select[Keys[$iNBESessions], iNBESessionLiveQ]), "Epoch" -> $SourceVaultNBEncEpoch, "Caps" -> $iNBESessionCaps|>);
SourceVaultNBEncStatus[nb_NotebookObject] := Module[{info, enc, pend, live, inMem, pendMem},
  iNBESweep[True];
  info = iNBENotebookTagInfo[nb];
  If[info === $Failed, Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  enc = Select[info, #["Kind"] === "Encrypted" &]; pend = Select[info, #["Kind"] === "Pending" &];
  live = iNBESessionLiveQ[nb];
  inMem = Count[enc, a_ /; iNBEMemLiveQ[a["MemKey"]]];
  pendMem = Count[pend, a_ /; iNBEMemLiveQ[a["MemKey"]]];
  iNBESetBarState[nb, <|"Encrypted" -> Length[enc], "Pending" -> Length[pend]|>];
  <|"State" -> Which[
      enc === {} && pend === {}, "NoEncryptedCells",
      enc =!= {} && inMem === Length[enc], "Unlocked",
      inMem > 0, "Partial",
      True, "Locked"],
    "Encrypted" -> Length[enc], "Unlocked" -> inMem, "Pending" -> Length[pend], "PendingInMemory" -> pendMem, "PendingLost" -> Length[pend] - pendMem,
    "ExpiresInSeconds" -> If[live, iNBESessionInfo[nb]["ExpiresInSeconds"], 0]|>];
SourceVaultNBEncStatus[___] := iNBEFail["BadArguments", "SourceVaultNBEncStatus[] か SourceVaultNBEncStatus[nb] の形で呼んでください。"];

(* ------------------------------------------------------------
   表示 (5.4 節)。割り込みの評価 (DynamicBox) から呼ばれるので、メモリの表と時刻を見るだけ:
   復号・FE の読み書き・窓を出すこと・外のプロセスを走らせることをしない
   ------------------------------------------------------------ *)
$iNBEShownBackground = RGBColor[1, 0.90, 0.90];   (* NBAccess`$NBConfidentialCellOpts と同じ薄い赤 *)
$iNBEWarnColor = RGBColor[0.75, 0.1, 0.1];
(* 帯と、表示の関数が自分で書く行 (施錠中・[描く]・保存されていない知らせ) の字体。BoxData の文字列は既定でコードの字体になり、
   数字と括弧が等幅で出た (2026-12-09 所有者の FE)。FE の標準の文の字体にそろえる。元のセルを見せる枠の中は、そのセルのスタイルのまま *)
iNBEUIText[x_] := Style[x, FontFamily -> "Source Sans Pro"];
$iNBEReasonText = <|
  "AtRestNotReady" -> "鍵の組 nbcell の準備ができていません",
  "AtRestNotPRF" -> "鍵の組 nbcell がセキュリティキーで守られていません",
  "AtRestVerifyFailed" -> "暗号化したあとの確かめに失敗しました",
  "TierMismatch" -> "鍵の組の秘匿の区分が合いません",
  "TooLarge" -> "セルが大きすぎます",
  "SerializeFailed" -> "セルをバイト列にできませんでした",
  "Other" -> "暗号化に失敗しました"|>;
iNBEReasonText[r_String] := Lookup[$iNBEReasonText, r, "暗号化できませんでした: " <> If[iNBEReasonTagQ[r], r, "?"]];
iNBEReasonText[_] := "暗号化できませんでした";

(* 元のセルの見た目: 中身と元のスタイルを、行内のセルとして描く。グループは縦に並べる。
   入力のセルは文字列の引用符を見せる。外側の Style[.., ShowStringCharacters -> False] (iNBEView) は「施錠中」などの UI の文のためだが、
   行内のセルにも効いて、入力の置物の "…" が引用符なしで出た (2026-12-09 に所有者の FE で。記号の引き算のように読める)。
   元のセルが自分で ShowStringCharacters を持っていれば、それに従う *)
$iNBEQuotedStyles = {"Input", "InputOnly", "Code"};
iNBEShownOpts[c_Cell] := Replace[Cases[List @@ Rest[c], HoldPattern[ShowStringCharacters -> v_] :> v],
  {{v_, ___} :> {ShowStringCharacters -> v}, {} :> If[MemberQ[$iNBEQuotedStyles, iNBECellStyle[c]], {ShowStringCharacters -> True}, {}]}];
iNBEShown[c_Cell] := With[{content = First[c, ""]},
  If[MatchQ[content, _CellGroupData],
    Column[iNBEShown /@ Cases[First[content, {}], _Cell], Spacings -> 0.4],
    RawBoxes[Cell[content, iNBECellStyle[c], Sequence @@ iNBEShownOpts[c]]]]];
iNBEShown[_] := "";

iNBEDraw[k_String] := (If[KeyExistsQ[$iNBEMem, k], $iNBEDrawn[k] = True; $SourceVaultNBEncEpoch++];);

iNBELockedView[] := iNBEUIText[Row[{Style["施錠中", GrayLevel[0.35]], "  ",
  Button["このノートの機密セルを開く", SourceVaultNBEncUnlock[ButtonNotebook[], "Notify" -> True], Method -> "Queued"]}]];
(* 2026-12-12 (11.40 節): 手がかりのある置物は、押した置物の CellUUID を渡す。段は押したときに主リンクで置物から読む
   (表示の関数は FE を読まないので、ここでは段を知らない。だから文字は段によらず「開く」にし、違いはポインタを載せた説明に書く)。
   右に [削除] (中身を開かずに消す。確認の窓のあと) *)
$iNBEOpenTip = "秘匿 2 のセルは、このノートの秘匿 2 のセルだけを尋ねずに開きます。秘匿 1 のセルは、このノートの機密セルを全部開きます (セキュリティキーに 1 回触れます)。";
$iNBEDeleteTip = "中身を開かずに、このセルを削除します (確認の窓が出ます)。ノートを保存すると、ファイルからも消えます。";
iNBELockedView[uuid_String, hint_String] := With[{u = uuid},
  iNBEUIText[Row[{Style["施錠中", GrayLevel[0.35]], "  ",
    Tooltip[Button["開く", SourceVault`SourceVaultNBEncUnlock[ButtonNotebook[], "Notify" -> True, "Cell" -> u], Method -> "Queued"], $iNBEOpenTip],
    "  ", iNBEDeleteButton[uuid, hint]}]]];
iNBEDeleteButton[uuid_String, hint_String] := With[{u = uuid, h = hint}, iNBEUIText[Tooltip[
  Button["削除", SourceVault`SourceVaultNBEncDeleteCell[ButtonNotebook[], u, h, "Confirm" -> True, "Notify" -> True], Method -> "Queued"], $iNBEDeleteTip]]];

(* 大きいセルは、押されるまで描かない (描き直しのたびに FE へ大きい箱を送らない) *)
(* Inc5: 復号した置物 (保留の置物でないもの) には、右に [編集] を出す (5.9 節)。edit は {uuid, hint}。押すと主リンクで編集の窓を開く *)
iNBEContentView[k_String, e_Association, edit_ : None] :=
  If[e["Bytes"] > $SourceVaultNBEncDisplayMaxBytes && ! TrueQ[Lookup[$iNBEDrawn, k, False]],
    With[{kk = k}, iNBEUIText[Row[{Style["大きいセルです (" <> ToString[e["Bytes"]] <> " バイト)。", GrayLevel[0.35]], "  ",
      Button["描く", iNBEDraw[kk], Method -> "Queued"]}]]],
    With[{fr = Framed[iNBEShown[e["Cell"]], Background -> $iNBEShownBackground, FrameStyle -> None, FrameMargins -> 4]},
      If[MatchQ[edit, {_String, _String}],
        Grid[{{fr, Column[{iNBEEditButton @@ edit, iNBEDeleteButton @@ edit}, Spacings -> 0.3]}}, Alignment -> {Left, Top}, Spacings -> 0.8],
        fr]]];
iNBEEditButton[uuid_String, hint_String] := iNBEUIText[
  Button["編集", SourceVault`SourceVaultNBEncEdit[ButtonNotebook[], uuid, hint, "Notify" -> True], Method -> "Queued"]];

iNBEDisplayCore[uuid_String, hint_String] := Module[{k, e, pending = StringStartsQ[hint, "Pending:"], reason},
  If[! iNBEHintQ[hint], Return[iNBELockedView[]]];
  k = iNBEMemKey[uuid, hint];
  e = If[iNBEMemLiveQ[k], $iNBEMem[k], None];
  reason = If[pending, iNBEReasonText[StringDrop[hint, 8]], ""];
  Which[
    pending && AssociationQ[e],
      Column[{iNBEContentView[k, e], iNBEUIText[Style["この出力は保存されていません (" <> reason <> ")。", $iNBEWarnColor]]}, Spacings -> 0.3],
    pending,
      iNBEUIText[Style["この出力は暗号化できなかったので、保存されていません (" <> reason <> ")。もう一度評価してください。", $iNBEWarnColor]],
    AssociationQ[e], iNBEContentView[k, e, {uuid, hint}],
    True, iNBELockedView[uuid, hint]]];

(* Dynamic は TrackedSymbols に挙げた記号でも、評価の中で読まなければ追わない (挙げた記号は「評価の中で出会った記号」の絞り込み)。
   箱の本体は表示の関数を呼ぶだけで $SourceVaultNBEncEpoch を読んでいなかったので、解錠・施錠のあとで描き直されなかった
   (2026-12-09 に所有者の FE で、帯の [開く] で 3 個を復号したのに帯も置物も変わらなかった)。
   表示の関数の初めで読む: ファイルにある置物・帯の箱を書き換えずに効く。
   引用符は出さない (Text のセルの置物で "施錠中" と出た。Text のスタイルは文字列の引用符を見せる) *)
iNBEView[v_] := Style[v, ShowStringCharacters -> False];
SourceVaultNBEncDisplay[uuid_String, hint_String] := ($SourceVaultNBEncEpoch;
  iNBEView[Quiet @ Check[iNBEDisplayCore[uuid, hint], Style["表示できません", GrayLevel[0.35]]]]);
(* 手がかりの無い箱 (Inc2 の形) は、どの中身かを決められないので錠のまま *)
SourceVaultNBEncDisplay[_String] := ($SourceVaultNBEncEpoch; iNBEView[iNBELockedView[]]);
SourceVaultNBEncDisplay[___] := "施錠中";

(* ------------------------------------------------------------
   バー (5.5 節)。ノートブックの上の DockedCells に 1 行。表示はメモリの表と、主リンクで数えた数 ($iNBEBarState) を見るだけ
   ------------------------------------------------------------ *)
iNBEClockText[t_?NumericQ] := DateString[t - iNBESkew[], {"Hour24", ":", "Minute"}];

SourceVaultNBEncBarDisplay[key_] := ($SourceVaultNBEncEpoch; Quiet @ Check[iNBEBarCore[key], ""]);   (* 読むわけは SourceVaultNBEncDisplay の注釈 *)
iNBEBarCore[key_] := Module[{st, live, info, n, m, u, shown, pendMem, lost, row, resc},
  If[! iNBEKeyQ[key], Return[""]];
  (* Inc5: 編集の窓のバー (窓の上に置いた同じ表示の関数が、窓のときはこちらを出す) *)
  If[Head[key] === NotebookObject && KeyExistsQ[$iNBEEdits, key], Return[iNBEEditBarCore[key, $iNBEEdits[key]]]];
  st = Lookup[$iNBEBarState, key, <||>];
  live = iNBESessionLiveQ[key];
  info = If[live, iNBESessionInfo[key], <|"Cells" -> 0, "Pending" -> 0|>];
  n = Lookup[st, "Encrypted", None]; m = Lookup[st, "Pending", 0]; u = Lookup[st, "Unsealed", 0];
  shown = info["Cells"]; pendMem = info["Pending"];
  lost = Max[0, If[IntegerQ[m], m, 0] - pendMem];
  row = Which[
    shown > 0,
      {Style["機密セル " <> ToString[shown] <> " 個を表示中", Bold, $iNBEWarnColor],
       Style["  (最長 " <> iNBEClockText[$iNBESessions[key]["OpenedAt"] + $iNBESessionCaps["MaxSeconds"]] <> " まで・使わないと " <>
         ToString[Quotient[$iNBESessionCaps["IdleSeconds"], 60]] <> " 分で閉じます)  ", GrayLevel[0.35]],
       Button["閉じる", SourceVaultNBEncLock[ButtonNotebook[], "Confirm" -> True], Method -> "Queued"], "   ", iNBENewCellButton[], "  ", iNBEDeclareButton[]},
    IntegerQ[n] && n === 0, {},
    True,
      {Style[If[IntegerQ[n], "機密セル " <> ToString[n] <> " 個・施錠中", "暗号化したセルがあります・施錠中"], Bold], "  ",
       Button["開く", SourceVaultNBEncUnlock[ButtonNotebook[], "Notify" -> True], Method -> "Queued"], "   ", iNBENewCellButton[], "  ", iNBEDeclareButton[]}];
  If[pendMem > 0,
    row = Join[row, {Style["   保存されていない機密セル " <> ToString[pendMem] <> " 個 (暗号化できませんでした。閉じると消えます)", $iNBEWarnColor], "  ",
      (* Inc4 (5.6 節): 鍵の組の手順を済ませたあとに、評価し直さずに暗号化する *)
      Button["もう一度暗号化する", SourceVaultNBEncRetryPending[ButtonNotebook[], "Notify" -> True], Method -> "Queued"]}];
    If[shown === 0, row = Join[row, {"  ", Button["閉じる", SourceVaultNBEncLock[ButtonNotebook[], "Confirm" -> True], Method -> "Queued"]}]]];
  If[lost > 0,
    row = Join[row, {Style["   保存されなかった機密セル " <> ToString[lost] <> " 個 (もう一度評価してください)", $iNBEWarnColor]}]];
  (* Inc5b (5.9 節): 宣言したが暗号化できていないセル。セルは平文のまま (印付き)。理由と次の手を出す *)
  If[IntegerQ[u] && u > 0,
    row = Join[row, {Style["   宣言したが暗号化できていないセル " <> ToString[u] <> " 個: " <> iNBEDeclReasonText[Lookup[$iNBEDeclUnsealedWhy, key, None]], $iNBEWarnColor], "  ",
      Button["もう一度暗号化する", SourceVault`SourceVaultNBEncDeclare[ButtonNotebook[], "Unsealed", "Notify" -> True], Method -> "Queued"]}];
    If[IntegerQ[n] && n === 0, row = Join[row, {"   ", iNBENewCellButton[], "  ", iNBEDeclareButton[]}]]];
  (* Inc5c: × で閉じた編集の窓の、反映していない中身 (カーネルのメモリだけ。時刻だけで見る) *)
  resc = iNBERescuedShown[key];
  If[resc =!= {},
    row = Join[row, {Style["   × で閉じた編集の窓の、反映していない編集 " <> ToString[Length[resc]] <> " 個 (" <>
        iNBEClockText[Min[Lookup[resc, "ClosedAt"]] + $iNBEEditRescueSeconds] <> " まで残します)", $iNBEWarnColor], "  ",
      Button["開き直す", SourceVault`NBEncPrivate`iNBERescueOpen[ButtonNotebook[], True], Method -> "Queued"], "  ",
      Button["捨てる", SourceVault`NBEncPrivate`iNBERescueDiscard[ButtonNotebook[], True], Method -> "Queued"]}]];
  If[row === {}, Row[{}], iNBEUIText[Row[row]]]];

(* Inc5 (5.9 節): 新しい機密セルは、編集の窓で書く (元のノートに平文が 1 度も入らない)。解錠しなくても作れる (公開鍵で包む) *)
iNBENewCellButton[] := Button["機密セルを作る", SourceVault`SourceVaultNBEncNewCell[ButtonNotebook[], "Notify" -> True], Method -> "Queued"];
(* Inc5b (5.9 節の最後): すでに書いた普通のセルを後から機密にする。選んだセルを、尋ねてからその場で暗号化する *)
iNBEDeclareButton[] := Button["選んだセルを機密にする", SourceVault`SourceVaultNBEncDeclare[ButtonNotebook[], "Confirm" -> True, "Notify" -> True], Method -> "Queued"];

(* バーのセル。SourceVault を読み込んでいない環境では、静的な 1 行だけが出る *)
iNBEBarCell[] := Cell[BoxData[DynamicBox[
    ToBoxes[If[Length[DownValues[SourceVault`SourceVaultNBEncBarDisplay]] > 0, SourceVault`SourceVaultNBEncBarDisplay[EvaluationNotebook[]],
      "暗号化したセルがあります (SourceVault を読み込むと開けます)"], StandardForm],
    TrackedSymbols :> {SourceVault`$SourceVaultNBEncEpoch}]],
  "DockedCell", CellTags -> $iNBEBarTag, CellFrameMargins -> {{8, 12}, {2, 2}}, Background -> GrayLevel[0.96]];
iNBEBarCellQ[c_] := MatchQ[c, Cell[___, CellTags -> ($iNBEBarTag | {___, $iNBEBarTag, ___}), ___]];

(* DockedCells の値に、機密セルのバーを置く (want が True) か外す。ほかのドッキングしたセル (公開・非公開のバッジなど) は触らない。
   開いたノート (SourceVaultNBEncInstallBar) と閉じたファイル (移行・暗号化し直し、2026-12-09 Inc3) の両方が使う。
   読めない形 (Cell 以外を含む一覧・FrontEndResource など) は変えない ("Had" -> Missing) *)
iNBEDockedSplit[docked_] := Which[
  docked === Inherited || docked === None || docked === {} || docked === $Failed, {{}, {}},
  Head[docked] === Cell, {{docked}, {}},
  MatchQ[docked, {{___Cell}, {___Cell}}], docked,
  MatchQ[docked, {__Cell}], {docked, {}},
  True, $Failed];
iNBEDockedWithBar[docked_, want_] := Module[{sp = iNBEDockedSplit[docked], top, bottom, had},
  If[sp === $Failed, Return[<|"Had" -> Missing["UnknownForm"], "Value" -> docked, "Changed" -> False|>]];
  {top, bottom} = sp;
  had = AnyTrue[Join[top, bottom], iNBEBarCellQ];
  If[had === TrueQ[want], Return[<|"Had" -> had, "Value" -> docked, "Changed" -> False|>]];
  top = DeleteCases[top, _?iNBEBarCellQ]; bottom = DeleteCases[bottom, _?iNBEBarCellQ];
  If[TrueQ[want], top = Append[top, iNBEBarCell[]]];
  <|"Had" -> had, "Value" -> Which[top === {} && bottom === {}, Inherited, bottom === {}, top, True, {top, bottom}], "Changed" -> True|>];

(* 閉じたファイルを書き換えるときに、NBFileMapCells の "DockedCellsFunction" に渡す。結果は $iNBEFileBar に残す (Block の中で使う) *)
iNBEFileBarFn[docked_] := With[{w = iNBEDockedWithBar[docked, True]},
  $iNBEFileBar = Which[MissingQ[w["Had"]], "Skipped", w["Changed"], "Added", True, "Present"];
  w["Value"]];
iNBEFileBarStatus[m_] := If[AssociationQ[m] && KeyExistsQ[m, "DockedCellsChanged"] && StringQ[$iNBEFileBar], $iNBEFileBar, "NotSupported"];

(* 置物・保留の置物のあるノートブックにバーを置く (無ければ外す)。ほかの DockedCells (公開・非公開のバッジなど) は触らない *)
SourceVaultNBEncInstallBar[nb_NotebookObject] := Module[{info, n, m, u, docked, w, want},
  info = iNBENotebookTagInfo[nb];
  If[info === $Failed, Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  n = Count[info, a_ /; a["Kind"] === "Encrypted"]; m = Count[info, a_ /; a["Kind"] === "Pending"];
  (* Inc5b: 宣言したが暗号化できていないセルがあれば、置物が無くてもバーを置く (数と理由を出す) *)
  u = With[{x = iNBEDeclUnsealedIndices[nb]}, If[ListQ[x], Length[x], 0]];
  iNBESetBarState[nb, <|"Encrypted" -> n, "Pending" -> m, "Unsealed" -> u|>];
  docked = Quiet @ Check[CurrentValue[nb, DockedCells], $Failed];
  want = n + m + u > 0;
  w = iNBEDockedWithBar[docked, want];
  If[MissingQ[w["Had"]],
    Return[iNBEFail["BarNotSet", "ノートブックの DockedCells が読めない形なので、バーを置きませんでした (置物それぞれの錠の表示から開けます)。"]]];
  (* 変わらないときはノートブックに触れない (「変更あり」にしない) *)
  If[! w["Changed"], Return[<|"Status" -> If[want, "Present", "Absent"], "Encrypted" -> n, "Pending" -> m|>]];
  If[Quiet @ Check[SetOptions[nb, DockedCells -> w["Value"]]; True, False] =!= True,
    Return[iNBEFail["BarNotSet", "バーを置けませんでした (ノートブックの設定を書き換えられません)。"]]];
  <|"Status" -> If[want, "Installed", "Removed"], "Encrypted" -> n, "Pending" -> m|>];
SourceVaultNBEncInstallBar[___] := iNBEFail["BadArguments", "SourceVaultNBEncInstallBar[nb] の形で、開いているノートブックを渡してください。"];

(* ------------------------------------------------------------
   既存のセルの移行 (Inc7 のうち FE に依らない道具、2026-12-05。文書 16 の 8 章・9.3 節 D11・11.11 節)
   1. 振り分けの一覧 (SourceVaultNBEncInventory): 閉じた .nb を評価せずに読み、機密の印のあるセルを数える。中身は返さない。
      候補 = PL 0.95 以上 (数の印か、confidential -> True のみなし 1.0) で、構造を担わず、Input でなく、大きすぎないセル。
      何も変えない。どれを移すかは所有者が選ぶ (D4: 出どころの無い既存のセルは自動では段 1 に入れない)。
   2. バックアップ (SourceVaultNBEncBackup): BitLocker で守られた別のドライブへ、平文のファイルをバイト列のまま写し、目録を書く (D11)。
   3. 移行 (SourceVaultNBEncMigrate): 既定は試し。本番は、ファイルの今の SHA-256 がバックアップの目録と写しの両方と一致するファイルだけを、
      NBAccess`NBFileMapCells (閉じたファイルの書き換えは iNBFileSaveExpr だけ) で書き換える。この確かめを外す道は作らない (D11)。
      書いたあと置物を鍵なしで確かめ、合わなければバックアップの写しで戻す。
   4. 照合 (SourceVaultNBEncVerifyMigration): 置物をまとめて復号し (窓 1 回)、バックアップの元のセルと比べる。数だけ返す。
   5. 戻す (SourceVaultNBEncRestore): 移行のあと変わっていないファイルを、バックアップの写しで置き換える。
   記録: 移行の記録 (パス・ハッシュ・CellUUID・位置) はバックアップの置き場の MIGRATED.jsonl (平文の写しと同じ、守られた場所) に書く。
   手元の記録 (LocalState/atrest/nbmigrate.jsonl) は、パスのハッシュの先頭と数だけ。
   ------------------------------------------------------------ *)
$iNBEBackupKind = "SourceVaultNBEncBackup";
$iNBEManifestName = "MANIFEST.json";
$iNBEMigratedName = "MIGRATED.jsonl";
$iNBEInventoryMarkers = {"\"confidential\"", "\"privacyLevel\"", "\"NBEnc\"", "\"dependent\""};
(* 試験 (Memory の鍵ストア) だけが使う継ぎ目: BitLocker の状態の読み (ドライブ "E:" -> 数) と、パスのドライブ (一時フォルダの中に別のドライブを装う) *)
If[! ValueQ[$iNBEBitLockerProbe], $iNBEBitLockerProbe = Automatic];
If[! ValueQ[$iNBEDriveSeam], $iNBEDriveSeam = Automatic];
If[! ValueQ[$iNBEFreeSpaceProbe], $iNBEFreeSpaceProbe = Automatic];

iNBESha256Hex[b_ByteArray] := ToLowerCase[Hash[b, "SHA256", "HexString"]];
iNBEFileShaHex[path_String] := With[{b = iNBEReadFileBytes[path]}, If[ByteArrayQ[b], iNBESha256Hex[b], $Failed]];
iNBEPathKey[p_String] := ToLowerCase[ExpandFileName[p]];
iNBERunId[] := DateString[Now, {"Year", "Month", "Day", "T", "Hour", "Minute", "Second"}, TimeZone -> 0] <> "Z-" <>
  StringTake[StringDelete[CreateUUID[], "-"], 6];

(* 一時ファイルのパス (2026-12-12、文書 16 の 11.36 節): ふだんは <パス>.tmp-<番号>-<8 桁>。それが Windows のパスの上限 (260 字、
   終わりの NUL を含む) に近いときは、同じフォルダの短い名前 .nb.tmp-<8 桁> にする (同じフォルダなので名前の付け替えは効く)。
   全部の写しで、置き場のパスが 246・252 字の 2 冊が、一時ファイルの名前 (+19 字) で上限を超えて CopyFailed になった。
   短い名前も ".tmp-" と ".nb" を含むので、NBCleanupTmpFiles と試験の残りの確かめに拾われる *)
$iNBEMaxTmpPathLength = 255;
iNBETmpPathFor[path_String] := With[{r = StringTake[StringDelete[CreateUUID[], "-"], 8]},
  With[{t = path <> ".tmp-" <> ToString[$ProcessID] <> "-" <> r},
    If[StringLength[t] <= $iNBEMaxTmpPathLength, t, FileNameJoin[{DirectoryName[path], ".nb.tmp-" <> r}]]]];

(* 一時ファイルで元のファイルを置き換える (2026-12-29)。元を先に消さないので、失敗しても元の中身が残る。Dropbox・ウイルス対策などが
   掴んでいて一時的に断られることがあるので、0.25 秒おいて 8 回まで試す (atrest の iATRenameRetry と同じ考え方)。
   $iNBERenameSeam は試験 (Memory の鍵ストア) だけが使う継ぎ目 (置き換えの 1 歩: {一時, 元} -> True / False) *)
If[! ValueQ[$iNBERenameSeam], $iNBERenameSeam = Automatic];
iNBEReplaceFile[tmp_String, path_String] := Module[{ok = False, i = 0},
  While[! ok && i < 8,
    If[i > 0, Pause[0.25]];
    ok = If[iNBESeamQ[] && $iNBERenameSeam =!= Automatic, TrueQ[$iNBERenameSeam[tmp, path]],
      TrueQ[Quiet @ Check[RenameFile[tmp, path, OverwriteTarget -> True]; True, False]]];
    i++];
  ok];

(* バイト列をそのまま書く (同じフォルダの一時ファイル → 名前の付け替え)。書いた長さを確かめる *)
iNBEWriteBytesAtomic[path_String, b_ByteArray] := Module[{tmp = iNBETmpPathFor[path], s, ok},
  Quiet @ CreateDirectory[DirectoryName[path], CreateIntermediateDirectories -> True];
  s = Quiet @ Check[OpenWrite[tmp, BinaryFormat -> True], $Failed];
  If[Head[s] =!= OutputStream, Return[$Failed]];
  ok = TrueQ @ Quiet @ Check[BinaryWrite[s, b]; True, False];
  Quiet @ Close[s];
  If[! ok || Quiet @ Check[FileByteCount[tmp], -1] =!= Length[b], Quiet @ DeleteFile[tmp]; Return[$Failed]];
  If[! iNBEReplaceFile[tmp, path], Quiet @ DeleteFile[tmp]; Return[$Failed]];
  path];

iNBEFileOpenInFEQ[abs_String] := With[{l = Quiet @ Check[Notebooks[], {}]},
  ListQ[l] && AnyTrue[l, Function[w, With[{fn = Quiet @ Check[NotebookFileName[w], $Failed]}, StringQ[fn] && iNBEPathKey[fn] === iNBEPathKey[abs]]]]];

iNBEMigJournal[rec_Association] := Quiet @ Check[
  If[Length[DownValues[SourceVault`AtRestPrivate`iATJournal]] > 0,
    With[{ls = SourceVault`AtRestPrivate`iATLocalStateDir[]},
      If[StringQ[ls], SourceVault`AtRestPrivate`iATJournal[FileNameJoin[{ls, "atrest", "nbmigrate.jsonl"}],
        Join[<|"At" -> SourceVault`AtRestPrivate`iATNowIso[], "Kind" -> "NBMigrate"|>, rec, <|"Machine" -> SourceVault`AtRestPrivate`iATMachine[]|>]]]]], Null];

(* ---- BitLocker (D11: 写す前と移行の前に確かめる) ---- *)
iNBEDriveOf[p_String] := With[{a = ExpandFileName[p]}, Which[
  iNBESeamQ[] && $iNBEDriveSeam =!= Automatic, $iNBEDriveSeam[a],
  StringMatchQ[a, RegularExpression["[A-Za-z]:\\\\.*"]], ToUpperCase[StringTake[a, 2]],
  True, None]];
iNBEDriveOf[_] := None;
(* 管理者の権限なしで読める Shell の項目 (1 = 守られている・解錠済み、6 = ロック中、2 = BitLocker なし ..) *)
iNBEBitLockerStatus[p_String] := Module[{d = iNBEDriveOf[p], r, out},
  If[d === None, Return[Missing["NotALocalVolume"]]];
  If[iNBESeamQ[] && $iNBEBitLockerProbe =!= Automatic, Return[$iNBEBitLockerProbe[d]]];
  r = Quiet @ Check[RunProcess[{"powershell.exe", "-NoProfile", "-NonInteractive", "-Command",
      "$v = (New-Object -ComObject Shell.Application).NameSpace('" <> d <> "\\').Self.ExtendedProperty('System.Volume.BitLockerProtection'); " <>
      "if ($v -eq $null) { 'none' } else { [string]$v }"}], $Failed];
  out = If[AssociationQ[r], StringTrim[ToString[Lookup[r, "StandardOutput", ""]]], ""];
  If[StringMatchQ[out, DigitCharacter ..], FromDigits[out], Missing["Unknown"]]];
iNBEBitLockerText[s_] := Switch[s,
  1, "BitLocker で守られています",
  6, "BitLocker でロックされています。エクスプローラーでドライブを開いて解錠してから、もう一度呼んでください",
  2, "BitLocker が掛かっていません",
  0, "BitLocker を掛けられないボリュームです",
  3 | 4, "BitLocker の暗号化か解除の途中です",
  5, "BitLocker が一時停止しています",
  Missing["NotALocalVolume"], "ドライブ文字の付いたボリュームではありません",
  _, "BitLocker の状態を読めませんでした"];
iNBEBitLockerFail[dest_String, s_] := iNBEFail["BackupVolumeNotProtected",
  "バックアップの置き場 (" <> ToString[iNBEDriveOf[dest]] <> ") は、" <> iNBEBitLockerText[s] <> "。" <>
  "既存のファイルを暗号化する前のバックアップは、BitLocker で守られた USB に置きます (文書 16 の D11)。BitLocker を掛けた USB を挿して解錠し、その上のフォルダを渡してください。",
  <|"BitLockerProtection" -> s|>];

(* 置き場の空き (バイト)。読めなければ Missing (そのときは確かめずに写し、書けなかったファイルを CopyFailed に数える)。2026-12-12 *)
iNBEFreeBytes[p_String] := Module[{d = iNBEDriveOf[p], r, out},
  If[d === None, Return[Missing["NotALocalVolume"]]];
  If[iNBESeamQ[] && $iNBEFreeSpaceProbe =!= Automatic, Return[$iNBEFreeSpaceProbe[d]]];
  r = Quiet @ Check[RunProcess[{"powershell.exe", "-NoProfile", "-NonInteractive", "-Command",
      "[string](New-Object System.IO.DriveInfo('" <> d <> "\\')).AvailableFreeSpace"}], $Failed];
  out = If[AssociationQ[r], StringTrim[ToString[Lookup[r, "StandardOutput", ""]]], ""];
  If[StringMatchQ[out, DigitCharacter ..], FromDigits[out], Missing["Unknown"]]];
iNBEFreeBytes[_] := Missing["NotALocalVolume"];
iNBEGB[b_?NumericQ] := ToString[NumberForm[N[b/10^9], {Infinity, 2}]] <> " GB";
iNBEGB[_] := "-";
(* 写すファイルの合計に足す余裕: 2% か 200 MB の大きい方 (目録・一時ファイル・ファイルシステムの端数) *)
iNBEBackupMargin[need_Integer] := Max[Ceiling[need/50], 200*10^6];

(* ---- バックアップの目録 ---- *)
iNBECommonDir[files_List] := Module[{ps = FileNameSplit[DirectoryName[#]] & /@ files, k = 0},
  While[k < Min[Length /@ ps] && SameQ @@ (ToLowerCase[#[[k + 1]]] & /@ ps), k++];
  If[k === 0, None, FileNameJoin[Take[First[ps], k]]]];
(* 写しの置き場の中の相対パス: 共通のフォルダからの相対 (共通のフォルダが無ければ、ドライブ文字を名前にする) *)
iNBECopyRel[abs_String, base_] := Module[{sp = FileNameSplit[abs]},
  FileNameJoin[Prepend[
    If[StringQ[base], Drop[sp, Length[FileNameSplit[base]]], MapAt[StringDelete[#, ":"] &, sp, 1]], "files"]]];

iNBEWriteManifest[dir_String, m_Association] := Module[{b = Quiet @ Check[ExportByteArray[m, "RawJSON"], $Failed], f = FileNameJoin[{dir, $iNBEManifestName}]},
  If[! ByteArrayQ[b] || iNBEWriteBytesAtomic[f, b] === $Failed, Return[$Failed]];
  If[iNBEWriteBytesAtomic[f <> ".sha256", StringToByteArray[iNBESha256Hex[b] <> "\n", "ISO8859-1"]] === $Failed, Return[$Failed]];
  f];

(* 1 回分のバックアップを読む。自己ハッシュ・種類・終わりの印を確かめる *)
iNBELoadBackupDir[dir_String] := Module[{f = FileNameJoin[{dir, $iNBEManifestName}], b, sb, m},
  b = iNBEReadFileBytes[f];
  If[! ByteArrayQ[b], Return[iNBEFail["BackupMissing", "バックアップの目録がありません。"]]];
  sb = iNBEReadFileBytes[f <> ".sha256"];
  If[! ByteArrayQ[sb] || ToLowerCase[StringTrim[ByteArrayToString[sb, "ISO8859-1"]]] =!= iNBESha256Hex[b],
    Return[iNBEFail["BackupManifestTampered", "バックアップの目録の自己ハッシュが合いません。目録が書き換えられたか、壊れています。"]]];
  m = Quiet @ Check[ImportByteArray[b, "RawJSON"], $Failed];
  If[! AssociationQ[m] || Lookup[m, "Kind", None] =!= $iNBEBackupKind || Lookup[m, "Complete", False] =!= True || ! ListQ[Lookup[m, "Files", None]],
    Return[iNBEFail["BackupIncomplete", "バックアップの目録の形が合わないか、写し終わっていません。"]]];
  <|"Dir" -> dir, "Stamp" -> Lookup[m, "Stamp", FileNameTake[dir]], "Count" -> Length[m["Files"]],
    "Map" -> GroupBy[Select[m["Files"], AssociationQ[#] && StringQ[#["Source"]] && StringQ[#["Copy"]] && StringQ[#["SHA256"]] &], iNBEPathKey[#Source] &]|>];

(* 置き場の下のバックアップ (新しい順)。読めない回は除く *)
iNBELoadBackups[dest_String] := If[! DirectoryQ[dest], {},
  Select[iNBELoadBackupDir /@ ReverseSort[Select[FileNames["*", dest], DirectoryQ[#] && FileExistsQ[FileNameJoin[{#, $iNBEManifestName}]] &]], AssociationQ]];

(* D11 の確かめ: 目録の行と写しの両方が、ファイルの今の SHA-256 と一致するバックアップを探す *)
iNBEBackupFind[backups_List, abs_String, sha_String] := Module[{key = iNBEPathKey[abs], seen = False, badCopy = False},
  Do[
    Do[
      If[e["SHA256"] === sha,
        With[{copy = FileNameJoin[{bk["Dir"], e["Copy"]}]},
          If[iNBEFileShaHex[copy] === sha,
            Return[<|"Stamp" -> bk["Stamp"], "Dir" -> bk["Dir"], "Copy" -> e["Copy"], "CopyPath" -> copy|>, Module],
            badCopy = True]]],
      {e, Lookup[bk["Map"], key, {}]}];
    If[KeyExistsQ[bk["Map"], key], seen = True],
    {bk, backups}];
  Which[badCopy, "BackupCopyMismatch", seen, "ChangedSinceBackup", True, "NotInBackup"]];

(* ---- 移行の記録 (バックアップの置き場) ---- *)
(* 移行の記録は、1 行に 1 つの JSON を UTF-8 のバイトで書く (2026-12-12、文書 16 の 11.39.11 節)。
   それまでは ExportString の JSON (UTF-8 のバイトを 1 文字ずつ並べた文字列) を UTF-8 の口で書いていたので、日本語のパスが二重に符号化され、
   ほかの道具 (エディタ・ImportByteArray・11.34.3 節の 10 番の式) では化けるか、読めなかった。今ある行は書き換えず、読む側が両方の形を読む *)
iNBEAppendMigrated[dest_String, rec_Association] := TrueQ @ Quiet @ Check[
  With[{b = ExportByteArray[iNBEJSONSafe[rec], "RawJSON", "Compact" -> True]},
    If[! ByteArrayQ[b], False,
      Module[{s = OpenAppend[FileNameJoin[{dest, $iNBEMigratedName}], BinaryFormat -> True]},
        WithCleanup[BinaryWrite[s, Join[b, ByteArray[{10}]]], Close[s]]; True]]], False];
(* 1 行を読む。新しい行は UTF-8 のバイトの JSON。古い行は、その JSON をもう一度 UTF-8 にしたもので、UTF-8 として読むと
   0〜255 の文字だけになり、その文字をバイトに戻すと正しい UTF-8 になる (新しい行で 0〜255 の文字だけのもの、たとえば é は、バイトに戻すと UTF-8 にならない) *)
iNBEMigratedLine[line_ByteArray] := Module[{t = Quiet @ Check[ByteArrayToString[line, "UTF-8"], $Failed], codes, x},
  If[! StringQ[t] || StringTrim[t] === "", Return[$Failed]];
  codes = ToCharacterCode[t];
  If[Max[codes] <= 255 && Max[codes] >= 128 && StringQ[Quiet @ Check[FromCharacterCode[codes, "UTF-8"], $Failed]],
    x = Quiet @ Check[ImportByteArray[ByteArray[codes], "RawJSON"], $Failed];
    If[AssociationQ[x], Return[x]]];
  x = Quiet @ Check[ImportByteArray[line, "RawJSON"], $Failed];
  If[AssociationQ[x], x, $Failed]];
iNBEMigratedLine[_] := $Failed;
iNBEReadMigrated[dest_String] := Module[{b = iNBEReadFileBytes[FileNameJoin[{dest, $iNBEMigratedName}]]},
  If[! ByteArrayQ[b] || Length[b] === 0, Return[{}]];
  Select[iNBEMigratedLine[ByteArray[#]] & /@ Select[SequenceSplit[Normal[b], {10}], Length[#] > 0 &], AssociationQ]];
iNBEMigratedFor[recs_List, abs_String] := Select[recs, StringQ[Lookup[#, "Source", None]] && iNBEPathKey[#Source] === iNBEPathKey[abs] &];

(* ---- 閉じたファイルを評価せずに読む (FileCells と同じ読み) ---- *)
iNBEHeldNotebook[bytes_ByteArray] := Module[{text},
  text = Quiet @ Check[ByteArrayToString[bytes, "UTF-8"], $Failed];
  If[! StringQ[text], text = ByteArrayToString[bytes, "ISO8859-1"]];
  (* FE の書いた CR LF と「\ + 行末」の折り返し (wl-fe-saved-nb-crlf-wrapped-strings) *)
  text = StringReplace[text, "\r\n" -> "\n"];
  (* 構文の誤りなら ToExpression 自身が $Failed を返す。Check で包まない: 包むと、記号を作るときの警告 (x::shdw など。カーネルに
     同じ名前の記号がすでにあるときだけ出る) でも失敗になり、カーネルの状態しだいで「ノートブックでない」になる
     (2026-12-12、文書 16 の 11.37 節: 本番の一覧のノートの 1 冊が、Global`x のあるカーネルでだけ読めなかった) *)
  With[{h = Quiet[ToExpression[text, InputForm, HoldComplete]]}, If[MatchQ[h, HoldComplete[___, _Notebook, ___]], h, $Failed]]];
iNBEHeldCellsList[held_HoldComplete] := FirstCase[held, Notebook[cs_List, ___] :> HoldComplete[cs], None, {1}];
iNBEHeldLen[HoldComplete[l_List]] := Length[Unevaluated[l]];
(* {HoldComplete[セル], CellPath} の一覧。CellPath は NBAccess の "CellPath" と同じ ({i}・{i, j}・..)。セルグループそのものは入れない *)
iNBEHeldEntries[hl : HoldComplete[_List], base_List] := Join @@ Table[
  With[{hc = Extract[hl, {1, i}, HoldComplete]},
    Which[
      MatchQ[hc, HoldComplete[Cell[CellGroupData[_List, ___], ___]]], iNBEHeldEntries[Extract[hc, {1, 1, 1}, HoldComplete], Append[base, i]],
      MatchQ[hc, HoldComplete[_Cell]], {{hc, Append[base, i]}},
      True, {}]],
  {i, iNBEHeldLen[hl]}];
iNBEHeldEntries[_, _] := {};
iNBEHeldOpt[hc_HoldComplete, name_] := FirstCase[hc, Cell[___, (Rule | RuleDelayed)[name, v_], ___] :> HoldComplete[v], None, {1}];
(* TaggingRules: 無ければ <||>、値に戻せない (データの構成子以外を含む) ときは None。
   全体を値に戻せなくても、印の項目 ("claudecode"・"SourceVault") が値に戻せるなら、値に戻せる上位の項目だけを返す
   (2026-12-12、文書 16 の 11.37 節: 本番の一覧で、印は読めるのに、ほかの項目の Automatic のせいで 164 セルが「読めない印」になり、
   PL 0.95 以上の入力でない 61 セルが候補から漏れた)。印の項目そのものが値に戻せないときは、今までどおり None (読めない印) *)
$iNBEMarkKeys = {"claudecode", "SourceVault"};
iNBEHeldTR[hc_HoldComplete] := With[{h = iNBEHeldOpt[hc, TaggingRules]}, Which[h === None, <||>, iNBEInertQ[h], iNBEAssoc[ReleaseHold[h]], True, iNBEHeldTRDataKeys[h]]];
iNBEHeldTRDataKeys[h_HoldComplete] := Module[{rules, kept, keys},
  rules = Replace[h, {HoldComplete[Association[r___]] :> HoldComplete[{r}], HoldComplete[l : {___}] :> HoldComplete[l], _ -> None}];
  If[rules === None, Return[None]];
  (* 上位の項目は文字列の名前の規則に限る (それ以外が混じっていれば、形が分からないので None) *)
  If[! MatchQ[rules, HoldComplete[{((Rule | RuleDelayed)[_String, _]) ...}]], Return[None]];
  keys = Cases[rules, (Rule | RuleDelayed)[k_String, _] :> k, {2}];
  kept = Cases[rules, (Rule | RuleDelayed)[k_String, v_] /; iNBEInertQ[HoldComplete[v]] :> {k, HoldComplete[v]}, {2}];
  (* 印の項目が値に戻せない (= 落とされる) なら、読めない印 *)
  If[Intersection[Complement[keys, kept[[All, 1]]], $iNBEMarkKeys] =!= {}, Return[None]];
  Association[Rule @@@ ({#[[1]], ReleaseHold[#[[2]]]} & /@ kept)]];
iNBEHeldUUID[hc_HoldComplete] := With[{h = iNBEHeldOpt[hc, ExpressionUUID]}, If[MatchQ[h, HoldComplete[_String]], ReleaseHold[h], Missing[]]];
iNBEHeldBytes[hc_HoldComplete] := With[{b = Quiet @ Check[BinarySerialize[hc], $Failed]}, If[ByteArrayQ[b], Length[b], 0]];

(* ---- 振り分けの決まり ---- *)
(* セルの PL: 数の印があれば、それが所有者の宣言 (0.95 未満なら段 1 ではない)。数が無く confidential -> True なら、みなし 1.0。
   2026-12-20 (11.41 節): 依存の印で、走査が元の機密の変数の PL (dependentLevel) を残していれば、それを使う (0.75 より下にはしない)。
   残していなければ、元が分からないので今までどおりみなし 1.0 *)
iNBEMarkPL[cc_Association] := Module[{n = Lookup[cc, "privacyLevel", None], d = Lookup[cc, "dependentLevel", None]},
  Which[NumericQ[n], N[n], TrueQ[Lookup[cc, "dependent", False]] && NumericQ[d], Max[0.75, N[d]],
    TrueQ[Lookup[cc, "confidential", False]], 1., TrueQ[Lookup[cc, "dependent", False]], 0.75, True, None]];
iNBEMarkPL[_] := None;
(* 移すときの出どころ: すでに Declared / Derived ならそれ。評価の出力のスタイルは Derived (同じ入力の再評価で上書きされる形を保つ)、ほかは Declared (所有者が選んだ) *)
iNBEMigOrigin[cc_Association, style_String] := With[{o = Lookup[cc, "plOrigin", None]},
  Which[MemberQ[{"Declared", "Derived"}, o], o, MemberQ[$iNBEGeneratedStyles, style], "Derived", True, "Declared"]];
(* 最初の Input セルが先頭のメタデータの形か (NBAccess の判定。古い NBAccess では、今までどおりメタデータとみなす) *)
iNBEFirstInputMetaQ[hc_HoldComplete] := With[{f = Symbol[Identity["NBAccess`NBMetadataLikeCellQ"]]},
  If[Length[DownValues[f]] > 0, TrueQ[Quiet @ Check[f[hc], True]], True]];
iNBEFirstInputMetaQ[_] := True;
iNBEStructuralRoleOf[c_Cell] := With[{f = Symbol[Identity["NBAccess`NBCellExprStructuralRole"]]},
  If[Length[DownValues[f]] > 0, Replace[Quiet @ Check[f[c], None], Except[_String] -> None],
    With[{s = iNBECellStyle[c]}, Which[s === "NotebookStatus", "Metadata", MemberQ[iNBEHeadingStyles[], s], "Heading", True, None]]]];

(* 1 つのセルの振り分け。c は軽いセル (中身なし。スタイル・TaggingRules・InitializationCell だけ) でよい *)
iNBEClassify[c_Cell, bytes_Integer] := Module[{cc = iNBEClaudeTags[c], style = iNBECellStyle[c], pl, role},
  Which[
    SourceVaultNBEncPendingQ[c], <|"Kind" -> "Pending"|>,
    SourceVaultNBEncPlaceholderQ[c], <|"Kind" -> "Encrypted"|>,
    (pl = iNBEMarkPL[cc]) === None, <|"Kind" -> "Unmarked"|>,
    pl < 0.95, <|"Kind" -> "Excluded", "Reason" -> "BelowTier1"|>,
    Lookup[cc, "plOrigin", None] === "Evaluation" && ! NumericQ[Lookup[cc, "privacyLevel", None]], <|"Kind" -> "Excluded", "Reason" -> "EvaluationOnly"|>,
    (role = iNBEStructuralRoleOf[c]) =!= None, <|"Kind" -> "Excluded", "Reason" -> "Structural"|>,
    (* 入力セル (D3)。PL と印の種類も返す: 一覧の View は、所有者が選べる入力セルとして並べる (2026-12-12、文書 16 の 11.39 節) *)
    MemberQ[$iNBEInputStyles, style], <|"Kind" -> "Excluded", "Reason" -> "InputCell", "PrivacyLevel" -> pl,
      "Mark" -> If[NumericQ[Lookup[cc, "privacyLevel", None]], "Number", "Confidential"]|>,
    bytes > $SourceVaultNBEncMaxBytes, <|"Kind" -> "Excluded", "Reason" -> "TooLarge"|>,
    True, <|"Kind" -> "Candidate", "PrivacyLevel" -> pl, "PLOrigin" -> iNBEMigOrigin[cc, style],
      (* 印の種類: 数の宣言 (所有者が PL を書いた) か、confidential -> True だけ (みなし 1.0)。振り分けの View で選び分ける *)
      "Mark" -> If[NumericQ[Lookup[cc, "privacyLevel", None]], "Number", "Confidential"]|>]];

iNBEInvEntry[{hc_HoldComplete, path_List}] := Module[{tr = iNBEHeldTR[hc], style = iNBEHeldStyle[hc], init, light, bytes, k},
  (* TaggingRules を値に戻せないセル: 機密の印の名前が含まれていれば「読めない印」、無ければ印なし *)
  If[tr === None, Return[If[FreeQ[iNBEHeldOpt[hc, TaggingRules], "claudecode" | "NBEnc"], <|"Kind" -> "Unmarked", "CellPath" -> path|>,
    <|"Kind" -> "Excluded", "Reason" -> "Unreadable", "CellPath" -> path|>]]];
  init = MatchQ[iNBEHeldOpt[hc, InitializationCell], HoldComplete[True]];
  light = Cell["", style, TaggingRules -> tr, Sequence @@ If[init, {InitializationCell -> True}, {}]];
  (* 大きさを量るのは印のあるセルだけ (大きい図のセルを毎回直列化しない) *)
  bytes = If[iNBEClaudeTags[light] =!= <||>, iNBEHeldBytes[hc], 0];
  k = iNBEClassify[light, bytes];
  Join[k, <|"CellPath" -> path, "Style" -> style, "Bytes" -> bytes, "ExpressionUUID" -> iNBEHeldUUID[hc]|>]];

iNBEInvFile[f_String] := Module[{b = iNBEReadFileBytes[f], sha, held, es, rows, cand, excl, inputs},
  If[! ByteArrayQ[b], Return[<|"Path" -> f, "Skipped" -> "ReadFailed"|>]];
  sha = iNBESha256Hex[b];
  (* 印の無いファイルは式にしない (大きいノートブックを読み込まない) *)
  If[! StringContainsQ[ByteArrayToString[b, "ISO8859-1"], $iNBEInventoryMarkers], Return[<|"Path" -> f, "Skipped" -> "NoMarks"|>]];
  held = iNBEHeldNotebook[b]; b = Null;
  If[held === $Failed, Return[<|"Path" -> f, "Skipped" -> "NotANotebook"|>]];
  es = iNBEHeldEntries[iNBEHeldCellsList[held], {}];
  rows = iNBEInvEntry /@ es;
  cand = KeyDrop[#, "Kind"] & /@ Select[rows, #Kind === "Candidate" &];
  excl = Counts[#["Reason"] & /@ Select[rows, #Kind === "Excluded" &]];
  (* 所有者が View で選べば移す入力セル (D3: 入力の中身の PL は所有者の宣言で決まる。古い印は、宣言か評価の透かしかを見分けられない。
     2026-12-12、文書 16 の 11.39 節)。大きすぎるものは入れない。"Excluded" の数 (InputCell) は今までどおり *)
  inputs = KeyDrop[#, {"Kind", "Reason"}] & /@ Select[rows, Lookup[#, "Reason", None] === "InputCell" && With[{n = Lookup[#, "Bytes", None]}, IntegerQ[n] && n <= $SourceVaultNBEncMaxBytes] &];
  If[cand === {} && excl === <||> && Count[rows, _?(MemberQ[{"Encrypted", "Pending"}, #Kind] &)] === 0, Return[<|"Path" -> f, "Skipped" -> "NoMarks"|>]];
  <|"Path" -> f, "SHA256" -> sha, "Bytes" -> FileByteCount[f], "NotebookPrivate" -> iNBEHeldNotebookPrivateQ[held], "Cells" -> Length[es],
    "Candidates" -> cand, "InputCandidates" -> inputs,
    "Excluded" -> excl, "Encrypted" -> Count[rows, _?(#Kind === "Encrypted" &)], "Pending" -> Count[rows, _?(#Kind === "Pending" &)]|>];

iNBEDefaultRoots[] := Select[{Quiet @ Check[Symbol[Identity["Global`$onWork"]], None], Quiet @ Check[Symbol[Identity["Global`$offWork"]], None]},
  StringQ[#] && DirectoryQ[#] &];
iNBENotebookFiles[p_String] := Which[
  DirectoryQ[p], Select[FileNames["*.nb", p, Infinity], ! StringContainsQ[FileNameTake[#], ".tmp-"] &],
  FileExistsQ[p] && StringEndsQ[ToLowerCase[p], ".nb"], {ExpandFileName[p]},
  True, {}];

Options[SourceVaultNBEncInventory] = {"MaxFiles" -> Infinity, "ProgressFunction" -> None};
SourceVaultNBEncInventory[opts : OptionsPattern[]] := With[{roots = iNBEDefaultRoots[]},
  If[roots === {}, iNBEFail["NoRoots", "$onWork・$offWork のフォルダが見つかりません。フォルダを渡してください: SourceVaultNBEncInventory[dir]。"],
    SourceVaultNBEncInventory[roots, opts]]];
SourceVaultNBEncInventory[p_String, opts : OptionsPattern[]] := SourceVaultNBEncInventory[{p}, opts];
SourceVaultNBEncInventory[ps : {__String}, OptionsPattern[]] := Module[{files, n = OptionValue["MaxFiles"], pf = OptionValue["ProgressFunction"], per, kept, skipped, tot},
  files = DeleteDuplicatesBy[Join @@ (iNBENotebookFiles /@ ps), iNBEPathKey];
  If[IntegerQ[n] && n >= 0, files = Take[files, UpTo[n]]];
  (* 進みの知らせ (別のカーネルの台本が progress.json に書く): pf[済んだ数, 全体の数]。失敗しても一覧は続ける *)
  tot = Length[files];
  If[pf =!= None, Quiet @ Check[pf[0, tot], Null]];
  per = MapIndexed[Function[{f, i}, With[{r = iNBEInvFile[f]}, If[pf =!= None, Quiet @ Check[pf[First[i], tot], Null]]; r]], files];
  per = Replace[per, Except[_Association] -> <|"Skipped" -> "ReadFailed"|>, {1}];
  kept = Select[per, ! KeyExistsQ[#, "Skipped"] &];
  skipped = Counts[Select[Lookup[#, "Skipped", None] & /@ per, StringQ[#] && # =!= "NoMarks" &]];
  <|"Status" -> "OK", "Files" -> kept,
    "Totals" -> <|"Scanned" -> Length[files], "WithMarks" -> Length[kept],
      "CandidateFiles" -> Count[kept, _?(#Candidates =!= {} &)], "Candidates" -> Total[Length[#Candidates] & /@ kept],
      "InputCandidates" -> Total[Length[Lookup[#, "InputCandidates", {}]] & /@ kept],
      "Excluded" -> Merge[Lookup[kept, "Excluded", {}], Total], "Encrypted" -> Total[Lookup[kept, "Encrypted", {}]],
      "Pending" -> Total[Lookup[kept, "Pending", {}]], "PrivateNotebooks" -> Count[kept, _?(TrueQ[#NotebookPrivate] &)]|>,
    "Skipped" -> skipped|>];
SourceVaultNBEncInventory[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventory[] か SourceVaultNBEncInventory[フォルダか .nb のパス] の形で渡してください。"];

(* ---- バックアップ ---- *)
(* 振り分けの一覧なら候補のあるファイル、暗号化し直しの試しの結果 (SourceVaultNBEncRekey) なら書き換えるファイル *)
iNBESelectionFiles[inv_Association] := If[ListQ[Lookup[inv, "PerFile", None]],
  Lookup[Select[inv["PerFile"], AssociationQ[#] && Lookup[#, "Result", None] === "WouldRekey" &], "Path", {}],
  Lookup[Select[Lookup[inv, "Files", {}], AssociationQ[#] && (Lookup[#, "Candidates", {}] =!= {} || Lookup[#, "InputCells", {}] =!= {}) &], "Path", {}]];

Options[SourceVaultNBEncBackup] = {"Destination" -> None, "ProgressFunction" -> None};
SourceVaultNBEncBackup[inv_Association, opts : OptionsPattern[]] /; (ListQ[Lookup[inv, "Files", None]] || ListQ[Lookup[inv, "PerFile", None]]) :=
  With[{fs = iNBESelectionFiles[inv]}, If[fs === {}, iNBEFail["NoFiles", "一覧に、候補のあるファイルがありません。"], SourceVaultNBEncBackup[fs, opts]]];
SourceVaultNBEncBackup[files0_List, OptionsPattern[]] := Module[
  {dest = OptionValue["Destination"], pf = OptionValue["ProgressFunction"], files, bl, need, free, nf, f, base, stamp, dir, entries = {}, failed = {}, total = 0, m, b, h, rel, copy},
  If[! StringQ[dest] || StringTrim[dest] === "",
    Return[iNBEFail["DestinationRequired", "\"Destination\" に、BitLocker で守られた USB の上のフォルダを渡してください (例: \"E:\\\\SourceVaultNBBackup\")。"]]];
  dest = ExpandFileName[dest];
  files = DeleteDuplicatesBy[ExpandFileName /@ Select[files0, StringQ], iNBEPathKey];
  If[files === {}, Return[iNBEFail["NoFiles", "写すファイルを 1 つ以上渡してください。"]]];
  With[{missing = Select[files, ! FileExistsQ[#] || DirectoryQ[#] &]},
    If[missing =!= {}, Return[iNBEFail["FileNotFound", "見つからないファイルがあります (" <> ToString[Length[missing]] <> " 件)。", <|"Paths" -> missing|>]]]];
  If[MemberQ[iNBEDriveOf /@ files, iNBEDriveOf[dest]],
    Return[iNBEFail["SameVolume", "バックアップの置き場が、写すファイルと同じドライブです。BitLocker で守られた USB (別のドライブ) の上のフォルダを渡してください。"]]];
  bl = iNBEBitLockerStatus[dest];
  If[bl =!= 1, Return[iNBEBitLockerFail[dest, bl]]];
  (* 空き (2026-12-12): 2 つのフォルダの全部 (約 24 GB) を写す決定のため、写し始める前に確かめる。読めなければ確かめない *)
  need = Total[Replace[Quiet[FileByteCount /@ files], Except[_Integer] -> 0, {1}]];
  free = iNBEFreeBytes[dest];
  If[IntegerQ[free] && free < need + iNBEBackupMargin[need],
    Return[iNBEFail["DestinationTooSmall", "バックアップの置き場 (" <> ToString[iNBEDriveOf[dest]] <> ") の空きが足りません (写すファイル " <> iNBEGB[need] <>
      "・余裕 " <> iNBEGB[iNBEBackupMargin[need]] <> "・空き " <> iNBEGB[free] <> ")。空きのある BitLocker の USB を使うか、写すファイルを減らしてください。",
      <|"NeedBytes" -> need, "FreeBytes" -> free|>]]];
  base = iNBECommonDir[files];
  stamp = iNBERunId[];
  dir = FileNameJoin[{dest, stamp}];
  If[! DirectoryQ[Quiet @ Check[CreateDirectory[dir, CreateIntermediateDirectories -> True], $Failed]],
    Return[iNBEFail["DestinationNotWritable", "バックアップの置き場にフォルダを作れませんでした。"]]];
  nf = Length[files];
  Do[
    (* 進みの知らせ (別のカーネルの回が progress.json に書く)。失敗しても写しは続ける *)
    If[pf =!= None, Quiet @ Check[pf[i - 1, nf], Null]];
    f = files[[i]];
    b = iNBEReadFileBytes[f];
    If[! ByteArrayQ[b], AppendTo[failed, <|"Path" -> f, "Reason" -> "ReadFailed"|>]; Continue[]];
    h = iNBESha256Hex[b];
    rel = iNBECopyRel[f, base];
    copy = FileNameJoin[{dir, rel}];
    (* 読んだバイト列そのものを書く (写している間にファイルが変わっても、目録と写しは食い違わない) *)
    If[iNBEWriteBytesAtomic[copy, b] === $Failed, AppendTo[failed, <|"Path" -> f, "Reason" -> "CopyFailed"|>]; Continue[]];
    If[iNBEFileShaHex[copy] =!= h, AppendTo[failed, <|"Path" -> f, "Reason" -> "CopyMismatch"|>]; Quiet @ DeleteFile[copy]; Continue[]];
    AppendTo[entries, <|"Source" -> f, "Copy" -> rel, "SHA256" -> h, "Bytes" -> Length[b]|>];
    total += Length[b],
    {i, nf}];
  b = Null;
  If[pf =!= None, Quiet @ Check[pf[nf, nf], Null]];
  m = <|"Kind" -> $iNBEBackupKind, "Version" -> 1, "Stamp" -> stamp, "CreatedAt" -> iNBENowUTC[], "Machine" -> ToString[$MachineName],
    "Base" -> If[StringQ[base], base, Null], "BitLockerProtection" -> bl, "Complete" -> True, "Files" -> entries, "Failed" -> failed|>;
  If[iNBEWriteManifest[dir, m] === $Failed,
    Return[iNBEFail["ManifestWriteFailed", "目録を書けませんでした。この回の写しは、移行の確かめに使えません。"]]];
  iNBEMigJournal[<|"Event" -> "Backup", "Stamp" -> stamp, "Files" -> Length[entries], "Failed" -> Length[failed], "Bytes" -> total|>];
  <|"Status" -> If[failed === {}, "Done", "Partial"], "Stamp" -> stamp, "Directory" -> dir, "Files" -> Length[entries], "Bytes" -> total,
    "Failed" -> failed, "BitLockerProtection" -> bl,
    "Next" -> "移行は SourceVaultNBEncMigrate[一覧, \"Backup\" -> \"" <> dest <> "\"] で、まず試し (既定) を見てください。写したあとで変わったファイルは移しません (取り直せば移せます)。"|>];
SourceVaultNBEncBackup[___] := iNBEFail["BadArguments", "SourceVaultNBEncBackup[{ファイル..}, \"Destination\" -> フォルダ] の形で渡してください。"];

(* ---- 移行 ---- *)
iNBEMigItem[e_Association] := Module[{p = Lookup[e, "Path", None], cells, inputs = Lookup[e, "InputCells", {}]},
  cells = Which[
    ListQ[Lookup[e, "Cells", None]], e["Cells"],
    ListQ[Lookup[e, "Candidates", None]], Lookup[Select[e["Candidates"], AssociationQ], "CellPath", {}],
    True, If[ListQ[inputs] && inputs =!= {}, {}, None]];
  (* "InputCells": 所有者が View で選んだ入力セル (2026-12-12、文書 16 の 11.39 節)。一覧の "InputCandidates" からは取らない (選ばれたものだけ) *)
  If[! StringQ[p] || ! ListQ[cells] || ! ListQ[inputs] || ! AllTrue[Join[cells, inputs], MatchQ[#, {__Integer?Positive}] &], Return[$Failed]];
  <|"Path" -> ExpandFileName[p], "SHA256" -> With[{s = Lookup[e, "SHA256", None]}, If[StringQ[s], ToLowerCase[s], None]],
    "Cells" -> DeleteDuplicates[Join[cells, inputs]], "InputCells" -> DeleteDuplicates[inputs]|>];
iNBEMigItem[_] := $Failed;

(* NBFileMapCells が元のセルを渡して呼ぶ関数。置き換えるセルを返すか、Failure で断る (断るとファイル全体を変えない) *)
iNBEMigCell[c_Cell, p_List, dry_, inputOK_ : False] := Module[{k, enc, bytes},
  bytes = With[{b = iNBECanonicalBytes[c]}, If[ByteArrayQ[b], Length[b], Infinity]];
  k = iNBEClassify[c, bytes];
  (* 所有者が View で選んだ入力セル: 所有者の宣言 (Declared) として移す (D3。2026-12-12、文書 16 の 11.39 節)。
     評価で付いた印だけの入力セル (EvaluationOnly) と、大きすぎるものは移さない *)
  If[TrueQ[inputOK] && k["Kind"] === "Excluded" && k["Reason"] === "InputCell",
    k = If[bytes > $SourceVaultNBEncMaxBytes, <|"Kind" -> "Excluded", "Reason" -> "TooLarge"|>,
      <|"Kind" -> "Candidate", "PrivacyLevel" -> k["PrivacyLevel"], "PLOrigin" -> "Declared"|>]];
  Switch[k["Kind"],
    "Encrypted" | "Pending", Return[iNBEFail["AlreadyEncrypted", "このセルはすでに置物です。"]],
    "Unmarked", Return[iNBEFail["NotMarked", "このセルには機密の印がありません (一覧を作ったあとでファイルが変わったか、位置が違います)。"]],
    "Excluded", Return[iNBEFail[k["Reason"], "このセルは移行の対象ではありません (" <> k["Reason"] <> ")。"]]];
  If[dry, $iNBEMigStash[p] = <|"Style" -> iNBECellStyle[c]|>; Return[c]];
  enc = SourceVaultNBEncEncodeCell[c, "PrivacyLevel" -> k["PrivacyLevel"], "PLOrigin" -> k["PLOrigin"]];
  If[! AssociationQ[enc] || enc["Status"] =!= "Encoded", Return[If[FailureQ[enc], enc, iNBEFail["EncodeFailed", "暗号化できませんでした。"]]]];
  $iNBEMigStash[p] = <|"Plain" -> c, "Cell" -> enc["Cell"], "CellUUID" -> enc["CellUUID"], "PayloadDigest" -> enc["PayloadDigest"], "Style" -> iNBECellStyle[c]|>;
  enc["Cell"]];

iNBERestoreBytes[abs_String, copyPath_String, sha_String] := Module[{b = iNBEReadFileBytes[copyPath]},
  If[! ByteArrayQ[b] || iNBESha256Hex[b] =!= sha, Return[$Failed]];
  If[iNBEWriteBytesAtomic[abs, b] === $Failed, Return[$Failed]];
  If[iNBEFileShaHex[abs] === sha, True, $Failed]];

(* 書いたあとの確かめ (鍵なし): 置いた置物がすべてあり、暗号文のハッシュが同じで、確かめに通る *)
iNBEPostCheck[abs_String, stash_Association] := Module[{fc = SourceVaultNBEncFileCells[abs, "IncludeCells" -> True], got},
  If[! AssociationQ[fc] || fc["Status"] =!= "OK", Return[False]];
  got = Association[(#CellUUID -> #) & /@ fc["Cells"]];
  AllTrue[Values[stash], Function[s, With[{g = Lookup[got, s["CellUUID"], None]},
    AssociationQ[g] && g["PayloadDigest"] === s["PayloadDigest"] &&
      MemberQ[{"Verified", "Unverified"}, Lookup[SourceVaultNBEncVerifyCell[g["Cell"]], "Status", None]]]]]];

iNBEMigrateOne[it_Association, dry_, dest_, backups_, index_, runId_String] := Module[
  {abs = it["Path"], sha, gate, r, stash, after, rec, idx = <|"Written" -> 0, "Exists" -> 0, "Failed" -> 0|>, res},
  res[code_String, extra_ : <||>] := Join[<|"Path" -> abs, "Result" -> code, "Cells" -> Length[it["Cells"]]|>, extra];
  If[! FileExistsQ[abs], Return[res["FileNotFound"]]];
  sha = iNBEFileShaHex[abs];
  If[! StringQ[sha], Return[res["ReadFailed"]]];
  If[StringQ[it["SHA256"]] && it["SHA256"] =!= sha, Return[res["ChangedSinceInventory"]]];
  gate = If[ListQ[backups], iNBEBackupFind[backups, abs, sha], "BackupNotChecked"];
  If[! dry && ! AssociationQ[gate], Return[res[gate]]];
  If[iNBEFileOpenInFEQ[abs], Return[res["NotebookIsOpen"]]];
  Block[{$iNBEMigStash = <||>, $iNBEFileBar = None},
    r = NBAccess`NBFileMapCells[abs, Association[Function[p, With[{in = MemberQ[Lookup[it, "InputCells", {}], p]}, p -> Function[c, iNBEMigCell[c, p, dry, in]]]] /@ it["Cells"]],
      (* :PolicyWaiver: ACC-ELEVATED 移行は段 1 のセル (PL 0.95 以上) を置物に書き換えるので書き手の権限 1.0 が要る。定数で、呼び出し側からは上げられない。本番の前に D11 のバックアップの関所・BitLocker・nbcell の準備を確かめてある *)
      "ExpectedSHA256" -> sha, "DryRun" -> dry, "AccessSpec" -> <|"AccessLevel" -> 1.0|>,
      (* Inc3: 開いたときに機密セルのバー (施錠中 [開く]) が出るように、同じ書き込みでノートの DockedCells に置く (開いたときに走る口は無い。2.3 節) *)
      "DockedCellsFunction" -> iNBEFileBarFn];
    stash = $iNBEMigStash;
    Which[
      ! AssociationQ[r], res["MapFailed"],
      r["Status"] === "Failed",
        With[{why = Lookup[r, "Reason", "MapFailed"]},
          If[why === "CellFunctionRefused",
            res["Refused", <|"Reason" -> With[{x = Lookup[r, "Result", None]}, If[FailureQ[x], First[x], "Other"]], "CellPath" -> Lookup[r, "CellPath", Missing[]]|>],
            res[ToString[why]]]],
      dry, res[Which[AssociationQ[gate], "WouldEncrypt", gate === "BackupNotChecked", "WouldEncryptBackupNotChecked", True, gate]],
      r["Status"] =!= "OK", res["MapFailed"],
      ! iNBEPostCheck[abs, stash],
        (* 書いた結果が合わない: バックアップの写しで戻す *)
        If[iNBERestoreBytes[abs, gate["CopyPath"], sha] === True, res["VerifyFailedRestored"], res["VerifyFailedRestoreFailed"]],
      True,
        after = Lookup[r, "SHA256After", Missing[]];
        rec = <|"Event" -> "Migrated", "At" -> iNBENowUTC[], "RunId" -> runId, "Source" -> abs, "Backup" -> gate["Stamp"], "Copy" -> gate["Copy"],
          "Before" -> sha, "After" -> after,
          "Cells" -> KeyValueMap[<|"CellPath" -> #1, "CellUUID" -> #2["CellUUID"], "PayloadDigest" -> #2["PayloadDigest"], "Style" -> #2["Style"]|> &, stash]|>;
        If[index && Length[DownValues[SourceVault`SourceVaultNBIndexWriteShard]] > 0,
          Scan[Function[s, With[{w = Quiet @ Check[SourceVault`SourceVaultNBIndexWriteShard[s["Plain"], s["Cell"]], $Failed]},
            Which[AssociationQ[w] && w["Status"] === "Written", idx["Written"]++, AssociationQ[w] && w["Status"] === "Exists", idx["Exists"]++, True, idx["Failed"]++]]],
            Values[stash]]];
        If[! iNBEAppendMigrated[dest, rec],
          res["EncryptedRecordFailed", <|"Index" -> idx, "Bar" -> iNBEFileBarStatus[r]|>],
          res["Encrypted", <|"Index" -> idx, "Bar" -> iNBEFileBarStatus[r]|>]]]]];

Options[SourceVaultNBEncMigrate] = {"Backup" -> None, "DryRun" -> True, "MaxFiles" -> Infinity, "Index" -> Automatic, "AllowScript" -> False};
SourceVaultNBEncMigrate[inv_Association, opts : OptionsPattern[]] /; KeyExistsQ[inv, "Files"] := SourceVaultNBEncMigrate[Lookup[inv, "Files", {}], opts];
SourceVaultNBEncMigrate[sel_List, OptionsPattern[]] := Module[
  {dry = TrueQ[OptionValue["DryRun"]], dest = OptionValue["Backup"], n = OptionValue["MaxFiles"], items, bl = Missing["NotChecked"], backups = None, index, runId, results, enc},
  items = iNBEMigItem /@ sel;
  If[MemberQ[items, $Failed], Return[iNBEFail["BadSelection", "一覧の形が合いません。SourceVaultNBEncInventory の戻り値か、<|\"Path\", \"SHA256\", \"Cells\" -> {CellPath..}|> の一覧を渡してください。"]]];
  items = Select[items, #Cells =!= {} &];
  If[items === {}, Return[iNBEFail["NoCells", "移すセルがありません (一覧に候補がありません)。"]]];
  If[IntegerQ[n] && n >= 0, items = Take[items, UpTo[n]]];
  If[! dry && ! TrueQ[$Notebooks] && ! TrueQ[OptionValue["AllowScript"]] && ! iNBESeamQ[],
    Return[iNBEFail["RunInFrontEnd", "本番の移行は、所有者の FE のノートブックで評価してください (開いているノートブックを書き換えないために、FE の一覧を確かめます)。"]]];
  If[! dry && ! StringQ[dest],
    Return[iNBEFail["BackupRequired", "本番の移行には \"Backup\" -> バックアップの置き場 (SourceVaultNBEncBackup の \"Destination\" と同じフォルダ) が要ります (文書 16 の D11)。"]]];
  If[StringQ[dest],
    dest = ExpandFileName[dest];
    bl = iNBEBitLockerStatus[dest];
    If[! dry && bl =!= 1, Return[iNBEBitLockerFail[dest, bl]]];
    backups = iNBELoadBackups[dest];
    If[! dry && backups === {}, Return[iNBEFail["BackupMissing", "バックアップの置き場に、読めるバックアップがありません。先に SourceVaultNBEncBackup で写してください。"]]]];
  If[! dry && ! TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ[$iNBEGroup], False]],
    Return[iNBEFail["NotReady", "鍵の組 nbcell の準備 (鍵・紙の回復・訓練) が済んでいません。SourceVaultRotateClassKeyPRF[\"Groups\" -> {\"nbcell\", \"nbindex\"}] と SourceVaultRecoveryDrill[] を済ませてください (文書 16 の 11.5 節の 2)。"]]];
  index = Switch[OptionValue["Index"], True, True, False, False, _, TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ["nbindex"], False]]];
  runId = iNBERunId[];
  results = iNBEMigrateOne[#, dry, dest, backups, index, runId] & /@ items;
  enc = Total[Lookup[Select[results, #Result === "Encrypted" || #Result === "EncryptedRecordFailed" &], "Cells", {}]];
  If[! dry, iNBEMigJournal[<|"Event" -> "Migrate", "RunId" -> runId, "Files" -> Length[items], "Results" -> Counts[Lookup[results, "Result"]],
    "Cells" -> enc, "Ids" -> Association[iNBENotebookId[#Path] -> #Result & /@ results]|>]];
  <|"Status" -> If[dry, "DryRun", "Done"], "RunId" -> runId, "Files" -> Length[items], "Totals" -> Counts[Lookup[results, "Result"]],
    "Cells" -> If[dry, <|"WouldEncrypt" -> Total[Lookup[Select[results, StringStartsQ[#Result, "WouldEncrypt"] &], "Cells", {}]]|>, <|"Encrypted" -> enc|>],
    "PerFile" -> results,
    "Backup" -> If[StringQ[dest], <|"Destination" -> dest, "BitLockerProtection" -> bl, "Backups" -> Length[backups]|>, "NotChecked"],
    "Index" -> If[dry, Missing["DryRun"], <|"On" -> index, "Written" -> Total[Lookup[Lookup[results, "Index", <||>], "Written", 0]],
      "Failed" -> Total[Lookup[Lookup[results, "Index", <||>], "Failed", 0]]|>],
    (* Inc3: 移したノートのバー (Added = 置いた・Present = もうあった・Skipped = DockedCells が読めない形なので置かなかった) *)
    "Bar" -> If[dry, Missing["DryRun"], Counts[Lookup[Select[results, KeyExistsQ[#, "Bar"] &], "Bar", {}]]],
    "Flags" -> <|"DropboxHistoryKeepsPlaintext" -> True, "BackupKeepsPlaintext" -> True|>,
    "Next" -> If[dry,
      "結果を見てから \"DryRun\" -> False で本番を行います。NotInBackup・ChangedSinceBackup のファイルは移しません (SourceVaultNBEncBackup で写せば移せます)。Refused は、そのファイルのどのセルも変えません。",
      "SourceVaultNBEncVerifyMigration[ファイル, \"Backup\" -> 置き場] で、置物を復号してバックアップと照合してください。Dropbox の版の履歴には移行の前の平文が残るので、Dropbox の web で消してください。"]|>];
SourceVaultNBEncMigrate[___] := iNBEFail["BadArguments", "SourceVaultNBEncMigrate[一覧, \"Backup\" -> 置き場] の形で渡してください。"];

(* ---- 照合 ---- *)
Options[SourceVaultNBEncVerifyMigration] = {"Backup" -> None};
SourceVaultNBEncVerifyMigration[inv_Association, opts : OptionsPattern[]] /; KeyExistsQ[inv, "Files"] :=
  SourceVaultNBEncVerifyMigration[Lookup[Lookup[inv, "Files", {}], "Path", {}], opts];
SourceVaultNBEncVerifyMigration[f_String, opts : OptionsPattern[]] := SourceVaultNBEncVerifyMigration[{f}, opts];
SourceVaultNBEncVerifyMigration[files : {__String}, OptionsPattern[]] := Module[
  {dest = OptionValue["Backup"], recs, plans, jobs, phs, r, out, per},
  If[! StringQ[dest] || ! DirectoryQ[dest], Return[iNBEFail["BackupRequired", "\"Backup\" -> バックアップの置き場 (フォルダ) を渡してください。"]]];
  recs = Select[iNBEReadMigrated[dest], Lookup[#, "Event", None] === "Migrated" &];
  (* ファイルごとに: 今の SHA-256 と一致する移行の記録・バックアップの写しの元のセル・今のファイルの置物 *)
  plans = Function[f0, Module[{abs = ExpandFileName[f0], sha, mine, rec, copy, b, held, es, byPath, fc, got, cells},
      sha = iNBEFileShaHex[abs];
      If[! StringQ[sha], Return[<|"Path" -> abs, "Result" -> "ReadFailed"|>, Module]];
      mine = iNBEMigratedFor[recs, abs];
      rec = SelectFirst[Reverse[mine], Lookup[#, "After", None] === sha &, None];
      If[rec === None, Return[<|"Path" -> abs, "Result" -> If[mine === {}, "NoMigrationRecord", "ChangedSinceMigration"]|>, Module]];
      copy = FileNameJoin[{dest, rec["Backup"], rec["Copy"]}];
      b = iNBEReadFileBytes[copy];
      If[! ByteArrayQ[b] || iNBESha256Hex[b] =!= rec["Before"], Return[<|"Path" -> abs, "Result" -> "BackupCopyMismatch"|>, Module]];
      held = iNBEHeldNotebook[b]; b = Null;
      If[held === $Failed, Return[<|"Path" -> abs, "Result" -> "BackupUnreadable"|>, Module]];
      es = iNBEHeldEntries[iNBEHeldCellsList[held], {}];
      byPath = Association[(#[[2]] -> #[[1]]) & /@ es];
      fc = SourceVaultNBEncFileCells[abs, "IncludeCells" -> True];
      got = If[AssociationQ[fc] && fc["Status"] === "OK", Association[(#CellUUID -> #Cell) & /@ fc["Cells"]], <||>];
      cells = Function[c, <|"Orig" -> With[{hc = Lookup[byPath, Key[c["CellPath"]], None]},
            If[hc === None, $Failed, iNBECanonicalBytes[ReleaseHold[hc]]]],
          "Ph" -> Lookup[got, c["CellUUID"], None]|>] /@ Lookup[rec, "Cells", {}];
      <|"Path" -> abs, "Result" -> "Pending", "Cells" -> cells|>]] /@ files;
  jobs = Flatten[Table[If[plans[[i, "Result"]] === "Pending", Table[{i, j}, {j, Length[plans[[i, "Cells"]]]}], {}], {i, Length[plans]}], 1];
  phs = Select[plans[[#[[1]], "Cells", #[[2]], "Ph"]] & /@ jobs, MatchQ[#, _Cell] &];
  r = If[phs === {}, <|"Cells" -> {}|>,
    SourceVaultNBEncDecodeCells[phs, "Purpose" -> "nbcell-read",
      "Description" -> "移行の照合: " <> ToString[Count[plans, _?(#Result === "Pending" &)]] <> " 冊・" <> ToString[Length[phs]] <> " セルを復号して、バックアップと比べます"]];
  If[FailureQ[r], Return[r]];
  out = Lookup[r, "Cells", {}];
  per = Module[{k = 0}, Function[pl, If[pl["Result"] =!= "Pending", pl,
      (* 復号に渡したのは置物の見つかったセルだけ (同じ順)。そのセルごとに 1 つ進める *)
      With[{res = Function[c, If[! MatchQ[c["Ph"], _Cell], "PlaceholderMissing",
            With[{d = out[[++k]]}, Which[
              ! ByteArrayQ[c["Orig"]], "OriginalMissing",
              ! MatchQ[d, _Cell], "DecodeFailed",
              iNBECanonicalBytes[d] === c["Orig"], "Match",
              True, "Mismatch"]]]] /@ pl["Cells"]},
        <|"Path" -> pl["Path"], "Result" -> If[AllTrue[res, # === "Match" &], "Match", "Problems"], "Counts" -> Counts[res]|>]]] /@ plans];
  <|"Status" -> If[AllTrue[per, #Result === "Match" &], "Verified", "Problems"], "Files" -> Length[per],
    "Cells" -> Merge[Lookup[per, "Counts", <||>], Total], "PerFile" -> per|>];
SourceVaultNBEncVerifyMigration[___] := iNBEFail["BadArguments", "SourceVaultNBEncVerifyMigration[{ファイル..}, \"Backup\" -> 置き場] の形で渡してください。"];

(* ---- 戻す ---- *)
Options[SourceVaultNBEncRestore] = {"Backup" -> None, "DryRun" -> True};
SourceVaultNBEncRestore[f_String, OptionsPattern[]] := Module[{dest = OptionValue["Backup"], dry = TrueQ[OptionValue["DryRun"]], abs = ExpandFileName[f], sha, mine, rec, copy},
  If[! StringQ[dest] || ! DirectoryQ[dest], Return[iNBEFail["BackupRequired", "\"Backup\" -> バックアップの置き場 (フォルダ) を渡してください。"]]];
  If[! FileExistsQ[abs], Return[iNBEFail["FileNotFound", "ファイルがありません。"]]];
  If[iNBEFileOpenInFEQ[abs], Return[iNBEFail["NotebookIsOpen", "このノートブックは FE で開いています。閉じてから戻してください。"]]];
  sha = iNBEFileShaHex[abs];
  If[! StringQ[sha], Return[iNBEFail["ReadFailed", "ファイルを読めませんでした。"]]];
  mine = iNBEMigratedFor[Select[iNBEReadMigrated[dest], Lookup[#, "Event", None] === "Migrated" &], abs];
  If[AnyTrue[mine, Lookup[#, "Before", None] === sha &], Return[<|"Status" -> "AlreadyPlain", "Path" -> abs|>]];
  rec = SelectFirst[Reverse[mine], Lookup[#, "After", None] === sha &, None];
  If[rec === None,
    Return[iNBEFail[If[mine === {}, "NoMigrationRecord", "ChangedSinceMigration"],
      If[mine === {}, "このファイルの移行の記録が、この置き場にありません。",
        "移行のあとでファイルが変わっています。写しで置き換えると、そのあとの編集が失われるので戻しません。" <>
        "必要なら、置物を解錠して中身を確かめ、バックアップの写し (" <> FileNameJoin[{dest, mine[[-1, "Backup"]]}] <> ") から手で戻してください。"]]]];
  copy = FileNameJoin[{dest, rec["Backup"], rec["Copy"]}];
  If[iNBEFileShaHex[copy] =!= rec["Before"], Return[iNBEFail["BackupCopyMismatch", "バックアップの写しが、移行の前のファイルと一致しません。戻しません。"]]];
  If[dry, Return[<|"Status" -> "DryRun", "Path" -> abs, "Cells" -> Length[Lookup[rec, "Cells", {}]], "Backup" -> rec["Backup"]|>]];
  If[iNBERestoreBytes[abs, copy, rec["Before"]] =!= True, Return[iNBEFail["RestoreFailed", "写しで置き換えられませんでした。"]]];
  iNBEAppendMigrated[dest, <|"Event" -> "Restored", "At" -> iNBENowUTC[], "Source" -> abs, "Backup" -> rec["Backup"], "From" -> sha, "To" -> rec["Before"]|>];
  iNBEMigJournal[<|"Event" -> "Restore", "Id" -> iNBENotebookId[abs], "Cells" -> Length[Lookup[rec, "Cells", {}]]|>];
  <|"Status" -> "Restored", "Path" -> abs, "Cells" -> Length[Lookup[rec, "Cells", {}]],
    "Next" -> "機密セルは平文でファイルに戻りました (同期フォルダにも上がります)。"|>];
SourceVaultNBEncRestore[___] := iNBEFail["BadArguments", "SourceVaultNBEncRestore[ファイル, \"Backup\" -> 置き場] の形で渡してください。"];

(* 移したファイルの一覧 (2026-12-12、文書 16 の 11.39.11 節)。11.34.3 節の 10 番の式は、記録を Import "Text" と ImportString で読んでいた。
   それでは、正しい UTF-8 の行の日本語のパスは $Failed になって黙って落ちる (版の履歴を消すファイルが一覧から漏れる)。記録の読み方を 1 つにする *)
SourceVaultNBEncMigratedFiles[dest_String] := If[! DirectoryQ[dest],
  iNBEFail["NotFound", "バックアップの置き場 (フォルダ) が見つかりません: SourceVaultNBEncMigratedFiles[\"D:\\\\NBEncBackup\"] の形で渡してください。"],
  Union[Select[Lookup[#, "Source", None] & /@ Select[iNBEReadMigrated[ExpandFileName[dest]], Lookup[#, "Event", None] === "Migrated" &], StringQ]]];
SourceVaultNBEncMigratedFiles[___] := iNBEFail["BadArguments", "SourceVaultNBEncMigratedFiles[バックアップの置き場] の形で渡してください。"];

(* ------------------------------------------------------------
   鍵の版の切り替え (2026-12-08、文書 16 の 11.4.4 節・Inc7)
   鍵の組 nbcell の鍵を新しい版に替えたあと (SourceVaultRotateClassKeyPRF)、古い版で暗号化した置物を、中身を変えずに今の版で暗号化し直す。
   変えるのは NBEnc の Payload・PayloadDigest・KeyVersion・KeyFingerprint と、表示の箱の手がかり (ハッシュの先頭) だけ。
   CellUUID (論理パス "nbcell/<CellUUID>" と索引が使う)・PL・出どころ・スキーマ・説明・作った時刻・変えた時刻 (ModifiedAt)・
   編集の時刻 (CellChangeTimes)・セルのほかのオプション (ExpressionUUID など) は変えない: 中身を編集したのではないので。
   古い版の鍵を外すのは atrest の役目で、今の atrest は Inline の組の古い版を外さない (11.4.4 節)。この関数は鍵に触れるが、外さない。
   既存のファイルを書き換えるので、本番は移行と同じ D11 の関所 (BitLocker で守られた置き場に、今のバイト列と同じ写しがあること) を通す
   ------------------------------------------------------------ *)
iNBECurrentKeyVersion[group_String] := Module[{s = Quiet @ Check[SourceVaultAtRestStatus[], $Failed], v},
  If[! AssociationQ[s], Return[Missing["NoStatus"]]];
  v = Lookup[iNBEAssoc[Lookup[iNBEAssoc[Lookup[s, "KeyGroups", <||>]], group, <||>]], "KeyVersion", Missing[]];
  If[IntegerQ[v], v, Missing["NotInKeyring"]]];

(* 閉じたファイルの、暗号文を持つ置物 (確かめに通るもの) の位置と鍵の版。式を評価しない。
   <|"SHA256", "Rows" -> {<|"CellPath", "CellUUID", "PayloadDigest", "KeyVersion", "Check" (, "Light")|>..}, "Invalid"|>
   か、読めない理由のコード (文字列)。"Light" (暗号文を含む TaggingRules だけのセル) は、withLight のとき、版が cur より古い置物にだけ付ける
   (フォルダを渡されたときに、全部のファイルの暗号文をメモリに持たないため)。ファイルのバイト列は持たない (書いた結果が合わないときはバックアップの写しで戻す) *)
iNBERekeyScan[abs_String, cur_Integer, withLight_ : False] := Module[{hit, b, sha, held, es, rows = {}, invalid = 0},
  (* 置物の印の名前の無いファイルは、丸ごと読まない (フォルダを渡されたとき。Doctor の流し読みと同じ) *)
  hit = Quiet @ Check[Block[{$CharacterEncoding = "ISO8859-1"}, FindList[abs, "\"NBEnc\"", 1]], $Failed];
  If[! ListQ[hit], Return["ReadFailed"]];
  If[hit === {}, Return[<|"SHA256" -> None, "Rows" -> {}, "Invalid" -> 0|>]];
  b = iNBEReadFileBytes[abs];
  If[! ByteArrayQ[b], Return["ReadFailed"]];
  sha = iNBESha256Hex[b];
  held = iNBEHeldNotebook[b];
  If[held === $Failed, Return["NotANotebook"]];
  es = iNBEHeldEntries[iNBEHeldCellsList[held], {}];
  Scan[Function[e, Module[{hc = e[[1]], tr, light, v, raw},
      tr = iNBEHeldTR[hc];
      If[AssociationQ[tr] && tr =!= <||>,
        light = iNBEWithTimes[Cell["", iNBEHeldStyle[hc], TaggingRules -> tr], iNBEHeldTimes[hc]];
        If[SourceVaultNBEncPlaceholderQ[light],
          v = Quiet @ Check[SourceVaultNBEncVerifyCell[light], $Failed];
          raw = iNBERaw[light];
          If[AssociationQ[v] && MemberQ[{"Verified", "Unverified"}, Lookup[v, "Status", None]],
            AppendTo[rows, Join[<|"CellPath" -> e[[2]], "CellUUID" -> raw["CellUUID"], "PayloadDigest" -> Lookup[raw, "PayloadDigest", None],
              "KeyVersion" -> Lookup[raw, "KeyVersion", None], "Check" -> v["Status"],
              (* 2026-12-12: 鍵の組 (暗号化し直すのは nbcell だけ。段 2 の nbcell2 の行は、呼び出し側が外す) *)
              "KeyGroup" -> Lookup[raw, "KeyGroup", None]|>,
              If[TrueQ[withLight] && IntegerQ[Lookup[raw, "KeyVersion", None]] && raw["KeyVersion"] < cur, <|"Light" -> light|>, <||>]]],
            invalid++]]]]], es];
  b = Null;
  <|"SHA256" -> sha, "Rows" -> rows, "Invalid" -> invalid|>];

(* 暗号化し直すのは段 1 (nbcell) の置物だけ。段 2 (nbcell2) の置物の行は外す (2026-12-12、文書 16 の 11.40 節。
   段 2 の版は替えない。行に鍵の組が無い (前の形の) 行は nbcell とみなす) *)
iNBERekeyScanTier1[abs_String, cur_Integer, withLight_ : False] := With[{s = iNBERekeyScan[abs, cur, withLight]},
  If[AssociationQ[s], Append[s, "Rows" -> Select[s["Rows"], Lookup[#, "KeyGroup", $iNBEGroup] === $iNBEGroup &]], s]];

(* 置物の NBEnc を新しい暗号文に替えた記録。<|"Rec", "Digest", "KeyVersion"|> か Failure *)
iNBERekeyRec[light_Cell, b_ByteArray] := Module[{e = iNBERaw[light], enc},
  enc = SourceVaultAtRestEncodeBytes[b, $iNBEGroup, $iNBEGroup <> "/" <> e["CellUUID"],
    "PL" -> e["PrivacyLevel"], "PLProvenance" -> e["PLOrigin"], "ClassId" -> "NotebookCell", "MediaType" -> $iNBEMediaType];
  If[! AssociationQ[enc] || Lookup[enc, "Status", ""] =!= "Encrypted",
    Return[If[FailureQ[enc], enc, iNBEFail["EncodeFailed", "暗号化し直せませんでした。セルは変えていません。"]]]];
  <|"Rec" -> Join[e, <|"KeyVersion" -> enc["KeyVersion"], "KeyFingerprint" -> enc["KeyFingerprint"], "PayloadDigest" -> enc["Digest"],
      "Payload" -> BaseEncode[enc["Bytes"]]|>],
    "Digest" -> enc["Digest"], "KeyVersion" -> enc["KeyVersion"]|>];

(* ファイルの中の置物 c の NBEnc と表示の手がかりだけを替える。ほかのオプションは、その場所のまま残す *)
iNBERekeyApply[c_Cell, rec_Association] := Module[{tr, new, chk},
  tr = iNBEAssoc[iNBECellOpt[c, TaggingRules, <||>]];
  tr["SourceVault"] = Append[iNBEAssoc[Lookup[tr, "SourceVault", <||>]], "NBEnc" -> rec];
  new = Replace[c, (Rule | RuleDelayed)[TaggingRules, _] -> (TaggingRules -> tr), {1}];
  (* 箱は新しい暗号文から作り直す (2026-12-12): 手がかりと、手がかりから作るアイコンが変わる。見出しも今の形 (アイコン + PL) になる。
     Input の置物は元のスタイルで決まる (4 つ目の引数 = 引用符を付けた CellUUID と InterpretationFunction)。CellUUID は変わらない *)
  new = Replace[new, BoxData[b_] :> BoxData[b /. TemplateBox[{u_String, _, _String, ___}, tag_String /; tag === $iNBETemplateTag, ___] :>
      iNBEPlaceholderBoxes[u, iNBEStaticLabel[Lookup[rec, "PrivacyLevel", None], Lookup[rec, "KeyGroup", None]], iNBEHintOfRec[rec],
        Replace[Lookup[rec, "OriginalStyle", "Output"], Except[_String] -> "Output"]]], {1}];
  chk = SourceVaultNBEncVerifyCell[new];
  If[! AssociationQ[chk] || chk["Status"] =!= "Verified" || Lookup[iNBERaw[new], "PayloadDigest", None] =!= rec["PayloadDigest"],
    Return[iNBEFail["PlaceholderCheckFailed", "暗号化し直した置物を確かめられませんでした。このファイルは変えていません。"]]];
  new];

(* NBFileMapCells に渡す関数: 読んだときと同じ置物 (CellUUID・暗号文のハッシュ) のときだけ替える *)
iNBERekeyCellFn[uuid_String, digest_String, rec_Association] := Function[c,
  If[Lookup[iNBERaw[c], "CellUUID", None] =!= uuid || Lookup[iNBERaw[c], "PayloadDigest", None] =!= digest,
    iNBEFail["ChangedCell", "置物が、読んだときと違います。このファイルは変えていません。"],
    iNBERekeyApply[c, rec]]];

(* 書いたあとの確かめ (鍵なし): 置物の数が同じで、替えた置物が新しいハッシュ・今の版で、確かめに通る *)
iNBERekeyPostCheck[abs_String, nBefore_Integer, done_List, cur_Integer] := Module[{fc = SourceVaultNBEncFileCells[abs, "IncludeCells" -> True], got},
  If[! AssociationQ[fc] || fc["Status"] =!= "OK" || fc["Count"] =!= nBefore || fc["DuplicateUUIDs"] =!= {}, Return[False]];
  got = Association[(#CellUUID -> #) & /@ fc["Cells"]];
  AllTrue[done, Function[d, With[{g = Lookup[got, d["CellUUID"], None]},
    AssociationQ[g] && g["PayloadDigest"] === d["Digest"] && g["KeyVersion"] === cur &&
      Lookup[SourceVaultNBEncVerifyCell[g["Cell"]], "Status", None] === "Verified"]]]];

(* Doctor の走査の結果から、古い版の置物のあったファイル (と、鍵の版をまだ数えていない前の版の結果で置物のあったファイル) *)
iNBERekeyFilesFromScan[cur_Integer] := Module[{c = With[{p = iNBEDocPath["cache.json"]}, If[StringQ[p], iNBEReadJSON[p], None]], es},
  If[! AssociationQ[c] || ! AssociationQ[Lookup[c, "Files", None]],
    Return[iNBEFail["NoScan", "Doctor の走査の結果がありません。SourceVaultNBEncDoctorScanStart[] で調べるか、フォルダか .nb のパスを渡してください: SourceVaultNBEncRekey[dir]。"]]];
  es = Select[Values[c["Files"]], AssociationQ[#] && StringQ[Lookup[#, "Path", None]] && AssociationQ[Lookup[#, "Result", None]] &];
  Lookup[Select[es, Function[e, With[{r = e["Result"]},
      iNBEDocNeedsVersionsQ[r] ||
        AnyTrue[Keys[iNBEAssocOr[Lookup[r, "KeyVersions", <||>]]], Function[k, ! StringMatchQ[k, DigitCharacter ..] || FromDigits[k] < cur]]]]], "Path", {}]];

iNBERekeyPerFile[p_Association] := KeyTake[p, {"Path", "Result", "Cells", "Placeholders", "Invalid", "Versions", "Backup", "Index", "Bar"}];

(* D11 の確かめの結果を、ファイルごとの行に書く名前に *)
iNBERekeyGateName[g_] := If[AssociationQ[g], "Found", g];

Options[SourceVaultNBEncRekey] = {"Backup" -> None, "DryRun" -> True, "MaxFiles" -> Infinity, "MaxCells" -> 2000, "Index" -> Automatic, "AllowScript" -> False, "AskAgain" -> False};
SourceVaultNBEncRekey[opts : OptionsPattern[]] := Module[{cur = iNBECurrentKeyVersion[$iNBEGroup], files},
  If[! IntegerQ[cur], Return[iNBEFail["NotReady", "鍵の組 nbcell が台帳にありません (暗号化したセルがまだ無いか、台帳を読めません)。暗号化し直すものはありません。"]]];
  files = iNBERekeyFilesFromScan[cur];
  (* 走査のあとで消えたファイルは外す *)
  If[ListQ[files], files = Select[files, FileExistsQ]];
  Which[
    FailureQ[files], files,
    files === {}, <|"Status" -> "NothingToDo", "KeyVersion" -> cur, "Files" -> 0, "Source" -> "DoctorScan",
      "Next" -> "Doctor の走査の結果に、古い版の置物はありません。走査が古ければ SourceVaultNBEncDoctorScanStart[] で調べ直してください。"|>,
    True, Append[SourceVaultNBEncRekey[files, opts], "Source" -> "DoctorScan"]]];
SourceVaultNBEncRekey[p_String, opts : OptionsPattern[]] := SourceVaultNBEncRekey[{p}, opts];
SourceVaultNBEncRekey[ps : {__String}, OptionsPattern[]] := Module[
  {dry = TrueQ[OptionValue["DryRun"]], dest = OptionValue["Backup"], nmax = OptionValue["MaxFiles"], cmax = OptionValue["MaxCells"], cur, files, plans,
   sel = {}, deferred = 0, ncell = 0, bl = Missing["NotChecked"], backups = None, backupInfo, jobs, sts, r, res, okQ, index, runId, out, desc, totals, rekeyed},
  (* 本番は、台帳を読む前に、FE の外 (台本) からの呼び出しを断る *)
  If[! dry && ! TrueQ[$Notebooks] && ! TrueQ[OptionValue["AllowScript"]] && ! iNBESeamQ[],
    Return[iNBEFail["RunInFrontEnd", "本番の暗号化し直しは、所有者の FE のノートブックで評価してください (キーに触れるのと、開いているノートブックを書き換えないために、FE の一覧を確かめます)。"]]];
  cur = iNBECurrentKeyVersion[$iNBEGroup];
  If[! IntegerQ[cur], Return[iNBEFail["NotReady", "鍵の組 nbcell が台帳にありません (暗号化したセルがまだ無いか、台帳を読めません)。暗号化し直すものはありません。"]]];
  If[! AllTrue[ps, DirectoryQ[#] || FileExistsQ[#] &],
    Return[iNBEFail["NotFound", "渡した場所のうち " <> ToString[Count[ps, _?(! (DirectoryQ[#] || FileExistsQ[#]) &)]] <> " 件が見つかりません。"]]];
  files = DeleteDuplicatesBy[Join @@ (iNBENotebookFiles[ExpandFileName[#]] & /@ ps), iNBEPathKey];
  If[! (IntegerQ[cmax] && cmax > 0), cmax = 2000];
  (* ファイルごとの計画 (鍵なし。暗号文もバイト列も持たない) *)
  plans = Function[f, Module[{s = iNBERekeyScanTier1[f, cur, False], old, uu},
      If[StringQ[s], Return[<|"Path" -> f, "Result" -> s, "Cells" -> 0|>, Module]];
      old = Select[s["Rows"], IntegerQ[#KeyVersion] && #KeyVersion < cur &];
      uu = Lookup[s["Rows"], "CellUUID", {}];
      <|"Path" -> f, "SHA256" -> s["SHA256"], "Cells" -> Length[old],
        "Placeholders" -> Length[s["Rows"]], "Invalid" -> s["Invalid"],
        "Versions" -> iNBEDocVersionCounts[Lookup[s["Rows"], "KeyVersion", {}]],
        "Result" -> Which[! DuplicateFreeQ[uu], "DuplicateUUIDs", old === {}, "UpToDate", True, "WouldRekey"]|>]] /@ files;
  totals[ps0_] := Counts[Lookup[ps0, "Result", {}]];
  (* D11: 書き換えるファイルは、BitLocker で守られた置き場に、今のバイト列と同じ写しがあること (移行と同じ関所)。試しでは、渡されたときだけ調べる *)
  If[StringQ[dest],
    dest = ExpandFileName[dest];
    bl = iNBEBitLockerStatus[dest];
    backups = iNBELoadBackups[dest];
    plans = Function[p, If[p["Result"] === "WouldRekey", Append[p, "Backup" -> iNBERekeyGateName[iNBEBackupFind[backups, p["Path"], p["SHA256"]]]], p]] /@ plans];
  backupInfo = If[StringQ[dest], <|"Destination" -> dest, "BitLockerProtection" -> bl, "Backups" -> Length[backups]|>, "NotChecked"];
  If[dry || NoneTrue[plans, #Result === "WouldRekey" &],
    Return[<|"Status" -> Which[dry && AnyTrue[plans, #Result === "WouldRekey" &], "DryRun", dry, "DryRun", True, "NothingToDo"],
      "KeyVersion" -> cur, "Files" -> Length[files], "Totals" -> totals[plans],
      "Cells" -> <|"WouldRekey" -> Total[Lookup[Select[plans, #Result === "WouldRekey" &], "Cells", {}]]|>,
      "PerFile" -> (iNBERekeyPerFile /@ plans), "Backup" -> backupInfo,
      "Next" -> If[AnyTrue[plans, #Result === "WouldRekey" &],
        "結果を見てから、書き換えるファイルを BitLocker で守られた USB へ写し (SourceVaultNBEncBackup[この結果, \"Destination\" -> 置き場]。文書 16 の D11)、" <>
          "\"Backup\" -> 置き場, \"DryRun\" -> False で本番を行います (所有者の FE で評価。窓 1 回 + PIN + タッチ 1 回で、古い版の置物をまとめて復号し、今の版で暗号化し直します。中身・CellUUID・編集の時刻は変えません)。" <>
          "DuplicateUUIDs は同じ CellUUID の置物が 2 つあるファイルで、書き換えません (置物を写したセルを、片方消してから)。",
        "古い版の置物はありません。"]|>]];
  If[! StringQ[dest],
    Return[iNBEFail["BackupRequired", "本番の暗号化し直しには \"Backup\" -> バックアップの置き場 (SourceVaultNBEncBackup の \"Destination\" と同じフォルダ) が要ります (文書 16 の D11)。" <>
      "試しの結果を SourceVaultNBEncBackup[結果, \"Destination\" -> 置き場] に渡すと、書き換えるファイルだけを写します。"]]];
  If[bl =!= 1, Return[iNBEBitLockerFail[dest, bl]]];
  If[backups === {}, Return[iNBEFail["BackupMissing", "バックアップの置き場に、読めるバックアップがありません。先に SourceVaultNBEncBackup で写してください。"]]];
  If[! TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ[$iNBEGroup], False]],
    Return[iNBEFail["NotReady", "鍵の組 nbcell の準備 (鍵・紙の回復・訓練) が済んでいません。新しい版の鍵を作ったあとの SourceVaultRecoveryDrill[] を済ませてください。"]]];
  (* 今回まわす冊: 写しの無いファイル・開いているファイルは外す。冊は分けない (1 冊の置物は全部まとめて替える) *)
  plans = Function[p, Which[
      p["Result"] =!= "WouldRekey", p,
      p["Backup"] =!= "Found", Append[p, "Result" -> p["Backup"]],
      iNBEFileOpenInFEQ[p["Path"]], Append[p, "Result" -> "NotebookIsOpen"],
      (IntegerQ[nmax] && Length[sel] >= nmax) || (sel =!= {} && ncell + p["Cells"] > cmax), deferred++; Append[p, "Result" -> "Deferred"],
      True, AppendTo[sel, p["Path"]]; ncell += p["Cells"]; p]] /@ plans;
  (* 選んだ冊だけ、古い版の置物の暗号文を読み直す。読んだあとで変わったファイルは外す *)
  plans = Function[p, If[! MemberQ[sel, p["Path"]], p,
      With[{s = iNBERekeyScanTier1[p["Path"], cur, True]},
        Which[
          StringQ[s], Append[p, "Result" -> s],
          s["SHA256"] =!= p["SHA256"], Append[p, "Result" -> "ChangedSinceRead"],
          True, Append[p, "Old" -> Select[s["Rows"], KeyExistsQ[#, "Light"] &]]]]]] /@ plans;
  sel = Lookup[Select[plans, MemberQ[sel, #Path] && #Result === "WouldRekey" &], "Path", {}];
  If[sel === {},
    Return[<|"Status" -> "NothingToDo", "KeyVersion" -> cur, "Files" -> Length[files], "Totals" -> totals[plans], "Deferred" -> deferred,
      "PerFile" -> (iNBERekeyPerFile /@ plans), "Backup" -> backupInfo,
      "Next" -> "書き換えられるファイルがありません。NotInBackup・ChangedSinceBackup は SourceVaultNBEncBackup で写してから、NotebookIsOpen は閉じてから、もう一度評価してください。"|>]];
  (* まとめて 1 回だけ尋ねて復号する *)
  jobs = Join @@ (Function[p, Append[#, "Path" -> p["Path"]] & /@ p["Old"]] /@ Select[plans, MemberQ[sel, #Path] &]);
  sts = iNBEStructure[#Light] & /@ jobs;
  desc = "鍵の版の切り替え: " <> ToString[Length[sel]] <> " 冊・" <> ToString[Length[jobs]] <> " セルを、鍵の組 nbcell の版 " <> ToString[cur] <>
    " で暗号化し直します (中身は変えず、表示もしません)";
  r = SourceVaultAtRestDecodeBytes[Lookup[sts, "Bytes"], ($iNBEGroup <> "/" <> #) & /@ Lookup[sts, "UUID"],
    "Purpose" -> "nbcell-edit", "Description" -> desc, "AskAgain" -> TrueQ[OptionValue["AskAgain"]]];
  If[! AssociationQ[r], Return[If[FailureQ[r], r, iNBEFail["DecodeFailed", "復号できませんでした。何も変えていません。"]]]];
  res = Lookup[r, "Results", {}];
  If[Length[res] =!= Length[jobs] || Lookup[r, "Decoded", 0] === 0,
    Return[With[{ff = FirstCase[res, _Failure, None]}, If[FailureQ[ff], ff, iNBEFail["DecodeFailed", "復号できませんでした。何も変えていません。"]]]]];
  (* 復号できて、平文が Cell 式で、置物が確かめに通る (MAC の鍵が無かった機では、復号のときに取り込まれた鍵で確かめ直す) *)
  okQ = MapThread[Function[{j, b}, ByteArrayQ[b] && MatchQ[iNBEDeserialize[b], _Cell] &&
      (j["Check"] === "Verified" || Lookup[SourceVaultNBEncVerifyCell[j["Light"]], "Status", None] === "Verified")], {jobs, res}];
  index = Switch[OptionValue["Index"], True, True, False, False, _, TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ["nbindex"], False]]];
  runId = iNBERunId[];
  out = Function[p, If[! MemberQ[sel, p["Path"]], p,
      Module[{ks = Flatten[Position[jobs, j_ /; j["Path"] === p["Path"], {1}, Heads -> False]], recs, fns, m, done, gate,
              idx = <|"Written" -> 0, "Exists" -> 0, "Failed" -> 0|>},
        If[! AllTrue[okQ[[ks]], TrueQ], Return[Append[p, "Result" -> "DecodeFailed"], Module]];
        recs = iNBERekeyRec[jobs[[#, "Light"]], res[[#]]] & /@ ks;
        If[! AllTrue[recs, AssociationQ], Return[Append[p, "Result" -> "EncodeFailed"], Module]];
        fns = Association[MapThread[Function[{k, rc}, jobs[[k, "CellPath"]] -> iNBERekeyCellFn[jobs[[k, "CellUUID"]], jobs[[k, "PayloadDigest"]], rc["Rec"]]], {ks, recs}]];
        m = Block[{$iNBEFileBar = None},
          With[{mm = NBAccess`NBFileMapCells[p["Path"], fns, "ExpectedSHA256" -> p["SHA256"], "DryRun" -> False,
            (* :PolicyWaiver: ACC-ELEVATED 暗号化し直しは段 1 の置物 (PL 0.95 以上) の暗号文を書き換えるので書き手の権限 1.0 が要る。定数で、呼び出し側からは上げられない。中身は変えず、本番の前に D11 のバックアップの関所を通し、書く前に読んだときのハッシュを確かめ、書いた後に確かめて合わなければバックアップの写しで戻す *)
            "AccessSpec" -> <|"AccessLevel" -> 1.0|>,
            (* Inc3: バーの無いノート (バーを入れる前に移したもの) にも、同じ書き込みでバーを置く *)
            "DockedCellsFunction" -> iNBEFileBarFn]},
            If[AssociationQ[mm], Append[mm, "Bar" -> iNBEFileBarStatus[mm]], mm]]];
        If[! AssociationQ[m] || m["Status"] =!= "OK",
          Return[Append[p, "Result" -> If[AssociationQ[m], ToString[Lookup[m, "Reason", "MapFailed"]], "MapFailed"]], Module]];
        done = MapThread[<|"CellUUID" -> jobs[[#1, "CellUUID"]], "Digest" -> #2["Digest"], "Plain" -> #1|> &, {ks, recs}];
        If[! iNBERekeyPostCheck[p["Path"], p["Placeholders"] + p["Invalid"], done, cur],
          (* 書いた結果が合わない: バックアップの写し (読んだときと同じハッシュ) で戻す *)
          gate = iNBEBackupFind[backups, p["Path"], p["SHA256"]];
          Return[Append[p, "Result" -> If[AssociationQ[gate] && iNBERestoreBytes[p["Path"], gate["CopyPath"], p["SHA256"]] === True,
            "VerifyFailedRestored", "VerifyFailedRestoreFailed"]], Module]];
        (* 索引: 新しいハッシュの断片を書き (キーは要らない)、I0 を読み直す。古いハッシュの断片は、区画のまとめ (DropAbsent) で落ちる *)
        If[index && Length[DownValues[SourceVault`SourceVaultNBIndexWriteShard]] > 0,
          With[{fc = SourceVaultNBEncFileCells[p["Path"], "IncludeCells" -> True]},
            Scan[Function[d, With[{ph = SelectFirst[Lookup[fc, "Cells", {}], #CellUUID === d["CellUUID"] &, None]},
                With[{w = If[AssociationQ[ph],
                    Quiet @ Check[SourceVault`SourceVaultNBIndexWriteShard[iNBERestoreTimes[iNBEDeserialize[res[[d["Plain"]]]], ph["Cell"]], ph["Cell"]], $Failed], $Failed]},
                  Which[AssociationQ[w] && w["Status"] === "Written", idx["Written"]++, AssociationQ[w] && w["Status"] === "Exists", idx["Exists"]++, True, idx["Failed"]++]]]],
              done]];
          If[Length[DownValues[SourceVault`SourceVaultNBIndexNoteNotebook]] > 0, Quiet @ Check[SourceVault`SourceVaultNBIndexNoteNotebook[p["Path"]], Null]]];
        Join[p, <|"Result" -> "Rekeyed", "Index" -> idx, "Bar" -> Lookup[m, "Bar", "NotSupported"], "SHA256After" -> Lookup[m, "SHA256After", Missing[]]|>]]]] /@ plans;
  res = Null; jobs = Null; sts = Null;
  rekeyed = Total[Lookup[Select[out, #Result === "Rekeyed" &], "Cells", {}]];
  iNBEMigJournal[<|"Event" -> "Rekey", "RunId" -> runId, "KeyVersion" -> cur, "Files" -> Length[sel], "Results" -> totals[out], "Cells" -> rekeyed,
    "Ids" -> Association[iNBENotebookId[#Path] -> #Result & /@ Select[out, MemberQ[sel, #Path] &]]|>];
  <|"Status" -> "Done", "RunId" -> runId, "KeyVersion" -> cur, "Files" -> Length[files], "Totals" -> totals[out],
    "Cells" -> <|"Rekeyed" -> rekeyed|>, "Deferred" -> deferred, "PerFile" -> (iNBERekeyPerFile /@ out), "Backup" -> backupInfo,
    "Index" -> <|"On" -> index, "Written" -> Total[Lookup[Lookup[Select[out, #Result === "Rekeyed" &], "Index", <||>], "Written", 0]],
      "Failed" -> Total[Lookup[Lookup[Select[out, #Result === "Rekeyed" &], "Index", <||>], "Failed", 0]]|>,
    (* Inc3: 書き直したノートの帯 (Added = 置いた・Present = もうあった・Skipped = DockedCells が読めない形) *)
    "Bar" -> Counts[Lookup[Select[out, #Result === "Rekeyed" && KeyExistsQ[#, "Bar"] &], "Bar", {}]],
    "Method" -> Lookup[r, "Method", Null],
    "Next" -> StringJoin[
      If[deferred > 0, "残りが " <> ToString[deferred] <> " 冊あります。もう一度評価すると続きを回します。", ""],
      "索引の古い断片は、SourceVaultNBIndexScan[] を済ませてから SourceVaultNBIndexMerge[\"DropAbsent\" -> True, \"Rekey\" -> True] で落とし、区画を今の版で書き直します。" <>
      "そのあと SourceVaultNBEncDoctorScanStart[] で、古い版の置物が残っていないことを確かめます。" <>
      "古い版の鍵は、そのあと SourceVaultNBEncPurgeOldKeys[] (試し) で外せるかを確かめてから外します (文書 16 の 11.17 節)。"]|>];
SourceVaultNBEncRekey[___] := iNBEFail["BadArguments", "SourceVaultNBEncRekey[] か SourceVaultNBEncRekey[フォルダか .nb のパス] の形で渡してください。"];

(* ------------------------------------------------------------
   古い版の鍵を外す (Inc7、2026-12-09 所有者の決定「外す道を作る」。文書 16 の 11.17 節)
   atrest の SourceVaultAtRestPurgeRetiredKeys は、暗号文をファイルでなくセルや索引に置く組 (nbcell・nbindex) の古い版を、
   自分では数えられないので外さない。ここで版ごとに数えて ("InlineUsage" で渡し)、数え終わっていて 0 の版だけを外させる。
     - nbcell: 2 つのフォルダの .nb を、Doctor の走査の結果 (cache.json) と、今の大きさ・更新時刻で照らす (ファイルは読まない)。
       1 冊でも照らせない (走査のあとで変わった・まだ調べていない・読めなかった)、確かめに通らない置物・版の読めない印がある、
       なら数え終わっていない扱い。確かめに通らない置物を直す道 (古い写しから戻す) には古い版の鍵が要りうるので、先に直してもらう。
     - nbindex: 索引の断片と区画のファイルを、見出しの版ごとに数える (SourceVaultNBIndexStatus["KeyVersions" -> True])。
     - 外すと、暗号化し直す前に取った USB の写しの古い版の置物は読めなくなる。D11 の趣旨 (いつでも読める写しから戻せる) を保つため、
       nbcell の版を外す本番は、置物のあるすべての .nb に、今のファイルと同じ写しが BitLocker の置き場にあることを求める (私の判断)。
   ------------------------------------------------------------ *)
$iNBEPurgeGroups = {"nbcell", "nbindex"};
iNBEIntOr0[x_] := If[IntegerQ[x], x, 0];

iNBEPurgeCellEvidence[] := Module[{roots = iNBEDefaultRoots[], c, cache, files, notCur = 0, notRead = 0, unread = 0, invalid = 0, use = {}, withPh = {}},
  If[roots === {}, Return[<|"Complete" -> False, "Reason" -> "NoRoots", "Files" -> 0|>]];
  c = With[{p = iNBEDocPath["cache.json"]}, If[StringQ[p], iNBEReadJSON[p], None]];
  cache = If[AssociationQ[c] && AssociationQ[Lookup[c, "Files", None]], c["Files"], None];
  If[cache === None, Return[<|"Complete" -> False, "Reason" -> "NoScan", "Files" -> 0|>]];
  files = DeleteDuplicatesBy[Join @@ (iNBENotebookFiles /@ roots), iNBEPathKey];
  Scan[Function[f, Module[{o = Lookup[cache, iNBEPathKey[f], None], r},
      r = If[AssociationQ[o], Lookup[o, "Result", None], None];
      Which[
        (* 走査の結果が無い・古い版の走査・時間の予算で読めなかった・走査のあとで変わった・版をまだ数えていない *)
        ! AssociationQ[r] || Lookup[o, "Version", None] =!= $iNBEDocVersion || TrueQ[Lookup[o, "Stale", False]] ||
            Lookup[o, "Size", None] =!= Quiet[Check[FileByteCount[f], None]] || Lookup[o, "MTime", None] =!= iNBEDocMTime[f] || iNBEDocNeedsVersionsQ[r],
          notCur++,
        MemberQ[{"ReadFailed", "NotANotebook", "TooLargeToScan"}, Lookup[r, "Skipped", None]], notRead++,
        True,
          unread += iNBEIntOr0[Lookup[r, "Unreadable", 0]];
          invalid += Length[Replace[Lookup[r, "Invalid", {}], Except[_List] -> {}]];
          AppendTo[use, iNBEAssocOr[Lookup[r, "KeyVersions", <||>]]];
          If[iNBEIntOr0[Lookup[r, "Verified", 0]] + iNBEIntOr0[Lookup[r, "Unverified", 0]] > 0, AppendTo[withPh, f]]]]], files];
  use = KeySort[Merge[use, Total]];
  <|"Complete" -> (notCur === 0 && notRead === 0 && invalid === 0 && unread === 0 && ! KeyExistsQ[use, "Unknown"]),
    "Reason" -> Which[notCur > 0, "ScanNotCurrent", notRead > 0, "FilesNotRead", invalid > 0, "InvalidPlaceholders",
      unread > 0 || KeyExistsQ[use, "Unknown"], "UnreadableMarks", True, None],
    "Files" -> Length[files], "NotCurrent" -> notCur, "NotRead" -> notRead, "Invalid" -> invalid, "Unreadable" -> unread,
    "Usage" -> use, "WithPlaceholders" -> withPh|>];

iNBEPurgeIndexEvidence[] := Module[{s},
  If[Length[DownValues[SourceVault`SourceVaultNBIndexStatus]] === 0, Return[<|"Complete" -> False, "Reason" -> "IndexNotLoaded", "Files" -> 0|>]];
  s = Quiet @ Check[SourceVault`SourceVaultNBIndexStatus["KeyVersions" -> True], $Failed];
  If[! AssociationQ[s] || ! AssociationQ[Lookup[s, "KeyVersions", None]], Return[<|"Complete" -> False, "Reason" -> "IndexStatusFailed", "Files" -> 0|>]];
  With[{u = s["KeyVersions"], stray = iNBEIntOr0[Lookup[s, "StrayFiles", 0]]},
    <|"Complete" -> (! KeyExistsQ[u, "Unknown"] && stray === 0),
      "Reason" -> Which[KeyExistsQ[u, "Unknown"], "UnreadableIndexFiles", stray > 0, "StrayIndexFiles", True, None],
      "Files" -> iNBEIntOr0[Lookup[s, "Shards", 0]] + iNBEIntOr0[Lookup[s, "Segments", 0]], "Stray" -> stray, "Usage" -> u|>]];

(* 置物のある .nb ごとに、今のファイルと同じ写しが置き場にあるか (D11 の確かめと同じ iNBEBackupFind) *)
iNBEPurgeBackupCheck[dest_String, files_List] := Module[{bl = iNBEBitLockerStatus[dest], backups = iNBELoadBackups[dest], per},
  per = If[backups === {}, ConstantArray["NotInBackup", Length[files]],
    Function[f, With[{sha = iNBEFileShaHex[f]}, If[StringQ[sha], iNBERekeyGateName[iNBEBackupFind[backups, f, sha]], "ReadFailed"]]] /@ files];
  <|"Destination" -> dest, "BitLockerProtection" -> bl, "Backups" -> Length[backups], "Files" -> Length[files],
    "Results" -> Counts[per], "NeedBackup" -> Pick[files, (# =!= "Found") & /@ per]|>];

(* 確認の窓に出す文 (atrest の窓に、数えた範囲と、外すと読めなくなる写しを足す) *)
iNBEPurgeNote["nbcell", e_Association, bk_] := "ノートブックのセルの組 nbcell: $onWork・$offWork の " <> ToString[e["Files"]] <>
  " 冊を Doctor の走査の結果と照らし (走査のあとで大きさも更新時刻も変わっていない)、外す版の置物はありません。" <>
  If[AssociationQ[bk], "置物のある " <> ToString[bk["Files"]] <> " 冊は、BitLocker で守られた置き場に今の写しがあります。", ""] <>
  "外すと、2 つのフォルダの外にあるノートブックの写し (ほかのフォルダ・メールの添付・同期していない別の機の写し)、Dropbox の版の履歴、" <>
  "USB のバックアップのうち暗号化し直す前に取った写し、にある古い版の置物は、二度と読めなくなります。";
iNBEPurgeNote["nbindex", e_Association, _] := "ノートブックの索引の組 nbindex: 索引のファイル " <> ToString[e["Files"]] <>
  " 個に、外す版のものはありません。外すと、古い版で書いた索引の写しは読めなくなります (索引はノートブックから作り直せます)。";
iNBEPurgeNote[___] := "";

$iNBEPurgeAdvice = <|
  "InUse:nbcell" -> "古い版の置物が残っています。SourceVaultNBEncRekey[] で今の版に暗号化し直し、SourceVaultNBEncDoctorScanStart[] で調べ直してから試します。",
  "InUse:nbindex" -> "古い版の索引のファイルが残っています。SourceVaultNBIndexScan[] を済ませてから SourceVaultNBIndexMerge[\"DropAbsent\" -> True, \"Rekey\" -> True] で書き直します。",
  "NoRoots" -> "$onWork・$offWork のフォルダが見つからないので、nbcell は数えられません。",
  "NoScan" -> "Doctor の走査の結果がありません。SourceVaultNBEncDoctorScanStart[] で 2 つのフォルダを調べます。",
  "ScanNotCurrent" -> "Doctor の走査のあとで変わった (か、まだ調べていない) ノートブックがあります。SourceVaultNBEncDoctorScanStart[] で調べ直し、終わったらすぐに試します。",
  "FilesNotRead" -> "読めなかった・大きすぎて調べなかったノートブックがあります (SourceVaultNBEncDoctorReport[] の Skipped)。調べられるようにしてから試します。",
  "InvalidPlaceholders" -> "確かめに通らない置物があります (SourceVaultNBEncDoctorReport[] の Invalid)。古い写しから戻すには古い版の鍵が要りうるので、外す前に直します。",
  "UnreadableMarks" -> "版の読めない機密の印のセルがあります。SourceVaultNBEncDoctorReport[] で場所を見て直してから試します。",
  "IndexNotLoaded" -> "SourceVault_nbindex.wl が読み込まれていないので、nbindex は数えられません。",
  "IndexStatusFailed" -> "索引のファイルを数えられませんでした。SourceVaultNBIndexStatus[\"KeyVersions\" -> True] を確かめます。",
  "UnreadableIndexFiles" -> "見出しを確かめられない索引のファイルがあります (この機に MAC の鍵が無ければ、SourceVaultAtRestUnlock[] のあとで試します)。",
  "StrayIndexFiles" -> "索引のフォルダに、名前の合わないファイルがあります (SourceVaultNBIndexStatus[] の StrayFiles)。",
  "NotReady" -> "今の版の準備 (鍵・紙の回復・訓練) が済んでいません。SourceVaultRecoveryDrill[] を済ませます。"|>;

Options[SourceVaultNBEncPurgeOldKeys] = {"DryRun" -> True, "Backup" -> None, "Groups" -> Automatic, "AllowScript" -> False};
SourceVaultNBEncPurgeOldKeys[OptionsPattern[]] := Module[
  {dry = TrueQ[OptionValue["DryRun"]], dest = OptionValue["Backup"], groups = OptionValue["Groups"], pd, vers, ev = <||>, per, cellQ, any,
   bk = "NotChecked", need = Missing["NotChecked"], evOut, next, inl, now, r, runId},
  (* 本番は、台帳を読む前に、FE の外 (台本) からの呼び出しを断る *)
  If[! dry && ! TrueQ[$Notebooks] && ! TrueQ[OptionValue["AllowScript"]] && ! iNBESeamQ[],
    Return[iNBEFail["RunInFrontEnd", "古い版の鍵を外すのは、所有者の FE のノートブックで評価してください (確認の窓とキーのタッチが要ります)。"]]];
  groups = Replace[groups, Automatic -> $iNBEPurgeGroups];
  If[StringQ[groups], groups = {groups}];
  If[! ListQ[groups] || groups === {} || ! SubsetQ[$iNBEPurgeGroups, groups],
    Return[iNBEFail["BadGroups", "\"Groups\" は {\"nbcell\"}・{\"nbindex\"}・{\"nbcell\", \"nbindex\"} のどれかです。"]]];
  If[Length[DownValues[SourceVault`SourceVaultAtRestPurgeRetiredKeys]] === 0,
    Return[iNBEFail["AtRestNotLoaded", "SourceVault_atrest.wl が読み込まれていません。"]]];
  (* 退役した版 (台帳から。キーは要らない) *)
  pd = Quiet @ Check[SourceVault`SourceVaultAtRestPurgeRetiredKeys["Groups" -> groups], $Failed];
  If[! AssociationQ[pd], Return[If[FailureQ[pd], pd, iNBEFail["KeyringUnreadable", "鍵の台帳を読めません。"]]]];
  vers = Select[Lookup[pd, "Versions", {}], AssociationQ[#] && MemberQ[groups, Lookup[#, "KeyGroup", None]] && IntegerQ[Lookup[#, "KeyVersion", None]] &];
  If[vers === {},
    Return[<|"Status" -> "NothingToDo", "Versions" -> {}, "Next" -> "外す古い版はありません (鍵の組を交代させていないか、もう外してあります)。"|>]];
  (* 数える (セルの中身は読まない) *)
  Scan[Function[g, ev[g] = Switch[g, "nbcell", iNBEPurgeCellEvidence[], "nbindex", iNBEPurgeIndexEvidence[]]],
    Intersection[groups, Lookup[vers, "KeyGroup"]]];
  per = Function[v, Module[{g = v["KeyGroup"], e, n, why},
      e = Lookup[ev, g, <||>];
      n = If[TrueQ[Lookup[e, "Complete", False]],
        iNBEIntOr0[Lookup[e["Usage"], IntegerString[v["KeyVersion"]], Lookup[e["Usage"], v["KeyVersion"], 0]]], Missing["NotCounted"]];
      why = Which[
        ! TrueQ[Lookup[e, "Complete", False]], Lookup[e, "Reason", "NotCounted"],
        n > 0, "InUse",
        ! TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ[g], False]], "NotReady",
        True, None];
      <|"KeyGroup" -> g, "KeyVersion" -> v["KeyVersion"], "Uses" -> n, "Result" -> If[why === None, "WouldPurge", why]|>]] /@ vers;
  any = AnyTrue[per, #Result === "WouldPurge" &];
  cellQ = AnyTrue[per, #KeyGroup === "nbcell" && #Result === "WouldPurge" &];
  (* nbcell の版を外すなら、置物のあるすべての .nb に今の写しがあるか *)
  If[cellQ && StringQ[dest],
    dest = ExpandFileName[dest];
    bk = iNBEPurgeBackupCheck[dest, ev["nbcell"]["WithPlaceholders"]];
    need = bk["NeedBackup"]; bk = KeyDrop[bk, "NeedBackup"]];
  evOut = KeyDrop[#, "WithPlaceholders"] & /@ ev;
  If[KeyExistsQ[ev, "nbcell"], evOut["nbcell"] = Append[evOut["nbcell"], "FilesWithPlaceholders" -> Length[Lookup[ev["nbcell"], "WithPlaceholders", {}]]]];
  next = StringRiffle[DeleteDuplicates[Join[
      Function[p, Switch[p["Result"],
          "WouldPurge", Nothing,
          "InUse", $iNBEPurgeAdvice["InUse:" <> p["KeyGroup"]],
          _, Lookup[$iNBEPurgeAdvice, p["Result"], p["Result"]]]] /@ per,
      Which[
        ! cellQ, {},
        ! StringQ[dest], {"nbcell の版を外すには、\"Backup\" -> BitLocker で守られた置き場 を付けて試し、写しの要るファイル (\"NeedBackup\") を SourceVaultNBEncBackup で写します (外すと、暗号化し直す前に取った写しの置物は読めなくなるため)。"},
        bk["BitLockerProtection"] =!= 1, {"置き場が BitLocker で守られていません (ロック中か、BitLocker が無いか、ファイルと同じドライブ)。"},
        need =!= {}, {ToString[Length[need]] <> " 冊は、今のファイルと同じ写しが置き場にありません。SourceVaultNBEncBackup[結果[\"NeedBackup\"], \"Destination\" -> 置き場] で写してから、もう一度試します。"},
        True, {}],
      If[any && (! cellQ || (StringQ[dest] && bk["BitLockerProtection"] === 1 && need === {})),
        {"\"DryRun\" -> False" <> If[cellQ, " と同じ \"Backup\"", ""] <> " を付けて所有者の FE で評価すると外します (確認の窓 + PIN + タッチ 1 回。取り消せません)。" <>
          "もう 1 台の機では、台帳が同期してから SourceVaultAtRestPurgeRetiredKeys[\"DryRun\" -> False] を評価します (その機に残る鍵を外します。タッチは要りません)。"},
        {}]]], " "];
  If[dry || ! any,
    Return[<|"Status" -> If[dry, "DryRun", "NothingToDo"], "Versions" -> per, "Evidence" -> evOut, "Backup" -> bk, "NeedBackup" -> need, "Next" -> next|>]];
  (* 本番 *)
  If[cellQ,
    If[! StringQ[dest],
      Return[iNBEFail["BackupRequired", "nbcell の古い版を外すには \"Backup\" -> バックアップの置き場 (SourceVaultNBEncBackup の \"Destination\" と同じフォルダ) が要ります。" <>
        "外すと、暗号化し直す前に取った写しの古い版の置物は読めなくなるので、置物のあるすべてのノートブックの今の写しを先に取ります。何も外していません。"]]];
    If[bk["BitLockerProtection"] =!= 1, Return[iNBEBitLockerFail[dest, bk["BitLockerProtection"]]]];
    If[need =!= {},
      Return[iNBEFail["BackupNotCurrent", ToString[Length[need]] <> " 冊は、今のファイルと同じ写しが置き場にありません。試し (\"Backup\" -> 置き場) の結果の \"NeedBackup\" を " <>
        "SourceVaultNBEncBackup で写してから、もう一度評価してください。何も外していません。", <|"NeedBackup" -> Length[need]|>]]]];
  now = UnixTime[];
  inl = Association[Function[g, g -> <|"Complete" -> True, "Usage" -> ev[g]["Usage"], "CheckedAtUnix" -> now, "Source" -> "SourceVaultNBEncPurgeOldKeys",
        "Notes" -> Select[{iNBEPurgeNote[g, ev[g], bk]}, # =!= "" &]|>] /@ Union[Lookup[Select[per, #Result === "WouldPurge" &], "KeyGroup"]]];
  r = SourceVault`SourceVaultAtRestPurgeRetiredKeys["DryRun" -> False, "Groups" -> Keys[inl], "InlineUsage" -> inl];
  If[! AssociationQ[r], Return[If[FailureQ[r], r, iNBEFail["PurgeFailed", "鍵を外せませんでした。"]]]];
  runId = iNBERunId[];
  (* 手元の記録: 数と組・版だけ (パスは書かない) *)
  iNBEMigJournal[<|"Event" -> "PurgeOldKeys", "RunId" -> runId, "Purged" -> Lookup[r, "Purged", {}],
    "Evidence" -> (KeyTake[#, {"Files", "NotCurrent", "NotRead", "Invalid", "Unreadable", "Usage", "FilesWithPlaceholders"}] & /@ evOut),
    "Backup" -> If[AssociationQ[bk], KeyTake[bk, {"BitLockerProtection", "Backups", "Files", "Results"}], bk]|>];
  <|"Status" -> Lookup[r, "Status", "Purged"], "RunId" -> runId, "Purged" -> Lookup[r, "Purged", {}], "StaleRemoved" -> Lookup[r, "StaleRemoved", {}],
    "Versions" -> per, "Evidence" -> evOut, "Backup" -> bk,
    "Next" -> "もう 1 台の機では、台帳が同期してから SourceVaultAtRestPurgeRetiredKeys[\"DryRun\" -> False] を評価します (その機に残る鍵を外します。タッチは要りません)。" <>
      "そのあと SourceVaultNBEncDoctorScanStart[] で調べ直し、外した版の置物が見つかれば PlaceholderKeyVersions にその版が出ます (中身はもう読めません)。"|>];
SourceVaultNBEncPurgeOldKeys[___] := iNBEFail["BadArguments", "SourceVaultNBEncPurgeOldKeys[] か、\"DryRun\" などのオプションを渡してください。"];

(* ------------------------------------------------------------
   振り分けの一覧を別のカーネルで作る (Inc7、2026-12-05。文書 16 の 11.12 節)
   一覧は 2 つのフォルダの全部 (2.6 節の数字で約 24 GB) を読むので長い。所有者の FE につながったカーネルで同期に走らせると FE が待つ
   (feedback-no-sync-long-batch-in-notebook)。そこで:
     - SourceVaultNBEncInventoryStart は、手元の置き場 (LocalState\atrest\nbinventory\<JobId>。Dropbox の外) に台本 run.wls を書き、
       素のカーネル (wolfram.exe -noinit -script) を別のプロセスで起こして、すぐに戻る。ProcessSupervisor があれば、その記録付きで起こす。
     - 別のカーネルは NBAccess と nbenc を読み、SourceVaultNBEncInventory を走らせ、進み (progress.json)・結果 (result.json)・
       終わりの印 (done.json) を書く。結果は JSON (BinaryDeserialize は読んだ式を評価しうるので使わない)。セルの中身は書かない (一覧が返さない)。
       メッセージは画面にも記録にも出さず、名前ごとの数だけを done.json に書く (メッセージにセルの断片が入りうるため。出力の管が詰まらないため)。
     - 起こせなかった・結果を残さずに終わったときは、席 (ライセンスのプロセス数) が足りない可能性と、孤児のカーネルを止めてからやり直すことを返す
       (所有者の指示 2026-08-03。wolfram-license-limits)。
     - 結果にはノートブックのパスが入るので、手元に残すのは新しい 3 回分だけ。
   ------------------------------------------------------------ *)
$iNBEInvLoadChain = {"NBAccess.wl", "NBAccess_crypto.wl", "SourceVault_crypto.wl", "SourceVault_atrest.wl", "SourceVault_nbenc.wl"};
$iNBEInvJobsKeep = 3;
$iNBEInvStaleSeconds = 600;
$iNBEPackageDir = With[{f = $InputFileName}, If[StringQ[f] && f =!= "", DirectoryName[f], None]];
If[! AssociationQ[$iNBEInvProcs], $iNBEInvProcs = <||>];
(* 試験 (Memory の鍵ストア) だけが使う継ぎ目: プロセスを起こす代わりに f[cmd, dir, cfg] を呼ぶ (ProcessObject か None を返す。ほかは起こせなかった扱い) *)
If[! ValueQ[$iNBEInvSpawnSeam], $iNBEInvSpawnSeam = Automatic];

$iNBESeatAdvice = "ライセンスの席 (同時に動かせるカーネルの数) が足りない可能性があります。残っている WolframKernel.exe・wolframscript.exe (孤児のカーネル) を止めて席を空けてから、" <>
  "もう一度始めてください (残りの確かめは端末で tasklist /FI \"IMAGENAME eq WolframKernel.exe\")。";

iNBEInvJobRoot[] := With[{ls = Quiet @ Check[SourceVault`AtRestPrivate`iATLocalStateDir[], None]},
  If[StringQ[ls], FileNameJoin[{ls, "atrest", "nbinventory"}], None]];
iNBEInvJobDir[id_String] := With[{r = iNBEInvJobRoot[]},
  If[StringQ[r] && StringMatchQ[id, RegularExpression["inv-[0-9A-Za-z\\-]+"]], FileNameJoin[{r, id}], None]];
iNBEInvJobDir[_] := None;
iNBEJobFile[id_String, name_String] := With[{d = iNBEInvJobDir[id]}, If[StringQ[d], FileNameJoin[{d, name}], None]];
(* 古い順。並びは job.json の開始時刻で決める (JobId の時刻は秒までなので、同じ秒に始めた回の順が名前では決まらない) *)
iNBEInvJobIds[] := With[{r = iNBEInvJobRoot[]},
  If[StringQ[r] && DirectoryQ[r],
    SortBy[Select[FileNameTake /@ Select[FileNames["inv-*", r], DirectoryQ], StringQ[iNBEInvJobDir[#]] &],
      {Replace[Lookup[iNBEAssocOr[iNBEReadJSON[FileNameJoin[{r, #, "job.json"}]]], "StartedAtAbs", 0], Except[_?NumericQ] -> 0], #} &],
    {}]];

iNBEJSONSafe[x_] := x /. {_Missing -> Null, DirectedInfinity[___] -> Null};
iNBEWriteJSON[path_String, a_] := With[{b = Quiet @ Check[ExportByteArray[iNBEJSONSafe[a], "RawJSON", "Compact" -> True], $Failed]},
  If[ByteArrayQ[b], iNBEWriteBytesAtomic[path, b], $Failed]];
iNBEWriteJSON[_, _] := $Failed;
iNBEReadJSON[path_String] := If[! FileExistsQ[path], None,
  With[{b = iNBEReadFileBytes[path]}, If[! ByteArrayQ[b] || Length[b] === 0, None,
    With[{x = Quiet @ Check[ImportByteArray[b, "RawJSON"], $Failed]}, If[AssociationQ[x], x, None]]]]];
iNBEReadJSON[_] := None;
iNBEAssocOr[x_] := If[AssociationQ[x], x, <||>];

(* 素のカーネル (init.m を読まない)。見つからなければ wolframscript *)
iNBEInvKernelCommand[run_String] := Module[{k = SelectFirst[{
      FileNameJoin[{$InstallationDirectory, "wolfram.exe"}],
      FileNameJoin[{$InstallationDirectory, "SystemFiles", "Kernel", "Binaries", $SystemID, "wolfram.exe"}],
      FileNameJoin[{$InstallationDirectory, "wolfram"}],
      FileNameJoin[{$InstallationDirectory, "SystemFiles", "Kernel", "Binaries", $SystemID, "wolfram"}]}, FileExistsQ, None]},
  If[StringQ[k], {k, "-noinit", "-noprompt", "-script", run}, {"wolframscript", "-file", run}]];

(* 台本は ASCII だけで書く (素のカーネルは -script のファイルを ShiftJIS で読むことがあるため。パスの日本語は \:xxxx にする)。
   ToString[.., CharacterEncoding -> "ASCII"] はバックスラッシュを逃がさない (C:\tmp が TAB になる) ので使わない (2026-12-05 に確かめた) *)
iNBEAsciiInputForm[x_] := StringReplace[ToString[x, InputForm],
  c : RegularExpression["[^\\x00-\\x7F]"] :> With[{n = First[ToCharacterCode[c]]},
    If[n <= 65535, "\\:" <> IntegerString[n, 16, 4], "\\|" <> IntegerString[n, 16, 6]]]];
(* 走らせる本体は cfg の "RunFunction" (この文脈の iNBE.. の名前。既定は一覧の iNBEInvJobRun)。Doctor の走査 (iNBEDocJobRun) も同じ台本を使う *)
iNBEInvDriverText[cfg_Association] := With[{
    fn = "SourceVault`NBEncPrivate`" <> With[{f = Lookup[cfg, "RunFunction", None]}, If[StringQ[f] && StringMatchQ[f, RegularExpression["iNBE[A-Za-z]+"]], f, "iNBEInvJobRun"]],
    purpose = With[{p = Lookup[cfg, "Purpose", None]}, If[StringQ[p] && StringMatchQ[p, RegularExpression["[A-Za-z0-9 ,.()]+"]], p,
      "makes the inventory of the marked cells (document 16, section 11.12)"]]},
  StringJoin[
  "(* written by SourceVault_nbenc.wl: a separate kernel that ", purpose, ". Do not edit. *)\n",
  "$Messages = {}; $Output = {};\n",
  "Global`$NBEncInventoryJob = ", iNBEAsciiInputForm[cfg], ";\n",
  "Block[{$CharacterEncoding = \"UTF-8\"},\n",
  "  Quiet[Scan[Get[FileNameJoin[{Global`$NBEncInventoryJob[\"PackageDir\"], #}]] &, Global`$NBEncInventoryJob[\"Load\"]]]];\n",
  "If[Length[DownValues[", fn, "]] > 0,\n",
  "  ", fn, "[Global`$NBEncInventoryJob],\n",
  "  Export[FileNameJoin[{Global`$NBEncInventoryJob[\"Dir\"], \"done.json\"}], <|\"Status\" -> \"Failed\", \"Reason\" -> \"LoadFailed\"|>, \"RawJSON\"]];\n",
  "Exit[0];\n"]];

(* 別のカーネルの中で走る本体 (試験では、同じカーネルの中で呼ぶ) *)
iNBEInvJobRun[cfg_Association] := Module[{dir = cfg["Dir"], t0 = AbsoluteTime[], last = -Infinity, msgs = <||>, handler, pf, inv, ok},
  (* 数えるのは出るはずだったメッセージだけ (印が True)。Off のもの (General::newsym など) と、一覧の中の Quiet で抑えたものは数えない *)
  handler = Function[m, With[{k = Replace[m, {Hold[Message[MessageName[s_Symbol, t_String], ___], True] :> (SymbolName[Unevaluated[s]] <> "::" <> t), _ -> None}]},
    If[StringQ[k], msgs[k] = Lookup[msgs, k, 0] + 1]]];
  Internal`AddHandler["Message", handler];
  pf = Function[{d, t}, If[d === t || AbsoluteTime[] - last >= 2.,
    last = AbsoluteTime[];
    iNBEWriteJSON[FileNameJoin[{dir, "progress.json"}], <|"Done" -> d, "Total" -> t, "AtAbs" -> AbsoluteTime[], "At" -> iNBENowUTC[]|>]]];
  inv = WithCleanup[
    Block[{$Messages = {}}, SourceVaultNBEncInventory[cfg["Roots"], "MaxFiles" -> Lookup[cfg, "MaxFiles", Infinity], "ProgressFunction" -> pf]],
    Internal`RemoveHandler["Message", handler]];
  ok = AssociationQ[inv] && Lookup[inv, "Status", None] === "OK" && iNBEWriteJSON[FileNameJoin[{dir, "result.json"}], inv] =!= $Failed;
  iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], Join[
    If[ok, <|"Status" -> "OK", "Totals" -> inv["Totals"], "Skipped" -> Lookup[inv, "Skipped", <||>]|>,
      <|"Status" -> "Failed", "Reason" -> If[AssociationQ[inv] && Lookup[inv, "Status", None] === "OK", "WriteFailed", "InventoryFailed"]|>],
    <|"Seconds" -> Round[AbsoluteTime[] - t0], "FinishedAt" -> iNBENowUTC[], "Messages" -> msgs|>]];
  ok];

iNBEInvSpawn[cmd_List, dir_String, deadline_, cfg_Association] := Which[
  iNBESeamQ[] && $iNBEInvSpawnSeam =!= Automatic,
    With[{p = $iNBEInvSpawnSeam[cmd, dir, cfg]}, If[MatchQ[p, _ProcessObject | None], p, $Failed]],
  Length[DownValues[ClaudeRuntime`ClaudeSupervisedStartProcess]] > 0,
    With[{r = Quiet @ Check[ClaudeRuntime`ClaudeSupervisedStartProcess[cmd, With[{t = Lookup[cfg, "SupervisorTag", None]}, If[StringQ[t], t, "nbenc-inventory"]],
        "DoneMarker" -> FileNameJoin[{dir, "done.json"}], "DeadlineSeconds" -> If[NumericQ[deadline] && deadline > 0, deadline, 10800],
        "ProcessOptions" -> {ProcessDirectory -> dir}], $Failed]},
      If[AssociationQ[r] && MatchQ[Lookup[r, "Process", None], _ProcessObject], r["Process"], $Failed]],
  True,
    With[{p = Quiet @ Check[StartProcess[cmd, ProcessDirectory -> dir], $Failed]}, If[MatchQ[p, _ProcessObject], p, $Failed]]];

(* 1 回分の状態。読むのは手元の小さい JSON と、このカーネルが起こしたプロセスの状態だけ *)
iNBEInvState[id_String] := Module[{dir = iNBEInvJobDir[id], job, done, prog, proc, alive = None, code = Missing[], now = AbsoluteTime[], lastAbs, state, started},
  If[! StringQ[dir] || ! DirectoryQ[dir], Return[<|"Status" -> "NotFound", "JobId" -> id|>]];
  job = iNBEAssocOr[iNBEReadJSON[FileNameJoin[{dir, "job.json"}]]];
  done = iNBEReadJSON[FileNameJoin[{dir, "done.json"}]];
  prog = iNBEAssocOr[iNBEReadJSON[FileNameJoin[{dir, "progress.json"}]]];
  proc = Lookup[$iNBEInvProcs, id, None];
  If[MatchQ[proc, _ProcessObject] && done === None,
    alive = Quiet @ Check[ProcessStatus[proc], "Unknown"];
    If[alive === "Finished",
      done = iNBEReadJSON[FileNameJoin[{dir, "done.json"}]];
      code = Quiet @ Check[ProcessInformation[proc, "ExitCode"], Missing[]]]];
  started = Lookup[job, "StartedAtAbs", None];
  lastAbs = Max[Select[{Lookup[prog, "AtAbs", None], started}, NumericQ], -Infinity];
  state = Which[
    AssociationQ[done] && Lookup[done, "Status", None] === "OK" && FileExistsQ[FileNameJoin[{dir, "result.json"}]], "Done",
    AssociationQ[done] && Lookup[done, "Status", None] === "Cancelled", "Cancelled",
    AssociationQ[done], "Failed",
    alive === "Running", "Running",
    alive === "Finished", "Exited",
    now - lastAbs <= $iNBEInvStaleSeconds, "Running",
    True, "Unknown"];
  Join[<|"Status" -> state, "JobId" -> id, "StartedAt" -> Lookup[job, "StartedAt", Missing[]],
      "Done" -> Lookup[prog, "Done", Missing[]], "Total" -> Lookup[prog, "Total", Missing[]],
      "Seconds" -> Which[AssociationQ[done] && NumericQ[Lookup[done, "Seconds", None]], done["Seconds"], NumericQ[started], Round[now - started], True, Missing[]]|>,
    Switch[state,
      "Done", <|"Totals" -> Lookup[done, "Totals", <||>], "Next" -> "SourceVaultNBEncInventoryView[] で振り分けます (結果の式は SourceVaultNBEncInventoryLoad[])。"|>,
      "Running", <|"Next" -> "作っている最中です (このカーネルは待ちません)。止めるときは SourceVaultNBEncInventoryCancel[]。"|>,
      "Cancelled", <|"Next" -> "止めました。やり直すときは SourceVaultNBEncInventoryStart[]。"|>,
      "Failed", With[{why = ToString[Lookup[done, "Reason", "Unknown"]]},
        <|"Reason" -> why, "Next" -> If[why === "KernelNotStarted", "別のカーネルを起こせませんでした。" <> $iNBESeatAdvice,
          "一覧を作れませんでした (" <> why <> ")。SourceVaultNBEncInventoryStart[] でやり直してください。"]|>],
      "Exited", <|"ExitCode" -> code, "Next" -> "別のカーネルが結果を残さずに終わりました。" <> $iNBESeatAdvice|>,
      _, <|"Next" -> "このカーネルからは別のカーネルの様子が見えず (カーネルを起動し直した後など)、進みの知らせも途絶えています。止まっている可能性が高いので、" <>
        "SourceVaultNBEncInventoryCancel[] のあと SourceVaultNBEncInventoryStart[] でやり直してください。"|>]]];

iNBEInvPrune[] := Module[{ids = iNBEInvJobIds[], old},
  old = Drop[ids, -Min[Length[ids], $iNBEInvJobsKeep]];
  Scan[Function[id, If[iNBEInvState[id]["Status"] =!= "Running",
      With[{d = iNBEInvJobDir[id]}, If[StringQ[d], Quiet @ DeleteDirectory[d, DeleteContents -> True]]];
      $iNBEInvProcs = KeyDrop[$iNBEInvProcs, id]; $iNBEInvViews = KeyDrop[$iNBEInvViews, id]]], old]];

iNBEInvShapeQ[inv_] := AssociationQ[inv] && Lookup[inv, "Status", None] === "OK" && ListQ[Lookup[inv, "Files", None]] &&
  AllTrue[inv["Files"], AssociationQ[#] && StringQ[Lookup[#, "Path", None]] && ListQ[Lookup[#, "Candidates", None]] &&
    AllTrue[#["Candidates"], Function[c, AssociationQ[c] && MatchQ[Lookup[c, "CellPath", None], {__Integer?Positive}]]] &];

Options[SourceVaultNBEncInventoryStart] = {"MaxFiles" -> Infinity, "DeadlineSeconds" -> 10800};
SourceVaultNBEncInventoryStart[opts : OptionsPattern[]] := With[{roots = iNBEDefaultRoots[]},
  If[roots === {}, iNBEFail["NoRoots", "$onWork・$offWork のフォルダが見つかりません。フォルダを渡してください: SourceVaultNBEncInventoryStart[dir]。"],
    SourceVaultNBEncInventoryStart[roots, opts]]];
SourceVaultNBEncInventoryStart[p_String, opts : OptionsPattern[]] := SourceVaultNBEncInventoryStart[{p}, opts];
SourceVaultNBEncInventoryStart[ps : {__String}, OptionsPattern[]] := Module[
  {root = iNBEInvJobRoot[], roots = ExpandFileName /@ ps, mf = OptionValue["MaxFiles"], running, id, dir, cfg, run, proc},
  If[! StringQ[root], Return[iNBEFail["NoLocalState", "手元の状態の置き場 (LocalState) が決まっていません。SourceVault を読み込んでから呼んでください。"]]];
  If[! AllTrue[roots, DirectoryQ[#] || FileExistsQ[#] &],
    Return[iNBEFail["NotFound", "渡した場所のうち " <> ToString[Count[roots, _?(! (DirectoryQ[#] || FileExistsQ[#]) &)]] <> " 件が見つかりません。"]]];
  If[! StringQ[$iNBEPackageDir] || ! AllTrue[$iNBEInvLoadChain, FileExistsQ[FileNameJoin[{$iNBEPackageDir, #}]] &],
    Return[iNBEFail["PackageNotFound", "パッケージのフォルダが分かりません。SourceVault_nbenc.wl をファイルから読み込み直してください。"]]];
  running = SelectFirst[Reverse[iNBEInvJobIds[]], iNBEInvState[#]["Status"] === "Running" &, None];
  If[StringQ[running], Return[<|"Status" -> "AlreadyRunning", "JobId" -> running,
    "Next" -> "一覧を作っている最中です。進みは SourceVaultNBEncInventoryStatus[]、止めるときは SourceVaultNBEncInventoryCancel[]。"|>]];
  id = "inv-" <> iNBERunId[];
  dir = FileNameJoin[{root, id}];
  If[! DirectoryQ[Quiet @ Check[CreateDirectory[dir, CreateIntermediateDirectories -> True], $Failed]],
    Return[iNBEFail["JobDirFailed", "手元の置き場にフォルダを作れませんでした。"]]];
  cfg = <|"JobId" -> id, "Dir" -> dir, "Roots" -> roots, "MaxFiles" -> If[IntegerQ[mf] && mf >= 0, mf, Infinity],
    "PackageDir" -> $iNBEPackageDir, "Load" -> $iNBEInvLoadChain|>;
  run = FileNameJoin[{dir, "run.wls"}];
  If[iNBEWriteJSON[FileNameJoin[{dir, "job.json"}], <|"Kind" -> "SourceVaultNBEncInventoryJob", "JobId" -> id, "StartedAt" -> iNBENowUTC[],
        "StartedAtAbs" -> AbsoluteTime[], "Roots" -> roots, "MaxFiles" -> cfg["MaxFiles"]|>] === $Failed ||
      iNBEWriteBytesAtomic[run, StringToByteArray[iNBEInvDriverText[cfg], "ISO8859-1"]] === $Failed,
    Return[iNBEFail["JobDirFailed", "手元の置き場に台本を書けませんでした。"]]];
  proc = iNBEInvSpawn[iNBEInvKernelCommand[run], dir, OptionValue["DeadlineSeconds"], cfg];
  If[proc === $Failed,
    iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], <|"Status" -> "Failed", "Reason" -> "KernelNotStarted", "FinishedAt" -> iNBENowUTC[]|>];
    Return[iNBEFail["KernelNotStarted", "別のカーネルを起こせませんでした。" <> $iNBESeatAdvice, <|"JobId" -> id|>]]];
  If[MatchQ[proc, _ProcessObject], $iNBEInvProcs[id] = proc];
  iNBEInvPrune[];
  <|"Status" -> "Started", "JobId" -> id, "Roots" -> Length[roots],
    "Next" -> "別のカーネルで一覧を作っています (このカーネルは待ちません)。進みは SourceVaultNBEncInventoryStatus[]、終わったら SourceVaultNBEncInventoryView[] で振り分けます。"|>];
SourceVaultNBEncInventoryStart[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventoryStart[] か SourceVaultNBEncInventoryStart[フォルダ] の形で渡してください。"];

SourceVaultNBEncInventoryStatus[] := With[{ids = iNBEInvJobIds[]},
  If[ids === {}, <|"Status" -> "None", "Next" -> "まだ一覧を作っていません。SourceVaultNBEncInventoryStart[] で始めます (別のカーネルで作ります)。"|>,
    iNBEInvState[Last[ids]]]];
SourceVaultNBEncInventoryStatus[id_String] := With[{s = iNBEInvState[id]},
  If[s["Status"] === "NotFound", iNBEFail["NotFound", "その JobId の一覧は手元にありません。"], s]];
SourceVaultNBEncInventoryStatus[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventoryStatus[] か SourceVaultNBEncInventoryStatus[JobId] の形で渡してください。"];

SourceVaultNBEncInventoryCancel[] := With[{ids = iNBEInvJobIds[]},
  If[ids === {}, iNBEFail["NoJob", "止める一覧がありません。"], SourceVaultNBEncInventoryCancel[Last[ids]]]];
SourceVaultNBEncInventoryCancel[id_String] := Module[{st = iNBEInvState[id], proc = Lookup[$iNBEInvProcs, id, None], dir = iNBEInvJobDir[id]},
  Which[
    st["Status"] === "NotFound", iNBEFail["NotFound", "その JobId の一覧は手元にありません。"],
    MemberQ[{"Done", "Failed", "Cancelled", "Exited"}, st["Status"]], <|"Status" -> "NotRunning", "JobId" -> id, "State" -> st["Status"]|>,
    st["Status"] === "Running" && ! MatchQ[proc, _ProcessObject],
      iNBEFail["NotInThisKernel", "この一覧の別のカーネルは、このカーネルが起こしたものではないので止められません (カーネルを起動し直した後など)。" <>
        "終わるのを待つか、端末で tasklist /FI \"IMAGENAME eq WolframKernel.exe\" を見て止めてください。", <|"JobId" -> id|>],
    True,
      If[MatchQ[proc, _ProcessObject], Quiet @ Check[KillProcess[proc], Null]];
      iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], <|"Status" -> "Cancelled", "FinishedAt" -> iNBENowUTC[]|>];
      <|"Status" -> "Cancelled", "JobId" -> id|>]];
SourceVaultNBEncInventoryCancel[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventoryCancel[] か SourceVaultNBEncInventoryCancel[JobId] の形で渡してください。"];

SourceVaultNBEncInventoryLoad[] := With[{id = SelectFirst[Reverse[iNBEInvJobIds[]], iNBEInvState[#]["Status"] === "Done" &, None]},
  If[StringQ[id], SourceVaultNBEncInventoryLoad[id], iNBEFail["NoResult", "終わった一覧が手元にありません。SourceVaultNBEncInventoryStart[] で作ります。"]]];
SourceVaultNBEncInventoryLoad[id_String] := Module[{st = iNBEInvState[id], inv, job},
  If[st["Status"] =!= "Done", Return[iNBEFail["NotDone", "この一覧はまだできていません (" <> ToString[st["Status"]] <> ")。", <|"JobId" -> id|>]]];
  inv = iNBEReadJSON[iNBEJobFile[id, "result.json"]];
  If[! iNBEInvShapeQ[inv], Return[iNBEFail["ResultUnreadable", "一覧の結果を読めませんでした (壊れているか、形が違います)。SourceVaultNBEncInventoryStart[] で作り直してください。", <|"JobId" -> id|>]]];
  job = iNBEAssocOr[iNBEReadJSON[iNBEJobFile[id, "job.json"]]];
  Join[inv, <|"JobId" -> id, "StartedAt" -> Lookup[job, "StartedAt", Missing[]], "Roots" -> Lookup[job, "Roots", {}]|>]];
SourceVaultNBEncInventoryLoad[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventoryLoad[] か SourceVaultNBEncInventoryLoad[JobId] の形で渡してください。"];

(* ------------------------------------------------------------
   全部の写しを別のカーネルで (2026-12-12。文書 16 の 11.34 節)
   - 所有者の決定 (2026-12-12): Inc7 の移行の前の写し (D11) は、$onWork・$offWork のすべての .nb を、文書 13 と同じ D: (BitLocker の SD カード) へ写す。
   - 約 1,900 冊・24 GB を写して読み直すので、所有者の FE を待たせないよう、一覧・Doctor と同じ台本 (iNBEInvDriverText) で別のカーネルに走らせる。
   - 写す本体は SourceVaultNBEncBackup そのもの (D11 の関所・空きの確かめ・目録の形は同じ)。別のカーネルがファイルの一覧を作ってから渡す。
   - 手元 (LocalState) に書くのは数と理由のコードだけ。ノートブックのパスは書かない (写せなかったファイルは USB の目録の Failed にある)。
   - 回は 1 つだけ持つ (Doctor と同じ)。写しかけのフォルダには目録が無いので、移行の確かめ (iNBELoadBackups) には使われない。
   ------------------------------------------------------------ *)
If[! ValueQ[$iNBEBakProc], $iNBEBakProc = None];
iNBEBakJobDir[] := With[{ls = Quiet @ Check[SourceVault`AtRestPrivate`iATLocalStateDir[], None]},
  If[StringQ[ls], FileNameJoin[{ls, "atrest", "nbbackup", "job"}], None]];

(* 別のカーネルの中で走る本体 (試験では、同じカーネルの中で呼ぶ)。メッセージは数えるだけ (iNBEInvJobRun と同じ) *)
iNBEBakJobRun[cfg_Association] := Module[{dir = cfg["Dir"], t0 = AbsoluteTime[], last = -Infinity, msgs = <||>, handler, pf, files, r, ok},
  handler = Function[m, With[{k = Replace[m, {Hold[Message[MessageName[s_Symbol, t_String], ___], True] :> (SymbolName[Unevaluated[s]] <> "::" <> t), _ -> None}]},
    If[StringQ[k], msgs[k] = Lookup[msgs, k, 0] + 1]]];
  Internal`AddHandler["Message", handler];
  pf = Function[{d, t}, If[d === t || d === 0 || AbsoluteTime[] - last >= 2.,
    last = AbsoluteTime[];
    iNBEWriteJSON[FileNameJoin[{dir, "progress.json"}], <|"Done" -> d, "Total" -> t, "AtAbs" -> AbsoluteTime[], "At" -> iNBENowUTC[]|>]]];
  r = WithCleanup[
    Block[{$Messages = {}},
      files = DeleteDuplicatesBy[Join @@ (iNBENotebookFiles /@ cfg["Roots"]), iNBEPathKey];
      (* 一覧を作ったらすぐ全体の冊数を知らせる (空き・BitLocker の確かめで断っても、何冊を写すはずだったかが残る) *)
      pf[0, Length[files]];
      If[files === {}, iNBEFail["NoFiles", "写す .nb がありません。"],
        SourceVaultNBEncBackup[files, "Destination" -> cfg["Destination"], "ProgressFunction" -> pf]]],
    Internal`RemoveHandler["Message", handler]];
  ok = AssociationQ[r] && MemberQ[{"Done", "Partial"}, Lookup[r, "Status", None]];
  iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], Join[
    If[ok,
      <|"Status" -> "OK", "Result" -> r["Status"], "Stamp" -> r["Stamp"], "Files" -> r["Files"], "Bytes" -> r["Bytes"],
        "FailedCount" -> Length[r["Failed"]], "Failed" -> Counts[Lookup[r["Failed"], "Reason", {}]], "BitLockerProtection" -> r["BitLockerProtection"]|>,
      <|"Status" -> "Failed", "Reason" -> If[FailureQ[r], First[r], "BackupFailed"],
        "Message" -> If[FailureQ[r], iNBEFailText[r], ""],
        "Detail" -> If[FailureQ[r], KeyTake[r[[2]], {"NeedBytes", "FreeBytes", "BitLockerProtection"}], <||>]|>],
    <|"Seconds" -> Round[AbsoluteTime[] - t0], "FinishedAt" -> iNBENowUTC[], "Messages" -> msgs|>]];
  ok];

(* 回の様子。読むのは手元の小さい JSON と、このカーネルが起こしたプロセスの状態だけ *)
iNBEBakJobState[] := Module[{dir = iNBEBakJobDir[], job, done, prog, alive = None, code = Missing[], now = AbsoluteTime[], started, lastAbs, state, dest},
  If[! StringQ[dir] || ! FileExistsQ[FileNameJoin[{dir, "job.json"}]], Return[<|"Status" -> "None"|>]];
  job = iNBEAssocOr[iNBEReadJSON[FileNameJoin[{dir, "job.json"}]]];
  done = iNBEReadJSON[FileNameJoin[{dir, "done.json"}]];
  prog = iNBEAssocOr[iNBEReadJSON[FileNameJoin[{dir, "progress.json"}]]];
  If[MatchQ[$iNBEBakProc, _ProcessObject] && done === None,
    alive = Quiet @ Check[ProcessStatus[$iNBEBakProc], "Unknown"];
    If[alive === "Finished",
      done = iNBEReadJSON[FileNameJoin[{dir, "done.json"}]];
      code = Quiet @ Check[ProcessInformation[$iNBEBakProc, "ExitCode"], Missing[]]]];
  started = Lookup[job, "StartedAtAbs", None];
  lastAbs = Max[Select[{Lookup[prog, "AtAbs", None], started}, NumericQ], -Infinity];
  dest = Lookup[job, "Destination", Missing[]];
  state = Which[
    AssociationQ[done] && Lookup[done, "Status", None] === "OK", "Done",
    AssociationQ[done] && Lookup[done, "Status", None] === "Cancelled", "Cancelled",
    AssociationQ[done], "Failed",
    alive === "Running", "Running",
    alive === "Finished", "Exited",
    now - lastAbs <= $iNBEInvStaleSeconds, "Running",
    True, "Unknown"];
  Join[<|"Status" -> state, "JobId" -> Lookup[job, "JobId", Missing[]], "StartedAt" -> Lookup[job, "StartedAt", Missing[]], "Destination" -> dest,
      "Done" -> Lookup[prog, "Done", Missing[]], "Total" -> Lookup[prog, "Total", Missing[]],
      "Seconds" -> Which[AssociationQ[done] && NumericQ[Lookup[done, "Seconds", None]], done["Seconds"], NumericQ[started], Round[now - started], True, Missing[]]|>,
    Switch[state,
      "Done", Join[KeyTake[done, {"Result", "Stamp", "Files", "Bytes", "FailedCount", "Failed", "BitLockerProtection"}],
        <|"Next" -> StringJoin[
          If[IntegerQ[Lookup[done, "FailedCount", 0]] && done["FailedCount"] > 0,
            "写せなかったファイルが " <> ToString[done["FailedCount"]] <> " 冊あります (理由ごとの数は \"Failed\"、パスは置き場の " <> ToString[Lookup[done, "Stamp", "<Stamp>"]] <>
              "\\MANIFEST.json の Failed)。そのファイルは移行で断られます (NotInBackup)。" <>
              "写し足すときは SourceVaultNBEncBackup[目録の Failed のパス, \"Destination\" -> 置き場] で、別の回として写します (移行はどの回の写しも探します。文書 16 の 11.36 節)。", ""],
          "次は SourceVaultNBEncInventoryStart[] で振り分けの一覧を作ります。移行の \"Backup\" には、この置き場 (" <> ToString[dest] <> ") を渡します。"]|>],
      "Running", <|"Next" -> "写している最中です (このカーネルは待ちません)。止めるときは SourceVaultNBEncBackupCancel[]。"|>,
      "Cancelled", <|"Next" -> "止めました。写しかけのフォルダには目録が無いので、移行の確かめには使われません (要らなければ置き場から消してください)。やり直すときは SourceVaultNBEncBackupStart[\"Destination\" -> 置き場]。"|>,
      "Failed", With[{why = ToString[Lookup[done, "Reason", "Unknown"]], msg = Lookup[done, "Message", ""]},
        <|"Reason" -> why, "Detail" -> iNBEAssocOr[Lookup[done, "Detail", <||>]],
          "Next" -> Which[why === "KernelNotStarted", "別のカーネルを起こせませんでした。" <> $iNBESeatAdvice,
            StringQ[msg] && msg =!= "", msg,
            True, "写せませんでした (" <> why <> ")。SourceVaultNBEncBackupStart[\"Destination\" -> 置き場] でやり直してください。"]|>],
      "Exited", <|"ExitCode" -> code, "Next" -> "別のカーネルが結果を残さずに終わりました。" <> $iNBESeatAdvice|>,
      _, <|"Next" -> "このカーネルからは別のカーネルの様子が見えず (カーネルを起動し直した後など)、進みの知らせも途絶えています。止まっている可能性が高いので、" <>
        "SourceVaultNBEncBackupCancel[] のあと SourceVaultNBEncBackupStart[\"Destination\" -> 置き場] でやり直してください。"|>]]];

Options[SourceVaultNBEncBackupStart] = {"Destination" -> None, "DeadlineSeconds" -> 21600};
SourceVaultNBEncBackupStart[opts : OptionsPattern[]] := With[{roots = iNBEDefaultRoots[]},
  If[roots === {}, iNBEFail["NoRoots", "$onWork・$offWork のフォルダが見つかりません。フォルダを渡してください: SourceVaultNBEncBackupStart[{dir..}, \"Destination\" -> 置き場]。"],
    SourceVaultNBEncBackupStart[roots, opts]]];
SourceVaultNBEncBackupStart[p_String, opts : OptionsPattern[]] := SourceVaultNBEncBackupStart[{p}, opts];
SourceVaultNBEncBackupStart[ps : {__String}, OptionsPattern[]] := Module[
  {dir = iNBEBakJobDir[], roots = ExpandFileName /@ ps, dest = OptionValue["Destination"], bl, st, id, cfg, run, proc},
  If[! StringQ[dir], Return[iNBEFail["NoLocalState", "手元の状態の置き場 (LocalState) が決まっていません。SourceVault を読み込んでから呼んでください。"]]];
  If[! StringQ[dest] || StringTrim[dest] === "",
    Return[iNBEFail["DestinationRequired", "\"Destination\" に、BitLocker で守られた USB の上のフォルダを渡してください (例: \"D:\\\\NBEncBackup\")。"]]];
  dest = ExpandFileName[dest];
  If[! AllTrue[roots, DirectoryQ[#] || FileExistsQ[#] &],
    Return[iNBEFail["NotFound", "渡した場所のうち " <> ToString[Count[roots, _?(! (DirectoryQ[#] || FileExistsQ[#]) &)]] <> " 件が見つかりません。"]]];
  If[MemberQ[iNBEDriveOf /@ roots, iNBEDriveOf[dest]],
    Return[iNBEFail["SameVolume", "バックアップの置き場が、写す場所と同じドライブです。BitLocker で守られた USB (別のドライブ) の上のフォルダを渡してください。"]]];
  (* 始める前に確かめる (別のカーネルの中でも SourceVaultNBEncBackup がもう一度確かめる) *)
  bl = iNBEBitLockerStatus[dest];
  If[bl =!= 1, Return[iNBEBitLockerFail[dest, bl]]];
  If[! StringQ[$iNBEPackageDir] || ! AllTrue[$iNBEInvLoadChain, FileExistsQ[FileNameJoin[{$iNBEPackageDir, #}]] &],
    Return[iNBEFail["PackageNotFound", "パッケージのフォルダが分かりません。SourceVault_nbenc.wl をファイルから読み込み直してください。"]]];
  st = iNBEBakJobState[];
  If[st["Status"] === "Running", Return[<|"Status" -> "AlreadyRunning", "JobId" -> st["JobId"],
    "Next" -> "写している最中です。様子は SourceVaultNBEncBackupStatus[]、止めるときは SourceVaultNBEncBackupCancel[]。"|>]];
  If[DirectoryQ[dir], Quiet @ DeleteDirectory[dir, DeleteContents -> True]];
  If[! DirectoryQ[dir] && ! DirectoryQ[Quiet @ Check[CreateDirectory[dir, CreateIntermediateDirectories -> True], $Failed]],
    Return[iNBEFail["JobDirFailed", "手元の置き場にフォルダを作れませんでした。"]]];
  Scan[Quiet @ DeleteFile[#] &, Select[FileNameJoin[{dir, #}] & /@ {"done.json", "progress.json"}, FileExistsQ]];
  id = "bak-" <> iNBERunId[];
  cfg = <|"JobId" -> id, "Dir" -> dir, "Roots" -> roots, "Destination" -> dest, "PackageDir" -> $iNBEPackageDir, "Load" -> $iNBEInvLoadChain,
    "RunFunction" -> "iNBEBakJobRun", "SupervisorTag" -> "nbenc-backup", "Purpose" -> "copies the notebooks to the BitLocker drive before the migration (document 16, D11)"|>;
  run = FileNameJoin[{dir, "run.wls"}];
  If[iNBEWriteJSON[FileNameJoin[{dir, "job.json"}], <|"Kind" -> "SourceVaultNBEncBackupJob", "JobId" -> id, "StartedAt" -> iNBENowUTC[],
        "StartedAtAbs" -> AbsoluteTime[], "Roots" -> Length[roots], "Destination" -> dest|>] === $Failed ||
      iNBEWriteBytesAtomic[run, StringToByteArray[iNBEInvDriverText[cfg], "ISO8859-1"]] === $Failed,
    Return[iNBEFail["JobDirFailed", "手元の置き場に台本を書けませんでした。"]]];
  proc = iNBEInvSpawn[iNBEInvKernelCommand[run], dir, OptionValue["DeadlineSeconds"], cfg];
  If[proc === $Failed,
    iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], <|"Status" -> "Failed", "Reason" -> "KernelNotStarted", "FinishedAt" -> iNBENowUTC[]|>];
    Return[iNBEFail["KernelNotStarted", "別のカーネルを起こせませんでした。" <> $iNBESeatAdvice, <|"JobId" -> id|>]]];
  $iNBEBakProc = If[MatchQ[proc, _ProcessObject], proc, None];
  <|"Status" -> "Started", "JobId" -> id, "Roots" -> Length[roots], "Destination" -> dest,
    "Next" -> "別のカーネルで写しています (このカーネルは待ちません)。様子は SourceVaultNBEncBackupStatus[]、止めるときは SourceVaultNBEncBackupCancel[]。"|>];
SourceVaultNBEncBackupStart[___] := iNBEFail["BadArguments", "SourceVaultNBEncBackupStart[\"Destination\" -> 置き場] か SourceVaultNBEncBackupStart[{フォルダ..}, \"Destination\" -> 置き場] の形で渡してください。"];

SourceVaultNBEncBackupStatus[] := With[{s = iNBEBakJobState[]},
  If[s["Status"] === "None", <|"Status" -> "None", "Next" -> "まだ写していません。SourceVaultNBEncBackupStart[\"Destination\" -> 置き場] で始めます (別のカーネルで写します)。"|>, s]];
SourceVaultNBEncBackupStatus[___] := iNBEFail["BadArguments", "SourceVaultNBEncBackupStatus[] の形で呼んでください。"];

SourceVaultNBEncBackupCancel[] := Module[{st = iNBEBakJobState[], dir = iNBEBakJobDir[]},
  Which[
    st["Status"] === "None", iNBEFail["NoJob", "止める写しがありません。"],
    MemberQ[{"Done", "Failed", "Cancelled", "Exited"}, st["Status"]], <|"Status" -> "NotRunning", "JobId" -> st["JobId"], "State" -> st["Status"]|>,
    st["Status"] === "Running" && ! MatchQ[$iNBEBakProc, _ProcessObject],
      iNBEFail["NotInThisKernel", "この写しの別のカーネルは、このカーネルが起こしたものではないので止められません (カーネルを起動し直した後など)。" <>
        "終わるのを待つか、端末で tasklist /FI \"IMAGENAME eq WolframKernel.exe\" を見て止めてください。", <|"JobId" -> st["JobId"]|>],
    True,
      If[MatchQ[$iNBEBakProc, _ProcessObject], Quiet @ Check[KillProcess[$iNBEBakProc], Null]];
      iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], <|"Status" -> "Cancelled", "FinishedAt" -> iNBENowUTC[]|>];
      <|"Status" -> "Cancelled", "JobId" -> st["JobId"]|>]];
SourceVaultNBEncBackupCancel[___] := iNBEFail["BadArguments", "SourceVaultNBEncBackupCancel[] の形で呼んでください。"];

(* ------------------------------------------------------------
   振り分けの View (Inc7、2026-12-05。文書 16 の 11.12 節)
   - 所有者が移すファイル・セルを選ぶ。既定は何も選ばない (D4: 出どころの無い既存のセルは自動では段 1 に入れない)。選ぶだけでは何も変わらない。
   - データは View の関数の主評価と Queued のボタンで作り、このカーネルの表 $iNBEInvViews に置く。Dynamic は表を描くだけで、一覧を計算しない
     (feedback-view-dynamic-compute-outside)。描く量に上限を付ける。
   - [選んだものを保存して式を出す] で選択を保存し (別のカーネルの回なら selection.json)、次に評価する式のひな形をセルとして置く (式中心の UI)。
     ひな形はバックアップ (置き場は所有者が書く) と、移行の試しだけ。本番は所有者が "DryRun" -> False を書く。
   - 機密の枠 (PL 1.0) で包む (ノートブックのパスが見えるため)。
   ------------------------------------------------------------ *)
$iNBEInvViewMaxFiles = 300;
$iNBEInvViewMaxCells = 200;
$iNBEInvViewsKeep = 4;
If[! AssociationQ[$iNBEInvViews], $iNBEInvViews = <||>];
If[! IntegerQ[$iNBEInvViewTick], $iNBEInvViewTick = 0];
If[! ValueQ[$iNBEInvLastMsg], $iNBEInvLastMsg = None];

$iNBEInvReasonText = <|"BelowTier1" -> "PL が 0.95 未満 (秘匿 1 でない)", "EvaluationOnly" -> "評価で付いた印だけ (数の宣言なし)",
  "Structural" -> "構造を担うセル (見出し・メタデータ)", "InputCell" -> "入力セル (D3。選んだものだけ移す)", "TooLarge" -> "大きすぎる",
  "Unreadable" -> "印を値に戻せない"|>;
$iNBEInvMarkText = <|"Number" -> "数の宣言", "Confidential" -> "confidential だけ"|>;

SetAttributes[iNBEInvBtn, HoldRest];
iNBEInvBtn[label_, action_, opts___] := Button[Style[label, 11], action, opts, Appearance -> "Palette", Method -> "Queued"];

iNBEInvSize[b_?NumericQ] := Which[b >= 10^6, ToString[NumberForm[N[b/10^6], {Infinity, 1}]] <> " MB", b >= 10^3, ToString[NumberForm[N[b/10^3], {Infinity, 1}]] <> " KB", True, ToString[Round[b]] <> " B"];
iNBEInvSize[_] := "-";
iNBEInvPL[x_?NumericQ] := ToString[NumberForm[N[x], {3, 2}]];
iNBEInvPL[_] := "-";
iNBEInvClip[s_String, n_Integer] := If[StringLength[s] > n, StringTake[s, n - 1] <> "\:2026", s];
iNBEInvClip[x_, n_] := iNBEInvClip[ToString[x], n];
iNBEInvFolderLabel[p_String, roots_List] := Module[{d = DirectoryName[p], r},
  r = SelectFirst[roots, StringQ[#] && StringStartsQ[iNBEPathKey[d], iNBEPathKey[#]] &, None];
  If[StringQ[r], FileNameTake[ExpandFileName[r]] <> StringDrop[ExpandFileName[d], StringLength[ExpandFileName[r]]], d]];

iNBEInvRowsOf[inv_Association] := Module[{roots = Select[Lookup[inv, "Roots", {}], StringQ]},
  SortBy[Function[f, With[{c = Select[Lookup[f, "Candidates", {}], AssociationQ],
      (* 所有者が選べば移す入力セル (2026-12-12、文書 16 の 11.39 節。既定は選ばない) *)
      in = Select[Replace[Lookup[f, "InputCandidates", {}], Except[_List] -> {}], AssociationQ[#] && MatchQ[Lookup[#, "CellPath", None], {__Integer?Positive}] &]},
      <|"Key" -> iNBEPathKey[f["Path"]], "Path" -> f["Path"], "SHA256" -> Lookup[f, "SHA256", None], "Name" -> FileBaseName[f["Path"]],
        "Folder" -> iNBEInvFolderLabel[f["Path"], roots], "Candidates" -> c, "Inputs" -> in,
        "NNum" -> Count[c, _?(Lookup[#, "Mark", None] === "Number" &)], "NConf" -> Count[c, _?(Lookup[#, "Mark", None] =!= "Number" &)],
        (* 入力セルだけの冊は候補が {} (Lookup[{}, k, 0] は 0 を返すので、セルごとに読む) *)
        "MaxPL" -> Max[Append[Select[Lookup[#, "PrivacyLevel", None] & /@ Join[c, in], NumericQ], 0]], "Private" -> TrueQ[Lookup[f, "NotebookPrivate", False]],
        "Excluded" -> Total[Select[Values[iNBEAssocOr[Lookup[f, "Excluded", <||>]]], IntegerQ]], "Bytes" -> Lookup[f, "Bytes", 0]|>]] /@
      Select[inv["Files"], AssociationQ[#] && (Lookup[#, "Candidates", {}] =!= {} || Replace[Lookup[#, "InputCandidates", {}], Except[_List] -> {}] =!= {}) &],
    {-Length[#Candidates] &, -Length[#Inputs] &, #Path &}]];

iNBEInvSavedFromFile[id_String] := With[{s = iNBEReadJSON[iNBEJobFile[id, "selection.json"]]},
  If[AssociationQ[s] && ListQ[Lookup[s, "Files", None]], s, None]];
iNBEInvSelFromSaved[saved_, key_String : "Cells"] := If[! AssociationQ[saved], <||>,
  Select[Association[Function[f, iNBEPathKey[f["Path"]] -> Select[Replace[Lookup[f, key, {}], Except[_List] -> {}], MatchQ[#, {__Integer?Positive}] &]] /@
    Select[saved["Files"], AssociationQ[#] && StringQ[Lookup[#, "Path", None]] &]], # =!= {} &]];

(* 表に置く (主評価かボタンから)。別のカーネルの回なら、保存した選択を読み戻す *)
iNBEInvPut[vid_String, inv_Association, jobId_] := Module[{rows = iNBEInvRowsOf[inv], saved},
  saved = If[StringQ[jobId], iNBEInvSavedFromFile[jobId], None];
  $iNBEInvViews[vid] = <|"Inv" -> KeyDrop[inv, "Files"], "Rows" -> rows, "RowIndex" -> Association[(#Key -> #) & /@ rows],
    "JobId" -> jobId, "Sel" -> KeySelect[iNBEInvSelFromSaved[saved], MemberQ[Lookup[rows, "Key", {}], #] &],
    "SelIn" -> KeySelect[iNBEInvSelFromSaved[saved, "InputCells"], MemberQ[Lookup[rows, "Key", {}], #] &], "Saved" -> saved,
    "Dirty" -> False, "Open" -> {}, "At" -> AbsoluteTime[]|>;
  If[Length[$iNBEInvViews] > $iNBEInvViewsKeep,
    $iNBEInvViews = KeyTake[$iNBEInvViews, Keys[TakeLargestBy[$iNBEInvViews, #["At"] &, $iNBEInvViewsKeep]]]];
  $iNBEInvViewTick++;
  vid];

iNBEInvOpenJob[id_String] := With[{inv = SourceVaultNBEncInventoryLoad[id]},
  If[FailureQ[inv], $iNBEInvLastMsg = inv; $iNBEInvViewTick++; $Failed, $iNBEInvLastMsg = None; iNBEInvPut[id, inv, id]]];

(* ---- 選択 (チェックボックスの読み書き。速い) ---- *)
iNBEInvRowCells[vid_, key_] := Lookup[Lookup[Lookup[Lookup[$iNBEInvViews, vid, <||>], "RowIndex", <||>], key, <||>], "Candidates", {}][[All, "CellPath"]];
iNBEInvSelOf[vid_, key_] := Lookup[Lookup[Lookup[$iNBEInvViews, vid, <||>], "Sel", <||>], key, {}];
iNBEInvSelQFile[vid_, key_] := With[{all = iNBEInvRowCells[vid, key]}, all =!= {} && Complement[all, iNBEInvSelOf[vid, key]] === {}];
iNBEInvSelQCell[vid_, key_, cp_] := MemberQ[iNBEInvSelOf[vid, key], cp];
iNBEInvSetSel[vid_, key_, cps_List] := If[KeyExistsQ[$iNBEInvViews, vid],
  $iNBEInvViews[[vid, "Sel"]] = If[cps === {}, KeyDrop[$iNBEInvViews[[vid, "Sel"]], key], Append[$iNBEInvViews[[vid, "Sel"]], key -> cps]];
  $iNBEInvViews[[vid, "Dirty"]] = True];
iNBEInvSetFile[vid_, key_, v_] := iNBEInvSetSel[vid, key, If[TrueQ[v], iNBEInvRowCells[vid, key], {}]];
(* 入力セルの選択は別に持つ (冊のチェックと [候補を全部]・[数の宣言] では選ばない。2026-12-12、文書 16 の 11.39 節) *)
iNBEInvRowInputs[vid_, key_] := Lookup[Lookup[Lookup[Lookup[$iNBEInvViews, vid, <||>], "RowIndex", <||>], key, <||>], "Inputs", {}][[All, "CellPath"]];
iNBEInvSelInOf[vid_, key_] := Lookup[Lookup[Lookup[$iNBEInvViews, vid, <||>], "SelIn", <||>], key, {}];
iNBEInvSelQInput[vid_, key_, cp_] := MemberQ[iNBEInvSelInOf[vid, key], cp];
iNBEInvSetInput[vid_, key_, cp_, v_] := If[KeyExistsQ[$iNBEInvViews, vid],
  With[{cur = iNBEInvSelInOf[vid, key]},
    With[{new = If[TrueQ[v], Select[iNBEInvRowInputs[vid, key], MemberQ[Append[cur, cp], #] &], DeleteCases[cur, cp]]},
      $iNBEInvViews[[vid, "SelIn"]] = If[new === {}, KeyDrop[Lookup[$iNBEInvViews[vid], "SelIn", <||>], key], Append[Lookup[$iNBEInvViews[vid], "SelIn", <||>], key -> new]];
      $iNBEInvViews[[vid, "Dirty"]] = True]]];
iNBEInvSetCell[vid_, key_, cp_, v_] := With[{cur = iNBEInvSelOf[vid, key]},
  iNBEInvSetSel[vid, key, If[TrueQ[v], Select[iNBEInvRowCells[vid, key], MemberQ[Append[cur, cp], #] &], DeleteCases[cur, cp]]]];
(* まとめて選ぶ: "None" (外す)・"All" (候補を全部)・"Number" (数の宣言のセルだけ) *)
iNBEInvSelectBy[vid_String, which_String] := If[KeyExistsQ[$iNBEInvViews, vid],
  If[which === "None", $iNBEInvViews[[vid, "SelIn"]] = <||>];
  $iNBEInvViews[[vid, "Sel"]] = If[which === "None", <||>,
    Association[DeleteCases[Function[r, r["Key"] -> Lookup[Select[r["Candidates"], which === "All" || Lookup[#, "Mark", None] === "Number" &], "CellPath", {}]] /@
      $iNBEInvViews[[vid, "Rows"]], _ -> {}]]];
  $iNBEInvViews[[vid, "Dirty"]] = True; $iNBEInvViewTick++];
iNBEInvToggleOpen[vid_String, key_String] := If[KeyExistsQ[$iNBEInvViews, vid],
  $iNBEInvViews[[vid, "Open"]] = If[MemberQ[$iNBEInvViews[[vid, "Open"]], key], DeleteCases[$iNBEInvViews[[vid, "Open"]], key], Append[$iNBEInvViews[[vid, "Open"]], key]];
  $iNBEInvViewTick++];
iNBEInvSelCounts[vid_] := With[{s = Select[Lookup[Lookup[$iNBEInvViews, vid, <||>], "Sel", <||>], # =!= {} &],
    si = Select[Lookup[Lookup[$iNBEInvViews, vid, <||>], "SelIn", <||>], # =!= {} &]},
  {Length[Union[Keys[s], Keys[si]]], Total[Length /@ Values[s]] + Total[Length /@ Values[si]], Total[Length /@ Values[si]]}];

(* ---- 保存と式のひな形 ---- *)
iNBEInvSave[vid_String] := Module[{e = Lookup[$iNBEInvViews, vid, None], files, saved},
  If[! AssociationQ[e], Return[iNBEFail["NoView", "この View の一覧がこのカーネルのメモリにありません。View を作り直してください。"]]];
  files = Function[k, With[{r = Lookup[e["RowIndex"], k, None], cps = Lookup[e["Sel"], k, {}], ips = Lookup[Lookup[e, "SelIn", <||>], k, {}]},
      If[AssociationQ[r] && (cps =!= {} || ips =!= {}),
        Join[<|"Path" -> r["Path"], "SHA256" -> r["SHA256"], "Cells" -> cps|>, If[ips === {}, <||>, <|"InputCells" -> ips|>]], Nothing]]] /@
    Union[Keys[e["Sel"]], Keys[Lookup[e, "SelIn", <||>]]];
  If[files === {}, Return[iNBEFail["NothingSelected", "何も選んでいません。移すファイルかセルにチェックを付けてください。"]]];
  saved = <|"Kind" -> "SourceVaultNBEncSelection", "SelectionId" -> vid, "JobId" -> e["JobId"], "SavedAt" -> iNBENowUTC[], "Files" -> files|>;
  If[StringQ[e["JobId"]] && iNBEWriteJSON[iNBEJobFile[e["JobId"], "selection.json"], saved] === $Failed,
    Return[iNBEFail["SaveFailed", "選択を手元の置き場に書けませんでした。"]]];
  $iNBEInvViews[[vid, "Saved"]] = saved; $iNBEInvViews[[vid, "Dirty"]] = False;
  <|"Status" -> "Saved", "SelectionId" -> vid, "Files" -> Length[files], "Cells" -> Total[Length[#Cells] & /@ files],
    "InputCells" -> Total[Length[Lookup[#, "InputCells", {}]] & /@ files]|>];

iNBEInvTemplate[vid_String] := {
  "nbSel = SourceVaultNBEncInventorySelection[\"" <> vid <> "\"];\n" <>
    "nbDest = None; (* \:2190 BitLocker \:3067\:5b88\:3089\:308c\:305f USB \:306e\:4e0a\:306e\:30d5\:30a9\:30eb\:30c0\:306b\:66f8\:304d\:63db\:3048\:308b (\:4f8b: \"E:\\\\NBEncBackup\")\:3002\:5148\:306b USB \:306e BitLocker \:3092\:89e3\:9320\:3059\:308b *)\n" <>
    "SourceVaultNBEncBackup[nbSel, \"Destination\" -> nbDest]",
  "SourceVaultNBEncMigrate[nbSel, \"Backup\" -> nbDest] (* \:8a66\:3057\:3002\:7d50\:679c\:3092\:898b\:3066\:304b\:3089 \"DryRun\" -> False \:3067\:672c\:756a\:3002\:305d\:306e\:3042\:3068 SourceVaultNBEncVerifyMigration[nbSel, \"Backup\" -> nbDest] *)"};

(* ひな形のセルを、ノートブック nb の idx 番目のセル (View のセル) の下に置く。idx が 0 なら末尾へ。
   セルの操作は NBAccess の API を通す (webguard・integrityview と同じやり方) *)
iNBEInvWriteCells[nb_NotebookObject, idx_Integer, strs_List] := (
  If[Length[DownValues[NBAccess`NBWriteCell]] === 0, Return[$Failed]];
  If[idx > 0, NBAccess`NBMoveAfterCell[nb, idx], NBAccess`NBMoveToEnd[nb]];
  Scan[NBAccess`NBWriteCell[nb, Cell[#, "Input"], After] &, strs];
  Length[strs]);
iNBEInvWriteCells[___] := $Failed;

(* 保存のボタンの本体。押されたボタンのあるセル (View のセル) を NBAccess に尋ね、その下にひな形を置く *)
iNBEInvDoSave[vid_String] := With[{r = iNBEInvSave[vid]},
  If[FailureQ[r], $iNBEInvLastMsg = r,
    $iNBEInvLastMsg = None;
    With[{nb = Quiet @ Check[NBAccess`NBParentNotebookOfCurrentCell[], $Failed]},
      If[Head[nb] === NotebookObject,
        iNBEInvWriteCells[nb, Replace[Quiet @ Check[NBAccess`NBCurrentCellIndex[nb], 0], Except[_Integer] -> 0], iNBEInvTemplate[vid]]]]];
  $iNBEInvViewTick++];
iNBEInvDoStart[] := With[{r = SourceVaultNBEncInventoryStart[]}, $iNBEInvLastMsg = If[FailureQ[r], r, None]; $iNBEInvViewTick++];
iNBEInvDoCancel[] := With[{r = SourceVaultNBEncInventoryCancel[]}, $iNBEInvLastMsg = If[FailureQ[r], r, None]; $iNBEInvViewTick++];

(* ---- 描く (表から。計算しない) ---- *)
iNBEInvMsgLine[] := If[FailureQ[$iNBEInvLastMsg],
  Style[ToString[Lookup[$iNBEInvLastMsg[[2]], "MessageTemplate", "失敗しました。"]], 11, RGBColor[0.75, 0.1, 0.1]], Nothing];

iNBEInvSummary[e_Association] := Module[{t = iNBEAssocOr[Lookup[e["Inv"], "Totals", <||>]], ex},
  ex = iNBEAssocOr[Lookup[t, "Excluded", <||>]];
  Column[{
    Row[{Style["\:8d70\:67fb ", 11, Gray], Style[ToString[Lookup[t, "Scanned", "-"]] <> " \:518a", 11], Style["  \:5370\:306e\:3042\:308b ", 11, Gray], Style[ToString[Lookup[t, "WithMarks", "-"]] <> " \:518a", 11],
      Style["  \:5019\:88dc ", 11, Gray], Style[ToString[Lookup[t, "Candidates", "-"]] <> " \:30bb\:30eb (" <> ToString[Lookup[t, "CandidateFiles", "-"]] <> " \:518a)", 11, Bold],
      Style["  \:3082\:3046\:7f6e\:7269 ", 11, Gray], Style[ToString[Lookup[t, "Encrypted", "-"]], 11], Style["  \:4fdd\:7559 ", 11, Gray], Style[ToString[Lookup[t, "Pending", "-"]], 11],
      Style["  Private \:306e\:5ba3\:8a00 ", 11, Gray], Style[ToString[Lookup[t, "PrivateNotebooks", "-"]] <> " \:518a", 11]}],
    If[IntegerQ[Lookup[t, "InputCandidates", None]] && t["InputCandidates"] > 0,
      Style["選べる入力セル " <> ToString[t["InputCandidates"]] <> " (D3: 入力セルは、所有者がチェックしたものだけ、宣言として移す。既定は選ばない。▸ セル で選ぶ)", 10, GrayLevel[0.3]], Nothing],
    If[ex === <||>, Nothing,
      Style["\:5019\:88dc\:306b\:3057\:306a\:304b\:3063\:305f\:5370\:306e\:30bb\:30eb: " <> StringRiffle[KeyValueMap[Lookup[$iNBEInvReasonText, #1, #1] <> " " <> ToString[#2] &, ex], "\:30fb"], 10, GrayLevel[0.4]]],
    With[{sk = iNBEAssocOr[Lookup[e["Inv"], "Skipped", <||>]]},
      If[sk === <||>, Nothing, Style["\:8aad\:3081\:306a\:304b\:3063\:305f\:30d5\:30a1\:30a4\:30eb: " <> StringRiffle[KeyValueMap[#1 <> " " <> ToString[#2] &, sk], "\:30fb"], 10, Orange]]]}, Spacings -> 0.2]];

iNBEInvCellLine[vid_, key_, c_Association] := With[{cp = c["CellPath"]},
  {Checkbox[Dynamic[iNBEInvSelQCell[vid, key, cp], iNBEInvSetCell[vid, key, cp, #] &]],
   Style[ToString[cp], 10], Style[ToString[Lookup[c, "Style", "-"]], 10], Style["PL " <> iNBEInvPL[Lookup[c, "PrivacyLevel", None]], 10],
   Style[ToString[Lookup[c, "PLOrigin", "-"]], 10], Style[Lookup[$iNBEInvMarkText, Lookup[c, "Mark", None], "-"], 10], Style[iNBEInvSize[Lookup[c, "Bytes", None]], 10, Gray]}];

(* 入力セルの行 (既定は外す。チェックすると、所有者の宣言として移す。2026-12-12、文書 16 の 11.39 節) *)
iNBEInvInputLine[vid_, key_, c_Association] := With[{cp = c["CellPath"]},
  {Checkbox[Dynamic[iNBEInvSelQInput[vid, key, cp], iNBEInvSetInput[vid, key, cp, #] &]],
   Style[ToString[cp], 10], Style[ToString[Lookup[c, "Style", "-"]], 10, RGBColor[0.45, 0.3, 0.05]], Style["PL " <> iNBEInvPL[Lookup[c, "PrivacyLevel", None]], 10],
   Style["入力 (選べば宣言)", 10, RGBColor[0.45, 0.3, 0.05]], Style[Lookup[$iNBEInvMarkText, Lookup[c, "Mark", None], "-"], 10], Style[iNBEInvSize[Lookup[c, "Bytes", None]], 10, Gray]}];

iNBEInvFileRows[vid_, r_Association, open_List] := With[{key = r["Key"]},
  Join[
    {{Checkbox[Dynamic[iNBEInvSelQFile[vid, key], iNBEInvSetFile[vid, key, #] &]],
      Tooltip[Style[iNBEInvClip[r["Name"], 36], 11], r["Path"]],
      Style[iNBEInvClip[r["Folder"], 40], 10, GrayLevel[0.4]],
      Row[{Style[ToString[Length[r["Candidates"]]] <> " (\:6570 " <> ToString[r["NNum"]] <> "\:30fbconf " <> ToString[r["NConf"]] <> ")", 11],
        If[Lookup[r, "Inputs", {}] =!= {}, Style["  + 入力 " <> ToString[Length[r["Inputs"]]], 10, RGBColor[0.45, 0.3, 0.05]], Nothing]}],
      Style[iNBEInvPL[r["MaxPL"]], 11],
      Style[If[r["Private"], "Private", ""], 10, RGBColor[0.6, 0.1, 0.1]],
      Style[If[r["Excluded"] > 0, ToString[r["Excluded"]], ""], 10, Gray],
      Style[iNBEInvSize[r["Bytes"]], 10, Gray],
      Row[{Dynamic[With[{n = Length[iNBEInvSelOf[vid, key]] + Length[iNBEInvSelInOf[vid, key]]}, Style[If[n > 0, ToString[n] <> " \:9078\:629e", ""], 10, RGBColor[0.1, 0.35, 0.7]]]], " ",
        iNBEInvBtn[If[MemberQ[open, key], "\:25be \:30bb\:30eb", "\:25b8 \:30bb\:30eb"], iNBEInvToggleOpen[vid, key], Method -> "Preemptive"]}]}},
    If[MemberQ[open, key],
      {{"", Grid[Join[iNBEInvCellLine[vid, key, #] & /@ Take[r["Candidates"], UpTo[$iNBEInvViewMaxCells]],
          If[Lookup[r, "Inputs", {}] === {}, {},
            Prepend[iNBEInvInputLine[vid, key, #] & /@ Take[r["Inputs"], UpTo[$iNBEInvViewMaxCells]],
              {"", Style["入力セル (D3。既定は選ばない。チェックしたものだけ、所有者の宣言として移す。移すと、評価し直すたびに解錠が要る)", 10, RGBColor[0.45, 0.3, 0.05]],
                SpanFromLeft, SpanFromLeft, SpanFromLeft, SpanFromLeft, SpanFromLeft}]],
          If[Length[r["Candidates"]] > $iNBEInvViewMaxCells, {{"", Style["\:307b\:304b " <> ToString[Length[r["Candidates"]] - $iNBEInvViewMaxCells] <> " \:30bb\:30eb (\:30d5\:30a1\:30a4\:30eb\:306e\:30c1\:30a7\:30c3\:30af\:3067\:307e\:3068\:3081\:3066\:9078\:3079\:307e\:3059)", 10, Gray], SpanFromLeft}}, {}]],
          Alignment -> Left, Spacings -> {1, 0.3}], SpanFromLeft, SpanFromLeft, SpanFromLeft, SpanFromLeft, SpanFromLeft, SpanFromLeft, SpanFromLeft}}, {}]]];

iNBEInvShow[vid_String] := Module[{e = Lookup[$iNBEInvViews, vid, None], rows, shown},
  If[! AssociationQ[e],
    Return[Column[{Style["\:3053\:306e\:4e00\:89a7\:306f\:3001\:3053\:306e\:30ab\:30fc\:30cd\:30eb\:306e\:30e1\:30e2\:30ea\:306b\:3042\:308a\:307e\:305b\:3093 (\:30ab\:30fc\:30cd\:30eb\:3092\:8d77\:52d5\:3057\:76f4\:3057\:305f\:5f8c\:306a\:3069)\:3002", Gray],
      If[StringMatchQ[vid, "inv-*"], iNBEInvBtn["\:4e00\:89a7\:3092\:958b\:304d\:76f4\:3059", iNBEInvOpenJob[vid]],
        Style["SourceVaultNBEncInventoryView[\:4e00\:89a7] \:3092\:8a55\:4fa1\:3057\:76f4\:3057\:3066\:304f\:3060\:3055\:3044\:3002", Gray]]}]]];
  rows = e["Rows"]; shown = Take[rows, UpTo[$iNBEInvViewMaxFiles]];
  Column[{
    If[StringQ[e["JobId"]], Style["\:4e00\:89a7 " <> e["JobId"] <> "  (\:4f5c\:308a\:59cb\:3081 " <> ToString[Lookup[e["Inv"], "StartedAt", "-"]] <> ")", 10, Gray], Nothing],
    iNBEInvSummary[e],
    Row[{Style["\:307e\:3068\:3081\:3066: ", 11, Gray],
      iNBEInvBtn["\:4f55\:3082\:9078\:3070\:306a\:3044", iNBEInvSelectBy[vid, "None"], Method -> "Preemptive"], " ",
      iNBEInvBtn["\:6570\:306e\:5ba3\:8a00 (0.95 \:4ee5\:4e0a) \:306e\:30bb\:30eb\:3060\:3051", iNBEInvSelectBy[vid, "Number"], Method -> "Preemptive"], " ",
      iNBEInvBtn["\:5019\:88dc\:3092\:5168\:90e8", iNBEInvSelectBy[vid, "All"], Method -> "Preemptive"]}],
    If[rows === {}, Style["\:79fb\:3059\:5019\:88dc\:306f\:3042\:308a\:307e\:305b\:3093\:3002", Gray],
      Pane[Grid[Join[{Style[#, Bold, 10, GrayLevel[0.3]] & /@ {"", "\:30ce\:30fc\:30c8\:30d6\:30c3\:30af", "\:30d5\:30a9\:30eb\:30c0", "\:5019\:88dc (\:5370\:306e\:7a2e\:985e)", "\:6700\:5927 PL", "\:5ba3\:8a00", "\:9664\:5916", "\:5927\:304d\:3055", ""}},
          Join @@ (iNBEInvFileRows[vid, #, e["Open"]] & /@ shown)],
        Alignment -> {Left, Center}, Spacings -> {1, 0.5}, BaseStyle -> {LineBreakWithin -> False},
        Dividers -> {None, {False, GrayLevel[0.6], {GrayLevel[0.9]}, False}}],
        ImageSize -> {Full, UpTo[520]}, Scrollbars -> Automatic]],
    If[Length[rows] > Length[shown], Style["\:5148\:982d\:306e " <> ToString[Length[shown]] <> " \:518a\:3092\:8868\:793a\:3057\:3066\:3044\:307e\:3059 (\:5168 " <> ToString[Length[rows]] <> " \:518a\:3001\:5019\:88dc\:306e\:591a\:3044\:9806)\:3002", 10, Gray], Nothing],
    Dynamic[With[{c = iNBEInvSelCounts[vid], d = TrueQ[Lookup[Lookup[$iNBEInvViews, vid, <||>], "Dirty", False]]},
      Style["\:9078\:3093\:3060\:3082\:306e: " <> ToString[c[[2]]] <> " \:30bb\:30eb (" <> ToString[c[[1]]] <> " \:518a)" <>
        If[c[[3]] > 0, " \:3046\:3061\:5165\:529b\:30bb\:30eb " <> ToString[c[[3]]], ""] <> If[d, "  \:30fb \:307e\:3060\:4fdd\:5b58\:3057\:3066\:3044\:307e\:305b\:3093", ""], 11, Bold, If[d, Orange, Darker[Green]]]]],
    Row[{iNBEInvBtn["\:9078\:3093\:3060\:3082\:306e\:3092\:4fdd\:5b58\:3057\:3066\:3001\:6b21\:306e\:5f0f\:3092\:51fa\:3059", iNBEInvDoSave[vid]],
      Style["  \:9078\:3076\:3060\:3051\:3067\:306f\:4f55\:3082\:5909\:308f\:308a\:307e\:305b\:3093\:3002\:4fdd\:5b58\:3059\:308b\:3068\:3001\:3053\:306e\:4e0b\:306b\:30d0\:30c3\:30af\:30a2\:30c3\:30d7\:3068\:79fb\:884c\:306e\:8a66\:3057\:306e\:5f0f\:3092\:7f6e\:304d\:307e\:3059\:3002", 10, Gray]}],
    iNBEInvMsgLine[]}, Spacings -> 0.7]];

(* 別のカーネルの回の様子 (結果を開く前)。小さい JSON を読むだけ *)
iNBEInvJobLine[] := Module[{ids = iNBEInvJobIds[], st},
  st = If[ids === {}, <|"Status" -> "None"|>, iNBEInvState[Last[ids]]];
  Switch[st["Status"],
    "None" | "Cancelled",
      Column[{Style[If[st["Status"] === "None", "\:307e\:3060\:4e00\:89a7\:304c\:3042\:308a\:307e\:305b\:3093\:3002", "\:524d\:56de\:306f\:6b62\:3081\:307e\:3057\:305f\:3002"], 11],
        Row[{iNBEInvBtn["\:4e00\:89a7\:3092\:4f5c\:308a\:59cb\:3081\:308b (\:5225\:306e\:30ab\:30fc\:30cd\:30eb)", iNBEInvDoStart[]],
          Style["  $onWork\:30fb$offWork \:306e\:5168\:90e8\:3092\:8aad\:3080\:306e\:3067\:9577\:304f\:304b\:304b\:308a\:307e\:3059\:3002\:3053\:306e\:30ab\:30fc\:30cd\:30eb\:306f\:5f85\:3061\:307e\:305b\:3093\:3002", 10, Gray]}]}],
    "Running",
      Column[{Row[{Style["\:4f5c\:3063\:3066\:3044\:307e\:3059: ", 11],
          Style[If[IntegerQ[st["Done"]] && IntegerQ[st["Total"]], ToString[st["Done"]] <> " / " <> ToString[st["Total"]] <> " \:518a", "\:6e96\:5099\:4e2d"], 11, Bold],
          Style["  \:7d4c\:904e " <> If[IntegerQ[st["Seconds"]], ToString[Quotient[st["Seconds"], 60]] <> " \:5206 " <> ToString[Mod[st["Seconds"], 60]] <> " \:79d2", "-"], 10, Gray]}],
        If[IntegerQ[st["Done"]] && IntegerQ[st["Total"]] && st["Total"] > 0, ProgressIndicator[st["Done"]/st["Total"]], Nothing],
        iNBEInvBtn["\:6b62\:3081\:308b", iNBEInvDoCancel[]]}],
    "Done",
      Column[{Style["\:3067\:304d\:307e\:3057\:305f: \:5019\:88dc " <> ToString[Lookup[iNBEAssocOr[st["Totals"]], "Candidates", "-"]] <> " \:30bb\:30eb (" <>
          ToString[Lookup[iNBEAssocOr[st["Totals"]], "CandidateFiles", "-"]] <> " \:518a)\:3002", 11, Darker[Green]],
        With[{id = st["JobId"]}, iNBEInvBtn["\:7d50\:679c\:3092\:958b\:304f", iNBEInvOpenJob[id]]]}],
    _,
      Column[{Style[ToString[Lookup[st, "Next", "\:4e00\:89a7\:3092\:4f5c\:308c\:307e\:305b\:3093\:3067\:3057\:305f\:3002"]], 11, RGBColor[0.75, 0.1, 0.1]],
        Row[{If[st["Status"] === "Unknown", Row[{iNBEInvBtn["\:6b62\:3081\:305f\:3053\:3068\:306b\:3059\:308b", iNBEInvDoCancel[]], " "}], Nothing],
          iNBEInvBtn["\:3082\:3046\:4e00\:5ea6\:59cb\:3081\:308b", iNBEInvDoStart[]]}]}]]];

iNBEInvTop[] := With[{ids = iNBEInvJobIds[]},
  If[ids =!= {} && KeyExistsQ[$iNBEInvViews, Last[ids]], iNBEInvShow[Last[ids]],
    Column[{Dynamic[$iNBEInvViewTick; iNBEInvJobLine[], UpdateInterval -> 3, TrackedSymbols :> {$iNBEInvViewTick}], iNBEInvMsgLine[]}, Spacings -> 0.5]]];

(* 赤い枠は、ここで描く (2026-12-10、文書 16 の 11.31 節)。以前は SourceVaultPrivateView[v, 1.0] で包んでいたが、それでは作る評価が PL 1.0 を記録し、
   評価の出力の置き換え (Inc4) が入った FE では、View の出力そのものが置物に替わる。一覧はこのカーネルのメモリ ($iNBEInvViews) にあり、
   出力セルの式には View の名前と描く関数しか入らない (検索の View と同じ形)。機密を生むヘッドとしての登録 (契約の Exit "Head") はそのまま *)
iNBEInvFrame[body_] := Framed[Column[{
    Style["\[WarningSign] 機密 / Confidential  PrivacyLevel 1.00", RGBColor[0.75, 0.1, 0.1], Bold],
    Style["一覧はこのカーネルのメモリにだけあり、ノートには保存されません。", 10, GrayLevel[0.4]],
    Style["機密の印のあるセルの振り分け (文書 16 の Inc7)", Bold, 14], body}, Spacings -> 0.8],
  FrameStyle -> RGBColor[0.75, 0.1, 0.1], Background -> RGBColor[1, 0.97, 0.97], FrameMargins -> 8, RoundingRadius -> 4];

SourceVaultNBEncInventoryView[] := Module[{ids = iNBEInvJobIds[], st},
  (* 結果の読み込みは主評価で (Dynamic の中ではしない) *)
  If[ids =!= {} && ! KeyExistsQ[$iNBEInvViews, Last[ids]],
    st = iNBEInvState[Last[ids]];
    If[st["Status"] === "Done", iNBEInvOpenJob[Last[ids]]]];
  iNBEInvFrame[Dynamic[$iNBEInvViewTick; iNBEInvTop[], TrackedSymbols :> {$iNBEInvViewTick}, DynamicEvaluationTimeout -> 30]]];
SourceVaultNBEncInventoryView[id_String] := Module[{r = iNBEInvOpenJob[id]},
  If[r === $Failed, $iNBEInvLastMsg,
    With[{v = id}, iNBEInvFrame[Dynamic[$iNBEInvViewTick; iNBEInvShow[v], TrackedSymbols :> {$iNBEInvViewTick}, DynamicEvaluationTimeout -> 30]]]]];
SourceVaultNBEncInventoryView[inv_Association] /; KeyExistsQ[inv, "Files"] := Module[{vid, job = Lookup[inv, "JobId", None]},
  If[! iNBEInvShapeQ[KeyTake[inv, {"Status", "Files"}]], Return[iNBEFail["BadInventory", "SourceVaultNBEncInventory (か SourceVaultNBEncInventoryLoad) の戻り値を渡してください。"]]];
  vid = If[StringQ[job] && StringQ[iNBEInvJobDir[job]], job, "local-" <> IntegerString[Hash[Lookup[inv["Files"], "Path"]], 36]];
  iNBEInvPut[vid, inv, If[StringQ[job] && StringQ[iNBEInvJobDir[job]] && DirectoryQ[iNBEInvJobDir[job]], job, None]];
  With[{v = vid}, iNBEInvFrame[Dynamic[$iNBEInvViewTick; iNBEInvShow[v], TrackedSymbols :> {$iNBEInvViewTick}, DynamicEvaluationTimeout -> 30]]]];
SourceVaultNBEncInventoryView[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventoryView[] か SourceVaultNBEncInventoryView[一覧] の形で渡してください。"];

(* 保存した選択を、移行の道具に渡せる形で返す (SourceVaultNBEncBackup・Migrate・VerifyMigration の一覧の形) *)
SourceVaultNBEncInventorySelection[id_String] := Module[{e = Lookup[$iNBEInvViews, id, None], saved, files},
  saved = Which[AssociationQ[e] && AssociationQ[e["Saved"]], e["Saved"], StringQ[iNBEInvJobDir[id]], iNBEInvSavedFromFile[id], True, None];
  If[! AssociationQ[saved],
    Return[iNBEFail["NoSelection", "保存した選択がありません。SourceVaultNBEncInventoryView[] で選び、[選んだものを保存して、次の式を出す] を押してください。"]]];
  files = Select[saved["Files"], AssociationQ[#] && StringQ[Lookup[#, "Path", None]] && ListQ[Lookup[#, "Cells", None]] &];
  (* "InputCells": 所有者が選んだ入力セル (2026-12-12、文書 16 の 11.39 節)。移行は、ここに挙げた入力セルだけを宣言として移す *)
  files = Select[Join[#, <|"Cells" -> Select[#Cells, MatchQ[#, {__Integer?Positive}] &],
      "InputCells" -> Select[Replace[Lookup[#, "InputCells", {}], Except[_List] -> {}], MatchQ[#, {__Integer?Positive}] &]|>] & /@ files,
    #Cells =!= {} || #InputCells =!= {} &];
  <|"Status" -> "OK", "Kind" -> "NBEncSelection", "SelectionId" -> id, "SavedAt" -> Lookup[saved, "SavedAt", Missing[]],
    "Files" -> (Join[<|"Path" -> #Path, "SHA256" -> Replace[Lookup[#, "SHA256", None], Null -> None], "Candidates" -> (<|"CellPath" -> #|> & /@ #Cells)|>,
      If[#InputCells === {}, <||>, <|"InputCells" -> #InputCells|>]] & /@ files),
    "Totals" -> <|"Files" -> Length[files], "Cells" -> Total[Length[#Cells] & /@ files], "InputCells" -> Total[Length[#InputCells] & /@ files]|>|>];
SourceVaultNBEncInventorySelection[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventorySelection[\"JobId\"] の形で渡してください (View の [選んだものを保存して、次の式を出す] が置く式)。"];

(* ------------------------------------------------------------
   Doctor の検出 (Inc7、2026-12-05。文書 16 の 11.13 節)
   同期フォルダ ($onWork・$offWork) の閉じた .nb を評価せずに読み、次の 3 つを数える。
     1. 段 1 の平文セル: 出どころ (plOrigin) が Declared か Derived で PL 0.95 以上なのに、置物になっていないセル (D4 で段 1 に入るセル)。
        暗号化できなかった宣言 (5.5 節) と、評価の終わりの置き換えの失敗・中断 (5.6 節) の残り。出どころの無い既存の印は数えない
        (所有者が一覧で振り分けるもの。D4)。Input (D3) と構造を担うセル (lint の役目) も数えない。大きすぎて暗号化できないセルは理由つきで数える。
     2. MAC の合わない置物: SourceVaultNBEncVerifyCell が "Invalid" のもの (形・暗号文のハッシュ・MAC と論理パス・平文の側の緩め)。
        この機に MAC の鍵が無い置物 ("Unverified") は壊れているとは言えないので、別に数えるだけ。
     3. 保留のまま残った置物: 閉じたファイルの保留の置物 (中身は作ったカーネルのメモリにしか無い)。このカーネルのメモリにあるものと、
        ファイルが新しいもの (1 日以内。ほかの機で開いている途中かもしれない) は数えない。
     4. (lint、2026-12-06) 機密の印の付いた構造を担うセル: 先頭のメタデータ・見出し・todo・ヘッダは暗号化しないので、印があれば
        機密と考えた文が平文で残り、todo などの写しにも入る (iNBEDocStructural)。段 1 の宣言は障害、ほかの印は知らせるだけ。
   重さ: 2 つのフォルダは約 1,900 冊・24 GB (2026-12-05 に数えた)。SystemDoctor の tick (60 秒ごと・15 秒まで) の中では読まない。
     - 走査 SourceVaultNBEncDoctorScan は、前の結果 (cache.json) を大きさと更新時刻が同じファイルに使い回し、変わったファイルだけ読む。
       読む前に印の名前 ("plOrigin"・"NBEnc"・"confidential"・"privacyLevel") を流し読みで探し (FindList)、無ければ式にしない。
       渡した場所の外のファイルの前の結果は残す (1 冊だけ調べ直しても、全体の結果を消さない)。印があっても 300 MB を超えるファイルは式にしない (数えるだけ)。
     - 走査は別のカーネルで走らせる (SourceVaultNBEncDoctorScanStart。一覧の台本と同じ仕組み)。
     - SystemDoctor の検査 "NBEnc" は、手元の小さい要約 (summary.json) を読むだけ。要約が 1 日より古ければ、FE につながったカーネルで、
       ライセンスの席が 2 つ以上空いているときに限り、走査を 1 回起こす (起こしたら 6 時間は起こさない。$SourceVaultNBEncDoctorAutoScan = False で止める)。
       要約がまだ無い (1 度も調べていない) ときは起こさない: 実際のフォルダの最初の走査は、所有者が SourceVaultNBEncDoctorScanStart[] で始める。
   置き場: 手元 (LocalState\atrest\nbdoctor。Dropbox の外)。cache.json にはノートブックのパスとセルの位置が入る。要約と検査の結果は数だけ
     (パスも題名も入れない。検査の結果は通知で機の外へ出うる)。場所は SourceVaultNBEncDoctorReport[] (Private) で見る。
   ------------------------------------------------------------ *)
(* 版 2 (2026-12-06): 構造を担うセルの機密の印 (lint) を足した。版が変わると、前の結果は使い回さずに読み直す *)
$iNBEDocVersion = 2;
(* 印の名前。構造を担うセルの古い印 (出どころなし) も見るので、confidential・privacyLevel も探す *)
$iNBEDocMarkers = {"\"plOrigin\"", "\"NBEnc\"", "\"confidential\"", "\"privacyLevel\""};
If[! ValueQ[$SourceVaultNBEncDoctorAutoScan], $SourceVaultNBEncDoctorAutoScan = True];
$iNBEDocIntervalSeconds = 86400;      (* 自動で調べ直す間隔 *)
$iNBEDocRetrySeconds = 21600;         (* 自動で起こしたあと、次に起こすまで (失敗しても続けて起こさない) *)
$iNBEDocStaleSeconds = 259200;        (* これより古い結果は「古い」と出す *)
$iNBEDocPendingGraceSeconds = 86400;  (* ファイルがこれより新しい保留の置物は、ほかの機で開いている途中かもしれないので数えない *)
$iNBEDocMaxParseBytes = 300000000;
$iNBEDocMinFreeSeats = 2;
$iNBEDocPendingListMax = 500;
(* 試験 (Memory の鍵ストア) だけが使う継ぎ目: 置き場の場所と、FE につながったカーネルかどうか *)
If[! ValueQ[$iNBEDocRootSeam], $iNBEDocRootSeam = Automatic];
If[! ValueQ[$iNBEDocFESeam], $iNBEDocFESeam = Automatic];
If[! ValueQ[$iNBEDocProc], $iNBEDocProc = None];
If[! NumericQ[$iNBEDocLastAutoUnix], $iNBEDocLastAutoUnix = 0];

iNBEDocRoot[] := If[iNBESeamQ[] && StringQ[$iNBEDocRootSeam], $iNBEDocRootSeam,
  With[{ls = Quiet @ Check[SourceVault`AtRestPrivate`iATLocalStateDir[], None]},
    If[StringQ[ls], FileNameJoin[{ls, "atrest", "nbdoctor"}], None]]];
iNBEDocPath[name_String] := With[{r = iNBEDocRoot[]}, If[StringQ[r], FileNameJoin[{r, name}], None]];
(* 更新時刻 (UNIX 秒、UTC)。前の結果と比べるのと、今からの古さを量るのに使う *)
iNBEDocMTime[f_String] := With[{d = Quiet @ Check[FileDate[f, "Modification"], $Failed]}, If[DateObjectQ[d], Round[UnixTime[d]], None]];
(* 印の名前を流し読みで探す (ファイル全体を式にも文字列にもしない)。1 バイトを 1 文字として読む *)
iNBEDocMarkerHit[f_String] := With[{r = Quiet @ Check[Block[{$CharacterEncoding = "ISO8859-1"}, FindList[f, $iNBEDocMarkers, 1]], $Failed]},
  If[ListQ[r], r =!= {}, $Failed]];
iNBEDocCodes[v_Association] := Select[Lookup[#, "Code", None] & /@ Replace[Lookup[v, "Findings", {}], Except[_List] -> {}], StringQ];

(* 構造を担うセルの機密の印 (lint。文書 16 の 5.1 節・5.11 節・6.7 節)。構造を担うセル (先頭のメタデータ・見出し・todo・ヘッダ) は
   暗号化しない。中身は要約・todo・今日の予定の取り込みが読み、todo の取り出しは印を見ずに本文を写す。そこに機密の印 (PL 0.5 超) が
   付いていれば、所有者 (か仕組み) が機密と考えた文が平文のまま残り、写しにも入る。印の付いたセルを、場所つきで数える。
   - 出どころ Evaluation の印 (評価が触れた入力セル。中身の PL ではない) は数えない。
   - Input のセル (InitializationCell と最初の Input) は、所有者が宣言した (Declared) 印だけを数える (D3: 入力の中身の PL は宣言だけで上がる)。
     最初の Input は、中身がメタデータの形 (連想) のときだけ数える (2026-12-13、iNBEFirstInputMetaQ)。
   - 段 1 (出どころ Declared か Derived で PL 0.95 以上) の印は "Tier1"、ほかは "Marked"。
   印の無い機密の文は見つけられない (中身の語を名簿と照らすには、段 1 の名簿の復号が要る)。 *)
iNBEDocStructural[light_Cell, style_String, firstInputQ_, path_List] := Module[{cc = iNBEClaudeTags[light], pl, origin, role},
  pl = iNBEMarkPL[cc];
  origin = Lookup[cc, "plOrigin", None];
  If[! (NumericQ[pl] && pl > 0.5) || origin === "Evaluation", Return[None]];
  role = iNBEStructuralRoleOf[light];
  If[role === None && TrueQ[firstInputQ], role = "Metadata"];
  If[! StringQ[role] || (MemberQ[$iNBEInputStyles, style] && origin =!= "Declared"), Return[None]];
  <|"Kind" -> "Structural", "CellPath" -> path, "Style" -> style, "Role" -> role, "PrivacyLevel" -> pl,
    "PLOrigin" -> If[StringQ[origin], origin, "Unknown"],
    "Level" -> If[MemberQ[{"Declared", "Derived"}, origin] && pl >= 0.95 - 10^-6, "Tier1", "Marked"]|>];

(* 1 つのセル。返すのは見つけたことだけ (数えないセルは None)。firstInputQ: ノートブックの最初の Input セル (メタデータの読み手が最後に頼る所) *)
iNBEDocEntry[{hc_HoldComplete, path_List}] := iNBEDocEntry[{hc, path}, False];
iNBEDocEntry[{hc_HoldComplete, path_List}, firstInputQ_] := Module[{tr = iNBEHeldTR[hc], style, light, cc, v, pl, k, s},
  (* TaggingRules を値に戻せないセル: 印の名前があれば「読めない」と数える *)
  If[tr === None, Return[If[FreeQ[iNBEHeldOpt[hc, TaggingRules], "plOrigin" | "NBEnc"], None, <|"Kind" -> "Unreadable", "CellPath" -> path|>]]];
  style = iNBEHeldStyle[hc];
  light = Cell["", style, TaggingRules -> tr];
  If[SourceVaultNBEncPendingQ[light],
    v = iNBEVerifyPending[light];
    Return[If[v["Status"] === "Invalid", <|"Kind" -> "Invalid", "CellPath" -> path, "Pending" -> True, "Codes" -> iNBEDocCodes[v]|>,
      <|"Kind" -> "Pending", "CellPath" -> path, "CellUUID" -> v["CellUUID"]|>]]];
  If[SourceVaultNBEncPlaceholderQ[light],
    v = Quiet @ Check[SourceVaultNBEncVerifyCell[light], $Failed];
    (* 鍵の版も数える (2026-12-08。古い版の置物を SourceVaultNBEncRekey で暗号化し直すときの目安) *)
    (* 2026-12-12: 鍵の組も持つ (版の数は nbcell だけを数える。段 2 の nbcell2 は別に数える。11.40 節) *)
    Return[Switch[If[AssociationQ[v], Lookup[v, "Status", None], None],
      "Verified", <|"Kind" -> "Verified", "KeyVersion" -> Lookup[iNBERaw[light], "KeyVersion", None], "KeyGroup" -> Lookup[iNBERaw[light], "KeyGroup", None]|>,
      "Unverified", <|"Kind" -> "Unverified", "KeyVersion" -> Lookup[iNBERaw[light], "KeyVersion", None], "KeyGroup" -> Lookup[iNBERaw[light], "KeyGroup", None]|>,
      _, <|"Kind" -> "Invalid", "CellPath" -> path, "Codes" -> If[AssociationQ[v], iNBEDocCodes[v], {"VerifyFailed"}]|>]]];
  If[MatchQ[iNBEHeldOpt[hc, InitializationCell], HoldComplete[True]], light = Append[light, InitializationCell -> True]];
  s = iNBEDocStructural[light, style, firstInputQ, path];
  If[AssociationQ[s], Return[s]];
  cc = iNBEClaudeTags[light];
  pl = iNBEMarkPL[cc];
  If[! MemberQ[{"Declared", "Derived"}, Lookup[cc, "plOrigin", None]] || ! (NumericQ[pl] && pl >= 0.95 - 10^-6), Return[None]];
  k = iNBEClassify[light, iNBEHeldBytes[hc]];
  Which[
    k["Kind"] === "Candidate", <|"Kind" -> "Tier1Plain", "CellPath" -> path, "Style" -> style, "PLOrigin" -> cc["plOrigin"], "PrivacyLevel" -> pl|>,
    k["Kind"] === "Excluded" && Lookup[k, "Reason", None] === "TooLarge",
      <|"Kind" -> "Tier1Plain", "CellPath" -> path, "Style" -> style, "PLOrigin" -> cc["plOrigin"], "PrivacyLevel" -> pl, "Reason" -> "TooLarge"|>,
    True, None]];
iNBEDocEntry[___] := None;

(* 1 つのファイル。印の名前が無ければ式にしない *)
iNBEDocFileCheck[f_String, maxParse_] := Module[{hit, n, b, held, es, firstIn, rows, pick},
  hit = iNBEDocMarkerHit[f];
  If[hit === $Failed, Return[<|"Skipped" -> "ReadFailed"|>]];
  If[! TrueQ[hit], Return[<|"Skipped" -> "NoMarks"|>]];
  n = Quiet @ Check[FileByteCount[f], 0];
  If[NumericQ[maxParse] && IntegerQ[n] && n > maxParse, Return[<|"Skipped" -> "TooLargeToScan"|>]];
  b = iNBEReadFileBytes[f];
  If[! ByteArrayQ[b], Return[<|"Skipped" -> "ReadFailed"|>]];
  held = iNBEHeldNotebook[b]; b = Null;
  If[held === $Failed, Return[<|"Skipped" -> "NotANotebook"|>]];
  es = iNBEHeldEntries[iNBEHeldCellsList[held], {}];
  (* 最初の Input セル (文書の順。グループの中も含む)。2026-12-13: 中身がメタデータの形のときだけ先頭のメタデータ (宣言の判定
     NBAccess`NBCellStructuralRole と同じ決まり。違うと、宣言できたセルをここで「構造を担うセルに機密の印」と数えてしまう) *)
  firstIn = FirstPosition[es, {e_HoldComplete, _} /; iNBEHeldStyle[e] === "Input", {None}, {1}][[1]];
  If[firstIn =!= None && ! iNBEFirstInputMetaQ[es[[firstIn, 1]]], firstIn = None];
  rows = DeleteCases[MapIndexed[iNBEDocEntry[#1, #2[[1]] === firstIn] &, es], None];
  pick = Function[kind, KeyDrop[#, "Kind"] & /@ Select[rows, #Kind === kind &]];
  <|"Tier1Plain" -> pick["Tier1Plain"], "Invalid" -> pick["Invalid"], "Pending" -> pick["Pending"], "Structural" -> pick["Structural"],
    "Verified" -> Count[rows, _?(#Kind === "Verified" &)], "Unverified" -> Count[rows, _?(#Kind === "Unverified" &)],
    "Unreadable" -> Count[rows, _?(#Kind === "Unreadable" &)],
    (* 確かめに通った置物の鍵の版ごとの数 (JSON に書くので、版は文字列のキー)。暗号化し直しと古い版を外す裏付けに使うので、
       段 1 の nbcell の置物だけ。段 2 の nbcell2 の置物は "Tier2" に数だけ (2026-12-12、11.40 節) *)
    "KeyVersions" -> iNBEDocVersionCounts[Lookup[Select[rows, MemberQ[{"Verified", "Unverified"}, #Kind] && Lookup[#, "KeyGroup", $iNBEGroup] =!= $iNBEGroup2 &],
      "KeyVersion", {}]],
    "Tier2" -> Count[rows, _?(MemberQ[{"Verified", "Unverified"}, #Kind] && Lookup[#, "KeyGroup", None] === $iNBEGroup2 &)]|>];
iNBEDocVersionCounts[vs_List] := KeySort[Counts[If[IntegerQ[#], IntegerString[#], "Unknown"] & /@ vs]];
iNBEDocVersionCounts[_] := <||>;
(* 前の回の結果に鍵の版の数が無い (2026-12-08 より前の版で調べた) のに、置物があったファイルは、読み直す *)
iNBEDocNeedsVersionsQ[r_Association] := ! KeyExistsQ[r, "KeyVersions"] && (Lookup[r, "Verified", 0] + Lookup[r, "Unverified", 0]) > 0;
iNBEDocNeedsVersionsQ[_] := False;

(* 要約 (数だけ。保留の置物は CellUUID とファイルの更新時刻だけ: 検査がこのカーネルのメモリと照らす) *)
iNBEDocSummarize[entries_Association, meta_Association] := Module[{rs = Values[entries], res, t1, inv, pend, st},
  res = Replace[Lookup[#, "Result", <||>] & /@ rs, Except[_Association] -> <||>, {1}];
  t1 = Replace[Lookup[#, "Tier1Plain", {}] & /@ res, Except[_List] -> {}, {1}];
  inv = Replace[Lookup[#, "Invalid", {}] & /@ res, Except[_List] -> {}, {1}];
  st = Replace[Lookup[#, "Structural", {}] & /@ res, Except[_List] -> {}, {1}];
  pend = Join @@ MapThread[Function[{e, r}, <|"CellUUID" -> Lookup[#, "CellUUID", Null], "MTime" -> Lookup[e, "MTime", Null]|> & /@
      Replace[Lookup[r, "Pending", {}], Except[_List] -> {}]], {rs, res}];
  <|"Version" -> $iNBEDocVersion, "ScannedAt" -> iNBENowUTC[], "ScannedAtUnix" -> UnixTime[],
    "Complete" -> (Lookup[meta, "NotChecked", 0] === 0), "Roots" -> Lookup[meta, "Roots", 0], "Files" -> Length[rs],
    "Checked" -> Lookup[meta, "Checked", 0], "NotChecked" -> Lookup[meta, "NotChecked", 0], "Seconds" -> Lookup[meta, "Seconds", Null],
    "Tier1PlainCells" -> Total[Length /@ t1], "Tier1PlainFiles" -> Count[t1, {__}],
    "Tier1TooLarge" -> Count[Join @@ t1, _?(Lookup[#, "Reason", None] === "TooLarge" &)],
    "InvalidPlaceholders" -> Total[Length /@ inv], "InvalidFiles" -> Count[inv, {__}],
    "InvalidCodes" -> Counts[Flatten[Lookup[#, "Codes", {}] & /@ (Join @@ inv)]],
    "VerifiedPlaceholders" -> Total[Lookup[#, "Verified", 0] & /@ res], "UnverifiedPlaceholders" -> Total[Lookup[#, "Unverified", 0] & /@ res],
    "PlaceholderKeyVersions" -> KeySort[Merge[Select[Lookup[#, "KeyVersions", <||>] & /@ res, AssociationQ], Total]],
    "Tier2Placeholders" -> Total[Replace[Lookup[#, "Tier2", 0] & /@ res, Except[_Integer] -> 0, {1}]],
    "PendingCells" -> Length[pend], "Pending" -> Take[pend, UpTo[$iNBEDocPendingListMax]],
    "UnreadableCells" -> Total[Lookup[#, "Unreadable", 0] & /@ res],
    "StructuralCells" -> Total[Length /@ st], "StructuralFiles" -> Count[st, {__}],
    "StructuralTier1" -> Count[Join @@ st, _?(Lookup[#, "Level", None] === "Tier1" &)],
    "StructuralRoles" -> Counts[Select[Lookup[#, "Role", None] & /@ (Join @@ st), StringQ]],
    "Skipped" -> Counts[Select[Lookup[#, "Skipped", None] & /@ res, StringQ[#] && # =!= "NoMarks" &]]|>];

(* 見つけたことのあるファイル (パスつき。Report と走査の戻り値だけが返す) *)
iNBEDocFindings[entries_Association] := Select[
  Function[e, With[{r = Replace[Lookup[e, "Result", <||>], Except[_Association] -> <||>]},
    <|"Path" -> Lookup[e, "Path", Null], "Tier1Plain" -> Lookup[r, "Tier1Plain", {}], "Invalid" -> Lookup[r, "Invalid", {}],
      "Pending" -> Lookup[r, "Pending", {}], "Structural" -> Lookup[r, "Structural", {}], "Skipped" -> Lookup[r, "Skipped", None],
      "Stale" -> TrueQ[Lookup[e, "Stale", False]]|>]] /@ Values[entries],
  #Tier1Plain =!= {} || #Invalid =!= {} || #Pending =!= {} || #Structural =!= {} || MemberQ[{"TooLargeToScan", "ReadFailed", "NotANotebook"}, #Skipped] &];

Options[SourceVaultNBEncDoctorScan] = {"Directory" -> Automatic, "BudgetSeconds" -> Infinity, "MaxParseBytes" -> Automatic, "ProgressFunction" -> None};
SourceVaultNBEncDoctorScan[opts : OptionsPattern[]] := With[{roots = iNBEDefaultRoots[]},
  If[roots === {}, iNBEFail["NoRoots", "$onWork・$offWork のフォルダが見つかりません。フォルダを渡してください: SourceVaultNBEncDoctorScan[dir]。"],
    SourceVaultNBEncDoctorScan[roots, opts]]];
SourceVaultNBEncDoctorScan[p_String, opts : OptionsPattern[]] := SourceVaultNBEncDoctorScan[{p}, opts];
SourceVaultNBEncDoctorScan[ps : {__String}, OptionsPattern[]] := Module[
  {dir = OptionValue["Directory"], budget = OptionValue["BudgetSeconds"], maxp = OptionValue["MaxParseBytes"], pf = OptionValue["ProgressFunction"],
   t0 = AbsoluteTime[], roots = ExpandFileName /@ ps, files, old, entries = <||>, tot, checked = 0, notChecked = 0, summary},
  If[dir === Automatic, dir = iNBEDocRoot[]];
  If[! StringQ[dir], Return[iNBEFail["NoLocalState", "手元の状態の置き場 (LocalState) が決まっていません。SourceVault を読み込んでから呼んでください。"]]];
  If[maxp === Automatic, maxp = $iNBEDocMaxParseBytes];
  If[! NumericQ[budget], budget = Infinity];
  If[! AllTrue[roots, DirectoryQ[#] || FileExistsQ[#] &],
    Return[iNBEFail["NotFound", "渡した場所のうち " <> ToString[Count[roots, _?(! (DirectoryQ[#] || FileExistsQ[#]) &)]] <> " 件が見つかりません。"]]];
  files = DeleteDuplicatesBy[Join @@ (iNBENotebookFiles /@ roots), iNBEPathKey];
  old = Lookup[iNBEAssocOr[iNBEReadJSON[FileNameJoin[{dir, "cache.json"}]]], "Files", <||>];
  If[! AssociationQ[old], old = <||>];
  tot = Length[files];
  If[pf =!= None, Quiet @ Check[pf[0, tot], Null]];
  Do[
    Module[{f = files[[i]], key, sz, mt, o},
      key = iNBEPathKey[f]; sz = Quiet @ Check[FileByteCount[f], None]; mt = iNBEDocMTime[f]; o = Lookup[old, key, None];
      Which[
        (* 大きさと更新時刻が前の回と同じファイルは読まない。ただし、前の回に読めなかったファイルと、上限を上げた回の「大きすぎて読まなかった」ファイルは読む *)
        AssociationQ[o] && Lookup[o, "Version", None] === $iNBEDocVersion && Lookup[o, "Size", None] === sz && Lookup[o, "MTime", None] === mt &&
            AssociationQ[Lookup[o, "Result", None]] && ! TrueQ[Lookup[o, "Stale", False]] && ! iNBEDocNeedsVersionsQ[o["Result"]] &&
            With[{sk = Lookup[o["Result"], "Skipped", None]}, ! (MemberQ[{"ReadFailed", "NotANotebook"}, sk] || (sk === "TooLargeToScan" && IntegerQ[sz] && ! (NumericQ[maxp] && sz > maxp)))],
          entries[key] = o,
        (* 時間の予算を使い切った: 前の結果があれば古い印を付けて残す (次の回で読む) *)
        AbsoluteTime[] - t0 > budget,
          notChecked++;
          If[AssociationQ[o] && AssociationQ[Lookup[o, "Result", None]], entries[key] = Append[o, "Stale" -> True]],
        True,
          entries[key] = <|"Path" -> f, "Size" -> sz, "MTime" -> mt, "Version" -> $iNBEDocVersion, "CheckedAtUnix" -> UnixTime[],
            "Result" -> Replace[Quiet @ Check[iNBEDocFileCheck[f, maxp], $Failed], Except[_Association] -> <|"Skipped" -> "ReadFailed"|>]|>;
          checked++];
      If[pf =!= None, Quiet @ Check[pf[i, tot], Null]]],
    {i, tot}];
  (* 渡した場所の外のファイルは、前の結果をそのまま残す (1 冊だけ調べ直しても、2 つのフォルダ全体の結果を消さない)。
     渡した場所の中で見つからなかったファイル (消えたもの) は外す *)
  With[{rks = StringReplace[iNBEPathKey[#], RegularExpression["[\\\\/]+$"] -> ""] & /@ roots},
    KeyValueMap[Function[{k, o},
      If[! KeyExistsQ[entries, k] && AssociationQ[o] && Lookup[o, "Version", None] === $iNBEDocVersion &&
          ! AnyTrue[rks, Function[r, k === r || StringStartsQ[k, r <> "\\"] || StringStartsQ[k, r <> "/"]]],
        entries[k] = o]], old]];
  summary = iNBEDocSummarize[entries, <|"Roots" -> Length[roots], "Checked" -> checked, "NotChecked" -> notChecked, "Seconds" -> Round[AbsoluteTime[] - t0]|>];
  If[iNBEWriteJSON[FileNameJoin[{dir, "cache.json"}], <|"Version" -> $iNBEDocVersion, "Files" -> entries|>] === $Failed ||
      iNBEWriteJSON[FileNameJoin[{dir, "summary.json"}], summary] === $Failed,
    Return[iNBEFail["WriteFailed", "手元の置き場に結果を書けませんでした。"]]];
  <|"Status" -> "OK", "Complete" -> summary["Complete"], "Totals" -> KeyDrop[summary, {"Pending", "Version"}], "Files" -> iNBEDocFindings[entries]|>];
SourceVaultNBEncDoctorScan[___] := iNBEFail["BadArguments", "SourceVaultNBEncDoctorScan[] か SourceVaultNBEncDoctorScan[フォルダか .nb のパス] の形で渡してください。"];

(* 要約を読む。数 KB〜数十 KB の JSON なので、検査 (60 秒ごと) のたびに読み直す (更新時刻で前の読みを使い回すと、同じ秒の書き換えを見逃す) *)
iNBEDocSummaryRead[] := Module[{f = iNBEDocPath["summary.json"], s},
  If[! StringQ[f] || ! FileExistsQ[f], Return[None]];
  s = iNBEReadJSON[f];
  If[AssociationQ[s] && Lookup[s, "Version", None] === $iNBEDocVersion, s, None]];

(* ---- 別のカーネルで走らせる (一覧の台本と同じ仕組み。回は 1 つだけ持つ) ---- *)
iNBEDocJobDir[] := iNBEDocPath["job"];
iNBEDocJobState[] := Module[{dir = iNBEDocJobDir[], job, done, prog, alive = None, now = AbsoluteTime[], started, lastAbs, state},
  If[! StringQ[dir] || ! FileExistsQ[FileNameJoin[{dir, "job.json"}]], Return[<|"Status" -> "None"|>]];
  job = iNBEAssocOr[iNBEReadJSON[FileNameJoin[{dir, "job.json"}]]];
  done = iNBEReadJSON[FileNameJoin[{dir, "done.json"}]];
  prog = iNBEAssocOr[iNBEReadJSON[FileNameJoin[{dir, "progress.json"}]]];
  If[MatchQ[$iNBEDocProc, _ProcessObject] && done === None,
    alive = Quiet @ Check[ProcessStatus[$iNBEDocProc], "Unknown"];
    If[alive === "Finished", done = iNBEReadJSON[FileNameJoin[{dir, "done.json"}]]]];
  started = Lookup[job, "StartedAtAbs", None];
  lastAbs = Max[Select[{Lookup[prog, "AtAbs", None], started}, NumericQ], -Infinity];
  state = Which[
    AssociationQ[done] && Lookup[done, "Status", None] === "OK", "Done",
    AssociationQ[done], "Failed",
    alive === "Running", "Running",
    alive === "Finished", "Exited",
    now - lastAbs <= $iNBEInvStaleSeconds, "Running",
    True, "Unknown"];
  <|"Status" -> state, "JobId" -> Lookup[job, "JobId", Missing[]], "StartedAt" -> Lookup[job, "StartedAt", Missing[]],
    "StartedAtUnix" -> Lookup[job, "StartedAtUnix", Missing[]], "Done" -> Lookup[prog, "Done", Missing[]], "Total" -> Lookup[prog, "Total", Missing[]],
    "Reason" -> Which[AssociationQ[done], Lookup[done, "Reason", Missing[]], state === "Exited", "ExitedWithoutResult", True, Missing[]]|>];

(* 別のカーネルの中で走る本体 (試験では、同じカーネルの中で呼ぶ)。メッセージは数えるだけ (iNBEInvJobRun と同じ) *)
iNBEDocJobRun[cfg_Association] := Module[{dir = cfg["Dir"], t0 = AbsoluteTime[], last = -Infinity, msgs = <||>, handler, pf, r, ok},
  handler = Function[m, With[{k = Replace[m, {Hold[Message[MessageName[s_Symbol, t_String], ___], True] :> (SymbolName[Unevaluated[s]] <> "::" <> t), _ -> None}]},
    If[StringQ[k], msgs[k] = Lookup[msgs, k, 0] + 1]]];
  Internal`AddHandler["Message", handler];
  pf = Function[{d, t}, If[d === t || AbsoluteTime[] - last >= 2.,
    last = AbsoluteTime[];
    iNBEWriteJSON[FileNameJoin[{dir, "progress.json"}], <|"Done" -> d, "Total" -> t, "AtAbs" -> AbsoluteTime[], "At" -> iNBENowUTC[]|>]]];
  r = WithCleanup[
    Block[{$Messages = {}}, SourceVaultNBEncDoctorScan[cfg["Roots"], "Directory" -> cfg["Root"], "ProgressFunction" -> pf]],
    Internal`RemoveHandler["Message", handler]];
  ok = AssociationQ[r] && Lookup[r, "Status", None] === "OK";
  iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], Join[
    If[ok, <|"Status" -> "OK", "Totals" -> r["Totals"]|>, <|"Status" -> "Failed", "Reason" -> If[FailureQ[r], First[r], "ScanFailed"]|>],
    <|"Seconds" -> Round[AbsoluteTime[] - t0], "FinishedAt" -> iNBENowUTC[], "Messages" -> msgs|>]];
  ok];

Options[SourceVaultNBEncDoctorScanStart] = {"DeadlineSeconds" -> 10800};
SourceVaultNBEncDoctorScanStart[opts : OptionsPattern[]] := With[{roots = iNBEDefaultRoots[]},
  If[roots === {}, iNBEFail["NoRoots", "$onWork・$offWork のフォルダが見つかりません。フォルダを渡してください: SourceVaultNBEncDoctorScanStart[dir]。"],
    SourceVaultNBEncDoctorScanStart[roots, opts]]];
SourceVaultNBEncDoctorScanStart[p_String, opts : OptionsPattern[]] := SourceVaultNBEncDoctorScanStart[{p}, opts];
SourceVaultNBEncDoctorScanStart[ps : {__String}, OptionsPattern[]] := Module[{root = iNBEDocRoot[], roots = ExpandFileName /@ ps, st, dir, id, cfg, run, proc},
  If[! StringQ[root], Return[iNBEFail["NoLocalState", "手元の状態の置き場 (LocalState) が決まっていません。SourceVault を読み込んでから呼んでください。"]]];
  If[! AllTrue[roots, DirectoryQ[#] || FileExistsQ[#] &],
    Return[iNBEFail["NotFound", "渡した場所のうち " <> ToString[Count[roots, _?(! (DirectoryQ[#] || FileExistsQ[#]) &)]] <> " 件が見つかりません。"]]];
  If[! StringQ[$iNBEPackageDir] || ! AllTrue[$iNBEInvLoadChain, FileExistsQ[FileNameJoin[{$iNBEPackageDir, #}]] &],
    Return[iNBEFail["PackageNotFound", "パッケージのフォルダが分かりません。SourceVault_nbenc.wl をファイルから読み込み直してください。"]]];
  st = iNBEDocJobState[];
  If[st["Status"] === "Running", Return[<|"Status" -> "AlreadyRunning", "JobId" -> st["JobId"],
    "Next" -> "調べている最中です。様子は SourceVaultNBEncDoctorStatus[]。"|>]];
  dir = iNBEDocJobDir[];
  If[DirectoryQ[dir], Quiet @ DeleteDirectory[dir, DeleteContents -> True]];
  If[! DirectoryQ[dir] && ! DirectoryQ[Quiet @ Check[CreateDirectory[dir, CreateIntermediateDirectories -> True], $Failed]],
    Return[iNBEFail["JobDirFailed", "手元の置き場にフォルダを作れませんでした。"]]];
  (* 消せなかった (前の回のプロセスがフォルダを使っている) ときも、前の回の終わりの印と進みは残さない *)
  Scan[Quiet @ DeleteFile[#] &, Select[FileNameJoin[{dir, #}] & /@ {"done.json", "progress.json"}, FileExistsQ]];
  id = "doc-" <> iNBERunId[];
  cfg = <|"JobId" -> id, "Dir" -> dir, "Root" -> root, "Roots" -> roots, "PackageDir" -> $iNBEPackageDir, "Load" -> $iNBEInvLoadChain,
    "RunFunction" -> "iNBEDocJobRun", "SupervisorTag" -> "nbenc-doctor", "Purpose" -> "checks the synced notebooks for the doctor (document 16, section 11.13)"|>;
  run = FileNameJoin[{dir, "run.wls"}];
  If[iNBEWriteJSON[FileNameJoin[{dir, "job.json"}], <|"Kind" -> "SourceVaultNBEncDoctorJob", "JobId" -> id, "StartedAt" -> iNBENowUTC[],
        "StartedAtAbs" -> AbsoluteTime[], "StartedAtUnix" -> UnixTime[], "Roots" -> Length[roots]|>] === $Failed ||
      iNBEWriteBytesAtomic[run, StringToByteArray[iNBEInvDriverText[cfg], "ISO8859-1"]] === $Failed,
    Return[iNBEFail["JobDirFailed", "手元の置き場に台本を書けませんでした。"]]];
  proc = iNBEInvSpawn[iNBEInvKernelCommand[run], dir, OptionValue["DeadlineSeconds"], cfg];
  If[proc === $Failed,
    iNBEWriteJSON[FileNameJoin[{dir, "done.json"}], <|"Status" -> "Failed", "Reason" -> "KernelNotStarted", "FinishedAt" -> iNBENowUTC[]|>];
    Return[iNBEFail["KernelNotStarted", "別のカーネルを起こせませんでした。" <> $iNBESeatAdvice, <|"JobId" -> id|>]]];
  $iNBEDocProc = If[MatchQ[proc, _ProcessObject], proc, None];
  <|"Status" -> "Started", "JobId" -> id, "Roots" -> Length[roots],
    "Next" -> "別のカーネルで調べています (このカーネルは待ちません)。様子は SourceVaultNBEncDoctorStatus[]、終わったら場所を SourceVaultNBEncDoctorReport[] で見ます。"|>];
SourceVaultNBEncDoctorScanStart[___] := iNBEFail["BadArguments", "SourceVaultNBEncDoctorScanStart[] か SourceVaultNBEncDoctorScanStart[フォルダ] の形で渡してください。"];

(* ---- 判定 (数だけ) ---- *)
iNBEDocPendingLiveQ[p_Association] := With[{u = Lookup[p, "CellUUID", None]}, StringQ[u] && iNBEMemLiveQ[u <> "|Pending"]];
iNBEDocPendingLiveQ[_] := False;
$iNBEDocStructuralNext = "場所は SourceVaultNBEncDoctorReport[] の \"Structural\" で見ます。見出し・todo・ヘッダ・先頭のメタデータのセルは暗号化しません " <>
  "(要約・todo・今日の予定の取り込みが読み、todo の写しには本文が平文で入ります)。機密の中身は本文のセルに移し、そのセルに宣言します。" <>
  "中身が機密でなければ、印を外します。";
$iNBEDocRemediation = <|
  "NBEncPlaintextTier1" -> "場所は SourceVaultNBEncDoctorReport[] で見ます。移すときは SourceVaultNBEncInventoryStart[] のあと SourceVaultNBEncInventoryView[] で選び、先に BitLocker で守られた USB へバックアップします (D11)。評価の出力 (Derived) は、鍵の組 nbcell の準備ができた FE で入力セルを評価し直しても置物になります。",
  "NBEncInvalidPlaceholder" -> "場所は SourceVaultNBEncDoctorReport[] で見ます。開いても復号しません。移行の前のバックアップか Dropbox の版の履歴から戻すか、セルを消して作り直します。",
  "NBEncPendingLeft" -> "場所は SourceVaultNBEncDoctorReport[] で見ます。中身はもう読めないので、入力セルを評価し直して作り直します。",
  "NBEncStructuralTier1" -> $iNBEDocStructuralNext,
  "NBEncStructuralMarked" -> $iNBEDocStructuralNext,
  "NBEncDoctorScanFailed" -> "残っているカーネルを止めて席を空けてから、SourceVaultNBEncDoctorScanStart[] でやり直します。",
  "NBEncDoctorStale" -> "SourceVaultNBEncDoctorScanStart[] で調べ直します (別のカーネルで走り、このカーネルは待ちません)。",
  "NBEncDoctorPartial" -> "SourceVaultNBEncDoctorScanStart[] で残りを調べます。",
  "NBEncNotScanned" -> "SourceVaultNBEncDoctorScanStart[] で調べます (別のカーネルで走り、このカーネルは待ちません)。"|>;

iNBEDocVerdict[s_, job_Association] := Module[{now = UnixTime[], failed, why, pend, live, recent, left, t1, inv, age, rc, h, says, sc, s1},
  failed = MemberQ[{"Failed", "Exited"}, job["Status"]] &&
    ! (AssociationQ[s] && NumericQ[Lookup[s, "ScannedAtUnix", None]] && NumericQ[Lookup[job, "StartedAtUnix", None]] && s["ScannedAtUnix"] >= job["StartedAtUnix"]);
  why = If[failed, ToString[Replace[Lookup[job, "Reason", Missing[]], _Missing -> job["Status"]]], ""];
  If[! AssociationQ[s],
    rc = Which[failed, "NBEncDoctorScanFailed", job["Status"] === "Running", "NBEncDoctorScanning", True, "NBEncNotScanned"];
    Return[<|"Component" -> "NBEnc", "Health" -> If[failed, "Degraded", "OK"], "ReasonCode" -> rc,
      "Message" -> Switch[rc,
        "NBEncDoctorScanFailed", "同期フォルダのノートブックを調べる別のカーネルが、結果を残せませんでした (" <> why <> ")。" <> $iNBESeatAdvice,
        "NBEncDoctorScanning", "同期フォルダのノートブックを、別のカーネルで調べている最中です。",
        _, "同期フォルダのノートブックを、まだ調べていません。"],
      "Scan" -> job["Status"], "Remediation" -> Lookup[$iNBEDocRemediation, rc, ""]|>]];
  pend = Select[Replace[Lookup[s, "Pending", {}], Except[_List] -> {}], AssociationQ];
  live = Count[pend, _?iNBEDocPendingLiveQ];
  recent = Count[pend, p_ /; ! iNBEDocPendingLiveQ[p] && NumericQ[Lookup[p, "MTime", None]] && now - p["MTime"] < $iNBEDocPendingGraceSeconds];
  (* 要約の一覧に載せきれなかった分は、残ったものとして数える (厳しい向き) *)
  left = Length[pend] - live - recent + Max[0, Lookup[s, "PendingCells", 0] - Length[pend]];
  t1 = Lookup[s, "Tier1PlainCells", 0]; inv = Lookup[s, "InvalidPlaceholders", 0];
  sc = Lookup[s, "StructuralCells", 0]; s1 = Lookup[s, "StructuralTier1", 0];
  age = If[NumericQ[Lookup[s, "ScannedAtUnix", None]], now - s["ScannedAtUnix"], Infinity];
  (* 構造を担うセルの段 1 の印は、暗号化できない段 1 の平文なので障害。ほかの印 (古い印・0.95 未満) は知らせるだけ (OK のまま) *)
  rc = Which[
    t1 > 0, "NBEncPlaintextTier1",
    inv > 0, "NBEncInvalidPlaceholder",
    left > 0, "NBEncPendingLeft",
    s1 > 0, "NBEncStructuralTier1",
    failed, "NBEncDoctorScanFailed",
    age > $iNBEDocStaleSeconds, "NBEncDoctorStale",
    ! TrueQ[Lookup[s, "Complete", True]], "NBEncDoctorPartial",
    sc > 0, "NBEncStructuralMarked",
    True, "NBEncOK"];
  h = If[MemberQ[{"NBEncPlaintextTier1", "NBEncInvalidPlaceholder", "NBEncPendingLeft", "NBEncStructuralTier1", "NBEncDoctorScanFailed"}, rc], "Degraded", "OK"];
  says = Join[
    If[t1 > 0, {"段 1 (PL 0.95 以上で、出どころが Declared か Derived) なのに暗号化されていない平文のセルが、同期フォルダの " <>
      ToString[Lookup[s, "Tier1PlainFiles", 0]] <> " 冊に " <> ToString[t1] <> " 個あります" <>
      If[Lookup[s, "Tier1TooLarge", 0] > 0, " (うち " <> ToString[s["Tier1TooLarge"]] <> " 個は大きすぎて暗号化できません)", ""] <> "。"}, {}],
    If[inv > 0, {"確かめに通らない置物 (壊れているか、書き換えられたもの) が " <> ToString[Lookup[s, "InvalidFiles", 0]] <> " 冊に " <> ToString[inv] <> " 個あります。"}, {}],
    If[left > 0, {"保留のまま保存された置物が " <> ToString[left] <> " 個あります (中身はもう読めません)。"}, {}],
    If[sc > 0, {"機密の印の付いた構造を担うセル (見出し・todo・ヘッダ・先頭のメタデータ。暗号化しないセル) が、" <>
      ToString[Lookup[s, "StructuralFiles", 0]] <> " 冊に " <> ToString[sc] <> " 個あります" <>
      If[s1 > 0, " (うち " <> ToString[s1] <> " 個は段 1 の宣言で、平文のまま残っています)", ""] <> "。"}, {}],
    If[failed, {"前回、調べる別のカーネルが結果を残せませんでした (" <> why <> ")。" <> $iNBESeatAdvice}, {}],
    If[rc === "NBEncDoctorStale", {"最後に調べたのは " <> ToString[Round[age/3600.]] <> " 時間前です。"}, {}],
    If[rc === "NBEncDoctorPartial", {"前回は時間の予算で途中までしか調べていません (" <> ToString[Lookup[s, "NotChecked", 0]] <> " 冊が残っています)。"}, {}],
    If[rc === "NBEncOK", {"同期フォルダの " <> ToString[Lookup[s, "Files", 0]] <> " 冊に、段 1 の平文のセル・確かめに通らない置物・残った保留の置物・" <>
      "機密の印の付いた構造を担うセルはありません。"}, {}]];
  <|"Component" -> "NBEnc", "Health" -> h, "ReasonCode" -> rc, "Message" -> StringRiffle[says, ""],
    "Tier1PlainCells" -> t1, "Tier1PlainFiles" -> Lookup[s, "Tier1PlainFiles", 0], "Tier1TooLarge" -> Lookup[s, "Tier1TooLarge", 0],
    "InvalidPlaceholders" -> inv, "InvalidFiles" -> Lookup[s, "InvalidFiles", 0], "InvalidCodes" -> Lookup[s, "InvalidCodes", <||>],
    "PendingLeft" -> left, "PendingInMemory" -> live, "PendingRecent" -> recent,
    "VerifiedPlaceholders" -> Lookup[s, "VerifiedPlaceholders", 0], "UnverifiedPlaceholders" -> Lookup[s, "UnverifiedPlaceholders", 0],
    "PlaceholderKeyVersions" -> Replace[Lookup[s, "PlaceholderKeyVersions", <||>], Except[_Association] -> <||>],
    (* 段 2 (nbcell2) の置物の数 (2026-12-12、11.40 節)。前の版の結果には無いので 0 *)
    "Tier2Placeholders" -> Replace[Lookup[s, "Tier2Placeholders", 0], Except[_Integer] -> 0],
    "StructuralCells" -> sc, "StructuralFiles" -> Lookup[s, "StructuralFiles", 0], "StructuralTier1" -> s1,
    "StructuralRoles" -> Lookup[s, "StructuralRoles", <||>],
    "UnreadableCells" -> Lookup[s, "UnreadableCells", 0], "Files" -> Lookup[s, "Files", 0], "Complete" -> TrueQ[Lookup[s, "Complete", True]],
    "Skipped" -> Lookup[s, "Skipped", <||>], "ScannedAt" -> Lookup[s, "ScannedAt", Missing[]],
    "ScanAgeHours" -> If[NumericQ[age], Round[age/3600., 0.1], Missing[]], "Scan" -> job["Status"],
    "Remediation" -> Lookup[$iNBEDocRemediation, rc, ""]|>];

(* ---- 自動で調べ直す (SystemDoctor の検査から。FE につながったカーネルだけ) ---- *)
iNBEDocFEQ[] := If[iNBESeamQ[] && BooleanQ[$iNBEDocFESeam], $iNBEDocFESeam, TrueQ[Quiet @ Check[$Notebooks, False]]];
iNBEDocFreeSeats[] := Quiet @ Check[With[{m = $MaxLicenseProcesses, u = $LicenseProcesses},
  Which[m === Infinity, Infinity, IntegerQ[m] && IntegerQ[u], m - u, True, None]], None];
iNBEDocMaybeAutoStart[roots_List, s_, job_Association] := Module[{now = UnixTime[], last, free, r, rec},
  If[! TrueQ[$SourceVaultNBEncDoctorAutoScan] || roots === {} || ! iNBEDocFEQ[], Return[None]];
  (* 最初の走査 (実際のフォルダを初めて全部読む) は所有者が始める。検査が起こすのは、調べ直しだけ *)
  If[! AssociationQ[s], Return[None]];
  If[NumericQ[Lookup[s, "ScannedAtUnix", None]] && now - s["ScannedAtUnix"] < $iNBEDocIntervalSeconds, Return[None]];
  If[job["Status"] === "Running", Return[None]];
  (* 起こしたあとは $iNBEDocRetrySeconds の間は起こさない (このカーネルの記憶と、手元の記録の両方を見る。記録を書けない機でも毎回は起こさない) *)
  If[now - $iNBEDocLastAutoUnix < $iNBEDocRetrySeconds, Return[None]];
  last = iNBEAssocOr[With[{p = iNBEDocPath["autostart.json"]}, If[StringQ[p], iNBEReadJSON[p], None]]];
  If[NumericQ[Lookup[last, "AtUnix", None]] && now - last["AtUnix"] < $iNBEDocRetrySeconds, Return[None]];
  $iNBEDocLastAutoUnix = now;
  free = iNBEDocFreeSeats[];
  r = If[free === Infinity || (IntegerQ[free] && free >= $iNBEDocMinFreeSeats), SourceVaultNBEncDoctorScanStart[roots], <|"Status" -> "NoFreeSeat"|>];
  rec = <|"AtUnix" -> now, "At" -> iNBENowUTC[], "Result" -> Which[AssociationQ[r], ToString[Lookup[r, "Status", "?"]], FailureQ[r], First[r], True, "Failed"],
    "FreeSeats" -> If[IntegerQ[free], free, Null]|>;
  With[{p = iNBEDocPath["autostart.json"]}, If[StringQ[p], iNBEWriteJSON[p, rec]]];
  rec];

(* SystemDoctor の検査 "NBEnc" (60 秒ごと)。読むのは小さい要約と回の印だけ。返すのは数だけ *)
iNBEDocProbe[] := Module[{roots = iNBEDefaultRoots[], s = iNBEDocSummaryRead[], job, auto},
  If[roots === {} && ! AssociationQ[s],
    Return[<|"Component" -> "NBEnc", "Health" -> "OK", "ReasonCode" -> "NotApplicable",
      "Message" -> "このカーネルでは $onWork・$offWork が決まっていないので、調べるフォルダがありません。"|>]];
  job = iNBEDocJobState[];
  auto = iNBEDocMaybeAutoStart[roots, s, job];
  If[auto =!= None, job = iNBEDocJobState[]; s = iNBEDocSummaryRead[]];
  Join[iNBEDocVerdict[s, job], If[AssociationQ[auto], <|"AutoScan" -> auto["Result"]|>, <||>]]];

SourceVaultNBEncDoctorStatus[] := Module[{v = iNBEDocVerdict[iNBEDocSummaryRead[], iNBEDocJobState[]], job = iNBEDocJobState[]},
  Join[KeyDrop[v, "Component"], <|"Job" -> KeyTake[job, {"Status", "StartedAt", "Done", "Total", "Reason"}],
    "AutoScan" -> TrueQ[$SourceVaultNBEncDoctorAutoScan]|>]];
SourceVaultNBEncDoctorStatus[___] := iNBEFail["BadArguments", "SourceVaultNBEncDoctorStatus[] の形で呼んでください。"];

SourceVaultNBEncDoctorReport[] := Module[{c = With[{p = iNBEDocPath["cache.json"]}, If[StringQ[p], iNBEReadJSON[p], None]], s = iNBEDocSummaryRead[]},
  If[! AssociationQ[c] || ! AssociationQ[Lookup[c, "Files", None]] || ! AssociationQ[s],
    Return[iNBEFail["NoResult", "まだ調べていません。SourceVaultNBEncDoctorScanStart[] で調べます (別のカーネルで走り、このカーネルは待ちません)。"]]];
  <|"Status" -> "OK", "ScannedAt" -> Lookup[s, "ScannedAt", Missing[]], "Complete" -> TrueQ[Lookup[s, "Complete", True]],
    "Totals" -> KeyDrop[s, {"Pending", "Version"}], "Files" -> iNBEDocFindings[c["Files"]],
    "Next" -> <|"Tier1Plain" -> $iNBEDocRemediation["NBEncPlaintextTier1"], "Invalid" -> $iNBEDocRemediation["NBEncInvalidPlaceholder"],
      "Pending" -> $iNBEDocRemediation["NBEncPendingLeft"], "Structural" -> $iNBEDocStructuralNext,
      "Skipped" -> "TooLargeToScan は 300 MB を超えるので式にしていません (SourceVaultNBEncDoctorScan[パス, \"MaxParseBytes\" -> Infinity] で調べられます)。" <>
        "\"Stale\" -> True のファイルは、前の回の結果のままです (時間の予算で読めなかった)。"|>|>];
SourceVaultNBEncDoctorReport[___] := iNBEFail["BadArguments", "SourceVaultNBEncDoctorReport[] の形で呼んでください。"];

Quiet @ Check[If[Length[DownValues[SourceVault`SourceVaultDiagnosticsRegisterProbe]] > 0,
  SourceVault`SourceVaultDiagnosticsRegisterProbe["NBEnc", Function[iNBEDocProbe[]]]], Null];

(* ------------------------------------------------------------
   評価の出力を置物に替える (Inc4、2026-12-09。文書 16 の 5.6 節、所有者の決定 D9・D10)
   - 評価の終わり (SourceVault_privacy.wl の CellEpilog) が、透かしが 0.95 以上の評価の出力セルごとに
     SourceVaultNBEncSealOutputCell を呼ぶ。暗号化できればその置物に、できなければ保留の置物に替え、中身はメモリの表に入れる
     (所有者は結果をそのまま見続けられる。期間は解錠と同じ決まり D8)。暗号化できたら索引 I3 の断片も書く (6.4 節)。
   - 2026-12-20 (11.42 節): 段 2 の置物の入力 (秘匿 2 で宣言した Input・Code) の出力も、評価の終わりに段 2 の置物 (nbcell2) に替える。
     透かしが 0.95 未満でも、入力が段 2 の置物でなければ替えない (iNBETier2OutputQ)。保留の置物は段 1 だけ。
   - 替えるのは、$SourceVaultNBEncReplaceOutputs が True で、セルの暗号化を始めた保管先のときだけ (D10):
     台帳に鍵の組 nbcell の記録がある・台帳があるのに読めない・確かめられない (保留の側に倒す)・そのノートに置物がある。
     始める前の保管先・切り替えが False のときは "Mark" を返し、呼び出し側が今までどおり印を付ける。
   - 切り替えの既定は False: 評価の終わりの置き換えが所有者の FE で動くこと (Inc0 の U4) を確かめるまで。
     守りを決める設定なので、$SourceVaultAtRestEnforce と同じく承認の要る記号に入れる (モデルの提案コードが黙って変えない。
     値は SystemDoctor の Policy の基準に入る。所有者が自分の評価で変えるのはそのまま通る)。
   - FE を書き換えるのは FE の通常の評価 (主リンク) からだけ (R1・R2)。0.4 秒後のタスク・Dynamic・tick からは替えない
     (判定は atrest の尋ねてよい評価と同じ: FE につながり、Dynamic の同期の評価でも先取りの評価でもない)。
   - 置き換えが失敗したら ("WriteFailed")、平文の出力セルは残り、呼び出し側が印 (出どころ Derived) を付ける。
     Doctor の検出 (同期フォルダの段 1 の平文セル) がそれを数える (7 章の 1: 平文が残るのは評価の途中と置き換えの失敗だけ)
   ------------------------------------------------------------ *)
If[! BooleanQ[$SourceVaultNBEncReplaceOutputs], $SourceVaultNBEncReplaceOutputs = False];
If[! ListQ[$iNBEStartedCache], $iNBEStartedCache = {0, None}];
$iNBEStartedCacheSeconds = 10;

(* セルの暗号化を始めた保管先か (台帳だけで決まる分)。読むのは 10 秒に 1 回まで (評価の終わりのたびに呼ばれる) *)
iNBEStoreStarted[] := Module[{now = AbsoluteTime[], rd, r},
  If[now - $iNBEStartedCache[[1]] < $iNBEStartedCacheSeconds && AssociationQ[$iNBEStartedCache[[2]]], Return[$iNBEStartedCache[[2]]]];
  rd = If[Length[DownValues[SourceVault`AtRestPrivate`iATReadKeyring]] > 0, Quiet @ Check[SourceVault`AtRestPrivate`iATReadKeyring[], $Failed], $Failed];
  r = Which[
    FailureQ[rd] || ! AssociationQ[rd],
      <|"Started" -> True, "Why" -> "KeyringUnreadable", "Code" -> If[MatchQ[rd, _Failure], First[rd], "Unavailable"]|>,
    Lookup[rd, "Status", ""] === "Empty", <|"Started" -> False, "Why" -> "NoKeyring"|>,
    KeyExistsQ[Replace[Lookup[Lookup[rd, "Ring", <||>], "KeyGroups", <||>], Except[_Association] -> <||>], $iNBEGroup],
      <|"Started" -> True, "Why" -> "Keyring"|>,
    True, <|"Started" -> False, "Why" -> "NoGroup"|>];
  $iNBEStartedCache = {now, r};
  r];
iNBEResetStartedCache[] := ($iNBEStartedCache = {0, None});

(* 判定は atrest の「尋ねてよい評価」と同じ (試験は atrest の差し替え口 $iATEvalSeam の "Preemptive" で切り替える) *)
iNBESealAllowedQ[] := Length[DownValues[SourceVault`AtRestPrivate`iATAskableQ]] > 0 &&
  TrueQ[Quiet @ Check[SourceVault`AtRestPrivate`iATAskableQ[], False]];

(* 索引 I3 の断片 (6.4 節)。索引の部品が無い・鍵の組 nbindex の準備ができていないときは書かない (平文はどこにも書かない) *)
iNBEWriteShard[plain_Cell, ph_Cell] := If[Length[DownValues[SourceVault`SourceVaultNBIndexWriteShard]] === 0, "NoIndex",
  With[{r = Quiet @ Check[SourceVault`SourceVaultNBIndexWriteShard[plain, ph], $Failed]},
    Which[AssociationQ[r], ToString @ Lookup[r, "Status", "Unknown"], MatchQ[r, _Failure], First[r], True, "Failed"]]];

(* 核 (FE に依らない): 出力セル cell を置物・保留の置物にして、中身をメモリの表に入れる。key はノートブック (の身元)。
   hasPh は、そのノートに置物がすでにあるか (台帳で始めていなくても、置物のあるノートでは替える)。
   索引の断片は、ノートブックに書けたあとで呼び出し側が書く (書けなかった置物の断片を残さない) *)
(* tier2 (2026-12-20、11.42 節): 段 2 の置物の入力の出力。段 2 の鍵の組 nbcell2 で暗号化する。入力が置物なので、始めた保管先かは見ない。
   暗号化できなかったときは保留の置物にせず (保留の置物は段 1 だけ)、呼び出し側が今までどおり印を付ける *)
iNBESealOutput[cell_Cell, pl_?NumericQ, key_, hasPh_ : False, tier2_ : False] := Module[{st, style, enc, p, reason},
  If[! iNBEKeyQ[key], Return[iNBEFail["BadArguments", "ノートブック (か、その名前) を渡してください。"]]];
  If[N[pl] < 0.95 && ! TrueQ[tier2], Return[<|"Action" -> "Mark", "Reason" -> "NotTier1"|>]];
  If[SourceVaultNBEncPlaceholderQ[cell] || SourceVaultNBEncPendingQ[cell], Return[<|"Action" -> "Skip", "Reason" -> "AlreadyPlaceholder"|>]];
  style = iNBECellStyle[cell];
  If[! MemberQ[$iNBEGeneratedStyles, style], Return[<|"Action" -> "Mark", "Reason" -> "NotOutput", "Style" -> style|>]];
  If[N[pl] >= 0.95,
    st = iNBEStoreStarted[];
    If[! TrueQ[st["Started"]] && ! TrueQ[hasPh], Return[<|"Action" -> "Mark", "Reason" -> "NotStarted", "Why" -> st["Why"]|>]]];
  enc = SourceVaultNBEncEncodeCell[cell, "PrivacyLevel" -> pl, "PLOrigin" -> "Derived"];
  If[AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded",
    iNBERemember[key, enc["Cell"], cell];
    Return[<|"Action" -> "Replace", "Status" -> "Encoded", "Cell" -> enc["Cell"], "CellUUID" -> enc["CellUUID"]|>]];
  (* 暗号化できなかった: 平文のセルを残さず、保留の置物に替える (D9)。理由は失敗の種類の名前だけ *)
  reason = If[MatchQ[enc, _Failure], iNBEReasonTag[enc], "Other"];
  If[N[pl] < 0.95, Return[<|"Action" -> "Mark", "Reason" -> "Tier2NotEncrypted", "EncodeReason" -> reason|>]];
  p = SourceVaultNBEncPendingCell[cell, "PrivacyLevel" -> pl, "Reason" -> reason];
  If[AssociationQ[p] && Lookup[p, "Status", ""] === "Pending",
    iNBERemember[key, p["Cell"], cell];
    Return[<|"Action" -> "Replace", "Status" -> "Pending", "Cell" -> p["Cell"], "CellUUID" -> p["CellUUID"], "PendingReason" -> reason|>]];
  <|"Action" -> "Mark", "Reason" -> "PendingFailed", "EncodeReason" -> reason, "PendingError" -> If[MatchQ[p, _Failure], First[p], "Other"]|>];
iNBESealOutput[___] := iNBEFail["BadArguments", "iNBESealOutput[cell, pl, key] の形で渡してください。"];

iNBENotebookHasPlaceholdersQ[nb_NotebookObject] := With[{idx = iNBENotebookTaggedIndices[nb]}, ListQ[idx] && idx =!= {}];

iNBEBarPresentQ[nb_NotebookObject] := With[{d = Quiet @ Check[CurrentValue[nb, DockedCells], $Failed]},
  ! FreeQ[Replace[d, Except[_List | _Cell] -> {}], $iNBEBarTag]];
(* 置物が増えたあとにバーの数を合わせる。評価し直しで古い出力 (置物) が消えることもあるので、足さずに数え直す。
   数えるのは目印のタグ 2 つだけ (FE との往復は 4 回。小さい項目も読まない)。バーが無ければ置く *)
iNBEBarRefresh[nb_NotebookObject] := Module[{all, pend, uns},
  Quiet @ Check[NBAccess`NBInvalidateCellsCache[nb], Null];
  all = Quiet @ Check[NBAccess`NBCellIndicesByTag[nb, $iNBECellTag], $Failed];
  pend = Quiet @ Check[NBAccess`NBCellIndicesByTag[nb, $iNBEPendingCellTag], $Failed];
  (* Inc5b: 宣言したが暗号化できていないセル (目印のタグ) *)
  uns = iNBEDeclUnsealedIndices[nb];
  If[! ListQ[all] || ! ListQ[pend], Return["BarFailed"]];
  If[iNBEBarPresentQ[nb],
    iNBESetBarState[nb, <|"Encrypted" -> Length[Complement[all, pend]], "Pending" -> Length[pend], "Unsealed" -> If[ListQ[uns], Length[uns], 0]|>]; "Present",
    With[{r = Quiet @ Check[SourceVaultNBEncInstallBar[nb], $Failed]}, If[AssociationQ[r], r["Status"], "BarFailed"]]]];

(* セルの読み書きは NBAccess の公開 API を通す (rules/10。セルは NBAccess のセルの番号で指す)。
   書き込みの口 NBAccess`NBCellWriteEncrypted は、置物だけを、評価の出力か同じ CellUUID の保留の置物の上にだけ書き、
   書いたあとに読み戻して確かめる。選択 (カーソル) は動かさない *)
iNBEWriteCell[nb_NotebookObject, idx_Integer, ph_Cell] := With[{w = Quiet @ Check[NBAccess`NBCellWriteEncrypted[nb, idx, ph], $Failed]},
  AssociationQ[w] && Lookup[w, "Status", ""] === "Written"];

(* 出力 idx を段 2 の置物にしてよいか (2026-12-20、11.42 節。所有者の決定「自動にする」)。評価した入力 input が段 2 の鍵の組の置物で、
   PL がノートの保管先で段 2 のときだけ。透かしが 0.95 未満になる評価はほかにもある (メールの検索の表示 0.85 など)。
   それらは今までどおり印だけにする (所有者が段 2 と決めた入力ではなく、操作する表示のこともある) *)
iNBETier2OutputQ[nb_NotebookObject, idx_Integer, pl_?NumericQ, input_Integer] := Module[{get},
  get[k_String] := Quiet @ Check[NBAccess`NBCellGetTaggingRule[nb, input, {"SourceVault", "NBEnc", k}], None];
  0 < input < idx && StringQ[get["CellUUID"]] && get["KeyGroup"] === $iNBEGroup2 &&
    iNBETier[pl, iNBEStoreLevel[iNBEDeclFile[nb]]["AccessLevel"]] === 2];
iNBETier2OutputQ[___] := False;

SourceVaultNBEncSealOutputCell[nb_NotebookObject, idx_Integer, pl_?NumericQ] := iNBESealOutputAt[nb, idx, pl, None];
SourceVaultNBEncSealOutputCell[nb_NotebookObject, idx_Integer, pl_?NumericQ, input_Integer] := iNBESealOutputAt[nb, idx, pl, input];
iNBESealOutputAt[nb_NotebookObject, idx_Integer, pl_?NumericQ, input_] := Module[{expr, hasPh, r, ok, bar, shard, tier2 = N[pl] < 0.95},
  If[! TrueQ[$SourceVaultNBEncReplaceOutputs], Return[<|"Status" -> "Off"|>]];
  (* Inc5: 編集の窓 (ファイルを持たない作業用のノート) の出力は置物にしない (印だけ)。反映のときに中身から外す *)
  If[KeyExistsQ[$iNBEEdits, nb], Return[<|"Status" -> "Mark", "Reason" -> "EditWindow"|>]];
  If[tier2 && ! iNBETier2OutputQ[nb, idx, pl, input], Return[<|"Status" -> "NotTier1"|>]];
  If[! iNBESealAllowedQ[], Return[<|"Status" -> "NotMainLink"|>]];
  expr = Quiet @ Check[NBAccess`NBCellRead[nb, idx], $Failed];
  If[Head[expr] =!= Cell, Return[<|"Status" -> "Unreadable"|>]];
  hasPh = If[tier2 || TrueQ[iNBEStoreStarted[]["Started"]], False, iNBENotebookHasPlaceholdersQ[nb]];
  r = iNBESealOutput[expr, pl, nb, hasPh, tier2];
  If[! AssociationQ[r], Return[<|"Status" -> "Mark", "Reason" -> If[MatchQ[r, _Failure], First[r], "Failed"]|>]];
  (* 段 2 で暗号化できなかった出力は平文のまま残るので、記録に残す *)
  If[Lookup[r, "Reason", None] === "Tier2NotEncrypted",
    iNBEJournal[<|"Event" -> "Sealed", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[nb], "Result" -> "MarkOnly", "Tier" -> 2,
      "Reason" -> r["EncodeReason"]|>]];
  If[r["Action"] =!= "Replace", Return[Join[<|"Status" -> r["Action"]|>, KeyDrop[r, "Action"]]]];
  ok = iNBEWriteCell[nb, idx, r["Cell"]];
  iNBEJournal[Join[<|"Event" -> "Sealed", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[nb], "Result" -> If[TrueQ[ok], r["Status"], "WriteFailed"],
    "Reason" -> Lookup[r, "PendingReason", Null]|>, If[tier2, <|"Tier" -> 2|>, <||>]]];
  (* 書けなかった: 平文の出力セルが残る。呼び出し側が印を付ける。メモリの表に入れた分は、どこにも置物が無いので消す *)
  If[! TrueQ[ok],
    $iNBEMem = KeyDrop[$iNBEMem, iNBEMemKeyOfCell[r["Cell"]]]; $SourceVaultNBEncEpoch++;
    Return[<|"Status" -> "WriteFailed", "Kind" -> r["Status"]|>]];
  iNBETouch[nb];
  shard = If[r["Status"] === "Encoded", iNBEWriteShard[expr, r["Cell"]], None];
  bar = iNBEBarRefresh[nb];
  <|"Status" -> "Replaced", "Kind" -> r["Status"], "CellUUID" -> r["CellUUID"], "PendingReason" -> Lookup[r, "PendingReason", None],
    "Index" -> shard, "Bar" -> bar|>];
SourceVaultNBEncSealOutputCell[___] := <|"Status" -> "Mark", "Reason" -> "BadArguments"|>;

(* ---- 保留の置物をもう一度暗号化する ---- *)
(* 核 (FE に依らない): 保留の置物 ph の中身がメモリにあれば暗号化して、新しい置物を返す。メモリはまだ動かさない (書けてから動かす) *)
iNBERetryOne[ph_Cell] := Module[{k = iNBEMemKeyOfCell[ph], e, enc},
  If[! SourceVaultNBEncPendingQ[ph], Return[<|"Status" -> "NotPending"|>]];
  If[! iNBEMemLiveQ[k], Return[<|"Status" -> "Lost", "MemKey" -> k|>]];
  e = $iNBEMem[k];
  enc = SourceVaultNBEncEncodeCell[e["Cell"], "Replacing" -> ph];
  If[AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded",
    <|"Status" -> "Encoded", "Cell" -> enc["Cell"], "Content" -> e["Cell"], "MemKey" -> k, "CellUUID" -> enc["CellUUID"]|>,
    <|"Status" -> "StillPending", "Reason" -> If[MatchQ[enc, _Failure], iNBEReasonTag[enc], "Other"], "MemKey" -> k|>]];

(* 書けたあと: 中身を新しい置物の項目に移す。同じ保留の中身を持つ写しのノートブックがあれば、その分は残す *)
iNBERetryCommit[key_, r_Association] := Module[{old = Lookup[$iNBEMem, r["MemKey"], None]},
  iNBEMemPut[key, r["Cell"], r["Content"]];
  If[AssociationQ[old],
    If[DeleteCases[old["Notebooks"], key] === {}, $iNBEMem = KeyDrop[$iNBEMem, r["MemKey"]],
      $iNBEMem[r["MemKey"]] = Append[old, "Notebooks" -> DeleteCases[old["Notebooks"], key]]]];
  $SourceVaultNBEncEpoch++;];

iNBEPendingInMemoryQ[key_] := AnyTrue[Values[iNBEMemOwned[key]], #["Kind"] === "Pending" &];

Options[SourceVaultNBEncRetryPending] = {"Notify" -> False, "OnlyIfReady" -> False};
SourceVaultNBEncRetryPending[nb_NotebookObject, OptionsPattern[]] := Module[{idx, n = 0, still = 0, lost = 0, reasons = <||>, res},
  If[TrueQ[OptionValue["OnlyIfReady"]] &&
      ! (iNBEPendingInMemoryQ[nb] && TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ[$iNBEGroup], False]]),
    Return[<|"Status" -> "NotReady", "Encrypted" -> 0, "StillPending" -> 0, "Lost" -> 0, "Reasons" -> <||>|>]];
  If[! iNBESealAllowedQ[],
    Return[iNBEFail["NotMainLink", "保留の置物の暗号化は、FE の通常の評価かバーのボタンからだけ行います (Dynamic・タスクからは書き換えません)。"]]];
  idx = If[iNBENotebookOpenQ[nb], Quiet @ Check[NBAccess`NBInvalidateCellsCache[nb]; NBAccess`NBCellIndicesByTag[nb, $iNBEPendingCellTag], $Failed], $Failed];
  If[! ListQ[idx], Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  Scan[Function[i, Module[{ph, r, ok},
      ph = Quiet @ Check[NBAccess`NBCellRead[nb, i], $Failed];
      If[Head[ph] === Cell && SourceVaultNBEncPendingQ[ph],
        r = iNBERetryOne[ph];
        Switch[r["Status"],
          "Lost", lost++,
          "StillPending", still++; reasons[r["Reason"]] = Lookup[reasons, r["Reason"], 0] + 1,
          "Encoded",
            ok = iNBEWriteCell[nb, i, r["Cell"]];
            If[ok,
              iNBERetryCommit[nb, r]; n++;
              iNBEWriteShard[r["Content"], r["Cell"]],
              still++; reasons["WriteFailed"] = Lookup[reasons, "WriteFailed", 0] + 1]]]]],
    idx];
  If[n > 0,
    iNBETouch[nb];
    iNBEJournal[<|"Event" -> "Sealed", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[nb], "Result" -> "RetryEncoded", "Cells" -> n, "StillPending" -> still|>];
    iNBEBarRefresh[nb]];
  res = <|"Status" -> Which[n > 0 && still === 0 && lost === 0, "Encrypted", n > 0, "Partial", still > 0, "StillPending", lost > 0, "Lost", True, "NothingToDo"],
    "Encrypted" -> n, "StillPending" -> still, "Lost" -> lost, "Reasons" -> reasons|>;
  If[TrueQ[OptionValue["Notify"]], iNBENotifyRetry[res]];
  res];
SourceVaultNBEncRetryPending[___] := iNBEFail["BadArguments", "SourceVaultNBEncRetryPending[nb] の形で、開いているノートブックを渡してください。"];

iNBENotifyRetry[r_Association] := Module[{msg = StringRiffle[DeleteCases[{
      If[r["Encrypted"] > 0, ToString[r["Encrypted"]] <> " 個を暗号化して保存できる形にしました (ノートブックを保存してください)。", Nothing],
      If[r["StillPending"] > 0, ToString[r["StillPending"]] <> " 個はまだ暗号化できません (" <>
        StringRiffle[KeyValueMap[iNBEReasonText[#1] <> " " <> ToString[#2] <> " 個" &, r["Reasons"]], "、"] <> ")。", Nothing],
      If[r["Lost"] > 0, ToString[r["Lost"]] <> " 個は中身がメモリにありません。入力セルをもう一度評価してください。", Nothing],
      If[r["Status"] === "NothingToDo", "保存されていない機密セルはありません。", Nothing]}, Nothing], "\n"]},
  If[StringQ[msg] && msg =!= "",
    If[iNBESeamQ[] && $iNBENotify =!= Automatic, $iNBENotify[msg], Quiet @ Check[MessageDialog[msg, WindowTitle -> "SourceVault: 機密セル"], Null]]];];

(* ------------------------------------------------------------
   編集の窓・反映・新しい機密セル・置物の実行 (文書 16 の 5.8 節・5.9 節・5.10 節、Inc5。2026-12-09)

   編集の窓 = ファイルを持たない作業用のノート。CreateDocument で作り、閉じるときに尋ねない
   (ClosingSaveDialog -> False。U2: 閉じるときの「保存」は Save のフックで止まらないので必須。× は破棄と同じ)。
   Ctrl+S と「名前を付けて保存」は NotebookEventActions で反映に読み替える (PassEventsDown -> False。
   2026-12-09 に隠れた FE で、どちらのフックも動き、ファイルができないことを確かめた)。
   フックは先読みのリンクで走る (所有者の FE、12-09 の 2 回目。Method -> "Queued" を付けても効かない)。フックは書き換えず、
   窓の末尾に反映を呼ぶ 1 行の入力セルを書いて評価させる。反映はそのセルの評価 (主リンク) で走り、まずそのセルを消す。
   窓はノート全体を Private と宣言する (TaggingRules の {"SourceVault", "CloudPublishable"} -> False。NBAccess がどのセルも PL 1.0 と読む)。

   $iNBEEdits[窓] = <|"Source" -> 元のノート, "SourcePath" -> ファイル (無ければ None), "SourceId" (パスのハッシュの先頭), "SourceTitle",
     "Mode" -> "Edit" | "New", "CellUUID", "Digest" (今の置物の暗号文のハッシュ), "MemKey", "PL", "Origin", "Style" (元のセルのスタイル),
     "ContentSHA" (窓に置いた中身を正規化したバイト列の SHA-256。変わっていない反映を書かないため), "OpenedAt", "Message" (窓のバーの最後の結果)|>
   - 窓の平文は FE の窓にだけある (カーネルが持つのはハッシュだけ)。反映した中身は、置物と一緒にメモリの表に入れる (元のノートで見える)。
   - 書き換えるのは主リンクの評価 (Queued のボタン・Ctrl+S のフックが書いた 1 行のセルの評価・FE の通常の評価) からだけ (R1・R2)。
   - 元の置物は、編集を始めたときの暗号文のハッシュと同じときだけ替える (ほかの窓の反映・評価の置き換えを黙って上書きしない)。
     暗号化と書き込みが確かめられるまで窓は閉じない (W3)。
   - 窓のセルはセルごとに読む (NBAccess の口)。グループは 1 段に平らにする (入れ子の節は、反映すると 1 つのグループになる)。
   - 解錠の期間が時間で終わっても、窓は閉じない (タスクから FE を書き換えない)。施錠の操作 (主リンク) では閉じる。
   ------------------------------------------------------------ *)
$iNBEEditBarTag = "SourceVaultNBEncEditBar";
$iNBEEditBackground = RGBColor[1, 0.95, 0.86];
(* 試験だけが使う継ぎ目: 編集の窓に足すオプション *)
If[! ListQ[$iNBEEditWindowOptions], $iNBEEditWindowOptions = {}];
(* Ctrl+S の反映 (2026-12-09、所有者の FE の 2 回目): 保存のフック (NotebookEventActions) は、Method -> "Queued" を付けても
   先読みのリンクで走った (反映は NotMainLink で断られた。Inc0 の U3 と同じ。文書に載っている設定は PassEventsDown・PassEventsUp だけ)。
   フックの中では置物を書き換えない (主リンクだけ)。窓の末尾に、反映を呼ぶ 1 行の入力セル (タグ $iNBEReflectTriggerTag) を書いて
   評価させる。そのセルの評価は FE の通常の評価 (主リンク) なので、反映はそこで走る (claudecode の ClaudeRuntimeRunPending と同じ形)。
   反映はまず、そのセルを窓から消す (中身からも外す)。評価が始まらないときは、所有者がそのセルで Shift+Enter を押せば同じ *)
$iNBEReflectTriggerTag = "SourceVaultNBEncReflectTrigger";
$iNBEReflectTriggerBoxes = RowBox[{RowBox[{"SourceVault`SourceVaultNBEncReflect", "[",
  RowBox[{RowBox[{"EvaluationNotebook", "[", "]"}], ",", RowBox[{"\"Notify\"", "->", "True"}]}], "]"}], ";"}];
(* 試験だけが使う継ぎ目: 1 行のセルを書いたあと評価させるか (隠れた FE では、評価は試験のカーネルに来ないので False にする) *)
If[! BooleanQ[$iNBEReflectQueueEvaluate], $iNBEReflectQueueEvaluate = True];
iNBEReflectTriggerCell[] := Cell[BoxData[$iNBEReflectTriggerBoxes], "Input", CellTags -> {$iNBEReflectTriggerTag},
  ShowCellLabel -> False, CellLabelAutoDelete -> True];
iNBEReflectTriggerQ[c_Cell] := MemberQ[Flatten[Cases[c, HoldPattern[CellTags -> t_] :> t, {1}]], $iNBEReflectTriggerTag];
iNBEReflectTriggerQ[_] := False;
iNBEReflectTriggerDrop[ed_NotebookObject] := Quiet @ Check[NBAccess`NBDeleteCellsByTag[ed, $iNBEReflectTriggerTag], Null];

(* 保存のフックの本体。主リンクなら (Method が効く FE になったとき) そのまま反映、先読みのリンクなら 1 行のセルに回す *)
iNBEReflectFromSave[ed_NotebookObject] := If[iNBESealAllowedQ[], SourceVaultNBEncReflect[ed, "Notify" -> True], iNBEReflectQueue[ed]];
iNBEReflectFromSave[___] := Null;

iNBEReflectQueue[ed_NotebookObject] := Module[{r},
  r = If[! KeyExistsQ[$iNBEEdits, ed],
    iNBEFail["NotEditWindow", "この窓は、機密セルの編集の窓として覚えていません (閉じたか、カーネルを読み直しました)。中身が要るなら写してから、窓を閉じてください。"],
    Quiet @ Check[
      iNBEReflectTriggerDrop[ed];
      NBAccess`NBMoveToEnd[ed];
      NBAccess`NBWriteCell[ed, iNBEReflectTriggerCell[], After];
      If[TrueQ[$iNBEReflectQueueEvaluate], NBAccess`NBEvaluatePreviousCell[ed]];
      <|"Status" -> "Queued"|>,
      iNBEFail["QueueFailed", "反映を始められませんでした (窓に 1 行のセルを書けませんでした)。窓の上の [反映] を押してください。"]]];
  iNBEReflectLog[r];
  If[KeyExistsQ[$iNBEEdits, ed],
    $iNBEEdits[ed, "Message"] = If[AssociationQ[r],
      "Ctrl+S を受け付けました。窓の末尾の 1 行のセルを評価して反映します (始まらないときは、そのセルで Shift+Enter を押すか、上の [反映] を押してください)。",
      iNBEReflectMessage[r]];
    $SourceVaultNBEncEpoch++];
  If[FailureQ[r], iNBENotifyFailure[r]];
  r];

iNBEEditWindowsOf[key_] := Keys[Select[$iNBEEdits, #["Source"] === key &]];

iNBEConfirmAsk[kind_, text_String, yes_String, no_String] := If[iNBESeamQ[] && $iNBEConfirm =!= Automatic, TrueQ[$iNBEConfirm[kind]],
  TrueQ[Quiet @ Check[SourceVault`Private`iSVChoiceWindow[text, {yes -> True, no -> False}, WindowTitle -> "SourceVault: 機密セル"], False]]];
(* r = × で閉じた編集の窓の、反映していない中身の数 (Inc5c)。0 なら今までの文のまま *)
iNBEConfirmEdits[n_Integer, r_Integer : 0] := iNBEConfirmAsk[If[r === 0, {"EditWindows", n}, {"EditWindows", n, r}],
  StringJoin[
    If[n > 0, "このノートの機密セルの編集の窓が " <> ToString[n] <> " 個開いています。\n", ""],
    If[r > 0, "× で閉じた編集の窓の、反映していない編集が " <> ToString[r] <> " 個あります (カーネルのメモリにだけあります)。\n", ""],
    "閉じると、反映していない編集は失われます。\n\n閉じますか?"], "閉じる", "やめる"];

iNBENotifyText[msg_String] := If[iNBESeamQ[] && $iNBENotify =!= Automatic, $iNBENotify[msg],
  Quiet @ Check[MessageDialog[msg, WindowTitle -> "SourceVault: 機密セル"], Null]];
iNBEFailText[r_] := If[FailureQ[r] && AssociationQ[Quiet @ r[[2]]], ToString @ Lookup[r[[2]], "MessageTemplate", "できませんでした。"], "できませんでした。"];
(* 取消 (所有者が選んだこと) は知らせない *)
iNBENotifyFailure[r_] := If[FailureQ[r] && First[r] =!= "AtRestDeclined", iNBENotifyText[iNBEFailText[r]]];

(* 窓を閉じる (主リンクから)。記録には元のノートの身元のハッシュと理由だけ *)
iNBEEditClose[ed_NotebookObject, reason_String] := Module[{e = Lookup[$iNBEEdits, ed, None]},
  $iNBEEdits = KeyDrop[$iNBEEdits, ed];
  If[AssociationQ[e], iNBEJournal[<|"Event" -> "EditClosed", "Kind" -> "Notebook", "Notebook" -> e["SourceId"], "Reason" -> reason|>]];
  Quiet @ Check[NotebookClose[ed], Null];
  $SourceVaultNBEncEpoch++;
  True];
(* 施錠の操作から: 主リンクなら閉じる。そうでなければ (タスク・Dynamic)、閉じずに窓のバーで知らせる *)
iNBEEditCloseWindows[eds_List] := Which[
  eds === {}, 0,
  iNBESealAllowedQ[], Count[iNBEEditClose[#, "Locked"] & /@ eds, True],
  True,
    Scan[If[KeyExistsQ[$iNBEEdits, #], $iNBEEdits[#, "Message"] = "元のノートを施錠しました。この窓を閉じてください (反映はできます)。"] &, eds];
    $SourceVaultNBEncEpoch++; 0];

(* 開いているノートの、CellUUID が uuid の置物の {番号, 暗号文のハッシュ (保留の置物は None)} の一覧。読めなければ $Failed *)
iNBEFindPlaceholder[nb_NotebookObject, uuid_String] := Module[{idx = iNBENotebookTaggedIndices[nb], get},
  If[! ListQ[idx], Return[$Failed]];
  get[i_, k_String] := Quiet[NBAccess`NBCellGetTaggingRule[nb, i, {"SourceVault", "NBEnc", k}]];
  Function[i, {i, Replace[get[i, "PayloadDigest"], Except[_String] -> None]}] /@ Select[idx, get[#, "CellUUID"] === uuid &]];

(* 中身の形をそろえる: グループは 1 段に平らにし、1 つならそのセル、2 つ以上なら開いたグループ *)
iNBEEditFlat[c_Cell] := If[MatchQ[First[c, None], _CellGroupData], Join @@ (iNBEEditFlat /@ Cases[First[First[c]], _Cell]), {c}];
iNBEEditFlat[_] := {};
iNBEEditJoin[cs_List] := If[Length[cs] === 1, First[cs], Cell[CellGroupData[cs, Open]]];
iNBEContentSHA[c_Cell] := With[{b = iNBECanonicalBytes[iNBEEditJoin[iNBEEditFlat[c]]]}, If[ByteArrayQ[b], iNBESha256Hex[b], None]];
iNBEContentSHA[_] := None;

iNBEEmptyCellQ[c_Cell] := MatchQ[First[c, ""], "" | BoxData["" | {} | RowBox[{}]] | TextData["" | {}]];
(* 反映に入れるセル: Ctrl+S の 1 行のセル・置物・保留の置物を外す。評価の出力も外す (元のセルが出力のスタイルのときは残す)。空のセルも外す *)
iNBEEditKeep[cells_List, origStyle_] := Select[cells, Function[c,
  ! iNBEReflectTriggerQ[c] && ! SourceVaultNBEncPlaceholderQ[c] && ! SourceVaultNBEncPendingQ[c] && ! iNBEContainsPlaceholderQ[c] && ! iNBEEmptyCellQ[c] &&
  (MemberQ[$iNBEGeneratedStyles, origStyle] || ! MemberQ[$iNBEGeneratedStyles, iNBECellStyle[c]])]];

(* 窓のセル (NBAccess の口で 1 つずつ)。読めなければ $Failed *)
iNBEEditReadCells[ed_NotebookObject] := Module[{n, cs},
  n = Quiet @ Check[NBAccess`NBInvalidateCellsCache[ed]; NBAccess`NBCellCount[ed], $Failed];
  If[! IntegerQ[n], Return[$Failed]];
  cs = Quiet @ Check[Table[NBAccess`NBCellRead[ed, i], {i, n}], $Failed];
  If[ListQ[cs] && AllTrue[cs, MatchQ[#, _Cell] &], cs, $Failed]];

iNBEEditBarCell[] := Cell[BoxData[DynamicBox[
    ToBoxes[If[Length[DownValues[SourceVault`SourceVaultNBEncBarDisplay]] > 0, SourceVault`SourceVaultNBEncBarDisplay[EvaluationNotebook[]],
      "機密セルの編集の窓です (この窓は保存されません。SourceVault を読み込むと反映できます)"], StandardForm],
    TrackedSymbols :> {SourceVault`$SourceVaultNBEncEpoch}]],
  "DockedCell", CellTags -> $iNBEEditBarTag, CellFrameMargins -> {{8, 12}, {4, 4}}, Background -> $iNBEEditBackground];

(* 窓を作る。スタイルシートは元のノートと同じ。保存の操作 (Ctrl+S・名前を付けて保存) は反映に読み替える *)
iNBEEditCreate[src_NotebookObject, cells_List] := Module[{sd = Quiet @ Check[CurrentValue[src, StyleDefinitions], $Failed], opts},
  opts = Join[$iNBEEditWindowOptions, {
    WindowTitle -> "機密セルの編集 (このノートは保存されません) — " <> iNBENotebookTitle[src],
    (* ClosingSaveDialog は System の記号ではなく FrontEnd` の記号。文脈を付けずに書くと、この私的な文脈の記号になり、FE は知らない
       オプションとして黙って無視する (2026-12-09 に隠れた FE で確かめた: CurrentValue が False にならない) *)
    (* Saveable -> False は付けない。所有者の FE (12-09) で、Saveable -> False の窓では Ctrl+S が何も起こさず、保存のフックにも
       届かなかった (メニューの保存が効かない形になると見ている)。隠れた FE は保存のトークンを直接送るので、この違いが出なかった
       (V9: Saveable -> False は保存を止めない)。保存を止めるのはフック (PassEventsDown -> False、V5・V14) と、ファイルを持たないこと *)
    FrontEnd`ClosingSaveDialog -> False},
    If[sd === $Failed || sd === Inherited, {}, {StyleDefinitions -> sd}],
    {DockedCells -> {iNBEEditBarCell[]},
     TaggingRules -> <|"SourceVault" -> <|"CloudPublishable" -> False|>|>,
     (* フックは先読みのリンクで走る (Method -> "Queued" は効かなかった)。本体は 1 行のセルに回す (iNBEReflectFromSave) *)
     NotebookEventActions -> {
       {"MenuCommand", "Save"} :> SourceVault`NBEncPrivate`iNBEReflectFromSave[EvaluationNotebook[]],
       {"MenuCommand", "SaveRename"} :> SourceVault`NBEncPrivate`iNBEReflectFromSave[EvaluationNotebook[]],
       (* Inc5c: × で閉じるとき、反映していない中身をカーネルのメモリに拾う。閉じる動きは止まらない (U2。PassEventsDown -> False でも閉じる)。
          カーネルの NotebookClose (反映して閉じる・破棄・施錠) では発火しない (V7) *)
       "WindowClose" :> SourceVault`NBEncPrivate`iNBEEditClosing[EvaluationNotebook[]],
       PassEventsDown -> False}}];
  Quiet @ Check[CreateDocument[cells, Sequence @@ opts], $Failed]];

iNBEEditEntry[src_NotebookObject, mode_String, rest_Association] := Join[<|"Source" -> src,
  "SourcePath" -> With[{f = Quiet @ Check[NotebookFileName[src], $Failed]}, If[StringQ[f], f, None]],
  "SourceId" -> iNBENotebookId[src], "SourceTitle" -> iNBENotebookTitle[src], "Mode" -> mode, "OpenedAt" -> iNBENowAbs[], "Message" -> None|>, rest];

(* 元のノート: 開いていればそれ。閉じていれば、同じファイルを開き直したノート (編集の窓でないもの)。どちらも無ければ None *)
iNBEEditSource[ed_NotebookObject] := Module[{e = $iNBEEdits[ed], hit},
  If[iNBENotebookOpenQ[e["Source"]], Return[e["Source"]]];
  If[! StringQ[e["SourcePath"]], Return[None]];
  hit = Select[Replace[Quiet @ Check[Notebooks[], {}], Except[_List] -> {}],
    ! KeyExistsQ[$iNBEEdits, #] && Quiet[Check[NotebookFileName[#], $Failed]] === e["SourcePath"] &, 1];
  If[hit === {}, None, $iNBEEdits[ed, "Source"] = First[hit]; First[hit]]];

(* ---- 編集の窓を開く ---- *)
Options[SourceVaultNBEncEdit] = {"Notify" -> False};
SourceVaultNBEncEdit[nb_NotebookObject, uuid_String, hint_String, OptionsPattern[]] := With[{r = iNBEEditOpen[nb, uuid, hint]},
  If[TrueQ[OptionValue["Notify"]], iNBENotifyFailure[r]]; r];
SourceVaultNBEncEdit[___] := iNBEFail["BadArguments", "SourceVaultNBEncEdit[nb, uuid, hint] の形で渡してください (解錠した置物の [編集] が呼びます)。"];

iNBEEditOpen[nb_NotebookObject, uuid_String, hint_String] := Module[{k, e, rows, ed, content},
  If[KeyExistsQ[$iNBEEdits, nb], Return[iNBEFail["InEditWindow", "編集の窓の中の置物は編集しません。"]]];
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "編集の窓は、置物の [編集] ボタンか FE の通常の評価からだけ開きます。"]]];
  If[! iNBEHintQ[hint] || StringStartsQ[hint, "Pending:"],
    Return[iNBEFail["NotEditable", "保存されていない機密セル (暗号化できなかった出力) は編集しません。入力セルをもう一度評価してください。"]]];
  iNBESweep[True];
  k = iNBEMemKey[uuid, hint];
  If[! iNBEMemLiveQ[k] || $iNBEMem[k]["Kind"] =!= "Decoded",
    Return[iNBEFail["Locked", "このセルは施錠中です。バーの [開く] で開いてから、[編集] を押してください。"]]];
  If[AnyTrue[Values[$iNBEEdits], #["Source"] === nb && #["CellUUID"] === uuid &],
    Return[iNBEFail["AlreadyEditing", "このセルの編集の窓は、もう開いています。"]]];
  rows = iNBEFindPlaceholder[nb, uuid];
  If[! ListQ[rows], Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  If[Length[rows] > 1,
    Return[iNBEFail["DuplicateUUID", "同じ CellUUID の置物が、このノートに 2 つ以上あります (セルを写したもの)。どちらを替えるか決まらないので、開きません。"]]];
  If[rows === {} || iNBEHintOfDigest[rows[[1, 2]]] =!= hint,
    Return[iNBEFail["CellNotFound", "その置物が、このノートに見つかりません (消されたか、替わりました)。"]]];
  e = $iNBEMem[k];
  content = e["Cell"];
  ed = iNBEEditCreate[nb, {content}];
  If[Head[ed] =!= NotebookObject, Return[iNBEFail["WindowFailed", "編集の窓を開けませんでした。"]]];
  $iNBEEdits[ed] = iNBEEditEntry[nb, "Edit", <|"CellUUID" -> uuid, "Digest" -> rows[[1, 2]], "MemKey" -> k,
    "PL" -> Lookup[e, "PL", 1.0], "Origin" -> Lookup[e, "Origin", None], "Style" -> iNBECellStyle[content], "ContentSHA" -> iNBEContentSHA[content]|>];
  iNBETouch[nb];
  iNBEJournal[<|"Event" -> "EditOpened", "Kind" -> "Notebook", "Notebook" -> $iNBEEdits[ed]["SourceId"], "Mode" -> "Edit"|>];
  $SourceVaultNBEncEpoch++;
  <|"Status" -> "Opened", "EditNotebook" -> ed, "CellUUID" -> uuid|>];

(* ---- 新しい機密セル ---- *)
Options[SourceVaultNBEncNewCell] = {"PrivacyLevel" -> 1.0, "Style" -> "Text", "Notify" -> False};
SourceVaultNBEncNewCell[nb_NotebookObject, OptionsPattern[]] := With[{r = iNBENewCellOpen[nb, OptionValue["PrivacyLevel"], OptionValue["Style"]]},
  If[TrueQ[OptionValue["Notify"]], iNBENotifyFailure[r]]; r];
SourceVaultNBEncNewCell[___] := iNBEFail["BadArguments", "SourceVaultNBEncNewCell[nb] の形で、開いているノートブックを渡してください。"];

iNBENewCellOpen[nb_NotebookObject, pl_, style_] := Module[{ed},
  If[KeyExistsQ[$iNBEEdits, nb], Return[iNBEFail["InEditWindow", "編集の窓の中では、新しい機密セルを作りません。元のノートのバーから作ってください。"]]];
  If[! (NumericQ[pl] && 0.95 <= pl <= 1),
    Return[iNBEFail["NotTier1", "\"PrivacyLevel\" に 0.95〜1 の数を渡してください (暗号化する機密セルは段 1 だけです)。"]]];
  If[! StringQ[style] || MemberQ[iNBEHeadingStyles[], style] || MemberQ[$iNBEGeneratedStyles, style],
    Return[iNBEFail["BadArguments", "\"Style\" には本文か入力のスタイル (\"Text\"・\"Input\" など) を渡してください。見出しと出力のスタイルは使いません。"]]];
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "編集の窓は、バーのボタンか FE の通常の評価からだけ開きます。"]]];
  If[! TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ[$iNBEGroup], False]],
    Return[iNBEFail["AtRestNotReady", "鍵の組 nbcell の準備ができていないので、機密セルを作れません (暗号化できないため)。鍵の組の手順 (文書 16 の 11 章) を済ませてください。"]]];
  ed = iNBEEditCreate[nb, {Cell["", style]}];
  If[Head[ed] =!= NotebookObject, Return[iNBEFail["WindowFailed", "編集の窓を開けませんでした。"]]];
  $iNBEEdits[ed] = iNBEEditEntry[nb, "New", <|"CellUUID" -> None, "Digest" -> None, "MemKey" -> None, "PL" -> N[pl], "Origin" -> "Declared",
    "Style" -> style, "ContentSHA" -> None|>];
  iNBEJournal[<|"Event" -> "EditOpened", "Kind" -> "Notebook", "Notebook" -> $iNBEEdits[ed]["SourceId"], "Mode" -> "New"|>];
  $SourceVaultNBEncEpoch++;
  <|"Status" -> "Opened", "EditNotebook" -> ed|>];

(* ---- 反映 ---- *)
Options[SourceVaultNBEncReflect] = {"Close" -> False, "Notify" -> False};
SourceVaultNBEncReflect[ed_NotebookObject, OptionsPattern[]] := Module[{r = iNBEReflect[ed, TrueQ[OptionValue["Close"]]]},
  iNBEReflectLog[r];
  If[KeyExistsQ[$iNBEEdits, ed], $iNBEEdits[ed, "Message"] = iNBEReflectMessage[r]; $SourceVaultNBEncEpoch++];
  If[TrueQ[OptionValue["Notify"]], iNBENotifyFailure[r]];
  r];
SourceVaultNBEncReflect[___] := With[{f = iNBEFail["BadArguments", "SourceVaultNBEncReflect[editNb] の形で、編集の窓を渡してください。"]},
  iNBEReflectLog[f]; f];

iNBEReflectLog[r_] := ($iNBEReflectCalls = Take[Append[$iNBEReflectCalls,
    <|"At" -> iNBENowAbs[], "MainLink" -> TrueQ[iNBESealAllowedQ[]],
      "Status" -> Which[AssociationQ[r], ToString[Lookup[r, "Status", "?"]], FailureQ[r], ToString[First[r]], True, "?"]|>],
  -Min[20, Length[$iNBEReflectCalls] + 1]]);

iNBEReflectMessage[r_] := Which[
  AssociationQ[r] && r["Status"] === "Reflected",
    iNBEClockText[iNBENowAbs[]] <> " に反映しました" <>
      If[TrueQ[Lookup[r, "ClosedFile", False]], " (閉じたファイルに書きました)。", "。元のノートを保存すると、ファイルに入ります。"],
  AssociationQ[r] && r["Status"] === "Unchanged", iNBEClockText[iNBENowAbs[]] <> " 変わっていないので、書きませんでした。",
  FailureQ[r], "反映できませんでした: " <> iNBEFailText[r],
  True, None];

iNBEEncodeFail[enc_] := If[FailureQ[enc], enc, iNBEFail["EncodeFailed", "暗号化できませんでした。この窓は閉じません。"]];

iNBEReflect[ed_NotebookObject, close_] := Module[{e = Lookup[$iNBEEdits, ed, None], cells, content, sha, src, r},
  If[! AssociationQ[e],
    Return[iNBEFail["NotEditWindow", "この窓は、機密セルの編集の窓として覚えていません (閉じたか、カーネルを読み直しました)。中身が要るなら写してから、窓を閉じてください。"]]];
  If[! iNBESealAllowedQ[],
    Return[iNBEFail["NotMainLink", "反映は、窓の上の [反映] ボタンか、窓での保存 (Ctrl+S) からだけ行います (Dynamic・タスクからは書き換えません)。"]]];
  (* Ctrl+S が書いた 1 行のセル (いま評価しているセルのこともある) を先に消す。消せなくても中身からは外す (iNBEEditKeep) *)
  iNBEReflectTriggerDrop[ed];
  cells = iNBEEditReadCells[ed];
  If[cells === $Failed, Return[iNBEFail["WindowUnreadable", "編集の窓のセルを読めませんでした。"]]];
  cells = iNBEEditKeep[cells, e["Style"]];
  If[cells === {}, Return[iNBEFail["Empty", If[e["Mode"] === "Edit",
    "窓に中身がありません。反映しませんでした。元のセルを消すときは [元のセルを削除] を押してください。",
    "窓に中身がありません。書いてから反映してください。"]]]];
  content = iNBEEditJoin[cells];
  sha = iNBEContentSHA[content];
  If[e["Mode"] === "Edit" && StringQ[sha] && sha === e["ContentSHA"],
    If[TrueQ[close], iNBEEditClose[ed, "Unchanged"]];
    Return[<|"Status" -> "Unchanged", "Mode" -> "Edit", "Closed" -> TrueQ[close]|>]];
  src = iNBEEditSource[ed];
  r = Which[
    e["Mode"] === "New" && src === None,
      iNBEFail["SourceClosed", "元のノートが閉じています。新しい機密セルは、元のノートを開いてから反映してください (カーソルの位置に入ります。この窓は閉じません)。"],
    e["Mode"] === "New", iNBEReflectNew[ed, e, src, content, sha],
    src === None, iNBEReflectClosedFile[ed, e, content, sha],
    True, iNBEReflectOpen[ed, e, src, content, sha]];
  If[AssociationQ[r] && r["Status"] === "Reflected" && TrueQ[close], iNBEEditClose[ed, "Reflected"]; r = Append[r, "Closed" -> True]];
  r];

(* 開いている元のノートの置物を替える *)
iNBEReflectOpen[ed_, e_Association, src_NotebookObject, content_Cell, sha_] := Module[{rows, idx, dig, old, enc, w},
  rows = iNBEFindPlaceholder[src, e["CellUUID"]];
  If[! ListQ[rows], Return[iNBEFail["NotebookUnreadable", "元のノートのセルを読めませんでした (閉じられたか、FE が応えません)。この窓は閉じません。"]]];
  If[Length[rows] =!= 1, Return[If[rows === {},
    iNBEFail["CellNotFound", "元の置物が、元のノートに見つかりません (消されたか、替わりました)。この窓は閉じません。"],
    iNBEFail["DuplicateUUID", "同じ CellUUID の置物が、元のノートに 2 つ以上あります (セルを写したもの)。どちらを替えるか決まらないので、反映しませんでした。"]]]];
  {idx, dig} = First[rows];
  If[dig =!= e["Digest"],
    Return[iNBEFail["ChangedCell", "元の置物が、編集を始めたときと違います (ほかの窓で反映したか、書き換えられました)。反映しませんでした。この窓は閉じません。"]]];
  old = Quiet @ Check[NBAccess`NBCellRead[src, idx], $Failed];
  If[! SourceVaultNBEncPlaceholderQ[old], Return[iNBEFail["CellNotFound", "元の置物を読めませんでした。この窓は閉じません。"]]];
  enc = SourceVaultNBEncEncodeCell[content, "Replacing" -> old];
  If[! (AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded"), Return[iNBEEncodeFail[enc]]];
  (* 書いたあとのメッセージで失敗にしない (Check で包まない)。口の中で確かめる *)
  w = Quiet[NBAccess`NBCellReplaceEncrypted[src, idx, enc["Cell"], e["Digest"]]];
  If[! (AssociationQ[w] && Lookup[w, "Status", ""] === "Written"),
    Return[If[FailureQ[w], w, iNBEFail["WriteFailed", "置物を書けませんでした。この窓は閉じません。"]]]];
  iNBEEditCommit[ed, e, src, enc, content, sha]];

(* 新しい機密セル: 元のノートのカーソルの位置に挿す *)
iNBEReflectNew[ed_, e_Association, src_NotebookObject, content_Cell, sha_] := Module[{enc, w},
  enc = SourceVaultNBEncEncodeCell[content, "PrivacyLevel" -> e["PL"], "PLOrigin" -> "Declared"];
  If[! (AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded"), Return[iNBEEncodeFail[enc]]];
  w = Quiet[NBAccess`NBCellInsertEncrypted[src, enc["Cell"]]];
  If[! (AssociationQ[w] && Lookup[w, "Status", ""] === "Written"),
    Return[If[FailureQ[w], w, iNBEFail["WriteFailed", "置物を挿せませんでした。この窓は閉じません。"]]]];
  iNBEEditCommit[ed, e, src, enc, content, sha]];

(* 書けたあと: 中身を新しい置物の項目でメモリの表に入れ (期間が無ければ "Edit" で作る)、古い項目からこのノートを外す。索引の断片を書く *)
iNBEEditCommit[ed_, e_Association, src_NotebookObject, enc_Association, content_Cell, sha_] := Module[{st, newK, oldK = e["MemKey"], old, shard, bar},
  st = iNBESessionEnsure[src, "Edit", Null];
  If[st === "Opened",
    iNBEJournal[<|"Event" -> "Opened", "Kind" -> "Notebook", "Method" -> "Edit", "Notebook" -> $iNBESessions[src]["Id"], "Cells" -> 1|>]];
  newK = iNBEMemPut[src, enc["Cell"], content];
  If[StringQ[oldK] && oldK =!= newK,
    old = Lookup[$iNBEMem, oldK, None];
    If[AssociationQ[old],
      If[DeleteCases[old["Notebooks"], src] === {}, $iNBEMem = KeyDrop[$iNBEMem, oldK],
        $iNBEMem[oldK] = Append[old, "Notebooks" -> DeleteCases[old["Notebooks"], src]]]]];
  shard = iNBEWriteShard[content, enc["Cell"]];
  $iNBEEdits[ed] = Join[e, <|"Source" -> src, "Mode" -> "Edit", "CellUUID" -> enc["CellUUID"], "Digest" -> enc["PayloadDigest"],
    "MemKey" -> newK, "ContentSHA" -> sha|>];
  iNBEJournal[<|"Event" -> "Reflected", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[src], "Mode" -> e["Mode"], "Index" -> shard|>];
  $SourceVaultNBEncEpoch++;
  iNBEArmSweep[];
  bar = iNBEBarRefresh[src];
  <|"Status" -> "Reflected", "Mode" -> e["Mode"], "CellUUID" -> enc["CellUUID"], "Index" -> shard, "Bar" -> bar|>];

(* 元のノートがどこにも開いていない: 閉じたファイルの置物を替える (5.9 節。書き換えは NBAccess`NBFileMapCells だけ)。
   読んだときのファイルのハッシュと、置物の CellUUID・暗号文のハッシュが同じときだけ書き、書いたあとに鍵なしで確かめる *)
iNBEReflectCellFn[uuid_String, digest_String, ph_Cell] := Function[c,
  If[Lookup[iNBERaw[c], "CellUUID", None] =!= uuid || Lookup[iNBERaw[c], "PayloadDigest", None] =!= digest,
    iNBEFail["ChangedCell", "置物が、読んだときと違います。ファイルは変えていません。"], ph]];
iNBEReflectClosedFile[ed_, e_Association, content_Cell, sha_] := Module[{p = e["SourcePath"], scan, rows, row, enc, m, fc, got, shard},
  If[! StringQ[p] || ! FileExistsQ[p],
    Return[iNBEFail["SourceClosed", "元のノートが閉じていて、ファイルもありません (保存していないノートでした)。反映できません。この窓は閉じません。"]]];
  (* 置物の行と、そのファイルのハッシュ (版の数は大きく渡して、どの置物にも鍵なしの軽い写し "Light" を付けさせる) *)
  scan = iNBERekeyScan[p, 2^30, True];
  If[! AssociationQ[scan], Return[iNBEFail["FileUnreadable", "元のノートのファイルを読めませんでした (" <> ToString[scan] <> ")。この窓は閉じません。"]]];
  rows = Select[scan["Rows"], #["CellUUID"] === e["CellUUID"] &];
  If[Length[rows] =!= 1, Return[If[rows === {},
    iNBEFail["CellNotFound", "元の置物が、元のノートのファイルに見つかりません。この窓は閉じません。"],
    iNBEFail["DuplicateUUID", "同じ CellUUID の置物が、元のノートのファイルに 2 つ以上あります。反映しませんでした。"]]]];
  row = First[rows];
  If[row["PayloadDigest"] =!= e["Digest"] || ! KeyExistsQ[row, "Light"],
    Return[iNBEFail["ChangedCell", "元の置物が、編集を始めたときと違います。反映しませんでした。この窓は閉じません。"]]];
  enc = SourceVaultNBEncEncodeCell[content, "Replacing" -> row["Light"]];
  If[! (AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded"), Return[iNBEEncodeFail[enc]]];
  m = NBAccess`NBFileMapCells[p, <|row["CellPath"] -> iNBEReflectCellFn[e["CellUUID"], e["Digest"], enc["Cell"]]|>,
    "ExpectedSHA256" -> scan["SHA256"], "DryRun" -> False,
    (* :PolicyWaiver: ACC-ELEVATED 編集の窓の反映は段 1 の置物 (PL 0.95 以上) を替えるので書き手の権限 1.0 が要る。定数で、呼び出し側からは上げられない。書くのは所有者が窓に書いた中身の暗号文だけで、読んだときのファイルのハッシュと置物の CellUUID・暗号文のハッシュが同じときだけ書き、書いた後に鍵なしで確かめる *)
    "AccessSpec" -> <|"AccessLevel" -> 1.0|>];
  If[! AssociationQ[m] || m["Status"] =!= "OK",
    Return[iNBEFail["WriteFailed", "閉じたファイルに書けませんでした (" <> If[AssociationQ[m], ToString[Lookup[m, "Reason", "MapFailed"]], "MapFailed"] <> ")。この窓は閉じません。"]]];
  fc = SourceVaultNBEncFileCells[p, "IncludeCells" -> True];
  got = If[AssociationQ[fc] && fc["Status"] === "OK", Select[fc["Cells"], #CellUUID === e["CellUUID"] &], {}];
  If[Length[got] =!= 1 || got[[1, "PayloadDigest"]] =!= enc["PayloadDigest"] ||
      Lookup[SourceVaultNBEncVerifyCell[got[[1, "Cell"]]], "Status", None] =!= "Verified",
    Return[iNBEFail["VerifyFailed", "閉じたファイルに書いたあとの確かめに通りませんでした。この窓は閉じません (中身は窓にあります)。"]]];
  shard = iNBEWriteShard[content, enc["Cell"]];
  If[Length[DownValues[SourceVault`SourceVaultNBIndexNoteNotebook]] > 0, Quiet @ Check[SourceVault`SourceVaultNBIndexNoteNotebook[p], Null]];
  $iNBEEdits[ed] = Join[e, <|"Mode" -> "Edit", "Digest" -> enc["PayloadDigest"], "MemKey" -> None, "ContentSHA" -> sha|>];
  iNBEJournal[<|"Event" -> "Reflected", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[p], "Mode" -> "ClosedFile", "Index" -> shard|>];
  $SourceVaultNBEncEpoch++;
  <|"Status" -> "Reflected", "Mode" -> "Edit", "CellUUID" -> e["CellUUID"], "ClosedFile" -> True, "Index" -> shard|>];

(* ---- 破棄 ---- *)
iNBEEditChangedQ[ed_NotebookObject, e_Association] := With[{cs = iNBEEditReadCells[ed]},
  If[cs === $Failed, True,
    With[{k = iNBEEditKeep[cs, e["Style"]]},
      If[k === {}, e["Mode"] === "Edit", iNBEContentSHA[iNBEEditJoin[k]] =!= e["ContentSHA"]]]]];

Options[SourceVaultNBEncDiscard] = {"Confirm" -> False};
SourceVaultNBEncDiscard[ed_NotebookObject, OptionsPattern[]] := Module[{e = Lookup[$iNBEEdits, ed, None]},
  If[! AssociationQ[e], Return[iNBEFail["NotEditWindow", "この窓は、機密セルの編集の窓として覚えていません (閉じたか、カーネルを読み直しました)。"]]];
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "破棄は、窓の上の [破棄] ボタンか FE の通常の評価からだけ行います。"]]];
  If[TrueQ[OptionValue["Confirm"]] && iNBEEditChangedQ[ed, e] &&
      ! iNBEConfirmAsk["Discard", "反映していない変更があります。\n破棄すると、その変更は失われます (元のセルは変わりません)。\n\n破棄しますか?", "破棄する", "やめる"],
    Return[<|"Status" -> "Kept"|>]];
  iNBEEditClose[ed, "Discarded"];
  <|"Status" -> "Discarded"|>];

(* ---- × で閉じた窓 (Inc5c、2026-12-11。文書 16 の 11.33 節) ----
   × は「破棄」と同じだった (11.25.2 節: "WindowClose" のフックは閉じる動きを止められない)。反映していない編集は尋ねずに失われていた。
   フックは止められないが、閉じる前に窓を読めれば中身は拾える。拾った中身はカーネルのメモリにだけ置き ($iNBEEditRescued)、
   元のノートのバーに「× で閉じた編集の窓の、反映していない編集」と [開き直す]・[捨てる] を出す。開き直すと同じ記録の編集の窓に戻り、
   反映は今までの道 (元の置物の暗号文のハッシュが同じときだけ替える) を通る。
   - フックは先読みのリンクで走る (Ctrl+S のフックと同じ、11.25.8 節)。ここでは窓を出さず、ノートブックに書かない。記録には中身を書かない。
   - フックが届かない (カーネルが応えない)・届いたときに窓がもう読めない、なら今までどおり失われる (結果 "Unreadable")。
   - 残すのは閉じてから $iNBEEditRescueSeconds 秒 (30 分)。施錠 (主リンク) でも消える。画面ロック・スリープでは消さない
     (開いている編集の窓も閉じないのと同じ。11.25.2 節)。開き直すときにセキュリティキーは尋ねない (中身は窓に書いてあったもの)。
   - 変わっていない (編集の窓) ・空の窓は拾わない *)
iNBEEditClosing[ed_NotebookObject] := Module[{e = Lookup[$iNBEEdits, ed, None], cs, k = None, st, id = None},
  If[! AssociationQ[e], iNBEEditCloseLog["NotEditWindow", None]; Return[Null]];
  $iNBEEdits = KeyDrop[$iNBEEdits, ed];
  (* 閉じた窓のセルの数は 0 と読まれ、空と見分けられない (NBAccess`NBCellCount)。先に開いているかを見る *)
  cs = If[iNBENotebookOpenQ[ed], iNBEEditReadCells[ed], $Failed];
  If[cs =!= $Failed, k = iNBEEditKeep[cs, e["Style"]]];
  st = Which[
    cs === $Failed, "Unreadable",
    k === {}, "Empty",
    e["Mode"] === "Edit" && iNBEContentSHA[iNBEEditJoin[k]] === e["ContentSHA"], "Unchanged",
    True, "Rescued"];
  If[st === "Rescued",
    id = ++$iNBEEditRescueSeq;
    $iNBEEditRescued[id] = Join[KeyDrop[e, "Message"], <|"Cells" -> k, "ClosedAt" -> iNBENowAbs[]|>]];
  iNBEJournal[<|"Event" -> "EditClosed", "Kind" -> "Notebook", "Notebook" -> e["SourceId"], "Reason" -> "Window", "Result" -> st|>];
  iNBEEditCloseLog[st, If[ListQ[k], Length[k], None]];
  $SourceVaultNBEncEpoch++;
  If[id =!= None, Quiet @ Check[iNBEArmSweep[], Null]];
  Null];
iNBEEditClosing[___] := Null;

iNBEEditCloseLog[st_String, n_] := ($iNBEEditCloseCalls = Take[Append[$iNBEEditCloseCalls,
    <|"At" -> iNBENowAbs[], "MainLink" -> TrueQ[iNBESealAllowedQ[]], "Preemptive" -> TrueQ[Quiet[MathLink`IsPreemptive[]]], "Result" -> st, "Cells" -> n|>],
  -Min[20, Length[$iNBEEditCloseCalls] + 1]]);

iNBERescuedOf[key_] := Keys[Select[$iNBEEditRescued, #["Source"] === key &]];
(* バーの表示から: 時刻だけで見る (FE を読まない) *)
iNBERescuedShown[key_] := With[{now = iNBENowAbs[]},
  Values[Select[$iNBEEditRescued, #["Source"] === key && now - #["ClosedAt"] <= $iNBEEditRescueSeconds &]]];

(* 消す。記録には元のノートの身元のハッシュと理由だけ *)
iNBERescueDrop[ids_List, reason_String] := Module[{rs = KeyTake[$iNBEEditRescued, ids]},
  If[Length[rs] === 0, Return[0]];
  $iNBEEditRescued = KeyDrop[$iNBEEditRescued, ids];
  Scan[iNBEJournal[<|"Event" -> "EditRescueDropped", "Kind" -> "Notebook", "Notebook" -> #["SourceId"], "Reason" -> reason|>] &, Values[rs]];
  $SourceVaultNBEncEpoch++;
  iNBEDisarmSweep[];
  Length[rs]];

(* 掃除から: 時間の過ぎたものを消す。主リンク (probeQ) なら、元のノートが閉じていて同じファイルのノートが開いていれば、そちらへつなぎ替える *)
iNBERescueSweep[now_, probeQ_, open_] := Module[{lst = open, gone},
  gone = Keys[Select[$iNBEEditRescued, now - #["ClosedAt"] > $iNBEEditRescueSeconds &]];
  If[gone =!= {}, iNBERescueDrop[gone, "Expired"]];
  If[probeQ && AnyTrue[Values[$iNBEEditRescued], StringQ[#["SourcePath"]] &],
    If[! ListQ[lst], lst = Quiet @ Check[Notebooks[], $Failed]];
    If[ListQ[lst],
      KeyValueMap[Function[{id, r},
        If[! MemberQ[lst, r["Source"]] && StringQ[r["SourcePath"]],
          With[{hit = Select[lst, ! KeyExistsQ[$iNBEEdits, #] && Quiet[Check[NotebookFileName[#], $Failed]] === r["SourcePath"] &, 1]},
            If[hit =!= {}, $iNBEEditRescued[id, "Source"] = First[hit]; $SourceVaultNBEncEpoch++]]]], $iNBEEditRescued]]]];

(* [開き直す] (バーのボタン、主リンク): そのノートの拾った中身を、1 つずつ編集の窓に戻す *)
iNBERescueOpen[nb_NotebookObject, notify_ : False] := With[{r = iNBERescueOpenCore[nb]},
  If[TrueQ[notify], iNBENotifyFailure[r]]; r];
iNBERescueOpen[___] := iNBEFail["BadArguments", "開いているノートブックを渡してください (元のノートのバーの [開き直す] が呼びます)。"];
iNBERescueOpenCore[nb_NotebookObject] := Module[{ids, opened = {}, failed = 0},
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "開き直しは、バーの [開き直す] ボタンか FE の通常の評価からだけ行います。"]]];
  iNBESweep[True];
  ids = iNBERescuedOf[nb];
  If[ids === {}, Return[iNBEFail["NoRescued", "開き直す編集はありません (× で閉じてから 30 分を過ぎたか、施錠で消えました)。"]]];
  Scan[Function[id, Module[{r = $iNBEEditRescued[id], ed},
    ed = iNBEEditCreate[nb, r["Cells"]];
    If[Head[ed] === NotebookObject,
      $iNBEEditRescued = KeyDrop[$iNBEEditRescued, id];
      $iNBEEdits[ed] = Join[KeyDrop[r, {"Cells", "ClosedAt"}], <|"Source" -> nb,
        "Message" -> iNBEClockText[r["ClosedAt"]] <> " に × で閉じた窓の編集を開き直しました。まだ反映していません。"|>];
      iNBEJournal[<|"Event" -> "EditRestored", "Kind" -> "Notebook", "Notebook" -> r["SourceId"], "Mode" -> r["Mode"]|>];
      AppendTo[opened, ed],
      failed++]]], ids];
  $SourceVaultNBEncEpoch++;
  iNBEDisarmSweep[];
  If[opened === {}, iNBEFail["WindowFailed", "編集の窓を開けませんでした。拾った中身は残っています。"],
    <|"Status" -> "Reopened", "EditNotebooks" -> opened, "Failed" -> failed|>]];

(* [捨てる] (バーのボタン、主リンク): 尋ねてから消す *)
iNBERescueDiscard[nb_NotebookObject, confirm_ : False] := Module[{ids},
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "捨てるのは、バーの [捨てる] ボタンか FE の通常の評価からだけ行います。"]]];
  ids = iNBERescuedOf[nb];
  If[ids === {}, Return[<|"Status" -> "NoRescued"|>]];
  If[TrueQ[confirm] && ! iNBEConfirmAsk[{"RescueDiscard", Length[ids]},
      "× で閉じた編集の窓の、反映していない編集 " <> ToString[Length[ids]] <> " 個を捨てます。\n元のセルは変わりません。\n\n捨てますか?", "捨てる", "やめる"],
    Return[<|"Status" -> "Kept", "Rescued" -> Length[ids]|>]];
  <|"Status" -> "Discarded", "Count" -> iNBERescueDrop[ids, "Owner"]|>];
iNBERescueDiscard[___] := iNBEFail["BadArguments", "開いているノートブックを渡してください (元のノートのバーの [捨てる] が呼びます)。"];
SourceVaultNBEncDiscard[___] := iNBEFail["BadArguments", "SourceVaultNBEncDiscard[editNb] の形で、編集の窓を渡してください。"];

(* ---- 元のセルを削除 (5.10 節) ---- *)
Options[SourceVaultNBEncDeleteCell] = {"Confirm" -> True, "Notify" -> False};
SourceVaultNBEncDeleteCell[ed_NotebookObject, OptionsPattern[]] := With[{r = iNBEDeleteCell[ed, TrueQ[OptionValue["Confirm"]]]},
  If[FailureQ[r] && KeyExistsQ[$iNBEEdits, ed], $iNBEEdits[ed, "Message"] = "削除できませんでした: " <> iNBEFailText[r]; $SourceVaultNBEncEpoch++];
  If[TrueQ[OptionValue["Notify"]], iNBENotifyFailure[r]];
  r];
(* 2026-12-12 (11.40 節): 置物の [削除]。中身を開かずに消す (施錠中でも。復号しない・キーは要らない) *)
SourceVaultNBEncDeleteCell[nb_NotebookObject, uuid_String, hint_String, OptionsPattern[]] := With[{r = iNBEDeletePlaced[nb, uuid, hint, TrueQ[OptionValue["Confirm"]]]},
  If[TrueQ[OptionValue["Notify"]], iNBENotifyFailure[r]];
  r];
SourceVaultNBEncDeleteCell[___] := iNBEFail["BadArguments", "SourceVaultNBEncDeleteCell[editNb] (編集の窓) か SourceVaultNBEncDeleteCell[nb, uuid, 手がかり] (置物の [削除]) の形で渡してください。"];

iNBEDeleteCell[ed_NotebookObject, confirm_] := Module[{e = Lookup[$iNBEEdits, ed, None], src, rows, idx, dig, d, old},
  If[! AssociationQ[e], Return[iNBEFail["NotEditWindow", "この窓は、機密セルの編集の窓として覚えていません (閉じたか、カーネルを読み直しました)。"]]];
  If[e["Mode"] =!= "Edit", Return[iNBEFail["NothingToDelete", "まだ反映していない新しい機密セルです。やめるときは [破棄] を押してください。"]]];
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "削除は、窓の上の [元のセルを削除] ボタンか FE の通常の評価からだけ行います。"]]];
  src = iNBEEditSource[ed];
  If[src === None, Return[iNBEFail["SourceClosed", "元のノートが閉じています。消すときは、元のノートを開いてから押してください。"]]];
  rows = iNBEFindPlaceholder[src, e["CellUUID"]];
  If[! ListQ[rows] || Length[rows] =!= 1 || rows[[1, 2]] =!= e["Digest"],
    Return[iNBEFail["ChangedCell", "消す置物が、元のノートに 1 つだけ見つかりません (替わったか、写しがあります)。消しませんでした。"]]];
  {idx, dig} = First[rows];
  If[confirm && ! iNBEConfirmAsk["Delete", "元のノート「" <> e["SourceTitle"] <> "」の機密セル (PL " <> iNBEPLText[e["PL"]] <> ") を削除します。\n" <>
      "元のノートを保存すると、ファイルからも消えます。\n\n削除しますか?", "削除する", "やめる"],
    Return[<|"Status" -> "Kept", "CellUUID" -> e["CellUUID"]|>]];
  d = Quiet[NBAccess`NBCellDeleteEncrypted[src, idx, e["CellUUID"], e["Digest"]]];
  If[! (AssociationQ[d] && Lookup[d, "Status", ""] === "Deleted"), Return[If[FailureQ[d], d, iNBEFail["DeleteFailed", "置物を消せませんでした。"]]]];
  old = Lookup[$iNBEMem, e["MemKey"], None];
  If[AssociationQ[old],
    If[DeleteCases[old["Notebooks"], src] === {}, $iNBEMem = KeyDrop[$iNBEMem, e["MemKey"]],
      $iNBEMem[e["MemKey"]] = Append[old, "Notebooks" -> DeleteCases[old["Notebooks"], src]]]];
  iNBEJournal[<|"Event" -> "Deleted", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[src]|>];
  iNBEEditClose[ed, "Deleted"];
  iNBEBarRefresh[src];
  <|"Status" -> "Deleted", "CellUUID" -> e["CellUUID"]|>];

(* 置物の [削除] (2026-12-12、11.40 節)。宣言した置物は消せない設定 (V13) なので、前は [開く] → [編集] → 窓の [元のセルを削除] からだけ消せた
   (段 1 のセルを消すにもセキュリティキーが要った)。消すのに中身は要らないので、置物から直接消す。
   消すのは、CellUUID と表示の手がかり (暗号文のハッシュの先頭) が合う置物が、このノートに 1 つだけのとき。確認の窓のあと、
   NBAccess の口 (渡した CellUUID・暗号文のハッシュと今のセルを比べてから消す) で消す。メモリの表の中身と、そのセルの編集の窓 (平文) も消す *)
iNBEDeletePlaced[nb_NotebookObject, uuid_String, hint_String, confirm_] := Module[{rows, idx, dig, get, pl, grp, d, k, old, eds},
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "削除は、置物の [削除] ボタンか FE の通常の評価からだけ行います。"]]];
  rows = iNBEFindPlaceholder[nb, uuid];
  If[! ListQ[rows], Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  rows = Select[rows, StringQ[#[[2]]] && iNBEHintOfDigest[#[[2]]] === hint &];
  If[Length[rows] =!= 1,
    Return[iNBEFail["ChangedCell", "消す置物が、このノートに 1 つだけ見つかりません (替わったか、写しがあります)。消しませんでした。"]]];
  {idx, dig} = First[rows];
  get[key_String] := Quiet[NBAccess`NBCellGetTaggingRule[nb, idx, {"SourceVault", "NBEnc", key}]];
  pl = get["PrivacyLevel"]; grp = get["KeyGroup"];
  If[confirm && ! iNBEConfirmAsk["Delete", "ノート「" <> iNBENotebookTitle[nb] <> "」の機密セル (" <>
      If[NumericQ[pl], iNBEStaticLabel[pl, grp], "暗号化したセル"] <> ") を削除します。中身は開きません。\n" <>
      "ノートを保存すると、ファイルからも消えます。\n\n削除しますか?", "削除する", "やめる"],
    Return[<|"Status" -> "Kept", "CellUUID" -> uuid|>]];
  d = Quiet[NBAccess`NBCellDeleteEncrypted[nb, idx, uuid, dig]];
  If[! (AssociationQ[d] && Lookup[d, "Status", ""] === "Deleted"), Return[If[FailureQ[d], d, iNBEFail["DeleteFailed", "置物を消せませんでした。"]]]];
  k = iNBEMemKey[uuid, hint];
  old = Lookup[$iNBEMem, k, None];
  If[AssociationQ[old],
    If[DeleteCases[old["Notebooks"], nb] === {}, $iNBEMem = KeyDrop[$iNBEMem, k],
      $iNBEMem[k] = Append[old, "Notebooks" -> DeleteCases[old["Notebooks"], nb]]]];
  eds = Select[Keys[$iNBEEdits], Lookup[$iNBEEdits[#], "CellUUID", None] === uuid && iNBEEditSource[#] === nb &];
  Scan[iNBEEditClose[#, "Deleted"] &, eds];
  iNBEJournal[<|"Event" -> "Deleted", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[nb]|>];
  $SourceVaultNBEncEpoch++;
  iNBEBarRefresh[nb];
  <|"Status" -> "Deleted", "CellUUID" -> uuid|>];

(* ---- Input の置物の実行 (5.8 節) ----
   評価したセル (置物) の暗号文のハッシュから表示の手がかりを決める。評価したセルが分からなければ、ノートの中で同じ CellUUID の置物が 1 つのときだけ *)
iNBERunHint[nb_NotebookObject, uuid_String] := Module[{i, get, rows},
  get[j_, key_String] := Quiet[NBAccess`NBCellGetTaggingRule[nb, j, {"SourceVault", "NBEnc", key}]];
  i = Quiet @ Check[NBAccess`NBInvalidateCellsCache[nb]; NBAccess`NBCurrentCellIndex[nb], 0];
  If[IntegerQ[i] && i > 0 && get[i, "CellUUID"] === uuid && StringQ[get[i, "PayloadDigest"]], Return[iNBEHintOfDigest[get[i, "PayloadDigest"]]]];
  rows = iNBEFindPlaceholder[nb, uuid];
  If[ListQ[rows] && Length[rows] === 1 && StringQ[rows[[1, 2]]], iNBEHintOfDigest[rows[[1, 2]]], $Failed]];

(* 中身の入力のセルを、評価しない式の並びにする。複数の行は 1 行ずつ (行の区切りの Null は外す) *)
iNBERunSplit[h_HoldComplete] := DeleteCases[Cases[h, x_ :> Hold[x], {1}], Hold[Null]];
iNBERunSplit[_] := $Failed;
(* BoxData で包んで渡す (行の一覧 {行, "
", 行} を裸で渡すと、ToExpression が一覧の要素ごとに読み、HoldComplete の一覧になる) *)
iNBERunHeld[Cell[BoxData[b_], ___]] := iNBERunSplit[Quiet @ Check[ToExpression[BoxData[b], StandardForm, HoldComplete], $Failed]];
iNBERunHeld[Cell[s_String, ___]] := iNBERunSplit[Quiet @ Check[ToExpression[s, InputForm, HoldComplete], $Failed]];
iNBERunHeld[_] := $Failed;
iNBERunParts[c_Cell] := Module[{cs = Select[iNBEEditFlat[c], MemberQ[$iNBEInputStyles, iNBECellStyle[#]] &], hs},
  If[cs === {}, Return[iNBEFail["NotInput", "このセルは入力のセルではないので、評価しません。"]]];
  hs = iNBERunHeld /@ cs;
  If[MemberQ[hs, $Failed], Return[iNBEFail["SyntaxError", "セルの中の式を読めませんでした (書き方の誤り)。[編集] で直してください。"]]];
  Join @@ hs];

SourceVaultNBEncRun[uuid_String] := Module[{nb, hint, k, e, parts, res = Null},
  nb = If[TrueQ[$Notebooks], Quiet @ Check[EvaluationNotebook[], $Failed], $Failed];
  If[Head[nb] =!= NotebookObject, Return[iNBEFail["NoFrontEnd", "機密の Input セルは、FE のノートブックで評価してください。"]]];
  hint = iNBERunHint[nb, uuid];
  If[! StringQ[hint],
    Return[iNBEFail["CellNotFound", "評価した置物が、このノートに見つかりません (同じ CellUUID の置物が 2 つ以上あるか、保存されていない置物です)。"]]];
  k = iNBEMemKey[uuid, hint];
  (* 施錠中: その場で解錠を尋ねる (主リンクの評価のときだけ。尋ねられない評価では尋ねない) *)
  If[! iNBEMemLiveQ[k] && iNBESealAllowedQ[], SourceVaultNBEncUnlock[nb, "Notify" -> True]];
  If[! iNBEMemLiveQ[k], Return[iNBEFail["Locked", "このセルは施錠中なので、評価しませんでした。バーの [開く] で開いてから、もう一度評価してください。"]]];
  e = $iNBEMem[k];
  parts = iNBERunParts[e["Cell"]];
  If[FailureQ[parts], Return[parts]];
  (* 評価の透かしに置物の PL を記録する (評価の出力は、評価の終わりに置物になる。5.6 節) *)
  If[Length[DownValues[SourceVault`SourceVaultNotePrivacy]] > 0, Quiet @ Check[SourceVault`SourceVaultNotePrivacy[Lookup[e, "PL", 1.0]], Null]];
  iNBETouch[nb];
  Scan[(res = ReleaseHold[#]) &, parts];
  res];
SourceVaultNBEncRun[___] := iNBEFail["BadArguments", "SourceVaultNBEncRun[uuid] の形で呼びます (Input の置物を評価すると、この形になります)。"];

(* ---- 元のフォルダ (5.9 節: 編集の窓では NotebookDirectory[] が使えない) ---- *)
SourceVaultNBEncSourceDirectory[] := Module[{nb = If[TrueQ[$Notebooks], Quiet @ Check[EvaluationNotebook[], $Failed], $Failed], e, p},
  If[Head[nb] =!= NotebookObject, Return[iNBEFail["NoFrontEnd", "FE のノートブックで評価してください。"]]];
  e = Lookup[$iNBEEdits, nb, None];
  p = If[AssociationQ[e], e["SourcePath"], Quiet @ Check[NotebookFileName[nb], $Failed]];
  If[StringQ[p], DirectoryName[p], iNBEFail["NoDirectory", "元のノートはまだ保存されていないので、フォルダがありません。"]]];
SourceVaultNBEncSourceDirectory[___] := iNBEFail["BadArguments", "SourceVaultNBEncSourceDirectory[] の形で呼びます。"];

(* ---- 宣言した普通のセルを、その場で置物に替える (5.9 節の最後・Inc5b、2026-12-09) ---- *)
(* 所有者が書いた平文のセル (本文・入力) に段 1 を宣言して、その場で暗号化する。
   - 書き込みは NBAccess`NBCellSealDeclared (出どころ Declared の置物だけを、読んだときと同じ中身のセルの上にだけ書く。書く前に、評価を元に戻すの履歴に残さない設定にする)。
   - 暗号化できなかったセル (鍵の組の準備がまだ・大きすぎる・書けなかった) は替えず、保留の置物にもしない (W3・D9: 保留の置物は中身をファイルに残さないので、所有者の書いた中身を失いうる)。
     宣言の印 (NBMarkCellConfidential、出どころ Declared) と目印のタグを付けて残す。経路は印で機密と扱い、Doctor が段 1 の平文セルとして見つけ、バーが数と理由を出す。
   - 宣言の前に平文のまま保存されたことがあるか (セルのいちばん早い編集の時刻が、ファイルの保存の時刻より前か) を見て、知らせる。
   - 返すのは数・結果のコード・セルの番号・CellUUID だけ (中身は返さない) *)
$iNBEDeclUnsealedTag = "SourceVaultDeclaredUnsealed";
If[! AssociationQ[$iNBEDeclUnsealedWhy], $iNBEDeclUnsealedWhy = <||>];

iNBEDeclUnsealedIndices[nb_NotebookObject] := Quiet @ Check[NBAccess`NBCellIndicesByTag[nb, $iNBEDeclUnsealedTag], $Failed];

iNBECellTagsOf[c_Cell] := Flatten[{Cases[c, HoldPattern[CellTags -> t_] :> t, {1}]}];
(* 置物の中身に入れるセル: 目印のタグだけを外す *)
iNBEDeclContent[c_Cell] := Module[{t = iNBECellTagsOf[c], rest},
  If[! MemberQ[t, $iNBEDeclUnsealedTag], Return[c]];
  rest = DeleteCases[t, $iNBEDeclUnsealedTag];
  If[rest === {}, DeleteCases[c, HoldPattern[CellTags -> _], {1}], Replace[c, HoldPattern[CellTags -> _] :> (CellTags -> rest), {1}]]];
(* 目印のタグを付ける・外す (cur はそのセルの今の Cell 式。タグは NBMarkCellConfidential では変わらない) *)
iNBEDeclSetUnsealedTag[nb_NotebookObject, idx_Integer, cur_Cell, on_] := Module[{t = iNBECellTagsOf[cur], new},
  new = If[TrueQ[on], Append[DeleteCases[t, $iNBEDeclUnsealedTag], $iNBEDeclUnsealedTag], DeleteCases[t, $iNBEDeclUnsealedTag]];
  If[new =!= t, Quiet @ Check[NBAccess`NBCellSetOptions[nb, idx, CellTags -> new], Null]];];

iNBEDeclEmptyQ[c_Cell] := MatchQ[First[c], "" | BoxData["" | {} | RowBox[{}]] | TextData["" | {}]];

(* ファイルの最後の保存の時刻 (AbsoluteTime。FE の CellChangeTimes と同じ物差し)。ファイルが無ければ None *)
iNBEDeclFile[nb_NotebookObject] := With[{f = Quiet @ Check[NotebookFileName[nb], $Failed]}, If[StringQ[f] && FileExistsQ[f], f, None]];
iNBEDeclFileTime[f_String] := With[{d = Quiet @ Check[FileDate[f, "Modification"], $Failed]}, If[DateObjectQ[d], AbsoluteTime[d], None]];
iNBEDeclFileTime[_] := None;

(* ノートブックの保管先と AccessLevel (段を決める。2026-12-12、文書 16 の 11.40 節)。
   atrest の保管先の表にある場所はその値。表に無い On Work・Off Work と Dropbox のフォルダはスライドの「Dropbox 0.5」。
   2026-12-20 (11.47 節、所有者の指摘): 保存していないノート・ほかの場所も 0.5 にした。前は「不明」として 0 で、Downloads のノートに PL 0.26 を付けると
   暗号化された。クラウドに同期される Dropbox に 0.5 まで平文で置けるので、ほかの場所をそれより厳しくする理由が無い (あとで Dropbox に保存しても同じ)。
   ファイルの名前は見るが、中身は読まない *)
iNBENormDir[p_String] := ToLowerCase[StringTrim[StringReplace[p, "/" -> "\\"], "\\"]];
iNBEUnderQ[p_String, root_String] := root =!= "" && StringStartsQ[iNBENormDir[p], iNBENormDir[root] <> "\\"];
iNBEUnderQ[___] := False;
iNBEDropboxPathQ[p_String] := AnyTrue[Most[FileNameSplit[p]], StringStartsQ[ToLowerCase[#], "dropbox"] &];
iNBEStoreLevel[file_String] := Module[{st = If[Length[DownValues[SourceVaultAtRestStoreOf]] > 0, Quiet @ Check[SourceVaultAtRestStoreOf[file], $Failed], $Failed]},
  Which[
    AssociationQ[st] && StringQ[Lookup[st, "Store", None]] && st["Store"] =!= "Unknown" && NumericQ[Lookup[st, "AccessLevel", None]],
      <|"Store" -> st["Store"], "AccessLevel" -> N[st["AccessLevel"]]|>,
    AnyTrue[iNBEDefaultRoots[], iNBEUnderQ[file, #] &], <|"Store" -> "OnWork", "AccessLevel" -> 0.5|>,
    iNBEDropboxPathQ[file], <|"Store" -> "Dropbox", "AccessLevel" -> 0.5|>,
    True, <|"Store" -> "Unknown", "AccessLevel" -> $iNBEDefaultAccessLevel|>]];
iNBEStoreLevel[_] := <|"Store" -> "Unsaved", "AccessLevel" -> $iNBEDefaultAccessLevel|>;
$iNBEDefaultAccessLevel = 0.5;
$iNBEStoreText = <|"PrivateVault" -> "SourceVault の保管先", "WebReports" -> "SourceVault の保管先", "LocalState" -> "この PC の LocalState",
  "OnWork" -> "On Work・Off Work (Dropbox)", "Dropbox" -> "Dropbox", "Unknown" -> "保管先の表に無い場所", "Unsaved" -> "保存していないノート"|>;
iNBEStoreText[s_String] := Lookup[$iNBEStoreText, s, s];
iNBEStoreText[_] := "不明";
(* 宣言の前に平文のまま保存されたことがあるか: "Saved"・"No" (ファイルが無い・セルが最後の保存の後に書かれた)・"Unknown" (セルに編集の時刻が無い) *)
iNBEDeclPlainHistory[c_Cell, fileTime_] := With[{t = iNBETimeStart /@ iNBECellTimes[c]},
  Which[
    ! NumericQ[fileTime], "No",
    t === {} || ! AllTrue[t, NumericQ], "Unknown",
    Min[t] <= fileTime, "Saved",
    True, "No"]];

(* バーと知らせに出す、暗号化できなかった理由と次の手 *)
iNBEDeclReasonText[r_String] := Switch[r,
  "AtRestNotReady", "鍵の組の準備ができていません (秘匿 1 は nbcell、秘匿 2 は nbcell2)。秘匿 2 の鍵は SourceVaultEnsureClassKey[\"nbcell2\"] と SourceVaultRecoveryDrill[] で用意します " <>
    "(文書 16 の 11.40 節。秘匿 1 は 11 章の手順)。済ませてから、[もう一度暗号化する] を押してください。",
  "TooLarge", "中身が大きすぎます (上限 " <> ToString[$SourceVaultNBEncMaxBytes] <> " バイト)。大きいデータは保管先に置き、セルには読み込む式だけを書いてから、もう一度宣言してください。",
  "ChangedCell", "暗号化している間にセルが書き換えられました。[もう一度暗号化する] を押してください。",
  "WriteFailed" | "CellNotFound", "置物を書けませんでした。[もう一度暗号化する] を押してください。",
  "NestedPlaceholder", "置物を中に含むセルは暗号化しません。置物でない部分を別のセルに分けてください。",
  _, "理由のコード " <> r <> "。[もう一度暗号化する] を押してください。"];
iNBEDeclReasonText[_] := "理由の記録がありません (カーネルを読み直したか、別の PC で宣言しました)。[もう一度暗号化する] を押してください。";

(* 1 つのセル。pl0 が Automatic なら、セルの今の印の PL ([もう一度暗号化する] のとき)。
   ready は鍵の組 → 準備ができているか。al はノートブックの保管先の AccessLevel (2026-12-12、11.40 節: 段 1・段 2 は暗号化、段 3 は印だけ) *)
iNBEDeclareOne[nb_NotebookObject, idx_Integer, pl0_, fileTime_, ready_Association, al_?NumericQ] := Module[
  {cur, style, role, pl, tier, group, hist, content, enc, w, reason, mk},
  cur = Quiet @ Check[NBAccess`NBCellRead[nb, idx], $Failed];
  If[Head[cur] =!= Cell, Return[<|"CellIdx" -> idx, "Result" -> "Unreadable"|>]];
  If[SourceVaultNBEncPlaceholderQ[cur], Return[<|"CellIdx" -> idx, "Result" -> "AlreadyEncrypted"|>]];
  If[SourceVaultNBEncPendingQ[cur], Return[<|"CellIdx" -> idx, "Result" -> "Pending"|>]];
  style = iNBECellStyle[cur];
  If[iNBEDeclEmptyQ[cur], Return[<|"CellIdx" -> idx, "Result" -> "Empty"|>]];
  pl = If[NumericQ[pl0], N[pl0], With[{v = Quiet @ Check[NBAccess`NBCellPrivacyLevel[nb, idx], 0.]}, If[NumericQ[v], N[v], 0.]]];
  pl = N[Clip[pl, {0, 1}]];
  tier = iNBETier[pl, al];
  If[tier === 3,
    (* [もう一度暗号化する] のとき、もう暗号化の要らないセル (印を下げた・保管先の AccessLevel 以下): 目印のタグだけを外す *)
    If[! NumericQ[pl0], iNBEDeclSetUnsealedTag[nb, idx, cur, False]; Return[<|"CellIdx" -> idx, "Result" -> "NotTier1"|>]];
    (* 段 3・公開: 平文のまま、出どころ Declared の印だけ (0.95 未満の印は、評価の出力・構造を担うセルにも付けられる)。
       前に段 1・段 2 で宣言して暗号化できなかったセルなら、目印のタグも外す *)
    mk = Quiet @ Check[NBAccess`NBMarkCellConfidential[nb, idx, pl, "PLOrigin" -> "Declared"], $Failed];
    If[! NumericQ[mk], Return[<|"CellIdx" -> idx, "Result" -> "Refused", "Reason" -> If[FailureQ[mk], First[mk], "MarkFailed"]|>]];
    iNBEDeclSetUnsealedTag[nb, idx, cur, False];
    Return[<|"CellIdx" -> idx, "Result" -> "Marked", "Tier" -> 3, "PL" -> pl|>]];
  (* 段 1・段 2 (暗号化する): 評価の出力と構造を担うセルは替えない (今までどおり) *)
  If[MemberQ[$iNBEGeneratedStyles, style], Return[<|"CellIdx" -> idx, "Result" -> "Refused", "Reason" -> "OutputCell"|>]];
  role = Quiet @ Check[NBAccess`NBCellStructuralRole[nb, idx], None];
  If[MemberQ[iNBEHeadingStyles[], style] || StringQ[role],
    Return[<|"CellIdx" -> idx, "Result" -> "Refused", "Reason" -> "StructuralCell", "Role" -> If[StringQ[role], role, "Heading"]|>]];
  group = If[tier === 1, $iNBEGroup, $iNBEGroup2];
  If[tier === 1, pl = Min[Max[pl, 0.95], 1.]];
  hist = iNBEDeclPlainHistory[cur, fileTime];
  content = iNBEDeclContent[cur];
  enc = If[TrueQ[Lookup[ready, group, False]], SourceVaultNBEncEncodeCell[content, "PrivacyLevel" -> pl, "PLOrigin" -> "Declared"],
    iNBEFail["AtRestNotReady", "鍵の組 " <> group <> " の準備ができていません。"]];
  If[AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded",
    w = Quiet @ Check[NBAccess`NBCellSealDeclared[nb, idx, enc["Cell"], cur], $Failed];
    If[AssociationQ[w] && Lookup[w, "Status", ""] === "Written",
      (* 解錠の期間の表にも入れる (所有者が今書いた中身なので、置物はそのまま中身を表示する。使わなければ期間とともに消える)。
         索引の断片は段 2 のセルも鍵の組 nbindex (段 1) に書く (11.40 節) *)
      iNBERemember[nb, enc["Cell"], content, "Declare"];
      Return[<|"CellIdx" -> idx, "Result" -> "Sealed", "Tier" -> tier, "KeyGroup" -> group, "CellUUID" -> enc["CellUUID"], "PlainSaved" -> hist,
        "Index" -> iNBEWriteShard[content, enc["Cell"]]|>]];
    reason = If[FailureQ[w], iNBEReasonTag[w], "WriteFailed"],
    reason = If[FailureQ[enc], iNBEReasonTag[enc], "Other"]];
  (* 構造を担うセル・置物 (NBAccess の判定で分かったとき) には印も付けない *)
  If[MemberQ[{"StructuralCell", "EncryptedCell", "OutputCell"}, reason], Return[<|"CellIdx" -> idx, "Result" -> "Refused", "Reason" -> reason|>]];
  (* 暗号化できなかった: セルは替えず、宣言の印と目印のタグを付けて残す (W3・D9) *)
  mk = Quiet @ Check[NBAccess`NBMarkCellConfidential[nb, idx, pl, "PLOrigin" -> "Declared"], $Failed];
  If[! NumericQ[mk], Return[<|"CellIdx" -> idx, "Result" -> "Refused", "Reason" -> If[FailureQ[mk], First[mk], "MarkFailed"]|>]];
  iNBEDeclSetUnsealedTag[nb, idx, cur, True];
  <|"CellIdx" -> idx, "Result" -> "NotEncrypted", "Tier" -> tier, "Reason" -> reason, "PlainSaved" -> hist|>];

(* ---- 暗号化したセル (置物) の PL を変える (2026-12-13、文書 16 の 11.40 節の末尾) ----
   所有者が置物を選んで、パレットの秘匿のボタン (かバーの [選んだセルを機密にする]) で別の PL を宣言したとき。前は AlreadyEncrypted で飛ばしていた。
   - 変えるのは、ボタンの PL で決まる段か PL が、今の置物と違うときだけ (同じなら今までどおり飛ばす)。
   - 所有者の確かめはセキュリティキーで、1 回の操作に 1 回 (SourceVaultOwnerTicketDialog)。所有者の判断 (12-13): 下げる (段が大きくなる・
     同じ段で PL が下がる) 置物が 1 つでもあれば "Level" -> "H2" (触れて PIN を入れる) で確かさ HardwareVerified だけを受ける。上げるだけなら
     触れるだけ (HardwarePresence 以上)。上げるときに仮の承認を窓に出さないのは、SourceVault_autotrigger.wl の組み込みの下限
     ($iSVOTBuiltinMinAssurance の ChangeCellPrivacy -> HardwarePresence)。$SourceVaultOwnerTicketMinAssurance の表には足さない (承認の対象で、
     足すと Policy の基準が変わる)。ticket は選んだ置物 (CellUUID と暗号文のハッシュ)・PL・ノートの身元に束ね、すぐに使い切る (Consume)。
   - 中身は、解錠の期間の表にあればそれを使い、無ければまとめて復号する (段 2 は尋ねない。段 1 はいつもの窓 1 回 + PIN + タッチ)。
   - 段 1・段 2 へ: 同じ CellUUID の、新しい鍵の組の置物に置き換える (NBCellReplaceEncrypted)。出どころは Declared。
   - 段 3・公開へ: 置物を元の平文のセルに戻し (NBCellUnsealEncrypted)、出どころ Declared の印を付ける。保存すると平文がファイルに入る。
   - そのセルの編集の窓が開いていれば変えない (反映していない編集を消さない)。確かめたあとで替わった置物も変えない。
   - 返すのは数・結果のコード・番号・CellUUID だけ (中身は返さない) *)
$iNBEChangeAction = "ChangeCellPrivacy";
iNBETierOfGroup[g_] := If[g === $iNBEGroup2, 2, 1];
iNBETierText[t_, pl_] := Which[
  t === 3 && NumericQ[pl] && pl <= 0, "公開 (PL 0.00)",
  True, "秘匿 " <> ToString[t] <> " (PL " <> iNBEPLText[pl] <> ")"];
iNBETicketFnsQ[] := AllTrue[{SourceVault`SourceVaultOwnerTicketDialog, SourceVault`SourceVaultOwnerTicketConsume,
  SourceVault`SourceVaultOwnerTicketAssurance, SourceVault`SourceVaultOwnerTicketDigest}, Length[DownValues[#]] > 0 &];
iNBEMemDropOwner[k_String, key_] := With[{old = Lookup[$iNBEMem, k, None]},
  If[AssociationQ[old],
    If[DeleteCases[old["Notebooks"], key] === {}, $iNBEMem = KeyDrop[$iNBEMem, k],
      $iNBEMem[k] = Append[old, "Notebooks" -> DeleteCases[old["Notebooks"], key]]]];];
iNBEChangeInMemQ[cand_Association] := iNBEMemLiveQ[iNBEMemKeyOfCell[cand["Cell"]]];
(* 下げるか: 段が大きくなる (秘匿 1 → 2 → 3)、または同じ段で PL が下がる。今の PL が読めない置物も下げる側に数える (確かめを強くする側) *)
iNBEChangeLowerQ[c_Association] := c["Tier"] > c["FromTier"] ||
  (c["Tier"] === c["FromTier"] && (! NumericQ[c["FromPL"]] || c["PL"] < N[c["FromPL"]]));
iNBEChangeEditOpenQ[nb_NotebookObject, uuid_String] :=
  AnyTrue[Keys[$iNBEEdits], Lookup[$iNBEEdits[#], "CellUUID", None] === uuid && iNBEEditSource[#] === nb &];

(* 選んだセルのうち、暗号文を持つ置物で、ボタンの PL で段か PL が変わるもの *)
iNBEChangeCandidates[nb_NotebookObject, idx_List, pl0_?NumericQ, al_?NumericQ] := Module[{t = iNBETier[pl0, al], plT},
  plT = If[t === 1, Min[Max[N[pl0], 0.95], 1.], N[Clip[pl0, {0, 1}]]];
  Cases[Function[i, With[{c = Quiet @ Check[NBAccess`NBCellRead[nb, i], $Failed]},
      If[Head[c] === Cell && SourceVaultNBEncPlaceholderQ[c],
        With[{e = iNBERaw[c]}, With[{g = Lookup[e, "KeyGroup", $iNBEGroup], p = Lookup[e, "PrivacyLevel", None]},
          If[t =!= iNBETierOfGroup[g] || ! (NumericQ[p] && Abs[N[p] - plT] < 10^-9),
            <|"CellIdx" -> i, "Cell" -> c, "CellUUID" -> ToString[Lookup[e, "CellUUID", ""]], "Digest" -> Lookup[e, "PayloadDigest", None],
              "FromTier" -> iNBETierOfGroup[g], "FromPL" -> p, "Tier" -> t, "PL" -> plT,
              "EditOpen" -> iNBEChangeEditOpenQ[nb, ToString[Lookup[e, "CellUUID", ""]]]|>,
            None]]],
        None]]] /@ idx, _Association]];

(* 所有者に見せる文 (ticket の窓の Display)。中身は書かない *)
iNBEChangeDisplay[nb_NotebookObject, cands_List, pl0_, nOther_Integer, tier0_] := Module[{groups},
  groups = GatherBy[cands, {#FromTier, #FromPL, #Tier, #PL} &];
  StringRiffle[Join[
    {"ノート「" <> iNBENotebookTitle[nb] <> "」の暗号化したセル " <> ToString[Length[cands]] <> " 個の PL を変えます。"},
    Function[g, With[{a = First[g]},
      "・" <> iNBETierText[a["FromTier"], a["FromPL"]] <> " → " <> iNBETierText[a["Tier"], a["PL"]] <> ": " <> ToString[Length[g]] <> " 個。" <>
        Switch[a["Tier"],
          1, "同じセルのまま、セキュリティキーの鍵で暗号化し直します。",
          2, "同じセルのまま、OS の鍵で暗号化し直します (開くときにセキュリティキーは要りません)。",
          _, "暗号化を外して、平文のセルに戻します。ノートを保存すると、ファイルに平文で入ります (Dropbox の同期と以前のバージョンにも残ります)。"]]] /@ groups,
    If[nOther > 0, {"ほかに選んだセル " <> ToString[nOther] <> " 個は、今までどおり宣言します (" <>
      Switch[tier0, 1 | 2, "平文のセルは暗号化します", _, "平文のセルには印だけを付けます"] <> "。暗号化したセル・空のセル・見出しなどは替えません)。"}, {}],
    If[AnyTrue[cands, #FromTier === 1 && ! iNBEChangeInMemQ[#] &],
      {"秘匿 1 のセルは開いていないので、このあと中身を開くために、もう一度セキュリティキーを使います。"}, {}]], "\n"]];

(* セキュリティキーで確かめる。"OK" | "Cancelled" | Failure *)
iNBEChangeTicket[nb_NotebookObject, cands_List, pl0_, nOther_Integer, tier0_] := Module[{display, subject, bind, spec, lower, t, a, c},
  If[! iNBETicketFnsQ[],
    Return[iNBEFail["OwnerTicketUnavailable", "暗号化したセルの PL を変えるには、セキュリティキーでの所有者の確かめ (SourceVault の owner ticket) が要りますが、" <>
      "このカーネルには読み込まれていません。SourceVault を読み込んでから、もう一度押してください。PL は変えていません。"]]];
  display = iNBEChangeDisplay[nb, cands, pl0, nOther, tier0];
  subject = <|"Notebook" -> iNBENotebookId[nb], "Cells" -> Length[cands], "PrivacyLevel" -> N[pl0]|>;
  bind = <|"Cells" -> SourceVault`SourceVaultOwnerTicketDigest[Sort[{#CellUUID, #Digest} & /@ cands]],
    "PrivacyLevel" -> SourceVault`SourceVaultOwnerTicketDigest[N[pl0]], "Notebook" -> SourceVault`SourceVaultOwnerTicketDigest[iNBENotebookId[nb]]|>;
  (* 下げるならタッチと PIN (H2)。上げるだけならタッチ (窓の既定の H1。仮の承認は組み込みの下限で出ない) *)
  lower = AnyTrue[cands, iNBEChangeLowerQ];
  spec = <|"Action" -> $iNBEChangeAction, "Subject" -> subject, "Display" -> display, "Bind" -> bind, "ExpiresInSeconds" -> 300|>;
  If[lower, spec["Level"] = "H2"];
  t = Quiet @ Check[SourceVault`SourceVaultOwnerTicketDialog[spec], $Failed];
  If[FailureQ[t] && First[t] === "OwnerCancelled", Return["Cancelled"]];
  (* 窓の関数の失敗は、ここの文にして返す (向こうの MessageTemplate は `1` などの差し込みを含む) *)
  If[! AssociationQ[t],
    Return[Switch[If[FailureQ[t], First[t], None],
      "OwnerTicketHardwareRequired", iNBEFail["OwnerTicketHardwareRequired", "暗号化したセルの PL を変えるには、セキュリティキーでの確かめが要りますが、いまこの機では使えません (" <>
        ToString[Quiet @ Check[Lookup[t[[2]], "Reason", "?"], "?"]] <> ")。SourceVaultOwnerKeyStatus[] で状態を確かめてください。PL は変えていません。"],
      "NoFrontEnd", iNBEFail["NoFrontEnd", "セキュリティキーで確かめる窓は、FE からだけ出せます。PL は変えていません。"],
      _, iNBEFail["OwnerTicketFailed", "セキュリティキーで確かめられませんでした (" <> ToString[If[FailureQ[t], First[t], "?"]] <> ")。PL は変えていません。"]]]];
  a = Quiet @ Check[SourceVault`SourceVaultOwnerTicketAssurance[t], None];
  If[! MemberQ[If[lower, {"HardwareVerified"}, {"HardwarePresence", "HardwareVerified"}], a],
    Return[iNBEFail["OwnerKeyRequired", If[lower,
      "暗号化したセルの PL を下げるには、セキュリティキーに触れて PIN を入れる確かめが要ります (触れるだけ・仮の承認では変えません)。PL は変えていません。",
      "暗号化したセルの PL を上げるには、セキュリティキーに触れる確かめが要ります (仮の承認では変えません)。PL は変えていません。"]]]];
  c = Quiet @ Check[SourceVault`SourceVaultOwnerTicketConsume[t, Append[bind, "Display" -> SourceVault`SourceVaultOwnerTicketDigest[display]],
      "Action" -> $iNBEChangeAction, "Subject" -> subject], $Failed];
  If[! (AssociationQ[c] && TrueQ[Lookup[c, "Consumed", False]]),
    Return[iNBEFail["OwnerTicketRejected", "セキュリティキーでの確かめを受け付けられませんでした (" <>
      ToString[If[AssociationQ[c], Lookup[c, "Reason", "?"], "?"]] <> ")。PL は変えていません。"]]];
  "OK"];

(* 1 つの置物。content は復号した中身 (無ければ None) *)
iNBEChangeOne[nb_NotebookObject, cand_Association, content_, ready_Association] := Module[
  {idx = cand["CellIdx"], uuid = cand["CellUUID"], t = cand["Tier"], base, cur, e, cc, g, enc, w, mk, nope},
  base = <|"CellIdx" -> idx, "CellUUID" -> uuid, "FromTier" -> cand["FromTier"], "Tier" -> t, "PL" -> cand["PL"]|>;
  nope[r_] := Join[base, <|"Result" -> "NotChanged", "Reason" -> r|>];
  cur = Quiet @ Check[NBAccess`NBCellRead[nb, idx], $Failed];
  e = If[Head[cur] === Cell && SourceVaultNBEncPlaceholderQ[cur], iNBERaw[cur], <||>];
  If[ToString[Lookup[e, "CellUUID", ""]] =!= uuid || Lookup[e, "PayloadDigest", None] =!= cand["Digest"], Return[nope["ChangedCell"]]];
  If[iNBEChangeEditOpenQ[nb, uuid], Return[nope["EditWindowOpen"]]];
  If[! MatchQ[content, _Cell], Return[nope["NotDecoded"]]];
  cc = iNBEDeclContent[content];
  If[t === 3,
    w = Quiet[NBAccess`NBCellUnsealEncrypted[nb, idx, cc, uuid, cand["Digest"]]];
    If[! (AssociationQ[w] && Lookup[w, "Status", ""] === "Written"), Return[nope[If[FailureQ[w], iNBEReasonTag[w], "WriteFailed"]]]];
    mk = Quiet @ Check[NBAccess`NBMarkCellConfidential[nb, idx, cand["PL"], "PLOrigin" -> "Declared"], $Failed];
    iNBEMemDropOwner[iNBEMemKeyOfCell[cur], nb];
    Return[Join[base, <|"Result" -> "Unsealed", "Marked" -> NumericQ[mk]|>]]];
  g = If[t === 1, $iNBEGroup, $iNBEGroup2];
  If[! TrueQ[Lookup[ready, g, False]], Return[nope["AtRestNotReady"]]];
  enc = Block[{$iNBEChangeTierOK = True},
    SourceVaultNBEncEncodeCell[cc, "Replacing" -> cur, "PrivacyLevel" -> cand["PL"], "PLOrigin" -> "Declared"]];
  If[! (AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded"), Return[nope[If[FailureQ[enc], iNBEReasonTag[enc], "Other"]]]];
  w = Quiet[NBAccess`NBCellReplaceEncrypted[nb, idx, enc["Cell"], cand["Digest"]]];
  If[! (AssociationQ[w] && Lookup[w, "Status", ""] === "Written"), Return[nope[If[FailureQ[w], iNBEReasonTag[w], "WriteFailed"]]]];
  iNBEMemDropOwner[iNBEMemKeyOfCell[cur], nb];
  iNBERemember[nb, enc["Cell"], cc, "Declare"];
  Join[base, <|"Result" -> "Resealed", "KeyGroup" -> g, "Index" -> iNBEWriteShard[cc, enc["Cell"]]|>]];

(* 確かめのあと: 中身をそろえて (表に無いものはまとめて復号)、1 つずつ替える *)
iNBEChangeApply[nb_NotebookObject, cands_List, ready_Association] := Module[{contents = <||>, need, dec},
  Scan[With[{k = iNBEMemKeyOfCell[#Cell]}, If[iNBEMemLiveQ[k], contents[#CellUUID] = $iNBEMem[k]["Cell"]]] &, cands];
  need = Select[cands, ! KeyExistsQ[contents, #CellUUID] &];
  If[need =!= {},
    dec = SourceVaultNBEncDecodeCells[Lookup[need, "Cell"], "Purpose" -> "nbcell-edit", "Description" -> "暗号化したセルの PL を変える"];
    If[AssociationQ[dec] && ListQ[Lookup[dec, "Cells", None]] && Length[dec["Cells"]] === Length[need],
      MapThread[If[MatchQ[#2, _Cell], contents[#1["CellUUID"]] = #2] &, {need, dec["Cells"]}]]];
  iNBEChangeOne[nb, #, Lookup[contents, #CellUUID, None], ready] & /@ cands];

iNBEDeclare[nb_NotebookObject, which_, plOpt_, confirm_] := Module[
  {idx, pl0, ready, file, fileTime, res, cnt, nSeal, nNot, nRef, nMark, why, bar, lv, tier0, ask, chgAll, chg, blocked, tk, nRes, nUns, nNC, ok, bad},
  If[KeyExistsQ[$iNBEEdits, nb], Return[iNBEFail["InEditWindow", "編集の窓のセルは、反映すると暗号化されます。ここでは宣言しません。"]]];
  (* 2026-12-12 (11.40 節): 0〜1 を受け付ける。段は保管先で決まる (段 1・段 2 は暗号化、段 3 は印だけ) *)
  If[! (plOpt === Automatic || (NumericQ[plOpt] && 0 <= plOpt <= 1)),
    Return[iNBEFail["BadArguments", "\"PrivacyLevel\" に 0〜1 の数を渡してください (0.95 以上は秘匿 1。それ未満は、ノートブックの保管先で秘匿 2 (OS の鍵で暗号化) か秘匿 3 (印だけ) になります)。"]]];
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "セルの宣言は、バーのボタンか FE の通常の評価からだけ行います。"]]];
  idx = Switch[which,
    Automatic, Quiet @ Check[NBAccess`NBSelectedCellIndices[nb, "CursorFallback" -> False], $Failed],
    "Unsealed", iNBEDeclUnsealedIndices[nb],
    (* 評価しているセルのすぐ上のセル (番号で。CellObject は公開の口に出さない: rules/10) *)
    "Previous", With[{e = Quiet @ Check[NBAccess`NBCurrentCellIndex[nb], 0]}, If[IntegerQ[e] && e > 1, {e - 1}, {}]],
    _Integer, {which},
    _, which];
  If[! ListQ[idx], Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  idx = Union[Select[idx, IntegerQ[#] && # > 0 &]];
  If[idx === {},
    Return[iNBEFail["NoCells", Switch[which,
      "Unsealed", "宣言したが暗号化できていないセルはありません。",
      "Previous", "評価しているセルの上にセルがありません (\"Previous\" は、ノートブックで評価したセルのすぐ上のセルを選びます)。",
      _, "機密にするセルを選んでください (セルの右の括弧をクリックして選ぶか、セルの中にカーソルを置きます)。"]]]];
  pl0 = Which[NumericQ[plOpt], N[plOpt], which === "Unsealed", Automatic, True, 1.0];
  file = iNBEDeclFile[nb];
  fileTime = iNBEDeclFileTime[file];
  lv = iNBEStoreLevel[file];
  tier0 = If[NumericQ[pl0], iNBETier[pl0, lv["AccessLevel"]], Automatic];
  (* 尋ねるのは暗号化するときだけ (段 3・公開は印だけなので尋ねない) *)
  ask = Switch[tier0,
    1, "選んだセル " <> ToString[Length[idx]] <> " 個を秘匿 1 (PL " <> iNBEPLText[pl0] <> ") の機密セルにして、その場で暗号化します (セキュリティキーの鍵)。\n",
    2, "選んだセル " <> ToString[Length[idx]] <> " 個を秘匿 2 (PL " <> iNBEPLText[pl0] <> ") の機密セルにして、その場で OS の鍵で暗号化します。\n" <>
      "このノートの保管先は " <> iNBEStoreText[lv["Store"]] <> " (AccessLevel " <> iNBEPLText[lv["AccessLevel"]] <> ") です。開くときにセキュリティキーは要りません。\n",
    Automatic, "宣言したが暗号化できていないセル " <> ToString[Length[idx]] <> " 個を、もう一度暗号化します。\n",
    _, None];
  (* 2026-12-13: 選んだ置物の PL がボタンの PL で変わるなら、セキュリティキーで確かめる (確かめの窓が確認を兼ねる。"Confirm" に依らず必ず) *)
  (* 編集の窓が開いている置物は、キーを使わせる前に外す (反映していない編集を消さない) *)
  chgAll = If[NumericQ[pl0] && which =!= "Unsealed", iNBEChangeCandidates[nb, idx, pl0, lv["AccessLevel"]], {}];
  blocked = Select[chgAll, TrueQ[#EditOpen] &]; chg = Select[chgAll, ! TrueQ[#EditOpen] &];
  If[chg =!= {},
    tk = iNBEChangeTicket[nb, chg, pl0, Length[idx] - Length[chgAll], tier0];
    If[tk === "Cancelled", Return[<|"Status" -> "Kept", "Cells" -> Length[idx]|>]];
    If[tk =!= "OK", Return[If[FailureQ[tk], tk, iNBEFail["OwnerTicketFailed", "セキュリティキーで確かめられませんでした。PL は変えていません。"]]]],
    If[TrueQ[confirm] && StringQ[ask] && ! iNBEConfirmAsk[{"Declare", Length[idx]},
        ask <> "見出し・先頭のメタデータ・todo・ヘッダと評価の出力は替えません。\n" <>
        "暗号化したセルは、バーの [開く] で表示し、表示の [編集] で直します。\n\n機密にしますか?", "機密にする", "やめる"],
      Return[<|"Status" -> "Kept", "Cells" -> Length[idx]|>]]];
  ready = AssociationMap[TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ[#], False]] &, $iNBEGroups];
  res = Join[If[chg === {}, {}, iNBEChangeApply[nb, chg, ready]],
    <|"CellIdx" -> #CellIdx, "CellUUID" -> #CellUUID, "FromTier" -> #FromTier, "Tier" -> #Tier, "PL" -> #PL,
      "Result" -> "NotChanged", "Reason" -> "EditWindowOpen"|> & /@ blocked,
    iNBEDeclareOne[nb, #, pl0, fileTime, ready, lv["AccessLevel"]] & /@ Complement[idx, Lookup[chgAll, "CellIdx", {}]]];
  res = SortBy[res, #CellIdx &];
  cnt = Counts[Lookup[res, "Result"]];
  {nSeal, nNot, nRef, nMark} = Lookup[cnt, {"Sealed", "NotEncrypted", "Refused", "Marked"}, 0];
  {nRes, nUns, nNC} = Lookup[cnt, {"Resealed", "Unsealed", "NotChanged"}, 0];
  ok = nSeal + nMark + nRes + nUns; bad = nNot + nRef + nNC;
  (* 暗号化できなかった理由は、このカーネルの表に置く (バーの行に出す。中身は入れない) *)
  why = Cases[res, a_ /; a["Result"] === "NotEncrypted" :> a["Reason"]];
  If[why =!= {}, $iNBEDeclUnsealedWhy[nb] = Last[why]];
  If[nSeal + nRes > 0, iNBETouch[nb]];
  (* 印だけの宣言 (段 3・公開) では、バーの無いノートにバーを置かない (2026-12-12)。バーがあれば数を合わせる *)
  bar = If[nSeal + nNot + nRes + nUns > 0 || iNBEBarPresentQ[nb], iNBEBarRefresh[nb], "NotNeeded"];
  If[MatchQ[iNBEDeclUnsealedIndices[nb], {}], $iNBEDeclUnsealedWhy = KeyDrop[$iNBEDeclUnsealedWhy, nb]];
  $SourceVaultNBEncEpoch++;
  iNBEJournal[<|"Event" -> "Declared", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[nb], "Sealed" -> nSeal, "NotEncrypted" -> nNot,
    "Refused" -> nRef, "Marked" -> nMark, "SealedTier2" -> Count[res, a_ /; a["Result"] === "Sealed" && Lookup[a, "Tier", 1] === 2],
    "Reasons" -> DeleteDuplicates[Cases[res, a_ /; KeyExistsQ[a, "Reason"] :> a["Reason"]]],
    "PlainSaved" -> Count[res, a_ /; Lookup[a, "PlainSaved", None] === "Saved"]|>];
  (* PL を変えた記録 (2026-12-13)。段の移り変わりの数と理由だけ *)
  If[chgAll =!= {},
    iNBEJournal[<|"Event" -> "PrivacyChanged", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[nb],
      "OwnerTicketUsed" -> chg =!= {}, "OwnerCheck" -> Which[chg === {}, "None", AnyTrue[chg, iNBEChangeLowerQ], "TouchPIN", True, "Touch"],
      "Resealed" -> nRes, "Unsealed" -> nUns, "NotChanged" -> nNC, "PrivacyLevel" -> pl0,
      "Moves" -> Counts[Cases[res, a_ /; MemberQ[{"Resealed", "Unsealed"}, a["Result"]] :> ToString[a["FromTier"]] <> "->" <> ToString[a["Tier"]]]],
      "Reasons" -> DeleteDuplicates[Cases[res, a_ /; a["Result"] === "NotChanged" :> a["Reason"]]]|>]];
  <|"Status" -> Which[ok > 0 && bad === 0, "Declared", ok > 0, "Partial", nNot > 0, "NotEncrypted", nNC > 0, "NotChanged", True, "Nothing"],
    "Sealed" -> nSeal, "SealedTier2" -> Count[res, a_ /; a["Result"] === "Sealed" && Lookup[a, "Tier", 1] === 2],
    "Marked" -> nMark, "NotEncrypted" -> nNot, "Refused" -> nRef, "Skipped" -> Length[res] - ok - bad,
    "Resealed" -> nRes, "Unsealed" -> nUns, "NotChanged" -> nNC,
    "AlreadyEncrypted" -> Lookup[cnt, "AlreadyEncrypted", 0],
    "PlainSaved" -> Count[res, a_ /; Lookup[a, "PlainSaved", None] === "Saved"],
    "PlainUnknown" -> Count[res, a_ /; Lookup[a, "PlainSaved", None] === "Unknown"],
    "File" -> iNBEFileKind[file],
    "PrivacyLevel" -> pl0, "Store" -> lv["Store"], "AccessLevel" -> lv["AccessLevel"], "Tier" -> tier0,
    "Cells" -> res, "Bar" -> bar|>];

(* ---- 機密の印の付いた平文のセルを、まとめて暗号化する (2026-12-20、文書 16 の 11.41 節。パレットの [スキャン]) ----
   SourceVaultNBEncDeclare[nb, "Marked"]。印は claudecode の走査 (ScanConfidentialCells) が付け直したあとのものを読む。ここでは印を増やさない。
   - 対象: 機密の印 (PL 0.5 を超える) が付いていて、ノートの保管先で段 1 か段 2 になる平文のセル。PL はセルの印の数 (iNBEMarkPL)。
     評価の出力 (Output・Print・Message・MSG・Echo) も入る。出力は出どころ Derived (宣言の印があれば Declared) の置物に、ほかは宣言 (Declared) の置物に替える。
   - 替えない: 置物・保留の置物、構造を担うセル (5.1 節)、評価が触れただけの入力 (出どころ Evaluation。D3)、印を外したセル、PL が保管先の AccessLevel 以下のセル (段 3)。
   - 印だけでは決められないもの ("Sure" -> False): 出どころの記録の無い入力 (所有者が機密にしたのか、自動の印なのか。D3・D4) と、
     元の変数をたどれない依存の出力 (機密を返す関数の出力。操作する表示のこともある。11.30.2 節の 5)。所有者が窓で「すべて」を選んだときだけ替える。
     "Confirm" -> False (窓を出さない) なら替えない。
   - 暗号化できなかった出力は、保留の置物にせず、印の付いた平文のまま残す (W3。前からある出力は、評価し直しても同じものが出るとは限らない)。
   - 鍵の組の準備ができていない段のセルには触れず、数だけを返す。返すのは数・番号・結果のコードだけ (中身は返さない) *)
$iNBEMarkedFloor = 0.5;
iNBEMarkedClass[style_String] := Which[MemberQ[$iNBEGeneratedStyles, style], "Output", MemberQ[$iNBEInputStyles, style], "Input", True, "Text"];
(* 出力セル i を作った入力が、機密を返す関数 (NBAccess に登録されたヘッド) を使っているか。その出力は操作する表示のことがある (11.30.2 節の 5)。
   入力が置物なら文が読めないので False *)
iNBEMarkedHeadOutputQ[nb_NotebookObject, i_Integer] := Module[{k = i - 1, t},
  While[k > 0 && MemberQ[$iNBEGeneratedStyles, Quiet @ Check[NBAccess`NBCellStyle[nb, k], None]], k--];
  If[k < 1 || ! MemberQ[$iNBEInputStyles, Quiet @ Check[NBAccess`NBCellStyle[nb, k], None]], Return[False]];
  t = Quiet @ Check[NBAccess`NBCellReadInputText[nb, k], None];
  StringQ[t] && TrueQ[Quiet @ Check[NBAccess`NBTextUsesConfidentialHead[t], False]]];
iNBEMarkedEntry[nb_NotebookObject, i_Integer, al_?NumericQ] := Module[{get, cc, pl, style, cur, role, class, origin, explicit, declared, traced},
  get[p_List] := Quiet @ Check[NBAccess`NBCellGetTaggingRule[nb, i, p], None];
  cc = iNBEAssoc[get[{"claudecode"}]];
  If[cc === <||>, Return[None]];
  If[StringQ[get[{"SourceVault", "NBEnc", "CellUUID"}]],
    Return[<|"CellIdx" -> i, "Kind" -> If[get[{"SourceVault", "NBEnc", "State"}] === "Pending", "Pending", "Encrypted"]|>]];
  pl = iNBEMarkPL[cc];
  If[! (NumericQ[pl] && pl > $iNBEMarkedFloor), Return[None]];
  If[Lookup[cc, "confidential", None] === False, Return[<|"CellIdx" -> i, "Kind" -> "Excluded", "Reason" -> "Unmarked"|>]];
  If[iNBETier[pl, al] === 3, Return[<|"CellIdx" -> i, "Kind" -> "Excluded", "Reason" -> "BelowStore"|>]];
  cur = Quiet @ Check[NBAccess`NBCellRead[nb, i], $Failed];
  If[Head[cur] =!= Cell, Return[<|"CellIdx" -> i, "Kind" -> "Excluded", "Reason" -> "Unreadable"|>]];
  If[iNBEDeclEmptyQ[cur], Return[None]];
  style = iNBECellStyle[cur]; class = iNBEMarkedClass[style];
  (* claudecode の知らせのセル (承認のボタンなど) は替えない *)
  If[class === "Output" && ! FreeQ[cur, "claudecode-notice"], Return[None]];
  origin = Lookup[cc, "plOrigin", None]; explicit = TrueQ[Lookup[cc, "explicitConfidential", False]];
  If[class =!= "Output",
    If[origin === "Evaluation" && ! explicit, Return[<|"CellIdx" -> i, "Kind" -> "Excluded", "Reason" -> "EvaluationOnly"|>]];
    role = Quiet @ Check[NBAccess`NBCellStructuralRole[nb, i], None];
    If[StringQ[role] || MemberQ[iNBEHeadingStyles[], style], Return[<|"CellIdx" -> i, "Kind" -> "Excluded", "Reason" -> "Structural"|>]]];
  declared = MemberQ[{"Declared", "Derived"}, origin] || explicit;
  traced = NumericQ[Lookup[cc, "privacyLevel", None]] || ! TrueQ[Lookup[cc, "dependent", False]] || NumericQ[Lookup[cc, "dependentLevel", None]];
  If[class === "Output" && traced && ! declared, traced = ! iNBEMarkedHeadOutputQ[nb, i]];
  <|"CellIdx" -> i, "Kind" -> "Candidate", "Class" -> class, "PL" -> pl, "Tier" -> iNBETier[pl, al],
    "Origin" -> If[class === "Output" && origin =!= "Declared", "Derived", "Declared"],
    "Sure" -> Switch[class, "Input", declared, "Output", declared || traced, _, True], "Cell" -> cur|>];

iNBEMarkedTierGroup[t_] := If[t === 1, $iNBEGroup, $iNBEGroup2];
iNBEMarkedClassText[es_List] := StringRiffle[
  With[{n = Count[es, e_ /; e["Class"] === #[[1]]]}, If[n > 0, #[[2]] <> " " <> ToString[n] <> " 個", Nothing]] & /@
    {{"Input", "入力"}, {"Text", "本文"}, {"Output", "出力"}}, "、"];
(* 確認の窓の文 *)
iNBEMarkedAskText[cand_List, notReady_List] := Module[{t1, t2, amb, ai, ao},
  t1 = Select[cand, #["Tier"] === 1 &]; t2 = Select[cand, #["Tier"] === 2 &];
  amb = Select[cand, ! TrueQ[#["Sure"]] &];
  ai = Count[amb, e_ /; e["Class"] === "Input"]; ao = Count[amb, e_ /; e["Class"] === "Output"];
  StringJoin[
    "このノートで機密の印が付いていて、まだ平文のセル " <> ToString[Length[cand]] <> " 個を暗号化します。\n",
    If[t1 === {}, "", "・秘匿 1 (セキュリティキーの鍵): " <> iNBEMarkedClassText[t1] <> "\n"],
    If[t2 === {}, "", "・秘匿 2 (OS の鍵。開くときにセキュリティキーは要りません): " <> iNBEMarkedClassText[t2] <> "\n"],
    If[notReady === {}, "", "ほかに、鍵の準備ができていない " <> ToString[Length[notReady]] <> " 個は、印だけのまま残します。\n"],
    If[amb === {}, "", "\nこのうち " <> ToString[Length[amb]] <> " 個は、暗号化してよいかを印だけでは決められません。\n" <>
      If[ai > 0, "・入力 " <> ToString[ai] <> " 個: 所有者が機密にしたのか、自動で付いた印なのかの記録がありません。\n", ""] <>
      If[ao > 0, "・出力 " <> ToString[ao] <> " 個: 機密を返す関数の出力か、元の変数をたどれない出力です。検索の窓のような操作する表示は、暗号化すると開くまで使えません。\n", ""]],
    "\n暗号化したセルは、バーの [開く] で表示し、表示の [編集] で直します。"]];
(* 戻り値: "All" (すべて)・"Sure" (印で決まるものだけ)・False (やめる) *)
iNBEMarkedAsk[cand_List, notReady_List] := Module[{amb = Count[cand, e_ /; ! TrueQ[e["Sure"]]], kind, r},
  kind = {"SealMarked", Length[cand], amb};
  r = If[iNBESeamQ[] && $iNBEConfirm =!= Automatic, $iNBEConfirm[kind],
    Quiet @ Check[SourceVault`Private`iSVChoiceWindow[iNBEMarkedAskText[cand, notReady],
      Join[{If[amb === 0 || amb === Length[cand], "暗号化する", "すべて暗号化する"] -> "All"},
        If[0 < amb < Length[cand], {ToString[amb] <> " 個は残す" -> "Sure"}, {}], {"やめる" -> False}],
      WindowTitle -> "SourceVault: 機密セル"], False]];
  Switch[r, "All" | "Sure", r, True, "All", _, False]];

(* 前からある出力セル 1 つ。読んだときと同じ中身のときだけ替える。元に戻すの履歴に平文を残さない (ボタンからの書き込みなので) *)
iNBESealMarkedOutput[nb_NotebookObject, e_Association, fileTime_] := Module[{idx = e["CellIdx"], cur = e["Cell"], enc, w, hist},
  hist = iNBEDeclPlainHistory[cur, fileTime];
  enc = SourceVaultNBEncEncodeCell[cur, "PrivacyLevel" -> e["PL"], "PLOrigin" -> e["Origin"]];
  If[! (AssociationQ[enc] && Lookup[enc, "Status", ""] === "Encoded"),
    Return[<|"CellIdx" -> idx, "Result" -> "NotEncrypted", "Class" -> "Output", "Tier" -> e["Tier"], "PlainSaved" -> hist,
      "Reason" -> If[FailureQ[enc], iNBEReasonTag[enc], "Other"]|>]];
  w = Quiet @ Check[NBAccess`NBCellWriteEncrypted[nb, idx, enc["Cell"], "ExpectedCell" -> cur, "DropUndo" -> True], $Failed];
  If[! (AssociationQ[w] && Lookup[w, "Status", ""] === "Written"),
    Return[<|"CellIdx" -> idx, "Result" -> "NotEncrypted", "Class" -> "Output", "Tier" -> e["Tier"], "PlainSaved" -> hist,
      "Reason" -> If[FailureQ[w], iNBEReasonTag[w], "WriteFailed"]|>]];
  iNBERemember[nb, enc["Cell"], cur, "Declare"];
  <|"CellIdx" -> idx, "Result" -> "Sealed", "Class" -> "Output", "Tier" -> e["Tier"], "KeyGroup" -> iNBEMarkedTierGroup[e["Tier"]],
    "CellUUID" -> enc["CellUUID"], "PlainSaved" -> hist, "Index" -> iNBEWriteShard[cur, enc["Cell"]]|>];
iNBESealMarkedOne[nb_NotebookObject, e_Association, fileTime_, ready_Association, al_?NumericQ] := Which[
  (* 窓を出している間にセルが替わった・番号がずれた: 触れない *)
  Quiet @ Check[NBAccess`NBCellRead[nb, e["CellIdx"]], $Failed] =!= e["Cell"],
    <|"CellIdx" -> e["CellIdx"], "Result" -> "NotEncrypted", "Class" -> e["Class"], "Tier" -> e["Tier"], "Reason" -> "ChangedCell"|>,
  e["Class"] === "Output", iNBESealMarkedOutput[nb, e, fileTime],
  True, Append[iNBEDeclareOne[nb, e["CellIdx"], e["PL"], fileTime, ready, al], "Class" -> e["Class"]]];

iNBESealMarked[nb_NotebookObject, confirm_] := Module[
  {n, es, cand, usable, notReady, target, file, fileTime, lv, ready, choice = "Sure", res = {}, cnt, nSeal, nNot, why, bar, base},
  If[KeyExistsQ[$iNBEEdits, nb], Return[iNBEFail["InEditWindow", "編集の窓のセルは、反映すると暗号化されます。ここでは替えません。"]]];
  If[! iNBESealAllowedQ[], Return[iNBEFail["NotMainLink", "機密セルの暗号化は、ボタンか FE の通常の評価からだけ行います。"]]];
  n = Quiet @ Check[NBAccess`NBInvalidateCellsCache[nb]; NBAccess`NBCellCount[nb], $Failed];
  If[! IntegerQ[n], Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  file = iNBEDeclFile[nb]; fileTime = iNBEDeclFileTime[file]; lv = iNBEStoreLevel[file];
  es = DeleteCases[iNBEMarkedEntry[nb, #, lv["AccessLevel"]] & /@ Range[n], None];
  cand = Select[es, #["Kind"] === "Candidate" &];
  ready = AssociationMap[TrueQ[Quiet @ Check[SourceVaultAtRestReadyQ[#], False]] &, $iNBEGroups];
  usable = Select[cand, TrueQ[ready[iNBEMarkedTierGroup[#["Tier"]]]] &];
  notReady = Select[cand, ! TrueQ[ready[iNBEMarkedTierGroup[#["Tier"]]]] &];
  If[usable =!= {} && TrueQ[confirm], choice = iNBEMarkedAsk[usable, notReady]];
  target = Switch[choice, "All", usable, "Sure", Select[usable, TrueQ[#["Sure"]] &], _, {}];
  res = iNBESealMarkedOne[nb, #, fileTime, ready, lv["AccessLevel"]] & /@ target;
  cnt = Counts[#["Result"] & /@ res];
  nSeal = Lookup[cnt, "Sealed", 0]; nNot = Length[res] - nSeal;
  why = Cases[res, a_ /; a["Result"] === "NotEncrypted" && a["Class"] =!= "Output" :> a["Reason"]];
  If[why =!= {}, $iNBEDeclUnsealedWhy[nb] = Last[why]];
  If[nSeal > 0, iNBETouch[nb]];
  bar = If[res =!= {} || iNBEBarPresentQ[nb], iNBEBarRefresh[nb], "NotNeeded"];
  If[res =!= {}, $SourceVaultNBEncEpoch++];
  base = <|
    "Status" -> Which[choice === False, "Kept", nSeal > 0 && nNot === 0, "Sealed", nSeal > 0, "Partial", nNot > 0, "NotEncrypted",
      cand === {}, "Nothing", usable === {}, "NotReady", True, "OnlyUnsure"],
    "Marked" -> Length[cand], "Sealed" -> nSeal, "SealedTier2" -> Count[res, a_ /; a["Result"] === "Sealed" && Lookup[a, "Tier", 1] === 2],
    "SealedOutputs" -> Count[res, a_ /; a["Result"] === "Sealed" && a["Class"] === "Output"],
    "NotEncrypted" -> nNot, "NotReady" -> Counts[#["Tier"] & /@ notReady],
    "Unsure" -> Count[usable, e_ /; ! TrueQ[e["Sure"]]], "UnsureLeft" -> If[choice === "Sure", Count[usable, e_ /; ! TrueQ[e["Sure"]]], 0],
    "Excluded" -> Counts[Cases[es, a_ /; a["Kind"] === "Excluded" :> a["Reason"]]],
    "AlreadyEncrypted" -> Count[es, a_ /; a["Kind"] === "Encrypted"], "Pending" -> Count[es, a_ /; a["Kind"] === "Pending"],
    "PlainSaved" -> Count[res, a_ /; Lookup[a, "PlainSaved", None] === "Saved"],
    "PlainUnknown" -> Count[res, a_ /; Lookup[a, "PlainSaved", None] === "Unknown"],
    "File" -> iNBEFileKind[file], "Store" -> lv["Store"], "AccessLevel" -> lv["AccessLevel"], "Cells" -> res, "Bar" -> bar|>;
  If[res =!= {},
    iNBEJournal[<|"Event" -> "MarkedSealed", "Kind" -> "Notebook", "Notebook" -> iNBENotebookId[nb], "Choice" -> choice,
      "Sealed" -> nSeal, "SealedTier2" -> base["SealedTier2"], "SealedOutputs" -> base["SealedOutputs"], "NotEncrypted" -> nNot,
      "Unsure" -> base["Unsure"], "Reasons" -> DeleteDuplicates[Cases[res, a_ /; KeyExistsQ[a, "Reason"] :> a["Reason"]]],
      "PlainSaved" -> base["PlainSaved"]|>]];
  base];

(* 平文で保存されたことがあるかの知らせ (宣言のボタンとスキャンで同じ文) *)
iNBEFileKind[file_] := Which[file === None, "None", StringContainsQ[file, "Dropbox", IgnoreCase -> True], "Dropbox", True, "Local"];
iNBEPlainHistoryLines[r_Association] := {
  If[r["PlainSaved"] > 0,
    "このうち " <> ToString[r["PlainSaved"]] <> " 個は、宣言する前に平文のまま保存されたことがあります (セルを書いた時刻がファイルの保存より前)。" <>
      If[r["File"] === "Dropbox", "Dropbox のファイルの履歴 (以前のバージョン) には平文が残っています。", "前に保存したファイルの写しには平文が残っています。"] <>
      " ほかの PC やバックアップの写しにも残っていることがあります。", Nothing],
  If[r["PlainUnknown"] > 0,
    ToString[r["PlainUnknown"]] <> " 個は、セルに編集の時刻が無いので、平文で保存されたことがあるかを確かめられませんでした。", Nothing]};

(* スキャンの結果は必ず知らせる (前のスキャンは何も出さず、何をしたか分からなかった)。やめたときだけ出さない *)
iNBEMarkedNotify[r_] := Module[{lines = {}, ex, nr, n1, t},
  If[FailureQ[r], Return[iNBENotifyFailure[r]]];
  If[! AssociationQ[r] || r["Status"] === "Kept", Return[Null]];
  ex = r["Excluded"]; nr = r["NotReady"]; t[k_] := Lookup[ex, k, 0];
  n1 = r["Sealed"] - r["SealedTier2"];
  If[r["Sealed"] > 0,
    AppendTo[lines, "機密セル " <> ToString[r["Sealed"]] <> " 個を暗号化しました (" <>
      StringRiffle[{If[n1 > 0, "秘匿 1: " <> ToString[n1] <> " 個", Nothing], If[r["SealedTier2"] > 0, "秘匿 2: " <> ToString[r["SealedTier2"]] <> " 個", Nothing]}, "、"] <>
      If[r["SealedOutputs"] > 0, "。うち評価の出力 " <> ToString[r["SealedOutputs"]] <> " 個", ""] <> ")。" <>
      If[r["File"] =!= "None", "ファイルには、保存するまで前の平文が残っています。保存すると、ファイルの中も置物になります。", ""]]];
  lines = Join[lines, iNBEPlainHistoryLines[r]];
  If[r["NotEncrypted"] > 0,
    AppendTo[lines, ToString[r["NotEncrypted"]] <> " 個は暗号化できませんでした。機密の印を付けたまま残しました。" <>
      iNBEMarkedReasonText[Last[Cases[r["Cells"], a_ /; a["Result"] =!= "Sealed" :> Lookup[a, "Reason", a["Result"]]]]]]];
  If[r["UnsureLeft"] > 0,
    AppendTo[lines, ToString[r["UnsureLeft"]] <> " 個は、暗号化してよいかを印だけでは決められないので、印だけのまま残しました。" <>
      "暗号化するときは、もう一度スキャンして [すべて暗号化する] を選ぶか、入力・本文ならセルを選んで秘匿のボタンを押してください。"]];
  If[nr =!= <||>,
    AppendTo[lines, ToString[Total[nr]] <> " 個は、" <> StringRiffle[("秘匿 " <> ToString[#]) & /@ Sort[Keys[nr]], "・"] <>
      " の鍵の準備ができていないので、印だけのまま残しました。" <> iNBEKeysText[]]];
  If[t["Structural"] > 0,
    AppendTo[lines, ToString[t["Structural"]] <> " 個は見出し・先頭のメタデータ・todo・ヘッダなので暗号化しません (要約・todo・今日の予定の取り込みが読むため)。機密の中身は本文のセルに分けてください。"]];
  If[t["EvaluationOnly"] > 0,
    AppendTo[lines, ToString[t["EvaluationOnly"]] <> " 個は、機密のデータを使って評価した入力セルです。中身が機密と宣言されたものではないので替えません。"]];
  If[t["BelowStore"] > 0,
    AppendTo[lines, ToString[t["BelowStore"]] <> " 個は、このノートの保管先 (" <> iNBEStoreText[r["Store"]] <> "、AccessLevel " <> iNBEPLText[r["AccessLevel"]] <>
      ") では秘匿 3 なので、印だけのままです。"]];
  If[t["Unmarked"] > 0,
    AppendTo[lines, ToString[t["Unmarked"]] <> " 個は、機密を解除したのに PL の数が残っています。解除のつもりなら、セルを選んで [公開 0.0] のボタンを押してください。"]];
  If[r["Marked"] === 0,
    PrependTo[lines, "暗号化していない機密セルはありません。" <>
      If[r["AlreadyEncrypted"] > 0, " (暗号化したセル " <> ToString[r["AlreadyEncrypted"]] <> " 個)", ""]]];
  If[r["Pending"] > 0,
    AppendTo[lines, "保存されていない機密セルが " <> ToString[r["Pending"]] <> " 個あります。バーの [もう一度暗号化する] を押すか、入力セルを評価し直してください。"]];
  iNBENotifyText[StringRiffle[lines, "\n\n"]]];
iNBEMarkedReasonText[r_] := Switch[r,
  "NotDeletable", "消せない設定のセルです。",
  "ChangedCell", "暗号化している間にセルが書き換えられました。もう一度スキャンしてください。",
  "WriteFailed" | "CellNotFound" | "EncodeFailed", "置物を書けませんでした。もう一度スキャンしてください。",
  "NestedPlaceholder" | "TooLarge" | "AtRestNotReady", iNBEDeclReasonText[r],
  _, "理由のコード " <> ToString[r] <> "。"];
iNBEKeysText[] := "秘匿 2 の鍵は SourceVaultEnsureClassKey[\"nbcell2\"] と SourceVaultRecoveryDrill[] で用意します (文書 16 の 11.40 節。秘匿 1 は 11 章の手順)。";

(* 結果を窓で知らせる (所有者がボタンで宣言したとき)。全部を暗号化でき、平文の保存も無ければ知らせない (置物とバーが見える) *)
iNBEChangeReasonText[r_] := Switch[r,
  "ChangedCell", "確かめている間にセルが替わりました。もう一度選んで押してください。",
  "EditWindowOpen", "そのセルの編集の窓が開いています。反映するか閉じてから、もう一度押してください。",
  "NotDecoded", "中身を開けませんでした (セキュリティキーの窓を取り消したか、復号できませんでした)。",
  "AtRestNotReady", iNBEDeclReasonText["AtRestNotReady"],
  "TooLarge", iNBEDeclReasonText["TooLarge"],
  _, "理由のコード " <> ToString[r] <> "。"];
iNBEDeclNotifyResult[r_] := Module[{lines = {}, res, refusedOut, refusedStruct, n2, tierNote = False, pl0, t0, tD, nRes, nUns, nNC},
  If[FailureQ[r], Return[iNBENotifyFailure[r]]];
  If[! AssociationQ[r] || r["Status"] === "Kept", Return[Null]];
  res = r["Cells"];
  (* 2026-12-12 (11.40 節): ボタンの段 (Dropbox のノートでの段) と、このノートの保管先での段が違えば、先に書いて必ず知らせる *)
  pl0 = Lookup[r, "PrivacyLevel", None]; t0 = Lookup[r, "Tier", None];
  If[NumericQ[pl0] && IntegerQ[t0] && (tD = iNBETier[pl0, 0.5]) =!= t0,
    tierNote = True;
    AppendTo[lines, "このノートの保管先は " <> iNBEStoreText[Lookup[r, "Store", None]] <> " (AccessLevel " <> iNBEPLText[Lookup[r, "AccessLevel", 0]] <> ") なので、" <>
      "PL " <> iNBEPLText[pl0] <> " は秘匿 " <> ToString[t0] <> " です (Dropbox のノートなら秘匿 " <> ToString[tD] <> ")。" <>
      Switch[t0, 2, "OS の鍵で暗号化します。", 3, "暗号化せず、印だけを付けます。", _, ""]]];
  If[r["Sealed"] > 0,
    n2 = Lookup[r, "SealedTier2", 0];
    AppendTo[lines, ToString[r["Sealed"]] <> " 個のセルを暗号化して置物に替えました。" <>
      If[n2 > 0, "このうち " <> ToString[n2] <> " 個は秘匿 2 (OS の鍵) で、開くときにセキュリティキーは要りません。", ""] <>
      If[r["File"] =!= "None", "ファイルには、保存するまで前の平文が残っています。保存すると、ファイルの中も置物になります。", ""]]];
  If[Lookup[r, "Marked", 0] > 0 && tierNote,
    AppendTo[lines, ToString[r["Marked"]] <> " 個のセルに PL " <> iNBEPLText[pl0] <> " の印を付けました (平文のまま)。"]];
  lines = Join[lines, iNBEPlainHistoryLines[r]];
  If[r["NotEncrypted"] > 0,
    AppendTo[lines, ToString[r["NotEncrypted"]] <> " 個は暗号化できませんでした。セルは替えず、機密の印を付けて残しました (バーに数と理由が出ます)。" <>
      iNBEDeclReasonText[Last[Cases[res, a_ /; a["Result"] === "NotEncrypted" :> a["Reason"]]]]]];
  refusedOut = Count[res, a_ /; a["Result"] === "Refused" && a["Reason"] === "OutputCell"];
  refusedStruct = Count[res, a_ /; a["Result"] === "Refused" && a["Reason"] === "StructuralCell"];
  If[refusedStruct > 0,
    AppendTo[lines, ToString[refusedStruct] <> " 個は見出し・先頭のメタデータ・todo・ヘッダなので暗号化しませんでした (要約・todo・今日の予定の取り込みが読むため)。機密の中身は本文のセルに分けて、そのセルを宣言してください。"]];
  If[refusedOut > 0,
    AppendTo[lines, ToString[refusedOut] <> " 個は評価の出力なので替えませんでした。入力のセルを秘匿 1 か秘匿 2 で宣言して評価し直すと、出力は評価の終わりに置物になります。" <>
      "機密の印の付いた今ある出力は、パレットの [スキャン] で暗号化できます。"]];
  If[r["Refused"] - refusedOut - refusedStruct > 0,
    AppendTo[lines, ToString[r["Refused"] - refusedOut - refusedStruct] <> " 個は印を付けられませんでした。"]];
  (* 暗号化したセルの PL を変えたとき (2026-12-13)。替えたことは必ず知らせる *)
  nRes = Lookup[r, "Resealed", 0]; nUns = Lookup[r, "Unsealed", 0]; nNC = Lookup[r, "NotChanged", 0];
  If[nRes > 0,
    With[{a = First[Cases[res, x_ /; x["Result"] === "Resealed"]]},
      AppendTo[lines, "暗号化したセル " <> ToString[nRes] <> " 個を " <> iNBETierText[a["Tier"], a["PL"]] <>
        " にしました (同じセルのまま、鍵を替えて暗号化し直しました)。" <>
        If[a["Tier"] === 2, "開くときにセキュリティキーは要りません。", "開くときはセキュリティキーを使います。"]]]];
  If[nUns > 0,
    AppendTo[lines, "暗号化したセル " <> ToString[nUns] <> " 個の暗号化を外して平文のセルに戻し、PL " <> iNBEPLText[pl0] <> " の印を付けました。" <>
      If[r["File"] =!= "None", "ファイルには、保存するまで前の置物が残っています。保存すると、ファイルに平文で入ります。", ""] <>
      With[{nm = Count[res, a_ /; a["Result"] === "Unsealed" && ! TrueQ[Lookup[a, "Marked", True]]]},
        If[nm > 0, "このうち " <> ToString[nm] <> " 個には印を付けられませんでした (平文に戻したセルを選んで、もう一度ボタンを押してください)。", ""]]]];
  If[nNC > 0,
    AppendTo[lines, ToString[nNC] <> " 個は PL を変えられませんでした。セルはそのままです。" <>
      iNBEChangeReasonText[Last[Cases[res, a_ /; a["Result"] === "NotChanged" :> a["Reason"]]]]]];
  If[lines === {} && r["Sealed"] + Lookup[r, "Marked", 0] + nRes + nUns === 0,
    AppendTo[lines, "替えたセルはありません (選んだセルは、もうその秘匿の区分の置物か、空のセルでした)。"]];
  (* 全部を暗号化か印にでき、平文の保存も段の違いも無ければ知らせない (置物・バー・印が見える)。PL を変えたときは知らせる *)
  If[tierNote || r["PlainSaved"] + r["PlainUnknown"] + r["NotEncrypted"] + r["Refused"] + nRes + nUns + nNC > 0 || r["Sealed"] + Lookup[r, "Marked", 0] === 0,
    iNBENotifyText[StringRiffle[lines, "\n\n"]]]];

Options[SourceVaultNBEncDeclare] = {"PrivacyLevel" -> Automatic, "Confirm" -> False, "Notify" -> False};
SourceVaultNBEncDeclare[nb_NotebookObject, which : (Automatic | "Unsealed" | "Previous" | _Integer | {___Integer}), opts : OptionsPattern[]] :=
  Module[{r = iNBEDeclare[nb, which, OptionValue["PrivacyLevel"], TrueQ[OptionValue["Confirm"]]]},
    If[TrueQ[OptionValue["Notify"]], iNBEDeclNotifyResult[r]];
    r];
(* 2026-12-20 (11.41 節): 機密の印の付いた平文のセルをまとめて。PL はセルの印で決まるので、"PrivacyLevel" は受け取らない *)
SourceVaultNBEncDeclare[nb_NotebookObject, "Marked", opts : OptionsPattern[]] :=
  Module[{r = If[OptionValue["PrivacyLevel"] === Automatic, iNBESealMarked[nb, TrueQ[OptionValue["Confirm"]]],
      iNBEFail["BadArguments", "\"Marked\" では、PL はセルの印で決まります (\"PrivacyLevel\" は渡せません)。"]]},
    If[TrueQ[OptionValue["Notify"]], iNBEMarkedNotify[r]];
    r];
SourceVaultNBEncDeclare[nb_NotebookObject, opts : OptionsPattern[]] := SourceVaultNBEncDeclare[nb, Automatic, opts];
SourceVaultNBEncDeclare[___] := iNBEFail["BadArguments",
  "SourceVaultNBEncDeclare[nb] (選んだセル)・SourceVaultNBEncDeclare[nb, セルの番号か番号の一覧]・SourceVaultNBEncDeclare[nb, \"Previous\"] (評価しているセルのすぐ上) の形で渡してください。"];

(* ---- 編集の窓のバー ---- *)
iNBEEditBarCore[ed_, e_Association] := Module[{new = e["Mode"] === "New", msg = e["Message"], line1, btns, line2},
  line1 = Row[{Style["機密セルの編集  PL " <> iNBEPLText[e["PL"]], Bold, $iNBEWarnColor],
    Style["   「" <> ToString[e["SourceTitle"]] <> "」の" <> If[new, "新しい機密セル", "機密セル"] <>
      "。この窓は保存されません (保存の操作は反映になります)。閉じると、反映していない編集は失われます。", GrayLevel[0.35]]}];
  btns = Row[Riffle[Join[{
      Button["反映", SourceVault`SourceVaultNBEncReflect[ButtonNotebook[], "Notify" -> True], Method -> "Queued"],
      Button["反映して閉じる", SourceVault`SourceVaultNBEncReflect[ButtonNotebook[], "Close" -> True, "Notify" -> True], Method -> "Queued"],
      Button["破棄", SourceVault`SourceVaultNBEncDiscard[ButtonNotebook[], "Confirm" -> True], Method -> "Queued"]},
      If[new, {}, {Button["元のセルを削除", SourceVault`SourceVaultNBEncDeleteCell[ButtonNotebook[], "Confirm" -> True, "Notify" -> True], Method -> "Queued"]}]], "  "]];
  line2 = Which[
    StringQ[msg], Style[msg, If[StringStartsQ[msg, "反映できません" | "削除できません" | "元のノートを施錠"], $iNBEWarnColor, GrayLevel[0.25]]],
    new, Style["反映すると、元のノートのカーソルの位置 (カーソルのあるセルの後ろ) に入ります。", GrayLevel[0.35]],
    True, Nothing];
  iNBEUIText[Column[{line1, btns, line2}, Spacings -> 0.3]]];

(* ------------------------------------------------------------
   NBAccess の承認の対象・機密を生むヘッド・privacy の契約
   ------------------------------------------------------------ *)
$iNBEPrivateHeads = {
  {"SourceVaultNBEncDecodeCells", 1.0, "呼び出し側が渡した置物セルを検証して復号した元の Cell 式を、Cells にそのまま載せて返す。"},
  {"SourceVaultNBEncDisplay", 1.0, "解錠の期間の中にあるセルについて、メモリの表にある復号済みの中身を、表示の式としてそのまま返す (施錠中は錠の表示だけ)。"},
  (* Inc7 の道具 (2026-12-05)。セルの中身は返さないが、機密のセルを持つノートブックのパス (名前に人の名前が入りうる) を返すので Private にした *)
  {"SourceVaultNBEncInventory", 1.0, "閉じた .nb を評価せずに読み、機密の印のあるセルの位置・スタイル・PL・大きさと、そのノートブックのパス・SHA-256 を返す。セルの中身は返さない。"},
  {"SourceVaultNBEncBackup", 1.0, "渡されたファイルを BitLocker で守られた置き場へバイト列のまま写し、目録を書く。返すのは置き場・数・大きさと、写せなかったファイルのパスだけで、中身は返さない。"},
  {"SourceVaultNBEncMigrate", 1.0, "閉じたファイルの選ばれたセルを置物に替える (既定は試し)。返すのはファイルのパスと結果のコード・数だけで、セルの中身は返さない (平文はこの関数の中で暗号化と索引の断片に使うだけ)。"},
  {"SourceVaultNBEncVerifyMigration", 1.0, "移行したファイルの置物を復号してバックアップの元のセルと比べる。返すのはファイルのパスと一致・不一致の数だけで、復号した中身は返さない。"},
  {"SourceVaultNBEncRestore", 1.0, "移行したファイルをバックアップの写しで置き換える。返すのはファイルのパスと状態・数だけ。"},
  (* 振り分けの一覧を別のカーネルで作る道具と View (2026-12-05) *)
  {"SourceVaultNBEncInventoryLoad", 1.0, "別のカーネルが作った振り分けの一覧 (ノートブックのパス・SHA-256・機密の印のあるセルの位置・スタイル・PL・大きさ) を返す。セルの中身は入っていない。"},
  {"SourceVaultNBEncInventoryView", 1.0, "振り分けの一覧を表に描く。ノートブックの名前とフォルダが見える。セルの中身は描かない。"},
  {"SourceVaultNBEncInventorySelection", 1.0, "View で保存した選択 (ノートブックのパス・SHA-256・セルの位置) を返す。セルの中身は入っていない。"},
  (* 2026-12-12: 移行の記録から、移したノートブックのパスを返す。セルの中身は返さないが、パスを返すので Private にした *)
  {"SourceVaultNBEncMigratedFiles", 1.0, "バックアップの置き場の移行の記録から、移したノートブックのパスの一覧を返す。セルの中身・ハッシュは返さない。"},
  (* Doctor の検出 (2026-12-05)。セルの中身は返さないが、ノートブックのパスを返すので Private にした *)
  {"SourceVaultNBEncDoctorScan", 1.0, "閉じた .nb を評価せずに読み、段 1 の平文セル・確かめに通らない置物・保留の置物の位置 (ノートブックのパスと CellPath)・理由のコード・CellUUID と数を返す。セルの中身は返さない。"},
  {"SourceVaultNBEncDoctorReport", 1.0, "最後に調べた結果 (手元の cache.json) のうち、見つけたことのあるファイルのパスとセルの位置・理由のコード・CellUUID と数を返す。セルの中身は返さない。"},
  (* 鍵の版の切り替え (2026-12-08)。セルの中身は返さないが、ノートブックのパスを返すので Private にした *)
  {"SourceVaultNBEncRekey", 1.0, "古い版の鍵で暗号化した置物を復号して、今の版で暗号化し直す (既定は試し)。返すのはファイルのパスと結果のコード・数・鍵の版だけで、セルの中身は返さない (平文はこの関数の中で暗号化し直すのと索引の断片に使うだけ)。"},
  (* 古い版の鍵を外す (2026-12-09)。復号はしないが、写しの要るノートブックのパス (NeedBackup) を返すので Private にした *)
  {"SourceVaultNBEncPurgeOldKeys", 1.0, "鍵の組 nbcell・nbindex の退役した版を、Doctor の走査の結果と索引の見出しで版ごとに数えてから外す (既定は試し)。復号しない。返すのは組・版・数・理由のコードと、写しの要るノートブックのパス (NeedBackup) だけで、セルの中身は返さない。"},
  (* Inc5 (2026-12-09) *)
  {"SourceVaultNBEncRun", 1.0, "Input の置物の中身 (メモリの表にある復号済みの式) を評価して、最後の式の値をそのまま返す。値は段 1 の中身から作られる。"},
  {"SourceVaultNBEncSourceDirectory", 1.0, "評価しているノートブック (編集の窓なら元のノート) のフォルダのパスを返す (名前に人の名前が入りうる)。セルの中身は返さない。"}};

Quiet @ Check[
  NBAccess`NBRegisterApprovalHeads[{"SourceVaultNBEncDecodeCells", "SourceVaultNBEncDisplay",
    (* Inc5: 段 1 の式を評価する口と、元のノートの置物を消す口。モデルの提案コードが黙って呼ばない *)
    "SourceVaultNBEncRun", "SourceVaultNBEncDeleteCell",
    (* Inc5b: 所有者のセルをその場で暗号化して置物に替える口。モデルの提案コードが黙って呼ばない *)
    "SourceVaultNBEncDeclare"}],
  Null];
(* Inc4 (2026-12-09): 評価の出力を置物に替える切り替え。守りを決める設定なので承認の要る記号に入れる *)
Quiet @ Check[
  If[Length[DownValues[NBAccess`NBRegisterApprovalSetSymbols]] > 0,
    NBAccess`NBRegisterApprovalSetSymbols[{"$SourceVaultNBEncReplaceOutputs"}]],
  Null];

iNBERegisterPrivacyContracts[] := Quiet @ Check[
  If[Length[DownValues[SourceVault`SourceVaultRegisterPrivacyContract]] > 0,
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Private", "Exit" -> "Head", "Sources" -> {"notebook"}, "Module" -> "SourceVault_nbenc.wl", "Note" -> Last[#]|>] &,
      $iNBEPrivateHeads];
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Internal", "Module" -> "SourceVault_nbenc.wl", "NoDataFlow" -> Last[#]|>] &,
      {{"SourceVaultNBEncEncodeCell", "呼び出し側が渡したセルを暗号化して置物を返す。セルの中身は戻り値に平文で出ない。平文で出るのはスキーマ (種類・行と列の数・列名・代入する記号の名前・大きさ) と所有者の書いた説明だけで、スキーマは所有者の決定 (文書 16 の D6) で PL 0.3 とした。\"Schema\" -> None で消せる。"},
       {"SourceVaultNBEncVerifyCell", "置物の形・暗号文のハッシュ・MAC・見出しとの食い違いを確かめる。復号しない。返すのは合否・CellUUID・理由のコードと、暗号文の見出し (鍵の組・版・段・PL・出どころ・長さ・時刻) だけ。"},
       {"SourceVaultNBEncPlaceholderQ", "TaggingRules の形だけを見て真偽を返す。復号しない。"},
       {"SourceVaultNBEncPendingCell", "呼び出し側が渡したセルから保留の置物を作って返す。セルの中身は戻り値に入らない (暗号文も入らない)。平文で出るのは、スキーマ (種類・行と列の数・列名・大きさ)・所有者の書いた説明・暗号化できなかった理由の種類の名前だけで、スキーマは所有者の決定 (文書 16 の D6) で PL 0.3 とした。\"Schema\" -> None で消せる。保管先は読まない。"},
       {"SourceVaultNBEncPendingQ", "TaggingRules の形だけを見て真偽を返す。復号しない。"},
       {"SourceVaultNBEncCellInfo", "置物の TaggingRules に平文で書いてある情報 (CellUUID・鍵の組・版・PL・出どころ・スキーマ・説明・時刻・暗号文のハッシュと大きさ) を返す。復号せず、暗号文そのものも返さない。"},
       {"SourceVaultNBEncSchema", "呼び出し側が渡したセル・値から、種類・行と列の数・列名・代入する記号の名前・大きさだけを取り出す。値や文は返さない。保管先は読まない。"},
       {"SourceVaultNBEncFileCells", "閉じた .nb の置物セルについて、TaggingRules に平文で書いてある情報だけを返す。復号しない。ノートブックのほかのセルの中身は返さない (\"IncludeCells\" -> True で付くのも置物の暗号文だけ)。"},
       {"SourceVaultNBEncUnlock", "開いているノートブックの置物セルを復号して、このカーネルのメモリの表に入れる (窓 1 回 + PIN + タッチ 1 回)。戻り値は状態と数だけで、復号した中身は戻り値に入らない。中身を読めるのは SourceVaultNBEncDisplay (Private) だけ。"},
       {"SourceVaultNBEncLock", "解錠の期間を終わらせて、メモリの表から中身を消す。戻り値は状態と数だけ。"},
       {"SourceVaultNBEncStatus", "解錠しているノートブックの数・セルの数・残りの時間を返す。セルの中身・暗号文・ノートブックの名前は返さない (身元はパスのハッシュの先頭と NotebookObject)。"},
       {"SourceVaultNBEncInstallBar", "ノートブックの DockedCells にバーを置く・外す。読むのは置物の TaggingRules の小さい項目 (CellUUID・ハッシュ・状態) だけで、戻り値は状態と数だけ。"},
       {"SourceVaultNBEncBarDisplay", "バーの表示。置物の数・表示中の数・保存されていない数と、ボタンだけを返す。セルの中身は返さない。"},
       {"SourceVaultNBEncInventoryStart", "別のカーネルを起こして振り分けの一覧を作り始める。戻り値は状態・JobId・根の数・次の手だけで、パスとセルの中身は返さない。"},
       {"SourceVaultNBEncInventoryStatus", "別のカーネルの進み (読んだ冊数・全体)・状態・数の合計・次の手を返す。パスとセルの中身は返さない。"},
       {"SourceVaultNBEncInventoryCancel", "作っている最中の別のカーネルを止める。戻り値は状態と JobId だけ。"},
       (* 全部の写し (2026-12-12、文書 16 の 11.34 節) *)
       {"SourceVaultNBEncBackupStart", "別のカーネルを起こして、所有者が渡した BitLocker で守られた置き場へ .nb のバイト列を写し始める (D11)。戻り値は状態・JobId・根の数・所有者が渡した置き場・次の手だけで、ノートブックのパスとセルの中身は返さない。"},
       {"SourceVaultNBEncBackupStatus", "写しの回の進み (写した冊数・全体)・状態・数の合計・理由ごとの数・次の手を返す。ノートブックのパスとセルの中身は返さない。"},
       {"SourceVaultNBEncBackupCancel", "写している最中の別のカーネルを止める。戻り値は状態と JobId だけ。"},
       {"SourceVaultNBEncDoctorScanStart", "別のカーネルを起こして Doctor の検出を始める。戻り値は状態・JobId・根の数・次の手だけで、パスとセルの中身は返さない。"},
       {"SourceVaultNBEncDoctorStatus", "Doctor の検出の結果を数だけで返す (段 1 の平文セル・確かめに通らない置物・保留の置物の数、理由のコード、調べた時刻、別のカーネルの様子)。パスとセルの中身は返さない。"},
       {"$SourceVaultNBEncDoctorAutoScan", "設定値。SystemDoctor の検査が走査を自動で起こすかどうか。"},
       (* Inc4 (2026-12-09) *)
       {"SourceVaultNBEncSealOutputCell", "開いているノートブックの評価の出力セルを置物・保留の置物に替え、中身をこのカーネルのメモリの表に入れる。戻り値は状態・種類・CellUUID・理由のコードだけで、セルの中身は返さない。"},
       {"SourceVaultNBEncRetryPending", "保留の置物を、メモリの表にある中身で暗号化して普通の置物に替える。戻り値は数と理由のコードだけで、セルの中身は返さない。"},
       (* Inc5 (2026-12-09) *)
       {"SourceVaultNBEncEdit", "解錠した置物の中身を、ファイルを持たない編集の窓 (FE の窓。保存できない) に置く。戻り値は状態・編集の窓の NotebookObject・CellUUID だけで、セルの中身は返さない。"},
       {"SourceVaultNBEncNewCell", "空の編集の窓を開く。戻り値は状態と編集の窓の NotebookObject だけ。"},
       {"SourceVaultNBEncReflect", "編集の窓のセルを暗号化して、元のノート (かそのファイル) の置物を替える・挿す。戻り値は状態・CellUUID・索引の断片の結果のコードだけで、セルの中身は返さない。"},
       {"SourceVaultNBEncDiscard", "編集の窓を反映せずに閉じる。戻り値は状態だけ。"},
       {"SourceVaultNBEncDeleteCell", "編集の窓の元の置物を元のノートから消し、窓を閉じる。戻り値は状態と CellUUID だけ。"},
       (* Inc5b (2026-12-09) *)
       {"SourceVaultNBEncDeclare", "開いているノートブックの選んだ平文のセルを、その場で暗号化した置物に替える (暗号化できなければ宣言の印を付けて残す)。段 3・公開の PL では印だけを付ける。戻り値は数・結果のコード・セルの番号・CellUUID・保管先の種類と AccessLevel だけで、セルの中身は返さない。"},
       {"$SourceVaultNBEncReplaceOutputs", "設定値。評価の終わりに、段 1 の評価の出力と、段 2 の置物の入力の出力を置物に替えるかどうか。"},
       {"$SourceVaultNBEncEpoch", "表示が追う数。データは入らない。"},
       {"$SourceVaultNBEncDisplayMaxBytes", "設定値。解錠したセルをすぐに描く大きさの上限。"},
       {"$SourceVaultNBEncMaxBytes", "設定値。1 つのセルの中身の上限のバイト数。"}}]],
  Null];
iNBERegisterPrivacyContracts[];

iNBERegisterConfidentialHeads[] := Quiet @ Check[
  If[Length[DownValues[NBAccess`NBRegisterConfidentialHead]] > 0,
    Scan[NBAccess`NBRegisterConfidentialHead[#[[1]], #[[2]]] &, $iNBEPrivateHeads]],
  Null];
iNBERegisterConfidentialHeads[];

End[];
EndPackage[];
