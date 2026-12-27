# 調査メモ: メールのパラグラフ分解・メールのグラフ・業務の系列 (the KG の仕様のための現状調査)

- 調べた日: 2026-12-26
- 調べ方: 直下の .wl と設計文書を Grep / Read で読んだだけ。カーネルは起動していない。所有者の実データの中身は読んでいない (保管先はファイルの個数と大きさだけを数えた)。
- パスの起点: `C:/Users/imai_/Dropbox/Mathematica-oneDrive/MyPackages/` (以下、ファイル名だけを書く)
- file:line は 2026-12-26 時点の直下のファイルの行番号。`\:XXXX` でエスケープされたファイル (maildb / series / seriesview) は復号して読んだ。

---

## 1. 概要

メールに関する実装は、目的の違う 4 つの層に分かれていて、互いにほとんど結線されていない。

| 層 | ファイル (行数) | 何をするか | 本文を読むか | 実運用 |
|---|---|---|---|---|
| A. 保管と索引 | `SourceVault_maildb.wl` (5666) | スナップショット `.svmail`、低漏洩の索引 `.svmailidx`、検索、一覧 View、返信 | 本文は暗号化。索引は件名・概要・差出人まで | 本番 (毎日使う) |
| B. 構造化 (パラグラフ分解 → グラフ) | `SourceVault_mailstructure.wl` (1207)、`SourceVault_mailbrowse.wl` (968)、`SourceVault_mailsuggest.wl` (692)、`SourceVault_crosslink.wl` (573) | 段落分解、語彙の自動成長、引用の指紋、メール間の関係グラフ、session、topic グラフ、ハイパーテキストの閲覧、DB 横断の関連 | 復号した本文を使う | MCP の 3 ツールと、所有者がノートブックで評価する関数だけ。パレットや日々の流れには入っていない |
| C. 業務 (文書 15) | `SourceVault_series.wl` (3839)、`SourceVault_seriesview.wl` (1367)、`SourceVault_mailagenda.wl` (831) | 作業項目 (回)、系列 (件名の型)、上位の業務、追記だけの台帳、提案タスク、継承ノート | 読まない (索引行だけ。例外は宛先の確認と開催日の読み取り) | 本番 (RoutineWork パレット) |
| D. 取得 | `SourceVault_mailgraph.wl` (552) | Microsoft Graph API からのメール取得 | — | 本番。**知識グラフではない** |

要点:

1. 依頼文の「メールをパラグラフ分解して大きなグラフとして再構成する試み」は層 B で、中心は `SourceVaultStructureMail` (mailstructure.wl:851-890)。仕様は `SourceVault_info/design/sourcevault_general_mail_structuring_spec_v0_1.md` (r3、466 行)。
2. `SourceVault_mailgraph.wl` は名前に反して Microsoft Graph の取得 provider (mailgraph.wl:41-74, :547-549)。the KG には関係しない。
3. 層 B の結果は、MCP の経路ではメモリだけ (mailstructure.wl:993-1009)、mailbrowse の経路では PC ごとの封印した WXF キャッシュ (mailbrowse.wl:223-323)。どちらも「月」や「最大 N 通」の範囲で作り直すもので、全期間を 1 つのグラフとして持つ永続の保管先は無い。
4. 層 C は層 B を使っていない。文書 15 の残りに「スレッド | 件名の正規形で束ねる。マイニング層のセッション (SourceVault_mailstructure.wl、In-Reply-To の token を使う) には結んでいない」とある (`SourceVault_info/design/LLM防御サーベイとリスク評価_20261108/15_メール起点の作業項目と提案タスク_04の追補と最初の増分_20261116.md`:1121)。
5. 層 C は「所有者が決めたものが確か、類似は提案、連鎖させない、決定的なリンクがあれば類似で結ばない」をコードにしている (series.wl:1322-1388)。the KG のグラフをまたぐ辺の付け方に、そのまま持ってこられる規則である。
6. メール ↔ ノートブック / todo の決定的なリンク (`MailRecordId`) は実装済みで本番で使われている (mailagenda.wl:546-552, :727-745、series.wl:1282-1298)。メール ↔ スライドの KG / 論文 / oops のリンクは無い (crosslink の類似検索だけ)。

実データの規模 (2026-12-26、個数と大きさだけ):

- 保管先 `<Dropbox>/udb/sourcevault/mail/snapshots` (既定。SourceVault.wl:1533-1541、maildb.wl:1036-1039): `.svmail` 46 個 415.4 MB、`.svmailidx` 46 個 35.7 MB、月は 202306〜202612、サブフォルダ 3 つ (`work/` を含む)。月の形でない `.svmail` が 3 個ある (中身は未確認)。
- maildb.wl:1275 のコメント: 索引は約 32,000 行・34 MB、全部読んで 2.5 秒。
- `%LOCALAPPDATA%/SourceVault/mailbrowse-cache`: 18 個 996.1 MB (層 B の封印キャッシュ。この PC では使われた形跡がある)。
- `%LOCALAPPDATA%/SourceVault/series`: 2 個、合わせて 0.05 MB 未満 (埋め込み・ラベルの保存先。この PC ではほとんど作られていないと見える。中身は未確認)。

---

## 2. データモデル

### 2.1 ID の体系

| ID | 形 | 作り方 | 場所 |
|---|---|---|---|
| RecordId | `svmail-` + 16 進 24 字 | SHA256(canonical JSON {MBox, MessageID})。鍵に依存しない。再取り込みで同じ値 | maildb.wl:83-87 |
| MessageIDToken / FromToken / SubjectToken | keyed HMAC | mailid 鍵。鍵が無ければ `Missing["NoKey"]` | maildb.wl:72-78 |
| ShardKey | `<mbox>/<yyyymm>` | Date の年月。不明は `unknown` | maildb.wl:435-442 |
| メールの URI (系統 1) | `sv://record/svmail-…` | `iSVMDMailURI`、MCP の `SourceVaultBuildURI["record", rid]` | maildb.wl:1617、mcp.wl:1616-1700 |
| メールの URI (系統 2) = MailRef | `sv://mail/<RecordId>` | 構造化・閲覧・mining の側 | mailstructure.wl:208-211, :426、mailbrowse.wl:144、mining.wl:915-916 |
| OOPS のメールの URI | `sv://mail/<整数 Counter>` | 系統 2 と同じ名前空間を使う | oopsseed.wl:959, :1047、knowledgehome.wl:213、mailsuggest.wl:140 |
| SpanRef (段落) | `<MailRef>#p<段落番号>` | 段落分解の順番 | mailstructure.wl:552 |
| TopicItemRef | `svtopic:auto:<ownerslug>:<hash(NormKey)>` | ownerslug は OwnerRef の最後の `:` 区切り | mailstructure.wl:252, :327 |
| EdgeId | `svrel:` + hash{profileDigest, from, to, kind, evidenceKey} | 決定的 | mailstructure.wl:670 |
| GraphId | `svmailrel:` + hash{profileDigest, Sort[nodes]} | ノード集合に依存 | mailstructure.wl:763 |
| MailSessionId | `svmailsess:` + hash{GraphId, Sort[comp]} | GraphId に依存 | mailstructure.wl:793 |
| VocabularyBuildId / QuoteIndex BuildId | `svvocab:` / `svqfp:` | | mailstructure.wl:165, :587 |
| WorkId | `wrk-` + 回の最初のメールの RecordId | | series.wl:584 |
| ThreadKey (系列層) | `<MBox>|<件名の正規形>` | | series.wl:587 |
| SeriesKey | `<差出人ドメイン>|<件名の語幹>` | 語幹なしは `Missing["NoStem"]`、通知語だけは `Missing["GenericTitle"]` | series.wl:590-591 |
| SeriesId | `ser-` + SHA256(SeriesKey) 12 字 | | series.wl:1680 |
| BusinessId | `biz-` + hash 10 字 | | series.wl:2281 |
| EventId (台帳) | `wev-` + ms 16 進 12 + 連番 4 + `-` + UUID 8 | | series.wl:462-463 |
| OccurrenceKey | `2026-11` / `2025年度` / `2026後期` / 開催日 | | series.wl の usage :66-72 |

