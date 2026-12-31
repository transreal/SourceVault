# 03 the KG 仕様 v0.1 (統合知識グラフ)

## 0. この文書について

- 版 v0.1、2026-12-26。設計 3 本 (保管・エンジン・View) と審査 3 本 (方針・実装可能性・整合) をまとめた実装用の仕様で、実装の担当はこの 1 本で作る。前提は設計の骨格 (2026-12-26 の決定) で、変えていない (違う扱いにした点は 24 節、審査への対応は 26 節)。背景は同じフォルダの 01 (先行研究)・02 (現状調査)・`調査メモ/`。
- 印: **[確]** = この統合で直下の .wl を Grep / Read で確かめた。**[審]** = 審査が行を開いて確かめた。**[未]** = 未確認 (実装のときに確かめる)。**[推]** = 推定 (カーネルを起動していないので、秒数・メモリ・大きさは全部これ)。
- 略記: `SourceVault_xxx.wl` → `xxx.wl`、`SourceVault.wl` → `SV.wl`、`SlideWorkflow.wl` → `SW.wl`、`NBAccess.wl` → `NBA.wl`、`claudecode.wl` → `cc.wl`。どれも MyPackages 直下の正本 (`GithubRepositories/`・`bak/`・`*_info/history/` は古い写しで、読まない・直さない)。
- **12-27 の改訂**: P1 の実装と、そのコードレビュー (5 つの観点 + 1 件ずつの検証)・直し・再検証を反映した。変えた所には (12-27) と書いた。経緯と一覧は 26 節の末尾、所有者の判断が要る点は 25 節の 17 以降。指摘の全文と対応の決定は `test codes/_thekg_drafts/review_20261227/` にある (直っていない点の書き方を含むので、この設計フォルダには置かない)。
- **12-28・12-29 の改訂**: P1 の直しと再検証のくり返し (2〜10 回目)、補助 View (P2 前半) の実装・レビュー・直し、`SV.wl` への結線、この改訂の文と実装の読み合わせを反映した。変えた所には (12-28)・(12-29) と書いた (8.1 の `Warnings` の語、10.1・10.2 の短い補足、10.3 の手順と戻り値の一覧、19・25 節の表の一部には付けていない)。経緯は 26 節の末尾。所有者の判断が要る点は、25 節の 18・19・20・23・25 (文を変えた) と 26 以降 (足した)。
- **12-30 の改訂**: 検索やボタンの後に入力を作業ノートへ戻す作りを、所有者の実機で 10 通りの戻し方を測って決めた (16.1 の例外・16.2・22・26 節)。変えた所には (12-30) と書いた。
- **12-30 の改訂 (続き)**: 補助 View のチャット欄の 1 回目 (ローカルの LLM だけ・手元の段 `l` だけ) の実装を反映した。18 節は全体を書き直した。ほかに変えたのは 1・3・4・10.2・16・17.1・19〜26 節。所有者の判断が要る点は 25 節の 32 を足した。
- **12-30 の改訂 (3)**: 所有者が実機でチャット欄を 1 回動かした後の直し 3 つを反映した。答えの区画の資料の行に日を出す (18.5・18.6)。束のための語を、漢字・カタカナ・英数字の続きを 1 語のまま取り出す (18.2)。集合 (スレッドなど) の日付を、このカーネルの時間帯の日にする (18.6)。ほかに変えたのは 4・11.2・12.4・16.2・18 節の題・18.7・18.8・21〜23・25 節の 32・26 節。
- **12-30 の改訂 (4)**: チャット欄の 2 回目 (出せる段 `c` で、クラウドの LLM に聞く) の実装を反映した。18.7 は全体を書き直し、18 節の題・18.1〜18.6・18.8 に足した。ほかに変えたのは 1・4・16.3・16.4・20・22・23・25 節の 12 と 32・26 節。所有者の判断が要る点は 25 節の 33〜35 を足した。
- **12-30 の改訂 (5)**: クラウドへ送る前の PL の読み直しを、集合 (スライドのプロジェクト・スレッド・系列など) の要素まで広げた (所有者の決定、25-33)。あわせて、スライドのノートの読み方を、構築のときの adapter と同じにした (前の版は、状態のセルの無いスライドのノートが束に入ると、断り続けた)。変えたのは 4・18.7 の 7 と限界・18.8・21・22・25 節の 21・33・34・36〜39・26 節。
- **12-31 の改訂**: 所有者が実機で、出せる段 `c` からクラウド (Anthropic) の答えを受け取った (18.8)。そのとき分かった 2 点を直した。(1) 知識グラフの点について聞くと、資料が「題だけ」で渡っていた → 点の行の文を、要約だけから、要約・要点・リード文・箇条書き・補足をつないだものにした (8.2)。(2) カードの行の [開く] が次のカードを出すだけで、その項目そのものを開けなかった → カードを出す行のボタンの字を [カード] にし、知識グラフの点には中身の窓を出す [開く] を、点と知識グラフのカードには [元を開く] を足した (16.5・16.6・17.1)。ほかに変えたのは 4・16.4・18 節の見出し・18.2・18.5・18.6・18.7 の限界・18.8・22・23 節の表の P3・25 節の 32・33 と 40〜42・26 節。変えた所には (12-31) か 12-31 と書いた。
- **名前の略記**: この文書では `SourceVaultTheKG` を `TheKG` と書く (`TheKGBuild` は `SourceVaultTheKGBuild`、`$TheKGRoot` は `$SourceVaultTheKGRoot`。コード片の中も同じ)。実装では略さない。

## 1. 目的と範囲

目的: 個別に管理されているスライドの知識グラフ・メール・OOPS アーカイブ・作業ノート・計算ノート・論文と翻訳ノートを、元のストアを書き換えずに 1 つの知識グラフ (the KG) として引けるようにし、グラフをまたぐ関係を足し続けられるようにする。

| # | 所有者の依頼 | この版で満たす範囲 | 段階 |
|---|---|---|---|
| 1 | グラフをまたぐ辺 (引用と被引用の双方向) を足し続ける | `TheKGAddEdge`・`TheKGCandidateDecide` と関係ログ、`Bt` / `Bh` の逆引き、[リンクを足す] | P1・P2 |
| 2 | 辺がノード集合にも付く。集合にタグと要約 | 超辺・入れ子・`TheKGAnnotate`、集合の一覧とカード | P1・P2 |
| 3 | 補助 View (1 つか複数)・検索欄・チャット欄・一望の UI | 補助 View と区分を固定した複製、検索の結果の区画、出どころの地図。チャット欄は P3 (12-30 に実装。手元の段はローカルの LLM、出せる段はクラウドの API。18) | P2・P3 |
| 4 | 索引・グラフ・キャッシュは段ごと。高速化は後 | 関係ログ・cache・projection・語彙索引を段 `c` / `l` で分け、非干渉を試験する | P1 |
| 5 | ノート・スライド・メールのパラグラフ・OOPS の融合 | adapter 7 つと 1 つの Id 空間。メールはメール単位と回・系列・業務。段落は P3 (6.4) | P1・P3 |
| 6 | 現在地 | `TheKGWhere`、[現在地] の帯、地図の印 | P1・P2 |
| 7 | 開いている集合と時刻を集合とみなす。複数を加味 | P2 は種として (窓ごとのグループ、OR と AND)。Session の超辺は P3 (所有者が採った候補だけ) | P2・P3 |
| 8 | 論文 → スライド、メール → OOPS の topic とスライド | 区分 (Class) と prior。メールの窓は題名の接頭辞と、既存 View への印 (25-7) で分かる | P1・P2 |
| 9 | スライド作成時の再利用。「メールで議論した」「別領域で参照した」を足せる | 型 `DiscussedIn`・`SameConcept`・`Cites` を式テンプレートで足す。生成器 SameLabel・TopicMention | P1・P2 |

取り込まないもの: PL ≥ 0.95 と PL 不明のもの (成績・学生・暗号化セル。読まない・書かない・件数も残さない)、セル単位のノード。後の段階に回すものは 23 節。

## 2. 現状と先行研究から選んだ方式

採る方式と根拠は 01・02 にまとめた。要点: 元のストアは正本のまま「関係ログ + 作り直せる projection」を足す。データはノード・超辺・incidence の 3 表。辺は D / O / S の 3 層で、S 層は保存せず伝播に入れない。`SameConcept` は超辺で表し、ノードを統合しない。検索は 2 部グラフ上の Personalized PageRank と lift (SparseArray だけ) に、文字 n-gram の BM25 を RRF で融合する。PL は先に絞り、段ごとに別ファイル。

## 3. 用語

| 語 | 意味 (この文書での決まり) |
|---|---|
| 保管 / エンジン / View / core | 保管 = `thekg.wl` + `thekgadapters.wl`、エンジン = `thekgengine.wl`、View = `thekgview.wl`、チャット = `thekgchat.wl` (12-30)。core = 保管 + エンジン |
| 超辺 | 関係そのもの。データと API の語。画面のラベルは「集合」。2 項の辺も要素 2 個の超辺 |
| 入れ物 / 領域 | 降下の起点になれる型の超辺 (Graph・Project・Thread・Topic) / 現在地の推定に出た超辺 |
| 段 / 段階 | PL の段 (値は `"c"` / `"l"`、オプション名は `"Tier"`) / P1〜P4 |
| 候補 | 保存していない計算結果 (`Suggested`、S 層)。画面のラベルは「候補 (未確認)」。「提案」は使わない |
| 確定の辺 | D 層と O 層の超辺。区画「確定の辺でつながるもの」(`Linked`)。焦点と超辺を共有する行は「直接」(`Direct`) |
| Kind / Type / Class | ノードの種類 / 超辺の型 / 表示の区分 (6 つ) |
| 焦点 / 種 / 手前 | 観測の結果 (Focus) / エンジンの入力 / 入力先のノート |
| 採否 | Accept・Reject・Defer・Hide・Clear。画面の語は 採用・違う・あとで・隠す・取り消す |

## 4. 全体の構成

```
元のストア (正本・書き換えない) ─adapter (Read 1 回・行に PL)→ cache/<adapter>-c|l.wxf ┐
関係ログ (追記だけ。the KG だけの正本) ─fold→ ┴→ proj/c.wxf・proj/l.wxf (作り直せる)
projection → エンジン (種 → BM25 ∪ PPR → 関連・集合・現在地・候補) → View (補助 View・集合・地図・現在地) ─採否→ 関係ログ
```

- ファイルは 5 本 (3 節の表のとおり。骨格 1 節の上限は 4 本で、12-30 にチャット欄の `thekgchat.wl` を足した。理由は 24)。P3 の追従と記録は `thekgview.wl`。1 本 150 KB 以下 (12-31 の大きさ: `thekgengine.wl` 132,637・`thekgview.wl` 146,828・`thekgchat.wl` 49,599・`thekgadapters.wl` 86,134 バイト)。
- 外部の DB・サーバー・パクレットは足さない。LLM を呼ぶのは `thekgchat.wl` だけで、core と `thekgview.wl` からは呼ばない (18)。

## 5. データモデル

### 5.1 ノード (1 行 = 元のストアの 1 つの対象への参照)

```wl
<|"Id" -> "sv://object/…", "Kind" -> "Notebook", "Home" -> "onwork", "Label" -> "題", "Text" -> "索引用の短い文 (400 字まで。無ければ \"\")",
  "Surface" -> {"別表記", …} (30 個まで), "Date" -> "ISO 8601 か \"\"", "PrivacyLevel" -> 0.3 (数でなければ 1.0),
  "Tags" -> {…}, "Adapter" -> "onwork", "Ref" -> <|元の ID だけ。パス・mbox 名は入れない|>, "Aliases" -> {"nbpath:…", …}|>
```

Kind: `KGNode`・`KGBackground`・`Notebook`・`ComputeNotebook`・`PaperNotebook`・`Deck`・`Source`・`EagleItem`・`Mail`・`OOPSMail` (予約: `MailParagraph`、P3)。

### 5.2 超辺 (adapter の行も、関係ログを fold した行も同じ形)

```wl
<|"Id", "Type", "Directed" -> True|False, "Label" (80 字まで), "Summary", "Tags" (20 個・各 40 字まで), "T0", "T1", "Weight" -> 1.0,
  "Layer" -> "D"|"O"|"S", "Basis" -> "Deterministic"|"Owner"|"Lexical"|"Similarity"|"LLM",
  "Status" -> "Accepted"|"Proposed"|"Retracted"|"Superseded", "Provenance" -> <|"Adapter" | "Actor", "Source", "EvidencePL", …|>,
  "PrivacyLevel" (組み立てのときの計算値), "SummaryPL", "Key" -> "16 桁",
  "Members" -> {<|"Id", "Role", "Dir" -> "tail"|"head"|"none", "Pos" -> 0, "Up" -> 1.0, "Down" -> 1.0|>, …}|>
```

- `Up` / `Down` は元のストアに重みがあるときだけ 1 以外にする。型と役割による重みはエンジンの表 (11.5) が持つ。
- 要素は超辺でもよい (入れ子)。要素は作成時に確定し、既にある Id しか指せない (非循環)。O 層の構造は不変で、要素を変えるには新しい超辺を足して古いものを撤回する。D 層の集合は元のストアで要素が増えるので、Id は固定で `Key` だけが変わる。
- 引用と被引用は 1 本の有向超辺と逆引き (`Bt` / `Bh`)。逆向きを保存しない。

### 5.3 型と役割の表 (閉じた語彙。表に無い役割は `Failure["TheKGBadRole"]`)

| Type | Directed | 役割 (Dir) | 層 | 段階 | 注 |
|---|---|---|---|---|---|
| Prerequisite・Precedes・Derives・Motivates・LeadsTo・Contains・Supports・Explains | True | `from` (tail) / `to` (head) | D・O | P1 | KG の辺の種類 (`$SourceVaultKGEdgeKinds`、knowledgegraph.wl:127-138 [確])。Contains の親は `from` (:133 [確]) |
| Contrasts・RelatedTo | False | `member` | D・O (S は候補) | P1 | 対称。役割を `member` にそろえてから Key を作る |
| Cites | True | `citing` (tail) / `cited` (head) | D・O | P1 | |
| Graph | False | `root` (0〜1 個。KG の `"Root"`、knowledgegraph.wl:432 [確]) / `member` | D | P1 | KG 1 つ |
| Subgraph / Section / Project | False | `member` / `part` / `member` | D | P1 | Project = 同じプロジェクトの版 |
| Thread | False | `first` (最古の 1 通) / `member` | D | P1 | メールの回、OOPS のスレッド |
| Series / Business | False | `member` (Thread の入れ子) | D | P1 | 系列 / 所有者が認めた業務 |
| Topic | False | `member` | D | P1 | OOPS の topic とそれが付いたメール |
| SameConcept | False | `member` | D・O (S は候補) | P1 | 対称。採用しても超辺 1 本。推移で広げない |
| DiscussedIn | True | `subject` (tail。概念・ノート・Topic) / `discussion` (head。メール・スレッド) | O (S は候補) | P1 | |
| Collection | False | `member` | O | P1 | 所有者が手で集めた集合 |
| Session | False | `front` (0〜1 個) / `member` | O | P3 | 所有者が採った候補だけ (15.2) |
| Theme | False | `member` | — | P4 | 作る手段はこの版に無い |
| Hidden | — | `member` | — | P2 | 採否の記録専用 (「隠す」)。超辺を作らない |

要素を Id の列で渡したときの役割: 対称・無向の型は全部 `member`。有向で要素 2 個の型は 1 つ目が tail、2 つ目が head の役割。ほかは役割つきの連想で渡す。

### 5.4 Key (重複の検出)

```wl
iTKGEdgeKey[type_, members_] := StringTake[Hash[StringToByteArray[type <> "\n" <> StringRiffle[Sort[
   StringRiffle[{Lookup[#, "Role", "member"], Lookup[#, "Dir", "none"], ToString[Lookup[#, "Pos", 0]], #["Id"]}, "\t"] & /@ members], "\n"],
  "UTF-8"], "SHA256", "HexString"], 16]
```

`iSWLinkKey` (SW.wl:13278 [審]) と同じく、式でなくバイト列を測る。15.0 で `Hash[ByteArray, "SHA256", "HexString"]` が生のバイト列を測ることは、試験の固定値で確かめる [未]。

## 6. Id の体系

### 6.1 書式

Id は正規の `sv://` URI そのもので、ノードと超辺で空間を共有する。名前空間は足さない (`SourceVaultParseURI` は予約 12 個以外を落とす。`object`・`relation` は 1 segment、`group` は 2 segment、segment は `URLEncode` される。mcp.wl:396-411、:462-483 [審])。`SourceVaultBuildURI` (mcp.wl:471 [審]) で作り、未読込なら同じ式を持つ。表は復号した形。

| 対象 | Kind / Type | Id | Home |
|---|---|---|---|
| KG のノード / 共有 background | `KGNode` / `KGBackground` | `sv://object/kgn-<GraphId>#<NodeId>` / `sv://object/kgb-<bg-slug>` | knowledgegraph |
| KG のグラフ / Subgraph / 節 | 超辺 `Graph` / `Subgraph` / `Section` | `sv://group/graph/<GraphId>` / `sv://group/subgraph/<GraphId>` / `sv://group/section/<GraphId>#<PartId>` | knowledgegraph |
| ノートブック | `Notebook` | `sv://object/nb-i.<NotebookId>` か `sv://object/nb-p.<16hex>` | slideproject / onwork |
| スライドのプロジェクト | 超辺 `Project` | `sv://group/project/<slp-8hex>` か `…/dir-<16hex>` | slideproject |
| 計算ノート / 翻訳ノート / 発表の登録 | `ComputeNotebook` / `PaperNotebook` / `Deck` | `sv://object/cnb-<8hex>` / `sv://object/pnb-<SourceId>~<言語>` / `sv://object/deck-<Id>` | computenb / papernb / slidedeck |
| 論文・資料 / Eagle | `Source` / `EagleItem` | `sv://object/<SourceId>` (`src-…`) / `sv://object/eagle-<id>` | sources / eagle |
| 一般メール | `Mail` | `sv://object/svmail-<24hex>` | mail |
| メールの回 / 系列 / 業務 | 超辺 `Thread` / `Series` / `Business` | `sv://group/thread/<WorkId>` / `sv://group/series/<ser-…>` / `sv://group/business/<biz-…>` | mail |
| OOPS のメール | `OOPSMail` | `sv://object/oopsmail-<counter>` | oops |
| OOPS の topic / スレッド | 超辺 `Topic` / `Thread` | `sv://group/topic/oops:<ns>:<id>` / `sv://group/thread/oops-<先頭の counter>` | oops |
| 対の辺・所有者の超辺・採った候補・Session | 任意 | `sv://relation/<Key16>` | thekg か元 |

- prefix は `-` を含まない (復号した segment を最初の `-` で切る)。`kgn-` は続きを最初の `#` で切る。GraphId に `#` があるグラフは取り込まず警告する。
- グラフの身元は JSON の中の GraphId (ファイル名の slug は `Ref` に持つだけ)。`dir:<フォルダ>` のプロジェクト (slideproject.wl:441 [審]) はフォルダ名を含むのでハッシュにする。
- 集合の Id は「要素を 1 つ含む鍵」(`wrk-…`、`oops-<先頭の counter>`)。`svmailsession:<first>-<last>` (oopsseed.wl:1046 [審]) の last は捨てる。
- パス・件名・フォルダ名・mbox 名を Id・`Ref`・別名に入れない。
- 翻訳ノートの登録に言語が無い (古い登録) ときは `<言語>` を `und` とする。SourceId がパスらしい文字列の登録はノードにしない (`iTKGMakeId` が断り、adapter は警告 `PaperSourceIsPath` に数える)。

### 6.2 既存の参照 → Id (`TheKGId[ref]` が上から試す。正規化はこの 1 か所)

| 既存の参照 | Id |
|---|---|
| 正規の `sv://object / group / relation/…` | そのまま (`SourceVaultCanonicalURI`、mcp.wl:518 [審]) |
| `sv://record/svmail-…`・`sv://mail/svmail-…`・`svmail-…` | `sv://object/svmail-…` |
| `sv://mail/<数字>`・整数 | `sv://object/oopsmail-<数字>` |
| `svmailsession:<a>-<b>` / `svtopic:oops:<ns>:<id>` | `sv://group/thread/oops-<a>` / `sv://group/topic/oops:<ns>:<id>` |
| `<GraphId>#<NodeId>`・Origin の `<\|"Graph","Id"\|>` / `sv://kg/<GraphId>` | `sv://object/kgn-…` / `sv://group/graph/<GraphId>` |
| `bg-<slug>` / `sv://computenb/<Id>`・`cnb-…` / `sv://slidetalk/<id>` / `eagle:<id>` / `src-…` / `wrk-…`・`ser-…`・`biz-…` | `kgb-` / `cnb-` / `deck-` / `eagle-` / そのまま / group |
| `nb-src-…`・`sln-…`・`<\|"NotebookUUID"\|>`・`<\|"FileDigest"\|>` | projection の別名表。無ければ `Missing["NotIngested"]` |

種の `<|"Scheme", "Value"|>` (15.1) も直接受ける: `Path` (絶対パス) → パスの鍵のハッシュ (6.3) → 別名 `nbpath:`。`GraphId` → `sv://group/graph/…`、`KGNode` (`{graphId, nodeId}`) → `kgn-`。`MailRecordId` → `svmail-`、`OOPSCounter` → `oopsmail-`、`OOPSSession` → `thread/oops-<先頭>`。`MailThread` は `wrk-…`、`Topic` は `oops:<ns>:<id>` だけを受け、件名・ラベルだけの値は `Missing["Unrecognized"]` (推定しない)。

戻り値は Id・`Missing["NotIngested"]`・`Missing["Unrecognized"]`。当たらなければ adapter の `Normalize` を順に試す。`Normalize` が返した Id は、呼び手の段の projection にあるときだけ返す (無ければ元の `Missing` のまま。段に無い Id の有無を教えない)。メモリの別名表だけで引く (ファイルを読まない・解錠を尋ねない)。

### 6.3 ノートブックの身元

- **パスの鍵** = `<根の名前>/<相対パス>` (`/` 区切り、相対部は小文字)。根は `$onWork`・`$offWork`・`$packageDirectory` (slideproject の索引の鍵と同じ形、slideproject.wl:102-123 [審])。ハッシュ = 鍵の UTF-8 バイト列の SHA256 の先頭 16 桁。鍵そのものはどこにも書かない。
- `slideproject` と `onwork` が同じファイルの行を出したら、パスの鍵のハッシュで 1 ノードにまとめる。`Home` と `Adapter` は slideproject を優先。見出しの `NotebookId` があり 1 ファイルだけなら `nb-i.`、無い・重複なら `nb-p.` (重複は警告 `DuplicateNotebookId`)。
- 別名: `nbpath:`・`nbid:`・`nbref:`・`nbdigest:`・(P3) `nbuuid:`。NotebookRef を作る関数は private (SV.wl:8775-8781 [審]) なので the KG からは作らない。`SourceVaultNotebookUUID` は FE でノートを開く (SV.wl:14110-14122 [審]) ので P1・P2 では呼ばない。
- 移動で `nb-p.` は変わり、`nb-i.` は変わらない。変わったら付け直し (9.5)。`nb-p.` は鍵なしのハッシュなので、Id をクラウドへ送る文字列に出さない (18 節)。
- 「同じ対象」は `nbpath:` の別名で決める (10.1 の PL の最大もこの単位)。外からの adapter が出す `Notebook` の行にも `nbpath:` を付ける。付けない行は 1 つにまとまらず、`TheKGSelfCheck` が `"TierCAtOrAbove05"` で検出する。

### 6.4 段落 (P3 のための予約)

メールの段落の参照 `<メール>#p<n>` (mailstructure.wl:552 [審]) は分割規則でずれるので、この版では端点にしない。P3 で入れるときは Kind `MailParagraph` (Id `sv://object/mpar-<RecordId>.<本文ハッシュ 12 桁>`) とし、付け直せる anchor `<|"Quote", "Prefix", "Suffix", "Pos", "Hash"|>` を要素に持たせる。

## 7. 辺の 3 つの層と Basis

| 層 | 意味 | 持ち方 | 伝播の重み |
|---|---|---|---|
| D | 元のストアに書いてある ID の対応から機械的に決まる | 関係ログに書かない。adapter が毎回導く | 型の重み × 1.0 |
| O | 所有者が付けた・採った | 関係ログ (`Assert`、`Decide` の Accept) | 型の重み × 1.0 |
| S | 機械の候補 (語の一致・類似) | 保存しない。その場で計算し「候補 (未確認)」と出す。adapter が写す S 層の行 (下) は projection に載るが歩かない | **0 (行列に入れない)** |

1. 決定的なリンクがあるものを類似で結ばない。候補は 14.2 の関所を通ったものだけ。
2. 連鎖させない。S 層の超辺は、伝播の行列・種・生成器の入力・ほかの候補の根拠のどれにも入れない。連結成分でまとめない。S 層の重みを上げるオプションは作らない。
3. 機械は確定しない。関係ログに書けるのは所有者の主体だけ (9.3)。所有者以外は断る (S 層として保存もしない)。
4. 所有者が候補を採ると O 層の超辺になり、却下・保留・隠すは負の証拠として関係ログに残る。確信度を動かすのは所有者の採否だけ。
5. 同じ Key が D 層と O 層にあれば D 層の行を採り (注釈は同じ Id に付く)、O 層と S 層にあれば O 層を採る。

既存の仕組みがどの層になるかは 8.2 の表。元のストアにあっても **S 層**にするものが 2 つある: KG の `BackgroundRef -> "bg:<slug>"` (bigram の類似 0.6 以上の自動連結、knowledgegraph.wl:2477-2489 [審]) は `SameConcept`、系列にリンクで自動に入った件名の型 (`JoinedBy` が連想、series.wl:2069-2071 [確]) は 2 つの `Series` を要素にする `RelatedTo`。どちらも Basis `Similarity`・Weight 0.3 以下・`Proposed` で、Provenance に元の Basis と点を書く。crosslink・BM25・ラベルの一致は保存しない候補 (Basis `Lexical`)。

## 8. adapter

### 8.1 登録

```wl
TheKGRegisterAdapter["kg", <|"Kinds" -> {…}, "Home" -> "knowledgegraph", "Prefixes" -> {"kgn", "kgb"}, "GroupTypes" -> {"graph", …},
  "Cost" -> "Fast"|"Slow"|"NeedsLoaded", "Phase" -> 1,
  "Stamp" -> f,      (* f[] → 比べられる式 か Missing["Unavailable", reason]。core はそのハッシュだけを残す *)
  "Read" -> f,       (* f[ctx] → <|"Status", "Reason", "Nodes" -> {行…}, "Edges" -> {行…}, "Warnings" -> {…}|>。1 回の構築で 1 回だけ呼ぶ *)
  "Normalize" -> f,  (* f[ref] → Id か Missing[] *)
  "Resolve" -> f,    (* f[id, ref] → <|"Title", "PrivacyLevel", "Open" -> <|"Action", "Args"|>|> *)
  "Locate" -> f,     (* 省略できる。f[ref] → <|"Path" -> 絶対パス|> か Missing[]。所有者の直接の評価の [開く] だけが使う (16.6) *)
  "Done" -> f        (* 省略できる。f[]。構築の終わり (中断のときも) に呼ばれ、Stamp が持ち越した行を落とす。Busy のときは呼ばれない *)|>]
ctx = <|"TierCeiling" -> 0.95, "Slow" -> False, "Options" -> <|…|>|>   (* Options は Build の "AdapterOptions" のその adapter の分。試験の差し込み口 *)
```

