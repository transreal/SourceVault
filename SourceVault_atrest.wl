(* ::Package:: *)

(* ============================================================
   SourceVault_atrest.wl -- 保存時の暗号化 (学生・成績などを段 1 / 段 2 に分けて暗号化する)

   This file is encoded in UTF-8.
   Load via: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_atrest.wl"]]
   (前提: NBAccess_crypto.wl・SourceVault_crypto.wl・SourceVault_core.wl が読み込み済み)

   計画: ~/.claude/plans/dynamic-splashing-island.md (2026-11-14 所有者が承認)
   文書: ドキュメント/LLM防御サーベイとリスク評価_20261108/13_YubiKeyによる所有者認証と鍵保護_サーベイと移行案_20261113.md

   段 (Tier)
     1 = PL >= 0.95       : 多要素認証必須。今は鍵を SystemCredential に暫定で置き、svfido の PRF ができたら
                            鍵だけ包み直して SystemCredential から消す (データは暗号化し直さない)。
     2 = AL < PL < 0.95   : SystemCredential の鍵で暗号化 (AL = 保管先の AccessLevel)。
     3 = PL <= AL         : 平文でよい。
   鍵
     鍵の組 (KeyGroup) ごとに enc (AES-256-CBC) と mac (HMAC-SHA256)。KeyRef は
     "SourceVault:dek:v1:<group>:enc" / ":mac"。作るのは 1 度だけ (NBStoreCredentialKey の CreateOnly)。
     台帳 svkeyring.json (PrivateVault/keyring と LocalState/keyring の 2 か所、世代つき、MAC つき) に
     受取人 (OSCredential = 機ごとの鍵ストア / Recovery = 紙の回復 / 後で PRF) と鍵の指紋を記録する。
   紙の回復 (SVR1)
     回復の秘密 R (32 バイト、暗号用の乱数) を Crockford Base32 の 4 行 + 検査文字 + CHK + QR で印刷する。
     R から包む鍵と MAC 鍵を導き、回復の RSA-3072 の秘密鍵を包んで台帳に置く。分類の鍵と台帳の MAC 鍵は
     回復の公開鍵 (OAEP) で包むので、R が手元に無くても新しい鍵を回復の受取人に足せる。
     R はファイルに書かず、戻り値にも出さない (保存しない FE の窓に出して印刷するだけ)。
   形式 SVEF v1 (ファイルの暗号化)
     "SVEF" 01 00 | uint32 hlen | header (正準 JSON) | uint32 clen | ciphertext | HMAC-SHA256 (32 バイト)
     MAC = HMAC(mac 鍵, 前置き 10 バイト ‖ header ‖ uint32 clen ‖ SHA256(ciphertext))
     header に平文のハッシュや学生の情報を入れない。LogicalPath (保管先の根からの相対パス) を MAC で縛る。
     中身は元のバイト列そのまま (往復でバイト一致)。暗号化したファイルの名前は「元の名前 + .sve」。
   読み手の規則
     .sve があれば優先し、検証に失敗したら Failure (黙って平文に戻らない)。平文だけなら平文を読む
     (LegacyPlaintext を数える)。両方あり平文の方が新しければ SplitBrain の Failure。
   ============================================================ *)

BeginPackage["SourceVault`", {"NBAccess`"}];

$SourceVaultClassPrivacyRegistry::usage =
  "$SourceVaultClassPrivacyRegistry は分類 (snapshot の class 名や保管場所の名前) → <|PL, Provenance, KeyGroup, Category, DecidedAt, DecidedBy|> の表。2026-11-14 に所有者が決めた学生・成績の 4 分類 (段 1) と匿名化済み・派生 (段 2)。";
$SourceVaultKeyGroups::usage =
  "$SourceVaultKeyGroups は鍵の組 → <|Tier, Category|>。鍵の組ごとに enc と mac の鍵を 1 組持つ。\"PRFOnly\" -> True の組 (nbcell・nbindex) は、生まれたときからセキュリティキーで守る版 (SVEF v2) だけを持ち、SourceVaultRotateClassKeyPRF に名前を挙げて作る。\"Inline\" -> True の組は、暗号文をファイルでなくセルなどに置く (SourceVaultAtRestEncodeBytes)。";
$SourceVaultStoreAccessLevels::usage =
  "$SourceVaultStoreAccessLevels は保管先の AccessLevel の上書き。Automatic (既定) なら PrivateVault・webreports = 0.5、LocalState = 0.94 を根から求める。上書きするときは {<|\"Store\", \"Root\", \"AccessLevel\"|>..}。";
$SourceVaultAtRestEnforce::usage =
  "$SourceVaultAtRestEnforce は暗号化を強制する鍵の組の一覧 (既定 {})。移行のときに分類の組ごとに足す。入っている組の分類は、書き手が平文を書かずに SVEF で書く。";
$SourceVaultAtRestExemptClasses::usage =
  "$SourceVaultAtRestExemptClasses は、所有者が「保存時に暗号化しない」と決めた分類の表 (分類 → <|Category, Provenance, DecidedAt, DecidedBy|>)。2026-12-23: 卒論関連 (卒論発表会の提出物の run・版・ファイル = ThesisCollectionRun・ThesisCollectionSubmissionVersion・ThesisBlob)。分類表 ($SourceVaultClassPrivacyRegistry) に載っている分類は、ここに書いても暗号化から外れない。";
SourceVaultAtRestExemptClassQ::usage =
  "SourceVaultAtRestExemptClassQ[classId] は、その分類が $SourceVaultAtRestExemptClasses にあり、分類表 ($SourceVaultClassPrivacyRegistry) には無いとき True。True の分類の blob は SourceVaultCommitBlob が暗号化しない置き場 (openblobs/) に書く。";
$SourceVaultAtRestRecoveryCodeSink::usage =
  "$SourceVaultAtRestRecoveryCodeSink は試験専用。Memory の鍵ストアのときだけ、紙の回復キーを FE の窓の代わりにこの関数へ渡す。本番では使わない。";

SourceVaultAtRestClassInfo::usage =
  "SourceVaultAtRestClassInfo[classId] は分類の PL・出どころ・鍵の組・段を返す。表に無い分類は PL 1.0 / Unknown / 鍵の組なし。";
SourceVaultAtRestTier::usage =
  "SourceVaultAtRestTier[pl, accessLevel] は段 (1 / 2 / 3) を返す。pl >= 0.95 なら 1、pl <= accessLevel なら 3、他は 2。";
SourceVaultAtRestStoreOf::usage =
  "SourceVaultAtRestStoreOf[path] は path が属する保管先 (Store・Root・AccessLevel・LogicalPath) を返す。";
SourceVaultAtRestShouldEncryptQ::usage =
  "SourceVaultAtRestShouldEncryptQ[path, classId] は、その分類の鍵の組が強制されていて、段が 1 か 2 のとき True。書き手はこれが True なら平文を書かずに SourceVaultAtRestWriteBytes を使う。";

SourceVaultAtRestKeyring::usage =
  "SourceVaultAtRestKeyring[] は台帳 (svkeyring.json) の有効な最新の世代を返す (暗号文と公開情報だけ)。";
SourceVaultAtRestStatus::usage =
  "SourceVaultAtRestStatus[] は台帳 (世代と下限)・紙の回復 (作り直しの回数)・鍵の組ごとの版・準備・確かさ (Assurance) を返す (秘密は含まない)。段 1 の鍵が暫定で SystemCredential にある間は AssuranceNote に、同じ Windows 利用者のプロセスが復号できることを書く。";
SourceVaultEnsureClassKey::usage =
  "SourceVaultEnsureClassKey[group] は鍵の組の鍵を 1 度だけ作り、紙の回復の公開鍵で包んで台帳に記録する。台帳にある組は作り直さない (鍵が無ければ KeyMissing を返し、SourceVaultRecoverKeys を案内する)。";
SourceVaultAtRestSetup::usage =
  "SourceVaultAtRestSetup[] は台帳の MAC 鍵・紙の回復キー (無ければ作って印刷)・全部の鍵の組の鍵を用意する。最後に SourceVaultRecoveryDrill[] で訓練に合格するまで、暗号化の書き込みは動かない。";
SourceVaultCreateRecoveryKey::usage =
  "SourceVaultCreateRecoveryKey[] は紙の回復キー (SVR1) を作り、保存しない FE の窓に出して印刷させる。回復キーそのものはファイルに書かず、戻り値にも出さない。既にあれば作らない (\"Replace\" -> True で作り直す)。";
SourceVaultRecoveryDrill::usage =
  "SourceVaultRecoveryDrill[] は紙の回復キーを入力させ (FE の伏せ字の窓)、全部の鍵の組の鍵が紙から戻せることを、鍵の指紋の照合で確かめる。鍵ストアは変えない。合格を台帳に記録する。";
SourceVaultRecoverKeys::usage =
  "SourceVaultRecoverKeys[] は紙の回復キーを入力させ、台帳の鍵をこの機の鍵ストアに戻す (既にある鍵は上書きしない)。壊滅的なクラッシュの後や新しい機で使う。";
SourceVaultAtRestReadyQ::usage =
  "SourceVaultAtRestReadyQ[group] は、その鍵の組の鍵がこの機にあり、紙の回復の受取人があり、訓練に合格しているとき True。";

SourceVaultAtRestWriteBytes::usage =
  "SourceVaultAtRestWriteBytes[path, bytes, classId, opts] は bytes を SVEF で暗号化して path <> \".sve\" に書く (一時ファイル → 読み直して MAC・復号・バイト一致を確かめる → 改名 → 平文の path を消す)。opts: \"PL\" -> Automatic, \"DeletePlaintext\" -> True。準備ができていなければ Failure (平文に戻らない)。";
SourceVaultAtRestReadBytes::usage =
  "SourceVaultAtRestReadBytes[path] は path (平文の名前) のデータを返す。path <> \".sve\" があれば検証して復号、無ければ平文を読む。無ければ Missing[\"NotFound\"]、検証に失敗したら Failure。";
SourceVaultAtRestFileExistsQ::usage =
  "SourceVaultAtRestFileExistsQ[path] は平文か .sve のどちらかがあれば True。";
SourceVaultMigrateToEncrypted::usage =
  "SourceVaultMigrateToEncrypted[opts] は保管先の学生・成績のファイル (平文) を 1 件ずつ暗号化する (段 5)。既定は試し (\"DryRun\" -> True) で、分類ごとの件数と理由のコードだけを返す。opts: \"Classes\" (All か分類名の一覧)、\"MaxFiles\"、\"BackupManifest\" (Automatic = D:\\SourceVaultBackup の最新)、\"RequireBackup\" (True: 平文の SHA-256 がバックアップの目録と一致するファイルだけを移す)。本番は FE で、移す組を台帳の強制 (EnforcedGroups) に入れ、作業中は MAINTENANCE.json で他のカーネルの書き込みを止める。途中で止まってもやり直せる。細目は LocalState/atrest/migration の日誌。";
SourceVaultAtRestVerifyMigration::usage =
  "SourceVaultAtRestVerifyMigration[opts] は暗号化したファイルを復号し、平文の SHA-256 をバックアップの目録と比べて、分類ごとの件数 (MatchesBackup / DiffersFromBackup / NotInBackup / StillPlaintext / Both / Unreadable) だけを返す。";
SourceVaultDecryptStoreToPlaintext::usage =
  "SourceVaultDecryptStoreToPlaintext[opts] は暗号化したファイルを平文に戻す (バイト一致、元に戻す道具)。既定は試し。\"Unenforce\" -> True で、範囲に全部の分類が入る組の強制を外す。";
SourceVaultAtRestSetEnforced::usage =
  "SourceVaultAtRestSetEnforced[groups, \"Mode\" -> \"Add\" | \"Remove\" | \"Set\"] は台帳の EnforcedGroups (全部の機と service で、新しい書き込みを暗号化する組) を変える。足す組は準備 (訓練の合格) が要る。";
SourceVaultAtRestEndMaintenance::usage =
  "SourceVaultAtRestEndMaintenance[\"Force\" -> False] は移行の作業のロック (MAINTENANCE.json) を外す。別のカーネルが残したロックは \"Force\" -> True で外す。";
SourceVaultRotateClassKey::usage =
  "SourceVaultRotateClassKey[group] は鍵の組の鍵を交代させる (新しい版を作って紙の回復で包み、今の版を Retired に移す)。既存の暗号文は古い版で読める。訓練に合格した後、SourceVaultAtRestReencryptFile で新しい版に書き直す。段 1 の鍵を PRF に移すときと、紙が漏れたおそれがあるときに使う。";
SourceVaultAtRestReencryptFile::usage =
  "SourceVaultAtRestReencryptFile[path] は古い版の鍵で暗号化したファイルを、今の版の鍵で書き直す (中身は同じ)。今の版なら Current。";
SourceVaultAtRestViewFile::usage =
  "SourceVaultAtRestViewFile[bytes, name] は暗号化したデータを閲覧ソフトで開くための平文のファイルを、Dropbox の外 (LocalState/atrest/view) に作ってパスを返す。$SourceVaultAtRestViewTTL 秒 (既定 1800) を過ぎたものは次の呼び出しで消す。";
SourceVaultAtRestSweepViewFiles::usage =
  "SourceVaultAtRestSweepViewFiles[] は期限を過ぎた表示用の平文のファイルを消し、件数を返す。";
$SourceVaultAtRestViewTTL::usage =
  "$SourceVaultAtRestViewTTL は表示用の平文のファイルを残す秒数 (既定 1800)。";
SourceVaultAtRestResidualInventory::usage =
  "SourceVaultAtRestResidualInventory[] は本文以外に残る平文 (表示用・一時ファイル・webreports の学籍番号の名前・events の student: ・anonymize の config など) の件数だけを返す。まだ調べていない場所と、手で消す作業の一覧も添える。";
SourceVaultAtRestClassOfPath::usage =
  "SourceVaultAtRestClassOfPath[path] は保管先の中の位置から分類 (例 coursereports/gradebook → CourseGradebook、exams の -grading.wxf → ExamGrading、webreports → WebReport) を返す。分類表に無いもの・LocalState・不明な場所は Missing。";
SourceVaultAtRestFileNames::usage =
  "SourceVaultAtRestFileNames[pattern, dir, levels] は FileNames と同じだが、.sve を外した論理名で返す (平文と暗号文の両方を 1 つに)。一時ファイルは含めない。";
SourceVaultAtRestDeleteFile::usage =
  "SourceVaultAtRestDeleteFile[path] は平文と .sve の両方を消す。";
SourceVaultAtRestInventory::usage =
  "SourceVaultAtRestInventory[] は学生・成績の保管場所を走査し、分類ごとの件数 (平文・暗号文・両方・一時) とバイト数、段、鍵の組、強制の有無だけを返す (パスやハッシュは出さない)。";

(* ---- 段 1 の鍵を PRF で守る (2026-11-27、文書 13 の Y4・14 章) ---- *)
SourceVaultRotateClassKeyPRF::usage =
  "SourceVaultRotateClassKeyPRF[opts] は段 1 の鍵の組 (既定は全部) を、所有者のセキュリティキーで守る新しい版 (SVEF v2) に交代させる。版ごとに RSA-3072 の組の鍵を作り、公開鍵は台帳に置く (書き手はそれだけで書ける)。秘密鍵は、所有者の鍵ごとの PRF と紙の回復キーで包む。使用中の鍵ごとにタッチ + PIN を 1 回ずつ求める (鍵を挿し替える案内が出る)。今の版は退役させ、書き直すまで古い版の暗号文はそのまま読める。opts: \"Groups\" -> Automatic (台帳にある段 1 の組の全部) | {組..}、\"AllowSingleKey\" -> False。FE 専用。その後 SourceVaultRecoveryDrill[] に合格すると、新しい書き込みが新しい版になる。表で \"PRFOnly\" -> True の組 (nbcell・nbindex) は、台帳に無ければ \"Groups\" に名前を挙げたときにここで作る (版 1 から SVEF v2。戻り値の Created に入る)。";
SourceVaultAtRestAddOwnerKey::usage =
  "SourceVaultAtRestAddOwnerKey[name, opts] は、後から登録した所有者の鍵 name (SourceVaultOwnerKeyEnroll で登録簿に足した、使用中の鍵) を、PRF で守る鍵の組の既存の版 (今の版と退役した版) の受取人に足す。暗号文・組の鍵・公開鍵は変えないので、書き直しは要らない。既に受取人の鍵でタッチ + PIN を 1 回 (各版の秘密をほどく)、name の鍵で 1 回 (Bio は指紋) 求め、足した包みをその場でほどき直して確かめてから台帳に書く。opts: \"Groups\" -> Automatic (PRF で守る組の全部) | {組..}。FE 専用。返すのは状態・鍵の名前・足した版・足せなかった版と理由・ほどくのに使った鍵の名前・台帳の世代だけ。";
SourceVaultAtRestUnlock::usage =
  "SourceVaultAtRestUnlock[opts] は、PRF で守る鍵の組の暗号文を読めるように解錠する。セキュリティキーにタッチ + PIN を 1 回求め、組の秘密鍵を FE のカーネルのメモリにだけ置く。最長 2 時間・使わない 30 分で終わり、スリープ・画面ロックを見つけたら終わる。service には渡さない。opts: \"Groups\" -> Automatic、\"MaxSeconds\" -> 7200、\"IdleSeconds\" -> 1800 (どちらも上限より長くはできない)、\"Method\" -> \"Key\" | \"Paper\" (紙の回復キー)。返すのは状態だけ。";
SourceVaultAtRestLock::usage =
  "SourceVaultAtRestLock[] は解錠の期間をすぐに終える (メモリの組の秘密鍵を消す)。ノートブックの解錠 (SourceVaultNBEncUnlock) も一緒に閉じ、復号したセルの中身をメモリから消す (保存されていない機密セルの中身も、尋ねずに消える)。検索のために復号した索引 (SourceVaultNotebookSearch がメモリに持つもの) も捨てる。戻り値は <|\"Status\" -> \"Locked\", \"WasOpen\", \"Notebooks\" (閉じたノートブックの数), \"PendingDropped\" (消えた、保存されていない機密セルの数), \"IndexClosed\" (復号した索引を捨てたか)|>。";
(* ---- 尋ねられずに断った読み出しの記録 (2026-12-04) ---- *)
SourceVaultAtRestRefusalMark::usage =
  "SourceVaultAtRestRefusalMark[] は、このカーネルで「尋ねられずに断った読み出し」の通し番号 (整数) を返す。処理の前に取り、後で SourceVaultAtRestRefusalsSince に渡すと、その間に断った読み出しが分かる。尋ねられない評価は、Dynamic・既定の Button・ScheduledTask・ClaudeEval が実行する提案コード・FE の無いカーネル。";
SourceVaultAtRestRefusalsSince::usage =
  "SourceVaultAtRestRefusalsSince[mark] は、mark より後に「尋ねられずに断った読み出し」をまとめて返す: <|Count, KeyGroups, Categories, Classes (分類 → 件数), Reasons (理由のタグ → 件数)|>。呼び出し側 (ClaudeEval の runtime など) が、結果の空・Missing・Failed を「データが無い」と取り違えないために使う。メモリにだけ持ち、パス・中身・鍵は含まない。";
(* ---- 尋ねられる評価かどうかと、評価の中の区切り (2026-12-04) ---- *)
SourceVaultAtRestCanAskQ::usage =
  "SourceVaultAtRestCanAskQ[] は、今の評価が「読むときの問い合わせ」(窓 → PIN + タッチ) を出せる評価なら True を返す。FE のセルの評価と Method -> \"Queued\" の Button は True、Dynamic・既定の Button・ScheduledTask・FE の無いカーネルは False。";
SourceVaultAtRestWithReadScope::usage =
  "SourceVaultAtRestWithReadScope[expr] は expr を、読むときの解錠の「ひと区切り」として評価し、<|\"Value\" -> 値, \"Unlocked\" -> {組..}, \"Declined\" -> {組..}|> を返す。区切りの外で開いた読むときの解錠は中では使えず (必ず尋ね直す)、中で開いた解錠は出るときに閉じる。Unlocked は中で所有者が解錠した組、Declined は取り消した (か、ほどけなかった) 組。opts: \"Input\" -> 文字列 (問い合わせの窓に「評価中の入力」として出す、呼び出し側の説明。240 字まで)。Method -> \"Queued\" の Button のように In の番号が進まない評価から、ひとまとまりの処理を走らせるときに使う (ClaudeEval が、承認された式を実行するとき)。範囲を狭めるだけで、尋ねられない評価を尋ねられるようにはしない。SourceVaultAtRestUnlock[] の解錠は、中でもそのまま使える。";
SourceVaultAtRestReencryptStore::usage =
  "SourceVaultAtRestReencryptStore[opts] は、暗号化したファイルのうち今の版でないものを今の版で書き直す (鍵の交代の後)。既定は試し (\"DryRun\" -> True) で、組と版ごとの件数だけを返す。本番は \"MaxFiles\" (既定 500) ずつ。古い版 (SVEF v1) を読むのはこの機の鍵ストアの古い鍵で、新しい版 (v2) を書くのは公開鍵なので、解錠は要らない。作業中は MAINTENANCE.json で他のカーネルの書き込みを止める。やり直せる。";
SourceVaultAtRestPurgeRetiredKeys::usage =
  "SourceVaultAtRestPurgeRetiredKeys[opts] は、退役した版のうち使う暗号文が 1 件も残っていない版の鍵を、この機の鍵ストアと台帳 (紙の回復の包みを含む) から外す。取り消せない。既定は試し (\"DryRun\" -> True) で、版ごとの残りの件数と外せるかだけを返す。本番は FE で、確認の窓と、所有者の鍵のタッチ + PIN の署名が要る。別の機で外した版の鍵がこの機に残っていれば、その署名を確かめてから外す (新しいタッチは要らない)。暗号文をファイルでなくセルや索引に置く組 (nbcell・nbindex) の古い版は、ここでは数えられないので、\"InlineUsage\" -> <|組 -> <|\"Complete\" -> True, \"Usage\" -> <|版 -> 数|>, \"CheckedAtUnix\" -> 数えた時刻, \"Notes\" -> {確認の窓に出す文}|>|> で数えた結果を渡されたときだけ外す (10 分以内に数え終わり、その版の数が 0 のとき)。ふつうは SourceVaultNBEncPurgeOldKeys が数えてから呼ぶ。外した版の鍵は、解錠の期間のメモリからも消す。";

(* ---- ファイルを持たない暗号文 (2026-12-04、文書 16 の Inc1: ノートブックのセルと索引の断片) ---- *)
SourceVaultAtRestEncodeBytes::usage =
  "SourceVaultAtRestEncodeBytes[bytes, group, logicalPath, opts] は bytes を鍵の組 group の今の版で暗号化し、SVEF のバイト列を返す (ファイルは書かない)。group は表で \"Inline\" -> True の組 (nbcell・nbindex)。logicalPath は \"<group>/<名前>\" の形で、MAC で縛る (別の場所の暗号文と入れ替えられない)。段 1 の組は、セキュリティキーで守る版 (SVEF v2) のときだけ書く: 書くのに使うのは公開鍵だけで、キーに触れない。返す前にその場で復号して一致を確かめる。opts: \"PL\" -> Automatic (1.0 とみなす)、\"PLProvenance\" -> \"Declared\"、\"ClassId\" -> \"Inline\"、\"MediaType\"。返すのは <|Status, Bytes (暗号文), Digest, KeyGroup, KeyVersion, KeyFingerprint, Scheme, Tier, PlaintextLength|>。準備ができていなければ Failure (呼び出し側は平文のまま置かない)。";
SourceVaultAtRestVerifyBytes::usage =
  "SourceVaultAtRestVerifyBytes[bytes, logicalPath] は SourceVaultAtRestEncodeBytes の暗号文の MAC と論理パスを確かめ、平文の見出し (鍵の組・版・方式・段・PL・分類・長さ・作った時刻) を返す。復号しないので解錠は要らない。";
SourceVaultAtRestDecodeBytes::usage =
  "SourceVaultAtRestDecodeBytes[{bytes..}, {logicalPath..}, opts] は SourceVaultAtRestEncodeBytes の暗号文をまとめて復号する。セキュリティキーで守る版は、SourceVaultAtRestUnlock[] の解錠があればそれを使い、無ければ確認の窓を 1 回出して、PIN + タッチ 1 回で、要る組の要る版だけをほどく。ほどいた組の秘密鍵はこの呼び出しの中だけで使い、メモリに残さない。尋ねるのは FE の通常の評価 (セルの評価、Method -> \"Queued\" の Button) だけで、Dynamic・既定の Button・タスクからは尋ねない。opts: \"Purpose\" (決まった用途名。nbcell-read・nbcell-edit・nbindex-search・nbindex-merge・person-lookup・person-lookup-roster)、\"Description\" (窓に添える呼び出し側の説明)、\"AskAgain\" -> False (True なら、同じ評価の中で取消した後でも尋ね直す。所有者の操作 1 回ごとに呼ぶところで使う)。用途 person-lookup (と person-lookup-roster) は学生で引く入口のためのもので、窓を出すときだけ、名簿 roster・成績 grades の組も同じ窓に挙げて同じタッチでほどき、その 2 組の鍵だけを読むときの問い合わせと同じ期間 (この評価の中・使わない 60 秒・最長 10 分) 持つ (索引の組 nbindex の鍵は捨てる。2 時間の解錠やこの評価の読むときの解錠に入っている組・この評価で取り消した組は挙げない)。返すのは <|Status, Results (ByteArray か Failure の一覧), Decoded, Failed, Method, KeyName, Reasons, AlsoOpened (ついでに開いた組の一覧。ふつうは {})|>。SourceVaultAtRestDecodeBytes[bytes, logicalPath, opts] は 1 件 (形は同じ)。";

Begin["`AtRestPrivate`"];

(* ------------------------------------------------------------
   分類表 (2026-11-14 所有者の決定)
   ------------------------------------------------------------ *)
$iATDecided = "2026-11-14";
iATEntry[pl_, group_, cat_] := <|"PL" -> pl, "Provenance" -> "Declared", "KeyGroup" -> group,
  "Category" -> cat, "DecidedAt" -> $iATDecided, "DecidedBy" -> "Owner"|>;

If[! AssociationQ[$SourceVaultKeyGroups],
  $SourceVaultKeyGroups = <|
    "grades" -> <|"Tier" -> 1, "Category" -> "成績・採点"|>,
    "pseudonym" -> <|"Tier" -> 1, "Category" -> "匿名化を戻す対応表"|>,
    "submissions" -> <|"Tier" -> 1, "Category" -> "提出物・採点の投影"|>,
    "roster" -> <|"Tier" -> 1, "Category" -> "名簿・履修者・レポート"|>,
    "derived" -> <|"Tier" -> 2, "Category" -> "匿名化済み・派生"|>|>];

If[! AssociationQ[$SourceVaultClassPrivacyRegistry],
  $SourceVaultClassPrivacyRegistry = Join[
    AssociationMap[iATEntry[0.98, "grades", "成績・採点"] &,
      {"ZelkovaGradeSnapshot", "CerezoExamRun", "CerezoExamScoreSummary", "CerezoFinalGradeReview",
       "ExamGrading", "CourseGradebook", "CourseSummaryGrades"}],
    AssociationMap[iATEntry[0.98, "pseudonym", "匿名化を戻す対応表"] &,
      {"PseudonymMap", "AnnotationBinding"}],
    AssociationMap[iATEntry[0.98, "submissions", "提出物・採点の投影"] &,
      {"CerezoCollectionRun", "CerezoCollectionSubmissionVersion", "CerezoCollectionCatalog",
       "CerezoGradingProjection", "Blob"}],
    AssociationMap[iATEntry[0.98, "roster", "名簿・履修者・レポート"] &,
      {"CourseEnrollment", "CourseRoster", "WebReport"}],
    AssociationMap[iATEntry[0.9, "derived", "匿名化済み・派生"] &,
      {"AnnotationContent", "AnonymizationPlan", "CloudTransportResult", "DerivedArtifact",
       "DeclassificationPublication"}]]];

(* 2026-11-30 追加 (所有者の依頼: 班の定義は PL 1.0): 科目のグループ (クラス分け) と班の名簿
   coursereports/groups/<科目>.wxf を名簿と同じ roster の組 (段 1) に入れる。
   上の表は「無ければ作る」なので、既に表を持つカーネルで読み直しても足りるよう別に足す *)
If[AssociationQ[$SourceVaultClassPrivacyRegistry] &&
    ! KeyExistsQ[$SourceVaultClassPrivacyRegistry, "CourseGroups"],
  $SourceVaultClassPrivacyRegistry = Append[$SourceVaultClassPrivacyRegistry,
    "CourseGroups" -> Append[iATEntry[0.98, "roster", "名簿・履修者・レポート"], "DecidedAt" -> "2026-11-30"]]];

(* 2026-12-04 追加 (文書 16 の決定 D5): ノートブックのセル (nbcell) と、その索引 (nbindex) の鍵の組。どちらも段 1。
   "PRFOnly" = 生まれたときからセキュリティキーで守る版 (SVEF v2) だけを持つ。共通鍵の版 (SVEF v1) を作らないので、
     SourceVaultAtRestSetup / SourceVaultEnsureClassKey では作らず、SourceVaultRotateClassKeyPRF に名前を挙げて作る。
   "Inline" = 暗号文をファイルでなくセルの TaggingRules などに置く組 (SourceVaultAtRestEncodeBytes / DecodeBytes が扱う)。
   分類表 ($SourceVaultClassPrivacyRegistry) には足さない: 保管先のファイルの分類ではないので、移行や集計の対象にしない。
   既に表を持つカーネルで読み直しても足りるよう、無い組だけを足す *)
Scan[Function[kv, If[AssociationQ[$SourceVaultKeyGroups] && ! KeyExistsQ[$SourceVaultKeyGroups, First[kv]],
    $SourceVaultKeyGroups = Append[$SourceVaultKeyGroups, kv]]],
  {"nbcell" -> <|"Tier" -> 1, "Category" -> "ノートブックのセル", "PRFOnly" -> True, "Inline" -> True|>,
   "nbindex" -> <|"Tier" -> 1, "Category" -> "ノートブックの索引", "PRFOnly" -> True, "Inline" -> True|>,
   (* 2026-12-12 追加 (文書 16 の 11.40 節、所有者の決定「OS の鍵で暗号化まで作る」): 段 2 のノートブックのセル。
      共通鍵の版 (SVEF v1) で、鍵は OS の鍵ストアに置く (読むときにセキュリティキーは要らない)。
      SourceVaultEnsureClassKey["nbcell2"] (か SourceVaultAtRestSetup[]) で作り、紙の回復の訓練に合格すると使える *)
   "nbcell2" -> <|"Tier" -> 2, "Category" -> "ノートブックのセル (秘匿 2)", "Inline" -> True|>}];
iATPRFOnlyQ[g_] := TrueQ[Lookup[Lookup[$SourceVaultKeyGroups, g, <||>], "PRFOnly", False]];
iATInlineGroupQ[g_] := TrueQ[Lookup[Lookup[$SourceVaultKeyGroups, g, <||>], "Inline", False]];

If[! MatchQ[$SourceVaultStoreAccessLevels, _List], $SourceVaultStoreAccessLevels = Automatic];
If[! ListQ[$SourceVaultAtRestEnforce], $SourceVaultAtRestEnforce = {}];

(* 2026-12-23 追加 (所有者の決定: 「レポートだが、卒論関連ファイルは暗号化不要」): 保存時に暗号化しない分類。
   卒論発表会の提出物は、授業のレポートと同じ形 (run・版・ファイル) で取り込むが、分類を分けて平文で置く。
   分類表 ($SourceVaultClassPrivacyRegistry) には足さない: 分類表は「暗号化する分類」の表で、移行 (SourceVaultMigrateToEncrypted) と
   書き手はそこに載った分類だけを暗号化する。ここは「調べ忘れ」ではなく「決めて外した」ことを残すための表で、集計
   (SourceVaultAtRestInventory) が "Exempt" -> True と段 3 で示す。
   決めたのは保存時の暗号化だけ。レコードの PrivacyLevel (どの LLM に見せてよいか) は取り込みの側が別に持つ。
   既に表を持つカーネルで読み直しても足りるよう、無い分類だけを足す *)
If[! AssociationQ[$SourceVaultAtRestExemptClasses], $SourceVaultAtRestExemptClasses = <||>];
Scan[Function[c, If[! KeyExistsQ[$SourceVaultAtRestExemptClasses, c],
    $SourceVaultAtRestExemptClasses = Append[$SourceVaultAtRestExemptClasses,
      c -> <|"Category" -> "卒論関連 (暗号化しない)", "Provenance" -> "Declared",
        "DecidedAt" -> "2026-12-23", "DecidedBy" -> "Owner"|>]]],
  {"ThesisCollectionRun", "ThesisCollectionSubmissionVersion", "ThesisBlob"}];

(* 分類表に載っている分類は、ここに書いても外れない (分類表が先) *)
SourceVaultAtRestExemptClassQ[classId_String] := AssociationQ[$SourceVaultAtRestExemptClasses] &&
  KeyExistsQ[$SourceVaultAtRestExemptClasses, classId] && ! KeyExistsQ[$SourceVaultClassPrivacyRegistry, classId];
SourceVaultAtRestExemptClassQ[_] := False;

SourceVaultAtRestClassInfo[classId_String] := Module[{e = Lookup[$SourceVaultClassPrivacyRegistry, classId, Missing[]]},
  Which[
    AssociationQ[e],
      Join[e, <|"ClassId" -> classId, "Registered" -> True,
        "Tier" -> Lookup[Lookup[$SourceVaultKeyGroups, e["KeyGroup"], <||>], "Tier", Missing[]]|>],
    (* 2026-12-23: 所有者が暗号化しないと決めた分類。分類表には無い ("Registered" -> False) ので書き手は暗号化しない *)
    SourceVaultAtRestExemptClassQ[classId],
      Join[Replace[$SourceVaultAtRestExemptClasses[classId], Except[_Association] -> <||>],
        <|"ClassId" -> classId, "Registered" -> False, "Exempt" -> True, "PL" -> Missing["NotDeclared"],
          "KeyGroup" -> Missing["Exempt"], "Tier" -> 3|>],
    True,
      <|"ClassId" -> classId, "Registered" -> False, "PL" -> 1.0, "Provenance" -> "Unknown",
        "KeyGroup" -> Missing["Unclassified"], "Tier" -> 1|>]];

(* 段の決め方 (2026-12-29 に、ファイルとセルで 1 つの式にそろえた。セルの側は nbenc の iNBETier で、これを呼ぶだけ):
   PL 0.95 以上は段 1。PL が保管先の AccessLevel を少しでも超えれば段 2。端数は丸めず、許容差も置かない (迷ったら厳しい側)。
   ちょうど同じなら段 3 (文書 16 の 11.43 節の所有者の決定) *)
SourceVaultAtRestTier[pl_?NumericQ, al_?NumericQ] := Which[N[pl] >= 0.95, 1, N[pl] <= N[al], 3, True, 2];

(* ------------------------------------------------------------
   保管先と AccessLevel
   ------------------------------------------------------------ *)
iATNorm[p_String] := ToLowerCase[StringTrim[StringReplace[p, "/" -> "\\"], "\\"]];

