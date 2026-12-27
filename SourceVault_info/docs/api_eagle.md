## 設定変数
### $SourceVaultEagleLibrary
型: String, 初期値: (未設定)
現在の Eagle ライブラリ (xxx.library フォルダ) の絶対パス。`SourceVaultEagleSetLibrary` で切替。
### $SourceVaultEagleAPIBase
型: String, 初期値: "http://localhost:41595"
Eagle ローカル API のベース URL。
### $SourceVaultEagleAPIToken
型: String|None, 初期値: None
Eagle API トークン (環境設定→開発者向け)。None なら付与しない。
### $SourceVaultEagleStoreRoot
型: String, 初期値: (未設定。実効値は PrivateVault/eagle)
Eagle 連携データ (ingest 対応表・summary・ファイルバックアップ) の保存先。
### $SourceVaultEagleOfflineRecheckSeconds
型: Integer, 初期値: 60
オンライン/オフライン判定の再チェック間隔秒。到達不能 NAS への繰り返しタイムアウトを防ぐ。
### $SourceVaultEagleMtimeTTL
型: Integer, 初期値: 5
mtime.json 再読込の間引き秒。大規模ライブラリで連続検索を高速化する。
### $SourceVaultEagleCacheSaveEvery
型: Integer, 初期値: 50
item キャッシュ自動永続化のしきい値 (変更 item 数)。
### $SourceVaultEagleAPIRecheckSeconds
型: Integer, 初期値: 10
Eagle API 死活確認の再チェック間隔秒。`SourceVaultEagleRefresh[]` で即時再判定。
### $SourceVaultEagleCloudPublishableTag
型: String, 初期値: "Cloud-Publishable"
クラウド要約を許可するタグ名 (大文字小文字無視)。このタグが付いた item は "Method"->Automatic の要約でクラウド経路を使い、summary record に PrivacyLevel 0.0 が記録される。クラウド経路は `$ClaudeModel` の provider 準拠: claudecode/未設定→Claude Code CLI、chatgptcodex/codex→Codex CLI (テキストのみ。画像/動画は Codex 未対応のため Claude Code CLI にフォールバックする)。anthropic/openai を明示した場合のみ課金 API を使う。また summary record に PrivacyLevel が無くても実効 PL に `$SourceVaultEagleCloudPublishablePL` (既定 0.45) の上限が適用され、MCP release gate (sourcevault_get 等) でクラウド開示可になる。Cloud-Publishable 付き item のサマリーノートでは NBMarkCellConfidential で confidential マークされたセル (confidential=True または privacyLevel > 0.5) を検索インデックス/Note フィールドから除外する。タグ無し item のノートは全文がローカル検索対象 (メタ情報はライブラリ既定 PL の fail-safe マーキングが前提)。
### $SourceVaultEagleCloudPublishablePL
型: Number, 初期値: 0.45
`$SourceVaultEagleCloudPublishableTag` 付き item の実効 PrivacyLevel 上限。summary record に per-item の "PrivacyLevel" を持たない item には 実効 PL = Min[ライブラリ既定, この値] が適用される。record 側の PrivacyLevel (`SourceVaultEagleSetSummaryPrivacy` またはクラウド要約時の 0.0) はこの上限より優先。非数値を設定するとタグによる PL 反映を無効化 (従来挙動 = ライブラリ既定のみ)。タグ無し item には一切影響しない (fail-closed)。
### $SourceVaultEagleNotebookStyle
型: String, 初期値: "SourceVault default.nb"
サマリー/フォルダ表示ノートブックの StyleDefinitions。
### $SourceVaultEaglePrivacyLevel
型: Number|Association, 初期値: 1.0
Eagle View/Dataset/Search/GeoView 出力セルの既定 PrivacyLevel。数値 (全ライブラリ共通) または `<|登録名orライブラリパス -> PL, "Default" -> PL|>` (決められなければ 1.0)。1.0 ではクラウド LLM へはスキーマのみ・ローカル LLM へは全文。0.5 以下ならクラウドにも全文可としてマークしない。Cloud-Publishable タグ付き item には `$SourceVaultEagleCloudPublishablePL` の上限が適用される。

