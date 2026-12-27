# 調査メモ: スライド用の知識グラフの本体 (kgcore)

調査日 2026-12-26。読み取りだけ・カーネルは起動していない。
対象と略記:

- `KG.wl` = `C:/Users/imai_/Dropbox/Mathematica-oneDrive/MyPackages/SourceVault_knowledgegraph.wl` (3228 行、310,177 バイト、最終更新 12-11)
- `spec` = `SlideWorkflow_info/design/slide_knowledge_graph_spec_v0_1.md` (244 行、v0.1、2026-09-13)
- `api` = `SourceVault_info/docs/api_knowledgegraph.md` (211 行)
- `SW.wl` = `SlideWorkflow.wl` (21,623 行。KG 層の利用側。ここでは KG のスキーマに関わる箇所だけを見た)
- 行番号は 12-26 時点の正本 (MyPackages 直下) のもの。

---

## 1. 概要

- `KG.wl` は「発表用の知識グラフ層」。論文 (または筋書き・計算ノート・既存スライド) の内容と周辺知識を、**関連度 + 順序制約 (前提・年代・導出・因果・階層) つきのグラフ**として持ち、聴き手と枚数・時間を与えるとスライドの構成を決定的に計算する (KG.wl:3-20)。「生成物はスライドでなく KG、スライドは KG の投影」(spec:23)。
- 文脈は `SourceVault``、私的文脈 `` `KGPrivate` `` (KG.wl:42, 117)。公開 API は `SourceVaultKG*` が 57 個 + `$SourceVaultKG*` が 7 個 (KG.wl:44-115)。
- **LLM も FrontEnd も呼ばない** (service-loadable)。`Dynamic` / `NotebookWrite` / `UsingFrontEnd` などは 0 件 (Grep)。プロンプトは純関数で組み、応答 JSON は `SourceVaultKGFromJSON` / `SourceVaultKGMerge` で検証して取り込む (KG.wl:30-35)。LLM の実行・デッキへの適用・パレットは `SW.wl` の `SlideGraph*` の責務 (spec:27-37)。
- 処理は 6 段: I 抽出 → II 周辺知識と共有 background 層 → III 順序木 → IV 概要と検証 → V 詰め込み・枝刈り → VI アウトライン・md (spec:96-105)。v1.44 以降は「次数の上限」「目次 (Toc)」「他 KG からのノード取り込み」「部分知識グラフ (Subgraph)」が加わった。
- 保存は **1 グラフ 1 JSON のスナップショット + history への退避**。イベントログ・索引・ロックは無い (`SourceVaultAppendEvent|Lock` 0 件)。イベント化は spec:243 に「未決・将来」とある。
- 他モジュールとの結合は `DownValues` を見る弱結合だけ: `SourceVaultCoreRoot` (KG.wl:159)、`SourceVaultKBSearch` / `SourceVaultKBLoadedQ` / `SourceVaultKBSources` (KG.wl:2519-2529)、`SourceVaultPrivateResult` (KG.wl:283)、`SourceVaultRegisterPrivacyContract` (KG.wl:3168)。
- トップレベルの .wl で KG 層に触れているのは `SW.wl` (164 行)、`SourceVault.wl` (読み込み登録 1 行、16793)、`SourceVault_integrity.wl` (2 行) だけ (`knowledgegraph|SourceVaultKG` の Grep)。MCP・searchindex・mining・crosslink・knowledgehome・slideproject からの参照は 0 件。

---

## 2. データモデル

### 2.1 保存場所と形式

| もの | 場所 | 形式 | 根拠 |
|---|---|---|---|
| ルート | `$SourceVaultKGRoot` (文字列なら最優先) → `SourceVaultCoreRoot[]/knowledgegraph` → `%LOCALAPPDATA%/SourceVault/knowledgegraph` (→ `$TemporaryDirectory`) | — | KG.wl:150-170 |
| KG 本体 | `<root>/graphs/<iKGSlug[GraphId]>.json` | RawJSON、UTF-8、tmp に書いて `RenameFile` (5 回まで再試行、0.05 秒おき) | KG.wl:571, 186-203 |
| 前の版 | `<root>/graphs/history/<slug>-<UTC の : と - を抜いた形>.json` (例 `xxx-20261211T033300Z.json`) | 保存のたびに前のバイト列を写す | KG.wl:581-590 |
| 共有 background | `<root>/background/bg-<slug>.json` (1 ノード 1 ファイル) | RawJSON | KG.wl:2464-2465 |
| 順序木・計画・アウトライン | 保存しない (再計算できる派生物) | — | spec:52-53 |

- `SourceVaultCoreRoot[]` は `$SourceVaultCoreRoot` → `$SourceVaultRoots["PrivateVault"]` (= `<Dropbox>/udb/sourcevault`) の順 (SourceVault_core.wl:400-413、SourceVault.wl:1535-1537)。つまり実体は **Dropbox 同期の下の平文 JSON**。
- 実測 (12-26、個数と大きさだけ。中身は読んでいない):
  - `graphs/`: 30 ファイル、計 6.63 MB、最大 0.97 MB、平均 221 KB (10〜100 KB が 11、100〜500 KB が 16、0.5〜2 MB が 3)
  - `graphs/history/`: 336 ファイル、計 99.7 MB (消す処理は無い。`DeleteFile` は `SourceVaultKGDelete` の 1 件だけ、KG.wl:614)
  - `background/`: 565 ファイル、計 643 KB、最大 2.6 KB、平均 1.1 KB
  - コメントに出てくる実例の大きさ: 「166 ノードの KG」(KG.wl:909, 1026)。ノード数の分布そのものは未確認。

### 2.2 グラフ (KG) の連想

`SourceVaultKGNew` (KG.wl:424-433) と `iKGValidate` (KG.wl:437-474) が決める基本形:

| キー | 型 | 説明 |
|---|---|---|
| `ObjectClass` | `"SourceVaultKnowledgeGraph"` | 固定 (KG.wl:442) |
| `SchemaVersion` | 1 | `$kgSchemaVersion` (KG.wl:123) |
| `GraphId` | String | 無ければ `"kg-" <> UUID の先頭 8 字` (KG.wl:444-445) |
| `Title` | String | |
| `Kind` | `Paper` / `Survey` / `Background` / `Scenario` / `Notebook` / `Subgraph` | これ以外は **Paper に丸める** (KG.wl:447-448) |
| `Language` | String (既定 `"ja"`) | 主言語。各ノードの `PrimaryLanguage` に写される |
| `Sources` | `{<|"Key","Locator","Kind","Note"|>..}` | References セルの `[key]` と locator (ファイル・`sv://…`・`src-…`)。中身は検証しない |
| `PrivacyLevel` | 0.0〜1.0 (既定 0.) | 大きいほど厳格 |
| `Root` | ノード Id | 明示が無ければ Claim / Conclusion / Survey のうち Importance 最大 (KG.wl:418-422) |
| `Nodes` | `{node..}` | 同じ Id は先勝ち (`DuplicateNode` 警告、KG.wl:452-457) |
| `Edges` | `{edge..}` | 自己ループ・端点の無い辺は落とす、(From, To, EdgeKind) で 1 本 (KG.wl:461-467) |
| `Warnings` | `{String..}` | `UnknownEdgeKind:` / `DuplicateNode:` / `SelfLoop:` / `DanglingEdge:` |
| `UpdatedAtUTC` | `"2026-…T…Z"` | Validate と保存のたびに更新 |

