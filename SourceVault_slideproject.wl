(* ::Package:: *)

(* SourceVault_slideproject.wl -- \:8ad6\:6587\:304b\:3089\:4f5c\:308b\:30b9\:30e9\:30a4\:30c9\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8 (2026-12-25)
   GENERATED from test codes/_slideproject_drafts/SourceVault_slideproject_draft_*.wl by
   test codes/_slideproject_drafts/build.py (edit the drafts, then build; the ASCII file is overwritten).

   \:6240\:6709\:8005\:306e\:4f9d\:983c (2026-12-25): SourceVaultSourcesView \:306a\:3069\:306e\:4e00\:89a7\:306b\:300c\:ff0b \:30b9\:30e9\:30a4\:30c9NB\:300d\:3092\:7f6e\:304d\:3001SlideWorkflow \:306b\:6e96\:62e0\:3057\:305f\:89e3\:8aac\:30b9\:30e9\:30a4\:30c9\:306e
   \:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3092\:8ad6\:6587\:304b\:3089\:4f5c\:308b\:3002\:65e2\:306b\:4f5c\:3063\:305f\:3082\:306e\:306f\:300c\:25b6 \:30b9\:30e9\:30a4\:30c9NB\:300d\:3067\:958b\:304f\:3002\:7ffb\:8a33\:30ce\:30fc\:30c8\:3068\:9055\:3046\:306e\:306f\:6b21\:306e\:70b9:
     - \:4f5c\:308b\:305f\:3073\:306b\:30d5\:30a9\:30eb\:30c0\:3092\:6c7a\:3081\:308b (\:65e2\:5b9a\:306f $onWork \:306e yyyymmdd-\:77ed\:3044\:984c\:540d\:3002\:5834\:6240\:3082\:540d\:524d\:3082\:5909\:3048\:3089\:308c\:308b)
     - \:540c\:3058\:8ad6\:6587\:304b\:3089\:3001\:679a\:6570\:3084\:8074\:304d\:624b\:306e\:9055\:3046\:7248\:3092\:3044\:304f\:3064\:3082\:6301\:3064
     - \:95a2\:9023\:3059\:308b\:8ad6\:6587\:3092\:307e\:3068\:3081\:3066 1 \:3064\:306e\:30b5\:30fc\:30d9\:30a4\:306b\:3059\:308b\:3053\:3068\:304c\:3042\:308b
     - \:8ad6\:6587\:3092\:72ec\:81ea\:306b\:62e1\:5f35\:3057\:305f\:7d50\:679c\:3092\:3001\:8ad6\:6587\:306e\:7d39\:4ecb\:3068\:5408\:308f\:305b\:308b\:3053\:3068\:304c\:3042\:308b
     - \:30ce\:30fc\:30c8\:306f\:3042\:3068\:3067 $onWork \:304b\:3089 $offWork \:3078\:79fb\:3057\:305f\:308a\:3001\:6539\:540d\:3057\:305f\:308a\:3059\:308b

   \:4f5c\:308a\:65b9:
     \:6b63\:672c\:306f\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:81ea\:8eab\:306e\:30d8\:30c3\:30c0 (\:5148\:982d\:306e NotebookStatus \:30bb\:30eb)\:3002
       "Keywords" \:306b "SlideWorkflow" \:304c\:3042\:308b\:30ce\:30fc\:30c8\:304c\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3002
       "NotebookId"   \:30ce\:30fc\:30c8\:3054\:3068\:306e ID (sln-\:2026)\:3002\:79fb\:52d5\:30fb\:6539\:540d\:306e\:8ffd\:8de1\:306b\:4f7f\:3046
       "SlideProject" \:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e ID (slp-\:2026)\:3002\:540c\:3058\:5024\:306e\:30ce\:30fc\:30c8\:306f\:540c\:3058\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:7248
       "Sources"      \:5143\:306e\:8ad6\:6587\:306e\:53c2\:7167 (SourceId \:304b sv://object/eagle-\:2026)
       "Variant" "Audience" "Slides" "Minutes" "Language"  \:7248\:306e\:6761\:4ef6
     \:7d22\:5f15\:306f\:30d8\:30c3\:30c0\:304b\:3089\:4f5c\:308a\:76f4\:305b\:308b\:63a7\:3048\:3002$onWork\:30fb$offWork\:30fb$packageDirectory \:3060\:3051\:3092\:8d70\:67fb\:3057\:3001\:30d1\:30b9\:306f "$onWork/\:2026" \:306e\:5f62\:3067\:6301\:3064\:3002
     \:8d70\:67fb\:306f NBAccess`NBFileHeaderPeek (\:5148\:982d\:3060\:3051\:3092\:8aad\:3080) \:3067\:884c\:3044\:3001\:524d\:3068\:540c\:3058\:30d5\:30a1\:30a4\:30eb\:306f\:8aad\:307e\:306a\:3044\:3002
   \:4fdd\:5b58 (\:3053\:306e PC \:306e\:4e2d\:3060\:3051\:3002\:984c\:540d\:306b\:306f\:975e\:516c\:958b\:306e\:30ce\:30fc\:30c8\:306e\:3082\:306e\:3082\:5165\:308b\:306e\:3067 Dropbox \:5074\:306b\:306f\:7f6e\:304b\:306a\:3044):
     <LOCALAPPDATA>/SourceVault/slideproject/index.json  \:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:63a7\:3048
     <LOCALAPPDATA>/SourceVault/slideproject/seen.wxf    \:305d\:308c\:4ee5\:5916\:306e .nb \:306e\:65e5\:4ed8\:3068\:5927\:304d\:3055 (\:8aad\:307f\:76f4\:3057\:3092\:7701\:304f)
   LLM \:306f SourceVaultSlideProjectSummarize \:3060\:3051\:304c\:3001SourceVaultNotebookSummary \:3092\:901a\:3057\:3066\:547c\:3076\:3002\:6307\:793a\:6587\:306e\:96db\:5f62\:306f Claude Directives/skills/slide-notebook-from-papers/ \:306b\:3042\:308b (rules/02\:3001rules/03)\:3002
   \:4f9d\:5b58 (\:3069\:308c\:3082\:5f31\:7d50\:5408): NBAccess (\:5fc5\:9808\:306f\:8d70\:67fb\:3068\:30d8\:30c3\:30c0\:306e\:66f8\:304d\:8fbc\:307f)\:3001SourceVault_papernb (\:53c2\:7167\:306e\:89e3\:6c7a)\:3001SourceVault_privacy (\:51fa\:53e3)\:3001
   SlideWorkflow (\:9aa8\:7d44\:307f\:306e\:30c7\:30c3\:30ad\:3068\:3001\:30d1\:30ec\:30c3\:30c8\:3067\:4f5c\:308b\:7d4c\:8def)\:3002 *)

BeginPackage["SourceVault`"];

$SourceVaultSlideProjectRoot::usage = "$SourceVaultSlideProjectRoot \:306f\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:7d22\:5f15\:306e\:4fdd\:5b58\:5148 (Automatic = \:3053\:306e PC \:306e LOCALAPPDATA/SourceVault/slideproject)\:3002\:30c6\:30b9\:30c8\:3067\:306f\:9694\:96e2\:30c7\:30a3\:30ec\:30af\:30c8\:30ea\:3092\:4e0e\:3048\:308b\:3002";
$SourceVaultSlideProjectRoots::usage = "$SourceVaultSlideProjectRoots \:306f\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3092\:63a2\:3059\:30d5\:30a9\:30eb\:30c0\:3002Automatic (\:65e2\:5b9a) \:306f {\"$onWork\", \"$offWork\", \"$packageDirectory\"}\:3002\:540d\:524d\:306e\:30ea\:30b9\:30c8\:304b\:3001<|\"$onWork\" -> \:30d1\:30b9, ..|> \:3092\:4e0e\:3048\:3089\:308c\:308b\:3002\:3053\:308c\:4ee5\:5916\:306e\:5834\:6240\:306f\:8d70\:67fb\:3057\:306a\:3044\:3002";
$SourceVaultSlideProjectKeywords::usage = "$SourceVaultSlideProjectKeywords \:306f\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:76ee\:5370\:306b\:3059\:308b\:30d8\:30c3\:30c0\:306e\:30ad\:30fc\:30ef\:30fc\:30c9 (\:65e2\:5b9a {\"SlideWorkflow\"})\:3002";
$SourceVaultSlideProjectOldKeywords::usage = "$SourceVaultSlideProjectOldKeywords \:306f\:3001\:76ee\:5370\:306f\:7121\:3044\:304c\:30b9\:30e9\:30a4\:30c9\:3089\:3057\:3044\:30ce\:30fc\:30c8\:306e\:30ad\:30fc\:30ef\:30fc\:30c9 (\:65e2\:5b9a {\"Slides\"})\:3002\:4e00\:89a7\:3067\:306f \"IncludeSlides\" -> True \:306e\:3068\:304d\:3060\:3051\:51fa\:308b\:3002";
$SourceVaultSlideProjectExclude::usage = "$SourceVaultSlideProjectExclude \:306f\:8d70\:67fb\:304b\:3089\:5916\:3059\:30d1\:30b9\:306e\:6b63\:898f\:8868\:73fe\:306e\:30ea\:30b9\:30c8 (\:63a7\:3048\:306e\:30d5\:30a9\:30eb\:30c0\:3084\:63a7\:3048\:306e\:30d5\:30a1\:30a4\:30eb\:540d)\:3002";
$SourceVaultSlideProjectMaxAge::usage = "$SourceVaultSlideProjectMaxAge \:79d2 (\:65e2\:5b9a 600) \:3088\:308a\:524d\:306e\:8d70\:67fb\:306a\:3089\:3001\:4e00\:89a7\:3092\:51fa\:3059\:3068\:304d\:306b\:8d70\:67fb\:3057\:76f4\:3059\:3002";
$SourceVaultSlideProjectDefaults::usage = "$SourceVaultSlideProjectDefaults \:306f\:4f5c\:6210\:753b\:9762\:306e\:521d\:671f\:5024 <|\"Audience\", \"Slides\", \"Minutes\", \"Language\", \"Launch\"|>\:3002";
$SourceVaultSlideAudiences::usage = "$SourceVaultSlideAudiences \:306f\:4f5c\:6210\:753b\:9762\:3067\:9078\:3079\:308b\:8074\:304d\:624b\:306e\:30ea\:30b9\:30c8\:3002";
$SourceVaultSlideReferenceDecks::usage = "$SourceVaultSlideReferenceDecks \:306f\:69cb\:6210\:306e\:53c2\:8003\:306b\:3059\:308b\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:30d1\:30b9\:306e\:30ea\:30b9\:30c8 (\:65e2\:5b9a {})\:3002\:4f5c\:6210\:753b\:9762\:306e\:521d\:671f\:5024\:306b\:306a\:308b\:3002";
SourceVaultSlideProjectScan::usage = "SourceVaultSlideProjectScan[] \:306f $onWork\:30fb$offWork\:30fb$packageDirectory \:306e .nb \:3092\:8d70\:67fb\:3057\:3001\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:7d22\:5f15\:3092\:66f4\:65b0\:3059\:308b\:3002\:524d\:3068\:540c\:3058\:30d5\:30a1\:30a4\:30eb\:306f\:8aad\:307e\:306a\:3044 (\"Force\" -> True \:3067\:5168\:90e8\:8aad\:307f\:76f4\:3059)\:3002\
\:79fb\:52d5\:30fb\:6539\:540d\:3055\:308c\:305f\:30ce\:30fc\:30c8\:306f\:3001\:30d8\:30c3\:30c0\:306e NotebookId \:304b\:3001\:65e5\:4ed8\:3068\:5927\:304d\:3055\:306e\:4e00\:81f4\:3067\:65b0\:3057\:3044\:5834\:6240\:3078\:3064\:306a\:304e\:76f4\:3059\:3002\:6c7a\:3081\:3089\:308c\:306a\:3044\:3082\:306e\:306f\:30ea\:30f3\:30af\:5207\:308c\:3068\:3057\:3066\:6b8b\:3059 (SourceVaultSlideProjectMissing)\:3002\
\:623b\:308a\:5024\:306f\:4ef6\:6570\:3060\:3051: <|\"Status\", \"Files\", \"Read\", \"Notebooks\", \"Added\", \"Relinked\", \"Missing\", \"Seconds\", \"Roots\"|>\:3002";
SourceVaultSlideNotebooks::usage = "SourceVaultSlideNotebooks[query, opts] \:306f\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:4e00\:89a7 (\:9023\:60f3\:306e\:30ea\:30b9\:30c8\:3002core)\:30021 \:884c = 1 \:30ce\:30fc\:30c8\:3002query \:306f\:7a7a\:767d\:533a\:5207\:308a\:306e\:8a9e (\:984c\:540d\:30fb\:30d5\:30a9\:30eb\:30c0\:30fb\:30ad\:30fc\:30ef\:30fc\:30c9\:30fb\:8074\:304d\:624b\:30fb\:30b5\:30de\:30ea\:30fc\:306e\:90e8\:5206\:4e00\:81f4\:3001\:3059\:3079\:3066\:3092\:542b\:3080\:3082\:306e)\:3002\
\:30aa\:30d7\:30b7\:30e7\:30f3: \"IncludeSlides\" -> False (True \:306a\:3089 Keywords \:304c Slides \:3060\:3051\:306e\:30ce\:30fc\:30c8\:3082)\:3001\"Rescan\" -> Automatic (True / False)\:3001\"Missing\" -> False (True \:306a\:3089\:30ea\:30f3\:30af\:5207\:308c\:3082)\:3002\:8868\:306f SourceVaultSlideProjectsView\:3002";
SourceVaultSlideProjects::usage = "SourceVaultSlideProjects[query, opts] \:306f\:30b9\:30e9\:30a4\:30c9\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:4e00\:89a7 (\:9023\:60f3\:306e\:30ea\:30b9\:30c8\:3002core)\:30021 \:884c = 1 \:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:3067\:3001\"Notebooks\" \:306b\:7248\:306e\:884c\:3092\:6301\:3064\:3002\:30aa\:30d7\:30b7\:30e7\:30f3\:306f SourceVaultSlideNotebooks \:3068\:540c\:3058\:3002";
SourceVaultSlideProjectsView::usage = "SourceVaultSlideProjectsView[query, opts] \:306f\:30b9\:30e9\:30a4\:30c9\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:8868 (View)\:3002\:7248\:3054\:3068\:306b\:958b\:304f\:30dc\:30bf\:30f3\:3001\:7248\:306e\:8ffd\:52a0\:3001\:30d5\:30a9\:30eb\:30c0\:3001\:6307\:793a\:66f8\:306e\:30dc\:30bf\:30f3\:304c\:3064\:304f\:3002\:30ea\:30f3\:30af\:5207\:308c\:304c\:3042\:308c\:3070\:4e0a\:306b\:51fa\:308b\:3002\
\:4e0a\:306e\:691c\:7d22\:6b04\:306f\:3001\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:540d\:30fb\:30b5\:30de\:30ea\:30fc\:30fb\:7248\:306e\:984c\:540d\:30fb\:8074\:304d\:624b\:30fb\:8ad6\:6587\:306e\:984c\:540d\:30fb\:30d5\:30a9\:30eb\:30c0\:540d\:3067\:4e00\:89a7\:306e\:4e2d\:3092\:7d5e\:308b (\:7a7a\:767d\:3067\:533a\:5207\:308b\:3068\:5168\:90e8\:306e\:8a9e\:3092\:542b\:3080\:3082\:306e\:3002query \:3092\:4ed8\:3051\:3066\:547c\:3093\:3060\:3068\:304d\:306f\:3001\:305d\:306e\:7d50\:679c\:306e\:4e2d\:3060\:3051)\:3002[\:5168\:4ef6] \:3067\:623b\:308b\:3002\:30aa\:30d7\:30b7\:30e7\:30f3\:306f SourceVaultSlideNotebooks \:3068\:540c\:3058\:3002";
SourceVaultSlideNotebooksFor::usage = "SourceVaultSlideNotebooksFor[ref] \:306f\:53d6\:308a\:8fbc\:307f\:6e08\:307f\:306e\:8ad6\:6587 ref (SourceId / sv://object/eagle-\:2026) \:3092\:5143\:306b\:3057\:305f\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:4e00\:89a7 (core\:3002\:8d70\:67fb\:306f\:3057\:306a\:3044)\:3002";
SourceVaultOpenSlideNotebook::usage = "SourceVaultOpenSlideNotebook[ref | path | NotebookId] \:306f\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3092\:958b\:304f (FE)\:3002\:8ad6\:6587\:306b\:8907\:6570\:306e\:7248\:304c\:3042\:308c\:3070\:9078\:3076\:7a93\:3092\:51fa\:3059\:3002\:30d5\:30a1\:30a4\:30eb\:304c\:7121\:3051\:308c\:3070\:8d70\:67fb\:3057\:3066\:3064\:306a\:304e\:76f4\:3057\:3001\:6c7a\:3081\:3089\:308c\:306a\:3051\:308c\:3070\:5019\:88dc\:3092\:51fa\:3059\:3002";
SourceVaultSlideNotebookCell::usage = "SourceVaultSlideNotebookCell[ref] \:306f\:4e00\:89a7\:306e\:300c\:30b9\:30e9\:30a4\:30c9NB\:300d\:6b04\:306e\:4e2d\:8eab (\:958b\:304f\:30dc\:30bf\:30f3\:3068\:4f5c\:308b\:30dc\:30bf\:30f3)\:3002SourceVaultSourcesView \:306a\:3069\:304c\:4f7f\:3046\:3002";
SourceVaultMakeSlideNotebook::usage = "SourceVaultMakeSlideNotebook[ref | {ref, ..}, opts] \:306f\:53d6\:308a\:8fbc\:307f\:6e08\:307f\:306e\:8ad6\:6587 (\:8907\:6570\:306a\:3089 1 \:3064\:306e\:30b5\:30fc\:30d9\:30a4) \:306e\:30b9\:30e9\:30a4\:30c9\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:3092\:4f5c\:308b\:3002\:30d5\:30a9\:30eb\:30c0\:3068 refs/\:3001\:30d8\:30c3\:30c0\:30fb\:6307\:793a\:30fb\:30b9\:30c8\:30fc\:30ea\:30fc\:30fb\:6587\:732e\:306e\:5165\:3063\:305f\:30ce\:30fc\:30c8\:3001\:4f5c\:6210\:306e\:6307\:793a\:66f8 (.md) \:3092\:7f6e\:304d\:3001\:7d22\:5f15\:306b\:8f09\:305b\:308b\:3002\:30b9\:30e9\:30a4\:30c9\:306e\:4e2d\:8eab\:306f\:6307\:793a\:66f8\:3092\:8aad\:3093\:3060 Claude Code \:304b SlideWorkflow \:306e\:30d1\:30ec\:30c3\:30c8\:304c\:4f5c\:308b\:3002\
\"Interactive\" -> True \:3067\:4f5c\:6210\:753b\:9762\:3092\:51fa\:3059 (FE)\:3002\:30aa\:30d7\:30b7\:30e7\:30f3: \"Title\"\:3001\"Directory\" ($onWork)\:3001\"FolderName\" (yyyymmdd-\:77ed\:3044\:984c\:540d)\:3001\"Project\" (Automatic = \:65b0\:898f\:3002\:65e2\:5b58\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e ID \:304b\:3001\:305d\:306e\:30ce\:30fc\:30c8\:304b\:30d5\:30a9\:30eb\:30c0\:306e\:30d1\:30b9\:306a\:3089\:3001\:540c\:3058\:30d5\:30a9\:30eb\:30c0\:306b\:5225\:306e\:7248\:3092\:4f5c\:308b)\:3001\"Audience\"\:3001\"Slides\"\:3001\"Minutes\"\:3001\"Language\"\:3001\"Variant\"\:3001\"Eventdate\"\:3001\"Extension\" (\:72ec\:81ea\:306e\:62e1\:5f35\:306e\:8aac\:660e)\:3001\"Materials\" (\:7d20\:6750\:306e\:30d5\:30a1\:30a4\:30eb)\:3001\"Instructions\" (\:8ffd\:52a0\:306e\:6307\:793a)\:3001\"ReferenceDecks\"\:3001\"Keywords\"\:3001\
\"Launch\" -> None | \"ClaudeCode\" | \"Notebook\"\:3002\"ClaudeCode\" \:306f Claude \:30c7\:30b9\:30af\:30c8\:30c3\:30d7\:30a2\:30d7\:30ea\:3092\:6307\:793a\:6587\:5165\:308a\:3067\:958b\:304f (\:9001\:4fe1\:306f\:5229\:7528\:8005)\:3002\:8ad6\:6587\:304b\:7d20\:6750\:306e PrivacyLevel \:304c\:30af\:30e9\:30a6\:30c9\:306e\:4e0a\:9650\:3092\:8d85\:3048\:3066\:3044\:308c\:3070\:3001\:4f55\:3082\:4f5c\:3089\:305a Failure \:3092\:8fd4\:3059\:3002";
SourceVaultSlideProjectLaunch::usage = "SourceVaultSlideProjectLaunch[path | NotebookId, opts] \:306f\:4f5c\:6210\:6e08\:307f\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:6307\:793a\:66f8\:3067\:4f5c\:696d\:3092\:59cb\:3081\:308b\:3002\"Method\" -> \"ClaudeCode\" (\:65e2\:5b9a) | \"Notebook\"\:3002\:516c\:958b\:306e\:5ba3\:8a00\:304c\:7121\:3044\:30ce\:30fc\:30c8\:3092 Claude Code \:306b\:6e21\:3059\:3068\:304d\:306f\:78ba\:8a8d\:3059\:308b (FE \:306e\:7121\:3044\:74b0\:5883\:3067\:306f \"Confirmed\" -> True \:304c\:8981\:308b)\:3002";
SourceVaultSlideProjectRegister::usage = "SourceVaultSlideProjectRegister[path, opts] \:306f\:65e2\:306b\:3042\:308b\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3092\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:4e00\:89a7\:306b\:8f09\:305b\:308b: \:30d8\:30c3\:30c0\:306e Keywords \:306b SlideWorkflow \:3092\:8db3\:3057\:3001NotebookId \:3092\:4ed8\:3051\:308b (\:9589\:3058\:3066\:3044\:308b\:30ce\:30fc\:30c8\:3060\:3051)\:3002\:30aa\:30d7\:30b7\:30e7\:30f3: \"Sources\" -> {ref, ..}\:3001\"Project\" -> Automatic (ID \:304b\:30ce\:30fc\:30c8\:306e\:30d1\:30b9)\:3001\"Variant\"\:3001\"Audience\"\:3001\"Slides\"\:3001\"Title\"\:3002\
SourceVaultSlideProjectRegister[All] \:306f\:3001\:4e00\:89a7\:306b\:8f09\:3063\:3066\:3044\:308b\:306e\:306b NotebookId \:306e\:7121\:3044\:30ce\:30fc\:30c8 (\:30ad\:30fc\:30ef\:30fc\:30c9\:3092\:624b\:3067\:8db3\:3057\:305f\:3082\:306e\:306a\:3069) \:5168\:90e8\:306b ID \:3092\:4ed8\:3051\:308b\:3002\:623b\:308a\:5024\:306f\:4ef6\:6570 <|\"Status\", \"Registered\", \"Open\", \"Failed\"|>\:3002";
SourceVaultSlideProjectSummarize::usage = "SourceVaultSlideProjectSummarize[All | path | NotebookId | \:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e ID, opts] \:306f\:3001\:767a\:8868\:6982\:8981\:306e\:30bb\:30eb (CellTags \"SlideAbstract\") \:304c\:7121\:3044\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:8981\:7d04\:3092 SourceVaultNotebookSummary \:3067\:4f5c\:308a\:3001\:4e00\:89a7\:306e\:300c\:30b5\:30de\:30ea\:30fc\:300d\:306b\:51fa\:3059 (LLM)\:3002\
\:6982\:8981\:306e\:30bb\:30eb\:304c\:3042\:308b\:30ce\:30fc\:30c8\:3068\:3001\:3082\:3046\:8981\:7d04\:304c\:3042\:308b\:30ce\:30fc\:30c8\:306f\:98db\:3070\:3059 (\"Force\" -> True \:306a\:3089\:8981\:7d04\:3092\:4f5c\:308a\:76f4\:3059)\:3002\:307e\:305a\:624b\:5143\:306e LLM \:3092\:4f7f\:3046\:3002\"FallbackToCloud\" -> \"Ask\" (\:65e2\:5b9a) | \"Allow\" | \"Deny\" \:306f\:3001\:516c\:958b\:306e\:5ba3\:8a00\:304c\:3042\:308b\:30ce\:30fc\:30c8\:3060\:3051\:306b\:52b9\:304f\:3002\:623b\:308a\:5024\:306f\:4ef6\:6570 <|\"Status\", \"Made\", \"Skipped\", \"Failed\", \"Reasons\"|>\:3002";
SourceVaultSlideProjectMissing::usage = "SourceVaultSlideProjectMissing[opts] \:306f\:30ea\:30f3\:30af\:5207\:308c (\:7d22\:5f15\:306b\:3042\:308b\:304c\:30d5\:30a1\:30a4\:30eb\:304c\:7121\:3044) \:306e\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3068\:3001\:79fb\:52d5\:30fb\:6539\:540d\:306e\:5019\:88dc\:306e\:4e00\:89a7 (core)\:3002\:5019\:88dc\:306f\:8d70\:67fb\:3059\:308b\:30d5\:30a9\:30eb\:30c0\:306e\:4e2d\:3060\:3051\:3067\:63a2\:3059\:3002\:5404\:884c\:306e \"Candidates\" \:306f <|\"Notebook\", \"Reasons\", \"Score\", \"PrivacyLevel\"|> \:306e\:30ea\:30b9\:30c8 (\:78ba\:304b\:3089\:3057\:3044\:9806)\:3002\"Rescan\" -> True\:3002";
SourceVaultSlideProjectRelink::usage = "SourceVaultSlideProjectRelink[old, new] \:306f\:30ea\:30f3\:30af\:5207\:308c\:306e\:30ce\:30fc\:30c8 old (NotebookId \:304b\:5143\:306e\:30d1\:30b9) \:3092\:3001\:79fb\:52d5\:30fb\:6539\:540d\:3057\:305f\:5148\:306e\:30d5\:30a1\:30a4\:30eb new \:306b\:3064\:306a\:304e\:76f4\:3059\:3002new \:306e\:30d8\:30c3\:30c0\:306b ID \:304c\:7121\:3051\:308c\:3070\:66f8\:304d\:8db3\:3059\:3002new = None \:306a\:3089\:4e00\:89a7\:304b\:3089\:5916\:3059 (\:30d5\:30a1\:30a4\:30eb\:306f\:6d88\:3055\:306a\:3044)\:3002SourceVaultSlideProjectRelink[] \:306f\:5019\:88dc\:3092\:9078\:3076\:7a93\:3092\:51fa\:3059 (FE)\:3002";

Begin["`SlideProjectPrivate`"];

(* ---------------- \:8a2d\:5b9a ---------------- *)
If[! ValueQ[$SourceVaultSlideProjectRoot], $SourceVaultSlideProjectRoot = Automatic];
If[! ValueQ[$SourceVaultSlideProjectRoots], $SourceVaultSlideProjectRoots = Automatic];
If[! ListQ[$SourceVaultSlideProjectKeywords], $SourceVaultSlideProjectKeywords = {"SlideWorkflow"}];
If[! ListQ[$SourceVaultSlideProjectOldKeywords], $SourceVaultSlideProjectOldKeywords = {"Slides"}];
If[! NumberQ[$SourceVaultSlideProjectMaxAge], $SourceVaultSlideProjectMaxAge = 600];
If[! ListQ[$SourceVaultSlideProjectExclude], $SourceVaultSlideProjectExclude = {
  (* \:30d5\:30a9\:30eb\:30c0 *)
  "(?i)(?:^|/)(?:bak|backup|backups|old|orig|\\[exclude\\]|GithubRepositories|Templates|StyleSheets|test codes|_\:63a7\:3048[^/]*)/",
  (* \:30d5\:30a1\:30a4\:30eb\:540d *)
  "(?i) - before[- ]", "(?i)[-_ ]bak(?=[-_ .]|$)", "(?i)_orig(?=[-_ .]|$)", "_\:96db\:5f62", "_\:63a7\:3048", "(?i)conflicted copy", "\:7af6\:5408\:30b3\:30d4\:30fc", "\:306e\:30b3\:30d4\:30fc"}];
If[! AssociationQ[$SourceVaultSlideProjectDefaults], $SourceVaultSlideProjectDefaults = <|
  "Audience" -> "\:5927\:5b66\:7406\:7cfb\:5b66\:90e8\:5352", "Slides" -> 30, "Minutes" -> None, "Language" -> Automatic, "Launch" -> "ClaudeCode"|>];
If[! ListQ[$SourceVaultSlideAudiences], $SourceVaultSlideAudiences = {"\:9ad8\:6821\:751f", "\:5927\:5b66\:6587\:7cfb\:5b66\:90e8\:5352", "\:5927\:5b66\:7406\:7cfb\:5b66\:90e8\:5352", "IT\:30a8\:30f3\:30b8\:30cb\:30a2",
  "\:5927\:5b66\:9662\:751f\:30fb\:96a3\:63a5\:5206\:91ce\:306e\:7814\:7a76\:8005", "\:3053\:306e\:5206\:91ce\:306e\:5c02\:9580\:5bb6"}];
If[! ListQ[$SourceVaultSlideReferenceDecks], $SourceVaultSlideReferenceDecks = {}];
$iSPPackageDir = DirectoryName[$InputFileName];

(* ---------------- \:5c0f\:7269 ---------------- *)
iSPL[ja_String, en_String] := If[$Language === "Japanese", ja, en];
iSPStr[v_] := Which[StringQ[v], v, v === Null || MissingQ[v] || v === None || v === Automatic || FailureQ[v], "", True, ToString[v]];
iSPDef[f_] := Length[DownValues[f]] > 0;
SetAttributes[iSPDef, HoldFirst];
iSPFail[tag_String, msg_String, params_List : {}, extra_Association : <||>] :=
  Failure[tag, Join[<|"MessageTemplate" -> msg, "MessageParameters" -> params|>, extra]];
iSPFailureText[f_Failure] := With[{m = Quiet @ Check[f["Message"], $Failed]}, If[StringQ[m], m, ToString[First[f]]]];
iSPUTCNow[] := DateString[TimeZoneConvert[Now, 0], "ISODateTime"] <> "Z";
iSPNewId[prefix_String] := prefix <> StringTake[StringDelete[CreateUUID[], "-"], 8];
iSPEnsureDir[d_String] := (If[! DirectoryQ[d], Quiet @ Check[CreateDirectory[d, CreateIntermediateDirectories -> True], Null]]; d);
iSPFEQ[] := $FrontEnd =!= Null && TrueQ[$Notebooks];
(* \:51fa\:53e3: \:5024\:306f\:305d\:306e\:307e\:307e\:3001PL \:3092\:8a18\:9332\:3059\:308b (SourceVault_privacy.wl\:3002\:7121\:3051\:308c\:3070\:7d20\:901a\:3057) *)
iSPResult[x_, pl_] := If[iSPDef[SourceVault`SourceVaultPrivateResult], Quiet @ Check[SourceVault`SourceVaultPrivateResult[x, pl], x], x];
iSPView[x_, pl_] := If[iSPDef[SourceVault`SourceVaultPrivateView], Quiet @ Check[SourceVault`SourceVaultPrivateView[x, pl], x], x];
(* \:7a7a\:306e\:30ea\:30b9\:30c8\:306f 0 (Lookup[{}, k, d] \:306f d \:3092\:8fd4\:3059\:306e\:3067 Map \:3067\:5f15\:304f) *)
iSPMaxPL[rows_List] := Max[Prepend[Map[Replace[Lookup[#, "PrivacyLevel", 1.], Except[_?NumericQ] -> 1.] &, Select[rows, AssociationQ]], 0.]];

(* ---------------- \:8d70\:67fb\:3059\:308b\:30d5\:30a9\:30eb\:30c0\:3068\:30d1\:30b9\:306e\:6301\:3061\:65b9 ("$onWork/\:30d5\:30a9\:30eb\:30c0/\:30ce\:30fc\:30c8.nb") ---------------- *)
iSPSlash[s_String] := StringReplace[s, "\\" -> "/"];
iSPAbsName[p_String] := With[{a = Quiet @ AbsoluteFileName[p]}, If[StringQ[a], a, ExpandFileName[p]]];
iSPRootValue[name_String] := Module[{v = Quiet[ToExpression["Global`" <> name]]},
  If[StringQ[v] && DirectoryQ[v], Return[ExpandFileName[v]]];
  v = If[iSPDef[SourceVault`Private`iSVCloudRootValue], Quiet @ Check[SourceVault`Private`iSVCloudRootValue[name], $Failed], $Failed];
  If[StringQ[v] && DirectoryQ[v], ExpandFileName[v], Missing["NoRoot"]]];
iSPRoots[] := With[{r = $SourceVaultSlideProjectRoots},
  Select[Which[
    AssociationQ[r], Map[If[StringQ[#] && DirectoryQ[#], ExpandFileName[#], Missing["NoRoot"]] &, r],
    MatchQ[r, {__String}], AssociationMap[iSPRootValue, r],
    True, AssociationMap[iSPRootValue, {"$onWork", "$offWork", "$packageDirectory"}]], StringQ]];
iSPRootOf[key_String] := First[StringSplit[key, "/", 2], ""];
iSPKeyIn[abs_String, name_String, root_String] := With[{a = iSPSlash[abs], r = StringDelete[iSPSlash[root], "/" .. ~~ EndOfString]},
  If[StringStartsQ[a, r <> "/", IgnoreCase -> True], name <> StringDrop[a, StringLength[r]], Missing["OutsideRoot"]]];
(* \:7d76\:5bfe\:30d1\:30b9 -> \:9375\:3002\:8d70\:67fb\:3059\:308b\:30d5\:30a9\:30eb\:30c0\:306e\:5916\:306f Missing *)
iSPKey[path_String] := Module[{abs = ExpandFileName[path], hits},
  hits = Select[KeyValueMap[{StringLength[#2], iSPKeyIn[abs, #1, #2]} &, iSPRoots[]], StringQ[Last[#]] &];
  If[hits === {}, Missing["OutsideRoot"], Last[Last[SortBy[hits, First]]]]];
iSPAbs[key_String] := Module[{parts = StringSplit[key, "/"], root},
  root = Lookup[iSPRoots[], First[parts, ""], Missing["NoRoot"]];
  If[StringQ[root], FileNameJoin[Prepend[Rest[parts], root]], Missing["NoRoot"]]];
iSPExcludedQ[rel_String] := AnyTrue[Select[$SourceVaultSlideProjectExclude, StringQ], StringContainsQ[rel, RegularExpression[#]] &];

(* 1 \:3064\:306e\:30d5\:30a9\:30eb\:30c0\:306e\:4e0b\:306e .nb: \:5916\:3059\:30d5\:30a9\:30eb\:30c0\:306f\:76f4\:4e0b\:306e\:6bb5\:3067\:5148\:306b\:9664\:304f (\:516c\:958b\:7528\:306e\:5199\:3057\:306e\:5927\:304d\:306a\:6728\:3092\:8fbf\:3089\:306a\:3044) *)
iSPListRoot[name_String, root_String, all_ : False] := Module[{top, dirs, files},
  top = Quiet[FileNames["*", root]];
  If[! ListQ[top], Return[{}]];
  dirs = Select[top, DirectoryQ[#] && (TrueQ[all] && FileNameTake[#] =!= "GithubRepositories" || ! iSPExcludedQ["/" <> FileNameTake[#] <> "/"]) &];
  files = Join[Select[top, StringEndsQ[#, ".nb", IgnoreCase -> True] && ! DirectoryQ[#] &],
    If[dirs === {}, {}, Quiet[FileNames["*.nb", dirs, Infinity]]]];
  Select[Map[{iSPKeyIn[#, name, root], #} &, files], StringQ[First[#]] && (TrueQ[all] || ! iSPExcludedQ[StringDrop[First[#], StringLength[name]]]) &]];
iSPListFiles[all_ : False] := DeleteDuplicatesBy[Join @@ KeyValueMap[iSPListRoot[#1, #2, all] &, iSPRoots[]], ToLowerCase[iSPSlash[Last[#]]] &];
iSPStamp[abs_String] := {Quiet @ Check[Round[UnixTime[FileDate[abs, "Modification"]]], 0], Quiet @ Check[FileByteCount[abs], 0]};

(* ---------------- \:4fdd\:5b58 ---------------- *)
iSPLocalBase[] := With[{la = Quiet[Environment["LOCALAPPDATA"]]}, If[StringQ[la] && la =!= "", la, $TemporaryDirectory]];
iSPIndexDir[] := With[{o = $SourceVaultSlideProjectRoot},
  If[StringQ[o] && o =!= "", o, FileNameJoin[{iSPLocalBase[], "SourceVault", "slideproject"}]]];
iSPIndexFile[] := FileNameJoin[{iSPIndexDir[], "index.json"}];
iSPSeenFile[] := FileNameJoin[{iSPIndexDir[], "seen.wxf"}];

iSPWriteBytes[path_String, ba_ByteArray] := Module[{tmp = path <> ".tmp" <> ToString[$ProcessID], ok = False},
  iSPEnsureDir[DirectoryName[path]];
  Do[ok = TrueQ @ Quiet @ Check[Module[{s = OpenWrite[tmp, BinaryFormat -> True]},
        If[Head[s] =!= OutputStream, Return[False, Module]];
        WithCleanup[BinaryWrite[s, ba], Quiet[Close[s]]];
        RenameFile[tmp, path, OverwriteTarget -> True]; True], False];
    If[ok, Break[]]; Pause[0.05], {5}];
  If[! ok, Quiet[DeleteFile[tmp]]];
  If[ok, path, $Failed]];

(* \:7d22\:5f15: \:4e00\:89a7\:306e 1 \:884c\:3054\:3068\:306b\:8aad\:3080\:306e\:3067\:3001\:30d5\:30a1\:30a4\:30eb\:306e\:65e5\:4ed8\:3067\:63a7\:3048\:308b *)
$iSPIndexCache = None;
iSPIndexStamp[] := With[{f = iSPIndexFile[]}, {f, If[FileExistsQ[f], Quiet @ Check[{FileDate[f, "Modification"], FileByteCount[f]}, None], None]}];
iSPReadIndex[] := Module[{stamp = iSPIndexStamp[], ba, raw = $Failed},
  If[ListQ[$iSPIndexCache] && First[$iSPIndexCache] === stamp, Return[$iSPIndexCache[[2]]]];
  If[Last[stamp] === None, $iSPIndexCache = {stamp, <||>}; Return[<||>]];
  Do[ba = Quiet @ Check[ReadByteArray[First[stamp]], $Failed];
    If[ByteArrayQ[ba], raw = Quiet @ Check[ImportByteArray[ba, "RawJSON"], $Failed]];
    If[AssociationQ[raw], Break[]]; Pause[0.05], {5}];
  (* \:8aad\:3081\:306a\:3044\:3068\:304d\:306f\:7a7a\:3068\:3057\:3066\:6271\:3046\:304c\:3001\:63a7\:3048\:306a\:3044 (\:6b21\:306b\:8aad\:307f\:76f4\:3059)\:3002\:8d70\:67fb\:306f\:58ca\:308c\:305f\:63a7\:3048\:3092\:8107\:3078\:9000\:3051\:3066\:304b\:3089\:4f5c\:308a\:76f4\:3059 (iSPSetAsideBroken) *)
  If[! AssociationQ[raw], $iSPIndexCache = None; Return[<||>]];
  raw = Select[Lookup[raw, "Notebooks", <||>], AssociationQ];
  $iSPIndexCache = {stamp, raw}; raw];
iSPSetAsideBroken[] := If[iSPReadIndex[] === <||> && $iSPIndexCache === None && FileExistsQ[iSPIndexFile[]],
  Quiet @ Check[RenameFile[iSPIndexFile[], iSPIndexFile[] <> ".broken-" <> DateString[{"Year", "Month", "Day", "Hour", "Minute", "Second"}]], Null]];
iSPWriteIndex[entries_Association] := Module[{ba, ok},
  If[entries === iSPReadIndex[] && FileExistsQ[iSPIndexFile[]], Return[iSPIndexFile[]]];
  ba = Quiet @ Check[ExportByteArray[<|"Version" -> 1, "UpdatedAtUTC" -> iSPUTCNow[], "Notebooks" -> KeySort[entries]|>, "RawJSON"], $Failed];
  $iSPIndexCache = None; $iSPRefMap = None;
  If[! ByteArrayQ[ba], $Failed, iSPWriteBytes[iSPIndexFile[], ba]]];

$iSPSeen = None;
iSPSeenLoad[] := If[MatchQ[$iSPSeen, {iSPSeenFile[], _Association}], Last[$iSPSeen],
  With[{r = If[FileExistsQ[iSPSeenFile[]], Quiet[Import[iSPSeenFile[], "WXF"]], <||>]},
    $iSPSeen = {iSPSeenFile[], If[AssociationQ[r], r, <||>]}; Last[$iSPSeen]]];
iSPSeenSave[s_Association] := If[s =!= iSPSeenLoad[],
  $iSPSeen = {iSPSeenFile[], s};
  With[{ba = Quiet @ Check[BinarySerialize[s], $Failed]}, If[ByteArrayQ[ba], iSPWriteBytes[iSPSeenFile[], ba]]]];

(* ---------------- 1 \:3064\:306e\:30ce\:30fc\:30c8\:3092\:8aad\:3080 ---------------- *)
iSPDateString[v_, base_] := Which[
  DateObjectQ[v], Quiet @ Check[DateString[v, "ISODate"], ""],
  Head[v] === Quantity, Quiet @ Check[DateString[DatePlus[base, v], "ISODate"], ""],
  StringQ[v], StringTake[v, UpTo[10]], True, ""];
iSPNum[v_] := Which[NumberQ[v], v, StringQ[v] && StringMatchQ[StringTrim[v], NumberString], ToExpression[StringTrim[v]], True, Null];
iSPStrings[v_] := Select[Flatten[{v}], StringQ[#] && StringTrim[#] =!= "" &];
(* \:53c2\:7167\:306e\:8868\:8a18\:3092\:305d\:308d\:3048\:308b (Eagle \:306f\:6b63\:6e96 URI) *)
iSPCanon[ref_String] := With[{r = StringTrim[ref]},
  If[StringStartsQ[r, "eagle:", IgnoreCase -> True], "sv://object/eagle-" <> StringDrop[r, 6], r]];

iSPTier[kw_List] := Which[IntersectingQ[kw, $SourceVaultSlideProjectKeywords], "Project",
  IntersectingQ[kw, $SourceVaultSlideProjectOldKeywords], "Slides", True, None];
$iSPLevel = <|"AccessLevel" -> 1.|>;   (* \:6240\:6709\:8005\:306e\:30ab\:30fc\:30cd\:30eb\:306e\:4e2d\:306e\:7d22\:5f15\:3002\:884c\:3054\:3068\:306e PL \:3092\:6301\:3061\:3001\:51fa\:53e3\:3067\:8a18\:9332\:3059\:308b *)
(* \:7d22\:5f15\:306e 1 \:4ef6 | None (\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3067\:306f\:306a\:3044) | $Failed (\:8aad\:3081\:306a\:3044) *)
iSPRead[abs_String, stamp_List] := Module[{p, h, kw, tier, c, base, n},
  p = NBAccess`NBFileHeaderPeek[abs, NBAccess`PrivacySpec -> $iSPLevel];
  If[! AssociationQ[p] || p["Status"] =!= "OK", Return[$Failed]];
  h = p["Header"];
  If[! AssociationQ[h], Return[None]];
  kw = iSPStrings[Lookup[h, "Keywords", {}]];
  tier = iSPTier[kw];
  If[tier === None, Return[None]];
  c = Lookup[NBAccess`NBFileHeaderPeek[abs, NBAccess`PrivacySpec -> $iSPLevel,
    "CountStyles" -> {"SlideShowNavigationBar"}, "UntilTag" -> "SlideDeckEnd"], "StyleCounts", <||>];
  n = If[AssociationQ[c], Max[0, Lookup[c, "SlideShowNavigationBar", 0] - If[TrueQ[Lookup[c, "UntilTagFound", False]], 1, 0]], 0];
  base = Quiet @ Check[DateObject[FromUnixTime[First[stamp]]], Now];
  <|"MTime" -> First[stamp], "Size" -> Last[stamp], "Tier" -> tier,
    "NotebookId" -> iSPStr[Lookup[h, "NotebookId", ""]], "SlideProject" -> iSPStr[Lookup[h, "SlideProject", ""]],
    "Title" -> iSPStr[Lookup[h, "Title", ""]], "Keywords" -> kw, "Status" -> iSPStr[Lookup[h, "Status", ""]],
    "Deadline" -> iSPDateString[Lookup[h, "Deadline", None], base],
    "Eventdate" -> iSPDateString[Lookup[h, "Eventdate", Lookup[h, "EventDate", None]], base],
    "NextReview" -> iSPDateString[Lookup[h, "NextReview", None], base],
    "Sources" -> DeleteDuplicates[iSPCanon /@ iSPStrings[Lookup[h, "Sources", {}]]],
    "Variant" -> iSPStr[Lookup[h, "Variant", ""]], "Audience" -> iSPStr[Lookup[h, "Audience", ""]],
    "Slides" -> iSPNum[Lookup[h, "Slides", Null]], "Minutes" -> iSPNum[Lookup[h, "Minutes", Null]],
    "Language" -> iSPStr[Lookup[h, "Language", ""]], "SlideCount" -> n,
    "PL" -> With[{l = Lookup[p, "PrivacyLevel", 1.]}, If[NumericQ[l], N[l], 1.]],
    "CloudPublishable" -> Replace[Lookup[p, "CloudPublishable", Null], Except[True | False] -> Null]|>];

(* ---------------- \:8d70\:67fb ----------------
   \:524d\:3068\:540c\:3058\:65e5\:4ed8\:30fb\:5927\:304d\:3055\:306e\:30d5\:30a1\:30a4\:30eb\:306f\:8aad\:307e\:306a\:3044\:3002\:3053\:306ePC\:306b\:7121\:3044\:30d5\:30a9\:30eb\:30c0 ($offWork \:306e\:7121\:3044 PC \:306a\:3069) \:306e\:884c\:306f\:89e6\:3089\:306a\:3044\:3002
   \:7121\:304f\:306a\:3063\:305f\:30d5\:30a1\:30a4\:30eb\:306f iSPReconcile \:304c\:79fb\:52d5\:5148\:306b\:3064\:306a\:3050\:304b\:3001\:30ea\:30f3\:30af\:5207\:308c\:3068\:3057\:3066\:6b8b\:3059\:3002 *)
(* \:30d5\:30a1\:30a4\:30eb\:304b\:3089\:306f\:8aad\:3081\:306a\:3044\:9805\:76ee\:3092\:5f15\:304d\:7d99\:3050: \:63a7\:3048\:306e\:5834\:6240\:306b\:3064\:306a\:3044\:3060\:5370\:3001\:8981\:7d04\:3092\:4f5c\:3063\:305f\:3068\:304d\:306e\:5834\:6240 *)
iSPCarry[rec_Association, prev_] := If[AssociationQ[prev], Join[rec, KeyTake[prev, {"Kept", "SummaryOf"}]], rec];
$iSPLastScan = None;
iSPScanKey[] := {iSPIndexFile[], iSPRoots[]};
Options[SourceVaultSlideProjectScan] = {"Force" -> False};
SourceVaultSlideProjectScan[OptionsPattern[]] := Module[
  {t0 = AbsoluteTime[], roots = iSPRoots[], force = TrueQ[OptionValue["Force"]], old, seen, seenNew = <||>, files, now = <||>, new = {}, read = 0, failed = 0, rec},
  If[! iSPDef[NBAccess`NBFileHeaderPeek],
    Return[iSPFail["NBAccessRequired", "NBAccess`NBFileHeaderPeek is not available; reload NBAccess.wl"]]];
  If[roots === <||>, Return[iSPFail["NoFolders", iSPL["\:8d70\:67fb\:3059\:308b\:30d5\:30a9\:30eb\:30c0\:304c\:3042\:308a\:307e\:305b\:3093 ($onWork\:30fb$offWork\:30fb$packageDirectory)", "none of the folders to scan exists ($onWork, $offWork, $packageDirectory)"]]]];
  iSPSetAsideBroken[];
  old = iSPReadIndex[]; seen = If[force, <||>, iSPSeenLoad[]];
  (* "Kept" = \:63a7\:3048\:306e\:30d5\:30a9\:30eb\:30c0\:306a\:3069\:666e\:6bb5\:306f\:5916\:3059\:5834\:6240\:3078\:3001\:5229\:7528\:8005\:304c\:3064\:306a\:304e\:76f4\:3057\:305f\:30ce\:30fc\:30c8 *)
  files = DeleteDuplicatesBy[Join[iSPListFiles[],
    Select[{#, iSPAbs[#]} & /@ Keys[Select[old, TrueQ[Lookup[#, "Kept", False]] &]], StringQ[Last[#]] && FileExistsQ[Last[#]] &]], First];
  Scan[Function[f, Module[{key = f[[1]], abs = f[[2]], st, prev},
      st = iSPStamp[abs]; prev = Lookup[old, key, None];
      Which[
        ! force && AssociationQ[prev] && {prev["MTime"], prev["Size"]} === st, now[key] = KeyDrop[prev, {"MissingSince", "Why"}],
        ! force && Lookup[seen, key, None] === st, seenNew[key] = st,
        True,
          read++; rec = iSPRead[abs, st];
          Which[
            AssociationQ[rec], now[key] = iSPCarry[rec, prev];
              If[! AssociationQ[prev], AppendTo[new, key]],
            rec === None, seenNew[key] = st,
            (* \:8aad\:3081\:306a\:3044\:3068\:304d\:306f\:524d\:306e\:63a7\:3048\:3092\:6b8b\:3057\:3001\:6b21\:306e\:8d70\:67fb\:3067\:8aad\:307f\:76f4\:3059 *)
            True, failed++; If[AssociationQ[prev], now[key] = prev]]]]], files];
  iSPSeenSave[seenNew];
  With[{r = iSPReconcile[old, now, new, Keys[roots], files]},
    iSPWriteIndex[r["Entries"]];
    $iSPLastScan = {iSPScanKey[], AbsoluteTime[]};
    <|"Status" -> "OK", "Files" -> Length[files], "Read" -> read, "Failed" -> failed,
      "Notebooks" -> Count[r["Entries"], e_ /; e["Tier"] === "Project" && ! KeyExistsQ[e, "MissingSince"]],
      "SlidesOnly" -> Count[r["Entries"], e_ /; e["Tier"] === "Slides"],
      "Added" -> Length[new] - r["Relinked"], "Relinked" -> r["Relinked"], "Missing" -> r["Missing"],
      "Seconds" -> Round[AbsoluteTime[] - t0, 0.1], "Roots" -> Keys[roots]|>]];
iSPEnsureFresh[how_] := Which[
  how === False, Null,
  how === True, SourceVaultSlideProjectScan[],
  ! MatchQ[$iSPLastScan, {_, _?NumberQ}] || First[$iSPLastScan] =!= iSPScanKey[] || AbsoluteTime[] - Last[$iSPLastScan] > $SourceVaultSlideProjectMaxAge,
    SourceVaultSlideProjectScan[],
  True, Null];
(* 1 \:3064\:306e\:30d5\:30a1\:30a4\:30eb\:3060\:3051\:3092\:7d22\:5f15\:306b\:53cd\:6620\:3059\:308b (\:4f5c\:3063\:305f\:30fb\:767b\:9332\:3057\:305f\:30fb\:3064\:306a\:304e\:76f4\:3057\:305f\:76f4\:5f8c) *)
iSPTouch[path_String] := Module[{abs = iSPAbsName[path], key, rec},
  key = iSPKey[abs];
  If[! StringQ[key], Return[iSPOutside[abs]]];
  rec = iSPRead[abs, iSPStamp[abs]];
  If[! AssociationQ[rec], Return[iSPFail["NotASlideNotebook", iSPL["`1` \:306e\:30d8\:30c3\:30c0\:306b\:30b9\:30e9\:30a4\:30c9\:306e\:76ee\:5370\:304c\:3042\:308a\:307e\:305b\:3093", "the header of `1` does not mark a slide notebook"], {abs}]]];
  rec = iSPCarry[rec, Lookup[iSPReadIndex[], key, None]];
  iSPWriteIndex[Append[iSPReadIndex[], key -> rec]];
  rec];

(* ---------------- \:79fb\:52d5\:30fb\:6539\:540d\:306e\:8ffd\:8de1 (\:6240\:6709\:8005 2026-12-25: $onWork \:304b\:3089 $offWork \:3078\:79fb\:3057\:305f\:308a\:3001\:540d\:524d\:3092\:5909\:3048\:305f\:308a\:3059\:308b) ----------------
   \:8d70\:67fb\:306e\:305f\:3073\:306b\:3001\:7d22\:5f15\:306b\:3042\:3063\:3066\:4eca\:306f\:7121\:3044\:30ce\:30fc\:30c8\:3092\:6b21\:306e\:9806\:3067\:6c7a\:3081\:308b:
     1. \:540c\:3058 NotebookId \:306e\:30ce\:30fc\:30c8\:304c\:3042\:308b           -> \:305d\:3053\:3078\:79fb\:3063\:305f\:3068\:307f\:306a\:3059 (\:81ea\:52d5)
     2. ID \:304c\:7121\:304f\:3001\:65e5\:4ed8\:3068\:5927\:304d\:3055\:304c\:540c\:3058\:65b0\:3057\:3044\:30ce\:30fc\:30c8\:304c\:3061\:3087\:3046\:3069 1 \:3064 -> \:305d\:3053\:3078\:79fb\:3063\:305f\:3068\:307f\:306a\:3059 (\:81ea\:52d5)
     3. \:3069\:3061\:3089\:3067\:3082\:306a\:3044                             -> \:30ea\:30f3\:30af\:5207\:308c\:3068\:3057\:3066\:6b8b\:3057\:3001\:5019\:88dc\:3092\:5229\:7528\:8005\:306b\:9078\:3093\:3067\:3082\:3089\:3046
   \:30d8\:30c3\:30c0\:306b\:76ee\:5370\:306e\:7121\:3044\:53e4\:3044\:30b9\:30e9\:30a4\:30c9 (Tier "Slides") \:306f\:3001\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:3064\:306a\:304c\:308a\:3092\:6301\:305f\:306a\:3044\:306e\:3067 3 \:3067\:306f\:6b8b\:3055\:306a\:3044\:3002
   \:63a2\:3059\:306e\:306f\:8d70\:67fb\:3059\:308b\:30d5\:30a9\:30eb\:30c0\:306e\:4e2d\:3060\:3051\:3002\:3053\:306e PC \:306b\:7121\:3044\:30d5\:30a9\:30eb\:30c0 ($offWork \:304c\:7121\:3044\:306a\:3069) \:306e\:30ce\:30fc\:30c8\:306f\:3001\:30ea\:30f3\:30af\:5207\:308c\:3068\:306f\:307f\:306a\:3055\:306a\:3044\:3002 *)
iSPAvailableQ[key_String] := KeyExistsQ[iSPRoots[], iSPRootOf[key]];
iSPMissingQ[e_Association] := KeyExistsQ[e, "MissingSince"];

iSPReconcile[old_Association, now_Association, new_List, rootNames_List, files_List] := Module[
  {entries = now, gone, relinked = 0, missing = 0, byId, carry, taken = {}, scanned = AssociationMap[True &, files[[All, 1]]]},
  gone = Select[Keys[old], ! KeyExistsQ[now, #] &];
  (* \:8981\:7d04\:306e\:8a18\:9332\:306f\:5143\:306e\:5834\:6240\:306e\:540d\:524d\:3067\:6b8b\:3063\:3066\:3044\:308b\:306e\:3067\:3001\:79fb\:3063\:305f\:5148\:306e\:884c\:306b\:5143\:306e\:5834\:6240\:3092\:66f8\:3044\:3066\:304a\:304f *)
  carry = Function[{from, to}, If[! KeyExistsQ[old, to], entries[to] = Join[entries[to], <|"SummaryOf" -> Lookup[old[from], "SummaryOf", from]|>]]];
  byId = GroupBy[Select[Normal[now], #[[2, "NotebookId"]] =!= "" &], #[[2, "NotebookId"]] &, #[[All, 1]] &];
  Scan[Function[key, Module[{e = old[key], hit, abs, onDisk, mark},
      abs = iSPAbs[key]; onDisk = StringQ[abs] && FileExistsQ[abs];
      mark = Function[why, missing++;
        entries[key] = Join[e, <|"MissingSince" -> Lookup[e, "MissingSince", iSPUTCNow[]], "Why" -> why|>]];
      Which[
        ! MemberQ[rootNames, iSPRootOf[key]], entries[key] = e,
        (* 1. \:540c\:3058 ID *)
        e["NotebookId"] =!= "" && KeyExistsQ[byId, e["NotebookId"]], relinked++; Scan[carry[key, #] &, byId[e["NotebookId"]]],
        (* \:30d5\:30a1\:30a4\:30eb\:306f\:3042\:308b\:306e\:306b\:8f09\:3089\:306a\:3044: \:5916\:3059\:5834\:6240\:306e\:8a2d\:5b9a\:304c\:5909\:308f\:3063\:305f\:304b\:3001\:30d8\:30c3\:30c0\:306e\:76ee\:5370\:304c\:6d88\:3048\:305f (\:4f5c\:308a\:76f4\:3057\:306a\:3069) *)
        onDisk && (e["Tier"] =!= "Project" || ! KeyExistsQ[scanned, key]), Null,
        onDisk, mark["HeaderLost"],
        (* 2. ID \:304c\:7121\:304f\:3001\:65e5\:4ed8\:3068\:5927\:304d\:3055\:304c\:540c\:3058 *)
        e["NotebookId"] === "" && Length[hit = Select[Complement[new, taken],
            {now[#]["MTime"], now[#]["Size"]} === {e["MTime"], e["Size"]} && now[#]["NotebookId"] === "" &]] === 1,
          AppendTo[taken, First[hit]]; relinked++; carry[key, First[hit]],
        e["Tier"] =!= "Project", Null,
        (* 3. \:5229\:7528\:8005\:306b\:9078\:3093\:3067\:3082\:3089\:3046 *)
        True, mark["FileMissing"]]]], gone];
  <|"Entries" -> entries, "Relinked" -> relinked, "Missing" -> missing|>];

(* \:5019\:88dc\:306e\:70b9\:6570\:3002\:30d8\:30c3\:30c0\:3092\:8aad\:3080\:306e\:306f\:540d\:524d\:30fb\:5927\:304d\:3055\:30fb\:5834\:6240\:306e\:3069\:308c\:304b\:304c\:4f3c\:3066\:3044\:308b\:30d5\:30a1\:30a4\:30eb\:3060\:3051 (\:5148\:982d\:306e\:6570\:767e KB) *)
iSPNameNorm[s_String] := StringDelete[ToLowerCase[Quiet @ Check[CharacterNormalize[s, "NFKC"], s]], WhitespaceCharacter | "_" | "-" | "(" | ")" | "." | "\:30fb"];
iSPSimilar[a_String, b_String] := Module[{x = iSPNameNorm[a], y = iSPNameNorm[b], bx, by},
  Which[x === "" || y === "", 0., x === y, 1.,
    True, bx = Partition[Characters[x], 2, 1]; by = Partition[Characters[y], 2, 1];
      If[bx === {} || by === {}, 0., N[2 Length[Intersection[bx, by]]/(Length[Union[bx]] + Length[Union[by]])]]]];
$iSPMaxHeaderReads = 120;
(* \:76ee\:5370\:306e\:7121\:3044\:30ce\:30fc\:30c8\:3067\:3082\:3001\:30d8\:30c3\:30c0\:304c\:3042\:308c\:3070\:6bd4\:3079\:308b\:9805\:76ee\:3060\:3051\:8fd4\:3059 *)
iSPPeekAny[abs_String] := Module[{p, h},
  p = Quiet @ Check[NBAccess`NBFileHeaderPeek[abs, NBAccess`PrivacySpec -> $iSPLevel], $Failed];
  h = If[AssociationQ[p], Lookup[p, "Header", None], None];
  If[AssociationQ[h], <|"NotebookId" -> iSPStr[Lookup[h, "NotebookId", ""]], "SlideProject" -> iSPStr[Lookup[h, "SlideProject", ""]],
    "Sources" -> iSPCanon /@ iSPStrings[Lookup[h, "Sources", {}]], "Title" -> iSPStr[Lookup[h, "Title", ""]]|>, <||>]];
(* files = {{\:9375, \:7d76\:5bfe\:30d1\:30b9, {\:65e5\:4ed8, \:5927\:304d\:3055}}, ..}\:3002\:540c\:3058\:30d5\:30a1\:30a4\:30eb\:306e\:30d8\:30c3\:30c0\:306f 1 \:56de\:306e\:4e00\:89a7\:306e\:4e2d\:3067 1 \:5ea6\:3060\:3051\:8aad\:3080 *)
$iSPPeekMemo = None;
iSPCandidates[key_String, e_Association, files_List, index_Association] := Module[
  {name = FileBaseName[Last[StringSplit[key, "/"]]], parts = Most[Rest[StringSplit[key, "/"]]], pre, scored},
  pre = Map[Function[f, Module[{k = f[[1]], abs = f[[2]], st = f[[3]], fparts, r = {}, s = 0, sim},
      fparts = Most[Rest[StringSplit[k, "/"]]];
      Which[st === {e["MTime"], e["Size"]}, s += 80; AppendTo[r, "SameFile"],
        Last[st] === e["Size"] && e["Size"] > 2000, s += 30; AppendTo[r, "SameSize"]];
      sim = iSPSimilar[name, FileBaseName[abs]];
      Which[sim === 1., s += 40; AppendTo[r, "SameName"], sim >= 0.5, s += Round[25 sim]; AppendTo[r, "SimilarName"]];
      Which[parts =!= {} && fparts === parts, s += 25; AppendTo[r, "SameFolder"],
        parts =!= {} && fparts =!= {} && iSPSimilar[Last[parts], Last[fparts]] >= 0.8, s += 20; AppendTo[r, "SameFolder"]];
      {k, abs, s, r, sim, First[st]}]], files];
  (* \:70b9\:306e\:7121\:3044\:30d5\:30a1\:30a4\:30eb\:3082\:3001\:540d\:524d\:306e\:8fd1\:3055\:3068\:65b0\:3057\:3055\:306e\:9806\:3067\:4e0a\:9650\:307e\:3067\:30d8\:30c3\:30c0\:3092\:898b\:308b (\:540d\:524d\:3082\:4e2d\:8eab\:3082\:5909\:308f\:3063\:305f\:3082\:306e\:306f\:984c\:540d\:304b\:8ad6\:6587\:3067\:5206\:304b\:308b) *)
  pre = Take[ReverseSortBy[pre, {#[[3]], If[KeyExistsQ[index, #[[1]]], 1, 0], #[[5]], #[[6]]} &], UpTo[$iSPMaxHeaderReads]];
  scored = Map[Function[c, Module[{h = Lookup[index, c[[1]], None], s = c[[3]], r = c[[4]]},
      If[! AssociationQ[h], h = If[AssociationQ[$iSPPeekMemo], Lookup[$iSPPeekMemo, c[[1]], $iSPPeekMemo[c[[1]]] = iSPPeekAny[c[[2]]]], iSPPeekAny[c[[2]]]]];
      If[e["NotebookId"] =!= "" && Lookup[h, "NotebookId", ""] =!= "" && h["NotebookId"] =!= e["NotebookId"], Nothing, (* \:5225\:306e\:30ce\:30fc\:30c8 *)
        If[e["NotebookId"] =!= "" && Lookup[h, "NotebookId", ""] === e["NotebookId"], s += 100; PrependTo[r, "SameId"]];
        If[e["SlideProject"] =!= "" && Lookup[h, "SlideProject", ""] === e["SlideProject"], s += 40; AppendTo[r, "SameProject"]];
        If[e["Sources"] =!= {} && IntersectingQ[Lookup[h, "Sources", {}], e["Sources"]], s += 30; AppendTo[r, "SameSources"]];
        If[e["Title"] =!= "" && Lookup[h, "Title", ""] === e["Title"], s += 30; AppendTo[r, "SameTitle"]];
        <|"Notebook" -> c[[2]], "Path" -> c[[1]], "Reasons" -> r, "Score" -> s|>]]], pre];
  Take[ReverseSortBy[Select[scored, #["Score"] >= 30 &], #["Score"] &], UpTo[5]]];
iSPReasonText[r_String] := Switch[r,
  "SameId", iSPL["\:540c\:3058\:30ce\:30fc\:30c8\:306e ID", "same notebook id"], "SameFile", iSPL["\:65e5\:4ed8\:3068\:5927\:304d\:3055\:304c\:540c\:3058", "same date and size"],
  "SameSize", iSPL["\:5927\:304d\:3055\:304c\:540c\:3058", "same size"], "SameName", iSPL["\:540d\:524d\:304c\:540c\:3058", "same name"], "SimilarName", iSPL["\:540d\:524d\:304c\:4f3c\:3066\:3044\:308b", "similar name"],
  "SameFolder", iSPL["\:30d5\:30a9\:30eb\:30c0\:540d\:304c\:540c\:3058", "same folder name"], "SameProject", iSPL["\:540c\:3058\:30d7\:30ed\:30b8\:30a7\:30af\:30c8", "same project"],
  "SameSources", iSPL["\:540c\:3058\:8ad6\:6587", "same papers"], "SameTitle", iSPL["\:984c\:540d\:304c\:540c\:3058", "same title"],
  "SamePlace", iSPL["\:5143\:306e\:5834\:6240\:306b\:3042\:308b\:304c\:3001\:30d8\:30c3\:30c0\:306e\:76ee\:5370\:304c\:7121\:3044", "at the original place, but the header mark is gone"], _, r];

iSPMissingKeys[] := Keys[Select[KeySelect[iSPReadIndex[], iSPAvailableQ], iSPMissingQ[#] && #["Tier"] === "Project" &]];
iSPMissingRows[keys_List] := Module[{index = iSPReadIndex[], files, linked},
  If[keys === {}, Return[{}]];
  (* \:63a7\:3048\:306e\:30d5\:30a9\:30eb\:30c0\:3082\:542b\:3081\:3066\:63a2\:3059\:3002\:81ea\:5206\:306e ID \:3092\:6301\:3063\:3066\:3064\:306a\:304c\:3063\:3066\:3044\:308b\:30ce\:30fc\:30c8\:306f\:3001\:4ed6\:306e\:30ce\:30fc\:30c8\:306e\:884c\:304d\:5148\:3067\:306f\:306a\:3044 *)
  linked = Select[index, ! iSPMissingQ[#] && #["NotebookId"] =!= "" &];
  files = Map[Append[#, iSPStamp[#[[2]]]] &, Select[iSPListFiles[True], ! KeyExistsQ[linked, First[#]] &]];
  (* \:5019\:88dc\:306f\:5225\:306e\:30ce\:30fc\:30c8\:306e\:30d1\:30b9\:306a\:306e\:3067\:3001\:5019\:88dc\:3054\:3068\:306e PL \:3082\:8abf\:3079\:3001\:884c\:306e PL \:306f\:5019\:88dc\:3082\:542b\:3081\:305f\:6700\:5927\:306b\:3059\:308b *)
  Block[{$iSPPeekMemo = <||>}, Map[Function[k, With[{e = index[k], row = iSPRow[k, index[k]]},
      With[{cands = Map[Append[#, "PrivacyLevel" -> iSPFilePL[#["Notebook"]]] &, If[Lookup[e, "Why", ""] === "HeaderLost",
          {<|"Notebook" -> iSPAbs[k], "Path" -> k, "Reasons" -> {"SamePlace"}, "Score" -> 100|>},
          iSPCandidates[k, e, files, KeyDrop[index, k]]]]},
        Join[row, <|"Why" -> Lookup[e, "Why", "FileMissing"], "MissingSince" -> e["MissingSince"], "Candidates" -> cands,
          "PrivacyLevel" -> iSPMaxPL[Prepend[cands, row]]|>]]]], keys]]];

Options[SourceVaultSlideProjectMissing] = {"Rescan" -> True};
SourceVaultSlideProjectMissing[OptionsPattern[]] := Module[{s = iSPEnsureFresh[OptionValue["Rescan"]], rows},
  If[FailureQ[s], Return[s]];
  rows = iSPMissingRows[iSPMissingKeys[]];
  iSPResult[rows, iSPMaxPL[rows]]];

(* \:30ce\:30fc\:30c8\:306e ID | "$onWork/\:2026" | \:7d76\:5bfe\:30d1\:30b9 -> \:7d22\:5f15\:306e\:9375 *)
iSPFindKeys[ref_String, index_Association] := Which[
  KeyExistsQ[index, ref], {ref},
  StringStartsQ[ref, "sln-"], Keys[Select[index, #["NotebookId"] === ref &]],
  True, With[{k = Quiet @ Check[iSPKey[ref], Missing[]]},
    If[StringQ[k], Select[Keys[index], ToLowerCase[#] === ToLowerCase[k] &], {}]]];

(* \:30d8\:30c3\:30c0\:306b\:8db3\:308a\:306a\:3044\:5370\:3092\:66f8\:304d\:8db3\:3059 (\:8db3\:308a\:3066\:3044\:308c\:3070\:66f8\:304b\:306a\:3044)\:3002Keywords \:306f\:8db3\:3059\:3060\:3051\:3002\:958b\:3044\:3066\:3044\:308b\:30ce\:30fc\:30c8\:306b\:306f\:66f8\:304b\:306a\:3044 *)
iSPWriteHeader[abs_String, want_Association] := Module[{p, h, set, kw, all, r},
  p = NBAccess`NBFileHeaderPeek[abs, NBAccess`PrivacySpec -> $iSPLevel];
  h = If[AssociationQ[p], Lookup[p, "Header", <||>], <||>];
  If[MatchQ[h, Missing["ParseFailed" | "NotInert"]],
    Return[iSPFail["HeaderUnreadable", iSPL["`1` \:306e\:30d8\:30c3\:30c0\:304c\:8aad\:3081\:306a\:3044\:305f\:3081\:3001\:66f8\:304d\:8db3\:305b\:307e\:305b\:3093", "the header of `1` cannot be read, so nothing was written"], {abs}]]];
  If[! AssociationQ[h], h = <||>];
  set = Select[KeyDrop[want, "Keywords"], ! MatchQ[#, "" | {} | Null | None | _Missing] &];
  set = KeySelect[set, Lookup[h, #, Missing[]] =!= set[#] &];
  kw = iSPStrings[Lookup[h, "Keywords", {}]];
  all = DeleteDuplicates[Join[kw, iSPStrings[Lookup[want, "Keywords", {}]]]];
  If[all =!= kw, set["Keywords"] = all];
  If[set === <||>, Return[<|"Status" -> "OK", "Set" -> {}|>]];
  r = NBAccess`NBFileSetStatusFields[abs, set, "DryRun" -> False, "CreateHeader" -> True, "AccessSpec" -> $iSPLevel];
  Which[
    AssociationQ[r] && r["Status"] === "OK", <|"Status" -> "OK", "Set" -> Keys[set]|>,
    AssociationQ[r] && Lookup[r, "Reason", ""] === "NotebookIsOpen",
      iSPFail["NotebookIsOpen", iSPL["`1` \:306f\:958b\:3044\:3066\:3044\:307e\:3059\:3002\:4fdd\:5b58\:3057\:3066\:9589\:3058\:3066\:304b\:3089\:3001\:3082\:3046\:4e00\:5ea6\:304a\:8a66\:3057\:304f\:3060\:3055\:3044", "`1` is open. Save and close it, then try again"], {FileNameTake[abs]}],
    True, iSPFail["HeaderNotWritten", iSPL["`1` \:306e\:30d8\:30c3\:30c0\:306b\:66f8\:3051\:307e\:305b\:3093\:3067\:3057\:305f (`2`)", "could not write the header of `1` (`2`)"],
      {abs, If[AssociationQ[r], iSPStr[Lookup[r, "Reason", Lookup[r, "Status", ""]]], "?"]}]]];

iSPNotMissing[ref_] := iSPFail["NotMissing", iSPL["`1` \:306f\:30ea\:30f3\:30af\:5207\:308c\:306e\:4e00\:89a7\:306b\:3042\:308a\:307e\:305b\:3093", "`1` is not in the list of broken links"], {ref}];
iSPOutside[abs_] := iSPFail["OutsideFolders", iSPL["`1` \:306f\:8d70\:67fb\:3059\:308b\:30d5\:30a9\:30eb\:30c0 ($onWork\:30fb$offWork\:30fb$packageDirectory) \:306e\:5916\:306b\:3042\:308a\:307e\:3059",
  "`1` is outside the scanned folders ($onWork, $offWork, $packageDirectory)"], {abs}];
SourceVaultSlideProjectRelink[ref_String, None] := Module[{index = iSPReadIndex[], keys},
  keys = Select[iSPFindKeys[ref, index], iSPMissingQ[index[#]] &];
  If[keys === {}, Return[iSPNotMissing[ref]]];
  iSPWriteIndex[KeyDrop[index, keys]];
  <|"Status" -> "Removed", "Count" -> Length[keys]|>];
SourceVaultSlideProjectRelink[ref_String, new_String] := Module[{index = iSPReadIndex[], keys, e, abs, key, h, w, rec, id},
  keys = Select[iSPFindKeys[ref, index], iSPMissingQ[index[#]] &];
  If[keys === {}, Return[iSPNotMissing[ref]]];
  e = index[First[keys]];
  If[! FileExistsQ[new] || ToLowerCase[FileExtension[new]] =!= "nb",
    Return[iSPFail["NotANotebookFile", iSPL["`1` \:306f\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306e\:30d5\:30a1\:30a4\:30eb\:3067\:306f\:3042\:308a\:307e\:305b\:3093", "`1` is not a notebook file"], {new}]]];
  abs = iSPAbsName[new]; key = iSPKey[abs];
  If[! StringQ[key], Return[iSPOutside[abs]]];
  h = iSPPeekAny[abs];
  If[e["NotebookId"] =!= "" && Lookup[h, "NotebookId", ""] =!= "" && h["NotebookId"] =!= e["NotebookId"],
    Return[iSPFail["DifferentNotebook", iSPL["`1` \:306f\:5225\:306e\:30ce\:30fc\:30c8\:3067\:3059 (\:30ce\:30fc\:30c8\:306e ID \:304c\:9055\:3044\:307e\:3059)", "`1` is another notebook (its notebook id differs)"], {FileNameTake[abs]}]]];
  id = First[Select[{Lookup[h, "NotebookId", ""], e["NotebookId"]}, # =!= "" &], iSPNewId["sln-"]];
  (* \:65b0\:3057\:3044\:30d5\:30a1\:30a4\:30eb\:306e\:30d8\:30c3\:30c0\:306b\:65e2\:306b\:3042\:308b\:5024\:306f\:5909\:3048\:306a\:3044\:3002\:7121\:3044\:3082\:306e\:3060\:3051\:3092\:5143\:306e\:63a7\:3048\:304b\:3089\:88dc\:3046 *)
  w = iSPWriteHeader[abs, Join[
    <|"Keywords" -> Take[$SourceVaultSlideProjectKeywords, UpTo[1]], "NotebookId" -> id|>,
    If[Lookup[h, "SlideProject", ""] === "", <|"SlideProject" -> e["SlideProject"]|>, <||>],
    If[Lookup[h, "Sources", {}] === {}, <|"Sources" -> e["Sources"]|>, <||>]]];
  If[FailureQ[w], Return[w]];
  rec = iSPRead[abs, iSPStamp[abs]];
  If[! AssociationQ[rec], Return[iSPFail["NotASlideNotebook", iSPL["`1` \:3092\:8aad\:307f\:76f4\:305b\:307e\:305b\:3093\:3067\:3057\:305f", "`1` could not be read again"], {abs}]]];
  If[iSPExcludedQ[StringDrop[key, StringLength[iSPRootOf[key]]]], rec["Kept"] = True];
  rec["SummaryOf"] = Lookup[e, "SummaryOf", First[keys]];
  iSPWriteIndex[Append[KeyDrop[iSPReadIndex[], keys], key -> rec]];
  iSPResult[<|"Status" -> "Relinked", "Notebook" -> abs, "NotebookId" -> id, "HeaderFields" -> w["Set"], "PrivacyLevel" -> rec["PL"]|>, rec["PL"]]];

(* ---------------- \:4e00\:89a7 (core) ---------------- *)
iSPShort[s_String, n_Integer] := If[StringLength[s] > n, StringTake[s, n - 1] <> "\:2026", s];
iSPRow[key_String, e_Association] := Module[{abs = iSPAbs[key], dir = StringRiffle[Most[StringSplit[key, "/"]], "/"]},
  <|"NotebookId" -> e["NotebookId"], "ProjectId" -> If[e["SlideProject"] =!= "", e["SlideProject"], "dir:" <> dir],
    "Title" -> If[e["Title"] =!= "", e["Title"], FileBaseName[Last[StringSplit[key, "/"]]]],
    "Variant" -> e["Variant"], "Audience" -> e["Audience"], "Slides" -> Replace[e["SlideCount"], Except[_Integer] -> 0],
    "PlannedSlides" -> Replace[e["Slides"], Null -> None], "Minutes" -> Replace[e["Minutes"], Null -> None],
    "Language" -> e["Language"], "Sources" -> e["Sources"], "Keywords" -> e["Keywords"],
    "Status" -> e["Status"], "Deadline" -> e["Deadline"], "Eventdate" -> e["Eventdate"], "NextReview" -> e["NextReview"],
    "Modified" -> Quiet @ Check[DateString[FromUnixTime[e["MTime"]], "ISODate"], ""], "Notebook" -> If[StringQ[abs], abs, ""],
    "Path" -> key, "Folder" -> dir, "Missing" -> iSPMissingQ[e], "Tier" -> e["Tier"],
    "PrivacyLevel" -> With[{p = Lookup[e, "PL", 1.]}, If[NumericQ[p], N[p], 1.]]|>];

(* ---- \:30b5\:30de\:30ea\:30fc ----
   1. \:30ce\:30fc\:30c8\:306e\:300c\:767a\:8868\:6982\:8981\:300d\:306e\:30bb\:30eb (CellTags "SlideAbstract"\:3002\:30c7\:30c3\:30ad\:306e\:5148\:982d\:306b 200 \:5b57\:7a0b\:5ea6\:3067\:66f8\:304f\:7d04\:675f)
   2. \:7121\:3051\:308c\:3070\:3001SourceVault \:304c\:6301\:3064\:30ce\:30fc\:30c8\:306e\:8981\:7d04 (SourceVaultNotebookSummary \:306e\:8a18\:9332)
   \:6982\:8981\:306f\:975e\:516c\:958b\:306e\:30ce\:30fc\:30c8\:306e\:672c\:6587\:306a\:306e\:3067\:3001\:7d22\:5f15\:306e\:30d5\:30a1\:30a4\:30eb\:306b\:306f\:66f8\:304b\:305a\:3001\:3053\:306e\:30ab\:30fc\:30cd\:30eb\:306e\:4e2d\:3060\:3051\:306b\:63a7\:3048\:308b\:3002\:884c\:306e PL \:306f\:30ce\:30fc\:30c8\:306e PL \:306e\:307e\:307e
   (\:8981\:7d04\:306e\:8a18\:9332\:306e\:307b\:3046\:304c\:9ad8\:3051\:308c\:3070\:305d\:3061\:3089)\:3002\:6982\:8981\:306e\:30bb\:30eb\:306b\:3001\:30ce\:30fc\:30c8\:306e PL \:3088\:308a\:9ad8\:3044\:5370\:304c\:4ed8\:3044\:3066\:3044\:308c\:3070\:51fa\:3055\:306a\:3044 ("Marked")\:3002 *)
$iSPAbstractMemo = <||>;
(* \:9aa8\:7d44\:307f\:306b\:5165\:308c\:308b\:6848\:5185\:6587 {\:65e5\:672c\:8a9e, \:82f1\:8a9e}\:3002$Language \:3092 Block \:3067\:5207\:308a\:66ff\:3048\:3066\:4e21\:65b9\:3092\:5f97\:308b\:306e\:306f 1 \:56de\:306b 0.3 \:79d2\:304b\:304b\:308b\:306e\:3067\:3001\:7d44\:3067\:6301\:3064 *)
$iSPAbstractHints = {"(\:30b9\:30e9\:30a4\:30c9\:304c\:3067\:304d\:305f\:3089\:3001\:4f55\:3092\:6271\:3044\:3001\:4f55\:3092\:793a\:3059\:304b\:3092 200 \:5b57\:7a0b\:5ea6\:3067\:66f8\:304f)", "(a summary of about 100 words, written when the slides are done)"};
iSPAbstractHint[] := iSPL @@ $iSPAbstractHints;
iSPOneLine[s_String] := StringTrim[StringReplace[s, WhitespaceCharacter .. -> " "]];
iSPAbstract[key_String, e_Association] := Module[{stamp = {e["MTime"], e["Size"]}, abs = iSPAbs[key], pl = iSPRow[key, e]["PrivacyLevel"], p, cells, text, r},
  With[{hit = Lookup[$iSPAbstractMemo, key, None]}, If[ListQ[hit] && First[hit] === stamp, Return[Last[hit]]]];
  If[! StringQ[abs] || ! FileExistsQ[abs], Return[{"", ""}]];
  p = Quiet @ Check[NBAccess`NBFileHeaderPeek[abs, NBAccess`PrivacySpec -> $iSPLevel, "CellsWithTag" -> "SlideAbstract"], $Failed];
  If[! AssociationQ[p] || p["Status"] =!= "OK", Return[{"", ""}]];
  cells = Select[Lookup[p, "TaggedCells", {}], ! StringContainsQ[#["Style"], "section", IgnoreCase -> True] &];
  text = iSPOneLine[StringRiffle[Select[Map[#["Text"] &, Select[cells, #["PrivacyLevel"] <= pl &]], StringQ], " "]];
  (* \:9aa8\:7d44\:307f\:306e\:6848\:5185\:6587\:306f\:6982\:8981\:3067\:306f\:306a\:3044 (\:3069\:3061\:3089\:306e\:8a00\:8a9e\:3067\:4f5c\:3063\:305f\:3082\:306e\:3082) *)
  If[MemberQ[$iSPAbstractHints, text], text = ""];
  r = Which[text =!= "", {text, "Abstract"}, AnyTrue[cells, #["PrivacyLevel"] > pl &], {"", "Marked"}, True, {"", ""}];
  $iSPAbstractMemo[key] = {stamp, r}; r];
iSPStored[key_String, e_Association] := If[! iSPDef[SourceVault`SourceVaultGetNotebookSummary], None,
  SelectFirst[Map[Function[k, With[{abs = iSPAbs[k]}, If[StringQ[abs], Quiet @ Check[SourceVault`SourceVaultGetNotebookSummary[abs], None], None]]],
      DeleteDuplicates[{key, Lookup[e, "SummaryOf", key]}]],
    AssociationQ[#] && Lookup[#, "Status", ""] === "OK" && StringQ[Lookup[#, "Summary", None]] && StringTrim[#["Summary"]] =!= "" &, None]];
iSPSummary[key_String, e_Association] := Module[{a = iSPAbstract[key, e], r},
  If[First[a] =!= "" || (r = iSPStored[key, e]) === None, Return[<|"Summary" -> First[a], "SummarySource" -> Last[a]|>]];
  <|"Summary" -> iSPOneLine[r["Summary"]], "SummarySource" -> "Generated", "SummaryDate" -> StringTake[iSPStr[Lookup[r, "CreatedAt", ""]], UpTo[10]],
    "PrivacyLevel" -> Max[iSPRow[key, e]["PrivacyLevel"], Replace[Lookup[r, "PrivacyLevel", 1.], Except[_?NumericQ] -> 1.]]|>];
iSPFullRow[key_String, e_Association] := Join[iSPRow[key, e], iSPSummary[key, e]];

Options[SourceVaultSlideNotebooks] = Options[SourceVaultSlideProjects] = {"IncludeSlides" -> False, "Rescan" -> Automatic, "Missing" -> False};
iSPSelectRows[query_String, o_Association] := Module[{idx = KeySelect[iSPReadIndex[], iSPAvailableQ], words = iSPNameNorm /@ StringSplit[query]},
  idx = Select[idx, (#["Tier"] === "Project" || TrueQ[o["IncludeSlides"]]) && (! iSPMissingQ[#] || TrueQ[o["Missing"]]) &];
  idx = KeyValueMap[iSPFullRow, idx];
  If[words =!= {}, idx = Select[idx, Function[r, With[{hay = iSPNameNorm[StringRiffle[
      Join[{r["Path"], r["Title"], r["Audience"], r["Variant"], r["Status"], r["ProjectId"], r["NotebookId"], r["Summary"]}, r["Keywords"], r["Sources"]], "\n"]]},
      AllTrue[words, StringContainsQ[hay, #] &]]]]];
  ReverseSortBy[idx, {#["Modified"], #["Path"]} &]];
iSPOptions[f_, opts_List] := Association[Join[Options[f], Flatten[opts]]];

SourceVaultSlideNotebooks[query_String : "", opts : OptionsPattern[]] := Module[{o = iSPOptions[SourceVaultSlideNotebooks, {opts}], s, rows},
  s = iSPEnsureFresh[o["Rescan"]]; If[FailureQ[s], Return[s]];
  rows = iSPSelectRows[query, o]; iSPResult[rows, iSPMaxPL[rows]]];
(* ---- \:7248\:306e\:884c -> \:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:884c ----
   \:540d\:524d: \:7248\:304c 1 \:3064\:306a\:3089\:984c\:540d\:3002\:8907\:6570\:306a\:3089\:984c\:540d\:306e\:5171\:901a\:90e8\:5206 (\:8a9e\:306e\:9014\:4e2d\:3067\:306f\:5207\:3089\:306a\:3044\:3002\:7121\:3051\:308c\:3070\:3044\:3061\:3070\:3093\:77ed\:3044\:984c\:540d)\:3002
   \:7248\:306e\:547c\:3073\:540d ("Label"): Variant > \:984c\:540d\:304b\:3089\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:540d\:3092\:9664\:3044\:305f\:6b8b\:308a\:3002\:305d\:308c\:3067\:3082\:898b\:5206\:3051\:304c\:3064\:304b\:306a\:3051\:308c\:3070\:30d5\:30a1\:30a4\:30eb\:540d\:3002 *)
$iSPSep = Alternatives[" ", "\:3000", "\t", "_", "-", "\:2013", "\:2014", "\:2212", "\:30fb", ":", "\:ff1a", "\:3001", "/", "|", "\:ff5c", "\:301c", "~"];
$iSPParen = Alternatives["(", "\:ff08", "[", "\:ff3b", "\:3010"];
iSPCommonName[titles_List] := Module[{chars = Characters /@ titles, n, m, p},
  If[SameQ @@ titles, Return[First[titles]]];
  m = Min[Length /@ chars];
  n = LengthWhile[Transpose[Map[Take[#, m] &, chars]], SameQ @@ # &];
  While[n > 0 && ! (MatchQ[chars[[1, n]], $iSPSep | $iSPParen] || AllTrue[chars, Length[#] === n || MatchQ[#[[n + 1]], $iSPSep | $iSPParen] &]), n--];
  p = StringReplace[StringTake[First[titles], n], {StartOfString ~~ $iSPSep .. -> "", ($iSPSep | $iSPParen) .. ~~ EndOfString -> ""}];
  If[StringLength[p] >= 3, p, First[SortBy[titles, {StringLength[#], #} &]]]];
iSPVersionName[title_String, name_String] := With[{r = StringTrim[If[StringStartsQ[title, name], StringDrop[title, StringLength[name]], title], $iSPSep ..]},
  StringReplace[r, StartOfString ~~ ("(" | "\:ff08") ~~ x : Except["(" | "\:ff08" | ")" | "\:ff09"] .. ~~ (")" | "\:ff09") ~~ EndOfString :> x]];
iSPLabelled[g_List, name_String] := Module[{rows, twice},
  rows = Map[Append[#, "Label" -> Which[#["Variant"] =!= "", #["Variant"], Length[g] === 1 || #["Title"] === name, "", True, iSPShort[iSPVersionName[#["Title"], name], 30]]] &, g];
  twice = Keys[Select[Counts[iSPVariantLabel /@ rows], # > 1 &]];
  rows = Map[If[MemberQ[twice, iSPVariantLabel[#]], Append[#, "Label" -> iSPShort[FileBaseName[Last[StringSplit[#["Path"], "/"]]], 40]], #] &, rows];
  SortBy[rows, {#["Label"], #["Path"]} &]];
iSPFinishedQ[status_String] := MemberQ[{"done", "pass"}, ToLowerCase[status]];
iSPLastDate[g_List, k_] := With[{d = Select[Lookup[g, k], StringQ[#] && # =!= "" &]}, If[d === {}, "", Last[Sort[d]]]];
iSPProjectDate[p_Association] := If[p["Eventdate"] =!= "", p["Eventdate"], p["Deadline"]];
(* \:4e26\:3073: \:3053\:308c\:304b\:3089\:306e\:3082\:306e (\:65e5\:4ed8\:306e\:8fd1\:3044\:9806\:3001\:65e5\:4ed8\:306e\:7121\:3044\:3082\:306e\:306f\:65b0\:3057\:3044\:9806) \:306e\:3042\:3068\:306b\:3001\:6e08\:3093\:3060\:3082\:306e (\:65e5\:4ed8\:306e\:65b0\:3057\:3044\:9806) *)
iSPSortProjects[ps_List] := Module[{done = Select[ps, iSPFinishedQ[#["Status"]] &], todo},
  todo = Select[ps, ! iSPFinishedQ[#["Status"]] &];
  Join[SortBy[Select[todo, iSPProjectDate[#] =!= "" &], {iSPProjectDate[#], #["Title"]} &], ReverseSortBy[Select[todo, iSPProjectDate[#] === "" &], {#["Modified"], #["Title"]} &],
    ReverseSortBy[done, {iSPProjectDate[#], #["Modified"], #["Title"]} &]]];
iSPGroupProjects[rows_List] := iSPSortProjects[Map[Function[g, Module[{name = iSPCommonName[Lookup[g, "Title"]], nbs, head, open, about},
    nbs = iSPLabelled[g, name]; head = First[nbs];
    (* \:6e08\:3093\:3067\:3044\:306a\:3044\:7248\:304c 1 \:3064\:3067\:3082\:3042\:308c\:3070\:3001\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:3082\:6e08\:3093\:3067\:3044\:306a\:3044 *)
    open = Select[Lookup[nbs, "Status"], # =!= "" && ! iSPFinishedQ[#] &];
    (* \:30b5\:30de\:30ea\:30fc\:306f\:3001\:30ce\:30fc\:30c8\:81ea\:8eab\:306e\:6982\:8981\:3092\:6301\:3064\:7248\:306e\:3082\:306e\:3092\:5148\:306b *)
    about = First[SortBy[nbs, {Position[{"Abstract", "Generated", "Marked", ""}, #["SummarySource"]][[1, 1]] &}]];
    <|"ProjectId" -> head["ProjectId"], "Title" -> name, "Summary" -> about["Summary"], "SummarySource" -> about["SummarySource"], "Notebooks" -> nbs,
      "Sources" -> DeleteDuplicates[Flatten[Lookup[nbs, "Sources"]]], "Status" -> If[open === {}, head["Status"], First[open]],
      "Eventdate" -> iSPLastDate[g, "Eventdate"], "Deadline" -> iSPLastDate[g, "Deadline"],
      "Modified" -> iSPLastDate[g, "Modified"], "Folder" -> head["Folder"], "PrivacyLevel" -> iSPMaxPL[g]|>]],
  Values[GroupBy[rows, #["ProjectId"] &]]]];
SourceVaultSlideProjects[query_String : "", opts : OptionsPattern[]] := Module[{o = iSPOptions[SourceVaultSlideProjects, {opts}], s, rows},
  s = iSPEnsureFresh[o["Rescan"]]; If[FailureQ[s], Return[s]];
  rows = iSPGroupProjects[iSPSelectRows[query, o]]; iSPResult[rows, iSPMaxPL[rows]]];

(* ---------------- \:8ad6\:6587 -> \:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8 (\:4e00\:89a7\:306e 1 \:884c\:3054\:3068\:306b\:547c\:3070\:308c\:308b\:3002\:8d70\:67fb\:3057\:306a\:3044\:30fbFE \:3092\:547c\:3070\:306a\:3044) ---------------- *)
$iSPRefMap = None;
iSPRefMap[] := Module[{idx = iSPReadIndex[], tag},
  tag = {iSPRoots[], If[ListQ[$iSPIndexCache], First[$iSPIndexCache], None]};
  If[Last[tag] =!= None && MatchQ[$iSPRefMap, {_, _Association}] && First[$iSPRefMap] === tag, Return[Last[$iSPRefMap]]];
  idx = KeySelect[Select[idx, #["Tier"] === "Project" &], iSPAvailableQ];
  With[{m = GroupBy[Flatten[KeyValueMap[Function[{k, e}, (# -> k) & /@ e["Sources"]], idx]], First -> Last]},
    $iSPRefMap = {tag, m}; m]];
iSPKeysFor[ref_String] := Lookup[iSPRefMap[], iSPCanon[ref], {}];
SourceVaultSlideNotebooksFor[ref_String] := With[{idx = iSPReadIndex[]},
  With[{rows = iSPFullRow[#, idx[#]] & /@ iSPKeysFor[ref]}, iSPResult[rows, iSPMaxPL[rows]]]];

(* ---- \:8981\:7d04\:3092\:4f5c\:308b (LLM) ----
   \:767a\:8868\:6982\:8981\:306e\:7121\:3044\:30ce\:30fc\:30c8\:3060\:3051\:3002\:9001\:308a\:5148\:306e\:5224\:5b9a\:30fb\:6a5f\:5bc6\:306e\:30bb\:30eb\:306e\:6271\:3044\:30fb\:500b\:4eba\:60c5\:5831\:306e\:518d\:78ba\:8a8d\:30fb\:8a18\:9332\:306e PL \:306f\:3001\:3069\:308c\:3082 SourceVaultNotebookSummary \:306b\:4efb\:305b\:308b\:3002
   \:30c7\:30c3\:30ad\:306f\:984c\:76ee\:306e\:30bb\:30eb\:304c\:4e2d\:8eab\:306e\:76ee\:6b21\:306b\:306a\:308b\:306e\:3067\:3001\:65e2\:5b9a (\:5148\:982d\:306e 8 \:30bb\:30eb) \:3088\:308a\:591a\:304f\:8aad\:307e\:305b\:308b *)
$iSPSummaryCells = 80;
iSPListedKeys[] := Keys[KeySelect[Select[iSPReadIndex[], #["Tier"] === "Project" && ! iSPMissingQ[#] &], iSPAvailableQ]];
iSPNoSummaryKeys[] := With[{idx = iSPReadIndex[]}, Select[iSPListedKeys[], iSPSummary[#, idx[#]]["SummarySource"] === "" &]];
Options[SourceVaultSlideProjectSummarize] = {"Force" -> False, "FallbackToCloud" -> "Ask"};
SourceVaultSlideProjectSummarize[All, opts : OptionsPattern[]] := Module[{s = iSPEnsureFresh[Automatic]},
  If[FailureQ[s], Return[s]];
  iSPSummarize[If[TrueQ[OptionValue["Force"]], iSPListedKeys[], iSPNoSummaryKeys[]],
    TrueQ[OptionValue["Force"]], OptionValue["FallbackToCloud"]]];
SourceVaultSlideProjectSummarize[ref_String, OptionsPattern[]] := Module[{idx = iSPReadIndex[], keys},
  keys = Select[If[StringStartsQ[ref, "slp-" | "dir:"], Select[Keys[idx], iSPRow[#, idx[#]]["ProjectId"] === ref &], iSPFindKeys[ref, idx]], ! iSPMissingQ[idx[#]] && iSPAvailableQ[#] &];
  If[keys === {}, Return[iSPFail["NotFound", iSPL["`1` \:306f\:4e00\:89a7\:306b\:3042\:308a\:307e\:305b\:3093", "`1` is not in the list"], {ref}]]];
  iSPSummarize[keys, TrueQ[OptionValue["Force"]], OptionValue["FallbackToCloud"]]];
iSPSummarize[keys_List, force_, fallback_] := Module[{n = 0, res},
  If[! iSPDef[SourceVault`SourceVaultNotebookSummary],
    Return[iSPFail["SourceVaultRequired", iSPL["\:8981\:7d04\:3092\:4f5c\:308b\:306b\:306f SourceVault.wl \:306e\:8aad\:307f\:8fbc\:307f\:304c\:8981\:308a\:307e\:3059", "SourceVault.wl must be loaded to make summaries"]]]];
  res = Map[Function[k, Module[{src = iSPSummary[k, iSPReadIndex[][k]]["SummarySource"], r},
      If[$iSPProgress =!= None, $iSPProgress[n++, Length[keys]]];
      Which[
        src === "Abstract" || (src === "Generated" && ! force), "Skipped",
        ! FileExistsQ[iSPAbs[k]], "FileNotFound",
        True,
          r = Quiet @ Check[SourceVault`SourceVaultNotebookSummary[iSPAbs[k], "MaxCells" -> $iSPSummaryCells, "MaxLength" -> 250, "ForceRefresh" -> force,
            "FallbackToCloud" -> fallback], $Failed];
          If[AssociationQ[r] && Lookup[r, "Status", ""] === "OK", "Made",
            If[AssociationQ[r], First[Select[{Lookup[r, "Reason", ""], Lookup[r, "Status", ""]}, StringQ[#] && # =!= "" &], "Unknown"], "Unknown"]]]]], keys];
  <|"Status" -> "OK", "Made" -> Count[res, "Made"], "Skipped" -> Count[res, "Skipped"], "Failed" -> Count[res, Except["Made" | "Skipped"]],
    "Reasons" -> Counts[DeleteCases[res, "Made" | "Skipped"]]|>];

(* ---------------- \:65e2\:306b\:3042\:308b\:30ce\:30fc\:30c8\:3092\:8f09\:305b\:308b ---------------- *)
Options[SourceVaultSlideProjectRegister] = {"Sources" -> {}, "Project" -> Automatic, "Variant" -> "", "Audience" -> "", "Slides" -> None, "Title" -> ""};
(* \:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:6307\:5b9a: ID | \:305d\:306e\:30ce\:30fc\:30c8\:306e\:30d1\:30b9 | \:30ce\:30fc\:30c8\:306e ID | \:30d5\:30a9\:30eb\:30c0 -> {ID, \:30d5\:30a9\:30eb\:30c0 (\:7d76\:5bfe\:30d1\:30b9)}\:3002ID \:306e\:7121\:3044\:53e4\:3044\:30ce\:30fc\:30c8\:306b\:306f\:65b0\:3057\:3044 ID \:3092\:8fd4\:3059 *)
iSPProjectOf[spec_String] := Module[{idx = iSPReadIndex[], k, hits, abs, h},
  hits = Which[
    StringStartsQ[spec, "slp-"] || StringStartsQ[spec, "dir:"], Select[Keys[idx], ! iSPMissingQ[idx[#]] && iSPRow[#, idx[#]]["ProjectId"] === spec &],
    DirectoryQ[spec], With[{dk = iSPKey[FileNameJoin[{ExpandFileName[spec], "x.nb"}]]},
      If[StringQ[dk], With[{d = StringDrop[dk, -5]}, Select[Keys[idx], ToLowerCase[StringRiffle[Most[StringSplit[#, "/"]], "/"]] === ToLowerCase[d] &]], {}]],
    True, iSPFindKeys[spec, idx]];
  hits = Select[hits, idx[#]["Tier"] === "Project" &];
  Which[
    hits =!= {}, k = First[hits]; abs = iSPAbs[k];
      If[! StringQ[abs], Return[$Failed]];
      {idx[k]["SlideProject"], DirectoryName[abs], k},
    FileExistsQ[spec] && ! DirectoryQ[spec], h = iSPPeekAny[spec]; {Lookup[h, "SlideProject", ""], DirectoryName[iSPAbsName[spec]], None},
    DirectoryQ[spec], {"", ExpandFileName[spec], None},
    True, $Failed]];
iSPDirOf[key_String] := ToLowerCase[StringRiffle[Most[StringSplit[key, "/"]], "/"]];
(* \:540c\:3058\:30d5\:30a9\:30eb\:30c0\:306b\:3042\:3063\:3066\:3001\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e ID \:304c\:7121\:3044 (\:30d5\:30a9\:30eb\:30c0\:3067\:307e\:3068\:307e\:3063\:3066\:3044\:308b) \:30ce\:30fc\:30c8 *)
iSPFolderMates[key_String] := Keys[KeySelect[Select[iSPReadIndex[], #["Tier"] === "Project" && #["SlideProject"] === "" && ! iSPMissingQ[#] &], iSPDirOf[#] === iSPDirOf[key] &]];
(* \:4e00\:89a7\:306b\:8f09\:3063\:3066\:3044\:308b\:304c ID \:306e\:7121\:3044\:30ce\:30fc\:30c8 (\:30ad\:30fc\:30ef\:30fc\:30c9\:3092\:624b\:3067\:8db3\:3057\:305f\:3082\:306e\:306a\:3069) *)
iSPNoIdKeys[] := Keys[KeySelect[Select[iSPReadIndex[], #["Tier"] === "Project" && #["NotebookId"] === "" && ! iSPMissingQ[#] &], iSPAvailableQ]];
$iSPProgress = None;   (* \:4e00\:89a7\:306e\:30dc\:30bf\:30f3\:304c\:3001\:9032\:307f\:5177\:5408\:3092\:51fa\:3059\:95a2\:6570\:3092\:5165\:308c\:308b: f[\:6e08\:3093\:3060\:6570, \:5168\:90e8\:306e\:6570] *)
SourceVaultSlideProjectRegister[All] := Module[{n = 0, s = SourceVaultSlideProjectScan[], keys, res},
  If[FailureQ[s], Return[s]];
  keys = iSPNoIdKeys[];
  res = Map[Function[k, If[$iSPProgress =!= None, $iSPProgress[n++, Length[keys]]]; With[{abs = iSPAbs[k]}, With[{id = Lookup[iSPPeekAny[abs], "NotebookId", ""]},
      With[{w = iSPWriteHeader[abs, <|"NotebookId" -> If[StringQ[id] && id =!= "", id, iSPNewId["sln-"]]|>]}, If[FailureQ[w], w, iSPTouch[abs]]]]]], keys];
  <|"Status" -> "OK", "Registered" -> Count[res, _Association], "Open" -> Count[res, Failure["NotebookIsOpen", _]],
    "Failed" -> Count[res, Except[_Association | Failure["NotebookIsOpen", _]]]|>];
SourceVaultSlideProjectRegister[path_String, OptionsPattern[]] := Module[{abs, h, w, rec, proj = OptionValue["Project"], p, pid, refs},
  If[! FileExistsQ[path] || ToLowerCase[FileExtension[path]] =!= "nb",
    Return[iSPFail["NotANotebookFile", iSPL["`1` \:306f\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:306e\:30d5\:30a1\:30a4\:30eb\:3067\:306f\:3042\:308a\:307e\:305b\:3093", "`1` is not a notebook file"], {path}]]];
  abs = iSPAbsName[path];
  If[! StringQ[iSPKey[abs]], Return[iSPOutside[abs]]];
  h = iSPPeekAny[abs];
  pid = Lookup[h, "SlideProject", ""];
  If[StringQ[proj],
    p = iSPProjectOf[proj];
    If[p === $Failed, Return[iSPFail["UnknownProject", iSPL["\:30d7\:30ed\:30b8\:30a7\:30af\:30c8 `1` \:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093", "the project `1` was not found"], {proj}]]];
    pid = First[p];
    If[pid === "" && StringQ[p[[3]]] && iSPDirOf[p[[3]]] =!= iSPDirOf[iSPKey[abs]],
      (* \:5225\:306e\:30d5\:30a9\:30eb\:30c0\:306e\:30ce\:30fc\:30c8\:3068\:307e\:3068\:3081\:308b: \:76f8\:624b\:306e\:30d5\:30a9\:30eb\:30c0\:306e\:3001ID \:306e\:7121\:3044\:30ce\:30fc\:30c8\:5168\:90e8\:306b\:540c\:3058 ID \:3092\:4ed8\:3051\:308b *)
      pid = iSPNewId["slp-"];
      Do[w = iSPWriteHeader[iSPAbs[k], <|"SlideProject" -> pid|>];
        (* \:5931\:6557\:306e\:6587\:306b\:5165\:308b\:306e\:306f\:3001\:547c\:3073\:624b\:304c\:540d\:524d\:3092\:6319\:3052\:3066\:3044\:306a\:3044\:30ce\:30fc\:30c8\:306e\:30d1\:30b9 *)
        If[FailureQ[w], Return[iSPResult[w, iSPFilePL[iSPAbs[k]]], Module]]; iSPTouch[iSPAbs[k]], {k, iSPFolderMates[p[[3]]]}]]];
  (* \:540c\:3058\:30d5\:30a9\:30eb\:30c0\:306b\:3001ID \:304c\:7121\:304f\:30d5\:30a9\:30eb\:30c0\:3067\:307e\:3068\:307e\:3063\:3066\:3044\:308b\:30ce\:30fc\:30c8\:304c\:307b\:304b\:306b\:3042\:308c\:3070\:3001\:305d\:306e\:307e\:3068\:307e\:308a\:3092\:5272\:3089\:306a\:3044 *)
  If[pid === "" && Complement[iSPFolderMates[iSPKey[abs]], {iSPKey[abs]}] === {}, pid = iSPNewId["slp-"]];
  refs = DeleteDuplicates[Join[Lookup[h, "Sources", {}], iSPCanon /@ iSPStrings[OptionValue["Sources"]]]];
  w = iSPWriteHeader[abs, <|"Keywords" -> Take[$SourceVaultSlideProjectKeywords, UpTo[1]],
    "NotebookId" -> If[Lookup[h, "NotebookId", ""] =!= "", h["NotebookId"], iSPNewId["sln-"]], "SlideProject" -> pid, "Sources" -> refs,
    "Variant" -> OptionValue["Variant"], "Audience" -> OptionValue["Audience"], "Slides" -> OptionValue["Slides"], "Title" -> OptionValue["Title"]|>];
  If[FailureQ[w], Return[w]];
  rec = iSPTouch[abs];
  If[FailureQ[rec], Return[rec]];
  iSPResult[<|"Status" -> "Registered", "Notebook" -> abs, "NotebookId" -> rec["NotebookId"], "ProjectId" -> iSPRow[iSPKey[abs], rec]["ProjectId"], "Sources" -> rec["Sources"],
    "HeaderFields" -> w["Set"], "PrivacyLevel" -> rec["PL"]|>, rec["PL"]]];

(* ---------------- \:90e8\:54c1 (FE) ----------------
   \:4e00\:89a7\:306e\:884c\:306e\:30dc\:30bf\:30f3\:306b\:713c\:304f\:306e\:306f\:53c2\:7167\:304b "$onWork/\:2026" \:306e\:9375\:3060\:3051\:3002\:984c\:540d\:3084\:30d1\:30b9\:306f\:62bc\:3057\:305f\:3068\:304d\:306b\:7d22\:5f15\:304b\:3089\:5f15\:304f\:3002 *)
iSPFont[] := If[$Language === "Japanese", "Yu Gothic UI", "Segoe UI"];
iSPText[s_, opts___] := Style[s, FontFamily -> iSPFont[], opts];
SetAttributes[iSPLink, HoldRest];
$iSPLinkFont = None;   (* \:307b\:304b\:306e\:4e00\:89a7\:306e\:6b04\:3067\:306f\:3001\:305d\:306e\:4e00\:89a7\:306e\:66f8\:4f53\:306b\:5408\:308f\:305b\:308b *)
iSPLink[label_, action_, tip_ : None] := With[{b = Button[Style[label, "Hyperlink", FontFamily -> If[StringQ[$iSPLinkFont], $iSPLinkFont, iSPFont[]]], action,
    Appearance -> "Frameless", Method -> "Queued", BaseStyle -> "Hyperlink"]},
  If[tip === None, b, Tooltip[b, tip]]];
SetAttributes[iSPButton, HoldRest];
iSPButton[label_, action_] := Button[iSPText[label], action, Method -> "Queued", ImageSize -> Automatic];
iSPSay[msg_String] := If[iSPFEQ[], MessageDialog[iSPText[msg]], Null];
iSPReport[r_] := (If[FailureQ[r], iSPSay[iSPFailureText[r]]]; r);

(* \:65e2\:306b\:958b\:3044\:3066\:3044\:308b\:7a93\:306f\:524d\:3078\:3001\:7121\:3051\:308c\:3070\:958b\:3044\:3066\:524d\:3078 (\:7ffb\:8a33\:30ce\:30fc\:30c8\:3068\:540c\:3058)\:3002FE \:304c\:7121\:3051\:308c\:3070\:30d1\:30b9\:3092\:8fd4\:3059 *)
iSPOpenFront[p_String] := Module[{abs = iSPAbsName[p], existing, nb},
  If[! iSPFEQ[], Return[abs]];
  existing = SelectFirst[Notebooks[], Function[n, With[{f = Quiet @ Check[NotebookFileName[n], $Failed]},
    StringQ[f] && ToLowerCase[iSPSlash[f]] === ToLowerCase[iSPSlash[abs]]]], None];
  (* :PolicyWaiver: PRIV-NB-READ brings the notebook the user picked to the front; nothing is read into the kernel *)
  nb = If[existing =!= None, existing, Quiet @ Check[NotebookOpen[abs], $Failed]];
  If[Head[nb] === NotebookObject, Quiet @ Check[SetOptions[nb, Visible -> True]; SetSelectedNotebook[nb], Null]];
  nb];
iSPOpenPath[p_String] := If[FileExistsQ[p], If[iSPFEQ[], Quiet @ Check[SystemOpen[p], $Failed], p],
  iSPReport[iSPFail["NotFound", iSPL["`1` \:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093", "`1` was not found"], {p}]]];

(* \:7248\:306e\:547c\:3073\:540d: \:540d\:524d > \:679a\:6570\:30fb\:6642\:9593\:30fb\:8074\:304d\:624b *)
iSPVariantLabel[r_Association] := Module[{p = {}},
  With[{name = Lookup[r, "Label", r["Variant"]]}, If[name =!= "", AppendTo[p, name]]];
  (* \:9aa8\:7d44\:307f\:306b\:306f\:8868\:7d19\:306e 1 \:679a\:3060\:3051\:304c\:3042\:308b *)
  Which[r["Slides"] > 1 || (r["Slides"] === 1 && ! NumberQ[r["PlannedSlides"]]), AppendTo[p, ToString[r["Slides"]] <> iSPL["\:679a", " slides"]],
    NumberQ[r["PlannedSlides"]], AppendTo[p, iSPL["\:9aa8\:7d44\:307f (\:4e88\:5b9a ", "outline ("] <> ToString[r["PlannedSlides"]] <> iSPL["\:679a)", " planned)"]],
    True, AppendTo[p, iSPL["\:9aa8\:7d44\:307f", "outline"]]];
  If[NumberQ[r["Minutes"]], AppendTo[p, ToString[r["Minutes"]] <> iSPL["\:5206", " min"]]];
  If[r["Audience"] =!= "", AppendTo[p, iSPShort[r["Audience"], 16]]];
  StringRiffle[p, "\:30fb"]];

(* ---------------- \:958b\:304f ---------------- *)
iSPLiveKeys[keys_List] := Select[keys, With[{a = iSPAbs[#]}, StringQ[a] && FileExistsQ[a]] &];
iSPKeysOf[ref_String] := With[{k = iSPFindKeys[ref, iSPReadIndex[]]}, If[k =!= {}, k, iSPKeysFor[ref]]];
SourceVaultOpenSlideNotebook[ref_String] := Module[{idx = iSPReadIndex[], keys, live, ids, s, pl},
  keys = iSPKeysOf[ref]; live = iSPLiveKeys[keys];
  If[live === {} || Length[live] < Length[keys],
    (* \:7121\:304f\:306a\:3063\:305f\:30ce\:30fc\:30c8\:304c\:3042\:308b: \:8d70\:67fb\:3057\:3066\:3064\:306a\:304e\:76f4\:3059\:3002\:5143\:306e\:884c\:306f\:6d88\:3048\:308b\:306e\:3067\:3001ID \:3067\:8ffd\:3046 *)
    ids = Select[Lookup[idx, keys][[All, "NotebookId"]], # =!= "" &];
    s = SourceVaultSlideProjectScan[];
    If[FailureQ[s], Return[iSPReport[s]]];
    keys = DeleteDuplicates[Join[iSPKeysOf[ref], Flatten[iSPFindKeys[#, iSPReadIndex[]] & /@ ids]]];
    live = iSPLiveKeys[Select[keys, ! iSPMissingQ[iSPReadIndex[][#]] &]]];
  idx = iSPReadIndex[]; pl = iSPMaxPL[iSPRow[#, idx[#]] & /@ live];
  Which[
    Length[live] === 1, iSPResult[iSPOpenFront[iSPAbs[First[live]]], pl],
    Length[live] > 1, If[iSPFEQ[], iSPPickDialog[live], iSPResult[iSPAbs /@ live, pl]],
    IntersectingQ[keys, iSPMissingKeys[]], If[iSPFEQ[], iSPRelinkDialog[Intersection[keys, iSPMissingKeys[]]],
      iSPFail["LinkBroken", iSPL["\:30ce\:30fc\:30c8\:304c\:5143\:306e\:5834\:6240\:306b\:3042\:308a\:307e\:305b\:3093\:3002SourceVaultSlideProjectMissing[] \:3067\:79fb\:52d5\:5148\:306e\:5019\:88dc\:3092\:78ba\:304b\:3081\:3066\:304f\:3060\:3055\:3044",
        "the notebook is not at its place; see SourceVaultSlideProjectMissing[] for candidates"]]],
    FileExistsQ[ref] && ToLowerCase[FileExtension[ref]] === "nb", iSPResult[iSPOpenFront[ref], 1.],
    True, iSPReport[iSPFail["NotFound", iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:304c\:3042\:308a\:307e\:305b\:3093", "there is no slide notebook for this"]]]]];

iSPPickDialog[keys_List] := With[{idx = iSPReadIndex[]}, CreateDialog[
  Column[Join[{iSPText[iSPL["\:958b\:304f\:30b9\:30e9\:30a4\:30c9\:3092\:9078\:3093\:3067\:304f\:3060\:3055\:3044", "Choose the slides to open"], Bold]},
    Map[Function[k, With[{r = iSPRow[k, idx[k]], key = k},
      Row[{iSPLink["\:25b6 " <> iSPShort[r["Title"], 50], (DialogReturn[]; iSPOpenFront[iSPAbs[key]]), r["Path"]],
        iSPText["  " <> iSPVariantLabel[r] <> "  " <> r["Modified"], GrayLevel[0.4]]}]]], keys],
    {iSPButton[iSPL["\:9589\:3058\:308b", "Close"], DialogReturn[]]}], Spacings -> 0.8],
  WindowTitle -> iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8", "Slide notebooks"]]];

(* ---------------- \:4e00\:89a7\:306e\:300c\:30b9\:30e9\:30a4\:30c9NB\:300d\:6b04 (SourceVaultSourcesView / Eagle \:306e\:4e00\:89a7\:304c\:4f7f\:3046) ----------------
   \:65e2\:306b\:3042\:308c\:3070 \:25b6\:3001\:3044\:3064\:3067\:3082 \:ff0b (\:8ad6\:6587 1 \:3064\:306b\:7248\:304c\:3044\:304f\:3064\:3082\:3042\:3063\:3066\:3088\:3044)\:3002\:30c4\:30fc\:30eb\:30c1\:30c3\:30d7\:306b\:306f\:984c\:540d\:3082\:30d1\:30b9\:3082\:51fa\:3055\:306a\:3044 (\:884c\:306e PL \:306f\:8ad6\:6587\:306e\:3082\:306e)\:3002
   "Make" -> False \:306f\:4f5c\:308c\:306a\:3044\:884c (\:5225\:306e Eagle \:30e9\:30a4\:30d6\:30e9\:30ea\:306a\:3069)\:3002"Compact" -> True \:306f\:72ed\:3044\:6b04 (Eagle \:306e\:64cd\:4f5c\:6b04\:3002\:300c\:8a33\:300d\:3068\:540c\:3058\:304f\:3001\:3042\:308c\:3070\:592a\:5b57\:306e\:300c\:30b9\:300d)\:3002 *)
Options[SourceVaultSlideNotebookCell] = {"Make" -> True, "Compact" -> False, "FontFamily" -> Automatic};
SourceVaultSlideNotebookCell[ref_String, OptionsPattern[]] := Block[{$iSPLinkFont = OptionValue["FontFamily"]}, iSPNotebookCell[ref, TrueQ[OptionValue["Make"]], TrueQ[OptionValue["Compact"]]]];
iSPNotebookCell[ref_String, make_, small_] := Module[{n, open, plus},
  If[StringTrim[ref] === "", Return[""]];
  n = Length[iSPKeysFor[ref]];
  With[{r = iSPCanon[ref]},
    open = If[n === 0, Nothing, iSPLink[If[small, Style["\:30b9", Bold], If[n === 1, "\:25b6 \:30b9\:30e9\:30a4\:30c9NB", "\:25b6 \:30b9\:30e9\:30a4\:30c9NB (" <> ToString[n] <> ")"]], SourceVaultOpenSlideNotebook[r],
      iSPL["\:3053\:306e\:8ad6\:6587\:306e\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3092\:958b\:304f (" <> ToString[n] <> " \:4ef6)", "Open the slide notebook of this paper (" <> ToString[n] <> ")"]]];
    plus = If[! make, Nothing, iSPLink[If[small, If[n === 0, "\:30b9", "\:ff0b"], If[n === 0, "\:ff0b \:30b9\:30e9\:30a4\:30c9NB", "\:ff0b"]], SourceVaultMakeSlideNotebook[r, "Interactive" -> True],
      If[n === 0, iSPL["\:3053\:306e\:8ad6\:6587\:306e\:89e3\:8aac\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3092\:4f5c\:308b (\:5834\:6240\:30fb\:679a\:6570\:30fb\:8074\:304d\:624b\:3092\:9078\:3076)", "Make a slide notebook that explains this paper"],
        iSPL["\:5225\:306e\:7248\:304b\:3001\:5225\:306e\:30b9\:30e9\:30a4\:30c9\:3092\:4f5c\:308b", "Make another version or another deck"]]]];
    Which[open === Nothing && plus === Nothing, "", open === Nothing, plus, plus === Nothing, open, True, Row[{open, If[small, "", "  "], plus}]]]];
SourceVaultSlideNotebookCell[___] := "";

(* ---------------- \:8868 ---------------- *)
(* \:8ad6\:6587\:306e\:984c\:540d\:3068 PL \:306f\:3001\:8868\:3092 1 \:56de\:4f5c\:308b\:9593\:3060\:3051\:63a7\:3048\:308b (\:984c\:540d\:3060\:3051\:3092\:9577\:304f\:63a7\:3048\:308b\:3068\:3001\:3042\:3068\:3067 PL \:306e\:4e0a\:304c\:3063\:305f\:8ad6\:6587\:306e\:984c\:540d\:304c\:3001\:5370\:306e\:7121\:3044\:8868\:306b\:51fa\:308b) *)
$iSPSourceMemo = None;
iSPSourceBrief[ref_String] := If[AssociationQ[$iSPSourceMemo], Lookup[$iSPSourceMemo, ref, $iSPSourceMemo[ref] = iSPSourceInfo[ref]], iSPSourceInfo[ref]];
iSPSourceTitle[ref_String] := iSPSourceBrief[ref]["Title"];
(* \:8868\:306e 1 \:884c\:306b\:51fa\:308b\:3082\:306e\:306e PL: \:30ce\:30fc\:30c8\:3068\:3001\:4e26\:3079\:3066\:51fa\:3059\:8ad6\:6587\:306e\:984c\:540d (\:984c\:540d\:306e\:5206\:304b\:3089\:306a\:3044\:8ad6\:6587\:306f\:756a\:53f7\:3057\:304b\:51fa\:306a\:3044\:306e\:3067\:6570\:3048\:306a\:3044) *)
iSPShownPL[r_Association] := iSPMaxPL[Prepend[Select[iSPSourceBrief /@ r["Sources"], #["Title"] =!= "" &], r]];
Options[SourceVaultSlideProjectsView] = {"IncludeSlides" -> False, "Rescan" -> Automatic, "Limit" -> 60};

iSPInstructionFile[nbPath_String] := Module[{dir = DirectoryName[nbPath], base = FileBaseName[nbPath], own, all, id},
  own = FileNameJoin[{dir, base <> "_\:4f5c\:6210\:6307\:793a.md"}];
  If[FileExistsQ[own], Return[own]];
  all = Quiet[FileNames["*_\:4f5c\:6210\:6307\:793a.md", dir]];
  If[! ListQ[all] || all === {}, Return[None]];
  (* \:30ce\:30fc\:30c8\:306e\:540d\:524d\:304c\:5909\:308f\:3063\:3066\:3044\:308b: \:6307\:793a\:66f8\:306b\:66f8\:3044\:305f ID \:3067\:9078\:3076 *)
  id = iSPPeekAny[nbPath]["NotebookId"];
  If[StringQ[id] && id =!= "",
    SelectFirst[all, Function[f, With[{t = Quiet @ Check[ByteArrayToString[ReadByteArray[f], "UTF-8"], ""]}, StringQ[t] && StringContainsQ[t, id]]], None], None]];

(* \:30b5\:30de\:30ea\:30fc: \:4e00\:89a7\:306b\:306f\:982d\:3060\:3051\:3001\:30c4\:30fc\:30eb\:30c1\:30c3\:30d7\:306b\:5168\:6587 (\:7248\:3054\:3068)\:3001\:62bc\:3059\:3068\:8aad\:307f\:3084\:3059\:3044\:7a93 *)
iSPSourceText[r_Association] := Switch[r["SummarySource"],
  "Abstract", iSPL["\:30ce\:30fc\:30c8\:306e\:767a\:8868\:6982\:8981", "the abstract in the notebook"],
  "Generated", iSPL["LLM \:306e\:8981\:7d04 ", "summary by an LLM, "] <> Lookup[r, "SummaryDate", ""],
  "Marked", iSPL["\:767a\:8868\:6982\:8981\:306b\:6a5f\:5bc6\:306e\:5370\:304c\:3042\:308b\:306e\:3067\:51fa\:3057\:307e\:305b\:3093", "the abstract is marked confidential and is not shown"],
  _, iSPL["\:307e\:3060\:3042\:308a\:307e\:305b\:3093", "none yet"]];
(* \:7bb1\:306e\:4e2d\:306e\:65e5\:672c\:8a9e\:306f FE \:304c\:7a7a\:767d\:306e\:6240\:3067\:3057\:304b\:6298\:308a\:8fd4\:3055\:306a\:3044\:306e\:3067\:3001\:5e45\:3067\:5207\:3063\:3066\:6539\:884c\:3092\:5165\:308c\:3066\:304a\:304f (\:82f1\:5358\:8a9e\:306e\:9014\:4e2d\:3067\:306f\:5207\:3089\:306a\:3044) *)
iSPWrap[s_String, w_Integer, max_ : Infinity] := Module[{rest = StringTrim[s], out = {}, cs, n, k, narrow},
  narrow = Function[c, iSPWidth[c] === 1 && StringMatchQ[c, LetterCharacter | DigitCharacter]];
  While[rest =!= "" && Length[out] < max,
    cs = Characters[rest];
    n = If[iSPWidth[rest] <= w, Length[cs], Max[1, LengthWhile[Accumulate[iSPWidth /@ cs], # <= w &]]];
    If[n < Length[cs],
      If[MemberQ[{"\:3001", "\:3002", "\:ff0c", "\:ff0e", "\:ff09", "\:300d", "\:30fb"}, cs[[n + 1]]], n++];
      If[n < Length[cs] && narrow[cs[[n]]] && narrow[cs[[n + 1]]], k = n; While[k > 1 && narrow[cs[[k]]], k--]; If[k > n/2, n = k]]];
    AppendTo[out, StringTrim[StringJoin[Take[cs, n]]]]; rest = StringTrim[StringJoin[Drop[cs, n]]]];
  If[rest =!= "", out[[-1]] = StringDrop[out[[-1]], -1] <> "\:2026"];
  StringRiffle[out, "\n"]];
iSPSummaryRows[nbs_List] := DeleteDuplicatesBy[Select[nbs, #["Summary"] =!= "" &], #["Summary"] &];
iSPSummaryTip[nbs_List] := With[{rows = iSPSummaryRows[nbs]}, Style[StringRiffle[
    Map[If[Length[rows] > 1, "\:3010" <> iSPVariantLabel[#] <> "\:3011\n", ""] <> iSPWrap[#["Summary"], 72] &, rows], "\n\n"], FontFamily -> iSPFont[]]];
iSPSummaryCell[p_Association] := With[{keys = Lookup[p["Notebooks"], "Path"], s = p["Summary"], tip = iSPSummaryTip[p["Notebooks"]]},
  Which[
    s =!= "", Tooltip[Button[Style[iSPWrap[s, $iSPSummaryWidth, 2], FontFamily -> iSPFont[], FontSize -> 12, LineIndent -> 0], iSPSummaryDialog[keys], Appearance -> "Frameless", Method -> "Queued", Alignment -> Left], tip],
    p["SummarySource"] === "Marked", iSPText[iSPL["(\:6a5f\:5bc6\:306e\:6982\:8981)", "(confidential)"], GrayLevel[0.5]],
    True, ""]];
$iSPSummaryWidth = 56;   (* 1 \:884c\:306e\:5e45 (\:5168\:89d2 = 2)\:30022 \:884c\:307e\:3067 *)
iSPSummaryDialog[keys_List] := With[{idx = iSPReadIndex[]}, With[{rows = iSPFullRow[#, idx[#]] & /@ Select[keys, KeyExistsQ[idx, #] &]},
  CreateDialog[Column[Join[
    Map[Function[r, With[{key = r["Path"], again = r["SummarySource"] === "Generated"}, Column[{
        Row[{iSPLink["\:25b6 " <> iSPShort[r["Title"], 60], (DialogReturn[]; SourceVaultOpenSlideNotebook[key]), key], iSPText["  " <> iSPVariantLabel[r], GrayLevel[0.4]]}],
        If[r["Summary"] === "", Nothing, iSPText[iSPWrap[r["Summary"], 80], 13, LineIndent -> 0]],
        Row[{iSPText[iSPSourceText[r], GrayLevel[0.5], 10],
          If[again, Row[{"  ", iSPLink[iSPL["\:4f5c\:308a\:76f4\:3059", "Make it again"], (DialogReturn[]; iSPMakeSummaries[{key}, True])]}], ""]}]}, Spacings -> 0.6]]], rows],
    {iSPButton[iSPL["\:9589\:3058\:308b", "Close"], DialogReturn[]]}], Spacings -> 1.4], WindowTitle -> iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30b5\:30de\:30ea\:30fc", "Summary of the slides"]]]];

iSPProjectsGrid[projects_List, limit_] := Module[{shown = If[IntegerQ[limit], Take[projects, UpTo[limit]], projects], head, body},
  If[projects === {}, Return[iSPText[iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306f\:307e\:3060\:3042\:308a\:307e\:305b\:3093\:3002\:8ad6\:6587\:306e\:4e00\:89a7\:306e\:300c\:ff0b \:30b9\:30e9\:30a4\:30c9NB\:300d\:3067\:4f5c\:308c\:307e\:3059\:3002",
    "No slide notebooks yet. Make one with \"\:ff0b \:30b9\:30e9\:30a4\:30c9NB\" in a list of papers."], GrayLevel[0.4]]]];
  head = iSPText[#, Bold] & /@ {iSPL["\:30d7\:30ed\:30b8\:30a7\:30af\:30c8", "Project"], iSPL["\:30b5\:30de\:30ea\:30fc", "Summary"], iSPL["\:7248 (\:30af\:30ea\:30c3\:30af\:3067\:958b\:304f)", "Versions"], iSPL["\:8ad6\:6587", "Papers"],
    iSPL["\:72b6\:614b", "Status"], iSPL["\:767a\:8868\:65e5", "Event"], iSPL["\:66f4\:65b0", "Modified"], ""};
  body = Map[Function[p, Module[{first = p["Notebooks"][[1]], md},
      md = If[first["Tier"] === "Project" && first["Notebook"] =!= "", iSPInstructionFile[first["Notebook"]], None];
      With[{key = first["Path"], dir = If[first["Notebook"] === "", "", DirectoryName[first["Notebook"]]], refs = p["Sources"], proj = p["ProjectId"], mdq = StringQ[md]},
        {Tooltip[iSPText[iSPShort[p["Title"], 44]], p["Title"] <> "\n" <> p["Folder"]],
         iSPSummaryCell[p],
         Column[Map[With[{k = #["Path"]}, If[#["Missing"], iSPLink["\:26a0 " <> iSPVariantLabel[#], SourceVaultOpenSlideNotebook[k], iSPL["\:5143\:306e\:5834\:6240\:306b\:3042\:308a\:307e\:305b\:3093", "not at its place"]],
           iSPLink["\:25b6 " <> iSPVariantLabel[#], SourceVaultOpenSlideNotebook[k], k]]] &, p["Notebooks"]], Spacings -> 0.3],
         If[refs === {}, "", Tooltip[iSPText[iSPShort[With[{t = iSPSourceTitle[First[refs]]}, If[t === "", First[refs], t]], 30] <>
             If[Length[refs] > 1, iSPL[" \:307b\:304b", " +"] <> ToString[Length[refs] - 1] <> iSPL["\:7de8", ""], ""]],
           StringRiffle[Map[With[{t = iSPSourceTitle[#]}, If[t === "", #, t]] &, refs], "\n"]]],
         iSPText[p["Status"]], iSPText[If[p["Eventdate"] =!= "", p["Eventdate"], If[p["Deadline"] =!= "", iSPL["\:3006 ", "due "] <> p["Deadline"], ""]]], iSPText[p["Modified"]],
         Row[{iSPLink[iSPL["\:30d5\:30a9\:30eb\:30c0", "Folder"], iSPOpenPath[dir]],
           If[first["Tier"] === "Project", Row[{"  ", iSPLink[iSPL["\:ff0b\:7248", "+ version"], SourceVaultMakeSlideNotebook[refs, "Project" -> key, "Interactive" -> True],
             iSPL["\:540c\:3058\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306b\:3001\:679a\:6570\:3084\:8074\:304d\:624b\:306e\:9055\:3046\:7248\:3092\:4f5c\:308b", "Make another version in the same project"]]}], ""],
           If[mdq, Row[{"  ", iSPLink["Claude", SourceVaultSlideProjectLaunch[key], iSPL["\:4f5c\:6210\:306e\:6307\:793a\:66f8\:3092 Claude Code \:3067\:958b\:304f", "Open the instructions in Claude Code"]]}], ""]}]}]]], shown];
  Column[{Grid[Prepend[body, head], Frame -> All, FrameStyle -> GrayLevel[0.85], Background -> {None, {GrayLevel[0.92], {White}}},
      Alignment -> {Left, Center}, Spacings -> {1.2, 0.7}, BaseStyle -> {FontFamily -> iSPFont[]}],
    If[Length[projects] > Length[shown], iSPText[iSPL["\:5168 ", "Showing "] <> ToString[Length[projects]] <> iSPL[" \:4ef6\:306e\:3046\:3061 ", " projects, first "] <> ToString[Length[shown]] <>
      iSPL[" \:4ef6\:3092\:8868\:793a (\"Limit\" -> All \:3067\:5168\:4ef6)", " (\"Limit\" -> All for all)"], GrayLevel[0.45]], Nothing]}]];

(* ---- \:4e00\:89a7\:306e\:4e2d\:306e\:691c\:7d22 ----
   \:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:3092\:5358\:4f4d\:306b\:7d5e\:308b: \:3069\:306e\:8a9e\:3082\:3001\:540d\:524d\:30fb\:7248\:306e\:984c\:540d\:3068\:547c\:3073\:540d\:30fb\:30b5\:30de\:30ea\:30fc\:30fb\:8074\:304d\:624b\:30fb\:30ad\:30fc\:30ef\:30fc\:30c9\:30fb\:30d5\:30a9\:30eb\:30c0\:3068\:30d5\:30a1\:30a4\:30eb\:306e\:540d\:524d\:30fb\:8ad6\:6587\:306e\:984c\:540d\:306e
   \:3069\:3053\:304b\:306b\:3042\:308b\:3082\:306e\:30021 \:3064\:306e\:7248\:3060\:3051\:306b\:5f53\:305f\:3063\:3066\:3082\:3001\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:7248\:306f\:5168\:90e8\:4e26\:3079\:308b\:3002
   View \:306e query \:3067\:7d5e\:3063\:305f\:884c\:306e\:4e2d\:3060\:3051\:3092\:63a2\:3059\:3002View \:304c\:5148\:306b\:8a18\:9332\:3057\:305f PL \:3092\:8d85\:3048\:308b\:884c\:306f iSPViewBody \:304c\:51fa\:3055\:306a\:3044\:3002 *)
iSPFindWords[text_] := DeleteCases[iSPNameNorm /@ StringSplit[iSPStr[text]], ""];
iSPFindText[p_Association] := StringRiffle[iSPNameNorm /@ Select[Flatten[{p["Title"], iSPSourceTitle /@ p["Sources"],
    Map[{#["Title"], #["Label"], #["Summary"], #["Audience"], #["Variant"], #["Keywords"], StringReplace[#["Path"], StartOfString ~~ "$" ~~ Except["/"] .. ~~ "/" -> ""]} &, p["Notebooks"]]}], StringQ], "\n"];
iSPFindProjects[projects_List, text_] := With[{words = iSPFindWords[text]}, If[words === {}, projects,
  Select[projects, With[{hay = iSPFindText[#]}, AllTrue[words, StringContainsQ[hay, #] &]] &]]];

(* ceiling = \:3053\:306e\:8868\:306e\:30bb\:30eb\:306b\:4ed8\:3051\:305f\:5370\:306e PL\:3002\:8d70\:67fb\:3057\:76f4\:3057\:3066\:5897\:3048\:305f\:308a PL \:306e\:4e0a\:304c\:3063\:305f\:308a\:3057\:305f\:884c\:306f\:3001\:5370\:304c\:8ffd\:3044\:4ed8\:304b\:306a\:3044\:306e\:3067\:3001\:51fa\:3055\:305a\:306b\:6570\:3060\:3051\:3092\:8a00\:3046 *)
iSPViewBody[query_String, old_, limit_, find_ : "", ceiling_ : 1.] := Block[{$iSPSourceMemo = If[AssociationQ[$iSPSourceMemo], $iSPSourceMemo, <||>]}, Module[
  {rows, all, over, projects, miss = Length[iSPMissingKeys[]], finding = iSPFindWords[find] =!= {}, more},
  rows = iSPSelectRows[query, <|"IncludeSlides" -> old, "Missing" -> False|>];
  all = Select[rows, iSPShownPL[#] <= ceiling &]; over = Length[rows] - Length[all];
  all = iSPGroupProjects[all];
  projects = iSPFindProjects[all, find];
  (* \:51fa\:3057\:3066\:3044\:306a\:3044\:300cSlides \:3060\:3051\:300d\:306e\:30c7\:30c3\:30ad (\:691c\:7d22\:306e\:3042\:3044\:3060\:306f\:3001\:5f53\:3066\:306f\:307e\:308b\:3082\:306e\:3060\:3051\:3092\:6570\:3048\:308b) *)
  more = Which[old, 0,
    finding, Count[Flatten[Lookup[iSPFindProjects[iSPGroupProjects[iSPSelectRows[query, <|"IncludeSlides" -> True, "Missing" -> False|>]], find], "Notebooks", {}]], KeyValuePattern["Tier" -> "Slides"]],
    True, Count[Values[iSPReadIndex[]], KeyValuePattern["Tier" -> "Slides"]]];
  Column[{iSPText[iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8", "Slide projects"] <> If[finding,
        iSPL[": \:300c", ": \""] <> StringTrim[find] <> iSPL["\:300d\:306b\:5f53\:3066\:306f\:307e\:308b ", "\" matches "] <> ToString[Length[projects]] <> iSPL[" \:4ef6 (\:5168 ", " of "] <> ToString[Length[all]] <> iSPL[" \:4ef6)", ""],
        " (" <> ToString[Length[projects]] <> iSPL[" \:4ef6\:30fb\:30ce\:30fc\:30c8 ", ", notebooks "] <> ToString[Total[Length[#["Notebooks"]] & /@ projects]] <> ")"], Bold, 14],
    If[miss > 0, Row[{iSPText[iSPL["\:30ea\:30f3\:30af\:5207\:308c " <> ToString[miss] <> " \:4ef6: \:79fb\:52d5\:304b\:6539\:540d\:3092\:3057\:305f\:30ce\:30fc\:30c8\:304c\:3042\:308b\:3088\:3046\:3067\:3059\:3002", ToString[miss] <> " broken link(s): a notebook seems to have been moved or renamed. "], RGBColor[0.72, 0.2, 0.1]],
      iSPLink[iSPL["\:79fb\:52d5\:5148\:3092\:9078\:3093\:3067\:3064\:306a\:304e\:76f4\:3059", "Find and relink"], SourceVaultSlideProjectRelink[]]}], Nothing],
    If[finding && projects === {}, iSPText[iSPL["\:5f53\:3066\:306f\:307e\:308b\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306f\:3042\:308a\:307e\:305b\:3093\:3002[\:5168\:4ef6] \:3067\:5143\:306e\:4e00\:89a7\:306b\:623b\:308a\:307e\:3059\:3002", "No project matches. [All] brings the list back."], GrayLevel[0.4]], iSPProjectsGrid[projects, limit]],
    If[over > 0, iSPText[iSPL["\:3053\:306e\:8868\:306b\:4ed8\:3044\:3066\:3044\:308b\:6a5f\:5bc6\:306e\:5370\:3088\:308a\:516c\:958b\:306e\:7bc4\:56f2\:304c\:72ed\:3044\:30ce\:30fc\:30c8\:304c " <> ToString[over] <> " \:518a\:3042\:308b\:305f\:3081\:3001\:8868\:793a\:3057\:3066\:3044\:307e\:305b\:3093\:3002\:4e00\:89a7\:3092\:958b\:304d\:76f4\:3059\:3068\:8868\:793a\:3055\:308c\:307e\:3059\:3002",
        ToString[over] <> " notebook(s) are more confidential than the mark on this table and are not shown. Open the list again to see them."], RGBColor[0.72, 0.2, 0.1]], Nothing],
    If[more > 0, iSPText[If[finding, iSPL["\:307b\:304b\:306b\:3001\:30ad\:30fc\:30ef\:30fc\:30c9\:304c Slides \:3060\:3051\:306e\:65e2\:5b58\:306e\:30c7\:30c3\:30ad\:306b\:3082\:3001\:5f53\:3066\:306f\:307e\:308b\:3082\:306e\:304c " <> ToString[more] <> " \:4ef6\:3042\:308a\:307e\:3059 (\:4e0a\:306e\:30dc\:30bf\:30f3\:3067\:8868\:793a)\:3002",
        ToString[more] <> " older deck(s) with only the keyword Slides match too (use the button above to show them)."],
      iSPL["\:307b\:304b\:306b\:3001\:30ad\:30fc\:30ef\:30fc\:30c9\:304c Slides \:3060\:3051\:306e\:65e2\:5b58\:306e\:30c7\:30c3\:30ad\:304c " <> ToString[more] <> " \:4ef6\:3042\:308a\:307e\:3059 (\:4e0a\:306e\:30dc\:30bf\:30f3\:3067\:8868\:793a)\:3002",
        ToString[more] <> " older deck(s) have only the keyword Slides (use the button above to show them)."]], GrayLevel[0.45]], Nothing]}, Spacings -> 0.8]]];

(* \:8868\:306e\:4e2d\:8eab\:3068\:30dc\:30bf\:30f3\:306e\:6587\:5b57\:306f\:5148\:306b\:4f5c\:3063\:3066\:304b\:3089 DynamicModule \:306b\:5165\:308c\:308b (\:63cf\:753b\:306e\:4e2d\:3067\:8d70\:67fb\:3057\:306a\:3044\:3002\:30d1\:30c3\:30b1\:30fc\:30b8\:306e\:7121\:3044\:30ab\:30fc\:30cd\:30eb\:3067\:3082\:5d29\:308c\:305a\:306b\:63cf\:3051\:308b) *)
SourceVaultSlideProjectsView[query_String : "", opts : OptionsPattern[]] := Module[{o = iSPOptions[SourceVaultSlideProjectsView, {opts}], s, body0, pl},
  s = iSPEnsureFresh[o["Rescan"]]; If[FailureQ[s], Return[s]];
  (* \:300cSlides \:3082\:300d\:3067\:51fa\:308b\:884c\:3068\:3001\:8ad6\:6587\:306e\:984c\:540d\:3082\:542b\:3081\:305f PL \:3092\:5148\:306b\:8a18\:9332\:3059\:308b\:3002\:3042\:3068\:306e\:63cf\:304d\:76f4\:3057\:3067\:306f\:3001\:3053\:308c (c0) \:3092\:8d85\:3048\:308b\:884c\:3092\:51fa\:3055\:306a\:3044 *)
  Block[{$iSPSourceMemo = <||>},
    pl = Max[Prepend[iSPShownPL /@ iSPSelectRows[query, <|"IncludeSlides" -> True, "Missing" -> True|>], 0.]];
    body0 = iSPViewBody[query, TrueQ[o["IncludeSlides"]], o["Limit"], "", pl]];
  iSPView[With[{l0 = iSPIdLabel[], m0 = iSPSummaryLabel[], b0 = body0,
      t0 = iSPL["ID \:306e\:7121\:3044\:30ce\:30fc\:30c8\:306f\:3001\:79fb\:52d5\:3084\:6539\:540d\:306e\:3042\:3068\:306b\:4e2d\:8eab\:3092\:76f4\:3059\:3068\:898b\:5931\:3044\:307e\:3059\:3002\:30d8\:30c3\:30c0\:306b ID \:3092\:66f8\:304d\:8db3\:3057\:307e\:3059", "Without an id, a notebook that was moved and then edited cannot be followed"],
      t1 = iSPL["\:767a\:8868\:6982\:8981\:306e\:30bb\:30eb\:304c\:7121\:3044\:30ce\:30fc\:30c8\:306e\:8981\:7d04\:3092 LLM \:3067\:4f5c\:308a\:307e\:3059", "Summarize the notebooks that have no abstract cell, with an LLM"], q = query, old0 = TrueQ[o["IncludeSlides"]], lim = o["Limit"], c0 = pl,
      h0 = If[StringTrim[query] === "", iSPL["\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:540d\:30fb\:30b5\:30de\:30ea\:30fc\:3067\:691c\:7d22", "Search names and summaries"],
        iSPL["\:300c" <> StringTrim[query] <> "\:300d\:306e\:4e00\:89a7\:306e\:4e2d\:3092\:691c\:7d22", "Search within \"" <> StringTrim[query] <> "\""]]},
    (* find = \:6b04\:306b\:5165\:308c\:305f\:6587\:5b57\:3001cur = \:3044\:307e\:52b9\:3044\:3066\:3044\:308b\:691c\:7d22\:3002\:6b04\:3092\:66f8\:304d\:63db\:3048\:305f\:3060\:3051\:3067\:306f\:3001\:307b\:304b\:306e\:30dc\:30bf\:30f3\:306e\:7d50\:679c\:306f\:5909\:308f\:3089\:306a\:3044 *)
    DynamicModule[{body = b0, old = old0, note = "", idl = l0, sml = m0, find = "", cur = ""},
      Column[{Row[{
          InputField[Dynamic[find], String, FieldHint -> h0, ImageSize -> 320, BaseStyle -> {FontFamily -> iSPFont[]}], " ",
          Button[iSPText[iSPL["\:691c\:7d22", "Search"]], With[{b = iSPViewBody[q, old, lim, find, c0]}, cur = find; note = ""; body = b], Method -> "Queued"], " ",
          Button[iSPText[iSPL["\:5168\:4ef6", "All"]], With[{b = iSPViewBody[q, old, lim, "", c0]}, find = ""; cur = ""; note = ""; body = b], Method -> "Queued"]}],
        Row[{
          Button[iSPText[iSPL["\:8d70\:67fb\:3057\:76f4\:3059", "Rescan"]], (note = iSPL["\:8d70\:67fb\:3057\:3066\:3044\:307e\:3059\:2026", "scanning\:2026"];
            With[{r = SourceVaultSlideProjectScan[]}, note = iSPScanText[r]]; body = iSPViewBody[q, old, lim, cur, c0]; idl = iSPIdLabel[]; sml = iSPSummaryLabel[]), Method -> "Queued"], " ",
          Button[iSPText[iSPL["\:76ee\:5370\:306e\:7121\:3044\:53e4\:3044\:30b9\:30e9\:30a4\:30c9\:3082 / \:96a0\:3059", "Show / hide unmarked decks"]], (old = ! old; body = iSPViewBody[q, old, lim, cur, c0]), Method -> "Queued"], " ",
          Dynamic[If[idl === "", "", Tooltip[Button[idl,
              With[{r = Block[{$iSPProgress = (note = iSPL["ID \:3092\:4ed8\:3051\:3066\:3044\:307e\:3059\:2026 ", "adding ids\:2026 "] <> ToString[#1] <> " / " <> ToString[#2]) &}, iSPGiveIds[]]},
                If[r =!= None, note = iSPIdText[r]; body = iSPViewBody[q, old, lim, cur, c0]; idl = iSPIdLabel[]]], Method -> "Queued"], t0]], TrackedSymbols :> {idl}], " ",
          Dynamic[If[sml === "", "", Tooltip[Button[sml,
              With[{r = Block[{$iSPProgress = (note = iSPL["\:30b5\:30de\:30ea\:30fc\:3092\:4f5c\:3063\:3066\:3044\:307e\:3059\:2026 ", "making summaries\:2026 "] <> ToString[#1] <> " / " <> ToString[#2]) &}, iSPMakeSummaries[iSPNoSummaryKeys[], False]]},
                If[r =!= None, note = iSPSummaryText[r]; body = iSPViewBody[q, old, lim, cur, c0]; sml = iSPSummaryLabel[]]], Method -> "Queued"], t1]], TrackedSymbols :> {sml}], "  ",
          iSPText[Dynamic[note, TrackedSymbols :> {note}], GrayLevel[0.45]]}],
        Dynamic[body, TrackedSymbols :> {body}]}, Spacings -> 0.8], SaveDefinitions -> False]], pl]];
iSPIdLabel[] := With[{n = Length[iSPNoIdKeys[]]}, If[n === 0, "", iSPText[iSPL["\:79fb\:52d5\:3092\:8ffd\:3046 ID \:3092\:4ed8\:3051\:308b (", "Add tracking IDs ("] <> ToString[n] <> iSPL[" \:518a)", ")"]]]];
(* \:5229\:7528\:8005\:306e\:30ce\:30fc\:30c8\:306b\:66f8\:304f\:306e\:3067\:3001\:62bc\:3057\:305f\:3042\:3068\:306b\:4e00\:5ea6\:78ba\:304b\:3081\:308b\:3002\:3084\:3081\:305f\:3089 None *)
iSPGiveIds[] := With[{n = Length[iSPNoIdKeys[]]}, If[TrueQ[ChoiceDialog[iSPText[iSPL["\:4e00\:89a7\:306e " <> ToString[n] <> " \:518a\:306e\:30ce\:30fc\:30c8\:306e\:30d8\:30c3\:30c0\:306b ID \:3092\:66f8\:304d\:8db3\:3057\:307e\:3059\:3002\:30b9\:30e9\:30a4\:30c9\:306e\:4e2d\:8eab\:306f\:5909\:308f\:308a\:307e\:305b\:3093\:3002\n\:958b\:3044\:3066\:3044\:308b\:30ce\:30fc\:30c8\:306f\:98db\:3070\:3057\:307e\:3059\:30021 \:518a\:306b 2\:301c3 \:79d2\:304b\:304b\:308a\:307e\:3059\:3002",
    "An id is added to the header of " <> ToString[n] <> " notebook(s). The slides do not change.\nNotebooks that are open are skipped. Each takes two or three seconds."]],
  {iSPL["\:4ed8\:3051\:308b", "Add"] -> True, iSPL["\:3084\:3081\:308b", "Cancel"] -> False}]], SourceVaultSlideProjectRegister[All], None]];
iSPIdText[r_] := If[FailureQ[r], iSPFailureText[r], iSPL["ID \:3092\:4ed8\:3051\:305f\:30ce\:30fc\:30c8 ", "ids added: "] <> ToString[r["Registered"]] <> If[r["Open"] > 0, iSPL["\:30fb\:958b\:3044\:3066\:3044\:308b\:306e\:3067\:98db\:3070\:3057\:305f ", ", open and skipped: "] <> ToString[r["Open"]], ""] <>
  If[r["Failed"] > 0, iSPL["\:30fb\:66f8\:3051\:306a\:304b\:3063\:305f ", ", failed: "] <> ToString[r["Failed"]], ""]];
iSPSummaryLabel[] := With[{n = If[iSPDef[SourceVault`SourceVaultNotebookSummary], Length[iSPNoSummaryKeys[]], 0]},
  If[n === 0, "", iSPText[iSPL["\:30b5\:30de\:30ea\:30fc\:3092\:4f5c\:308b (", "Make summaries ("] <> ToString[n] <> iSPL[" \:518a)", ")"]]]];
(* LLM \:3092\:4f7f\:3046\:306e\:3067\:78ba\:304b\:3081\:308b\:3002\:30af\:30e9\:30a6\:30c9\:3078\:9001\:308b\:306e\:306f\:3001\:516c\:958b\:306e\:5ba3\:8a00\:304c\:3042\:308b\:30ce\:30fc\:30c8\:3092\:3001\:5229\:7528\:8005\:304c\:9078\:3093\:3060\:3068\:304d\:3060\:3051\:3002\:3084\:3081\:305f\:3089 None *)
iSPMakeSummaries[keys_List, force_] := Module[{open = Count[Lookup[iSPReadIndex[], keys], KeyValuePattern["CloudPublishable" -> True]], how},
  how = ChoiceDialog[iSPText[iSPL[ToString[Length[keys]] <> " \:518a\:306e\:30ce\:30fc\:30c8\:3092\:624b\:5143\:306e LLM \:3067\:8981\:7d04\:3057\:307e\:3059\:30021 \:518a\:306b\:6570\:5341\:79d2\:304b\:304b\:308a\:3001\:305d\:306e\:9593\:30ab\:30fc\:30cd\:30eb\:306f\:4f7f\:3048\:307e\:305b\:3093\:3002",
      ToString[Length[keys]] <> " notebook(s) are summarized by the local LLM. Each takes tens of seconds, and the kernel is busy meanwhile."] <>
      If[open > 0, "\n" <> iSPL["\:516c\:958b\:306e\:5ba3\:8a00\:304c\:3042\:308b " <> ToString[open] <> " \:518a\:306f\:3001\:624b\:5143\:306e LLM \:304c\:4f7f\:3048\:306a\:3044\:3068\:304d\:306b\:30af\:30e9\:30a6\:30c9\:306e LLM \:3067\:4f5c\:308b\:3053\:3068\:3082\:3067\:304d\:307e\:3059\:3002",
        ToString[open] <> " of them are declared public and can also be summarized by a cloud LLM when the local one is not available."], ""]],
    Join[{iSPL["\:624b\:5143\:306e LLM \:3060\:3051\:3067\:4f5c\:308b", "Local LLM only"] -> "Deny"}, If[open > 0, {iSPL["\:30af\:30e9\:30a6\:30c9\:3082\:4f7f\:3063\:3066\:3088\:3044", "Cloud allowed"] -> "Allow"}, {}], {iSPL["\:3084\:3081\:308b", "Cancel"] -> None}]];
  If[! StringQ[how], None, iSPSummarize[keys, force, how]]];
iSPSummaryReason[why_String] := Which[
  StringStartsQ[why, "LocalLLMUnavailable"] || why === "PrivateModelUnavailable" || StringStartsQ[why, "LLM"], iSPL["\:624b\:5143\:306e LLM \:304b\:3089\:7b54\:3048\:304c\:3042\:308a\:307e\:305b\:3093", "no answer from the local LLM"],
  why === "BothLocalAndCloudFailed", iSPL["\:624b\:5143\:306e LLM \:3082\:30af\:30e9\:30a6\:30c9\:3082\:7b54\:3048\:304c\:3042\:308a\:307e\:305b\:3093", "no answer from the local LLM or the cloud"],
  why === "SummaryContainsPrivateInfo", iSPL["\:500b\:4eba\:60c5\:5831\:3089\:3057\:3044\:6587\:5b57\:304c\:5165\:3063\:305f\:306e\:3067\:6368\:3066\:307e\:3057\:305f", "the text was dropped: it seems to contain personal data"],
  True, why];
iSPSummaryText[r_] := If[FailureQ[r], iSPFailureText[r], iSPL["\:4f5c\:3063\:305f\:30b5\:30de\:30ea\:30fc ", "summaries made: "] <> ToString[r["Made"]] <>
  If[r["Failed"] > 0, iSPL["\:30fb\:4f5c\:308c\:306a\:304b\:3063\:305f ", ", failed: "] <> ToString[r["Failed"]] <> " (" <> StringRiffle[iSPSummaryReason /@ Keys[r["Reasons"]], "\:3001"] <> ")", ""]];
iSPScanText[r_] := If[FailureQ[r], iSPFailureText[r],
  iSPL["\:8d70\:67fb: ", "scan: "] <> ToString[r["Files"]] <> iSPL[" \:30d5\:30a1\:30a4\:30eb\:30fb", " files, "] <> ToString[r["Seconds"]] <> iSPL[" \:79d2", " s"] <>
    If[r["Added"] > 0, iSPL["\:30fb\:65b0\:3057\:304f\:8f09\:305b\:305f ", ", added "] <> ToString[r["Added"]], ""] <> If[r["Relinked"] > 0, iSPL["\:30fb\:79fb\:52d5\:3092\:8ffd\:3063\:305f ", ", relinked "] <> ToString[r["Relinked"]], ""] <>
    If[r["Missing"] > 0, iSPL["\:30fb\:30ea\:30f3\:30af\:5207\:308c ", ", broken "] <> ToString[r["Missing"]], ""]];

(* ---------------- \:3064\:306a\:304e\:76f4\:3059\:7a93 ---------------- *)
SourceVaultSlideProjectRelink[] := Module[{s = SourceVaultSlideProjectScan[], keys},
  If[FailureQ[s], Return[iSPReport[s]]];
  keys = iSPMissingKeys[];
  Which[! iSPFEQ[], SourceVaultSlideProjectMissing["Rescan" -> False],
    keys === {}, iSPSay[iSPL["\:30ea\:30f3\:30af\:5207\:308c\:306f\:3042\:308a\:307e\:305b\:3093\:3002", "There are no broken links."]],
    True, iSPRelinkDialog[keys]]];
iSPRelinkAct[key_String, new_] := Module[{r = SourceVaultSlideProjectRelink[key, new], rest},
  If[FailureQ[r], Return[iSPReport[r]]];
  rest = iSPMissingKeys[];
  If[rest =!= {}, iSPRelinkDialog[rest]]; r];
iSPAskFile[] := With[{d = First[Select[Lookup[iSPRoots[], {"$offWork", "$onWork", "$packageDirectory"}], StringQ], $HomeDirectory]},
  Quiet[SystemDialogInput["FileOpen", {FileNameJoin[{d, ""}], {"Notebook" -> {"*.nb"}}}]]];
(* \:5019\:88dc\:3092\:5148\:306b\:6c42\:3081\:3066\:304b\:3089\:7a93\:3092\:4f5c\:308b\:30021 \:4ef6\:305a\:3064\:6c7a\:3081\:3001\:6b8b\:308a\:304c\:3042\:308c\:3070\:7a93\:3092\:958b\:304d\:76f4\:3059 *)
iSPRelinkDialog[keys_List] := With[{rows = iSPMissingRows[Take[keys, UpTo[8]]], total = Length[keys]}, CreateDialog[
  Pane[Column[Join[
    {iSPText[iSPL["\:79fb\:52d5\:304b\:6539\:540d\:3092\:3057\:305f\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3092\:3064\:306a\:304e\:76f4\:3059", "Relink moved or renamed slide notebooks"], Bold, 14],
     iSPText[iSPL["$onWork\:30fb$offWork\:30fb$packageDirectory \:306e\:4e2d\:3060\:3051\:3092\:63a2\:3057\:3066\:3044\:307e\:3059\:3002", "Only $onWork, $offWork and $packageDirectory are searched."], GrayLevel[0.4]]},
    Map[Function[r, With[{key = r["Path"]}, Framed[Column[Join[
        {iSPText[r["Title"], Bold], iSPText[iSPL["\:5143\:306e\:5834\:6240: ", "was at: "] <> key, GrayLevel[0.4]]},
        If[r["Candidates"] === {}, {iSPText[iSPL["\:5019\:88dc\:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093\:3002", "No candidate was found."]]},
          Map[Function[c, With[{abs = c["Notebook"]},
            Row[{iSPButton[iSPL["\:3053\:3053\:306b\:3064\:306a\:3050", "Relink here"], (DialogReturn[]; iSPRelinkAct[key, abs])], "  ", iSPText[c["Path"]],
              iSPText["  (" <> StringRiffle[iSPReasonText /@ c["Reasons"], "\:30fb"] <> ")", GrayLevel[0.4]]}]]], r["Candidates"]]],
        {Row[{iSPButton[iSPL["\:30d5\:30a1\:30a4\:30eb\:3092\:9078\:3076\:2026", "Choose a file\:2026"], With[{f = iSPAskFile[]}, If[StringQ[f], DialogReturn[]; iSPRelinkAct[key, f]]]], "  ",
          iSPButton[iSPL["\:4e00\:89a7\:304b\:3089\:5916\:3059 (\:30d5\:30a1\:30a4\:30eb\:306f\:6d88\:3055\:306a\:3044)", "Remove from the list (no file is deleted)"], (DialogReturn[]; iSPRelinkAct[key, None])]}]}], Spacings -> 0.6],
        FrameStyle -> GrayLevel[0.8], RoundingRadius -> 4]]], rows],
    {If[total > Length[rows], iSPText[iSPL["\:307b\:304b ", "and "] <> ToString[total - Length[rows]] <> iSPL[" \:4ef6", " more"], GrayLevel[0.4]], Nothing],
     iSPButton[iSPL["\:3042\:3068\:3067", "Later"], DialogReturn[]]}], Spacings -> 1], ImageSize -> {Automatic, UpTo[640]}, Scrollbars -> {False, Automatic}, AppearanceElements -> {}],
  WindowTitle -> iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:306e\:3064\:306a\:304e\:76f4\:3057", "Relink slide notebooks"]]];

(* ---------------- \:8ad6\:6587\:306e\:89e3\:6c7a ---------------- *)
iSPSourceInfo[ref_String] := Module[{r = $Failed, c = iSPCanon[ref]},
  If[Length[DownValues[SourceVault`PaperNBPrivate`iPNResolveSource]] > 0,
    r = Quiet @ Check[SourceVault`PaperNBPrivate`iPNResolveSource[c], $Failed]];
  If[! AssociationQ[r], r = <|"Status" -> "Unresolved"|>];
  <|"Ref" -> c, "Status" -> iSPStr[Lookup[r, "Status", "Unresolved"]], "Title" -> iSPStr[Lookup[r, "Title", ""]], "URL" -> iSPStr[Lookup[r, "URL", ""]],
    "File" -> iSPStr[Lookup[r, "File", ""]], "PrivacyLevel" -> With[{p = Lookup[r, "PrivacyLevel", 1.]}, If[NumericQ[p], N[p], 1.]]|>];

(* ---------------- \:30d5\:30a9\:30eb\:30c0\:306e\:540d\:524d: yyyymmdd-\:77ed\:3044\:984c\:540d ---------------- *)
iSPWidth[s_String] := Total[If[# > 11903 && ! (65377 <= # <= 65439), 2, 1] & /@ ToCharacterCode[s]];
iSPCutWidth[s_String, w_Integer] := Module[{cs = Characters[s], acc, n},
  If[iSPWidth[s] <= w, Return[s]];
  acc = Accumulate[iSPWidth /@ cs]; n = LengthWhile[acc, # <= w &];
  (* \:82f1\:5358\:8a9e\:306e\:9014\:4e2d\:3067\:306f\:5207\:3089\:306a\:3044 *)
  With[{head = StringJoin[Take[cs, n]]},
    If[n < Length[cs] && StringMatchQ[cs[[n]], LetterCharacter] && StringMatchQ[cs[[n + 1]], LetterCharacter] && iSPWidth[cs[[n]]] === 1 && iSPWidth[cs[[n + 1]]] === 1,
      With[{sp = StringPosition[head, " "]}, If[sp =!= {} && sp[[-1, 1]] > Length[cs]/8 && sp[[-1, 1]] > n/2, StringTake[head, sp[[-1, 1]] - 1], head]], head]]];
iSPSafeName[s_String] := StringTrim[StringReplace[StringReplace[Quiet @ Check[CharacterNormalize[s, "NFKC"], s],
  {"\\" | "/" | ":" | "*" | "?" | "\"" | "<" | ">" | "|" | "\n" | "\r" | "\t" | "$" -> " "}], Whitespace -> " "], (" " | "." | "-" | "_" | ",") ..];
iSPShortTitle[title_String, w_Integer : 40] := Module[{t = StringTrim[StringReplace[title, Whitespace -> " "]], main},
  (* \:526f\:984c\:3092\:843d\:3068\:3059: \:672c\:984c\:3060\:3051\:3067\:898b\:3066\:308f\:304b\:308b\:9577\:3055\:304c\:3042\:308b\:3068\:304d *)
  main = First[StringSplit[t, ": " | "\:ff1a" | " - " | " \:2013 " | " \:2014 " | "\:2015\:2015" | " ~ " | "\:301c"], t];
  If[iSPWidth[main] >= 10, t = main];
  t = StringTrim[iSPCutWidth[iSPSafeName[t], w], (" " | "." | "-" | "_" | ",") ..];
  If[t === "", "slides", t]];
iSPDefaultFolderName[title_String] := DateString[{"Year", "Month", "Day"}] <> "-" <> iSPShortTitle[title];
iSPDefaultTitle[infos_List] := Module[{ts = Select[Map[#["Title"] &, infos], # =!= "" &]},
  Which[ts === {}, "", Length[infos] === 1, First[ts], True, iSPShortTitle[First[ts], 60] <> iSPL[" \:307b\:304b", " and "] <> ToString[Length[infos] - 1] <> iSPL["\:7de8", " more"]]];
iSPUniqueDir[dir_String] := If[! FileExistsQ[dir], dir, Module[{i = 2}, While[FileExistsQ[dir <> "-" <> ToString[i]], i++]; dir <> "-" <> ToString[i]]];
iSPUniqueNB[dir_String, base_String] := Module[{f = FileNameJoin[{dir, base <> ".nb"}], i = 2},
  While[FileExistsQ[f], f = FileNameJoin[{dir, base <> "_v" <> ToString[i] <> ".nb"}]; i++]; f];

(* ---------------- \:6307\:793a\:66f8\:3068\:8d77\:52d5\:306e\:4e00\:6587 (\:6587\:9762\:306f Claude Directives/skills/slide-notebook-from-papers/\:3002rules/02\:30fb03) ---------------- *)
$iSPSkill = "slide-notebook-from-papers";
iSPTemplate[name_String] := Module[{roots, f, t},
  roots = If[iSPDef[ClaudeDirectives`ClaudeFindDirectiveRoots], Quiet @ Check[ClaudeDirectives`ClaudeFindDirectiveRoots[], {}], {}];
  roots = DeleteDuplicates[Append[Select[Flatten[{roots}], StringQ], FileNameJoin[{$iSPPackageDir, "Claude Directives"}]]];
  f = SelectFirst[Map[FileNameJoin[{#, "skills", $iSPSkill, name}] &, roots], FileExistsQ, None];
  t = If[StringQ[f], Quiet @ Check[ByteArrayToString[ReadByteArray[f], "UTF-8"], $Failed], $Failed];
  If[StringQ[t] && StringTrim[t] =!= "", StringReplace[t, "\r\n" -> "\n"],
    iSPFail["TemplateMissing", iSPL["\:6307\:793a\:6587\:306e\:96db\:5f62 `1` \:304c\:3042\:308a\:307e\:305b\:3093 (Claude Directives/skills/`2`)", "the instruction template `1` is missing (Claude Directives/skills/`2`)"], {name, $iSPSkill}]]];
(* {{#\:540d\:524d}} \:2026 {{/\:540d\:524d}} \:306f\:5024\:304c\:7a7a\:306a\:3089\:6d88\:3059\:3002\:5024\:306e\:4e2d\:306e {{\:2026}} \:306f\:7f6e\:304d\:63db\:3048\:306a\:3044 (\:6700\:5f8c\:306b 1 \:56de\:3060\:3051\:7f6e\:304d\:63db\:3048\:308b) *)
iSPFill[template_String, vals_Association] := Module[{t = template},
  KeyValueMap[Function[{k, v}, Module[{open = "{{#" <> k <> "}}", close = "{{/" <> k <> "}}"},
    t = If[v === "", StringReplace[t, Shortest[open ~~ ___ ~~ close] ~~ ("\n" | "") -> ""],
      StringReplace[t, {open ~~ "\n" -> "", close ~~ "\n" -> "", open -> "", close -> ""}]]]], vals];
  StringReplace[t, KeyValueMap[("{{" <> #1 <> "}}" -> #2) &, vals]]];

(* \:8ad6\:6587\:3068\:540c\:3058\:5185\:5bb9\:306e\:30ce\:30fc\:30c8 (\:7ffb\:8a33NB\:3002\:539f\:6587\:304c\:540c\:3058\:8a00\:8a9e\:306a\:3089\:69cb\:9020\:5316\:3060\:3051)\:3002\:5225\:306e\:6587\:732e\:3067\:306f\:306a\:3044\:306e\:3067\:3001\:756a\:53f7\:306f\:4ed8\:3051\:305a\:306b\:8ad6\:6587\:306e\:884c\:3078\:6dfb\:3048\:308b\:3002
   \:8ad6\:6587\:306f\:6e21\:305b\:308b\:306e\:306b\:30ce\:30fc\:30c8\:306e\:65b9\:304c\:30af\:30e9\:30a6\:30c9\:306e\:4e0a\:9650\:3092\:8d85\:3048\:3066\:3044\:308c\:3070\:8f09\:305b\:306a\:3044 (\:6307\:793a\:66f8\:3082\:9aa8\:7d44\:307f\:306e\:30ce\:30fc\:30c8\:3082 Claude \:304c\:8aad\:3080) *)
iSPTranslation[s_Association] := Module[{e = None, pl, failed},
  If[Length[DownValues[SourceVault`PaperNBPrivate`iPNEntry]] > 0, e = Quiet[SourceVault`PaperNBPrivate`iPNEntry[s["Ref"], $Language]]];
  If[! AssociationQ[e] || ! StringQ[Lookup[e, "Notebook", None]] || e["Notebook"] === "" || ! FileExistsQ[e["Notebook"]], Return[None]];
  pl = Lookup[e, "PrivacyLevel", 1.]; pl = If[NumericQ[pl], N[pl], 1.];
  If[iSPCloudOKQ[s["PrivacyLevel"]] && ! iSPCloudOKQ[pl], Return[None]];
  failed = Lookup[e, "FailedPages", {}];
  <|"File" -> e["Notebook"], "Translated" -> Lookup[e, "Translated", True] =!= False, "FailedPages" -> If[ListQ[failed], Select[failed, IntegerQ], {}]|>];
iSPTranslationNote[t_Association] := If[t["Translated"],
  iSPL["\:7ffb\:8a33NB (\:540c\:3058\:8ad6\:6587\:306e\:65e5\:672c\:8a9e\:7248\:3002\:5225\:306e\:6587\:732e\:306b\:306f\:6570\:3048\:306a\:3044)", "translated notebook (the same paper, not another reference)"],
  iSPL["\:69cb\:9020\:5316\:3057\:305f\:30ce\:30fc\:30c8 (\:540c\:3058\:8ad6\:6587\:306e\:672c\:6587\:3002\:5225\:306e\:6587\:732e\:306b\:306f\:6570\:3048\:306a\:3044)", "structured notebook (the same paper, not another reference)"]];
(* \:6587\:732e\:306e\:30bb\:30eb: # \:306e\:884c\:306f SlideWorkflow \:304c\:6587\:732e\:3068\:3057\:3066\:8aad\:307e\:306a\:3044\:3002\:7d20\:6750\:306f [Pn] \:306e\:53c2\:7167\:304b\:3089\:767b\:9332\:7c3f\:3092\:5f15\:3044\:3066\:6c7a\:307e\:308b\:306e\:3067\:3001\:884c\:306b\:3059\:308b\:3068\:540c\:3058\:8ad6\:6587\:304c 2 \:56de\:7d20\:6750\:306b\:306a\:308b\:3002
   \:30d1\:30b9\:306f PC \:3054\:3068\:306b\:9055\:3046\:306e\:3067\:5f0f\:3067\:66f8\:304f *)
iSPReferenceLines[i_Integer, s_Association] := With[{k = "[P" <> ToString[i] <> "]", t = Lookup[s, "Translation", None]}, Join[
  {k <> " " <> s["Ref"] <> " | " <> s["Title"]},
  If[AssociationQ[t], {"#   " <> k <> iSPL[" \:306e", ": "] <> iSPTranslationNote[t] <> ": NotebookOpen[SourceVaultPaperNotebook[" <> ToString[s["Ref"], InputForm] <> "]]"}, {}]]];

iSPSourceLine[i_Integer, s_Association] := Module[{nb = Lookup[s, "Translation", None], extra = {}},
  If[s["URL"] =!= "", AppendTo[extra, s["URL"]]];
  If[s["File"] =!= "" && FileExistsQ[s["File"]], AppendTo[extra, iSPL["\:539f\:672c ", "file "] <> "`" <> s["File"] <> "`"]];
  If[AssociationQ[nb], AppendTo[extra, iSPTranslationNote[nb] <> " `" <> nb["File"] <> "`" <>
    If[nb["FailedPages"] === {}, "", iSPL[" \:2014 \:6b20\:3051\:3066\:3044\:308b\:30da\:30fc\:30b8: ", " \:2014 missing pages: "] <> StringRiffle[ToString /@ nb["FailedPages"], ", "]]]];
  "- [P" <> ToString[i] <> "] " <> If[s["Title"] =!= "", s["Title"], s["Ref"]] <> " \:2014 `" <> s["Ref"] <> "`" <> If[extra === {}, "", "\n  - " <> StringRiffle[extra, "\n  - "]]];
iSPPathLines[paths_List] := StringRiffle[("- `" <> # <> "`") & /@ paths, "\n"];
iSPOr[v_, alt_String] := With[{s = iSPStr[v]}, If[StringTrim[s] === "", alt, s]];

(* ---------------- \:30af\:30e9\:30a6\:30c9\:3078\:6e21\:305b\:308b\:304b ----------------
   \:56fa\:5b9a\:306e\:6570\:3068\:306f\:6bd4\:3079\:305a\:3001NBAccess \:306b\:30d7\:30ed\:30d0\:30a4\:30c0\:306e\:4e0a\:9650\:3092\:554f\:3046 (\:4e0a\:9650\:3061\:3087\:3046\:3069\:306f\:53ef)\:3002NBAccess \:304c\:7121\:3051\:308c\:3070 0.5 \:672a\:6e80\:3060\:3051\:3002 *)
iSPCloudOKQ[pl_?NumericQ] := If[iSPDef[NBAccess`NBProviderCanAccess], TrueQ[Quiet @ Check[NBAccess`NBProviderCanAccess["claudecode", N[pl]], False]], pl < 0.5];
(* \:30ce\:30fc\:30c8\:306f\:30d8\:30c3\:30c0\:3068\:5ba3\:8a00\:30fb\:7f6e\:304d\:5834\:6240\:304b\:3089\:3002\:305d\:308c\:4ee5\:5916\:306e\:30d5\:30a1\:30a4\:30eb\:306f\:7f6e\:304d\:5834\:6240\:304b\:3089 ($packageDirectory \:306e\:4e2d\:306f 0.5\:3001\:307b\:304b\:306f 1.0) *)
iSPFilePL[path_String] := Module[{p, pd},
  If[! FileExistsQ[path], Return[1.]];
  If[ToLowerCase[FileExtension[path]] === "nb",
    p = Quiet @ Check[NBAccess`NBFileHeaderPeek[iSPAbsName[path], NBAccess`PrivacySpec -> $iSPLevel, "WithoutHeader" -> True], $Failed];
    p = If[AssociationQ[p], Lookup[p, "PrivacyLevel", 1.], 1.];
    Return[If[NumericQ[p], N[p], 1.]]];
  pd = Lookup[iSPRoots[], "$packageDirectory", None];
  If[StringQ[pd] && StringQ[iSPKeyIn[iSPAbsName[path], "$packageDirectory", pd]], 0.5, 1.]];
iSPCloudDenial[infos_List, materials_List] := Module[{bad},
  bad = Join[
    Map[If[iSPCloudOKQ[#["PrivacyLevel"]], Nothing, {If[#["Title"] =!= "", #["Title"], #["Ref"]], #["PrivacyLevel"]}] &, infos],
    Map[With[{pl = iSPFilePL[#]}, If[iSPCloudOKQ[pl], Nothing, {FileNameTake[#], pl}]] &, materials]];
  (* \:6587\:306b\:984c\:540d\:3068\:30d5\:30a1\:30a4\:30eb\:540d\:304c\:5165\:308b\:306e\:3067\:3001\:65ad\:308b\:3068\:304d\:3082\:305d\:306e PL \:3092\:8a18\:9332\:3059\:308b *)
  If[bad === {}, None,
    iSPResult[iSPFail["AccessLevelExceeded", iSPL["\:6b21\:306e\:3082\:306e\:306f\:516c\:958b\:306e\:7bc4\:56f2\:304c\:30af\:30e9\:30a6\:30c9\:306e\:4e0a\:9650\:3092\:8d85\:3048\:3066\:3044\:308b\:305f\:3081\:3001Claude \:306b\:306f\:6e21\:305b\:307e\:305b\:3093: `1`\:3002\:7d20\:6750\:306e\:30ce\:30fc\:30c8\:306a\:3089\:3001\:516c\:958b\:3057\:3066\:3088\:3044\:3082\:306e\:306b Public \:306e\:5ba3\:8a00\:3092\:4ed8\:3051\:308b\:304b\:3001\:7d20\:6750\:304b\:3089\:5916\:3057\:3066\:304f\:3060\:3055\:3044\:3002Mathematica \:306e SlideWorkflow \:30d1\:30ec\:30c3\:30c8\:3067\:4f5c\:308b\:65b9\:6cd5\:306f\:4f7f\:3048\:307e\:3059\:3002",
      "These are above the limit for the cloud and cannot be given to Claude: `1`. Declare a material notebook Public if it may be, or leave it out. The SlideWorkflow palette in Mathematica can still be used."],
      {StringRiffle[Map[iSPShort[First[#], 40] <> " (PL " <> ToString[NumberForm[Last[#], {4, 2}]] <> ")" &, bad], ", "]}, <|"Count" -> Length[bad]|>], Max[Last /@ bad]]]];

(* ---------------- \:8d77\:52d5 ----------------
   Claude \:30c7\:30b9\:30af\:30c8\:30c3\:30d7\:30a2\:30d7\:30ea\:306e Code \:3092\:3001\:5165\:529b\:6b04\:306b\:4e00\:6587\:304c\:5165\:3063\:305f\:72b6\:614b\:3067\:958b\:304f (\:9001\:4fe1\:306f\:5229\:7528\:8005)\:3002\:4f5c\:696d\:30d5\:30a9\:30eb\:30c0\:306f $packageDirectory
   (slide-deck \:30b9\:30ad\:30eb\:3068 SourceVault \:304c\:3042\:308b)\:3002ScheduledTask \:306e\:4e2d\:3067\:306f\:958b\:3051\:306a\:3044\:306e\:3067\:3001\:30dc\:30bf\:30f3 (Queued) \:304b\:76f4\:63a5\:306e\:8a55\:4fa1\:304b\:3089\:547c\:3076\:3002 *)
iSPLaunchURL[prompt_String] := "claude://code/new?q=" <> URLEncode[prompt] <> "&folder=" <>
  URLEncode[StringDelete[Lookup[iSPRoots[], "$packageDirectory", $iSPPackageDir], ("\\" | "/") .. ~~ EndOfString]];
If[! ValueQ[$iSPOpenURL], $iSPOpenURL = SystemOpen];   (* \:8a66\:9a13\:3067\:5dee\:3057\:66ff\:3048\:308b *)
(* \:30ce\:30fc\:30c8\:306f\:6307\:793a\:66f8\:3068\:540c\:3058\:30d5\:30a9\:30eb\:30c0\:306a\:306e\:3067\:540d\:524d\:3060\:3051\:3092\:66f8\:304f: \:65e5\:672c\:8a9e\:306f 1 \:5b57\:304c\:30ea\:30f3\:30af\:3067 9 \:5b57\:306b\:306a\:308a\:3001Windows \:304c\:958b\:3051\:308b\:30ea\:30f3\:30af\:306f\:7d04 2000 \:5b57\:307e\:3067 *)
iSPPrompt[mdFile_String, nbFile_String] := With[{t = iSPTemplate["launch-prompt.md"]},
  If[FailureQ[t], t, StringTrim[iSPFill[t, <|"InstructionFile" -> mdFile, "NotebookFile" -> FileNameTake[nbFile]|>]]]];
iSPStart["ClaudeCode", nb_String, md_String] := Module[{prompt = iSPPrompt[md, nb], url},
  If[FailureQ[prompt], Return[prompt]];
  url = iSPLaunchURL[prompt];
  With[{r = Quiet @ Check[$iSPOpenURL[url], $Failed]},
    If[r === $Failed, iSPFail["LaunchFailed", iSPL["Claude \:306e\:30a2\:30d7\:30ea\:3092\:958b\:3051\:307e\:305b\:3093\:3067\:3057\:305f\:3002\:6307\:793a\:6587\:3092\:5199\:3057\:3066\:4f7f\:3063\:3066\:304f\:3060\:3055\:3044", "could not open the Claude app; copy the prompt instead"], {}, <|"Prompt" -> prompt|>],
      <|"Status" -> "Opened", "Method" -> "ClaudeCode", "Prompt" -> prompt, "URL" -> url|>]]];
iSPStart["Notebook", nb_String, _] := (iSPOpenFront[nb];
  If[iSPFEQ[] && iSPDef[SlideWorkflow`ShowSlidePalette], Quiet @ Check[SlideWorkflow`ShowSlidePalette[], Null]];
  <|"Status" -> "Opened", "Method" -> "Notebook", "PaletteLoaded" -> iSPDef[SlideWorkflow`ShowSlidePalette]|>);
iSPStart[m_, _, _] := iSPFail["UnknownLaunchMethod", iSPL["\:59cb\:3081\:65b9 `1` \:306f\:3042\:308a\:307e\:305b\:3093 (\"ClaudeCode\" \:304b \"Notebook\")", "unknown launch method `1` (\"ClaudeCode\" or \"Notebook\")"], {m}];

Options[SourceVaultSlideProjectLaunch] = {"Method" -> "ClaudeCode", "Confirmed" -> False};
SourceVaultSlideProjectLaunch[ref_String, OptionsPattern[]] := Module[{idx = iSPReadIndex[], keys, abs, md, method = OptionValue["Method"], p, h, infos, mats, denied},
  keys = iSPFindKeys[ref, idx];
  abs = If[keys === {}, If[FileExistsQ[ref], iSPAbsName[ref], None], iSPAbs[First[keys]]];
  If[! StringQ[abs] || ! FileExistsQ[abs], Return[iSPReport[iSPFail["NotFound", iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093 (\:79fb\:52d5\:3057\:3066\:3044\:308c\:3070 SourceVaultSlideProjectRelink[])", "the slide notebook was not found (if it was moved: SourceVaultSlideProjectRelink[])"]]]]];
  If[method =!= "ClaudeCode", Return[iSPReport[iSPStart[method, abs, ""]]]];
  md = iSPInstructionFile[abs];
  If[! StringQ[md], Return[iSPReport[iSPFail["NoInstructions", iSPL["\:4f5c\:6210\:306e\:6307\:793a\:66f8 (\:2026_\:4f5c\:6210\:6307\:793a.md) \:304c\:30d5\:30a9\:30eb\:30c0\:306b\:3042\:308a\:307e\:305b\:3093", "there is no instruction file (\:2026_\:4f5c\:6210\:6307\:793a.md) in the folder"]]]]];
  p = NBAccess`NBFileHeaderPeek[abs, NBAccess`PrivacySpec -> $iSPLevel];
  h = Replace[Lookup[p, "Header", <||>], Except[_Association] -> <||>];
  If[Lookup[p, "CloudPublishable", None] === False,
    Return[iSPReport[iSPFail["PrivateNotebook", iSPL["\:3053\:306e\:30ce\:30fc\:30c8\:306f Private \:3068\:5ba3\:8a00\:3055\:308c\:3066\:3044\:308b\:306e\:3067\:3001Claude \:306b\:306f\:6e21\:305b\:307e\:305b\:3093", "this notebook is declared Private and cannot be given to Claude"]]]]];
  infos = iSPSourceInfo /@ iSPStrings[Lookup[h, "Sources", {}]];
  mats = Map[If[StringStartsQ[#, "$"], Replace[iSPAbs[#], Except[_String] -> #], #] &, iSPStrings[Lookup[h, "Materials", {}]]];
  denied = iSPCloudDenial[infos, mats];
  If[FailureQ[denied], Return[iSPReport[denied]]];
  (* \:516c\:958b\:306e\:5ba3\:8a00\:306e\:7121\:3044\:30ce\:30fc\:30c8: \:4f5c\:3063\:305f\:3042\:3068\:306b\:5229\:7528\:8005\:304c\:66f8\:304d\:8db3\:3057\:3066\:3044\:308b\:304b\:3082\:3057\:308c\:306a\:3044\:306e\:3067\:3001\:6e21\:3057\:3066\:3088\:3044\:304b\:3092\:78ba\:304b\:3081\:308b *)
  If[Lookup[p, "CloudPublishable", None] =!= True && ! TrueQ[OptionValue["Confirmed"]],
    If[! iSPFEQ[], Return[iSPFail["ConfirmationRequired", iSPL["\:3053\:306e\:30ce\:30fc\:30c8\:306b\:306f\:516c\:958b\:306e\:5ba3\:8a00\:304c\:3042\:308a\:307e\:305b\:3093\:3002Claude (\:30af\:30e9\:30a6\:30c9) \:306b\:8aad\:307e\:305b\:3066\:3088\:3051\:308c\:3070 \"Confirmed\" -> True \:3092\:4ed8\:3051\:3066\:304f\:3060\:3055\:3044",
      "this notebook has no publishable declaration; add \"Confirmed\" -> True if Claude (cloud) may read it"]]]];
    If[! TrueQ[ChoiceDialog[iSPText[iSPL["\:3053\:306e\:30ce\:30fc\:30c8\:306b\:306f\:516c\:958b\:306e\:5ba3\:8a00\:304c\:3042\:308a\:307e\:305b\:3093\:3002\n\:4f5c\:6210\:306e\:6307\:793a\:66f8\:3068\:30ce\:30fc\:30c8\:306e\:4e2d\:8eab\:3092 Claude (\:30af\:30e9\:30a6\:30c9) \:304c\:8aad\:307f\:307e\:3059\:3002\:3088\:308d\:3057\:3044\:3067\:3059\:304b\:3002",
        "This notebook has no publishable declaration.\nClaude (cloud) will read the instructions and the notebook. Continue?"]],
        {iSPL["Claude \:306b\:6e21\:3059", "Give it to Claude"] -> True, iSPL["\:3084\:3081\:308b", "Cancel"] -> False}]], Return[<|"Status" -> "Cancelled"|>]]];
  (* \:6307\:793a\:6587\:3068\:30ea\:30f3\:30af\:306b\:3001\:6307\:793a\:66f8\:3068\:30ce\:30fc\:30c8\:306e\:540d\:524d\:304c\:5165\:308b *)
  iSPResult[iSPReport[iSPStart["ClaudeCode", abs, md]], iSPFilePL[abs]]];

(* ---------------- \:9aa8\:7d44\:307f\:306e\:30ce\:30fc\:30c8 ----------------
   SlideWorkflow \:306e\:30c7\:30c3\:30ad\:306e\:5f62 (\:524d\:7f6e\:304d\:306e\:30e1\:30bf\:306e\:30bb\:30eb \:2192 \:8868\:7d19 \:2192 \:7d42\:7aef)\:3002SlideWorkflow \:304c\:7121\:304f\:3066\:3082\:66f8\:3051\:308b\:3088\:3046\:7d20\:306e\:5f0f\:3067\:4f5c\:308b\:3002 *)
iSPHeaderText[a_Association] := "<|" <> StringRiffle[KeyValueMap[ToString[#1, InputForm] <> " -> " <>
  If[DateObjectQ[#2], "DateObject[{" <> StringRiffle[ToString /@ Round[Take[DateList[#2], 3]], ", "] <> "}]", ToString[#2, InputForm]] &, a], ", "] <> "|>";
iSPDate[v_] := Which[DateObjectQ[v], v, MatchQ[v, {_Integer, _Integer, _Integer, ___}], DateObject[Take[v, 3]],
  StringQ[v] && StringTrim[v] =!= "", With[{d = Quiet @ Check[DateObject[StringTrim[v]], $Failed]}, If[DateObjectQ[d], DateObject[Take[DateList[d], 3]], $Failed]], True, None];
iSPNavCell[] := Cell["", "SlideShowNavigationBar", CellTags -> "SlideShowHeader"];
iSPStyleDefs[] := If[iSPDef[SlideWorkflow`Private`iSWWrapStyleDefinitions],
  Quiet @ Check[SlideWorkflow`Private`iSWWrapStyleDefinitions["SourceVault default.nb"], "SourceVault default.nb"], "SourceVault default.nb"];
iSPSkeleton[header_Association, c_Association] := Notebook[Join[
  {Cell[BoxData[iSPHeaderText[header]], "NotebookStatus"],
   Cell[TextData[StyleBox[c["Title"], FontSize -> 48, FontWeight -> "Plain"]], "Section"],
   Cell[c["Date"], "Text"],
   Cell[StringRiffle[Join[{"Title: " <> c["Title"], "Aliases: ", "SlideURL: ", "Language: " <> c["Language"], ""},
     Select[{c["Extension"], c["Instructions"]}, StringTrim[#] =!= "" &]], "\n"], "Directive"],
   Cell[iSPL["\:767a\:8868\:6982\:8981", "Abstract"], "Subsubsection", CellTags -> {"SlideAbstract"}],
   Cell[c["Abstract"], "Text", CellTags -> {"SlideAbstract"}],
   Cell[StringRiffle[{"Audience: " <> c["Audience"], "Slides: " <> c["Slides"], "Minutes: " <> c["Minutes"], "Language: " <> c["Language"], "Strategy: Source", "Story: "}, "\n"], "SlideStory"],
   Cell[StringRiffle[c["References"], "\n"], "References"],
   iSPNavCell[], Cell["", "Subsection", CellTags -> {"Top"}], Cell["", "Text"],
   Cell[TextData[StyleBox[c["Title"], FontSize -> 48, FontWeight -> "ExtraBold"]], "Text"],
   Cell["", "Text"]},
  If[c["Event"] === "", {}, {Cell[c["Event"], "Text"]}],
  {Cell["", "SlideShowNavigationBar", CellTags -> {"SlideShowHeader", "SlideDeckEnd"}],
   Cell[TextData[StyleBox["\:2014\:2014 " <> iSPL["\:30b9\:30e9\:30a4\:30c9\:7d42\:7aef (\:4ee5\:964d\:306e\:30bb\:30eb\:306f\:30b9\:30e9\:30a4\:30c9\:30fb\:66f8\:304d\:51fa\:3057\:306b\:542b\:307e\:308c\:306a\:3044)", "end of the slides (cells below are not exported)"] <> " \:2014\:2014", FontSize -> 10, FontColor -> GrayLevel[0.55]]], "Text"]}],
  StyleDefinitions -> iSPStyleDefs[], WindowSize -> {960, 540}, Background -> White];

(* ---------------- \:4f5c\:308b ---------------- *)
Options[SourceVaultMakeSlideNotebook] = {"Interactive" -> False, "Title" -> Automatic, "Directory" -> Automatic, "FolderName" -> Automatic, "Project" -> Automatic,
  "Audience" -> Automatic, "Slides" -> Automatic, "Minutes" -> Automatic, "Language" -> Automatic, "Variant" -> "", "Eventdate" -> None,
  "Extension" -> "", "Materials" -> {}, "Instructions" -> "", "ReferenceDecks" -> Automatic, "Keywords" -> {}, "CloudPublishable" -> Automatic, "Launch" -> None};
iSPDefault[key_String, v_] := If[v === Automatic, Lookup[$SourceVaultSlideProjectDefaults, key, None], v];
iSPLangCode[v_] := Which[StringQ[v] && StringTrim[v] =!= "", StringTrim[v], $Language === "Japanese", "ja", $Language === "English", "en", True, "ja"];
iSPPosInt[v_, max_] := With[{n = iSPNum[v]}, If[NumberQ[n] && 1 <= n <= max, Round[n], None]];

SourceVaultMakeSlideNotebook[ref_String, opts : OptionsPattern[]] := SourceVaultMakeSlideNotebook[{ref}, opts];
SourceVaultMakeSlideNotebook[refs : {___String}, opts : OptionsPattern[]] := Module[
  {o = iSPOptions[SourceVaultMakeSlideNotebook, {opts}], infos, bad, title, launch, mats, decks, dropped, denied, templates, parent, folder, newFolder = False,
   proj = None, pid, nid, base, nb, md, aud, slides, minutes, lang, event, plS, header, vals, rec, declared = "NotDeclared", launched = <|"Status" -> "None"|>, publish, ok, key, plN},
  If[TrueQ[o["Interactive"]], Return[iSPInteractive[refs, KeyDrop[o, "Interactive"]]]];
  If[! iSPDef[NBAccess`NBFileHeaderPeek], Return[iSPFail["NBAccessRequired", "NBAccess`NBFileHeaderPeek is not available; reload NBAccess.wl"]]];
  (* 1. \:8ad6\:6587 *)
  infos = iSPSourceInfo /@ DeleteDuplicates[iSPCanon /@ Select[refs, StringTrim[#] =!= "" &]];
  bad = Select[infos, #["Status"] =!= "OK" &];
  If[bad =!= {}, Return[iSPFail["SourceNotFound", iSPL["\:53d6\:308a\:8fbc\:307f\:6e08\:307f\:306e\:8ad6\:6587\:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093: `1`", "not an ingested source: `1`"], {StringRiffle[Map[#["Ref"] &, bad], ", "]}]]];
  (* \:30d5\:30a9\:30eb\:30c0\:306e\:540d\:524d\:306f\:8ad6\:6587\:306e\:984c\:540d\:304b\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:304b\:3089\:4f5c\:308b\:306e\:3067\:3001\:30d5\:30a9\:30eb\:30c0\:3092\:8a00\:3046\:5931\:6557\:306e\:6587\:306b\:3082\:3001\:3053\:308c\:3089\:306e PL \:3092\:8a18\:9332\:3059\:308b *)
  plN = iSPMaxPL[infos];
  infos = Map[Append[#, "Translation" -> iSPTranslation[#]] &, infos];
  title = If[StringQ[o["Title"]] && StringTrim[o["Title"]] =!= "", StringTrim[StringReplace[o["Title"], ("\r" | "\n") .. -> " "]], iSPDefaultTitle[infos]];
  If[title === "", Return[iSPFail["TitleRequired", iSPL["\:984c\:540d\:3092\:5165\:308c\:3066\:304f\:3060\:3055\:3044", "give a title"]]]];
  aud = StringTrim[iSPStr[iSPDefault["Audience", o["Audience"]]]];
  slides = iSPPosInt[iSPDefault["Slides", o["Slides"]], 400]; minutes = iSPPosInt[iSPDefault["Minutes", o["Minutes"]], 1000];
  lang = iSPLangCode[iSPDefault["Language", o["Language"]]];
  event = iSPDate[o["Eventdate"]];
  If[event === $Failed, Return[iSPFail["BadDate", iSPL["\:767a\:8868\:65e5 `1` \:304c\:8aad\:3081\:307e\:305b\:3093 (\:4f8b 2027-01-02)", "cannot read the date `1` (e.g. 2027-01-02)"], {o["Eventdate"]}]]];
  (* 2. \:7d20\:6750\:3068\:53c2\:8003\:306e\:30b9\:30e9\:30a4\:30c9 *)
  mats = DeleteDuplicates[iSPStrings[o["Materials"]]];
  With[{gone = Select[mats, ! FileExistsQ[#] &]}, If[gone =!= {}, Return[iSPFail["MaterialNotFound", iSPL["\:7d20\:6750\:306e\:30d5\:30a1\:30a4\:30eb\:304c\:3042\:308a\:307e\:305b\:3093: `1`", "material not found: `1`"], {StringRiffle[gone, ", "]}]]]];
  mats = iSPAbsName /@ mats;
  decks = Select[DeleteDuplicates[iSPStrings[If[o["ReferenceDecks"] === Automatic, $SourceVaultSlideReferenceDecks, o["ReferenceDecks"]]]], FileExistsQ];
  (* \:6307\:793a\:66f8\:306f\:30af\:30e9\:30a6\:30c9\:306e LLM \:304c\:8aad\:3080\:3082\:306e\:306a\:306e\:3067\:3001\:4e0a\:9650\:3092\:8d85\:3048\:308b\:53c2\:8003\:306e\:30b9\:30e9\:30a4\:30c9\:306f\:66f8\:304b\:306a\:3044 *)
  dropped = Select[decks, ! iSPCloudOKQ[iSPFilePL[#]] &]; decks = iSPAbsName /@ Complement[decks, dropped];
  (* 3. \:59cb\:3081\:65b9\:3002\:6e21\:305b\:306a\:3044\:3082\:306e\:304c\:3042\:308c\:3070\:4f55\:3082\:4f5c\:3089\:305a\:306b\:6b62\:3081\:308b *)
  launch = Replace[o["Launch"], Automatic -> None];
  If[! MemberQ[{None, "ClaudeCode", "Notebook"}, launch], Return[iSPStart[launch, "", ""]]];
  If[launch === "ClaudeCode",
    denied = iSPCloudDenial[infos, mats]; If[FailureQ[denied], Return[denied]];
    If[o["CloudPublishable"] === False, Return[iSPFail["PrivateNotebook", iSPL["Private \:3068\:5ba3\:8a00\:3059\:308b\:30ce\:30fc\:30c8\:306f Claude \:306b\:306f\:6e21\:305b\:307e\:305b\:3093", "a notebook declared Private cannot be given to Claude"]]]]];
  templates = {iSPTemplate["instructions-template.md"], iSPTemplate["launch-prompt.md"]};
  If[FailureQ[First[templates]], Return[First[templates]]]; If[FailureQ[Last[templates]], Return[Last[templates]]];
  (* 4. \:5834\:6240 *)
  If[StringQ[o["Project"]],
    proj = iSPProjectOf[o["Project"]];
    If[proj === $Failed, Return[iSPFail["UnknownProject", iSPL["\:30d7\:30ed\:30b8\:30a7\:30af\:30c8 `1` \:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093", "the project `1` was not found"], {o["Project"]}]]];
    pid = proj[[1]]; folder = StringDelete[proj[[2]], ("\\" | "/") .. ~~ EndOfString];
    If[StringQ[proj[[3]]], plN = Max[plN, iSPRow[proj[[3]], iSPReadIndex[][proj[[3]]]]["PrivacyLevel"]]];
    If[! DirectoryQ[folder], Return[iSPResult[iSPFail["FolderNotFound", iSPL["\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:30d5\:30a9\:30eb\:30c0 `1` \:304c\:3042\:308a\:307e\:305b\:3093", "the project folder `1` does not exist"], {folder}], plN]]];
    (* ID \:306e\:7121\:3044\:30d7\:30ed\:30b8\:30a7\:30af\:30c8 (\:30d5\:30a9\:30eb\:30c0\:3067\:307e\:3068\:307e\:3063\:3066\:3044\:308b\:65e2\:5b58\:306e\:30c7\:30c3\:30ad) \:3067\:306f\:3001\:65b0\:3057\:3044\:7248\:306b\:3082 ID \:3092\:4ed8\:3051\:306a\:3044: \:540c\:3058\:30d5\:30a9\:30eb\:30c0\:306b\:5165\:308b\:306e\:3067\:307e\:3068\:307e\:308a\:3001\:65e2\:5b58\:306e\:30ce\:30fc\:30c8\:306b\:306f\:66f8\:304b\:305a\:306b\:6e08\:3080 *)
    If[pid === "" && ! StringQ[proj[[3]]], pid = iSPNewId["slp-"]],
    pid = iSPNewId["slp-"];
    parent = If[StringQ[o["Directory"]] && StringTrim[o["Directory"]] =!= "", ExpandFileName[o["Directory"]], Lookup[iSPRoots[], "$onWork", None]];
    If[! StringQ[parent], Return[iSPFail["NoOnWork", iSPL["$onWork \:304c\:3053\:306e PC \:306b\:3042\:308a\:307e\:305b\:3093\:3002\"Directory\" \:3067\:4fdd\:5b58\:5148\:3092\:6307\:5b9a\:3057\:3066\:304f\:3060\:3055\:3044", "$onWork is not available on this PC; give \"Directory\""]]]];
    If[! DirectoryQ[parent], Return[iSPFail["FolderNotFound", iSPL["\:4fdd\:5b58\:5148 `1` \:304c\:3042\:308a\:307e\:305b\:3093", "`1` does not exist"], {parent}]]];
    folder = FileNameJoin[{parent, If[StringQ[o["FolderName"]] && iSPSafeName[o["FolderName"]] =!= "", iSPSafeName[o["FolderName"]], iSPDefaultFolderName[title]]}];
    (* \:65e2\:5b9a\:306e\:540d\:524d\:304c\:3082\:3046\:3042\:308c\:3070\:756a\:53f7\:3092\:4ed8\:3051\:308b\:3002\:540d\:524d\:3092\:6307\:5b9a\:3057\:305f\:3068\:304d\:306f\:3001\:305d\:306e\:30d5\:30a9\:30eb\:30c0\:3092\:4f7f\:3046 *)
    If[! StringQ[o["FolderName"]], folder = iSPUniqueDir[folder]]];
  key = iSPKey[FileNameJoin[{folder, "x.nb"}]];
  If[! StringQ[key], Return[iSPResult[iSPOutside[folder], plN]]];
  If[iSPExcludedQ[StringDrop[key, StringLength[iSPRootOf[key]]]], Return[iSPResult[iSPFail["ExcludedFolder", iSPL["`1` \:306f\:63a7\:3048\:306e\:30d5\:30a9\:30eb\:30c0\:3068\:3057\:3066\:8d70\:67fb\:304b\:3089\:5916\:308c\:308b\:5834\:6240\:3067\:3059\:3002\:5225\:306e\:5834\:6240\:304b\:540d\:524d\:306b\:3057\:3066\:304f\:3060\:3055\:3044", "`1` is a place that the scan skips; choose another place or name"], {folder}], plN]]];
  newFolder = ! DirectoryQ[folder];
  iSPEnsureDir[folder]; iSPEnsureDir[FileNameJoin[{folder, "refs"}]];
  If[! DirectoryQ[folder], Return[iSPResult[iSPFail["FolderNotCreated", iSPL["\:30d5\:30a9\:30eb\:30c0 `1` \:3092\:4f5c\:308c\:307e\:305b\:3093\:3067\:3057\:305f", "could not create `1`"], {folder}], plN]]];
  (* 5. \:30ce\:30fc\:30c8\:3068\:6307\:793a\:66f8 *)
  base = iSPShortTitle[title] <> If[StringTrim[iSPStr[o["Variant"]]] =!= "", "_" <> iSPShortTitle[iSPSafeName[iSPStr[o["Variant"]]], 24], ""];
  nb = iSPUniqueNB[folder, base]; md = FileNameJoin[{folder, FileBaseName[nb] <> "_\:4f5c\:6210\:6307\:793a.md"}];
  nid = iSPNewId["sln-"];
  header = Join[<|"Keywords" -> DeleteDuplicates[Join[Take[$SourceVaultSlideProjectKeywords, UpTo[1]], {"Slides"}, iSPStrings[o["Keywords"]]]]|>,
    If[DateObjectQ[event], <|"Eventdate" -> event|>, <||>], <|"Status" -> "Todo", "Title" -> title, "NotebookId" -> nid|>,
    Select[<|"SlideProject" -> pid, "Sources" -> Lookup[infos, "Ref", {}], "Variant" -> StringTrim[iSPStr[o["Variant"]]], "Audience" -> aud, "Slides" -> slides, "Minutes" -> minutes, "Language" -> lang,
      "Materials" -> Map[Replace[iSPKey[#], Except[_String] -> #] &, mats]|>, ! MatchQ[#, "" | {} | None] &]];
  vals = <|"Title" -> title, "Sources" -> StringRiffle[MapIndexed[iSPSourceLine[First[#2], #1] &, infos], "\n"], "Translation" -> If[AnyTrue[infos, AssociationQ[#["Translation"]] &], "yes", ""], "Extension" -> StringTrim[iSPStr[o["Extension"]]],
    "Materials" -> iSPPathLines[mats], "Folder" -> folder, "NotebookFile" -> FileNameTake[nb], "ProjectId" -> iSPOr[pid, iSPL["\:306a\:3057 (\:30d5\:30a9\:30eb\:30c0\:3067\:307e\:3068\:3081\:308b)", "none (kept together by the folder)"]], "NotebookId" -> nid, "Variant" -> StringTrim[iSPStr[o["Variant"]]],
    "Audience" -> iSPOr[aud, iSPL["\:6307\:5b9a\:306a\:3057", "not given"]], "Slides" -> If[slides === None, iSPL["\:6307\:5b9a\:306a\:3057 (\:5185\:5bb9\:306b\:5408\:308f\:305b\:308b)", "not given"], ToString[slides] <> iSPL[" \:679a\:524d\:5f8c", ""]],
    "Minutes" -> If[minutes === None, iSPL["\:6307\:5b9a\:306a\:3057", "not given"], ToString[minutes] <> iSPL[" \:5206", " min"]], "Language" -> lang,
    "Eventdate" -> If[DateObjectQ[event], DateString[event, "ISODate"], ""], "Instructions" -> StringTrim[iSPStr[o["Instructions"]]], "ReferenceDecks" -> iSPPathLines[decks]|>;
  ok = Quiet @ Check[Export[nb, iSPSkeleton[header, <|"Title" -> title, "Date" -> DateString[{"Year", "/", "Month", "/", "Day"}], "Language" -> lang, "Extension" -> vals["Extension"],
      "Instructions" -> vals["Instructions"], "Abstract" -> iSPAbstractHint[],
      "Audience" -> aud, "Slides" -> iSPStr[slides], "Minutes" -> iSPStr[minutes], "References" -> Join[
        Join @@ MapIndexed[iSPReferenceLines[First[#2], #1] &, infos], MapIndexed["[M" <> ToString[First[#2]] <> "] " <> #1 <> " | " <> FileNameTake[#1] &, mats]],
      "Event" -> If[DateObjectQ[event], DateString[event, {"Year", "/", "Month", "/", "Day"}], ""]|>], "NB"], $Failed];
  If[ok =!= $Failed, ok = iSPWriteBytes[md, StringToByteArray[iSPFill[First[templates], vals], "UTF-8"]]];
  If[ok === $Failed || ! FileExistsQ[nb] || ! FileExistsQ[md],
    (* \:3044\:307e\:4f5c\:3063\:305f\:3082\:306e\:3060\:3051\:3092\:7247\:4ed8\:3051\:308b *)
    Quiet[DeleteFile[Select[{nb, md}, FileExistsQ]]]; If[newFolder, Quiet[DeleteDirectory[FileNameJoin[{folder, "refs"}]]; DeleteDirectory[folder]]];
    Return[iSPResult[iSPFail["NotWritten", iSPL["`1` \:306b\:66f8\:3051\:307e\:305b\:3093\:3067\:3057\:305f", "could not write to `1`"], {folder}], plN]]];
  (* 6. \:516c\:958b\:306e\:5ba3\:8a00: \:8ad6\:6587\:304b\:7d20\:6750\:304c\:975e\:516c\:958b\:306a\:3089 Private\:3002\:516c\:958b\:306e\:8ad6\:6587\:3060\:3051\:306a\:3089\:5ba3\:8a00\:3057\:306a\:3044 (Public \:306f\:5229\:7528\:8005\:304c\:6c7a\:3081\:308b) *)
  plS = Max[Prepend[Lookup[infos, "PrivacyLevel", {}], 0.]];
  publish = Which[MemberQ[{True, False}, o["CloudPublishable"]], o["CloudPublishable"], ! iSPCloudOKQ[Max[plS, Sequence @@ (iSPFilePL /@ mats)]], False, True, None];
  If[publish =!= None && iSPDef[NBAccess`NBSetCloudPublishable],
    declared = With[{r = Quiet @ Check[NBAccess`NBSetCloudPublishable[nb, publish], $Failed]},
      If[AssociationQ[r] && ! StringMatchQ[iSPStr[Lookup[r, "Status", ""]], "Failed" | "AccessDenied"], If[publish, "Public", "Private"], "DeclarationFailed"]]];
  (* 7. \:7d22\:5f15\:306b\:8f09\:305b\:3066\:3001\:59cb\:3081\:308b *)
  rec = iSPTouch[nb];
  If[launch =!= None, launched = iSPStart[launch, nb, md]];
  (* \:8a18\:9332\:3059\:308b PL \:306b\:306f\:3001\:30ce\:30fc\:30c8\:306e\:307b\:304b\:306b\:3001\:540d\:524d\:306e\:5143\:306b\:306a\:3063\:305f\:8ad6\:6587\:30fb\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:3068\:3001\:5916\:3057\:305f\:53c2\:8003\:306e\:30b9\:30e9\:30a4\:30c9\:306e\:3082\:306e\:3082\:6570\:3048\:308b *)
  iSPResult[<|"Status" -> "Created", "ProjectId" -> If[AssociationQ[rec], iSPRow[iSPKey[nb], rec]["ProjectId"], pid], "NotebookId" -> nid, "Notebook" -> nb, "Folder" -> folder, "Instructions" -> md,
    "Prompt" -> iSPPrompt[md, nb], "Launch" -> launched, "Indexed" -> AssociationQ[rec], "Declared" -> declared,
    "DroppedReferenceDecks" -> dropped, "PrivacyLevel" -> If[AssociationQ[rec], rec["PL"], 1.]|>, Max[If[AssociationQ[rec], rec["PL"], 1.], plN, Sequence @@ (iSPFilePL /@ dropped)]]];

(* ---------------- \:4f5c\:6210\:753b\:9762 ----------------
   \:5165\:529b\:306f\:5927\:57df\:306e $iSPForm \:306b\:6301\:3064: \:753b\:9762\:3092\:958b\:3044\:305f\:307e\:307e\:3001\:4e00\:89a7\:3067\:5225\:306e\:8ad6\:6587\:306e \:ff0b \:3092\:62bc\:3057\:3066\:8db3\:305b\:308b\:3088\:3046\:306b\:3059\:308b\:305f\:3081 (\:30b5\:30fc\:30d9\:30a4)\:3002
   \:91cd\:3044\:51e6\:7406 (\:8ad6\:6587\:306e\:89e3\:6c7a\:30fb\:7d20\:6750\:306e\:5ba3\:8a00\:306e\:78ba\:8a8d) \:306f\:8db3\:3057\:305f\:3068\:304d\:306b 1 \:56de\:3060\:3051\:884c\:3044\:3001Dynamic \:306e\:4e2d\:3067\:306f\:5024\:3092\:4e26\:3079\:308b\:3060\:3051\:306b\:3059\:308b\:3002 *)
$iSPForm = <||>;
$iSPFormNB = None;
iSPFormOpenQ[] := Head[$iSPFormNB] === NotebookObject && MemberQ[Quiet[Notebooks[]], $iSPFormNB];

iSPFormNew[refs_List, o_Association] := Module[{infos = iSPSourceInfo /@ DeleteDuplicates[iSPCanon /@ refs], title, proj = Automatic, first, given},
  given = Function[k, Replace[iSPDefault[k, o[k]], {None -> "", Automatic -> ""}]];
  title = If[StringQ[o["Title"]], o["Title"], iSPDefaultTitle[infos]];
  (* \:7248\:3092\:8db3\:3059: \:984c\:540d\:3068\:8ad6\:6587\:306f\:5143\:306e\:30ce\:30fc\:30c8\:304b\:3089\:5f15\:304d\:7d99\:3050 *)
  If[StringQ[o["Project"]],
    proj = o["Project"]; first = iSPFindKeys[proj, iSPReadIndex[]];
    If[first =!= {}, title = iSPRow[First[first], iSPReadIndex[][First[first]]]["Title"];
      title = SelectFirst[iSPGroupProjects[iSPSelectRows["", <||>]], MemberQ[Lookup[#["Notebooks"], "Path"], First[first]] &, <|"Title" -> title|>]["Title"]]];
  <|"Sources" -> infos, "Title" -> title, "Project" -> proj, "Projects" -> iSPProjectChoices[Lookup[infos, "Ref", {}], proj],
    "Directory" -> If[StringQ[o["Directory"]], ExpandFileName[o["Directory"]], Lookup[iSPRoots[], "$onWork", ""]],
    "FolderName" -> If[StringQ[o["FolderName"]], o["FolderName"], iSPDefaultFolderName[title]], "AutoTitle" -> ! StringQ[o["Title"]] && proj === Automatic,
    "AutoFolder" -> ! StringQ[o["FolderName"]],
    "Audience" -> iSPStr[given["Audience"]], "Slides" -> iSPStr[given["Slides"]], "Minutes" -> iSPStr[given["Minutes"]], "Language" -> iSPLangCode[iSPDefault["Language", o["Language"]]],
    "Variant" -> iSPStr[o["Variant"]], "Eventdate" -> With[{d = iSPDate[o["Eventdate"]]}, If[DateObjectQ[d], DateString[d, "ISODate"], ""]],
    "Extension" -> iSPStr[o["Extension"]], "Materials" -> ({#, iSPFilePL[#]} & /@ iSPStrings[o["Materials"]]), "Instructions" -> iSPStr[o["Instructions"]],
    "ReferenceDecks" -> ({#, iSPFilePL[#]} & /@ Select[iSPStrings[If[o["ReferenceDecks"] === Automatic, $SourceVaultSlideReferenceDecks, o["ReferenceDecks"]]], FileExistsQ]),
    "Launch" -> Replace[If[o["Launch"] === None, Lookup[$SourceVaultSlideProjectDefaults, "Launch", None], o["Launch"]], Except["ClaudeCode" | "Notebook"] -> "None"],
    "Query" -> "", "Found" -> {}, "Message" -> "", "Busy" -> False|>];
(* \:9078\:3079\:308b\:30d7\:30ed\:30b8\:30a7\:30af\:30c8: \:540c\:3058\:8ad6\:6587\:306e\:3082\:306e\:3092\:5148\:306b\:3001\:3042\:3068\:306f\:4e00\:89a7\:3068\:540c\:3058\:9806 *)
iSPProjectChoices[refs_List, proj_] := Module[{ps = iSPGroupProjects[iSPSelectRows["", <||>]], own, all},
  own = Select[ps, IntersectingQ[#["Sources"], refs] &]; all = DeleteDuplicatesBy[Join[own, ps], #["ProjectId"] &];
  Join[{Automatic -> iSPL["\:65b0\:3057\:3044\:30d7\:30ed\:30b8\:30a7\:30af\:30c8 (\:30d5\:30a9\:30eb\:30c0\:3092\:4f5c\:308b)", "new project (new folder)"]},
    If[StringQ[proj] && ! MemberQ[Lookup[Flatten[Lookup[all, "Notebooks", {}]], "Path", {}], proj], {proj -> iSPShort[proj, 50]}, {}],
    Flatten[Map[Function[p, With[{paths = Lookup[p["Notebooks"], "Path"]},
      If[MemberQ[paths, proj], proj, First[paths]] -> iSPShort[p["Title"], 40] <> iSPL[" \:306b\:5225\:306e\:7248\:3092\:8db3\:3059", " (add a version)"]]], Take[all, UpTo[25]]]]]];

iSPFormRetitle[] := If[TrueQ[$iSPForm["AutoTitle"]],
  $iSPForm["Title"] = iSPDefaultTitle[$iSPForm["Sources"]];
  If[TrueQ[$iSPForm["AutoFolder"]], $iSPForm["FolderName"] = iSPDefaultFolderName[$iSPForm["Title"]]]];
iSPFormAdd[ref_String] := Module[{info},
  If[MemberQ[Lookup[$iSPForm["Sources"], "Ref", {}], iSPCanon[ref]], $iSPForm["Message"] = iSPL["\:305d\:306e\:8ad6\:6587\:306f\:3082\:3046\:5165\:3063\:3066\:3044\:307e\:3059", "already in the list"]; Return[Null]];
  info = iSPSourceInfo[ref];
  If[info["Status"] =!= "OK", $iSPForm["Message"] = iSPL["\:53d6\:308a\:8fbc\:307f\:6e08\:307f\:306e\:8ad6\:6587\:304c\:898b\:3064\:304b\:308a\:307e\:305b\:3093: ", "not an ingested source: "] <> ref; Return[Null]];
  $iSPForm["Sources"] = Append[$iSPForm["Sources"], info]; $iSPForm["Message"] = ""; iSPFormRetitle[]];
iSPFormDrop[ref_String] := ($iSPForm["Sources"] = Select[$iSPForm["Sources"], #["Ref"] =!= ref &]; iSPFormRetitle[]);
iSPFormFind[] := Module[{q = StringTrim[iSPStr[$iSPForm["Query"]]], rows},
  rows = If[q === "" || ! iSPDef[SourceVault`SourceVaultSources], {}, Quiet @ Check[SourceVault`SourceVaultSources[q, "Limit" -> 8], {}]];
  $iSPForm["Found"] = If[ListQ[rows], Map[{iSPStr[Lookup[#, "Id", ""]], iSPShort[iSPStr[Lookup[#, "Title", ""]], 60]} &, Take[Select[rows, AssociationQ], UpTo[8]]], {}];
  $iSPForm["Message"] = If[$iSPForm["Found"] === {}, iSPL["\:898b\:3064\:304b\:308a\:307e\:305b\:3093\:3067\:3057\:305f", "nothing found"], ""]];
iSPFormFile[key_String] := With[{f = iSPAskFileAny[key]}, With[{fs = Select[Flatten[{f}], StringQ[#] && FileExistsQ[#] &]},
  If[fs =!= {}, $iSPForm[key] = DeleteDuplicatesBy[Join[$iSPForm[key], {#, iSPFilePL[#]} & /@ fs], First]]]];
iSPAskFileAny[key_] := With[{d = First[Select[Lookup[iSPRoots[], {"$onWork", "$offWork", "$packageDirectory"}], StringQ], $HomeDirectory]},
  Quiet[SystemDialogInput["FileOpen", {FileNameJoin[{d, ""}], If[key === "ReferenceDecks", {"Notebook" -> {"*.nb"}}, {"Notebook" -> {"*.nb"}, "All" -> {"*"}}]}]]];

(* \:6e21\:305b\:306a\:3044\:3082\:306e\:306f\:3001\:59cb\:3081\:65b9\:3092\:9078\:3076\:524d\:306b\:898b\:3048\:308b\:3088\:3046\:306b\:3059\:308b *)
iSPFormNotes[f_Association] := Module[{bad, decks},
  bad = Join[Map[If[iSPCloudOKQ[#["PrivacyLevel"]], Nothing, iSPOr[#["Title"], #["Ref"]]] &, Lookup[f, "Sources", {}]],
    Map[If[iSPCloudOKQ[Last[#]], Nothing, FileNameTake[First[#]]] &, Lookup[f, "Materials", {}]]];
  decks = Select[Lookup[f, "ReferenceDecks", {}], ! iSPCloudOKQ[Last[#]] &];
  Column[{
    If[f["Launch"] === "ClaudeCode" && bad =!= {}, iSPText[iSPL["Claude \:306b\:6e21\:305b\:306a\:3044\:3082\:306e\:304c\:3042\:308a\:307e\:3059 (\:516c\:958b\:306e\:7bc4\:56f2\:304c\:4e0a\:9650\:3092\:8d85\:3048\:3066\:3044\:307e\:3059): ", "These cannot be given to Claude: "] <> StringRiffle[iSPShort[#, 30] & /@ bad, ", "] <>
      iSPL["\:3002\:7d20\:6750\:304b\:3089\:5916\:3059\:304b\:3001\:307b\:304b\:306e\:59cb\:3081\:65b9\:3092\:9078\:3093\:3067\:304f\:3060\:3055\:3044\:3002", ". Remove them or choose another way."], RGBColor[0.72, 0.2, 0.1]],
      If[f["Launch"] === "ClaudeCode", iSPText[iSPL["Claude (\:30af\:30e9\:30a6\:30c9) \:304c\:8aad\:3080\:3082\:306e: \:4e0a\:306e\:8ad6\:6587\:3068\:7d20\:6750\:3001\:72ec\:81ea\:306e\:62e1\:5f35\:3068\:8ffd\:52a0\:306e\:6307\:793a\:306b\:66f8\:3044\:305f\:6587\:3001\:4f5c\:3063\:305f\:30ce\:30fc\:30c8\:3002", "Claude (cloud) reads the papers and materials above, your texts, and the new notebook."], GrayLevel[0.4]], Nothing]],
    If[decks =!= {}, iSPText[iSPL["\:516c\:958b\:306e\:5ba3\:8a00\:304c\:7121\:3044\:306e\:3067\:6307\:793a\:66f8\:306b\:66f8\:304b\:306a\:3044\:53c2\:8003\:30b9\:30e9\:30a4\:30c9: ", "Reference decks left out (not declared publishable): "] <> StringRiffle[iSPShort[FileBaseName[First[#]], 30] & /@ decks, ", "], GrayLevel[0.4]], Nothing],
    If[f["Message"] =!= "", iSPText[f["Message"], Bold, RGBColor[0.72, 0.2, 0.1]], Nothing]}, Spacings -> 0.3]];

SetAttributes[iSPField, HoldFirst];
iSPField[key_, size_, lines_ : 1] := InputField[Dynamic[$iSPForm[key]], String, FieldSize -> {size, lines}, BaseStyle -> {FontFamily -> iSPFont[], ShowStringCharacters -> False}];
iSPFormFiles[key_String] := Row[{
  Dynamic[Column[Map[Function[f, With[{p = First[f]}, Row[{iSPText[iSPShort[FileNameTake[p], 48]], " ", iSPLink["\:00d7", $iSPForm[key] = Select[$iSPForm[key], First[#] =!= p &]]}]]], Lookup[$iSPForm, key, {}]], Spacings -> 0.2], TrackedSymbols :> {$iSPForm}],
  iSPButton[iSPL["\:30d5\:30a1\:30a4\:30eb\:3092\:8db3\:3059\:2026", "Add a file\:2026"], iSPFormFile[key]]}];

iSPFormCreate[] := Module[{f = $iSPForm, r, launch},
  If[TrueQ[f["Busy"]], Return[Null]];
  $iSPForm["Busy"] = True; $iSPForm["Message"] = "";
  launch = Replace[f["Launch"], "None" -> None];
  r = SourceVaultMakeSlideNotebook[Lookup[f["Sources"], "Ref", {}], "Title" -> f["Title"], "Project" -> f["Project"], "Directory" -> f["Directory"],
    "FolderName" -> If[TrueQ[f["AutoFolder"]] || StringTrim[f["FolderName"]] === "", Automatic, f["FolderName"]],
    "Audience" -> f["Audience"], "Slides" -> Replace[f["Slides"], "" -> None], "Minutes" -> Replace[f["Minutes"], "" -> None], "Language" -> f["Language"], "Variant" -> f["Variant"],
    "Eventdate" -> f["Eventdate"], "Extension" -> f["Extension"], "Materials" -> f["Materials"][[All, 1]], "Instructions" -> f["Instructions"],
    "ReferenceDecks" -> f["ReferenceDecks"][[All, 1]], "Launch" -> launch];
  $iSPForm["Busy"] = False;
  If[! AssociationQ[r], $iSPForm["Message"] = If[FailureQ[r], iSPFailureText[r], iSPL["\:4f5c\:308c\:307e\:305b\:3093\:3067\:3057\:305f", "failed"]]; Return[r]];
  NotebookClose[$iSPFormNB]; $iSPFormNB = None;
  iSPDoneDialog[r]; r];
iSPDoneDialog[r_Association] := With[{nb = r["Notebook"], dir = r["Folder"], prompt = r["Prompt"], l = r["Launch"], drop = r["DroppedReferenceDecks"]}, CreateDialog[
  Column[{iSPText[iSPL["\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3092\:4f5c\:308a\:307e\:3057\:305f", "The slide notebook was created"], Bold, 14], iSPText[nb, GrayLevel[0.35]],
    Which[FailureQ[l], iSPText[iSPFailureText[l], RGBColor[0.72, 0.2, 0.1]],
      Lookup[l, "Method", ""] === "ClaudeCode", iSPText[iSPL["Claude \:306e\:30a2\:30d7\:30ea\:306e\:5165\:529b\:6b04\:306b\:6307\:793a\:6587\:3092\:5165\:308c\:307e\:3057\:305f\:3002\:5185\:5bb9\:3092\:78ba\:304b\:3081\:3066\:9001\:4fe1\:3057\:3066\:304f\:3060\:3055\:3044\:3002\n\:958b\:304b\:306a\:3044\:3068\:304d\:306f\:300c\:6307\:793a\:6587\:3092\:5199\:3059\:300d\:3067\:5199\:3057\:3066\:3001Claude Code \:306b\:8cbc\:308a\:4ed8\:3051\:3066\:304f\:3060\:3055\:3044\:3002",
        "The prompt is in the input box of the Claude app. Check it and send it.\nIf the app did not open, copy the prompt and paste it into Claude Code."]],
      Lookup[l, "Method", ""] === "Notebook", iSPText[If[TrueQ[l["PaletteLoaded"]], iSPL["SlideWorkflow \:306e\:30d1\:30ec\:30c3\:30c8\:306e\:300cKG\:69cb\:7bc9\:300d\:304b\:3089\:59cb\:3081\:3066\:304f\:3060\:3055\:3044\:3002", "Start with \"KG\:69cb\:7bc9\" in the SlideWorkflow palette."],
        iSPL["SlideWorkflow.wl \:3092\:8aad\:307f\:8fbc\:3093\:3067\:3001\:30d1\:30ec\:30c3\:30c8\:306e\:300cKG\:69cb\:7bc9\:300d\:304b\:3089\:59cb\:3081\:3066\:304f\:3060\:3055\:3044\:3002", "Load SlideWorkflow.wl and start with \"KG\:69cb\:7bc9\" in its palette."]]],
      True, iSPText[iSPL["\:9aa8\:7d44\:307f\:3068\:6307\:793a\:66f8\:3060\:3051\:3092\:4f5c\:308a\:307e\:3057\:305f\:3002\:30b9\:30e9\:30a4\:30c9\:306e\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:4e00\:89a7\:304b\:3089\:3001\:3044\:3064\:3067\:3082\:7d9a\:3051\:3089\:308c\:307e\:3059\:3002", "Only the outline and the instructions were made. Continue from the list of slide projects."]]],
    If[drop =!= {}, iSPText[iSPL["\:516c\:958b\:306e\:5ba3\:8a00\:304c\:7121\:3044\:306e\:3067\:3001\:6307\:793a\:66f8\:306b\:66f8\:304b\:306a\:304b\:3063\:305f\:53c2\:8003\:30b9\:30e9\:30a4\:30c9: ", "Reference decks left out: "] <> StringRiffle[FileBaseName /@ drop, ", "], GrayLevel[0.4]], Nothing],
    Row[{iSPButton[iSPL["\:30ce\:30fc\:30c8\:3092\:958b\:304f", "Open the notebook"], iSPOpenFront[nb]], iSPButton[iSPL["\:30d5\:30a9\:30eb\:30c0\:3092\:958b\:304f", "Open the folder"], iSPOpenPath[dir]],
      iSPButton[iSPL["\:6307\:793a\:6587\:3092\:5199\:3059", "Copy the prompt"], CopyToClipboard[prompt]], iSPButton[iSPL["\:9589\:3058\:308b", "Close"], DialogReturn[]]}, "  "]}, Spacings -> 1],
  WindowTitle -> iSPL["\:30b9\:30e9\:30a4\:30c9NB", "Slide notebook"]]];

iSPFormDialog[] := With[{auds = $SourceVaultSlideAudiences}, CreateDialog[Pane[Column[{
  iSPText[iSPL["\:8ad6\:6587\:304b\:3089\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8\:3092\:4f5c\:308b", "Make a slide notebook from papers"], Bold, 15],
  Grid[{
    {iSPText[iSPL["\:8ad6\:6587", "Papers"]], Column[{
      Dynamic[Column[If[Lookup[$iSPForm, "Sources", {}] === {}, {iSPText[iSPL["(\:307e\:3060\:3042\:308a\:307e\:305b\:3093)", "(none yet)"], GrayLevel[0.5]]},
        Map[Function[s, With[{ref = s["Ref"]}, Row[{iSPText["\:30fb" <> iSPShort[iSPOr[s["Title"], ref], 62]], " ", iSPLink["\:00d7", iSPFormDrop[ref], iSPL["\:5916\:3059", "remove"]]}]]], $iSPForm["Sources"]]], Spacings -> 0.2], TrackedSymbols :> {$iSPForm}],
      Row[{iSPField["Query", 28], " ", iSPButton[iSPL["\:63a2\:3057\:3066\:8db3\:3059", "Find"], iSPFormFind[]], "  ",
        iSPText[iSPL["\:4e00\:89a7\:306e\:5225\:306e\:8ad6\:6587\:306e\:300c\:ff0b\:300d\:3092\:62bc\:3057\:3066\:3082\:8db3\:305b\:307e\:3059", "or press \:ff0b of another paper in a list"], GrayLevel[0.5]]}],
      Dynamic[Column[Map[Function[x, With[{id = First[x]}, Row[{iSPLink["\:ff0b " <> Last[x], iSPFormAdd[id]]}]]], Lookup[$iSPForm, "Found", {}]], Spacings -> 0.2], TrackedSymbols :> {$iSPForm}]}, Spacings -> 0.4]},
    {iSPText[iSPL["\:984c\:540d", "Title"]], InputField[Dynamic[$iSPForm["Title"], ($iSPForm["Title"] = #; $iSPForm["AutoTitle"] = False;
        If[TrueQ[$iSPForm["AutoFolder"]], $iSPForm["FolderName"] = iSPDefaultFolderName[#]]) &], String, FieldSize -> {56, 1}, BaseStyle -> {FontFamily -> iSPFont[], ShowStringCharacters -> False}]},
    {iSPText[iSPL["\:30d7\:30ed\:30b8\:30a7\:30af\:30c8", "Project"]], Dynamic[PopupMenu[Dynamic[$iSPForm["Project"]], Lookup[$iSPForm, "Projects", {}]], TrackedSymbols :> {$iSPForm}]},
    {iSPText[iSPL["\:4fdd\:5b58\:5148", "Place"]], Dynamic[If[Lookup[$iSPForm, "Project", Automatic] =!= Automatic,
      iSPText[iSPL["\:9078\:3093\:3060\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306e\:30d5\:30a9\:30eb\:30c0", "the folder of the chosen project"], GrayLevel[0.4]],
      Row[{iSPText[iSPShort[Lookup[$iSPForm, "Directory", ""], 60]], " ", iSPButton[iSPL["\:5909\:3048\:308b\:2026", "Change\:2026"],
        With[{d = Quiet[SystemDialogInput["Directory", Lookup[$iSPForm, "Directory", $HomeDirectory]]]}, If[StringQ[d], $iSPForm["Directory"] = ExpandFileName[d];
          $iSPForm["Message"] = If[StringQ[iSPKey[FileNameJoin[{d, "x", "x.nb"}]]], "", iSPL["\:305d\:306e\:5834\:6240\:306f $onWork\:30fb$offWork\:30fb$packageDirectory \:306e\:5916\:306a\:306e\:3067\:3001\:4e00\:89a7\:306b\:8f09\:305b\:3089\:308c\:307e\:305b\:3093", "that place is outside $onWork, $offWork and $packageDirectory"]]]]]}]], TrackedSymbols :> {$iSPForm}]},
    {iSPText[iSPL["\:30d5\:30a9\:30eb\:30c0\:540d", "Folder name"]], InputField[Dynamic[$iSPForm["FolderName"], ($iSPForm["FolderName"] = #; $iSPForm["AutoFolder"] = False) &], String, FieldSize -> {56, 1}, BaseStyle -> {FontFamily -> iSPFont[], ShowStringCharacters -> False}]},
    {iSPText[iSPL["\:8074\:304d\:624b", "Audience"]], Row[{iSPField["Audience", 34], " ", ActionMenu[iSPText[iSPL["\:9078\:3076", "Choose"]], Map[With[{a = #}, a :> ($iSPForm["Audience"] = a)] &, auds]]}]},
    {iSPText[iSPL["\:5206\:91cf", "Length"]], Row[{iSPField["Slides", 5], iSPText[iSPL[" \:679a   ", " slides   "]], iSPField["Minutes", 5], iSPText[iSPL[" \:5206   \:8a00\:8a9e ", " min   language "]], iSPField["Language", 5],
      iSPText[iSPL["   \:767a\:8868\:65e5 ", "   event date "]], iSPField["Eventdate", 11]}]},
    {iSPText[iSPL["\:7248\:306e\:540d\:524d", "Version name"]], Row[{iSPField["Variant", 24], iSPText[iSPL["  (\:4efb\:610f\:3002\:4f8b: \:5b66\:90e8\:751f\:5411\:3051 15 \:5206)", "  (optional)"], GrayLevel[0.5]]}]},
    {iSPText[iSPL["\:72ec\:81ea\:306e\:62e1\:5f35", "Own extension"]], Column[{iSPField["Extension", 56, 3], iSPText[iSPL["\:81ea\:5206\:305f\:3061\:3067\:62e1\:5f35\:3057\:305f\:7d50\:679c\:3082\:5165\:308c\:308b\:3068\:304d\:306b\:3001\:5185\:5bb9\:3092\:66f8\:304f\:3002\:4f7f\:3046\:30ce\:30fc\:30c8\:3084\:30c7\:30fc\:30bf\:306f\:4e0b\:3067\:8db3\:3059", "describe your own results to include; add their files below"], GrayLevel[0.5]], iSPFormFiles["Materials"]}, Spacings -> 0.3]},
    {iSPText[iSPL["\:8ffd\:52a0\:306e\:6307\:793a", "Instructions"]], iSPField["Instructions", 56, 3]},
    {iSPText[iSPL["\:53c2\:8003\:30b9\:30e9\:30a4\:30c9", "Model decks"]], iSPFormFiles["ReferenceDecks"]},
    {iSPText[iSPL["\:59cb\:3081\:65b9", "Start with"]], RadioButtonBar[Dynamic[$iSPForm["Launch"]], {"ClaudeCode" -> iSPText[iSPL["Claude Code \:3067\:4f5c\:308b (\:6307\:793a\:6587\:3092\:5165\:308c\:3066\:958b\:304f)", "Claude Code (opens with the prompt)"]],
      "Notebook" -> iSPText[iSPL["SlideWorkflow \:306e\:30d1\:30ec\:30c3\:30c8\:3067\:4f5c\:308b", "SlideWorkflow palette"]], "None" -> iSPText[iSPL["\:9aa8\:7d44\:307f\:3060\:3051\:4f5c\:308b", "outline only"]]}, Appearance -> "Vertical"]}},
   Alignment -> {Left, Top}, Spacings -> {1, 0.9}],
  Dynamic[iSPFormNotes[$iSPForm], TrackedSymbols :> {$iSPForm}],
  Row[{Button[iSPText[iSPL["\:4f5c\:308b", "Create"], Bold], iSPFormCreate[], Method -> "Queued", ImageSize -> {110, 28}], "  ",
    iSPButton[iSPL["\:3084\:3081\:308b", "Cancel"], ($iSPFormNB = None; DialogReturn[])]}]}, Spacings -> 1.1],
  ImageSize -> {Automatic, UpTo[760]}, Scrollbars -> {False, Automatic}, AppearanceElements -> {}],
  WindowTitle -> iSPL["\:ff0b \:30b9\:30e9\:30a4\:30c9NB", "New slide notebook"], WindowFloating -> False, Modal -> False]];

iSPInteractive[refs_List, o_Association] := Module[{ans = "New"},
  If[! iSPFEQ[], Return[iSPFail["FrontEndRequired", iSPL["\:4f5c\:6210\:753b\:9762\:306b\:306f FrontEnd \:304c\:8981\:308a\:307e\:3059\:3002\"Interactive\" \:3092\:5916\:3057\:3066\:3001\:30aa\:30d7\:30b7\:30e7\:30f3\:3067\:6307\:5b9a\:3057\:3066\:304f\:3060\:3055\:3044", "the dialog needs a front end; drop \"Interactive\" and give the options"]]]];
  (* \:958b\:3044\:3066\:3044\:308b\:4f5c\:6210\:753b\:9762\:304c\:3042\:308c\:3070\:3001\:305d\:3053\:3078\:8db3\:3059\:304b\:65b0\:3057\:304f\:4f5c\:308b\:304b\:3092\:805e\:304f *)
  If[iSPFormOpenQ[] && refs =!= {} && ! StringQ[o["Project"]],
    ans = ChoiceDialog[iSPText[iSPL["\:4f5c\:6210\:4e2d\:306e\:753b\:9762\:304c\:3042\:308a\:307e\:3059\:3002\:3053\:306e\:8ad6\:6587\:3092\:3069\:3046\:3057\:307e\:3059\:304b\:3002", "A creation window is open. What about this paper?"]],
      {iSPL["\:958b\:3044\:3066\:3044\:308b\:753b\:9762\:306b\:8db3\:3059", "Add it there"] -> "Add", iSPL["\:65b0\:3057\:304f\:4f5c\:308b", "Start a new one"] -> "New", iSPL["\:3084\:3081\:308b", "Cancel"] -> "Cancel"}]];
  Which[
    ans === "Add", iSPFormAdd /@ refs; Quiet[SetSelectedNotebook[$iSPFormNB]]; $iSPFormNB,
    ans =!= "New", Null,
    True,
      If[iSPFormOpenQ[], NotebookClose[$iSPFormNB]];
      (* \:3053\:306e PC \:3067\:307e\:3060\:8d70\:67fb\:3057\:3066\:3044\:306a\:3051\:308c\:3070\:3001\:65e2\:306b\:3042\:308b\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:3092\:9078\:3079\:308b\:3088\:3046\:306b\:5148\:306b\:8d70\:67fb\:3059\:308b *)
      If[! FileExistsQ[iSPIndexFile[]], SourceVaultSlideProjectScan[]];
      $iSPForm = iSPFormNew[refs, o]; $iSPFormNB = iSPFormDialog[]]];

(* ---------------- \:51fa\:53e3\:306e\:5951\:7d04 (\:624b\:672c: SourceVault_papernb.wl) ---------------- *)
iSPRegisterPrivacyContracts[] := Quiet @ Check[
  If[iSPDef[SourceVault`SourceVaultRegisterPrivacyContract],
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#], <|"Class" -> "Private", "Exit" -> Last[#], "Sources" -> {"slideproject"}, "Module" -> "SourceVault_slideproject.wl"|>] &,
      {{"SourceVaultSlideNotebooks", "Result"}, {"SourceVaultSlideProjects", "Result"}, {"SourceVaultSlideNotebooksFor", "Result"}, {"SourceVaultSlideProjectsView", "Head"},
       {"SourceVaultSlideProjectMissing", "Result"}, {"SourceVaultSlideProjectRegister", "Result"}, {"SourceVaultMakeSlideNotebook", "Result"}, {"SourceVaultOpenSlideNotebook", "Result"},
       {"SourceVaultSlideProjectRelink", "Result"}, {"SourceVaultSlideProjectLaunch", "Result"}}];
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[First[#], <|"Class" -> "Internal", "Module" -> "SourceVault_slideproject.wl", "NoDataFlow" -> Last[#]|>] &,
      {{"SourceVaultSlideNotebookCell", "Buttons for one row of a paper list: they carry the paper's own reference and the number of notebooks, no title or path of a notebook."},
       {"SourceVaultSlideProjectScan", "Returns counts only."},
       {"SourceVaultSlideProjectSummarize", "Returns counts and reason names only. The notebooks are read, routed and recorded by SourceVaultNotebookSummary."}}];
    Scan[SourceVault`SourceVaultRegisterPrivacyContract[#, <|"Class" -> "Public", "Module" -> "SourceVault_slideproject.wl", "NoDataFlow" -> "Setting."|>] &,
      {"$SourceVaultSlideProjectRoot", "$SourceVaultSlideProjectRoots", "$SourceVaultSlideProjectKeywords", "$SourceVaultSlideProjectOldKeywords", "$SourceVaultSlideProjectExclude",
       "$SourceVaultSlideProjectMaxAge", "$SourceVaultSlideProjectDefaults", "$SourceVaultSlideAudiences", "$SourceVaultSlideReferenceDecks"}]];
  Null, Null];
iSPRegisterPrivacyContracts[];

End[]

EndPackage[]
