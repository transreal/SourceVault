# グラフをまたぐ辺を精度よく付ける方法 — リンクの発見・同定・根拠・人の確認

調査日 2026-12-26。WebSearch 18 回 (上限まで)、一次情報の取得 (WebFetch) 約 45 回。
「確認」= 検索結果か取得したページで確かめた。「抜粋のみ」= 検索結果の抜粋だけで本文は読んでいない。「記憶」= 今回は確かめていない。

## 1. 要点

1. **辺は 3 つの層に分けて別々に持つ**。D 層 = システムが記録した ID の対応 (決定的)、O 層 = 所有者が付けた・認めた辺、S 層 = 機械の提案。S 層は「候補」であって事実ではない。S 層の辺を別の S 層の辺の根拠にしない (連鎖させない)。
2. **同一性は 1 種類にしない**。Linked Data では owl:sameAs の乱用で 5 億本の明示リンクから 350 億の含意が生まれ、誤りの割合の見積もりは 2.8%〜20% と幅がある (Raad ら 2019)。SKOS は exactMatch だけを推移的にし、closeMatch を推移的にしなかった。the KG でも「同じ (推移的、所有者の確定だけ)」「ほぼ同じ (推移させない)」「関連」を分け、機械には推移的な辺を作らせない。
3. **候補の生成と判定を分ける 2 段構え**が、引用推薦 (prefetch + rerank)、entity linking、entity matching、ontology matching のどの分野でも標準である。1 段目は語彙 (BM25) + 埋め込み + 決定的なキー (blocking)、2 段目は cross-encoder と LLM。LLM には「1 対ずつ yes/no」でなく「候補の中から選ぶ (どれも該当しないを含む)」を聞くほうがよい (ComEM 2024)。
4. **「似ている」と「関係がある」は別**。埋め込みの近さは決まり文句・署名・雛形の文でも上がり、少数のノードが誰の近傍にも現れる (hubness)。閾値を上げるより構造で抑える: 相互 top-k、ノードごとの上限、ハブの減点、boilerplate の除去、直接の結び付きだけ。
5. **根拠の文を辺と一緒に保存し、機械的に検証する**。LLM が返した引用が元の断片に文字列として実在しなければ辺を捨てる。Zettelkasten も Discourse Graph も nanopublication も SSSOM も、「なぜ結んだか」を辺の必須の属性にしている。
6. **型の語彙は小さく閉じ、細分は開く**。引用の意図の分類は 3 分類 (SciCite) で Macro-F1 89% 前後、6 分類 (ACL-ARC) で 76% 前後と、細かいほど落ちる。上位の型は 8 個ほどに抑え、細分 (CiTO の性質名など) は自由な副属性にする。
7. **anchor は「内部 ID + 中身のハッシュ + 引用文と前後 32 字 + 位置」を重ねて持つ**。W3C Web Annotation の selector と Hypothesis の fuzzy anchoring (4 段の付け直し) がそのまま使える。付け直せない辺は消さずに孤立 (orphan) として残す。
8. **双方向は 1 本の記録 + 逆引きの索引**で実現する。逆向きの辺を別に保存すると片方だけ消える。Wikidata も逆の性質は「まれにだけ作る」としている。
9. **評価は採否の記録から取る**。Wikipedia の add-a-link は「再現率より精度」を方針にし、精度 80% 以上・再現率 50% 程度で運用している。the KG でも提示あたりの採用率、型の直しの率、採用後に取り消した率、孤立の率、ハブへの集中を常時測る。
10. **PL は辺にも付く**。辺の PL = 両端と根拠の文の最大。辺があること自体が情報なので、低い段の索引には高い段の辺を件数も含めて出さない。

## 2. 主な方式・システム・論文の一覧

### 2.1 文書の断片どうしを結ぶ

| 名前 | 年 | 出典 | 何をするか | 長所 / 短所 | 規模・目安 |
|---|---|---|---|---|---|
| Local citation recommendation (HAtten、SymTax、DAVINCI) | 2022〜2026 | https://arxiv.org/abs/2603.17361 (DAVINCI、確認)。HAtten・SymTax は抜粋のみ | 引用の文脈 (1〜数文) から引くべき文献を出す。速い prefetch → rerank の 2 段。DAVINCI は 1 段目の確信度を 2 段目に渡す | 2 段構えの実績が厚い / 学習データ (引用済みの論文) が前提。時刻の制約を付けた評価 (書いている途中の論文に推薦) では従来の数字が甘いと指摘 | 候補 数百万件から top-k |
| LCRC (グラフ信号なしの LCR) | 2026 | https://arxiv.org/abs/2610.15832 (確認) | 引用グラフを使わず全文だけで推薦。14,735 文のデータ。fine-tuning なし | 被引用数に頼らない = 個人の資料に近い条件 / 天体物理のレビューだけ | dense の基準より Recall@25 +8.0%、NDCG@25 +6.9% |
| 引用推薦のサーベイ | 2026 | https://link.springer.com/article/10.1007/s42979-026-04848-2 (抜粋のみ、取得は 503) | 2010〜2025 の方式を整理。rerank を内容 / グラフ / ハイブリッド・LLM に分類 | 課題は疎なデータ・cold start・領域をまたぐ汎化 | — |
| rerank のサーベイ | 2025 | https://arxiv.org/abs/2512.16236 (確認) | ヒューリスティック → cross-encoder → T5 → LLM の流れ | 蒸留による軽量化を扱う | — |
| 引用の意図の分類 SciCite / ACL-ARC | 2019 | https://arxiv.org/abs/1904.01608 (確認) | 引用の理由を分類。SciCite は 3 分類 (背景・方法・結果の比較)、ACL-ARC は 6 分類 (Background / Motivation / Uses / Extends / CompareOrContrast / Future) | 型の語彙の実例 / 細かい分類ほど精度が落ちる | SciCite 約 1.1 万件、ACL-ARC 約 2 千件 |
| Semantic Scholar の citation intent | — | https://www.semanticscholar.org/faq (確認) | Background / Method / Result Extension の 3 分類と Highly Influential Citations を全文から機械判定 | 実運用の例 / 全文が無いと付かない | 全文のある論文だけ |
| 開いた LLM による意図の分類 | 2025 | https://arxiv.org/html/2502.14561v3 (抜粋のみ) | zero / few / many-shot と fine-tuning を比較 | in-context で実用になる。fine-tuning で SciCite +8%、ACL-ARC +4.3% (相対) | — |
| CiteFusion / CitePrompt | 2025 / 2023 | https://arxiv.org/pdf/2304.12730 (抜粋のみ) | アンサンブルで SciCite 89.6%、ACL-ARC 76.2% (Macro-F1)。CitePrompt は zero-shot 53.9% → 10-shot 67.0% | 例を数個入れるだけで大きく上がる | — |
| Explaining Relationships Between Scientific Documents | 2021 | https://arxiv.org/abs/2002.00317 (確認) | 2 つの論文の関係を自然文で説明する | 「関係の説明文を作る」課題の出どころ / 生成の正しさの保証なし | 62 万例 |
| SciCo / SciCo-Radar | 2021 / 2024 | https://arxiv.org/pdf/2104.08809 (抜粋のみ)、https://arxiv.org/abs/2409.15113 (確認) | 論文をまたぐ概念の共参照と上位・下位。Radar は文脈に依存した定義を LLM で作ってから判定し、組合せの爆発を rerank で抑える | 表記が多様・あいまいな概念で大きく改善 / 定義の生成に全文の検索が要る | ECB+ の約 3 倍 |
| CDLM | 2021 | https://arxiv.org/abs/2101.00406 (確認) | 関連する複数文書をまとめて事前学習する言語モデル | 文書をまたぐ課題の基盤 / 今は LLM で代替できる | — |
| 文書をまたぐ event coreference と LLM | 2024 | https://arxiv.org/abs/2404.01921 (確認)、https://www.arxiv.org/pdf/2406.02148 (抜粋のみ) | Ding ら: 既存の系が trigger の語の一致という偽の手掛かりに頼ることを示し、LLM で反実仮想の例を作って直す。Min ら: LLM が要約し小さいモデルが判定 | 「語が同じ = 同じ出来事」の誤りの実証 | ECB+・FCC・GVC |
| Wikipedia add-a-link | 2021 | https://arxiv.org/abs/2105.15110、https://meta.wikimedia.org/wiki/Research:Link_recommendation_model_for_add-a-link_structured_task (確認) | 既存リンクの辞書で候補 → 6 特徴 + XGBoost → 編集者が確認・却下・修正 | 人の確認つきの大規模な実運用。精度を優先 / 既存リンクが多いことが前提 | 精度 80% 以上・再現率 50% 以上 (6 言語)。backtest で enwiki 0.81 / 0.45 |
| A-MEM | 2025 | https://arxiv.org/abs/2502.12110 (確認。仕組みの細部は抜粋のみ) | Zettelkasten 風のノートを作り、埋め込みで候補を絞ってから LLM がリンクを決め、既存のノートも更新する | 増え続けるノートへの逐次のリンク付け / 人の確認が無く、誤りが「記憶の進化」で広がりうる | — |
| メールと作業・文書 | 2005〜2008 | https://ijcai.org/proceedings/2005/316、https://cacm.acm.org/research/email-in-personal-information-management、https://cdn.aaai.org/Workshops/2008/WS-08-04/WS08-04-011.pdf (いずれも抜粋のみ) | メールを作業 (activity) ごとにまとめる。スレッドは話題のずれで作業の単位として弱い | 決定的な手掛かり (宛先・添付・件名) と類似の併用 / 近年の研究は薄い | — |
| Talon | — | https://github.com/mailgun/talon (確認) | 返信の引用部と署名を取り除く。規則 (9 割方うまくいくと README) と SVM | boilerplate の除去の実装例。Apache-2.0 / Python | — |

