(* ::Package:: *)

(* ============================================================
   SourceVault_maildb.wl -- MailDB -> SourceVault snapshot adapter (Phase SV-E5)

   This file is encoded in UTF-8.
   Load order: ... -> SourceVault_encryptedstore.wl -> SourceVault_keys.wl
               -> SourceVault_addressbook.wl -> SourceVault_maildb.wl

   \:65e7 maildb (maildb_legacy.wl) \:306e\:6708\:6b21 .wl record \:3092 SourceVaultMailSnapshot \:306b\:6b63\:898f\:5316\:3059\:308b\:3002
   \:7b2c\:4e00\:30b9\:30e9\:30a4\:30b9:
     - RecordId / MessageIDToken \:306f SourceVault:mailid:mac:v1 \:306e keyed HMAC
     - body \:306f SourceVaultEncryptedPut \:3067\:6697\:53f7\:5316 (inline)\:3002PL \:306f fail-safe (\:65e2\:5b9a 0.85)
     - maildb privacy(0/1) \:306f provenance \:306e\:307f\:3002release/cloud \:5224\:5b9a\:306e\:771f\:5b9f\:6e90\:306b\:3057\:306a\:3044
     - From/To/Cc \:3092 AddressBook \:306b\:7167\:5408 (AddressBookRefs)
     - header (subject/from/to) \:306f\:65e2\:5b9a\:3067\:5e73\:6587 + token (Dropbox \:524d\:63d0)\:3002EncryptHeaders->True \:3067\:6697\:53f7\:5316
     - \:6dfb\:4ed8\:306f\:4ef6\:6570\:306e\:307f\:3002embedding \:306f\:672a\:53d6\:308a\:8fbc\:307f (provenance \:306b cloud \:7531\:6765\:30d5\:30e9\:30b0)
   ============================================================ *)

BeginPackage["SourceVault`", {"NBAccess`"}];

SourceVaultMailSnapshotFromMaildb::usage = "SourceVaultMailSnapshotFromMaildb[record_Association, mbox_String, opts] \:306f\:65e7 maildb record \:3092 SourceVaultMailSnapshot \:306b\:5909\:63db\:3059\:308b\:3002body \:306f\:6697\:53f7\:5316\:3001PL \:306f fail-safe\:3002";
SourceVaultImportMaildbFile::usage = "SourceVaultImportMaildbFile[file_String, mbox_String, opts] \:306f\:65e7 maildb \:6708\:6b21 .wl \:3092\:8aad\:307f\:3001\:5404 record \:3092 MailSnapshot \:306b\:5909\:63db\:3059\:308b\:3002Persist->True \:3067 snapshot store \:306b\:4fdd\:5b58\:3002";
SourceVaultMailSnapshotPut::usage = "SourceVaultMailSnapshotPut[snapshot, opts] \:306f snapshot \:3092 RecordId \:3092\:30ad\:30fc\:306b store \:3078\:4fdd\:5b58 (\:51aa\:7b49)\:3002";
SourceVaultBackfillMailBodies::usage = "SourceVaultBackfillMailBodies[opts] \:306f\:30ed\:30fc\:30c9\:6e08\:307f snapshot \:306e\:3046\:3061\:672c\:6587\:304c HTML \:306e\:65e7 record \:3092\:3001\:8aad\:3081\:308b\:5e73\:6587\:3078\:5909\:63db\:3057\:3066\:518d\:683c\:7d0d\:3059\:308b (\:539f\:6587\:306f BodyRaw \:306b\:6e29\:5b58\:3001MailMetadataPublic[\"BodyWasHTML\"]->True)\:3002ingest \:6642 HTML \:30c6\:30ad\:30b9\:30c8\:5316\:3092\:5c0e\:5165\:3059\:308b\:524d\:306e\:30e1\:30fc\:30eb\:7528 backfill\:3002opts: \"Limit\"(\:65e2\:5b9a Infinity), \"DryRun\"->True(\:4ef6\:6570\:3060\:3051\:6570\:3048\:66f8\:8fbc\:307e\:306a\:3044), \"Persist\"(\:65e2\:5b9a True), \"CheckpointEvery\"(\:65e2\:5b9a 20)\:3002\:8981\:7d04\:3082\:4f5c\:308a\:76f4\:3059\:306b\:306f\:5225\:9014 SourceVaultInferMailDerivedBatch[\"Refresh\"->...] \:3092\:5b9f\:884c\:3059\:308b\:3002";
SourceVaultMailSnapshotGet::usage = "SourceVaultMailSnapshotGet[recordId] \:306f\:4fdd\:5b58\:6e08\:307f snapshot \:3092\:8fd4\:3059\:3002";
SourceVaultMailSnapshotList::usage = "SourceVaultMailSnapshotList[] \:306f\:4fdd\:5b58\:6e08\:307f snapshot \:3092\:8fd4\:3059\:3002";
SourceVaultIdentityBackfillFromMail::usage = "SourceVaultIdentityBackfillFromMail[] \:306f\:73fe\:5728\:30ed\:30fc\:30c9\:6e08\:307f\:306e snapshot \:306e\:5e73\:6587 From/To/Cc \:3092\:8d70\:67fb\:3057\:3066\:8b58\:5225\:5b50(2\:5c64\:30a2\:30c9\:30ec\:30b9\:5e33)\:3092\:4e00\:62ec\:751f\:6210\:3059\:308b\:3002\:518d\:53d6\:8fbc\:4e0d\:8981\:3002\:30b9\:30b3\:30fc\:30d7\:306f\:5148\:306b SourceVaultMailEnsureLoaded \:3067\:6c7a\:3081\:308b\:3002";
SourceVaultSearchMailSnapshots::usage = "SourceVaultSearchMailSnapshots[query_String:\"\", opts] \:306f subject/summary \:90e8\:5206\:4e00\:81f4 + From / To / FromContact / MBox / DateFrom / DateTo / HasAttachment / Category / HasDeadline / DeadlineFrom / DeadlineTo \:3067\:691c\:7d22\:3057\:3001Newest(\:65e2\:5b9a True)\:3067\:65e5\:4ed8\:964d\:9806\:3001Limit \:3067\:4ef6\:6570\:5236\:9650\:3059\:308b\:3002Category \:306f $SourceVaultMailCategories \:306e\:30c8\:30fc\:30af\:30f3(\:65e5\:672c\:8a9e\:540d \"\:4f5c\:696d\:4f9d\:983c\" \:7b49\:3067\:3082\:53ef)\:3002DeadlineFrom/DeadlineTo \:306f\:3006\:5207\:65e5\:3092\:65e5\:5358\:4f4d\:5305\:542b\:3067\:7bc4\:56f2\:6307\:5b9a(\:4f8b: \:4eca\:9031\:3006\:5207\:306e\:4f5c\:696d\:4f9d\:983c = \"Category\"->\"TaskRequest\", \"DeadlineFrom\"->\:4eca\:65e5, \"DeadlineTo\"->\:9031\:672b)\:3002SortBy \:306f \"Date\"|\"Priority\"|\"PrivacyLevel\"|\"Deadline\"\:3002ExcludeAgenda->True \:3067\:30eb\:30fc\:30c1\:30f3\:30a2\:30b8\:30a7\:30f3\:30c0(SourceVaultRoutineAgendaView/Data \:306e\:8981\:5bfe\:5fdc\:30e1\:30fc\:30eb \:2709 \:30d0\:30f3\:30c9)\:304c\:65e2\:306b\:62fe\:3063\:3066\:3044\:308b\:30e1\:30fc\:30eb\:3068\:305d\:306e\:30b9\:30ec\:30c3\:30c9\:3092\:4e00\:89a7\:304b\:3089\:9664\:5916\:3059\:308b(\:4e8c\:5ea6\:624b\:9593\:56de\:907f)\:3002\"Item\" \:3067\:4ee3\:8868\:30e1\:30fc\:30eb\:306e\:307f\:9664\:5916\:3001{rid,..} \:3067\:660e\:793a\:6307\:5b9a\:3002AgendaItems \:306b\:8a08\:7b97\:6e08\:307f\:30a2\:30b8\:30a7\:30f3\:30c0(MailAgendaItems/RoutineAgendaData \:306e\:623b\:308a\:5024)\:3092\:6ce8\:5165\:3059\:308c\:3070\:518d\:8a08\:7b97\:3057\:306a\:3044\:3002Resolved->False \:3067\:5bfe\:5fdc\:6e08\:307f(agenda.json \:306e Dismissed/NotebookCreated \:307e\:305f\:306f\:8fd4\:4fe1\:6e08\:307f)\:3092\:9664\:304d\:3001True \:3067\:5bfe\:5fdc\:6e08\:307f\:3060\:3051\:3092\:8868\:793a\:3059\:308b(\:65e2\:5b9a All = \:4e21\:65b9)\:3002ExcludeAgenda \:304c\:300c\:672a\:5bfe\:5fdc\:306e\:8981\:5bfe\:5fdc\:30e1\:30fc\:30eb\:300d\:3092\:9664\:304f\:306e\:3068\:88dc\:5b8c\:95a2\:4fc2\:3067\:3001\:4f75\:7528\:3067\:304d\:308b\:3002";
SourceVaultMailSummaryRow::usage = "SourceVaultMailSummaryRow[snapshot] \:306f\:4e00\:89a7\:8868\:793a\:7528\:306e\:4f4e\:6f0f\:6d29\:884c <|Date, From, Subject, Category, Deadline, Attach, MBox, RecordId, BodyEncrypted|> \:3092\:8fd4\:3059\:3002From \:306f AddressBook \:89e3\:6c7a\:6642\:306f\:8868\:793a\:540d\:3002Category \:306f\:4f9d\:983c\:30ab\:30c6\:30b4\:30ea\:30c8\:30fc\:30af\:30f3\:3001Deadline \:306f\:3006\:5207\:306e ISO \:6587\:5b57\:5217 (\:7121\:3051\:308c\:3070 Missing)\:3002";
$SourceVaultMailCategories::usage = "\:30e1\:30fc\:30eb\:6d3e\:751f\:30ab\:30c6\:30b4\:30ea\:306e\:8a9e\:5f59: InfoProvision=\:60c5\:5831\:63d0\:4f9b, AttendanceRequest=(\:4f1a\:8b70\:7b49\:3078\:306e)\:51fa\:5e2d\:4f9d\:983c, TaskRequest=\:4f5c\:696d\:30fb\:4ed5\:4e8b\:306e\:4f9d\:983c, Confirmation=\:78ba\:8a8d\:30fb\:627f\:8a8d\:4f9d\:983c, Report=\:5831\:544a, Notice=\:901a\:77e5\:30fb\:4e00\:6589\:914d\:4fe1, Other=\:305d\:306e\:4ed6\:3002Derived.Category \:3068\:691c\:7d22\:30aa\:30d7\:30b7\:30e7\:30f3 \"Category\" \:3067\:4f7f\:3046\:3002";
SourceVaultMailSearchSummary::usage = "SourceVaultMailSearchSummary[query_String:\"\", opts] \:306f\:691c\:7d22\:7d50\:679c\:3092 SummaryRow \:306e\:30ea\:30b9\:30c8(\:65b0\:7740\:9806\:30fbLimit \:9069\:7528)\:3067\:8fd4\:3059\:3002";
SourceVaultMailDataset::usage = "SourceVaultMailDataset[query_String:\"\", opts] \:306f\:691c\:7d22\:7d50\:679c\:3092\:7d20\:306e Dataset \:3067\:8fd4\:3059(\:5217\:30bd\:30fc\:30c8\:7528\:3001\:30dc\:30bf\:30f3\:7121\:3057)\:3002";
SourceVaultMailStoreSave::usage = "SourceVaultMailStoreSave[\"All\"->False] \:306f\:5909\:66f4\:306e\:3042\:3063\:305f\:6708\:6b21\:30b7\:30e3\:30fc\:30c9\:306e\:307f (All->True \:3067\:5168\:30b7\:30e3\:30fc\:30c9) \:3092 byte-exact \:4fdd\:5b58\:3059\:308b\:3002";
SourceVaultMailStoreLoad::usage = "SourceVaultMailStoreLoad[] \:306f\:5168\:30b7\:30e3\:30fc\:30c9\:3092\:8aad\:307f\:8fbc\:3080(\:91cd\:3044)\:3002\:901a\:5e38\:306f SourceVaultMailEnsureLoaded \:3067\:5fc5\:8981\:5206\:3060\:3051\:9045\:5ef6\:30ed\:30fc\:30c9\:3059\:308b\:3002";
SourceVaultMailAvailableShards::usage = "SourceVaultMailAvailableShards[mbox_:All] \:306f\:30c7\:30a3\:30b9\:30af\:4e0a\:306e\:30b7\:30e3\:30fc\:30c9 {mbox, yyyymm} \:306e\:4e00\:89a7\:3092\:30ed\:30fc\:30c9\:305b\:305a\:306b\:8fd4\:3059\:3002";
SourceVaultMailEnsureLoaded::usage = "SourceVaultMailEnsureLoaded[mbox_String, period_:Automatic] \:306f\:6307\:5b9a mbox \:306e\:671f\:9593\:5206\:30b7\:30e3\:30fc\:30c9\:3060\:3051\:3092\:30e1\:30e2\:30ea\:3078\:9045\:5ef6\:30ed\:30fc\:30c9\:3059\:308b\:3002period: \"YYYYMM\" | {from,to} | \"Latest\"/Automatic | n(\:76f4\:8fd1n\:6708) | All\:3002period \:306f\:4f4d\:7f6e\:5f15\:6570\:3060\:304c \"Latest\"->n \:306e Rule \:5f62\:3067\:3082\:53d7\:3051\:308b (SourceVaultMailView \:306e \"Latest\" \:30aa\:30d7\:30b7\:30e7\:30f3\:3068\:7d9a\:3051\:3066\:66f8\:3044\:3066\:3082\:9ed9\:3063\:3066 0 \:4ef6\:306b\:306a\:3089\:306a\:3044)\:3002\:65e2\:30ed\:30fc\:30c9\:306f\:518d\:8aad\:8fbc\:3057\:306a\:3044\:3002";
SourceVaultMailLoadShard::usage = "SourceVaultMailLoadShard[\"mbox/yyyymm\"] \:306f1\:30b7\:30e3\:30fc\:30c9\:3092\:30ed\:30fc\:30c9\:3059\:308b\:3002";
SourceVaultMailUnloadAll::usage = "SourceVaultMailUnloadAll[] \:306f\:30e1\:30e2\:30ea\:4e0a\:306e snapshot \:3092\:89e3\:653e\:3059\:308b\:3002";
SourceVaultMailLoadedCount::usage = "SourceVaultMailLoadedCount[] \:306f\:73fe\:5728\:30e1\:30e2\:30ea\:306b\:3042\:308b snapshot \:6570\:3092\:8fd4\:3059\:3002";
SourceVaultMailStoreRoot::usage = "SourceVaultMailStoreRoot[] \:306f snapshot store \:306e\:30eb\:30fc\:30c8\:3092\:8fd4\:3059\:3002";
SourceVaultMailShardPath::usage = "SourceVaultMailShardPath[\"mbox/yyyymm\"] \:306f\:6708\:6b21\:30b7\:30e3\:30fc\:30c9\:306e\:30d1\:30b9\:3092\:8fd4\:3059\:3002";
SourceVaultMailMigrateToShards::usage = "SourceVaultMailMigrateToShards[] \:306f\:65e7\:5358\:4e00\:30d5\:30a1\:30a4\:30eb snapshots.svmail \:3092 mbox\[Times]\:6708\:306e\:30b7\:30e3\:30fc\:30c9\:306b\:79fb\:884c\:3057\:3001\:65e7\:30d5\:30a1\:30a4\:30eb\:3092 .bak \:306b\:3059\:308b\:3002";
SourceVaultMailStorePath::usage = "SourceVaultMailStorePath[] \:306f\:65e7\:5358\:4e00\:30d5\:30a1\:30a4\:30eb (\:79fb\:884c\:7528) \:306e\:30d1\:30b9\:3092\:8fd4\:3059\:3002";
$SourceVaultMailStoreRoot::usage = "mail snapshot store \:306e\:30eb\:30fc\:30c8 (\:65e2\:5b9a PrivateVault/mail/snapshots)\:3002\:30c6\:30b9\:30c8\:3067\:4e0a\:66f8\:304d\:53ef\:3002";
$SourceVaultMailAgendaExcludeCacheTTL::usage = "$SourceVaultMailAgendaExcludeCacheTTL \:306f ExcludeAgenda->True \:306e\:4e00\:89a7\:95a2\:6570\:304c\:30eb\:30fc\:30c1\:30f3\:30a2\:30b8\:30a7\:30f3\:30c0\:9805\:76ee\:3092\:518d\:8a08\:7b97\:305b\:305a\:4f7f\:3044\:56de\:3059\:79d2\:6570 (\:65e2\:5b9a 60)\:30020 \:3067\:6bce\:56de\:518d\:8a08\:7b97\:3059\:308b\:3002";
SourceVaultMailInteractionStats::usage = "SourceVaultMailInteractionStats[recordId] \:306f\:305d\:306e\:30e1\:30fc\:30eb\:306e\:64cd\:4f5c\:8a18\:9332 <|\"OpenCount\",\"LastOpened\",\"RepliedCount\",\"RepliedAt\"|> \:3092\:8fd4\:3059 (\:672c\:6587\:8868\:793a\:3067\:958b\:5c01\:56de\:6570\:3001\:8fd4\:4fe1\:9001\:4fe1\:3067\:8fd4\:4fe1\:6e08\:3092\:8a18\:9332)\:3002SourceVaultMailInteractionStats[] \:306f\:5168\:4ef6 (RecordId \:30ad\:30fc) \:3092\:8fd4\:3059\:3002\:8a18\:9332\:306f <storeRoot>/interaction.json (Dropbox \:5171\:6709)\:3002";
SourceVaultMailSearchIndex::usage = "SourceVaultMailSearchIndex[query:\"\"|{kw1,kw2,...}, opts] \:306f\:30c7\:30a3\:30b9\:30af\:4e0a\:306e\:8efd\:91cf\:30e1\:30bf\:30c7\:30fc\:30bf\:7d22\:5f15 (\:5404 shard \:306e .svmailidx sidecar) \:3060\:3051\:3092\:8d70\:67fb\:3057\:3001snapshot \:672c\:4f53 (\:672c\:6587\:6697\:53f7\:6587) \:3092\:30e1\:30e2\:30ea\:3078\:30ed\:30fc\:30c9\:305b\:305a\:306b\:4f4e\:6f0f\:6d29\:30e1\:30bf/\:30b5\:30de\:30ea\:30fc\:884c (SummaryRow \:5f62 + Summary) \:3092\:8fd4\:3059\:3002opts \:306f SourceVaultSearchMailSnapshots \:3068\:540c\:3058 (To/Cc/FromContact \:7b49 index \:975e\:4fdd\:6301\:306e\:9805\:76ee\:306f\:7121\:8996)\:3002\:5e74\:5358\:4f4d\:306e\:5168\:30e1\:30fc\:30eb\:3092\:30ed\:30fc\:30c9\:3057\:7d9a\:3051\:306a\:304f\:3066\:3082\:691c\:7d22\:3067\:304d\:308b\:3002\:7d22\:5f15\:306f SourceVaultMailStoreSave \:6642\:306b\:81ea\:52d5\:66f4\:65b0\:3055\:308c\:3001\:65e2\:5b58\:30c7\:30fc\:30bf\:306b\:306f SourceVaultMailRebuildMetadataIndex \:3067\:4e00\:62ec\:751f\:6210\:3059\:308b\:3002query は文字列 (件名/要約への部分一致) のほか文字列リストも可で、リストはいずれかに部分一致する OR 検索 (例 {\"科研\",\"KAKENHI\",\"学振\"})。一覧をユーザーに提示するときは戻り値を手組みの Dataset にせず SourceVaultMailSearchIndexView を使う。";
SourceVaultMailRebuildMetadataIndex::usage = "SourceVaultMailRebuildMetadataIndex[mbox_:All] \:306f\:30c7\:30a3\:30b9\:30af\:4e0a\:306e\:5404 shard \:3092\:4e00\:6642\:7684\:306b\:8aad\:307f\:3001\:4f4e\:6f0f\:6d29\:30e1\:30bf\:30c7\:30fc\:30bf\:7d22\:5f15 sidecar (.svmailidx) \:3092\:518d\:751f\:6210\:3059\:308b ($iSVMDStore \:306f\:5909\:66f4\:3057\:306a\:3044)\:3002\:65e2\:5b58 .svmail \:304b\:3089\:7d22\:5f15\:3092\:521d\:56de\:69cb\:7bc9/\:518d\:69cb\:7bc9\:3059\:308b\:306e\:306b\:4f7f\:3046\:3002";
SourceVaultMailIndexedCount::usage = "SourceVaultMailIndexedCount[mbox_:All] \:306f\:30c7\:30a3\:30b9\:30af\:4e0a\:306e\:7d22\:5f15 sidecar \:306b\:542b\:307e\:308c\:308b\:884c\:6570 (\:7d22\:5f15\:6e08\:307f\:30e1\:30fc\:30eb\:6570) \:3092\:8fd4\:3059\:3002";
SourceVaultMailIndexGet::usage = "SourceVaultMailIndexGet[recordId_String] \:306f\:7d22\:5f15 sidecar \:304b\:3089\:8a72\:5f53 RecordId \:306e\:4f4e\:6f0f\:6d29\:30e1\:30bf/\:30b5\:30de\:30ea\:30fc\:884c\:30921\:4ef6\:8fd4\:3059 (snapshot \:672c\:4f53\:306f\:30ed\:30fc\:30c9\:3057\:306a\:3044)\:3002\:7121\:3051\:308c\:3070 Missing[\"NotFound\"]\:3002MCP \:306e\:5358\:4e00 URI \:89e3\:6c7a (sourcevault_get) \:7528\:3002";
SourceVaultMailSnapshotDecryptBody::usage = "SourceVaultMailSnapshotDecryptBody[snapshot] \:306f snapshot \:306e\:6697\:53f7\:5316 body \:3092\:5fa9\:53f7\:3057\:3066\:8fd4\:3059 (MAC \:691c\:8a3c\:7d4c\:7531)\:3002";
SourceVaultMailParseEmails::usage = "SourceVaultMailParseEmails[headerValue_String] \:306f\:30d8\:30c3\:30c0\:6587\:5b57\:5217\:304b\:3089\:30e1\:30fc\:30eb\:30a2\:30c9\:30ec\:30b9\:3092\:62bd\:51fa\:3059\:308b\:3002";
$SourceVaultDefaultImportedMailPL::usage = "import \:6642\:306e\:30e1\:30fc\:30eb\:672c\:6587 PL \:65e2\:5b9a (fail-safe, \:65e2\:5b9a 0.85)\:3002maildb privacy \:306f\:4fe1\:7528\:3057\:306a\:3044\:3002";
$SourceVaultMailPersonalPrivacyFloor::usage = "\:500b\:4eba\:5b9b\:30e1\:30fc\:30eb(\:30aa\:30fc\:30ca\:30fc\:304c\:76f4\:63a5\:306e To/Cc\:30fb\:975e bulk\:30fb\:5c11\:6570\:5b9b)\:306e\:6d3e\:751f PrivacyLevel \:4e0b\:9650 (\:65e2\:5b9a 0.6)\:3002LLM \:63a8\:8ad6\:304c\:500b\:4eba\:30e1\:30fc\:30eb\:306e privacy \:3092\:4e0b\:3052\:904e\:304e\:308b\:306e\:3092\:9632\:3050\:6c7a\:5b9a\:7684 defense-in-depth\:30020.0 \:3067\:7121\:52b9\:5316\:3002";

Begin["`Private`"];

If[! ValueQ[$SourceVaultDefaultImportedMailPL], $SourceVaultDefaultImportedMailPL = 0.85];
If[! ValueQ[$SourceVaultMailPersonalPrivacyFloor], $SourceVaultMailPersonalPrivacyFloor = 0.6];
$iSVMDPersonalRecipientMax = 4;  (* \:3053\:306e\:6570\:4ee5\:4e0b\:306e\:53d7\:4fe1\:8005=\:500b\:4eba/\:5c0f\:30b0\:30eb\:30fc\:30d7\:901a\:4fe1\:3068\:307f\:306a\:3059 *)

$iSVMDEmailPattern = RegularExpression["[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}"];

SourceVaultMailParseEmails[s_String] :=
  DeleteDuplicates[ToLowerCase /@ StringCases[s, $iSVMDEmailPattern]];
SourceVaultMailParseEmails[_] := {};

iSVMDFirstEmail[s_] := With[{es = SourceVaultMailParseEmails[s]}, If[es === {}, Missing["NoEmail"], First[es]]];

(* keyed HMAC token (mailid \:9375)\:3002\:9375\:304c\:7121\:3051\:308c\:3070 Missing\:3002 *)
iSVMDMailToken[str_String] :=
  Module[{k},
    k = Quiet@Check[NBAccess`NBKeyStatus[SourceVault`$SourceVaultDefaultMailIdentityHMACKeyRef], Missing[]];
    If[! AssociationQ[k], Return[Missing["NoKey"]]];
    Quiet@Check[
      NBAccess`NBMacWithKeyRef[SourceVault`$SourceVaultDefaultMailIdentityHMACKeyRef,
        StringToByteArray[str, "UTF-8"], "MailIdentityToken"], Missing["TokenFailed"]]];

(* RecordId = SHA256(canonical {mbox, MessageID})[:24]\:3002\:9375\:306b\:4f9d\:5b58\:3057\:306a\:3044\:6c7a\:5b9a\:7684 ID\:3002
   \:518d import / IMAP \:5897\:5206\:3067\:6052\:4e45\:7684\:306b\:51aa\:7b49 (\:9375\:306e\:6709\:7121\:30fb\:30ed\:30fc\:30c6\:30fc\:30b7\:30e7\:30f3\:3067\:5024\:304c\:5909\:308f\:3089\:306a\:3044)\:3002
   \:9023\:7d50\:9632\:6b62\:304c\:8981\:308b\:7b87\:6240\:306f\:5225\:9014\:30ad\:30fc\:4ed8\:304d MessageIDToken/FromToken/SubjectToken \:3092\:4f7f\:3046\:3002 *)
iSVMDRecordId[mbox_, msgId_] :=
  Module[{canon},
    canon = SourceVault`SourceVaultCanonicalJSONBytes[<|"MBox" -> mbox, "MessageID" -> msgId|>];
    "svmail-" <> StringTake[
       StringJoin[IntegerString[#, 16, 2] & /@ Normal[Hash[canon, "SHA256", "ByteArray"]]], 24]];

iSVMDToUTC[d_] :=
  Which[
    Head[d] === DateObject,
      Quiet@Check[DateString[TimeZoneConvert[d, 0], "ISODateTime"] <> "Z", Missing["BadDate"]],
    StringQ[d], d,
    True, Missing["Unknown"]];

iSVMDAttachmentNames[a_] :=
  Which[
    StringQ[a] && StringTrim[a] =!= "", Select[StringTrim /@ StringSplit[a, ","], # =!= "" &],
    ListQ[a], a, True, {}];
iSVMDAttachmentCount[a_] := Length[iSVMDAttachmentNames[a]];

iSVMDContactRefFor[emailHeader_] :=
  Module[{em, c},
    em = iSVMDFirstEmail[emailHeader];
    If[! StringQ[em], Return[Missing["Unknown"]]];
    c = Quiet@Check[SourceVault`SourceVaultAddressBookFindByEmail[em], Missing[]];
    If[AssociationQ[c], c["ContactId"], Missing["NotInAddressBook"]]];

iSVMDContactRefsFor[emailHeader_] :=
  Module[{ems},
    ems = SourceVaultMailParseEmails[If[StringQ[emailHeader], emailHeader, ""]];
    (Module[{c = Quiet@Check[SourceVault`SourceVaultAddressBookFindByEmail[#], Missing[]]},
        If[AssociationQ[c], c["ContactId"], Missing["NotInAddressBook"]]] &) /@ ems];

(* \:53d6\:8fbc\:6642\:306b From/To/Cc \:3092\:8b58\:5225\:5b50(2\:5c64\:30a2\:30c9\:30ec\:30b9\:5e33)\:3078\:81ea\:52d5\:767b\:9332\:3002identity \:672a\:30ed\:30fc\:30c9\:3067\:3082\:5b89\:5168\:3002 *)
iSVMDIngestIds[header_, mbox_] :=
  Quiet@Check[
    If[StringQ[header] && Length[DownValues[SourceVault`SourceVaultIngestAddressHeader]] > 0,
      SourceVault`SourceVaultIngestAddressHeader[header, "MBox" -> mbox], {}], {}];
iSVMDFirstId[ids_] := If[ListQ[ids] && ids =!= {}, First[ids], Missing["NoIdentifier"]];
iSVMDIdentityEnsureLoaded[] :=
  Quiet@Check[If[Length[DownValues[SourceVault`SourceVaultIdentityEnsureLoaded]] > 0,
     SourceVault`SourceVaultIdentityEnsureLoaded[], Null], Null];
iSVMDIdentitySaveSafe[] :=
  Quiet@Check[If[Length[DownValues[SourceVault`SourceVaultIdentitySave]] > 0,
     SourceVault`SourceVaultIdentitySave[], Null], Null];

(* ============================================================ *)
(* \:672c\:6587\:3092\:300c\:8aad\:3081\:308b\:5e73\:6587\:300d\:306b\:6b63\:898f\:5316\:3059\:308b\:30b3\:30a2\:30d8\:30eb\:30d1 (ingest / \:6d3e\:751f / \:8868\:793a / \:5f15\:7528 / \:7ffb\:8a33\:3067\:5171\:7528)
   (1) \:6539\:884c\:30b3\:30fc\:30c9\:3092 LF \:306b\:7d71\:4e00 (\r\n / \r \:7531\:6765\:306e\:4e8c\:91cd\:6539\:884c\:3092\:9632\:3050\:3002SMTP \:518d\:6b63\:898f\:5316\:3067
       \r \:304c\:6b8b\:308b\:3068 \r\r\n \:306b\:306a\:308a\:53d7\:4fe1\:5074\:3067\:7a7a\:884c\:304c\:5165\:308b \[HorizontalLine]\[HorizontalLine] \:65e7 maildb replyMail \:8e0f\:8972)\:3002
   (2) \:672c\:6587\:304c HTML \:306a\:3089\:30d7\:30ec\:30fc\:30f3\:30c6\:30ad\:30b9\:30c8\:3078\:5909\:63db (HTML \:30e1\:30fc\:30eb\:3092\:8aad\:3081\:308b\:3088\:3046\:306b)\:3002
   FE \:975e\:4f9d\:5b58\:306a\:306e\:3067 headless \:3067\:3082\:52d5\:304f\:3002 *)
(* ============================================================ *)
iSVUINormalizeNewlines[s_String] := StringReplace[s, {"\r\n" -> "\n", "\r" -> "\n"}];
iSVUINormalizeNewlines[_] := "";

iSVUILooksLikeHTML[s_String] :=
  StringContainsQ[s,
    {"<!doctype html", "<html", "<body", "<div", "<table", "<p>", "<br", "<span", "<meta "},
    IgnoreCase -> True];
iSVUILooksLikeHTML[_] := False;

(* HTML -> \:30d7\:30ec\:30fc\:30f3\:30c6\:30ad\:30b9\:30c8\:3002FE \:975e\:4f9d\:5b58\:306e ImportString \:3092\:512a\:5148\:3057\:3001\:5931\:6557\:6642\:306f\:30bf\:30b0\:9664\:53bb\:3067\:4ee3\:66ff\:3002 *)
iSVUIHtmlToText[s_String] :=
  Module[{t},
    t = TimeConstrained[
      Quiet@Check[ImportString[s, {"HTML", "Plaintext"}], $Failed], 15, $Failed];
    If[! StringQ[t] || StringTrim[t] === "",
      (* \:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af: script/style \:9664\:53bb -> \:30bf\:30b0\:9664\:53bb -> \:4e3b\:8981\:30a8\:30f3\:30c6\:30a3\:30c6\:30a3\:5fa9\:5143 *)
      t = StringReplace[s, {
        RegularExpression["(?is)<(script|style)[^>]*>.*?</\\1>"] -> " ",
        RegularExpression["(?s)<[^>]+>"] -> ""}];
      t = StringReplace[t, {
        "&nbsp;" -> " ", "&amp;" -> "&", "&lt;" -> "<", "&gt;" -> ">",
        "&quot;" -> "\"", "&#39;" -> "'", "&apos;" -> "'"}]];
    (* \:9023\:7d9a\:3059\:308b\:7a7a\:884c\:3092\:6700\:59271\:3064\:306b\:5727\:7e2e (HTML \:5909\:63db\:306f\:7a7a\:884c\:3092\:91cf\:7523\:3057\:304c\:3061) *)
    StringTrim@StringReplace[iSVUINormalizeNewlines[t], RegularExpression["\\n{3,}"] -> "\n\n"]];

(* \:8868\:793a\:30fb\:5f15\:7528\:30fb\:7ffb\:8a33\:30fb\:6d3e\:751f\:306b\:4f7f\:3046\:8aad\:3081\:308b\:672c\:6587 *)
iSVUIReadableBody[s_String] :=
  With[{t = iSVUINormalizeNewlines[s]},
    If[iSVUILooksLikeHTML[t], iSVUIHtmlToText[t], t]];
iSVUIReadableBody[_] := "";

If[! ValueQ[$iSVMDRepairOnIngest], $iSVMDRepairOnIngest = True];

Options[SourceVaultMailSnapshotFromMaildb] = {
  "PrivacyLevel" -> Automatic, "EncryptHeaders" -> False, "StoreBody" -> "Encrypted"};

SourceVaultMailSnapshotFromMaildb[record_Association, mbox_String, OptionsPattern[]] :=
  Module[{msgId, recId, pl, subject, from, to, cc, body, bodyStored, bodyWasHTML,
     encHeaders, bodyRef, headerEnc, mdPrivacy, mailDelivery, snapshot, bodyRepair = None, bodyDamage = None, payload},
    msgId = ToString[Lookup[record, "id", Lookup[record, "MessageID", "unknown"]]];
    recId = iSVMDRecordId[mbox, msgId];
    pl = OptionValue["PrivacyLevel"] /. Automatic -> $SourceVaultDefaultImportedMailPL;
    encHeaders = TrueQ[OptionValue["EncryptHeaders"]];
    subject = ToString[Lookup[record, "subject", ""]];
    from = ToString[Lookup[record, "from", ""]];
    to   = ToString[Lookup[record, "to", ""]];
    cc   = ToString[Lookup[record, "cc", ""]];
    body = Lookup[record, "body", Missing["NoBody"]];
    (* 2026-11-17: a body whose 8th bit was lost on the way (7 bit text full of control characters) is restored here,
       while the text still has its own line ends (a bare line feed / carriage return is a damaged byte, not a line
       end). Only when the restoration explains the control characters and gives Japanese; the text as it arrived
       is kept in the encrypted record (BodyBeforeRepair). $iSVMDRepairOnIngest = False switches it off. *)
    If[StringQ[body] && $iSVMDRepairOnIngest =!= False,
      Module[{a = Quiet @ Check[TimeConstrained[iSVMDHighBitAnalyze[body], 20, $Failed], $Failed], a2},
        (* second try, unless the arrived form restores with nothing left over: the form the body is stored in (every
           line end the same). Whatever a relay did to the line ends, this is the form SourceVaultMailBodyRepair
           restores afterwards, so the ingest does at least as well. The one that leaves less unexplained is taken. *)
        If[AssociationQ[a] && TrueQ[a["Signature"]] && ! (StringQ[a["Best"]] && iSVMDHighBitLeft[a] == 0),
          a2 = Quiet @ Check[TimeConstrained[iSVMDHighBitAnalyze[iSVUINormalizeNewlines[body]], 20, $Failed], $Failed];
          If[AssociationQ[a2] && StringQ[a2["Best"]] && (! StringQ[a["Best"]] || iSVMDHighBitLeft[a2] < iSVMDHighBitLeft[a]),
            a = Join[a2, <|"LineEnds" -> Lookup[a, "LineEnds", Missing[]], "StoredFormUsed" -> True|>]]];
        If[AssociationQ[a] && TrueQ[a["Signature"]], bodyDamage = iSVMDDamageNote[a]];
        If[AssociationQ[a] && StringQ[a["Best"]] && StringQ[iSVMDHighBitText[a]],
          bodyRepair = <|"Name" -> a["Best"], "Original" -> body|>; body = iSVMDHighBitText[a]]]];
    mdPrivacy = Lookup[record, "privacy", Missing["Unknown"]];

    (* \:672c\:6587\:3092 ingest \:6642\:306b\:300c\:8aad\:3081\:308b\:5e73\:6587\:300d\:3078\:3002HTML \:30e1\:30fc\:30eb\:306f\:3053\:3053\:3067\:30c6\:30ad\:30b9\:30c8\:5316\:3057\:3066\:683c\:7d0d\:3057\:3001
       \:8868\:793a\:30fb\:691c\:7d22\:30fb\:8981\:7d04\:3092\:30af\:30ea\:30fc\:30f3\:306b\:3059\:308b\:3002HTML \:3060\:3063\:305f\:5834\:5408\:306e\:307f\:539f\:6587\:3092 BodyRaw \:3068\:3057\:3066\:6e29\:5b58
       (URL \:7b49\:306e\:6b20\:843d\:306b\:5099\:3048\:308b)\:3002\:5e73\:6587\:306f LF \:6b63\:898f\:5316\:306e\:307f\:3002\:30d8\:30eb\:30d1\:672a\:30ed\:30fc\:30c9\:6642\:306f\:7d20\:901a\:308a\:3002 *)
    {bodyStored, bodyWasHTML} = If[
       StringQ[body] && Length[DownValues[iSVUIHtmlToText]] > 0,
       With[{norm = iSVUINormalizeNewlines[body]},
         If[iSVUILooksLikeHTML[norm], {iSVUIHtmlToText[body], True}, {norm, False}]],
       {body, False}];

    (* \:914d\:9001 feature (\[Section]8.1.1, \:914d\:7dda(b)): raw header \:3092 fetch \:6642\:306b parse \:3057 coarse feature \:3060\:3051\:4fdd\:5b58\:3002
       raw header \:672c\:4f53\:306f snapshot \:306b\:8f09\:305b\:306a\:3044 (privacy)\:3002mining \:672a\:30ed\:30fc\:30c9/raw header \:7121\:3057\:306f Missing\:3002 *)
    mailDelivery = With[{rh = Lookup[record, "rawheader", Missing[]]},
      If[StringQ[rh] && rh =!= "" &&
         Length[Names["SourceVault`SourceVaultMiningMailHeaderObservation"]] > 0 &&
         Length[DownValues[SourceVault`SourceVaultMiningMailHeaderObservation]] > 0,
        Quiet@Check[
          Lookup[SourceVault`SourceVaultMiningMailHeaderObservation[rh, "SourceID" -> recId],
            "SnapshotFeatures", Missing["NoFeatures"]], Missing["DeliveryParseFailed"]],
        Missing["NoRawHeader"]]];

    (* body: \:65e2\:5b9a\:3067\:6697\:53f7\:5316 (PL fail-safe)\:3002inline EncryptedPayload record\:3002
       Body=\:8aad\:3081\:308b\:5e73\:6587\:3002HTML \:3060\:3063\:305f\:5834\:5408\:306f\:539f\:6587\:3092 BodyRaw \:3068\:3057\:3066\:4f75\:305b\:3066\:6697\:53f7\:5316\:6e29\:5b58\:3002 *)
    bodyRef = If[StringQ[body] && OptionValue["StoreBody"] === "Encrypted",
       With[{put = (payload = Join[<|"Body" -> bodyStored|>,
               If[TrueQ[bodyWasHTML], <|"BodyRaw" -> body|>, <||>],
               If[AssociationQ[bodyRepair], <|"BodyBeforeRepair" -> bodyRepair["Original"]|>, <||>]];
             SourceVault`SourceVaultEncryptedPut[payload,
               "PrivacyLevel" -> pl, "ContentType" -> "MailBody", "Persist" -> False,
               "SensitiveFields" -> Keys[payload]])},
         If[Lookup[put, "Status", ""] === "Stored", put["Record"], Missing["EncryptFailed"]]],
       If[StringQ[body], Missing["NotStored"], Missing["NoBody"]]];

    (* header: \:65e2\:5b9a\:5e73\:6587 + token\:3002EncryptHeaders->True \:3067\:6697\:53f7\:5316 record \:306b\:79fb\:3059\:3002 *)
    headerEnc = If[encHeaders && (StringQ[subject] || StringQ[from]),
       With[{put = SourceVault`SourceVaultEncryptedPut[
            <|"Subject" -> subject, "From" -> from, "To" -> to, "Cc" -> cc|>,
            "PrivacyLevel" -> pl, "ContentType" -> "MailHeader", "Persist" -> False,
            "SensitiveFields" -> {"Subject", "From", "To", "Cc"}]},
         If[Lookup[put, "Status", ""] === "Stored", put["Record"], Missing["EncryptFailed"]]],
       Missing["PlainHeaderAllowed"]];

    snapshot = <|
      "Type" -> "SourceVaultMailSnapshot", "SchemaVersion" -> 1,
      "RecordId" -> recId,
      (* \:9001\:4fe1\:8005\:8a8d\:8a3c (\:4fe1\:983c authserv-id \:306e A-R \:306e\:307f\:63a1\:7528)\:3002legacy maildb \:306f A-R \:7121\:3057
         -> Source "Missing" -> sender-based loosening \:4e0d\:53ef\:3002 *)
      "SenderAuthentication" -> SourceVault`SourceVaultSenderAuthentication[record],
      (* \:914d\:9001 coarse feature (raw header \:306f\:8f09\:305b\:306a\:3044\:3001\[Section]8.1.1)\:3002delivery anomaly\[RightArrow]metacog conflict \:5165\:529b\:3002 *)
      "MailDelivery" -> mailDelivery,
      "MailSource" -> <|
         "Kind" -> "MaildbMonthlyFile", "MBox" -> mbox,
         "MessageIDToken" -> iSVMDMailToken[msgId],
         "ThreadID" -> Missing["SourceHeaderUnavailable"],
         "FetchedAt" -> DateString["ISODateTime"],
         "RawMIMEStatus" -> "UnavailableFromMaildb"|>,
      "MailMetadataPublic" -> <|
         "Date" -> iSVMDToUTC[Lookup[record, "date", Missing["Unknown"]]],
         "HeaderPolicy" -> If[encHeaders, "EncryptedHeader", "PlainHeaderAllowed"],
         "Subject" -> If[encHeaders, Missing["Encrypted"], subject],
         "From" -> If[encHeaders, Missing["Encrypted"], from],
         "To" -> If[encHeaders, Missing["Encrypted"], to],
         "Cc" -> If[encHeaders, Missing["Encrypted"], cc],
         "FromToken" -> iSVMDMailToken[ToString[iSVMDFirstEmail[from]]],
         "SubjectToken" -> iSVMDMailToken[subject],
         "AttachmentCount" -> iSVMDAttachmentCount[Lookup[record, "attachment", ""]],
         "Attachments" -> iSVMDAttachmentNames[Lookup[record, "attachment", ""]],
         "HasBody" -> StringQ[body],
         (* \:672c\:6587\:304c HTML \:7531\:6765\:304b (ingest \:6642\:306b\:30c6\:30ad\:30b9\:30c8\:5316\:3057\:305f)\:3002\:539f\:6587\:306f PayloadRefs.Body \:306e
            BodyRaw \:306b\:6697\:53f7\:5316\:6e29\:5b58\:3002format \:30d5\:30e9\:30b0\:306a\:306e\:3067\:975e\:6a5f\:5bc6 (\:516c\:958b\:30e1\:30bf)\:3002 *)
         "BodyWasHTML" -> TrueQ[bodyWasHTML],
         (* how the fetcher read the body: "<declared charset>><the reading that was used>" (names only; a format
            flag like BodyWasHTML). Missing for the sources that do not say. *)
         "BodyCharset" -> With[{cs = Lookup[record, "bodycharset", Missing[]]},
            If[StringQ[cs] && cs =!= "", cs, Missing["NotRecorded"]]]|>,
      "AddressBookRefs" -> With[{
          fromIds = iSVMDIngestIds[from, mbox],
          toIds = iSVMDIngestIds[to, mbox],
          ccIds = iSVMDIngestIds[cc, mbox]},
        <|"FromContact" -> iSVMDContactRefFor[from],
          "ToContacts" -> iSVMDContactRefsFor[to],
          "CcContacts" -> iSVMDContactRefsFor[cc],
          "FromIdentifier" -> iSVMDFirstId[fromIds],
          "ToIdentifiers" -> toIds,
          "CcIdentifiers" -> ccIds|>],
      "Derived" -> <|
         "PrivacyLevel" -> pl,
         "AccessTags" -> {}, "DenyTags" -> {},
         "Summary" -> Lookup[record, "summary", Missing["NotGenerated"]],
         (* \:30ab\:30c6\:30b4\:30ea ($SourceVaultMailCategories \:30c8\:30fc\:30af\:30f3) \:3068 \:3006\:5207 (ISO \:6587\:5b57\:5217\:3001\:30ed\:30fc\:30ab\:30eb\:6642\:523b\:610f\:56f3)\:3002
            \:65e7 maildb record \:306b\:306f\:7121\:3044\:306e\:3067 LLM \:6d3e\:751f (iSVApplyDerived) \:3067\:57cb\:307e\:308b\:3002 *)
         "Category" -> Missing["NotGenerated"],
         "Deadline" -> Missing["NotGenerated"],
         "Priority" -> Lookup[record, "priority", Missing["NotGenerated"]],
         (* \:6d3e\:751f\:30d5\:30a3\:30fc\:30eb\:30c9 (PL/Priority/Summary) \:304c LLM \:7b49\:3067\:78ba\:5b9a\:6e08\:307f\:304b\:3002
            \:672a\:78ba\:5b9a (\:65b0\:898f IMAP \:53d6\:8fbc\:3067\:672a\:51e6\:7406) \:306f "Pending" -> \:5f8c\:304b\:3089\:5897\:5206\:30d0\:30c3\:30c1\:3067\:51e6\:7406\:3002 *)
         "DerivedStatus" -> With[{sm = Lookup[record, "summary", Missing[]],
              pr = Lookup[record, "priority", Missing[]]},
            If[StringQ[sm] && StringTrim[sm] =!= "" && NumericQ[pr] && TrueQ[pr >= 0],
              "Processed", "Pending"]],
         "DerivedSource" -> If[KeyExistsQ[record, "summary"], "MaildbLegacy", Missing["NotGenerated"]],
         "DerivedFieldPolicy" -> <|
            "CloudGeneratedBeforeSourceVault" ->
              (KeyExistsQ[record, "embedding"] || KeyExistsQ[record, "summary"])|>|>,
      "PayloadRefs" -> <|
         "Body" -> bodyRef, "EncryptedHeader" -> headerEnc,
         "RawMIME" -> Missing["NotStored"], "Attachments" -> {}|>,
      "Policy" -> <|
         "CloudSendAllowed" -> False, "RequiresLocalDecrypt" -> True,
         "ReleaseRequiresPlan" -> True, "DefaultPlaintextBodyAllowed" -> False,
         "MaildbPrivacyIsAuthoritative" -> False|>,
      "Provenance" -> <|
         "ImportedBy" -> "MaildbAdapter",
         "OriginalMaildbPrivacy" -> mdPrivacy,
         "BodyTruncatedByMaildb" -> (StringQ[body] && StringLength[body] >= 50000)|>
    |>;
    If[AssociationQ[bodyRepair],
      snapshot["MailMetadataPublic"] = Append[snapshot["MailMetadataPublic"], "BodyRepaired" -> bodyRepair["Name"]]];
    (* a body with the signature of a lost 8th bit: what was seen when it arrived (numbers only), restored or not *)
    If[AssociationQ[bodyDamage],
      snapshot["MailMetadataPublic"] = Append[snapshot["MailMetadataPublic"], "BodyDamage" -> bodyDamage]];
    snapshot];

SourceVaultMailSnapshotDecryptBody[snapshot_Association] :=
  Module[{rec},
    rec = Quiet@Check[snapshot["PayloadRefs", "Body"], Missing[]];
    If[! SourceVault`SourceVaultEncryptedRecordQ[rec],
      Return[<|"Status" -> "Error", "Reason" -> "NoEncryptedBody", "PlaintextReturned" -> False|>]];
    With[{d = SourceVault`SourceVaultDecryptRecord[rec]},
      If[Lookup[d, "Status", ""] === "Ok",
        <|"Status" -> "Ok", "Body" -> d["Plaintext"]["Body"], "PlaintextReturned" -> True|>,
        d]]];

(* ---- snapshot store + search + persistence ----
   \:6c38\:7d9a\:5316\:306f mbox x \:6708\:3067\:30b7\:30e3\:30fc\:30c9\:5206\:5272: <root>/<mbox>/<yyyymm>.svmail
   \:65b0\:7740\:30e1\:30fc\:30eb\:8ffd\:52a0\:306f\:305d\:306e\:6708\:306e\:30b7\:30e3\:30fc\:30c9(\:5c0f)\:3060\:3051\:66f8\:304d\:63db\:3048 -> Dropbox \:306f\:5909\:66f4\:5206\:306e\:307f\:540c\:671f\:3002
   \:5358\:4e00\:30d5\:30a1\:30a4\:30eb\:3060\:3068 1 \:901a\:8ffd\:52a0\:3067\:5168\:4f53(\:6570\:767eMB)\:518d\:540c\:671f\:306b\:306a\:308a\:7834\:7dbb\:3059\:308b\:3002 *)
If[! AssociationQ[$iSVMDStore], $iSVMDStore = <||>];          (* RecordId -> snapshot *)
If[! AssociationQ[$iSVMDShardMembers], $iSVMDShardMembers = <||>]; (* "mbox/yyyymm" -> {RecordId..} *)
If[! AssociationQ[$iSVMDDirtyShards], $iSVMDDirtyShards = <||>];   (* "mbox/yyyymm" -> True *)

(* ---- 2026-12-14: several writers of one month file ----
   The kernel of the front end, the separate processes of the mail jobs (ClaudeCode`ClaudeSubmitMailJob of the saved
   prompt "new mail", ClaudeGenerateMailSummaries, the async fetch of mail_new), the service and another PC (Dropbox)
   can all write the same <mbox>/<yyyymm>.svmail. A write is the whole month from the memory of the writer, so the
   writer that saved last used to drop what the other one had added (new mail, summaries).
   Now:
   - $iSVMDShardBase[sk] is the mark of the file this kernel last read or wrote (length, CRC32, Adler32).
   - $iSVMDDirtyRids[sk] are the records this kernel put since its last write of the month.
   - iSVMDWriteShard takes the lock of the file (a folder in the local temp folder, with the writer's mark in it),
     reads the file again, and when its mark is not the base, merges instead of overwriting: the records this kernel
     changed keep this kernel's version, every other record of the file keeps the file's version, and a record only
     one side has is kept. A record changed on both sides keeps this kernel's version.
   - SourceVaultMailLoadShard reads under the same lock (no half-written file) and keeps the mark.
   This agrees with iSVMDReloadLoadedShards: a month with unsaved changes is not read again; its next write merges what
   the other writer added. All-ASCII section (rule 30). *)
If[! AssociationQ[$iSVMDDirtyRids], $iSVMDDirtyRids = <||>];     (* "mbox/yyyymm" -> {RecordId..} put here, not written *)
If[! AssociationQ[$iSVMDShardBase], $iSVMDShardBase = <||>];     (* "mbox/yyyymm" -> mark of the file read / written *)
If[! NumericQ[$iSVMDShardLockWaitSeconds], $iSVMDShardLockWaitSeconds = 5];
If[! NumericQ[$iSVMDShardLockStaleSeconds], $iSVMDShardLockStaleSeconds = 120];
If[! ValueQ[$iSVMDLastShardMerge], $iSVMDLastShardMerge = None];  (* the last merge (counts only; tests and diagnosis) *)
If[! ValueQ[$iSVMDLastShardLockTimeout], $iSVMDLastShardLockTimeout = None];

iSVMDBytesKey[ba_ByteArray] := {Length[ba], Hash[ba, "CRC32"], Hash[ba, "Adler32"]};
iSVMDBytesKey[_] := {0, 0, 0};   (* EndOfFile: an empty file *)

(* {snapshots, mark} of a month file; {{}, None} when there is no file *)
iSVMDReadShardFileKeyed[path_String] :=
  Module[{ba, raw, lines, snaps},
    If[! FileExistsQ[path], Return[{{}, None}, Module]];
    ba = Quiet @ Check[ReadByteArray[path], $Failed];
    If[ba === $Failed, Return[{{}, $Failed}, Module]];
    If[Head[ba] =!= ByteArray, Return[{{}, iSVMDBytesKey[ba]}, Module]];
    raw = Quiet @ Check[ByteArrayToString[ba, "ASCII"], ""];
    lines = Select[StringSplit[raw, "\n"], StringTrim[#] =!= "" &];
    snaps = Quiet @ Check[BinaryDeserialize[BaseDecode[StringTrim[#]]], Nothing] & /@ lines;
    {Select[snaps, AssociationQ], iSVMDBytesKey[ba]}];

(* the lock of one month file: a folder in the temp folder of this machine (every kernel of the user sees it).
   CreateDirectory fails when the folder exists, so only one writer holds it. A lock older than
   $iSVMDShardLockStaleSeconds is left by a process that died and is removed. After $iSVMDShardLockWaitSeconds the
   caller goes on without the lock (the merge still keeps the records of both sides). *)
iSVMDShardLockDir[path_String] :=
  FileNameJoin[{$TemporaryDirectory, "svmail-locks",
    "s" <> StringTake[Hash[ToLowerCase[ExpandFileName[path]], "SHA256", "HexString"], 32]}];

iSVMDShardLockAcquire[path_String] :=
  Module[{dir = iSVMDShardLockDir[path], t0 = AbsoluteTime[], got = False, age},
    Quiet @ CreateDirectory[DirectoryName[dir], CreateIntermediateDirectories -> True];
    While[True,
      got = StringQ[Quiet @ Check[CreateDirectory[dir, CreateIntermediateDirectories -> False], $Failed]];
      If[got, Break[]];
      age = Quiet @ Check[AbsoluteTime[] - AbsoluteTime[FileDate[dir, "Modification"]], 0];
      If[NumericQ[age] && age > $iSVMDShardLockStaleSeconds,
        Quiet @ DeleteDirectory[dir, DeleteContents -> True]; Continue[]];
      If[AbsoluteTime[] - t0 > $iSVMDShardLockWaitSeconds, Break[]];
      Pause[0.05]];
    If[! got,
      $iSVMDLastShardLockTimeout = <|"Path" -> path, "At" -> AbsoluteTime[]|>;
      Return[None, Module]];
    (* the writer's mark: which process holds the file *)
    Quiet @ Check[
      Export[FileNameJoin[{dir, "owner.txt"}],
        "pid=" <> ToString[$ProcessID] <> " machine=" <> ToString[$MachineName] <>
        " at=" <> DateString["ISODateTime"] <> " path=" <> path, "Text"],
      Null];
    dir];
iSVMDShardLockAcquire[_] := None;

iSVMDShardLockRelease[dir_String] := (Quiet @ DeleteDirectory[dir, DeleteContents -> True]; Null);
iSVMDShardLockRelease[_] := Null;

(* the file was written by another writer since this kernel read it: take its records into memory (see above) and
   return the record ids of the month to write *)
iSVMDMergeShardRecords[shardKey_String, keep_List, fileSnaps_List] :=
  Module[{dirty = Lookup[$iSVMDDirtyRids, shardKey, {}], fileRids, fromFile, refreshed},
    fileRids = Select[Lookup[#, "RecordId", None] & /@ fileSnaps, StringQ];
    fromFile = Complement[fileRids, keep];
    refreshed = 0;
    Scan[
      Function[s, With[{rid = Lookup[s, "RecordId", None]},
        If[StringQ[rid] && ! MemberQ[dirty, rid],
          If[KeyExistsQ[$iSVMDStore, rid], refreshed++];
          AssociateTo[$iSVMDStore, rid -> s]]]],
      fileSnaps];
    $iSVMDShardMembers[shardKey] = DeleteDuplicates[Join[fileRids, keep]];
    (* the whole month is in memory now (also when it was not loaded and only new records were put) *)
    AssociateTo[$iSVMDLoadedShards, shardKey -> True];
    $iSVMDLastShardMerge =<|"Shard" -> shardKey, "FromFile" -> Length[fromFile],
      "Refreshed" -> refreshed,
      "KeptHere" -> Length[Intersection[dirty, fileRids]],
      "OnlyHere" -> Length[Complement[keep, fileRids]], "At" -> AbsoluteTime[]|>;
    $iSVMDShardMembers[shardKey]];

(* shard key = mbox + \:5e74\:6708 (mail Date \:306e UTC ISO \:304b\:3089)\:3002Date \:4e0d\:660e\:306f "unknown"\:3002 *)
iSVMDShardKey[snapshot_] :=
  Module[{mbox, d, ym},
    mbox = Quiet@Check[snapshot["MailSource", "MBox"], "unknown"];
    If[! StringQ[mbox], mbox = "unknown"];
    d = Quiet@Check[snapshot["MailMetadataPublic", "Date"], Missing[]];
    ym = If[StringQ[d] && StringLength[d] >= 7,
       StringTake[d, 4] <> StringTake[d, {6, 7}], "unknown"];
    mbox <> "/" <> ym];

(* IMAP \:306e\:751f\:30e1\:30c3\:30bb\:30fc\:30b8 (\:30ad\:30fc "date") \:304b\:3089\:3001\:305d\:308c\:304c\:683c\:7d0d\:3055\:308c\:308b shard key \:3092\:3001
   \:5b9f\:969b\:306e snapshot ([[iSVMDShardKey]]) \:3068\:540c\:4e00\:30ed\:30b8\:30c3\:30af\:3067\:7b97\:51fa\:3059\:308b\:3002
   fetch \:524d\:306b\:5bfe\:8c61\:6708\:30b7\:30e3\:30fc\:30c9\:3092\:5148\:8aad\:307f\:3059\:308b\:305f\:3081\:306b\:4f7f\:3046 (Date \:6b63\:898f\:5316\:306f iSVMDToUTC \:3067\:4e00\:81f4)\:3002 *)
iSVMDShardKeyForMsg[mbox_String, m_Association] :=
  iSVMDShardKey[<|
     "MailSource" -> <|"MBox" -> mbox|>,
     "MailMetadataPublic" -> <|
        "Date" -> iSVMDToUTC[Lookup[m, "date", Missing["Unknown"]]]|>|>];

Options[SourceVaultMailSnapshotPut] = {"Persist" -> True};
SourceVaultMailSnapshotPut[snapshot_Association, OptionsPattern[]] :=
  Module[{rid = Lookup[snapshot, "RecordId", Missing[]], sk},
    If[! StringQ[rid], Return[<|"Status" -> "Error", "Reason" -> "NoRecordId"|>]];
    sk = iSVMDShardKey[snapshot];
    AssociateTo[$iSVMDStore, rid -> snapshot];
    AssociateTo[$iSVMDShardMembers,
       sk -> DeleteDuplicates[Append[Lookup[$iSVMDShardMembers, sk, {}], rid]]];
    AssociateTo[$iSVMDDirtyShards, sk -> True];
    (* 2026-12-14: the records changed here; a merge with a file another writer rewrote keeps their version *)
    AssociateTo[$iSVMDDirtyRids, sk -> DeleteDuplicates[Append[Lookup[$iSVMDDirtyRids, sk, {}], rid]]];
    If[TrueQ[OptionValue["Persist"]], SourceVaultMailStoreSave[]];
    <|"Status" -> "Stored", "RecordId" -> rid, "Shard" -> sk|>];

SourceVaultMailSnapshotGet[recordId_String] := Lookup[$iSVMDStore, recordId, Missing["NotFound"]];
SourceVaultMailSnapshotList[] := Values[$iSVMDStore];

(* DateObject / \:65e5\:4ed8\:6587\:5b57\:5217 / {y,m,d} / Automatic \:3092 {\:5e74,\:6708,\:65e5} \:6574\:6570\:30ea\:30b9\:30c8\:306b\:6b63\:898f\:5316\:3059\:308b\:3002
   \:30d5\:30a3\:30eb\:30bf\:5883\:754c (\:30e6\:30fc\:30b6\:6307\:5b9a\:3002\:30ed\:30fc\:30ab\:30eb\:610f\:56f3) \:7528\:3002\:5931\:6557\:6642\:306f $Failed\:3001Automatic \:306f\:305d\:306e\:307e\:307e\:8fd4\:3059\:3002 *)
iSVMDDayListOf[Automatic] := Automatic;
iSVMDDayListOf[x_] := Quiet@Check[DateValue[x, {"Year", "Month", "Day"}], $Failed];

(* \:30e1\:30fc\:30eb\:4fdd\:5b58\:65e5\:6642 (UTC ISO8601 \:6587\:5b57\:5217) \:3092\:30ed\:30fc\:30ab\:30eb TZ ($TimeZone) \:306e {\:5e74,\:6708,\:65e5} \:306b\:5909\:63db\:3059\:308b\:3002
   \:4fdd\:5b58\:306f UTC \:3060\:304c\:8868\:793a\:30fb\:30e6\:30fc\:30b6\:306e\:30d5\:30a3\:30eb\:30bf\:306f\:30ed\:30fc\:30ab\:30eb\:306a\:306e\:3067\:3001\:65e9\:671d\:30e1\:30fc\:30eb\:304c UTC \:3067\:306f\:524d\:65e5\:6271\:3044\:306b
   \:306a\:3063\:3066\:53d6\:308a\:3053\:307c\:3055\:308c\:308b\:306e\:3092\:9632\:3050\:3002\:5931\:6557\:6642\:306f\:7d20\:306e DateValue \:306b\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af\:3002 *)
iSVMDMailDayCompute[d_] :=
  Module[{do, r},
    do = Quiet@Check[DateObject[d], $Failed];
    r = If[Head[do] === DateObject,
      Quiet@Check[
        DateValue[TimeZoneConvert[do, $TimeZone], {"Year", "Month", "Day"}], $Failed],
      $Failed];
    If[MatchQ[r, {_Integer, _Integer, _Integer}], r, iSVMDDayListOf[d]]];
(* 2026-11-25: the day of a date STRING is kept (per string and $TimeZone). A search with a date filter asks for the day of
   every row it reads -- 1.5 s for the 28,000 rows of the owner's store, each time. The same string in the same time
   zone gives the same day; only a day that was found is kept. Other forms (DateObject, lists) are computed as before. *)
If[! AssociationQ[$iSVMDMailDayMemo], $iSVMDMailDayMemo = <||>];
iSVMDMailDay[d_String] :=
  Module[{k = {d, $TimeZone}, v},
    v = Lookup[$iSVMDMailDayMemo, Key[k], Missing[]];
    If[ListQ[v], Return[v]];
    v = iSVMDMailDayCompute[d];
    If[MatchQ[v, {_Integer, _Integer, _Integer}],
      If[Length[$iSVMDMailDayMemo] > 300000, $iSVMDMailDayMemo = <||>];
      $iSVMDMailDayMemo[k] = v];
    v];
iSVMDMailDay[d_] := iSVMDMailDayCompute[d];

(* \:65e5\:4ed8\:30d5\:30a3\:30eb\:30bf\:3002fromDay/toDay \:306f iSVMDDayListOf \:3067\:6b63\:898f\:5316\:6e08\:307f\:306e {y,m,d} \:307e\:305f\:306f Automatic\:3002
   \:65e5\:5358\:4f4d\:306e\:5305\:542b\:6bd4\:8f03\:306a\:306e\:3067 DateFrom=DateTo=DateObject[{2026,1,10}] \:3067\:3082\:5f53\:65e5\:306e\:30e1\:30fc\:30eb\:304c\:4e00\:81f4\:3059\:308b\:3002
   \:65e7\:5b9f\:88c5\:306f DateObject \:3068 ISO \:6587\:5b57\:5217\:3092 OrderedQ \:3067\:76f4\:63a5\:6bd4\:8f03\:3057\:3001\:578b\:4e0d\:4e00\:81f4\:3067\:5e38\:306b\:7a7a\:306b\:306a\:3063\:3066\:3044\:305f
   (\:3055\:3089\:306b DateTo \:3092\:65e5\:4ed8\:306e\:307f\:6307\:5b9a\:3059\:308b\:3068\:5f53\:65e5\:306e\:6642\:523b\:4ed8\:304d\:30e1\:30fc\:30eb\:304c\:9664\:5916\:3055\:308c\:308b\:5305\:542b\:30d0\:30b0\:3082\:3042\:3063\:305f)\:3002 *)
iSVMDDateInRange[snap_, fromDay_, toDay_] :=
  Module[{d, dDay},
    If[fromDay === Automatic && toDay === Automatic, Return[True]];
    d = Quiet@Check[snap["MailMetadataPublic", "Date"], Missing[]];
    dDay = iSVMDMailDay[d];
    If[! MatchQ[dDay, {_Integer, _Integer, _Integer}], Return[False]];
    And[
      fromDay === Automatic || ! MatchQ[fromDay, {_Integer, _Integer, _Integer}] ||
        OrderedQ[{fromDay, dDay}],
      toDay === Automatic || ! MatchQ[toDay, {_Integer, _Integer, _Integer}] ||
        OrderedQ[{dDay, toDay}]]];

(* ---- \:6d3e\:751f\:30ab\:30c6\:30b4\:30ea\:8a9e\:5f59 (schema \:30ad\:30fc\:306f\:82f1\:8a9e\:56fa\:5b9a\:3001\:65e5\:672c\:8a9e\:306f\:8868\:793a\:30fb\:5165\:529b\:540c\:7fa9\:8a9e) ---- *)
$SourceVaultMailCategories = {"InfoProvision", "AttendanceRequest", "TaskRequest",
   "Confirmation", "Report", "Notice", "Other"};

(* \:5165\:529b (LLM \:51fa\:529b\:3084\:691c\:7d22\:30aa\:30d7\:30b7\:30e7\:30f3) \:3092\:30c8\:30fc\:30af\:30f3\:3078\:6b63\:898f\:5316\:3059\:308b\:3002\:65e5\:672c\:8a9e\:540c\:7fa9\:8a9e\:3082\:53d7\:3051\:308b\:3002
   \:672a\:77e5\:306e\:5024\:306f Missing["UnknownCategory"]\:3002 *)
$iSVMDCategorySynonyms = <|
   "\:60c5\:5831\:63d0\:4f9b" -> "InfoProvision", "\:60c5\:5831" -> "InfoProvision", "\:6848\:5185" -> "InfoProvision",
   "\:51fa\:5e2d\:4f9d\:983c" -> "AttendanceRequest", "\:4f1a\:8b70\:51fa\:5e2d\:4f9d\:983c" -> "AttendanceRequest",
   "\:51fa\:5e2d" -> "AttendanceRequest", "\:65e5\:7a0b\:8abf\:6574" -> "AttendanceRequest",
   "\:4f5c\:696d\:4f9d\:983c" -> "TaskRequest", "\:4ed5\:4e8b\:4f9d\:983c" -> "TaskRequest", "\:4ed5\:4e8b\:306e\:4f9d\:983c" -> "TaskRequest",
   "\:4f5c\:696d\:306e\:4f9d\:983c" -> "TaskRequest", "\:4f9d\:983c" -> "TaskRequest", "\:4f5c\:696d" -> "TaskRequest",
   "\:78ba\:8a8d" -> "Confirmation", "\:627f\:8a8d" -> "Confirmation", "\:78ba\:8a8d\:4f9d\:983c" -> "Confirmation",
   "\:5831\:544a" -> "Report", "\:901a\:77e5" -> "Notice", "\:4e00\:6589\:914d\:4fe1" -> "Notice", "\:5e83\:544a" -> "Notice",
   "\:5ba3\:4f1d" -> "Notice", "\:8ff7\:60d1\:30e1\:30fc\:30eb" -> "Notice", "\:30b9\:30d1\:30e0" -> "Notice",
   "\:30e1\:30eb\:30de\:30ac" -> "Notice", "\:30cb\:30e5\:30fc\:30b9\:30ec\:30bf\:30fc" -> "Notice", "\:304a\:77e5\:3089\:305b" -> "Notice",
   "\:62db\:5f85" -> "AttendanceRequest", "\:4f1a\:8b70" -> "AttendanceRequest",
   "\:305d\:306e\:4ed6" -> "Other"|>;

(* \:30ed\:30fc\:30ab\:30eb LLM \:306f\:6307\:793a\:3057\:305f\:30c8\:30fc\:30af\:30f3\:3092\:7121\:8996\:3057\:3066\:81ea\:524d\:306e\:82f1\:5358\:8a9e\:3092\:8fd4\:3059\:3053\:3068\:304c\:3042\:308b
   (\:5b9f\:6a5f: qwen3.8-27b \:306f "spam" / "notification" / "external (spam from unknown sender)")\:3002
   \:8a9e\:5f59\:5916\:3060\:304b\:3089\:3068\:6368\:3066\:308b\:3068\:5206\:985e\:6b04\:304c\:7a7a\:306b\:306a\:308b\:306e\:3067\:3001\:65e2\:77e5\:306e\:610f\:5473\:3078\:5bc4\:305b\:308b\:3002
   \:30ad\:30fc\:306f iSVMDCatKey \:6b63\:898f\:5316\:6e08\:307f (\:5c0f\:6587\:5b57\:30fb\:7a7a\:767d/\:30cf\:30a4\:30d5\:30f3/\:30a2\:30f3\:30c0\:30fc\:30b9\:30b3\:30a2/\:30c9\:30c3\:30c8\:9664\:53bb)\:3002 *)
$iSVMDCategoryEnglishSynonyms = <|
   "taskrequest" -> "TaskRequest", "task" -> "TaskRequest", "tasks" -> "TaskRequest",
   "request" -> "TaskRequest", "actionrequest" -> "TaskRequest",
   "actionrequired" -> "TaskRequest", "actionitem" -> "TaskRequest",
   "assignment" -> "TaskRequest", "todo" -> "TaskRequest", "submission" -> "TaskRequest",
   "review" -> "TaskRequest", "reviewrequest" -> "TaskRequest", "solicitation" -> "TaskRequest",
   "attendancerequest" -> "AttendanceRequest", "attendance" -> "AttendanceRequest",
   "invitation" -> "AttendanceRequest", "invite" -> "AttendanceRequest",
   "meeting" -> "AttendanceRequest", "event" -> "AttendanceRequest",
   "scheduling" -> "AttendanceRequest", "schedule" -> "AttendanceRequest",
   "rsvp" -> "AttendanceRequest",
   "confirmation" -> "Confirmation", "confirm" -> "Confirmation",
   "approval" -> "Confirmation", "approve" -> "Confirmation",
   "verification" -> "Confirmation", "inquiry" -> "Confirmation", "question" -> "Confirmation",
   "infoprovision" -> "InfoProvision", "information" -> "InfoProvision",
   "informational" -> "InfoProvision", "info" -> "InfoProvision", "fyi" -> "InfoProvision",
   "announcement" -> "InfoProvision", "guidance" -> "InfoProvision",
   "report" -> "Report", "reporting" -> "Report", "status" -> "Report",
   "statusreport" -> "Report", "result" -> "Report", "results" -> "Report",
   "minutes" -> "Report",
   "notice" -> "Notice", "notification" -> "Notice", "notifications" -> "Notice",
   "alert" -> "Notice", "automated" -> "Notice", "automatic" -> "Notice",
   "system" -> "Notice", "broadcast" -> "Notice", "bulk" -> "Notice",
   "newsletter" -> "Notice", "digest" -> "Notice", "advertisement" -> "Notice",
   "advertising" -> "Notice", "ad" -> "Notice", "ads" -> "Notice",
   "promotion" -> "Notice", "promotional" -> "Notice", "marketing" -> "Notice",
   "spam" -> "Notice", "phishing" -> "Notice", "junk" -> "Notice",
   "transactional" -> "Notice",
   "other" -> "Other"|>;

(* \:610f\:5473\:306e\:5f31\:3044\:8a9e\:3002\:5148\:306b\:5f37\:3044\:8a9e\:3092\:63a2\:3057\:3001\:898b\:3064\:304b\:3089\:306a\:304b\:3063\:305f\:3068\:304d\:3060\:3051 Other \:3078\:843d\:3068\:3059\:3002
   ("external (spam from ...)" \:306f "external" \:3067\:306f\:306a\:304f\:672c\:6587\:4e2d\:306e "spam" \:3092\:62fe\:3044\:305f\:3044) *)
$iSVMDCategoryWeakSynonyms = <|
   "external" -> "Other", "internal" -> "Other", "personal" -> "Other",
   "general" -> "Other", "misc" -> "Other", "miscellaneous" -> "Other",
   "unknown" -> "Other", "uncategorized" -> "Other", "unclassified" -> "Other",
   "none" -> "Other", "na" -> "Other"|>;

(* markdown \:5f37\:8abf\:30fb\:5f15\:7528\:7b26\:30fb\:7b87\:6761\:66f8\:304d\:8a18\:53f7\:30fb\:672b\:5c3e\:53e5\:8aad\:70b9\:3092\:843d\:3068\:3059 *)
iSVMDCatClean[s_String] :=
  Module[{t = StringTrim[s]},
    t = StringDelete[t, Characters["*_`\"'[]<>" <> "\:300c\:300d\:300e\:300f\:3010\:3011"]];
    StringTrim[t, RegularExpression["[\\s>\\-\:30fb\:3002.,\:3001:;!\:ff01]+"]]];

(* \:88dc\:8db3\:62ec\:5f27\:3068\:4f75\:8a18\:3092\:843d\:3068\:3057\:305f\:4e3b\:5019\:88dc ("InfoProvision(\:60c5\:5831\:63d0\:4f9b)" / "Notice / InfoProvision" \:5bfe\:7b56) *)
iSVMDCatPrimary[s_String] :=
  Module[{t},
    t = StringReplace[s, {RegularExpression["\\([^)]*\\)"] -> " ",
       RegularExpression["\:ff08[^\:ff09]*\:ff09"] -> " "}];
    t = With[{p = StringSplit[t, {"/", "|", ",", "\:3001", "\:ff0f"}]},
       If[p === {}, t, First[p]]];
    iSVMDCatClean[t]];

iSVMDCatKey[s_String] := ToLowerCase[StringDelete[s, RegularExpression["[\\s\\-_.]+"]]];

(* \:6b63\:898f\:5316\:6e08\:307f 1 \:8a9e\:3092\:30c8\:30fc\:30af\:30f3\:3078\:3002weak=True \:306e\:3068\:304d\:3060\:3051\:5f31\:3044\:8a9e\:3082\:898b\:308b\:3002 *)
iSVMDCatLookup[s_String, weak_] :=
  Module[{t = iSVMDCatClean[s], k, hit},
    If[t === "", Return[Missing["UnknownCategory"]]];
    k = iSVMDCatKey[t];
    hit = SelectFirst[$SourceVaultMailCategories, ToLowerCase[#] === k &, Missing[]];
    If[StringQ[hit], Return[hit]];
    hit = Lookup[$iSVMDCategorySynonyms, t, Missing[]];
    If[StringQ[hit], Return[hit]];
    hit = Lookup[$iSVMDCategoryEnglishSynonyms, k, Missing[]];
    If[StringQ[hit], Return[hit]];
    If[TrueQ[weak], Lookup[$iSVMDCategoryWeakSynonyms, k, Missing["UnknownCategory"]],
      Missing["UnknownCategory"]]];

iSVMDNormalizeCategory[s_String] :=
  Module[{hit, words, jp},
    (* 1. \:4e3b\:5019\:88dc (\:5148\:982d\:8a9e) \:3092\:30c8\:30fc\:30af\:30f3/\:65e5\:672c\:8a9e\:540c\:7fa9\:8a9e/\:82f1\:8a9e\:540c\:7fa9\:8a9e\:3067\:5f15\:304f *)
    hit = iSVMDCatLookup[iSVMDCatPrimary[s], False];
    If[StringQ[hit], Return[hit]];
    (* 2. \:6587\:5168\:4f53\:3092\:8d70\:67fb\:3057\:3066\:65e2\:77e5\:8a9e\:3092\:62fe\:3046 (\:82f1\:8a9e=\:5358\:8a9e\:5206\:5272\:3001\:65e5\:672c\:8a9e=\:9577\:3044\:9375\:512a\:5148\:306e\:90e8\:5206\:4e00\:81f4) *)
    words = Select[StringSplit[ToLowerCase[s], RegularExpression["[^a-z]+"]], # =!= "" &];
    hit = SelectFirst[
       DeleteMissing[Lookup[$iSVMDCategoryEnglishSynonyms, words, Missing[]]], StringQ, Missing[]];
    If[StringQ[hit], Return[hit]];
    jp = SelectFirst[SortBy[Keys[$iSVMDCategorySynonyms], -StringLength[#] &],
       StringContainsQ[s, #] &, Missing[]];
    If[StringQ[jp], Return[$iSVMDCategorySynonyms[jp]]];
    (* 3. \:6700\:5f8c\:306b\:5f31\:3044\:8a9e (external/personal \:7b49) \:3092 Other \:3068\:3057\:3066\:53d7\:3051\:308b *)
    hit = iSVMDCatLookup[iSVMDCatPrimary[s], True];
    If[StringQ[hit], hit, Missing["UnknownCategory"]]];
iSVMDNormalizeCategory[_] := Missing["UnknownCategory"];

(* \:3006\:5207\:6587\:5b57\:5217\:306e\:6b63\:898f\:5316: "2026-06-19" / "2026-06-19 17:00" / "2026\:5e746\:670819\:65e5 17\:6642" \:7b49\:3092
   ISO \:98a8 "YYYY-MM-DD" \:307e\:305f\:306f "YYYY-MM-DDTHH:MM:00" (\:30ed\:30fc\:30ab\:30eb\:6642\:523b\:610f\:56f3, TZ \:306a\:3057) \:306b\:3002
   \:306a\:3057/\:89e3\:91c8\:4e0d\:80fd\:306f Missing\:3002 *)
iSVMDNormalizeDeadline[s_String] :=
  Module[{t = StringTrim[s], m, y, mo, d, h, mi, pad},
    If[t === "" || StringMatchQ[t, "none" | "null" | "n/a" | "-", IgnoreCase -> True] ||
       StringContainsQ[t, "\:306a\:3057"] || StringContainsQ[t, "\:7121\:3057"],
      Return[Missing["None"]]];
    m = StringCases[t,
       RegularExpression["(\\d{4})[-/](\\d{1,2})[-/](\\d{1,2})(?:[T\\s]+(\\d{1,2}):(\\d{2}))?"] :>
         {"$1", "$2", "$3", "$4", "$5"}];
    If[m === {},
      m = StringCases[t,
         RegularExpression["(\\d{4})\:5e74\\s*(\\d{1,2})\:6708\\s*(\\d{1,2})\:65e5(?:\\s*(\\d{1,2})[:\:6642](\\d{1,2})?\:5206?)?"] :>
           {"$1", "$2", "$3", "$4", "$5"}]];
    If[m === {}, Return[Missing["Unparsed"]]];
    {y, mo, d, h, mi} = First[m];
    {y, mo, d} = Quiet@Check[ToExpression /@ {y, mo, d}, {0, 0, 0}];
    If[! (IntegerQ[y] && 2000 <= y <= 2199 && IntegerQ[mo] && 1 <= mo <= 12 &&
          IntegerQ[d] && 1 <= d <= 31),
      Return[Missing["Unparsed"]]];
    pad = StringPadLeft[ToString[#], 2, "0"] &;
    If[h === "",
      StringJoin[ToString[y], "-", pad[mo], "-", pad[d]],
      Module[{hh = Quiet@Check[ToExpression[h], -1],
          mm = If[mi === "", 0, Quiet@Check[ToExpression[mi], -1]]},
        If[! (IntegerQ[hh] && 0 <= hh <= 23 && IntegerQ[mm] && 0 <= mm <= 59),
          StringJoin[ToString[y], "-", pad[mo], "-", pad[d]],
          StringJoin[ToString[y], "-", pad[mo], "-", pad[d], "T", pad[hh], ":", pad[mm], ":00"]]]]];
iSVMDNormalizeDeadline[_] := Missing["None"];

(* ---- routine agenda \:3068\:306e\:4e8c\:91cd\:30c1\:30a7\:30c3\:30af\:56de\:907f (R9 \:9023\:643a) ------------------------
   SourceVaultRoutineAgendaData / SourceVaultRoutineAgendaView \:306e \:2709 \:30d0\:30f3\:30c9\:304c
   \:65e2\:306b\:62fe\:3063\:3066\:3044\:308b\:300c\:30aa\:30fc\:30ca\:30fc\:5b9b\:3066\:8981\:5bfe\:5fdc\:30e1\:30fc\:30eb\:300d(\:4f5c\:696d\:4f9d\:983c/\:51fa\:5e2d\:4f9d\:983c/\:78ba\:8a8d\:30fb\:3006\:5207\:3042\:308a)
   \:3092\:3001\:901a\:5e38\:306e\:30e1\:30fc\:30eb\:4e00\:89a7\:304b\:3089\:5dee\:3057\:5f15\:304f\:305f\:3081\:306e\:5171\:901a\:30d5\:30a3\:30eb\:30bf\:3002\:540c\:3058\:30e1\:30fc\:30eb\:3092
   \:30a2\:30b8\:30a7\:30f3\:30c0\:3068\:4e00\:89a7\:3067\:4e8c\:5ea6\:30c1\:30a7\:30c3\:30af\:3059\:308b\:624b\:9593\:3092\:7121\:304f\:3059\:3002
   "ExcludeAgenda" -> True \:3092 SearchMailSnapshots / MailSearchSummary /
   MailDataset / MailView / MailSearchIndex / MailSearchIndexView \:306b\:6e21\:3059\:3068\:6709\:52b9\:3002
   mailagenda \:3078\:306f\:5f31\:7d50\:5408 (rule 11): \:672a\:30ed\:30fc\:30c9\:30fb\:5931\:6557\:6642\:306f\:9664\:5916\:306a\:3057 (\:5168\:4ef6\:8fd4\:3059)\:3002
   \:9664\:5916\:306f Limit \:9069\:7528\:3088\:308a\:524d\:306b\:884c\:3046 (Limit \:67a0\:304c\:9664\:5916\:5206\:3067\:98df\:308f\:308c\:306a\:3044\:3088\:3046\:306b)\:3002 *)

If[! NumberQ[$SourceVaultMailAgendaExcludeCacheTTL],
  $SourceVaultMailAgendaExcludeCacheTTL = 60.];
If[! AssociationQ[$iSVMDAgendaExcludeCache], $iSVMDAgendaExcludeCache = <||>];

(* agenda item \:306e\:30ea\:30b9\:30c8 -> <|recordId -> True|>\:3002thread \:304c True \:306a\:3089\:4ee3\:8868\:3060\:3051\:3067\:306a\:304f
   \:30b9\:30ec\:30c3\:30c9\:69cb\:6210\:30e1\:30fc\:30eb (ThreadRecordIds) \:3082\:9664\:5916\:3059\:308b = \:540c\:3058\:7528\:4ef6\:306e Re: \:7fa4\:304c\:307e\:3068\:3081\:3066\:6d88\:3048\:308b *)
iSVMDAgendaIdsFromItems[items_List, thread_] :=
  Module[{ids},
    ids = Join @@ (Function[it,
       Join[{Lookup[it, "RecordId", Missing[]]},
         If[TrueQ[thread],
           Replace[Lookup[it, "ThreadRecordIds", {}], Except[_List] -> {}], {}]]] /@
       Select[items, AssociationQ]);
    ids = DeleteDuplicates[Select[ids, StringQ]];
    AssociationMap[True &, ids]];
iSVMDAgendaIdsFromItems[_, _] := <||>;

(* \:30e9\:30a4\:30d6\:306e\:30a2\:30b8\:30a7\:30f3\:30c0\:9805\:76ee (\:7d22\:5f15\:3060\:3051\:3092\:8aad\:3080\:8efd\:91cf\:30d1\:30b9)\:3002mailagenda \:4e0d\:5728\:306a\:3089 {} *)
iSVMDAgendaItemsLive[] :=
  If[Length[DownValues[SourceVault`SourceVaultMailAgendaItems]] === 0, {},
    With[{r = Quiet@Check[SourceVault`SourceVaultMailAgendaItems[], <||>]},
      Which[
        AssociationQ[r] && ListQ[Lookup[r, "Items", Null]], r["Items"],
        ListQ[r], r,
        True, {}]]];

(* "AgendaItems" \:30aa\:30d7\:30b7\:30e7\:30f3\:306e\:5024 -> item \:30ea\:30b9\:30c8\:3002Automatic \:306f\:30e9\:30a4\:30d6\:8a08\:7b97 (TTL \:30ad\:30e3\:30c3\:30b7\:30e5)\:3002
   SourceVaultMailAgendaItems[] \:306e\:623b\:308a\:5024 (<|"Items"->..|>) \:3084
   SourceVaultRoutineAgendaData[] \:306e\:623b\:308a\:5024 (<|"Mail"->..|>) \:3092\:305d\:306e\:307e\:307e\:6e21\:3057\:3066\:3082\:3088\:3044
   (\:30a2\:30b8\:30a7\:30f3\:30c0\:8868\:793a\:76f4\:5f8c\:306e\:4e00\:89a7\:306a\:3089\:518d\:8a08\:7b97\:306a\:3057\:3067\:540c\:3058\:96c6\:5408\:3092\:5dee\:3057\:5f15\:3051\:308b)\:3002 *)
iSVMDAgendaItemsOf[Automatic] :=
  Module[{c = $iSVMDAgendaExcludeCache, ttl, now, items},
    ttl = If[NumberQ[$SourceVaultMailAgendaExcludeCacheTTL],
       N[$SourceVaultMailAgendaExcludeCacheTTL], 0.];
    now = N[AbsoluteTime[]];
    If[AssociationQ[c] && ListQ[Lookup[c, "Items", Null]] &&
        NumberQ[Lookup[c, "At", Null]] && now - c["At"] <= ttl,
      Return[c["Items"]]];
    items = iSVMDAgendaItemsLive[];
    $iSVMDAgendaExcludeCache = <|"At" -> now, "Items" -> items|>;
    items];
iSVMDAgendaItemsOf[items_List] := items;
iSVMDAgendaItemsOf[a_Association] :=
  iSVMDAgendaItemsOf[With[{v = Lookup[a, "Items", Lookup[a, "Mail", {}]]},
     If[ListQ[v], v, {}]]];
iSVMDAgendaItemsOf[_] := {};

(* "ExcludeAgenda" \:306e\:5024 -> \:9664\:5916 RecordId \:96c6\:5408 (None = \:9664\:5916\:3057\:306a\:3044)\:3002
     False | None | Automatic : \:9664\:5916\:306a\:3057 (\:65e2\:5b9a\:30fb\:5f93\:6765\:52d5\:4f5c)
     True                     : \:30a2\:30b8\:30a7\:30f3\:30c0\:9805\:76ee\:3068\:305d\:306e\:30b9\:30ec\:30c3\:30c9\:5168\:4f53\:3092\:9664\:5916
     "Item"                   : \:4ee3\:8868\:30e1\:30fc\:30eb\:3060\:3051\:3092\:9664\:5916 (\:30b9\:30ec\:30c3\:30c9\:306e\:4ed6\:306e\:4fbf\:306f\:6b8b\:3059)
     {rid, ...}               : \:660e\:793a\:6307\:5b9a (\:30c6\:30b9\:30c8\:6ce8\:5165\:30fb\:4efb\:610f\:306e\:9664\:5916) *)
iSVMDAgendaExcludeSet[spec_, agendaItems_] :=
  Which[
    spec === False || spec === None || spec === Automatic, None,
    MatchQ[spec, {___String}],
      If[spec === {}, None, AssociationMap[True &, DeleteDuplicates[spec]]],
    True,
      With[{ids = iSVMDAgendaIdsFromItems[iSVMDAgendaItemsOf[agendaItems],
          ! MatchQ[spec, "Item" | "Items" | "Representative"]]},
        If[ids === <||>, None, ids]]];

iSVMDNotExcludedQ[None, _] := True;
iSVMDNotExcludedQ[excl_Association, rid_] := ! KeyExistsQ[excl, rid];

(* ══════════ "Resolved" — 対応済みメールを含める/除く ══════════
   「対応済み」の判定は **RecordId 単位** で、次のいずれかが立っていること:
     (a) agenda.json の解決記録 (SourceVaultMailAgendaResolve が書く
         State: "Dismissed" / "NotebookCreated")。SourceVault_mailagenda.wl
         未ロードなら (a) は空 (rule 11 の弱結合)。
         ※ 同じファイルには direction probe のキャッシュ ("Probe" だけの
           エントリ) も同居するので、**State を持つものだけ**を数える。
     (b) interaction.json の返信記録 (RepliedCount > 0 / RepliedAt)。
         返信送信時に iSVMDRecordReplied が書く。
   ExcludeAgenda との関係: ExcludeAgenda は「**未対応の**要対応メール」を除く
   (SourceVaultMailAgendaItems が未対応しか返さないため)。Resolved は対応済み
   そのものを対象にするので両者は補完関係で、併用もできる。
   判定集合はクエリ 1 回につき 1 度だけ読む (行ごとではない) のでキャッシュ
   しない = 対応済みにした直後の再評価で即反映される。 *)

(* rid -> <|State, At, ...|>。State を持つ (= 実際に解決された) ものだけ。
   一覧の「対応」列 (iSVUIResolvedCell) もこの表を 1 回だけ読んで使う。 *)
iSVMDAgendaResolutionMap[] :=
  Module[{res},
    res = If[Length[DownValues[SourceVault`SourceVaultMailAgendaResolutions]] === 0, <||>,
      Quiet@Check[SourceVault`SourceVaultMailAgendaResolutions[], <||>]];
    If[! AssociationQ[res], Return[<||>]];
    KeyTake[res,
      Select[Keys[res],
        StringQ[#] && AssociationQ[res[#]] &&
          MemberQ[{"Dismissed", "NotebookCreated", "TodoCreated"},
            Lookup[res[#], "State", Missing[]]] &]]];

iSVMDAgendaResolvedIds[] := AssociationMap[True &, Keys[iSVMDAgendaResolutionMap[]]];

iSVMDInteractionRepliedQ[e_] :=
  AssociationQ[e] &&
    Or[
      With[{c = Lookup[e, "RepliedCount", 0]}, IntegerQ[c] && c > 0],
      With[{a = Lookup[e, "RepliedAt", ""]}, StringQ[a] && StringTrim[a] =!= ""]];

iSVMDRepliedIds[] :=
  (iSVMDInteractionLoad[];   (* 他セッション/別 PC の返信も拾うためディスクから *)
   If[! AssociationQ[$iSVMDInteraction], <||>,
     AssociationMap[True &,
       Select[Keys[$iSVMDInteraction],
         StringQ[#] && iSVMDInteractionRepliedQ[$iSVMDInteraction[#]] &]]]);

iSVMDResolvedIds[] := Join[iSVMDAgendaResolvedIds[], iSVMDRepliedIds[]];

(* "Resolved" の値 -> フィルタ (None = 絞らない)
     All | Automatic : 対応済みも未対応も出す (既定・従来動作)
     False           : 対応済みを **除く** (未対応だけ)
     True            : 対応済み **だけ** *)
iSVMDResolvedFilter[spec_] :=
  Which[
    TrueQ[spec], <|"Keep" -> True, "Ids" -> iSVMDResolvedIds[]|>,
    spec === False, <|"Keep" -> False, "Ids" -> iSVMDResolvedIds[]|>,
    True, None];

iSVMDResolvedPassQ[None, _] := True;
iSVMDResolvedPassQ[f_Association, rid_] :=
  TrueQ[f["Keep"]] === KeyExistsQ[f["Ids"], rid];

(* "Work" -- filter by the work state of the mail's work item (document 15, SourceVault_series.wl; weak binding:
   without that module nothing is filtered).
     All | Automatic : no filter (default)
     "Open"          : not finished yet (proposed, re-proposed, in progress, pending, unclassified)
     "Untracked"     : not yet taken up by any workflow (proposed, re-proposed, unclassified)
     "Closed", a state name ("Done", "Rejected", "NoAction", ...) or a list of these
   "Resolved" looks at one mail (replied / dismissed / notebook / todo); "Work" looks at the whole matter (the thread
   episode, the owner's decisions, the linked notebook or todo, mails that arrived later).
   A mail whose state cannot be determined always passes: the filter never hides a mail silently. *)
iSVMDWorkLayerQ[] := Length[DownValues[SourceVault`SourceVaultMailWorkStateMap]] > 0;
iSVMDWorkFilter[spec_, dateFrom_] :=
  If[spec === All || spec === Automatic || ! iSVMDWorkLayerQ[], None,
    With[{df = iSVMDDayListOf[dateFrom]},
      <|"States" -> Quiet@Check[SourceVault`SourceVaultMailWorkStatesFor[spec], {}],
        "Map" -> Quiet@Check[SourceVault`SourceVaultMailWorkStateMap[All,
          "Window" -> If[MatchQ[df, {_Integer, _Integer, _Integer}],
            Ceiling[(AbsoluteTime[] - AbsoluteTime[df])/86400.] + 2, Automatic]], <||>]|>]];
iSVMDWorkPassQ[None, _] := True;
iSVMDWorkPassQ[f_Association, rid_] :=
  With[{e = Lookup[f["Map"], rid, Missing[]]},
    ! AssociationQ[e] || MemberQ[f["States"], Lookup[e, "State", ""]]];

Options[SourceVaultSearchMailSnapshots] = {
  "FromContact" -> Automatic, "From" -> Automatic, "To" -> Automatic, "MBox" -> Automatic,
  "DateFrom" -> Automatic, "DateTo" -> Automatic, "HasAttachment" -> Automatic,
  "Category" -> Automatic, "HasDeadline" -> Automatic,
  "DeadlineFrom" -> Automatic, "DeadlineTo" -> Automatic,
  "MinPriority" -> Automatic, "MaxPriority" -> Automatic,
  "MinPrivacy" -> Automatic, "MaxPrivacy" -> Automatic,
  "ExcludeAgenda" -> False, "AgendaItems" -> Automatic, "Resolved" -> All, "Work" -> All,
  "SortBy" -> Automatic, "SortOrder" -> "Desc", "Newest" -> True, "Limit" -> Automatic};

iSVMDSnapDate[s_] := Lookup[s["MailMetadataPublic"], "Date", ""];
iSVMDNum[x_, default_] := If[NumericQ[x], x, default];
iSVMDPriority[s_] := iSVMDNum[Lookup[s["Derived"], "Priority", Missing[]], -Infinity];
iSVMDPrivacy[s_] := iSVMDNum[Lookup[s["Derived"], "PrivacyLevel", Missing[]], 0];
iSVMDCategoryOf[s_] := With[{c = Lookup[Lookup[s, "Derived", <||>], "Category", Missing[]]},
   If[StringQ[c], c, Missing["NoCategory"]]];
iSVMDDeadlineOf[s_] := With[{dl = Lookup[Lookup[s, "Derived", <||>], "Deadline", Missing[]]},
   If[StringQ[dl], dl, Missing["NoDeadline"]]];

(* \:3006\:5207\:306e\:65e5\:4ed8\:7bc4\:56f2 (\:65e5\:5358\:4f4d\:5305\:542b)\:3002\:3006\:5207\:306f\:30ed\:30fc\:30ab\:30eb\:6642\:523b\:610f\:56f3\:306e\:7d20\:306e ISO \:6587\:5b57\:5217\:306a\:306e\:3067
   \:30e1\:30fc\:30eb Date \:3068\:9055\:3044 TZ \:5909\:63db\:3057\:306a\:3044\:3002\:3006\:5207\:306a\:3057\:306f\:7bc4\:56f2\:6307\:5b9a\:6642\:306b\:4e0d\:4e00\:81f4\:3002 *)
iSVMDDeadlineInRange[s_, Automatic, Automatic] := True;
iSVMDDeadlineInRange[s_, fromDay_, toDay_] :=
  Module[{dl = iSVMDDeadlineOf[s], dDay},
    If[! StringQ[dl], Return[False]];
    dDay = iSVMDDayListOf[dl];
    If[! MatchQ[dDay, {_Integer, _Integer, _Integer}], Return[False]];
    And[
      fromDay === Automatic || ! MatchQ[fromDay, {_Integer, _Integer, _Integer}] ||
        OrderedQ[{fromDay, dDay}],
      toDay === Automatic || ! MatchQ[toDay, {_Integer, _Integer, _Integer}] ||
        OrderedQ[{dDay, toDay}]]];

iSVMDSortKey[by_][s_] := Switch[by,
  "Priority", iSVMDPriority[s], "PrivacyLevel" | "Privacy", iSVMDPrivacy[s],
  (* \:3006\:5207\:306a\:3057\:306f\:6607\:9806\:3067\:672b\:5c3e\:306b\:6765\:308b\:3088\:3046\:756a\:5175\:5024 *)
  "Deadline", With[{dl = iSVMDDeadlineOf[s]}, If[StringQ[dl], dl, "9999-12-31T23:59:59"]],
  _, iSVMDSnapDate[s]];

SourceVaultSearchMailSnapshots[query_String : "", OptionsPattern[]] :=
  Module[{q, fc, fr, toQ, mb, df, dt, ha, cat, hd, ddf, ddt, hits, lim,
      minP, maxP, minPr, maxPr, by, ord, excl, resv, wrk},
    excl = iSVMDAgendaExcludeSet[OptionValue["ExcludeAgenda"], OptionValue["AgendaItems"]];
    resv = iSVMDResolvedFilter[OptionValue["Resolved"]];
    wrk = iSVMDWorkFilter[OptionValue["Work"], OptionValue["DateFrom"]];
    q = StringTrim[query]; fc = OptionValue["FromContact"]; fr = OptionValue["From"];
    toQ = OptionValue["To"]; mb = OptionValue["MBox"];
    df = iSVMDDayListOf[OptionValue["DateFrom"]]; dt = iSVMDDayListOf[OptionValue["DateTo"]];
    ha = OptionValue["HasAttachment"];
    (* Category \:306f\:65e5\:672c\:8a9e\:540d\:3067\:3082\:53d7\:3051\:3001\:4fdd\:5b58\:30c8\:30fc\:30af\:30f3\:3078\:6b63\:898f\:5316\:3057\:3066\:304b\:3089\:6bd4\:8f03 *)
    cat = With[{c = OptionValue["Category"]},
       If[c === Automatic || c === All, Automatic,
         With[{n = iSVMDNormalizeCategory[ToString[c]]}, If[StringQ[n], n, ToString[c]]]]];
    hd = OptionValue["HasDeadline"];
    ddf = iSVMDDayListOf[OptionValue["DeadlineFrom"]];
    ddt = iSVMDDayListOf[OptionValue["DeadlineTo"]];
    minP = OptionValue["MinPriority"]; maxP = OptionValue["MaxPriority"];
    minPr = OptionValue["MinPrivacy"]; maxPr = OptionValue["MaxPrivacy"];
    hits = Select[Values[$iSVMDStore], Function[s,
       And[
         iSVMDNotExcludedQ[excl, Lookup[s, "RecordId", Missing[]]],
         iSVMDResolvedPassQ[resv, Lookup[s, "RecordId", Missing[]]],
         iSVMDWorkPassQ[wrk, Lookup[s, "RecordId", Missing[]]],
         q === "" ||
           AnyTrue[{Lookup[s["MailMetadataPublic"], "Subject", ""],
                    Lookup[s["Derived"], "Summary", ""]},
             StringQ[#] && StringContainsQ[#, q, IgnoreCase -> True] &],
         fr === Automatic || (StringQ[Lookup[s["MailMetadataPublic"], "From", ""]] &&
            StringContainsQ[s["MailMetadataPublic"]["From"], fr, IgnoreCase -> True]),
         (* \:5b9b\:5148\:30d5\:30a3\:30eb\:30bf: To \:30d8\:30c3\:30c0\:90e8\:5206\:4e00\:81f4 (\:30aa\:30fc\:30ca\:30fc\:4ee5\:5916\:306e\:7279\:5b9a\:500b\:4eba\:5b9b\:306e\:4f9d\:983c\:3092\:9078\:3079\:308b\:3088\:3046\:306b) *)
         toQ === Automatic || (StringQ[Lookup[s["MailMetadataPublic"], "To", ""]] &&
            StringContainsQ[s["MailMetadataPublic"]["To"], toQ, IgnoreCase -> True]),
         fc === Automatic || Lookup[s["AddressBookRefs"], "FromContact", Null] === fc,
         mb === Automatic || Lookup[s["MailSource"], "MBox", Null] === mb,
         ha === Automatic || TrueQ[Lookup[s["MailMetadataPublic"], "AttachmentCount", 0] > 0] === TrueQ[ha],
         cat === Automatic || iSVMDCategoryOf[s] === cat,
         hd === Automatic || StringQ[iSVMDDeadlineOf[s]] === TrueQ[hd],
         iSVMDDeadlineInRange[s, ddf, ddt],
         minP === Automatic || iSVMDPriority[s] >= minP, maxP === Automatic || iSVMDPriority[s] <= maxP,
         minPr === Automatic || iSVMDPrivacy[s] >= minPr, maxPr === Automatic || iSVMDPrivacy[s] <= maxPr,
         iSVMDDateInRange[s, df, dt]]]];
    by = OptionValue["SortBy"] /. Automatic -> If[TrueQ[OptionValue["Newest"]], "Date", None];
    If[by =!= None,
      ord = OptionValue["SortOrder"];
      hits = SortBy[hits, iSVMDSortKey[by]];
      If[ord === "Desc" || ord === Descending, hits = Reverse[hits]]];
    lim = OptionValue["Limit"];
    If[IntegerQ[lim] && lim >= 0, hits = Take[hits, UpTo[lim]]];
    (* Core exit: snapshot をそのまま返すので最大 PrivacyLevel を透かしへ *)
    iSVMDNotePrivacyOf[hits];
    hits];

(* \:4e00\:89a7\:884c (\:4f4e\:6f0f\:6d29)\:3002From \:306f AddressBook \:89e3\:6c7a\:6642\:306f\:8868\:793a\:540d *)
iSVMDFromDisplay[s_] :=
  Module[{fc, c, raw},
    fc = Lookup[s["AddressBookRefs"], "FromContact", Missing[]];
    If[StringQ[fc],
      c = Quiet@Check[SourceVault`SourceVaultAddressBookGetContact[fc], Missing[]];
      If[AssociationQ[c] && StringQ[Lookup[c, "DisplayName", Null]], Return[c["DisplayName"]]]];
    raw = Lookup[s["MailMetadataPublic"], "From", Missing[]];
    If[StringQ[raw], raw, Missing["Unknown"]]];

SourceVaultMailSummaryRow[s_Association] :=
  <|"Date" -> Lookup[s["MailMetadataPublic"], "Date", Missing[]],
    "From" -> iSVMDFromDisplay[s],
    "Subject" -> Lookup[s["MailMetadataPublic"], "Subject", Missing["Encrypted"]],
    "Category" -> iSVMDCategoryOf[s],
    "Deadline" -> iSVMDDeadlineOf[s],
    "Priority" -> Lookup[s["Derived"], "Priority", Missing["NotGenerated"]],
    "PrivacyLevel" -> Lookup[s["Derived"], "PrivacyLevel", Missing[]],
    "MaildbPrivacy" -> Lookup[s["Provenance"], "OriginalMaildbPrivacy", Missing[]],
    "Attach" -> Lookup[s["MailMetadataPublic"], "AttachmentCount", 0],
    "MBox" -> Lookup[s["MailSource"], "MBox", Missing[]],
    "RecordId" -> Lookup[s, "RecordId", Missing[]],
    "BodyEncrypted" ->
      SourceVault`SourceVaultEncryptedRecordQ[Lookup[s["PayloadRefs"], "Body", <||>]]|>;

(* View \:7d50\:679c\:304c\:6a5f\:5bc6\:6271\:3044\:304b: PL >= 0.5 \:306e\:30e1\:30fc\:30eb\:3092 1 \:901a\:3067\:3082\:542b\:3081\:3070\:6a5f\:5bc6
   (\:30d5\:30a7\:30a4\:30eb\:30bb\:30fc\:30d5: PL \:6b20\:843d\:306f 1.0 \:6271\:3044)\:3002\:5168\:4ef6 PL < 0.5 \:306a\:3089\:5e73\:6587\:6271\:3044\:3002 *)
iSVMDConfidentialQ[snaps_List] :=
  snaps =!= {} && TrueQ[Max[iSVMailProbePL /@ snaps] >= 0.5];

(* \:8868\:793a\:6642\:306e\:5373\:6642\:6a5f\:5bc6\:30de\:30fc\:30af (ClaudeCode \:4e0d\:5728\:6642\:306e\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af):
   View \:8a55\:4fa1\:306e\:51fa\:529b\:30bb\:30eb\:306f\:8a55\:4fa1\:4e2d\:306f\:307e\:3060\:5b58\:5728\:3057\:306a\:3044\:305f\:3081\:3001\:30ef\:30f3\:30b7\:30e7\:30c3\:30c8\:306e
   \:30b9\:30b1\:30b8\:30e5\:30fc\:30eb\:30bf\:30b9\:30af (kernel idle \:5f8c\:306b\:5b9f\:884c) \:3067\:8a55\:4fa1\:5b8c\:4e86\:76f4\:5f8c\:306b
   SourceVaultMarkConfidentialViewCells \:3092\:8d70\:3089\:305b\:308b (FE \:304c\:3042\:308b\:6642\:306e\:307f)\:3002
   ClaudeEval \:76f4\:524d\:306e NBMakeContextPacket \:30d5\:30c3\:30af\:306f\:6700\:7d42\:9632\:885b\:7dda\:3068\:3057\:3066\:6b8b\:308b\:3002 *)
(* 2026-12-16: \:88cf\:306e\:30bf\:30b9\:30af\:304c\:3001\:5272\:308a\:8fbc\:3093\:3060\:8a55\:4fa1\:306e FE \:3078\:306e\:66f8\:304d\:8fbc\:307f\:306e\:9014\:4e2d (\:5916\:5074\:304c CallFrontEnd) \:306b FE \:3092\:547c\:3076\:3068\:3001FE \:3068\:30ab\:30fc\:30cd\:30eb\:304c
   \:5f85\:3061\:5408\:3063\:3066\:6b62\:307e\:308b (claudecode.wl \:306e iClaudeFETalkingQ \:306e\:6ce8)\:3002\:9014\:4e2d\:306a\:3089 0.5 \:79d2\:5f8c\:306b\:3084\:308a\:76f4\:3059\:3002\:5370\:4ed8\:3051\:306a\:306e\:3067\:8ae6\:3081\:306a\:3044 *)
SetAttributes[iSVMDWhenFEFree, HoldFirst];
iSVMDWhenFEFree[body_] := If[IntersectingQ[Stack[], {MathLink`CallFrontEnd, MathLink`CallFrontEndHeld}],
  SessionSubmit[ScheduledTask[iSVMDWhenFEFree[body], {0.5}]]; Null,
  body];

iSVMDScheduleConfidentialMark[snaps_List] :=
  Quiet@Check[
    If[TrueQ[$Notebooks] && iSVMDConfidentialQ[snaps],
      With[{nb = EvaluationNotebook[]},
        If[Head[nb] === NotebookObject,
          SessionSubmit[ScheduledTask[
            iSVMDWhenFEFree[Quiet@Check[SourceVault`SourceVaultMarkConfidentialViewCells[nb], Null]],
            {1.0}]]]]];
    Null,
    Null];

(* View \:5024\:306e\:6a5f\:5bc6\:5316 (\:30e6\:30fc\:30b6\:30fc\:65b9\:91dd: View \:306f\:6a5f\:5bc6\:5024\:3092\:8fd4\:3059\:95a2\:6570\:3068\:3057\:3066\:632f\:308b\:821e\:3046)\:3002
   PL >= 0.5 \:306e\:30e1\:30fc\:30eb\:3092\:542b\:3080\:7d50\:679c\:306f ClaudeCode`Confidential \:3092\:901a\:3057\:3066\:8fd4\:3059:
   \:5165\:529b\:30bb\:30eb\:306e\:6a5f\:5bc6\:30de\:30fc\:30af + \:51fa\:529b\:30bb\:30eb\:306e\:9045\:5ef6\:30de\:30fc\:30af + \:4ee3\:5165\:5148\:5909\:6570 (mails \:7b49) \:306e
   \:79d8\:5bc6\:5909\:6570\:767b\:9332 + CellEpilog \:88c5\:7740\:307e\:3067\:3084\:3063\:3066\:304f\:308c\:308b\:306e\:3067\:3001mails[[1]][[1]] \:306e
   \:3088\:3046\:306a\:6d3e\:751f\:5024\:306e\:30bb\:30eb\:3082\:8a55\:4fa1\:6642\:306b\:4f9d\:5b58\:79d8\:5bc6\:3068\:3057\:3066\:81ea\:52d5\:30de\:30fc\:30af\:3055\:308c\:308b\:3002
   ClaudeCode \:672a\:30ed\:30fc\:30c9\:6642\:306f\:30bb\:30eb\:30de\:30fc\:30af\:306e\:307f\:306e\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af\:3002
   (\:5c06\:6765\:7684\:306b\:306f\:5024\:81ea\:4f53\:304c Confidential \:30d7\:30ed\:30d1\:30c6\:30a3\:3092\:904b\:3076\:591a\:5024\:5316\:304c\:7b4b\:3060\:304c\:5f53\:5ea7\:306f\:3053\:308c) *)
(* ---- privacy 正準層 (SourceVault_privacy.wl) への結線 --------------------
   2026-07-21: 「その他のメール」のような別名から View を呼ぶと出力セルが機密
   マークされない事象の恒久対策。旧経路は入力セルのテキスト正規表現に依存して
   いたため、別名・変数・Map・ClaudeEval を挟むと必ず落ちた。
   privacy 層は「評価スコープの透かし」でテキストに依存せず伝達する。
   maildb 単体ロード (テスト) でも動くよう全て弱結合 (rule 11)。 *)

iSVMDPrivacyLayerQ[] :=
  Length[DownValues[SourceVault`SourceVaultPrivateView]] > 0;

(* Core 系 (生データを返す関数) の exit: 値は変えず透かしだけ立てる *)
iSVMDNotePrivacyOf[data_] :=
  If[Length[DownValues[SourceVault`SourceVaultNotePrivacyOf]] > 0,
    Quiet@Check[SourceVault`SourceVaultNotePrivacyOf[data], Null]];

(* View 系の exit。旧 ClaudeCode`Confidential 経路 (代入先変数の秘密登録・
   CellEpilog 装着) は副作用に価値があるので残し、その上に privacy 層を重ねる。
   どちらも無い環境でのみ旧フォールバック (テキスト走査) に落とす。 *)
(* 共通部: 旧 ClaudeCode`Confidential 経路 (代入先変数の秘密登録・CellEpilog 装着)
   + 透かし。返り値の「形」は変えない。 *)
iSVMDApplyPrivacyCore[result_, pl_?NumericQ] :=
  Module[{haveConf = Length[DownValues[ClaudeCode`Confidential]] > 0, r},
    (* result はパターン変数なので実値が字句的に入る (HoldFirst の Confidential に
       ローカル変数名を渡さないこと) *)
    r = If[haveConf, ClaudeCode`Confidential[result], result];
    If[Length[DownValues[SourceVault`SourceVaultNotePrivacy]] > 0,
      Quiet@Check[SourceVault`SourceVaultNotePrivacy[pl], Null],
      If[! haveConf, iSVMDScheduleLegacyMark[]]];
    r];

(* View 系のみ: 上に加えて SourceVaultPrivate ラッパ (赤枠 + PL バッジ) を付ける。
   罠: これを Core (行リストを返す MailSearchSummary 等) に適用してはいけない。
   Dataset[SourceVaultMailSearchSummary[...]] のような下流が壊れる。 *)
iSVMDApplyPrivacyView[result_, pl_?NumericQ] :=
  With[{r = iSVMDApplyPrivacyCore[result, pl]},
    If[iSVMDPrivacyLayerQ[],
      Quiet@Check[SourceVault`SourceVaultPrivateView[r, pl], r], r]];

(* privacy 層も claudecode も無い環境向けの最終フォールバック (テキスト走査) *)
iSVMDScheduleLegacyMark[] :=
  Quiet@Check[
    If[TrueQ[$Notebooks],
      With[{nb = EvaluationNotebook[]},
        If[Head[nb] === NotebookObject,
          SessionSubmit[ScheduledTask[
            iSVMDWhenFEFree[Quiet@Check[SourceVault`SourceVaultMarkConfidentialViewCells[nb], Null]],
            {1.0}]]]]];
    Null, Null];

(* Core 版: 行リスト等の生データを返す関数用 (MailSearchSummary / MailDataset 経由)。 *)
iSVMDWrapConfidential[result_, snaps_List] :=
  If[! iSVMDConfidentialQ[snaps], result,
    iSVMDApplyPrivacyCore[result, Max[iSVMailProbePL /@ snaps]]];

(* View 版: Pane[Dataset[..]] 等の表示オブジェクトを返す関数用 (MailView)。 *)
iSVMDWrapConfidentialView[result_, snaps_List] :=
  If[! iSVMDConfidentialQ[snaps], result,
    iSVMDApplyPrivacyView[result, Max[iSVMailProbePL /@ snaps]]];

Options[SourceVaultMailSearchSummary] = Options[SourceVaultSearchMailSnapshots];
SourceVaultMailSearchSummary[query_String : "", opts : OptionsPattern[]] :=
  With[{snaps = SourceVaultSearchMailSnapshots[query, opts]},
    iSVMDWrapConfidential[SourceVaultMailSummaryRow /@ snaps, snaps]];

Options[SourceVaultMailDataset] = Options[SourceVaultSearchMailSnapshots];
SourceVaultMailDataset[query_String : "", opts : OptionsPattern[]] :=
  Dataset[SourceVaultMailSearchSummary[query, opts]];

(* byte-exact \:6c38\:7d9a\:5316: snapshot \:306f\:6697\:53f7 body record \:3092\:542b\:3080\:306e\:3067\:3001\:5fa9\:53f7 round-trip \:4fdd\:8a3c\:306e\:305f\:3081
   BinarySerialize+Base64 \:306e 1 \:884c/snapshot\:3002\:30b7\:30e3\:30fc\:30c9 = <root>/<mbox>/<yyyymm>.svmail\:3002 *)
SourceVaultMailStoreRoot[] :=
  If[StringQ[$SourceVaultMailStoreRoot], $SourceVaultMailStoreRoot,
     FileNameJoin[{Quiet@Check[SourceVault`$SourceVaultRoots["PrivateVault"], $TemporaryDirectory],
        "mail", "snapshots"}]];

(* shard key "mbox/yyyymm" -> file path *)
SourceVaultMailShardPath[shardKey_String] :=
  FileNameJoin[{SourceVaultMailStoreRoot[],
     Sequence @@ (StringSplit[shardKey, "/"] /. {m_, y_} :> {m, y <> ".svmail"})}];

(* \:65e7\:5358\:4e00\:30d5\:30a1\:30a4\:30eb (\:79fb\:884c\:7528\:306b\:691c\:51fa) *)
SourceVaultMailStorePath[] := FileNameJoin[{SourceVaultMailStoreRoot[], "snapshots.svmail"}];

iSVMDWriteShard[shardKey_String, rids_List] :=
  Module[{path = SourceVaultMailShardPath[shardKey], ipath = iSVMDIndexPath[shardKey],
      dir, lines, keep, res, lock, cur, ba},
    dir = DirectoryName[path];
    If[! DirectoryQ[dir], Quiet@CreateDirectory[dir, CreateIntermediateDirectories -> True]];
    (* 2026-12-14: one writer at a time, and no overwrite of what another writer added (see $iSVMDShardBase) *)
    lock = iSVMDShardLockAcquire[path];
    WithCleanup[
      keep = Select[rids, KeyExistsQ[$iSVMDStore, #] &];
      cur = iSVMDReadShardFileKeyed[path];
      If[cur[[2]] =!= None && cur[[2]] =!= $Failed && cur[[2]] =!= Lookup[$iSVMDShardBase, shardKey, None],
        keep = Select[iSVMDMergeShardRecords[shardKey, keep, cur[[1]]], KeyExistsQ[$iSVMDStore, #] &]];
      If[keep === {},
        If[FileExistsQ[path], Quiet@DeleteFile[path]];
        If[FileExistsQ[ipath], Quiet@DeleteFile[ipath]];
        $iSVMDShardBase = KeyDrop[$iSVMDShardBase, shardKey];
        $iSVMDDirtyRids = KeyDrop[$iSVMDDirtyRids, shardKey];
        res = 0,
        lines = (BaseEncode[BinarySerialize[$iSVMDStore[#]]] &) /@ keep;
        (* the same bytes as before (one line per snapshot), written at once; their mark becomes the base *)
        ba = StringToByteArray[StringJoin[(# <> "\n") & /@ lines], "ASCII"];
        (* 過去の Abort/TimeConstrained 打ち切りでこの shard に残った stray stream を先に解放
           (開いた write ハンドルは Dropbox 同期を止め conflicted copy の原因になる) *)
        If[Length[DownValues[SourceVault`SourceVaultReleaseFileStreams]] > 0,
          Quiet @ SourceVault`SourceVaultReleaseFileStreams[path]];
        res = Quiet@Check[
          Module[{strm = OpenWrite[path, BinaryFormat -> True]},
            If[Head[strm] =!= OutputStream, $Failed,
              WithCleanup[
                BinaryWrite[strm, ba];
                Length[lines],
                Quiet @ Close[strm]]]],
          $Failed];
        If[IntegerQ[res],
          $iSVMDShardBase[shardKey] = iSVMDBytesKey[ba];
          $iSVMDDirtyRids = KeyDrop[$iSVMDDirtyRids, shardKey]];
        (* \:8efd\:91cf\:30e1\:30bf\:30c7\:30fc\:30bf\:7d22\:5f15 sidecar \:3082\:540c\:6642\:66f4\:65b0 (\:672c\:6587\:3092\:30ed\:30fc\:30c9\:305b\:305a\:691c\:7d22\:3059\:308b\:305f\:3081) *)
        iSVMDWriteIndexFile[ipath, (iSVMDIndexRow[$iSVMDStore[#]] &) /@ keep]],
      iSVMDShardLockRelease[lock]];
    res];

Options[SourceVaultMailStoreSave] = {"All" -> False};
SourceVaultMailStoreSave[OptionsPattern[]] :=
  Module[{keys, written},
    keys = If[TrueQ[OptionValue["All"]], Keys[$iSVMDShardMembers], Keys[$iSVMDDirtyShards]];
    written = (iSVMDWriteShard[#, Lookup[$iSVMDShardMembers, #, {}]]) & /@ keys;
    $iSVMDDirtyShards = <||>;
    (* 書込み完了後、store 配下に残る stray stream を一括解放 (ハンドル保持は
       Dropbox 同期を止めるため、保存の区切りで開放する)。
       2026-11-02: 保存はボタンや tick の割り込みでも走り、そのとき割り込まれた評価が別 shard を
       読込中だと Close でカーネルが落ちる。一括解放は位置が 10 分動かない stream に限る
       (書込む shard 自身は iSVMDWriteShard の path 限定解放で即時に片付く)。 *)
    If[Length[DownValues[SourceVault`SourceVaultReleaseFileStreams]] > 0,
      Quiet @ SourceVault`SourceVaultReleaseFileStreams[SourceVaultMailStoreRoot[],
        "MinAgeSeconds" -> 600]];
    <|"Status" -> "Saved", "Shards" -> Length[keys], "Count" -> Total[Select[written, IntegerQ]]|>];

iSVMDReadShardFile[path_String] :=
  Module[{raw, lines, snaps},
    raw = Quiet@Check[ByteArrayToString[ReadByteArray[path], "ASCII"], ""];
    lines = Select[StringSplit[raw, "\n"], StringTrim[#] =!= "" &];
    snaps = Quiet@Check[BinaryDeserialize[BaseDecode[StringTrim[#]]], Nothing] & /@ lines;
    Select[snaps, AssociationQ]];

(* ============================================================
   \:30e1\:30fc\:30eb\:64cd\:4f5c\:306e\:8a18\:9332 (\:958b\:5c01\:56de\:6570 / \:8fd4\:4fe1\:6e08) \[HorizontalLine]\[HorizontalLine] RecordId \:30ad\:30fc\:306e\:30b5\:30a4\:30c9\:30ab\:30fc JSON\:3002
   \:6697\:53f7\:30b7\:30e3\:30fc\:30c9\:3092\:6bce\:56de\:66f8\:304d\:63db\:3048\:306a\:3044 (\:958b\:5c01\:306f\:9ad8\:983b\:5ea6)\:3002<root>/interaction.json\:3002
   Dropbox \:5171\:6709\:306a\:306e\:3067\:8907\:6570 PC \:3067\:3082\:7d2f\:7a4d\:3059\:308b (\:66f8\:8fbc\:524d\:306b\:518d\:8aad\:8fbc\:3057\:3066\:30de\:30fc\:30b8)\:3002
   \:672c\:6587\:30fb\:30d8\:30c3\:30c0\:306f\:4e00\:5207\:542b\:3081\:306a\:3044 (RecordId \:3068\:56de\:6570\:30fb\:65e5\:6642\:306e\:307f)\:3002
   ============================================================ *)
If[! ValueQ[$iSVMDInteraction], $iSVMDInteraction = <||>];
If[! ValueQ[$iSVMDInteractionLoaded], $iSVMDInteractionLoaded = False];

iSVMDInteractionPath[] := FileNameJoin[{SourceVaultMailStoreRoot[], "interaction.json"}];

iSVMDInteractionLoad[] :=
  Module[{path = iSVMDInteractionPath[], data},
    data = If[FileExistsQ[path],
      Quiet@Check[ImportByteArray[ReadByteArray[path], "RawJSON"], <||>], <||>];
    $iSVMDInteraction = If[AssociationQ[data], data, <||>];
    $iSVMDInteractionLoaded = True;
    $iSVMDInteraction];

iSVMDInteractionEnsureLoaded[] :=
  If[! TrueQ[$iSVMDInteractionLoaded], iSVMDInteractionLoad[]];

iSVMDInteractionSave[] :=
  Module[{path = iSVMDInteractionPath[], dir, bytes},
    dir = DirectoryName[path];
    If[! DirectoryQ[dir], Quiet@CreateDirectory[dir, CreateIntermediateDirectories -> True]];
    bytes = Quiet@Check[ExportByteArray[$iSVMDInteraction, "RawJSON"], $Failed];
    If[Length[DownValues[SourceVault`SourceVaultReleaseFileStreams]] > 0,
      Quiet @ SourceVault`SourceVaultReleaseFileStreams[path]];
    If[ByteArrayQ[bytes],
      Quiet@Check[
        Module[{strm = OpenWrite[path, BinaryFormat -> True]},
          If[Head[strm] =!= OutputStream, $Failed,
            WithCleanup[BinaryWrite[strm, bytes]; True, Quiet @ Close[strm]]]],
        $Failed]]];

iSVMDInteractionGet[rid_String] :=
  (iSVMDInteractionEnsureLoaded[];
   With[{e = Lookup[$iSVMDInteraction, rid, <||>]}, If[AssociationQ[e], e, <||>]]);

iSVMDOpenCountOf[rid_String] :=
  With[{c = Lookup[iSVMDInteractionGet[rid], "OpenCount", 0]}, If[IntegerQ[c], c, 0]];
iSVMDOpenCountOf[_] := 0;

iSVMDRepliedCountOf[rid_String] :=
  With[{c = Lookup[iSVMDInteractionGet[rid], "RepliedCount", 0]}, If[IntegerQ[c], c, 0]];
iSVMDRepliedCountOf[_] := 0;

iSVMDRepliedAtOf[rid_String] :=
  With[{a = Lookup[iSVMDInteractionGet[rid], "RepliedAt", ""]}, If[StringQ[a], a, ""]];

(* \:958b\:5c01\:3092\:8a18\:9332 (\:66f8\:8fbc\:524d\:306b\:518d\:8aad\:8fbc\:3057\:3066\:4ed6\:30bb\:30c3\:30b7\:30e7\:30f3\:306e\:5024\:3068\:30de\:30fc\:30b8)\:3002\:8fd4\:308a\:5024: \:66f4\:65b0\:5f8c\:306e\:56de\:6570 *)
iSVMDRecordOpen[rid_String] /; rid =!= "" :=
  (iSVMDInteractionLoad[];
   Module[{e = iSVMDInteractionGet[rid], n},
     n = iSVMDOpenCountOf[rid] + 1;
     $iSVMDInteraction[rid] =
       Append[e, {"OpenCount" -> n, "LastOpened" -> DateString["ISODateTime"]}];
     iSVMDInteractionSave[]; n]);
iSVMDRecordOpen[_] := 0;

(* \:8fd4\:4fe1\:9001\:4fe1\:3092\:8a18\:9332\:3002\:8fd4\:308a\:5024: \:66f4\:65b0\:5f8c\:306e\:8fd4\:4fe1\:56de\:6570 *)
iSVMDRecordReplied[rid_String] /; rid =!= "" :=
  (iSVMDInteractionLoad[];
   Module[{e = iSVMDInteractionGet[rid], n},
     n = iSVMDRepliedCountOf[rid] + 1;
     $iSVMDInteraction[rid] =
       Append[e, {"RepliedCount" -> n, "RepliedAt" -> DateString["ISODateTime"]}];
     iSVMDInteractionSave[]; n]);
iSVMDRecordReplied[_] := 0;

SourceVaultMailInteractionStats[rid_String] := iSVMDInteractionGet[rid];
SourceVaultMailInteractionStats[] := (iSVMDInteractionLoad[]; $iSVMDInteraction);

(* ============================================================
   \:8efd\:91cf\:30e1\:30bf\:30c7\:30fc\:30bf\:7d22\:5f15 (sidecar/shard) \[HorizontalLine]\[HorizontalLine] \:672c\:6587\:6697\:53f7\:6587\:3092\:30ed\:30fc\:30c9\:305b\:305a\:691c\:7d22\:3059\:308b\:3002
   \:5404 shard <root>/<mbox>/<yyyymm>.svmail \:3068\:4e26\:3079\:3066
   <root>/<mbox>/<yyyymm>.svmailidx \:3092\:6301\:3064\:30021 \:884c = BinarySerialize \:3057\:305f\:7d22\:5f15\:884c
   (SummaryRow \:5f62 + Summary + FromRaw/ToRaw/FromContact/AttachmentCount/ShardKey)\:3002
   PayloadRefs (\:672c\:6587\:30fb\:30d8\:30c3\:30c0\:6697\:53f7\:6587) \:306f\:4e00\:5207\:542b\:3081\:306a\:3044 \[HorizontalLine]\[HorizontalLine] \:7d22\:5f15\:306b\:5165\:308b\:306e\:306f\:65e2\:306b shard \:5185\:3067
   at-rest \:5e73\:6587\:306e\:30e1\:30bf/\:30b5\:30de\:30ea\:30fc\:306e\:307f\:306a\:306e\:3067\:65b0\:305f\:306a\:9732\:51fa\:533a\:5206\:306f\:5897\:3048\:306a\:3044\:3002release gate \:306f
   \:5404\:884c\:306e PrivacyLevel \:306b\:3088\:308a MCP \:5c64 (B3) \:304c\:5f93\:6765\:3069\:304a\:308a cloud \:5b9b\:3092 gate \:3059\:308b\:3002
   shard \:5358\:4f4d\:306a\:306e\:3067 Dropbox \:540c\:671f\:3082\:65b0\:7740\:306e\:3042\:3063\:305f\:6708\:306e sidecar \:3060\:3051\:3067\:6e08\:3080\:3002
   ============================================================ *)

iSVMDIndexExt = ".svmailidx";

(* A file of the store is named by its month (<yyyymm>, or "unknown" for mails without a date): letters, digits, _ and -.
   A copy that a file-sync conflict leaves beside a month ("202611 (HOST conflicted copy 2026-11-14).svmail") is NOT a
   month of the store.
   Owner's store, 2026-11-18: three such copies lay beside the months of a mailbox. Every *.svmail was listed as a month,
   so the period "Latest" (the default) resolved to the copy of 11-14 -- its name sorts after "202611" -- and a kernel
   that loaded "Latest" and then saved the month wrote the month back as it was on 11-14, without the mails that came
   later; the whole-store load put the older mails of a copy over the newer ones; the index listed the mails twice.
   The copies are left where they are (they may hold what a conflict lost): they are only not read as months. *)
iSVMDStoreFileQ[path_String] := StringMatchQ[FileBaseName[path], RegularExpression["[A-Za-z0-9_-]+"]];
iSVMDStoreFileQ[_] := False;

iSVMDIndexPath[shardKey_String] :=
  FileNameJoin[{SourceVaultMailStoreRoot[],
     Sequence @@ (StringSplit[shardKey, "/"] /. {m_, y_} :> {m, y <> iSVMDIndexExt})}];

iSVMDIndexFiles[mbox_ : All] :=
  Module[{root = SourceVaultMailStoreRoot[], files},
    files = Select[If[DirectoryQ[root], FileNames["*" <> iSVMDIndexExt, root, 2], {}], iSVMDStoreFileQ];
    If[mbox === All, files, Select[files, FileNameTake[DirectoryName[#]] === mbox &]]];

(* DateFrom/DateTo が指定された索引検索では、該当月の .svmailidx だけを読む。
   「今日のメール」で全年度の sidecar を BinaryDeserialize する待ち時間を避ける。 *)
iSVMDIndexFilesForDateRange[files_List, fromDay_, toDay_] := Module[
  {fromYM, toYM, monthOf},
  fromYM = If[MatchQ[fromDay, {_Integer, _Integer, _Integer}],
    100 First[fromDay] + fromDay[[2]], Automatic];
  toYM = If[MatchQ[toDay, {_Integer, _Integer, _Integer}],
    100 First[toDay] + toDay[[2]], Automatic];
  If[fromYM === Automatic && toYM === Automatic, Return[files]];
  monthOf[path_String] := Module[{stem, y, m},
    stem = StringDrop[FileNameTake[path], -StringLength[iSVMDIndexExt]];
    If[! StringMatchQ[stem, DigitCharacter ..] || StringLength[stem] =!= 6,
      Return[Missing["UnknownMonth"]]];
    y = Quiet @ Check[FromDigits[StringTake[stem, 4]], $Failed];
    m = Quiet @ Check[FromDigits[StringTake[stem, -2]], $Failed];
    If[IntegerQ[y] && IntegerQ[m], 100 y + m, Missing["UnknownMonth"]]
  ];
  Select[files, With[{ym = monthOf[#]},
    NumericQ[ym] &&
      (fromYM === Automatic || ym >= fromYM) &&
      (toYM === Automatic || ym <= toYM)] &]
];

(* \:7d22\:5f15\:884c: snapshot \:304b\:3089\:4f4e\:6f0f\:6d29\:6295\:5f71\:3002\:672c\:6587/\:6697\:53f7\:6587 (PayloadRefs) \:306f\:542b\:3081\:306a\:3044\:3002 *)
iSVMDIndexRow[snap_Association] :=
  Module[{md = Lookup[snap, "MailMetadataPublic", <||>], dv = Lookup[snap, "Derived", <||>]},
    Join[SourceVaultMailSummaryRow[snap], <|
      "Summary" -> Lookup[dv, "Summary", Missing["NotGenerated"]],
      (* \:8a8d\:8a3c\:6e08\:307f (SourceVault \:7ba1\:7406 Derived) AccessTags \:3092\:7d22\:5f15\:3078 surface \:3057 MCP scope gate \:306b\:4f7f\:3046\:3002
         \:672c\:6587\:3092\:8aad\:307e\:305a\:306b\:7d22\:5f15\:3060\:3051\:3067 scope filter \:3067\:304d\:308b\:3002\:65e2\:5b9a {} (= untagged)\:3002 *)
      "AccessTags" -> With[{at = Lookup[dv, "AccessTags", {}]}, If[ListQ[at], at, {}]],
      "FromRaw" -> Lookup[md, "From", Missing[]],
      "ToRaw" -> Lookup[md, "To", Missing[]],
      "FromContact" -> Lookup[Lookup[snap, "AddressBookRefs", <||>], "FromContact", Missing[]],
      "AttachmentCount" -> Lookup[md, "AttachmentCount", 0],
      "ShardKey" -> iSVMDShardKey[snap],
      "IndexSchemaVersion" -> 2|>]];

iSVMDWriteIndexFile[path_String, rows_List] :=
  Module[{dir = DirectoryName[path], lines},
    If[rows === {}, If[FileExistsQ[path], Quiet@DeleteFile[path]]; Return[0]];
    If[! DirectoryQ[dir], Quiet@CreateDirectory[dir, CreateIntermediateDirectories -> True]];
    lines = (BaseEncode[BinarySerialize[#]] &) /@ rows;
    If[Length[DownValues[SourceVault`SourceVaultReleaseFileStreams]] > 0,
      Quiet @ SourceVault`SourceVaultReleaseFileStreams[path]];
    Quiet@Check[
      Module[{strm = OpenWrite[path, BinaryFormat -> True]},
        If[Head[strm] =!= OutputStream, $Failed,
          WithCleanup[
            Scan[BinaryWrite[strm, StringToByteArray[# <> "\n", "ASCII"]] &, lines];
            Length[lines],
            Quiet @ Close[strm]]]],
      $Failed]];

(* The rows of an index file are kept per file, by the CONTENT of the file (2026-11-25).
   Reading the index is base64 + BinaryDeserialize of every row of every month: 2.5 s for the 32,000 rows (34 MB) of the
   owner's store, at every search over the whole store -- the work-series layer reads 1100 days, and that was 4 of the
   12 seconds its lists took after a new mail. The bytes of a file are read as before (0.02 s for all files, 0.05 s for
   their checksums); when they are the bytes that were parsed the last time (same length, CRC32 and Adler32), the rows
   parsed then are returned.
   The content decides, not the time of the file: a month rewritten by this kernel, by another kernel or by another
   computer (Dropbox) has other bytes and is parsed again -- also when it is rewritten within the same second with the
   same size. Nothing is written; the rows live in this kernel only. $iSVMDIndexRowCacheMax bounds the rows that are
   kept (0: nothing is kept, every read parses). *)
If[! AssociationQ[$iSVMDIndexRowCache], $iSVMDIndexRowCache = <||>];
If[! IntegerQ[$iSVMDIndexRowCacheMax], $iSVMDIndexRowCacheMax = 200000];
iSVMDParseIndexBytes[ba_ByteArray] :=
  Module[{raw, lines, rows},
    raw = Quiet@Check[ByteArrayToString[ba, "ASCII"], ""];
    If[! StringQ[raw], Return[{}]];
    lines = Select[StringSplit[raw, "\n"], StringTrim[#] =!= "" &];
    rows = Quiet@Check[BinaryDeserialize[BaseDecode[StringTrim[#]]], Nothing] & /@ lines;
    Select[rows, AssociationQ]];
iSVMDReadIndexFile[path_String] :=
  Module[{ba, key, c, rows},
    If[! FileExistsQ[path],
      If[KeyExistsQ[$iSVMDIndexRowCache, path], $iSVMDIndexRowCache = KeyDrop[$iSVMDIndexRowCache, path]];
      Return[{}]];
    ba = Quiet@Check[ReadByteArray[path], $Failed];
    If[Head[ba] =!= ByteArray, Return[{}]];     (* an empty or unreadable file: no rows, as before *)
    key = {Length[ba], Hash[ba, "CRC32"], Hash[ba, "Adler32"]};
    c = Lookup[$iSVMDIndexRowCache, path, Missing[]];
    If[ListQ[c] && Length[c] === 2 && c[[1]] === key, Return[c[[2]]]];
    rows = iSVMDParseIndexBytes[ba];
    If[IntegerQ[$iSVMDIndexRowCacheMax] && $iSVMDIndexRowCacheMax > 0,
      (* over the bound: start again with this file (the files read next are parsed once more, then kept) *)
      If[Total[(Length[#[[2]]] &) /@ Values[KeyDrop[$iSVMDIndexRowCache, path]]] + Length[rows] > $iSVMDIndexRowCacheMax,
        $iSVMDIndexRowCache = <||>];
      If[Length[rows] <= $iSVMDIndexRowCacheMax, $iSVMDIndexRowCache[path] = {key, rows}],
      If[Length[$iSVMDIndexRowCache] > 0, $iSVMDIndexRowCache = <||>]];
    rows];

SourceVaultMailIndexedCount[mbox_ : All] :=
  Total[(Length[iSVMDReadIndexFile[#]]) & /@ iSVMDIndexFiles[mbox]];

(* RecordId 1 \:4ef6\:3092\:7d22\:5f15\:304b\:3089\:5f15\:304f (\:672c\:4f53\:30ed\:30fc\:30c9\:306a\:3057)\:3002\:7d22\:5f15\:30d5\:30a1\:30a4\:30eb\:3092\:9806\:6b21\:8d70\:67fb\:3002 *)
SourceVaultMailIndexGet[recordId_String] :=
  Module[{files = iSVMDIndexFiles[], hit = Missing["NotFound"], i = 1, r},
    While[i <= Length[files] && MissingQ[hit],
      r = SelectFirst[iSVMDReadIndexFile[files[[i]]],
         Lookup[#, "RecordId", ""] === recordId &, Missing[]];
      If[AssociationQ[r], hit = r];
      i++];
    hit];

(* \:7d22\:5f15\:518d\:751f\:6210: \:5404 shard \:3092\:4e00\:6642\:7684\:306b\:8aad\:307f\:8fbc\:3093\:3067\:7d22\:5f15 sidecar \:3092\:66f8\:304f ($iSVMDStore \:306f\:4e0d\:5909)\:3002
   \:65e2\:5b58 .svmail \:304b\:3089\:306e\:521d\:56de\:69cb\:7bc9\:30fb\:518d\:69cb\:7bc9\:306b\:4f7f\:3046\:3002 *)
SourceVaultMailRebuildMetadataIndex[mbox_ : All] :=
  Module[{shards, nShards = 0, total = 0},
    shards = SourceVaultMailAvailableShards[mbox];
    Scan[Function[pair,
      Module[{sk = pair[[1]] <> "/" <> pair[[2]], snaps, irows},
        snaps = iSVMDReadShardFile[SourceVaultMailShardPath[sk]];
        irows = iSVMDIndexRow /@ Select[snaps, AssociationQ];
        iSVMDWriteIndexFile[iSVMDIndexPath[sk], irows];
        nShards += 1; total += Length[irows]]],
      shards];
    <|"Status" -> "Rebuilt", "Shards" -> nShards, "Rows" -> total,
      "Root" -> SourceVaultMailStoreRoot[]|>];

(* ---- \:7d22\:5f15\:884c\:30d9\:30fc\:30b9 (flat row) \:306e\:8ff0\:8a9e/\:30bd\:30fc\:30c8: snapshot \:8ff0\:8a9e\:306e index \:7248 ---- *)
iSVMDIxPriority[row_] := iSVMDNum[Lookup[row, "Priority", Missing[]], -Infinity];
iSVMDIxPrivacy[row_] := iSVMDNum[Lookup[row, "PrivacyLevel", Missing[]], 0];
iSVMDIxDeadlineOf[row_] := With[{dl = Lookup[row, "Deadline", Missing[]]},
   If[StringQ[dl], dl, Missing["NoDeadline"]]];
iSVMDIxSnapDate[row_] := Lookup[row, "Date", ""];
iSVMDIxSortKey[by_][row_] := Switch[by,
  "Priority", iSVMDIxPriority[row], "PrivacyLevel" | "Privacy", iSVMDIxPrivacy[row],
  "Deadline", With[{dl = iSVMDIxDeadlineOf[row]}, If[StringQ[dl], dl, "9999-12-31T23:59:59"]],
  _, iSVMDIxSnapDate[row]];

iSVMDIxDateInRange[row_, fromDay_, toDay_] :=
  Module[{dDay},
    If[fromDay === Automatic && toDay === Automatic, Return[True]];
    dDay = iSVMDMailDay[Lookup[row, "Date", Missing[]]];
    If[! MatchQ[dDay, {_Integer, _Integer, _Integer}], Return[False]];
    And[
      fromDay === Automatic || ! MatchQ[fromDay, {_Integer, _Integer, _Integer}] || OrderedQ[{fromDay, dDay}],
      toDay === Automatic || ! MatchQ[toDay, {_Integer, _Integer, _Integer}] || OrderedQ[{dDay, toDay}]]];

iSVMDIxDeadlineInRange[row_, Automatic, Automatic] := True;
iSVMDIxDeadlineInRange[row_, fromDay_, toDay_] :=
  Module[{dl = iSVMDIxDeadlineOf[row], dDay},
    If[! StringQ[dl], Return[False]];
    dDay = iSVMDDayListOf[dl];
    If[! MatchQ[dDay, {_Integer, _Integer, _Integer}], Return[False]];
    And[
      fromDay === Automatic || ! MatchQ[fromDay, {_Integer, _Integer, _Integer}] || OrderedQ[{fromDay, dDay}],
      toDay === Automatic || ! MatchQ[toDay, {_Integer, _Integer, _Integer}] || OrderedQ[{dDay, toDay}]]];

Options[SourceVaultMailSearchIndex] = Options[SourceVaultSearchMailSnapshots];
SourceVaultMailSearchIndex[query : (_String | {__String}) : "", OptionsPattern[]] :=
  Module[{q, fr, toQ, fc, mb, df, dt, ha, cat, hd, ddf, ddt, minP, maxP, minPr, maxPr,
      by, ord, lim, rows, hits, excl, resv, wrk},
    excl = iSVMDAgendaExcludeSet[OptionValue["ExcludeAgenda"], OptionValue["AgendaItems"]];
    resv = iSVMDResolvedFilter[OptionValue["Resolved"]];
    wrk = iSVMDWorkFilter[OptionValue["Work"], OptionValue["DateFrom"]];
    (* query はリスト可 (いずれかに部分一致 = OR)。空要素を落とし、
       残りを Alternatives に畳む。以降の判定 (q === "" / StringContainsQ)
       は文字列と Alternatives のどちらでもそのまま動く。 *)
    q = If[ListQ[query],
      Replace[DeleteCases[StringTrim /@ query, ""],
        {{} -> "", ks_List :> Alternatives @@ ks}],
      StringTrim[query]];
    fr = OptionValue["From"]; toQ = OptionValue["To"];
    fc = OptionValue["FromContact"]; mb = OptionValue["MBox"];
    df = iSVMDDayListOf[OptionValue["DateFrom"]]; dt = iSVMDDayListOf[OptionValue["DateTo"]];
    ha = OptionValue["HasAttachment"];
    cat = With[{c = OptionValue["Category"]},
       If[c === Automatic || c === All, Automatic,
         With[{n = iSVMDNormalizeCategory[ToString[c]]}, If[StringQ[n], n, ToString[c]]]]];
    hd = OptionValue["HasDeadline"];
    ddf = iSVMDDayListOf[OptionValue["DeadlineFrom"]]; ddt = iSVMDDayListOf[OptionValue["DeadlineTo"]];
    minP = OptionValue["MinPriority"]; maxP = OptionValue["MaxPriority"];
    minPr = OptionValue["MinPrivacy"]; maxPr = OptionValue["MaxPrivacy"];
    rows = Join @@ (iSVMDReadIndexFile /@
      iSVMDIndexFilesForDateRange[
        iSVMDIndexFiles[If[StringQ[mb], mb, All]], df, dt]);
    hits = Select[rows, Function[r,
       And[
         iSVMDNotExcludedQ[excl, Lookup[r, "RecordId", Missing[]]],
         iSVMDResolvedPassQ[resv, Lookup[r, "RecordId", Missing[]]],
         iSVMDWorkPassQ[wrk, Lookup[r, "RecordId", Missing[]]],
         q === "" ||
           AnyTrue[{Lookup[r, "Subject", ""], Lookup[r, "Summary", ""]},
             StringQ[#] && StringContainsQ[#, q, IgnoreCase -> True] &],
         fr === Automatic || (StringQ[Lookup[r, "FromRaw", ""]] &&
            StringContainsQ[r["FromRaw"], fr, IgnoreCase -> True]),
         toQ === Automatic || (StringQ[Lookup[r, "ToRaw", ""]] &&
            StringContainsQ[r["ToRaw"], toQ, IgnoreCase -> True]),
         fc === Automatic || Lookup[r, "FromContact", Null] === fc,
         mb === Automatic || Lookup[r, "MBox", Null] === mb,
         ha === Automatic || TrueQ[Lookup[r, "AttachmentCount", 0] > 0] === TrueQ[ha],
         cat === Automatic || Lookup[r, "Category", Missing["NoCategory"]] === cat,
         hd === Automatic || StringQ[iSVMDIxDeadlineOf[r]] === TrueQ[hd],
         iSVMDIxDeadlineInRange[r, ddf, ddt],
         minP === Automatic || iSVMDIxPriority[r] >= minP, maxP === Automatic || iSVMDIxPriority[r] <= maxP,
         minPr === Automatic || iSVMDIxPrivacy[r] >= minPr, maxPr === Automatic || iSVMDIxPrivacy[r] <= maxPr,
         iSVMDIxDateInRange[r, df, dt]]]];
    (* RecordId \:306f\:4e3b\:30ad\:30fc: \:540c\:4e00\:30e1\:30fc\:30eb\:304c\:8907\:6570 sidecar \:884c\:306b\:91cd\:8907\:3057\:3066\:3044\:3066\:3082 1 \:884c\:306b
       (\:518d\:53d6\:8fbc\:3067\:65e5\:4ed8\:30d0\:30b1\:30c4\:304c\:5909\:308f\:308a\:5225 shard \:306e sidecar \:306b\:65e7\:884c\:304c\:6b8b\:308b\:30b1\:30fc\:30b9\:7b49) *)
    hits = DeleteDuplicatesBy[hits, Lookup[#, "RecordId", Missing[]] &];
    by = OptionValue["SortBy"] /. Automatic -> If[TrueQ[OptionValue["Newest"]], "Date", None];
    If[by =!= None,
      ord = OptionValue["SortOrder"];
      hits = SortBy[hits, iSVMDIxSortKey[by]];
      If[ord === "Desc" || ord === Descending, hits = Reverse[hits]]];
    lim = OptionValue["Limit"];
    If[IntegerQ[lim] && lim >= 0, hits = Take[hits, UpTo[lim]]];
    (* Core exit: 生の索引行 (件名/差出人/宛先/要約) を返すので、返した行の最大
       PrivacyLevel を評価スコープの透かしへ立てる。View を経由せず直接呼ばれても
       出力セルが機密マークされるようにするための正準 exit。 *)
    iSVMDNotePrivacyOf[hits];
    hits];

iSVMDIndexSnapshot[snap_] :=
  Module[{rid = Lookup[snap, "RecordId", Missing[]], sk},
    If[! StringQ[rid], Return[]];
    sk = iSVMDShardKey[snap];
    AssociateTo[$iSVMDStore, rid -> snap];
    AssociateTo[$iSVMDShardMembers,
       sk -> DeleteDuplicates[Append[Lookup[$iSVMDShardMembers, sk, {}], rid]]]];

If[! AssociationQ[$iSVMDLoadedShards], $iSVMDLoadedShards = <||>];  (* "mbox/yyyymm" -> True *)

iSVMDPathToShardKey[path_String] :=
  FileNameTake[DirectoryName[path]] <> "/" <> StringDrop[FileNameTake[path], -StringLength[".svmail"]];

SourceVaultMailStoreLoad[] :=
  Module[{root, files, all},
    root = SourceVaultMailStoreRoot[];
    $iSVMDStore = <||>; $iSVMDShardMembers = <||>; $iSVMDDirtyShards = <||>; $iSVMDLoadedShards = <||>;
    $iSVMDDirtyRids = <||>; $iSVMDShardBase = <||>;
    files = If[DirectoryQ[root], FileNames["*.svmail", root, 2], {}];
    (* \:30b7\:30e3\:30fc\:30c9\:306f root/mbox/<yyyymm>.svmail\:3002\:65e7\:5358\:4e00\:30d5\:30a1\:30a4\:30eb snapshots.svmail \:306f\:9664\:5916 (\:79fb\:884c\:5bfe\:8c61)\:3002 *)
    files = Select[files, FileNameTake[#] =!= "snapshots.svmail" && iSVMDStoreFileQ[#] &];
    (* 2026-12-14: keep the mark of every file read (iSVMDWriteShard merges when another writer changed it) *)
    all = Join @@ Map[
      Function[f, With[{r = iSVMDReadShardFileKeyed[f]},
        If[ListQ[r[[2]]], $iSVMDShardBase[iSVMDPathToShardKey[f]] = r[[2]]];
        r[[1]]]],
      files];
    Scan[iSVMDIndexSnapshot, all];
    Scan[AssociateTo[$iSVMDLoadedShards, iSVMDPathToShardKey[#] -> True] &, files];
    <|"Status" -> "Loaded", "Root" -> root, "Shards" -> Length[files],
      "Count" -> Length[$iSVMDStore]|>];

(* ---- \:30a4\:30f3\:30af\:30ea\:30e1\:30f3\:30bf\:30eb(\:9045\:5ef6)\:30ed\:30fc\:30c9 ---- *)
SourceVaultMailLoadedCount[] := Length[$iSVMDStore];

SourceVaultMailUnloadAll[] := (
  $iSVMDStore = <||>; $iSVMDShardMembers = <||>; $iSVMDDirtyShards = <||>; $iSVMDLoadedShards = <||>;
  $iSVMDDirtyRids = <||>; $iSVMDShardBase = <||>;
  <|"Status" -> "Unloaded"|>);

SourceVaultMailAvailableShards[mbox_ : All] :=
  Module[{root, files, parsed},
    root = SourceVaultMailStoreRoot[];
    files = If[DirectoryQ[root], FileNames["*.svmail", root, 2], {}];
    files = Select[files, FileNameTake[#] =!= "snapshots.svmail" && iSVMDStoreFileQ[#] &];
    parsed = {FileNameTake[DirectoryName[#]],
       StringDrop[FileNameTake[#], -StringLength[".svmail"]]} & /@ files;
    If[mbox === All, parsed, Select[parsed, First[#] === mbox &]]];

SourceVaultMailLoadShard[shardKey_String] :=
  Module[{path = SourceVaultMailShardPath[shardKey], snaps, lock, read},
    If[! FileExistsQ[path], Return[0]];
    (* 2026-12-14: read under the writers' lock (no half-written file) and keep the mark of what was read *)
    lock = iSVMDShardLockAcquire[path];
    read = WithCleanup[iSVMDReadShardFileKeyed[path], iSVMDShardLockRelease[lock]];
    snaps = read[[1]];
    Scan[iSVMDIndexSnapshot, snaps];
    If[ListQ[read[[2]]], $iSVMDShardBase[shardKey] = read[[2]]];
    AssociateTo[$iSVMDLoadedShards, shardKey -> True];
    Length[snaps]];

(* 2026-12-14: read the loaded shards of a mailbox again from their files. A separate process (the job of
   the saved prompt for new mail, ClaudeCode`ClaudeSubmitMailJob) rewrote them; the copies in this kernel are
   older, and a later save here would write the older membership back over the new mail and summaries.
   A dirty shard (changes not yet saved in this kernel) is left as it is. A record that another loaded shard
   also lists stays in the store. Called by the job's OnDone in the kernel of the front end. *)
iSVMDReloadLoadedShards[mbox_String] :=
  Module[{keys, n = 0},
    keys = Select[Keys[$iSVMDLoadedShards],
      StringStartsQ[#, mbox <> "/"] && ! TrueQ[Lookup[$iSVMDDirtyShards, #, False]] &];
    Scan[
      Function[sk,
        Module[{rids = Lookup[$iSVMDShardMembers, sk, {}], others},
          others = Union @@ Values[KeyDrop[$iSVMDShardMembers, sk]];
          $iSVMDStore = KeyDrop[$iSVMDStore, Complement[rids, others]];
          $iSVMDShardMembers = KeyDrop[$iSVMDShardMembers, sk];
          $iSVMDLoadedShards = KeyDrop[$iSVMDLoadedShards, sk];
          $iSVMDShardBase = KeyDrop[$iSVMDShardBase, sk];   (* LoadShard keeps the mark of the file read now *)
          n += SourceVaultMailLoadShard[sk]]],
      keys];
    <|"Status" -> "Reloaded", "MBox" -> mbox, "Shards" -> Length[keys], "Count" -> n|>];
iSVMDReloadLoadedShards[_] := <|"Status" -> "Skipped"|>;

(* period は位置引数だが "Latest" -> n / "Period" -> n の Rule 形でも受ける
   (View 側の "Latest" オプションと綴りを揃えて書かれた呼び出しが、黙って
   「該当シャード0件」に落ちてロードされない事故を防ぐ)。 *)
iSVMDNormalizePeriod[Rule["Latest" | "Period", v_]] := v;
iSVMDNormalizePeriod[RuleDelayed["Latest" | "Period", v_]] := v;
iSVMDNormalizePeriod[p_] := p;

iSVMDResolvePeriod[avail_List, periodIn_] :=
  Module[{mbox, yms, sel, period = iSVMDNormalizePeriod[periodIn]},
    If[avail === {}, Return[{}]];
    mbox = avail[[1, 1]]; yms = Sort[DeleteDuplicates[avail[[All, 2]]]];
    sel = Which[
       period === All, yms,
       period === Automatic || period === "Latest", {Last[yms]},
       StringQ[period], Select[yms, # === period &],
       MatchQ[period, {_String, _String}],
         Select[yms, OrderedQ[{period[[1]], #}] && OrderedQ[{#, period[[2]]}] &],
       IntegerQ[period] && period > 0, Take[yms, -Min[period, Length[yms]]],
       True, {}];
    (mbox <> "/" <> #) & /@ sel];

SourceVaultMailEnsureLoaded[mbox_String, period_ : Automatic] :=
  Module[{avail, keys, newly},
    avail = SourceVaultMailAvailableShards[mbox];
    keys = iSVMDResolvePeriod[avail, period];
    newly = Total[(If[TrueQ[Lookup[$iSVMDLoadedShards, #, False]], 0,
         SourceVaultMailLoadShard[#]]) & /@ keys];
    <|"Status" -> "Ensured", "MBox" -> mbox, "Period" -> period,
      "Shards" -> Length[keys], "NewlyLoaded" -> newly, "InMemory" -> Length[$iSVMDStore]|>];

(* \:65e7\:5358\:4e00\:30d5\:30a1\:30a4\:30eb -> \:6708\:6b21\:30b7\:30e3\:30fc\:30c9\:3078\:79fb\:884c\:3002\:5b8c\:4e86\:5f8c\:306f\:65e7\:30d5\:30a1\:30a4\:30eb\:3092 .bak \:306b\:30ea\:30cd\:30fc\:30e0\:3002 *)
SourceVaultMailMigrateToShards[] :=
  Module[{old, snaps, sv},
    old = SourceVaultMailStorePath[];
    If[! FileExistsQ[old], Return[<|"Status" -> "NoLegacyFile", "Path" -> old|>]];
    $iSVMDStore = <||>; $iSVMDShardMembers = <||>; $iSVMDDirtyShards = <||>;
    $iSVMDDirtyRids = <||>;
    snaps = iSVMDReadShardFile[old];
    Scan[iSVMDIndexSnapshot, snaps];
    sv = SourceVaultMailStoreSave["All" -> True];
    Quiet@RenameFile[old, old <> ".premigration.bak", OverwriteTarget -> True];
    <|"Status" -> "Migrated", "Snapshots" -> Length[$iSVMDStore],
      "Shards" -> sv["Shards"], "OldFile" -> old <> ".premigration.bak"|>];

Options[SourceVaultImportMaildbFile] = Join[Options[SourceVaultMailSnapshotFromMaildb], {"Persist" -> False}];

SourceVaultImportMaildbFile[file_String, mbox_String, opts : OptionsPattern[]] :=
  Module[{db, records, snaps, fromOpts},
    If[! FileExistsQ[file],
      Return[<|"Status" -> "Error", "Reason" -> "FileNotFound", "Path" -> file|>]];
    db = Quiet@Check[Block[{$CharacterEncoding = "UTF-8"}, Get[file]], $Failed];
    records = Which[
       Head[db] === Dataset, Normal[db],
       ListQ[db], db, AssociationQ[db], {db}, True, {}];
    records = Select[records, AssociationQ];
    fromOpts = FilterRules[{opts}, Options[SourceVaultMailSnapshotFromMaildb]];
    iSVMDIdentityEnsureLoaded[];  (* \:8b58\:5225\:5b50\:306e\:65e2\:5b58\:3092\:4e0a\:66f8\:304d\:3057\:306a\:3044\:3088\:3046\:5148\:306b load *)
    snaps = SourceVaultMailSnapshotFromMaildb[#, mbox, Sequence @@ fromOpts] & /@ records;
    (* \:5e38\:306b in-kernel store \:3078 put (\:51aa\:7b49)\:3002Persist \:306f\:30c7\:30a3\:30b9\:30af\:4fdd\:5b58\:306e\:307f\:5236\:5fa1\:3002 *)
    (SourceVaultMailSnapshotPut[#, "Persist" -> False] &) /@ snaps;
    If[TrueQ[OptionValue["Persist"]], SourceVaultMailStoreSave[]; iSVMDIdentitySaveSafe[]];
    <|"Status" -> "Ok", "MBox" -> mbox, "Count" -> Length[snaps],
      "Stored" -> Length[$iSVMDStore],
      "Persisted" -> TrueQ[OptionValue["Persist"]], "Snapshots" -> snaps|>];

(* \:65e2\:5b58 snapshot \:306e\:5e73\:6587 From/To/Cc \:304b\:3089\:8b58\:5225\:5b50\:3092\:4e00\:62ec\:751f\:6210 (\:518d\:53d6\:8fbc\:4e0d\:8981)\:3002 *)
Options[SourceVaultIdentityBackfillFromMail] = {"Persist" -> True};
SourceVaultIdentityBackfillFromMail[OptionsPattern[]] :=
  Module[{snaps, before, n = 0},
    iSVMDIdentityEnsureLoaded[];
    before = Quiet@Check[Length[SourceVault`SourceVaultListIdentifiers[]], 0];
    snaps = SourceVaultMailSnapshotList[];
    Do[
      Module[{md = Lookup[s, "MailMetadataPublic", <||>],
          mbox = Quiet@Check[s["MailSource"]["MBox"], Missing[]]},
        iSVMDIngestIds[ToString@Lookup[md, "From", ""], mbox];
        iSVMDIngestIds[ToString@Lookup[md, "To", ""], mbox];
        iSVMDIngestIds[ToString@Lookup[md, "Cc", ""], mbox];
        n++],
      {s, snaps}];
    If[TrueQ[OptionValue["Persist"]], iSVMDIdentitySaveSafe[]];
    <|"Status" -> "Ok", "SnapshotsScanned" -> n,
      "IdentifiersBefore" -> before,
      "IdentifiersAfter" -> Quiet@Check[Length[SourceVault`SourceVaultListIdentifiers[]], before],
      "Persisted" -> TrueQ[OptionValue["Persist"]]|>];

(* ============================================================
   SourceVaultSummaries \:6a2a\:65ad\:691c\:7d22 provider (mail)
   \:30c7\:30a3\:30b9\:30af\:7d22\:5f15 (.svmailidx) \:306e\:307f\:3092\:8d70\:67fb\:3057\:672c\:6587\:6697\:53f7\:6587\:3092\:30ed\:30fc\:30c9\:305b\:305a\:5171\:901a\:30b9\:30ad\:30fc\:30de\:884c\:3092\:8fd4\:3059\:3002
   eagle/sources \:3068\:540c\:3058\:5171\:901a\:30b9\:30ad\:30fc\:30de <|Kind,Id,URI,Title,Authors,Published,Summary,
   URL,File,Date,PrivacyLevel|> \:306b\:63c3\:3048\:3001JoinAcross / \:7dcf\:691c\:7d22\:3067\:6df7\:5728\:691c\:7d22\:3067\:304d\:308b\:3088\:3046\:306b\:3059\:308b\:3002
   \:985e\:4f3c\:9805\:76ee\:306f\:540c\:540d (Title=\:4ef6\:540d, Summary=\:8981\:7d04, Date, PrivacyLevel, URI)\:3001\:30e1\:30fc\:30eb\:56fa\:6709\:5024\:306f
   \:5225 API \:306b\:6b8b\:3059\:3002\:884c\:3054\:3068\:306b PrivacyLevel \:3092\:51fa\:3059\:306e\:3067 SourceVaultSummaries \:306e\:51fa\:529b\:30bb\:30eb\:306f
   iSVCatalogCellMaxPLFromText \:306b\:3088\:308a\:6700\:5927 PL \:3067\:30de\:30fc\:30af\:3055\:308c\:3001\:9ad8 PL \:30e1\:30fc\:30eb\:3092\:542b\:3080\:7d50\:679c\:306f
   cloud \:3078\:51fa\:306a\:3044 (fail-safe: PL \:6b20\:843d = 1.0)\:3002
   ============================================================ *)

(* mail \:306e\:6b63\:6e96 SourceVault URI (sv://record/svmail-<id>\:3002mcp \:306e iSVMailOwnsURIQ /
   iSVMailAdapterResolve \:304c\:89e3\:6c7a\:3059\:308b\:5f62)\:3002RecordId \:306f\:65e2\:306b "svmail-" \:63a5\:982d\:8f9e\:4ed8\:304d\:3002 *)
iSVMDMailURI[recordId_String] := "sv://record/" <> recordId;
iSVMDMailURI[_] := Missing["NoURI"];

iSVMDCommonRows[query_String, opts_Association] :=
  Module[{rows},
    rows = Quiet @ Check[SourceVaultMailSearchIndex[query], {}];
    If[! ListQ[rows], rows = {}];
    Map[
      Function[r,
        Module[{rid = ToString @ Lookup[r, "RecordId", ""],
            subj = Lookup[r, "Subject", Missing[]],
            summ = Lookup[r, "Summary", Missing[]],
            frm = Lookup[r, "From", Missing[]],
            date = Lookup[r, "Date", Missing[]],
            pl = Lookup[r, "PrivacyLevel", Missing[]]},
          <|"Kind" -> "mail",
            "Id" -> rid,
            "URI" -> iSVMDMailURI[rid],
            "Title" -> Which[
              StringQ[subj] && StringTrim[subj] =!= "", subj,
              MatchQ[subj, _Missing], "(\:4ef6\:540d\:7121\:3057\:30fb\:6697\:53f7\:5316)",
              True, "(\:4ef6\:540d\:7121\:3057)"],
            "Authors" -> If[StringQ[frm], frm, ""],
            "Published" -> "",
            "Summary" -> If[StringQ[summ], summ, ""],
            "URL" -> "",
            "File" -> "",
            "Date" -> If[StringQ[date], date, ToString[date]],
            (* fail-safe: PL \:6b20\:843d\:306f 1.0 (cloud \:975e\:9001\:4fe1\:5074\:306b\:5012\:3059) *)
            "PrivacyLevel" -> If[NumericQ[pl], N[pl], 1.0]|>]],
      Select[rows, AssociationQ]]];
iSVMDCommonRows[query_String] := iSVMDCommonRows[query, <||>];

(* \:6a2a\:65ad\:691c\:7d22 Grid \:306e mail \:884c\:30af\:30ea\:30c3\:30af\:52d5\:4f5c\:3002
   \:65b9\:91dd (2026-08-29): \:6a2a\:65ad\:691c\:7d22\:304b\:3089\:958b\:3044\:3066\:3082 **\:30e1\:30fc\:30eb\:5c02\:7528\:306e\:8868\:793a\:95a2\:6570\:3092\:4f7f\:3046**\:3002
   \:65e7\:5b9f\:88c5\:306f\:4ef6\:540d/From/Date/URI \:3060\:3051\:306e\:30b9\:30bf\:30d6\:7a93\:3092\:4f5c\:3063\:3066\:304a\:308a\:3001\:672c\:6587\:3082\:8fd4\:4fe1\:30fb\:7ffb\:8a33\:30fb
   \:30a2\:30b8\:30a7\:30f3\:30c0\:64cd\:4f5c\:3082\:7121\:3044\:5225\:7269\:3060\:3063\:305f (rule 106 \:306e core/View \:5206\:96e2\:539f\:5247\:3068\:540c\:3058\:8da3\:65e8\:3067\:3001
   \:4e00\:89a7\:304b\:3089\:306e\:30c9\:30ea\:30eb\:30c0\:30a6\:30f3\:5148\:306f\:5e38\:306b\:6b63\:6e96\:306e\:30e1\:30fc\:30eb UI \:306b\:63c3\:3048\:308b)\:3002
   - \:30bf\:30a4\:30c8\:30eb/\:30b5\:30de\:30ea\:30fc\:30af\:30ea\:30c3\:30af -> SourceVaultMailShowBody (\:2709 \:3068\:540c\:3058\:672c\:6587\:7a93\:3002
     \:8fd4\:4fe1/\:5168\:54e1\:306b\:8fd4\:4fe1/\:7ffb\:8a33\:3057\:3066\:8fd4\:4fe1/\:7ffb\:8a33\:8868\:793a + \:30a2\:30b8\:30a7\:30f3\:30c0\:64cd\:4f5c\:4ed8\:304d)\:3002
   - \:300c\:25b6 \:958b\:304f\:300d -> SourceVaultMailThreadNotebook (\:2630 \:3068\:540c\:3058\:30b9\:30ec\:30c3\:30c9\:7a93)\:3002
   \:3069\:3061\:3089\:3082\:7d22\:5f15\:884c\:306e ShardKey \:304b\:3089**\:5fc5\:8981\:30b7\:30e3\:30fc\:30c9\:3060\:3051\:9045\:5ef6\:30ed\:30fc\:30c9**\:3059\:308b (index-first)\:3002
   \:7d22\:5f15\:306b\:7121\:3044/\:5fa9\:53f7\:3067\:304d\:306a\:3044\:5834\:5408\:306f\:4f4e\:6f0f\:6d29\:30d8\:30c3\:30c0\:3060\:3051\:306e\:7a93\:306b\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af\:3059\:308b\:3002 *)
iSVMDMailInfoWindow[recordId_String, r_Association] :=
  (Quiet @ Check[
     CreateDocument[{
       Cell[ToString @ Lookup[r, "Subject", "(\:4ef6\:540d\:7121\:3057)"], "Subsection"],
       Cell["From: " <> ToString @ Lookup[r, "From", ""], "Text"],
       Cell["Date: " <> ToString @ Lookup[r, "Date", ""] <>
         "    PL: " <> ToString @ Lookup[r, "PrivacyLevel", ""], "Text"],
       Cell["URI: " <> iSVMDMailURI[recordId], "Text"],
       Cell["\:672c\:6587\:3092\:5fa9\:53f7\:3067\:304d\:306a\:304b\:3063\:305f (\:30b7\:30e3\:30fc\:30c9\:672a\:30ed\:30fc\:30c9\:307e\:305f\:306f\:9375\:7121\:3057)\:3002" <>
         "\:5168\:6587\:30fb\:30b5\:30de\:30ea\:30fc\:306f mail \:5c02\:7528 API (SourceVaultMailShowBody / " <>
         "SourceVaultMailSearchSummary \:7b49\:3001\:6a5f\:5bc6\:30e9\:30c3\:30d7\:4ed8) \:3092\:4f7f\:3046\:3002", "Text"]},
       WindowTitle -> "Mail: " <> recordId],
     Null];
   <|"Status" -> "OpenedHeaderOnly", "RecordId" -> recordId|>);

iSVMDShowMailInfo[recordId_String] :=
  Module[{r = SourceVaultMailIndexGet[recordId], sk, snap, res},
    If[! AssociationQ[r],
      Return[<|"Status" -> "NotFound", "RecordId" -> recordId|>]];
    sk = Lookup[r, "ShardKey", Missing[]];
    (* \:5fc5\:8981\:30b7\:30e3\:30fc\:30c9\:3060\:3051\:9045\:5ef6\:30ed\:30fc\:30c9\:3002iSVMDIxEnsureLoaded \:306f\:672c\:30d5\:30a1\:30a4\:30eb\:5f8c\:534a
       (\:540c\:3058 SourceVault`Private` \:6587\:8108) \:3067\:5b9a\:7fa9\:3055\:308c\:308b\:3002
       SourceVaultMailShowBody / SourceVaultMailThreadNotebook \:306f\:5f8c\:7d9a\:306e BeginPackage
       \:30bb\:30af\:30b7\:30e7\:30f3\:3067 ::usage \:5ba3\:8a00\:3055\:308c\:308b\:306e\:3067\:3001**\:3053\:3053\:3067\:306f\:307e\:3060 SourceVault` \:306b\:7121\:3044**\:3002
       \:7121\:4fee\:98fe\:3067\:66f8\:304f\:3068 SourceVault`Private` \:5074\:306e\:5225\:30b7\:30f3\:30dc\:30eb\:304c\:4f5c\:3089\:308c\:3001
       \:30af\:30ea\:30c3\:30af\:3057\:3066\:3082\:4f55\:3082\:8d77\:304d\:306a\:3044 (\:672a\:8a55\:4fa1\:306e\:307e\:307e\:8fd4\:308b) \:306e\:3067\:5fc5\:305a\:6587\:8108\:4fee\:98fe\:3059\:308b\:3002 *)
    snap = Quiet @ Check[iSVMDIxEnsureLoaded[recordId, sk], Missing["LoadFailed"]];
    If[MissingQ[snap], Return[iSVMDMailInfoWindow[recordId, r]]];
    res = Quiet @ Check[SourceVault`SourceVaultMailShowBody[recordId], $Failed];
    If[res === $Failed || res === Null,
      iSVMDMailInfoWindow[recordId, r],
      <|"Status" -> "Opened", "RecordId" -> recordId|>]];

(* \:300c\:25b6 \:958b\:304f\:300d = \:30b9\:30ec\:30c3\:30c9\:5168\:4f53\:306e\:30a2\:30a6\:30c8\:30e9\:30a4\:30f3\:7a93 (\:2630 \:3068\:540c\:7b49) *)
iSVMDShowMailThread[recordId_String] :=
  Module[{r = SourceVaultMailIndexGet[recordId], res},
    If[! AssociationQ[r],
      Return[<|"Status" -> "NotFound", "RecordId" -> recordId|>]];
    res = Quiet @ Check[SourceVault`SourceVaultMailThreadNotebook[r], $Failed];
    If[res === $Failed, iSVMDMailInfoWindow[recordId, r], res]];

(* provider / \:884c\:30a2\:30af\:30b7\:30e7\:30f3\:767b\:9332 (eagle \:3068\:540c\:3058\:67a0\:7d44\:307f\:30fbAssociation \:30ac\:30fc\:30c9\:4ed8\:304d\:3002
   SourceVault.wl \:672a\:30ed\:30fc\:30c9\:306e maildb \:5358\:4f53\:30ed\:30fc\:30c9\:3067\:3082\:843d\:3061\:306a\:3044)\:3002 *)
If[! AssociationQ[$SourceVaultSummaryProviders], $SourceVaultSummaryProviders = <||>];
$SourceVaultSummaryProviders["mail"] = iSVMDCommonRows;
If[! AssociationQ[$iSVRowTitleActions], $iSVRowTitleActions = <||>];
$iSVRowTitleActions["mail"] = iSVMDShowMailInfo;
If[! AssociationQ[$iSVRowOpenActions], $iSVRowOpenActions = <||>];
$iSVRowOpenActions["mail"] = iSVMDShowMailThread;

End[];
EndPackage[];


(* ::Package:: *)
(**)


(* ============================================================
   SourceVault_imap.wl -- IMAP \:65b0\:7740\:53d6\:5f97 + \:6d3e\:751f (PL/\:512a\:5148\:5ea6/\:6982\:8981) \:306e\:5f8c\:51e6\:7406
   This file is encoded in UTF-8.

   \:8a2d\:8a08\:306e\:67f1 (\:30e6\:30fc\:30b6\:30fc\:8981\:671b):
   - \:53d6\:308a\:8fbc\:307f (IMAP) \:3068 \:6d3e\:751f\:51e6\:7406 (\:30ed\:30fc\:30ab\:30eb LLM) \:3092\:5b8c\:5168\:5206\:96e2\:3002
     \:65e2\:5b9a\:3067\:306f\:53d6\:308a\:8fbc\:307f\:6642\:306b LLM \:3092\:56de\:3055\:305a\:9ad8\:901f\:306b\:4fdd\:5b58\:3057\:3001\:6d3e\:751f\:306f\:5f8c\:304b\:3089\:5897\:5206\:30d0\:30c3\:30c1\:3002
   - \:4e2d\:65ad\:8010\:6027: \:30d0\:30c3\:30c1\:306f CheckpointEvery \:4ef6\:3054\:3068\:306b dirty \:30b7\:30e3\:30fc\:30c9\:3092\:4fdd\:5b58\:3002
     \:5f37\:5236\:7d42\:4e86\:3057\:3066\:3082 "Processed" \:6e08\:307f\:306f pending \:306b\:623b\:3089\:305a\:518d\:51e6\:7406\:3055\:308c\:306a\:3044\:3002
   - \:5916\:90e8\:4f9d\:5b58 (IMAP / LLM) \:306f\:6ce8\:5165\:53ef\:80fd ("MessageSource" / "Inferencer")\:3002
     \:65e2\:5b9a\:306f\:5b9f Python imaplib / \:5b9f LM Studio\:3002\:30c6\:30b9\:30c8\:306f fake \:3092\:6ce8\:5165\:3057\:3066 headless \:691c\:8a3c\:3002
   ============================================================ *)

BeginPackage["SourceVault`", {"NBAccess`"}];

SourceVaultMailFetchNew::usage =
  "SourceVaultMailFetchNew[mbox, opts] \:306f IMAP \:304b\:3089\:65b0\:7740\:306e\:307f\:53d6\:5f97\:3057 snapshot \:5316\:3057\:3066 store \:306b\:4fdd\:5b58\:3059\:308b\:3002\:65e2\:5b9a\:306f LLM \:51e6\:7406\:306a\:3057\:3002opts: \"Period\"(\"Latest\"|n\:65e5|{from,to}|\"YYYYMM\"), \"Process\"(\:65e2\:5b9aFalse), \"MessageSource\"(\:65e2\:5b9a=\:5b9fIMAP, \:6ce8\:5165\:53ef), \"Inferencer\", \"Persist\"(\:65e2\:5b9aTrue), \"MaxEmails\"\:3002RecordId \:3067\:65e2\:5b58\:3068\:91cd\:8907\:6392\:9664\:3002 \"Overwrite\" -> True \:306f\:3001\:53d6\:5f97\:3057\:305f\:30e1\:30fc\:30eb\:3067\:65e2\:5b58\:306e\:8a18\:9332\:3082\:66f8\:304d\:76f4\:3059\:3002\"OverwriteFilter\" (\:65e2\:5b9a All) \:306b\:95a2\:6570\:3092\:6e21\:3059\:3068\:3001\:65e2\:5b58\:306e\:8a18\:9332\:306e\:3046\:3061\:305d\:308c\:304c True \:3092\:8fd4\:3059\:30e1\:30fc\:30eb\:3060\:3051\:3092\:66f8\:304d\:76f4\:3059 (\:4e00\:90e8\:306e\:5dee\:51fa\:4eba\:306e\:672c\:6587\:3060\:3051\:3092\:53d6\:308a\:76f4\:3059\:4fee\:5fa9\:7528\:3002\:95a2\:6570\:306f\:53d6\:5f97\:3057\:305f\:8a18\:9332 <|\"from\", \"subject\", \:2026|> \:3092\:53d7\:3051\:53d6\:308b)\:3002\:7d50\:679c\:306e \"BodyDecoding\" \:306f\:3001\:672c\:6587\:306e\:6587\:5b57\:30b3\:30fc\:30c9 (\:5ba3\:8a00 > \:5b9f\:969b\:306b\:4f7f\:3063\:305f\:3082\:306e) \:3054\:3068\:306e\:901a\:6570\:3002\"BodyDecodingStored\" \:306f\:3001\:305d\:306e\:3046\:3061\:66f8\:304d\:8fbc\:3093\:3060\:30e1\:30fc\:30eb\:3060\:3051\:306e\:5185\:8a33\:3002 \"SearchFrom\" -> \"example.jp\" \:306f\:3001\:5dee\:51fa\:4eba\:306b\:305d\:306e\:6587\:5b57\:5217\:3092\:542b\:3080\:30e1\:30fc\:30eb\:3060\:3051\:3092\:30b5\:30fc\:30d0\:3067\:63a2\:3057\:3066\:53d6\:308a\:8fbc\:3080 (\:3042\:308b\:5dee\:51fa\:4eba\:306e\:672c\:6587\:3060\:3051\:3092\:53d6\:308a\:76f4\:3059\:3068\:304d\:3001\:305d\:306e\:6708\:306e\:5168\:90e8\:3092\:8aad\:307e\:305a\:306b\:6e08\:3080\:3002\:4f7f\:3048\:308b\:6587\:5b57\:306f\:82f1\:6570\:5b57\:3068 @ . _ -)\:3002";
SourceVaultMailDerivedPending::usage =
  "SourceVaultMailDerivedPending[opts] \:306f\:30ed\:30fc\:30c9\:6e08\:307f store \:306e\:4e2d\:3067\:6d3e\:751f (PL/\:512a\:5148\:5ea6/\:6982\:8981) \:672a\:51e6\:7406\:306e snapshot \:3092\:8fd4\:3059\:3002opts: \"MBox\"(\:65e2\:5b9a Automatic\:3002\:6587\:5b57\:5217\:3067\:305d\:306e mbox \:306b\:9650\:5b9a), \"DateFrom\"/\"DateTo\"(\:65e2\:5b9a Automatic\:3002DateObject/\:6587\:5b57\:5217/{y,m,d} \:3067\:65e5\:4ed8\:7bc4\:56f2\:306b\:9650\:5b9a\:3001\:65e5\:5358\:4f4d\:5305\:542b)\:3002";
SourceVaultMailBodyProfile::usage =
  "SourceVaultMailBodyProfile[recordId]\:3001[{recordId, \:2026}]\:3001[mbox, period, opts] \:306f\:3001\:4fdd\:5b58\:3055\:308c\:305f\:672c\:6587\:306e\:300c\:5f62\:300d\:3060\:3051\:3092\:8fd4\:3059\:3002\:672c\:6587\:306e\:6587\:5b57\:306f\:8fd4\:3055\:306a\:3044\:3002\:8fd4\:3059\:306e\:306f\:3001\:6587\:5b57\:306e\:7a2e\:985e\:3054\:3068\:306e\:6570 (\"Classes\")\:3001\:884c\:306e\:6570\:30fb\:9577\:3055\:30fb\:7a2e\:985e (\"LineLengths\"\:3001\"LineKinds\": J = \:65e5\:672c\:8a9e\:3001A = ASCII\:3001U = URL\:3001E = \:7a7a\:3001X = \:305d\:306e\:4ed6)\:3001\:5f62\:306e\:30e9\:30d9\:30eb (\"Shape\": Japanese / URLOnly / ASCII / Garbled:<\:76f4\:3057\:65b9> / Suspect:<\:7591\:3044> / Damaged / Empty / OtherScript / BodyUnavailable)\:3001\:624b\:304c\:304b\:308a (\"Hints\")\:3001\:5143\:306b\:623b\:305b\:308b\:6587\:5b57\:5316\:3051\:306e\:76f4\:3057\:65b9\:3068\:305d\:306e\:7d50\:679c\:306e\:6570 (\"Repairs\")\:3001\:6982\:8981\:306e\:72b6\:614b (\"Derived\")\:3002period \:306f \"YYYYMM\" \:306a\:3069 (SourceVaultMailEnsureLoaded \:3068\:540c\:3058)\:3002opts: \"From\"\:30fb\"Subject\" (\:542b\:3080\:6587\:5b57\:5217\:3067\:7d5e\:308b)\:3001\"Limit\" (\:65e2\:5b9a 200)\:3002\:672c\:6587\:304c\:6587\:5b57\:5316\:3051\:3057\:3066\:898b\:3048\:308b\:3068\:304d\:3001\:539f\:56e0\:3092\:672c\:6587\:3092\:898b\:305b\:305a\:306b\:8abf\:3079\:308b\:305f\:3081\:306e\:3082\:306e\:3002\"HighBit\" \:304c\:3042\:308b\:306e\:306f\:30018 \:30d3\:30c3\:30c8\:76ee\:304c\:843d\:3061\:305f\:672c\:6587 (7 \:30d3\:30c3\:30c8\:306e\:6587\:5b57\:3060\:3051\:3067\:5236\:5fa1\:6587\:5b57\:304c\:591a\:3044) \:306e\:5f62\:3092\:3057\:3066\:3044\:308b\:3068\:304d\:3067\:3001UTF-8 \:3068 Shift_JIS \:306e\:305d\:308c\:305e\:308c\:3068\:3057\:3066\:623b\:3057\:305f\:3068\:304d\:306e\:6570 (\:623b\:3063\:305f\:6587\:5b57\:30fb\:4eee\:540d\:30fb\:6f22\:5b57\:30fb\:3069\:3061\:3089\:3068\:3082\:8aad\:3081\:308b\:7b87\:6240\:30fb\:8aac\:660e\:306e\:4ed8\:304b\:306a\:3044\:5236\:5fa1\:6587\:5b57) \:3068\:3001\:63a1\:7528\:3067\:304d\:308b\:65b9 (\"Best\") \:3092\:793a\:3059\:3002";
SourceVaultMailBodyRepair::usage =
  "SourceVaultMailBodyRepair[mbox, period, opts] \:306f\:3001\:5143\:306b\:623b\:305b\:308b\:6587\:5b57\:5316\:3051 (\:9014\:4e2d\:3067\:9055\:3046\:6587\:5b57\:30b3\:30fc\:30c9\:3068\:3057\:3066\:8aad\:307e\:308c\:305f\:672c\:6587) \:3092\:3001\:4fdd\:5b58\:6e08\:307f\:306e\:672c\:6587\:306b\:5f53\:3066\:3066\:76f4\:3059\:3002\:65e2\:5b9a\:306f \"DryRun\" -> True \:3067\:3001\:76f4\:305b\:308b\:4ef6\:6570\:3068\:76f4\:3057\:65b9\:3060\:3051\:3092\:8fd4\:3059 (\:4fdd\:7ba1\:5148\:306f\:5909\:3048\:306a\:3044)\:3002\"DryRun\" -> False \:3067\:672c\:6587\:3092\:66f8\:304d\:76f4\:3059\:3002\:5143\:306e\:672c\:6587\:306f BodyBeforeRepair \:3068\:3057\:3066\:6697\:53f7\:5316\:3057\:305f\:307e\:307e\:8a18\:9332\:306b\:6b8b\:3057\:3001\:6982\:8981\:306f\:4f5c\:308a\:76f4\:3057\:306e\:5bfe\:8c61 (Pending) \:306b\:623b\:3059\:3002\:6982\:8981\:306e\:4f5c\:308a\:76f4\:3057\:306f LLM \:3092\:901a\:6570\:3076\:3093\:547c\:3076\:306e\:3067\:3001\:30d5\:30ed\:30f3\:30c8\:30a8\:30f3\:30c9\:306b\:3064\:306a\:304c\:3063\:305f\:30ab\:30fc\:30cd\:30eb\:3067\:306f ClaudeGenerateMailSummaries[mbox, Infinity, period] \:3067\:5225\:30d7\:30ed\:30bb\:30b9\:306b\:4efb\:305b\:308b (\:7d50\:679c\:306e \"Next\" \:306b\:305d\:306e\:5f0f\:304c\:5165\:308b)\:3002SourceVaultMailAddSummaries \:3092\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3067\:76f4\:63a5\:8a55\:4fa1\:3059\:308b\:3068\:3001\:7d42\:308f\:308b\:307e\:3067\:30d5\:30ed\:30f3\:30c8\:30a8\:30f3\:30c9\:3092\:585e\:3050\:3002opts: \"From\"\:30fb\"Subject\"\:30fb\"Limit\"\:3001\"Repair\" (\:76f4\:3057\:65b9\:306e\:540d\:524d\:3002\:65e2\:5b9a Automatic \:306f\:6700\:521d\:306b\:52b9\:304f\:3082\:306e)\:3002\:76f4\:3057\:65b9\:306e\:540d\:524d\:306f SourceVaultMailBodyProfile \:306e \"Repairs\" \:306b\:51fa\:308b\:30028 \:30d3\:30c3\:30c8\:76ee\:304c\:843d\:3061\:305f\:672c\:6587 (UTF8HighBitStripped\:30fbShiftJISHighBitStripped) \:306f\:3001\:3069\:3061\:3089\:3068\:3082\:8aad\:3081\:308b\:7b87\:6240\:3092 \:3014A|B\:3015\:3001\:8aac\:660e\:306e\:4ed8\:304b\:306a\:3044\:5236\:5fa1\:6587\:5b57\:3092 \:3013 \:3067\:793a\:3059\:3002";
SourceVaultMailDerivedPendingQ::usage =
  "SourceVaultMailDerivedPendingQ[snapshot] \:306f\:6d3e\:751f\:304c\:672a\:51e6\:7406 (\"Pending\") \:306a\:3089 True\:3002";
SourceVaultInferMailDerivedBatch::usage =
  "SourceVaultInferMailDerivedBatch[opts] \:306f\:672a\:51e6\:7406 snapshot \:306e\:6d3e\:751f\:3092\:30ed\:30fc\:30ab\:30eb LLM \:3067\:5897\:5206\:751f\:6210\:3057 in-place \:66f4\:65b0\:3059\:308b\:3002\:4e2d\:65ad\:8010\:6027 (CheckpointEvery \:4ef6\:3054\:3068\:306b\:4fdd\:5b58)\:3002\:7279\:5b9a mbox \:306e\:6307\:5b9a\:671f\:9593\:30e1\:30fc\:30eb\:306b\:30b5\:30de\:30ea\:30fc\:3092\:4ed8\:3051\:308b\:7528\:9014\:306f SourceVaultMailAddSummaries[mbox, period] \:304c\:6b63\:6e96 (EnsureLoaded \:3092\:5185\:5305\:3057\:5916\:90e8\:30b8\:30e7\:30d6\:3067\:3082\:81ea\:5df1\:5b8c\:7d50)\:3002opts: \"MBox\"(\:65e2\:5b9a Automatic\:3002\:6587\:5b57\:5217\:3092\:4e0e\:3048\:308b\:3068\:5bfe\:8c61 snapshot \:3092\:305d\:306e mbox \:306b\:9650\:5b9a\:3002Automatic=\:30ed\:30fc\:30c9\:6e08\:307f\:5168 mbox), \"Limit\"(\:65e2\:5b9a50\:3001\:30d5\:30a3\:30eb\:30bf\:5f8c\:306e\:4ef6\:6570\:4e0a\:9650\:3002\:7bc4\:56f2\:5185\:3059\:3079\:3066\:306a\:3089 Infinity), \"DateFrom\"/\"DateTo\"(\:65e2\:5b9a Automatic\:3002DateObject/\:6587\:5b57\:5217/{y,m,d} \:3067\:5bfe\:8c61\:30e1\:30fc\:30eb\:3092\:65e5\:4ed8\:7bc4\:56f2\:306b\:9650\:5b9a\:3001\:65e5\:5358\:4f4d\:5305\:542b), \"Refresh\"(\:65e2\:5b9a None=Pending \:306e\:307f\:3002\"MissingCategory\"=Category \:672a\:751f\:6210\:306e\:51e6\:7406\:6e08\:307f\:65e7 snapshot \:3082\:518d\:51e6\:7406, All=\:5168\:4ef6\:518d\:51e6\:7406, \"Ungrounded\"=\:4fdd\:5b58\:6e08\:307f\:30b5\:30de\:30ea\:30fc\:304c\:63a5\:5730\:5224\:5b9a (SourceVaultMailDerivedGroundingCheck) \:306b\:843d\:3061\:308b\:51e6\:7406\:6e08\:307f\:3092\:518d\:51e6\:7406 (\:3053\:306e\:30e2\:30fc\:30c9\:3067\:306f MBox/DateFrom/DateTo \:3092\:5148\:306b\:9069\:7528), Function=\:8ff0\:8a9e\:306b\:4e00\:81f4\:3059\:308b snapshot \:3092\:518d\:51e6\:7406\:3002\:4f8b: \"Refresh\"->Function[s, StringContainsQ[ToString@s[\"MailMetadataPublic\"][\"Subject\"], \"Cerezo\"]]), \"Inferencer\"(\:65e2\:5b9a=\:5b9fLLM, \:6ce8\:5165\:53ef), \"CheckpointEvery\"(\:65e2\:5b9a20), \"Persist\"(\:65e2\:5b9aTrue)\:3002\:623b\:308a\:5024\:306b FailedGrounding(\:672a\:63a5\:5730\:3067\:4fdd\:5b58\:3057\:306a\:304b\:3063\:305f\:4ef6\:6570) / GroundingRejected(\:8a66\:884c\:4e0a\:9650\:3067\:9589\:3058\:305f\:4ef6\:6570) \:3092\:542b\:3080\:3002";
SourceVaultMailInferDerived::usage =
  "SourceVaultMailInferDerived[mailspec] \:306f mailspec(date/subject/from/to/cc/body)\:304b\:3089\:30ed\:30fc\:30ab\:30eb LLM \:3067 <|WorkRequest, PrivacyLevel, Category, Deadline, Summary, Status|> \:3092\:8fd4\:3059(\:512a\:5148\:5ea6\:306f\:69cb\:9020\:7684\:306b\:5225\:8a08\:7b97)\:3002Category \:306f $SourceVaultMailCategories \:306e\:30c8\:30fc\:30af\:30f3\:3001Deadline \:306f ISO \:6587\:5b57\:5217\:307e\:305f\:306f Missing[\"None\"]\:3002";
SourceVaultMailAddSummaries::usage =
  "SourceVaultMailAddSummaries[mbox_String, period_:\"Latest\", opts] \:306f mbox \:306e\:6307\:5b9a\:671f\:9593\:306e\:30e1\:30fc\:30eb\:3092 SourceVaultMailEnsureLoaded \:3067\:30ed\:30fc\:30c9\:3057\:3066\:304b\:3089\:3001\:305d\:306e mbox \:306e\:672a\:51e6\:7406 snapshot \:306e\:6d3e\:751f(\:6982\:8981/\:30ab\:30c6\:30b4\:30ea/\:512a\:5148\:5ea6/\:3006\:5207)\:3092 SourceVaultInferMailDerivedBatch \:3067\:4e00\:62ec\:751f\:6210\:30fb\:4fdd\:5b58\:3059\:308b\:3002\:300c<mbox>\:306e\:65b0\:7740\:30e1\:30fc\:30eb\:306b\:30b5\:30de\:30ea\:30fc\:3092\:8ffd\:52a0\:300d\:306e\:6b63\:6e96\:30a8\:30f3\:30c8\:30ea\:30dd\:30a4\:30f3\:30c8(EnsureLoaded \:3068\:30d0\:30c3\:30c1\:30921\:95a2\:6570\:306b\:5185\:5305\:3059\:308b\:306e\:3067\:3001\:5916\:90e8 WolframScript \:30b8\:30e7\:30d6\:3078\:9000\:907f\:3055\:308c\:3066\:3082\:30ed\:30fc\:30c9\:304b\:3089\:81ea\:5df1\:5b8c\:7d50\:3057\:3001\:7a7a\:30b9\:30c8\:30a2\:30670\:4ef6\:51e6\:7406\:306b\:306a\:308b\:5931\:6557\:3092\:9632\:3050)\:3002opts: \"Limit\"(\:65e2\:5b9a Infinity=\:65b0\:7740\:5168\:4ef6), \"Persist\"(\:65e2\:5b9a True), \"Refresh\"(\:65e2\:5b9a None=\:672a\:51e6\:7406\:306e\:307f\:3002\"MissingCategory\"=\:5206\:985e\:304c\:672a\:751f\:6210\:306e\:51e6\:7406\:6e08\:307f\:3082\:518d\:63a8\:8ad6\:3001\"Ungrounded\"=\:4fdd\:5b58\:6e08\:307f\:30b5\:30de\:30ea\:30fc\:304c\:305d\:306e\:30e1\:30fc\:30eb\:306b\:63a5\:5730\:3057\:3066\:3044\:306a\:3044\:51e6\:7406\:6e08\:307f\:3092\:518d\:63a8\:8ad6\:3001All=\:5168\:4ef6), \"DateFrom\"/\"DateTo\"(\:65e2\:5b9a Automatic=\:671f\:9593\:3067\:7d5e\:3089\:306a\:3044)\:3002\:8fd4\:308a\:5024 <|Status, MBox, Period, Loaded, Batch|>\:3002 \"RepairBodiesFrom\" -> \"example.jp\" \:3092\:4ed8\:3051\:308b\:3068\:3001\:8981\:7d04\:306e\:524d\:306b\:3001\:305d\:306e\:5dee\:51fa\:4eba\:306e\:671f\:9593\:5185\:306e\:30e1\:30fc\:30eb\:306e\:3046\:3061 8 \:30d3\:30c3\:30c8\:76ee\:304c\:843d\:3061\:305f\:672c\:6587\:3092\:623b\:3059 (SourceVaultMailBodyRepair \:3068\:540c\:3058\:3002\:7d50\:679c\:306e \"Repair\" \:306b\:4ef6\:6570)\:3002\"Limit\" -> 0 \:306a\:3089\:672c\:6587\:306e\:4fee\:5fa9\:3060\:3051\:3092\:884c\:3046\:3002ClaudeGenerateMailSummaries[mbox, n, period, \"RepairBodiesFrom\" -> ...] \:3067\:3001\:4fee\:5fa9\:3068\:8981\:7d04\:306e\:4e21\:65b9\:304c\:5225\:30d7\:30ed\:30bb\:30b9\:3067\:8d70\:308b\:3002";
SourceVaultRegisterMailspecEnricher::usage =
  "SourceVaultRegisterMailspecEnricher[name, f] \:306f\:6d3e\:751f(\:30b5\:30de\:30ea\:30fc\:4f5c\:6210)\:6642\:306b LLM \:3078\:6e21\:3059 mailspec \:3092\:62e1\:5f35\:3059\:308b enricher \:3092\:767b\:9332\:3059\:308b(Cerezo.wl \:7b49\:306e\:62e1\:5f35\:7528)\:3002f[mailspec, snapshot] \:304c\:5909\:66f4\:5f8c\:306e mailspec(Association)\:3092\:8fd4\:3059\:3068\:305d\:308c\:304c LLM \:5165\:529b\:306b\:4f7f\:308f\:308c\:3001Derived.DerivedEnrichment \:306b\:540d\:524d\:304c\:8a18\:9332\:3055\:308c\:308b\:3002\:975e\:8a72\:5f53/\:5931\:6557\:6642\:306f mailspec \:3092\:305d\:306e\:307e\:307e\:8fd4\:3059\:3002\:53d6\:308a\:8fbc\:307f\:30fb\:4fdd\:5b58\:30ec\:30b3\:30fc\:30c9\:5f62\:5f0f\:306b\:306f\:5f71\:97ff\:305b\:305a\:3001\:672a\:767b\:9332\:306a\:3089\:5b8c\:5168\:7d20\:901a\:3057\:3002";
SourceVaultUnregisterMailspecEnricher::usage =
  "SourceVaultUnregisterMailspecEnricher[name] \:306f mailspec enricher \:306e\:767b\:9332\:3092\:89e3\:9664\:3059\:308b\:3002";
SourceVaultMailspecEnrichers::usage =
  "SourceVaultMailspecEnrichers[] \:306f\:767b\:9332\:6e08\:307f mailspec enricher \:540d\:306e\:30ea\:30b9\:30c8\:3092\:8fd4\:3059\:3002";
SourceVaultRegisterPostFetchHook::usage =
  "SourceVaultRegisterPostFetchHook[name, f] \:306f SourceVaultMailFetchNew \:306e\:53d6\:308a\:8fbc\:307f\:5b8c\:4e86\:6642\:306b\:547c\:3076\:30d5\:30c3\:30af f[mbox, fetchResult] \:3092\:767b\:9332\:3059\:308b\:3002" <>
  "\:53d6\:308a\:8fbc\:307f\:5f8c\:306e\:6d3e\:751f(mining \:306e\:8457\:8005\:62bd\:51fa\:306a\:3069)\:3092 maildb \:306b\:4f9d\:5b58\:3055\:305b\:305a\:306b\:7d50\:7dda\:3059\:308b\:62e1\:5f35\:70b9\:3002\:30d5\:30c3\:30af\:306e\:5931\:6557\:306f fetch \:3092\:58ca\:3055\:306a\:3044\:3002\:672a\:767b\:9332\:306a\:3089\:5b8c\:5168\:7d20\:901a\:3057\:3002";
SourceVaultUnregisterPostFetchHook::usage =
  "SourceVaultUnregisterPostFetchHook[name] \:306f post-fetch \:30d5\:30c3\:30af\:306e\:767b\:9332\:3092\:89e3\:9664\:3059\:308b\:3002";
SourceVaultPostFetchHooks::usage =
  "SourceVaultPostFetchHooks[] \:306f\:767b\:9332\:6e08\:307f post-fetch \:30d5\:30c3\:30af\:540d\:306e\:30ea\:30b9\:30c8\:3092\:8fd4\:3059\:3002";
SourceVaultMailComputePriority::usage =
  "SourceVaultMailComputePriority[snapshot, workRequest, category] \:306f\:69cb\:9020\:30b7\:30b0\:30ca\:30eb(\:9001\:4fe1\:8005\:30b0\:30eb\:30fc\:30d7\:91cd\:307f + To/Cc \:4f4d\:7f6e + ML\:5224\:5b9a + LLM \:4f9d\:983c\:5ea6 + LLM \:30ab\:30c6\:30b4\:30ea)\:304b\:3089\:91cd\:8981\:5ea6 0.0-1.0 \:3092\:6c7a\:5b9a\:7684\:306b\:8a08\:7b97\:3059\:308b\:3002category \:304c \"Notice\"(\:901a\:77e5\:30fb\:4e00\:6589\:914d\:4fe1\:30fb\:5e83\:544a)\:306a\:3089 -0.30 \:6e1b\:70b9\:3002<|Priority, Components|> \:3092\:8fd4\:3059\:3002";
SourceVaultMailRecipientPrivacyFloor::usage =
  "SourceVaultMailRecipientPrivacyFloor[snapshot] returns the deterministic lower bound on PrivacyLevel from the recipients: $SourceVaultMailPersonalPrivacyFloor for a non-bulk mail addressed to the owner with few recipients, otherwise 0.";
SourceVaultMailExplainPriority::usage =
  "SourceVaultMailExplainPriority[snapshot] \:306f snapshot \:306e\:4fdd\:5b58\:6e08\:307f WorkRequest/Category \:3092\:4f7f\:3063\:3066\:91cd\:8981\:5ea6\:306e\:5185\:8a33(Components)\:3092\:8fd4\:3059\:3002";
SourceVaultMailRecomputePriorities::usage =
  "SourceVaultMailRecomputePriorities[opts] \:306f\:30ed\:30fc\:30c9\:6e08\:307f snapshot \:306e\:3046\:3061\:69cb\:9020\:8a08\:7b97\:6e08\:307f (PriorityComponents \:3042\:308a) \:306e\:3082\:306e\:306b\:3064\:3044\:3066\:3001\:4fdd\:5b58\:6e08\:307f WorkRequest/Category \:304b\:3089 Priority \:3092 LLM \:306a\:3057\:3067\:518d\:8a08\:7b97\:3057 in-place \:66f4\:65b0\:3059\:308b\:3002\:512a\:5148\:5ea6\:5f0f\:306e\:5909\:66f4\:3092\:65e2\:51e6\:7406\:30e1\:30fc\:30eb\:3078\:53cd\:6620\:3059\:308b\:305f\:3081\:306b\:4f7f\:3046 (legacy maildb \:7531\:6765\:306e Priority \:306f\:89e6\:3089\:306a\:3044)\:3002opts: \"Persist\"(\:65e2\:5b9aTrue)\:3002";
SourceVaultSetPriorityGroupWeight::usage =
  "SourceVaultSetPriorityGroupWeight[group, weight] \:306f\:30b0\:30eb\:30fc\:30d7\:306e\:91cd\:307f(0.0-1.0)\:3092\:767b\:9332\:3057 vault config \:306b\:4fdd\:5b58\:3059\:308b\:3002\:5b9f\:4f53\:306e Group \:304c\:3053\:308c\:306b\:89e3\:6c7a\:3055\:308c\:308b\:3002";
SourceVaultPriorityGroupWeights::usage = "SourceVaultPriorityGroupWeights[] \:306f\:767b\:9332\:6e08\:307f\:30b0\:30eb\:30fc\:30d7\:91cd\:307f\:3092\:8fd4\:3059\:3002";
SourceVaultGroupWeightFor::usage = "SourceVaultGroupWeightFor[group] \:306f\:30b0\:30eb\:30fc\:30d7\:306e\:91cd\:307f\:3092\:8fd4\:3059\:3002\:7121\:3051\:308c\:3070 Missing\:3002";
SourceVaultPriorityGroupsLoad::usage = "SourceVaultPriorityGroupsLoad[] \:306f\:30b0\:30eb\:30fc\:30d7\:91cd\:307f config \:3092\:8aad\:307f\:8fbc\:3080\:3002";
SourceVaultRegisterMailAccount::usage =
  "SourceVaultRegisterMailAccount[<|\"MBox\",\"User\",\"Email\",\"CredKey\",\"Server\",\"Port\"|>, opts] \:306f IMAP \:30a2\:30ab\:30a6\:30f3\:30c8\:8a2d\:5b9a\:3092\:767b\:9332\:3057 vault config \:306b\:4fdd\:5b58\:3059\:308b\:3002\:30d1\:30b9\:30ef\:30fc\:30c9\:306f\:4fdd\:5b58\:305b\:305a CredKey(SystemCredential \:540d)\:306e\:307f\:3002\:540c\:4e00 MBox \:306f\:4e0a\:66f8\:304d\:3002NBRegisterTrustedLocalServer \:3068\:540c\:69d8\:3001\:79c1\:7684\:30c7\:30fc\:30bf\:306f\:30bd\:30fc\:30b9\:306b\:7f6e\:304b\:305a\:3053\:3053\:3067\:767b\:9332\:3059\:308b\:3002";
SourceVaultMailAccounts::usage = "SourceVaultMailAccounts[] \:306f\:767b\:9332\:6e08\:307f IMAP \:30a2\:30ab\:30a6\:30f3\:30c8\:8a2d\:5b9a\:3092 Dataset \:3067\:8fd4\:3059(\:30d1\:30b9\:30ef\:30fc\:30c9\:306f\:542b\:307e\:306a\:3044)\:3002";
SourceVaultGetMailAccount::usage = "SourceVaultGetMailAccount[mbox] \:306f\:767b\:9332\:6e08\:307f\:30a2\:30ab\:30a6\:30f3\:30c8\:8a2d\:5b9a\:3092\:8fd4\:3059\:3002\:7121\:3051\:308c\:3070 Missing\:3002";
SourceVaultRemoveMailAccount::usage = "SourceVaultRemoveMailAccount[mbox] \:306f\:767b\:9332\:3092\:524a\:9664\:3059\:308b\:3002";
SourceVaultMailAccountsLoad::usage = "SourceVaultMailAccountsLoad[] \:306f vault config \:304b\:3089\:30a2\:30ab\:30a6\:30f3\:30c8\:8a2d\:5b9a\:3092\:8aad\:307f\:8fbc\:3080\:3002";
$SourceVaultMailDefaultMBox::usage = "$SourceVaultMailDefaultMBox \:306f\:3001\:30e1\:30fc\:30eb\:30dc\:30c3\:30af\:30b9\:3092\:540d\:6307\:3057\:3057\:306a\:3044\:64cd\:4f5c (Routine Work \:30d1\:30ec\:30c3\:30c8\:306e\:300c\:65b0\:7740\:30e1\:30fc\:30eb\:300d\:306a\:3069) \:304c\:4f7f\:3046\:65e2\:5b9a\:306e\:30e1\:30fc\:30eb\:30dc\:30c3\:30af\:30b9\:3002\:5024\:306f SourceVaultRegisterMailAccount \:3067\:767b\:9332\:3057\:305f IMAP \:30a2\:30ab\:30a6\:30f3\:30c8\:306e\:540d\:524d (\"MBox\")\:3002\:65e2\:5b9a\:306f Automatic \:3067\:3001SourceVaultMailDefaultMBox[] \:304c\:6240\:6709\:8005\:306e\:8a2d\:5b9a\:304b\:3089\:6c7a\:3081\:308b\:3002\:6587\:5b57\:5217\:3092\:5165\:308c\:308b\:3068\:3001\:305d\:308c\:3092\:4f7f\:3046\:3002";
SourceVaultMailDefaultMBox::usage = "SourceVaultMailDefaultMBox[] \:306f\:65e2\:5b9a\:306e\:30e1\:30fc\:30eb\:30dc\:30c3\:30af\:30b9\:306e\:540d\:524d\:3092\:8fd4\:3059\:3002\:9806\:306b\:3001$SourceVaultMailDefaultMBox \:304c\:6587\:5b57\:5217\:306a\:3089\:305d\:308c\:3001\:6240\:6709\:8005\:306e\:30a8\:30f3\:30c6\:30a3\:30c6\:30a3\:306e \"PrimaryMBox\" (SourceVaultUpdateEntity[1, <|\"PrimaryMBox\" -> \:540d\:524d|>] \:3067\:767b\:9332)\:3001\:767b\:9332\:6e08\:307f\:306e IMAP \:30a2\:30ab\:30a6\:30f3\:30c8\:306e\:6700\:521d\:306e 1 \:3064\:3002\:3069\:308c\:3082\:7121\:3051\:308c\:3070 Missing[\"NoDefaultMBox\"]\:3002SourceVaultMailDefaultMBox[x] \:306f\:3001x \:304c\:7a7a\:3067\:306a\:3044\:6587\:5b57\:5217\:306a\:3089 x\:3001Automatic \:306a\:3089 SourceVaultMailDefaultMBox[] \:3092\:8fd4\:3059\:3002";
$SourceVaultMailSourceProviders::usage =
  "$SourceVaultMailSourceProviders is the fetch-source provider registry: \
AuthMethod string -> Function[{mbox, srcOpts}, records]. When a registered \
account carries a matching \"AuthMethod\" key, SourceVaultMailFetchNew uses \
that provider as its default MessageSource; accounts without AuthMethod (or \
with no registered provider) keep the Python imaplib source unchanged. \
SourceVault_mailgraph.wl registers \"Graph\" (Microsoft 365 / Exchange Online \
via the Microsoft Graph API) here.";
$SourceVaultMailConfigRoot::usage = "IMAP \:30a2\:30ab\:30a6\:30f3\:30c8\:8a2d\:5b9a\:306e\:4fdd\:5b58\:30eb\:30fc\:30c8(\:65e2\:5b9a PrivateVault/config)\:3002\:30c6\:30b9\:30c8\:3067\:4e0a\:66f8\:304d\:53ef\:3002";
$SourceVaultMailDerivedAdjuster::usage =
  "$SourceVaultMailDerivedAdjuster is the classification-feedback seam (rule 11 \
weak binding): None (default) or a Function[{snapshot, derived}, derived2] that \
is applied to the derived association right after inference and right after a \
priority recomputation, BEFORE Derived.UserOverride is enforced. \
SourceVault_mailfeedback.wl registers itself here so user corrections \
(rules + learned posterior) shape future classification; maildb needs nothing \
from it and behaves exactly as before when it is absent.";
SourceVaultMailDerivedGroundingCheck::usage =
  "SourceVaultMailDerivedGroundingCheck[snapshot] / [mailspec, summary] \:306f\:6d3e\:751f\:30b5\:30de\:30ea\:30fc\:304c\:305d\:306e\:30e1\:30fc\:30eb\:81ea\:8eab(subject/from/to/cc/body)\:306b\:63a5\:5730\:3057\:3066\:3044\:308b\:304b\:3092\:6c7a\:5b9a\:8ad6\:7684\:306b\:5224\:5b9a\:3059\:308b\:3002<|Grounded, Score(\:30a2\:30f3\:30ab\:30fc\:8a9e\:306e\:5b9f\:6587\:4e2d\:51fa\:73fe\:7387), Found, Total, HeaderHit, LatinHits, ForeignAnchors(\:672c\:6587\:306b\:7121\:3044 6 \:5b57\:4ee5\:4e0a\:306e\:82f1\:5b57\:56fa\:6709\:540d\:8a5e=\:90e8\:5206\:6df7\:5165\:306e\:5146\:5019), Suspect, Reason|>\:30022026-08-19 \:306e LM Studio KV/prompt cache \:6df7\:5165 (Coursera \:306e\:30b5\:30de\:30ea\:30fc\:304c SIG26 \:30e1\:30fc\:30eb\:306e\:5185\:5bb9\:306b\:306a\:3063\:305f) \:3092\:691c\:51fa\:3059\:308b\:305f\:3081\:306e\:66f8\:304d\:8fbc\:307f\:95a2\:6240\:3002";
SourceVaultMailUngroundedDerived::usage =
  "SourceVaultMailUngroundedDerived[opts] \:306f\:51e6\:7406\:6e08\:307f snapshot \:306e\:3046\:3061\:4fdd\:5b58\:6e08\:307f\:30b5\:30de\:30ea\:30fc\:304c\:63a5\:5730\:5224\:5b9a\:306b\:843d\:3061\:308b\:3082\:306e (\:7a7a\:30b5\:30de\:30ea\:30fc / Rejected / \:4ed6\:30e1\:30fc\:30eb\:306e\:5185\:5bb9 / Suspect=\:672c\:6587\:306b\:7121\:3044\:56fa\:6709\:540d\:8a5e\:3092\:542b\:3080) \:3092\:8fd4\:3059\:3002opts: \"MBox\", \"DateFrom\", \"DateTo\"\:3002\:518d\:63a8\:8ad6\:306f SourceVaultMailAddSummaries[mbox, period, \"Refresh\" -> \"Ungrounded\"]\:3002";
$SourceVaultMailLLMFreshContext::usage =
  "$SourceVaultMailLLMFreshContext (\:65e2\:5b9a True) \:306f\:30e1\:30fc\:30eb\:6d3e\:751f\:306e LM Studio \:8981\:6c42\:306e\:5148\:982d\:306b\:6bce\:56de\:7570\:306a\:308b request-id \:884c\:3092\:7f6e\:304d cache_prompt:false \:3092\:4ed8\:3051\:3066\:3001\:30b5\:30fc\:30d0\:5074\:306e prompt cache (LCP \:985e\:4f3c\:5ea6\:306b\:3088\:308b slot \:518d\:5229\:7528) \:3092\:56de\:907f\:3059\:308b\:3002False \:3067\:5f93\:6765\:52d5\:4f5c\:3002";
$SourceVaultMailGroundingGate::usage =
  "$SourceVaultMailGroundingGate (\:65e2\:5b9a True) \:306f SourceVaultMailInferDerived \:306e\:51fa\:529b\:3092\:63a5\:5730\:5224\:5b9a\:306b\:304b\:3051\:3001\:672a\:63a5\:5730\:306a\:3089 1 \:56de\:518d\:8a66\:884c\:3057\:3001\:305d\:308c\:3067\:3082\:672a\:63a5\:5730\:306a\:3089 Status Error / Reason UngroundedOutput \:3092\:8fd4\:3059 (\:4fdd\:5b58\:3057\:306a\:3044)\:3002";
$SourceVaultMailGroundingMinRatio::usage =
  "$SourceVaultMailGroundingMinRatio (\:65e2\:5b9a 0.15) \:306f\:63a5\:5730\:5224\:5b9a\:306e\:30a2\:30f3\:30ab\:30fc\:8a9e\:51fa\:73fe\:7387\:306e\:4e0b\:9650\:3002\:4ef6\:540d/\:5dee\:51fa\:4eba\:306b 5 \:6587\:5b57\:4ee5\:4e0a\:306e\:82f1\:5b57\:30a2\:30f3\:30ab\:30fc\:304c\:5f53\:305f\:308c\:3070\:6bd4\:7387\:306b\:95a2\:4fc2\:306a\:304f\:63a5\:5730\:3068\:3059\:308b\:3002";
$SourceVaultMailLLMNoThinkPrefill::usage =
  "$SourceVaultMailLLMNoThinkPrefill (\:65e2\:5b9a Automatic) \:306f\:30e1\:30fc\:30eb\:6d3e\:751f\:306e LM Studio \:8981\:6c42\:3092 /v1/completions + ChatML \:975e\:601d\:8003 prefill (<think>\n\n</think>) \:3067\:9001\:308b\:304b\:3002Automatic=\:7b54\:3048\:308b\:30e2\:30c7\:30eb\:304c Qwen \:7cfb\:306e\:3068\:304d\:3060\:3051\:4f7f\:3046 (\:307b\:304b\:306e\:30e2\:30c7\:30eb\:306f chat + \:547c\:3073\:51fa\:3057\:30d7\:30ed\:30d5\:30a1\:30a4\:30eb) / True=\:5e38\:306b / False=\:5f93\:6765\:306e chat \:7d4c\:8def\:3002\:63a8\:8ad6 1000-5000 token \:3092\:7701\:3044\:3066 1 \:901a\:6570\:5341\:79d2\:306b\:3059\:308b\:3002completions \:304c\:5931\:6557/\:66f8\:5f0f\:5916\:306a\:3089 chat \:306b\:81ea\:52d5\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af\:3002";
$SourceVaultMailLLMMaxTokens::usage =
  "$SourceVaultMailLLMMaxTokens (\:65e2\:5b9a 512) \:306f prefill \:7d4c\:8def (/v1/completions) \:306e max_tokens\:3002";
$SourceVaultMailLLMPromptTokenBudget::usage =
  "$SourceVaultMailLLMPromptTokenBudget (\:65e2\:5b9a 4000) \:306f\:30e1\:30fc\:30eb\:6d3e\:751f\:306e LLM \:30d7\:30ed\:30f3\:30d7\:30c8\:5168\:4f53 (\:6307\:793a+\:30d8\:30c3\:30c0+\:672c\:6587) \:306e\:63a8\:5b9a\:30c8\:30fc\:30af\:30f3\:4e0a\:9650\:3002\:8d85\:904e\:5206\:306f\:672c\:6587\:672b\:5c3e\:3092\:5207\:308b\:3002LM Studio (llama.cpp) \:306e\:8a55\:4fa1\:30d0\:30c3\:30c1\:30b5\:30a4\:30ba (n_batch=2048) \:3092\:8d85\:3048\:308b\:30d7\:30ed\:30f3\:30d7\:30c8\:306f qwen35 \:7cfb\:30cf\:30a4\:30d6\:30ea\:30c3\:30c9\:30e2\:30c7\:30eb\:3067\:524d\:306e\:8981\:6c42\:306e\:5185\:5bb9\:3092\:7b54\:3048\:308b (2026-08-19 \:5b9f\:6e2c: 2118 \:307e\:3067\:6b63\:5e38 / 2197 \:4ee5\:4e0a\:6df7\:5165)\:3002\:30b5\:30fc\:30d0\:5074\:3067 n_batch \:3092\:4e0a\:3052\:305f\:3089\:5408\:308f\:305b\:3066\:4e0a\:3052\:308b\:3002";
$SourceVaultMailLLMPromptTokenHardMax::usage =
  "$SourceVaultMailLLMPromptTokenHardMax (\:65e2\:5b9a 4500) \:306f\:30b5\:30fc\:30d0\:304c\:5831\:544a\:3057\:305f prompt_tokens \:306e\:4e0a\:9650\:3002\:8d85\:3048\:305f\:8981\:6c42\:306e\:7b54\:3048\:306f\:6368\:3066\:3001\:672c\:6587\:3092\:6bd4\:4f8b\:7e2e\:5c0f\:3057\:3066 1 \:56de\:3060\:3051\:9001\:308a\:76f4\:3059 (\:63a8\:5b9a\:5668\:306e\:8aa4\:5dee\:5bfe\:7b56)\:3002";
$SourceVaultMailLLMReanchor::usage =
  "$SourceVaultMailLLMReanchor (\:65e2\:5b9a False) \:306f\:30e1\:30fc\:30eb\:6d3e\:751f\:30d7\:30ed\:30f3\:30d7\:30c8\:306e\:672b\:5c3e\:306b\:300c\:3053\:306e\:30e1\:30fc\:30eb\:306e\:4ef6\:540d\:30fb\:5dee\:51fa\:4eba\:3092\:518d\:78ba\:8a8d\:3057\:3001\:4ed6\:306e\:30e1\:30fc\:30eb\:3092\:6df7\:305c\:308b\:306a\:300d\:884c\:3092\:4ed8\:3051\:308b\:3002LM Studio (qwen35 \:30cf\:30a4\:30d6\:30ea\:30c3\:30c9) \:304c\:524d\:8981\:6c42\:306e\:72b6\:614b\:3067\:7b54\:3048\:308b\:6df7\:5165\:3092 recency \:3067\:6291\:3048\:308b (2026-08-19 \:5b9f\:6e2c 24/24 \:6b63\:7b54; \:7121\:3057\:3060\:3068\:9577\:6587\:306f\:6df7\:5165)\:3002";
$SourceVaultMailLLMBodyMaxChars::usage =
  "$SourceVaultMailLLMBodyMaxChars (\:65e2\:5b9a 12000) \:306f\:30e1\:30fc\:30eb\:6d3e\:751f\:306e LLM \:30d7\:30ed\:30f3\:30d7\:30c8\:306b\:5165\:308c\:308b\:672c\:6587\:306e\:4e0a\:9650\:6587\:5b57\:6570 (\:8d85\:904e\:5206\:306f\:7701\:7565\:30de\:30fc\:30ab\:30fc)\:3002\:4e0d\:53ef\:8996\:6587\:5b57 (\\p{Cf}/U+034F) \:9664\:53bb\:30fb\:7a7a\:767d\:5727\:7e2e\:5f8c\:306b\:9069\:7528\:3002\:4fdd\:5b58 body \:306f\:4e0d\:5909\:3002";
$SourceVaultMailLLMURLTailChars::usage =
  "$SourceVaultMailLLMURLTailChars (\:65e2\:5b9a 32) \:306f LLM \:30d7\:30ed\:30f3\:30d7\:30c8\:5185\:306e URL \:3092 (scheme \:3092\:9664\:304d) \:5148\:982d\:4f55\:6587\:5b57\:6b8b\:3057\:3066\:6b8b\:308a (24 \:6587\:5b57\:4ee5\:4e0a\:306e\:30c8\:30e9\:30c3\:30ad\:30f3\:30b0\:5c3e\:90e8) \:3092 \[Ellipsis] \:306b\:7f6e\:63db\:3059\:308b\:304b\:30020 \:3067\:7121\:52b9\:3002";
$SourceVaultMailInferMaxAttempts::usage =
  "$SourceVaultMailInferMaxAttempts (\:65e2\:5b9a 3) \:306f SourceVaultMailInferDerived \:304c\:672a\:63a5\:5730\:306e\:7b54\:3048\:306b\:5bfe\:3057\:3066\:540c\:4e00\:547c\:3073\:51fa\:3057\:5185\:3067\:8a66\:3059 LLM \:547c\:3073\:51fa\:3057\:56de\:6570\:306e\:4e0a\:9650 (LM Studio \:5074\:306e\:6df7\:5165\:306f\:78ba\:7387\:7684\:306a\:306e\:3067\:518d\:8a66\:884c\:304c\:52b9\:304f)\:3002";
$SourceVaultMailDerivedMaxAttempts::usage =
  "$SourceVaultMailDerivedMaxAttempts (\:65e2\:5b9a 6) \:306f\:672a\:63a5\:5730\:3067\:5931\:6557\:3057\:305f snapshot \:3092\:518d\:8a66\:884c\:3059\:308b\:56de\:6570\:306e\:4e0a\:9650\:3002\:5230\:9054\:3059\:308b\:3068 Summary \:7a7a\:30fbDerivedGrounding \"Rejected\" \:3067 Processed \:306b\:9589\:3058\:3001\:5374\:4e0b\:3057\:305f\:6587\:9762\:306f Derived.DerivedRejected \:306b\:6b8b\:308b\:3002";

Begin["`Private`"];

(* \:30a2\:30ab\:30a6\:30f3\:30c8\:8a2d\:5b9a\:306f\:7a7a\:3067\:521d\:671f\:5316\:3057\:3001SourceVaultRegisterMailAccount \:3067\:767b\:9332 -> vault config
   \:3078\:6c38\:7d9a\:5316\:3059\:308b\:3002\:79c1\:7684\:30ed\:30b0\:30a4\:30f3\:306f\:30bd\:30fc\:30b9\:30b3\:30fc\:30c9\:306b\:30cf\:30fc\:30c9\:30b3\:30fc\:30c9\:3057\:306a\:3044\:3002 *)
If[! AssociationQ[$iSVMDMailAccounts], $iSVMDMailAccounts = <||>];
If[! ValueQ[$iSVMDMailAccountsLoaded], $iSVMDMailAccountsLoaded = False];

iSVMDMailConfigRoot[] :=
  If[StringQ[$SourceVaultMailConfigRoot], $SourceVaultMailConfigRoot,
     FileNameJoin[{Quiet@Check[SourceVault`$SourceVaultRoots["PrivateVault"], $TemporaryDirectory],
        "config"}]];
iSVMDMailAccountsPath[] := FileNameJoin[{iSVMDMailConfigRoot[], "mailaccounts.jsonl"}];

SourceVaultMailAccountsLoad[] :=
  Module[{path = iSVMDMailAccountsPath[], txt, recs},
    txt = If[FileExistsQ[path],
       Quiet@Check[Import[path, "Text", CharacterEncoding -> "ISO8859-1"], ""], ""];
    recs = If[! StringQ[txt] || StringTrim[txt] === "", {},
       DeleteCases[(Quiet@Check[ImportString[#, "RawJSON"], $Failed] &) /@
          Select[StringSplit[txt, "\n"], StringTrim[#] =!= "" &], $Failed]];
    recs = Select[(If[AssociationQ[#], #, Quiet@Check[Association[#], $Failed]] &) /@ recs, AssociationQ];
    $iSVMDMailAccounts = Association[(ToString@Lookup[#, "MBox", CreateUUID[]] -> #) & /@ recs];
    $iSVMDMailAccountsLoaded = True;
    <|"Status" -> "Loaded", "Count" -> Length[$iSVMDMailAccounts]|>];

iSVMDMailAccountsSave[] :=
  Module[{path = iSVMDMailAccountsPath[], dir, lines},
    dir = DirectoryName[path];
    If[! DirectoryQ[dir], CreateDirectory[dir, CreateIntermediateDirectories -> True]];
    lines = (ExportString[# /. (_Missing | $Failed) -> Null, "RawJSON", "Compact" -> True] &) /@
       Values[$iSVMDMailAccounts];
    Export[path, StringRiffle[lines, "\n"] <> If[lines === {}, "", "\n"], "Text",
      CharacterEncoding -> "ISO8859-1"];
    <|"Status" -> "Saved", "Count" -> Length[$iSVMDMailAccounts]|>];

iSVMDMailAccountsEnsureLoaded[] :=
  If[! TrueQ[$iSVMDMailAccountsLoaded], SourceVaultMailAccountsLoad[]];

Options[SourceVaultRegisterMailAccount] = {"Persist" -> True};
SourceVaultRegisterMailAccount[assoc_Association, OptionsPattern[]] :=
  Module[{mbox, entry},
    iSVMDMailAccountsEnsureLoaded[];
    mbox = ToString@Lookup[assoc, "MBox", Lookup[assoc, "mbox", ""]];
    If[mbox === "", Return[<|"Status" -> "Error", "Reason" -> "MissingMBox"|>]];
    entry = <|"MBox" -> mbox,
       "User" -> ToString@Lookup[assoc, "User", Lookup[assoc, "user", ""]],
       "Email" -> ToString@Lookup[assoc, "Email", Lookup[assoc, "email", ""]],
       "CredKey" -> ToString@Lookup[assoc, "CredKey", Lookup[assoc, "credKey", ""]],
       "Server" -> ToString@Lookup[assoc, "Server", Lookup[assoc, "server", ""]],
       "Port" -> Lookup[assoc, "Port", Lookup[assoc, "port", 993]]|>;
    (* provider extension keys (e.g. Microsoft Graph): optional, preserved as
       strings. Plain IMAP accounts stay exactly as before (no AuthMethod key). *)
    Scan[Function[k,
        Module[{v = Lookup[assoc, k,
            Lookup[assoc, ToLowerCase[StringTake[k, 1]] <> StringDrop[k, 1],
              Missing[]]]},
          If[! MissingQ[v] && ToString[v] =!= "",
            AssociateTo[entry, k -> ToString[v]]]]],
      {"AuthMethod", "TenantId", "ClientId"}];
    If[entry["CredKey"] === "" || entry["Server"] === "",
      Return[<|"Status" -> "Error", "Reason" -> "MissingCredKeyOrServer"|>]];
    AssociateTo[$iSVMDMailAccounts, mbox -> entry];
    If[TrueQ[OptionValue["Persist"]], iSVMDMailAccountsSave[]];
    <|"Status" -> "Registered", "MBox" -> mbox|>];
SourceVaultRegisterMailAccount[___] := <|"Status" -> "Error", "Reason" -> "InvalidArguments"|>;

iSVMDGetMailAccount[mbox_] :=
  (iSVMDMailAccountsEnsureLoaded[]; Lookup[$iSVMDMailAccounts, mbox, Missing["NotRegistered"]]);
SourceVaultGetMailAccount[mbox_String] := iSVMDGetMailAccount[mbox];

SourceVaultMailAccounts[] :=
  (iSVMDMailAccountsEnsureLoaded[];
   If[$iSVMDMailAccounts === <||>, Dataset[{}], Dataset[Values[$iSVMDMailAccounts]]]);

Options[SourceVaultRemoveMailAccount] = {"Persist" -> True};
SourceVaultRemoveMailAccount[mbox_String, OptionsPattern[]] :=
  (iSVMDMailAccountsEnsureLoaded[];
   $iSVMDMailAccounts = KeyDrop[$iSVMDMailAccounts, mbox];
   If[TrueQ[OptionValue["Persist"]], iSVMDMailAccountsSave[]];
   <|"Status" -> "Removed", "MBox" -> mbox|>);

(* 2026-12-15: the default mailbox. What does not name a mailbox (the "new mail" button of the Routine Work palette)
   asks here, so that the name of the owner's mailbox is not written into the code of a button.
   Order: $SourceVaultMailDefaultMBox when it is a string; the "PrimaryMBox" of the owner entity (the identity layer,
   the authority the mail agenda reads too); the first registered account. Nothing of these: Missing["NoDefaultMBox"]. *)
If[! ValueQ[$SourceVaultMailDefaultMBox], $SourceVaultMailDefaultMBox = Automatic];
iSVMDNameQ[s_] := StringQ[s] && StringTrim[s] =!= "";
SourceVaultMailDefaultMBox[] :=
  Module[{v = $SourceVaultMailDefaultMBox, e, m, names},
    If[iSVMDNameQ[v], Return[StringTrim[v], Module]];
    e = If[Length[DownValues[SourceVault`SourceVaultOwnerEntity]] > 0,
      Quiet@Check[SourceVault`SourceVaultOwnerEntity[], Missing["NoOwner"]], Missing["NoIdentity"]];
    m = If[AssociationQ[e], Lookup[e, "PrimaryMBox", Missing["NotSet"]], Missing["NotSet"]];
    If[iSVMDNameQ[m], Return[StringTrim[m], Module]];
    Quiet@Check[iSVMDMailAccountsEnsureLoaded[], Null];
    names = If[AssociationQ[$iSVMDMailAccounts], Select[Keys[$iSVMDMailAccounts], iSVMDNameQ], {}];
    If[names === {}, Missing["NoDefaultMBox"], First[names]]];
SourceVaultMailDefaultMBox[mbox_String] := If[iSVMDNameQ[mbox], StringTrim[mbox], SourceVaultMailDefaultMBox[]];
SourceVaultMailDefaultMBox[Automatic] := SourceVaultMailDefaultMBox[];
SourceVaultMailDefaultMBox[___] := Missing["NoDefaultMBox"];

(* ---- \:6d3e\:751f pending \:5224\:5b9a ---- *)
SourceVaultMailDerivedPendingQ[snap_Association] :=
  Module[{d = Lookup[snap, "Derived", <||>], st, sm},
    st = Lookup[d, "DerivedStatus", Missing[]];
    sm = Lookup[d, "Summary", Missing[]];
    Which[
      st === "Pending", True,
      st === "Processed", False,
      (* DerivedStatus \:7121\:3057\:306e\:65e7 snapshot: summary \:304c\:7a7a\:306a\:3089 pending *)
      True, ! (StringQ[sm] && StringTrim[sm] =!= "")]];

(* \:65e2\:5b9a (\:5f15\:6570\:306a\:3057) \:306f\:30ed\:30fc\:30c9\:6e08\:307f\:5168 pending\:3002"MBox"/"DateFrom"/"DateTo" \:3092\:6e21\:3059\:3068\:7d5e\:308a\:8fbc\:3080\:3002
   \:30aa\:30d7\:30b7\:30e7\:30f3\:4ed8\:304d\:3067\:3082\:5fc5\:305a\:8a55\:4fa1\:3055\:308c\:308b\:306e\:3067\:3001Length[...] \:304c\:300c\:672a\:8a55\:4fa1\:5f0f\:306e\:5f15\:6570\:6570\:300d\:306b\:5316\:3051\:3066
   \:507d\:306e\:4ef6\:6570\:3092\:8fd4\:3059\:4e8b\:6545 (\:4f8b: "MBox"->... \:3092\:6e21\:3057\:3066\:5e38\:306b 3) \:304c\:8d77\:304d\:306a\:3044\:3002 *)
Options[SourceVaultMailDerivedPending] =
  {"MBox" -> Automatic, "DateFrom" -> Automatic, "DateTo" -> Automatic};
SourceVaultMailDerivedPending[OptionsPattern[]] :=
  Module[{mb = OptionValue["MBox"], df, dt, pend},
    df = iSVMDDayListOf[OptionValue["DateFrom"]];
    dt = iSVMDDayListOf[OptionValue["DateTo"]];
    pend = Select[SourceVaultMailSnapshotList[], SourceVaultMailDerivedPendingQ];
    If[StringQ[mb], pend = Select[pend, Lookup[#["MailSource"], "MBox", Null] === mb &]];
    If[df =!= Automatic || dt =!= Automatic, pend = Select[pend, iSVMDDateInRange[#, df, dt] &]];
    pend];

(* ---- \:30ed\:30fc\:30ab\:30eb LLM (LM Studio, OpenAI \:4e92\:63db) ----
   maildb \:306e iQueryLMStudioDirect \:3092\:8e0f\:8972: Headers \:306b Content-Type + Authorization\:3001
   Body \:306f UTF-8 ByteArray (Export RawJSON \:3092\:30d5\:30a1\:30a4\:30eb\:7d4c\:7531\:3067\:30d0\:30a4\:30c8\:5316)\:3001
   \:5fdc\:7b54\:3082\:30d5\:30a1\:30a4\:30eb\:7d4c\:7531 Import \:3067 encoding-safe \:306b\:3002 *)
(* \:30ed\:30fc\:30ab\:30eb LLM \:5c02\:7528 credential \:3092 AccessLevel 1.0 \:3067\:53d6\:5f97\:3059\:308b\:3002
   url \:306f scheme://host:port \:306b\:6b63\:898f\:5316\:3055\:308c\:3066\:30de\:30c3\:30d4\:30f3\:30b0\:7167\:5408\:3055\:308c\:308b (path \:306f\:7121\:8996)\:3002
   \:30ad\:30fc\:672a\:767b\:9332/\:672a\:4fdd\:5b58\:306a\:3089\:8a8d\:8a3c\:30aa\:30d5\:904b\:7528\:5411\:3051\:306b "lm-studio" \:3078\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af\:3002 *)
iSVLMStudioAPIKey[url_String] :=
  Module[{k},
    k = Quiet@Check[
       NBAccess`NBGetLocalLLMAPIKey["lmstudio", url,
         PrivacySpec -> <|"AccessLevel" -> 1.0|>], $Failed];
    If[StringQ[k] && k =!= "", k, "lm-studio"]];
iSVLMStudioAPIKey[] := iSVLMStudioAPIKey["http://127.0.0.1:1234"];

iSVTmpJSON[tag_] := FileNameJoin[{$TemporaryDirectory,
   "sv_lm_" <> tag <> "_" <> IntegerString[$ProcessID] <> "_" <>
   IntegerString[RandomInteger[{0, 999999999}]] <> ".json"}];

(* ---- fresh-context request marker (2026-08-19) ----
   LM Studio (llama.cpp server) picks the KV slot / host prompt-cache entry by
   longest-common-prefix similarity (log: "selected slot by LCP similarity ...
   f_sim_best > 0.100 thold", "making room for prompt cache entry"). Every mail
   prompt shares the same ~1000-token instruction prefix, so every request was
   resumed on top of a previous mail's cached state, and on 2026-08-19 the
   engine (LlamaV4, MTP draft, kv_unified, ROCm) leaked earlier mails' tokens
   into later answers: the Coursera / Logitech prompts contained only their own
   mail (verified by decrypting the stored bodies) but the model's reasoning
   described the SIG26 / TA-SA mails and the stored summaries were those.
   Putting a per-request marker at the very START of the user content makes the
   common prefix a handful of template tokens (f_sim ~ 0), so the server takes
   the LRU / from-scratch path instead of restoring a cached state; cache_prompt
   False is the llama.cpp-native switch for servers that honour it. *)
If[! ValueQ[$SourceVaultMailLLMFreshContext], $SourceVaultMailLLMFreshContext = True];

iSVMDRequestNonce[] :=
  "req-" <> IntegerString[RandomInteger[{0, 2^60}], 36] <> "-" <>
    IntegerString[$ProcessID, 36] <> "-" <> IntegerString[Round[1000 AbsoluteTime[]], 36];

iSVMDFreshContextPrefix[nonce_String] :=
  "[request-id: " <> nonce <> " \[LongDash] \:3053\:306e\:884c\:306f\:6bce\:56de\:7570\:306a\:308b\:8b58\:5225\:5b50\:3067\:3042\:308a\:5185\:5bb9\:3068\:306f\:7121\:95a2\:4fc2\:3002\:7121\:8996\:3057\:3066\:3088\:3044\:3002]\n\n";

(* ---- no-thinking prefill via /v1/completions (2026-08-19) ----
   The Qwen3.8 chat template only skips reasoning when enable_thinking=false reaches
   the Jinja render, but LM Studio ignores chat_template_kwargs / reasoning_effort for
   this model ("No valid custom reasoning fields found"), so every mail cost 1000-5000
   reasoning tokens (1-9 minutes each). Rendering the ChatML turn ourselves on
   /v1/completions with the non-thinking prefill "<think>\n\n</think>\n\n" makes the
   model answer directly: measured 8-12 s per mail instead of minutes. Automatic = use
   it only when the model that answers is a Qwen (2026-12-27; an empty name used to count as Qwen,
   and LM Studio answers an empty or unknown name with whatever is loaded, so Muse Glimmer got
   ChatML). iSVResolveLocalLLM puts the answering model into "Model" and tells in "Confirmed" whether
   the list of the server confirmed it; the chat endpoint, with the call profile of claudecode, is for
   the other families and for an unconfirmed model, and stays as the fallback (non-200 / unparsable
   answer / an answer of another model). *)
If[! ValueQ[$SourceVaultMailLLMNoThinkPrefill], $SourceVaultMailLLMNoThinkPrefill = Automatic];
If[! ValueQ[$SourceVaultMailLLMMaxTokens], $SourceVaultMailLLMMaxTokens = 512];

iSVMDPrefillApplicableQ[model_String, confirmed_: True] :=
  Switch[$SourceVaultMailLLMNoThinkPrefill,
    True, True,
    False, False,
    _, TrueQ[confirmed] && StringContainsQ[model, "qwen", IgnoreCase -> True]];

(* the call profile of the model (SourceVault.wl); without SourceVault.wl the body is sent as it is *)
iSVMDChatBody[body_Association] :=
  If[Length[DownValues[iSVLocalModelCallBody]] > 0, iSVLocalModelCallBody[body], body];

iSVMDChatMLNoThink[content_String] :=
  "<|im_start|>user\n" <> content <> "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n";

(* "Confirmed" -> False: which model answers is not known, so no ChatML ("Confirmed" of iSVResolveLocalLLM) *)
Options[iSVMDBuildLMStudioRequest] = {"Endpoint" -> Automatic, "Confirmed" -> True};
iSVMDBuildLMStudioRequest[prompt_String, model_String, OptionsPattern[]] :=
  Module[{fresh = TrueQ[$SourceVaultMailLLMFreshContext], nonce, content, ep, common},
    nonce = If[fresh, iSVMDRequestNonce[], Missing["Disabled"]];
    content = If[fresh, iSVMDFreshContextPrefix[nonce] <> prompt, prompt];
    ep = OptionValue["Endpoint"];
    If[ep === Automatic, ep = If[iSVMDPrefillApplicableQ[model, OptionValue["Confirmed"]], "completions", "chat"]];
    common = Join[<|"stream" -> False, "temperature" -> 0.2|>,
      If[fresh, <|"cache_prompt" -> False|>, <||>],
      If[model =!= "", <|"model" -> model|>, <||>]];
    (* \:3053\:306e\:30bf\:30b9\:30af\:306f\:5206\:985e\:62bd\:51fa\:306a\:306e\:3067\:63a8\:8ad6 (thinking) \:306f\:4e0d\:8981\:3002chat \:7d4c\:8def\:3067\:306f
       enable_thinking:False \:3092\:9001\:308b\:304c LM Studio \:306f\:7121\:8996\:3059\:308b\:3053\:3068\:304c\:3042\:308b (\:4e0a\:8a18)\:3002 *)
    <|"Request" -> If[ep === "completions",
        Join[<|"prompt" -> iSVMDChatMLNoThink[content],
          "max_tokens" -> If[IntegerQ[$SourceVaultMailLLMMaxTokens], $SourceVaultMailLLMMaxTokens, 512],
          "stop" -> {"<|im_end|>"}|>, common],
        iSVMDChatBody[Join[<|"messages" -> {<|"role" -> "user", "content" -> content|>},
          "chat_template_kwargs" -> <|"enable_thinking" -> False|>|>, common]]],
      "Endpoint" -> ep, "Nonce" -> nonce, "FreshContext" -> fresh|>];

iSVMDCompletionsURL[url_String] :=
  If[StringEndsQ[url, "/v1/chat/completions"],
    StringReplace[url, "/v1/chat/completions" ~~ EndOfString -> "/v1/completions"], url];

(* the model that answered a prefill request although it is not a Qwen (its answer is discarded), or None *)
$iSVMDForeignAnswerModel = None;

(* one HTTP round trip; returns the answer text or "" *)
iSVMDPostLMStudio[url_String, reqData_Association, endpoint_String, model_String] :=
  Module[{reqFile, bodyBytes, resp, bytes, respFile, strm, json, content, msgs},
    $iSVMDForeignAnswerModel = None;
    reqFile = iSVTmpJSON["req"];
    Quiet@Check[Export[reqFile, reqData, "RawJSON"], Return[""]];
    bodyBytes = Quiet@Check[ByteArray[BinaryReadList[reqFile]], $Failed];
    Quiet@DeleteFile[reqFile];
    If[Head[bodyBytes] =!= ByteArray, Return[""]];
    msgs = If[endpoint === "completions",
      {<|"role" -> "user", "content" -> Lookup[reqData, "prompt", ""]|>},
      Lookup[reqData, "messages", {}]];
    (* 1H-S boundary gate (Shadow=record / Warn=Message / Enforce=refuse; fail-open without capbroker) *)
    If[TrueQ[SourceVault`SourceVaultLLMBoundarySelfGateRefusedQ["maildb:iSVQueryLMStudio",
        <|"Provider" -> "openai-compat", "Model" -> If[model === "", Missing["AutoDetect"], model],
          "Deployment" -> url, "Messages" -> msgs|>]],
      Return[""]];
    resp = Quiet@Check[URLRead[HTTPRequest[url, <|
        "Method" -> "POST",
        "Headers" -> {"Content-Type" -> "application/json; charset=utf-8",
           "Authorization" -> "Bearer " <> iSVLMStudioAPIKey[url]},
        "Body" -> bodyBytes|>], TimeConstraint -> 600], $Failed];
    If[! MatchQ[resp, _HTTPResponse] || resp["StatusCode"] =!= 200, Return[""]];
    bytes = Quiet@Check[resp["BodyByteArray"], $Failed];
    If[Head[bytes] =!= ByteArray, Return[""]];
    respFile = iSVTmpJSON["resp"];
    Quiet[strm = OpenWrite[respFile, BinaryFormat -> True];
      BinaryWrite[strm, Normal[bytes]]; Close[strm]];
    json = Quiet@Check[Import[respFile, "RawJSON"], $Failed];
    Quiet@DeleteFile[respFile];
    If[! AssociationQ[json], Return[""]];
    $iSVMDLastPromptTokens = With[{n = Quiet@Check[json["usage"]["prompt_tokens"], Missing[]]},
      If[IntegerQ[n], n, Missing["NotReported"]]];
    If[endpoint === "completions" && $SourceVaultMailLLMNoThinkPrefill =!= True &&
        TrueQ[iSVLocalForeignAnswerQ[json, model]],
      $iSVMDForeignAnswerModel = json["model"];
      Return[""]];
    content = If[endpoint === "completions",
      Quiet@Check[json["choices"][[1]]["text"], ""],
      Quiet@Check[json["choices"][[1]]["message"]["content"], ""]];
    (* thinking \:30e2\:30c7\:30eb\:304c content \:3092\:7a7a\:306b\:3057\:3066 reasoning_content \:306b\:51fa\:3057\:305f\:5834\:5408\:306e\:4fdd\:967a *)
    If[endpoint =!= "completions" && ! (StringQ[content] && StringTrim[content] =!= ""),
      content = Quiet@Check[
        json["choices"][[1]]["message"]["reasoning_content"], ""]];
    If[StringQ[content], content, ""]];

iSVQueryLMStudio[prompt_String, url_String, model0_String, confirmed_: True] :=
  Module[{built, out, model = model0},
    built = iSVMDBuildLMStudioRequest[prompt, model, "Confirmed" -> confirmed];
    If[built["Endpoint"] === "completions",
      out = iSVMDPostLMStudio[iSVMDCompletionsURL[url], built["Request"], "completions", model];
      (* fallback: server without /v1/completions, foreign chat template, or an
         answer that does not carry the expected fields -> plain chat endpoint *)
      If[StringQ[out] && StringContainsQ[out, "SUMMARY", IgnoreCase -> True], Return[out]];
      If[StringQ[$iSVMDForeignAnswerModel], model = $iSVMDForeignAnswerModel];
      built = iSVMDBuildLMStudioRequest[prompt, model, "Endpoint" -> "chat"]];
    iSVMDPostLMStudio[url, built["Request"], "chat", model]];

(* "Model" is the name to put into the request: the model that will answer (iSVLocalWithAnsweringModel, SourceVault.wl);
   "Confirmed" -> False when the server did not tell which one that is (no list, nothing loaded).
   2026-12-27: the old look-up for an empty name asked /v1/models without the API key (401 -> the name stayed empty). *)
iSVResolveLocalLLM[] :=
  Module[{model = "", url = "http://127.0.0.1:1234/v1/chat/completions", pm, llm},
    pm = Quiet@Check[ClaudeCode`$ClaudePrivateModel, $Failed];
    If[ListQ[pm] && Length[pm] >= 2 && StringQ[pm[[2]]], model = pm[[2]]];
    If[ListQ[pm] && Length[pm] >= 3 && StringQ[pm[[3]]],
      url = With[{u = pm[[3]]},
        Which[StringEndsQ[u, "/v1/chat/completions"], u,
          StringEndsQ[u, "/"], u <> "v1/chat/completions",
          True, u <> "/v1/chat/completions"]]];
    llm = <|"URL" -> url, "Model" -> model, "Provider" -> iSVLocalProviderOf[pm]|>;
    If[Length[DownValues[iSVLocalWithAnsweringModel]] > 0,
      iSVLocalWithAnsweringModel[llm, iSVLMStudioAPIKey], Append[llm, "Confirmed" -> False]]];

(* \:6240\:6709\:8005\:60c5\:5831\:306f SourceVault \:8b58\:5225\:5b50\:5c64 #1 \:304b\:3089\:53d6\:5f97 (identity \:672a\:30ed\:30fc\:30c9\:3067\:3082\:5b89\:5168) *)
iSVMDOwnerEmails[] := Quiet@Check[
   If[Length[DownValues[SourceVault`SourceVaultOwnerEmails]] > 0,
     SourceVault`SourceVaultOwnerEmails[], {}], {}];
iSVMDOwnerPrimaryEmail[] := Quiet@Check[
   If[Length[DownValues[SourceVault`SourceVaultOwnerPrimaryEmail]] > 0,
     SourceVault`SourceVaultOwnerPrimaryEmail[], Missing[]], Missing[]];
iSVMDOwnerLLMProfile[] := Quiet@Check[
   If[Length[DownValues[SourceVault`SourceVaultOwnerLLMProfile]] > 0,
     SourceVault`SourceVaultOwnerLLMProfile[], ""], ""];

(* LLM-side body hygiene (2026-08-19). HTML marketing mail carries thousands of
   invisible "preheader" characters (U+034F U+200C U+FEFF ...) after HTML->text; the
   Coursera/Logitech bodies were 60-90% such padding = 2000-7000 tokens of nothing.
   Besides cost, that is exactly the attention vacuum in which LM Studio's stale-KV
   leak won (the live re-test answered a Logitech prompt with the Coursera summary even
   in a fresh slot). Strip zero-width/format characters, collapse whitespace runs and
   cap the length. Only the LLM prompt is affected; stored bodies, enrichers and the
   grounding check keep the original text. *)
If[! ValueQ[$SourceVaultMailLLMBodyMaxChars], $SourceVaultMailLLMBodyMaxChars = 12000];
If[! ValueQ[$SourceVaultMailLLMURLTailChars], $SourceVaultMailLLMURLTailChars = 32];
iSVMDSanitizeLLMBody[s_String] :=
  Module[{t, cap = $SourceVaultMailLLMBodyMaxChars, utail = $SourceVaultMailLLMURLTailChars},
    (* format chars (ZWSP/ZWNJ/ZWJ/BOM/soft hyphen/bidi controls = \p{Cf}) + combining
       grapheme joiner U+034F; then every Unicode space separator (\p{Zs}: nbsp, figure
       space U+2007, ideographic space ...) run -> one space *)
    (* two passes on purpose: the whitespace runs only appear once the invisible
       characters between the spaces are gone (StringReplace rule lists do not cascade) *)
    t = StringReplace[s, RegularExpression["[\\p{Cf}\\x{034F}]+"] -> ""];
    t = StringReplace[t, {
       RegularExpression["[\\p{Zs}\\t]{2,}"] -> " ",
       RegularExpression["[\\p{Zs}\\t]+\\n"] -> "\n",
       RegularExpression["\\n[\\p{Zs}\\t]+(?=\\n)"] -> "\n"}];
    t = StringReplace[t, RegularExpression["\\n{3,}"] -> "\n\n"];
    (* tracking URLs: keep scheme+host+path head, drop long query/opaque tails *)
    If[IntegerQ[utail] && utail > 0,
      t = StringReplace[t,
        RegularExpression["(https?://[^\\s]{" <> ToString[utail] <> "})[^\\s]{24,}"] -> "$1\[Ellipsis]"];
      (* a link farm collapses to identical trimmed heads: keep one of each run *)
      t = StringReplace[t,
        RegularExpression["(https?://[^\\s]*\[Ellipsis])(?:\\s+\\1)+"] -> "$1"]];
    t = StringTrim[t];
    If[IntegerQ[cap] && cap > 0 && StringLength[t] > cap,
      StringTake[t, cap] <> "\n\[Ellipsis](\:4ee5\:4e0b " <> ToString[StringLength[t] - cap] <>
        " \:5b57\:7701\:7565)", t]];
iSVMDSanitizeLLMBody[x_] := x;

(* ---- prompt token budget (2026-08-19) ----
   Bracketed on the real server (LM Studio llama.cpp ROCm 2.29.0, Qwen3.8-27B = qwen35
   hybrid SSM+attention, 評価バッチサイズ n_batch=2048): prompts of 1419-2118 tokens
   answered from their own mail every time; 2197, 2298, 2392, 3686 tokens answered from
   the PREVIOUS request's mail (or nothing at all right after a load). A prompt longer
   than ~2100 tokens lost to the previous request's state more often than not (n_batch
   40000, MTP/unified-KV/FA on or off, ROCm 2.29/2.28.2: no difference; the same
   2199-token prompt flipped between answers). The decisive fix turned out to be the
   re-anchoring trailer (iSVMDPromptTrailer: 24/24 clean at 2460-3761 tokens); the budget
   is kept as a cost/tail-risk bound: the whole prompt (instructions + header + body) is
   kept below $SourceVaultMailLLMPromptTokenBudget tokens; the body is what gets cut. Estimator:
   kanji 1.0 token per char, kana 0.55, ASCII 0.32, other 0.7 (fitted against the server's prompt_tokens on real mails, conservative). *)
If[! ValueQ[$SourceVaultMailLLMPromptTokenBudget], $SourceVaultMailLLMPromptTokenBudget = 4000];
(* the estimator is +-15%; the server tells us the real prompt_tokens afterwards. If a
   request came out above this hard maximum (measured safe: 2118, contaminated: 2197),
   the answer is discarded and the mail is re-sent with the body cut proportionally. *)
If[! ValueQ[$SourceVaultMailLLMPromptTokenHardMax], $SourceVaultMailLLMPromptTokenHardMax = 4500];
$iSVMDLastPromptTokens = Missing["NotAvailable"];

iSVMDEstimateTokens[s_String] :=
  Module[{codes = ToCharacterCode[s], kanji, kana, ascii, other},
    kanji = Count[codes, c_ /; (19968 <= c <= 40959) || (13312 <= c <= 19903) || (44032 <= c <= 55203)];
    kana = Count[codes, c_ /; (12352 <= c <= 12543) || (65382 <= c <= 65439)];
    ascii = Count[codes, c_ /; c < 128];
    other = Length[codes] - kanji - kana - ascii;
    Ceiling[1.0 kanji + 0.55 kana + 0.32 ascii + 0.7 other] + 4];
iSVMDEstimateTokens[_] := 0;

(* cut the body so that estimate(prompt without body) + estimate(body) <= budget *)
iSVMDFitBodyToBudget[body_String, fixedTokens_Integer] :=
  Module[{budget = $SourceVaultMailLLMPromptTokenBudget, room, t = body, lo, hi, mid},
    If[! IntegerQ[budget] || budget <= 0, Return[body]];
    room = budget - fixedTokens;
    If[room <= 50, room = 50];
    If[iSVMDEstimateTokens[t] <= room, Return[t]];
    (* binary search on the character count *)
    lo = 0; hi = StringLength[t];
    While[hi - lo > 8,
      mid = Quotient[lo + hi, 2];
      If[iSVMDEstimateTokens[StringTake[t, mid]] <= room, lo = mid, hi = mid]];
    StringTake[t, lo] <> "
\[Ellipsis](\:4ee5\:4e0b " <> ToString[StringLength[t] - lo] <> " \:5b57\:7701\:7565)"];

iSVDerivePrompt[mailspec_Association] :=
  Module[{fld, pmail, prof, owners, ownerRef, recvLine, spec = mailspec, fixed},
    If[StringQ[Lookup[spec, "body", Missing[]]],
      spec["body"] = iSVMDSanitizeLLMBody[spec["body"]];
      (* everything except the body: render once with an empty body to measure it *)
      fixed = iSVMDEstimateTokens[iSVDerivePromptRaw[Append[spec, "body" -> ""]]] +
        iSVMDEstimateTokens[iSVMDFreshContextPrefix["req-000000000000-0000-000000000"]] + 24;
      spec["body"] = iSVMDFitBodyToBudget[spec["body"], fixed]];
    iSVDerivePromptRaw[spec]];

iSVDerivePromptRaw[spec_Association] :=
  Module[{fld, pmail, prof, owners, ownerRef, recvLine},
    fld = StringJoin[KeyValueMap[
       #1 <> ": " <> Which[StringQ[#2], #2, ListQ[#2], StringRiffle[Select[#2, StringQ], ", "],
          True, ToString[#2]] <> "\n" &,
       KeyTake[spec, {"date", "subject", "from", "to", "cc", "body"}]]];
    pmail = iSVMDOwnerPrimaryEmail[];
    prof = iSVMDOwnerLLMProfile[];
    owners = iSVMDOwnerEmails[];
    ownerRef = If[StringQ[pmail] && pmail =!= "", pmail, "\:30aa\:30fc\:30ca\:30fc"];
    recvLine = "\:53d7\:4fe1\:8005(\:30aa\:30fc\:30ca\:30fc)\:306f " <> ownerRef <>
       If[ListQ[owners] && owners =!= {},
         "(\:30aa\:30fc\:30ca\:30fc\:306e\:30a2\:30c9\:30ec\:30b9: " <> StringRiffle[owners, ", "] <> ")", ""] <>
       If[StringQ[prof] && prof =!= "", "\:3002\:30d7\:30ed\:30d5\:30a3\:30fc\:30eb: " <> prof, ""] <> "\:3002\n" <>
       "to/cc \:304c\:30aa\:30fc\:30ca\:30fc\:500b\:4eba\:306e\:30a2\:30c9\:30ec\:30b9\:3067\:306a\:304f\:3066\:3082\:3001\:30aa\:30fc\:30ca\:30fc\:306e\:6240\:5c5e\:3059\:308b\:30b0\:30eb\:30fc\:30d7\:30fb\:90e8\:7f72\:30fb\:30e1\:30fc\:30ea\:30f3\:30b0\:30ea\:30b9\:30c8\:5b9b\:3067\:3042\:308c\:3070\:3001\:305d\:306e\:4f9d\:983c\:306f\:30aa\:30fc\:30ca\:30fc\:3078\:306e\:4f9d\:983c\:3068\:3057\:3066\:6271\:3046\:3002\n\n";
    "\:4ee5\:4e0b\:306e[\:30e1\:30fc\:30eb]\:306b\:3064\:3044\:3066\:3001WORKREQUEST\:3001PRIVACY\:3001CATEGORY\:3001DEADLINE\:3001SUMMARY \:306e5\:3064\:3092\:63a8\:5b9a\:305b\:3088\:3002\n" <>
    "\:5404\:884c\:306e\:30d5\:30a9\:30fc\:30de\:30c3\:30c8\:306b\:5f93\:3044\:3001\:4f59\:8a08\:306a\:8aac\:660e\:306f\:4e00\:5207\:4e0d\:8981\:3002\n\n" <>
    recvLine <>
    "== WORKREQUEST ==\n\:4f9d\:983c\:5ea6\:3092 0.0\:301c1.0 \:306e\:6570\:5024\:30671\:3064\:51fa\:529b\:3002\:3053\:308c\:306f\:300c\:3053\:306e\:30e1\:30fc\:30eb\:304c\:30aa\:30fc\:30ca\:30fc\:500b\:4eba\:3078\:306e\:76f4\:63a5\:306e\:4f9d\:983c\:30fb\:8981\:8acb\:30fb\:30bf\:30b9\:30af(\:8fd4\:4fe1\:3084\:5bfe\:5fdc\:304c\:5fc5\:8981)\:3067\:3042\:308b\:5ea6\:5408\:3044\:300d(\:512a\:5148\:5ea6\:306f\:30b7\:30b9\:30c6\:30e0\:304c\:5225\:9014\:8a08\:7b97\:3059\:308b\:306e\:3067\:3001\:5185\:5bb9\:3068\:3057\:3066\:306e\:4f9d\:983c\:5ea6\:306e\:307f\:3092\:8a55\:4fa1\:305b\:3088)\:3002\n" <>
    "1.0=\:660e\:78ba\:306b\:30aa\:30fc\:30ca\:30fc\:500b\:4eba\:5b9b\:306e\:76f4\:63a5\:4f9d\:983c/\:8981\:8acb(\:8b1b\:6f14\:4f9d\:983c\:3001\:67fb\:8aad\:4f9d\:983c\:3001\:4f1a\:8b70\:65e5\:7a0b\:8abf\:6574\:3001\:6295\:7a3f\:4f9d\:983c\:3001\:8cea\:554f\:306a\:3069)\:30010.7=\:5bfe\:5fdc\:30fb\:8fd4\:4fe1\:304c\:671b\:307e\:3057\:3044\:9023\:7d61\:30010.4=\:78ba\:8a8d/\:627f\:8a8d\:3092\:6c42\:3081\:308b\:9023\:7d61\:30010.2=\:60c5\:5831\:5171\:6709\:30fb\:5831\:544a\:3067\:5bfe\:5fdc\:4e0d\:8981\:30010.0=\:4e00\:6589\:914d\:4fe1/\:5e83\:544a/\:901a\:77e5/SPAM\:3002\n\n" <>
    "== PRIVACY ==\n\:79d8\:533f\:5ea6\:3092 0.0\:301c1.0 \:306e\:6570\:5024\:30671\:3064\:51fa\:529b\:3002\:3053\:308c\:306f\:30af\:30e9\:30a6\:30c9LLM\:3067\:51e6\:7406\:3057\:3066\:3088\:3044\:304b\:306e\:6307\:6a19\:3002" <>
    "0.5\:4ee5\:4e0b\:306a\:3089\:30af\:30e9\:30a6\:30c9\:53ef\:30021.0=\:4eba\:4e8b/\:6210\:7e3e/\:500b\:4eba\:60c5\:5831\:30010.8=\:7d44\:7e54\:5185\:90e8\:306e\:5185\:90e8\:9023\:7d61\:30010.5=\:7d44\:7e54\:5185\:53ef\:8996\:3067\:554f\:984c\:306a\:3057\:3001" <>
    "0.4=\:5916\:90e8\:306e\:77e5\:4eba\:304c\:898b\:3066\:3082\:554f\:984c\:306a\:3044\:30010.0=\:3069\:3053\:306b\:958b\:793a\:3057\:3066\:3082\:554f\:984c\:306a\:3044\:65e2\:77e5\:306e\:5185\:5bb9\:3002\n" <>
    "\:6ce8\:610f: \:67fb\:8aad\:4f9d\:983c\:30fb\:6295\:7a3f\:8ad6\:6587\:95a2\:9023(\:67fb\:8aad\:8005\:3067\:3042\:308b\:3053\:3068\:81ea\:4f53\:304c\:79d8\:533f\:60c5\:5831)\:306f 0.7 \:4ee5\:4e0a\:3001" <>
    "\:5b66\:751f\:500b\:4eba\:306e\:6c0f\:540d\:30fb\:5b66\:7c4d\:30fb\:5c65\:4fee\:72b6\:6cc1\:3092\:542b\:3080\:9023\:7d61\:306f 0.8 \:4ee5\:4e0a\:3068\:3059\:308b\:3002\n\n" <>
    (* \:30c8\:30fc\:30af\:30f3\:5217\:6319\:306f **\:7b87\:6761\:66f8\:304d\:3067\:660e\:793a\:3059\:308b**\:3002\:65e7\:7248\:306f "\:6b21\:306e\:30c8\:30fc\:30af\:30f3\:304b\:30891\:3064" \:306e\:5f8c\:308d\:306b
       "TaskRequest=\:8aac\:660e\:3001AttendanceRequest=\:8aac\:660e\:3001..." \:3092\:8aad\:70b9\:3067\:9023\:306d\:305f\:6563\:6587\:3060\:3063\:305f\:305f\:3081\:3001
       qwen3.8-27b \:306f\:300c\:30c8\:30fc\:30af\:30f3\:4e00\:89a7\:304c\:793a\:3055\:308c\:3066\:3044\:306a\:3044\:300d\:3068\:8aa4\:8a8d\:3057 (\:5b9f\:6a5f log \:306e reasoning \:3067\:78ba\:8a8d)\:3001
       spam / notification / external \:306a\:3069\:81ea\:524d\:306e\:8a9e\:3092\:8fd4\:3057\:3066\:5206\:985e\:304c\:5168\:6ec5\:3057\:305f\:3002 *)
    "== CATEGORY ==\nfrom \:304b\:3089 to \:3078\:306e\:4f1d\:9054\:306e\:7a2e\:985e\:3092\:3001\:6b21\:306e7\:8a9e\:306e\:3046\:3061 **\:3061\:3087\:3046\:30691\:8a9e** \:3092\:82f1\:8a9e\:306e\:307e\:307e\:51fa\:529b\:3059\:308b\:3002\n" <>
    "\:8a31\:53ef\:30c8\:30fc\:30af\:30f3(\:3053\:308c\:4ee5\:5916\:306f\:7981\:6b62): TaskRequest / AttendanceRequest / Confirmation / InfoProvision / Report / Notice / Other\n" <>
    "- TaskRequest = \:4f5c\:696d\:30fb\:4ed5\:4e8b\:306e\:4f9d\:983c(\:67fb\:8aad\:3001\:539f\:7a3f\:30fb\:66f8\:985e\:306e\:63d0\:51fa\:3001\:8abf\:67fb\:30fb\:5bfe\:5fdc\:306e\:4f9d\:983c\:306a\:3069)\n" <>
    "- AttendanceRequest = \:4f1a\:8b70\:30fb\:884c\:4e8b\:7b49\:3078\:306e\:51fa\:5e2d\:4f9d\:983c/\:65e5\:7a0b\:8abf\:6574\n" <>
    "- Confirmation = \:78ba\:8a8d\:30fb\:627f\:8a8d\:3092\:6c42\:3081\:308b\:9023\:7d61\n" <>
    "- InfoProvision = \:60c5\:5831\:63d0\:4f9b\:30fb\:6848\:5185\n" <>
    "- Report = \:7d50\:679c\:30fb\:72b6\:6cc1\:306e\:5831\:544a\n" <>
    "- Notice = \:6a5f\:68b0\:7684\:306a\:901a\:77e5\:30fb\:4e00\:6589\:914d\:4fe1\:30fb\:5e83\:544a\:30fb\:5ba3\:4f1d\:30fb\:8ff7\:60d1\:30e1\:30fc\:30eb(spam)\n" <>
    "- Other = \:4e0a\:306e\:3069\:308c\:306b\:3082\:5f53\:3066\:306f\:307e\:3089\:306a\:3044\:3082\:306e\n" <>
    "spam / notification / informational / external \:306e\:3088\:3046\:306a\:72ec\:81ea\:306e\:8a9e\:3084\:3001\:8aac\:660e\:30fb\:62ec\:5f27\:30fb\:8a33\:8a9e\:30fb\:8a18\:53f7\:3092\:4ed8\:3051\:3066\:306f\:306a\:3089\:306a\:3044\:3002\n" <>
    "\:5b9b\:5148\:304c\:30aa\:30fc\:30ca\:30fc\:306e\:6240\:5c5e\:30b0\:30eb\:30fc\:30d7(\:90e8\:7f72ML\:7b49)\:3067\:3042\:3063\:3066\:3082\:3001\:5185\:5bb9\:304c\:4f9d\:983c\:306a\:3089 TaskRequest \:307e\:305f\:306f AttendanceRequest \:3068\:5224\:5b9a\:3059\:308b\:3002\n\n" <>
    "== DEADLINE ==\n\:3006\:5207\:30fb\:671f\:9650(\:63d0\:51fa\:671f\:9650\:3001\:56de\:7b54\:671f\:9650\:3001\:7533\:8fbc\:671f\:9650\:3001\:51fa\:6b20\:56de\:7b54\:671f\:9650\:306a\:3069)\:304c\:672c\:6587\:306b\:3042\:308c\:3070\:3001" <>
    "\:30e1\:30fc\:30eb\:306e date \:3092\:57fa\:6e96\:306b\:300c\:6765\:9031\:6708\:66dc\:300d\:7b49\:306e\:76f8\:5bfe\:8868\:73fe\:3082\:7d76\:5bfe\:65e5\:6642\:3078\:5909\:63db\:3057\:3066\:3001YYYY-MM-DD \:307e\:305f\:306f YYYY-MM-DD HH:MM \:306e\:5f62\:5f0f\:3067\:51fa\:529b\:3002" <>
    "\:3006\:5207\:304c\:7121\:3051\:308c\:3070 NONE \:3068\:3060\:3051\:51fa\:529b\:3002\:4f1a\:8b70\:958b\:50ac\:65e5\:6642\:305d\:306e\:3082\:306e\:306f\:3006\:5207\:3067\:306f\:306a\:3044\:304c\:3001\:51fa\:6b20\:56de\:7b54\:671f\:9650\:306f\:3006\:5207\:3067\:3042\:308b\:3002\n\n" <>
    "== SUMMARY ==\n\:8981\:7d04\:30921\:884c\:3067\:51fa\:529b\:3002\:5f62\:5f0f\:300c\:3014\:30ab\:30c6\:30b4\:30ea\:3015\:5185\:5bb9\:306e\:8981\:7d04\:3014\:95a2\:4fc2\:8005\:3015\:300d\:3002" <>
    "\:30ab\:30c6\:30b4\:30ea\:306f \:4f9d\:983c/\:78ba\:8a8d/\:5831\:544a/\:60c5\:5831/\:96d1\:52d9/\:3006\:5207 \:304b\:3089\:6700\:9069\:306a\:3082\:306e\:3092\:9078\:3076\:3002\n\n" <>
    "== \:51fa\:529b\:5f62\:5f0f ==\n\:4ee5\:4e0b\:306e5\:884c\:306e\:307f\:3092\:51fa\:529b\:3002\:4ed6\:306e\:30c6\:30ad\:30b9\:30c8\:306f\:4e00\:5207\:4e0d\:8981\:3002\n" <>
    "WORKREQUEST: <\:6570\:5024>\nPRIVACY: <\:6570\:5024>\nCATEGORY: <TaskRequest|AttendanceRequest|Confirmation|InfoProvision|Report|Notice|Other>\nDEADLINE: <YYYY-MM-DD[ HH:MM] \:307e\:305f\:306f NONE>\nSUMMARY: <\:8981\:7d04\:6587>\n\n[\:30e1\:30fc\:30eb]\n" <> fld <>
    iSVMDPromptTrailer[spec] <> iSVMDGroundingRetryHint[spec]];

(* 2026-12-27: the retry after an ungrounded answer says what was wrong. The same prompt gave the same kind of answer: a
   mail written only in English gets a Japanese summary, and when that summary names nothing in the original spelling
   the check (iSVMDGroundingCheck) finds no common word, so a correct summary was rejected on every attempt and the mail
   stayed blank (6 mails of 2026-12, all without Japanese text). The check itself is as before. Only the retries of
   SourceVaultMailInferDerived set the key "_groundingRetry"; the first prompt is unchanged. *)
iSVMDGroundingRetryHint[spec_Association] :=
  If[! TrueQ[Lookup[spec, "_groundingRetry", False]], "",
    "\n[\:3084\:308a\:76f4\:3057] \:524d\:56de\:306e SUMMARY \:306b\:306f\:3001\:4e0a\:306e[\:30e1\:30fc\:30eb]\:306b\:51fa\:3066\:304f\:308b\:8a9e\:304c\:898b\:3064\:304b\:3089\:306a\:304b\:3063\:305f\:3002SUMMARY \:306f\:65e5\:672c\:8a9e\:3067\:66f8\:304d\:3001" <>
      "\:4e0a\:306e[\:30e1\:30fc\:30eb]\:306e\:4ef6\:540d\:30fb\:5dee\:51fa\:4eba\:30fb\:672c\:6587\:306b\:3042\:308b\:56fa\:6709\:540d\:8a5e(\:7d44\:7e54\:30fb\:4f1a\:8b70\:30fb\:88fd\:54c1\:30fb\:30b5\:30fc\:30d3\:30b9\:30fb\:4eba\:306e\:540d\:524d\:306a\:3069)\:3092\:3001" <>
      "\:30ab\:30bf\:30ab\:30ca\:3084\:65e5\:672c\:8a9e\:306b\:76f4\:3055\:305a\:539f\:6587\:306e\:7db4\:308a\:306e\:307e\:307e 1 \:3064\:4ee5\:4e0a\:5165\:308c\:3088\:3002[\:30e1\:30fc\:30eb]\:306b\:66f8\:304b\:308c\:3066\:3044\:306a\:3044\:3053\:3068\:306f\:66f8\:304f\:306a\:30025 \:884c\:306e\:5f62\:5f0f\:306f\:540c\:3058\:3002\n"];

(* re-anchoring trailer (2026-08-19): with the llama.cpp ROCm backend the local server
   answered from the state of the previous request; a closing line restating THIS mail's
   subject/sender right before generation wins that contest (24/24). It is a workaround
   that tolerates foreign state in the context, which the privacy-barrier design does not
   accept, so it is OFF by default; the root cause disappeared on the Vulkan runtime
   (24/24 clean without it). Opt in with $SourceVaultMailLLMReanchor = True when stuck on
   ROCm. *)
If[! ValueQ[$SourceVaultMailLLMReanchor], $SourceVaultMailLLMReanchor = False];
iSVMDPromptTrailer[spec_Association] :=
  If[! TrueQ[$SourceVaultMailLLMReanchor], "",
    "\n[\:518d\:78ba\:8a8d] \:4e0a\:306e[\:30e1\:30fc\:30eb]\:306e\:4ef6\:540d\:306f\:300c" <>
      StringTake[ToString@Lookup[spec, "subject", ""], UpTo[120]] <> "\:300d\:3001\:5dee\:51fa\:4eba\:306f\:300c" <>
      StringTake[ToString@Lookup[spec, "from", ""], UpTo[80]] <>
      "\:300d\:3002\:3053\:306e 1 \:901a\:3060\:3051\:3092\:5bfe\:8c61\:306b\:3001\:4ed6\:306e\:30e1\:30fc\:30eb\:3084\:4ee5\:524d\:306e\:5185\:5bb9\:3092\:6df7\:305c\:305a\:306b 5 \:884c\:3092\:51fa\:529b\:305b\:3088\:3002\n"];

(* <think>...</think> \:3092\:843d\:3068\:3059\:3002chat_template_kwargs \:306e enable_thinking:False \:3092\:7121\:8996\:3057\:3066
   \:601d\:8003\:3092 content \:306b\:6df7\:305c\:308b\:30e2\:30c7\:30eb\:304c\:3042\:308a\:3001\:601d\:8003\:4e2d\:306e\:300cCATEGORY: \:3053\:308c\:306f...\:300d\:3092\:5148\:306b
   \:62fe\:3063\:3066\:5168\:30d5\:30a3\:30fc\:30eb\:30c9\:304c\:58ca\:308c\:308b\:3002\:958b\:59cb\:30bf\:30b0\:304c\:30c6\:30f3\:30d7\:30ec\:30fc\:30c8\:5074\:3067\:6d88\:3048\:9589\:3058\:30bf\:30b0\:3060\:3051\:6b8b\:308b\:5f62\:306b\:3082\:5bfe\:5fdc\:3002 *)
iSVMDStripThinking[raw_String] :=
  Module[{t, u},
    t = StringReplace[raw, {
       RegularExpression["(?is)<think>.*?</think>"] -> "",
       RegularExpression["(?is)<thinking>.*?</thinking>"] -> "",
       RegularExpression["(?is)<reasoning>.*?</reasoning>"] -> ""}];
    If[StringContainsQ[t, "</think", IgnoreCase -> True],
      u = StringReplace[t, RegularExpression["(?is)^.*</think[^>]*>"] -> ""];
      If[StringTrim[u] =!= "", t = u]];
    StringTrim[t]];

(* "KEY: value" \:884c\:3092\:53d6\:308b\:3002\:7b87\:6761\:66f8\:304d\:8a18\:53f7\:30fbmarkdown \:5f37\:8abf ("**CATEGORY**: x")\:30fb\:5168\:89d2\:30b3\:30ed\:30f3\:3092\:8a31\:5bb9\:3002
   \:65e7\:5b9f\:88c5\:306f\:30ea\:30c6\:30e9\:30eb "CATEGORY:" + Whitespace \:5fc5\:9808\:3060\:3063\:305f\:305f\:3081\:3053\:308c\:3089\:3067\:5916\:308c\:3066\:3044\:305f\:3002 *)
iSVMDFieldLines[txt_String, key_String] :=
  StringTrim /@ StringCases[txt,
    RegularExpression["(?im)^[\\s>*_#\\-]*" <> key <> "[\\s*_]*[\:ff1a:][ \\t]*(.*)$"] :> "$1"];

iSVMDFirstNumber[s_String] :=
  With[{m = StringCases[s, RegularExpression["-?\\d+(?:\\.\\d+)?"], 1]},
    If[m === {}, Missing[], Quiet@Check[ToExpression[First[m]], Missing[]]]];

(* SUMMARY \:5148\:982d\:306e\:3014\:30ab\:30c6\:30b4\:30ea\:3015 (\:30d7\:30ed\:30f3\:30d7\:30c8\:3067\:6307\:5b9a\:3057\:305f\:8981\:7d04\:5f62\:5f0f) \[RightArrow] \:30c8\:30fc\:30af\:30f3\:3002
   CATEGORY \:884c\:304c\:4f7f\:3044\:7269\:306b\:306a\:3089\:306a\:304b\:3063\:305f\:3068\:304d\:306e\:6700\:5f8c\:306e\:780b\:3002 *)
$iSVMDSummaryTagCategory = <|
   "\:4f9d\:983c" -> "TaskRequest", "\:78ba\:8a8d" -> "Confirmation",
   "\:5831\:544a" -> "Report", "\:60c5\:5831" -> "InfoProvision",
   "\:96d1\:52d9" -> "Other", "\:3006\:5207" -> "TaskRequest"|>;

iSVMDCategoryFromSummary[sm_] :=
  If[! StringQ[sm], Missing["UnknownCategory"],
    With[{m = StringCases[sm, "\:3014" ~~ t : Except["\:3015"] .. ~~ "\:3015" :> t, 1]},
      If[m === {}, Missing["UnknownCategory"],
        Lookup[$iSVMDSummaryTagCategory, StringTrim[First[m]], Missing["UnknownCategory"]]]]];

iSVParseDerived[raw_String] :=
  Module[{txt, wr = Missing["NotParsed"], pv = Missing["NotParsed"],
      ct = Missing["NotParsed"], dl = Missing["NotParsed"], sm = "", m, v},
    txt = iSVMDStripThinking[raw];
    m = Join[iSVMDFieldLines[txt, "WORKREQUEST"], iSVMDFieldLines[txt, "PRIORITY"]];
    v = SelectFirst[iSVMDFirstNumber /@ m, NumericQ, Missing[]];
    If[NumericQ[v], wr = Clip[N[v], {0.0, 1.0}]];
    m = iSVMDFieldLines[txt, "PRIVACY"];
    v = SelectFirst[iSVMDFirstNumber /@ m, NumericQ, Missing[]];
    If[NumericQ[v], pv = Clip[N[v], {0.0, 1.0}]];
    (* \:884c\:304c\:8907\:6570\:3042\:308b\:3068\:304d\:306f\:300c\:6700\:521d\:306b\:8a9e\:5f59\:3078\:6b63\:898f\:5316\:3067\:304d\:305f\:884c\:300d\:3092\:63a1\:308b *)
    m = iSVMDFieldLines[txt, "CATEGORY"];
    If[m =!= {},
      ct = SelectFirst[iSVMDNormalizeCategory /@ m, StringQ, Missing["UnknownCategory"]]];
    m = iSVMDFieldLines[txt, "DEADLINE"];
    If[m =!= {},
      dl = SelectFirst[iSVMDNormalizeDeadline /@ m, StringQ,
         iSVMDNormalizeDeadline[First[m]]]];
    m = iSVMDFieldLines[txt, "SUMMARY"];
    If[m =!= {}, sm = First[m]];
    If[! StringQ[ct], ct = iSVMDCategoryFromSummary[sm]];
    <|"WorkRequest" -> wr, "PrivacyLevel" -> pv, "Category" -> ct, "Deadline" -> dl,
      "Summary" -> sm|>];

(* ---- output grounding gate (2026-08-19) ----
   A summary must be anchored in the mail it claims to describe. The 2026-08-19
   incident stored "SIG26 ..." as the summary of a Coursera promo because the LLM
   server answered from another request's cached tokens; nothing downstream could
   tell. The check is deterministic and cheap: take the anchor terms of the
   SUMMARY (Latin tokens >= 3 chars, character bigrams of kanji/katakana runs)
   and measure how many occur in subject+from+to+cc+body (whitespace removed,
   width-folded, case-folded). Grounded iff the hit ratio >= threshold OR one
   distinctive Latin anchor (>= 5 chars) sits in subject/from (English mails
   summarised in Japanese share little text but do name the sender/product).
   Empty summary = ungrounded ("NoSummary"). Anchor-less but non-empty summaries
   (injected test inferencers, "S") are vacuously grounded. *)
If[! ValueQ[$SourceVaultMailGroundingGate], $SourceVaultMailGroundingGate = True];
If[! ValueQ[$SourceVaultMailGroundingMinRatio], $SourceVaultMailGroundingMinRatio = 0.15];
If[! ValueQ[$SourceVaultMailDerivedMaxAttempts], $SourceVaultMailDerivedMaxAttempts = 6];
If[! ValueQ[$SourceVaultMailInferMaxAttempts], $SourceVaultMailInferMaxAttempts = 3];

$iSVMDGroundingStopwords = {"the", "and", "for", "with", "from", "that", "this", "you", "your",
   "mail", "email", "https", "http", "www", "com", "org", "net", "jp", "ac", "co", "html",
   "info", "news", "new", "all", "are", "not", "our", "have", "has", "will", "can", "get",
   "one", "two", "web", "url", "id", "re", "fw", "fwd"};

(* width-fold (full-width ASCII -> ASCII), drop all whitespace, case-fold *)
iSVMDGroundingNormalize[s_String] :=
  ToLowerCase@FromCharacterCode[
    DeleteCases[ToCharacterCode[s] /. c_Integer /; 65281 <= c <= 65374 :> c - 65248,
      _?(MemberQ[{9, 10, 11, 12, 13, 32, 160, 12288, 847, 8203, 8204, 8205, 65279}, #] &)]];
iSVMDGroundingNormalize[_] := "";

(* summary -> anchor terms. Latin tokens are cut BEFORE whitespace is stripped (else
   "Coursera Plus 40" glues into one unmatched token) and split on punctuation
   ("IEICE-ESS" -> ieice, ess); bigrams come from kanji/katakana runs. *)
iSVMDGroundingAnchors[summary_String] :=
  Module[{folded, s, latin, runs, bigrams},
    folded = ToLowerCase@FromCharacterCode[
       ToCharacterCode[summary] /. c_Integer /; 65281 <= c <= 65374 :> c - 65248];
    latin = DeleteDuplicates@Select[StringCases[folded, RegularExpression["[a-z0-9]+"]],
       StringLength[#] >= 3 && ! MemberQ[$iSVMDGroundingStopwords, #] &&
         ! StringMatchQ[#, DigitCharacter ..] &];
    s = iSVMDGroundingNormalize[summary];
    runs = StringCases[s, RegularExpression["[\\p{Han}\\p{Katakana}\:30fc]{2,}"]];
    bigrams = DeleteDuplicates@Flatten[(StringJoin /@ Partition[Characters[#], 2, 1]) & /@ runs];
    <|"Latin" -> latin, "Bigrams" -> bigrams|>];

(* mailspec-level check: <|Grounded, Score, Found, Total, HeaderHit, LatinHits, Reason|>.
   Grounded iff (a) anchor hit ratio >= threshold (halved when the body is empty/short:
   the summary can then only paraphrase the subject), or (b) a Latin anchor >= 4 chars
   sits in subject/from, or (c) >= 2 distinct Latin anchors >= 5 chars occur anywhere
   (English mails summarised in Japanese: bigrams cannot match, names/products do). *)
iSVMDGroundingCheck[mailspec_Association, summary_] :=
  Module[{sm, anchors, all, hay, head, bodyN, found, total, headerHit, latinHits, foreign, thr,
      score, grounded, reason},
    sm = If[StringQ[summary], summary, ""];
    If[StringTrim[sm] === "",
      Return[<|"Grounded" -> False, "Score" -> 0., "Found" -> 0, "Total" -> 0,
        "HeaderHit" -> False, "LatinHits" -> 0, "Reason" -> "NoSummary"|>]];
    anchors = iSVMDGroundingAnchors[sm];
    all = Join[anchors["Latin"], anchors["Bigrams"]];
    total = Length[all];
    If[total === 0,
      Return[<|"Grounded" -> True, "Score" -> Missing["NoAnchors"], "Found" -> 0, "Total" -> 0,
        "HeaderHit" -> False, "LatinHits" -> 0, "Reason" -> "NoAnchors"|>]];
    head = iSVMDGroundingNormalize[
       ToString@Lookup[mailspec, "subject", ""] <> " " <> ToString@Lookup[mailspec, "from", ""]];
    bodyN = iSVMDGroundingNormalize[ToString@Lookup[mailspec, "body", ""]];
    hay = head <> iSVMDGroundingNormalize[
       ToString@Lookup[mailspec, "to", ""] <> " " <> ToString@Lookup[mailspec, "cc", ""]] <> bodyN;
    found = Count[all, a_String /; StringContainsQ[hay, a]];
    headerHit = AnyTrue[anchors["Latin"], StringLength[#] >= 4 && StringContainsQ[head, #] &];
    latinHits = Count[anchors["Latin"], a_String /; StringLength[a] >= 5 && StringContainsQ[hay, a]];
    (* foreign anchors: Latin proper-noun-like tokens (>= 3 chars, stopwords excluded)
       that occur nowhere in the mail. Calibrated on 1468 real records: 16 hits (1.1%),
       the contaminations among them being "Coursera"/"Owl"/"Zoom"/"manaba"/"jetro"
       leaks; the rest (LMS, FIFA2026, Word, ...) are legitimate inference. Not a hard
       reject but a retry trigger + Suspect mark, so the cost of a false hit is one
       extra ~10 s call. *)
    foreign = Select[anchors["Latin"], StringLength[#] >= 3 && ! StringContainsQ[hay, #] &];
    thr = If[StringLength[bodyN] >= 200, $SourceVaultMailGroundingMinRatio,
       $SourceVaultMailGroundingMinRatio/2];
    score = N[found/total];
    grounded = score >= thr || headerHit || latinHits >= 2;
    reason = Which[
      ! grounded, "Ungrounded",
      score >= thr, "Ratio",
      headerHit, "HeaderAnchor",
      True, "LatinAnchors"];
    <|"Grounded" -> grounded, "Score" -> Round[score, 0.01], "Found" -> found, "Total" -> total,
      "HeaderHit" -> headerHit, "LatinHits" -> latinHits, "ForeignAnchors" -> foreign,
      "Suspect" -> (grounded && foreign =!= {}), "Reason" -> reason|>];

SourceVaultMailDerivedGroundingCheck[mailspec_Association, summary_] :=
  iSVMDGroundingCheck[mailspec, summary];
SourceVaultMailDerivedGroundingCheck[snap_Association] :=
  Module[{spec = iSVSnapMailspecPlain[snap], sm},
    sm = Lookup[Lookup[snap, "Derived", <||>], "Summary", ""];
    If[Lookup[spec, "_bodyStatus", "Error"] =!= "Ok",
      Return[<|"Grounded" -> Missing["BodyUnavailable"], "Score" -> Missing["BodyUnavailable"],
        "Reason" -> "BodyUnavailable"|>]];
    Append[iSVMDGroundingCheck[spec, sm], "RecordId" -> Lookup[snap, "RecordId", Missing[]]]];

iSVMDInferOnce[mailspec_Association] :=
  Module[{llm, ask, raw, hard = $SourceVaultMailLLMPromptTokenHardMax, n, body, budget0, budget1},
    llm = iSVResolveLocalLLM[];
    ask[] := If[Lookup[llm, "Confirmed", True] === False,
      iSVQueryLMStudio[iSVDerivePrompt[mailspec], llm["URL"], llm["Model"], False],
      iSVQueryLMStudio[iSVDerivePrompt[mailspec], llm["URL"], llm["Model"]]];
    (* rule 107 (2026-11-06): 本文の PL はこの推論で決まるので、未知 = 1.0 として送信先の上限を
       確かめる (Subnet を信用していない同じ LAN の別機は 0.25)。 *)
    If[FailureQ[iSVLocalLLMAccessDenial[llm, 1.0]], Return[Missing["AccessLevelExceeded"]]];
    $iSVMDLastPromptTokens = Missing["NotAvailable"];
    raw = ask[];
    If[! StringQ[raw] || raw === "", Return[Missing["LLMUnavailable"]]];
    (* the server's own count is authoritative: over the hard max the answer may be
       another mail's (batch-boundary state leak) -> shrink the estimated budget by the
       measured ratio and ask again once. (Cutting the raw body is not enough: the
       estimator's own cut would land on the same point again.) *)
    n = $iSVMDLastPromptTokens; body = Lookup[mailspec, "body", ""];
    If[IntegerQ[hard] && hard > 0 && IntegerQ[n] && n > hard && StringQ[body] && StringLength[body] > 200,
      budget0 = If[IntegerQ[$SourceVaultMailLLMPromptTokenBudget] && $SourceVaultMailLLMPromptTokenBudget > 0,
        $SourceVaultMailLLMPromptTokenBudget, iSVMDEstimateTokens[iSVDerivePrompt[mailspec]]];
      budget1 = Max[600, Floor[budget0 (hard - 200)/n]];
      Block[{$SourceVaultMailLLMPromptTokenBudget = budget1},
        raw = ask[]];
      If[! StringQ[raw] || raw === "", Return[Missing["LLMUnavailable"]]]];
    iSVParseDerived[raw]];

SourceVaultMailInferDerived[mailspec_Association] :=
  Module[{parsed, gc, parsed2, gc2, rejected = {}},
    parsed = iSVMDInferOnce[mailspec];
    If[MissingQ[parsed],
      Return[<|"Status" -> "Error", "Reason" -> If[parsed === Missing["AccessLevelExceeded"], "AccessLevelExceeded", "LLMUnavailable"],
        "WorkRequest" -> Missing["NotGenerated"], "PrivacyLevel" -> Missing["NotGenerated"],
        "Category" -> Missing["NotGenerated"], "Deadline" -> Missing["NotGenerated"],
        "Summary" -> Missing["NotGenerated"]|>]];
    If[! TrueQ[$SourceVaultMailGroundingGate], Return[Append[parsed, "Status" -> "Ok"]]];
    gc = iSVMDGroundingCheck[mailspec, parsed["Summary"]];
    If[TrueQ[gc["Grounded"]] && ! TrueQ[gc["Suspect"]],
      Return[Join[parsed, <|"Status" -> "Ok", "Grounding" -> gc|>]]];
    If[TrueQ[gc["Grounded"]],
      (* grounded but carrying a proper noun the mail never mentions (partial leak, e.g.
         "Coursera Plus and Logitech ..." for a Logitech mail): one retry, keep the
         answer with fewer foreign anchors; whichever survives with foreign anchors is
         stored as Suspect (visible, re-derivable via Refresh -> "Ungrounded") *)
      parsed2 = iSVMDInferOnce[mailspec];
      If[MissingQ[parsed2],
        Return[Join[parsed, <|"Status" -> "Ok", "Grounding" -> gc|>]]];
      gc2 = iSVMDGroundingCheck[mailspec, parsed2["Summary"]];
      If[TrueQ[gc2["Grounded"]] &&
          Length[Lookup[gc2, "ForeignAnchors", {}]] < Length[Lookup[gc, "ForeignAnchors", {}]],
        Return[Join[parsed2, <|"Status" -> "Ok", "Grounding" -> gc2,
          "Rejected" -> {parsed["Summary"]}|>]],
        Return[Join[parsed, <|"Status" -> "Ok", "Grounding" -> gc,
          "Rejected" -> {parsed2["Summary"]}|>]]]];
    (* immediate retries: the server-side leak is stochastic (the same 2199-token TA/SA
       prompt came back as Coursera once and as TA/SA the next time), so re-asking is
       worth ~12 s each; a genuine hallucination is usually reproduced and still ends
       in UngroundedOutput. $SourceVaultMailInferMaxAttempts calls in total. *)
    rejected = {parsed["Summary"]};
    Do[
      parsed2 = iSVMDInferOnce[Append[mailspec, "_groundingRetry" -> True]];
      If[MissingQ[parsed2],
        Return[<|"Status" -> "Error", "Reason" -> "UngroundedOutput", "Grounding" -> gc,
          "Rejected" -> rejected, "Attempts" -> k - 1|>, Module]];
      gc2 = iSVMDGroundingCheck[mailspec, parsed2["Summary"]];
      If[TrueQ[gc2["Grounded"]],
        Return[Join[parsed2, <|"Status" -> "Ok", "Grounding" -> gc2, "Rejected" -> rejected|>], Module]];
      rejected = Append[rejected, parsed2["Summary"]]; gc = gc2,
      {k, 2, Max[2, $SourceVaultMailInferMaxAttempts]}];
    <|"Status" -> "Error", "Reason" -> "UngroundedOutput", "Grounding" -> gc,
      "Rejected" -> rejected, "Attempts" -> Length[rejected]|>];

(* ---- \:91cd\:8981\:5ea6\:306e\:69cb\:9020\:7684\:8a08\:7b97: \:30b0\:30eb\:30fc\:30d7\:91cd\:307f config + To/Cc \:4f4d\:7f6e + ML \:5224\:5b9a + LLM \:4f9d\:983c\:5ea6 ---- *)
(* \:30b0\:30eb\:30fc\:30d7\:91cd\:307f config (\:6c38\:7d9a\:5316\:3001\:30e1\:30fc\:30eb\:30a2\:30ab\:30a6\:30f3\:30c8\:3068\:540c\:3058 vault config \:65b9\:5f0f) *)
If[! AssociationQ[$iSVMDPriorityGroups], $iSVMDPriorityGroups = <||>];
If[! ValueQ[$iSVMDPriorityGroupsLoaded], $iSVMDPriorityGroupsLoaded = False];
iSVMDPriorityGroupsPath[] := FileNameJoin[{iSVMDMailConfigRoot[], "prioritygroups.jsonl"}];
SourceVaultPriorityGroupsLoad[] :=
  Module[{path = iSVMDPriorityGroupsPath[], txt, recs},
    txt = If[FileExistsQ[path], Quiet@Check[Import[path, "Text", CharacterEncoding -> "ISO8859-1"], ""], ""];
    recs = If[! StringQ[txt] || StringTrim[txt] === "", {},
       DeleteCases[(Quiet@Check[ImportString[#, "RawJSON"], $Failed] &) /@
          Select[StringSplit[txt, "\n"], StringTrim[#] =!= "" &], $Failed]];
    recs = Select[recs, AssociationQ];
    $iSVMDPriorityGroups = Association[
       (ToString@Lookup[#, "Group", ""] -> N@Lookup[#, "Weight", 0.4]) & /@ recs];
    $iSVMDPriorityGroupsLoaded = True;
    <|"Status" -> "Loaded", "Count" -> Length[$iSVMDPriorityGroups]|>];
iSVMDPriorityGroupsSave[] :=
  Module[{path = iSVMDPriorityGroupsPath[], dir, lines},
    dir = DirectoryName[path];
    If[! DirectoryQ[dir], CreateDirectory[dir, CreateIntermediateDirectories -> True]];
    lines = (ExportString[<|"Group" -> #, "Weight" -> $iSVMDPriorityGroups[#]|>,
        "RawJSON", "Compact" -> True] &) /@ Keys[$iSVMDPriorityGroups];
    Export[path, StringRiffle[lines, "\n"] <> If[lines === {}, "", "\n"], "Text",
      CharacterEncoding -> "ISO8859-1"];
    <|"Status" -> "Saved", "Count" -> Length[$iSVMDPriorityGroups]|>];
iSVMDPriorityGroupsEnsureLoaded[] :=
  If[! TrueQ[$iSVMDPriorityGroupsLoaded], SourceVaultPriorityGroupsLoad[]];
Options[SourceVaultSetPriorityGroupWeight] = {"Persist" -> True};
SourceVaultSetPriorityGroupWeight[group_String, weight_?NumericQ, OptionsPattern[]] :=
  (iSVMDPriorityGroupsEnsureLoaded[];
   AssociateTo[$iSVMDPriorityGroups, group -> N@Clip[weight, {0., 1.}]];
   If[TrueQ[OptionValue["Persist"]], iSVMDPriorityGroupsSave[]];
   <|"Status" -> "Set", "Group" -> group, "Weight" -> N@Clip[weight, {0., 1.}]|>);
SourceVaultPriorityGroupWeights[] := (iSVMDPriorityGroupsEnsureLoaded[]; $iSVMDPriorityGroups);
SourceVaultGroupWeightFor[group_] :=
  (iSVMDPriorityGroupsEnsureLoaded[]; Lookup[$iSVMDPriorityGroups, group, Missing["NotSet"]]);

(* \:69cb\:9020\:30b7\:30b0\:30ca\:30eb *)
$iSVMDDefaultSenderWeight = 0.4;
$iSVMDBulkPatterns = {"no-reply", "noreply", "no_reply", "do-not-reply",
   "donotreply", "do_not_reply", "mailer-daemon", "mailerdaemon", "bounce",
   "notification", "notifications", "newsletter"};

iSVMDOwnerPosition[snap_Association] :=
  Module[{owner = iSVMDOwnerEmails[], md = Lookup[snap, "MailMetadataPublic", <||>], toE, ccE},
    If[owner === {}, Return["Unknown"]];
    toE = ToLowerCase /@ SourceVaultMailParseEmails[ToString@Lookup[md, "To", ""]];
    ccE = ToLowerCase /@ SourceVaultMailParseEmails[ToString@Lookup[md, "Cc", ""]];
    Which[IntersectingQ[owner, toE], "To", IntersectingQ[owner, ccE], "Cc", True, "Bulk"]];

iSVMDBulkQ[snap_Association] :=
  Module[{md = Lookup[snap, "MailMetadataPublic", <||>], from, nRecip},
    from = ToLowerCase@ToString@Lookup[md, "From", ""];
    nRecip = Length[SourceVaultMailParseEmails[ToString@Lookup[md, "To", ""]]] +
       Length[SourceVaultMailParseEmails[ToString@Lookup[md, "Cc", ""]]];
    StringContainsQ[from, Alternatives @@ $iSVMDBulkPatterns] || nRecip >= 8];

(* \:53d7\:4fe1\:8005\:30d9\:30fc\:30b9\:306e\:6c7a\:5b9a\:7684 privacy \:30d5\:30ed\:30a2 (defense-in-depth)\:3002\:30aa\:30fc\:30ca\:30fc\:304c\:76f4\:63a5\:306e To/Cc \:53d7\:4fe1\:8005\:3067\:3001
   \:975e bulk\:30fb\:5c11\:6570\:5b9b\:306e\:30e1\:30fc\:30eb = \:500b\:4eba/\:5c0f\:30b0\:30eb\:30fc\:30d7\:901a\:4fe1\:3068\:307f\:306a\:3057 PrivacyLevel \:306e\:4e0b\:9650\:3092\:4fdd\:8a3c\:3059\:308b\:3002
   LLM \:63a8\:8ad6\:304c\:500b\:4eba\:30e1\:30fc\:30eb\:306e privacy \:3092\:4e0b\:3052\:904e\:304e\:3066\:3082 gate \:5074 (cloud) \:306b\:6f0f\:308c\:306b\:304f\:304f\:3059\:308b\:3002
   ML/\:4e00\:6589\:914d\:4fe1\:306f\:30aa\:30fc\:30ca\:30fc\:304c To/Cc \:306b\:5165\:3089\:305a position="Bulk" \:306b\:306a\:308b\:306e\:3067 floor \:5bfe\:8c61\:5916\:3002
   owner \:672a\:8a2d\:5b9a (position="Unknown") \:3084 bulk\:30fb\:591a\:6570\:5b9b\:306f 0.0 (floor \:306a\:3057)\:3002 *)
iSVMDRecipientPrivacyFloor[snap_Association] :=
  Module[{md, pos, nRecip},
    If[$SourceVaultMailPersonalPrivacyFloor <= 0. || iSVMDBulkQ[snap], Return[0.]];
    pos = iSVMDOwnerPosition[snap];
    If[! MemberQ[{"To", "Cc"}, pos], Return[0.]];
    md = Lookup[snap, "MailMetadataPublic", <||>];
    nRecip = Length[SourceVaultMailParseEmails[ToString@Lookup[md, "To", ""]]] +
       Length[SourceVaultMailParseEmails[ToString@Lookup[md, "Cc", ""]]];
    If[1 <= nRecip <= $iSVMDPersonalRecipientMax, N@$SourceVaultMailPersonalPrivacyFloor, 0.]];

SourceVaultMailRecipientPrivacyFloor[snap_Association] := iSVMDRecipientPrivacyFloor[snap];
SourceVaultMailRecipientPrivacyFloor[_] := 0.;

iSVMDSenderEntity[snap_Association] :=
  Quiet@Check[
    If[Length[DownValues[SourceVault`SourceVaultGetEntity]] === 0, Missing["NoIdentity"],
      Module[{fid = Lookup[Lookup[snap, "AddressBookRefs", <||>], "FromIdentifier", Missing[]],
          fromEmail, idf, ent},
        If[! StringQ[fid],
          fromEmail = First[Append[
             SourceVaultMailParseEmails[ToString@Lookup[snap["MailMetadataPublic"], "From", ""]], ""]];
          If[fromEmail =!= "",
            With[{f = SourceVault`SourceVaultFindIdentifier["Email", fromEmail]},
              If[AssociationQ[f], fid = f["IdentifierId"]]]]];
        If[! StringQ[fid], Return[Missing["NoSender"], Module]];
        idf = SourceVault`SourceVaultGetIdentifier[fid];
        If[! AssociationQ[idf], Return[Missing["NoSender"], Module]];
        ent = Lookup[idf, "EntityRef", Missing[]];
        If[StringQ[ent], SourceVault`SourceVaultGetEntity[ent], Missing["Unlinked"]]]],
    Missing["NoIdentity"]];

iSVMDSenderWeight[snap_Association] :=
  Module[{ent = iSVMDSenderEntity[snap], pw, grp, gw},
    If[! AssociationQ[ent], Return[$iSVMDDefaultSenderWeight]];
    pw = Lookup[ent, "PriorityWeight", Missing[]];
    If[NumericQ[pw], Return[N@Clip[pw, {0., 1.}]]];
    grp = Lookup[ent, "Group", Missing[]];
    If[StringQ[grp], gw = SourceVaultGroupWeightFor[grp];
      If[NumericQ[gw], Return[N@Clip[gw, {0., 1.}]]]];
    $iSVMDDefaultSenderWeight];

SourceVaultMailComputePriority[snap_Association, workRequest_: Missing[], category_: Missing[]] :=
  Module[{sw, pos, bulk, wr, posAdj, bulkAdj, catAdj, pri},
    sw = iSVMDSenderWeight[snap];
    pos = iSVMDOwnerPosition[snap];
    bulk = iSVMDBulkQ[snap];
    wr = If[NumericQ[workRequest], Clip[N[workRequest], {0., 1.}], 0.0];
    posAdj = Which[pos === "To", 0.15, pos === "Cc", 0.0, pos === "Bulk", -0.25, True, 0.0];
    bulkAdj = If[bulk, -0.15, 0.0];
    (* LLM \:30ab\:30c6\:30b4\:30ea Notice (\:6a5f\:68b0\:7684\:901a\:77e5\:30fb\:4e00\:6589\:914d\:4fe1\:30fb\:5e83\:544a) \:306f\:5f37\:3044\:6e1b\:70b9\:3002
       DM \:306f\:30aa\:30fc\:30ca\:30fc\:500b\:4eba\:304c To \:306b\:5165\:308b\:305f\:3081 posAdj +0.15 \:304c\:5e83\:544a\:3092\:6301\:3061\:4e0a\:3052\:3066\:3057\:307e\:3046
       (\:672a\:77e5\:9001\:4fe1\:8005 0.4 + To 0.15 = 0.55)\:3002Notice -0.30 \:3067 0.25 \:306b\:843d\:3068\:3059\:3002
       \:4ed6\:30ab\:30c6\:30b4\:30ea\:306f WorkRequest \:304c\:65e2\:306b\:53cd\:6620\:3059\:308b\:306e\:3067\:52a0\:6e1b\:70b9\:3057\:306a\:3044\:3002 *)
    catAdj = If[category === "Notice", -0.30, 0.0];
    pri = Clip[sw + 0.30 wr + posAdj + bulkAdj + catAdj, {0.0, 1.0}];
    <|"Priority" -> Round[pri, 0.01],
      "Components" -> <|"SenderWeight" -> sw, "OwnerPosition" -> pos, "Bulk" -> bulk,
         "WorkRequest" -> wr, "Category" -> category,
         "PositionAdj" -> posAdj, "BulkAdj" -> bulkAdj, "CategoryAdj" -> catAdj|>|>];

SourceVaultMailExplainPriority[snap_Association] :=
  SourceVaultMailComputePriority[snap,
    Quiet@Check[snap["Derived"]["WorkRequest"], Missing[]],
    Quiet@Check[With[{c = snap["Derived"]["Category"]}, If[StringQ[c], c, Missing[]]], Missing[]]];

(* ---- classification-feedback seam + user override enforcement ----
   Derived.UserOverride holds the fields a human pinned by hand
   (SourceVaultMailCorrect). They must survive re-inference and every
   recomputation, so the order everywhere is: structural/LLM value ->
   $SourceVaultMailDerivedAdjuster (rules + learned posterior) -> user override
   as the last word. Absent adjuster and absent override = old behaviour. *)
If[! ValueQ[$SourceVaultMailDerivedAdjuster], $SourceVaultMailDerivedAdjuster = None];

iSVMDDerivedOverrideOf[d_Association] :=
  With[{o = Lookup[d, "UserOverride", <||>]}, If[AssociationQ[o], o, <||>]];

iSVMDApplyDerivedAdjuster[snap_Association, d_Association] :=
  If[$SourceVaultMailDerivedAdjuster === None, d,
    With[{r = Quiet@Check[$SourceVaultMailDerivedAdjuster[snap, d], $Failed]},
      If[AssociationQ[r], r, d]]];

iSVMDApplyUserOverride[snap_Association, d0_Association] :=
  Module[{d = d0, ov = iSVMDDerivedOverrideOf[d0], recompute = False, cp, adj},
    If[ov === <||>, Return[d0]];
    If[StringQ[Lookup[ov, "Category", Missing[]]],
      d["Category"] = ov["Category"]; recompute = True];
    If[NumericQ[Lookup[ov, "WorkRequest", Missing[]]],
      d["WorkRequest"] = N@Clip[ov["WorkRequest"], {0., 1.}]; recompute = True];
    (* a pinned category changes the structural priority term, so recompute
       unless the priority itself is pinned; keep the learned adjustment *)
    If[recompute && ! KeyExistsQ[ov, "Priority"],
      cp = SourceVaultMailComputePriority[snap, Lookup[d, "WorkRequest", Missing[]],
         With[{c = Lookup[d, "Category", Missing[]]}, If[StringQ[c], c, Missing[]]]];
      adj = iSVMDNum[
         Lookup[Lookup[d, "FeedbackAdjustment", <||>], "PriorityAdjust", 0], 0.];
      d["Priority"] = Round[Clip[cp["Priority"] + adj, {0., 1.}], 0.01];
      d["PriorityComponents"] = cp["Components"]];
    If[NumericQ[Lookup[ov, "Priority", Missing[]]],
      d["Priority"] = N@Clip[ov["Priority"], {0., 1.}]];
    If[NumericQ[Lookup[ov, "PrivacyLevel", Missing[]]],
      d["PrivacyLevel"] = N@Clip[ov["PrivacyLevel"], {0., 1.}]];
    If[KeyExistsQ[ov, "Deadline"], d["Deadline"] = ov["Deadline"]];
    d];

(* the deterministic recipient privacy floor binds the LEARNED value too
   (defense in depth). Only an explicit human override may go below it, and
   that decision is recorded in the feedback ledger. *)
iSVMDPostProcessDerived[snap_Association, d_Association] :=
  Module[{d1 = iSVMDApplyDerivedAdjuster[snap, d], ov = iSVMDDerivedOverrideOf[d]},
    If[! KeyExistsQ[ov, "PrivacyLevel"] && NumericQ[Lookup[d1, "PrivacyLevel", Missing[]]],
      d1["PrivacyLevel"] = Max[d1["PrivacyLevel"], iSVMDRecipientPrivacyFloor[snap]]];
    iSVMDApplyUserOverride[snap, d1]];

(* \:512a\:5148\:5ea6\:5f0f\:306e\:5909\:66f4\:3092\:65e2\:51e6\:7406 snapshot \:306b\:53cd\:6620\:3059\:308b (LLM \:4e0d\:8981\:30fb\:9ad8\:901f)\:3002
   \:5bfe\:8c61\:306f PriorityComponents \:3092\:6301\:3064\:3082\:306e = \:904e\:53bb\:306b\:69cb\:9020\:8a08\:7b97\:3067 Priority \:3092\:51fa\:3057\:305f\:3082\:306e\:3002
   legacy maildb \:7531\:6765\:306e Priority (PriorityComponents \:7121\:3057) \:306f\:6709\:610f\:306a\:5225\:30bd\:30fc\:30b9\:306a\:306e\:3067\:89e6\:3089\:306a\:3044\:3002 *)
Options[SourceVaultMailRecomputePriorities] = {"Persist" -> True};
SourceVaultMailRecomputePriorities[OptionsPattern[]] :=
  Module[{snaps = SourceVaultMailSnapshotList[], n = 0, changed = 0},
    Do[
      Module[{d = Lookup[snap, "Derived", <||>], d2, wr, ct, cp, s2},
        If[! KeyExistsQ[d, "PriorityComponents"], Continue[]];
        n++;
        wr = Lookup[d, "WorkRequest", Missing[]];
        ct = With[{c = Lookup[d, "Category", Missing[]]}, If[StringQ[c], c, Missing[]]];
        cp = SourceVaultMailComputePriority[snap, wr, ct];
        d2 = d;
        d2["Priority"] = cp["Priority"];
        d2["PriorityComponents"] = cp["Components"];
        (* feedback layer + user override, so a recompute never silently drops
           a hand correction. The audit field alone is not a change (no churn). *)
        d2 = iSVMDPostProcessDerived[snap, d2];
        If[KeyDrop[d2, "FeedbackAdjustment"] =!= KeyDrop[d, "FeedbackAdjustment"],
          s2 = snap; s2["Derived"] = d2;
          SourceVaultMailSnapshotPut[s2, "Persist" -> False];
          changed++]],
      {snap, snaps}];
    If[TrueQ[OptionValue["Persist"]] && changed > 0, SourceVaultMailStoreSave["All" -> False]];
    <|"Status" -> "Ok", "Eligible" -> n, "Recomputed" -> changed,
      "Total" -> Length[snaps]|>];

(* snapshot \:306b\:6d3e\:751f\:7d50\:679c\:3092\:9069\:7528\:3002\:512a\:5148\:5ea6\:306f\:69cb\:9020\:7684\:306b\:8a08\:7b97(LLM \:306f WorkRequest \:306e\:307f)\:3002 *)
iSVApplyDerived[snap_Association, res_Association] :=
  Module[{d = Lookup[snap, "Derived", <||>], s2 = snap, wr, cp, ct},
    (* \:65e7 LLM \:306e Priority \:306f WorkRequest \:306e\:4ee3\:7406\:3068\:3057\:3066\:6271\:3046(\:5f8c\:65b9\:4e92\:63db) *)
    wr = Lookup[res, "WorkRequest", Lookup[res, "Priority", Missing[]]];
    (* \:30ab\:30c6\:30b4\:30ea\:306f\:8a9e\:5f59\:3078\:6b63\:898f\:5316\:3057\:3066\:4fdd\:5b58 (\:6ce8\:5165 Inferencer \:306e\:65e5\:672c\:8a9e\:5024\:3082\:53d7\:3051\:308b)\:3002
       \:512a\:5148\:5ea6\:8a08\:7b97\:306b\:3082\:6e21\:3059 (Notice = DM/\:4e00\:6589\:914d\:4fe1 \:306f\:6e1b\:70b9)\:3002 *)
    ct = iSVMDNormalizeCategory[Lookup[res, "Category", Missing[]]];
    cp = SourceVaultMailComputePriority[snap, wr, If[StringQ[ct], ct, Missing[]]];
    d["Priority"] = cp["Priority"];
    d["PriorityComponents"] = cp["Components"];
    If[NumericQ[wr], d["WorkRequest"] = N@Clip[wr, {0., 1.}]];
    (* LLM \:63a8\:8ad6 PL \:306b\:53d7\:4fe1\:8005\:30d9\:30fc\:30b9\:306e\:6c7a\:5b9a\:7684\:30d5\:30ed\:30a2\:3092 additive(Max)\:9069\:7528=\:500b\:4eba\:30e1\:30fc\:30eb\:306e\:904e\:5c0f privacy \:3092\:9632\:3050 *)
    If[NumericQ[res["PrivacyLevel"]],
      d["PrivacyLevel"] = Max[res["PrivacyLevel"], iSVMDRecipientPrivacyFloor[snap]];
      (* a fresh value carries no learned adjustment: the audit record of the old
         one holds the base the adjuster would otherwise start from *)
      d = KeyDrop[d, "FeedbackAdjustment"]];
    If[StringQ[ct], d["Category"] = ct];
    (* \:3006\:5207\:306f\:30ad\:30fc\:304c\:5728\:308b\:3068\:304d\:3060\:3051\:66f4\:65b0: \:518d\:51e6\:7406\:3067\:300c\:3006\:5207\:306a\:3057\:300d\:306b\:306a\:308c\:3070 Missing \:3067\:4e0a\:66f8\:304d\:3001
       Deadline \:975e\:5bfe\:5fdc\:306e\:65e7 Inferencer \:3067\:306f\:65e2\:5b58\:5024\:3092\:4fdd\:6301\:3002 *)
    If[KeyExistsQ[res, "Deadline"],
      d["Deadline"] = With[{dl = res["Deadline"]},
         Which[
           StringQ[dl], With[{n = iSVMDNormalizeDeadline[dl]}, If[StringQ[n], n, dl]],
           MatchQ[dl, Missing["None"]], Missing["None"],
           True, Lookup[d, "Deadline", Missing["NotGenerated"]]]]];
    If[StringQ[res["Summary"]], d["Summary"] = res["Summary"]];
    (* a fresh result supersedes any earlier grounding verdict / attempt counters;
       iSVMDStampGrounding re-stamps them when the inferencer reports a check *)
    d = KeyDrop[d, {"DerivedGrounding", "DerivedGroundingScore", "DerivedAttempts",
       "DerivedLastReason", "DerivedLastAttemptAt"}];
    d["DerivedStatus"] = "Processed";
    d["DerivedSource"] = "LocalLLM+Structured";
    (* rules + learned posterior, then the user override as the last word *)
    d = iSVMDPostProcessDerived[snap, d];
    s2["Derived"] = d; s2];

(* ---- mailspec enricher \:767b\:9332 (\:62e1\:5f35\:30dd\:30a4\:30f3\:30c8) ----
   \:30b5\:30de\:30ea\:30fc\:4f5c\:6210 (\:6d3e\:751f) \:306e\:3068\:304d\:3060\:3051\:547c\:3070\:308c\:308b\:3002\:767b\:9332\:304c\:7121\:3051\:308c\:3070\:5b8c\:5168\:7d20\:901a\:3057\:3067
   SourceVault \:5358\:4f53\:306e\:52d5\:4f5c\:306f\:5909\:308f\:3089\:306a\:3044\:3002enricher \:304c\:672c\:6587\:3092\:62e1\:5f35\:3057\:3066\:3082\:4fdd\:5b58
   \:30ec\:30b3\:30fc\:30c9\:306f\:6a19\:6e96\:5f62\:5f0f\:306e\:307e\:307e (Derived.DerivedEnrichment \:306b\:540d\:524d\:304c\:4ed8\:304f\:306e\:307f\:3002
   \:6697\:53f7\:5316\:6e08\:307f body \:306f\:5909\:66f4\:3057\:306a\:3044)\:3002 *)
If[! AssociationQ[$iSVMDMailspecEnrichers], $iSVMDMailspecEnrichers = <||>];

SourceVaultRegisterMailspecEnricher[name_String, f_] :=
  (AssociateTo[$iSVMDMailspecEnrichers, name -> f];
   <|"Status" -> "Registered", "Name" -> name|>);
SourceVaultUnregisterMailspecEnricher[name_String] :=
  ($iSVMDMailspecEnrichers = KeyDrop[$iSVMDMailspecEnrichers, name];
   <|"Status" -> "Unregistered", "Name" -> name|>);
SourceVaultMailspecEnrichers[] := Keys[$iSVMDMailspecEnrichers];

(* --- post-fetch hook: SourceVaultMailFetchNew \:5b8c\:4e86\:6642\:306b f[mbox, fetchResult] \:3092\:547c\:3076\:3002
   \:53d6\:308a\:8fbc\:307f\:5f8c\:306e\:6d3e\:751f\:51e6\:7406 (mining \:306e\:8457\:8005\:62bd\:51fa\:306a\:3069) \:3092 maildb \:306b\:4f9d\:5b58\:3055\:305b\:305a\:306b\:7d50\:7dda\:3059\:308b\:305f\:3081\:306e\:62e1\:5f35\:70b9\:3002
   hook \:306e\:5931\:6557\:306f fetch \:3092\:58ca\:3055\:306a\:3044 (Quiet@Check)\:3002\:672a\:767b\:9332\:306a\:3089\:5b8c\:5168\:7d20\:901a\:3057\:3002 *)
If[! AssociationQ[$iSVMDPostFetchHooks], $iSVMDPostFetchHooks = <||>];
SourceVaultRegisterPostFetchHook[name_String, f_] :=
  (AssociateTo[$iSVMDPostFetchHooks, name -> f];
   <|"Status" -> "Registered", "Name" -> name|>);
SourceVaultUnregisterPostFetchHook[name_String] :=
  ($iSVMDPostFetchHooks = KeyDrop[$iSVMDPostFetchHooks, name];
   <|"Status" -> "Unregistered", "Name" -> name|>);
SourceVaultPostFetchHooks[] := Keys[$iSVMDPostFetchHooks];
iSVMDRunPostFetchHooks[mbox_String, result_Association] :=
  KeyValueMap[Function[{nm, f}, Quiet @ Check[f[mbox, result], $Failed]], $iSVMDPostFetchHooks];

iSVMDEnrichMailspec[spec_Association, snap_Association] :=
  Module[{s = spec, applied = {}},
    KeyValueMap[
      Function[{name, f},
        Module[{r = Quiet@Check[f[s, snap], $Failed]},
          If[AssociationQ[r] && r =!= s, applied = Append[applied, name]; s = r]]],
      $iSVMDMailspecEnrichers];
    If[applied =!= {}, s["_enrichedBy"] = applied];
    s];

(* \:6d3e\:751f\:30ec\:30b3\:30fc\:30c9\:306b enrichment \:540d\:3092\:8a18\:9332 (\:900f\:660e\:6027\:306e\:305f\:3081\:306e\:8ffd\:52a0\:30ad\:30fc\:306e\:307f) *)
iSVMDStampEnrichment[snap_Association, spec_Association] :=
  With[{names = Lookup[spec, "_enrichedBy", Missing[]]},
    If[! ListQ[names] || names === {}, snap,
      Module[{s2 = snap, d = Lookup[snap, "Derived", <||>]},
        d["DerivedEnrichment"] = names; s2["Derived"] = d; s2]]];

(* plain mailspec (no enrichers): what the record itself says. Used by the grounding
   check and as the base of iSVSnapMailspec. *)
iSVSnapMailspecPlain[snap_Association] :=
  Module[{md = Lookup[snap, "MailMetadataPublic", <||>], bodyR},
    bodyR = SourceVaultMailSnapshotDecryptBody[snap];
    <|"date" -> ToString@Lookup[md, "Date", ""],
      "subject" -> ToString@Lookup[md, "Subject", ""],
      "from" -> ToString@Lookup[md, "From", ""],
      "to" -> ToString@Lookup[md, "To", ""],
      "cc" -> ToString@Lookup[md, "Cc", ""],
      (* \:8981\:7d04\:30fb\:30ab\:30c6\:30b4\:30ea\:30fb\:3006\:5207\:306a\:3069\:306e\:6d3e\:751f\:306f\:8aad\:3081\:308b\:5e73\:6587\:304b\:3089 (\:65e7 snapshot \:306e\:751f HTML \:5bfe\:7b56\:3002
         \:65b0 ingest \:306f\:65e2\:306b readable \:306a\:306e\:3067\:51aa\:7b49)\:3002 *)
      "body" -> If[Lookup[bodyR, "Status", ""] === "Ok", iSVUIReadableBody[bodyR["Body"]], ""],
      "_bodyStatus" -> Lookup[bodyR, "Status", "Error"]|>];

iSVSnapMailspec[snap_Association] :=
  iSVMDEnrichMailspec[iSVSnapMailspecPlain[snap], snap];

Options[SourceVaultInferMailDerivedBatch] = {
   "MBox" -> Automatic, "Limit" -> 50, "DateFrom" -> Automatic, "DateTo" -> Automatic,
   "Refresh" -> None,
   "Inferencer" -> Automatic, "CheckpointEvery" -> 20, "Persist" -> True};

SourceVaultInferMailDerivedBatch[OptionsPattern[]] :=
  Module[{infer, lim, ck, persist, pendBefore, batch, pend, df, dt, ref, mb,
      done = 0, failBody = 0, failLLM = 0, failGround = 0, capped = 0, sinceCk = 0},
    infer = OptionValue["Inferencer"] /. Automatic -> SourceVaultMailInferDerived;
    lim = OptionValue["Limit"]; ck = OptionValue["CheckpointEvery"];
    persist = TrueQ[OptionValue["Persist"]];
    mb = OptionValue["MBox"];
    (* \:65e5\:4ed8\:7bc4\:56f2\:30d5\:30a3\:30eb\:30bf (\:4efb\:610f)\:3002SourceVaultSearchMailSnapshots \:3068\:540c\:3058
       iSVMDDayListOf / iSVMDDateInRange \:3092\:4f7f\:3044\:3001DateObject/\:6587\:5b57\:5217/{y,m,d} \:3092
       \:65e5\:5358\:4f4d\:3067\:5305\:542b\:6bd4\:8f03\:3059\:308b\:3002Limit \:306f\:30d5\:30a3\:30eb\:30bf\:5f8c\:306b\:9069\:7528\:3055\:308c\:308b\:4ef6\:6570\:4e0a\:9650\:3002
       \:7bc4\:56f2\:5185\:3059\:3079\:3066\:3092\:51e6\:7406\:3059\:308b\:306b\:306f "Limit" -> Infinity \:3092\:6307\:5b9a\:3059\:308b\:3002 *)
    df = iSVMDDayListOf[OptionValue["DateFrom"]];
    dt = iSVMDDayListOf[OptionValue["DateTo"]];
    (* "Refresh": None=Pending \:306e\:307f (\:65e2\:5b9a)\:3002"MissingCategory"=Category \:672a\:751f\:6210\:306e
       Processed \:3082\:5bfe\:8c61 (Category/Deadline \:5c0e\:5165\:524d\:306b\:51e6\:7406\:6e08\:307f\:306e\:65e7 snapshot \:306e\:5f8c\:57cb\:3081\:7528)\:3002
       All=\:30ed\:30fc\:30c9\:6e08\:307f\:5168\:4ef6\:3092\:518d\:51e6\:7406\:3002Function=\:8ff0\:8a9e\:306b\:4e00\:81f4\:3059\:308b snapshot \:3092\:518d\:51e6\:7406
       (\:4f8b: Cerezo \:901a\:77e5\:3060\:3051\:30ea\:30f3\:30af\:5148\:8fbc\:307f\:3067\:518d\:6d3e\:751f)\:3002 *)
    ref = OptionValue["Refresh"];
    (* "Ungrounded" (2026-08-19): still-Pending snapshots plus Processed ones whose
       stored summary fails the grounding check / is Suspect (see iSVMDGroundingCheck)
       or that were capped as Rejected. The body decrypt per record is not free, so
       MBox/date filters are applied FIRST for this mode (below), unlike the other modes
       where they are an orthogonal post-filter. *)
    pend = Which[
      ref === All || ref === "All", SourceVaultMailSnapshotList[],
      ref === "MissingCategory",
        Select[SourceVaultMailSnapshotList[],
          Function[s, SourceVaultMailDerivedPendingQ[s] ||
            ! StringQ[Lookup[Lookup[s, "Derived", <||>], "Category", Missing[]]]]],
      ref === "Ungrounded",
        SourceVaultMailSnapshotList[],   (* pending ones are trivially "not grounded" *)
      Head[ref] === Function,
        Select[SourceVaultMailSnapshotList[],
          TrueQ[Quiet@Check[ref[#], False]] &],
      True, SourceVaultMailDerivedPending[]];
    (* "MBox": \:6587\:5b57\:5217\:306a\:3089\:305d\:306e mbox \:306e snapshot \:306b\:9650\:5b9a (Refresh \:3067\:9078\:3093\:3060\:96c6\:5408\:3078\:306e\:76f4\:4ea4\:5f8c\:30d5\:30a3\:30eb\:30bf)\:3002
       SourceVaultSearchMailSnapshots \:3068\:540c\:3058 #["MailSource"]["MBox"] \:30d1\:30b9\:3067\:5224\:5b9a\:3059\:308b\:3002 *)
    If[StringQ[mb], pend = Select[pend, Lookup[#["MailSource"], "MBox", Null] === mb &]];
    If[ref === "Ungrounded",
      If[df =!= Automatic || dt =!= Automatic,
        pend = Select[pend, iSVMDDateInRange[#, df, dt] &]];
      pend = Select[pend, SourceVaultMailDerivedPendingQ[#] || iSVMDStoredDerivedUngroundedQ[#] &]];
    pendBefore = Length[pend];
    If[df =!= Automatic || dt =!= Automatic,
      pend = Select[pend, iSVMDDateInRange[#, df, dt] &]];
    batch = If[IntegerQ[lim] && lim >= 0, Take[pend, UpTo[lim]], pend];
    Do[
      Module[{spec, res, s2},
        spec = iSVSnapMailspec[snap];
        If[spec["_bodyStatus"] =!= "Ok", failBody++; Continue[]];
        res = infer[KeyDrop[spec, {"_bodyStatus", "_enrichedBy"}]];
        If[AssociationQ[res] && Lookup[res, "Reason", ""] === "UngroundedOutput",
          (* the LLM answer was not about this mail (cache contamination / hallucination):
             never store it. Count the attempt on the record so a persistently failing mail
             stops being retried after $SourceVaultMailDerivedMaxAttempts. *)
          failGround++;
          s2 = iSVMDRecordUngroundedAttempt[snap, res];
          If[Lookup[Lookup[s2, "Derived", <||>], "DerivedGrounding", ""] === "Rejected", capped++];
          SourceVaultMailSnapshotPut[s2, "Persist" -> False];
          sinceCk++;
          If[persist && sinceCk >= ck, SourceVaultMailStoreSave["All" -> False]; sinceCk = 0];
          Continue[]];
        If[! AssociationQ[res] || Lookup[res, "Status", "Ok"] === "Error", failLLM++; Continue[]];
        s2 = iSVMDStampGrounding[iSVMDStampEnrichment[iSVApplyDerived[snap, res], spec], res];
        SourceVaultMailSnapshotPut[s2, "Persist" -> False];
        done++; sinceCk++;
        If[persist && sinceCk >= ck, SourceVaultMailStoreSave["All" -> False]; sinceCk = 0]],
      {snap, batch}];
    If[persist && sinceCk > 0, SourceVaultMailStoreSave["All" -> False]];
    <|"Status" -> "Ok", "PendingBefore" -> pendBefore,
      "InDateRange" -> Length[pend], "Selected" -> Length[batch],
      "Processed" -> done,
      "Failed" -> failBody + failLLM + failGround,
      "FailedBodyDecrypt" -> failBody, "FailedLLM" -> failLLM,
      "FailedGrounding" -> failGround, "GroundingRejected" -> capped,
      "RemainingPending" -> Length[
        If[StringQ[mb], SourceVaultMailDerivedPending["MBox" -> mb],
           SourceVaultMailDerivedPending[]]]|>];

(* stored-record view of the grounding gate: Processed + (empty summary | Rejected |
   summary not anchored in the mail). Body decrypt failure => not selected (cannot judge). *)
iSVMDStoredDerivedUngroundedQ[snap_Association] :=
  Module[{d = Lookup[snap, "Derived", <||>], gc},
    If[Lookup[d, "DerivedGrounding", ""] === "Rejected", Return[True]];
    gc = Quiet@Check[SourceVaultMailDerivedGroundingCheck[snap], <||>];
    Lookup[gc, "Grounded", True] === False || TrueQ[Lookup[gc, "Suspect", False]]];

Options[SourceVaultMailUngroundedDerived] =
  {"MBox" -> Automatic, "DateFrom" -> Automatic, "DateTo" -> Automatic};
SourceVaultMailUngroundedDerived[OptionsPattern[]] :=
  Module[{mb = OptionValue["MBox"], df, dt, cand},
    df = iSVMDDayListOf[OptionValue["DateFrom"]];
    dt = iSVMDDayListOf[OptionValue["DateTo"]];
    cand = Select[SourceVaultMailSnapshotList[], ! SourceVaultMailDerivedPendingQ[#] &];
    If[StringQ[mb], cand = Select[cand, Lookup[#["MailSource"], "MBox", Null] === mb &]];
    If[df =!= Automatic || dt =!= Automatic, cand = Select[cand, iSVMDDateInRange[#, df, dt] &]];
    Select[cand, iSVMDStoredDerivedUngroundedQ]];

(* attempt bookkeeping on the snapshot (kept in Derived so it persists with the shard).
   Below the cap the record stays Pending (retried by the next batch); at the cap it is
   closed as Processed with an empty summary and DerivedGrounding -> "Rejected" so the
   view shows a blank instead of another mail's summary, and the rejected texts stay
   inspectable in DerivedRejected. *)
iSVMDRecordUngroundedAttempt[snap_Association, res_Association] :=
  Module[{s2 = snap, d = Lookup[snap, "Derived", <||>], n, rej, cap},
    cap = If[IntegerQ[$SourceVaultMailDerivedMaxAttempts] && $SourceVaultMailDerivedMaxAttempts >= 1,
      $SourceVaultMailDerivedMaxAttempts, 3];
    n = Lookup[d, "DerivedAttempts", 0]; If[! IntegerQ[n], n = 0];
    n = n + Max[1, Lookup[res, "Attempts", 1]];
    rej = Select[Join[Replace[Lookup[d, "DerivedRejected", {}], Except[_List] -> {}],
       Replace[Lookup[res, "Rejected", {}], Except[_List] -> {}]], StringQ];
    (* a record re-derived because its stored summary was untrustworthy must not keep
       showing that summary while it waits for the next attempt: move it to the
       rejected list and reset the LLM-derived fields to not-generated *)
    If[StringQ[Lookup[d, "Summary", ""]] && StringTrim[Lookup[d, "Summary", ""]] =!= "",
      rej = Prepend[rej, d["Summary"]]];
    d["Summary"] = "";
    d["Category"] = Missing["NotGenerated"];
    d["Deadline"] = Missing["NotGenerated"];
    d["WorkRequest"] = Missing["NotGenerated"];
    d = KeyDrop[d, {"DerivedGrounding", "DerivedGroundingScore", "DerivedForeignAnchors"}];
    d["DerivedAttempts"] = n;
    d["DerivedLastReason"] = "UngroundedOutput";
    d["DerivedRejected"] = DeleteDuplicates[Take[rej, -Min[6, Length[rej]]]];
    d["DerivedGroundingScore"] = Lookup[Lookup[res, "Grounding", <||>], "Score", Missing[]];
    d["DerivedLastAttemptAt"] = DateString["ISODateTime"];
    If[n >= cap,
      d["DerivedStatus"] = "Processed";
      d["DerivedSource"] = "LocalLLM+Structured";
      d["DerivedGrounding"] = "Rejected";
      d["Summary"] = "",
      d["DerivedStatus"] = "Pending"];
    s2["Derived"] = d; s2];

iSVMDStampGrounding[snap_Association, res_Association] :=
  Module[{s2 = snap, d = Lookup[snap, "Derived", <||>], gc = Lookup[res, "Grounding", Missing[]]},
    If[! AssociationQ[gc], Return[snap]];
    d["DerivedGrounding"] = Which[! TrueQ[gc["Grounded"]], "Ungrounded",
       TrueQ[gc["Suspect"]], "Suspect", True, "Grounded"];
    d["DerivedGroundingScore"] = Lookup[gc, "Score", Missing[]];
    If[TrueQ[gc["Suspect"]], d["DerivedForeignAnchors"] = Lookup[gc, "ForeignAnchors", {}],
      d = KeyDrop[d, "DerivedForeignAnchors"]];
    d = KeyDrop[d, {"DerivedAttempts", "DerivedLastReason", "DerivedLastAttemptAt"}];
    If[ListQ[Lookup[res, "Rejected", Missing[]]] && res["Rejected"] =!= {},
      d["DerivedRejected"] = res["Rejected"]];
    s2["Derived"] = d; s2];

(* ---- \:65e2\:5b58 snapshot \:306e HTML \:672c\:6587\:3092\:8aad\:3081\:308b\:5e73\:6587\:3078 backfill ----
   ingest \:6642\:30c6\:30ad\:30b9\:30c8\:5316\:3092\:5c0e\:5165\:3059\:308b\:524d\:306b\:53d6\:308a\:8fbc\:3093\:3060\:30e1\:30fc\:30eb\:304c\:5bfe\:8c61\:3002\:672c\:6587\:3092\:5fa9\:53f7\:3057\:3001HTML \:306a\:3089
   \:30c6\:30ad\:30b9\:30c8\:5316\:3057\:3066\:518d\:6697\:53f7\:5316\:683c\:7d0d (\:539f\:6587\:306f BodyRaw \:306b\:6e29\:5b58)\:3001BodyWasHTML \:30d5\:30e9\:30b0\:3092\:7acb\:3066\:308b\:3002
   \:5e73\:6587\:30e1\:30fc\:30eb\:306f\:89e6\:3089\:306a\:3044\:3002\:51aa\:7b49 (BodyWasHTML \:6e08\:307f / \:5e73\:6587\:306f skip)\:3002 *)
Options[SourceVaultBackfillMailBodies] =
  {"Limit" -> Infinity, "DryRun" -> False, "Persist" -> True, "CheckpointEvery" -> 20};
SourceVaultBackfillMailBodies[OptionsPattern[]] :=
  Module[{lim, dry, persist, ck, all, candidates, batch,
      done = 0, failBody = 0, failEnc = 0, skipped = 0, sinceCk = 0},
    lim = OptionValue["Limit"]; dry = TrueQ[OptionValue["DryRun"]];
    persist = TrueQ[OptionValue["Persist"]]; ck = OptionValue["CheckpointEvery"];
    all = SourceVaultMailSnapshotList[];
    (* \:65e2\:306b BodyWasHTML \:6e08\:307f\:306f\:5bfe\:8c61\:5916 *)
    candidates = Select[all,
      ! TrueQ[Lookup[Lookup[#, "MailMetadataPublic", <||>], "BodyWasHTML", False]] &];
    batch = If[IntegerQ[lim] && lim >= 0, Take[candidates, UpTo[lim]], candidates];
    Do[
      Module[{bodyR, raw, readable, pl, put, snap2, pr, md},
        bodyR = SourceVaultMailSnapshotDecryptBody[snap];
        If[Lookup[bodyR, "Status", ""] =!= "Ok", failBody++; Continue[]];
        raw = bodyR["Body"];
        (* \:5e73\:6587\:30e1\:30fc\:30eb\:306f\:5909\:63db\:4e0d\:8981 (\:89e6\:3089\:306a\:3044) *)
        If[! iSVUILooksLikeHTML[iSVUINormalizeNewlines[raw]], skipped++; Continue[]];
        If[dry, done++; Continue[]];
        readable = iSVUIHtmlToText[raw];
        pl = With[{p = Lookup[Lookup[snap, "Derived", <||>], "PrivacyLevel", Automatic]},
          If[NumericQ[p], p, $SourceVaultDefaultImportedMailPL]];
        put = SourceVault`SourceVaultEncryptedPut[
          <|"Body" -> readable, "BodyRaw" -> raw|>,
          "PrivacyLevel" -> pl, "ContentType" -> "MailBody", "Persist" -> False,
          "SensitiveFields" -> {"Body", "BodyRaw"}];
        If[Lookup[put, "Status", ""] =!= "Stored", failEnc++; Continue[]];
        snap2 = snap;
        pr = snap2["PayloadRefs"]; pr["Body"] = put["Record"]; snap2["PayloadRefs"] = pr;
        md = snap2["MailMetadataPublic"]; md["BodyWasHTML"] = True;
        snap2["MailMetadataPublic"] = md;
        SourceVaultMailSnapshotPut[snap2, "Persist" -> False];
        done++; sinceCk++;
        If[persist && sinceCk >= ck, SourceVaultMailStoreSave["All" -> False]; sinceCk = 0]],
      {snap, batch}];
    If[! dry && persist && sinceCk > 0, SourceVaultMailStoreSave["All" -> False]];
    <|"Status" -> "Ok", "Candidates" -> Length[candidates], "Selected" -> Length[batch],
      "Converted" -> done, "SkippedPlain" -> skipped,
      "FailedBodyDecrypt" -> failBody, "FailedEncrypt" -> failEnc, "DryRun" -> dry|>];

(* ---- the shape of a stored body, without its content; repair of a garbled one (2026-11-17) ----
   Owner's store, 2026-11-17: the bodies of a broadcast sender were fetched again with the corrected charset handling and
   their summaries still said that the body is garbled. Every declared charset had been honoured, so the cause is not in
   the declaration; what the stored text looks like has to be seen -- without showing it.
   SourceVaultMailBodyProfile decrypts a body in the owner's kernel and returns only: counts of character classes, the
   lengths and kinds of the lines, a label for the shape, hints, and which of the known reversible garblings (a text that
   was read with the wrong encoding somewhere on the way) would turn it into Japanese. No character of the body is
   returned. SourceVaultMailBodyRepair applies such a reversal to stored bodies (dry run by default; the text as it was is
   kept, encrypted, as BodyBeforeRepair; the mail is derived again). *)
iSVMDCountIn[c_List, lo_Integer, hi_Integer] := Count[c, _?(lo <= # <= hi &)];
iSVMDTextClasses[s_String] := Module[{c = ToCharacterCode[s], a},
  a = <|"Length" -> Length[c],
    "ASCII" -> iSVMDCountIn[c, 33, 126],
    "Whitespace" -> Count[c, 9 | 10 | 13 | 32 | 12288],
    "Escape" -> Count[c, 27],
    "Control" -> Count[c, _?((# < 32 && ! MemberQ[{9, 10, 13, 27}, #]) || # == 127 &)],
    "C1" -> iSVMDCountIn[c, 128, 159],
    "Latin1" -> iSVMDCountIn[c, 160, 255],
    "Kana" -> iSVMDCountIn[c, 12352, 12543],
    "Kanji" -> iSVMDCountIn[c, 19968, 40959],
    "JapanesePunctuation" -> iSVMDCountIn[c, 12289, 12351] + iSVMDCountIn[c, 65281, 65376],
    "HalfwidthKana" -> iSVMDCountIn[c, 65377, 65439],
    "Replacement" -> Count[c, 65533],
    "PrivateUse" -> iSVMDCountIn[c, 57344, 63743]|>;
  Append[a, "Other" -> a["Length"] - Total[Values[KeyDrop[a, "Length"]]]]];
iSVMDTextClasses[_] := <||>;

(* text -> the bytes it would have in one encoding -> the text those bytes are in another. $Failed unless every character
   has a byte form and every byte sequence is valid ("Western" = ISO-8859-1 with the Windows-1252 punctuation). *)
$iSVMDCP1252Bytes = <|8364 -> 128, 8218 -> 130, 402 -> 131, 8222 -> 132, 8230 -> 133, 8224 -> 134, 8225 -> 135, 710 -> 136,
  8240 -> 137, 352 -> 138, 8249 -> 139, 338 -> 140, 381 -> 142, 8216 -> 145, 8217 -> 146, 8220 -> 147, 8221 -> 148,
  8226 -> 149, 8211 -> 150, 8212 -> 151, 732 -> 152, 8482 -> 153, 353 -> 154, 8250 -> 155, 339 -> 156, 382 -> 158, 376 -> 159|>;
iSVMDBytesOf[s_String, "Western"] := Replace[ToCharacterCode[s], x_ /; x > 255 :> Lookup[$iSVMDCP1252Bytes, x, None], {1}];
iSVMDBytesOf[s_String, enc_String] := Quiet @ Check[ToCharacterCode[s, enc], $Failed];
iSVMDReencode[s_String, from_String, to_String] := Module[{b = iSVMDBytesOf[s, from], t},
  If[! ListQ[b] || b === {} || ! VectorQ[b, IntegerQ] || Max[b] > 255, Return[$Failed]];
  t = Quiet @ Check[FromCharacterCode[b, to], $Failed];
  If[StringQ[t] && StringFreeQ[t, FromCharacterCode[65533]], t, $Failed]];
iSVMDReencode[___] := $Failed;
(* line by line: a line that does not convert stays as it is (a mail is often garbled only in part) *)
iSVMDRepairLines[s_String, from_String, to_String] := Module[{n = 0, lines},
  lines = Function[ln,
     If[ln === "" || Max[ToCharacterCode[ln]] <= 127, ln,
       With[{r = iSVMDReencode[ln, from, to]}, If[StringQ[r] && r =!= ln, n++; r, ln]]]] /@ StringSplit[s, "\n", All];
  If[n > 0, StringRiffle[lines, "\n"], $Failed]];
(* ISO-2022-JP whose escape characters were lost on the way ("$B...(B" in the text), or left in the text undecoded *)
iSVMDJISPairsToText[str_String] := Module[{c = ToCharacterCode[str], sj, t},
  If[c === {} || OddQ[Length[c]], Return[$Failed]];
  sj = Flatten[Function[p, Module[{j1 = p[[1]], j2 = p[[2]], s1, s2},
       s1 = Quotient[j1 - 33, 2] + 129; If[s1 > 159, s1 += 64];
       s2 = If[OddQ[j1], With[{x = j2 + 31}, If[x >= 127, x + 1, x]], j2 + 126];
       {s1, s2}]] /@ Partition[c, 2]];
  t = Quiet @ Check[FromCharacterCode[sj, "ShiftJIS"], $Failed];
  If[StringQ[t] && StringLength[t] === Length[c]/2 && StringFreeQ[t, FromCharacterCode[65533]], t, $Failed]];
iSVMDRepairJISNoEscape[s_String] := Module[{n = 0, t},
  t = StringReplace[StringDelete[s, FromCharacterCode[27]], {
     m : RegularExpression["\\$[B@](?:[\\x21-\\x7e]{2})+?\\([BJ]"] :>
       With[{r = iSVMDJISPairsToText[StringTake[m, {3, -3}]]}, If[StringQ[r], n++; r, m]],
     m : RegularExpression["\\(I[\\x21-\\x5f]+?\\([BJ]"] :>
       (n++; FromCharacterCode[ToCharacterCode[StringTake[m, {3, -3}]] + 65344])}];
  If[n > 0, t, $Failed]];
(* numeric character references left in a plain text *)
iSVMDNCRChar[k_Integer, m_String] := If[32 <= k <= 1114111 && ! (55296 <= k <= 57343), FromCharacterCode[k], m];
iSVMDRepairNCR[s_String] := Module[{n = 0, t},
  t = StringReplace[s, {
     m : RegularExpression["&#[0-9]{2,7};"] :> (n++; iSVMDNCRChar[FromDigits[StringTake[m, {3, -2}]], m]),
     m : RegularExpression["&#[xX][0-9a-fA-F]{2,6};"] :> (n++; iSVMDNCRChar[FromDigits[ToLowerCase[StringTake[m, {4, -2}]], 16], m])}];
  If[n >= 3, t, $Failed]];
(* ---- a text whose 8th bit was lost on the way (2026-11-17) ----
   Owner's store, 2026-11-17: the profile of the bodies of a broadcast sender: 7 bit characters only, a quarter of them
   control characters (129 controls and 4 escapes in 503 characters), no Japanese character, the same in all 17 mails.
   That is 8 bit Japanese text after every byte lost its top bit somewhere between the sender and the mailbox (an old
   relay that passes 7 bits). It is not a reading with the wrong encoding, so no re-encoding gives it back.
   What can be restored: UTF-8 exactly (a lead byte 0xE2-0xEF became a letter b-o, each continuation byte became its six
   payload bits), Shift_JIS up to a choice (a lead byte 0x81-0x9F became a control character; a second byte below 0x7D may
   or may not have had the bit). Two things stay open and are shown instead of guessed: (a) in a text whose line ends were
   normalized, a line feed stands for the byte 0x8A or 0x8D or a real line end; (b) in Shift_JIS, two characters can fit.
   Where two readings are equally good the text shows both: \:3014A|B\:3015. A control character that no reading
   explains is shown as \:3013.
   The parse is a shortest path over the characters (each is taken as itself, or as part of a restored character); the
   costs say only how ordinary a character is (kana < common kanji < other kanji; a control character left over is dear). *)
$iSVMDCommonKanjiText = "\:4e00\:53f3\:96e8\:5186\:738b\:97f3\:4e0b\:706b\:82b1\:8c9d\:5b66\:6c17\:4e5d\:4f11\:7389\:91d1\:7a7a\:6708\:72ac\:898b\:4e94\:53e3\:6821\:5de6\:4e09\:5c71\:5b50\:56db\:7cf8\:5b57\:8033\:4e03\:8eca\:624b\:5341\:51fa\:5973\:5c0f\:4e0a\:68ee\:4eba\:6c34\:6b63\:751f\:9752\:5915\:77f3\:8d64\:5343\:5ddd\:5148\:65e9\:8349\:8db3\:6751\:5927\:7537\:7af9\:4e2d\:866b\:753a\:5929\:7530\:571f\:4e8c\:65e5\:5165\:5e74\:767d\:516b\:767e\:6587\:6728\:672c\:540d\:76ee\:7acb\:529b\:6797\:516d\:5f15\:7fbd\:96f2\:5712\:9060\:4f55\:79d1\:590f\:5bb6\:6b4c\:753b\:56de\:4f1a\:6d77\:7d75\:5916\:89d2\:697d\:6d3b\:9593\:4e38\:5ca9\:9854\:6c7d\:8a18\:5e30\:5f13\:725b\:9b5a\:4eac\:5f37\:6559\:8fd1\:5144\:5f62\:8a08\:5143\:8a00\:539f\:6238\:53e4\:5348\:5f8c\:8a9e\:5de5\:516c\:5e83\:4ea4\:5149\:8003\:884c\:9ad8\:9ec4\:5408\:8c37\:56fd\:9ed2\:4eca\:624d\:7d30\:4f5c\:7b97\:6b62\:5e02\:77e2\:59c9\:601d\:7d19\:5bfa\:81ea\:6642\:5ba4\:793e\:5f31\:9996\:79cb\:9031\:6625\:66f8\:5c11\:5834\:8272\:98df\:5fc3\:65b0\:89aa\:56f3\:6570\:897f\:58f0\:661f\:6674\:5207\:96ea\:8239\:7dda\:524d\:7d44\:8d70\:591a\:592a\:4f53\:53f0\:5730\:6c60\:77e5\:8336\:663c\:9577\:9ce5\:671d\:76f4\:901a\:5f1f\:5e97\:70b9\:96fb\:5200\:51ac\:5f53\:6771\:7b54\:982d\:540c\:9053\:8aad\:5185\:5357\:8089\:99ac\:58f2\:8cb7\:9ea6\:534a\:756a\:7236\:98a8\:5206\:805e\:7c73\:6b69\:6bcd\:65b9\:5317\:6bce\:59b9\:4e07\:660e\:9cf4\:6bdb\:9580\:591c\:91ce\:53cb\:7528\:66dc\:6765\:91cc\:7406\:8a71\:60aa\:5b89\:6697\:533b\:59d4\:610f\:80b2\:54e1\:9662\:98f2\:904b\:6cf3\:99c5\:592e\:6a2a\:5c4b\:6e29\:5316\:8377\:754c\:958b\:968e\:5bd2\:611f\:6f22\:9928\:5cb8\:8d77\:671f\:5ba2\:7a76\:6025\:7d1a\:5bae\:7403\:53bb\:6a4b\:696d\:66f2\:5c40\:9280\:533a\:82e6\:5177\:541b\:4fc2\:8efd\:8840\:6c7a\:7814\:770c\:5eab\:6e56\:5411\:5e78\:6e2f\:53f7\:6839\:796d\:76bf\:4ed5\:6b7b\:4f7f\:59cb\:6307\:6b6f\:8a69\:6b21\:4e8b\:6301\:5f0f\:5b9f\:5199\:8005\:4e3b\:5b88\:53d6\:9152\:53d7\:5dde\:62fe\:7d42\:7fd2\:96c6\:4f4f\:91cd\:5bbf\:6240\:6691\:52a9\:662d\:6d88\:5546\:7ae0\:52dd\:4e57\:690d\:7533\:8eab\:795e\:771f\:6df1\:9032\:4e16\:6574\:6614\:5168\:76f8\:9001\:60f3\:606f\:901f\:65cf\:4ed6\:6253\:5bfe\:5f85\:4ee3\:7b2c\:984c\:70ad\:77ed\:8ac7\:7740\:6ce8\:67f1\:4e01\:5e33\:8abf\:8ffd\:5b9a\:5ead\:7b1b\:9244\:8ee2\:90fd\:5ea6\:6295\:8c46\:5cf6\:6e6f\:767b\:7b49\:52d5\:7ae5\:8fb2\:6ce2\:914d\:500d\:7bb1\:7551\:767a\:53cd\:5742\:677f\:76ae\:60b2\:7f8e\:9f3b\:7b46\:6c37\:8868\:79d2\:75c5\:54c1\:8ca0\:90e8\:670d\:798f\:7269\:5e73\:8fd4\:52c9\:653e\:5473\:547d\:9762\:554f\:5f79\:85ac\:7531\:6cb9\:6709\:904a\:4e88\:7f8a\:6d0b\:8449\:967d\:69d8\:843d\:6d41\:65c5\:4e21\:7dd1\:793c\:5217\:7df4\:8def\:548c\:611b\:6848\:4ee5\:8863\:4f4d\:8328\:5370\:82f1\:6804\:5a9b\:5869\:5ca1\:5104\:52a0\:679c\:8ca8\:8ab2\:82bd\:8cc0\:6539\:68b0\:5bb3\:8857\:5404\:899a\:6f5f\:5b8c\:5b98\:7ba1\:95a2\:89b3\:9858\:5c90\:5e0c\:5b63\:65d7\:5668\:6a5f\:8b70\:6c42\:6ce3\:7d66\:6319\:6f01\:5171\:5354\:93e1\:7af6\:6975\:718a\:8a13\:8ecd\:90e1\:7fa4\:5f84\:666f\:82b8\:6b20\:7d50\:5efa\:5065\:9a13\:56fa\:529f\:597d\:9999\:5019\:5eb7\:4f50\:5dee\:83dc\:6700\:57fc\:6750\:5d0e\:6628\:672d\:5237\:5bdf\:53c2\:7523\:6563\:6b8b\:6c0f\:53f8\:8a66\:5150\:6cbb\:6ecb\:8f9e\:9e7f\:5931\:501f\:7a2e\:5468\:795d\:9806\:521d\:677e\:7b11\:5531\:713c\:7167\:57ce\:7e04\:81e3\:4fe1\:4e95\:6210\:7701\:6e05\:9759\:5e2d\:7a4d\:6298\:7bc0\:8aac\:6d45\:6226\:9078\:7136\:4e89\:5009\:5de3\:675f\:5074\:7d9a\:5352\:5b6b\:5e2f\:968a\:9054\:5358\:7f6e\:4ef2\:6c96\:5146\:4f4e\:5e95\:7684\:5178\:4f1d\:5f92\:52aa\:706f\:50cd\:7279\:5fb3\:6803\:5948\:68a8\:71b1\:5ff5\:6557\:6885\:535a\:962a\:98ef\:98db\:5fc5\:7968\:6a19\:4e0d\:592b\:4ed8\:5e9c\:961c\:5bcc\:526f\:5175\:5225\:8fba\:5909\:4fbf\:5305\:6cd5\:671b\:7267\:672b\:6e80\:672a\:6c11\:7121\:7d04\:52c7\:8981\:990a\:6d74\:5229\:9678\:826f\:6599\:91cf\:8f2a\:985e\:4ee4\:51b7\:4f8b\:9023\:8001\:52b4\:9332\:5727\:56f2\:79fb\:56e0\:6c38\:55b6\:885b\:6613\:76ca\:6db2\:6f14\:5fdc\:5f80\:685c\:53ef\:4eee\:4fa1\:6cb3\:904e\:5feb\:89e3\:683c\:78ba\:984d\:520a\:5e79\:6163\:773c\:7d00\:57fa\:5bc4\:898f\:559c\:6280\:7fa9\:9006\:4e45\:65e7\:6551\:5c45\:8a31\:5883\:5747\:7981\:53e5\:578b\:7d4c\:6f54\:4ef6\:967a\:691c\:9650\:73fe\:6e1b\:6545\:500b\:8b77\:52b9\:539a\:8015\:822a\:9271\:69cb\:8208\:8b1b\:544a\:6df7\:67fb\:518d\:707d\:59bb\:63a1\:969b\:5728\:8ca1\:7f6a\:6bba\:96d1\:9178\:8cdb\:58eb\:652f\:53f2\:5fd7\:679d\:5e2b\:8cc7\:98fc\:793a\:4f3c\:8b58\:8cea\:820e\:8b1d\:6388\:4fee\:8ff0\:8853\:6e96\:5e8f\:62db\:8a3c\:8c61\:8cde\:6761\:72b6\:5e38\:60c5\:7e54\:8077\:5236\:6027\:653f\:52e2\:7cbe\:88fd\:7a0e\:8cac\:7e3e\:63a5\:8a2d\:7d76\:7956\:7d20\:7dcf\:9020\:50cf\:5897\:5247\:6e2c\:5c5e\:7387\:640d\:8cb8\:614b\:56e3\:65ad\:7bc9\:8caf\:5f35\:505c\:63d0\:7a0b\:9069\:7d71\:5802\:9285\:5c0e\:5f97\:6bd2\:72ec\:4efb\:71c3\:80fd\:7834\:72af\:5224\:7248\:6bd4\:80a5\:975e\:8cbb\:5099\:8a55\:8ca7\:5e03\:5a66\:6b66\:5fa9\:8907\:4ecf\:7c89\:7de8\:5f01\:4fdd\:5893\:5831\:8c4a\:9632\:8cbf\:66b4\:8108\:52d9\:5922\:8ff7\:7dbf\:8f38\:4f59\:5bb9\:7565\:7559\:9818\:6b74\:80c3\:7570\:907a\:57df\:5b87\:6620\:5ef6\:6cbf\:6069\:6211\:7070\:62e1\:9769\:95a3\:5272\:682a\:5e72\:5dfb\:770b\:7c21\:5371\:673a\:63ee\:8cb4\:7591\:5438\:4f9b\:80f8\:90f7\:52e4\:7b4b\:7cfb\:656c\:8b66\:5287\:6fc0\:7a74\:5238\:7d79\:6a29\:61b2\:6e90\:53b3\:5df1\:547c\:8aa4\:540e\:5b5d\:7687\:7d05\:964d\:92fc\:523b\:7a40\:9aa8\:56f0\:7802\:5ea7\:6e08\:88c1\:7b56\:518a\:8695\:81f3\:79c1\:59ff\:8996\:8a5e\:8a8c\:78c1\:5c04\:6368\:5c3a\:82e5\:6a39\:53ce\:5b97\:5c31\:8846\:5f93\:7e26\:7e2e\:719f\:7d14\:51e6\:7f72\:8af8\:9664\:627f\:5c06\:50b7\:969c\:84b8\:91dd\:4ec1\:5782\:63a8\:5bf8\:76db\:8056\:8aa0\:820c\:5ba3\:5c02\:6cc9\:6d17\:67d3\:92ad\:5584\:594f\:7a93\:5275\:88c5\:5c64\:64cd\:8535\:81d3\:5b58\:5c0a\:9000\:5b85\:62c5\:63a2\:8a95\:6bb5\:6696\:5024\:5b99\:5fe0\:8457\:5e81\:9802\:8178\:6f6e\:8cc3\:75db\:6575\:5c55\:8a0e\:515a\:7cd6\:5c4a\:96e3\:4e73\:8a8d\:7d0d\:8133\:6d3e\:62dd\:80cc\:80ba\:4ff3\:73ed\:6669\:5426\:6279\:79d8\:4ff5\:8179\:596e\:4e26\:965b\:9589\:7247\:88dc\:66ae\:5b9d\:8a2a\:4ea1\:5fd8\:68d2\:679a\:5e55\:5bc6\:76df\:6a21\:8a33\:90f5\:512a\:9810\:5e7c\:6b32\:7fcc\:4e71\:5375\:89a7\:88cf\:5f8b\:81e8\:6717\:8ad6\:63b2\:8f09\:5c65\:8a73\:7de0\:6dfb\:983c\:81f4\:5fa1\:9805\:968f\:65e2\:4f75\:6271\:822c\:7dca\:63f4\:52df\:5968\:52b1\:9694\:9045\:5c5e\:8fbc\:6255\:9803\:53c8\:4f46\:5c1a\:53ca\:70ba\:65bc\:5176\:6b64\:4e4b\:8fc4\:5b9b\:8a72\:8acb\:4e86\:4f9d\:66f4\:63db\:643a\:6982\:6cc1\:4f01\:8da3\:65e8\:7d99\:50ac\:4fc3\:524a\:8a02\:62bd\:629e\:7533\:8fbc\:7de0\:5207\:8fc5\:8d8a\:4f34\:4f3a\:62f6\:6328\:9802\:6234\:6050\:7e2e\:5e78\:751a\:62dd\:5553\:656c\:5177\:5f0a\:8cb4\:6bbf\:5fa1\:4e2d\:7686\:69d8\:5404\:4f4d\:4ed6\:4f75\:305b\:6dfb\:4ed8\:5dee\:623b\:632f\:66ff\:4f11\:6687\:52e4\:6020\:51fa\:6b20\:5e2d\:7c3f\:9060\:9694\:7aef\:672b\:74b0\:5883\:63a5\:7d9a\:969c\:5bb3\:5fa9\:65e7\:505c\:96fb\:70b9\:691c\:4fdd\:5b88\:7a3c\:50cd\:95b2\:89a7\:6a29\:9650\:4ed8\:4e0e";
$iSVMDCommonKanji := $iSVMDCommonKanji =
  Association[(# -> True) & /@ Select[Characters[$iSVMDCommonKanjiText], 19968 <= First[ToCharacterCode[#]] <= 40959 &]];
(* how ordinary a character is in a Japanese mail (Infinity: not a character this restoration may produce) *)
iSVMDCharCost[cp_Integer, mode_] := Which[
  12353 <= cp <= 12438 || 12441 <= cp <= 12543, 0.1,
  12288 <= cp <= 12351, 0.15,
  19968 <= cp <= 40959, If[KeyExistsQ[$iSVMDCommonKanji, FromCharacterCode[cp]], 0.3, If[mode === "UTF-8", 2.5, 0.9]],
  65281 <= cp <= 65376 || 65504 <= cp <= 65510, 0.4,
  65377 <= cp <= 65439, 0.7,
  9472 <= cp <= 9727, 0.5,
  8208 <= cp <= 8251 || 8592 <= cp <= 8959 || 9312 <= cp <= 9839 || 12800 <= cp <= 13311, 0.8,
  True, Infinity];
(* Shift_JIS: {first byte, second byte} -> code point, for the pairs that are characters *)
$iSVMDSJISTable := $iSVMDSJISTable = Module[{trails = Join[Range[64, 126], Range[128, 252]]},
  Association[Flatten[Function[l, Module[{t = Quiet @ Check[FromCharacterCode[Flatten[{l, #} & /@ trails], "ShiftJIS"], $Failed], cps},
      cps = If[StringQ[t] && StringLength[t] === Length[trails], ToCharacterCode[t],
        (* a row with pairs that are no characters: one by one *)
        Function[tr, With[{ch = Quiet @ Check[FromCharacterCode[{l, tr}, "ShiftJIS"], $Failed]},
            If[StringQ[ch] && StringLength[ch] === 1, First[ToCharacterCode[ch]], 0]]] /@ trails];
      MapThread[If[#2 > 127 && ! (57344 <= #2 <= 63743) && #2 =!= 65533, {l, #1} -> #2, Nothing] &, {trails, cps}]]] /@
    Join[Range[129, 159], Range[224, 234]]]]];
iSVMDSJISCost[l_Integer, cp_Integer] := With[{c = iSVMDCharCost[cp, "ShiftJIS"]},
  If[19968 <= cp <= 40959 && l >= 152 && c > 0.3, 3., c]];

iSVMDStripParse[s_String, mode_String, le_Association, nulGone_] := Module[{units, codes, n, img, lit, multi, rank, sj, f, ch, out, k = 0, i, letterQ, wordQ, afterLetter, digitQ, numQ,
    restored = 0, kana = 0, kanji = 0, amb = 0, unexpl = 0, ctrl},
  units = StringCases[s, "\r\n" | _];
  n = Length[units];
  If[n == 0, Return[<|"Text" -> "", "Cost" -> 0., "Restored" -> 0, "Kana" -> 0, "Kanji" -> 0, "Ambiguous" -> 0, "Unexplained" -> 0, "Controls" -> 0|>]];
  codes = If[# === "\r\n", -1, First[ToCharacterCode[#]]] & /@ units;
  ctrl = Count[codes, _?((0 <= # < 32 && # != 9 && # != 10 && # != 13) || # == 127 &)];
  (* the bytes a character may have been before it lost the bit *)
  img[c_] := Which[c == -1, le["CRLF"], c == 10, le["LF"], c == 13, le["CR"], True, {c + 128}];
  (* the character taken as itself. A letter inside a word is ordinary; a letter alone between other things is what a
     byte of a damaged character looks like. *)
  letterQ = (65 <= # <= 90 || 97 <= # <= 122 &) /@ codes;
  wordQ = MapThread[#1 && (#2 || #3) &, {letterQ, Prepend[Most[letterQ], False], Append[Rest[letterQ], False]}];
  afterLetter = Prepend[Most[letterQ], False];
  digitQ = (48 <= # <= 57 &) /@ codes;
  numQ = With[{nb = (48 <= # <= 58 || 44 <= # <= 47 &) /@ codes},   (* a digit beside a digit or . , : / - *)
    MapThread[#1 && (#2 || #3) &, {digitQ, Prepend[Most[nb], False], Append[Rest[nb], False]}]];
  lit[j_] := With[{c = codes[[j]]}, Which[c == -1, le["LitCRLF"], c == 10, le["LitLF"], c == 13, le["LitCR"], c == 32, 0.3, digitQ[[j]], If[numQ[[j]], 0.5, 1.2],
    letterQ[[j]], If[wordQ[[j]], 0.4, 1.5], 33 <= c <= 126, 0.8, c == 9, 2., True, 6.]];
  (* the character as the start of a restored one: the ways it can be read, each {how many characters it takes,
     {{cost, code point} ...} best first}. When the text has no NUL at all, a relay may have removed the NULs that the
     bytes 0x80 became: then a character is one (or two) short -- most often the punctuation U+3000-303F, whose middle
     byte is 0x80. Those readings cost a little more, the rare ones (the last byte was 0x80) more. *)
  rank[c_List] := SortBy[DeleteDuplicatesBy[Select[c, First[#] < Infinity &], Last], First];
  sj[l_, t_, pen_] := With[{cp = Lookup[$iSVMDSJISTable, Key[{l, t}], 0]}, {If[cp == 0, Infinity, iSVMDSJISCost[l, cp] + pen], cp}];
  multi[j_] := Which[
    mode === "UTF-8",
      If[98 <= codes[[j]] <= 105 || codes[[j]] == 111,
        With[{lead = (codes[[j]] - 96)*4096, pen = If[afterLetter[[j]], 1.5, 0.],   (* a letter after a letter: more likely a word *)
            y1s = If[j + 1 <= n, Select[img[codes[[j + 1]]], 128 <= # <= 191 &] - 128, {}],
            y2s = If[j + 2 <= n, Select[img[codes[[j + 2]]], 128 <= # <= 191 &] - 128, {}]},
          DeleteCases[{
            {3, rank[Flatten[Table[{iSVMDCharCost[lead + 64 a + b, mode] + pen, lead + 64 a + b}, {a, y1s}, {b, y2s}], 1]]},
            If[TrueQ[nulGone],
              {2, rank[Join[({iSVMDCharCost[lead + #, mode] + pen + 0.3, lead + #} &) /@ y1s,
                 ({iSVMDCharCost[lead + 64 #, mode] + pen + 0.9, lead + 64 #} &) /@ y1s]]}, Nothing],
            If[TrueQ[nulGone] && codes[[j]] == 99, {1, {{iSVMDCharCost[lead, mode] + pen + 0.6, lead}}}, Nothing]}, {_, {}}]],
        {}],
    True,
      With[{ls = Join[Select[img[codes[[j]]], 129 <= # <= 159 &], If[96 <= codes[[j]] <= 106, {codes[[j]] + 128}, {}]],
          (* the ordinary line end of the text is far more often a line end than a first byte; a letter after a letter is
             more likely a word *)
          pen = Which[MemberQ[le["LineEndCodes"], codes[[j]]], 0.8, codes[[j]] >= 96 && afterLetter[[j]], 1.5, True, 0.],
          ts = If[j + 1 <= n, Join[If[64 <= codes[[j + 1]] <= 126, {codes[[j + 1]]}, {}], Select[img[codes[[j + 1]]], 128 <= # <= 252 &]], {}]},
        If[ls === {}, {},
          DeleteCases[{{2, rank[Flatten[Table[sj[l, t, pen], {l, ls}, {t, ts}], 1]]}}, {_, {}}]]]];
  f = ConstantArray[0., n + 4]; ch = ConstantArray[{0, {}}, n];
  Do[
    Module[{best = lit[j] + f[[j + 1]], pick = {0, {}}},
      Scan[Function[o, With[{c = o[[2, 1, 1]] + f[[j + o[[1]]]]}, If[c < best, best = c; pick = o]]], multi[j]];
      f[[j]] = best; ch[[j]] = pick],
    {j, n, 1, -1}];
  out = ConstantArray["", n]; i = 1;
  While[i <= n,
    With[{p = ch[[i]], c = codes[[i]]},
      If[p[[1]] == 0,
        out[[++k]] = Which[c == -1 || c == 10, "\n", c == 13 && le["LitCR"] < 1., "\n",
          c == 13 || (c < 32 && c != 9) || c == 127, unexpl++; "\:3013", True, units[[i]]];
        i++,
        With[{alts = Take[Select[p[[2]], First[#] <= p[[2, 1, 1]] + 0.25 &], UpTo[3]]},
          restored++;
          With[{cp = alts[[1, 2]]}, If[12352 <= cp <= 12543, kana++]; If[19968 <= cp <= 40959, kanji++]];
          out[[++k]] = If[Length[alts] > 1, amb++; "\:3014" <> StringRiffle[FromCharacterCode[Last[#]] & /@ alts, "|"] <> "\:3015",
            FromCharacterCode[alts[[1, 2]]]]];
        i += p[[1]]]]];
  <|"Text" -> StringJoin[Take[out, k]], "Cost" -> f[[1]], "Restored" -> restored, "Kana" -> kana, "Kanji" -> kanji,
    "Ambiguous" -> amb, "Unexplained" -> unexpl, "Controls" -> ctrl|>];
(* addresses are left as they are *)
$iSVMDProtectRx = "https?://[A-Za-z0-9\\-._~:/?#\\[\\]@!$&'()*+,;=%]+|[A-Za-z0-9._%+\\-]+@[A-Za-z0-9\\-]+(?:\\.[A-Za-z0-9\\-]+)+";
(* the line ends of a damaged text. The byte 0x8A became a line feed and 0x8D a carriage return; a relay may then have
   turned a bare one into CR LF, and a stored body has every line end as LF. What a line end may stand for is read from
   what the text shows:
     CR LF beside bare LF and bare CR   -> CR LF is the line end, the bare ones are bytes (the text restores exactly);
     CR LF and bare CR, no bare LF      -> the bare LFs were turned into CR LF: a CR LF may be the byte 0x8A;
     CR LF and bare LF, no bare CR      -> a CR LF may be the byte 0x8D;
     one kind only (LF: a stored body)  -> a line end may be either byte.
   Owner's store, 2026-11-17: the bodies were not restored when they were taken in although their stored form was: the
   first version took every CR LF for a line end as soon as the text had one bare LF or CR. *)
iSVMDLineEnds[s_String] := Module[{crlf = StringContainsQ[s, "\r\n"], rest = StringDelete[s, "\r\n"], lf, cr},
  lf = StringContainsQ[rest, "\n"]; cr = StringContainsQ[rest, "\r"];
  <|"CRLF" -> Which[lf && cr, {}, ! lf && ! cr, {138, 141}, ! lf, {138}, True, {141}],
    "LF" -> If[! crlf && ! cr, {138, 141}, {138}],
    "CR" -> If[! crlf && ! lf, {138, 141}, {141}],
    "LitCRLF" -> If[lf && cr, 0.1, 0.3], "LitLF" -> If[crlf, 2., 0.3], "LitCR" -> If[crlf || lf, 3., 0.3],
    (* the units that are the ordinary line end of this text *)
    "LineEndCodes" -> Join[If[lf && cr, {}, {-1}], If[crlf, {}, {10}], If[crlf || lf, {}, {13}]],
    "Counts" -> <|"CRLF" -> StringCount[s, "\r\n"], "LF" -> StringCount[rest, "\n"], "CR" -> StringCount[rest, "\r"],
       "NUL" -> StringCount[s, FromCharacterCode[0]]|>|>];
iSVMDStripRestore[s_String, mode_String] := Module[{le = iSVMDLineEnds[s], nulGone = StringFreeQ[s, FromCharacterCode[0]], parts, rs},
  parts = StringSplit[s, x : RegularExpression[$iSVMDProtectRx] :> iSVMDKeep[x]];
  rs = Function[p, If[Head[p] === iSVMDKeep,
       <|"Text" -> First[p], "Cost" -> 0., "Restored" -> 0, "Kana" -> 0, "Kanji" -> 0, "Ambiguous" -> 0, "Unexplained" -> 0, "Controls" -> 0|>,
       iSVMDStripParse[p, mode, le, nulGone]]] /@ parts;
  Join[<|"Text" -> StringJoin[Lookup[rs, "Text"]]|>,
    Association[(# -> Total[Lookup[rs, #]]) & /@ {"Cost", "Restored", "Kana", "Kanji", "Ambiguous", "Unexplained", "Controls"}]]];
(* the signature: 7 bit only, and too many control characters for a text *)
iSVMDStrippedSignatureQ[s_String] := Module[{c = ToCharacterCode[s], n},
  n = Length[c];
  20 <= n <= 30000 && Max[c] <= 127 &&
    Count[c, _?((# < 32 && # != 9 && # != 10 && # != 13) || # == 127 &)] >= Max[5, 0.03 n]];
iSVMDStrippedSignatureQ[_] := False;
(* a restoration counts when it explains the control characters and gives Japanese *)
(* (read with the wrong one of the two encodings, the control characters can all become first bytes of some kanji: the
   share of kana tells a Japanese text from that) *)
iSVMDStripAcceptedQ[r_Association] := r["Kana"] >= 8 && r["Restored"] >= 12 && r["Kana"] >= 0.2 r["Restored"] &&
  r["Unexplained"] <= Max[1, Floor[0.03 r["Controls"]]];
iSVMDStripAcceptedQ[_] := False;
If[! AssociationQ[$iSVMDHighBitMemo], $iSVMDHighBitMemo = <||>];
iSVMDHighBitAnalyze[s_String] := Module[{key = Hash[s, "SHA256", "HexString"], r, u, j, ok},
  If[KeyExistsQ[$iSVMDHighBitMemo, key], Return[$iSVMDHighBitMemo[key]]];
  r = If[! iSVMDStrippedSignatureQ[s], <|"Signature" -> False, "Best" -> None|>,
    u = iSVMDStripRestore[s, "UTF-8"]; j = iSVMDStripRestore[s, "ShiftJIS"];
    ok = Select[{"UTF8HighBitStripped" -> u, "ShiftJISHighBitStripped" -> j}, iSVMDStripAcceptedQ[Last[#]] &];
    <|"Signature" -> True, "UTF-8" -> u, "ShiftJIS" -> j,
      "Best" -> If[ok === {}, None, First[First[SortBy[ok, Last[#]["Cost"] &]]]],
      "LineEnds" -> iSVMDLineEnds[s]["Counts"]|>];
  (* only what one pass needs is kept (the restored text is in it) *)
  If[Length[$iSVMDHighBitMemo] >= 4, $iSVMDHighBitMemo = <||>];
  $iSVMDHighBitMemo[key] = r; r];
iSVMDHighBitAnalyze[_] := <|"Signature" -> False, "Best" -> None|>;
iSVMDHighBitText[a_Association] := Which[
  a["Best"] === "UTF8HighBitStripped", a["UTF-8"]["Text"],
  a["Best"] === "ShiftJISHighBitStripped", a["ShiftJIS"]["Text"],
  True, $Failed];
(* the control characters the chosen restoration leaves unexplained *)
iSVMDHighBitLeft[a_Association] := Which[
  a["Best"] === "UTF8HighBitStripped", a["UTF-8"]["Unexplained"],
  a["Best"] === "ShiftJISHighBitStripped", a["ShiftJIS"]["Unexplained"],
  True, Infinity];
iSVMDHighBitLeft[_] := Infinity;
iSVMDRepairHighBit[name_String][s_String] := With[{a = iSVMDHighBitAnalyze[s]}, If[a["Best"] === name, iSVMDHighBitText[a], $Failed]];
iSVMDRepairHighBit[_][___] := $Failed;
(* what the ingest keeps about a damaged body: numbers only (how its line ends arrived, what each restoration gave) *)
iSVMDDamageNote[a_Association] := <|"LineEnds" -> Lookup[a, "LineEnds", Missing[]], "Best" -> Lookup[a, "Best", None],
  "StoredFormUsed" -> TrueQ[Lookup[a, "StoredFormUsed", False]],
  "UTF-8" -> KeyTake[Lookup[a, "UTF-8", <||>], {"Restored", "Kana", "Kanji", "Ambiguous", "Unexplained", "Controls"}],
  "ShiftJIS" -> KeyTake[Lookup[a, "ShiftJIS", <||>], {"Restored", "Kana", "Kanji", "Ambiguous", "Unexplained", "Controls"}]|>;
iSVMDDamageNote[_] := None;

$iSVMDBodyRepairs = {
  "UTF8HighBitStripped" -> iSVMDRepairHighBit["UTF8HighBitStripped"],
  "ShiftJISHighBitStripped" -> iSVMDRepairHighBit["ShiftJISHighBitStripped"],
  "JISWithoutEscape" -> iSVMDRepairJISNoEscape,
  "UTF8ReadAsWestern" -> (iSVMDRepairLines[#, "Western", "UTF-8"] &),
  "UTF8ReadAsShiftJIS" -> (iSVMDRepairLines[#, "ShiftJIS", "UTF-8"] &),
  "UTF8ReadAsEUCJP" -> (iSVMDRepairLines[#, "EUC-JP", "UTF-8"] &),
  "ShiftJISReadAsWestern" -> (iSVMDRepairLines[#, "Western", "ShiftJIS"] &),
  "EUCJPReadAsWestern" -> (iSVMDRepairLines[#, "Western", "EUC-JP"] &),
  "EUCJPReadAsShiftJIS" -> (iSVMDRepairLines[#, "ShiftJIS", "EUC-JP"] &),
  "ShiftJISReadAsEUCJP" -> (iSVMDRepairLines[#, "EUC-JP", "ShiftJIS"] &),
  "NumericCharacterReferences" -> iSVMDRepairNCR};
(* a reversal counts only when its result is clean and clearly more Japanese (kana: a wrongly read text has few) *)
iSVMDKanaRatio[cl_Association] := With[{n = Lookup[cl, "Length", 0] - Lookup[cl, "Whitespace", 0]}, If[n > 0, N[Lookup[cl, "Kana", 0]/n], 0.]];
iSVMDRepairHelpsQ[before_Association, after_Association] :=
  after["Replacement"] == 0 && after["C1"] == 0 && after["PrivateUse"] == 0 && after["Escape"] == 0 &&
  after["Kana"] >= 3 && iSVMDKanaRatio[after] > iSVMDKanaRatio[before];
iSVMDRepairHelpsQ[___] := False;
iSVMDApplyRepair[name_String, t_String] := With[{f = Lookup[Association[$iSVMDBodyRepairs], name, Missing[]]},
  If[MissingQ[f], $Failed, Quiet @ Check[TimeConstrained[f[t], 10, $Failed], $Failed]]];
iSVMDApplyRepair[___] := $Failed;

$iSVMDURLRx = "https?://[^\\s<>\"]+";
iSVMDLineKind[ln_String] := Module[{c = ToCharacterCode[ln]},
  Which[StringTrim[ln] === "", "E",
    StringMatchQ[StringTrim[ln], RegularExpression[$iSVMDURLRx]], "U",
    Count[c, _?(12352 <= # <= 12543 || 19968 <= # <= 40959 &)] > 0, "J",
    Max[c] <= 127, "A",
    True, "X"]];
iSVMDBodyProfileText[s_String] := Module[{t = iSVUINormalizeNewlines[s], cl, reps, urls, rest, na, moji, dp, hints, sus, shape, lines, hb},
  cl = iSVMDTextClasses[t];
  hb = iSVMDHighBitAnalyze[t];
  reps = Association[Function[r, With[{u = iSVMDApplyRepair[First[r], t]},
       If[StringQ[u], With[{c2 = iSVMDTextClasses[u]},
           If[iSVMDRepairHelpsQ[cl, c2], First[r] -> KeyTake[c2, {"Length", "ASCII", "Kana", "Kanji", "HalfwidthKana"}], Nothing]], Nothing]]] /@ $iSVMDBodyRepairs];
  urls = StringCases[t, RegularExpression[$iSVMDURLRx]];
  rest = StringLength[StringDelete[StringDelete[t, RegularExpression[$iSVMDURLRx]], WhitespaceCharacter]];
  na = cl["Length"] - cl["ASCII"] - cl["Whitespace"] - cl["Escape"] - cl["Control"];
  moji = StringCount[t, FromCharacterCode[16^^7e3a] | FromCharacterCode[16^^7e67] | FromCharacterCode[16^^7e5d]];
  dp = StringCount[t, "$" | "%"];
  lines = StringSplit[t, "\n", All];
  hints = Join[
    If[cl["HalfwidthKana"] > 0, {"HalfwidthKana"}, {}],
    If[cl["Escape"] > 0, {"EscapeCharacters"}, {}],
    (* a text does not have control characters: more than a few are what is left of damaged bytes *)
    If[cl["Control"] + cl["Escape"] >= Max[3, 0.02 cl["Length"]], {"ControlCharacters"}, {}],
    If[cl["Replacement"] > 0, {"ReplacementCharacters"}, {}],
    If[cl["C1"] > 0, {"C1Controls"}, {}],
    If[cl["PrivateUse"] > 0, {"PrivateUseCharacters"}, {}],
    If[iSVUILooksLikeHTML[t], {"HTMLLeft"}, {}],
    If[StringCount[t, RegularExpression["&#[xX]?[0-9a-fA-F]{2,7};"]] >= 3, {"NumericCharacterReferences"}, {}],
    If[StringCount[t, RegularExpression["=[0-9A-F]{2}"]] >= 8, {"QuotedPrintableLike"}, {}],
    If[StringCount[t, RegularExpression["%[0-9A-Fa-f]{2}"]] >= 8, {"PercentEncoding"}, {}],
    If[StringContainsQ[t, RegularExpression["(?<![A-Za-z0-9+/=:.?&%_-])[A-Za-z0-9+/]{64,}={0,2}"]], {"Base64Like"}, {}],
    If[moji >= 3 && moji >= 0.15 Max[cl["Kanji"], 1], {"UTF8ReadAsShiftJISLike"}, {}],
    If[cl["Latin1"] >= 6 && StringCount[t, FromCharacterCode[227] | FromCharacterCode[195] | FromCharacterCode[194]] >= 3, {"UTF8ReadAsWesternLike"}, {}],
    If[dp >= 10 && dp >= 0.12 Max[cl["ASCII"], 1], {"JISBytesAsASCIILike"}, {}]];
  sus = Cases[hints, "UTF8ReadAsShiftJISLike" | "UTF8ReadAsWesternLike" | "JISBytesAsASCIILike"];
  shape = Which[
    cl["Length"] - cl["Whitespace"] <= 0, "Empty",
    Length[reps] > 0, "Garbled:" <> First[Keys[reps]],
    sus =!= {}, "Suspect:" <> First[sus],
    cl["Replacement"] + cl["C1"] + cl["PrivateUse"] > 0 || MemberQ[hints, "ControlCharacters"], "Damaged",
    na == 0 && Length[urls] > 0 && rest < 12, "URLOnly",
    na == 0, "ASCII",
    cl["Kana"] >= 3 || cl["Kana"] + cl["Kanji"] >= 0.3 na, "Japanese",
    True, "OtherScript"];
  <|"Shape" -> shape, "Hints" -> hints, "Classes" -> cl,
    "Lines" -> Length[lines], "LineLengths" -> Take[StringLength /@ lines, UpTo[40]],
    "LineKinds" -> StringJoin[Take[iSVMDLineKind /@ lines, UpTo[200]]],
    "URLs" -> Length[urls], "CharactersOutsideURLs" -> rest,
    "ASCIIWords" -> StringCount[StringDelete[t, RegularExpression[$iSVMDURLRx]], RegularExpression["[A-Za-z]{3,}"]],
    (* a body with the signature of a lost 8th bit: what each restoration gives (numbers only, never the text) *)
    "HighBit" -> If[TrueQ[hb["Signature"]],
      <|"UTF-8" -> KeyDrop[hb["UTF-8"], "Text"], "ShiftJIS" -> KeyDrop[hb["ShiftJIS"], "Text"], "Best" -> hb["Best"]|>, None],
    "Repairs" -> reps|>];
iSVMDBodyProfileText[_] := <|"Shape" -> "BodyUnavailable"|>;

iSVMDBodyPlain[snap_Association] := Module[{rec = Quiet @ Check[snap["PayloadRefs", "Body"], Missing[]], dec, pt},
  If[! SourceVault`SourceVaultEncryptedRecordQ[rec], Return[Missing["NoEncryptedBody"]]];
  dec = SourceVault`SourceVaultDecryptRecord[rec];
  pt = If[Lookup[dec, "Status", ""] === "Ok", Quiet @ Check[dec["Plaintext"], Missing[]], Missing[]];
  If[AssociationQ[pt] && StringQ[Lookup[pt, "Body", Missing[]]], pt,
    Missing[ToString[Lookup[dec, "Reason", Lookup[dec, "Status", "DecryptFailed"]]]]]];
iSVMDBodyPlain[_] := Missing["NoSnapshot"];
iSVMDBodyProfileOne[snap_Association] := Module[{pt = iSVMDBodyPlain[snap], md = Lookup[snap, "MailMetadataPublic", <||>],
    d = Lookup[snap, "Derived", <||>]},
  Join[<|"RecordId" -> Lookup[snap, "RecordId", Missing[]], "Date" -> Lookup[md, "Date", Missing[]]|>,
    If[AssociationQ[pt], iSVMDBodyProfileText[pt["Body"]], <|"Shape" -> "BodyUnavailable", "Reason" -> First[pt, "Unknown"]|>],
    <|"WasHTML" -> TrueQ[Lookup[md, "BodyWasHTML", False]],
      "Charset" -> Lookup[md, "BodyCharset", Missing["NotRecorded"]],
      "Repaired" -> Lookup[md, "BodyRepaired", None],
      "Damage" -> Lookup[md, "BodyDamage", None],
      "Derived" -> <|"Status" -> Lookup[d, "DerivedStatus", Missing[]], "Grounding" -> Lookup[d, "DerivedGrounding", Missing[]],
         "Attempts" -> Lookup[d, "DerivedAttempts", Missing[]], "LastReason" -> Lookup[d, "DerivedLastReason", Missing[]],
         "SummaryLength" -> With[{sm = Lookup[d, "Summary", ""]}, If[StringQ[sm], StringLength[sm], 0]]|>|>]];
iSVMDBodyProfileResult[snaps_List] := Module[{ps = iSVMDBodyProfileOne /@ snaps},
  <|"Count" -> Length[ps], "Shapes" -> KeySort[Counts[ToString[Lookup[#, "Shape", "?"]] & /@ ps]],
    "Repairable" -> Count[ps, _?(StringStartsQ[ToString[Lookup[#, "Shape", ""]], "Garbled:"] &)], "Mails" -> ps|>];

iSVMDSelectSnapshots[mbox_String, period_, from_, subj_, lim_] := Module[{keys, rids, snaps, has},
  Quiet @ Check[SourceVaultMailEnsureLoaded[mbox, period], Null];
  keys = iSVMDResolvePeriod[SourceVaultMailAvailableShards[mbox], period];
  rids = DeleteDuplicates[Join @@ (Lookup[$iSVMDShardMembers, #, {}] & /@ keys)];
  snaps = Select[Lookup[$iSVMDStore, #, Missing[]] & /@ rids, AssociationQ];
  has[snap_, key_, x_] := StringContainsQ[ToString[Lookup[Lookup[snap, "MailMetadataPublic", <||>], key, ""]], x, IgnoreCase -> True];
  If[StringQ[from] && from =!= "", snaps = Select[snaps, has[#, "From", from] &]];
  If[StringQ[subj] && subj =!= "", snaps = Select[snaps, has[#, "Subject", subj] &]];
  snaps = SortBy[snaps, ToString[Lookup[Lookup[#, "MailMetadataPublic", <||>], "Date", ""]] &];
  If[IntegerQ[lim] && lim >= 0, Take[snaps, UpTo[lim]], snaps]];

Options[SourceVaultMailBodyProfile] = {"From" -> All, "Subject" -> All, "Limit" -> 200};
SourceVaultMailBodyProfile[rid_String, OptionsPattern[]] := With[{snap = SourceVaultMailSnapshotGet[rid]},
  If[AssociationQ[snap], iSVMDBodyProfileOne[snap], <|"RecordId" -> rid, "Shape" -> "BodyUnavailable", "Reason" -> "NotFound"|>]];
SourceVaultMailBodyProfile[rids : {___String}, OptionsPattern[]] :=
  iSVMDBodyProfileResult[Select[SourceVaultMailSnapshotGet /@ rids, AssociationQ]];
SourceVaultMailBodyProfile[mbox_String, period : Except[_Rule | _RuleDelayed], OptionsPattern[]] :=
  iSVMDBodyProfileResult[iSVMDSelectSnapshots[mbox, period, OptionValue["From"], OptionValue["Subject"], OptionValue["Limit"]]];

Options[SourceVaultMailBodyRepair] = {"From" -> All, "Subject" -> All, "Limit" -> 200, "DryRun" -> True, "Repair" -> Automatic,
  "Persist" -> True};
SourceVaultMailBodyRepair[mbox_String, period : Except[_Rule | _RuleDelayed], OptionsPattern[]] :=
  Module[{snaps, dry, only, persist, names = {}, repaired = 0, clean = 0, failBody = 0, failEnc = 0},
    snaps = iSVMDSelectSnapshots[mbox, period, OptionValue["From"], OptionValue["Subject"], OptionValue["Limit"]];
    dry = ! (OptionValue["DryRun"] === False);
    only = OptionValue["Repair"]; persist = TrueQ[OptionValue["Persist"]];
    Do[
      Module[{pt = iSVMDBodyPlain[snap], raw, t, prof, name, fixed, pl, put, snap2, pr, md, d, plain2},
        If[! AssociationQ[pt], failBody++; Continue[]];
        raw = pt["Body"]; t = iSVUINormalizeNewlines[raw];
        prof = iSVMDBodyProfileText[raw];
        name = If[StringQ[only], If[KeyExistsQ[prof["Repairs"], only], only, Missing["NotApplicable"]],
          First[Keys[prof["Repairs"]], Missing["NothingToRepair"]]];
        If[! StringQ[name], clean++; Continue[]];
        fixed = iSVMDApplyRepair[name, t];
        If[! StringQ[fixed] || fixed === t, clean++; Continue[]];
        AppendTo[names, name];
        If[dry, Continue[]];
        pl = With[{p = Lookup[Lookup[snap, "Derived", <||>], "PrivacyLevel", Automatic]},
          If[NumericQ[p], p, $SourceVaultDefaultImportedMailPL]];
        (* the text as it was stays in the record (encrypted); an earlier BodyBeforeRepair is not overwritten *)
        plain2 = Join[pt, <|"Body" -> fixed|>, If[KeyExistsQ[pt, "BodyBeforeRepair"], <||>, <|"BodyBeforeRepair" -> raw|>]];
        put = SourceVault`SourceVaultEncryptedPut[plain2,
          "PrivacyLevel" -> pl, "ContentType" -> "MailBody", "Persist" -> False, "SensitiveFields" -> Keys[plain2]];
        If[Lookup[put, "Status", ""] =!= "Stored", failEnc++; Continue[]];
        snap2 = snap;
        pr = snap2["PayloadRefs"]; pr["Body"] = put["Record"]; snap2["PayloadRefs"] = pr;
        md = snap2["MailMetadataPublic"]; md["BodyRepaired"] = name; snap2["MailMetadataPublic"] = md;
        (* what was derived from the garbled text (summary, category, deadline) is derived again *)
        d = KeyDrop[Lookup[snap2, "Derived", <||>], {"DerivedGrounding", "DerivedGroundingScore", "DerivedAttempts",
           "DerivedLastReason", "DerivedLastAttemptAt", "DerivedRejected", "DerivedForeignAnchors"}];
        d["DerivedStatus"] = "Pending"; snap2["Derived"] = d;
        SourceVaultMailSnapshotPut[snap2, "Persist" -> False];
        repaired++],
      {snap, snaps}];
    If[! dry && persist && repaired > 0, SourceVaultMailStoreSave["All" -> False]];
    Join[<|"Status" -> "Ok", "MBox" -> mbox, "Selected" -> Length[snaps], "Repairable" -> Length[names],
        "Repairs" -> KeySort[Counts[names]], "Repaired" -> repaired, "NothingToRepair" -> clean,
        "FailedBodyDecrypt" -> failBody, "FailedEncrypt" -> failEnc, "DryRun" -> dry|>,
      (* 2026-11-17: the repaired mails wait to be derived again. That is one LLM call per mail: on a kernel with a front
         end it belongs in the separate process (ClaudeGenerateMailSummaries), not in an evaluation of the notebook --
         the owner's front end froze when the batch was evaluated directly. The expression is handed over, not run. *)
      If[repaired > 0,
        <|"Next" -> "ClaudeGenerateMailSummaries[" <> ToString[mbox, InputForm] <> ", Infinity, " <> ToString[period, InputForm] <> "]"|>,
        <||>]]];

(* \:300c<mbox>\:306e\:65b0\:7740\:30e1\:30fc\:30eb\:306b\:30b5\:30de\:30ea\:30fc\:3092\:8ffd\:52a0\:300d\:306e\:6b63\:6e961\:95a2\:6570\:3002EnsureLoaded(\:30b9\:30b3\:30fc\:30d7\:78ba\:5b9a)\[RightArrow]
   \:305d\:306e mbox \:306e\:672a\:51e6\:7406\:3060\:3051\:3092\:30d0\:30c3\:30c1\:8981\:7d04\:30fb\:6c38\:7d9a\:5316\:3001\:3092\:5185\:5305\:3059\:308b\:3002
   \:91cd\:8981: \:5916\:90e8 WolframScript \:30b8\:30e7\:30d6\:3078\:9000\:907f\:3055\:308c\:305f\:3068\:304d\:3001\:5b50\:30d7\:30ed\:30bb\:30b9\:306f\:30e1\:30fc\:30eb\:30b9\:30c8\:30a2\:304c\:7a7a
   \:304b\:3089\:59cb\:307e\:308b (SourceVaultMailDerivedPending[]=0)\:3002EnsureLoaded \:3092\:5f0f\:306e\:5916\:3067\:6e08\:307e\:305b\:3066
   \:30d0\:30c3\:30c1\:3060\:3051\:3092\:5916\:90e8\:5316\:3059\:308b\:3068 0 \:4ef6\:51e6\:7406\:3067\:7d42\:308f\:308b\:3002\:672c\:95a2\:6570\:306f\:4e21\:8005\:30921\:5f0f\:306b\:9589\:3058\:8fbc\:3081\:308b\:306e\:3067\:3001
   \:63d0\:6848\:304c `SourceVaultMailAddSummaries["univ","Latest"]` \:5358\:4f53\:3067\:3082\:5916\:90e8\:30d7\:30ed\:30bb\:30b9\:3067
   \:81ea\:5df1\:5b8c\:7d50\:3057\:3066\:30ed\:30fc\:30c9\[RightArrow]\:8981\:7d04\:307e\:3067\:8d70\:308b\:3002mbox \:7d5e\:308a\:306f\:6b63\:3057\:3044\:30d1\:30b9 #["MailSource"]["MBox"] \:3092\:4f7f\:3046\:3002 *)
Options[SourceVaultMailAddSummaries] =
  {"Limit" -> Infinity, "Persist" -> True, "CheckpointEvery" -> 3,
   "Refresh" -> None, "DateFrom" -> Automatic, "DateTo" -> Automatic, "RepairBodiesFrom" -> None};
(* 2026-12-15: the period is not a rule. SourceVaultMailAddSummaries[mbox, "DateFrom" -> d] (the owner's saved prompt)
   was read as period = ("DateFrom" -> d): no shard was loaded for it and the option was not applied. *)
SourceVaultMailAddSummaries[mbox_String, period : Except[_Rule | _RuleDelayed] : "Latest",
    OptionsPattern[]] :=
  Module[{ensured, result, rfrom = OptionValue["RepairBodiesFrom"], repair = None},
    ensured = SourceVaultMailEnsureLoaded[mbox, period];
    (* 2026-11-18 "RepairBodiesFrom" -> "example.jp": first restore the bodies of that sender in the period that lost
       their 8th bit (SourceVaultMailBodyRepair), then make the summaries. This function is what the separate process
       runs (ClaudeGenerateMailSummaries hands its options through), so a repair over many months and the LLM calls that
       follow happen there and nothing long is evaluated on the kernel of the front end -- the owner's front end froze
       when the summaries were evaluated in a notebook. "Limit" -> 0 makes it the repair alone. *)
    If[StringQ[rfrom] && rfrom =!= "",
      repair = Quiet[SourceVaultMailBodyRepair[mbox, period, "From" -> rfrom, "DryRun" -> False, "Limit" -> Infinity,
         "Persist" -> OptionValue["Persist"]]];
      If[! AssociationQ[repair], repair = <|"Status" -> "Error", "Reason" -> "RepairFailed"|>]];
    result = SourceVaultInferMailDerivedBatch[
      (* \:65e2\:5b9a Refresh=None (=Pending \:306e\:307f) \:3092 mbox \:3067\:7d5e\:308b\:3002MBox \:5f8c\:30d5\:30a3\:30eb\:30bf\:306f
         #["MailSource"]["MBox"] \:3067\:5224\:5b9a\:3057\:3001\:4ed6 mbox \:306e\:672a\:51e6\:7406\:3092\:5dfb\:304d\:8fbc\:307e\:306a\:3044\:3002 *)
      "MBox"    -> mbox,
      "Limit"   -> OptionValue["Limit"],
      "Persist" -> OptionValue["Persist"],
      (* \:5206\:985e\:304c\:7a7a\:306e\:307e\:307e\:6b8b\:3063\:305f snapshot \:306f "Refresh" -> "MissingCategory" \:3067\:518d\:63a8\:8ad6\:3067\:304d\:308b\:3002
         \:305d\:308c\:306f\:30ed\:30fc\:30c9\:6e08\:307f\:5168\:6708\:3092\:8d70\:67fb\:3059\:308b\:306e\:3067\:3001\:53e4\:3044\:6708\:307e\:3067\:5dfb\:304d\:8fbc\:307e\:306a\:3044\:3088\:3046 DateFrom/DateTo \:3067\:7d5e\:308c\:308b\:3002 *)
      "Refresh"  -> OptionValue["Refresh"],
      "DateFrom" -> OptionValue["DateFrom"],
      "DateTo"   -> OptionValue["DateTo"],
      (* \:540c\:671f\:5b9f\:884c\:304c\:6253\:3061\:5207\:3089\:308c\:3066\:3082\:9032\:6357\:304c\:6b8b\:308b\:3088\:3046\:983b\:7e41\:306b\:4fdd\:5b58 (\:65e2\:5b9a 3 \:4ef6\:3054\:3068)\:3002 *)
      "CheckpointEvery" -> OptionValue["CheckpointEvery"]];
    Join[<|"Status" -> "Ok", "MBox" -> mbox, "Period" -> period,
        "Loaded" -> ensured, "Batch" -> result|>,
      If[AssociationQ[repair], <|"Repair" -> KeyDrop[repair, "Next"]|>, <||>]]];

(* ---- \:5b9f IMAP source (Python imaplib \:7d4c\:7531) ---- *)
(* Period \:53d7\:7406\:5f62\:5f0f:
   "Latest"(\:76f4\:8fd114\:65e5) / n(\:76f4\:8fd1n\:65e5, \:6574\:6570) /
   {\:5e74, \:6708}(\:305d\:306e\:6708) / {\:5e74, \:6708, \:65e5}(\:305d\:306e\:65e5) / {from, to}(\:660e\:793a ISO \:7bc4\:56f2) /
   "YYYYMM"(\:305d\:306e\:6708) / "YYYY"(\:305d\:306e\:5e74) *)
iSVIMAPFmt[d_] := DateString[d, {"Year", "-", "Month", "-", "Day"}];
iSVIMAPDateRange[period_] :=
  Module[{today = DateObject[Take[DateList[], 3]]},
    Which[
      period === "Latest", {iSVIMAPFmt[DatePlus[today, {-14, "Day"}]], iSVIMAPFmt[DatePlus[today, {1, "Day"}]]},
      IntegerQ[period], {iSVIMAPFmt[DatePlus[today, {-period, "Day"}]], iSVIMAPFmt[DatePlus[today, {1, "Day"}]]},
      MatchQ[period, {_Integer, _Integer}],   (* {\:5e74, \:6708} -> \:305d\:306e\:6708 *)
        With[{s = DateObject[{period[[1]], period[[2]], 1}]},
          {iSVIMAPFmt[s], iSVIMAPFmt[DatePlus[s, {1, "Month"}]]}],
      MatchQ[period, {_Integer, _Integer, _Integer}],  (* {\:5e74, \:6708, \:65e5} -> \:305d\:306e\:65e5 *)
        With[{s = DateObject[{period[[1]], period[[2]], period[[3]]}]},
          {iSVIMAPFmt[s], iSVIMAPFmt[DatePlus[s, {1, "Day"}]]}],
      MatchQ[period, {_, _}], {ToString[period[[1]]], ToString[period[[2]]]},
      StringQ[period] && StringLength[period] === 6 && StringMatchQ[period, DigitCharacter ..],
        With[{s = DateObject[{ToExpression@StringTake[period, 4], ToExpression@StringTake[period, {5, 6}], 1}]},
          {iSVIMAPFmt[s], iSVIMAPFmt[DatePlus[s, {1, "Month"}]]}],
      StringQ[period] && StringLength[period] === 4 && StringMatchQ[period, DigitCharacter ..],
        With[{s = DateObject[{ToExpression[period], 1, 1}]},
          {iSVIMAPFmt[s], iSVIMAPFmt[DatePlus[s, {1, "Year"}]]}],
      True, iSVIMAPDateRange["Latest"]]];

(* \:6dfb\:4ed8\:306e\:89aa\:30eb\:30fc\:30c8 ($SourceVaultLegacyMailRoot \:306f\:65e2\:5b9a\:5024\:306a\:3057\:306e\:7d20\:30b7\:30f3\:30dc\:30eb\:306a\:306e\:3067
   \:6587\:5b57\:5217\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af\:3092\:81ea\:524d\:3067\:6301\:3064\:3002mailui \:306e iSVUILegacyRoot \:3068\:540c\:30ed\:30b8\:30c3\:30af)\:3002 *)
iSVIMAPLegacyRoot[] :=
  If[StringQ[SourceVault`$SourceVaultLegacyMailRoot],
    SourceVault`$SourceVaultLegacyMailRoot,
    FileNameJoin[{DirectoryName[
       Quiet@Check[SourceVault`$SourceVaultRoots["PrivateVault"], $TemporaryDirectory]], "mails"}]];

iSVIMAPPythonSource[mbox_String, srcOpts_Association] :=
  Module[{acct, pw, range, attBase, session, code, res},
    acct = iSVMDGetMailAccount[mbox];
    If[! AssociationQ[acct],
      Return[{<|"_error" -> "UnregisteredMailbox: " <> mbox <>
         " \[LongDash] SourceVaultRegisterMailAccount \:3067\:767b\:9332\:3057\:3066\:304f\:3060\:3055\:3044"|>}]];
    (* 2026-08-06: SystemCredential \:76f4\:63a5\:547c\:3073\:51fa\:3057\:3092\:3084\:3081 NBAccess \:306e\:6b63\:898f\:53e3\:3092\:901a\:3059\:3002
       NBGetCredential \:306f\:672a\:8a2d\:5b9a\:3092 Missing \:3067\:8fd4\:3059\:306e\:3067\:3001\:5f93\:6765\:306e\:6587\:5b57\:5217\:5224\:5b9a\:3082\:6b8b\:3057\:3066\:304a\:304f\:3002 *)
    pw = Quiet@Check[
      With[{v = NBAccess`NBGetCredential[acct["CredKey"]]},
        If[StringQ[v], v, "$Failed"]], "$Failed"];
    If[pw === "" || pw === "Null" || pw === "$Failed" || StringContainsQ[pw, "Missing"],
      Return[{<|"_error" -> "NoCredential: SystemCredential[\"" <> acct["CredKey"] <> "\"] \:672a\:8a2d\:5b9a"|>}]];
    range = iSVIMAPDateRange[Lookup[srcOpts, "Period", "Latest"]];
    attBase = FileNameJoin[{iSVIMAPLegacyRoot[], mbox}];
    If[! StringQ[attBase], Return[{<|"_error" -> "AttachmentRootUnresolved"|>}]];
    session = Quiet@Check[StartExternalSession["Python"], $Failed];
    If[Head[session] =!= ExternalSessionObject,
      Return[{<|"_error" -> "PythonSessionFailed: ExternalEvaluate[\"Python\"] \:4e0d\:53ef (Python \:767b\:9332\:8981\:78ba\:8a8d)"|>}]];
    code = iSVBuildPython[acct["Server"], acct["Port"], acct["User"], pw,
       range[[1]], range[[2]], attBase, Lookup[srcOpts, "MaxEmails", Automatic],
       Lookup[srcOpts, "SearchFrom", None]];
    res = Quiet@Check[ExternalEvaluate[session, code], $Failed];
    Quiet@DeleteObject[session];
    If[! ListQ[res], Return[{<|"_error" -> "PythonEvalFailed"|>}]];
    (* python \:306f dict \:306e\:30ea\:30b9\:30c8\:3092\:8fd4\:3059 -> WL Association \:5316\:3001\:30ad\:30fc\:540d\:306f maildb \:4e92\:63db *)
    (Association[#] & /@ Select[res, AssociationQ]) /.
       r_Association :> KeyMap[ToString, r]];

(* ---- the text decoding of the IMAP fetcher (Python source) ----
   2026-11-17: the fetcher decoded a body with the declared charset, or as UTF-8 when none was declared or Python did
   not know the name, and dropped what did not decode. The reading is now chosen in this order:
     1. ISO-2022-JP, when the bytes carry its escape sequences, whatever the header says. It is read through CP932 so
        that the Microsoft extensions (NEC special characters, half-width katakana) survive;
     2. the declared charset, when it decodes without an error and without C1 controls -- unless the bytes are 8 bit
        and valid UTF-8 under another declaration (then UTF-8, a wrong declaration being far likelier than chance);
     3. UTF-8, when the bytes are valid UTF-8; plain ASCII when they are 7 bit;
     4. with no usable declaration, or one that is generic (us-ascii, iso-8859-1, windows-1252, utf-8) or the other
        Japanese one: CP932 / EUC-JP, the reading with the more kana -- under a Western declaration only when it has
        kana at all; otherwise Windows-1252 (ISO-8859-1 mails carry its punctuation);
     5. the declared charset with replacement characters (the result then says "replace").
   Charset names are normalized (x-sjis / windows-31j -> cp932, iso-2022-jp-ms / cp50220 -> ISO-2022-JP, gb2312 / gbk ->
   gb18030, ...). info (a list) receives the declared charset and the reading that was used. The headers go the same
   way (_dec). No backslash and no double quote in this code (it is embedded in WL strings).
   The cases are in test codes/SourceVault_mailbodydecode_cases.py (run by SourceVault_mailbodydecode_test.wls).
   (Second version, same day: the owner's repair fetch showed a body read with replacement characters under gb2312,
   and the first version could prefer a wrong reading when a text was mostly half-width katakana.) *)
iSVMDPyTextSource[] := StringJoin[{
"import codecs\n",
"from email.header import decode_header\n",
"_CSMAP={'shift_jis':'cp932','shift-jis':'cp932','sjis':'cp932','x-sjis':'cp932','ms_kanji':'cp932','windows-31j':'cp932','cp932':'cp932','ms932':'cp932','csshiftjis':'cp932','x-ms-cp932':'cp932','euc-jp':'euc_jp','x-euc-jp':'euc_jp','eucjp':'euc_jp','euc_jp':'euc_jp','cseucpkdfmtjapanese':'euc_jp','utf8':'utf-8','utf-8':'utf-8','unicode-1-1-utf-8':'utf-8','gb2312':'gb18030','gb_2312-80':'gb18030','gbk':'gb18030','x-gbk':'gb18030','cp936':'gb18030','euc-cn':'gb18030','gb18030':'gb18030'}\n",
"_JISNAMES=('iso-2022-jp','iso2022-jp','iso2022_jp','iso2022jp','iso-2022-jp-ms','iso-2022-jp-1','iso-2022-jp-2','iso-2022-jp-3','iso-2022-jp-ext','iso-2022-jp-2004','cp50220','cp50221','cp50222','csiso2022jp','x-iso-2022-jp')\n",
"def _norm_cs(cs):\n",
"    if not cs: return None\n",
"    c=str(cs).strip().strip(chr(34)).strip(chr(39)).lower()\n",
"    if c in _JISNAMES: return 'jis'\n",
"    if c in _CSMAP: return _CSMAP[c]\n",
"    try: return codecs.lookup(c).name\n",
"    except Exception: return None\n",
"def _jis2sjis(b):\n",
"    out=bytearray(); mode='A'; i=0; n=len(b)\n",
"    while i<n:\n",
"        c=b[i]\n",
"        if c==27 and i+2<n:\n",
"            s=bytes(b[i+1:i+3])\n",
"            if s in (b'$B',b'$@'): mode='K'; i+=3; continue\n",
"            if s in (b'(B',b'(J'): mode='A'; i+=3; continue\n",
"            if s==b'(I': mode='H'; i+=3; continue\n",
"            if s==b'$(' and i+3<n: mode='X'; i+=4; continue\n",
"        if mode=='K' and i+1<n and 33<=c<=126 and 33<=b[i+1]<=126:\n",
"            j1=c; j2=b[i+1]\n",
"            s1=((j1-33)>>1)+129\n",
"            if s1>159: s1+=64\n",
"            if j1&1:\n",
"                s2=j2+31\n",
"                if s2>=127: s2+=1\n",
"            else:\n",
"                s2=j2+126\n",
"            out.append(s1); out.append(s2); i+=2; continue\n",
"        if mode=='H' and 33<=c<=95: out.append(c|128); i+=1; continue\n",
"        if mode=='X' and i+1<n and 33<=c<=126: out.append(63); i+=2; continue\n",
"        out.append(c); i+=1\n",
"    return bytes(out)\n",
"def _bad(t):\n",
"    k=0\n",
"    for ch in t:\n",
"        o=ord(ch)\n",
"        if o==65533 or 128<=o<=159: k+=1\n",
"    return k\n",
"def _kana(t):\n",
"    k=0\n",
"    for ch in t:\n",
"        if 12352<=ord(ch)<=12543: k+=1\n",
"    return k\n",
"def _score(t):\n",
"    k=0; c=0; h=0\n",
"    for ch in t:\n",
"        o=ord(ch)\n",
"        if 12352<=o<=12543: k+=1\n",
"        elif 19968<=o<=40959: c+=1\n",
"        elif 65377<=o<=65439: h+=1\n",
"    return 2*k+c-h-3*_bad(t)\n",
"def _txt(b,cs=None,info=None):\n",
"    def _note(tag):\n",
"        if info is not None: info.append(tag)\n",
"    def _strict(name,data):\n",
"        try: return data.decode(name)\n",
"        except Exception: return None\n",
"    if b is None: return ''\n",
"    if isinstance(b,str): return b\n",
"    b=bytes(b)\n",
"    if not b: return ''\n",
"    c=_norm_cs(cs)\n",
"    if (b.find(bytes([27,36]))>=0) or (b.find(bytes([27,40]))>=0):\n",
"        try: j=_jis2sjis(b).decode('cp932','replace')\n",
"        except Exception: j=None\n",
"        if j is not None and (_bad(j)==0 or _score(j)>0):\n",
"            _note('iso-2022-jp'); return j\n",
"    hi=0\n",
"    for x in b:\n",
"        if x>127: hi+=1\n",
"    u=_strict('utf-8',b) if hi>0 else None\n",
"    d=None\n",
"    if c and c!='jis':\n",
"        d=_strict(c,b)\n",
"        if d is not None and _bad(d)>0: d=None\n",
"    if d is not None:\n",
"        if u is None or c=='utf-8' or _score(d)>2*_score(u)+2:\n",
"            _note(c); return d\n",
"        _note('utf-8'); return u\n",
"    if u is not None:\n",
"        _note('utf-8'); return u\n",
"    if hi==0:\n",
"        _note('ascii'); return b.decode('ascii','replace')\n",
"    west=c in ('ascii','iso8859-1','cp1252')\n",
"    if c is None or c=='jis' or west or c in ('utf-8','cp932','euc_jp'):\n",
"        best=None; bs=0; bt=''\n",
"        for nm in ('cp932','euc_jp'):\n",
"            t=_strict(nm,b)\n",
"            if t is not None and _bad(t)==0:\n",
"                sc=_score(t)\n",
"                if best is None or sc>bs: best=t; bs=sc; bt=nm\n",
"        if best is not None and ((not west and bs>0) or _kana(best)>=2):\n",
"            _note(bt); return best\n",
"        if west or c is None or c=='jis':\n",
"            t=_strict('cp1252',b)\n",
"            if t is not None:\n",
"                _note('cp1252'); return t\n",
"            _note('iso8859-1'); return b.decode('latin-1')\n",
"    _note('replace')\n",
"    try: return b.decode(c if (c and c!='jis') else 'utf-8','replace')\n",
"    except Exception: return b.decode('utf-8','replace')\n",
"def _dec(s):\n",
"    if s is None: return ''\n",
"    out=''\n",
"    try: parts=decode_header(s)\n",
"    except Exception: return str(s)\n",
"    for t,enc in parts:\n",
"        if isinstance(t,bytes): out+=_txt(t,enc)\n",
"        elif chr(27) in t: out+=_txt(t.encode('latin-1','ignore'))\n",
"        else: out+=t\n",
"    return out\n",
"def _body(m,info=None):\n",
"    def _one(p):\n",
"        pl=p.get_payload(decode=True)\n",
"        if not pl: return ''\n",
"        if info is not None: info.append(str(p.get_content_charset()))\n",
"        return _txt(pl,p.get_content_charset(),info)\n",
"    if m.is_multipart():\n",
"        for p in m.walk():\n",
"            if p.get_content_type()=='text/plain' and 'attachment' not in str(p.get('Content-Disposition')):\n",
"                t=_one(p)\n",
"                if t: return t\n",
"        return ''\n",
"    return _one(m)\n"}];

(* "SearchFrom": only letters, digits and @ . _ - go into the search command *)
iSVMDSearchFromOKQ[x_] := StringQ[x] && StringMatchQ[x, RegularExpression["[A-Za-z0-9@._\\-]{1,100}"]];

iSVBuildPython[server_, port_, user_, pw_, since_, before_, attBase_, maxN_, from_ : None] :=
  Module[{maxLine, fromPart},
    fromPart = If[iSVMDSearchFromOKQ[from], " FROM \"" <> from <> "\"", ""];
    (* try \:30d6\:30ed\:30c3\:30af\:5185 (4\:30b9\:30da\:30fc\:30b9) \:306b\:633f\:5165\:3055\:308c\:308b\:306e\:3067 4\:30b9\:30da\:30fc\:30b9\:5b57\:4e0b\:3052\:30028\:30b9\:30da\:30fc\:30b9\:3060\:3068 IndentationError \:3067 script \:5168\:4f53\:304c PythonEvalFailed \:306b\:306a\:308b *)
    maxLine = If[IntegerQ[maxN], "    email_ids = email_ids[-" <> ToString[maxN] <> ":]\n", ""];
    StringJoin[{
"import imaplib, email, os, json, re\n",
"from email.header import decode_header\n",
"from email.utils import parsedate_to_datetime\n",
iSVMDPyTextSource[],     (* _dec (headers) and _body (the text part), with the charset handling *)
"_out=[]\n",
"try:\n",
"    c=imaplib.IMAP4_SSL('"<>server<>"',"<>ToString[port]<>")\n",
"    c.login('"<>user<>"','"<>StringReplace[pw,{"\\"->"\\\\","'"->"\\'"}]<>"')\n",
"    c.select('INBOX')\n",
"    typ,data=c.search(None,'(SINCE \""<>iSVImapDate[since]<>"\" BEFORE \""<>iSVImapDate[before]<>"\""<>fromPart<>")')\n",
"    email_ids=data[0].split()\n",
maxLine,
"    for eid in email_ids:\n",
"        typ,md=c.fetch(eid,'(RFC822)')\n",
"        if not md or not md[0]: continue\n",
"        m=email.message_from_bytes(md[0][1])\n",
"        try: _rh='\\n'.join('%s: %s'%(k,v) for k,v in m.items())\n",
"        except: _rh=''\n",
"        try: dt=parsedate_to_datetime(m.get('Date'))\n",
"        except: dt=None\n",
"        ym=dt.strftime('%Y%m') if dt else '000000'\n",
"        attdir=os.path.join('"<>StringReplace[attBase,"\\"->"\\\\"]<>"',ym+'_attachment')\n",
"        names=[]\n",
"        for p in m.walk():\n",
"            fn=p.get_filename()\n",
"            if fn:\n",
"                fn=_dec(fn); names.append(fn)\n",
"                try:\n",
"                    os.makedirs(attdir,exist_ok=True)\n",
"                    with open(os.path.join(attdir,fn),'wb') as fh: fh.write(p.get_payload(decode=True) or b'')\n",
"                except: pass\n",
"        _bi=[]\n",
"        _out.append({'id':m.get('Message-ID') or _dec(m.get('Subject')),\n",
"          'date':dt.isoformat() if dt else '','subject':_dec(m.get('Subject')),\n",
"          'from':_dec(m.get('From')),'to':_dec(m.get('To')),'cc':_dec(m.get('Cc')) or '',\n",
"          'body':_body(m,_bi),'bodycharset':'>'.join(_bi[-2:]),'attachment':','.join(names),'rawheader':_rh})\n",
"    c.logout()\n",
"except Exception as e:\n",
"    _out=[{'_error':str(e)}]\n",
"_out\n"}]];

iSVImapDate[iso_String] :=
  Module[{d = Quiet@Check[DateObject[iso], $Failed]},
    If[Head[d] === DateObject, DateString[d, {"Day", "-", "MonthNameShort", "-", "Year"}], iso]];

(* ---- source provider registry (weak coupling) ----
   AuthMethod -> Function[{mbox, srcOpts}, records]. SourceVault_mailgraph.wl
   registers "Graph". Accounts without AuthMethod, or with an AuthMethod that
   has no registered provider, use the imaplib source exactly as before. *)
If[! AssociationQ[$SourceVaultMailSourceProviders],
  $SourceVaultMailSourceProviders = <||>];

iSVMDResolveMessageSource[mbox_String] :=
  Module[{acct, method, prov},
    acct = iSVMDGetMailAccount[mbox];
    method = If[AssociationQ[acct],
       ToString@Lookup[acct, "AuthMethod", "IMAP"], "IMAP"];
    prov = Lookup[$SourceVaultMailSourceProviders, method, Missing[]];
    If[MissingQ[prov],
      Function[so, iSVIMAPPythonSource[mbox, so]],
      With[{p = prov}, Function[so, p[mbox, so]]]]];

(* ---- fetch \:30a8\:30f3\:30c8\:30ea ---- *)
Options[SourceVaultMailFetchNew] = {
   "Period" -> "Latest", "Process" -> False, "MessageSource" -> Automatic,
   "Inferencer" -> Automatic, "Persist" -> True, "MaxEmails" -> Automatic,
   "Overwrite" -> False, "OverwriteFilter" -> All, "SearchFrom" -> None};

SourceVaultMailFetchNew[mbox_String, OptionsPattern[]] :=
  Module[{src, msgs, errs, existsQ, newMsgs, toStore, infer, overwrite, result, ofilter, sfrom,
      processed = 0, stored = 0, overwritten = 0},
    src = With[{ms = OptionValue["MessageSource"]},
      (* Automatic: dispatch on the account's AuthMethod via the provider
         registry (Graph etc.); default/unknown methods keep imaplib.
         Note: an explicit If, not "/. Automatic -> ...", so an injected fake
         whose body happens to contain Automatic is never rewritten. *)
      If[ms === Automatic, iSVMDResolveMessageSource[mbox], ms]];
    (* 2026-11-17 "SearchFrom": only the mails whose sender contains this string are asked of the server (a repair of one
       sender's mails without reading the whole month: a month of 608 mails took 18 minutes). The fetched mails are
       filtered here as well, so that a source that does not know the key gives the same result. *)
    sfrom = OptionValue["SearchFrom"];
    If[StringQ[sfrom] && ! iSVMDSearchFromOKQ[sfrom],
      Return[<|"Status" -> "Error", "Reason" -> "BadSearchFrom", "MBox" -> mbox|>]];
    msgs = src[<|"Period" -> OptionValue["Period"], "MaxEmails" -> OptionValue["MaxEmails"], "Mbox" -> mbox,
       "SearchFrom" -> If[StringQ[sfrom], sfrom, None]|>];
    If[! ListQ[msgs],
      Return[<|"Status" -> "Error", "Reason" -> "FetchFailed", "MBox" -> mbox|>]];
    errs = Select[msgs, AssociationQ[#] && KeyExistsQ[#, "_error"] &];
    If[errs =!= {},
      Return[<|"Status" -> "Error", "Reason" -> "IMAPError", "MBox" -> mbox,
        "Detail" -> Lookup[First[errs], "_error", ""]|>]];
    msgs = Select[msgs, AssociationQ];
    If[StringQ[sfrom], msgs = Select[msgs, StringContainsQ[ToString[Lookup[#, "from", ""]], sfrom, IgnoreCase -> True] &]];
    iSVMDIdentityEnsureLoaded[];  (* \:8b58\:5225\:5b50\:3092\:4e0a\:66f8\:304d\:3057\:306a\:3044\:3088\:3046\:5148\:306b load *)
    (* \:53d6\:308a\:8fbc\:307f\:5bfe\:8c61\:6708\:306e\:65e2\:5b58\:30b7\:30e3\:30fc\:30c9\:3092\:5148\:306b\:30ed\:30fc\:30c9\:3059\:308b\:3002
       \:672a\:30ed\:30fc\:30c9\:306e\:307e\:307e put -> save \:3059\:308b\:3068 iSVMDWriteShard \:306f in-memory \:306e
       $iSVMDShardMembers (=\:65b0\:7740\:306e\:307f) \:3067\:305d\:306e\:6708\:306e\:30b7\:30e3\:30fc\:30c9\:30d5\:30a1\:30a4\:30eb\:5168\:4f53\:3092\:518d\:751f\:6210\:3057\:3001
       \:65e2\:5b58\:30e1\:30fc\:30eb\:306e\:8981\:7d04 (Derived) \:3054\:3068\:4e0a\:66f8\:304d\:6d88\:5931\:3055\:305b\:3066\:3057\:307e\:3046\:3002\:5148\:8aad\:307f\:3057\:3066\:304a\:3051\:3070
       \:65e2\:5b58\:30e1\:30fc\:30eb\:304c store/members \:306b\:4e57\:308a\:3001\:30b7\:30e3\:30fc\:30c9\:66f8\:304d\:623b\:3057\:3067\:4fdd\:5168\:3055\:308c\:308b\:3002
       (\:5b58\:5728\:3057\:306a\:3044\:6708/unknown \:306f\:30d5\:30a1\:30a4\:30eb\:304c\:7121\:3044\:306e\:3067 no-op\:3002) *)
    Module[{shardKeys},
      shardKeys = DeleteDuplicates[iSVMDShardKeyForMsg[mbox, #] & /@ msgs];
      Scan[
        Function[sk,
          If[! TrueQ[Lookup[$iSVMDLoadedShards, sk, False]],
            Quiet@Check[SourceVaultMailLoadShard[sk], 0]]],
        shardKeys]];
    overwrite = TrueQ[OptionValue["Overwrite"]];
    existsQ = ! MissingQ[SourceVaultMailSnapshotGet[
       iSVMDRecordId[mbox, ToString[Lookup[#, "id", "unknown"]]]]] &;
    newMsgs = Select[msgs, ! existsQ[#] &];
    (* Overwrite->True \:306a\:3089\:65e2\:5b58(\:540c\:4e00 RecordId)\:3082\:518d\:4fdd\:5b58\:3057\:3066\:4fee\:5fa9/\:66f4\:65b0\:3059\:308b *)
    (* 2026-11-17 "OverwriteFilter": with Overwrite, only the fetched messages the filter accepts replace their stored
       snapshots -- a repair of some mails of a month (one sender whose bodies were decoded wrongly) without writing the
       whole month again and losing its summaries. All (the default) = every fetched message, as before. The filter gets
       the fetched record (keys "id", "date", "subject", "from", "to", "cc", "body", ...). *)
    ofilter = OptionValue["OverwriteFilter"];
    toStore = Which[
      ! overwrite, newMsgs,
      ofilter === All || ofilter === Automatic, msgs,
      True, Select[msgs, ! existsQ[#] || TrueQ[Quiet @ Check[ofilter[#], False]] &]];
    overwritten = If[overwrite, Length[toStore] - Length[newMsgs], 0];
    infer = OptionValue["Inferencer"] /. Automatic -> SourceVaultMailInferDerived;
    Do[
      Module[{snap = SourceVaultMailSnapshotFromMaildb[m, mbox], spec, res},
        If[TrueQ[OptionValue["Process"]],
          spec = iSVSnapMailspec[snap];
          If[spec["_bodyStatus"] === "Ok",
            res = infer[KeyDrop[spec, {"_bodyStatus", "_enrichedBy"}]];
            If[AssociationQ[res] && Lookup[res, "Status", "Ok"] =!= "Error",
              snap = iSVMDStampEnrichment[iSVApplyDerived[snap, res], spec];
              processed++]]];
        SourceVaultMailSnapshotPut[snap, "Persist" -> False]; stored++],
      {m, toStore}];
    If[TrueQ[OptionValue["Persist"]], SourceVaultMailStoreSave["All" -> False]; iSVMDIdentitySaveSafe[]];
    result = <|"Status" -> "Ok", "MBox" -> mbox, "Fetched" -> Length[msgs],
      "New" -> Length[newMsgs], "Stored" -> stored,
      "Overwritten" -> overwritten,
      "Duplicates" -> Length[msgs] - Length[toStore],
      "Processed" -> processed,
      "ProcessMode" -> If[TrueQ[OptionValue["Process"]], "Inline", "Deferred"],
      (* how the bodies were decoded: "<declared charset>><the one that was used>" -> number of mails (names only) *)
      "BodyDecoding" -> KeySort[Counts[(ToString[Lookup[#, "bodycharset", "?"]] &) /@ msgs]],
      (* the same for the mails that were written (with "OverwriteFilter": the mails that were repaired) *)
      "BodyDecodingStored" -> KeySort[Counts[(ToString[Lookup[#, "bodycharset", "?"]] &) /@ toStore]]|>;
    (* \:53d6\:308a\:8fbc\:307f\:5b8c\:4e86\:5f8c\:30d5\:30c3\:30af (mining \:306e\:8457\:8005\:62bd\:51fa\:306a\:3069)\:3002\:5931\:6557\:3057\:3066\:3082 fetch \:306f\:6210\:529f\:6271\:3044\:3002
       \:7d50\:679c\:3092\:89b3\:6e2c\:3067\:304d\:308b\:3088\:3046 PostFetchHooks \:306b\:5404\:30d5\:30c3\:30af\:306e\:623b\:308a\:5024\:3092\:8f09\:305b\:308b (\:30d5\:30c3\:30af\:306f\:57fa\:5e95 result \:3092\:53d7\:3051\:53d6\:308b)\:3002 *)
    Append[result, "PostFetchHooks" -> iSVMDRunPostFetchHooks[mbox, result]]];

End[];
EndPackage[];


(* ::Package:: *)
(**)


(* ============================================================
   SourceVault_mailui.wl -- mail FE \:64cd\:4f5c (\:672c\:6587/\:6dfb\:4ed8/\:8fd4\:4fe1) -- \:65e7 maildb \:8e0f\:8972

   This file is encoded in UTF-8.
   Load order: ... -> SourceVault_maildb.wl -> SourceVault_messagerelease.wl
               -> SourceVault_mailui.wl

   \:30ed\:30b8\:30c3\:30af (\:672c\:6587\:5fa9\:53f7 / \:6dfb\:4ed8\:30d1\:30b9\:89e3\:6c7a / \:8fd4\:4fe1\:30c9\:30e9\:30d5\:30c8\:751f\:6210) \:306f headless \:3067\:30c6\:30b9\:30c8\:53ef\:80fd\:3002
   FE \:30e9\:30c3\:30d1 (ShowBody / OpenReplyNotebook / OpenAttachment) \:306f front end \:304c\:8981\:308b\:3002
   \:6dfb\:4ed8\:306f\:65e7 maildb \:306e <legacyRoot>/<mbox>/<yyyymm>_attachment/<name> \:306b\:5728\:308b\:3002
   ============================================================ *)

BeginPackage["SourceVault`", {"NBAccess`"}];

SourceVaultMailGetBody::usage = "SourceVaultMailGetBody[recordId] \:306f snapshot \:306e\:6697\:53f7\:5316\:672c\:6587\:3092\:5fa9\:53f7\:3057\:3066\:6587\:5b57\:5217\:3067\:8fd4\:3059\:3002";
SourceVaultMailShowBody::usage = "SourceVaultMailShowBody[recordId] \:306f\:672c\:6587\:3092\:65b0\:898f\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3067\:8868\:793a\:3059\:308b (front end)\:3002\:672c\:6587\:30d1\:30cd\:30eb\:306b\:306f \:8fd4\:4fe1/\:5168\:54e1\:306b\:8fd4\:4fe1/\:7ffb\:8a33\:3057\:3066\:8fd4\:4fe1/\:7ffb\:8a33\:8868\:793a \:306b\:52a0\:3048\:3066\:3001\:30a2\:30b8\:30a7\:30f3\:30c0\:64cd\:4f5c (\:30b9\:30ec\:30c3\:30c9\:5168\:4f53\:3092\:8868\:793a / \:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3092\:4f5c\:6210\:3057\:3066\:7d99\:627f / \:78ba\:8a8d\:306e\:307f\:30fb\:5bfe\:5fdc\:6e08\:307f) \:3082\:5e38\:6642\:4ed8\:304f\:306e\:3067\:3001SourceVaultMailView \:7b49\:304b\:3089\:958b\:3044\:305f\:30e1\:30fc\:30eb\:3067\:3082\:8981\:5bfe\:5fdc\:30e1\:30fc\:30eb\:3068\:540c\:3058\:64cd\:4f5c\:304c\:3067\:304d\:308b (\:7d99\:627f/\:5bfe\:5fdc\:6e08\:307f\:306f SourceVault_mailagenda.wl \:30ed\:30fc\:30c9\:6642\:306e\:307f)\:3002";
SourceVaultMailAttachmentDir::usage = "SourceVaultMailAttachmentDir[mbox, yyyymm] \:306f\:65e7 maildb \:6dfb\:4ed8\:30c7\:30a3\:30ec\:30af\:30c8\:30ea\:306e\:30d1\:30b9\:3092\:8fd4\:3059\:3002";
SourceVaultMailAttachments::usage = "SourceVaultMailAttachments[recordId] \:306f\:6dfb\:4ed8 {Name, Path, Exists} \:306e\:30ea\:30b9\:30c8\:3092\:8fd4\:3059\:3002";
SourceVaultMailOpenAttachment::usage = "SourceVaultMailOpenAttachment[recordId, name] \:306f\:6dfb\:4ed8\:30d5\:30a1\:30a4\:30eb\:3092\:958b\:304f (front end / SystemOpen)\:3002";
SourceVaultMailComposeReply::usage = "SourceVaultMailComposeReply[recordId, opts] \:306f\:8fd4\:4fe1\:30c9\:30e9\:30d5\:30c8 <|To,Cc,Subject,InReplyToToken,Quoted,Body|> \:3092\:751f\:6210\:3059\:308b\:3002\"ReplyAll\"->True \:3067 Cc \:542b\:3080\:3002";
SourceVaultMailOpenReplyNotebook::usage = "SourceVaultMailOpenReplyNotebook[recordId, opts] \:306f\:8fd4\:4fe1\:7528\:30a6\:30a4\:30f3\:30c9\:30a6 (To/Cc/\:4ef6\:540d/\:672c\:6587\:7de8\:96c6\:30fb\:30d5\:30a1\:30a4\:30eb\:6dfb\:4ed8\:30fb\:78ba\:8a8d\:4ed8\:304d\:9001\:4fe1) \:3092\:958b\:304f (front end)\:3002opts: \"ReplyAll\"->True \:3067\:5168\:54e1\:306b\:8fd4\:4fe1\:3001\"Translate\"->True \:3067\:65e5\:672c\:8a9e\:3067\:66f8\:3044\:3066\:5143\:30e1\:30fc\:30eb\:306e\:8a00\:8a9e\:306b\:7ffb\:8a33\:3057\:3066\:9001\:308b (\:65e7 maildb replyMailTr \:8e0f\:8972)\:3002";
SourceVaultMailView::usage = "SourceVaultMailView[query_String:\"\", opts] \:306f\:691c\:7d22\:7d50\:679c\:3092\:3001\:884c\:3054\:3068\:306b \:672c\:6587\:8868\:793a(\:2709)/\:6dfb\:4ed8\:30dd\:30c3\:30d7\:30a2\:30c3\:30d7(\|01f4ce)/\:8fd4\:4fe1(\:21a9) \:306e\:30af\:30ea\:30c3\:30af\:64cd\:4f5c\:3092\:5099\:3048\:305f\:8868 (Dataset) \:3067\:8fd4\:3059\:3002\:65e7 maildb showMails \:8e0f\:8972\:3002ExcludeAgenda->True \:3067\:30a2\:30b8\:30a7\:30f3\:30c0(\:8981\:5bfe\:5fdc\:30e1\:30fc\:30eb)\:63b2\:8f09\:5206\:3092\:9664\:3044\:305f\:300c\:305d\:308c\:4ee5\:5916\:306e\:30e1\:30fc\:30eb\:300d\:3060\:3051\:3092\:8868\:793a\:3067\:304d\:308b\:3002Resolved->False \:3067\:5bfe\:5fdc\:6e08\:307f(\:5bfe\:5fdc\:6e08\:307f\:30de\:30fc\:30af\:30fb\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:7d99\:627f\:30fb\:8fd4\:4fe1\:6e08\:307f)\:3092\:9664\:304d\:3001True \:3067\:5bfe\:5fdc\:6e08\:307f\:3060\:3051\:3092\:8868\:793a\:3059\:308b(\:65e2\:5b9a All)\:3002\:52a0\:3048\:3066 \"Latest\"->period \:3067 SourceVaultMailEnsureLoaded \:3068\:540c\:3058\:671f\:9593\:8a9e\:5f59 (\"YYYYMM\" | {from,to} | \"Latest\" | \:6574\:6570n(\:76f4\:8fd1n\:30f6\:6708) | All) \:3092\:6307\:5b9a\:3067\:304d\:3001\:8a72\:5f53\:30b7\:30e3\:30fc\:30c9\:3092\:81ea\:52d5\:30ed\:30fc\:30c9\:3057\:305f\:4e0a\:3067\:8868\:793a\:3092\:305d\:306e\:671f\:9593\:306b\:9650\:5b9a\:3059\:308b (\"MBox\" \:672a\:6307\:5b9a\:306a\:3089\:5168 mbox)\:3002";
SourceVaultMailSearchIndexView::usage = "SourceVaultMailSearchIndexView[query:\"\"|{kw1,kw2,...}, opts] \:306f SourceVaultMailSearchIndex (sidecar \:7d22\:5f15\:691c\:7d22\:3001\:30b7\:30e3\:30fc\:30c9\:975e\:30ed\:30fc\:30c9) \:306e View \:7248\:3002\:9023\:60f3\:30ea\:30b9\:30c8\:3092 Dataset+UI \:5316\:3057\:3001\:884c\:3054\:3068\:306b \:672c\:6587(\:2709: \:5fc5\:8981\:30b7\:30e3\:30fc\:30c9\:3092\:9045\:5ef6\:30ed\:30fc\:30c9\:3057\:3066\:8868\:793a)/\:30b9\:30ec\:30c3\:30c9(\:2630: \:30a2\:30a6\:30c8\:30e9\:30a4\:30f3\:7a93) \:30dc\:30bf\:30f3\:3092\:5099\:3048\:308b\:3002\:8868\:793a\:4ef6\:6570\:306f $SourceVaultMailViewMaxRows \:3067\:5236\:9650\:3002SourceVaultMailEnsureLoaded \:4e0d\:8981 (\:7d22\:5f15 sidecar \:5fc5\:9808: \:7121\:3051\:308c\:3070 SourceVaultMailRebuildMetadataIndex[] \:3067\:69cb\:7bc9)\:3002opts \:306f SourceVaultMailSearchIndex \:3068\:540c\:3058\:3002ExcludeAgenda->True \:3067\:30a2\:30b8\:30a7\:30f3\:30c0(\:8981\:5bfe\:5fdc\:30e1\:30fc\:30eb)\:63b2\:8f09\:5206\:3092\:9664\:3044\:305f\:300c\:305d\:308c\:4ee5\:5916\:306e\:30e1\:30fc\:30eb\:300d\:3060\:3051\:3092\:8868\:793a\:3067\:304d\:308b\:3002Resolved->False/True \:3067\:5bfe\:5fdc\:6e08\:307f\:3092\:9664\:304f/\:5bfe\:5fdc\:6e08\:307f\:3060\:3051\:306b\:3067\:304d\:308b(\:65e2\:5b9a All)\:3002query は文字列リスト可 (いずれかに部分一致する OR 検索)。SourceVaultMailSearchIndexView[rows] の行リスト直渡し形もあり、SourceVaultMailSearchIndex の戻り値 (自前 Select で絞った部分集合でも可) を同じ UI で表示できる。メール一覧の最終出力は素の Dataset/Grid を手組みせず必ずこの View を使う。";
SourceVaultMailThreadNotebook::usage = "SourceVaultMailThreadNotebook[recordIdOrRow, opts] \:306f\:30b9\:30ec\:30c3\:30c9\:5168\:4f53 (\:540c\:4e00\:6b63\:898f\:5316\:4ef6\:540d\:30fb\:540c\:4e00 MBox) \:3092 1 \:3064\:306e\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:7a93\:306b\:30a2\:30a6\:30c8\:30e9\:30a4\:30f3\:8868\:793a\:3059\:308b (front end)\:3002\:5404\:30e1\:30fc\:30eb = Section \:30bb\:30eb (\:65e5\:4ed8+\:5dee\:51fa\:4eba) + \:672c\:6587 Text \:30bb\:30eb\:306e\:30bb\:30eb\:30b0\:30eb\:30fc\:30d7=\:6298\:308a\:305f\:305f\:307f/\:30a2\:30a6\:30c8\:30e9\:30a4\:30f3\:64cd\:4f5c\:53ef\:3002\:7d22\:5f15 sidecar \:3067\:30e1\:30f3\:30d0\:30fc\:3092\:7279\:5b9a\:3057\:3001\:5fc5\:8981\:30b7\:30e3\:30fc\:30c9\:3060\:3051\:9045\:5ef6\:30ed\:30fc\:30c9\:3057\:3066\:672c\:6587\:5fa9\:53f7\:3002\:30bb\:30eb\:306f\:6700\:5927 PrivacyLevel \:3067\:6a5f\:5bc6\:30de\:30fc\:30af\:3002opts: \"MaxMails\"(50)\:3002\:623b\:308a\:5024 <|Status, Mails, PrivacyLevel, LoadedShards|>\:3002";
SourceVaultMailRowActions::usage = "SourceVaultMailRowActions[snapshot] \:306f1\:884c\:5206\:306e\:30a2\:30af\:30b7\:30e7\:30f3 (Body/Attachments/Reply \:30dc\:30bf\:30f3) \:3092\:8fd4\:3059\:3002";
SourceVaultMailSend::usage = "SourceVaultMailSend[spec] \:306f\:30e1\:30fc\:30eb\:3092\:9001\:4fe1\:3059\:308b\:3002spec=<|\"To\",\"Cc\",\"Bcc\",\"Subject\",\"Body\",\"Attachments\"->{\:30d1\:30b9...}|>\:3002Bcc \:3092\:7701\:7565\:3059\:308b\:3068 $SourceVaultMailSendBccSelf \:304c True \:306e\:3068\:304d\:30aa\:30fc\:30ca\:30fc\:306e\:4e3b\:30a2\:30c9\:30ec\:30b9\:5b9b\:306b\:81ea\:5206\:306e\:63a7\:3048\:3092\:9001\:308b\:3002$SourceVaultMailSignature \:304c\:975e\:7a7a\:306a\:3089\:672c\:6587\:672b\:5c3e\:306b\:7f72\:540d\:3092\:4ed8\:52a0\:3059\:308b\:3002\:8fd4\:308a\:5024 <|\"Status\"->\"Sent\"|...|> / \:5931\:6557\:6642 <|\"Status\"->\"Error\",\"Reason\"->...|>\:3002Mathematica \:306e SendMail \:8a2d\:5b9a (Preferences > Internet Connectivity > Mail Settings) \:304c\:5fc5\:8981\:3002";
SourceVaultMailTranslateBody::usage = "SourceVaultMailTranslateBody[recordId] \:306f\:30e1\:30fc\:30eb\:672c\:6587\:3092 $Language (\:8868\:793a\:8a00\:8a9e) \:306b\:7ffb\:8a33\:3057\:3066\:8fd4\:3059 (LLM, headless \:30c6\:30b9\:30c8\:53ef)\:3002\:8fd4\:308a\:5024 <|\"Status\"->\"Ok\",\"Text\"->\:8a33\:6587,\"Translated\"->True,\"Lang\"->...|>\:3002";
$SourceVaultMailSignature::usage = "$SourceVaultMailSignature \:306f\:9001\:4fe1\:30e1\:30fc\:30eb\:672c\:6587\:306e\:672b\:5c3e\:306b\:4ed8\:52a0\:3059\:308b\:7f72\:540d\:6587\:5b57\:5217\:3002\:65e2\:5b9a \"\" (\:4ed8\:52a0\:3057\:306a\:3044)\:3002";
$SourceVaultMailSendBccSelf::usage = "$SourceVaultMailSendBccSelf \:304c True (\:65e2\:5b9a) \:306e\:3068\:304d\:3001SourceVaultMailSend \:306f Bcc \:7701\:7565\:6642\:306b\:30aa\:30fc\:30ca\:30fc\:306e\:4e3b\:30e1\:30fc\:30eb\:30a2\:30c9\:30ec\:30b9\:3092 Bcc \:306b\:5165\:308c\:3001\:81ea\:5206\:306b\:63a7\:3048\:3092\:9001\:308b\:3002";
SourceVaultAddressBookView::usage = "SourceVaultAddressBookView[] \:306f\:9023\:7d61\:5148\:3092\:6574\:5f62\:8868 (Dataset) \:3067\:8868\:793a\:3059\:308b\:3002Uid/\:8868\:793a\:540d/\:304b\:306a/\:30e1\:30fc\:30eb/\:5206\:985e/\:4fe1\:983c/MaxPL/AccessTags\:3002";
SourceVaultIdentityLinkUI::usage = "SourceVaultIdentityLinkUI[opts] \:306f\:8b58\:5225\:5b50\:3092\:5b9f\:4f53\:306b\:7d10\:4ed8\:3051\:308b\:7de8\:96c6\:8868(front end)\:3002\:5404\:884c\:3067 \:65b0\:898f(\:30d8\:30c3\:30c0\:7d99\:627f\:3067\:5b9f\:4f53\:4f5c\:6210)/\:30de\:30fc\:30b8(\:65e2\:5b58\:5b9f\:4f53\:306b\:30a2\:30c9\:30ec\:30b9\:8ffd\:52a0)\:3002opts: \"ShowLinked\"(\:65e2\:5b9aFalse=\:672a\:30ea\:30f3\:30af\:306e\:307f), \"Limit\"(\:65e2\:5b9a200)\:3002";
SourceVaultEntityView::usage = "SourceVaultEntityView[] \:306f\:5b9f\:4f53(\:4eba/\:7d44\:7e54/Bot/ML)\:306e\:4e00\:89a7\:8868(Dataset)\:3002\:5404\:884c\:306b\:7de8\:96c6\:30dc\:30bf\:30f3\:3002Uid/\:7a2e\:5225/\:8868\:793a\:540d/\:304b\:306a/\:8b58\:5225\:5b50\:6570/\:30b0\:30eb\:30fc\:30d7/\:91cd\:307f/\:4fe1\:983c\:3002";
SourceVaultEntityEditUI::usage = "SourceVaultEntityEditUI[entityIdOrUid] \:306f\:5b9f\:4f531\:4ef6\:306e\:7de8\:96c6\:30d5\:30a9\:30fc\:30e0(front end)\:3002\:8868\:793a\:540d/\:7a2e\:5225/\:6f22\:5b57/\:30ed\:30fc\:30de\:5b57/\:304b\:306a/\:5206\:985e/\:30b0\:30eb\:30fc\:30d7/\:91cd\:307f/\:6240\:5c5e/\:4fe1\:983c \:3092\:7de8\:96c6\:3057\:4fdd\:5b58\:3002";
$SourceVaultLegacyMailRoot::usage = "\:65e7 maildb \:306e\:30e1\:30fc\:30eb\:30eb\:30fc\:30c8 (\:6dfb\:4ed8\:30c7\:30a3\:30ec\:30af\:30c8\:30ea\:306e\:89aa)\:3002\:65e2\:5b9a\:306f PrivateVault \:3068\:540c\:968e\:5c64\:306e udb/mails\:3002";
$SourceVaultMailNotebookStyle::usage = "\:672c\:6587\:8868\:793a\:30fb\:8fd4\:4fe1\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306e StyleDefinitions\:3002\:65e2\:5b9a \"SourceVault default.nb\"\:3002";
$SourceVaultMailViewColumnWidths::usage = "$SourceVaultMailViewColumnWidths \:306f \:30e1\:30fc\:30eb\:4e00\:89a7 View (SourceVaultMailView / SourceVaultMailSearchIndexView) \:306e\:5217\:5e45\:3092 \:5217 ID -> \:5e45 \:306e\:9023\:60f3\:3067\:6307\:5b9a\:3059\:308b (\:6587\:5b57\:5e45\:5358\:4f4d\:3001px \:3067\:306f\:306a\:3044)\:3002ID = Act(\:2709)/Thread(\:30b9\:30ec)/Att(\:6dfb\:4ed8)/Reply(\:8fd4\:4fe1)/Opens(\:958b\:5c01)/Replied(\:8fd4\:4fe1\:6e08)/Resolved(\:5bfe\:5fdc)/Date/Pri/Sec/Cat/Deadline/Subject/From/Summary\:3002Automatic \:307e\:305f\:306f\:672a\:767b\:9332\:306e\:5217\:306f\:81ea\:52d5\:5e45\:3002Dataset \:306e ItemSize \:306f {\:884c, \:5217} \:306e\:9806 (Grid \:3068\:306f\:9006) \:3067\:3001\:9006\:9806\:306b\:3059\:308b\:3068\:5217\:5e45\:304c\:52b9\:304b\:305a\:8868\:304c\:6a2a\:306b\:81a8\:5f35\:3057\:3066\:53f3\:5074\:306e\:5217\:304c\:898b\:3048\:306a\:304f\:306a\:308b\:3002\:5024\:3092\:5909\:3048\:308b\:3068\:5373\:53cd\:6620 (\:8981\:518d\:8a55\:4fa1)\:3002";
$SourceVaultMailViewMaxRows::usage = "$SourceVaultMailViewMaxRows \:306f\:30e1\:30fc\:30eb\:4e00\:89a7 Dataset (SourceVaultMailView \:7b49) \:304c\:4e00\:5ea6\:306b\:63cf\:753b\:3059\:308b\:6700\:5927\:884c\:6570\:3002Windows \:7248 FrontEnd \:306f\:9805\:76ee\:6570\:306e\:591a\:3044 Dataset \:306e\:63cf\:753b\:304c\:91cd\:3044\:305f\:3081\:65e2\:5b9a 25 (Pane \:30b9\:30af\:30ed\:30fc\:30eb + Dataset \:30da\:30fc\:30b8\:30f3\:30b0\:524d\:63d0)\:3002All \:3067\:7121\:5236\:9650\:3002\:6574\:6570\:3092\:8a2d\:5b9a\:3059\:308b\:3068\:5373\:53cd\:6620\:3002";
SourceVaultMarkConfidentialViewCells::usage = "SourceVaultMarkConfidentialViewCells[nb] \:306f notebook \:5185\:306e\:300c\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:751f\:30c7\:30fc\:30bf\:3092\:8868\:793a\:3059\:308b\:51fa\:529b\:30bb\:30eb\:300d(\:30e1\:30fc\:30eb View=SourceVaultMailView/MailDataset/MailSearchSummary\:3001Todo \:751f\:30c6\:30ad\:30b9\:30c8=SourceVaultFindTodos) \:3092\:3001\:542b\:307e\:308c\:308b\:9805\:76ee\:306e\:6700\:5927\:30d7\:30e9\:30a4\:30d0\:30b7\:30fc\:3067\:6a5f\:5bc6\:30de\:30fc\:30af\:3059\:308b\:3002\:30e1\:30fc\:30eb\:306f Derived.PrivacyLevel\:3001Todo \:306f\:30bd\:30fc\:30b9\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306e Publishable (\:5168 Public \:306a\:3089 0.0=\:30de\:30fc\:30af\:305b\:305a\:30011 \:3064\:3067\:3082\:975e Public \:306a\:3089 1.0)\:3002\:30af\:30e9\:30a6\:30c9 LLM (\:95be\:50240.5) \:3078\:306f\:30b9\:30ad\:30fc\:30de\:306e\:307f\:3001\:30ed\:30fc\:30ab\:30eb LLM (\:95be\:50241.0) \:3078\:306f\:5168\:6587\:3002\:30b5\:30de\:30ea\:30fc/\:4e88\:5b9a\:8868 (SourceVaultUpcomingSchedule \:7b49) \:306f\:30af\:30e9\:30a6\:30c9\:5b89\:5168\:306a\:306e\:3067\:5bfe\:8c61\:5916\:3002\:691c\:51fa\:5bfe\:8c61\:306f\:5171\:6709\:30ec\:30b8\:30b9\:30c8\:30ea\:3067\:62e1\:5f35\:3055\:308c\:308b (SourceVault_eagle.wl \:30ed\:30fc\:30c9\:6642\:306f Eagle View/Dataset/Search/GeoView \:3082\:5bfe\:8c61)\:3002nb \:7701\:7565\:6642\:306f EvaluationNotebook[]\:3002\:8fd4\:308a\:5024: {<|\"Cell\"->idx,\"PrivacyLevel\"->pl|>...}\:3002";
SourceVaultMailMarkViewCells::usage = "SourceVaultMailMarkViewCells[nb] \:306f SourceVaultMarkConfidentialViewCells \:306e\:5225\:540d (\:5f8c\:65b9\:4e92\:63db)\:3002\:30e1\:30fc\:30eb\:30fbTodo \:306a\:3069\:751f\:30c7\:30fc\:30bf\:51fa\:529b\:30bb\:30eb\:3092\:6a5f\:5bc6\:30de\:30fc\:30af\:3059\:308b\:3002";
SourceVaultMailEnableAutoConfidential::usage = "SourceVaultMailEnableAutoConfidential[] \:306f NBAccess`NBMakeContextPacket \:306b\:30d5\:30c3\:30af\:3092\:88c5\:7740\:3057\:3001ClaudeEval/ClaudeQuery \:306e\:6587\:8108\:69cb\:7bc9\:76f4\:524d\:306b SourceVaultMarkConfidentialViewCells \:3067\:751f\:30c7\:30fc\:30bf\:51fa\:529b\:30bb\:30eb (\:30e1\:30fc\:30eb View / Todo \:751f\:30c6\:30ad\:30b9\:30c8) \:3092\:81ea\:52d5\:6a5f\:5bc6\:30de\:30fc\:30af\:3059\:308b\:3002\:51aa\:7b49\:3002SourceVaultMailDisableAutoConfidential[] \:3067\:89e3\:9664\:3002";
SourceVaultMailDisableAutoConfidential::usage = "SourceVaultMailDisableAutoConfidential[] \:306f SourceVaultMailEnableAutoConfidential[] \:3067\:88c5\:7740\:3057\:305f\:30d5\:30c3\:30af\:3092\:89e3\:9664\:3057\:3001NBMakeContextPacket \:3092\:5143\:306b\:623b\:3059\:3002";

Begin["`Private`"];

If[! ValueQ[$SourceVaultMailNotebookStyle],
  $SourceVaultMailNotebookStyle = "SourceVault default.nb"];

(* Windows \:7248 FrontEnd \:306f\:9805\:76ee\:6570\:306e\:591a\:3044 Dataset \:306e\:63cf\:753b\:304c\:91cd\:3044\:3002\:30e1\:30fc\:30eb\:4e00\:89a7\:306e
   \:4e00\:5ea6\:306b\:63cf\:753b\:3059\:308b\:884c\:6570\:3092\:65e2\:5b9a 25 \:306b\:6291\:3048\:3001Pane \:30b9\:30af\:30ed\:30fc\:30eb + Dataset \:30da\:30fc\:30b8\:30f3\:30b0
   \:524d\:63d0\:306b\:3059\:308b\:3002All \:3067\:7121\:5236\:9650\:3002 *)
If[! ValueQ[$SourceVaultMailViewMaxRows],
  $SourceVaultMailViewMaxRows = 25];

(* \:5217\:5e45 (\:6587\:5b57\:5e45\:5358\:4f4d\:3001px \:3067\:306f\:306a\:3044)\:3002
   \:5217\:5e45\:3092\:6c7a\:3081\:308b\:306e\:306f Dataset \:306e ItemSize \:3060\:3051\:3067\:3001**{\:884c, \:5217} \:306e\:9806** (Dataset \:306e
   \:968e\:5c64\:9806\:3068\:540c\:3058\:3067 Grid \:306e {\:5217, \:884c} \:3068\:306f\:9006)\:3002\:65e7 showMails \:306e
   ItemSize -> {2, \:5217\:5e45\:30ea\:30b9\:30c8} \:304c\:6b63\:3057\:304f\:52b9\:3044\:3066\:3044\:305f\:306e\:304c\:6839\:62e0\:3002
   \:9006\:306b\:3057\:305f {\:5217\:5e45\:30ea\:30b9\:30c8, Automatic} \:3060\:3068\:5217\:5e45\:304c Automatic \:6271\:3044\:306b\:306a\:308a\:3001
   Dataset \:304c\:5217\:3092 Pane \:5e45\:3044\:3063\:3071\:3044\:306b\:5f15\:304d\:4f38\:3070\:3057\:3066\:53f3\:5074\:306e\:5217 (\:4ef6\:540d/\:5dee\:51fa\:4eba/
   \:8981\:7d04) \:304c\:306f\:307f\:51fa\:3059\:3002\:30bb\:30eb\:3092 Pane \:3067\:5305\:3080\:65b9\:6cd5\:306f\:4e2d\:8eab\:3092\:30af\:30ea\:30c3\:30d7\:3059\:308b\:3060\:3051\:3067
   \:5217\:306f\:7e2e\:307e\:306a\:3044\:305f\:3081\:7121\:52b9 (\:5b9f\:6a5f\:78ba\:8a8d\:6e08\:307f)\:3002 *)
If[! AssociationQ[$SourceVaultMailViewColumnWidths],
  $SourceVaultMailViewColumnWidths = <|
    (* Act 列には 本文/添付/返信 の 3 つが入るので 8 では窮屈。
       なお「添付有りの行が "..." になる」のは幅ではなくセル式の大きさが原因
       (iSVUIAttachCell のコメント参照)。幅を広げても直らない *)
    "Act" -> 10, "Opens" -> 3, "Replied" -> 3, "Resolved" -> 3, "Date" -> 13, "Pri" -> 4,
    "Sec" -> 4, "Cat" -> 5, "Deadline" -> 12, "Subject" -> 26, "From" -> 14,
    "Summary" -> 40, "Work" -> 4|>];

iSVUILegacyRoot[] :=
  If[StringQ[$SourceVaultLegacyMailRoot], $SourceVaultLegacyMailRoot,
     FileNameJoin[{DirectoryName[
        Quiet@Check[SourceVault`$SourceVaultRoots["PrivateVault"], $TemporaryDirectory]], "mails"}]];

iSVUISnap[recordId_String] := SourceVault`SourceVaultMailSnapshotGet[recordId];
iSVUISnap[snap_Association] := snap;

iSVUIYearMonth[snap_] :=
  Module[{d = Quiet@Check[snap["MailMetadataPublic", "Date"], Missing[]]},
    If[StringQ[d] && StringLength[d] >= 7, StringTake[d, 4] <> StringTake[d, {6, 7}], Missing["NoDate"]]];

SourceVaultMailGetBody[record_] :=
  Module[{snap = iSVUISnap[record], r},
    If[! AssociationQ[snap], Return[<|"Status" -> "Error", "Reason" -> "NotFound"|>]];
    r = SourceVault`SourceVaultMailSnapshotDecryptBody[snap];
    r];

SourceVaultMailAttachmentDir[mbox_String, yyyymm_String] :=
  FileNameJoin[{iSVUILegacyRoot[], mbox, yyyymm <> "_attachment"}];

SourceVaultMailAttachments[record_] :=
  Module[{snap = iSVUISnap[record], mbox, ym, names, dir},
    If[! AssociationQ[snap], Return[{}]];
    mbox = Quiet@Check[snap["MailSource", "MBox"], Missing[]];
    ym = iSVUIYearMonth[snap];
    names = Lookup[snap["MailMetadataPublic"], "Attachments", Missing["NotInSnapshot"]];
    If[! ListQ[names],
      Return[{<|"Status" -> "AttachmentNamesNotInSnapshot",
         "Hint" -> "\:518d import \:3059\:308b\:3068\:6dfb\:4ed8\:30d5\:30a1\:30a4\:30eb\:540d\:304c snapshot \:306b\:5165\:308b (SourceVaultImportMaildbFile)\:3002",
         "Count" -> Lookup[snap["MailMetadataPublic"], "AttachmentCount", 0]|>}]];
    If[! StringQ[mbox] || ! StringQ[ym], Return[{}]];
    dir = SourceVaultMailAttachmentDir[mbox, ym];
    (With[{p = FileNameJoin[{dir, #}]},
       <|"Name" -> #, "Path" -> p, "Exists" -> FileExistsQ[p]|>] &) /@ names];

SourceVaultMailOpenAttachment[record_, name_String] :=
  Module[{atts = SourceVaultMailAttachments[record], hit},
    hit = SelectFirst[atts, Lookup[#, "Name", ""] === name &, Missing[]];
    If[! AssociationQ[hit] || ! TrueQ[hit["Exists"]],
      Return[<|"Status" -> "Error", "Reason" -> "AttachmentNotFound", "Name" -> name|>]];
    Quiet@Check[SystemOpen[hit["Path"]], Null];
    <|"Status" -> "Opened", "Path" -> hit["Path"]|>];

(* ---- \:8fd4\:4fe1\:30c9\:30e9\:30d5\:30c8 (\:30ed\:30b8\:30c3\:30af) ---- *)
iSVUIFromEmail[snap_] :=
  Module[{f = Lookup[snap["MailMetadataPublic"], "From", ""], em},
    em = If[StringQ[f], SourceVault`SourceVaultMailParseEmails[f], {}];
    If[em === {}, Missing["NoFrom"], First[em]]];

iSVUIReplyAddresses[snap_] :=
  Module[{to, cc},
    to = SourceVault`SourceVaultMailParseEmails[ToString@Lookup[snap["MailMetadataPublic"], "To", ""]];
    cc = SourceVault`SourceVaultMailParseEmails[ToString@Lookup[snap["MailMetadataPublic"], "Cc", ""]];
    {to, cc}];

(* \:672c\:6587 readable \:5316\:30d8\:30eb\:30d1 (iSVUINormalizeNewlines/iSVUILooksLikeHTML/iSVUIHtmlToText/
   iSVUIReadableBody) \:306f\:30b3\:30a2 (\:7b2c1\:30d6\:30ed\:30c3\:30af\:3001ingest \:3082\:4f7f\:3046) \:306b\:5b9a\:7fa9\:6e08\:307f\:3002 *)
iSVUIQuote[from_, date_, body_] :=
  With[{b = iSVUIReadableBody[body]},
    StringJoin[
      If[StringQ[date], date <> " ", ""], If[StringQ[from], from, ""], " wrote:\n",
      (* \:5168\:884c (\:7a7a\:884c\:542b\:3080) \:306b "> " \:3092\:4ed8\:3051\:308b\:3002StringSplit \:306f\:7a7a\:884c\:3092\:843d\:3068\:3057\:6bb5\:843d\:304c\:6f70\:308c\:308b\:305f\:3081
         \:6539\:884c\:3092 "\n> " \:7f6e\:63db\:306b\:3059\:308b (\:6a19\:6e96\:7684\:306a\:30e1\:30fc\:30eb\:5f15\:7528)\:3002 *)
      "> " <> StringReplace[b, "\n" -> "\n> "]]];

Options[SourceVaultMailComposeReply] = {"ReplyAll" -> False, "Body" -> ""};
SourceVaultMailComposeReply[record_, OptionsPattern[]] :=
  Module[{snap = iSVUISnap[record], subject, fromEmail, bodyR, body, to, cc, selfEmail},
    If[! AssociationQ[snap], Return[<|"Status" -> "Error", "Reason" -> "NotFound"|>]];
    subject = ToString@Lookup[snap["MailMetadataPublic"], "Subject", ""];
    If[! StringQ[subject], subject = ""];
    fromEmail = iSVUIFromEmail[snap];
    bodyR = SourceVaultMailGetBody[snap];
    body = If[Lookup[bodyR, "Status", ""] === "Ok", bodyR["Body"],
       (* \:5fa9\:53f7\:5931\:6557\:3092\:9ed9\:3063\:3066\:7a7a\:306b\:305b\:305a\:3001\:7406\:7531\:3092\:660e\:793a\:3059\:308b (\:9375 backend \:306e\:53d6\:308a\:9055\:3048\:691c\:77e5) *)
       "[\:672c\:6587\:3092\:5fa9\:53f7\:3067\:304d\:307e\:305b\:3093\:3067\:3057\:305f: " <>
         ToString@Lookup[bodyR, "Reason", Lookup[bodyR, "Status", "Unknown"]] <>
         " \[LongDash] NBAccess`$NBCredentialBackend = \"SystemCredential\" \:3092\:78ba\:8a8d\:3057\:3066\:304f\:3060\:3055\:3044]"];
    {to, cc} = iSVUIReplyAddresses[snap];
    (* \:81ea\:5206(\:30aa\:30fc\:30ca\:30fc)\:5b9b\:306f cc \:304b\:3089\:9664\:5916 (ReplyAll \:7528)\:3002\:30aa\:30fc\:30ca\:30fc\:306e\:30e1\:30fc\:30eb\:306f\:8b58\:5225\:5b50\:5c64 #1 \:304b\:3089\:3002 *)
    With[{ownerEmails = iSVMDOwnerEmails[]},
      cc = DeleteCases[Join[to, cc], _?(MemberQ[ownerEmails, ToLowerCase[#]] &)]];
    <|"Status" -> "Draft",
      "To" -> If[StringQ[fromEmail], fromEmail, Missing["NoRecipient"]],
      "Cc" -> If[TrueQ[OptionValue["ReplyAll"]], DeleteDuplicates@DeleteCases[cc, fromEmail], {}],
      "Subject" -> If[StringStartsQ[subject, "Re:", IgnoreCase -> True], subject, "Re: " <> subject],
      "InReplyToToken" -> Lookup[snap["MailSource"], "MessageIDToken", Missing[]],
      "Quoted" -> iSVUIQuote[fromEmail, Lookup[snap["MailMetadataPublic"], "Date", Missing[]], body],
      "Body" -> OptionValue["Body"],
      "RecordId" -> Lookup[snap, "RecordId", Missing[]]|>];

(* ============================================================ *)
(* \:7ffb\:8a33 / \:9001\:4fe1 / \:8fd4\:4fe1\:30d1\:30cd\:30eb -- \:65e7 maildb replyMail/replyMailTr/sendReply \:8e0f\:8972
   \:30ed\:30b8\:30c3\:30af (\:7ffb\:8a33\:30fb\:9001\:4fe1) \:306f headless \:30c6\:30b9\:30c8\:53ef\:80fd\:3002\:30d1\:30cd\:30eb\:306f front end \:304c\:8981\:308b\:3002 *)
(* ============================================================ *)

If[! ValueQ[$SourceVaultMailSignature], $SourceVaultMailSignature = ""];
If[! ValueQ[$SourceVaultMailSendBccSelf], $SourceVaultMailSendBccSelf = True];

(* LLM \:547c\:3073\:51fa\:3057: \:672c\:6587\:306f\:6a5f\:5bc6\:305f\:308a\:3046\:308b\:306e\:3067 privacyLevel=1.0 (private/local \:512a\:5148)\:3002
   iCallSummaryLLM / iSVLooksLikeLLMError \:306f\:540c\:4e00 SourceVault`Private` \:6587\:8108\:306e
   \:672c\:4f53\:5b9a\:7fa9\:3092\:518d\:5229\:7528\:3059\:308b (\:90e8\:5206\:30ed\:30fc\:30c9\:3067\:672a\:5b9a\:7fa9\:3067\:3082 AssociationQ \:30ac\:30fc\:30c9\:3067\:5b89\:5168\:306b $Failed)\:3002 *)
iSVUILLM[prompt_String] :=
  Module[{r = Quiet@Check[iCallSummaryLLM[prompt, Automatic, 1.0], $Failed]},
    If[AssociationQ[r] && Lookup[r, "Status", ""] === "OK" &&
        StringQ[Lookup[r, "Response", Null]] &&
        ! TrueQ@Quiet@Check[iSVLooksLikeLLMError[r["Response"]], False] &&
        StringTrim[r["Response"]] =!= "",
      StringTrim[r["Response"]], $Failed]];

(* \:8868\:793a\:8a00\:8a9e (\:8fd4\:4fe1\:7ffb\:8a33\:30fb\:672c\:6587\:7ffb\:8a33\:306e\:65e2\:5b9a\:30bf\:30fc\:30b2\:30c3\:30c8\:8aad\:307f\:624b\:8a00\:8a9e) *)
iSVUIReadingLang[] := If[$Language === "Japanese", "\:65e5\:672c\:8a9e", ToString[$Language]];

(* \:5916\:56fd\:8a9e\:30e1\:30fc\:30eb\:672c\:6587\:3092\:8aad\:307f\:624b\:8a00\:8a9e\:3078\:7ffb\:8a33 (\:8aad\:3080\:305f\:3081)\:3002HTML/\:6539\:884c\:306f readable \:5316\:3057\:3066\:304b\:3089\:3002 *)
iSVUITranslateBodyToReading[body_String] :=
  Module[{lang = iSVUIReadingLang[], readable = iSVUIReadableBody[body]},
    If[StringTrim[readable] === "", Return[""]];
    iSVUILLM[
      "\:6b21\:306e\:30e1\:30fc\:30eb\:672c\:6587\:3092" <> lang <> "\:306b\:7ffb\:8a33\:305b\:3088\:3002\:7ffb\:8a33\:7d50\:679c\:306e\:307f\:3092\:51fa\:529b\:3057\:3001" <>
      "\:8aac\:660e\:30fb\:898b\:51fa\:3057\:30fb\:6ce8\:8a18\:306f\:4e00\:5207\:4ed8\:3051\:306a\:3044\:3002\:4eba\:540d\:30fb\:56e3\:4f53\:540d\:30fb\:56fa\:6709\:540d\:8a5e\:306f\:539f\:6587\:306e\:8868\:8a18\:306e\:307e\:307e\:6b8b\:3059\:3002\n\n" <> readable]];

(* \:516c\:958b: \:672c\:6587\:7ffb\:8a33 (headless) *)
SourceVaultMailTranslateBody[record_] :=
  Module[{r = SourceVaultMailGetBody[record], tr, lang = iSVUIReadingLang[]},
    If[Lookup[r, "Status", ""] =!= "Ok",
      Return[<|"Status" -> "Error",
        "Reason" -> Lookup[r, "Reason", Lookup[r, "Status", "Unknown"]]|>]];
    tr = iSVUITranslateBodyToReading[r["Body"]];
    If[StringQ[tr],
      <|"Status" -> "Ok", "Text" -> tr, "Translated" -> True, "Lang" -> lang|>,
      <|"Status" -> "Error", "Reason" -> "TranslateFailed", "Lang" -> lang|>]];

(* \:5143\:30e1\:30fc\:30eb\:306e\:8a00\:8a9e\:30fb\:30d5\:30a9\:30fc\:30de\:30eb\:5ea6\:3092\:5224\:5b9a (\:8fd4\:4fe1\:7ffb\:8a33\:306e\:305f\:3081) *)
iSVUIDetectLangFormality[body_String] :=
  Module[{snippet = StringTake[body, UpTo[2000]], lang, form},
    lang = iSVUILLM[
      "\:6b21\:306e\:30e1\:30fc\:30eb\:672c\:6587\:306e\:8a00\:8a9e\:3092\:82f1\:8a9e\:3067\:4e00\:8a9e\:3067\:7b54\:3048\:3088 (English, Chinese, Korean, French \:306a\:3069)\:3002" <>
      "\:65e5\:672c\:8a9e\:306a\:3089 Japanese\:3002\n\n" <> snippet];
    form = iSVUILLM[
      "\:6b21\:306e\:30e1\:30fc\:30eb\:306e\:30d5\:30a9\:30fc\:30de\:30eb\:5ea6\:3092\:4e00\:8a9e\:3067\:7b54\:3048\:3088\:3002formal / semi-formal / informal \:306e\:3044\:305a\:308c\:304b\:306e\:307f\:3002\n\n" <> snippet];
    {If[StringQ[lang], lang, "English"], If[StringQ[form], form, "semi-formal"]}];

iSVUIReplyDetect[record_] :=
  Module[{r = SourceVaultMailGetBody[record]},
    If[Lookup[r, "Status", ""] === "Ok",
      iSVUIDetectLangFormality[r["Body"]], {"English", "semi-formal"}]];

(* \:8fd4\:4fe1\:6587 (\:65e5\:672c\:8a9e) \:306e\:656c\:4f53/\:5e38\:4f53\:3092\:7c21\:6613\:5224\:5b9a (\:6b63\:898f\:8868\:73fe\:306e\:4e8c\:91cd\:30a8\:30b9\:30b1\:30fc\:30d7\:3092\:907f\:3051 literal \:3067) *)
iSVUIDetectReplyStyle[replyText_String] :=
  If[StringContainsQ[replyText,
      {"\:307e\:3059\:3002", "\:307e\:3059\:3001", "\:307e\:3059 ", "\:307e\:3059\n", "\:3067\:3059\:3002", "\:3067\:3059\:3001", "\:3067\:3059 ", "\:3067\:3059\n",
       "\:304f\:3060\:3055\:3044", "\:3044\:305f\:3057\:307e\:3059", "\:3054\:3056\:3044\:307e\:3059", "\:3067\:3057\:3087\:3046\:304b", "\:9858\:3044\:307e\:3059"}],
    "keigo", "casual"];

(* \:65e5\:672c\:8a9e\:8fd4\:4fe1\:3092\:5143\:30e1\:30fc\:30eb\:306e\:8a00\:8a9e\:3078\:7ffb\:8a33 (\:65e7 maildb sendReplyTr \:8e0f\:8972) *)
iSVUITranslateReply[replyText_String, targetLang_String, origFormality_String] :=
  Module[{style = iSVUIDetectReplyStyle[replyText], instr},
    instr = "\:76f8\:624b\:306e\:5143\:30e1\:30fc\:30eb\:306e\:30d5\:30a9\:30fc\:30de\:30eb\:5ea6\:306f " <> origFormality <> " \:3067\:3042\:308b\:3002" <>
      If[style === "keigo",
        "\:8fd4\:4fe1\:8005\:306f\:4e01\:5be7\:306a\:6587\:4f53\:3067\:66f8\:3044\:3066\:3044\:308b\:306e\:3067\:3001\:5143\:30e1\:30fc\:30eb\:3088\:308a\:5c11\:3057\:30d5\:30a9\:30fc\:30de\:30eb\:306b\:7ffb\:8a33\:305b\:3088\:3002",
        "\:8fd4\:4fe1\:8005\:306f\:30ab\:30b8\:30e5\:30a2\:30eb\:306a\:6587\:4f53\:3067\:66f8\:3044\:3066\:3044\:308b\:306e\:3067\:3001\:5143\:30e1\:30fc\:30eb\:3088\:308a\:5c11\:3057\:30a4\:30f3\:30d5\:30a9\:30fc\:30de\:30eb\:306b\:7ffb\:8a33\:305b\:3088\:3002"];
    iSVUILLM[
      "\:6b21\:306e\:65e5\:672c\:8a9e\:306e\:30e1\:30fc\:30eb\:8fd4\:4fe1\:3092" <> targetLang <> "\:306b\:7ffb\:8a33\:305b\:3088\:3002\n" <> instr <> "\n" <>
      "\:4eba\:540d\:30fb\:30a4\:30cb\:30b7\:30e3\:30eb\:30fb\:56e3\:4f53\:540d\:306f\:7ffb\:8a33\:305b\:305a\:539f\:6587\:306e\:30a2\:30eb\:30d5\:30a1\:30d9\:30c3\:30c8\:8868\:8a18\:306e\:307e\:307e\:6b8b\:3059\:3002\n" <>
      "\:3067\:304d\:308b\:3060\:3051\:7c21\:6f54\:306a\:6587\:7ae0\:3068\:3057\:3066\:7ffb\:8a33\:3057\:3001\:7ffb\:8a33\:7d50\:679c\:306e\:307f\:3092\:51fa\:529b\:305b\:3088\:3002\n\n" <> replyText]];

(* ---- \:9001\:4fe1 (SendMail) ---- *)
iSVUIOwnerPrimaryEmail[] :=
  With[{e = iSVMDOwnerPrimaryEmail[]}, If[StringQ[e] && e =!= "", e, Missing[]]];

(* ---- メールに載せる文字 ----
   ↓ や全角空白など普通の文字はそのまま送る。送ってはいけない文字だけ、実体を
   入れずエスケープ表記のまま見える形で残す。対象は、タブと改行以外の制御文字、
   双方向の上書き (表示の偽装に使える)、単独サロゲートと非文字 (UTF-8 にできない)、
   私用領域 (\[Rule] など WL 固有の記号。受信側で豆腐になる)。 *)
iSVUIMailUnsafeCodeQ[c_Integer] :=
  (c < 32 && c =!= 9 && c =!= 10) ||
  127 <= c <= 159 ||
  16^^202A <= c <= 16^^202E || 16^^2066 <= c <= 16^^2069 ||
  16^^D800 <= c <= 16^^F8FF ||
  16^^FDD0 <= c <= 16^^FDEF ||
  BitAnd[c, 16^^FFFE] === 16^^FFFE ||
  c >= 16^^F0000;

iSVUIMailSafeText[s_String] :=
  Module[{t, bad},
    t = StringReplace[iSVUINormalizeNewlines[s],
      {"\[LineSeparator]" -> "\n", "\[ParagraphSeparator]" -> "\n"}];
    bad = Select[DeleteDuplicates@ToCharacterCode[t], iSVUIMailUnsafeCodeQ];
    If[bad === {}, t,
      StringReplace[t, Map[
        FromCharacterCode[#] -> StringTake[
          ToString[FromCharacterCode[#], InputForm, CharacterEncoding -> "PrintableASCII"],
          {2, -2}] &, bad]]]];
iSVUIMailSafeText[_] := "";

(* 前後の空行だけ落とす。StringTrim は全角空白も削るので、1 行目の字下げが消える。 *)
iSVUITrimBlankLines[s_String] :=
  With[{lines = StringSplit[s, "\n", All]},
    With[{pos = Flatten@Position[StringTrim /@ lines, Except[""], {1}, Heads -> False]},
      If[pos === {}, "", StringRiffle[lines[[First[pos] ;; Last[pos]]], "\n"]]]];

SourceVaultMailSend[spec_Association] :=
  Module[{to, cc, bcc, subject, body, atts, mailSpec, result, sig, self, rawAtts, pgate},
    to = StringTrim@ToString@Lookup[spec, "To", ""];
    If[to === "", Return[<|"Status" -> "Error", "Reason" -> "NoRecipient"|>]];
    cc = StringTrim@ToString@Lookup[spec, "Cc", ""];
    (* 件名は 1 行に (改行が残るとヘッダが崩れる) *)
    subject = StringReplace[iSVUIMailSafeText[ToString@Lookup[spec, "Subject", ""]],
      RegularExpression["[\\n\\t]+"] -> " "];
    body = ToString@Lookup[spec, "Body", ""];
    sig = If[StringQ[$SourceVaultMailSignature] && StringTrim[$SourceVaultMailSignature] =!= "",
      "\n\n" <> $SourceVaultMailSignature, ""];
    body = body <> sig;
    (* \:6539\:884c\:3092 LF \:306b\:7d71\:4e00\:3002\r \:304c\:6b8b\:308b\:3068 SMTP \:306e \n->\r\n \:6b63\:898f\:5316\:3067 \r\r\n \:306b\:306a\:308a
       \:53d7\:4fe1\:5074\:3067\:4e8c\:91cd\:6539\:884c\:306b\:306a\:308b (\:65e7 maildb \:3068\:540c\:3058\:5bfe\:7b56)\:3002 *)
    body = iSVUIMailSafeText[body];
    rawAtts = Lookup[spec, "Attachments", {}];
    rawAtts = If[ListQ[rawAtts], rawAtts, {rawAtts}];
    atts = Select[rawAtts, StringQ[#] && FileExistsQ[#] &];
    (* \:6307\:5b9a\:3055\:308c\:305f\:304c\:5b58\:5728\:3057\:306a\:3044\:6dfb\:4ed8\:306f\:9001\:4fe1\:524d\:306b\:5f3e\:304f (\:9ed9\:3063\:3066\:6b20\:843d\:3055\:305b\:306a\:3044) *)
    With[{missing = Select[rawAtts, StringQ[#] && ! FileExistsQ[#] &]},
      If[missing =!= {},
        Return[<|"Status" -> "Error", "Reason" -> "AttachmentNotFound",
          "Missing" -> missing|>]]];
    (* 03 v0.4 §9.2 (2026-11-10 Inc4): 公開の関所。本文 (署名の前) と添付に隔離中・派生物の Unknown の版があれば送らない。
       宛先は鍵付き digest で Publish Activity に残る。SourceVault_integrity.wl 未ロードなら素通り *)
    (* 2026-11-11 (review 20261111 F03 / F04): the decision is SourceVaultIntegrityPublishBlockedQ, so a missing gate, an exception or a
       Failure also stops the mail while $SourceVaultIntegrityPublishFailClosed is True (only an explicit Deny stopped it before).
       The result of SendMail is recorded against the gate's intent with SourceVaultIntegrityPublishOutcome below. *)
    pgate = If[Length[DownValues[SourceVault`SourceVaultIntegrityPublishGate]] > 0,
      Quiet @ Catch[SourceVault`SourceVaultIntegrityPublishGate[
        Join[{<|"Text" -> ToString @ Lookup[spec, "Body", ""]|>}, <|"Path" -> #|> & /@ atts], "mail:" <> to, "Channel" -> "Mail"]],
      Missing["IntegrityAbsent"]];
    If[If[Length[DownValues[SourceVault`SourceVaultIntegrityPublishBlockedQ]] > 0,
        TrueQ[SourceVault`SourceVaultIntegrityPublishBlockedQ[pgate]], TrueQ[SourceVault`$SourceVaultIntegrityPublishFailClosed]],
      Return[<|"Status" -> "Error", "Reason" -> "IntegrityPublishBlocked",
        "Gate" -> If[AssociationQ[pgate], KeyTake[pgate, {"Decision", "Reasons", "Items"}],
          <|"Decision" -> "Unavailable", "Detail" -> ToString[pgate, InputForm]|>]|>]];
    bcc = Lookup[spec, "Bcc", Automatic];
    self = iSVUIOwnerPrimaryEmail[];
    bcc = If[bcc === Automatic,
      If[TrueQ[$SourceVaultMailSendBccSelf] && StringQ[self], self, ""],
      StringTrim@ToString[bcc]];
    mailSpec = <|"To" -> to, "Subject" -> subject, "Body" -> body|>;
    If[cc =!= "", mailSpec["Cc"] = cc];
    If[StringQ[bcc] && bcc =!= "", mailSpec["Bcc"] = bcc];
    If[atts =!= {}, mailSpec["Attachments"] = atts];
    result = Quiet@Check[SendMail[mailSpec], $Failed];
    (* record the actual outcome of the send against the gate's intent (2026-11-11, F04): a failed send is not a publication *)
    If[AssociationQ[pgate] && StringQ[Lookup[pgate, "ActivityId", None]] &&
        Length[DownValues[SourceVault`SourceVaultIntegrityPublishOutcome]] > 0,
      Quiet @ Catch[SourceVault`SourceVaultIntegrityPublishOutcome[pgate["ActivityId"],
        If[FailureQ[result] || result === $Failed, "Failed", "Succeeded"], "Channel" -> "Mail"]]];
    If[FailureQ[result] || result === $Failed,
      <|"Status" -> "Error", "Reason" -> "SendMailFailed",
        "Detail" -> ToString[result], "To" -> to, "Subject" -> subject|>,
      <|"Status" -> "Sent", "To" -> to, "Cc" -> cc, "Bcc" -> bcc,
        "Subject" -> subject, "Attachments" -> atts|>]];

(* \:9001\:4fe1\:524d\:306e\:78ba\:8a8d\:30c0\:30a4\:30a2\:30ed\:30b0 (\:5916\:5411\:304d\:306e\:4e0d\:53ef\:9006\:64cd\:4f5c\:306a\:306e\:3067\:660e\:793a\:78ba\:8a8d\:3059\:308b) *)
iSVUISendConfirm[spec_Association] :=
  Module[{to = ToString@Lookup[spec, "To", ""], subj = ToString@Lookup[spec, "Subject", ""],
      cc = StringTrim@ToString@Lookup[spec, "Cc", ""],
      natt = Length@Select[Lookup[spec, "Attachments", {}], StringQ]},
    (* \:7a93\:306f autotrigger \:306e\:5171\:901a\:306e\:7a93 iSVChoiceWindow (\:6587\:66f8 16 \:306e 11.32.14 \:7bc0)\:3002
       ChoiceDialog \:3067\:306f\:5b9b\:5148\:304c\:9577\:3044\:3068\:7a93\:304c\:4e2d\:8eab\:3088\:308a\:4f4e\:304f\:3001\:4ef6\:540d\:3068\:30dc\:30bf\:30f3\:304c\:96a0\:308c\:305f *)
    iSVChoiceWindow[
      Column[{
        Style["\:3053\:306e\:30e1\:30fc\:30eb\:3092\:9001\:4fe1\:3057\:307e\:3059\:304b\:ff1f", "Subsection"],
        Row[{Style["To: ", Bold], to}],
        If[cc =!= "", Row[{Style["Cc: ", Bold], cc}], Nothing],
        Row[{Style["\:4ef6\:540d: ", Bold], subj}],
        Row[{Style["\:6dfb\:4ed8: ", Bold], ToString[natt] <> " \:4ef6"}]}],
      {"\:9001\:4fe1\:3059\:308b" -> True, "\:30ad\:30e3\:30f3\:30bb\:30eb" -> False}, WindowTitle -> "\:9001\:4fe1\:78ba\:8a8d"]];

(* ---- \:6dfb\:4ed8\:30c1\:30c3\:30d7 (\:524a\:9664\:30dc\:30bf\:30f3\:4ed8\:304d) ---- *)
iSVUIAttachChips[attachments_, removeFn_] :=
  If[attachments === {}, Style["(\:6dfb\:4ed8\:306a\:3057)", Gray],
    Row[Riffle[
      (With[{ff = #},
         Framed[Row[{
           Tooltip[Style[FileNameTake[ff], "Text"], ff], Spacer[3],
           Button[Style["\[Times]", Red, Bold], removeFn[ff],
             Appearance -> "Frameless"]}],
           RoundingRadius -> 4, FrameStyle -> GrayLevel[0.75],
           Background -> GrayLevel[0.96]]] & /@ attachments),
      Spacer[5]]]];

(* ---- \:8fd4\:4fe1\:7528\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306e\:30bb\:30eb\:8aad\:307f\:66f8\:304d ----
   \:8fd4\:4fe1\:672c\:6587\:306f\:300c\:666e\:901a\:306e\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:30bb\:30eb\:300d(CellTags \:4ed8\:304d Text \:30bb\:30eb) \:306b\:3059\:308b\:3002
   \:3053\:3046\:3059\:308b\:3068 documentation.wl (DocExpandIdea/DocRefine/DocPolish/DocTranslate/
   ShowDocPalette \:7b49) \:304c\:5bfe\:8c61\:30bb\:30eb\:3068\:3057\:3066\:305d\:306e\:307e\:307e\:4f7f\:3048\:308b\:3002
   \:5236\:5fa1\:30d1\:30cd\:30eb (To/Cc/\:4ef6\:540d/\:6dfb\:4ed8/\:9001\:4fe1) \:3060\:3051 DynamicModule\:3001\:672c\:6587/\:7ffb\:8a33/\:5f15\:7528\:306f\:30bb\:30eb\:3002 *)

(* セル式 -> 平文。
   ExportPacket["PlainText"] は ↓ を \[DownArrow] に、全角空白を 16 進表記に、
   × を * に書き換える。しかも、元から打たれた同じ綴りとの区別がつかない。そこで
   文字列はセル式からそのまま読み、数式など組版ボックスの部分だけ FE に書き出させる。 *)
iSVUICellPlainText[cellExpr_Cell] :=
  Module[{txt = iSVUICellTextOf[cellExpr]},
    If[! StringQ[txt], txt = iSVUICellFEText[cellExpr]];
    If[! StringQ[txt], Return[$Failed]];
    iSVUIMailSafeText[iSVUIPUAToPlain[iSVUINormalizeNewlines[txt]]]];
iSVUICellPlainText[_] := $Failed;

iSVUICellTextOf[s_String] := s;
iSVUICellTextOf[l_List] :=
  With[{parts = iSVUICellTextOf /@ l},
    If[AllTrue[parts, StringQ], StringJoin[parts], $Failed]];
iSVUICellTextOf[TextData[x_]] := iSVUICellTextOf[x];
iSVUICellTextOf[(StyleBox | ButtonBox)[x_, ___]] := iSVUICellTextOf[x];
iSVUICellTextOf[Cell[x : (_String | _TextData), ___]] := iSVUICellTextOf[x];
iSVUICellTextOf[c_Cell] := iSVUICellFEText[c];
iSVUICellTextOf[x_] := iSVUICellFEText[Cell[TextData[{x}], "Text"]];

iSVUICellFEText[cell_] :=
  Module[{t = Quiet@Check[
      First@FrontEndExecute[FrontEnd`ExportPacket[cell, "PlainText"]], $Failed]},
    If[StringQ[t], iSVUIUnescapeFEText[t], $Failed]];

(* FE の書き出しに残るエスケープを実文字へ戻す。正規表現が中身を英数字に限るので、
   ToExpression は文字列リテラルの読み取りにしかならない。読めない名前や
   載せてはいけない文字になるものは、書かれたまま残す。 *)
iSVUIUnescapeFEText[s_String] :=
  StringReplace[s,
    RegularExpression["\\\\(?:\\[[A-Za-z0-9]+\\]|:[0-9a-fA-F]{4}|\\|[0-9a-fA-F]{6}|\\.[0-9a-fA-F]{2})"] :>
      iSVUIEscapeToChar["$0"]];

iSVUIEscapeToChar[esc_String] :=
  Module[{c = Quiet@Check[ToExpression["\"" <> esc <> "\""], $Failed]},
    If[StringQ[c] && StringLength[c] === 1 &&
        ! iSVUIMailUnsafeCodeQ[First@ToCharacterCode[c]],
      c, esc]];

(* 私用領域の WL 記号は FE の読み替えを使う (\[Rule] -> "->")。読み替えがなければ
   次の iSVUIMailSafeText がエスケープ表記にする。 *)
iSVUIPUAToPlain[s_String] :=
  With[{pua = Select[DeleteDuplicates@ToCharacterCode[s], 16^^E000 <= # <= 16^^F8FF &]},
    If[pua === {}, s,
      StringReplace[s, Map[
        Function[c, With[{ch = FromCharacterCode[c]},
          ch -> With[{t = iSVUICellFEText[Cell[ch, "Text"]]}, If[StringQ[t], t, ch]]]],
        pua]]]];

(* CellTags \:3067\:30bb\:30eb\:3092\:63a2\:3057\:5e73\:6587\:3092\:8fd4\:3059\:3002\:7121\:3051\:308c\:3070 Missing["NoCell"]\:3002 *)
iSVUIReadTaggedCell[nb_, tag_String] :=
  Module[{cells = Quiet@Check[Cells[nb, CellTags -> tag], {}]},
    If[! ListQ[cells] || cells === {}, Return[Missing["NoCell"]]];
    iSVUICellPlainText[NotebookRead[First[cells]]]];

(* \:7ffb\:8a33\:7d50\:679c\:3092\:672c\:6587\:30bb\:30eb\:76f4\:5f8c\:306e\:300c\:666e\:901a\:306e\:7de8\:96c6\:53ef\:80fd\:30bb\:30eb\:300d(svReplyTranslated) \:3068\:3057\:3066\:66f8\:304f\:3002
   \:518d\:30d7\:30ec\:30d3\:30e5\:30fc\:3067\:306f\:65e7\:30bb\:30eb\:3092\:6d88\:3057\:3066\:304b\:3089\:66f8\:304f (\:91cd\:8907\:9632\:6b62)\:3002\:66f8\:8fbc\:5f8c\:306b\:5143\:30e1\:30fc\:30eb PL \:3092\:518d\:4ed8\:4e0e\:3002
   \:8fd4\:308a\:5024: \:7ffb\:8a33\:30bb\:30eb\:3002 *)
iSVUIWriteTranslatedCell[nb_, text_String, pl_ : 1.0] :=
  Module[{bodyCells, tc},
    Quiet@Scan[NotebookDelete, Cells[nb, CellTags -> "svReplyTranslated"]];
    bodyCells = Quiet@Check[Cells[nb, CellTags -> "svReplyBody"], {}];
    If[! ListQ[bodyCells] || bodyCells === {}, Return[$Failed]];
    SelectionMove[First[bodyCells], After, Cell];
    NotebookWrite[nb,
      Cell[text, "Text", CellTags -> {"svReplyTranslated"},
        CellFrameMargins -> 6]];
    tc = First[Cells[nb, CellTags -> "svReplyTranslated"], $Failed];
    (* \:65b0\:898f\:7ffb\:8a33\:30bb\:30eb\:306b\:3082\:5143\:30e1\:30fc\:30eb\:306e PrivacyLevel \:3092\:4ed8\:4e0e (\:5168\:30bb\:30eb\:518d\:30de\:30fc\:30af\:3067\:51aa\:7b49) *)
    iSVUIMarkCellsConfidential[nb, pl];
    tc];

(* ---- \:6a5f\:5bc6\:4fdd\:6301: \:30e1\:30fc\:30eb\:30a6\:30a4\:30f3\:30c9\:30a6\:306e\:5168\:30bb\:30eb\:3092\:5143\:30e1\:30fc\:30eb\:306e PrivacyLevel \:3067\:30de\:30fc\:30af ----
   \:8868\:793a\:30fb\:8fd4\:4fe1\:30a6\:30a4\:30f3\:30c9\:30a6\:306e\:672c\:6587/\:5f15\:7528/\:7ffb\:8a33\:306a\:3069\:306e\:30bb\:30eb\:304c\:5143\:30e1\:30fc\:30eb\:306e PL \:3092\:4fdd\:6301\:3057\:3001\:305d\:306e
   \:30a6\:30a4\:30f3\:30c9\:30a6\:304b\:3089\:306e LLM \:547c\:3073\:51fa\:3057 (documentation.wl / ClaudeEval \:7b49) \:306e\:6587\:8108\:69cb\:7bc9\:6642\:306b
   NBMakeContextPacket \:304c\:9ad8 PL \:30bb\:30eb\:3092\:30af\:30e9\:30a6\:30c9\:3078\:9001\:3089\:306a\:3044 (\:30af\:30e9\:30a6\:30c9\:95be\:5024 0.5 / \:30ed\:30fc\:30ab\:30eb 1.0)\:3002
   PL < 0.5 (\:516c\:958b\:30e1\:30fc\:30eb) \:306f\:30de\:30fc\:30af\:3057\:306a\:3044 (\:30af\:30e9\:30a6\:30c9\:53ef)\:3002\:30de\:30fc\:30af\:306f NBAccess \:516c\:958b API \:7d4c\:7531\:3002 *)
iSVUIMailWindowPL[snap_] :=
  With[{p = Quiet@Check[iSVMailProbePL[snap], 1.0]}, If[NumericQ[p], N[p], 1.0]];

iSVUIMarkCellsConfidential[nb_, pl_] :=
  If[Head[nb] === NotebookObject && NumericQ[pl] && pl >= 0.5,
    Module[{n},
      Quiet@Check[NBAccess`NBInvalidateCellsCache[nb], Null];
      n = Quiet@Check[NBAccess`NBCellCount[nb], 0];
      If[IntegerQ[n] && n > 0,
        Do[Quiet@Check[NBAccess`NBMarkCellConfidential[nb, i, N[pl]], Null], {i, n}]]],
    Null];

(* ---- \:8fd4\:4fe1\:5236\:5fa1\:30d1\:30cd\:30eb (DynamicModule) ----
   \:672c\:6587\:30bb\:30eb (svReplyBody)\:30fb\:7ffb\:8a33\:30bb\:30eb (svReplyTranslated)\:30fb\:5f15\:7528\:30bb\:30eb (svReplyQuote) \:306f
   \:3053\:306e\:30d1\:30cd\:30eb\:3068\:540c\:3058\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306b\:3042\:308b\:3002\:30dc\:30bf\:30f3\:306f EvaluationNotebook[] \:3067\:305d\:308c\:3089\:3092\:8aad\:3080\:3002 *)
iSVUIReplyControl[draft_Association, translateMode_, pl_ : 1.0] :=
  DynamicModule[{
      to = ToString@Lookup[draft, "To", ""],
      cc = StringRiffle[Cases[Lookup[draft, "Cc", {}], _String], ", "],
      subject = ToString@Lookup[draft, "Subject", ""],
      rid = ToString@Lookup[draft, "RecordId", ""],
      origLang = "", origFormality = "",
      attachments = {}, includeQuote = True, busy = False, status = "",
      tr = TrueQ[translateMode]},
    Panel@Column[{
      Style[If[tr, "\:8fd4\:4fe1 (\:65e5\:672c\:8a9e\:3067\:66f8\:3044\:3066\:7ffb\:8a33\:3057\:3066\:9001\:4fe1)", "\:8fd4\:4fe1"], "Subtitle"],
      Grid[{
        {"To:", InputField[Dynamic[to], String, FieldSize -> {45, 1}]},
        {"Cc:", InputField[Dynamic[cc], String, FieldSize -> {45, 1}]},
        {"\:4ef6\:540d:", InputField[Dynamic[subject], String, FieldSize -> {45, 1}]}},
        Alignment -> {{Right, Left}, Center}],
      Row[{
        Button["\:30d5\:30a1\:30a4\:30eb\:6dfb\:4ed8",
          With[{f = SystemDialogInput["FileOpen", WindowTitle -> "\:6dfb\:4ed8\:30d5\:30a1\:30a4\:30eb\:3092\:9078\:629e"]},
            If[StringQ[f], attachments = DeleteDuplicates@Append[attachments, f]]],
          Method -> "Queued"],
        Spacer[8],
        Dynamic[iSVUIAttachChips[attachments,
          Function[ff, attachments = DeleteCases[attachments, ff]]]]}],
      Row[{Checkbox[Dynamic[includeQuote]], Spacer[4], "\:5f15\:7528\:5143\:3092\:542b\:3081\:3066\:9001\:4fe1\:3059\:308b"}],
      If[tr,
        Row[{
          Button["\:7ffb\:8a33\:30d7\:30ec\:30d3\:30e5\:30fc",
            Module[{nb = EvaluationNotebook[], bodyTxt, t},
              busy = True;
              bodyTxt = iSVUIReadTaggedCell[nb, "svReplyBody"];
              If[! StringQ[bodyTxt] || StringTrim[bodyTxt] === "",
                status = Style["\:8fd4\:4fe1\:672c\:6587\:30bb\:30eb\:306b\:65e5\:672c\:8a9e\:3092\:5165\:529b\:3057\:3066\:304f\:3060\:3055\:3044", Red]; busy = False,
                If[origLang === "",
                  With[{lf = iSVUIReplyDetect[rid]},
                    origLang = lf[[1]]; origFormality = lf[[2]]]];
                t = iSVUITranslateReply[StringTrim[bodyTxt], origLang, origFormality];
                iSVUIWriteTranslatedCell[nb, If[StringQ[t], t, "[\:7ffb\:8a33\:306b\:5931\:6557\:3057\:307e\:3057\:305f]"], pl];
                status = Style["\:7ffb\:8a33\:7d50\:679c\:30bb\:30eb\:3092\:78ba\:8a8d\:30fb\:7de8\:96c6\:3057\:3066\:304b\:3089\:9001\:4fe1\:3057\:3066\:304f\:3060\:3055\:3044", Gray];
                busy = False]],
            Method -> "Queued"],
          Spacer[6], Dynamic[If[busy, ProgressIndicator[Appearance -> "Necklace"], ""]],
          Spacer[6], Dynamic[If[origLang === "", "",
            Style["\[RightArrow] " <> origLang <> " (" <> origFormality <> ")", Gray]]]}],
        Nothing],
      Row[{
        Button[Style["\:9001\:4fe1", Bold],
          Module[{nb = EvaluationNotebook[], mainTxt, finalBody, q, spec, ok},
            mainTxt = If[tr,
              iSVUIReadTaggedCell[nb, "svReplyTranslated"],
              iSVUIReadTaggedCell[nb, "svReplyBody"]];
            Which[
              tr && ! StringQ[mainTxt],
                status = Style["\:5148\:306b\:300c\:7ffb\:8a33\:30d7\:30ec\:30d3\:30e5\:30fc\:300d\:3092\:62bc\:3057\:3066\:304f\:3060\:3055\:3044", Red],
              ! StringQ[mainTxt] || StringTrim[mainTxt] === "",
                status = Style["\:672c\:6587\:304c\:7a7a\:3067\:3059", Red],
              True,
                finalBody = iSVUITrimBlankLines[mainTxt];
                If[TrueQ[includeQuote],
                  q = iSVUIReadTaggedCell[nb, "svReplyQuote"];
                  If[StringQ[q] && StringTrim[q] =!= "",
                    finalBody = finalBody <> "\n\n" <> iSVUITrimBlankLines[q]]];
                spec = <|"To" -> to, "Cc" -> cc, "Subject" -> subject,
                   "Body" -> finalBody, "Attachments" -> attachments|>;
                ok = iSVUISendConfirm[spec];
                If[TrueQ[ok],
                  busy = True;
                  With[{res = SourceVaultMailSend[spec]},
                    If[Lookup[res, "Status", ""] === "Sent",
                      (* \:8fd4\:4fe1\:6e08\:3092\:8a18\:9332 (\:5143\:30e1\:30fc\:30eb\:306e RecordId) *)
                      Quiet@Check[iSVMDRecordReplied[rid], Null]];
                    status = If[Lookup[res, "Status", ""] === "Sent",
                      Style["\[Checkmark] \:9001\:4fe1\:3057\:307e\:3057\:305f", Bold, Darker@Green],
                      Style["\:2717 \:9001\:4fe1\:5931\:6557: " <> ToString@Lookup[res, "Reason", ""], Red]]];
                  busy = False]]],
          Method -> "Queued"],
        Spacer[10], Dynamic[status]}]
    }, Spacer[8]]];

(* ---- front end \:30e9\:30c3\:30d1 (GUI \:304c\:8981\:308b) ---- *)
(* \:30e1\:30fc\:30eb\:672c\:6587\:30d8\:30c3\:30c0 (\:5dee\:51fa\:4eba/\:5b9b\:5148/\:65e5\:4ed8) *)
iSVUIBodyHeader[snap_] :=
  Module[{md = Lookup[snap, "MailMetadataPublic", <||>], ff = iSVUIFont[]},
    Style[Column[{
      Row[{Style["From: ", Bold], iSVUIShow@Lookup[md, "From", ""]}],
      Row[{Style["To: ", Bold], iSVUIShow@Lookup[md, "To", ""]}],
      If[StringTrim[ToString@Lookup[md, "Cc", ""]] =!= "",
        Row[{Style["Cc: ", Bold], Lookup[md, "Cc", ""]}], Nothing],
      Row[{Style["Date: ", Bold], iSVUIFormatDateJST@Lookup[md, "Date", Missing[]]}]},
      Spacing -> 0.3], "Text", Gray, FontFamily -> ff]];

(* ── 本文中の URL をクリック可能にする ─────────────────────────────────
   Panel 側 (iSVUILinkifyBody): URL を含まない行は連結して 1 つの文字列のまま
   残し (Pane 内でそのまま折り返す)、URL を含む行だけ Row + Hyperlink に分解
   する。全行を Column の要素にすると Windows FE の描画が重くなるため。
   URL 行は Row なので折り返さないが、メール本文の URL はほぼ独立行。
   Notebook セル側 (iSVUILinkifyCellContent): TextData + ButtonBox = FE 標準の
   ハイパーリンクなので、折り返しは元のまま効く。 *)

$iSVUIURLRegex = RegularExpression[
  "https?://[^\\s<>\"'()\:3001\:3002\:ff08\:ff09\:300c\:300d\:3010\:3011]+"];

iSVUIHasURLQ[s_] := StringQ[s] && StringContainsQ[s, $iSVUIURLRegex];

(* 文末の句読点は URL に含めない ("...html\:3002" / "...html," 対策) *)
iSVUITrimURLTail[u_String] :=
  Module[{s = u, t = ""},
    While[StringLength[s] > 1 &&
        StringMatchQ[StringTake[s, -1], "." | "," | ";" | ":" | "!" | "?" | ">"],
      t = StringTake[s, -1] <> t; s = StringDrop[s, -1]];
    {s, t}];

(* 文字列 -> {文字列 | Hyperlink[...] ...} *)
iSVUILinkifyParts[s_String] :=
  Module[{pos = StringPosition[s, $iSVUIURLRegex], out = {}, last = 1},
    If[pos === {}, Return[{s}]];
    Do[Module[{i = p[[1]], j = p[[2]], ut},
        ut = iSVUITrimURLTail[StringTake[s, {i, j}]];
        If[i > last, AppendTo[out, StringTake[s, {last, i - 1}]]];
        AppendTo[out, Hyperlink[ut[[1]], ut[[1]]]];
        If[ut[[2]] =!= "", AppendTo[out, ut[[2]]]];
        last = j + 1], {p, pos}];
    If[last <= StringLength[s], AppendTo[out, StringTake[s, {last, -1}]]];
    out];

iSVUILinkifyBody[body_] :=
  If[! iSVUIHasURLQ[body], Style[body, "Text"],
    Module[{lines = StringSplit[body, "\n", All], blocks = {}, buf = {}},
      Do[If[iSVUIHasURLQ[ln],
          If[buf =!= {}, AppendTo[blocks, StringRiffle[buf, "\n"]]; buf = {}];
          AppendTo[blocks, Row[iSVUILinkifyParts[ln]]],
          AppendTo[buf, ln]],
        {ln, lines}];
      If[buf =!= {}, AppendTo[blocks, StringRiffle[buf, "\n"]]];
      Style[Column[blocks, Alignment -> Left, Spacings -> 0], "Text"]]];

iSVUIURLButtonBox[u_String] :=
  ButtonBox[u, BaseStyle -> "Hyperlink", ButtonData -> {URL[u], None},
    ButtonNote -> u];

iSVUILinkifyCellContent[body_] :=
  If[! iSVUIHasURLQ[body], body,
    TextData[Replace[iSVUILinkifyParts[body],
      Hyperlink[u_, _] :> iSVUIURLButtonBox[u], {1}]]];

(* ── アジェンダ操作 (SourceVault_mailagenda.wl) ──────────────────────────
   本文ウインドウは「要対応メールの操作窓」も兼ねる。以前は
   SourceVaultMailAgendaOpen が要約+操作ボタンだけの中間窓を出し、そこから
   「本文を表示」でもう 1 枚開く 2 段階だったので、操作ボタンをこちら
   (本文パネル) に集約し、どこから開いた本文でも常に使えるようにする。
   弱結合 (rule-11): mailagenda 未ロードなら maildb 内で完結する
   「スレッド全体を表示」だけが出る。 *)

iSVUIAgendaAvailableQ[] :=
  Length[DownValues[SourceVault`SourceVaultMailAgendaResolve]] > 0 &&
  Length[DownValues[SourceVault`SourceVaultMailAgendaInherit]] > 0;

(* 既に処理済みのメールを開き直したときに現在の状態を出す (sidecar 参照) *)
iSVUIAgendaStateLabel[r_String] :=
  Module[{res},
    If[Length[DownValues[SourceVault`SourceVaultMailAgendaResolutions]] === 0,
      Return[""]];
    res = Quiet@Check[SourceVault`SourceVaultMailAgendaResolutions[], <||>];
    If[! AssociationQ[res], Return[""]];
    Switch[Lookup[Lookup[res, r, <||>], "State", Missing[]],
      "Dismissed", "\:5bfe\:5fdc\:6e08\:307f",
      "NotebookCreated", "\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:4f5c\:6210\:6e08\:307f",
      "TodoCreated", "Todo\:4f5c\:6210\:6e08\:307f",
      _, ""]];

(* st の初期値は With で先に算出してリテラルとして焼き込む: DynamicModule の
   初期化式は FE 側の表示予算内で評価されるので、そこで sidecar 読みをさせない *)
iSVUIAgendaActions[r_String] :=
  If[StringTrim[r] === "", Nothing,
   With[{st0 = iSVUIAgendaStateLabel[r], avail = iSVUIAgendaAvailableQ[],
     reopenQ = Length[DownValues[SourceVault`SourceVaultMailAgendaReopen]] > 0,
     todoQ = Length[DownValues[
       SourceVault`SourceVaultMailAgendaInheritTodo]] > 0},
    DynamicModule[{st = st0},
      Column[{
        Row[Join[
          {Button["\:2630 \:30b9\:30ec\:30c3\:30c9\:5168\:4f53\:3092\:8868\:793a",
             SourceVaultMailThreadNotebook[r], Method -> "Queued"]},
          If[avail,
            {Button["\|01f4d3 \:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3092\:4f5c\:6210\:3057\:3066\:7d99\:627f",
               With[{res = SourceVault`SourceVaultMailAgendaInherit[r]},
                 st = If[Lookup[res, "Status", ""] === "OK",
                   "\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:4f5c\:6210\:6e08\:307f",
                   "\:4f5c\:6210\:5931\:6557: " <> ToString@Lookup[res, "Reason", ""]]],
               Method -> "Queued"]},
            {}],
          (* lightweight sibling: inherit as a standalone TODO (no project
             notebook). Weak: the button appears only when SourceVault_todo
             wired SourceVaultMailAgendaInheritTodo. *)
          If[avail && todoQ,
            {Button["\:2611 Todo\:3092\:4f5c\:6210\:3057\:3066\:7d99\:627f",
               With[{res = SourceVault`SourceVaultMailAgendaInheritTodo[r]},
                 st = If[Lookup[res, "Status", ""] === "OK",
                   "Todo\:4f5c\:6210\:6e08\:307f",
                   "\:4f5c\:6210\:5931\:6557: " <> ToString@Lookup[res, "Reason", ""]]],
               Method -> "Queued"]},
            {}],
          If[avail,
            {Button["\:2713 \:78ba\:8a8d\:306e\:307f\:30fb\:5bfe\:5fdc\:6e08\:307f",
               (SourceVault`SourceVaultMailAgendaResolve[r, "Dismissed"];
                st = "\:5bfe\:5fdc\:6e08\:307f"), Method -> "Queued"]},
            {}]],
          Spacer[6]],
        Dynamic[If[st === "", "",
          Row[{Style["\[Checkmark] " <> st, Darker@Green],
            If[reopenQ,
              Button["\:53d6\:6d88",
                (SourceVault`SourceVaultMailAgendaReopen[r]; st = ""),
                Method -> "Queued", ImageSize -> Automatic], Nothing]},
            Spacer[6]]]]},
        Spacings -> 0.4]]]];

(* \:672c\:6587\:8868\:793a\:30d1\:30cd\:30eb: \:8fd4\:4fe1/\:5168\:54e1\:306b\:8fd4\:4fe1/\:7ffb\:8a33\:3057\:3066\:8fd4\:4fe1/\:7ffb\:8a33\:8868\:793a/\:6dfb\:4ed8 \:30dc\:30bf\:30f3\:4ed8\:304d\:3002
   \:7ffb\:8a33\:8868\:793a\:306f\:672c\:6587\:3092\:30a4\:30f3\:30e9\:30a4\:30f3\:306b $Language \:8a33\:3067\:8ffd\:8a18\:3059\:308b\:3002
   2 \:6bb5\:76ee\:306e\:884c\:306f\:30a2\:30b8\:30a7\:30f3\:30c0\:64cd\:4f5c (\:30b9\:30ec\:30c3\:30c9/\:7d99\:627f/\:5bfe\:5fdc\:6e08\:307f)\:3002 *)
iSVUIBodyPanel[snap_, subj_, body_, htmlQ_ : False] :=
  DynamicModule[{trans = "", busy = False, r = ToString@Lookup[snap, "RecordId", ""]},
    Panel@Column[{
      Style[subj, "Subtitle"],
      iSVUIBodyHeader[snap],
      Row[{
        Button["\:8fd4\:4fe1", SourceVaultMailOpenReplyNotebook[r], Method -> "Queued"],
        Button["\:5168\:54e1\:306b\:8fd4\:4fe1", SourceVaultMailOpenReplyNotebook[r, "ReplyAll" -> True],
          Method -> "Queued"],
        Button["\:7ffb\:8a33\:3057\:3066\:8fd4\:4fe1",
          SourceVaultMailOpenReplyNotebook[r, "ReplyAll" -> True, "Translate" -> True],
          Method -> "Queued"],
        iSVUIAttachMenu[snap],
        Button["\:7ffb\:8a33\:8868\:793a",
          busy = True;
          With[{t = iSVUITranslateBodyToReading[body]},
            trans = If[StringQ[t], t, "[\:7ffb\:8a33\:306b\:5931\:6557\:3057\:307e\:3057\:305f]"]];
          busy = False, Method -> "Queued"],
        Spacer[6], Dynamic[If[busy, ProgressIndicator[Appearance -> "Necklace"], ""]]},
        Spacer[6]],
      iSVUIAgendaActions[r],
      (* classification correction strip (SourceVault_mailfeedback.wl).
         Weak binding: absent module = the window looks exactly as before. *)
      If[Length[DownValues[SourceVault`SourceVaultMailFeedbackPanel]] > 0,
        Quiet@Check[SourceVault`SourceVaultMailFeedbackPanel[r], Nothing], Nothing],
      If[TrueQ[htmlQ],
        Style["(HTML \:30e1\:30fc\:30eb\:3092\:30c6\:30ad\:30b9\:30c8\:306b\:5909\:63db\:3057\:3066\:8868\:793a\:3057\:3066\:3044\:307e\:3059)", "Text", Gray, FontSlant -> Italic],
        Nothing],
      Pane[iSVUILinkifyBody[body], {Full, UpTo[460]}, Scrollbars -> Automatic],
      Dynamic[If[trans === "", "",
        Column[{
          Style["\:3010" <> iSVUIReadingLang[] <> "\:8a33\:3011", "Text", Bold],
          Pane[iSVUILinkifyBody[trans], {Full, UpTo[360]},
            Scrollbars -> Automatic]}]]]
    }, Spacer[8]]];

SourceVaultMailShowBody[record_] :=
  Module[{snap = iSVUISnap[record], r, subj, raw, readable, htmlQ, nb, pl},
    r = SourceVaultMailGetBody[snap];
    If[Lookup[r, "Status", ""] =!= "Ok",
      (* GUI button \:306f\:30ea\:30bf\:30fc\:30f3\:5024\:3092\:6368\:3066\:308b\:306e\:3067\:3001\:5931\:6557\:7406\:7531\:3092\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306b\:51fa\:3059\:3002
         Reason NotFound \:306f\:9375\:3067\:306f\:306a\:304f snapshot \:672a\:30ed\:30fc\:30c9 (\:30b7\:30e3\:30fc\:30c9\:672a\:30ed\:30fc\:30c9 /
         RecordId \:4e0d\:660e) \:306a\:306e\:3067\:3001credential \:30d2\:30f3\:30c8\:3067\:306f\:306a\:304f EnsureLoaded \:3092\:6848\:5185\:3059\:308b\:3002 *)
      Quiet@Check[
        CreateDocument[{
          Cell[iSVL["DecryptFailTitle"], "Subtitle"],
          Cell["Reason: " <> ToString@Lookup[r, "Reason", Lookup[r, "Status", "Unknown"]], "Text"],
          Cell[If[Lookup[r, "Reason", ""] === "NotFound",
            iSVL["BodyNotLoadedHint"], iSVL["DecryptFailHint"]], "Text"]},
          WindowTitle -> iSVL["DecryptFailTitle"],
          StyleDefinitions -> $SourceVaultMailNotebookStyle], $Failed];
      Return[r]];
    subj = ToString@Lookup[snap["MailMetadataPublic"], "Subject", "(no subject)"];
    raw = r["Body"];
    htmlQ = iSVUILooksLikeHTML[iSVUINormalizeNewlines[raw]];
    readable = iSVUIReadableBody[raw];
    pl = iSVUIMailWindowPL[snap];
    nb = Quiet@Check[
      CreateDocument[
        ExpressionCell[iSVUIBodyPanel[snap, subj, readable, htmlQ], "Output",
          CellMargins -> {{15, 15}, {12, 12}}],
        WindowTitle -> subj,
        StyleDefinitions -> $SourceVaultMailNotebookStyle], $Failed];
    (* \:672c\:6587\:30bb\:30eb\:306b\:5143\:30e1\:30fc\:30eb\:306e PrivacyLevel \:3092\:4ed8\:4e0e: \:3053\:306e\:7a93\:304b\:3089\:306e LLM \:547c\:3073\:51fa\:3057\:3067
       \:9ad8 PL \:306a\:3089 \:30af\:30e9\:30a6\:30c9\:3078\:9001\:3089\:308c\:306a\:3044 (NBMakeContextPacket \:95be\:5024 0.5)\:3002 *)
    iSVUIMarkCellsConfidential[nb, pl];
    (* \:958b\:5c01\:56de\:6570\:3092\:8a18\:9332 (\:672c\:6587\:8868\:793a\:306b\:6210\:529f\:3057\:305f\:3068\:304d\:306e\:307f) *)
    Quiet@Check[iSVMDRecordOpen[ToString@Lookup[snap, "RecordId", ""]], Null];
    <|"Status" -> "Shown", "PrivacyLevel" -> pl|>];

Options[SourceVaultMailOpenReplyNotebook] = {"ReplyAll" -> False, "Translate" -> False};
SourceVaultMailOpenReplyNotebook[record_, opts : OptionsPattern[]] :=
  Module[{draft, translate = TrueQ[OptionValue["Translate"]], subj, quoted, instr, nb,
      snap, pl},
    draft = SourceVaultMailComposeReply[record, "ReplyAll" -> TrueQ[OptionValue["ReplyAll"]]];
    If[Lookup[draft, "Status", ""] =!= "Draft", Return[draft]];
    snap = iSVUISnap[record];
    pl = iSVUIMailWindowPL[snap];
    subj = ToString@Lookup[draft, "Subject", "Re:"];
    quoted = ToString@Lookup[draft, "Quoted", ""];
    instr = If[translate,
      "\[DownArrow] \:3053\:306e\:30bb\:30eb\:306b\:65e5\:672c\:8a9e\:3067\:8fd4\:4fe1\:3092\:5165\:529b\:3057\:3001\:4e0a\:306e\:300c\:7ffb\:8a33\:30d7\:30ec\:30d3\:30e5\:30fc\:300d\:3092\:62bc\:3057\:3066\:304f\:3060\:3055\:3044\:3002\:672c\:6587\:306f\:901a\:5e38\:306e\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:30bb\:30eb\:306a\:306e\:3067\:6587\:7ae0\:4f5c\:6210\:30d1\:30ec\:30c3\:30c8 (ShowDocPalette \:7b49) \:304c\:4f7f\:3048\:307e\:3059\:3002",
      "\[DownArrow] \:3053\:306e\:30bb\:30eb\:306b\:8fd4\:4fe1\:672c\:6587\:3092\:5165\:529b\:3057\:3066\:304f\:3060\:3055\:3044\:3002\:672c\:6587\:306f\:901a\:5e38\:306e\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:30bb\:30eb\:306a\:306e\:3067\:6587\:7ae0\:4f5c\:6210\:30d1\:30ec\:30c3\:30c8 (ShowDocPalette \:7b49) \:304c\:4f7f\:3048\:307e\:3059\:3002"];
    (* \:5236\:5fa1\:30d1\:30cd\:30eb (Output) + \:6848\:5185 + \:672c\:6587\:30bb\:30eb + \:5f15\:7528\:30bb\:30eb\:3002\:672c\:6587/\:5f15\:7528/\:7ffb\:8a33\:306f\:666e\:901a\:306e\:7de8\:96c6\:53ef\:80fd\:30bb\:30eb\:3002 *)
    nb = Quiet@Check[
      CreateDocument[{
        ExpressionCell[iSVUIReplyControl[draft, translate, pl], "Output",
          CellMargins -> {{15, 15}, {12, 8}}],
        Cell[instr, "Text", FontColor -> Gray, FontSlant -> Italic],
        Cell["", "Text", CellTags -> {"svReplyBody"}],
        Cell[quoted, "Text", FontColor -> GrayLevel[0.55], CellTags -> {"svReplyQuote"}]},
        WindowTitle -> subj,
        StyleDefinitions -> $SourceVaultMailNotebookStyle], $Failed];
    (* \:5f15\:7528(\:5143\:30e1\:30fc\:30eb)\:30fb\:672c\:6587\:30fb\:7ffb\:8a33\:30bb\:30eb\:306b\:5143\:30e1\:30fc\:30eb\:306e PrivacyLevel \:3092\:4ed8\:4e0e: \:3053\:306e\:7a93\:304b\:3089\:306e
       LLM \:547c\:3073\:51fa\:3057 (documentation.wl / ClaudeEval) \:3067\:9ad8 PL \:306a\:3089 \:30af\:30e9\:30a6\:30c9\:3078\:9001\:3089\:308c\:306a\:3044\:3002 *)
    iSVUIMarkCellsConfidential[nb, pl];
    (* \:30ab\:30fc\:30bd\:30eb\:3092\:672c\:6587\:30bb\:30eb\:306b\:7f6e\:304d\:3001\:3059\:3050\:5165\:529b\:30fb\:30d1\:30ec\:30c3\:30c8\:64cd\:4f5c\:3067\:304d\:308b\:3088\:3046\:306b\:3059\:308b *)
    Quiet@Check[
      With[{bc = Cells[nb, CellTags -> "svReplyBody"]},
        If[ListQ[bc] && bc =!= {}, SelectionMove[First[bc], Before, CellContents]]], Null];
    <|"Status" -> "ReplyNotebookOpened", "Draft" -> draft,
      "Translate" -> translate, "PrivacyLevel" -> pl|>];

(* ---- \:30a4\:30f3\:30bf\:30e9\:30af\:30c6\:30a3\:30d6\:8868 (\:65e7 maildb showMails \:8e0f\:8972) ---- *)
(* \:65e5\:4ed8: JST \:306b\:5909\:63db\:3057\:30b3\:30f3\:30d1\:30af\:30c8\:8868\:793a "2026/06/05 \:6728 14:53" (maildb formatDateJST \:8e0f\:8972) *)
iSVUIJstDay = <|"Monday" -> "\:6708", "Tuesday" -> "\:706b", "Wednesday" -> "\:6c34",
   "Thursday" -> "\:6728", "Friday" -> "\:91d1", "Saturday" -> "\:571f", "Sunday" -> "\:65e5"|>;
iSVUIFormatDateJST[d_] :=
  Module[{obj, jst, dl},
    If[! StringQ[d] && Head[d] =!= DateObject, Return["-"]];
    obj = Quiet@Check[If[Head[d] === DateObject, d, DateObject[d]], $Failed];
    If[Head[obj] =!= DateObject, Return[If[StringQ[d], d, "-"]]];
    jst = Quiet@Check[TimeZoneConvert[obj, "Asia/Tokyo"], obj];
    dl = Quiet@Check[DateList[jst], $Failed];
    If[! ListQ[dl] || Length[dl] < 5, Return[If[StringQ[d], d, "-"]]];
    StringJoin[ToString[Round[dl[[1]]]], "/",
      StringPadLeft[ToString[Round[dl[[2]]]], 2, "0"], "/",
      StringPadLeft[ToString[Round[dl[[3]]]], 2, "0"], " ",
      Lookup[iSVUIJstDay, Quiet@Check[DateString[jst, "DayName"], ""], "?"], " ",
      StringPadLeft[ToString[Round[dl[[4]]]], 2, "0"], ":",
      StringPadLeft[ToString[Round[dl[[5]]]], 2, "0"]]];

iSVUINumCell[x_] := If[NumericQ[x], ToString@NumberForm[Round[N[x], 0.01], {3, 2}], ""];

(* \:6dfb\:4ed8 ActionMenu: \:540d\:524d\:3054\:3068\:306b\:958b\:304f Popup\:3002\:540d\:524d\:304c\:7121\:3044\:65e7 snapshot \:306f\:518d import \:3092\:4fc3\:3059\:3002
   これは Panel/Row など **Dataset 以外** 用。Dataset のセルには
   iSVUIAttachCell (下) を使うこと (理由はそちらのコメント)。 *)
iSVUIAttachMenu[snap_Association] :=
  Module[{rid = Lookup[snap, "RecordId", ""], names, cnt, lbl},
    names = Lookup[snap["MailMetadataPublic"], "Attachments", Missing[]];
    cnt = Lookup[snap["MailMetadataPublic"], "AttachmentCount", 0];
    lbl = "\[FilledSquare]" <> ToString[cnt];
    Which[
      cnt === 0, "",
      ! ListQ[names],
        Tooltip[lbl, iSVL["AttachNamesHint"]],
      True,
        (* Tooltip は **ラベルの内側** に置く: 外側に巻くと head が Tooltip に
           なり、ActionMenu を前提にした呼び出し側/テストが壊れる *)
        With[{r = rid, nm = Select[names, StringQ]},
          ActionMenu[Tooltip[lbl, StringRiffle[nm, "\n"]],
            (# :> SourceVaultMailOpenAttachment[r, #]) & /@ nm,
            Appearance -> "Popup"]]]];

(* Dataset セル用の添付コントロール。record id / 件数だけで組める形にしてある
   (スナップショットを表示時に触らない)。 *)
iSVUIAttachControl[rid_String, cnt_, namesKnown_] :=
  Module[{lbl},
    If[! IntegerQ[cnt] || cnt === 0, Return[""]];
    lbl = "\[FilledSquare]" <> ToString[cnt];
    If[! TrueQ[namesKnown], Return[Tooltip[lbl, iSVL["AttachNamesHint"]]]];
    With[{r = rid, l = lbl},
      Button[l, iSVUIAttachOpen[r], Appearance -> "Frameless",
        Method -> "Queued"]]];

iSVUIAttachControl[snap_Association] :=
  With[{md = snap["MailMetadataPublic"]},
    iSVUIAttachControl[ToString@Lookup[snap, "RecordId", ""],
      Lookup[md, "AttachmentCount", 0],
      ListQ[Lookup[md, "Attachments", Missing[]]]]];

(* クリック時に添付一覧を解決する (セル式を小さく保つための遅延経路) *)
iSVUIAttachOpen[rid_String] :=
  Module[{atts, ok},
    atts = Quiet@Check[SourceVaultMailAttachments[rid], {}];
    If[! ListQ[atts], atts = {}];
    ok = Select[atts, AssociationQ[#] && StringQ[Lookup[#, "Name", Missing[]]] &];
    Which[
      ok === {},
        Quiet@Check[MessageDialog[iSVL["AttachNamesHint"]], Null],
      Length[ok] === 1,
        SourceVaultMailOpenAttachment[rid, First[ok]["Name"]],
      True,
        Quiet@Check[
          CreateDialog[
            Column[
              Join[
                {Style[iSVL["Attachments"], "Subsubsection"]},
                Function[a,
                  With[{r = rid, n = a["Name"], ex = TrueQ[a["Exists"]]},
                    Button[If[ex, n, n <> " (\:2717)"],
                      (SourceVaultMailOpenAttachment[r, n]; DialogReturn[]),
                      Enabled -> ex, Method -> "Queued",
                      ImageSize -> Automatic]]] /@ ok,
                {Button[iSVL["Close"], DialogReturn[], ImageSize -> Automatic]}],
              Alignment -> Left, Spacings -> 0.6],
            WindowTitle -> iSVL["Attachments"]], Null]]];

SourceVaultMailRowActions[snap_Association] :=
  With[{r = Lookup[snap, "RecordId", ""]},
    Row[{
      Button["\:2709", SourceVaultMailShowBody[r], Appearance -> "Frameless",
        Method -> "Queued"],
      Spacer[4], iSVUIAttachMenu[snap], Spacer[4],
      Button["\:21a9", SourceVaultMailOpenReplyNotebook[r], Appearance -> "Frameless",
        Method -> "Queued"],
      (* correction window (weak binding to SourceVault_mailfeedback.wl) *)
      If[Length[DownValues[SourceVault`SourceVaultMailFeedbackWindow]] > 0,
        Sequence @@ {Spacer[4],
          Tooltip[
            Button["\:270e", SourceVault`SourceVaultMailFeedbackWindow[r],
              Appearance -> "Frameless", Method -> "Queued"],
            "\:91cd\:8981\:5ea6/\:79d8\:533f\:5ea6/\:5206\:985e\:3092\:8a02\:6b63"]},
        Sequence @@ {}]}, BaselinePosition -> Center]];

(* \:8868\:30c6\:30ad\:30b9\:30c8\:30d5\:30a9\:30f3\:30c8 (ClaudeCode`$ClaudeStandardFont\:3001\:672a\:30ed\:30fc\:30c9\:6642\:30d5\:30a9\:30fc\:30eb\:30d0\:30c3\:30af) *)
iSVUIFont[] :=
  With[{f = Quiet@Check[ClaudeCode`$ClaudeStandardFont, $Failed]},
    If[StringQ[f] && f =!= "", f, "Yu Gothic UI"]];

(* identity \:30b9\:30c8\:30a2\:306e\:81ea\:52d5\:30ed\:30fc\:30c9 (UI \:3092\:958b\:3044\:305f\:3068\:304d\:672a\:30ed\:30fc\:30c9\:3067\:3082\:52d5\:304f\:3088\:3046\:306b)\:3002\:672a\:30ed\:30fc\:30c9\:306a\:3089 safe\:3002 *)
iSVUIIdentityEnsureLoaded[] :=
  Quiet@Check[If[Length[DownValues[SourceVault`SourceVaultIdentityEnsureLoaded]] > 0,
     SourceVault`SourceVaultIdentityEnsureLoaded[], Null], Null];

(* ---- i18n: \:82f1\:8a9e\:30ad\:30fc -> $Language \:3067\:65e5\:82f1\:30e9\:30d9\:30eb\:306b\:89e3\:6c7a (iL\:5316\:5bfe\:5fdc) ----
   \:30b3\:30fc\:30c9/\:30b9\:30ad\:30fc\:30de\:306e\:30ad\:30fc\:306f\:82f1\:8a9e\:56fa\:5b9a\:3002\:8868\:793a\:30e9\:30d9\:30eb\:3060\:3051 $Language \:3067\:5207\:66ff\:3002 *)
$iSVUILabels = <|
  "Att" -> <|"Japanese" -> "\:6dfb\:4ed8", "English" -> "Att"|>,
  "Reply" -> <|"Japanese" -> "\:8fd4\:4fe1", "English" -> "Reply"|>,
  "Opens" -> <|"Japanese" -> "\:958b\:5c01", "English" -> "Opens"|>,
  "Replied" -> <|"Japanese" -> "\:8fd4\:4fe1\:6e08", "English" -> "Replied"|>,
  "Work" -> <|"Japanese" -> "\:696d\:52d9", "English" -> "Work"|>,
  "ResolvedTodo" -> <|"Japanese" -> "Todo \:3092\:4f5c\:6210\:3057\:3066\:7d99\:627f", "English" -> "Todo created"|>,
  "Resolved" -> <|"Japanese" -> "\:5bfe\:5fdc", "English" -> "Done"|>,
  "ResolvedDismissed" -> <|"Japanese" -> "\:78ba\:8a8d\:306e\:307f\:30fb\:5bfe\:5fdc\:6e08\:307f",
     "English" -> "Confirmed / done"|>,
  "ResolvedNotebook" -> <|"Japanese" -> "\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3092\:4f5c\:6210\:3057\:3066\:7d99\:627f",
     "English" -> "Notebook created"|>,
  "ResolvedReplied" -> <|"Japanese" -> "\:8fd4\:4fe1\:6e08\:307f", "English" -> "Replied"|>,
  "Date" -> <|"Japanese" -> "\:65e5\:4ed8", "English" -> "Date"|>,
  "Pri" -> <|"Japanese" -> "\:91cd\:8981", "English" -> "Pri"|>,
  "Sec" -> <|"Japanese" -> "\:79d8\:533f", "English" -> "Sec"|>,
  "Subject" -> <|"Japanese" -> "\:4ef6\:540d", "English" -> "Subject"|>,
  "From" -> <|"Japanese" -> "\:5dee\:51fa\:4eba", "English" -> "From"|>,
  "Summary" -> <|"Japanese" -> "\:6982\:8981", "English" -> "Summary"|>,
  "Cat" -> <|"Japanese" -> "\:5206\:985e", "English" -> "Cat"|>,
  "Deadline" -> <|"Japanese" -> "\:3006\:5207", "English" -> "Due"|>,
  "NoMail" -> <|"Japanese" -> "\:8a72\:5f53\:3059\:308b\:30e1\:30fc\:30eb\:304c\:3042\:308a\:307e\:305b\:3093\:3002",
     "English" -> "No matching mail."|>,
  (* 2026-11-30: the line above the index view when the work column did not wait for the series structure *)
  "WorkColumnStale" -> <|"Japanese" -> "\:696d\:52d9\:306e\:5217: `1` \:306b\:7d44\:3093\:3060\:696d\:52d9\:306e\:69cb\:9020\:3067\:5224\:5b9a\:3057\:3066\:3044\:307e\:3059\:3002\:305d\:306e\:5f8c\:306b\:5c4a\:3044\:305f\:30e1\:30fc\:30eb `2` \:901a\:306f\:3001\:904e\:53bb\:306e\:56de\:3092\:898b\:305a\:306b\:5224\:5b9a\:3057\:3066\:3044\:307e\:3059 (Routine Work \:30d1\:30ec\:30c3\:30c8\:306e\:4e00\:89a7\:3092\:958b\:304f\:3068\:7d44\:307f\:76f4\:3055\:308c\:307e\:3059)\:3002",
     "English" -> "Work column: judged with the work structure built at `1`. `2` mail(s) that arrived later are judged without their past rounds (opening a list of the Routine Work palette rebuilds the structure)."|>,
  "WorkColumnNoStructure" -> <|"Japanese" -> "\:696d\:52d9\:306e\:5217: \:696d\:52d9\:306e\:69cb\:9020\:3092\:307e\:3060\:7d44\:3093\:3067\:3044\:306a\:3044\:306e\:3067\:3001`2` \:901a\:3092\:904e\:53bb\:306e\:56de\:3092\:898b\:305a\:306b\:5224\:5b9a\:3057\:3066\:3044\:307e\:3059 (Routine Work \:30d1\:30ec\:30c3\:30c8\:306e\:4e00\:89a7\:3092\:958b\:304f\:3068\:7d44\:307e\:308c\:307e\:3059)\:3002",
     "English" -> "Work column: the work structure has not been built yet, so `2` mail(s) are judged without their past rounds (opening a list of the Routine Work palette builds it)."|>,
  "Name" -> <|"Japanese" -> "\:8868\:793a\:540d", "English" -> "Name"|>,
  "Kana" -> <|"Japanese" -> "\:304b\:306a", "English" -> "Kana"|>,
  "Email" -> <|"Japanese" -> "\:30e1\:30fc\:30eb", "English" -> "Email"|>,
  "Category" -> <|"Japanese" -> "\:5206\:985e", "English" -> "Category"|>,
  "Trust" -> <|"Japanese" -> "\:4fe1\:983c", "English" -> "Trust"|>,
  "PL" -> <|"Japanese" -> "PL", "English" -> "PL"|>,
  "Tags" -> <|"Japanese" -> "AccessTags", "English" -> "AccessTags"|>,
  "Uid" -> <|"Japanese" -> "Uid", "English" -> "Uid"|>,
  "NoContact" -> <|"Japanese" -> "\:9023\:7d61\:5148\:304c\:3042\:308a\:307e\:305b\:3093\:3002",
     "English" -> "No contacts."|>,
  "DecryptFailTitle" -> <|"Japanese" -> "\:672c\:6587\:3092\:5fa9\:53f7\:3067\:304d\:307e\:305b\:3093\:3067\:3057\:305f",
     "English" -> "Could not decrypt body"|>,
  "DecryptFailHint" -> <|
     "Japanese" -> "NBAccess`$NBCredentialBackend = \"SystemCredential\" \:304b\:78ba\:8a8d\:3057\:3066\:304f\:3060\:3055\:3044\:3002",
     "English" -> "Check NBAccess`$NBCredentialBackend = \"SystemCredential\"."|>,
  "BodyNotLoadedHint" -> <|
     "Japanese" -> "\:3053\:306e\:30e1\:30fc\:30eb\:306e snapshot \:304c\:30e1\:30e2\:30ea\:306b\:30ed\:30fc\:30c9\:3055\:308c\:3066\:3044\:307e\:305b\:3093 (\:9375\:306e\:554f\:984c\:3067\:306f\:3042\:308a\:307e\:305b\:3093)\:3002SourceVaultMailEnsureLoaded[mbox, \"YYYYMM\"] \:3067\:8a72\:5f53\:6708\:306e\:30b7\:30e3\:30fc\:30c9\:3092\:30ed\:30fc\:30c9\:3057\:3066\:304b\:3089\:518d\:8a66\:884c\:3057\:3066\:304f\:3060\:3055\:3044\:3002",
     "English" -> "This mail's snapshot is not loaded in memory (not a key problem). Run SourceVaultMailEnsureLoaded[mbox, \"YYYYMM\"] for its month and retry."|>,
  "AttachNamesHint" -> <|"Japanese" -> "\:6dfb\:4ed8\:30d5\:30a1\:30a4\:30eb\:540d\:306f\:518d import \:3067\:6709\:52b9\:5316",
     "English" -> "Attachment names require re-import"|>,
  "Attachments" -> <|"Japanese" -> "\:6dfb\:4ed8\:30d5\:30a1\:30a4\:30eb",
     "English" -> "Attachments"|>,
  "Close" -> <|"Japanese" -> "\:9589\:3058\:308b", "English" -> "Close"|>,
  "New" -> <|"Japanese" -> "\:65b0\:898f", "English" -> "New"|>,
  "Merge" -> <|"Japanese" -> "\:30de\:30fc\:30b8", "English" -> "Merge"|>,
  "Unlink" -> <|"Japanese" -> "\:89e3\:9664", "English" -> "Unlink"|>,
  "Value" -> <|"Japanese" -> "\:30a2\:30c9\:30ec\:30b9", "English" -> "Address"|>,
  "ObservedNames" -> <|"Japanese" -> "\:89b3\:6e2c\:540d", "English" -> "Names"|>,
  "Count" -> <|"Japanese" -> "\:4ef6\:6570", "English" -> "Count"|>,
  "Entity" -> <|"Japanese" -> "\:5b9f\:4f53", "English" -> "Entity"|>,
  "Unlinked" -> <|"Japanese" -> "(\:672a\:30ea\:30f3\:30af)", "English" -> "(unlinked)"|>,
  "NoUnlinked" -> <|"Japanese" -> "\:672a\:30ea\:30f3\:30af\:306e\:8b58\:5225\:5b50\:306f\:3042\:308a\:307e\:305b\:3093\:3002",
     "English" -> "No unlinked identifiers."|>,
  "Edit" -> <|"Japanese" -> "\:7de8\:96c6", "English" -> "Edit"|>,
  "Save" -> <|"Japanese" -> "\:4fdd\:5b58", "English" -> "Save"|>,
  "Kind" -> <|"Japanese" -> "\:7a2e\:5225", "English" -> "Kind"|>,
  "Kanji" -> <|"Japanese" -> "\:6f22\:5b57", "English" -> "Kanji"|>,
  "Romaji" -> <|"Japanese" -> "\:30ed\:30fc\:30de\:5b57", "English" -> "Romaji"|>,
  "Group" -> <|"Japanese" -> "\:30b0\:30eb\:30fc\:30d7", "English" -> "Group"|>,
  "Weight" -> <|"Japanese" -> "\:91cd\:307f", "English" -> "Weight"|>,
  "MemberOf" -> <|"Japanese" -> "\:6240\:5c5e", "English" -> "MemberOf"|>,
  "Identifiers" -> <|"Japanese" -> "\:8b58\:5225\:5b50", "English" -> "Identifiers"|>,
  "TrustStatus" -> <|"Japanese" -> "\:4fe1\:983c", "English" -> "Trust"|>,
  "PrimaryEmail" -> <|"Japanese" -> "\:4e3b\:30e1\:30fc\:30eb", "English" -> "Primary email"|>,
  "LLMProfile" -> <|"Japanese" -> "LLM\:30d7\:30ed\:30d5\:30a3\:30fc\:30eb", "English" -> "LLM profile"|>,
  "None" -> <|"Japanese" -> "(\:306a\:3057)", "English" -> "(none)"|>,
  "Saved" -> <|"Japanese" -> "\:4fdd\:5b58\:3057\:307e\:3057\:305f", "English" -> "Saved"|>,
  "NoEntity" -> <|"Japanese" -> "\:5b9f\:4f53\:304c\:3042\:308a\:307e\:305b\:3093\:3002", "English" -> "No entities."|>,
  "EntityNotFound" -> <|"Japanese" -> "\:5b9f\:4f53\:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093\:3002", "English" -> "Entity not found."|>
|>;

iSVL[id_String] :=
  Module[{e = Lookup[$iSVUILabels, id, <||>], lang},
    lang = If[$Language === "Japanese", "Japanese", "English"];
    Lookup[e, lang, Lookup[e, "English", id]]];

(* \:5de6\:5bc4\:305b\:30fb\:5168\:6587 Tooltip \:3064\:304d\:30c6\:30ad\:30b9\:30c8\:30bb\:30eb (\:5148\:982d\:304c\:5207\:308c\:306a\:3044\:3088\:3046\:306b) *)
iSVUITextCell[s_] :=
  With[{t = If[StringQ[s], s, ToString[s]], ff = iSVUIFont[]},
    Item[Tooltip[Style[t, "Text", FontFamily -> ff], t], Alignment -> Left]];

(* \:5217 ID -> \:5e45 (px)\:3002\:672a\:767b\:9332/\:975e\:6570\:5024\:306f Automatic (\:81ea\:52d5\:5e45) *)
iSVUIColW[id_String] :=
  With[{w = Lookup[
      If[AssociationQ[$SourceVaultMailViewColumnWidths],
        $SourceVaultMailViewColumnWidths, <||>], id, Automatic]},
    If[NumericQ[w] && w > 0, w, Automatic]];

(* \:5217 ID \:306e\:4e26\:3073 -> Dataset \:306e ItemSize\:3002**{\:884c, \:5217} \:306e\:9806**\:3002
   \:5217\:69cb\:6210\:3092\:5909\:3048\:305f\:3089 ids \:3082\:5fc5\:305a\:5408\:308f\:305b\:3001\:2709/\:30b9\:30ec \:30dc\:30bf\:30f3\:306e\:30af\:30ea\:30c3\:30af\:3092\:5b9f\:6a5f\:78ba\:8a8d\:3059\:308b\:3053\:3068 *)
iSVUIItemSize[ids_List] := {Automatic, iSVUIColW /@ ids};

(* \:884c\:30a2\:30af\:30b7\:30e7\:30f3\:306f\:5fc5\:305a **1 \:5217\:76ee\:306b\:307e\:3068\:3081\:308b**\:3002
   Dataset \:306b ItemSize \:3092\:6e21\:3059\:3068 **2 \:5217\:76ee\:4ee5\:964d\:306e\:57cb\:3081\:8fbc\:307f\:30dc\:30bf\:30f3\:306e\:5f53\:305f\:308a\:5224\:5b9a\:304c
   \:63cf\:753b\:3068\:30ba\:308c\:3066\:62bc\:305b\:306a\:304f\:306a\:308b** (\:5e45\:3092\:5e83\:3052\:3066\:3082\:30c0\:30e1\:3001{2,\:5e45}/{Automatic,\:5e45} \:3069\:3061\:3089\:3067\:3082
   \:518d\:73fe\:3002\:5b9f\:6a5f\:78ba\:5b9a)\:3002\:5217\:5e45\:3092\:6368\:3066\:308b\:3068\:53f3\:5074\:306e\:5217\:304c\:306f\:307f\:51fa\:3059\:306e\:3067\:3001\:5e45\:306f
   ItemSize \:3067\:6b8b\:3057\:3001\:30af\:30ea\:30c3\:30af\:306f\:5f53\:305f\:308a\:5224\:5b9a\:304c\:751f\:304d\:3066\:3044\:308b 1 \:5217\:76ee\:306b\:96c6\:3081\:308b\:3002 *)
iSVUIActionRow[items_List] :=
  Row[Riffle[DeleteCases[items, Null | ""], Spacer[5]]];

(* ══════════ Dataset のアクション列が "..." になる問題 (実機で確定) ══════════
   Dataset は **セル値の LeafCount が 32 を超えると中身を描画せず "..." に
   省略する**。列幅 (ItemSize) とは無関係で、ItemSize を外しても、幅を
   8/10/12 と広げても同じ。FE ラスタライズで境界を二分探索した実測値:
     LeafCount 32 -> 描画 / 33 -> "..."  (Row/Grid/Item/Pane/Framed いずれも同じ)
   \:2709+\:21a9 の 2 ボタン行は 25 前後で収まるが、添付ボタンが入る 3 ボタン行は
   Spacer 込みで 36 になり閾値を超える = 「添付があるメールだけボタンが
   消える」症状の正体。ActionMenu かどうかは無関係 (小さい Button に変えても
   3 つ並べれば超える)。

   対策: **セルには小さいタグ (iSVUIActMail/iSVUIActIndex) だけを入れ、実際の
   コントロールは Dataset の ItemDisplayFunction で表示時に組む**。省略判定は
   ItemDisplayFunction を通す前の値に対して行われるので、表示側がどれだけ
   大きくても "..." にならない (実機確認済み)。
   アクション列に要素を足すときは、必ずタグ側 (小さいまま) に足すこと。 *)

iSVUIActMailRow[r_String, cnt_, namesKnown_] :=
  iSVUIActionRow[{
    Button["\:2709", SourceVaultMailShowBody[r],
      Appearance -> "Frameless", Method -> "Queued"],
    iSVUIAttachControl[r, cnt, namesKnown],
    Button["\:21a9", SourceVaultMailOpenReplyNotebook[r],
      Appearance -> "Frameless", Method -> "Queued"]}];

iSVUIActIndexRow[r_String, sk_] :=
  iSVUIActionRow[{
    Button["\:2709", iSVMDIxShowBody[r, sk],
      Appearance -> "Frameless", Method -> "Queued"],
    Button["\:30b9\:30ec", SourceVaultMailThreadNotebook[r],
      Appearance -> "Frameless", Method -> "Queued"]}];

(* Dataset の ItemDisplayFunction 本体。タグ以外の値はそのまま返す。
   **可変長引数で受けること**: Dataset は表示関数を 1 引数で呼ぶとは限らず、
   1 引数定義のシンボルを渡すと未評価の f[item, ...] がそのままセルに
   文字列として描画される (全セルが "SourceVault`Private`iSVUIActDisplay..."
   になる)。呼び出し側も (iSVUIActDisplay[#] &) の純関数形で渡す。 *)
iSVUIActDisplay[x_, ___] := Replace[x, {
  iSVUIActMail[r_, cnt_, known_] :> iSVUIActMailRow[r, cnt, known],
  iSVUIActIndex[r_, sk_] :> iSVUIActIndexRow[r, sk]}];

(* Missing/Null \:306f\:7a7a\:6587\:5b57\:306b *)
iSVUIShow[x_] := Which[MissingQ[x] || x === Null, "", StringQ[x], x, True, ToString[x]];

(* \:30ab\:30c6\:30b4\:30ea\:30c8\:30fc\:30af\:30f3 -> \:77ed\:3044\:8868\:793a\:30e9\:30d9\:30eb (\:5217\:5e45\:7bc0\:7d04)\:3002Tooltip \:306b\:30c8\:30fc\:30af\:30f3\:540d *)
$iSVUICategoryShort = <|
  "InfoProvision" -> <|"Japanese" -> "\:60c5\:5831", "English" -> "Info"|>,
  "AttendanceRequest" -> <|"Japanese" -> "\:51fa\:5e2d", "English" -> "Attend"|>,
  "TaskRequest" -> <|"Japanese" -> "\:4f5c\:696d", "English" -> "Task"|>,
  "Confirmation" -> <|"Japanese" -> "\:78ba\:8a8d", "English" -> "Confirm"|>,
  "Report" -> <|"Japanese" -> "\:5831\:544a", "English" -> "Report"|>,
  "Notice" -> <|"Japanese" -> "\:901a\:77e5", "English" -> "Notice"|>,
  "Other" -> <|"Japanese" -> "\:4ed6", "English" -> "Other"|>|>;

iSVUICategoryCell[c_, ff_] :=
  Module[{e, lang, lbl},
    If[! StringQ[c], Return[""]];
    e = Lookup[$iSVUICategoryShort, c, <||>];
    lang = If[$Language === "Japanese", "Japanese", "English"];
    lbl = Lookup[e, lang, Lookup[e, "English", c]];
    (* \:4ef6\:540d\:30bb\:30eb (iSVUITextCell) \:3068\:540c\:4e00\:69cb\:9020\:306b\:3059\:308b\:3002Tooltip \:5185\:306e\:7d20\:306e Style[\:6587\:5b57\:5217] \:306f
       Dataset \:30bb\:30eb\:3067 ShowStringCharacters \:304c\:52b9\:304d "\:901a\:77e5" \:3068\:5f15\:7528\:7b26\:4ed8\:304d\:3067\:8868\:793a\:3055\:308c\:308b
       (\:30e6\:30fc\:30b6\:30fc\:5831\:544a)\:3002"Text" \:30b9\:30bf\:30a4\:30eb (ShowStringCharacters->False) + Item \:3067\:6291\:6b62\:3002
       Tooltip \:306b\:306f\:30ab\:30c6\:30b4\:30ea\:30c8\:30fc\:30af\:30f3\:540d\:3092\:51fa\:3059\:3002 *)
    Item[Tooltip[Style[lbl, "Text", FontFamily -> ff], c], Alignment -> Left]];

(* \:3006\:5207 ISO \:6587\:5b57\:5217 -> "2026/06/19 17:00" / "2026/06/19" \:306e\:30b3\:30f3\:30d1\:30af\:30c8\:8868\:793a *)
iSVUIFormatDeadline[dl_] :=
  If[! StringQ[dl], "",
    StringReplace[If[StringLength[dl] >= 16, StringTake[dl, 16], dl],
      {"-" -> "/", "T" -> " "}]];

(* ---- "Latest" (View 層の期間スコープ) ------------------------------------
   SourceVaultMailEnsureLoaded と同じ period 語彙 ("YYYYMM" / {from,to} / "Latest" /
   整数n=直近nシャード月 / All) を View から直接指定できるようにする。
   対象 mbox のシャードをロードし、表示をそのシャード群だけに絞る。
   絞り込みは日付範囲ではなく shard key 一致で行う: shard key は UTC の年月、
   検索側の日付フィルタはローカル TZ 日なので、月境界で EnsureLoaded とずれるため。
   "MBox" 未指定 (Automatic) のときはディスク上の全 mbox に適用する。 *)
iSVMDLatestShardKeys[mboxOpt_, period_] :=
  Module[{avail, mboxes},
    avail = SourceVaultMailAvailableShards[All];
    If[avail === {}, Return[{}]];
    mboxes = If[StringQ[mboxOpt], {mboxOpt}, DeleteDuplicates[avail[[All, 1]]]];
    Join @@ (Function[mb,
        iSVMDResolvePeriod[Select[avail, First[#] === mb &], period]] /@ mboxes)];

iSVMDEnsureShardKeys[keys_List] := (
  Scan[If[! TrueQ[Lookup[$iSVMDLoadedShards, #, False]],
      Quiet@Check[SourceVaultMailLoadShard[#], 0]] &, keys];
  keys);

Options[SourceVaultMailView] =
  Join[Options[SourceVault`SourceVaultSearchMailSnapshots], {"Latest" -> Automatic}];
(* \:8fd4\:4fe1\:6e08\:30bb\:30eb: \:8fd4\:4fe1\:56de\:6570>0 \:306a\:3089\:7dd1\:30c1\:30a7\:30c3\:30af (Tooltip \:306b\:65e5\:6642\:30fb\:56de\:6570)\:3001\:306a\:3051\:308c\:3070\:7a7a\:3002
   Dataset \:30bb\:30eb\:3067\:306f ShowStringCharacters \:304c\:52b9\:304d\:7d20\:306e\:6587\:5b57\:5217\:306b\:5f15\:7528\:7b26\:304c\:4ed8\:304f\:305f\:3081\:660e\:793a False\:3002 *)
iSVUIRepliedCell[rid_, ff_] :=
  With[{n = iSVMDRepliedCountOf[rid], at = iSVMDRepliedAtOf[rid]},
    If[IntegerQ[n] && n > 0,
      Tooltip[
        Style["\[Checkmark]", Darker@Green, Bold, FontFamily -> ff, ShowStringCharacters -> False],
        "\:8fd4\:4fe1\:6e08: " <> at <> If[n > 1, " (" <> ToString[n] <> "\:56de)", ""]],
      ""]];

(* \:958b\:5c01\:56de\:6570\:30bb\:30eb: 0 \:306f\:7a7a\:3001>0 \:306f\:56de\:6570 (\:5f15\:7528\:7b26\:6291\:6b62) *)
iSVUIOpensCell[rid_, ff_] :=
  With[{n = iSVMDOpenCountOf[rid]},
    If[IntegerQ[n] && n > 0,
      Style[ToString[n], FontFamily -> ff, ShowStringCharacters -> False], ""]];

(* 対応セル: "Resolved" オプションと同じ判定を 1 文字で示す。
     \[Checkmark] = 確認のみ・対応済み (agenda "Dismissed")
     絵文字      = ノートブックを作成して継承 (agenda "NotebookCreated")
     \:21a9      = 返信済み (interaction RepliedAt)
   resMap は iSVMDAgendaResolutionMap[] を **一覧 1 回につき 1 度** 読んだもの
   (行ごとに agenda.json を読み直さない)。返信済みは返信列と重なるが、
   「対応済みかどうか」を 1 列で判断できることを優先する。 *)
(* the work-state column of the index view (document 15): a short mark, the full label as a tooltip.
   The state map is read once per list; without SourceVault_series.wl the column stays empty. *)
(* 2026-11-30: the work column does not wait for the series layer to build its structure ("Build" -> False). The build runs
   whenever the index changed (after every new mail): 42 s in a fresh kernel, 15 s or more in the owner's, while the search
   itself takes 0.3 s. A ClaudeEval proposal (this view, 148 mails) was cut at its 30 s limit in the middle of the build and
   the next view built it again; the front end gave up a dynamic evaluation meanwhile. The series layer now judges with the
   structure it has (old or none) and judges the rest from the rows themselves; what it did is left in its
   $iSVSRWorkMapInfo and is copied to $iSVMDWorkMapInfo for the line above the view (iSVMDWorkColumnNote). The Routine Work
   palette's lists and the "Work" filter still build. A series layer from before this change ignores the option and builds. *)
If[! AssociationQ[$iSVMDWorkMapInfo], $iSVMDWorkMapInfo = <||>];
(* the name is passed per call: a literal Symbol["..."] that once came back unevaluated would stay so (WL 15.0) *)
iSVMDWeakValue[name_String] := If[NameQ[name], Symbol[name], Missing["NoSymbol"]];
iSVMDWorkMapFor[rows_List] :=
  If[! iSVMDWorkLayerQ[] || rows === {}, $iSVMDWorkMapInfo = <||>; <||>,
    With[{m = Quiet@Check[SourceVault`SourceVaultMailWorkStateMap[rows, "Build" -> False], <||>]},
      $iSVMDWorkMapInfo = With[{i = Quiet[iSVMDWeakValue["SourceVault`SeriesPrivate`$iSVSRWorkMapInfo"]]},
        If[AssociationQ[i], i, <||>]];
      If[AssociationQ[m], m, <||>]]];
(* the line above the view: only when some rows were judged without the history (an old or missing structure) *)
iSVMDWorkColumnNote[info_] :=
  Module[{st, n, at},
    If[! AssociationQ[info], Return[None]];
    st = Lookup[info, "Structure", None]; n = Lookup[info, "FromRows", 0]; at = Lookup[info, "StructureBuiltAt", None];
    If[! (IntegerQ[n] && n > 0 && MemberQ[{"Stale", "Missing"}, st]), Return[None]];
    Style[StringReplace[iSVL[If[st === "Stale", "WorkColumnStale", "WorkColumnNoStructure"]],
        {"`1`" -> If[NumberQ[at], DateString[at, {"Month", "/", "Day", " ", "Hour", ":", "Minute"}], "?"],
         "`2`" -> ToString[n]}],
      FontSize -> 11, FontColor -> GrayLevel[0.35], FontFamily -> iSVUIFont[]]];
iSVMDWorkCell[e_] :=
  If[! AssociationQ[e] || Length[DownValues[SourceVault`SourceVaultMailWorkBadge]] === 0, "",
    Quiet@Check[SourceVault`SourceVaultMailWorkBadge[e], ""]];

iSVUIResolvedCell[rid_, resMap_, ff_] :=
  Module[{e = Lookup[resMap, rid, Missing[]], st, at, n},
    If[AssociationQ[e],
      st = Lookup[e, "State", ""];
      at = With[{a = Lookup[e, "At", ""]}, If[StringQ[a], a, ""]];
      Return[Tooltip[
        Style[Which[st === "NotebookCreated", "\|01f4d3", st === "TodoCreated", "\:2611", True, "\[Checkmark]"],
          Darker@Green, Bold, FontFamily -> ff, ShowStringCharacters -> False],
        Which[st === "NotebookCreated", iSVL["ResolvedNotebook"],
           st === "TodoCreated", iSVL["ResolvedTodo"],
           True, iSVL["ResolvedDismissed"]] <> If[at =!= "", ": " <> at, ""]]]];
    n = iSVMDRepliedCountOf[rid];
    If[IntegerQ[n] && n > 0,
      Tooltip[
        Style["\:21a9", Darker@Green, Bold, FontFamily -> ff,
          ShowStringCharacters -> False],
        iSVL["ResolvedReplied"] <> With[{a = iSVMDRepliedAtOf[rid]},
          If[StringQ[a] && a =!= "", ": " <> a, ""]]],
      ""]];

SourceVaultMailView[query_String : "", opts : OptionsPattern[]] :=
  Module[{latest, keys, lim, baseOpts, searchOpts, snaps, rows, resMap,
      ff = iSVUIFont[]},
    latest = OptionValue["Latest"];
    baseOpts = FilterRules[Flatten[{opts}],
       Options[SourceVault`SourceVaultSearchMailSnapshots]];
    keys = If[MatchQ[latest, Automatic | None], None,
       iSVMDEnsureShardKeys[iSVMDLatestShardKeys[OptionValue["MBox"], latest]]];
    (* Limit は shard 絞り込みの後に効かせる (core が先に打ち切ると期間外で枠を使う) *)
    lim = OptionValue["Limit"];
    searchOpts = If[keys === None, baseOpts,
       Join[{"Limit" -> Automatic}, FilterRules[baseOpts, Except["Limit"]]]];
    snaps = SourceVault`SourceVaultSearchMailSnapshots[query, Sequence @@ searchOpts];
    If[keys =!= None,
      snaps = Select[snaps, MemberQ[keys, iSVMDShardKey[#]] &];
      If[IntegerQ[lim] && lim >= 0, snaps = Take[snaps, UpTo[lim]]]];
    (* \:958b\:5c01\:56de\:6570\:30fb\:8fd4\:4fe1\:6e08\:306f\:6700\:65b0\:3092\:30c7\:30a3\:30b9\:30af\:304b\:3089\:8aad\:3080 (\:4ed6\:30bb\:30c3\:30b7\:30e7\:30f3/\:5225 PC \:53cd\:6620) *)
    iSVMDInteractionLoad[];
    (* 対応列用の解決記録も 1 回だけ読む (行ごとに agenda.json を開かない) *)
    resMap = iSVMDAgendaResolutionMap[];
    (* \:30a2\:30af\:30b7\:30e7\:30f3\:306f maildb \:540c\:69d8\:306b\:5217\:3092\:5206\:3051\:308b (1 \:30bb\:30eb\:306b\:8a70\:3081\:308b\:3068\:5e45\:8d85\:904e\:3067 "..." \:306b\:306a\:308b)\:3002
       \:30d5\:30a9\:30f3\:30c8\:306f Dataset \:306e BaseStyle \:304c\:7121\:3044\:306e\:3067\:30bb\:30eb\:3054\:3068\:306b\:9069\:7528\:3059\:308b\:3002 *)
    rows = Function[s,
       With[{r = Lookup[s, "RecordId", ""], md = s["MailMetadataPublic"], dv = s["Derived"]},
         <|(* \:2709 \:672c\:6587 / \|01f4ce \:6dfb\:4ed8 / \:21a9 \:8fd4\:4fe1 \:3092 1 \:5217\:76ee\:306b\:307e\:3068\:3081\:308b (\:4e0a\:8a18 iSVUIActionRow \:53c2\:7167)\:3002
              \:30bb\:30eb\:306b\:306f\:5c0f\:3055\:3044\:30bf\:30b0\:3060\:3051\:3092\:5165\:308c\:3001\:30dc\:30bf\:30f3\:306f ItemDisplayFunction \:3067\:7d44\:3080
              (LeafCount 32 \:8d85\:3067 "..." \:306b\:306a\:308b\:56de\:907f\:3002iSVUIActDisplay \:306e\:30b3\:30e1\:30f3\:30c8\:53c2\:7167) *)
           "" -> iSVUIActMail[r, Lookup[md, "AttachmentCount", 0],
              ListQ[Lookup[md, "Attachments", Missing[]]]],
           iSVL["Opens"] -> iSVUIOpensCell[r, ff],
           iSVL["Replied"] -> iSVUIRepliedCell[r, ff],
           iSVL["Resolved"] -> iSVUIResolvedCell[r, resMap, ff],
           iSVL["Date"] -> Style[iSVUIFormatDateJST[Lookup[md, "Date", Missing[]]], FontFamily -> ff],
           iSVL["Pri"] -> Style[iSVUINumCell[Lookup[dv, "Priority", Missing[]]], FontFamily -> ff],
           iSVL["Sec"] -> Style[iSVUINumCell[Lookup[dv, "PrivacyLevel", Missing[]]], FontFamily -> ff],
           iSVL["Cat"] -> iSVUICategoryCell[Lookup[dv, "Category", Missing[]], ff],
           iSVL["Deadline"] -> Style[iSVUIFormatDeadline[Lookup[dv, "Deadline", Missing[]]],
              FontFamily -> ff],
           iSVL["Subject"] -> iSVUITextCell[ToString@Lookup[md, "Subject", ""]],
           iSVL["From"] -> iSVUITextCell[iSVUIFromDisplayUI[s]],
           iSVL["Summary"] -> iSVUITextCell[With[{sm = Lookup[dv, "Summary", ""]},
              If[StringQ[sm], sm, ""]]]|>]] /@ snaps;
    If[rows === {}, Return[Style[iSVL["NoMail"], "Text"]]];
    (* PL >= 0.5 \:306e\:30e1\:30fc\:30eb\:3092\:542b\:3080\:5834\:5408\:306f Confidential \:5024\:3068\:3057\:3066\:8fd4\:3059
       (\:4ee3\:5165\:5148\:5909\:6570\:3082\:79d8\:5bc6\:767b\:9332\:3055\:308c\:3001\:6d3e\:751f\:5024\:306e\:30bb\:30eb\:306b\:3082\:4f1d\:64ad\:3059\:308b) *)
    iSVMDWrapConfidentialView[
      Pane[
        Dataset[rows,
          (* \:5217\:5e45 = $SourceVaultMailViewColumnWidths\:3002ItemSize \:306f {\:884c, \:5217} \:306e\:9806 *)
          ItemSize -> iSVUIItemSize[{"Act", "Opens", "Replied", "Resolved",
             "Date", "Pri", "Sec", "Cat", "Deadline", "Subject", "From", "Summary"}],
          ItemDisplayFunction -> (iSVUIActDisplay[#] &),
          Alignment -> {Left, Center},
          (* MaxItems -> {\:6700\:5927\:884c\:6570, \:6700\:5927\:5217\:6570}\:3002\:7b2c2\:8981\:7d20\:3092\:884c\:6570\:306b\:7e1b\:308b\:3068
             \:5c11\:4ef6\:6570\:6642\:306b\:5217\:304c\:96a0\:308c\:308b\:306e\:3067 All (\:5168\:5217\:30fb\:5168\:884c) \:306b\:3059\:308b\:3002 *)
          MaxItems -> {$SourceVaultMailViewMaxRows, All}],
        ImageSize -> Full],
      snaps]];

(* \:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550
   \:7d22\:5f15\:884c View + \:30b9\:30ec\:30c3\:30c9 \:30a2\:30a6\:30c8\:30e9\:30a4\:30f3\:7a93 (\:30b7\:30e3\:30fc\:30c9\:975e\:30ed\:30fc\:30c9\:691c\:7d22\:306e\:8868\:793a\:5c64)
   \:65b9\:91dd (\:5168 SourceVault \:5171\:901a): \:691c\:7d22/\:30d5\:30a3\:30eb\:30bf\:306e core \:306f\:9023\:60f3\:30ea\:30b9\:30c8\:3092\:8fd4\:3059\:7d14\:30c7\:30fc\:30bf
   \:95a2\:6570 (\:5f8c\:6bb5\:51e6\:7406\:3067\:9023\:9396\:53ef)\:3002\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:51fa\:529b\:306f View \:95a2\:6570\:304c Dataset+UI \:5316\:3057\:3001
   \:4e00\:5ea6\:306b\:8868\:793a\:3059\:308b\:4ef6\:6570\:306e\:5236\:9650\:3082 View \:5c64\:3067\:884c\:3046 ($SourceVaultMailViewMaxRows)\:3002
   \:7d22\:5f15\:306f .svmailidx sidecar (\:4f4e\:6f0f\:6d29\:30e1\:30bf) \:306a\:306e\:3067\:672c\:6587\:30b7\:30e3\:30fc\:30c9\:3092\:4e00\:5207\:30ed\:30fc\:30c9\:305b\:305a
   \:691c\:7d22\:3067\:304d\:3001\:2709/\:2630 \:30af\:30ea\:30c3\:30af\:6642\:306b\:5fc5\:8981\:30b7\:30e3\:30fc\:30c9\:3060\:3051\:9045\:5ef6\:30ed\:30fc\:30c9\:3059\:308b\:3002
   \:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550 *)

(* \:7d22\:5f15\:884c (flat) \:306e PL: \:30d5\:30a7\:30a4\:30eb\:30bb\:30fc\:30d5\:3067\:6b20\:843d\:306f 1.0 (\:79d8\:533f) \:6271\:3044 *)
iSVMDIxProbePL[row_] := With[{p = Lookup[row, "PrivacyLevel", Missing[]]},
  If[NumericQ[p], N[p], 1.0]];
iSVMDIxConfidentialQ[rows_List] := rows =!= {} && TrueQ[Max[iSVMDIxProbePL /@ rows] >= 0.5];

(* 索引行 View も snapshot View と同じ privacy 正準層を通す (iSVMDApplyPrivacy)。
   旧実装は ClaudeCode`Confidential 1 本 (= 4.5 秒ポーリング) に賭けていて、
   落ちると入力セルだけ赤く出力セルは素のまま、という状態になっていた。 *)
iSVMDIxWrapConfidential[result_, rows_List] :=
  If[! iSVMDIxConfidentialQ[rows], result,
    iSVMDApplyPrivacyView[result, Max[iSVMDIxProbePL /@ rows]]];

(* record \:306e shard \:3092\:5fc5\:8981\:6642\:306e\:307f\:9045\:5ef6\:30ed\:30fc\:30c9\:3057\:3066 snapshot \:3092\:8fd4\:3059 (\:7d22\:5f15\:884c\:306e ShardKey \:7d4c\:7531) *)
iSVMDIxEnsureLoaded[recordId_String, shardKey_] :=
  Module[{snap = SourceVaultMailSnapshotGet[recordId]},
    If[! MissingQ[snap], Return[snap]];
    If[StringQ[shardKey] && ! TrueQ[Lookup[$iSVMDLoadedShards, shardKey, False]],
      Quiet@Check[SourceVaultMailLoadShard[shardKey], 0]];
    SourceVaultMailSnapshotGet[recordId]];

iSVMDIxShowBody[recordId_String, shardKey_] :=
  Module[{snap = iSVMDIxEnsureLoaded[recordId, shardKey]},
    If[MissingQ[snap],
      Quiet@Check[CreateDocument[{
          Cell[iSVL["DecryptFailTitle"], "Subtitle"],
          Cell["Shard not loadable: " <> ToString[shardKey], "Text"]},
          StyleDefinitions -> $SourceVaultMailNotebookStyle], $Failed],
      SourceVaultMailShowBody[recordId]]];

Options[SourceVaultMailSearchIndexView] = Options[SourceVaultMailSearchIndex];
(* 行リスト直渡しオーバーロード (2026-08-11): SourceVaultMailSearchIndex の戻り値
   (自前 Select で絞った部分集合でも可) をそのまま ✉/☰ UI で表示する。
   core/View 分離原則: メール一覧の最終出力は素の Dataset/Grid でなくこの View。
   OptionsPattern は Association 列にもマッチしうるので、この定義を先に置く。 *)
SourceVaultMailSearchIndexView[rows : {__Association}] := iSVMDIxRowsView[rows];
SourceVaultMailSearchIndexView[{}] := Style[iSVL["NoMail"], "Text"];
SourceVaultMailSearchIndexView[query : (_String | {__String}) : "",
    opts : OptionsPattern[]] :=
  iSVMDIxRowsView[SourceVaultMailSearchIndex[query, opts]];

iSVMDIxRowsView[rows_List] :=
  Module[{ff = iSVUIFont[], urows, wmap, note},
    If[rows === {}, Return[Style[iSVL["NoMail"], "Text"]]];
    (* core 呼び出しと別セルで表示された場合でも出力セルが機密マークされる
       よう、ここでも評価スコープの透かしを立てる (冪等)。 *)
    iSVMDNotePrivacyOf[rows];
    wmap = iSVMDWorkMapFor[rows];
    urows = Function[r,
       With[{rid = ToString@Lookup[r, "RecordId", ""], sk = Lookup[r, "ShardKey", Missing[]]},
         <|(* action \:306b\:306f\:5c0f\:3055\:3044\:30bf\:30b0\:3060\:3051\:3092\:57cb\:3081\:8fbc\:307f\:3001\:2709 \:672c\:6587 / \:30b9\:30ec \:30b9\:30ec\:30c3\:30c9 \:306e
              \:30dc\:30bf\:30f3\:306f ItemDisplayFunction \:3067\:7d44\:3080 (LeafCount 32 \:8d85\:3067 "..." \:306b
              \:306a\:308b\:56de\:907f\:3002iSVUIActDisplay \:306e\:30b3\:30e1\:30f3\:30c8\:53c2\:7167)\:3002
              2 \:5217\:76ee\:306b\:7f6e\:304f\:3068 ItemSize \:3068\:306e\:4f75\:7528\:3067\:62bc\:305b\:306a\:304f\:306a\:308b\:306e\:3067 1 \:5217\:76ee\:306b\:96c6\:3081\:308b *)
           "" -> iSVUIActIndex[rid, sk],
           iSVL["Work"] -> iSVMDWorkCell[Lookup[wmap, rid, Missing[]]],
           iSVL["Date"] -> Style[iSVUIFormatDateJST[Lookup[r, "Date", Missing[]]], FontFamily -> ff],
           iSVL["Pri"] -> Style[iSVUINumCell[Lookup[r, "Priority", Missing[]]], FontFamily -> ff],
           iSVL["Sec"] -> Style[iSVUINumCell[Lookup[r, "PrivacyLevel", Missing[]]], FontFamily -> ff],
           iSVL["Cat"] -> iSVUICategoryCell[Lookup[r, "Category", Missing[]], ff],
           iSVL["Deadline"] -> Style[iSVUIFormatDeadline[Lookup[r, "Deadline", Missing[]]],
              FontFamily -> ff],
           iSVL["Subject"] -> iSVUITextCell[ToString@Lookup[r, "Subject", ""]],
           iSVL["From"] -> iSVUITextCell[ToString@Lookup[r, "From", Lookup[r, "FromRaw", ""]]],
           iSVL["Summary"] -> iSVUITextCell[With[{sm = Lookup[r, "Summary", ""]},
              If[StringQ[sm], sm, ""]]]|>]] /@ rows;
    (* \:5217\:5e45 = $SourceVaultMailViewColumnWidths\:3002ItemSize \:306f **{\:884c, \:5217} \:306e\:9806**\:3002
       \:9006\:306e {\:5217\:5e45\:30ea\:30b9\:30c8, Automatic} \:3060\:3068\:5217\:5e45\:304c\:52b9\:304b\:305a\:3001Dataset \:304c\:5217\:3092 Pane \:5e45
       \:3044\:3063\:3071\:3044\:306b\:5f15\:304d\:4f38\:3070\:3057\:3066\:53f3\:5074\:306e\:5217 (\:4ef6\:540d/\:5dee\:51fa\:4eba/\:8981\:7d04) \:304c\:898b\:3048\:306a\:304f\:306a\:308b\:3002
       \:5217\:69cb\:6210\:3092\:5909\:3048\:305f\:3089\:5fc5\:305a\:30b9\:30ec/\:2709 \:306e\:30af\:30ea\:30c3\:30af\:3092\:5b9f\:6a5f\:78ba\:8a8d\:3059\:308b\:3053\:3068 *)
    (* 2026-11-30: one line above the table when some work states were judged without the history (iSVMDWorkMapFor) *)
    note = iSVMDWorkColumnNote[$iSVMDWorkMapInfo];
    iSVMDIxWrapConfidential[
      If[note === None, Identity, Column[{note, #}, Spacings -> 0.4] &][
        Pane[
          Dataset[urows,
            ItemSize -> iSVUIItemSize[{"Act", "Work", "Date", "Pri", "Sec",
               "Cat", "Deadline", "Subject", "From", "Summary"}],
            ItemDisplayFunction -> (iSVUIActDisplay[#] &),
            Alignment -> {Left, Center},
            MaxItems -> {$SourceVaultMailViewMaxRows, All}],
          ImageSize -> Full]],
      rows]];

(* Re:/Fwd: \:7b49\:3092\:5265\:304c\:3057\:305f\:6b63\:898f\:5316\:4ef6\:540d = \:30b9\:30ec\:30c3\:30c9 key (\:7d22\:5f15\:884c\:3060\:3051\:3067\:5224\:5b9a\:3067\:304d\:308b) *)
iSVMDIxNormSubject[s_] := If[! StringQ[s], "",
  Module[{t = ToLowerCase@StringTrim[s]},
    t = FixedPoint[StringTrim@StringReplace[#,
       StartOfString ~~ RegularExpression["(re|fwd|fw)\\s*[:\:ff1a]\\s*"] -> ""] &, t];
    StringReplace[t, RegularExpression["\\s+"] -> " "]]];

Options[SourceVaultMailThreadNotebook] = {"MaxMails" -> 50};
SourceVaultMailThreadNotebook[record_, OptionsPattern[]] :=
  Module[{seed, mbox, subjN, rows, thread, shardKeys, cells, maxPL, nb,
      maxMails = OptionValue["MaxMails"]},
    seed = Which[
      AssociationQ[record], record,
      StringQ[record], SourceVaultMailIndexGet[record],
      True, Missing["BadArg"]];
    If[! AssociationQ[seed],
      Return[<|"Status" -> "Error", "Reason" -> "RecordNotFoundInIndex"|>]];
    mbox = Lookup[seed, "MBox", Automatic];
    subjN = iSVMDIxNormSubject[Lookup[seed, "Subject", ""]];
    (* \:30e1\:30f3\:30d0\:30fc\:7279\:5b9a\:306f\:7d22\:5f15 sidecar \:306e\:307f (\:30b7\:30e3\:30fc\:30c9\:975e\:30ed\:30fc\:30c9)\:3002\:7a7a\:4ef6\:540d\:306f\:5358\:72ec\:30b9\:30ec\:30c3\:30c9\:6271\:3044 *)
    thread = If[subjN === "", {seed},
      Select[SourceVaultMailSearchIndex["", "MBox" -> If[StringQ[mbox], mbox, Automatic]],
        iSVMDIxNormSubject[Lookup[#, "Subject", ""]] === subjN &]];
    If[thread === {}, thread = {seed}];
    thread = Take[SortBy[thread, Lookup[#, "Date", ""] &], UpTo[maxMails]];
    (* \:672c\:6587\:8868\:793a\:306b\:5fc5\:8981\:306a\:30b7\:30e3\:30fc\:30c9\:3060\:3051\:9045\:5ef6\:30ed\:30fc\:30c9 *)
    shardKeys = DeleteDuplicates@Select[Lookup[#, "ShardKey", Missing[]] & /@ thread, StringQ];
    Scan[If[! TrueQ[Lookup[$iSVMDLoadedShards, #, False]],
        Quiet@Check[SourceVaultMailLoadShard[#], 0]] &, shardKeys];
    maxPL = Max[iSVMDIxProbePL /@ thread];
    (* \:30a2\:30a6\:30c8\:30e9\:30a4\:30f3: Title=\:4ef6\:540d\:3001\:5404\:30e1\:30fc\:30eb = Section(\:65e5\:4ed8+\:5dee\:51fa\:4eba)+\:672c\:6587 Text\:3002
       Section \:30bb\:30eb\:306f\:5f8c\:7d9a\:30bb\:30eb\:3092\:81ea\:52d5\:30b0\:30eb\:30fc\:30d7\:5316\:3059\:308b\:306e\:3067\:6298\:308a\:305f\:305f\:307f/\:30a2\:30a6\:30c8\:30e9\:30a4\:30f3\:304c\:52b9\:304f *)
    cells = Join[
      {Cell[ToString@Lookup[seed, "Subject", If[subjN === "", "(no subject)", subjN]], "Title"],
       Cell[ToString[Length[thread]] <> " mails / " <> ToString[mbox], "Subtitle"]},
      Flatten@Map[Function[r, Module[{rid = ToString@Lookup[r, "RecordId", ""], snap, bodyR, body},
         snap = SourceVaultMailSnapshotGet[rid];
         bodyR = If[AssociationQ[snap], SourceVaultMailGetBody[snap],
            <|"Status" -> "Error", "Reason" -> "SnapshotNotLoaded"|>];
         body = If[Lookup[bodyR, "Status", ""] === "Ok", iSVUIReadableBody[bodyR["Body"]],
            "[" <> ToString@Lookup[bodyR, "Reason", Lookup[bodyR, "Status", "Unknown"]] <> "]"];
         {Cell[ToString@iSVUIFormatDateJST[Lookup[r, "Date", Missing[]]] <> "   " <>
             ToString@Lookup[r, "From", Lookup[r, "FromRaw", ""]], "Section"],
          Cell[ToString@Lookup[r, "Subject", ""], "Subsection"],
          Cell[iSVUILinkifyCellContent[body], "Text"]}]], thread]];
    nb = Quiet@Check[
      CreateDocument[cells,
        WindowTitle -> "Thread: " <> ToString@Lookup[seed, "Subject", subjN],
        StyleDefinitions -> $SourceVaultMailNotebookStyle], $Failed];
    (* \:5168\:30bb\:30eb\:306b\:30b9\:30ec\:30c3\:30c9\:6700\:5927 PL \:3092\:4ed8\:4e0e (\:3053\:306e\:7a93\:304b\:3089\:306e LLM \:547c\:3073\:51fa\:3057\:3067 cloud gate \:304c\:52b9\:304f) *)
    iSVUIMarkCellsConfidential[nb, maxPL];
    Scan[Quiet@Check[iSVMDRecordOpen[ToString@Lookup[#, "RecordId", ""]], Null] &, thread];
    <|"Status" -> If[Head[nb] === NotebookObject, "Shown", "NoFrontEnd"],
      "Mails" -> Length[thread], "PrivacyLevel" -> maxPL, "LoadedShards" -> shardKeys|>];

(* From \:8868\:793a (AddressBook \:89e3\:6c7a) -- maildb \:306e SummaryRow \:3068\:540c\:3058\:898f\:5247 *)
iSVUIFromDisplayUI[s_] :=
  Module[{fc, c},
    fc = Lookup[s["AddressBookRefs"], "FromContact", Missing[]];
    If[StringQ[fc],
      c = Quiet@Check[SourceVault`SourceVaultAddressBookGetContact[fc], Missing[]];
      If[AssociationQ[c] && StringQ[Lookup[c, "DisplayName", Null]], Return[c["DisplayName"]]]];
    With[{raw = Lookup[s["MailMetadataPublic"], "From", Missing[]]},
      If[StringQ[raw], raw, Missing["Unknown"]]]];

(* ---- \:30a2\:30c9\:30ec\:30b9\:5e33 \:8868\:793a ---- *)
iSVABPrimaryEmailUI[c_Association] :=
  Module[{ems = Lookup[c, "Emails", {}], hit},
    If[! ListQ[ems] || ems === {}, Return[""]];
    hit = SelectFirst[ems, TrueQ[Lookup[#, "Primary", False]] &, First[ems]];
    ToString@Lookup[hit, "Address", ""]];

iSVABListStr[x_] := If[ListQ[x], StringRiffle[ToString /@ x, ", "], ToString[x]];

SourceVaultAddressBookView[] :=
  Module[{contacts, ff = iSVUIFont[], rows},
    contacts = SourceVault`SourceVaultAddressBookListContacts[];
    rows = Function[c,
       With[{nm = Lookup[c, "Names", <||>], ap = Lookup[c, "ContactAccessProfile", <||>]},
         <|iSVL["Uid"] -> Style[ToString@Lookup[c, "Uid", ""], FontFamily -> ff],
           iSVL["Name"] -> iSVUITextCell[ToString@Lookup[c, "DisplayName", ""]],
           iSVL["Kana"] -> iSVUITextCell[ToString@Lookup[nm, "Kana", ""]],
           iSVL["Email"] -> iSVUITextCell[iSVABPrimaryEmailUI[c]],
           iSVL["Category"] -> iSVUITextCell[iSVABListStr[Lookup[c, "Categories", {}]]],
           iSVL["Trust"] -> Style[ToString@Lookup[ap, "TrustStatus", ""], FontFamily -> ff],
           iSVL["PL"] -> Style[ToString@Lookup[ap, "MaxPlaintextPL", ""], FontFamily -> ff],
           iSVL["Tags"] -> iSVUITextCell[iSVABListStr[Lookup[ap, "AccessTags", {}]]]|>]] /@ contacts;
    If[rows === {}, Return[Style[iSVL["NoContact"], "Text"]]];
    Pane[
      Dataset[rows,
        ItemSize -> {2, {4, 16, 14, 28, 14, 10, 5, 22}},
        Alignment -> {Left, Center},
        MaxItems -> {$SourceVaultMailViewMaxRows, All}],
      ImageSize -> Full]];

(* ---- \:8b58\:5225\:5b50 -> \:5b9f\:4f53 \:30ea\:30f3\:30af\:7de8\:96c6 UI (\:65b0\:898f\:4f5c\:6210 / \:65e2\:5b58\:30de\:30fc\:30b8) ---- *)
iSVUIEntityMenuItems[id_String, ents_List] :=
  (With[{ename = Lookup[#, "DisplayName", #["EntityId"]], eid = #["EntityId"],
       euid = Lookup[#, "EntityUid", ""]},
     Row[{ename, "  #", ToString[euid]}] :>
       (SourceVault`SourceVaultLinkIdentifierToEntity[id, eid])] & /@ ents);

Options[SourceVaultIdentityLinkUI] = {"ShowLinked" -> False, "Limit" -> 200};
SourceVaultIdentityLinkUI[OptionsPattern[]] :=
  Module[{showLinked = TrueQ[OptionValue["ShowLinked"]], lim = OptionValue["Limit"]},
    DynamicModule[{refresh = 0},
      Dynamic[refresh;
       Module[{idfs, ents, ff = iSVUIFont[], rows},
        iSVUIIdentityEnsureLoaded[];
        idfs = SourceVault`SourceVaultListIdentifiers[];
        If[! showLinked,
          idfs = Select[idfs, ! StringQ[Lookup[#, "EntityRef", Missing[]]] &]];
        idfs = Take[SortBy[idfs, -Lookup[#, "Count", 0] &], UpTo[lim]];
        ents = SourceVault`SourceVaultListEntities[];
        If[idfs === {}, Style[iSVL["NoUnlinked"], "Text"],
         rows = Function[idf,
            With[{id = idf["IdentifierId"]},
             (* \:30a2\:30af\:30b7\:30e7\:30f3\:306f\:5225\:5217\:306b (1 \:30bb\:30eb\:306b\:8a70\:3081\:308b\:3068\:5e45\:8d85\:904e\:3067 "..." \:306b\:306a\:308b) *)
             <|"" -> Button[iSVL["New"],
                  SourceVault`SourceVaultIdentifierCreateEntity[id]; refresh++,
                  Method -> "Queued"],
               iSVL["Merge"] -> ActionMenu[iSVL["Merge"],
                  Append[iSVUIEntityMenuItems[id, ents] /.
                     (lab_ :> act_) :> (lab :> (act; refresh++)),
                    "\[LongDash]"],
                  Appearance -> "Popup"],
               iSVL["Value"] -> iSVUITextCell[Lookup[idf, "Value", ""]],
               iSVL["ObservedNames"] -> iSVUITextCell[iSVABListStr[Lookup[idf, "ObservedNames", {}]]],
               iSVL["Count"] -> Style[ToString@Lookup[idf, "Count", 0], FontFamily -> ff],
               iSVL["Entity"] -> iSVUITextCell[
                  With[{er = Lookup[idf, "EntityRef", Missing[]]},
                    If[StringQ[er],
                      ToString@SourceVault`SourceVaultResolveIdentifierDisplay[id],
                      iSVL["Unlinked"]]]]|>]] /@ idfs;
         Pane[
           Dataset[rows, ItemSize -> {2, {5, 7, 26, 24, 4, 20}},
             Alignment -> {Left, Center}, MaxItems -> {$SourceVaultMailViewMaxRows, All}],
           ImageSize -> Full]]]]]];

(* ---- \:5b9f\:4f53 \:4e00\:89a7 + \:7de8\:96c6 ---- *)
iSVUINames[e_] := With[{n = Lookup[e, "Names", <||>]}, If[AssociationQ[n], n, <||>]];

SourceVaultEntityView[] :=
  (iSVUIIdentityEnsureLoaded[];
  Module[{ents = SourceVault`SourceVaultListEntities[], ff = iSVUIFont[], rows},
    If[ents === {}, Return[Style[iSVL["NoEntity"], "Text"]]];
    rows = Function[e,
       With[{uid = Lookup[e, "EntityUid", ""]},
        <|"" -> Button[iSVL["Edit"],
             CreateDialog[SourceVaultEntityEditUI[uid],
               WindowTitle -> ToString@Lookup[e, "DisplayName", ""]],
             Method -> "Queued"],
          iSVL["Uid"] -> Style[ToString[uid], FontFamily -> ff],
          iSVL["Kind"] -> Style[ToString@Lookup[e, "Kind", ""], FontFamily -> ff],
          iSVL["Name"] -> iSVUITextCell[iSVUIShow[Lookup[e, "DisplayName", ""]]],
          iSVL["Kana"] -> iSVUITextCell[iSVUIShow[Lookup[iSVUINames[e], "Kana", ""]]],
          iSVL["Identifiers"] -> Style[ToString@Length[Lookup[e, "Identifiers", {}]], FontFamily -> ff],
          iSVL["Group"] -> iSVUITextCell[iSVUIShow[Lookup[e, "Group", ""]]],
          iSVL["Weight"] -> Style[iSVUIShow[Lookup[e, "PriorityWeight", ""]], FontFamily -> ff],
          iSVL["TrustStatus"] -> Style[iSVUIShow[Lookup[e, "TrustStatus", ""]], FontFamily -> ff]|>]] /@ ents;
    Pane[
      Dataset[rows, ItemSize -> {2, {5, 4, 8, 20, 14, 5, 12, 6, 9}},
        Alignment -> {Left, Center}, MaxItems -> {$SourceVaultMailViewMaxRows, All}],
      ImageSize -> Full]]);

iSVUIFormRow[lab_, ctrl_] := {Style[lab, Bold], ctrl};

SourceVaultEntityEditUI[idOrUid_] :=
  (iSVUIIdentityEnsureLoaded[];
  Module[{e = SourceVault`SourceVaultGetEntity[idOrUid], ff = iSVUIFont[], nm, cap, orgs, orgChoices},
    If[! AssociationQ[e], Return[Style[iSVL["EntityNotFound"], "Text"]]];
    nm = iSVUINames[e]; cap = Lookup[e, "ContactAccessProfile", <||>];
    orgs = Select[SourceVault`SourceVaultListEntities[], Lookup[#, "Kind", ""] === "Organization" &];
    orgChoices = Join[{"" -> iSVL["None"]},
       (#["EntityId"] -> ToString@Lookup[#, "DisplayName", #["EntityId"]] & /@ orgs)];
    DynamicModule[{
       dn = iSVUIShow[Lookup[e, "DisplayName", ""]],
       kind = ToString@Lookup[e, "Kind", "Person"],
       kanji = iSVUIShow[Lookup[nm, "Kanji", ""]],
       romaji = iSVUIShow[Lookup[nm, "Romaji", ""]],
       kana = iSVUIShow[Lookup[nm, "Kana", ""]],
       cats = iSVABListStr[Lookup[e, "Categories", {}]],
       grp = iSVUIShow[Lookup[e, "Group", ""]],
       wt = iSVUIShow[Lookup[e, "PriorityWeight", ""]],
       memberOf = With[{m = Lookup[e, "MemberOf", Missing[]]}, If[StringQ[m], m, ""]],
       trust = ToString@Lookup[cap, "TrustStatus", Lookup[e, "TrustStatus", "Observed"]],
       primaryEmail = iSVUIShow[Lookup[e, "PrimaryEmail", ""]],
       llmProfile = iSVUIShow[Lookup[e, "LLMProfile", ""]],
       msg = ""},
     Panel[Column[{
        Style[iSVL["Edit"] <> "  #" <> ToString@Lookup[e, "EntityUid", ""], Bold, 14],
        Grid[{
          iSVUIFormRow[iSVL["Name"], InputField[Dynamic[dn], String, FieldSize -> 28]],
          iSVUIFormRow[iSVL["Kind"], PopupMenu[Dynamic[kind],
             {"Person", "Organization", "Bot", "MailingList", "Service"}]],
          iSVUIFormRow[iSVL["Kanji"], InputField[Dynamic[kanji], String, FieldSize -> 20]],
          iSVUIFormRow[iSVL["Romaji"], InputField[Dynamic[romaji], String, FieldSize -> 20]],
          iSVUIFormRow[iSVL["Kana"], InputField[Dynamic[kana], String, FieldSize -> 20]],
          iSVUIFormRow[iSVL["Category"], InputField[Dynamic[cats], String, FieldSize -> 28]],
          iSVUIFormRow[iSVL["Group"], InputField[Dynamic[grp], String, FieldSize -> 20]],
          iSVUIFormRow[iSVL["Weight"], InputField[Dynamic[wt], String, FieldSize -> 8]],
          iSVUIFormRow[iSVL["MemberOf"], PopupMenu[Dynamic[memberOf], orgChoices]],
          iSVUIFormRow[iSVL["TrustStatus"], PopupMenu[Dynamic[trust],
             {"Observed", "Verified", "Trusted", "Blocked"}]],
          iSVUIFormRow[iSVL["PrimaryEmail"], InputField[Dynamic[primaryEmail], String, FieldSize -> 28]],
          iSVUIFormRow[iSVL["LLMProfile"], InputField[Dynamic[llmProfile], String, FieldSize -> {40, 3}]]},
         Alignment -> {Left, Center}, Spacings -> {1, 0.8}],
        Row[{
          Button[iSVL["Save"],
            SourceVault`SourceVaultUpdateEntity[e["EntityId"],
              <|"DisplayName" -> If[StringTrim[dn] === "", Missing["NotSet"], dn],
                "Kind" -> kind,
                "Names" -> Association[
                   If[StringTrim[kanji] === "", Nothing, "Kanji" -> StringTrim[kanji]],
                   If[StringTrim[romaji] === "", Nothing, "Romaji" -> StringTrim[romaji]],
                   If[StringTrim[kana] === "", Nothing, "Kana" -> StringTrim[kana]]],
                "Categories" -> Select[StringTrim /@ StringSplit[cats, ","], # =!= "" &],
                "Group" -> If[StringTrim[grp] === "", Missing["NotSet"], StringTrim[grp]],
                "PriorityWeight" -> With[{v = Quiet@Check[ToExpression[StringTrim[wt]], $Failed]},
                   If[NumericQ[v], v, Missing["NotSet"]]],
                "MemberOf" -> If[memberOf === "" || memberOf === Null, Missing["NotSet"], memberOf],
                "PrimaryEmail" -> If[StringTrim[primaryEmail] === "", Missing["NotSet"], ToLowerCase[StringTrim[primaryEmail]]],
                "LLMProfile" -> If[StringTrim[llmProfile] === "", Missing["NotSet"], StringTrim[llmProfile]],
                "TrustStatus" -> trust,
                "ContactAccessProfile" -> Join[If[AssociationQ[cap], cap, <||>],
                   <|"TrustStatus" -> trust|>]|>];
            msg = iSVL["Saved"], Method -> "Queued"],
          Spacer[10], Style[Dynamic[msg], Darker[Green]]}]},
       Spacings -> 1], BaseStyle -> {FontFamily -> ff}]]]);

(* \:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550
   \:30e1\:30fc\:30eb View \:51fa\:529b\:30bb\:30eb\:306e\:81ea\:52d5\:6a5f\:5bc6\:30de\:30fc\:30af (2026-06)
   \[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]\[HorizontalLine]
   \:65b9\:91dd: \:30e1\:30fc\:30eb View \:8868\:306f\:300c\:751f\:30c7\:30fc\:30bf\:300d\:306a\:306e\:3067\:3001\:8868\:793a\:30e1\:30fc\:30eb\:306e\:6700\:5927 Derived.PrivacyLevel
   \:3092\:305d\:306e\:30bb\:30eb\:306e PrivacyLevel \:3068\:3057\:3066\:6a5f\:5bc6\:30de\:30fc\:30af\:3059\:308b\:3002NBMakeContextPacket \:306e\:95be\:5024
   (\:30af\:30e9\:30a6\:30c9 0.5 / \:30ed\:30fc\:30ab\:30eb lmstudio 1.0) \:3068\:7d44\:307f\:5408\:308f\:3055\:308a\:3001\:30af\:30e9\:30a6\:30c9\:8a55\:4fa1\:3067\:306f
   \:30b9\:30ad\:30fc\:30de\:306e\:307f\:3001\:30ed\:30fc\:30ab\:30eb\:8a55\:4fa1\:3067\:306f\:5168\:6587\:304c\:9001\:3089\:308c\:308b\:3002\:516c\:958b\:30e1\:30fc\:30eb\:306e\:307f (\:6700\:5927PL<=0.5)
   \:306e\:8868\:306f\:30de\:30fc\:30af\:3057\:306a\:3044 (\:30af\:30e9\:30a6\:30c9\:3067\:3082\:5168\:6587\:53ef)\:3002
   \:4f9d\:5b58\:65b9\:5411 (SourceVault -> NBAccess) \:3092\:5b88\:308a\:3001\:30d5\:30c3\:30af\:306f SourceVault \:5074\:304b\:3089
   NBAccess`NBMakeContextPacket \:306b\:300c\:518d\:5165\:30ac\:30fc\:30c9\:4ed8\:304d\:306e\:9ad8\:512a\:5148 DownValue \:8ffd\:52a0\:300d\:3067
   \:88c5\:7740\:3059\:308b (\:672c\:4f53\:5b9a\:7fa9\:30fbOptions \:306f\:58ca\:3055\:306a\:3044)\:3002
   \:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550\:2550 *)

(* \:5165\:529b\:30c6\:30ad\:30b9\:30c8\:304c\:30e1\:30fc\:30eb View \:7cfb\:547c\:3073\:51fa\:3057\:3092\:542b\:3080\:304b *)
(* 注意: これは「入力セルのテキストを見る」補助層にすぎない。別名 (ユーザー定義の
   `その他のメール` 等)・変数・Map・ClaudeEval を挟むと原理的に一致しないので、
   主たる伝達は SourceVault_privacy.wl の透かし (iSVMDApplyPrivacy 経由) が担う。
   ここは privacy 層が無い環境と、既に評価済みで透かしが失われたセルの掃除用。 *)
iSVMailViewInputQ[text_String] :=
  StringContainsQ[text,
    RegularExpression[
      "SourceVaultMail(View|Dataset|SearchSummary|SearchIndexView|SearchIndex)\\s*\\["]];
iSVMailViewInputQ[_] := False;

(* \:6a5f\:5bc6\:5224\:5b9a\:7528 PL \:30a2\:30af\:30bb\:30b5: \:30d5\:30a7\:30a4\:30eb\:30bb\:30fc\:30d5\:3067 PrivacyLevel \:6b20\:843d\:306f 1.0 (\:79d8\:533f) \:6271\:3044\:3002
   (\:691c\:7d22\:30d5\:30a3\:30eb\:30bf\:7528 iSVMDPrivacy \:306f\:6b20\:843d\:3092 0 \:306b\:3059\:308b\:306e\:3067\:6a5f\:5bc6\:5224\:5b9a\:306b\:306f\:4f7f\:308f\:306a\:3044) *)
iSVMailProbePL[s_] :=
  With[{p = Quiet@Check[Lookup[Lookup[s, "Derived", <||>], "PrivacyLevel", Missing[]], Missing[]]},
    If[NumericQ[p], N[p], 1.0]];

(* View/Dataset/SearchSummary \:3092 read-only \:306b\:5dee\:3057\:66ff\:3048\:308b\:30d7\:30ed\:30fc\:30d6: \:540c\:3058\:30af\:30a8\:30ea\:3067
   \:30e1\:30e2\:30ea\:5185 snapshot \:3092\:691c\:7d22\:3057\:3001\:8868\:793a\:30e1\:30fc\:30eb\:306e\:6700\:5927 PrivacyLevel \:3092\:8fd4\:3059\:3002 *)
iSVMailPLProbe[query_String : "", opts : OptionsPattern[SourceVaultSearchMailSnapshots]] :=
  Module[{snaps},
    snaps = Quiet@Check[SourceVaultSearchMailSnapshots[query, opts], {}];
    If[ListQ[snaps] && Length[snaps] > 0, Max[iSVMailProbePL /@ snaps], 0.0]];
iSVMailPLProbe[___] := 1.0;

(* SearchIndexView \:7528 probe: sidecar \:7d22\:5f15\:3060\:3051\:518d\:691c\:7d22\:3057\:3066\:6700\:5927 PL (\:30b7\:30e3\:30fc\:30c9\:975e\:30ed\:30fc\:30c9) *)
iSVMailIxPLProbe[query_String : "", opts : OptionsPattern[SourceVaultMailSearchIndex]] :=
  Module[{rows},
    rows = Quiet@Check[SourceVaultMailSearchIndex[query, opts], {}];
    If[ListQ[rows] && Length[rows] > 0, Max[iSVMDIxProbePL /@ rows], 0.0]];
iSVMailIxPLProbe[___] := 1.0;

(* \:5165\:529b\:30c6\:30ad\:30b9\:30c8\:304b\:3089 View \:547c\:3073\:51fa\:3057\:3060\:3051\:3092\:629c\:304d\:51fa\:3057\:3066\:30d7\:30ed\:30fc\:30d6\:8a55\:4fa1\:3057\:3001\:6700\:5927 PL \:3092\:5f97\:308b\:3002
   \:5165\:529b\:5168\:4f53\:306f\:518d\:8a55\:4fa1\:3057\:306a\:3044 (EnsureLoaded \:7b49\:306e\:526f\:4f5c\:7528\:3092\:518d\:5b9f\:884c\:3057\:306a\:3044)\:3002\:5931\:6557\:6642\:306f\:5b89\:5168\:5074 1.0\:3002 *)
iSVMailCellMaxPLFromText[text_String] :=
  Module[{held, vals},
    held = Quiet@Check[ToExpression[text, InputForm, HoldComplete], $Failed];
    If[held === $Failed, Return[1.0]];
    vals = Quiet@Check[
      Cases[held,
        {HoldPattern[(SourceVaultMailView | SourceVaultMailDataset |
             SourceVaultMailSearchSummary)[a___]] :> iSVMailPLProbe[a],
         HoldPattern[(SourceVaultMailSearchIndexView |
             SourceVaultMailSearchIndex)[a___]] :> iSVMailIxPLProbe[a]},
        {0, Infinity}], {}];
    If[ListQ[vals] && Length[vals] > 0 && AllTrue[vals, NumericQ], Max[vals], 1.0]];
iSVMailCellMaxPLFromText[_] := 1.0;

(* \[HorizontalLine]\[HorizontalLine] Todo (\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:672c\:4f53\:30bb\:30eb\:306e\:751f\:30c6\:30ad\:30b9\:30c8) \:7528 \[HorizontalLine]\[HorizontalLine]
   SourceVaultUpcomingSchedule / FormatNotebookList \:306e\:8868 (Summary \:5217) \:306f
   \:30af\:30e9\:30a6\:30c9\:5b89\:5168\:306b\:751f\:6210\:3055\:308c\:308b\:306e\:3067\:5bfe\:8c61\:5916\:3002SourceVaultFindTodos \:306f TodoText \:306b
   \:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:672c\:4f53\:306e\:751f\:30bb\:30eb\:3092\:542b\:3080\:305f\:3081\:3001\:30bd\:30fc\:30b9 NB \:304c Public \:3067\:306a\:3044\:9650\:308a\:79d8\:533f\:3059\:308b\:3002 *)
iSVTodoViewInputQ[text_String] :=
  StringContainsQ[text, RegularExpression["SourceVaultFindTodos\\s*\\["]];
iSVTodoViewInputQ[_] := False;

(* FindTodos \:3092 read-only \:518d\:5b9f\:884c\:3057\:3001\:30bd\:30fc\:30b9 NB \:306e Publishable \:3092\:898b\:308b\:3002
   \:5168\:30bd\:30fc\:30b9 NB \:304c CloudPublishable===True (Public) \:306a\:3089 0.0 (\:30af\:30e9\:30a6\:30c9\:53ef)\:3001
   1 \:3064\:3067\:3082\:975e Public (Unspecified/False) \:304c\:3042\:308c\:3070 1.0 (\:79d8\:533f)\:3002 *)
iSVTodoPLProbe[opts___] :=
  Module[{cleanOpts, rows, paths},
    cleanOpts = DeleteCases[Flatten[{opts}], (("Format" | Format) -> _)];
    rows = Quiet@Check[
      SourceVaultFindTodos[Sequence @@ cleanOpts, "Format" -> False], $Failed];
    If[! ListQ[rows], Return[1.0]];
    If[rows === {}, Return[0.0]];
    paths = Select[
      DeleteDuplicates@Cases[rows,
        a_Association :> Lookup[a, "Path", Lookup[a, "OriginalPath", Missing[]]]],
      StringQ];
    If[paths =!= {} &&
       AllTrue[paths,
         (Quiet@Check[NBAccess`NBGetCloudPublishable[#], Missing[]] === True) &],
      0.0, 1.0]];
iSVTodoPLProbe[___] := 1.0;

iSVTodoCellMaxPLFromText[text_String] :=
  Module[{held, vals},
    held = Quiet@Check[ToExpression[text, InputForm, HoldComplete], $Failed];
    If[held === $Failed, Return[1.0]];
    vals = Quiet@Check[
      Cases[held, HoldPattern[SourceVaultFindTodos[a___]] :> iSVTodoPLProbe[a],
        {0, Infinity}], {}];
    If[ListQ[vals] && Length[vals] > 0 && AllTrue[vals, NumericQ], Max[vals], 1.0]];
iSVTodoCellMaxPLFromText[_] := 1.0;

(* \:6a5f\:5bc6\:5bfe\:8c61 View \:306e\:4ed5\:69d8: {\:5165\:529b\:5224\:5b9a(text->bool), \:6700\:5927PL\:7b97\:51fa(text->pl)} \:306e\:30ea\:30b9\:30c8\:3002
   \:30e1\:30fc\:30eb (Derived.PrivacyLevel) \:3068 Todo \:751f\:30c6\:30ad\:30b9\:30c8 (\:30bd\:30fc\:30b9 NB \:306e Publishable) \:3092\:767b\:9332\:3002
   \:30b5\:30de\:30ea\:30fc/\:4e88\:5b9a\:8868 (SourceVaultUpcomingSchedule/FormatNotebookList) \:306f
   \:30af\:30e9\:30a6\:30c9\:5b89\:5168\:306b\:751f\:6210\:3055\:308c\:308b\:306e\:3067\:767b\:9332\:3057\:306a\:3044\:3002\:65b0\:305f\:306a\:300c\:751f\:30bb\:30eb\:5185\:5bb9\:3092\:51fa\:3059 View\:300d\:306f
   \:3053\:3053\:306b spec \:3092\:8ffd\:52a0\:3059\:308b\:304b\:3001\:4ed6\:30a2\:30c0\:30d7\:30bf\:306e\:30ed\:30fc\:30c9\:6642\:306b\:5171\:6709\:30ec\:30b8\:30b9\:30c8\:30ea
   $iSVConfidentialViewSpecRegistry (SourceVault`Private`\:3001\:30ed\:30fc\:30c9\:9806\:4e0d\:554f) \:3078
   {\:5224\:5b9a, PL\:7b97\:51fa} \:3092\:767b\:9332\:3059\:308b (SourceVault_eagle.wl \:304c Eagle View \:7528 spec \:3092\:767b\:9332)\:3002 *)
iSVConfidentialViewSpecs[] := Join[
  {{iSVMailViewInputQ, iSVMailCellMaxPLFromText},
   {iSVTodoViewInputQ, iSVTodoCellMaxPLFromText}},
  If[ListQ[$iSVConfidentialViewSpecRegistry], $iSVConfidentialViewSpecRegistry, {}]];

(* \:65e2\:5b58\:306e\:6a5f\:5bc6/\:975e\:6a5f\:5bc6\:30bf\:30b0 (True/False) \:304c\:3042\:308c\:3070\:5c0a\:91cd\:3057\:518d\:30de\:30fc\:30af\:3057\:306a\:3044\:3002\:672a\:5224\:5b9a\:306e\:307f\:5bfe\:8c61\:3002 *)
iSVMailCellTaggedQ[nb_, i_] :=
  With[{t = Quiet@Check[NBAccess`NBGetConfidentialTag[nb, i], Missing[]]},
    t === True || t === False];

SourceVaultMarkConfidentialViewCells[nb_NotebookObject] :=
  Module[{n, lastIn = 0, lastInText = "", marked = {}},
    (* 主経路: privacy 層の未処理マーク (透かし由来・テキスト非依存) を先に流す。
       別名や間接呼び出しでもここで確実に出力セルが赤くなる。以降のテキスト走査は
       privacy 層が無い環境と取りこぼしの掃除用の補助層。 *)
    If[Length[DownValues[SourceVault`SourceVaultMarkEvaluationPrivacyCells]] > 0,
      marked = Join[marked,
        Replace[Quiet@Check[
          SourceVault`SourceVaultMarkEvaluationPrivacyCells[nb], {}],
          Except[_List] -> {}]]];
    (* $iCellsCache \:306f sticky (NBInvalidateCellsCache \:307e\:3067\:66f4\:65b0\:3055\:308c\:306a\:3044)\:3002
       \:30bb\:30c3\:30b7\:30e7\:30f3\:4e2d\:306b\:53e4\:3044\:4ef6\:6570\:3067\:30ad\:30e3\:30c3\:30b7\:30e5\:3055\:308c\:3066\:3044\:308b\:3068\:65b0\:898f\:30bb\:30eb\:3092\:898b\:843d\:3068\:3059\:305f\:3081\:3001
       \:8d70\:67fb\:524d\:306b\:5fc5\:305a\:7121\:52b9\:5316\:3057\:3066\:6700\:65b0\:306e\:30bb\:30eb\:4e00\:89a7\:3092\:8aad\:3080\:3002 *)
    Quiet@Check[NBAccess`NBInvalidateCellsCache[nb], Null];
    n = Quiet@Check[NBAccess`NBCellCount[nb], 0];
    If[! IntegerQ[n] || n <= 0, Return[{}]];
    Do[
      Module[{style = Quiet@Check[NBAccess`NBCellStyle[nb, i], ""]},
        Which[
          (* ClaudeInput: ClaudeEval prompt cells -- their outputs must be
             scannable too (agenda/mail views reached via natural prompts) *)
          MemberQ[{"Input", "Code", "ClaudeInput"}, style],
            lastIn = i;
            lastInText = Quiet@Check[NBAccess`NBCellReadInputText[nb, i], ""],
          style === "Output" && lastIn > 0 && StringQ[lastInText] &&
            ! iSVMailCellTaggedQ[nb, i] &&
            AnyTrue[iSVConfidentialViewSpecs[], First[#][lastInText] &],
            Module[{pls, pl},
              (* \:8907\:6570 spec \:304c\:540c\:4e00\:30bb\:30eb\:306b\:5408\:81f4\:3059\:308b\:5834\:5408 (\:30e1\:30fc\:30eb+Eagle \:6df7\:5728\:7b49) \:306f\:6700\:5927\:3092\:63a1\:308b *)
              pls = (Quiet@Check[Last[#][lastInText], 1.0] &) /@
                Select[iSVConfidentialViewSpecs[], First[#][lastInText] &];
              pl = If[pls =!= {} && AllTrue[pls, NumericQ], Max[pls], 1.0];
              (* \:6700\:5927PL < 0.5 (\:516c\:958b\:30e1\:30fc\:30eb / \:5168\:30bd\:30fc\:30b9NB\:304c Public \:306a Todo) \:306f\:30de\:30fc\:30af\:3057\:306a\:3044\:3002
                 0.5 \:3061\:3087\:3046\:3069\:306f\:5b89\:5168\:5074\:3067\:30de\:30fc\:30af\:3059\:308b (\:30e6\:30fc\:30b6\:30fc\:6307\:5b9a: 0.5 \:4ee5\:4e0a=\:6a5f\:5bc6\:3002
                 cloud gate \:306e\:8a31\:53ef\:5883\:754c PL<=0.5 \:3088\:308a\:4fdd\:5b88\:7684) *)
              If[pl >= 0.5,
                Quiet@Check[NBAccess`NBMarkCellConfidential[nb, i, pl], Null];
                AppendTo[marked, <|"Cell" -> i, "PrivacyLevel" -> pl|>]]],
          True, Null]],
      {i, n}];
    marked];
SourceVaultMarkConfidentialViewCells[] :=
  With[{nb = Quiet@Check[EvaluationNotebook[], $Failed]},
    If[Head[nb] === NotebookObject, SourceVaultMarkConfidentialViewCells[nb], {}]];

(* \:5f8c\:65b9\:4e92\:63db\:306e\:5225\:540d (Enable \:30d5\:30c3\:30af\:304c\:547c\:3076\:540d\:524d\:3082\:542b\:3080) *)
SourceVaultMailMarkViewCells[args___] := SourceVaultMarkConfidentialViewCells[args];

(* \[HorizontalLine]\[HorizontalLine] NBMakeContextPacket \:30d5\:30c3\:30af (\:65e2\:5b9a\:3067\:6709\:52b9\:3001\:518d\:5165\:30ac\:30fc\:30c9\:4ed8\:304d\:9ad8\:512a\:5148 DownValue) \[HorizontalLine]\[HorizontalLine]
   \:88c5\:7740\:5224\:5b9a\:306f\:30d5\:30e9\:30b0\:3067\:306a\:304f DownValues \:306e\:69cb\:9020\:691c\:67fb\:3067\:884c\:3046: NBAccess \:3092\:518d\:30ed\:30fc\:30c9\:3059\:308b\:3068
   NBMakeContextPacket \:306e\:5b9a\:7fa9\:3054\:3068\:30d5\:30c3\:30af\:304c\:6d88\:3048\:308b\:305f\:3081\:3001\:30d5\:30e9\:30b0\:983c\:307f\:3060\:3068\:300c\:88c5\:7740\:6e08\:307f\:306e
   \:3064\:3082\:308a\:3067\:5b9f\:306f\:7121\:9632\:5099\:300d\:306b\:306a\:308b\:3002Enable \:306f\:4e0d\:5728\:306a\:3089\:5e38\:306b\:518d\:88c5\:7740\:3059\:308b (\:51aa\:7b49)\:3002 *)
If[! ValueQ[$iSVMailCtxHookInstalled], $iSVMailCtxHookInstalled = False];

iSVMailCtxHookPresentQ[] :=
  AnyTrue[DownValues[NBAccess`NBMakeContextPacket],
    ! FreeQ[#, $iSVMailCtxReentry] &];

SourceVaultMailEnableAutoConfidential[] :=
  (If[! iSVMailCtxHookPresentQ[],
     (* nb_NotebookObject \:306f\:672c\:4f53\:306e nb_ \:3088\:308a\:7279\:5316\:306a\:306e\:3067\:5148\:306b\:8a66\:3055\:308c\:308b\:3002
        $iSVMailCtxReentry \:3067\:672c\:4f53\:547c\:3073\:51fa\:3057\:6642\:306f\:3053\:306e\:898f\:5247\:3092\:7d20\:901a\:308a\:3055\:305b\:308b\:3002 *)
     NBAccess`NBMakeContextPacket[nb_NotebookObject, spec_Association,
         o : OptionsPattern[]] /; ! TrueQ[$iSVMailCtxReentry] :=
       Block[{$iSVMailCtxReentry = True},
         Quiet@Check[SourceVaultMarkConfidentialViewCells[nb], Null];
         NBAccess`NBMakeContextPacket[nb, spec, o]]];
   $iSVMailCtxHookInstalled = True;
   <|"Status" -> "Enabled", "Hook" -> "NBMakeContextPacket"|>);

SourceVaultMailDisableAutoConfidential[] :=
  (DownValues[NBAccess`NBMakeContextPacket] =
     DeleteCases[DownValues[NBAccess`NBMakeContextPacket],
       _?(! FreeQ[#, $iSVMailCtxReentry] &)];
   $iSVMailCtxHookInstalled = False;
   <|"Status" -> "Disabled"|>);

(* \:30ed\:30fc\:30c9\:6642\:306b\:81ea\:52d5\:6709\:52b9\:5316 (\:30e6\:30fc\:30b6\:30fc\:6307\:6458: PL>0.5 \:306e\:30e1\:30fc\:30eb\:3092\:542b\:3080 View \:51fa\:529b\:306f
   ClaudeEval \:306e\:6587\:8108\:69cb\:7bc9\:524d\:306b\:5fc5\:305a\:6a5f\:5bc6\:30de\:30fc\:30af\:3055\:308c\:3066\:3044\:306a\:3051\:308c\:3070\:306a\:3089\:306a\:3044)\:3002
   \:89e3\:9664\:3057\:305f\:3044\:5834\:5408\:306f SourceVaultMailDisableAutoConfidential[]\:3002
   \:30d8\:30c3\:30c9\:30ec\:30b9/\:90e8\:5206\:30ed\:30fc\:30c9\:74b0\:5883\:3067\:306f NBMakeContextPacket \:304c\:547c\:3070\:308c\:306a\:3044\:3060\:3051\:3067\:7121\:5bb3\:3002 *)
SourceVaultMailEnableAutoConfidential[];

(* \:6a5f\:5bc6\:751f\:6210\:30d8\:30c3\:30c9\:767b\:9332: \:300c\:8fd4\:308a\:5024\:304c\:6a5f\:5bc6\:305f\:308a\:5f97\:308b\:300d\:95a2\:6570\:3092 NBAccess \:30ec\:30b8\:30b9\:30c8\:30ea\:3078\:5ba3\:8a00\:3002
   claudecode \:304c (a) LLM \:751f\:6210\:30b3\:30fc\:30c9/\:5fdc\:7b54\:3092\:66f8\:304d\:8fbc\:3093\:3060\:30bb\:30eb\:306e\:81ea\:52d5\:6a5f\:5bc6\:30de\:30fc\:30af\:3001
   (b) CellEpilog \:306e\:4f9d\:5b58\:79d8\:5bc6\:5224\:5b9a (snaps = SourceVaultSearch...[..] \:7b49) \:306b\:4f7f\:3046\:3002
   \:95a2\:6570\:672c\:4f53\:306e\:5909\:66f4\:306f\:4e0d\:8981 (View 3 \:95a2\:6570\:306e\:5b9f PL \:5224\:5b9a self-wrap \:306f\:7cbe\:5bc6\:5c64\:3068\:3057\:3066\:4f75\:5b58)\:3002
   NBAccess full (NBAccess.wl) \:672a\:30ed\:30fc\:30c9\:306e\:90e8\:5206\:74b0\:5883\:3067\:306f skip\:3002 *)
iSVMDRegisterConfidentialHeads[] :=
  Quiet@Check[
    If[Length[DownValues[NBAccess`NBRegisterConfidentialHead]] > 0,
      Scan[NBAccess`NBRegisterConfidentialHead[First[#], Last[#]] &,
        {{"SourceVaultMailGetBody", 1.0},
         {"SourceVaultMailSnapshotDecryptBody", 1.0},
         {"SourceVaultMailComposeReply", 1.0},
         {"SourceVaultMailTranslateBody", 1.0},
         {"SourceVaultSearchMailSnapshots", 0.85},
         {"SourceVaultMailSnapshotGet", 0.85},
         {"SourceVaultMailSnapshotList", 0.85},
         {"SourceVaultMailDerivedPending", 0.85},
         {"SourceVaultMailSummaryRow", 0.85},
         {"SourceVaultMailSearchSummary", 0.85},
         {"SourceVaultMailDataset", 0.85},
         {"SourceVaultMailView", 0.85},
         {"SourceVaultMailAttachments", 0.85},
         (* 2026-07-21 追加: 索引 sidecar 経路が丸ごと抜けていた。
            SourceVaultMailSearchIndex は件名/差出人/宛先/要約を含む生行を返すのに
            機密ヘッド未登録・自己ラップ無しで完全に無防備だった。 *)
         {"SourceVaultMailSearchIndex", 0.85},
         {"SourceVaultMailSearchIndexView", 0.85},
         {"SourceVaultMailIndexGet", 0.85},
         {"SourceVaultMailThreadNotebook", 0.85},
         {"SourceVaultMailShowBody", 1.0}}]];
    Null, Null];
iSVMDRegisterConfidentialHeads[];

(* privacy 契約 (SourceVault_privacy.wl の宣言レジストリ)。
   Class -> "Private" = 私的データを出力に載せる関数。監査 (SourceVaultPrivacyAudit)
   は呼び出しグラフで mail ストアに到達する public 関数がここに載っているかを検査する。
   Exit は正準 exit の種別: "View" = SourceVaultPrivateView (バッジ付き表示)、
   "Result" = 透かしのみ (生データを返すので形を変えない)、"Head" = 機密ヘッド表のみ。
   privacy 層未ロード環境では no-op (弱結合)。 *)
iSVMDRegisterPrivacyContracts[] :=
  Quiet@Check[
    If[Length[DownValues[SourceVault`SourceVaultRegisterPrivacyContract]] > 0,
      Scan[
        SourceVault`SourceVaultRegisterPrivacyContract[First[#],
          <|"Class" -> "Private", "Exit" -> Last[#], "Sources" -> {"mail"},
            "Module" -> "SourceVault_maildb.wl"|>] &,
        {{"SourceVaultSearchMailSnapshots", "Result"},
         {"SourceVaultMailSnapshotGet", "Result"},
         {"SourceVaultMailSnapshotList", "Result"},
         {"SourceVaultMailSearchIndex", "Result"},
         {"SourceVaultMailIndexGet", "Result"},
         {"SourceVaultMailSummaryRow", "Result"},
         {"SourceVaultMailSearchSummary", "Result"},
         {"SourceVaultMailDataset", "Result"},
         {"SourceVaultMailDerivedPending", "Result"},
         {"SourceVaultMailUngroundedDerived", "Result"},
         {"SourceVaultMailDerivedGroundingCheck", "Result"},
         {"SourceVaultMailAttachments", "Result"},
         {"SourceVaultMailView", "View"},
         {"SourceVaultMailSearchIndexView", "View"},
         {"SourceVaultMailGetBody", "Head"},
         {"SourceVaultMailShowBody", "Head"},
         {"SourceVaultMailThreadNotebook", "Head"},
         {"SourceVaultMailSnapshotDecryptBody", "Head"},
         {"SourceVaultMailComposeReply", "Head"},
         {"SourceVaultMailTranslateBody", "Head"}}];
      (* 2026-11-07: numeric floor only (no mail content in the output) *)
      SourceVault`SourceVaultRegisterPrivacyContract["SourceVaultMailRecipientPrivacyFloor",
        <|"Class" -> "Internal", "Module" -> "SourceVault_maildb.wl",
          "NoDataFlow" -> "Reads the caller's snapshot headers and the owner's own addresses to decide personal vs bulk mail; returns only a PrivacyLevel number (0 or $SourceVaultMailPersonalPrivacyFloor), never addresses or text."|>];
      (* 2026-12-15: the name of a mailbox (a setting), nothing of a mail *)
      SourceVault`SourceVaultRegisterPrivacyContract["SourceVaultMailDefaultMBox",
        <|"Class" -> "Internal", "Module" -> "SourceVault_maildb.wl",
          "NoDataFlow" -> "Reads $SourceVaultMailDefaultMBox, the PrimaryMBox field of the owner entity and the names of the registered mail accounts; returns only the name of a mailbox (a configuration key) or Missing, never an address, a credential or anything of a mail."|>]];
    Null, Null];
iSVMDRegisterPrivacyContracts[];

End[];
EndPackage[];
