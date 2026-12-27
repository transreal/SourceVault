# oops-ml アーカイブのトピック分解と検索 — 現状の実装の調査メモ

- 調査日: 2026-12-26
- 範囲: `SourceVault_oopsseed.wl` (1869 行、全文)、`SourceVault_lexical.wl` (299 行、全文)、`SourceVault_crosslink.wl` (573 行、全文)、`SourceVault_knowledgehome.wl` (1040 行、全文)、`SourceVault_searchindex.wl` / `SourceVault_mcp.wl` / `SourceVault_core.wl` / `SourceVault_atrest.wl` / `SourceVault_privacy.wl` / `SourceVault.wl` / `SourceVault_searchview.wl` / `SourceVault_mailstructure.wl` / `SourceVault_mailbrowse.wl` / `SourceVault_mailsuggest.wl` / `SourceVault_knowledgegraph.wl` の該当箇所、`SourceVault_info/docs/api_oopsseed.md`・`docs/examples/oops_example.md`・`design/sourcevault_search_foundation_implementation_spec_v1.md` §6.5
- 方法: 読み取りだけ。カーネルは起動していない。パスは `C:/Users/imai_/Dropbox/Mathematica-oneDrive/MyPackages/` からの相対。アーカイブと保管先は、ファイルの個数・大きさ・名前の型だけを見た (中身は読んでいない)
- 「無い」と書いた箇所は、正本のファイルに対する `grep -c` の件数で確かめた

---

## 1. 概要

- **OOPS とは**: 1992–2005 年の個人メーリングリストの過去ログ。約 6500 通、人手で付けた topic item が約 4100 個 (`SourceVault_info/docs/api_oopsseed.md:7`)。リストは main (`oops`)・`oops-ura` (私的)・`oops-omote` (公開可) の 3 系統 (`SourceVault_oopsseed.wl:1139-1159`)。
- **何の「種 (seed)」か**: 人手で付けた topic 辞書・topic 間の重み付き有向 relation・引用表を「seed オントロジ」として取り込み、(a) OOPS 自体の検索を良くし、(b) 一般メールに同じ形の topic を自動で付ける (auto-tag) ための語彙と辺の種にする (`SourceVault_oopsseed.wl:1-34`、`api_oopsseed.md:7`)。設計の出どころは検索基盤の仕様 §6.5「Mail topic item graph」(`design/sourcevault_search_foundation_implementation_spec_v1.md:615-892`)。
- **「トピックをパラグラフ分解して大きなグラフに再構成する」処理の正体**: `SourceVaultBuildTopicItemGraph` (`SourceVault_oopsseed.wl:1059-1124`)。メールを空行で段落に切り、段落ごとに topic を付け、**topic item をノード**、**同じ段落での共起 (CoParagraph)・引用越しの遷移 (QuoteTransition)・seed の relation (SeedRelation) を辺**とするグラフを作る。段落はノードではなく、辺とノードの根拠 (`SupportParagraphs`・`EvidenceRefs`) として ID だけが残る。
- **いまの使われ方**: このグラフは**メモリ上で毎回計算して返すだけで、保存されない**。常用されているのは、スレッド (session) 単位の BM25 検索と、スレッド → メール → topic と辿るノートブックの View、それに上へ載った 3 つの層 (crosslink = DB をまたぐ関連候補、Knowledge Home = topic 空間での位置と次に見るものの提案、searchview = 閲覧の記録)。
- **the KG から見た位置づけ**: 安定した ID を持つ topic 語彙 (約 4100) と、人手で確かめられた辺 (relation・引用・明示 topic) が既にあり、辺のレコードの形 `{From, To, EdgeKind, Weight, EvidenceRefs}` はスライドの KG (`SourceVault_knowledgegraph.wl:22-27`) と共通。一方、グラフの保存先・ほかの KG への辺・超辺・開いているノートブックからの入力は無い。

---

## 2. データモデル

### 2.1 原データ (置き場・個数・形式)

置き場は `Global`$dropbox` から導く (`SourceVault_oopsseed.wl:1376-1409`): 表 = `<dropbox>/udb/oops-ml-archive/oops-ml-archive/db/table`、メール = `…/oops-ml-generate`。

| ファイル | 大きさ (bytes) | 中身 | 取り込む関数 |
|---|---:|---|---|
| `item-name.index` | 139,191 | `(ns id) -> ラベル` の topic 辞書 | `SourceVaultImportOOPSItemNames` (349-379) |
| `item-relation.index` | 79,012 | topic 間の重み付き有向 relation (Down) | `SourceVaultImportOOPSItemRelations` (686-701) |
| `item-relation-up.index` | 92,263 | 同 (Up) | 同上 |
| `quote-table.index` | 477,711 | メール → 引用元メール + standard-quote id | `SourceVaultImportOOPSQuoteTable` (931-945) |
| `mail-to-item.index` | 417,096 | メール → 人手の topic (gold、評価用) | `SourceVaultImportOOPSMailToItem` (453-466) |
| `mail-info.index` | 590,457 | メール → list・著者・元ファイルの byte 位置 | `SourceVaultImportOOPSMailInfo` (468-482) |
| `item-to-mail.index` | 317,938 | topic → メール | **取り込まれていない** |
| `quoted-table.index` | 854,083 | 引用されたテキストと出現数 | **取り込まれていない** (コメントに名前が 1 回出るだけ、21 行) |
| `item-cf.index` | 291,605 | 不明 | **取り込まれていない** |
| `oops N.txt` × 161 | 計 28 MB | mbox 形式のメール本文 (月ごとのファイル) | `SourceVaultParseOOPSMailFile` (550-571) |

- 「取り込まれていない」は `SourceVault_oopsseed.wl` での `item-to-mail|item-cf|quoted-table` の件数 1 (コメントの 1 行) による。
- 表は **Common Lisp の S 式**で、`item-name.index` は CR 区切りの ShiftJIS (CP932)。メール本文は UTF-8 に変換済みで CR 行終端 (`api_oopsseed.md:29-31`)。
- `mail-info.index` の byte 位置は 2005 年の原ファイル基準で、いまの UTF-8 のファイルには使えない。本文は mbox を直接切る (`api_oopsseed.md:31,61`)。
- メールの区切りは `[\r\n]From oops-adm@\S+`、`X-Ml-Counter` のあるものだけを採る (`SourceVault_oopsseed.wl:553-559`)。
- `oops-ml-generate` には他に `.bak` が 19 個と `oops-ml.nb` が 1 個ある (読み込みの対象は `oops*.txt` だけ)。アーカイブの直下には `htdocs` と `init.lisp` もある (中身は未確認)。

### 2.2 ID と URI

| 対象 | 形 | 作る場所 | 安定性 |
|---|---|---|---|
| topic item (seed) | `svtopic:oops:<ns>:<id>` | oopsseed 407, 588, 696-698 | 安定 (原データの ID) |
| 確認済みの新 topic | `svtopic:extracted:<n>` | oopsseed 858-878 | 連番。`StartId` の与え方に依存 |
| Knowledge Home で作った topic | `svtopic:kh:<ULID>` | knowledgehome 611 | 安定 (ULID) |
| 一般メールの自動語彙 | `svtopic:auto:<owner>:<hash>` | mailstructure 327 | 正規化ラベルの hash |
| メール | `sv://mail/<counter>` | oopsseed 959, 1047 / knowledgehome 213 | 安定 (X-Ml-Counter の整数) |
| 段落 | `svmailpara:<counter>:<paraIndex>` | oopsseed 1079 | **分割規則が変わるとずれる**。レコードとしては保存されない |
| スレッド | `svmailsession:<first>-<last>` | oopsseed 1046 | **読み込む範囲と session 化の設定で変わる** |
| スレッド (primer 用) | `sv://mailsession/<first>-<last>` | oopsseed 1361 | 同上 |
| 引用の辺 | `svquote:<counter>:sq<qid>` / `:m<N>` / `:url<hash>` | oopsseed 966, 977, 982 | 安定 |
| topic item graph | `svtopicgraph:<最小 counter>` | oopsseed 1119 | 入力のメール集合に依存 |
| 検索 chunk | `oops-<counter>[-p<n>]`、ObjectId `svobj:oops:<counter>` | oopsseed 887, 909-911 | 段落版は分割に依存 |
| 辞書 | `svdict:oops-topic:item-name` | oopsseed 397 | 固定 |
| KH の追記段落 | `svkhpara:<ULID>` | knowledgehome 650 | 安定 |
| 検索 View の辺 | `svedge:<From>-><To>` | searchview 130 | 文字列の連結 |

