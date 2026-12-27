## スナップショット変換・永続化
### SourceVaultMailSnapshotFromMaildb[record_Association, mbox_String, opts]
旧 maildb record を SourceVaultMailSnapshot に変換する。body を読める平文化 (HTML のテキスト化、8 ビット欠落の復元を含む) してから暗号化し PL を fail-safe で設定する。8 ビット欠落の復元は、復元で制御文字が説明でき日本語になる場合のみ行い、元の本文は暗号化 payload の BodyBeforeRepair に残す。HTML だった場合の原文は BodyRaw に温存する。
→ Association (MailSnapshot)
Options: "PrivacyLevel" -> Automatic (本文 PL。Automatic は $SourceVaultDefaultImportedMailPL=0.85 に解決), "EncryptHeaders" -> False (True で subject/from/to/cc も暗号化), "StoreBody" -> "Encrypted" ("Encrypted" 以外なら本文を暗号化せず Missing 参照)
### SourceVaultImportMaildbFile[file_String, mbox_String, opts]
旧 maildb 月次 .wl を読み込み各 record を MailSnapshot に変換して in-memory store に put する (冪等)。
→ Association `<|Status, MBox, Count, Stored, Persisted, Snapshots|>` (Stored は store 内の総件数)。ファイルが無ければ `<|Status->"Error", Reason->"FileNotFound", Path|>`
Options: SourceVaultMailSnapshotFromMaildb のすべてのオプション, "Persist" -> False (True でディスク保存)
例: `SourceVaultImportMaildbFile["/vault/mail/imai/202505.wl", "imai", "Persist"->True]`
### SourceVaultMailSnapshotPut[snapshot_Association, opts]
snapshot を RecordId をキーに store へ保存する (冪等)。
→ Association `<|Status->"Stored", RecordId, Shard|>` または `<|Status->"Error", Reason->"NoRecordId"|>`
Options: "Persist" -> True (変更シャードをディスク保存。多数件を put するときは False にして最後に SourceVaultMailStoreSave[])
### SourceVaultBackfillMailBodies[opts]
ロード済み snapshot のうち本文が HTML の旧 record を、読める平文へ変換して再格納する (原文は暗号化 payload の BodyRaw に温存、MailMetadataPublic["BodyWasHTML"]->True)。ingest 時 HTML テキスト化導入前のメール用 backfill。要約も作り直すには別途 SourceVaultInferMailDerivedBatch["Refresh"->...] を実行する。
→ Association
Options: "Limit" -> Infinity, "DryRun" -> False (True で件数だけ数え書込まない), "Persist" -> True, "CheckpointEvery" -> 20
### SourceVaultMailSnapshotGet[recordId_String]
→ Association | Missing["NotFound"] ロード済み (in-memory) の snapshot を返す。
### SourceVaultMailSnapshotList[]
→ List[Association] ロード済み snapshot の全リストを返す。
### SourceVaultMailSnapshotDecryptBody[snapshot_Association]
snapshot の暗号化 body を復号して返す (MAC 検証経由)。
→ Association `<|Status->"Ok", Body, PlaintextReturned->True|>` または `<|Status, Reason, ...|>` (暗号化本文が無ければ Reason->"NoEncryptedBody")
### SourceVaultMailParseEmails[headerValue_String]
ヘッダ文字列からメールアドレス文字列のリストを抽出する (文字列以外は {})。
→ List[String]

## 本文の診断・修復
### SourceVaultMailBodyProfile[recordId_String] / [{recordId, ...}] / [mbox_String, period, opts]
保存された本文の「形」だけを返す診断関数。本文の文字は返さない。文字化け・復元の調査用。period は "YYYYMM" など (SourceVaultMailEnsureLoaded と同じ。mbox 形は該当シャードを自動ロードする)。
→ 単一: Association (RecordId, Date, "Classes" (文字の種類ごとの数), "LineLengths", "LineKinds" (行の種類: J=日本語, A=ASCII, U=URL, E=空, X=その他), "Shape" (形のラベル: Japanese / URLOnly / ASCII / Garbled:<直し方> / Suspect:<疑い> / Damaged / Empty / OtherScript / BodyUnavailable), "Hints" (手がかり), "Repairs" (元に戻せる文字化けの直し方とその結果の数), "HighBit" (8 ビット欠落の形のときのみ `<|"UTF-8", "ShiftJIS", "Best"|>` の数値、他は None), "WasHTML", "Charset", "Repaired", "Damage", "Derived" (概要の状態 `<|Status, Grounding, Attempts, LastReason, SummaryLength|>`) 等)
→ 複数/mbox 形: `<|Count, Shapes, Repairable, Mails|>`
Options: "From" -> All (差出人にその文字列を含むものに絞る), "Subject" -> All (件名の部分一致), "Limit" -> 200 (絞り込みは mbox 形で有効)
### SourceVaultMailBodyRepair[mbox_String, period, opts]
元に戻せる文字化け (途中で違う文字コードとして読まれた本文) を、保存済みの本文に当てて直す。period は必須。既定は DryRun で、直せる件数と直し方だけを返し保管先は変えない。"DryRun"->False で本文を書き直し、元の本文は BodyBeforeRepair として暗号化したまま記録に残し、概要は作り直し対象 (Pending) に戻す。直し方の名前は SourceVaultMailBodyProfile の "Repairs" に出る。8 ビット目が落ちた本文 (UTF8HighBitStripped・ShiftJISHighBitStripped) は、どちらとも読める箇所を 〔A|B〕、説明の付かない制御文字を 〓 で示す。
概要の作り直しは LLM を通数ぶん呼ぶので、フロントエンドにつながったカーネルでは `ClaudeGenerateMailSummaries[mbox, Infinity, period]` で別プロセスに任せる (結果の "Next" にその式が入る。実行はされない)。SourceVaultMailAddSummaries をノートブックで直接評価すると終わるまでフロントエンドを塞ぐ。
→ Association `<|Status, MBox, Selected, Repairable, Repairs, Repaired, NothingToRepair, FailedBodyDecrypt, FailedEncrypt, DryRun|>` (+ 書き直しがあれば "Next")
Options: "From" -> All, "Subject" -> All, "Limit" -> 200, "DryRun" -> True (False 以外はすべて DryRun), "Repair" -> Automatic (直し方の名前。Automatic は最初に効くもの), "Persist" -> True
例: `SourceVaultMailBodyRepair["univ", "202611", "From"->"example.jp"]` → 件数確認後に `"DryRun"->False`