検証は**知らないトップレベルのキーを消さない** (`kg` を書き換えるだけ)。そのため次のキーが後から足されている:

| キー | 中身 | 書き手 |
|---|---|---|
| `Toc` | `<|"Version","Root","Children" -> <|親 -> {子..}|>,"MaxDegree","Omitted","Known","Method" (LLM/Mechanical/Subgraph/Preview),"BuiltAtUTC","Violations"|>` | `SourceVaultKGSetToc` (KG.wl:1375-1377) |
| `Members` | 合成元の GraphId のリスト | `SourceVaultKGCompose` (KG.wl:2459) |
| `Parent` / `Selection` / `Overlay` / `Parts` / `Description` / `ParentUpdatedAtUTC` | 部分知識グラフ (2.6 節) | KG.wl:667-674, 719-724 |
| `Narrative` | `<|"Sequence","BuiltAtUTC","Method","Slides","Terms","Gaps","Failed"|>` | SW.wl:16207-16208 |
| `Links` | `<|"Key" -> 節 Id の集合の SHA256 先頭 16 桁, …|>` (関係づけ済みの印) | SW.wl:13278-13282 |
| `Compute` | `<|"Id","URI"|>` (計算ノートの KG) | SW.wl:15968 |

### 2.3 ノード

`iKGNormalizeNode` (KG.wl:352-389) が必ず持たせるキー:

| キー | 型・既定 | 説明 |
|---|---|---|
| `Id` | String (必須、空なら捨てる) | **1 つのグラフの中だけで一意** |
| `Kind` | `$SourceVaultKGNodeKinds` の 15 種: Claim / Concept / Definition / Method / Experiment / Result / Equation / Figure / Question / Conclusion / Background / Section / Survey / RelatedWork / Example (KG.wl:140-142)。それ以外は Concept | |
| `Label` `Summary` `Talk` `Cite` `Lead` `Gist` `Role` `Bridge` | String か `<|lang -> String|>` (`$kgTextKeys`、KG.wl:145) | Label が空なら Id |
| `Points` `Details` | List か `<|lang -> List|>` (`$kgListTextKeys`、KG.wl:146) | |
| `Difficulty` `Importance` | 0〜1 (既定 0.5) | |
| `Domains` `Aliases` | `{String..}` | |
| `Year` | Integer か None | |
| `Order` | 数値か None | 出現順。小数も入る (`Min − 0.5`、`+0.001 i` など) |
| `Layer` | `Paper` / `Background` / `Shared` (Kind が Background なら Background、他は Paper) | |
| `Assets` | `{<|"Type", …|>..}` (Type が文字列のものだけ) | 下の表 |
| `PrivacyLevel` | 0〜1 (既定 0.) | |
| `PrimaryLanguage` | グラフの `Language` | Validate のたびに上書き (KG.wl:376) |
| `Source` | 連想 (既定 `<||>`) | 下の表 |
| `BackgroundRef` | `"bg:<slug>"` か None | 共有 background 層への参照 |

あれば正規化するキー: `Pinned` (Bool、必ず出す)、`FigureLayout` (`Row`/`Column`)、`Cluster` (Bool、機械的なまとまり)、`Toc` (Bool、目次の節)、`Include` (`Must`/`Optional`/`Omit`) (KG.wl:379-388)。

検証は**知らないノードのキーも消さない**。実装が読むその他のキー:

| キー | 中身 | 根拠 |
|---|---|---|
| `Text` | 元の段落の本文 (推敲前)。`Points` が無く `Text` があると「未推敲」 | KG.wl:2780, 2795、SW.wl:14442, 14470, 14518 |
| `QA` | 質疑応答の文 (String か List)。md では `qa:` 行 | KG.wl:2782, 2385-2386、SW.wl:16358 |
| `Hidden` | Bool (調整で隠す) | KG.wl:1166, 1623 |
| `Terms` | `{<|"Term","Def"|>..}` | KG.wl:2285、SW.wl:16175 |
| `BridgeAfter` / `PartRole` | 発表用の状態 | KG.wl:624-625, 2277 |
| `Origin` | `<|"Graph" -> 元 GraphId, "Id" -> 元 Id|>` (他 KG から写したノード) | KG.wl:1543 |
| `Links` | `{"<GraphId>#<Id>"..}` (計算ノートの単位が指す KG ノード) | KG.wl:1513, 1550-1553、SW.wl:14235 |
| `Graph` | 合成 KG の中での元 GraphId | KG.wl:2419 |
| `Graphs` / `CreatedAtUTC` | 共有 background のレコードだけ | KG.wl:2495, 2502 |

`Source` の中 (SW.wl が書く): `Ref` (Sources の Key)、`Section` (節の見出し文字列、SW.wl:14378, 14410)、`Figure` (図番号、14423)、`Equation` (式番号、14446)、`Unit` (計算ノートの単位、14247)、`Kind` (`Scenario` 17466 / `Related` 17689 / `Adjust` 15316 / `Slides` 20241 / `Cluster` KG.wl:1213)、`Part`、`Draft`、`Parent` (Cluster の元の親)、`Deck` / `Covers` / `Slides` (既存スライドからの KG)。

`Assets` の Type (KG.wl:1445, 1478, 1928, 2562-2563、spec:149-155):

| Type | キー | 実体化 (SW.wl 側) |
|---|---|---|
| `NotebookFigure` / `Formula` | `Ref`, `N` | `SlideNotebookFigure` / `SlideNotebookFormula` |
| `PDFFigure` / `PDFImage` | `Ref`, `Page`, `Crop` (PDFImage はページと番号) | `SlidePDFFigure` |
| `DeckSlide` | `Deck`, `N` | `SlideDeckFigure` (過去スライドの引用) |
| `Image` | `Path` | md の `![](path)` |
| `Table` | `Rows` (+ `Layout -> "AnnotatedListing"`) | md の表 |
| `Listing` | `Lines -> {<|"Code","Note","Kind"|>..}`, `Footer`, `Language` | md の ```` ```listing ```` |
| `WLFigure` | (計画の図判定にだけ出る、KG.wl:1478) | 未確認 |

資産の同一性は `{Type, Ref, N, Page, Crop}` (KG.wl:1909)。`Ref` は Sources の key か `sv://computenb/<Id>` (「どの KG からも解ける」、KG.wl:1512-1513)。

### 2.4 辺

`iKGNormalizeEdge` (KG.wl:395-415)。**ここは `KeyTake` で切るので、下の 10 キー以外は保存時に消える**。

| キー | 型・既定 | 説明 |
|---|---|---|
| `From` / `To` | ノード Id (同じグラフの中に両方無ければ落ちる) | |
| `EdgeKind` | 11 種 (下)。入力は `EdgeKind` → `Kind` → `Relation` の順に探す。未知は `RelatedTo` | |
| `Weight` | 0〜1 (既定 0.5) | 関連度 |
| `Confidence` | 0〜1 (既定 0.7) | |
| `Order` | Bool (既定は種別表) | From を To より先に提示する制約か |
| `OrderKind` | Difficulty / Temporal / Derivation / Narrative / Causal / Hierarchy / None | |
| `EvidenceRefs` | `{String..}` | 根拠 (例 `"[FIG2]"`、合成では共有 bg の Id) |
| `Origin` | String (任意) | 例 `"Link"` = `SlideGraphLink` が足した辺 (SW.wl:13338) |
| `Note` | String (任意) | 理由 (80 字まで) |

`$SourceVaultKGEdgeKinds` (KG.wl:127-138): 向きはすべて「From を To より先に」。

