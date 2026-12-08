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

   原則 (文書 16 の 4 章)
     N1  ファイルを持つノートブックの式に、段 1 の平文を置かない。置くのは置物 (暗号文とスキーマ) だけ。
     鍵は持ち続けない。復号した中身は、解錠の期間の間だけカーネルのメモリの表に持つ (ファイルにもノートブックの式にも置かない)。

   置物セル (5.2 節)
     Cell[BoxData[TemplateBox[{uuid, 見出し, 表示の手がかり}, "SourceVaultEncryptedCell", DisplayFunction -> …]], 元のスタイル,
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
  "対象は PL 0.95 以上で、出どころが Declared か Derived のセルだけ (文書 16 の D4)。見出しのセルと、すでに置物のセルは断る。" <>
  "鍵の組 nbcell の準備ができていなければ Failure で、次の手を返す (平文のまま置物にする道は無い)。" <>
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
  "戻り値は <|\"Status\" -> \"Unlocked\" | \"Partial\" | \"AlreadyUnlocked\" | \"NoEncryptedCells\", \"Cells\", \"Decoded\", \"Failed\", \"Pending\", \"PendingLost\", \"ExpiresInSeconds\"|> か Failure (中身は返さない)。" <>
  "オプション: \"AskAgain\" -> True (この評価で 1 度取り消したあとにもう一度尋ねる)、\"Notify\" -> True (開けなかった理由を窓で知らせる。ボタン用)。";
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
  "戻り値は <|\"Status\" -> \"OK\", \"Files\" -> {<|\"Path\", \"SHA256\", \"Bytes\", \"NotebookPrivate\", \"Candidates\", \"Excluded\", \"Encrypted\", \"Pending\"|>..}, \"Totals\", \"Skipped\"|>。" <>
  "印の無いファイルは式にせず、\"Files\" に入れない。この戻り値 (か、\"Files\" を所有者が選んで減らしたもの) を SourceVaultNBEncMigrate に渡す。オプション: \"MaxFiles\"。";
SourceVaultNBEncBackup::usage =
  "SourceVaultNBEncBackup[{ファイル..}, \"Destination\" -> フォルダ] は、既存のファイルを暗号化する前のバックアップを取る (文書 16 の D11)。" <>
  "置き場は BitLocker で守られた、ファイルとは別のドライブ (USB) でなければならない (System.Volume.BitLockerProtection が 1。ロック中・BitLocker なし・同じドライブは断る)。" <>
  "フォルダの下に <時刻> のフォルダを作り、ファイルのバイト列をそのまま写し、写しを読み直して SHA-256 を確かめ、目録 MANIFEST.json (元のパス・写しの場所・SHA-256) と、その自己ハッシュを書く。" <>
  "戻り値は <|\"Status\" -> \"Done\" | \"Partial\", \"Stamp\", \"Directory\", \"Files\", \"Bytes\", \"Failed\" -> {<|\"Path\", \"Reason\"|>..}, \"BitLockerProtection\"|> か Failure。" <>
  "SourceVaultNBEncInventory の戻り値を渡すと、候補のあるファイルだけを写す。";
SourceVaultNBEncMigrate::usage =
  "SourceVaultNBEncMigrate[一覧, \"Backup\" -> フォルダ] は、振り分けの一覧 (SourceVaultNBEncInventory の戻り値か、<|\"Path\", \"SHA256\", \"Cells\" -> {CellPath..}|> の一覧) のセルを、閉じたファイルの中で置物 (暗号化したセル) に替える (文書 16 の Inc7)。" <>
  "既定は試し (\"DryRun\" -> True): ファイルは変えず、ファイルごとに移せるか・バックアップの確かめに通るかを返す。" <>
  "本番 (\"DryRun\" -> False) は、所有者の FE で評価し、鍵の組 nbcell の準備ができていて、\"Backup\" の置き場が BitLocker で守られ (解錠済み)、" <>
  "ファイルの今の SHA-256 が、バックアップの目録と写しの両方と一致するファイルだけを書き換える (D11。この確かめを外す道は無い)。FE で開いているファイルは書き換えない。" <>
  "書いたあと置物を鍵なしで確かめ、合わなければバックアップの写しで戻す。移行の記録 (パス・ハッシュ・CellUUID) はバックアップの置き場の MIGRATED.jsonl に書く。" <>
  "\"Index\" -> Automatic (既定) は、鍵の組 nbindex の準備ができていれば、移したセルの索引の断片も書く。戻り値は数と、ファイルごとの結果 (セルの中身は入らない)。オプション: \"MaxFiles\"。";
SourceVaultNBEncVerifyMigration::usage =
  "SourceVaultNBEncVerifyMigration[{ファイル..}, \"Backup\" -> フォルダ] は、移行したファイルの置物をまとめて復号し (窓 1 回 + PIN + タッチ 1 回)、バックアップの写しの元のセルと比べる。" <>
  "戻り値は <|\"Status\" -> \"Verified\" | \"Problems\", \"Files\", \"Cells\" -> <|\"Match\", \"Mismatch\", ..|>, \"PerFile\"|> (数だけ。中身は返さない)。";
SourceVaultNBEncRestore::usage =
  "SourceVaultNBEncRestore[ファイル, \"Backup\" -> フォルダ] は、移行したファイルをバックアップの写し (移行の前の平文) で置き換えて戻す。" <>
  "移行のあとで変わっていないファイル (今の SHA-256 が移行の記録と一致する) だけを戻す。既定は試し (\"DryRun\" -> True)。FE で開いているファイルは戻さない。" <>
  "戻すと、機密セルは平文でファイルに戻る (同期フォルダにも上がる)。";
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
  "[選んだものを保存して、次の式を出す] で選択を保存し、その下にバックアップ (SourceVaultNBEncBackup) と移行の試し (SourceVaultNBEncMigrate) の式のセルを置く。" <>
  "SourceVaultNBEncInventoryView[一覧] は、SourceVaultNBEncInventory・SourceVaultNBEncInventoryLoad の戻り値を出す。SourceVaultNBEncInventoryView[JobId] はその回。";
SourceVaultNBEncInventorySelection::usage =
  "SourceVaultNBEncInventorySelection[\"JobId\"] は、振り分けの View で保存した選択を、SourceVaultNBEncBackup・SourceVaultNBEncMigrate・SourceVaultNBEncVerifyMigration に渡せる一覧の形" <>
  " (<|\"Status\" -> \"OK\", \"Files\" -> {<|\"Path\", \"SHA256\", \"Candidates\" -> {<|\"CellPath\"|>..}|>..}, \"Totals\"|>) で返す。View の [選んだものを保存して、次の式を出す] が置く式から使う。";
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
$SourceVaultNBEncDoctorAutoScan::usage =
  "$SourceVaultNBEncDoctorAutoScan (既定 True) が True なら、SystemDoctor の検査 \"NBEnc\" が、結果が 1 日より古いときに FE につながったカーネルから SourceVaultNBEncDoctorScanStart を 1 回起こす" <>
  " (ライセンスの席が 2 つ以上空いているときだけ。起こしたら 6 時間は起こさない)。まだ 1 度も調べていない (結果が無い) ときは起こさない (最初の走査は所有者が始める)。False なら起こさない (結果を読むだけ)。";

Begin["`NBEncPrivate`"];

$iNBEGroup = "nbcell";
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

$iNBEInputStyles = {"Input", "Code"};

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
   置物かどうか・中身は TaggingRules で決まり、この手がかりが決めるのは「何を表示するか」だけ *)