### 2.2 KG どうしを合わせる

| 名前 | 年 | 出典 | 何をするか | 長所 / 短所 | 規模・目安 |
|---|---|---|---|---|---|
| Fellegi–Sunter | 1969 | https://en.wikipedia.org/wiki/Record_linkage (解説で確認。原論文は記憶) | 特徴ごとに m = P(一致 \| 同一)、u = P(一致 \| 別物) を持ち、重み log(m/u) と log((1−m)/(1−u)) を足す。上下 2 つの閾値で 一致 / 人の確認 / 不一致 に分ける | 説明できる・少ないデータで動く・「人が見る帯」が組み込み / 特徴の独立を仮定 | 対ごとに O(特徴数) |
| Blocking と filtering のサーベイ | 2019 | https://arxiv.org/abs/1905.06167 (確認) | 総当たり (2 乗) を避ける。スキーマを知らなくてよい blocking と block の後処理 | 候補生成の体系 / 鍵が全部ずれた真の対は落ちる → 鍵を複数回す | O(n²) → ほぼ線形 |
| Match, Compare, or Select? (ComEM) | 2024 | https://arxiv.org/abs/2405.16884 (確認) | LLM の entity matching を 3 方式で比較。1 対ずつの二値判定は全体の整合を見ない。候補から選ぶ方式が最も効く。複数の方式とモデルを組み合わせて費用を下げる | 聞き方の指針 / 商品などの構造化データが中心 | 8 データ・10 LLM |
| LLM による ER の費用削減 | 2024 | https://arxiv.org/abs/2401.03426 (確認) | 分割の不確かさを最も減らす対だけを LLM に聞き、LLM の誤りを許す更新をする | 聞く対を選ぶ考え方 / 同一性の分割が前提 | — |
| LLM でラベルを付け小さいモデルに蒸留 | 2026 | https://arxiv.org/abs/2606.28823 (確認) | LLM を教師にして小さい判定器を学習。予算が小さいときは active learning が最も効く | 推論が 34〜459 倍速い。開いた LLM でも教師になる / 見たことのない対象で落ちる | 1 訓練集合 6〜8 ドル |
| ALER | 2026 | https://arxiv.org/abs/2601.20664 (確認) | 凍結した bi-encoder の埋め込みの上で軽い分類器を逐次学習。「迷う対」と「自信のある対」を混ぜて人に聞く | 埋め込みを再学習しない = ローカル向き | 学習ループ 1.3 倍速 |
| Agent-OM / LLMs4OM / ChatEA | 2024 | https://arxiv.org/pdf/2312.00326 (抜粋のみ)、https://arxiv.org/abs/2404.10317、https://arxiv.org/abs/2402.15048 (確認) | LLM による ontology matching / entity alignment。いずれも「検索の部品 + 照合の部品」。概念を 親・子 と一緒に見せる。KG の構造を LLM が読める文に直す | 複雑な対応・少数例で従来を上回る / 単純な対応では従来とほぼ同じ | OAEI の 20 データほか |
| When owl:sameAs isn't the Same | 2010 | https://www.w3.org/2010/Talks/0626-RDFN-IH/ (確認) | sameAs の 4 つの「近いが同じでない」使われ方 (参照は同じだが性質が移らない / 文脈が違う / 表現物を指す / よく似ている) を整理 | 弱い関係の必要性の出どころ | — |
| The sameAs Problem (サーベイ)、誤りの検出 | 2019 / 2018 | https://arxiv.org/html/1907.10528v1 (確認)、https://rd.springer.com/chapter/10.1007/978-3-030-00671-6_23 (抜粋のみ) | 誤りの検出を 矛盾 / 内容 / ネットワーク の 3 系統に整理。Raad らは sameAs だけのグラフでコミュニティ検出をし、密でないコミュニティの辺・片方向の辺を疑う | 外部の知識なしで誤りを順位付けできる / 精度は 40〜73% | 5.58 億本。専門家 3 人でも 250 本中 73 / 132 / 181 本と判断が割れる |
| SKOS の mapping | 2009 | https://www.w3.org/TR/skos-reference/ (確認) | exactMatch (対称・推移)、closeMatch (対称・推移しない)、broadMatch / narrowMatch、relatedMatch。exactMatch は broadMatch・relatedMatch と排他 | 強さを分けた対応の標準。sameAs は「形式的な帰結が望ましくない」と明記 | — |
| SSSOM | 2022〜 | https://mapping-commons.github.io/sssom/dev/ (確認) | 対応 1 本ごとに predicate、mapping_justification (必須)、confidence、author、reviewer、mapping_tool、日付、否定 (predicate_modifier = Not) を持つ表形式 | 根拠と確信度と「違う」の記録の標準 / ontology 向け | — |

