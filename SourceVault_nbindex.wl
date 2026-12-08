(* ::Package:: *)

(* SourceVault_nbindex.wl -- ノートブックの暗号化したセルの索引 (文書 16 の 6 章、Inc6 の核と Inc6b。2026-12-04)

   文字コード: UTF-8 (SourceVault.wl の補助ファイルの一覧から $CharacterEncoding = "UTF-8" で読まれる)。
   前提: SourceVault_atrest.wl (鍵の組 nbindex と ByteArray の入口)・SourceVault_nbenc.wl (置物の読み取り)。FE に依らない。

   索引は、引ける人ごとの段に分かれる (6.1 節)。この版が持つのは 2 つ。
     I0  スキーマの段  置物セルの場所 (ノートブック・CellUUID)・PL・種類・列名・代入する記号・所有者のラベル。
                       鍵なしで作る。平文。この機の LocalState/nbindex/i0.json (ノートブックのファイルから作り直せる派生データ)。
                       置物の 1 行の PL はスキーマの PL (0.3、所有者の決定 D6)。索引の行は、ノートブックのパス・名前も出すので、
                       行の PL はノートブックの PL との高い方 (公開可と宣言 0.4 / 宣言なし 0.5 / Private と宣言 1.0。Inc6b)。
     I3  セキュリティキーの段  段 1 のセルの文 (氏名・学籍番号・点数を含む)。鍵の組 nbindex の公開鍵で暗号化 (SVEF v2)。
                       PrivateVault/nbindex/shards/<CellUUID>-<暗号文のハッシュの先頭>.sve (セル 1 個 = 断片 1 個)
                       PrivateVault/nbindex/segments/seg-<時刻>-<乱数>.sve (断片をまとめた区画) と .json (中の断片の名前。平文)

   決めごと
   - 書く (SourceVaultNBIndexWriteShard) のにキーは要らない (公開鍵)。セルを暗号化した所が、平文が手元にあるうちに呼ぶ。
   - 引く (SourceVaultNotebookSearch) とき、アクセスレベルが 0.95 未満なら I0 だけ。0.95 以上なら、用途 nbindex-search で
     窓 1 回 + PIN + タッチ 1 回で I3 を復号し、メモリの中で引く。鍵は atrest が呼び出しの中で捨てる。
     復号した索引は、開いた評価の中だけ・使わない 60 秒・最長 10 分、このカーネルのメモリに置く (所有者の決定 D7)。
     尋ねられない評価 (Dynamic・既定の Button・裏のタスク・FE の無いカーネル = MCP や service) では I3 を引けず、メモリの索引も使えない。
   - 復号した断片は JSON として読む (式として評価しない)。断片・区画のファイル名は決まった形だけを受ける
     (Dropbox の競合コピーのような名前は読まない)。
   - 生きているセルは I0 で分かる (CellUUID と暗号文のハッシュが、どこかのノートブックにある)。対応する置物が見つからない断片は
     結果に出さない。まとめ (SourceVaultNBIndexMerge) は、既定では断片を落とさない。落とすのは、この機でフォルダ全体の走査が
     済んでいるときに "DropAbsent" -> True を渡したときだけ。
   - 横断検索 (SourceVaultSummaries・関連リンク) には provider "notebookcells" として I0 の行だけを出す (種別 notebookcell)。
     横断検索は I3 を開かない (セキュリティキーを求めない)。セルの中身で引くのは SourceVaultNotebookSearch だけ。
   - 検索語はどこにも記録しない (氏名でありうる)。atrest の記録に残るのは、用途・鍵の名前・件数だけ。 *)

BeginPackage["SourceVault`", {"NBAccess`"}];

SourceVaultNBIndexNoteNotebook::usage =
  "SourceVaultNBIndexNoteNotebook[path] は閉じた .nb を読み直して、その中の置物セル (暗号化したセル) の平文の情報を索引 I0 に記録する。鍵は要らない。式を評価しない。\n" <>
  "\"IfChanged\" -> True は、前に読んだときからファイルの更新時刻と大きさが変わっていなければ読まない (ノートブックの索引 SourceVaultIndexNotebook がこの形で呼ぶ)。\n" <>
  "戻り値は <|\"Status\" -> \"OK\" | \"Removed\" | \"Unchanged\", \"Path\", \"Key\", \"Count\", \"Skipped\", \"DuplicateUUIDs\"|> か Failure。";
SourceVaultNBIndexScan::usage =
  "SourceVaultNBIndexScan[dir | file | {..}] はフォルダ (下のフォルダも) の .nb を回して索引 I0 を更新する。変わっていないファイル (更新時刻と大きさ) は読まない。\n" <>
  "\"TimeBudget\" -> 秒 (既定 20) を過ぎたら途中で止まり、\"Complete\" -> False を返す (もう一度呼ぶと続きから)。\"Force\" -> True で全部読み直す。\n" <>
  "SourceVaultNBIndexScan[] は $onWork と $offWork を回す。大きいフォルダの最初の走査は時間がかかるので、FE のセルの評価に長い予算で入れない。";
SourceVaultNBIndexCells::usage =
  "SourceVaultNBIndexCells[] は索引 I0 の行 (ノートブック・CellUUID・PL・スキーマ・ラベル・索引 I3 にあるか) の一覧を返す。\"AccessLevel\" -> 数 (既定 0.5) より PL の高い行は返さない (行の PL はノートブックの宣言で決まる: 公開可 0.4・宣言なし 0.5・Private 1.0)。\"Notebook\" -> path でそのノートブックの分だけ。";
SourceVaultNBIndexSchemaSearch::usage =
  "SourceVaultNBIndexSchemaSearch[検索語] は索引 I0 (スキーマの段) だけを引く。キーに触れず、何も尋ねない。当てる先は、ノートブックの名前・種類・列名・代入する記号・ラベル。\n" <>
  "\"AccessLevel\" -> 数 (既定 0.5)、\"Limit\" -> 件数。戻り値は <|\"Status\", \"Results\" -> {行..}, \"Total\", \"Withheld\"|>。";
SourceVaultNBIndexWriteShard::usage =
  "SourceVaultNBIndexWriteShard[平文のセル, 置物セル] は、セルの文を索引 I3 の断片として鍵の組 nbindex の公開鍵で暗号化して書く。キーは要らない。\n" <>
  "\"Value\" -> 値 を渡すと、箱でなく値から文を作る。同じ断片がすでにあれば書かない (\"Status\" -> \"Exists\")。\n" <>
  "鍵の組の準備ができていなければ Failure で、平文はどこにも書かない。";
SourceVaultNBIndexMissing::usage =
  "SourceVaultNBIndexMissing[] は、索引 I0 にあって索引 I3 に断片の無い置物セルの一覧を返す。SourceVaultNBIndexMissing[path] はそのノートブックの分だけ。キーは要らない。";
SourceVaultNBIndexStatus::usage =
  "SourceVaultNBIndexStatus[] は索引の数 (ノートブック・置物セル・断片・区画・未索引・全体を走査したフォルダ) と、メモリに開いている索引の残り時間を返す。パスや中身は返さない。";
SourceVaultNBIndexMerge::usage =
  "SourceVaultNBIndexMerge[] は索引 I3 の断片を区画にまとめる (用途 nbindex-merge で窓 1 回 + PIN + タッチ 1 回。検索で開いている間なら尋ねない)。\n" <>
  "新しい区画を書いて確かめてから、まとめた断片と古い区画を消す。\"DropAbsent\" -> True は、どのノートブックにも置物の無い断片を落とす (この機でフォルダ全体の走査が 24 時間以内に済んでいるときだけ)。";
SourceVaultNBIndexClose::usage =
  "SourceVaultNBIndexClose[] は、メモリに開いている索引 I3 (復号した文) を捨てる。";
SourceVaultNotebookSearch::usage =
  "SourceVaultNotebookSearch[検索語, \"AccessLevel\" -> L] はノートブックの暗号化したセルを引く。\n" <>
  "L < 0.95: 索引 I0 (スキーマ) だけ。上の段に引いていない索引があることを \"Secure\" に返す。\n" <>
  "L >= 0.95: セキュリティキーで索引 I3 を復号し (窓 1 回 + PIN + タッチ 1 回)、セルの文を引く。FE のセルの評価か Method -> \"Queued\" の Button から呼ぶ。\n" <>
  "戻り値は <|\"Status\", \"AccessLevel\", \"Tiers\", \"Results\" -> {<|\"Tier\", \"Notebook\", \"CellUUID\", \"PrivacyLevel\", \"Line\", \"Snippet\", \"Hits\", ..|>..}, \"Counts\", \"Secure\", \"PrivacyLevel\"|>。\n" <>
  "検索語は空白で区切った語の全部を含むセルに当たる (全角と半角・大文字と小文字・語の中の空白の違いは無視)。検索語は記録しない。";
SourceVaultCoursePersonLookup::usage =
  "SourceVaultCoursePersonLookup[氏名か学籍番号, \"AccessLevel\" -> L] は、学生を名簿 (履修者)・成績簿・ノートブックの暗号化したセルから引いて並べる。
" <>
  "L = 1: 全部の科目の名簿から、学籍番号か氏名に語の全部が当たる人を探し、科目ごとの成績簿の行を付ける。ノートブックも引くときは、名簿を読む前に索引を開き、索引・名簿・成績の鍵を 1 つの窓と 1 回の PIN + タッチでほどく (名簿と成績の鍵は、この評価の中・使わない 60 秒・最長 10 分だけ持つ。索引の暗号化した断片が無い・ノートブックを引かないときは、名簿・成績の鍵の組ごとに尋ねる)。
" <>
  "L < 1: 名簿と成績 (PL 1.0) は読まない。ノートブックの側は SourceVaultNotebookSearch と同じ (0.95 以上でセルの中身、未満でスキーマだけ)。
" <>
  "\"Lectures\" -> {科目..} で科目を絞る。\"Gradebook\" -> False で成績を付けない。\"Notebooks\" -> False でノートブックを引かない。\"Limit\" -> 人数 (既定 20)。
" <>
  "戻り値は <|\"Status\", \"AccessLevel\", \"People\" -> {<|\"StudentID\", \"StudentName\", \"Lectures\" -> {<|\"Lecture\", \"Status\", \"Gradebook\"|>..}|>..}, \"Course\", \"Notebooks\", \"Secure\", \"PrivacyLevel\"|>。検索語は記録しない。";
$SourceVaultNBIndexMaxChars::usage =
  "$SourceVaultNBIndexMaxChars は、索引 I3 の断片 1 個に入れるセルの文の上限の文字数 (既定 60000)。";
$SourceVaultNBIndexMergeThreshold::usage =
  "$SourceVaultNBIndexMergeThreshold は、検索で索引 I3 を開いたときに自動でまとめる断片の数 (既定 16。これ以上あればまとめる)。";

Begin["`NBIndexPrivate`"];

If[! IntegerQ[$SourceVaultNBIndexMaxChars], $SourceVaultNBIndexMaxChars = 60000];
If[! IntegerQ[$SourceVaultNBIndexMergeThreshold], $SourceVaultNBIndexMergeThreshold = 16];

$iNBXGroup = "nbindex";
$iNBXTier1 = 0.95;
$iNBXCaps = <|"IdleSeconds" -> 60, "MaxSeconds" -> 600|>;   (* 読むときの問い合わせと同じ (D7) *)
$iNBXSegmentChars = 4000000;                                  (* 区画 1 つに入れる文の上限 *)
$iNBXAbsentGraceSeconds = 7*86400;
$iNBXScanFreshSeconds = 86400;
If[! ValueQ[$iNBXOpen], $iNBXOpen = None];
If[! ValueQ[$iNBXSweepTask], $iNBXSweepTask = None];
If[! ValueQ[$iNBXI0], $iNBXI0 = None];
If[! ValueQ[$iNBXI0Stamp], $iNBXI0Stamp = None];

iNBXFail[tag_String, msg_String, extra_Association : <||>] := Failure[tag, Join[<|"MessageTemplate" -> msg|>, extra]];
iNBXIso[] := DateString[Now, "ISODateTime", TimeZone -> 0] <> "Z";
iNBXAssoc[x_Association] := x;
iNBXAssoc[x : {(_Rule | _RuleDelayed) ...}] := Association[x];
iNBXAssoc[_] := <||>;
iNBXDefinedQ[f_Symbol] := Length[DownValues[f]] > 0;
SetAttributes[iNBXDefinedQ, HoldFirst];

(* ------------------------------------------------------------
   場所とファイル
   ------------------------------------------------------------ *)
