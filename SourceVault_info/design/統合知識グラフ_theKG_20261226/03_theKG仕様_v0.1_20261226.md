# 03 the KG 仕様 v0.1 (統合知識グラフ)

## 0. この文書について

- 版 v0.1、2026-12-26。設計 3 本 (保管・エンジン・View) と審査 3 本 (方針・実装可能性・整合) をまとめた実装用の仕様で、実装の担当はこの 1 本で作る。前提は設計の骨格 (2026-12-26 の決定) で、変えていない (違う扱いにした点は 24 節、審査への対応は 26 節)。背景は同じフォルダの 01 (先行研究)・02 (現状調査)・`調査メモ/`。
- 印: **[確]** = この統合で直下の .wl を Grep / Read で確かめた。**[審]** = 審査が行を開いて確かめた。**[未]** = 未確認 (実装のときに確かめる)。**[推]** = 推定 (カーネルを起動していないので、秒数・メモリ・大きさは全部これ)。
- 略記: `SourceVault_xxx.wl` → `xxx.wl`、`SourceVault.wl` → `SV.wl`、`SlideWorkflow.wl` → `SW.wl`、`NBAccess.wl` → `NBA.wl`、`claudecode.wl` → `cc.wl`。どれも MyPackages 直下の正本 (`GithubRepositories/`・`bak/`・`*_info/history/` は古い写しで、読まない・直さない)。
- **12-27 の改訂**: P1 の実装と、そのコードレビュー (5 つの観点 + 1 件ずつの検証)・直し・再検証を反映した。変えた所には (12-27) と書いた。経緯と一覧は 26 節の末尾、所有者の判断が要る点は 25 節の 17 以降。指摘の全文と対応の決定は `test codes/_thekg_drafts/review_20261227/` にある (直っていない点の書き方を含むので、この設計フォルダには置かない)。
- **名前の略記**: この文書では `SourceVaultTheKG` を `TheKG` と書く (`TheKGBuild` は `SourceVaultTheKGBuild`、`$TheKGRoot` は `$SourceVaultTheKGRoot`。コード片の中も同じ)。実装では略さない。

## 1. 目的と範囲

目的: 個別に管理されているスライドの知識グラフ・メール・OOPS アーカイブ・作業ノート・計算ノート・論文と翻訳ノートを、元のストアを書き換えずに 1 つの知識グラフ (the KG) として引けるようにし、グラフをまたぐ関係を足し続けられるようにする。

| # | 所有者の依頼 | この版で満たす範囲 | 段階 |
|---|---|---|---|
| 1 | グラフをまたぐ辺 (引用と被引用の双方向) を足し続ける | `TheKGAddEdge`・`TheKGCandidateDecide` と関係ログ、`Bt` / `Bh` の逆引き、[リンクを足す] | P1・P2 |
| 2 | 辺がノード集合にも付く。集合にタグと要約 | 超辺・入れ子・`TheKGAnnotate`、集合の一覧とカード | P1・P2 |
| 3 | 補助 View (1 つか複数)・検索欄・チャット欄・一望の UI | 補助 View と区分を固定した複製、検索の結果の区画、出どころの地図。チャット欄は P3 | P2・P3 |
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
| 保管 / エンジン / View / core | 保管 = `thekg.wl` + `thekgadapters.wl`、エンジン = `thekgengine.wl`、View = `thekgview.wl`。core = 保管 + エンジン |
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

- ファイルは 4 本 (骨格 1 節の上限。3 節の表のとおりで、P3 の追従と記録は `thekgview.wl`)。1 本 150 KB 以下。
- 外部の DB・サーバー・パクレットは足さない。LLM は core からは呼ばない (P3 のチャット欄だけが View から呼ぶ)。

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
- `Status`: `OK` (0 行も OK)・`Partial`・`Unavailable`。`Reason`: `ModuleNotLoaded`・`NoData`・`NoIndex`・`NotLoaded`・`Offline`・`SlowSkipped`・`Locked` (鍵が無くて読まなかった)・`Refused` (core の外から呼ばれた)・`Error`。`Warnings` の語: `AboveCeiling`・`BadRow`・`MessageInRead`・`MessageInStore` (ストアの関数がメッセージを出した)・`EagleSkipped`・`StaleIndexRow`・`PaperSourceIsPath`・`DuplicateNotebookId`。読めなかった adapter は前回の cache を残して `Stale` とし、View は `"Unread"` として必ず出す。

### 8.2 組み込みの adapter (`thekgadapters.wl` の末尾で登録)

| 名前 | 読み口 | ノード | 超辺 (層) | PL | Cost・stamp |
|---|---|---|---|---|---|
| `kg` | `SourceVaultKGList[]` (knowledgegraph.wl:601 [確])、`SourceVaultKGLoad[gid]` (:593 [確])、`SourceVaultKGBackgroundList[]` (:2467 [審]) | `KGNode` (Label = `SourceVaultKGText[n, "Label"]`、Text = Summary、Surface = `"Aliases"` :366 [審])、`KGBackground` | D: `Graph`・辺 11 種 (Weight・Order は Provenance)・`Subgraph`・`Section`・Origin (`SameConcept`、:1543 [審])・Links (`Supports`、:1550-1552 [審])・Compute / Sources への `Derives`。S: BackgroundRef | max(グラフ, ノード)。グラフの値は KG 層の値のまま (Validate が無いキーを 0. にする、:449・:375 [確]。25-4) | Fast。stamp = `graphs/`・`background/` の {名前, 更新時刻, 大きさ} |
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
- `onwork`: PL ≥ 0.95 のノートのノードは `Ref` に `"Projected" -> True` を持つ。その `Resolve` はパスを返さず、`"Open" -> <|"Action" -> "Notebook", "Args" -> <|"PathHash"|>|>` を PL 0.7 で返す。開くのは `Locate` (16.6)。パスから探す表はカーネルの中に 30 秒だけ持つ。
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

- 書き込み (`AddEdge`・`Annotate`・`Retract`・`Decide`・`Reanchor`・`CandidateDecide`) は `iTKGOwnerQ` の主体だけ。ほかは書かずに `<|"Status" -> "Refused", "Reason" -> "OwnerOnly", "Actor", "Hint"|>` を返す (series.wl:2002-2004 [確] と同じ形)。
- `OwnerCode` (承認を通ったモデルの提案コード) を所有者として扱える根拠は NBAccess の承認ヘッドなので、関係ログと要約ファイルへの追記に届く公開の頭を**全部**登録する (20 節の 3)。ただし NBAccess の検証には、頭の検査を通り抜ける書き方があることを 12-27 に確かめた (20 節の 5。書き方はこの文書に書かない)。承認ヘッドは必要だが、守りをそれだけに頼らない: 後で所有者の評価の中で走るコードを受け取る口 (adapter と候補の生成器の登録) は、関数の入口で主体を見て `iTKGDirectQ` だけにする。
- 書く前に見ること: 役割が 5.3 の表にある。要素が段 `l` の projection にある (無ければ `Failure["TheKGUnknownMember"]`。超辺の Id も可)。超辺の PL = max(要素の PL, `EvidencePL`) が 0.95 未満 (`Failure["TheKGHighPL"]`)。同じ Key が D 層か O 層にあれば書かずに `"Exists"`。`"Exists"` の判定は段 `c` の fold も見る (段 `l` で取り消し済みでも、段 `c` に立っていれば「ある」)。
- `EvidencePL`・`SummaryPL` は申告をそのまま信じない。保存する値 = `Max[申告, 関数に入った時点の SourceVaultEvaluationPrivacy[] (privacy.wl:61-62 [確]), (要約は) 超辺の PL]`。fold のときに今の超辺の PL ともう一度 Max を取る。札とタグの PL は `Max[超辺の PL, 透かし]`。所有者の直接の評価のときの「超辺の PL」は、その超辺が段 `c` に立っていれば段 `c` での PL (段 `l` の側で上がった値に引きずられて、手の札が段 `c` に届かなくなるのを防ぐ)。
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

