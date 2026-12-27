# SourceVault_slideproject API リファレンス

論文から作るスライドのノートブックを「プロジェクト」として一覧にし、移動・改名を追い、取り込み済みの論文から新しく作り始める (2026-12-25)。コンテキスト `SourceVault``。`SourceVault.wl` が自動で読み込む。正本はノートブック自身のヘッダで、索引は作り直せる控え (この PC の `%LOCALAPPDATA%/SourceVault/slideproject` だけに置く)。

**使い方の入口**: 論文の一覧 (`SourceVaultSourcesView`・`SourceVaultArXivView`・`SourceVaultSummariesView`・`SourceVaultEagleFolderView`) の「スライドNB」列。`＋ スライドNB` は作成画面、`▶ スライドNB` は既にあるものを開く (版が複数あれば選ぶ窓)。`SourceVaultEagleView` では操作欄の「ス」 (あれば太字)。プロジェクトの一覧は `SourceVaultSlideProjectsView[]`。

**プロジェクトと版**: 1 フォルダ = 1 プロジェクト。同じ論文でも、枚数・聴き手・時間の違うノートを版として何冊でも持てる。論文を複数入れれば 1 つのサーベイ、`"Extension"` と `"Materials"` を入れれば独自の拡張を合わせたスライドになる。

**依存 (どれも弱結合)**: NBAccess (走査とヘッダの書き込みに必須。`NBFileHeaderPeek`・`NBFileSetStatusFields`)、SourceVault_papernb (参照の解決・翻訳NB)、SourceVault_privacy (出口)、SlideWorkflow (骨組みのデッキとパレット)。LLM は `SourceVaultSlideProjectSummarize` だけが `SourceVaultNotebookSummary` を通して呼ぶ。

## ヘッダの項目 (`NotebookStatus` セル)

| 項目 | 内容 |
|---|---|
| `"Keywords"` | `"SlideWorkflow"` を含むノートが一覧に載る (`$SourceVaultSlideProjectKeywords`) |
| `"NotebookId"` | ノートごとの ID (`sln-…`)。移動・改名の追跡に使う |
| `"SlideProject"` | プロジェクトの ID (`slp-…`)。無ければフォルダでまとめる |
| `"Sources"` | 論文の参照 (SourceId / `sv://object/eagle-…`) のリスト |
| `"Variant"` `"Audience"` `"Slides"` `"Minutes"` `"Language"` | 版の条件 |
| `"Materials"` | 独自の拡張に使った素材 |

`Title`・`Status`・`Eventdate`・`Deadline`・`NextReview` は従来の意味のまま。`SlideWorkflow` の `SlideDeckBuild` (v1.78) も同じヘッダを付け、作り直しても引き継ぐ。

## 索引と一覧

### SourceVaultSlideProjectScan[] → Association
`$onWork`・`$offWork`・`$packageDirectory` の `.nb` を走査して索引を更新する。変わっていないファイルは読まない。ヘッダは評価せずに読む。移動・改名されたノートは `NotebookId`、または日付と大きさの一致で新しい場所へつなぎ直す。決められないものはリンク切れとして残す。
Options: `"Force" -> False` (True で全部読み直す)
戻り値 (件数だけ): `<|"Status", "Files", "Read", "Failed", "Notebooks", "SlidesOnly" (キーワードが Slides だけのもの), "Added", "Relinked", "Missing", "Seconds", "Roots"|>`

### SourceVaultSlideNotebooks[query, opts] → List[Association]
1 行 = 1 ノート (core)。query は空白区切りの語で、すべてを含む行だけを返す (題名・フォルダ・キーワード・聴き手・論文・サマリーを見る)。
Options: `"IncludeSlides" -> False` (True ならキーワードが `Slides` だけの既存のノートも), `"Rescan" -> Automatic` (前回から `$SourceVaultSlideProjectMaxAge` 秒を過ぎていれば走査。True / False も可), `"Missing" -> False` (True ならリンク切れも)
行の項目: `"NotebookId", "ProjectId", "Title", "Variant", "Audience", "Slides"` (いまの枚数), `"PlannedSlides", "Minutes", "Language", "Sources", "Keywords", "Status", "Deadline", "Eventdate", "NextReview", "Modified", "Notebook"` (パス), `"Path"` (`$onWork/…`), `"Folder", "Missing", "Tier", "PrivacyLevel"`, `"Summary"`, `"SummarySource"`, `"SummaryDate"` (要約の行だけ)