iNBEPlaceholderBoxes[uuid_String, label_String, hint_String] := TemplateBox[{uuid, label, hint}, $iNBETemplateTag,
  DisplayFunction -> (FrameBox[RowBox[{#2, "  ",
      DynamicBox[ToBoxes[SourceVault`SourceVaultNBEncDisplay[#1, #3], StandardForm], TrackedSymbols :> {SourceVault`$SourceVaultNBEncEpoch}]}]] &)];

iNBEHintOfDigest[d_String] := If[StringMatchQ[d, RegularExpression["sha256:[0-9a-f]{64}"]], StringTake[d, {8, 23}], "0000000000000000"];
iNBEHintOfDigest[_] := "0000000000000000";
iNBEHintOfRec[e_Association] := Which[
  iNBEPlaceholderRawQ[e], iNBEHintOfDigest[Lookup[e, "PayloadDigest", None]],
  iNBEPendingRawQ[e], "Pending:" <> With[{r = Lookup[e, "PendingReason", None]}, If[iNBEReasonTagQ[r], r, "Other"]],
  True, "0000000000000000"];
iNBEHintQ[h_String] := StringMatchQ[h, RegularExpression["[0-9a-f]{16}"]] || (StringStartsQ[h, "Pending:"] && iNBEReasonTagQ[StringDrop[h, 8]]);
iNBEHintQ[_] := False;

iNBEStaticLabel[pl_] := "暗号化セル PL " <> iNBEPLText[pl];
(* 保留の置物の静的な見出し。SourceVault を読み込んでいない環境でも、保存されていないことが読める *)
iNBEPendingStaticLabel[pl_] := "保存されていない機密セル PL " <> iNBEPLText[pl];

$iNBEGeneratedStyles = {"Output", "Print", "Message", "MSG", "Echo"};

iNBEBuildPlaceholder[rec_Association, times_List : {}] := Module[
  {pl = rec["PrivacyLevel"], origin = rec["PLOrigin"], style = rec["OriginalStyle"], pending = iNBEPendingRawQ[rec], extra},
  extra = Join[
    If[origin === "Declared", {Deletable -> False}, {}],
    (* 評価が作った出力は、同じ入力の再評価で上書きされる形を保つ (U7。Inc0 の結果で確定する) *)
    If[origin === "Derived" && MemberQ[$iNBEGeneratedStyles, style], {GeneratedCell -> True, CellAutoOverwrite -> True}, {}],
    (* 編集の時刻 (9.4 節)。無ければ、オプションそのものを付けない *)
    If[times === {}, {}, {CellChangeTimes -> times}]];
  Cell[BoxData[iNBEPlaceholderBoxes[rec["CellUUID"], If[pending, iNBEPendingStaticLabel[pl], iNBEStaticLabel[pl]], iNBEHintOfRec[rec]]], style,
    (* 目印は探すためのもの。保留の置物にも置物の目印を付け (今ある読み手が 1 回の問い合わせで拾える)、保留の目印を足す *)
    CellTags -> If[pending, {$iNBECellTag, $iNBEPendingCellTag}, {$iNBECellTag}], Editable -> False, Sequence @@ extra,
    TaggingRules -> <|
      "claudecode" -> <|"privacyLevel" -> pl, "confidential" -> True, "plOrigin" -> origin|>,
      "SourceVault" -> <|"NBEnc" -> rec|>|>]];

Options[SourceVaultNBEncEncodeCell] = {"PrivacyLevel" -> Automatic, "PLOrigin" -> Automatic, "Label" -> Automatic, "Schema" -> Automatic,
  "Value" -> None, "Replacing" -> None, "PreviousCell" -> None};

