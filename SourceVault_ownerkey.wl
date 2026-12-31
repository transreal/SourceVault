(* ::Package:: *)

(* ============================================================
   SourceVault_ownerkey.wl -- 所有者のセキュリティキー (YubiKey など) の登録簿・署名・検証

   This file is encoded in UTF-8.
   Load via: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_ownerkey.wl"]]
   (前提: SourceVault_core.wl。NBAccess_crypto.wl があれば pin に MAC を付ける。どちらも弱結合)

   文書: ドキュメント/LLM防御サーベイとリスク評価_20261108/13_YubiKeyによる所有者認証と鍵保護_サーベイと移行案_20261113.md
         (4.1 節・10.3 節・11.2 節・13 章)。段取りの Y1 (所有者 ticket v2) の土台。

   何をするか
     所有者 ticket の署名を、SystemCredential の共有 HMAC 鍵から、セキュリティキーの中の秘密鍵 (WebAuthn の ES256) へ移す。
     署名は補助 svfido.exe (webauthn.dll を呼ぶ。ソースは SourceVault_info/resources/svfido/svfido.cs) が Windows の窓を出して行い、
     検証はこのファイルの Wolfram Language だけで公開鍵から行う。秘密はこのカーネルにも service にも無い。

   登録簿 (ownerkeys.json)
     追記だけの記録 (Log) の列。1 件目は Genesis (最初の鍵。その鍵自身の署名つき)、2 件目からは Enroll / Retire / Revoke で、
     その時点で使用中の鍵の PIN つき署名 (Endorsement) が要る。Enroll は新しい鍵自身の署名 (KeyProof) も持つ。
     各記録は 1 つ前の記録の digest (Prev) を持つので、途中を差し替えたり、署名なしに鍵を足したりすると検証に落ちる。
     置き場は <PrivateVault>/keyring/ownerkeys.json (Dropbox で 2 台目に届く) と <LocalState>/owner-keys/ownerkeys.json (機ごとの写し)。
   pin (<LocalState>/owner-keys/pin.json、機ごと)
     この機が確かめた登録簿の Genesis の digest・件数・先頭の digest。鍵ストアの層 (NBAccess_crypto) があれば機ごとの MAC 鍵で MAC を付ける。
     登録簿は「pin と同じ Genesis で、pin の続き」のときだけ使う (古い版への巻き戻しと、別の Genesis への差し替えを拒む)。
     pin を作るのは、最初の登録 (Genesis を作った機) と、SourceVaultOwnerKeyTrust[] (2 台目。手元の鍵で署名して、登録簿の鍵と合うことを確かめる) だけ。
   署名の対象 (用途ごとに前置きを分ける。別の用途の署名を使い回せない)
     "SourceVaultOwnerTicket/2\n..." 所有者 ticket (SourceVault_autotrigger.wl が組み立てる)
     "SourceVaultOwnerKeyLog/1\n..." 登録簿の記録
     "SourceVaultOwnerKeyProof/1\n..." この機での確認 (Trust) と動作確認 (SelfTest)
   守れないこと
     同じ Windows 利用者で動くコードは pin と登録簿を両方書き換えられる (文書 13 の 7 章)。そのときは所有者の鍵が登録簿に無くなるので、
     次の署名が UnknownSigner で落ちる。指紋は SourceVaultOwnerKeyStatus[] に出るので、紙に控えた値と見比べられる。
   ============================================================ *)

BeginPackage["SourceVault`"];

SourceVaultOwnerKeyStatus::usage =
  "SourceVaultOwnerKeyStatus[] は所有者のセキュリティキーの状態を返す: 補助 svfido (Helper)、登録簿 (Registry: Status は Trusted / NoRegistry / Untrusted、鍵の名前・状態・指紋)、この機の service が新しい署名方式を読み込んでいるか (Service)、署名できるか (SigningReady)、直近 24 時間の署名の回数、回数の異常、次にすること (Advice)。秘密は含まない。キーには触れない。";
SourceVaultOwnerKeyHelperBuild::usage =
  "SourceVaultOwnerKeyHelperBuild[] は補助 svfido.exe を、ハッシュを固定したソース (SourceVault_info/resources/svfido/svfido.cs) から .NET Framework 付属の csc でこの機の LocalState にコンパイルし、動くことを確かめる。既にあれば確かめるだけ。キーには触れない。";
SourceVaultOwnerKeyEnroll::usage =
  "SourceVaultOwnerKeyEnroll[name] は、挿してあるセキュリティキーを所有者の鍵として登録する (name は \"main\"・\"spare\" など)。登録簿が無ければ最初の鍵 (Genesis) になり、あれば使用中の鍵の PIN つき署名で足す。Windows の窓で PIN とタッチを求める (最初の鍵は 2 回、2 本目からは 3 回)。同じキーを 2 度は登録できない。FE 専用。オプション \"Method\" -> \"YubiKey5\" (既定) | \"SecurityKey\"。";
SourceVaultOwnerKeyRevoke::usage =
  "SourceVaultOwnerKeyRevoke[name] は登録済みの鍵を外す。\"Mode\" -> \"Revoke\" (既定。失くした・盗まれた) | \"Retire\" (使い終えた。過去の ticket の照合には使える)。外す鍵とは別の、使用中の鍵の PIN つき署名が要る。最後の 1 本は外せない。FE 専用。";
SourceVaultOwnerKeyTrust::usage =
  "SourceVaultOwnerKeyTrust[] は、別の機で作った登録簿 (Dropbox で届いた ownerkeys.json) をこの機で使えるようにする。挿してあるキーで PIN つきの署名を 1 回行い、登録簿の使用中の鍵と合えば、この機の pin を作る。pin が壊れたときの作り直しにも使う。FE 専用。";
SourceVaultOwnerKeySelfTest::usage =
  "SourceVaultOwnerKeySelfTest[] は、挿してあるキーで試しの署名を 1 回行い、Wolfram Language で検証した結果 (鍵の名前・UP / UV の印・回数・秒数) を返す。\"UserVerification\" -> True で PIN つき。何も書き換えない。FE 専用。";
SourceVaultOwnerKeyVerifyAssertion::usage =
  "SourceVaultOwnerKeyVerifyAssertion[payload, signature, opts] は WebAuthn (ES256) の署名を、この機が確かめた登録簿の公開鍵で検証する。signature は <|\"AuthData\", \"ClientDataJSON\", \"Sig\", \"CredentialId\"|> (Base64)。戻り値は <|\"Valid\", \"Reason\", \"UP\", \"UV\", \"Flags\", \"Counter\", \"Fingerprint\", \"KeyName\", \"State\", \"ClosedAtUTC\"|>。オプション \"RequireUV\" -> False、\"AllowStates\" -> {\"Active\"}。読むだけで、キーにも補助にも触れない (service でも動く)。";

Begin["`OwnerKeyPrivate`"];

(* ------------------------------------------------------------
   定数と、試験のための差し替え口
   ------------------------------------------------------------ *)
$iSVOKRpId = "sourcevault.local";
$iSVOKFormat = "SourceVaultOwnerKeys/1";
$iSVOKTicketPrefix = "SourceVaultOwnerTicket/2\n";
$iSVOKLogPrefix = "SourceVaultOwnerKeyLog/1\n";
$iSVOKProofPrefix = "SourceVaultOwnerKeyProof/1\n";
$iSVOKPinMacRef = "SourceVault:ownerkeys:pin:mac:v1";
(* svfido.cs の SHA-256。ソースを変えたら、ここも変える (試験 SourceVault_ownerkey_test.wls の H1 が食い違いを見つける) *)
$iSVOKHelperSourceSHA256 = "93d5dea195cba135ed0fe4c7d7f135a46a68fc853a656706eb498ecc9dd52d58";   (* svfido 1.1 (2026-11-27、prfsign を追加) *)
$iSVOKHelperTimeout = 150;   (* 秒。svfido 自身は 120 秒で Windows の窓を閉じる *)
$iSVOKModuleDir = With[{f = $InputFileName}, If[StringQ[f] && f =!= "", DirectoryName[f], ""]];
$iSVOKMethods = <|"YubiKey5" -> "cross", "SecurityKey" -> "cross"|>;