## ストア操作
### SourceVaultMailStoreRoot[]
→ String snapshot store のルートディレクトリパスを返す。
### SourceVaultMailStorePath[]
→ String 旧単一ファイル snapshots.svmail のパス (移行用)。
### SourceVaultMailShardPath["mbox/yyyymm"]
→ String 月次シャードファイルのパスを返す。
### SourceVaultMailStoreLoad[]
in-memory store を空にして全シャードを読み込む (重い)。通常は SourceVaultMailEnsureLoaded を使う。
→ Association `<|Status, Root, Shards, Count|>`
### SourceVaultMailStoreSave["All"->False]
変更のあった月次シャードのみ (All->True で全シャード) を byte-exact 保存し、索引 sidecar (.svmailidx) を自動更新する。
→ Association `<|Status, Shards, ...|>`
Options: "All" -> False
### SourceVaultMailAvailableShards[mbox_:All]
ディスク上のシャード `{mbox, yyyymm}` の一覧をロードせずに返す。ファイル同期の競合コピー (`202611 (HOST conflicted copy ...).svmail` のように月名が英数字・_・- 以外を含むもの) は月として扱わない (残すが読まない。索引 sidecar の走査も同様)。
→ List[{String, String}]
### SourceVaultMailEnsureLoaded[mbox_String, period_:Automatic]
指定 mbox の必要分シャードのみをメモリへ遅延ロードする。既ロードは再読込しない。
period: `"YYYYMM"` | `{"YYYYMM", "YYYYMM"}` (範囲) | `"Latest"` / Automatic (最新月) | 整数n (直近n月) | All。それ以外の形 (整数の {年,月}、"YYYY" 等) は該当 0 件になる。period は位置引数だが `"Latest"->n` / `"Period"->n` の Rule 形でも受け付ける (SourceVaultMailView の `"Latest"` オプションと続けて書いても黙って 0 件にならないための互換)。
→ Association `<|Status->"Ensured", MBox, Period, Shards, NewlyLoaded, InMemory|>`
例: `SourceVaultMailEnsureLoaded["imai", 3]` (直近3月ロード)
注: 検索して表示するだけなら EnsureLoaded は不要 — `SourceVaultMailSearchIndexView` (索引 sidecar 検索 + ✉/☰ で必要シャードだけ遅延ロード) を使う。`All` の全ロードは全期間の一括処理 (サマリー付与・identity backfill 等) 専用。
### SourceVaultMailLoadShard["mbox/yyyymm"]
1シャードをロードする。
→ Integer (ロードした snapshot 数。ファイルが無ければ 0)
### SourceVaultMailUnloadAll[]
メモリ上の全 snapshot を解放する。
→ Association `<|Status -> "Unloaded"|>`
### SourceVaultMailLoadedCount[]
→ Integer 現在メモリにある snapshot 数。
### SourceVaultMailMigrateToShards[]
旧単一ファイル snapshots.svmail を mbox×月のシャードに移行し、旧ファイルを .premigration.bak にリネームする。
→ Association `<|Status->"Migrated", Snapshots, Shards, OldFile|>` または `<|Status->"NoLegacyFile", Path|>`
### SourceVaultMailInteractionStats[recordId_String]
メール操作記録 `<|"OpenCount","LastOpened","RepliedCount","RepliedAt"|>` を返す。本文表示で開封回数、返信送信で返信済を記録する。引数なし版 `SourceVaultMailInteractionStats[]` は全件 (RecordId キー) を返す。記録は `<storeRoot>/interaction.json` (Dropbox 共有、書込前に再読込してマージするので複数 PC で累積する。本文・ヘッダは一切含めない)。
→ Association