### 2.3 型の語彙・根拠の持ち方

| 名前 | 出典 | 型の持ち方 | the KG に効く点 |
|---|---|---|---|
| CiTO (SPAR) | https://sparontologies.github.io/cito/current/cito.html (確認、版 2.9.2) | cites とその下位の性質 約 40 個 (usesMethodIn、usesDataFrom、extends、supports、disagreesWith、discusses、obtainsBackgroundFrom、includesQuotationFrom、updates、corrects …)。逆向きは isCitedBy の形 | 細分の名前の供給源。そのまま閉じた語彙にするには多すぎる |
| PROV-O | https://www.w3.org/TR/prov-o/ (確認) | Entity / Activity / Agent、wasDerivedFrom とその下位 (wasQuotedFrom、wasRevisionOf、hadPrimarySource)、wasGeneratedBy、wasAttributedTo、wasInvalidatedBy、qualified 形 | D 層 (翻訳・要約・スライド化) と「誰が・どの処理で辺を作ったか」の語彙 |
| Discourse Graphs | https://arxiv.org/html/2407.20666v2 (確認) | Question / Claim / Evidence / Source の 4 種と Informs / Supports / Opposes。利用者が型を足せる。関係はブロックの構造 (参照・字下げ・タグ) から解析して両方向に辿れるようにする | 型を足せることが要る (Conklin の知見)。ボトルネックは「形式化する手間」→ 段階的に形式化する |
| IBIS | https://en.wikipedia.org/wiki/Issue-based_information_system (確認) | Issue / Position / Argument (賛成・反対)。1960 年代、Kunz と Rittel | Supports / Contradicts の出どころ |
| Nanopublication | https://nanopub.net/guidelines/working_draft/ (確認) | 1 つの主張を assertion / provenance / publication info の 3 つのグラフ + head で包む。trusty URI で不変にする | 辺 1 本 = 主張 + 由来 + 記録の情報。直すときは新しい記録 |
| Zettelkasten | https://zettelkasten.de/introduction/ (確認) | ID への直接のリンク + リンクの文脈 (なぜ辿るべきか) を必ず書く。構造ノート (目次に当たる)、Folgezettel (続き・枝分かれ) | 理由の無いリンクの集まりは害、という運用上の原則 |
| W3C Web Annotation の motivation | https://www.w3.org/TR/annotation-model/ (確認) | linking、commenting、tagging、questioning、replying、classifying など 13 個 | 注釈の動機の語彙。辺の型よりは粗い |

### 2.4 似ているだけ / 関係がある、双方向リンク、anchor

| 名前 | 年 | 出典 | 内容 |
|---|---|---|---|
| SemRel2024 (semantic textual relatedness) | 2024 | https://arxiv.org/pdf/2402.08638、https://arxiv.org/pdf/2403.18933 (抜粋のみ) | 類似 (言い換え・同値) は関連の一部にすぎない。「風邪をひいた」と「お大事に」は類似度は低いが関連は強い。13〜14 言語、Best-Worst Scaling で採点 |
| Sentence-BERT の hubness | 2023 | https://arxiv.org/abs/2311.18364 (確認) | 文の埋め込みでも少数の文が多数の近傍になる。学習データを増やしても直らない。低減の方法 2 つの組み合わせで hubness 約 75% 減、誤り約 9% 減 |
| Querybank Normalisation | 2021 | https://arxiv.org/abs/2112.12777 (確認) | 問い合わせの集まりに対する類似度で正規化し、再学習なしでハブを抑える |
| hubness 低減の比較、NeighborRetr | 2018 / 2025 | https://link.springer.com/10.1007/s10115-018-1205-y、https://arxiv.org/html/2503.10526v1 (抜粋のみ) | local scaling と mutual proximity が定番。良いハブ (本当に中心的) と悪いハブを分ける必要 |
| Xanadu | 1960 年代〜 | https://xanadu.com/xuvision.html、https://gwern.net/xanadu (抜粋のみ) | 双方向のリンクと transclusion (写しでなく元の部分をその場に見せる)。Web は片方向のリンクだけを残した |
| Obsidian の block 参照 | — | https://obsidian.md/help/links (確認) | 段落の末尾に `^id` を書き `[[note#^id]]` で参照。ファイル名の変更には自動で追随。Markdown の標準ではなく、引用・表の一部は指せない |
| Wikidata の inverse property (P1696) | — | https://www.wikidata.org/wiki/Property:P1696 (確認) | part of / has part のような逆の対を結ぶ。逆の性質は「まれにだけ作る」と説明に書かれている |
| W3C Web Annotation の selector | 2017 | https://www.w3.org/TR/annotation-model/ (確認) | TextQuoteSelector (exact + prefix + suffix)、TextPositionSelector、RangeSelector、refinedBy (絞り込み)、TimeState (どの時点の版か)。複数の selector は同じ場所を別の精度で指す。引用文は内容を写すので、制限のある文では位置の selector を使うよう注意書きがある |
| Hypothesis の fuzzy anchoring | 2013 | https://web.hypothes.is/blog/fuzzy-anchoring/ (確認) | 3 つの selector を保存し、(1) 構造の位置 → (2) 文字の位置 → (3) 前後の文脈のあいまい検索 → (4) 本文のあいまい検索 の順に付け直す。diff-match-patch (Bitap と Myers の diff) |

## 3. 比較と選び方

前提: 利用者 1 人、ローカル、WL、PL の段、増え続ける、学習データ (正解の辺) がほとんど無い。

### 採るもの

