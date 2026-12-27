# 調査メモ: 検索基盤・索引・Graph-RAG の KB・横断検索・ノートブックの索引

調査日 2026-12-26。読み取りだけ (カーネルは起動していない。実データの保管先の中身は読んでいない。どのファイルも変えていない)。
対象はすべて `C:/Users/imai_/Dropbox/Mathematica-oneDrive/MyPackages/` 直下の正本。以下、ファイル名は接頭辞 `SourceVault_` を省いて書く
(`searchindex.wl` = `SourceVault_searchindex.wl`。`SourceVault.wl` と `PDFIndex.wl` はそのまま)。

読んだ範囲:

| ファイル | 行数 | 読んだ範囲 |
|---|---|---|
| crosslink.wl | 573 | 全文 |
| lexical.wl | 299 | 全文 |
| searchview.wl | 620 | 全文 |
| kb.wl | 1823 | 1-330、386-575、880-1468、1590-1823 (575-880 の取り込みの詳細、1469-1590 の KBAnswer は usage だけ) |
| searchindex.wl | 2249 | 1-290、409-478、519-576、691-1066、1096-1505 (1550 以降は関数名だけ) |
| nbindex.wl | 1206 | 1-260、340-590、680-890 (890 以降の PersonLookup・View は未読) |
| SourceVault.wl | 16895 | 横断検索 (215-395、3880-4000、4100-4380、4690-4870)、ノートブック索引 (8440-8510、8760-8910、9525-9600、10140-10400、10495-10625) |
| eagle.wl | 4432 | usage 全部、1120-1245、3440-3810 |
| PDFIndex.wl | 6360 | 1-135、300-330、1415-1566、1636-1730、2500-2620、3740-3850、3940-4135 |
| mcp.wl / core.wl / maildb.wl / series.wl | — | URI 表 (mcp.wl:384-443)、snapshot の保存 (core.wl:660-734)、mail の行 (maildb.wl:1617-1711)、埋め込みの呼び方 (series.wl:690-745) だけ |

---

## 1. 概要

検索と索引は、作られた時期と目的の違う **9 つの系統** が並んでいて、互いにほとんどつながっていない。