iNBXRoot[key_String] := With[{r = Quiet @ Check[SourceVault`SourceVaultRoot[key], $Failed]}, If[StringQ[r] && StringLength[r] > 0, r, $Failed]];
iNBXVaultDir[] := With[{r = iNBXRoot["PrivateVault"]}, If[StringQ[r], FileNameJoin[{r, "nbindex"}], $Failed]];
iNBXLocalDir[] := With[{r = iNBXRoot["LocalState"]}, If[StringQ[r], FileNameJoin[{r, "nbindex"}], $Failed]];
iNBXEnsureDir[d_String] := (If[! DirectoryQ[d], Quiet @ CreateDirectory[d, CreateIntermediateDirectories -> True]]; DirectoryQ[d]);

(* 開いたままの流れを使い回さない。読んだ長さをファイルの大きさと照らす *)
iNBXReadBytes[path_String] := Module[{s, b, n},
  n = Quiet @ Check[FileByteCount[path], $Failed];
  If[! IntegerQ[n], Return[$Failed]];
  If[n === 0, Return[ByteArray[{}]]];
  s = Quiet @ Check[OpenRead[path, BinaryFormat -> True], $Failed];
  If[Head[s] =!= InputStream, Return[$Failed]];
  b = Quiet @ Check[ReadByteArray[s], $Failed];
  Quiet @ Close[s];
  If[ByteArrayQ[b] && Length[b] === n, b, $Failed]];

(* 一時ファイル (同じフォルダ) → 読み直して一致 → 改名 *)
iNBXWriteBytes[path_String, bytes_ByteArray] := Module[{tmp, s, ok},
  If[! iNBXEnsureDir[DirectoryName[path]], Return[$Failed]];
  tmp = path <> ".tmp." <> IntegerString[RandomInteger[{0, 36^8 - 1}], 36, 8];
  s = Quiet @ Check[OpenWrite[tmp, BinaryFormat -> True], $Failed];
  If[Head[s] =!= OutputStream, Return[$Failed]];
  Quiet @ BinaryWrite[s, bytes];
  Quiet @ Close[s];
  If[iNBXReadBytes[tmp] =!= bytes, Quiet @ DeleteFile[tmp]; Return[$Failed]];
  ok = Quiet @ Check[RenameFile[tmp, path, OverwriteTarget -> True]; True, False];
  If[! TrueQ[ok], Quiet @ DeleteFile[tmp]; Return[$Failed]];
  path];

(* JSON (式として評価しない形)。None・Missing は null にする *)
iNBXJSONSafe[a_Association] := Association[KeyValueMap[ToString[#1] -> iNBXJSONSafe[#2] &, a]];
iNBXJSONSafe[l_List] := iNBXJSONSafe /@ l;
iNBXJSONSafe[x : (_String | _Integer | True | False | Null)] := x;
iNBXJSONSafe[x_Real] := x;
iNBXJSONSafe[x_Rational] := N[x];
iNBXJSONSafe[_] := Null;
iNBXJSONBytes[x_] := With[{b = Quiet @ Check[ExportByteArray[iNBXJSONSafe[x], "RawJSON", "Compact" -> True], $Failed]}, If[ByteArrayQ[b], b, $Failed]];
iNBXJSONRead[b_ByteArray] := If[Length[b] === 0, $Failed, Quiet @ Check[ImportByteArray[b, "RawJSON"], $Failed]];
iNBXJSONRead[_] := $Failed;

iNBXUUIDQ[s_String] := StringMatchQ[s, RegularExpression["[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"]];
iNBXUUIDQ[_] := False;
iNBXDigestQ[s_String] := StringMatchQ[s, RegularExpression["sha256:[0-9a-f]{64}"]];
iNBXDigestQ[_] := False;
(* 断片の名前 = <CellUUID>-<暗号文のハッシュの先頭 16 桁> *)
iNBXDocName[uuid_String, dg_String] := uuid <> "-" <> StringTake[StringDrop[dg, 7], 16];
iNBXShardNameQ[s_String] := StringMatchQ[s, RegularExpression["[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}-[0-9a-f]{16}"]];
iNBXShardNameQ[_] := False;
iNBXSegmentNameQ[s_String] := StringMatchQ[s, RegularExpression["seg-[0-9]{14}-[0-9a-z]{8}"]];
iNBXSegmentNameQ[_] := False;

iNBXShardDir[] := With[{d = iNBXVaultDir[]}, If[StringQ[d], FileNameJoin[{d, "shards"}], $Failed]];
iNBXSegmentDir[] := With[{d = iNBXVaultDir[]}, If[StringQ[d], FileNameJoin[{d, "segments"}], $Failed]];
iNBXSveNames[dir_, okQ_] := If[StringQ[dir] && DirectoryQ[dir], Select[FileBaseName /@ FileNames["*.sve", dir], okQ], {}];
iNBXStrayCount[dir_, okQ_] := If[StringQ[dir] && DirectoryQ[dir], Count[FileBaseName /@ FileNames["*.sve", dir], n_ /; ! okQ[n]], 0];
iNBXShardNames[] := iNBXSveNames[iNBXShardDir[], iNBXShardNameQ];
iNBXSegmentNames[] := iNBXSveNames[iNBXSegmentDir[], iNBXSegmentNameQ];
iNBXShardFile[name_String] := FileNameJoin[{iNBXShardDir[], name <> ".sve"}];
iNBXSegmentFile[name_String] := FileNameJoin[{iNBXSegmentDir[], name <> ".sve"}];
iNBXManifestFile[name_String] := FileNameJoin[{iNBXSegmentDir[], name <> ".json"}];

(* 区画の中の断片の名前 (平文の一覧。I0 にある情報と同じもの)。読めない一覧は空とみなす *)
iNBXManifestMembers[name_String] := With[{j = iNBXJSONRead[iNBXReadBytes[iNBXManifestFile[name]]]},
  If[AssociationQ[j], Select[Replace[Lookup[j, "Members", {}], Except[_List] -> {}], iNBXShardNameQ], {}]];
(* 索引 I3 に断片のあるセルの名前 (鍵なし) *)
iNBXIndexedNames[] := Union[iNBXShardNames[], Join @@ (iNBXManifestMembers /@ iNBXSegmentNames[])];

(* ------------------------------------------------------------
   I0 (スキーマの段): この機の LocalState/nbindex/i0.json
   <|"V", "Notebooks" -> <|キー -> <|"Path", "NormPath", "NotebookPrivate", "NotebookPL", "ScannedAt", "Cells" -> {..}, "DuplicateUUIDs"|>|>,
     "Seen" -> <|正規化したパス -> {更新時刻, 大きさ}|>, "FullScans" -> <|正規化したフォルダ -> 時刻|>|>
   V 2 (Inc6b): ノートブック単位の PL ("NotebookPL") を持つ。V 1 のファイルは空として読み、次の走査で作り直す
   ------------------------------------------------------------ *)
$iNBXI0Version = 2;
iNBXNormPath[p_String] := ToLowerCase[StringReplace[ExpandFileName[p], "\\" -> "/"]];
(* ノートブックのキー: SourceVault.wl があれば機をまたいで変わらない NotebookRef、無ければパスのハッシュ *)
iNBXNotebookKey[path_String] := Module[{n = "SourceVault`Private`iNotebookRefFromPath", r = $Failed},
  If[Names[n] =!= {},
    With[{f = Symbol[Identity[n]]}, If[Length[DownValues[f]] > 0, r = Quiet @ Check[f[path], $Failed]]]];
  If[StringQ[r] && StringLength[r] > 0, r, "nb-path-" <> StringTake[Hash[iNBXNormPath[path], "SHA256", "HexString"], 16]]];

iNBXI0File[] := With[{d = iNBXLocalDir[]}, If[StringQ[d], FileNameJoin[{d, "i0.json"}], $Failed]];
iNBXI0Empty[] := <|"V" -> $iNBXI0Version, "Notebooks" -> <||>, "Seen" -> <||>, "FullScans" -> <||>|>;
iNBXFileStamp[f_String] := If[FileExistsQ[f] && ! DirectoryQ[f],
  {Round[Quiet @ Check[AbsoluteTime[FileDate[f, "Modification"]], 0]], Quiet @ Check[FileByteCount[f], 0]}, None];

iNBXCellRecOKQ[c_] := AssociationQ[c] && iNBXUUIDQ[Lookup[c, "CellUUID", None]] && iNBXDigestQ[Lookup[c, "PayloadDigest", None]];
iNBXNotebookRecOKQ[r_] := AssociationQ[r] && StringQ[Lookup[r, "Path", None]] && ListQ[Lookup[r, "Cells", None]];
iNBXI0Clean[x_] := Module[{a = iNBXAssoc[x], nbs},
  If[Lookup[a, "V", None] =!= $iNBXI0Version, Return[iNBXI0Empty[]]];
  nbs = Select[iNBXAssoc[Lookup[a, "Notebooks", <||>]], iNBXNotebookRecOKQ];
  nbs = Map[Function[r, Append[r, "Cells" -> Select[r["Cells"], iNBXCellRecOKQ]]], nbs];
  <|"V" -> $iNBXI0Version, "Notebooks" -> Select[nbs, Length[#["Cells"]] > 0 &],
    "Seen" -> Select[iNBXAssoc[Lookup[a, "Seen", <||>]], MatchQ[#, {_Integer, _Integer}] &],
    "FullScans" -> Select[iNBXAssoc[Lookup[a, "FullScans", <||>]], StringQ]|>];

iNBXI0Load[] := Module[{f = iNBXI0File[], st, j},
  If[! StringQ[f], Return[iNBXI0Empty[]]];
  st = iNBXFileStamp[f];
  If[AssociationQ[$iNBXI0] && st === $iNBXI0Stamp, Return[$iNBXI0]];
  j = If[st === None, $Failed, iNBXJSONRead[iNBXReadBytes[f]]];
  $iNBXI0 = If[AssociationQ[j], iNBXI0Clean[j], iNBXI0Empty[]];
  $iNBXI0Stamp = st;
  $iNBXI0];
iNBXI0Save[db_Association] := Module[{f = iNBXI0File[], b = iNBXJSONBytes[db]},
  If[! StringQ[f] || ! ByteArrayQ[b] || iNBXWriteBytes[f, b] === $Failed, Return[$Failed]];
  $iNBXI0 = db; $iNBXI0Stamp = iNBXFileStamp[f];
  f];

(* 置物の平文の情報 → I0 の 1 セル。形の合わないもの (CellUUID・ハッシュ) は None *)
iNBXJSONSchema[s_] := With[{a = iNBXAssoc[s]}, If[a === <||>, Null, iNBXJSONSafe[a]]];
iNBXCellRec[info_Association] := Module[{uuid = Lookup[info, "CellUUID", None], dg = Lookup[info, "PayloadDigest", None]},
  If[! iNBXUUIDQ[uuid] || ! iNBXDigestQ[dg], Return[None]];
  <|"CellUUID" -> uuid, "PayloadDigest" -> dg, "Name" -> iNBXDocName[uuid, dg],
    "PrivacyLevel" -> With[{p = Lookup[info, "PrivacyLevel", None]}, If[NumericQ[p], N[p], Null]],
    "PLOrigin" -> With[{o = Lookup[info, "PLOrigin", None]}, If[StringQ[o], o, Null]],
    "Style" -> With[{o = Lookup[info, "OriginalStyle", None]}, If[StringQ[o], o, Null]],
    "KeyVersion" -> With[{v = Lookup[info, "KeyVersion", None]}, If[IntegerQ[v], v, Null]],
    "Schema" -> iNBXJSONSchema[Lookup[info, "Schema", None]],
    "Label" -> With[{l = Lookup[info, "Label", None]}, If[StringQ[l], StringTake[l, UpTo[200]], Null]],
    "ModifiedAt" -> With[{m = Lookup[info, "ModifiedAt", None]}, If[StringQ[m], m, Null]]|>];
iNBXCellRec[_] := None;

(* 置物の印の無いファイルは読み込まない (大きいノートブックを式にしない)。確かめられないときは「ある」とみなす *)
iNBXHasMarkerQ[abs_String] := Quiet @ Check[FindList[abs, "\"NBEnc\"", 1] =!= {}, True];

(* ノートブック単位の PL。NBAccess の決まり (NBFileSpec) と同じ数にする:
     クラウドに出してよいと宣言 (CloudPublishable -> True) → 0.4 / 宣言なし → 0.5 (ローカルだけ) / 出さないと宣言 (False) → 1.0
   「機密セルが混ざると上がる」決まりは使わない (暗号化セルのあるノートブックが全部 1.0 になり、スキーマの段が意味を失う。セルの中身は行に出ない)。
   宣言を確かめられないとき (NBAccess が無い・読めない) と、nbenc が Private と読んだとき (規則の一覧の形の宣言も拾う) は 1.0 *)
iNBXNotebookPL[abs_String, nbPrivate_] := Module[{d = $Failed},
  If[nbPrivate =!= False, Return[1.]];
  If[iNBXDefinedQ[NBAccess`NBGetCloudPublishable], d = Quiet @ Check[NBAccess`NBGetCloudPublishable[abs], $Failed]];
  Which[d === True, 0.4, d === False, 1., d === Missing["NotDeclared"], 0.5, True, 1.]];

(* 1 冊を読む。<|"Rec" -> 記録か None (置物が無い), "Skipped", "DuplicateUUIDs"|> か Failure。db は変えない *)
iNBXScanOne[abs_String] := Module[{r, cells, recs, priv},
  If[! iNBXDefinedQ[SourceVault`SourceVaultNBEncFileCells],
    Return[iNBXFail["NBEncModuleAbsent", "SourceVault_nbenc.wl が読み込まれていません。"]]];
  If[! iNBXHasMarkerQ[abs], Return[<|"Rec" -> None, "Skipped" -> 0, "DuplicateUUIDs" -> {}|>]];
  r = Quiet @ Check[SourceVault`SourceVaultNBEncFileCells[abs], $Failed];
  If[! AssociationQ[r] || Lookup[r, "Status", None] =!= "OK",
    Return[iNBXFail["ScanFailed", "ノートブックを読めませんでした (ほかのプロセスが書いている途中か、式として読めない)。前の記録はそのままにします。",
      <|"Reason" -> If[MatchQ[r, _Failure], First[r], "Unreadable"]|>]]];
  cells = Replace[Lookup[r, "Cells", {}], Except[_List] -> {}];
  recs = DeleteCases[iNBXCellRec /@ cells, None];
  priv = Lookup[r, "NotebookPrivate", True] =!= False;
  <|"Rec" -> If[recs === {}, None,
      <|"Path" -> abs, "NormPath" -> iNBXNormPath[abs], "NotebookPrivate" -> priv, "NotebookPL" -> iNBXNotebookPL[abs, priv],
        "ScannedAt" -> iNBXIso[], "Cells" -> recs, "DuplicateUUIDs" -> Select[Replace[Lookup[r, "DuplicateUUIDs", {}], Except[_List] -> {}], StringQ]|>],
    "Skipped" -> Length[cells] - Length[recs],
    "DuplicateUUIDs" -> Select[Replace[Lookup[r, "DuplicateUUIDs", {}], Except[_List] -> {}], StringQ]|>];

(* db に 1 冊の結果を入れる (保存はしない) *)
iNBXI0Put[db_Association, abs_String, stamp_, rec_] := Module[{d = db, key = iNBXNotebookKey[abs], np = iNBXNormPath[abs]},
  (* キーの並びを変えない (Append は、すでにあるキーを末尾へ移す。並びが変わると「変わっていない」と判定できない) *)
  d["Seen"] = If[stamp === None, KeyDrop[d["Seen"], np], Module[{seen = d["Seen"]}, seen[np] = stamp; seen]];
  (* 同じファイルが別のキーで入っていたら (キーの作り方が変わった後)、そちらも外す *)
  d["Notebooks"] = With[{rest = Select[KeyDrop[d["Notebooks"], key], Lookup[#, "NormPath", ""] =!= np &]},
    If[AssociationQ[rec], Append[rest, key -> rec], rest]];
  d];

(* "IfChanged" -> True: 前に読んだときから更新時刻と大きさが変わっていなければ、ファイルを読まない
   (ノートブックの索引 SourceVaultIndexNotebook から、1 冊ごとに呼ばれる)。索引が変わらないときは、ファイルに書かない *)
Options[SourceVaultNBIndexNoteNotebook] = {"IfChanged" -> False};
SourceVaultNBIndexNoteNotebook[path_String, OptionsPattern[]] := Module[{abs = ExpandFileName[path], st, one, db, old, key},
  If[! StringQ[iNBXI0File[]], Return[iNBXFail["NoLocalState", "LocalState の場所が分かりません (SourceVault の根が解決できない)。"]]];
  st = iNBXFileStamp[abs];
  old = iNBXI0Load[];
  key = iNBXNotebookKey[abs];
  If[st === None,
    db = iNBXI0Put[old, abs, None, None];
    If[db =!= old && iNBXI0Save[db] === $Failed, Return[iNBXFail["WriteFailed", "索引 I0 を書けませんでした。"]]];
    Return[<|"Status" -> "Removed", "Path" -> abs, "Key" -> key, "Count" -> 0, "Skipped" -> 0, "DuplicateUUIDs" -> {}|>]];
  If[TrueQ[OptionValue["IfChanged"]] && Lookup[old["Seen"], iNBXNormPath[abs], None] === st,
    Return[<|"Status" -> "Unchanged", "Path" -> abs, "Key" -> key,
      "Count" -> With[{r = SelectFirst[Values[old["Notebooks"]], Lookup[#, "NormPath", ""] === iNBXNormPath[abs] &, None]},
        If[AssociationQ[r], Length[r["Cells"]], 0]],
      "Skipped" -> 0, "DuplicateUUIDs" -> {}|>]];
  one = iNBXScanOne[abs];
  If[FailureQ[one], Return[one]];
  db = iNBXI0Put[old, abs, st, one["Rec"]];
  If[db =!= old && iNBXI0Save[db] === $Failed, Return[iNBXFail["WriteFailed", "索引 I0 を書けませんでした。"]]];
  <|"Status" -> "OK", "Path" -> abs, "Key" -> key, "Count" -> If[AssociationQ[one["Rec"]], Length[one["Rec"]["Cells"]], 0],
    "Skipped" -> one["Skipped"], "DuplicateUUIDs" -> one["DuplicateUUIDs"]|>];
SourceVaultNBIndexNoteNotebook[___] := iNBXFail["BadArguments", "SourceVaultNBIndexNoteNotebook[path] の形で渡してください。"];

iNBXDefaultRoots[] := Select[
  {Quiet @ Check[Symbol[Identity["Global`$onWork"]], None], Quiet @ Check[Symbol[Identity["Global`$offWork"]], None]},
  StringQ[#] && DirectoryQ[#] &];

Options[SourceVaultNBIndexScan] = {"TimeBudget" -> 20, "Force" -> False, "Exclude" -> {}};
SourceVaultNBIndexScan[opts : OptionsPattern[]] := With[{roots = iNBXDefaultRoots[]},
  If[roots === {}, iNBXFail["NoRoots", "$onWork・$offWork のフォルダが見つかりません。フォルダを渡してください: SourceVaultNBIndexScan[dir]。"],
    SourceVaultNBIndexScan[roots, opts]]];
SourceVaultNBIndexScan[root_String, opts : OptionsPattern[]] := SourceVaultNBIndexScan[{root}, opts];
SourceVaultNBIndexScan[roots : {__String}, OptionsPattern[]] := Module[
  {budget = OptionValue["TimeBudget"], force = TrueQ[OptionValue["Force"]], excl = OptionValue["Exclude"], t0 = AbsoluteTime[], db, dirs, files, stamps,
   pending, complete = True, scanned = 0, failed = {}, removed = 0, known, gone, exclQ},
  If[! (NumericQ[budget] && budget > 0), Return[iNBXFail["BadArguments", "\"TimeBudget\" は正の数 (秒) です。"]]];
  If[! StringQ[iNBXI0File[]], Return[iNBXFail["NoLocalState", "LocalState の場所が分かりません (SourceVault の根が解決できない)。"]]];
  excl = Select[Flatten[{excl}], StringQ];
  exclQ = Function[f, AnyTrue[excl, StringMatchQ[FileNameTake[f], #, IgnoreCase -> True] &]];
  dirs = Select[ExpandFileName /@ roots, DirectoryQ];
  files = DeleteDuplicates[Join[
    Join @@ (FileNames["*.nb", #, Infinity] & /@ dirs),
    Select[ExpandFileName /@ roots, ! DirectoryQ[#] && FileExistsQ[#] && StringEndsQ[#, ".nb", IgnoreCase -> True] &]]];
  files = Select[files, ! exclQ[#] &];
  db = iNBXI0Load[];
  stamps = Association[# -> iNBXFileStamp[#] & /@ files];
  pending = Select[files, force || Lookup[db["Seen"], iNBXNormPath[#], None] =!= stamps[#] &];
  Do[
    If[AbsoluteTime[] - t0 > budget, complete = False; Break[]];
    With[{one = iNBXScanOne[f]},
      If[FailureQ[one],
        AppendTo[failed, <|"Path" -> f, "Reason" -> Lookup[one[[2]], "Reason", First[one]]|>],
        db = iNBXI0Put[db, f, stamps[f], one["Rec"]]; scanned++]],
    {f, pending}];
  (* 走査したフォルダの下で、無くなったファイルの記録を外す *)
  known = AssociationMap[True &, iNBXNormPath /@ files];
  Scan[Function[dir, With[{prefix = iNBXNormPath[dir] <> "/"},
      gone = Select[Join[Keys[db["Seen"]], Lookup[Values[db["Notebooks"]], "NormPath", {}]],
        StringStartsQ[#, prefix] && ! KeyExistsQ[known, #] && ! exclQ[#] &];
      If[gone =!= {},
        removed += Count[Values[db["Notebooks"]], r_ /; MemberQ[gone, Lookup[r, "NormPath", ""]]];
        db["Seen"] = KeyDrop[db["Seen"], gone];
        db["Notebooks"] = Select[db["Notebooks"], ! MemberQ[gone, Lookup[#, "NormPath", ""]] &]]]], dirs];
  (* フォルダ全体を読み終えた時刻 (読めなかったファイルがあれば付けない) *)
  If[complete && failed === {}, Scan[Function[dir, db["FullScans"] = Append[db["FullScans"], iNBXNormPath[dir] -> iNBXIso[]]], dirs]];
  If[iNBXI0Save[db] === $Failed, Return[iNBXFail["WriteFailed", "索引 I0 を書けませんでした。"]]];
  (* 読めなかったファイルのパスを返す。どのノートブックか確かめられないので、いちばん厳しい PL で記録する *)
  If[failed =!= {}, iNBXNotePrivacy[1.]];
  <|"Status" -> "OK", "Complete" -> complete, "Files" -> Length[files], "Scanned" -> scanned, "Unchanged" -> Length[files] - Length[pending],
    "Remaining" -> Length[pending] - scanned - Length[failed],
    "Notebooks" -> Length[db["Notebooks"]], "EncryptedCells" -> Total[Length[#["Cells"]] & /@ Values[db["Notebooks"]]],
    "Removed" -> removed, "Failed" -> failed, "Seconds" -> Round[AbsoluteTime[] - t0, 0.01],
    "Next" -> If[complete, "走査が済みました。", "時間の予算で止まりました。もう一度呼ぶと続きから読みます。"]|>];
SourceVaultNBIndexScan[___] := iNBXFail["BadArguments", "SourceVaultNBIndexScan[フォルダか .nb のパス (か、その一覧)] の形で渡してください。"];

(* I0 の行 (1 セル = 1 行)。行はノートブックのパス・名前とスキーマを出すので、行の PL は
   スキーマの PL (0.3) とノートブック単位の PL (0.4 / 0.5 / 1.0) の高い方。ノートブックの PL が分からない記録は 1.0 *)
iNBXSchemaPL[] := With[{p = NBAccess`$NBEncryptedCellSchemaPrivacyLevel}, If[NumericQ[p], N[p], 0.3]];
iNBXRowNotebookPL[row_Association] := If[TrueQ[Lookup[row, "NotebookPrivate", True]], 1.,
  With[{p = Lookup[row, "NotebookPL", None]}, If[NumericQ[p] && 0 <= p <= 1, N[p], 1.]]];