注意: 一般メールも同じ scheme `sv://mail/<RecordId>` を使う (`SourceVault_mailstructure.wl:210, 426`)。OOPS は整数、一般メールは RecordId で、**出どころを示す名前空間が URI に無い**。Knowledge Home は `sv://mail/` の後ろが数字なら OOPS の counter と解釈する (`SourceVault_knowledgehome.wl:214`)。

### 2.3 レコードのスキーマ

**topic 辞書の entry** (`SourceVault_oopsseed.wl:385-423`)
```
<|"TopicItemRef" -> "svtopic:oops:<ns>:<id>", "Namespace", "LocalId",
  "OwnerRef" -> "sventity:owner:…" | Missing["UnknownOwner"], "OwnerConfidence",
  "NamespaceKind" -> "Shared" | "Person" | "Unknown",
  "CanonicalLabel", "SurfaceForms", "LanguageHints",
  "PrivacyLevel" -> Missing["FromSupportingMail"], "SourceRefs"|>
辞書: <|"ObjectClass" -> "SourceVaultSeedEntityDictionary", "DictionaryId", "Entries", "EntryCount"|>
```
- `SurfaceForms` は「日本語 English」「日本語(English)」の併記を別名に分ける (`iSVBilingualForms`、333-342)。
- 名前空間は決め打ちしない。既定の `OwnerMap` は所有者の名前空間 `ki` だけを所有者に結び、`SharedNamespaces` は `{"e"}`。

**メール** (`SourceVault_oopsseed.wl:560-568`)
```
<|"Counter" (整数), "MlName", "Subject", "From", "To", "Cc", "Date" (ヘッダの文字列のまま), "Body"|>
読み込み後に "PrivacyLevel" が焼き込まれる (1180-1202)
```
- `Date` を DateObject に直す処理は oopsseed に無い (`DateObject|AbsoluteTime|DateList` 0 件)。時間順は counter の順で代用している。

**段落** (`SourceVaultParseMailParagraphs`、608-615)
```
<|"Index", "Kind" -> "Prose" | "Quote" | "Signature" | "Footer", "RawText" (マーカー付き), "Text" (マーカー除去済み)|>
```

**段落への topic の付与** (`SourceVaultAssignParagraphTopics`、617-680)
```
<|"ParagraphIndex", "Kind", "Assignments" -> {<|"TopicItemRef", "MatchedSurfaceForms",
   "AssignmentKind", "Confidence", ("TopicRole", "ViaSeed", "RelationWeight", "AltRefs",
   "ProposedLabel", "ExtractionKind", "Status")|> …}|>
```
| AssignmentKind | 根拠 | Confidence |
|---|---|---|
| `ExplicitOOPS` | 本文の `◎○・<label>[ns id]`・`{label[ns id]}` (人手) | 1.0 |
| `SeedMatched` | 辞書の表記が本文にある | `Min[1.0, 0.4 + 0.12 × 最長の表記の長さ]` |
| `RelationExpanded` | 上の 2 つから relation を 1 つ辿った先 | `Min[0.45, 0.2 + 0.03 × Weight]` |
| `AutoExtracted` | 辞書に無い語の候補 (未確認) | 0.2、`TopicItemRef -> Missing["Unconfirmed"]` |

**relation** (`SourceVaultBuildOOPSRelationGraph`、703-709): `<|ref -> {<|"To", "Weight", "Direction" -> "Down" | "Up"|> …}|>`

**引用の辺** (`SourceVaultBuildMailQuoteEdges`、956-987)
```
<|"ObjectClass" -> "SourceVaultMailQuoteEdge", "QuoteEdgeId", "SeedQuoteId",
  "FromMailRef" (引用する側), "ToMailRef" (引用される側),
  "QuoteKind" -> "SeedStandardQuote" (1.0) | "ExplicitMarker" (0.9) | "ExternalURL" (0.9),
  "Confidence", "SourceMarker"|>
```
- 仕様 (`…spec_v1.md:778-792`) にある `FromParagraphRef` / `ToParagraphRef` / `QuotedTextHash` は実装に無い。**引用はメール単位**で、どの段落がどの段落を引いたかは持たない。

**スレッド (session)** (`SourceVaultBuildMailSessions`、1000-1051)
```
<|"ObjectClass" -> "SourceVaultMailSession", "MailSessionId", "MailCounters", "MailRefs", "MailCount",
  "SessionKind" -> "Singleton" | "QuoteCluster" | "ReplyThread", "Subject",
  "StartMailCounter", "EndMailCounter"|>
```
- 仕様 (`…spec_v1.md:826-839`) の `ParagraphRefs` / `TopicItemRefs` / `StartDate` / `Status` / `SummaryRef` は無い。

**topic item graph** (`SourceVaultBuildTopicItemGraph`、1059-1124)
```
<|"ObjectClass" -> "SourceVaultTopicItemGraph", "GraphId",
  "Nodes" -> {<|"TopicItemRef", "Label", "SupportParagraphs" -> {"svmailpara:…"}|> …},
  "Edges" -> {<|"From", "To", "EdgeKind", "Weight", "EvidenceRefs"|> …},
  "MailSessionRefs", "NodeCount", "EdgeCount", "EdgeKindTally"|>
```

**検索 chunk** (`SourceVaultBuildMailChunks` 885-911、`SourceVaultBuildSessionChunks` 1255-1285)
```
<|"ChunkId", "SourceVaultObjectId", "SearchFields" -> <|"title", "body", "author", "topics"|>,
  "Text", "NormalizedText", "PrivacyLevel", "State", "Tags", "TopicRefs", "RelatedRefs", "SourceRef"|>
```
- 段落粒度 (`"Granularity" -> "Paragraph"`、既定) とメール粒度がある。session 版は session の全メールを連結し `MaxBodyChars` 4000 で切る。PL は session 内の最大、Tags は和集合。

**primer item** (`SourceVaultBuildSessionPrimerItems`、1338-1367): `ObjectURI "sv://mailsession/…"`、`Title` = Subject、`Summary` = 決定的な digest、`Signals -> <|"EffectiveImportance" -> Min[0.9, 0.3 + 0.06 × MailCount]|>`。

### 2.4 メモリ上の状態

