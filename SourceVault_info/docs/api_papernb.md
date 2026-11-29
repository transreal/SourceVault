# SourceVault_papernb API リファレンス

取り込み済みソース (`src-…` / `sv://snapshot/…` / `arxiv:…` / URL。論文 PDF と種別 web の Web ページ) と Eagle の PDF (`sv://object/eagle-<id>` / `eagle:<id>`、`SourceVaultEagleObjectInfo` で item の実ファイルと実効 PL に解決。SourceId は無いので登録簿は正準 URI で引く) と、documentation_paper2nb.wl で作った翻訳ノートブック (PDF は `DocImportPaper`、HTML / テキスト / Markdown は `DocImportWebPage`) を対応づける登録簿。

**翻訳ノートブック (2026-10-12、旧称「和訳ノートブック」)**: 訳先は `$Language` (`"TargetLanguage"` で変更可)。原文の言語 (`DocPaperDetectLanguage`) が訳先と同じなら翻訳せず構造化だけ行う。登録は (ソース, TargetLanguage) ごとに 1 件なので、多言語の利用者がそれぞれの言語の翻訳ノートを同じソースに持てる。TargetLanguage が空の古い登録はどの言語にも合う。中国語の簡体/繁体は同じ言語とみなす (言語名の比較は大文字小文字・空白・`-`・`_` を無視)。コンテキスト `SourceVault\`` (private `` `PaperNBPrivate` ``)。service-loadable (FrontEnd / NBAccess / documentation は DownValues guard の弱結合)。同ファイルは計算ノート (素材から作った Mathematica の計算と結果のノートブック) の登録簿も持つ (後述)。ロードは `Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_papernb.wl"]]`。