iNBXRowPL[row_Association] := Max[iNBXSchemaPL[], iNBXRowNotebookPL[row]];
iNBXI0Rows[] := Module[{db = iNBXI0Load[]},
  Join @@ KeyValueMap[Function[{key, rec},
      Function[c, Join[<|"Notebook" -> rec["Path"], "NotebookKey" -> key, "NotebookPrivate" -> TrueQ[Lookup[rec, "NotebookPrivate", True]],
          "NotebookPL" -> Lookup[rec, "NotebookPL", Null]|>, c]] /@ rec["Cells"]],
    db["Notebooks"]]];

iNBXLine[row_Association] := Module[{info = <|"PrivacyLevel" -> Lookup[row, "PrivacyLevel", None], "Schema" -> Lookup[row, "Schema", None]|>, l = None},
  If[iNBXDefinedQ[NBAccess`NBEncryptedCellLine], l = Quiet @ Check[NBAccess`NBEncryptedCellLine[info], None]];
  If[StringQ[l], l, "[暗号化セル]"]];

iNBXPublicRow[row_Association, indexed_Association] := <|
  "Tier" -> "I0", "Notebook" -> row["Notebook"], "NotebookKey" -> row["NotebookKey"], "CellUUID" -> row["CellUUID"],
  "PrivacyLevel" -> iNBXRowPL[row], "CellPrivacyLevel" -> Lookup[row, "PrivacyLevel", Null],
  "PLOrigin" -> Lookup[row, "PLOrigin", Null], "Style" -> Lookup[row, "Style", Null],
  "Line" -> iNBXLine[row], "Label" -> Lookup[row, "Label", Null], "Schema" -> Lookup[row, "Schema", Null],
  "KeyVersion" -> Lookup[row, "KeyVersion", Null], "ModifiedAt" -> Lookup[row, "ModifiedAt", Null],
  "Indexed" -> KeyExistsQ[indexed, row["Name"]]|>;

