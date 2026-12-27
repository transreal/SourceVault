# 調査メモ: 巨大な知識グラフの可視化とブラウズの UI (一望・焦点と文脈・ハイパーグラフの描画)

- 作成日: 2026-12-26
- 使った WebSearch: 18 回 (上限 18 回)。WebFetch で一次情報を読んだものは 6 節で「確かめた」に分類した。
- 手元の確かめ: Wolfram Language 15.0.1 (Windows) のカーネルで、関数の有無と軽い計時だけを行った (4.6 節)。ファイルは作っていない。
- 添付のスクリーンショットは見られなかった。動画のページから取れたのは題名「技研魂 最近の作業環境」だけで、画面の中身は依頼文の説明 (多数の対象を 3 次元の塊として並べ、選ぶと詳細の窓が開く) に基づいて位置づけた。

---

## 1. 要点

1. **一望の図の単位は「ノード」でなく「領域 (意味の近さで決まる連続した区画)」にする。** ノード-リンク図の評価研究 152 件のうち 80% は 100 ノード以下で、細かい読み取りができる目安は「約 200 ノード・密度 10%」とされるが、それも研究者の経験則である (Yoghourdjian et al. 2018)。1,000 ノードを超える図で成り立つのは overview の課題だけである。
2. **地図の比喩には評価の裏付けがある。** 領域を塗った図 (node-link-group、GMap 型) は、集合に関する課題で正答率 約 95% と最良で、ノード-リンク図より全体で約 8% 正確 (Saket et al. 2014)。地図型は数日後の想起もよい (Saket et al. 2015)。ただし領域が飛び地になると読みにくくなる。
3. **日々の作業の主役は「検索 → 文脈を見せる → 求めに応じて広げる」の小さい図と一覧である** (van Ham & Perer 2009 の DOI グラフ)。一望の図は「何がどこにあるか」「いまどこにいるか」の定位に使い、作業の中心にはしない。Obsidian の利用者の声 (逸話) も、全体のグラフより local graph と backlinks が使われるという方向で一致する。
4. **補助 View は「一覧が主、図は従」にする。** LLM + 知識グラフの UI の調査 (LinkQ、2025) では、結果のグラフを主に使った参加者は 0 人で、表が好まれた。さらに、図があるだけで LLM の誤った答えへの信頼が上がった。推定で付けた辺は見た目を変え、根拠を添える。
5. **歪める表示 (fisheye) は採らない。** レビュー (Cockburn et al. 2008) は、歪みが目標の捕捉と空間の把握を損なうとし、overview+detail が好まれると結論している。段階の切り替えは「同じ座標・同じ代表ノードを保ったままの semantic zoom」+ ミニマップにする。
6. **超辺は場面で描き分ける。** 囲み線 (Euler / Bubble Sets 型) が読めるのは数個〜数十個まで、時系列・行列型 (PAOHVis など) で数百、どの方式も 1,000 を大きく超えない (Fischer et al. 2021)。集合が数百あるときの主表示は「集合の一覧 (表)」で、囲み線は近傍の図で同時に 3 つまで、作業セッションの超辺は PAOHVis 型の時系列にする。
7. **3 次元の「街」風の画面は、出どころ別の在庫と活動の一望には使えるが、関係の読み取りには向かない。** 3 次元のグラフの利点は立体視 + 運動視差があるときに出る (Ware & Mitchell 2005)。平面のモニタでは 2.5 次元 (高さを 1 つの量に使う) に留める。
8. **描画の負荷はカーネルでなく FE にある。** 手元の計時では、10,000 ノード・30,000 辺の配置は 2.3 秒、コミュニティ検出は 0.2 秒、20 万点の密度ラスタは 0.12 秒、10 万点の最近傍の当たり判定は 0.02 秒だった。ノートブックの中では「カーネルで作った密度ラスタ + 数百個のベクタの領域・ラベル + クリックは Nearest で判定」にすれば FE を使わずに全体図を作れる。ノード単位の全体図が要るなら WebGL を別窓に出す。
9. **Wolfram Language 15.0.1 の System` には Hypergraph の名前を持つ組み込み関数が無い** (手元で `Names["System`*Hypergraph*"]` が空)。ハイパーグラフはパクレット WolframInstitute/Hypergraph (v1.3.0、MIT) にあるが、この PC には入っていない。描画は 2 部グラフ (incidence) 表現を自前で描くのが確実である。

---

## 2. 主な方式・システム・論文の一覧

### 2.1 大きなグラフの一望 (hairball への対策)

| 名前 (年) | 何をするか | 長所 | 短所 | 規模の目安 | 出典 |
|---|---|---|---|---|---|
| Yoghourdjian et al.「Exploring the limits of complexity」(2018) | ノード-リンク図の実験 152 件のサーベイ | 「どの大きさまで読めるか」の現状を数で示す | 上限そのものは実験で確かめられていない | 80% が 100 ノード以下、74% が 200 辺以下、78% が密度 10% 未満。1,000 ノード以上の 18 件中 13 件は overview の課題 | https://arxiv.org/abs/1809.00270 |
| van Ham & Perer「Search, Show Context, Expand on Demand」(2009) | 全体を描かず、焦点のまわりの関心度 (DOI) の高い部分グラフだけを出し、求めに応じて広げる | 規模に依らない。検索と結び付く | 全体像は見えない。DOI の重みの調整が要る | 300 万件の判例の引用グラフで実演 | https://dig.cmu.edu/publications/2009-doigraphs.html |
| GMap (Gansner, Hu, Kobourov 2010) | グラフとクラスタを地図 (国) として描く | 集合の課題・記憶に強い (下の 2 件) | 国が飛び地になりうる。飛び地は読みにくい | 数千ノード | https://experts.arizona.edu/en/publications/gmap-visualizing-graphs-and-clusters-as-maps/ |
| Saket et al.「Node, Node-Link, and Node-Link-Group Diagrams」(2014) | 点だけ / ノード-リンク / 領域つき の 3 種を比較 (36 人、81 課題) | 領域つきが集合の課題で 約 95%・最速、全体で NL より約 8% 正確 | 辺や点が増えるとネットワークの課題の正確さは落ちる | 小〜中規模 | https://ar5iv.labs.arxiv.org/html/1404.1911 |
| Saket et al.「Map-based Visualizations Increase Recall Accuracy」(2015) | 地図型とノード-リンク図の記憶を比較 | 地図型の想起が良く、数日後も差が残る | 課題は想起だけ | — | https://diglib.eg.org/handle/10.1111/cgf12656 |
| ZMLT (De Luca et al. 2019) | 多段の木に基づく地図型の semantic zoom | 各段に「本物の」ノードと経路だけを出す。上の段のノードは下の段にも必ず出る。ラベルが重ならない | 木に落とすので辺の多くは描かない。利用者評価は無い | 大規模 (ブラウザの試作) | https://arxiv.org/abs/1906.05996 |
| 階層の集約 (Elmqvist & Fekete 2010) | 集約した印 (meta-node) の設計指針 | 規模に強い | meta-node / edge bundling は一般の人には読みにくいという報告 (Wojton et al. 2014、ZMLT 論文が引用) | 任意 | https://cs.au.dk/~elm/pdf/hieragg.pdf |
| edge bundling | 辺を束ねて見通しをよくする | 大域の流れは見える | 個々の辺が追えない。束ねによる歪みとのトレードオフ。読みやすさの実験は少ない | 数千辺 | https://arxiv.org/pdf/1701.00921 |
| Embedding Atlas (Apple 2025) | 埋め込みの 2 次元の地図。密度によるクラスタと自動ラベル、連動するメタデータの図 | 数百万点を実時間で描く。オープンソース (MIT)。pip / npm | ブラウザの画面。完全なオフライン動作は未確認 | 数百万点 | https://arxiv.org/abs/2505.06386 |
| DataMapPlot | クラスタにラベルを付けた「データの地図」の作図 (静的 / 簡単な対話) | ラベルの配置を自動で整える。オフライン用の設定あり | Python。規模の記載は見つからず | — | https://datamapplot.readthedocs.io/en/latest/ |
| BERTopic の図 | トピックの地図 (c-TF-IDF の埋め込みを UMAP で 2 次元に)、文書の地図、階層 | トピック単位の一望 | 文書の図は埋め込みを先に縮約しておかないと重い | — | https://maartengr.github.io/BERTopic/getting_started/visualization/visualization.html |
| Open Knowledge Maps | 検索の上位 100 件を「領域 (泡)」に分けた地図 | 1 文書は 1 領域だけ。領域名は TF-IDF の上位 3 語。「100 件は検索結果 1 ページの 10 倍で、それ以上は認知の負荷」と明記 | 位置は「目安」でしかないと自ら注記 | 100 件 | https://openknowledgemaps.org/faq |
| Connected Papers / Litmaps | 種の論文から類似の論文の図 (共引用・書誌結合)、Litmaps は時間軸 | 種を中心にした小さい図 | 手法の詳細は非公開の部分がある | 数十件 | https://libguides.hkust.edu.hk/citation-chaining/citation-mapping-tools-comparison |
| cosmos.gl / Cosmograph | 力学配置と描画を GPU で行う | 約 100 万ノード・辺。CPU の配置は 10 万あたりで詰まる | 利用条件 (非商用の条件の有無) は版ごとに要確認 | 〜10^6 | https://openjsf.org/blog/introducing-cosmos-gl 、https://nightingaledvs.com/how-to-visualize-a-graph-with-a-million-nodes/ |
| Sigma.js | WebGL のグラフ描画 (graphology の上) | 「数十万のノードと辺」。拡大に応じてラベルが出る | 配置は別に計算 | 〜10^5 | https://www.sigmajs.org/ |

### 2.2 焦点と文脈

| 名前 (年) | 要旨 | 設計への含意 | 出典 |
|---|---|---|---|
| Cockburn, Karlson, Bederson「A Review of Overview+Detail, Zooming, and Focus+Context Interfaces」(2008) | 4 つの方式 (overview+detail、zooming、focus+context、cue) のどれも理想でない。overview+detail は視線の行き来に手間がかかるが好まれる。zooming は切り替えのたびに位置を見失う (アニメーションで和らぐ)。歪みは方向・距離の把握を損ない、目標の捕捉を悪くする | 歪める表示は採らない。ミニマップ + 段階の切り替え + cue (強調・減光) を組み合わせる | https://www.microsoft.com/en-us/research/wp-content/uploads/2008/01/cockburn-ComputingSurveys09.pdf |
| Hornbæk & Frøkjær (2001) | 文書を読む実験。fisheye は速く読めるが、overview+detail の方が理解がよく、ほぼ全員が overview+detail を好んだ | 一覧 + 詳細の 2 枚構成を基本にする | https://khoury.northeastern.edu/home/futrelle/teaching/isu535sp2004/finalpapers/p293-hornbak.pdf |
| DOI の式 (van Ham & Perer、解説スライドで確認) | DOI(x｜y,z) = α·API_diff(x) + β·UI_diff(x,z) + γ·D(x,y)。y は焦点、z は検索語。関心度をグラフの上に拡散させ、貪欲法で「y を含む・大きさ S 以下・関心度の合計が最大の連結部分グラフ」を取る。広げる方向は 5 個未満だけ強調 | 補助 View の小さい図の作り方にそのまま使える | https://teaching.vda.univie.ac.at/vis/14s/Presentations/140520_Markovic.pdf |
| Remembrance Agent / JITIR (Rhodes & Maes 2000) | 書いている文 (直近の約 500 語) を問い合わせにして、関連する過去の文書を常時・控えめに横に出す | 「求められなくても出すが、邪魔をしない」補助 View の原型 | https://dspace.mit.edu/handle/1721.1/9022 |

### 2.3 個人の知識ツールと、LLM つきの文脈パネル

| 名前 | 分かったこと | 確かさ | 出典 |
|---|---|---|---|
| Obsidian の graph view | 全体のグラフは「きれいなだけ」という声が多く、local graph (深さのスライダつき) と backlinks が実用という声が多い。全体のグラフを「どこが育っているか」の内省に使う人もいる | フォーラムとブログ (逸話)。統制された実験ではない | https://forum.obsidian.md/t/whats-the-point-of-the-graph-view-how-are-you-using-it/71316 、https://obsidian.md/help/plugins/graph |
| Ferreira et al.「Second Brains」(2025) | Obsidian を使う研究者の事例研究。検索の仕方が、ノートの作り方・保ち方を決める。検索の経路は検索欄・タグ・リンク・graph view の 4 つ | 要旨は確認。graph view の評価の詳細は未確認 | https://arxiv.org/abs/2509.20187 |
| Smart Connections (Obsidian のプラグイン) | 開いているノートに意味の近いノートの一覧を横に出す。ノートを替えると更新、一時停止で固定、結果のピン留め・非表示、ドラッグでリンクを作る、結果をまとめて LLM の文脈に送る。埋め込みはローカルが既定 | README で確認 | https://www.github.com/brianpetro/obsidian-smart-connections |
| Graphologue (UIST 2023) | LLM の答えをノード-リンク図にし、本文・アウトラインと同期させる | 7 人の評価 | https://arxiv.org/abs/2305.11473v2 |
| Sensecape (UIST 2023) | キャンバス + 階層の表示で抽象度を行き来する。探索した概念が増えた (68.3 対 22.8) | 被験者内の実験 | https://arxiv.org/pdf/2305.11483 |
| LinkQ (Li et al. 2025) | チャット欄 + 問い合わせの図 + 結果の表 / グラフ。14 人の実務者。結果のグラフを主に使った人はいない (表が好まれた)。図があることで、誤った答えも信頼されやすくなった | 定性の調査 | https://arxiv.org/html/2505.21512v1 |

### 2.4 ハイパーグラフと集合の描画

| 方式 | 描き方 | 読める規模 | 評価 | 出典 |
|---|---|---|---|---|
| Euler / Venn 図 | 集合を閉曲線で囲む | Venn は 3〜4 集合まで | 古典 | https://upset.app/ |
| Bubble Sets / Kelp / KelpFusion | 既にある配置の上に囲み線や帯を重ねる | 「非常に低い」(10 未満) | サーベイには評価の記載なし | https://ar5iv.labs.arxiv.org/html/2107.13936 |
| extra-node (2 部グラフ・incidence) | 超辺を 1 つの補助ノードにして、メンバーと線で結ぶ。大きさ n の超辺に線は n 本 | 「高い」(数百) | 定性・定量の評価あり | https://arxiv.org/pdf/1707.00115 |
| PAOHVis (Valdivia et al.) | ノードを行、超辺を縦線にして時間順に並べる | 「中」(数十〜数百) | 事例 + 利用者評価 | https://ar5iv.labs.arxiv.org/html/2107.13936 |
| 行列 (incidence matrix、Hyper-Matrix) | 行 = ノード、列 = 超辺 | 「高い」。ただし 1,000 を大きくは超えない | 限定的 | 同上 |
| UpSet (Lex et al. 2014) | 集合の交わりを行列の行にして、大きさを棒で示す | 集合は「3 より多く、約 30 未満」が最適。個々の要素は見えない | 広く使われる | https://upset.app/ |
| HyperNetX の widget | Euler 型 (力学配置) と 2 部グラフ型を切り替える。位置は両方で共通。所属が同じノードを 1 つに畳む。隠す・除く・固定 | 大きさの目安の記載なし (小規模向け) | — | https://hypernetx.readthedocs.io/en/latest/widget.html |
| WolframInstitute/Hypergraph (パクレット) | 記号的な Hypergraph オブジェクト、SimpleHypergraphPlot、HypergraphIncidenceMatrix、HypergraphToGraph、HypergraphDraw など 56 個 | 大きさの上限の記載なし (HypergraphLargeQ という名はある) | — | https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ |
| 集合の可視化のサーベイ (Alsallakh et al. 2014 / 2016) | 技法を 6〜7 群に分類 | 技法ごとの上限の表は本文で要確認 | — | https://diglib.eg.org/items/610b82d5-a94c-45b7-8d53-10ec30b9beb7 |

Fischer et al. (2021) のまとめ: ノード-リンク系は数個 (Venn) から数十個、時系列・行列系は数百のノードと超辺まで。約 1,000 を超えるものは無く、対策は extra-node、集約と部分集合の取り出し、領域に特化した密な表現である。標準のベンチマークも指標も無い。

### 2.5 3 次元の表示と「街」の比喩

| 研究 | 結果 | 出典 |
|---|---|---|
| Ware & Franck (1996) | 頭部連動の立体視で、理解できるグラフの大きさが約 3 倍 | https://cs.brown.edu/courses/cs237/2000/1999/ware.pdf |
| Ware & Mitchell (2005) | 高解像度の立体視 + 運動で、経路をたどる課題が未熟練者で 333 ノード、熟練者で 1,000 ノードまで誤り 10% 未満。2 次元の約 10 倍 | https://scholars.unh.edu/ccom/355 |
| Huang, Pfister, Yang (2023) | 20 人。全体を見渡す課題は VR が正確で好まれた。ただし 3 課題中 2 つでは同等か遅く、2 つのグラフの比較は VR が苦手 | https://arxiv.org/abs/2301.11516 |
| Zhang et al. (GD 2025) | 18 人。立体視のグラフの読み方を視線で分析。視線の指標が認知の負荷の客観的な目安になる | https://drops.dagstuhl.de/storage/00lipics/lipics-vol357-gd2025/LIPIcs.GD.2025.11/LIPIcs.GD.2025.11.pdf |
| CodeCity (Wettel, Lanza, Robbes、ICSE 2011) | 41 人の統制実験。街の比喩 (クラス = 建物、パッケージ = 街区) で、理解の課題の正答が有意に増え、時間が有意に減った | https://2011.icse-conferences.org/content/software-systems-cities-controlled-experiment.html |

---

## 3. 比較と選び方

前提: 利用者 1 人、ローカル、Wolfram Language のノートブックが UI、段ごとの権限、データは増え続ける、Dynamic は 6 秒、カーネル 1 本。

### 3.1 採るもの

| 採る方式 | 理由 |
|---|---|
| **DOI による文脈の部分グラフ** (検索 → 文脈 → 求めに応じて広げる) を補助 View の中心に | 規模に依らず、描くのは常に 30〜50 ノード。Yoghourdjian の目安 (200 ノード・密度 10%) の内側。複数の焦点 (開いているノートの集合) に自然に広げられる |
| **意味の地図** (埋め込みを UMAP で 2 次元に、領域 = 位置のクラスタ、ラベルつき) を一望に | 地図型の評価の裏付け (Saket 2014 / 2015)。辺がまだ無い・不確かなノード (メールの段落) にも位置が付く。辺を追加しても位置が動かない。WL 15.0.1 で `DimensionReduction[..., Method -> "UMAP"]` が使え、返る関数で新しいノードを後から同じ地図に置ける (手元で確認) |
| **出どころの地図** (2.5 次元のタイル: デッキ・スレッド群・トピック群を 1 区画に) を第 2 の一望に | 添付の例の位置づけ。CodeCity の裏付けは「安定した場所 + 高さ・色に量を割り当てる」ことに対するもの。決定的に並ぶので作り直しても位置が変わらない |
| **段階の切り替えは semantic zoom + ミニマップ** (同じ座標・本物の代表ノードを保つ) | Cockburn のレビュー、ZMLT の性質。meta-node だけの段を作らない |
| **超辺は 2 部グラフ (extra-node) を内部表現にし、表示は 4 通りに描き分ける** | Fischer のサーベイで規模に最も強い。超辺そのものにタグ・要約・権限を付けられる。保管 (イベントログ) の形とも合う |
| **一覧を主、図を従にした補助 View** | LinkQ の所見、JITIR、Smart Connections の定着した型 |
| **カーネルで作る密度ラスタ + ベクタの重ね描き + Nearest の当たり判定** | FE の負荷を点の数から切り離せる。新しい依存が無い |

### 3.2 採らないもの (または後回し)

| 採らない方式 | 理由 |
|---|---|
| 全ノードの力学配置の図をノートブックに描く (Obsidian の global graph 型) | hairball。1,000 ノード超で読み取れるのは overview だけ。FE が重い。利用者の評価も低い |
| fisheye・歪みレンズ | 目標の捕捉と空間の把握を損なう (Cockburn 2008) |
| 自由に回せる 3 次元の力学グラフ (3d-force-graph 型) を主画面に | 利点は立体視 + 運動があるときのもの。平面のモニタでは遮蔽とナビゲーションの手間が勝つ。評価は課題によって割れる |
| 全体図での Euler / Bubble Sets による超辺の囲み | 10 個未満しか読めない。数百の集合には使えない |
| 全体図での edge bundling | 個々の辺が追えず、読みやすさの裏付けが弱い。領域の間の辺は「本数を太さにした 1 本」に集約する方が単純 |
| meta-node (集約ノード) だけで構成した中間の段 | 一般の読み手には読みにくいという報告。代表の実ノードを併記する |
| クラウドの地図サービス (Nomic Atlas など) | 権限の高いデータを外に出せない |
| WebGL の別窓を最初から必須にする | まず動くものを確かめる方針。ノード単位の全体図が要ると分かってから足す (第 2 段) |

### 3.3 位置を何で決めるか (2 案の比較)

| | 意味の地図 (埋め込み → UMAP) | 構造の地図 (融合グラフの配置) |
|---|---|---|
| 辺の無いノード | 置ける | 孤立して外周に散る |
| 辺を足したとき | 動かない | 動く (mental map が壊れる) |
| 追加のノード | 保存した縮約の関数に通すだけ | 再配置が要る |
| 領域の連続性 | クラスタは連続 | コミュニティは連続。集合 (デッキ) は飛び地になりうる |
| 弱点 | 遠い領域どうしの距離に意味は無い | 辺の質に引きずられる |

結論: **位置は埋め込み、領域は位置のクラスタ、辺と集合 (超辺) は重ね描き** にする。デッキやスレッドを「国」にすると飛び地が出る (GMap の既知の弱点) ので、出どころは別の図 (出どころの地図) で見せる。

---

## 4. 設計への具体的な提案

### 4.1 一望の図は何を 1 つの点・領域にするか

| 段 | 名前 | 1 つの印が表すもの | 同時に出す数 | 描き方 |
|---|---|---|---|---|
| L0 | 全体 | 領域 (意味のクラスタを 20〜60 個にまとめたもの)。点は描かず密度の濃淡 | 領域 ≤ 60、ラベル ≤ 60 | 密度ラスタ + 領域の境界 (ポリゴン) + ラベル + 領域間の太い辺 上位 20 本 |
| L1 | 領域 | 小領域 (200〜600 個のうち、その領域に属する 5〜20 個) と代表ノード | 代表ノード ≤ 150 | 密度ラスタ (拡大) + 代表ノードの点 + 小領域のラベル |
| L2 | 近傍 | 実ノードと超辺 (DOI の部分グラフ) | ノード ≤ 40、超辺の囲み ≤ 3 | ノード-リンク図。補助 View の中 |
| L3 | 詳細 | 元のセル・メールのスレッド・トピック | 1 | 既存の View / ノートブックを別窓で開く |

- 代表ノードは「a-priori の関心度 (4.3 節の API) の上位」で選び、上の段に出たノードは下の段にも必ず出す (ZMLT の性質)。
- 出どころの地図 (第 2 の一望): 種類 (スライドの KG / メール / ML のトピック / ノート) → まとまり (デッキ、スレッド群、年) の 2 階層のタイル。1 タイル = 1 つの集合。高さ = 直近 30 日の参照の回数、色 = 種類、縁の色 = 権限の段。クリックで詳細の窓。関係は描かない。

地図の作り方 (別プロセスかサブカーネルで実行、結果は WXF の索引):

```
emb      = 各ノードの bge-m3 のベクトル (ローカルで計算)
reducer  = DimensionReduction[標本(emb, ≤ 20000), 2, Method -> "UMAP"]   (* 関数を保存する *)
xy       = reducer[emb]                         (* 追加のノードも reducer[...] で置く *)
小領域    = FindClusters[xy, 約 300]             (* 位置のクラスタ。連続になる *)
領域      = 小領域の重心を凝集型クラスタリングで 20〜60 個に
density[t]= GaussianFilter[BinCounts[xy のうち PL ≤ t のもの, 512×512], 3]   (* 段 t ごと *)
label[t,r]= 領域 r の PL ≤ t のノードから c-TF-IDF の上位語 → 短い題 (t に応じてローカル / クラウドの LLM)
bridge   = 領域の対ごとに、またぐ辺と共有する超辺の数
```

- メールの段落は数で他を圧倒するので、L0 の密度は種類ごとに正規化するか、既定ではスレッド単位に畳む。種類の切り替え (チップ) を付ける。
- 作り直しは稀にする (例: ノードが 20% 増えたとき)。作り直したら旧配置に Procrustes で合わせ、`layoutVersion` を上げる。位置が変わると、地図型の利点である空間の記憶が失われる。

### 4.2 段階の切り替え

- 操作: L0 で領域をクリック → L1。L1 で代表ノードをクリック → 補助 View の L2 に焦点が移る。L2 の行・ノードから「開く」→ L3。
- どの段にも **パンくず** (全体 › 領域名 › 小領域名 › ノード名) と **戻る / 進む** を置く。履歴はイベントとして残す (そのまま作業セッションの超辺の材料になる)。
- L1 以下には **ミニマップ** (L0 の縮小図に、見ている範囲の枠と現在地の印) を右下に置く。
- 切り替えのあと、出発点の領域の輪郭を 1 秒ほど強調して位置を見失わせない。座標系は全段で共通にし、歪めない。
- 検索との連動: 検索の結果は L0 では「領域ごとの件数のバッジ」、L1 では「光る点」として出す。結果の行をクリックすると、その行のノードを焦点にした L2 が開く (search-first)。

### 4.3 補助 View の構成

構成 (1 枚の窓、上から):

1. **見出しの行**: 追従しているノートブックの名前 (複数なら数)、追従の入 / 切 (切ると表示が固定される)、**現在地** のボタン、権限の段のバッジ (いま表示に含めている上限)、パンくず。
2. **検索欄**: Enter で確定する (打鍵ごとに再計算しない)。種類のチップ (スライド・KG / メール / トピック / ノート / 集合)。検索語が空のときは、焦点から自動で作った問い合わせ (フォーカスしているセルの前後の文) を使う。
3. **関連の一覧** (主表示): 種類ごとに上位 5〜7 件、折りたたみ。1 行に、題、1 行の根拠 (「辺 Supports を 2 つたどる」「共有する語: …」「同じ作業セッション 12-20」)、点数の棒、ボタン [開く] [リンクを足す] [ピン] [隠す]。**確定している辺によるもの** と **類似による候補** は段を分けて出し、候補には印を付ける。
4. **近傍の図** (従): DOI の部分グラフ、40 ノード以下。確定の辺は実線、推定の辺は破線で確度を添える。隠れた近傍があるノードには「+k」の印を付け、関心度の高い方向を 4 つまで強調する。クリックで焦点を移す。
5. **集合の一覧**: 焦点のノードを含む超辺。タグ、要約、大きさ、権限の段。行を選ぶと近傍の図に囲みを出す (同時に 3 つまで)。
6. **チャット欄**: 文脈 = いまの DOI の部分グラフ + 選んだ行。答えには出典を sv:// のリンクで付ける。文脈に含まれるノードの権限の最大値でモデルを決め (クラウドに出せるのは全てが閾値以下のときだけ)、「ローカル / クラウド」を表示する。答えの中の「関連がある」という主張は、既存の辺に基づくものと LLM の推測を分けて示す。

関心度の式 (van Ham & Perer を複数の焦点と超辺に広げたもの):

```
DOI(x | F, q) = α·API_diff(x) + β·UI_diff(x, q) + γ·Prox(x, F)

