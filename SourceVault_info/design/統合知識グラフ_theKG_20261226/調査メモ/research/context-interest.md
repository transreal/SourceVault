# 調査メモ: 作業の文脈に合わせた検索と、利用者の関心の推定 (just-in-time 検索・現在地の推定)

- 調査日: 2026-12-26。WebSearch 18 回 (上限いっぱい)。一次情報は WebFetch で確かめた。
- 「確認」= 検索結果か取得したページで確かめた。「記憶」= 今回は確かめていない (本文中にもそのつど書く)。
- 本文まで読んだもの: Rhodes & Maes 2000 (PDF をテキストにして読んだ)、Kersten & Murphy 2006 (同)、HippoRAG (arXiv の HTML)、Takai ほか 2020 (ar5iv)、GraphRAG の local search の文書、Recall の設計の記事、GitHub の Copilot の記事。ほかは abstract か検索結果の要約まで。

---

## 1. 要点

1. **出し方が成否を決める**。just-in-time 検索 (JITIR) の 25 年分の知見は「関連がある ≠ 役に立つ」「誤りは必ず出るので、無視できる表示にする」「再現率より適合率」「作業している場所の横に出す」の 4 つに集まる。Rhodes の実験では、関連は高いのに役に立たなかった提示の 100% が「もう知っている」ものだった。**既にリンクしてあるもの・自分で書いたものを落とす**のが最も安い改善である。
2. **種の重みは Mylyn の degree-of-interest (DOI) 型でよい**。操作の種類ごとの定数 (選択 1、編集 2 など) を足し、減衰を引く。ただし減衰は時計の時間でなく**操作した時間 (イベント数)** で測る (Mylyn もそうしている)。休暇のあとで文脈が消えないようにするためである。
3. **伝播は「ノードと超辺の 2 部グラフの上の Personalized PageRank (PPR)」を採る**。HippoRAG (NeurIPS 2024) が同じ形 (種 = 問い合わせの概念、種の重みに特異度 1/|出現パッセージ| を掛ける、再出発の確率 0.5) で多段の検索を 1 回の計算に置き換えている。実験の規模はノード 4〜9 万、トリプルと同義の辺を合わせて 13〜30 万で、今回の見込みの 1 桁下である。PPR の 1 回の反復の途中に**超辺の側のスコアがただで出る**ので、「現在地を集合として出す」ことと相性がよい。
4. **PPR は種について線形**なので、文書 (ノートブック・デッキ・論文・スレッド) ごとの PPR ベクトルを作り置きし、フォーカスの切り替えでは重みを掛けて足すだけにできる (数 ms)。重い計算は保存のときと明示のボタンのときだけ、サブカーネルで行う。
5. **複数のノートを開いているときは 2 種類の答えを出す**。和 (OR) =「いまの付近」と、積 (AND、center-piece subgraph の softAND) =「開いているものをつなぐもの」。後者はグラフをまたぐ辺の候補そのものである。
6. **現在地は 1 点でなく領域で出す**。(a) 既にある集合 (デッキ・節・スレッド・トピック・過去の作業セッション) への質量の集計、(b) 階層を「子が親の質量の 6 割以上を持つ間だけ降りる」規則、(c) PPR の sweep cut による自由な形の領域、の 3 つを重ねる。確からしさは集中度・1 位と 2 位の差・種を 1 つ抜いたときの安定性で出し、地図アプリの精度の円と「古い位置は灰色」に当てる。
7. **ハブの補正が要る**。素の PPR は次数の大きいノード (大きなスレッド、一般的な概念) を必ず上位に出す。全体の PageRank との比 (lift) と、種の側の特異度の重みで補正する。
8. **記録は ID と種類と時刻だけ**を手元に置き、90 日で集計値 (ノードごとのカウンタ) と作業セッションの超辺にたたむ。操作の記録は最も機密の高いデータとして扱う。画面の録画と OCR (Recall / Screenpipe) は採らない (ノートブックの状態は構造のまま読めるので不要)。
9. **LLM に渡す文脈と人に見せる提示は閾値を分ける**。Copilot は開いているタブからの一致を「ごく低い基準」で入れるのが最良だった (受け入れ率が相対 5% 増)。人に見せる側は逆に絞る。チャットの文脈は GraphRAG の local search の形 (入口のノード → 本文・集合の要約・関係を予算の割合で詰める) にし、**段 (プライバシーレベル) ごとに別のグラフ・索引・要約・会話履歴**から組む。
10. **評価はログの再生でできる**。時刻 t までの記録から現在地を出し、その後に開いた・採用した対象が上位 k 件にあったか (Hit@k、MRR) を、MRU・BM25・埋め込みの重心と比べる。利用者が 1 人なので、オンラインの比較は interleaving で行う。

---

## 2. 主な方式・システム・論文の一覧

### 2.1 作業中の文脈から自動で関連を出す系譜

