# 調査メモ: SlideWorkflow の KG 連携・表示窓・パレット・プロジェクト一覧

- 調査日: 2026-12-26 (読み取りだけ。カーネルは起動していない。実データの本文は読んでいない)
- 対象 (正本は MyPackages 直下の .wl):
  - `SlideWorkflow.wl` (21622 行、約 2.0 MB、12-25 更新)
  - `SourceVault_slideproject.wl` (1344 行、12-25 追加)
  - `SourceVault_slidedeck.wl` (664 行)
  - `SourceVault_papernb.wl` (679 行)
  - `SourceVault_seriesview.wl` (RoutineWork パレットの部分)
  - `SourceVault.wl` (`SourceVaultSources` / `SourceVaultSourcesView` の部分)
  - `SourceVault_knowledgegraph.wl` (310 KB。SlideWorkflow から呼ぶつなぎ目だけ。KG 層の本体は別の担当の領域)
- 行番号は 12-26 時点のもの。`.wl` の日本語は `\:XXXX` で書かれているので、Grep は識別子か `\:XXXX` の形で行う。

---

## 1. 概要

### 1.1 全体の形

SlideWorkflow は「KG の計算をしない」。KG の計算と保存は `SourceVault_knowledgegraph.wl` にあり、SlideWorkflow は
(1) デッキの Story セルを読む、(2) LLM に委ねる、(3) 図などの資産を実体にする、(4) デッキへ適用する、の 4 つだけを受け持つ
(SlideWorkflow.wl:12886-12892、設計文書 `SlideWorkflow_info/design/slide_knowledge_graph_spec_v0_1.md`)。

登場する「もの」と置き場は 6 種類ある。それぞれ別の登録簿・別の ID を持ち、たがいを結ぶ表は無い。

| もの | 正本 | 登録簿・索引 | ID |
|---|---|---|---|
| スライドノート (デッキ) | ノートのファイル ($onWork など) | `SourceVault_slideproject.wl` の索引 (PC ごと) | `sln-<8hex>` (ヘッダの NotebookId) |
| プロジェクト | 無い (版の集まりを索引から組む) | 同上 | `slp-<8hex>` か `dir:<フォルダ鍵>` |
| 発表 (配信用の mp4 と原稿) | `slidedecks/registry.json` | `SourceVault_slidedeck.wl` | 正規化した題名 (64 字まで)、`sv://slidetalk/<id>` |
| 翻訳ノート | `papernb/<題名>_<SourceId>.nb` | `papernb/registry.json` | 元ソースの SourceId + 言語 |
| 計算ノート | ノートのファイル | `computenb/registry.json` | `cnb-<8hex>`、`sv://computenb/<Id>` |
| KG | `knowledgegraph/graphs/<gid>.json` | ファイルの一覧 (`SourceVaultKGList`) | GraphId (Story セルの `Graph:`、無ければ題名から) |

### 1.2 受け持ちの 6 つの問いへの短い答え

1. **「プロジェクト」とは**: 同じ `SlideProject` ID (無ければ同じフォルダ) を持つスライドノートの版の集まりと、その `Sources` (元の論文の参照) の和集合。索引の 1 件はノート 1 つで、プロジェクトの行は表示のときに `GroupBy` で組む (slideproject.wl:522-532)。**翻訳ノート・補足資料・計算ノート・KG は索引のレコードに入っていない**。翻訳ノートは Sources から papernb の登録簿を引く。KG はデッキの Story セル、計算ノートはデッキの References の `[COMPUTE]` 行にしか書かれていない。
2. **「論文資料検索」**: この文字列は 0 件。実体は RoutineWork パレットの「検索」の節の「論文・資料」ボタン (seriesview.wl:867) で、`SourceVaultSourcesView` を窓に出す。core は `SourceVaultSources` (取り込み済みソースの共通スキーマの行)。
3. **SlideGraphViewer**: `CreateDocument` + `iSWVizPanel` (DynamicModule)。KG 1 つ・デッキ 1 つに束縛。2.5 節と 6 節に骨格を書いた。
4. **デッキと KG の対応**: Story セルの `Graph:` (無ければ題名からの既定 Id) と、題目セルの CellTags `KGNode:<id>` / `KGSync:<id>`。**TaggingRules に GraphId は無い**。開いているノートからの特定は `SlideGraphSpec[nb]["Graph"]`。
5. **別デッキの再利用**: ある (SlideDeckFigure、資産 DeckSlide、SlideGraphReuse、SlideGraphSurvey、SlideGraphSubgraph、SlideGraphRelated、共有 background 層、計算ノートの Links)。ただしどれも写し・合成・候補で、KG をまたぐ辺の台帳は無い。4 節と 7 節。
6. **パレットにボタンを足す決まり**: `iSWButton` 系は `HoldRest`、Tooltip は静的、処理は `iSWHoldFE` で包む。8 節。

### 1.3 規模 (個数と大きさだけ。中身は読んでいない)

- KG: `udb/sourcevault/knowledgegraph/graphs/` に .json が 30、`graphs/history/` に 336、`background/` に 565。いちばん大きい KG は約 970 KB。
- 翻訳ノート: `udb/sourcevault/papernb/` に .nb が 184。
- 計算ノート: `udb/sourcevault/computenb/` はファイル 1 つ (登録簿だけ)。
- 発表: `udb/sourcevault/slidedecks/talks/` に .json 15、.md 14。
- スライドの索引: `%LOCALAPPDATA%/SourceVault/slideproject/` の `index.json` 約 28 KB、`seen.wxf` 約 199 KB。

---

## 2. データモデル

### 2.1 ノートのヘッダ (スライドノートの正本)

先頭の `NotebookStatus` セル (連想を文字列にしたもの)。slideproject が読むキー (slideproject.wl:198-221):

`Keywords` / `NotebookId` (`sln-<8hex>`) / `SlideProject` (`slp-<8hex>`) / `Sources` / `Variant` / `Audience` / `Slides` / `Minutes` / `Language` / `Status` / `Deadline` / `Eventdate` / `NextReview` / `Title` / `Materials`

- 新しい ID は `iSWNewNotebookId[]` = "sln-" + 8hex。写したファイルは `iSWFileRenewId` で付け直す (SlideWorkflow.wl:1975-2010。別の版を作る 18742 で呼ぶ)。
- デッキ作成時の既定 `$SlideDeckKeywords = {"SlideWorkflow","Slides"}` (同 1975-2010)。slideproject は `Keywords` に "SlideWorkflow" があれば Tier "Project"、古い目印 "Slides" だけなら Tier "Slides" と見る (slideproject.wl:33-41)。
- 読み方は `NBFileHeaderPeek` (NBAccess.wl:1693-1709、実装 15279-)。ファイルの先頭 256 KB から最初の `NotebookStatus` セルだけを切り出し、`HoldComplete` のまま調べる。何も評価しない。

### 2.2 スライドノートの索引 (slideproject)

保存先は **この PC の中だけ**: `<LOCALAPPDATA>/SourceVault/slideproject/index.json` と `seen.wxf` (slideproject.wl:1-29)。題名に非公開ノートのものが入るので Dropbox に置かない。正本はノートのヘッダで、索引は作り直せる控え。