API(x)   = 種類の重み + log(1 + 次数) + 最近さ + ピン留め            (焦点に依らない)
UI(x, q) = BM25 と埋め込みの類似を合わせた点数                       (検索語 q)
Prox(x,F)= max_{y∈F} w_y · exp(−d(x, y)/λ)   または F からの personalized PageRank
           w_y = 手前の窓か (1.0 / 0.5) × 最後に触ってからの減衰
拡散:     f_diff(x) = max( f(x), δ · max_{n∈N(x)} f_diff(n) )         (孤立した山を作らない)
超辺:     2 部グラフで 1 ノードとして扱い、通るときの重みを 1/log(1 + 大きさ) にする
```

部分グラフの取り出し (貪欲法):

```
S ← F (焦点のノード);  frontier ← N(F) \ S   (DOI の大きい順の待ち行列)
while |S| < 予算 (40) かつ frontier が空でない:
    x ← frontier から DOI が最大のもの
    if 種類ごとの枠 (例: メールの段落は 30% まで) を超えない:  S ← S ∪ {x};  frontier ← frontier ∪ N(x) \ S
return S の誘導部分グラフ + メンバーが 2 つ以上 S に入る超辺
```

実装上の決まり:

- 一覧と図は **Dynamic の外** で作り、Dynamic は出来上がった式を表示するだけにする。焦点の変化は 1.5 秒ほど待ってからまとめて処理する。重い部分 (PageRank、埋め込みの検索) はサブカーネルに出し、先に BM25 だけの速い結果を出してから差し替える。
- 追従は「手前のノートブック」だけでなく「開いているノートブックの集合」を焦点 F にする。論文を開いていれば関連するスライド、メールを開いていれば関連するトピックとスライド、という出し分けは、種類ごとの枠と種類の重みで決まる。
- View は 1 枚を基本にし、種類を固定した「レンズ」(メールだけ、トピックだけ) を別窓に複製できるようにする。

### 4.4 現在地の見せ方

- 推定の結果は 1 点でなく **分布** (領域・集合・ノードの上位 k 個と確度) で受け取る。
- 地図の上: 最も確からしい位置に青い点。そのまわりに **確度の円** (分布のエントロピーが大きいほど半径が大きい)。上位 3 領域を確度に応じた濃さで薄く塗る。直近の現在地を結ぶ **軌跡** (古いほど薄い折れ線)。
- 補助 View の上: 「現在地: 領域 A › 集合 B › ノード c (確度 0.62)」と次点 2 つ。「ここではない」ボタンで所有者が選び直せる。選び直しは推定の重みの学習と評価 (4.7 節) に使う。
- **現在地のボタン**: 押すと地図を現在地に寄せて L1 にし、補助 View の焦点を現在地の上位ノードに合わせる。確度が低いとき (上位 2 つの差が小さいとき) は L0 のまま候補を複数示し、精度があるように見せない。
- 超辺としての現在地: 「いま開いているノートブックの集合 + 時刻」をそのまま 1 つの超辺として記録し、現在地はその超辺のメンバーから計算する。こうすると軌跡は超辺の列になる。
- 地図の向きと目印 (領域のラベル) を変えないこと。you-are-here の表示は、地図と実際の対応が取れる目印が安定していて初めて役に立つ。

### 4.5 超辺の見せ方

| 場面 | 見せ方 | 上限 |
|---|---|---|
| 集合が数百ある (全体) | **集合の一覧 (表)**: 名前、タグ、要約、大きさ、種類、最終更新、権限の段。並べ替えと絞り込み。これが主表示 | 制限なし |
| 全体図・領域図の上 | 選んだ 1 つの集合のメンバーを「光る点」で示し、領域ごとの所属数をバッジで出す。まとまりの良い集合 (メンバーの 7 割以上が 1 領域) だけ輪郭を描く | 同時に 1〜3 |
| 近傍の図 | 既定は extra-node (小さい四角 + 細い線)。選んだものだけ囲み線 (凸包を丸めたもの) にする | 四角 ≤ 10、囲み ≤ 3 |
| 作業セッションの超辺 (開いていたノートブックの集合 + 時刻) | **PAOHVis 型の時系列**: 行 = ノートブック / ノード、列 = セッション (時刻順)、所属を点、点を縦線で結ぶ。所属が同じ行は畳む | 列 ≤ 100〜200 (それより古いものは週・月に束ねる) |
| 集合どうしの重なりを調べる | **UpSet 型**: 選んだ集合の交わりを行にして大きさを棒で出す (例: どのデッキが同じ概念を使っているか) | 集合 ≤ 30 |

- 内部の表現は 2 部グラフ (ノード – 超辺) に統一する。DOI の計算、探索、権限の判定を 1 種類のグラフで書ける。
- 所属が同じノードを 1 つに畳む (HyperNetX の collapse) と、近傍の図がかなり軽くなる。
- WL での描画は自前で行う (`Graph` の 2 部グラフ + `ConvexHullMesh` などによる囲み)。パクレット WolframInstitute/Hypergraph は、小さい超グラフの表示の候補として、入れるかどうかを所有者が決めてから試す。

### 4.6 表示の負荷への対処

手元の計時 (WL 15.0.1、乱数のグラフ・点、カーネルだけ。FE の描画時間は含まない):

| 処理 | 規模 | 時間 |
|---|---|---|
| `GraphEmbedding` (SpringElectricalEmbedding) | 1,000 / 3,000 / 10,000 ノード (辺は 3 倍) | 0.19 / 0.57 / 2.3 秒 |
| `FindGraphCommunities` | 同上 | 0.01 / 0.03 / 0.2 秒 |
| `Nearest` (索引の作成 + 1 回の問い合わせ) | 100,000 点 | 0.016 秒 |
| `BinCounts` 512×512 + `GaussianFilter` | 200,000 点 | 0.12 秒 |

選択肢と段取り:

- **第 1 段 (ノートブックの中だけ)**:
  - L0 / L1 の点の層は、カーネルで作る密度のラスタ (`Image`)。FE を使わずに作れるので、別プロセスでも隠れた FE が要らない。
  - 領域の境界・ラベル・橋の辺は数百個のベクタの図形。
  - クリックは `EventHandler` で `MousePosition["Graphics"]` を取り、`Nearest[xy -> "Index"]` で最寄りの領域 / 代表ノードを引く。
  - Dynamic で動かすのは重ね描き (現在地の印、選択の輪、ホバーのラベル) だけ。
  - ラスタは {権限の段, 領域, layoutVersion} を鍵にして WXF にキャッシュする。段の高いキャッシュは保存時の暗号化の対象にする。
- **第 2 段 (必要が確かめられたら)**: ノード単位の全体図を WebGL (Sigma.js、cosmos.gl、Embedding Atlas のいずれか) で別窓に出す。127.0.0.1 だけで配信し、スクリプトは同梱して CDN から読まない。段ごとにデータを分ける。クリックをノートブックに返す経路 (ローカルの HTTP) が要る。
- 第 1 段で足りるかの判断の基準: 「領域から先はどうせ L2 の 40 ノードで読む」ので、ノード単位の全体図が要るのは、点の分布そのものを眺めたいときだけである。

### 4.7 評価の方法

利用者が 1 人なので統計的な比較はできない。操作のログと、所有者の訂正を指標にする。

| 指標 | 測り方 | 目安 |
|---|---|---|
| 補助 View の適合率 | 一覧の行に対する [開く] [リンクを足す] [ピン] を正、[隠す] を負として precision@5 を週ごとに | 上がり続けること |
| 候補の辺の採択率 | 類似による候補のうち、所有者が確定の辺にした割合 | 低すぎれば候補の出し方を絞る |
| 現在地の当たり | 「ここではない」の訂正から top-1 / top-3 の的中率 | top-3 で 8 割 |
| 既知の項目に着くまでの時間・操作数 | 「あのスライド」「あのメール」を探す課題を月に数回、自分で計る | 検索だけの場合と比べる |
| 段ごとの利用の頻度 | L0 / L1 / L2 / 一覧 / チャットの開いた回数と滞在 | L0 がほとんど使われないなら簡素にする |
| 応答の時間 | 焦点が変わってから一覧が出るまで、図が出るまで | 一覧 1 秒、図 3 秒、どれも 6 秒を超えない |
| 信頼の過剰 | チャットの答えのうち、出典のリンクを所有者が開いた割合。推定の辺を根拠にした答えの数 | 開かれないなら根拠の見せ方を変える |

### 4.8 裏付けのあるものと無いもの

| 設計の判断 | 裏付け |
|---|---|
| 細かく読む図は 100〜200 ノード以下に抑える | あり (ただし上限そのものは経験則。Yoghourdjian 2018) |
| 領域を塗った地図は集合の課題と記憶に強い | あり (Saket 2014、2015。小〜中規模での実験) |
| 歪める表示を避け、overview+detail を使う | あり (Cockburn 2008、Hornbæk & Frøkjær 2001) |
| 検索から始めて文脈を広げる (DOI) | 手法の実演と利用者の反応はあり。統制された比較は未確認 |
| 図より表・一覧を主にする | 定性の調査が 1 件 (LinkQ 2025) |
| 図は LLM の答えへの信頼を上げすぎる | 定性の調査が 1 件 (LinkQ 2025) |
| 囲み線の超辺は少数だけ、数百は表・行列・時系列 | サーベイの格付け (Fischer 2021)。統一された比較実験は無い |
| 街の比喩 (安定した区画 + 高さ・色) | あり (CodeCity、ソフトウェアの理解の課題)。知識グラフでは未確認 |
| 3 次元は立体視 + 運動があれば効く | あり (Ware & Mitchell 2005)。平面のモニタでは裏付けなし |
| 全体のグラフより local graph と backlinks | 逸話だけ (フォーラム、ブログ) |
| 現在地の「確度の円」と軌跡 | 裏付けなし (地図アプリからの類推。この提案) |
| 意味の地図 + 出どころの地図の 2 枚構成 | 裏付けなし (この提案) |
| meta-node だけの段を作らず、代表の実ノードを併記する | 弱い (一般の人を対象にした報告を、ZMLT 論文が引用) |

---

## 5. 落とし穴と未解決の問題

1. **図が信頼を作りすぎる。** 推定で付けたグラフ間の辺を、確定の辺と同じ見た目で描くと、誤った関連が事実に見える。破線・確度・根拠の 3 つを必ず付け、所有者が受け入れるまで「候補」のままにする。
2. **地図の距離の読みすぎ。** UMAP の配置では、離れた領域どうしの距離や隣り合いに意味が無い。Open Knowledge Maps も位置は「目安」と明記している。領域の間の関係は、位置でなく橋の辺の本数で示す。
3. **作り直しで地図が動く。** 位置が変わると空間の記憶が失われ、現在地の表示の意味も薄れる。追加は保存した縮約の関数で行い、作り直しは稀に、旧配置に合わせて行う。追加を続けたときにどこまで歪みが溜まるかは未確認で、実データで測る必要がある。
4. **権限の段と一望の図。** 領域のラベル・要約・密度そのものが、段の高い内容 (メール) を漏らす。段ごとにラベルとラスタを分ける。講義や画面共有のときに段の上限を下げる「共有モード」が要る。ラスタのキャッシュも保存時の暗号化の対象になる。
5. **メールの段落が全体を埋める。** 件数の差が 2 桁あるので、正規化か、スレッド単位への畳み込みをしないと、スライドの KG が地図の上で見えなくなる。
6. **セッションの超辺が増え続ける。** 毎日数個ずつ増えると 1 年で千を超え、どの描き方の上限も超える。古いものを週・月に束ねる規則と、束ねた超辺の要約の作り方が未解決である。
7. **FE の実際の上限は未計測。** 「Graphics の図形が何個までなら Dynamic の重ね描きが軽いか」は、手元では測っていない (隠れた FE での計時が要る)。
8. **meta-node の読みにくさの報告は一般の人が対象。** 専門の利用者 1 人には当てはまらないかもしれないが、代表の実ノードを併記する方が安全である。
9. **3 次元の画面の魅力と実用の差。** 見た目の満足は高いが (VR の研究でも好まれる)、関係の読み取りの裏付けは立体視が前提である。採るなら「出どころと活動の一望」に用途を限る。
10. **1 人での評価。** 訂正とログに頼るので、慣れの効果と道具の効果を分けられない。週ごとに表示を切り替えて比べるなどの工夫が要る。
11. **local graph の優位は逸話。** 統制された研究は見つからなかった。この設計は、それを「DOI の評価」と「Yoghourdjian の規模の目安」で補っている。
12. **外部の描画ライブラリの条件。** cosmos.gl は版によって非商用の条件が付いていた記載がある。Embedding Atlas が完全にオフラインで動くかも未確認である。採る前に確かめる。

---

## 6. 参考文献

### 6.1 確かめたもの (検索の結果または取得したページで内容を確認)

- van Ham, Perer. "Search, Show Context, Expand on Demand: Supporting Large Graph Exploration with Degree-of-Interest." IEEE TVCG 15(6), 2009. https://dig.cmu.edu/publications/2009-doigraphs.html (要旨) / 解説スライド (式と貪欲法) https://teaching.vda.univie.ac.at/vis/14s/Presentations/140520_Markovic.pdf
- Yoghourdjian, Archambault, Diehl, Dwyer, Klein, Purchase, Wu. "Exploring the Limits of Complexity: A Survey of Empirical Studies on Graph Visualisation." Visual Informatics 2(4), 2018. https://arxiv.org/abs/1809.00270 (本文は https://ar5iv.labs.arxiv.org/html/1809.00270 の前半 10 万字を確認)
- Saket, Simonetto, Kobourov, Börner. "Node, Node-Link, and Node-Link-Group Diagrams: An Evaluation." 2014. https://ar5iv.labs.arxiv.org/html/1404.1911
- Saket, Scheidegger, Kobourov, Börner. "Map-based Visualizations Increase Recall Accuracy of Data." CGF 34(3), 2015. https://diglib.eg.org/handle/10.1111/cgf12656 (検索の要約で確認)
- Gansner, Hu, Kobourov. "GMap: Visualizing Graphs and Clusters as Maps." PacificVis 2010. https://experts.arizona.edu/en/publications/gmap-visualizing-graphs-and-clusters-as-maps/ (検索の要約で確認)
- De Luca, Hossain, Gray, Kobourov, Börner. "Multi-level tree based approach for interactive graph visualization with semantic zoom." 2019. https://arxiv.org/abs/1906.05996 (Wojton et al. 2014 の引用は https://ar5iv.labs.arxiv.org/html/1906.05996 で確認)
- Cockburn, Karlson, Bederson. "A Review of Overview+Detail, Zooming, and Focus+Context Interfaces." ACM Computing Surveys 41, 2008. https://www.microsoft.com/en-us/research/wp-content/uploads/2008/01/cockburn-ComputingSurveys09.pdf (8 節 Summary を本文で確認)
- Hornbæk, Frøkjær. CHI 2001 (文書の fisheye と overview+detail の比較). https://khoury.northeastern.edu/home/futrelle/teaching/isu535sp2004/finalpapers/p293-hornbak.pdf (検索の要約で確認)
- Fischer, Frings, Keim, Seebacher. "Towards a Survey on Static and Dynamic Hypergraph Visualizations." IEEE VIS 2021. https://arxiv.org/abs/2107.13936 (本文は https://ar5iv.labs.arxiv.org/html/2107.13936。規模の格付けの表は抽出が一部乱れていた)
- Ouvrard, Le Goff, Marchand-Maillet. "Networks of Collaborations: Hypergraph Modeling and Visualisation." 2017 (extra-node 表現). https://arxiv.org/pdf/1707.00115 (検索の要約で確認)
- Lex, Gehlenborg, Strobelt, Vuillemot, Pfister. "UpSet: Visualization of Intersecting Sets." IEEE TVCG 20(12), 2014. https://upset.app/
- HyperNetX (PNNL). https://github.com/pnnl/HyperNetX / widget の説明 https://hypernetx.readthedocs.io/en/latest/widget.html
- WolframInstitute/Hypergraph パクレット (v1.3.0、2026-11-12、MIT). https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/ / 関数の一覧 https://resources.wolframcloud.com/PacletRepository/resources/WolframInstitute/Hypergraph/guide/HypergraphFunctionality.html
- Alsallakh et al. "Visualizing Sets and Set-typed Data: State-of-the-Art and Future Challenges." EuroVis STAR 2014. https://diglib.eg.org/items/610b82d5-a94c-45b7-8d53-10ec30b9beb7 / 雑誌版 (2016) https://diglib.eg.org/handle/10.1111/cgf12722 (存在と分類の数だけ確認。技法ごとの上限は未確認)
- Ren, Hohman, Lin, Moritz. "Embedding Atlas: Low-Friction, Interactive Embedding Visualization." 2025. https://arxiv.org/abs/2505.06386 / https://apple.github.io/embedding-atlas/overview.html
- DataMapPlot の文書. https://datamapplot.readthedocs.io/en/latest/
- BERTopic の可視化の文書. https://maartengr.github.io/BERTopic/getting_started/visualization/visualization.html
- Open Knowledge Maps FAQ. https://openknowledgemaps.org/faq
- 文献の地図のツールの比較 (HKUST の図書館の案内). https://libguides.hkust.edu.hk/citation-chaining/citation-mapping-tools-comparison / https://aarontay.substack.com/p/citation-based-literature-mapping-tools
- cosmos.gl. https://openjsf.org/blog/introducing-cosmos-gl / https://github.com/cosmosgl/graph / 解説記事 https://nightingaledvs.com/how-to-visualize-a-graph-with-a-million-nodes/
- Sigma.js. https://www.sigmajs.org/
- Ware, Mitchell. "Reevaluating Stereo and Motion Cues for Visualizing Graphs in Three Dimensions." APGV 2005. https://scholars.unh.edu/ccom/355
- Ware, Franck. "Evaluating Stereo and Motion Cues for Visualizing Information Nets in Three Dimensions." 1996. https://cs.brown.edu/courses/cs237/2000/1999/ware.pdf (検索の要約で確認)
- Huang, Pfister, Yang. "Is Embodied Interaction Beneficial? A Study on Navigating Network Visualizations." 2023. https://arxiv.org/abs/2301.11516
- Zhang, Wang, Zhang, Kerle-Malcharek, Klein, Schreiber, Bulling. "Towards a Better Understanding of Graph Perception in Immersive Environments." GD 2025. https://drops.dagstuhl.de/storage/00lipics/lipics-vol357-gd2025/LIPIcs.GD.2025.11/LIPIcs.GD.2025.11.pdf (表紙と結論を確認)
- "2D, 2.5D, or 3D? An Exploratory Study on Multilayer Network Visualisations in Virtual Reality." 2023. https://arxiv.org/pdf/2307.10674 (検索の要約で確認)
- Wettel, Lanza, Robbes. "Software Systems as Cities: A Controlled Experiment." ICSE 2011. https://2011.icse-conferences.org/content/software-systems-cities-controlled-experiment.html
- Obsidian の Graph view の説明. https://obsidian.md/help/plugins/graph / フォーラムの議論 https://forum.obsidian.md/t/whats-the-point-of-the-graph-view-how-are-you-using-it/71316 / 擁護の記事 https://www.eleanorkonik.com/its-not-just-a-pretty-gimmick-in-defense-of-obsidians-graph-view / local graph の記事 https://pjordan.substack.com/p/a-pkm-revelation-obsidian-local-graphs
- Ferreira, Segura, Souza, Brasil. "How People Manage Knowledge in their 'Second Brains': A Case Study with Industry Researchers Using Obsidian." 2025. https://arxiv.org/abs/2509.20187 (要旨を確認)
- Smart Connections (Obsidian のプラグイン). https://www.github.com/brianpetro/obsidian-smart-connections / README https://cdn.jsdelivr.net/gh/brianpetro/obsidian-smart-connections@main/README.md
- Rhodes. "Just-in-time information retrieval." MIT の博士論文、2000. https://dspace.mit.edu/handle/1721.1/9022 / Remembrance Agent https://sites.cc.gatech.edu/fac/Thad.Starner/p/032_40_agents&ubicomp/remembrance-agent.html (検索の要約で確認)
- Jiang et al. "Graphologue: Exploring Large Language Model Responses with Interactive Diagrams." UIST 2023. https://arxiv.org/abs/2305.11473v2 (検索の要約で確認)
- Suh et al. "Sensecape: Enabling Multilevel Exploration and Sensemaking with Large Language Models." UIST 2023. https://arxiv.org/pdf/2305.11483 (検索の要約で確認)
- Li, Appleby, Alperin, Gomez, Suh. "The Role of Visualization in LLM-Assisted Knowledge Graph Systems: Effects on User Trust, Exploration, and Workflows." 2025 (LinkQ). https://arxiv.org/html/2505.21512v1
- Elmqvist, Fekete. "Hierarchical Aggregation for Information Visualization." 2010. https://cs.au.dk/~elm/pdf/hieragg.pdf (検索の結果に出たことだけ確認)
- "Towards Faithful Graph Visualizations." https://arxiv.org/pdf/1701.00921 (検索の要約で確認。edge bundling の読みやすさの実験が少ないという記述)

### 6.2 記憶だけのもの (この調査では確かめていない。URL は書かない)

- Shneiderman. "The Eyes Have It" (1996) — overview first, zoom and filter, then details-on-demand。
- Furnas. "Generalized Fisheye Views" (CHI 1986) — DOI の出どころ。
- Collins, Penn, Carpendale. "Bubble Sets" (2009)、Meulemans et al. "KelpFusion" (2013)、Alper et al. "LineSets" (2011)。
- Valdivia, Buono, Plaisant, Dufournaud, Fekete. PAOHVis の原論文 (TVCG)。この調査では Fischer のサーベイ経由でだけ確認した。
- Jianu et al. (2014) "How to Display Group Information on Node-Link Diagrams" — 検索の要約で BubbleSets・Node-link・LineSets・GMap の 4 種を 10 課題で比べたことだけ確認。結果の詳細は未確認。
- Holten. "Hierarchical Edge Bundles" (2006)、Rodrigues et al. "Group-in-a-Box" (2011)。
- van Eck & Waltman の VOSviewer (距離に基づく地図と密度の表示)、Chen の CiteSpace (時間で区切った共引用のクラスタ)。
- Sen et al. "Cartograph" (2017)。
- Levine (1982) の you-are-here の地図の研究 (向きを合わせること、対応する目印が 2 つ以上要ること)。
- CodeCity の効果量 (正答 +24%、時間 −12% と記憶しているが未確認)。
- Zykov 表現 (超辺を面として描く)。
- Nomic Atlas、Graphistry、3d-force-graph、NotebookLM の Mind Map、Roam のサイドバー、Heptabase、Tana、Mem、Notion AI、Zotero、Readwise、Elicit、Cursor / Copilot の文脈パネル — 製品の画面の構成は記憶に基づく。この調査では個別に確かめていない。

### 6.3 取得できなかったもの

- van Ham & Perer の原論文の PDF (aviz.fr。証明書の期限切れで取得できず)。式は解説スライドで確認した。
- PAOHVis の原論文のページ (HAL。自動のアクセスを拒否された)。
- Connected Papers の説明のページ (本文が取れなかった)。
- 添付のスクリーンショットと、動画 https://www.youtube.com/watch?v=38bCi4hhnnI の中身 (題名「技研魂 最近の作業環境」だけ取得)。