## 検索・索引
### $SourceVaultMailCategories
型: List[String], 値: `{"InfoProvision", "AttendanceRequest", "TaskRequest", "Confirmation", "Report", "Notice", "Other"}`
メールカテゴリ語彙: InfoProvision (情報提供), AttendanceRequest (出席依頼), TaskRequest (作業依頼), Confirmation (確認・承認依頼), Report (報告), Notice (通知・一斉配信), Other (その他)。Derived.Category と検索オプション `"Category"` で使う。日本語名 (`"作業依頼"` 等) でも検索可。
### SourceVaultSearchMailSnapshots[query_String:"", opts]
ロード済みスナップショットを subject/summary 部分一致 (大小文字無視) + フィルタ条件で検索する。
→ List[Association]
Options: "From" -> Automatic (From 部分一致), "To" -> Automatic (To 部分一致), "FromContact" -> Automatic, "MBox" -> Automatic, "DateFrom" -> Automatic, "DateTo" -> Automatic (日単位包含), "HasAttachment" -> Automatic, "Category" -> Automatic, "HasDeadline" -> Automatic, "DeadlineFrom" -> Automatic, "DeadlineTo" -> Automatic, "MinPriority" -> Automatic, "MaxPriority" -> Automatic, "MinPrivacy" -> Automatic, "MaxPrivacy" -> Automatic, "ExcludeAgenda" -> False, "AgendaItems" -> Automatic, "Resolved" -> All (False=未対応のみ / True=対応済みのみ / All=両方), "Work" -> All (案件の作業状態で絞る。下記), "SortBy" -> Automatic ("Date"|"Priority"|"PrivacyLevel"|"Deadline"。Automatic は Newest が True なら "Date"、それ以外は並べ替えなし), "SortOrder" -> "Desc" ("Desc"/Descending 以外は昇順。〆切の近い順は "Asc"), "Newest" -> True, "Limit" -> Automatic
例: `SourceVaultSearchMailSnapshots["Cerezo", "Category"->"TaskRequest", "DeadlineFrom"->今日, "DeadlineTo"->週末, "Limit"->20]`
#### "ExcludeAgenda" / "AgendaItems" — アジェンダ掲載分を差し引く
ルーチンアジェンダ (`SourceVaultRoutineAgendaView` / `SourceVaultRoutineAgendaData` の ✉ 要対応メールバンド = 作業依頼/出席依頼/確認・〆切ありのオーナー宛てメール) が**既に拾っているメールを一覧から除外**する。アジェンダで対応するメールを一覧でもう一度チェックする二度手間を無くすためのオプションで、検索/一覧/View 関数 (`SourceVaultSearchMailSnapshots` / `MailSearchSummary` / `MailDataset` / `MailView` / `MailSearchIndex` / `MailSearchIndexView`) が同じオプションを共有する。
- `False` (既定): 除外なし = 従来動作
- `True`: アジェンダ項目とその**スレッド全体** (ThreadRecordIds) を除外
- `"Item"`: 代表メールだけを除外 (同スレッドの他の便は一覧に残す)
- `{rid, ...}`: 明示指定した RecordId を除外 (テスト注入・任意の除外)
`"AgendaItems"` (既定 `Automatic`) はアジェンダ項目の供給源。`Automatic` は `SourceVaultMailAgendaItems[]` をライブ計算 (索引だけを読む軽量パス) し、結果を `$SourceVaultMailAgendaExcludeCacheTTL` 秒 (既定 60、`0` で無効) だけ使い回す。アジェンダを表示した直後なら `SourceVaultMailAgendaItems[]` や `SourceVaultRoutineAgendaData[]` の戻り値をそのまま渡せば再計算しない (`<|"Items"->{...}|>` / `<|"Mail"->{...}|>` / 素の item リスト いずれも可)。除外は **Limit 適用より前**に行うので、`"Limit"->50` の枠が除外分で食われることはない。mailagenda 層へは弱結合 (rule 11): 未ロード・計算失敗時は除外なしで全件返る。
例: `SourceVaultMailSearchIndexView["", "MBox"->"univ", "ExcludeAgenda"->True]` (アジェンダで処理する要対応メールを除いた「それ以外のメール」だけを確認する)
#### "Resolved" — 対応済み/未対応で絞り込む
上記6関数が共有するフィルタ。「対応済み」判定は agenda.json の解決記録 (Dismissed/NotebookCreated/TodoCreated)、または返信送信済み (`SourceVaultMailInteractionStats` の RepliedCount>0) のいずれかを指す。
- `All` (既定): フィルタなし
- `False`: 対応済みを除き、未対応メールのみ
- `True`: 対応済みメールのみ
`"ExcludeAgenda"` が「アジェンダに載っている要対応メール」を除くのに対し、`"Resolved"` は「対応が済んだかどうか」で絞る補完オプションで併用できる (例: `"ExcludeAgenda"->True, "Resolved"->False` で「アジェンダにも載らず・未対応の」メールだけを見る)。
#### "Work" — 案件の作業状態で絞り込む
上記6関数が共有する。メールが属する work item の状態で絞る (SourceVault_series.wl への弱結合。未ロードなら何も絞らない)。`"Resolved"` はメール1通 (返信/確認済/ノートブック/todo) を見るのに対し、`"Work"` は案件全体 (スレッドの経緯・オーナーの判断・紐付くノートブックや todo・後着メール) を見る。
- `All` | `Automatic` (既定 All): フィルタなし
- `"Open"`: 未完了 (提案・再提案・進行中・保留・未分類)
- `"Untracked"`: どの workflow にもまだ取り上げられていない (提案・再提案・未分類)
- `"Closed"`、状態名 (`"Done"`, `"Rejected"`, `"NoAction"` 等)、またはそれらのリスト
状態を判定できないメールは常に通す (黙って隠さない)。
### SourceVaultMailSummaryRow[snapshot_Association]
一覧表示用の低漏洩行を返す。From は AddressBook 解決時は表示名。Category は依頼カテゴリトークン、Deadline は〆切の ISO 文字列 (無ければ Missing)。
→ Association `<|Date, From, Subject, Category, Deadline, Priority, PrivacyLevel, MaildbPrivacy, Attach, MBox, RecordId, BodyEncrypted|>`
### SourceVaultMailSearchSummary[query_String:"", opts]
検索結果を SummaryRow のリスト (新着順・Limit 適用) で返す。opts は SourceVaultSearchMailSnapshots と同じ。
→ List[Association]
### SourceVaultMailDataset[query_String:"", opts]
検索結果を素の Dataset で返す (列ソート用、ボタン無し)。opts は SourceVaultSearchMailSnapshots と同じ。
→ Dataset
### SourceVaultMailSearchIndex[query:""|{kw1,kw2,...}, opts]
ディスク上の軽量メタデータ索引 (各 shard の .svmailidx sidecar) のみを走査し、snapshot 本体 (本文暗号文) をメモリへロードせずに低漏洩メタ/サマリー行を返す。"To" は索引の ToRaw、"FromContact" も索引値で絞れる。年単位の全メールをロードし続けなくても検索できる。DateFrom/DateTo 指定時は該当月の sidecar だけを読む。同一 RecordId の重複行は1行にまとめる。索引は SourceVaultMailStoreSave 時に自動更新され、既存データには SourceVaultMailRebuildMetadataIndex で一括生成する。opts は SourceVaultSearchMailSnapshots と同じ ("ExcludeAgenda"/"AgendaItems"/"Resolved"/"Work" も共有)。query は文字列 (件名/要約への部分一致) のほか文字列リストも可で、リストはいずれかに部分一致する OR 検索になる。**ノートブックに表示するときは View 版 `SourceVaultMailSearchIndexView` を使う** (core=連想を返す純データ関数/View=Dataset+UI+表示件数制限、の役割分担。一覧をユーザーに提示するときは戻り値を手組みの Dataset にせず View 版を使うこと)。
→ List[Association] (SummaryRow 形 + Summary + AccessTags/FromRaw/ToRaw/FromContact/AttachmentCount/ShardKey/IndexSchemaVersion(=2))
索引行の実体は 1 行 = `BaseEncode[BinarySerialize[row]]`。PayloadRefs (本文・ヘッダ暗号文) は一切含まない。`AccessTags` は Derived.AccessTags を surface したもので (既定 `{}` = untagged)、本文を読まずに MCP の scope gate に使える。
例: `SourceVaultMailSearchIndex["報告", "MBox"->"imai", "Limit"->50]`
例: `SourceVaultMailSearchIndex[{"科研","KAKENHI","学振"}, "MBox"->"univ"]` (OR 検索)
### SourceVaultMailSearchIndexView[query:""|{kw1,kw2,...}, opts] / [rows_List]
`SourceVaultMailSearchIndex` の **View 版**。索引 sidecar だけで検索し (**SourceVaultMailEnsureLoaded 不要・シャード非ロード=速い/省メモリ**)、結果を UI つき Dataset で表示する。行ごとに **✉** (本文表示: その行の shard だけを遅延ロードして復号・別窓表示) と **☰** (スレッド窓: `SourceVaultMailThreadNotebook`)。列に作業状態 (Work。SourceVault_series.wl 未ロードなら空) を持つ。表示件数は `$SourceVaultMailViewMaxRows` で制限。PL≥0.5 を含む結果は機密ラップ。索引 sidecar 必須 (無ければ `SourceVaultMailRebuildMetadataIndex[]` で構築)。**メール検索のノートブック表示はまずこれを使う**。opts は SourceVaultMailSearchIndex と同じ。`[rows]` の行リスト直渡し形は `SourceVaultMailSearchIndex` の戻り値 (自前 Select で絞った部分集合でも可) を同じ UI で表示する。0 件は「該当なし」表示。
→ Pane[Dataset] (UI)
例: `SourceVaultMailSearchIndexView["Zoom", "MBox"->"univ", "SortBy"->"Date", "SortOrder"->"Desc"]`
### SourceVaultMailThreadNotebook[recordIdOrRow, opts]
スレッド全体を **1 つのノートブック窓にアウトライン表示**する (front end)。引数は RecordId または索引行。スレッド=同一 MBox・正規化件名 (Re:/Fwd: 剥がし) 一致で、**メンバー特定は索引 sidecar のみ**。本文表示に必要なシャードだけ遅延ロードして復号し、各メールを `Section` (日付+差出人) + `Subsection` (件名) + 本文 `Text` のセルグループで並べる=FE のアウトライン/折りたたみ操作がそのまま効く。全セルはスレッド最大 PrivacyLevel で機密マーク (この窓からの LLM 呼び出しは cloud gate 対象)。開封記録も付く。
→ Association `<|Status("Shown"|"NoFrontEnd"), Mails, PrivacyLevel, LoadedShards|>` または `<|Status->"Error", Reason->"RecordNotFoundInIndex"|>`
Options: "MaxMails" -> 50
例: 検索行の ☰ ボタン、または `SourceVaultMailThreadNotebook[recordId]`
### SourceVaultMailIndexGet[recordId_String]
索引 sidecar から該当 RecordId の低漏洩メタ/サマリー行を1件返す (snapshot 本体はロードしない)。MCP の単一 URI 解決 (sourcevault_get) 用。
→ Association | Missing["NotFound"]
### SourceVaultMailIndexedCount[mbox_:All]
→ Integer ディスク上の索引 sidecar に含まれる行数 (索引済みメール数)。
### SourceVaultMailRebuildMetadataIndex[mbox_:All]
ディスク上の各 shard を一時的に読み、低漏洩メタデータ索引 sidecar (.svmailidx) を再生成する ($iSVMDStore は変更しない)。既存 .svmail からの初回構築・再構築に使う。
→ Association `<|Status, Shards, Rows, Root|>`
### SourceVaultIdentityBackfillFromMail[opts]
ロード済み snapshot の平文 From/To/Cc を走査して識別子 (2層アドレス帳) を一括生成する。再取込不要。スコープは先に SourceVaultMailEnsureLoaded で決める。
→ Association `<|Status, SnapshotsScanned, IdentifiersBefore, IdentifiersAfter, Persisted|>`
Options: "Persist" -> True