`index.json` = `<|"Version"->1, "UpdatedAtUTC", "Notebooks"-><|鍵->件|>|>` (同 169-173)。鍵は `"$onWork/…"` の形のパス。

索引の 1 件 (`iSPRead`、同 198-221):

```
MTime, Size, Tier ("Project"|"Slides"), NotebookId, SlideProject, Title, Keywords, Status,
Deadline, Eventdate, NextReview, Sources (正準化した参照のリスト), Variant, Audience,
Slides, Minutes, Language, SlideCount (SlideShowNavigationBar の数から終端を引く),
PL, CloudPublishable
+ 引き継ぎ: Kept, SummaryOf
+ リンク切れ: MissingSince, Why ("HeaderLost"|"FileMissing")
```

表示用の行 (`iSPRow`、同 440-449):

```
NotebookId, ProjectId (SlideProject か "dir:"<>フォルダ), Title, Variant, Audience,
Slides (=SlideCount), PlannedSlides, Minutes, Language, Sources, Keywords, Status,
Deadline, Eventdate, NextReview, Modified, Notebook (絶対パス), Path (鍵), Folder,
Missing, Tier, PrivacyLevel
```

`iSPFullRow` はこれに `Summary`, `SummarySource` ("Abstract"|"Generated"|"Marked"|""), `SummaryDate` を足す (同 476-480)。

プロジェクトの行 (`iSPGroupProjects`、同 522-532):

```
ProjectId, Title (版の題名の共通部分), Summary, SummarySource,
Notebooks (版の行 + "Label"), Sources (全版の和集合), Status, Eventdate, Deadline,
Modified, Folder, PrivacyLevel
```

並びは 未了 (日付の近い順、日付無しは新しい順) のあとに 済 (done/pass)。

**リンクの持ち方**:
- ノート → 論文: ヘッダの `Sources` (参照の文字列のリスト)。
- 論文 → ノート: `iSPRefMap` (同 539-544) が索引から `Sources` の参照ごとに鍵のリストを組む (キャッシュ)。公開の入口は `SourceVaultSlideNotebooksFor[ref]` (同 546)。
- ノート → プロジェクト: ヘッダの `SlideProject`。
- プロジェクト → フォルダの中身: 持っていない。フォルダを開くボタンと、`<名前>_作成指示.md` を探す `iSPInstructionFile` (同 726-734) だけ。

プロジェクトのフォルダに置かれるもの (作成指示の雛形 `Claude Directives/skills/slide-notebook-from-papers/instructions-template.md` による): スライドノート、`<名前>_作成指示.md`、`refs/` (参考文献)。指示書は「計算ノートを作り、知識グラフを作る」と書くが、KG は `knowledgegraph/graphs/` に、計算ノートは `computenb` の登録簿に入り、索引はどちらも記録しない。

### 2.3 デッキの中身 (メタセル・CellTags・TaggingRules)

デッキは `SlideShowNavigationBar` (CellTags `SlideShowHeader`) で区切り、題目は Subsection (SlideWorkflow.wl:1-46)。

メタセルのスタイル (`iSWInsertMeta` の呼び出しから。12 種類): `SlideStory`, `References`, `Directive`, `SlideAdjust`, `SlideQA`, `SlidePoster`, `SlideReading`, `SlideTalk`, `SlideVideoTalk`, `Bibliography`, `Dictionary`, `Note`。ほかに `SlidePrompt`, `SlidePosterTalk`。

**Story セル** (`SlideStory`、同 12920-12991): `Key: value` の行。同じキーは先勝ち (`iSWParseStoryText` 12939-12949)。キーの別名表 `$iSWStoryKeyMap`: Graph (graph/kg/グラフ)、Audience、Slides、Minutes、Seconds、Language、Strategy、Story、Title、Source、Survey、Parent、Focus、Include、Exclude、Root、Subtree。`SlideGraphSpec[src]` (12979-12991) が Story と Directive (Title/Language/SecondsPerSlide/Subtitle) をまとめて返す。**`Graph` が空なら `iSWKGDefaultGraphId[Title]`** (12966-12970: NFKC・小文字・英数字だけ 40 字、空なら "deck")。

**References セル** (同 4221-4286): 1 行 1 文献 `[key] locator | メモ`、`#` はコメント。`iSWParseReferences` (4250-4260) の行は `<|"Key","Locator","Note","Kind"|>` と、登録済みの和訳ノートがあれば `"Notebook"`。`iSWRefKind` (4239-4248) の種類は Eagle / Compute / SourceVault (`sv://`, `src-`) / arXiv / Web / Notebook (.nb) / PDF / File。計算ノートは `[COMPUTE] sv://computenb/<Id>` の行。

**CellTags**:

| タグ | 意味 | 場所 |
|---|---|---|
| `KGNode:<id>` | KG から生成した枚の題目セル | `iSubsectionTags` 1926-1928、`$iSWKGNodeTagPrefix` 16320- |
| `KGSync:<id>` | 展開した枚・手で作った枚 (生成の置き換えの対象外) | `$iSWSyncTagPrefix` 16550-16559 |
| `SWSlide:<Id>` | KG ノードの無い注釈付きリストの枚 | 1022-1072 |
| `CNU:<unit>` | 計算ノートの単位 (KG ノードになる) | usage 300-307 |
| `SlideAbstract` | 発表概要のセル | slideproject.wl:451-479, 1064-1080 |
| `SlideShowHeader` / `SlideDeckEnd` | 枚の区切り / 終端 | 1-46 |
| `Expected:<秒>` / `Top` | 枚の想定秒数 / 先頭 | 1926-1928 |

**TaggingRules** のキー (SlideWorkflow.wl の集計): `SWSavedToolbars`, `SWSavedDockedCells`, `SWSyncUndo`, `SWSyncNodes`, `SWSyncHashes`, `SWSyncTime`, `SWOrigText`, `SWOrigContent`, `SWVideoEdition`, `SWTransContent`, `SWTalkView`, `SWTalkMeta`, `SWTalkLang`, `SWTalkKind`, `SWSlideView`, `SWRendition`, `SourceVault` (CloudPublishable。11850、12268)。**GraphId を持つキーは無い**。

### 2.4 KG (SlideWorkflow から見える範囲)