`SourceVault`$svOOPSState` (`SourceVault_oopsseed.wl:1374`)。キー: `Loaded, TableDir, MailDir, Files, Dict, SurfaceIndex, RefLabel, RelationGraph, QuoteTable, Mails, QuoteEdges, Sessions, SessionIndex` と、初めて使うときに作る `TopicMailIndex` (`"ns:id" -> {counter…}`、1543-1553)。

Knowledge Home は別に `$svKHState` を持つ (`SourceVault_knowledgehome.wl:148, 219-288`): `MailByCounter, Counters, MailTopics, TopicTimeline (topic -> counter の昇順), TopicLabel, QuoteOut, QuoteIn, ExtensionEntries, Extension, TopicKHTimeline, MailToItem, TopicAssignMode ("Gold" | "Explicit" | "Auto")` など。

### 2.5 永続するもの / しないもの

| もの | 永続 | 場所 |
|---|---|---|
| 原データ (表・メール) | する | `<dropbox>/udb/oops-ml-archive/…` (読むだけ) |
| topic 辞書・relation・引用の辺・session・topic item graph | **しない** | 読み込むたびに `$svOOPSState` へ作り直す |
| session の BM25 索引 | する (副作用) | `<PrivateVault>/snapshots/SourceVaultProjectionIndex/…json`、alias `oops-corpus-bm25-<uuid8>` (8 節の罠 1) |
| 確認済みの新 topic | する (明示的に呼んだとき) | `SourceVaultSaveExtractedTopics` の WXF (914-923) |
| KH の追記 (topic の mint・段落の追記) | する | `<PrivateVault>/knowledgehome/kh-events.jsonl` (knowledgehome 577-583)。いまフォルダはあるが中は 0 個 |
| 閲覧・リンクを辿った記録 | する | `SourceVaultAppendEvent` の event log (searchview 186、crosslink 383-395) |

### 2.6 件数の目安

- topic 辞書: 4099 entry、うち所有者の名前空間 3332・共有 298・ほか 8 種の名前空間で 469。併記 (二言語) 238、表記の総数 5394 (`docs/examples/oops_example.md`)。
- relation を持つ topic: 約 2875 (`api_oopsseed.md:107`)。
- メール: 全 161 ファイルで 6524 通 (`SourceVault_oopsseed.wl:1012-1019` の注、`api_oopsseed.md:171`)。
- session: 1 ファイル 30 通で 14 (`docs/examples/mail_structuring_example.md:81`)。全体の session 数は文書に数字が無く未確認 (`SourceVault_mcp.wl:4609` のコメントは「数千 session」)。
- 同じ表記が複数の topic に当たる曖昧さは実データで 2.2% (`api_oopsseed.md:92`)。

---

## 3. 公開 API

### 3.1 取り込みと分解 (`SourceVault_oopsseed.wl`、usage は 38-239)

| 関数 | 行 | 一言 |
|---|---|---|
| `SourceVaultReadSExprString[s]` | 300 | Common Lisp の S 式を読む |
| `SourceVaultImportOOPSItemNames[path]` | 349-379 | topic 名の表を読む |
| `SourceVaultBuildSeedEntityDictionary[items]` | 385-423 | 所有者付きの topic 辞書を作る |
| `SourceVaultImportOOPSItemRelations` / `SourceVaultBuildOOPSRelationGraph[tableDir]` | 686-709 | 重み付き有向 relation を読む |
| `SourceVaultImportOOPSQuoteTable[path]` | 931-945 | 引用表を読む |
| `SourceVaultImportOOPSMailToItem` / `SourceVaultImportOOPSMailInfo` | 453-482 | gold と list 情報を読む |
| `SourceVaultParseOOPSMailFile[path]` | 550-571 | mbox を 1 通ずつに切る |
| `SourceVaultParseMailParagraphs[body]` | 608-615 | 段落に切る (Prose / Quote / Signature / Footer) |
| `SourceVaultExtractExplicitTopics[text]` | 582-591 | `◎○・[ns id]` の人手の topic を抜く |
| `SourceVaultStripOOPSMarkers[text]` | 573-578 | マーカーを外した素の本文 |
| `SourceVaultAssignParagraphTopics[paras, surfaceIndex]` | 617-680 | 段落に topic を付ける (4 種の根拠) |
| `SourceVaultExpandTopicsByRelation` | 711-720 | relation を 1 つ辿る |
| `SourceVaultExpandSearchGraph[seeds, "RelationGraph" -> …]` | 805-850 | relation を複数段辿る (BFS、辺と trace を返す) |
| `SourceVaultExtractCandidateTopics` / `SourceVaultConfirmCandidateTopics` | 737-767 / 858-878 | 辞書に無い語の候補と、確認後の topic 化 |
| `SourceVaultTopicEnrichment[text, surfaceIndex]` | 775-796 | 検索の `topics` 欄に入れる文字列を作る |
| `SourceVaultBuildMailQuoteEdges[mails]` | 956-987 | 引用の辺 (引用する側 → される側) |
| `SourceVaultBuildMailSessions[mails, quoteEdges]` | 1000-1051 | スレッドにまとめる |
| **`SourceVaultBuildTopicItemGraph[mails]`** | 1059-1124 | topic をノードにしたグラフ (3 種の辺) |
| `SourceVaultBuildMailChunks` / `SourceVaultBuildSessionChunks` | 885-911 / 1255-1285 | 検索用の chunk |
| `SourceVaultBuildSessionDigest` / `SourceVaultBuildSessionPrimerItems` | 1311-1367 | LLM を使わない要約と primer item |
| `SourceVaultMailRecipientPrivacy[mail]` / `SourceVaultOOPSMailPrivacyLevel[mail]` | 1234-1253 / 1163-1167 | 宛先・list から PL を出す |

### 3.2 使う側の入口 (core)

| 関数 | 行 | 戻り値 |
|---|---|---|
| `SourceVaultOOPSEnsureLoaded["MailFiles" -> All | {…}]` | 1376-1409 | `SourceVaultOOPSStatus[]`。冪等。全件は数分 (`api_oopsseed.md:14-15`) |
| `SourceVaultOOPSStatus[]` | 1411-1417 | `<|Loaded, MailCount, SessionCount, TopicCount, Files, SessionIndexBuilt|>` |
| `SourceVaultOOPSSessions["Limit" -> 30]` | 1419-1424 | Dataset |
| `SourceVaultOOPSSearchThreads[query, "Limit" -> 10, "CloudSafe" -> False]` | 1459-1469 | Dataset `<|Session, Subject, Kind, Mails, Score, Snippet|>` |
| `SourceVaultOOPSThread[sessionId, "CloudSafe" -> False]` | 1471-1494 | `<|Session, Subject, SessionKind, MailCounters, Digest, TopicLabels, AllTopics, Released, QuoteEdges|>` |

### 3.3 View (ノートブックの表示)

| 関数 | 行 | 一言 |
|---|---|---|
| `SourceVaultOOPSSearchThreadsView[query]` | 1832-1851 | 検索結果 → スレッドへのボタン |
| `SourceVaultOOPSThreadList[]` | 1853-1865 | スレッドの一覧 |
| `SourceVaultOOPSThreadView[sessionId]` | 1718-1747 | 1 スレッド (メール一覧は 40 通まで) |
| `SourceVaultOOPSMailView[counter]` | 1749-1787 | 1 通の全文。`[ns id](prev/next)`・`Quote (from N)`・URL がリンクになる |
| `SourceVaultOOPSTopicThreadList["ns id"]` | 1790-1829 | その topic を含むメールのスレッド一覧 |
| `SourceVaultOOPSTopicGraphPlot[graph]` / `SourceVaultOOPSThreadGraph[sessionId]` | 1500-1532 | `Graph` で描く (支持の多い 15 ノードまで、辺の種類で色分け) |

### 3.4 MCP (`SourceVault_mcp.wl`)

- ツール定義 4456-4472: `sourcevault_oops_status`、`sourcevault_oops_search_threads` (query, limit)、`sourcevault_oops_thread` (session)。
- ハンドラ 5085-5122: 検索もスレッドも **`"CloudSafe" -> True` 固定**。スレッドは `Session, Subject, SessionKind, MailCounters, Digest, TopicLabels, MailCount` だけを返す (`AllTopics` と `QuoteEdges` は出さない)。
- 範囲 4608-4619: `$svOOPSMCPScope = {"oops 200506.txt"}`。service カーネルでは**最新 1 ファイルだけ**を読む。
- 読み取りの下限 4684-4687: `$SourceVaultMCPToolReadFloorPL` で oops の 2 ツールは 0.5 (一般メールは 0.7)。
- claudecode 側のツール名の表: `claudecode.wl:6933, 14080-14082, 14107, 14628`。

### 3.5 上に載った層

| 層 | ファイル | 主な関数 |
|---|---|---|
| DB をまたぐ関連候補 | `SourceVault_crosslink.wl` | `SourceVaultCrossLinks[anchor]` (416-469)、`SourceVaultCrossLinksView` (519-569)、`SourceVaultRegisterCrossLinkProvider` (110-111)、`SourceVaultCrossLinkRecordInteraction` (383-395)、`SourceVaultCrossLinkAssertTopics` (397-412) |
| topic 空間での位置と提案 | `SourceVault_knowledgehome.wl` | `SourceVaultKnowledgeHomeEnsureLoaded` (290-316)、`…TopicField` (339-361)、`…Mail` (405-434)、`…FollowLink` (447-458)、`…MintItem` (605-631)、`…Append` (643-669)、`…Search` (759-777)、**`…TopicPosition` (821-882)**、`…NeighborhoodSearch` (888-925)、`…SuggestNextNodes` (936-995) |
| 検索の作業面と記録 | `SourceVault_searchview.wl` | `SourceVaultBuildSearchView` (103-141)、`SourceVaultFollowSearchViewLink` (206-228)、`SourceVaultRecordTopicItemInteraction` (178-187)、`SourceVaultAppendGraphAnnotation` (190-203)、`SourceVaultBuildInteractionMetaGraph` (231-) |
| 返信案の検索 | `SourceVault_mailsuggest.wl` | mbox 名 `"oops"` で OOPS を対象にする (9, 132-162, 234-237) |

`SourceVault_talkqa.wl` (1549 行) は発表中の質問に答える作り置きの層で、oops の語は 0 件。`SourceVault_searchindex.wl`・`SourceVault_kb.wl`・`SourceVault_mining.wl`・`SourceVault_mailgraph.wl` も 0 件 (oops を名指しでは参照しない。`mailgraph` は Microsoft Graph API のメール取得で、グラフ構造ではない)。

---

## 4. いまあるグラフ・リンク・類似度・索引の仕組み

### 4.1 決定的なリンク (人手か、原データに書いてあるもの)

| リンク | 出どころ | 実装 |
|---|---|---|
| 段落 → topic (明示) | 本文の `◎○・<label>[ns id]`、`{label[ns id]}` | `SourceVaultExtractExplicitTopics` (582-591)。`TopicRole` = Primary / Secondary / Mentioned |
| メール → topic (gold) | `mail-to-item.index` (title / body の役割つき) | `SourceVaultImportOOPSMailToItem` (453-466)。KH は `TopicAssignMode "Gold"` で使う |
| メール → メール (引用) | `quote-table.index` の standard-quote | `QuoteKind "SeedStandardQuote"`、Confidence 1.0 (956-987) |
| メール → メール (本文の印) | `-*- Quote (from N) -*-` | `QuoteKind "ExplicitMarker"`、0.9 |
| メール → URL | `-*- Quote (from <URL>) -*-` | `QuoteKind "ExternalURL"`、0.9 |
| topic → topic | `item-relation.index` / `-up.index` (重み = 回数) | `SourceVaultBuildOOPSRelationGraph` (703-709) |
| 一般メール → OOPS の topic | 一般メールの本文にある `[ns id]` | `SourceVault_mailbrowse.wl:710-732` (`SourceVaultOOPSTopicThreadList` を開く) |
| KH の追記 → topic・メール | 追記の本文の明示マーカーと引用マーカー | `SourceVaultKnowledgeHomeAppend` (643-669)。`TopicRefs`・`QuoteRefs` |

引用は KH が両方向の索引 `QuoteOut` / `QuoteIn` にしている (`SourceVault_knowledgehome.wl:219-288`)。**引用・被引用を双方向で持つ実装は既にここにある**。

### 4.2 類似によるリンク (計算で出す候補)

| リンク | 測り方 | 実装 |
|---|---|---|
| 段落 → topic (SeedMatched) | 辞書の表記が本文にあるか。Latin は単語境界、CJK は部分文字列 | `iSVSurfaceFormPresentQ` (`SourceVault_lexical.wl:164-168`) |
| 段落 → topic (RelationExpanded) | 付いた topic から relation を 1 つ | oopsseed 617-680、711-720 |
| 問い → スレッド | BM25 (4.5 節) | `SourceVaultOOPSSearchThreads` |
| 何か → ほかの DB のもの | provider ごとの検索を RRF で混ぜる | `SourceVaultCrossLinks` (4.6 節) |
| メール / 追記 / 文 → 近いメール | topic の重みの重なり | `SourceVaultKnowledgeHomeNeighborhoodSearch` (888-925) |
| スレッドのまとまり | 引用の辺 + 件名の一致の連結成分 | `SourceVaultBuildMailSessions` (4.4 節) |

決定的なものと類似のものは `AssignmentKind`・`QuoteKind`・`Confidence` で区別されており、混ざらない。ただし **`SourceVaultBuildTopicItemGraph` は段落の topic を SeedMatched で作る** (`api_oopsseed.md:175`) ので、グラフの CoParagraph の辺は類似由来である (明示 topic だけでグラフを作る切り替えがあるかは未確認)。

### 4.3 「大きなグラフ」= topic item graph (`SourceVault_oopsseed.wl:1059-1124`)

- **ノード** = topic item。`SupportParagraphs` にその topic が付いた段落の ID を持つ。
- **辺** (3 種):
  - `CoParagraph`: 同じ段落に出た topic の組。`Weight` = 段落の数、`EvidenceRefs` = 段落の ID。
  - `QuoteTransition`: 引用の辺の両端のメールの topic の組。全組み合わせの爆発を避けるため、各メールの支持の多い topic 上位 4 個だけ (`"MaxTopicsPerMailForQuote" -> 4`)。`EvidenceRefs` = 引用の辺の ID。
  - `SeedRelation`: グラフに入ったノードの間に seed の relation があるもの。`EvidenceRefs` は無い。
- 仕様にある `ReplyContinuation`・`NegotiationUpdate`・`Contradiction`・`Resolution` (`…spec_v1.md:815-816`) は実装に無い。
- 呼ばれるのは `SourceVaultOOPSThreadGraph` (1 スレッド分、1522-1532) から。**全コーパスで 1 つのグラフを作って保存する経路は無い**。
- 同じ形の辺レコードをスライドの KG が使い、`SourceVaultKGToTopicItemGraph` で `SourceVaultOOPSTopicGraphPlot` に渡せる (`SourceVault_knowledgegraph.wl:22-27, 110`)。

これとは別に、検索用の局所展開 `SourceVaultExpandSearchGraph` (805-850) がある。seed の relation だけを複数段辿り、`<|Seeds, Expanded {Ref, Label, Hop, Weight, ViaSeed}, Edges {From, To, Weight, Kind "TopicRelation", Direction}, NodeCount, EdgeCount, Capped, Trace|>` を返す。`EdgeKinds` は `TopicRelation` だけで、SharedTag / SharedAuthor / Interaction は「将来」(`api_oopsseed.md:116`)。

### 4.4 スレッドにまとめる処理 (`SourceVault_oopsseed.wl:1000-1051`)

- OOPS には In-Reply-To / References が無いので、引用の辺と、`Re:` / `Fwd:` を外した件名の一致で無向グラフを作り、連結成分を session にする。
- 素朴に連結すると全 6524 通のうち **3757 通が 1 つの塊になる** (引用の辺だけでも最大 2824 通)。そのため `"SameSubjectQuoteOnly" -> True` (引用の辺は同じ件名のものだけ併合) と `"MaxCounterGap" -> 200` (counter が 200 以上離れた辺は繋がない) を既定にしている (1012-1019 の注)。
- 併合に使わなかった引用の辺は捨てずに `QuoteEdges` に残る。

### 4.5 検索 (`SourceVault_lexical.wl`、`SourceVault_searchindex.wl`)

- **正規化** `ja-nfkc-v1`: NFKC + 小文字化 + 桁区切りの除去 + zero-width の除去 (`SourceVault_lexical.wl:73-81`)。
- **語の切り出し** `ja-ngram-v1`: 英数の token、CJK の 1 文字、全文字の 2 文字組の 3 本の流れ (96-106)。**形態素解析は使わない**。
- **スコア** BM25: k1 = 1.2、b = 0.75。流れごとの重みは exact 3.0 / entity 0.8 / token 1.0 / unigram 0.35 / bigram 0.65。問い全体の部分一致に加点 (上限 3.0、相関する表記の上限 3.5) (`$svBM25Defaults` 60-64、`SourceVaultLexicalRank` 256-283)。内訳は `SourceVaultExplainSearchScore` (285-291)。
- **entity の流れ**: 辞書の表記のどれかが本文にあれば `entity:<ref>` という語として数える。1 topic あたり表記 30 個まで (`$svMaxSurfaceFormsPerTopic`、135)。問いと文書が別の表記でも同じ topic なら当たる。
- **topic の注入**: chunk の `SearchFields["topics"]` に、付いた topic と relation で 1 つ先の topic のラベルを入れる (`SourceVaultTopicEnrichment`、775-796)。本文に無い語でも関連 topic 経由で当たる (`docs/examples/oops_example.md` に実例)。
- **OOPS の索引**: session の chunk を `KeywordBM25V1` で `SourceVaultBuildProjectionIndex` に渡す (`SourceVault_oopsseed.wl:1448-1457`)。埋め込み (DenseV1)・RRF の hybrid (`SourceVault_searchindex.wl:1360-, 1494`) は基盤にあるが、**OOPS の経路では使っていない**。
- **ゲート**: 索引を作るときに `SourceVaultEvaluateReleasePolicy` で Permit の chunk だけを入れ (`SourceVault_searchindex.wl:1136-1137`)、検索のたびにもう一度ゲートと取り消しを見る (`iGateBuildResults`、1309-1333)。
- 検索の単位は **スレッド**。段落粒度の chunk を作る関数 (`SourceVaultBuildMailChunks`) はあるが、`EnsureLoaded` → `SearchThreads` の経路では使われない。

### 4.6 crosslink (`SourceVault_crosslink.wl`)

- 起点 (anchor) を `<|AnchorURI, Title, Topics, QueryText, Tokens, Author, ExcludeKeys|>` に直し (157-254。OOPS のメールは 211-232、スレッドは 234-242)、登録された provider を全部引いて、`1/(60 + rank) + 0.001 × Min[score, 20]` で混ぜ、自分自身を除き、`SourceVaultMiningRerank` で最大 0.2 の加点をする (416-469)。
- provider の種類の名前: oops-thread, oops-mail, mail-thread, mail, topic, eagle, source, pdfindex, arxiv, web, notebookcell (103-108)。登録は 342-350。
- OOPS の provider (271-287) は、**読み込まれていなければ空を返す** (自動で全件を読みにいかない)。`CloudSafe` は付けない。
- 押した記録 (`SourceVaultCrossLinkRecordInteraction`、383-395) と、所有者が「この topic で合っている」と認める操作 (`SourceVaultCrossLinkAssertTopics`、397-412) がある。
- **リンクは呼ぶたびに検索して出す候補で、辺として保存はしない**。

### 4.7 Knowledge Home (`SourceVault_knowledgehome.wl`)

- `SourceVaultKnowledgeHomeTopicPosition[entry]` (821-882): メール (counter か `sv://mail/N`)・KH の追記段落・**任意の文字列**を受け取り、topic 空間での位置を返す。
```
<|"ObjectClass" -> "SourceVaultKnowledgeHomeTopicPosition", "ObjectURI", "Released",
  "TopicWeights" (L2 正規化), "TopicEvidence" -> {<|"TopicRef", "Weight",
     "Method" -> "OwnerConfirmed" | "SeedMatched" | "RelationExpanded",
     "SourceSegmentRef", "Confidence", "PrivacyLevel"|> …},
  "AnchorTopicRefs", "UnknownMass", "Space" -> "OOPSSeed" | "KHExtension" | "Mixed",
  "MaxInputPrivacyLevel", "VocabularyVersion", "PipelineVersion" -> "kh-pos-v1",
  "InputDigest", "DerivedAtUTC"|>
```
  `UnknownMass` は「既知の語彙で説明できなかった割合」。これが所有者の依頼の「現在地」にいちばん近い既存の部品。