SourceVaultNBEncEncodeCell[cell_Cell, OptionsPattern[]] := Module[
  {pl = OptionValue["PrivacyLevel"], origin = OptionValue["PLOrigin"], label = OptionValue["Label"], schemaOpt = OptionValue["Schema"],
   value = OptionValue["Value"], old = OptionValue["Replacing"], prev = OptionValue["PreviousCell"],
   oe = <||>, uuid, created, now, style, bytes, enc, schema, rec, ph, chk, same, times, oldTimes},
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
    Return[iNBEFail["BadArguments", "\"PrivacyLevel\" に 0.95〜1 の数を渡してください。"]]];
  pl = N[pl];
  If[pl < 0.95,
    Return[iNBEFail["NotTier1", "PL " <> iNBEPLText[pl] <> " のセルは暗号化の対象ではありません。今の対象は PL 0.95 以上 (セキュリティキーの段) だけです。" <>
      "0.95 未満のセルは、今までどおり機密の印 (NBMarkCellConfidential) で扱ってください。", <|"PrivacyLevel" -> pl|>]]];
  If[! MemberQ[{"Declared", "Derived"}, origin],
    Return[iNBEFail["OriginRequired", "\"PLOrigin\" に \"Declared\" (所有者がこのセルに宣言した) か \"Derived\" (段 1 のデータに触れた評価の出力) を渡してください。" <>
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
  enc = SourceVaultAtRestEncodeBytes[bytes, $iNBEGroup, $iNBEGroup <> "/" <> uuid,
    "PL" -> pl, "PLProvenance" -> origin, "ClassId" -> "NotebookCell", "MediaType" -> $iNBEMediaType];
  If[! AssociationQ[enc] || Lookup[enc, "Status", ""] =!= "Encrypted",
    Return[If[FailureQ[enc], enc, iNBEFail["EncodeFailed", "暗号化できませんでした。セルは変えていません。"]]]];
  schema = If[schemaOpt === None, None, iNBESchemaChecked[cell, value, bytes]];
  now = iNBENowUTC[];
  created = With[{t = Lookup[oe, "CreatedAt", None]}, If[StringQ[t], t, now]];
  rec = <|"SchemaVersion" -> $iNBESchemaVersion, "CellUUID" -> uuid, "KeyGroup" -> $iNBEGroup, "KeyVersion" -> enc["KeyVersion"],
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
    Return[iNBEFail["OriginRequired", "保留の置物にできるのは、出どころが \"Derived\" (段 1 のデータに触れた評価の出力) のセルだけです。"]]];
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

(* 形と暗号文のハッシュ (MAC の鍵が要らない所)。<|"Bytes", "UUID", "Findings"|> *)
iNBEStructure[c_Cell] := Module[{e = iNBERaw[c], f = {}, uuid, bytes},
  uuid = Lookup[e, "CellUUID", None];
  If[! iNBEUUIDQ[uuid], AppendTo[f, iNBEFinding["BadCellUUID", "CellUUID の形が正しくありません。"]]];
  If[Lookup[e, "SchemaVersion", None] =!= $iNBESchemaVersion,
    AppendTo[f, iNBEFinding["UnknownSchemaVersion", "この版の SourceVault が知らない置物の版です。SourceVault を新しくしてから開いてください。"]]];
  If[Lookup[e, "KeyGroup", None] =!= $iNBEGroup, AppendTo[f, iNBEFinding["KeyGroupMismatch", "鍵の組が nbcell ではありません。"]]];
  bytes = iNBEPayloadBytes[e];
  If[! ByteArrayQ[bytes],
    AppendTo[f, iNBEFinding["BadPayload", "暗号文を Base64 から戻せません。"]],
    If[Lookup[e, "PayloadDigest", None] =!= iNBEDigest[bytes],
      AppendTo[f, iNBEFinding["DigestMismatch", "暗号文のハッシュが、置物に書かれた値と合いません。"]]]];
  <|"Bytes" -> bytes, "UUID" -> uuid, "Findings" -> f|>];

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
  v = SourceVaultAtRestVerifyBytes[st["Bytes"], $iNBEGroup <> "/" <> st["UUID"]];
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
    r = SourceVaultAtRestDecodeBytes[Lookup[sts, "Bytes"], ($iNBEGroup <> "/" <> #) & /@ Lookup[sts, "UUID"],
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
  held = Quiet @ Check[ToExpression[text, InputForm, HoldComplete], $Failed];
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
If[! ValueQ[$iNBESweepTask], $iNBESweepTask = None];
If[! ValueQ[$iNBELastTickAt], $iNBELastTickAt = None];
(* 試験 (Memory の鍵ストア) だけが使う継ぎ目: 時計のずれ・知らせの窓・確認の窓 *)
If[! ValueQ[$iNBETestClockSkew], $iNBETestClockSkew = 0];
If[! ValueQ[$iNBENotify], $iNBENotify = Automatic];
If[! ValueQ[$iNBEConfirm], $iNBEConfirm = Automatic];
$iNBESessionCaps = <|"MaxSeconds" -> 7200, "IdleSeconds" -> 1800|>;   (* 2026-12-04 所有者の決定 D8 (文書 13 の 14.1 節の決定 2 と同じ数字) *)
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
  (* 閉じたノートブックの数 (バーの表示用) を残さない *)
  If[TrueQ[probeQ] && open === None && AnyTrue[Keys[$iNBEBarState], MatchQ[#, _NotebookObject] &], open = Quiet @ Check[Notebooks[], $Failed]];
  If[ListQ[open], $iNBEBarState = KeySelect[$iNBEBarState, ! MatchQ[#, _NotebookObject] || MemberQ[open, #] &]];
  iNBEDisarmSweep[];
  closed];

(* タスクの入口。回る間隔が大きく空いたら (スリープか、カーネルが止まっていた)、確かめずに全部閉じる *)
iNBESweepTick[] := Module[{now = iNBENowAbs[], gap},
  gap = NumericQ[$iNBELastTickAt] && now - $iNBELastTickAt > $iNBESweepGapSeconds;
  $iNBELastTickAt = now;
  If[gap, Scan[iNBESessionClose[#, "Suspended"] &, Keys[$iNBESessions]], iNBESweep[False]];];

iNBEArmSweep[] := If[TrueQ[$Notebooks] && ! iNBESeamQ[] && $iNBESweepTask === None && Length[$iNBESessions] > 0,
  $iNBELastTickAt = iNBENowAbs[];
  $iNBESweepTask = Quiet @ Check[SessionSubmit[ScheduledTask[Quiet @ Check[iNBESweepTick[], Null], $iNBESweepSeconds]], None]];
iNBEDisarmSweep[] := If[Length[$iNBESessions] === 0 && $iNBESweepTask =!= None,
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
iNBEMemPut[key_, ph_Cell, content_Cell] := Module[{k = iNBEMemKeyOfCell[ph], old},
  old = Lookup[$iNBEMem, k, None];
  $iNBEMem[k] = <|"Cell" -> content, "Kind" -> If[SourceVaultNBEncPendingQ[ph], "Pending", "Decoded"],
    "Notebooks" -> Union[If[AssociationQ[old], old["Notebooks"], {}], {key}], "Bytes" -> ByteCount[content], "At" -> iNBENowAbs[]|>;
  k];
iNBEMemAddOwner[k_String, key_] := With[{e = Lookup[$iNBEMem, k, None]},
  If[AssociationQ[e] && ! MemberQ[e["Notebooks"], key], $iNBEMem[k] = Append[e, "Notebooks" -> Append[e["Notebooks"], key]]];];

(* 評価が作った中身を表に入れる入口 (Inc4 の評価の終わりが使う): セキュリティキーは要らない (カーネルが今作った中身)。
   期間が無ければ作る ("Evaluation")。ph は、その中身の代わりにノートブックに置く置物・保留の置物 *)
iNBERemember[key_, ph_Cell, content_Cell] := Module[{st},
  If[! iNBEKeyQ[key] || ! (SourceVaultNBEncPlaceholderQ[ph] || SourceVaultNBEncPendingQ[ph]), Return[$Failed]];
  st = iNBESessionEnsure[key, "Evaluation", Null];
  iNBEMemPut[key, ph, content];
  If[st === "Opened",
    iNBEJournal[<|"Event" -> "Opened", "Kind" -> "Notebook", "Method" -> "Evaluation", "Notebook" -> $iNBESessions[key]["Id"], "Cells" -> 1|>]];
  $SourceVaultNBEncEpoch++;
  iNBEArmSweep[];
  iNBEMemKeyOfCell[ph]];

(* 解錠の核 (FE に依らない): cells はそのノートブックの置物・保留の置物の Cell 式 *)
iNBEUnlockCells[key_, cells_List, desc_, askAgain_ : False] := Module[
  {phs, pend, lost, need, have, r, out, firstFail, st, fresh, method},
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
  <|"Status" -> If[r["Failed"] === 0, "Unlocked", "Partial"], "Cells" -> Length[phs], "Decoded" -> r["Decoded"], "Failed" -> r["Failed"],
    "Reasons" -> r["Reasons"], "Pending" -> Length[pend], "PendingLost" -> lost, "Method" -> method,
    "ExpiresInSeconds" -> iNBESessionInfo[key]["ExpiresInSeconds"]|>];

iNBELockKey[key_, confirm_ : False] := Module[{mine, nDec, nPend},
  If[! AssociationQ[Lookup[$iNBESessions, key, None]], Return[<|"Status" -> "NotUnlocked", "Cells" -> 0, "PendingDropped" -> 0|>]];
  mine = iNBEMemOwned[key];
  nDec = Count[mine, e_ /; e["Kind"] === "Decoded"]; nPend = Count[mine, e_ /; e["Kind"] === "Pending"];
  (* 保留の置物の中身は、施錠すると消える (ファイルに無い)。バーのボタンからは、消す前に尋ねる *)
  If[TrueQ[confirm] && nPend > 0 && ! iNBEConfirmDrop[nPend], Return[<|"Status" -> "Kept", "Cells" -> nDec, "Pending" -> nPend|>]];
  iNBESessionClose[key, "Owner"];
  <|"Status" -> "Locked", "Cells" -> nDec, "PendingDropped" -> nPend|>];

iNBEConfirmDrop[n_Integer] := If[iNBESeamQ[] && $iNBEConfirm =!= Automatic, TrueQ[$iNBEConfirm[n]],
  TrueQ[Quiet @ Check[ChoiceDialog[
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

iNBESetBarState[key_, st_Association] := If[Lookup[$iNBEBarState, key, None] =!= st, $iNBEBarState[key] = st; $SourceVaultNBEncEpoch++;];

(* ------------------------------------------------------------
   解錠・施錠・状態 (公開の入口)
   ------------------------------------------------------------ *)
Options[SourceVaultNBEncUnlock] = {"AskAgain" -> False, "Notify" -> False};
SourceVaultNBEncUnlock[nb_NotebookObject, OptionsPattern[]] := Module[{cells, n, r},
  cells = iNBENotebookTagged[nb];
  If[cells === $Failed,
    r = iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"],
    n = Count[cells, _?SourceVaultNBEncPlaceholderQ];
    r = iNBEUnlockCells[nb, cells, "ノートブック「" <> iNBENotebookTitle[nb] <> "」の機密セル " <> ToString[n] <> " 個", OptionValue["AskAgain"]];
    iNBESetBarState[nb, <|"Encrypted" -> n, "Pending" -> Count[cells, _?SourceVaultNBEncPendingQ]|>]];
  If[TrueQ[OptionValue["Notify"]], iNBENotifyResult[r]];
  r];
SourceVaultNBEncUnlock[___] := iNBEFail["BadArguments", "SourceVaultNBEncUnlock[nb] の形で、開いているノートブックを渡してください。"];

Options[SourceVaultNBEncLock] = {"Confirm" -> False};
SourceVaultNBEncLock[OptionsPattern[]] := Module[{rs = iNBELockKey[#, OptionValue["Confirm"]] & /@ Keys[$iNBESessions]},
  <|"Status" -> If[AnyTrue[rs, #["Status"] === "Kept" &], "Kept", "Locked"], "Notebooks" -> Count[rs, a_ /; a["Status"] === "Locked"],
    "Cells" -> Total[Lookup[#, "Cells", 0] & /@ Select[rs, #["Status"] === "Locked" &]],
    "PendingDropped" -> Total[Lookup[#, "PendingDropped", 0] & /@ rs]|>];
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
$iNBEReasonText = <|
  "AtRestNotReady" -> "鍵の組 nbcell の準備ができていません",
  "AtRestNotPRF" -> "鍵の組 nbcell がセキュリティキーで守られていません",
  "AtRestVerifyFailed" -> "暗号化したあとの確かめに失敗しました",
  "TierMismatch" -> "鍵の組の段が合いません",
  "TooLarge" -> "セルが大きすぎます",
  "SerializeFailed" -> "セルをバイト列にできませんでした",
  "Other" -> "暗号化に失敗しました"|>;
iNBEReasonText[r_String] := Lookup[$iNBEReasonText, r, "暗号化できませんでした: " <> If[iNBEReasonTagQ[r], r, "?"]];
iNBEReasonText[_] := "暗号化できませんでした";

(* 元のセルの見た目: 中身と元のスタイルを、行内のセルとして描く。グループは縦に並べる *)
iNBEShown[c_Cell] := With[{content = First[c, ""]},
  If[MatchQ[content, _CellGroupData],
    Column[iNBEShown /@ Cases[First[content, {}], _Cell], Spacings -> 0.4],
    RawBoxes[Cell[content, iNBECellStyle[c]]]]];
iNBEShown[_] := "";

iNBEDraw[k_String] := (If[KeyExistsQ[$iNBEMem, k], $iNBEDrawn[k] = True; $SourceVaultNBEncEpoch++];);

iNBELockedView[] := Row[{Style["施錠中", GrayLevel[0.35]], "  ",
  Button["このノートの機密セルを開く", SourceVaultNBEncUnlock[ButtonNotebook[], "Notify" -> True], Method -> "Queued"]}];

(* 大きいセルは、押されるまで描かない (描き直しのたびに FE へ大きい箱を送らない) *)
iNBEContentView[k_String, e_Association] :=
  If[e["Bytes"] > $SourceVaultNBEncDisplayMaxBytes && ! TrueQ[Lookup[$iNBEDrawn, k, False]],
    With[{kk = k}, Row[{Style["大きいセルです (" <> ToString[e["Bytes"]] <> " バイト)。", GrayLevel[0.35]], "  ",
      Button["描く", iNBEDraw[kk], Method -> "Queued"]}]],
    Framed[iNBEShown[e["Cell"]], Background -> $iNBEShownBackground, FrameStyle -> None, FrameMargins -> 4]];

iNBEDisplayCore[uuid_String, hint_String] := Module[{k, e, pending = StringStartsQ[hint, "Pending:"], reason},
  If[! iNBEHintQ[hint], Return[iNBELockedView[]]];
  k = iNBEMemKey[uuid, hint];
  e = If[iNBEMemLiveQ[k], $iNBEMem[k], None];
  reason = If[pending, iNBEReasonText[StringDrop[hint, 8]], ""];
  Which[
    pending && AssociationQ[e],
      Column[{iNBEContentView[k, e], Style["この出力は保存されていません (" <> reason <> ")。", $iNBEWarnColor]}, Spacings -> 0.3],
    pending,
      Style["この出力は暗号化できなかったので、保存されていません (" <> reason <> ")。もう一度評価してください。", $iNBEWarnColor],
    AssociationQ[e], iNBEContentView[k, e],
    True, iNBELockedView[]]];

SourceVaultNBEncDisplay[uuid_String, hint_String] := Quiet @ Check[iNBEDisplayCore[uuid, hint], Style["表示できません", GrayLevel[0.35]]];
(* 手がかりの無い箱 (Inc2 の形) は、どの中身かを決められないので錠のまま *)
SourceVaultNBEncDisplay[_String] := iNBELockedView[];
SourceVaultNBEncDisplay[___] := "施錠中";

(* ------------------------------------------------------------
   バー (5.5 節)。ノートブックの上の DockedCells に 1 行。表示はメモリの表と、主リンクで数えた数 ($iNBEBarState) を見るだけ
   ------------------------------------------------------------ *)
iNBEClockText[t_?NumericQ] := DateString[t - iNBESkew[], {"Hour24", ":", "Minute"}];

SourceVaultNBEncBarDisplay[key_] := Quiet @ Check[iNBEBarCore[key], ""];
iNBEBarCore[key_] := Module[{st, live, info, n, m, shown, pendMem, lost, row},
  If[! iNBEKeyQ[key], Return[""]];
  st = Lookup[$iNBEBarState, key, <||>];
  live = iNBESessionLiveQ[key];
  info = If[live, iNBESessionInfo[key], <|"Cells" -> 0, "Pending" -> 0|>];
  n = Lookup[st, "Encrypted", None]; m = Lookup[st, "Pending", 0];
  shown = info["Cells"]; pendMem = info["Pending"];
  lost = Max[0, If[IntegerQ[m], m, 0] - pendMem];
  row = Which[
    shown > 0,
      {Style["機密セル " <> ToString[shown] <> " 個を表示中", Bold, $iNBEWarnColor],
       Style["  (最長 " <> iNBEClockText[$iNBESessions[key]["OpenedAt"] + $iNBESessionCaps["MaxSeconds"]] <> " まで・使わないと " <>
         ToString[Quotient[$iNBESessionCaps["IdleSeconds"], 60]] <> " 分で閉じます)  ", GrayLevel[0.35]],
       Button["閉じる", SourceVaultNBEncLock[ButtonNotebook[], "Confirm" -> True], Method -> "Queued"]},
    IntegerQ[n] && n === 0, {},
    True,
      {Style[If[IntegerQ[n], "機密セル " <> ToString[n] <> " 個・施錠中", "暗号化したセルがあります・施錠中"], Bold], "  ",
       Button["開く", SourceVaultNBEncUnlock[ButtonNotebook[], "Notify" -> True], Method -> "Queued"]}];
  If[pendMem > 0,
    row = Join[row, {Style["   保存されていない機密セル " <> ToString[pendMem] <> " 個 (暗号化できませんでした。閉じると消えます)", $iNBEWarnColor]}];
    If[shown === 0, row = Join[row, {"  ", Button["閉じる", SourceVaultNBEncLock[ButtonNotebook[], "Confirm" -> True], Method -> "Queued"]}]]];
  If[lost > 0,
    row = Join[row, {Style["   保存されなかった機密セル " <> ToString[lost] <> " 個 (もう一度評価してください)", $iNBEWarnColor]}]];
  Row[row]];

(* バーのセル。SourceVault を読み込んでいない環境では、静的な 1 行だけが出る *)
iNBEBarCell[] := Cell[BoxData[DynamicBox[
    ToBoxes[If[Length[DownValues[SourceVault`SourceVaultNBEncBarDisplay]] > 0, SourceVault`SourceVaultNBEncBarDisplay[EvaluationNotebook[]],
      "暗号化したセルがあります (SourceVault を読み込むと開けます)"], StandardForm],
    TrackedSymbols :> {SourceVault`$SourceVaultNBEncEpoch}]],
  "DockedCell", CellTags -> $iNBEBarTag, CellFrameMargins -> {{8, 12}, {2, 2}}, Background -> GrayLevel[0.96]];
iNBEBarCellQ[c_] := MatchQ[c, Cell[___, CellTags -> ($iNBEBarTag | {___, $iNBEBarTag, ___}), ___]];

(* 置物・保留の置物のあるノートブックにバーを置く (無ければ外す)。ほかの DockedCells (公開・非公開のバッジなど) は触らない *)
SourceVaultNBEncInstallBar[nb_NotebookObject] := Module[{info, n, m, docked, top, bottom, had, want, new},
  info = iNBENotebookTagInfo[nb];
  If[info === $Failed, Return[iNBEFail["NotebookUnreadable", "ノートブックのセルを読めませんでした (閉じられたか、FE が応えません)。"]]];
  n = Count[info, a_ /; a["Kind"] === "Encrypted"]; m = Count[info, a_ /; a["Kind"] === "Pending"];
  iNBESetBarState[nb, <|"Encrypted" -> n, "Pending" -> m|>];
  docked = Quiet @ Check[CurrentValue[nb, DockedCells], $Failed];
  {top, bottom} = Which[
    docked === Inherited || docked === None || docked === {} || docked === $Failed, {{}, {}},
    Head[docked] === Cell, {{docked}, {}},
    MatchQ[docked, {_List, _List}], docked,
    ListQ[docked], {docked, {}},
    True, {{}, {}}];
  had = AnyTrue[Join[top, bottom], iNBEBarCellQ];
  want = n + m > 0;
  (* 変わらないときはノートブックに触れない (「変更あり」にしない) *)
  If[had === want, Return[<|"Status" -> If[want, "Present", "Absent"], "Encrypted" -> n, "Pending" -> m|>]];
  top = DeleteCases[top, _?iNBEBarCellQ]; bottom = DeleteCases[bottom, _?iNBEBarCellQ];
  If[want, top = Append[top, iNBEBarCell[]]];
  new = Which[top === {} && bottom === {}, Inherited, bottom === {}, top, True, {top, bottom}];
  If[Quiet @ Check[SetOptions[nb, DockedCells -> new]; True, False] =!= True,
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
$iNBEInputStyles = {"Input", "Code", "InputOnly"};
$iNBEInventoryMarkers = {"\"confidential\"", "\"privacyLevel\"", "\"NBEnc\"", "\"dependent\""};
(* 試験 (Memory の鍵ストア) だけが使う継ぎ目: BitLocker の状態の読み (ドライブ "E:" -> 数) と、パスのドライブ (一時フォルダの中に別のドライブを装う) *)
If[! ValueQ[$iNBEBitLockerProbe], $iNBEBitLockerProbe = Automatic];
If[! ValueQ[$iNBEDriveSeam], $iNBEDriveSeam = Automatic];

iNBESha256Hex[b_ByteArray] := ToLowerCase[Hash[b, "SHA256", "HexString"]];
iNBEFileShaHex[path_String] := With[{b = iNBEReadFileBytes[path]}, If[ByteArrayQ[b], iNBESha256Hex[b], $Failed]];
iNBEPathKey[p_String] := ToLowerCase[ExpandFileName[p]];
iNBERunId[] := DateString[Now, {"Year", "Month", "Day", "T", "Hour", "Minute", "Second"}, TimeZone -> 0] <> "Z-" <>
  StringTake[StringDelete[CreateUUID[], "-"], 6];

(* バイト列をそのまま書く (同じフォルダの一時ファイル → 名前の付け替え)。書いた長さを確かめる *)
iNBEWriteBytesAtomic[path_String, b_ByteArray] := Module[{tmp = path <> ".tmp-" <> ToString[$ProcessID] <> "-" <> StringTake[StringDelete[CreateUUID[], "-"], 8], s, ok},
  Quiet @ CreateDirectory[DirectoryName[path], CreateIntermediateDirectories -> True];
  s = Quiet @ Check[OpenWrite[tmp, BinaryFormat -> True], $Failed];
  If[Head[s] =!= OutputStream, Return[$Failed]];
  ok = TrueQ @ Quiet @ Check[BinaryWrite[s, b]; True, False];
  Quiet @ Close[s];
  If[! ok || Quiet @ Check[FileByteCount[tmp], -1] =!= Length[b], Quiet @ DeleteFile[tmp]; Return[$Failed]];
  ok = TrueQ @ Quiet @ Check[If[FileExistsQ[path], DeleteFile[path]]; RenameFile[tmp, path]; True, False];
  If[! ok, Quiet @ DeleteFile[tmp]; Return[$Failed]];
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
iNBEAppendMigrated[dest_String, rec_Association] := TrueQ @ Quiet @ Check[
  Module[{s = OpenAppend[FileNameJoin[{dest, $iNBEMigratedName}], CharacterEncoding -> "UTF-8"]},
    WithCleanup[WriteString[s, ExportString[rec, "RawJSON", "Compact" -> True] <> "\n"], Close[s]]; True], False];
iNBEReadMigrated[dest_String] := Module[{b = iNBEReadFileBytes[FileNameJoin[{dest, $iNBEMigratedName}]]},
  If[! ByteArrayQ[b], Return[{}]];
  Select[Quiet[ImportString[#, "RawJSON"]] & /@ Select[StringSplit[ByteArrayToString[b, "UTF-8"], "\n"], StringTrim[#] =!= "" &], AssociationQ]];
iNBEMigratedFor[recs_List, abs_String] := Select[recs, StringQ[Lookup[#, "Source", None]] && iNBEPathKey[#Source] === iNBEPathKey[abs] &];

(* ---- 閉じたファイルを評価せずに読む (FileCells と同じ読み) ---- *)
iNBEHeldNotebook[bytes_ByteArray] := Module[{text},
  text = Quiet @ Check[ByteArrayToString[bytes, "UTF-8"], $Failed];
  If[! StringQ[text], text = ByteArrayToString[bytes, "ISO8859-1"]];
  (* FE の書いた CR LF と「\ + 行末」の折り返し (wl-fe-saved-nb-crlf-wrapped-strings) *)
  text = StringReplace[text, "\r\n" -> "\n"];
  With[{h = Quiet @ Check[ToExpression[text, InputForm, HoldComplete], $Failed]}, If[MatchQ[h, HoldComplete[___, _Notebook, ___]], h, $Failed]]];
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
(* TaggingRules: 無ければ <||>、値に戻せない (データの構成子以外を含む) ときは None *)
iNBEHeldTR[hc_HoldComplete] := With[{h = iNBEHeldOpt[hc, TaggingRules]}, Which[h === None, <||>, iNBEInertQ[h], iNBEAssoc[ReleaseHold[h]], True, None]];
iNBEHeldUUID[hc_HoldComplete] := With[{h = iNBEHeldOpt[hc, ExpressionUUID]}, If[MatchQ[h, HoldComplete[_String]], ReleaseHold[h], Missing[]]];
iNBEHeldBytes[hc_HoldComplete] := With[{b = Quiet @ Check[BinarySerialize[hc], $Failed]}, If[ByteArrayQ[b], Length[b], 0]];

(* ---- 振り分けの決まり ---- *)
(* セルの PL: 数の印があれば、それが所有者の宣言 (0.95 未満なら段 1 ではない)。数が無く confidential -> True なら、みなし 1.0 *)
iNBEMarkPL[cc_Association] := Module[{n = Lookup[cc, "privacyLevel", None]},
  Which[NumericQ[n], N[n], TrueQ[Lookup[cc, "confidential", False]], 1., TrueQ[Lookup[cc, "dependent", False]], 0.75, True, None]];
iNBEMarkPL[_] := None;
(* 移すときの出どころ: すでに Declared / Derived ならそれ。評価の出力のスタイルは Derived (同じ入力の再評価で上書きされる形を保つ)、ほかは Declared (所有者が選んだ) *)
iNBEMigOrigin[cc_Association, style_String] := With[{o = Lookup[cc, "plOrigin", None]},
  Which[MemberQ[{"Declared", "Derived"}, o], o, MemberQ[$iNBEGeneratedStyles, style], "Derived", True, "Declared"]];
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
    MemberQ[$iNBEInputStyles, style], <|"Kind" -> "Excluded", "Reason" -> "InputCell"|>,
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

iNBEInvFile[f_String] := Module[{b = iNBEReadFileBytes[f], sha, held, es, rows, cand, excl},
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
  If[cand === {} && excl === <||> && Count[rows, _?(MemberQ[{"Encrypted", "Pending"}, #Kind] &)] === 0, Return[<|"Path" -> f, "Skipped" -> "NoMarks"|>]];
  <|"Path" -> f, "SHA256" -> sha, "Bytes" -> FileByteCount[f], "NotebookPrivate" -> iNBEHeldNotebookPrivateQ[held], "Cells" -> Length[es],
    "Candidates" -> cand, "Excluded" -> excl, "Encrypted" -> Count[rows, _?(#Kind === "Encrypted" &)], "Pending" -> Count[rows, _?(#Kind === "Pending" &)]|>];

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
      "Excluded" -> Merge[Lookup[kept, "Excluded", {}], Total], "Encrypted" -> Total[Lookup[kept, "Encrypted", {}]],
      "Pending" -> Total[Lookup[kept, "Pending", {}]], "PrivateNotebooks" -> Count[kept, _?(TrueQ[#NotebookPrivate] &)]|>,
    "Skipped" -> skipped|>];
SourceVaultNBEncInventory[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventory[] か SourceVaultNBEncInventory[フォルダか .nb のパス] の形で渡してください。"];

(* ---- バックアップ ---- *)
iNBESelectionFiles[inv_Association] := Lookup[Select[Lookup[inv, "Files", {}], AssociationQ[#] && Lookup[#, "Candidates", {}] =!= {} &], "Path", {}];

Options[SourceVaultNBEncBackup] = {"Destination" -> None};
SourceVaultNBEncBackup[inv_Association, opts : OptionsPattern[]] /; KeyExistsQ[inv, "Files"] :=
  With[{fs = iNBESelectionFiles[inv]}, If[fs === {}, iNBEFail["NoFiles", "一覧に、候補のあるファイルがありません。"], SourceVaultNBEncBackup[fs, opts]]];
SourceVaultNBEncBackup[files0_List, OptionsPattern[]] := Module[
  {dest = OptionValue["Destination"], files, bl, base, stamp, dir, entries = {}, failed = {}, total = 0, m, b, h, rel, copy},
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
  base = iNBECommonDir[files];
  stamp = iNBERunId[];
  dir = FileNameJoin[{dest, stamp}];
  If[! DirectoryQ[Quiet @ Check[CreateDirectory[dir, CreateIntermediateDirectories -> True], $Failed]],
    Return[iNBEFail["DestinationNotWritable", "バックアップの置き場にフォルダを作れませんでした。"]]];
  Do[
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
    {f, files}];
  b = Null;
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
iNBEMigItem[e_Association] := Module[{p = Lookup[e, "Path", None], cells},
  cells = Which[
    ListQ[Lookup[e, "Cells", None]], e["Cells"],
    ListQ[Lookup[e, "Candidates", None]], Lookup[Select[e["Candidates"], AssociationQ], "CellPath", {}],
    True, None];
  If[! StringQ[p] || ! ListQ[cells] || ! AllTrue[cells, MatchQ[#, {__Integer?Positive}] &], Return[$Failed]];
  <|"Path" -> ExpandFileName[p], "SHA256" -> With[{s = Lookup[e, "SHA256", None]}, If[StringQ[s], ToLowerCase[s], None]], "Cells" -> DeleteDuplicates[cells]|>];
iNBEMigItem[_] := $Failed;

(* NBFileMapCells が元のセルを渡して呼ぶ関数。置き換えるセルを返すか、Failure で断る (断るとファイル全体を変えない) *)
iNBEMigCell[c_Cell, p_List, dry_] := Module[{k, enc, bytes},
  k = iNBEClassify[c, With[{b = iNBECanonicalBytes[c]}, If[ByteArrayQ[b], Length[b], Infinity]]];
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
  Block[{$iNBEMigStash = <||>},
    r = NBAccess`NBFileMapCells[abs, Association[Function[p, p -> Function[c, iNBEMigCell[c, p, dry]]] /@ it["Cells"]],
      (* :PolicyWaiver: ACC-ELEVATED 移行は段 1 のセル (PL 0.95 以上) を置物に書き換えるので書き手の権限 1.0 が要る。定数で、呼び出し側からは上げられない。本番の前に D11 のバックアップの関所・BitLocker・nbcell の準備を確かめてある *)
      "ExpectedSHA256" -> sha, "DryRun" -> dry, "AccessSpec" -> <|"AccessLevel" -> 1.0|>];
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
          res["EncryptedRecordFailed", <|"Index" -> idx|>],
          res["Encrypted", <|"Index" -> idx|>]]]]];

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

$iNBEInvReasonText = <|"BelowTier1" -> "PL が 0.95 未満 (段 1 でない)", "EvaluationOnly" -> "評価で付いた印だけ (数の宣言なし)",
  "Structural" -> "構造を担うセル (見出し・メタデータ)", "InputCell" -> "入力セル (D3 で暗号化しない)", "TooLarge" -> "大きすぎる",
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
  SortBy[Function[f, With[{c = Select[Lookup[f, "Candidates", {}], AssociationQ]},
      <|"Key" -> iNBEPathKey[f["Path"]], "Path" -> f["Path"], "SHA256" -> Lookup[f, "SHA256", None], "Name" -> FileBaseName[f["Path"]],
        "Folder" -> iNBEInvFolderLabel[f["Path"], roots], "Candidates" -> c,
        "NNum" -> Count[c, _?(Lookup[#, "Mark", None] === "Number" &)], "NConf" -> Count[c, _?(Lookup[#, "Mark", None] =!= "Number" &)],
        "MaxPL" -> Max[Append[Select[Lookup[c, "PrivacyLevel", 0], NumericQ], 0]], "Private" -> TrueQ[Lookup[f, "NotebookPrivate", False]],
        "Excluded" -> Total[Select[Values[iNBEAssocOr[Lookup[f, "Excluded", <||>]]], IntegerQ]], "Bytes" -> Lookup[f, "Bytes", 0]|>]] /@
      Select[inv["Files"], AssociationQ[#] && Lookup[#, "Candidates", {}] =!= {} &],
    {-Length[#Candidates] &, #Path &}]];

iNBEInvSavedFromFile[id_String] := With[{s = iNBEReadJSON[iNBEJobFile[id, "selection.json"]]},
  If[AssociationQ[s] && ListQ[Lookup[s, "Files", None]], s, None]];
iNBEInvSelFromSaved[saved_] := If[! AssociationQ[saved], <||>,
  Association[Function[f, iNBEPathKey[f["Path"]] -> Select[Lookup[f, "Cells", {}], MatchQ[#, {__Integer?Positive}] &]] /@
    Select[saved["Files"], AssociationQ[#] && StringQ[Lookup[#, "Path", None]] &]]];

(* 表に置く (主評価かボタンから)。別のカーネルの回なら、保存した選択を読み戻す *)
iNBEInvPut[vid_String, inv_Association, jobId_] := Module[{rows = iNBEInvRowsOf[inv], saved},
  saved = If[StringQ[jobId], iNBEInvSavedFromFile[jobId], None];
  $iNBEInvViews[vid] = <|"Inv" -> KeyDrop[inv, "Files"], "Rows" -> rows, "RowIndex" -> Association[(#Key -> #) & /@ rows],
    "JobId" -> jobId, "Sel" -> KeySelect[iNBEInvSelFromSaved[saved], MemberQ[Lookup[rows, "Key", {}], #] &], "Saved" -> saved,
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
iNBEInvSetCell[vid_, key_, cp_, v_] := With[{cur = iNBEInvSelOf[vid, key]},
  iNBEInvSetSel[vid, key, If[TrueQ[v], Select[iNBEInvRowCells[vid, key], MemberQ[Append[cur, cp], #] &], DeleteCases[cur, cp]]]];
(* まとめて選ぶ: "None" (外す)・"All" (候補を全部)・"Number" (数の宣言のセルだけ) *)
iNBEInvSelectBy[vid_String, which_String] := If[KeyExistsQ[$iNBEInvViews, vid],
  $iNBEInvViews[[vid, "Sel"]] = If[which === "None", <||>,
    Association[DeleteCases[Function[r, r["Key"] -> Lookup[Select[r["Candidates"], which === "All" || Lookup[#, "Mark", None] === "Number" &], "CellPath", {}]] /@
      $iNBEInvViews[[vid, "Rows"]], _ -> {}]]];
  $iNBEInvViews[[vid, "Dirty"]] = True; $iNBEInvViewTick++];
iNBEInvToggleOpen[vid_String, key_String] := If[KeyExistsQ[$iNBEInvViews, vid],
  $iNBEInvViews[[vid, "Open"]] = If[MemberQ[$iNBEInvViews[[vid, "Open"]], key], DeleteCases[$iNBEInvViews[[vid, "Open"]], key], Append[$iNBEInvViews[[vid, "Open"]], key]];
  $iNBEInvViewTick++];
iNBEInvSelCounts[vid_] := With[{s = Select[Lookup[Lookup[$iNBEInvViews, vid, <||>], "Sel", <||>], # =!= {} &]}, {Length[s], Total[Length /@ Values[s]]}];

(* ---- 保存と式のひな形 ---- *)
iNBEInvSave[vid_String] := Module[{e = Lookup[$iNBEInvViews, vid, None], files, saved},
  If[! AssociationQ[e], Return[iNBEFail["NoView", "この View の一覧がこのカーネルのメモリにありません。View を作り直してください。"]]];
  files = KeyValueMap[Function[{k, cps}, With[{r = Lookup[e["RowIndex"], k, None]},
      If[AssociationQ[r] && cps =!= {}, <|"Path" -> r["Path"], "SHA256" -> r["SHA256"], "Cells" -> cps|>, Nothing]]], e["Sel"]];
  If[files === {}, Return[iNBEFail["NothingSelected", "何も選んでいません。移すファイルかセルにチェックを付けてください。"]]];
  saved = <|"Kind" -> "SourceVaultNBEncSelection", "SelectionId" -> vid, "JobId" -> e["JobId"], "SavedAt" -> iNBENowUTC[], "Files" -> files|>;
  If[StringQ[e["JobId"]] && iNBEWriteJSON[iNBEJobFile[e["JobId"], "selection.json"], saved] === $Failed,
    Return[iNBEFail["SaveFailed", "選択を手元の置き場に書けませんでした。"]]];
  $iNBEInvViews[[vid, "Saved"]] = saved; $iNBEInvViews[[vid, "Dirty"]] = False;
  <|"Status" -> "Saved", "SelectionId" -> vid, "Files" -> Length[files], "Cells" -> Total[Length[#Cells] & /@ files]|>];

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
    If[ex === <||>, Nothing,
      Style["\:5019\:88dc\:306b\:3057\:306a\:304b\:3063\:305f\:5370\:306e\:30bb\:30eb: " <> StringRiffle[KeyValueMap[Lookup[$iNBEInvReasonText, #1, #1] <> " " <> ToString[#2] &, ex], "\:30fb"], 10, GrayLevel[0.4]]],
    With[{sk = iNBEAssocOr[Lookup[e["Inv"], "Skipped", <||>]]},
      If[sk === <||>, Nothing, Style["\:8aad\:3081\:306a\:304b\:3063\:305f\:30d5\:30a1\:30a4\:30eb: " <> StringRiffle[KeyValueMap[#1 <> " " <> ToString[#2] &, sk], "\:30fb"], 10, Orange]]]}, Spacings -> 0.2]];

iNBEInvCellLine[vid_, key_, c_Association] := With[{cp = c["CellPath"]},
  {Checkbox[Dynamic[iNBEInvSelQCell[vid, key, cp], iNBEInvSetCell[vid, key, cp, #] &]],
   Style[ToString[cp], 10], Style[ToString[Lookup[c, "Style", "-"]], 10], Style["PL " <> iNBEInvPL[Lookup[c, "PrivacyLevel", None]], 10],
   Style[ToString[Lookup[c, "PLOrigin", "-"]], 10], Style[Lookup[$iNBEInvMarkText, Lookup[c, "Mark", None], "-"], 10], Style[iNBEInvSize[Lookup[c, "Bytes", None]], 10, Gray]}];

iNBEInvFileRows[vid_, r_Association, open_List] := With[{key = r["Key"]},
  Join[
    {{Checkbox[Dynamic[iNBEInvSelQFile[vid, key], iNBEInvSetFile[vid, key, #] &]],
      Tooltip[Style[iNBEInvClip[r["Name"], 36], 11], r["Path"]],
      Style[iNBEInvClip[r["Folder"], 40], 10, GrayLevel[0.4]],
      Style[ToString[Length[r["Candidates"]]] <> " (\:6570 " <> ToString[r["NNum"]] <> "\:30fbconf " <> ToString[r["NConf"]] <> ")", 11],
      Style[iNBEInvPL[r["MaxPL"]], 11],
      Style[If[r["Private"], "Private", ""], 10, RGBColor[0.6, 0.1, 0.1]],
      Style[If[r["Excluded"] > 0, ToString[r["Excluded"]], ""], 10, Gray],
      Style[iNBEInvSize[r["Bytes"]], 10, Gray],
      Row[{Dynamic[With[{n = Length[iNBEInvSelOf[vid, key]]}, Style[If[n > 0, ToString[n] <> " \:9078\:629e", ""], 10, RGBColor[0.1, 0.35, 0.7]]]], " ",
        iNBEInvBtn[If[MemberQ[open, key], "\:25be \:30bb\:30eb", "\:25b8 \:30bb\:30eb"], iNBEInvToggleOpen[vid, key], Method -> "Preemptive"]}]}},
    If[MemberQ[open, key],
      {{"", Grid[Join[iNBEInvCellLine[vid, key, #] & /@ Take[r["Candidates"], UpTo[$iNBEInvViewMaxCells]],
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
      Style["\:9078\:3093\:3060\:3082\:306e: " <> ToString[c[[2]]] <> " \:30bb\:30eb (" <> ToString[c[[1]]] <> " \:518a)" <> If[d, "  \:30fb \:307e\:3060\:4fdd\:5b58\:3057\:3066\:3044\:307e\:305b\:3093", ""], 11, Bold, If[d, Orange, Darker[Green]]]]],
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
    Column[{Dynamic[iNBEInvJobLine[], UpdateInterval -> 3, TrackedSymbols :> {$iNBEInvViewTick}], iNBEInvMsgLine[]}, Spacings -> 0.5]]];

iNBEInvFrame[body_] := With[{v = Column[{Style["\:6a5f\:5bc6\:306e\:5370\:306e\:3042\:308b\:30bb\:30eb\:306e\:632f\:308a\:5206\:3051 (\:6587\:66f8 16 \:306e Inc7)", Bold, 14], body}, Spacings -> 0.8]},
  If[Length[DownValues[SourceVault`SourceVaultPrivateView]] > 0, Quiet @ Check[SourceVault`SourceVaultPrivateView[v, 1.0], v],
    Framed[Column[{Style["\:26a0 \:6a5f\:5bc6 / Confidential  PrivacyLevel 1.00", RGBColor[0.75, 0.1, 0.1], Bold], v}], FrameStyle -> RGBColor[0.8, 0.1, 0.1]]]];

SourceVaultNBEncInventoryView[] := Module[{ids = iNBEInvJobIds[], st},
  (* 結果の読み込みは主評価で (Dynamic の中ではしない) *)
  If[ids =!= {} && ! KeyExistsQ[$iNBEInvViews, Last[ids]],
    st = iNBEInvState[Last[ids]];
    If[st["Status"] === "Done", iNBEInvOpenJob[Last[ids]]]];
  iNBEInvFrame[Dynamic[iNBEInvTop[], TrackedSymbols :> {$iNBEInvViewTick}, DynamicEvaluationTimeout -> 30]]];
SourceVaultNBEncInventoryView[id_String] := Module[{r = iNBEInvOpenJob[id]},
  If[r === $Failed, $iNBEInvLastMsg,
    With[{v = id}, iNBEInvFrame[Dynamic[iNBEInvShow[v], TrackedSymbols :> {$iNBEInvViewTick}, DynamicEvaluationTimeout -> 30]]]]];
SourceVaultNBEncInventoryView[inv_Association] /; KeyExistsQ[inv, "Files"] := Module[{vid, job = Lookup[inv, "JobId", None]},
  If[! iNBEInvShapeQ[KeyTake[inv, {"Status", "Files"}]], Return[iNBEFail["BadInventory", "SourceVaultNBEncInventory (か SourceVaultNBEncInventoryLoad) の戻り値を渡してください。"]]];
  vid = If[StringQ[job] && StringQ[iNBEInvJobDir[job]], job, "local-" <> IntegerString[Hash[Lookup[inv["Files"], "Path"]], 36]];
  iNBEInvPut[vid, inv, If[StringQ[job] && StringQ[iNBEInvJobDir[job]] && DirectoryQ[iNBEInvJobDir[job]], job, None]];
  With[{v = vid}, iNBEInvFrame[Dynamic[iNBEInvShow[v], TrackedSymbols :> {$iNBEInvViewTick}, DynamicEvaluationTimeout -> 30]]]];
SourceVaultNBEncInventoryView[___] := iNBEFail["BadArguments", "SourceVaultNBEncInventoryView[] か SourceVaultNBEncInventoryView[一覧] の形で渡してください。"];

(* 保存した選択を、移行の道具に渡せる形で返す (SourceVaultNBEncBackup・Migrate・VerifyMigration の一覧の形) *)
SourceVaultNBEncInventorySelection[id_String] := Module[{e = Lookup[$iNBEInvViews, id, None], saved, files},
  saved = Which[AssociationQ[e] && AssociationQ[e["Saved"]], e["Saved"], StringQ[iNBEInvJobDir[id]], iNBEInvSavedFromFile[id], True, None];
  If[! AssociationQ[saved],
    Return[iNBEFail["NoSelection", "保存した選択がありません。SourceVaultNBEncInventoryView[] で選び、[選んだものを保存して、次の式を出す] を押してください。"]]];
  files = Select[saved["Files"], AssociationQ[#] && StringQ[Lookup[#, "Path", None]] && ListQ[Lookup[#, "Cells", None]] &];
  files = Select[Join[#, <|"Cells" -> Select[#Cells, MatchQ[#, {__Integer?Positive}] &]|>] & /@ files, #Cells =!= {} &];
  <|"Status" -> "OK", "Kind" -> "NBEncSelection", "SelectionId" -> id, "SavedAt" -> Lookup[saved, "SavedAt", Missing[]],
    "Files" -> (<|"Path" -> #Path, "SHA256" -> Replace[Lookup[#, "SHA256", None], Null -> None], "Candidates" -> (<|"CellPath" -> #|> & /@ #Cells)|> & /@ files),
    "Totals" -> <|"Files" -> Length[files], "Cells" -> Total[Length[#Cells] & /@ files]|>|>];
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
    Return[Switch[If[AssociationQ[v], Lookup[v, "Status", None], None],
      "Verified", <|"Kind" -> "Verified"|>,
      "Unverified", <|"Kind" -> "Unverified"|>,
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
  (* 最初の Input セル (文書の順。グループの中も含む) *)
  firstIn = FirstPosition[es, {e_HoldComplete, _} /; iNBEHeldStyle[e] === "Input", {None}, {1}][[1]];
  rows = DeleteCases[MapIndexed[iNBEDocEntry[#1, #2[[1]] === firstIn] &, es], None];
  pick = Function[kind, KeyDrop[#, "Kind"] & /@ Select[rows, #Kind === kind &]];
  <|"Tier1Plain" -> pick["Tier1Plain"], "Invalid" -> pick["Invalid"], "Pending" -> pick["Pending"], "Structural" -> pick["Structural"],
    "Verified" -> Count[rows, _?(#Kind === "Verified" &)], "Unverified" -> Count[rows, _?(#Kind === "Unverified" &)],
    "Unreadable" -> Count[rows, _?(#Kind === "Unreadable" &)]|>];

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
            AssociationQ[Lookup[o, "Result", None]] && ! TrueQ[Lookup[o, "Stale", False]] &&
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
  (* Doctor の検出 (2026-12-05)。セルの中身は返さないが、ノートブックのパスを返すので Private にした *)
  {"SourceVaultNBEncDoctorScan", 1.0, "閉じた .nb を評価せずに読み、段 1 の平文セル・確かめに通らない置物・保留の置物の位置 (ノートブックのパスと CellPath)・理由のコード・CellUUID と数を返す。セルの中身は返さない。"},
  {"SourceVaultNBEncDoctorReport", 1.0, "最後に調べた結果 (手元の cache.json) のうち、見つけたことのあるファイルのパスとセルの位置・理由のコード・CellUUID と数を返す。セルの中身は返さない。"}};

Quiet @ Check[
  NBAccess`NBRegisterApprovalHeads[{"SourceVaultNBEncDecodeCells", "SourceVaultNBEncDisplay"}],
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
       {"SourceVaultNBEncDoctorScanStart", "別のカーネルを起こして Doctor の検出を始める。戻り値は状態・JobId・根の数・次の手だけで、パスとセルの中身は返さない。"},
       {"SourceVaultNBEncDoctorStatus", "Doctor の検出の結果を数だけで返す (段 1 の平文セル・確かめに通らない置物・保留の置物の数、理由のコード、調べた時刻、別のカーネルの様子)。パスとセルの中身は返さない。"},
       {"$SourceVaultNBEncDoctorAutoScan", "設定値。SystemDoctor の検査が走査を自動で起こすかどうか。"},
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