### SourceVaultSlideProjects[query, opts] → List[Association]
1 行 = 1 プロジェクト (core)。`"Notebooks"` に版の行を持つ。オプションは同じ。
- `"Title"`: 版が 1 つなら題名、複数なら題名の共通部分 (語や数字の途中では切らない)。
- 版の行の `"Label"`: `Variant`、無ければ題名からプロジェクト名を除いた残り (例: 「45分版」)。それでも同じならファイル名。
- `"Summary"`・`"SummarySource"`: ノート自身の発表概要を持つ版のものを先に、無ければ要約のある版のもの。
- `"Status"`: 済んでいない版が 1 つでもあれば、その状態。
- 並び: 済んでいないもの (`Status` が `Done`・`Pass` 以外) を先に、日付 (`Eventdate`、無ければ `Deadline`) の近い順、日付の無いものは更新の新しい順。済んだものはその後に、日付の新しい順。

### SourceVaultSlideProjectsView[query, opts]
プロジェクトの表 (View)。版ごとに開くボタン、版の追加、フォルダ、指示書を Claude Code で開くボタンが付く。リンク切れがあれば表の上に出る。ID の無いノートがあれば「移動を追う ID を付ける (n 冊)」のボタンが出る (確かめてから `SourceVaultSlideProjectRegister[All]`)。
表の上に検索欄がある: 語を入れて［検索］、［全件］で戻る。プロジェクト名・サマリー・版の題名と呼び名・聴き手・キーワード・論文の題名・フォルダとファイルの名前を見て、空白で区切った語を全部含むプロジェクトだけを残す (全角と半角・大文字と小文字は区別しない。1 つの版だけに当たっても、版は全部並ぶ)。探すのは、呼んだときの `query` とオプションの結果の中だけ。
発表パレット (`ShowSlideTalkPalette[]`) の「プロジェクト一覧 …」からも開ける。
Options: `"IncludeSlides" -> False, "Rescan" -> Automatic, "Limit" -> 60`

「サマリー」列は 2 行まで。ポインタを置くと全文 (版ごと)、押すと窓で読める。概要も要約も無いノートがあれば「サマリーを作る (n 冊)」のボタンが出る。

### サマリーの出どころ (`"SummarySource"`)
| 値 | 内容 |
|---|---|
| `"Abstract"` | ノートの発表概要のセル (CellTags `SlideAbstract`)。書き直せば、次の走査のあとに一覧にも出る |
| `"Generated"` | SourceVault が持つノートの要約 (`SourceVaultNotebookSummary` の記録)。ノートを移動・改名しても引き継ぐ |
| `"Marked"` | 概要のセルに、ノートの PrivacyLevel より高い印 (機密) があるので出さない |
| `""` | まだ無い (骨組みの案内文も「無い」と数える) |

### SourceVaultSlideProjectSummarize[All | path | NotebookId | プロジェクトの ID, opts] → Association
発表概要のセルが無いノートの要約を `SourceVaultNotebookSummary` で作る (LLM)。概要のあるノートと、もう要約のあるノートは飛ばす。1 冊に数十秒かかり、その間カーネルは使えない。
Options: `"Force" -> False` (True なら要約を作り直す), `"FallbackToCloud" -> "Ask"` (`"Ask" | "Allow" | "Deny"`。まず手元の LLM を使う。クラウドを使えるのは公開の宣言があるノートだけ)
戻り値 (件数だけ): `<|"Status", "Made", "Skipped", "Failed", "Reasons" -> <|理由 -> 件数|>|>`

### SourceVaultSlideNotebooksFor[ref] → List[Association]
取り込み済みの論文 ref (SourceId / `sv://object/eagle-…`) を元にしたノートの一覧 (core)。索引を読むだけで走査しない。

### SourceVaultOpenSlideNotebook[ref | path | NotebookId]
ノートを開く (FE)。論文に複数の版があれば選ぶ窓を出す。ファイルが元の場所に無ければ走査してつなぎ直し、決められなければ候補を選ぶ窓を出す。

### SourceVaultSlideNotebookCell[ref, opts]
一覧の「スライドNB」欄の中身 (開くボタンと作るボタン)。Options: `"Make" -> True` (False なら作るボタンを出さない), `"Compact" -> False`, `"FontFamily" -> Automatic` (置く表の書体に合わせるときに渡す)

## 作る