- 保存先: `SourceVaultCoreRoot[]/knowledgegraph` (knowledgegraph.wl:156-163)。`SourceVaultCoreRoot[]` は `$SourceVaultCoreRoot` か `$SourceVaultRoots["PrivateVault"]` (core.wl:400-413)。KG は `graphs/<slug>.json`、上書き前の版は `graphs/history/<slug>-<時刻>.json` に写す (knowledgegraph.wl:571-590)。共有の周辺知識は `background/bg-<slug>.json` (同 2464-2465)。
- KG の最上位のキー (SlideWorkflow が書くもの): `GraphId`, `Title`, `Language`, `Kind` ("Paper"|"Subgraph"|"Notebook" など), `Root`, `Sources`, `Nodes`, `Edges`, `PrivacyLevel`, `Seed`, `Links`, `Related`, `RelatedQueries`, `RelatedWeb`, `RelatedAtUTC`, `Members` (合成したとき)、`Parent` (部分 KG)、`UpdatedAtUTC`。
- `Sources` の行: 和訳ノートからの種は `<|"Key","Locator" (ノートのパス),"Kind"->"Notebook","Reference" (元の文献 locator)|>` (SlideWorkflow.wl:14309-14310)。既存のデッキからは `<|"Key"->"deck","Locator"->path,"Kind"->"SlideDeck","Note"|>` (同 20329)。シナリオからは `<|"Key"->"scenario","Kind"->"Scenario"|>` (同 17481)。
- 辺のレコード: `{From, To, EdgeKind, Weight, EvidenceRefs}` と `Order` / `OrderKind` / `Confidence` (knowledgegraph.wl:22-25。oopsseed の TopicItemGraph と同じ形)。SlideGraphLink が足す辺には `"Origin"->"Link"`, `"Note"` が付く。
- 辺の種類 (SlideWorkflow が使うもの): Contains, Precedes, LeadsTo, Derives, Motivates, Prerequisite, Supports, Explains, Contrasts, RelatedTo, Cites。ノードの種類は 13 (Claim / Concept / Definition / Method / Experiment / Result / Equation / Figure / Question / Conclusion / Background / Section / Survey。同 46)。
- ノードの層 `Layer`: Paper / Background / Related / Shared (合成で共有になった周辺知識)。
- ノードの出所: `"Source"` (`<|"Ref"|>`、`<|"Kind"->"Slides","Slides"->{枚},"Figures","Code"|>` など)、取り込んだノードは `"Origin"-><|Graph, Id|>`、周辺知識は `"BackgroundRef"->"bg:<slug>"`。
- 部分 KG (v1.60、knowledgegraph.wl:616-625): `Kind "Subgraph"` と `"Parent"->母体の Id`。持つのは Selection (母体のノード Id)、自分のノードと辺、Overlay (母体のノードごとの上書き)、Toc、Narrative、Title、Description。読むときに母体から組み立て、保存のときに知識は母体へ・見せ方はここへ分ける。

ノードと辺の完全なスキーマは未確認 (KG 層の担当の領域)。

### 2.5 表示窓の状態 (SlideGraphViewer)

`iSWVizPanel[gid, deck]` (SlideWorkflow.wl:17948-18009) の DynamicModule の変数:

```
view = "Story"; groups = {"Order","Prerequisite","Support"};
layers = {"Paper","Background","Related"}; labels = Automatic; planQ;
sel = None; radius = 1; rev = 0; query = ""; msg = ""
```

キャッシュはカーネル側: `$iSWVizCache[gid] = <|"Stamp","KG"|>` (ファイルの日付と大きさ `iSWVizStamp`)、`$iSWVizPlanCache` (同 17775-)。

### 2.6 発表の登録簿 (slidedeck)

`SourceVaultCoreRoot[]/slidedecks/registry.json` (`<|"Version"->1,"UpdatedAtUTC","Entries"|>`)、`talks/<id>.json`、`talks/<id>.md`、`talks/<id>_poster.json` (slidedeck.wl:1-27)。

エントリ (同 317-337, 433-454):

```
Title, SlideURL, PosterURL, Id (既定 = 正規化した題名 64 字), Aliases, DeckFile,
SecondsPerSlide (25.), StartSlide, EndSlide, SlideCount, NarrationInstructions,
Event, Author, Date, PrivacyLevel, UpdatedAtUTC, TalkFile, TalkJSON,
TalkURI ("sv://slidetalk/"<>id), PosterTalkJSON, PosterTalkURI, MultiLangURL, MultiLangTracks
```

再登録のときの前回の特定は Id > DeckFile > SlideURL。**GraphId も NotebookId (sln-) も持たない** (DeckFile の絶対パスだけ)。

### 2.7 翻訳ノートと計算ノートの登録簿 (papernb)

翻訳ノート: `<CoreRoot>/papernb/registry.json` と `<題名>_<SourceId>.nb` (papernb.wl:1-31)。登録は (ソース, TargetLanguage) ごとに 1 件。エントリ (同 303-318):

```
SourceId, URI, File, Title, PrivacyLevel, CloudPublishable, TargetLanguage,
SourceLanguage, Translated, Format (pdf/html/markdown/text), PDFSourceId, Status,
FailedPages, Pages, CreatedAtUTC, UpdatedAtUTC  (+ 読み出し時 "Notebook" 絶対パス)
```

計算ノート: `<CoreRoot>/computenb/registry.json` (同 520-636)。エントリ (同 608-614):

```
Id (cnb-<8hex>), URI (sv://computenb/<Id>), File, Title, Sources ({<|"Key","Ref"|>..}),
PrivacyLevel (素材の最大), CloudPublishable, Language, Units, Graph (ノートの KG、既定は Id),
Status, CreatedAtUTC, UpdatedAtUTC
```

計算ノートは自分の KG を持つ (GraphId = Id、Kind Notebook)。セルの単位 `CNU:<unit>` がノードになる。単位が持つ `Nodes` / `Links` は KG のノード Id で、別の KG のノードは `"<GraphId>#<Id>"` と書く (SlideWorkflow.wl usage 300-307)。

### 2.8 取り込み済みソースの行 (論文・資料の検索)

`iSVSourceRowOf` (SourceVault.wl:3849-3892):

```
Kind, Id (SourceId), URI (正準の snapshot URI), Title, Authors, Published, Summary,
URL, File (ContentHash から現 PC の raw パスを再計算), Date (CreatedAt),
PrivacyLevel (欠落は 1.0)
```

### 2.9 ID と参照の書き方の一覧

| 書き方 | 指すもの | 定義 |
|---|---|---|
| `sln-<8hex>` | スライドノート | SlideWorkflow.wl:1975-2010 |
| `slp-<8hex>` / `dir:<鍵>` | プロジェクト | slideproject.wl:440-449 |
| `"$onWork/…"` | 索引の鍵 (PC によらないパス) | slideproject.wl:1-29 |
| `src-…` / `sv://snapshot/…` | 取り込み済みソース | SourceVault.wl:3849-3892 |
| `sv://object/eagle-<id>` / `eagle:<id>` | Eagle の項目 | papernb.wl:148-168 |
| `arxiv:<id>` | arXiv | SlideWorkflow.wl:4239-4248 |
| `cnb-<8hex>` / `sv://computenb/<Id>` | 計算ノート | SlideWorkflow.wl:1417-1418 |
| `sv://slidetalk/<id>` (`/poster`) | 発表原稿 | slidedeck.wl:433-454 |
| GraphId | KG | SlideWorkflow.wl:12966-12991 |
| `<GraphId>#<NodeId>` | 別 KG のノード | usage 300-307、knowledgegraph.wl:1510-1514 |
| `<gid>/<id>` | 合成した KG の中のノード | knowledgegraph.wl:2393 |
| `bg:<slug>` | 共有の周辺知識 | knowledgegraph.wl:26-27, 2464-2500 |

---

## 3. 公開 API

### 3.1 SourceVault_slideproject.wl (usage 42-62)

