## 概要
パッケージ: SourceVault_atrest (https://github.com/transreal/SourceVault_atrest)。コンテキストは `SourceVault``。依存は NBAccess、NBAccess_crypto、SourceVault_crypto、SourceVault_core。これらを先に読み込んでおく。段 1 の鍵を PRF (セキュリティキー) で守る機能には SourceVault_ownerkey も要る。
学生・成績などを保存時に暗号化する。段 (Tier) ごとに扱いを変える。
読み込み: `Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_atrest.wl"]]`
設計: 計画は 2026-11-14 に所有者が承認した。PRF で守る版 (SVEF v2) は 2026-11-27 に所有者が決めた。

段 (Tier)
- 1: PL >= 0.95。多要素認証が必須。鍵は暫定で SystemCredential に置く (SVEF v1)。`SourceVaultRotateClassKeyPRF` でセキュリティキーの PRF で守る版 (SVEF v2) に交代させる。古い暗号文は `SourceVaultAtRestReencryptStore` で書き直し、古い鍵は `SourceVaultAtRestPurgeRetiredKeys` で外す。
- 2: AL < PL < 0.95。SystemCredential の鍵で暗号化する。AL は保管先の AccessLevel。
- 3: PL <= AL。平文でよい。

鍵
- SVEF v1: 鍵の組 (KeyGroup) の版ごとに enc (AES-256-CBC) と mac (HMAC-SHA256) を 1 組持つ。
- KeyRef は `"SourceVault:dek:v<版>:<group>:enc"` と `":mac"`。作るのは 1 度だけ (CreateOnly)。版は 1 から始まり、交代のたびに増える。古い版は台帳の Retired に残る。
- 台帳 svkeyring.json は PrivateVault/keyring と LocalState/keyring の 2 か所に置く。世代つきで MAC つき (MAC 鍵は `"SourceVault:keyring:mac:v1"`)。
- 台帳には受取人 (OSCredential = 機ごとの鍵ストア / Recovery = 紙の回復 / PRF = 所有者の鍵) と鍵の指紋、強制の組 (EnforcedGroups)、破棄した版 (PurgedVersions) を記録する。
- 世代の下限を LocalState/atrest/keyring.floor.json に MAC つきで覚える。これより古い台帳は使わない (KeyringRollback)。

PRF で守る版 (SVEF v2、Scheme "svef2")
- 鍵の組の版ごとに RSA-3072 の組の鍵を作る。公開鍵は台帳に置き、書き手は公開鍵と MAC 鍵だけで書ける (ファイルごとの 32 バイトの鍵 DEK を OAEP で包む)。書くのにセキュリティキーも解錠も要らない。
- 組の秘密鍵は版ごとの 32 バイトの秘密 S で包んで台帳に置く。S は受取人ごとに包む: PRF (所有者の鍵ごと、タッチ + PIN) と紙の回復の公開鍵。
- 改ざんの検出は SystemCredential の MAC 鍵。MAC 鍵は S で包んだ写しも台帳に置き、解錠した機に無ければ取り込む。
- 公開鍵は所有者の鍵の PIN つきの署名 (Endorsements) で裏付ける。書き手は署名の無い公開鍵を使わない (署名の検証に SourceVault_ownerkey が要る)。
- 読むには解錠が要る。組の秘密鍵は FE のカーネルのメモリにだけ置く。service や -script のカーネルには渡さない (委任はしない)。

解錠の 2 つの道
- まとまった解錠 `SourceVaultAtRestUnlock[]`: 最長 7200 秒、使わない 1800 秒で終わる。期限が来た解錠は、次に読むのを待たず、60 秒ごとの後始末のタスク (FE のみ) が閉じてメモリの秘密鍵を消す (時刻だけを見る。画面ロック・スリープの確認は読むときに行う)。
- 読むときの問い合わせ: 解錠していない組の v2 の暗号文を FE の通常の評価で読むと、「この組を、この評価の間だけ解錠して読むか」を尋ねる。進めると PIN + タッチでその組の鍵だけをほどく。有効なのは今の評価 (In の番号) の中だけで、使わない 60 秒・最長 600 秒で閉じる。割り込みの評価 (Dynamic、既定の Button、ScheduledTask、LLM の tick) や FE の無いカーネルでは尋ねず、AtRestLocked / AtRestLeaseExpired になる。取消の後は、同じ評価の中では同じ組を尋ねない (AtRestDeclined)。
- 尋ねられるかは `SourceVaultAtRestCanAskQ[]` で調べる。Method -> "Queued" の Button のように In の番号が進まない評価は `SourceVaultAtRestWithReadScope` で区切る。
- どちらも画面ロックとスリープを 120 秒に 1 回まで確かめ、見つけたら終わる。開閉は LocalState/atrest/unlock.jsonl に記録する。
- 尋ねられずに断った読み出しは、メモリにだけ数えておく (`SourceVaultAtRestRefusalMark` / `SourceVaultAtRestRefusalsSince`)。呼び出し側が、Failure を「データが無い」と取り違えないために使う。

紙の回復 (SVR1)
- 回復の秘密 R は 32 バイトの暗号用乱数。Crockford Base32 の 4 行 + 検査文字 + CHK + QR で印刷する。QR の文字列は `SVR1:<52 文字>:<CHK>`。
- R から包む鍵と MAC 鍵を導き、回復の RSA-3072 の秘密鍵を包んで台帳に置く。
- 分類の鍵、台帳の MAC 鍵、v2 の秘密 S は回復の公開鍵 (OAEP) で包む。R が手元に無くても、新しい鍵を回復の受取人に足せる。
- R はファイルに書かず、戻り値にも出さない。保存しない FE の窓に出して印刷するだけ。
- 入力は FE の伏せ字の窓から行う (CHK の欄は伏せ字にしない)。CHK だけが合わないときは CHK だけを 3 回まで入れ直せる。O は 0、I と L は 1 として読む。

形式 SVEF (ファイルの暗号化)
- 構造: `"SVEF" vv 00 | uint32 hlen | header (正準 JSON) | uint32 clen | ciphertext | HMAC-SHA256 (32 バイト)`。vv は 01 (v1) か 02 (v2)。
- MAC = HMAC(mac 鍵, 前置き 10 バイト ‖ header ‖ uint32 clen ‖ SHA256(ciphertext))
- header に平文のハッシュや学生の情報を入れない。LogicalPath (保管先の根からの相対パス) を MAC で縛る (照合は大文字・小文字を区別しない)。
- header の共通キー: SVEF, Store, LogicalPath, ClassId, KeyGroup, Tier, PL (文字列), PLProvenance, MediaType, MacKeyRef, PlaintextLength, CiphertextLength, CreatedAtUTC。
- v1 のキー: EncKeyRef, KeyFingerprint。v2 のキー: KeyVersion, GroupKeyFingerprint, WrappedDEKB64。
- 鍵の名前は header の値を信じず、鍵の組と版から導いた名前と一致することを確かめる。
- 中身は元のバイト列そのまま (往復でバイト一致)。暗号化したファイルの名前は「元の名前 + .sve」。
- ファイルを持たない暗号文 (Inline の組、nbcell・nbindex) も同じ SVEF の列で、`SourceVaultAtRestEncodeBytes` / `SourceVaultAtRestDecodeBytes` で扱う。

読み手の規則
- .sve があれば優先する。検証に失敗したら Failure を返す。黙って平文に戻らない。
- 平文だけなら平文を読む (LegacyPlaintext を数える)。
- 両方あり平文の方が新しければ SplitBrain の Failure。

保管先と AccessLevel (既定)
- PrivateVault と WebReports は 0.5。LocalState は 0.94。

書き込みの準備 (Ready)
- 今の版の鍵がこの機にあり、指紋が台帳と一致する (v2 は MAC 鍵)。
- 今の版と退役した版がすべて今の紙の受取人を持つ。
- 紙の回復の訓練に合格し、今の版を作った後に `SourceVaultRecoveryDrill` で確かめている。
- v2 はさらに、公開鍵の指紋が台帳と合い、所有者の鍵の署名で裏付けられている。

強制の組
- 有効な強制の組 = `$SourceVaultAtRestEnforce` (このカーネル) ∪ 台帳の EnforcedGroups (全機・service)。
- 台帳が巻き戻された・消えたときは全部の組を強制とみなす。台帳の MAC 鍵が無い機は、台帳の写しに書かれた強制の組を使う。台帳の読み直しは 10 秒に 1 回まで。

暗号化の対象外の分類 (2026-12-23)
- 所有者が「保存時に暗号化しない」と決めた分類は `$SourceVaultAtRestExemptClasses` に置く (卒論関連)。分類表に載っている分類は、ここに書いても暗号化から外れない。判定は `SourceVaultAtRestExemptClassQ`。

Failure の主な tag
- 台帳: KeyringMissing, KeyringInvalid, KeyringRollback, KeyringUnverified, KeyringMacFailed, KeyringNoLocation, KeyringWriteFailed, KeyringVerifyFailed
- 鍵: KeyMissing, KeyUnavailable, KeyFingerprintMismatch, KeyCreateFailed, KeyGroupMissing, UnknownKeyGroup, UsePRFRotation
- SVEF: SVEFBadFormat, SVEFTruncated, SVEFBadHeader, SVEFUnknownKeyGroup, SVEFKeyRefMismatch, SVEFMacMismatch, SVEFPathMismatch, SVEFBadGroupKey, SVEFEncryptFailed, SVEFMacFailed, SVEFDecryptFailed
- 読み書き: SplitBrain, AtRestReadFailed, AtRestWriteFailed, AtRestVerifyFailed, AtRestRenameFailed, AtRestLockUnavailable, ExistingUnverifiable, UnclassifiedClass, NotEncrypted, AtRestNotReady, StoreLocked, ViewWriteFailed
- 解錠: AtRestLocked, AtRestLeaseExpired, AtRestNotInLease, AtRestDeclined, UnlockFailed, NoPRFGroups, BadGroups, BadLeaseLength, BadMethod, BadArguments, OwnerKeyModuleAbsent, OwnerKeyNoKeys, OwnerKeySingle, OwnerKeyMismatch, OwnerCancelled, RecoveryNotDrilled
- 紙の回復: RecoveryKeyExists, RecoveryKeyMissing, RecoveryReplaceNeedsOldPaper, RecoveryReplaceCancelled, RecoveryDrillFailed, RecoverFailed, RecoveryWrapFailed, RecoveryCancelled, RecoveryKeyIdMismatch, RecoveryPrivateKeyTampered, RecoveryDecryptFailed, RecoveryCodeLength, RecoveryCodeInvalid, RecoveryCodeChecksum, RecoveryCodeShape, RecoveryCodeLine
- 移行など: NoFrontEnd, RunInFrontEnd, UnknownClass, BadMode, NotOwner, MaintenanceWriteFailed, BackupMissing, BackupUnreadable, BackupManifestTampered

NBAccess の承認の対象 (モデルが書いたコードから呼ぶと承認を求める)
- SourceVaultCreateRecoveryKey, SourceVaultRecoverKeys, SourceVaultRecoveryDrill, SourceVaultEnsureClassKey, SourceVaultAtRestSetup, SourceVaultAtRestDeleteFile, SourceVaultRotateClassKey, SourceVaultAtRestReencryptFile
- SourceVaultMigrateToEncrypted, SourceVaultDecryptStoreToPlaintext, SourceVaultAtRestSetEnforced, SourceVaultAtRestEndMaintenance
- SourceVaultRotateClassKeyPRF, SourceVaultAtRestUnlock, SourceVaultAtRestReencryptStore, SourceVaultAtRestPurgeRetiredKeys, SourceVaultAtRestAddOwnerKey
- SourceVaultAtRestReadBytes, SourceVaultAtRestWriteBytes, SourceVaultAtRestViewFile (SourceVault の中からの呼び出しは対象外)
- 値の設定に承認が要る記号: $SourceVaultAtRestEnforce, $SourceVaultClassPrivacyRegistry, $SourceVaultKeyGroups, $SourceVaultStoreAccessLevels, $SourceVaultAtRestRecoveryCodeSink, $SourceVaultAtRestViewTTL

privacy の扱い: 戻り値に私的なデータが載る SourceVaultAtRestReadBytes と SourceVaultAtRestFileNames は、NBAccess の機密ヘッド表に PL 1.0 で登録する (契約は Private / Exit "Head")。他の公開記号は Internal (NoDataFlow) で、戻り値に中身・平文の鍵・回復キーは載らない。読んだ結果の透かしの記録は呼ぶ側の公開関数が受け持つ。

## 変数
### $SourceVaultClassPrivacyRegistry
型: Association, 初期値: 下記の分類表
分類 (snapshot の class 名や保管場所の名前) → `<|PL, Provenance, KeyGroup, Category, DecidedAt, DecidedBy|>` の表。2026-11-14 に所有者が決めた。Provenance は "Declared"、DecidedBy は "Owner"。
- grades (PL 0.98): ZelkovaGradeSnapshot, CerezoExamRun, CerezoExamScoreSummary, CerezoFinalGradeReview, ExamGrading, CourseGradebook, CourseSummaryGrades
- pseudonym (PL 0.98): PseudonymMap, AnnotationBinding
- submissions (PL 0.98): CerezoCollectionRun, CerezoCollectionSubmissionVersion, CerezoCollectionCatalog, CerezoGradingProjection, Blob
- roster (PL 0.98): CourseEnrollment, CourseRoster, WebReport
- derived (PL 0.9): AnnotationContent, AnonymizationPlan, CloudTransportResult, DerivedArtifact, DeclassificationPublication

### $SourceVaultAtRestExemptClasses
型: Association, 初期値: 卒論関連の 3 分類
所有者が「保存時に暗号化しない」と決めた分類の表。分類 → `<|Category, Provenance, DecidedAt, DecidedBy|>`。2026-12-23: 卒論関連 (卒論発表会の提出物の run・版・ファイル = ThesisCollectionRun, ThesisCollectionSubmissionVersion, ThesisBlob)。`$SourceVaultClassPrivacyRegistry` に載っている分類は、ここに書いても暗号化から外れない。

### $SourceVaultKeyGroups
型: Association, 初期値: 下記の 5 組 (nbcell・nbindex を加える定義が読み込まれていればそれも含む)
鍵の組 → `<|Tier, Category|>`。鍵の組ごとに enc と mac の鍵を 1 組持つ。
- "grades": Tier 1, 成績・採点
- "pseudonym": Tier 1, 匿名化を戻す対応表
- "submissions": Tier 1, 提出物・採点の投影
- "roster": Tier 1, 名簿・履修者・レポート
- "derived": Tier 2, 匿名化済み・派生
追加の項目 (組の定義に付く):
- "PRFOnly" -> True (nbcell・nbindex): 生まれたときからセキュリティキーで守る版 (SVEF v2) だけを持つ。`SourceVaultRotateClassKeyPRF` で "Groups" に名前を挙げて作る。
- "Inline" -> True (nbcell・nbindex): 暗号文をファイルでなくセルなどに置く。`SourceVaultAtRestEncodeBytes` で扱う。

### $SourceVaultStoreAccessLevels
型: Automatic | List, 初期値: Automatic
保管先の AccessLevel の上書き。Automatic なら PrivateVault・WebReports = 0.5、LocalState = 0.94 を根から求める。上書きするときは `{<|"Store", "Root", "AccessLevel"|>..}`。
例: `$SourceVaultStoreAccessLevels = {<|"Store" -> "PrivateVault", "Root" -> "C:\\pv", "AccessLevel" -> 0.5|>}`

### $SourceVaultAtRestEnforce
型: List, 初期値: {}
このカーネルで暗号化を強制する鍵の組の一覧。移行のときに分類の組ごとに足す。入っている組の分類は、書き手が平文を書かずに SVEF で書く。台帳の EnforcedGroups (全機・service に効く) は SourceVaultAtRestSetEnforced で変える。

### $SourceVaultAtRestRecoveryCodeSink
型: Function | 未設定, 初期値: 未設定
試験専用。`NBAccess`$NBCredentialBackend === "Memory"` のときだけ、紙の回復キーを FE の窓の代わりにこの関数へ渡す。本番では使わない。

### $SourceVaultAtRestViewTTL
型: 数値 (秒), 初期値: 1800
表示用の平文のファイルを残す秒数。

## 分類・段・保管先
### SourceVaultAtRestClassInfo[classId] → Association
分類の PL・出どころ・鍵の組・段を返す。
登録済みは表の項目に `"ClassId"`, `"Registered" -> True`, `"Tier"` を足したもの。
表に無い分類は `<|"ClassId", "Registered" -> False, "PL" -> 1.0, "Provenance" -> "Unknown", "KeyGroup" -> Missing["Unclassified"], "Tier" -> 1|>`。

### SourceVaultAtRestExemptClassQ[classId] → True | False
classId が `$SourceVaultAtRestExemptClasses` にあり、分類表 (`$SourceVaultClassPrivacyRegistry`) には無いとき True。True の分類の blob は SourceVaultCommitBlob が暗号化しない置き場 (openblobs/) に書く。

### SourceVaultAtRestTier[pl, accessLevel] → 1 | 2 | 3
pl >= 0.95 なら 1、pl <= accessLevel なら 3、他は 2。

### SourceVaultAtRestStoreOf[path] → Association
path が属する保管先を `<|"Store", "Root", "AccessLevel", "LogicalPath"|>` で返す。
Store は PrivateVault / WebReports / LocalState / Unknown。Unknown は AccessLevel 0、Root は Missing。
最長一致の根を採る。照合は小文字で行い、LogicalPath は "/" 区切りで元の大文字・小文字を保つ (Unknown の場合は全体を小文字化する)。

### SourceVaultAtRestShouldEncryptQ[path, classId] → True | False
その分類の鍵の組が強制されていて、段が 1 か 2 のとき True。書き手はこれが True なら平文を書かずに SourceVaultAtRestWriteBytes を使う。
- 未登録の分類は False。
- 段 3 は False。
- 他のカーネルが MAINTENANCE.json を持っているときは True。
- それ以外は、鍵の組が強制の組 (このカーネル ∪ 台帳) に入っているかで決まる。

### SourceVaultAtRestClassOfPath[path] → String | Missing
保管先の中の位置から分類を返す (末尾の .sve は無視する)。LocalState・不明な場所は Missing["NotInStore"]、分類表に無いものは Missing["Unclassified"]。
- coursereports/gradebook → CourseGradebook
- coursereports/summarygrades → CourseSummaryGrades
- coursereports/enrollment → CourseEnrollment
- coursereports/rosters → CourseRoster
- exercises/exams の `-grading.wxf` と `-scans/` → ExamGrading
- snapshots/<class>/... → その class 名
- blobs → Blob
- webreports → WebReport

## 台帳・鍵・紙の回復
### SourceVaultAtRestKeyring[] → Association | Failure
台帳 (svkeyring.json) の有効な最新の世代を返す。暗号文と公開情報だけを含む。

### SourceVaultAtRestStatus[] → Association | Failure
台帳・紙の回復・鍵の組ごとの状態・解錠の状態を返す。秘密は含まない。
- "Keyring": Status, Generation, Floor, Copies
- "Recovery": KeyId, CreatedAt, CreatedOn, DrillPassedAt, DrillPassedOn, Replaced (作り直しの回数), ReplacedWithoutOldPaper (古い紙なしの回数)。無ければ "Missing"
- "KeyGroups": 鍵の組ごとに Tier, InKeyring, KeyVersion, Scheme ("svef1" | "svef2"), RetiredVersions, RetiredSharedKeysOnThisMachine (鍵ストアに残る退役した v1 の鍵の数), KeysOnThisMachine, Assurance, Ready, Enforced
- "AssuranceNote": 段 1 の鍵が暫定で SystemCredential にある場合、または退役した v1 の鍵がこの機に残る場合の注意。どちらでもなければ None
- "Lease": `<|"Open" -> True, "Groups", "Method", "KeyName", "OpenedAt", "ExpiresInSeconds", "IdleExpiresInSeconds", "Reads", "ReadUnlocks"|>`。閉じていれば `<|"Open" -> False, "ReadUnlocks"|>`。期限が来ていればここで閉じて Open -> False を返す。残りの秒数は切り上げで、開いている間は 1 以上。見ただけでは使わない時間は延びない。ReadUnlocks は読むときの解錠の一覧 (KeyGroup, OpenedAt, KeyName, Reads, Versions, IdleExpiresInSeconds)
- "EnforcedGroups": 台帳の強制の組
- "EnforcedInThisKernel": `$SourceVaultAtRestEnforce`
- "Maintenance": 作業のロックの情報 (Machine, StartedAt, OwnedByThisKernel) か None
- "Machine": この機の名前

Assurance の値: "OSCredentialTemporary" (暫定) | "PRF" | "OSCredential"。

### SourceVaultEnsureClassKey[group] → Association | Failure
鍵の組の鍵を 1 度だけ作り、紙の回復の公開鍵で包んで台帳に記録する。作ったときは Status が "Created"、台帳にあり鍵も揃っていれば "Exists"。台帳にある組は作り直さない。
- v1 で鍵が無ければ KeyMissing を返し、SourceVaultRecoverKeys を案内する。
- v2 で MAC 鍵が無ければ KeyMissing (SourceVaultAtRestUnlock で解錠すると取り込む)。
- 紙の回復キーが無ければ RecoveryKeyMissing。

### SourceVaultAtRestSetup[] → Association | Failure
台帳の MAC 鍵・紙の回復キー (無ければ作って印刷)・全部の鍵の組の鍵を用意する。
戻り値は `<|"Status" -> "KeysReady", "Created", "Ready", "Next"|>`。
最後に SourceVaultRecoveryDrill[] で訓練に合格するまで、暗号化の書き込みは動かない。

### SourceVaultCreateRecoveryKey[opts]
紙の回復キー (SVR1) を作り、保存しない FE の窓に出して印刷させる。回復キーそのものはファイルに書かず、戻り値にも出さない。既にあれば作らない。FE が必要 (試験の sink を除く)。
→ `<|"Status" -> "Created", "KeyId", "KeyringGeneration", "ReplacedWithoutOldPaper", "Next"|>` | Failure
Options: "Replace" -> False (True で作り直す。古い紙は使えなくなる), "OldCode" -> Automatic (作り直しのとき、古い紙の回復キーの文字列か行の一覧。Automatic なら窓で入力させる), "OldPaperLost" -> False (True なら古い紙なしで作り直す。確認の窓が出る。古い紙が他の人の手にあるおそれがあれば全部の鍵の組を交代させる)
作り直しは Replaced の履歴に残る。台帳の MAC 鍵と既存の鍵の組 (今の版と退役した版) は新しい公開鍵で包み直す。
例: `SourceVaultCreateRecoveryKey["Replace" -> True, "OldPaperLost" -> True]`

### SourceVaultRecoveryDrill[opts]
紙の回復キーを入力させ (FE の伏せ字の窓)、全部の鍵の組の鍵が紙から戻せることを、鍵の指紋の照合で確かめる。v2 の版は、紙から秘密 S に届き、組の秘密鍵が公開鍵と対になることも確かめる。鍵ストアは変えない。合格を台帳に記録する (DrillPassedAt と、組ごとの DrillVerifiedVersion)。
→ `<|"Status" -> "Passed", "KeyId", "KeysChecked", "DrillPassedAt"|>` | Failure (RecoveryDrillFailed。Results, GroupsWithoutRecovery, PRFVersionsNotRecoverable を含む)
Options: "Code" -> Automatic (回復キーの文字列か行の一覧。Automatic なら窓で入力)

### SourceVaultRecoverKeys[opts]
紙の回復キーを入力させ、台帳の鍵をこの機の鍵ストアに戻す。既にある鍵は上書きしない。壊滅的なクラッシュの後や新しい機で使う。v2 の版で戻るのは MAC 鍵 (組の秘密は解錠の道で使う)。衝突が無ければ、この機を OSCredential の受取人に加えて台帳を書き直す。
→ `<|"Status" -> "Recovered" | "RecoveredWithConflicts", "Counts", "Conflicts", "Next"|>` | Failure
Options: "Code" -> Automatic (回復キーの文字列か行の一覧。Automatic なら窓で入力)

### SourceVaultAtRestReadyQ[group] → True | False
その鍵の組が書き込みの準備 (概要の Ready) を満たすとき True。

### SourceVaultRotateClassKey[group] → Association | Failure
v1 の鍵の組の鍵を交代させる。新しい版を作って紙の回復で包み、今の版を Retired に移す。今の版と退役した版の鍵がこの機に揃っている必要がある。既存の暗号文は古い版で読める。訓練に合格した後、SourceVaultAtRestReencryptFile か SourceVaultAtRestReencryptStore で新しい版に書き直す。紙が漏れたおそれがあるときなどに使う。v2 の組は UsePRFRotation の Failure。
→ `<|"Status" -> "Rotated", "KeyGroup", "KeyVersion", "RetiredVersion", "Next"|>`

## 段 1 の鍵の PRF 化と解錠
### SourceVaultRotateClassKeyPRF[opts]
段 1 の鍵の組を、所有者のセキュリティキーで守る新しい版 (SVEF v2) に交代させる。版ごとに RSA-3072 の組の鍵を作り、公開鍵は台帳に置く。秘密鍵は所有者の鍵ごとの PRF と紙の回復キーで包む。使用中の鍵ごとにタッチ + PIN を 1 回ずつ求める (鍵を挿し替える案内が出る)。今の版は退役させ、書き直すまで古い版の暗号文はそのまま読める。失敗・取消のときは台帳を変えず、作った MAC 鍵を消す。FE 専用。事前に紙の回復の訓練の合格が要る。交代の後に SourceVaultRecoveryDrill[] に合格すると、新しい書き込みが新しい版になる (それまで Ready でない)。
表で "PRFOnly" -> True の組 (nbcell・nbindex) は、台帳に無ければ "Groups" に名前を挙げたときにここで作る (版 1 から SVEF v2。戻り値の Created に入る)。
→ `<|"Status" -> "Rotated", "Versions" (組 → 版), "Recipients" (鍵の名前), "KeyringGeneration", "Created", "Next"|>` | Failure
Options: "Groups" -> Automatic (Automatic は台帳にある段 1 の全部の組。組名か一覧), "AllowSingleKey" -> False (所有者の鍵が 1 本だけでも進める。False なら 2 本以上が要る)

### SourceVaultAtRestAddOwnerKey[name, opts]
後から登録した所有者の鍵 name (`SourceVaultOwnerKeyEnroll` で登録簿に足した、使用中の鍵) を、PRF で守る鍵の組の既存の版 (今の版と退役した v2 の版) の受取人に足す。SourceVaultRotateClassKeyPRF は新しい版を作るだけなので、これをしないと、後から登録した鍵では今ある暗号文 (ノートブックのセルと索引の断片を含む) を読めない。暗号文・組の鍵・公開鍵・裏付けの署名は変えないので、書き直しも訓練も要らない。
手順: 確認の窓 → 既に受取人の鍵 (name 以外の使用中の鍵) でタッチ + PIN 1 回 (各版の秘密をほどき、組の秘密鍵が開くことを確かめる) → 確認の窓 → name の鍵でタッチ + 本人確認 1 回 (YubiKey Bio は指紋)。足した包みはその場でほどき直して確かめてから、全部の版を 1 回で台帳に書く。紙の回復キーからは足さない。取消・失敗のときは台帳を変えない。解錠の記録 (atrest/unlock.jsonl) に RecipientAdded を残す。FE 専用 (試験の Memory の鍵ストアを除く)。
→ `<|"Status" -> "Added", "KeyName", "Added" ({<|"KeyGroup", "KeyVersion"|>..}), "NotAdded" ({<|"KeyGroup", "KeyVersion", "Reason"|>..}), "OpenedWith" (ほどくのに使った鍵の名前), "KeyringGeneration", "Next"|>` | 全部の版に足し済みなら `<|"Status" -> "AlreadyRecipient", "KeyName", "Groups", "Versions"|>` | Failure
Options: "Groups" -> Automatic (Automatic は v2 の版を持つ全部の組。組名か一覧)
Failure タグ: `NoFrontEnd`, `OwnerKeyModuleAbsent`, `OwnerKeyNotFound` (使用中の鍵に name が無い), `KeyringUnverified`, `NoPRFGroups`, `BadGroups`, `NoRecipientKey`, `OwnerCancelled`, `OwnerKeyMismatch`, `UnlockFailed`, `WrapVerifyFailed`, `KeyringEntryMissing`, 署名・台帳の書き込みの Failure
NotAdded の Reason: `"OpenerNotARecipient"` (答えた鍵がその版の受取人でない。その版の受取人の鍵でもう一度行う), `"UnwrapFailed"`
例: `SourceVaultOwnerKeyEnroll["bio"]; SourceVaultAtRestAddOwnerKey["bio"]`

### SourceVaultAtRestUnlock[opts]
PRF で守る鍵の組の暗号文を読めるように解錠する。タッチ + PIN を 1 回求め、組の秘密鍵 (今の版と退役した v2 の版) を FE のカーネルのメモリにだけ置く。前の解錠は置き換える。スリープ・画面ロックを見つけたら終わる。期限が来たら 60 秒ごとの後始末のタスクが閉じる。service には渡さない。FE 専用 (試験の Memory の鍵ストアを除く)。返すのは状態だけ。
→ `<|"Status" -> "Unlocked", "Groups", "Versions" (数), "Method", "KeyName", "ExpiresInSeconds", "IdleSeconds", "NotOpened", "MacKeysImported"|>` | Failure
Options: "Groups" -> Automatic (Automatic は v2 の版を持つ全部の組), "MaxSeconds" -> 7200 (上限 7200), "IdleSeconds" -> 1800 (上限 1800), "Method" -> "Key" ("Key" = セキュリティキー | "Paper" = 紙の回復キー), "Code" -> Automatic ("Paper" のときの回復キー。Automatic なら窓で入力)
例: `SourceVaultAtRestUnlock["Groups" -> {"grades"}, "MaxSeconds" -> 1800]`

### SourceVaultAtRestLock[] → Association
まとまった解錠と読むときの解錠をすぐに終え、メモリの秘密鍵を消す。ノートブックの解錠 (SourceVaultNBEncUnlock) も一緒に閉じ、復号したセルの中身をメモリから消す (保存されていない機密セルの中身も、尋ねずに消える)。検索のために復号した索引 (SourceVaultNotebookSearch がメモリに持つもの) も捨てる。nbenc・nbindex が未読み込みなら、その部分は何もしない。
→ `<|"Status" -> "Locked", "WasOpen", "Notebooks" (閉じたノートブックの数), "PendingDropped" (消えた、保存されていない機密セルの数), "IndexClosed" (復号した索引を捨てたか)|>`

### SourceVaultAtRestRefusalMark[] → Integer
このカーネルで「尋ねられずに断った読み出し」の通し番号を返す。処理の前に取り、後で SourceVaultAtRestRefusalsSince に渡す。尋ねられない評価は、Dynamic・既定の Button・ScheduledTask・ClaudeEval が実行する提案コード・FE の無いカーネル。引数を渡すと BadArguments。

### SourceVaultAtRestRefusalsSince[mark] → Association | Failure
mark (SourceVaultAtRestRefusalMark[] の整数) より後に尋ねられずに断った読み出しをまとめて返す。呼び出し側が、結果の空・Missing・Failed を「データが無い」と取り違えないために使う。メモリにだけ持ち、パス・中身・鍵は含まない (直近 400 件)。
→ `<|"Count" (通し番号の差), "KeyGroups", "Categories", "Classes" (分類 → 件数), "Reasons" (理由のタグ → 件数)|>`。mark が整数でなければ BadArguments。
例: `m = SourceVaultAtRestRefusalMark[]; (* 処理 *); SourceVaultAtRestRefusalsSince[m]`

### SourceVaultAtRestCanAskQ[] → True | False
今の評価が「読むときの問い合わせ」(窓 → PIN + タッチ) を出せる評価なら True。FE のセルの評価と Method -> "Queued" の Button は True、Dynamic・既定の Button・ScheduledTask・FE の無いカーネルは False。

### SourceVaultAtRestWithReadScope[expr, opts]
expr を、読むときの解錠の「ひと区切り」として評価する。区切りの外で開いた読むときの解錠は中では使えず (必ず尋ね直す)、中で開いた解錠は出るときに閉じる。Method -> "Queued" の Button のように In の番号が進まない評価から、ひとまとまりの処理を走らせるときに使う (ClaudeEval が、承認された式を実行するとき)。範囲を狭めるだけで、尋ねられない評価を尋ねられるようにはしない。SourceVaultAtRestUnlock[] の解錠は中でもそのまま使える。
→ `<|"Value" -> 値, "Unlocked" -> {組..} (中で所有者が解錠した組), "Declined" -> {組..} (取り消した、またはほどけなかった組)|>`
Options: "Input" -> なし (文字列。問い合わせの窓に「評価中の入力」として出す呼び出し側の説明。240 字まで)

## 段 1 の鍵の書き直しと破棄
### SourceVaultAtRestReencryptStore[opts]
暗号化したファイルのうち今の版でないものを今の版で書き直す (鍵の交代の後)。v1 の古い版は鍵ストアの古い鍵で読め、v2 は公開鍵で書くので解錠は要らない。ただし古い版が v2 のファイルを書き直すには、事前に SourceVaultAtRestUnlock[] の解錠が要る (読むときの解錠は使えない。無ければ AtRestLocked)。本番は FE (Memory の鍵ストアか "AllowScript" -> True は可)。作業中は MAINTENANCE.json で他のカーネルの書き込みを止める。本番は今の版が Ready である必要がある。やり直せる。
→ `<|"Status" -> "DryRun" | "Done", "RunId", "Items", "Reencrypted", "CurrentVersions", "NeedsUnlock", "Totals", "ByGroupFromVersion", "Remaining", "Next"|>` | Failure
Options: "Classes" -> All, "DryRun" -> True, "MaxFiles" -> 500 (1 回に書き直す件数), "AllowScript" -> False
結果コード: Current, WouldReencrypt, Reencrypted, Deferred, HeaderUnreadable, "Failed:<tag>"。Remaining が 0 になるまで繰り返す。

### SourceVaultAtRestPurgeRetiredKeys[opts]
退役した版のうち、使う暗号文が 1 件も残っていない版の鍵を、この機の鍵ストアと台帳 (紙の回復の包みを含む) から外す。取り消せない。外せる条件は、その版のファイルが 0 件、見出しを読めないファイルが無い、今の版が Ready。本番は FE で、確認の窓と所有者の鍵のタッチ + PIN の署名が要る。台帳の PurgedVersions に署名つきで記録する。別の機で外した版の鍵がこの機に残っていれば、署名を確かめてから外す (新しいタッチは不要)。外した版の鍵は解錠の期間のメモリからも消す。
暗号文をファイルでなくセルや索引に置く組 (nbcell・nbindex) の古い版は、ここでは数えられない。"InlineUsage" で数えた結果を渡されたときだけ外す (10 分以内に数え終わり、その版の数が 0 のとき)。ふつうは SourceVaultNBEncPurgeOldKeys が数えてから呼ぶ。
→ 試し: `<|"Status" -> "DryRun", "Versions" (KeyGroup, KeyVersion, Scheme, Files, KeysOnThisMachine, Purgeable), "Purgeable" (数), "StaleOnThisMachine", "UnreadableHeaders", "Next"|>`。本番: `<|"Status" -> "Purged", "Purged", "StaleRemoved", "Kept", "Next"|>` | Failure
Options: "DryRun" -> True, "Groups" -> Automatic (Automatic は台帳の全部の組), "InlineUsage" -> なし (`<|組 -> <|"Complete" -> True, "Usage" -> <|版 -> 数|>, "CheckedAtUnix" -> 数えた時刻, "Notes" -> {確認の窓に出す文}|>|>`。Inline の組の古い版の使用数)
例: `SourceVaultAtRestPurgeRetiredKeys["DryRun" -> False]` (2 台目の機でも実行する)

## 暗号化の読み書き
### SourceVaultAtRestWriteBytes[path, bytes, classId, opts]
bytes (ByteArray) を SVEF で暗号化して `path <> ".sve"` に書く。今の版が v2 なら組の公開鍵で書く (解錠は不要)。手順は次のとおり。
1. ファイルごとのロックを取り、一時ファイルに書く。
2. 読み直して MAC・復号・バイト一致を確かめる。
3. 改名する。
4. 平文の path を消す。

準備ができていなければ Failure を返し、平文には戻らない。移行の作業中は StoreLocked。平文の方が新しければ SplitBrain。既存の暗号文を検証できなければ ExistingUnverifiable で上書きしない。
→ `<|"Status" -> "Encrypted", "Tier", "KeyGroup", "KeyVersion", "Scheme", "Bytes" (長さ), "PlaintextRemains"|>` | Failure
Options: "PL" -> Automatic (数値を渡すと分類表の PL との大きい方を使う), "DeletePlaintext" -> True (書いた後に平文の path を消す), "AllowSplitBrain" -> False (移行の道具用), "OverwriteUnverifiable" -> False (移行の道具用)
例: `SourceVaultAtRestWriteBytes[FileNameJoin[{root, "snapshots", "ZelkovaGradeSnapshot", "a.json"}], ba, "ZelkovaGradeSnapshot"]`

### SourceVaultAtRestReadBytes[path] → ByteArray | Missing["NotFound"] | Failure
path (平文の名前) のデータを返す。`path <> ".sve"` があれば検証して復号する。無ければ平文を読む。
- 検証に失敗したら Failure。
- 平文と .sve の両方があり平文の方が新しければ SplitBrain の Failure。
- v2 で解錠していなければ、FE の通常の評価ではその場で尋ねる。尋ねられない場合や断った場合は AtRestLocked / AtRestLeaseExpired / AtRestDeclined などの Failure (尋ねられずに断った分は RefusalMark で数える)。

### SourceVaultAtRestFileExistsQ[path] → True | False
平文か .sve のどちらかがあれば True。

### SourceVaultAtRestFileNames[pattern, dir, levels] → List
FileNames と同じだが、.sve を外した論理名で返す。平文と暗号文の両方を 1 つにまとめる。一時ファイル (.tmp.) は含めない。levels の既定は 1。

### SourceVaultAtRestDeleteFile[path] → True | False
平文と .sve の両方を消す。

### SourceVaultAtRestReencryptFile[path] → Association | Failure
古い版の鍵で暗号化したファイルを、今の版の鍵で書き直す (中身と PL は同じ)。古い版が v2 なら読むための解錠が要る。
- 今の版なら `<|"Status" -> "Current", "KeyVersion"|>`。
- 書き直したら `<|"Status" -> "Reencrypted", "From", "To"|>`。
- .sve が無ければ NotEncrypted の Failure。

### SourceVaultAtRestViewFile[bytes, name] → String | Failure
暗号化したデータを閲覧ソフトで開くための平文のファイルを、Dropbox の外 (LocalState/atrest/view) に作ってパスを返す。`$SourceVaultAtRestViewTTL` 秒を過ぎたものは次の呼び出しで消す。name は安全な文字だけに置き換える。

### SourceVaultAtRestSweepViewFiles[] → Association
期限を過ぎた表示用の平文のファイルを消す。戻り値は `<|"Deleted", "Locked", "Remaining"|>`。

## ファイルを持たない暗号文 (Inline の組)
### SourceVaultAtRestEncodeBytes[bytes, group, logicalPath, opts]
bytes を鍵の組 group の今の版で暗号化し、SVEF のバイト列を返す (ファイルは書かない)。group は表で "Inline" -> True の組 (nbcell・nbindex)。logicalPath は `"<group>/<名前>"` の形で、MAC で縛る (別の場所の暗号文と入れ替えられない)。段 1 の組は SVEF v2 のときだけ書く。書くのに使うのは公開鍵だけで、キーに触れない。返す前にその場で復号して一致を確かめる。準備ができていなければ Failure (呼び出し側は平文のまま置かない)。
→ `<|"Status", "Bytes" (暗号文), "Digest", "KeyGroup", "KeyVersion", "KeyFingerprint", "Scheme", "Tier", "PlaintextLength"|>` | Failure
Options: "PL" -> Automatic (1.0 とみなす), "PLProvenance" -> "Declared", "ClassId" -> "Inline", "MediaType" (見出しに入れる媒体名)

### SourceVaultAtRestVerifyBytes[bytes, logicalPath] → Association | Failure
EncodeBytes の暗号文の MAC と論理パスを確かめ、平文の見出し (鍵の組・版・方式・段・PL・分類・長さ・作った時刻) を返す。復号しないので解錠は要らない。

### SourceVaultAtRestDecodeBytes[{bytes..}, {logicalPath..}, opts]
EncodeBytes の暗号文をまとめて復号する。v2 は、SourceVaultAtRestUnlock[] の解錠があればそれを使い、無ければ確認の窓を 1 回出して、PIN + タッチ 1 回で、要る組の要る版だけをほどく。ほどいた組の秘密鍵はこの呼び出しの中だけで使い、メモリに残さない。尋ねるのは FE の通常の評価 (セルの評価、Method -> "Queued" の Button) だけで、Dynamic・既定の Button・タスクからは尋ねない。
用途 person-lookup と person-lookup-roster は学生で引く入口のためのもの。窓を出すときだけ、名簿 roster・成績 grades の組も同じ窓に挙げて同じタッチでほどき、その 2 組の鍵だけを読むときの問い合わせと同じ期間 (この評価の中・使わない 60 秒・最長 10 分) 持つ (索引の組 nbindex の鍵は捨てる)。2 時間の解錠やこの評価の読むときの解錠に入っている組、この評価で取り消した組は挙げない。
→ `<|"Status", "Results" (ByteArray か Failure の一覧), "Decoded", "Failed", "Method", "KeyName", "Reasons", "AlsoOpened" (ついでに開いた組の一覧。ふつうは {})|>`
Options: "Purpose" (nbcell-read | nbcell-edit | nbindex-search | nbindex-merge | person-lookup | person-lookup-roster), "Description" (窓に添える呼び出し側の説明), "AskAgain" -> False (True なら、同じ評価の中で取消した後でも尋ね直す。所有者の操作 1 回ごとに呼ぶところで使う)
SourceVaultAtRestDecodeBytes[bytes, logicalPath, opts] は 1 件を復号する (戻り値の形は同じ)。

## 移行・点検
### SourceVaultMigrateToEncrypted[opts]
保管先の学生・成績のファイル (平文) を 1 件ずつ暗号化する。既定は試し ("DryRun" -> True) で、分類ごとの件数と理由のコードだけを返す。
- 本番は FE で行う (Memory の鍵ストアか "AllowScript" -> True なら FE 外でも可)。
- 本番では移す組を台帳の強制 (EnforcedGroups) に入れる。作業中は MAINTENANCE.json で他のカーネルの書き込みを止める。
- 本番で対象の組が準備未了なら AtRestNotReady の Failure。
- 途中で止まってもやり直せる。細目は LocalState/atrest/migration の日誌 (jsonl)。
- 鍵はどこでも消さない。

→ `<|"Status" -> "DryRun" | "Done", "RunId", "Classes", "Items", "Counts", "Totals", "Backup", "EnforcedGroups", "Flags", "Next"|>` | Failure
Options: "Classes" -> All (All か分類名・分類名の一覧), "DryRun" -> True, "MaxFiles" -> Infinity (最大件数), "BackupManifest" -> Automatic (Automatic = BackupRoot の最新の MANIFEST.sha256), "BackupRoot" -> "D:\\SourceVaultBackup", "RequireBackup" -> True (平文の SHA-256 がバックアップの目録と一致するファイルだけを移す), "AllowScript" -> False (FE 以外から本番を行うことを許す)
結果コード: WouldEncrypt, Encrypted, EncryptedPlainNotDeleted, PlainChangedDuringMigration, AlreadyEncrypted, "EncryptedInvalid:<tag>", WouldCleanDuplicate, CleanedDuplicate, DeleteFailed, WouldQuarantineAndEncrypt, "Quarantined+<code>", QuarantineFailed, KeyUnavailable, SplitBrain, BothDiffer, EmptyFile, Unreadable, "WriteFailed:<tag>", Vanished, NotInBackup, ChangedSinceBackup (後の 2 つは移さない)。
Flags は MigrationProtectsCloudHistory -> False, EventsNotMigrated -> True, FilenameLeaks (件数), GCPaused -> True。試しの "EnforcedGroups" は Missing["DryRun"]。
例: `SourceVaultMigrateToEncrypted["Classes" -> {"CourseGradebook"}, "MaxFiles" -> 10]` (試し)
例: `SourceVaultMigrateToEncrypted["DryRun" -> False]` (FE で本番)

### SourceVaultAtRestVerifyMigration[opts]
暗号化したファイルを復号し、平文の SHA-256 をバックアップの目録と比べる。分類ごとの件数だけを返す。v2 の暗号文は事前に解錠しておく。
→ `<|"Status" -> "Verified", "Items", "Counts", "Totals", "Backup"|>` | Failure
件数のコード: MatchesBackup / DiffersFromBackup / NotInBackup / StillPlaintext / Both / "Unreadable:<tag>" / Readable ("RequireBackup" -> False のとき)
Options: "Classes" -> All, "BackupManifest" -> Automatic, "BackupRoot" -> "D:\\SourceVaultBackup", "RequireBackup" -> True

### SourceVaultDecryptStoreToPlaintext[opts]
暗号化したファイルを平文に戻す (バイト一致、元に戻す道具)。既定は試し。本番は FE (Memory の鍵ストアか "AllowScript" -> True は可) で、MAINTENANCE.json を使う。
→ `<|"Status" -> "DryRun" | "Done", "RunId", "Items", "Counts", "Totals", "Unenforced"|>` | Failure
Options: "Classes" -> All, "DryRun" -> True, "Unenforce" -> True (本番で、組の全部の分類が範囲に入る組の台帳の強制を外す), "AllowScript" -> False
結果コード: WouldDecrypt, Decrypted, WouldRemoveDuplicateSve, RemovedDuplicateSve, BothDiffer, Unreadable, "Unreadable:<tag>", WriteFailed, VerifyFailed。

### SourceVaultAtRestSetEnforced[groups, opts]
台帳の EnforcedGroups を変える。groups は List。全部の機と service で、新しい書き込みを暗号化する組が変わる。足す組は準備 (訓練の合格) が要る。
→ `<|"Status" -> "OK", "EnforcedGroups"|>` | Failure
Options: "Mode" -> "Add" ("Add" | "Remove" | "Set")
例: `SourceVaultAtRestSetEnforced[{"grades"}, "Mode" -> "Add"]`

### SourceVaultAtRestEndMaintenance[opts]
移行の作業のロック (MAINTENANCE.json) を外す。別のカーネルが残したロックは "Force" -> True で外す。
→ `<|"Status" -> "Unlocked" | "NotLocked"|>` | Failure (NotOwner)
Options: "Force" -> False

### SourceVaultAtRestInventory[] → Association
学生・成績の保管場所を走査し、分類名 → `<|"Plain", "Encrypted", "Both", "Tmp", "PlainBytes", "EncryptedBytes", "Registered", "KeyGroup", "PL", "Tier", "Enforced"|>` を返す。パスやハッシュは出さない。

### SourceVaultAtRestResidualInventory[] → Association
本文以外に残る平文の件数だけを返す。
- PrivateVaultMaterialized, LocalStateMaterialized, ViewFiles, CourseTempFiles
- WebReportsPlainFiles, WebReportsIdNamedPDFs (学籍番号の名前の PDF)
- AnonymizeConfigFiles
- EventsWithStudentToken (events の `student:`。Core が未読み込みなら Missing["CoreNotLoaded"])
- NotChecked: まだ調べていない場所の一覧
- ManualSteps: 手で消す作業の一覧 (Dropbox の版の履歴と削除済み、D: のバックアップ)

## 運用の流れ
1. `SourceVaultAtRestSetup[]` を実行する。
2. 紙の回復キーを印刷して保管する。
3. `SourceVaultRecoveryDrill[]` に合格する。
4. `SourceVaultMigrateToEncrypted[]` で試す。
5. `SourceVaultMigrateToEncrypted["DryRun" -> False]` を FE で行う。
6. `SourceVaultAtRestVerifyMigration[]` で照合する。
7. Dropbox の版の履歴と削除済みを、Dropbox の web で消す。

段 1 の鍵を PRF に移す流れ (所有者の鍵を 2 本登録しておく):
1. `SourceVaultRotateClassKeyPRF[]` (FE)。
2. `SourceVaultRecoveryDrill[]` に合格する。
3. `SourceVaultAtRestReencryptStore[]` で試し、`"DryRun" -> False` で Remaining が 0 になるまで書き直す。
4. `SourceVaultAtRestUnlock[]` で解錠し、`SourceVaultAtRestVerifyMigration[]` で照合する。
5. `SourceVaultAtRestPurgeRetiredKeys[]` で試し、`"DryRun" -> False` で古い鍵を外す。もう 1 台の機でも実行する。

アプリ側 (書き手・読み手) の書き方:
- 書き手: `If[SourceVaultAtRestShouldEncryptQ[path, cls], SourceVaultAtRestWriteBytes[path, bytes, cls], <平文で書く>]`
- 読み手: `SourceVaultAtRestReadBytes[path]`。Failure を握りつぶさない。
- まとまって段 1 を読む作業は、先に `SourceVaultAtRestUnlock[]` で解錠し、終わったら `SourceVaultAtRestLock[]`。
- 尋ねられない評価 (タスクなど) で読む処理は、前後で `SourceVaultAtRestRefusalMark[]` / `SourceVaultAtRestRefusalsSince[m]` を呼び、断られた読み出しを「データが無い」と取り違えない。
- 一覧: `SourceVaultAtRestFileNames`。存在確認: `SourceVaultAtRestFileExistsQ`。削除: `SourceVaultAtRestDeleteFile`。

新しい機や鍵ストアの喪失の後: 台帳を D: のバックアップか他の機から戻し、`SourceVaultRecoverKeys[]` で紙から鍵を戻す。v2 の組の MAC 鍵は `SourceVaultAtRestUnlock[]` でも取り込める。

確かさ (Assurance): v1 の段 1 の鍵は SystemCredential にあり、同じ Windows 利用者のプロセス (service・MCP のカーネル・エージェントのシェルを含む) が復号できる。防げるのは Dropbox 社・同期先の機・写し (バックアップや版の履歴を除く) からの読み取りまで。v2 に移すと読むのに所有者の鍵 (か紙) が要る。ただし退役した v1 の鍵が鍵ストアに残る間は、その版の暗号文 (書き直す前のもの・写し・版の履歴) は同じ利用者のプロセスが復号できる。

関連パッケージ: NBAccess (https://github.com/transreal/NBAccess)、NBAccess_crypto (https://github.com/transreal/NBAccess_crypto)、SourceVault_crypto (https://github.com/transreal/SourceVault_crypto)、SourceVault_core (https://github.com/transreal/SourceVault_core)、SourceVault_ownerkey (https://github.com/transreal/SourceVault_ownerkey)、SourceVault_privacy (https://github.com/transreal/SourceVault_privacy)、SourceVault_nbenc (https://github.com/transreal/SourceVault_nbenc)、SourceVault_nbindex (https://github.com/transreal/SourceVault_nbindex)。