### SourceVaultMakeSlideNotebook[ref | {ref, ..}, opts] → Association
フォルダ、`refs/`、骨組みのノート (ヘッダ・指示・発表概要・ストーリー・文献のセル)、作成の指示書 `<名前>_作成指示.md` を作り、索引に載せる。スライドの中身は、指示書を読んだ Claude Code か SlideWorkflow のパレットが作る。
Options:
- `"Interactive" -> False` — True で作成画面を出す (FE。無ければ Failure)
- `"Title" -> Automatic`, `"Directory" -> Automatic` (`$onWork`), `"FolderName" -> Automatic` (`yyyymmdd-短くした題名`)
- `"Project" -> Automatic` — 新規。既存のプロジェクトの ID、そのノートかフォルダのパスなら、同じフォルダに別の版を作る。論文は `{}` でもよい。ID が無くフォルダでまとまっているプロジェクトでは、新しいノートにも `SlideProject` を付けず、既存のノートには書かない
- `"Audience", "Slides", "Minutes", "Language", "Variant", "Eventdate"`
- `"Extension"` (独自の拡張の説明), `"Materials"` (素材のファイル), `"Instructions"` (追加の指示), `"ReferenceDecks"` (構成の参考。Automatic は `$SourceVaultSlideReferenceDecks`), `"Keywords"`
- `"Launch" -> None | "ClaudeCode" | "Notebook"` — `"ClaudeCode"` は Claude デスクトップアプリを指示文入りで開く (送信は利用者が押す。FrontEnd が要る: 無ければ `"Launch"` が Failure になり、`"Prompt"` の指示文を写して使う)

論文に翻訳NB (`SourceVaultPaperNotebook[ref]`) があれば、論文と同じ内容のものとして論文の行に添える。別の文献としては数えない。
- 指示書: 「対象の論文」の各論文の下にパス (欠けたページがあればその番号) と、「翻訳NB の使い方」の節 (用語・構成・式と図・計算の再構成に使い、主張・数値は原論文で確かめ、出典は原論文だけにする)。翻訳NB が無ければ節ごと出ない。
- 文献のセル: `[P1] src-… | 題名` の下に `#   [P1] の翻訳NB …: NotebookOpen[SourceVaultPaperNotebook["src-…"]]`。`#` の行は SlideWorkflow が文献として読まない。KG構築の素材は `[P1]` の行から翻訳NB が自動で選ばれるので、別の行にすると同じ論文が 2 回素材になる。
- 原文が同じ言語で構造化だけしたノートは「構造化したノート」と書く。論文は公開でもノートの PrivacyLevel がクラウドの上限を超えるときは載せない。

戻り値: `<|"Status" -> "Created", "ProjectId", "NotebookId", "Notebook", "Folder", "Instructions", "Prompt", "Launch", "DroppedReferenceDecks", ..|>`
例: `SourceVaultMakeSlideNotebook[{"src-arxiv-2401.00001", "src-arxiv-2402.00002"}, "Title" -> "可逆計算のサーベイ", "Slides" -> 45, "Audience" -> "大学理系学部卒"]`

### SourceVaultSlideProjectLaunch[path | NotebookId, opts]
作成済みのプロジェクトの指示書で作業を始める。公開の宣言が無いノートを Claude Code に渡すときは確認する (FE の無い環境では `"Confirmed" -> True` が要る)。
Options: `"Method" -> "ClaudeCode"` (`"ClaudeCode" | "Notebook"`), `"Confirmed" -> False`

### SourceVaultSlideProjectRegister[path, opts] → Association
既にあるスライドのノートを一覧に載せる。ヘッダの `Keywords` に `SlideWorkflow` を足し、`NotebookId` を付ける。開いているノートには書かない。
Options: `"Sources" -> {}` (`{ref, ..}`), `"Project" -> Automatic` (ID かノートのパス), `"Variant" -> ""`, `"Audience" -> ""`, `"Slides" -> None`, `"Title" -> ""`

### SourceVaultSlideProjectRegister[All] → Association
一覧に載っているのに `NotebookId` の無いノート (キーワードを手で足したものなど) 全部に ID を付ける。ヘッダ以外は変えない。開いているノートは飛ばす。1 冊に 2〜3 秒かかる。
戻り値 (件数だけ): `<|"Status", "Registered", "Open", "Failed"|>`

## 移動・改名のあと

走査のたびに、無くなったノートを次の順でつなぎ直す。探すのは `$onWork`・`$offWork`・`$packageDirectory` の中だけ。その PC に無いフォルダのノートは、リンク切れとはみなさない。

1. 同じ `NotebookId` のノートがある → 自動でつなぐ (中身を直していてもよい)
2. ID の無いノートで、日付と大きさが同じものが 1 つだけある → 自動でつなぐ
3. それ以外 → リンク切れとして残し、一覧の上に知らせる