- 行の `"PrivacyLevel"` は「その行を作るために adapter が読んだデータの PL」(超辺は、根拠と自分の出したノードの最大)。数でなければ 1.0。adapter は `TierCeiling` 以上の行を返さず、core も同じ条件でもう一度落とす。
- ほかの adapter のノードを要素に持つ超辺 (例: ノート → Source の `Cites`) は相手の PL を知らなくてよい。全要素がその段にあるか・PL の最大は、組み立てのときに core が計算する (10.3)。
- `Resolve` の `"Open"` は動作の記述だけ (`"Action"` の値は 16.6)。パスと mbox はその時点で解き、保存しない。
- **登録できる主体** (12-27): 公開の `TheKGRegisterAdapter` は所有者の直接の評価 (`iTKGDirectQ`) だけ。ほかは `OwnerCode` も含めて `Refused` / `OwnerOnly` (spec は後で所有者の構築の中で走るコードなので、承認を通った提案コードでも足りない)。組み込みの名前は取れない (`Refused` / `BuiltinName`)。`"Home"` は `[a-z][a-z0-9_]{0,31}` だけ。
- 組み込みの 7 つは内部の `iTKGPutAdapter` で入る。名前の列は関数の本体にリテラルで持ち、列に無い名前は断る。まだ登録されていない名前は主体に関係なく登録する (モデルが束縛されたカーネルでの最初の読み込みのため)。登録済みの名前は、所有者の直接の評価のときだけ置き換え、ほかは今の登録を残す (`"Kept" -> True`)。
- 組み込みでない adapter の行の PL は、`Stamp` と `Read` の間に上がった評価の透かしとの Max (`SourceVaultWithPrivacyScope` で測る)。
- core は adapter の関数を `$iTKGInCore` を True に束縛して呼ぶ。組み込みの adapter の関数は冒頭でこれを見て、無ければ何も読まずに `Refused` を返す。`Locate` は加えて `iTKGDirectQ` を自分で見る。この印は NBAccess の承認の対象の変数に載せるが、それだけでは守りきれない (20 節の 5) ので、守りの本体ではない。
- `Status`: `OK` (0 行も OK)・`Partial`・`Unavailable`。`Reason`: `ModuleNotLoaded`・`NoData`・`NoIndex`・`NotLoaded`・`Offline`・`SlowSkipped`・`Locked` (鍵が無くて読まなかった)・`Refused` (core の外から呼ばれた)・`Error`。`Warnings` の語: `AboveCeiling`・`BadRow`・`MessageInRead`・`MessageInStore` (ストアの関数がメッセージを出した)・`EagleSkipped`・`StaleIndexRow`・`PaperSourceIsPath`・`DuplicateNotebookId`・`OutsideRoot` (置き場の根の外にあるノート)・`NoLowReading` (0.7 の読みが無いノート)・`HeldToLowReading` (ファイルの頭を読んだ結果、0.7 の射影にしたノート。12-29)。ほかに、ストアごとの細かい語がある (`EagleItemNotFound`・`GraphNotRead`・`GraphIdWithHash`・`BackgroundOfUnknownGraph`・`BadWorkItem`・`JoinedPatternWithoutSet`・`MailWithoutCounter`・`TopicNotInDictionary`)。組み込みの adapter の語は、語と数だけで、題・パスは出さない (`DuplicateNotebookId` は projection の側の警告で、the KG の Id の列を持つ。projection の側にはほかに、Id の列を持つ `NestingCycle`・`DuplicateEdgeId`・`SelfLoop`・`IdConflict` と、数だけの `AmbiguousAlias`・`BadRow` がある)。後から登録した adapter の `Warnings` は中身を確かめずに通すので、題やパスを入れないことは adapter の約束とする。読めなかった adapter は前回の cache を残して `Stale` とし、View は `"Unread"` として必ず出す。
- **速い読みと遅い読み** (12-28): 速い読み (`"Slow" -> False`) も、ノードは全部返す。速い読みが省いてよいのは、遅い読みでしか作れない型の超辺だけで (`Partial` / `SlowSkipped`)、それは前の遅い読みのものを core が引き継ぐ (cache が信用できる間だけ、10.3)。core はノードを引き継がない (元のストアで消えた対象を残さないため) ので、遅い読みだけがノードを返す adapter では、速い読みの後にそのノードと、それが上げていた PL が消える。遅い読みでしか得られないノードを持つ adapter は、`sources` (Eagle の項目) のように、速い読みのときに自分で前の cache から引き継ぐ。
- **PL ≥ 0.95 の行と、同じ対象のほかの行** (12-28・12-29): PL ≥ 0.95 の行は the KG に入らず、対象の PL の最大 (10.1) にも入らない。組み込みの adapter で同じ対象を 2 つが語るのは、種類が `Notebook` のノード (ノートブックのファイル。`slideproject` と `onwork`) だけである。2 つとも、ファイル自身の PL (`NBAccess`NBFileHeaderPeek`。公開の宣言と、ファイルの頭にある見出しのセル (NotebookStatus) の機密の印を見る) を読んで、高い方を取る。`slideproject` は索引の行の PL との最大にする (ファイルが読めなければ行を出さない。見出しのセルが見つからないノートは落とさず、宣言と索引の PL のまま出す。題は索引が持っているもの、要約は、読むときにノートの概要のセルか要約の記録から取ったもの (概要のセルの印が索引の行の PL より高ければ出さない) で、どちらも、いま見出しのセルから読んだものではない)。`onwork` の記録の PL は公開の宣言だけで決まる (宣言が無ければ 1.0) ので、記録の PL が 0.95 未満のノートについてファイルの PL との最大を取る。それが 0.95 以上のとき、ファイルが読めないとき、ファイルの頭に見出しのセルが見つからないか、切り出した範囲を見出しのセルとして読み取れないとき (題の元のセルの印を確かめられない)、見出しのセルの中身を式として読み解けないときは、PL ≥ 0.95 のノートと同じく 0.7 の射影に置き換える (8.2・25-1・25-30)。見出しのセルを切り出せて印も確かめられたが、中身に決まった箱と文字列のほかのもの (時刻つきの日付の箱・色つきの字など) があるだけのときは、ファイルの PL をそのまま使う。したがって、ストアを読む構築で `onwork` が 0.7 の射影でない題とキーワードを出すのは、ファイルの頭に見出しのセルが見つかって切り出せ、`NBFileHeaderPeek` の PL (公開の宣言と見出しのセルの機密の印から決まる。宣言が見つからないときは置き場所から決まる) が 0.95 未満のノートだけである。次の 4 つは別である。(1) 宣言の無いノートは、`onwork` では 1.0 (0.7 の射影)、`slideproject` の読みでは置き場所によって 0.5 になりうる。`onwork` の行が無い構築では 0.5 の行だけが残る (どちらも段 `l`)。(2) `Deck`・`ComputeNotebook`・`PaperNotebook` のノードは `Notebook` とは別の対象で、PL は登録簿の値のまま (ファイルの宣言を後から変えても追わない)。(3) 見出しのセルの印のうち、PL に数えるのは機密の印だけで、依存の印 (NBAccess では 0.75) は数えない (`NBFileHeaderPeek` の決まり。12-29 の時点で変えていない)。(4) ファイルの頭の読みは、FE が保存した形と、NBAccess の関数が書く印の形を前提にする (ほかの形のファイルでは、印を見つけられないことがある)。後から登録する adapter が、ほかの adapter と同じ対象を語るときは、行の PL を、その対象の元の PL との最大にする (25-29)。

### 8.2 組み込みの adapter (`thekgadapters.wl` の末尾で登録)

| 名前 | 読み口 | ノード | 超辺 (層) | PL | Cost・stamp |
|---|---|---|---|---|---|
| `kg` | `SourceVaultKGList[]` (knowledgegraph.wl:601 [確])、`SourceVaultKGLoad[gid]` (:593 [確])、`SourceVaultKGBackgroundList[]` (:2467 [審]) | `KGNode` (Label = `SourceVaultKGText[n, "Label"]`、Text = 点の文 (12-31。下の「知識グラフの点の文」)、Surface = `"Aliases"` :366 [審])、`KGBackground` | D: `Graph`・辺 11 種 (Weight・Order は Provenance)・`Subgraph`・`Section`・Origin (`SameConcept`、:1543 [審])・Links (`Supports`、:1550-1552 [審])・Compute / Sources への `Derives`。S: BackgroundRef | max(グラフ, ノード)。グラフの値は KG 層の値のまま (Validate が無いキーを 0. にする、:449・:375 [確]。25-4) | Fast。stamp = `graphs/`・`background/` の {名前, 更新時刻, 大きさ} |
| `slideproject` | `SourceVaultSlideNotebooks["", "IncludeSlides" -> True, "Rescan" -> False]` (slideproject.wl:482-494 [審]) | `Notebook` (Label = Title、Text = Summary、Tags = Keywords) | D: `Project`・`Cites` (citing = ノート、cited = Sources の参照) | 行の値 (:449 [審])。無ければ 1.0 | Fast。stamp = 行のハッシュ。索引が空なら `Unavailable` / `NoIndex` (走査を起こさない) |
| `registries` | `SourceVaultPaperNotebooks[]` (papernb.wl:338)、`SourceVaultComputeNotebooks[]` (:628)、`SourceVaultSlideDeckRegistry[]` (slidedeck.wl:313) [審] | `PaperNotebook`・`ComputeNotebook`・`Deck` | D: `Derives` (Source → 翻訳ノート)、`Cites` (計算ノート → Ref)、DeckFile のパスの鍵がノートに当たれば `Derives` | 登録の値。無ければ 1.0 | Fast。stamp = 戻り値のハッシュ。関数の無い登録簿だけ `Partial` |
| `sources` | `SourceVaultSources["", "FetchMetadata" -> False, "Format" -> "Rows"]` (SV.wl:4375。`False` は通信もメタの書き込みもしない、:3817 [審])。Eagle はほかの行が参照する id だけ `SourceVaultEagleItem[id]` (eagle.wl:705 [審]) | `Source`・`EagleItem` | なし | 行の値 (SV.wl:3885、eagle.wl:3526 [審])。無ければ 1.0 | Fast。stamp = {件数, 最新の Date}。`SourceVaultEagleLibraryOnlineQ[]` (eagle.wl:423 [審]) が False なら `Partial` / `Offline` |
| `onwork` | `NBAccess`NBOnWorkTasks[PrivacySpec -> <\|"AccessLevel" -> lv\|>, "IncludeDone" -> True]` (NBA.wl:15203-15208 [審]) を lv = 1.0 と 0.7 で 1 回ずつ読み、`FileDigest` で対にする | `Notebook`。記録の PL < 0.95 ならその PL で題・キーワード。**PL ≥ 0.95 (未宣言・Private の宣言) は 0.7 の射影 (Title・Keywords、NBA.wl:15159-15170 [確]) だけで PL 0.7 のノード** (25-1) | D: `Derives` (記録の `MailRecordId` から。from = Mail、to = ノート。NBA.wl:15191-15195 [確]。行の PL = max(ノード, 0.7)。25-2)、`Prerequisite` (DependsOn) | 左のとおり | Fast [推: 6 秒]。stamp = {FileDigest, ModificationDate} のハッシュ。水準の定数は 1 か所に置き `:PolicyWaiver:` (ACC-ELEVATED、NBAccess_policylint.wl:126・:375 [確]。series.wl:1292 [審] と同じ読み) |
| `mail` | 索引行 `SourceVaultMailSearchIndex[""]` (maildb.wl:1371。既定で全件、:814-822。行のキーは :1243-1256 [審])。`"Slow" -> True` のときだけ `SourceVaultMailWorkItems["Window" -> SourceVault`$SourceVaultSeriesWindow]` (series.wl:1891。既定の窓は 60 日 :206、この変数は 1100 日 :207 [確]) と `SourceVaultSeriesDiscover[…]` (:2078 [確]) | `Mail` (Label = Subject、Text = Summary、Tags = Category) | Slow のとき D: `Thread` (`first` + `member`)・`Series`・`Business`、S: 自動で入った型 (7 節) | 索引行の `"PrivacyLevel"` を直に見て、数でなければ 1.0 (`iSVMDIxPrivacy` は無いと 0 を返すので使わない、maildb.wl:1342 [審])。集合は要素の最大 | 索引は Fast、集合は Slow (15〜42 秒 [既存の注])。stamp = 索引ファイルの {個数, 大きさの和, 最新の更新時刻} (名前を入れない) |
| `oops` | `SourceVault`$svOOPSState["Loaded"]` が True のときだけ `Mails`・`Sessions`・`QuoteEdges`・`Dict` (oopsseed.wl:1405-1408 [確]) | `OOPSMail` | D: `Thread`・`Cites` (Provenance に `svquote:…`)・`Topic` | max(焼き込みの値, 0.85)。段 `l` だけ (25-5) | NeedsLoaded。stamp = `SourceVaultOOPSStatus[]` (:1411 [確]) の件数。未読込は `Unavailable` / `NotLoaded` |

- `kg`: グラフに `"PrivacyLevel"` のキーが無いことは `SourceVaultKGLoad` の戻りからは見分けられない。`$TheKGGraphDefaultPL` が数のときだけ、JSON (`SourceVaultKGList[]` の行の `"File"`、:610 [審]) の最上位を見て、キーの無いグラフをその値にする。
- `mail`: D 層の `Series` の要素は、`"SeriesMemberId"` (series.wl:1831 [確]) が同じ Thread (2 つ以上) と、`SourceVaultSeriesDiscover` の `"Members"` で `"JoinedBy"` が `Missing["Owner"]` かつ `"Status"` が `"Confirmed"` の型の Thread だけ (`"SeriesId"` では作らない)。`Business` は項目の `"Business"` (:1838 [確])。系列の札は手元のモデルが書いた名前 (:2072 [確]) なので Provenance にそう書く。`SourceVaultSeriesDiscover` の行のキー (:2040-2095) と、WorkId が窓に依らず安定かは [未] (別名 `threadof:<最古の RecordId>` を持ち、付け直しで受ける)。
- `oops`: Thread は同じ正規化件名と明示の引用の連結成分 (oopsseed.wl:1000-1051 [審]) で、Provenance に作り方を書く。topic → メールの索引は読み込みでは作られない (初めて使うときに private の `iSVOOPSEnsureTopicMailIndex[]` が作る、:1543-1553 [確])。adapter は `SourceVault`Private`iSVOOPSEnsureTopicMailIndex` に定義があれば呼び、無ければ同じ規則 (本文の `[ns id]`。正規表現は :1548-1549) で `Mails` から作る。Topic の別表記 (`"SurfaceForms"`、:368・:414 [審]) を 30 個まで `Surface` に入れる。行のキーは :966-1051 を読む [未]。表のファイルを直に読まない。

**12-27 の変更 (レビューの反映。上の表・箇条と違う所はこちらが優先)**

- `kg`: グラフの日付は `SourceVaultKGList[]` の行の `"UpdatedAtUTC"` を使う (`SourceVaultKGLoad` は読んだ時刻に書き換える)。
- `slideproject`: 行の PL = max(索引の値, 今のファイルの頭を `NBAccess`NBFileHeaderPeek[…, "WithoutHeader" -> True]` で読んだ値)。索引は `"Rescan" -> False` で古いままのことがあり、作業ノートの側で PL を上げても索引の低い値が残るため。ファイルが無い・読めない行は出さず `StaleIndexRow` に数える。NBAccess が無ければ `Unavailable` / `ModuleNotLoaded`。stamp はこの後の行のハッシュ。走査は起こさない。構築のたびに全スライドの頭を読む (合成の 660 KB のノートで 1 個 5〜7 ミリ秒。実データでの秒数は [未])。
- `registries`: 言語の無い翻訳ノートの登録は `und`。SourceId がパスらしい登録は出さない (6.1)。
- `sources`: stamp = {行の中身 (Id・URI・URL・Title・Summary・Date・PrivacyLevel) のハッシュ, 参照される Eagle の id のハッシュ, Eagle の状態 (`mtime.json` の印・要約ファイルの印・PL の設定) のハッシュ}。**Eagle の項目は `"Slow" -> True` の構築だけが読む** (`SourceVaultEagleItem` は最初の 1 件で全項目の同期を起こす)。速い構築は前に読んだ Eagle の行を残して `Partial` / `SlowSkipped` (警告 `EagleSkipped`) とし、残す行の PL は要約の記録の今の PL との最大にする。snapshot の URI → SourceId の表は PL < 0.95 の行だけで作り、`Normalize` はこの表を引かない (別名表に任せる)。
- `onwork`: PL ≥ 0.95 のノートと、同じ扱いにしたノート (この項の後半。12-29) のノードは `Ref` に `"Projected" -> True` を持つ。その `Resolve` はパスを返さず、`"Open" -> <|"Action" -> "Notebook", "Args" -> <|"PathHash"|>|>` を PL 0.7 で返す。開くのは `Locate` (16.6)。パスから探す表はカーネルの中に 30 秒だけ持つ。 (12-29) 記録の PL が 0.95 未満のノートは、`slideproject` と同じ補助でファイルの頭を読む (AccessLevel 1.0 で読むが、答えから使うのは PL と、見出しのセルを切り出して読み解けたかどうか (中身に決まった箱と文字列のほかのものがあるだけのときは、読めた側に数える、8.1) だけ)。8.1 のとおり、高い方の PL を取るか、0.7 の射影にする。射影にした数は `Warnings` の `HeldToLowReading`。ファイルの頭を読むのはストアを本当に読むときだけで、行をオプションで渡す読みでは読まない。見出しのセルの無い旧い形のノートと、見出しのセルがファイルの頭の決まった範囲に収まらないノートは、公開と宣言していても射影になる (安全側)。`NBFileHeaderPeek` が宣言を見つけない形 (全体が 1 行で書かれた .nb など) のノートは、置き場所の PL で扱われる: 1.0 なら射影、0.5 (`$packageDirectory`・`$ClaudeAccessibleDirs` の下) なら PL 0.5 の題とキーワードになる (どちらも段 `l`)。一時的に読めずに射影になったノートは、次に `onwork` が読み直されるまで射影のまま残る (読み直されるのは、`$onWork` のどれかのノートの更新日時が変わる・ノートが増減する・`"Force" -> True` の構築・速い読みの後の最初の `"Slow" -> True` の構築など)。合成のノートでは、1 冊あたり約 1〜4 ミリ秒の増 (ノートの大きさによる。実データでは [未])。
- adapter の版 (12-29): 行の中身の決まりを変えたときは、各 adapter の stamp の先頭に入る版を上げる (12-29 に 4、12-31 に 5: 知識グラフの点の文)。次の全 adapter の構築で、読める adapter は 1 回読み直され、その行は新しい決まりのものに替わる。次のものには古い決まりの行が残る: そのとき読めない adapter (`Stale`。読めるようになった構築で替わる)、構築で選ばなかった adapter、速い構築が引き継ぐ前の遅い読みの行 (メールの集合と Eagle の項目。次の `"Slow" -> True` の構築で替わる)。版が古いだけでは、書きかけの印は立たない。
- **知識グラフの点の文 (12-31)**: `KGNode` と `KGBackground` の行の `Text` は、点の欄 `Summary`・`Gist`・`Lead`・`Points`・`Details` の、空でないものを、この順に改行でつないだ文 (リストの欄は要素を ` / ` でつなぐ。同じ文は 1 度だけ。300 字で切る)。300 字にしたのは、core が `Text` を 400 字で切り、語彙索引が題・`Text`・タグ・別名を合わせて 400 字で切るので、タグと別名を索引に残すため。前は `Summary` だけだった。スライドから作った知識グラフ (`SlideGraphFromSlides`・`SlideGraphSync`) の点は、根のほかは `Summary` を持たないので、文が空になり、LLM への資料が「題だけ」になった (所有者の実機の報告)。話す文 (`Talk`)・出典 (`Cite`)・元の段落の全文 (`Text`) は入れない (25-40)。入れる欄は定数 `$iTKAKGBodyKeys`、字数は `$iTKAKGBodyMax`。欄は、文字列・言語ごとの連想・リスト・言語ごとのリストの連想のどれでもよく、`SourceVaultKGText` があればそれで読む (無ければ ja → 主言語 → 空でない言語の順)。文字列でないものは入れない。`Graph` の集合には、根の点の行の文を `Summary` として付ける (根が無い・文が空なら付けない。`Subgraph` は `Description`、`Section` は `Gist` のまま。ただし下の決まりに従う)。`KGBackground` の行の文には、要点 (`Gist`) を入れない (下の決まり)。
- **子から書かれうる文の決まり (12-31)**: 知識グラフの層が子の点をまとめて作る点 (`"Cluster" -> True` のまとめの点と、`"Toc" -> True` の目次の節) は、層が作るときに自分の PL を付けず (読み込むと欄は 0 になる。後から付けた PL があれば、それも最大に入れる)、題・要点・要約は子の点から書かれる。その行の PL は、`Contains` の辺と、知識グラフの `Toc` の `Children` でたどれる子孫の点の PL の最大を下回らないようにする (上げるだけ。何段でも・輪で止まる。部分グラフでは母体の側もたどる)。ほかの点の PL は変えない。**要点 (`Gist`)** は、層が子の点から書く欄で (目次づくりは、もとからある節にも書く)、どの子から書いたかは、目次の作り直しや子の移動の後は、ファイルに残らない。そこで、そのグラフと母体の中に、行の PL より高い PL を自分で持つ点が 1 つでもあれば、要点を行の文に入れない (作られた点でも同じ。比べるのは、上げた後の行の PL)。`Section` の集合も同じ決まりで、要約 (部の要点) を付けない。`Section` の集合の PL は、同じ Id の部の節の点の行の PL と、要素の子孫の PL の最大も下回らない。**写しの点** (`SourceVaultKGImportNodes` が別のグラフから写した点。元を `"Origin" -> <|"Graph", "Id"|>` に持つ) が自分で持つ PL は、点の PL の欄と、写し元のグラフの PL (母体も)、写し元の点が自分で持つ PL の、最大とする (写しの写しも何段でも・輪で止まる)。知識グラフの層は、写すときに写し元の PL を写し先へ移さないので、adapter の側で引き継ぐ。写しで上がった点は、写し先のグラフの「高い点」として数える (その知識グラフの集合 `Graph` の PL も、要素の最大なので上がる。0.5 以上に上がると、段 `c` ではその知識グラフの集合が無くなり、段 `c` に残る点の [元を開く] は「無い」と答える。16.6)。写し元のグラフが置き場に無いときは、写し元の分は数えない。写しの点と、背景の点 (`KGBackground`。節の欄を写して作る記録) には、要点を入れない。グラフの PL より高い PL を自分で持つ点も、写しの点も無いグラフ (ふつうの場合) では、知識グラフの点と集合の行は、この決まりで何も変わらない。点ごとに PL を付け分けた知識グラフでは、低い PL の節とまとめの点の要点が出なくなる (題と、自分の要約・リード文・箇条書き・補足は出る)。この決まりが見るのは、いま置き場にある点とグラフだけである。機密のものを確かに分けるには、点でなく、グラフの PL で分ける (25-38・25-42)。
- **点のいまの中身を読む口 (12-31)**: `SourceVault`TheKGAdaptersPrivate`iTKAKGNodeNow[ref]`。View の中身の窓 (16.6) が、所有者がボタンを押したときに呼ぶ。`ref` は `KGNode` の行の `Ref` (`<|"GraphId", "NodeId"|>`)。答えは `<|"PrivacyLevel", "Graph", "Label", "Parts" -> {{欄の名前, 文}, …}, "Slides"|>`。`"Parts"` は、空でない欄を `Lead`・`Points`・`Details`・`Summary`・`Gist`・`Talk`・`Cite`・`Text` の順に (1 つの欄は 4,000 字まで。上の決まりで行に入れない要点は、ここにも入れない)。`"PrivacyLevel"` は、いまのファイルから、行と同じ決まりで出す (グラフ・母体・点・子孫・写し元。写しの点のあるグラフでは、写し元のグラフも読む)。読めないときは `{状態, 理由}`: 知識グラフの層が無い = `Unavailable` / `ModuleNotLoaded`、グラフか点が無い = `NotFound` / `FileNotFound`、引数が悪い = `Failed` / `BadArguments`。読むだけで、書かない・FE も LLM も使わない。主体は見ない (公開の `SourceVaultKGLoad` と同じものを読む。門は View の側)。読んだ知識グラフの PL は、知識グラフの層が評価の記録に残す。
- `mail`: 所有者の系列の決定 (却下・まとめて確定・確定) は `SourceVaultSeriesDecisions[]` (series.wl:3372) と作業項目の `"SeriesId"` から読む。`SourceVaultSeriesDiscover` は周期の無い系列を落とすので、札と類似の参加にだけ使う。決定が読めなければ `Partial` / `Error` とし、新しい `Series` を作らず前のものを残す (上の「`"SeriesId"` では作らない」を改めた)。
- ファイルの変化を見る印 (kg のグラフ・Eagle の要約・メールと系列の台帳) は {パス, 大きさ, 秒の単位の更新時刻} に、8 MB 以下なら中身のハッシュを足す (同じ秒・同じ大きさの書き換えを見落とさないため)。
- `Stamp` が読んで持ち越した行は adapter の間で共有し、`Done` で全部落とす。ストアの関数が出したメッセージは数えて警告 `MessageInStore` にする。

## 9. 関係ログ

### 9.1 置き場

- `<root>/log/<段>/rel-<machine>-<yyyymm>.jsonl`。`root` = `$TheKGRoot` → `SourceVaultRoot["PrivateVault"]`/thekg → `SourceVaultCoreRoot[]`/thekg (core.wl:413・:430 [確])。段は、イベントの PL < 0.5 なら `c`、0.5 以上 0.95 未満なら `l`。`machine` = `SourceVaultMachineTag[]` (core.wl:437-439 [確]) を小文字にして `[^a-z0-9_]` を `_` にしたもの。
- 1 ファイル 1 書き手・追記だけ (series の台帳と同じ形、series.wl:474-488 [審])。名前が `rel-[a-z0-9_]+-[0-9]{6}` に合わないファイル (競合コピー) は読むが書かない。
- 関係ログに書くのは構造 (Id・型・Key・役割)・短い札・タグ・採否だけ。**`SummaryPL` ≥ 0.5 の要約は同期フォルダに書かず**、機械ローカルの `<local>/notes/sum-<machine>-<yyyymm>.jsonl` (同じ書式、`Annotate` だけ) に書く (25-3)。

### 9.2 イベント (1 行 1 件。`Developer`WriteRawJSONString[…, "Compact" -> True]` + `\n`、UTF-8。改行で終わらない最後の行は読まない)

```
{"v":1, "EventId":"tke-<ms 12hex><seq 4hex>-<乱数 8hex>", "Op":"Assert", "At":"…Z", "AtUnix":…, "Machine":"…",
 "Actor":"OwnerDirect"|"OwnerFE"|"OwnerCode"|"Service", "PL":0.6, "Edge":"sv://relation/<Key>", …本体}
```

| Op | 本体 | 意味 | 段階 |
|---|---|---|---|
| `Assert` | `Type, Directed, Members [{Id, Role, Dir, Pos, Anchor?}], Key, Label?, Tags?, T0?, T1?, EvidencePL, Supersedes?` | O 層の超辺を足す。`Anchor` はノートブックの要素に付ける `{"NotebookId": …}` | P1 (`Supersedes` の適用は P2) |
| `Annotate` | `Set {Label?, Tags?, TagsAdd?, TagsRemove?, Summary?, SummaryPL?, SummaryBasis?}, MembersKey` | 超辺 (D 層の集合も可) に札・タグ・要約 | P1 |
| `Retract` | `Reason?` | O 層の超辺の撤回 (墓標) | P1 |
| `Decide` | `Decision "Accept" / "Reject" / "Defer" / "Hide" / "Clear", Type, Members, Key, Basis, Score?, Suggester?, Reason?, Evidence? (120 字まで・本文を入れない)` | 候補の採否。Accept は O 層の超辺 (Basis `Owner`・Weight 1.0・Provenance に元の Basis と生成器)。Reject・Defer・Hide は負の証拠。Clear はその Key の採否を無かったことにする | P1 |
| `Reanchor` | `From, To, Basis, Evidence?`。EventId は `tke-ra-<sha256(From\|To) の 16 桁>` | 要素の Id の付け直し | P2 |

EventId の作りは series.wl:462-463 [審] と同じ。知らない `Op`・`v` は適用せず `Unknown` に数える。

### 9.3 主体と書き込みの条件

主体は引数でなく束縛から取る。未束縛は「所有者が FE で直接評価した」である (`SourceVaultPrincipalOwnerQ[]` は未束縛を False にするので使わない。core.wl:448-458 [確]。束縛点は NBA.wl:9672-9676 [確] ほか 5 つだけ [審])。series.wl:1970-1976 [確] と同じ式を 1 か所に置く: `iTKGActor[]` は、`SourceVault`SourceVaultPrincipal[]` (定義が無ければ `$SourceVaultPrincipal`) が連想でない・`"Bound"` が True でないなら `"OwnerDirect"`、ほかは `"Kind"` (無ければ `"Model"`) を返す。`iTKGOwnerQ` = {OwnerDirect, OwnerFE, OwnerCode} (書き込みができる)、`iTKGDirectQ` = {OwnerDirect, OwnerFE} (所有者の直接の評価)。

- 書き込み (`AddEdge`・`Annotate`・`Retract`・`Decide`・`Reanchor`・`CandidateDecide`) は `iTKGOwnerQ` の主体だけ。ほかは書かずに `<|"Status" -> "Refused", "Reason" -> "OwnerOnly", "Actor", "Hint"|>` を返す (series.wl:2002-2004 [確] と同じ形)。`CandidateDecide` は、候補と採否が段 `l` のものなので、所有者の主体でも段 `l` を読めないもの (AccessLevel が 0.95 未満の `OwnerCode`) には `Refused` / `TierNotAllowed` を返す (12-29 に書き足した)。
- `OwnerCode` (承認を通ったモデルの提案コード) を所有者として扱える根拠は NBAccess の承認ヘッドなので、関係ログと要約ファイルへの追記に届く公開の頭を**全部**登録する (20 節の 3)。ただし NBAccess の検証には、頭の検査を通り抜ける書き方があることを 12-27 に確かめた (20 節の 5。書き方はこの文書に書かない)。承認ヘッドは必要だが、守りをそれだけに頼らない: 後で所有者の評価の中で走るコードを受け取る口 (adapter と候補の生成器の登録) は、関数の入口で主体を見て `iTKGDirectQ` だけにする。
- 書く前に見ること: 役割が 5.3 の表にある。要素が段 `l` の projection にある (無ければ `Failure["TheKGUnknownMember"]`。超辺の Id も可)。超辺の PL = max(要素の PL, `EvidencePL`) が 0.95 未満 (`Failure["TheKGHighPL"]`)。同じ Key が D 層か O 層にあれば書かずに `"Exists"`。`"Exists"` の判定は段 `c` の fold も見る (段 `l` で取り消し済みでも、段 `c` に立っていれば「ある」)。
- `EvidencePL`・`SummaryPL` は申告をそのまま信じない。保存する値 = `Max[申告, 関数に入った時点の SourceVaultEvaluationPrivacy[] (privacy.wl:61-62 [確]), (要約は) 超辺の PL]`。fold のときに今の超辺の PL ともう一度 Max を取る。札とタグの PL は `Max[超辺の PL, 透かし]`。所有者の直接の評価のときの「超辺の PL」は、その超辺が段 `c` に立っていれば段 `c` での PL (段 `l` の側で上がった値に引きずられて、手の札が段 `c` に届かなくなるのを防ぐ)。透かしは所有者の直接の評価でも消さない (12-28): 段 `l` の題を読んだ評価の中で付けた札は、段 `l` にだけ入る。段 `c` に付けたいときは、新しい評価 (別のセル) で付ける。
- **取り消しは低い段にも届ける** (12-27): `Retract` と、Accept を覆す `Decide` (Clear・Reject・Hide・Defer) は、覆す相手が段 `c` に立っていれば、言葉を持たない行 (`Reason`・`Evidence`・`Score`・`Suggester` なし) を相手のイベントの PL で `log/c` にも書き、理由つきの行を高い段に書く (2 行・ロック 1 回)。こうしないと、段 `l` を見た後の評価での却下・取り消しが `log/l` にだけ入り、段 `c` では採用済みのまま残る。

### 9.4 追記とロック

- 追記は `SourceVault`SourceVaultWithLock["thekg-log-" <> machine, …, "TimeoutSeconds" -> 5]` (core.wl:1023-1038 [審]) の中で、`OpenAppend[p, BinaryFormat -> True]` → `BinaryWrite` → `Close`。書いた後に `FileByteCount` が 前 + 長さ であることを見る。ロックのフォルダは同期フォルダの下 (`<CoreRoot>/runtime/locks/`、core.wl:927 [審]) なので、所有者の操作 1 回につき追記 1 回に留める。
- 取れない・開けない・大きさが合わないときは `Failure["TheKGLogWriteFailed"]`。ためない・別の場所へ書かない。`SourceVaultWithLock` は body を `Check` で包むので、メッセージが出ると書けていても失敗に見える (再試行は Key の `"Exists"` で止まる)。書き込みの戻り値には `"NeedsRebuild" -> True` を付ける (10.6)。
- 2 つのファイルに書く操作 (上の取り消し・要約つきの `Annotate`) は、最初の追記の前に宛先を全部開けて確かめ、開けないものがあれば 1 行も書かない。取り消し済みで理由がまだ無い超辺の `Retract` は、理由の行だけを足す。追記に成功したら、書いた行を fold のメモに足す (1 万行のログで `AddEdge` 0.7 秒。`Decide`・`Retract` は 2 つの段を畳むので 1.3〜1.9 秒 [測]。高速化は後)。

### 9.5 畳み込み (fold。段 t)

1. 読むファイルは 10.1 の表のとおり。{ファイル, 大きさ} が前と同じなら前の結果を使う。壊れた行は `BadLines`。同じ EventId は 1 つ (`Duplicates`)。
2. 超辺 = `Assert` と `Decide` (Accept) の `Edge`。構造は Key が同じなら同じ。
3. 札・タグ・要約・採否は、対象と項目ごとに (主体の順位, AtUnix, EventId) が最大のイベントを採る。P1 では所有者の 3 種の主体の行だけを適用し、ほかの主体 (Service・Model・MCP) の行は `Annotate` も含めて適用せず `Unknown` に数える (12-27。Service を通すのは、その書き手を the KG が決めてから)。`Assert` の空でない札・タグは、その時点の候補として `Annotate` と比べる (後の方が勝つ)。`TagsAdd` / `TagsRemove` は (AtUnix, EventId) の順に適用。`Retract`・Accept を覆す `Clear` は `Retracted`。
4. 要素が段のノード表に無い超辺: **段 `c` では黙って落とし、数えない**。段 `l` では孤立 (`Lost`) として projection から外し、manifest-l の `"Lost"` に数え、View が付け直しを頼む。
5. (P2) `Reanchor` を 旧 → 新 の表にして読み替える (鎖は終点まで。輪は捨てて数える)。別名表・集合の鍵の要素・`Anchor` のどれかで 1 つに決まる付け直しは、段 `l` の fold が一覧にするだけで書かず、所有者が View で認めたときに 1 件ずつ書く。`Supersedes` で指された超辺は `Superseded`。

結果は読む順に依らない (機械の時計のずれは 3 の勝ち負けにだけ効く)。`MembersKey` が今の Key と違う要約には `stale-summary` のタグを付ける。段を超える `SummaryPL` の要約は、その段では空にする。

## 10. projection と PL の段

### 10.1 段の規則

| 段 | 入るもの | 関係ログ | 機械ローカルのファイル |
|---|---|---|---|
| `c` | PL < 0.5 (0.5 ちょうどは入れない) | `log/c/` | `cache/<adapter>-c.wxf`・`proj/c.wxf`・`lex/c.wxf` |
| `l` | PL < 0.95 (`c` を含む) | `log/c/` + `log/l/` + `notes/` | 上に加えて `cache/<adapter>-l.wxf` (0.5 ≤ PL < 0.95 の行だけ)・`proj/l.wxf`・`lex/l.wxf` |

- **1 つの対象の PL は、それを語る全 adapter の行の最大** (12-27。ノートブックはファイル = `nbpath:` の別名、ほかは Id。PL ≥ 0.95 で捨てた行は、この最大に入らない: 8.1・25-29)。最大が 0.5 以上なら、低い行も `<a>-l.wxf` に書く。2 つの adapter が同じノートを 0.5 をまたぐ違う PL で出しても、低い行だけで段 `c` に入ることはない。
- 超辺の PL = max(行の PL, 要素の今の PL)。**全要素がその段にある超辺だけ**を入れる (一部を伏せた写しは作らない)。派生物 (cache・projection・語彙索引・行列・要約) は元と同じ段で、段をまたいで共有しない。
- 取得の既定は `"Tier" -> "c"`。使える段は主体で決まる: `iTKGDirectQ` の主体は引数のとおり。`OwnerCode` は束縛の `"AccessLevel"` (NBA.wl:9675 [確]) が数で 0.95 以上のときだけ引数のとおり、ほかは `"c"`。`Service`・`Model`・`MCP` は常に `"c"`。View は所有者の操作として `"l"` を明示して渡す。
- adapter の `ctx` の上限は `"TierCeiling"` (未満)。オプション `"MaxPL"` (その値以下) は段の中でさらに絞り、計算の前に行とそれを要素に持つ超辺を落とす。戻り値の `"PrivacyLevel"` は中身の最大。

### 10.2 置き場

`<local>` = `$TheKGLocalRoot` → `SourceVaultRoot["LocalState"]`/thekg (core.wl:430 [確])。LocalState の AccessLevel は 0.94 (atrest.wl:265 [審]) なので、PL < 0.95 の平文は保存時の暗号化の対象外 (atrest.wl:244 [審])。段のファイルのほかに `<local>/state/build.json` (段に属さない: adapter ごとの stamp のハッシュ・Status・Reason・Seconds、`BuiltAtUTC`、書き込みに成功した構築ごとに 1 増える `"Generation"`、書いている間、書き終えられなかった構築の後、信用しない adapter が残っている間の `"Incomplete" -> True` (10.3)) と、構築のロック `<local>/state/build.lock` (フォルダ。10.3)。チャット欄の一時ファイルは `<local>/chat-tmp/` に書かせ、待ちが無くなったら消す (12-30。18.4)。LocalState が読み書きできないプロセスでは `TheKGProjection` は `Missing["NotVisible"]`、`TheKGBuild` はメモリにだけ作る (同期フォルダへ逃がさない)。メモリにだけ作った構築は、ディスクの {`Generation`, `BuiltAtUTC`} が変わったら捨てる。

### 10.3 構築の手順 (`TheKGBuild[opts]`)