## IMAP 取得
### SourceVaultMailFetchNew[mbox_String, opts]
IMAP から新着のみ取得し snapshot 化して store に保存する。RecordId で既存と重複排除する (Overwrite->True なら同一 RecordId も再取得・上書き)。既定は LLM 処理なし。対象月の既存シャードは保存前に自動ロードする (既存メールの要約は保全される)。取込完了後 PostFetchHooks を実行し各フックの戻り値を結果に載せる (フック失敗は fetch を壊さない)。
→ Association `<|Status->"Ok", MBox, Fetched, New, Stored, Overwritten, Duplicates, Processed, ProcessMode("Inline"|"Deferred"), BodyDecoding, BodyDecodingStored, PostFetchHooks|>` (BodyDecoding=本文の文字コード (宣言 > 実際に使ったもの) ごとの通数, BodyDecodingStored=そのうち書き込んだメールだけの内訳)。失敗は `<|Status->"Error", Reason("BadSearchFrom"|"FetchFailed"|"IMAPError"), MBox, Detail|>`
Options: "Period" -> "Latest" ("Latest"=直近14日 | 整数n=直近n日 | {年,月} | {年,月,日} | {from,to} | "YYYYMM" | "YYYY"), "Process" -> False (True で取込時に LLM 派生処理), "MessageSource" -> Automatic (Automatic はアカウントの "AuthMethod" を $SourceVaultMailSourceProviders で解決。未登録/該当プロバイダ無しなら実IMAP=Python imaplib。関数を直接渡せば注入・headless テスト可), "Inferencer" -> Automatic (実LLM=LM Studio, 注入可), "Persist" -> True, "MaxEmails" -> Automatic, "Overwrite" -> False, "OverwriteFilter" -> All (Overwrite 時、関数を渡すと既存記録のうちその関数が True を返すメールだけを書き直す。一部の差出人の本文だけを取り直す修復用。関数は取得した記録 `<|"id", "date", "subject", "from", "to", "cc", "body", …|>` を受け取る), "SearchFrom" -> None (文字列を渡すと差出人にその文字列を含むメールだけをサーバで探して取り込み、その月の全部を読まずに済む。使える文字は英数字と @ . _ -、100字まで)
例: `SourceVaultMailFetchNew["univ", "Period"->"202611", "Overwrite"->True, "SearchFrom"->"example.jp"]`
### SourceVaultRegisterPostFetchHook[name_String, f]
SourceVaultMailFetchNew の取り込み完了時に呼ぶフック `f[mbox, fetchResult]` を登録する。フック失敗は fetch を壊さない。
→ (副作用)
### SourceVaultUnregisterPostFetchHook[name_String]
post-fetch フックの登録を解除する。
→ (副作用)
### SourceVaultPostFetchHooks[]
→ List[String] 登録済み post-fetch フック名のリスト。