| 名前 | 年 | 出典 | 何をするか | 長所 / 短所・知見 | 確認 |
|---|---|---|---|---|---|
| Remembrance Agent、Margin Notes、Jimminy (Rhodes & Maes "Just-in-time information retrieval agents") | 1996〜2000 | https://www.bradleyrhodes.com/Papers/rhodes-jitir-agents-ibmsj-2000.pdf (DOI 10.1147/sj.393.0685)、博士論文 https://dspace.mit.edu/handle/1721.1/9022 | Emacs の下の数行に、いま書いている文に近いメール・メモ・論文を出し続ける。打鍵中は数秒ごとに更新。「直近 20 語」と「直近 500 語」など範囲の違う問い合わせを行ごとに割り当てられる。共通の検索エンジン Savant は差出人・件名・日付・本文を別の欄として扱う | 被験者の 78.5% が RA を 1 位に選んだ。Margin Notes は主作業の最中に出ないので不評。別の実験 (論文への注釈) では有用度の平均が 2.7 (5 段階)、4 か 5 は 35%。関連が高く有用が低いものは 100% 既知 (68% は自著)。検索のスコアと人の関連の判定の相関は r = 0.36 と低い。設計の原則 = 二次的な作業として読める・無視できる・段階的に詳しくなる ramping interface・適合率を優先 | 確認 (本文) |
| Watson (Budzik & Hammond) | 2000 | https://web.media.mit.edu/~lieber/IUI/Budzik/Budzik.pdf 、https://cdn.aaai.org/Workshops/2000/WS-00-01/WS00-01-002.pdf | Word やブラウザの文書から問い合わせを作り、Web 検索の結果を横に出す | 「似た文書」でなく「その作業に役立つ文書」を目標にせよという主張。実験の詳細は今回読めていない | 確認 (書誌と abstract) |
| Stuff I've Seen (Dumais ほか) | 2003 | https://www.cs.odu.edu/~sampath/courses/w17/cs599/papers/SISCore-SIGIR2003-Final.pdf | メール・Web・文書・予定を、種類を問わず 1 つの索引にする | 「見たことのあるもの」の統一索引という考えの出どころ。利用の調査で日付順と人名の手がかりが多用された (この点は記憶) | 確認 (書誌)、知見は記憶 |
| Implicit Query (IQ) (Dumais, Cutrell, Sarin, Horvitz) | 2004 | https://www.microsoft.com/en-us/research/wp-content/uploads/2016/02/SIGIR-SIS20IQ.pdf | 読んでいるメールから問い合わせを自動で作り、個人の内容 (SIS) に当てて、作業の文脈の中に結果を出す | 主作業を止めない。SIGIR 2004 の 1 ページの発表で、評価の詳細は無い | 確認 (書誌と abstract) |
| TaskTracer / TaskPredictor (Dragunov, Dietterich, Shen ほか) | 2005〜2009 | https://web.engr.oregonstate.edu/~tgd/publications/iui2005-tasktracer.pdf 、https://web.engr.oregonstate.edu/~tgd/publications/ijcai07-TaskSwitches.pdf | 利用者が宣言した「活動」に、その間に触ったファイル・メール・Web を結び付ける。TaskPredictor が宣言されなかった切り替えを分類器 (Naive Bayes で確信度、SVM で判定) で当てる | **利用者は活動の宣言を忘れる**。確信度の閾値 0.9 で正答 85% (検索結果の要約による)。教師データが要る | 確認 (検索結果の要約) |
| Mylar / Mylyn の task context と DOI モデル (Kersten & Murphy) | 2005〜2006 | https://www.st.cs.uni-saarland.de/edu/softmine2007/Papers/mylar.pdf (FSE 2006、DOI 10.1145/1181775.1181777)、回顧 https://ojs.aaai.org/index.php/aimagazine/article/view/2581 | 操作の列 (selection / edit / command / propagation / prediction) から要素ごとの関心の値を出し、IDE の表示を絞る・並べる。閾値 2 つ (interesting、landmark)。タスクを切り替えると文脈ごと入れ替わる | 関心 = Σ SCALING(種類) − 減衰、減衰 = 経過した**イベント数** × 0.1。例の定数は選択 1、コマンド 0、編集 2。負になった要素は文脈から落ちる。99 人中の基準を満たした 16 人で edit ratio (編集 / 選択) が有意に増えた (対数を取って対応のある t 検定、p = 0.003)。履歴は月 1 MB 程度 | 確認 (本文) |
| GitHub Copilot の neighboring tabs | 2023 | https://github.blog/ai-and-ml/github-copilot/how-github-copilot-is-getting-better-at-understanding-your-code/ | 開いている全ファイルからカーソルの周りに一致する断片を探してプロンプトに入れる | 一致を入れる基準を「ごく低く」したときが最良。受け入れ率が相対 5% 増 (Fill-in-the-Middle は 10% 増)。固定長の窓と Jaccard 類似という細部は非公式の解析 https://thakkarparth007.github.io/copilot-explorer/posts/copilot-internals による | 確認 (公式の記事)。Jaccard は非公式 |
| Aider の repo map | 2023〜 | https://aider.chat/docs/repomap.html 、https://deepwiki.com/Aider-AI/aider/4.1-repository-mapping | ファイルをノード、参照を辺にしたグラフを順位付けし、トークン予算 (既定 1k) に入る分だけ LLM に渡す | 公式の文書は「グラフの順位付け」とだけ書く。PageRank に、会話に入っているファイルの重み 100/ファイル数 の personalization を付けるという説明は DeepWiki (二次) による | 確認 (公式 + 二次) |
| Microsoft Recall | 2024〜2025 | https://blogs.windows.com/windowsexperience/2024/09/27/update-on-recall-security-and-privacy-architecture/ 、https://learn.microsoft.com/en-us/windows/ai/recall/ | 画面のスナップショットを手元に保存し、意味検索する | opt-in、スナップショットとベクトル DB は手元で常に暗号化、鍵は TPM と Windows Hello に結び付き VBS enclave の中だけで使う、機微な内容のフィルタは既定で有効、アプリ・サイトの除外、期間・アプリ単位の削除、保存期間の設定、一時停止 | 確認 |
| Screenpipe | 2024〜 | https://cdn.jsdelivr.net/gh/screenpipe/screenpipe@main/README.md 、https://github.com/louis030195/screen-pipe | 画面と音声を手元の SQLite に記録し、MCP サーバとして LLM から検索させる | 毎秒でなく**イベントのとき** (アプリの切り替え・クリック・入力の止まり・スクロール) だけ取る。ライセンスは MIT とする出典と商用ライセンスとする出典があり、確かめられなかった | 確認 (README の要約)。Rewind / Limitless の現状は未確認 |
| 能動的な LLM アシスタントの利用者研究 | 2025 | Chen ほか "Need Help? Designing Proactive AI Assistants for Programming" (CHI 2025) https://arxiv.org/abs/2410.04596 、Pu ほか "Assistance or Disruption?" (Codellaborator、N = 18) https://arxiv.org/abs/2502.18658 、ProMemAssist (UIST 2025、N = 12) https://arxiv.org/abs/2507.21378 | 頼まれる前に提案を出すアシスタントの設計の比較 | 効率は上がるが作業を乱す。提案の頻度を上げると好まれなくなる (検索結果の要約では好む割合が半減)。**動作中の表示 (presence) と文脈の表示が乱れを減らす**。割り込みの価値と費用を天秤にかけて「選んで出す」ほうが関与が高い | 確認 (abstract)。頻度の数値は要約まで |
| zero-query / proactive search の評価 | 2016〜2025 | ProCIS (Samarinas & Zamani、280 万件の会話、指標 npDCG) https://arxiv.org/abs/2405.06460 、Conv2Query (SIGIR 2025) https://arxiv.org/abs/2506.00983 | 明示の問い合わせなしに、いつ・何を出すかを評価する | 文脈は長く雑音が多いので、短い問い合わせで学習した検索器にそのまま入れると弱い。文脈から問い合わせへ変換する段を置く | 確認 (abstract) |
| 執筆中の citation 推薦 (local citation recommendation) | 2010〜2026 | 概説 https://link.springer.com/article/10.1007/s42979-026-04848-2 、CiteRAG https://arxiv.org/html/2601.14949 、https://aclanthology.org/2026.wasp-1.8.pdf | 書いている文 (citation context) から引用すべき文献を出す | グラフの信号なしでも、問い合わせの作り方を混ぜると dense 検索より Recall@25 が 8.0% 上がる (検索結果の要約による)。課題は疎なデータ・コールドスタート・領域をまたぐ汎化 | 確認 (検索結果の要約) |
| Haystack、UMEA、activity-based computing、MyLifeBits | 2003〜2006 | (今回は確かめていない) | 個人の情報を半構造のグラフで持つ / 操作の履歴からプロジェクトの文脈を自動で作る / 活動を単位に資源をまとめる / 生活の全記録 | 考えの出どころとして挙げるだけにする | 記憶 |

### 2.2 関心の推定のモデル