`iSVMSShortHash` は SHA256 を 36 進で 12 字 (mailstructure.wl:154)。

### 2.2 スナップショット (`.svmail` の 1 行)

maildb.wl:242-315。1 行 = `BaseEncode[BinarySerialize[snapshot]]`、ファイルは `<root>/<mbox>/<yyyymm>.svmail` (:333-336, :1036-1044)。

```
Type "SourceVaultMailSnapshot", SchemaVersion 1, RecordId,
SenderAuthentication, MailDelivery,
MailSource <|Kind, MBox, MessageIDToken, ThreadID -> Missing["SourceHeaderUnavailable"], FetchedAt, RawMIMEStatus|>,
MailMetadataPublic <|Date (UTC ISO), HeaderPolicy, Subject, From, To, Cc, FromToken, SubjectToken,
                     AttachmentCount, Attachments, HasBody, BodyWasHTML, BodyCharset|>,
AddressBookRefs <|FromContact, ToContacts, CcContacts, FromIdentifier, ToIdentifiers, CcIdentifiers|>,
Derived <|PrivacyLevel, AccessTags, DenyTags, Summary, Category, Deadline, Priority,
          DerivedStatus (Processed | Pending), DerivedSource, DerivedFieldPolicy|>,
PayloadRefs <|Body (暗号化した inline record), EncryptedHeader, RawMIME, Attachments|>,
Policy, Provenance
```

- `ThreadID` は常に `Missing["SourceHeaderUnavailable"]` (:242-315)。
- In-Reply-To / References の token は保存していない。maildb.wl の中の `In-Reply-To|InReplyTo|References` は 4 件で、実質は返信の作成 (:3855, :3993) だけ。`rawheader` は 2 件 (:212, :3714)。

### 2.3 索引行 (`.svmailidx` の 1 行)

maildb.wl:1187-1256、行の中身は :916-929 の SummaryRow に次を足したもの。

```
SummaryRow: Date, From, Subject, Category, Deadline, Priority, PrivacyLevel, MaildbPrivacy,
            Attach, MBox, RecordId, BodyEncrypted
追加:       Summary, AccessTags, FromRaw, ToRaw, FromContact, AttachmentCount, ShardKey,
            IndexSchemaVersion 2
```

- PayloadRefs (本文) は入れない。スレッドの ID、In-Reply-To、References も無い。
- 行キャッシュ `$iSVMDIndexRowCache` (内容の長さ・CRC32・Adler32 がキー、上限 200000 行、:1274-1310)。
- Dropbox の競合コピーを月として読まない `iSVMDStoreFileQ` (:1200-1209)。

### 2.4 構造化の中間形 (generic record)

mailstructure.wl:425-441 (`SourceVaultMailToGenericRecord` :407-441)。

```
MailRef, RecordId, Subject, From, To, Cc, Date,
Body (release gate が Permit のときだけ復号。失敗は Missing["BodyDecryptFailed"]), BodyWasHTML,
ThreadHeaders <|MessageIDToken, InReplyToToken (maildb が持たないので Missing), ReferencesTokens|>,
ReplyToAddr (Missing), PrivacyLevel, Tags, LegacyCounterAlias,
SourceRef <|Kind "MaildbSnapshot", MBox, ShardKey|>
```

### 2.5 関係グラフの辺 (MailRelationEdge)

mailstructure.wl:669-681、集約後に `SpanPairCount` (:766-770)。

```
ObjectClass, EdgeId, FromMailRef (引用する側), ToMailRef (引用される側),
EdgeKind (ReplyHeader | ReferenceHeader | QuoteExact | QuoteFuzzy | SubjectFallback),
EvidenceKey, RelationRole, RoleConfidence, RoleSource "Deterministic", Confidence,
TemporalDistanceDays, CandidateGenerationPass (Header | Local | GlobalQuoteIndex),
AmbiguityCount, SourceSpanRole, QuoteLineage (Direct | ReQuote), FeatureScores,
MatchedSpanRefs, PrivacyLevel = Max[from, to], Tags = Union
```

RelationRole の規則 `iSVMSRelationRole` (mailstructure.wl:606-625):

| 条件 | 役割 | 確信度 |
|---|---|---|
| ヘッダ + 間隔が MaxGap 以内 | ThreadContinuation | 0.9 |
| 転送 | ForwardedContext | 0.6 |
| 300〜430 日差の引用 | AnnualEventReuse | 0.6 |
| AmbiguityCount が上限超え | UnknownReference | 0.4 |
| 直接の本文引用で {同件名, 参加者の重なり, 近い日} の 2 つ以上 | ThreadContinuation | 0.75 |
| それ以外の引用 | EvidenceCitation | 0.6 |
| SubjectFallback + 同じ mbox + 参加者の重なり | ThreadContinuation | 0.55 |

SubjectFallback は「同じ件名だけ」では辺を張らない。参加者の重なり ∧ 14 日以内 ∧ まだ張られていない組 (:744-762)。

### 2.6 session・topic