## 派生処理 (LLM)
### SourceVaultMailDerivedPendingQ[snapshot_Association]
→ True | False 派生 (PL/優先度/概要) が未処理 ("Pending") なら True。旧 snapshot は Summary 空で True。
### SourceVaultMailDerivedPending[opts]
→ List[Association] ロード済み store の中で派生未処理の snapshot リスト。
Options: "MBox" -> Automatic (文字列でその mbox に限定), "DateFrom" -> Automatic, "DateTo" -> Automatic (DateObject/文字列/{y,m,d}、日単位包含)
注: オプション付きでも必ず評価されるので `Length[SourceVaultMailDerivedPending["MBox"->"univ", ...]]` は実件数を返す。
例: `Length[SourceVaultMailDerivedPending["MBox"->"univ", "DateFrom"->{2026,6,1}, "DateTo"->{2026,6,30}]]`
### SourceVaultMailInferDerived[mailspec_Association]
mailspec (date/subject/from/to/cc/body) からローカル LLM で派生を推論する (優先度は構造的に別計算)。Category は $SourceVaultMailCategories のトークン。Deadline は ISO 文字列または Missing["None"]。$SourceVaultMailGroundingGate が True (既定) なら出力を SourceVaultMailDerivedGroundingCheck にかけ、未接地は再試行のうえなお未接地なら `<|Status->"Error", Reason->"UngroundedOutput"|>` を返す (保存しない)。送る前に送信先の上限を確かめる (rule 107): 本文の PL はこの推論で決まるので未知 = 1.0 として扱い、Subnet を信用していない同じ LAN の別機 (上限 0.25) など上限が届かない送信先には送らず `<|Status->"Error", Reason->"AccessLevelExceeded"|>` を返す (各派生フィールドは Missing["NotGenerated"]。LLM 不達は `Reason->"LLMUnavailable"`)。判定は `ClaudeCode`ClaudeLocalLLMAccessCheck` で、claudecode 未ロードなら確認しない。
→ Association `<|WorkRequest, PrivacyLevel, Category, Deadline, Summary, Status|>`
受信者ベースの決定的 privacy フロア (defense-in-depth): snapshot に派生を適用する際、LLM 推論 PrivacyLevel に**受信者(To/Cc)由来の下限**を `Max` で additive 適用する。**オーナーが直接の To/Cc 受信者・非 bulk・少数宛 (≤ 4 名)** のメール = 個人/小グループ通信とみなし `PrivacyLevel` を `$SourceVaultMailPersonalPrivacyFloor` (既定 0.6) 以上に保証する。ML/一斉配信はオーナーが To/Cc に入らず (position=Bulk)・bulk/多数宛は対象外 (floor 0.0)。フロアは privacy を**上げるだけ**。`$SourceVaultMailPersonalPrivacyFloor = 0.0` で無効化。owner 未設定時は無効。下限値は `SourceVaultMailRecipientPrivacyFloor[snapshot]` で取れる。新しく推論した PrivacyLevel を適用するときは、前の値に付いていた学習調整の記録 (`Derived.FeedbackAdjustment`) を落とす (SourceVault_mailfeedback が古い記録の基準値から調整を始めないようにするため)。
### SourceVaultInferMailDerivedBatch[opts]
未処理 snapshot の派生をローカル LLM で増分生成し in-place 更新する。CheckpointEvery 件ごとに dirty シャードを保存する (中断耐性: 強制終了しても "Processed" 済みは pending に戻らず再処理されない)。生成したサマリーは接地判定 (SourceVaultMailDerivedGroundingCheck) を通過したものだけを保存する。
**「<mbox> の (期間) メールにサマリーを追加」は SourceVaultMailAddSummaries[mbox, period] を使うこと** (EnsureLoaded を内包し外部ジョブでも自己完結)。本関数を直接呼ぶときは "MBox" で対象 mbox を必ず絞る — 無指定だとロード済み全 mbox を処理する。
→ Association `<|Status, PendingBefore, InDateRange, Selected, Processed, Failed, FailedBodyDecrypt, FailedLLM, FailedGrounding, GroundingRejected, RemainingPending|>` (FailedGrounding=未接地で保存しなかった件数, GroundingRejected=再試行上限で閉じた件数)
Options: "MBox" -> Automatic (Automatic=ロード済み全 mbox), "Limit" -> 50 (フィルタ後の件数上限。範囲内全件なら Infinity), "DateFrom" -> Automatic, "DateTo" -> Automatic (DateObject/文字列/{y,m,d}、日単位包含), "Refresh" -> None (None=Pending のみ / "MissingCategory"=Category 未生成の処理済み旧 snapshot も再処理 / "Ungrounded"=Pending と保存済みサマリーが接地判定に落ちる処理済みを再処理 (MBox/DateFrom/DateTo を先に適用) / All=全件 / Function=述語一致を再処理), "Inferencer" -> Automatic (実LLM, 注入可), "CheckpointEvery" -> 20, "Persist" -> True
例: `SourceVaultInferMailDerivedBatch["MBox"->"univ", "Limit"->Infinity, "DateFrom"->{2026,6,1}, "DateTo"->{2026,6,30}]`
例: `SourceVaultInferMailDerivedBatch["Refresh"->Function[s, StringContainsQ[ToString@s["MailMetadataPublic"]["Subject"], "Cerezo"]]]`
例: `SourceVaultInferMailDerivedBatch["Refresh"->"Ungrounded", "MBox"->"univ"]`
### SourceVaultMailAddSummaries[mbox_String, period_:"Latest", opts]
mbox の指定期間を SourceVaultMailEnsureLoaded でロードしてから SourceVaultInferMailDerivedBatch で一括生成・保存する正準エントリポイント (外部 WolframScript ジョブへ退避してもロードから自己完結)。**「<mbox> の<期間>メールにサマリーを追加」はこの1関数で完結する** — 直接 EnsureLoaded+InferMailDerivedBatch を組まないこと。period は SourceVaultMailEnsureLoaded と同じ語彙 ("Latest" | "YYYYMM" | {"YYYYMM","YYYYMM"} | 整数n=直近n月 | All。「6月」= 当年なら "202606")。period はロード範囲を決めるもので、バッチはその mbox のロード済み対象全体を処理する (日付で厳密に絞るには DateFrom/DateTo)。
"RepairBodiesFrom"->"example.jp" を付けると、要約の前に期間内のその差出人の 8 ビット欠落本文などを SourceVaultMailBodyRepair で戻す。"Limit"->0 なら本文の修復だけを行う。`ClaudeGenerateMailSummaries[mbox, n, period, "RepairBodiesFrom"->...]` で修復と要約の両方が別プロセスで走る。
→ Association `<|Status, MBox, Period, Loaded, Batch|>` (+ 修復指定時 "Repair")
Options: "Limit" -> Infinity, "Persist" -> True, "CheckpointEvery" -> 3, "Refresh" -> None (None=未処理のみ / "MissingCategory" / "Ungrounded" / All), "DateFrom" -> Automatic, "DateTo" -> Automatic (期間で絞らない), "RepairBodiesFrom" -> None
例: `SourceVaultMailAddSummaries["univ", "202606"]` (univ の 2026 年 6 月をロードして一括サマリー)
### SourceVaultRegisterMailspecEnricher[name_String, f]
LLM へ渡す mailspec を拡張する enricher を登録する (Cerezo.wl 等の拡張用)。`f[mailspec, snapshot]` が変更後の mailspec を返す。非該当/失敗時は mailspec をそのまま返す。Derived.DerivedEnrichment に名前が記録される。取り込み・保存レコード形式には影響せず、未登録なら完全素通し。
→ (副作用)
### SourceVaultUnregisterMailspecEnricher[name_String]
mailspec enricher の登録を解除する。
→ (副作用)
### SourceVaultMailspecEnrichers[]
→ List[String] 登録済み mailspec enricher 名のリスト。
### SourceVaultMailDerivedGroundingCheck[snapshot_Association] / [mailspec_Association, summary_String]
生成サマリーがそのメール自身 (subject/from/to/cc/body) の実文に接地しているかを、アンカー語 (5文字以上の英字固有名詞等) の出現率から決定論的に判定する。2026-08-19 に発生した LM Studio KV/prompt cache 混入 (Coursera 宛メールのサマリーが別件 SIG26 メールの内容になった事故) を検出するための書き込み関所。
→ Association `<|Grounded, Score(アンカー語の実文中出現率), Found, Total, HeaderHit, LatinHits, ForeignAnchors(本文に無い6文字以上の英字固有名詞=部分混入の兆候), Suspect, Reason|>`
### SourceVaultMailUngroundedDerived[opts]
処理済み snapshot のうち保存済みサマリーが接地判定に落ちるもの (空サマリー / Rejected / 他メールの内容 / Suspect=本文に無い固有名詞を含む) を返す。再推論は `SourceVaultMailAddSummaries[mbox, period, "Refresh"->"Ungrounded"]`。
→ List[Association]
Options: "MBox" -> Automatic, "DateFrom" -> Automatic, "DateTo" -> Automatic

## 優先度計算
### SourceVaultMailRecipientPrivacyFloor[snapshot_Association]
受信者から決まる PrivacyLevel の決定的な下限を返す。オーナーが直接の To/Cc 受信者で、bulk でなく (送信者が no-reply 等でなく、To+Cc が 8 名未満)、To+Cc が 4 名以下のメールは $SourceVaultMailPersonalPrivacyFloor、それ以外 (owner 未設定・bulk・多数宛・$SourceVaultMailPersonalPrivacyFloor ≤ 0) は 0。引数が Association でなければ 0。派生の適用時に maildb が使う下限と同じもので、SourceVault_mailfeedback もこれを読んで学習値に掛ける。学習値はこの下限を割らない (人の明示訂正のみ下回れる)。
→ Real
例: `SourceVaultMailRecipientPrivacyFloor[SourceVaultMailSnapshotGet["<recordId>"]]`
### SourceVaultMailComputePriority[snapshot_Association, workRequest_, category_]
構造シグナル (送信者グループ重み + To/Cc 位置 + ML 判定 + LLM 依頼度 + LLM カテゴリ) から重要度 0.0–1.0 を決定的に計算する。"Notice" カテゴリは -0.30 減点。
→ Association `<|Priority, Components|>`
### SourceVaultMailExplainPriority[snapshot_Association]
snapshot の保存済み WorkRequest/Category を使って重要度の内訳 (Components) を返す。
→ Association `<|Priority, Components|>`
### SourceVaultMailRecomputePriorities[opts]
ロード済み snapshot のうち PriorityComponents ありのものについて、保存済み WorkRequest/Category から Priority を LLM なしで再計算し in-place 更新する (フィードバック層とユーザー修正も再適用)。優先度式変更を既処理メールへ反映するために使う。legacy maildb 由来の Priority は触らない。
→ Association `<|Status, Eligible, Recomputed, Total|>`
Options: "Persist" -> True
### SourceVaultSetPriorityGroupWeight[group_String, weight_?NumericQ, opts]
グループの重み (0.0–1.0 に Clip) を登録し vault config に保存する。
→ Association `<|Status->"Set", Group, Weight|>`
Options: "Persist" -> True
### SourceVaultPriorityGroupWeights[]
→ Association 登録済みグループ重みの全マップ。
### SourceVaultGroupWeightFor[group_String]
→ Real | Missing["NotSet"] グループの重み。
### SourceVaultPriorityGroupsLoad[]
グループ重み config をディスクから読み込む。
→ Association `<|Status, Count|>`

## アカウント管理
### SourceVaultRegisterMailAccount[assoc_Association, opts]
IMAP アカウント設定を登録し vault config に保存する。パスワードは保存せず CredKey (SystemCredential 名、取得は NBAccess`NBGetCredential) のみ記録する。同一 MBox は上書き。
必須キー: "MBox", "CredKey", "Server"。任意: "User", "Email", "Port" (既定 993)。provider 拡張キー "AuthMethod", "TenantId", "ClientId" (任意、文字列として保存。指定しない従来の IMAP アカウントは今までどおり)。"AuthMethod" を指定すると SourceVaultMailFetchNew は $SourceVaultMailSourceProviders 経由でそのプロバイダを既定 MessageSource に使う (例: SourceVault_mailgraph.wl の "Graph" = Microsoft 365/Exchange Online)。
→ Association `<|Status, MBox|>`
Options: "Persist" -> True
例: `SourceVaultRegisterMailAccount[<|"MBox"->"imai", "User"->"user@example.com", "Email"->"user@example.com", "CredKey"->"sv-imap-imai", "Server"->"imap.example.com"|>]`
### SourceVaultGetMailAccount[mbox_String]
→ Association | Missing["NotRegistered"] 登録済みアカウント設定 (パスワードは含まない)。
### SourceVaultMailAccounts[]
→ Dataset 登録済み IMAP アカウント設定の全件 (パスワードは含まない)。
### SourceVaultMailDefaultMBox[] / [mbox]
既定のメールボックスの名前を返す。メールボックスを名指ししない操作 (Routine Work パレットの「新着メール」など) が使う。順に、$SourceVaultMailDefaultMBox が文字列ならそれ、所有者のエンティティの "PrimaryMBox" (`SourceVaultUpdateEntity[1, <|"PrimaryMBox" -> 名前|>]` で登録)、登録済みの IMAP アカウントの最初の 1 つ。どれも無ければ `Missing["NoDefaultMBox"]`。`SourceVaultMailDefaultMBox[x]` は、x が空でない文字列なら x、Automatic なら `SourceVaultMailDefaultMBox[]` を返す。返すのはメールボックスの名前 (設定のキー) だけで、アドレス・認証情報・メールの中身は返さない (privacy 契約は Internal)。
→ String | Missing["NoDefaultMBox"]
### $SourceVaultMailDefaultMBox
既定のメールボックス。値は SourceVaultRegisterMailAccount で登録した IMAP アカウントの名前 ("MBox")。既定は Automatic で、SourceVaultMailDefaultMBox[] が所有者の設定から決める。文字列を入れると、それを使う。
### SourceVaultRemoveMailAccount[mbox_String, opts]
登録を削除する。
→ Association `<|Status, MBox|>`
Options: "Persist" -> True
### SourceVaultMailAccountsLoad[]
vault config からアカウント設定を読み込む。
→ Association `<|Status, Count|>`