## ライブラリ登録・管理
### SourceVaultEagleRegisterLibrary[name, path, opts]
Eagle ライブラリを名前付きで登録する。最初の登録は現在ライブラリになる。path は String。保存時に `{"$dropbox", "Eagle", "xxx.library"}` 形式のシンボリックパスへ正規化して `PrivateVault/eagle/libraries.json` に永続化し (次回セッションで自動復元)、`$dropbox` / `$onWork` 等の実パスが異なる PC でも同じ登録が使える。オフライン中でも登録可能 ("Online"->False 付きで Registered)。
→ Association
Options: "Persist" -> True (False で今セッション限り)
### SourceVaultEagleLibraries[] → Association
登録済みライブラリ `<|name -> path|>` を返す (永続化分は自動ロード)。
### SourceVaultEagleSetLibrary[nameOrPath, opts]
現在ライブラリを切り替え、選択を永続化する。
→ Association
Options: "Persist" -> True (False で今セッション限り)
### SourceVaultEagleUnregisterLibrary[name] → Association
ライブラリ登録を削除する (永続化にも反映)。未登録名は `"Reason"->"NotRegistered"` の Error。
### SourceVaultEagleStatus[] → Association
`<|Library, Online, RegisteredLibraries, Items, Deleted, Folders, API, EagleHasCurrentLibraryOpen, StoreRoot, Summaries, IngestRecords|>` を返す。
### SourceVaultEagleRefresh[] → Association
item/メタ/フォルダ/Exif/サマリー/ノート/オンライン判定/API 死活のメモリキャッシュを破棄して次回アクセス時に再読込・再判定させる (ディスク永続キャッシュは残る)。戻り値 `<|"Status"->"Refreshed"|>`。
### SourceVaultEagleLibraryOnlineQ[opts] → True|False
現在ライブラリへ到達可能か (NAS オフライン検知)。判定は `$SourceVaultEagleOfflineRecheckSeconds` 秒キャッシュされる。
Options: "Library" -> Automatic
### SourceVaultEagleSaveCache[opts] → Association
item キャッシュを `PrivateVault/eagle/itemcache` に明示的に永続化する (通常は自動)。
Options: "Library" -> Automatic

## 読み取り
### SourceVaultEagleLibraryInfo[opts] → Association
ライブラリ `metadata.json` の Association (folders/smartFolders/tagsGroups/...) を返す。オフライン時はキャッシュ値を返し、キャッシュが無ければ `"Reason"->"LibraryOffline"` の Error。
Options: "Library" -> Automatic
### SourceVaultEagleFolders[opts] → List
フォルダツリーを平坦化したリストを返す。各要素は Eagle フォルダ Association + "Path" (祖先名リスト)。
Options: "Library" -> Automatic
### SourceVaultEagleFolderList[opts]
フォルダ一覧 (フォルダ/種別/件数/Id/更新日) をノートブックリスト風の表で返す。フォルダ名クリックで `SourceVaultEagleFolderView` を新規ノートブックに開く。
→ Grid (または Dataset)
Options: "IncludeSmart" -> True (False でスマートフォルダを除外), "Links" -> True (False で素のデータ行 Dataset を返す), "IncludeDeleted" -> False, "Library" -> Automatic
### SourceVaultEagleSmartFolders[opts] → List
スマートフォルダ (保存された検索条件) の平坦化リストを返す。各要素は Eagle の定義 + "Path" + "Supported" (全 rule を評価可能か)。未知の rule は不一致扱い。スマートフォルダ名は各関数の "Folder" 指定でも通常フォルダ同様に使える (同名がある場合は通常フォルダ優先)。
Options: "Library" -> Automatic
### SourceVaultEagleShowFolder[folder, opts]
`SourceVaultEagleFolderView` を新規ノートブックで開く (front end)。opts は `SourceVaultEagleFolderView` と同じ。
### SourceVaultEagleFindFolder[nameOrId, opts] → Association | Missing
フォルダを id または名前で検索して返す (children 込み)。見つからなければ Missing。
Options: "Library" -> Automatic
### SourceVaultEagleItems[opts] → List
全 item の metadata Association リストを返す (mtime.json による増分キャッシュ)。ゴミ箱の item (isDeleted) も含む。
Options: "Library" -> Automatic, "Force" -> False (True で mtime.json 差分判定をスキップし強制的に再照合)
### SourceVaultEagleItem[id, opts] → Association | Missing
item 1 件の metadata を返す。全 item リストは作らないので 1 件引きは軽い。無ければ `Missing["ItemNotFound", id]`。
Options: "Library" -> Automatic
### SourceVaultEagleItemPath[item, opts] → String | Missing
原本ファイルの絶対パスを返す。オフライン時は `Missing["Offline"]`、他に `Missing["ItemNotFound"]` / `Missing["FileNotFound", dir]`。
Options: "Library" -> Automatic
### SourceVaultEagleThumbnailPath[item, opts] → String | Missing
サムネイル PNG のパスを返す (無ければ `Missing["NoThumbnail"]`、オフライン時は `Missing["Offline"]`)。
Options: "Library" -> Automatic
### SourceVaultEagleThumbnail[item, opts] → Image | Missing
サムネイル Image を返す (無ければ原本から生成を試みる)。
Options: "Library" -> Automatic, "Size" -> Automatic (整数なら {UpTo[n], UpTo[n]} に縮小)
### SourceVaultEagleItemsInFolder[folder, opts] → List
フォルダ内 item を返す。folder は通常フォルダの名前/id に加え、スマートフォルダの名前/id も指定できる (条件を評価して該当 item を返す)。
Options: "Recursive" -> False (True で子フォルダも含む), "IncludeDeleted" -> False, "Library" -> Automatic
### SourceVaultEagleSearch[query, opts]
name/annotation/tags/url + 保存済みサマリー本文の部分一致 + 各種フィルタで item を検索する。"Folder" にはスマートフォルダの名前/id も指定できる。query は省略可で、"" は全件マッチ。
→ List (item metadata Association)
Options:
"Library" -> Automatic,
"Tags" -> Automatic (タグ絞り込み、文字列または文字列リスト),
"TagMode" -> "Any" ("Any"|"All"),
"Folder" -> Automatic (フォルダ名または id),
"Recursive" -> True,
"Ext" -> Automatic (拡張子絞り込み、例: "pdf"),
"DateFrom" -> Automatic (DateObject または {年,月,日}。日単位で両端含む),
"DateTo" -> Automatic,
"DateBy" -> "btime" ("btime"|"mtime"),
"IncludeDeleted" -> False,
"HasAnnotation" -> Automatic,
"IncludeSummary" -> True (サマリー本文・動画フレーム記述・notes/ のサマリーノート補足を一致対象に含む),
"SortBy" -> Automatic,
"SortOrder" -> "Desc",
"Newest" -> True,
"Limit" -> Automatic
例: `SourceVaultEagleSearch["自然計算", "Folder"->"自然計算関連", "Ext"->"pdf", "Limit"->20]`
### SourceVaultEagleTags[opts] → Association
タグ -> 使用数の Association と historyTags/starredTags を返す (ゴミ箱の item は数えない)。
Options: "Library" -> Automatic