| 関数 | 定義行 | 一言 |
|---|---|---|
| `SourceVaultSlideProjectScan[]` | 231 | 走査して索引を更新。戻り値は件数だけ。前と同じ日付・大きさは読まない |
| `SourceVaultSlideNotebooks[query, opts]` | 492 | ノート単位の行 (core) |
| `SourceVaultSlideProjects[query, opts]` | 533 | プロジェクト単位の行 (core) |
| `SourceVaultSlideProjectsView[query, opts]` | 826 | 一覧の View。Options (724): IncludeSlides, Rescan, Limit 60 |
| `SourceVaultSlideNotebooksFor[ref]` | 546 | 論文の参照 → その論文のスライドノート |
| `SourceVaultOpenSlideNotebook[key]` | 677 | 開く (開いていれば前へ) |
| `SourceVaultSlideNotebookCell[ref, opts]` | 708 | 他の一覧に置く欄 (「▶ スライドNB」「＋ スライドNB」、Compact は「ス」) |
| `SourceVaultMakeSlideNotebook[refs, opts]` | 1090-1178 | 骨組みのノートと指示書を作り、索引に入れて起動 |
| `SourceVaultSlideProjectLaunch[key]` | 1031 | 指示書を Claude Code で開く (`claude://code/new?q=…&folder=…` 1013) |
| `SourceVaultSlideProjectRegister[path, opts]` | 603, 610 | 既存のノートにヘッダを書いて登録 |
| `SourceVaultSlideProjectSummarize[...]` | 556, 560 | LLM のサマリー (LLM を使うのはここだけ) |
| `SourceVaultSlideProjectMissing[]` | 372 | リンク切れの一覧と候補 |
| `SourceVaultSlideProjectRelink[...]` | 408, 413, 884 | リンク切れを所有者が結び直す |

設定 (同 33-41, 67-81): `$SourceVaultSlideProjectRoot`, `$SourceVaultSlideProjectRoots` (既定 `{"$onWork","$offWork","$packageDirectory"}`), `$SourceVaultSlideProjectKeywords`, `$SourceVaultSlideProjectOldKeywords`, `$SourceVaultSlideProjectExclude`, `$SourceVaultSlideProjectMaxAge` (600 秒), `$SourceVaultSlideProjectDefaults`, `$SourceVaultSlideAudiences`, `$SourceVaultSlideReferenceDecks`。

### 3.2 SlideWorkflow.wl (KG・計算ノート・表示。usage 280-327, 363)

| 関数 | 行 | 一言 |
|---|---|---|
| `SlideGraphSpec[src]` | 12979 | Story と Directive から条件を読む。`"Graph"` が GraphId |
| `SlideGraphLoad[src]` | 13102-13119 | KG を読む。src は連想・.nb のパス・GraphId・NotebookObject・Notebook 式・File |
| `SlideGraphIngest[...]` | 13121-13150 | KG への唯一の書き込み口 (Merge、Link で共有 background へ) |
| `SlideGraphSeed` | usage 325、本体 14290-14322 付近 | 和訳ノートから決定的に第一次 KG (Contains / Precedes / Supports) |
| `SlideGraphLink` | 13344-13421 | 節どうしの辺を LLM 1 回で提案、検査して `kg["Links"]` に記録 |
| `SlideGraphSubgraph` | 13541-13597 | 母体 KG から発表ごとの部分 KG |
| `SlideGraphSurvey[ids, nbfile, opts]` | 14069-14083 | 複数 KG を合成して 1 つのデッキに |
| `SlideGraphView` / `SlideGraphShow` | 14086-14095 ほか | 表の View |
| `SlideGraphReuse[target, source, ids, opts]` | 16020-16033 | 別 KG のノードを写して取り込む |
| `SlideCompute*` (New/Open/Add/Finish/Graph/Register/List/Build) | 15827-16056 | 計算ノート |
| `SlideGraphRelated` | 17572-17628 | 関連研究の候補を集めて KG に保存 |
| `SlideGraphVisualize[src, opts]` | 17794- | 図 1 枚。Options: View, Focus, Radius, EdgeKinds, Layers, Labels, Plan, Selected, **OnClick**, Language, Legend, Hidden, MaxDegree, Strategy, Balance |
| `SlideGraphViewer[src]` | 18011-18026 | 表示窓 |
| `SlideGraphFromSlides` | 20230-20330 | 既存のデッキから KG を作り、題目セルに `KGSync:<id>` を付ける |
| `SlideGraphSync` | usage 317 | デッキの手直しを KG へ戻す |
| `SlideDeckFigure[src, n]` | 1375-1387 | 過去のデッキの n 枚目を画像で返す |
| `SlideInsertReferences` / `SlideInsertStory` | 4281-4286 / usage 282 | メタセルを入れる |
| `ShowSlidePalette[]` / `ShowSlideTalkPalette[]` | 12569-12758 / 12778-12884 | 作成 / 発表のパレット |

### 3.3 SourceVault_papernb.wl (usage 35-56)

翻訳ノート: `SourceVaultPaperNotebook[ref, "Language"->]` (248-251)、`SourceVaultPaperNotebookEntry` (229-230)、`SourceVaultRegisterPaperNotebook` (288-327)、`SourceVaultUnregisterPaperNotebook` (330-336)、`SourceVaultPaperNotebooks[]` (338)、`SourceVaultPaperNotebooksView[]` (341)、`SourceVaultSourcePrivacy[ref]` (170)、`SourceVaultMakePaperNotebook`、`SourceVaultRemakePaperNotebook`、`SourceVaultOpenPaperNotebook`。

計算ノート: `SourceVaultRegisterComputeNotebook` (592-621)、`SourceVaultComputeNotebookEntry` (562)、`SourceVaultComputeNotebook` (566)、`SourceVaultComputeNotebookPath` (569)、`SourceVaultComputeNotebooks[]` (628)、`SourceVaultComputeNotebooksView[]` (630)、`SourceVaultUnregisterComputeNotebook` (623)。

### 3.4 SourceVault_slidedeck.wl

`SourceVaultSlideDeckRegister` (389-466)、`SourceVaultSlideDeckUnregister` (468)、`SourceVaultSlideDeckRegistry[]` (313)、`SourceVaultSlideDeckLookup[query]` (478。呼び名 Aliases を優先する 2 段の照合)、`SourceVaultSlideDeckMatchScore` (230)、`SourceVaultSlideDeckTalk` (546)、`SourceVaultSlideDeckPosterTalk` (554)、`SourceVaultSlideDeckList[]` (620)、`SourceVaultSlideDeckPresentationSpec[query]` (624-648)。

### 3.5 論文・資料の検索 (SourceVault.wl と seriesview.wl)

- core: `SourceVaultSources[query, opts]` (usage 172-189、定義 4375-4383)。query は Title / Authors / Summary / URL / File / Id / Kind の部分一致。Options: Limit, Kind (All|arxiv|web|local), FetchMetadata, Format, Since / Until / On, Author。
- View: `SourceVaultSourcesView` (usage 191-200、定義 4386-4398)。表 `iSVRenderRowsGrid` (4148-4270) の列は 種別 / タイトル / 著者 / 出版 / サマリー / PL / URL / ファイル / **翻訳NB** / **スライドNB** / 登録。翻訳NB の欄は登録があれば「▶ 翻訳NB」、無ければ「＋ 翻訳NB」。スライドNB の欄は `SourceVaultSlideNotebookCell` (4249-4252)。
- 一覧の中の検索 (4400-4455): 空白区切りの語すべてが Title / Authors / Summary / URL / Id / Kind に部分一致。通信しない。
- ボタン: `$iSVSPSearch["search:sources"]` (seriesview.wl:857-869) → `iSVSPOpen` (875-877) → `iSVSPOpenWindow` (808-821)。
- Eagle の一覧にも同じ「スライドNB」欄がある (eagle.wl:3256-3260, 3439)。
- 横断検索: `SourceVaultSummaries` (usage 280-、定義 4734)。provider は `SourceVaultRegisterSummaryProvider` (4711) で足す。

