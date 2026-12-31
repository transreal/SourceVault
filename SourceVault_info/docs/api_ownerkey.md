## 概要
所有者のセキュリティキー (YubiKey など) の登録簿・署名・検証を扱うパッケージ。所有者 ticket の署名を、`SystemCredential` の共有 HMAC 鍵から、セキュリティキー内の秘密鍵 (WebAuthn ES256) に移すための土台である。署名は補助 `svfido.exe` (`webauthn.dll` を呼ぶ) が Windows の窓を出して行い、検証は Wolfram Language だけで公開鍵から行う。秘密鍵はカーネルにも service にも無い。
コンテキストは ``SourceVault` ``、内部実装は ``SourceVault`OwnerKeyPrivate` ``。ファイルは UTF-8。
読み込み: `Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_ownerkey.wl"]]`
依存: [SourceVault_core](https://github.com/transreal/SourceVault_core) が前提 (`SourceVaultRoot["LocalState"]`・`SourceVaultRoot["PrivateVault"]`)。[NBAccess_crypto](https://github.com/transreal/NBAccess_crypto) があれば pin に MAC を付ける (弱結合)。
関連: [SourceVault_autotrigger](https://github.com/transreal/SourceVault_autotrigger) (所有者 ticket の組み立てと署名要求)、[SourceVault_atrest](https://github.com/transreal/SourceVault_atrest) (PRF による解錠)、[SourceVault_privacy](https://github.com/transreal/SourceVault_privacy) (privacy 契約の登録)、[SourceVault_servicemanager](https://github.com/transreal/SourceVault_servicemanager) (service の読み込み状況の確認)、[NBAccess](https://github.com/transreal/NBAccess) (承認の対象の登録)。

## 設計と規約
### 実行環境の制約
`SourceVaultOwnerKeyEnroll`・`Revoke`・`Trust`・`SelfTest` は FE 専用 (`$Notebooks`)。service や `-script` では `Failure["NoFrontEnd", ...]` を返す。`SourceVaultOwnerKeyVerifyAssertion` は読むだけで、キーにも補助にも触れず service でも動く。`SourceVaultOwnerKeyStatus` もキーに触れない。署名は Windows でのみ可能で、1 件ずつ行う。補助の待ち時間の上限は 150 秒 (Windows の窓は svfido 自身が 120 秒で閉じる)。
### 戻り値の規約
失敗は `Failure[tag, <|"MessageTemplate" -> 日本語の説明, ...|>]`。例外は `SourceVaultOwnerKeyVerifyAssertion` で、常に `<|"Valid" -> True|False, "Reason" -> ..., ...|>` の Association を返す。引数の形が誤っていると `Failure["OwnerKeyBadArguments", ...]` を返す。
### 登録簿 (ownerkeys.json)
追記だけの記録 (`Log`) の列。ファイルの欄は `"Format"` (`"SourceVaultOwnerKeys/1"`)・`"RpId"` (`"sourcevault.local"`)・`"Log"`。
- 1 件目は `Genesis` (最初の鍵。その鍵自身の PIN つき署名 `Endorsement` つき)
- 2 件目以降は `Enroll`/`Retire`/`Revoke` で、その時点で使用中の鍵の PIN つき署名 (`Endorsement`) が必須。`Enroll` は新しい鍵自身の署名 (`KeyProof`) も持つ。`Retire`/`Revoke` は対象の鍵自身では承認できない
- 各記録は `Seq` と、1 つ前の記録の digest (`Prev`、先頭は `"genesis"`) を持つ。途中の差し替えや署名なしの追加は検証に落ちる
- 置き場: `<PrivateVault>/keyring/ownerkeys.json` (Dropbox で 2 台目に届く共有の写し) と `<LocalState>/owner-keys/ownerkeys.json` (機ごとの写し)
- 鍵の記録の欄: `"Name"`, `"Fingerprint"` (`"sha256:..."`), `"Scheme"` (`"webauthn-es256"`), `"CredentialId"`, `"X"`, `"Y"`, `"AAGUID"`, `"Attachment"`, `"Uses"` (`{"H1","H2"}`), `"HmacSecret"`
- 鍵の状態: `"Active"` | `"Retired"` | `"Revoked"`
- 登録簿の検証失敗の理由: `"NotARegistry"`, `"BrokenChain"`, `"BadGenesis"`, `"EndorsementMissing"`, `"BadEndorsement"`, `"BadKeyRecord"`, `"DuplicateKey"`, `"BadKeyProof"`, `"BadTarget"`, `"UnknownOp"`, `"BadValue"`, `"Unreadable"`
### pin (機ごと)
`<LocalState>/owner-keys/pin.json`。この機が確かめた登録簿の Genesis の digest・件数 (`Seq`)・先頭の digest (`Head`)。鍵ストアの層があれば機ごとの MAC 鍵 (`"SourceVault:ownerkeys:pin:mac:v1"`) で MAC を付ける。登録簿は「pin と同じ Genesis で、pin の続き」のときだけ使う (巻き戻しと別 Genesis への差し替えを拒む)。続きが進んでいれば pin と機ごとの写しを自動で進める。pin を作るのは最初の登録 (Genesis を作った機) と `SourceVaultOwnerKeyTrust[]` だけ。
### 信頼の状態
- Status: `"Trusted"` | `"NoRegistry"` | `"Untrusted"`
- Untrusted の Reason: `"NoPin"`, `"PinUnreadable"`, `"PinMacKeyUnavailable"`, `"PinMacMismatch"`, `"PinMacUnverifiable"`, `"RegistryMissing"`, `"GenesisMismatch"`, `"Rollback"`, `"RegistryInvalid"`
- SharedCopy (Trusted のとき): `"InSync"`, `"Missing"`, `"Invalid"`, `"Behind"` (共有の写しが遅れている), `"Diverged"` (食い違い。この状態では Enroll を拒む)
### 署名の対象
用途ごとに前置きを分け、別の用途の署名は使い回せない。この 3 種類以外は署名しない。
- `"SourceVaultOwnerTicket/2\n..."` 所有者 ticket (SourceVault_autotrigger が組み立てる)
- `"SourceVaultOwnerKeyLog/1\n..."` 登録簿の記録
- `"SourceVaultOwnerKeyProof/1\n..."` この機での確認 (Trust)・動作確認 (SelfTest)・解錠
### 記録ファイル (<LocalState>/owner-keys/)
`sign-log.jsonl` (署名の用途・UV・結果・鍵の名前・回数)、`counters.json` (鍵ごとの最大の署名回数)、`counter-anomalies.jsonl` (回数が前の値以下の署名。複製の疑い)、`bin/` (コンパイルした svfido)。
ファイルの書き込みは一時ファイル (`<パス>.tmp.<8 桁>`、パスが 255 字を超えるときは同じフォルダの `.tmp.<8 桁>`) → 読み直して一致 → 改名 (断られたら試し直す)。
### 補助 svfido
ソースは `SourceVault_info/resources/svfido/svfido.cs` (パッケージのディレクトリか ``Global`$packageDirectory`` の下)。SHA-256 をパッケージに固定しており (svfido 1.1、prfsign を含む)、合わなければコンパイルしない。.NET Framework 付属の `csc.exe` (Framework64 v4.0.30319) で LocalState にコンパイルする。無いか変わっていれば、署名時に自動でコンパイルし直す。
状態: `"Ready"` | `"NotBuilt"` | `"ExeChanged"` | `"SourceMissing"` | `"SourceMismatch"` | `"NotWindows"` | `"NoLocalState"`
### 守れないこと
同じ Windows 利用者で動くコードは pin と登録簿の両方を書き換えられる。その場合は所有者の鍵が登録簿に無くなるので、次の署名が `UnknownSigner` で落ちる。指紋は `SourceVaultOwnerKeyStatus[]` に出るので、紙に控えた値と見比べる。
### 承認と privacy
`SourceVaultOwnerKeyEnroll`・`Revoke`・`Trust`・`SelfTest`・`HelperBuild` は `NBAccess`NBRegisterApprovalHeads` に登録される (モデルが書いたコードから呼ぶと承認を求める)。全公開関数は privacy 契約で Class `"Internal"`。私的なデータは読まず、扱うのは公開鍵・指紋・鍵の名前・機の名前・時刻・回数だけ。PIN は Windows の窓が受け取り、カーネルには来ない。

## 状態と準備
### SourceVaultOwnerKeyStatus[] → Association
所有者のセキュリティキーの状態を返す。秘密は含まず、キーに触れない。引数を渡すと `Failure["OwnerKeyBadArguments", ...]`。
戻り値のキー:
- `"Machine"`
- `"Helper"`: `<|"Status", "HelperVersion", "ApiVersion", "BuiltAtUTC"|>` (状態により一部のキーは無い)
- `"Registry"`: `<|"Status", "Reason", "Seq", "Method", "ActiveKeys", "Keys", "SharedCopy"|>`。Keys の要素は `<|"Name", "State", "Fingerprint" (短縮形), "Uses", "EnrolledAtUTC", "EnrolledOn"|>`。Untrusted でも検証できる候補があれば Keys を出す (ActiveKeys は 0)
- `"Service"`: `<|"LoadsOwnerKey" -> True | False | Missing["ServiceManagerNotLoaded"|"NoService"|"NoManifest"]|>`
- `"SigningReady"`: True/False
- `"SigningReason"`: `"OK"`, `"RegistryNoRegistry"`, `"RegistryUntrusted"`, `"NoActiveKey"`, `"NoFrontEnd"`, `"Helper<状態>"`, `"ServiceOutdated"`
- `"Signatures24h"`, `"SignaturesFailed24h"`, `"CounterAnomalies"`: Integer
- `"Advice"`: 次にすることの文字列のリスト

### SourceVaultOwnerKeyHelperBuild[] → Association | Failure
固定ハッシュのソースから `svfido.exe` を LocalState にコンパイルし、動くことを確かめる。既にあれば確かめるだけ。キーに触れない。
戻り値: `<|"Status", "HelperVersion", "ApiVersion", "BuiltAtUTC", "SourceSHA256"|>`
Failure タグ: `OwnerKeyHelperUnavailable`, `OwnerKeyHelperSourceMissing`, `OwnerKeyHelperSourceMismatch`, `OwnerKeyHelperNoCompiler`, `OwnerKeyHelperBuildFailed`

## 登録・失効・確認 (FE 専用)
### SourceVaultOwnerKeyEnroll[name, opts]
挿してあるセキュリティキーを所有者の鍵として登録する。name は `[A-Za-z0-9][A-Za-z0-9_-]{0,31}` (例 `"main"`, `"spare"`)。登録簿が無ければ Genesis になり、Trusted なら使用中の鍵の PIN つき署名で追加する。Untrusted なら先に `SourceVaultOwnerKeyTrust[]` が必要。確認の窓の後、Windows の窓で PIN とタッチを求める (最初の鍵は 2 回、2 本目からは 3 回)。同じキーや同じ名前は 2 度登録できない (失効・退役した鍵の名前も再利用不可)。
→ `<|"Status" -> "Enrolled", "Name", "Fingerprint", "ShortFingerprint", "Genesis" -> True|False, "Seq", "ActiveKeys", "Next" -> 次の手順の文|>` | Failure
Options: "Method" -> "YubiKey5" ("YubiKey5" | "SecurityKey"。有効なのは最初の登録時のみで、以後は登録簿の Method を使う。Windows Hello は未対応)
Failure タグ: `NoFrontEnd`, `OwnerKeyBadName`, `OwnerKeyNameTaken`, `OwnerKeyDiverged`, `OwnerKeyRegistryUntrusted`, `OwnerKeyBadMethod`, `OwnerCancelled`, `NoPresence`, `OwnerKeyAlreadyEnrolled`, `OwnerKeyUnsupported`, `OwnerKeyNoPIN`, 署名・書き込みの Failure (下記)
例: SourceVaultOwnerKeyEnroll["main"]; SourceVaultOwnerKeyEnroll["spare"]

### SourceVaultOwnerKeyRevoke[name, opts]
使用中の鍵 name を外す。外す鍵とは別の使用中の鍵の PIN つき署名が必要。最後の 1 本は外せない。
→ `<|"Status" -> "Revoked"|"Retired", "Name", "Fingerprint", "Seq", "ActiveKeys", "SignedBy"|>` | Failure
Options: "Mode" -> "Revoke" ("Revoke": 失くした・盗まれた | "Retire": 使い終えた。過去の ticket の照合には使える), "Reason" -> "" (登録簿の記録に残す理由の文字列)
Failure タグ: `NoFrontEnd`, `OwnerKeyBadArguments`, `OwnerKeyRegistryUntrusted`, `OwnerKeyNotFound`, `OwnerKeyLastKey`, `OwnerCancelled`, 署名・書き込みの Failure
例: SourceVaultOwnerKeyRevoke["spare", "Mode" -> "Retire", "Reason" -> "replaced"]

### SourceVaultOwnerKeyTrust[] → Association | Failure
別の機で作った登録簿 (Dropbox で届いた `ownerkeys.json`) をこの機で使えるようにする。キーで PIN つき署名を 1 回行い、登録簿の使用中の鍵と合えば pin を作る。pin が壊れたときの作り直しにも使う。
成功: `<|"Status" -> "Trusted", "Seq", "ProvedBy" -> 鍵の名前, "Keys" -> {表示行...}|>`
既に Trusted: `<|"Status" -> "AlreadyTrusted", "Seq", "Keys", "SharedCopy"|>`。共有の写しが `"Missing"`/`"Behind"` なら書き直し、`"Repaired"`/`"RepairFailed"` を返す (署名なし)。`"Diverged"` などは直さずそのまま返す。
Failure タグ: `NoFrontEnd`, `OwnerKeyNoRegistry`, `OwnerKeyRegistryInvalid`, `OwnerKeyNoKeys`, `OwnerCancelled`, `OwnerKeyWriteFailed`, `OwnerKeyPinFailed`, `OwnerKeyBadArguments` (引数を渡したとき), 署名の Failure

### SourceVaultOwnerKeySelfTest[opts]
挿してあるキーで試しの署名を 1 回行い、検証結果を返す。登録簿は書き換えない (署名の記録と回数は残る)。Trusted が必要。
→ `<|"Status" -> "OK", "KeyName", "UP", "UV", "Counter", "Seconds"|>` | Failure
Options: "UserVerification" -> False (True で PIN つき)

### 署名・書き込みで共通の Failure タグ
署名: `NoFrontEnd`, `OwnerKeyBadPayload`, `OwnerKeyNoKeys`, `OwnerKeyBusy`, `NoPresence` (時間切れ), `OwnerCancelled`, `OwnerKeyAlreadyEnrolled`, `OwnerKeyHelperStartFailed`, `OwnerKeyHelperError`, `OwnerKeySignatureUnverified` (検証失敗、または UP/UV の印が無い), 補助の用意の Failure
書き込み: `OwnerKeyRegistryInvalid`, `OwnerKeyNoLocation`, `OwnerKeyWriteFailed`, `OwnerKeyPinFailed`, `OwnerKeySharedWriteFailed` (機ごとの写しと pin は書けている), `OwnerKeyBadValue`

## 検証
### SourceVaultOwnerKeyVerifyAssertion[payload, signature, opts]
WebAuthn (ES256) の署名を、この機が確かめた登録簿の公開鍵で検証する。読むだけで service でも動く。payload は署名対象の文字列そのもの (challenge は payload の UTF-8 の SHA-256)。signature は `<|"AuthData", "ClientDataJSON", "Sig", "CredentialId"|>` (すべて Base64 文字列)。payload の用途の前置きは検査しないので、呼び出し側で確かめる。引数の形が誤っていると `<|"Valid" -> False, "Reason" -> "Malformed"|>` を返す。
→ `<|"Valid", "Reason", "UP", "UV", "Flags", "Counter", "Fingerprint", "KeyName", "State", "ClosedAtUTC"|>`。署名自体の検証に失敗した場合は `<|"Valid" -> False, "Reason"|>` のみ (登録簿が使えない場合は `"RegistryStatus"` も付く)。`"ClosedAtUTC"` は使用中の鍵では None。
Options: "RequireUV" -> False (True で PIN の印を要求), "AllowStates" -> {"Active"} (受け付ける鍵の状態。リストでなければ {"Active"})
Reason: `"OK"`, `"RegistryUntrusted"`, `"Malformed"`, `"UnknownSigner"`, `"TypeMismatch"`, `"ChallengeMismatch"`, `"OriginMismatch"`, `"RpIdMismatch"`, `"BadPublicKey"`, `"BadSignature"`, `"SignerRetired"`, `"SignerRevoked"`, `"PresenceMissing"`, `"VerificationMissing"`
例: SourceVaultOwnerKeyVerifyAssertion[payload, sig, "RequireUV" -> True, "AllowStates" -> {"Active", "Retired"}]

## パッケージ間の内部入口 (非公開)
``SourceVault`OwnerKeyPrivate` `` の関数。SourceVault の他モジュール専用で、一般のコードからは呼ばない。
### iSVOKSignTicket[payload, uv] → Association | Failure
所有者 ticket (前置き `"SourceVaultOwnerTicket/2\n"`) を使用中の鍵で署名する (autotrigger 用)。uv は `"required"` (PIN + タッチ) | `"discouraged"` (タッチのみ)。戻り値は `<|"Signature", "Flags", "UP", "UV", "Counter", "Fingerprint", "KeyName"|>`。
### iSVOKSigningReady[] → <|"Ready", "Reason"|>
ticket をキーで発行できるかを返す。キーに触れない。
### iSVOKActiveKeys[] → {<|"Name", "Fingerprint"|>, ...} | Failure
使用中の鍵の一覧 (atrest が受取人を決めるのに使う)。
### iSVOKUnlockPrf[payload, salt, fps:All] → Association | Failure
1 回のタッチ + PIN で Proof 文への署名と PRF (hmac-secret) の値を得る。salt は 32 バイトの ByteArray。fps は All か指紋のリスト。戻り値は署名の結果に `"PRF"` (32 バイトの ByteArray、秘密。ファイルにも記録にも書かない) を加えたもの。取り出せなければ `OwnerKeyNoPrf`。
### iSVOKSignProof[payload, uv:"required"] → Association | Failure
Proof 文への署名 (PRF なし。atrest の古い版の鍵の破棄の承認用)。uv は `"required"` | `"discouraged"`。