- session (mailstructure.wl:776-804): `<|MailSessionId, MailRefs, MailCount, SessionGraphRef, CrossSessionReferences|>`。強い辺 (ThreadContinuation ∧ 曖昧さが低い ∧ 確信度 0.5 以上 ∧ {ReplyHeader, ReferenceHeader, 直接の QuoteExact, SubjectFallback}) だけで連結成分を取る。EvidenceCitation / AnnualEventReuse / ForwardedContext は併合せず `CrossSessionReferences <|EdgeId, From, To, Role, ToSession|>` に残す。
- TopicVocabulary (:163-177): `ObjectClass, VocabularyBuildId, ProfileDigest, PrivacyScope <|ReleaseContext, MaxPrivacyLevel, DenyTags|>, Dictionary <|Entries|>, SurfaceIndex, SeedRelationGraph, ObservedRelationGraph, RefLabel, Provenance, GrowReport`。
- 自動で入った語の項目 (:329-343): `TopicItemRef, Namespace "extracted", CanonicalLabel, SurfaceForms, NamespaceKind, OwnerRef, SupportRefs, SupportPrivacyMax, SupportTags, DistinctMails/Senders/PreliminaryThreads/Sessions, SupportGroupingKind, ReviewState "Candidate", VisibilityPolicy, SupersededBy, PrivacyLevel, Provenance`。
- 語を採る条件 (:316-321): 支持する単位の数が閾値以上、DistinctMails が上限以下、stoplist の外、SupportPrivacyMax が scope の MaxPrivacyLevel 以下、SupportTags と DenyTags が交わらない。
- TopicGraph (:821-849): `<|fromRef -> {<|From, To, Kind, Weight, EvidenceRefs (最大 10), PrivacyMax|>…}|>`。Kind = QuoteTransition / HistoricalReferenceTransition / TemplateReuseTransition / CoParagraph (0.1)。
- ParagraphTopics: MailRef ごとに段落の TopicRefs (`iSVMSAssignRecord` :809-819)。
- `SourceVaultStructureMail` の返り値 (:851-890): `<|Vocabulary, RelationGraph, Sessions, TopicGraph, ParagraphTopics, Records, Report|>`。**Records に復号済みの本文が入る。**

### 2.7 閲覧用の状態 (mailbrowse)

`$svMailBrowseState[mbox]` (mailbrowse.wl:183-221):

```
Loaded, MBox, Structure (StructureMail の結果 + SessionKind), IndexInfo,
RecordByRef, SessionById, SessionOfMail,
EdgesFrom (引用する側 → 辺), EdgesTo (引用される側 → 辺),
TopicMailIndex (topic ref → 日付順の MailRef), RefLabel, TopicLabelIndex, PeriodKeys
```

引用・被引用の両方向の索引がここにある (:199-201、利用は `SourceVaultMailBrowseMail` の `Cites` / `CitedBy` :511-526)。

### 2.8 業務の層 (文書 15)

- 作業項目 (WorkItem) = スレッドの 1 回分。回の分割 `iSVSRSplitEpisodes` (series.wl:564-578)。状態は保存せず毎回計算する (文書 15:73-109)。状態の名前: Proposed / Reproposed / InProgress (Actor = Owner | LLM) / Pending / Done / Rejected / NoAction / Unclassified (series.wl:22-27)。
- 系列 = 件名の型 (SeriesKey) の集まり。語幹は年度・日付・月・番号を `#y/#d/#m/#` に置き換え、4 字未満は系列にしない (series.wl:399-415)。
- 上位の業務 (Business → 年度の回 → 段階)。文書 15:556-626。「属するかどうかを類似で決めない」(:569)。
- 台帳 (series.wl:435-509): `<mail store>/work/events-<機械>-<年月>.jsonl`、1 行 1 JSON、追記だけ、機械ごとに別ファイル。`EventId, At, AtUnix, Machine, Type, RecordId/RecordIds, SeriesId, …`。件名・差出人・本文は書かない。
- 内容リンク (series.wl:971-1049): `<|A, B, Score, Lexical, Shared, TitleShared, Semantic, SameLabel, Basis (Label | Words | Meaning | None), Auto|>`。
- 系列モデル (series.wl:1322-1388) の返り値: `EpKey / CidOfKey / Members / Group / KeyIds / CoreOf / JoinedBy <|To, Score, Basis|> / Patched`。
- 関連ファイルのグループ (series.wl:3034-3099): `Confirmed -> True` (Own / Previous / Event = 決定的) と `False` (Business / OnWork / Eagle = 候補)。
- WorkSeries / Occurrence / Member という保存レコードは未実装 (文書 15:1126-1135)。保存するのは所有者の判断だけで、木は毎回計算する。

### 2.9 解決記録と操作記録

- `agenda.json` (`<mail store>/agenda.json`、mailagenda.wl:224-277): `RecordId -> <|State (Dismissed | NotebookCreated | TodoCreated), At, NotebookPath?|>`。原子的な置き換えと、ほかのセッションの分の取り込み (:245-263)。
- `interaction.json` (`<mail store>/interaction.json`、maildb.wl:1115-1122): RecordId ごとの `OpenCount`・`RepliedAt`・`RepliedCount` など (usage :47、利用 mailagenda.wl:385-396)。スキーマの全部は未確認。
- 継承ノートの先頭セル (mailagenda.wl:546-552, :582-588): スタイル `NotebookStatus`、中身は `<|"Keywords" -> {"mail"}, "Deadline", "Eventdate", "NextReview", "Status" -> "Todo", "Title"?, "MailRecordId" -> rid|>`。

---

## 3. 公開 API (名前と一言)

### 3.1 保管・索引・検索 (maildb)

- `SourceVaultMailSearchIndex[query | {kw..}, opts]` — 索引だけで件名・概要の部分一致 (リストは OR)。`DateFrom`/`DateTo` で該当月の sidecar だけ読む。最後に透かしを付ける (maildb.wl:1370-1433、月の絞り込み :1220-1241)。
- `SourceVaultMailIndexGet[rid]` — 索引行 1 件 (sidecar を順に走査、:1316-1323)。
- `SourceVaultMailEnsureLoaded[mbox, period]` / `SourceVaultMailLoadShard` — シャードの遅延ロード (:1539-1546)。
- `SourceVaultMailSearchSummary` / `SourceVaultSearchMailSnapshots` / `SourceVaultMailDataset` — ロード済みのスナップショットの検索 (:1030-1032 ほか)。
- `SourceVaultMailThreadNotebook[rid]` — 同じ mbox ∧ 件名の正規形でスレッドを束ねて開く (:5166-5212、正規化 :5160-5164)。
- `SourceVaultMailStoreRoot[]` / `SourceVaultMailShardPath[shardKey]` (:1036-1044)。
- `$SourceVaultSummaryProviders["mail"]` — 横断検索の共通スキーマ `Kind/Id/URI/Title/Authors/Published/Summary/URL/File/Date/PrivacyLevel` (:1604-1648, :1703-1708)。
- 設定: `$SourceVaultDefaultImportedMailPL = 0.85` (:59)、`$SourceVaultMailPersonalPrivacyFloor = 0.6` (:60)。

### 3.2 構造化 (mailstructure)