---

## 4. いまあるグラフ・リンク・類似度・索引の仕組み

### 4.1 決定的なリンク (書かれた ID・参照をたどるもの)

| リンク | 持ち方 | 場所 |
|---|---|---|
| ノート → 論文 | ヘッダ `Sources` | slideproject.wl:198-221 |
| 論文 → ノート | `iSPRefMap` (索引から逆引き) | slideproject.wl:539-546 |
| ノート → プロジェクト | ヘッダ `SlideProject` | 同 440-449 |
| デッキ → 文献 | References セルの行 | SlideWorkflow.wl:4250-4262 |
| 文献 → 翻訳ノート | papernb の登録簿 (`iSWRegisteredSourceNotebook`) | 同 1419-1427 |
| デッキ → 計算ノート | References の `[COMPUTE] sv://computenb/<Id>` | usage 300-307 |
| 計算ノート → 素材 | 登録簿の `Sources` | papernb.wl:608-614 |
| 計算ノートの単位 → KG ノード | `Nodes` / `Links` (`<GraphId>#<Id>`)。種のとき Supports 辺になる (`iSWSeedLinkEdges`) | SlideWorkflow.wl:14317-14318 |
| デッキ → KG | Story セルの `Graph:` | 同 12979-12991 |
| 枚 → KG ノード | CellTags `KGNode:<id>` / `KGSync:<id>`、`iSWKGDeckSlideNodes[nb]` が枚ごと `<|"Slide","Node","QA"|>` を返す | 同 16329-16342 |
| KG ノード → 枚 | 上の逆引き。無ければ計画の Packed から詰め込み先の枚 (`iSWVizJump`) | 同 17910-17927 |
| KG → 素材 | `kg["Sources"]` (Key → 和訳ノートのパスと元の locator) | 同 14309-14310, 1431-1433 |
| KG → 元のデッキ | `Sources` の `Kind "SlideDeck"`。同じデッキかの判定 `iSWS2KSameDeckQ` | 同 20250-20251, 20329 |
| 部分 KG → 母体 KG | `"Parent"` と Selection | knowledgegraph.wl:616-625 |
| 取り込んだノード → 元 | `"Origin"-><|Graph, Id|>` | 同 1510-1514 |
| 合成した KG → 部品 | `"Members"`、ノードの `"Graph"`、Id の前置き `<gid>/` | 同 2393-2459 |
| 周辺知識 → 共有の層 | `"BackgroundRef"`。共有側の記録に `Graphs` (参照する KG の一覧) | 同 2482-2500 |
| KG の中の決定的な辺 | 種の Contains / Precedes / Supports (節の並びと入れ子から) | usage 325 |

### 4.2 類似・LLM による結び付け (候補か、検査つき)

| 仕組み | 測り方 | 扱い |
|---|---|---|
| 移動・改名の追跡 `iSPReconcile` (slideproject.wl:289-313) | 同じ NotebookId、または ID 無しで日付と大きさが同じ新しいノートがちょうど 1 つ | 自動で結ぶ。それ以外はリンク切れとして残す |
| リンク切れの候補 `iSPCandidates` (同 330-351) | 点数: SameFile 80、SameSize 30、SameName 40、SimilarName 25×類似度 (bigram の Dice `iSPSimilar` 316-320)、SameFolder 25/20、SameId +100、SameProject +40、SameSources +30、SameTitle +30。30 点以上の上位 5 | 候補どまり。結ぶのは所有者 (`Relink`) |
| 共有の周辺知識 `SourceVaultKGBackgroundLink` (knowledgegraph.wl:2482-) | ラベルと別名の bigram 類似、既定 MinScore 0.6 | **自動で同じ `bg:` に結ぶ** (無ければ新しく作る) |
| 節どうしの辺 `SlideGraphLink` (SlideWorkflow.wl:13344-13421) | LLM 1 回 | `iSWLinkSanitize` (13325-13342) が Unknown / Kind / Self / Backward / Duplicate を落とし、上限 2×節数。`"Origin"->"Link"` |
| 関連研究 `SlideGraphRelated` (同 17572-17628) | LLM が検索語 4〜8 個 → `SourceVaultSummaries[q, "Providers"->{"sources","eagle"}, "Limit"->6]` (17526-17528)、Web は指定したときだけ `SourceVaultWebSearch` (17530-17537) → 同じ文献を 1 つにまとめ、当たった検索語の多い順 (`iSWRelatedMerge` 17540-17547) | `kg["Related"]` に保存する候補。推敲のあと `rw_<番号>` ノードになる |
| 合成での論文間の辺 `SourceVaultKGCompose` (knowledgegraph.wl:2395-2460) | 共有の `bg:` を介した RelatedTo (`"CrossWeight"` 0.3) | 合成した別の KG の中だけ |
| 発表の照合 `SourceVaultSlideDeckLookup` (slidedeck.wl:478) | 呼び名 → 題名の 2 段、`MatchScore` | 1 件を返す |

### 4.3 検索・索引

- slideproject の検索 `iSPSelectRows` (slideproject.wl:483-489): 空白区切りの語すべてが Path / Title / Audience / Variant / Status / ProjectId / NotebookId / Summary / Keywords / Sources の NFKC 文字列に部分一致。View の中の検索 `iSPFindProjects` (801-805) はプロジェクト単位で、論文の題名も見る。**語の索引は無く、毎回の総当たり**。
- KG のノードの検索 `iSWVizNodeChoices` (SlideWorkflow.wl:17901-17907): Id と Label の部分一致、Order 順、上限 300。1 つの KG の中だけ。
- 論文・資料の検索: 3.5 節。部分一致、通信しない。
- 過去のデッキの検索は KB (Graph-RAG) を使うと knowledgegraph.wl:28 にあるが、SlideWorkflow.wl から `SourceVaultKB*` を呼ぶ行は Grep で 0 件。使われ方は未確認。

### 4.4 別のデッキ・KG・計算ノートの再利用 (いまあるもの)

1. `SlideDeckFigure[src, n]` (SlideWorkflow.wl:1375-1387) と KG の資産 `"DeckSlide"` (13767): 過去のデッキの枚を **画像** で引用する。辺は作らない。
2. `SlideGraphReuse` → `SourceVaultKGImportNodes` (knowledgegraph.wl:1510-1530): 別 KG のノード (と Contains の子孫) を新しい Id (前置き + 元の Id) で **写す**。元は `Origin` に残る。`Links` が相手の KG のノードを指していれば Supports 辺。
3. `SlideGraphSurvey` → `SourceVaultKGCompose`: 複数の KG を **合成した別の KG** を作る。周辺知識は `bg:` で 1 つにまとまる。
4. `SlideGraphSubgraph`: 母体の KG を写さずに発表ごとの見せ方だけを持つ。**母体を分割も複写もしない唯一の仕組み**で、どの発表で推敲しても母体が良くなる。
5. 共有 background 層: 複数の KG が同じ `bg:<slug>` を参照する。共有側が `Graphs` を持つので「この概念を使う KG」を逆引きできる。
6. 計算ノートの `Nodes` / `Links`: `<GraphId>#<Id>` で別 KG のノードを指せる。
7. `$SourceVaultSlideReferenceDecks`: 構成の参考にするデッキのパスを指示書に載せる (内容は写さない)。
8. `SlideGraphRelated`: 取り込み済みの論文と Eagle から候補を出す。