- **1 つの対象の PL は、それを語る全 adapter の行の最大** (12-27。ノートブックはファイル = `nbpath:` の別名、ほかは Id)。最大が 0.5 以上なら、低い行も `<a>-l.wxf` に書く。2 つの adapter が同じノートを 0.5 をまたぐ違う PL で出しても、低い行だけで段 `c` に入ることはない。
- 超辺の PL = max(行の PL, 要素の今の PL)。**全要素がその段にある超辺だけ**を入れる (一部を伏せた写しは作らない)。派生物 (cache・projection・語彙索引・行列・要約) は元と同じ段で、段をまたいで共有しない。
- 取得の既定は `"Tier" -> "c"`。使える段は主体で決まる: `iTKGDirectQ` の主体は引数のとおり。`OwnerCode` は束縛の `"AccessLevel"` (NBA.wl:9675 [確]) が数で 0.95 以上のときだけ引数のとおり、ほかは `"c"`。`Service`・`Model`・`MCP` は常に `"c"`。View は所有者の操作として `"l"` を明示して渡す。
- adapter の `ctx` の上限は `"TierCeiling"` (未満)。オプション `"MaxPL"` (その値以下) は段の中でさらに絞り、計算の前に行とそれを要素に持つ超辺を落とす。戻り値の `"PrivacyLevel"` は中身の最大。

### 10.2 置き場

`<local>` = `$TheKGLocalRoot` → `SourceVaultRoot["LocalState"]`/thekg (core.wl:430 [確])。LocalState の AccessLevel は 0.94 (atrest.wl:265 [審]) なので、PL < 0.95 の平文は保存時の暗号化の対象外 (atrest.wl:244 [審])。段のファイルのほかに `<local>/state/build.json` (段に属さない: adapter ごとの stamp のハッシュ・Status・Reason・Seconds、`BuiltAtUTC`、書き込みに成功した構築ごとに 1 増える `"Generation"`、書いている間だけの `"Incomplete" -> True`) と、構築のロック `<local>/state/build.lock` (フォルダ。10.3)。LocalState が読み書きできないプロセスでは `TheKGProjection` は `Missing["NotVisible"]`、`TheKGBuild` はメモリにだけ作る (同期フォルダへ逃がさない)。メモリにだけ作った構築は、ディスクの {`Generation`, `BuiltAtUTC`} が変わったら捨てる。

### 10.3 構築の手順 (`TheKGBuild[opts]`)

オプション: `"Adapters" -> All` (名前の列・`None`)、`"Slow" -> False`、`"Force" -> False`、`"AdapterOptions" -> <||>`。戻り値: `<|"Status", "Tiers" -> <|段 -> <|"N", "M", "ContentKey", "Written"|>|>, "Adapters" -> {<|"Adapter", "Status", "Reason", "Nodes", "Edges", "Dropped", "Seconds"|>…}|>`。`"Status"` は `"OK"`・`"Partial"`・`"Busy"` (ほかの構築が走っている。何も読まず何も変えない)・`"WriteFailed"` (書ける置き場で一部が書けなかった。`"Written"` は段ごとに実際のとおり)・`"MemoryOnly"` (置き場に書けないプロセス)。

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
3 書く  state に Incomplete の印を書く (全 adapter の stamp を空にする) → cache → <t>.wxf (ContentKey が前と同じなら書き直さない。
     違えば一時ファイル → 改名。置き換え先があるときは 8 回までやり直す) → manifest-<t>.json → 印の無い state (Generation + 1)
     1 つ書けなくてもほかは書き、Status は WriteFailed。印は残る
4 片付け  選んだ adapter の Done[] を呼ぶ (中断のときも)。ロックを放す
```

メモリには `$iTKGProj[t] = {WXF の {パス, 大きさ, 更新時刻, 先頭 256 バイトのハッシュ}, 連想}` を置き、変われば読み直す (更新時刻は秒の単位なので、先頭のバイトで ContentKey の違いを見る)。

**書きかけの間** (12-27): state に `"Incomplete" -> True` がある間、所有者の直接の評価でない主体には、どの段も「構築されていない」と同じに扱う (置き換えに失敗した古い `proj/c.wxf` の行を出し続けないため)。所有者の直接の評価は今あるものを読め、`TheKGStatus[]` は `"Incomplete" -> True` を返す。次に成功した構築で元に戻る。強制終了でロックが残ると、最長 15 分 `Busy` になる (pid の生死は見ない)。語彙索引は `TheKGBuild` では作らない (11.2)。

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
- **既定は別プロセス**: View の [構築] が呼ぶ `TheKGBuildAsync[opts]` は、`ClaudeCode`ClaudeSubmitMailJob[HoldComplete[TheKGBuild[…]; TheKGLexicalBuild["Tier" -> All]], "Label" -> …, "OnDone" -> HoldComplete[読み直しと描き直し]]` (cc.wl:7678-7693 [確]。別の wolframscript で評価してすぐ戻る。メールの要約のジョブと合わせて同時に 1 本) を弱結合で使い、`<|"Status" -> "Submitted", "JobID"|>` を返す。使えない (未読込・`"NoSeat"`・`"AlreadyRunning"`) なら `<|"Status" -> "Unavailable", "Reason"|>` で、View は [この場で構築 (数分ふさがる)] (Queued) を出す。`"Busy"` が返ったら、View は走っている構築の終わりを待って読み直す。
- 別プロセスで読めない出どころは主カーネルで集める: `oops` (状態が主カーネルのメモリにしか無い) は View の [OOPS を集める] (Queued) が `TheKGBuild["Adapters" -> {"oops"}]` を呼ぶ。子のプロセスで `$onWork` が定義されるかは [未] (無ければ `onwork` も同じく [作業ノートを集める])。`mail` の集合は [遅い構築] (`"Slow" -> True`、別プロセス)。

### 10.6 軽い作り直し (足した辺を一覧に出す)