- `SourceVaultKnowledgeHomeNeighborhoodSearch` (888-925): 位置の topic の重みが重なるメールを探す。全 counter を総当たり。
- `SourceVaultKnowledgeHomeSuggestNextNodes` (936-995): 3 つの輪で次に見るものを出す。輪 1 = 類似 (新しいものに 0.2 加点)、輪 2 = 引用・被引用、輪 3 = relation を 1 つ辿った topic。決定的なリンク (輪 2) と類似 (輪 1) を分けて見せる形になっている。
- 追記: `SourceVaultKnowledgeHomeMintItem` (605-631) で新しい topic を作り、`SourceVaultKnowledgeHomeAppend` (643-669) で段落を足す。イベントログ (`kh-events.jsonl`) を再生して状態を作る (701-722)。取り消し (`UndoLast` 683-698) と差し替え (`Supersede` 677-681) がある。

### 4.8 閲覧の記録 (`SourceVault_searchview.wl`)

- `SourceVaultRecordTopicItemInteraction` (178-187): `Viewed / FollowedLink / ExpandedNode / Cited / Copied / Annotated / Rejected` を event log に書く。
- `SourceVaultAppendGraphAnnotation` (190-203): ノードへの追記を別の object として残す (`TargetNodeRef`・`BranchRef`・`Body`)。
- `SourceVaultBuildInteractionMetaGraph` (231-): 記録から「見た・辿った・引いた・追記した」の辺を持つグラフを作る。行為者の重みは Owner > Tool > LLM。
- 同じファイルに検索の作業 1 回分を残す episode の仕組みもある (usage 40-59)。記録は PL 1.0・`{PrivateBehaviorLog, NoCloudLLM}`。