- **2 段構え (候補生成 → 判定)**。どの分野でも収束している形で、候補生成は既にある BM25 と bge-m3 で足りる。判定の 1 段目は bge-reranker-v2-m3 (https://huggingface.co/BAAI/bge-reranker-v2-m3、bge-m3 が土台、約 0.6B パラメタ、多言語、Apache-2.0。確認)。2 段目は LLM。
- **LLM には「選ばせる」**。1 つの起点に候補を 5〜8 件並べ、関係があるものを 0 件以上選ばせる (ComEM)。1 対ずつの yes/no は「全部 yes」に寄りやすく、呼び出しも増える。
- **Fellegi–Sunter の 3 分割**。「上の閾値を越えたら確定」は採らないが、「捨てる / 提案として見せる / 検索のときだけ出す」の 3 分割と、特徴ごとの重み log(m/u) を所有者の採否から推定する方法は、数十〜数百件の採否で動き、説明できるので 1 人の系に合う。
- **SKOS 風の強さ分け + SSSOM 風の記録**。同一性を ExactMatch / CloseMatch に分け、辺ごとに根拠の種類・確信度・作った道具・確認した人・否定を持つ。
- **Web Annotation の selector + Hypothesis の付け直し**。標準で、実装が小さく、ノートブックのセルにもメールの段落にも同じ形で当てはまる。
- **add-a-link の運用方針**。精度優先、決定的な除外の規則 (既にリンクがある・自分自身・種類で除外) を判定器の外に置く、既存リンクを隠して再現できるかで backtest する。
- **Zettelkasten の「リンクの文脈」と Discourse Graph の段階的な形式化**。型を付けない「関連」で採用しておき、後から型を付けられるようにする。

### 採らないもの

- **閾値での自動確定**。正解が無く、種類の違う断片 (スライドの体言止めとメールの口語) では得点の分布が種類の対ごとに違う。1 つの閾値は成り立たない。
- **推移閉包・クラスタの自動併合**。sameAs の教訓のとおり、誤り 1 本が閉包で広がる。「A–B、B–C だから A–C」は作らない。ExactMatch の推移は所有者が確定した辺だけに限る。
- **専用モデルの学習** (引用推薦の fine-tuning、CDLM、GNN による entity alignment)。学習データが無く、GPU の学習環境を前提にできない。蒸留 (LLM の判定を小さい判定器に写す) は、採否が数千件たまってからの高速化の手段として残す。
- **CiTO をそのまま型の語彙にすること**。約 40 個は多すぎ、LLM も所有者も選べない。副属性の名前としてだけ借りる。
- **A-MEM 型の「既存のノードを書き換える」進化**。人の確認なしに既存の要約やタグが変わると、誤りの出どころが追えない。
- **逆向きの辺の実体化**。索引で導く。
- **エージェント型の ontology matching** (Agent-OM)。単純な対応では従来と差が小さく、呼び出しが多い。難しい対 (概念の同定で迷うもの) だけに限って後で検討する。

## 4. 設計への具体的な提案

### 4.1 3 つの層

| 層 | 中身 | 作る者 | 正本か | 例 |
|---|---|---|---|---|
| D (決定的) | システムが記録した ID の対応 | 取り込み・生成の処理 | 作り直せる (元のログから再生成) | 翻訳ノート ← 論文、スライド ← KG のノード、返信 ← 元のメール、本文に書かれた DOI・URL・内部 URI・ファイル名・Message-ID の一致、作業セッションで同時に開いていた集合 |
| O (所有者) | 所有者が付けた辺、提案を認めた辺、**却下の記録** | 所有者 | 正本 (作り直せない) | 「この節はあのメールの議論の結果」、S 層の accept、reject とその理由 |
| S (提案) | 機械の候補 | 候補生成 + 判定器 | 捨ててよい (作り直せる) | 未決の提案、期限切れの提案 |

決まり:

1. ある対に D 層の辺があれば、同じ対に S 層の提案は出さない (決定的なリンクが先)。
2. S 層の辺は、検索と「現在地」の計算に低い重みで入れてよいが、**候補生成と判定の入力には入れない**。S–S をつないだ経路も辿らない (1 ホップまで)。
3. 却下は O 層に残す。S 層を作り直しても、却下した対は二度と出さない。
4. 重みの既定: D = 1.0、O = 1.0、S = 0.3 × 確信度、却下・期限切れ = 0。

### 4.2 辺の型の最小の語彙

上位の型は閉じた 10 個。細分 (Subtype) は自由な文字列で、CiTO の名前を推奨値にする。

| 型 | 逆向きの表示 | 向き・推移 | 意味 | 使える層 | 由来 |
|---|---|---|---|---|---|
| DerivedFrom | HasDerivative | 有向・推移可 | 翻訳・要約・スライド化・改訂・抜粋 (Subtype: Translation / Summary / Slide / Revision / Quote) | D (O も可) | PROV-O |
| Cites | CitedBy | 有向 | 相手を名指しで挙げている (文献・URL・ID・題名) | D (ID の一致) / O / S (題名の言及) | CiTO cites |
| Uses | UsedBy | 有向 | 相手の結果・方法・データ・図・式を使っている | O / S | CiTO usesMethodIn ほか、ACL-ARC Uses |
| Elaborates | ElaboratedBy | 有向 | 相手を詳しく述べる・拡張する・続き | O / S | CiTO extends、Folgezettel |
| Supports | SupportedBy | 有向 | 相手の主張の根拠になる | O / S | IBIS、Discourse Graph、CiTO supports |
| Contradicts | ContradictedBy | 有向 | 相手と食い違う・反対する・訂正する | O / S | IBIS、CiTO disagreesWith / corrects |
| DiscussedIn | Discusses | 有向 (事項 → メール・ML) | その事項がメールや ML のスレッドで議論された | O / S | CiTO discusses |
| SameTopic | (対称) | 対称・**推移しない** | 同じ話題を扱う。最も弱い | O / S | SKOS relatedMatch |
| CloseMatch | (対称) | 対称・**推移しない** | ほぼ同じ概念 (デッキをまたぐ同じ概念のノード) | O / S | SKOS closeMatch |
| ExactMatch | (対称) | 対称・推移 | 同じもの。推移閉包を取ってよい | **O と D だけ** (機械は提案できるが CloseMatch として出す) | SKOS exactMatch |

- 種類の対の制約を表で持つ (例: DiscussedIn の先はメールの段落・スレッド・ML のトピックだけ。DerivedFrom は同じ取り込みの系列の中だけ)。判定器の出力をこの表で検証する。
- 判定は 2 問に分ける: (1) 関係があるか (ある / 似ているだけ / 無関係)、(2) あるなら型。型に自信が無ければ SameTopic に落とす。これで型の誤りが「関係の有無」の精度を下げない。
- 超辺: 端点は anchor のリスト。SameTopic と CloseMatch は 3 個以上の集合にも付けられる (ただし「集合の全員が互いに」を所有者が認めたときだけ集合にする。機械は対だけを出す)。作業セッション (同時に開いていたノートブックの集合と時刻) は D 層の超辺。超辺そのものを端点にできる (「この集合はあのメールで議論された」)。

### 4.3 辺の記録 (イベントログの 1 行)

```json
{"EventId":"le-20261226-000123","Time":"2026-12-26T10:15:02+09:00",
 "Op":"Propose",                       // Assert | Propose | Accept | Reject | Retype | Retract | Defer | Expire | Reanchor | Orphan | ImplicitUse
 "LinkId":"lk-<sha256(型, 端点の ContentHash の整列) の先頭 16 桁>",
 "Layer":"S","Type":"DiscussedIn","Subtype":"discusses","Directed":true,
 "Source":[ANCHOR],"Target":[ANCHOR],
 "Evidence":[{"Side":"Source","Quote":"…起点の 1 文…"},{"Side":"Target","Quote":"…相手の 1 文…"}],
 "Rationale":"なぜ結ぶかを 1〜2 文",
 "Justification":"LLMJudge",           // IdMatch | OwnerAsserted | OwnerAccepted | LexicalMatch | LLMJudge | SessionCooccurrence
 "Scores":{"BM25Rank":3,"Dense":0.71,"CSLS":0.18,"MutualRank":[3,5],"Rerank":0.92,"LLMConf":"high","FS":4.6},
 "Generator":{"Kind":"llm-judge","Model":"…","PromptVersion":"xl-3","IndexVersion":"…"},
 "Actor":"model","PrivacyLevel":0.6,
 "Reason":null}                        // Reject のとき: Unrelated | SimilarOnly | WrongType | Duplicate | NotNow
```

- nanopublication の 3 分け (主張 = Type と端点、由来 = Justification・Generator・Evidence、記録の情報 = Time・Actor) をそのまま 1 行に入れる。行は書き換えず、直すときは新しい行を足す。
- LinkId を中身から決めるので、同じ提案を作り直しても同じ ID になり、却下の記録と突き合わせられる。
- 現在の状態は LinkId ごとに最後の行を畳んだ索引 (WXF) に持つ: `Proposed → Accepted | Rejected | Deferred | Expired | Superseded`、`Accepted → Retracted`、どの状態からも `Orphaned ⇄ Reanchored`。
- 逆引きの索引: `NodeId → {LinkId…}` を出る側と入る側の両方について作る。バックリンクはこの索引から読むだけ。

### 4.4 anchor の持ち方

```json
{"Graph":"deck:<id>",                  // deck:… | mail | ml | nb:…
 "NodeId":"<システムの ID>",            // 第 1 の手掛かり
 "ContentHash":"sha256:…","HashBasis":"nfkc-ws1-v1",   // 正規化した本文のハッシュと正規化の版
 "Selectors":[
   {"Type":"Cell","CellID":123456,"CellTags":["…"]},   // ノートブックだけ
   {"Type":"TextQuote","Exact":"…最大 200 字…","Prefix":"…32 字…","Suffix":"…32 字…"},
   {"Type":"TextPosition","Start":412,"End":498}],
 "State":{"Version":"<取り込みの版・デッキの版>","Time":"…"}}
```

- 正規化 (`HashBasis`): NFKC、空白の連続を 1 つに、改行を空白に。ハッシュと TextQuote の照合に同じ正規化を使う。版を名前に入れ、正規化を変えたら古いハッシュと比べない。
- ノード全体を指すときは TextQuote を省き、ノードの本文の先頭 200 字を Exact に入れる (ID が変わったときの探し直し用)。
- PL の高い側では Exact・Prefix・Suffix を低い段の索引に書かない (位置とハッシュだけ)。引用文は本文の写しになるため (W3C の注意書きと同じ理由)。
- 付け直し (索引の作り直し・デッキの作り直しのたびに、辺の両端について行う):

```
reanchor(a):
  n = lookup(a.Graph, a.NodeId)
  if n 有り and hash(n) == a.ContentHash:                 return Exact
  if n 有り:                                              # 中身が変わった
     if substring(n, a.Position) ≈ a.Exact:               return Moved(同じノード)
     p = fuzzyFind(n, a.Prefix, 位置の近く); s = fuzzyFind(n, a.Suffix, 位置の近く)
     if p, s 有り and sim(between(p, s), a.Exact) ≥ 0.8:  return Fuzzy(同じノード)
     if fuzzyFind(n, a.Exact) の類似 ≥ 0.8:               return Fuzzy(同じノード)
  # ノードが無い・見つからない → 同じ Graph の中で探す
  C = BM25(a.Exact, 同じ Graph のノード, top 10)
  c* = argmax_c sim(c, a.Exact);  if sim ≥ 0.8 and 2 位との差 ≥ 0.1:  return Rehomed(c*)
  return Orphan
```

  `sim` は正規化した文字列の 1 − 編集距離 / 長さ (WL の `EditDistance`、長い文は `SmithWatermanSimilarity`)。Rehomed と Fuzzy は `Reanchor` の行を書き、所有者の辺 (O 層) のときは一覧に「付け直した」印を出す。Orphan は消さずに View の「行き先を失ったリンク」に出す。

### 4.5 候補の生成

入力は新しく入った・変わったノードだけ (増分)。全対の総当たりはしない。

```
前処理 (ノードごと、取り込みのとき 1 回):
  text  = boilerplate を除いた本文        # メール: 引用部・署名・挨拶・定型の末尾を落とす。スライド: 雛形の文を落とす
  ctx   = 親の節の題 + デッキの題 / 件名 + 日付
  desc  = 「このノードが述べていること」1〜2 文 (PL に合う LLM で作る。短いノード・式・図にだけ)
  vec   = bge-m3(ctx + text または desc)
  keys  = 明示の ID (DOI, arXiv, URL, 内部 URI, ファイル名, Message-ID, 正規化した題名, 著者+年)
  rare  = IDF 上位の語 (文字 n-gram でなく、抽出した専門用語・固有名)

candidates(a):
  D0 = keys が一致するノード                        → D 層の辺として確定 (S 層に回さない)
  B  = BM25(text_a, top 50)   ∪  Dense(vec_a, top 50)        # 相手の種類ごとに別々に引く
  B  = B − {D 層・O 層で既に結ばれた相手} − {却下した相手} − {同じ文書の中の隣}
  score = RRF(BM25 の順位, Dense の順位)
  hub 補正: csls(a,b) = 2·cos(a,b) − r_k(a) − r_k(b)      # r_k(x) = x の k 近傍 (相手の種類の中) の平均の cos
  相互 top-k: b が a の top-k にあり、かつ a が b の top-k' (a の種類の中) にあるものだけ残す
  上限: a からの候補は相手の種類ごとに 8 件まで。b が受ける未決の提案は 20 件まで (越えたら b を「ハブ」として印を付けて止める)
  return 上位
```

- blocking の鍵は複数回す (ID の一致、希少な語の共有、時刻の近さ、同じ作業セッションでの共起)。鍵が 1 つだと、その鍵でずれた真の対を全部落とす。
- 言語をまたぐ対 (日本語のメールと英語の論文) は BM25 が効かない。翻訳ノートの対訳 (D 層の DerivedFrom) を橋にして、訳文の側で BM25 を引く。
- 決まり文句の対策: (a) 段落の単位で、多数の文書に現れる文 (文のハッシュの文書頻度が高いもの) を落とす、(b) 同報・定型のメールは件名でなく本文の重なりで束ね、束の代表 1 件だけを候補にする、(c) 共有する希少な語が 0 個の対は Dense が高くても落とす (「似ているだけ」の典型)。
- 規模の目安 (見積もり、未計測): ノード 30 万個 × 1024 次元 (単精度) で約 1.2 GB。1 問い合わせの総当たりの内積は数十 ms。新しいデッキ 200 ノードなら候補生成は数十秒。近似の索引は当面いらない。

### 4.6 判定と根拠の検証

```
judge(a, candidates):
  R = rerank(bge-reranker-v2-m3, (ctx_a + text_a, ctx_b + text_b))     # 上位 5〜8 件だけ残す
  out = LLM_select(起点 = a, 候補 = R, 型の表, 所有者の過去の採否の例 3〜5 件)
        # 出力: [{cand, relation: related | similar_only | unrelated, type, subtype, direction,
        #         source_quote, target_quote, rationale, confidence: high | mid | low}]  0 件でもよい
  for each o in out where o.relation == related:
     検証 1: normalize(o.source_quote) ⊂ normalize(text_a) かつ normalize(o.target_quote) ⊂ normalize(text_b)   # 無ければ捨てる
     検証 2: o.type が語彙にあり、種類の対の制約を満たす                                                     # 無ければ SameTopic に落とす
     検証 3: ExactMatch は CloseMatch に落とす
     FS = Σ_i w_i·[特徴 i]                                              # 4.7 節
     if FS ≥ T_show:  Propose (提示の待ち行列へ)
     elif FS ≥ T_keep: Propose (検索のときだけ出す、提示しない)
     else: 捨てる (記録もしない)
```

- LLM は辺の PL (両端の最大) で選ぶ。クラウドに出せるのは両端とも閾値以下のときだけ。それ以外はローカル。
- 概念ノードの同定 (CloseMatch) では、ノードごとに「このデッキでの定義 1 文」を先に作って一緒に見せる (SciCo-Radar)。親と子の名前も添える (LLMs4OM)。
- プロンプトには「似ているだけ (similar_only)」を明示の選択肢として置く。所有者が「似ているだけ」で却下した例を入れる。
- 判定の結果は (両端の ContentHash、プロンプトの版、モデル) を鍵にキャッシュする。中身が変わらなければ聞き直さない。

### 4.7 所有者の採否から学ぶ

- 特徴 (二値にする): 希少な語を 2 個以上共有 / 相互 top-3 / rerank ≥ 0.9 / LLM の確信度 high / 時刻差 30 日以内 / 同じ作業セッションで共起 / 相手がハブ / 種類の対ごとの指示変数。
- 重み: `w_i = log2((m_i + α)/(u_i + α))`、`m_i = P(特徴 i | 採用)`、`u_i = P(特徴 i | 却下)`、α は平滑化 (0.5 件ぶん)。成り立たないときは `log2((1−m_i)/(1−u_i))`。採否が 30 件たまるまでは D 層の辺を隠して作った擬似の正例・負例で初期値を作る。
- 2 つの閾値 `T_show > T_keep` は、直近 100 件の提示の採用率が目標 (0.8) になるよう週に 1 回だけ動かす。閾値は「見せるか」を決めるだけで、確定には使わない。
- 所有者に聞く対の選び方 (1 日の上限つき): いま開いているノートブックに関係するもの優先。その中で、FS が境界に近いもの (迷う対) を 7 割、FS が高いのに LLM が similar_only と答えたもの・その逆 (食い違う対) を 3 割。
- 却下の理由 `SimilarOnly` の対は、プロンプトの例と、rerank の下限の調整に使う。`NotNow` は負例にしない。

### 4.8 提案が確定に上がる条件

| 経路 | 条件 | 結果 |
|---|---|---|
| 所有者の採用 | View で [採用] または [型を変えて採用] | O 層に `Accept` (型を変えたら `Retype` も)。S 層の行は `Superseded` |
| 所有者が直接に付ける | 2 つのノードを選んで型を選ぶ (型なしは SameTopic) | O 層に `Assert`。根拠の文は選択範囲から自動で入れる |
| 決定的な証拠が後から見つかる | 例: 相手の ID・ファイル名・DOI が本文に実在する | D 層に別の辺が立ち、S 層の提案は `Superseded`。S 層が「昇格」するのではない |
| 暗黙の利用 | 提案を辿って相手を開き、その内容を作業中のノートに取り込んだ (別の日に 2 回以上) | 確定にはしない。`ImplicitUse` を記録し、重みを 0.3 → 0.6 に上げ、「確定しますか」を時間切れつきの選択ボタンで 1 回だけ聞く (時間切れ = 提案のまま) |
| 規則による確定 | 所有者が登録した決定的な規則 (例: 題名の完全一致 + 著者と年の一致 → Cites) | D 層の生成器として動く。機械学習の得点は条件に使えない |
| 自動の確定 | — | **しない**。得点・確信度・LLM の回答だけでは O 層にも D 層にも入らない |

降りる側: 所有者の `Retract` (O 層)、D 層は元が消えれば作り直しで消える、S 層は提示されないまま 90 日で `Expire`、3 回提示して無反応なら得点を下げる。却下した対は、両端の ContentHash が両方変わったときに限り、もう一度だけ候補に戻す (理由が `Unrelated` のものは戻さない)。

### 4.9 PL と索引

- 辺の PL = max(起点の PL、相手の PL、根拠の文の PL)。
- 索引は段ごと: 段 t の索引には PL ≤ t の辺だけを入れる。低い段の View には、高い段の辺の存在も件数も出さない。
- 埋め込みのベクトルは元の文の PL を継ぐ (ベクトルから本文がかなり復元できるという報告がある — 記憶)。ベクトルの索引も段ごとに分ける。
- LLM の判定のキャッシュ・要約 (desc)・定義も、入力の PL の最大を継ぐ。

### 4.10 UI (補助 View の「関連」欄)

- 2 つの区画に分ける: **リンク済み** (D・O、型ごとにまとめ、入る辺 = バックリンクも同じ一覧に) と **提案** (S)。
- 提案の 1 行: 型のラベル / 相手の題・種類・日付 / 根拠の文 (起点と相手を 1 行ずつ) / [採用] [型を変えて採用] [違う ▾ (似ているだけ・無関係・型が違う・今は不要)] [あとで]。根拠の文が無い提案は出さない。
- 相手を開くと、anchor の場所へ飛び、引用文を強調する。付け直した辺には印を付ける。
- 「今日の確認」: 1 日 10 件までの待ち行列。聞く対は 4.7 節の選び方。
- 一覧は事前に計算して索引から読むだけにする (View の Dynamic の中で候補生成や判定をしない)。新しいノードの提案は別プロセスで作り、できたら索引を差し替える。

### 4.11 評価

| 指標 | 測り方 | 目安 |
|---|---|---|
| 候補生成の Recall@k | D 層・O 層の既知の辺を隠し、相手が top-k に入る率 (種類の対ごと) | k = 50 で 0.8 以上 |
| 提示の精度 precision@k | 提示した提案のうち採用された率 (型を直した採用は別に数える) | 0.8 以上 (add-a-link の水準) |
| 型の直しの率 | 採用のうち `Retype` が付いた率 | 型の語彙・プロンプトの見直しの信号 |
| 後からの取り消しの率 | 採用から 30 日・180 日以内の `Retract` の率 | 上がったら、採用が安易になっている |
| 無視の率 | 提示して反応が無かった率 | 高ければ提示が多すぎる |
| 引用の検証の失敗率 | LLM の引用が本文に無かった率 | モデル・プロンプトごとに監視 |
| none の率 | 候補を出したのに LLM が 0 件を選んだ率 | 0 に近ければ「全部 yes」を疑う |
| ハブへの集中 | 提案の入次数の上位 1% のノードが占める割合、Gini 係数 | 上がったら hub 補正を強める |
| 孤立の率 | 付け直しで Orphan になった辺の割合 (層ごと) | O 層で 0 に近く |
| 所有者の一致 | 同じ 50 対を 1 か月後にもう一度判定し、前回と一致する率 | 精度の上限の見積もり (専門家でも割れる) |

最初の校正用に、種類の対 × 得点の帯で層化して 150 対ほどを所有者が 1 回だけ判定する (1 対 10 秒として 30 分以内)。

## 5. 落とし穴と未解決の問題

1. **似ているだけの偽の一致**。挨拶・署名・引用部・同報の定型文・スライドの雛形・「まとめ」「今後の課題」のような見出しは、種類をまたいで高い類似を出す。除去が先、判定は後。
2. **hubness**。短い・一般的なノード (「背景」「定義」) が誰の近傍にも現れる。学習データを増やしても直らないと報告されているので、相互 top-k と上限という構造の対策を外さない。
3. **推移閉包**。CloseMatch と SameTopic は推移させない。ExactMatch の閉包も、取るたびに「どの辺から導いたか」を残し、1 本を取り消したら導いた結果も消えるようにする。
4. **語が同じ = 関係がある、という近道**。event coreference の系は trigger の語の一致に頼りすぎると示されている。同じ語を共有するが別の事項 (同じ記号の別の意味、同じ略語) の対を、所有者の却下の例として貯める。
5. **型の誤り**。6 分類の引用の意図でも Macro-F1 は 76% 前後。型を確定の条件にしない。迷ったら SameTopic。
6. **所有者の判断の揺れ**。同一性は専門家 3 人で 250 本中 73〜181 本と割れる。「正解」は 1 つでない前提で、取り消しを安く、履歴を残す。
7. **見せたものにしか採否が付かない**。上位に出したものほど採用されやすい偏りがある。待ち行列に得点の低いものを少し混ぜる (4.7 節の 3 割) のはこのため。
8. **cold start**。採否がたまるまで重みは D 層の隠しリンクから作るが、D 層の辺 (翻訳・要約) は「ほぼ同じ文」の対に偏り、種類をまたぐ辺 (メール ↔ スライド) の性質を表さない。初期の精度は低い前提で、提示の件数を絞る。
9. **辺が機密を漏らす**。公開してよいスライドのノードに、成績のメールへの辺があること自体が情報になる。件数・型・相手の種類も PL の対象。
10. **版と作り直し**。デッキを台本から作り直すと NodeId が総入れ替えになりうる。anchor の付け直しが O 層の辺の寿命を決めるので、作り直しの直後に付け直しを走らせ、Orphan の件数を所有者に見せる。
11. **提案の洪水と疲れ**。精度が 8 割を切ると採否の作業そのものが止まる (Wikipedia の経験)。上限を守り、足りないくらいで始める。
12. **未解決**: (a) 種類をまたぐ対の得点の校正 (メール ↔ スライドと概念 ↔ 概念を同じ物差しにできるか)、(b) 超辺への自動の提案 (対から集合へまとめる規則は、連鎖を禁じるかぎり所有者の操作に頼る)、(c) 式・図・コードのノードの照合 (本文が短く、埋め込みが効きにくい)、(d) 日英をまたぐ BM25 の代わり、(e) ローカルの LLM での判定の精度 (クラウドとの差は実測が要る)。

## 6. 参考文献

### 確かめたもの (取得したページで内容を確認)

- Raad, Pernelle, Saïs, Beek, van Harmelen. The sameAs Problem: A Survey on Identity Management in the Web of Data. 2019. https://arxiv.org/abs/1907.10528 (本文 https://arxiv.org/html/1907.10528v1)
- Halpin, Hayes, Herman. When owl:sameAs isn't the Same. W3C の講演 2010. https://www.w3.org/2010/Talks/0626-RDFN-IH/
- SKOS Reference. W3C 2009. https://www.w3.org/TR/skos-reference/
- SSSOM. https://mapping-commons.github.io/sssom/dev/
- Web Annotation Data Model. W3C Recommendation 2017. https://www.w3.org/TR/annotation-model/
- Hypothesis. Fuzzy Anchoring. https://web.hypothes.is/blog/fuzzy-anchoring/
- PROV-O. W3C. https://www.w3.org/TR/prov-o/
- CiTO (SPAR)。https://sparontologies.github.io/cito/current/cito.html
- Nanopublication Guidelines. https://nanopub.net/guidelines/working_draft/
- Chan, Akamatsu, Vargas, Kawerau, Gartner. Steps Towards an Infrastructure for Scholarly Synthesis. 2024. https://arxiv.org/abs/2407.20666 (本文 https://arxiv.org/html/2407.20666v2)
- Issue-based information system (Wikipedia)。https://en.wikipedia.org/wiki/Issue-based_information_system
- Introduction to the Zettelkasten Method. https://zettelkasten.de/introduction/
- Obsidian Help: Internal links. https://obsidian.md/help/links
- Wikidata: inverse property (P1696)。https://www.wikidata.org/wiki/Property:P1696
- Record linkage (Wikipedia、Fellegi–Sunter の解説)。https://en.wikipedia.org/wiki/Record_linkage
- Papadakis, Skoutas, Thanos, Palpanas. A Survey of Blocking and Filtering Techniques for Entity Resolution. 2019. https://arxiv.org/abs/1905.06167
- Wang ほか. Match, Compare, or Select? An Investigation of LLMs for Entity Matching. COLING 2025. https://arxiv.org/abs/2405.16884
- Li ほか. On Leveraging LLMs for Enhancing Entity Resolution: A Cost-efficient Approach. 2024. https://arxiv.org/abs/2401.03426
- Steiner, Bizer. Labeling Training Data for Entity Matching Using LLMs. 2026. https://arxiv.org/abs/2606.28823
- Karapiperis ほか. ALER: An Active Learning Hybrid System for Efficient Entity Resolution. 2026. https://arxiv.org/abs/2601.20664
- Babaei Giglou ほか. LLMs4OM. 2024. https://arxiv.org/abs/2404.10317
- Jiang ほか. Unlocking the Power of LLMs for Entity Alignment (ChatEA)。2024. https://arxiv.org/abs/2402.15048
- Cohan, Ammar, van Zuylen, Cady. Structural Scaffolds for Citation Intent Classification (SciCite)。NAACL 2019. https://arxiv.org/abs/1904.01608
- Semantic Scholar FAQ (citation intent、Highly Influential Citations)。https://www.semanticscholar.org/faq
- Luu ほか. Explaining Relationships Between Scientific Documents. ACL 2021. https://arxiv.org/abs/2002.00317
- Forer, Hope. Inferring Scientific Cross-Document Coreference and Hierarchy with Definition-Augmented Relational Reasoning. TACL. https://arxiv.org/abs/2409.15113
- Caciularu ほか. CDLM: Cross-Document Language Modeling. EMNLP Findings 2021. https://arxiv.org/abs/2101.00406
- Ding ほか. A Rationale-centric Counterfactual Data Augmentation Method for Cross-Document Event Coreference Resolution. NAACL 2024. https://arxiv.org/abs/2404.01921
- Goyal ほか. Public Profile Matters (Profiler + DAVINCI)。2026. https://arxiv.org/abs/2603.17361
- Basseri ほか. Local Citation Recommendation Without Graph Signals (LCRC)。2026. https://arxiv.org/abs/2610.15832
- Pandit ほか. The Evolution of Reranking Models in Information Retrieval. 2025. https://arxiv.org/abs/2512.16236
- Gerlach ほか. A Multilingual Entity Linking System for Wikipedia with a Machine-in-the-Loop Approach. 2021. https://arxiv.org/abs/2105.15110
- Wikimedia Research: Link recommendation model for add-a-link structured task. https://meta.wikimedia.org/wiki/Research:Link_recommendation_model_for_add-a-link_structured_task
- Xu ほか. A-MEM: Agentic Memory for LLM Agents. NeurIPS 2025. https://arxiv.org/abs/2502.12110
- Nielsen, Hansen. Hubness Reduction Improves Sentence-BERT Semantic Spaces. NLDL 2024. https://arxiv.org/abs/2311.18364
- Bogolin ほか. Cross Modal Retrieval with Querybank Normalisation. CVPR 2022. https://arxiv.org/abs/2112.12777
- BAAI/bge-reranker-v2-m3. https://huggingface.co/BAAI/bge-reranker-v2-m3
- mailgun/talon. https://github.com/mailgun/talon

### 検索結果の抜粋だけで確かめたもの (本文は読んでいない)

- 引用推薦のサーベイ (2010〜2025 を対象)。https://link.springer.com/article/10.1007/s42979-026-04848-2
- HAtten (2 段構えの LCR)、SymTax (prefetcher・enricher・reranker の 3 段、2024)。名前と概要だけ。URL は得ていない
- Koloveas ほか. Can LLMs Predict Citation Intent? 2025. https://arxiv.org/html/2502.14561v3
- CitePrompt. 2023. https://arxiv.org/pdf/2304.12730 。CiteFusion (Scientometrics 2025) は数字だけ
- No Stupid Questions: An Analysis of Question Query Generation for Citation Recommendation. https://arxiv.org/pdf/2506.08196 (題名だけ)
- Cattan ほか. SciCo: Hierarchical Cross-Document Coreference for Scientific Concepts. 2021. https://arxiv.org/pdf/2104.08809
- Min ほか. LLM と小さいモデルの協調による event coreference. 2024. https://www.arxiv.org/pdf/2406.02148
- LegalCore. 2025. https://arxiv.org/html/2502.12509v2
- Qiang, Wang, Taylor. Agent-OM. PVLDB 2024. https://arxiv.org/pdf/2312.00326
- Raad ほか. Detecting Erroneous Identity Links on the Web Using Network Metrics. ISWC 2018. https://rd.springer.com/chapter/10.1007/978-3-030-00671-6_23
- Isaac による closeMatch の説明 (public-lod 2009)。https://lists.w3.org/Archives/Public/public-lod/2009Jul/0240.html
- Shotton. CiTO, the Citation Typing Ontology. 2010. https://pmc.ncbi.nlm.nih.gov/articles/PMC2903725
- SemRel2024。https://arxiv.org/pdf/2402.08638 、SemEval-2024 Task 1。https://arxiv.org/pdf/2403.18933
- hubness 低減の比較。https://link.springer.com/10.1007/s10115-018-1205-y 、NeighborRetr。https://arxiv.org/html/2503.10526v1 、Dinu ほか (zero-shot と hubness)。https://arxiv.org/pdf/1412.6568
- The Battleship Approach to the Low Resource Entity Matching Problem. https://arxiv.org/pdf/2311.15685
- メールと作業: https://ijcai.org/proceedings/2005/316 、https://cacm.acm.org/research/email-in-personal-information-management 、https://cdn.aaai.org/Workshops/2008/WS-08-04/WS08-04-011.pdf
- Xanadu: https://xanadu.com/xuvision.html 、https://gwern.net/xanadu
- add-a-link の実験の分析 (2021 年 12 月)。https://www.mediawiki.org/wiki/Growth/Personalized_first_day/Structured_tasks/Add_a_link/Experiment_analysis,_December_2021 、モデルカード https://meta.wikimedia.org/wiki/Machine_learning_models/Proposed/add-a-link_model
- Discourse Graphs の解説。https://protocol.ai/blog/discourse-graph-qa/

### 記憶だけ (今回は確かめていない)

- Fellegi, Sunter. A Theory for Record Linkage. JASA 1969 (原論文)
- Milne, Witten. Learning to Link with Wikipedia. 2008 (リンク確率の閾値の出どころ。Wikimedia のページが引用)
- Wu ほか. BLINK (bi-encoder + cross-encoder の entity linking)。2020 / Nogueira, Cho. Passage Re-ranking with BERT. 2019
- Cormack ほか. Reciprocal Rank Fusion. 2009
- Radovanović ほか. Hubs in Space. JMLR 2010 / Conneau ほか. CSLS (Word Translation Without Parallel Data)。2018 / local scaling、mutual proximity の原論文
- Budanitsky, Hirst. 語の類似と関連の区別。2006
- Jurgens ほか. ACL-ARC の 6 分類。2018 / Teufel ほか. citation function の分類。2006 / Valenzuela ほか. Identifying Meaningful Citations. 2015
- Carvalho, Cohen. Learning to Extract Signature and Reply Lines from Email. 2004 / Bellotti ほか. Taskmaster. 2003 / Dumais ほか. Stuff I've Seen. 2003
- Sarawagi, Bhamidipaty. Interactive Deduplication using Active Learning. 2002
- Roam Research の block 参照 `((uid))` とバックリンクの挙動
- Kuhn, Dumontier. Trusty URIs. 2014 (nanopublication の指針が言及)
- Morris ほか. Text Embeddings Reveal (Almost) As Much As Text. 2023 (埋め込みからの本文の復元)
- Shaar ほか. 既に検証済みの主張との照合 (claim matching)。2020 — 主張・論証の対応付けの研究は今回の検索では確かめられなかった