### SourceVaultSlideProjectMissing[opts] → List[Association]
リンク切れのノートと移動先の候補 (core)。`"Candidates"` は `<|"Notebook", "Path", "Reasons", "Score", "PrivacyLevel"|>` のリスト (確からしい順)。
Options: `"Rescan" -> True`

### SourceVaultSlideProjectRelink[old, new] → Association
リンク切れの old (NotebookId か元のパス) を new につなぐ。new のヘッダに ID が無ければ書き足す。`new = None` なら一覧から外す (ファイルは消さない)。`SourceVaultSlideProjectRelink[]` は候補を選ぶ窓を出す (FE)。

## 公開の範囲

- 一覧の行の `"PrivacyLevel"` は、ノートの宣言から決まる値 (`NBFileHeaderPeek`)。返り値と表は `SourceVaultPrivateResult` / `SourceVaultPrivateView` を通る。
- 発表概要の文は索引のファイルに書かず、カーネルの中だけに控える。行の PrivacyLevel はノートのもの (要約の記録のほうが高ければそちら)。要約の送り先・個人情報の再確認・記録の PrivacyLevel (公開 0.0 / 宣言なし 0.2 / 非公開 0.4) は `SourceVaultNotebookSummary` の決まりに従う。
- 論文か素材の PrivacyLevel がクラウドの上限を超えていれば、`"Launch" -> "ClaudeCode"` は何も作らず Failure を返す。公開の宣言が無い参考スライドは指示書に書かず、`"DroppedReferenceDecks"` で知らせる。
- 非公開の論文や素材を使ったノートには非公開の宣言を付ける。公開の論文だけのときは宣言を付けない (公開するかは利用者が決める)。

## 設定

### $SourceVaultSlideProjectRoot
型: String | Automatic, 初期値: Automatic
索引の置き場所。Automatic はこの PC の `LOCALAPPDATA/SourceVault/slideproject` (`index.json`・`seen.wxf`)。テストでは隔離ディレクトリを与える。

### $SourceVaultSlideProjectRoots
型: Automatic | List | Association, 初期値: Automatic
走査するフォルダ。Automatic は `{"$onWork", "$offWork", "$packageDirectory"}`。名前のリストか `<|"$onWork" -> パス, ..|>` を与えられる。これ以外の場所は走査しない。

### $SourceVaultSlideProjectKeywords
型: List, 初期値: `{"SlideWorkflow"}`
スライドのノートの目印にするヘッダのキーワード。

### $SourceVaultSlideProjectOldKeywords
型: List, 初期値: `{"Slides"}`
目印は無いがスライドらしいノートのキーワード。一覧では `"IncludeSlides" -> True` のときだけ出る。

### $SourceVaultSlideProjectExclude
型: List[String], 初期値: 控えのフォルダ (`bak`・`backup`・`old`・`orig`・`[exclude]`・`GithubRepositories`・`Templates`・`StyleSheets`・`test codes`・`_控え*`) と控えのファイル名 (` - before`・`bak`・`_orig`・`_雛形`・`_控え`・`conflicted copy`・`競合コピー`・`のコピー`) の正規表現
走査から外すパスの正規表現のリスト。

### $SourceVaultSlideProjectMaxAge
型: Number, 初期値: 600
この秒数より前の走査なら、一覧を出すときに走査し直す。

### $SourceVaultSlideProjectDefaults
型: Association, 初期値: `<|"Audience" -> "大学理系学部卒", "Slides" -> 30, "Minutes" -> None, "Language" -> Automatic, "Launch" -> "ClaudeCode"|>`
作成画面の初期値。

### $SourceVaultSlideAudiences
型: List[String], 初期値: `{"高校生", "大学文系学部卒", "大学理系学部卒", "ITエンジニア", "大学院生・隣接分野の研究者", "この分野の専門家"}`
作成画面で選べる聴き手。

### $SourceVaultSlideReferenceDecks
型: List[String], 初期値: `{}`
構成の参考にするスライドのノートのパス。作成画面の初期値になる。

指示書の文面は `Claude Directives/skills/slide-notebook-from-papers/` にある (`instructions-template.md`・`launch-prompt.md`)。
試験: `test codes/slideproject_test.wls`・`slideproject_summary_test.wls`・`slideproject_views_test.wls`・`slidestatusheader_test.wls`。`SourceVault_slideproject.wl` と前の 3 つは `test codes/_slideproject_drafts/` の下書きから `build.py` で作る。