### 4.9 一般メールの仕組みとの共有関係

| 部品 | OOPS | 一般メール (`SourceVault_mailstructure.wl`) | 共有 |
|---|---|---|---|
| 段落の分割 | `SourceVaultParseMailParagraphs` | 同じ関数を呼ぶ (282, 546, 812, 957) | 共有 |
| マーカーの除去・候補語の抽出 | oopsseed | 同じ関数を呼ぶ (284, 287) | 共有 |
| 段落への topic の付与 | `SourceVaultAssignParagraphTopics` | 同じ関数を呼ぶ (813) | 共有 |
| topic の注入 | `SourceVaultTopicEnrichment` | 同じ関数を呼ぶ (920, 969) | 共有 |
| 宛先からの PL | `SourceVaultMailRecipientPrivacy` | 同じ関数を呼ぶ (397) | 共有 |
| 語彙 | seed 辞書 (`svtopic:oops:…`) | TopicVocabulary (`svtopic:auto:<owner>:<hash>`、327)。seed は任意 | 別 |
| メール間の辺 | 引用表 + 本文の印 (メール単位) | ヘッダと引用の指紋による、型つきの有向の多重辺。`RelationRole` (ThreadContinuation / EvidenceCitation / AnnualEventReuse / TemplateReuse) と `RoleConfidence` (665-672) | 別 |
| スレッド化 | 連結成分 (件名 + 引用) | `SourceVaultMineMailSessions` (777-) | 別 |
| topic のグラフ | `SourceVaultBuildTopicItemGraph` (段落の共起、Weight = 段落数) | `SourceVaultBuildMailTopicGraph` (821-850)。辺のキーは `Kind`、共起は**メール単位**で重み 0.1、`PrivacyMax` を辺に持つ | 別 (形も少し違う) |
| メールの ID | 整数の counter | RecordId (`LegacyCounterAlias` で整数の互換キー、403) | 別 |
| 状態 | `$svOOPSState` (保存しない) | `$svMailBrowseState[mbox]` (封印した WXF でディスクに置く、`SourceVault_mailbrowse.wl` の usage) | 別 |
| 検索の context | `oops-corpus` / `oops-corpus-cloud` | `mailstruct-local` / `mailstruct-cloud` | 別 (仕組みは同じ) |