- `SourceVaultStructureMail[records, opts]` — 語彙 → 関係グラフ + session → 語彙の 2 回目 → 段落の topic → topic グラフ (:851-890)。
- `SourceVaultMailRecordsForStructuring["MBox", "DateFrom", "DateTo", "ReleaseContext", "Limit"]` — release gate を通した generic record の列 (:452-472)。
- `SourceVaultBuildQuoteFingerprintIndex` (:557-590)、`SourceVaultBuildMailRelationGraph` (:627-774)、`SourceVaultMineMailSessions` (:776-804)、`SourceVaultBuildMailTopicGraph` (:821-849)。
- `SourceVaultNewTopicVocabulary` (:179-182)、`SourceVaultTopicVocabularyFromSeed` (:184-191)、`SourceVaultGrowTopicVocabulary` (:233-370)。
- `SourceVaultMailStructBuildSearchIndex` / `SourceVaultMailStructSearch` — session 単位の BM25 (:899-951)。
- `SourceVaultMailStructSessionDigest` (:960-989)、`SourceVaultClassifyMailSessionKind` (:1165-1184)、`SourceVaultParseHTMLMailParagraphs` (:1140-1151)、`SourceVaultLLMProposeTopics` (:1187-1203、問い合わせの関数は外から渡す)。
- MCP 用: `SourceVaultMailStructEnsureIndex` (:1077-1084)、`SourceVaultMailStructSearchThreads` (:1086-1096)、`SourceVaultMailStructThread` (:1106-1119)、`SourceVaultMailStructServiceWarm` / `ServiceTick` (:1062-1075)、`$SourceVaultMailStructDeferBuild` (:1029)。

### 3.3 閲覧・提案・横断 (mailbrowse / mailsuggest / crosslink)

- `SourceVaultMailBrowseEnsureLoaded[mbox, opts]` — 構造化して閲覧用の状態を作る。封印した WXF のキャッシュつき (mailbrowse.wl:325-407)。
- `SourceVaultMailBrowseMail[mailRef]` — メール 1 通のノード (record + Session + TopicRefs + Cites + CitedBy、:511-526)。
- `SourceVaultMailBrowseThread[sessionId]` — スレッドの詳細 (:486-509)。
- `SourceVaultMailBrowseTopicMails` / `TopicSessions` / `TopicStep` / `TopicRelated` — topic をたどる (:538-586)。
- `SourceVaultMailBrowseSearchThreads` (:454-)、View: `…SearchThreadsView` / `ThreadList` / `ThreadView` / `MailView` / `TopicThreadList` (:760-950)。
- `SourceVaultMailSessionSuggest[mbox, prompt, opts]` — 状況の文から session の候補 (BM25 0.6 + キーワード 0.2 + identity 0.2、mailsuggest.wl:385-470)。`mbox = "oops"` で OOPS の過去ログを同じ形で扱う (:133-167)。
- `SourceVaultMailThreadStructure` / `SourceVaultMailThreadPanel` / `SourceVaultMailThreadWindow` (mailsuggest.wl:526-656)。
- `SourceVaultCrossLinks[anchor, opts]` / `SourceVaultCrossLinksView` — メール・OOPS・Eagle・取り込んだ資料を横断して「内容の近いもの」を返す (crosslink.wl:420, :520)。
- `SourceVaultRegisterCrossLinkProvider[name, spec]` / `$SourceVaultCrossLinkProviders` — provider の登録簿。行は `<|Kind, Id, MBox, URI, Title, Snippet, Score, Provider|>` (crosslink.wl:44-50, :342-350)。
- `SourceVaultCrossLinkAnchor[anchor]` — anchor (mail / mail-thread / topic / oops-mail / oops-thread / eagle / 文字列) を検索のプロファイルにする (crosslink.wl:157-175)。

### 3.4 業務 (series / seriesview / mailagenda)

- `SourceVaultMailWorkItems[opts]` — 索引を作業項目に分け、状態を付ける (usage series.wl:22-27)。
- `SourceVaultMailWorkStateMap[rids | All]` (:29-31)、`SourceVaultMailWorkAct[ref, action]` (:41-45)、`SourceVaultMailWorkAccept[ref, via]` (:47-52)、`SourceVaultMailWorkEvents[]` (:54-55)。
- `SourceVaultMailTaskProposals[opts]` (:57-59)、`SourceVaultSeriesDiscover[opts]` (:61-64)、`SourceVaultSeriesRelated[ref]` (:66-72)、`SourceVaultSeriesRelatedFiles`、`SourceVaultSeriesInfo[seriesId]` (:100-102)。
- 所有者の編集: `SourceVaultSeriesConfirm / Reject / Merge / Detach / AddMail / RemoveMail` (:87-99)、`SourceVaultBusinessConfirm / Reject / AddMail / RemoveMail / Info / Discover`。
- `SourceVaultSeriesEmbedRefresh / Status`、`SourceVaultSeriesLabelRefresh / Status` (ローカルのモデルだけ)。
- `SourceVaultWorkPathResolve[path]` / `SourceVaultWorkPathOpen[path]` — $onWork から $offWork へ移ったファイルの今の場所を探す (:74-81)。
- 設定: `$SourceVaultSeriesLinkThreshold` 0.35、`$SourceVaultSeriesSuggestThreshold` 0.15、`$SourceVaultSeriesSemanticThreshold` 0.40、`$SourceVaultSeriesSemanticSuggestThreshold` 0.25、`$SourceVaultSeriesEmbedAutoMax` 40、`$SourceVaultMailWorkWindow` 60 日、`$SourceVaultSeriesWindow` 1100 日。
- View: `SourceVaultMailTaskProposalsView` (seriesview.wl:395)、`SourceVaultSeriesCandidatesView` (:528)、`SourceVaultBusinessView` (:672, :687)、`ShowRoutineWorkPalette[]` (:1281-1290)、`SourceVaultSeriesRelatedFilesRefresh[nb]` (:1304)。
- `SourceVaultMailAgendaItems[opts]` — 所有者あての未解決のメール (索引だけで走査、mailagenda.wl:406-)。
- `SourceVaultMailAgendaInherit[rid]` / `SourceVaultMailAgendaInheritTodo[rid]` — 継承ノート / 単独 todo を作り `MailRecordId` を書く (:590-, :656-)。
- `SourceVaultMailForNotebook[nb | path]` — ノートの `MailRecordId` を評価せずに読んでスレッドを開く (:727-757)。
- `SourceVaultMailAgendaResolve / Reopen / Resolutions` (:265-286)。

### 3.5 MCP

- データアダプタ "mail": `iSVMailAdapterSearch` / `iSVMailRowToResult` / `iSVMailAdapterResolve` / `iSVMailAdapterReadBody` (mcp.wl:1616-1700, :4078-4090)。gate は `SourceVaultMCPReleaseGate` に一本化。
- ツール `sourcevault_mail_status` / `sourcevault_mail_search_threads` / `sourcevault_mail_thread` (mcp.wl:5123-5172) は mailstructure の 3 関数を `CloudSafe -> True` で呼ぶ。作成中は "Building" を返す。距離の上限の既定は 0.7 (mcp.wl:216, :4686)。

---

## 4. いまあるグラフ・リンク・類似度・索引の仕組み

### 4.1 決定的なリンク (材料があれば一意に決まるもの)