(* 差し替え口は、鍵ストアが Memory のとき (試験) だけ効く。本番の FE と service は SystemCredential なので効かない。 *)
If[! ValueQ[$iSVOKRunner], $iSVOKRunner = Automatic];   (* f[args_List] -> <|"ExitCode", "StdOut", "TimedOut"|> *)
If[! ValueQ[$iSVOKPrompt], $iSVOKPrompt = Automatic];   (* f[kind_String, text_String] -> True | False *)
If[! ValueQ[$iSVOKBusy], $iSVOKBusy = False];
If[! ValueQ[$iSVOKStateCache], $iSVOKStateCache = {None, None}];
iSVOKSeamQ[] := NBAccess`$NBCredentialBackend === "Memory";
iSVOKInteractiveQ[] := TrueQ[$Notebooks] || (iSVOKSeamQ[] && $iSVOKRunner =!= Automatic);

iSVOKFail[tag_String, msg_String, extra_Association : <||>] := Failure[tag, Join[<|"MessageTemplate" -> msg|>, extra]];
SetAttributes[iSVOKCatch, HoldFirst];
iSVOKCatch[body_] := Catch[body, "SourceVaultOwnerKey"];
iSVOKBail[x_] := Throw[x, "SourceVaultOwnerKey"];

(* ------------------------------------------------------------
   小さな部品
   ------------------------------------------------------------ *)
iSVOKNowIso[] := DateString[TimeZoneConvert[Now, 0], {"Year", "-", "Month", "-", "Day", "T", "Hour", ":", "Minute", ":", "Second", "Z"}];
iSVOKMachine[] := ToLowerCase @ If[Length[DownValues[SourceVault`SourceVaultMachineTag]] > 0,
  SourceVault`SourceVaultMachineTag[], ToString[$MachineName]];
iSVOKSha[b_ByteArray] := Normal[Hash[b, "SHA256", "ByteArray"]];
iSVOKSha[s_String] := iSVOKSha[StringToByteArray[s, "UTF-8"]];
iSVOKShaHex[b_ByteArray] := Hash[b, "SHA256", "HexString"];
iSVOKHex[l_List] := StringJoin[IntegerString[#, 16, 2] & /@ l];
iSVOKUnhex[h_String] := If[EvenQ[StringLength[h]] && StringMatchQ[h, RegularExpression["[0-9a-fA-F]*"]],
  FromDigits[#, 16] & /@ StringPartition[h, 2], $Failed];
iSVOKB64[s_String] := With[{b = Quiet @ Check[BaseDecode[s], $Failed]}, If[ByteArrayQ[b], Normal[b], If[s === "", {}, $Failed]]];
iSVOKB64[_] := $Failed;
iSVOKToB64[l_List] := If[l === {}, "", BaseEncode[ByteArray[l]]];
iSVOKB64Url[l_List] := StringReplace[StringDelete[iSVOKToB64[l], "="], {"+" -> "-", "/" -> "_"}];
iSVOKNonce[] := iSVOKHex[RandomInteger[{0, 255}, 16]];
iSVOKShortFp[fp_String] := StringRiffle[StringPartition[StringTake[StringDelete[fp, "sha256:"], UpTo[16]], UpTo[4]], " "];
iSVOKShortFp[_] := "";

(* 正準の JSON (キーは並べ替え、空白なし)。扱うのは文字列・整数・真偽・Null・リスト・連想だけ。 *)
iSVOKJStr[s_String] := "\"" <> StringReplace[s, {"\\" -> "\\\\", "\"" -> "\\\"", "\n" -> "\\n", "\r" -> "\\r", "\t" -> "\\t"}] <> "\"";
iSVOKCanon[a_Association] := "{" <> StringRiffle[KeyValueMap[iSVOKJStr[ToString[#1]] <> ":" <> iSVOKCanon[#2] &, KeySort[a]], ","] <> "}";
iSVOKCanon[l_List] := "[" <> StringRiffle[iSVOKCanon /@ l, ","] <> "]";
iSVOKCanon[s_String] := iSVOKJStr[s];
iSVOKCanon[n_Integer] := ToString[n];
iSVOKCanon[True] := "true";
iSVOKCanon[False] := "false";
iSVOKCanon[Null] := "null";
iSVOKCanon[x_] := iSVOKBail[iSVOKFail["OwnerKeyBadValue", "登録簿に書けない値があります。", <|"Head" -> ToString[Head[x]]|>]];
iSVOKDigest[x_] := "sha256:" <> iSVOKShaHex[StringToByteArray[iSVOKCanon[x], "UTF-8"]];

(* ファイル。読み込みは毎回新しく開いたストリームで (ReadByteArray[パス] は開いたままのストリームを使い回す)。
   書き込みは一時ファイル → 読み直して一致 → 改名。Dropbox などが開いていて改名が断られることがあるので試し直す。 *)
iSVOKEnsureDir[d_String] := If[! DirectoryQ[d], Quiet @ CreateDirectory[d, CreateIntermediateDirectories -> True]];
iSVOKReadFile[p_String] := Module[{s, b, n},
  If[! FileExistsQ[p], Return[Missing["NoFile"]]];
  s = Quiet @ Check[OpenRead[p, BinaryFormat -> True], $Failed];
  If[Head[s] =!= InputStream, Return[$Failed]];
  b = WithCleanup[Quiet @ ReadByteArray[s], Close[s]];
  n = Quiet @ Check[FileByteCount[p], -1];
  (* 空のファイル (EndOfFile) は「読めない」として扱う。登録簿・pin・記録が空になることは無い *)
  If[ByteArrayQ[b] && Length[b] === n, b, $Failed]];
iSVOKReadFile[_] := Missing["NoFile"];
iSVOKRenameRetry[src_String, dst_String] := Module[{ok = False, i = 0},
  While[! ok && i < 20,
    ok = TrueQ[Quiet @ Check[RenameFile[src, dst, OverwriteTarget -> True]; True, False]];
    If[! ok, i++; Pause[0.25]]];
  ok];
(* 一時ファイルのパス (2026-12-29): ふだんは <パス>.tmp.<8 桁>。それが Windows のパスの上限 (259 字) に近いときは、
   同じフォルダの短い名前 .tmp.<8 桁> にする (SourceVault_nbenc.wl の iNBETmpPathFor と同じ考え。同じフォルダなので改名は効く) *)
$iSVOKMaxTmpPathLength = 255;
iSVOKTmpPathFor[path_String] := With[{r = IntegerString[RandomInteger[{0, 36^8 - 1}], 36, 8]},
  With[{t = path <> ".tmp." <> r},
    If[StringLength[t] <= $iSVOKMaxTmpPathLength, t, FileNameJoin[{DirectoryName[path], ".tmp." <> r}]]]];
iSVOKAtomicWrite[path_String, text_String] := Module[{tmp, st, bytes = StringToByteArray[text, "UTF-8"], back},
  iSVOKEnsureDir[DirectoryName[path]];
  tmp = iSVOKTmpPathFor[path];
  st = Quiet @ Check[OpenWrite[tmp, BinaryFormat -> True], $Failed];
  If[Head[st] =!= OutputStream, Return[$Failed]];
  WithCleanup[BinaryWrite[st, bytes], Close[st]];
  back = iSVOKReadFile[tmp];
  If[back =!= bytes, Quiet @ DeleteFile[tmp]; Return[$Failed]];
  If[! iSVOKRenameRetry[tmp, path], Quiet @ DeleteFile[tmp]; Return[$Failed]];
  path];
iSVOKAtomicWrite[___] := $Failed;
(* "yyyy-mm-ddThh:mm:ssZ" → AbsoluteTime[] と比べられる値 (文字列の書式つきの AbsoluteTime は時差を二重に足すので、手で読む) *)
iSVOKIsoToAbs[iso_String] := With[{m = StringCases[iso, RegularExpression["^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})Z$"] :>
    (FromDigits /@ {"$1", "$2", "$3", "$4", "$5", "$6"})]},
  If[m === {}, $Failed, Quiet @ Check[AbsoluteTime[DateObject[First[m], TimeZone -> 0]], $Failed]]];
iSVOKIsoToAbs[_] := $Failed;
iSVOKAppendLine[path_String, a_Association] := Quiet @ Check[
  iSVOKEnsureDir[DirectoryName[path]];
  Module[{st = OpenAppend[path, BinaryFormat -> True]},
    If[Head[st] === OutputStream, WithCleanup[BinaryWrite[st, StringToByteArray[iSVOKCatch[iSVOKCanon[a]] <> "\n", "UTF-8"]], Close[st]]]];
  path, $Failed];
iSVOKReadJSON[p_] := Module[{b = iSVOKReadFile[p], a},
  If[MissingQ[b], Return[Missing["NoFile"]]];
  If[! ByteArrayQ[b], Return[$Failed]];
  a = Quiet @ Check[ImportByteArray[b, "RawJSON"], $Failed];
  If[AssociationQ[a], a, $Failed]];
(* 2026-12-23: JSON text whose form is not known in advance.  ImportString[s, "RawJSON"] reads the characters of s as bytes, so it
   returns $Failed for a decoded string (a character above 255, or a lone Latin-1 character); Developer`ReadRawJSONString is the
   reverse and turns a byte string into mojibake without a message.  Decide by the character codes: a string whose characters are
   the bytes of valid UTF-8 is parsed as those bytes, any other string is encoded first.  For a string that ImportString could
   read, the result is the same. *)
iSVOKJSONText[s_String] := Module[{codes = ToCharacterCode[s], mx, b, r = $Failed},
  If[codes === {}, Return[$Failed]];
  mx = Max[codes];
  If[mx <= 255,
    b = ByteArray[codes];
    If[mx <= 127 || TrueQ[Quiet[StringToByteArray[ByteArrayToString[b, "UTF-8"], "UTF-8"] === b]],
      r = Quiet @ Check[ImportByteArray[b, "RawJSON"], $Failed]]];
  If[! AssociationQ[r] && ! ListQ[r],
    r = Quiet @ Check[ImportByteArray[StringToByteArray[s, "UTF-8"], "RawJSON"], $Failed]];
  r];
iSVOKJSONText[_] := $Failed;