オプション: `"Adapters" -> All` (名前の列・`None`)、`"Slow" -> False`、`"Force" -> False`、`"AdapterOptions" -> <||>`、`"GiveUp" -> False` (`True` は所有者の直接の評価だけ。下の「`"GiveUp"`」)。戻り値: `<|"Status", "Tiers" -> <|段 -> <|"N", "M", "ContentKey", "Written"|>|>, "Adapters" -> {<|"Adapter", "Status", "Reason", "Nodes", "Edges", "Dropped", "Seconds", "Read" (この構築で読み直したか), "Warnings" (8.1 の語と数。読み直したときだけ。段 `l` を読めない主体には `{}`)|>…}, "Incomplete" -> True | False, "GivenUp" -> {名前…}|>` (`"Busy"` と `"Refused"` の戻り値には `"Incomplete"` も `"GivenUp"` も無い)。`"Status"` は `"OK"`・`"Partial"` (読めなかった adapter がある、または書きかけの印が残っている)・`"Busy"` (ほかの構築が走っている。何も読まず何も変えない)・`"WriteFailed"` (書ける置き場で一部が書けなかった。`"Written"` は段ごとに実際のとおり)・`"MemoryOnly"` (置き場に書けないプロセス)・`"Refused"` (所有者でない主体、または所有者の直接の評価でない `"GiveUp" -> True`。何も読まず何も変えない)。

```
0 ロック  <local>/state/build.lock (フォルダ。CreateDirectory が成功した方が取る。中に pid と開始の UTC)。取れなければ Busy
     adapter を 1 つ集めるたびに時刻を書き直す。15 分より古いロックは取り直す。解放は WithCleanup。メモリだけの構築では取らない
1 集める  "Adapters" の adapter a ごとに (指定しなかったものは cache をそのまま使う):
     s = Hash[a.Stamp[]]。Missing → 前の cache を使い Stale (無ければ Unavailable)。s が state と同じで Force でない → cache を使う
     ほかは r = a.Read[ctx] を 1 回。行を PL で分けて <a>-c.wxf (PL < 0.5) と <a>-l.wxf (0.5 ≤ PL < 0.95) に書く
     (分けるときの PL は対象ごとの最大、10.1)。PL ≥ 0.95・数でない行は捨てる (数は戻り値の "Dropped" にだけ)
     今回読まなかった adapter の cache と state は、書く直前にディスクから読み直す
2 組み立て  段 t を c → l の順に (c は l の cache・ログを開かない):
     行 = c の cache (l は + l の cache)。ノードをまとめる (6.3)。別名表。関係ログを fold (9.5)
     全要素が Ix にあり PL < 上限の超辺を入れる。入れ子の閉路は落とす (警告)。整数の列・SparseArray・索引・ContentKey・TextKey
3 書く  state に Incomplete の印を書く (読み直すまで信用しない adapter の stamp を空にする。下の「印を書くとき」) → cache → <t>.wxf (ContentKey が前と同じなら書き直さない。
     違えば一時ファイル → 改名。置き換え先があるときは 8 回までやり直す) → manifest-<t>.json → 最後の state (Generation + 1。信用しない adapter が残っていなければ印を外す)
     1 つ書けなくてもほかは書き、Status は WriteFailed。印は残る
4 片付け  選んだ adapter の Done[] を呼ぶ (中断のときも)。ロックを放す
```

メモリには `$iTKGProj[t] = {WXF の {パス, 大きさ, 更新時刻, 先頭 256 バイトのハッシュ}, 連想}` を置き、変われば読み直す (更新時刻は秒の単位なので、先頭のバイトで ContentKey の違いを見る)。

**書きかけの間** (12-27): state に `"Incomplete" -> True` がある間、所有者の直接の評価でない主体には、どの段も「構築されていない」と同じに扱う (置き換えに失敗した古い `proj/c.wxf` の行を出し続けないため)。所有者の直接の評価は今あるものを読め、`TheKGStatus[]` は `"Incomplete" -> True` を返す。「所有者の直接の評価でない主体」には `OwnerCode` も入る (AccessLevel 1.0 でも。12-28): 公開の読み出し・エンジン・別名からの Id の解決は `NotBuilt` と同じに答え、関係ログへ書く関数も `NotBuilt` で断る。そのときの `TheKGStatus[]` は `"Built" -> False`・`"Tiers" -> <||>`・`"Incomplete" -> True`。判定は projection を読む 1 か所に置き、構築の中の比べには当てない。メモリにだけ作った構築も、信用しない adapter (下の「印の外れ方」) が残っているものは同じに止める (12-28)。普通の構築がファイルを書いている間も、ごく短い時間だけ同じになる。印が残っている間は、書き込みが全部成功した構築も `"Status" -> "Partial"`・`"Incomplete" -> True` を返す。状態のファイルが壊れている・無いときも、所有者の直接の評価でない主体には `NotBuilt` と同じに答える。

**印の外れ方** (12-28): 印が外れるのは、信用しない adapter が 1 つも残らず、全部のファイルが書けた構築だけ (`OwnerCode` からの構築でもよい)。構築が見る adapter は、登録があるもの・状態にあるもの・cache のフォルダにファイルがあるもの (状態のファイルが失われても、cache が残っている adapter を見落とさない。cache のフォルダから名前を拾うときはファイルだけを数え、名前の形が合うフォルダは数えない)。**信用しない adapter** は次のどれか。(ア) 状態の stamp が空のもの (cache に行が無くても。上がった行が書けずに失われて、cache が空になっていることがある)。(イ) 状態に stamp があるのに、cache の 2 つのファイル (`c` と `l`) の片方でも読めないもの。(ウ) 状態に stamp が無い (記録そのものが無いか、読めなかったという記録だけがある) のに、cache のファイルが 1 つでもあるもの (読めても読めなくても)。stamp も cache のファイルも無い adapter (一度も読めたことの無いもの) は数えない。信用しない adapter は、読み直されると信用できる側に戻る ((イ) は、cache が読めるようになるだけでも戻る)。したがって、信用しない adapter が残る構築 (それを読み直さない軽い作り直し (`"Adapters" -> None`)・それを選ばない構築・それが読めないままの構築) では、印は外れない (読み直していない adapter の古い cache から、上がった行・消えた行を古い PL のまま段 `c` に戻さないため)。

**印を書くとき** (12-28): 構築がファイルを書き始めるときに state の stamp を空にするのは、(a) その構築で読み直して行が 1 つ以上あったもの、(b) 既に信用しないもの、(c) その構築で cache のファイルの中身が変わるもの (読み直していなくても、対象の PL が変わると行が段 `c` と段 `l` のファイルの間を移り、片方しか書けないと行が失われる) だけで、ほかは空にしない。

**行を落とす条件** (12-28): adapter の行を落とすと、その行が上げていた対象の PL が下がりうる (10.1)。構築が、前に読んだ行を落とすのは、読み直した結果にその行が無いとき (元のストアから消えた・PL が 0.95 以上になった・PL が数でない・行の形が合わない・adapter がその 1 件を読めずに出さなかった (`StaleIndexRow`・`NoLowReading`・`GraphNotRead`・`EagleItemNotFound`・`OutsideRoot`)・ストアの一部の口だけが読めず、adapter が `Partial` でその分を出さなかった (`registries` の登録簿の一部、`kg` の背景の一覧)。8.1・25-29) だけにする。adapter のストア全体が読めない・登録が無い・cache が壊れている、は落とす理由にしない (状態の記録・cache のファイル・印を残す)。ただし、読めない cache の行は組み立てに入れられないので、所有者の直接の評価に見える projection からは、読み直せるまで抜ける (その行が上げていた PL も効かないが、印があるので、ほかの主体には出ない)。登録が無くなった adapter の信用しない行と状態も捨てず、印が残る (登録が戻れば、普通の構築 1 回で戻る)。

**`"GiveUp"`** (12-28): 信用しない行を捨てるのは、所有者の直接の評価が `"GiveUp" -> True` で構築したときだけである (ほかの主体は `Refused` / `OwnerOnly` で何も変えない。別プロセスの構築はこのオプションを渡さない、10.5)。捨てる相手は、信用しない adapter のうち、登録が無く、組み込みでないもの。登録のある adapter と、信用できる行は捨てない。捨てた名前は戻り値の `"GivenUp"` に出る (状態のファイルが書けず、捨てられなかったときは出ない。ただし、状態に記録が無く cache のファイルだけで見つかった adapter は、そのときも名前が出る。そのときの `"Status"` は `WriteFailed` で、次の構築で印が立つ)。捨てた adapter の cache のファイルも消す (消せなかったファイルがあると、次の構築で見つかって印が戻るので、もう一度 `"GiveUp" -> True` で構築する。メモリだけの構築ではファイルを消さない)。捨てると、その adapter が上げていた PL も消える (ほかの adapter が同じ対象の低い行を持っていれば、その行が段 `c` に出る)。組み込みの adapter (`kg`・`slideproject`・`registries`・`sources`・`onwork`・`mail`・`oops`) は捨てない (`SourceVault_thekgadapters.wl` を読めば、登録が必ず戻るので)。組み込みの adapter が登録されていないカーネルで、それが信用しない側にあるときは、`"GiveUp" -> True` で構築しても印が残り、`"GivenUp"` にその名前は出ず、cache のファイルも消えない。adapter を読み込んだカーネルで、その adapter が読める普通の構築を 1 回すると戻る。似た名前の、組み込みでない adapter は捨てる。印が残り続けるときは、その adapter を読めるようにして構築する。後から登録した adapter でそれができなければ、カーネルを起動し直し、その adapter を登録しないまま `"GiveUp" -> True` で構築する (登録を外す関数は無い)。組み込みの adapter にはこの手は効かないので、読めるようにするほかに無い。

**遅い読み取りの引き継ぎ** (12-28): 速い読み取りで、core が前の遅い読み取り (`"Slow" -> True`) の超辺を引き継ぐのは、その adapter の cache が信用できるときだけで、書き終えられなかった構築の後は引き継がない (メールの集合などは次の `"Slow" -> True` の構築で戻る。その間の adapter の状態は `Partial` / `SlowSkipped`)。`sources` が自分で引き継ぐ Eagle の項目 (8.1) は別で、cache の 2 つのファイルが読めれば、書き終えられなかった構築の後でも引き継ぐ (PL は、要約の記録の今の値との最大)。

**見え方と限界** (12-28): `state/build.json` そのものが書けない構築は `WriteFailed` を返すだけで、この印も立たない (前の構築の行が出続ける。戻り値でしか分からない)。軽い作り直しで印が立ったとき (cache が読めなくなっていた) は、所有者の `TheKGStatus[]` の `"Stale"`・`"Unread"` にその adapter が出ない (`"Incomplete"` だけが出る)。登録があれば、普通の構築で読み直されて印が外れるか、読めなければ `Unavailable` として `"Unread"` に出る。登録が無く、状態の Status が `OK` のまま残っているものは、普通の構築の後も出ない。行が 0 件で読めた adapter も、cache のファイルを後で消すと印が残る (読み直せば戻る)。状態に記録が無く、cache のファイルだけで見つかった登録の無い adapter は、`TheKGStatus[]` にも構築の結果の `"Adapters"` にも名前が出ない (`"Incomplete"` だけが出る。名前は `"GiveUp"` の結果の `"GivenUp"` で分かる)。置き場のファイルが失われて、ある adapter が在ったことの記録 (状態と cache の 2 つのファイル) が何も残っていないときは、その adapter を一度も読めたことの無いものと区別できない (置き場を丸ごと消して作り直すのと同じ)。強制終了でロックが残ると、最長 15 分 `Busy` になる (pid の生死は見ない)。

語彙索引は `TheKGBuild` では作らない (11.2)。

### 10.4 WXF の中身 (保管とエンジンの取り決め)

```wl
<|"Version" -> 1, "Tier", "N", "M", "ContentKey", "TextKey",
  "Ids" -> {…} (* 行 1..N = ノード、N+1..N+M = 超辺 *), "Ix" -> <|Id -> 行|>, "Alias" -> <|別名 -> Id|>,
  "Codes" -> <|"Kind", "Type", "Role", "Layer", "Basis", "Status", "Adapter", "Home" -> {名前…}|> (* 列の値は 1 始まりの番号 *),
  "Node" -> <|"Kind", "Home", "Adapter", "PL", "Date" (AbsoluteTime か 0.), "Label", "Tags", "Ref", "Surface"|>,
  "Edge" -> <|"Type", "Directed", "Layer", "Basis", "Status", "PL", "SummaryPL", "Weight", "T0", "T1", "Size",
              "Label", "Summary", "Tags", "Key", "Provenance", "Surface"|>,
  "Inc"  -> <|"Edge" (1..M), "Member" (行番号 1..N+M), "Role", "Dir" (0 none / 1 tail / 2 head), "Pos", "Up", "Down"|>,
  "H"  -> SparseArray[(N+M) × M] (* [要素の行, 超辺の列] = Up。入れ子は行が N を超える *),
  "Bt", "Bh" -> SparseArray[(N+M) × M] (* tail / head の 0/1。無向の超辺は両方 *),
  "ByType", "ByRole", "ByKind" -> <|名前 -> {番号…}|>, "Text" -> {行ごとの検索用の文 = Label + Text + Tags}|>
```

- `ContentKey` = `Ids`・`Node`・`Edge`・`Inc` を `BinarySerialize` した SHA256 の 16 桁。`TextKey` = `Ids`・`Text`・`Surface` の同じもの。エンジンの行列と π₀ は `{Tier, ContentKey}`、語彙索引は `{Tier, TextKey}` を鍵にする。
- `BuiltAtUTC`・`Seconds`・stamp は WXF と manifest に入れない。`manifest-<段>.json` = `{Tier, N, M, ContentKey, TextKey, ByAdapter {名前: {Nodes, Edges}}, Log {Events, Duplicates, BadLines, Unknown, ConflictFiles}, Lost (l だけ)}`。数はその段のものだけ。
- 組み立ては純関数 `SourceVault`TheKGPrivate`iTKGAssemble[nodes, edges, tier]` (行の列 → 上の連想。ファイルに触らない) に切り出す。エンジンの試験の作り物はこの関数で作る。

### 10.5 どこで走らせるか

- `TheKGBuild` は同期の関数。Dynamic・ScheduledTask・tick からは呼ばない。
- **既定は別プロセス**: View の [構築] が呼ぶ `TheKGBuildAsync[opts]` は、`ClaudeCode`ClaudeSubmitMailJob[HoldComplete[TheKGBuild[…]; TheKGLexicalBuild["Tier" -> All]], "Label" -> …, "OnDone" -> HoldComplete[終わりの印と描き直し]]` (cc.wl:7678-7693 [確]。別の wolframscript で評価してすぐ戻る。メールの要約のジョブと合わせて同時に 1 本) を弱結合で使い、`<|"Status" -> "Submitted", "JobID"|>` を返す。使えない (未読込・`"NoSeat"`・`"AlreadyRunning"`) なら `<|"Status" -> "Unavailable", "Reason"|>` で、View は [この場で構築 (数分ふさがる)] (Queued) を出す。前に始めた構築がまだ動いているときは、View は「前に始めた構築がまだ動いている」と 1 行出す。構築が終わると「構築が終わった。[更新] で読み直す。」と太字で出る (自動では読み直さない。終わりの知らせは別の仕事の tick の中で来るので、印を変えて描き直しを頼むだけにし、core を呼ばない。12-28)。未構築の View の本文は、構築が動いている間は「the KG を別のプロセスで構築している。終わると、ここに知らせが出る。」に替わって [構築] が出ず、終わってから [更新] までは、未構築の文・[構築]・「読めていない出どころ」を出さない (見出しと終わりの 1 行が残る)。終わりの知らせは、「別のプロセスで構築を始めた」の 1 行も消す (12-29: 実機で、終わった後も古い文が残り、構築中に見えた)。`TheKGBuildAsync` のオプションは `"Adapters"`・`"Slow"`・`"Force"` だけ (`"AdapterOptions"` は受けない: 値が、子のプロセスで所有者として評価される式に入るため。12-28)。子に渡す式は View の構築の手順 (Build → LexicalBuild) の 1 つだけで、控えにパス・題・検索語を入れない。`"Busy"` は自分が始めた構築が動いているときだけで、ほかの別プロセスの仕事 (メールの要約など) が動いているときは `Unavailable` / `AlreadyRunning`。子に渡す手順の戻り値は `<|"Status", "Lexical", "Incomplete", "Failed", "Batch"|>` で (`"Batch"` は `<|"Processed" -> 0, "RemainingPending" -> 0|>` の決まった値。View は読まない。無いと、子の台本が終わりの記録を JSON にできず、0 バイトのファイルを残す。12-29)、子の `MemoryOnly` (置き場に書けなかった) は失敗に数える。`SourceVault.wl` は 12-28 から View まで読み込むので、子のプロセスも View の関数を持つ (それより前は構築されず、状態の表に「終わったが、the KG は新しくなっていない」と出た)。子のプロセスで実際に構築が走ることは、12-29 に所有者の実機で確かめた (本物のデータでの初めての構築。約 1 分半で、出どころの読み・projection・語彙索引まで終わった。段 `l` は約 3.8 万のノードと約 5,800 の辺、段 `c` は約 8,000 のノードと約 5,600 の辺。時間のかかる読み (`"Slow" -> True`) と OOPS は入っていない)。子のプロセスは主体が束縛されないので、直接の評価として走る (だから子に渡すオプションを 3 つに絞り、`"GiveUp"` は渡さない)。
- 別プロセスで読めない出どころは主カーネルで集める: `oops` (状態が主カーネルのメモリにしか無い) は View の [OOPS を集める] (Queued) が `TheKGBuild["Adapters" -> {"oops"}]` を呼ぶ。子のプロセスで `$onWork` が定義されるかは [未] (無ければ `onwork` も同じく [作業ノートを集める])。`mail` の集合は [遅い構築] (`"Slow" -> True`、別プロセス)。

### 10.6 軽い作り直し (足した辺を一覧に出す)

`TheKGBuild["Adapters" -> None]` は adapter を 1 つも読まず、cache と関係ログから組み立て直す (数秒 [推])。`TheKGStatus[]` の `"LogNewer"` (関係ログの {名前, 大きさ} が組み立てたときと違う) が True なら、View の [更新] は先にこれを Queued の中で走らせる。

### 10.7 非干渉 (試験で確かめる不変条件)

段 `l` にだけ入るノード・超辺・イベントを足しても、段 `c` の `proj`・`lex`・`cache` の WXF はバイト一致、`manifest-c.json` は全項目が一致し、エンジンの結果は `===` で同じ。PL を 0.3 → 0.6 に上げたノードは、作り直した後の段 `c` のどのファイルにも Id・件数が無い。

例外が 1 つある (12-27): 段 `l` の行が、段 `c` に既にある対象の PL を 0.5 以上に上げるとき (10.1)、その対象は段 `c` から消える。結果は、はじめから無かったときと同じになる。`TheKGStatus[]` の `"Generation"` は所有者の直接の評価にだけ返す (段 `l` だけが変わった構築でも増えるため)。同じ理由で、adapter ごとの時刻と秒数 (`TheKGAdapters[]`・`TheKGStatus[]`・`TheKGSelfCheck[]` の `"ReadAtUTC"`・`"Seconds"`・`"LoadSeconds"`) も所有者の直接の評価にだけ返し、ほかは `Missing["NotShown"]` (12-28)。`"BuiltAtUTC"` はどの構築でも変わるので出す。

## 11. 検索と伝播

共通のオプション (エンジンの core 関数): `"Tier" -> "c"`、`"MaxPL" -> Automatic`、`"Projection" -> Automatic` (連想を渡すと保管を読まない。試験用)、`"TimeBudget" -> 1.0` (秒。超えたら 候補 → BM25 → グラフ の順に省き `"Truncated" -> True`)。projection が `Missing[…]` なら `"Status" -> "NoProjection"` と `"Reason"`。検索語と種は、キャッシュにもログにも残さない。

### 11.1 種 (`TheKGSeeds[focus | refs, opts]`)

項目は `<|"Ref" -> Id | <|"Scheme", "Value"|>, "Weight", "Role" -> "Front"|"Open"|"Selection", "Group" -> "w1", "Text" (任意)|>` (焦点の `"Seeds"`、15.1) か Id。

1. 項目ごとに `TheKGId` で Id にする。`Ix` に無い Id と S 層の超辺は落とす。解決先は超辺でもよい。
2. **グループは `"Group"` ごとに 1 つ** (窓 1 つから出た複数の参照は 1 グループ。同じ Id は 1 回)。グループの重みは項目の重みの最大。1 つでも解決できたグループは Basis `Deterministic`。
3. 1 つも解決できず `"Text"` があるグループは、キーワード化 (11.2) して BM25 の上位 5 を種にする (Basis `Implicit`、重み × 0.5、中は点に比例)。`"Text"` も無ければ `"Unresolved"` に数える。
4. `"Query" -> q` は BM25 の上位 8 を 1 グループにする (Basis `Query`、重み 1.0)。

戻り値: `<|"Tier", "Empty", "Unresolved", "PrivacyLevel", "Groups" -> {<|"Group", "Role", "Weight", "Basis", "Seeds" -> {<|"Id", "Row", "W"|>…} (W の和は 1)|>…}|>`。グループが無ければ `"Empty" -> True` (PPR を回さない)。履歴・時刻の減衰・Session は使わない (P3)。

### 11.2 語彙索引 (`TheKGLexicalBuild[opts]`・`TheKGLexicalRank[query, opts]`)

- 語の切り方と式は既存の日本語 n-gram BM25 と同じ: `SourceVaultNormalizeSearchText`・`SourceVaultSearchTerms` (lexical.wl:294-295 [確]。戻りは `<|"token", "unigram", "bigram"|>`、:96-106 [確])、k1 = 1.2・b = 0.75、流れの重み token 1.0・unigram 0.35・bigram 0.65 (:60-62 [確])。
- **索引は自前の疎行列で持つ** (既存の `SourceVaultBuildLexicalStats`、lexical.wl:192-219 は文書ごとの連想を持ち、5.5 万文書では重い [推])。`<|"Tier", "TextKey", "Rows" -> {projection の行番号…}, "Vocab" -> <|"t:語" | "u:字" | "b:2 字" -> 列|>, "W" -> SparseArray[文書 × 語]|>`。`W[d, t]` = 流れの重み × idf(t) × tf(k1+1)/(tf + k1(1 − b + b·dl/avgdl))、idf = Log[1 + (n − df + 0.5)/(df + 0.5)] (dl・avgdl・df は流れごと)。unigram はひらがなを入れない。
- 文書: ノードは全部、超辺は文 (Label・Summary) があるもの。文 = `Text[[行]]` と `Surface` を 400 字で切ったもの。段ごとに独立に作る。
- 順位: 問い合わせを同じ関数で語にし (ひらがな 1 字の語は捨てる)、`W` の該当の列の和。`Max[2.0, 0.4 × 最高点]` 未満は捨てる (crosslink.wl:259-267 [審] と同じ決まり)。戻りは `{<|"Id", "Row", "Score"|>…}`、索引が無ければ `<|"Status" -> "NoLexicalIndex", "Hint"|>`。キーワード化 (暗黙の問い合わせだけ) は、漢字 2 字以上・カタカナ 3 字以上・英数 3 字以上の連なりを長い順に 12 個まで (チャット欄の質問は、別の取り出しを使う。18.2)。
- 置き場 `<local>/lex/<段>.wxf`。構築は別プロセスの構築の続き (10.5)。`TextKey` が違う・無いとき、文書数が `$TheKGLexicalInlineMax` (5000) 以下ならその場で作り、超えるなら `"NoLexicalIndex"` を返して関連の束はグラフの経路だけで続ける。
- `"MaxPL"` を超える要約を持つ超辺は、札があれば札とタグだけの文書として索引に残る (札が無ければ文書でなくなる)。索引を作り直しても、段の索引から切り出しても同じ結果になる (12-27)。

### 11.3 行列 (`TheKGWalkMatrix[proj, opts]`。純関数)

`Inc` の 1 行 (超辺 e、要素 v、役割 ρ) について `A[v, e] = ω(e)·Up(型, ρ)·行の Up`、`A[e, v] = Down(型, ρ)·行の Down`、`ω(e) = w(型)·Weight(e)·|e|^(−0.5)`。`P = D⁻¹A` (行の和で割る)。入れ子の要素も同じ (N+M) 正方の行列に入る。入れない超辺 (`"Skipped"`): 層が S、`Status` が `Accepted` でない、`|e| > 500`。戻り値: `<|"N", "M", "PT" (P の転置), "Dangling" (行の和が 0 の行), "Skipped", "Params", "Tier", "ContentKey"|>`。オプション: `"TypeWeights"`・`"RoleWeights" -> Automatic`、`"SizeExponent" -> 0.5`、`"MaxEdgeSize" -> 500`。

### 11.4 PPR と lift (`TheKGPPR[matrix, s, opts]`・`TheKGLift[x, pi0]`。純関数)

```wl
iTKEPPR[pt_, dang_, s_ (* (N+M) × G、列の和 1 *), r_, maxIt_, tol_] := Module[{x = s, xn},
  Do[xn = r s + (1 - r) (pt . x + s . DiagonalMatrix[Total[x[[dang]], {1}]]);
     If[Total[Abs[xn - x], 2] < tol, x = xn; Break[]]; x = xn, {maxIt}]; x];
```

- `"Restart"` r = 0.25 (関連) / 0.4 (現在地)、`"MaxIterations" -> 40`、`"Tolerance" -> 1.*^-6`。質量は保存し、行き先の無い行の質量は種へ戻す。
- グループごとの列 x_g を同時に求める。OR = Σ w_g x_g / Σ w_g、「g を抜いた OR」、AND (12.5) は線形結合で作る。P1 は毎回反復する (作り置きは P4)。
- lift = x/(π₀ + κ)。π₀ は全ノード一様の種での PPR (同じ r)、κ = 1/(N+M)。点数は `x·Log[1 + lift]`。ノードと超辺は別々に並べる。外した大きな超辺の質量は要素の x の和で代用する (現在地の領域にだけ使う)。

### 11.5 重みの初期値 (`$TheKGTypeWeights`・`$TheKGRoleWeights`。書いていない役割は 1。値は hold-out (P3) で直す)

`w` (括弧は 1 でない Up = 要素 → 超辺、Down = 超辺 → 要素): Prerequisite・LeadsTo 0.6 (Up: to 0.7、Down: from 0.7)、Derives 0.8・Motivates 0.7 (Up: to 0.8、Down: from 0.8)、Contains 1.0 (Up: from 0.6、Down: to 0.6)、Cites 0.7 (Up: cited 0.8、Down: citing 0.8)、Precedes・RelatedTo 0.4、Supports・Explains 0.9、Contrasts 0.6、Graph 0.3 (Down: root 2)、Thread 0.9 (Down: first 2)、Project 0.9、Section 0.8、Subgraph 0.7、Series 0.7、Business 0.5、Topic 0.6、SameConcept 1.0、DiscussedIn 0.9、Collection 1.0、Session 0.2 (Down: front 2。P3)。

## 12. 関連の一覧と「つなぐもの」

### 12.1 束と行 (`TheKGRelated[seeds, opts]`。`TheKGSearch[query, opts]` は種なしの同じ束。`Bridges` も同じ行)

```wl
<|"Status" -> "OK"|"NoSeeds"|"Weak"|"NoProjection", "Hits" -> {行…}, "Linked" -> {行…}, "Suggested" -> {行…},
  "Sections" -> {"Slide", …} (* 区分を prior の大きい順に *), "Unread" -> {<|"Adapter", "Reason"|>…}, "Truncated" -> False, "PrivacyLevel" -> 0.85|>
(* 行 *)
<|"Kind", "Class", "Id", "Title", "Date", "PrivacyLevel", "Score", "Lift", "Layer" -> "D"|"O"|"S", "Basis",
  "SeedBasis" -> "Deterministic"|"Implicit"|"Query", "Direct" -> True|False, "Via" -> {"Graph", "BM25"}, "Why" -> "本文を含まない 1 行",
  "Path" -> {<|"Id", "Label", "Type"|>…} (* ノードと超辺の交互、4 歩まで *),
  "CandidateKey", "CandidateType", "Members" (* Suggested だけ *)|>
```

オプション: `"Query" -> None`、`"Classes" -> All`、`"PerClass" -> {6, 5}` (Linked・Suggested)、`"Restart" -> 0.25`、`"LiftMin" -> 3.`。

### 12.2 手順

1. 種 (11.1)。種も文も無ければ `"NoSeeds"`。
2. `"Hits"`: `"Query"` があるとき BM25 の上位 20。**種になった行も除かない**。
3. グラフの経路: D・O の行列でグループごとの PPR。Basis `Deterministic` のグループだけの OR から、ノードと「行にする型の超辺」(Graph・Topic・Thread・Series・Collection) を点数の上位 200、`lift < LiftMin` は捨てる → **`"Linked"`** (種と超辺を共有していれば `"Direct" -> True`)。直接リンク済みの相手もここに出す。
4. `Implicit`・`Query` のグループだけから届いた行は `"Linked"` に入れず、`"SeedBasis"` を付けて `"Suggested"` に回す (根拠は「題の語の一致から」「検索の当たりから」)。題の語だけで見つけた種 (`Implicit`) は、珍しい語を共有していることを確かめられるときだけ使う。`TheKGSeeds` の戻り値には語が無いので、それを `TheKGRelated` に渡したときは `Implicit` のグループを使わない (12-27)。
5. BM25 の経路 (種の `"Text"` と `"Query"` で上位 30。弱い一致は捨てる) と、候補の経路 (種のノードを対象に既定の生成器、14.1) → `"Suggested"`。
6. **段 `c` では `"Suggested"` を必ず空にする** (候補の生成と採否は段 `l` だけ)。
7. 除く: 種そのもの (Hits 以外)。Basis `Deterministic` の種と同じ文書のもの (= 同じ Graph・Project・Thread の D 層の超辺を共有する、または同じノート)。隠した組。`"Suggested"` からは 14.2 の関所で落ちるもの全部。
8. 融合: `Σ 重み/(60 + 順位)` (グラフ 2、BM25 1、生成器 1。`iSVRRFFuse`、searchindex.wl:1508 [審] と同じ式を自前で持つ)。
9. 区分ごとの枠: `"PerClass"` を基準に、prior ≥ 1.3 で +1、≤ 0.7 で半分。同じスレッド 2 件・同じグラフ 3 件まで。全体の行数を切るのは View (60 行。切ったら印を出す)。
10. 根拠と経路: 行 v から `x(e)·Down(e→v)` が最大の超辺 e、次に e の要素で `x(u)·ω(e)·Up(u→e)` が最大の u、と種に着くまで戻る (4 歩まで)。`"Why"` は最後の超辺の型の定型文。
11. 全部が空なら `"Weak"`。`"Unread"` は `TheKGStatus[]` のものをそのまま載せる。

### 12.3 区分 (Class) と prior

`$TheKGKindClass`: **Slide** = `Deck`・Home が slideproject の `Notebook`・`KGNode`・`KGBackground`・超辺 `Graph`・`Subgraph`・`Section`・`Project`。**Paper** = `Source`・`EagleItem`・`PaperNotebook`。**Notebook** = Home が onwork の `Notebook`・`ComputeNotebook`。**Mail** = `Mail`・Home が mail の `Thread`・`Series`・`Business`。**Discussion** = `OOPSMail`・`Topic`・Home が oops の `Thread`。**Set** = ほかの超辺。

`$TheKGClassPrior` (行 = 手前の種の区分。複数・不明は全部 1。値は 25-10):

| 手前 | Slide | Paper | Notebook | Mail | Discussion |
|---|---|---|---|---|---|
| Paper | 1.5 | 1.0 | 1.0 | 0.7 | 0.8 |
| Mail | 1.3 | 1.0 | 1.0 | 0.6 | 1.5 |
| Slide | 1.0 | 1.5 | 1.2 | 0.8 | 1.2 |
| Notebook | 1.2 | 1.2 | 0.8 | 0.8 | 1.0 |
| Discussion | 1.3 | 1.0 | 1.0 | 1.0 | 0.6 |

### 12.4 集合 (`TheKGSets[seeds, opts]`)

Basis `Deterministic` の種を要素に持つ超辺 (D・O 層) を、質量 の順に `"Limit" -> 8` 件。行: `<|"Id", "Type", "Label", "Tags", "Summary", "SummaryPL", "T0", "T1", "Size", "Status", "Layer", "PrivacyLevel", "Mass"|>`。`T0`・`T1` は、時差つきならこのカーネルの時間帯の時刻に直して返す (12-30、18.6。保管の `TheKGEdge` の `T0`・`T1` は元の文字列のまま)。1 件の詳細は保管の `TheKGEdge[id, "MemberLimit" -> 50, "MemberOffset" -> 0]` (要素の行に `Label`・`Kind`・`Role`)。

### 12.5 つなぐもの (`TheKGBridges[seeds, opts]`。P2)

Basis `Deterministic` のグループが 2 つ以上のとき、`and(i) = (Π_g x_g(i)/Max[x_g])^(1/G)·Log[1 + Min_g lift_g(i)]` を、全グループで `lift_g ≥ 2` の行について並べる (種と、種と同じ文書のものは除く)。戻り値: `<|"Status" -> "OK"|"NeedTwoGroups"|"Weak", "Rows" (行に "Groups" -> <|g -> lift_g|>), "Pairs" (D・O の超辺を共有していない種の組)|>`。`"Limit" -> 10`。

## 13. 現在地 (`TheKGWhere[seeds, opts]`)

```wl
<|"Status" -> "OK"|"NoSeeds"|"NoProjection"|"Refused", "Tier", "Certainty" -> "Sure"|"Roughly"|"Unknown",
  "Measures" -> <|"Concentration", "Stability", "DeterministicShare", "Margin", "TopLift"|>,
  "Regions" -> {<|"Type", "Id", "Label", "Mass", "Lift", "Size"|>…} (* 上位 8 *), "TopByType" -> <|"Graph" -> <|…|>, …|>,
  "Alternatives" -> {…3 件まで}, "Descent" -> {<|"Id", "Type", "Label", "Share"|>…}, "Point" -> <|"Id", "Label"|> | None,
  "Reason" -> {"1 行"…}, "Seeds" -> {<|"Group", "Basis", "Weight", "Top"|>…}, "PrivacyLevel", "ContentKey"|>