1. **横断検索** (`SourceVaultSummaries`、SourceVault.wl:4729-4800)。種別ごとの provider が「共通スキーマの行」を返し、それを連結して日付順に並べるだけ。スコアは無い。provider は 7 個 (sources / eagle / mail / notebookcells / pdfindex / todo / workflow)。行ボタンつきの表 (`iSVRenderRowsGrid`) がある。
2. **release-gate つきの検索** (`SourceVaultSearch`・projection index・`SourceVaultHybridSearch`・`SourceVaultPrimerSearch`、searchindex.wl + lexical.wl)。release context (PL の上限とタグの条件) ごとに索引を分けて作り、検索のたびにもう一度 gate を通す。BM25・dense・RRF がそろっている。**PL 別に索引を持つ仕組みの本体はここ**。
3. **Graph-RAG の KB** (kb.wl)。VRChat の音声応答用。スライドのデッキ・PDF・文章を chunk にし、Deck–Slide–Chunk–Topic のグラフで減衰つきの伝播をする。`SourceVaultKBNeighbors` は「いま開いているページ」を種にした近傍検索で、現在地・補助 View の原型。ただし 1 つの kbId の中に閉じる。
4. **crosslink** (crosslink.wl)。メール・OOPS・Eagle・ソース・PDF 索引を横断して「内容の近いもの」を返す。**辺を保存しない** (検索のたびに計算する類似候補)。
5. **暗号化セルの索引 nbindex** (nbindex.wl)。対象は暗号化したセルだけ。平文の段 I0 と暗号化した段 I3 の 2 段で、アクセスレベル別の索引の実例。
6. **ノートブックの索引** (SourceVault.wl:10146 以降)。Header・Todo・要約を取り出す。**セルの本文の全文索引ではない**。
7. **PDFIndex** (PDFIndex.wl)。別パッケージ (`PDFIndex``)。chunk ごとに LLM の要約・タグ・bge-m3 の埋め込みを持ち、キーワード 0.7 + 埋め込み 0.3 で順位を付ける。
8. **Eagle の検索と要約** (eagle.wl)。部分一致だけ。要約 record が検索対象になる。
9. **検索 View・行動ログ** (searchview.wl)。検索結果のグラフ View のデータ、ノードへの注釈 (`GraphAnnotation`)、閲覧行動のメタグラフ、retrieval episode。関心の推定の素材になるイベント列がここにある。

the KG から見た要点は 4 つ。

- 「グラフをまたぐ辺」を **保存する場所が無い**。crosslink は検索時の候補、KB の辺は 1 つの KB の中、searchview の注釈はノード 1 個に付く。
- **超辺 (ノード集合) の表現が無い**。直下の .wl で `hypergraph` / `hyperedge` は 0 件。`sv://group/…` と `sv://relation/…` は名前空間だけ予約されていて使われていない (0 件)。
- **dense 検索は実装済み** だが、既定の provider は文字 n-gram の hashing で意味的ではない。bge-m3 は HTTP provider を登録したときと PDFIndex・series だけ。
- **共通の ID が割れている**。行の URI に `sv://kb/`・`sv://nbcell/`・`sv://mail/`・`sv://computenb/` など、`SourceVaultParseURI` が知らない名前空間が使われている。

---

## 2. データモデル

### 2.1 横断検索の共通行 (全 provider 共通)

`<|"Kind","Id","URI","Title","Authors","Published","Summary","URL","File","Date","PrivacyLevel"|>`
(usage SourceVault.wl:274-278、組み立て `iSVSourceRowOf` :3887-3891)。PL が分からないときは 1.0。

| provider | Kind | Id | URI | 登録箇所 |
|---|---|---|---|---|
| sources | arxiv / web / local など | SourceId (`src-…`) | `sv://snapshot/sha256/<hex>` | SourceVault.wl:4716 (`iSVSourcesRows` :3896-3917) |
| eagle | eagle | Eagle の item id | `sv://object/eagle-<id>` (eagle.wl:3457) | eagle.wl:3792 (`iSVEGCommonRows` :3743-3786)。+ `FileName`, `Status` |
| mail | mail | recordId | `sv://record/<recordId>` (maildb.wl:1617) | maildb.wl:1704 |
| notebookcells | notebookcell | CellUUID | `sv://nbcell/<CellUUID>` | nbindex.wl:876 (I0 だけ、:823-880) |
| pdfindex | pdfindex | docId | `Missing["NotApplicable"]` | searchindex.wl:959 (:874-889)。+ `Collection` |
| todo | todo | todo の id | `sv://record/<id>` (todo.wl:862) | todo.wl:2371 |
| workflow | workflow | slug | `sv://workflow/<slug>` (workflowcatalog.wl:609) | workflowcatalog.wl:1086 |

行アクションの登録簿 (SourceVault.wl:4120-4135): `$iSVRowTitleActions[kind] = fn[id]`、`$iSVRowOpenActions[kind] = fn[id]`、`$iSVRowPaperNBRefs[kind] = fn[row]`。
登録済み: eagle (eagle.wl:3798-3806)、mail (maildb.wl:1706-1708)、pdfindex (searchindex.wl:961-963)、todo (todo.wl:2374-2376)、workflow (workflowcatalog.wl:1089-1091)、notebookcell (nbindex.wl:877-880)。

### 2.2 crosslink

- anchor のプロファイル (`iSVCLProfile`、crosslink.wl:147): `<|"AnchorURI","Title","Topics","QueryText"(300 字まで),"Tokens"(6 個まで),"Author","ExcludeKeys"|>`。
- 受け付ける anchor (:157-175): 文字列、`<|"Text"->…|>`、`<|"Kind"->"mail"|"mail-thread"|"topic"|"oops-mail"|"oops-thread"|"eagle","Id","MBox"|>`。ほかは `Missing["UnknownAnchor", kind]`。**ノートブック・スライド・論文・KG ノードは anchor にできない**。
- link row: `<|"Kind","Id","MBox","URI","Title","Snippet","Score","Provider"|>`。融合のあと `"Key"` (= `Kind:Id`)、`"AlsoFoundBy"`、rerank のあと `"RankScore","MiningBoost","MiningProjection"`。summaries 由来の行は `"URL","File","PrivacyLevel","MatchedToken(s)"` も持つ。
- Kind の一覧 (`$SourceVaultCrossLinkKindNames`、:103-108): oops-thread, oops-mail, mail-thread, mail, topic, eagle, source, pdfindex, arxiv, web, notebookcell。
- 永続するのは、開いたときの `ObjectInteraction` (SearchClick、:383) と、任意の `TopicTag` の assert (:399、Confidence 0.6) だけ。

### 2.3 chunk (lexical.wl と projection index の入力)

- 入力の chunk: `"ChunkId"`、`"SearchFields"` (title / summary / body / tags / topics / author を連結、lexical.wl:119-122) または `"Text"` / `"NormalizedText"`、`"ObjectURI"`。gate のために `"PrivacyLevel"`、`"Tags"`、`"State"` も要る (searchindex.wl:429-470)。dense 用の文は `"EmbedText"` を優先 (searchindex.wl:1453-1459)。
- LexicalStats (lexical.wl:217-219): `<|"ObjectClass"->"SourceVaultLexicalStats","N","Streams","DF","AvgDL","Postings","ChunkTerms"(cid -> <|ChunkId, NormText, Counts, DL, ObjectURI|>),"SurfaceIndex"|>`。
- stream は 4 つ: token / unigram / bigram / entity。既定の重み (lexical.wl:60-64): k1 1.2、b 0.75、exact 3.0、entity 0.8、token 1.0、unigram 0.35、bigram 0.65。
- projection index のレコード (searchindex.wl:1139-1157): `<|"ObjectClass"->"SourceVaultProjectionIndex","IndexId","ReleaseContextRef","PolicyDigest","Chunks","ChunkCount","ExcludedCount","IndexKind","BuiltAtUTC"|>` + `"LexicalStats"` (KeywordBM25V1) または `"DenseVectors","DenseMean","DenseDim","EmbeddingProvider"` (DenseV1)。

### 2.4 KB (kb.wl)

- source document (:547-558、:1676-1685): `<|"ObjectClass"->"SourceVaultKBSourceDocument","SchemaVersion"->1,"SourceId","Kind"("SlideDeck"|"PDFCollection"|"Texts"|"Web"),"Title","Path","SourceDigest","PrivacyLevel","PrivacySource","Tags","State"->"Published","Slides"->{<|Index, Title, TextBlocks, Text, Notes, Figures|>},"Passages","IngestedAtUTC"|>`。
- chunk (:967-1045): `ChunkId` (`<sourceId>:s<n>` / `…:s<n>:f<k>` / `…:p<n>`)、`NodeId` (`c:<chunkId>`)、`SlideNodeId` (`s:<sourceId>:<n>`)、`DeckNodeId` (`d:<sourceId>`)、`Kind` (Slide / Figure / Passage)、SourceId、SourceTitle、SlideIndex、Title、Text、NormalizedText、SearchFields、EmbedText (800 字)、Tags、PrivacyLevel、State、`ObjectURI` (`sv://kb/<kbId>/<chunkId>`)、`SourceVaultObjectId` (`kb:<kbId>:<chunkId>`)、SourceRef。
- グラフ (:1057-1116): ノードは `d:` Deck、`s:` Slide、`c:` Chunk、`t:` Topic。隣接リスト `<|nodeId -> {{toId, weight}…}|>`。辺の重み `$kbW`: ChunkToSlide 1.0、SlideToChunk 0.85、SlideNext 0.5 (両向き)、SlideToDeck 0.15、DeckToSlide 0.04、ChunkToTopic 0.6·w、TopicToChunk 0.5·w。**辺は 2 項・有向・重みだけで、種別のラベルは保存されない**。
- トピック (:893-914): カタカナ 3-12 字・漢字 2-6 字・Latin の語のうち、DF が 2 以上かつ max(3, 25%·n) 以下のもの、上位 3000、重み `1/Log[2+freq]`。LLM を使わない。
- 索引のレコード (:1199-1209): `<|"ObjectClass"->"SourceVaultKnowledgeBase","SchemaVersion","KBId","ReleaseContext","Chunks","ChunkCount","ExcludedCount","ChunkIndex","Nodes","Adjacency","EdgeCount","TopicMembers","Topics","TopicCharIndex","LexicalStats","Sources","BuiltAtUTC"|>` + 任意の `"DenseVectors","DenseMean","EmbeddingProvider"`。
- 検索の結果行 (:1340-1460): `<|ResultId, SlideNodeId, Score, Kind, KBId, SourceId, SourceTitle, SlideIndex, Title, Text, HasFigure, ChunkIds, ObjectURI, SourceVaultObjectId, PrivacyLevel, Tags, State, Citation, ReleaseDecision, RequestTimeGateReevaluated, Why, Rank, TopBM25, ElapsedMs|>`。

### 2.5 release-gate つきの検索の結果 (searchindex.wl)

- release context: `<|"MaxPrivacyLevel","RequiredTags","DenyTags","Sink",…|>`。判定 (:429-470): PL ≤ MaxPL ∧ RequiredTags ⊆ Tags ∧ Tags ∩ DenyTags = {} ∧ State ∈ {Approved, Published, Released} (:427) ∧ 期限内。未登録の context は Deny。戻り `<|"Decision","Why","PolicyDigest","Context"|>`。
- 結果 (legacy :710-719、native `iGateBuildResults` :1309-1333): `<|ResultId("res:<uuid>"), ChunkId, Score, ScoreBreakdown, Snippet, EvidenceRef, Citation<|Title, Page, DocId|>, PrivacyLevel, ReleaseDecision, RequestTimeGateReevaluated, PolicyDigestAtRequest, Why|>`、native は + `RetrievalKind, SourceVaultObjectId, Revoked`。生のローカルパスは返さない。
- 取り消し: `SourceVaultBuildRevocationSet[]` → `<|"HotRevocationSet","Epoch","BuiltAtUTC"|>` (:552)。

### 2.6 nbindex (暗号化セル)

- I0 (平文、:186-192): `<|"V"->2,"Notebooks"-><|キー-><|"Path","NormPath","NotebookPrivate","NotebookPL","ScannedAt","Cells","DuplicateUUIDs"|>|>,"Seen","FullScans"|>`。
  セル (:230-239): `<|"CellUUID","PayloadDigest","Name"(<CellUUID>-<digest 16 桁>),"PrivacyLevel","PLOrigin","Style","KeyVersion","Schema","Label"(200 字まで),"ModifiedAt"|>`。
- I3 の断片 (暗号化、:526-528): `<|"V"->1,"CellUUID","PayloadDigest","Text"(60000 字まで),"Truncated","Schema","PL","Style","IndexedAt"|>`。
- 結果行: I0 (:374-380) `<|"Tier"->"I0","Notebook","NotebookKey","CellUUID","PrivacyLevel","CellPrivacyLevel","PLOrigin","Style","Line","Label","Schema","KeyVersion","ModifiedAt","Indexed","MatchedIn"|>`、I3 (:792-796) `<|"Tier"->"I3","Notebook","NotebookKey","CellUUID","PrivacyLevel","Hits","Snippet","Line","Label","Style","Truncated"|>`。
- ノートブックのキー: `iNotebookRefFromPath` があれば NotebookRef、無ければ `"nb-path-"<>ハッシュ 16 桁` (:195-198)。

### 2.7 ノートブックの索引 (SourceVault.wl)

- NotebookRef = `"nb-src-" <> SHA256(シンボリックパスを "/" でつないだ文字列) の先頭 16 桁` (:8775-8781)。**パスに基づく ID** なので、ファイルを動かすと変わる (動かした先の追跡用に、埋め込みの `SourceUUID` を別に持つ :10258)。
- NotebookSource (:10245-10262): `<|"Type"->"NotebookSource","NotebookRef","OriginalPath","SymbolicPath","Title"(ファイル名),"FileMTime","CurrentSnapshotId","SourceUUID","RegisteredAt","LastIndexedAt"|>`。
- NotebookSnapshot (:10285-10325): `<|"Type"->"NotebookSnapshot","SnapshotId"("snap-sha256-<hex>"),"NotebookRef","RawContentHash","SemanticHash","CellCount","LifecycleStatus","SourceMTime","SourceSize","PrivacyLevel","PrivacyLevelSource"->"Inherited","AcquisitionContext"->"LocalFile","HeaderCompressed","TodosCompressed","Slimmed","Assets","AssetCount","AssetBytes","CreatedAt"|>`。
- NotebookTodo (:10346-10357): `<|"Type"->"NotebookTodo","TodoId"("todo-<nbRef>-<n>"),"NotebookRef","SnapshotId","Text","Status","StatusSource","StrikeThrough","CellStyle","LastChanged","ExtractedAt"|>`。
- 検索の record (`SourceVaultFindNotebooks`): Path、Title、NotebookRef、Header、Todos、件数、ReviewState、DeadlineState、Lint。

### 2.8 PDFIndex

- 文書のメタ (`doc_<docId>.wl`、:2557-2571): `<|"docId"(SHA-256 の先頭 16 桁 :325-329),"title","author","sourcePath","sourceType","privacy","collection","pageCount","chunkCount","keywords","yearInfo","indexedAt","storageType"("private"|"public")|>`。
- chunk (`chunks_<docId>.wl`): `<|"pageNum","endPageNum"(表),"chunkIdx","globalIdx","isTable"|"isFigure","tableCaption"|"figureCaption","text","charCount","summary","entities","tags","embedding","docId"|>` (:1446-1509、:2515-2535、:2577)。
- chunk の単位: 表は結合した表 1 つで 1 chunk、本文はページごとに行単位で `$chunkMaxChars` まで詰めて重なりを付ける、図は説明文で 1 chunk (:1422-1556)。
- ほかに `pages_<docId>.wl` (ページの文 5000 字まで)、`toc_`、`catalog_` (表・図・節)、`entities_` (:2582-2619)。

### 2.9 Eagle

- 行 (`SourceVaultEagleSummaryRow`、eagle.wl:3516-3549): 共通キー + `FileName, Ext, Size, Tags, Folders, Annotation`。
- 要約の一覧の行 (`SourceVaultEagleSummaries`、:3601-3634): 共通キー + `Name, Method, CreatedAt, Status(Current|Stale|Unknown), HasNote`。
- 保存先の根は `$SourceVaultEagleStoreRoot` = PrivateVault/eagle (usage :78)。その下に itemcache、pages、notes (`*.nb`)、exifindex、libraries.json (usage :79, :86, :132, :144, :156)。

### 2.10 searchview

- SearchView (:103-141): `<|"ObjectClass"->"SourceVaultSearchView","ViewRef"("svview:…"),"ViewKind","SearchSessionRef","RootQueryRef","Query","RootNodeRefs","NodeRefs","EdgeRefs"("svedge:<from>-><to>"),"Ordering","GraphLayout","LazyLoadPolicy"<|MaxInitialNodes 80, ExpandDepth 1|>,"ReleaseContextRef","BuiltAtUTC","Results","Subgraph"|>`。メモリの `$svSearchViews` に置くだけ。
- GraphAnnotation (:190-203): `<|"ObjectClass"->"SourceVaultGraphAnnotation","AnnotationRef","TargetNodeRef","BranchRef","Body","AuthorRef","CreatedAtUTC","Provenance","ReviewState"->"Draft","Tags"|>`。event log に EventClass "GraphAnnotation" で積む。**対象はノード 1 個**。
- InteractionMetaGraph (:231-260): `<|"NodeCount","EdgeCount","Nodes","Edges"->{<|From, To, Kind, Weight|>}|>` (event log を 2000 件まで replay)。重みは行動 (:99-100) と actor (Owner 1.0 / Tool 0.5 / LLM 0.3、:98)。
- RetrievalEpisode (:273-380): 辺は Retrieved / Influenced / RefinedTo。行動ログは PL 1.0、Tags {PrivateBehaviorLog, NoCloudLLM}。

### 2.11 ID と URI

- 予約された名前空間 (`$SourceVaultURINamespaces`、mcp.wl:396-399): object, chunk, artifact, hash, group, relation, snapshot, record, citation, file, packageapi, directive。項数 (:401-406): hash / snapshot / group は 2、ほかは 1。知らない名前空間と項数の不一致は `Valid->False` (:421-429)。
- `SourceVaultCanonicalURI` の usage (mcp.wl:89-92): URI を key・edge・group member・SourceRef として保存する前に必ず正規化する、と書いてある。
- 実際に使われている予約外の接頭辞 (直下の .wl、出現数): `sv://mail/` (crosslink 1・knowledgehome 10・mailbrowse 2・mailstructure 2・mailsuggest 8・mining 5・oopsseed 4)、`sv://computenb/` (SlideWorkflow 13・knowledgegraph 1・papernb 5)、`sv://kb/` (kb 3)、`sv://nbcell/` (crosslink 1・nbindex 1)、`sv://workflow/` (workflowcatalog 1)、`sv://mailsession/` (crosslink 1・oopsseed 1)、`sv://slidetalk/` (slidedeck 2)、`sv://web/` (mcp 1・mining 2)、`sv://release/` (anonymize 7)、`sv://kg/` (integrity 1)、`sv://eagle/` (mining 1)。
- メールは **2 通りの URI** がある: 横断検索の行は `sv://record/<recordId>` (maildb.wl:1617)、crosslink の anchor は `sv://mail/<id>` (crosslink.wl:230)。
- sv 以外の参照の接頭辞: `svtopic:`、`sventity:`、`svmailsession:`、`svmailpara:`、`svobj:`、`svview:`、`svedge:`、`svannotation`、`svepisode` など。

---

## 3. 公開 API

### 3.1 横断検索 (SourceVault.wl)

| 関数 | 一言 | 場所 |
|---|---|---|
| `SourceVaultSummaries[query, opts]` | 全 provider の行を連結 → Kind・日付・著者で絞る → Date 降順。Options: Limit, Providers, Kind, FetchMetadata, Format, Since, Until, On, Author, Folder | :4729-4800 |
| `SourceVaultSummariesView[query \| rows, "MaxRows"]` | 行ボタンつきの表。**行のリストをそのまま渡せる** | :4806-4816 |
| `SourceVaultRegisterSummaryProvider[name, fn]` | provider の登録。`fn[query, opts]` → 共通行 | :4711 |
| `SourceVaultSources` / `SourceVaultSourceRow` | ingest 済みソースの一覧と 1 行 | :4375、:4307 |
| `SourceVaultResolveReference[ref]` | `sv://snapshot/…`・`src-…`・URL → `<|Status, SourceId, URI, File, URL, Title, Authors, Published, Kind, PrivacyLevel, Notebook|>` | :3933-3983 |
| `$SourceVaultCatalogViewMaxRows` | View が一度に描く行数の上限 (既定 200) | :4324 |

`SourceVaultCatalog` という関数は **無い** (直下の .wl にあるのは `SourceVaultMCPCatalog` と上の変数だけ)。
`SourceVaultSearch` は SourceVault.wl ではなく searchindex.wl にある。

### 3.2 release-gate つきの検索 (searchindex.wl / lexical.wl)

| 関数 | 一言 | 場所 |
|---|---|---|
| `SourceVaultRegisterReleaseContext` / `SourceVaultEvaluateReleasePolicy[source, ctx]` | PL の上限とタグの条件の登録と判定 | :429-470 |
| `SourceVaultSearch[query, "ReleaseContext" \| "Group", "Index", "Limit"]` | context 必須。Index 指定なら projection index、無ければ PDFIndex の legacy 経路 → gate | :983-1036 |
| `SourceVaultBuildProjectionIndex[ctx, "Chunks", "IndexKind", "IndexId", "EntityDictionary", "Overwrite"]` | Permit の chunk だけで索引を作る。IndexKind: KeywordBigram / KeywordBM25V1 / DenseV1 | :1123-1165 |
| `SourceVaultLoadSearchIndex` / Unload / Reload / List / Status | 索引をメモリに読む | :1167-1191 |
| `SourceVaultHybridSearch[query, "ReleaseContext", "BM25Index", "DenseIndex", "RRFConstant"->60]` | BM25 と dense を RRF で融合 | :1492-1504 |
| `SourceVaultBuildPrimerIndex` / `SourceVaultPrimerSearch` | 要約 (primer) の索引と検索。BM25 + mining boost + 重要度 − 古さ | :1201-1287 |
| `SourceVaultRegisterSearchGroup[name, spec]` | context + PDFIndex の profile + 移行規則をまとめて登録 | :788-832 |
| `SourceVaultRevokeObject` / `SourceVaultBuildRevocationSet` | 取り消し | :478、:527-555 |
| `SourceVaultRegisterEmbeddingProvider[name, fn]` / `SourceVaultSetEmbeddingProvider` / `SourceVaultEmbeddingProvider[]` / `SourceVaultEmbedTexts[{text…}]` | 埋め込みの provider 登録簿 | :1378-1385 |
| `SourceVaultRegisterHTTPEmbeddingProvider[name, "URL","Model","AuthToken","Normalize","SetActive","TimeoutSeconds"]` | OpenAI 互換 `/v1/embeddings` を叩く provider | :1435-1448 |
| `SourceVaultNormalizeSearchText` / `SourceVaultSearchTerms` | NFKC の正規化と語の切り出し | lexical.wl:294-295 |
| `SourceVaultBuildLexicalStats[chunks, "EntityDictionary"]` / `SourceVaultLexicalRank[query, stats, "Limit", "Breakdown"]` / `SourceVaultExplainSearchScore` | BM25 の統計と順位付け。純関数 | lexical.wl:190-193、:256-285 |
| `SourceVaultEvaluateSearch` / `SourceVaultIndexSearcher` | 検索の評価の枠 | :1528、:1546 |

### 3.3 KB (kb.wl)

| 関数 | 一言 | 場所 |
|---|---|---|
| `SourceVaultKBIngestSlideDeck` / `…SlideDecks` / `…PDFCollection` / `…Texts` | 取り込み | :423-569、:657-、:1648-1692 |
| `SourceVaultKBBuild[kbId, "ReleaseContext","Dense","MaxChunkCharacters","MaxTopics","EntityStream"]` | chunk・トピック・グラフ・BM25 (・dense) を作って index.wxf に保存 | :1130-1224 |
| `SourceVaultKBSearch[kbId, query, "Limit","Hops"->3,"Damping"->0.45,"UseGraph","UseDense","DeadlineMs"->400,"FrontierCap"->240,"SourceId","Explain"]` | BM25 の種 → 伝播 → スライド単位に集約 → gate | :1340-1460 |
| `SourceVaultKBNeighbors[kbId, seed, opts]` | ノードまたは {sourceId, slideIndex} を種にした k ホップ近傍 (Hops 2) | :1698-1771 |
| `SourceVaultKBGraph[kbId, "Center","Radius"->2,"MaxVertices"->200,"Kinds"]` | `Graph[…]` を返す | :1773-1805 |
| `SourceVaultKBAnswer` | 根拠つきの答えの材料 (LLM を呼ばない) | :1501-1593 |
| `SourceVaultKBLoad` / Unload / LoadedQ / Status / Sources / List / `SourceVaultKBSearchView` / `SourceVaultKBExplain` | 管理と表示 | :1230-1260、:1623-1638 |
| `SourceVaultKBRefreshDeckPrivacy` / `SourceVaultKBCaptionFigures` / `SourceVaultKBSetCaption` | PL の取り直し・図の説明 | :571- |

### 3.4 crosslink (crosslink.wl)

| 関数 | 一言 | 場所 |
|---|---|---|
| `SourceVaultCrossLinks[anchor, "Providers","Limit"->12,"PerProviderLimit"->8,"MiningBoost","MinScore","ExcludeSelf"]` | anchor に近いものを全 provider から集めて RRF で融合 | :416-469 |
| `SourceVaultCrossLinkAnchor[anchor]` | anchor → 検索用のプロファイル | :157-175 |
| `SourceVaultRegisterCrossLinkProvider[name, <|"SearchFn","Kinds","Description"|>]` | provider の登録。登録済み: oops / mailbrowse / summaries (:342-350)、talkqa (talkqa.wl:1536) | :110 |
| `SourceVaultCrossLinksView[anchor, opts]` | ヘッダ + 表 (種別・Title のボタン・Score・Snippet・出典) | :520-569 |
| `SourceVaultCrossLinkOpen[kind, id, mbox, uri]` | 種別ごとの View を開き、SearchClick を記録 | :496-515 |
| `SourceVaultCrossLinkAssertTopics[anchor]` | TopicTag を anchor の URI に assert (任意) | :399 |

### 3.5 nbindex とノートブックの索引

| 関数 | 一言 | 場所 |
|---|---|---|
| `SourceVaultNotebookSearch[query, "AccessLevel"->0.5, "Limit"->50, "AskAgain", "Merge"]` | I0 (と、尋ねられる評価なら I3) を引く | nbindex.wl:752-820 |
| `SourceVaultNBIndexScan` / `…NoteNotebook` / `…Cells` / `…SchemaSearch` / `…Missing` / `…Status` / `…Merge` / `…Close` / `…WriteShard` | 走査・一覧・断片の書き込み・まとめ | nbindex.wl:36-64、:387-446、:509、:687、:726 |
| `SourceVaultNotebookSearchView` / `SourceVaultCoursePersonLookup` | View と人の検索 (未読) | nbindex.wl:72、:77 |
| `SourceVaultIndexNotebook[path, "ExtractHeader","ExtractTodos","ForceReindex"]` | Header・Todo・snapshot を作る (mtime で読み飛ばす) | SourceVault.wl:10146 |
| `SourceVaultIndexNotebookFolder[dir]` | フォルダごと | SourceVault.wl:10451 |
| `SourceVaultFindNotebooks["Keywords","Title","Deadline","NextReview","Eventdate","Status","Scope","OpenTodos"]` | 登録済みの全ノートブックを条件で絞る | SourceVault.wl:10510-10569 |
| `SourceVaultFindTodos` / `SourceVaultNotebookSummary` / `SourceVaultRegisterNotebookSummary` / `SourceVaultNotebookSemanticHash` / `SourceVaultNotebookUUID` | Todo・要約・ハッシュ・UUID | SourceVault.wl:10591、:11535、:10938 |

### 3.6 PDFIndex・Eagle・searchview

| 関数 | 一言 | 場所 |
|---|---|---|
| `pdfIndex[path, Privacy, Keywords, Title, Collection, ForceReindex]` | 1 つの PDF を chunk・要約・埋め込みにして保存 | PDFIndex.wl:24-31 |
| `pdfSearch[query, n, Collection, MaxItems, MinPrivacy, MaxPrivacy]` | キーワード 0.7 + 埋め込み 0.3。戻りは Dataset (rank, score, page, docTitle, docId, summary, tags, context, chunkIdx) | PDFIndex.wl:4109-4133 |
| `pdfLoadIndex` / `pdfListCollections` / `pdfListDocs` / `pdfGetChunk` / `pdfSearchForLLM` / `pdfAskLLM` / `pdfSearchUI` / `pdfReembed` | 読み込み・一覧・LLM 用の文・UI・埋め込みの作り直し | PDFIndex.wl:46-107 |
| `SourceVaultEagleSearch[query, "Tags","Folder","Ext","DateFrom","DateTo","IncludeSummary",…]` | name / annotation / url / tags / 要約 / フレームの説明 / ノートの追記の部分一致 | eagle.wl:1159-1218 |
| `SourceVaultEagleSummaries` / `…SummariesView` / `…SummaryRow` / `…ObjectInfo` / `…IndexSearch[pred]` | 要約の一覧・表・共通行・参照の解決・述語での検索 | eagle.wl:3638、:3653、:3516、:3471、:3188 |
| `SourceVaultBuildSearchView` / `SourceVaultRenderSearchNotebookView` / `SourceVaultFollowSearchViewLink` | 検索結果のグラフ View のデータと描画 | searchview.wl:103-228 |
| `SourceVaultRecordTopicItemInteraction` / `SourceVaultAppendGraphAnnotation` / `SourceVaultBuildInteractionMetaGraph` | 行動の記録・ノードへの注釈・メタグラフ | searchview.wl:178-260 |
| `SourceVaultStartRetrievalEpisode` / `…RecordSearchAttempt` / `…CloseRetrievalEpisode` / `…BuildRetrievalEpisodeGraph` / `…EpisodeInfluenceScores` / `…SearchEpisodeMemory` | retrieval episode | searchview.wl:273-380 |
| `SourceVaultAgenticSearch` / `SourceVaultCascadeSearch` / `SourceVaultClassifyQueryComplexity` / `SourceVaultSelectSearchContextProfile` | 決定的な planner・段階検索・質問の分類 | searchview.wl:406-616 |

---

## 4. いまあるグラフ・リンク・類似度・索引の仕組み

### 4.1 索引の一覧

| 索引 | 単位 | スコア | 保存先と形式 | PL での分け方 |
|---|---|---|---|---|
| 横断検索 | 1 行 = 1 ソース・1 item・1 メール・1 暗号化セル・1 PDF 文書・1 todo・1 workflow | **無し** (部分一致で絞り、Date 降順) | 索引を持たない。各 provider が自分のストアを毎回読む | 行ごとの `PrivacyLevel`。戻り値は行の最大 PL を評価スコープに記録 (`iSVCatalogPrivateResult` :4329-4336、`iSVCatalogProbeMaxPL` :4841) |
| projection index | 呼び出し側が渡す chunk | KeywordBigram (全文一致 3.0 + 語 1.0 + bigram 0.25、:1110) / BM25 (4 stream) / dense (cosine、平均を引いて正規化) | `PrivateVault/snapshots/SourceVaultProjectionIndex/<hex 2 桁>/<hex>.json` + 別名 `snapshot-alias/…/<indexId>.ref.json` (core.wl:685-689)。JSON。分類の鍵の組が強制されていれば暗号化 (core.wl:710-716) | **release context ごとに別の索引** (作るときの gate で Permit だけを入れる) + 検索のたびに gate をやり直す |
| primer index | 要約 (primer) の item | BM25 + mining boost (上限 0.2) + 重要度 0.1 − 古さ 0.15 | 同じ snapshot の仕組み (保存の詳細は未読) | 同上 |
| KB | Slide / Figure / Passage の chunk (1500 字まで) | BM25 の種 (最大値で正規化) + dense の種 (0.7 倍、任意) + トピックの種 → 伝播 → スライド単位に集約 (best + 0.25·残り) | `PrivateVault/kb/<kbId>/index.wxf` (無ければ LocalState/kb、:212-219)。WXF。ほかに manifest.json、sources/*.wxf、media/*.png、captions.wxf | **1 つの kbId に 1 つの context** (索引のファイルは kbId ごとに 1 つ、:1210)。既定の context は kb-public (MaxPL 0.35) と kb-local (MaxPL 0.85) (:260-274) |
| crosslink | provider が返す行 | provider ごと (OOPS・メールは各自の検索、summaries は一致した語の数) → RRF `1/(60+rank) + 0.001·min(score, 20)` → mining の rerank (上限 0.2) | **保存しない** | 行に PL があれば持ち回るだけ。gate は無い |
| nbindex I0 | 暗号化セル 1 個 (ラベル・スキーマ) | 語を全部含むか (Hits の数) | `LocalState/nbindex/i0.json` (:121, :200)。JSON、平文 | 行の PL = Max[スキーマの PL 0.3, ノートブックの PL] (:245-252)。呼び出しの AccessLevel 以下だけ返す |
| nbindex I3 | 暗号化セル 1 個の平文 (60000 字まで) | 同上 + Snippet | `PrivateVault/nbindex/shards/<name>.sve`、`segments/seg-….sve` + `.json` (:170-178)。SVEF v2 の暗号 | 境界は AccessLevel 0.95 (:98)。尋ねられる評価でだけ復号。メモリの保持は使わない 60 秒・最長 600 秒 (:99) |
| ノートブックの索引 | ノートブック 1 冊 (Header・Todo・要約) | 無し (条件に合うかどうか) | `PrivateVault/notebooks/{sources, snapshots, assets, todos/by-notebook, todos, review, lint}` (:8442-8505)。JSON と JSONL | snapshot の PL は `NBAccess`NBFileSpec` から (混ざっていれば最大、判定できなければ 1.0、:8876-8886)。要約は Public 0.0 / 宣言なし 0.2 / Private 0.4 |
| PDFIndex | chunk (表・本文・図) | `0.7·kw/max(kw) + 0.3·emb`。emb は (類似度 − 中央値)/(最大 − 中央値) を 0〜1 に (:4004-4016, :4060-4064) | `<collection>/doc_*.wl`・`chunks_*.wl` など。`Put` した WL の式。埋め込みのベクトルも chunk の中 | **文書の privacy > 0.5 は `pdfindex_private/`、それ以外は `claude_attachments/pdfindex/`** (:2538-2540、:313-323)。検索のとき MinPrivacy / MaxPrivacy で絞る |
| Eagle | item 1 個 | 無し (部分一致、日付順) | Eagle のライブラリが正本。SourceVault の側は PrivateVault/eagle (要約 record・itemcache・pages・notes) | item の実効 PL = record の PL、無ければ Min[ライブラリの既定 (1.0), Cloud-Publishable の上限 0.45] (:3493-3496、usage :161-162) |

規模の目安 (ファイルの個数と大きさだけ数えた): PDFIndex のコレクションのフォルダは 4 つあり、中身があるのは 1 つ (文書 8 件、約 69 MB)。ほかの保管先は数えていない。

### 4.2 決定的なリンク (いまあるもの)

- KB の構造の辺: Chunk→Slide、Slide→Deck、Slide↔次の Slide (kb.wl:1057-1116)。取り込みの構造から機械的に決まる。
- ソース → 翻訳ノートブック: `SourceVaultResolveReference` の `"Notebook"` (SourceVault.wl:3933-3983)、行の「翻訳NB」欄 (`$iSVRowPaperNBRefs`)。登録簿は papernb.wl (他領域)。
- 論文ページ (web) → オープンアクセスの PDF: メタの `"OpenAccessPDF"` (SourceVault.wl:4139-4145)。
- Eagle の item → ingest 記録・要約 record・ノート (id で結ぶ)。
- 暗号化セル → ノートブック (I0 の `Notebooks[key].Cells`)。Todo → ノートブック (`NotebookRef`)。
- PDF の chunk → 文書 (`docId`)、ページ (`pageNum`)。

これらは **どれも同じ系統の中の親子関係** で、系統をまたぐ決定的なリンクは、ソース → 翻訳ノートブックと web → PDF くらいしか見当たらない。

### 4.3 類似によるリンク (いまあるもの)

- **crosslink の全部**。BM25 か部分一致で引いた候補を RRF で融合したもの。保存しない。決定的なリンクは 1 つも無い。
- KB の Chunk↔Topic の辺。同じ語を含む chunk を Topic ノードが束ねる。デッキをまたぐ結合はここだけ。Topic は事実上「同じ語を含む chunk の集合」の代理 (超辺を 2 項の辺に展開した形)。
- KB と HybridSearch の dense の腕 (任意)。
- PDFIndex の埋め込みの得点。
- series.wl の埋め込み (メールの系列の候補、他領域。`SourceVaultEmbedTexts` を借りている、series.wl:700-722)。
- mining 層の rerank (`SourceVaultMiningRerank`、crosslink.wl:356 から呼ぶ)。クリックの履歴が次の順位に効く。

### 4.4 グラフの作りと the KG の検索に広げられるか (kb.wl)

- 伝播 `iKBPropagate[adj, seeds, hops, damping, frontierCap, deadline]` (:1303-1318): 各ホップで `nxt[to] += damping·s·w`、上位 frontierCap だけ残す、合計に足す。隣接リストと種の連想だけを受け取る純関数なので、**グラフの中身を問わずそのまま使える**。締め切り (DeadlineMs) つき。
- 広げるときの制約:
  - 辺に種別が無い (重みに畳まれている)。「引用」「同じ話題」「同じ時期に開いていた」を区別して重みを変える、という使い方は、辺の表を別に持たないとできない。
  - 索引は kbId ごとに丸ごとメモリに載る (`$kbLoaded`)。全メール・全 OOPS を 1 つの KB に入れる作りではない。
  - 1 つの kbId に context は 1 つ。PL の帯ごとに kbId を分けることになる。
  - トピックは語の頻度だけで決まる。mining 層の `svtopic:` とは別物で、対応づけは無い。
- request-time gate (:1340-1460 の中) と供給点の記録 `iKBProvServed` (:1597)、`iKBIntegrityFilter` (:1612) は、結果を返す直前の共通の後処理として参考になる。

### 4.5 dense 検索

- **ある**。searchindex.wl:1354-1504。provider の登録簿、DenseV1 の索引、HybridSearch、KB の dense の腕 (`"Dense"->True` で作り、`"UseDense"->True` で使う。どちらも既定は False)。
- 既定の provider は `HashingNGramV1` (文字 2-gram・3-gram の hashing、256 次元、:1360-1376)。**意味の近さは測れない**。
- bge-m3 は `SourceVaultRegisterHTTPEmbeddingProvider` を呼んだときだけ。既定のモデル名と接続先は `Global`$embeddingModel` (= "text-embedding-baai-bge-m3-568m")、`Global`$embeddingEndpoint` (= "http://localhost:1234/v1/embeddings") で、PDFIndex と共有 (PDFIndex.wl:1639-1651、searchindex.wl:1392-1393)。
- 直下の .wl で `SourceVaultRegisterHTTPEmbeddingProvider[` を **呼んでいるのは series.wl:716 だけ**。DenseV1 の索引を実際に作る呼び出しは、定義のほかには見当たらない (`"DenseV1"` の出現は searchindex.wl の 3 行だけ)。つまり dense の経路は用意されているが、日常の検索では使われていない。
- 探索は全件との内積 (近似近傍探索なし)。ベクトルは索引のレコードの中に入る (projection index は JSON、KB は WXF)。
- `SourceVaultEmbeddingFunction` という名前は直下の .wl に 0 件。
- **差し込み口**: (a) `SourceVaultRegisterEmbeddingProvider[name, fn]` で `fn[{text…}]` → ベクトルのリスト、(b) chunk の `"EmbedText"`、(c) `SourceVaultBuildProjectionIndex[…, "IndexKind"->"DenseV1"]`、(d) `SourceVaultHybridSearch` の `"DenseIndex"`。境界の gate (`SourceVaultLLMBoundarySelfGateRefusedQ`、:1418-1422) と、送り先が同じ機械かどうかの確かめ (series.wl:706-711 の `ClaudeLocalLLMAccessCheck`) は、the KG でも通す必要がある。

### 4.6 「ある対象に関連するものを全種類から探す」関数

- **`SourceVaultCrossLinks` だけ**。ただし anchor はメール・OOPS・Eagle・自由文に限られる。
- 種別の中に閉じた related / neighbors は多い: `SourceVaultKBNeighbors` (kb.wl:151)、`SlideGraphRelated` (SlideWorkflow.wl:315)、`SourceVaultKnowledgeHomeNeighborhoodSearch` (knowledgehome.wl:120)、`SourceVaultMailBrowseTopicRelated` (mailbrowse.wl:91)、`SourceVaultPackageApiRelated` (packageapi.wl:86)、`SourceVaultSeriesRelated` / `…RelatedFiles` (series.wl:66, 130)、`SourceVaultTalkQANeighbors` (talkqa.wl:123)、`SourceVaultExamSimilarPairs` (course.wl:143)。
- 「開いているノートブックの集合」を入力にする関数は、検索系の 6 ファイル (crosslink / searchview / searchindex / kb / nbindex / lexical) には無い (`Notebooks[]` の出現 0 件)。

---

## 5. PrivacyLevel・AccessLevel・暗号化の扱い

- **二段の gate** (searchindex.wl): 索引を作るときに Permit の chunk だけを入れ (:1134-1136)、検索のたびに結果へもう一度 gate を掛ける (`iGateBuildResults` :1309-1333)。context が無い・未登録なら Deny。`SourceVaultSearch`・`HybridSearch`・`PrimerSearch` は context の指定が必須。
- **匿名化の成果物 (Unlisted)** は context を解決する前に Deny (:432-438)。
- **取り消し**: event log の `ObjectRevoked` / `ObjectStateChanged` から集合を作り、結果を落とす (:527-555、:1343)。
- **横断検索の出口**: core は行の最大 PL を `SourceVaultPrivateResult` で評価スコープに記録し (SourceVault.wl:4329-4336)、View は `SourceVaultPrivateView` で赤枠と PL のバッジを付ける (:4339-4346)。PL の無い行は 1.0。
- **nbindex**: 平文に置くのはスキーマとラベルだけ (I0)。本文は鍵の組 "nbindex" で暗号化した断片 (I3)。I3 は尋ねられる評価でしか開けない (Dynamic・既定の Button・裏のタスク・FE の無いカーネル = MCP や service では引けない、ヘッダ :16-32、`iNBXScope` :548)。検索語は記録しない (氏名でありうる)。復号した断片は JSON として読み、式として評価しない。
- **PDFIndex**: PL 0.5 を境に保存先のフォルダを分ける。要約を作る LLM も 0.5 を境にローカルとクラウドを分ける (:2509)。SourceVault の gate とは別の仕組みで、`SourceVaultSearch` の legacy 経路が後から gate を掛ける。
- **Eagle**: item ごとの実効 PL。View の出力セルは、表示した item の最大 PL で機密の印を付ける (`SourceVaultEagleMarkViewCells`、usage :164)。
- **行動ログ**: retrieval episode と interaction は PL 1.0、Tags {PrivateBehaviorLog, NoCloudLLM} (searchview.wl:305)。関心の推定に使うと、その結果も同じ扱いになる。
- **snapshot の保存**: 分類の鍵の組が強制されていれば暗号化して書く (core.wl:710-716)。projection index がどの分類に入るかは未確認。
- **埋め込みの送り先**: HTTP provider は境界の gate を通る。トークンは `NBAccess`NBGetLocalLLMAPIKey[…, PrivacySpec -> <|"AccessLevel" -> 1.0|>]` で取り、FE のあるカーネルでしか取れない (searchindex.wl:1400-1409、PDFIndex.wl:1660-1668)。

---

## 6. the KG に再利用できる部品

1. **release context + projection index** (searchindex.wl:429-470、:1123-1165)。「アクセスレベル・プライバシーレベルごとに索引を複数持つ」という課題 4 の答えが、すでに動く形である。the KG のノード・辺・超辺を chunk の形 (`ChunkId, SearchFields, PrivacyLevel, Tags, State, ObjectURI`) に写せば、context ごとの BM25 索引と dense 索引がそのまま作れる。
2. **lexical.wl の BM25** (純関数)。日本語の正規化、4 stream、entity の辞書 (表記 → トピック)。保存を呼び出し側に任せているので、the KG のキャッシュの単位に合わせやすい。
3. **`iKBPropagate`** (kb.wl:1303-1318)。隣接リストと種だけで動く、締め切りつきの減衰伝播。the KG の「現在地から近いもの」にそのまま使える。`SourceVaultKBNeighbors` の入出力の形 (種 = ノード id、戻り = 得点つきの近傍) も雛形になる。
4. **横断検索の行と表** (SourceVault.wl:4120-4270、:4806-4816)。`SourceVaultSummariesView[rows]` は行のリストをそのまま受け取り、種別ごとの「開く」「タイトル」「翻訳NB」「スライドNB」のボタンを付ける。補助 View の結果の一覧は、共通キー (`Kind, Id, URI, Title, Summary, Date, PrivacyLevel`) を持つ行にすればこの表を流用できる。新しい種別は `$iSVRowTitleActions` / `$iSVRowOpenActions` に 2 行足すだけ。
5. **crosslink の枠** (crosslink.wl)。provider の登録簿、anchor → プロファイル、RRF の融合、自分の除外、mining の rerank、`SourceVaultCrossLinkOpen` (開くたびに SearchClick を記録)。the KG の「候補を出す層」としてそのまま使い、所有者が確かめた候補を辺として保存する層を上に足す形にできる。
6. **RRF** (`iSVRRFFuse`、searchindex.wl の HybridSearch)。
7. **埋め込みの provider 登録簿** (searchindex.wl:1378-1448)。bge-m3 の HTTP provider、平均を引く正規化、境界の gate、`EmbedText`。
8. **`SourceVaultAppendGraphAnnotation` と event log** (searchview.wl:190-203)。追記型で、作者・由来・ReviewState を持つ。超辺やグラフをまたぐ辺を「イベントとして積み、replay して表にする」やり方の先例 (`SourceVaultBuildInteractionMetaGraph` :231-260)。
9. **interaction / retrieval episode のイベント列** (searchview.wl:178-380)。actor の重み、行動の重み、影響の得点。現在地の推定の入力になる。
10. **nbindex の 2 段** (I0 / I3)。「低いアクセスレベルで引ける索引」と「鍵が要る索引」を分け、後者は尋ねられる評価でだけ開く、という作りは、the KG の高 PL の層の雛形になる。
11. **`sv://group/<a>/<b>` と `sv://relation/<id>`** (mcp.wl:396-406)。予約済みで未使用。超辺と辺の ID の置き場にできる (group は 2 項、relation は 1 項)。
12. **NotebookRef と SourceUUID** (SourceVault.wl:8775、:10258)。ノートブックのノード id。パスが変わっても追えるように UUID を併用する。
13. **`SourceVaultResolveReference`** (SourceVault.wl:3933-3983)。URI → タイトル・ファイル・PL・翻訳ノートブック。自分のメタだけを読む速い経路。
14. **SearchView の `LazyLoadPolicy`** (MaxInitialNodes 80、ExpandDepth 1) と `SourceVaultKBGraph` の `Center / Radius / MaxVertices`。大きいグラフを一度に描かない作りの先例。
15. **PDFIndex の chunk** (要約・entities・tags・埋め込みつき)。論文のノードの下に段落のノードを置くときの素材。

---

## 7. the KG から見て欠けているもの

1. **保存される、グラフをまたぐ辺の表が無い**。crosslink は毎回計算する。「以前この 2 つを結び付けた」という事実が残らない (残るのはクリックのイベントだけ)。辺の種別 (引用・被引用・同じ話題・派生)、向き、由来 (決定的 / 類似 / 所有者の確認)、確信度を持つ記録が要る。
2. **超辺が無い**。ノード集合に付くタグ・要約・時刻の表現が無い。`GraphAnnotation` の対象はノード 1 個。KB の Topic が唯一それに近いが、語の頻度から自動で決まるもので、名前も要約も所有者の確認も持てない。
3. **共通のノード id が無い**。`SourceVaultParseURI` の知らない名前空間が 11 種類使われている。同じメールに `sv://record/…` と `sv://mail/…` がある。pdfindex の行には URI が無い。KB は `sv://kb/<kbId>/<chunkId>` と `kb:<kbId>:<chunkId>` の 2 つを持つ。
4. **anchor の種類が足りない**。ノートブック・スライド・デッキ・論文 (翻訳ノートブック)・計算ノート・KG のノード・暗号化セルを anchor にできない。「いま開いているノートブックから関連を引く」入口が無い。
5. **ノートブックの本文の索引が無い**。あるのは Header・Todo・要約と、暗号化セルだけ。普通のセルの文を chunk にした索引は無いので、ノートブックを the KG のノードにしても、中身で引けない。
6. **横断検索にスコアが無い**。部分一致と日付順。crosslink の summaries provider は、語ごとに引いて一致数を数えるだけ。全種類にまたがる BM25 や dense の索引は無い。
7. **意味検索が実質使われていない**。既定は hashing。bge-m3 の索引はどの種別についても日常的には作られていない (PDFIndex を除く)。
8. **「開いているノートブックの集合 + 時刻」を扱う関数が無い**。現在地の推定の入力 (FE の `Notebooks[]`、選択中のセル、最近開いたもの) を記録する層が無い。
9. **KB はデッキ専用で、1 つの KB に閉じる**。複数の KB をまたぐ近傍、メールや OOPS を含む近傍は引けない。
10. **辺の種別ごとの重み・絞り込みができない** (KB の辺は重みだけ)。
11. **View**: 検索欄 + LLM のチャット欄 + 結果の一覧を 1 つにまとめた補助 View は無い。`SourceVaultRenderSearchNotebookView` は枠つきの Column だけでボタンが無い。`SourceVaultCrossLinksView` は表だけ。巨大なグラフを一望する View も無い (`SourceVaultKBGraph` は 200 頂点までの `Graph`)。
12. **索引の更新の単位**。projection index と KB は作り直し (全体を build)。追記・差分の更新は無い。nbindex だけが断片 → まとめ (segment) の増分の形を持つ。
13. **近似近傍探索が無い**。全件の内積。全メール・全 OOPS の段落に広げると、メモリと時間の両方で効いてくる (課題 4。稼働を確かめてからでよい)。

---

## 8. 罠

1. **後から読み込まれるパッケージの記号は `SourceVault`` を付けて書く**。素の名前で書くと Private の側に別の記号ができ、ボタンを押しても何も起きない (crosslink.wl:33-35、SourceVault.wl:10190-10194、maildb.wl:1680-1685)。
2. **provider は相手が読み込まれていないと空を返す**。crosslink の oops・mailbrowse は自動で読み込まない (crosslink.wl:271、:290、ヒントは :534-537)。「関連が無い」のか「読み込まれていない」のかを結果から区別できない。
3. **`SourceVaultPrimerSearch` は取り消しが効かない疑い**。`revSet = SourceVaultBuildRevocationSet[]` (searchindex.wl:1259) をそのまま `KeyExistsQ[revSet, objId]` (:1274) で見ているが、戻りは `<|"HotRevocationSet","Epoch","BuiltAtUTC"|>` (:552) なので、objId は見つからない。`iNativeSearch` (:1343) は `Lookup[…, "HotRevocationSet", <||>]` で正しく取っている。直していない。primer の経路を the KG に使うなら先に直す。
4. **`SourceVaultKBRoot` の usage と実装が食い違う**。usage と冒頭のコメント (kb.wl:57-59、:204) は「LocalState 配下、Dropbox 非同期」と言うが、実装は PrivateVault を優先する (:212-219、「LocalState は他のプロセスから見えないことがあった」)。KB の索引は共有の保管先に載る。
5. **`SourceVaultRenderSearchNotebookView` の usage は Button と言うが、実装は枠つきの Column だけ** (searchview.wl:20-22 と :149-157)。
6. **予約外の URI は `SourceVaultParseURI` で `Valid->False`**。`sv://kb/…`・`sv://nbcell/…`・`sv://mail/…`・`sv://computenb/…` を the KG のキーにして `SourceVaultCanonicalURI` を通すと落ちる。名前空間を足すか、既存の id を予約済みの形 (`sv://object/…`、`sv://record/…`) に写す対応表が要る。`sv://nbcell/` は解決先が無い、と crosslink.wl:511 のコメントにもある。
7. **LexicalStats は正規化した全文を持つ** (`ChunkTerms[cid]["NormText"]`、lexical.wl:217-219)。索引のファイルは本文そのもの。projection index の `"Chunks"` も chunk を丸ごと持つ。索引の PL は中身の最大 PL として扱う。
8. **索引はカーネルごとにメモリに載る** (`$kbLoaded`、`$loadedProjections`、`$pdfIndexCache`、`$svSearchViews`)。FE のカーネル・MCP のカーネル・service で別々。KB だけは作り直しを stamp (更新時刻 + 大きさ) で見て読み直す (kb.wl:1248-1255)。projection index は `Overwrite` で自分のカーネルのキャッシュを捨てるだけ (:1162)。
9. **1 つの kbId に索引は 1 つ**。同じ kbId を別の context で作ると上書きになる (kb.wl:1210 は kbId だけでパスを決める)。
10. **KB の伝播は Hops 2 では前後のスライドに届かない** (kb.wl:1338-1339)。既定は 3。
11. **`Cases[_String]` を素で使うと、オプションの値や CompressedData を拾う** (kb.wl:276-295)。ノートブックのセルから文を取るときの注意。
12. **文字の種類は script 名でなくコードポイントの範囲で書く** (kb.wl:178-183)。
13. **PDFIndex の埋め込みの文は 2000 字で切られる**。`$embeddingTextWindow = 6000` (PDFIndex.wl:1655) で文を作るが、`iEmbedViaLMStudio` が `StringTake[#, UpTo[2000]]` (:1696) で切る。非同期の経路 (:3238 付近) は未読。
14. **PDFIndex は `Print` で進み具合を出す** (`pdfLoadIndex` :3798、`iPdfSearchRaw` :4044、:4074)。View の Dynamic や MCP の経路から直接呼ぶと出力が混ざる。`SourceVaultSearch` の legacy 経路は PDFIndex を読み込む。横断検索の pdfindex provider は PDFIndex.wl を読み込まず、`doc_*.wl` のメタだけを読む (searchindex.wl:837-963)。
15. **`pdfGetChunk` は配列の位置で引く**。結果の `chunkIdx` は全体の配列の位置で、文書の中の番号 (`globalIdx`) ではない (PDFIndex.wl:4128-4131)。索引を作り直すと位置が変わるので、the KG のノード id に使えない。`docId + globalIdx` のほうが安定。
16. **PDFIndex の Private 文脈では `Global`` が `$ContextPath` に残る**。左辺を短い名前で書くと Global の変数になる (PDFIndex.wl:1643-1646、2026-12-25 の修正)。
17. **NotebookRef はパスのハッシュ**。ファイルを動かす・名前を変えると別のノードになる。辺をつなぎ直す手当て (SourceUUID での追跡) が要る。
18. **`SourceVaultFindNotebooks` は登録済みの全ノートブックについて `SourceVaultIndexNotebook` を呼ぶ** (SourceVault.wl:10527-10559)。mtime のキャッシュがあるとはいえ、件数に比例する。View の Dynamic の中から呼ばない。`"Keywords"` は Header.Keywords・Header.Title・ファイル名・親フォルダ名の部分一致で、本文は見ない (:9592-9599)。
19. **`SourceVaultResolveReference` は 1 回が重かった経緯がある** (250 件で 1 回 0.87 秒、200 行の描画が 172 秒、SourceVault.wl:3925-3932 のコメント)。行ごとに解決する表は、まとめて引くか、行に必要な値を先に入れておく。
20. **searchview.wl の既定の作者に、所有者の名前を含む `sventity:owner:<名前>` がハードコードされている** (:190、:207、:276、:540)。the KG の由来の欄に使うなら設定値にする。
21. **nbindex の I3 は MCP・service・Dynamic から引けない**。補助 View の裏の更新 (Dynamic や ScheduledTask) で暗号化セルの本文を当てることはできない。ボタン (`Method -> "Queued"`) からの評価でだけ尋ねられる。
22. **KB の図の描画は FE が要る** (`iKBFERenderQ`、kb.wl:360)。
23. **mail の行の「開く」は必要なシャードだけを遅れて読む** (maildb.wl:1675-1699)。復号できなければヘッダだけの窓になる。補助 View からメールを開くときも、この登録済みの関数を通す (自前で本文を読まない)。
24. **Dropbox の競合コピーのような名前のファイルは読まない** (nbindex.wl のヘッダ :16-32)。索引のフォルダを走査するときの決まり。

---

## 9. 未確認の点と次に確かめるとよいこと

- **projection index と primer index が、実際にどの種別について作られ、使われているか**。`SourceVaultBuildProjectionIndex` の呼び出し元 (oopsseed・mailgraph・knowledgehome など他領域) を Grep していない。作られていれば、the KG の索引の出発点になる。
- **projection index の snapshot が保存時に暗号化される分類かどうか** (core.wl:708-716 の `iSVARShould` の条件)。
- **mining 層の `svtopic:` と KB のトピック、lexical.wl の entity の辞書の関係**。entity の辞書をどこが作って渡しているか。
- **`SourceVaultMCPSearch` と data adapter** (mcp.wl:4012-4104: packageapi / search / snapshot / web / eagle / mail / directive / filesystem、llmlog.wl:1268)。ローカル LLM のチャット欄から the KG を引くときの入口になるはずだが、中身は読んでいない。
- **`SourceVaultKnowledgeHomeNeighborhoodSearch`・`SlideGraphRelated`・`SourceVaultTalkQANeighbors`** の入出力。crosslink と役割が重なるかどうか (他の調査領域)。
- **searchindex.wl の 1550 以降** (TPO / PurposeIndex / AnswerForInteraction、マルチモーダルの event と media index、survey、knowledge、eval)。関数名しか見ていない。「目的別の索引」は現在地の推定に関係するかもしれない。
- **kb.wl の 575-880** (PDF コレクションの取り込み、図の説明) と **1469-1590** (KBAnswer)。
- **nbindex.wl の 890 以降** (`SourceVaultCoursePersonLookup`、`SourceVaultNotebookSearchView`)。検索欄つきの View の作りの先例になりうる。
- **`$chunkMaxChars` / `$chunkOverlap` の値** (PDFIndex.wl)、PDFIndex の非同期の経路 (:3238 付近) の埋め込み。
- **Eagle の要約 record の保存先の正確なパスとスキーマ** (`iSVEGSummaryCacheEnsure`、`SourceVaultEagleSummarize` :2654)。要約の PL の決め方の全体 (クラウドで要約したものは 0.0、usage :162)。
- **ノートブックの要約** (`SourceVaultNotebookSummary` :11535、`iNotebookSummaryPath` :8508) の record の形と、要約が横断検索に出ているか (summary provider には "notebooks" が無い = ノートブックの要約は横断検索に出ない、と読めるが、`SourceVaultSources` の側に入っているかは未確認)。
- **実際の規模**。メールの段落・OOPS のトピック・ノートブック・デッキ・KB の chunk の件数。数えたのは PDFIndex だけ。全件の内積と全体のメモリ常駐が成り立つかどうかは、この数で決まる。
- **Wolfram 15.0 の組み込みのハイパーグラフ関連の関数**。直下の .wl では使われていない (0 件)。何が使えるかは実装の調査とは別に確かめる (カーネルを起動していないので、ここでは確かめていない)。
- **`SourceVaultSummaries` の mail provider の中身** (maildb.wl:1600-1647 の前半)。索引 (index-first) を引いているのか、シャードを読むのか。補助 View の応答の速さに関わる。