| リンク | 何が決めるか | 場所 |
|---|---|---|
| メールの同一性 | (MBox, Message-ID) → RecordId | maildb.wl:83-87 |
| ノート → メール | 状態セルの `MailRecordId` | 書く: mailagenda.wl:546-552, :582-588。読む: mailagenda.wl:727-745、series.wl:1282-1298 (`NBAccess`NBOnWorkTasks`、AccessLevel 1.0、120 秒キャッシュ)、NBAccess.wl:1736, :14891, :15194 |
| todo → メール | todo の `MailRecordId` | SourceVault_todo.wl:62, :905, :1060 |
| 予定の項目 → メール | `MailRecordId` | SourceVault_routineplan.wl:995, :1009, :1112-1114 |
| メール → ノート / todo | `agenda.json` の State と NotebookPath、台帳の Accept | mailagenda.wl:267-277、series.wl の `SourceVaultMailWorkAccept` |
| メール → 返信 | `interaction.json` の RepliedAt | maildb.wl:1115-1122 |
| メール → メール (ヘッダ) | ReplyHeader / ReferenceHeader | mailstructure.wl:627-774 (いまは材料が無く働かない。4.4) |
| メール → メール (引用の一致) | QuoteExact (行のハッシュの一致) | mailstructure.wl:557-590, :627-774 |
| 系列・業務への所属 (確定) | 所有者の判断 (Confirm / Merge / AddMail) を台帳から再生 | series.wl:1275-1280, :1306-1315 |
| 件名の型・スレッドの鍵 | 件名の正規形と差出人ドメイン (決定的だが件名に由来する) | series.wl:587-591 |

文書 15:147「決定的なリンクがあるものを、題名の類似で別のメールに結び付けない」。series.wl:1282-1298 のコメントも「このリンクが、題名ではなく、ノートがどのメールに属するかを決める」。

### 4.2 類似によるリンク (候補)

| リンク | 測り方 | 場所 |
|---|---|---|
| QuoteFuzzy | 語 2-gram + 文字 4-gram の shingle (最大 400) の重なり。文書頻度の高いハッシュは除く | mailstructure.wl:526-538, :569-581 |
| SubjectFallback | 件名の正規形 + 参加者の重なり + 14 日以内 | mailstructure.wl:744-762 |
| 系列の内容リンク (語) | 件名 + 最新 8 概要の語、idf 重みの共有 / 小さい方の重み、同じ差出人ドメインだけ | series.wl:930-969, :971-1049 |
| 系列の内容リンク (意味) | ローカルの埋め込み (平均を引いたコサイン、8 文書以上) | series.wl:971-1049 |
| 系列の内容リンク (ラベル) | ローカル LLM のラベルが同じ ∧ 同じドメイン。1 ドメイン 8 型を超えるラベルは自動でまとめない | series.wl:971-1049 |
| 横断の関連 | provider ごとの検索 → RRF → mining の boost (TagAssertion / Authorship / ObjectSignals) | crosslink.wl:3-23, :420 |
| session の提案 | BM25 + キーワードの一致率 + identity | mailsuggest.wl:422-451 |
| topic の共起 | CoParagraph (重み 0.1) | mailstructure.wl:821-849 |

### 4.3 「確かなもの」と「提案」の分け方、連鎖させない決まり

実装は `iSVSRSeriesModel` (series.wl:1322-1388)。

- 所有者の Merge だけ union-find でまとめて核 (core) にする。核は確か。
- リンクの示すものは提案。自由な型は、核 (または種の型) に**直接**つながるときだけ加わる。強いリンクから、最大 `$iSVSRMaxAutoMembers = 6`。
- 連鎖なし。コメント (:1323-1328) に、A~B, B~C, C~D … の連鎖で数十の無関係な用件が 1 系列になった (2026-11-16) とある。文書 15:508-554 に原因 (連結成分) と直し方。
- 「確かなもの」は `iSVSRCoreKeys` / `iSVSRCoreIdx` (:1390-1393)。確認していない系列による対応には `MatchStatus -> "Proposed"` (:2778)。
- 語の一致でまとめるときは、件名の語も 1 つ以上共通であること (または重なり 0.6 以上・6 語以上) を求める (:1036)。
- モデルが呼べる操作は `{"Propose", "LLMStart", "LLMDone"}` だけ (:1963)。確定は所有者。
- 文書 15:63-64「連鎖させない」「自動で入った型は提案である」。

構造化の層にも同じ考え方がある。session は強い辺だけで併合し、参照 (EvidenceCitation など) は併合せずに `CrossSessionReferences` に残す (mailstructure.wl:776-804)。「続き」と「参照」を RelationRole で分けている。

### 4.4 スレッドが 4 か所で別々に作られている

| 場所 | 鍵 | 永続か |
|---|---|---|
| maildb の View | 同じ mbox ∧ `iSVMDIxNormSubject` | 毎回 (maildb.wl:5160-5212) |
| mailagenda | `MBox|iSVMANormSubject` (Re/Fwd を外して小文字化) | 毎回 (mailagenda.wl:372-380) |
| series | `MBox|Norm` + 回の分割 | 毎回 (series.wl:564-587) |
| mailstructure | 強い辺の連結成分 = MailSessionId | 範囲ごと (mailstructure.wl:776-804) |

In-Reply-To / References を取り込み時に保存していないので、mailstructure のヘッダの pass は常に材料なし (`SourceVaultMailStructHeaderAvailability` :477-495 が有無を返す)。永続のスレッド ID は無い。

### 4.5 索引と速さの工夫

- 索引だけで答える (index-first): 一覧・検索・業務の層は `.svmailidx` の行だけを読む。本文のシャードは要るときにだけ読む (`iSVMDIxEnsureLoaded` maildb.wl:5089-5094、`iSVMAEnsureShard` mailagenda.wl:296-309)。
- 月で絞る: `DateFrom`/`DateTo` で該当月の sidecar だけ (maildb.wl:1220-1241)。
- 行キャッシュ: 内容のチェックサムがキー (maildb.wl:1274-1310)。
- 系列の構造のキャッシュ: `$iSVSRStructCache`、TTL 120 秒 (series.wl:593-594)。所有者の操作のあとは 900 秒まで使い回す (seriesview.wl:103)。
- 語の類似は疎行列で一括 (series.wl:930-969)。対象は 2 回以上か直近 90 日の鍵、最大 3000。実測 (合成 5.4 万通・3.2 万回): 構造の組み立て約 7 秒 (文書 15:616)。
- 構造化のキャッシュ: シャードの (key, 大きさ, mtime) の指紋が同じなら封印した WXF から戻す (mailbrowse.wl:260-275, :291-306)。
- MCP: 作り直しを要求の経路から外し、`ServiceWarm` / `ServiceTick` (再試行 600 秒) で作る (mailstructure.wl:1024-1075)。
- 指紋のハッシュ: SHA256 が 1 回 260〜290 µs、200 通で約 30 万回、128 秒のうち 86 秒を使っていたので、`Hash` の既定 (Expression、64 ビット) に替えた (2026-11-30、mailstructure.wl:499-507)。
- View: 一覧のデータは Dynamic の外で計算して `$iSVSVStore` に置き、Dynamic は描くだけ (seriesview.wl:50-65)。

### 4.6 結線の度合い (直下の .wl での呼び出し元の件数)

- `SourceVaultStructureMail`: mailstructure 5、mailbrowse 2、mailsuggest 2。ほかは 0。
- `SourceVaultMailStructEnsureIndex`: mailstructure 5、mcp 3、privacy 1。
- `SourceVaultMailBrowseEnsureLoaded`: mailbrowse 9、crosslink 2、privacy 1。
- `SourceVaultCrossLinks`: crosslink 10、privacy 1。`SourceVaultCrossLinksView`: crosslink 5、mailbrowse 4、oopsseed 2、privacy 1。
- `SourceVaultMailSessionSuggest`: mailsuggest 14、privacy 1。
- `$SourceVaultMailAgendaEventSink`: mailagenda 7 だけ。既定は None で、設定する側は無い (mining 層への継ぎ目は空いたまま、mailagenda.wl:118-121, :529-531)。

つまり層 B は、MCP の 3 ツールと、所有者がノートブックで関数を評価する使い方だけで、RoutineWork パレット (seriesview.wl:1204-1262) にも claudecode.wl にも入っていない。

---

## 5. PrivacyLevel・AccessLevel・暗号化

- 取り込んだメールの既定は PL 0.85、個人あての下限は 0.6 (maildb.wl:59-60)。`iSVApplyDerived` (maildb.wl:2709-2744) は、ローカル LLM の推定 PL に、受信者から決まる下限を Max で当てる。`DerivedSource` は "LocalLLM+Structured"。
- 概要 (Summary) はローカル LLM が作り、`Derived` と索引行の両方に入る。索引行は PL つき (maildb.wl:916-929)。
- PL が無い・数でないものは 1.0 として扱う (fail-safe)。同じ決まりが maildb (:933-934 は 0.5 以上で機密)、mailagenda (:402-404)、mailbrowse (:166-168)、mcp (`iSVMailRowToResult`)、横断の provider (:1604-1648) にある。
- 本文は `SourceVaultEncryptedPut` で暗号化した inline record (maildb.wl:223-231)。ヘッダは既定で平文 + token、`EncryptHeaders -> True` で暗号化。索引 `.svmailidx` は件名・差出人・概要を平文で持つ (BinarySerialize)。
- `SourceVault_atrest.wl` (保存時の暗号化) とメールの保管先のつながりは、Grep では見つからなかった (maildb.wl の中の `AtRest|atrest` は 0 件)。メールの索引を at-rest の対象にする決まりは未確認。
- 構造化の release gate: `SourceVaultMailSnapshotReleaseSource` (mailstructure.wl:387-401)、ReleaseContext は `mailstruct-local` と `mailstruct-cloud` (`SourceVaultMailStructEnsureReleaseContexts` :377-383)。本文の復号は Permit のあとだけ (:407-441)。
- PrivacyScope `<|ReleaseContext, MaxPrivacyLevel, DenyTags|>` ごとに語彙と指紋を分ける。指紋は scope で塩を変える (`"svqfp:v1:" <> ReleaseContext`、mailstructure.wl:499-538)。引用の原文は保存しない。
- 継承: 辺の PL は両端の Max、Tags は Union (mailstructure.wl:669-681)。session の chunk も PL = Max、Tags = Union (:899-927)。語は SupportPrivacyMax を持つ (:316-343)。
- CloudSafe: PL が 0.99 を超えるか DenyTags を含む session は `Released -> False` (mailstructure.wl:1099-1119)。mailsuggest の cloud の DenyTags は `{"NoCloudLLM", "NoPublicExport", "PrivateML", "ThirdPartyContent"}` (mailsuggest.wl:64)。
- mailbrowse のキャッシュは復号した本文を含むので、`SourceVaultSealPayload` で封印できたときだけ書く。平文では書かない (mailbrowse.wl:223-227, :308-323)。置き場は Dropbox に同期しない `%LOCALAPPDATA%/SourceVault/mailbrowse-cache` (:277-285)。
- 透かし: 検索の結果に `iSVMDNotePrivacyOf` (maildb.wl:977-979, :1370-1433)。core に View のラッパを付けない (:996-998)。
- 表示: mailbrowse の本文セルは PL が 0.5 を超えると機密セル (TaggingRules に privacyLevel / confidential、mailbrowse.wl:640-650)。
- AccessLevel: ノートの `MailRecordId` は AccessLevel 1.0 でだけ読める (NBAccess.wl:1736、series.wl:1292)。関連ファイルの書き込みは 0.7 (series.wl:3641)。メールの層そのものに AccessLevel ごとの索引は無い (mailstructure / mailbrowse / mailsuggest / mailagenda / crosslink の `AccessLevel` は 0 件)。上限は呼び出しごとの `MaxPrivacyLevel` で掛ける (series 21 件、mailagenda 4 件、mailstructure 8 件)。
- 台帳は ID と状態だけ (series.wl:435-509)。`agenda.json` も RecordId だけ (mailagenda.wl:37-41)。
- 主体: 所有者の操作と、モデルが呼べる操作を分ける (`$iSVSRModelActions` series.wl:1963、文書 15:163-173 の 15 個の承認 head と `$SourceVaultPrincipal`)。

---

## 6. the KG に再利用できる部品

### 6.1 そのまま使えるもの

1. **RecordId** (`svmail-…`): 鍵に依存せず、再取り込みで変わらない。the KG のメールのノードの ID にできる。
2. **`.svmailidx` の索引行**: 件名・概要・PL・AccessTags・ShardKey を本文なしで読める。メール単位のノードの属性はこれで足りる。約 3.2 万行を 2.5 秒。
3. **`MailRecordId` のリンク**: ノート・todo・予定の項目 → メール。the KG の決定的な辺の最初の供給元になる。読み手は `NBAccess`NBOnWorkTasks` と `iSVMARecordIdFromNotebook` (評価しない読み方)。
4. **`agenda.json` と台帳**: メール → ノート / todo、所有者の判断。逆向きの辺の材料。
5. **MailRelationEdge のスキーマ**: 向き (引用する側 → される側)、EdgeKind、RelationRole、確信度、根拠 (EvidenceKey, MatchedSpanRefs)、PL = Max、Tags = Union、EdgeId は根拠を含めて決定的。the KG のグラフをまたぐ辺の型のひな形になる。
6. **両方向の索引** `EdgesFrom` / `EdgesTo` (mailbrowse.wl:199-201): 引用・被引用を両側から引く作り。
7. **RelationRole による「続き」と「参照」の分離**と、参照を併合せずに `CrossSessionReferences` に残す作り。
8. **系列の規則** (4.3): 核 = 所有者の判断、提案 = リンク、直接だけ、上限つき、連鎖なし、決定的なリンクを優先。
9. **追記だけの台帳に所有者の判断だけを保存し、構造は毎回計算する**作り (機械ごとのファイルで Dropbox の競合を避ける)。
10. **crosslink の provider の登録簿** (`SourceVaultRegisterCrossLinkProvider`): 行の形 `<|Kind, Id, MBox, URI, Title, Snippet, Score, Provider|>`、anchor → プロファイル → 検索 → RRF → boost。スライドの KG・ノートブック・論文を provider として足せる。クリックを event log に記録して次の順位に戻す仕組みもある (crosslink.wl:11-23)。
11. **`$SourceVaultSummaryProviders` の共通スキーマ** (maildb.wl:1604-1648): Kind / Id / URI / Title / Summary / Date / PrivacyLevel。
12. **PrivacyScope ごとに語彙・指紋・索引を分ける考え方**と、封印したキャッシュ (指紋 = シャードの大きさと mtime)。アクセスレベルごとに索引を複数持つ設計の先例。
13. **mailsuggest の corpus の形** (mailsuggest.wl:133-232): OOPS と maildb を同じ `<|SessionRows, MailByRef, RelationEdges, SearchFn, …|>` にそろえている。種類の違う元を 1 つの形で扱う先例。
14. **View の作り方**: Dynamic の外で計算して store に置く (seriesview.wl:50-105)、ボタンには小さな文字列だけ焼き込む (mailbrowse.wl:15-16, :658-666)、パレットは計算せずボタンで別の窓を開く (seriesview.wl:42-46)。
15. **`SourceVaultWorkPathResolve`**: 移動したファイルへのリンクを切らさない。

### 6.2 メールを the KG に載せる粒度の候補

| 粒度 | ノードの ID | 要る材料 | PL | 長所 | 要るもの |
|---|---|---|---|---|---|
| メール単位 | RecordId | 索引行だけ | 索引行の PL | 全期間をすぐ載せられる。速い。台帳・ノートのリンクとそのまま合う | URI を 1 つに決める。In-Reply-To の token を取り込み時に保存すればヘッダの辺が付く |
| 回 (作業項目) 単位 | WorkId (`wrk-<RecordId>`) | 索引行 + 台帳 | 回の中の Max | 所有者が実際に扱う単位。系列・業務・ノート・todo と結び付く。索引だけで全期間を計算できる | 回の分割の規則 (間隔) が変わると ID が変わりうる点の扱い |
| session 単位 | MailSessionId | 復号した本文 | Max | 引用でつながった議論のまとまり。検索の chunk と同じ | ID が範囲に依存する (8 章)。全期間の永続化と増分更新 |
| 段落単位 | SpanRef (`sv://mail/<rid>#p<n>`) | 復号した本文 + 段落分解 | メールの PL (高い) | topic や引用を細かく結べる | 永続の保管先、増分更新、段落番号の安定 (分解の規則が変わると番号がずれる)、PL ごとの索引 |
| 系列・業務 | SeriesId / BusinessId | 索引行 + 台帳 | 中の Max | ノード集合に名前と要約が付く = 超辺に当たる | 共通の「ノード集合」の型 |

進め方の案: まずメール単位と回の単位を索引だけで載せ、決定的な辺 (MailRecordId、台帳、agenda.json) を張る。段落の単位は、関心のある範囲 (開いているノートに結び付いたメールの回) についてだけ、その場で構造化して補助 View に出す。

---

## 7. the KG から見て欠けているもの

1. **永続のスレッド ID が無い**。スレッドは 4 か所で別々に件名から作られる (4.4)。In-Reply-To / References の token を取り込み時に保存していない。
2. **メールの URI が 2 系統** (`sv://record/svmail-…` と `sv://mail/svmail-…`)。さらに `sv://mail/<整数>` は OOPS のメール。直下の .wl の出現数: `sv://mail/` = crosslink 1、knowledgehome 10、mailbrowse 2、mailstructure 2、mailsuggest 8、mining 5、oopsseed 4。`sv://record/` = SourceVault.wl 1、llmlog 4、maildb 2、mcp 3、todo 2。
3. **構造化の結果を全期間で持つ保管先が無い**。MCP はメモリだけ・固定の月・最大 200 通、mailbrowse は (mbox, 期間) ごとの封印キャッシュ、mailsuggest はメモリだけ・最大 400 通。月をまたぐ引用の辺は、範囲に両方の月が入っているときにしか付かない。
4. **増分更新が無い**。仕様 §6e の `SourceVaultMiningProjection`・`DirtyMailRefs` は直下の .wl に 0 件。新着のたびに範囲を作り直す。
5. **グラフをまたぐ辺が無い**。メール ↔ スライドの KG、メール ↔ 論文・翻訳ノート、メール ↔ 計算ノートの辺を保存する場所が無い。crosslink はその場の類似検索で、結果を辺として残さない。
6. **超辺 (ノード集合) の共通の型が無い**。系列・業務・session・回・関連ファイルのグループは、どれも実質はノード集合に名前や状態を付けたものだが、型も保存の仕方も別々。
7. **逆引きの索引が無い**。ノート → メールは状態セルにあるが、メール → ノートは `agenda.json` (作ったときの記録) と、$onWork を毎回走査する方法 (120 秒キャッシュ) だけ。
8. **層 B と層 C が結ばれていない** (文書 15:1121)。ノートの対応づけを確かめる画面も無い (文書 15:1120)。
9. **topic の ID が経路ごとに違う**。ownerslug が MCP は `mcp`、mailbrowse は mbox 名、mailsuggest は `mailsuggest` (mailstructure.wl:252, :327, :1020、mailbrowse.wl:389、mailsuggest.wl:194)。ハッシュの部分は同じ。スライドの KG の用語や OOPS の辞書との対応づけも無い。
10. **関心の推定 (現在地) が無い**。開いているノートブックの集合・時刻とメールの結び付きは、ノートの `MailRecordId` の 1 本だけ。`$SourceVaultMailAgendaEventSink` は空いたまま。
11. **補助 View が無い**。mailbrowse / crosslink の View は別の窓に Grid を出すだけで、フォーカス中のノートに付く形でも、検索欄や LLM のチャット欄を持つ形でもない。パレットにも入っていない。
12. **AccessLevel ごとの索引が無い**。上限は呼び出しごとに掛ける。
13. **仕様にあって実装に無いもの**: `Persist` (仕様 §4.5)、TemplateReuse の判定 (`iSVMSRelationRole` は生成しない)、EdgeKind の ParticipantContinuation / EventReuse / ExternalCitation、`SourceVaultMailStructureSearchView` (0 件。似た名前の `SourceVaultAppendGraphAnnotation` と ContextSubgraph は `SourceVault_searchview.wl` にある)、HMAC の鍵の管理 (仕様 §13)。
14. **人 (差出人・宛先) のノード**: スナップショットに AddressBookRefs (FromContact, FromIdentifier ほか) があり、mailsuggest が identity 層 (`ent-` / `idf-`) を引くが、メールのグラフの中に人のノードは無い。

---

## 8. 罠 (実装のときに踏みやすいもの)

1. `SourceVault_mailgraph.wl` は Microsoft Graph の取得 provider。「メールのグラフ」の実装ではない。
2. `SourceVault_series.wl` と `SourceVault_seriesview.wl` は生成物。UTF-8 の下書き (`test codes/_series_drafts/…_draft.wl`) を直して `to_ascii_wl.py` で変換する。直下のファイルを直すと次の変換で消える (series.wl:1-18、seriesview.wl:12-14)。
3. maildb.wl / series.wl / seriesview.wl の日本語は `\:XXXX`。日本語で Grep して 0 件でも「無い」とは言えない。
4. maildb.wl は 1 ファイルに複数の BeginPackage。あとの節で usage を宣言する関数は `SourceVault`` で修飾する (maildb.wl:1680-1685)。mailbrowse / crosslink も、あとから読み込まれるシンボルは完全修飾 (mailbrowse.wl:28-31、crosslink.wl:33-35)。裸で書くと私的文脈に孤児のシンボルができる。
5. MailSessionId は GraphId (ノード集合のハッシュ) に依存する。範囲に 1 通足すと、すべての session の ID が変わる (mailstructure.wl:763, :793)。the KG のノードの ID にそのままは使えない。
6. 指紋のハッシュは `Hash` の Expression 値。WL の版で値が変わりうるので、保存して別の版と照らす用途には使えない (mailstructure.wl:499-507)。SHA256 に戻すと遅い。
7. `SourceVaultMailSnapshotList` はカーネルに載っている全シャードを返す。ほかの機能が先に読んだ月のメールが混ざるので、範囲の月で絞り直す (mailbrowse.wl:246-258, :374-382)。
8. 構造化の結果 (`Records`) は復号した本文を含む。封印せずに書かない。Dropbox に置かない。
9. サービスの要求の経路で構造化を走らせない (`$SourceVaultMailStructDeferBuild`)。200 通で 128 秒かかった実績がある。
10. View の Dynamic の中で一覧を計算しない。数秒で切られて `$Aborted` になる (seriesview.wl:50-57)。
11. ボタンに行の連想や Module のシンボルを焼き込まない。小さな文字列だけ (mailbrowse.wl:15-16, :658)。ノートに残すボタンは `ButtonNotebook[]` でその場で解決する (mailagenda.wl:576-588)。
12. FE に触る裏のタスクは CallFrontEnd の途中を避ける (`iSVMDWhenFEFree` maildb.wl:941-946)。
13. `Check` で囲むと、関係のないメッセージが出ただけで失敗扱いになる。型で判定する (mailsuggest.wl:181-185、mailagenda.wl:716-725)。
14. `Symbol["Ctx`name"]` を直接書くと、一度評価されずに戻ったあとずっと評価されない (WL 15)。`Symbol[Identity[...]]` と書く (mailagenda.wl:597)。
15. Dropbox の競合コピーを月のファイルとして読まない (`iSVMDStoreFileQ`)。JSON は一時ファイルに書いて置き換える。開いたままのストリームは先に閉じる (mailagenda.wl:245-263)。
16. mbox の名前がコードに直書きされている箇所がある: `$svMailStructMCPScope = {"univ", "202606"}` (mailstructure.wl:994)、`$SourceVaultMailBrowseDefaultMBox = "univ"` (mailbrowse.wl:136)。既定のメールボックスは `$SourceVaultMailDefaultMBox` から取る決まり (2026-12-15) と合っていない。
17. `$SourceVaultMailAgendaAddresseePatterns` の既定値に所有者の姓がソースに直書きされている (mailagenda.wl:133-134)。the KG の側で同じことをしない (設定ファイルから読む)。
18. crosslink は `SourceVault`MailStructPrivate`$svMSTopicStoplist` を直接読む (crosslink.wl:132)。私的文脈への依存で、mailstructure が未読込だと空になる。
19. BM25 は無関係な問い合わせにも弱い一致を返す。`MinScore` (Max[2.0, 0.4 × 最高]) で落としている (mailbrowse.wl:468-470、crosslink.wl:65-66)。
20. 日付の比較は粒度をそろえる (時刻つきと日だけを比べると比較できずに式のまま残る、mailsuggest.wl:110-114)。
21. 類似でまとめるときに連結成分を使わない (4.3)。同じ失敗が 2026-11-16 に起きている。

---

## 9. 未確認の点と次に確かめること

読んでいないもの:

- `SourceVault_series.wl` の 800-930、1075-1255、1420-3839 (Grep で拾った行だけ)。業務の木の計算、`SourceVaultSeriesRelatedFiles` の探し方の細部。
- `SourceVault_seriesview.wl` の 110-1150 (一覧の描き方、検索のボタン `$iSVSPSearch`)。
- `SourceVault_maildb.wl` の IMAP の節と UI の節の大部分、`SourceVault_mailfeedback.wl` (1677 行)。
- `SourceVault_mailsuggest.wl` の 470-692 (スレッドの窓)、`SourceVault_crosslink.wl` の 240-330 と 352-573。
- 設計文書: `sourcevault_routine_mail_agenda_spec_v0_1.md`、`sourcevault_mail_web_extension_implementation_overview.md`、`sourcevault_self_organizing_mining_identity_tag_spec_v0_1.md`、`sourcevault_mining_narrowing_vs_fulltext_proposal_v0_1.md`、`ドキュメント/sourcevault_mailstruct_build_offpath_spec_v0_1.md`。
- `SourceVault_info/docs/api_mail*.md`・`api_series*.md` (API 文書。ソースと食い違うかは見ていない)。

確かめていないこと:

1. `interaction.json` のスキーマの全部。
2. 月の形でない `.svmail` 3 個が何か (`unknown` か、競合コピーか)。
3. `%LOCALAPPDATA%/SourceVault/series` の 2 個が埋め込みとラベルの保存ファイルかどうか、何件入っているか。
4. mailbrowse のキャッシュ 18 個がどの期間のものか、いつ作られたか (最近も使われているか)。
5. メールの索引 `.svmailidx` を保存時の暗号化の対象にする決まりがあるか (文書 16・`SourceVault_atrest.wl` の側。別の調査の領域)。
6. oopsseed の段落の primitive (`SourceVaultParseMailParagraphs`、`SourceVaultAssignParagraphTopics`) の段落番号が、同じ本文に対して安定か。
7. mining 層 (`SourceVault_mining.wl`) の TagAssertion / ObjectSignals が `sv://mail/<RecordId>` をどれだけ実データで持っているか。
8. 全期間 (約 3.2 万通) を構造化したときの時間とメモリ。200 通で 128 秒 (ハッシュを替える前) という数字しか無い。
9. Graph の取得に替えたあとも In-Reply-To / References が取れるか (mailgraph.wl:484-494 は rawheader を返すが、token にして保存する処理は無い)。

次に確かめるとよいこと:

- 取り込みの 1 か所 (`iSVMDMakeSnapshot` の近く、maildb.wl:242-315) で InReplyToToken / ReferencesTokens を保存できるか、既存のスナップショットへさかのぼって付けられるか (RawMIME が残っているか)。
- 回 (WorkId) と session (MailSessionId) を、同じメールの集合について突き合わせ、どれだけ一致するか。
- メールの URI を 1 つに決めたとき、直す箇所の一覧 (7 章の 2 の出現数が出発点)。