## UI 操作 (表示系は front end 必須)
以下の `record` 引数は RecordId 文字列またはロード済み snapshot の Association。
### SourceVaultMailGetBody[record]
snapshot の暗号化本文を復号して返す。
→ Association `<|Status->"Ok", Body->String, ...|>` または `<|Status->"Error", Reason->String, ...|>`
### SourceVaultMailShowBody[record]
本文を新規ノートブックで表示する (front end 必須)。本文パネルには返信/全員に返信/翻訳して返信/翻訳表示に加えて、アジェンダ操作 (スレッド全体を表示 / ノートブックを作成して継承 / 確認のみ・対応済みにする) も常時付くので、`SourceVaultMailView` 等から開いたメールでも要対応メールと同じ操作ができる (継承・対応済みマークは SourceVault_mailagenda.wl ロード時のみ有効)。
→ Association `<|Status->"Shown"|>`
### SourceVaultMailTranslateBody[record]
メール本文を $Language (表示言語) に翻訳して返す (LLM, headless テスト可)。本文は readable 化 (HTML/改行正規化) してから翻訳する。訳文のみを出力させ、人名・団体名・固有名詞は原文表記のまま残す。
→ Association `<|Status->"Ok", Text->訳文, Translated->True, Lang->...|>` または `<|Status->"Error", Reason, ...|>`
### SourceVaultMailAttachmentDir[mbox_String, yyyymm_String]
→ String 旧 maildb 添付ディレクトリのパス (`<legacyRoot>/<mbox>/<yyyymm>_attachment`)。
### SourceVaultMailAttachments[record]
添付ファイルの `<|Name, Path, Exists|>` リストを返す。名前が snapshot 未記録の旧レコードは `{<|"Status"->"AttachmentNamesNotInSnapshot", "Hint", "Count"|>}`。
→ List[Association]
### SourceVaultMailOpenAttachment[record, name_String]
添付ファイルを SystemOpen で開く (front end 必須)。
→ Association `<|Status->"Opened", Path|>` または `<|Status->"Error", Reason->"AttachmentNotFound", Name|>`
### SourceVaultMailComposeReply[record, opts]
返信ドラフトを生成する (ロジックのみ、front end 不要)。オーナー宛アドレスは Cc から除く。
→ Association `<|Status->"Draft", To, Cc, Subject, InReplyToToken, Quoted, Body, RecordId|>`
Options: "ReplyAll" -> False (True で Cc 含む), "Body" -> "" (本文初期値)
### SourceVaultMailOpenReplyNotebook[record, opts]
返信用ウインドウ (To/Cc/件名/本文編集・ファイル添付・確認付き送信) を開く (front end 必須)。本文・訳文・引用のセル (翻訳プレビューへ渡す本文と送信する本文) はセル式から文字列をそのまま読む (FE の PlainText 書き出しは ↓ を `\[DownArrow]`、全角空白を 16 進表記、× を * に書き換えるため)。数式など組版ボックスの部分だけ FE に書き出させ、残るエスケープ表記は実文字へ戻す (読めない名前や送ってはいけない文字になるものは書かれたまま)。私用領域の WL 記号は FE の読み替え (`\[Rule]` → `->`) を使う。本文と引用は前後の空行だけを落とし、1 行目の全角空白の字下げは残す。
→ Association `<|Status->"ReplyNotebookOpened", Draft|>`
Options: "ReplyAll" -> False (True で全員に返信), "Translate" -> False (True で日本語で書いて元メールの言語に翻訳して送る。元メールの言語とフォーマル度を LLM で判定し、返信文の敬体/常体も加味する。旧 maildb replyMailTr 踏襲)
### SourceVaultMailSend[spec_Association]
メールを送信する。spec=`<|"To","Cc","Bcc","Subject","Body","Attachments"->{パス...}|>`。Bcc 省略時、$SourceVaultMailSendBccSelf が True ならオーナー主アドレス宛に控えを送る。$SourceVaultMailSignature が非空なら本文末尾に署名付加。存在しない添付は送信前に弾く。件名は 1 行にする (改行・タブの並びを空白 1 つに)。件名と本文 (署名込み) の文字は、↓ や全角空白など普通の文字はそのまま送り、送ってはいけない文字だけを実体を入れずエスケープ表記のまま見える形で残す: タブと改行以外の制御文字、双方向の上書き文字 (表示の偽装に使える)、単独サロゲートと非文字、私用領域の文字 (`\[Rule]` など WL 固有の記号)。本文の改行は LF に揃え、行区切り・段落区切り文字も改行にする。SourceVault_integrity.wl ロード時は公開の関所を通し、隔離中や Unknown の版を含む本文・添付は送らない ($SourceVaultIntegrityPublishFailClosed が True なら関所の欠落・例外でも止める)。送信結果は関所へ記録する。Mathematica の SendMail 設定 (Preferences > Internet Connectivity > Mail Settings) が必要。
→ Association `<|Status->"Sent", To, Cc, Bcc, Subject, Attachments|>` または `<|Status->"Error", Reason("NoRecipient"|"AttachmentNotFound"|"IntegrityPublishBlocked"|"SendMailFailed"), ...|>`
### SourceVaultMailView[query_String:"", opts]
検索結果を、行ごとに本文表示(✉)/添付ポップアップ(📎)/返信(↩) のクリック操作を備えた Dataset で返す (旧 maildb showMails 踏襲)。開封回数・返信済・対応済の列を持つ。opts は SourceVaultSearchMailSnapshots の全オプション + `"Latest"`。
→ Pane[Dataset] (0 件は「該当なし」表示)
Options: "Latest" -> Automatic (Automatic/None はロードもフィルタもしない。SourceVaultMailEnsureLoaded と同じ期間語彙を指定すると該当シャードを自動ロードし、**表示をその期間のシャードに限定**する。"MBox" 指定時はその mbox のみ、未指定ならディスク上の全 mbox。"Limit" は期間で絞ったあとに適用)
例: `SourceVaultMailView["", "MBox" -> "imai", "Latest" -> 3]` (直近3ヶ月をロードして表示)
### SourceVaultMailRowActions[snapshot_Association]
1行分のアクション (Body/Attachments/Reply ボタン Row) を返す。
→ Row
### SourceVaultAddressBookView[]
連絡先を整形 Dataset で表示する。列: Uid/表示名/かな/メール/分類/信頼/MaxPL/AccessTags。
→ Dataset
### SourceVaultIdentityLinkUI[opts]
識別子を実体に紐付ける編集表 (front end)。各行で新規実体作成またはマージ操作。
→ (front end 表)
Options: "ShowLinked" -> False (True で既リンクも表示), "Limit" -> 200
### SourceVaultEntityView[]
実体 (人/組織/Bot/ML) の一覧 Dataset。列: Uid/種別/表示名/かな/識別子数/グループ/重み/信頼。各行に編集ボタン。
→ Dataset
### SourceVaultEntityEditUI[entityIdOrUid]
実体1件の編集フォーム (front end)。表示名/種別/漢字/ローマ字/かな/分類/グループ/重み/所属/信頼を編集して保存する。
→ (front end フォーム)