`TheKGBuild["Adapters" -> None]` は adapter を 1 つも読まず、cache と関係ログから組み立て直す (数秒 [推])。`TheKGStatus[]` の `"LogNewer"` (関係ログの {名前, 大きさ} が組み立てたときと違う) が True なら、View の [更新] は先にこれを Queued の中で走らせる。

### 10.7 非干渉 (試験で確かめる不変条件)

段 `l` にだけ入るノード・超辺・イベントを足しても、段 `c` の `proj`・`lex`・`cache` の WXF はバイト一致、`manifest-c.json` は全項目が一致し、エンジンの結果は `===` で同じ。PL を 0.3 → 0.6 に上げたノードは、作り直した後の段 `c` のどのファイルにも Id・件数が無い。

例外が 1 つある (12-27): 段 `l` の行が、段 `c` に既にある対象の PL を 0.5 以上に上げるとき (10.1)、その対象は段 `c` から消える。結果は、はじめから無かったときと同じになる。`TheKGStatus[]` の `"Generation"` は所有者の直接の評価にだけ返す (段 `l` だけが変わった構築でも増えるため)。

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
- 順位: 問い合わせを同じ関数で語にし (ひらがな 1 字の語は捨てる)、`W` の該当の列の和。`Max[2.0, 0.4 × 最高点]` 未満は捨てる (crosslink.wl:259-267 [審] と同じ決まり)。戻りは `{<|"Id", "Row", "Score"|>…}`、索引が無ければ `<|"Status" -> "NoLexicalIndex", "Hint"|>`。キーワード化 (暗黙の問い合わせだけ) は、漢字 2 字以上・カタカナ 3 字以上・英数 3 字以上の連なりを長い順に 12 個まで。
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

Basis `Deterministic` の種を要素に持つ超辺 (D・O 層) を、質量 の順に `"Limit" -> 8` 件。行: `<|"Id", "Type", "Label", "Tags", "Summary", "SummaryPL", "T0", "T1", "Size", "Status", "Layer", "PrivacyLevel", "Mass"|>`。1 件の詳細は保管の `TheKGEdge[id, "MemberLimit" -> 50, "MemberOffset" -> 0]` (要素の行に `Label`・`Kind`・`Role`)。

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
Focus = <|"Status" -> "OK", "At", "Front" -> Win | None, "Open" -> {Win…}, "Skipped" -> 2, "OpenHash" -> "16 桁",
  "Seeds" -> {<|"Ref" -> <|"Scheme", "Value"|>, "Weight" -> 1., "Role" -> "Front", "Group" -> "w1", "Text" -> "窓の題名"|>,
              <|…, "Weight" -> 0.3, "Role" -> "Open", "Group" -> "w2"|>, …}|>
```

- 失敗は `<|"Status" -> "NoFrontEnd" | "Busy" | "NoNotebook"|>`。冒頭で `Stack[]` に `MathLink`CallFrontEnd` があれば `"Busy"` (cc.wl:8231-8232 [審] と同じ判定を自前で持つ)。窓は `Notebooks[]` の先頭 40 枚まで。
- 窓 → 参照 (`TheKGFocusResolve[win]`。純関数): 保存済みのノート・デッキ・翻訳ノート・計算ノートは `Path`。題名が `"Mail: " <> recordId` (maildb.wl:1671 [審]) なら `MailRecordId`、`"oops: " <> counter` (knowledgehome.wl:487 [審]) なら `OOPSCounter`。印 `{"SourceVault", "TheKGRef"}` (`<|"Scheme", "Value"|>`) があればそれ。件名・ラベルだけの題名からは推定しない。未保存のノートと取れない窓は `"Skipped"` に数える。the KG の窓 (印 `{"SourceVault", "TheKG"}`) とパレットは外す。
- 印の読み書きは `NBAccess`NBGetTaggingRule[nb, path]`・`NBSetTaggingRule` (NBA.wl:5001・:5010 [確]) を使う (TaggingRules の直読みは policy lint の SEP-ATTR で Error、NBAccess_policylint.wl:76 [確])。`Notebooks[]`・`NotebookFileName`・窓の題名・`WindowFrame` の読みに lint がどう掛かるかは [未]。Error なら NBAccess に公開の口を足す (25-8)。
- `"Text"` は窓の題名だけ (メモリだけ・記録しない)。手前のノートは latch: `InputNotebook[]` が普通の窓ならそれを覚え、the KG の窓やパレットなら直前に覚えたノートを使う (型は cc.wl:36804-36814 [審])。
- デッキは `Path` だけで種にする。**`SlideGraphSpec[nb]` は呼ばない** (セルの数だけ FE と往復し本文を読む、SW.wl:12979-12980・:3029 [審])。選択セルの `KGNode:<id>` は P2 の後半 (`NBAccess`NBSelectedCellIndices`、NBA.wl:2078 [確] と、CellTags を読む NBAccess の口 [未])。
- `TheKGFocus[opts]` (式で呼ぶ口) はパスを含むので PL 1.0 で返し、`iTKGDirectQ` の主体だけに返す。

### 15.2 追従・記録・Session (P3。既定は切)

- 追従: `ClaudeCode`ClaudeRegisterPollingTick["thekg-follow", fn, "DueFn" -> …, "UsesFE" -> True]` (cc.wl:8059 [確]) に 5 秒おきで登録する。tick は冒頭で `Stack[]` を見て観測し、焦点の鍵が 2 回続けて変わっていたら「焦点が変わった [更新]」を出すだけ。**tick から core を呼ばない**。
- 記録: `SourceVaultCognitionAppendEvent[<|"SubjectRef", "OccurredAtUTC", …|>]` (cognition.wl:274-290 [確]。行単位で暗号化して追記する専用 API) だけで書く。**平文の代替は作らない** (Failure なら記録しない)。入れるのは Id・種類・時刻・`OpenHash`・数だけ。90 日で消す。
- Session: 区切った時間帯 (10 分以上・対象 2 つ以上) を候補として出すだけで、**自動では関係ログに書かない**。所有者が採ったものだけ O 層の `Session` (Id `sv://relation/<Key16>`、PL = max(要素, 0.85)、段 `l`) になる。採用のボタンの横に「同期するログに入る」と出す。

## 16. 補助 View (`TheKGAssistView[opts]`。P2)

### 16.1 決まり