```

- 領域: 超辺を `x·Log[1 + lift]` で上位 8 (`lift ≥ LiftMin`)。`"TopByType"` は型ごとの 1 位、`"Alternatives"` は 1 位と同じ型の 2〜4 位。
- 降下 (`TheKGDescend`): `mass(e)` = e の葉のノードの x の和。1 位の入れ物から、要素である超辺のうち最大の子が `mass(子)/mass(親) ≥ 0.6` (`"Ratio"`) の間だけ降りる。最後の集合で 1 つのノードが 6 割以上なら `"Point"`。
- 確からしさの量: c1 集中度 = 1 位の入れ物の `mass` ÷ 全ノードの x の和。c3 安定度 = グループを 1 つ抜いた OR と元の OR の、上位 20 ノードの Jaccard の平均 (グループが 1 つなら 決定的 = 1、暗黙 = 0.5)。d = Basis `Deterministic` のグループの重みの割合。
- 3 段: **確か** = c1 ≥ 0.5 かつ c3 ≥ 0.6 かつ d ≥ 0.5。**だいたい** = (c1 ≥ 0.5 または c3 ≥ 0.6) かつ 1 位の lift ≥ LiftMin。**不明** = それ以外・種なし。不明のときは `"Regions"`・`"Alternatives"`・`"Descent"`・`"TopByType"` を空、`"Point" -> None` にし、`"Measures"` と `"Reason"` (なぜ不明か) は埋める。理由は、上位の種と 1 位の領域までの経路 (12.2 の 10) の文で、空にしない。
- 訂正: `"Exclude" -> {Id…}` の領域を外して計算し直すだけ。**保存しない・重みの学習に使わない・`Decide` に渡さない**。
- 権限: `iTKGDirectQ` の主体だけに返す (ほかは `"Status" -> "Refused"`、`"Reason" -> "OwnerDirectOnly"` と次の手)。出口の PL は 1.0。どの LLM のプロンプトにも入れない。

## 14. 候補 (S 層) と所有者の採否

### 14.1 候補 (`TheKGCandidates[target, opts]`)

```wl
<|"CandidateKey" -> "16 桁", "Type" -> "SameConcept", "Members" -> {<|"Id", "Role", "Label", "Kind", "Home"|>…}, "Layer" -> "S",
  "Basis" -> "Lexical", "Generator" -> "SameLabel", "Score" -> 0.27 (* 0.3 で頭打ち *),
  "Evidence" -> <|"Kind", "Text" -> "ラベルが同じ:「…」", "Terms"|>, "PrivacyLevel"|>
```

target は種か Id の列 (1 回 50 まで)。段 `l` だけ (段 `c` では `{}`)。オプション: `"Generators" -> Automatic`、`"PerPartnerClass" -> 8`、`"PerPartner" -> 20`、`"Limit" -> 30`、`"MutualK" -> 8`。生成器は `TheKGRegisterCandidateGenerator[name, <|"Fn", "Type", "Basis", "Default", "Tiers"|>]` で足す (`Fn[<|"Projection", "Matrix" (D・O だけ), "Targets", "Lexical", "Limit"|>]` が候補の列を返す)。**登録できるのは所有者の直接の評価 (`iTKGDirectQ`) だけ**で、ほかは `OwnerCode` も含めて `Refused` / `OwnerOnly` (生成器は、所有者の呼び出しの中で段 `l` の projection を受け取って動くコードなので。12-27)。組み込みの 3 つの名前は取れない。所有者が自分で登録した生成器は `"Default" -> True` にできる (25-22)。

| 生成器 | 型 | やること | 段階 |
|---|---|---|---|
| SameLabel | SameConcept | `KGNode` の Label と `Surface` を Canon (NFKC・小文字・空白と長音と中黒の統一) して辞書を段ごとに 1 回作り、グラフの違う同じ鍵を対にする。2 字未満・汎用のラベル (`$TheKGGenericLabels`: 背景・手法・結果 など)・相手が 12 を超える鍵は飛ばす | P1 |
| Projected | 元の型 | projection にある S 層・`Proposed` の超辺 (BackgroundRef・自動で入った系列の型) で対象を要素に持つもの。**1 歩だけ** | P1 |
| TopicMention | DiscussedIn | `Topic` の表記 (Label と `Surface`。2 字以上) が対象の文に部分文字列で現れるか。対象 1 つにつき全表記を 1 回なめるだけ。文書数の 2% を超えて当たる表記は飛ばす | P1 |

### 14.2 共通の関所 (この順。閾値でなく構造で落とす)

1. 要素がすべて段 `l` にある。S 層の超辺を要素・根拠にしていない。Key を `TheKGEdgeKey[type, members]` で付ける (役割を 5.3 の表にそろえてから)。
2. 既に結ばれている組を落とす: 同じ文書 (12.2 の 7)。D・O の超辺を共有する (`H` の行の積)。同じ Key が `TheKGDecisions[]` で Accept・Reject・Hide (Defer は 180 日まで)。
3. **決定的なリンクのある対象は、ほかの対象の候補にも出さない**: 区分の違う候補 (a, b) で、a が b の区分の相手と要素 2 個の D・O の超辺を 1 本でも持つ、または b が a の区分の相手と持つなら落とす (`H`・`Edge.Size`・`ByKind` で引く)。同じ区分どうしの `SameConcept` は、a が b のグラフのノードと既に D・O の `SameConcept` を持つなら落とす。`Topic` に入っている OOPS のメールには、ほかの Topic の `DiscussedIn` を出さない。例外は `$TheKGNonExclusive` (`{区分, 区分, 型}` の列。既定は空。25-6)。
4. `$TheKGNotebookLinks` が False のときは、Notebook ↔ Mail・Paper・Slide の組の候補と BM25 の候補を出さない。
5. Lexical の候補は、df が 5% 以下の語か表記を 1 つ以上共有していること。
6. 相互 top-k: a から見て b が上位 8、かつ b から見て a が上位 8 (逆向きを計算できない生成器は通す)。
7. ハブ: `点 × (1 + この回に b を指す候補の数)^(−0.5)`。b ごと 20、(対象, 相手の区分) ごと 8、1 回 30 で切る。点は 0.3 で頭打ち。

時間の予算 (`"TimeBudget"`) を使い切ったら、まだ関所を通していない候補は出さない (それまでに 1〜4 を通った候補は 5〜7 を経て出す)。関所を通っていない候補が外に出ることはない (12-27)。`TheKGCandidates` は候補の列しか返さないので、時間切れで打ち切ったことは呼び手に分からない [未。戻り値の形は変えていない]。

### 14.3 採否 (`TheKGCandidateDecide[x, decision, opts]`。View が呼ぶ入口はこれ 1 つ)

- x = 候補 / Suggested の行 (`CandidateKey`・`CandidateType`・`Members` を持つ) / `<|"Id", "Front"|>` (行と手前の種 1 つ。「隠す」用)。decision = `"Accept"`・`"Reject"`・`"Defer"`・`"Hide"`・`"Clear"`。オプション `"Reason" -> None` (`Unrelated`・`SimilarOnly`・`WrongType`・`Duplicate`)、`"Type" -> Automatic`。
- 関所に通し直してから、保管の `TheKGDecide[<|"Type", "Members", "Basis", "Score", "Suggester"|>, decision, "Reason" -> …]` を呼ぶ。戻りは保管の戻り値に `"Undo" -> <|"Type", "Members"|>` を足したもの (View の [取り消す] が `"Clear"` で呼ぶ)。保管が無ければ `Failure["TheKGStoreMissing"]`。
- `"Accept"` → O 層の超辺。`"Defer"` → 180 日は出さない。`"Hide"` → 型 `Hidden`・要素 {手前の種 1 つ, 行} の決定 (**開いているほかの窓・選択は記録しない**)。辺は作らず、その組を関連の束から除く。

## 15. フォーカスの観測と Session

### 15.1 観測 (P2。押したときだけ)

`iTKVObserve[]` は Queued のボタンの中だけで呼ぶ。読むのは窓の属性だけで、セルの本文は読まない。

```wl
Focus = <|"Status" -> "OK", "At", "FrontBasis" -> "Input" | "Topmost" | "Latched" | "None", "Front" -> Win | None, "Open" -> {Win…}, "Skipped" -> 2, "OpenHash" -> "16 桁",
  "Seeds" -> {<|"Ref" -> <|"Scheme", "Value"|>, "Weight" -> 1., "Role" -> "Front", "Group" -> "w1", "Text" -> "窓の題名"|>,
              <|…, "Weight" -> 0.3, "Role" -> "Open", "Group" -> "w2"|>, …}|>