## 開く
### SourceVaultEagleOpenItem[item, opts]
原本ファイルを `SystemOpen` で開く。
Options: "Library" -> Automatic
### SourceVaultEagleShowInApp[item] → Association
`eagle://item/<id>` で Eagle アプリ内に表示する。戻り値 `<|"Status"->"Opened", "Link"->..|>`。

## Eagle ローカル API
### SourceVaultEagleAPIAvailable[] → Association
Eagle アプリの API 到達可否と開いているライブラリを返す。結果は `$SourceVaultEagleAPIRecheckSeconds` 秒キャッシュされる (Eagle 未起動時の接続待ちを繰り返さない)。
### SourceVaultEagleAPICall[endpoint, params, opts]
Eagle ローカル API を呼ぶ。params (Association) があれば POST (JSON)、None・`<||>`・省略なら GET。
→ Association
Options: "Timeout" -> 15

## 変更 (Eagle 形式準拠)
原本ファイル・サムネイルには一切書き込まない。書込は Eagle が自分で書く JSON のみ。未知フィールドは `Import("RawJSON") → 変更 → Export("RawJSON")` で完全保全する。ファイル直接の item 変更時は事前に PrivateVault 側 `filebackups/` へ退避し、modificationTime/lastModified (epoch ms) と mtime.json を自動更新する (mtime.json の "all" は総 item 数なので書き換えない)。ライブラリ metadata.json 変更時は `backup/backup-<日時>.json` を事前作成する。
"Method" -> Automatic|"API"|"File": Automatic は API が使えて対象ライブラリが開いていれば API、閉じていればファイル直接。"API" 強制は Eagle 未起動なら Error。"File" 強制は対象ライブラリが Eagle で開かれていれば Error。
### SourceVaultEagleSetTags[item, tags, opts]
item のタグを tags リストで置き換える。新規タグは `tags.json` の historyTags にもマージされる。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleAddTags[item, tags, opts]
item にタグを追加する (既存タグは保持)。tags は List。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleRemoveTags[item, tags, opts]
item から指定タグを除去する。tags は List。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleSetAnnotation[item, text, opts]
item の annotation を設定する。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleSetURL[item, url, opts]
item の url を設定する。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleMoveToFolder[item, folder, opts]
item の所属フォルダを変更する (Eagle API 非対応のためファイル直接のみ。Eagle が対象ライブラリを開いている間は Error)。folder は名前/id/フォルダ Association。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleTrashItem[item, opts]
item をゴミ箱へ移動する (isDeleted=true / API moveToTrash)。原本ファイルは削除しない。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleCreateFolder[name, opts]
フォルダを作成する。ファイル直接時は backup/ を作ってから書く。
→ Association
Options: "Parent" -> Automatic (nameOrId で子フォルダ指定), "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleRenameFolder[folder, newName, opts]
フォルダ名を変更する。
→ Association
Options: "Method" -> Automatic, "Library" -> Automatic
### SourceVaultEagleAddItem[path, opts]
ファイルを Eagle に追加する (API 専用。Eagle 起動時のみ可。ファイル直接生成はしない)。
→ Association
Options: "Name" -> Automatic, "Tags" -> {}, "Annotation" -> "", "URL" -> "", "Folder" -> Automatic, "Library" -> Automatic