| 名前 | 年 | 出典 | 何をするか | 長所 / 短所 | 規模・計算量の目安 | 確認 |
|---|---|---|---|---|---|---|
| spreading activation (Collins & Loftus)、ACT-R の base-level activation | 1975〜 | 式の実装例 https://docs.rs/crate/pensyve-core/1.2.0/source/src/activation.rs | B_i = ln Σ_k (t − t_k)^(−d)、d ≈ 0.5。最近さと頻度を 1 つの値にする。連想の強さは fan (つながりの数) で薄まる | べき乗の減衰は短期と長期を 1 式で表す。全履歴を持つと重いので近似が要る | ノードごとに O(アクセス回数) | 式は確認。Collins & Loftus と fan の式は記憶 |
| IR への spreading activation (Crestani の概説)、KG-RAG への適用 | 1997、2025〜2026 | SA-RAG https://arxiv.org/abs/2512.15922 、KG-Infused RAG https://arxiv.org/pdf/2506.09542 、Query-Aware SA https://arxiv.org/abs/2606.30133 、Activation-Guided Graph Retrieval https://arxiv.org/abs/2611.13127 | 種から活性を辺に沿って流し、閾値・距離・fan で止める | 実装が軽く、理由 (経路) を出しやすい。止め方の定数が多く、収束の保証が無い。SA-RAG は、反復の検索と組み合わせたとき素の RAG より正答が最大 39 ポイント高いと報告。2611.13127 は設計の提案で測定値は無い | 触るのは種の近傍だけ | 2025 以降は確認 (abstract)。Crestani 1997 は記憶 |
| Personalized PageRank / random walk with restart | 2002〜 | HippoRAG https://arxiv.org/abs/2405.14831 、HippoRAG 2 https://arxiv.org/html/2502.14802 | π = α s + (1 − α) Pᵀ π。種 s に戻りながら歩く定常分布 | 収束が保証され、種について線形。ハブに寄るので補正が要る。HippoRAG: 種 = 問い合わせの概念に最も近い KG のノード、種の重みに特異度 1/(そのノードが出たパッセージ数) を掛ける、damping 0.5、同義の辺は埋め込みの cos > 0.8、ノードの確率に「ノード × パッセージ」の出現行列を掛けてパッセージの順位にする | HippoRAG の実験: ノード 4〜9 万、トリプル 5〜11 万、同義の辺 8〜19 万。1 回の反復は O(辺の数) | 確認 (本文) |
| 局所の PPR (push 法) と sweep cut (Andersen, Chung, Lang) | 2006 | (原論文は今回確かめていない。拡張の HyperACL https://arxiv.org/abs/2412.03008 が ACL 法として説明) | 残差が ε × 次数を超えるノードだけ押し出す近似 PPR。π(v)/d(v) の順に並べ、conductance が最小の接頭を領域として返す | グラフの大きさによらない計算量。領域の質に理論の保証 | O(1/(α ε)) 回の push | 記憶 + 確認 (2412.03008 の abstract) |
| 超グラフの PPR と局所のクラスタリング | 2019〜2026 | Chitra & Raphael (ICML 2019) https://arxiv.org/abs/1905.08287 、Takai ほか (KDD 2020) https://arxiv.org/abs/2006.08302 、Li ほか HyperACL (KDD 2026 の予稿) https://arxiv.org/abs/2412.03008 | 超辺ごとに頂点の重みを変えた乱歩 (edge-dependent vertex weights) / 集合値の超グラフ Laplacian による PPR と sweep cut | Chitra & Raphael: 頂点の重みが超辺によらないと、高次の関係を使えていない。Takai ほか: 出力の conductance が O(√φ)。ただし実験の局所の計算は頂点 8.8 万・超辺 2.2 万で平均 93.67 秒と重い (Euler 法、T = 30) | 線形の乱歩なら 1 反復 O(Σ|e|) | 確認 (abstract、Takai は本文) |
| center-piece subgraph (Tong & Faloutsos) | 2006 | https://experts.illinois.edu/en/publications/center-piece-subgraphs-problem-definition-and-fast-solutions/ 、https://www.cs.cmu.edu/~htong/tut/cikm2008/part3_proximity.pdf | Q 個の問い合わせノードの全部 (または k 個以上) に近いノードと、それをつなぐ予算 b ノードの部分グラフを返す。スコアは問い合わせごとの RWR を softAND で合成 | 「つなぐもの」を直接出す。AND は積なのでスコアが小さくなり、ハブに寄る | 問い合わせ 1 つにつき RWR 1 回 | 確認 (検索結果の要約) |
| 短期と長期の 2 層の関心 (Bennett ほか) | 2012 | https://microsoft.com/en-us/research/publication/2012/08/bennett-et-al-sigir-2012.pdf | セッションの中の行動と過去の履歴を 1 つの枠組みで合成 | **セッションの初めは長期が効き、進むと短期が効く。併用が最良** | — | 確認 (検索結果の要約) |
| 情報採餌理論、SNIF-ACT (Pirolli、Fu) | 1999〜2007 | https://apps.dtic.mil/sti/tr/pdf/ADA462156.pdf | リンクの手がかり (scent) と目標の関連を spreading activation で測り、どれを選ぶか・いつ去るかを予測 | 匂いが閾値を下回ると利用者は去る。74 人のデータで位置だけのモデルより合う | — | 確認 (検索結果の要約) |
| GraphRAG の local search | 2024 | https://microsoft.github.io/graphrag/query/local_search/ 、論文 https://arxiv.org/abs/2404.16130 | 問い合わせ (と会話の履歴) に近い entity を埋め込みで選び、そこから本文の断片・コミュニティの報告・entity・関係・covariate を集め、順位付けして決まった大きさの文脈に詰める | 入口のノードから出典つきの文脈を組む標準形。割合の定数は文書に書かれていない | — | 確認 |
| 埋め込みの重心と最近傍、Bayesian な利用者モデル、Steiner tree、トピックの追跡 | — | (今回は確かめていない) | — | 重心は複数の話題の中間に落ちる。Steiner tree は厳密には NP 困難 | — | 記憶 |

---

## 3. 比較と選び方

前提: 利用者 1 人・手元・Wolfram Language・段ごとの権限・増え続ける・カーネル 1 本・Dynamic は 6 秒で打ち切り。

### 採るもの

| 採るもの | 理由 |
|---|---|
| DOI 型の種の重み (種類ごとの定数 + 減衰) | 学習が要らず、定数を所有者が読んで直せる。Mylyn で実地の効果が測られている。1 人の記録では学習するモデルを育てられない |
| ノードと超辺の 2 部グラフの上の**線形の** PPR (超辺ごとの頂点の重みつき) | SparseArray の積 2 回で 1 反復になり WL で素直に書ける。収束が保証される。超辺のスコアが同時に出る。種について線形なので作り置きが効く。Chitra & Raphael の指摘に従い、超辺の中の役割 (フォーカス / 開いているだけ、引用する側 / される側) を頂点の重みに入れる |
| 特異度の重み (種の側) と lift (結果の側) | HippoRAG が種の側で効果を示している。結果の側の補正が無いとハブが常に現在地になる |
| 文書ごとの PPR ベクトルの作り置きと線形の合成 | フォーカスの切り替えのたびに計算しないで済む。Dynamic の制約に合う |
| softAND (center-piece) | 複数のノートを開いているときの「つなぐもの」= グラフをまたぐ辺の候補を出す、今回の目的に最も直接に効く部品 |
| sweep cut と既存の集合への集計と階層の降下 | 「領域」と「確からしさ」を同じ計算から出せる |
| JITIR の出し方 (横の View、数件、段階的、既知を落とす、空でもよい) | 25 年前から結論が変わっていない。2025 年の LLM アシスタントの研究も同じ向き |
| 短期 (操作した時間で減衰) と長期 (暦の時間で減衰) の 2 層、セッションの初めは長期を重く | Bennett ほかの結果どおり |
| 作業セッションを超辺として自動で作る | TaskTracer の「宣言を忘れる」問題を避ける。UMEA 型の自動の対応付け。依頼の「開いているノートブックの集合と時刻も超辺」に当たる |
| GraphRAG の local search 型の文脈の組み立て | 入口 = 現在地の種と質問の語、出典の ID つき、予算の割合で詰める |

### 採らないもの

| 採らないもの | 理由 |
|---|---|
| 画面の録画・OCR による記録 (Recall、Screenpipe、Rewind) | ノートブックの状態 (開いている文書、選択中のセル、セルの変更時刻) は構造のまま読める。録画は重く、最も機密の高いデータを増やす。学ぶのは運用 (手元だけ・暗号化・除外・一時停止・保存期間・削除) |
| 活動の宣言と教師つきの分類器 (TaskTracer) | 宣言は続かない。ラベルが無い |
| ニューラルの逐次推薦・利用者の埋め込みの学習 | 1 人分のデータでは育たない。理由を説明できない |
| 非線形の超グラフ Laplacian による PPR (Li & Milenkovic、Takai ほか) | 理論は強いが、頂点 9 万で 1 回 90 秒級。対話の用途に合わない。まず線形の乱歩で測り、領域の質が悪いと分かったら検討する |
| 自動で開く・自動で挿入する・ポップアップ | 2025 年の研究で頻度と割り込みが害になると確かめられている。引き出し型 (pull) の横の View にする |
| 埋め込みの重心だけでの推定 | 複数の話題の中間に落ちる。辺の無いノード (新しく書いている文) の入口としてだけ使う |
| 類似だけで辺を張ること | 決定的なリンク (Contains、引用、スレッド) があるものは類似で結ばない。類似は候補止まりにし、所有者の採用で辺にする |
| 厳密な Steiner tree | NP 困難。center-piece の経路の和集合で足りる |
| 初めからの Bayesian な利用者モデル | 型ごとの採用率を Beta 分布で持つ程度から始める (View の枠の割り当てに使う) |

---

## 4. 設計への具体的な提案

### 4.1 種の集合と重みの決め方

**(a) 観測する信号と、どこで取るか**

| 信号 | 取り方 | 負荷 |
|---|---|---|
| システム自身の操作 (検索の実行、View を開く、結果を開く、採用 = リンクの挿入、却下、チャットの質問) | その関数の中で直接イベントを書く。最も確かな信号 | ほぼ 0 |
| 開いているノートブックの集合、フォーカス | 低頻度の定期タスク (10〜15 秒ごと、View が出ている間は 5 秒) が FE に 1 回だけ問い合わせる。Dynamic の中では行わない | FE への往復 1 回 |
| 選択中のセル | 同じ定期タスクで、フォーカスのあるノートだけ。セルの ID とタグだけ読む (本文は読まない) | 同上 |
| 最近の編集 | 保存のときに、セルに付いている変更時刻 (CellChangeTimes) と内容のハッシュの差分を読む。記録を足さずに済む (この FE の機能の細部は記憶によるので、隠れた FE で確かめる) | 保存 1 回につき 1 回 |
| 検索語 | 段の高い記録にだけ本文を残し、それ以外はハッシュと長さ | 0 |
| コピー | 取れるなら「選択」と同じ扱い。無理に取らない | — |
| 閲覧の時間 | フォーカスのイベントの差から dwell を出す。カーネルが忙しくて定期タスクが抜けた区間は「不明」とし、無操作とは数えない | 0 |

**(b) 対象からノードへの対応 (決定的なものが先)**

1. 開いているノートブック・論文・メール・トピック → そのもののノード (決定的)。
2. 選択中のセル → セル / スライドのノードと、そこから作られた KG のノード (決定的)。
3. まだ索引に無い文 (書きかけのセル) → 暗黙の問い合わせ。選択中のセルの本文と直前の見出しから、BM25 と bge-m3 の上位を Reciprocal Rank Fusion で合わせた上位 8 件を種にする。重みは決定的な種の 0.5 倍まで。問い合わせの範囲は Remembrance Agent にならい 2 つ (選択中のセルだけ / ノートの見出しと要旨) 作る。

**(c) 種の重み**

イベント e (対象のノード v_e、種類 k_e、時刻 t_e、dwell_e) について

```
w(e)   = c[k_e] · g(dwell_e)
g(x)   = min(1, log(1 + x/30 s) / log(1 + 600/30))        (10 分で頭打ち)
c      = { adopt: 5, edit/save: 3, query: 3, view-open: 2, copy: 2, select: 1,
           focus: 1, open(触っていない): 0.3, dismiss: 種にしない (抑制リストへ) }

短期  a_S(v) = Σ_e w(e) · 2^(−(τ_now − τ_e)/h_S)      τ = 操作のあった時間の積算、h_S = 20 分
長期  a_L(v) = Σ_e w(e) · 2^(−(t_now − t_e)/h_L)      t = 暦の時間、h_L = 14 日

ρ      = n/(n + 5)          n = このセッションのイベント数 (初めは長期を重く)
s̃(v)  = ρ · a_S(v)/|a_S|₁ + (1 − ρ) · a_L(v)/|a_L|₁
spec(v)= 1 / log(2 + deg(v))                              (HippoRAG の 1/|P_i| に当たる)
s(v)   = s̃(v) · spec(v) / Σ_u s̃(u) · spec(u)
```

- a_S と a_L はノードごとに 2 つの数を持つだけで、イベントのたびに `a ← a · 2^(−Δ/h) + w` で更新できる (全履歴を持たない)。指数 2 本の和は ACT-R のべき乗の減衰の近似になる。
- 短期の時間 τ を「操作のあった時間」にするのは Mylyn と同じ理由である (減衰をイベント数で測る)。
- 複数のノートブックを開いているときの文書の重みは、同じ式から自然に出るが、上限と下限を置く: フォーカス中の文書は s の 0.4 以上、開いているだけで 1 セッション以上触っていない文書は 0 (開きっぱなしの窓を数えない)。
- 却下された対象は種にせず、その文書に対する抑制リスト (文書の ID × 対象の ID、期限 30 日) に入れる。

### 4.2 グラフ上の伝播の式と計算量

**(a) グラフ**

- V: すべてのノード (KG のノード、セル、メールのパラグラフ、トピック、文書)。
- 対の辺: 型つき・向きつきの隣接行列 M (列で正規化)。型の重みの初期値: SameAs 2.0、Cites / Supports 1.0 (逆向き 0.6)、Contains 0.5、Precedes 0.3、未承認の類似の候補 0.2、却下された候補 0。所有者が承認した辺は 1.5 倍。
- 超辺 E: デッキ、節、スレッド、トピック、コミュニティ、作業セッション、所有者が付けた集合。重み ω(e) = 型の重み × 確かさ × 1/log(1 + |e|)。作業セッションはさらに 2^(−経過日数/90) を掛ける。
- 超辺ごとの頂点の重み γ_e(v): 作業セッションでは dwell と編集の取り分、引用の集合では役割、それ以外は 1。

**(b) 式**

```
d(v) = Σ_e ω(e) [v ∈ e]          δ(e) = Σ_v γ_e(v)
A[e, v] = ω(e) [v ∈ e] / d(v)     (ノード → 超辺、列の和 1、|E| × |V|)
B[u, e] = γ_e(u) / δ(e)           (超辺 → ノード、列の和 1、|V| × |E|)

y    = A · π                                  (超辺の側の質量。現在地の集合の候補)
π'   = α s + (1 − α) ( β · B · y + (1 − β) · M · π )
```

- α (種に戻る確率): 現在地には 0.4、関連の探索には 0.2。HippoRAG は 0.5 を採っている。β (超辺を通る割合): 0.5 から始める。
- 反復: 誤差は (1 − α)^k で減る。α = 0.4 なら 12 回で約 0.2%。
- 行き先の無いノード (超辺にも対の辺にも入っていない、または M の列が空) の質量は種 s に戻す。こうしないと反復のたびに質量が減る。

**(c) 計算量と規模の見積り (実測の前の見積り)**

- |V| ≈ 5×10⁵〜10⁶ (メールのパラグラフが大半)、Σ|e| + nnz(M) ≈ 3×10⁶〜10⁷ と見込む。
- 1 反復 = 疎行列とベクトルの積 3 回 = O(Σ|e| + nnz(M))。12 反復で 10⁸ 回程度の演算。WL の SparseArray の Dot で 0.3〜2 秒と見込む (サブカーネルで実測する)。
- グラフがこれより 1 桁大きくなったら push 法 (O(1/(α ε))、グラフの大きさによらない) に替える。

**(d) 作り置き (線形性)**

```
Π[i] = PPR(種 = 文書 i のノード) の上位 2000 件の疎ベクトル      (文書 i = ノートブック、デッキ、論文、スレッド)
π(s) ≈ Σ_i s_i · Π[i]
```

- 作り置くのは最近 60 日に種になった文書だけ (LRU)。無い文書は必要になったときにサブカーネルで 1 回計算する。
- 無効にする条件: グラフの世代 (索引の作り直し)、その文書の保存、段。**段ごとに別のファイル**にする。
- 全体の PageRank π₀ (種なし) も段ごとに 1 本作り置く (lift の分母)。

**(e) 段 (プライバシーレベル)**

- 段 T (たとえばクラウドに出せる段と、手元だけの段) ごとに、PL ≤ T のノードと辺だけで A、B、M、Π、π₀ を作る。
- 全体のグラフで計算してから結果を隠す方法は採らない。隠れたノードを通る経路が、見える側のノードの順位と「理由」に漏れるためである。
- 所有者の画面に出す現在地は手元の段 (全部) で、クラウドの LLM に渡す文脈は出せる段のグラフで、別々に計算する。

**(f) 複数の種からの合意 (softAND)**

開いている文書の組 g = 1..Q について r_g = Π[g] / max(Π[g]) として

```
OR  (いまの付近):        r_or(v)  = 1 − Π_g (1 − r_g(v))        (または 4.1 の重みつきの和)
AND (つなぐもの):        r_and(v) = Π_g r_g(v)
k-softAND:               Q 個のうち k 個以上の歩行者が v にいる確率 (Tong & Faloutsos の漸化式)
```

- AND の結果は lift で割ってから順位付けする。種そのものと、種と同じ文書の中のノードは除く。
- 「つなぐ部分グラフ」は、AND の上位 5 ノードから各文書の種へ、−log(遷移確率) を長さにした最短路を引いた和集合 (ノード 15〜20 個まで) とする。これが View に出す小さな図であり、所有者が「この辺を採用」を押す対象である。

### 4.3 現在地の出し方

**(a) 順位と領域**

```
1. π, y を得る (作り置きの合成、またはボタンのときは反復)
2. lift(v) = π(v) / (π₀(v) + κ),  score(v) = π(v) · log(1 + lift(v))       κ = 1/|V|
3. 集合の候補: 超辺 e ごとに mass(e) = y(e),  lift(e) = y(e) / (y₀(e) + κ')
4. 階層の降下: 根 (全体) から、質量が最大の子が親の質量の θ = 0.6 以上を持つ間だけ降りる。
   止まった所が「現在地の粒度」(デッキ → 節 → スライド、スレッド → パラグラフ)
5. 自由な形の領域: π(v)/d(v) の降順に並べ、体積の上限 (全体の 1%) までで
   conductance が最小の接頭 S* を取る (sweep cut)
6. 2 つ目の山: S* を除いた残りで 5 をもう 1 回。質量が 1 つ目の 0.5 倍以上なら「現在地が 2 つ」
```

**(b) 確からしさ**

| 量 | 定義 | 使い方 |
|---|---|---|
| 集中度 c₁ | Σ_{v ∈ S*} π(v) | 精度の円の大きさ (小さいほど大きな円) |
| 差 c₂ | 1 位の領域と 2 位の領域の質量の比 | 2 つ目の点を出すかどうか |
| 安定性 c₃ | 種を 1 つずつ抜いたときの上位 20 件の Jaccard の平均 (作り置きの合成なので安い) | 「確か / だいたい / 不明」の 3 段の表示 |
| 鮮度 | 最後のイベントからの時間 | 30 分を超えたら灰色の点 (古い位置) |
| 実効ノード数 | exp(π の上位のエントロピー) | 記録と評価に使う |

表示は数値でなく 3 段 (c₁ ≥ 0.5 かつ c₃ ≥ 0.6 = 確か、どちらか = だいたい、どちらも満たさない = 不明) にし、数値は詳細の欄に置く。不明のときは点を出さず「手がかりが足りない」と書く。

**(c) 理由**

- 線形性から、ノード v への種 i の寄与は s_i · Π[i](v)。上位 2 つの種を「〈ノート A〉を編集中」「〈論文 B〉を開いている」の形で出す。
- 種から v への経路を 1 本 (深さ 3 まで、上位 2000 ノードの部分グラフの中で) 出す。例: 〈ノート A のセル〉 → Supports → 〈概念 X〉 ← 言及 ← 〈2023-05 のメールのパラグラフ〉。
- 暗黙の問い合わせから来た種には、一致した語を出す。

**(d) 返す記録 (地図の UI と補助 View の共通の入力)**

```json
{"t": "...", "tier": "local", "stale": false, "confidence": "確か",
 "c1": 0.62, "c2": 3.1, "c3": 0.74,
 "regions": [{"id": "sv://deck/…#sec=3", "kind": "section", "mass": 0.41, "lift": 18.2,
              "members": [["sv://kg/…", 0.09], …],
              "reasons": [{"seed": "sv://nb/…", "share": 0.55, "path": ["…", "Supports", "…"]}]}],
 "bridges": [{"id": "…", "score": 0.012, "groups": ["nbA", "paperB"], "path": […]}],
 "seeds": [["sv://nb/…#cell=…", 0.31, "edit"], …]}
```

地図の「現在地」ボタンは regions[0] の members の外接の範囲へ移動し、精度の円は S* の広がりで描く。

### 4.4 補助 View の更新のきっかけと負荷

| きっかけ | 行うこと | どこで | 目標の時間 |
|---|---|---|---|
| フォーカスの切り替え (2 秒の間を置く) | 種の重みを更新し、作り置きの Π を合成、順位と領域を出す | メインのカーネルの定期タスク (疎ベクトルの和だけ) | 50 ms 以下 |
| 選択中のセルの変更 (View が出ているとき、入力が 3 秒止まったら) | 同上 + 暗黙の問い合わせ (BM25 は手元で即時、埋め込みはサブカーネル) | メイン + サブカーネル | BM25 0.2 秒、埋め込みは遅れて追加 |
| 保存 | 変わったセルだけ索引を更新、その文書の Π を作り直す、種の a を更新 | サブカーネルか別プロセス | 1〜3 秒 (非同期) |
| 「現在地」ボタン・「更新」ボタン | 種を作り直し、反復で π と y を計算、sweep cut、経路 | サブカーネル | 2 秒以下。途中は「計算中」を表示 |
| セッションの終わり (無操作 30 分、開いている集合の Jaccard < 0.3、種の重心の cos < 0.3 のいずれか) | 作業セッションの超辺を作る、要約を付ける (段に合った LLM) | 別プロセス | 急がない |
| 夜間 | 全体の π₀、コミュニティ、作り置きの入れ替え、記録の集計 | 別プロセス | — |

出し方の決まり (JITIR と 2025 年の研究から):

1. View の Dynamic は計算せず、できあがった記録の変数を読むだけにする。
2. 1 つの区分に 5 件まで。区分は「いまの付近」「つなぐもの」「関連するメール」「関連するトピック」「前にもこの組で作業した」。区分ごとの枠は型ごとの採用率 (Beta 分布) で少しずつ動かす。
3. 段階的に出す: 1 行 (型の印・題・日付・理由の札) → 開くと抜粋と経路 → クリックで横に開く → 「採用」でリンクを挿入 (= 辺のイベント)。1 行目だけで価値が分かるように、題と理由と日付を必ず入れる (information scent)。
4. 既知を落とす: いまのノートから既にリンクしてあるもの、同じ文書の中のもの、抑制リストにあるもの。「リンク済み n 件」とたたんで残す (思い出す価値はある)。
5. 上位の lift が閾値に届かないときは何も出さない。空でよい。
6. ポインタが View の上にある間は並びを変えない。上位 5 件の Jaccard が 0.7 以上なら描き直さない。変わったときは「更新あり」の小さな印だけを出し、所有者が押したら入れ替える (ピン留めも置く)。
7. 計算中・どの段で動いているか・最後の更新の時刻を常に小さく出す (presence)。
8. 続けて 20 回の更新で 1 度も開かれなかった区分は自動でたたむ (匂いが閾値を下回れば去る、の逆を先に行う)。

### 4.5 記録する履歴のスキーマ

**(a) イベント (追記だけの JSON Lines、日ごとのファイル、手元の段にだけ置く)**

```json
{"t": "2026-12-26T10:15:03+09:00",
 "sid": "S-20261226-02",
 "kind": "focus | open | close | select | edit | save | query | impression | expand | view-open | adopt | dismiss | copy | chat",
 "obj": "sv://nb/<id>#cell=<cellid>",
 "objType": "notebook | cell | paper | mail | para | topic | kgnode | hyperedge",
 "dwell": 42.0,
 "pl": 0.6,
 "open": "<開いている集合のハッシュ>",
 "focus": "sv://nb/<id>",
 "q": {"hash": "…", "len": 12, "text": null},
 "shown": ["<id>", "…"], "rank": 3, "ranker": "ppr-v1", "tier": "local"}
```

- 本文は書かない。ID・種類・時刻・dwell だけ。検索語の本文は、PL の最も高い段の記録にだけ残す (それ以外はハッシュと長さ)。
- イベントの PL = 触った対象の PL の最大。記録のファイルそのものは最も高い段として扱い、暗号化の対象にする。クラウドには出さない。
- `impression` (何を何位に出したか) と `ranker` を必ず残す。評価と interleaving に要る。

**(b) 集計 (作り直せる索引、WXF)**

```
NodeStat[v]  = <| "aS" -> 短期の値, "tauS" -> 最後の更新の積算時間, "aL" -> 長期の値, "tL" -> 最後の更新,
                  "n" -> 回数, "first" -> …, "last" -> …, "adopt" -> 回数, "dismiss" -> 回数 |>
TypeStat[k]  = <| "shown" -> …, "opened" -> …, "adopted" -> … |>        (型ごとの採用率)
```

**(c) 作業セッションの超辺 (イベントログに 1 行、KG に 1 つの超辺)**

```json
{"id": "sv://session/S-20261226-02", "kind": "WorkSession",
 "t0": "…", "t1": "…", "activeMin": 74,
 "members": [["sv://nb/…", 0.46], ["sv://paper/…", 0.22], ["sv://mail/…", 0.08]],
 "anchor": "sv://deck/…#sec=3", "pl": 0.6,
 "label": {"tier": "local", "text": "…", "by": "local-llm"}}
```

- members の重みが γ_e(v) になる (dwell と編集の取り分)。
- 要約 (label) は段ごとに作り、要約の PL は元の最大を継ぐ。

**(d) 保存期間**

- 生のイベントは 90 日で消し、NodeStat とセッションの超辺だけを残す (集計値だけ残す)。
- 一時停止、除外するフォルダ・ノートの指定、期間を指定した削除を置く (Recall の運用にならう)。

### 4.6 LLM チャットを文脈に結び付ける

1. **段を先に決める**。選んだモデルがクラウドなら出せる段、手元の LLM なら手元の段。以後の索引・グラフ・要約・会話の履歴はその段のものだけを使う。会話の履歴は段ごとに別に持ち、手元の段の会話をクラウドの回に引き継がない。
2. **種**: s = 0.7 · s_質問 + 0.3 · s_文脈。s_質問 は質問文の語と埋め込みで引いたノード、s_文脈 は 4.1 の種。
3. **文脈の組み立て** (GraphRAG の local search の形。割合は初期値):
   - フォーカス中の文書の抜粋 (選択中のセルと前後): 15%
   - 本文の断片 (上位のノードの本文、メールのパラグラフ、スライドの本文): 45%
   - 集合の要約 (現在地の領域の超辺・コミュニティ・過去の作業セッションの要約): 20%
   - 関係の行 (理由の経路、つなぐ部分グラフの辺): 10%
   - 会話の履歴: 10%
   - LLM に渡す側は閾値を低くして多めに入れる (Copilot の結果)。人に見せる 5 件とは別の基準にする。
4. **出典**: 文脈の各項目に番号と sv:// の ID を付け、回答は番号で引用させる。回答のあとで、引用された番号が文脈にあるかを機械で確かめ、無い番号は消して印を付ける。引用された項目は「採用の候補」として View に出す (自動では辺にしない)。
5. **送る前の検査**: 文脈に入った項目の PL の最大を計算し、段の上限を超えていたら送らない。View に「この回はどの段で、何件の出典を渡したか」を出す。

### 4.7 評価の方法

**(a) ログの再生 (オフライン)**

```
for 各時刻 t (フォーカスの切り替え・保存の時点):
    R = 現在地の順位 (t より前のイベントだけで計算)
    G = t から 10 分以内 (または同じセッションの中) に 開いた / 採用した 対象
        ただし t の時点で開いていたものは除く (新しく触ったものだけ)
    Hit@5, Hit@10, MRR, nDCG@10 を記録
```

比べる順位付け: (1) MRU (最近使った順)、(2) 回数、(3) BM25 の暗黙の問い合わせ、(4) 埋め込みの重心、(5) PPR、(6) PPR + lift、(7) PPR + 作業セッションの超辺。(5) が (1) に勝てないなら伝播をやめる。

**(b) 領域**

- セッションの 25% の時点で出した領域と、そのセッションが終わって出来た超辺の members との重みつきの重なり。
- 確からしさの較正: 「確か / だいたい / 不明」の段ごとの Hit@5 が、この順に下がっているか。

**(c) オンライン**

- 表示 → 展開 → 開く → 採用 の割合と、却下の割合。型ごと・区分ごと。
- 2 つの順位付けを 1 つのリストに交互に混ぜ (team-draft interleaving)、どちらの出した項目が開かれたかを数える。利用者が 1 人でも比較できる。
- Mylyn の edit ratio にならい、(編集の回数) / (検索と開く操作の回数) を週ごとに見る (弱い指標なので参考)。

**(d) 回帰試験**

- 所有者が「この作業のときはこれが出てほしかった」という組を 30〜50 件、ボタン 1 つで登録できるようにし、順位付けを変えるたびに再生する。

---

## 5. 落とし穴と未解決の問題

1. **関連と有用は違う**。スコアを上げても有用度は上がらないことがある (Rhodes: スコアと有用度の相関は有意でない)。採用率で測り、既知の除外を先に入れる。
2. **ハブ**。大きなスレッド、一般的な概念、全ノートに出るスタイルのセルなどが常に上位に来る。特異度・lift・超辺の大きさの補正を入れても残るなら、次数の上限を超えるノードを歩行から外す。
3. **自己強化**。出したものが開かれ、開かれたものが種になり、また出る。`impression` と `ranker` を記録し、View 経由で開いたイベントの重みを半分にする。長期の値には採用だけを入れる案もある。
4. **開きっぱなしの窓**。開いているだけの文書を種にすると現在地がぼける。触っていない文書の重みを 0 にする規則が要る。
5. **計測できない時間**。カーネルが長い評価をしている間は定期タスクが動かず、dwell が抜ける。抜けた区間を無操作と数えない。FE に触る定期タスクは、FE の呼び出しの途中で走ると固まることがあるので、初めに状態を見て見送る。
6. **セッションの境界**。無操作 30 分という閾値は人と作業による。2 つの作業を行き来する日は、1 つのセッションに 2 つの山ができる。4.3 の「2 つ目の山」で分けるが、超辺を 2 つに割る規則は未定。
7. **段をまたぐ漏れ**。現在地そのもの (何に関心があるか) が機密になる。出せる段のグラフで計算した結果でも、種 (手元の段のノートを開いていること) が順位に影響する。クラウドに出す文脈の種は、出せる段のイベントだけから作る。
8. **線形の乱歩の限界**。超辺を 2 部グラフに開くと、頂点の重みが一様なら clique 展開と同じ情報しか使わない (Chitra & Raphael)。γ_e(v) を一様のままにしない。大きな超辺の「全員が関係する」という意味は線形の乱歩では表せない。
9. **AND のスコアは小さくノイズに弱い**。作り置きを上位 2000 件で切ると、積が 0 になるノードが多い。AND を出すときは切らない計算 (ボタンのとき) に回すか、k-softAND の k を下げる。
10. **減衰の定数**。h_S = 20 分、h_L = 14 日、α = 0.4 などはすべて初期値で、根拠は弱い。4.7 の再生で決める。ACT-R の d = 0.5 も慣習であり、この用途で確かめられた値ではない。
11. **作り置きの鮮度**。グラフに辺を足し続けると Π が古くなる。世代で一括に無効にすると重いので、辺を足した 2 つのノードの属する文書の Π だけ作り直す近似にするが、誤差の評価は未着手。
12. **評価の偏り**。再生の評価は「所有者が自分で見つけられたもの」しか正解にならない。見つけられなかったが有用だったもの (グラフをまたぐ辺の本来の価値) は、採用率と回帰試験の組でしか測れない。
13. **1 人のデータ**。統計の検定はほぼできない。週単位の傾向と interleaving の勝ち負けで判断する。
14. **超辺の PPR の理論**。非線形の Laplacian による定義 (Li & Milenkovic) のほうが領域の質の保証は強い。線形の版で sweep cut の質が実用になるかは実測しないと分からない。

---

## 6. 参考文献

### 6.1 今回、検索か取得で確かめたもの

- B. J. Rhodes, P. Maes, "Just-in-time information retrieval agents," IBM Systems Journal 39(3&4), 685–704, 2000. https://www.bradleyrhodes.com/Papers/rhodes-jitir-agents-ibmsj-2000.pdf (本文を読んだ)
- B. J. Rhodes, "Just-in-time information retrieval," MIT 博士論文, 2000. https://dspace.mit.edu/handle/1721.1/9022
- J. Budzik, K. Hammond, "User Interactions with Everyday Applications as Context for Just-in-time Information Access," IUI 2000. https://web.media.mit.edu/~lieber/IUI/Budzik/Budzik.pdf
- J. Budzik ほか, AAAI 2000 のワークショップ論文. https://cdn.aaai.org/Workshops/2000/WS-00-01/WS00-01-002.pdf
- S. Dumais ほか, "Stuff I've Seen," SIGIR 2003. https://www.cs.odu.edu/~sampath/courses/w17/cs599/papers/SISCore-SIGIR2003-Final.pdf
- S. Dumais, E. Cutrell, R. Sarin, E. Horvitz, "Implicit Queries (IQ) for Contextualized Search," SIGIR 2004, p. 594. https://www.microsoft.com/en-us/research/wp-content/uploads/2016/02/SIGIR-SIS20IQ.pdf
- M. Kersten, G. C. Murphy, "Using task context to improve programmer productivity," FSE 2006. https://www.st.cs.uni-saarland.de/edu/softmine2007/Papers/mylar.pdf (本文を読んだ)
- M. Kersten, G. C. Murphy, "Reducing Friction for Knowledge Workers with Task Context," AI Magazine 36(2), 2015. https://ojs.aaai.org/index.php/aimagazine/article/view/2581
- A. Dragunov ほか, "TaskTracer," IUI 2005. https://web.engr.oregonstate.edu/~tgd/publications/iui2005-tasktracer.pdf
- J. Shen, L. Li, T. Dietterich, タスクの切り替えの検出, IJCAI 2007. https://web.engr.oregonstate.edu/~tgd/publications/ijcai07-TaskSwitches.pdf
- B. Jiménez Gutiérrez ほか, "HippoRAG: Neurobiologically Inspired Long-Term Memory for Large Language Models," NeurIPS 2024. https://arxiv.org/abs/2405.14831 (本文を読んだ)
- "From RAG to Memory: Non-Parametric Continual Learning for Large Language Models" (HippoRAG 2), 2025. https://arxiv.org/html/2502.14802
- D. Edge ほか, "From Local to Global: A Graph RAG Approach to Query-Focused Summarization," 2024. https://arxiv.org/abs/2404.16130
- GraphRAG の文書 "Local Search". https://microsoft.github.io/graphrag/query/local_search/
- U. Chitra, B. J. Raphael, "Random Walks on Hypergraphs with Edge-Dependent Vertex Weights," ICML 2019. https://arxiv.org/abs/1905.08287
- Y. Takai, A. Miyauchi, M. Ikeda, Y. Yoshida, "Hypergraph Clustering Based on PageRank," KDD 2020. https://arxiv.org/abs/2006.08302 (ar5iv で本文を読んだ: https://ar5iv.labs.arxiv.org/html/2006.08302)
- Z. Li, D. Fu, H. Liu, J. He, "Local Clustering on Complex Graphs and Complex Hypergraphs" (GeneralACL / HyperACL), 2024〜2026. https://arxiv.org/abs/2412.03008
- H. Tong, C. Faloutsos, "Center-Piece Subgraphs: Problem Definition and Fast Solutions," KDD 2006, 404–413. https://experts.illinois.edu/en/publications/center-piece-subgraphs-problem-definition-and-fast-solutions/ 、解説 https://www.cs.cmu.edu/~htong/tut/cikm2008/part3_proximity.pdf
- P. N. Bennett ほか, "Modeling the Impact of Short- and Long-Term Behavior on Search Personalization," SIGIR 2012, 185–194. https://microsoft.com/en-us/research/publication/2012/08/bennett-et-al-sigir-2012.pdf
- W.-T. Fu, P. Pirolli, "SNIF-ACT: A Cognitive Model of User Navigation on the World Wide Web," 2007. https://apps.dtic.mil/sti/tr/pdf/ADA462156.pdf
- GitHub, "How GitHub Copilot is getting better at understanding your code," 2023-05-17. https://github.blog/ai-and-ml/github-copilot/how-github-copilot-is-getting-better-at-understanding-your-code/
- Copilot の内部の非公式の解析. https://thakkarparth007.github.io/copilot-explorer/posts/copilot-internals
- Aider, "Repository map". https://aider.chat/docs/repomap.html 、二次の解説 https://deepwiki.com/Aider-AI/aider/4.1-repository-mapping
- Microsoft, "Update on Recall security and privacy architecture," 2024-09-27. https://blogs.windows.com/windowsexperience/2024/09/27/update-on-recall-security-and-privacy-architecture/
- Microsoft Learn, "Recall overview". https://learn.microsoft.com/en-us/windows/ai/recall/
- Screenpipe の README. https://cdn.jsdelivr.net/gh/screenpipe/screenpipe@main/README.md 、https://github.com/louis030195/screen-pipe
- V. Chen ほか, "Need Help? Designing Proactive AI Assistants for Programming," CHI 2025. https://arxiv.org/abs/2410.04596
- K. Pu ほか, "Assistance or Disruption? Exploring and Evaluating the Design and Trade-offs of Proactive AI Programming Support," 2025. https://arxiv.org/abs/2502.18658
- K. Pu ほか, "ProMemAssist," UIST 2025. https://arxiv.org/abs/2507.21378
- C. Samarinas, H. Zamani, "ProCIS: A Benchmark for Proactive Retrieval in Conversations," 2024. https://arxiv.org/abs/2405.06460
- "Bridging the Gap: From Ad-hoc to Proactive Search in Conversations" (Conv2Query), SIGIR 2025. https://arxiv.org/abs/2506.00983
- citation 推薦の概説 (2026). https://link.springer.com/article/10.1007/s42979-026-04848-2
- "What Should I Cite? A RAG Benchmark for Academic Citation Prediction" (CiteRAG). https://arxiv.org/html/2601.14949
- グラフの信号を使わない local citation recommendation (WASP 2026). https://aclanthology.org/2026.wasp-1.8.pdf
- "Leveraging Spreading Activation for Improved Document Retrieval in Knowledge-Graph-Based RAG Systems" (SA-RAG). https://arxiv.org/abs/2512.15922
- "KG-Infused RAG". https://arxiv.org/pdf/2506.09542
- Makarov, Glybovets, "Query-Aware Spreading Activation for Multi-Hop Retrieval over Knowledge Graphs," 2026. https://arxiv.org/abs/2606.30133
- M. Danig, "Activation-Guided Graph Retrieval for Cognitive Memory Reconstruction in Language Model Systems," 2026. https://arxiv.org/abs/2611.13127 (設計の提案。測定値は無い)
- ACT-R の base-level activation の式の実装例. https://docs.rs/crate/pensyve-core/1.2.0/source/src/activation.rs

### 6.2 記憶だけのもの (今回は確かめていない。仕様に引くときは確かめること)

- A. M. Collins, E. F. Loftus, "A spreading-activation theory of semantic processing," Psychological Review, 1975.
- J. R. Anderson ほか, ACT-R の連想の強さの式 (S_ji = S − ln(fan_j)) と base-level の近似式。
- F. Crestani, "Application of spreading activation techniques in information retrieval," Artificial Intelligence Review, 1997 (距離・fan-out・経路・閾値の制約つきの伝播)。
- R. Andersen, F. Chung, K. Lang, "Local graph partitioning using PageRank vectors," FOCS 2006 (push 法と sweep cut)。
- T. Haveliwala, "Topic-sensitive PageRank," 2002。G. Jeh, J. Widom, "Scaling personalized web search," 2003 (PPR の線形性と作り置き)。
- P. Li, O. Milenkovic の超グラフの PageRank (Takai ほかが引いている)。
- M. Kersten, G. C. Murphy, "Mylar: a degree-of-interest model for IDEs," AOSD 2005。
- E. Horvitz, "Principles of mixed-initiative user interfaces," CHI 1999。S. Iqbal, B. Bailey の「作業の切れ目での割り込み」の一連の研究。
- D. Karger ほか, Haystack (CIDR 2005)。V. Kaptelinin, UMEA (CHI 2003)。J. Bardram, activity-based computing。J. Gemmell, G. Bell ほか, MyLifeBits。
- P. Pirolli, S. Card, "Information foraging," Psychological Review, 1999。
- Stuff I've Seen の利用の調査の細部 (日付順と人名の手がかり)。
- Mathematica の CellChangeTimes / TrackCellChangeTimes の細部。
- Rewind / Limitless、Cursor の文脈エンジンの現状 (公式の情報を確かめられなかったので本文には使っていない)。