## privacy 伝達 (2026-07-21 改修) — 詳細は `api_privacy.md`
メール系関数の PL は**評価スコープの透かし** (`SourceVault_privacy.wl`) で出力に伝わる。以前は入力セルのテキスト正規表現に依存していたため、別名シンボル・変数・`Map`・ClaudeEval 経由だと出力セルが機密マークされずに素通りしていた。
- **Core 系** (行データを返す): `SourceVaultSearchMailSnapshots` / `SourceVaultMailSearchIndex` は返り値の最大 `PrivacyLevel` を `SourceVaultNotePrivacyOf` で透かしに立てる。**値の形は変えない**。
- **View 系** (表示オブジェクトを返す): `SourceVaultMailView` / `SourceVaultMailSearchIndexView` は `SourceVaultPrivateView` を通り、PL ≥ 0.5 なら `SourceVaultPrivate[Pane[...], pl]` に包まれる (赤枠 + 「機密 / Confidential PrivacyLevel x.xx」バッジ)。構造を検査するコード/テストは `SourceVaultPrivacyUnwrap` を通すこと。
- View 用バッジを Core 系に付けてはいけない — `Dataset[SourceVaultMailSearchSummary[...]]` のような下流が壊れる。
- **機密生成ヘッド表** (NBAccess`NBRegisterConfidentialHead) は索引 sidecar 経路も含む: `SourceVaultMailSearchIndex` / `SourceVaultMailSearchIndexView` / `SourceVaultMailIndexGet` / `SourceVaultMailThreadNotebook` / `SourceVaultMailShowBody` 等。
- **privacy 契約** を `iSVMDRegisterPrivacyContracts` でロード時登録する (私的データを出す mail 系 20 関数が Class "Private"、`SourceVaultMailRecipientPrivacyFloor` は "Internal")。新しい関数を足すときはここに追加し、`test codes/SourceVault_privacy_gate.wls` を通すこと。
### SourceVaultMarkConfidentialViewCells[nb_:EvaluationNotebook[]]
まず privacy 層の未処理マーク (透かし由来・テキスト非依存) を流し込み、続いて notebook 内の生データ出力セル (SourceVaultMailView / MailDataset / MailSearchSummary / MailSearchIndex(View) / SourceVaultFindTodos 等) を含まれる最大 PL で機密マークする。メールは Derived.PrivacyLevel、Todo はソースノートブックの Publishable による (全 Public なら 0.0=マークせず、1つでも非 Public なら 1.0)。クラウド LLM (閾値0.5) へはスキーマのみ、ローカル LLM (閾値1.0) へは全文。サマリー/予定表 (SourceVaultUpcomingSchedule 等) はクラウド安全なので対象外。検出対象は共有レジストリで拡張される (SourceVault_eagle.wl ロード時は Eagle View/Dataset/Search/GeoView も対象)。
→ List[Association] `{<|"Cell"->idx, "PrivacyLevel"->pl|>, ...}`
### SourceVaultMailMarkViewCells[nb_:EvaluationNotebook[]]
SourceVaultMarkConfidentialViewCells の別名 (後方互換)。
→ List[Association]
### SourceVaultMailEnableAutoConfidential[]
NBAccess`NBMakeContextPacket にフックを装着し、ClaudeEval/ClaudeQuery の文脈構築直前に SourceVaultMarkConfidentialViewCells で生データ出力セルを自動機密マークする (冪等、ロード時に自動有効化)。
→ Association `<|Status->"Enabled", Hook|>`
### SourceVaultMailDisableAutoConfidential[]
SourceVaultMailEnableAutoConfidential[] で装着したフックを解除し、NBMakeContextPacket を元に戻す。
→ Association `<|Status->"Disabled"|>`

## 横断検索連携 (SourceVaultSummaries provider)
mail は SourceVaultSummaries 横断検索 (eagle/sources 等と混在検索) の provider として自己登録する (`$SourceVaultSummaryProviders["mail"]`、行タイトルアクションは `$iSVRowTitleActions["mail"]`)。`.svmailidx` sidecar のみを走査し本文暗号文はロードしない。共通スキーマ `<|Kind->"mail", Id, URI->"sv://record/<RecordId>", Title(=Subject), Authors(=From), Published, Summary, URL, File, Date, PrivacyLevel|>` へ投影する (Title は件名欠落時 `"(件名無し)"` / 暗号化時 `"(件名無し・暗号化)"`、PrivacyLevel 欠落は fail-safe で 1.0)。行タイトルのクリックはメール専用の表示関数を使う: タイトル/サマリークリック → SourceVaultMailShowBody (✉ と同じ本文窓)、「▶ 開く」→ SourceVaultMailThreadNotebook (☰ と同じスレッド窓)。いずれも索引行の ShardKey から必要シャードだけ遅延ロードし、復号できない場合は低漏洩ヘッダ (Subject/From/Date/PL/URI) だけの窓にフォールバックする。全文/サマリーの詳細取得は本 API (SourceVaultMailSearchSummary 等) を別途使う。この連携は自動登録のみで公開関数は無い。

## 設定変数
### $SourceVaultMailStoreRoot
型: String, 初期値: PrivateVault/mail/snapshots
mail snapshot store のルート。テストで上書き可能。
### $SourceVaultMailAgendaExcludeCacheTTL
型: Real, 初期値: 60.
`"ExcludeAgenda"->True` の一覧関数がルーチンアジェンダ項目をライブ再計算せず使い回す秒数。`0` で毎回再計算。
### $SourceVaultDefaultImportedMailPL
型: Real, 初期値: 0.85
import 時のメール本文 PL 既定 (fail-safe)。maildb の privacy フィールドは信用しない。
### $SourceVaultMailPersonalPrivacyFloor
型: Real, 初期値: 0.6
個人宛メール (オーナーが直接の To/Cc・非 bulk・少数宛 ≤4 名) の派生 PrivacyLevel 下限。0.0 で無効化。owner 未設定時は無効。
### $SourceVaultMailSourceProviders
型: Association (AuthMethod文字列 -> Function[{mbox, srcOpts}, records]), 初期値: `<||>`
fetch-source provider レジストリ。登録アカウントの "AuthMethod" に一致する provider があれば SourceVaultMailFetchNew はそれを既定 MessageSource として使う (無ければ実IMAP=Python imaplib)。srcOpts は "Period"/"MaxEmails"/"Mbox"/"SearchFrom" を持つ。SourceVault_mailgraph.wl が "Graph" を登録する。
### $SourceVaultMailDerivedAdjuster
型: None | Function[{snapshot, derived}, derived2], 初期値: None
分類フィードバックの弱結合フック (rule 11)。推論直後・優先度再計算直後、Derived.UserOverride 適用前に derived association へ適用される。SourceVault_mailfeedback.wl がここに自身を登録し、ユーザー修正 (ルール+学習済み事後確率) を将来の分類へ反映する。未登録時は maildb の動作に一切影響しない。
### $SourceVaultMailGroundingGate
型: True | False, 初期値: True
True で SourceVaultMailInferDerived の出力を SourceVaultMailDerivedGroundingCheck にかけ、再試行してもなお未接地なら `<|Status->"Error", Reason->"UngroundedOutput"|>` を返し保存しない。
### $SourceVaultMailGroundingMinRatio
型: Real, 初期値: 0.15
接地判定のアンカー語出現率の下限。件名/差出人の5文字以上の英字アンカーが当たれば比率に関係なく接地とみなす。
### $SourceVaultMailInferMaxAttempts
型: Integer, 初期値: 3
SourceVaultMailInferDerived が未接地な答えに対し同一呼び出し内で試す LLM 呼び出し回数の上限。
### $SourceVaultMailDerivedMaxAttempts
型: Integer, 初期値: 6
未接地で失敗した snapshot をバッチ間で再試行する回数の上限。到達すると Summary 空・DerivedGrounding "Rejected" で Processed に閉じ、却下文面は Derived.DerivedRejected に残る。
### $SourceVaultMailLLMFreshContext
型: True | False, 初期値: True
True でメール派生の LM Studio 要求の先頭に毎回異なる request-id 行を置き cache_prompt:false を付け、サーバ側 prompt cache (LCP 類似度による slot 再利用) を回避する。
### $SourceVaultMailLLMNoThinkPrefill
型: Automatic | True | False, 初期値: Automatic
メール派生の LM Studio 要求を /v1/completions + ChatML 非思考 prefill (`<think>\n\n</think>`) で送るか。Automatic は、実際に答えるモデルが Qwen 系のときだけ使う / True=常に / False=chat 経路。completions が失敗/書式外なら chat へ自動フォールバック。
LM Studio はモデル名が空でも手元に無い名前でもロード中のモデルで答えるので、送る前にサーバのモデル一覧で答えるモデルを確かめる (読み込みの途中のモデルも含む)。一覧が取れない・何もロードされていないなどで確かめられないときは、設定の名前が Qwen 系でも prefill を使わない。Qwen 系以外には /v1/chat/completions で送り、claudecode の呼び出しプロファイル (`$ClaudeModelCallProfiles`) を当てる。claudecode が未読込ならプロファイル無しで送る。
### $SourceVaultMailLLMMaxTokens
型: Integer, 初期値: 512
prefill 経路 (/v1/completions) の max_tokens。
### $SourceVaultMailLLMPromptTokenBudget
型: Integer, 初期値: 4000
メール派生 LLM プロンプト全体 (指示+ヘッダ+本文) の推定トークン上限。超過分は本文末尾を切る。LM Studio (llama.cpp) の評価バッチサイズ (n_batch=2048) を超えるプロンプトは qwen35系ハイブリッドモデルで前の要求の内容を答える (2026-08-19実測: 2118まで正常/2197以上混入)。サーバ側で n_batch を上げたら合わせて上げる。
### $SourceVaultMailLLMPromptTokenHardMax
型: Integer, 初期値: 4500
サーバが報告した prompt_tokens の上限。超えた要求の答えは捨て、本文を比例縮小して1回だけ送り直す。
### $SourceVaultMailLLMReanchor
型: True | False, 初期値: False
True でメール派生プロンプト末尾に「このメールの件名・差出人を再確認し、他のメールを混ぜるな」行を付け、前要求の状態で答える混入を recency で抑える (2026-08-19実測 24/24正答)。
### $SourceVaultMailLLMBodyMaxChars
型: Integer, 初期値: 12000
メール派生 LLM プロンプトに入れる本文の上限文字数 (超過分は省略マーカー)。不可視文字 (\p{Cf}/U+034F 等) 除去・空白圧縮後に適用。保存 body は不変。
### $SourceVaultMailLLMURLTailChars
型: Integer, 初期値: 32
LLM プロンプト内の URL を (scheme を除き) 先頭何文字残して残り (24文字以上のトラッキング尾部) を … に置換するか。0 で無効。
### $SourceVaultMailConfigRoot
型: String, 初期値: PrivateVault/config
IMAP アカウント設定の保存ルート。テストで上書き可能。
### $SourceVaultLegacyMailRoot
型: String, 初期値: PrivateVault と同階層の mails (未設定時のフォールバック)
旧 maildb のメールルート (添付ディレクトリの親)。
### $SourceVaultMailNotebookStyle
型: String, 初期値: "SourceVault default.nb"
本文表示・返信ノートブックの StyleDefinitions。
### $SourceVaultMailViewMaxRows
型: Integer | All, 初期値: 25
SourceVaultMailView 等が一度に描画する最大行数。Windows 版 FrontEnd の描画負荷対策 (Pane スクロール + Dataset ページング前提)。All で無制限。
### $SourceVaultMailViewColumnWidths
型: Association (列 ID -> 幅), 初期値: `<|"Act"->10, "Opens"->3, "Replied"->3, "Resolved"->3, "Date"->13, "Pri"->4, "Sec"->4, "Cat"->5, "Deadline"->12, "Subject"->26, "From"->14, "Summary"->40, "Work"->4|>`
`SourceVaultMailView` / `SourceVaultMailSearchIndexView` の列幅 (**文字幅単位、px ではない**)。未登録の列や `Automatic` は自動幅。
**行アクションは 1 列目 ("Act") にまとめる** (MailView = ✉ 本文 / 📎 添付 / ↩ 返信、SearchIndexView = ✉ 本文 / スレ スレッド窓)。Dataset に `ItemSize` を渡すと**2 列目以降の埋め込みボタンは当たり判定が描画とズレて押せなくなる** (幅を広げても不可、`{2,幅}` / `{Automatic,幅}` どちらでも再現、実機確定)。列幅を捨てると右側の列がはみ出すので、幅は `ItemSize` で確保しつつ、クリックは当たり判定が生きている 1 列目に集約する。
**Dataset の `ItemSize` は `{行, 列}` の順** (Dataset の階層順。`Grid` の `{列, 行}` とは逆)。旧 `showMails` の `ItemSize -> {2, 列幅リスト}` が正しく効いていたのが根拠。逆順の `{列幅リスト, Automatic}` にすると**列幅が `Automatic` 扱いになり、Dataset が列を Pane 幅いっぱいに引き伸ばして右側の列 (件名/差出人/要約) がはみ出して見えなくなる** (実際に発生した事故)。**セルを `Pane` で包む方法は無効** — Pane は中身をクリップするだけで列自体は縮まない (実機確認済み)。列構成を変えたら `iSVUIItemSize[{列 ID...}]` の並びも必ず合わせ、✉/スレ ボタンのクリックを実機確認すること。
例 (要約を狭めて件名を広げる): `$SourceVaultMailViewColumnWidths = Join[$SourceVaultMailViewColumnWidths, <|"Subject"->34, "Summary"->28|>]`
### $SourceVaultMailSignature
型: String, 初期値: ""
SourceVaultMailSend 送信本文の末尾に付加する署名文字列。空なら付加しない。
### $SourceVaultMailSendBccSelf
型: True | False, 初期値: True
True のとき SourceVaultMailSend は Bcc 省略時にオーナー主メールアドレスを Bcc に入れ、自分に控えを送る。