## SourceVault 連携
### SourceVaultEagleIngest[item, opts]
item を SourceVault ソースとして登録する (冪等)。既定 "Copy"->False: 原本はコピーせず SHA-256 ハッシュ付き参照記録のみを `PrivateVault/eagle/ingestmap.jsonl` に残す (Mode->"Reference")。"Copy"->True で `SourceVaultIngest` (TrustLevel LocalFile) により vault へ複製する (Mode->"Vault")。オフライン中は `LibraryOffline` エラーを返す (登録不可)。
→ Association
Options: "Copy" -> False, "Topic" -> Automatic, "PrivacyLabel" -> Automatic, "Library" -> Automatic
### SourceVaultEagleIngestInfo[item, opts] → Association | Missing
ingest 記録 (Mode->"Reference"|"Vault", ContentHash, SourceId 等) を返す。未 ingest なら Missing。
Options: "Library" -> Automatic
### SourceVaultEagleIngestFolder[folder, opts]
フォルダ内 item を一括 ingest し統計を返す。既定は参照モード (コピーなし)。
→ Association
Options: "Copy" -> False, "Topic" -> Automatic, "PrivacyLabel" -> Automatic, "Recursive" -> True, "Limit" -> Automatic, "Library" -> Automatic
### SourceVaultEagleExtractText[item, opts]
item 本文テキストを抽出する (成功時 `"Status"->"OK"`, "Text")。PDF は原本から直接ページ抽出 (コピーなし。`PrivateVault/eagle/pages` にキャッシュ、テキスト層なしページは `$SourceVaultOCRHook` 設定時に OCR)。vault 複製済みなら `SourceVaultExtractPages` 経由。docx/pptx/txt/html/xlsx/csv はローカル抽出。
→ Association
Options: "MaxPages" -> 15 (整数 | All | Infinity), "MaxChars" -> 8000 (全文が要るときは明示的に大きく指定), "Library" -> Automatic
### SourceVaultEagleSummarize[item, opts]
item のサマリーを LLM で生成・保存する。PDF/Word/PowerPoint/Sheet/Text/Other は本文抽出後に要約し書誌情報 (Title/Authors/Published) も同じ LLM 呼び出しで抽出する (PDF は埋め込みメタデータをフォールバック)。画像はサムネイル優先 (原本フォールバック) で vision 要約する。動画は 2 段 pipeline: Stage 1 で n フレーム ("Frames" 個、nested dyadic 位置) を各 "FrameMaxLength" 文字で個別 vision 記述し record の `"Frames"[*]."Text"` に保存、Stage 2 でフレーム説明を時刻順統合して最終 summary を生成する。既存フレーム記述は再利用し、不足分だけ追加 vision する。Audio は非対応。既定はローカル LLM (`$ClaudePrivateModel`)。`$SourceVaultEagleCloudPublishableTag` タグ付き item は Automatic でもクラウドへ切り替わる。Current な保存済み record があれば再生成せず返す (オフラインでも返る。過去に LLM エラー本文が保存された record と、動画で要求フレーム数が不足する record は除く)。
"Local" 経路 (機密扱いの item) は送る前に送信先の上限を PL 1.0 で確かめ (rule 107。`ClaudeCode`ClaudeLocalLLMAccessCheck`、claudecode 未ロードなら確認しない)、Subnet を信用していない同じ LAN の別機 (上限 0.25) などで止まると送らずに `<|"Status"->"Error","Reason"->"AccessLevelExceeded","Detail"->理由の文,"Id","Hint"|>` を返す。ほかの空応答は `"Reason"->"LLMUnavailableOrEmpty"`、ローカル LLM のタイムアウトは `"Reason"->"LLMTimeout"`。動画で再利用できるフレーム説明も無く 1 枚も記述できなければ、統合の前に `Failure["SourceVaultEagleVideoFramesUnavailable", ..]` を返す (戻り値が Association でない場合がある)。
その他の Error の "Reason": NoLibrary, ItemNotFound, LibraryOffline, FileNotFound, AudioNotSupported, ImageUnreadable, LLM のエラー本文。
summary は `PrivateVault/eagle/summaries/<id>.json` に保存 (Eagle 側は変更しない)。
→ Association (record + "Status"->"OK"|"Current")。record キー: EagleId, Library, Name, Ext, Kind, Summary, Method, Model, MaxLength, BasedOnMTime, BasedOnSize, CreatedAt, 書誌 (Title/Authors/Published), 動画は SummarySchema(2)/FrameCount/Duration/Frames/FrameModel (/RequestedFrameCount), タグ起因のクラウド要約は CloudByTag/PrivacyLevel
Options:
"Method" -> Automatic (Automatic|"Local"|"Claude"。"LocalLLM" は "Local" と同義),
"MaxLength" -> 400 (サマリーの最大文字数),
"MaxChars" -> 8000 (本文抽出の最大文字数),
"MaxPages" -> 15 (PDF の最大ページ数),
"Frames" -> 5 (動画フレーム数。後から大きい n を指定すると不足分だけ追加 vision),
"FrameMaxLength" -> 200 (各フレーム記述の上限文字数),
"Language" -> Automatic,
"Timeout" -> 240 (LLM 呼び出しのタイムアウト秒),
"ForceRefresh" -> False (True で全再生成),
"Ingest" -> True,
"Copy" -> False,
"WriteAnnotation" -> False (True で Eagle の annotation にも反映),
"Persist" -> True,
"Library" -> Automatic
例: `SourceVaultEagleSummarize[item, "Method"->"Claude", "Frames"->10, "WriteAnnotation"->True]`
例: `SourceVaultEagleSummarize[item, "ForceRefresh"->True, "Frames"->20]` (動画の粒度を上げて全再生成)
### SourceVaultEagleSummary[item, opts] → Association | Missing
保存済みサマリー record を返す ("SummaryStatus"->"Current"|"Stale" 付き)。無ければ `Missing["NoSummary", id]`。
Options: "Library" -> Automatic
### SourceVaultEagleSummaries[query, opts]
保存済みサマリーの一覧を連想リストで返す (core)。行は共通スキーマ (Kind/Id/URI/Title/Authors/Summary/Date/PrivacyLevel) + eagle 固有列 (Name/Method/CreatedAt/Status(Current|Stale|Unknown)/HasNote) で、Select/SortBy/LLM 処理へそのまま連鎖できる。query はサマリー本文/ノート補足/ファイル名の部分一致 (省略または "" で全件)。ユーザーへ表として提示するときは `SourceVaultEagleSummariesView`。
横断検索 `SourceVaultSummaries` には、現在ライブラリの保存済みサマリーを共通スキーマ行で返す eagle provider として相乗りする。eagle はフォルダで絞れる provider なので `SourceVaultSummaries[query, "Folder" -> 名前|{名前..}]` (通常フォルダ/スマートフォルダの名前か id、子フォルダ込み、ゴミ箱の item は除く) でそのフォルダの item の行だけになる (`SourceVaultEagleSummaries` 自身に "Folder" オプションは無い。ライブラリ未設定なら 0 行)。`SourceVaultSummariesView` の「翻訳NB」列は PDF の item だけ正準 URI (`sv://object/eagle-<id>`) で翻訳ノートブック登録簿を引き (`SourceVaultEagleView` の「訳」と同じ登録)、PDF 以外は空欄。
→ List[Association] | Dataset | Grid (後方互換)
Options: "Library" -> Automatic, "Limit" -> Automatic (データ件数), "Format" -> "Rows" (既定)|"Dataset"|"Grid" (View へ委譲)
### SourceVaultEagleSummariesView[query, opts] / SourceVaultEagleSummariesView[rows, opts]
保存済みサマリー一覧をノートブックリスト風の表 (Grid) で返す View。「▶ 開く」クリックで原本を SystemOpen、ファイル名クリックでサマリー全文をウインドウ表示 (Current/Stale 状態付き)。core の戻り値 (自前 Select で絞った行リストも可) を直接渡せる (素の Dataset/Grid を手組みしない)。
→ Grid | Column | Style
Options: SourceVaultEagleSummaries と同じ + "MaxRows" -> Automatic (既定 `$SourceVaultCatalogViewMaxRows` 行で描画打ち切り。All で全行)
### SourceVaultEagleExtractBibMeta[item, opts]
要約済み item の書誌情報 (Title/Authors/Published) を本文先頭から LLM で抽出し summary record に追記する (旧 record の backfill 用。新規要約は `SourceVaultEagleSummarize` が同時抽出)。PDF は埋め込みメタデータをフォールバックに使う。既に Title を持つ record はスキップし "Status"->"Current" ("ForceRefresh"->True で再抽出)。record が無ければ `"Reason"->"NoSummary"`、文書系以外は `"Reason"->"NotDocumentKind"`。Method 解決は Summarize と同じ fail-safe (Cloud-Publishable タグ無しはローカル LLM)。ローカル LLM が送信先の上限 (rule 107) で止まったときは空応答と同じ扱い (PDF は埋め込みメタデータで補い、何も得られなければ `"Reason"->"BibNotFound"`)。
→ Association
Options: "Method" -> Automatic, "MaxChars" -> 2500, "MaxPages" -> 2, "Timeout" -> 120, "ForceRefresh" -> False, "Library" -> Automatic
### SourceVaultEagleExtractBibMetaBatch[query, opts]
保存済みサマリー record のうち書誌情報が無いものへ一括で `SourceVaultEagleExtractBibMeta` を適用し統計を返す。query は `SourceVaultEagleSummaries` と同じ部分一致 ("" で全件)。
→ Association
Options: "Ext" -> Automatic, "Limit" -> Automatic, + SourceVaultEagleExtractBibMeta と同じ全オプション
例: `SourceVaultEagleExtractBibMetaBatch["", "Ext"->"pdf", "Limit"->20]`
### SourceVaultEagleSummarizeBatch[items, opts]
item リスト (または検索 query 文字列) を一括要約し統計を返す。生成済み (Current) はスキップ。Kind ごとに自動 dispatch するため種別が混在するフォルダでも一括処理できる (動画はフレーム数ぶん vision 呼び出しが増えるためコスト・時間に注意)。1 件の失敗で全体を止めない。"Method"->Automatic では item ごとに判定: Cloud-Publishable タグ付きはクラウド (`$ClaudeModel`)、それ以外はローカル (`$ClaudePrivateModel`)。検索オプションは items が query 文字列のときだけ効く。
→ `<|"Status"->"Done", "Selected", "Generated", "AlreadyCurrent", "Failed", "Failures"|>`。"Failures" は失敗 item ごとの `<|"Id","Name","Reason","Detail"|>` (Reason "LLMTimeout" は "Timeout" 秒以内に答えが来なかったもの。"Timeout"->600 などで再実行する)
Options: SourceVaultEagleSummarize と同じ全オプション (Method, MaxLength(400), MaxChars(8000), MaxPages(15), Frames(5), FrameMaxLength(200), Language, Timeout(240), ForceRefresh(False), Ingest(True), Copy(False), WriteAnnotation(False), Persist(True)) + SourceVaultEagleSearch と同じ絞り込みオプション (Tags, TagMode("Any"), Folder, Recursive(True), Ext, DateFrom, DateTo, DateBy("btime"), IncludeDeleted(False), HasAnnotation, IncludeSummary(True), SortBy, SortOrder("Desc"), Newest(True)) + "Limit" -> Automatic (要約件数の上限。検索結果の上位から), "Library" -> Automatic
例: `SourceVaultEagleSummarizeBatch["", "Folder"->"自然計算関連", "Ext"->"pdf", "Limit"->2]`

## インデックス・AND/OR 検索
### SourceVaultEagleExif[item, opts] → Association | Missing
item の Exif record `<|HasExif, Exif, BasedOnMTime, ...|>` を返す。未抽出なら原本から抽出して `PrivateVault/eagle/exifindex` に BinarySerialize で永続化 (Eagle 側は不変)。
Options: "Extract" -> True, "ForceRefresh" -> False, "Library" -> Automatic
### SourceVaultEagleBuildExifIndex[query, opts]
検索条件に合う画像 item の Exif を一括抽出して索引化する (冪等、抽出済みはスキップ)。オフライン時は Error。NAS 上の大規模ライブラリでは "Limit" で分割推奨。
→ Association
Options: SourceVaultEagleSearch と同じ全オプション + "ForceRefresh" -> False
### SourceVaultEagleIndexRecord[item, opts] → Association | Missing
検索用の統合 record を返す:
`<|Id, Name, Ext, Kind, Star(★数), Width, Height, Megapixels, Size, SizeMB, Added(追加日), Created(作成日), Modified(変更日), Tags, Folders, Annotation, URL, Deleted, Summary(保存済みサマリー本文), HasSummary, SummaryStatus, FrameCount(動画のフレーム数。動画以外は Missing), Note(サマリーノート補足の本文), HasNote, HasExif, CameraModel, TakenAt(撮影日), ISO, FNumber, ExposureTime, FocalLength, GPS, Exif|>`
日付は DateObject。Exif は `SourceVaultEagleBuildExifIndex` 済み分のみ (未索引は Missing)。
Options: "Library" -> Automatic
### SourceVaultEagleIndexSearch[pred, opts]
統合 record (`SourceVaultEagleIndexRecord`) に述語 pred を適用して検索する。pred は純関数などの `Function` 式か All (省略時) のみ (関数シンボル名は渡せないので `f[#] &` の形にする)。pred 内の `&&` / `||` がそのまま AND/OR 検索になる。"Limit" は pred 適用後の結果に効く。
→ List
Options: SourceVaultEagleSearch と同じ全オプション + "Query" -> "" (文字列部分一致、pred と AND 評価)
例: `SourceVaultEagleIndexSearch[#Star >= 2 && (#Width >= 3000 || MemberQ[#Tags, "Lumix"]) &]`
例: `SourceVaultEagleIndexSearch[TrueQ[#HasSummary] && StringContainsQ[#Summary, "自然計算"] &]`
### SourceVaultEagleIndexDataset[pred, opts]
`SourceVaultEagleIndexSearch` の結果を Dataset で返す (Exif 生データ列は除く)。
→ Dataset
Options: SourceVaultEagleIndexSearch と同じ全オプション
### SourceVaultEagleFolderView[folder, opts]
フォルダ内のファイル情報一覧 (★/解像度/サイズ/追加・作成・変更日/タグ/サマリー) をノートブックリスト風の表で表示する。ファイル名クリックで原本を SystemOpen、サマリー列 (生成済みの場合) クリックで全文をウインドウ表示。folder はスマートフォルダ名/id も可。
表示行に PDF があれば、サマリー列の次に「翻訳NB」列が付く (`SourceVaultSourcesView` の同名の列、`SourceVaultEagleView` の「訳」ボタンと同じ登録簿 `SourceVault_papernb.wl`)。▶ は `$Language` の登録済み翻訳ノートブックを開く、＋ は生成して登録する (PL は item の実効 PrivacyLevel を継承)。PDF 以外の行は空欄。生成は現在のライブラリの item だけなので、`"Library"` で別のライブラリを表示したときの未登録の行は灰色の表示になる (`SourceVaultEagleSetLibrary[name]` で切り替える)。その右の「スライドNB」列は解説スライドのノートブック (`SourceVault_slideproject.wl`)。`SourceVaultEagleView` では操作欄の「ス」。
→ Grid (切り詰め時は注記付きの Column)
Options:
"Recursive" -> False,
"Where" -> All (述語 Function による AND/OR 絞り込み。SourceVaultEagleIndexRecord と同じ統合 record を受ける),
"SortBy" -> "Added" ("Added"|"Created"|"Modified"|"Name"|"Size"|"Star"),
"SortOrder" -> "Desc",
"Limit" -> 200 (All で全件。切り詰め時は「全 N 件中 200 件」の注記付き),
"IncludeDeleted" -> False,
"ShowExif" -> False,
"Library" -> Automatic

## 表示
### SourceVaultEagleSummaryRow[item, opts] → Association
一覧用の低漏洩行を SourceVault 共通スキーマで返す。item は metadata Association のみ (id 文字列不可)。
`<|Kind("eagle"), Id, URI("sv://object/eagle-<id>"), Title, Authors, Published, Summary, URL(http で始まるもののみ), File(取得不可なら ""), Date(btime の文字列), PrivacyLevel|>` + eagle 固有の `<|FileName(name.ext), Ext, Size(単位付き文字列), Tags(", " 連結文字列), Folders, Annotation|>`
Title は書誌タイトルがあればそれ、無ければファイル名。
PrivacyLevel の優先順位: summary record の "PrivacyLevel" > Cloud-Publishable タグ上限 (`$SourceVaultEagleCloudPublishablePL`) > ライブラリ既定 (`$SourceVaultEaglePrivacyLevel`)。
`SourceVaultSourceRow` (SourceVault.wl) と同じ共通キーを共有し、`SourceVaultSummaries` の横断検索行と互換。混在データセットの汎用 join/参照キーは "URI"。旧キー "Name" は "Title" に改名。
Options: "Library" -> Automatic
### SourceVaultEagleDataset[query, opts]
検索結果を `SourceVaultEagleSummaryRow` 行の素の Dataset で返す (ボタン無し、プログラム処理用)。
→ Dataset
Options: SourceVaultEagleSearch と同じ全オプション
### SourceVaultEagleObjectInfo[ref, opts] → Association
Eagle item の参照 (`sv://object/eagle-<id>` / `eagle:<id>` / id) を SourceVault 共通スキーマ `<|"Status"->"OK", "SourceId"->"", "URI", "File", "Title", "PrivacyLevel" (実効 PL), "Kind"->"eagle", "Ext"|>` に解決する。解決できなければ `<|"Status"->"NotFound", "Ref"->ref|>`。翻訳ノートブック登録簿 (`SourceVault_papernb.wl`) が Eagle の PDF を元ソースとして扱うための読み口。privacy 層がロード済みなら OK の結果は `SourceVaultPrivateResult` を通して実効 PL が記録される (値の形は不変。privacy contract は Class "Private", Exit "Result")。
Options: "Library" -> Automatic
### SourceVaultEagleView[query, opts]
検索結果を、行ごとに 原本を開く(▶)/Eagle で表示(⌂)/サマリー表示(☰) ボタンとサムネイル付きの表で返す。PDF 行には 4 つ目のボタン「訳」(翻訳ノートブック: `$Language` の訳が登録済みなら開く、無ければ `DocImportPaper` で生成して登録。PL は item の実効 PrivacyLevel を継承。`SourceVault_papernb.wl` が未ロードなら出ない)。ボタンは 1 列目にまとめる (Dataset では 2 列目以降の埋め込みボタンが押せなくなるため)。列: ▶⌂☰(・訳)・サムネイル・Date・Name・Ext・Size・Tags・Summary(先頭 150 字、全文は☰)・PL(実効 PrivacyLevel = summary record の PrivacyLevel > Cloud-Publishable タグ上限 > ライブラリ既定)・URI(`sv://object/eagle-<id>`、`sourcevault_get` / `SourceVaultMCPGet` で解決可)。
→ Dataset
Options: SourceVaultEagleSearch と同じ全オプション + "Thumbnails" -> True, "ThumbnailSize" -> 48
### SourceVaultEagleShowSummary[item, opts]
サマリーをノートブックで開く (front end)。`PrivateVault/eagle/notes/` に保存済みノートがあればそれを開く (補足メモ・図などの追記が残る)。無ければ `$SourceVaultEagleNotebookStyle` スタイルで生成し「保存」ボタンで notes/ に保存できる (以後 Ctrl+S で上書き、次回からは保存版が開く)。常に現在ライブラリ (`$SourceVaultEagleLibrary`) を対象とする ("Library" オプションは無い)。
Options: "Fresh" -> False (True で保存版を無視して最新サマリーから作り直す)
### SourceVaultEagleGeoView[query, opts]
Exif GPS を持つ写真を地図上にサムネイル表示する (クリックで原本を開く)。
→ GeoGraphics
Options: SourceVaultEagleSearch と同じ全オプション + "GeoRange" -> Automatic, "MarkerScale" -> 0.003, "ThumbnailSize" -> 64

## プライバシー制御
### SourceVaultEagleSetSummaryPrivacy[item, pl] → Association
item の summary record に per-item の "PrivacyLevel" (数値) を保存する (ライブラリ既定 `$SourceVaultEaglePrivacyLevel` より優先)。成功時 `<|"Status"->"Set","Id","PrivacyLevel"|>`。record が無ければ `"Reason"->"NoSummary"` の Error (先に `SourceVaultEagleSummarize` を実行)。
### SourceVaultEagleMarkViewCells[nb] → List
Eagle View/Dataset/Search/GeoView の生出力セルを、表示 item の最大 PrivacyLevel で `NBAccess`NBMarkCellConfidential` する (最大 PL が 0.5 以下ならマークしない。算出失敗時は 1.0)。マーク済み (True/False) セルは触らない。nb 省略時は `EvaluationNotebook[]`。
戻り値: `{<|"Cell"->idx, "PrivacyLevel"->pl|>...}`
### SourceVaultEagleEnableAutoConfidential[] → Association
`NBAccess`NBMakeContextPacket` にフックを装着し、ClaudeEval/ClaudeQuery の文脈構築直前に `SourceVaultEagleMarkViewCells` を自動適用する (冪等)。SourceVault_maildb.wl の `SourceVaultMailEnableAutoConfidential` が有効な場合は共有 spec 登録経由で Eagle View も対象になるため本フックは maildb 無し環境向け (併用しても二重マークしない)。戻り値 `<|"Status"->"Enabled","Hook"->"NBMakeContextPacket"|>`。
### SourceVaultEagleDisableAutoConfidential[] → Association
`SourceVaultEagleEnableAutoConfidential[]` のフックのみ解除する (maildb 側フックには影響しない)。戻り値 `<|"Status"->"Disabled"|>`。

## オブジェクトビュー (sv:// URI)
### SourceVaultObjectToCell[uri, opts]
sv:// オブジェクトの内容/プロパティをノートブックのセルに出力し、そのセルの PrivacyLevel をオブジェクトの privacy level に継承する (level > 0.5 なら confidential)。解決ヘルパは SourceVault_mcp.wl 側にある。ノートブックが無い (headless) 場合は `"Status"->"NoNotebook"` で値だけ返す ("Data"/"Properties" も含む。"Show" で対象外の側は Missing)。引数不正は `<|"Status"->"Failed","Reason"->"BadArguments"|>`。
→ Association `<|Status("OK"), URI, PrivacyLevel, Confidential, Cells({<|Part, CellIndex, Tag|>..})|>`
Options: "Notebook" -> Automatic (`InputNotebook[]`), "Show" -> "Both" ("Data"|"Properties"|"Both")

## 動作原則
オフライン時: 読み取り系はメモリ/ディスクキャッシュ上の最後に見えた状態をエラー無しで返す。書込系 (`SourceVaultEagleIngest` 含む)・`SourceVaultEagleOpenItem` は `<|"Status"->"Error","Reason"->"LibraryOffline",..|>` を静かに返す (Message なし)。原本/サムネイルのパス取得は `Missing["Offline"]`。保存済みサマリーはオフラインでも返る。復帰は自動。
item キャッシュ: `PrivateVault/eagle/itemcache/` に BinarySerialize で永続化。2 回目以降のセッションは blob 1 読込 + mtime.json 差分のみ。mtime.json の再読込は `$SourceVaultEagleMtimeTTL` 秒で間引く。`SourceVaultEagleItems["Force"->True]` で差分判定をスキップし強制再照合できる。長時間スキャンは途中経過を定期的に (内部変数 `SourceVault`Private`$SourceVaultEagleScanFlushSeconds`、既定 30 秒) および Abort/TimeConstrained 時に保存するので、中断後は残りだけを読む。
サマリーキャッシュ: summary record はメモリに一括キャッシュし、summaries フォルダの更新時刻とファイル数で追加・削除を検知する。外部で既存 record が上書きされた場合は `SourceVaultEagleRefresh[]` で再読込する。
URI スキーム: Eagle item の正準 SourceVault URI は `"sv://object/eagle-<id>"`。`sourcevault_get` / `SourceVaultMCPGet` で解決可。`SourceVaultEagleView` の URI 列に表示される。
自動注入: `ClaudeCode`$ClaudePackageAuxKeywordMap` の "SourceVault" → "eagle" にキーワード (Eagle, イーグル, SourceVaultEagle, サマリー, summarize, アノテーション, annotation, Exif, スマートフォルダ) を登録し、該当タスクで本ファイルが自動注入される。
Kind 分類 (SourceVaultEagleExtractText / SourceVaultEagleSummarize が内部で使用):
- "PDF": pdf
- "Word": doc, docx
- "PowerPoint": ppt, pptx
- "Sheet": xls, xlsx, csv
- "Text": txt, md, htm, html, json, tex, wl, m, nb, py, r
- "Image": jpg, jpeg, png, gif, bmp, webp, heic, heif, tif, tiff
- "Video": mp4, mov, avi, mkv, webm, m4v, wmv
- "Audio": mp3, wav, m4a, flac, ogg
- "Other": 上記以外