iATRootValue[key_String] := Module[{v = Quiet @ Check[SourceVault`SourceVaultRoot[key], $Failed]},
  If[StringQ[v] && v =!= "", v, Missing[]]];

iATStores[] := Module[{core, pv, ls, out = {}},
  If[ListQ[$SourceVaultStoreAccessLevels], Return[$SourceVaultStoreAccessLevels]];
  core = Quiet @ Check[SourceVault`SourceVaultCoreRoot[], $Failed];
  pv = iATRootValue["PrivateVault"];
  ls = iATRootValue["LocalState"];
  If[StringQ[core], AppendTo[out, <|"Store" -> "PrivateVault", "Root" -> core, "AccessLevel" -> 0.5|>]];
  If[StringQ[pv] && (! StringQ[core] || iATNorm[pv] =!= iATNorm[core]),
    AppendTo[out, <|"Store" -> "PrivateVault", "Root" -> pv, "AccessLevel" -> 0.5|>]];
  With[{base = If[StringQ[pv], pv, core]},
    If[StringQ[base],
      AppendTo[out, <|"Store" -> "WebReports", "Root" -> FileNameJoin[{DirectoryName[base], "webreports"}], "AccessLevel" -> 0.5|>]]];
  If[StringQ[ls], AppendTo[out, <|"Store" -> "LocalState", "Root" -> ls, "AccessLevel" -> 0.94|>]];
  out];

SourceVaultAtRestStoreOf[path_String] := Module[{np = iATNorm[path], hits},
  hits = Select[iATStores[], StringStartsQ[np, iATNorm[#Root] <> "\\"] &];
  If[hits === {},
    <|"Store" -> "Unknown", "Root" -> Missing[], "AccessLevel" -> 0, "LogicalPath" -> StringReplace[np, "\\" -> "/"]|>,
    With[{h = Last[SortBy[hits, StringLength[#Root] &]]},
      (* 照合は小文字で、論理パスは元の大文字・小文字のまま (分類名が CamelCase のため) *)
      Join[h, <|"LogicalPath" -> StringReplace[
        StringDrop[StringTrim[StringReplace[path, "/" -> "\\"], "\\"], StringLength[iATNorm[h["Root"]]] + 1], "\\" -> "/"]|>]]]];

(* 強制する鍵の組 (2026-11-14、段 5) = $SourceVaultAtRestEnforce (このカーネルだけ) ∪ 台帳の EnforcedGroups
   (台帳は Dropbox で同期するので、全部の機と service に効く)。台帳の写しはあるのに検証できない・巻き戻された・消えたときは、
   分類表の全部の組を強制とみなす (鍵の無い機が平文を書かないように)。読むのは 10 秒に 1 回まで。 *)
If[! ListQ[$iATEnforcedCache], $iATEnforcedCache = {0, Null, {}}];
iATEnforcedGroups[] := Module[{now = AbsoluteTime[], macQ = NBAccess`NBKeyMaterialExistsQ[$iATKeyringMacRef], rd, g},
  If[now - $iATEnforcedCache[[1]] < 10 && $iATEnforcedCache[[2]] === macQ,
    Return[Union[$SourceVaultAtRestEnforce, $iATEnforcedCache[[3]]]]];
  rd = iATReadKeyring[];
  g = Which[
    (* 鍵の無い機 (台帳の MAC を確かめられない): 写しに書かれた強制の組を検証なしで使う。台帳を作っただけ (移行の前) なら
       空なので、その機の今の書き込みは止まらない。移行した組は、その機で SourceVaultRecoverKeys を済ませるまで書けない。 *)
    FailureQ[rd] && rd[[1]] === "KeyringInvalid",
      Union @@ Append[Lookup[Lookup[#, "Ring", <||>], "EnforcedGroups", {}] & /@ (iATReadRingFile /@ Select[iATKeyringPaths[], FileExistsQ]), {}],
    FailureQ[rd], Keys[$SourceVaultKeyGroups],   (* 巻き戻し・消失: 全部の組を強制 *)
    rd["Status"] === "Empty", {},
    True, Lookup[rd["Ring"], "EnforcedGroups", {}]];
  If[! ListQ[g] || ! AllTrue[g, StringQ], g = Keys[$SourceVaultKeyGroups]];
  $iATEnforcedCache = {now, macQ, g};
  Union[$SourceVaultAtRestEnforce, g]];
iATResetEnforcedCache[] := ($iATEnforcedCache = {0, Null, {}});

(* 移行中のロック (段 5): PrivateVault/atrest/MAINTENANCE.json (Dropbox で他の機にも見える)。
   ロックを持たないカーネルからの分類表の分類の書き込みは、暗号化の書き込みへ回して StoreLocked で止める。 *)
If[! ValueQ[$iATMaintenanceRun], $iATMaintenanceRun = None];
iATMaintPath[] := Module[{pv = iATRootValue["PrivateVault"], core = Quiet @ Check[SourceVault`SourceVaultCoreRoot[], $Failed], base},
  base = Which[StringQ[pv], pv, StringQ[core], core, True, Missing[]];
  If[StringQ[base], FileNameJoin[{base, "atrest", "MAINTENANCE.json"}], Missing[]]];
iATMaintenanceInfo[] := Module[{p = iATMaintPath[]},
  If[StringQ[p] && FileExistsQ[p],
    With[{a = Quiet @ Check[ImportByteArray[iATReadFile[p], "RawJSON"], $Failed]}, If[AssociationQ[a], a, <|"RunId" -> "unreadable"|>]],
    None]];
iATMaintenanceForeignQ[] := With[{m = iATMaintenanceInfo[]}, AssociationQ[m] && Lookup[m, "RunId", ""] =!= $iATMaintenanceRun];

SourceVaultAtRestShouldEncryptQ[path_String, classId_String] := Module[{ci = SourceVaultAtRestClassInfo[classId], st},
  If[! TrueQ[ci["Registered"]], Return[False]];
  st = SourceVaultAtRestStoreOf[path];
  If[SourceVaultAtRestTier[ci["PL"], st["AccessLevel"]] >= 3, Return[False]];
  If[iATMaintenanceForeignQ[], Return[True]];
  MemberQ[iATEnforcedGroups[], ci["KeyGroup"]]];

(* ------------------------------------------------------------
   小さな部品
   ------------------------------------------------------------ *)
iATNowIso[] := DateString[TimeZoneConvert[Now, 0], {"Year", "-", "Month", "-", "Day", "T", "Hour", ":", "Minute", ":", "Second", "Z"}];
iATU32[n_Integer] := ByteArray[IntegerDigits[n, 256, 4]];
iATReadU32[ba_ByteArray, i_Integer] := FromDigits[Normal[ba[[i ;; i + 3]]], 256];
iATHexToBytes[h_String] := ByteArray[FromDigits[#, 16] & /@ StringPartition[h, 2]];
iATBytesToHex[b_ByteArray] := StringJoin[IntegerString[#, 16, 2] & /@ Normal[b]];
iATSha256[b_ByteArray] := Hash[b, "SHA256", "ByteArray"];
iATHmac[key_ByteArray, msg_String] := iATHexToBytes[SourceVault`SourceVaultHMACSHA256Hex[key, StringToByteArray[msg, "UTF-8"]]];
iATCJson[a_] := SourceVault`SourceVaultCanonicalJSONBytes[a];
iATMachine[] := ToLowerCase[ToString[$MachineName]];
iATFail[tag_String, msg_String, extra_Association : <||>] :=
  Failure[tag, Join[<|"MessageTemplate" -> msg|>, extra]];

iATLocalStateDir[] := Module[{ls = iATRootValue["LocalState"]},
  If[StringQ[ls], ls, FileNameJoin[{$TemporaryDirectory, "SourceVault-LocalState"}]]];
iATEnsureDir[d_String] := If[! DirectoryQ[d], Quiet @ CreateDirectory[d, CreateIntermediateDirectories -> True]];

iATWriteBytesFile[path_String, bytes_ByteArray] := Module[{s},
  s = OpenWrite[path, BinaryFormat -> True];
  If[Head[s] =!= OutputStream, Return[$Failed]];
  WithCleanup[BinaryWrite[s, bytes], Close[s]];
  path];

(* ファイルの読み込みは、毎回新しく開いたストリームで行い、大きさが FileByteCount と一致するかを確かめる (2026-11-14)。
   ReadByteArray[パス] は、同じファイルを開いたままのストリームがカーネルにあると、それを使い回して今の位置から読む
   (再現: 100 バイトのうち 70 バイト)。所有者の FE の移行の試しで、1 件の snapshot が欠けて読まれ、目録と合わずに止まった。 *)
iATReadFile[p_String] := Module[{s, b, n},
  s = Quiet @ Check[OpenRead[p, BinaryFormat -> True], $Failed];
  If[Head[s] =!= InputStream, Return[$Failed]];
  b = WithCleanup[Quiet @ ReadByteArray[s], Close[s]];
  If[b === EndOfFile, b = StringToByteArray["", "UTF-8"]];
  n = Quiet @ Check[FileByteCount[p], -1];
  If[ByteArrayQ[b] && Length[b] === n, b, $Failed]];

(* Windows では、書いた直後のファイルを Dropbox・Defender・検索の索引などが開いていて、置き換え (改名) や削除が一時的に
   断られることがある (2026-11-14 の本番の SourceVaultAtRestSetup[] で、台帳の Dropbox 側の写しの置き換えが 1 回断られ、
   KeyringWriteFailed で止まった)。0.25 秒ずつ待って最大 20 回 (約 5 秒) 試す。 *)
iATRenameRetry[src_String, dst_String] := Module[{ok = False, i = 0},
  While[! ok && i < 20,
    ok = TrueQ[Quiet @ Check[RenameFile[src, dst, OverwriteTarget -> True]; True, False]];
    If[! ok, i++; Pause[0.25]]];
  ok];
iATDeleteRetry[p_String] := Module[{i = 0},
  While[FileExistsQ[p] && i < 20,
    Quiet @ Check[DeleteFile[p], Null];
    If[FileExistsQ[p], i++; Pause[0.25]]];
  ! FileExistsQ[p]];

(* 一時ファイルのパス (2026-12-29、nbenc の iNBETmpPathFor と同じ考え方): ふだんは <パス>.tmp.<8 桁>。それが Windows のパスの上限
   (ファイル 259 字・フォルダ 247 字。2026-12-29 に実測) に近いときは、同じフォルダの短い名前 .tmp.<6 桁> にする (11 字なので、
   作れるフォルダなら必ず 259 字に収まる)。短い名前もファイル名に ".tmp." を含むので、残骸として数えられ、一覧や移行の対象にはならない *)
$iATMaxTmpPathLength = 255;
iATTmpPathFor[path_String] := With[{t = path <> ".tmp." <> IntegerString[RandomInteger[{0, 36^8 - 1}], 36, 8]},
  If[StringLength[t] <= $iATMaxTmpPathLength, t,
    FileNameJoin[{DirectoryName[path], ".tmp." <> IntegerString[RandomInteger[{0, 36^6 - 1}], 36, 6]}]]];
(* 書けなかった後で、理由がパスの長さかを見る。長いパスを扱える環境もあるので、書く前に長さだけで断ることはしない *)
iATPathTooLongQ[path_String] := StringLength[path] > 259 || StringLength[StringTrim[DirectoryName[path], "\\"]] > 247;
iATWriteFail[path_String, tag_String, msg_String] := If[iATPathTooLongQ[path],
  iATFail["AtRestPathTooLong", "暗号文のパスが長すぎて書けませんでした (" <> ToString[StringLength[path]] <>
    " 字。Windows の上限は、ふつうファイル 259 字・フォルダ 247 字)。元のファイルはそのままです。平文では書きません。", <|"PathLength" -> StringLength[path]|>],
  iATFail[tag, msg]];

(* 一時ファイル (同じフォルダ) → 読み直して一致 → 改名。中身は呼び出し側の責任 (台帳・SVEF は暗号文か公開情報だけ)。 *)
iATAtomicWrite[path_String, bytes_ByteArray] := Module[{tmp, back},
  iATEnsureDir[DirectoryName[path]];
  tmp = iATTmpPathFor[path];
  If[iATWriteBytesFile[tmp, bytes] === $Failed, Return[$Failed]];
  back = Quiet @ Check[iATReadFile[tmp], $Failed];
  If[back =!= bytes, Quiet @ DeleteFile[tmp]; Return[$Failed]];
  If[! iATRenameRetry[tmp, path], iATDeleteRetry[tmp]; Return[$Failed]];
  path];

(* ファイルごとのロック (LocalState、ディレクトリの作成は原子的)。120 秒より古いロックは捨てる。 *)
SetAttributes[iATWithLock, HoldRest];
iATWithLock[path_String, body_] := Module[{dir, lock, got = False, i = 0, r},
  dir = FileNameJoin[{iATLocalStateDir[], "atrest", "locks"}]; iATEnsureDir[dir];
  lock = FileNameJoin[{dir, StringTake[Hash[iATNorm[path], "SHA256", "HexString"], 24] <> ".lock"}];
  While[! got && i < 200,
    got = Quiet @ Check[CreateDirectory[lock]; True, False];
    If[! got,
      With[{age = Quiet @ Check[AbsoluteTime[] - AbsoluteTime[FileDate[lock, "Modification"]], 0]},
        If[NumericQ[age] && age > 120, Quiet @ DeleteDirectory[lock]]];
      Pause[0.05]; i++]];
  If[! got, Return[iATFail["AtRestLockUnavailable", "暗号化の書き込みのロックを取れませんでした。少し待ってからやり直してください。"]]];
  (* 中断されてもロックは外す。中のメッセージは握りつぶさない (失敗は Failure で返る)。 *)
  r = WithCleanup[body, Quiet @ DeleteDirectory[lock]];
  If[r === $Failed, iATFail["AtRestWriteFailed", "暗号化の書き込みに失敗しました。元のファイルはそのままです。"], r]];

(* ------------------------------------------------------------
   鍵の台帳 (svkeyring.json)
   ------------------------------------------------------------ *)
$iATKeyringMacRef = "SourceVault:keyring:mac:v1";
(* 鍵の名前は版つき (2026-11-14 の比較レビュー 5 章の 5 を受けて): 鍵を交代させたら v2, v3, .. を作り、
   古い版は台帳の Retired に残す (古い版で暗号化したファイルを書き直し終えるまで要る)。 *)
iATKeyRefs[group_String, v_Integer : 1] := <|"Enc" -> "SourceVault:dek:v" <> ToString[v] <> ":" <> group <> ":enc",
  "Mac" -> "SourceVault:dek:v" <> ToString[v] <> ":" <> group <> ":mac"|>;
iATEntryVersion[e_Association] := Lookup[e, "KeyVersion", 1];
(* 2026-11-27: SVEF v2 (PRF で守る版) は暗号化の共通鍵を鍵ストアに持たない (Enc は Null)。MAC 鍵だけが H0 *)
iATEntryRefs[e_Association] := <|"Enc" -> Lookup[e, "EncKeyRef", Null], "Mac" -> e["MacKeyRef"]|>;
(* 台帳の組の項目 → 今の版と退役した版の鍵の組の一覧。Scheme は "svef1" (共通鍵) か "svef2" (PRF)、Record はその版の台帳の項目 *)
iATEntryKeySets[e_Association] := Join[
  {<|"Version" -> iATEntryVersion[e], "Scheme" -> Lookup[e, "Scheme", "svef1"], "Refs" -> iATEntryRefs[e],
     "EncFingerprint" -> Lookup[e, "EncFingerprint", Null], "MacFingerprint" -> e["MacFingerprint"],
     "Recovery" -> Lookup[Lookup[e, "Recipients", <||>], "Recovery", Null], "Current" -> True, "Record" -> e|>},
  Function[r, <|"Version" -> r["KeyVersion"], "Scheme" -> Lookup[r, "Scheme", "svef1"],
     "Refs" -> <|"Enc" -> Lookup[r, "EncKeyRef", Null], "Mac" -> r["MacKeyRef"]|>,
     "EncFingerprint" -> Lookup[r, "EncFingerprint", Null], "MacFingerprint" -> r["MacFingerprint"],
     "Recovery" -> Lookup[r, "Recovery", Null], "Current" -> False, "Record" -> r|>] /@ Lookup[e, "Retired", {}]];
(* 鍵の操作の試し直し (2026-11-14): SystemCredential からの鍵の読み出しは、まれに一時的に失敗する
   (本番の移行で 7,169 件中 1 件が SVEFEncryptFailed。同じ鍵で前後のファイルは暗号化できていた)。
   読み出しの失敗を「MAC が合わない (改ざん)」と取り違えないよう、$Failed / Missing のときだけ 0.2 秒おいて 3 回まで試す。 *)
iATKeyRetry[f_] := Module[{r = $Failed, i = 0},
  While[i < 3,
    r = f[];
    If[r =!= $Failed && ! MissingQ[r], Break[]];
    i++; Pause[0.2]];
  r];
iATFp[ref_String] := iATKeyRetry[NBAccess`NBKeyMaterialFingerprint[ref] &];
iATMacHex[ref_String, bytes_ByteArray] := iATKeyRetry[NBAccess`NBMacWithKeyRef[ref, bytes] &];

iATKeySetPresentQ[ks_Association] := If[Lookup[ks, "Scheme", "svef1"] === "svef2",
  StringQ[ks["Refs"]["Mac"]] && iATFp[ks["Refs"]["Mac"]] === ks["MacFingerprint"],
  StringQ[ks["Refs"]["Enc"]] && iATFp[ks["Refs"]["Enc"]] === ks["EncFingerprint"] &&
  iATFp[ks["Refs"]["Mac"]] === ks["MacFingerprint"]];

iATKeyringDirs[] := Module[{core = Quiet @ Check[SourceVault`SourceVaultCoreRoot[], $Failed], pv = iATRootValue["PrivateVault"], ls = iATRootValue["LocalState"]},
  DeleteDuplicatesBy[Select[{
      If[StringQ[pv], FileNameJoin[{pv, "keyring"}], If[StringQ[core], FileNameJoin[{core, "keyring"}], Missing[]]],
      If[StringQ[ls], FileNameJoin[{ls, "keyring"}], Missing[]]}, StringQ], iATNorm]];
iATKeyringPaths[] := FileNameJoin[{#, "svkeyring.json"}] & /@ iATKeyringDirs[];

iATRingMac[ring_Association] := iATMacHex[$iATKeyringMacRef, iATCJson[KeyDrop[ring, "Mac"]]];

(* 1 つの写しを読む: <|Ring, Valid (True | False | "Unverified"), Path|> *)
iATReadRingFile[path_String] := Module[{bytes, ring, mac},
  bytes = Quiet @ Check[iATReadFile[path], $Failed];
  If[Head[bytes] =!= ByteArray, Return[<|"Path" -> path, "Valid" -> False, "Reason" -> "Unreadable"|>]];
  ring = Quiet @ Check[ImportByteArray[bytes, "RawJSON"], $Failed];
  If[! AssociationQ[ring] || Lookup[ring, "Type", ""] =!= "SourceVaultKeyring",
    Return[<|"Path" -> path, "Valid" -> False, "Reason" -> "NotAKeyring"|>]];
  If[! NBAccess`NBKeyMaterialExistsQ[$iATKeyringMacRef],
    Return[<|"Path" -> path, "Ring" -> ring, "Valid" -> "Unverified", "Reason" -> "KeyringMacKeyMissing"|>]];
  mac = iATRingMac[ring];
  If[StringQ[mac] && StringQ[Lookup[ring, "Mac", Null]] && SourceVault`SourceVaultConstantTimeEqualQ[mac, ring["Mac"]],
    <|"Path" -> path, "Ring" -> ring, "Valid" -> True|>,
    <|"Path" -> path, "Ring" -> ring, "Valid" -> False, "Reason" -> "MacMismatch"|>]];

(* 世代の下限 (2026-11-14、比較レビュー 6 章の「旧バックアップ復元」を受けて):
   この機で見た最大の世代を LocalState (Dropbox の外) に、台帳の MAC 鍵の MAC つきで覚える。
   それより古い台帳は使わない。台帳を古い正当な版に戻されると、作り直す前の (漏れたかもしれない) 紙の回復の
   公開鍵で新しい鍵を包んでしまうため。台帳の MAC 鍵が無い機 (新しい機・回復の前) では下限を確かめられない。 *)
iATFloorPath[] := FileNameJoin[{iATLocalStateDir[], "atrest", "keyring.floor.json"}];
iATFloorMac[g_Integer] := iATMacHex[$iATKeyringMacRef, iATCJson[<|"Purpose" -> "keyring floor", "Generation" -> g|>]];
iATReadFloor[] := Module[{p = iATFloorPath[], a, mac},
  If[! FileExistsQ[p] || ! NBAccess`NBKeyMaterialExistsQ[$iATKeyringMacRef], Return[0]];
  a = Quiet @ Check[ImportByteArray[iATReadFile[p], "RawJSON"], $Failed];
  If[! AssociationQ[a] || ! IntegerQ[Lookup[a, "Generation", Null]], Return[0]];
  mac = iATFloorMac[a["Generation"]];
  If[StringQ[mac] && StringQ[Lookup[a, "Mac", Null]] && SourceVault`SourceVaultConstantTimeEqualQ[mac, a["Mac"]], a["Generation"], 0]];
iATWriteFloor[g_Integer] := Module[{mac},
  If[g <= iATReadFloor[], Return[Null]];
  mac = iATFloorMac[g];
  If[StringQ[mac],
    iATAtomicWrite[iATFloorPath[], ExportByteArray[<|"Generation" -> g, "Machine" -> iATMachine[], "UpdatedAt" -> iATNowIso[], "Mac" -> mac|>, "RawJSON"]]]];

(* 有効な写しのうち最大の世代。allowUnverified は回復のときだけ (鍵ストアに台帳の MAC 鍵がまだ無い)。 *)
iATReadKeyring[allowUnverified_ : False] := Module[{reads, ok, floor},
  reads = iATReadRingFile /@ Select[iATKeyringPaths[], FileExistsQ];
  floor = iATReadFloor[];
  If[reads === {},
    If[floor > 0,
      Return[iATFail["KeyringMissing",
        "鍵の台帳 (svkeyring.json) がどこにもありません。この機は世代 " <> ToString[floor] <> " の台帳を見ています。新しく作らずに、D: のバックアップか他の機から台帳を戻してください。"]]];
    Return[<|"Status" -> "Empty", "Ring" -> iATNewRing[], "Copies" -> {}|>]];
  ok = Select[reads, (#Valid === True || (TrueQ[allowUnverified] && #Valid === "Unverified")) &];
  If[ok === {},
    Return[iATFail["KeyringInvalid",
      "鍵の台帳 (svkeyring.json) の写しがどれも検証できません。改ざんか、この機に台帳の MAC 鍵がありません。新しい機なら SourceVaultRecoverKeys[] で紙の回復キーから戻してください。",
      <|"Copies" -> (KeyTake[#, {"Valid", "Reason"}] & /@ reads)|>]]];
  With[{best = Last[SortBy[ok, Lookup[#Ring, "Generation", 0] &]]},
    If[best["Valid"] === True,
      If[Lookup[best["Ring"], "Generation", 0] < floor,
        Return[iATFail["KeyringRollback",
          "鍵の台帳が古い版に戻されています (世代 " <> ToString[Lookup[best["Ring"], "Generation", 0]] <> " < この機で見た世代 " <> ToString[floor] <> ")。使いません。最新の台帳を D: のバックアップか他の機から戻してください。"]]];
      iATWriteFloor[Lookup[best["Ring"], "Generation", 0]]];
    <|"Status" -> If[best["Valid"] === True, "OK", "Unverified"], "Ring" -> best["Ring"],
      "Copies" -> (KeyTake[#, {"Valid", "Reason"}] & /@ reads)|>]];

iATNewRing[] := <|"Type" -> "SourceVaultKeyring", "Version" -> 1, "Generation" -> 0,
  "CreatedAt" -> iATNowIso[], "UpdatedAt" -> iATNowIso[], "Recovery" -> Null, "KeyGroups" -> <||>|>;

iATWriteKeyring[ring0_Association] := Module[{ring, bytes, paths, res},
  iATResetEnforcedCache[];
  NBAccess`NBGenerateMacKeyRef[$iATKeyringMacRef, <|"Purpose" -> "keyring MAC", "Owner" -> "SourceVault"|>, "CreateOnly" -> True];
  ring = Join[ring0, <|"Generation" -> Lookup[ring0, "Generation", 0] + 1, "UpdatedAt" -> iATNowIso[]|>];
  ring = KeyDrop[ring, "Mac"];
  ring["Mac"] = iATRingMac[ring];
  If[! StringQ[ring["Mac"]], Return[iATFail["KeyringMacFailed", "台帳の MAC を計算できませんでした。"]]];
  bytes = ExportByteArray[ring, "RawJSON"];
  paths = iATKeyringPaths[];
  If[paths === {}, Return[iATFail["KeyringNoLocation", "台帳の置き場所 (PrivateVault・LocalState) が解決できません。"]]];
  res = iATAtomicWrite[#, bytes] & /@ paths;
  If[MemberQ[res, $Failed], Return[iATFail["KeyringWriteFailed", "台帳の写しの一部を書けませんでした。", <|"Written" -> Count[res, _String], "Total" -> Length[paths]|>]]];
  (* 読み直して検証 *)
  With[{back = iATReadKeyring[]},
    If[FailureQ[back] || back["Status"] =!= "OK" || back["Ring"]["Generation"] =!= ring["Generation"],
      Return[iATFail["KeyringVerifyFailed", "書いた台帳を読み直して検証できませんでした。"]]]];
  ring];

SourceVaultAtRestKeyring[] := Module[{r = iATReadKeyring[]}, If[FailureQ[r], r, r["Ring"]]];

(* ------------------------------------------------------------
   紙の回復キー (SVR1)
   ------------------------------------------------------------ *)
$iATCrock = Characters["0123456789ABCDEFGHJKMNPQRSTVWXYZ"];
$iATCheckSyms = Characters["0123456789ABCDEFGHJKMNPQRSTVWXYZ*~$=U"];

iATDerive[r_ByteArray] := <|
  "WrapKey" -> SymmetricKey[<|"Cipher" -> "AES256", "BlockMode" -> "CBC", "Key" -> iATHmac[r, "SVR1 wrap"]|>],
  "MacKey" -> iATHmac[r, "SVR1 mac"],
  "KeyId" -> StringTake[iATBytesToHex[iATHmac[r, "SVR1 id"]], 8]|>;

iATLineCheck[digits_List, lineNo_Integer] := $iATCheckSyms[[Mod[FromDigits[digits, 32] + 7 lineNo, 37] + 1]];

(* R (32 バイト) → <|Lines -> {"XXXX XXXX XXXX XXXX c", ..}, CHK, QR|> *)
iATEncodeCode[r_ByteArray] := Module[{digits, lines, chk},
  digits = IntegerDigits[FromDigits[Normal[r], 256]*16, 32, 52];
  lines = MapIndexed[
    Function[{ds, idx}, StringRiffle[StringJoin /@ Partition[$iATCrock[[ds + 1]], 4], " "] <> "  " <> iATLineCheck[ds, idx[[1]]]],
    {digits[[1 ;; 16]], digits[[17 ;; 32]], digits[[33 ;; 48]], digits[[49 ;; 52]]}];
  chk = StringJoin[$iATCrock[[IntegerDigits[Quotient[FromDigits[Normal[iATSha256[r][[1 ;; 3]]], 256], 16], 32, 4] + 1]]];
  <|"Lines" -> lines, "CHK" -> chk,
    "QR" -> "SVR1:" <> StringJoin[$iATCrock[[digits + 1]]] <> ":" <> chk|>];

iATNormChars[s_String] := StringReplace[ToUpperCase[s], {"O" -> "0", "I" -> "1", "L" -> "1", "-" -> "", "\[ThinSpace]" -> ""}];

iATDigitsOf[s_String] := Module[{cs = Characters[s]},
  If[! SubsetQ[$iATCrock, cs], Return[$Failed]];
  Flatten[Position[$iATCrock, #] & /@ cs] - 1];

(* 2026-11-28: CHK だけが合わないとき (4 行は行ごとの検査文字が合っている) は、その旨と読み違えやすい文字を伝え、
   "LinesOK" -> True を付ける (窓で入れたときは CHK だけを入れ直してもらう、iATRecoveryPrivateKey)。
   所有者の訓練で、窓の CHK の欄に紙の表記ごと「CHK XXXX」と入れると、この失敗になった (欄の値が CHKCHKXXXX になる)。 *)
$iATChkHint = "V と U、S と 5、B と 8、Z と 2、G と 6、D と 0 は読み違えやすい文字です。";
iATCodeToBytes[digits_List, chk_String] := Module[{n, r},
  If[Length[digits] =!= 52, Return[iATFail["RecoveryCodeLength", "回復キーの文字数が合いません (52 文字)。"]]];
  n = FromDigits[digits, 32];
  If[Mod[n, 16] =!= 0, Return[iATFail["RecoveryCodeInvalid", "回復キーの最後の文字が正しくありません。4 行目を確かめてください。"]]];
  r = ByteArray[IntegerDigits[Quotient[n, 16], 256, 32]];
  If[iATEncodeCode[r]["CHK"] =!= chk,
    Return[iATFail["RecoveryCodeChecksum",
      "4 行は正しく入っています (行末の検査文字が合っています)。全体の検査値 (CHK) だけが合いません。紙の「CHK」の後ろの 4 文字を確かめてください。" <>
        If[StringLength[chk] =!= 4, "入力された CHK は " <> ToString[StringLength[chk]] <> " 文字でした (4 文字です)。", ""] <> $iATChkHint,
      <|"LinesOK" -> True|>]]];
  r];
(* CHK の欄の値: 紙の表記ごと (「CHK XXXX」「CHK: XXXX」) 入れても、後ろの 4 文字として読む。
   窓は "CHK " を前に付けて返すので、最初の CHK を落とした後に、まだ 5 文字以上あって CHK で始まるときだけもう 1 度落とす
   (CHK の値そのものが CHK で始まる 4 文字のこともあるので、4 文字のときは落とさない) *)
iATChkValue[chkLine_String] := Module[{v = StringTrim[StringDrop[iATNormChars[StringDelete[chkLine, Whitespace]], 3], ":"]},
  If[StringLength[v] > 4 && StringStartsQ[v, "CHK"], v = StringTrim[StringDrop[v, 3], ":"]];
  v];

(* 紙の 4 行 + CHK、または QR の文字列 "SVR1:<52>:<CHK>" を解く *)
iATParseCode[text_String] := Module[{t = text, m, lines, chkLine, bad = {}, digits = {}},
  m = StringCases[iATNormChars[StringDelete[t, Whitespace]], "SVR1:" ~~ x : Repeated[WordCharacter, {52}] ~~ ":" ~~ c : Repeated[WordCharacter, {4}] :> {x, c}];
  If[m =!= {},
    With[{d = iATDigitsOf[m[[1, 1]]]},
      Return[If[d === $Failed, iATFail["RecoveryCodeInvalid", "QR の文字列に使えない文字があります。"], iATCodeToBytes[d, m[[1, 2]]]]]]];
  lines = Select[StringTrim /@ StringSplit[t, {"\r\n", "\n", "\r"}], # =!= "" &];
  chkLine = SelectFirst[lines, StringStartsQ[ToUpperCase[#], "CHK"] &, Missing[]];
  lines = DeleteCases[lines, chkLine];
  If[MissingQ[chkLine] || Length[lines] =!= 4,
    Return[iATFail["RecoveryCodeShape", "回復キーは 4 行と CHK の行を入力してください。"]]];
  Do[
    Module[{ln = StringReplace[lines[[i]], StartOfString ~~ Whitespace ... ~~ DigitCharacter .. ~~ Whitespace ... ~~ (":" | ".") -> ""], s, data, ck, ds},
      (* 空白の有無にかかわらず、最後の 1 文字を検査文字、残りをデータとして読む *)
      s = StringDelete[iATNormChars[ln], Whitespace];
      If[StringLength[s] < 2, AppendTo[bad, i]; Continue[]];
      ck = StringTake[s, -1]; data = StringDrop[s, -1];
      ds = iATDigitsOf[data];
      If[ds === $Failed || Length[ds] =!= If[i === 4, 4, 16] || iATLineCheck[ds, i] =!= ck,
        AppendTo[bad, i], digits = Join[digits, ds]]],
    {i, 4}];
  If[bad =!= {},
    Return[iATFail["RecoveryCodeLine", "回復キーの次の行が正しくありません (行末の検査文字が合わない): " <> StringRiffle[ToString /@ bad, ", "], <|"Lines" -> bad|>]]];
  iATCodeToBytes[digits, iATChkValue[chkLine]]];

iATAskCode[title_String] := Module[{r},
  If[! TrueQ[$Notebooks], Return[iATFail["NoFrontEnd", "紙の回復キーの入力には FE が要ります。"]]];
  (* 2026-11-28: CHK の欄は伏せ字にしない (回復キーそのものではなく、検査用の 4 文字。打った文字を目で確かめられるように) *)
  r = DialogInput[DynamicModule[{l1 = "", l2 = "", l3 = "", l4 = "", ck = ""},
      Column[{Style[title, Bold, 14],
        "紙の回復キーの各行を、行末の検査文字も含めて入力してください (空白はあってもなくても構いません)。",
        "CHK の欄には、紙の「CHK」の後ろの 4 文字だけを入力してください。",
        Grid[{{"1:", InputField[Dynamic[l1], String, FieldMasked -> True, FieldSize -> 32]},
              {"2:", InputField[Dynamic[l2], String, FieldMasked -> True, FieldSize -> 32]},
              {"3:", InputField[Dynamic[l3], String, FieldMasked -> True, FieldSize -> 32]},
              {"4:", InputField[Dynamic[l4], String, FieldMasked -> True, FieldSize -> 32]},
              {"CHK:", InputField[Dynamic[ck], String, FieldSize -> 8]}}, Alignment -> Left],
        Row[{DefaultButton["確認", DialogReturn[StringRiffle[{"1: " <> l1, "2: " <> l2, "3: " <> l3, "4: " <> l4, "CHK " <> ck}, "\n"]]],
          Spacer[10], CancelButton["取消", DialogReturn[$Canceled]]}]}, Spacings -> 1]],
    WindowTitle -> "SourceVault 回復キーの入力"];
  If[StringQ[r], r, iATFail["RecoveryCancelled", "回復キーの入力が取り消されました。"]]];

(* CHK だけを入れ直す窓 (4 行は合っているとき)。戻り値は CHK の文字列か $Canceled *)
iATAskChk[title_String, attempt_Integer] := If[! TrueQ[$Notebooks], $Canceled,
  DialogInput[DynamicModule[{ck = ""},
      Column[{Style[title, Bold, 14],
        "4 行は正しく入っています (行末の検査文字が合っています)。全体の検査値 (CHK) だけが合いませんでした (" <> ToString[attempt] <> " 回目)。",
        "紙の「CHK」の後ろの 4 文字だけを入力してください。",
        $iATChkHint,
        Row[{"CHK: ", InputField[Dynamic[ck], String, FieldSize -> 8]}],
        Row[{DefaultButton["確認", DialogReturn[ck]], Spacer[10], CancelButton["取消", DialogReturn[$Canceled]]}]}, Spacings -> 1]],
    WindowTitle -> "SourceVault 回復キーの入力 (CHK)"]];
iATReplaceChk[text_String, ck_String] := StringRiffle[
  Replace[StringSplit[text, {"\r\n", "\n", "\r"}], l_String /; StringStartsQ[ToUpperCase[StringTrim[l]], "CHK"] :> "CHK " <> ck, {1}], "\n"];

iATShowSheet[code_Association, keyId_String, dirs_List] := CreateDocument[{
    TextCell["SourceVault 回復キー (SVR1)", "Title"],
    TextCell["鍵 ID: " <> keyId <> "    作成: " <> iATNowIso[] <> "    機: " <> iATMachine[], "Text"],
    TextCell["この紙だけで、SourceVault が暗号化した学生・成績などの鍵をすべて戻せます。2 部印刷し、別々の安全な場所に保管してください。写真を撮ったり、ファイルに保存したり、画面を共有したりしないでください。", "Text"],
    ExpressionCell[Column[Style[#, FontFamily -> "Consolas", FontSize -> 22] & /@ Append[code["Lines"], "CHK " <> code["CHK"]], Spacings -> 1.2], "Output"],
    ExpressionCell[Show[BarcodeImage[code["QR"], "QR"], ImageSize -> 220], "Output"],
    TextCell["各行の最後の 1 文字は検査文字です。O は 0、I と L は 1 として読みます。", "Text"],
    TextCell["台帳 (svkeyring.json) の置き場所: " <> StringRiffle[dirs, "  /  "], "Text"],
    TextCell["戻すとき: SourceVaultRecoverKeys[] を評価し、この紙の 4 行と CHK を入力します。訓練: SourceVaultRecoveryDrill[]。", "Text"],
    ExpressionCell[Row[{
        Button["印刷する", FrontEndTokenExecute[ButtonNotebook[], "PrintDialog"], Method -> "Queued"], Spacer[20],
        Button["閉じる (保存しない)", NotebookClose[ButtonNotebook[]], Method -> "Queued"]}], "Output"]},
  Saveable -> False, WindowTitle -> "SourceVault 回復キー (保存しないでください)", ShowCellBracket -> False,
  Editable -> False];

(* 作り直し ("Replace" -> True) は古い紙の入力を求める (2026-11-14、比較レビューを受けて)。
   古い紙なしで作り直せると、所有者の紙を無効にし、新しい鍵を別の紙に包ませられてしまう。
   紙を失くしたときだけ "OldPaperLost" -> True (FE の確認の窓つき、台帳に記録)。その場合は全部の鍵の組の交代を勧める。 *)
Options[SourceVaultCreateRecoveryKey] = {"Replace" -> False, "OldCode" -> Automatic, "OldPaperLost" -> False};
SourceVaultCreateRecoveryKey[OptionsPattern[]] := Module[
  {rd, ring, r, d, kp, privCt, privCtBytes, pubB64, rec, groups, wrapped, sink, useSink, dirs, out, oldRec, oldPk, withOld = Null},
  (* 試験の受け口は Memory の鍵ストアのときだけ (本番の鍵ストアでは必ず FE の窓に出す) *)
  sink = $SourceVaultAtRestRecoveryCodeSink;
  useSink = MatchQ[sink, _Function] && NBAccess`$NBCredentialBackend === "Memory";
  If[! TrueQ[$Notebooks] && ! useSink,
    Return[iATFail["NoFrontEnd", "紙の回復キーは FE の窓に出して印刷します。FE のノートブックで評価してください。"]]];
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"]; oldRec = ring["Recovery"];
  If[AssociationQ[oldRec] && ! TrueQ[OptionValue["Replace"]],
    Return[iATFail["RecoveryKeyExists", "紙の回復キーは既にあります (鍵 ID " <> oldRec["KeyId"] <> ")。作り直すときは \"Replace\" -> True を付けてください。古い紙は使えなくなります。"]]];
  If[AssociationQ[oldRec],
    If[TrueQ[OptionValue["OldPaperLost"]],
      (* 窓は autotrigger の共通の窓 (幅 560 で折り返す・Esc は「やめる」。文書 16 の 11.32.14 節) *)
      If[! useSink && ! TrueQ[SourceVault`Private`iSVChoiceWindow[
          "古い紙の回復キー (鍵 ID " <> oldRec["KeyId"] <> ") なしで作り直します。古い紙を他の人が持っているおそれがあるときは、作り直した後に全部の鍵の組を交代させてください (SourceVaultRotateClassKey)。続けますか？",
          {"作り直す" -> True, "やめる" -> False}, WindowTitle -> "SourceVault 回復キーの作り直し"]],
        Return[iATFail["RecoveryReplaceCancelled", "作り直しを取り消しました。"]]];
      withOld = False,
      oldPk = iATRecoveryPrivateKey[ring, OptionValue["OldCode"]];
      If[FailureQ[oldPk],
        Return[iATFail["RecoveryReplaceNeedsOldPaper",
          "作り直すには古い紙の回復キーの入力が要ります (失くしたときは \"OldPaperLost\" -> True)。", <|"Reason" -> oldPk[[1]]|>]]];
      ClearAll[oldPk]; withOld = True]];
  r = GenerateSymmetricKey[]["Key"];
  d = iATDerive[r];
  kp = GenerateAsymmetricKeyPair[Method -> <|"Type" -> "RSA", "KeySize" -> 3072|>];
  privCt = Encrypt[d["WrapKey"], BinarySerialize[kp["PrivateKey"]]];
  privCtBytes = BinarySerialize[privCt];
  pubB64 = BaseEncode[BinarySerialize[kp["PublicKey"]]];
  rec = <|"Format" -> "SVR1", "KeyId" -> d["KeyId"], "PublicKeyB64" -> pubB64,
    "WrappedPrivateKeyB64" -> BaseEncode[privCtBytes],
    "PrivateKeyMac" -> SourceVault`SourceVaultHMACSHA256Hex[d["MacKey"], privCtBytes],
    "CreatedAt" -> iATNowIso[], "CreatedOn" -> iATMachine[], "DrillPassedAt" -> Null,
    "Replaced" -> If[AssociationQ[oldRec],
      Append[Lookup[oldRec, "Replaced", {}], <|"KeyId" -> oldRec["KeyId"], "ReplacedAt" -> iATNowIso[], "WithOldPaper" -> withOld|>],
      {}]|>;
  (* 台帳の MAC 鍵と既存の鍵の組 (今の版と退役した版) を新しい回復の公開鍵で包み直す *)
  NBAccess`NBGenerateMacKeyRef[$iATKeyringMacRef, <|"Purpose" -> "keyring MAC", "Owner" -> "SourceVault"|>, "CreateOnly" -> True];
  wrapped = NBAccess`NBWrapKeyRefsForPublicKey[{$iATKeyringMacRef}, kp["PublicKey"]];
  If[! KeyExistsQ[wrapped, $iATKeyringMacRef], Return[iATFail["RecoveryWrapFailed", "台帳の MAC 鍵を回復の公開鍵で包めませんでした。"]]];
  rec["KeyringMacWrappedB64"] = BaseEncode[BinarySerialize[wrapped[$iATKeyringMacRef]["Ciphertext"]]];
  rec["KeyringMacFingerprint"] = wrapped[$iATKeyringMacRef]["Fingerprint"];
  ring["Recovery"] = rec;
  groups = Lookup[ring, "KeyGroups", <||>];
  wrapped = Catch[
    KeyValueMap[Function[{g, e}, Module[{w},
        w = iATWrapGroupForRecovery[g, iATEntryRefs[e], kp["PublicKey"], d["KeyId"]];
        If[FailureQ[w], Throw[w, "atWrap"]];
        ring["KeyGroups", g, "Recipients", "Recovery"] = w;
        If[Lookup[e, "Retired", {}] =!= {},
          ring["KeyGroups", g, "Retired"] = Map[Function[rt, Module[{w2},
              w2 = iATWrapGroupForRecovery[g <> " v" <> ToString[rt["KeyVersion"]],
                <|"Enc" -> rt["EncKeyRef"], "Mac" -> rt["MacKeyRef"]|>, kp["PublicKey"], d["KeyId"]];
              If[FailureQ[w2], Throw[w2, "atWrap"]];
              Join[rt, <|"Recovery" -> w2|>]]], e["Retired"]]]]],
      groups];
    Null, "atWrap"];
  If[FailureQ[wrapped], Return[wrapped]];
  ring = iATWriteKeyring[ring];
  If[FailureQ[ring], Return[ring]];
  dirs = iATKeyringDirs[];
  out = iATEncodeCode[r];
  If[useSink, sink[Join[out, <|"KeyId" -> d["KeyId"]|>]], iATShowSheet[out, d["KeyId"], dirs]];
  ClearAll[r, d, kp, out];
  <|"Status" -> "Created", "KeyId" -> ring["Recovery"]["KeyId"], "KeyringGeneration" -> ring["Generation"],
    "ReplacedWithoutOldPaper" -> (withOld === False),
    "Next" -> If[withOld === False,
      "紙を 2 部印刷して保管し、SourceVaultRecoveryDrill[] で確かめてください。古い紙が他の人の手にあるおそれがあれば、SourceVaultRotateClassKey で全部の鍵の組を交代させ、古い版の暗号文を書き直してください。",
      "紙を 2 部印刷して別々の場所に保管し、SourceVaultRecoveryDrill[] で紙から戻せることを確かめてください。"]|>];

(* 鍵 (enc / mac の組) を回復の公開鍵で包む → 台帳の Recovery の形 *)
iATWrapGroupForRecovery[label_String, refs_Association, pub_PublicKey, keyId_String] := Module[{w},
  w = NBAccess`NBWrapKeyRefsForPublicKey[Values[refs], pub];
  If[! AssociationQ[w] || ! AllTrue[Values[refs], KeyExistsQ[w, #] &],
    Return[iATFail["RecoveryWrapFailed", "鍵の組 " <> label <> " の鍵を回復の公開鍵で包めませんでした (鍵ストアに鍵がありません)。"]]];
  <|"KeyId" -> keyId,
    "EncWrappedB64" -> BaseEncode[BinarySerialize[w[refs["Enc"]]["Ciphertext"]]],
    "MacWrappedB64" -> BaseEncode[BinarySerialize[w[refs["Mac"]]["Ciphertext"]]],
    "WrappedAt" -> iATNowIso[]|>];

(* 紙から回復の秘密鍵を取り出す (検証つき)。戻り値の秘密鍵は呼び出し側の Module の中だけで使う。 *)
iATRecoveryPrivateKey[ring_Association, code_] := Module[{text, r, d, rec, ctBytes, ct, pk},
  rec = Lookup[ring, "Recovery", Null];
  If[! AssociationQ[rec], Return[iATFail["RecoveryKeyMissing", "台帳に紙の回復キーがありません。"]]];
  text = Which[StringQ[code], code, ListQ[code], StringRiffle[code, "\n"],
    True, iATAskCode["SourceVault 回復キー (鍵 ID " <> rec["KeyId"] <> ")"]];
  If[FailureQ[text], Return[text]];
  r = iATParseCode[text];
  (* 窓で入れたときに CHK だけが合わなければ、4 行を打ち直さずに CHK だけを入れ直してもらう (3 回まで) *)
  If[! StringQ[code] && ! ListQ[code],
    Do[If[! (MatchQ[r, Failure["RecoveryCodeChecksum", _]] && TrueQ[Lookup[r[[2]], "LinesOK", False]]), Break[]];
      With[{ck = iATAskChk["SourceVault 回復キー (鍵 ID " <> rec["KeyId"] <> ")", i]},
        If[! StringQ[ck], Break[]];
        r = iATParseCode[iATReplaceChk[text, ck]]],
      {i, 3}]];
  If[FailureQ[r], Return[r]];
  d = iATDerive[r];
  If[d["KeyId"] =!= rec["KeyId"],
    Return[iATFail["RecoveryKeyIdMismatch", "入力した回復キーは、この台帳の回復キー (鍵 ID " <> rec["KeyId"] <> ") と違います。"]]];
  ctBytes = BaseDecode[rec["WrappedPrivateKeyB64"]];
  If[! SourceVault`SourceVaultConstantTimeEqualQ[SourceVault`SourceVaultHMACSHA256Hex[d["MacKey"], ctBytes], rec["PrivateKeyMac"]],
    Return[iATFail["RecoveryPrivateKeyTampered", "台帳の回復の秘密鍵の MAC が合いません (台帳の改ざんか破損)。別の写しを試してください。"]]];
  ct = BinaryDeserialize[ctBytes];
  pk = Quiet @ Check[BinaryDeserialize[Decrypt[d["WrapKey"], ct]], $Failed];
  If[Head[pk] =!= PrivateKey, Return[iATFail["RecoveryDecryptFailed", "回復の秘密鍵を復号できませんでした。"]]];
  pk];

(* 台帳から「回復の受取人」の包みを NBUnwrapKeyRefsWithPrivateKey の形に *)
iATRecoveryWrapped[ring_Association] := Module[{out = <||>, rec = ring["Recovery"]},
  If[StringQ[Lookup[rec, "KeyringMacWrappedB64", Null]],
    out[$iATKeyringMacRef] = <|"Ciphertext" -> BinaryDeserialize[BaseDecode[rec["KeyringMacWrappedB64"]]],
      "Fingerprint" -> Lookup[rec, "KeyringMacFingerprint", Missing[]]|>];
  (* 今の版と退役した版の両方 (古い版の暗号文が残っている間は、その鍵も紙から戻せる必要がある) *)
  Scan[Function[e, Scan[Function[ks, Module[{rr = ks["Recovery"]},
        If[AssociationQ[rr] && rr["KeyId"] === rec["KeyId"],
          (* SVEF v2 の版は鍵ストアに MAC 鍵しか持たない (組の秘密は SecretWrappedB64、解錠の道で使う) *)
          If[StringQ[ks["Refs"]["Enc"]] && StringQ[Lookup[rr, "EncWrappedB64", Null]],
            out[ks["Refs"]["Enc"]] = <|"Ciphertext" -> BinaryDeserialize[BaseDecode[rr["EncWrappedB64"]]], "Fingerprint" -> ks["EncFingerprint"]|>];
          If[StringQ[ks["Refs"]["Mac"]] && StringQ[Lookup[rr, "MacWrappedB64", Null]],
            out[ks["Refs"]["Mac"]] = <|"Ciphertext" -> BinaryDeserialize[BaseDecode[rr["MacWrappedB64"]]], "Fingerprint" -> ks["MacFingerprint"]|>]]]],
      iATEntryKeySets[e]]],
    Values[Lookup[ring, "KeyGroups", <||>]]];
  out];

Options[SourceVaultRecoveryDrill] = {"Code" -> Automatic};
SourceVaultRecoveryDrill[OptionsPattern[]] := Module[{rd, ring, pk, wrapped, res, ok, missing, v2bad},
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"];
  pk = iATRecoveryPrivateKey[ring, OptionValue["Code"]]; If[FailureQ[pk], Return[pk]];
  wrapped = iATRecoveryWrapped[ring];
  res = NBAccess`NBUnwrapKeyRefsWithPrivateKey[wrapped, pk, "Verify"];
  (* 2026-11-27: PRF で守る版 (SVEF v2) は、紙から組の秘密に届き、組の秘密鍵が公開鍵と対になることも確かめる *)
  v2bad = iATDrillV2[ring, pk];
  ClearAll[pk];
  (* MAC 鍵はどの版にもあるので、MAC 鍵が紙で包まれているかで「回復の受取人が無い組」を見る *)
  missing = Keys[Select[Lookup[ring, "KeyGroups", <||>], ! AllTrue[iATEntryKeySets[#], KeyExistsQ[wrapped, #["Refs"]["Mac"]] &] &]];
  ok = AssociationQ[res] && AllTrue[Values[res], #Status === "Verified" && #MatchesStore =!= False &] && missing === {} && v2bad === {};
  If[! ok,
    Return[iATFail["RecoveryDrillFailed",
      "訓練に失敗しました。紙から戻せない鍵があります。紙の回復キーを作り直す (SourceVaultCreateRecoveryKey[\"Replace\" -> True]) か、鍵の組を包み直してください。",
      <|"Results" -> If[AssociationQ[res], #Status & /@ res, res], "GroupsWithoutRecovery" -> missing, "PRFVersionsNotRecoverable" -> v2bad|>]]];
  ring["Recovery", "DrillPassedAt"] = iATNowIso[];
  ring["Recovery", "DrillPassedOn"] = iATMachine[];
  (* 訓練で確かめた版を組ごとに記録する (時刻の比較は秒の精度で同じになりうるので使わない) *)
  Scan[(ring["KeyGroups", #, "DrillVerifiedVersion"] = iATEntryVersion[ring["KeyGroups", #]]) &, Keys[Lookup[ring, "KeyGroups", <||>]]];
  ring = iATWriteKeyring[ring];
  If[FailureQ[ring], Return[ring]];
  <|"Status" -> "Passed", "KeyId" -> ring["Recovery"]["KeyId"], "KeysChecked" -> Length[res],
    "DrillPassedAt" -> ring["Recovery"]["DrillPassedAt"]|>];

Options[SourceVaultRecoverKeys] = {"Code" -> Automatic};
SourceVaultRecoverKeys[OptionsPattern[]] := Module[{rd, ring, pk, wrapped, res, conflicts},
  rd = iATReadKeyring[True]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"];
  pk = iATRecoveryPrivateKey[ring, OptionValue["Code"]]; If[FailureQ[pk], Return[pk]];
  wrapped = iATRecoveryWrapped[ring];
  res = NBAccess`NBUnwrapKeyRefsWithPrivateKey[wrapped, pk, "Import"];
  ClearAll[pk];
  If[! AssociationQ[res], Return[iATFail["RecoverFailed", "鍵を戻せませんでした。"]]];
  conflicts = Keys[Select[res, MemberQ[{"Conflict", "FingerprintMismatch", "DecryptFailed", "ImportFailed"}, #Status] &]];
  (* 台帳の MAC 鍵が戻ったので、検証できる形で書き直し、この機を OSCredential の受取人に加える。
     2026-12-12: OSCredential の受取人を持つ組 (共通鍵の版) だけ。セキュリティキーで守る組 (SVEF v2。受取人は PRF と Recovery) には
     OSCredential を足さない (前は、その組で Set::kval が出て代入が外れていた。結果は同じで、メッセージだけが出ていた) *)
  If[conflicts === {},
    KeyValueMap[Function[{g, e},
        If[AssociationQ[e] && AssociationQ[Lookup[Lookup[e, "Recipients", <||>], "OSCredential", None]],
          ring["KeyGroups", g, "Recipients", "OSCredential", "Machines"] =
            Union[Lookup[e["Recipients"]["OSCredential"], "Machines", {}], {iATMachine[]}]]],
      Lookup[ring, "KeyGroups", <||>]];
    ring = iATWriteKeyring[ring];
    If[FailureQ[ring], Return[ring]]];
  <|"Status" -> If[conflicts === {}, "Recovered", "RecoveredWithConflicts"],
    "Counts" -> Counts[Values[#Status & /@ res]], "Conflicts" -> Length[conflicts],
    "Next" -> If[conflicts === {}, "この機で暗号化したデータを読めます。", "鍵ストアに別の鍵がある鍵があり、上書きしていません。所有者が確かめてください。"]|>];

(* ------------------------------------------------------------
   鍵の組の鍵
   ------------------------------------------------------------ *)
SourceVaultEnsureClassKey[group_String] := Module[{rd, ring, refs, e, pub, w, encFp, macFp, rEnc, rMac, meta},
  If[! KeyExistsQ[$SourceVaultKeyGroups, group], Return[iATFail["UnknownKeyGroup", "鍵の組 " <> group <> " は表にありません。"]]];
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"];
  e = Lookup[Lookup[ring, "KeyGroups", <||>], group, Null];
  refs = If[AssociationQ[e], iATEntryRefs[e], iATKeyRefs[group, 1]];
  (* PRF で守る版 (SVEF v2): 鍵ストアにあるのは MAC 鍵だけ。無ければ解錠 (SourceVaultAtRestUnlock) で取り込む *)
  If[iATV2Q[e],
    If[! NBAccess`NBKeyMaterialExistsQ[refs["Mac"]],
      Return[iATFail["KeyMissing", "鍵の組 " <> group <> " の MAC 鍵がこの機にありません。SourceVaultAtRestUnlock[] で解錠すると取り込みます。"]]];
    If[iATFp[refs["Mac"]] =!= e["MacFingerprint"],
      Return[iATFail["KeyFingerprintMismatch", "鍵の組 " <> group <> " の MAC 鍵の指紋が台帳と違います。所有者が確かめてください。"]]];
    Return[<|"Status" -> "Exists", "KeyGroup" -> group|>]];
  (* 2026-12-04: 生まれたときから PRF で守る組は、共通鍵の版 (SVEF v1) を作らない *)
  If[iATPRFOnlyQ[group] && ! AssociationQ[e],
    Return[iATFail["UsePRFCreation", "鍵の組 " <> group <> " は、セキュリティキーで守る版 (SVEF v2) だけを持つ組です。共通鍵の版は作りません。FE で SourceVaultRotateClassKeyPRF[\"Groups\" -> {\"" <> group <> "\"}] を評価して作り (所有者の鍵ごとに PIN + タッチ)、SourceVaultRecoveryDrill[] に合格すると使えます。",
      <|"KeyGroup" -> group|>]]];
  If[AssociationQ[e],
    If[! (NBAccess`NBKeyMaterialExistsQ[refs["Enc"]] && NBAccess`NBKeyMaterialExistsQ[refs["Mac"]]),
      Return[iATFail["KeyMissing", "鍵の組 " <> group <> " は台帳にありますが、この機の鍵ストアに鍵がありません。作り直さずに、SourceVaultRecoverKeys[] で紙の回復キーから戻してください。"]]];
    If[iATFp[refs["Enc"]] =!= e["EncFingerprint"] || iATFp[refs["Mac"]] =!= e["MacFingerprint"],
      Return[iATFail["KeyFingerprintMismatch", "鍵の組 " <> group <> " の鍵の指紋が台帳と違います。鍵が別の値に置き換わっています。所有者が確かめてください。"]]];
    Return[<|"Status" -> "Exists", "KeyGroup" -> group|>]];
  If[! AssociationQ[ring["Recovery"]],
    Return[iATFail["RecoveryKeyMissing", "紙の回復キーがまだありません。先に SourceVaultCreateRecoveryKey[] (または SourceVaultAtRestSetup[]) で作ってください。回復の受取人が無い鍵は作りません。"]]];
  meta = <|"Owner" -> "SourceVault", "KeyGroup" -> group, "Tier" -> $SourceVaultKeyGroups[group]["Tier"]|>;
  rEnc = NBAccess`NBGenerateSymmetricKeyRef[refs["Enc"], Join[meta, <|"Purpose" -> "at-rest enc " <> group|>], "CreateOnly" -> True];
  rMac = NBAccess`NBGenerateMacKeyRef[refs["Mac"], Join[meta, <|"Purpose" -> "at-rest mac " <> group|>], "CreateOnly" -> True];
  If[! (NBAccess`NBKeyMaterialExistsQ[refs["Enc"]] && NBAccess`NBKeyMaterialExistsQ[refs["Mac"]]),
    Return[iATFail["KeyCreateFailed", "鍵の組 " <> group <> " の鍵を鍵ストアに書けませんでした。"]]];
  pub = BinaryDeserialize[BaseDecode[ring["Recovery"]["PublicKeyB64"]]];
  w = iATWrapGroupForRecovery[group, refs, pub, ring["Recovery"]["KeyId"]];
  If[FailureQ[w], Return[w]];
  encFp = iATFp[refs["Enc"]]; macFp = iATFp[refs["Mac"]];
  ring["KeyGroups", group] = <|"Tier" -> $SourceVaultKeyGroups[group]["Tier"], "KeyVersion" -> 1, "Retired" -> {},
    "EncKeyRef" -> refs["Enc"], "MacKeyRef" -> refs["Mac"], "EncFingerprint" -> encFp, "MacFingerprint" -> macFp,
    "CreatedAt" -> iATNowIso[], "CreatedOn" -> iATMachine[],
    "AdoptedExisting" -> (Lookup[rEnc, "Status", ""] === "Exists" || Lookup[rMac, "Status", ""] === "Exists"),
    "Recipients" -> <|"OSCredential" -> <|"Machines" -> {iATMachine[]}, "Temporary" -> ($SourceVaultKeyGroups[group]["Tier"] === 1)|>,
      "Recovery" -> w|>|>;
  ring = iATWriteKeyring[ring];
  If[FailureQ[ring], Return[ring]];
  <|"Status" -> "Created", "KeyGroup" -> group, "Tier" -> $SourceVaultKeyGroups[group]["Tier"],
    "Next" -> "紙の回復の訓練 (SourceVaultRecoveryDrill[]) に合格するまで、この鍵の組での暗号化の書き込みは動きません。"|>];

SourceVaultAtRestSetup[] := Module[{rd, ring, created = {}, rec, gs, prfOnly},
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"];
  If[! AssociationQ[ring["Recovery"]],
    rec = SourceVaultCreateRecoveryKey[];
    If[FailureQ[rec], Return[rec]]];
  (* 2026-12-04: 生まれたときから PRF で守る組 (nbcell・nbindex) はここでは作らない (SourceVaultRotateClassKeyPRF で作る) *)
  gs = Select[Keys[$SourceVaultKeyGroups], ! iATPRFOnlyQ[#] &];
  prfOnly = Select[Keys[$SourceVaultKeyGroups], iATPRFOnlyQ];
  Do[With[{r = SourceVaultEnsureClassKey[g]},
      If[FailureQ[r], Return[r, Module]];
      If[r["Status"] === "Created", AppendTo[created, g]]],
    {g, gs}];
  <|"Status" -> "KeysReady", "Created" -> created, "Ready" -> AllTrue[gs, SourceVaultAtRestReadyQ],
    "PRFOnlyNotReady" -> Select[prfOnly, ! SourceVaultAtRestReadyQ[#] &],
    "Next" -> If[AllTrue[gs, SourceVaultAtRestReadyQ], "準備は済んでいます。",
      "紙の回復キーを印刷・保管したら、SourceVaultRecoveryDrill[] で紙から戻せることを確かめてください。"]|>];

(* 書き込みの準備: 今の版の鍵がこの機にあり指紋が台帳と一致、今の版と退役した版がすべて今の紙で戻せ、
   今の版を作った後に訓練に合格している。<|Ready, Refs (今の版), Version|> *)
iATGroupState[group_String] := Module[{rd = iATReadKeyring[], ring, rec, e, sets, ready},
  If[FailureQ[rd] || rd["Status"] =!= "OK", Return[<|"Ready" -> False, "Refs" -> Missing[], "Version" -> Missing[], "Scheme" -> Missing[]|>]];
  ring = rd["Ring"]; rec = ring["Recovery"]; e = Lookup[Lookup[ring, "KeyGroups", <||>], group, Null];
  If[! AssociationQ[e], Return[<|"Ready" -> False, "Refs" -> Missing[], "Version" -> Missing[], "Scheme" -> Missing[]|>]];
  sets = iATEntryKeySets[e];
  ready = TrueQ[AssociationQ[rec] && StringQ[Lookup[rec, "DrillPassedAt", Null]] &&
      AllTrue[sets, AssociationQ[#Recovery] && #Recovery["KeyId"] === rec["KeyId"] &] &&
      Lookup[e, "DrillVerifiedVersion", 0] === iATEntryVersion[e] && iATKeySetPresentQ[First[sets]]];
  (* PRF で守る版: 書き手が使う公開鍵が台帳の指紋と合い、所有者の鍵の PIN つきの署名で裏付けられていること *)
  If[ready && iATV2Q[e], ready = iATGroupPub[e] =!= $Failed && iATEndorsedQ[group, e]];
  <|"Ready" -> ready, "Refs" -> iATEntryRefs[e], "Version" -> iATEntryVersion[e], "Scheme" -> Lookup[e, "Scheme", "svef1"], "Record" -> e|>];

SourceVaultAtRestReadyQ[group_String] := TrueQ[iATGroupState[group]["Ready"]];

(* 確かさ (2026-11-14、比較レビュー 5 章の 1・4 を受けて): 段 1 の鍵は PRF に移すまで暫定で SystemCredential にある。
   その間は同じ Windows 利用者で動くプロセス (service・MCP のカーネル・エージェントのシェルを含む) が復号できる。
   今の暗号化が防ぐのは、Dropbox 社・同期先の機・写し (バックアップや版の履歴を除く) からの読み取りまで。 *)
$iATAssuranceNote = "段 1 の鍵は暫定で SystemCredential にあります (PRF に移すまで)。同じ Windows 利用者で動くプロセスは復号できます。防げるのは Dropbox 社・同期先・写しからの読み取りです。";
$iATAssuranceNoteRetired = "退役した共通鍵の版 (SVEF v1) の鍵が、この機の SystemCredential に残っています。その版の暗号文 (書き直す前のもの・写し・Dropbox の版の履歴) は、同じ Windows 利用者で動くプロセスが復号できます。SourceVaultAtRestReencryptStore で書き直してから、SourceVaultAtRestPurgeRetiredKeys で外してください。";
iATAssurance[e_Association] := Which[
  TrueQ[Lookup[Lookup[Lookup[e, "Recipients", <||>], "OSCredential", <||>], "Temporary", False]], "OSCredentialTemporary",
  KeyExistsQ[Lookup[e, "Recipients", <||>], "PRF"], "PRF",
  True, "OSCredential"];

SourceVaultAtRestStatus[] := Module[{rd = iATReadKeyring[], ring, rec, groups},
  If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"]; rec = ring["Recovery"]; groups = Lookup[ring, "KeyGroups", <||>];
  <|"Keyring" -> <|"Status" -> rd["Status"], "Generation" -> ring["Generation"], "Floor" -> iATReadFloor[], "Copies" -> rd["Copies"]|>,
    "Recovery" -> If[AssociationQ[rec],
      Join[KeyTake[rec, {"KeyId", "CreatedAt", "CreatedOn", "DrillPassedAt", "DrillPassedOn"}],
        <|"Replaced" -> Length[Lookup[rec, "Replaced", {}]],
          "ReplacedWithoutOldPaper" -> Count[Lookup[rec, "Replaced", {}], _?(#["WithOldPaper"] === False &)]|>], "Missing"],
    "KeyGroups" -> Association[Function[g, Module[{e = Lookup[groups, g, Null]},
        g -> <|"Tier" -> $SourceVaultKeyGroups[g]["Tier"], "PRFOnly" -> iATPRFOnlyQ[g], "InKeyring" -> AssociationQ[e],
          "KeyVersion" -> If[AssociationQ[e], iATEntryVersion[e], Missing[]],
          "Scheme" -> If[AssociationQ[e], Lookup[e, "Scheme", "svef1"], Missing[]],
          "RetiredVersions" -> If[AssociationQ[e], Length[Lookup[e, "Retired", {}]], 0],
          (* 共通鍵 (SVEF v1) の退役した版の鍵がこの機の鍵ストアに残っている数 (SourceVaultAtRestPurgeRetiredKeys で外す) *)
          "RetiredSharedKeysOnThisMachine" -> If[AssociationQ[e],
            Count[Rest[iATEntryKeySets[e]], ks_ /; ks["Scheme"] === "svef1" && StringQ[ks["Refs"]["Enc"]] && NBAccess`NBKeyMaterialExistsQ[ks["Refs"]["Enc"]]], 0],
          "KeysOnThisMachine" -> (AssociationQ[e] && AllTrue[iATEntryKeySets[e], iATKeySetPresentQ]),
          "Assurance" -> If[AssociationQ[e], iATAssurance[e], Missing[]],
          "Ready" -> SourceVaultAtRestReadyQ[g], "Enforced" -> MemberQ[iATEnforcedGroups[], g]|>]] /@ Keys[$SourceVaultKeyGroups]],
    "AssuranceNote" -> Which[
      AnyTrue[Values[groups], iATAssurance[#] === "OSCredentialTemporary" &], $iATAssuranceNote,
      AnyTrue[Values[groups], Function[e, AnyTrue[Rest[iATEntryKeySets[e]], #Scheme === "svef1" && StringQ[#Refs["Enc"]] && NBAccess`NBKeyMaterialExistsQ[#Refs["Enc"]] &]]],
        $iATAssuranceNoteRetired,
      True, None],
    "Lease" -> iATLeaseInfo[],
    "EnforcedGroups" -> Lookup[ring, "EnforcedGroups", {}], "EnforcedInThisKernel" -> $SourceVaultAtRestEnforce,
    "Maintenance" -> With[{m = iATMaintenanceInfo[]}, If[AssociationQ[m],
      <|"Machine" -> Lookup[m, "Machine", Missing[]], "StartedAt" -> Lookup[m, "StartedAt", Missing[]], "OwnedByThisKernel" -> (Lookup[m, "RunId", ""] === $iATMaintenanceRun)|>, None]],
    "Machine" -> iATMachine[]|>];

(* 鍵の交代 (2026-11-14): 新しい版の鍵を作って紙の回復で包み、今の版を Retired に移す。
   既存の暗号文は古い版のまま読める。SourceVaultAtRestReencryptFile で新しい版に書き直し、全部書き直したら
   古い版を外す (外す関数は後の段)。新しい版は訓練に合格するまで書き込みに使わない。
   使う場面: 段 1 の鍵を PRF に移すとき (SystemCredential に置いていた間の写しを無効にする)、紙が漏れたおそれがあるとき。 *)
SourceVaultRotateClassKey[group_String] := Module[{rd, ring, e, v, nv, refs, meta, pub, w, rEnc, rMac},
  If[! KeyExistsQ[$SourceVaultKeyGroups, group], Return[iATFail["UnknownKeyGroup", "鍵の組 " <> group <> " は表にありません。"]]];
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"]; e = Lookup[Lookup[ring, "KeyGroups", <||>], group, Null];
  If[! AssociationQ[e], Return[iATFail["KeyGroupMissing", "鍵の組 " <> group <> " は台帳にありません。先に SourceVaultEnsureClassKey で作ってください。"]]];
  If[iATV2Q[e], Return[iATFail["UsePRFRotation", "鍵の組 " <> group <> " はセキュリティキーで守る版 (SVEF v2) です。交代は SourceVaultRotateClassKeyPRF で行います (共通鍵の版に戻すことはしません)。"]]];
  If[! AssociationQ[ring["Recovery"]], Return[iATFail["RecoveryKeyMissing", "紙の回復キーがありません。"]]];
  If[! AllTrue[iATEntryKeySets[e], iATKeySetPresentQ],
    Return[iATFail["KeyMissing", "鍵の組 " <> group <> " の今の版か退役した版の鍵が、この機に無いか指紋が違います。交代の前に SourceVaultRecoverKeys[] で戻してください。"]]];
  v = iATEntryVersion[e]; nv = Max[Append[Lookup[Lookup[e, "Retired", {}], "KeyVersion", {}], v]] + 1;
  refs = iATKeyRefs[group, nv];
  meta = <|"Owner" -> "SourceVault", "KeyGroup" -> group, "Tier" -> $SourceVaultKeyGroups[group]["Tier"], "KeyVersion" -> nv|>;
  rEnc = NBAccess`NBGenerateSymmetricKeyRef[refs["Enc"], Join[meta, <|"Purpose" -> "at-rest enc " <> group|>], "CreateOnly" -> True];
  rMac = NBAccess`NBGenerateMacKeyRef[refs["Mac"], Join[meta, <|"Purpose" -> "at-rest mac " <> group|>], "CreateOnly" -> True];
  If[! (NBAccess`NBKeyMaterialExistsQ[refs["Enc"]] && NBAccess`NBKeyMaterialExistsQ[refs["Mac"]]),
    Return[iATFail["KeyCreateFailed", "新しい版の鍵を鍵ストアに書けませんでした。"]]];
  pub = BinaryDeserialize[BaseDecode[ring["Recovery"]["PublicKeyB64"]]];
  w = iATWrapGroupForRecovery[group <> " v" <> ToString[nv], refs, pub, ring["Recovery"]["KeyId"]];
  If[FailureQ[w], Return[w]];
  ring["KeyGroups", group] = Join[e, <|
    "KeyVersion" -> nv, "EncKeyRef" -> refs["Enc"], "MacKeyRef" -> refs["Mac"],
    "EncFingerprint" -> iATFp[refs["Enc"]], "MacFingerprint" -> iATFp[refs["Mac"]],
    "CreatedAt" -> iATNowIso[], "CreatedOn" -> iATMachine[],
    "AdoptedExisting" -> (Lookup[rEnc, "Status", ""] === "Exists" || Lookup[rMac, "Status", ""] === "Exists"),
    "Recipients" -> Join[Lookup[e, "Recipients", <||>], <|"Recovery" -> w,
      "OSCredential" -> <|"Machines" -> {iATMachine[]}, "Temporary" -> ($SourceVaultKeyGroups[group]["Tier"] === 1)|>|>],
    "Retired" -> Append[Lookup[e, "Retired", {}], <|"KeyVersion" -> v, "EncKeyRef" -> e["EncKeyRef"], "MacKeyRef" -> e["MacKeyRef"],
      "EncFingerprint" -> e["EncFingerprint"], "MacFingerprint" -> e["MacFingerprint"],
      "Recovery" -> Lookup[Lookup[e, "Recipients", <||>], "Recovery", Null], "CreatedAt" -> e["CreatedAt"], "RetiredAt" -> iATNowIso[]|>]|>];
  ring = iATWriteKeyring[ring];
  If[FailureQ[ring], Return[ring]];
  <|"Status" -> "Rotated", "KeyGroup" -> group, "KeyVersion" -> nv, "RetiredVersion" -> v,
    "Next" -> "SourceVaultRecoveryDrill[] に合格すると新しい版で書けるようになります。その後、古い版の暗号文を SourceVaultAtRestReencryptFile で書き直してください。"|>];

(* ============================================================
   段 1 の鍵を PRF で守る: SVEF v2 (2026-11-27、文書 13 の Y4・14 章、所有者の決定「その案で進める」)
   - 鍵の組の版ごとに RSA-3072 の組の鍵を作る。公開鍵は台帳に置き、書き手はそれだけで書ける
     (ファイルごとの 32 バイトの鍵 DEK を OAEP で包む)。書くのにセキュリティキーは要らない。
   - 組の秘密鍵は、版ごとの 32 バイトの秘密 S で包んで台帳に置く。S は受取人ごとに包む:
       PRF  = 所有者の鍵 (セキュリティキー) ごと。KEK = HMAC(PRF の値, "SVAR2 kek|組|版")。PRF の値は svfido の prfsign で
              タッチ + PIN のたびに取り出し、ファイルには書かない
       紙   = 紙の回復の公開鍵 (OAEP)
   - 改ざんの検出は今までどおり SystemCredential の MAC 鍵 (H0)。Dropbox や同期先が書き換えた暗号文は MAC で落ちる。
     MAC 鍵は S で包んだ写しも台帳に置き、解錠した機に無ければ取り込む (2 台目の機で紙を打たずに済む)。
   - 読むには解錠の期間 (lease) が要る: タッチ + PIN 1 回で組の秘密鍵をほどき、FE のカーネルのメモリにだけ置く。
     最長 2 時間・使わない 30 分で終わる。読むときに 2 分に 1 回まで、画面ロックとスリープを確かめ、見つけたら終わる。
     service や -script のカーネルには渡さない (委任はしない、所有者の決定)。
   - 公開鍵は所有者の鍵の PIN つきの署名 (Endorsements) で裏付ける。同じ Windows 利用者のコードが台帳の公開鍵を
     差し替えても、書き手は署名の無い公開鍵を使わない。
   ============================================================ *)
$iATMagic2 = ByteArray[{83, 86, 69, 70, 2, 0}];   (* "SVEF" 02 00 *)
$iATProofPrefix = "SourceVaultOwnerKeyProof/1\n";
iATPrfSalt[] := iATSha256[StringToByteArray["SourceVault at-rest PRF v1", "UTF-8"]];
iATV2Q[r_] := AssociationQ[r] && Lookup[r, "Scheme", "svef1"] === "svef2";
iATSym[key_ByteArray] := SymmetricKey[<|"Cipher" -> "AES256", "BlockMode" -> "CBC", "Key" -> key|>];
iATRandom32[] := GenerateSymmetricKey[]["Key"];   (* 32 バイト、暗号用の乱数 *)
iATMacHexKey[key_ByteArray, bytes_ByteArray] := SourceVault`SourceVaultHMACSHA256Hex[key, bytes];
iATCtEq[a_String, b_String] := SourceVault`SourceVaultConstantTimeEqualQ[a, b];
iATCtEq[___] := False;
iATBytesFp[b_ByteArray] := "sha256:" <> ToLowerCase[Hash[b, "SHA256", "HexString"]];
iATInteractiveQ[] := TrueQ[$Notebooks] || NBAccess`$NBCredentialBackend === "Memory";
iATOwnerKeyQ[] := Length[DownValues[SourceVault`OwnerKeyPrivate`iSVOKUnlockPrf]] > 0;
iATNonce[] := StringTake[ToLowerCase[Hash[iATRandom32[], "SHA256", "HexString"]], 16];

(* 確認の窓。試験 (Memory の鍵ストア) だけ $iATPrompt で差し替えられる *)
If[! ValueQ[$iATPrompt], $iATPrompt = Automatic];
iATAsk[kind_String, text_String] := Which[
  NBAccess`$NBCredentialBackend === "Memory" && $iATPrompt =!= Automatic, TrueQ[$iATPrompt[kind, text]],
  TrueQ[$Notebooks], TrueQ[Quiet @ Check[DialogInput[Evaluate[iATAskCells[text]], Evaluate[Sequence @@ $iATAskWindow]], False]],
  True, False];
(* DialogInput は HoldAll で、DialogInput[{変数}, 中身] の形もとる。引数は Evaluate で評価してから渡す (2026-12-11、文書 16 の 11.32.10 節)。
   - DialogInput[iATAskCells[text], Sequence @@ 設定] は、評価前の 2 つを変数と中身として受け取り、式がそのまま描かれて止まった。
   - DialogInput[DialogNotebook[セル, 設定]] は、CreateDialog が窓の既定の WindowSize -> All を こちらの設定より前に置き
     (前のほうが効く)、セルの既定 (ShowStringCharacters -> False など) も付けないので、窓が画面の幅まで広がり、題に引用符が付き、
     ボタンが見えないまま止まった。
   - セルの並びと設定を渡すと、DialogInput は CreateDialog[セル, 設定, Evaluator -> …] を呼び、こちらの設定が先に置かれる
     (ChoiceDialog と同じ道) *)
(* 文面は窓のテキストのセルにして、窓の幅で折り返す (2026-12-11、文書 16 の 11.32.6 節)。
   11-28 の形 (ChoiceDialog の中の幅 520 の Pane) は Pane の中では折り返したが、所有者の FE (strixhalo128) では窓が中身より狭く描かれ、
   右の 3 割ほどが切れた (折り返しの位置は隠れた FE と同じで、窓だけが狭い)。テキストのセルは実際の窓の幅で折り返すので、窓の大きさの
   見積もりがずれても切れない。縦に長いときは窓のスクロールバーで読む。取消・窓を閉じる・Esc は False *)
$iATAskWindow = {WindowTitle -> "SourceVault at-rest", WindowSize -> {560, All},
  WindowElements -> {"VerticalScrollBar"}, WindowFrameElements -> {"CloseBox", "ResizeArea"}};
iATAskCells[text_String] := {
  TextCell[Style["保存時の暗号化 (SourceVault)", Bold, 13, RGBColor[0.75, 0.3, 0.1]], "Text"],
  TextCell[text, "Text", FontSize -> 11, LineSpacing -> {1.15, 0}],
  ExpressionCell[ChoiceButtons[{"進める", "取消"}, {DialogReturn[True], DialogReturn[False]}], TextAlignment -> Right]};

(* 秘密 S から導く鍵と、受取人ごとの KEK *)
iATSecretKeys[s_ByteArray] := <|"PrivEnc" -> iATHmac[s, "SVAR2 priv enc"], "PrivMac" -> iATHmac[s, "SVAR2 priv mac"],
  "MacKeyWrap" -> iATHmac[s, "SVAR2 mackey wrap"]|>;
iATKek[p_ByteArray, g_String, v_Integer] := <|"Enc" -> iATHmac[p, "SVAR2 kek|" <> g <> "|" <> ToString[v]],
  "Mac" -> iATHmac[p, "SVAR2 kekmac|" <> g <> "|" <> ToString[v]]|>;
(* 共通鍵で包む (暗号化してから MAC)。ほどくときは MAC を先に確かめる *)
iATWrapSym[key_ByteArray, mackey_ByteArray, data_ByteArray] := With[{ct = BinarySerialize[Encrypt[iATSym[key], data]]},
  <|"WrappedB64" -> BaseEncode[ct], "Mac" -> iATMacHexKey[mackey, ct]|>];
iATUnwrapSym[w_Association, key_ByteArray, mackey_ByteArray] := Module[{ct, pt},
  ct = Quiet @ Check[BaseDecode[ToString @ Lookup[w, "WrappedB64", ""]], $Failed];
  If[! ByteArrayQ[ct] || ! iATCtEq[iATMacHexKey[mackey, ct], ToString @ Lookup[w, "Mac", ""]], Return[$Failed]];
  pt = Quiet @ Check[Decrypt[iATSym[key], BinaryDeserialize[ct]], $Failed];
  If[ByteArrayQ[pt], pt, $Failed]];
iATUnwrapSym[___] := $Failed;

(* 組の公開鍵 (指紋の照合つき) と秘密鍵 (S でほどき、公開鍵と対になることを確かめる) *)
iATGroupPub[r_Association] := Module[{b = Quiet @ Check[BaseDecode[ToString @ Lookup[r, "GroupPublicKeyB64", ""]], $Failed], pub},
  If[! ByteArrayQ[b] || iATBytesFp[b] =!= Lookup[r, "GroupKeyFingerprint", ""], Return[$Failed]];
  pub = Quiet @ Check[BinaryDeserialize[b], $Failed];
  If[Head[pub] === PublicKey && Lookup[pub[[1]], "Type", ""] === "RSA", pub, $Failed]];
iATGroupPub[_] := $Failed;
iATOpenGroupPrivate[r_Association, s_ByteArray] := Module[{k = iATSecretKeys[s], pt, pk, pub = iATGroupPub[r]},
  If[pub === $Failed, Return[$Failed]];
  pt = iATUnwrapSym[<|"WrappedB64" -> Lookup[r, "GroupPrivateKeyCtB64", ""], "Mac" -> Lookup[r, "GroupPrivateKeyMac", ""]|>, k["PrivEnc"], k["PrivMac"]];
  If[! ByteArrayQ[pt], Return[$Failed]];
  pk = Quiet @ Check[BinaryDeserialize[pt], $Failed];
  If[Head[pk] =!= PrivateKey || Lookup[pk[[1]], "PublicModulus", 0] =!= Lookup[pub[[1]], "PublicModulus", 1], Return[$Failed]];
  pk];
iATOpenGroupPrivate[___] := $Failed;

(* 公開鍵の裏付け: 所有者の鍵 (使用中か退役) の PIN つきの署名の文に「組|版|指紋」の行がある。確かめられたものだけ覚える *)
iATEndorseLine[g_String, v_Integer, fp_String] := g <> "|" <> ToString[v] <> "|" <> fp;
If[! AssociationQ[$iATEndorseCache], $iATEndorseCache = <||>];
iATEndorsedQ[g_String, r_Association] := Module[{v = iATEntryVersion[r], fp = Lookup[r, "GroupKeyFingerprint", ""], ok},
  If[TrueQ[Lookup[$iATEndorseCache, Key[{g, v, fp}], False]], Return[True]];
  If[Length[DownValues[SourceVault`SourceVaultOwnerKeyVerifyAssertion]] === 0, Return[False]];
  ok = AnyTrue[Lookup[r, "Endorsements", {}], Function[en, AssociationQ[en] && StringQ[Lookup[en, "Payload", Null]] &&
      StringStartsQ[en["Payload"], $iATProofPrefix <> "atrest-groupkeys\n"] &&
      MemberQ[StringSplit[en["Payload"], "\n"], iATEndorseLine[g, v, fp]] && AssociationQ[Lookup[en, "Signature", Null]] &&
      TrueQ[Quiet @ Check[SourceVault`SourceVaultOwnerKeyVerifyAssertion[en["Payload"], en["Signature"],
        "RequireUV" -> True, "AllowStates" -> {"Active", "Retired"}]["Valid"], False]]]];
  If[ok, $iATEndorseCache[{g, v, fp}] = True];
  ok];

(* MAC 鍵がこの機に無ければ、S で包んだ写しから取り込む (指紋が合わなければ消して失敗) *)
iATEnsureV2MacKey[r_Association, s_ByteArray] := Module[{ref = r["MacKeyRef"], w, got},
  If[NBAccess`NBKeyMaterialExistsQ[ref], Return[{}]];
  w = Quiet @ Check[BinaryDeserialize[BaseDecode[ToString @ Lookup[r, "MacKeyWrappedB64", ""]]], $Failed];
  If[! AssociationQ[w] || ! KeyExistsQ[w, ref], Return[{}]];
  got = Quiet @ Check[NBAccess`NBImportWrappedKeys[KeyTake[w, {ref}], iATSym[iATSecretKeys[s]["MacKeyWrap"]]], {}];
  If[! MemberQ[got, ref], Return[{}]];
  If[iATFp[ref] =!= r["MacFingerprint"], Quiet @ NBAccess`NBDeleteCredentialKey[ref]; Return[{}]];
  {ref}];

(* 退役させるときに残す項目 (古い版の暗号文を読み続けるため) *)
iATRetireRecord[e_Association] := If[iATV2Q[e],
  Join[KeyTake[e, {"Scheme", "KeyVersion", "MacKeyRef", "MacFingerprint", "MacKeyWrappedB64", "GroupPublicKeyB64", "GroupKeyFingerprint",
      "GroupPrivateKeyCtB64", "GroupPrivateKeyMac", "Endorsements", "Recipients", "CreatedAt", "CreatedOn"}],
    <|"Recovery" -> Lookup[Lookup[e, "Recipients", <||>], "Recovery", Null], "RetiredAt" -> iATNowIso[]|>],
  <|"KeyVersion" -> iATEntryVersion[e], "EncKeyRef" -> e["EncKeyRef"], "MacKeyRef" -> e["MacKeyRef"],
    "EncFingerprint" -> e["EncFingerprint"], "MacFingerprint" -> e["MacFingerprint"],
    "Recovery" -> Lookup[Lookup[e, "Recipients", <||>], "Recovery", Null], "CreatedAt" -> Lookup[e, "CreatedAt", Null], "RetiredAt" -> iATNowIso[]|>];

(* 訓練: 紙から PRF の版の秘密 S に届き、組の秘密鍵が公開鍵と対になるか。届かない版の一覧を返す *)
iATDrillV2[ring_Association, pk_PrivateKey] := Flatten[KeyValueMap[Function[{g, e},
    Function[ks, If[ks["Scheme"] =!= "svef2", {},
      With[{sw = ks["Recovery"]},
        With[{s = If[AssociationQ[sw] && StringQ[Lookup[sw, "SecretWrappedB64", Null]],
            Quiet @ Check[Decrypt[pk, BinaryDeserialize[BaseDecode[sw["SecretWrappedB64"]]]], $Failed], $Failed]},
          If[ByteArrayQ[s] && Head[iATOpenGroupPrivate[ks["Record"], s]] === PrivateKey, {}, {g <> " v" <> ToString[ks["Version"]]}]]]]] /@
      iATEntryKeySets[e]], Lookup[ring, "KeyGroups", <||>]]];
iATDrillV2[___] := {"RecoveryPrivateKeyUnavailable"};

(* ------------------------------------------------------------
   解錠の期間 (lease)。FE のカーネルのメモリにだけある。
   ------------------------------------------------------------ *)
If[! ValueQ[$iATLease], $iATLease = None];
If[! ValueQ[$iATSessionProbe], $iATSessionProbe = Automatic];   (* 試験 (Memory の鍵ストア) だけ差し替える *)
$iATLeaseCaps = <|"MaxSeconds" -> 7200, "IdleSeconds" -> 1800|>;   (* 2026-11-27 所有者の決定 *)
$iATLeaseProbeSeconds = 120;
iATUnlockLog[] := FileNameJoin[{iATLocalStateDir[], "atrest", "unlock.jsonl"}];
iATUtcToAbs[s_String] := Module[{m = StringCases[s,
    RegularExpression["(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})"] :> (FromDigits /@ {"$1", "$2", "$3", "$4", "$5", "$6"}), 1]},
  If[m === {}, Missing[], Quiet @ Check[AbsoluteTime[DateObject[First[m], TimeZone -> 0]], Missing[]]]];
(* 画面ロック (LogonUI.exe が動いている) と、最後にスリープに入った時刻 (Kernel-Power 42)。測った値: 約 375 ms + 約 50 ms *)
iATSessionProbeReal[] := Module[{lk, sl, t},
  If[$OperatingSystem =!= "Windows", Return[<|"Locked" -> False, "LastSleepAt" -> Missing[]|>]];
  lk = Quiet @ Check[RunProcess[{"tasklist", "/FI", "IMAGENAME eq LogonUI.exe", "/NH"}], $Failed];
  sl = Quiet @ Check[RunProcess[{"wevtutil", "qe", "System",
      "/q:*[System[Provider[@Name='Microsoft-Windows-Kernel-Power'] and (EventID=42)]]", "/c:1", "/rd:true", "/f:xml"}], $Failed];
  t = If[AssociationQ[sl], StringCases[ToString[sl["StandardOutput"]], "SystemTime='" ~~ x : Except["'"] .. ~~ "'" :> x, 1], {}];
  <|"Locked" -> (AssociationQ[lk] && StringContainsQ[ToLowerCase[ToString[lk["StandardOutput"]]], "logonui.exe"]),
    "LastSleepAt" -> If[t === {}, Missing[], iATUtcToAbs[First[t]]]|>];
iATSessionProbe[] := If[NBAccess`$NBCredentialBackend === "Memory" && $iATSessionProbe =!= Automatic, $iATSessionProbe[], iATSessionProbeReal[]];

(* 先に鍵を捨ててから記録する (2026-12-29: 後始末のタスクが途中に割り込んでも、記録が 2 行にならない)。タスクは最後に外す *)
iATLeaseClose[reason_String] := With[{l = $iATLease},
  $iATLease = None;
  If[AssociationQ[l],
    iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "Closed", "Reason" -> reason, "Machine" -> iATMachine[],
      "OpenedAt" -> l["OpenedAtUTC"], "Method" -> l["Method"], "Reads" -> l["Reads"]|>]];
  iATLeaseSweepTaskRemove[];
  $iATLease];
(* 期限の判定 (2026-12-29 に 1 か所にまとめた): 期限が来ていれば閉じる理由、まだなら None。時刻だけを見る *)
iATLeaseExpiry[l_Association, now_?NumericQ] := Which[
  ! TrueQ[now - l["OpenedAt"] < l["MaxSeconds"]], "MaxReached",
  ! TrueQ[now - l["LastUse"] < l["IdleSeconds"]], "Idle",
  True, None];
(* 後始末 (2026-12-29): 期限の来た解錠を、次に読むのを待たずに閉じて、組の秘密鍵をメモリに残さない。見るのは時刻だけで、
   画面ロック・スリープは確かめない (RunProcess を割り込みで走らせない)。セルや窓には触れない (閉じたときに自分のタスクを
   TaskRemove で外すだけ。nbenc の iNBEDisarmSweep と同じ)。閉じた理由か None を返す *)
iATLeaseSweep[] := With[{l = $iATLease}, If[AssociationQ[l],
  With[{why = iATLeaseExpiry[l, AbsoluteTime[]]}, If[why =!= None, iATLeaseClose[why]]; why], None]];
If[! ValueQ[$iATLeaseSweepTask], $iATLeaseSweepTask = None];
$iATLeaseSweepSeconds = 60;
iATLeaseSweepTaskRemove[] := With[{t = $iATLeaseSweepTask},
  $iATLeaseSweepTask = None;
  If[t =!= None, Quiet @ Check[TaskRemove[t], Null]];];
(* 解錠 1 回につきタスクは 1 つ。回数は、解錠の最長時間 + 余裕 *)
iATLeaseSweepTaskEnsure[maxSeconds_?NumericQ] := If[! iATEvalSeamQ[] && TrueQ[$Notebooks],
  iATLeaseSweepTaskRemove[];
  $iATLeaseSweepTask = With[{spec = {$iATLeaseSweepSeconds, Ceiling[maxSeconds/$iATLeaseSweepSeconds] + 3}},
    Quiet @ Check[SessionSubmit[ScheduledTask[Quiet @ Check[iATLeaseSweep[], Null], spec]], None]]];
iATLockedFail[g_String, tag_String] := iATFail[tag,
  "鍵の組 " <> g <> " (段 1) の暗号文を読むには解錠が要ります。FE のセルで評価すると、その場で解錠して読むかを尋ねます (Dynamic・既定の Button・裏のタスク・ClaudeEval が実行する提案コードの中からは尋ねられません)。まとまった作業では SourceVaultAtRestUnlock[] で解錠できます (最長 2 時間、使わない 30 分で終わります)。",
  <|"KeyGroup" -> g|>];

(* ------------------------------------------------------------
   尋ねられずに断った読み出しの記録 (2026-12-04)
   ClaudeEval の runtime は提案コードを tick (ScheduledTask) の中で実行するので、段 1 の読み出しは窓を出さずに断られる
   (11-28 の決定どおり)。ところが断られた側が Failure を「無い」「0 件」に丸めると、所有者にも LLM にも理由が伝わらず、
   0 行の表や見当違いの説明になった (2026-12-04、成績と Cerezo の読み出し)。
   ここでは、尋ねられない評価で断った読み出しを数えておく。読みの動き (断ること) は変えない。
   持つのは通し番号・鍵の組・分類・理由のタグ・時刻だけ (パス・中身・鍵は持たない)。メモリだけ、直近 $iATRefusalKeep 件。
   ------------------------------------------------------------ *)
If[! IntegerQ[$iATRefusalSeq], $iATRefusalSeq = 0];
If[! ListQ[$iATRefusals], $iATRefusals = {}];
$iATRefusalKeep = 400;
iATNoteRefusal[groups_List, tag_, header_] := Module[{h = If[AssociationQ[header], header, <||>], cls},
  cls = Lookup[h, "ClassId", Missing["NotInHeader"]];
  $iATRefusalSeq++;
  $iATRefusals = Append[$iATRefusals, <|"Seq" -> $iATRefusalSeq, "KeyGroups" -> Select[groups, StringQ],
    "ClassId" -> If[StringQ[cls], cls, "?"], "Reason" -> If[StringQ[tag], tag, "AtRestLocked"], "At" -> AbsoluteTime[]|>];
  If[Length[$iATRefusals] > $iATRefusalKeep, $iATRefusals = Take[$iATRefusals, -$iATRefusalKeep]];];
iATNoteRefusal[___] := Null;

SourceVaultAtRestRefusalMark[] := $iATRefusalSeq;
SourceVaultAtRestRefusalMark[___] := iATFail["BadArguments", "SourceVaultAtRestRefusalMark[] に引数は要りません。"];
SourceVaultAtRestRefusalsSince[mark_Integer] := Module[{rs = Select[$iATRefusals, #["Seq"] > mark &], groups},
  groups = Union[Flatten[Lookup[rs, "KeyGroups", {}]]];
  (* Count は通し番号の差 (覚えている件数を超えても正しい) *)
  <|"Count" -> Max[0, $iATRefusalSeq - Max[mark, 0]], "KeyGroups" -> groups,
    "Categories" -> (ToString[Lookup[Lookup[$SourceVaultKeyGroups, #, <||>], "Category", #]] & /@ groups),
    "Classes" -> Counts[Lookup[rs, "ClassId", {}]], "Reasons" -> Counts[Lookup[rs, "Reason", {}]]|>];
SourceVaultAtRestRefusalsSince[___] := iATFail["BadArguments", "SourceVaultAtRestRefusalsSince[mark] の mark は SourceVaultAtRestRefusalMark[] の値 (整数) です。"];
(* 読むときの鍵: まず SourceVaultAtRestUnlock[] の解錠、無ければ読むときの問い合わせ (下の節) *)
iATLeaseKey[g_String, v_Integer, header_ : <||>] := With[{k = iATBroadLeaseKey[g, v]},
  If[Head[k] === PrivateKey, k, iATReadUnlockKey[g, v, header, k]]];
iATBroadLeaseKey[g_String, v_Integer] := Module[{l = $iATLease, now = AbsoluteTime[], pr, k, why},
  If[! AssociationQ[l], Return[iATLockedFail[g, "AtRestLocked"]]];
  why = iATLeaseExpiry[l, now];
  If[why =!= None, iATLeaseClose[why]; Return[iATLockedFail[g, "AtRestLeaseExpired"]]];
  If[now - l["LastProbeAt"] >= $iATLeaseProbeSeconds,
    pr = iATSessionProbe[];
    (* 確かめている間に後始末のタスクが閉じていたら、その解錠は使わない *)
    If[! AssociationQ[$iATLease], Return[iATLockedFail[g, "AtRestLeaseExpired"]]];
    $iATLease["LastProbeAt"] = now;
    If[TrueQ[Lookup[pr, "Locked", False]], iATLeaseClose["ScreenLocked"]; Return[iATLockedFail[g, "AtRestLeaseExpired"]]];
    If[NumericQ[Lookup[pr, "LastSleepAt", Missing[]]] && pr["LastSleepAt"] > l["OpenedAt"],
      iATLeaseClose["Slept"]; Return[iATLockedFail[g, "AtRestLeaseExpired"]]]];
  k = Lookup[l["Keys"], Key[{g, v}], None];
  If[Head[k] =!= PrivateKey,
    Return[iATFail["AtRestNotInLease", "今の解錠に、鍵の組 " <> g <> " の版 " <> ToString[v] <> " は入っていません。SourceVaultAtRestUnlock[] で解錠し直してください。",
      <|"KeyGroup" -> g, "KeyVersion" -> v|>]]];
  $iATLease["LastUse"] = now;
  $iATLease["Reads"] = Append[$iATLease["Reads"], g -> Lookup[$iATLease["Reads"], g, 0] + 1];
  k];
(* 期限が来ていれば、ここで閉じて Open -> False を返す (2026-12-29)。残りは切り上げなので、開いている間は必ず 1 以上。
   見ただけでは "LastUse" を変えない。画面ロック・スリープはここでは確かめない (読むときに確かめる) *)
iATLeaseInfo[] := Append[With[{l = $iATLease, now = AbsoluteTime[]},
  With[{why = If[AssociationQ[l], iATLeaseExpiry[l, now], None]},
    If[why =!= None, iATLeaseClose[why]];
    If[AssociationQ[l] && why === None,
      <|"Open" -> True, "Groups" -> l["Groups"], "Method" -> l["Method"], "KeyName" -> l["KeyName"], "OpenedAt" -> l["OpenedAtUTC"],
        "ExpiresInSeconds" -> Ceiling[l["MaxSeconds"] - (now - l["OpenedAt"])],
        "IdleExpiresInSeconds" -> Ceiling[l["IdleSeconds"] - (now - l["LastUse"])], "Reads" -> l["Reads"]|>,
      <|"Open" -> False|>]]], "ReadUnlocks" -> iATReadUnlockInfo[]];

(* PRF で守る版 (今の版と退役した版) を持つ組 → {{組, 鍵の組の版の項目}..} *)
iATV2Versions[ring_Association, groups_List] := Flatten[Function[g,
    {g, #} & /@ Select[iATEntryKeySets[ring["KeyGroups", g]], #Scheme === "svef2" &]] /@ groups, 1];

Options[SourceVaultAtRestUnlock] = {"Groups" -> Automatic, "MaxSeconds" -> 7200, "IdleSeconds" -> 1800, "Method" -> "Key", "Code" -> Automatic};
SourceVaultAtRestUnlock[OptionsPattern[]] := Module[
  {rd, ring, all, groups, versions, mx = OptionValue["MaxSeconds"], idle = OptionValue["IdleSeconds"], method = OptionValue["Method"],
   keys = <||>, notOpened = {}, keyName = Null, pk, imported = {}, open, o},
  If[! iATInteractiveQ[], Return[iATFail["NoFrontEnd", "解錠は FE のノートブックからだけ行えます (service や -script のカーネルには鍵を渡しません)。"]]];
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"];
  all = Select[Keys[Lookup[ring, "KeyGroups", <||>]], AnyTrue[iATEntryKeySets[ring["KeyGroups", #]], Function[ks, ks["Scheme"] === "svef2"]] &];
  If[all === {}, Return[iATFail["NoPRFGroups", "セキュリティキーで守る鍵の組がまだありません (SourceVaultRotateClassKeyPRF で交代させます)。"]]];
  groups = Replace[OptionValue["Groups"], Automatic -> all];
  If[StringQ[groups], groups = {groups}];
  If[! ListQ[groups] || groups === {} || ! SubsetQ[all, groups],
    Return[iATFail["BadGroups", "解錠できる鍵の組は " <> StringRiffle[all, ", "] <> " です。"]]];
  If[! (NumericQ[mx] && 0 < mx <= $iATLeaseCaps["MaxSeconds"]) || ! (NumericQ[idle] && 0 < idle <= $iATLeaseCaps["IdleSeconds"]),
    Return[iATFail["BadLeaseLength", "解錠の期間は最長 7200 秒 (2 時間)、使わない時間は最長 1800 秒 (30 分) までです (2026-11-27 所有者の決定)。"]]];
  versions = iATV2Versions[ring, groups];
  (* 1 つの版をほどく: S → 組の秘密鍵 (と、無ければ MAC 鍵の取り込み) *)
  open[gk_List, s_] := Module[{g = gk[[1]], ks = gk[[2]], pkk},
    pkk = If[ByteArrayQ[s] && Length[s] === 32, iATOpenGroupPrivate[ks["Record"], s], $Failed];
    If[Head[pkk] =!= PrivateKey,
      AppendTo[notOpened, <|"KeyGroup" -> g, "KeyVersion" -> ks["Version"], "Reason" -> "UnwrapFailed"|>],
      AssociateTo[keys, {g, ks["Version"]} -> pkk];
      imported = Join[imported, iATEnsureV2MacKey[ks["Record"], s]]]];
  Switch[method,
    "Key",
      o = iATKeyOpen[versions, groups, "atrest-unlock"];
      If[FailureQ[o], Return[o]];
      keys = o["Keys"]; notOpened = o["NotOpened"]; imported = o["Imported"]; keyName = o["KeyName"],
    "Paper",
      pk = iATRecoveryPrivateKey[ring, OptionValue["Code"]]; If[FailureQ[pk], Return[pk]];
      Scan[Function[gk, With[{sw = gk[[2]]["Recovery"]},
          open[gk, If[AssociationQ[sw] && StringQ[Lookup[sw, "SecretWrappedB64", Null]],
            Quiet @ Check[Decrypt[pk, BinaryDeserialize[BaseDecode[sw["SecretWrappedB64"]]]], $Failed], $Failed]]]], versions];
      ClearAll[pk]; keyName = "paper",
    _, Return[iATFail["BadMethod", "Method は \"Key\" (セキュリティキー) か \"Paper\" (紙の回復キー) です。"]]];
  If[keys === <||>, Return[iATFail["UnlockFailed", "どの鍵の組もほどけませんでした。", <|"NotOpened" -> notOpened|>]]];
  If[AssociationQ[$iATLease], iATLeaseClose["Replaced"]];
  $iATLease = <|"Keys" -> keys, "OpenedAt" -> AbsoluteTime[], "OpenedAtUTC" -> iATNowIso[], "LastUse" -> AbsoluteTime[],
    "LastProbeAt" -> AbsoluteTime[], "MaxSeconds" -> mx, "IdleSeconds" -> idle, "Method" -> method, "KeyName" -> keyName,
    "Groups" -> Union[First /@ Keys[keys]], "Reads" -> <||>|>;
  iATLeaseSweepTaskEnsure[mx];
  iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "Opened", "Method" -> method, "Key" -> keyName, "Machine" -> iATMachine[],
    "Groups" -> $iATLease["Groups"], "Versions" -> Length[keys], "MaxSeconds" -> mx, "IdleSeconds" -> idle, "MacKeysImported" -> Length[imported]|>];
  <|"Status" -> "Unlocked", "Groups" -> $iATLease["Groups"], "Versions" -> Length[keys], "Method" -> method, "KeyName" -> keyName,
    "ExpiresInSeconds" -> mx, "IdleSeconds" -> idle, "NotOpened" -> notOpened, "MacKeysImported" -> Length[imported]|>];
SourceVaultAtRestUnlock[___] := iATFail["BadArguments", "SourceVaultAtRestUnlock[] か、\"Groups\" などのオプションを渡してください。"];

SourceVaultAtRestLock[] := Module[{was = AssociationQ[$iATLease] || Length[$iATReadUnlocks] > 0, nb, n, dropped, ix, ixClosed},
  iATLeaseClose["Owner"]; Scan[iATReadClose[#, "Owner"] &, Keys[$iATReadUnlocks]]; $iATReadDeclined = <||>;
  (* ノートブックの解錠 (SourceVault_nbenc.wl が、復号したセルの中身をメモリに持つ期間) も一緒に閉じる (2026-12-05 所有者の決定。
     文書 16 の 11.8 節)。nbenc を読み込んでいなければ何もしない。保留の置物の中身 (ファイルに無い) も消える。ここでは尋ねない
     (全部を閉じる操作を、窓で止めない)。消した数は戻り値に入れる *)
  nb = If[Length[DownValues[SourceVault`SourceVaultNBEncLock]] > 0, Quiet @ Check[SourceVault`SourceVaultNBEncLock[], None], None];
  n = If[AssociationQ[nb], Replace[Lookup[nb, "Notebooks", 0], Except[_Integer] -> 0], 0];
  dropped = If[AssociationQ[nb], Replace[Lookup[nb, "PendingDropped", 0], Except[_Integer] -> 0], 0];
  (* 検索のために復号した索引 (SourceVault_nbindex.wl がメモリに持つ I3 の文) も捨てる (2026-12-05 所有者の決定。文書 16 の 11.9 節)。
     nbindex を読み込んでいなければ何もしない *)
  ix = If[Length[DownValues[SourceVault`SourceVaultNBIndexClose]] > 0, Quiet @ Check[SourceVault`SourceVaultNBIndexClose[], None], None];
  ixClosed = AssociationQ[ix] && Lookup[ix, "Status", None] === "Closed";
  <|"Status" -> "Locked", "WasOpen" -> (was || n > 0 || ixClosed), "Notebooks" -> n, "PendingDropped" -> dropped, "IndexClosed" -> ixClosed|>];
SourceVaultAtRestLock[___] := iATFail["BadArguments", "SourceVaultAtRestLock[] に引数は要りません。"];

(* セキュリティキーの PRF で、版の一覧 ({{組, 版の項目}..}) をほどく。<|Keys, NotOpened, KeyName, Imported|> か Failure。
   PRF の値はこの関数の中だけに置く *)
iATKeyOpen[versions_List, groups_List, purpose_String] := Module[
  {payload, r, p, fp, keyName, keys = <||>, notOpened = {}, imported = {}},
  If[! iATOwnerKeyQ[], Return[iATFail["OwnerKeyModuleAbsent", "SourceVault_ownerkey.wl が読み込まれていません。"]]];
  payload = $iATProofPrefix <> StringRiffle[{purpose, iATMachine[], iATNonce[], StringRiffle[Sort[groups], ","]}, "\n"];
  r = SourceVault`OwnerKeyPrivate`iSVOKUnlockPrf[payload, iATPrfSalt[]];
  If[MatchQ[r, _Failure], Return[r]];
  p = r["PRF"]; fp = r["Fingerprint"]; keyName = r["KeyName"];
  Scan[Function[gk, Module[{w = Lookup[Lookup[Lookup[gk[[2]]["Record"], "Recipients", <||>], "PRF", <||>], fp, None], s, pkk},
      If[! AssociationQ[w],
        AppendTo[notOpened, <|"KeyGroup" -> gk[[1]], "KeyVersion" -> gk[[2]]["Version"], "Reason" -> "NotARecipient"|>],
        s = With[{k = iATKek[p, gk[[1]], gk[[2]]["Version"]]}, iATUnwrapSym[w, k["Enc"], k["Mac"]]];
        pkk = If[ByteArrayQ[s] && Length[s] === 32, iATOpenGroupPrivate[gk[[2]]["Record"], s], $Failed];
        If[Head[pkk] =!= PrivateKey,
          AppendTo[notOpened, <|"KeyGroup" -> gk[[1]], "KeyVersion" -> gk[[2]]["Version"], "Reason" -> "UnwrapFailed"|>],
          AssociateTo[keys, {gk[[1]], gk[[2]]["Version"]} -> pkk];
          imported = Join[imported, iATEnsureV2MacKey[gk[[2]]["Record"], s]]]]]], versions];
  ClearAll[p, r];
  <|"Keys" -> keys, "NotOpened" -> notOpened, "KeyName" -> keyName, "Imported" -> imported|>];

(* ------------------------------------------------------------
   読むときの問い合わせ (2026-11-28 所有者の依頼)
   解錠していない組の暗号文 (SVEF v2) を読もうとしたとき、FE の通常の評価なら、その場で「この組を、この評価の間だけ
   解錠して読むか」を尋ねる。進めるなら PIN + タッチで、その組の鍵だけをほどき、今の評価 (In の番号) に結び付ける。
   別のセルの評価・使わない 60 秒・最長 10 分・画面ロック / スリープで閉じる。
   割り込みの評価 (Dynamic・既定の Button・ScheduledTask・LLM の tick) では尋ねず、この解錠も使えない
   (FE の DialogInput が断る条件 System`FEDump`disallowPreemptiveUse と同じ)。
   取消・PIN の取消のあとは、同じ評価の中では同じ組をもう尋ねない (ファイルの数だけ窓を出さない)。
   SourceVaultAtRestUnlock[] (全組・最長 2 時間) は、移行の確かめのようなまとまった作業のために残す。
   ------------------------------------------------------------ *)
If[! AssociationQ[$iATReadUnlocks], $iATReadUnlocks = <||>];     (* 組 → 期間 (鍵はここにだけ) *)
If[! AssociationQ[$iATReadDeclined], $iATReadDeclined = <||>];   (* 組 → 断った評価 *)
If[! ValueQ[$iATReadSweepTask], $iATReadSweepTask = None];
If[! ValueQ[$iATEvalSeam], $iATEvalSeam = Automatic];   (* 試験 (Memory の鍵ストア) だけ: <|"Line", "Preemptive", "Input"|> *)
$iATReadUnlockCaps = <|"IdleSeconds" -> 60, "MaxSeconds" -> 600|>;

iATEvalSeamQ[] := NBAccess`$NBCredentialBackend === "Memory" && AssociationQ[$iATEvalSeam];
iATLineNow[] := If[iATEvalSeamQ[], $iATEvalSeam["Line"], {$SessionID, $Line}];
iATAskableQ[] := If[iATEvalSeamQ[], ! TrueQ[$iATEvalSeam["Preemptive"]],
  TrueQ[$Notebooks] && ! TrueQ[$SynchronousEvaluation] && ! TrueQ[Quiet[MathLink`IsPreemptive[]]] &&
    Quiet[MathLink`PreemptionEnabledQ[]] =!= False];
(* 評価の中の区切り (SourceVaultAtRestWithReadScope、2026-12-04)。
   Method -> "Queued" の Button の評価は In の番号を進めないので、番号だけでは「直前のセルの評価」と区別できない
   (直前のセルで開いた解錠が、使わない 60 秒の間は Button からも使えてしまう。窓の「評価中の入力」も直前のセルのものになる)。
   区切りの中では範囲に "Sub" を足す: 外で開いた解錠は使えず、中で開いた解錠は出るときに閉じる。
   $iATSubScope: None か <|"Id" -> 整数, "Input" -> 文字列 | None|>。$iATSubLog: None か <|"Unlocked" -> {組..}, "Declined" -> {組..}|> *)
If[! ValueQ[$iATSubScope], $iATSubScope = None];
If[! ValueQ[$iATSubLog], $iATSubLog = None];
If[! IntegerQ[$iATSubScopeSeq], $iATSubScopeSeq = 0];
iATSubNow[] := If[AssociationQ[$iATSubScope], Lookup[$iATSubScope, "Id", None], None];
iATSubOf[x_] := Lookup[Lookup[If[AssociationQ[x], x, <||>], "Scope", <||>], "Sub", None];
iATSubNote[kind_String, groups_List] := If[AssociationQ[$iATSubLog],
  $iATSubLog = Append[$iATSubLog, kind -> Union[Lookup[$iATSubLog, kind, {}], Select[groups, StringQ]]];];
(* 今の評価。尋ねられない評価なら None (この解錠も使えない) *)
iATEvalScope[] := If[iATAskableQ[],
  With[{s = iATSubNow[]}, If[s === None, <|"Line" -> iATLineNow[]|>, <|"Line" -> iATLineNow[], "Sub" -> s|>]], None];
(* 評価中のセルの入力 (In[n]) を、評価せずに文字列にする。区切りの中では、区切りを作った側が渡した説明 (無ければ出さない) *)
iATInputText[] := Which[
  AssociationQ[$iATSubScope], With[{t = Lookup[$iATSubScope, "Input", None]}, If[StringQ[t], t, None]],
  iATEvalSeamQ[], Lookup[$iATEvalSeam, "Input", None],
  True, Module[{n = $Line, r},
    r = SelectFirst[Quiet @ Check[DownValues[In], {}], Quiet @ Check[Extract[#, {1, 1, 1}], None] === n &, None];
    If[r === None, None,
      "In[" <> ToString[n] <> "]  " <> iATClipText[Extract[r, {2}, Function[e, ToString[Unevaluated[e], InputForm], HoldAll]], 240]]]];
iATClipText[s_String, n_Integer] := If[StringLength[s] > n, StringTake[s, n] <> " …", s];
iATClipText[_, _] := "";

iATReadUnlockInfo[] := KeyValueMap[Function[{g, e}, <|"KeyGroup" -> g, "OpenedAt" -> e["OpenedAtUTC"], "KeyName" -> e["KeyName"],
    "Reads" -> e["Reads"], "Versions" -> Length[e["Keys"]],
    "IdleExpiresInSeconds" -> Max[0, Round[e["LastUse"] + $iATReadUnlockCaps["IdleSeconds"] - AbsoluteTime[]]]|>], $iATReadUnlocks];

iATReadClose[g_String, reason_String] := With[{e = Lookup[$iATReadUnlocks, g, None]},
  If[AssociationQ[e],
    iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "Closed", "Kind" -> "Read", "Reason" -> reason, "Machine" -> iATMachine[],
      "Groups" -> {g}, "OpenedAt" -> e["OpenedAtUTC"], "Reads" -> <|g -> e["Reads"]|>|>]];
  $iATReadUnlocks = KeyDrop[$iATReadUnlocks, g]];
iATReadDecline[g_String, scope_Association, reason_String] := (
  $iATReadDeclined[g] = <|"Scope" -> scope, "At" -> AbsoluteTime[]|>;
  iATSubNote["Declined", {g}];
  iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "Declined", "Kind" -> "Read", "Reason" -> reason,
    "Machine" -> iATMachine[], "Groups" -> {g}|>]);

(* 終わった期間を閉じる。probeQ が True なら画面ロック・スリープも確かめる (タスクからは確かめない: RunProcess を割り込みで走らせない) *)
iATReadSweep[probeQ_ : True] := Module[{now = AbsoluteTime[], ln = iATLineNow[], sub = iATSubNow[], pr = None},
  KeyValueMap[Function[{g, e}, Module[{why},
      why = Which[
        e["Scope"]["Line"] =!= ln, "EvaluationEnded",
        (* 区切りの中で開いた解錠は、その区切りの中でだけ生きる (外の評価で開いたものは、区切りの中でも閉じない: 中では使えないだけ) *)
        ! MatchQ[iATSubOf[e], None | sub], "EvaluationEnded",
        now - e["LastUse"] > $iATReadUnlockCaps["IdleSeconds"], "Idle",
        now - e["OpenedAt"] > $iATReadUnlockCaps["MaxSeconds"], "MaxReached",
        True, None];
      If[why === None && TrueQ[probeQ] && now - e["LastProbeAt"] >= $iATLeaseProbeSeconds,
        If[pr === None, pr = iATSessionProbe[]];
        If[KeyExistsQ[$iATReadUnlocks, g], $iATReadUnlocks[g, "LastProbeAt"] = now];
        why = Which[TrueQ[Lookup[pr, "Locked", False]], "ScreenLocked",
          NumericQ[Lookup[pr, "LastSleepAt", Missing[]]] && pr["LastSleepAt"] > e["OpenedAt"], "Slept", True, None]];
      If[why =!= None, iATReadClose[g, why]]]], $iATReadUnlocks];
  $iATReadDeclined = Select[$iATReadDeclined,
    #["Scope"]["Line"] === ln && MatchQ[iATSubOf[#], None | sub] && now - #["At"] <= $iATReadUnlockCaps["MaxSeconds"] &];];
(* 評価が終わった後に鍵を残さないため、20 秒ごとに閉じる (最長 10 分 + 余裕)。FE には触れない *)
iATReadSweepTaskEnsure[] := If[! iATEvalSeamQ[] && TrueQ[$Notebooks],
  If[$iATReadSweepTask =!= None, Quiet @ Check[TaskRemove[$iATReadSweepTask], Null]];
  $iATReadSweepTask = Quiet @ Check[SessionSubmit[ScheduledTask[Quiet @ Check[iATReadSweep[False], Null], {20, 33}]], None]];

iATReadAskText[g_String, header_, input_] := Module[{cat = Lookup[Lookup[$SourceVaultKeyGroups, g, <||>], "Category", g], h},
  h = If[AssociationQ[header], header, <||>];
  StringJoin[
    "暗号化した「", ToString[cat], "」(鍵の組 ", g, ") を読もうとしています。この組は、いま解錠していません。\n\n",
    "読むもの: ", ToString[Lookup[h, "ClassId", "?"]], "  (", ToString[Lookup[h, "Store", "?"]], ") ",
    iATClipText[ToString[Lookup[h, "LogicalPath", ""]], 120], "\n",
    If[StringQ[input], "評価中の入力: " <> input <> "\n", ""],
    "\n「進める」と、セキュリティキーの PIN とタッチを求めます。ほどくのはこの組の鍵だけで、使えるのはこの評価の中だけです",
    " (使わない 60 秒・最長 10 分で閉じます。ほかのセルの評価や、裏の処理 (Dynamic・タスク) からは使えません)。\n",
    "「取消」なら読みません。この評価の中では、この組についてもう尋ねません。"]];

iATReadUnlockKey[g_String, v_Integer, header_, why_] := Module[{scope, e, k, d, rd, ring, versions, ok, o, now},
  scope = iATEvalScope[];
  (* 割り込みの評価・FE の無いカーネル: 尋ねず、従来どおり断る。断ったことは数えておく (2026-12-04、呼び出し側が「無い」と取り違えないため) *)
  If[scope === None,
    iATNoteRefusal[{g}, If[MatchQ[why, Failure[_String, ___]], First[why], "AtRestLocked"], header];
    Return[why]];
  iATReadSweep[True];
  e = Lookup[$iATReadUnlocks, g, None];
  If[AssociationQ[e] && e["Scope"] === scope,
    k = Lookup[e["Keys"], Key[{g, v}], None];
    If[Head[k] =!= PrivateKey,
      Return[iATFail["AtRestNotInLease", "今の読み出しの解錠に、鍵の組 " <> g <> " の版 " <> ToString[v] <> " は入っていません。",
        <|"KeyGroup" -> g, "KeyVersion" -> v|>]]];
    If[KeyExistsQ[$iATReadUnlocks, g],
      $iATReadUnlocks[g, "LastUse"] = AbsoluteTime[]; $iATReadUnlocks[g, "Reads"] = e["Reads"] + 1];
    Return[k]];
  d = Lookup[$iATReadDeclined, g, None];
  If[AssociationQ[d] && d["Scope"] === scope,
    Return[iATFail["AtRestDeclined", "この評価では、鍵の組 " <> g <> " を読まないことにしました (問い合わせで取消)。読むには、もう一度評価してください。",
      <|"KeyGroup" -> g|>]]];
  If[! iATOwnerKeyQ[], Return[why]];
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[why]];
  ring = rd["Ring"];
  versions = iATV2Versions[ring, {g}];
  If[! MemberQ[#[[2]]["Version"] & /@ versions, v], Return[why]];
  ok = iATAsk["ReadUnlock", iATReadAskText[g, header, iATInputText[]]];
  If[! ok,
    iATReadDecline[g, scope, "Owner"];
    Return[iATFail["AtRestDeclined", "読むのをやめました (問い合わせで取消)。この評価の中では、鍵の組 " <> g <> " についてもう尋ねません。",
      <|"KeyGroup" -> g|>]]];
  o = iATKeyOpen[versions, {g}, "atrest-read"];
  If[FailureQ[o], iATReadDecline[g, scope, ToString[First[o]]]; Return[o]];
  If[o["Keys"] === <||>,
    iATReadDecline[g, scope, "UnwrapFailed"];
    Return[iATFail["UnlockFailed", "鍵の組 " <> g <> " をほどけませんでした。", <|"NotOpened" -> o["NotOpened"]|>]]];
  If[AssociationQ[e], iATReadClose[g, "Replaced"]];
  now = AbsoluteTime[];
  $iATReadUnlocks[g] = <|"Keys" -> o["Keys"], "Scope" -> scope, "OpenedAt" -> now, "OpenedAtUTC" -> iATNowIso[], "LastUse" -> now,
    "LastProbeAt" -> now, "KeyName" -> o["KeyName"], "Reads" -> 0|>;
  iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "Opened", "Kind" -> "Read", "Method" -> "Key", "Key" -> o["KeyName"],
    "Machine" -> iATMachine[], "Groups" -> {g}, "Versions" -> Length[o["Keys"]], "MaxSeconds" -> $iATReadUnlockCaps["MaxSeconds"],
    "IdleSeconds" -> $iATReadUnlockCaps["IdleSeconds"], "MacKeysImported" -> Length[o["Imported"]]|>];
  iATReadSweepTaskEnsure[];
  iATSubNote["Unlocked", {g}];
  k = Lookup[o["Keys"], Key[{g, v}], None];
  If[Head[k] =!= PrivateKey,
    Return[iATFail["AtRestNotInLease", "今の読み出しの解錠に、鍵の組 " <> g <> " の版 " <> ToString[v] <> " は入っていません。",
      <|"KeyGroup" -> g, "KeyVersion" -> v|>]]];
  $iATReadUnlocks[g, "Reads"] = 1;
  k];

(* ---- 尋ねられる評価かどうかと、評価の中の区切り (2026-12-04) ---- *)
SourceVaultAtRestCanAskQ[] := TrueQ[iATAskableQ[]];
SourceVaultAtRestCanAskQ[___] := iATFail["BadArguments", "SourceVaultAtRestCanAskQ[] に引数は要りません。"];

SetAttributes[SourceVaultAtRestWithReadScope, HoldFirst];
Options[SourceVaultAtRestWithReadScope] = {"Input" -> None};
SourceVaultAtRestWithReadScope[expr_, OptionsPattern[]] := Module[
  {id = ++$iATSubScopeSeq, in = OptionValue["Input"], log = <|"Unlocked" -> {}, "Declined" -> {}|>, value},
  in = If[StringQ[in] && StringTrim[in] =!= "", iATClipText[StringReplace[in, ("\r\n" | "\r" | "\n") -> " "], 240], None];
  WithCleanup[
    Block[{$iATSubScope = <|"Id" -> id, "Input" -> in|>, $iATSubLog = log},
      WithCleanup[value = expr, log = $iATSubLog]],
    (* 出るとき (中断・Throw でも通る): 中で開いた解錠を閉じ、取消の覚えを外す。外側にも区切りがあれば、そこへ伝える *)
    Scan[If[iATSubOf[Lookup[$iATReadUnlocks, #, None]] === id, iATReadClose[#, "EvaluationEnded"]] &, Keys[$iATReadUnlocks]];
    $iATReadDeclined = Select[$iATReadDeclined, iATSubOf[#] =!= id &];
    If[AssociationQ[log], iATSubNote["Unlocked", Lookup[log, "Unlocked", {}]]; iATSubNote["Declined", Lookup[log, "Declined", {}]]]];
  <|"Value" -> value, "Unlocked" -> Lookup[log, "Unlocked", {}], "Declined" -> Lookup[log, "Declined", {}]|>];
SourceVaultAtRestWithReadScope[___] := iATFail["BadArguments", "SourceVaultAtRestWithReadScope[expr] か、\"Input\" -> 文字列 を足して渡してください。"];

(* ------------------------------------------------------------
   交代: 段 1 の鍵の組を PRF で守る新しい版にする
   ------------------------------------------------------------ *)
Options[SourceVaultRotateClassKeyPRF] = {"Groups" -> Automatic, "AllowSingleKey" -> False};
SourceVaultRotateClassKeyPRF[OptionsPattern[]] := Module[
  {rd, ring, groups, bad, missing, recRec, recPub, owners, gen = <||>, lines, nonce, prfs = <||>, ends = {}, created = {}, newRing, res, cleanup,
   inRing, newGroups = {}},
  cleanup[] := Scan[Quiet @ NBAccess`NBDeleteCredentialKey[#] &, created];
  res = Catch[
    If[! iATInteractiveQ[], Throw[iATFail["NoFrontEnd", "鍵の交代は FE のノートブックで評価してください (セキュリティキーに触れます)。"], "atRot"]];
    If[! iATOwnerKeyQ[], Throw[iATFail["OwnerKeyModuleAbsent", "SourceVault_ownerkey.wl が読み込まれていません。"], "atRot"]];
    rd = iATReadKeyring[]; If[FailureQ[rd], Throw[rd, "atRot"]];
    If[rd["Status"] =!= "OK", Throw[iATFail["KeyringUnverified", "鍵の台帳を検証できません。SourceVaultAtRestStatus[] で確かめてください。"], "atRot"]];
    ring = rd["Ring"]; recRec = ring["Recovery"];
    If[! AssociationQ[recRec] || ! StringQ[Lookup[recRec, "DrillPassedAt", Null]],
      Throw[iATFail["RecoveryNotDrilled", "紙の回復キーと訓練 (SourceVaultRecoveryDrill[]) が先に要ります。"], "atRot"]];
    (* 2026-12-04: 既定は、台帳にある段 1 の組の全部。生まれたときから PRF で守る組 (PRFOnly) は、名前を挙げたときにここで作る
       (台帳に無ければ版 1 から SVEF v2。共通鍵の版を経ない) *)
    inRing[g_] := AssociationQ[Lookup[Lookup[ring, "KeyGroups", <||>], g, None]];
    groups = Replace[OptionValue["Groups"], Automatic :> Select[Keys[$SourceVaultKeyGroups], $SourceVaultKeyGroups[#]["Tier"] === 1 && inRing[#] &]];
    If[StringQ[groups], groups = {groups}];
    If[! ListQ[groups] || groups === {} || ! AllTrue[groups, StringQ],
      Throw[iATFail["KeyGroupMissing", "交代させる鍵の組がありません (\"Groups\" に組の名前の一覧を渡してください)。"], "atRot"]];
    groups = DeleteDuplicates[groups];
    bad = Select[groups, ! (KeyExistsQ[$SourceVaultKeyGroups, #] && (inRing[#] || iATPRFOnlyQ[#])) &];
    If[bad =!= {},
      Throw[iATFail["KeyGroupMissing", "台帳に無い鍵の組があります: " <> StringRiffle[bad, ", "]], "atRot"]];
    newGroups = Select[groups, ! inRing[#] &];
    missing = Select[groups, inRing[#] && ! AllTrue[iATEntryKeySets[ring["KeyGroups", #]], iATKeySetPresentQ] &];
    If[missing =!= {},
      Throw[iATFail["KeyMissing", "今の版か退役した版の鍵が、この機に無いか指紋が違う組があります: " <> StringRiffle[missing, ", "] <>
        "。古い版の暗号文を読むのに要るので、交代の前に SourceVaultRecoverKeys[] で戻してください。"], "atRot"]];
    owners = SourceVault`OwnerKeyPrivate`iSVOKActiveKeys[];
    If[MatchQ[owners, _Failure], Throw[owners, "atRot"]];
    If[owners === {}, Throw[iATFail["OwnerKeyNoKeys", "所有者の鍵が登録されていません (SourceVaultOwnerKeyEnroll)。"], "atRot"]];
    If[Length[owners] < 2 && ! TrueQ[OptionValue["AllowSingleKey"]],
      Throw[iATFail["OwnerKeySingle", "使用中の所有者の鍵が 1 本だけです。鍵を失くしても読めなくならないよう、2 本を登録してから交代させてください (1 本で進めるなら \"AllowSingleKey\" -> True。紙の回復キーは別に効きます)。"], "atRot"]];
    recPub = BinaryDeserialize[BaseDecode[recRec["PublicKeyB64"]]];
    (* 1. 組ごとに新しい版の鍵を作る。MAC 鍵は鍵ストア (H0)、組の鍵対と秘密 S は台帳に書くまでメモリだけ *)
    Scan[Function[g, Module[{e = Lookup[Lookup[ring, "KeyGroups", <||>], g, None], v, nv, macRef, kp, pubB},
        nv = If[AssociationQ[e],
          v = iATEntryVersion[e]; Max[Append[Lookup[Lookup[e, "Retired", {}], "KeyVersion", {}], v]] + 1,
          1];   (* 新しく作る組 *)
        macRef = iATKeyRefs[g, nv]["Mac"];
        NBAccess`NBGenerateMacKeyRef[macRef, <|"Owner" -> "SourceVault", "KeyGroup" -> g, "Tier" -> 1, "KeyVersion" -> nv,
          "Purpose" -> "at-rest mac " <> g|>, "CreateOnly" -> True];
        If[! NBAccess`NBKeyMaterialExistsQ[macRef], Throw[iATFail["KeyCreateFailed", "新しい版の MAC 鍵を鍵ストアに書けませんでした。"], "atRot"]];
        AppendTo[created, macRef];
        kp = GenerateAsymmetricKeyPair[Method -> <|"Type" -> "RSA", "KeySize" -> 3072|>];
        pubB = BinarySerialize[kp["PublicKey"]];
        gen[g] = <|"Version" -> nv, "MacRef" -> macRef, "Private" -> kp["PrivateKey"], "PublicBytes" -> pubB,
          "Fp" -> iATBytesFp[pubB], "Secret" -> iATRandom32[]|>]], groups];
    lines = iATEndorseLine[#, gen[#]["Version"], gen[#]["Fp"]] & /@ Sort[groups];
    nonce = iATNonce[];
    (* 2. 所有者の鍵ごとに 1 回ずつ、タッチ + PIN で PRF を取り出し、同じタッチで新しい公開鍵に署名する *)
    Do[Module[{k = owners[[i]], payload, r},
        If[! iATAsk["RotateKey", "鍵の組 (" <> StringRiffle[groups, "・"] <> ") の新しい版を、所有者の鍵 \"" <> k["Name"] <> "\" に結び付けます (" <>
            ToString[i] <> " / " <> ToString[Length[owners]] <> ")。\n\n\"" <> k["Name"] <> "\" だけを挿してから「進める」を押し、PIN を入れてキーに触れてください。"],
          Throw[iATFail["OwnerCancelled", "交代を取り消しました。台帳は変えていません。"], "atRot"]];
        payload = $iATProofPrefix <> StringRiffle[Join[{"atrest-groupkeys", iATMachine[], nonce, k["Name"]}, lines], "\n"];
        r = SourceVault`OwnerKeyPrivate`iSVOKUnlockPrf[payload, iATPrfSalt[], {k["Fingerprint"]}];
        If[MatchQ[r, _Failure], Throw[r, "atRot"]];
        If[r["Fingerprint"] =!= k["Fingerprint"], Throw[iATFail["OwnerKeyMismatch", "別の鍵が答えました。案内の鍵だけを挿してやり直してください。"], "atRot"]];
        prfs[k["Fingerprint"]] = <|"PRF" -> r["PRF"], "Name" -> k["Name"]|>;
        AppendTo[ends, <|"Payload" -> payload, "Signature" -> r["Signature"], "KeyName" -> k["Name"],
          "SignerFingerprint" -> r["Fingerprint"], "SignedAtUTC" -> iATNowIso[]|>]],
      {i, Length[owners]}];
    (* 3. 受取人ごとに S を包み、台帳を書く (全部の組を 1 回で) *)
    newRing = ring;
    If[! AssociationQ[Lookup[newRing, "KeyGroups", None]], newRing["KeyGroups"] = <||>];
    Scan[Function[g, Module[{e = Lookup[Lookup[ring, "KeyGroups", <||>], g, None], x = gen[g], sk, seal, prfRec, macW, recW},
        sk = iATSecretKeys[x["Secret"]];
        seal = iATWrapSym[sk["PrivEnc"], sk["PrivMac"], BinarySerialize[x["Private"]]];
        prfRec = Association[KeyValueMap[Function[{fp, pr}, With[{k = iATKek[pr["PRF"], g, x["Version"]]},
            fp -> Join[iATWrapSym[k["Enc"], k["Mac"], x["Secret"]], <|"KeyName" -> pr["Name"], "WrappedAt" -> iATNowIso[]|>]]], prfs]];
        macW = NBAccess`NBWrapKeyRefsForPublicKey[{x["MacRef"]}, recPub];
        If[! AssociationQ[macW] || ! KeyExistsQ[macW, x["MacRef"]], Throw[iATFail["RecoveryWrapFailed", "新しい MAC 鍵を紙の回復の公開鍵で包めませんでした。"], "atRot"]];
        recW = <|"KeyId" -> recRec["KeyId"], "MacWrappedB64" -> BaseEncode[BinarySerialize[macW[x["MacRef"]]["Ciphertext"]]],
          "SecretWrappedB64" -> BaseEncode[BinarySerialize[Encrypt[recPub, x["Secret"], Method -> <|"Padding" -> "OAEP"|>]]],
          "WrappedAt" -> iATNowIso[]|>;
        newRing["KeyGroups", g] = <|"Tier" -> If[AssociationQ[e], Lookup[e, "Tier", 1], $SourceVaultKeyGroups[g]["Tier"]],
          "Scheme" -> "svef2", "KeyVersion" -> x["Version"],
          "MacKeyRef" -> x["MacRef"], "MacFingerprint" -> iATFp[x["MacRef"]],
          "MacKeyWrappedB64" -> BaseEncode[BinarySerialize[NBAccess`NBExportWrappedKeys[{x["MacRef"]}, iATSym[sk["MacKeyWrap"]]]]],
          "GroupPublicKeyB64" -> BaseEncode[x["PublicBytes"]], "GroupKeyFingerprint" -> x["Fp"],
          "GroupPrivateKeyCtB64" -> seal["WrappedB64"], "GroupPrivateKeyMac" -> seal["Mac"],
          "Endorsements" -> ends, "Recipients" -> <|"PRF" -> prfRec, "Recovery" -> recW|>,
          "CreatedAt" -> iATNowIso[], "CreatedOn" -> iATMachine[],
          "Retired" -> If[AssociationQ[e], Append[Lookup[e, "Retired", {}], iATRetireRecord[e]], {}],
          (* 訓練に合格するまで、新しい版では書かない *)
          "DrillVerifiedVersion" -> If[AssociationQ[e], Lookup[e, "DrillVerifiedVersion", 0], 0]|>]], groups];
    newRing = iATWriteKeyring[newRing];
    If[FailureQ[newRing], Throw[newRing, "atRot"]];
    <|"Status" -> "Rotated", "Versions" -> Association[# -> gen[#]["Version"] & /@ groups], "Created" -> newGroups,
      "Recipients" -> Values[prfs[[All, "Name"]]], "KeyringGeneration" -> newRing["Generation"],
      "Next" -> "SourceVaultRecoveryDrill[] で紙の回復キーを確かめると、新しい書き込みが新しい版になります。続けて SourceVaultAtRestReencryptStore[] (試し → \"DryRun\" -> False) で古い版の暗号文を書き直します。"|>,
    "atRot"];
  ClearAll[gen, prfs];
  If[MatchQ[res, _Failure], cleanup[]];
  res];
SourceVaultRotateClassKeyPRF[___] := iATFail["BadArguments", "SourceVaultRotateClassKeyPRF[] か、\"Groups\" などのオプションを渡してください。"];

(* ------------------------------------------------------------
   受取人を足す: 後から登録した所有者の鍵 (2026-12-18、所有者の依頼: 人の多い出先では PIN を打たずに、指紋の YubiKey C Bio で解錠する)
   SourceVaultRotateClassKeyPRF は新しい版を作るだけなので、後から登録した鍵は、今ある暗号文 (今の版と退役した版。
   ノートブックのセルと索引の断片を含む) を読めない。ここでは既存の版 (SVEF v2) の秘密 S を、既に受取人の鍵で 1 回ほどき、
   新しい鍵の PRF から導いた KEK で包んで受取人に足す。組の鍵・公開鍵・裏付けの署名・暗号文は変えない (書き直しは要らない)。
   - 足す鍵は、この機が確かめた登録簿で使用中の鍵だけ (登録簿に足すときに、登録済みの鍵の PIN つきの承認が要る)
   - S をほどくのは、既に受取人の鍵 (タッチ + PIN)。紙の回復キーからは足さない
   - 足した包みは、その場で新しい鍵の PRF の値でほどき直して S と一致することを確かめ、ほどいた S で組の秘密鍵が開くことも確かめてから台帳に書く
   - 台帳を書き換えられる者が偽の包みを足しても、S を知らなければ MAC で落ちる (読めないだけ)。S と PRF の値はファイルにも戻り値にも出さない
   ------------------------------------------------------------ *)
iATPrfRecipients[ks_Association] := Lookup[Lookup[Lookup[ks, "Record", <||>], "Recipients", <||>], "PRF", <||>];
(* 台帳の組の項目 e の版 v (今の版か、退役した SVEF v2 の版) の PRF の受取人に、fp → wrec を足した項目。見つからなければ $Failed。
   既にある鍵は代入で置き換え、台帳の項目の並びを変えない (Append は既にある鍵を末尾へ動かす) *)
iATWithPrfRecipient[x_Association, fp_String, wrec_Association] := Module[{y = x, rec = Lookup[x, "Recipients", None], prf},
  prf = If[AssociationQ[rec], Lookup[rec, "PRF", None], None];
  If[! AssociationQ[prf], Return[$Failed]];
  prf[fp] = wrec; rec["PRF"] = prf; y["Recipients"] = rec;
  y];
iATAddPrfRecipient[e_Association, v_Integer, fp_String, wrec_Association] := Module[{ret, i, r, e2 = e},
  If[iATEntryVersion[e] === v && Lookup[e, "Scheme", "svef1"] === "svef2", Return[iATWithPrfRecipient[e, fp, wrec]]];
  ret = Lookup[e, "Retired", {}];
  i = FirstPosition[ret, x_ /; AssociationQ[x] && Lookup[x, "KeyVersion", 0] === v && Lookup[x, "Scheme", "svef1"] === "svef2", None, {1}, Heads -> False];
  If[i === None, Return[$Failed]];
  r = iATWithPrfRecipient[ret[[First[i]]], fp, wrec];
  If[! AssociationQ[r], Return[$Failed]];
  ret[[First[i]]] = r; e2["Retired"] = ret;
  e2];
iATAddPrfRecipient[___] := $Failed;

Options[SourceVaultAtRestAddOwnerKey] = {"Groups" -> Automatic};
SourceVaultAtRestAddOwnerKey[name_String, OptionsPattern[]] := Module[
  {rd, ring, owners, target, fpT, all, groups, versions, todo, have, haveNames, nonce, r1, r2, secrets = <||>, notOpened = {},
   newRing, added = {}, res, lines},
  res = Catch[
    If[! iATInteractiveQ[], Throw[iATFail["NoFrontEnd", "受取人を足すのは FE のノートブックで評価してください (セキュリティキーに触れます)。"], "atAdd"]];
    If[! iATOwnerKeyQ[], Throw[iATFail["OwnerKeyModuleAbsent", "SourceVault_ownerkey.wl が読み込まれていません。"], "atAdd"]];
    owners = SourceVault`OwnerKeyPrivate`iSVOKActiveKeys[];
    If[MatchQ[owners, _Failure], Throw[owners, "atAdd"]];
    target = SelectFirst[owners, Lookup[#, "Name", None] === name &, None];
    If[target === None,
      Throw[iATFail["OwnerKeyNotFound", "使用中の所有者の鍵に \"" <> name <> "\" がありません。先に SourceVaultOwnerKeyEnroll[\"" <> name <> "\"] で登録簿に足してください。",
        <|"Name" -> name|>], "atAdd"]];
    fpT = target["Fingerprint"];
    rd = iATReadKeyring[]; If[FailureQ[rd], Throw[rd, "atAdd"]];
    If[rd["Status"] =!= "OK", Throw[iATFail["KeyringUnverified", "鍵の台帳を検証できません。SourceVaultAtRestStatus[] で確かめてください。"], "atAdd"]];
    ring = rd["Ring"];
    all = Select[Keys[Lookup[ring, "KeyGroups", <||>]], AnyTrue[iATEntryKeySets[ring["KeyGroups", #]], Function[ks, ks["Scheme"] === "svef2"]] &];
    If[all === {}, Throw[iATFail["NoPRFGroups", "セキュリティキーで守る鍵の組がまだありません (SourceVaultRotateClassKeyPRF で交代させます)。"], "atAdd"]];
    groups = Replace[OptionValue["Groups"], Automatic -> all];
    If[StringQ[groups], groups = {groups}];
    If[! ListQ[groups] || groups === {} || ! SubsetQ[all, groups],
      Throw[iATFail["BadGroups", "受取人を足せる鍵の組は " <> StringRiffle[all, ", "] <> " です。"], "atAdd"]];
    groups = DeleteDuplicates[groups];
    versions = iATV2Versions[ring, groups];
    todo = Select[versions, ! KeyExistsQ[iATPrfRecipients[#[[2]]], fpT] &];
    If[todo === {},
      Throw[<|"Status" -> "AlreadyRecipient", "KeyName" -> name, "Groups" -> groups, "Versions" -> Length[versions]|>, "atAdd"]];
    (* ほどく側: 足す鍵以外の使用中の鍵で、足す版のどれかの受取人になっているもの *)
    have = Select[owners, Function[k, k["Fingerprint"] =!= fpT && AnyTrue[todo, KeyExistsQ[iATPrfRecipients[#[[2]]], k["Fingerprint"]] &]]];
    If[have === {},
      Throw[iATFail["NoRecipientKey", "足す版をほどける所有者の鍵 (今の受取人) が、使用中の鍵にありません。紙の回復キーからは足しません。"], "atAdd"]];
    haveNames = StringRiffle[Lookup[have, "Name"], "・"];
    nonce = iATNonce[];
    lines = Sort[iATEndorseLine[#[[1]], #[[2]]["Version"], #[[2]]["Record"]["GroupKeyFingerprint"]] & /@ todo];
    (* 1. 既に受取人の鍵で、足す版の秘密 S をほどく (タッチ + PIN) *)
    If[! iATAsk["AddOwnerKeyOpen", "鍵の組 (" <> StringRiffle[Union[First /@ todo], "・"] <> ") の版 " <> ToString[Length[todo]] <>
        " 個に、所有者の鍵 \"" <> name <> "\" を受取人として足します。暗号文と組の鍵は変えません (書き直しは要りません)。\n\n" <>
        "1 回目: 今の受取人の鍵 (" <> haveNames <> " のどれか) で、版の秘密をほどきます。「進める」を押し、そのキーに PIN を入れてタッチしてください。\n" <>
        "2 回目: \"" <> name <> "\" で、足す包みを作ります。"],
      Throw[iATFail["OwnerCancelled", "受取人の追加を取り消しました。台帳は変えていません。"], "atAdd"]];
    r1 = SourceVault`OwnerKeyPrivate`iSVOKUnlockPrf[
      $iATProofPrefix <> StringRiffle[Join[{"atrest-addrecipient-open", iATMachine[], nonce, name}, lines], "\n"], iATPrfSalt[], Lookup[have, "Fingerprint"]];
    If[MatchQ[r1, _Failure], Throw[r1, "atAdd"]];
    If[r1["Fingerprint"] === fpT, Throw[iATFail["OwnerKeyMismatch", "足す鍵自身が答えました。今の受取人の鍵 (" <> haveNames <> ") でやり直してください。"], "atAdd"]];
    Scan[Function[gk, Module[{w = Lookup[iATPrfRecipients[gk[[2]]], r1["Fingerprint"], None], s},
        s = If[AssociationQ[w], With[{k = iATKek[r1["PRF"], gk[[1]], gk[[2]]["Version"]]}, iATUnwrapSym[w, k["Enc"], k["Mac"]]], $Failed];
        If[ByteArrayQ[s] && Length[s] === 32 && Head[iATOpenGroupPrivate[gk[[2]]["Record"], s]] === PrivateKey,
          secrets[{gk[[1]], gk[[2]]["Version"]}] = s,
          AppendTo[notOpened, <|"KeyGroup" -> gk[[1]], "KeyVersion" -> gk[[2]]["Version"],
            "Reason" -> If[AssociationQ[w], "UnwrapFailed", "OpenerNotARecipient"]|>]]]], todo];
    If[secrets === <||>,
      Throw[iATFail["UnlockFailed", "\"" <> r1["KeyName"] <> "\" では、足す版をどれもほどけませんでした。", <|"NotOpened" -> notOpened|>], "atAdd"]];
    (* 2. 足す鍵の PRF (タッチ + 本人確認。Bio は指紋) *)
    If[! iATAsk["AddOwnerKeyNew", "\"" <> r1["KeyName"] <> "\" で版 " <> ToString[Length[secrets]] <> " 個の秘密をほどきました。\n\n" <>
        "次に、\"" <> name <> "\" を挿してから「進める」を押し、そのキーで本人確認をしてタッチしてください (YubiKey Bio は指紋、ほかのキーは PIN)。"],
      Throw[iATFail["OwnerCancelled", "受取人の追加を取り消しました。台帳は変えていません。"], "atAdd"]];
    r2 = SourceVault`OwnerKeyPrivate`iSVOKUnlockPrf[
      $iATProofPrefix <> StringRiffle[Join[{"atrest-addrecipient-add", iATMachine[], nonce, name}, lines], "\n"], iATPrfSalt[], {fpT}];
    If[MatchQ[r2, _Failure], Throw[r2, "atAdd"]];
    If[r2["Fingerprint"] =!= fpT, Throw[iATFail["OwnerKeyMismatch", "別の鍵が答えました。\"" <> name <> "\" を挿してやり直してください。"], "atAdd"]];
    (* 3. 包み、ほどき直して確かめ、台帳に足す (全部の版を 1 回で書く) *)
    newRing = ring;
    KeyValueMap[Function[{gv, s}, Module[{g = gv[[1]], v = gv[[2]], k, w, back, e2},
        k = iATKek[r2["PRF"], g, v];
        w = iATWrapSym[k["Enc"], k["Mac"], s];
        back = iATUnwrapSym[w, k["Enc"], k["Mac"]];
        If[! ByteArrayQ[back] || back =!= s,
          Throw[iATFail["WrapVerifyFailed", "足す包みをほどき直して確かめられませんでした。台帳は変えていません。", <|"KeyGroup" -> g, "KeyVersion" -> v|>], "atAdd"]];
        e2 = iATAddPrfRecipient[newRing["KeyGroups", g], v, fpT,
          Join[w, <|"KeyName" -> name, "WrappedAt" -> iATNowIso[], "AddedBy" -> r1["KeyName"]|>]];
        If[! AssociationQ[e2],
          Throw[iATFail["KeyringEntryMissing", "台帳に足す版が見つかりませんでした。台帳は変えていません。", <|"KeyGroup" -> g, "KeyVersion" -> v|>], "atAdd"]];
        newRing["KeyGroups", g] = e2;
        AppendTo[added, <|"KeyGroup" -> g, "KeyVersion" -> v|>]]], secrets];
    newRing = iATWriteKeyring[newRing];
    If[FailureQ[newRing], Throw[newRing, "atAdd"]];
    iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "RecipientAdded", "Key" -> name, "OpenedBy" -> r1["KeyName"],
      "Machine" -> iATMachine[], "Groups" -> Union[Lookup[added, "KeyGroup"]], "Versions" -> Length[added], "NotAdded" -> Length[notOpened]|>];
    <|"Status" -> "Added", "KeyName" -> name, "Added" -> added, "NotAdded" -> notOpened, "OpenedWith" -> r1["KeyName"],
      "KeyringGeneration" -> newRing["Generation"],
      "Next" -> If[notOpened === {}, "\"" <> name <> "\" だけで SourceVaultAtRestUnlock[] を試してください。",
        "足せなかった版があります (NotAdded)。その版の受取人の鍵で、もう一度 SourceVaultAtRestAddOwnerKey[\"" <> name <> "\"] を行ってください。"]|>,
    "atAdd"];
  r1 = r2 = Null; secrets = <||>;
  res];
SourceVaultAtRestAddOwnerKey[___] := iATFail["BadArguments", "SourceVaultAtRestAddOwnerKey[\"bio\"] のように、足す所有者の鍵の名前を渡してください。"];

(* ------------------------------------------------------------
   SVEF v1
   ------------------------------------------------------------ *)
$iATMagic = ByteArray[{83, 86, 69, 70, 1, 0}];   (* "SVEF" 01 00 *)

iATMediaType[path_String] := Switch[ToLowerCase[FileExtension[path]],
  "json", "application/json", "wxf", "application/vnd.wolfram.wxf", "png", "image/png", "pdf", "application/pdf",
  "jsonl", "application/jsonl", "blob", "application/octet-stream", _, "application/octet-stream"];

iATEncodeSVEF[plain_ByteArray, header0_Association, encRef_String, macRef_String] := Module[{enc, ct, header, hb, pre, macIn, mac},
  enc = iATKeyRetry[NBAccess`NBEncryptWithKeyRef[encRef, plain] &];
  If[! AssociationQ[enc] || ! StringQ[enc["CiphertextB64"]], Return[iATFail["SVEFEncryptFailed", "暗号化に失敗しました (鍵がありません)。"]]];
  ct = BaseDecode[enc["CiphertextB64"]];
  header = Join[header0, <|"SVEF" -> 1, "EncKeyRef" -> encRef, "MacKeyRef" -> macRef,
    "KeyFingerprint" -> iATFp[encRef],
    "PlaintextLength" -> Length[plain], "CiphertextLength" -> Length[ct], "CreatedAtUTC" -> iATNowIso[]|>];
  hb = iATCJson[header];
  pre = Join[$iATMagic, iATU32[Length[hb]]];
  macIn = Join[pre, hb, iATU32[Length[ct]], iATSha256[ct]];
  mac = iATMacHex[macRef, macIn];
  If[! StringQ[mac], Return[iATFail["SVEFMacFailed", "MAC を計算できませんでした (鍵がありません)。"]]];
  Join[pre, hb, iATU32[Length[ct]], ct, iATHexToBytes[mac]]];

(* SVEF v2 (2026-11-27): ファイルごとの鍵 DEK で AES-256-CBC、DEK は組の公開鍵で OAEP。MAC は v1 と同じ形で H0 の MAC 鍵。
   書き手は公開鍵と MAC 鍵だけで書ける。戻り値 <|Bytes, DEK|> (DEK は書いた直後の照合だけに使い、すぐ捨てる) *)
iATEncodeSVEF2[plain_ByteArray, header0_Association, group_String, rec_Association] := Module[
  {pub = iATGroupPub[rec], dek, ct, wdek, header, hb, pre, macIn, mac, macRef = rec["MacKeyRef"]},
  If[pub === $Failed, Return[iATFail["SVEFBadGroupKey", "台帳の組の公開鍵を読めません (指紋が合いません)。"]]];
  dek = iATRandom32[];
  ct = BinarySerialize[Encrypt[iATSym[dek], plain]];
  wdek = Quiet @ Check[BinarySerialize[Encrypt[pub, dek, Method -> <|"Padding" -> "OAEP"|>]], $Failed];
  If[! ByteArrayQ[wdek], Return[iATFail["SVEFEncryptFailed", "ファイルの鍵を組の公開鍵で包めませんでした。"]]];
  header = Join[header0, <|"SVEF" -> 2, "KeyGroup" -> group, "KeyVersion" -> iATEntryVersion[rec], "MacKeyRef" -> macRef,
    "GroupKeyFingerprint" -> rec["GroupKeyFingerprint"], "WrappedDEKB64" -> BaseEncode[wdek],
    "PlaintextLength" -> Length[plain], "CiphertextLength" -> Length[ct], "CreatedAtUTC" -> iATNowIso[]|>];
  hb = iATCJson[header];
  pre = Join[$iATMagic2, iATU32[Length[hb]]];
  macIn = Join[pre, hb, iATU32[Length[ct]], iATSha256[ct]];
  mac = iATMacHex[macRef, macIn];
  If[! StringQ[mac], Return[iATFail["SVEFMacFailed", "MAC を計算できませんでした (鍵がありません)。"]]];
  <|"Bytes" -> Join[pre, hb, iATU32[Length[ct]], ct, iATHexToBytes[mac]], "DEK" -> dek|>];

(* bytes → <|Header, Bytes|> または Failure。expectedLogical が文字列なら LogicalPath と照合する。 *)
(* decrypt -> False は MAC と論理パスの検証だけ (上書きの前の確認用、復号しない) *)
(* 2026-11-27: SVEF v2 も読む。v2 の復号は解錠の期間の組の秘密鍵を使う (dek0 を渡せば、書いた直後の照合としてそれを使う) *)
(* dek0: None = 解錠の期間 / 読むときの問い合わせ、ByteArray = ファイルの鍵 (書いた直後の照合)、PrivateKey = 組の秘密鍵 (まとめて復号) *)
iATDecodeSVEF[bytes_ByteArray, expectedLogical_, decrypt_ : True, dek0_ : None] := Module[{n = Length[bytes], hlen, hb, header, clen, ctStart, ct, mac, macIn, group, refs, plain, ver, v2, pk, dek},
  If[n < 46 || ! MemberQ[{$iATMagic, $iATMagic2}, bytes[[1 ;; 6]]], Return[iATFail["SVEFBadFormat", "SVEF の形式ではありません。"]]];
  v2 = bytes[[1 ;; 6]] === $iATMagic2;
  hlen = iATReadU32[bytes, 7];
  If[10 + hlen + 4 + 32 > n, Return[iATFail["SVEFTruncated", "SVEF のファイルが途中で切れています。"]]];
  hb = bytes[[11 ;; 10 + hlen]];
  header = Quiet @ Check[ImportByteArray[hb, "RawJSON"], $Failed];
  If[! AssociationQ[header], Return[iATFail["SVEFBadHeader", "SVEF の見出しを読めません。"]]];
  clen = iATReadU32[bytes, 11 + hlen];
  ctStart = 15 + hlen;
  If[ctStart + clen - 1 + 32 =!= n, Return[iATFail["SVEFTruncated", "SVEF のファイルの長さが合いません。"]]];
  ct = bytes[[ctStart ;; ctStart + clen - 1]];
  mac = bytes[[n - 31 ;; n]];
  (* 鍵の名前は見出しの値をそのまま信じず、分類表の鍵の組から導いた名前と一致することを確かめる *)
  group = Lookup[header, "KeyGroup", Null];
  If[! StringQ[group] || ! KeyExistsQ[$SourceVaultKeyGroups, group], Return[iATFail["SVEFUnknownKeyGroup", "SVEF の鍵の組が表にありません。"]]];
  If[v2,
    (* v2: 版は見出しの整数。MAC 鍵の名前は鍵の組と版から導いた形と完全に一致しなければならない *)
    ver = Lookup[header, "KeyVersion", Null];
    If[! IntegerQ[ver] || ver < 1 || Lookup[header, "SVEF", 0] =!= 2, Return[iATFail["SVEFKeyRefMismatch", "SVEF v2 の見出しの版が読めません。"]]];
    ver = {ver};
    refs = iATKeyRefs[group, First[ver]];
    If[header["MacKeyRef"] =!= refs["Mac"] || ! StringQ[Lookup[header, "WrappedDEKB64", Null]],
      Return[iATFail["SVEFKeyRefMismatch", "SVEF の鍵の名前が鍵の組と一致しません。"]]],
    (* 版は見出しの鍵の名前から読むが、名前は鍵の組と版から導いた形と完全に一致しなければならない (別の組の鍵は使わない) *)
    ver = StringCases[ToString[Lookup[header, "EncKeyRef", ""]],
      StartOfString ~~ "SourceVault:dek:v" ~~ d : DigitCharacter .. ~~ ":" ~~ group ~~ ":enc" ~~ EndOfString :> FromDigits[d]];
    If[ver === {}, Return[iATFail["SVEFKeyRefMismatch", "SVEF の鍵の名前が鍵の組と一致しません。"]]];
    refs = iATKeyRefs[group, First[ver]];
    If[header["EncKeyRef"] =!= refs["Enc"] || header["MacKeyRef"] =!= refs["Mac"], Return[iATFail["SVEFKeyRefMismatch", "SVEF の鍵の名前が鍵の組と一致しません。"]]]];
  If[iATKeyRetry[If[NBAccess`NBKeyMaterialExistsQ[refs["Mac"]], True, $Failed] &] =!= True,
    Return[iATFail["KeyUnavailable", "この機に鍵の組 " <> group <> " (版 " <> ToString[First[ver]] <> ") の鍵がありません。SourceVaultRecoverKeys[] で戻すか、鍵のある機で読んでください。"]]];
  macIn = Join[bytes[[1 ;; 10]], hb, iATU32[clen], iATSha256[ct]];
  (* 鍵が読み出せないとき (一時的な失敗) は KeyUnavailable、読めて合わないときだけ MacMismatch *)
  With[{calc = iATMacHex[refs["Mac"], macIn]},
    If[! StringQ[calc],
      Return[iATFail["KeyUnavailable", "鍵の組 " <> group <> " の MAC 鍵を読み出せませんでした (一時的な失敗のおそれ)。少し待ってからやり直してください。"]]];
    If[! SourceVault`SourceVaultConstantTimeEqualQ[calc, iATBytesToHex[mac]], Return[iATFail["SVEFMacMismatch", "SVEF の MAC が合いません (改ざんか破損、または別の鍵)。"]]]];
  If[StringQ[expectedLogical] && ToLowerCase[Lookup[header, "LogicalPath", ""]] =!= ToLowerCase[expectedLogical],
    Return[iATFail["SVEFPathMismatch", "SVEF の論理パスが置き場所と一致しません (ファイルの入れ替え)。"]]];
  If[! TrueQ[decrypt], Return[<|"Header" -> header, "KeyVersion" -> First[ver], "Scheme" -> If[v2, "svef2", "svef1"]|>]];
  If[v2,
    (* 2026-12-04: dek0 に組の秘密鍵 (PrivateKey) を渡せば、解錠の期間を見ずにそれでほどく (まとめて復号する入口が、1 回のタッチで得た鍵を渡す) *)
    pk = Which[ByteArrayQ[dek0], None, Head[dek0] === PrivateKey, dek0, True, iATLeaseKey[group, First[ver], header]];
    If[FailureQ[pk], Return[pk]];
    dek = If[ByteArrayQ[dek0], dek0,
      Quiet @ Check[Decrypt[pk, BinaryDeserialize[BaseDecode[header["WrappedDEKB64"]]]], $Failed]];
    If[! ByteArrayQ[dek] || Length[dek] =!= 32, Return[iATFail["SVEFDecryptFailed", "ファイルの鍵をほどけませんでした (組の鍵が違う)。"]]];
    plain = Quiet @ Check[Decrypt[iATSym[dek], BinaryDeserialize[ct]], $Failed],
    plain = iATKeyRetry[NBAccess`NBDecryptWithKeyRef[refs["Enc"], BaseEncode[ct]] &]];
  If[Head[plain] =!= ByteArray || Length[plain] =!= Lookup[header, "PlaintextLength", -1],
    Return[iATFail["SVEFDecryptFailed", "SVEF を復号できませんでした。"]]];
  <|"Header" -> header, "Bytes" -> plain, "KeyVersion" -> First[ver], "Scheme" -> If[v2, "svef2", "svef1"]|>];

(* ------------------------------------------------------------
   保護した読み書き
   ------------------------------------------------------------ *)
iATSve[path_String] := path <> ".sve";
If[! IntegerQ[$iATLegacyReads], $iATLegacyReads = 0];

iATPlainNewerQ[path_String] := FileExistsQ[path] && FileExistsQ[iATSve[path]] &&
  TrueQ[Quiet @ Check[AbsoluteTime[FileDate[path, "Modification"]] > AbsoluteTime[FileDate[iATSve[path], "Modification"]], False]];

(* 上書きされるファイル (course の WXF など) を守る規則 (2026-11-14):
   - 既にある暗号文が検証できない (鍵が無い・改ざん・別の鍵) なら上書きしない (ExistingUnverifiable)。
     読めなかった内容を「空」とみなして書き戻す事故を防ぐ。
   - 平文の方が新しい (SplitBrain) なら書かない。どちらが正しいか所有者が決める。
   移行の道具だけが "AllowSplitBrain" / "OverwriteUnverifiable" を使う。 *)
Options[SourceVaultAtRestWriteBytes] = {"PL" -> Automatic, "DeletePlaintext" -> True,
  "AllowSplitBrain" -> False, "OverwriteUnverifiable" -> False};
SourceVaultAtRestWriteBytes[path_String, bytes_ByteArray, classId_String, OptionsPattern[]] := Module[
  {ci, st, pl, tier, group, refs, gs},
  ci = SourceVaultAtRestClassInfo[classId];
  If[! TrueQ[ci["Registered"]], Return[iATFail["UnclassifiedClass", "分類 " <> classId <> " は分類表にありません。暗号化の書き込みには分類表への登録が要ります。"]]];
  If[iATMaintenanceForeignQ[],
    Return[iATFail["StoreLocked", "移行の作業中 (MAINTENANCE.json) なので書きません。作業が終わってからやり直してください。"]]];
  group = ci["KeyGroup"];
  st = SourceVaultAtRestStoreOf[path];
  pl = Max[ci["PL"], If[NumericQ[OptionValue["PL"]], OptionValue["PL"], 0]];
  tier = SourceVaultAtRestTier[pl, st["AccessLevel"]];
  gs = iATGroupState[group];
  If[! TrueQ[gs["Ready"]],
    Return[iATFail["AtRestNotReady",
      "鍵の組 " <> group <> " の暗号化の準備ができていません (鍵・紙の回復・訓練のどれかが未了)。SourceVaultAtRestStatus[] で確かめ、SourceVaultAtRestSetup[] と SourceVaultRecoveryDrill[] を済ませてください。平文では書きません。"]]];
  refs = gs["Refs"];  (* 今の版の鍵で書く *)
  iATWithLock[path,
    Module[{target = iATSve[path], tmp, enc, back, dec, cur},
      If[iATPlainNewerQ[path] && ! TrueQ[OptionValue["AllowSplitBrain"]],
        Return[iATFail["SplitBrain", "平文と暗号文の両方があり、平文の方が新しいので書きません。どちらが正しいか所有者が確かめてください。"], Module]];
      If[FileExistsQ[target] && ! TrueQ[OptionValue["OverwriteUnverifiable"]],
        cur = Quiet @ Check[iATReadFile[target], $Failed];
        cur = If[ByteArrayQ[cur], iATDecodeSVEF[cur, st["LogicalPath"], False], iATFail["AtRestReadFailed", "既存の暗号文を読めません。"]];
        If[FailureQ[cur],
          Return[iATFail["ExistingUnverifiable",
            "既にある暗号文を検証できないので上書きしません (この機に鍵が無い・改ざん・別の鍵)。元のファイルはそのままです。",
            <|"Reason" -> cur[[1]]|>], Module]]];
      (* 2026-11-27: 今の版が PRF で守る版 (SVEF v2) なら、組の公開鍵で書く (解錠は要らない) *)
      enc = With[{h0 = <|"Store" -> st["Store"], "LogicalPath" -> st["LogicalPath"], "ClassId" -> classId, "KeyGroup" -> group,
          "Tier" -> tier, "PL" -> ToString[pl], "PLProvenance" -> ci["Provenance"], "MediaType" -> iATMediaType[path]|>},
        If[gs["Scheme"] === "svef2",
          iATEncodeSVEF2[bytes, h0, group, gs["Record"]],
          With[{b = iATEncodeSVEF[bytes, h0, refs["Enc"], refs["Mac"]]}, If[FailureQ[b], b, <|"Bytes" -> b, "DEK" -> None|>]]]];
      If[FailureQ[enc], Return[enc, Module]];
      iATEnsureDir[DirectoryName[target]];
      tmp = iATTmpPathFor[target];
      If[iATWriteBytesFile[tmp, enc["Bytes"]] === $Failed, Return[iATWriteFail[target, "AtRestWriteFailed", "一時ファイルを書けませんでした。"], Module]];
      back = Quiet @ Check[iATReadFile[tmp], $Failed];
      dec = If[Head[back] === ByteArray, iATDecodeSVEF[back, st["LogicalPath"], True, enc["DEK"]], $Failed];
      If[! AssociationQ[dec] || dec["Bytes"] =!= bytes,
        Quiet @ DeleteFile[tmp];
        Return[iATFail["AtRestVerifyFailed", "書いた暗号文を読み直して検証できませんでした。元のファイルはそのままです。"], Module]];
      If[! iATRenameRetry[tmp, target],
        Quiet @ DeleteFile[tmp];
        (* 短い一時ファイルは書けても、最終名が上限を超えていればここで断られる *)
        Return[iATWriteFail[target, "AtRestRenameFailed", "暗号文を置き換えられませんでした。元のファイルはそのままです。"], Module]];
      If[TrueQ[OptionValue["DeletePlaintext"]] && FileExistsQ[path], Quiet @ DeleteFile[path]];
      <|"Status" -> "Encrypted", "Tier" -> tier, "KeyGroup" -> group, "KeyVersion" -> gs["Version"], "Scheme" -> gs["Scheme"],
        "Bytes" -> Length[bytes], "PlaintextRemains" -> FileExistsQ[path]|>]]];

(* 古い版の鍵で暗号化したファイルを今の版で書き直す (鍵の交代の後)。中身は変えない。 *)
SourceVaultAtRestReencryptFile[path_String] := Module[{sve = iATSve[path], bytes, dec, hdr, gs, w},
  If[! FileExistsQ[sve], Return[iATFail["NotEncrypted", "暗号化したファイル (.sve) がありません。"]]];
  bytes = Quiet @ Check[iATReadFile[sve], $Failed];
  If[! ByteArrayQ[bytes], Return[iATFail["AtRestReadFailed", "暗号文を読めませんでした。"]]];
  dec = iATDecodeSVEF[bytes, SourceVaultAtRestStoreOf[path]["LogicalPath"]];
  If[FailureQ[dec], Return[dec]];
  hdr = dec["Header"];
  gs = iATGroupState[hdr["KeyGroup"]];
  If[gs["Version"] === dec["KeyVersion"], Return[<|"Status" -> "Current", "KeyVersion" -> dec["KeyVersion"]|>]];
  w = SourceVaultAtRestWriteBytes[path, dec["Bytes"], hdr["ClassId"],
    "PL" -> With[{v = Quiet @ Check[ImportString[ToString[Lookup[hdr, "PL", ""]], "RawJSON"], $Failed]}, If[NumericQ[v], v, Automatic]]];
  If[FailureQ[w], w, <|"Status" -> "Reencrypted", "From" -> dec["KeyVersion"], "To" -> w["KeyVersion"]|>]];

SourceVaultAtRestReadBytes[path_String] := Module[{sve = iATSve[path], pE, eE, bytes, st, dec},
  pE = FileExistsQ[path]; eE = FileExistsQ[sve];
  Which[
    eE,
      If[pE && Quiet @ Check[AbsoluteTime[FileDate[path, "Modification"]] > AbsoluteTime[FileDate[sve, "Modification"]], False],
        Return[iATFail["SplitBrain", "平文と暗号文の両方があり、平文の方が新しいです。どちらが正しいか所有者が確かめてください (移行の途中か、古いコードが平文を書いた)。"]]];
      bytes = Quiet @ Check[iATReadFile[sve], $Failed];
      If[Head[bytes] =!= ByteArray, Return[iATFail["AtRestReadFailed", "暗号文を読めませんでした。"]]];
      st = SourceVaultAtRestStoreOf[path];
      dec = iATDecodeSVEF[bytes, st["LogicalPath"]];
      If[FailureQ[dec], dec, dec["Bytes"]],
    pE,
      $iATLegacyReads++;
      Quiet @ Check[iATReadFile[path], $Failed],
    True, Missing["NotFound"]]];

SourceVaultAtRestFileExistsQ[path_String] := FileExistsQ[path] || FileExistsQ[iATSve[path]];

(* ------------------------------------------------------------
   ファイルを持たない暗号文 (2026-12-04、文書 16 の Inc1。所有者の決定 D5)
   ノートブックのセル (鍵の組 nbcell) と索引の断片 (nbindex) は、暗号文をファイルでなくセルの TaggingRules などに置く。
   形式はファイルと同じ SVEF。見出しの Store は "Inline"、LogicalPath は "<組>/<名前>" (保管先のファイルの論理パスと重ならない)。
   - 書く (EncodeBytes): 組の今の版で暗号化し、その場で復号して一致を確かめてから返す。段 1 の組は SVEF v2 だけ
     (公開鍵で書くのでキーに触れない)。準備ができていなければ Failure で、平文のまま置く道は作らない。
   - 確かめる (VerifyBytes): MAC と論理パスだけ。復号しないので解錠は要らない。
   - 読む (DecodeBytes): まとめて 1 回。SourceVaultAtRestUnlock[] の解錠があればそれを使い、無ければ窓 1 回 + PIN + タッチ 1 回で、
     要る組の要る版だけをほどく。ほどいた組の秘密鍵は呼び出しの中だけに置き、$iATLease にも $iATReadUnlocks にも入れない。
     呼び出し側 (SourceVault_nbenc.wl) が持ち続けるのは復号した中身 = そのノートブックのセルだけで、組の全部を読める鍵は残らない。
   - 用途名は決まった表から選ぶ。用途ごとに読める組が決まっていて、窓の文面はこの表から作る (呼び出し側の説明は添えるだけ)。
   - 1 回のタッチ (2026-12-05 所有者の決定: 案 (a)。文書 16 の 11.4.7 節の 4): 用途の表に "AlsoOpen" がある用途 (学生で引く入口) では、
     窓を出すときだけ、その組 (名簿 roster・成績 grades) も同じ窓に挙げ、同じタッチでほどく。その組の鍵だけは、読むときの問い合わせと
     同じ期間 (この評価の中・使わない 60 秒・最長 10 分) $iATReadUnlocks に持つ。"Groups" の組 (nbindex) の鍵は今までどおり捨てる。
     ついでに開くのは、PRF の版が台帳にあり、2 時間の解錠にも、この評価の読むときの解錠にも無く、この評価で取り消されていない組だけ。
     取消・PIN の取消・ほどけなかったときは、ついでの組も「この評価ではもう尋ねない」にする (窓を重ねて出さない)。
   ------------------------------------------------------------ *)
$iATInlineStore = "Inline";
(* 署名の文には "atrest-batch/<用途>" として入る (解錠 atrest-unlock・読むときの問い合わせ atrest-read・公開鍵の裏付け
   atrest-groupkeys の文と混ざらない) *)
$iATBatchPurposes = <|
  (* 2026-12-12: 段 2 のセル (nbcell2、共通鍵の版) も同じ用途で読む。共通鍵の版はセキュリティキーを尋ねずに読む *)
  "nbcell-read" -> <|"Text" -> "ノートブックの暗号化したセルを表示する", "Groups" -> {"nbcell", "nbcell2"}|>,
  "nbcell-edit" -> <|"Text" -> "ノートブックの暗号化したセルを編集する", "Groups" -> {"nbcell", "nbcell2"}|>,
  "nbindex-search" -> <|"Text" -> "ノートブックの索引 (セキュリティキーの段) を検索する", "Groups" -> {"nbindex"}|>,
  "nbindex-merge" -> <|"Text" -> "ノートブックの索引の断片をまとめる", "Groups" -> {"nbindex"}|>,
  (* 2026-12-05 (案 (a)): 学生で引く入口 (SourceVaultCoursePersonLookup) が、名簿を読む前に索引を開く用途。
     成績簿を読まない呼び出し ("Gradebook" -> False) は、名簿だけをついでに開く用途を使う (範囲を狭く) *)
  "person-lookup" -> <|"Text" -> "学生の名前・学籍番号で、名簿・成績とノートブックの索引をまとめて引く", "Groups" -> {"nbindex"},
    "AlsoOpen" -> {"roster", "grades"}|>,
  "person-lookup-roster" -> <|"Text" -> "学生の名前・学籍番号で、名簿とノートブックの索引をまとめて引く", "Groups" -> {"nbindex"},
    "AlsoOpen" -> {"roster"}|>|>;

(* 2 時間の解錠に、組の鍵が今入っているか (期限は見るが、閉じたり使った数を足したりはしない) *)
iATBroadLeaseHasQ[g_String] := With[{l = $iATLease, now = AbsoluteTime[]},
  AssociationQ[l] && iATLeaseExpiry[l, now] === None &&
    MemberQ[First /@ Keys[l["Keys"]], g]];
iATBroadLeaseHasQ[___] := False;

(* ついでに開く組: 用途の表の "AlsoOpen" のうち、段 1 で PRF の版が台帳にあり、2 時間の解錠にも、この評価の読むときの解錠にも無く、
   この評価で取り消されていない (askAgain なら問わない) 組 *)
iATAlsoOpenGroups[purpose_String, ring_Association, scope_Association, askAgain_, exclude_List] := Select[
  Replace[Lookup[Lookup[$iATBatchPurposes, purpose, <||>], "AlsoOpen", {}], Except[_List] -> {}],
  Function[g, StringQ[g] && ! MemberQ[exclude, g] && Lookup[Lookup[$SourceVaultKeyGroups, g, <||>], "Tier", 0] === 1 &&
    AssociationQ[Lookup[Lookup[ring, "KeyGroups", <||>], g, None]] && iATV2Versions[ring, {g}] =!= {} &&
    ! iATBroadLeaseHasQ[g] &&
    ! With[{e = Lookup[$iATReadUnlocks, g, None]}, AssociationQ[e] && e["Scope"] === scope] &&
    (TrueQ[askAgain] || ! With[{x = Lookup[$iATReadDeclined, g, None]}, AssociationQ[x] && x["Scope"] === scope])]];
iATAlsoOpenGroups[___] := {};

(* ついでにほどいた組の鍵を、読むときの解錠 ($iATReadUnlocks) に入れる。範囲は窓を出した評価、OpenedAt はタッチの時刻。
   組ごとに "Opened" の行を記録する ("Via" -> "Batch")。入れた組の一覧を返す *)
iATAlsoKeep[o_Association, purpose_String] := Module[
  {ak = Lookup[o, "AlsoKeys", <||>], scope = Lookup[o, "Scope", None], gs, now = AbsoluteTime[],
   at = Lookup[o, "TouchedAt", AbsoluteTime[]], atIso = Lookup[o, "TouchedAtUTC", iATNowIso[]], imp = Lookup[o, "Imported", {}]},
  If[! AssociationQ[ak] || ak === <||> || ! AssociationQ[scope], Return[{}]];
  gs = Union[First /@ Keys[ak]];
  Scan[Function[g, Module[{gk = KeySelect[ak, First[#] === g &]},
      If[AssociationQ[Lookup[$iATReadUnlocks, g, None]], iATReadClose[g, "Replaced"]];
      $iATReadUnlocks[g] = <|"Keys" -> gk, "Scope" -> scope, "OpenedAt" -> at, "OpenedAtUTC" -> atIso, "LastUse" -> now,
        "LastProbeAt" -> now, "KeyName" -> Lookup[o, "KeyName", Null], "Reads" -> 0|>;
      iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "Opened", "Kind" -> "Read", "Via" -> "Batch", "Purpose" -> purpose,
        "Method" -> "Key", "Key" -> Lookup[o, "KeyName", Null], "Machine" -> iATMachine[], "Groups" -> {g}, "Versions" -> Length[gk],
        "MaxSeconds" -> $iATReadUnlockCaps["MaxSeconds"], "IdleSeconds" -> $iATReadUnlockCaps["IdleSeconds"],
        "MacKeysImported" -> Count[imp, r_String /; StringContainsQ[r, ":" <> g <> ":"]]|>]]], gs];
  iATSubNote["Unlocked", gs];
  iATReadSweepTaskEnsure[];
  gs];
iATAlsoKeep[___] := {};

iATInlineLogicalQ[group_String, logical_String] := StringLength[logical] <= 200 && StringStartsQ[logical, group <> "/"] &&
  StringMatchQ[StringDrop[logical, StringLength[group] + 1],
    RegularExpression["[A-Za-z0-9][A-Za-z0-9._-]{0,119}(/[A-Za-z0-9][A-Za-z0-9._-]{0,119})*"]];
iATInlineLogicalQ[___] := False;

iATInlineNotReadyText[group_String] := If[iATPRFOnlyQ[group],
  "鍵の組 " <> group <> " の準備ができていません (鍵の組がまだ無いか、紙の回復の訓練が未了)。所有者が FE で SourceVaultRotateClassKeyPRF[\"Groups\" -> {\"" <> group <>
    "\"}] (所有者の鍵ごとに PIN + タッチ) と SourceVaultRecoveryDrill[] を済ませると書けます。それまで暗号文は返しません (中身は呼び出し側に残ります。平文のままファイルに置かないでください)。",
  "鍵の組 " <> group <> " の暗号化の準備ができていません (鍵・紙の回復・訓練のどれかが未了)。SourceVaultAtRestStatus[] で確かめてください。"];

Options[SourceVaultAtRestEncodeBytes] = {"PL" -> Automatic, "PLProvenance" -> "Declared", "ClassId" -> "Inline", "MediaType" -> "application/octet-stream"};
SourceVaultAtRestEncodeBytes[bytes_ByteArray, group_String, logical_String, OptionsPattern[]] := Module[
  {kg = Lookup[$SourceVaultKeyGroups, group, None], gs, pl = OptionValue["PL"], tier, h0, enc, dec,
   prov = OptionValue["PLProvenance"], cls = OptionValue["ClassId"], mt = OptionValue["MediaType"]},
  If[! AssociationQ[kg], Return[iATFail["UnknownKeyGroup", "鍵の組 " <> group <> " は表にありません。"]]];
  If[! iATInlineGroupQ[group],
    Return[iATFail["NotInlineGroup", "鍵の組 " <> group <> " は、ファイルを持たない暗号文の組ではありません (保管先のファイルは SourceVaultAtRestWriteBytes で書きます)。", <|"KeyGroup" -> group|>]]];
  If[! iATInlineLogicalQ[group, logical],
    Return[iATFail["BadLogicalPath", "論理パスは \"" <> group <> "/<名前>\" の形にしてください (名前は英数字で始まり、英数字と . _ - 。全体で 200 文字まで)。"]]];
  If[pl === Automatic, pl = 1.0];   (* PL を言わない中身は 1.0 とみなす *)
  If[! (NumericQ[pl] && 0 <= pl <= 1) || ! AllTrue[{prov, cls, mt}, StringQ],
    Return[iATFail["BadArguments", "\"PL\" は 0〜1 の数、\"PLProvenance\"・\"ClassId\"・\"MediaType\" は文字列です。"]]];
  tier = If[pl >= 0.95, 1, 2];
  If[tier === 1 && kg["Tier"] =!= 1,
    Return[iATFail["TierMismatch", "PL " <> ToString[pl] <> " (段 1) の中身を、段 " <> ToString[kg["Tier"]] <> " の鍵の組 " <> group <> " では暗号化しません。段 1 の組を使ってください。",
      <|"KeyGroup" -> group|>]]];
  gs = iATGroupState[group];
  If[! TrueQ[gs["Ready"]], Return[iATFail["AtRestNotReady", iATInlineNotReadyText[group], <|"KeyGroup" -> group|>]]];
  (* 段 1 の組は、同じ Windows 利用者のプロセスが復号できる共通鍵の版 (SVEF v1) では書かない *)
  If[kg["Tier"] === 1 && gs["Scheme"] =!= "svef2",
    Return[iATFail["AtRestNotPRF", "鍵の組 " <> group <> " (段 1) は、まだセキュリティキーで守る版 (SVEF v2) ではありません。SourceVaultRotateClassKeyPRF[\"Groups\" -> {\"" <> group <>
      "\"}] で交代させてから使ってください。共通鍵の版では書きません。", <|"KeyGroup" -> group|>]]];
  h0 = <|"Store" -> $iATInlineStore, "LogicalPath" -> logical, "ClassId" -> cls, "KeyGroup" -> group, "Tier" -> tier,
    "PL" -> ToString[pl], "PLProvenance" -> prov, "MediaType" -> mt|>;
  enc = If[gs["Scheme"] === "svef2",
    iATEncodeSVEF2[bytes, h0, group, gs["Record"]],
    With[{b = iATEncodeSVEF[bytes, h0, gs["Refs"]["Enc"], gs["Refs"]["Mac"]]}, If[FailureQ[b], b, <|"Bytes" -> b, "DEK" -> None|>]]];
  If[FailureQ[enc], Return[enc]];
  (* 返す前に復号して一致を確かめる (v2 は、いま作ったファイルの鍵で。解錠は要らない) *)
  dec = iATDecodeSVEF[enc["Bytes"], logical, True, enc["DEK"]];
  If[! AssociationQ[dec] || dec["Bytes"] =!= bytes,
    Return[iATFail["AtRestVerifyFailed", "暗号文をその場で復号して確かめられませんでした。暗号文は返しません (中身は呼び出し側に残っています)。"]]];
  <|"Status" -> "Encrypted", "Bytes" -> enc["Bytes"], "Digest" -> iATBytesFp[enc["Bytes"]], "KeyGroup" -> group, "KeyVersion" -> gs["Version"],
    "KeyFingerprint" -> If[gs["Scheme"] === "svef2", gs["Record"]["GroupKeyFingerprint"], gs["Record"]["EncFingerprint"]],
    "Scheme" -> gs["Scheme"], "Tier" -> tier, "PlaintextLength" -> Length[bytes]|>];
SourceVaultAtRestEncodeBytes[___] := iATFail["BadArguments", "SourceVaultAtRestEncodeBytes[bytes (ByteArray), 鍵の組, 論理パス] の形で渡してください。"];

(* 見出しだけを読む (MAC は確かめない)。<|Header, Group, Version (v2 だけ), V2|> か Failure *)
iATPeekSVEF[bytes_ByteArray] := Module[{n = Length[bytes], hlen, header, v2, g, ver},
  If[n < 46 || ! MemberQ[{$iATMagic, $iATMagic2}, bytes[[1 ;; 6]]], Return[iATFail["SVEFBadFormat", "SVEF の形式ではありません。"]]];
  v2 = bytes[[1 ;; 6]] === $iATMagic2;
  hlen = iATReadU32[bytes, 7];
  If[hlen < 2 || 10 + hlen + 4 + 32 > n, Return[iATFail["SVEFTruncated", "SVEF のバイト列が途中で切れています。"]]];
  header = Quiet @ Check[ImportByteArray[bytes[[11 ;; 10 + hlen]], "RawJSON"], $Failed];
  If[! AssociationQ[header], Return[iATFail["SVEFBadHeader", "SVEF の見出しを読めません。"]]];
  g = Lookup[header, "KeyGroup", Null];
  If[! StringQ[g] || ! KeyExistsQ[$SourceVaultKeyGroups, g], Return[iATFail["SVEFUnknownKeyGroup", "SVEF の鍵の組が表にありません。"]]];
  ver = Lookup[header, "KeyVersion", Null];
  If[v2 && ! (IntegerQ[ver] && ver >= 1), Return[iATFail["SVEFKeyRefMismatch", "SVEF v2 の見出しの版が読めません。"]]];
  <|"Header" -> header, "Group" -> g, "Version" -> If[v2, ver, Null], "V2" -> v2|>];
iATPeekSVEF[___] := iATFail["SVEFBadFormat", "SVEF の形式ではありません。"];

(* 見出しが「ファイルを持たない暗号文」で、論理パスが渡されたものと合うか (MAC はまだ確かめない) *)
iATInlineCheck[bytes_ByteArray, logical_String] := Module[{p = iATPeekSVEF[bytes], h},
  If[FailureQ[p], Return[p]];
  h = p["Header"];
  If[! iATInlineGroupQ[p["Group"]],
    Return[iATFail["NotInlineGroup", "鍵の組 " <> p["Group"] <> " は、ファイルを持たない暗号文の組ではありません (保管先のファイルは SourceVaultAtRestReadBytes で読みます)。",
      <|"KeyGroup" -> p["Group"]|>]]];
  If[Lookup[h, "Store", ""] =!= $iATInlineStore || ! iATInlineLogicalQ[p["Group"], logical] ||
      ToLowerCase[ToString @ Lookup[h, "LogicalPath", ""]] =!= ToLowerCase[logical],
    Return[iATFail["SVEFPathMismatch", "論理パスが暗号文の見出しと一致しません (入れ替え)。", <|"KeyGroup" -> p["Group"]|>]]];
  p];
iATInlineCheck[___] := iATFail["BadArguments", "暗号文 (ByteArray) と論理パス (文字列) を渡してください。"];

SourceVaultAtRestVerifyBytes[bytes_ByteArray, logical_String] := Module[{p = iATInlineCheck[bytes, logical], v, h},
  If[FailureQ[p], Return[p]];
  v = iATDecodeSVEF[bytes, logical, False];
  If[FailureQ[v], Return[v]];
  h = v["Header"];
  Join[<|"Status" -> "Verified", "KeyGroup" -> h["KeyGroup"], "KeyVersion" -> v["KeyVersion"], "Scheme" -> v["Scheme"]|>,
    Association[# -> Lookup[h, #, Missing["NotInHeader"]] & /@ {"Tier", "PL", "PLProvenance", "ClassId", "MediaType", "PlaintextLength", "CreatedAtUTC"}],
    <|"Digest" -> iATBytesFp[bytes]|>]];
SourceVaultAtRestVerifyBytes[___] := iATFail["BadArguments", "SourceVaultAtRestVerifyBytes[bytes (ByteArray), 論理パス] の形で渡してください。"];

(* 尋ねる前の確かめ。この機に MAC 鍵があれば MAC と論理パスまで確かめる (落ちたものでは尋ねない)。
   MAC 鍵の無い機 (2 台目) では、解錠のときに取り込んでから、復号の中で確かめる *)
iATInlinePre[b_ByteArray, lp_String, allowed_List] := Module[{p = iATInlineCheck[b, lp], v},
  If[FailureQ[p], Return[p]];
  If[! MemberQ[allowed, p["Group"]],
    Return[iATFail["PurposeGroupMismatch", "この用途では、鍵の組 " <> p["Group"] <> " の暗号文は読みません。", <|"KeyGroup" -> p["Group"]|>]]];
  If[TrueQ[p["V2"]] && ! TrueQ[NBAccess`NBKeyMaterialExistsQ[iATKeyRefs[p["Group"], p["Version"]]["Mac"]]], Return[p]];
  v = iATDecodeSVEF[b, lp, False];
  If[FailureQ[v], v, p]];

iATBatchLockedFail[groups_List] := iATFail["AtRestLocked",
  "鍵の組 " <> StringRiffle[groups, "・"] <> " (段 1) の暗号文を読むには、セキュリティキーでの解錠が要ります。ここからは尋ねられません (Dynamic・既定の Button・裏のタスク・FE の無いカーネル)。FE のセルの評価か、Method -> \"Queued\" の Button から呼ぶと、その場で 1 回だけ尋ねます。",
  <|"KeyGroups" -> groups|>];

iATGroupLabel[g_String] := ToString[Lookup[Lookup[$SourceVaultKeyGroups, g, <||>], "Category", g]] <> " = 鍵の組 " <> g;
(* also = 同じタッチでついでに開く組 (用途の表の "AlsoOpen" から選んだもの。無ければ {} で、文面は今までと同じ) *)
iATBatchAskText[groups_List, purpose_String, desc_, count_Integer, input_, also_List : {}] := StringJoin[
  "暗号化したデータ (", StringRiffle[iATGroupLabel /@ groups, "、"],
  ") を ", ToString[count], " 件読もうとしています。\n\n",
  "用途: ", ToString[Lookup[Lookup[$iATBatchPurposes, purpose, <||>], "Text", purpose]], "\n",
  If[StringQ[desc] && StringTrim[desc] =!= "", "呼び出し側の説明: " <> iATClipText[desc, 200] <> "\n", ""],
  If[StringQ[input], "評価中の入力: " <> input <> "\n", ""],
  If[also === {}, "",
    "\nあわせて開く組: " <> StringRiffle[iATGroupLabel /@ also, "、"] <> "。同じタッチでほどき、この評価の中だけ読めるようにします" <>
    " (使わない 60 秒・最長 10 分で閉じます。ほかのセルの評価や、裏の処理 (Dynamic・タスク) からは使えません)。\n"],
  "\n「進める」と、セキュリティキーの PIN とタッチを 1 回求めます。",
  If[also === {}, "ほどいた鍵は", "鍵の組 " <> StringRiffle[groups, "・"] <> " の鍵は"], "、この ", ToString[count],
  " 件を復号するのに使って、すぐに捨てます (この組のほかの暗号文が読めるようにはなりません)。",
  "復号した中身は、呼び出した機能がこのカーネルのメモリに持ちます。\n",
  If[also === {}, "「取消」なら読みません。", "「取消」なら読みません (あわせて開く組も開かず、この評価の中では、どの組についてももう尋ねません)。"]];

iATBatchDecline[groups_List, scope_Association, purpose_String, reason_String] := (
  Scan[Function[g, $iATReadDeclined[g] = <|"Scope" -> scope, "At" -> AbsoluteTime[]|>], groups];
  iATSubNote["Declined", groups];
  iATJournal[iATUnlockLog[], <|"At" -> iATNowIso[], "Event" -> "Declined", "Kind" -> "Batch", "Purpose" -> purpose, "Reason" -> reason,
    "Machine" -> iATMachine[], "Groups" -> groups|>]);

(* 要る版 ({{組, 版}..}) を、窓 1 回 + PIN + タッチ 1 回でほどく。<|Keys, NotOpened, KeyName, Imported, AlsoKeys, Scope, TouchedAt, TouchedAtUTC|> か Failure。
   鍵はどこにも覚えない (呼び出し側が使い終えたら捨てる)。用途の表に "AlsoOpen" があれば、同じ窓・同じタッチでその組もほどき、
   その鍵を AlsoKeys に分けて返す (呼び出し側が復号のあとで iATAlsoKeep に渡す) *)
iATBatchOpen[need_List, purpose_String, desc_, count_Integer, askAgain_] := Module[
  {groups = Union[First /@ need], scope = iATEvalScope[], d, rd, ring, versions, o, also = {}, alsoVersions = {}, alsoKeys, touched, touchedIso},
  (* 割り込みの評価・FE の無いカーネル: 尋ねない。断ったことは数えておく (2026-12-04) *)
  If[scope === None,
    iATNoteRefusal[groups, "AtRestLocked", <|"ClassId" -> "Inline/" <> purpose|>];
    Return[iATBatchLockedFail[groups]]];
  iATReadSweep[True];
  d = If[TrueQ[askAgain], {},
    Select[groups, With[{x = Lookup[$iATReadDeclined, #, None]}, AssociationQ[x] && x["Scope"] === scope] &]];
  If[d =!= {},
    Return[iATFail["AtRestDeclined", "この評価では、鍵の組 " <> StringRiffle[d, "・"] <> " を読まないことにしました (問い合わせで取消)。読むには、もう一度評価してください。",
      <|"KeyGroups" -> d|>]]];
  If[! iATOwnerKeyQ[], Return[iATFail["OwnerKeyModuleAbsent", "SourceVault_ownerkey.wl が読み込まれていません。"]]];
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"];
  versions = Select[
    iATV2Versions[ring, Select[groups, AssociationQ[Lookup[Lookup[ring, "KeyGroups", <||>], #, None]] &]],
    MemberQ[need, {#[[1]], #[[2]]["Version"]}] &];
  If[versions === {},
    Return[iATFail["KeyUnavailable", "台帳に、この暗号文を書いた鍵の組の版がありません (別の台帳で書いた暗号文か、版を外した後)。", <|"KeyGroups" -> groups|>]]];
  (* 2026-12-05 (案 (a)): ついでに開く組。窓は増やさない (この窓に挙げ、同じ PRF の値でほどく) *)
  also = iATAlsoOpenGroups[purpose, ring, scope, askAgain, groups];
  alsoVersions = If[also === {}, {}, iATV2Versions[ring, also]];
  If[! iATAsk["BatchUnlock", iATBatchAskText[groups, purpose, desc, count, iATInputText[], also]],
    iATBatchDecline[Join[groups, also], scope, purpose, "Owner"];
    Return[iATFail["AtRestDeclined", "読むのをやめました (問い合わせで取消)。", <|"KeyGroups" -> Join[groups, also]|>]]];
  o = iATKeyOpen[Join[versions, alsoVersions], Join[groups, also], "atrest-batch/" <> purpose];
  touched = AbsoluteTime[]; touchedIso = iATNowIso[];
  If[FailureQ[o], iATBatchDecline[Join[groups, also], scope, purpose, ToString[First[o]]]; Return[o]];
  alsoKeys = KeySelect[o["Keys"], MemberQ[also, First[#]] &];
  o["Keys"] = KeySelect[o["Keys"], MemberQ[groups, First[#]] &];
  If[o["Keys"] === <||>,
    iATBatchDecline[Join[groups, also], scope, purpose, "UnwrapFailed"];
    Return[iATFail["UnlockFailed", "鍵の組 " <> StringRiffle[groups, "・"] <> " をほどけませんでした。", <|"NotOpened" -> o["NotOpened"]|>]]];
  (* 進めたので、この評価での「もう尋ねない」を外す (ついでの組は、ほどけた組だけ) *)
  $iATReadDeclined = KeyDrop[$iATReadDeclined, Join[groups, Union[First /@ Keys[alsoKeys]]]];
  iATSubNote["Unlocked", groups];
  Join[o, <|"AlsoKeys" -> alsoKeys, "Scope" -> scope, "TouchedAt" -> touched, "TouchedAtUTC" -> touchedIso|>]];

Options[SourceVaultAtRestDecodeBytes] = {"Purpose" -> "nbcell-read", "Description" -> None, "AskAgain" -> False};
SourceVaultAtRestDecodeBytes[bytes_ByteArray, logical_String, opts : OptionsPattern[]] :=
  SourceVaultAtRestDecodeBytes[{bytes}, {logical}, opts];
SourceVaultAtRestDecodeBytes[blobs_List, logicals_List, OptionsPattern[]] := Module[
  {purpose = OptionValue["Purpose"], desc = OptionValue["Description"], n = Length[blobs], spec, pre, res, need, missing, keys = <||>,
   method = Null, keyName = Null, imported = 0, o = None, openFail = None, decoded, alsoOpened = {}},
  If[n === 0 || n =!= Length[logicals] || ! AllTrue[blobs, ByteArrayQ] || ! AllTrue[logicals, StringQ],
    Return[iATFail["BadArguments", "暗号文 (ByteArray) の一覧と、同じ長さの論理パスの一覧を渡してください。"]]];
  spec = If[StringQ[purpose], Lookup[$iATBatchPurposes, purpose, None], None];
  If[! AssociationQ[spec],
    Return[iATFail["BadPurpose", "\"Purpose\" は " <> StringRiffle[Keys[$iATBatchPurposes], "・"] <> " のどれかです。"]]];
  (* 1. 見出し (この機に MAC 鍵があれば MAC も) を確かめる *)
  pre = MapThread[iATInlinePre[#1, #2, spec["Groups"]] &, {blobs, logicals}];
  (* 2. 共通鍵の版 (段 2 の組) は鍵ストアの鍵でそのまま読む。PRF で守る版は Null のまま残す *)
  res = MapThread[Function[{p, b, lp}, Which[
      FailureQ[p], p,
      ! TrueQ[p["V2"]], With[{dd = iATDecodeSVEF[b, lp]}, If[FailureQ[dd], dd, dd["Bytes"]]],
      True, Null]], {pre, blobs, logicals}];
  need = DeleteDuplicates[{#["Group"], #["Version"]} & /@ Select[pre, AssociationQ[#] && TrueQ[#["V2"]] &]];
  If[need =!= {},
    (* 3. 鍵: SourceVaultAtRestUnlock[] の解錠にあればそれを使う。足りない版だけを 1 回の問い合わせでほどく *)
    Scan[Function[gv, If[AssociationQ[$iATLease] && KeyExistsQ[$iATLease["Keys"], gv],
        With[{k = iATBroadLeaseKey[gv[[1]], gv[[2]]]}, If[Head[k] === PrivateKey, AssociateTo[keys, gv -> k]]]]], need];
    If[keys =!= <||>, method = "Lease"];
    missing = Select[need, ! KeyExistsQ[keys, #] &];
    If[missing =!= {},
      o = iATBatchOpen[missing, purpose, desc,
        Count[pre, p_ /; AssociationQ[p] && TrueQ[p["V2"]] && MemberQ[missing, {p["Group"], p["Version"]}]], OptionValue["AskAgain"]];
      If[FailureQ[o],
        openFail = o,
        keys = Join[keys, o["Keys"]]; keyName = o["KeyName"]; imported = Length[o["Imported"]];
        method = If[method === "Lease", "Lease+Key", "Key"]]];
    (* 4. 復号 (MAC と論理パスはここでも確かめる) *)
    res = MapThread[Function[{r, p, b, lp}, If[r =!= Null, r,
        With[{k = Lookup[keys, Key[{p["Group"], p["Version"]}], None]},
          If[Head[k] =!= PrivateKey,
            If[FailureQ[openFail], openFail,
              iATFail["KeyUnavailable", "鍵の組 " <> p["Group"] <> " の版 " <> ToString[p["Version"]] <> " をほどけませんでした (この鍵が受取人でないか、台帳にその版がありません)。",
                <|"KeyGroup" -> p["Group"], "KeyVersion" -> p["Version"]|>]],
            With[{dd = iATDecodeSVEF[b, lp, True, k]}, If[FailureQ[dd], dd, dd["Bytes"]]]]]]], {res, pre, blobs, logicals}];
    (* 5. ほどいた鍵を捨てる。ついでに開いた組 (用途の表の "AlsoOpen") の鍵だけは、読むときの解錠として、この評価の間持つ *)
    If[AssociationQ[o], alsoOpened = iATAlsoKeep[o, purpose]];
    keys = <||>; o = None];
  decoded = Count[res, _ByteArray];
  (* キーに触れたときだけ記録する (解錠の期間を使った読み出しの数は、期間を閉じるときの記録に載る)。論理パスや中身は書かない *)
  If[StringQ[keyName],
    iATJournal[iATUnlockLog[], Join[<|"At" -> iATNowIso[], "Event" -> "Batch", "Kind" -> "Batch", "Purpose" -> purpose, "Method" -> "Key", "Key" -> keyName,
      "Machine" -> iATMachine[], "Groups" -> Union[First /@ need], "Versions" -> Length[need], "Items" -> n, "Decoded" -> decoded,
      "MacKeysImported" -> imported|>, If[alsoOpened === {}, <||>, <|"AlsoOpened" -> alsoOpened|>]]]];
  <|"Status" -> Which[decoded === n, "Decoded", decoded === 0, "Failed", True, "Partial"], "Results" -> res, "Decoded" -> decoded,
    "Failed" -> n - decoded, "Method" -> method, "KeyName" -> keyName, "Reasons" -> Counts[First /@ Cases[res, _Failure]],
    "AlsoOpened" -> alsoOpened|>];
SourceVaultAtRestDecodeBytes[___] := iATFail["BadArguments", "SourceVaultAtRestDecodeBytes[{bytes..}, {論理パス..}, \"Purpose\" -> 用途名] の形で渡してください。"];

(* パス → 分類 (分類表にあるものだけ)。LocalState と不明な場所は Missing。 *)
SourceVaultAtRestClassOfPath[path_String] := Module[{st = SourceVaultAtRestStoreOf[path], cls},
  If[MemberQ[{"Unknown", "LocalState"}, st["Store"]], Return[Missing["NotInStore"]]];
  cls = iATClassOfFile[st["Store"], StringReplace[st["LogicalPath"], RegularExpression["\\.sve$"] -> ""]];
  If[StringQ[cls] && KeyExistsQ[$SourceVaultClassPrivacyRegistry, cls], cls, Missing["Unclassified"]]];

SourceVaultAtRestFileNames[pattern_, dir_, levels_ : 1] := Module[{fs},
  fs = Join[FileNames[pattern, dir, levels], FileNames[If[StringQ[pattern], pattern <> ".sve", pattern ~~ ".sve"], dir, levels]];
  fs = Select[fs, ! StringContainsQ[FileNameTake[#], ".tmp."] &];
  DeleteDuplicates[StringReplace[#, RegularExpression["\\.sve$"] -> ""] & /@ fs]];

SourceVaultAtRestDeleteFile[path_String] := Module[{r = {}},
  If[FileExistsQ[path], AppendTo[r, Quiet @ Check[DeleteFile[path]; True, False]]];
  If[FileExistsQ[iATSve[path]], AppendTo[r, Quiet @ Check[DeleteFile[iATSve[path]]; True, False]]];
  AllTrue[r, TrueQ]];

(* ------------------------------------------------------------
   試しの集計 (件数だけ)
   ------------------------------------------------------------ *)
iATClassOfFile[store_String, logical_String] := Module[{parts = StringSplit[logical, "/"]},
  Which[
    store === "WebReports", "WebReport",
    Length[parts] >= 2 && parts[[1]] === "snapshots", parts[[2]],
    Length[parts] >= 1 && parts[[1]] === "blobs", "Blob",
    (* 2026-12-23: 暗号化しない分類の blob の置き場 (SourceVaultCommitBlob の "AtRestClass")。今は卒論関連だけ *)
    Length[parts] >= 1 && parts[[1]] === "openblobs", "ThesisBlob",
    Length[parts] >= 2 && parts[[1 ;; 2]] === {"exercises", "exams"},
      If[StringContainsQ[logical, "-grading.wxf"] || StringContainsQ[logical, "-scans/"], "ExamGrading", "ExerciseOther"],
    Length[parts] >= 2 && parts[[1]] === "coursereports",
      Switch[parts[[2]], "gradebook", "CourseGradebook", "summarygrades", "CourseSummaryGrades",
        "enrollment", "CourseEnrollment", "rosters", "CourseRoster", "groups", "CourseGroups",
        _, "CourseOther"],
    True, Missing[]]];

(* 保管先 (PrivateVault の snapshots・blobs・exercises/exams・coursereports と webreports) のファイルを、論理名 (.sve を外した名前) ごとに
   <|Path, Class, Store, Plain, Encrypted, PlainBytes, EncryptedBytes|> にまとめる。一時ファイル (.tmp.) は別に数える。 *)
iATItems[] := Module[{stores, files, tmp, rest, groups},
  stores = Select[iATStores[], #Store =!= "LocalState" &];
  files = DeleteDuplicates @ Flatten @ Map[Function[s,
      Map[Function[d, If[DirectoryQ[d], Select[FileNames["*", d, Infinity], ! DirectoryQ[#] &], {}]],
        If[s["Store"] === "WebReports", {s["Root"]},
          FileNameJoin[{s["Root"], #}] & /@ {"snapshots", "blobs", "openblobs", FileNameJoin[{"exercises", "exams"}], "coursereports"}]]],
    stores];
  tmp = Select[files, StringContainsQ[FileNameTake[#], ".tmp."] &];
  rest = Complement[files, tmp];
  groups = GroupBy[rest, StringReplace[#, RegularExpression["\\.sve$"] -> ""] &];
  {KeyValueMap[Function[{lp, fs}, Module[{st = SourceVaultAtRestStoreOf[lp]},
      <|"Path" -> lp, "Class" -> iATClassOfFile[st["Store"], st["LogicalPath"]], "Store" -> st["Store"],
        "Plain" -> MemberQ[fs, lp], "Encrypted" -> MemberQ[fs, lp <> ".sve"],
        "PlainBytes" -> If[MemberQ[fs, lp], Quiet @ Check[FileByteCount[lp], 0], 0],
        "EncryptedBytes" -> If[MemberQ[fs, lp <> ".sve"], Quiet @ Check[FileByteCount[lp <> ".sve"], 0], 0]|>]], groups],
   Map[Function[f, With[{st = SourceVaultAtRestStoreOf[StringReplace[f, RegularExpression["\\.(sve\\.)?tmp\\..*$"] -> ""]]},
       iATClassOfFile[st["Store"], st["LogicalPath"]]]], tmp]}];

SourceVaultAtRestInventory[] := Module[{items, tmpClasses, enforced = iATEnforcedGroups[]},
  {items, tmpClasses} = iATItems[];
  items = Select[items, StringQ[#Class] &];
  Association[KeyValueMap[Function[{cls, its}, Module[{ci = SourceVaultAtRestClassInfo[cls]},
      cls -> <|"Plain" -> Count[its, _?(#Plain &)], "Encrypted" -> Count[its, _?(#Encrypted &)],
        "Both" -> Count[its, _?(#Plain && #Encrypted &)], "Tmp" -> Count[tmpClasses, cls],
        "PlainBytes" -> Total[its[[All, "PlainBytes"]]], "EncryptedBytes" -> Total[its[[All, "EncryptedBytes"]]],
        "Registered" -> ci["Registered"], "KeyGroup" -> ci["KeyGroup"], "PL" -> ci["PL"],
        (* 2026-12-23: 所有者が暗号化しないと決めた分類 (卒論関連) は段 3 と "Exempt" -> True で示す (平文が「残り」ではない) *)
        "Tier" -> If[TrueQ[Lookup[ci, "Exempt", False]], 3, SourceVaultAtRestTier[ci["PL"], 0.5]],
        "Exempt" -> TrueQ[Lookup[ci, "Exempt", False]],
        "Enforced" -> (StringQ[ci["KeyGroup"]] && MemberQ[enforced, ci["KeyGroup"]])|>]],
    GroupBy[items, #Class &]]]];

(* ------------------------------------------------------------
   段 5: 移行 (2026-11-14)
   - 既定は試し (DryRun)。件数と理由のコードだけを返し、パスやハッシュは返さない (細目は LocalState の日誌だけ)。
   - 本番の前提: 鍵の組の準備 (訓練の合格)、D: のバックアップの目録 (自己ハッシュの一致)、FE で実行。
   - 平文を暗号化する前に、平文の SHA-256 がバックアップの目録と一致することを確かめる (戻す道を持たないファイルは移さない)。
   - 1 件ずつディスクの状態で決めるので、途中で止まっても同じ呼び出しをやり直せばよい。
   - 移行中は MAINTENANCE.json で他のカーネルの書き込みを止め、移す組を台帳の EnforcedGroups に入れて新しい書き込みも暗号化させる。
   - 鍵はどこでも消さない。
   ------------------------------------------------------------ *)
iATBackupKey[p_String, udbRoot_String] := With[{r = StringTrim[udbRoot, "\\"]},
  If[StringStartsQ[ToLowerCase[p], ToLowerCase[r] <> "\\"], ToLowerCase["udb\\" <> StringDrop[p, StringLength[r] + 1]], Missing[]]];

iATUdbRoot[] := Module[{pv = iATRootValue["PrivateVault"], core = Quiet @ Check[SourceVault`SourceVaultCoreRoot[], $Failed], base},
  base = Which[StringQ[pv], pv, StringQ[core], core, True, Missing[]];
  If[StringQ[base], StringTrim[DirectoryName[StringTrim[base, "\\"]], "\\"], Missing[]]];

(* D: のバックアップの目録 (sv_backup.ps1 の MANIFEST.sha256) を読む。学生・成績の場所の行だけを <|小文字の相対パス -> sha256|> に。 *)
iATLoadBackup[mf0_, root_String] := Module[{mf = mf0, dirs, bytes, selfFile, selfOk, lines, keep, man},
  If[mf === Automatic,
    dirs = If[DirectoryQ[root], Select[FileNames["*", root], DirectoryQ[#] && FileExistsQ[FileNameJoin[{#, "MANIFEST.sha256"}]] &], {}];
    If[dirs === {}, Return[iATFail["BackupMissing", "バックアップの目録 (MANIFEST.sha256) が見つかりません。D: を挿して解錠してください。"]]];
    mf = FileNameJoin[{Last[Sort[dirs]], "MANIFEST.sha256"}]];
  If[! StringQ[mf] || ! FileExistsQ[mf], Return[iATFail["BackupMissing", "バックアップの目録が見つかりません。"]]];
  bytes = Quiet @ Check[iATReadFile[mf], $Failed];
  If[! ByteArrayQ[bytes], Return[iATFail["BackupUnreadable", "バックアップの目録を読めません。"]]];
  selfFile = mf <> ".sha256";
  selfOk = FileExistsQ[selfFile] && ToLowerCase[StringTrim[ByteArrayToString[iATReadFile[selfFile], "ISO8859-1"]]] === ToLowerCase[Hash[bytes, "SHA256", "HexString"]];
  If[! selfOk, Return[iATFail["BackupManifestTampered", "バックアップの目録の自己ハッシュが合いません。目録が書き換えられたか、壊れています。"]]];
  lines = StringSplit[ByteArrayToString[bytes, "UTF-8"], {"\r\n", "\n"}];
  keep = Select[lines, StringLength[#] > 66 && StringStartsQ[StringDrop[#, 66], "udb\\"] &&
      StringContainsQ[#, {"\\snapshots\\", "\\blobs\\", "\\exercises\\exams\\", "\\coursereports\\", "udb\\webreports\\"}] &];
  man = Association[ToLowerCase[StringDrop[#, 66]] -> ToLowerCase[StringTake[#, 64]] & /@ keep];
  <|"Stamp" -> FileNameTake[DirectoryName[mf]], "Entries" -> Length[lines], "Relevant" -> Length[man], "SelfHashOK" -> True, "Map" -> man|>];

iATSha256Hex[b_ByteArray] := ToLowerCase[Hash[b, "SHA256", "HexString"]];

iATBeginMaintenance[runId_String, what_] := Module[{p = iATMaintPath[], cur = iATMaintenanceInfo[]},
  If[! StringQ[p], Return[iATFail["KeyringNoLocation", "PrivateVault が解決できません。"]]];
  If[AssociationQ[cur] && Lookup[cur, "RunId", ""] =!= runId,
    Return[iATFail["StoreLocked", "別の移行の作業 (MAINTENANCE.json) が残っています。終わっていなければ待ち、残骸なら SourceVaultAtRestEndMaintenance[\"Force\" -> True] で外してください。"]]];
  If[iATAtomicWrite[p, ExportByteArray[<|"RunId" -> runId, "Machine" -> iATMachine[], "ProcessID" -> $ProcessID,
      "StartedAt" -> iATNowIso[], "Work" -> what|>, "RawJSON"]] === $Failed,
    Return[iATFail["MaintenanceWriteFailed", "MAINTENANCE.json を書けませんでした。"]]];
  $iATMaintenanceRun = runId;
  runId];

iATEndMaintenance[runId_String] := Module[{p = iATMaintPath[], cur = iATMaintenanceInfo[]},
  If[StringQ[p] && AssociationQ[cur] && Lookup[cur, "RunId", ""] === runId, Quiet @ DeleteFile[p]];
  $iATMaintenanceRun = None;];

Options[SourceVaultAtRestEndMaintenance] = {"Force" -> False};
SourceVaultAtRestEndMaintenance[OptionsPattern[]] := Module[{p = iATMaintPath[], cur = iATMaintenanceInfo[]},
  If[! AssociationQ[cur], Return[<|"Status" -> "NotLocked"|>]];
  If[Lookup[cur, "RunId", ""] =!= $iATMaintenanceRun && ! TrueQ[OptionValue["Force"]],
    Return[iATFail["NotOwner", "このカーネルが始めた作業ではありません。残骸と確かめたら \"Force\" -> True を付けてください。",
      <|"Machine" -> Lookup[cur, "Machine", Missing[]], "StartedAt" -> Lookup[cur, "StartedAt", Missing[]]|>]]];
  Quiet @ DeleteFile[p]; $iATMaintenanceRun = None;
  <|"Status" -> "Unlocked"|>];

(* 台帳の EnforcedGroups を変える (全部の機と service に効く)。足す組は準備 (訓練の合格) が済んでいること。 *)
Options[SourceVaultAtRestSetEnforced] = {"Mode" -> "Add"};
SourceVaultAtRestSetEnforced[groups_List, OptionsPattern[]] := Module[{rd, ring, cur, new, bad, notReady},
  bad = Complement[groups, Keys[$SourceVaultKeyGroups]];
  If[bad =!= {}, Return[iATFail["UnknownKeyGroup", "表に無い鍵の組があります: " <> StringRiffle[bad, ", "]]]];
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  ring = rd["Ring"]; cur = Lookup[ring, "EnforcedGroups", {}];
  new = Switch[OptionValue["Mode"], "Add", Union[cur, groups], "Remove", Complement[cur, groups], "Set", Union[groups],
    _, Return[iATFail["BadMode", "Mode は Add / Remove / Set です。"]]];
  notReady = Select[Complement[new, cur], ! SourceVaultAtRestReadyQ[#] &];
  If[notReady =!= {},
    Return[iATFail["AtRestNotReady", "準備 (鍵・紙の回復・訓練) が済んでいない組は強制にできません: " <> StringRiffle[notReady, ", "]]]];
  If[new =!= cur,
    ring["EnforcedGroups"] = new;
    ring = iATWriteKeyring[ring];
    If[FailureQ[ring], Return[ring]]];
  iATResetEnforcedCache[];
  <|"Status" -> "OK", "EnforcedGroups" -> new|>];

iATJournal[path_String, rec_Association] := Quiet @ Check[
  Module[{s}, iATEnsureDir[DirectoryName[path]];
    (* 2026-12-23: bytes written as they are.  The text stream encoded the UTF-8 bytes of ExportString a second time, so a
       Japanese reason or path was unreadable in the log.  "\r\n" keeps the line ends the text stream wrote. *)
    s = OpenAppend[path, BinaryFormat -> True];
    WithCleanup[BinaryWrite[s, StringToByteArray[ExportString[rec, "RawJSON", "Compact" -> True] <> "\r\n", "ISO8859-1"]], Close[s]]], Null];

iATQuarantine[sve_String, runId_String] := Module[{d = FileNameJoin[{iATLocalStateDir[], "atrest", "quarantine", runId}], dst},
  iATEnsureDir[d];
  dst = FileNameJoin[{d, StringTake[Hash[sve, "SHA256", "HexString"], 24] <> ".sve"}];
  If[iATRenameRetry[sve, dst], dst, $Failed]];

(* 1 件の移行。戻り値は理由のコード (文字列) *)
iATMigrateOne[it_Association, man_, dry_, runId_String, udbRoot_] := Module[{p = it["Path"], sve = it["Path"] <> ".sve", pE, eE, bytes, h, key, info0, w, dec, plain, q},
  pE = FileExistsQ[p]; eE = FileExistsQ[sve];
  Which[
    pE && eE,
      dec = With[{b = Quiet @ Check[iATReadFile[sve], $Failed]},
        If[ByteArrayQ[b], iATDecodeSVEF[b, SourceVaultAtRestStoreOf[p]["LogicalPath"]], iATFail["AtRestReadFailed", ""]]];
      plain = Quiet @ Check[iATReadFile[p], $Failed];
      Which[
        ! ByteArrayQ[plain], "Unreadable",
        FailureQ[dec] && dec[[1]] === "KeyUnavailable", "KeyUnavailable",   (* 鍵が読めないだけなら隔離しない *)
        FailureQ[dec],
          If[dry, Return["WouldQuarantineAndEncrypt", Module]];
          q = iATQuarantine[sve, runId];
          If[q === $Failed, Return["QuarantineFailed", Module]];
          iATMigrateOne[it, man, dry, runId, udbRoot] /. s_String :> "Quarantined+" <> s,
        dec["Bytes"] === plain, If[dry, "WouldCleanDuplicate", If[iATDeleteRetry[p], "CleanedDuplicate", "DeleteFailed"]],
        iATPlainNewerQ[p], "SplitBrain",
        True, "BothDiffer"],
    pE && Quiet @ Check[FileByteCount[p], -1] === 0, "EmptyFile",
    pE,
      bytes = Quiet @ Check[iATReadFile[p], $Failed];
      If[! ByteArrayQ[bytes], Return["Unreadable", Module]];
      If[AssociationQ[man],
        key = If[StringQ[udbRoot], iATBackupKey[p, udbRoot], Missing[]];
        h = Lookup[man["Map"], key, Missing[]];
        If[! StringQ[h], Return["NotInBackup", Module]];
        If[h =!= iATSha256Hex[bytes], Return["ChangedSinceBackup", Module]]];
      If[dry, Return["WouldEncrypt", Module]];
      info0 = {FileByteCount[p], FileDate[p, "Modification"]};
      w = SourceVaultAtRestWriteBytes[p, bytes, it["Class"], "DeletePlaintext" -> False];
      If[FailureQ[w], Return["WriteFailed:" <> ToString[w[[1]]], Module]];
      If[{FileByteCount[p], FileDate[p, "Modification"]} === info0 && Quiet @ Check[iATReadFile[p], $Failed] === bytes,
        If[iATDeleteRetry[p], "Encrypted", "EncryptedPlainNotDeleted"],
        Quiet @ DeleteFile[sve]; "PlainChangedDuringMigration"],
    eE,
      dec = With[{b = Quiet @ Check[iATReadFile[sve], $Failed]},
        If[ByteArrayQ[b], iATDecodeSVEF[b, SourceVaultAtRestStoreOf[p]["LogicalPath"]], iATFail["AtRestReadFailed", ""]]];
      If[FailureQ[dec], "EncryptedInvalid:" <> ToString[dec[[1]]], "AlreadyEncrypted"],
    True, "Vanished"]];

iATRunId[] := DateString[TimeZoneConvert[Now, 0], {"Year", "Month", "Day", "-", "Hour", "Minute", "Second"}] <> "Z-" <> StringTake[CreateUUID[], 6];

iATScopeClasses[cls_] := Module[{c = Replace[cls, All :> Keys[$SourceVaultClassPrivacyRegistry]]},
  If[StringQ[c], c = {c}];
  If[! ListQ[c] || ! SubsetQ[Keys[$SourceVaultClassPrivacyRegistry], c], $Failed, c]];

Options[SourceVaultMigrateToEncrypted] = {"Classes" -> All, "DryRun" -> True, "MaxFiles" -> Infinity,
  "BackupManifest" -> Automatic, "BackupRoot" -> "D:\\SourceVaultBackup", "RequireBackup" -> True, "AllowScript" -> False};
SourceVaultMigrateToEncrypted[OptionsPattern[]] := Module[
  {dry, classes, items, groups, notReady, man, udbRoot, runId, journal, results, en, maint, counts, leaks, n},
  dry = TrueQ[OptionValue["DryRun"]];
  classes = iATScopeClasses[OptionValue["Classes"]];
  If[classes === $Failed, Return[iATFail["UnknownClass", "分類表に無い分類が指定されています。"]]];
  If[! dry && ! TrueQ[$Notebooks] && ! TrueQ[OptionValue["AllowScript"]] && NBAccess`$NBCredentialBackend =!= "Memory",
    Return[iATFail["RunInFrontEnd", "本番の移行は所有者の FE のノートブックで評価してください。"]]];
  items = SortBy[Select[First[iATItems[]], MemberQ[classes, #Class] &], #Path &];
  n = OptionValue["MaxFiles"];
  If[IntegerQ[n] && n >= 0, items = Take[items, UpTo[n]]];
  groups = Union[$SourceVaultClassPrivacyRegistry[#]["KeyGroup"] & /@ classes];
  notReady = Select[groups, ! SourceVaultAtRestReadyQ[#] &];
  If[! dry && notReady =!= {},
    Return[iATFail["AtRestNotReady", "準備 (鍵・紙の回復・訓練) が済んでいない組があります: " <> StringRiffle[notReady, ", "]]]];
  udbRoot = iATUdbRoot[];
  man = If[TrueQ[OptionValue["RequireBackup"]], iATLoadBackup[OptionValue["BackupManifest"], OptionValue["BackupRoot"]], None];
  If[FailureQ[man], Return[man]];
  runId = iATRunId[];
  journal = FileNameJoin[{iATLocalStateDir[], "atrest", "migration", runId <> If[dry, "-dryrun", ""] <> ".jsonl"}];
  If[! dry,
    maint = iATBeginMaintenance[runId, <|"Kind" -> "MigrateToEncrypted", "Classes" -> classes|>];
    If[FailureQ[maint], Return[maint]];
    en = SourceVaultAtRestSetEnforced[groups, "Mode" -> "Add"];
    If[FailureQ[en], iATEndMaintenance[runId]; Return[en]]];
  results = WithCleanup[
    Map[Function[it, With[{r = iATMigrateOne[it, man, dry, runId, udbRoot]},
        iATJournal[journal, <|"At" -> iATNowIso[], "Class" -> it["Class"], "Store" -> it["Store"], "Path" -> it["Path"], "Result" -> r|>];
        <|"Class" -> it["Class"], "Result" -> r|>]], items],
    If[! dry, iATEndMaintenance[runId]]];
  counts = GroupBy[results, #Class &, Counts[#[[All, "Result"]]] &];
  leaks = Count[First[iATItems[]], _?(#Class === "WebReport" && StringMatchQ[ToLowerCase[FileNameTake[#Path]], ___ ~~ ".pdf"] &&
      ! StringStartsQ[FileNameTake[#Path], "f-"] &)];
  <|"Status" -> If[dry, "DryRun", "Done"], "RunId" -> runId, "Classes" -> classes, "Items" -> Length[items],
    "Counts" -> counts, "Totals" -> Counts[results[[All, "Result"]]],
    "Backup" -> If[AssociationQ[man], KeyTake[man, {"Stamp", "Entries", "Relevant", "SelfHashOK"}], "NotRequired"],
    "EnforcedGroups" -> If[dry, Missing["DryRun"], en["EnforcedGroups"]],
    "Flags" -> <|"MigrationProtectsCloudHistory" -> False, "EventsNotMigrated" -> True, "FilenameLeaks" -> leaks, "GCPaused" -> True|>,
    "Next" -> If[dry,
      "結果を確かめてから \"DryRun\" -> False で本番を行います。NotInBackup・ChangedSinceBackup は移しません (バックアップを取り直すか、所有者が判断)。",
      "アプリの経路 (Cerezo・Zelkova・course) で読めることを確かめ、SourceVaultAtRestVerifyMigration で照合してください。Dropbox の版の履歴と削除済みには平文が残るので、Dropbox の web で消してください。"]|>];

(* 移行後の照合: 暗号文を復号し、平文の SHA-256 をバックアップの目録と比べる (件数だけ) *)
Options[SourceVaultAtRestVerifyMigration] = {"Classes" -> All, "BackupManifest" -> Automatic, "BackupRoot" -> "D:\\SourceVaultBackup", "RequireBackup" -> True};
SourceVaultAtRestVerifyMigration[OptionsPattern[]] := Module[{classes, items, man, udbRoot, res},
  classes = iATScopeClasses[OptionValue["Classes"]];
  If[classes === $Failed, Return[iATFail["UnknownClass", "分類表に無い分類が指定されています。"]]];
  man = If[TrueQ[OptionValue["RequireBackup"]], iATLoadBackup[OptionValue["BackupManifest"], OptionValue["BackupRoot"]], None];
  If[FailureQ[man], Return[man]];
  udbRoot = iATUdbRoot[];
  items = Select[First[iATItems[]], MemberQ[classes, #Class] &];
  res = Map[Function[it, it["Class"] -> Which[
      it["Plain"] && it["Encrypted"], "Both",
      it["Plain"], "StillPlaintext",
      True, With[{b = SourceVaultAtRestReadBytes[it["Path"]]},
        Which[
          FailureQ[b], "Unreadable:" <> ToString[b[[1]]],
          ! AssociationQ[man], "Readable",
          True, With[{h = Lookup[man["Map"], If[StringQ[udbRoot], iATBackupKey[it["Path"], udbRoot], Missing[]], Missing[]]},
            Which[! StringQ[h], "NotInBackup", h === iATSha256Hex[b], "MatchesBackup", True, "DiffersFromBackup"]]]]]],
    items];
  <|"Status" -> "Verified", "Items" -> Length[items],
    "Counts" -> GroupBy[res, First -> Last, Counts], "Totals" -> Counts[res[[All, 2]]],
    "Backup" -> If[AssociationQ[man], KeyTake[man, {"Stamp", "SelfHashOK"}], "NotRequired"]|>];

(* 元に戻す: 暗号文を復号して平文に戻す (バイト一致)。移す組の強制も外す。既定は試し。 *)
Options[SourceVaultDecryptStoreToPlaintext] = {"Classes" -> All, "DryRun" -> True, "Unenforce" -> True, "AllowScript" -> False};
SourceVaultDecryptStoreToPlaintext[OptionsPattern[]] := Module[{dry, classes, items, groups, fullGroups, runId, journal, maint, results},
  dry = TrueQ[OptionValue["DryRun"]];
  classes = iATScopeClasses[OptionValue["Classes"]];
  If[classes === $Failed, Return[iATFail["UnknownClass", "分類表に無い分類が指定されています。"]]];
  If[! dry && ! TrueQ[$Notebooks] && ! TrueQ[OptionValue["AllowScript"]] && NBAccess`$NBCredentialBackend =!= "Memory",
    Return[iATFail["RunInFrontEnd", "平文に戻す作業は所有者の FE のノートブックで評価してください。"]]];
  items = SortBy[Select[First[iATItems[]], MemberQ[classes, #Class] && #Encrypted &], #Path &];
  groups = Union[$SourceVaultClassPrivacyRegistry[#]["KeyGroup"] & /@ classes];
  (* 組の全部の分類が範囲に入っているときだけ、その組の強制を外す *)
  fullGroups = Select[groups, SubsetQ[classes, Keys[Select[$SourceVaultClassPrivacyRegistry, Function[e, e["KeyGroup"] === #]]]] &];
  runId = iATRunId[];
  journal = FileNameJoin[{iATLocalStateDir[], "atrest", "migration", runId <> "-decrypt" <> If[dry, "-dryrun", ""] <> ".jsonl"}];
  If[! dry,
    maint = iATBeginMaintenance[runId, <|"Kind" -> "DecryptToPlaintext", "Classes" -> classes|>];
    If[FailureQ[maint], Return[maint]];
    If[TrueQ[OptionValue["Unenforce"]] && fullGroups =!= {},
      With[{r = SourceVaultAtRestSetEnforced[fullGroups, "Mode" -> "Remove"]}, If[FailureQ[r], iATEndMaintenance[runId]; Return[r]]]]];
  results = WithCleanup[
    Map[Function[it, Module[{p = it["Path"], b, r},
        b = SourceVaultAtRestReadBytes[p];
        r = Which[
          it["Plain"], With[{pl = Quiet @ Check[iATReadFile[p], $Failed]},
            Which[FailureQ[b] || ! ByteArrayQ[pl], "Unreadable", b === pl, If[dry, "WouldRemoveDuplicateSve", Quiet @ DeleteFile[p <> ".sve"]; "RemovedDuplicateSve"], True, "BothDiffer"]],
          FailureQ[b], "Unreadable:" <> ToString[b[[1]]],
          dry, "WouldDecrypt",
          iATAtomicWrite[p, b] === $Failed, "WriteFailed",
          Quiet @ Check[iATReadFile[p], $Failed] =!= b, "VerifyFailed",
          True, Quiet @ DeleteFile[p <> ".sve"]; "Decrypted"];
        iATJournal[journal, <|"At" -> iATNowIso[], "Class" -> it["Class"], "Path" -> p, "Result" -> r|>];
        <|"Class" -> it["Class"], "Result" -> r|>]], items],
    If[! dry, iATEndMaintenance[runId]]];
  <|"Status" -> If[dry, "DryRun", "Done"], "RunId" -> runId, "Items" -> Length[items],
    "Counts" -> GroupBy[results, #Class &, Counts[#[[All, "Result"]]] &], "Totals" -> Counts[results[[All, "Result"]]],
    "Unenforced" -> If[dry || ! TrueQ[OptionValue["Unenforce"]], {}, fullGroups]|>];

(* ------------------------------------------------------------
   鍵の交代の後の書き直しと、古い版の鍵の破棄 (2026-11-27、文書 13 の 12.4 節・14 章)
   ------------------------------------------------------------ *)
(* 見出しだけを読む (本体は読まない、MAC も確かめない。数えるためだけ): <|Scheme, KeyGroup, KeyVersion|> | $Failed *)
iATSveHeader[sve_String] := Module[{s, pre = $Failed, hb = $Failed, hlen, h, v2, ver},
  s = Quiet @ Check[OpenRead[sve, BinaryFormat -> True], $Failed];
  If[Head[s] =!= InputStream, Return[$Failed]];
  WithCleanup[
    pre = Quiet @ ReadByteArray[s, 10];
    If[ByteArrayQ[pre] && Length[pre] === 10 && MemberQ[{$iATMagic, $iATMagic2}, pre[[1 ;; 6]]],
      hlen = iATReadU32[pre, 7];
      If[0 < hlen < 10^6, hb = Quiet @ ReadByteArray[s, hlen]]],
    Close[s]];
  If[! ByteArrayQ[hb], Return[$Failed]];
  h = Quiet @ Check[ImportByteArray[hb, "RawJSON"], $Failed];
  If[! AssociationQ[h], Return[$Failed]];
  v2 = pre[[1 ;; 6]] === $iATMagic2;
  ver = If[v2, Lookup[h, "KeyVersion", Null],
    With[{c = StringCases[ToString[Lookup[h, "EncKeyRef", ""]], StartOfString ~~ "SourceVault:dek:v" ~~ d : DigitCharacter .. ~~ ":" :> FromDigits[d]]},
      If[c === {}, Null, First[c]]]];
  <|"Scheme" -> If[v2, "svef2", "svef1"], "KeyGroup" -> Lookup[h, "KeyGroup", Null], "KeyVersion" -> ver|>];

(* 暗号化したファイルの版ごとの件数: <|{組, 版} -> 件数|> と、見出しを読めなかった件数 *)
iATVersionUsage[] := Module[{items = Select[First[iATItems[]], #Encrypted &], hs},
  hs = iATSveHeader[#Path <> ".sve"] & /@ items;
  <|"Usage" -> Counts[{#KeyGroup, #KeyVersion} & /@ Select[hs, AssociationQ]], "Unreadable" -> Count[hs, $Failed], "Files" -> Length[items]|>];

Options[SourceVaultAtRestReencryptStore] = {"Classes" -> All, "DryRun" -> True, "MaxFiles" -> 500, "AllowScript" -> False};
SourceVaultAtRestReencryptStore[OptionsPattern[]] := Module[
  {dry = TrueQ[OptionValue["DryRun"]], classes, items, groups, cur, notReady, runId, journal, maint, results, done = 0, n = OptionValue["MaxFiles"],
   hs, need, uncovered},
  classes = iATScopeClasses[OptionValue["Classes"]];
  If[classes === $Failed, Return[iATFail["UnknownClass", "分類表に無い分類が指定されています。"]]];
  If[! dry && ! TrueQ[$Notebooks] && ! TrueQ[OptionValue["AllowScript"]] && NBAccess`$NBCredentialBackend =!= "Memory",
    Return[iATFail["RunInFrontEnd", "書き直しの本番は所有者の FE のノートブックで評価してください。"]]];
  items = SortBy[Select[First[iATItems[]], MemberQ[classes, #Class] && #Encrypted &], #Path &];
  groups = Union[$SourceVaultClassPrivacyRegistry[#]["KeyGroup"] & /@ classes];
  cur = Association[# -> iATGroupState[#] & /@ groups];
  notReady = Select[groups, ! TrueQ[cur[#]["Ready"]] &];
  If[! dry && notReady =!= {},
    Return[iATFail["AtRestNotReady", "今の版の準備 (訓練の合格・公開鍵の裏付け) が済んでいない組があります: " <> StringRiffle[notReady, ", "] <>
      "。鍵の交代の後なら、先に SourceVaultRecoveryDrill[] を済ませてください。"]]];
  hs = Association[# -> iATSveHeader[#["Path"] <> ".sve"] & /@ items];
  (* 古い版が PRF で守る版 (v2) のファイルを書き直すには、その版を読むための解錠が要る (v1 は鍵ストアの古い鍵で読める) *)
  need = Union[Cases[Values[hs], h_Association /; h["Scheme"] === "svef2" && KeyExistsQ[cur, h["KeyGroup"]] &&
      h["KeyVersion"] =!= cur[h["KeyGroup"]]["Version"] :> {h["KeyGroup"], h["KeyVersion"]}]];
  uncovered = Select[need, ! (AssociationQ[$iATLease] && Head[Lookup[$iATLease["Keys"], Key[#], None]] === PrivateKey) &];
  If[! dry && uncovered =!= {},
    Return[iATFail["AtRestLocked", "古い版がセキュリティキーで守る版 (SVEF v2) の暗号文を書き直すには、その版を読む解錠が要ります: " <>
      StringRiffle[(#[[1]] <> " 版 " <> ToString[#[[2]]]) & /@ uncovered, ", "] <> "。SourceVaultAtRestUnlock[] で解錠してから、もう一度評価してください。",
      <|"Versions" -> uncovered|>]]];
  runId = iATRunId[];
  journal = FileNameJoin[{iATLocalStateDir[], "atrest", "migration", runId <> "-reencrypt" <> If[dry, "-dryrun", ""] <> ".jsonl"}];
  If[! dry,
    maint = iATBeginMaintenance[runId, <|"Kind" -> "ReencryptStore", "Classes" -> classes|>];
    If[FailureQ[maint], Return[maint]]];
  results = WithCleanup[
    Map[Function[it, Module[{h = hs[it], g = $SourceVaultClassPrivacyRegistry[it["Class"]]["KeyGroup"], r},
        r = Which[
          ! AssociationQ[h], "HeaderUnreadable",
          h["KeyVersion"] === cur[g]["Version"], "Current",
          dry, "WouldReencrypt",
          IntegerQ[n] && done >= n, "Deferred",
          True, done++;
            With[{x = SourceVaultAtRestReencryptFile[it["Path"]]}, If[FailureQ[x], "Failed:" <> ToString[x[[1]]], x["Status"]]]];
        If[! dry && ! MemberQ[{"Current", "Deferred"}, r],
          iATJournal[journal, <|"At" -> iATNowIso[], "Class" -> it["Class"], "Path" -> it["Path"], "From" -> If[AssociationQ[h], h["KeyVersion"], Null], "Result" -> r|>]];
        <|"KeyGroup" -> g, "From" -> If[AssociationQ[h], h["KeyVersion"], Null], "Result" -> r|>]], items],
    If[! dry, iATEndMaintenance[runId]]];
  <|"Status" -> If[dry, "DryRun", "Done"], "RunId" -> runId, "Items" -> Length[items], "Reencrypted" -> Count[results, KeyValuePattern["Result" -> "Reencrypted"]],
    "CurrentVersions" -> Association[# -> cur[#]["Version"] & /@ groups],
    "NeedsUnlock" -> (uncovered =!= {}),
    "Totals" -> Counts[results[[All, "Result"]]],
    "ByGroupFromVersion" -> GroupBy[results, #KeyGroup &, Counts[#[[All, "From"]]] &],
    "Remaining" -> Count[results, KeyValuePattern["Result" -> ("WouldReencrypt" | "Deferred" | _?(StringStartsQ[#, "Failed"] &))]],
    "Next" -> Which[
      dry, "件数を確かめてから \"DryRun\" -> False で書き直します (\"MaxFiles\" ずつ。Remaining が 0 になるまで繰り返す)。",
      Count[results, KeyValuePattern["Result" -> "Deferred"]] > 0, "まだ残りがあります。同じ呼び出しを繰り返してください。",
      True, "書き直しが済みました。SourceVaultAtRestUnlock[] で解錠し、SourceVaultAtRestVerifyMigration[] で照合してから、SourceVaultAtRestPurgeRetiredKeys[] (試し) で古い版の鍵を外せるか確かめてください。"]|>];
SourceVaultAtRestReencryptStore[___] := iATFail["BadArguments", "SourceVaultAtRestReencryptStore[] か、\"DryRun\" などのオプションを渡してください。"];

(* 古い版の鍵の破棄 (取り消せない)。外せるのは退役した版のうち、使う暗号文が 1 件も無い版だけ。
   1 台目: 確認の窓 + 所有者の鍵の PIN つきの署名で、鍵ストアと台帳 (紙の回復の包みを含む) から外し、台帳の PurgedVersions に署名つきで記録する。
   2 台目: 台帳の PurgedVersions の署名を確かめて、この機の鍵ストアに残る鍵を外す (新しいタッチは要らない)。 *)
iATPurgeLine[g_String, v_Integer] := g <> "|" <> ToString[v];
iATPurgeRecordValidQ[p_Association] := Length[DownValues[SourceVault`SourceVaultOwnerKeyVerifyAssertion]] > 0 &&
  AssociationQ[Lookup[p, "Endorsement", Null]] && StringQ[Lookup[p["Endorsement"], "Payload", Null]] &&
  StringStartsQ[p["Endorsement"]["Payload"], $iATProofPrefix <> "atrest-purge\n"] &&
  MemberQ[StringSplit[p["Endorsement"]["Payload"], "\n"], iATPurgeLine[ToString @ p["KeyGroup"], p["KeyVersion"]]] &&
  TrueQ[Quiet @ Check[SourceVault`SourceVaultOwnerKeyVerifyAssertion[p["Endorsement"]["Payload"], p["Endorsement"]["Signature"],
    "RequireUV" -> True, "AllowStates" -> {"Active", "Retired"}]["Valid"], False]];
iATRefsLocalQ[refs_Association] := AnyTrue[Select[Values[refs], StringQ], NBAccess`NBKeyMaterialExistsQ];

(* ファイルを持たない暗号文の組 (nbcell・nbindex) の古い版を外す裏付け (2026-12-09 所有者の決定「外す道を作る」。文書 16 の 11.17 節)。
   その版で書いた暗号文はノートブックのセルや索引の断片にあり、ここ (保管先のファイルの見出し) では数えられない。そこで呼び出し側
   (SourceVaultNBEncPurgeOldKeys) が 2 つのフォルダのノートブックと索引のファイルを版ごとに数えて "InlineUsage" で渡す:
     <|組 -> <|"Complete" -> True, "Usage" -> <|版 (整数か数字の文字列) -> 数|>, "CheckedAtUnix" -> 数えた時刻, "Notes" -> {確認の窓に出す文}|>|>
   外してよいのは、数え終わっていて (Complete。読めない印 "Unknown" も無い)、数えてから $iATInlineUsageMaxAge 秒以内で、その版の数が 0 のときだけ。
   渡されなければ、今までどおり外さない *)
If[! NumericQ[$iATInlineUsageMaxAge], $iATInlineUsageMaxAge = 600];
iATInlineUses[u_Association, v_Integer] := Lookup[u, v, Lookup[u, IntegerString[v], 0]];
iATInlineVerdict[g_String, v_Integer, inl_] := Module[{e = If[AssociationQ[inl], Lookup[inl, g, None], None], t, n},
  t = If[AssociationQ[e], Lookup[e, "CheckedAtUnix", None], None];
  Which[
    ! AssociationQ[e], <|"InlineUses" -> Missing["NotCounted"], "InlineReason" -> "NotCounted"|>,
    ! TrueQ[Lookup[e, "Complete", False]] || ! AssociationQ[Lookup[e, "Usage", None]] || Lookup[e["Usage"], "Unknown", 0] =!= 0,
      <|"InlineUses" -> Missing["Incomplete"], "InlineReason" -> "Incomplete"|>,
    ! (NumericQ[t] && 0 <= UnixTime[] - t <= $iATInlineUsageMaxAge), <|"InlineUses" -> Missing["Stale"], "InlineReason" -> "Stale"|>,
    True,
      n = iATInlineUses[e["Usage"], v];
      Which[
        ! (IntegerQ[n] && n >= 0), <|"InlineUses" -> Missing["Incomplete"], "InlineReason" -> "Incomplete"|>,
        n === 0, <|"InlineUses" -> 0, "InlineReason" -> "NotUsed"|>,
        True, <|"InlineUses" -> n, "InlineReason" -> "InUse"|>]]];
iATInlineNotes[inl_, gs_List] := If[! AssociationQ[inl], {},
  Join @@ (Replace[Lookup[Replace[Lookup[inl, #, <||>], Except[_Association] -> <||>], "Notes", {}], Except[{___String}] -> {}] & /@ gs)];
(* 外した版の鍵を、解錠の期間 (SourceVaultAtRestUnlock) と読むときの解錠のメモリからも消す。今の版の鍵はそのまま *)
iATForgetPurged[pairs_List] := (
  If[AssociationQ[$iATLease] && AssociationQ[Lookup[$iATLease, "Keys", None]], $iATLease["Keys"] = KeyDrop[$iATLease["Keys"], pairs]];
  Scan[Function[g, If[AssociationQ[Lookup[$iATReadUnlocks, g, None]] && AssociationQ[Lookup[$iATReadUnlocks[g], "Keys", None]],
      $iATReadUnlocks[g, "Keys"] = KeyDrop[$iATReadUnlocks[g]["Keys"], pairs]]], Union[First /@ pairs]];);

Options[SourceVaultAtRestPurgeRetiredKeys] = {"DryRun" -> True, "Groups" -> Automatic, "InlineUsage" -> None};
SourceVaultAtRestPurgeRetiredKeys[OptionsPattern[]] := Module[
  {dry = TrueQ[OptionValue["DryRun"]], inl = OptionValue["InlineUsage"], rd, ring, groups, use, plan, purgeable, stale, payload, sig, newRing,
   done = {}, staleDone = {}, inlineKept, notes},
  rd = iATReadKeyring[]; If[FailureQ[rd], Return[rd]];
  If[rd["Status"] =!= "OK", Return[iATFail["KeyringUnverified", "鍵の台帳を検証できません。"]]];
  ring = rd["Ring"];
  groups = Replace[OptionValue["Groups"], Automatic :> Keys[Lookup[ring, "KeyGroups", <||>]]];
  If[StringQ[groups], groups = {groups}];
  use = iATVersionUsage[];
  plan = Flatten[Function[g, Module[{e = ring["KeyGroups", g], cur},
      cur = iATGroupState[g];
      Function[ks, With[{nfiles = Lookup[use["Usage"], Key[{g, ks["Version"]}], 0], iq = iATInlineGroupQ[g]},
          With[{iv = If[iq, iATInlineVerdict[g, ks["Version"], inl], <||>]},
            Join[<|"KeyGroup" -> g, "KeyVersion" -> ks["Version"], "Scheme" -> ks["Scheme"], "Files" -> nfiles,
              "KeysOnThisMachine" -> iATRefsLocalQ[ks["Refs"]], "Refs" -> ks["Refs"],
              (* 2026-12-04: ファイルを持たない暗号文の組 (nbcell・nbindex) は、暗号文がノートブックのセルや索引の断片にあり、
                 上の数 (保管先のファイル) に入らない。0 件に見えても、その版で書いたセルが残っていうる。
                 2026-12-09: 呼び出し側が数えた結果 ("InlineUsage") で、その版の数が 0 と分かったときだけ外す *)
              "Inline" -> iq,
              (* 外してよいのは: 使う暗号文が 0 件 (ファイルを持たない組は、数えた結果で 0)、見出しを読めないファイルが無い (ファイルの組)、今の版の準備が済んでいる *)
              "Purgeable" -> (If[iq, iv["InlineReason"] === "NotUsed", nfiles === 0 && use["Unreadable"] === 0] && TrueQ[cur["Ready"]])|>, iv]]]] /@
        Rest[iATEntryKeySets[e]]]] /@
    Select[groups, AssociationQ[Lookup[Lookup[ring, "KeyGroups", <||>], #, None]] &], 1];
  purgeable = Select[plan, #Purgeable &];
  inlineKept = Count[plan, KeyValuePattern[{"Inline" -> True, "Purgeable" -> False}]];
  (* 別の機で外した版で、この機の鍵ストアに鍵が残っているもの *)
  stale = Select[Lookup[ring, "PurgedVersions", {}], AssociationQ[#] && AssociationQ[Lookup[#, "Refs", Null]] && iATRefsLocalQ[#["Refs"]] &];
  If[dry,
    Return[<|"Status" -> "DryRun", "Versions" -> (KeyDrop[#, "Refs"] & /@ plan), "Purgeable" -> Length[purgeable],
      "StaleOnThisMachine" -> Length[stale], "UnreadableHeaders" -> use["Unreadable"],
      "InlineKept" -> inlineKept,
      "Next" -> If[purgeable === {} && stale === {}, "外せる版はありません (まだ使う暗号文があるか、今の版の準備が済んでいません)。",
        "\"DryRun\" -> False で外します。取り消せません (確認の窓と、セキュリティキーのタッチ + PIN)。"] <>
        If[inlineKept > 0,
          " ノートブックのセル・索引の組 (nbcell・nbindex) の古い版は、その版で書いたセルや索引がどこにも残っていないと数えてからでないと外せません。" <>
            "SourceVaultNBEncPurgeOldKeys[] (2 つのフォルダのノートブックと索引を版ごとに数え、バックアップを確かめてから外す) を使います。", ""]|>]];
  If[! iATInteractiveQ[], Return[iATFail["NoFrontEnd", "鍵の破棄は FE のノートブックで評価してください。"]]];
  (* この機に残る、別の機で外した版の鍵: 記録の署名を確かめてから外す *)
  Scan[Function[p, If[iATPurgeRecordValidQ[p],
      Scan[Quiet @ NBAccess`NBDeleteCredentialKey[#] &, Select[Values[p["Refs"]], StringQ]];
      AppendTo[staleDone, <|"KeyGroup" -> p["KeyGroup"], "KeyVersion" -> p["KeyVersion"]|>]]], stale];
  If[purgeable =!= {},
    If[! iATOwnerKeyQ[] || Length[DownValues[SourceVault`OwnerKeyPrivate`iSVOKSignProof]] === 0,
      Return[iATFail["OwnerKeyModuleAbsent", "SourceVault_ownerkey.wl が読み込まれていません。"]]];
    (* ファイルを持たない組の版を外すときは、数えた側の説明 (どこを数えたか・外すと何が読めなくなるか) も窓に出す *)
    notes = iATInlineNotes[inl, Union[Lookup[Select[purgeable, #Inline &], "KeyGroup", {}]]];
    If[! iATAsk["Purge", "次の古い版の鍵を、この機の鍵ストアと台帳 (紙の回復の包みを含む) から外します。取り消せません。\n\n" <>
        StringRiffle[(#KeyGroup <> " 版 " <> ToString[#KeyVersion] <> " (" <> #Scheme <> ")") & /@ purgeable, "\n"] <>
        "\n\nこれらの版の暗号文は、保管先に 1 件も残っていません。Dropbox の版の履歴と D: のバックアップにある古い暗号文は、外した後は読めなくなります。" <>
        If[notes === {}, "", "\n\n" <> StringRiffle[notes, "\n\n"]] <>
        "\n\n「進める」を押し、PIN を入れてキーに触れてください。"],
      Return[iATFail["OwnerCancelled", "取り消しました。何も外していません。"]]];
    payload = $iATProofPrefix <> StringRiffle[Join[{"atrest-purge", iATMachine[], iATNonce[]}, iATPurgeLine[#KeyGroup, #KeyVersion] & /@ purgeable], "\n"];
    sig = SourceVault`OwnerKeyPrivate`iSVOKSignProof[payload, "required"];
    If[MatchQ[sig, _Failure], Return[sig]];
    newRing = ring;
    Scan[Function[pv, Module[{g = pv["KeyGroup"]},
        newRing["KeyGroups", g, "Retired"] = Select[Lookup[newRing["KeyGroups", g], "Retired", {}], #["KeyVersion"] =!= pv["KeyVersion"] &];
        newRing["PurgedVersions"] = Append[Lookup[newRing, "PurgedVersions", {}],
          <|"KeyGroup" -> g, "KeyVersion" -> pv["KeyVersion"], "Scheme" -> pv["Scheme"], "Refs" -> pv["Refs"],
            "PurgedAt" -> iATNowIso[], "PurgedOn" -> iATMachine[],
            "Endorsement" -> <|"Payload" -> payload, "Signature" -> sig["Signature"], "KeyName" -> sig["KeyName"]|>|>]]], purgeable];
    newRing = iATWriteKeyring[newRing];
    If[FailureQ[newRing], Return[newRing]];
    (* 台帳から外せたら、この機の鍵ストアからも外す *)
    Scan[Function[pv, Scan[Quiet @ NBAccess`NBDeleteCredentialKey[#] &, Select[Values[pv["Refs"]], StringQ]];
        AppendTo[done, <|"KeyGroup" -> pv["KeyGroup"], "KeyVersion" -> pv["KeyVersion"]|>]], purgeable];
    (* 解錠の期間のメモリに残る、外した版の秘密鍵も消す (2026-12-09) *)
    iATForgetPurged[{#KeyGroup, #KeyVersion} & /@ done]];
  <|"Status" -> "Purged", "Purged" -> done, "StaleRemoved" -> staleDone,
    "Kept" -> (KeyTake[#, {"KeyGroup", "KeyVersion", "Files", "InlineUses", "InlineReason"}] & /@ Select[plan, ! #Purgeable &]),
    "Next" -> "もう 1 台の機でも SourceVaultAtRestPurgeRetiredKeys[\"DryRun\" -> False] を評価してください (その機に残る鍵を外します。タッチは要りません)。Dropbox の版の履歴と D: のバックアップには古い暗号文と古い台帳が残ります。"|>];
SourceVaultAtRestPurgeRetiredKeys[___] := iATFail["BadArguments", "SourceVaultAtRestPurgeRetiredKeys[] か、\"DryRun\" などのオプションを渡してください。"];

(* ------------------------------------------------------------
   表示用の平文 (2026-11-14、比較レビュー 5 章の 6 を受けて)
   暗号化したデータを OS の閲覧ソフトで開くには平文のファイルが要る。Dropbox の外 (LocalState/atrest/view) に置き、
   $SourceVaultAtRestViewTTL 秒 (既定 30 分) を過ぎたら次の呼び出しで消す。開いたままで消せないものは次に回す。
   ------------------------------------------------------------ *)
If[! NumericQ[$SourceVaultAtRestViewTTL], $SourceVaultAtRestViewTTL = 1800];
iATViewRoot[] := FileNameJoin[{iATLocalStateDir[], "atrest", "view"}];

SourceVaultAtRestSweepViewFiles[] := Module[{root = iATViewRoot[], now = AbsoluteTime[], files, old, deleted = 0, locked = 0},
  If[! DirectoryQ[root], Return[<|"Deleted" -> 0, "Locked" -> 0, "Remaining" -> 0|>]];
  files = Select[FileNames["*", root, Infinity], ! DirectoryQ[#] &];
  old = Select[files, TrueQ[Quiet @ Check[now - AbsoluteTime[FileDate[#, "Modification"]] > $SourceVaultAtRestViewTTL, False]] &];
  Scan[If[TrueQ[Quiet @ Check[DeleteFile[#]; True, False]], deleted++, locked++] &, old];
  Scan[Quiet @ If[DirectoryQ[#] && FileNames["*", #, Infinity] === {}, DeleteDirectory[#]] &, Select[FileNames["*", root], DirectoryQ]];
  <|"Deleted" -> deleted, "Locked" -> locked, "Remaining" -> Length[files] - deleted|>];

SourceVaultAtRestViewFile[bytes_ByteArray, name_String] := Module[{dir, safe, p},
  SourceVaultAtRestSweepViewFiles[];
  dir = FileNameJoin[{iATViewRoot[], StringTake[CreateUUID[], 8]}]; iATEnsureDir[dir];
  safe = StringReplace[FileNameTake[name], Except[WordCharacter | "." | "-" | "_"] -> "_"];
  If[safe === "", safe = "view.bin"];
  p = FileNameJoin[{dir, safe}];
  If[iATWriteBytesFile[p, bytes] === $Failed, Return[iATFail["ViewWriteFailed", "表示用のファイルを書けませんでした。"]]];
  p];

(* ------------------------------------------------------------
   本文以外に残る平文の一覧 (件数だけ。2026-11-14、比較レビュー 5 章の 6 を受けて)
   ------------------------------------------------------------ *)
SourceVaultAtRestResidualInventory[] := Module[{pv = iATRootValue["PrivateVault"], ls = iATRootValue["LocalState"], core, base, wr, cnt, files, out = <||>},
  core = Quiet @ Check[SourceVault`SourceVaultCoreRoot[], $Failed];
  base = Which[StringQ[pv], pv, StringQ[core], core, True, Missing[]];
  cnt[d_] := If[StringQ[d] && DirectoryQ[d], Length[Select[FileNames["*", d, Infinity], ! DirectoryQ[#] &]], 0];
  wr = If[StringQ[base], FileNameJoin[{DirectoryName[base], "webreports"}], Missing[]];
  out["PrivateVaultMaterialized"] = If[StringQ[base], cnt[FileNameJoin[{base, "materialized"}]], 0];
  out["LocalStateMaterialized"] = If[StringQ[ls], cnt[FileNameJoin[{ls, "materialized"}]], 0];
  out["ViewFiles"] = cnt[iATViewRoot[]];
  out["CourseTempFiles"] = cnt[FileNameJoin[{$TemporaryDirectory, "svcourse-submissions"}]];
  files = If[StringQ[wr] && DirectoryQ[wr], Select[FileNames["*", wr, Infinity], ! DirectoryQ[#] && ! StringContainsQ[FileNameTake[#], ".tmp."] &], {}];
  out["WebReportsPlainFiles"] = Count[files, f_ /; ! StringEndsQ[f, ".sve"]];
  out["WebReportsIdNamedPDFs"] = Count[files, f_ /; StringMatchQ[ToLowerCase[FileNameTake[f]], ___ ~~ (".pdf" | ".pdf.sve")] && ! StringStartsQ[FileNameTake[f], "f-"]];
  out["AnonymizeConfigFiles"] = If[StringQ[base] && DirectoryQ[FileNameJoin[{base, "config"}]],
    Count[FileNames["*", FileNameJoin[{base, "config"}], Infinity], f_ /; ! DirectoryQ[f] && StringContainsQ[f, "anonymize-"]], 0];
  out["EventsWithStudentToken"] = If[Length[DownValues[SourceVault`CorePrivate`iAllEventFiles]] > 0,
    Count[SourceVault`CorePrivate`iAllEventFiles[], f_ /; With[{s = Quiet @ Check[ReadString[f], ""]}, StringQ[s] && StringContainsQ[s, "student:"]]],
    Missing["CoreNotLoaded"]];
  out["NotChecked"] = {"検索の索引・KB", "LLM の呼び出しの記録 (llmlog)", "来歴の spool", "SystemDoctor の診断", "On Work のノートブックと Excel"};
  out["ManualSteps"] = {"Dropbox の版の履歴と削除済みのファイルに平文が残る (Dropbox の web で消す)",
    "D: のバックアップは平文 (BitLocker で守る。意図どおり)"};
  out];

(* ------------------------------------------------------------
   NBAccess の承認の対象 (モデルが書いたコードから呼ぶと承認を求める)
   ------------------------------------------------------------ *)
Quiet @ Check[
  NBAccess`NBRegisterApprovalHeads[{"SourceVaultCreateRecoveryKey", "SourceVaultRecoverKeys", "SourceVaultRecoveryDrill",
    "SourceVaultEnsureClassKey", "SourceVaultAtRestSetup", "SourceVaultAtRestDeleteFile",
    "SourceVaultRotateClassKey", "SourceVaultAtRestReencryptFile",
    "SourceVaultMigrateToEncrypted", "SourceVaultDecryptStoreToPlaintext", "SourceVaultAtRestSetEnforced", "SourceVaultAtRestEndMaintenance",
    (* 2026-11-27 (Y4): 鍵の交代・解錠 (この FE のカーネルが段 1 を読めるようになる)・書き直し・破棄 *)
    "SourceVaultRotateClassKeyPRF", "SourceVaultAtRestUnlock", "SourceVaultAtRestReencryptStore", "SourceVaultAtRestPurgeRetiredKeys",
    (* 2026-12-18: 後から登録した所有者の鍵を、既存の版の受取人に足す *)
    "SourceVaultAtRestAddOwnerKey",
    (* 任意のパスの暗号文を復号して返す / 書く / 平文の表示用ファイルを作る口。
       SourceVault の中からの呼び出しは承認の対象外 (関所はモデルの提案コードだけを見る) *)
    "SourceVaultAtRestReadBytes", "SourceVaultAtRestWriteBytes", "SourceVaultAtRestViewFile",
    (* 2026-12-04 (文書 16 の Inc1): ファイルを持たない暗号文 (ノートブックのセル・索引の断片) を復号して返す口 *)
    "SourceVaultAtRestDecodeBytes"}];
  NBAccess`NBRegisterApprovalSetSymbols[{"$SourceVaultAtRestEnforce", "$SourceVaultClassPrivacyRegistry",
    "$SourceVaultKeyGroups", "$SourceVaultStoreAccessLevels", "$SourceVaultAtRestRecoveryCodeSink", "$SourceVaultAtRestViewTTL"}],
  Null];

(* ------------------------------------------------------------
   privacy の契約 (SourceVault_privacy.wl の宣言の表。手本は SourceVault_maildb.wl の iSVMDRegisterPrivacyContracts)
   2026-11-18: このモジュールの公開記号は、学生・成績の保管先 (snapshots・blobs・exercises/exams・coursereports・webreports) と
   鍵の台帳・鍵ストアに届く。戻り値に何が載るかを 1 つずつ読んで分けた。
   Internal + NoDataFlow = 戻り値は設定値・真偽・状態・件数・理由のコード・版の番号だけ。復号した中身、平文の鍵、紙の回復キー、
   保管先から拾ったファイル名は載らない (理由を 1 つずつ書く。理由の無い宣言は監査が落とす)。
   Private + Head = 戻り値に私的なデータが載る 2 つ (復号したバイト列を返す SourceVaultAtRestReadBytes と、保管先のファイル名を返す
   SourceVaultAtRestFileNames)。出口は NBAccess の機密ヘッド表への登録だけにする (2026-11-18 所有者の決定。
   SourceVaultMailSnapshotDecryptBody と同じ扱い)。本体は透かしを記録しない: core の snapshot・blob と course の読み出しが
   1 件ごとにここを通るので、ここで記録すると FE では 1 件ごとに FE との往復が増え、FE の無いカーネルでは透かしが上がったままになる。
   透かしの記録は、これを呼ぶ側の公開関数の出口が受け持つ (course は iEXExitApply)。core の SourceVaultLoadImmutableSnapshot と
   SourceVaultReadBlob は今は記録を通らない。ここで記録する形 (Result) に替えるなら、FE での遅れを測ってから別の変更にする。
   privacy 層が無い環境 (このモジュールだけを読む単体の試験など) では何もしない。
   ------------------------------------------------------------ *)
$iATPrivateHeads = {
  (* 見出しの PL は分類表の値 (今は 0.98 まで)。表に無い分類は 1.0 とみなすので、ヘッド表には 1.0 で載せる *)
  {"SourceVaultAtRestReadBytes", 1.0, "path の .sve を検証して復号したバイト列 (.sve が無ければ平文のバイト列) をそのまま返す。"},
  {"SourceVaultAtRestFileNames", 1.0, "保管先のフォルダにあるファイルの名前を返す。webreports や答案のスキャンには、学籍番号を含む名前がある。"},
  (* 2026-12-04 (文書 16 の Inc1) *)
  {"SourceVaultAtRestDecodeBytes", 1.0, "呼び出し側が渡した暗号文 (ノートブックのセル・索引の断片) を検証して復号したバイト列を、Results にそのまま載せて返す。"}};

iATRegisterPrivacyContracts[] := Quiet @ Check[
  If[Length[DownValues[SourceVault`SourceVaultRegisterPrivacyContract]] > 0,
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Private", "Exit" -> "Head", "Sources" -> {"atrest"}, "Module" -> "SourceVault_atrest.wl", "Note" -> Last[#]|>] &,
      $iATPrivateHeads];
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Internal", "Module" -> "SourceVault_atrest.wl", "NoDataFlow" -> Last[#]|>] &,
      {(* 設定値 *)
       {"$SourceVaultClassPrivacyRegistry", "設定値。分類の名前 → PL・出どころ・鍵の組・区分・決めた日の表で、学生や成績のデータは入らない。"},
       {"$SourceVaultKeyGroups", "設定値。鍵の組の名前 → 段と区分。鍵は入らない。"},
       {"$SourceVaultStoreAccessLevels", "設定値。保管先の名前・根のフォルダ・AccessLevel の上書き (既定は Automatic)。"},
       {"$SourceVaultAtRestEnforce", "設定値。暗号化を強制する鍵の組の名前の一覧。"},
       {"$SourceVaultAtRestRecoveryCodeSink", "試験専用の設定値。値は受け口の関数で、紙の回復キーではない。Memory の鍵ストアのときだけ呼ばれ、本番の鍵ストアでは使われない。"},
       {"$SourceVaultAtRestViewTTL", "設定値。表示用の平文のファイルを残す秒数。"},
       (* 2026-12-23 *)
       {"$SourceVaultAtRestExemptClasses", "設定値。暗号化しないと決めた分類の名前 → 区分・出どころ・決めた日・決めた人の表で、学生や成績のデータは入らない。"},
       {"SourceVaultAtRestExemptClassQ", "分類の名前を 2 つの表で引いて、真偽だけを返す。保管先は読まない。"},
       (* 分類表・保管先・段 (ファイルを読まない) *)
       {"SourceVaultAtRestClassInfo", "分類表を引くだけ。分類の名前に対する PL・出どころ・鍵の組・段を返し、保管先は読まない。"},
       {"SourceVaultAtRestTier", "数値 2 つから段 (1 / 2 / 3) を求める計算だけ。"},
       {"SourceVaultAtRestStoreOf", "呼び出し側が渡したパスの文字列と保管先の根から、保管先の名前・根・AccessLevel・相対パスを求める。ファイルは読まず、返すパスは渡されたパスの言い換えだけ。"},
       {"SourceVaultAtRestClassOfPath", "呼び出し側が渡したパスの位置から分類の名前を求める。ファイルは読まない。"},
       {"SourceVaultAtRestShouldEncryptQ", "分類表・台帳の強制の組・作業のロックを見て、真偽だけを返す。"},
       {"SourceVaultAtRestFileExistsQ", "平文か .sve があるかの真偽だけを返す。中身は読まない。"},
       (* 台帳・鍵・紙の回復 (平文の鍵と回復キーは戻り値に出ない) *)
       {"SourceVaultAtRestKeyring", "台帳 (svkeyring.json) の中身を返す。回復の公開鍵で包んだ鍵、紙の回復キーから導いた鍵で包んだ回復の秘密鍵、公開鍵、鍵の指紋と名前、機の名前、世代、MAC だけで、平文の鍵・紙の回復キー・学生や成績のデータは無い (台帳は Dropbox に平文で置く前提のファイル)。"},
       {"SourceVaultAtRestStatus", "台帳の世代と下限、写しの検証の結果、紙の回復の鍵 ID と日時、鍵の組ごとの版・準備・確かさ、機の名前を返す。鍵、包んだ鍵、回復キー、学生や成績のデータは載らない。"},
       {"SourceVaultAtRestReadyQ", "台帳と鍵の指紋を確かめて、真偽だけを返す。"},
       {"SourceVaultEnsureClassKey", "鍵を鍵ストアに作り、紙の回復の公開鍵で包んで台帳に記録する。返すのは状態・鍵の組の名前・段だけで、鍵は戻り値に出ない。"},
       {"SourceVaultRotateClassKey", "新しい版の鍵を鍵ストアに作って台帳に記録する。返すのは状態・鍵の組の名前・版の番号だけで、鍵は戻り値に出ない。"},
       (* 2026-11-27 (Y4) *)
       {"SourceVaultRotateClassKeyPRF", "新しい版の組の鍵を作り、所有者の鍵の PRF と紙の回復の公開鍵で包んで台帳に記録する。返すのは状態・組ごとの版・受取人の鍵の名前・台帳の世代だけで、鍵・PRF の値・組の秘密は戻り値に出ない。保管先のデータは読まない。"},
       (* 2026-12-18 *)
       {"SourceVaultAtRestAddOwnerKey", "既存の版の秘密を所有者の鍵の PRF でほどき、別の所有者の鍵の PRF で包み直して台帳の受取人に足す。返すのは状態・鍵の名前・足した組と版の番号・足せなかった版と理由のタグ・ほどくのに使った鍵の名前・台帳の世代だけで、秘密・PRF の値・組の鍵は戻り値に出ない。保管先のデータは読まない。"},
       {"SourceVaultAtRestUnlock", "組の秘密鍵をほどいてこのカーネルのメモリに置き、状態・組の名前・版の数・方式・鍵の名前・期限・ほどけなかった版の理由だけを返す。秘密鍵と PRF の値は戻り値に出ない。保管先のデータは読まない (読むのは呼び出し側の読み出しの関数で、その出口は SourceVaultAtRestReadBytes の機密ヘッド)。"},
       {"SourceVaultAtRestLock", "メモリの組の秘密鍵を消し、ノートブックの解錠 (復号したセルの中身を持つ期間) も閉じ、検索のために復号した索引も捨てる。返すのは状態・開いていたかの真偽・閉じたノートブックの数・消えた保留の中身の数・索引を捨てたかの真偽だけ。"},
       (* 2026-12-04: 尋ねられずに断った読み出しの記録と、評価の中の区切り *)
       {"SourceVaultAtRestRefusalMark", "断った読み出しの通し番号 (整数) だけを返す。保管先は読まない。"},
       {"SourceVaultAtRestRefusalsSince", "断った読み出しの件数・鍵の組の名前・区分の名前・分類の名前ごとの件数・理由のタグだけを返す。パス・中身・鍵は持たない。保管先は読まない。"},
       {"SourceVaultAtRestCanAskQ", "今の評価が問い合わせの窓を出せる種類かどうかの真偽だけを返す。保管先は読まない。"},
       {"SourceVaultAtRestWithReadScope", "渡された式を評価して、その値をそのまま返す囲い。自分では保管先を読まない。値の PL は、式の中で呼ばれた関数の契約 (Private + Head) と評価の透かしが決める。この関数が足すのは、中で解錠した組・取り消した組の名前だけ。読むときの解錠の範囲を狭めるだけで、広げない。"},
       {"SourceVaultAtRestReencryptStore", "暗号文を復号して今の版で書き直す。返すのは件数・組と版ごとの件数・理由のコードだけで、復号した中身・パス・ファイル名は戻り値に出ない (パスは LocalState の日誌だけ)。"},
       {"SourceVaultAtRestPurgeRetiredKeys", "使われていない古い版の鍵を鍵ストアと台帳から外し、組の名前・版の番号・件数・理由だけを返す。鍵は戻り値に出ない。保管先のファイルは見出し (組・版) だけを読む。ノートブックのセル・索引の組は、呼び出し側が渡した版ごとの数 (\"InlineUsage\") で決め、その説明の文を確認の窓に出すだけ。"},
       {"SourceVaultAtRestSetup", "台帳の MAC 鍵・紙の回復キー・鍵の組の鍵を用意する。返すのは状態、作った鍵の組の名前、準備の真偽だけ。回復キーは保存しない FE の窓 (Memory の鍵ストアの試験では受け口) にだけ出る。"},
       {"SourceVaultCreateRecoveryKey", "紙の回復キーは保存しない FE の窓 (Memory の鍵ストアの試験では受け口) にだけ出し、ファイルにも戻り値にも書かない。返すのは状態・鍵 ID・台帳の世代だけ。"},
       {"SourceVaultRecoveryDrill", "紙の回復キーは伏せ字の窓で受け取り、鍵の指紋の照合にだけ使う。返すのは合否・鍵 ID・確かめた鍵の数・日時 (失敗のときは鍵の名前ごとの状態) だけ。"},
       {"SourceVaultRecoverKeys", "紙の回復キーは伏せ字の窓で受け取り、台帳の鍵をこの機の鍵ストアに戻す。返すのは状態と件数だけで、鍵は戻り値に出ない。"},
       {"SourceVaultAtRestSetEnforced", "台帳の強制の組を書き換える。返すのは状態と鍵の組の名前の一覧だけ。"},
       {"SourceVaultAtRestEndMaintenance", "移行の作業のロックを外す。返すのは状態 (断るときは、ロックを置いた機の名前と時刻) だけ。"},
       (* 書く・移す・消す (中身は戻り値に出ない) *)
       {"SourceVaultAtRestWriteBytes", "呼び出し側が渡したバイト列を暗号化して書く。返すのは状態・段・鍵の組・鍵の版・バイト数だけで、中身は戻り値に出ない。"},
       {"SourceVaultAtRestReencryptFile", "1 件を復号して今の版の鍵で書き直す。返すのは状態と版の番号だけで、中身は戻り値に出ない。"},
       (* 2026-12-04 (文書 16 の Inc1) *)
       {"SourceVaultAtRestEncodeBytes", "呼び出し側が渡したバイト列を暗号化し、暗号文・その SHA-256・鍵の組・版・公開鍵の指紋・方式・段・長さだけを返す。平文とファイルの鍵は戻り値に出ない。保管先は読まない。"},
       {"SourceVaultAtRestVerifyBytes", "呼び出し側が渡した暗号文の MAC と論理パスを確かめ、平文の見出し (鍵の組・版・方式・段・PL・分類の名前・長さ・時刻) と暗号文の SHA-256 だけを返す。復号しない。"},
       {"SourceVaultAtRestDeleteFile", "平文と .sve を消し、真偽だけを返す。"},
       {"SourceVaultMigrateToEncrypted", "保管先の平文を読んで暗号化するが、返すのは分類ごとの件数・理由のコード・作業の ID・バックアップの目録の件数だけ。パスとハッシュは LocalState の日誌にだけ書く。"},
       {"SourceVaultAtRestVerifyMigration", "暗号文を復号して SHA-256 をバックアップの目録と比べるが、返すのは分類ごとの件数だけ。復号した中身・パス・ハッシュは戻り値に出ない。"},
       {"SourceVaultDecryptStoreToPlaintext", "暗号文を復号して平文のファイルに戻す (元に戻す道具)。返すのは分類ごとの件数と、強制を外した鍵の組の名前だけ。"},
       (* 件数の集計・表示用のファイル *)
       {"SourceVaultAtRestInventory", "保管先を走査して、分類ごとの件数・バイト数・段・鍵の組・強制の有無だけを返す (パスやハッシュは出さない)。"},
       {"SourceVaultAtRestResidualInventory", "残っている平文の件数だけを数えて返す (ファイル名や中身は返さない)。添える一覧は固定の文言。"},
       {"SourceVaultAtRestSweepViewFiles", "期限を過ぎた表示用のファイルを消し、件数だけを返す。"},
       {"SourceVaultAtRestViewFile", "呼び出し側が渡したバイト列を、Dropbox の外の期限つきの置き場に書いてパスを返す。保管先は読まない。パスは乱数のフォルダ名と、呼び出し側が渡した名前 (記号を置き換えたもの) だけでできている。"}}]],
  Null];
iATRegisterPrivacyContracts[];

(* 機密を生むヘッドの表 (NBAccess)。claudecode は、セルの入力や提案コードがこの名前を使っているかで機密の印を決める。
   契約 (Private + Head) と同じ表から作るので、足したときに登録が漏れない。NBAccess.wl が無いカーネル (service など) では何もしない。 *)
iATRegisterConfidentialHeads[] := Quiet @ Check[
  If[Length[DownValues[NBAccess`NBRegisterConfidentialHead]] > 0,
    Scan[NBAccess`NBRegisterConfidentialHead[#[[1]], #[[2]]] &, $iATPrivateHeads]],
  Null];
iATRegisterConfidentialHeads[];

End[];
EndPackage[];