| EdgeKind | Order | OrderKind | Parent (階層化の親側) | Affinity | 表示の群 (KG.wl:2718-2723) |
|---|---|---|---|---|---|
| Prerequisite | ✓ | Difficulty | From | 0.5 | Prerequisite |
| Precedes | ✓ | Temporal | From | 0.4 | Order |
| Derives | ✓ | Derivation | From | 0.8 | Order |
| Motivates | ✓ | Narrative | From | 0.7 | Order |
| LeadsTo | ✓ | Causal | From | 0.6 | Order |
| Contains | ✓ | Hierarchy | From | 1.0 | Contains |
| Supports | – | – | To | 0.9 | Support |
| Explains | – | – | To | 0.9 | Support |
| Contrasts | – | – | Either | 0.3 | Related |
| RelatedTo | – | – | Either | 0.3 | Related |
| Cites | – | – | Either | 0.2 | Related |

`TalkOrder` は表示だけの擬似種別 (計画の #n → #n+1 の矢印、KG.wl:2719, 2923)。データには無い。
辺の形は oopsseed の TopicItemGraph と同形 `{From, To, EdgeKind, Weight, EvidenceRefs}` (KG.wl:22-25)。

### 2.5 ID と URI の体系

- **GraphId**: 利用者が Story セルに書くか、題目から自動 (`iSWKGDefaultGraphId`: NFKC・小文字化・文字と数字だけ・40 字まで、空なら `"deck"`、SW.wl:12966-12970)。計算ノートの KG は計算ノートの Id `cnb-<8 桁 16 進>` (SW.wl:15836, 305)。合成は `"survey-" <> gid1 <> "+" <> gid2…` (KG.wl:2401)。
- **ファイル名は `iKGSlug[GraphId]`** = NFKC・小文字・文字と数字だけ・48 字まで (KG.wl:302-303, 571)。GraphId そのものではない (→ 8 節の罠 1)。
- **ノード Id**: グラフの中だけで一意。よく出る形: LLM が付けた自由な文字列 (`claim`, `q1`)、`root`、`part_<n>` (部分 KG の部、KG.wl:776)、`toc_<親>_<n>` (目次の塊、1361)、`grp_<親>_<n>` (機械的なまとまり、1204)、`adj_*` (調整で足した枚、SW.wl 側)、`<prefix>_<元 Id>` (取り込み、prefix = 元 GraphId の英数字の先頭 12 字、KG.wl:1528-1532)、`survey` (合成の根、2399)。`agenda` / `glossary` はアウトラインの擬似 Id でノードではない (2162, 2225)。
- **グラフをまたいで一意なもの**:
  - `bg:<slug>` — 共有 background ノード (KG.wl:2500)。ファイルは `bg-<slug>.json`。
  - `<graphId>/<id>` — 合成 KG の中のノード Id (KG.wl:2393)。`bg:` で始まる Id と、既に `/` を含む Id には付けない。
  - `<GraphId>#<Id>` — ノードの `Links` に入る文字列 (KG.wl:1550)。**いまある唯一の「別のグラフのノードを指す書式」**。
  - `sv://computenb/<Id>` — 計算ノート (資産の Ref、SW.wl:1417)。
  - `sv://kg/<gid>` — `SourceVault_integrity.wl:1480` の来歴の埋め戻しが `LogicalRef` に使っているだけ。トップレベルの .wl で他に 0 件 (解決する関数は無い)。
  - `svtopicgraph:<gid>` — TopicItemGraph への投影の GraphId (KG.wl:2678)。

### 2.6 部分知識グラフ (Subgraph、v1.60) の保存形

`graphs/<subId>.json` に入るのは発表の側のものだけ (KG.wl:616-623, 719-724):

```
<|"ObjectClass", "SchemaVersion", "GraphId" -> subId, "Kind" -> "Subgraph", "Parent" -> 母体の GraphId,
  "Title", "Description", "Language", "Root" -> "root",
  "Selection" -> {母体のノード Id..},
  "Nodes" -> {自分のノード: root / part_n / toc_* / adj_* / 周辺知識},
  "Edges" -> {自分のノードに触れる辺},
  "Overlay" -> <|母体ノード Id -> <|発表用のキーのうち母体と違うもの|>|>,
  "PrivacyLevel", "Warnings", ("Toc", "Narrative", "Parts", "Links")|>
```

- 上書きできるキー (`$kgSubgraphLocalKeys`、KG.wl:624-625): Pinned / Hidden / Include / Role / Bridge / BridgeAfter / Terms / FigureLayout / Order / Importance / Toc / Cluster / PartRole。
- `Parts` = `{<|"Id" -> "part_n", "Label", "Gist", "Role" (Main|Intro|Context|Closing), "Members" -> {上位の Id..}|>..}` (KG.wl:795-796)。
- `SourceVaultKGLoad[subId]` は母体を読んで実体化する: 選んだ母体ノード + Overlay、母体の辺のうち両端が選ばれたもの、根から最上位ノードへの Contains (KG.wl:644-675)。親の鎖は 8 段まで (647)。
- `SourceVaultKGSave` は書き戻しを分ける: 発表用のキー以外の差分と母体ノード間の新しい辺 → **母体のファイル**、残り → 部分 KG のファイル (KG.wl:678-725)。

### 2.7 共有 background のレコード

`bg-<slug>.json` = Background ノードから `BackgroundRef` / `Source` / `Order` を除いたもの + `<|"Id" -> "bg:<slug>", "Layer" -> "Shared", "Graphs" -> {GraphId..}, "CreatedAtUTC"|>` (KG.wl:2501-2503)。`Graphs` と `Aliases` は連結のたびに和集合で増える (2495-2496)。

---

## 3. 公開 API

行は `KG.wl` のもの。戻り値に「PL 記録」とあるものは `iKGResult` → `SourceVaultPrivateResult` を通る (5 節)。

### 取り込み・保存・一覧

| 関数 | 行 | 役割 |
|---|---|---|
| `SourceVaultKGRoot[]` | 170 | 保存ディレクトリ (無ければ作る) |
| `SourceVaultKGNew[graphId, opts]` | 424-433 | 空の KG。opts: Title / Language / Sources / Kind / PrivacyLevel |
| `SourceVaultKGValidate[kg]` | 435-475 | 正規化 + Warnings。すべての取り込み口が通る |
| `SourceVaultKGFromJSON[json｜assoc]` | 477-486 | LLM 応答 (```json 可) → KG。ノード 0 は Failure `NoNodes` |
| `SourceVaultKGToJSON[kg]` | 488 | JSON 文字列 (PL 記録) |
| `SourceVaultKGMerge[kg, delta, "Language" -> lang]` | 521-567 | 差分の取り込み。同じ Id は delta のキーだけ上書き、訳は言語別に併記、`"Remove" -> {Id..}` で削除、辺は (From, To, EdgeKind) で後勝ち |
| `SourceVaultKGNode[kg, id]` | 490-491 | ノード (無ければ `Missing["NoNode", id]`)。線形探索 |
| `SourceVaultKGText[node, key, lang]` | 343-348 | 言語別テキスト。無ければ主言語 → どれか |
| `SourceVaultKGSave[kg]` | 574-578 | 保存 (Subgraph は分割保存)。戻りはパスか `$Failed` |
| `SourceVaultKGLoad[graphId]` | 593-598 | 読み込み + 検証 (Subgraph は実体化)。無ければ Missing。PL 記録 |
| `SourceVaultKGList[]` | 601-611 | **グラフの一覧** `{<|"GraphId","Title","Kind","Parent","NodeCount","EdgeCount","UpdatedAtUTC","File"|>..}`。全ファイルを読む。PL 記録 (一覧の最大) |
| `SourceVaultKGDelete[graphId]` | 613-614 | 削除 (history は残す) |
| `SourceVaultKGRepairMojibake[]` | 254-264 | 保存済みの文字化けを直して書き戻す |

### 部分知識グラフ

| 関数 | 行 | 役割 |
|---|---|---|
| `SourceVaultKGSubgraphNew[parentId, subId, opts]` | 736-821 | 母体から 1 つの発表ぶんを切り出して保存。opts: Title / Description / Members / Parts / Exclude / Language / MaxDegree (6) / Keep / Save / PrivacyLevel / Subtree / MemberOrder。戻り `<|"KG","GraphId","Parent","Selection","Parts","Kept","Split","Violations"|>` |
| `SourceVaultKGSubgraphQ[kg]` | 629-630 | Kind が Subgraph で Parent があるか |
| `SourceVaultKGSubgraphs[parentId]` | 727 | 母体から切り出した部分 KG の一覧 (KGList の行) |
| `SourceVaultKGSubgraphSpec[kg]` | 728-731 | `<|"Parent","Selection","Parts","Description","Title"|>` |
| `SourceVaultKGSubgraphPrompt[motherKG, description, opts]` | 824-862 | 節と項目の一覧 + 記述 → Parts / Exclude の JSON を返させるプロンプト |

### 聴き手・順序木・目次

| 関数 | 行 | 役割 |
|---|---|---|
| `SourceVaultKGAudience[spec]` | 954-975 | 聴き手の正規化 `<|"Level","Knowledge","Presets","Language","Description","Unknown"|>` |
| `SourceVaultKGNeed` / `SourceVaultKGScores[kg, aud]` | 983-995 | need = Difficulty − 既知度、Score = Importance × 必要度、Flags (Assumed / TooHard) |
| `SourceVaultKGOrderGraph[kg]` | 1021-1042 | 順序辺だけの有向 Graph、閉路は最も弱い辺から切る `<|"Graph","Dropped","OrderEdges"|>` |
| `SourceVaultKGLinearOrder[kg, strategy]` | 1059-1095 | Kahn 法の線形拡張。Source / Importance / Difficulty / Coherent |
| `SourceVaultKGOrderedTree[kg, opts]` | 1112-1150 | 右背骨貪欲の順序木 `<|"Root","Order","Parent","Children","Depth","Score","Strategy","Diagnostics"|>`。目次があれば目次の木 |
| `SourceVaultKGOrderedTrees[kg, opts]` | 1152-1157 | 戦略ごとの候補を Score 降順で |
| `SourceVaultKGOverDegree[kg, d, opts]` / `SourceVaultKGBalance[kg, opts]` | 1178-1184 / 1222-1247 | 子が d を超えるノード / 連続した「まとまり」(`grp_*`) に分けて段を足す |
| `SourceVaultKGTocQ` / `TocTree` / `SetToc` / `TocMove` / `MechanicalToc` | 1261 / 1268-1302 / 1328-1378 / 1381-1395 / 1398-1409 | 目次の有無 / 木 / 書き込み / 移動 / LLM なしの目次 |
| `SourceVaultKGLevelSummaries[kg, tree]` | 1568-1580 | 内部ノードごとの概要 (PL 記録) |
| `SourceVaultKGVerify[kg, tree]` | 1587-1601 | 順序違反・孤立・閉路の検証 |

### 計画・アウトライン

| 関数 | 行 | 役割 |
|---|---|---|
| `SourceVaultKGPlan[kg, tree, opts]` | 1609-1714 | 枚数/時間と聴き手から計画。`Slides -> {<|"NodeId","Packed","Seconds","Depth","Flags","Children"|>..}`、`Pruned` / `Assumed` / `Withheld` / `Hidden` / `Pinned` / `Promoted` / `Threshold` / `Scores` |
| `SourceVaultKGTocPlan[kg, tree, opts]` | 1416-1499 | 目次の木を上から開く計画 (`Mode -> "Toc"`) |
| `SourceVaultKGVerifyPlan[kg, plan]` | 1716-1724 | 提示順が順序辺に反していないか |
| `SourceVaultKGOutline[kg, plan, opts]` | 1728-1736 (本体 1945-2242) | 言語別アウトライン (PL 記録) |
| `SourceVaultKGOutlineToMarkdown[outline]` | 2332-2389 | シナリオ md + `<<FIGn>>` の資産指定 |

### 合成・再利用・周辺知識

| 関数 | 行 | 役割 |
|---|---|---|
| `SourceVaultKGCompose[{kg..}, opts]` | 2395-2460 | 複数 KG → サーベイ KG。opts: GraphId / Title / Language / Chronological / Edges / CrossWeight (0.3) |
| `SourceVaultKGImportNodes[kg, from, ids｜All, opts]` | 1515-1560 | 別の KG のノードを写す。opts: Prefix / Parent / After / Subtree / Pin / Link。戻り `<|"KG","Added","Map","Linked"|>` |
| `SourceVaultKGBackgroundLink[kg, "MinScore" -> 0.6]` | 2481-2508 | Background ノードを共有層と照合・登録。戻り `<|"Graph","Linked","Created"|>` (kg は保存しない。共有層のファイルは書く) |
| `SourceVaultKGBackgroundSearch[text, opts]` | 2472-2479 | 共有 bg を bigram 類似で検索 `{<|"Id","Label","Score","Graphs"|>..}`。opts: Limit (5) / MinScore (0.3) |
| `SourceVaultKGBackgroundList[]` | 2467-2470 | 共有 bg の全レコード |
| `SourceVaultKGSuggestPastSlides[kg, kbId, opts]` | 2511-2536 | KB (Graph-RAG) がロード済みなら、周辺知識ノードのラベルで過去デッキのスライドを検索 `{<|"NodeId","Label","Deck","Slide","Title","Score"|>..}` |

### プロンプト・投影・View

| 関数 | 行 | 役割 |
|---|---|---|
| `SourceVaultKGExtractionPrompt` / `BackgroundPrompt` / `SummaryPrompt` / `TalkPrompt` / `TranslatePrompt` | 2566-2650 | 純関数のプロンプト。スキーマの文書は `iKGSchemaDoc` (2555-2564) |
| `SourceVaultKGGraph[kg, opts]` | 2660-2673 | WL の `Graph` (LayeredDigraphEmbedding、順序辺は有向・太線、他は無向・破線、頂点の色 = Kind、大きさ = Importance、ラベルはツールチップ) |
| `SourceVaultKGToTopicItemGraph[kg]` | 2675-2683 | oopsseed の TopicItemGraph 形へ投影 |
| `SourceVaultKGView` / `TreeView` / `PlanView` | 2687-2708 | Dataset (行数は `$SourceVaultKGViewMaxRows` = 200 まで) |
| `SourceVaultKGVisualize[kg, opts]` | 3081-3128 | 図 (Graphics)。View: Story / Sections / Focus / Graph / Hierarchy |
| `SourceVaultKGLegend[lang, perRow]` | 3130-3159 | 凡例 |

**無いもの (Grep で確認)**: グラフをまたぐノード検索の関数は無い。`SourceVaultKG\w*(Search|Find|Query|Lookup|Index)` に当たる名前は `SourceVaultKGBackgroundSearch` だけ (6 件、すべてこの名前)。

---

## 4. いまあるグラフ・リンク・類似度・索引の仕組み

### 4.1 1 つのグラフの中

- **決定的な構造**: `Contains` (文書の節の構造)、`Order` (出現順)、`Toc.Children` (目次)。`SlideGraphSeed` が和訳ノートの見出し → Section、段落 → Concept、図 → Figure、式 → Equation を決定的に作る (SW.wl:14375-14519)。
- **LLM が提案する辺**: 抽出・推敲・周辺知識の差分 JSON、`SlideGraphLink` (節どうしの辺。一覧に無い Id・決まった種類以外・自分への辺・重複・発表の順に逆らう順序辺を落とし、節の数の 2 倍で頭打ち、`Origin -> "Link"` と `Note` を付ける。SW.wl:13297-13342)。
- **順序木**: 順序辺だけのグラフを作り、閉路は `Weight × Confidence` が最も弱い辺から切る (KG.wl:1021-1042)。Kahn 法で線形拡張、右背骨貪欲で親を選ぶ (親和度 = Weight × 種別の Affinity − 0.02 × 深さ、KG.wl:1100-1145)。部分木は線形拡張の連続区間になる。
- **関連度**: 辺の Weight を両向きに取った表 (KG.wl:1045-1049)。`Coherent` 戦略と図の継承に使う。埋め込みベクトルは使っていない (`FeatureExtract|Nearest|TFIDF|BM25` 0 件)。

### 4.2 グラフをまたぐもの

| 仕組み | 何と何を結ぶか | 決定的か類似か | 根拠 |
|---|---|---|---|
| `BackgroundRef -> "bg:<slug>"` | 各 KG の Background ノード → 共有 bg レコード。逆向きは bg レコードの `Graphs` (GraphId のリスト) | **類似**: ラベルと別名の文字 bigram の Jaccard 係数 ≥ 0.6 (NFKC・小文字・文字と数字だけ、KG.wl:289-300)。既に `BackgroundRef` がありファイルがあれば決定的 (2487-2488) | KG.wl:2481-2508 |
| `SourceVaultKGCompose` | 複数の KG を 1 つに写す。Id を `<gid>/<id>`、bg は 1 つに統合、各 Root を `survey` 根の子、論文順 (または Year 順) に `Precedes` | 決定的 | KG.wl:2397-2460 |
| 論文間の `RelatedTo` | 同じ bg ノードから `Prerequisite` を受ける、**別の論文の**ノードの対。Weight = `CrossWeight` (0.3)、`EvidenceRefs -> {bg の Id}` | 決定的 (ただし元の bg の照合は類似) | KG.wl:2446-2453 |
| `SourceVaultKGImportNodes` | 別の KG のノード (と Contains の子孫・中の辺) を**写す**。元は `Origin -> <|Graph, Id|>`。`Links` が写し先のノードを指していれば `Supports` (Weight 0.6) | 決定的。ただし写しであって生きた参照ではない | KG.wl:1517-1560 |
| ノードの `Links` (`"<GraphId>#<Id>"`) | 計算ノートの単位 → KG のノード | 決定的 (書き手が指定) | KG.wl:1550、SW.wl:14235 |
| Subgraph の `Parent` + `Selection` + `Overlay` | 発表 (部分 KG) → 母体 KG のノード集合。読むたびに母体から実体化 | 決定的・生きた参照 | KG.wl:644-675 |
| `Sources` / 資産の `Ref` / `Source.Ref` | KG・ノード → 素材 (ノートブック・PDF・`sv://computenb/…`・過去デッキ) | 決定的 | KG.wl:1512-1513 |
| `SourceVaultKGSuggestPastSlides` | 周辺知識ノードのラベル → KB の過去スライド (Score ≥ 1.5、2 件まで) | 類似 (KB の検索)。提案を返すだけで辺は作らない | KG.wl:2522-2536 |

合成の細部 (KG.wl:2403-2453):
- 周辺知識ノードで `BackgroundRef` があるものは Id を `bg:…` に付け替え、Layer を `Shared` にする。2 つ目以降の論文の同じ bg は Importance の最大・Domains と Aliases の和集合だけを足す。
- 本文ノードには `Graph -> 元 GraphId` を付け、`Order` を `論文の番号 × 10000 + 元の Order` にずらす。
- ノードの `BackgroundRef` は `bg → ノード` の `Prerequisite` (Weight 0.6) の辺に落とす。
- 共有 bg への `Contains` は最初の論文のものだけ残す。
- 合成のあとは単一の KG と同じに III〜VI が動く。`SlideGraphSurvey` が入口で、合成 KG も `graphs/` に保存する (SW.wl:14071-14083)。

### 4.3 索引・キャッシュ

- 永続の索引は無い。`SourceVaultKGList` は `graphs/*.json` を全部読む (KG.wl:602-610)。`SourceVaultKGBackgroundList` は `bg-*.json` を全部読む (2467-2469)。
- 評価中だけのキャッシュ: 領域名の正規化 `$kgNormKeyCache` (2 万件で捨てる) と別名索引 `$kgAliasIndex` (別名辞書のハッシュで作り直す) (KG.wl:908-923)。
- `iKGNodeIndex[kg]` = `<|Id -> node|>` を呼ぶたびに作る (KG.wl:494)。

### 4.4 表示

`SourceVaultKGVisualize` の View (KG.wl:3096-3126):

| View | 配置 | 大きさ | 既定の辺の群 |
|---|---|---|---|
| `Story` (既定) | 根の直下の節を話の順に横の列、節の中身を縦、どの節にも入らない周辺知識は下の帯 (KG.wl:2878-2947) | 幅 = 38 × (2.6 × (列数 + 2) + 0.8) px、行の高さ 0.62。上限なし | Order / Prerequisite / Support |
| `Sections` | 節を横一列、節をまたぐ辺を弧 (太さ = 本数)、節の円の大きさ = ノード数 (2950-3006) | 幅 = 44 × (1.7 × (節数 + 1) + 1.8) px | Order / Prerequisite / Support / Related |
| `Focus` | 選んだノードから半径 1〜3 (上限 3、3117) の近傍をばねモデル (3009-3023) | 40 ノード以下 700 px、超えると 1100 px | 全部 |
| `Graph` | 全ノードをばねモデル (`SpringElectricalEmbedding`) | 同上 | 全部 |
| `Hierarchy` (v1.44) | 順序木 (目次) を 1 ノード 1 行で字下げ (3029-3079) | 幅 860 px、高さ 22 × 行数 | — |

色 = Kind、形 = 層 (本文 丸 / 周辺知識 四角 / 関連研究 菱形 / 節 角丸)、大きさ = Importance、赤枠 = 未推敲、右上の点 = 図、左上の点 = 質疑応答、薄い = 隠す・枝刈り、`"Plan"` を重ねると枚番号 (KG.wl:2710-2716, 2832-2847)。ノードごとに `Tooltip`、`"OnClick" -> f` を渡すと `EventHandler[…, {"MouseClicked" :> f[id]}]` (2857-2859)。

**ノード数が増えたときの限界** (コードから読み取れること):
- どの View も全ノード・全辺を 1 枚の `Graphics` の素片にする。詳細度の切り替え・集約・ズーム・パン・仮想スクロールは無い。ノードと辺の 1 つずつに `Tooltip` が付く。
- `Graph` / `Focus` の辺の選別は `MemberQ[ids, …]` (KG.wl:3010) で 辺数 × ノード数。ばねモデルの配置は毎回計算する。画像は最大 1100 px 固定なので、数百ノードで点と線が重なる。
- `Story` は節の数に比例して横に伸びる (発表用の部分 KG で 40 列近く並んだので、列を根の直下の節だけにした。KG.wl:2883-2885)。
- `SourceVaultKGGraph` は `LayeredDigraphEmbedding`。Dataset の View は 200 行で切る。
- 実績のある大きさは 1 グラフ 166 ノード程度 (KG.wl:909, 1026)。数千ノード以上で試した形跡は無い。

---

## 5. PrivacyLevel / AccessLevel / 暗号化の扱い

- **PL は 2 か所**: グラフの `PrivacyLevel` と各ノードの `PrivacyLevel` (どちらも 0〜1、既定 0.0 = 公開論文)。辺には無い。`iKGPL[kg]` = グラフと全ノードの最大 (KG.wl:279-281)。
- **出口で記録する**: 保存先を読む関数と、KG の中身を PL を持たない形 (Dataset / Graphics / Graph / JSON / アウトライン / プロンプト) にする関数は `iKGResult[x, pl]` → `SourceVaultPrivateResult[x, pl]` を通る (KG.wl:273-284)。値の形は変えず、PL を記録してセルに印を付ける (SourceVault_privacy.wl:72-74)。privacy が読み込まれていなければ素通し。
- **契約の登録** `iKGRegisterPrivacyContracts` (KG.wl:3166-3212): Private 21 関数 (`Sources -> {"knowledgegraph"}`、Exit は Result)、Internal 34 関数 (KG を返す変換 10、構造だけ 14、その他 10)、Public 4 関数 + 設定 7。読み込み順は privacy (SourceVault.wl:16675) が KG 層 (16793) より前。
- **スライドへの出口だけが fail-closed**: `SourceVaultKGPlan` は `PrivacyLevel > ReleaseCeiling` (既定 0.5) のノードを `Withheld` にして、枚・詰め込み・前提の修復のどれにも使わない (KG.wl:1621-1624, 1702, 1710)。`SourceVaultKGTocPlan` も同じ (1424, 1485, 1494)。`iKGVisibleQ` は 0.5 を直書き (1165-1166)。アウトラインは計画に載ったノードしか持たない。
- **図と一覧は絞らない**: `SourceVaultKGVisualize` / `View` / `Graph` は PL の高いノードも描き、結果全体の PL を記録するだけ。見る側のアクセスレベルでノードを落とす仕組みは無い。
- **PL の伝わり方**: Subgraph = max(部分 KG, 母体) (KG.wl:670)。合成 = 元の KG の最大 (2456)。取り込み = ノードの PL をそのまま持ち込む (1542)。共有 bg のレコードは元ノードの PL を持ち、`BackgroundList` は全レコードの最大を記録 (2470)。`SuggestPastSlides` = max(KG, 提案したデッキの KB ソースの PL、不明なデッキは 1.0) (2512-2520)。`KGList` = 一覧にあるグラフの最大 (「非公開のグラフは題名も非公開」、600-611)。
- **AccessLevel・暗号化・関所**: `atrest|encrypt|SVEF|AccessLevel` は 0 件。KG の JSON は平文で、保存時の暗号化 (SourceVault_atrest) にも、アクセスレベル別の索引 (文書 16) にもつながっていない。
- LLM へ本文を渡す経路の判定 (PL ≥ 0.5 は私的モデルだけ、など) は `SW.wl` 側 (例 `iSWRefinePrivacy`、SW.wl:17397)。KG 層はプロンプトの文字列に PL を記録するところまで。
- 来歴: `SourceVaultProvBackfill` 系が KG をグラフごとに 1 Entity (`Kind -> "KnowledgeEdge"`、`LogicalRef -> "sv://kg/<gid>"`、Taints `prov:backfilled` / `prov:incomplete`) として記録する。辺ごとの生成元は「不明」と明記 (SourceVault_integrity.wl:1468-1489)。

---

## 6. the KG に再利用できる部品

### そのまま使えるもの

- **辺のレコード形と 11 種の辺種別表** (`$SourceVaultKGEdgeKinds`、KG.wl:127-138)。`Cites` / `RelatedTo` / `Supports` / `Explains` / `Contrasts` はグラフをまたぐ辺の種類にそのまま使える。`Weight` / `Confidence` / `EvidenceRefs` / `Origin` / `Note` は「誰がどの根拠で付けた辺か」の最小の器になる。
- **`<GraphId>#<Id>` の書式** (KG.wl:1550) と **`sv://kg/<gid>`** (SourceVault_integrity.wl:1480)。合わせて `sv://kg/<gid>#<id>` をノードの共通の番地にできる (解決する関数は新設が要る)。
- **共有 background 層** (KG.wl:2462-2508): 「1 ノード 1 ファイル・追記で共有・`Graphs` で逆引き」は、グラフをまたぐ中継ノードの実例。565 件が既にある。
- **Subgraph の仕組み** (KG.wl:616-821): 「母体は複写しない・選んだ Id の集合 + 上書き + 自分のノード」は、the KG の上に作業用の眺めを切り出す型としてそのまま使える。`Selection` + `Title` + `Description` + `Parts[{Label, Gist, Role, Members}]` は**タグと要約の付いたノード集合 = 超辺**そのもの。
- **`SourceVaultKGImportNodes`** (KG.wl:1515-1560): 過去の KG・計算ノートの単位を新しいデッキへ持ち込む経路。`Origin` で元をたどれる。
- **`SourceVaultKGCompose`** (KG.wl:2397-2460): Id の名前空間化と bg の統合。少数の KG を 1 つにまとめる用途ならそのまま。
- **`SourceVaultKGList` / `SourceVaultKGSubgraphs` / `SourceVaultKGBackgroundList`**: 一覧の取得。
- **privacy の出口の型** (`iKGPL` / `iKGResult` / 契約の登録、KG.wl:273-284, 3166-3212): the KG の新しい公開関数も同じ型で書ける。
- **`SourceVaultKGVisualize` の `Focus` 表示と `"OnClick"`** (KG.wl:3110-3119, 2857-2859): 補助 View の「近傍だけ描いて、押したら移る」の部品。凡例・色・形の決まりも流用できる。
- **`SourceVaultKGToTopicItemGraph`** (KG.wl:2675-2683): oops のトピックグラフと同じ形へ落とす変換。メール・oops 側のグラフと形をそろえる足場。
- **文字 bigram の類似** (`iKGBigramSimilarity`、KG.wl:296-300): 候補を挙げる安い一次ふるい。

### 薄い変換で使えるもの

- **ノード → the KG のノード**: `<|"Ref" -> "sv://kg/<gid>#<id>", "Graph" -> gid, "Kind", "Layer", "Label", "Gist"/"Summary", "Domains", "Aliases", "PrivacyLevel" -> max(グラフ, ノード), "Source", "Assets"|>` に写すだけ。`bg:` ノードは gid なしの共通ノード。
- **層の対応**: `Layer` Paper → その資料の本文、Background → 資料に付いた周辺知識、Shared (`bg:`) → グラフをまたぐ中継。`Kind` の Section / `Toc` / `Cluster` は「入れ物」なので、the KG では超辺 (または階層) として扱うのが自然。
- **超辺に読み替えられる既存のもの**:
  - `Contains` の親と子の集合、`Toc.Children` (親 → 順序つきの子)
  - Subgraph の `Selection` と `Parts`
  - 計画の 1 枚 = `NodeId` + `Packed` (1 枚のスライドに載ったノードの集合、KG.wl:1704-1709)
  - 合成の `Members` (グラフの集合)、bg レコードの `Graphs`
  - `Narrative.Sequence` (話の順の列)
  - 集合の識別子の前例: 並べ替えた Id の SHA256 の先頭 16 桁 (`iSWLinkKey`、SW.wl:13278)
- **辺の対応**: 表示の群 (`$kgVizEdgeGroups`、KG.wl:2718-2723) の 5 つ (Order / Prerequisite / Support / Related / Contains) を the KG の粗い辺の分類に使い、細かい種別は属性に残す。順序辺 (`Order -> True`) はグラフの中の提示順の制約なので、グラフをまたぐ辺には `Order -> False` の種類 (Cites / RelatedTo / Supports / Explains / Contrasts) を使う。
- **`SlideGraphLink` の後始末** (SW.wl:13323-13342): LLM が挙げた辺を「知らない Id・決まった種類以外・自分への辺・重複」で落として頭打ちにする型は、グラフをまたぐ辺の提案にも使える。
- **`SourceVaultKGSuggestPastSlides`** (KG.wl:2511-2536): 「ノードのラベルで KB を引いて候補を返す」型。トップレベルの .wl からの呼び出しは 0 件なので、実経路での確かめが要る。

### そのままでは使えないもの

- **`SourceVaultKGValidate` を通る保存形に、グラフをまたぐ辺は入らない**。端点が同じグラフに無い辺は `DanglingEdge` で落ち (KG.wl:464-465)、辺の未知のキーは `KeyTake` で消える (414-415)。またぐ辺は別の置き場が要る。
- **順序木・計画・アウトライン** (III〜VI): 1 つの発表のための計算で、ノード数に対して 2 乗の処理が多い (8 節)。the KG 全体には掛けられない。部分 KG に切り出してから使う。
- **`Story` / `Sections` / `Graph` の表示**: 1 グラフ数百ノードまでの静的な図。巨大なグラフの一望には別の描き方が要る。
- **合成 (`Compose`) を全グラフに掛けること**: 写しを作るので元の KG の更新が反映されない。`Order` のずらし (× 10000)、根の `Precedes` の鎖はサーベイの発表のための細工。

---

## 7. the KG から見て欠けているもの

1. **グラフをまたぐ辺の置き場と API**。いまあるのは bg 経由の間接の結び付き、写し (`Origin`)、文字列の `Links` だけ。任意の 2 ノード (別のグラフ、またはメール・oops の段落) を結ぶ辺を足す・消す・一覧する関数は無い。
2. **双方向の参照**。`Origin` は写し先 → 元の片方向。元の KG からは「どのデッキで再利用されたか」が分からない。逆引きがあるのは bg の `Graphs` だけ (それもノードでなくグラフの単位)。`Cites` はあるが被引用の索引は無い。
3. **超辺の型**。ノード集合にタグ・要約を付けて保存する共通の器が無い (Subgraph・Toc・計画の枚がそれぞれ別の形で持っている)。集合の Id の決まりも無い。
4. **共通の ID・URI と解決器**。`sv://kg/…` を解く関数が無い。ノード Id はグラフごとで、`root` / `part_1` などは全グラフで重なる。GraphId もファイル名 (slug) と 1 対 1 でない。
5. **ノードの検索**。グラフをまたいでラベル・本文・領域でノードを探す関数が無い。KG のノードは `SourceVault_searchindex` / `SourceVault_kb` の索引にも入っていない (トップレベルの .wl の参照は 4 ファイルだけ)。MCP からも読めない。
6. **類似の質**。照合は文字 bigram の Jaccard だけ (日本語と英語のラベルは結び付かない、言い換えに弱い)。bg の照合は `"ja"` のラベルを優先して取る (KG.wl:2486)。埋め込み・語彙索引は使っていない。
7. **辺の来歴**。辺に作成時刻・作成者 (LLM / 所有者 / 決定的な規則)・確認の状態が無い。`Origin` と `Note` の文字列だけ。integrity も「辺ごとの生成元は不明」としている。
8. **時刻と履歴**。グラフ単位の `UpdatedAtUTC` と history の丸ごとの写しだけ。ノード・辺の単位の変更の記録が無いので、「追加し続ける」ための差分の同期・取り消しができない。
9. **関心の推定・現在地**。聴き手モデル (領域 → 理解度) はあるが、所有者のいまの関心や開いているノートブックを KG の位置に結び付けるものは無い。開いているノートブックの集合・時刻をノードにする器も無い。
10. **補助 View**。KG 層の View は 1 つの KG を描く関数だけ。フォーカス中のノートブックに連動して関連を出す View、検索欄・チャット欄つきの View は無い (FE に触らない層なので、作るなら別モジュール)。
11. **アクセスレベル別の出し分け**。View の中でノードを PL で落とす仕組み、PL 別の索引・キャッシュが無い。保存は平文。
12. **並行の書き込みへの備え**。ロックもイベントログも無く、後から書いた方が勝つ。部分 KG の保存は母体のファイルも書く。
13. **グラフの種類の区別**。`Kind` の許可一覧に `Slides` が無いので、既存スライドから作った KG は Paper として保存される (8 節の罠 3)。the KG に載せるときの種類は `Sources[].Kind` (`SlideDeck`) や `Compute` の有無で見分ける必要がある。

---

## 8. 罠

1. **ファイル名は GraphId でなく slug**。`iKGSlug` は記号と大文字小文字を落とす (KG.wl:302-303, 571)。`cnb-1a2b3c4d` は `cnb1a2b3c4d.json` になり、`SourceVaultKGLoad["cnb1a2b3c4d"]` でも同じファイルが読める。記号・大文字小文字だけが違う 2 つの GraphId は同じファイルに書かれ、黙って上書きする。48 字で切るので長い題名どうしも重なりうる。the KG の鍵には、ファイル名でなく JSON の中の `GraphId` を使う。
2. **Validate が黙って落とす・丸める**。端点の無い辺・自己ループ (464-465)、辺の未知のキー (414)、未知の辺種別 → RelatedTo (401-403)、未知のノード Kind → Concept (358)、未知のグラフ Kind → Paper (448)。落としたことは `Warnings` にしか残らない。
3. **`Kind -> "Slides"` は Paper になる**。`SlideGraphFromSlides` は `"Kind" -> "Slides"` で `SourceVaultKGFromJSON` を呼ぶ (SW.wl:20327) が、許可一覧 (KG.wl:448) に無い。コードを読んだ限りの結論で、保存済みのファイルでは未確認。
4. **1 言語だけのテキスト連想は文字列に畳まれる** (KG.wl:332, 339)。`<|"en" -> "…"|>` だけのノードは次の Validate で素の文字列になり、主言語の文として扱われる。`PrimaryLanguage` は毎回グラフの `Language` で上書き (376)。
5. **`SourceVaultKGMerge` はテキスト以外のキーを丸ごと上書き** (542-543)。`Assets` や `Source` を差分に入れると、足すのでなく置き換わる (`Aliases` と `Domains` だけ和集合、544-545)。
6. **部分 KG の保存は母体を書き換える** (KG.wl:714-718)。部分 KG の側でノードの本文や資産を直して保存すると、母体のファイルと母体の history が更新される。母体から消えたノードは `Selection` から黙って消える (657-658)。母体が読めないと部分 KG は Failure `NoParentGraph` (650-652)。
7. **読み込みのたびに全件**。`SourceVaultKGList` は全 JSON を読んで解析する (いま 30 個・6.6 MB)。`SourceVaultKGBackgroundSearch` は呼ぶたびに bg の 565 ファイルを全部読み、`SourceVaultKGBackgroundLink` はそれを Background ノードの数だけ繰り返す (KG.wl:2473, 2489)。Dropbox の下なので、読み損ねると 0.05 秒 × 5 回の再試行が入る (183-214)。View の `Dynamic` の中から呼ばない。
8. **2 乗の処理**。`MemberQ[ids, …]` を辺ごとに (464, 3010)、`SourceVaultKGNode` は線形探索 (490-491)、`AppendTo` の繰り返し、`SortBy[ready, …]` を 1 ノードずつ (1091)。コメントに「166 ノードで計画 1 回に約 6 秒 → キャッシュで 0.1 秒台」とある (908-910)。1 グラフ数百ノードが前提。
9. **`iKGNodeIndex` が 2 回定義されている** (KG.wl:493 と 494)。同じ左辺なので後の定義だけが生きる (493 は死んだコード)。
10. **`FindCycle` は重みつき多重グラフで評価されずに返る** (15.0 実測、KG.wl:1024-1027)。(From, To) ごとに 1 本にして組み、だめなら強連結成分から閉路を探す (1003-1019, 1034)。Graph を自分で組むときは多重辺を避ける。
11. **共有 bg への書き込みは `BackgroundLink` の副作用**。戻りの kg を保存しなくても、bg のファイルは書かれる (KG.wl:2497, 2503)。既存の bg に連結するとき、連結した側のラベルと別名が bg の `Aliases` に足されるが、bg の `PrivacyLevel` は上がらない (2496)。PL の高い KG の周辺知識の語が共有の側に残りうる (コードを読んだ限り。実データでは未確認)。
12. **bg の照合は類似**。0.6 以上で自動的に同じノードとして結ぶ。所有者の方針「決定的なリンクがあるものを類似で結び付けない」「類似での自動のまとめは連鎖させない」(メモリの feedback) と向きが違う既存の箇所。the KG で同じことをグラフの間に広げるなら、提案止まりにするかを決める必要がある。
13. **合成の細工**。`Order` を `論文の番号 × 10000 + Order` にずらす (KG.wl:2412)。bg ノード自身にも `BackgroundRef → 自分` の Prerequisite が作られ (2423-2424、フィルタが無い)、Validate で `SelfLoop` として落ちる前に論文間 RelatedTo の対の計算 (2448-2452) に入るので、bg と本文ノードの RelatedTo も付きうる (コードを読んだ限り。未検証)。
14. **history は増える一方** (336 ファイル・約 100 MB、Dropbox 同期)。同じ秒に 2 回保存すると history の同じ名前に上書きする (KG.wl:585-586)。
15. **文字化けの入口の修復** (KG.wl:232-251)。連想に `ReplaceAll` を掛けるとキーにも当たって未評価の式が残る (247 のコメント)。値だけをたどる。
16. **.wl の日本語エスケープは大文字と小文字が混じる**。大半は `\:306f` (小文字) だが、v1.60 の usage (KG.wl:65-68) は `\:306F` (大文字)。Grep は大文字小文字を無視する。
17. **後から読まれるパッケージの公開シンボルは完全修飾で書く**。KG 層は `SourceVault.wl` の読み込み列の途中 (16793) で読まれる。先に読まれるファイルから `SourceVaultKG*` を素で書くと `SourceVault`Private`` の別シンボルになる (メモリ: sourcevault-catalog-core-view-split と同じ型)。KG 層の側も他モジュールは `DownValues` を見てから呼ぶ。
18. **公開関数を足したら privacy の契約まで**。`iKGRegisterPrivacyContracts` (3166-3212) に Class を登録しないと Source 監査で止まる (メモリ: 公開関数を足したら privacy の契約とレビューまで)。
19. **表示は View を返すだけ**。`"OnClick"` の `EventHandler` は FE で評価される。重い計算 (順序木・計画) を押したときに同期で走らせない (メモリ: View の Dynamic の中で一覧を計算しない / 所有者に渡す式に長い同期処理を入れない)。
20. **WL の代入の罠**: `nodes[[1]]["Summary"] = x` は黙って効かない。`nodes[[1, "Summary"]] = x` と書く (メモリ: slide-knowledge-graph-generation)。
21. **試験の決まり**: `test codes/SourceVault_knowledgegraph_test_src.wls` (UTF-8 の正本、`check[` 165 行) と、それを `\:XXXX` にした `…_test.wls` (実行する方) の対。読み込んだあと `$SourceVaultKGRoot` を `$TemporaryDirectory/kgtest-<8 桁>` に向けて隔離する (試験の 14-16 行)。`api` の「84 チェック」は古い。カーネルの席が足りないので、走らせる回数を絞る。
22. **呼び出しの無い関数**: `SourceVaultKGList` / `SourceVaultKGBackgroundSearch` / `SourceVaultKGSuggestPastSlides` / `SourceVaultKGToTopicItemGraph` は `SW.wl` から 0 回 (`KGList` は integrity からだけ)。実経路で使われてきた関数ではない。

---

## 9. 未確認の点と、次に確かめるとよいこと

- **実データの中身**: 30 個の KG の `Kind` の内訳 (Paper / Scenario / Notebook / Subgraph / Survey)、ノード数・辺数の分布、`BackgroundRef` の付いているノードの割合、bg の `Graphs` が 2 つ以上のもの (= いま既にグラフをまたいでいる結び目) の数。`SourceVaultKGList[]` と bg の集計を所有者の環境で 1 回走らせれば分かる (中身は読んでいない)。
- **罠 3 (Slides → Paper)・罠 11 (Aliases の PL)・罠 13 (合成の bg の自己辺)**: コードを読んだ限りの結論。小さな KG での試験で確かめるとよい。
- **`sv://kg/<gid>` を解く関数**: トップレベルの .wl には無い (1 件だけ)。`SourceVaultResolveReference` に種類を足せるかは、その実装 (別の調査の領域) を見てから。
- **`SW.wl` 側の関係づけ・再利用・同期** (`SlideGraphLink` / `SlideGraphReuse` / `SlideGraphSync` / `SlideGraphFromSlides` / `SlideComputeGraph`): KG のスキーマに関わる所だけを見た。入口・パレット・非同期の流れは SlideWorkflow の調査の領域。
- **KB (Graph-RAG) との関係**: KG 層は `SourceVaultKBSearch` を引くだけで、KG のノードを KB に入れてはいない。KB の索引に KG のノードを載せられるかは `SourceVault_kb.wl` 側の確認が要る。
- **`WLFigure` 資産**: 計画の図の判定に名前が出るだけで、作る側は未確認。
- **Wolfram 15 のハイパーグラフ関連の関数**: KG 層は使っていない (`hypergraph|HyperEdge|WolframModel` 0 件)。使える関数の調査は別の領域。
- **次の一歩の案**: (a) またぐ辺と超辺を KG の JSON の外 (別のストア) に持ち、端点を `sv://kg/<gid>#<id>` / `bg:<slug>` で指す。(b) 既存の KG は書き換えず、`SourceVaultKGList` + `SourceVaultKGLoad` から the KG のノード表を作る読み取り専用の変換を先に作る。(c) bg の 565 件と `Origin` / `Links` / Subgraph の `Selection` から、いま既にある「またぐ関係」を初期の辺・超辺として取り込む。