関連パッケージ: [SourceVault](https://github.com/transreal/SourceVault)、[SourceVault_eagle](https://github.com/transreal/SourceVault_eagle)、[SourceVault_oapdf](https://github.com/transreal/SourceVault_oapdf)、[SourceVault_privacy](https://github.com/transreal/SourceVault_privacy)、[documentation](https://github.com/transreal/documentation)、[documentation_paper2nb](https://github.com/transreal/documentation_paper2nb)、[NBAccess](https://github.com/transreal/NBAccess)、[claudecode](https://github.com/transreal/claudecode)、[SlideWorkflow](https://github.com/transreal/SlideWorkflow)。

**PL の継承**: 生成ノートブックは元ソースの `PrivacyLevel` を継承する。`CloudPublishable` 宣言 = PL < 0.5 (NBAccess`NBSetCloudPublishable でファイルに書く。NBAccess の経路規則 `NBPrivacyLevelToRoutes` と同じ境界)。翻訳の LLM 経路も PL で決める: PL < 0.5 は既定 (Claude Code CLI / パレットのモデル)、PL ≥ 0.5 は `$ClaudePrivateModel` のみ (未設定なら fail-closed で Failure)。さらに生成の開始時に 1 回、実際の送信先がその PL を扱えるかを確かめ、扱えなければ生成しない (rule 107。Subnet を信用していない同じ LAN の別機は上限 0.25 で、localhost は常に通る)。ローカル PDF パスを直接 `DocImportPaper` に渡す従来の呼び方は PL を継承しない (宣言なし)。

**戻り値の privacy exit**: SourceVault_privacy.wl がロードされていれば、登録 entry・一覧・Dataset・既定パス (題名を含む場合)・登録/生成/オープンの戻り値は `SourceVaultPrivateResult[値, PL]` を通る (値は変わらない。一覧は entry の PL の最大)。行ごとに呼ぶパス引き `SourceVaultPaperNotebook` / `SourceVaultComputeNotebook` と PL を返すだけの `SourceVaultSourcePrivacy` は通さない。

保存: `SourceVaultCoreRoot[]/papernb/registry.json` (Version 1, Entries) と `papernb/<題名>_<SourceId>.nb` (既定のパスを別の言語の登録が使っていれば `<題名>_<SourceId>_<言語>.nb`)。`File` は root 内なら相対パス (Dropbox の root は PC ごとに違う)。登録簿 JSON は一時ファイル経由のアトミック書き込み (Dropbox 向けにリトライ)、読みはファイル更新日でキャッシュ。

## 定数

| 記号 | 既定 | 意味 |
|---|---|---|
| `$SourceVaultPaperNBRoot` | Automatic | 保存先 (テストでは隔離ディレクトリ)。Automatic = `SourceVaultCoreRoot[]/papernb`、無ければ `LOCALAPPDATA/SourceVault/papernb` |
| `$SourceVaultComputeNBRoot` | Automatic | 計算ノート登録簿の保存先。Automatic = `SourceVaultCoreRoot[]/computenb`、無ければ `LOCALAPPDATA/SourceVault/computenb` |

## 関数

### SourceVaultPaperNotebookRoot[] → String
登録簿と生成ノートブックの保存ディレクトリ (無ければ作る)。

### SourceVaultPaperNotebook[ref, opts] → path | Missing
登録済み翻訳ノートブックの絶対パス。`SlideWorkflow` の文献解決 (`iSWSourceNBPath` / References の `"Notebook"` キー) と `SourceVaultResolveReference[..]["Notebook"]` がこれを引く。未登録は `Missing["NotRegistered"]`、ファイル無しは `Missing["NoFile", path]`。
Options: "Language" -> Automatic (`$Language` の訳を優先し、無ければ他の言語の登録 = 文献解決が途切れない) | "English" 等 (その言語の登録だけ。無ければ言語が空の古い登録。一覧の列と「訳」ボタンは `"Language" -> $Language` で引く)

### SourceVaultPaperNotebookEntry[ref, opts] → Association | Missing
`<|"SourceId", "URI", "File", "Notebook" (絶対パス), "Title", "PrivacyLevel", "CloudPublishable", "TargetLanguage", "SourceLanguage", "Translated", "Format" (pdf / html / markdown / text), "PDFSourceId", "Status", "FailedPages", "Pages", "CreatedAtUTC", "UpdatedAtUTC"|>`。まず登録簿を ref の SourceId / URI / PDFSourceId で引き、見つからない時だけ参照解決を通す (再帰しない)。Eagle の正準 URI (`sv://object/eagle-<id>`) は登録簿のキーそのものなので、見つからなくても参照解決はしない (一覧が PDF の行ごとに引くため、ライブラリからの item の読み直しを避ける)。"Language" は SourceVaultPaperNotebook と同じ。
Options: "Language" -> Automatic

### SourceVaultRegisterPaperNotebook[ref, nbPath, opts] → entry | Failure
既存ノートブックの登録。登録は (SourceId / URI, TargetLanguage) ごと: `"TargetLanguage"` を指定したらその言語の登録だけを差分マージ (無ければ追加。別の言語の登録は残る)、Automatic なら既存の登録 (`$Language` 優先、無ければ先頭) を更新する。戻り値は entry に `"Notebook"`, `"Declared"` を加えたもの。Failure: `NoFile` / `SaveFailed`。
Options: "PrivacyLevel" -> Automatic (元ソースから。解決できなければ 1.0。[0,1] に clip), "Title" -> Automatic (元ソースの題、無ければ登録済み/ファイル名), "TargetLanguage" -> Automatic (新規なら `$Language`), "SourceLanguage" -> Automatic, "Translated" -> Automatic, "Format" -> Automatic (元ソースのファイルの拡張子から), "PDFSourceId" -> Automatic (論文ページを OA PDF から作ったときの PDF のソース。登録の照合に使う), "Declare" -> True (`NBSetCloudPublishable`。NBAccess 無しなら `"Declared" -> "Skipped"`、失敗は `"Failed"`), "Status" -> "OK", "FailedPages" -> {}, "Pages" -> Automatic

### SourceVaultUnregisterPaperNotebook[ref, opts] → True | False
登録を外す (ファイルは消さない)。
Options: "Language" -> Automatic (SourceVaultPaperNotebookEntry が返す 1 件) | 言語名 | All (そのソースの全言語)

### SourceVaultPaperNotebooks[] → {entry..}
登録一覧 (各 entry に "Notebook" 付き)。

### SourceVaultPaperNotebooksView[] → Dataset
列: SourceId, Title, PL, Public, Language (訳先), From (原文の言語), Translated, Format, Status, Exists, Updated, Notebook。

### SourceVaultPaperNotebookPath[ref] → String
### SourceVaultPaperNotebookPath[ref, lang] → String
新規生成の既定パス `<root>/<安全化した題名>_<SourceId>.nb` (題名が無ければ `<SourceId>.nb`。SourceId の無い Eagle は `eagle-<id>`)。2 引数は言語名付き `<root>/<題名>_<SourceId>_<lang>.nb` (既定のパスを別の言語の登録が使っているとき Make が使う。lang が空なら 1 引数と同じ)。

### SourceVaultSourcePrivacy[ref] → Real
元ソースの PL (解決不能は 1.0)。

### SourceVaultMakePaperNotebook[ref, opts] → entry | Failure
訳先 (`"TargetLanguage"`、既定 `$Language`) の登録があってファイルがあれば生成せず返す (`"Status" -> "Existing"`、FE なら開く。別の言語の登録しか無ければ新しく作る)。無ければ元ソースのファイル形式で振り分けて生成し登録する: PDF → `DocImportPaper`、HTML / テキスト / Markdown (種別 web のソースの raw snapshot) → `DocImportWebPage` (`"BaseURL"` = ソースの URL、`"Title"` = ソースの題)。共通に `"OutputPath"` (作り直しはその言語の登録のファイル、新規は既定パス・衝突時は言語名付き), `"Open" -> False`, `"Save" -> True`, `"TargetLanguage"`, `"CloudPublishable" -> (PL < 0.5)`, `Model -> PL 経路`, `Fallback`, `"Verbose"` を渡す。上記以外のオプションは変換関数へ渡す (`"Pages"` / `"Reconstruct"` / `"Translate"` / `"Images"` / `"MaxImages"` …。`"OutputPath"`/`"Save"`/`"CloudPublishable"` は無視)。`Model` / `Fallback` は `ClaudeCode`Model` / `ClaudeCode`Fallback`。PL ≥ 0.5 では Model は `$ClaudePrivateModel` が既定 (`{provider, model, ..}` の明示指定はそれを使う)、Fallback は False (PL < 0.5 の Fallback 既定はパレットの `GetPaletteFallback[]`)。登録には変換結果 (`Documentation`$DocPaperLastAnalysis`) の `SourceLanguage` / `Translated` / `FailedPages` と `Format` を記録する。
**論文ページは OA PDF から** (2026-10-12): web の HTML ソースにオープンアクセス PDF が結ばれていれば (SourceVault_oapdf.wl。未確認ならその場で `SourceVaultIngestOpenAccessPDF` で探して取り込む) PDF から `DocImportPaper` で作る (数式・図表・段組みが崩れない)。登録はページの SourceId のまま `"Format" -> "pdf"`, `"PDFSourceId" -> <PDF のソース>` を記録し、PDF のソースからも同じノートを引ける。PDF のソースから作った同じ言語のノートがあれば (`"Force"` でなければ) それを `Existing` で返す。PL はページと PDF の大きい方。
**送信先の確認** (rule 107): 経路のモデルを決めたあと、変換を始める前に 1 回、送信先がその PL を扱えるかを確かめる。既定の経路では `ClaudeCode`ClaudeResolvedModelSpec` で実際の送信先を解決して NBAccess (`NBModelCanHandleAccessLevel`) に問い、扱えなければ `Failure["AccessLevelExceeded", <|"PrivacyLevel", "Provider", "URL", "Limit", "Proximity"|>]` を返す (メッセージは `$Language` が Japanese なら日本語。同じ LAN の別機で Subnet を信用していないときはパレットの Subnet を「信用する」にするか自機のモデルに切り替えるよう案内する)。`Model` を `{provider, model, ..}` で明示指定したときは枠の上書きなので総合判定は省き、`ClaudeCode`ClaudeLocalLLMAccessCheck` で LAN の別機への上限だけを確かめる (claudecode が未ロードなら確かめない)。NBAccess が無い環境では確かめられないので PL < 0.5 だけ通し、PL ≥ 0.5 は `Failure["AccessCheckUnavailable", ..]`。
Options: "Force" -> False (作り直し), "Open" -> Automatic (False 以外で FE なら開く。既に開いているノートは前面へ出す), "Interactive" -> False (True かつ FE なら現在のノートブックに評価セルを書いて実行し NotebookObject か $Failed を返す。セルに入るのは ref だけで、"Force" -> True なら `SourceVaultRemakePaperNotebook["ref"]`、他のオプションは引き継がない。一覧の「＋ 翻訳NB」がこれ), "Verbose" -> True, "PreferPDF" -> Automatic (False = OA PDF があっても HTML から作る), "TargetLanguage" -> Automatic (= `$Language`)
Failure: `SourceNotFound` / `UnsupportedFormat` (PDF・HTML・テキスト・Markdown 以外) / `DocumentationNotLoaded` / `PrivateModelUnavailable` / `AccessLevelExceeded` / `AccessCheckUnavailable` / `ImportFailed` (変換が $Failed かファイルを作らなかった) / 登録の `SaveFailed`。

### SourceVaultRemakePaperNotebook[ref, opts] → entry | Failure
翻訳ノートブックが登録済みでも作り直し、同じファイルと登録を上書きする (`SourceVaultMakePaperNotebook[ref, opts, "Force" -> True]` と同じ。opts 内の `"Force" -> False` より優先)。LLM の利用制限などで欠けたノートの再生成に使う。作り直すのは `"TargetLanguage"` (既定 `$Language`) の訳だけで、他の言語の登録は残る。生成に失敗したとき (利用制限・接続失敗・全ページ失敗など) は Failure を返し、元のノートブックと登録はそのまま残る。一部のページだけ失敗したときは欠けたまま上書きし、登録の `"FailedPages"` に記録する。
Options: SourceVaultMakePaperNotebook と同じ
例: SourceVaultRemakePaperNotebook["src-…", "TargetLanguage" -> "English"]

### SourceVaultOpenPaperNotebook[ref] → NotebookObject | path | entry | Failure
`$Language` の翻訳ノートブックが登録済みでファイルがあれば開く (既に開いていれば前面へ。FE 無しならパス)、無ければ `SourceVaultMakePaperNotebook[ref, "Interactive" -> True]` (FE 無しならその場で生成する)。

## 計算ノート

1 本の論文ではなく複数素材 (論文・SourceVault の文書・KG のノード・過去のスライド) から作った計算ノートブックを管理する。Id = `cnb-<8桁>`、URI = `sv://computenb/<Id>`。セルの単位 (CellTags `"CNU:<unit>"`) は KG のノードになり、セルの並びは 1 つのストーリーとして KG (GraphId = Id、Kind Notebook) に入る (SlideWorkflow の SlideComputeGraph)。保存: `SourceVaultCoreRoot[]/computenb/registry.json` と `<題名>_<Id>.nb` (File は root 内なら相対パス)。

### SourceVaultComputeNotebookRoot[] → String
計算ノート登録簿と既定保存先のディレクトリ (無ければ作る)。

### SourceVaultComputeNotebookPath[title, id] → String
新規計算ノートの既定パス `<root>/<題名>_<Id>.nb` (題名が空なら `<Id>.nb`)。

### SourceVaultRegisterComputeNotebook[nbPath, opts] → entry | Failure
計算ノートの登録 (既存の登録は指定しない値を引き継いで更新)。戻り値は entry に `"Notebook"`, `"Declared"` を加えたもの。Failure: `NoFile` / `SaveFailed`。entry キー: Id, URI, File, Title, Sources, PrivacyLevel, CloudPublishable, Language, Units, Graph, Status, CreatedAtUTC, UpdatedAtUTC。
Options: "Id" -> Automatic (同じファイルの登録を引き継ぐか新規。Id / URI を指定可), "Title" -> Automatic (無ければ登録済み/ファイル名), "Sources" -> Automatic ({<|"Key", "Ref"|>..} 素材の locator。"Ref" の代わりに "Locator" も可。文字列リストも可。Automatic は登録済みを引き継ぐ), "PrivacyLevel" -> Automatic (登録のたびに素材の最大を計算。sv:// / src- / Eagle は解決した PL で解けなければ 1.0、計算ノート (URI / cnb- の Id) はその登録の PL (未登録は 1.0)、URL・arXiv・ファイル・KG ノードは 0、素材なしは 0。[0,1] に clip), "Language" -> Automatic (登録済み、新規は `$Language`), "Units" -> Automatic, "Graph" -> Automatic (ノートの KG、既定 Id), "Status" -> "OK", "Copy" -> False (True で登録簿の場所 `SourceVaultComputeNotebookPath[title, id]` へ写してそれを登録), "Declare" -> True (CloudPublishable の宣言)
例: SourceVaultRegisterComputeNotebook[nb, "Title" -> "題名", "Sources" -> {<|"Key" -> "a", "Ref" -> "src-…"|>}, "Copy" -> True]

### SourceVaultComputeNotebookEntry[ref] → Association | Missing
ref = Id / `sv://computenb/<Id>` / 登録したファイルのパス (`.nb`)。"Notebook" (絶対パス) 付き。未登録は `Missing["NotRegistered"]`。

### SourceVaultComputeNotebook[ref] → path | Missing
登録された計算ノートの絶対パス (未登録は `Missing["NotRegistered"]`、ファイル無しは `Missing["NoFile", path]`)。SlideWorkflow の文献解決が `sv://computenb/<Id>` をこれで引く。

### SourceVaultComputeNotebooks[] → {entry..}
計算ノートの登録一覧 (各 entry に "Notebook" 付き)。

### SourceVaultComputeNotebooksView[] → Dataset
列: Id, Title, Units, Sources, PL, Public, Status, Exists, Updated, Notebook。

### SourceVaultUnregisterComputeNotebook[ref] → True | False
登録を外す (ファイルは消さない)。ref は SourceVaultComputeNotebookEntry と同じ。

## 一覧との接続

`SourceVaultEagleView` の 1 列目にも PDF なら「訳」ボタン (`$Language` の訳が登録済みなら太字 = 開く、未登録 = 生成)。`SourceVaultSourcesView` / `SourceVaultArXivView` / `SourceVaultSummariesView` (`iSVRenderRowsGrid`) に「翻訳NB」列: `$Language` の訳が登録済み = 「▶ 翻訳NB」(開く)、未登録でファイルがある = 「＋ 翻訳NB」(生成、tooltip に訳先と継承する PL)。登録簿を引く参照は種別ごとに決まる: arxiv / web / local は SourceId、eagle (横断一覧の行) は PDF の item だけ正準 URI `sv://object/eagle-<id>` (`SourceVaultEagleView` の「訳」と同じ登録。画像などは空欄)、それ以外の種別は空欄。ボタンにはその参照だけを焼く。`DocImportPaper["src-…"]` も同じ経路に委譲する。

## 検証

`test codes/SourceVault_papernb_test.wls` (61、standalone。T10 = 言語ごとの登録、T11 = PDF / Web / 非対応形式の振り分け (documentation は stub)。SourceVault.wl 側の完全修飾と workflowcatalog との名前衝突、`SourceVaultResolveReference` との相互再帰も監視)、`slidegraph_test.wls` T11 (文献 `src-…` → 登録済みノートで Seed)。