まとめ: **下の部品 (段落・topic の付与・検索) は共有、上の構造 (メール間の辺・スレッド・topic のグラフ・保存) は別実装**。一般メールの側のほうが新しく、辺に役割と PL を持つ。

---

## 5. PrivacyLevel・AccessLevel・暗号化

### 5.1 PL は 1 か所で決まっていない

| 場所 | 値 | 行 |
|---|---|---|
| oopsseed の焼き込み (読み込み時に全メールへ) | ura 分裂 (counter 2675、1994-11-04) より前は全部 0.7。後は ura 0.7 / omote 0.0 / main 0.0、ただし ura のメールを引用する main は 0.7。部分的に読んで引用先が手元に無いときは 0.7 に倒す | `SourceVault_oopsseed.wl:1178, 1180-1202` |
| 文脈なしの 1 通 | ura 0.7 / omote 0.0 / ほか 0.7 | 1163-1167 |
| 宛先から | 私的リスト宛 0.7 / main 宛 0.7 / 個人だけ 0.5 / ほか 0.0 | 1234-1253 |
| Knowledge Home | 焼き込みを使わず、宛先 + list 名で出す (ura は 0.6) | `SourceVault_knowledgehome.wl:154-162` |
| privacy のソース宣言 | `"oops"` の Level 0.85 | `SourceVault_privacy.wl:1027-1032` |
| MCP の読み取り下限 | 0.5 | `SourceVault_mcp.wl:4684-4687` |
| 段落 / メール chunk の既定 | 0.5 | `SourceVault_oopsseed.wl:885-887` |
| 仕様 §6.5.3 の既定 | oops 0.6 / ura 0.6 / omote 0.4 | `…spec_v1.md:688-706` |
| topic 辞書の entry | `Missing["FromSupportingMail"]` (支持するメールから導く想定) | oopsseed 385-423 |
| 確認済みの新 topic | 0.3 | 858-878 |
| KH で作った topic | 0.6 | knowledgehome 605-631 |

同じメールが経路によって 0.0・0.6・0.7・0.85 と違って見える。the KG に載せるときは、どれを正とするかを先に決める必要がある。

### 5.2 タグと release context

- PL > 0.5 のメールは Tags に `OOPS, MailingList, NoCloudLLM, NoPublicExport` (ura はさらに `PrivateML`) が付く (`iSVOOPSMailPrivacyInfo`、1208-1219)。
- `oops-corpus` (MaxPrivacyLevel 1.0、ローカル用) と `oops-corpus-cloud` (DenyTags `{NoCloudLLM, NoPublicExport, PrivateML}`) の 2 つの context (1430-1435)。
- `SourceVaultOOPSThread` は検索のゲートを通らないので、`iSVOOPSSessionPrivateQ` で個別に見る (1439-1445)。`CloudSafe -> True` のとき私的なスレッドは `Released -> False` と理由だけを返す。
- session の PL は中のメールの最大。**1 通でも私的ならスレッド全体が私的**。
- 仕様 §6.5.3 の個人情報・第三者の内容の検出 (`ThirdPartyContent`、`…spec_v1.md:711-713`) は oopsseed に無い (0 件)。

### 5.3 表示

- `SourceVaultOOPSMailView` は PL > 0.5 の本文を NBAccess の機密セルで開く (`iSVOOPSMailDocCell`、1684-1699)。一覧 (件名・通数) は機密にしない。

### 5.4 契約の登録

- `SourceVault_privacy.wl:1027-1032`: ソース `"oops"` の読み手は `SourceVaultOOPSSearchThreads` と `SourceVaultOOPSThread` (2026-09-01 に実名へ直した。旧名のままだと監査が見落とす)。
- 1160-1191 に OOPS と CrossLink の Result / View の契約、1301-1312 に内部関数の登録。

### 5.5 暗号化と AccessLevel

- 原データ (`udb/oops-ml-archive`) は平文のファイル。保存時の暗号化の対象ではない。
- 検索索引の snapshot のクラス `SourceVaultProjectionIndex` は、保存時の暗号化の分類表 `$SourceVaultClassPrivacyRegistry` に**載っていない** (`SourceVault_atrest.wl:167-189` に名前が無い、4 ファイルでの grep 0 件)。載っていない分類は `Registered -> False` で、`SourceVaultAtRestShouldEncryptQ` は False を返す (310-315) ので、`SourceVaultSaveImmutableSnapshot` は平文の JSON を書く (`SourceVault_core.wl:707-727`)。
- 実際の保管先 `<dropbox>/udb/sourcevault/snapshots/SourceVaultProjectionIndex` は JSON 201 個・計 2.3 GB で、`.sve` (暗号化済み) は 0 個 (個数と大きさだけを確認)。
- AccessLevel 別の索引は OOPS には無い。あるのは上の 2 つの release context と、MCP の読み取り下限だけ。ノートブックのセルのアクセスレベル別の索引 (文書 16) とは繋がっていない。
- KH の認知系の記録は別の保管庫 (`<LocalState>/sensitive/cognition/`、同期しない、shard ごとの鍵) に置く決まり (`design/sourcevault_cane_phase0_decisions_v1.md:8-26`)。

---

## 6. the KG に再利用できる部品

### 6.1 そのまま使えるもの

1. **topic 語彙と安定した ID**: `svtopic:oops:<ns>:<id>` の 4099 個と表記 5394 個。`SourceVaultBuildSeedEntityDictionary` と `iSVBuildSurfaceIndex` (`SourceVault_lexical.wl:142-153`)。スライドの KG・ノートブック・論文の文に同じ auto-tag をかければ、**共通の topic を介した KG 間の橋**になる。
2. **段落に topic を付ける関数** `SourceVaultAssignParagraphTopics`: 入力は文字列の段落なので、メール以外 (スライドの原稿、ノートブックのセル、論文の段落) にもそのまま使える。根拠の種類と Confidence が付くので、決定的なリンクと類似を分けて持てる。
3. **辺レコードの形** `{From, To, EdgeKind, Weight, EvidenceRefs}`: oopsseed・knowledgegraph で共通。the KG の 2 項の辺の正準形の候補。
4. **引用の辺と両方向の索引**: `SourceVaultMailQuoteEdge` と KH の `QuoteOut` / `QuoteIn`。「引用・被引用の双方向の辺」の雛形。
5. **relation の展開** `SourceVaultExpandSearchGraph`: BFS、段数・ノード数・1 ノードあたりの近傍数の上限、辺と trace の返却。入力の `RelationGraph` は `<|ref -> {<|To, Weight, Direction|>}|>` という一般の形なので、the KG の隣接リストを渡せば動く。
6. **検索の基盤**: 日本語の正規化と n-gram の BM25、entity の流れ、topic の注入、release context と 2 段のゲート、取り消し。
7. **crosslink の枠組み**: anchor → provider → RRF → 加点 → 押した記録。the KG の補助 View の「関連するもの」欄は、provider を足す形で作れる。種類の名前に `notebookcell`・`eagle`・`arxiv`・`pdfindex` が既にある。
8. **現在地の雛形** `SourceVaultKnowledgeHomeTopicPosition`: 任意の文字列を topic の重みのベクトルと `UnknownMass` に直す。開いているノートブックの文を渡せば、そのまま「いま topic 空間のどこにいるか」になる。
9. **次に見るものの 3 つの輪** `SourceVaultKnowledgeHomeSuggestNextNodes`: 類似・引用・relation を分けて出す。補助 View の並べ方の雛形。
10. **追記の仕組み**: KH のイベントログ (ULID、追記だけ、取り消し、差し替え、再生) と `SourceVaultAppendGraphAnnotation`。「辺を足し続ける」ための保存の形の候補。
11. **閲覧の記録と meta graph**: `SourceVaultRecordTopicItemInteraction` と `SourceVaultBuildInteractionMetaGraph`。所有者の関心の推定の入力。
12. **View の部品**: `[ns id](prev/next)` の 3 つのリンク (1566-1578)、FE が忙しいときにやり直す `iSVOOPSWhenFEFree` (1661-1664)、PL で機密セルにする `iSVOOPSMailDocCell` (1684-1699)、`Graph` の描画 `SourceVaultOOPSTopicGraphPlot`。
13. **LLM を使わない要約** `SourceVaultBuildSessionDigest`: ノードの集合 (超辺) に付ける要約の、決定的な下書きとして使える。