iNBXNotePrivacy[pl_] := If[NumericQ[pl] && pl > 0 && iNBXDefinedQ[SourceVault`SourceVaultNotePrivacy],
  Quiet @ Check[SourceVault`SourceVaultNotePrivacy[pl], Null]];

iNBXALOK[al_] := NumericQ[al] && 0 <= al <= 1;

Options[SourceVaultNBIndexCells] = {"AccessLevel" -> 0.5, "Notebook" -> All};
SourceVaultNBIndexCells[OptionsPattern[]] := Module[{al = OptionValue["AccessLevel"], nb = OptionValue["Notebook"], rows, indexed, out},
  If[! iNBXALOK[al], Return[iNBXFail["BadArguments", "\"AccessLevel\" は 0〜1 の数です。"]]];
  rows = iNBXI0Rows[];
  If[StringQ[nb], With[{np = iNBXNormPath[nb]}, rows = Select[rows, iNBXNormPath[#["Notebook"]] === np &]]];
  rows = Select[rows, iNBXRowPL[#] <= al &];
  indexed = AssociationMap[True &, iNBXIndexedNames[]];
  out = iNBXPublicRow[#, indexed] & /@ rows;
  If[out =!= {}, iNBXNotePrivacy[Max[Lookup[out, "PrivacyLevel"]]]];
  out];
SourceVaultNBIndexCells[___] := iNBXFail["BadArguments", "SourceVaultNBIndexCells[] か、\"AccessLevel\"・\"Notebook\" のオプションを渡してください。"];

SourceVaultNBIndexMissing[] := SourceVaultNBIndexMissing[All];
SourceVaultNBIndexMissing[nb : (_String | All)] := Module[{rows = iNBXI0Rows[], indexed = AssociationMap[True &, iNBXIndexedNames[]], out},
  If[StringQ[nb], With[{np = iNBXNormPath[nb]}, rows = Select[rows, iNBXNormPath[#["Notebook"]] === np &]]];
  out = iNBXPublicRow[#, indexed] & /@ Select[rows, ! KeyExistsQ[indexed, #["Name"]] &];
  If[out =!= {}, iNBXNotePrivacy[Max[Lookup[out, "PrivacyLevel"]]]];
  out];
SourceVaultNBIndexMissing[___] := iNBXFail["BadArguments", "SourceVaultNBIndexMissing[] か SourceVaultNBIndexMissing[path] の形で渡してください。"];

(* ------------------------------------------------------------
   当て方: 全角と半角・大文字と小文字・語の中の空白の違いを無視した部分一致。語は空白で区切り、全部を含むものに当たる
   ------------------------------------------------------------ *)
iNBXNorm[s_String] := ToLowerCase[Quiet @ Check[CharacterNormalize[s, "NFKC"], s]];
iNBXNorm[_] := "";
iNBXTerms[q_String] := DeleteDuplicates[StringSplit[iNBXNorm[q]]];
iNBXTermsOKQ[terms_List] := Length[terms] <= 8 && AllTrue[terms, StringLength[#] <= 100 &];
iNBXRegexChar[c_String] := If[StringMatchQ[c, RegularExpression["[A-Za-z0-9]"]] || First[ToCharacterCode[c]] > 127, c, "\\" <> c];
iNBXTermRegex[term_String] := RegularExpression[StringRiffle[iNBXRegexChar /@ Characters[term], "\\s*"]];
(* 正規化した文 text の中の、語ごとの当たりの位置。全部の語が当たらなければ None *)
iNBXMatch[text_String, terms_List] := Module[{pos = StringPosition[text, iNBXTermRegex[#], Overlaps -> False] & /@ terms},
  If[terms === {} || AnyTrue[pos, # === {} &], None, pos]];
iNBXSnippet[text_String, {a_Integer, b_Integer}] := Module[{n = StringLength[text], lo, hi},
  lo = Max[1, a - 40]; hi = Min[n, b + 40];
  If[lo > 1, "…", ""] <> StringReplace[StringTake[text, {lo, hi}], RegularExpression["\\s+"] -> " "] <> If[hi < n, "…", ""]];
(* 抜粋は、元の文 (大文字と小文字・全角と半角がそのまま) から取る。元の文に語がそのままの形で無いとき (全角と半角が違う) は、正規化した文から取る *)
iNBXSnippetFor[orig_String, norm_String, terms_List, normPos_] := Module[{p = {}},
  Scan[Function[t, If[p === {}, p = StringPosition[orig, RegularExpression["(?i)" <> First[iNBXTermRegex[t]]], 1]]], terms];
  If[p =!= {}, iNBXSnippet[orig, First[p]], iNBXSnippet[norm, normPos]]];

iNBXSchemaFields[row_Association] := Module[{sc = iNBXAssoc[Lookup[row, "Schema", None]]},
  <|"Notebook" -> FileBaseName[row["Notebook"]],
    "Kind" -> Replace[Lookup[sc, "Kind", ""], Except[_String] -> ""],
    "Columns" -> StringRiffle[Select[Replace[Lookup[sc, "Columns", {}], Except[_List] -> {}], StringQ], " "],
    "Symbols" -> StringRiffle[Select[Replace[Lookup[sc, "Symbols", {}], Except[_List] -> {}], StringQ], " "],
    "Label" -> Replace[Lookup[row, "Label", ""], Except[_String] -> ""]|>];
(* スキーマに当たる項目の名前。語が無ければ全部の行が当たる ({}) *)
iNBXSchemaMatch[row_Association, terms_List] := Module[{f = iNBXNorm /@ iNBXSchemaFields[row], hay},
  If[terms === {}, Return[{}]];
  hay = StringRiffle[Values[f], "\n"];
  If[iNBXMatch[hay, terms] === None, None,
    Select[Keys[f], Function[k, AnyTrue[terms, StringContainsQ[f[k], iNBXTermRegex[#]] &]]]]];

iNBXSchemaHits[terms_List, al_] := Module[{rows = iNBXI0Rows[], indexed = AssociationMap[True &, iNBXIndexedNames[]], visible, hits},
  visible = Select[rows, iNBXRowPL[#] <= al &];
  hits = DeleteCases[
    Function[r, With[{m = iNBXSchemaMatch[r, terms]}, If[m === None, None, Append[iNBXPublicRow[r, indexed], "MatchedIn" -> m]]]] /@ visible, None];
  <|"Rows" -> hits, "Withheld" -> Length[rows] - Length[visible], "Cells" -> Length[rows]|>];

Options[SourceVaultNBIndexSchemaSearch] = {"AccessLevel" -> 0.5, "Limit" -> 50};
SourceVaultNBIndexSchemaSearch[query_String, OptionsPattern[]] := Module[{al = OptionValue["AccessLevel"], lim = OptionValue["Limit"], terms, h, rows},
  If[! iNBXALOK[al], Return[iNBXFail["BadArguments", "\"AccessLevel\" は 0〜1 の数です。"]]];
  terms = iNBXTerms[query];
  If[! iNBXTermsOKQ[terms], Return[iNBXFail["BadQuery", "検索語は 8 語まで、1 語は 100 文字までです。"]]];
  h = iNBXSchemaHits[terms, al];
  rows = If[IntegerQ[lim] && lim >= 0, Take[h["Rows"], UpTo[lim]], h["Rows"]];
  If[rows =!= {}, iNBXNotePrivacy[Max[Lookup[rows, "PrivacyLevel"]]]];
  <|"Status" -> "OK", "AccessLevel" -> al, "Results" -> rows, "Total" -> Length[h["Rows"]], "Withheld" -> h["Withheld"]|>];
SourceVaultNBIndexSchemaSearch[___] := iNBXFail["BadArguments", "SourceVaultNBIndexSchemaSearch[検索語, \"AccessLevel\" -> 数] の形で渡してください。"];

(* ------------------------------------------------------------
   I3: セルの文 (FE に依らない)
   ------------------------------------------------------------ *)
iNBXAtomText[x_String] := x;
iNBXAtomText[x_Integer] := ToString[x];
iNBXAtomText[x_Real] := ToString[x, InputForm];
iNBXAtomText[x_Rational] := ToString[x, InputForm];
iNBXAtomText[_] := "";
(* 値・箱の中の文字列と数。連想のキー (氏名や学籍番号がキーの表) も拾う。式は評価しない (原子を取り出すだけ) *)
iNBXAtoms[v_] := Join[
  DeleteDuplicates @ Cases[Flatten[Cases[Hold[v], a_Association?AssociationQ :> Keys[a], {1, Infinity}]], _String | _Integer | _Real | _Rational],
  Cases[Hold[v], _String | _Integer | _Real | _Rational, {1, Infinity}]];
(* 箱の区切りの字 (, { } など) だけの文字列は入れない。文字列の両端の引用符を外す *)
iNBXTokenQ[s_String] := StringContainsQ[s, RegularExpression["[\\p{L}\\p{N}]"]];
iNBXJoinAtoms[atoms_List] := StringRiffle[
  Select[StringTrim[StringReplace[iNBXAtomText[#], "\\\"" -> "\""], "\""] & /@ atoms, iNBXTokenQ], " "];

iNBXValueText[v_] := Module[{n = v},
  If[Head[n] === Dataset, n = Quiet @ Check[Normal[n], $Failed]];
  If[n === $Failed || Head[n] === Dataset || ByteCount[n] > 5*10^7, Return[$Failed]];
  iNBXJoinAtoms[iNBXAtoms[n]]];

(* 箱がデータの構成子だけでできた式なら、値に戻して文にする (評価しない。nbenc の同じ判定を使う) *)
iNBXBoxesValueText[b_] := Module[{lines, h, inner},
  If[! iNBXDefinedQ[SourceVault`NBEncPrivate`iNBEMakeExpression] || ! iNBXDefinedQ[SourceVault`NBEncPrivate`iNBEInertQ], Return[$Failed]];
  lines = DeleteCases[Flatten[{b}], s_String /; StringMatchQ[s, Whitespace | ""]];
  If[Length[lines] =!= 1, Return[$Failed]];
  h = SourceVault`NBEncPrivate`iNBEMakeExpression[First[lines]];
  If[! MatchQ[h, HoldComplete[_]], Return[$Failed]];
  inner = Replace[h, HoldComplete[Dataset[d_, ___]] :> HoldComplete[d]];
  If[! TrueQ[SourceVault`NBEncPrivate`iNBEInertQ[inner]], Return[$Failed]];
  iNBXValueText[ReleaseHold[inner]]];

(* {文, 切ったか} *)
iNBXCellText[c_Cell, value_] := Module[{content = First[c, ""], t = $Failed, max = $SourceVaultNBIndexMaxChars},
  If[value =!= None, t = Quiet @ Check[iNBXValueText[value], $Failed]];
  If[! StringQ[t],
    t = Which[
      StringQ[content], content,
      MatchQ[content, BoxData[_]],
        With[{vt = Quiet @ Check[iNBXBoxesValueText[First[content]], $Failed]},
          If[StringQ[vt], vt, iNBXJoinAtoms[iNBXAtoms[First[content]]]]],
      MatchQ[content, TextData[_]],
        StringJoin[Cases[{First[content]}, s_String :> s, Infinity]],
      True, iNBXJoinAtoms[iNBXAtoms[content]]]];
  If[! StringQ[t], t = ""];
  t = StringReplace[t, RegularExpression["[\\x00-\\x08\\x0b\\x0c\\x0e-\\x1f]"] -> " "];
  {StringTake[t, UpTo[max]], StringLength[t] > max}];

iNBXNotReady[] := iNBXFail["AtRestModuleAbsent", "SourceVault_atrest.wl が読み込まれていません (索引 I3 は鍵の組 nbindex で暗号化します)。"];

Options[SourceVaultNBIndexWriteShard] = {"Value" -> None, "Overwrite" -> False};
SourceVaultNBIndexWriteShard[plain_Cell, ph_Cell, OptionsPattern[]] := Module[
  {info, uuid, dg, name, text, trunc, pl, doc, bytes, enc, file},
  If[! iNBXDefinedQ[SourceVault`SourceVaultNBEncPlaceholderQ] || ! iNBXDefinedQ[SourceVault`SourceVaultAtRestEncodeBytes], Return[iNBXNotReady[]]];
  If[! TrueQ[SourceVault`SourceVaultNBEncPlaceholderQ[ph]],
    Return[iNBXFail["NotEncryptedCell", "2 つ目には置物セル (暗号化したセル) を渡してください。"]]];
  If[TrueQ[SourceVault`SourceVaultNBEncPlaceholderQ[plain]],
    Return[iNBXFail["BadArguments", "1 つ目には、復号した (平文の) セルを渡してください。置物からは文を作れません。"]]];
  info = SourceVault`SourceVaultNBEncCellInfo[ph];
  uuid = Lookup[info, "CellUUID", None]; dg = Lookup[info, "PayloadDigest", None];
  If[! iNBXUUIDQ[uuid] || ! iNBXDigestQ[dg],
    Return[iNBXFail["BadPlaceholder", "置物の CellUUID か暗号文のハッシュの形が合いません。断片は書きません。"]]];
  If[! StringQ[iNBXShardDir[]], Return[iNBXFail["NoVault", "PrivateVault の場所が分かりません。断片は書きません。"]]];
  name = iNBXDocName[uuid, dg];
  If[! TrueQ[OptionValue["Overwrite"]] && MemberQ[iNBXIndexedNames[], name],
    Return[<|"Status" -> "Exists", "Name" -> name|>]];
  {text, trunc} = iNBXCellText[plain, OptionValue["Value"]];
  pl = With[{p = Lookup[info, "PrivacyLevel", None]}, If[NumericQ[p], Clip[N[p], {$iNBXTier1, 1.}], 1.]];
  doc = <|"V" -> 1, "CellUUID" -> uuid, "PayloadDigest" -> dg, "Text" -> text, "Truncated" -> trunc,
    "Schema" -> iNBXJSONSchema[Lookup[info, "Schema", None]], "PL" -> pl,
    "Style" -> With[{o = Lookup[info, "OriginalStyle", None]}, If[StringQ[o], o, Null]], "IndexedAt" -> iNBXIso[]|>;
  bytes = iNBXJSONBytes[doc];
  If[! ByteArrayQ[bytes], Return[iNBXFail["SerializeFailed", "断片をバイト列にできませんでした。断片は書きません。"]]];
  enc = SourceVault`SourceVaultAtRestEncodeBytes[bytes, $iNBXGroup, $iNBXGroup <> "/shards/" <> name,
    "PL" -> pl, "PLProvenance" -> "Derived", "ClassId" -> "NBIndexShard", "MediaType" -> "application/json"];
  If[! AssociationQ[enc], Return[If[FailureQ[enc], enc, iNBXFail["EncodeFailed", "断片を暗号化できませんでした。断片は書きません。"]]]];
  file = iNBXShardFile[name];
  If[iNBXWriteBytes[file, enc["Bytes"]] === $Failed, Return[iNBXFail["WriteFailed", "断片のファイルを書けませんでした。"]]];
  (* 索引がメモリに開いていれば、そこにも入れる (同じ期間のうちに引けるように。期間が切れれば一緒に捨てられる) *)
  If[AssociationQ[$iNBXOpen] && ! iNBXOpenExpiredQ[],
    $iNBXOpen["Docs"] = iNBXAddDoc[$iNBXOpen["Docs"], doc];
    $iNBXOpen["Shards"] = Union[$iNBXOpen["Shards"], {name}]];
  <|"Status" -> "Written", "Name" -> name, "Chars" -> StringLength[text], "Truncated" -> trunc, "KeyVersion" -> enc["KeyVersion"]|>];
SourceVaultNBIndexWriteShard[___] := iNBXFail["BadArguments", "SourceVaultNBIndexWriteShard[平文のセル, 置物セル] の形で渡してください。"];

(* ------------------------------------------------------------
   I3 を開く (復号してメモリに置く)。所有者の決定 D7: 開いた評価の中だけ・使わない 60 秒・最長 10 分
   $iNBXOpen = <|"Scope", "OpenedAt", "LastUse", "Docs" -> <|名前 -> 断片|>, "Shards" -> {..}, "Segments" -> {..}, "Unreadable", "Method"|>
   ------------------------------------------------------------ *)
(* 今の評価。尋ねられない評価 (Dynamic・既定の Button・裏のタスク・FE の無いカーネル) なら None で、メモリの索引も使えない *)
iNBXScope[] := If[iNBXDefinedQ[SourceVault`AtRestPrivate`iATEvalScope],
  Replace[Quiet @ Check[SourceVault`AtRestPrivate`iATEvalScope[], None], Except[_Association] -> None], None];

iNBXOpenExpiredQ[] := ! AssociationQ[$iNBXOpen] ||
  AbsoluteTime[] - $iNBXOpen["LastUse"] > $iNBXCaps["IdleSeconds"] || AbsoluteTime[] - $iNBXOpen["OpenedAt"] > $iNBXCaps["MaxSeconds"];
iNBXOpenUsableQ[scope_] := scope =!= None && AssociationQ[$iNBXOpen] && $iNBXOpen["Scope"] === scope && ! iNBXOpenExpiredQ[];

iNBXSweep[] := (
  If[AssociationQ[$iNBXOpen] && iNBXOpenExpiredQ[], $iNBXOpen = None];
  If[$iNBXOpen === None && $iNBXSweepTask =!= None, Quiet @ TaskRemove[$iNBXSweepTask]; $iNBXSweepTask = None]);
iNBXArmSweep[] := If[$iNBXSweepTask === None,
  $iNBXSweepTask = Quiet @ Check[SessionSubmit[ScheduledTask[iNBXSweep[], 10]], None]];

SourceVaultNBIndexClose[] := Module[{was = AssociationQ[$iNBXOpen]},
  $iNBXOpen = None;
  If[$iNBXSweepTask =!= None, Quiet @ TaskRemove[$iNBXSweepTask]; $iNBXSweepTask = None];
  <|"Status" -> If[was, "Closed", "NotOpen"]|>];
SourceVaultNBIndexClose[___] := iNBXFail["BadArguments", "SourceVaultNBIndexClose[] の形で呼んでください。"];

iNBXDocOKQ[d_] := AssociationQ[d] && iNBXUUIDQ[Lookup[d, "CellUUID", None]] && iNBXDigestQ[Lookup[d, "PayloadDigest", None]] && StringQ[Lookup[d, "Text", None]];
iNBXDocKey[d_Association] := iNBXDocName[d["CellUUID"], d["PayloadDigest"]];
(* 同じ名前の断片が 2 つあれば、新しいほうを残す *)
iNBXAddDoc[docs_Association, d_Association] := With[{k = iNBXDocKey[d], old = Lookup[docs, iNBXDocKey[d], None]},
  If[AssociationQ[old] && OrderedQ[{ToString @ Lookup[d, "IndexedAt", ""], ToString @ Lookup[old, "IndexedAt", ""]}], docs, Append[docs, k -> d]]];

(* 復号したバイト列 → 断片の一覧。断片のファイルは、名前と中身の CellUUID・ハッシュが合うものだけ *)
iNBXParse["Shard", name_String, b_ByteArray] := With[{j = iNBXJSONRead[b]}, If[iNBXDocOKQ[j] && iNBXDocKey[j] === name, {j}, $Failed]];
iNBXParse["Segment", _, b_ByteArray] := With[{j = iNBXJSONRead[b]},
  If[AssociationQ[j] && ListQ[Lookup[j, "Docs", None]], Select[j["Docs"], iNBXDocOKQ], $Failed]];
iNBXParse[___] := $Failed;

(* <|"Docs", "Cached", ..|> か Failure。索引のファイルが 1 つも無ければ尋ねない *)
iNBXOpenIndex[purpose_String, askAgain_] := Module[
  {scope = iNBXScope[], shards, segs, items, blobs, r, docs = <||>, unreadable = 0, now, state, firstFail},
  If[iNBXOpenUsableQ[scope], $iNBXOpen["LastUse"] = AbsoluteTime[]; Return[Append[$iNBXOpen, "Cached" -> True]]];
  (* 別の評価から来たら、前の評価の索引は捨てる。尋ねられない評価 (Dynamic など) は、開いている索引を使えないが、捨てもしない
     (割り込んだ先の評価が、もう一度尋ねられないように)。期限の切れたものは捨てる *)
  If[scope =!= None || iNBXOpenExpiredQ[], $iNBXOpen = None];
  If[! iNBXDefinedQ[SourceVault`SourceVaultAtRestDecodeBytes] || ! StringQ[iNBXVaultDir[]], Return[iNBXNotReady[]]];
  shards = iNBXShardNames[]; segs = iNBXSegmentNames[];
  items = Join[{"Segment", #, iNBXSegmentFile[#], $iNBXGroup <> "/segments/" <> #} & /@ segs,
    {"Shard", #, iNBXShardFile[#], $iNBXGroup <> "/shards/" <> #} & /@ shards];
  now = AbsoluteTime[];
  If[items === {},
    Return[<|"Scope" -> scope, "OpenedAt" -> now, "LastUse" -> now, "Docs" -> <||>, "Shards" -> {}, "Segments" -> {}, "Unreadable" -> 0,
      "Method" -> None, "Cached" -> False, "Empty" -> True|>]];
  blobs = iNBXReadBytes[#[[3]]] & /@ items;
  unreadable = Count[blobs, Except[_ByteArray]];
  items = Pick[items, ByteArrayQ /@ blobs]; blobs = Select[blobs, ByteArrayQ];
  If[items === {}, Return[iNBXFail["ReadFailed", "索引のファイルを読めませんでした (ほかのプロセスが書いている途中かもしれません)。"]]];
  r = SourceVault`SourceVaultAtRestDecodeBytes[blobs, items[[All, 4]], "Purpose" -> purpose, "AskAgain" -> TrueQ[askAgain]];
  If[! AssociationQ[r], Return[If[FailureQ[r], r, iNBXFail["DecodeFailed", "索引を復号できませんでした。"]]]];
  If[r["Decoded"] === 0,
    firstFail = FirstCase[r["Results"], _Failure, None];
    Return[If[FailureQ[firstFail], firstFail, iNBXFail["DecodeFailed", "索引を復号できませんでした。"]]]];
  MapThread[Function[{it, res},
      With[{ds = If[ByteArrayQ[res], iNBXParse[it[[1]], it[[2]], res], $Failed]},
        If[ListQ[ds], Scan[Function[d, docs = iNBXAddDoc[docs, d]], ds], unreadable++]]], {items, r["Results"]}];
  state = <|"Scope" -> scope, "OpenedAt" -> now, "LastUse" -> now, "Docs" -> docs,
    "Shards" -> Cases[items, {"Shard", n_, __} :> n], "Segments" -> Cases[items, {"Segment", n_, __} :> n],
    "Unreadable" -> unreadable, "Method" -> r["Method"]|>;
  (* 尋ねられない評価 (SourceVaultAtRestUnlock の解錠で読めた場合) では、メモリに置かない *)
  If[scope =!= None, $iNBXOpen = state; iNBXArmSweep[]];
  Append[state, "Cached" -> False]];

(* ------------------------------------------------------------
   まとめ: 新しい区画を書いて確かめてから、まとめたファイルを消す
   ------------------------------------------------------------ *)
iNBXChunkDocs[docs_List] := Module[{out = {}, cur = {}, n = 0},
  Scan[Function[d, With[{len = StringLength[d["Text"]] + 500},
      If[cur =!= {} && n + len > $iNBXSegmentChars, AppendTo[out, cur]; cur = {}; n = 0];
      AppendTo[cur, d]; n += len]], docs];
  If[cur =!= {}, AppendTo[out, cur]];
  out];

iNBXWriteSegment[docs_List] := Module[{name, bytes, enc, file, back, ver, man},
  name = "seg-" <> DateString[Now, {"Year", "Month", "Day", "Hour", "Minute", "Second"}, TimeZone -> 0] <> "-" <>
    IntegerString[RandomInteger[{0, 36^8 - 1}], 36, 8];
  bytes = iNBXJSONBytes[<|"V" -> 1, "Docs" -> docs|>];
  If[! ByteArrayQ[bytes], Return[iNBXFail["SerializeFailed", "区画をバイト列にできませんでした。"]]];
  enc = SourceVault`SourceVaultAtRestEncodeBytes[bytes, $iNBXGroup, $iNBXGroup <> "/segments/" <> name,
    "PL" -> Max[Append[Select[Lookup[docs, "PL", {}], NumericQ], $iNBXTier1]], "PLProvenance" -> "Derived", "ClassId" -> "NBIndexSegment",
    "MediaType" -> "application/json"];
  If[! AssociationQ[enc], Return[If[FailureQ[enc], enc, iNBXFail["EncodeFailed", "区画を暗号化できませんでした。"]]]];
  file = iNBXSegmentFile[name];
  If[iNBXWriteBytes[file, enc["Bytes"]] === $Failed, Return[iNBXFail["WriteFailed", "区画のファイルを書けませんでした。"]]];
  (* 書いたファイルを読み直し、MAC と論理パスを確かめる *)
  back = iNBXReadBytes[file];
  ver = If[ByteArrayQ[back], SourceVault`SourceVaultAtRestVerifyBytes[back, $iNBXGroup <> "/segments/" <> name], $Failed];
  If[! AssociationQ[ver] || back =!= enc["Bytes"],
    Quiet @ DeleteFile[file]; Return[iNBXFail["VerifyFailed", "書いた区画を確かめられませんでした。何も消していません。"]]];
  man = iNBXJSONBytes[<|"V" -> 1, "Name" -> name, "Members" -> (iNBXDocKey /@ docs), "CreatedAt" -> iNBXIso[]|>];
  If[! ByteArrayQ[man] || iNBXWriteBytes[iNBXManifestFile[name], man] === $Failed,
    Quiet @ DeleteFile[file]; Return[iNBXFail["WriteFailed", "区画の一覧を書けませんでした。何も消していません。"]]];
  name];

iNBXLiveNames[] := AssociationMap[True &, Lookup[iNBXI0Rows[], "Name", {}]];
(* 時刻の差は、UTC の時計の読みどうしで測る (DateObject と時差の換算を通さない) *)
iNBXIsoSeconds[s_String] := With[
  {m = StringCases[s, RegularExpression["^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})"] :> (FromDigits /@ {"$1", "$2", "$3", "$4", "$5", "$6"}), 1]},
  If[m === {}, None, Quiet @ Check[AbsoluteTime[First[m]], None]]];
iNBXIsoSeconds[_] := None;
iNBXNowSeconds[] := AbsoluteTime[DateList[TimeZone -> 0]];
(* この機で記録したフォルダ (今もあるもの) の全部で、全体の走査が新しいか *)
iNBXFullScanFreshQ[] := Module[{fs = KeySelect[iNBXI0Load[]["FullScans"], DirectoryQ], t},
  t = iNBXIsoSeconds /@ Values[fs];
  t =!= {} && AllTrue[t, NumericQ] && iNBXNowSeconds[] - Min[t] <= $iNBXScanFreshSeconds];
(* 断片を書いてからの秒数。読めない時刻は 0 (= 新しいとみなして落とさない) *)
iNBXDocAgeSeconds[d_Association] := With[{t = iNBXIsoSeconds[Lookup[d, "IndexedAt", None]]},
  If[NumericQ[t], Max[0, iNBXNowSeconds[] - t], 0]];

(* 開いている索引 open の断片を区画に書き直す。<|"Segments", "Docs", "Dropped", "RemovedFiles"|> か Failure *)
iNBXMergeOpen[open_Association, dropAbsent_] := Module[{docs = Values[open["Docs"]], live, keep, dropped, names = {}, w, fail = None, removed = 0},
  keep = docs;
  If[TrueQ[dropAbsent],
    live = iNBXLiveNames[];
    keep = Select[docs, KeyExistsQ[live, iNBXDocKey[#]] || iNBXDocAgeSeconds[#] < $iNBXAbsentGraceSeconds &]];
  dropped = Length[docs] - Length[keep];
  Scan[Function[chunk, If[fail === None, w = iNBXWriteSegment[chunk]; If[StringQ[w], AppendTo[names, w], fail = w]]],
    iNBXChunkDocs[SortBy[keep, iNBXDocKey]]];
  If[fail =!= None,
    (* 途中で失敗: 書けた新しい区画は消す (古いファイルはそのまま) *)
    Scan[(Quiet @ DeleteFile[iNBXSegmentFile[#]]; Quiet @ DeleteFile[iNBXManifestFile[#]]) &, names];
    Return[fail]];
  (* まとめた (= この開いた時点で読んだ) 断片と古い区画だけを消す。後から増えたファイルには触れない *)
  Scan[Function[n, If[FileExistsQ[iNBXShardFile[n]], Quiet @ DeleteFile[iNBXShardFile[n]]; removed++]], open["Shards"]];
  Scan[Function[n, If[! MemberQ[names, n],
      If[FileExistsQ[iNBXSegmentFile[n]], Quiet @ DeleteFile[iNBXSegmentFile[n]]; removed++];
      Quiet @ DeleteFile[iNBXManifestFile[n]]]], open["Segments"]];
  If[AssociationQ[$iNBXOpen] && $iNBXOpen["OpenedAt"] === open["OpenedAt"],
    $iNBXOpen["Docs"] = Association[iNBXDocKey[#] -> # & /@ keep]; $iNBXOpen["Shards"] = {}; $iNBXOpen["Segments"] = names];
  <|"Segments" -> names, "Docs" -> Length[keep], "Dropped" -> dropped, "RemovedFiles" -> removed|>];

Options[SourceVaultNBIndexMerge] = {"DropAbsent" -> False, "AskAgain" -> False};
SourceVaultNBIndexMerge[OptionsPattern[]] := Module[{drop = TrueQ[OptionValue["DropAbsent"]], open, m},
  If[drop && ! iNBXFullScanFreshQ[],
    Return[iNBXFail["ScanNotFresh", "どのノートブックにも置物の無い断片を落とすには、この機でフォルダ全体の走査が 24 時間以内に済んでいることが要ります。" <>
      "SourceVaultNBIndexScan[] を \"Complete\" -> True になるまで呼んでから、もう一度評価してください。断片は何も消していません。"]]];
  (* まとめる物が無いときは、キーに触れない *)
  With[{sh = iNBXShardNames[], sg = iNBXSegmentNames[]},
    If[(sh === {} && sg === {}) || (sh === {} && Length[sg] <= 1 && ! drop),
      Return[<|"Status" -> "NothingToDo", "Shards" -> 0, "Segments" -> sg|>]]];
  open = iNBXOpenIndex["nbindex-merge", OptionValue["AskAgain"]];
  If[FailureQ[open], Return[open]];
  If[TrueQ[Lookup[open, "Empty", False]],
    Return[<|"Status" -> "NothingToDo", "Shards" -> 0, "Segments" -> open["Segments"]|>]];
  If[open["Unreadable"] > 0,
    Return[iNBXFail["IndexUnreadable", "読めない・復号できない索引のファイルが " <> ToString[open["Unreadable"]] <>
      " 個あります。まとめると失うおそれがあるので、何も消していません。SourceVaultNBIndexStatus[] で数を確かめてください。"]]];
  m = iNBXMergeOpen[open, drop];
  If[FailureQ[m], Return[m]];
  Join[<|"Status" -> "Merged"|>, m]];
SourceVaultNBIndexMerge[___] := iNBXFail["BadArguments", "SourceVaultNBIndexMerge[] か、\"DropAbsent\" などのオプションを渡してください。"];

(* ------------------------------------------------------------
   数 (中身は返さない)
   ------------------------------------------------------------ *)
SourceVaultNBIndexStatus[] := Module[{db = iNBXI0Load[], rows = iNBXI0Rows[], shards = iNBXShardNames[], segs = iNBXSegmentNames[], indexed, ready},
  indexed = AssociationMap[True &, Union[shards, Join @@ (iNBXManifestMembers /@ segs)]];
  ready = If[iNBXDefinedQ[SourceVault`SourceVaultAtRestReadyQ], TrueQ[Quiet @ Check[SourceVault`SourceVaultAtRestReadyQ[$iNBXGroup], False]], False];
  iNBXSweep[];
  <|"KeyGroupReady" -> ready, "Notebooks" -> Length[db["Notebooks"]], "EncryptedCells" -> Length[rows],
    "Indexed" -> Count[rows, r_ /; KeyExistsQ[indexed, r["Name"]]], "Unindexed" -> Count[rows, r_ /; ! KeyExistsQ[indexed, r["Name"]]],
    "Shards" -> Length[shards], "Segments" -> Length[segs],
    "StrayFiles" -> iNBXStrayCount[iNBXShardDir[], iNBXShardNameQ] + iNBXStrayCount[iNBXSegmentDir[], iNBXSegmentNameQ],
    "FilesSeen" -> Length[db["Seen"]], "FullScans" -> Length[db["FullScans"]], "FullScanFresh" -> TrueQ[iNBXFullScanFreshQ[]],
    "Open" -> AssociationQ[$iNBXOpen],
    "OpenExpiresInSeconds" -> If[AssociationQ[$iNBXOpen],
      Max[0, Round[Min[$iNBXOpen["LastUse"] + $iNBXCaps["IdleSeconds"], $iNBXOpen["OpenedAt"] + $iNBXCaps["MaxSeconds"]] - AbsoluteTime[]]], 0]|>];
SourceVaultNBIndexStatus[___] := iNBXFail["BadArguments", "SourceVaultNBIndexStatus[] の形で呼んでください。"];

(* ------------------------------------------------------------
   検索
   ------------------------------------------------------------ *)
iNBXSecureStatus[f_Failure] := Switch[First[f],
  "AtRestLocked", "Locked", "AtRestDeclined" | "OwnerCancelled", "Declined",
  "AtRestNotReady" | "AtRestNotPRF" | "AtRestModuleAbsent" | "OwnerKeyModuleAbsent" | "KeyUnavailable", "NotReady",
  _, "Failed"];
iNBXFailText[f_Failure] := With[{m = Quiet @ Check[f[[2]]["MessageTemplate"], ""]}, If[StringQ[m], m, ""]];

Options[SourceVaultNotebookSearch] = {"AccessLevel" -> 0.5, "Limit" -> 50, "AskAgain" -> False, "Merge" -> Automatic};
SourceVaultNotebookSearch[query_String, OptionsPattern[]] := Module[
  {al = OptionValue["AccessLevel"], lim = OptionValue["Limit"], terms, h, i0, base, open, docs, liveRows, live, used, secureRows, above = 0,
   unlocated, unindexed, pl, merged = None, cut},
  If[! iNBXALOK[al], Return[iNBXFail["BadArguments", "\"AccessLevel\" は 0〜1 の数です。"]]];
  terms = iNBXTerms[query];
  If[! iNBXTermsOKQ[terms], Return[iNBXFail["BadQuery", "検索語は 8 語まで、1 語は 100 文字までです。"]]];
  cut = Function[rows, If[IntegerQ[lim] && lim >= 0, Take[rows, UpTo[lim]], rows]];
  h = iNBXSchemaHits[terms, al];
  i0 = h["Rows"];
  base = <|"Status" -> "OK", "AccessLevel" -> al|>;
  (* --- 下の段だけ --- *)
  If[al < $iNBXTier1 || terms === {},
    If[i0 =!= {}, iNBXNotePrivacy[Max[Lookup[cut[i0], "PrivacyLevel"]]]];
    Return[Join[base, <|"Tiers" -> {"I0"}, "Results" -> cut[i0], "Counts" -> <|"I0" -> Length[i0], "I3" -> 0|>,
      "PrivacyLevel" -> If[i0 === {}, 0., Max[Lookup[cut[i0], "PrivacyLevel"]]],
      "Secure" -> <|"Status" -> If[al < $iNBXTier1, "NotRequested", "EmptyQuery"], "EncryptedCells" -> h["Cells"],
        "Hint" -> Which[
          h["Cells"] === 0, "暗号化したセルの記録はありません。",
          al < $iNBXTier1, "上の段 (セキュリティキー) に、引いていない索引があります: 暗号化セル " <> ToString[h["Cells"]] <>
            " 個。セルの中身で引くには、FE のセルの評価で \"AccessLevel\" -> 0.98 を渡してください (PIN とタッチを 1 回求めます)。",
          True, "検索語が空なので、セルの中身の索引は開いていません。"]|>|>]]];
  (* --- セキュリティキーの段 --- *)
  open = iNBXOpenIndex["nbindex-search", OptionValue["AskAgain"]];
  If[FailureQ[open],
    If[i0 =!= {}, iNBXNotePrivacy[Max[Lookup[cut[i0], "PrivacyLevel"]]]];
    Return[Join[base, <|"Tiers" -> {"I0"}, "Results" -> cut[i0], "Counts" -> <|"I0" -> Length[i0], "I3" -> 0|>,
      "PrivacyLevel" -> If[i0 === {}, 0., Max[Lookup[cut[i0], "PrivacyLevel"]]],
      "Secure" -> <|"Status" -> iNBXSecureStatus[open], "Reason" -> First[open], "EncryptedCells" -> h["Cells"],
        "Hint" -> "セルの中身の索引は引けませんでした。返したのはスキーマの段の結果だけです。" <> iNBXFailText[open]|>|>]]];
  docs = open["Docs"];
  liveRows = GroupBy[iNBXI0Rows[], #["Name"] &];
  live = Keys[liveRows];
  used = KeyTake[docs, live];
  secureRows = Join @@ KeyValueMap[Function[{name, d},
      With[{text = iNBXNorm[d["Text"]]},
        With[{pos = iNBXMatch[text, terms]},
          If[pos === None, {},
            Function[r, With[{rowPL = Max[If[NumericQ[Lookup[d, "PL", None]], d["PL"], 1.], iNBXRowNotebookPL[r]]},
                If[rowPL > al, above++; Nothing,
                  <|"Tier" -> "I3", "Notebook" -> r["Notebook"], "NotebookKey" -> r["NotebookKey"], "CellUUID" -> r["CellUUID"],
                    "PrivacyLevel" -> rowPL, "Hits" -> Total[Length /@ pos],
                    "Snippet" -> iNBXSnippetFor[d["Text"], text, terms, First[First[pos]]],
                    "Line" -> iNBXLine[r], "Label" -> Lookup[r, "Label", Null], "Style" -> Lookup[r, "Style", Null],
                    "Truncated" -> TrueQ[Lookup[d, "Truncated", False]]|>]]] /@ liveRows[name]]]]], used];
  secureRows = ReverseSortBy[secureRows, #["Hits"] &];
  (* 中身で当たったセルは、スキーマの段の行を重ねて出さない *)
  With[{got = AssociationMap[True &, {#["NotebookKey"], #["CellUUID"]} & /@ secureRows]},
    i0 = Select[i0, ! KeyExistsQ[got, {#["NotebookKey"], #["CellUUID"]}] &]];
  unlocated = Length[docs] - Length[used];
  unindexed = Count[live, n_ /; ! KeyExistsQ[docs, n]];
  (* 断片が溜まっていたら、開いているうちにまとめる (落とさない) *)
  If[OptionValue["Merge"] =!= False && open["Unreadable"] === 0 && Length[open["Shards"]] >= $SourceVaultNBIndexMergeThreshold &&
      AssociationQ[$iNBXOpen] && $iNBXOpen["OpenedAt"] === open["OpenedAt"],
    merged = Quiet @ Check[iNBXMergeOpen[$iNBXOpen, False], $Failed]];
  (* セルの中身の索引を読んだ評価として記録する (当たりが無くても) *)
  pl = Max[Join[{$iNBXTier1}, Lookup[cut[secureRows], "PrivacyLevel", {}], Lookup[cut[i0], "PrivacyLevel", {}]]];
  iNBXNotePrivacy[pl];
  Join[base, <|"Tiers" -> {"I0", "I3"}, "Results" -> Join[cut[secureRows], cut[i0]],
    "Counts" -> <|"I0" -> Length[i0], "I3" -> Length[secureRows]|>, "PrivacyLevel" -> pl,
    "Secure" -> <|"Status" -> "Searched", "Docs" -> Length[used], "Unlocated" -> unlocated, "Unindexed" -> unindexed,
      "AboveAccessLevel" -> above, "Unreadable" -> open["Unreadable"], "Cached" -> TrueQ[open["Cached"]], "Method" -> open["Method"],
      "Merged" -> Which[AssociationQ[merged], Length[merged["Segments"]], merged === None, 0, True, "Failed"],
      "ExpiresInSeconds" -> If[AssociationQ[$iNBXOpen],
        Max[0, Round[Min[$iNBXOpen["LastUse"] + $iNBXCaps["IdleSeconds"], $iNBXOpen["OpenedAt"] + $iNBXCaps["MaxSeconds"]] - AbsoluteTime[]]], 0],
      "Hint" -> StringJoin[
        If[unindexed > 0, "索引の無い暗号化セルが " <> ToString[unindexed] <> " 個あります (そのノートブックを解錠したときに索引に入ります)。", ""],
        If[unlocated > 0, "置物の場所が分からない断片が " <> ToString[unlocated] <> " 個あり、結果に入れていません (SourceVaultNBIndexScan でノートブックを読み直すと入ります)。", ""],
        If[above > 0, "アクセスレベルより PL の高い当たりが " <> ToString[above] <> " 件あり、返していません。", ""]]|>|>]];
SourceVaultNotebookSearch[___] := iNBXFail["BadArguments", "SourceVaultNotebookSearch[検索語, \"AccessLevel\" -> 数] の形で渡してください。"];

(* ------------------------------------------------------------
   横断検索 (SourceVaultSummaries・関連リンク) の provider "notebookcells"  (Inc6b)
   索引 I0 (スキーマの段) だけを引く。索引 I3 は開かない = 横断検索はセキュリティキーを求めない。
   行に入るのは、ノートブックの名前・パスと、置物の平文の情報 (1 行のスキーマ・ラベル) だけで、セルの中身は入らない。
   行の PL はノートブックの PL (0.4 / 0.5 / 1.0)。横断検索の側が、返した行の最大の PL を評価に記録する。
   行の URI は CellUUID だけ (クリックの記録にノートブックのパスを残さない)
   ------------------------------------------------------------ *)
$iNBXSummaryKind = "notebookcell";
iNBXSummaryRow[row_Association] := With[
  {line = iNBXLine[row], label = Replace[Lookup[row, "Label", ""], Except[_String] -> ""], nb = FileBaseName[row["Notebook"]]},
  <|"Kind" -> $iNBXSummaryKind, "Id" -> row["CellUUID"], "URI" -> "sv://nbcell/" <> row["CellUUID"],
    "Title" -> nb <> ": " <> If[label =!= "", label, line],
    "Authors" -> "", "Published" -> "",
    "Summary" -> line,
    "URL" -> "", "File" -> row["Notebook"],
    "Date" -> Replace[Lookup[row, "ModifiedAt", ""], Except[_String] -> ""],
    "PrivacyLevel" -> iNBXRowPL[row]|>];
(* 検索語が空なら全部の行。語が多すぎる・長すぎるときは、当てずに空を返す (横断検索はほかの provider の行を返す) *)
iNBXSummaryRows[query_String, opts_ : <||>] := Module[{terms = iNBXTerms[query], kind, rows},
  kind = Lookup[iNBXAssoc[opts], "Kind", All];
  If[ListQ[kind] && ! MemberQ[ToLowerCase /@ Select[kind, StringQ], $iNBXSummaryKind], Return[{}]];
  If[! iNBXTermsOKQ[terms], Return[{}]];
  rows = iNBXI0Rows[];
  If[terms =!= {}, rows = Select[rows, iNBXSchemaMatch[#, terms] =!= None &]];
  iNBXSummaryRow /@ rows];
iNBXSummaryRows[___] := {};

(* 行の動作。同じ CellUUID が複数のノートブックにあれば (ファイルの複製)、PL の低い方から 1 つ *)
iNBXRowsOfCell[uuid_String] := SortBy[Select[iNBXI0Rows[], #["CellUUID"] === uuid &], iNBXRowPL];
iNBXOpenCellNotebook[uuid_String] := With[{rows = iNBXRowsOfCell[uuid]},
  Which[
    rows === {}, MessageDialog["この暗号化セルの記録が索引にありません。SourceVaultNBIndexScan[] で読み直してください。"],
    ! FileExistsQ[First[rows]["Notebook"]], MessageDialog["ノートブックのファイルが見つかりません (移したか消した後)。SourceVaultNBIndexScan[] で読み直してください。"],
    True, SystemOpen[First[rows]["Notebook"]]]];
iNBXOpenCellNotebook[___] := Null;
iNBXShowCellInfo[uuid_String] := Module[{rows = iNBXRowsOfCell[uuid], indexed, r},
  If[rows === {}, Return[MessageDialog["この暗号化セルの記録が索引にありません。"]]];
  indexed = AssociationMap[True &, iNBXIndexedNames[]];
  r = First[rows];
  MessageDialog @ Column[{
    Style["暗号化セル: " <> FileBaseName[r["Notebook"]], Bold],
    iNBXLine[r],
    With[{l = Lookup[r, "Label", Null]}, If[StringQ[l] && l =!= "", Row[{"ラベル: ", l}], Nothing]],
    Row[{"セルの PL: ", Replace[Lookup[r, "PrivacyLevel", Null], Null -> "(不明)"], "   ノートブックの PL: ", iNBXRowNotebookPL[r]}],
    Row[{"変更: ", Replace[Lookup[r, "ModifiedAt", Null], Null -> "(不明)"]}],
    Row[{"セルの中身の索引: ", If[KeyExistsQ[indexed, r["Name"]], "あり", "なし (解錠したときに入ります)"]}],
    If[Length[rows] > 1, Row[{"同じセルを持つノートブック: ", Length[rows], " 冊"}], Nothing],
    Style["セルの中身は、ノートブックを開いてセキュリティキーで解錠すると読めます。中身で引くには SourceVaultNotebookSearch[語, \"AccessLevel\" -> 0.98]。",
      GrayLevel[0.4], 11]}]];
iNBXShowCellInfo[___] := Null;

(* 登録。本体 (SourceVault.wl) より先に読まれても消えない (本体は、登録簿があればそのまま使う) *)
If[! AssociationQ[SourceVault`$SourceVaultSummaryProviders], SourceVault`$SourceVaultSummaryProviders = <||>];
SourceVault`$SourceVaultSummaryProviders["notebookcells"] = iNBXSummaryRows;
If[! AssociationQ[SourceVault`Private`$iSVRowTitleActions], SourceVault`Private`$iSVRowTitleActions = <||>];
SourceVault`Private`$iSVRowTitleActions[$iNBXSummaryKind] = iNBXShowCellInfo;
If[! AssociationQ[SourceVault`Private`$iSVRowOpenActions], SourceVault`Private`$iSVRowOpenActions = <||>];
SourceVault`Private`$iSVRowOpenActions[$iNBXSummaryKind] = iNBXOpenCellNotebook;

(* ------------------------------------------------------------
   学生の名前・学籍番号で引く入口 (文書 16 の 6.5 節、Inc6b)
   名簿 (履修者) → 成績簿の行 → ノートブックの暗号化セル、の順に引いて並べる。
   名簿・成績は SourceVault_course.wl の公開の関数だけで読む (弱く結ぶ。course.wl が無ければ、その部分は「使えない」と返す)。
   段 1 の鍵は、それぞれの読み出しがその場で尋ねる (名簿 = 鍵の組 roster、成績 = grades、索引 = nbindex。
   同じ評価の中では、組ごとに 1 回)。この関数は鍵に触れない。検索語は記録しない。
   2026-12-05 (所有者の決定: 案 (a)。文書 16 の 11.4.7 節の 4): 名簿・成績とセルの中身を両方引くときは、名簿を読む前に索引を
   用途 person-lookup で開く。atrest は索引の断片を復号する同じ窓・同じタッチで roster・grades の鍵もほどき、この評価の間だけ持つ。
   そのあとの名簿・成績の読み出しと索引の検索は、もう尋ねない (窓と PIN + タッチが 1 回)
   ------------------------------------------------------------ *)
$iNBXPersonPL = 1.;          (* 名簿・成績の行の PL (course の契約と同じ) *)
$iNBXPersonNotebookMax = 5;  (* ノートブックを学籍番号・氏名でも引く人数の上限 *)
iNBXCourseReadyQ[] := iNBXDefinedQ[SourceVault`SourceVaultCourseEnrollments] && iNBXDefinedQ[SourceVault`SourceVaultCourseEnrollment];
(* 今の評価が、読むときの問い合わせ (窓 → PIN + タッチ) を出せるか。尋ねられない評価で先に開こうとして、断りの記録を増やさない *)
iNBXCanAskQ[] := iNBXDefinedQ[SourceVault`SourceVaultAtRestCanAskQ] && TrueQ[Quiet @ Check[SourceVault`SourceVaultAtRestCanAskQ[], False]];

(* 名簿を引く。学籍番号と氏名のどちらかに、全部の語が当たる行 *)
iNBXPersonRoster[terms_List, lectures_] := Module[{lecs, unreadable = 0, hits = {}},
  lecs = Quiet @ Check[SourceVault`SourceVaultCourseEnrollments[], {}];
  lecs = Select[If[ListQ[lecs], Lookup[#, "Lecture", None] & /@ Select[lecs, AssociationQ], {}], StringQ];
  If[ListQ[lectures], lecs = Select[lecs, MemberQ[lectures, #] &]];
  Scan[Function[lec, Module[{rows = Quiet @ Check[SourceVault`SourceVaultCourseEnrollment[lec, "Status" -> All], $Failed]},
      If[! ListQ[rows], unreadable++,
        Scan[Function[r, If[AssociationQ[r], With[
            {id = ToString[Lookup[r, "StudentID", ""]], name = Replace[Lookup[r, "StudentName", ""], Except[_String] -> ""]},
            (* 項目の間に空白でない区切りを置く (語が学籍番号と氏名にまたがって当たらないように) *)
            If[id =!= "" && iNBXMatch[iNBXNorm[id <> " | " <> name], terms] =!= None,
              AppendTo[hits, <|"Lecture" -> lec, "StudentID" -> id, "StudentName" -> name,
                "Status" -> Replace[Lookup[r, "Status", "Enrolled"], Except[_String] -> "Enrolled"]|>]]]]], rows]]]], lecs];
  <|"Hits" -> hits, "Lectures" -> Length[lecs], "Unreadable" -> unreadable|>];

(* 成績簿の 1 人分。読めないとき・成績簿が無いときは Missing *)
iNBXPersonGradeRow[rows_, id_String] := If[! ListQ[rows], Missing["Unreadable"],
  With[{r = SelectFirst[Select[rows, AssociationQ], ToString[Lookup[#, "StudentID", ""]] === id &, None]},
    If[r === None, Missing["NoRow"], KeyTake[r, {"Section", "Team", "Scores", "Components", "MissingItems", "Total"}]]]];

Options[SourceVaultCoursePersonLookup] = {"AccessLevel" -> 0.5, "Lectures" -> All, "Gradebook" -> True, "Notebooks" -> True, "Limit" -> 20};
SourceVaultCoursePersonLookup[query_String, OptionsPattern[]] := Module[
  {al = OptionValue["AccessLevel"], lim = OptionValue["Limit"], lecOpt = OptionValue["Lectures"], terms, course, people = {}, total = 0, ro, books = <||>,
   gradeFail = 0, queries, nbRows = {}, nbSecure = None, seen = <||>, pl = 0.},
  If[! iNBXALOK[al], Return[iNBXFail["BadArguments", "\"AccessLevel\" は 0〜1 の数です。"]]];
  If[! (IntegerQ[lim] && lim >= 1), Return[iNBXFail["BadArguments", "\"Limit\" は 1 以上の整数 (返す人数の上限) です。"]]];
  If[! (lecOpt === All || MatchQ[lecOpt, {___String}]), Return[iNBXFail["BadArguments", "\"Lectures\" は All か、科目の名前の一覧です。"]]];
  terms = iNBXTerms[query];
  If[terms === {}, Return[iNBXFail["BadQuery", "氏名か学籍番号を渡してください (空の検索語では引きません)。"]]];
  If[! iNBXTermsOKQ[terms], Return[iNBXFail["BadQuery", "検索語は 8 語まで、1 語は 100 文字までです。"]]];
  (* --- 1 回のタッチ (案 (a))。名簿・成績とセルの中身を両方引く、尋ねられる評価なら、名簿を読む前に索引を開く。
     索引がもう開いている・断片が無いときは尋ねない (名簿・成績は今までどおり組ごとに尋ねる)。成績簿を読まないときは名簿だけをついでに開く。
     開けなかったとき (取消など) は、atrest がこの評価の「もう尋ねない」を 3 組に付けるので、続く読み出しは窓を出さずに断られる --- *)
  If[al >= $iNBXPersonPL && iNBXCourseReadyQ[] && TrueQ[OptionValue["Notebooks"]] && iNBXCanAskQ[],
    Quiet @ Check[iNBXOpenIndex[If[TrueQ[OptionValue["Gradebook"]] && iNBXDefinedQ[SourceVault`SourceVaultCourseGradebook],
      "person-lookup", "person-lookup-roster"], False], Null]];
  (* --- 名簿と成績 (PL 1.0)。アクセスレベルが 1 のときだけ読む (読んでから伏せることはしない) --- *)
  course = Which[
    ! iNBXCourseReadyQ[], <|"Status" -> "Unavailable", "Hint" -> "SourceVault_course.wl が読み込まれていないので、名簿と成績は引いていません。"|>,
    al < $iNBXPersonPL, <|"Status" -> "NotRequested",
      "Hint" -> "名簿と成績の行は PL 1.0 なので、引いていません。引くには、FE のセルの評価で \"AccessLevel\" -> 1 を渡してください (索引の暗号化した断片があれば、索引・名簿・成績をまとめて PIN とタッチ 1 回。無ければ名簿・成績の鍵の組ごとに 1 回ずつ求めます)。"|>,
    True,
      ro = iNBXPersonRoster[terms, lecOpt];
      people = KeyValueMap[Function[{id, hs}, <|"StudentID" -> id, "StudentName" -> First[hs]["StudentName"],
          "Lectures" -> (KeyTake[#, {"Lecture", "Status"}] & /@ hs), "PrivacyLevel" -> $iNBXPersonPL|>], GroupBy[ro["Hits"], #["StudentID"] &]];
      total = Length[people];
      people = Take[SortBy[people, #["StudentID"] &], UpTo[lim]];
      If[TrueQ[OptionValue["Gradebook"]] && iNBXDefinedQ[SourceVault`SourceVaultCourseGradebook],
        people = Function[p, Append[p, "Lectures" -> Function[l,
              If[! KeyExistsQ[books, l["Lecture"]],
                books[l["Lecture"]] = Quiet @ Check[SourceVault`SourceVaultCourseGradebook[l["Lecture"], "Status" -> All], $Failed];
                If[! ListQ[books[l["Lecture"]]], gradeFail++]];
              Append[l, "Gradebook" -> iNBXPersonGradeRow[books[l["Lecture"]], p["StudentID"]]]] /@ p["Lectures"]]] /@ people];
      <|"Status" -> "Searched", "Lectures" -> ro["Lectures"], "Unreadable" -> ro["Unreadable"], "GradebooksUnreadable" -> gradeFail,
        "Matched" -> total, "Returned" -> Length[people],
        "Hint" -> StringJoin[
          If[ro["Unreadable"] > 0, "読めなかった名簿が " <> ToString[ro["Unreadable"]] <> " 科目あります (問い合わせで取消したか、ここからは尋ねられない評価)。", ""],
          If[gradeFail > 0, "読めなかった成績簿が " <> ToString[gradeFail] <> " 科目あります。", ""],
          If[total > Length[people], "当たった人が " <> ToString[total] <> " 人いて、" <> ToString[Length[people]] <> " 人だけ返しました。語を足して絞ってください。", ""]]|>];
  If[people =!= {}, pl = $iNBXPersonPL];
  (* --- ノートブックの暗号化セル。検索語そのものと、当たった人の学籍番号・氏名で引く (同じ評価なので、索引を開くのは 1 回) --- *)
  If[TrueQ[OptionValue["Notebooks"]],
    queries = DeleteDuplicates[Join[{query},
      Join @@ ({#["StudentID"], #["StudentName"]} & /@ Take[people, UpTo[$iNBXPersonNotebookMax]])]];
    queries = Select[queries, StringQ[#] && iNBXTerms[#] =!= {} && iNBXTermsOKQ[iNBXTerms[#]] &];
    Scan[Function[q, With[{r = SourceVaultNotebookSearch[q, "AccessLevel" -> al]},
        If[AssociationQ[r],
          If[nbSecure === None, nbSecure = Lookup[r, "Secure", None]];
          Scan[Function[row, With[{k = {row["Tier"], Lookup[row, "NotebookKey", ""], row["CellUUID"]}},
              If[! KeyExistsQ[seen, k], seen[k] = True; AppendTo[nbRows, row]]]], Lookup[r, "Results", {}]];
          pl = Max[pl, Replace[Lookup[r, "PrivacyLevel", 0.], Except[_?NumericQ] -> 1.]]]]], queries]];
  iNBXNotePrivacy[pl];
  <|"Status" -> "OK", "AccessLevel" -> al, "People" -> people, "Course" -> course,
    "Notebooks" -> nbRows, "Secure" -> nbSecure, "PrivacyLevel" -> pl|>];
SourceVaultCoursePersonLookup[___] := iNBXFail["BadArguments", "SourceVaultCoursePersonLookup[氏名か学籍番号, \"AccessLevel\" -> 数] の形で渡してください。"];

(* ------------------------------------------------------------
   承認ヘッド・機密ヘッド・privacy の契約
   ------------------------------------------------------------ *)
$iNBXPrivateHeads = {
  {"SourceVaultCoursePersonLookup", 1.0, "アクセスレベル 1 では、名簿 (履修者) と成績簿を course の公開の関数で読み、当たった人の学籍番号・氏名・科目・成績の行を返す (セルの中身も引くときは、索引・名簿・成績の鍵を 1 回のタッチでほどき、名簿と成績の鍵をこの評価の間だけ持つ。鍵は戻り値に載らない)。あわせて SourceVaultNotebookSearch の行 (0.95 以上ではセルの文の抜粋) を返す。1 未満では名簿と成績を読まない。読んだ PL は SourceVaultNotePrivacy で評価に記録する。検索語は記録しない。"},
  {"SourceVaultNotebookSearch", 1.0, "アクセスレベル 0.95 以上では、索引 I3 を復号して、当たったセルの文の抜粋 (Snippet) を返す。0.95 未満ではスキーマの段の行だけを返す。読んだ PL は SourceVaultNotePrivacy で評価に記録する。"}};
$iNBXResultHeads = {
  {"SourceVaultNBIndexCells", "索引 I0 の行 (ノートブックのパス・スキーマ・ラベル) を返す。行の PL は、スキーマの PL (0.3) とノートブックの PL (公開可と宣言 0.4・宣言なし 0.5・Private と宣言 1.0) の高い方で、\"AccessLevel\" より高い行は返さない。返した行の最大の PL を SourceVaultNotePrivacy で記録する。"},
  {"SourceVaultNBIndexMissing", "索引 I0 にあって索引 I3 に断片の無い置物セルの行を返す。行の PL と記録は SourceVaultNBIndexCells と同じ。"},
  {"SourceVaultNBIndexSchemaSearch", "索引 I0 だけを引いた行を返す。キーに触れず、セルの中身は読まない。行の PL と記録は SourceVaultNBIndexCells と同じ。"},
  {"SourceVaultNBIndexScan", "フォルダの .nb を回して索引 I0 を更新する。セルの中身は読まない。返すのは数・時間と、読めなかったファイルのパス (\"Failed\")。パスを返したときだけ、SourceVaultNotePrivacy で 1.0 を記録する (どのノートブックか確かめられないので、いちばん厳しく)。"}};

Quiet @ Check[
  NBAccess`NBRegisterApprovalHeads[{"SourceVaultNotebookSearch", "SourceVaultNBIndexMerge", "SourceVaultCoursePersonLookup"}],
  Null];

iNBXRegisterPrivacyContracts[] := Quiet @ Check[
  If[Length[DownValues[SourceVault`SourceVaultRegisterPrivacyContract]] > 0,
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Private", "Exit" -> "Head", "Sources" -> {"notebook"}, "Module" -> "SourceVault_nbindex.wl", "Note" -> Last[#]|>] &,
      $iNBXPrivateHeads];
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Private", "Exit" -> "Result", "Sources" -> {"notebook"}, "Module" -> "SourceVault_nbindex.wl", "Note" -> Last[#]|>] &,
      $iNBXResultHeads];
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#],
        <|"Class" -> "Internal", "Module" -> "SourceVault_nbindex.wl", "NoDataFlow" -> Last[#]|>] &,
      {{"SourceVaultNBIndexNoteNotebook", "閉じた .nb の置物セルの平文の情報をこの機の索引 I0 に記録する。返すのは、呼び出し側が渡したパス・キー・数だけ。"},
       {"SourceVaultNBIndexWriteShard", "呼び出し側が渡した平文のセルの文を、鍵の組 nbindex の公開鍵で暗号化して断片に書く。返すのは断片の名前 (CellUUID と暗号文のハッシュの先頭)・文字数・鍵の版だけで、文は返さない。"},
       {"SourceVaultNBIndexStatus", "索引の数と、メモリに開いている索引の残り時間だけを返す。ノートブックやフォルダのパス・セルの中身は返さない。"},
       {"SourceVaultNBIndexMerge", "索引 I3 を復号して区画に書き直す。返すのは区画の名前と数だけで、復号した文は返さない。"},
       {"SourceVaultNBIndexClose", "メモリに開いている索引を捨てる。データは返さない。"},
       {"$SourceVaultNBIndexMaxChars", "設定値。断片 1 個に入れる文の上限の文字数。"},
       {"$SourceVaultNBIndexMergeThreshold", "設定値。自動でまとめる断片の数。"}}]],
  Null];
iNBXRegisterPrivacyContracts[];

iNBXRegisterConfidentialHeads[] := Quiet @ Check[
  If[Length[DownValues[NBAccess`NBRegisterConfidentialHead]] > 0,
    Scan[NBAccess`NBRegisterConfidentialHead[#[[1]], #[[2]]] &, $iNBXPrivateHeads]],
  Null];
iNBXRegisterConfidentialHeads[];

End[];
EndPackage[];