- View の状態は `$iTKVStore[viewId]` 1 つ + 描き直しの合図 `$iTKVDraw` 1 つ。Dynamic は `Dynamic[$iTKVDraw; iTKVBody[vid], TrackedSymbols :> {$iTKVDraw}, DynamicEvaluationTimeout -> 30]` の 1 個で、状態から式を組むだけ (同期の Dynamic。既存の型、nbindex.wl:1158 [確])。状態に無ければ計算せずボタンを出す。状態は 8 個まで、メモリだけ。
- 計算は Queued のボタンと関数の主評価だけ (`ClaudeCode`ClaudeHoldFrontEnd`、cc.wl:8306 [確] があれば包む)。Dynamic・Preemptive・tick の中では FE も core も呼ばない。一覧は Grid (Dataset・OpenerView を使わない)。ボタンに入れるのは viewId と Id だけ (`With[{v = vid, i = id}, Button[…, Method -> "Queued"]]`)。
- core は名前の表 `$iTKVCoreNames` (鍵: Related, Sets, Where, Bridges, Decide (= `TheKGCandidateDecide`), Edge, Resolve, MapRows, Status, Build, ChatContext) を通して `iTKVCore[key, args…]` で呼ぶ (定義が無ければ `Missing["CoreUnavailable", key]` で、その機能が「使えない」と出るだけ)。`iTKVCore` は `Block[{SourceVault`TheKGPrivate`$iTKGNoExit = True}, …]` で core の出口を止める (20 節の 2。series の View と同じ型、seriesview.wl:69-82 [確])。
- PL の印は View が自分で描く (行は 0.5 以上で小さい赤い印、窓は中身の最大が 0.5 以上で赤い枠と「機密 PL x.xx」)。パレット枠の窓はセルの印の対象外 (privacy.wl:260-262 [確])。

### 16.2 窓と入力

- 既定は `CreatePalette[…, WindowFloating -> True, WindowClickSelect -> True, Saveable -> False, TaggingRules -> {"SourceVault" -> {"TheKG" -> {"Role" -> "Assist", "ViewId" -> vid}}}]`、手前のノートの右隣 (型は seriesview.wl:1269-1279 [審])。`"Window" -> "Document"` (普通の窓)・`False` (式) も持つ。viewId ごとに 1 枚。
- **所有者の実機での確認 (2026-12-26 済み)**: 入力欄 1 つのパレットを 2 通りで開いて確かめた。
  - 既定のパレット (`WindowClickSelect` は `False`): 入力欄に文字が入らない。
  - `WindowClickSelect -> True`: 日本語 (IME) を打って確定できる。そのとき `InputNotebook[]` は作業ノートでなくなる (パレットが入力先になる)。
  - したがって既定は `WindowClickSelect -> True` で確定。**対象のノートをボタンの時点の `InputNotebook[]` から取ってはならない**。15.1 の latch (最後に入力先だった普通の窓) だけを使う。
- 入力欄がキーを持っている間の副作用 (隠れた FE で 12-26 に確かめた。ほかの View の窓をクリックしたときと同じ動き): `ClaudeCode` の `iUserNotebook` (cc.wl:36804-36808) と `documentation` の `iDocUserNotebook` (documentation.wl:395-401) は、最初の判定が `WindowClickSelect =!= False` だけなので the KG のパレットを利用者のノートとして返す (予備の `Notebooks[]` の判定は `Saveable === False && WindowFloating` で外す)。`SlideWorkflow` の `iSWNotebook` (SW.wl:3025-3027) は絞らない。つまり、欄をクリックしたままほかのパレットのボタンを押すと、対象が補助 View になる。View の側の対策は「確定のたびに選択を作業ノートへ戻す」(次の項) で、既存の側の対策は U7。
- 隠れた FE では選択を作れない (不可視の窓は `SetSelectedNotebook` で入力先にならない。12-26 に確かめた)。latch は「観測した入力先・その窓の印」を引数に取る純関数にして、stub で試験する。窓の印は `CurrentValue[nb, {TaggingRules, "SourceVault", "TheKG", "Role"}]` で読める (パレットでも `"Assist"` が返る。印の無い窓は `Inherited`)。
- 検索欄: `EventHandler[InputField[Dynamic[値, 代入だけ], String, ContinuousAction -> True], {"ReturnKeyDown" :> 更新}, Method -> "Queued"]` と [検索] [×]。確定の最後に `SetSelectedNotebook[手前のノート]` で選択を作業ノートへ戻す (型は SW.wl:12445-12453 [審])。戻すのは Enter・[検索]・[×]・行のボタン・[更新] のどれでも同じ (latch したノートが閉じていれば何もしない)。続けて語を直すときは欄をもう一度クリックする。式 `TheKGAssistView["Query" -> "…"]` でも渡せる。

### 16.3 更新の流れ ([更新]・Enter・入口。どれも Queued)

連打よけ (`$iTKVRunning[vid]`) → 状態を `"Busy"` にして描き直す → `iTKVCore["Status"]` (未構築なら `"NotBuilt"` で終わる。`"LogNewer"` なら軽い作り直し) → `iTKVObserve[]` (失敗なら前の焦点を使い 1 行出す) → `iTKVCore["Related", seeds, "Query" -> q, "Classes" -> k, "Tier" -> t]` と `iTKVCore["Sets", …]` → 行を切り、中身の最大の PL (数でなければ 1.0) と一緒に状態に置いて `"Ready"` → 描き直す。

### 16.4 中身 (上から)

(1) 見出しの行: 追従しているノートの題・[更新]・[現在地]・状態 (未構築・見えない・古い・語彙索引なし) と [構築]・段の切り替え ([出せる段 c] [手元の段 l])・時刻・「計算中」。(2) 現在地の帯 (17.2)、検索欄、「検索の結果」(`"Hits"`)。(3) 「確定の辺でつながるもの」(`"Linked"`): 区分ごと (`"Sections"` の順) に 6 行。[開く]・題・日付・PL の印・根拠 1 行・「直接」の印・D / O の印・[リンクを足す] [隠す]。(4) 「候補 (未確認)」(`"Suggested"`。段 `l` だけ): 区分ごとに 5 行、薄い地色。[開く]・題・根拠 1 行・[採用] [違う] [隠す]。(5) 「開いているものをつなぐもの」(グループが 2 つ以上のとき上位 5 件。P2 の後半)。(6) 「集合」8 行 (型・名前・タグ・大きさ・期間・[カード])。(7) 「読めていない出どころ」(`"Unread"` が空でなければ必ず出す)。チャット欄は P3。

空の表示は分ける: 未構築 / まだ読んでいない / 見つからなかった (Unread が空のときだけ) / 読めていない出どころがある / the KG にまだ無い / 失敗 (理由と [もう一度])。区分ごとの [全部] は、その区分に固定した複製 (`"Classes" -> {class}`、`"PerClass" -> {30, 20}`、viewId が別) を開く。

### 16.5 行のボタン

- [リンクを足す] (確定・検索の行): 手前のノートの選択位置の後に、Input セル `TheKGAddEdge["RelatedTo", {"<焦点の Id>", "<行の Id>"}, "Label" -> ""]` を `NBAccess`NBInsertInputTemplate[nb, boxes]` (NBA.wl:6212 [確]。使用例は integrityview.wl:48-56 [審]) で挿す。型を書き換えて評価するのは所有者 (有向の型は 1 つ目が tail)。挿せなければ式を View に出して [コピー]。
- [採用] (候補の行): 同じ挿し方で `TheKGCandidateDecide[<|"CandidateKey" -> …, "CandidateType" -> …, "Members" -> {…}|>, "Accept"]`。`"LinkMode" -> "Direct"` のときはその場で記録して [取り消す]。
- [違う] [隠す]: `iTKVCore["Decide", 行 か <|"Id", "Front"|>, "Reject" | "Hide"]` をその場で呼び、行を消して「隠した [取り消す]」を 8 秒出す ([取り消す] は `"Clear"`。時間切れで何もしない)。

### 16.6 [開く] (`TheKGOpen[id]`)

`iTKVCore["Resolve", id]` の `"Open"` を受けて、**既存の「開く」を呼ぶ** (自前の素の窓で開くと、メール本文のセルの機密の印が落ちる)。

`Notebook` は `NotebookOpen[path]`。path は、`Open` の `Args` に `"Path"` があればそれ、`"PathHash"` だけ (PL ≥ 0.95 のノートを 0.7 に射影したノード、8.2) なら core の `iTKGLocate[id]` で解く。`iTKGLocate` は所有者の直接の評価だけが使え (ほかは `Missing["Refused"]`)、パスを戻り値にも保存物にも出さない (12-27)。`Mail` は `SourceVaultMailBrowseOpenMail[recordId, mbox]` (mailbrowse.wl:655 [審]。mbox は `Resolve` が索引行から解き [未]、保存しない)。`OOPSMail` は `SourceVault`Private`iSVOOPSOpenMailDoc[c]` (無ければ `SourceVaultOOPSMailView[c]` を Output セルの窓で。crosslink.wl:474-477 [確])、`OOPSThread` は `SourceVaultOOPSThreadView[id]` (:501 [確])。`Eagle` は `SourceVaultEagleShowSummary[id]`、`Source` は `SourceVaultObjectProperties[uri]` の表 (:479-491 [確])、`URL` は `SystemOpen`。`Set` (超辺・KG のノード) は the KG のカード (17.1)。

`SourceVaultCrossLinkOpen` は閲覧の記録を書く (crosslink.wl:499 [確]) ので呼ばない。開いた窓には `NBSetTaggingRule` で印 `TheKGRef` を後付けする (次の観測で種になる)。

## 17. 一望の図と現在地のボタン

### 17.1 集合の一覧・カード・地図 (P2 の後半)

- `TheKGSetsView[spec, opts]`: spec = `Automatic` (焦点を含む集合) / `{Id…}` / `<|"Type", "Tag"|>`。`"Limit" -> 50`。表 (式に Dynamic を入れない)。
- `TheKGSetView[edgeId, opts]` (カード): 型・名前・タグ・要約 (`SummaryPL` の印。`stale-summary` は「古い要約」)・期間・状態・来歴と、要素の一覧 (役割つき・50 行・[開く])。[タグを付ける] [要約を書く] は、いまの値を入れた `TheKGAnnotate["<edgeId>", <|…|>]` の式を挿す。孤立した超辺には [付け直す]。
- `TheKGMapView[opts]` (出どころの地図): `iTKVCore["MapRows", "Tier" -> t]` の行 `<|"Class", "Type", "Id", "Label", "Count", "Recent" (直近 30 日の要素の数), "T1", "PrivacyLevel"|>` を、区分ごとの帯 (Band) に 40 個・全体 240 個のタイルにする (高さ = `Recent`、色 = 区分、縁 = PL 0.5 以上で赤)。斜投影の `Graphics` (`Graphics3D` は使わない) を Queued のボタンで作って状態に置く。当たり判定は `EventHandler` 1 個 + `MousePosition["Graphics"]` [未]。選ぶと [カード] [ここを焦点に補助 View]。現在地は `"Regions"` の Id のタイルに輪 (`"Sure"`)・破線の輪 (`"Roughly"`)。

### 17.2 現在地のボタン (P2)

[現在地] (Queued): 観測 → `iTKVCore["Where", seeds, "Tier" -> t]` → 状態 → 描き直し。`"Sure"`:「● デッキ『…』› 節『…』／ 議論『…』／ 主題『…』」。`"Roughly"`:「◐ だいたい: …」。`"Unknown"`: 印を出さず「現在地は分からない: <理由>」。[理由] で `"Reason"` を開閉する。[ここではない] は `"Alternatives"` 3 件と「どれでもない」を並べ、選ぶと `"Exclude"` を付けて呼び直す (記録しない。20 秒で閉じる)。`TheKGWhereView[opts]` は帯だけの式。

## 18. チャット欄と LLM に渡す文脈 (P3)

- `TheKGChatContext[<|"Question", "Rows", "Tier", "SessionLevel"|>]` は LLM を呼ばず、束 `<|"Status" -> "OK"|"Empty"|"RouteDenied", "Route" -> "Cloud"|"Local", "PrivacyLevel", "QueryPrivacyLevel", "Citations" -> {<|"N", "Title", "Excerpt", …|>…}, "Prompt", "Dropped"|>` を返す (`"MaxChars" -> 6000`、`"MaxItems" -> 12`)。
- 送り先は View の段で決まる: **段 `l` を表示している間は必ず `"Local"`**。クラウドに聞くときは所有者が View の段を `c` に切り替え、束は段 `c` で計算し直した `Related` の行だけから作る。質問の PL の既定は View の段の下限 (`l` なら 0.51)。`"SessionLevel"` (その View の対話で使った PL の最大) は下げない。段 `c` でも入力の PL が 0.5 以上なら `"RouteDenied"`。
- 束に入れないもの: Role `"Open"` の種 (ほかに開いている窓)、現在地の推定、種の重み、フォーカスの記録、Session、候補 (Cloud のとき)、Id そのもの (番号 [n] だけ)。
- `"QueryPrivacyLevel"` は Cloud が束の PL の最大、Local が `Max[束の最大, 0.51]` (`ClaudeQueryAsync` は 0.5 以下をクラウドへ送る、cc.wl:21753 [審])。View は `"Route"` を先に表示し、PL を計算し直さずに `ClaudeCode`ClaudeQueryAsyncSilent[prompt, callback, PrivacyLevel -> ctx["QueryPrivacyLevel"], …]` (cc.wl:21982 [確]) を呼ぶ。送る前に `NBAccess`NBModelCanHandleAccessLevel` (NBA.wl:7086 [確]) で比べる。答えの [n] は `"Citations"` と照合する。
- 着手条件 [未]: 上限 0.25 のクラウドの provider に 0.25〜0.5 の束が行かないこと。送信の後、llmlog の rollup・freeze log・provenance の spool に問いと束の文が残らないこと (llmlog.wl:239・:286 [審])。

## 19. 公開 API の一覧

表では `SourceVaultTheKG` を省く。段階は書いていなければ P1。取得の関数は `"Tier"` (既定 `"c"`)・`"MaxPL"` を取り、戻り値に `"PrivacyLevel"` を持つ。引数の形が合わなければ `Failure["TheKGBadArgument"]`。

| 名前 [引数] | 戻り値・失敗時 | 節 |
|---|---|---|
| **保管 (`thekg.wl`)** | | |
| `RegisterAdapter[name, spec]`・`Adapters[]` | 登録 (所有者の直接の評価だけ。ほかは `Refused` / `OwnerOnly`、組み込みの名前は `Refused` / `BuiltinName`) / 名前と状態の列 | 8.1 |
| `Build[opts]` | 段と adapter ごとの結果 (同期)。`"Status"` は `OK`・`Partial`・`Busy`・`WriteFailed`・`MemoryOnly` | 10.3 |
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
| `Bridges[seeds, opts]` (P2)・`ChatContext[spec, opts]` (P3)・`Holdout[opts]` (P3) | 12.5 / 18 / 重みの評価 (行列は 1 回だけ作る) | 12.5・18 |
| **View (`thekgview.wl`)** | | |
| `FocusResolve[win]` (純関数)・`Focus[opts]` (どちらも P2 前半) | 参照か Missing / 焦点 (PL 1.0) | 15.1 |
| `AssistView[opts]`・`Open[id]`・`StatusView[]`・`BuildAsync[opts]`・`WhereView[opts]` (P2 前半) | 窓か式 / 開いた窓 / 状態の表 / 10.5 / 帯 | 16・17.2 |
| `SetsView[spec, opts]`・`SetView[edgeId, opts]`・`MapView[opts]` (P2 後半) | 式 | 17.1 |
| `Follow[on]`・`FocusLog[opts]`・`FocusLogPurge[opts]`・`SessionCandidates[opts]` (P3) | 追従の入切 / 記録 / 消した数 / 候補 | 15.2 |

変数: `$TheKGRoot`・`$TheKGLocalRoot`・`$TheKGNotebookLinks` (True)・`$TheKGGraphDefaultPL` (Automatic)、`$TheKGTypeWeights`・`$TheKGRoleWeights`・`$TheKGClassPrior`・`$TheKGKindClass`・`$TheKGGenericLabels`・`$TheKGLexicalInlineMax`・`$TheKGNonExclusive`。

## 20. privacy の契約・私的ストアの宣言・保存時の暗号化

1. **私的ストアの宣言** (`SourceVaultDeclarePrivacySource`、privacy.wl:657-663 [確]): `TheKGRelationLog` (`<root>/log/`。Readers = `SourceVaultTheKGLogEvents`・`…Build`・`…Decisions`) と `TheKGLocal` (`<local>/` の cache・proj・lex・notes。Readers = `…Projection`・`…Build`・`…LexicalBuild`・`…LexicalRank`)。Readers は公開関数の短縮名で書く (監査のグラフは 5 つの文脈だけで、短縮名で当てる。:710-712・:748-754 [確])。
2. **契約と出口** (`SourceVaultRegisterPrivacyContract`、:667-689 [確]。Exit は :655 の 4 値): 取得の関数 は Exit `"Result"` で、戻り値を `SourceVaultPrivateResult[value, pl]` (:605-608 [確]) に通す。View の関数は `"View"` (枠を自分で描く、16.1)、純関数と `Id`・`EdgeKey`・`FocusResolve` は `"None"`。**出口を止める公開オプションは作らない**。内部の変数 `SourceVault`TheKGPrivate`$iTKGNoExit` を 1 つ置き (series の `$iSVSRNoExit` と同じ型、series.wl:1846-1848 [確])、主体が `iTKGDirectQ` のときだけ効かせる (OwnerCode・Model・MCP・Service では無視して必ず出口を通す)。エンジンは保管を、View は core を `Block` で包んで呼び、記録は外側で 1 回。
3. **ヘッドの登録**: 承認ヘッド (`NBAccess`NBRegisterApprovalHeads`、NBA.wl:5414 [確]。型は series.wl:3803-3808 [確]) に、ファイルへ書く公開の頭を全部載せる: AddEdge・Annotate・Retract・Decide・Reanchor・CandidateDecide・Build・LexicalBuild・BuildAsync・FocusLogPurge・RegisterAdapter・RegisterCandidateGenerator (P1 で登録しているのは、Reanchor・BuildAsync・FocusLogPurge を除く 9 つ)。承認の対象の変数 (`NBAccess`NBRegisterApprovalSetSymbols`) に `$iTKGInCore`・`$iTKGNoExit`・`$iTKGAdapters`・`$iTKGBuiltinAdapters`・`$iTKEGenerators`・`$iTKEOwnGenerators` を載せる (12-27。SystemDoctor の Policy の基準の受け入れが要るかは [未])。機密ヘッド (`NBAccess`NBRegisterConfidentialHead`、NBA.wl:6146 [確]。型は nbindex.wl:1199-1203 [確]) に、段 `l` を返しうる取得の関数 (水準は [未]) と、Focus・Where・FocusLog・SessionCandidates (1.0) を載せる。
4. **保存時の暗号化**: the KG のファイルは PL < 0.95 だけなので対象外 (10.2)。公開名はレビュー済みの台帳 `SourceVault_info/privacy/privacy_reviewed.m` に足す。
5. **NBAccess の検証への依存** (12-27): 承認ヘッドと承認の対象の変数は、提案コードが素の書き方をしたときだけ効く。頭の検査を通り抜ける書き方があることを、本物の NBAccess を読み込んで確かめた (the KG の外で、前からあるもの。直すか・直し方は所有者の判断で、別の作業にした。25-23)。それが直るまで、提案コードは同じカーネルの中で the KG の内部の関数と変数に触れ、段 `l` の projection も読める。**これを the KG の 3 本の中で閉じきることはできない** (どの守りも、同じ書き方で書き換えられる)。the KG が自分で行うのは次の 3 つまでで、印や表を重ねて守りを厚くすることはしない: (a) 後で所有者の評価の中で走るコードを受け取る口 (adapter・候補の生成器の登録) は、関数の入口で主体を見る (8.1・14.1)。(b) パスを返す口は所有者の直接の評価だけ (16.6)。(c) 取得の関数は出口で PL を記録する (上の 2)。

## 21. 実装の決まりと罠

- 文字コード: `thekg.wl`・`thekgadapters.wl`・`thekgengine.wl` は ASCII (日本語は `\:XXXX`)、`thekgview.wl` は UTF-8。先頭に `(* :CodePrivacyLevel: 0.0 *)`。公開の文脈は `SourceVault``、内部は `SourceVault`TheKGPrivate``・`TheKGEnginePrivate``・`TheKGViewPrivate`` (接頭辞 iTKG・iTKE・iTKV)。
- 読み込み: `SV.wl` のサブファイルの列 (:16751-16819 [確]) の末尾 `"SourceVault_seriesview.wl"` の後ろに、4 本をこの順で足す 1 か所だけ。service の読込一覧 (servicemanager.wl:2532-2539 [確]) には入れない。
- 弱結合: 相手の関数は `SourceVault`F` と完全修飾し、`Length[DownValues[…]] > 0` を見てから呼ぶ。the KG から重い読み込み (`SourceVaultOOPSEnsureLoaded`・索引の走査・解錠) を起こさない。
- 罠: `SourceVaultPrincipalOwnerQ[]` (9.3)、`SourceVaultWithLock` の `Check` (9.4)、`iSVMDIxPrivacy` と作業項目の窓 (8.2)、`SourceVaultNotebookUUID` (6.3)、`SourceVaultCrossLinkOpen` (16.6)。mbox 名・パスをコードと保存物に書かない。

## 22. 試験と確かめ

- 名前は `test codes/SourceVault_thekg_<名前>_test.wls` (ASCII)。UTF-8 の下書きは `test codes/_thekg_drafts/` に置き、`to_ascii_wl.py` で変換する。回帰の一覧 `regress_names.txt` に足す (どちらも `test codes/_llmdefense_handoff_20261114/` [確])。
- 隔離: 読み込みの前に `$SourceVaultCoreRoot`・`$SourceVaultRoots`・`SourceVault`$SourceVaultProvSpoolRoot`・`$SourceVaultKGRoot`・`$TheKGRoot`・`$TheKGLocalRoot` を一時フォルダへ向け、`$ClaudeFreezeLogEnabled = False` にする。UTF-8 の .wl は `Block[{$CharacterEncoding = "UTF-8"}, Get[…]]`。FE の試験は adapter を走らせない。
- (1) store: Id の正規化、Key の固定値、役割の表、主体 (未束縛は書ける。`Model` は `Refused`)、追記と fold (順不同・重複・壊れた行・Clear)、非干渉 (10.7)、`ContentKey` が同じなら書き直さない。
- (2) adapters: adapter ごとに作り物の入力 (`"AdapterOptions"`) で、行・層・PL を見る。
- (3) engine: 純関数 (質量の保存・S 層が行列に無い)、種のグループ、`Linked` と `Suggested` の分け方、段 `c` で `Suggested` が空、関所 (14.2 の 3 の固定例)、Where の 3 段と `Refused`、無関係な題の組 (語尾「について」・事務の決まり文句・英字だけの短い一致。作り直した題) が候補に出ない。最初に語彙索引を合成の 5.5 万文書で計測する (構築の秒数・`MaxMemoryUsed[]`・大きさを Print。目安は構築 60 秒・常駐 500 MB)。
- (4) 結合: 作り物の KG 2 つ + メールの索引 → Build → Seeds・Related・Where・Candidates → `CandidateDecide["Accept"]` → 軽い作り直し → `Linked` に出る → 段 `c` は不変。
- (5) privacy gate: ログへの追記に届く公開記号が全部承認ヘッドにある。所有者の直接以外の主体では、どのオプションの組でも `SourceVaultEvaluationPrivacy[]` ≥ 戻り値の `"PrivacyLevel"`。`"MBox" ->` の右に文字列リテラルが 0。12-27 に足したもの: 提案コード・Model・MCP・Service・OwnerCode は adapter も候補の生成器も登録できない。adapter の表から取り出した `Read`・`Resolve`・`Locate` は、core の外では行・題・パスを返さない。元のストアで PL が上がった対象は、次の普通の Build で段 `c` のファイルから消える。
- (7) stores (12-27): 各ストアの本物のモジュール (series・eagle・NBAccess・papernb・slidedeck・slideproject・`SourceVaultSources`・oopsseed) を一時の根で読み込み、合成データを adapter の `Read` と `Build` に通す。adapters の試験の代役の行のキーが、本物の行のキーに含まれることも固定する。メールの索引 (maildb) は対象外 [未]。
- 試験は core・store・adapters・engine・integration・privacy・stores の 7 本。作り物を作る `iTKGFixture` は `test codes/_thekg_drafts/thekg_fixture.wl` に移した (`thekg.wl` を 150 KB 以下に保つため。使う試験は冒頭で Get する)。
- (6) view: 隠れた FE で、状態から式が組める・Dynamic が 1 個・ボタンが Queued。キー入力は実機 (16.2)。実データでの確かめは所有者が `TheKGSelfCheck[]` で行う。

## 23. 段階と受け入れ条件、実装の単位

| 段階 | 入るもの | 受け入れ条件 |
|---|---|---|
| P1 | 保管・adapter 7 つ・エンジン (Seeds・Search・Related・Sets・Where・生成器 3 つ・CandidateDecide)・結線 | 22 節の (1)〜(5) が通る (実データに依る条件は置かない) |
| P2 前半 | 観測・補助 View・Open・StatusView・BuildAsync・現在地の帯 | (6) と実機の確認。所有者の機械の `SelfCheck` で段 `c` に PL ≥ 0.5 が 0 件。所有者が選んだ 10 個の種で、Suggested の上位に決定的なリンクのある対象が出ない |
| P2 後半 | 集合の一覧・カード・地図・区分を固定した複製・つなぐもの (Bridges と生成器 Bridge)・Reanchor と Supersedes・選択セルの種・[遅い構築] | 足した辺・付け直しが画面に出る |
| P3 | 追従・記録・Session・チャット欄・メールの段落・Holdout・生成器 CrossLink (名指しだけ) | 18 節の着手条件 |
| P4 | 埋め込みと意味の地図・LLM による判定 (候補を足せない・層は S のまま)・Theme・0.85 の段・PPR の作り置き・`log/c` の保守 | — |

実装の単位 (U2 と U3 は U1a のあと、互いに独立に作れる):

| 単位 | ファイル | 担当範囲 | 依存 |
|---|---|---|---|
| U1a | `thekg.wl` | Id (6 節)・Key・型と役割の表・`iTKGAssemble`・作り物を作る `iTKGFixture[]` | なし |
| U1b | `thekg.wl` | 主体・adapter の登録と構築・関係ログと fold・projection・取得と書き込みの API・MapRows・SelfCheck・契約とヘッド | U1a |
| U2a / U2b | `thekgadapters.wl` | kg・slideproject・registries・sources・onwork・mail の索引行 / mail の Thread・Series・Business と oops | U1a |
| U3 | `thekgengine.wl` | 語彙索引の計測 → 純関数 → 語彙 → Seeds・Search・Related・Sets・Where → 生成器 3 つ・CandidateDecide | U1a |
| U4 | `SV.wl`・試験 | :16819 の結線 (core の 3 本)、結合試験、privacy gate、`regress_names.txt` | U1b・U2・U3 |
| U5 | `thekgview.wl` | (実機の確認は 12-26 に済み、16.2) 観測 → AssistView・Open・StatusView・BuildAsync・WhereView、4 本目の結線、試験 (6) | U4 |
| U6 | 4 本 | P2 後半 | U5 |
| U7 | 既存ファイル (所有者の承認のあと。bak へ退避してから) | 窓の印 `TheKGRef` (maildb・mailbrowse・oopsseed・knowledgehome・SW の「開く」)。`InputNotebook[]` の除外 5 か所 (cc.wl:36804-36814、documentation.wl:395-401、SW.wl:3025-3027・:3236-3238、seriesview の下書きの `iSVSPRefreshNotebook`)。除外の形は the KG 専用の印でなく、既存の予備の判定と同じ「`Saveable === False && WindowFloating` の窓は利用者のノートでない」を最初の判定にも掛ける (16.2 の実機の確認で必要と分かった)。パレットの入口 (RoutineWork の下書きと、`series_view_test_draft.wls` のボタンの数 16 → 17・17 → 18 と `LeafCount[pal] < 1500`。発表パレットは SW.wl:12787-12790 の後) [審] | U5・25-7 |
| U8 | 文書 | `SourceVault_info/docs/api_thekg.md`・`api_thekgview.md`、`docs/examples/thekg_assist_usage.nb` (入力セルだけ)、`privacy_reviewed.m` | U4・U5 |

単位の間の取り決め: U1a ↔ U2 = 8.1 の `Read` の戻りと 5.1・5.2 の行。U1 ↔ U3 = 10.4 の連想と `iTKGAssemble`、`TheKGId`・`TheKGEdgeKey`・`TheKGDecide`・`TheKGDecisions`・`TheKGStatus`。U3 ↔ U5 = 11.1 の種、12.1 の束、13 の連想、14.3 の入口、16.1 の名前の表。View は core が無くても読み込める。

## 24. 採らなかった案

- 方式: LLM で全段落から entity と関係を抽出して要約を先に書く (費用と、段ごとの要約の複製)。`Graph` 型・Hypergraph パクレット・外部 DB を正本にする。埋め込みの索引 (P4 まで)。利用回数で確信度を上げる (自己増幅)。汎用のイベントログ (`SourceVaultAppendEvent`) に積む。
- 設計 3 本の案で採らなかったもの (本文の各節に「作らない」と書いた): 出口を止める公開オプション、S 層の重みのオプション、所有者以外の書き込みの保存、`SeriesId` の D 層、訂正の保存、記録の平文の代替、tick から core、5 本目のファイル。
- 骨格と違う扱い: 型 `Business` を足した。4 本目のファイルを adapter に使った (25-15)。Reanchor の適用と Bridges を P2 に回した (Assert に Anchor を書くことは P1)。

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
| 12 | クラウドの束は段 `c` で計算し直し、段 `l` の View からは送らない (P3) | そうする |
| 13 | [隠す] の記録は手前の種 1 つと行だけ。[リンクを足す] は式テンプレート | そうする |
| 14 | 追従と記録 (P3) は既定で切。Session は自動で書かない | そうする |
| 15 | 4 本目のファイルを adapter に使い、P3 の追従は `thekgview.wl` に入れる (150 KB を超えたら分ける) | そうする |
| 16 | 汎用ラベルの一覧、Defer の 180 日、地図の高さ (直近 30 日) | 表の値 |
| 17 | adapter と候補の生成器の登録は、所有者の直接の評価だけ (承認を通った提案コードでも登録できない) (12-27) | そうする |
| 18 | 1 つの対象の PL は、全 adapter の行の最大 (10.1) | そうする |
| 19 | PL ≥ 0.95 のノートを 0.7 に射影したノードは、`Resolve` でパスを返さない。[開く] は所有者の直接の評価の中でだけパスを解く (16.6) | そうする |
| 20 | 書き込みが途中で失敗している間 (`"Incomplete"`)、所有者の直接の評価でない主体には段を出さない (10.3) | 出さない。作り直すまでクラウドの束は空になる |
| 21 | Eagle の項目は遅い構築 (`"Slow" -> True`) だけで読む。PL の設定を変えた後は、次の遅い構築まで前の行が残る | そうする |
| 22 | 所有者が自分で登録した生成器を `"Default" -> True` にできる | できる |
| 23 | NBAccess の検証の抜け (20 節の 5) を直すか・直し方 | 別の作業で所有者が決める。the KG は 20 節の 5 の (a)〜(c) まで |
| 24 | Where の「だいたい」の下限、要素が 500 を超える超辺が種のとき、Subgraph の根・節のノードをどの集合に入れるか、Related の既定の予算 1 秒 (30 万ノードでは `Truncated`) | 今の値のまま |
| 25 | `onwork` が構築のたびに作業ノートを全部走査する秒数、`slideproject` が全スライドの頭を読む秒数 | 実機で測ってから決める |

## 26. 付録: 審査の指摘と対応

- 方針 (21): B1 9.3・20、B2 7・8.2、B3 8.2・14.2、B4 14.2、B5 18、B6 13、B7 20。M1 10.1、M2 13・15.1・20、M3・M4 18、M5 10.2・10.4、M6 9.5、M7・M8 9.3、M9 11.3、M10 14.3、M11 15.2、M12 9.1、M13・M14 12.2、M15 22・23、M16 15.2、M17 18 (一部 [未])、M18 15.1。m1 7、m2 6.3・18、m3 25-1、m4 8.1、m5 8.2、m6 15.2、m7 U7。
- 実装可能性 (22): F1 19・23、F2 10.5・10.6・23。F3 11.2・22、F4〜F6・F17 8.2、F7 20、F8 15.1、F9 16.6、F10・F11 16.2・U7、F12 22、F13 23、F14 21、F15 20、F16 16.1、F18 9.4、F19 19、F20 15.2、F21 行番号を直した。
- 整合 (23): B1 9.3、B2 16.1・19。M1 10.1、M2 9.2・13・14.3、M3 10.5・10.6・16.4、M4 10.4、M5 6.2・11.1・15.1、M6・M7 12.2・12.5・16.4、M8 6.4 (P3)、M9 8.2・23、M10 18、M11 15.2、M12 16.1・20、M13 5.3、M14 22・23、M15 U7、M16 4・21、M17 12.1・12.3、M18 9.5。m1 10.1、m2・m3 20、m4 19・22、m5 7、m6 5.3・8.2・9.2・10.5・19、m7 15.2、m8・m9 12.2、m10 7・9.3、m11 12.3・25-10、m12 9.1。
- [未] の箇所: 5.4・8.2・10.5・14.2・15.1・16.2・16.6・17.1・18・20・22。
- **12-27 のコードレビュー** (P1 の 3 本。privacy・store・adapters・engine・robust の 5 観点、指摘ごとに別の担当が反証を試みた): 指摘 33 件 (確定 32・起きうる 1・反証 0) と、検証で見つかった追加 8 件。対応した節: 登録できる主体 8.1・14.1・25-17、core の中の印 8.1、対象の PL の最大 10.1・10.7、取り消しを低い段にも届ける 9.3、fold の主体 9.5、`Id` の読み取り 6.2、パスを返さない `Resolve` 8.2・16.6・25-19、構築のロックと書きかけの印 10.2・10.3・25-20、ストアごとの読み方 8.2、エンジンの性能と関所 12.2・14.2・11.2、試験 22。直していないもの: NBAccess の検証の抜けと、段 `l` の projection をカーネルの中の変数に持つこと (20 節の 5・25-23)、`Decide`・`Retract` の秒数 (9.4)、強制終了で残るロック (10.3)。