### 6.2 ノードの粒度: topic 単位か、メッセージ / 段落単位か

| 粒度 | ID | 個数 | 安定性 | 既にある辺 | PL | 作りやすさ |
|---|---|---:|---|---|---|---|
| **topic** | `svtopic:oops:ns:id` | 4099 | 安定 | relation、共起、引用越し | 支持するメールから導く (未実装) | **いちばん作りやすい** |
| メール | `sv://mail/<counter>` | 6524 | 安定 | 引用 (両方向)、明示 topic、gold | 焼き込み済み | 作りやすい |
| スレッド | `svmailsession:a-b` | 数千 | 範囲と設定に依存 | メールの集合、digest | 中のメールの最大 | 超辺として持つのがよい |
| 段落 | `svmailpara:c:i` | 未計測 | 分割規則に依存 | topic の付与だけ | メールと同じ | 作りにくい (保存されていない、引用は段落単位で無い) |

- **勧める形**: ノードは topic とメールの 2 種類。スレッド・段落・topic の時系列 (`TopicTimeline`)・引用のまとまりは、**ノードの集合 = 超辺**として持つ。段落は「同じ段落に出た topic の集合」という超辺とみなせる (いまの CoParagraph の辺は、それを 2 項に展開したもの)。
- スレッドをノードにするなら、ID を先頭と末尾の counter ではなく、中のメールの集合の hash か、いちばん古いメールの counter に直す必要がある。
- ほかの KG との橋は topic で張るのが自然 (スライドの KG のノード・ノートブックのセル・論文の段落に同じ auto-tag をかける)。メールの本文そのものをスライド作成の文脈に持ち込むのは、依頼文の言うとおり効率が悪く、PL の面でも重い。

---

## 7. the KG から見て欠けているもの

1. **グラフの保存**: topic item graph・引用の辺・session・topic 辞書は読み込みのたびに作り直す。全コーパスで 1 つのグラフを作って置く経路が無い。
2. **KG をまたぐ辺**: OOPS の topic・メールから、スライドの KG のノード・ノートブック・論文への辺は 1 本も保存されていない。crosslink は毎回の検索で候補を出すだけ。逆向き (スライドの KG → OOPS) も無い。
3. **超辺**: `Hypergraph` / `HyperEdge` の語は oopsseed・knowledgehome・crosslink・mailstructure・searchview・lexical のどれにも 0 件。集合 (スレッド・段落) は辺に展開されるか、リストとして持たれるだけで、集合そのものにタグや要約を付ける場所が無い (スレッドの digest は計算で出すだけ)。
4. **所有者が手で辺を足す操作**: あるのは KH の段落の追記 (topic と引用だけ)・ノードへの注釈・topic の確認。「この OOPS のスレッドは、このスライドのこのノードに関係する」という辺を足す API が無い。
5. **開いているノートブックからの入力**: `TopicPosition` は文字列か OOPS のメールを受けるだけ。開いているノートブックの集合・時刻・選択中のセルから位置を出す経路が無い。
6. **語彙が古い**: seed は 1992–2005 年の語彙。新しい語は `AutoExtracted` の候補 (Confidence 0.2、未確認) か KH で作った topic に頼る。候補は辞書なしの抽出で、漢字の連続がくっつく (`api_oopsseed.md:127`)。
7. **段落単位の引用**: 引用はメール単位。どの段落がどの段落を引いたかは無い (仕様にはある)。`quoted-table.index` (引用されたテキスト) も取り込まれていない。
8. **日時**: `Date` はヘッダの文字列のまま。時間の軸は counter の順で代用。ほかの KG (ノートブックの時刻・スライドの作成日) と並べるには日時の正規化が要る。
9. **AccessLevel 別の索引**: release context が 2 つあるだけ。アクセスレベル別に索引を分ける仕組み (文書 16 のノートブックの索引) とは別の系統。
10. **PL の一本化**: 5.1 節のとおり経路ごとに値が違う。topic ノードの PL (支持するメールから導く) は `Missing` のまま。
11. **MCP から届く範囲**: 最新 1 ファイルだけ。LLM のチャット欄から OOPS 全体を引くことはできない。
12. **埋め込みによる類似**: 基盤にはあるが OOPS では未使用。言い換え (表記が辞書に無いもの) は拾えない。
13. **全体を一望する表示**: `Graph` で 15 ノードまで。数千ノードを扱う表示・絞り込み・段階的な読み込みは無い (searchview の `LazyLoadPolicy` は値を持つだけで、使う側は未確認)。
14. **著者・人のノード**: `From` は文字列。人をノードにして「誰と議論したか」で辿る辺は無い (`SharedAuthor` は「将来」)。

---

## 8. 罠

