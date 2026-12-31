# SourceVault_thekg API リファレンス
## 概要
SourceVault_thekg.wl は統合ナレッジグラフ（KG）のストア。コンテキストは `SourceVault``。ファイルは ASCII のみ。
他ストアの写しを真実として持たない。3 表（nodes, hyperedges, incidences）をアダプタで他ストアから導出し、固有の追記専用 relation log を持つ。
Tier: "c" = PrivacyLevel < 0.5、"l" = PrivacyLevel < 0.95（c を含む）。tier 外の行の Id・件数・警告はその tier 向けの出力に一切出さない。
Id・Ref・alias にパス・フォルダ名・メール件名・メールボックス名を入れない。
書き込み系（RegisterAdapter, Build, AddEdge, Annotate, Retract, Decide）は所有者のみ。非所有者は <|"Status" -> "Refused", "Reason" -> "OwnerOnly", "Actor" -> ..., "Hint" -> ...|>。所有者でない呼び出しの読み取りは tier "c" のみ。
読み取り関数のオプションに未知のキーを渡すと Failure["TheKGBadArgument"]（Reason: UnknownOption）。
## 規約
### Id
Id は正準 sv:// URI（名前空間 object / relation / group）。object と relation は 1 セグメント、group は 2 セグメント。
object の prefix 形式は次のとおり（括弧内は Kind）。
- kgn-<GraphId>#<NodeId> (KGNode)
- kgb-<key> (KGBackground)
- nb-i.<NotebookId> / nb-p.<16桁パスハッシュ> (Notebook)
- cnb-... (ComputeNotebook)
- pnb-<SourceId>~<Lang> (PaperNotebook)
- deck-... (Deck)
- src-... (Source)
- eagle-... (EagleItem)
- svmail-... (Mail)
- oopsmail-<counter> (OOPSMail)
group の形式は sv://group/<type>/<key>。type は次のとおり。
- graph, subgraph, section(<GraphId>#<PartId>)
- project(slp-... または dir-<hash>)
- thread(wrk-... または oops-<n>)
- series(ser-...)
- business(biz-...)
- topic(oops:<ns>:<id>)
relation は sv://relation/<16桁 Key>（所有者の hyperedge）。
GraphId に "#" を含めてはならない。
### 型・語彙（閉じた集合）
Types（hyperedge 型。Layers 付き）
- 有向 D,O: Prerequisite, Precedes, Derives, Motivates, LeadsTo, Contains, Supports, Explains（役割 from=tail, to=head）
- Cites: D,O。役割 citing=tail, cited=head
- DiscussedIn: O,S。役割 subject=tail, discussion=head
- 対称 D,O,S: Contrasts, RelatedTo, SameConcept（役割は全て "member"）
- 集合型
  - Graph: roots は root（1つ）と member。Layers D
  - Subgraph: member。Layers D
  - Section: part。Layers D
  - Project: member。Layers D
  - Thread: first（1つ）と member。Layers D
  - Series: member。Layers D
  - Business: member。Layers D
  - Topic: member。Layers D
  - Collection: member。Layers O
Kinds: KGNode, KGBackground, Notebook, ComputeNotebook, PaperNotebook, Deck, Source, EagleItem, Mail, OOPSMail
Layers: "D"（導出）, "O"（所有者）, "S"（類似・提案）
Bases: Deterministic, Owner, Lexical, Similarity, LLM
Statuses: Accepted, Proposed, Retracted, Superseded
Dir: "tail" | "head" | "none"
所有者が追加できるのは Layers に "O" を含む型のみ。
### members の指定
members は Id の文字列リスト、または <|"Id", "Role", "Pos"|> のリスト。
- 有向型で Id が 2 つの文字列なら tail, head の順に解釈する。
- 無向型の Role 省略時は型の Default（集合型は member / part）。
- 対称型は全役割が member になり、順序に依らない。
- 有向型は 2 つの異なる端が必要で、tail と head に同じ Id を置けない。
- 重複メンバは除かれる。
- 失敗: Failure["TheKGBadType"] / ["TheKGBadRole"]（Reason: UnknownRole, RoleOnlyOnce, MissingRole）/ ["TheKGBadArgument"]（Reason: Members, MemberId, TwoMembersNeeded, SameTailAndHead）
### Key
Key は 16 桁 hex（SHA256 の先頭）。型と各メンバの "Role\tDir\tPos\tId" をソートした行から作る。メンバ順に依存しない。
### relation log
追記専用 JSONL。
- 所有者の machine 別に、月ごとのファイル rel-<machine>-<yyyymm>.jsonl を持つ。
- PL < 0.5 は log/c、それ以外は log/l に書く。
- Annotate の要約（summary）は PL によりローカル notes/ に置く。
Op は Assert, Annotate, Retract, Decide。
Decision は Accept, Reject, Defer, Hide, Clear。
- Hide は「一緒に見たくない」ペア（RelatedTo 扱い）。
- Clear は決定の取り消し。
- Accept した候補は所有者の hyperedge になる。
Actor が所有者でない行は適用されない。
tier より高い PL のイベントはその tier の fold に現れない。
### 保存先
- $SourceVaultTheKGRoot: relation log（PrivateVault 下の thekg）
- $SourceVaultTheKGLocalRoot: 端末ローカルの cache / proj / lex / notes / state（LocalState 下の thekg）
### 結果の privacy
所有者が直接評価でない場合、結果は SourceVaultPrivateResult で PL を記録して返す。記録できなければ Failure["TheKGExitFailed"]。
## 変数
### $SourceVaultTheKGRoot
型: String | Automatic, 初期値: Automatic
KG の relation log のフォルダ。Automatic で PrivateVault ルート下の thekg。テストでは一時フォルダを設定する。
### $SourceVaultTheKGLocalRoot
型: String | Automatic, 初期値: Automatic
KG のキャッシュ・projection の端末ローカルフォルダ。Automatic で LocalState ルート下の thekg。同期フォルダは使わない。テストでは一時フォルダを設定する。
## Id・キー
### SourceVaultTheKGId[ref] → String | Missing["NotIngested"] | Missing["Unrecognized"]
既存の参照を KG の Id（正準 sv:// URI）にする。ファイルは読まない。
ref の形式は次のとおり。
- 正準 URI
- メール record id（svmail-..., sv://record/svmail-..., sv://mail/svmail-...）
- OOPS カウンタ（整数）
- "<GraphId>#<NodeId>"
- src-..., wrk-...
- シード <|"Scheme", "Value"|>
形式は既知だが KG に実体がなければ Missing["NotIngested"]。形式が未知なら Missing["Unrecognized"]。
### SourceVaultTheKGEdgeKey[type, members] → String | Failure
hyperedge の 16 桁キー。members は Id のリストまたは <|"Id", "Role", "Pos"|> のリスト。順序に依らない。役割は型の表に合わせて揃える。
失敗: Failure["TheKGBadType" | "TheKGBadRole" | "TheKGBadArgument"]
## アダプタ・構築
### SourceVaultTheKGRegisterAdapter[name, spec] → <|"Status" -> "OK" | "Refused", ...|> | Failure
アダプタを登録する。所有者が直接評価した場合のみ可。組込みアダプタ名は使えない。行の PL は、アダプタが読んだものの PL 以上になる。
クイック読み取り（"Slow" -> False）でも全ノードは得られる。遅い読み取りでしか作れない hyperedge 型だけは省かれうる（"Reason" -> "SlowSkipped"）。その型は直近の遅い読み取りの結果が保持される。
spec のキー:
- "Stamp" -> f[]（必須）
- "Read" -> f[ctx]（必須）
- "Normalize" -> f[ref]
- "Resolve" -> f[id, ref]
- "Locate" -> f[ref]
- "Done" -> f[]
- "Kinds"
- "Home"（短い小文字名）
- "Prefixes"
- "GroupTypes"
- "Cost"
- "Phase"
### SourceVaultTheKGAdapters[] → List
アダプタ一覧と直近の読み取り状態。ストアは読まない。
### SourceVaultTheKGBuild[opts]
アダプタ経由でストアを読み、relation log を fold して tier "c" と "l" の projection を書く（同期実行）。
→ <|"Status" -> ..., ...|>
Options: "Adapters" -> All（名前のリスト。None はキャッシュと relation log の再結合のみ）, "Slow" -> False, "Force" -> False, "AdapterOptions" -> <||>, "GiveUp" -> False（True は所有者が直接評価のときのみ。登録が外れて信頼できないアダプタの行と、それが与えた PL を捨てる。組込みアダプタは対象外で SourceVault.wl が再登録する。結果の "GivenUp" に名前が入る）
Status:
- "OK"
- "Partial"（読めなかったアダプタあり、または "Incomplete" -> True。途中で終わった構築の後は再読み取りが必要）
- "Busy"（この端末で別の構築が実行中。何も変更しない）
- "WriteFailed"（書けないファイルあり。再構築する）
- "MemoryOnly"（このプロセスはローカルフォルダに書けない）
### SourceVaultTheKGStatus[] → Association
状態を返す。キーは次のとおり。
- "Built", "Incomplete", "Generation", "Tiers", "Unread", "Stale", "LogNewer", "Lexical", "LocalRoot"
- "Incomplete" -> True は構築の書き込み中、または再読み取りまで信頼できないアダプタがある状態。"Adapters" -> All で再構築する。読めないアダプタは "Unread" に入り、登録が外れたものは "GiveUp" で捨てる。
- "Generation" は構築回数。
- "LogNewer" -> True は SourceVaultTheKGBuild["Adapters" -> None] でより新しい関係が見えることを示す。
### SourceVaultTheKGSelfCheck[] → Association
所有者用の自己点検。次を返す。
- tier ごとの件数
- tier "c" で PL 0.5 以上の行数（0 でなければならない）
- 失われた hyperedge
- 未読アダプタ
- 秒数
構築はせず、内容も出さない。
## 読み取り
読み取り関数共通のオプション: "Tier" -> "c"（または "l"）, "MaxPL" -> Automatic。"l" は所有者が直接評価、または OwnerCode で AccessLevel >= 0.95 のときのみ有効。それ以外は "c" になる。
### SourceVaultTheKGProjection[tier] → Association | Missing["NotBuilt" | "NotVisible"]
tier "c" または "l" の projection（ids, columns, 接続行列）。非所有者は "c"。
### SourceVaultTheKGNode[id, opts] → Association | Missing["NotFound"]
ノード行。
Options: "Tier" -> "c", "MaxPL" -> Automatic
### SourceVaultTheKGNodes[opts] → List
ノード行を新しい順に返す。
Options: "Kind" (種別絞り込み), "Tag" -> All, "Limit" -> Infinity, "Tier" -> "c", "MaxPL" -> Automatic
### SourceVaultTheKGEdge[id, opts] → Association | Missing["NotFound"]
hyperedge 行とメンバ（各 "Label", "Kind" 付き）。"Size" は全メンバ数。
Options: "MemberLimit" -> 50, "MemberOffset" -> 0, "Tier" -> "c", "MaxPL" -> Automatic
### SourceVaultTheKGEdges[opts] → List
撤回されたものを除く hyperedge 行。
Options: "Type", "Tag", "Layer" -> All, "Limit" -> Infinity, "Tier" -> "c", "MaxPL" -> Automatic
### SourceVaultTheKGIncident[id, opts] → List
id をメンバに持つ hyperedge。各行に "Role" と "Dir"（"tail" | "head" | "none"）が付く。引用する側もされる側も同じ hyperedge から読む。
Options: SourceVaultTheKGEdges と同じ
### SourceVaultTheKGMapRows[opts] → List
地図用に集合ごと 1 行 <|"Class", "Type", "Id", "Label", "Count", "Recent"（直近 30 日のメンバ数）, "T1", "PrivacyLevel"|>。
Options: "Tier", "MaxPL", "Type", "Limit"
### SourceVaultTheKGResolve[id, opts] → <|"Id", "Title", "PrivacyLevel", "Open" -> <|"Action", "Args"|>|>
Id の先にあるものをどう開くか。何も開かない。
Options: "Tier", "MaxPL"
### SourceVaultTheKGLogEvents[opts] → List
relation log のイベントを時刻順・重複なしで返す。
Options: "Tier", "MaxPL", "Limit"（新しい方から）
### SourceVaultTheKGDecisions[opts] → Association
候補に対する所有者の決定 <|key -> <|"Decision", "At", "AtUnix", "Type", "Members", "Reason", "PrivacyLevel"|>|>。Clear された決定は含まれない。
Options: "Tier", "MaxPL"
## 書き込み（所有者のみ）
### SourceVaultTheKGAddEdge[type, members, opts]
所有者の hyperedge を relation log に追加する。type は Layers に "O" を含む型のみ。有向型の members は tail, head の順。
→ <|"Status" -> "Added" | "Exists" | "Refused", "Id", "Key", "NeedsRebuild"|> | Failure
Options: "Label" (表示名), "Tags" (リスト), "T0", "T1" (ISO 8601 日付), "EvidencePL" -> 0
ログ書き込み失敗は Failure["TheKGLogWriteFailed"]。
例: SourceVaultTheKGAddEdge["Supports", {idA, idB}, "Label" -> "根拠"]
### SourceVaultTheKGAnnotate[edgeId, set] → Association | Failure
hyperedge にラベル・タグ・要約を付ける。
set のキー: "Label", "Tags"（全置換）, "TagsAdd", "TagsRemove", "Summary", "SummaryPL", "SummaryBasis"
PL 0.5 以上の要約はこの端末に留まる。
### SourceVaultTheKGRetract[edgeId, "Reason" -> None] → Association | Failure
所有者が追加した hyperedge を撤回する。ストアから導出された hyperedge は撤回できず Failure["TheKGNotRetractable"]。
Options: "Reason" -> None
### SourceVaultTheKGDecide[candidate, decision, "Reason" -> None] → Association | Failure
候補に対する所有者の決定を記録する。
candidate: <|"Type", "Members", "Basis", "Score", "Suggester"|>
decision: "Accept"（所有者の hyperedge になる）, "Reject", "Defer", "Hide", "Clear"（取り消し）
Options: "Reason" -> None
## 補足（内部の挙動）
- 書き込みは一時ファイルを経由してリネームする。同内容なら "Same" で書かない。
- 推測や要約が古くなった hyperedge には "stale-summary" タグが付く。
- 失敗の Failure タグ一覧: TheKGBadType, TheKGBadRole, TheKGBadArgument, TheKGExitFailed, TheKGLogWriteFailed, TheKGNotRetractable