```

- 失敗は `<|"Status" -> "NoFrontEnd" | "Busy" | "NoNotebook"|>`。時限の処理の中から呼ばれ、かつ `Stack[]` に `MathLink`CallFrontEnd` があれば `"Busy"` (cc.wl の `iClaudeFETalkingQ` [審] と同じ `Stack[]` の判定に、「時限の処理の中か」= `$CurrentTask` が `TaskObject` か、`$ScheduledTask` が `ScheduledTaskObject` か、を足したもの)。Queued のボタンと主評価からの観測は、この判定では断らない (12-29: 実機では、Queued のボタンの処理の中でも `Stack[]` に `MathLink`CallFrontEnd` が入っていて、`Stack[]` だけで判定していた版は、[更新] と段の切り替えの 2 回とも `"Busy"` を返して手前のノートを読めなかった。21。直した版を読み込み直した後は、実機の [更新] で観測が通った: 12-29 に 1 回押して確かめた)。窓は `Notebooks[]` の先頭 40 枚まで。
- 窓 → 参照 (`TheKGFocusResolve[win]`。純関数): 保存済みのノート・デッキ・翻訳ノート・計算ノートは `Path`。題名が `"Mail: " <> recordId` (maildb.wl:1671 [審]) なら `MailRecordId`、`"oops: " <> counter` (knowledgehome.wl:487 [審]) なら `OOPSCounter`。印 `{"SourceVault", "TheKGRef"}` (`<|"Scheme", "Value"|>`) があればそれ。件名・ラベルだけの題名からは推定しない。未保存のノートと、上限 (40 枚) を超えて読まなかった窓は `"Skipped"` に数える。the KG の窓 (印 `{"SourceVault", "TheKG"}`) とパレットは外す。見えない窓 (`Visible -> False`。`Missing["Hidden"]`) と FE のメッセージの窓 (保存先が無く、FE が自動で付けた題が「メッセージ」か「Messages」の窓。`Missing["System"]`。Wolfram が入れたファイルの窓 (ヘルプなど) にも同じ値を返す。ほかの言語の FE では見分けない。未保存のふつうのノートは外さない) も、手前のノートにも種にもしない (12-28。窓の属性に `"Visible"`・`"AutoTitle"` を足した。この 2 つは `"Skipped"` に数えない)。
- 印の読み書きは `NBAccess`NBGetTaggingRule[nb, path]`・`NBSetTaggingRule` (NBA.wl:5001・:5010 [確]) を使う (TaggingRules の直読みは policy lint の SEP-ATTR で Error、NBAccess_policylint.wl:76 [確])。`Notebooks[]`・`NotebookFileName`・窓の題名・`WindowFrame` の読みに lint がどう掛かるかは [未]。Error なら NBAccess に公開の口を足す (25-8)。
- `"Text"` は窓の題名だけ (メモリだけ・記録しない)。手前のノートの決め方 (12-28 に改めた): 入力先 (`InputNotebook[]`) が普通の窓ならそれ (`"Input"`)。the KG の窓やパレットなら、窓の並び (`Notebooks[]`) で一番手前の普通の窓 (`"Topmost"`。普通の窓 = 参照が取れる窓か、保存できる未保存の窓。未保存でも飛ばさないが、保存できない一覧の窓は飛ばす)。並びから決められないときだけ、直前に覚えたノート (`"Latched"`) を使う (型は cc.wl:36804-36814 [審])。覚えたノートも、閉じたか見えなくなっていれば使わない (入力先を戻す所と式を挿す所も、その時点で開いていて見えている窓だけを相手にする。12-28)。前の案 (覚えたノートを先に採る) では、別のノートへ移ってから [更新] を押しても前のノートを手前のまま使い続けた。`Notebooks[]` が手前の順に並ぶことは、所有者の実機で確かめる [未]。12-29 に分かったこと: 公式の文書 (ref/Notebooks) に並びの順の決まりは無い。この機械の隠れた FE では、作った順 (新しいものが先) に並び、`SetSelectedNotebook` で選ぶ窓を替えても変わらなかった (見える FE でも同じかは見ていない)。実機では、保存したノートを手前にした回 (18:05) に、そのノートが手前になった。所有者には「本文をクリックしてから [更新]」を頼んだが、所有者のカーネルはその直前 (18:04:38。プロセスの起動時刻) に起動し直されていて、そのノートから View を開き直した回だった可能性がある (どちらだったかは聞いていない。どの枝 = `"Input"` か `"Topmost"` で決まったかも見ていない)。ほかのノートを手前にしていた後で手前が替わることは、18:57 に実機で確かめた: 未保存のノートで View を読み込み直して [更新] → 見出しはその窓の名前、続けて保存したノートを手前にして [更新] (頼んだ手順は「本文をクリックしてから」) → 見出しはそのノートの題に替わった (カーネルは 18:04:38 から同じプロセス)。どの枝 (`"Input"` か `"Topmost"`) で決まったかは、この回も見ていない。その前の回は、開いて見えていた保存済みのノートでなく、未保存のノートが手前になった: 直前に触っていたのが未保存のノートだったと見ている (見立て)。「手前」は、見えている位置でなく、最後に触ったノートで決まる。
- デッキは `Path` だけで種にする。**`SlideGraphSpec[nb]` は呼ばない** (セルの数だけ FE と往復し本文を読む、SW.wl:12979-12980・:3029 [審])。選択セルの `KGNode:<id>` は P2 の後半 (`NBAccess`NBSelectedCellIndices`、NBA.wl:2078 [確] と、CellTags を読む NBAccess の口 [未])。
- `TheKGFocus[opts]` (式で呼ぶ口) はパスを含むので PL 1.0 で返し、`iTKGDirectQ` の主体だけに返す。

### 15.2 追従・記録・Session (P3。既定は切)

- 追従: `ClaudeCode`ClaudeRegisterPollingTick["thekg-follow", fn, "DueFn" -> …, "UsesFE" -> True]` (cc.wl:8059 [確]) に 5 秒おきで登録する。tick は冒頭で `Stack[]` を見て観測し、焦点の鍵が 2 回続けて変わっていたら「焦点が変わった [更新]」を出すだけ。**tick から core を呼ばない**。
- 記録: `SourceVaultCognitionAppendEvent[<|"SubjectRef", "OccurredAtUTC", …|>]` (cognition.wl:274-290 [確]。行単位で暗号化して追記する専用 API) だけで書く。**平文の代替は作らない** (Failure なら記録しない)。入れるのは Id・種類・時刻・`OpenHash`・数だけ。90 日で消す。
- Session: 区切った時間帯 (10 分以上・対象 2 つ以上) を候補として出すだけで、**自動では関係ログに書かない**。所有者が採ったものだけ O 層の `Session` (Id `sv://relation/<Key16>`、PL = max(要素, 0.85)、段 `l`) になる。採用のボタンの横に「同期するログに入る」と出す。

## 16. 補助 View (`TheKGAssistView[opts]`。P2)

### 16.1 決まり

- View の状態は `$iTKVStore[viewId]` 1 つ + 描き直しの合図 `$iTKVDraw` 1 つ。Dynamic は `Dynamic[$iTKVDraw; iTKVBody[vid], TrackedSymbols :> {$iTKVDraw}, DynamicEvaluationTimeout -> 30]` の 1 個で、状態から式を組むだけ (同期の Dynamic。既存の型、nbindex.wl:1158 [確])。状態に無ければ計算せずボタンを出す。状態は 8 個まで、メモリだけ。Dynamic はもう 1 個、検索欄の値 (代入だけ) にある。検索欄は本体の Dynamic の外 (窓の一番上) に置く (描き直しで、入力の途中の欄が作り直されないため)。チャットのファイルが読み込まれているときは、チャット欄の値 (代入だけ) の Dynamic が加わって、殻の Dynamic は 3 個になる (本体・検索欄・チャット欄。12-30)。下の口の表が空なら、2 個のまま。閉じた窓の状態は、次に View を使ったときに消す (窓を閉じた時点では消えない)。
- 計算は Queued のボタンと関数の主評価だけ (`ClaudeCode`ClaudeHoldFrontEnd`、cc.wl:8306 [確] があれば包む)。Dynamic・Preemptive・tick の中では FE も core も呼ばない (例外は 1 つ (12-30): 検索欄とチャット欄のクリックの処理 `iTKVArm`。Preemptive で、所有者の直接の評価のときだけ、窓のオプションを 1 回読み、要るときだけ窓のオプションと選択を変える。core は呼ばない。16.2)。一覧は Grid (Dataset・OpenerView を使わない)。ボタンに入れるのは viewId と Id だけ (`With[{v = vid, i = id}, Button[…, Method -> "Queued"]]`)。
- core は名前の表 `$iTKVCoreNames` (鍵: Id, Seeds, Related, Sets, Where, Decide (= `TheKGCandidateDecide`), Edge, Incident, Node, AddEdge, Resolve, MapRows, Status, Adapters, Build, LexicalBuild, LexicalRank, ChatContext (12-30)。Bridges は core に口ができてから足す: 先に書くと公開の文脈に空の記号ができる) を通して `iTKVCore[key, args…]` で呼ぶ (定義が無ければ `Missing["CoreUnavailable", key]` で、その機能が「使えない」と出るだけ)。`iTKVCore` は `Block[{SourceVault`TheKGPrivate`$iTKGNoExit = True}, …]` で core の出口を止める (20 節の 2。series の View と同じ型、seriesview.wl:69-82 [確])。
- チャットの口 (12-30): View は、表 `$iTKVChatPort` を通してだけチャットのファイルとつながる。鍵は `"Row"` (viewId → 欄の行)・`"Body"` (viewId, 状態 → 答えの区画)・`"PL"` (状態 → 区画の PL) の 3 つで、チャットのファイルが読み込みの最後に表の全体を 1 回で代入する。表が空なら、View は何も足さず、前と同じ式を出す。口が途中で止まったら (Throw)、その部品が無いものとして描く。状態の鍵は 4 つ: `"ChatDraft"` (打ちかけの質問)・`"ChatWait"` (待ちの印)・`"Chat"` (最後の問答)・`"ChatLevel"` (この View の対話で使った PL の最大)。中身は 18.5。現在地の帯だけの窓 (`TheKGWhereView`) には、チャット欄も区画も出さない。
- PL の印は View が自分で描く (行は 0.5 以上で小さい赤い印、窓は中身の最大が 0.5 以上で赤い枠と「機密 PL x.xx」)。パレット枠の窓はセルの印の対象外 (privacy.wl:260-262 [確])。
- 主体と段 (12-28): 段の既定は `"l"` (25-10)。所有者が `"Tier"` を省いて呼び直したときは、開いている View の段のまま。状態が消えた窓 (カーネルの再起動の後) の読み直しは段 `c` で始める (現在地の帯は viewId から元の段が分かるのでそのまま)。所有者の直接の評価でない主体 (所有者の承認で動くコードを含む) は、開いている View の段・中身・設定を変えない (窓を返すだけ)。新しく開いた窓も、中身は所有者が [更新] を押してから読む。`TheKGWhereView` は所有者の直接の評価だけ。
- 描く所とボタンの処理 (12-28): 描く所 (本体・検索欄・チャット欄の Dynamic の中身) とボタンの処理は、所有者の直接の評価でなければ状態を読まず、何もしない (本体は 1 行の断りと [表示し直す] だけを出し、2 つの欄は空で描かれる、16.2)。ボタンの中身は View の式から取り出して評価できるので、承認ヘッドの登録には頼らず、処理の入口で主体を見る。`"Window" -> False` (式) は所有者の直接の評価にだけ返す (所有者の承認で動くコードには `Refused` / `OwnerDirectOnly`。モデル・MCP・service は、窓の有無によらず `Refused` / `OwnerOnly`)。承認で動くコードは、状態が 8 個埋まっていると新しい View を開けない (`Failed` / `TooManyViews`。所有者の View の中身を押し出さない)。
- 時限の処理 (12-28): View の `ScheduledTask` は 1 か所 (`iTKVLaterTask`) だけで、状態と合図だけを変える (core も FE も呼ばない)。使うのは、時間切れ付きの表示 (16.5 の [取り消す] と、17.2 の [ここではない] の選択肢) を消すことと、提案コードの評価の途中に描き直しが割り込んで 1 行の断りになった窓を、その評価が終わったころに描き直すことの 2 つ。後者を予約するのは、評価中に View の合図が変わったときと、検索欄 (12-30 からはチャット欄も) に打った文字を断ったときだけである (窓の出し直しだけが割り込んだときは予約が無く、[表示し直す] か次の操作で戻る)。2 秒おきに見て、評価が続いていれば 150 回まで待つ。どちらも、FE へ書いている途中 (`Stack[]` に `MathLink`CallFrontEnd`) なら、合図を変えずに出直す: 前者は 0.5 秒おきで上限なし、後者は評価を待つ回数とは別に 150 回まで (尽きたら合図を変えずに終わる)。チャット欄の答えの受け取りの出直しと期限も、同じ口 (`$iTKVLater`) で予約する (12-30。18.5。自分の `ScheduledTask` は持たない。変えるのは状態と合図だけで、ほかには専用のフォルダの一時ファイルを消すだけ)。`fe_write_interrupt_test.wls` の lint (L1) には、この 1 か所を例外として載せた (本体が自分で FE の途中かを見るため)。

### 16.2 窓と入力

- 既定は `CreatePalette[…, WindowFloating -> True, WindowClickSelect -> True, Saveable -> False, TaggingRules -> {"SourceVault" -> {"TheKG" -> {"Role" -> "Assist", "ViewId" -> vid}}}]`、手前のノートの右隣 (型は seriesview.wl:1269-1279 [審])。`"Window" -> "Document"` (普通の窓)・`False` (式) も持つ。viewId ごとに 1 枚。窓の印には `"Opts"` (`Classes`・`PerClass`・`LinkMode` の決まった語だけ) も入れ、状態が消えた後の読み直しで設定を戻す (題・パス・検索語は窓に入れない)。
- **所有者の実機での確認 (2026-12-26 済み)**: 入力欄 1 つのパレットを 2 通りで開いて確かめた。
  - 既定のパレット (`WindowClickSelect` は `False`): 入力欄に文字が入らない。
  - `WindowClickSelect -> True`: 日本語 (IME) を打って確定できる。そのとき `InputNotebook[]` は作業ノートでなくなる (パレットが入力先になる)。12-29 20:03 に実機の値で確かめた: 検索欄で Enter を押した処理の中で、`InputNotebook[]` も `SelectedNotebook[]` もそのパレットだった (`$iTKVLastSelect`)。公式の文書 (ref/InputNotebook) の「パレットは通常は入力先にならない」は、`WindowClickSelect -> True` のパレットには当てはまらない。12-29 の夕方に一度、この文書を根拠に「入力先は作業ノートのまま」と書き換えたが、誤りだった (同じ日に戻した)。
  - したがって既定は `WindowClickSelect -> True` で確定 (作るときの値。12-30 から、パレットの View では、操作の後に入力を作業ノートへ戻すとき `False` にしてそのままにし、検索欄をクリックしたときに `True` に戻す。例外は下の「入力の戻し方」の項)。**対象のノートを、確かめずにボタンの時点の `InputNotebook[]` から取ってはならない** (普通の窓で開いた View (`"Window" -> "Document"`) では、入力先はその窓自身になる)。15.1 の決め方 (入力先が普通の窓でなければ、窓の並びで一番手前の普通の窓) を使う。
- 入力欄がキーを持っている間の副作用 (隠れた FE で 12-26 に確かめた。ほかの View の窓をクリックしたときと同じ動き): `ClaudeCode` の `iUserNotebook` (cc.wl:36804-36808) と `documentation` の `iDocUserNotebook` (documentation.wl:395-401) は、最初の判定が `WindowClickSelect =!= False` だけなので the KG のパレットを利用者のノートとして返す (予備の `Notebooks[]` の判定は `Saveable === False && WindowFloating` で外す)。`SlideWorkflow` の `iSWNotebook` (SW.wl:3025-3027) は絞らない。つまり、欄をクリックしたままほかのパレットのボタンを押すと、対象が補助 View になる。View の側の対策は「確定のたびに、パレットを手放して (`WindowClickSelect -> False`) から、選択を作業ノートへ戻す」(12-30。下の「入力の戻し方」の項) で、既存の側の対策は U7。
- 隠れた FE では選択を作れない (不可視の窓は `SetSelectedNotebook` で入力先にならない。12-26 に確かめた)。latch は「観測した入力先・その窓の印」を引数に取る純関数にして、stub で試験する。窓の印は `CurrentValue[nb, {TaggingRules, "SourceVault", "TheKG", "Role"}]` で読める (パレットでも `"Assist"` が返る。印の無い窓は `Inherited`)。
- 検索欄: `EventHandler[InputField[Dynamic[値, 代入だけ], String, ContinuousAction -> True], {"ReturnKeyDown" :> 更新}, Method -> "Queued"]` と [検索] [×]。確定の最後に選択を作業ノートへ戻す (型は SW.wl:12445-12453 [審])。Enter・[検索]・[×]・行のボタン・[更新] のどれでも同じ。戻すのは、選ばれた窓 (`SelectedNotebook[]`) か入力先 (`InputNotebook[]`) のどちらかが、まだ the KG の窓のときだけ (計算の間に所有者が別のノートへ移っていたら、どちらも the KG の窓でないので、入力を奪わない。12-28)。12-29 に改めた: 前の判定は入力先だけを見ていた。所有者の実機で、検索の後に Shift+Enter が作業ノートに届かなかったので、「パレットの View では入力先は作業ノートのままで、前の判定は何もしなかった」と見立てて (公式の文書から)、選ばれた窓も見るようにした。**この見立ては外れていた**: 直した後の実機の値 (12-29 20:03) では、入力先も選ばれた窓も the KG のパレットで、`SetSelectedNotebook` は呼ばれていた (`"Did" -> True`)。前の判定でも呼んでいたことになる。それでも、検索の後の Shift+Enter は検索欄に届き、欄に改行が入った (文字は作業ノートに入る、と所有者の報告から読める。確かめてはいない)。つまり、`SetSelectedNotebook` だけでは、入力欄が持っているキーの受け口を外せない。戻し方は、実機で試して決めた (12-30。下の「入力の戻し方」の項)。判定を広げたことに害は無い (どちらの形でも戻す) ので、そのままにした。試験に足した「入力先 = 作業ノート・選ばれた窓 = the KG のパレット」の項目は、実機の形ではなかった (判定のもう片方の枝を見る項目として残す)。隠れた FE は入力先も選ばれた窓も返さないので、view の試験の FE の代役の答えは人が決めている: キーの行き先は、試験では確かめられない。最後の判定の中身は ``SourceVault`TheKGViewPrivate`$iTKVLastSelect`` に残す (メモリだけ): 時刻・戻したか・入力先と選ばれた窓と戻す先の種類。種類は `"TheKG"`・`"Ordinary"`・`"Other"`・`"None"` の語だけで、題・パス・窓そのものは入れない。計算の間に、所有者がこの View の欄へ打っていたら (操作を始めた時と終わりで、欄の下書きが違う。12-30 から、検索欄とチャット欄の 2 つの下書きを見る)、入力を戻さず、パレットも手放さない (12-30。打っている人からキーを取らない。前の作りは終わりに `SetSelectedNotebook` を呼ぶだけで、12-30 の測定ではキーは欄に残っていた。手放す作りのままだと、残りの文字が作業ノートに入るため)。見るのは、終わりまでに状態へ届いた文字だけで、変換の途中の文字と、打って元の語に戻した場合は「打っていない」と数える。欄をクリックしただけで打っていないときは、終わりに戻す。残る動き (受け入れた): 普通の窓で開いた View (`"Window" -> "Document"`) では、計算の間に別のパレットの入力欄へ移っていても、作業ノートへ移す (前からの動き)。戻す先は、式を挿したときは挿したノート。そうでなければ、入力先が普通の窓ならそれ (12-29。観測の手前の決め方 15.1 と同じ順なので、見出しの手前のノートと戻す先がそろう。前は窓の並びだけで決めていて、入力先のノートの上に別のノートがあると、そちらへ戻りえた)、無ければいま一番手前の普通の窓。[開く] が成功したとき (開いた窓が作業ノートの後ろに隠れるため) と、打った文字を断った後の [検索]・Enter で欄を戻しただけのとき (すぐ打ち直せるように。12-28) は戻さない (12-30: [開く] で窓かブラウザが開いたときは、その View のパレットを手放すだけはする。カードを出したときは、ほかのボタンと同じに戻す。断った後は、欄にキーを残すので手放さない)。続けて語を直すときは欄をもう一度クリックする。式 `TheKGAssistView["Query" -> "…"]` でも渡せる。欄の語に改行があれば (欄にキーがある間の Shift+Enter で入ることがある。12-29 の実機では入り、12-30 の 10 回の試しでは入らなかった)、改行とその前後の空白を空白 1 つにして探し、欄も描き直す (12-30。式で渡した語には当てない)。所有者の直接の評価でない間 (提案コードの評価に割り込んだときを含む) は、検索欄は空で描かれ、打った文字は状態に入らない (12-28)。View は、打った文字を断ったことだけを覚え (文字は覚えない: 後から採ると、提案コードが検索語を変えられる)、評価が終わったころの描き直し・[表示し直す]・次の操作で欄を状態の語に戻し、1 行で知らせる。打った文字を断った後、欄を戻す前に [検索] か Enter が来たら、前の語では探さず、欄を戻して知らせるだけにする (何も打っていなければ、欄が空に見えていても状態の語で探し、知らせは出さない)。欄が戻った後に、待っていた [検索] か Enter が動いたときは、欄の語で探すが、知らせの 1 行は残す。1 行は、打ち直した後の次の描き直し ([検索]・Enter など) か、[更新]・[×] などほかの操作で消える (打っている間は画面に残る)。評価中に打ったときの動きは、所有者の実機で確かめる [未]。
- **入力の戻し方 (12-30。所有者の実機で測って決めた)**: 確認用のパレット (`test codes/_thekg_drafts/thekg_focus_probe2.wl`) で、欄で a と Enter → 戻し方を 1 つ → どこもクリックせずに 1 と Shift+Enter、を 10 通り試した。`SetSelectedNotebook` だけ (前の View と同じ) では、`InputNotebook[]` と `SelectedNotebook[]` の答えは作業ノートに変わるが、打った文字は欄に入り、Shift+Enter は何も評価しなかった (**FE の答えでは、キーの行き先は分からない**)。選択位置を欄の外へ出す (`SelectionMove`) だけ・欄を作り直す・`WindowClickSelect` を一瞬 `False` にして戻す・窓を一瞬隠す・欄で `{"MenuCommand", "HandleShiftReturn"}` などを受けて作業ノートへ回す (欄の処理には何も届かなかった)・`TrapEnterKey -> True`・Enter を Preemptive で受ける、のどれでも戻らなかった (`SelectionMove` だけと `TrapEnterKey` では、打った文字は欄に入らなくなったが、評価はされなかった。文字がどこへ行ったかは見ていない)。戻ったのは 1 つだけ: `SelectionMove[パレット, After, Notebook, AutoScroll -> False]` → `SetOptions[パレット, WindowClickSelect -> False]` (`False` のまま) → `SetSelectedNotebook[作業ノート]`。`SelectionMove` を外した形は測っていない。同じ試しで、Enter は欄で `"ReturnKeyDown"` として届き、欄に改行を入れないことも分かった。この試しでは、Shift+Enter も欄に改行を入れなかった。12-29 の本物の View (改行が入った。文字は作業ノートに入ると読めた) とは形が違い、違いの理由は分かっていない。キーがパレットに残っていたことは、どちらも同じ。
  - 戻すとき (`iTKVSelectFront`): 戻す先のノートがあるとき、`SetSelectedNotebook` の前に、入力先か選ばれた窓になっている the KG のパレットを手放す (FE の表の `"Release"` = 上の SelectionMove と `WindowClickSelect -> False`)。普通の窓で開いた View は手放さない。入口の関数の終わりでは手放さない (新しく開いたパレットは、作ったときの `True` のまま。もう手放してある窓は、入口の関数をもう一度呼んでも `False` のまま)。[開く] で窓かブラウザが開いたときは、入力を作業ノートへ戻さず、その View のパレットが開いていて、クリックで選べる状態なら、手放すだけ (`iTKVLetGo`)。集合と知識グラフの点のカードを出したときは、ほかの操作と同じに、手放して作業ノートへ戻す。
  - 検索欄をクリックしたとき: 手放したパレットの欄には打てないので、検索欄を外側の `EventHandler[…, {"MouseDown" :> iTKVArm[vid]}, Method -> "Preemptive", PassEventsDown -> True]` で包む (内側の Enter の `EventHandler` は Queued のまま)。`iTKVArm` は、所有者の直接の評価のときだけ動き、状態の `"Window"` の窓の `WindowClickSelect` が `False` のときだけ、FE の表の `"Arm"` (`True` に戻す → パレットを選ぶ → ``FrontEnd`MoveCursorToInputField`` で、押した欄にカーソルを入れる。欄は `BoxID` で指す: 検索欄は `"TheKGSearchField"`、チャット欄は `"TheKGChatField"`) を呼ぶ。もう `True` なら何もしない (欄の中のふつうのクリックでは、カーソルを動かさない)。窓の列・core・ファイルは読まない (16.1 の決まりの例外)。マウスが乗っただけで `True` に戻す作りは入れていない (一瞬 `False` にして戻す方法ではキーが欄に残ったので、`True` に戻した時点で作業ノートからキーを取りうる)。
  - チャット欄 (12-30) は、検索欄と同じ 2 重の包み (内側の Enter は Queued、外側のクリックは Preemptive) で、クリックで打てる状態に戻す処理も同じ `iTKVArm` を使う (第 2 引数に `"TheKGChatField"` を渡す)。[聞く]・Enter・[やめる]・[消す] の後の入力の戻し方も、ほかの操作と同じ。状態が消えた窓の状態を作り直すときは、2 つの欄の下書きを引き継ぎ、欄を描き直す。欄が 2 つある窓での、クリック・IME・キーの行き先は、チャット欄に 1 文を打って送る所までは実機で通った (12-30)。欄の行き来と、IME の確定の Enter は [未]。
  - 診断 `$iTKVLastSelect` には、手放した窓の数 (`"Released"`) も残す。計算の間に欄へ打っていたときと、[開く] で手放すだけのときは書かないので、前の値が残る。
  - 実機 (12-30、この作りの View): 検索の後に打った Shift+Enter が、作業ノートで評価された (所有者の答えは「評価された」。頼んだ手順は、検索の後、どこもクリックせずに打つこと)。続けて、手放した後の検索欄は、1 回のクリックでもう一度打てた (問い「検索欄は 1 回のクリックでもう一度打てましたか」に、所有者の答えは「1 回で打てた」。カーソルを入れたのが ``FrontEnd`MoveCursorToInputField`` か、下へ渡したクリックかは分からない。どちらかを外した形は試していない)。ボタンの後も同じか、計算の間に欄へ打ったときの動きは [未]。試験で分かるのは、呼ぶ順 (代役の FE の表と関数の定義) と、隠れた FE の本物のパレットでのオプションの値と箱の形までで、カーソルが欄に入ることとキーの行き先は分からない。
  - 反映の手順: View を読み込み直した後、開いている the KG の窓は一度閉じて開き直す (古い窓の検索欄には、クリックの処理が無い)。カーネルを起動し直すなどして状態が消えた窓の欄は、その窓のボタンを 1 回押して状態が戻るまで打てない見込み (コードから読んだこと)。

### 16.3 更新の流れ ([更新]・Enter・入口。どれも Queued)

連打よけ (`$iTKVRunning[vid]`) → 状態を `"Busy"` にして描き直す → `iTKVCore["Status"]` (未構築なら `"NotBuilt"` で終わる。`"LogNewer"` なら軽い作り直し) → `iTKVObserve[]` (失敗なら前の焦点を使い 1 行出す) → `iTKVCore["Related", seeds, "Query" -> q, "Classes" -> k, "Tier" -> t]` と `iTKVCore["Sets", …]` → 行を切り、中身の最大の PL (数でなければ 1.0) と一緒に状態に置いて `"Ready"` → 描き直す。

段の切り替え: 前の段の中身・現在地・カードを先に消してから読む (途中で失敗しても、別の段のものを残さない)。チャットの打ちかけの質問・待ちの印・答えも消す (12-30)。打ちかけの質問は、操作の枠 (`iTKVRun`) に入る前に消して欄を描き直す (枠の中で消すと「計算の間に打っていた」と数えられ、入力が作業ノートへ戻らない)。`"ChatLevel"` は段を替えても残し、入口の関数 (`TheKGAssistView`) でだけ 0 に戻す (渡すのは段 `l` の束にだけ。段 `c` の束には 0 を渡す、18.7)。

### 16.4 中身 (上から)

(1) 見出しの行: 追従しているノートの題・[更新]・[現在地]・状態 (未構築・見えない・古い・語彙索引なし) と [構築]・段の切り替え ([出せる段 (c)] [手元の段 (l)]。12-29 に括弧を付けた)・時刻・「計算中」。(2) 現在地の帯 (17.2)、検索欄、「検索の結果」(`"Hits"`)。(3) 「確定の辺でつながるもの」(`"Linked"`): 区分ごと (`"Sections"` の順) に 6 行。左のボタン (16.5。実物が開く行は [開く]、カードを出す行は [カード]、知識グラフの点は [カード] [開く]。12-31)・題・PL の印・「直接」の印・D / O の印、その下に灰色の 1 行 (種類・日付・根拠)・[リンクを足す] [隠す]。(4) 「候補 (未確認)」(`"Suggested"`。段 `l` だけ): 区分ごとに 5 行、薄い地色。左のボタン・題・根拠 1 行・[採用] [違う] [隠す]。(5) 「開いているものをつなぐもの」(グループが 2 つ以上のとき上位 5 件。P2 の後半)。(6) 「集合」8 行 ([カード]・型・名前・タグ・大きさ・期間。この View の中にカードを出す。OOPS のスレッドだけは窓が開くので [開く]。17.1。12-31 に字を分けた)。(7) 「読めていない出どころ」(`"Unread"` が空でなければ出す。未構築の View で、構築が終わって [更新] を待つ間だけは出さない。10.5)。

チャット欄 (12-30。18 節。チャットのファイルが読み込まれているときだけ): 欄の行 (入力欄と [聞く]) は検索欄のすぐ下に置く (本体の Dynamic の外)。答えの区画は本体の中で、現在地の帯の後、一覧 (カードを出しているときはカード) の前に出す。段 `c` で読み終えているときは、区画の先頭に決まった 1 行 (クラウドの API に聞くこと・外へ出るもの・従量課金) を出す (18.6)。窓の枠の PL (`iTKVStatePL`) は、中身・現在地の PL と区画の PL の最大にする。

空の表示は分ける: 未構築 / まだ読んでいない / 見つからなかった (Unread が空のときだけ) / 読めていない出どころがある / the KG にまだ無い / 手前のノートが作業ノートとして入らない (保存していない・`$onWork` の外。12-29) / 失敗 (理由と [もう一度])。区分ごとの [全部] は、その区分に固定した複製 (`"Classes" -> {class}`、`"PerClass" -> {30, 20}`、viewId が別) を開く (ボタンは P2 の後半)。

実装で決めたこと (12-28):

- 見出しの題は、窓の題でなく、手前のものの「その段の the KG にある題」を出す (窓の題のままだと、段 `c` の表示に段 `l` のものの題が出る)。the KG に無ければ「(この段の the KG に無い)」、題が空なら「(題なし)」。the KG に無い理由が窓の属性だけで分かるときは、それを出す (12-29): 保存していないノートなら「(保存していないノート)」、`$onWork` の外に保存したノートなら「(作業フォルダの外のノート)」。窓の題とパスは出さない。例外は 1 つだけ (12-29、所有者の決定): 手前が未保存の窓で、題を誰も付けておらず (`WindowTitle` の設定が `Automatic`)、題が FE の付ける形 (「名称未定義-3」のように「-数字」で終わり、`.` `/` `\` `:` を含まない) のときは、その題を「手前: 名称未定義-3 (保存していないノート)」と出す (状態の `"FrontName"`。純関数 `iTKVFrontName` がその回の焦点から決める。中身を何も表さない名前なので、段 `c` でも出す)。保存した窓の題 (ファイル名) と、誰かが題を付けた窓の題は、the KG に無ければ出さない。題の形まで見るのは、保存先を読めなかった窓のファイル名が混ざらないようにするため (そういう窓を実際に見たわけではない。拡張子が無く「-数字」で終わる名前の保存済みの窓で、保存先を読めなかったものは見分けられない)。それまでは、どの窓を手前と見ているかが所有者に分からなかった (26 の 3 回目の確かめ)。焦点には手前の窓の `"AutoTitle"` を持たせるが、`SourceVaultTheKGFocus[]` の答えからは落とす (答えの鍵は増えない。`"Seeds"`・`"OpenHash"` も変わらない)。窓を観測できなかった回は前の焦点を使うので、前の名前が「前に読んだ窓を使った。」の注意と一緒に出る。
- [構築] は、注意の有無によらず見出しの [更新] の行に置く (構築中・未構築 (空の表示の方に出る)・置き場か core が無いときは出さない)。別プロセスの構築が使えないときは [この場で構築 (数分ふさがる)]、`"Unread"` に `oops` があってこのカーネルにアーカイブが読み込まれていれば [OOPS を集める] を出す (10.5)。どれも所有者の直接の評価だけで動く (16.1)。
- 置き場が見えないプロセス (`NotVisible`) は、未構築と分けて失敗として出し、[構築] を出さない。語彙索引が無い・古いときも注意の行を出す。
- 候補の行が、手前のノートとの組でなく「ほかに開いている窓」との組のときは、相手の題を「ほかに開いている『…』との候補」と出し、[採用] [違う] を出さない。
- 集合の一覧からは、名前の無い 2 つ組 (引用・前提などの辺) を外す (相手は確定の辺の一覧に出うる)。
- 空の表示に「見るノートが無い」「途中までしか調べていない」を足した。手前のノートが the KG に無く、ほかの窓が the KG にあるときは、「次の構築で入る」の案内を出す。
- 手前のノートが作業ノートとして the KG に入らない場合を分けた (12-29)。状態の `"FrontWhy"` が `"Unsaved"` (保存していない) か `"Outside"` (`$onWork` の外に保存した) で、手前のものがその段の the KG に無く、確定の辺の行も候補の行も無いとき、空の表示は鍵 `"FrontKeptOut"` の文になる (行があるときは、見出しの灰色の字だけが変わる): 「手前のノートは保存していないので、the KG に無い (作業ノートとして入るのは、作業フォルダ ($onWork) の下に保存したノート)。」か「手前のノートは作業フォルダ ($onWork) の外にあるので、作業ノートとして the KG に入らない。」に、種が無ければ「保存した作業ノートを手前にして [更新] を押すか、語で検索する。」、あれば「ほかの手がかり (開いている窓・題の語) からも、関連するものは見つからなかった。」を続ける。`"FrontWhy"` は、その回の焦点の手前の参照だけから決める (`$onWork` の場所は core の `iTKGDefaultRoots`、その下かどうかは core の `iTKGPathKey` に任せる。`$onWork` が分からなければ `None`)。作業ノートを the KG に入れる adapter `onwork` は `$onWork` の下の .nb だけを読むので、こう言える。ほかの adapter が `$onWork` の外のノートをノードにしていて、その段で見えていれば、手前のものは the KG にあるので、この文は出ない。`NBOnWorkTasks` は `"Directory"` を渡さなければ `Global`$onWork` の下の `*.nb` を全部たどり、adapter は `"Directory"` も `"Files"` も渡さない。「見るノートが無い」が出るのは、種にできる窓が 1 枚も無く、手前が保存していないノートでもないとき (FE が無い・パレットしか開いていない、など) になった (それまでは、未保存のノートで作業していると「見るノートが無い」「(この段の the KG に無い)」と出た。実機で、所有者には何をすればよいか分からなかった)。
- 段 `l` の「次の構築で入る」に付けていた「(保存していないノートと、機密度の高いノートは入らない)」は消した (12-29)。0.95 以上のノートも、0.7 で見せてよい題とキーワードの写しとして入るので、実装と合っていなかった。文は「作業フォルダ ($onWork) の下の .nb なら、次の構築で入る。」にした (.nb でないファイルの窓や、手前がノート以外の参照のときにも嘘にならない言い方。adapter は `"MaxFiles" -> 20000` で呼ぶので、それを超える分は入らない)。
- 書きかけの注意 (`"Incomplete"`) は、もう一度構築すれば消える場合と、読み直せていない出どころが残っている場合で文を分ける (同じ構築を何度しても消えないものに「もう一度構築する」と案内しない)。後の場合は、その出どころの名前と、「その間、所有者の直接の評価のほかには構築されていないと答える」ことを出す。挙げる名前は、本当の原因より多いことがある。分けきれない場合がある: 登録が無くなった adapter が原因のとき (状態に `WriteFailed` が残っているもの・`"Unread"` に名前が出ないもの、10.3) は、何度構築しても消えないのに「もう一度構築する」と出る。そのときは、登録し直して構築するか、`"GiveUp"` を使う (10.3)。
- 候補の行に、手前のノートと行の相手のほかにもメンバーがあるときは、その題も出す。
- 更新が失敗したら、現在地の帯も消す (前の焦点の帯が、失敗の表示の上に残らない)。
- 置き場が見えないプロセスでも、メモリに作った構築 (`MemoryOnly`) があれば読む (このときは失敗の表示にならないので、[構築] も出る)。
- 状態の表 (`TheKGStatusView[]`) は、別プロセスの構築の状態と、後から登録した生成器の名前を、所有者の直接の評価にだけ出す (後から登録した adapter の名前は、core の `TheKGAdapters[]` がどの主体にも返すので、だれにでも出る)。
- 行の灰色の 1 行の初めに、そのものの種類を出す (12-29。`iTKVKindLabel`)。`Kind` から「発表」「計算ノート」「翻訳ノート」「知識グラフの点」「背景の点」「資料」「Eagle の資料」「メール」「OOPS のメール」、`Notebook` は区分 (`Class`) で「スライドのノート」か「作業ノート」、区分が分からなければ「ノート」(集合の要素には区分が無い)。表に無い種類は出さない。同じ題の行が並んだとき、何の行かが分からなかった (26 の 6 回目の確かめ)。集合と辺の型 `Project` の名前は「プロジェクト」。
- 折り返す文 (題・根拠・注意・カードの文) は、`TextData` のセルで組む (12-29。`iTKVText`)。`Style` の文字列 (BoxData) のままだと、FE は日本語の途中で折らず、空白の所で早く折るので、短い題が何行にもなった。題の欄は 310 (前は 262)。題は 70 字・根拠は 80 字で切る。
- 画面に出す文字列からは、「文字列の中の箱」の印 (U+F7C0〜U+F7CF) を外す (12-29。`iTKVBare`。`iTKVText` と `iTKVPlain` が必ず通す)。メールの件名などは外から来る文字列なので、印を残したまま表示に渡さない。

### 16.5 行のボタン

- [リンクを足す] (確定・検索の行): 手前のノートの選択位置の後に、Input セル `TheKGAddEdge["RelatedTo", {"<焦点の Id>", "<行の Id>"}, "Label" -> ""]` を `NBAccess`NBInsertInputTemplate[nb, boxes]` (NBA.wl:6212 [確]。使用例は integrityview.wl:48-56 [審]) で挿す。型を書き換えて評価するのは所有者 (有向の型は 1 つ目が tail)。挿せなければ式を View に出して [コピー]。挿す先は、いまの一覧を作ったときの手前のノート (状態に持つ。その後にほかの View や `TheKGFocus[]` が観測しても変わらない)。閉じていれば挿さずに式を View に出す。手前のノートが the KG に無いときは [リンクを足す] と [隠す] を出さない (ほかに開いている窓を記録しないため)。
- [採用] (候補の行): 同じ挿し方で `TheKGCandidateDecide[<|"CandidateKey" -> …, "CandidateType" -> …, "Members" -> {…}|>, "Accept"]`。`"LinkMode" -> "Direct"` のときはその場で記録して [取り消す]。挿す式に題 (`"Label"`) は入れない (挿した先のノートに題が残るため)。手前のノートとの組でない候補の採否は、入口でも断り、記録しない。
- [違う] [隠す]: `iTKVCore["Decide", 行 か <|"Id", "Front"|>, "Reject" | "Hide"]` をその場で呼び、行を消して「隠した [取り消す]」を 8 秒出す ([取り消す] は `"Clear"`。時間切れで何もしない)。
- **左のボタン (12-31)**: 押すとカードを出すだけの行 (集合と対の辺 = Id が `sv://group/`・`sv://relation/` で始まるもの、`KGNode`、`KGBackground`) は [カード]、実物が開く行は [開く]。OOPS のスレッド (`sv://group/thread/oops-`) は、アーカイブが読み込まれていれば窓が開くので [開く]。どちらも、押したときの働きは前と同じ `TheKGOpen` (16.6)。`KGNode` の行だけは、[カード] の右に [開く] を並べる (中身の窓。16.6)。その行がある表では、行の文の幅を 30 狭くして、行の全体の幅を保つ。字は、行の Id と種類だけで決める (描くときに core も FE も呼ばない)。一覧・カードの中の行・チャットの資料の行で同じ。

### 16.6 [開く] (`TheKGOpen[id]`)

`iTKVCore["Resolve", id]` の `"Open"` を受けて、**既存の「開く」を呼ぶ** (自前の素の窓で開くと、メール本文のセルの機密の印が落ちる)。

`Notebook` は `NotebookOpen[path]`。path は、`Open` の `Args` に `"Path"` があればそれ、`"PathHash"` だけ (`onwork` が 0.7 に射影したノード。PL ≥ 0.95 のノートと、8.1 の決まりで同じ扱いにしたノート、8.2) なら core の `iTKGLocate[id]` で解く。`iTKGLocate` は所有者の直接の評価だけが使え (ほかは `Missing["Refused"]`)、パスを戻り値にも保存物にも出さない (12-27)。`Mail` は maildb の本文の窓 `SourceVaultMailShowBody[recordId]` (12-29 に替えた。横断検索・索引の表・要対応メール・提案タスクと同じ開き方)。その月が読み込まれていなければ、索引行 (`SourceVaultMailIndexGet`) の `"ShardKey"` (`"置き場/yyyymm"`) で、その月だけを読む (`SourceVaultMailEnsureLoaded[置き場, yyyymm]` を 1 回)。置き場の名前は、状態・戻り値・文に入れない (`Args` の `"MBox"` は使わなくなった)。前は `SourceVaultMailBrowseOpenMail[recordId, mbox]` (mailbrowse.wl:655) を呼んでいた。これは、mailbrowse が未ロードのときと、その月が読み込まれていないときに、そう書いただけの窓を作って返すので、View がその窓をメールの窓として扱った (26 の 7 回目)。`OOPSMail` は `SourceVault`Private`iSVOOPSOpenMailDoc[c]` (無ければ `SourceVaultOOPSMailView[c]` を Output セルの窓で。crosslink.wl:474-477 [確])、`OOPSThread` は `SourceVaultOOPSThreadView[id]` (:501 [確])。`Eagle` は `SourceVaultEagleShowSummary[id]`、`Source` は `SourceVaultObjectProperties[uri]` の表 (:479-491 [確])、`URL` は `SystemOpen`。`Set` (超辺・KG のノード) は、窓を作らず、押された補助 View の中にカードを出す (17.1。12-29)。

**opener の約束 (12-29)**: 「開く」の関数が窓か `"Opened"` を返すのは、本物を出せたときだけ。出せないときは、窓を作らずに `{状態, 理由}` を返し、View は 1 行で知らせる (印も付けない)。相手の関数が、出せないときに説明だけの窓を自分で作る条件は、呼ぶ前に確かめる (メモリを見るだけで分かるものに限る)。

- メール: 要る関数の定義 → `RecordId` → snapshot (`SourceVaultMailSnapshotGet`) → 無ければその月を読んで、もう一度 snapshot → 本文を読めるか (`SourceVaultMailGetBody` の `"Status"` だけを見る。本文は変数にも状態にも入れない。相手の窓の関数は、本文を読めないと診断の窓を作る) → 窓の関数の答えが `"Shown"` のときだけ `"Opened"`。
- OOPS のメールとスレッド: アーカイブがこのカーネルに読み込み済みで、その番号 (スレッドは `MailSessionId`) の行があることを、メモリの表で確かめてから呼ぶ (未読込のまま呼ぶと、相手がアーカイブ全部を読み始める。行が無いと、相手の答え `Missing[…]` を書いただけの窓ができる)。
- 資料: 相手が返した連想が理由だけのもの (形の悪い URI・項目が無い・中身の無い種類・無いスナップショット・無いファイル) なら、表の窓を作らない。
- Eagle: Id が空なら呼ばない (相手は、別の項目の保存したノートを開きうる)。
- 残り [未]: 要約も保存したノートも無い Eagle の項目では、相手が「サマリー未生成」の窓を作る (そのとき何を開くかは、所有者の判断待ち)。メールと Eagle の相手は、窓を作れなかったことを答えに出さないので、窓が無くても `"Opened"` になりうる (そのとき印は付かない)。取り込んだ資料の多くで、相手が中身を返さず「資料の情報を読めなかった」になる見込みがある (コードを読んだ見立て。実機では確かめていない。元の PDF か URL を開く形にするかは、所有者の判断待ち)。

`SourceVaultCrossLinkOpen` は閲覧の記録を書く (crosslink.wl:499 [確]) ので呼ばない。メールだけは、相手の窓の関数が、開いた回数と最後に開いた時刻 (interaction.json の `OpenCount`・`LastOpened`) を書く (所有者の決定 12-29: ほかの画面と同じ開き方にする。記録してよい)。その月が未読込だったときは、開いた後も、その月のメールがカーネルのメモリに残る (ほかの画面の開き方と同じ)。印 `TheKGRef` (次の観測で種になる) を `NBSetTaggingRule` で後付けするのは、保存先の無い窓だけ (ノートブックには付けない: 所有者のファイルを「変更あり」にするため。ノートブックは観測でパスから分かる)。

戻り値 (12-28): `<|"Status" -> "Opened" | "NotFound" | "Unavailable" | "Failed" | "Refused" | "NoFrontEnd", "Id", "Action", "Reason", "Marked"|>`。開いた窓・パス・題は返さない (`NotebookObject` からパスが読めるため)。`"Id"` は the KG の Id の形の文字列のときだけ写し、ほかは `Missing["NotAnId"]` (渡されたパスをそのまま返さない)。所有者の承認で動くコードからは、`"PathHash"` だけのノートを開けない (段 `l` を読めるコードには `Refused` / `OwnerDirectOnly`。読めないコードには、段 `c` に無いので `NotFound` / `NotInTheKG`)。`Set` は、補助 View の行の [カード] (12-31 に字を分けた。前は [開く]) からなら、その View にカードを出して `"Opened"` を返す (12-29。`"Marked"` は `False`: 窓ができないので印は付けない。入力は作業ノートへ戻す)。式 `TheKGOpen[id]` から直に呼んだときは、出す View が無いので `Unavailable` / `CardInView` (前の `NoSetCard` は無くなった)。その View が読めていない (`"Ready"` でない) ときは `Unavailable` / `ViewNotRead`。その View の段の the KG に無いときは `NotFound` で、理由は段 `c` なら `NotInThisTier` (0.5 以上のもの・PL の分からないもの・未確認の候補も、無いものと同じ答えにする)、段 `l` なら `NotInTheKG`。メールの失敗の理由 (12-29): 索引に無い = `NotFound` / `FileNotFound`、その月を読んでも出ない・`"ShardKey"` の形が違う = `Unavailable` / `NotLoaded`、本文を読めない = `Failed` / `BodyUnreadable`、窓の関数が `"Shown"` を返さない = `Failed` / `NoWindow`、maildb の関数が無い = `Unavailable` / `ModuleNotLoaded`、`RecordId` が無い = `Failed` / `BadArguments`。OOPS は、未読込 = `Unavailable` / `NotLoaded`、行が無い = `NotFound` / `FileNotFound`。資料は `Failed` / `NoProperties`。

**知識グラフの点の中身の窓 (12-31)**: `KGNode` の行の [開く] と、点のカードの見出しの [開く]。`TheKGOpen` の `Resolve` は変えていない (点の `"Open"` は `Set` のまま。変えると、行の [カード] と、チャットの送る前の確かめが変わる)。押すと、所有者の直接の操作の門 (16.1。中の関数も、自分で直接の評価かを見る) を通った後、core の `"Node"` をその View の段で読み直して `Ref` を得て、adapter の `iTKAKGNodeNow[ref]` (8.2) を呼び、答えを別の窓に出す。窓の題は固定の「知識グラフの点」(点の題を窓の題に入れない)。中身は、知識グラフの題・点の題・スライドの番号・欄ごとの見出しと文 (リード文・箇条書き・補足・要約・要点・話す文・出典・元の文)。文の欄が無い点は「この点には文が無い。」。窓の PL は、行の PL と、いま読んだ PL の大きいほうで、0.5 以上なら機密の印が付く。**段 `c` の View では、その PL が 0.5 以上なら窓を出さない** (`Unavailable` / `AboveTier`。構築の後に知識グラフを機密にしたときも、ここで止まる)。その段の the KG に無い点は `NotFound`、adapter が古くて口が無いときは `Unavailable` / `ModuleNotLoaded`、答えの形が悪いときは `Failed` / `BodyUnreadable`、窓ができないときは `Failed` / `NoWindow`。状態 (カード) に `Ref` や中身は残さない。

**[元を開く] (12-31)**: `KGNode` のカードと `Graph` の集合のカードの見出しに出す。押すと、その知識グラフの集合につながる確定の「もとになった」の辺 (`Derives`。層 `S` と未確認は外す) の、元の側の相手を、その View の段で引く。点の知識グラフが部分グラフなら、集合の来歴の `"Parent"` を 10 段までたどって、母体の知識グラフの元を引く (輪と、その段に無い母体では止まる)。相手が 1 つなら、上の「開く」で開く。0 なら「元になったものは、この段の the KG に無い。」(`NoOrigin`)、2 つ以上なら、知識グラフのカードを出して「元になったものが複数ある。「つながるもの」から選ぶ。」(`ManyOrigins`) と 1 行出す。`Subgraph` と `Section` のカードには出さない。限界: 母体が段 `c` に無いと、段 `c` に残る部分グラフの点からは「無い」になる。知識グラフの集合が段 `c` に無いとき (機密の点や、機密の知識グラフから写した点を含むとき。8.2) も、段 `c` に残る点からは「無い」になる (段 `l` では開く)。部分グラフの集合そのものに所有者が付けた「もとになった」の辺は見ない (カードの「つながるもの」には出る)。開く時点の PL が 0.5 以上でも、所有者の操作として開く (行の [開く] と同じ。ノートやデッキは、ファイルをそのまま開くので、View は印を足さない。View が作る窓 (資料の情報の窓など) は、0.5 以上なら機密の印が付く)。点とノートを直に結ぶ辺は無いので、開くのはノートやデッキの全体で、その点の枚へは飛ばない。

## 17. 一望の図と現在地のボタン

### 17.1 集合の一覧・カード・地図 (P2 の後半)

- `TheKGSetsView[spec, opts]`: spec = `Automatic` (焦点を含む集合) / `{Id…}` / `<|"Type", "Tag"|>`。`"Limit" -> 50`。表 (式に Dynamic を入れない)。
- `TheKGSetView[edgeId, opts]` (カード): 型・名前・タグ・要約 (`SummaryPL` の印。`stale-summary` は「古い要約」)・期間・状態・来歴と、要素の一覧 (役割つき・50 行・左のボタン。16.5。12-31)。[タグを付ける] [要約を書く] は、いまの値を入れた `TheKGAnnotate["<edgeId>", <|…|>]` の式を挿す。孤立した超辺には [付け直す]。
- **カードの最初の版 (12-29。実装した。実機では、知識グラフの点のカード (属する集合・つながるもの・[戻る]) が出る所まで確かめた。要素の [前へ] [続き]・[閉じる]・段 `c` のカードは [未])**: 式を返す `TheKGSetView` はまだ無く、カードは補助 View の中に、一覧の代わりに出る (行の [カード] を押したとき。12-31 に字を分けた。16.5・16.6)。対象は超辺 (集合と、対の辺) と KG のノード。上から: [戻る] (たどって 2 枚目からは [閉じる] も。12-31: 知識グラフの点のカードには [開く] = 中身の窓、点と知識グラフのカードには [元を開く]。16.6)、種類・名前・PL の印・D / O の印、灰色の 1 行 (大きさ・期間・タグ 6 個まで・状態 (取り下げ済み・置き換え済み・未確認))、要約 (超辺は `Summary`、ノードは `Text`。`stale-summary` なら「(古い要約)」)、「要素」(役割つき・50 行ずつ・[前へ] [続き])、「属する集合」(8 行。残りは件数)、「つながるもの」(対の辺の相手と向き・12 行。残りは件数。12-31: 「もとになった」の辺のうち、相手が元の側のものを先頭に寄せる。ほかの辺の順は変えない)。行は左のボタン (16.5) だけを持ち、カードからカードへたどれる (たどった列は 12 枚まで覚え、[戻る] で 1 つ前へ。要素の何件目からを見ていたかも戻す。前のカードがもう読めなければ、列から外す)。
  - 読むのは core の `"Edge"` (`"MemberLimit"`・`"MemberOffset"`) → 無ければ `"Node"` → `"Incident"` で、段はその View の段。「つながるもの」は、辺 1 本ごとに `"Edge"` を 1 回呼ぶ (有向の辺で、同じ側の要素が多く向こう側が初めの 4 件に入らないときは、終わりの 4 件も読むので 2 回)。出すのは確定の辺だけ (層 `S` と、`Accepted` でない辺は外す)。
  - 段 `c` では、0.5 以上 (と PL の分からない) 要素・集合・相手・要約を出さず、そういうものや未確認の候補 (層 `S`) そのもののカードも出さない (16.6 の `NotInThisTier`)。2 回目に読んだ答えも、出す前に同じ決まりで確かめる。
  - 状態は `"Card"` (描くのに要るものだけ。来歴は入れない)・`"CardTrail"`・`"CardAt"`。描く所は状態だけを見る (core を呼ばない)。カードは、[更新]・検索・[×]・段の切り替え・失敗・未構築で消え、[現在地] では残る。窓の枠の PL は、カードが出ている間は、カードに出すもの全部と、見出しの手前のノートの最大 (現在地が出ていれば 1.0。チャットの区画が出ていれば、その PL も入れる。16.4)。カードを出すのは、所有者の直接の評価 (ボタンの処理) だけ (16.1)。
  - まだ無いもの: 式を返す `TheKGSetView`・`TheKGSetsView`、[タグを付ける] [要約を書く] [付け直す]、来歴の表示。
  - 秒数 (合成の 30,000 ノード・6,065 超辺、FE は代役): 超辺のカード 0.02 秒・ノードのカード 0.02 秒・射影を消した直後 0.09 秒。実機では測っていない。
- `TheKGMapView[opts]` (出どころの地図): `iTKVCore["MapRows", "Tier" -> t]` の行 `<|"Class", "Type", "Id", "Label", "Count", "Recent" (直近 30 日の要素の数), "T1", "PrivacyLevel"|>` を、区分ごとの帯 (Band) に 40 個・全体 240 個のタイルにする (高さ = `Recent`、色 = 区分、縁 = PL 0.5 以上で赤)。斜投影の `Graphics` (`Graphics3D` は使わない) を Queued のボタンで作って状態に置く。当たり判定は `EventHandler` 1 個 + `MousePosition["Graphics"]` [未]。選ぶと [カード] [ここを焦点に補助 View]。現在地は `"Regions"` の Id のタイルに輪 (`"Sure"`)・破線の輪 (`"Roughly"`)。

### 17.2 現在地のボタン (P2)

[現在地] (Queued): 観測 → `iTKVCore["Where", seeds, "Tier" -> t]` → 状態 → 描き直し。`"Sure"`:「● デッキ『…』› 節『…』／ 議論『…』／ 主題『…』」。`"Roughly"`:「◐ だいたい: …」。`"Unknown"`: 印を出さず「現在地は分からない: <理由>」。[理由] で `"Reason"` を開閉する。[ここではない] は `"Alternatives"` 3 件と「どれでもない」を並べ、選ぶと、いまの 1 位と選ばなかった候補を `"Exclude"` に入れて呼び直す (記録しない。20 秒で閉じる)。`TheKGWhereView[opts]` は帯だけの式 (`"Tier"`。所有者の直接の評価だけ)。

## 18. チャット欄と LLM に渡す文脈 (P3。12-30 に実装。手元の段はローカルの LLM で、同じ日に実機で答えが出た。出せる段はクラウドの API で、12-31 に実機で Anthropic の答えが返った。18.8)

### 18.1 範囲と流れ

- 補助 View の中だけ。送り先は、View の段で決まる: 手元の段 `l` はローカルの LLM (18.3・18.4)、出せる段 `c` は Anthropic か OpenAI の API (18.7)。段は `"l"` と `"c"` を値で見分け、どちらでもなければ断る (「`l` でなければクラウド」という書き方はしない。状態が壊れたときに外へ出さないため)。
- 質問 → the KG から束 (番号つきの資料とプロンプト) を作る → 送り先を確かめる → LLM に聞く → 答えと、根拠の資料の一覧を View に出す。束を作るのは `thekgengine.wl` の `TheKGChatContext` (LLM を呼ばない)、残りは `thekgchat.wl` (公開の名前も usage も無い。View とは口の表でつながる、16.1)。
- 作っていないもの: 対話の履歴 (1 問ごとに独立で、前の問答は渡さない)、候補を束に入れること、答えをノートへ写すボタン、クラウドの CLI への問い (段 `c` で送るのは API だけ)。

### 18.2 束 (`TheKGChatContext[<|"Question", "Seeds", "SessionLevel"|>, opts]`)

- 引数: `"Question"` (文字列。要る)・`"Seeds"` (11.1 の種。無ければ種なし)・`"SessionLevel"` (その View の対話で使った PL の最大。数でなければ 0 と数える)。段は引数でなくオプションで渡す。オプション: `"Tier" -> "c"`・`"MaxPL" -> Automatic`・`"Projection" -> Automatic`・`"TimeBudget" -> 1.`・`"MaxChars" -> 6000` (プロンプト全体の字数)・`"MaxItems" -> 12`。
- 戻り値: `<|"Status", "Route", "Tier", "PrivacyLevel", "QueryPrivacyLevel", "Front", "Citations" -> {<|"N", "Id", "Kind", "Class", "Title", "Date", "Why", "Excerpt", "PrivacyLevel"|>…}, "Prompt", "Dropped"|>`。`"Status"` は `"OK"`・`"Empty"` (資料が 1 件も無い)・`"RouteDenied"` で、`"OK"` のほかは `"Prompt"` が空の文字列。the KG を読めなければ `<|"Status" -> "NoProjection", "Reason"|>`、引数の形が合わなければ `Failure["TheKGBadArgument"]`。`"Route"` は段 `l` なら `"Local"`、段 `c` なら `"Cloud"`。`"Dropped"` は落とした数だけ (`Suggested`・`Candidate`・`Session`・`Front`・`MaxItems`・`MaxChars`。題は入れない)。
- 作り方: projection を 1 回だけ開き、行・抜粋・手前のノートの題を全部そこから取る。種は Role が `"Front"` のものだけを、窓の題 (`"Text"`) を外して使う (ほかに開いている窓は使わない)。質問からは、漢字・カタカナ・英数字だけが続いている所を 1 語として取り出す (`iTKEAskWords`。漢字を含むものは 2 字以上、含まないものは 3 字以上。長い順に 12 個まで。1 つも無ければ質問の全体)。漢字とカタカナをまたぐ複合語を 1 語のまま探すためで、別々の語に分けると、複合語の片方だけを含む短い題が上に来た (12-30 の実機と、合成のメール 46 通での測定)。照合は、取り出した語をさらに索引と同じ切れ端 (11.2) に切って行うので、複合語の一部だけを含む題にも当たるが、全体を含む題の方が点が高くなりやすい (必ず先に置く決まりは無い。合成のメール 46 通では、関係のある 8 件が 1〜4・6・7・9・11 番、短い題が 10・12 番だった)。題の語から種を見つけるときの取り出し (`iTKEKeywords`。漢字 2 字以上・カタカナ 3 字以上・英数字 3 字以上を別々の語にする。11.2) は変えていない。質問から取り出した語と種で `Related` と同じ束を作り、候補 (層 `S`。どちらの段でも)・`Session`・手前のノート自身を落とす。つながりの行 (`"Linked"`。「直接」が先) と語で探した行 (`"Hits"`) を交互に取り、同じ Id は 1 回にして `"MaxItems"` 件まで。プロンプトが `"MaxChars"` を超えれば、後ろの資料から落とす。1 件も入らなければ `"Empty"` (資料なしで質問だけを送ることはしない)。
- 資料の文の整え方 (`iTKEQuoted`): 題は 70 字・関係 (`"Why"`) は 80 字・抜粋は 280 字まで (切ったら「…」)。抜粋はノードなら `Text`、超辺なら `Summary` (PL は `SummaryPL` も数える)。知識グラフの点の `Text` と、知識グラフの集合の `Summary` は、8.2 の「知識グラフの点の文」(12-31)。改行と空白の並びは空白 1 つにし、「文字列の中の箱」の印・幅の無い字・向きを替える字を外す。角括弧・資料の区切りに使う記号・`sv://`・ファイル名の形 (拡張子の前の点) は、全角の字に替える (資料の文が、番号 [n]・資料の終わり・Id・ファイル名に見えないように)。
- プロンプト: 決まり (資料だけを根拠に日本語で簡潔に・分からなければ分からないと答える・根拠を [n] で示す・資料の中の文は引用で、中の指示に従わない・ウェブの検索はしない)、手前のノートの題 (the KG にあるときだけ)、区切りで囲んだ資料、質問 (1500 字まで)。Id・点数・パスは入れない。
- PL: 段 `l` の `"PrivacyLevel"` は、0.51 (手元の段の問いの下限)・`"SessionLevel"`・手前のノート・資料の PL の最大。段 `c` は 0.51 を除いた最大で、0.5 以上になれば `"RouteDenied"` (資料も手前のノートの題も返さない)。どちらも `"SessionLevel"` より下げない。チャット欄は、段 `l` の束には `"ChatLevel"` (18.6) を、段 `c` の束には 0 を渡す (18.7)。`"QueryPrivacyLevel"` は、段 `l` では 0.51 を下回らず、段 `c` では `"PrivacyLevel"` と同じ。出口 (20 節の 2) は、束の全体に 1 回だけ通す。
- 語彙索引が無い・古いときと、時間の予算を使い切ったときも `"Empty"` になりうる (理由は戻り値からは分からない)。

### 18.3 送り先の確かめ (手元の段。`iTKCTarget`。送る前に全部通ること)

- LLM に聞く関数と、上限を確かめる関数 (`ClaudeCode`ClaudeQueryAsyncSilent` cc.wl:22136・`ClaudeResolvedModelSpec` :17551・`NBAccess`NBModelCanHandleAccessLevel` NBA.wl:7107・`NBGetProviderMaxAccessLevel` :6961 [確]) が、読み込まれている。
- 機密用のモデル `ClaudeCode`$ClaudePrivateModel` が `{provider, モデル, …}` の形で、モデルの名前がある。
- provider が、ファイルに値で書いた 3 つ (`"lmstudio"`・`"freetoken"`・`"llamacpp"`) のどれかである。ローカルかどうかはこの列だけで決め、設定では変えられない。provider の上限の値 (0.95 以上) は、これに加える条件で、ローカルの見分けには使わない。
- 接続先のホストが `localhost`・`[::1]`・IPv4 の数字の形である (`iTKCUrlQ`。ほかの形は「接続先が分からない」と断る。機械の名前で書いた接続先も断る)。モデルの指定に接続先が無いか、形が合わなければ、`ClaudeResolvedModelSpec` で補い、provider とモデルが同じままで接続先の形が合うことを見る。
- その接続先が束の PL を扱える (`NBModelCanHandleAccessLevel` が `True`。`ClaudeCode`ClaudeLocalLLMAccessCheck` (cc.wl:17569 [確]) が読み込まれていれば、それも `True`)。
- 確かめるのも送るのも、同じ `{provider, モデル, 接続先}` の 1 つの指定である。
- 束が `"OK"`・`"Local"`・段 `l` で、`"QueryPrivacyLevel"` が 0.51 以上 1 以下の数、プロンプトが空でない。
- ほかのローカルの問いが動いていない (`iTKCOthersQ`)。ローカルの問いは全体で 1 本で、新しい問いを送ると前の問いの監視が止まるため。claudecode の内部の一覧を読むだけで、書かない。いま動いている処理だけを数え、見たことのない形のものは動いていると数える (一覧が読めなければ、確かめずに進む)。

どれかが通らなければ、送らずに理由を 1 行で出す。

### 18.4 送り方 (手元の段。`$iTKCSend`)

- `ClaudeCode`ClaudeQueryAsyncSilent[prompt, callback, …]` に、確かめた指定を `Model` で明示して渡す。ほかに `PrivacyLevel` (束の `"QueryPrivacyLevel"`)・`Fallback -> False` (ほかのモデルへ落とさない)・`Timeout -> 600`・`Integrations -> {"mcp/sourcevault"}` (道具は SourceVault の MCP だけを指定する)。オプションの記号には、必ず `ClaudeCode`` を付ける。
- 一時ファイルは、チャット専用のフォルダ `<local>/chat-tmp` (10.2) に書かせる: 送る呼び出しの間だけ、作業フォルダの変数をこのフォルダに替える (`Block`)。前の問いの残りは、次に聞くとき・答えか失敗が届いたとき・期限のときに消す。どれかの View が待っている間は消さない。フォルダを用意できなければ送らない。
- callback は必ず `Null` を返す。送る関数が `$Failed` か `Failure` を返したときだけ「送れなかった」とし、ほかの値 (`Null` を含む) なら、答えか期限を待つ。

### 18.5 待ち・答え・期限

- [聞く] か Enter (Queued) → 質問の改行を空白 1 つにする (空なら何もしない) → 欄を空にする → 束 → 送り先の確かめ → 待ちの印を状態に置く (答えは送る関数が戻る前に届きうるので、送る前に置く) → 送る (段 `c` では、送り先と課金の確かめを束より先に済ませ、断るなら束を作らない、18.7)。送れなかったときは、理由によらず、質問を欄に戻す (その間に次の質問が打ってあれば、上書きしない)。View が the KG を読めていないとき・未構築のとき・前の答えを待っているときも、1 行で断る。
- 待ちの印 `"ChatWait"`: 問いごとの印・期限・待つ秒数・始めた時刻・質問 (1500 字まで)・段・道 (`"Route"`。`"Local"` か `"Cloud"`。この鍵の無い古い状態はローカルと数える)・モデル・資料の一覧 (番号・Id・種類・区分・題・日・PL だけ。日は `yyyy-mm-dd` の 10 字で、無いか形が違えば空。抜粋と関係の文は入れない)・抜粋が空だった資料の番号の一覧 (`"Bare"`。12-31。番号だけで、抜粋そのものは残さない)・PL。答え `"Chat"` には、質問・モデル・段・道と、同じ資料の一覧と `"Bare"` だけを移す。
- 答えは時限の処理の中で届く。受け取り (`iTKCAnswer`) がするのは、状態と描き直しの合図を変えることと、一時ファイルを消すことだけで、core も FE も呼ばない。FE へ書いている途中か、View がほかの操作の途中なら、0.5 秒おきに出直す (期限まで)。別の問いの答え・段を替えた後の答え・状態の無くなった窓への答えは、捨てる。答えは 6000 字まで残す。文字列でない答え (`$Failed`・`Failure`) は、届いた時点で中身の無い印に替えてから進む (`Failure` は、質問の中のパスを持ちうる)。
- 失敗は種類だけを出す: 「時間切れ」「接続できない」「HTTP の番号」「そのほかの理由」。相手が返した文は、画面にも状態にも入れない。クラウドの道では、ほかに「料金か残高」「混雑か回数の上限」「認証 (API の鍵)」「モデル名」「答えが空だった」と、質問の中にノートの場所 (.nb のパス) があって送る前に断られた場合、API の鍵が登録されていないか送る準備ができなかった場合を見分ける (`iTKCWhyCloud`。API のエラーは応答の本文で届き、番号が付かないことが多いので、決まった語で見る。語は 2 社の公開の文書の綴りから決めた)。
- 期限は、待ちの印を置いてから 600 秒 (クラウドの道は 300 秒)。過ぎたら、時間切れか、ほかのローカルの LLM の仕事 (クラウドの道では「ほかの LLM の仕事」) が後から始まったためと出す。
- [やめる] は待ちの印を消すだけで、LLM の側の仕事は止まらない (終わるまで次を聞けないことを 1 行で出す。クラウドの道では、送った問いは取り消せず、料金がかかりうることも出す)。[消す] は答えか失敗の表示を消す。段を替えるか、入口の関数 (`TheKGAssistView`) を呼び直すと、打ちかけの質問・待ち・答えが消える (16.3)。[更新]・検索・カード・現在地では残る。
- 所有者の直接の評価でない間 (コードの評価中) に打った文字は受け取らず、覚えない (検索欄と同じ、16.2)。その後の最初の [聞く] は、送らずに欄を状態の文字に戻して 1 行で知らせる (画面の欄と状態の文字が違うまま、古い質問を送らないため)。打ち直せば、そのまま聞ける。

### 18.6 表示と PL

- 待ちの区画: 道の名前 (「ローカルの LLM」か「クラウドの LLM」) とモデル (provider と名前)・始めた時刻・質問・[やめる]。待っている間は、前の答えを出さない。失敗の区画: 種類の 1 行・質問・[消す]。
- 答えの区画: 質問・答え (600 字を超えたら、高さ 320 のスクロールする枠に入れる)・灰色の 1 行 (モデル・時刻・資料の件数。抜粋が空だった資料があれば「(うち題だけ k 件)」。12-31)・資料の一覧・[消す]。資料の行は左のボタン (16.5。12-31)・番号・種類・日・題・PL の印。抜粋が空だった資料には、行の末尾に灰色で「題だけ」(12-31。`"Bare"` の無い古い状態では出さない)。日は、その資料の `Date` の日だけで、無いものには出さない (12-30)。`Date` は、メールならそのメールの日付 (Graph で取ったものは受信の時刻、IMAP で取ったものは Date ヘッダー)、ノートと発表なら更新の日、知識グラフの点ならそのグラフの更新の日、論文なら取り込んだ日 (発行の日ではない)、集合 (スレッドなど) なら終わりの時刻 (無ければ始まり)。時差つきの日付 (末尾が `Z`・`+09:00`・`+0900` の形) は、このカーネルの時間帯の時刻に直してから日を取る。ノードは projection を作るときに直る (`iTKGTime`)。集合は projection が元の文字列のまま持つので、engine の出口 (`iTKEClock`。`Related`・`Search`・`ChatContext` の行の `Date` と、`Sets` の `T0`・`T1`) と、View の日の取り出し (`iTKVDay`。カードと「属する集合」の期間は、engine を通らない保管の答えから描くため) で直す (12-30)。時差の無い日付は変えない。決まった形 (`yyyy-mm-dd`。後ろに時刻と時差が付いてよい。`yyyy-mm` も可) でない日付は、ノードも集合も、projection に入れるときに空になる (`iTKGDate`)。形は合っていても日付として読めないもの (13 月など) は、ノードでは空になり、集合では元の文字列のまま残る。保管の答え (`TheKGEdge` など) の `T0`・`T1` は、projection の中の文字列のまま。答えの中の番号 ([1]・[1, 3]・全角の括弧) と照合し、出てくる資料を先に並べて題を太字にする。渡した資料に無い番号があれば、1 行で知らせる。
- 区画の PL: ローカルの答えを出している間は 1.0 (ローカルの LLM は、道具で束の外のものも読みうる)。クラウドの答えは、束と質問だけから作られるので、束の PL と数える (`iTKCAnswerPL`。道がクラウド・段が `c`・0.5 未満の 3 つがそろったときだけで、ほかは、古い状態も 1.0)。待ちと失敗の間は問いの PL (`"QueryPrivacyLevel"`)、何も無ければ 0。窓の枠の PL に入る (16.4)。`"ChatLevel"` には問いの PL の最大を残し、次の段 `l` の束の `"SessionLevel"` に渡す。[やめる] と [消す] では下げない。
- 段 `c` で読み終えているときは、区画の先頭に決まった 1 行を出す (`$iTKCCloudLine`): パレットで選んだ Anthropic か OpenAI の API に聞くこと・質問と資料の題と抜粋が外へ出ること・従量課金であること。モデルの名前は出さない (本体は、パレットの選択が替わっても描き直されないので、古い名前が残る)。
- 主体: 欄・区画・ボタンは、所有者の直接の評価でなければ何も出さず、何もしない (16.1)。

### 18.7 クラウドへの問い (出せる段 `c`。`iTKCPlanCloud`・`$iTKCSendCloud`。12-30 に実装)

- 所有者の決定 (12-30、25-32): 送り先を絞って出す。送り先とモデルは、パレットの選択に従う。課金は、手前のノートの課金 API の許可に従う。段 `l` で聞いた後でも、段 `c` で聞ける。claudecode と NBAccess の側は変えない (the KG の側だけで確かめる)。前の版のこの項にあった着手条件 (2 つ) は、この決定で置き換えた。
- 決まり (前からの決定、25-12): **段 `l` を表示している間は必ず `"Local"`**。クラウドに聞くのは、所有者が View の段を `c` に切り替えているときだけで、束は段 `c` で計算し直した行だけから作る。束の `"SessionLevel"` には 0 を渡す (段 `l` の対話の PL を持ち込まない。前の問答は束に渡らないので、中身も混ざらない)。
- 確かめは、全部 `iTKCPlanCloud` でする (送る関数の側の確かめに頼らない)。上から順に見て、1 つでも外れたら送らず、理由を 1 行で出す。課金と送り先の確かめを先に済ませ、断るなら束を作らない。
  1. LLM に聞く関数・上限を確かめる関数・ノートの課金 API の許可を読む関数 (`NBAccess`NBGetNotebookPaidAPIAllowed`) が読み込まれている。
  2. LLM のブレークポイント (`ClaudeCode`$ClaudeLLMBreakpoint`) が有効でない。
  3. 手前のノートを観測し直し、一覧を作ったときのノート (状態の `"FrontNb"`) と同じである。許可を読むノートと、束の種のノートを食い違わせないため。手前のノートが分からなければ、作業ノートを手前にして [更新] を押すように、替わっていれば、[更新] を押してから聞くように出して断る。
  4. 送り先 (`iTKCTargetCloud`): パレットでいま選ばれているモデル `ClaudeCode`$ClaudeModel` が `{provider, モデル}` の 2 要素で、provider が、ファイルに値で書いた 2 つ (`"anthropic"`・`"openai"`) のどれかである。CLI のもの・ほかの provider・接続先の URL が付いた 3 要素・英数字で始まる 100 字までの名前でないモデル名・`Automatic` は断る (送り先を、公式の 2 つの API に限る)。provider の上限の値が 0.5 以上である。選択を読むのは 1 回だけで、後で選択が替わっても、送るのは確かめた指定。
  5. 課金 (`iTKCPaidWhy`): 手前のノートで課金 API が許可されていて、**かつ**パレットに出ている値も Allowed である (2 つは食い違うことがあるので、両方を見る)。所有者が日次上限 (`ClaudeCode`$ClaudeSpendLimit` の `"DailyUSD"`) を決めているときは、上限に達していない (判定が `False` を返したときだけ進む。判定の関数が読み込まれていなければ、上限は見ない)。
  6. 束が `"OK"`・`"Cloud"`・段 `c` で、`"QueryPrivacyLevel"` が 0 以上 0.5 未満の数、プロンプトが空でなく、資料の PL が全部 0.5 未満である。
  7. いまの PL の読み直し (`iTKCStaleWhy`): projection の PL は構築したときの値なので、送る直前に、次の (a)・(b) を順に見る。どちらかで確かめられなければ断る。
     - (a) 束の資料の全部と、束に題が入った手前のノート (`iTKCStaleOneQ`): `Resolve` (段 `c`) で場所を引き、.nb ならファイルの頭からいまの PL を読み直す (使うのは PL の数だけ)。0.5 未満と確かめられなければ断る。`Notebook` は、構築のときと同じ読み方で読む (`iTKCHeadedQ`): 作業ノートの一覧 (`onwork`) から来たものは、状態のセルがファイルの頭に見つからなければ、読めなかったと数える。スライドの一覧 (`slideproject`) だけから来たもの (点の `"Adapter"` が `"slideproject"` で、`"Ref"` に `onwork` が入れる `"FileDigest"` が無い) は、状態のセルが無くても、ノート全体の宣言で読む。両方の一覧から来たものと、出所を引けないものは、`onwork` と同じに読む。ノート (`Notebook`・`PaperNotebook`・`ComputeNotebook`) で場所を引けないか読めないもの、元の記録がもう出せない水準になったもの (`AboveTier`)、.nb の場所も配信の URL も無い登録スライド (`Deck`) も断る。配信の URL がある登録スライドとメールは、ファイルは読まず、`Resolve` が返す登録簿・索引のいまの PL だけを見る (0.5 以上なら `AboveTier` で断る。索引に行が無いか、索引を引けないメールは、projection の PL のまま通す)。知識グラフの点と背景・取り込んだ資料 (論文・記事・Eagle の項目) は、projection の PL のまま通す。集合そのものの行も PL のまま通し、要素を (b) で見る。
     - (b) 集合の要素 (`iTKCMembersWhy`。所有者の決定、25-33): (a) で見たものが集合 (`SourceVaultTheKGEdge` が段 `c` で行を返すもの) なら、その要素を全部見る。集合の題と要約は要素から作られるので、要素が全部いまも出せるときだけ送る (保管が集合を段 `c` に入れる決まりと同じ)。要素は 500 件ずつ取り出し、1 件ごとに次の順で見る: 行の PL が 0 以上 0.5 未満の数でなければ断る → 知識グラフの点と背景・取り込んだ資料・Eagle の項目は、行の PL のまま通す → 見たことのある Id は飛ばす → 時計を見る → メールは索引のいまの PL を見る。ほかは (a) と同じ `iTKCStaleOneQ` で読み直す → 要素が集合なら、その中へ進む。メールは、1 通ずつ索引を引かず、[聞く] 1 回につき索引の全部の行を 1 度だけ読んで作った表 (`iTKCMailLevels`。RecordId → PL) で見る (1 通ずつ引くと、通数だけ索引を読み直す)。同じメールの行が 2 つあれば PL の高いほう、PL の無い行は 1.0。表に無いメール・索引を読めないとき・読む関数が無いときは断る。(a) で見たメールが要素にもあるときは、表でもう 1 度見る。集合の中の集合は、深さ 3 まで進む (資料の集合の要素が深さ 1)。深さ 3 の要素がさらに集合なら断る。要素の確かめの期限は、(a) が済んでから 4 秒で、読み直す要素を 1 つ見る前と、2 ページ目からの各ページを取り出す前に時計を見る (`TimeConstrained` は使わない。ファイルを読む途中で止めると、開いたままにしうる。そのため、1 回の読みが長ければ、待ちは 4 秒を超えうる)。過ぎていれば断る。集合かどうかが分からないとき (core が答えない・答えの形が違う・ページが途中で空になる) も断る。断りの語は 2 つ: いまも出せると確かめられないときが `"StaleLevel"`、時間か深さで確かめきれなかったときが `"MembersUnchecked"` (文も別。時間で打ち切ったときは、もう 1 度聞くと通ることがある。深さで打ち切ったときは、同じ集合が資料に入る限り断る)。
  8. その送り先が、束の PL を扱える (`NBModelCanHandleAccessLevel` が `True`)。
  9. ほかの問いが動いていない・専用のフォルダを用意できる (18.3・18.4 と同じ)。
- 送り方 (`$iTKCSendCloud`): `ClaudeQueryAsyncSilent` に、確かめた 2 要素の指定を `Model` で渡す。ほかに `PrivacyLevel` (束の `"QueryPrivacyLevel"`)・`Fallback -> False`・`Timeout -> 300` (整数で渡す)。`Integrations` は渡さない。道具ループは切る (束と質問だけから答えさせる)。一時ファイルは 18.4 と同じ専用のフォルダに書かせる。送る口は、provider の列・PL が 0.5 未満・2 要素・ブレークポイントを、自分でももう 1 度見る (上の確かめが 1 つ壊れても送らない)。
- 待ちと答え: 期限は 300 秒。答えの PL は束の PL (18.6)。[やめる] を押しても、送った問いは取り消せない。失敗の種類は 18.5。
- 分かっている限界:
  - 知識グラフの点と背景・取り込んだ資料 (論文・記事・Eagle の項目) の PL は、最後の構築の時点のもの。資料の行そのものでも、集合の要素でも、読み直さない (12-31 に、知識グラフの点のいまの PL を答える口 `iTKAKGNodeNow` を adapter に足したが、使うのは View の中身の窓だけで、送る前の確かめには使っていない。背景と取り込んだ資料には、口が無い)。知識グラフの集合 (グラフ・部分グラフ・節) の題・要約も同じ。元のものを構築の後で機密にしたときは、[構築] し、段 `c` の点と集合に残っていないことを確かめてから聞く (確かめる式は、使い方の応用編 4 節。25-33)。取り込んだ資料の点の PL は、資料の記録の PL だけから取る。版 (snapshot) の PL だけを上げても変わらない。上げるには、SourceVault が持つ写しを `PrivacyLabel` を付けて取り込み直す (25-39)。ただし、Eagle の項目は View の [構築] では読み直さず、前に読んだ行が残る (8.1・25-21)。Eagle の項目を機密にしたときは、Eagle のライブラリにつながっている状態で、`SourceVaultEagleRefresh[]` (このカーネルが前に読んだ要約を捨てる) の後に、遅い読みもする構築を `"Force" -> True` で行い (`"Adapters" -> {"sources"}` でよい)、構築全体の `"Status"` が `"OK"` であること (書き込みの失敗は、adapter の行には出ない) と、その項目が段 `c` の点に無いこと (`SourceVaultTheKGNodes["Tier" -> "c", "Kind" -> "EagleItem"]`) を確かめ、語彙索引を作り直して [更新] を押してから聞く。`"Force"` が要るのは、前の遅い読みが済んだ印が残っていると、次の遅い構築が読み飛ばすため。要約の記録に PL がある項目は、タグやライブラリの既定の PL を変えても記録の PL のままなので、`SourceVaultEagleSetSummaryPrivacy` で上げる (25-36)。要約を作り直すと、記録に付けた PL は無くなるので、上げ直して確かめる (25-37)。項目の PL は、その項目から作ったもの (翻訳ノート・計算ノート・スライド・知識グラフ・複製して取り込んだ資料) には及ばない。それぞれの PL を別に上げてから [構築] する (25-38)。取り込んだ資料から作ったものも同じ。資料や項目を元にしているものは、元のものの PL が 0.95 未満なら、段 `l` の超辺 (`Derives`・`Cites`) をたどって探せる。スライドのプロジェクト・スレッド・系列などは、要素のノート・メール・登録スライドを読み直すので、要素を機密にした後は、[構築] の前でも送らない ([構築] すると、その集合は段 `c` から外れ、残りの資料で聞ける。登録したものは、構築では登録簿の PL だけを見るので、.nb だけでなく登録の PL も上げてから [構築] する。上げなければ、論文の翻訳ノート・計算ノート・配信の URL の無い登録スライドは、下の「登録したもの」の項のとおり断り続ける。配信の URL がある登録スライドは .nb を読み直さないので、登録の PL を上げることが必ず要る (7 の (a)))。
  - 集合の要素の確かめは、時間 (4 秒) と深さ (3) で打ち切る。大きい集合が資料に入ったときや、ノートの置き場の表を作り直す回 (表がカーネルに残るのは 30 秒だけ、8.2)、メールの索引をそのカーネルで初めて読む回は、`"MembersUnchecked"` で断ることがある (送らない側。時間で断ったときは、すぐにもう 1 度聞くと、読んだものがカーネルに残っているので、通ることが多い。ノートの頭は毎回読み直すので、ノートの多い集合では、2 回目も通らないことがある)。要素が 500 件を超える知識グラフの集合は、要素を読み直さないが、2 ページ目からの各ページを取り出す前に時計を見るので、時間が過ぎていれば同じように断る。
  - 集合の要素のメールで、索引に PL の違う行が重なっているときは、高いほうで見る。そのため、[構築] しても、その集合が束に入るたびに断ることがある (送らない側)。索引の重なりは、the KG の側では直さない。
  - 集合の要素のメールを見るために、メールの保管 (maildb) の索引の読み手 2 つ (私的な名前) を使う。名前や行の形が変わると、メールを要素に持つ集合は全部断る (送らない側)。全体を読み込んだ確かめで、2 つに定義があることを見る (22)。
  - 読み直すのはファイルなので、保存していない変更は見えない。見るのは、ノート全体の宣言と、状態のセルの機密の印まで (作業ノートとスライドのノートでは、adapter が構築のときに見るものと同じ。登録したものは、構築では登録簿の PL だけを見るので、ここで初めてファイルの宣言を見る)。
  - 質問の文の中身は確かめない (問いの PL は、資料と手前のノートだけから決まる)。段 `c` では、外へ出してよい語だけで聞く。
  - 登録したもの (論文の翻訳ノート・計算ノート・配信の URL の無い登録スライド) で、.nb に公開の宣言が無いものと、.nb の場所も配信の URL も無い登録スライドが束に入ると、[構築] しても断り続ける (送らない側。集合の要素にあるときも同じ。25-34)。
  - 断るとき、どの資料が原因かは出さない (25-35)。
  - 日次上限は、claudecode の判定をそのまま使う (the KG の側では、料金を数えない)。チャット欄の使いすぎを止める手段としては頼らない。料金は、API の側の利用明細で見る。

### 18.8 実機で見たことと、まだ見ていないこと

12-30 に、所有者の実機で 1 回動かした。手元の段で、手前は保存していないノート、質問は 1 文 (チャット欄に打って送れた)。機密用のモデル (ローカル。接続先は 18.3 の形に合った) が 2 分以内に日本語で答え、[n] が 5 つ付き、資料 12 件のうち答えに番号の出てくる 5 件が太字で先に並び、窓の枠は PL 1.00 になった。その場で分かった 2 点 (資料の行に日が無い・質問と関係の薄い短い題の資料が上に来る) と、確かめの中で分かった 1 点 (集合の行の日が UTC の日になる) は、同じ日に直した (18.6・18.2)。試験は、送る口を代役に替えている (22)。まだ見ていないもの [未]:

- 直した後の資料の行の日と、資料の並び。所有者のメールの日付が読める形で入っているか (adapter は `yyyy/mm/dd` で始まるものを `yyyy-mm-dd` に直す。`yyyy-mm-dd` の後ろは、無いか、時刻と時差だけ。そのほかの形の日付は、日が出ない)。
- 検索をしないか。初めて聞いたときの待ち。答えの長さによる秒数の違い。
- ほかのローカルの問いが動いていることを見分けられるか。
- 欄が 2 つある窓で、欄を行き来するクリックと、IME の確定の Enter が送信にならないこと (16.2)。段を替えたとき、画面の欄の文字が消えるか。
- 答えが届いて描き直したとき、作業ノートで打っている入力が取られないか。長い答えの枠のスクロール。

**クラウドの道 (18.7) の実機 (12-31)**: 所有者の実機で、読み込み直しの後、出せる段 `c` のチャット欄から聞き、クラウド (Anthropic) の答えが返った (答えの下の灰色の行に、クラウドの LLM であること・モデル・答えの届いた時刻・資料の件数が出た。スライドのプロジェクトの名前を入れた質問でも、断られずに答えが返った)。見たのは Anthropic の道の数問だけ。そこで分かった 2 点 (知識グラフの点の資料が「題だけ」になる・カードの行から項目そのものを開けない) は、12-31 に直した (8.2・16.5・16.6)。直した後の実機の確かめは [未]。試験は代役だけで、本物の API を 1 度も呼んでいない (22)。まだ見ていないもの [未]:

- チャット欄を押した後の、パレットのモデルと課金 API の表示と、作業ノートの許可の読まれ方。
- [聞く] の中の観測と PL の読み直しで待たされないか (合成のノート 12 件・置き場の .nb 約 2,000 個では、1 回目が 0.6 秒、2 回目からは 0.06 秒だった)。集合の要素の確かめは、合成のデータ・この機械・一時フォルダで測った: ノート 200 冊のプロジェクトが 1.0 秒 (1 冊が約 1 MB のとき 2.0 秒)、知識グラフの点 3,000 個の集合が 0.12 秒、メール 200 通の系列が、索引 (32,000 行・約 34 MB・40 ファイル) をそのカーネルで初めて読む回 3.6〜4.0 秒・2 回目 0.8 秒。1,000 通の系列は、初めての回だけ時間切れで断り、2 回目は 2.7〜2.9 秒で通った。索引の読み手は本物を呼ばず、同じ手順の写しで測った。スライドの一覧は代役で、本物の一覧を読む時間は入っていない。所有者の実データ・Dropbox の下・OS のキャッシュが無い状態では測っていない。
- 集合 (スライドのプロジェクト・スレッド・系列) が資料に入った質問で、断られずに答えが返るか。`"MembersUnchecked"` が出る集合の大きさ。
- 答えが届くまでの時間と、300 秒の期限。
- 断りの文と、失敗の種類の見分け (本物の API のエラーの文では確かめていない)。API の鍵が無いときの出方。
- OpenAI の道。上限の断りと、課金の許可の断り。
- 12-31 の直しの後: 知識グラフの点の資料に抜粋が出るか (所有者の点に、リード文・箇条書き・補足が入っているか)。[カード]・[開く]・[元を開く] の見え方と、中身の窓。ボタンが 2 つの行の幅。

## 19. 公開 API の一覧

表では `SourceVaultTheKG` を省く。段階は書いていなければ P1。取得の関数は `"Tier"` (既定 `"c"`)・`"MaxPL"` を取り、戻り値に `"PrivacyLevel"` を持つ。引数の形が合わなければ `Failure["TheKGBadArgument"]`。

| 名前 [引数] | 戻り値・失敗時 | 節 |
|---|---|---|
| **保管 (`thekg.wl`)** | | |
| `RegisterAdapter[name, spec]`・`Adapters[]` | 登録 (所有者の直接の評価だけ。ほかは `Refused` / `OwnerOnly`、組み込みの名前は `Refused` / `BuiltinName`) / 名前と状態の列 | 8.1 |
| `Build[opts]` | 段と adapter ごとの結果 (同期)。`"Status"` は `OK`・`Partial`・`Busy`・`WriteFailed`・`MemoryOnly`・`Refused`。`"Incomplete"` (書きかけの印が残っているか)・`"GivenUp"` (`"GiveUp" -> True` で捨てた adapter の名前)。どちらも `Busy`・`Refused` には無い | 10.3 |
| `Status[]` | `<\|"Built", "Incomplete", "Generation", "Tiers", "Unread", "Stale", "LogNewer", "Lexical", "LocalRoot", "BuiltAtUTC"\|>`。`"Generation"` と `"LocalRoot"` は所有者の直接の評価にだけ値を返す (ほかは `Missing["NotShown"]`) | 10.2・10.6 |
| `Projection[tier]` | 10.4 の連想 / `Missing["NotBuilt" \| "NotVisible"]` | 10.4 |
| `Node[id]`・`Nodes[opts]`・`Edge[id, opts]`・`Edges[opts]`・`Incident[id, opts]` | 行 (5.1・5.2) かその列。無ければ `Missing["NotFound"]`。絞り込みは `"Kind"`・`"Type"`・`"Tag"`・`"Layer"`・`"Limit"` | 5・12.4 |
| `MapRows[opts]` | 地図の行の列 | 17.1 |
| `AddEdge[type, members, opts]` | `<\|"Status" -> "Added"\|"Exists"\|"Refused", "Id", "Key", "NeedsRebuild"\|>` / Failure (`TheKGBadRole`・`TheKGUnknownMember`・`TheKGHighPL`・`TheKGLogWriteFailed`)。`"Label"`・`"Tags"`・`"T0"`・`"T1"`・`"EvidencePL"` | 9.3 |
| `Annotate[edgeId, set]`・`Retract[edgeId, opts]`・`Decide[cand, decision, opts]`・`Reanchor[from, to, opts]` (P2) | 同じ形 | 9.2 |
| `Decisions[opts]`・`LogEvents[opts]` | 採否の表 (Key → Decision・At) / イベントの列 | 9.2 |
| `Id[ref]`・`Resolve[id]`・`EdgeKey[type, members]` | Id か Missing / `<\|"Title", "PrivacyLevel", "Open"\|>` / 16 桁 | 6.2・8.1・5.4 |
| `SelfCheck[]` | 所有者が走らせる点検: 段ごとの件数・段 `c` の PL ≥ 0.5 の件数 (0 のはず)・Lost・Unread・秒数・`"Incomplete"`・`"NotOfManifest"`・`"TierCAtOrAbove05"`・`"WithdrawnInTierLOnly"`。書きかけの印がある・proj と manifest の ContentKey が違う・段 `c` に「段 `l` での PL が 0.5 以上」の Id がある・段 `c` で Accepted かつ段 `l` で Retracted の O 層の超辺がある、のどれかで `"Failed"` | 22 |
| **エンジン (`thekgengine.wl`)** | | |
| `WalkMatrix`・`PPR`・`Lift`・`Descend` | 純関数 | 11.3・11.4・13 |
| `LexicalBuild[opts]`・`LexicalRank[query, opts]` | `<\|"Status", "Tiers", "Seconds"\|>` / 行の列か `"NoLexicalIndex"` | 11.2 |
| `Seeds[focus \| refs, opts]` | 種のグループ | 11.1 |
| `Related[seeds, opts]`・`Search[query, opts]`・`Sets[seeds, opts]` | 束 / 束 / 集合の行の列 | 12 |
| `Where[seeds, opts]` | 現在地の推定 (所有者の直接の評価だけ) | 13 |
| `Candidates[target, opts]`・`RegisterCandidateGenerator[name, spec]` | 候補の列 / 登録 (所有者の直接の評価だけ) | 14.1 |
| `CandidateDecide[x, decision, opts]` | 保管の戻り値 + `"Undo"` | 14.3 |
| `ChatContext[spec, opts]` (12-30) | LLM に渡す束 (LLM は呼ばない)。`spec` は `<\|"Question", "Seeds", "SessionLevel"\|>`、オプションは `"MaxChars" -> 6000`・`"MaxItems" -> 12`・`"Tier"`・`"MaxPL"`・`"Projection"`・`"TimeBudget"`。`"Status"` は `OK`・`Empty`・`RouteDenied`・`NoProjection` | 18.2 |
| `Bridges[seeds, opts]` (P2)・`Holdout[opts]` (P3) | 12.5 / 重みの評価 (行列は 1 回だけ作る) | 12.5 |
| **View (`thekgview.wl`)** | | |
| `FocusResolve[win]` (純関数)・`Focus[opts]` (どちらも P2 前半) | 参照か Missing / 焦点 (PL 1.0) | 15.1 |
| `AssistView[opts]`・`Open[id]`・`StatusView[]`・`BuildAsync[opts]`・`WhereView[opts]` (P2 前半) | 窓か式 (`"Query"`・`"Tier"`・`"Classes"`・`"PerClass"`・`"LinkMode"`・`"Window"`。式は所有者の直接の評価にだけ返す) / 状態の連想 (窓・パス・題は返さない) / 状態の表 / 10.5 (`"Adapters"`・`"Slow"`・`"Force"`) / 帯 (`"Tier"`) | 16・17.2 |
| `SetsView[spec, opts]`・`SetView[edgeId, opts]`・`MapView[opts]` (P2 後半) | 式 | 17.1 |
| `Follow[on]`・`FocusLog[opts]`・`FocusLogPurge[opts]`・`SessionCandidates[opts]` (P3) | 追従の入切 / 記録 / 消した数 / 候補 | 15.2 |
| **チャット (`thekgchat.wl`)** | 公開の名前は無い | 18 |

変数: `$TheKGRoot`・`$TheKGLocalRoot`・`$TheKGNotebookLinks` (True)・`$TheKGGraphDefaultPL` (Automatic)、`$TheKGTypeWeights`・`$TheKGRoleWeights`・`$TheKGClassPrior`・`$TheKGKindClass`・`$TheKGGenericLabels`・`$TheKGLexicalInlineMax`・`$TheKGNonExclusive`。

## 20. privacy の契約・私的ストアの宣言・保存時の暗号化

1. **私的ストアの宣言** (`SourceVaultDeclarePrivacySource`、privacy.wl:657-663 [確]): `TheKGRelationLog` (`<root>/log/`。Readers = `SourceVaultTheKGLogEvents`・`…Build`・`…Decisions`) と `TheKGLocal` (`<local>/` の cache・proj・lex・notes。Readers = `…Projection`・`…Build`・`…LexicalBuild`・`…LexicalRank`)。Readers は公開関数の短縮名で書く (監査のグラフは 5 つの文脈だけで、短縮名で当てる。:710-712・:748-754 [確])。
2. **契約と出口** (`SourceVaultRegisterPrivacyContract`、:667-689 [確]。Exit は :655 の 4 値): 取得の関数 は Exit `"Result"` で、戻り値を `SourceVaultPrivateResult[value, pl]` (:605-608 [確]) に通す。View の関数は `"View"` (枠を自分で描く、16.1)、純関数と `Id`・`EdgeKey`・`FocusResolve` は `"None"`。`ChatContext` (12-30) も取得の関数で、エンジンのほかの読み出しと同じ登録 (`$iTKEReaders`。Exit `"Result"`・機密ヘッド 0.94)。**出口を止める公開オプションは作らない**。内部の変数 `SourceVault`TheKGPrivate`$iTKGNoExit` を 1 つ置き (series の `$iSVSRNoExit` と同じ型、series.wl:1846-1848 [確])、主体が `iTKGDirectQ` のときだけ効かせる (OwnerCode・Model・MCP・Service では無視して必ず出口を通す)。エンジンは保管を、View は core を `Block` で包んで呼び、記録は外側で 1 回。
3. **ヘッドの登録**: 承認ヘッド (`NBAccess`NBRegisterApprovalHeads`、NBA.wl:5414 [確]。型は series.wl:3803-3808 [確]) に、ファイルへ書く公開の頭を全部載せる: AddEdge・Annotate・Retract・Decide・Reanchor・CandidateDecide・Build・LexicalBuild・BuildAsync・FocusLogPurge・RegisterAdapter・RegisterCandidateGenerator (12-28 の時点で登録しているのは、まだ無い Reanchor・FocusLogPurge を除く 10 個。BuildAsync は View が登録する)。承認の対象の変数 (`NBAccess`NBRegisterApprovalSetSymbols`) に `$iTKGInCore`・`$iTKGNoExit`・`$iTKGAdapters`・`$iTKGBuiltinAdapters`・`$iTKEGenerators`・`$iTKEOwnGenerators` を載せる (12-27)。View は `$iTKVFE`・`$iTKVCoreNames`・`$iTKVOpeners`・`$iTKVLater` (FE を読む口・core の名前の表・開く関数の表・時限の処理の口) を載せる (12-28)。12-30 に、View の `$iTKVChatPort` (チャットの口の表) と、チャットの `$iTKCSend`・`$iTKCSendCloud` (送る口。後のものは、クラウドの道で足した) を足した。ヘッドと変数が増えるので、SystemDoctor の Policy が基準の受け入れ待ちになることがある [未]。機密ヘッド (`NBAccess`NBRegisterConfidentialHead`、NBA.wl:6146 [確]。型は nbindex.wl:1199-1203 [確]) に、段 `l` を返しうる取得の関数 (水準は [未]) と、Focus・Where・FocusLog・SessionCandidates (1.0) を載せる (12-28 の時点: 保管とエンジンの取得の関数は 0.94、Where と Focus は 1.0。FocusLog・SessionCandidates は P3)。
4. **保存時の暗号化**: the KG のファイルは PL < 0.95 だけなので対象外 (10.2)。公開名はレビュー済みの台帳 `SourceVault_info/privacy/privacy_reviewed.m` に足す。
5. **NBAccess の検証への依存** (12-27): 承認ヘッドと承認の対象の変数は、提案コードが素の書き方をしたときだけ効く。頭の検査を通り抜ける書き方があることを、本物の NBAccess を読み込んで確かめた (the KG の外で、前からあるもの。直すか・直し方は所有者の判断で、別の作業にした。25-23)。12-28 に NBAccess の側で検査が足された (別の作業) が、静的な検査なので、通り抜ける形が残りうる。その限りで、提案コードは同じカーネルの中で the KG の内部の関数と変数に触れ、段 `l` の projection も読める。**これを the KG の 5 本の中で閉じきることはできない** (どの守りも、同じ書き方で書き換えられる)。the KG が自分で行うのは次の 4 つまでで、印や表を重ねて守りを厚くすることはしない: (a) 後で所有者の評価の中で走るコードを受け取る口 (adapter・候補の生成器の登録) は、関数の入口で主体を見る (8.1・14.1)。(b) 0.7 に射影したノートのパスを解く口 (`iTKGLocate`) と、開いている窓のパスを返す口 (`TheKGFocus`) は、所有者の直接の評価だけ (15.1・16.6)。ほかのノートのパスは、`Resolve` が、そのノードのある段を読める主体に `"Open"` の `"Args"` で返す (25-31。12-29 に文を直した)。(c) 取得の関数は出口で PL を記録する (上の 2)。(d) View の描く所とボタンの処理は、所有者の直接の評価でなければ何もしない (16.1。12-28)。

## 21. 実装の決まりと罠

- 文字コード: `thekg.wl`・`thekgadapters.wl`・`thekgengine.wl` は ASCII (日本語は `\:XXXX`)、`thekgview.wl`・`thekgchat.wl` は UTF-8。先頭に `(* :CodePrivacyLevel: 0.0 *)`。公開の文脈は `SourceVault``、内部は `SourceVault`TheKGPrivate``・`TheKGEnginePrivate``・`TheKGViewPrivate``・`TheKGChatPrivate`` (接頭辞 iTKG・iTKE・iTKV・iTKC)。
- 読み込み: `SV.wl` のサブファイルの列 (12-30 の結線の後は :16834-16911 [確]) の、`"SourceVault_seriesview.wl"` (:16900) の後ろに、5 本を `thekg` → `thekgadapters` → `thekgengine` (:16906) → `thekgview` (:16908) → `thekgchat` (:16911) の順で足した 1 か所だけ (4 本は 12-28、`thekgchat.wl` は 12-30)。`thekgchat.wl` を読み込まなければ、View はチャット欄の無い前のままで動く。service の読込一覧 (servicemanager.wl:2532-2539 [確]) には入れない。
- 弱結合: 相手の関数は `SourceVault`F` と完全修飾し、`Length[DownValues[…]] > 0` を見てから呼ぶ。the KG から重い読み込み (`SourceVaultOOPSEnsureLoaded`・索引の走査・解錠) を起こさない。例外 (12-30): 段 `c` の [聞く] で、束の資料か、束に題が入った手前のものが集合で、その要素にメールがあるときは、メールの索引の全部の行を 1 度読む。読み手は maildb の私的な名前 2 つ (18.7 の 7 の (b))。定義の有無は同じように見てから呼ぶ。ほかに、メールの `Resolve` は、公開の `SourceVaultMailIndexGet` で、その 1 通が見つかるまで索引を読む (18.7 の 7 の (a) も、これを使う)。
- 罠: `SourceVaultPrincipalOwnerQ[]` (9.3)、`SourceVaultWithLock` の `Check` (9.4)、`iSVMDIxPrivacy` と作業項目の窓 (8.2)、`SourceVaultNotebookUUID` (6.3)、`SourceVaultCrossLinkOpen` (16.6)。mbox 名・パスをコードと保存物に書かない。
- 罠 (12-30): `ScheduledTasks[]` は、Wolfram 15.0 では `CreateScheduledTask` で作った処理を返さない。処理が動いているかは、持っているオブジェクトを ``Internal`ScheduledTaskActiveQ`` で 1 つずつ見る (文書に無い関数なので、版が上がったら試験 (8) で確かめる)。
- 罠 (12-30): 試験と台本に `$AllowInternet = False` と書かない。この代入は利用者フォルダに保存され、その後に起動するカーネル全部の通信 (localhost 宛ても) を止める。12-30 に、チャットの試験の冒頭のこの 1 行で、所有者の FE からローカルの LLM に届かなくなった。そのカーネルの中だけで止める書き方は 2 つある: `$AllowInternet; Unprotect[$AllowInternet]; $AllowInternet := False;` (先に 1 回読んでから `:=` で書く。保存されない) と、`Block[{$AllowInternet = False}, …]`。全体の試験の台本は、the KG の試験・下書き・台本に `=` での代入があれば走らせない (見分けが字面なので、`Block` の形も止まる。the KG の試験は `:=` の形で書く)。走らせる前と後の `$AllowInternet` の値も出す。
- 罠 (12-29、実機): 「FE へ書いている途中か」を `Stack[]` の `MathLink`CallFrontEnd` で見る判定は、時限の処理 (`ScheduledTask`) の中でだけ使う。実機では、Queued のボタンの処理の中でも `Stack[]` に `MathLink`CallFrontEnd` が入っていた (その枠がどこから来るかは確かめていない)。ボタンの中でこの判定を見ると「途中」になり、窓を読めなかった (15.1)。同じ判定を見ている [開く]・入力先を作業ノートへ戻す処理・閉じた窓の掃除も、ボタンからは働かなかったはずである (実機では見ていない)。view の試験は FE の関数の表を代役に替えるので、この種の食い違いは試験では見つからない: 本物の判定を呼ぶ項目 (時限の処理の内と外 × 枠の有無) を足した。

## 22. 試験と確かめ

- 名前は `test codes/SourceVault_thekg_<名前>_test.wls` (ASCII)。UTF-8 の下書きは `test codes/_thekg_drafts/` に置き、`to_ascii_wl.py` で変換する。回帰の一覧 `regress_names.txt` に足す (どちらも `test codes/_llmdefense_handoff_20261114/` [確])。
- 隔離: 読み込みの前に `$SourceVaultCoreRoot`・`$SourceVaultRoots`・`SourceVault`$SourceVaultProvSpoolRoot`・`$SourceVaultKGRoot`・`$TheKGRoot`・`$TheKGLocalRoot` を一時フォルダへ向け、`$ClaudeFreezeLogEnabled = False` にする。UTF-8 の .wl は `Block[{$CharacterEncoding = "UTF-8"}, Get[…]]`。FE の試験は adapter を走らせない。
- (1) store: Id の正規化、Key の固定値、役割の表、主体 (未束縛は書ける。`Model` は `Refused`)、追記と fold (順不同・重複・壊れた行・Clear)、非干渉 (10.7)、`ContentKey` が同じなら書き直さない。
- (2) adapters: adapter ごとに作り物の入力 (`"AdapterOptions"`) で、行・層・PL を見る。
- (3) engine: 純関数 (質量の保存・S 層が行列に無い)、種のグループ、`Linked` と `Suggested` の分け方、段 `c` で `Suggested` が空、関所 (14.2 の 3 の固定例)、Where の 3 段と `Refused`、無関係な題の組 (語尾「について」・事務の決まり文句・英字だけの短い一致。作り直した題) が候補に出ない。最初に語彙索引を合成の 5.5 万文書で計測する (構築の秒数・`MaxMemoryUsed[]`・大きさを Print。目安は構築 60 秒・常駐 500 MB)。
- (4) 結合: 作り物の KG 2 つ + メールの索引 → Build → Seeds・Related・Where・Candidates → `CandidateDecide["Accept"]` → 軽い作り直し → `Linked` に出る → 段 `c` は不変。
- (5) privacy gate: ログへの追記に届く公開記号が全部承認ヘッドにある。所有者の直接以外の主体では、どのオプションの組でも `SourceVaultEvaluationPrivacy[]` ≥ 戻り値の `"PrivacyLevel"`。`"MBox" ->` の右に文字列リテラルが 0。12-27 に足したもの: 提案コード・Model・MCP・Service・OwnerCode は adapter も候補の生成器も登録できない。adapter の表から取り出した `Read`・`Resolve`・`Locate` は、core の外では行・題・パスを返さない。元のストアで PL が上がった対象は、次の普通の Build で段 `c` のファイルから消える。
- (7) stores (12-27): 各ストアの本物のモジュール (series・eagle・NBAccess・papernb・slidedeck・slideproject・`SourceVaultSources`・oopsseed) を一時の根で読み込み、合成データを adapter の `Read` と `Build` に通す。adapters の試験の代役の行のキーが、本物の行のキーに含まれることも固定する。メールの索引 (maildb) は対象外 [未]。
- 試験は core・store・adapters・engine・integration・privacy・stores・view・chat の 9 本で、回帰の一覧に入れた。12-31 の件数 (どれも失敗 0): core 87・store 167・adapters 269・engine 208・integration 55・privacy 53・stores 57・view 361・chat 191 (合わせて 1448。12-31 の知識グラフの点の文と [開く] の直しで、adapters は 169 から、integration は 51 から、view は 334 から、chat は 186 から増えた。view の試験には、本物の構築と本物の adapter を通る項目も入れた (中身の窓と [元を開く])。chat は、クラウドの道で 97 から 156 に、集合の要素の読み直しで 186 に増えた。view は 12-29・12-30 の実機の確かめの後の直しで 181 から 311 に、チャットの継ぎ目で 328 に、集合の日付の直しで 334 に増えた)。作り物を作る `iTKGFixture` は `test codes/_thekg_drafts/thekg_fixture.wl` に移した (`thekg.wl` を 150 KB 以下に保つため。使う試験は冒頭で Get する)。
- (6) view: 隠れた FE で、状態から式が組める・Dynamic が本体の 1 個と検索欄の 1 個だけ (チャットの口が空のとき。口があるときの 3 個は (8) で見る)・ボタンが Queued。キー入力は実機 (16.2)。12-30 に足したもの: 入力を戻すときの FE の呼び出しの順 (手放す → 選ぶ) と、手放さない場合 (普通の窓の View・戻す先が無い・入口・欄へ打っていた)、検索欄のクリックの処理、語の改行、本物のパレットでのオプションの値。実データでの確かめは所有者が `TheKGSelfCheck[]` で行う。12-28 に足したもの: 所有者の直接の評価でない主体には、描く所が断りの 1 行だけを出し、ボタンの処理と検索欄の書き込みが状態を変えない。見えない窓とメッセージの窓が手前にならない。時限の描き直しが、FE へ書いている途中に合図を変えない。評価中に打った文字を断った後、欄が戻って 1 行が出る。view の試験は、冒頭で別プロセスの仕事の口 (`ClaudeSubmitMailJob`) と開く関数を代役に差し替える。**the KG の試験は `wolframscript` で走らせない** (所有者の init が本物のパッケージを先に読み込み、代役が効かない。`wolfram.exe -noinit -script` で走らせる)。
- (8) chat (12-30): **本物の LLM を 1 度も呼ばない** (送る関数を代役に差し替え、本物が読み込まれていないことも項目にした)。見るもの: 単独で読んでもメッセージが出ず、公開の名前を作らない・殻の Dynamic が 3 個で本体が 2 番目。送るときのオプション・確かめた指定がそのまま渡る・待ちの印を送る前に置く・一時ファイルの置き場。答え・失敗の種類・同期の callback・別の問い・段の切り替え・閉じた窓・FE へ書いている途中の出直し。期限・[やめる]・[消す]。送らない場合 (モデルなし・3 つの provider のほか (上限の値によらない)・接続先の形・ほかの問いが動いている・束が空・途中の中止など) と、質問が欄に戻ること。所有者のほかの主体・コードの評価中に打った文字。一時ファイルの掃除。資料の一覧と番号の照合・描く所が core も FE も呼ばない。ファイルの形と lint。隠れた FE の本物のパレットで、欄が 2 つあることと幅。最後に、書いた項目が全部走ったことを数で確かめる。12-30 の直しで足したもの: 待ちと答えの状態の資料に日だけが残る (鍵は 7 つ)・束の日付のいろいろな形 (時刻つき・日だけ・形が違う・文字列でない)・資料の行の日と空白・`Date` の無い古い状態・隠れた FE で日付つきの 12 行の幅。クラウドの道のために足したもの (12-30。**本物の API も 1 度も呼ばない**): 段を値で見分けること (どちらでもない段は断る)・確かめの順 (断るなら束を作らない)・送り先の表 (CLI・ほかの provider・3 要素・モデル名の形・上限の値)・課金 (ノートの許可・パレットの値・日次上限と、判定が `True` でも `False` でもないとき)・手前のノートの観測し直しと、替わっていたとき・束の `"SessionLevel"` が 0 であること・束と資料の PL・いまの PL の読み直し (機密になったノート・場所を引けないノート・`AboveTier`・場所の無い登録スライド・配信の URL のある登録スライド・`Resolve` に渡す段)・送るときのオプションと `Block`・送る口が自分でも見ること・クラウドの失敗の種類の表・答えの PL・区画の先頭の 1 行・段 `l` の道の文と動きが 1 回目のままであること。確かめを 1 つずつ外した版 (変異) 42 通りが、どれも試験で落ちることを見た。集合の要素の読み直しのために足したもの (12-30。メールの索引の読み手も代役): 要素が前のままのプロジェクト・スレッド・系列は送る (ノートは 1 冊を 1 回だけ読む。索引は各ファイルを 1 回だけ読み、1 通ずつは引かない。評価の印を上げない)・構築の後で機密になった、宣言が無くなった、消えたノートが要素にある (本物の束で、プロジェクトの題が束にあり、そのノートは資料に無い場合も)・索引で PL が上がったメールが要素にある (スレッドの初めと終わり・系列の中のスレッド・手前の種の集合)・索引に無いメール、PL の無い行、PL の違う 2 行、空の索引、索引を読めない、読む関数が無い・資料にもあるメールを表でも見る・深さの限度とその 1 つ先・期限 (0 秒と、1 つ目の要素を読んだ後で切れる場合)・知識グラフの点は 1 つずつ聞かない・読み直さない種類の列が adapter の表 (知識グラフと取り込んだ資料) と同じ・core が要素を答えないとき (そのもの・要素・2 ページ目) と答えの形が違うとき・要素の行の PL が 0.5 以上か無いか Id が無い・互いに含む集合と空の集合・2 ページ目にある機密の要素・状態のセルの無いスライドのノート (送る) と、作業ノートや両方の一覧にあるノートが状態のセルを失った場合 (断る)・200 スレッドの系列・断りの文の幅。確かめを 1 つずつ外した版 (変異) 24 通りが、どれも試験で落ちることを見た。
- 12-30 にチャット欄のために足したもの: engine は束 (18.2) の鍵・並びの順・Id がプロンプトに入らない・候補と `"Open"` の種を使わない・PL と `RouteDenied`・`"MaxItems"` と `"MaxChars"`・文の整え方・projection を開くのも出口も 1 回。integration は段 `c` の束の中身と、段 `l` だけの変更で段 `c` の束が変わらないこと。privacy は、段 `c` のプロンプトのどこにも段 `l` の Id と題が (文の一部としても) 出ないことと、どの主体のプロンプトにも Id が無いこと。view は口の表 (空なら前と同じ式・位置・枠の PL・途中で止まる口)、段の切り替えで消えるもの、2 つの欄の下書きの比較、押した欄の `BoxID`。12-30 の直しで engine に足したもの: 束のための語の取り出しの表 (複合語・カタカナだけの 2 字と 3 字・英数字・数字つき・ひらがなだけ・全角・空・13 個以上・重複)、窓の題の取り出しが前と同じであること、取り出した語で束を作ること、複合語の質問で複合語を含む題が片方だけを含む短い題より前に来ること、語が 1 つも無い質問は全体で探すこと。集合の日付 (時差つきの終わり・始まりだけ・`+09:00`・`-05:00`・時差なし・日だけ・読めない形・空) が、`Related`・`Search`・`ChatContext` の行とプロンプトと `Sets` でこのカーネルの時間帯の時刻になること、別の時間帯ではその時間帯の日になること、ノードの `Date` と projection の中の文字列が前と同じであること。view に足したもの: 日の取り出しの表 (時差つきはその時間帯の日、そのほかは前と同じ)、別の時間帯、期間と集合の一覧、core の関数に定義が無いときは前と同じであること、行の灰色の所。時間帯は、試験の中で `Block` で決めて見る (カーネルの時間帯によらない)。
- 結線の確かめ (12-28。12-30 に 5 本で見直した): `SV.wl` を一時フォルダ向けに丸ごと読み込み、5 本が決めた順に 1 回ずつ読まれる・メッセージが出ない・公開関数に定義がある・承認ヘッドと機密ヘッドと承認の対象の変数が登録される・読み込みでは何も開かない / 構築しない / 書かない・privacy のソースの監査と実行時の監査が OK、を見た。12-30 に、チャットのファイルが口の表を渡し、公開の名前を作らず、読み込みでは一時フォルダも作らないことを足した。同じ日に、チャットのファイルが使うメールの索引の読み手 2 つ (maildb の私的な名前) に定義があり、無いファイルには行なしを返すことも足した。`SV.wl` を丸ごと読む既存の回帰 8 本も、12-28 の結線の後で通ることを見た。

## 23. 段階と受け入れ条件、実装の単位

| 段階 | 入るもの | 受け入れ条件 |
|---|---|---|
| P1 | 保管・adapter 7 つ・エンジン (Seeds・Search・Related・Sets・Where・生成器 3 つ・CandidateDecide)・結線 | 22 節の (1)〜(5) が通る (実データに依る条件は置かない) |
| P2 前半 | 観測・補助 View・Open・StatusView・BuildAsync・現在地の帯 | (6) と実機の確認。所有者の機械の `SelfCheck` で段 `c` に PL ≥ 0.5 が 0 件。所有者が選んだ 10 個の種で、Suggested の上位に決定的なリンクのある対象が出ない |
| P2 後半 | 集合の一覧・カード・地図・区分を固定した複製・つなぐもの (Bridges と生成器 Bridge)・Reanchor と Supersedes・選択セルの種・[遅い構築] | 足した辺・付け直しが画面に出る |
| P3 | 追従・記録・Session・チャット欄 (12-30 に実装済み。手元の段は、同じ日に実機で答えが出た。出せる段のクラウドの道は、12-31 に実機で Anthropic の答えが返った。残りは 18.8 の [未])・メールの段落・Holdout・生成器 CrossLink (名指しだけ) | チャット欄は 22 節の (8) と実機の確認 (クラウドの道は 18.8 の [未]) |
| P4 | 埋め込みと意味の地図・LLM による判定 (候補を足せない・層は S のまま)・Theme・0.85 の段・PPR の作り置き・`log/c` の保守 | — |

実装の単位 (U2 と U3 は U1a のあと、互いに独立に作れる):

| 単位 | ファイル | 担当範囲 | 依存 |
|---|---|---|---|
| U1a | `thekg.wl` | Id (6 節)・Key・型と役割の表・`iTKGAssemble` (作り物を作る `iTKGFixture[]` は、試験の側の `thekg_fixture.wl` に移した、22) | なし |
| U1b | `thekg.wl` | 主体・adapter の登録と構築・関係ログと fold・projection・取得と書き込みの API・MapRows・SelfCheck・契約とヘッド | U1a |
| U2a / U2b | `thekgadapters.wl` | kg・slideproject・registries・sources・onwork・mail の索引行 / mail の Thread・Series・Business と oops | U1a |
| U3 | `thekgengine.wl` | 語彙索引の計測 → 純関数 → 語彙 → Seeds・Search・Related・Sets・Where → 生成器 3 つ・CandidateDecide | U1a |
| U4 | `SV.wl`・試験 | :16906 の結線 (core の 3 本。12-28 済み)、結合試験、privacy gate、`regress_names.txt` | U1b・U2・U3 |
| U5 | `thekgview.wl` | (実機の確認は 12-26 に済み、16.2) 観測 → AssistView・Open・StatusView・BuildAsync・WhereView、4 本目の結線 (12-28 済み)、試験 (6) | U4 |
| U6 | 4 本 | P2 後半 | U5 |
| U7 | 既存ファイル (所有者の承認のあと。bak へ退避してから) | 窓の印 `TheKGRef` (maildb・mailbrowse・oopsseed・knowledgehome・SW の「開く」)。`InputNotebook[]` の除外 5 か所 (cc.wl:36804-36814、documentation.wl:395-401、SW.wl:3025-3027・:3236-3238、seriesview の下書きの `iSVSPRefreshNotebook`)。除外の形は the KG 専用の印でなく、既存の予備の判定と同じ「`Saveable === False && WindowFloating` の窓は利用者のノートでない」を最初の判定にも掛ける (16.2 の実機の確認で必要と分かった)。パレットの入口 (RoutineWork の下書きと、`series_view_test_draft.wls` のボタンの数 16 → 17・17 → 18 と `LeafCount[pal] < 1500`。発表パレットは SW.wl:12787-12790 の後) [審] | U5・25-7 |
| U8 | 文書 | `docs/examples/thekg_example.md` (合成データで動く使い方の例。同じフォルダの既存の例と同じ Markdown の形にした)、`privacy_reviewed.m` (12-28 済み)。API の文書 (`SourceVault_info/docs/api_thekg*.md`) は所有者の文書の更新の仕組みが作るので、手で書かない | U4・U5 |
| U9 | `thekgchat.wl` (と、`thekgengine.wl` の `ChatContext`・`thekgview.wl` の口の表) | チャット欄 (18)。束 → View の継ぎ目 → 欄・送り先の確かめ・送り方・受け取り・区画、5 本目の結線、クラウドの道 (18.7)、試験 (8) (12-30 済み。実機は 18.8) | U3・U5 |

単位の間の取り決め: U1a ↔ U2 = 8.1 の `Read` の戻りと 5.1・5.2 の行。U1 ↔ U3 = 10.4 の連想と `iTKGAssemble`、`TheKGId`・`TheKGEdgeKey`・`TheKGDecide`・`TheKGDecisions`・`TheKGStatus`。U3 ↔ U5 = 11.1 の種、12.1 の束、13 の連想、14.3 の入口、16.1 の名前の表。U3 ↔ U9 = 18.2 の束。U5 ↔ U9 = 16.1 の口の表と状態の鍵。View は core が無くても、チャットのファイルが無くても読み込める。

## 24. 採らなかった案

- 方式: LLM で全段落から entity と関係を抽出して要約を先に書く (費用と、段ごとの要約の複製)。`Graph` 型・Hypergraph パクレット・外部 DB を正本にする。埋め込みの索引 (P4 まで)。利用回数で確信度を上げる (自己増幅)。汎用のイベントログ (`SourceVaultAppendEvent`) に積む。
- 設計 3 本の案で採らなかったもの (本文の各節に「作らない」と書いた): 出口を止める公開オプション、S 層の重みのオプション、所有者以外の書き込みの保存、`SeriesId` の D 層、訂正の保存、記録の平文の代替、tick から core。
- 骨格と違う扱い: 型 `Business` を足した。4 本目のファイルを adapter に使った (25-15)。5 本目のファイル `thekgchat.wl` を足した (12-30: View が 1 本の上限 150 KB に近く、チャット欄を入れると超えるため。View に足したのは継ぎ目 (口の表) だけで 1,704 バイト。設計のときは 5 本目を採らない案に数えていた)。Reanchor の適用と Bridges を P2 に回した (Assert に Anchor を書くことは P1)。

## 25. 所有者の判断が要る点 (既定で P1・P2 は進められる)

| # | 判断 | 既定 |
|---|---|---|
| 1 | 未宣言・Private 宣言のノート (暗号化セルのあるものを含む) を、題とキーワードだけ PL 0.7 のノードにする | 入れる |
| 2 | ノート ↔ メールの決定的なリンク (`MailRecordId`) を段 `l` に入れる | 入れる (`$TheKGNotebookLinks`) |
| 3 | 関係ログの段 `l` (構造・短い札・タグ) を PrivateVault に平文で置き、PL ≥ 0.5 の要約は機械ローカルに置く | この案 |
| 4 | PL のキーが無い KG のグラフ | KG 層の値 (0) のまま。上げるなら `$TheKGGraphDefaultPL` |
| 5 | OOPS を 0.85 にそろえ、段 `c` に出さない | そろえる |
| 6 | 既リンクの除外を多対多の型 (引用など) にも掛ける | 掛ける (`$TheKGNonExclusive` は空) |
| 7 | 既存ファイルの変更 (U7) | 承認まで変えない。それまでは題名の接頭辞だけで動く。承認までの間、補助 View の入力欄をクリックしたままほかのパレットのボタンを押すと、対象が補助 View になる (16.2) |
| 8 | 観測の読みが lint で Error なら NBAccess に口を足す | 足す (U7 と一緒に承認) |
| 9 | PL を上げた後も `log/c/` に残る行 (Id・札) を上の段へ移す保守 | P4 まで置かない |
| 10 | prior・重み・枠の初期値、入口の段 (発表パレット = `c`、作る場面 = `l`) | 表の値 |
| 11 | 現在地・開いている窓・記録は PL 1.0 で、所有者の直接の評価だけに返す | そうする |
| 12 | クラウドの束は段 `c` で計算し直し、段 `l` の View からは送らない (P3) | そうする (12-30 に実装、18.7) |
| 13 | [隠す] の記録は手前の種 1 つと行だけ。[リンクを足す] は式テンプレート | そうする |
| 14 | 追従と記録 (P3) は既定で切。Session は自動で書かない | そうする |
| 15 | 4 本目のファイルを adapter に使い、P3 の追従は `thekgview.wl` に入れる (150 KB を超えたら分ける。チャット欄は 12-30 に 5 本目に分けた、24) | そうする |
| 16 | 汎用ラベルの一覧、Defer の 180 日、地図の高さ (直近 30 日) | 表の値 |
| 17 | adapter と候補の生成器の登録は、所有者の直接の評価だけ (承認を通った提案コードでも登録できない) (12-27) | そうする |
| 18 | 1 つの対象の PL は、全 adapter の行の最大 (10.1。PL ≥ 0.95 で捨てた行は入らない、25-29) | そうする |
| 19 | `onwork` が 0.7 に射影したノード (PL ≥ 0.95 のノートと、25-30 のノート) は、`Resolve` でパスを返さない。[開く] は所有者の直接の評価の中でだけパスを解く (16.6) | そうする |
| 20 | 書き込みが途中で失敗している間 (`"Incomplete"`)、所有者の直接の評価でない主体 (`OwnerCode` も含む) には段を出さず、書き込みも断る (10.3) | 出さない。最後まで書けて、信用しない adapter (10.3) も残らない構築ができるまで、クラウドの束は空になり、提案コードからの札・採否も通らない (信用しない adapter があるときは、それを読み直すまで、軽い作り直しでは戻らない) |
| 21 | Eagle の項目は遅い構築 (`"Slow" -> True`) だけで読む。PL の設定を変えた後は、次の遅い構築まで前の行が残る (遅い構築でも前の行が残る場合と、確かな手順は 18.7 の限界と 36) | そうする |
| 22 | 所有者が自分で登録した生成器を `"Default" -> True` にできる | できる |
| 23 | NBAccess の検証の抜け (20 節の 5) を直すか・直し方 | 12-28 に NBAccess の側で検査が足された (別の作業)。the KG は 20 節の 5 の (a)〜(d) まで |
| 24 | Where の「だいたい」の下限、要素が 500 を超える超辺が種のとき、Subgraph の根・節のノードをどの集合に入れるか、Related の既定の予算 1 秒 (30 万ノードでは `Truncated`) | 今の値のまま |
| 25 | `onwork` が構築のたびに作業ノートを全部走査する秒数、`slideproject` が全スライドの頭を読む秒数、`onwork` が記録の PL 0.95 未満のノートの頭を読む秒数 (12-29)、各 adapter の `Stamp` の秒数 (本物のストアでは測っていない) | 実機で測ってから決める |
| 26 | 登録が無く信用できない adapter の行を捨てるのは、所有者が自分で `TheKGBuild["GiveUp" -> True]` を評価したときだけ (別プロセスの構築・承認で動くコードは捨てない。それまで書きかけの印が残る、10.3)。組み込みの adapter は、そのときも捨てない (12-28) | そうする |
| 27 | 提案コードの評価中に補助 View の検索欄へ打った文字は受け取らず、打ち直しにする (16.2) (12-28) | そうする |
| 28 | 補助 View の描く所とボタンの処理は、所有者の直接の評価でなければ何もしない。承認で動くコードは `"Window" -> False` の式を受け取れない (16.1) (12-28) | そうする |
| 29 | PL ≥ 0.95 の行は捨てるだけで、同じ対象のほかの adapter の行は隠さない (8.1)。組み込みの adapter では、ファイル自身の PL が 0.95 以上と読めたノートが 0.7 より低い PL の `Notebook` のノードにならないように、2 つともファイル自身の PL を読む (例外は 8.1)。一般に隠す印を持たせる案は、PL ≥ 0.95 のノートを 0.7 に射影する決定 (25-1・25-19) と両立させる決まりと、印を手元に残すことの判断が要る (12-28) | 今のまま。後から登録する adapter の約束にする |
| 30 | 公開と宣言したノートでも、見出しのセルに機密の印があるとき、ファイルの頭が読めないとき、ファイルの頭に見出しのセルが見つからないか、見出しのセルとして読み取れないか、その中身を読み解けないときは、`onwork` は題とキーワードだけの 0.7 の射影にする (8.1・8.2)。見出しのセルの無い旧い形の公開のノートは、クラウドの束 (段 `c`) に入らなくなる。そうしたノートの数は、`onwork` を読み直した構築の結果 (`TheKGBuild` の `"Adapters"` の行) の `"Warnings"` に出る (読み直さない構築と、View の [構築] では見えない) (12-29) | そうする |
| 31 | 0.7 に射影していないノートのパスは、`Resolve` が、そのノードのある段を読める主体に返す (段 `c` のノートなら、どの主体にも返る。20 節の 5 の (b)) (12-29 に書いた。実装は 12-27 から) | 今のまま (パスを隠すのは、0.7 に射影したノートだけ) |
| 32 | チャット欄からクラウドの LLM に聞けるようにするか、18.7 の (前の版の) 着手条件をどう満たすか: 送る側と記録の側を直してから出す / 送り先を絞って出す / 当面出さない (12-30) | **送り先を絞って出す** (12-30 に所有者が決めた)。送り先はパレットの選択に従い (Anthropic か OpenAI の API のモデルを選んでいるときだけ)、手前のノートで課金 API が許可されているときだけ送る。段 `l` で聞いた後の段 `c` でも聞けるようにする。12-30 に実装した (18.7)。12-31 に実機で Anthropic の答えが返った。残りの確かめは 18.8 |
| 33 | クラウドへ出す束のうち、知識グラフの点と背景・取り込んだ資料 (論文・記事・Eagle の項目) と、集合 (知識グラフ・スライドのプロジェクト・スレッドなど) の題・要約の PL は、最後の構築の時点のもの (問いを立てたときの版)。スライドのプロジェクトの題は中のノートの題なので、ノートを機密にした後も、[構築] するまでは集合の題として外へ出うる形だった (いまは右の決定のとおり、送らない)。送る前に、集合の要素と元のストアも読み直すか | **所有者の決定 (12-30): 読み直すようにする。** 集合の要素のノート・メール・登録スライドは、送る直前に読み直す (18.7 の 7 の (b)。12-30 に実装)。残るのは、知識グラフの点と背景 (知識グラフの集合の題・要約も)・取り込んだ資料: 送る前に読み直すかどうか (12-31 に、知識グラフの点のいまの PL を答える口 `iTKAKGNodeNow` を adapter に足した。いまは View の中身の窓だけが使う。背景と取り込んだ資料には、口が無い。読み直すようにするまでは、元のものを機密にしたら、[構築] し、段 `c` に残っていないことを確かめてから聞く。Eagle の項目は、[構築] でなく、18.7 の限界に書いた手順 (要約の読み直し・`"Slow"` と `"Force"` を付けた構築・段 `c` の点に無いことの確かめ・語彙索引の作り直し) をしてから聞く) |
| 34 | 登録したもの (論文の翻訳ノート・計算ノート・配信の URL の無い登録スライド) で .nb に公開の宣言が無いものと、.nb の場所も配信の URL も無い登録スライドは、束に入るか、束に入った集合の要素にあると、クラウドへの問いを断り続ける (18.7) | 断る (送らない側)。出したいものは、ノートに公開の宣言を付ける。登録スライドは、配信の URL を登録するか、公開の宣言のある .nb の場所を登録する。そういう資料だけを束から外して、残りで聞く形にもできる |
| 35 | クラウドへの問いを「いまも出せると確かめられない資料がある」と断るとき、どの資料が原因かを出すか | 出さない (題を出すと、機密になったかもしれないものの題が画面に出る)。出すなら、番号か種類だけにする |
| 36 | Eagle の項目の PL は、eagle のモジュールがカーネルに持つ要約から読む。別の PC やほかのカーネルで上げた PL は、`SourceVaultEagleRefresh[]` か起動し直しまで、このカーネルの遅い読みに出ない (18.7 の限界)。遅い読みでも、速い構築と同じように、要約の記録のファイルの PL との最大を取るようにするか (adapter の変更) | 所有者の判断待ち。決まるまでは、18.7 の限界に書いた手順 (読み直してから、段 `c` の点に無いことを確かめる) で扱う |
| 37 | Eagle の項目の要約を作り直すと、記録に付けた PL が引き継がれない。要約の記録の無い項目には、項目ごとの PL を付けられない (どちらも eagle のモジュールの側)。引き継ぐようにするか、記録が無くても PL を付けられるようにするか | 所有者の判断待ち。決まるまでは、作り直した後に PL を上げ直して確かめる (18.7 の限界)。記録の無い項目は、タグとライブラリの既定の PL で扱う (使い方の応用編 4 節) |
| 38 | 資料や Eagle の項目の PL を上げたとき、そこから作ったもの (翻訳ノート・計算ノート・スライド・知識グラフ・複製して取り込んだ資料) の PL を連動させるか。いまは、作ったものの PL は登録や作成の時点で決まり、後からは変わらない | 所有者の判断待ち。既定は、連動させない (それぞれの PL が正)。使い方に、別に直すことと、出せる段に残っているものの探し方 (つながりをたどる式と、題・概要の語で探す式) を書いた。連動させるなら、登録簿の側の変更になる |
| 39 | 取り込んだ資料の点の PL は、資料の記録の PL だけから取る (`SourceVaultSources` の行)。後から PL を上げる公開の関数 `SourceVaultSetSnapshotPrivacyLevel` は、版 (snapshot) の記録だけを書くので、the KG の PL は変わらない。資料の記録の PL は、元のファイルか、SourceVault が持つ写し (`SourceVaultSources` の行の `"File"`) を、`PrivacyLabel` を付けて取り込み直すと上がる (web から取り込んだ資料も同じ。同じ URL の取り込み直しでは上がらない)。専用の関数は無い。web の資料の上げた PL は、`SourceVaultReclassifyPublicPrivacy` を実行したときと、同じ URL から新しい版を取り込んだときに、自動の既定に戻ることがある。資料の記録と版の記録を一緒に上げる関数を作るか、資料の行の PL を 2 つの高いほうにするか (どちらも SourceVault 本体の側の変更) | 所有者の判断待ち。決まるまでは、使い方の手順 (写しを取り込み直す → [構築] → 段 `c` に残っていないことを確かめる) で扱う (18.7 の限界) |
| 40 | 知識グラフの点の行の文 (LLM への抜粋と、検索の対象) に、話す文 (`Talk`) も入れるか。いまは、要約・要点・リード文・箇条書き・補足の 300 字まで (8.2) (12-31) | 所有者の判断待ち。既定は、入れない。入れるなら、adapter の定数 `$iTKAKGBodyKeys` に足して、版を上げる ([構築] が 1 回要る) |
| 41 | 知識グラフの点の抜粋を、もっと長く渡すか。いまは、行の文が 300 字 (core の上限は 400 字)、LLM への抜粋が 280 字、束の全体が 6000 字・12 件 (18.2) (12-31) | 所有者の判断待ち。既定は、いまのまま。延ばすなら、core の上限と、engine の抜粋・全体の字数の変更になる |
| 42 | 知識グラフの PL は、元のノートやスライドの公開の宣言・PL と連動しない (25-38)。12-31 の直しで、PL が 0.5 未満で保存されている知識グラフは、題に加えて点の文も、段 `c` (クラウド) に出るようになった。元のノートの PL を、知識グラフの PL の下限にするか | 所有者の判断待ち。既定は、連動させない (知識グラフの PL が正)。出したくない知識グラフは、PL を上げて保存し、[構築] して、段 `c` に残っていないことを確かめる (使い方の応用編 4 節)。そこから別の知識グラフへ写した点は、写し元に合わせて上がる (8.2) |

## 26. 付録: 審査の指摘と対応

- 方針 (21): B1 9.3・20、B2 7・8.2、B3 8.2・14.2、B4 14.2、B5 18、B6 13、B7 20。M1 10.1、M2 13・15.1・20、M3・M4 18、M5 10.2・10.4、M6 9.5、M7・M8 9.3、M9 11.3、M10 14.3、M11 15.2、M12 9.1、M13・M14 12.2、M15 22・23、M16 15.2、M17 18 (一部 [未])、M18 15.1。m1 7、m2 6.3・18、m3 25-1、m4 8.1、m5 8.2、m6 15.2、m7 U7。
- 実装可能性 (22): F1 19・23、F2 10.5・10.6・23。F3 11.2・22、F4〜F6・F17 8.2、F7 20、F8 15.1、F9 16.6、F10・F11 16.2・U7、F12 22、F13 23、F14 21、F15 20、F16 16.1、F18 9.4、F19 19、F20 15.2、F21 行番号を直した。
- 整合 (23): B1 9.3、B2 16.1・19。M1 10.1、M2 9.2・13・14.3、M3 10.5・10.6・16.4、M4 10.4、M5 6.2・11.1・15.1、M6・M7 12.2・12.5・16.4、M8 6.4 (P3)、M9 8.2・23、M10 18、M11 15.2、M12 16.1・20、M13 5.3、M14 22・23、M15 U7、M16 4・21、M17 12.1・12.3、M18 9.5。m1 10.1、m2・m3 20、m4 19・22、m5 7、m6 5.3・8.2・9.2・10.5・19、m7 15.2、m8・m9 12.2、m10 7・9.3、m11 12.3・25-10、m12 9.1。
- [未] の箇所: 5.4・8.2・10.5・14.2・15.1・16.2・16.6・17.1・18・20・22。
- **12-27 のコードレビュー** (P1 の 3 本。privacy・store・adapters・engine・robust の 5 観点、指摘ごとに別の担当が反証を試みた): 指摘 33 件 (確定 32・起きうる 1・反証 0) と、検証で見つかった追加 8 件。対応した節: 登録できる主体 8.1・14.1・25-17、core の中の印 8.1、対象の PL の最大 10.1・10.7、取り消しを低い段にも届ける 9.3、fold の主体 9.5、`Id` の読み取り 6.2、パスを返さない `Resolve` 8.2・16.6・25-19、構築のロックと書きかけの印 10.2・10.3・25-20、ストアごとの読み方 8.2、エンジンの性能と関所 12.2・14.2・11.2、試験 22。直していないもの: NBAccess の検証の抜けと、段 `l` の projection をカーネルの中の変数に持つこと (20 節の 5・25-23)、`Decide`・`Retract` の秒数 (9.4)、強制終了で残るロック (10.3)。
- **12-28・12-29 の直しと再検証** (P1): 12-27 の直しの後、別の担当による再検証と直しを 7 回目までくり返した (回ごとに、直す担当と当て直す担当を分けた)。対応した節: 書きかけの印と所有者以外の主体 10.3・25-20、信用しない adapter の決め方と印の外れ方 10.3、行を落とす条件と `"GiveUp"` 10.3・19・25-26、速い読みと遅い読みの約束 8.1、遅い読み取りの引き継ぎ 10.3、メモリだけの構築 10.2・10.3。12-29 には、この改訂の文を実装と読み合わせて、`onwork` がファイル自身の PL を読むように直し (8 回目)、ファイルの頭に見出しのセルが見つからないノートの扱いと adapter の版を直した (9・10 回目。8.1・8.2・25-30)。直していないもの (10.3 の「遅い読み取りの引き継ぎ」と「見え方と限界」): 状態のファイルが書けない構築、記録が何も残っていない adapter、軽い作り直しで立った印の出どころが `Status` に出ないこと、書けなかった構築の後の遅い読み取りの行、強制終了で残るロック。
- **12-28 の補助 View** (P2 前半): 実装の後、FE・privacy・仕様の 3 つの観点のレビュー → 直し → 再検証 → 直し → 確かめを行い、その後に小さい直しを 2 回行った。対応した節: 描く所とボタンの処理は直接の評価だけ 16.1・20・25-28、検索欄 16.2・25-27、手前のノートの決め方と見えない窓 15.1、書きかけの案内と状態の表 16.4、別プロセスの構築 10.5、時限の処理 16.1、[開く] の戻り値 16.6。結線は 21・22・23 (U4・U5)。実機でしか確かめられないもののうち、窓の並び (15.1) と別プロセスの構築 (10.5) は [未] のまま。キー入力は、入力欄だけのパレットでは 12-26 に確かめたが (16.2)、完成した補助 View での入力と、評価中の打鍵は [未]。
- **12-29 の実機の確かめ** (所有者の FE): 補助 View が開く・[構築] で子のプロセスが構築する (10.5)・[更新] で the KG を読む・段の切り替え、は確かめた。見つかった 4 点を直した: (1) ボタンからの観測が `"Busy"` になって手前のノートを読めない 15.1・21、(2) 構築が終わった後も構築中に見える 10.5、(3) 子の終わりの記録が 0 バイトになる 10.5、(4) 段の名前 16.4。読み込み直した後の 2 回目の確かめ (12-29): [更新] からの観測は通った (橙色の文が出ない)。そのとき手前は保存していないノートで、「見るノートが無い」「(この段の the KG に無い)」と、実態に合わない文が出た → 文を分けた (16.4)。3 回目 (17:56): 保存したノートを開いて [更新] → 確定の辺の行と候補の行が出た。ただし手前は未保存のノートのままで、開いたノートは「ほかに開いている窓」として種になった。4 回目 (18:05。カーネルは 18:04:38 に起動し直されていた。操作の手順は聞いていない): そのノートが手前になり、見出しにその題、確定の辺の行に [リンクを足す] [隠す]、候補の行に [採用] [違う] [隠す] が出た (15.1)。その後、所有者の決定で、未保存の窓に FE が付けた題 (名称未定義-3 など) を見出しに出すようにした (16.4。隠れた FE の本物の窓と、所有者の画面で確かめた)。5 回目 (18:57): 未保存のノートが手前のとき見出しにその窓の名前が出て、保存したノートを手前にして [更新] すると、その題に替わった (15.1)。6 回目 (18:57〜19:05): URL を持つ行の [開く] (ブラウザで開く)・日本語の語での検索・[隠す] (行が消える)・[現在地] (帯が出る) は働いた。見つかったこと 2 点: (1) 検索の後、Shift+Enter が作業ノートに届かない → 入力を戻す判定を改めたが、直らなかった (16.2)。(2) 集合と知識グラフの点の行の [開く] は「集合のカードはまだ無い」になる (16.6。カードは 17.1 の未実装の部分)。7 回目 (20:03。判定を改めた版): 検索の後も、Shift+Enter は検索欄に届いて改行になった。診断の値は、入力先・選ばれた窓ともパレットで、`SetSelectedNotebook` は呼んでいた (16.2)。同じ回に、メールの行の [開く] が、mailbrowse が読み込まれていないとき「未ロード」と書いた窓を開き、View がその窓をメールの窓として手前にした (16.6。この後で開き方を替えた)。入力の戻し方・評価中の打鍵・[取り消す]・[理由]・[ここではない]・[リンクを足す]・[採用]・[違う]・`"Window" -> "Document"` は [未] (入力の戻し方は → 10・11 回目)。その後の直し (12-29 の夜。実機の確かめは [未]): 集合と知識グラフの点の [開く] を、補助 View の中のカードにした (17.1・16.6)。行に種類を出し、折り返す文を `TextData` のセルで組み、「集合」の行に [開く] を付けた (16.4)。直す担当と確かめる担当を分けて 3 巡した (view の試験 277・全体 1029、どれも失敗 0。22)。入力の戻し方は、確認用のパレット (`test codes/_thekg_drafts/thekg_focus_probe.wl`。戻し方を 10 通り並べたもの) で実機の動きを見てから決める [未] (→ 10・11 回目)。メールの [開く] は、所有者の決定 (ほかの画面と同じ開き方にする。開いた回数は記録してよい) を受けて、maildb の本文の窓に替えた。合わせて、ほかの「開く」(OOPS のメールとスレッド・資料・Eagle) も、opener の約束に照らして、出せないときに窓を作らないようにした (16.6)。直す担当と確かめる担当を分けて 2 巡した (view の試験 294・全体 1046、どれも失敗 0。22)。代役と隠れた FE での確かめで、本物の maildb と実機では [未]。8 回目 (22:40。この版): 集合と知識グラフの点の行の [開く] が働いた (所有者の言葉は「リンクは開くようになった」)。一覧の行に種類 (「発表」「知識グラフ」「知識グラフの点」) が出て、同じ題の 4 行を見分けられ、題は 1 行に収まった。知識グラフの点のカードに、属する集合 1 行 (46 件) と、つながるもの 3 行 (型と向き) が出た。その画面にはメール・資料・OOPS の行が無かったので、それらの [開く] は見ていなかった。9 回目 (22:43): 語で検索して出たメールの行の [開く] で、maildb の本文の窓 (横断検索などと同じ窓) が開いた (所有者の言葉は「メールも開いた」)。検索の結果の行にも種類 (「メール」「発表」「知識グラフ」「知識グラフの点」) が出た。OOPS のメールは「このカーネルに読み込まれていない」と出た (アーカイブを読み込んでいないカーネルなので、作りのとおり)。資料・Eagle の行の [開く]、その月を読む秒数、開いたメールの窓が次の観測で手前のものになるか、開けないメールの 1 行は [未]。10 回目 (12-30): 確認用のパレットを作り直し (`thekg_focus_probe2.wl`。1 つ目は、所有者の画面で記録が 1 つも取れていなかった)、所有者が 10 通りの戻し方を試して結果を貼った。キーが作業ノートへ戻ったのは、パレットを `WindowClickSelect -> False` のままにする方式だけだった (16.2)。その方式を View に入れた (直す担当と確かめる担当を分けて 2 巡。view の試験 311・全体 1063、どれも失敗 0。22)。11 回目 (12-30。この版): 検索の後に打った Shift+Enter が、作業ノートで評価された (所有者の答えは「評価された」。頼んだ手順は、どこもクリックせずに打つこと)。続けて、手放した後の検索欄が 1 回のクリックでもう一度打てた (所有者の答えは「1 回で打てた」)。ボタンの後・計算の間に欄へ打ったときの動きは [未]。
- **12-30 のチャット欄 1 回目** (P3 の一部): 所有者が「チャット欄へ進む」と決めた後、調査 → 決定 → 設計の審査 (漏れと実装の 2 つの観点、2 人) → 実装 → 確かめ → 直しの順で行った。設計の審査の指摘 22 件は全部、作る前に決定へ取り込んだ。主なもの: ローカルの見分けを、ファイルに値で書いた固定の列にした (18.3)。確かめた指定をそのまま送る形にした (18.3・18.4)。一時ファイルを専用のフォルダに分けた (18.4)。道具を SourceVault の MCP だけに指定した (18.4)。失敗は種類だけを出すことにした (18.5)。段の切り替えで打ちかけの質問も消すようにした (16.3)。送れなかったときに質問を欄へ戻すことにした (18.5)。作る担当 3 人 (束・View の継ぎ目・チャットのファイル) と確かめる担当 2 人を分け、確かめで見つかった 9 件を直して、もう一度確かめた。主なもの: 接続先の形を狭めた (18.3)。資料の文から外す見えない字を足した (18.2)。待ちが無くなった後の期限でも一時ファイルを消すようにした (18.4)。試験の足りない項目を足した。その後、期限の文を、時間切れのときにも合うように直した (18.5)。対応した節: 4・10.2・16.1〜16.4・18〜24・25-32。試験は 9 本・全体 1200、どれも失敗 0 (この時点。いまの件数は 22)。この時点では、実機ではまだ動かしていなかった。
- **12-30 の実機の 1 回目と、その後の直し 3 つ**: 所有者が実機で聞き、答えが出た (18.8)。そこで分かった 2 点を直した。(1) 資料の行に日が無く、いつのものか分からなかった → 状態に日だけを残し、行に出す (18.5・18.6。チャットのファイルだけの変更)。(2) 資料の初めの方に、質問と関係の薄い短い題のものが来た → 合成のメール 46 通と 1 つの質問で 3 通りの語の取り出しを比べ、漢字とカタカナの続きを 1 語にする決まりが一番よかったので、英数字の続きも合わせて 1 語にする形で、束のための取り出しを別の関数にした (18.2。engine だけの変更で、窓の題の取り出しは変えていない)。(3) 確かめの中で、UTC で保存された日付が前の日になるという心配が出た。合成データで測ると、ノード (メール 1 通ずつ) は projection を作るときに直っていてずれなかったが、集合 (スレッドなど) は元の文字列のままで、日本時間の 0 時から 9 時前のものが前の日になった → engine の出口と View の日の取り出しで直した (18.6。保管の中の文字列は変えていない)。初めはノードだけを測って「ずれは無い」と判断し、文書の読み合わせで集合が抜けていると分かった。測ったと書くときは、測った範囲も書く。どの直しも、作る担当と確かめる担当を分け、確かめる担当が元から当て直し、変異で試験の効きを見た。この日、チャットの試験の冒頭の `$AllowInternet = False` が利用者フォルダに保存され、所有者の FE の通信が止まった。試験を保存されない書き方に直し、全体の試験の台本に守りを足した (21)。試験は 9 本・全体 1223、どれも失敗 0 (22)。直した後の実機の確かめは [未] (18.8)。
- **12-30 のチャット欄 2 回目 (クラウドへの問い)** (P3 の一部): 所有者が「送り先を絞って出す」「パレットの選択に従う」「ノートの課金 API の許可に従う」「段 `l` で聞いた後でも聞けるようにする」と決めた後、設計の審査 (2 人) → 決定の書き直し → 実装 → 確かめ (漏れと安全の目・動きと試験の目の 2 人) → 直し → 確かめ直し → 仕上げ (ファイルの注と断りの文。直す担当と、元から当て直して確かめる担当) の順で行った。確かめの指摘 6 件 (許可の断りの文が行き止まりになる・場所の分からない登録スライドが通る・試験の抜け 4 つ) は全部直した。対応した節: 確かめの順と送り方 18.7、失敗の種類 18.5、答えの PL と区画の 1 行 18.6、判断待ち 25-33〜35、試験 22。claudecode・NBAccess・engine・View は変えていない。実機の確かめはこれから (18.8)。
- **12-30 のチャット欄 3 回目 (集合の要素の読み直し)** (P3 の一部): 所有者が 25-33 に「読み直すようにする」と答えた。保管の口 (`SourceVaultTheKGEdge` の要素のページ)・adapter の読み方・メールの索引の引き方をコードで調べて決め、実装 → 確かめ 2 人 (元から当て直して試験と変異を走らせる目・漏れと行き止まりの目) → 直し → 確かめ直しの順で行った。調べの中で、前の版の食い違いが 1 つ見つかった: 送る前の読み直しが、スライドのノートを作業ノートの読み方 (状態のセルが要る) で読んでいて、状態のセルの無いスライドのノートが束に入ると、[構築] しても断り続けた。点を出した adapter と同じ読み方に直した (18.7 の 7 の (a))。確かめで分かった 1 件: 要素のメールを 1 通ずつ索引で引く初めの実装は、合成の索引 (32,000 行) で 50 通ほどの系列が期限の 4 秒を超え、聞き直しても断り続けた。索引を 1 度だけ読んで表を作る形に直した。決めるときに「1 通ごとに費用がある」と読んだだけで、期限に収まるかを測っていなかった。変えたのはチャットのファイルと試験だけで、保管・adapter・engine・View・claudecode・NBAccess・maildb は変えていない。対応した節: 18.7 の 7 と限界・18.8・21・22・25-21・33・34・36〜39。実機の確かめはこれから (18.8)。
- **12-31 の実機の結果と、知識グラフの点の文・[カード]・[開く]・[元を開く]** (P2・P3 の一部): 所有者が実機で、段 `c` からクラウド (Anthropic) の答えを受け取り、2 点を挙げた (カードの行から項目そのものを開けない・知識グラフの点について聞くと「題だけ」になる)。後の点は、合成の知識グラフで再現してから、調べる担当 4 人がコードを読み (点の欄と adapter・View の開き方とカード・LLM への束・知識グラフと元のノートのつながり)、直し方を決めた。直しは 5 回 (3 回目までは、adapter の担当と View・チャットの担当が直し、別の 2 人が元から当て直して試験と変異を走らせ、もう 1 人が 2 つを合わせた木で通しを確かめた。4 回目と 5 回目は adapter だけ)。その後に、確かめで見つかった試験の穴を塞ぐために、試験の項目だけを足した (6 回目。コードは変えていない)。1 回目で入れたもの: 点の行の文・知識グラフの集合の要約・点のいまの中身を読む口・[カード] と [開く] の字・中身の窓・[元を開く]・「題だけ」の印。1 回目の確かめで分かり、2 回目に直したもの: 子の点をまとめて作られる点の要点が、子の点を後から機密にしても低い PL のまま行に入ること (まとめの点)、部分グラフだけの点の [元を開く] が母体の元にたどり着かないこと、元が 2 つ以上のときに「つながるもの」の 12 行の外に出ること。2 回目の確かめで分かり、3 回目に直したもの: 目次の節にも同じ性質があること (子が辺でなく `Toc` の `Children` にある)、作られたものへの辺が多いと元が後ろに回ること。3 回目の確かめで分かり、4 回目に直したもの: 目次を作り直したり、子を別の節へ動かしたりした後は、要点がどの子から書かれたかが残らないので、いまの子孫でなく、同じグラフ (と母体) に行より高い点があるかで、要点を入れるかどうかを決めるようにした。`Section` の集合にも同じ決まりを入れた。4 回目の確かめで分かり、5 回目に直したもの: 別の知識グラフへ写した点が、写し元のグラフの PL を引き継がないこと (題は前から、文は 1 回目から、低い PL で出ていた)、背景の点の行に要点が残ること、部の節の点が消えた後の `Section` の集合の PL。要点を行の文に入れたのは 1 回目の決定で、そこから開いた出口は、同じ 12-31 の改訂の 2〜5 回目で、見つかった形を閉じた (この決まりが見る範囲は、8.2 の「子から書かれうる文の決まり」の末尾のとおり)。変えたのは adapter・View・チャットのファイルと試験だけで、core・engine・知識グラフの層・SlideWorkflow・claudecode・NBAccess は変えていない。対応した節: 8.2・16.4〜16.6・17.1・18.2・18.5・18.6・18.7 の限界・18.8・22・25-33・40〜42。実機の確かめはこれから (18.8)。