iSVOKReadLines[p_] := Module[{b = iSVOKReadFile[p], s},
  If[! ByteArrayQ[b], Return[{}]];
  s = Quiet @ Check[ByteArrayToString[b, "UTF-8"], ""];
  Select[iSVOKJSONText /@ Select[StringSplit[s, "\n"], StringTrim[#] =!= "" &], AssociationQ]];

iSVOKRoot[key_String] := With[{v = Quiet @ Check[SourceVault`SourceVaultRoot[key], $Failed]}, If[StringQ[v] && v =!= "", v, Missing["NotResolved"]]];
iSVOKLocalDir[] := With[{ls = iSVOKRoot["LocalState"]}, If[StringQ[ls], FileNameJoin[{ls, "owner-keys"}], Missing["NotResolved"]]];
iSVOKLocalFile[name_String] := With[{d = iSVOKLocalDir[]}, If[StringQ[d], FileNameJoin[{d, name}], Missing["NotResolved"]]];
iSVOKSharedPath[] := With[{pv = iSVOKRoot["PrivateVault"]}, If[StringQ[pv], FileNameJoin[{pv, "keyring", "ownerkeys.json"}], Missing["NotResolved"]]];

(* ------------------------------------------------------------
   WebAuthn (ES256) の検証: Wolfram Language だけ (文書 13 の 11 章の結果 9)
   ------------------------------------------------------------ *)
$iSVOKP = 2^256 - 2^224 + 2^192 + 2^96 - 1;
$iSVOKN = 16^^ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551;
$iSVOKCurveB = 16^^5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b;
iSVOKOnCurveQ[x_Integer, y_Integer] := 0 <= x < $iSVOKP && 0 < y < $iSVOKP && Mod[y^2 - (x^3 - 3 x + $iSVOKCurveB), $iSVOKP] === 0;
iSVOKOnCurveQ[___] := False;

(* DER の ECDSA 署名 (30 len 02 rl r 02 sl s) → {r, s}。長さが合わないもの・範囲の外は $Failed *)
iSVOKDerRS[d_List] := Module[{n = Length[d], rl, sl, r, s},
  If[n < 8 || n > 72 || d[[1]] =!= 48 || d[[2]] =!= n - 2 || d[[3]] =!= 2, Return[$Failed]];
  rl = d[[4]];
  If[rl < 1 || rl > 33 || 6 + rl > n, Return[$Failed]];
  r = FromDigits[d[[5 ;; 4 + rl]], 256];
  If[d[[5 + rl]] =!= 2, Return[$Failed]];
  sl = d[[6 + rl]];
  If[sl < 1 || sl > 33 || 6 + rl + sl =!= n, Return[$Failed]];
  s = FromDigits[d[[7 + rl ;; 6 + rl + sl]], 256];
  If[0 < r < $iSVOKN && 0 < s < $iSVOKN, {r, s}, $Failed]];
iSVOKDerRS[_] := $Failed;

iSVOKEcVerify[{x_Integer, y_Integer}, msg_List, {r_Integer, s_Integer}] := TrueQ @ Quiet @ Check[
  VerifyDigitalSignature[
    {ByteArray[msg], DigitalSignature[<|"Type" -> "EllipticCurve", "CurveName" -> "prime256v1", "HashingMethod" -> "SHA256",
       "R" -> ByteArray[IntegerDigits[r, 256, 32]], "S" -> ByteArray[IntegerDigits[s, 256, 32]]|>]},
    PublicKey[<|"Type" -> "EllipticCurve", "CurveName" -> "prime256v1", "PublicCurvePoint" -> {x, y}|>]], False];
iSVOKEcVerify[___] := False;

iSVOKKeyPoint[k_Association] := With[{x = iSVOKUnhex[ToString @ Lookup[k, "X", ""]], y = iSVOKUnhex[ToString @ Lookup[k, "Y", ""]]},
  If[ListQ[x] && ListQ[y] && Length[x] === 32 && Length[y] === 32, {FromDigits[x, 256], FromDigits[y, 256]}, $Failed]];
iSVOKFingerprint[x_List, y_List] := "sha256:" <> iSVOKShaHex[ByteArray[Join[{4}, x, y]]];
iSVOKCredKey[s_] := With[{b = iSVOKB64[s]}, If[ListQ[b] && b =!= {}, iSVOKToB64[b], $Failed]];   (* Base64 の表記のゆれをそろえる *)

(* 署名の検証の核。keys は「そろえた CredentialId → 鍵の記録」。印 (UP / UV) と状態の条件は呼び出し側で見る。 *)
iSVOKVerifyCore[payload_String, sig_Association, keys_Association, rpId_String] := Module[
  {ad, cj, sg, cid, key, cd, pt, rs, flags, bad},
  bad[r_String] := <|"Valid" -> False, "Reason" -> r|>;
  ad = iSVOKB64[Lookup[sig, "AuthData", Null]]; cj = iSVOKB64[Lookup[sig, "ClientDataJSON", Null]];
  sg = iSVOKB64[Lookup[sig, "Sig", Null]]; cid = iSVOKCredKey[Lookup[sig, "CredentialId", Null]];
  If[! ListQ[ad] || ! ListQ[cj] || ! ListQ[sg] || ! StringQ[cid] || Length[ad] < 37 || cj === {}, Return[bad["Malformed"]]];
  key = Lookup[keys, cid, None];
  If[! AssociationQ[key], Return[bad["UnknownSigner"]]];
  cd = Quiet @ Check[ImportByteArray[ByteArray[cj], "RawJSON"], $Failed];
  If[! AssociationQ[cd], Return[bad["Malformed"]]];
  If[Lookup[cd, "type", ""] =!= "webauthn.get", Return[bad["TypeMismatch"]]];
  If[Lookup[cd, "challenge", ""] =!= iSVOKB64Url[iSVOKSha[payload]], Return[bad["ChallengeMismatch"]]];
  If[Lookup[cd, "origin", ""] =!= "https://" <> rpId || TrueQ[Lookup[cd, "crossOrigin", False]], Return[bad["OriginMismatch"]]];
  If[ad[[1 ;; 32]] =!= iSVOKSha[rpId], Return[bad["RpIdMismatch"]]];
  pt = iSVOKKeyPoint[key]; rs = iSVOKDerRS[sg];
  If[pt === $Failed || ! iSVOKOnCurveQ @@ pt, Return[bad["BadPublicKey"]]];
  If[rs === $Failed, Return[bad["Malformed"]]];
  If[! iSVOKEcVerify[pt, Join[ad, iSVOKSha[ByteArray[cj]]], rs], Return[bad["BadSignature"]]];
  flags = ad[[33]];
  <|"Valid" -> True, "Reason" -> "OK", "UP" -> BitAnd[flags, 1] > 0, "UV" -> BitAnd[flags, 4] > 0, "Flags" -> flags,
    "Counter" -> FromDigits[ad[[34 ;; 37]], 256], "Fingerprint" -> key["Fingerprint"], "KeyName" -> Lookup[key, "Name", ""]|>];
iSVOKVerifyCore[___] := <|"Valid" -> False, "Reason" -> "Malformed"|>;

(* 作成時の authData → 鍵の記録の素。rpIdHash(32) flags(1) counter(4) aaguid(16) credLen(2) credId COSE。
   COSE は CTAP の正準形 (ES256: A5 01 02 03 26 20 01 21 58 20 x 22 58 20 y) だけを受ける。 *)
iSVOKParseAttested[ad_List, rpId_String] := Module[{flags, len, cid, cose},
  If[Length[ad] < 55 + 77 || ad[[1 ;; 32]] =!= iSVOKSha[rpId], Return[$Failed]];
  flags = ad[[33]];
  If[BitAnd[flags, 64] === 0, Return[$Failed]];
  len = FromDigits[ad[[54 ;; 55]], 256];
  If[len < 1 || Length[ad] < 55 + len + 77, Return[$Failed]];
  cid = ad[[56 ;; 55 + len]]; cose = ad[[56 + len ;;]];
  If[cose[[1 ;; 10]] =!= {165, 1, 2, 3, 38, 32, 1, 33, 88, 32} || cose[[43 ;; 45]] =!= {34, 88, 32}, Return[$Failed]];
  <|"Flags" -> flags, "AAGUID" -> iSVOKHex[ad[[38 ;; 53]]], "CredentialId" -> iSVOKToB64[cid],
    "X" -> iSVOKHex[cose[[11 ;; 42]]], "Y" -> iSVOKHex[cose[[46 ;; 77]]],
    "Fingerprint" -> iSVOKFingerprint[cose[[11 ;; 42]], cose[[46 ;; 77]]]|>];
iSVOKParseAttested[___] := $Failed;

(* ------------------------------------------------------------
   登録簿: 記録の列を 1 件ずつ確かめながら読む
   ------------------------------------------------------------ *)
iSVOKKeyRecQ[k_] := AssociationQ[k] && AllTrue[{"Name", "Fingerprint", "CredentialId", "X", "Y", "Scheme"}, StringQ[Lookup[k, #, Null]] &] &&
  k["Scheme"] === "webauthn-es256" && k["Name"] =!= "" && StringQ[iSVOKCredKey[k["CredentialId"]]] &&
  With[{pt = iSVOKKeyPoint[k]}, pt =!= $Failed && iSVOKOnCurveQ @@ pt &&
    k["Fingerprint"] === iSVOKFingerprint[iSVOKUnhex[k["X"]], iSVOKUnhex[k["Y"]]]];
iSVOKLogPayload[entry_Association] := $iSVOKLogPrefix <> iSVOKCanon[KeyDrop[entry, {"Endorsement", "KeyProof"}]];
iSVOKActiveTable[keys_Association] := Association[iSVOKCredKey[#["CredentialId"]] -> # & /@ Select[Values[keys], #["State"] === "Active" &]];

(* 戻り値: <|"Valid" -> True, "Keys" (指紋 → 記録 + State・EnrolledAtUTC・EnrolledOn), "Method", "RpId", "Seq", "Genesis", "Head", "Digests"|>
          か <|"Valid" -> False, "Reason", "AtSeq"|> *)
iSVOKReplay[reg_] := With[{r = iSVOKCatch[iSVOKReplayBody[reg]]},
  If[AssociationQ[r], r, <|"Valid" -> False, "Reason" -> "BadValue", "AtSeq" -> 0|>]];
(* 登録簿をファイルに書く形 (署名で縛られた 3 つの欄だけ)。書けない値があれば Failure *)
iSVOKRegText[reg_Association] := iSVOKCatch[iSVOKCanon[KeyTake[reg, {"Format", "RpId", "Log"}]]];
iSVOKRegText[_] := $Failed;
iSVOKReplayBody[reg_] := Module[{log, rpId, method, keys = <||>, digests = {}, prev = "genesis", bad, i = 0},
  bad[r_String] := iSVOKBail[<|"Valid" -> False, "Reason" -> r, "AtSeq" -> i|>];
  If[! AssociationQ[reg] || Lookup[reg, "Format", ""] =!= $iSVOKFormat, bad["NotARegistry"]];
  log = Lookup[reg, "Log", {}]; rpId = Lookup[reg, "RpId", ""];
  If[! ListQ[log] || log === {} || ! AllTrue[log, AssociationQ] || ! StringQ[rpId] || rpId === "", bad["NotARegistry"]];
  Scan[Function[e, Module[{op = Lookup[e, "Op", ""], k = Lookup[e, "Key", Null], end = Lookup[e, "Endorsement", Null],
        proof = Lookup[e, "KeyProof", Null], payload, v, tfp, own},
      i++;
      If[Lookup[e, "Seq", 0] =!= i || Lookup[e, "Prev", ""] =!= prev, bad["BrokenChain"]];
      payload = iSVOKLogPayload[e];
      own[key_] := <|iSVOKCredKey[key["CredentialId"]] -> key|>;
      Which[
        i === 1,
          If[op =!= "Genesis" || ! iSVOKKeyRecQ[k] || ! KeyExistsQ[$iSVOKMethods, Lookup[e, "Method", ""]] || Lookup[e, "RpId", ""] =!= rpId, bad["BadGenesis"]];
          If[! AssociationQ[end], bad["EndorsementMissing"]];
          v = iSVOKVerifyCore[payload, end, own[k], rpId];
          If[! TrueQ[v["Valid"]] || ! v["UP"] || ! v["UV"], bad["BadEndorsement"]];
          method = e["Method"];
          keys[k["Fingerprint"]] = Join[k, <|"State" -> "Active", "EnrolledAtUTC" -> Lookup[e, "AtUTC", ""], "EnrolledOn" -> Lookup[e, "Machine", ""]|>],
        op === "Enroll",
          If[! iSVOKKeyRecQ[k], bad["BadKeyRecord"]];
          If[KeyExistsQ[keys, k["Fingerprint"]] || MemberQ[Lookup[Values[keys], "Name"], k["Name"]] ||
              MemberQ[iSVOKCredKey[#["CredentialId"]] & /@ Values[keys], iSVOKCredKey[k["CredentialId"]]], bad["DuplicateKey"]];
          If[! AssociationQ[end] || ! AssociationQ[proof], bad["EndorsementMissing"]];
          v = iSVOKVerifyCore[payload, end, iSVOKActiveTable[keys], rpId];
          If[! TrueQ[v["Valid"]] || ! v["UP"] || ! v["UV"], bad["BadEndorsement"]];
          v = iSVOKVerifyCore[payload, proof, own[k], rpId];
          If[! TrueQ[v["Valid"]] || ! v["UP"] || ! v["UV"], bad["BadKeyProof"]];
          keys[k["Fingerprint"]] = Join[k, <|"State" -> "Active", "EnrolledAtUTC" -> Lookup[e, "AtUTC", ""], "EnrolledOn" -> Lookup[e, "Machine", ""]|>],
        op === "Revoke" || op === "Retire",
          tfp = Lookup[e, "Fingerprint", ""];
          If[! KeyExistsQ[keys, tfp] || keys[tfp]["State"] =!= "Active", bad["BadTarget"]];
          If[! AssociationQ[end], bad["EndorsementMissing"]];
          v = iSVOKVerifyCore[payload, end, iSVOKActiveTable[keys], rpId];
          If[! TrueQ[v["Valid"]] || ! v["UP"] || ! v["UV"] || v["Fingerprint"] === tfp, bad["BadEndorsement"]];
          keys[tfp] = Join[keys[tfp], <|"State" -> If[op === "Revoke", "Revoked", "Retired"], "ClosedAtUTC" -> Lookup[e, "AtUTC", ""]|>],
        True, bad["UnknownOp"]];
      prev = iSVOKDigest[e]; AppendTo[digests, prev]]], log];
  <|"Valid" -> True, "Keys" -> keys, "Method" -> method, "RpId" -> rpId, "Seq" -> i, "Genesis" -> First[digests],
    "Head" -> Last[digests], "Digests" -> digests|>];

(* ---- pin ---- *)
iSVOKKeyStoreQ[] := Length[DownValues[NBAccess`NBMacWithKeyRef]] > 0 && Length[DownValues[NBAccess`NBKeyMaterialExistsQ]] > 0;
iSVOKPinBody[p_Association] := KeyTake[p, {"Genesis", "Seq", "Head", "Machine", "TrustedAtUTC", "TrustedBy"}];
iSVOKPinMac[body_Association] := Module[{r = $Failed, i = 0, bytes = StringToByteArray[iSVOKCanon[body], "UTF-8"]},
  If[! iSVOKKeyStoreQ[] || ! TrueQ[Quiet @ Check[NBAccess`NBKeyMaterialExistsQ[$iSVOKPinMacRef], False]], Return[$Failed]];
  While[i < 3,   (* 鍵ストアからの読み出しは、まれに一時的に失敗する (2026-11-14 の移行で 1 件) *)
    r = Quiet @ Check[NBAccess`NBMacWithKeyRef[$iSVOKPinMacRef, bytes], $Failed];
    If[StringQ[r], Break[]];
    i++; Pause[0.2]];
  If[StringQ[r], r, $Failed]];
iSVOKConstEq[a_String, b_String] := StringLength[a] === StringLength[b] && (BitOr @@ MapThread[BitXor, {ToCharacterCode[a], ToCharacterCode[b]}]) === 0;
iSVOKConstEq[___] := False;
(* <|"Status" -> "OK", "Pin"|> | <|"Status" -> "NoPin"|> | <|"Status" -> "PinInvalid", "Reason"|> *)
iSVOKReadPin[] := Module[{p = iSVOKLocalFile["pin.json"], a, mac},
  If[! StringQ[p], Return[<|"Status" -> "NoPin"|>]];
  a = iSVOKReadJSON[p];
  If[MissingQ[a], Return[<|"Status" -> "NoPin"|>]];
  If[! AssociationQ[a] || ! StringQ[Lookup[a, "Genesis", Null]] || ! IntegerQ[Lookup[a, "Seq", Null]] || ! StringQ[Lookup[a, "Head", Null]],
    Return[<|"Status" -> "PinInvalid", "Reason" -> "Unreadable"|>]];
  If[iSVOKKeyStoreQ[],
    mac = iSVOKCatch[iSVOKPinMac[iSVOKPinBody[a]]];
    If[! StringQ[mac], Return[<|"Status" -> "PinInvalid", "Reason" -> "MacKeyUnavailable"|>]];
    If[! iSVOKConstEq[mac, ToString @ Lookup[a, "Mac", ""]], Return[<|"Status" -> "PinInvalid", "Reason" -> "MacMismatch"|>]],
    If[StringQ[Lookup[a, "Mac", Null]], Return[<|"Status" -> "PinInvalid", "Reason" -> "MacUnverifiable"|>]]];
  <|"Status" -> "OK", "Pin" -> a|>];
iSVOKWritePin[rp_Association, by_String] := Module[{body, mac = Null},
  body = <|"Genesis" -> rp["Genesis"], "Seq" -> rp["Seq"], "Head" -> rp["Head"], "Machine" -> iSVOKMachine[],
    "TrustedAtUTC" -> iSVOKNowIso[], "TrustedBy" -> by|>;
  If[iSVOKKeyStoreQ[],
    Quiet @ Check[NBAccess`NBGenerateMacKeyRef[$iSVOKPinMacRef, <|"Purpose" -> "owner key registry pin MAC", "Owner" -> "SourceVault"|>, "CreateOnly" -> True], Null];
    mac = iSVOKPinMac[body];
    If[! StringQ[mac], Return[$Failed]]];
  $iSVOKStateCache = {None, None};
  iSVOKAtomicWrite[iSVOKLocalFile["pin.json"], iSVOKCanon[Append[body, "Mac" -> mac]]]];

(* ---- この機が使ってよい登録簿 ---- *)
iSVOKLoad[path_] := Module[{reg},
  If[! StringQ[path], Return[Missing["NoFile"]]];
  reg = iSVOKReadJSON[path];
  If[MissingQ[reg], Return[Missing["NoFile"]]];
  If[! AssociationQ[reg], Return[<|"Registry" -> Null, "Replay" -> <|"Valid" -> False, "Reason" -> "Unreadable", "AtSeq" -> 0|>|>]];
  <|"Registry" -> reg, "Replay" -> iSVOKReplay[reg]|>];
iSVOKExtendsQ[rp_Association, pin_Association] := TrueQ[rp["Valid"]] && rp["Genesis"] === pin["Genesis"] &&
  IntegerQ[pin["Seq"]] && 1 <= pin["Seq"] <= rp["Seq"] && rp["Digests"][[pin["Seq"]]] === pin["Head"];
iSVOKExtendsQ[___] := False;
iSVOKCacheKey[] := Function[p, With[{b = If[StringQ[p], iSVOKReadFile[p], Missing[]]}, If[ByteArrayQ[b], Hash[b, "SHA256"], None]]] /@
  {iSVOKLocalFile["ownerkeys.json"], iSVOKSharedPath[], iSVOKLocalFile["pin.json"]};

(* Status: "Trusted" (Replay・Registry つき) | "NoRegistry" | "Untrusted" (Reason。確かめる前の候補があれば Candidate) *)
iSVOKState[] := Module[{key = iSVOKCacheKey[], st},
  If[key === $iSVOKStateCache[[1]] && AssociationQ[$iSVOKStateCache[[2]]], Return[$iSVOKStateCache[[2]]]];
  st = iSVOKStateCompute[];
  (* pin を進めた・写しを書いたときは、次の呼び出しで読み直す *)
  $iSVOKStateCache = If[TrueQ[Lookup[st, "Wrote", False]], {None, None}, {key, st}];
  st];
iSVOKStateCompute[] := Module[{local, shared, pinR, pin, cands, best, wrote = False, why},
  local = iSVOKLoad[iSVOKLocalFile["ownerkeys.json"]]; shared = iSVOKLoad[iSVOKSharedPath[]];
  pinR = iSVOKReadPin[];
  If[pinR["Status"] === "NoPin",
    If[MissingQ[local] && MissingQ[shared], Return[<|"Status" -> "NoRegistry"|>]];
    Return[<|"Status" -> "Untrusted", "Reason" -> "NoPin",
      "Candidate" -> SelectFirst[{shared, local}, AssociationQ[#] && TrueQ[#["Replay"]["Valid"]] &, None]|>]];
  If[pinR["Status"] =!= "OK", Return[<|"Status" -> "Untrusted", "Reason" -> "Pin" <> pinR["Reason"],
    "Candidate" -> SelectFirst[{shared, local}, AssociationQ[#] && TrueQ[#["Replay"]["Valid"]] &, None]|>]];
  pin = pinR["Pin"];
  cands = Select[{<|"Source" -> "Local", "Load" -> local|>, <|"Source" -> "Shared", "Load" -> shared|>},
    AssociationQ[#Load] && iSVOKExtendsQ[#Load["Replay"], pin] &];
  If[cands === {},
    why = Which[
      MissingQ[local] && MissingQ[shared], "RegistryMissing",
      AnyTrue[{local, shared}, AssociationQ[#] && TrueQ[#["Replay"]["Valid"]] && #["Replay"]["Genesis"] =!= pin["Genesis"] &], "GenesisMismatch",
      AnyTrue[{local, shared}, AssociationQ[#] && TrueQ[#["Replay"]["Valid"]] &], "Rollback",
      True, "RegistryInvalid"];
    Return[<|"Status" -> "Untrusted", "Reason" -> why|>]];
  best = Last[SortBy[cands, #Load["Replay"]["Seq"] &]];
  If[best["Load"]["Replay"]["Seq"] > pin["Seq"],
    If[iSVOKWritePin[best["Load"]["Replay"], "ChainAdvance"] =!= $Failed, wrote = True]];
  If[best["Source"] === "Shared" && (! AssociationQ[local] || ! iSVOKExtendsQ[local["Replay"], pin] || local["Replay"]["Seq"] < best["Load"]["Replay"]["Seq"]),
    If[iSVOKAtomicWrite[iSVOKLocalFile["ownerkeys.json"], iSVOKRegText[best["Load"]["Registry"]]] =!= $Failed, wrote = True]];
  <|"Status" -> "Trusted", "Source" -> best["Source"], "Registry" -> best["Load"]["Registry"], "Replay" -> best["Load"]["Replay"],
    "SharedCopy" -> Which[
      MissingQ[shared], "Missing",
      ! TrueQ[shared["Replay"]["Valid"]], "Invalid",
      shared["Replay"]["Head"] === best["Load"]["Replay"]["Head"], "InSync",
      (* 共有の写しが、この機の登録簿の途中までと同じ = まだ届いていない (か、古い版に戻された) *)
      shared["Replay"]["Seq"] < best["Load"]["Replay"]["Seq"] &&
        best["Load"]["Replay"]["Digests"][[shared["Replay"]["Seq"]]] === shared["Replay"]["Head"], "Behind",
      True, "Diverged"],
    "Wrote" -> wrote|>];

(* 登録簿を 2 か所に書き、pin を置く。書く前に、全体をもう一度読み通して確かめる。 *)
iSVOKCommit[reg_Association, by_String] := Module[{rp = iSVOKReplay[reg], text, lp = iSVOKLocalFile["ownerkeys.json"], sp = iSVOKSharedPath[]},
  If[! TrueQ[rp["Valid"]], Return[iSVOKFail["OwnerKeyRegistryInvalid", "作った登録簿を検証できませんでした。何も書いていません。", <|"Reason" -> rp["Reason"], "AtSeq" -> rp["AtSeq"]|>]]];
  If[! StringQ[lp] || ! StringQ[sp], Return[iSVOKFail["OwnerKeyNoLocation", "登録簿の置き場所 (PrivateVault・LocalState) が解決できません。"]]];
  text = iSVOKRegText[reg];
  If[iSVOKAtomicWrite[lp, text] === $Failed, Return[iSVOKFail["OwnerKeyWriteFailed", "登録簿 (LocalState の写し) を書けませんでした。"]]];
  If[iSVOKWritePin[rp, by] === $Failed, Return[iSVOKFail["OwnerKeyPinFailed", "この機の pin を書けませんでした。鍵ストアを確かめてください。"]]];
  $iSVOKStateCache = {None, None};
  If[iSVOKAtomicWrite[sp, text] === $Failed,
    Return[iSVOKFail["OwnerKeySharedWriteFailed", "登録簿の共有の写し (PrivateVault/keyring/ownerkeys.json) を書けませんでした。この機の写しと pin は書けています。少し待って SourceVaultOwnerKeyStatus[] を見てください。"]]];
  rp];

(* ------------------------------------------------------------
   補助 svfido: ハッシュを固定したソースからコンパイルし、機ごとの LocalState に置く
   ------------------------------------------------------------ *)
iSVOKHelperSource[] := Module[{dirs},
  dirs = Select[{$iSVOKModuleDir, If[StringQ[Global`$packageDirectory], Global`$packageDirectory, ""]}, StringQ[#] && # =!= "" &];
  SelectFirst[FileNameJoin[{#, "SourceVault_info", "resources", "svfido", "svfido.cs"}] & /@ dirs, FileExistsQ, Missing["NotFound"]]];
(* 実行ファイルは毎回新しい名前でコンパイルし、記録 (Record) が今の名前とハッシュを持つ。作ったばかりの exe は Defender などが
   しばらく開いているので、同じ名前への上書き (改名) は断られることがある (2026-11-27 の試験で 1 回)。 *)
iSVOKHelperPaths[] := Module[{d = iSVOKLocalDir[], tag = StringTake[$iSVOKHelperSourceSHA256, 12]},
  If[! StringQ[d], Return[Missing["NotResolved"]]];
  <|"Dir" -> FileNameJoin[{d, "bin"}], "Tag" -> tag,
    "Record" -> FileNameJoin[{d, "bin", "svfido-" <> tag <> ".json"}], "Source" -> FileNameJoin[{d, "bin", "svfido-" <> tag <> ".cs"}]|>];
(* 走らせずに分かる状態: "Ready" | "NotBuilt" | "ExeChanged" | "SourceMissing" | "SourceMismatch" | "NotWindows" | "NoLocalState" *)
iSVOKHelperState[] := Module[{src = iSVOKHelperSource[], hp = iSVOKHelperPaths[], sb, rec, exe, eb},
  If[$OperatingSystem =!= "Windows", Return[<|"Status" -> "NotWindows"|>]];
  If[! AssociationQ[hp], Return[<|"Status" -> "NoLocalState"|>]];
  If[! StringQ[src], Return[<|"Status" -> "SourceMissing"|>]];
  sb = iSVOKReadFile[src];
  If[! ByteArrayQ[sb] || iSVOKShaHex[sb] =!= $iSVOKHelperSourceSHA256, Return[<|"Status" -> "SourceMismatch", "Source" -> src|>]];
  rec = iSVOKReadJSON[hp["Record"]];
  exe = If[AssociationQ[rec] && StringQ[Lookup[rec, "Exe", Null]] && StringMatchQ[rec["Exe"], RegularExpression["svfido-[0-9a-f]{12}-[0-9a-z]{6}\\.exe"]],
    FileNameJoin[{hp["Dir"], rec["Exe"]}], None];
  eb = If[StringQ[exe], iSVOKReadFile[exe], Missing["NoFile"]];
  If[! AssociationQ[rec] || ! ByteArrayQ[eb], Return[<|"Status" -> "NotBuilt", "Source" -> src, "Paths" -> hp|>]];
  If[Lookup[rec, "SourceSHA256", ""] =!= $iSVOKHelperSourceSHA256 || Lookup[rec, "ExeSHA256", ""] =!= iSVOKShaHex[eb],
    Return[<|"Status" -> "ExeChanged", "Source" -> src, "Paths" -> hp, "Exe" -> exe|>]];
  <|"Status" -> "Ready", "Exe" -> exe, "Source" -> src, "Paths" -> hp, "HelperVersion" -> Lookup[rec, "HelperVersion", Null],
    "ApiVersion" -> Lookup[rec, "ApiVersion", Null], "BuiltAtUTC" -> Lookup[rec, "BuiltAtUTC", Null]|>];
iSVOKHelperFailure[st_Association] := Switch[st["Status"],
  "NotWindows", iSVOKFail["OwnerKeyHelperUnavailable", "セキュリティキーの補助 svfido は Windows でだけ動きます。"],
  "NoLocalState", iSVOKFail["OwnerKeyHelperUnavailable", "LocalState の場所が解決できないので、補助 svfido を置けません。"],
  "SourceMissing", iSVOKFail["OwnerKeyHelperSourceMissing", "補助のソース SourceVault_info/resources/svfido/svfido.cs が見つかりません。"],
  "SourceMismatch", iSVOKFail["OwnerKeyHelperSourceMismatch", "補助のソース svfido.cs が、SourceVault_ownerkey.wl に固定したハッシュと合いません。コンパイルしません。ソースを変えたなら、固定したハッシュも一緒に変えてください。", <|"Source" -> Lookup[st, "Source", Null]|>],
  _, iSVOKFail["OwnerKeyHelperUnavailable", "補助 svfido を用意できませんでした。", <|"Status" -> st["Status"]|>]];
(* 補助の exe のパスを返す。無ければ (あるいはコンパイル後に変わっていれば) コンパイルし直す。 *)
iSVOKHelperReady[] := Module[{st = iSVOKHelperState[], hp, csc, tmpExe, r, ver, eb, old},
  If[st["Status"] === "Ready", Return[st["Exe"]]];
  If[! MemberQ[{"NotBuilt", "ExeChanged"}, st["Status"]], Return[iSVOKHelperFailure[st]]];
  hp = st["Paths"]; iSVOKEnsureDir[hp["Dir"]];
  csc = FileNameJoin[{With[{w = Environment["WINDIR"]}, If[StringQ[w], w, "C:\\Windows"]], "Microsoft.NET", "Framework64", "v4.0.30319", "csc.exe"}];
  If[! FileExistsQ[csc], Return[iSVOKFail["OwnerKeyHelperNoCompiler", ".NET Framework 付属の csc.exe が見つかりません。", <|"Path" -> csc|>]]];
  (* 固定したハッシュと合うことを確かめたソースを、LocalState に写してからコンパイルする *)
  Quiet @ Check[CopyFile[st["Source"], hp["Source"], OverwriteTarget -> True], Null];
  With[{cb = iSVOKReadFile[hp["Source"]]},
    If[! ByteArrayQ[cb] || iSVOKShaHex[cb] =!= $iSVOKHelperSourceSHA256,
      Return[iSVOKFail["OwnerKeyHelperBuildFailed", "補助のソースを LocalState に写せませんでした。"]]]];
  old = Lookup[st, "Exe", None];
  tmpExe = FileNameJoin[{hp["Dir"], "svfido-" <> hp["Tag"] <> "-" <> IntegerString[RandomInteger[{0, 36^6 - 1}], 36, 6] <> ".exe"}];
  r = Quiet @ Check[RunProcess[{csc, "/nologo", "/platform:x64", "/codepage:65001", "/target:exe", "/out:" <> tmpExe, hp["Source"]}], $Failed];
  If[! AssociationQ[r] || r["ExitCode"] =!= 0 || ! FileExistsQ[tmpExe],
    Quiet @ DeleteFile[tmpExe];
    Return[iSVOKFail["OwnerKeyHelperBuildFailed", "補助 svfido のコンパイルに失敗しました。", <|"Output" -> If[AssociationQ[r], StringTake[ToString[r["StandardOutput"]], UpTo[600]], Null]|>]]];
  ver = Quiet @ Check[RunProcess[{tmpExe, "version"}], $Failed];
  ver = If[AssociationQ[ver] && ver["ExitCode"] === 0, Quiet @ Check[ImportString[StringTrim[ver["StandardOutput"]], "RawJSON"], $Failed], $Failed];
  If[! AssociationQ[ver] || Lookup[ver, "Helper", ""] =!= "svfido" || ! IntegerQ[Lookup[ver, "ApiVersion", Null]],
    Quiet @ DeleteFile[tmpExe];
    Return[iSVOKFail["OwnerKeyHelperBuildFailed", "コンパイルした補助 svfido が動きませんでした (webauthn.dll を呼べません)。"]]];
  eb = iSVOKReadFile[tmpExe];
  If[! ByteArrayQ[eb] || iSVOKAtomicWrite[hp["Record"], iSVOKCanon[<|"SourceSHA256" -> $iSVOKHelperSourceSHA256, "Exe" -> FileNameTake[tmpExe],
      "ExeSHA256" -> iSVOKShaHex[eb], "HelperVersion" -> ToString @ Lookup[ver, "HelperVersion", ""], "ApiVersion" -> ver["ApiVersion"],
      "BuiltAtUTC" -> iSVOKNowIso[], "Machine" -> iSVOKMachine[]|>]] === $Failed,
    Quiet @ DeleteFile[tmpExe];
    Return[iSVOKFail["OwnerKeyHelperBuildFailed", "補助 svfido の記録を書けませんでした。"]]];
  (* 前の実行ファイルは消してみる (使用中なら残る。記録に無い名前は使わない) *)
  If[StringQ[old] && old =!= tmpExe, Quiet @ DeleteFile[old]];
  tmpExe];

SourceVaultOwnerKeyHelperBuild[] := iSVOKCatch @ Module[{exe = iSVOKHelperReady[], st},
  If[MatchQ[exe, _Failure], Return[exe]];
  st = iSVOKHelperState[];
  <|"Status" -> st["Status"], "HelperVersion" -> Lookup[st, "HelperVersion", Null], "ApiVersion" -> Lookup[st, "ApiVersion", Null],
    "BuiltAtUTC" -> Lookup[st, "BuiltAtUTC", Null], "SourceSHA256" -> $iSVOKHelperSourceSHA256|>];
SourceVaultOwnerKeyHelperBuild[___] := iSVOKFail["OwnerKeyBadArguments", "SourceVaultOwnerKeyHelperBuild[] に引数は要りません。"];

(* 補助を 1 回走らせる。待つ間もカーネルは動く (StartProcess)。期限が来たら止める。中断されても止める。 *)
iSVOKRunReal[args_List] := Module[{exe = iSVOKHelperReady[], p, t0 = AbsoluteTime[], out, code},
  If[MatchQ[exe, _Failure], Return[exe]];
  p = Quiet @ Check[StartProcess[Join[{exe}, args]], $Failed];
  If[Head[p] =!= ProcessObject, Return[iSVOKFail["OwnerKeyHelperStartFailed", "補助 svfido を起動できませんでした。"]]];
  CheckAbort[
    While[ProcessStatus[p] === "Running" && AbsoluteTime[] - t0 < $iSVOKHelperTimeout, Pause[0.1]],
    Quiet @ KillProcess[p]; Abort[]];
  If[ProcessStatus[p] === "Running", Quiet @ KillProcess[p]; Return[<|"ExitCode" -> -1, "StdOut" -> "", "TimedOut" -> True|>]];
  out = Quiet @ Check[ReadString[ProcessConnection[p, "StandardOutput"], EndOfFile], ""];
  code = Quiet @ Check[ProcessInformation[p, "ExitCode"], -1];
  <|"ExitCode" -> code, "StdOut" -> If[StringQ[out], out, ""], "TimedOut" -> False|>];
iSVOKRun[args_List] := If[iSVOKSeamQ[] && $iSVOKRunner =!= Automatic, $iSVOKRunner[args], iSVOKRunReal[args]];

(* 補助の返事 → 連想。失敗は所有者に分かる言葉の Failure に読み替える (Windows の文をそのまま見せない)。 *)
iSVOKHelperResult[r_, seconds_] := Module[{a, name, hr},
  If[MatchQ[r, _Failure], Return[r]];
  If[! AssociationQ[r], Return[iSVOKFail["OwnerKeyHelperError", "補助 svfido の返事を読めませんでした。"]]];
  If[TrueQ[Lookup[r, "TimedOut", False]],
    Return[iSVOKFail["NoPresence", "時間内にセキュリティキーの操作がありませんでした。署名は作られていません。もう一度、自分で操作を始めてください。"]]];
  a = Quiet @ Check[ImportString[StringTrim[ToString @ Lookup[r, "StdOut", ""]], "RawJSON"], $Failed];
  If[! AssociationQ[a], Return[iSVOKFail["OwnerKeyHelperError", "補助 svfido の返事を読めませんでした。", <|"ExitCode" -> Lookup[r, "ExitCode", Null]|>]]];
  If[Lookup[a, "Status", ""] === "OK", Return[a]];
  name = ToString @ Lookup[a, "Name", ""]; hr = ToUpperCase @ ToString @ Lookup[a, "HResult", ""];
  Which[
    name === "InvalidStateError" || hr === "0X8009000F",
      iSVOKFail["OwnerKeyAlreadyEnrolled", "このセキュリティキーは既に登録されています。別のキーを挿してやり直してください。"],
    name === "NotAllowedError" && seconds >= 115,
      iSVOKFail["NoPresence", "時間内にセキュリティキーの操作がありませんでした。署名は作られていません。もう一度、自分で操作を始めてください。"],
    name === "NotAllowedError",
      iSVOKFail["OwnerCancelled", "Windows の窓で取り消されたか、登録されていないキーでした。署名は作られていません。"],
    True, iSVOKFail["OwnerKeyHelperError", "セキュリティキーの操作に失敗しました。", <|"Name" -> name, "HResult" -> Lookup[a, "HResult", Null]|>]]];

(* ------------------------------------------------------------
   署名 (FE だけ。1 件ずつ)。戻り値は検証済みの <|"Signature", "Flags", "UP", "UV", "Counter", "Fingerprint", "KeyName"|>
   ------------------------------------------------------------ *)
iSVOKSignLog[purpose_String, uv_String, result_String, v_] := With[{p = iSVOKLocalFile["sign-log.jsonl"]},
  If[StringQ[p], iSVOKAppendLine[p, <|"AtUTC" -> iSVOKNowIso[], "Purpose" -> purpose, "UV" -> uv, "Result" -> result,
    "Key" -> If[AssociationQ[v], ToString @ Lookup[v, "KeyName", ""], ""], "Counter" -> If[AssociationQ[v] && IntegerQ[Lookup[v, "Counter", Null]], v["Counter"], Null]|>]]];
(* 回数は「前に見た値より大きいか」だけを見る (1 ずつ増えるとは限らない)。小さければ複製の疑いとして記録する。 *)
iSVOKNoteCounter[fp_String, counter_Integer, fresh_ : False] := Module[{p = iSVOKLocalFile["counters.json"], a, prev},
  If[! StringQ[p], Return[Null]];
  a = iSVOKReadJSON[p]; If[! AssociationQ[a], a = <||>];
  prev = Lookup[a, fp, -1];
  If[TrueQ[fresh] && IntegerQ[prev] && counter <= prev,
    iSVOKAppendLine[iSVOKLocalFile["counter-anomalies.jsonl"], <|"AtUTC" -> iSVOKNowIso[], "Fingerprint" -> fp, "Counter" -> counter, "Previous" -> prev|>]];
  If[! IntegerQ[prev] || counter > prev, a[fp] = counter; iSVOKAtomicWrite[p, iSVOKCanon[a]]];
  Null];
iSVOKNoteCounter[___] := Null;

iSVOKPurpose[payload_String] := Which[
  StringStartsQ[payload, $iSVOKTicketPrefix], "Ticket", StringStartsQ[payload, $iSVOKLogPrefix], "KeyLog",
  StringStartsQ[payload, $iSVOKProofPrefix], "Proof", True, None];

(* keys: そろえた CredentialId → 鍵の記録 (署名を頼む相手)。uv: "required" (PIN + タッチ) | "discouraged" (タッチだけ) *)
iSVOKSignWith[payload_String, uv_String, keys_Association, rpId_String, attach_String] := Module[
  {purpose = iSVOKPurpose[payload], t0, r, a, sig, v},
  If[purpose === None, Return[iSVOKFail["OwnerKeyBadPayload", "署名できるのは、所有者 ticket・登録簿の記録・確認の 3 種類だけです。"]]];
  If[! iSVOKInteractiveQ[], Return[iSVOKFail["NoFrontEnd", "セキュリティキーの署名は FE からだけ行えます (service や -script からは行いません)。"]]];
  If[keys === <||>, Return[iSVOKFail["OwnerKeyNoKeys", "署名に使える鍵が登録されていません。"]]];
  If[TrueQ[$iSVOKBusy], Return[iSVOKFail["OwnerKeyBusy", "別の署名の要求が終わっていません。署名は 1 件ずつ行います。"]]];
  t0 = AbsoluteTime[];
  r = Block[{$iSVOKBusy = True},
    iSVOKRun[{"signhash", rpId, StringRiffle[Keys[keys], ","], uv, iSVOKHex[iSVOKSha[payload]], attach}]];
  a = iSVOKHelperResult[r, AbsoluteTime[] - t0];
  If[MatchQ[a, _Failure], iSVOKSignLog[purpose, uv, First[a], None]; Return[a]];
  sig = <|"AuthData" -> ToString @ Lookup[a, "AuthDataB64", ""], "ClientDataJSON" -> ToString @ Lookup[a, "ClientDataJSONB64", ""],
    "Sig" -> ToString @ Lookup[a, "SignatureB64", ""], "CredentialId" -> ToString @ Lookup[a, "CredentialIdB64", ""]|>;
  v = iSVOKVerifyCore[payload, sig, keys, rpId];
  Which[
    ! TrueQ[v["Valid"]],
      iSVOKSignLog[purpose, uv, "Unverified:" <> v["Reason"], None];
      iSVOKFail["OwnerKeySignatureUnverified", "キーが返した署名を検証できませんでした。登録簿に無いキーかもしれません。", <|"Reason" -> v["Reason"]|>],
    ! v["UP"] || (uv === "required" && ! v["UV"]),
      iSVOKSignLog[purpose, uv, "FlagsMissing", v];
      iSVOKFail["OwnerKeySignatureUnverified", "署名に、タッチ (UP) か PIN (UV) の印がありません。", <|"Flags" -> v["Flags"]|>],
    True,
      iSVOKSignLog[purpose, uv, "OK", v];
      iSVOKNoteCounter[v["Fingerprint"], v["Counter"], True];
      Join[<|"Signature" -> sig|>, KeyTake[v, {"Flags", "UP", "UV", "Counter", "Fingerprint", "KeyName"}]]]];

(* ---- PRF つきの署名 (2026-11-27、文書 13 の Y4) ----
   1 回のタッチ + PIN で、確認の文 (Proof の前置き) への署名と、答えた鍵の PRF (hmac-secret) の値を得る。
   署名は登録簿の公開鍵で検証し、UP と UV の印を確かめてから、PRF の値を返す。PRF の値は秘密で、呼び出し側 (SourceVault_atrest.wl の
   解錠) が鍵をほどくのに使う。ファイルにも記録にも書かない (記録には用途・結果・鍵の名前・回数だけ)。 *)
iSVOKPrfSign[payload_String, salt_ByteArray, keys_Association, rpId_String, attach_String] := Module[
  {t0, r, a, sig, v, prf},
  If[! StringStartsQ[payload, $iSVOKProofPrefix], Return[iSVOKFail["OwnerKeyBadPayload", "PRF つきの署名は確認の文 (Proof) にだけ行います。"]]];
  If[Length[salt] =!= 32, Return[iSVOKFail["OwnerKeyBadArguments", "PRF の salt は 32 バイトです。"]]];
  If[! iSVOKInteractiveQ[], Return[iSVOKFail["NoFrontEnd", "セキュリティキーの操作は FE からだけ行えます (service や -script からは行いません)。"]]];
  If[keys === <||>, Return[iSVOKFail["OwnerKeyNoKeys", "使える鍵が登録されていません。"]]];
  If[TrueQ[$iSVOKBusy], Return[iSVOKFail["OwnerKeyBusy", "別の署名の要求が終わっていません。署名は 1 件ずつ行います。"]]];
  t0 = AbsoluteTime[];
  r = Block[{$iSVOKBusy = True},
    iSVOKRun[{"prfsign", rpId, StringRiffle[Keys[keys], ","], "required", iSVOKHex[iSVOKSha[payload]], iSVOKHex[Normal[salt]], attach}]];
  If[AssociationQ[r] && StringContainsQ[ToString @ Lookup[r, "StdOut", ""], "\"NoPrf\""],
    iSVOKSignLog["PRF", "required", "NoPrf", None];
    Return[iSVOKFail["OwnerKeyNoPrf", "このキーの資格情報からは PRF (hmac-secret) を取り出せませんでした。"]]];
  a = iSVOKHelperResult[r, AbsoluteTime[] - t0];
  If[MatchQ[a, _Failure], iSVOKSignLog["PRF", "required", First[a], None]; Return[a]];
  sig = <|"AuthData" -> ToString @ Lookup[a, "AuthDataB64", ""], "ClientDataJSON" -> ToString @ Lookup[a, "ClientDataJSONB64", ""],
    "Sig" -> ToString @ Lookup[a, "SignatureB64", ""], "CredentialId" -> ToString @ Lookup[a, "CredentialIdB64", ""]|>;
  v = iSVOKVerifyCore[payload, sig, keys, rpId];
  prf = With[{h = iSVOKUnhex[ToString @ Lookup[a, "PrfHex", ""]]}, If[ListQ[h] && Length[h] === 32, ByteArray[h], $Failed]];
  Which[
    ! TrueQ[v["Valid"]],
      iSVOKSignLog["PRF", "required", "Unverified:" <> v["Reason"], None];
      iSVOKFail["OwnerKeySignatureUnverified", "キーが返した署名を検証できませんでした。登録簿に無いキーかもしれません。", <|"Reason" -> v["Reason"]|>],
    ! v["UP"] || ! v["UV"],
      iSVOKSignLog["PRF", "required", "FlagsMissing", v];
      iSVOKFail["OwnerKeySignatureUnverified", "署名に、タッチ (UP) か PIN (UV) の印がありません。", <|"Flags" -> v["Flags"]|>],
    prf === $Failed,
      iSVOKSignLog["PRF", "required", "NoPrf", v];
      iSVOKFail["OwnerKeyNoPrf", "このキーの資格情報からは PRF (hmac-secret) を取り出せませんでした。"],
    True,
      iSVOKSignLog["PRF", "required", "OK", v];
      iSVOKNoteCounter[v["Fingerprint"], v["Counter"], True];
      Join[<|"PRF" -> prf, "Signature" -> sig|>, KeyTake[v, {"Flags", "UP", "UV", "Counter", "Fingerprint", "KeyName"}]]]];

(* 使用中の鍵 (この機が確かめた登録簿) の一覧: {<|Name, Fingerprint|>..}。信じていなければ Failure。atrest が受取人を決めるのに使う。 *)
iSVOKActiveKeys[] := Module[{st = iSVOKState[]},
  If[st["Status"] =!= "Trusted", Return[iSVOKFail["OwnerKeyRegistryUntrusted", "この機では、所有者の鍵の登録簿をまだ使えません。SourceVaultOwnerKeyStatus[] を見てください。", <|"Status" -> st["Status"]|>]]];
  KeyTake[#, {"Name", "Fingerprint"}] & /@ Select[Values[st["Replay"]["Keys"]], #["State"] === "Active" &]];

(* atrest の解錠・受取人の追加が呼ぶ入口。fps が All なら使用中の鍵のどれか、指紋の一覧ならその鍵だけを候補にする。 *)
iSVOKUnlockPrf[payload_String, salt_ByteArray, fps_ : All] := Module[{st = iSVOKState[], table},
  If[st["Status"] =!= "Trusted", Return[iSVOKFail["OwnerKeyRegistryUntrusted", "この機では、所有者の鍵の登録簿をまだ使えません。SourceVaultOwnerKeyStatus[] を見てください。", <|"Status" -> st["Status"]|>]]];
  table = iSVOKActiveTable[st["Replay"]["Keys"]];
  If[ListQ[fps], table = Select[table, MemberQ[fps, #["Fingerprint"]] &]];
  iSVOKPrfSign[payload, salt, table, st["Replay"]["RpId"], $iSVOKMethods[st["Replay"]["Method"]]]];

(* 確認の文への署名 (PRF なし)。atrest の古い版の鍵の破棄の承認に使う。uv "required" で PIN も求める。 *)
iSVOKSignProof[payload_String, uv : ("required" | "discouraged") : "required"] := Module[{st = iSVOKState[]},
  If[! StringStartsQ[payload, $iSVOKProofPrefix], Return[iSVOKFail["OwnerKeyBadPayload", "確認の文 (Proof) ではありません。"]]];
  If[st["Status"] =!= "Trusted", Return[iSVOKFail["OwnerKeyRegistryUntrusted", "この機では、所有者の鍵の登録簿をまだ使えません。SourceVaultOwnerKeyStatus[] を見てください。", <|"Status" -> st["Status"]|>]]];
  iSVOKSignWith[payload, uv, iSVOKActiveTable[st["Replay"]["Keys"]], st["Replay"]["RpId"], $iSVOKMethods[st["Replay"]["Method"]]]];

(* 所有者 ticket の署名 (SourceVault_autotrigger.wl が呼ぶ)。この機が確かめた登録簿の、使用中の鍵のどれかで署名する。 *)
iSVOKSignTicket[payload_String, uv : ("required" | "discouraged")] := Module[{st = iSVOKState[]},
  If[! StringStartsQ[payload, $iSVOKTicketPrefix], Return[iSVOKFail["OwnerKeyBadPayload", "所有者 ticket の文ではありません。"]]];
  If[st["Status"] =!= "Trusted", Return[iSVOKFail["OwnerKeyRegistryUntrusted", "この機では、所有者の鍵の登録簿をまだ使えません。SourceVaultOwnerKeyStatus[] を見てください。", <|"Status" -> st["Status"], "Reason" -> Lookup[st, "Reason", Null]|>]]];
  iSVOKSignWith[payload, uv, iSVOKActiveTable[st["Replay"]["Keys"]], st["Replay"]["RpId"], $iSVOKMethods[st["Replay"]["Method"]]]];
iSVOKSignTicket[___] := iSVOKFail["OwnerKeyBadArguments", "payload と \"required\" / \"discouraged\" を渡してください。"];

(* service が新しい署名方式を読み込んでいるか (manifest.resolved.wl の Packages)。分からなければ Missing。
   古い service は owner-hw の ticket を知らず、ticket つきの記録を台帳に取り込むときに落とす。 *)
iSVOKServiceLoadsQ[] := Module[{f, dir, m},
  f = SelectFirst[{"SourceVault`ServiceManagerPrivate`iServiceRuntimeDir"},
    Length[Names[#]] > 0 && Length[DownValues[Evaluate[Symbol[Identity[#]]]]] > 0 &, None];
  If[f === None, Return[Missing["ServiceManagerNotLoaded"]]];
  dir = Quiet @ Check[Symbol[Identity[f]]["sourcevault"], $Failed];
  If[! StringQ[dir] || ! DirectoryQ[dir], Return[Missing["NoService"]]];
  m = iSVOKReadJSON[FileNameJoin[{dir, "manifest.resolved.wl"}]];
  If[! AssociationQ[m] || ! ListQ[Lookup[m, "Packages", Null]], Return[Missing["NoManifest"]]];
  MemberQ[m["Packages"], "SourceVault_ownerkey.wl"]];

(* 所有者 ticket をセキュリティキーで発行できるか (autotrigger の窓が選択肢を決めるのに使う)。キーには触れない。 *)
iSVOKSigningReady[] := Module[{st = iSVOKState[], h},
  Which[
    st["Status"] =!= "Trusted", <|"Ready" -> False, "Reason" -> "Registry" <> st["Status"]|>,
    iSVOKActiveTable[st["Replay"]["Keys"]] === <||>, <|"Ready" -> False, "Reason" -> "NoActiveKey"|>,
    ! iSVOKInteractiveQ[], <|"Ready" -> False, "Reason" -> "NoFrontEnd"|>,
    iSVOKSeamQ[] && $iSVOKRunner =!= Automatic, <|"Ready" -> True, "Reason" -> "OK"|>,
    (h = iSVOKHelperState[]["Status"]; ! MemberQ[{"Ready", "NotBuilt", "ExeChanged"}, h]), <|"Ready" -> False, "Reason" -> "Helper" <> h|>,
    iSVOKServiceLoadsQ[] === False, <|"Ready" -> False, "Reason" -> "ServiceOutdated"|>,
    True, <|"Ready" -> True, "Reason" -> "OK"|>]];

(* ------------------------------------------------------------
   公開: 検証
   ------------------------------------------------------------ *)
Options[SourceVaultOwnerKeyVerifyAssertion] = {"RequireUV" -> False, "AllowStates" -> {"Active"}};
SourceVaultOwnerKeyVerifyAssertion[payload_String, sig_Association, OptionsPattern[]] := Module[
  {st = iSVOKState[], keys, table, v, state, allow = OptionValue["AllowStates"]},
  If[st["Status"] =!= "Trusted", Return[<|"Valid" -> False, "Reason" -> "RegistryUntrusted", "RegistryStatus" -> st["Status"]|>]];
  keys = st["Replay"]["Keys"];
  table = Association[iSVOKCredKey[#["CredentialId"]] -> # & /@ Values[keys]];
  v = iSVOKVerifyCore[payload, sig, table, st["Replay"]["RpId"]];
  If[! TrueQ[v["Valid"]], Return[v]];
  state = keys[v["Fingerprint"]]["State"];
  v = Join[v, <|"State" -> state, "ClosedAtUTC" -> Lookup[keys[v["Fingerprint"]], "ClosedAtUTC", None]|>];
  Which[
    ! MemberQ[If[ListQ[allow], allow, {"Active"}], state], Join[v, <|"Valid" -> False, "Reason" -> "Signer" <> state|>],
    ! v["UP"], Join[v, <|"Valid" -> False, "Reason" -> "PresenceMissing"|>],
    TrueQ[OptionValue["RequireUV"]] && ! v["UV"], Join[v, <|"Valid" -> False, "Reason" -> "VerificationMissing"|>],
    True, v]];
SourceVaultOwnerKeyVerifyAssertion[___] := <|"Valid" -> False, "Reason" -> "Malformed"|>;

(* ------------------------------------------------------------
   公開: 登録・失効・この機での確認・動作確認
   ------------------------------------------------------------ *)
iSVOKAsk[kind_String, text_String] := Which[
  iSVOKSeamQ[] && $iSVOKPrompt =!= Automatic, TrueQ[$iSVOKPrompt[kind, text]],
  TrueQ[$Notebooks], TrueQ[Quiet @ Check[DialogInput[Evaluate[iSVOKAskCells[text]], Evaluate[Sequence @@ $iSVOKAskWindow]], False]],
  True, False];
(* DialogInput は HoldAll。セルの並びと設定を Evaluate で評価してから渡す。DialogNotebook を渡すと窓の既定の WindowSize -> All が
   先に置かれて効く (iATAsk と同じ。2026-12-11、文書 16 の 11.32.10 節) *)
(* 文面は窓のテキストのセルにして、窓の幅で折り返す (2026-12-11、文書 16 の 11.32.6 節。iATAsk と同じ形)。
   11-28 の形 (ChoiceDialog の中の幅 520 の Pane) は、所有者の FE で窓が中身より狭く描かれ、右が切れた *)
$iSVOKAskWindow = {WindowTitle -> "SourceVault owner key", WindowSize -> {560, All},
  WindowElements -> {"VerticalScrollBar"}, WindowFrameElements -> {"CloseBox", "ResizeArea"}};
iSVOKAskCells[text_String] := {
  TextCell[Style["所有者のセキュリティキー (SourceVault)", Bold, 13, RGBColor[0.75, 0.3, 0.1]], "Text"],
  TextCell[text, "Text", FontSize -> 11, LineSpacing -> {1.15, 0}],
  ExpressionCell[ChoiceButtons[{"進める", "取消"}, {DialogReturn[True], DialogReturn[False]}], TextAlignment -> Right]};
iSVOKNeedFE[fn_String] := If[! iSVOKInteractiveQ[],
  iSVOKBail[iSVOKFail["NoFrontEnd", fn <> " は FE からだけ行えます (Windows の窓で PIN とタッチを求めます)。"]]];
iSVOKKeyLine[k_Association] := ToString[Lookup[k, "Name", ""]] <> "  [" <> ToString[Lookup[k, "State", ""]] <> "]  指紋 " <> iSVOKShortFp[k["Fingerprint"]];
iSVOKSigOf[s_Association] := s["Signature"];

Options[SourceVaultOwnerKeyEnroll] = {"Method" -> "YubiKey5"};
SourceVaultOwnerKeyEnroll[name_String, OptionsPattern[]] := iSVOKCatch @ Module[
  {st, rp, reg, method, attach, rpId, genesisQ, exclude, t0, cr, att, key, entry, payload, proof, end, newReg, res, own},
  iSVOKNeedFE["SourceVaultOwnerKeyEnroll"];
  If[! StringMatchQ[name, RegularExpression["[A-Za-z0-9][A-Za-z0-9_-]{0,31}"]],
    iSVOKBail[iSVOKFail["OwnerKeyBadName", "鍵の名前は半角の英数字・- ・_ で 32 文字までにしてください (例: \"main\"、\"spare\")。"]]];
  st = iSVOKState[];
  Switch[st["Status"],
    "NoRegistry", genesisQ = True; method = OptionValue["Method"]; rpId = $iSVOKRpId; exclude = "-",
    "Trusted", genesisQ = False; rp = st["Replay"]; reg = st["Registry"]; method = rp["Method"]; rpId = rp["RpId"];
      If[MemberQ[Lookup[Values[rp["Keys"]], "Name"], name],
        iSVOKBail[iSVOKFail["OwnerKeyNameTaken", "その名前の鍵は既に登録簿にあります。別の名前にしてください。", <|"Name" -> name|>]]];
      If[st["SharedCopy"] === "Diverged",
        iSVOKBail[iSVOKFail["OwnerKeyDiverged", "共有の登録簿が、この機の登録簿と食い違っています。先に SourceVaultOwnerKeyStatus[] で確かめてください。"]]];
      exclude = StringRiffle[iSVOKCredKey[#["CredentialId"]] & /@ Values[rp["Keys"]], ","],
    _, iSVOKBail[iSVOKFail["OwnerKeyRegistryUntrusted",
      "登録簿はありますが、この機ではまだ確かめていません。先に SourceVaultOwnerKeyTrust[] を行ってください (別の機で登録した鍵を、この機で使えるようにします)。",
      <|"Reason" -> Lookup[st, "Reason", Null]|>]]];
  If[! KeyExistsQ[$iSVOKMethods, method],
    iSVOKBail[iSVOKFail["OwnerKeyBadMethod", "Method は \"YubiKey5\" か \"SecurityKey\" です (Windows Hello はまだ扱いません)。", <|"Method" -> method|>]]];
  attach = $iSVOKMethods[method];
  If[! iSVOKAsk["EnrollStart", "鍵 \"" <> name <> "\" を登録します" <> If[genesisQ, " (最初の鍵。登録簿を新しく作ります)", " (登録簿に足します)"] <> "。\n\n" <>
      "1. 登録するセキュリティキーだけを挿してください。\n2. 「進める」を押すと Windows の窓が出ます。PIN を入れ、キーに触れてください (2 回)。" <>
      If[genesisQ, "", "\n3. その後、登録済みの鍵で承認します (もう 1 回、PIN とタッチ)。"] <>
      "\n\nFIDO2 の PIN が未設定のキーでは、Windows が PIN の設定を求めます。"],
    iSVOKBail[iSVOKFail["OwnerCancelled", "登録を取り消しました。何も書いていません。"]]];
  (* 1. 資格情報を作る (PIN + タッチ)。登録済みのキーなら、キーが断る *)
  t0 = AbsoluteTime[];
  cr = iSVOKHelperResult[Block[{$iSVOKBusy = True}, iSVOKRun[{"create", rpId, "required", attach, name, exclude}]], AbsoluteTime[] - t0];
  If[MatchQ[cr, _Failure], iSVOKBail[cr]];
  att = iSVOKParseAttested[iSVOKB64[ToString @ Lookup[cr, "AuthDataB64", ""]], rpId];
  If[! AssociationQ[att] || iSVOKCredKey[att["CredentialId"]] =!= iSVOKCredKey[ToString @ Lookup[cr, "CredentialIdB64", ""]],
    iSVOKBail[iSVOKFail["OwnerKeyUnsupported", "キーが返した公開鍵の形を読めませんでした (ES256 の鍵だけを扱います)。何も書いていません。"]]];
  If[BitAnd[att["Flags"], 5] =!= 5,
    iSVOKBail[iSVOKFail["OwnerKeyNoPIN", "PIN の確認なしで資格情報が作られました。FIDO2 の PIN を設定してから、やり直してください。何も書いていません。"]]];
  If[TrueQ[Lookup[cr, "ResidentKey", False]] && attach === "cross",
    iSVOKBail[iSVOKFail["OwnerKeyUnsupported", "キーに保存される種類の資格情報が作られました。想定と違うので登録しません。"]]];
  key = <|"Name" -> name, "Fingerprint" -> att["Fingerprint"], "Scheme" -> "webauthn-es256", "CredentialId" -> att["CredentialId"],
    "X" -> att["X"], "Y" -> att["Y"], "AAGUID" -> att["AAGUID"], "Attachment" -> attach, "Uses" -> {"H1", "H2"},
    "HmacSecret" -> TrueQ[Lookup[cr, "HmacSecretExtension", False]] || TrueQ[Lookup[cr, "PrfEnabled", False]]|>;
  own = <|iSVOKCredKey[key["CredentialId"]] -> key|>;
  entry = If[genesisQ,
    <|"Seq" -> 1, "Op" -> "Genesis", "Method" -> method, "RpId" -> rpId, "Key" -> key, "AtUTC" -> iSVOKNowIso[], "Machine" -> iSVOKMachine[], "Prev" -> "genesis"|>,
    <|"Seq" -> rp["Seq"] + 1, "Op" -> "Enroll", "Key" -> key, "AtUTC" -> iSVOKNowIso[], "Machine" -> iSVOKMachine[], "Prev" -> rp["Head"]|>];
  payload = iSVOKLogPayload[entry];
  (* 2. 新しい鍵自身の署名 (PIN + タッチ): 公開鍵を正しく読めたことと、この鍵で PIN つきの署名ができることを確かめる *)
  proof = iSVOKSignWith[payload, "required", own, rpId, attach];
  If[MatchQ[proof, _Failure], iSVOKBail[proof]];
  If[genesisQ,
    newReg = <|"Format" -> $iSVOKFormat, "RpId" -> rpId, "Log" -> {Append[entry, "Endorsement" -> iSVOKSigOf[proof]]}|>,
    (* 3. 登録済みの鍵での承認 (PIN + タッチ) *)
    If[! iSVOKAsk["EnrollEndorse", "新しい鍵 \"" <> name <> "\" (指紋 " <> iSVOKShortFp[key["Fingerprint"]] <> ") の署名を確かめました。\n\n" <>
        "次に、登録済みの鍵で承認します。登録済みのキー (" <> StringRiffle[Keys[iSVOKNamesOf[iSVOKActiveTable[rp["Keys"]]]], "・"] <>
        " のどれか) を挿してから「進める」を押し、PIN を入れてキーに触れてください。"],
      iSVOKBail[iSVOKFail["OwnerCancelled", "登録を取り消しました。何も書いていません。"]]];
    end = iSVOKSignWith[payload, "required", iSVOKActiveTable[rp["Keys"]], rpId, attach];
    If[MatchQ[end, _Failure], iSVOKBail[end]];
    newReg = Append[reg, "Log" -> Append[reg["Log"], Join[entry, <|"Endorsement" -> iSVOKSigOf[end], "KeyProof" -> iSVOKSigOf[proof]|>]]]];
  res = iSVOKCommit[newReg, If[genesisQ, "Genesis", "Enroll"]];
  If[MatchQ[res, _Failure], iSVOKBail[res]];
  <|"Status" -> "Enrolled", "Name" -> name, "Fingerprint" -> key["Fingerprint"], "ShortFingerprint" -> iSVOKShortFp[key["Fingerprint"]],
    "Genesis" -> genesisQ, "Seq" -> res["Seq"], "ActiveKeys" -> Length[iSVOKActiveTable[res["Keys"]]],
    "Next" -> If[Length[iSVOKActiveTable[res["Keys"]]] < 2,
      "予備の鍵を挿して SourceVaultOwnerKeyEnroll[\"spare\"] を行ってください。指紋は紙にも控えてください。",
      "指紋を紙 (回復キーの紙と同じ所) に控えてください。2 台目の機では SourceVaultOwnerKeyTrust[] を行います。"]|>];
SourceVaultOwnerKeyEnroll[___] := iSVOKFail["OwnerKeyBadArguments", "SourceVaultOwnerKeyEnroll[\"main\"] のように、鍵の名前を渡してください。"];
iSVOKNamesOf[table_Association] := Association[Lookup[#, "Name", ""] -> True & /@ Values[table]];

Options[SourceVaultOwnerKeyRevoke] = {"Mode" -> "Revoke", "Reason" -> ""};
SourceVaultOwnerKeyRevoke[name_String, OptionsPattern[]] := iSVOKCatch @ Module[
  {st, rp, target, mode = OptionValue["Mode"], signers, entry, end, res},
  iSVOKNeedFE["SourceVaultOwnerKeyRevoke"];
  If[! MemberQ[{"Revoke", "Retire"}, mode], iSVOKBail[iSVOKFail["OwnerKeyBadArguments", "Mode は \"Revoke\" か \"Retire\" です。"]]];
  st = iSVOKState[];
  If[st["Status"] =!= "Trusted", iSVOKBail[iSVOKFail["OwnerKeyRegistryUntrusted", "この機では、所有者の鍵の登録簿をまだ使えません。SourceVaultOwnerKeyStatus[] を見てください。"]]];
  rp = st["Replay"];
  target = SelectFirst[Values[rp["Keys"]], #["Name"] === name && #["State"] === "Active" &, None];
  If[target === None, iSVOKBail[iSVOKFail["OwnerKeyNotFound", "その名前の使用中の鍵は登録簿にありません。", <|"Name" -> name|>]]];
  signers = KeySelect[iSVOKActiveTable[rp["Keys"]], # =!= iSVOKCredKey[target["CredentialId"]] &];
  If[signers === <||>, iSVOKBail[iSVOKFail["OwnerKeyLastKey", "最後の 1 本は外せません。先に別の鍵を登録してください (両方を失くしたときは、紙の回復の手順で登録簿を作り直します)。"]]];
  If[! iSVOKAsk["Revoke", "鍵 \"" <> name <> "\" (指紋 " <> iSVOKShortFp[target["Fingerprint"]] <> ") を" <>
      If[mode === "Revoke", "失効させます (この鍵の署名は、以後どの機でも受け付けません)", "退役させます (新しい ticket には使えなくなります)"] <>
      "。\n\n別の鍵 (" <> StringRiffle[Keys[iSVOKNamesOf[signers]], "・"] <> ") を挿してから「進める」を押し、PIN を入れてキーに触れてください。"],
    iSVOKBail[iSVOKFail["OwnerCancelled", "取り消しました。何も書いていません。"]]];
  entry = <|"Seq" -> rp["Seq"] + 1, "Op" -> mode, "Fingerprint" -> target["Fingerprint"], "Reason" -> ToString[OptionValue["Reason"]],
    "AtUTC" -> iSVOKNowIso[], "Machine" -> iSVOKMachine[], "Prev" -> rp["Head"]|>;
  end = iSVOKSignWith[iSVOKLogPayload[entry], "required", signers, rp["RpId"], $iSVOKMethods[rp["Method"]]];
  If[MatchQ[end, _Failure], iSVOKBail[end]];
  res = iSVOKCommit[Append[st["Registry"], "Log" -> Append[st["Registry"]["Log"], Append[entry, "Endorsement" -> iSVOKSigOf[end]]]], mode];
  If[MatchQ[res, _Failure], iSVOKBail[res]];
  <|"Status" -> If[mode === "Revoke", "Revoked", "Retired"], "Name" -> name, "Fingerprint" -> target["Fingerprint"], "Seq" -> res["Seq"],
    "ActiveKeys" -> Length[iSVOKActiveTable[res["Keys"]]], "SignedBy" -> end["KeyName"]|>];
SourceVaultOwnerKeyRevoke[___] := iSVOKFail["OwnerKeyBadArguments", "SourceVaultOwnerKeyRevoke[\"spare\"] のように、鍵の名前を渡してください。"];

SourceVaultOwnerKeyTrust[] := iSVOKCatch @ Module[{st = iSVOKState[], cand, rp, table, payload, pr, lp},
  iSVOKNeedFE["SourceVaultOwnerKeyTrust"];
  Switch[st["Status"],
    "NoRegistry", iSVOKBail[iSVOKFail["OwnerKeyNoRegistry", "登録簿がありません。最初の鍵は SourceVaultOwnerKeyEnroll[\"main\"] で登録します。"]],
    "Trusted",
      (* 共有の写しが無い・遅れているときは、この機の登録簿 (確かめ済み) を書き直す。食い違いは直さない *)
      Return[<|"Status" -> "AlreadyTrusted", "Seq" -> st["Replay"]["Seq"], "Keys" -> (iSVOKKeyLine /@ Values[st["Replay"]["Keys"]]),
        "SharedCopy" -> If[MemberQ[{"Missing", "Behind"}, st["SharedCopy"]],
          $iSVOKStateCache = {None, None};
          If[iSVOKAtomicWrite[iSVOKSharedPath[], iSVOKRegText[st["Registry"]]] === $Failed, "RepairFailed", "Repaired"],
          st["SharedCopy"]]|>],
    _, Null];
  cand = Lookup[st, "Candidate", None];
  If[! AssociationQ[cand],
    cand = SelectFirst[{iSVOKLoad[iSVOKSharedPath[]], iSVOKLoad[iSVOKLocalFile["ownerkeys.json"]]}, AssociationQ[#] && TrueQ[#["Replay"]["Valid"]] &, None]];
  If[! AssociationQ[cand],
    iSVOKBail[iSVOKFail["OwnerKeyRegistryInvalid", "検証できる登録簿が見つかりません (壊れているか、途中が書き換えられています)。", <|"Reason" -> Lookup[st, "Reason", Null]|>]]];
  rp = cand["Replay"]; table = iSVOKActiveTable[rp["Keys"]];
  If[table === <||>, iSVOKBail[iSVOKFail["OwnerKeyNoKeys", "登録簿に使用中の鍵がありません。"]]];
  If[! iSVOKAsk["Trust", "この機で、所有者の鍵の登録簿を確かめます。登録簿の鍵:\n\n" <> StringRiffle[iSVOKKeyLine /@ Values[rp["Keys"]], "\n"] <>
      "\n\n指紋が紙に控えた値と同じことを確かめてから、登録済みのキーを挿して「進める」を押し、PIN を入れてキーに触れてください。"],
    iSVOKBail[iSVOKFail["OwnerCancelled", "取り消しました。何も書いていません。"]]];
  payload = $iSVOKProofPrefix <> StringRiffle[{"trust", rp["Genesis"], rp["Head"], iSVOKMachine[], iSVOKNonce[]}, "\n"];
  pr = iSVOKSignWith[payload, "required", table, rp["RpId"], $iSVOKMethods[rp["Method"]]];
  If[MatchQ[pr, _Failure], iSVOKBail[pr]];
  lp = iSVOKLocalFile["ownerkeys.json"];
  If[! StringQ[lp] || iSVOKAtomicWrite[lp, iSVOKRegText[cand["Registry"]]] === $Failed,
    iSVOKBail[iSVOKFail["OwnerKeyWriteFailed", "登録簿 (LocalState の写し) を書けませんでした。"]]];
  If[iSVOKWritePin[rp, "ProofOfPossession"] === $Failed, iSVOKBail[iSVOKFail["OwnerKeyPinFailed", "この機の pin を書けませんでした。鍵ストアを確かめてください。"]]];
  <|"Status" -> "Trusted", "Seq" -> rp["Seq"], "ProvedBy" -> pr["KeyName"], "Keys" -> (iSVOKKeyLine /@ Values[rp["Keys"]])|>];
SourceVaultOwnerKeyTrust[___] := iSVOKFail["OwnerKeyBadArguments", "SourceVaultOwnerKeyTrust[] に引数は要りません。"];

Options[SourceVaultOwnerKeySelfTest] = {"UserVerification" -> False};
SourceVaultOwnerKeySelfTest[OptionsPattern[]] := iSVOKCatch @ Module[{st = iSVOKState[], rp, uv, t0 = AbsoluteTime[], r},
  iSVOKNeedFE["SourceVaultOwnerKeySelfTest"];
  If[st["Status"] =!= "Trusted", iSVOKBail[iSVOKFail["OwnerKeyRegistryUntrusted", "この機では、所有者の鍵の登録簿をまだ使えません。SourceVaultOwnerKeyStatus[] を見てください。", <|"Reason" -> Lookup[st, "Reason", Null]|>]]];
  rp = st["Replay"]; uv = If[TrueQ[OptionValue["UserVerification"]], "required", "discouraged"];
  r = iSVOKSignWith[$iSVOKProofPrefix <> StringRiffle[{"selftest", iSVOKMachine[], iSVOKNonce[]}, "\n"], uv,
    iSVOKActiveTable[rp["Keys"]], rp["RpId"], $iSVOKMethods[rp["Method"]]];
  If[MatchQ[r, _Failure], iSVOKBail[r]];
  <|"Status" -> "OK", "KeyName" -> r["KeyName"], "UP" -> r["UP"], "UV" -> r["UV"], "Counter" -> r["Counter"], "Seconds" -> Round[AbsoluteTime[] - t0, 0.1]|>];
SourceVaultOwnerKeySelfTest[___] := iSVOKFail["OwnerKeyBadArguments", "SourceVaultOwnerKeySelfTest[] か SourceVaultOwnerKeySelfTest[\"UserVerification\" -> True]。"];

(* ------------------------------------------------------------
   公開: 状態 (キーにも補助にも触れない)
   ------------------------------------------------------------ *)
iSVOKRecent[file_String, seconds_] := Module[{p = iSVOKLocalFile[file], now = AbsoluteTime[]},
  If[! StringQ[p], Return[{}]];
  Select[iSVOKReadLines[p], Function[a, With[{t = iSVOKIsoToAbs[Lookup[a, "AtUTC", ""]]}, NumericQ[t] && now - t <= seconds]]]];
SourceVaultOwnerKeyStatus[] := Module[{st = iSVOKState[], h = iSVOKHelperState[], rp, keys, svc = iSVOKServiceLoadsQ[], ready, advice = {}, active = 0, recent, anomalies},
  rp = If[st["Status"] === "Trusted", st["Replay"], With[{c = Lookup[st, "Candidate", None]}, If[AssociationQ[c], c["Replay"], None]]];
  keys = If[AssociationQ[rp], Function[k, <|"Name" -> k["Name"], "State" -> k["State"], "Fingerprint" -> iSVOKShortFp[k["Fingerprint"]],
      "Uses" -> Lookup[k, "Uses", {}], "EnrolledAtUTC" -> Lookup[k, "EnrolledAtUTC", ""], "EnrolledOn" -> Lookup[k, "EnrolledOn", ""]|>] /@ Values[rp["Keys"]], {}];
  If[st["Status"] === "Trusted", active = Count[keys, KeyValuePattern["State" -> "Active"]]];
  ready = iSVOKSigningReady[];
  recent = iSVOKRecent["sign-log.jsonl", 86400];
  anomalies = With[{p = iSVOKLocalFile["counter-anomalies.jsonl"]}, If[StringQ[p], Length[iSVOKReadLines[p]], 0]];
  If[MemberQ[{"SourceMissing", "SourceMismatch", "NotWindows", "NoLocalState"}, h["Status"]],
    AppendTo[advice, "補助 svfido を用意できません (" <> h["Status"] <> ")。SourceVaultOwnerKeyHelperBuild[] の説明を見てください。"]];
  Switch[st["Status"],
    "NoRegistry", AppendTo[advice, "鍵が未登録です。主の鍵を挿して SourceVaultOwnerKeyEnroll[\"main\"] を行ってください。"],
    "Untrusted", AppendTo[advice, Switch[Lookup[st, "Reason", ""],
      "NoPin", "登録簿はありますが、この機ではまだ確かめていません。登録済みのキーを挿して SourceVaultOwnerKeyTrust[] を行ってください。",
      "GenesisMismatch", "登録簿が、この機で確かめたものと別物に差し替わっています。使いません。心当たりが無ければ、Dropbox の版の履歴で ownerkeys.json を確かめてください。",
      "Rollback", "登録簿が、この機で確かめた版より古い版に戻されています。使いません。同期が済むのを待つか、Dropbox の版の履歴を確かめてください。",
      "RegistryMissing", "登録簿のファイルが見つかりません (pin はあります)。Dropbox の同期か、版の履歴を確かめてください。",
      _, "登録簿か pin を検証できません (" <> ToString[Lookup[st, "Reason", ""]] <> ")。心当たりがあれば SourceVaultOwnerKeyTrust[] で確かめ直せます。"]],
    "Trusted",
      If[active < 2, AppendTo[advice, "使用中の鍵が 1 本だけです。予備の鍵を挿して SourceVaultOwnerKeyEnroll[\"spare\"] を行ってください。"]];
      If[st["SharedCopy"] =!= "InSync", AppendTo[advice, "共有の登録簿 (PrivateVault/keyring/ownerkeys.json) が、この機の登録簿と同じではありません (" <> st["SharedCopy"] <> ")。"]]];
  If[svc === False, AppendTo[advice, "この機の service が古いコードで動いています。SourceVaultRestartService[\"sourcevault\"] の後で、セキュリティキーの ticket を使えます。"]];
  If[anomalies > 0, AppendTo[advice, "署名の回数が前より小さい署名がありました (" <> ToString[anomalies] <> " 件)。キーの複製の疑いがあります。LocalState の owner-keys/counter-anomalies.jsonl を見てください。"]];
  <|"Machine" -> iSVOKMachine[],
    "Helper" -> KeyTake[h, {"Status", "HelperVersion", "ApiVersion", "BuiltAtUTC"}],
    "Registry" -> <|"Status" -> st["Status"], "Reason" -> Lookup[st, "Reason", None], "Seq" -> If[AssociationQ[rp], rp["Seq"], 0],
      "Method" -> If[AssociationQ[rp], rp["Method"], None], "ActiveKeys" -> active, "Keys" -> keys, "SharedCopy" -> Lookup[st, "SharedCopy", None]|>,
    "Service" -> <|"LoadsOwnerKey" -> svc|>,
    "SigningReady" -> ready["Ready"], "SigningReason" -> ready["Reason"],
    "Signatures24h" -> Length[recent], "SignaturesFailed24h" -> Count[recent, a_ /; Lookup[a, "Result", ""] =!= "OK"],
    "CounterAnomalies" -> anomalies, "Advice" -> advice|>];
SourceVaultOwnerKeyStatus[___] := iSVOKFail["OwnerKeyBadArguments", "SourceVaultOwnerKeyStatus[] に引数は要りません。"];

(* ------------------------------------------------------------
   NBAccess の承認の対象 (モデルが書いたコードから呼ぶと承認を求める)。Windows の窓を出す関数と、登録簿を書く関数。
   ------------------------------------------------------------ *)
Quiet @ Check[
  If[Length[DownValues[NBAccess`NBRegisterApprovalHeads]] > 0,
    NBAccess`NBRegisterApprovalHeads[{"SourceVaultOwnerKeyEnroll", "SourceVaultOwnerKeyRevoke", "SourceVaultOwnerKeyTrust",
      "SourceVaultOwnerKeySelfTest", "SourceVaultOwnerKeyHelperBuild"}]], Null];

(* ------------------------------------------------------------
   privacy の契約 (SourceVault_privacy.wl の宣言の表)。このモジュールは私的なデータ (メール・ノート・成績など) を読まない。
   扱うのは、所有者のセキュリティキーの公開鍵・指紋・鍵の名前・機の名前・時刻・回数だけ。
   privacy 層が無い環境 (このモジュールだけを読む単体の試験、service の一部) では何もしない。
   ------------------------------------------------------------ *)
iSVOKRegisterPrivacyContracts[] := Quiet @ Check[
  If[Length[DownValues[SourceVault`SourceVaultRegisterPrivacyContract]] > 0,
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Internal", "Module" -> "SourceVault_ownerkey.wl", "NoDataFlow" -> Last[#]|>] &,
      {{"SourceVaultOwnerKeyStatus", "補助の状態、登録簿の状態、鍵の名前・状態・指紋の先頭、機の名前、署名の回数を返す。秘密鍵はキーの中にあり、ここには無い。私的なデータは読まない。"},
       {"SourceVaultOwnerKeyHelperBuild", "補助のソースをコンパイルし、状態・版・時刻・ソースのハッシュを返す。私的なデータは読まない。"},
       {"SourceVaultOwnerKeyEnroll", "キーが返した公開鍵を登録簿に書き、鍵の名前・指紋・件数を返す。PIN は Windows の窓が受け取り、このカーネルには来ない。私的なデータは読まない。"},
       {"SourceVaultOwnerKeyRevoke", "登録簿に失効の記録を足し、鍵の名前・指紋・件数を返す。私的なデータは読まない。"},
       {"SourceVaultOwnerKeyTrust", "登録簿を確かめてこの機の pin を書き、鍵の名前・状態・指紋の先頭を返す。私的なデータは読まない。"},
       {"SourceVaultOwnerKeySelfTest", "試しの署名を検証し、鍵の名前・印・回数・秒数を返す。署名する文は用途・機の名前・乱数だけ。私的なデータは読まない。"},
       {"SourceVaultOwnerKeyVerifyAssertion", "呼び出し側が渡した文と署名を公開鍵で検証し、真偽・理由・印・回数・指紋・鍵の名前を返す。保管先は登録簿と pin しか読まない。"}}]], Null];
iSVOKRegisterPrivacyContracts[];

End[];
EndPackage[];