---

## 5. PrivacyLevel・AccessLevel・暗号化

- **slideproject**: 索引の 1 件が `PL` と `CloudPublishable` を持つ。読むときの基準は `$iSPLevel = <|"AccessLevel"->1.|>` (slideproject.wl:196)。出口の契約 (同 1324-1340): Private / Result = Notebooks, Projects, NotebooksFor, Missing, Register, MakeSlideNotebook, OpenSlideNotebook, Relink。Private / Head = ProjectsView。Internal = NotebookCell, Scan, Summarize, Launch。Public = 設定の変数。
- **索引は PL の違うノートが 1 つのファイルに混ざる**。だから Dropbox に置かず PC の中だけに置く (同 1-29)。暗号化はしていない。
- **発表概要**: 索引ファイルには書かず、カーネルの中のメモ (`$iSPAbstractMemo`) にだけ持つ。ノートの PL より高い印のセルは出さず `"Marked"` と示す (同 451-479)。
- **クラウドに渡せるか**: `iSPCloudOKQ` (同 991) = `NBProviderCanAccess["claudecode", pl]`。渡せないときは `Failure["AccessLevelExceeded"]` (`iSPCloudDenial` 1001-1008)。作ったノートは `NBSetCloudPublishable` で公開を宣言する。
- **ヘッダ読み**: `NBFileHeaderPeek` は、ノートの PL が `PrivacySpec` のアクセスレベルを超えるとヘッダを返さず `"Status"->"AccessDenied"` を返す。PL は 公開の宣言 0、非公開の宣言か機密の印 1、それ以外はフォルダで決まる ($packageDirectory と $ClaudeAccessibleDirs は 0.5、ほかは 1) (NBAccess.wl:1693-1709)。
- **デッキの PL** `iSWDeckPrivacy` (SlideWorkflow.wl:14854-14861): Directive の PrivacyLevel と、NBAccess の非公開の宣言 (`NBNotebookRequiredAccessLevel`) の大きい方。NBAccess の誤りは非公開として扱う。
- **LLM に渡すときの PL** `iSWRefinePrivacy` (同 14863-14868): デッキ、ノードの PrivacyLevel、関連研究の候補の PrivacyLevel の最大。
- **関連研究の候補**: PL < 0.5、またはデッキの PL 以下のものだけを残す (同 17543)。Web の候補は 0。
- **クラウドの声**: PL 0.5 以上か非公開のデッキは読み上げも応答もしない (`iSWCloudVoiceRefusal` 14873-14877)。
- **KG**: KG とノードが PrivacyLevel を持つ (既定 0.0)。アウトライン化は `"ReleaseCeiling"` (既定 0.5) を超えるノードを落とす (knowledgegraph.wl:37-39)。`SourceVaultKGList[]` の PL は並べた KG の最大 (同 600-611)。合成した KG の PL は部品の最大 (同 2456)。既存のデッキから作る KG の既定は 0.5 (SlideWorkflow.wl:20230-20300)。
- **発表の登録簿**: 登録時に明示 (既定 0.0)、読む側は欠落を 1.0 と見る。PL >= 0.5 は原稿を返さない (TalkWithheld)。`DeckFile` は絶対パスなので外へ出す payload に載せない。`$SourceVaultSlideDeckReleaseCeiling = 0.5` (slidedeck.wl:1-27)。
- **翻訳ノート・計算ノート**: PL は元ソースから継承 (CloudPublishable = PL < 0.5)。計算ノートは素材の最大 (papernb.wl:580-584)。解けない参照は 1.0 (同 148-168)。
- **論文・資料の一覧**: `iSVCatalogPrivateResult` / `iSVCatalogPrivateView` (SourceVault.wl:4329-4346)、表示の上限 `$SourceVaultCatalogViewMaxRows = 200`。
- **暗号化**: この領域のコードに暗号化の呼び出しは見つけていない (KG・索引・登録簿は平文の JSON)。at-rest の暗号化との関係は未確認。

---

## 6. the KG に再利用できる部品

### 6.1 そのまま使える

- **表示窓の骨格** `iSWVizPanel` (SlideWorkflow.wl:17948-18009):
  - 上段: `SetterBar` (表示の切り替え) + [更新] (キャッシュを捨てて `rev++`)、`TogglerBar` (辺の束・層)。
  - 中: `PaneSelector[{view -> Dynamic[iSWVizSafe[SlideGraphVisualize[…, "OnClick" -> ((sel = #) &)]], TrackedSymbols :> {…}, SynchronousUpdating -> False]}, Dynamic[view]]`。図のノードのクリックは `EventHandler[prim, {"MouseClicked" :> f[id]}]` (knowledgegraph.wl:2859, 2997)。
  - 右: 詳細の `Pane` (`iSWVizDetail` 17855-17898)、ボタン [周辺を見る] [スライドへ] [調整に書く] (`Method -> "Queued"`)。
  - 検索: `InputField[Dynamic[query], String, ContinuousAction -> False]` と `Dynamic[PopupMenu[Dynamic[sel], iSWVizNodeChoices[g, query], FieldSize -> 26], TrackedSymbols :> {query, rev}]`。
  - `SaveDefinitions -> False`、データはカーネルのキャッシュ (日付と大きさで作り直す)。
- **窓の開き方** `SlideGraphViewer` (同 18011-18026) と `iSVSPOpenWindow` (seriesview.wl:808-821): キーごとに 1 窓、前の窓を閉じて作り直す、`Saveable -> False`。
- **ノード → ノートのセルへ移動** `iSWVizJump` (同 17910-17927): `SelectionMove[…, All, Cell, AutoScroll -> True]` + `SetSelectedNotebook`。作業ノートや計算ノートのセルへ飛ぶ処理の型になる。
- **ノート → KG の特定** `SlideGraphSpec` / `iSWKGResolve` (同 12979-12991, 13102-13119)、**枚 ↔ ノード** `iSWKGDeckSlideNodes` (同 16329-16342)。
- **ヘッダの速い読み方** `NBFileHeaderPeek` (NBAccess.wl:1693-)。2000 個のノートを開かずに読める。`"CellsWithTag"` で目印のセルだけ取れる。
- **移動・改名の追跡** `iSPReconcile` / `iSPCandidates` (slideproject.wl:289-351)。ID を持つノードを PC やフォルダの移動をまたいで追う仕組みで、作業ノート全般に広げられる。
- **逆引きの型** `iSPRefMap` (同 539-544)。
- **検索欄つきの一覧の型** (SourceVault.wl:4400-4455): 元の表は箱のまま残し、結果だけ `PaneSelector` で差し替える。
- **辺の束** `iSWVizNeighborLines` (SlideWorkflow.wl:17844-17853): 包含 / 順序 / 前提 / 支え / 関連 の 5 つにまとめて見せる。
- **辺の検査** `iSWLinkSanitize` (同 13325-13342): LLM の提案を受け入れてから検査で落とす型。
- **パレットの部品**: `iSWButton` 系 (同 12445-12517)、`iSVSPButton` と `$iSVSPSearch` (seriesview.wl:857-877, 1191-1202。1 項目 = 1 ボタン、使い方の窓に自動で載る)、二度押しの扱い `iSVSPRun` (同 787-800)。
- **共有の層の考え方**: `bg:<slug>` と、共有側が持つ `Graphs` (knowledgegraph.wl:2482-2500)。KG をまたぐ共通ノードの、いまある唯一の実装。
- **部分 KG**: 母体を写さず、見せ方だけを別に持つ (同 616-625)。「大きい 1 つのグラフ + 用途ごとの切り出し」の実装がすでにある。