1. **検索するたびに大きな平文の索引がディスクに増える**: `iSVOOPSEnsureSessionIndex` はカーネルのセッションごとに `"oops-corpus-bm25-" <> UUID 8 桁` の名前で索引を作る (`SourceVault_oopsseed.wl:1454`)。snapshot は chunk の全文 (スレッドごとに本文 4000 字まで) と LexicalStats を含み (`SourceVault_searchindex.wl:1139-1147`)、Dropbox の下に平文で残る (5.5 節)。いま alias は `oops-corpus-bm25-*` が 22 個、同じクラスの snapshot は 201 個で 2.3 GB、大きいものは 1 個 140〜170 MB。消す処理は見当たらない (未確認)。the KG の索引を同じ作り方にすると、PL 0.7 の本文が同期フォルダに増え続ける。
2. **全件の読み込みは数分**: `SourceVaultOOPSEnsureLoaded[]` は既定で全 161 ファイル (`api_oopsseed.md:14-15`、ClaudeEval からは 300 秒を宣言)。session の索引はスレッドごとに topic の注入を計算するので、さらに重い (`SourceVault_mcp.wl:4608-4613`)。FE の主カーネルで同期に呼ぶと固まる。
3. **表記の総当たり**: `SourceVaultAssignParagraphTopics` は段落ごとに全表記 (約 5400) を調べる (641-642)。段落の数に比例して遅くなる。ノートブックやスライドに広げる前に、索引 (例: Aho–Corasick、表記の先頭文字での絞り込み) が要る。
4. **近傍の総当たり**: `SourceVaultKnowledgeHomeNeighborhoodSearch` は全 counter を回る (888-925)。
5. **巨大な連結成分**: 引用の辺を素直に繋ぐと 3757 / 6524 通が 1 つになる (1012-1019)。the KG で「繋がっているものをまとめる」処理を書くと同じことが起きる。辺の種類・重み・距離で切る前提にする。
6. **スレッドの ID が動く**: `svmailsession:<first>-<last>` は、読み込むファイルの範囲と session 化の設定で変わる。保存する辺の端点に使えない。
7. **段落の ID が動く**: `svmailpara:<counter>:<index>` は分割規則 (空行・引用・署名の判定、597-615) に依存する。
8. **topic の ID の再利用**: 所有者の名前空間で同じ番号が別の意味に使い直された例があり、seed のラベルに引くと誤る (1300-1309 の注)。digest は本文に書かれたラベルを使う。topic ノードのラベルを seed だけから取ると、古いメールで食い違う。
9. **同じラベルの別 topic**: 名前空間が違えば別の topic (例: 同じ語が所有者と共有の両方にある)。`RefLabel` を渡すと 1 つにまとめて `AltRefs` に残す (`api_oopsseed.md:92`)。the KG で安易に同一視しない。
10. **PL の食い違い** (5.1 節): KH は焼き込みの PL を使わない。同じメールが層によって見えたり見えなかったりする。
11. **crosslink の OOPS provider は `CloudSafe` を付けず、未読込なら黙って空** (271-287): 候補が 0 件のとき「関連が無い」のか「読み込んでいない」のか区別できない。クラウドの LLM に候補を渡す経路を作るなら、ゲートを足す必要がある。
12. **`sv://mail/` の衝突の余地**: OOPS は整数、一般メールは RecordId。数字だけの RecordId があると OOPS と解釈される (`SourceVault_knowledgehome.wl:214`)。the KG では出どころを URI に入れる。
13. **`$svOOPSMCPScope`**: MCP は最新 1 ファイルだけ。しかも先に読み込んだ範囲がそのまま使われる (冪等なので、後から全件を読むには `"Force" -> True`)。「何年のメールが引けないか」は状態を見ないと分からない。
14. **生ファイルを直接読まない**: UTF-8 + CR 行終端で、`FindList` は全 161 ファイルで 0 件になる (`api_oopsseed.md:24`)。表は S 式で、正規表現や行分割では読めない。
15. **S 式の reader の速さ**: `StringTake` と `ToExpression` で書くと O(n²) になり、共有カーネルが固まった。いまは文字の配列と `FromDigits` (274-291)。477 KB で約 6 秒 (`api_oopsseed.md:157`)。
16. **後から読み込まれるシンボルは完全修飾で書く**: oopsseed は crosslink より先に読み込まれる (`SourceVault.wl:16788-16800`) ので、`SourceVault`SourceVaultCrossLinksView` のように書く (1711-1716)。裸で書くと Private の文脈に孤児のシンボルができる (`SourceVault_mailbrowse.wl` の冒頭の注)。
17. **FE が忙しいときの ScheduledTask**: View から新しいノートを開く処理は `iSVOOPSWhenFEFree` で CallFrontEnd の途中かを見てからやり直す (1661-1664)。補助 View を作るときも同じ形にする。
18. **ボタンに大きな式を入れない**: ボタンに入れるのは短い文字列 (counter・session の ID・topic の ref) だけ。行の連想を入れると省略されてボタンごと消える (`SourceVault_mailbrowse.wl` の冒頭の注)。
19. **`Global`$dropbox` への依存**: 置き場をこの変数から導く。無いカーネル (service、試験) では読み込みが失敗する。
20. **所有者の ID がコードの既定値に入っている**: `OwnerMap` の既定 (oopsseed 385-423)、注釈の `Author` と `Actor` の既定 (`SourceVault_searchview.wl:190, 207`)、KH の `Author` (`SourceVault_knowledgehome.wl:644`)。
21. **「oops のメール」が一般メールの DB に誤って回される**: 2026-07-30 に実例があり、補助の対応表で直した (`SourceVault.wl:16544-16551`)。the KG の検索の入口でも、出どころの名前で振り分ける部分は同じ間違いをしやすい。
22. **MCP の応答は `AllTopics` と `QuoteEdges` を落とす** (5119-5121): LLM のチャット欄から引用を辿るには足りない。

---

## 9. 未確認の点と次に確かめること

| 未確認のこと | 確かめ方 |
|---|---|
| 全コーパスでの session の数、段落の数、topic item graph のノードと辺の数 | 作業用のサブカーネルで `SourceVaultOOPSEnsureLoaded[]` → `SourceVaultOOPSStatus[]`、全メールで `SourceVaultBuildTopicItemGraph` の `EdgeKindTally` (所要時間も測る) |
| 201 個・2.3 GB の索引 snapshot のうち、どれが OOPS の全件か。古いものを消してよいか。alias の無い snapshot があるか | alias の ref と snapshot の `IndexId`・`ChunkCount`・`BuiltAtUTC` だけを読む (本文は読まない)。消してよいかは所有者に尋ねる |
| `SourceVaultProjectionIndex` を保存時の暗号化の分類表に入れるべきか (PL 0.7 の本文が平文で同期フォルダにある) | 所有者の判断。入れるなら鍵の組と段を決める (`SourceVault_atrest.wl:167-189`) |
| `SourceVaultBuildTopicItemGraph` が明示 topic (ExplicitOOPS) を使うか、SeedMatched だけか | 1059-1124 を読み直し、`"ExplicitTopics"` の渡し方を見る |
| `item-to-mail.index`・`quoted-table.index`・`item-cf.index` の形と、取り込む価値 (`item-cf` が何か) | 先頭の数レコードの形だけを見る (所有者の了解のもとで)。`init.lisp` に定義があるかもしれない |
| KH の `TopicPosition` を OOPS 以外の語彙 (スライドの KG のノード・`svtopic:auto:`) で動かせるか | `iKHResolveEntry` と `iKHSpaceOf` (789-818) の語彙の決め方を読む。`test codes/SourceVault_knowledgehome_position_test.wls` を読む |
| `SourceVaultMiningRerank` が OOPS の候補に何を足すか (mining 層は oops の語 0 件) | `SourceVault_mining.wl` の usage と、crosslink 416-469 からの呼び方 (マイニング層の担当の調査メモを見る) |
| 一般メールの `ObservedRelationGraph` と OOPS の topic item graph を 1 つの形にまとめられるか (`Kind` と `EdgeKind`、`PrivacyMax` の有無) | `SourceVault_mailstructure.wl:821-850` と oopsseed 1059-1124 を並べ、変換関数の要否を決める |
| searchview の `LazyLoadPolicy` (`MaxInitialNodes` 80) を読む側があるか | `LazyLoadPolicy` を全ファイルで grep |
| 設計文書のうち読んでいないもの: `design/sourcevault_general_mail_structuring_spec_v0_1.md` (466 行)、`design/sourcevault_cane_handoff_2026-07-14.md` (374 行)、`docs/api_knowledgehome.md`、`docs/api_crosslink.md`。Knowledge Home の仕様は v0.7 (差分版、権限の lease の話が中心) だけを読み、位置と提案を定めた前の版は読んでいない | `SourceVault_info/design` で v0.1〜v0.6 を探して §4〜§5 を読む |
| OOPS の試験の有無と通過の数 (`test codes/` に `verify_auxapi_oopsseed_20260730.wls` と knowledgehome の試験 3 本、`SourceVault_mailbrowse_crosslink_tests.wls` があることだけ確認) | 試験の冒頭の Run: の行を読み、作業用のサブカーネルで走らせる |
| アーカイブの直下の `htdocs` (元の HTML 版アーカイブと思われる) が the KG の表示の参考になるか | 所有者に尋ねる |