### 6.2 薄い変換で使える

- `SlideGraphViewer` を複数の KG・統合したグラフに向ける: いまは `gid` 1 つと `deck` 1 つに束縛。ノードの選択は上限 300、Pane は固定の大きさ ({880, 690} と {340, 420})。
- `SourceVaultKGCompose` の Id の付け方 (`<gid>/<id>`、`bg:` はそのまま): 統合グラフのノード Id の規則の下敷きになる。
- 計算ノートの `<GraphId>#<Id>`: KG をまたぐ参照の書き方がすでにある。ただし合成の `<gid>/<id>` と書き方が違う。
- ヘッダの `NotebookId` (`sln-`): スライド以外のノートにも同じ方法で付けられる。
- slideproject の索引: 走査の範囲と目印を広げれば、作業ノート・計算ノートの索引になる。
- `SourceVaultSlideNotebookCell`: 他の一覧に「関連するもの」の欄を足す型。

### 6.3 使えない・注意がいる

- **slidedeck の登録簿**は GraphId も NotebookId も持たない。結ぶには DeckFile のパスしかなく、ノートを動かすと切れる。
- **slideproject の索引は PC ごと**。2 台で別々に持つので、統合グラフの正本にはできない (ノートのヘッダが正本)。
- **既定の GraphId は題名から作る** (英数字だけ 40 字)。日本語だけの題名は "deck" になり、同じ題名の別のデッキと衝突する。`SlideGraphFromSlides` は衝突時に `<gid>-2…` とするが、Story の既定 Id には衝突の検査が無い (未確認: 保存の上書きの前に確かめる処理があるか)。
- **SlideGraphReuse は写し**。元のノードを直しても写しには届かない。

---

## 7. the KG から見て欠けているもの

1. **KG をまたぐ恒久的な辺の台帳が無い**。Reuse は写し、Survey は合成した別の KG、Related は候補、Subgraph は母体 1 つとの関係だけ。「KG A のノードと KG B のノードが同じ・関連する」を置く場所は `bg:` の共有層しかなく、それは周辺知識のノードに限られる。
2. **超辺が無い**。`HyperEdge` / `Hyperedge` / `hyperedge` は 6 ファイルで 0 件。辺は From と To の 2 項だけ。ノードの集まりに名前・タグ・要約を付ける仕組みは、部分 KG の Selection と Toc が近いだけ。
3. **共通の ID 体系が無い**。`sln-` / `slp-` / `cnb-` / `src-` / `eagle:` / GraphId / `<GraphId>#<Id>` / `<gid>/<id>` / `bg:` / `sv://slidetalk/` がばらばらで、相互の対応表が無い。
4. **NotebookId ↔ GraphId の表が無い**。デッキから KG は Story セルの文字列だけ。KG からデッキは `Sources` の `Kind "SlideDeck"` (既存デッキから作ったときだけ) と、KG の `Sources` のパス。KG を生成したデッキを KG の側から引く決まった方法が無い。
5. **プロジェクトの行に生成物が載らない**。索引が持つのはスライドノートの版と論文の参照だけ。翻訳ノート・計算ノート・KG・補足資料・指示書・`refs/` は、フォルダを開くか別の登録簿を引かないと分からない。
6. **双方向の参照が片方向の書き込みに頼る**。計算ノート → 素材は登録簿、デッキ → 計算ノートは References の行。逆向き (この論文の計算ノートは、この KG を使うデッキは) を引く索引は、論文 → スライドノートの `iSPRefMap` だけ。
7. **引用・被引用の辺が無い**。`"Cites"` は SlideWorkflow.wl に 3 件、knowledgegraph.wl に 3 件で、辺の種類の名前と表示の束に出るだけ。論文どうしの引用の関係を取り込む処理は見つけていない。
8. **類似の索引が無い**。検索はどれも部分一致の総当たり。ノードどうしの類似は bigram の Dice (ラベルと別名) だけで、埋め込みや語の重みを使う仕組みはこの領域に無い。
9. **「現在地」の推定が無い**。表示窓とパレットは `InputNotebook[]` か `$SlideTargetNotebook` の 1 つを見るだけ (SlideWorkflow.wl:3025-3027, 3236-3238)。開いているノートの集まり、選んでいるセル、見た時刻を記録する仕組みは無い。slideproject が `Notebooks[]` を使うのは、開いている窓を前へ出すため (slideproject.wl:654) と入力フォームの確認 (1185) だけ。
10. **作業中のノートの横に出す補助の View が無い**。表示窓は KG 1 つ・デッキ 1 つで、ノートの切り替えに追従しない。
11. **表示窓に LLM との対話の欄が無い**。あるのは [調整に書く] (`iSWVizToAdjust` 17930-17946) で、選んだノードを調整セルへ書くだけ。
12. **アクセスレベル別の索引の分割が無い**。slideproject の索引は PL の混ざった 1 ファイル、KG は 1 ファイル 1 KG で、KG の中のノードごとの PL は読むときに落とすだけ。
13. **メール・oops・作業ノート・マイニング層との結び付きが無い**。この領域の KG は発表のためのもので、辺のレコードの形が oopsseed と同じ (knowledgegraph.wl:22-25) という共通点があるだけ。
14. **履歴はファイルの写しだけ**。`graphs/history/` に上書き前の全体が積まれる (336 個)。ノード・辺ごとの来歴や、誰が (どの LLM が) 足した辺かは `"Origin"` の一部にしか無い。

---

## 8. 罠

### 8.1 ファイルの作り

- `SourceVault_slideproject.wl` は **生成物**。下書き `test codes/_slideproject_drafts/SourceVault_slideproject_draft_*.wl` を `build.py` で組む。直接の編集は次のビルドで消える (slideproject.wl:1-29)。
- `SourceVault_seriesview.wl` も生成物。下書き `test codes/_series_drafts/SourceVault_seriesview_draft.wl` を `to_ascii_wl.py` で変換 (seriesview.wl:1-14)。
- `.wl` の日本語は `\:XXXX`。日本語の Grep で 0 件でも無いとは言えない。`SourceVault.wl` と `SourceVault_knowledgegraph.wl` は素の UTF-8。
- `$SlideWorkflowInteractiveVersion = "1.71"` (SlideWorkflow.wl:12535) のまま、コードのコメントは v1.78 まである。パレットの題 `iSWPaletteTitle` (12557-12559) はこの定数を出すので、パレットの版の表示は実際より古い。

### 8.2 パレット・ボタン

- `iSWButton` (12445-12453、110×18)、`iSWButton2` (12455-12463、54×18)、`iSWButton3` (12498-12505、35×18)、`iSWNavButton` (12508-12512、110×14) は **`HoldRest`**。`iSWButton3` の属性は 12514 で後から付けている。付け忘れると、パレットを作った瞬間に全部のボタンの動作が走る。
- `iSWDynButton` / `iSWDynButton2` / `iSWSettingButton` は `HoldAll`。ラベルと色はカーネルの変数を `TrackedSymbols` で追うだけにする。
- Tooltip は静的な文字列 (`iSWTip` 12466、`TooltipDelay` 0.4)。描画のときにカーネルを呼ばない。
- `Button` はオプションを保持するので、色と tip は `With` で先に評価してから渡す (seriesview.wl:1191-1202)。
- ボタンの処理は `iSWHoldFE` で包む (SlideWorkflow.wl:2966-2971)。処理中と `CallFrontEnd` の途中 (`iSWFETalkingQ` 2981) は、ScheduledTask から FE に触らない (`iSWTickBlockedQ` 2982)。
- 状態行を書くとノートが「未保存」になる。`iSWStatusSet` (2997-3005) はそれを数えない書き方をしている。
- **「プロジェクト一覧 …」のボタンは発表パレット (`ShowSlideTalkPalette`) にある** (12787-12790)。作成パレット (12569-12758) には無い。`iSWShowProjects[]` (12760-12775) は押したときに 1 回だけ View を計算して窓に出す。
- 「KG図」は作成パレットの `iSWGraphViewerAction[nb]` (12616-12617)。
- RoutineWork パレットは二度押しを 1 回にまとめる (`iSVSPRun` seriesview.wl:787-800)。計算中の窓 `iSVSPBusyShow` (745-750)、実行の記録は `series/palette-runs.jsonl` (766-767)。

### 8.3 View・Dynamic

- **Dynamic の中で一覧を計算しない**。FE は Dynamic を数秒で切って `$Aborted` を出す (seriesview.wl:50-57、slideproject.wl:825 付近、SourceVault.wl:4406-4408)。表の中身は先に作ってから DynamicModule に入れる。
- 重い描画は `SynchronousUpdating -> False` と `TrackedSymbols` を必ず付ける。
- ボタンに焼くのは参照か `"$onWork/…"` の鍵だけ。題名とパスは押したときに索引から引く (slideproject.wl:637-638)。
- 一覧の 1 行ごとに呼ぶ処理は、出口の無い core (`iPNEntry` / `iCNEntry`) を使う。出口つきの関数を 200 行ぶん呼ぶと描画が 172 秒になった (SourceVault.wl:3928)。
- 箱の中の日本語は空白でしか折り返さない。幅で切って改行を入れる (`iSPWrap` slideproject.wl:742-753)。
- `$Language` を `Block` で切り替えると 0.3 秒かかる (同 457 付近)。

### 8.4 ID・リンク

- 同じ `NotebookId` のノートが 2 つあると、移動先を取り違える。写したら必ず付け直す (`iSWFileRenewId`)。
- 開いているノートのヘッダはファイルに書けない。指示書も「開いているノートのファイルを直接書き換えない」と書く。
- `iPNResolveSource` と `SourceVaultResolveReference` は相互に呼び合う。`$iPNNoResolve` で止めている (papernb.wl:148-168)。
- `Lookup[{}, k, d]` は `d` を返す (slideproject.wl:99 付近のコメント)。空のリストを連想の代わりに渡すと誤りに気付かない。
- KG の辺は推敲のたびに同じものが積まれる。保存の前に種類ごと 1 本にまとめている (knowledgegraph.wl:560-562)。
- 文字化けした KG を書き戻さない (同 574-575。修理の前に読んだカーネルが修理を元に戻す)。
- 資産の参照のうち、計算ノートは `sv://computenb/<Id>` なのでどの KG からも解ける。和訳ノートの図は KG の `Sources` の Key を通すので、KG ごとに解く (SlideWorkflow.wl:1430-1440)。
- ノートの本文を文字列にするときは、先に GraphicsBox / RasterBox を外す。外さないと 68k 字が 2.0M 字になる (同 1397-1399)。

### 8.5 読み込み

- 読み込みの順 (SourceVault.wl:16780-16819): slidedeck → papernb → oapdf → slideproject → … → kb → talkqa → oopsseed → knowledgegraph → … → series → seriesview。slideproject は knowledgegraph より前に読まれるので、KG の関数を読み込み時に使えない (呼ぶときに `DownValues` で確かめる)。
- SlideWorkflow は KG 層が無ければ `iSWKGEnsure[]` (SlideWorkflow.wl:12906-12915) で隣のファイルを `Get` する。
- slidedeck と knowledgegraph は FE・NBAccess に依存しない (service から読める)。seriesview と表示窓は FE 専用。

---

## 9. 未確認の点と次に確かめること

1. `SourceVault_knowledgegraph.wl` のノードと辺の完全なスキーマ、`SourceVaultKGValidate` の検査、`$SourceVaultKGEdgeKinds` の全体。ここではつなぎ目だけを見た。
2. `SourceVaultKGImportNodes` / `SourceVaultKGCompose` / `SourceVaultKGBackgroundLink` / `SourceVaultKGSubgraphNew` の本体の後半 (読んだのは冒頭とコメント)。
3. 既定の GraphId の衝突: Story に `Graph:` の無い 2 つのデッキが同じ既定 Id になったとき、保存が上書きになるか。
4. KB (Graph-RAG) による過去のデッキの検索が、どこから呼ばれているか (SlideWorkflow.wl からは 0 件)。
5. SlideWorkflow の側の `SlideDeckRegister` / `SlideDeckRegistry` / `SlideDeckUpload` (usage 77-79) と、発表パレットの登録の処理。
6. `SlideGraphBuildDeck` / `SlideGraphApply` / `SlideGraphSync` の本体と、`SWSyncHashes` の計算のしかた。
7. `SourceVaultNotebookSummary` / `SourceVaultGetNotebookSummary` の置き場と記録の形。
8. slideproject の索引の実際の件数 (大きさは約 28 KB。中身は読んでいない)。
9. 試験: `test codes/slideproject_test.wls`、`slideproject_views_test.wls`、`slideproject_summary_test.wls`、`slidegraph_test.wls` がある。中身と、隔離のしかた (`$SourceVaultSlideProjectRoot` に試験用のフォルダを与える) は読んでいない。
10. 設計文書 `SlideWorkflow_info/design/slide_knowledge_graph_spec_v0_1.md`、`slide_poster_spec_v0_1.md`、`slide_presentation_scenario_spec_v0_1.md` は読んでいない。
11. at-rest の暗号化と、KG・登録簿のファイルの関係。
12. 計算ノートの実際の登録の数 (`computenb/` はファイル 1 つ)。
13. 表示窓の実際の重さ (いちばん大きい KG は約 970 KB)。カーネルを起動していないので測っていない。
