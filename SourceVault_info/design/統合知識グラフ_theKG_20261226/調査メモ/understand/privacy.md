# 調査メモ: PrivacyLevel・AccessLevel・暗号化・公開の関所 (the KG の仕様のための現状の実装)

- 調査日: 2026-12-26。読み取りだけ (カーネルは起動していない。所有者の実データ = udb・LOCALAPPDATA/SourceVault・APPDATA/Wolfram の中身は読んでいない)。
- 対象の正本 (MyPackages 直下): `NBAccess.wl` (15,465 行)・`NBAccess_policylint.wl`・`SourceVault_privacy.wl` (1,322 行、全文)・`SourceVault_atrest.wl` (2,818 行)・`SourceVault_nbenc.wl` (5,201 行)・`SourceVault_nbindex.wl` (1,207 行)・`SourceVault_ownerkey.wl` (904 行)・`SourceVault_taint.wl` (206 行、全文)・`SourceVault_core.wl` (1,834 行)・`SourceVault_searchindex.wl`・`SourceVault_anonymize.wl` (usage だけ)・`SourceVault_mcp.wl`・`SourceVault_knowledgegraph.wl`・`SourceVault_crosslink.wl`・`claudecode.wl` の要所。
- 設計文書: `SourceVault_info/design/LLM防御サーベイとリスク評価_20261108/` の文書 13 (8 章・14 章)・文書 16 (要旨・4〜6 章・11.4・11.40〜11.47)、`SourceVault_info/design/sourcevault_notebook_atrest_encryption_spec_v0_2.md` (0.95 方策、0〜1 章・3.6〜3.11)、`SourceVault_info/privacy/privacy_reviewed.m`、`test codes/SourceVault_privacy_gate.wls`。
- 書き方: 「file:line」は正本の行。文書 16 は「文16:行」、文書 13 は「文13:行」と略す。確かめていないものは「未確認」と書く。「解釈」と書いた所は、コードに無く、私が既存の決まりから引いた案。

**課題文の前提の訂正 (先に)**: release policy (`SourceVaultRegisterReleaseContext`・`SourceVaultEvaluateReleasePolicy`) は `SourceVault_core.wl` には無い。core を `ReleasePolicy|ReleaseContext|ReleaseGate|CloudPublishable|"MaxPrivacyLevel"|AccessLevel` で Grep して 0 件。定義は `SourceVault_searchindex.wl:359` と `:429`。

---

## 1. 概要

この領域は「見せてよいか・送ってよいか・平文で置いてよいか」を 1 つの数 PrivacyLevel (PL、0.0〜1.0。大きいほど厳しい) で運び、相手ごとの上限 AccessLevel (AL) と比べて決める仕組みである。基本の向きは **PL ≤ AL なら見せる** (`NBAccess.wl:2427-2430` `NBIsAccessible`)。軸は 3 本あり、互いに独立している。

| 軸 | 何を決めるか | 主な境 | 実装 |
|---|---|---|---|
| 送り出し (release) | LLM・Web・MCP に渡してよいか | 0.5 (クラウド)・0.25 (kimi/zai・遠隔のローカル LLM)・0.49 (MCP・ファイル・索引) | `NBAccess.wl` の provider 表、`claudecode.wl:5971`、`SourceVault_mcp.wl:716-719`、`SourceVault_searchindex.wl:429` |
| 表示の印 (mark) | ノートブックで赤枠・バッジを付けるか | 0.5 (`$SourceVaultPrivacyMarkThreshold`) | `SourceVault_privacy.wl:204-205` |
| 保管 (at-rest) | 平文で置けるか・どの鍵で暗号化するか | 0.95 (セキュリティキーの段)、保管先の AL (既定 0.5) | `SourceVault_atrest.wl:244`、`SourceVault_nbenc.wl:355` |

「3 段目 (平文で置ける) は、公開してよいという意味ではない」(文13:370-385)。「復号とモデルへの提供は別の判定」(文13:327-343)。0.95 方策も、at-rest の閾値は release gate やマーク閾値と独立の軸だと明記している (`sourcevault_notebook_atrest_encryption_spec_v0_2.md:51`)。

仕組みは 5 層に分かれる。

1. **NBAccess**: セル・ノート・ファイルの PL の判定、送り先の上限、LLM に渡す文脈の作成と実行結果の伏せ字、承認ヘッド、機密ヘッド表、policy lint。
2. **SourceVault_privacy**: 評価スコープの透かし (読んだデータの最大 PL を評価セルに記録)、正準 exit、privacy 契約の登録簿、監査、適合テスト。
3. **SourceVault_atrest / ownerkey / nbenc**: 保存時の暗号化 (分類 → 鍵の組 → 段)、読むときの問い合わせ、ノートブックのセルの置物。
4. **SourceVault_nbindex**: アクセスレベル別の索引 (I0 平文・I3 暗号化)。
5. **release policy (searchindex)・MCP の projection・webguard・anonymize・taint**: 検索結果と外向きの関所、匿名化 (declassify)、信頼の伝播。

the KG にとっての要点は 3 つ。(a) ノード・辺・要約・索引の行はすべて PL を持ち、派生物は入力の最大値を引き継ぐ。(b) 引ける段は「呼び出した評価が尋ねられるか」で決まり、補助 View の Dynamic・タスク・MCP は平文の段しか引けない。(c) 新しい公開関数は、privacy 契約・機密ヘッド・承認ヘッド・レビュー済み台帳・lint の 5 つを通さないとコミットの関所で落ちる。

---

## 2. データモデル

### 2.1 PL の数値と意味 (現行の決まり)

| PL | 意味 | 根拠 |
|---|---|---|
| 0.0 | 確かめずに Web に出してよい (公開) | 文16:5085-5120 (パレットの「公開」) |
| 0.1 | どの LLM にも渡せるが、無条件の公開は不可 (「要確認」) | 同上 |
| 0.25 | kimi・zai の上限。localhost でも信用したサブネットでもないローカル LLM の天井 (`$NBRemoteLocalLLMAccessCeiling`) | `NBAccess.wl:1811-1824`、`:7061-7078` |
| 0.26 | Claude・GPT まで渡す (「制限」)。kimi・GLM には渡さない | 文16:5085-5120 |
| 0.3 | 置物セルのスキーマの 1 行 (`$NBEncryptedCellSchemaPrivacyLevel`、所有者の決定 D6) | `NBAccess.wl:335-405`、`SourceVault_nbindex.wl:360` |
| 0.35 | KB の release context `kb-public` (Sink CloudLLM) の上限 | `SourceVault_kb.wl:263-265` |
| 0.4 | クラウド公開可と宣言したノート (`CloudPublishable -> True`) | `NBAccess.wl:7664-7709`、`SourceVault_nbindex.wl:249-252` |
| 0.49 | MCP・ファイル・索引・要約がクラウドに出す上限 (「< 0.5 だけ送る」の側) | `SourceVault_mcp.wl:716-719`・`:768-773`、`NBAccess.wl:7807-7818` |
| 0.5 | クラウド LLM の上限 (セルは ≤ 0.5 で送る)。宣言なしのノート。平文で置ける上限 (Dropbox・既定)。マーク閾値 | `NBAccess.wl:30-33`、`claudecode.wl:5971-5972`、`SourceVault_nbenc.wl:4530`、`SourceVault_privacy.wl:204-205` |
| 0.6 | ローカル LLM だけ・段 2 (OS の鍵) で暗号化 (「ローカル」) | 文16:5085-5120 |
| 0.75 | 機密に依存した出力 (`dependent`) | `NBAccess.wl:2388-2407`、文16:4834-4901 |
| 0.8 | `$NBRoutingThresholds` の "Private" | `NBAccess.wl:1098-1103` |
| 0.85 | 判定不能のときの既定 (fail-closed)。既定のオブジェクト。私的ストア mail / notebook / eagle / oops / llmlog。mining の記録の既定。`kb-local` の上限 | `SourceVault_privacy.wl:206-207`・`:993-1047`、`SourceVault_core.wl:185-187`、`SourceVault_mining.wl:563`・`:720`、`SourceVault_kb.wl:268-270` |
| 0.9 | 分類 derived (AnnotationContent・DerivedArtifact など) | `SourceVault_atrest.wl:167-189` |
| 0.94 | LocalState (この PC だけ) の AL | `SourceVault_atrest.wl:254-266` |
| 0.95 | 段 1 (セキュリティキー) の境。ちょうどは暗号化する側。索引 I3 を引ける境 | `SourceVault_atrest.wl:244`、`SourceVault_nbindex.wl:98`・`:764` |
| 0.98 | 成績・名簿・提出物・仮名の対応表の分類 | `SourceVault_atrest.wl:167-189` |
| 1.0 | Private と宣言したノート・未分類・無いファイル・機密変数を参照するセル・名簿と成績 | `NBAccess.wl:2388-2407`・`:7664-7709`、`SourceVault_atrest.wl:230-242` |

**0.5 ちょうどの向きが場所で逆** (文16:4940-4960、所有者の決定「変えない」): セル (`NBIsAccessible`・`NBGetContext`・`NBMakeContextPacket`・`NBModelCanHandleAccessLevel`・`ClaudeQuerySync`) は「PL ≤ 上限なら送る」。ファイル・索引 (`NBPrivacyLevelToRoutes` `NBAccess.wl:7807-7818`)・要約・MCP は「PL < 0.5 だけ送る」。

### 2.2 AccessLevel は 3 種類ある (名前は同じ)

1. **送り先の上限** `$iProviderMaxAccessLevel` (`NBAccess.wl:1811-1824`): claudecode 0.5・anthropic 0.5・openai 0.5・zai 0.25・kimi 0.25・lmstudio 1.0・freetoken 1.0・llamacpp 1.0。未登録は 0.5 (`NBGetProviderMaxAccessLevel` `:6940-6941`)。codex・chatgptcodex は 0.5 (`:13737-13741`)。ローカル LLM は接続先で下がる (`NBLocalLLMEffectiveMaxAccessLevel` `:7061-7078`)。
2. **保管先の AL** `iATStores[]` (`SourceVault_atrest.wl:254-266`): PrivateVault 0.5・WebReports 0.5・LocalState 0.94。表に無い場所は `SourceVaultAtRestStoreOf` が `"Store" -> "Unknown"`, `"AccessLevel" -> 0` を返す (`:268-275`)。ノートブックの側は別の関数 `iNBEStoreLevel` (`SourceVault_nbenc.wl:4522-4530`) で、表に無い On Work・Off Work・Dropbox・ほかの場所・保存していないノートをすべて 0.5 とする (文16:5122-5147)。「見られる相手の最小」という意味 (文13:370-385)。
3. **呼び出しの AccessLevel** (オプション・引数): `$NBPrivacySpec` 既定 `<|"AccessLevel" -> 0.5|>` (`NBAccess.wl:30-33`)、`SourceVaultNBIndexCells`・`SourceVaultNotebookSearch`・`SourceVaultNotebookSearchView` の `"AccessLevel" -> 0.5` (`SourceVault_nbindex.wl:387`・`:752`・`:1153`)、`NBOnWorkTasks` の射影 (2.6 節)、MCP の `filters.accessLevelMax` (`SourceVault_mcp.wl:1191-1193`)。

**名前の罠**: mining の記録 (TagAssertion・関係・スコア) は `"PrivacyLevel"` でなく `"AccessLevel"` (既定 0.85) という項目を持つ (`SourceVault_mining.wl:39`・`:563`・`:720`。`PrivacyLevel` の語は mining.wl に 0 行)。「読むのに要る段」の意味で PL と同じ向きに見えるが、判定の実装は未確認。

### 2.3 保管の段 (Tier) と鍵の組

```
SourceVaultAtRestTier[pl, al] := Which[pl >= 0.95, 1, pl <= al, 3, True, 2]     (SourceVault_atrest.wl:244)
iNBETier[pl, al]              := Which[N[pl] >= 0.95, 1, N[pl] <= N[al] + 10^-9, 3, True, 2]   (SourceVault_nbenc.wl:355)
```

| 段 | 条件 | 鍵 | 形式 |
|---|---|---|---|
| 1 | PL ≥ 0.95 | セキュリティキー (YubiKey の PRF)。書くのは公開鍵だけで済む | SVEF v2 |
| 2 | AL < PL < 0.95 | OS の鍵 (SystemCredential / DPAPI)。同じ Windows 利用者のプロセスは読める | SVEF v1 |
| 3 | PL ≤ AL | なし (平文 + 印) | — |

- 鍵の組 `$SourceVaultKeyGroups` (`SourceVault_atrest.wl:159-165`・`:197-204`): grades・pseudonym・submissions・roster (段 1)、derived (段 2)、`nbcell` (段 1、PRFOnly、Inline)、`nbindex` (段 1、PRFOnly、Inline)、`nbcell2` (段 2、Inline)。
- 分類の表 `$SourceVaultClassPrivacyRegistry` (`:167-189`): 分類 → `<|"PL","Provenance"->"Declared","KeyGroup","Category","DecidedAt","DecidedBy"|>`。表に無い分類は PL 1.0・Unknown・段 1 (`SourceVaultAtRestClassInfo` `:230-242`)。
- 暗号化しない分類 `$SourceVaultAtRestExemptClasses` (`:218-228`、卒論関連 3 分類)。「決めたのは保存時の暗号化だけ。レコードの PrivacyLevel は取り込みの側が別に持つ」(`:216`)。
- 強制する組 `iATEnforcedGroups[]` (`:281-295`): 台帳の EnforcedGroups ∪ `$SourceVaultAtRestEnforce`。台帳が検証できないときは全組を強制。
- 鍵の階層と登録簿は `SourceVault_ownerkey.wl:18-33` (ownerkeys.json は追記だけの記録の列、pin.json は機ごと)。所有者 ticket の署名は補助 `svfido.exe` が Windows の窓で行い、検証は WL だけで行う (`:14-16`)。

### 2.4 セル・ノート・ファイルの PL

- セル `iCellPrivacyLevelOfCell` (`NBAccess.wl:2388-2407`): ノートが Private 宣言 (`{TaggingRules,"SourceVault","CloudPublishable"} === False`) なら 1.0 → 数値タグ `{"claudecode","privacyLevel"}` → `confidential === False` 0.0 / `dependent` 0.75 / `confidential === True` 1.0 / 機密変数を参照 1.0 / 他 0.0。
- ノート `NBNotebookRequiredAccessLevel` (`:7124-7126`、Private なら 1.0)、宣言の読み書きは `NBGetCloudPublishable` (`:13342`)・`NBSetCloudPublishable` (`:13352`)・`NBSetNotebookPrivate` (`:2365-2383`)。
- ファイル `iNBFileSpecBaseCore` (`:7664-7709`): 無いファイルは 1.0、.nb は宣言 True → 0.4、False → 1.0。`NBFileSpec` (`:7781-7788`) は `<0.5 = クラウド可、>=0.5 = ローカルのみ、{0.5,1.0} = 混在`。`NBFileHeaderPeek` (usage `:1693-1709`) は公開宣言 0、Private か機密ヘッダ 1、他はフォルダで決め (`$packageDirectory` と `$ClaudeAccessibleDirs` は 0.5、他は 1)、アクセスレベル超は `"Status" -> "AccessDenied"`。
- PL の出どころ `plOrigin`: Declared (所有者が宣言) / Derived (評価の出力) / Evaluation / Unknown (`NBCellExprPLOrigin` usage `NBAccess.wl:335-405`、文13:345-368 の表)。

### 2.5 置物セル (暗号化したセル) のスキーマ

`SourceVault_nbenc.wl:42-59` (文16:221-250 と同じ)。

```
Cell[BoxData[TemplateBox[{uuid, 見出し, 表示の手がかり}, "SourceVaultEncryptedCell", DisplayFunction -> …]], 元のスタイル,
  CellTags -> {"SourceVaultEncrypted"}, Editable -> False,
  TaggingRules -> <|"claudecode" -> <|"privacyLevel", "confidential" -> True, "plOrigin"|>,
     "SourceVault" -> <|"NBEnc" -> <|"SchemaVersion","CellUUID","KeyGroup","KeyVersion","KeyFingerprint","PrivacyLevel","PLOrigin",
        "OriginalStyle","Schema","Label","CreatedAt","ModifiedAt","PayloadDigest","Payload"|>|>|>]
```

- `Schema` は平文で残す: Kind / Dimensions / Columns / Symbols / ByteCount (文16:252-266)。PL は 0.3。
- 論理パスは `nbcell/<CellUUID>` で、ファイルの場所に結ばない (名前の変更・複製・貼り付けで読めなくならない、`:55-56`)。**the KG がセルを指すノードの ID に CellUUID を使える**。
- 平文の側 (TaggingRules) は MAC の外。「平文の側は、判定を厳しくする向きにだけ信じる」(`:57-58`)。
- 保留の置物 (`"State" -> "Pending"`、暗号文なし、`:61-70`) がある。評価の出力 (Derived) だけ。
- LLM に見せるのは 1 行だけ (`NBEncryptedCellLine` `NBAccess.wl:3712-3729`、`NBCellExprToText` `:2443-2444`)。
- 対象 (文16:209-219): Declared か Derived で PL ≥ 0.95。入力セルは既定で暗号化しない。構造を担うセル (メタデータ・ヘッダ・見出し・todo) は暗号化しない (`NBCellExprStructuralRole`)。

### 2.6 索引の段と行のスキーマ

`SourceVault_nbindex.wl:8-32`、文16:385-457・894-1043。

| 段 | 中身 | 置き場 | 鍵 | 引ける評価 |
|---|---|---|---|---|
| I0 スキーマ | 置物セルの場所 (ノートのパス・CellUUID)・PL・種類・列名・代入する記号・ラベル | この機の `LocalState/nbindex/i0.json` (同期しない。作り直せる派生データ) | なし (平文) | どれでも (行の PL ≤ AccessLevel の行だけ) |
| I1 安全な要約 | declassify を通した要約 (任意)、PL 0.4〜0.5 | 文書の仕様のみ | — | **実装は未確認** (nbindex.wl の冒頭は「この版が持つのは 2 つ」`:8`) |
| I2 OS の鍵の段 | — | — | — | **未実装** (文16:385-457 の「後の段」) |
| I3 セキュリティキー | 段 1・段 2 のセルの文 (氏名・学籍番号・点数を含む) | `PrivateVault/nbindex/shards/<CellUUID>-<暗号文のハッシュの先頭>.sve`、`segments/seg-<時刻>-<乱数>.sve` と `.json` | 鍵の組 nbindex の公開鍵 (SVEF v2) | AccessLevel ≥ 0.95 かつ尋ねられる評価 (FE のセルの評価・`Method -> "Queued"` の Button) |

- 行の PL: `iNBXRowPL[row] := Max[iNBXSchemaPL[], iNBXRowNotebookPL[row]]` (`:363`)。ノートの PL は `iNBXNotebookPL` (`:249-252`): 公開可 0.4 / 宣言なし 0.5 / Private 1.0 / 確かめられない 1.0。「機密セルが 1 つでもあるとノート全体が 1.0」の決まりは使わない (`:247`)。
- I0 の公開の行 `iNBXPublicRow` (`:374-380`): `<|"Tier"->"I0","Notebook","NotebookKey","CellUUID","PrivacyLevel","CellPrivacyLevel","PLOrigin","Style","Line","Label","Schema","KeyVersion","ModifiedAt","Indexed"|>`。
- 検索の戻り値 `SourceVaultNotebookSearch` (`:753-820`): `<|"Status","AccessLevel","Tiers"->{"I0"}|{"I0","I3"},"Results","Counts"-><|"I0","I3"|>,"PrivacyLevel","Secure"-><|"Status"->"Searched"|"NotRequested"|"EmptyQuery"|"Locked"|"Declined"|"NotReady"|"Failed","EncryptedCells","Hint",…|>|>`。上の段を引けなくても Failure にせず、I0 の結果と理由・次の手を返す (`:764-781`)。
- I3 の行 (`:790-796`): `<|"Tier"->"I3","Notebook","NotebookKey","CellUUID","PrivacyLevel","Hits","Snippet","Line","Label","Style","Truncated"|>`。行の PL = `Max[断片の PL (無ければ 1.0), ノートの PL]`、AccessLevel を超える当たりは返さず数だけ `"AboveAccessLevel"` に出す (`:790-791`・`:813`)。
- 復号した索引は、開いた評価の中だけ・使わない 60 秒・最長 10 分 (`$iNBXCaps` `:99`)。
- 作業ノートの側の射影の前例: `NBOnWorkTasks` (usage `NBAccess.wl:1722-1743`) は AccessLevel で項目を落とす — 0.5 で Due/State/FileDigest/ModificationDate など、0.7 で Title/Keywords/TaskId/Effort/DependsOn、1.0 で Path と MailRecordId。**同じノードを段ごとに項目を減らして出す実例**。

### 2.7 privacy 契約・私的ストア・probe

- 私的ストア: `SourceVaultDeclarePrivacySource[name, <|"Level","Readers","Description"|>]` (`SourceVault_privacy.wl:657-663`)。既定は mail (`:993`)・notebook (`:1003`)・eagle (`:1008`)・oops (`:1027`)・llmlog (`:1034`)、すべて Level 0.85。ほかに issues (`SourceVault_issues.wl:5007`)。直下の `SourceVault*.wl` で `SourceVaultDeclarePrivacySource[` の呼び出しはこの 6 つだけ (grep)。
- 契約: `SourceVaultRegisterPrivacyContract[sym, <|"Class"->"Private"|"Public"|"Internal", "Level", "Exit"->"View"|"Result"|"Head"|"None", "Sources", "Module", "NoDataFlow", "Note"|>]` (`:667-689`)。Public / Internal は `"NoDataFlow"` に理由の文が要る。
- probe: `SourceVaultRegisterPrivacyProbe[sym, <|"Setup"->Function[level,_], "Call"->Function[setupResult,_], "Teardown", "Levels"->{0.0,1.0}|>]` (usage `:180-185`、定義 `:932-933`)。
- レビュー済み台帳 `SourceVault_info/privacy/privacy_reviewed.m`: `<|"SourceVault_xxx.wl" -> {"公開シンボル名"..}, …|>` の 1 つの連想 (1,443 行、モジュールの鍵 65 個)。

### 2.8 release context (検索の関所)

`SourceVaultRegisterReleaseContext[name, spec]` (`SourceVault_searchindex.wl:359-370`): 必須 `"MaxPrivacyLevel"` (_Real)。安全側の既定 `"RequiredTags"->{}`, `"DenyTags"->{}`, `"RequireCitation"->True`, `"AllowAnswerGeneration"->False`, `"AllowRawPageImage"->False`, `"AllowDownloadOriginal"->False`。永続化は `PrivateVault/config/searchindex-profiles.wxf` (`:54-56`)。

登録済みの例: `kb-public` 0.35 (Sink CloudLLM)・`kb-local` 0.85 (LocalOnly) (`SourceVault_kb.wl:263-270`)、`oops-corpus` 1.0・`oops-corpus-cloud` 1.0 + DenyTags `{"NoCloudLLM","NoPublicExport","PrivateML"}` (`SourceVault_oopsseed.wl:1432-1435`、`SourceVault_knowledgehome.wl:179-182`)、`mailstruct-local` 1.0・`mailstruct-cloud` 1.0 + DenyTags `{…,"ThirdPartyContent"}` (`SourceVault_mailstructure.wl:379-383`)。**メールと oops は PL の数でなくタグでクラウド可否を分けている** (上限は 1.0 のまま)。

### 2.9 Principal (だれの評価か)

`$SourceVaultPrincipal` (`SourceVault_core.wl:79-96`): OwnerFE / OwnerCode / Service / Model / MCP。Block で束縛するのは 5 か所だけ、未束縛は Model (fail-closed)。`SourceVaultPrincipal[]` (`:98-103`)・`SourceVaultPrincipalOwnerQ[]` (`:105-106`)。

### 2.10 taint の辺 (信頼の伝播)

`SourceVault_taint.wl:64-67`。内容を運ぶ辺 `$svTaintCarry` = DerivedFrom / Contains / ExtractedFrom / SummarizedFrom / QuotedFrom / AttachmentOf だけが伝播し、参照の辺 (Cites / RelatedTo / SameTopic / OwnerReviewed) は伝播しない。辺のスキーマは `<|"EdgeKind","CarriesContent","ContributingSpanRefs","FromRef","ToRef"|>` (`:109-129`)、伝播の記録は `"ObjectClass" -> "SourceVaultPropagationEdge"` (`:140-158`)。下げるのは `SourceVaultTaintDeclassify` (Owner の明示確認か決定的 sanitizer だけ、`:160-172`)。**これは SafetyState (active/unknown/warning/quarantined) の伝播で、PL の伝播そのものではない**。

### 2.11 いまある KG 層の PL (`SourceVault_knowledgegraph.wl`)

- KG とノードが `"PrivacyLevel"` を持つ。既定 0.0 (公開論文) (`:38`・`:425-431`)。**辺に PL の項目は無い** (PrivacyLevel の出現 24 行はグラフとノードだけ。辺の定義の詳細は別の領域の調査に委ねる)。
- `iKGPL[kg] := Max[グラフの PL, 全ノードの PL]` (`:279-280`)。子ノードは親との Max (`:670`)。
- 出口は `iKGResult[x, pl]` = `SourceVaultPrivateResult` (`:283-284`)。「KG を返す変換は PL を KG の中に入れて運ぶ。PL を持たない形 (Dataset・Graphics・Graph・JSON・outline・プロンプト文) にするところで正準 exit に記録する」(`:273-278`)。
- 出すときの上限 `"ReleaseCeiling" -> 0.5` (`:1417`)、`> ceiling` のノードは withheld (`:1424`・`:1621`)、表示の条件は `<= 0.5` (`:1166`)。**セルと同じ「≤ 0.5 を出す」側**。
- 別の DB を混ぜるとき: `SourceVaultKGSuggestPastSlides` は `Max[iKGPL[kg], 提案したデッキの KB の PL]`、分からないデッキは 1.0 (`:2512-2520`)。**グラフをまたぐ結果の PL の実例**。

---

## 3. 公開 API (the KG が呼ぶもの・従うもの)

### 3.1 透かしと正準 exit (`SourceVault_privacy.wl`)

| 関数 | 一言 | 行 |
|---|---|---|
| `SourceVaultNotePrivacy[pl]` | 読んだデータの PL を評価スコープに記録 (Max・非降下)。≥ 0.5 で入力セルに印、出力は CellEpilog で印 | `:319-343` |
| `SourceVaultNotePrivacyOf[rows]` | 行の `"PrivacyLevel"` (無ければ `"Derived"->"PrivacyLevel"`) の最大を記録。数値が無ければ 0.85、空は 0.0 | `:348-370` |
| `SourceVaultEvaluationPrivacy[]` | 今の評価スコープの PL | `:292` |
| `SourceVaultWithPrivacyScope[expr]` | 範囲を切って `<|"Value","Privacy"|>` を返す (HoldFirst) | `:296-307` |
| `SourceVaultPrivateResult[expr, pl]` | Core 系の出口。値の形は変えず透かしだけ | `:605-608` |
| `SourceVaultPrivateView[expr, pl]` | View 系の出口。閾値以上なら赤枠 + PL バッジ (`SourceVaultPrivate` ヘッド)。冪等 | `:634-644` |
| `SourceVaultPrivacyUnwrap` / `SourceVaultPrivacyLevelOf` | 包みを外す・PL を読む | `:628-632` |
| `SourceVaultDeclarePrivacySource` / `SourceVaultRegisterPrivacyContract` / `SourceVaultDeclareModulePrivacy` | 登録 | `:657-663`・`:667-689`・`:696-702` |
| `SourceVaultPrivacyAudit["Mode"->"Runtime"|"Source"]` | 監査 | `:799-806` (usage `:152-161`) |
| `SourceVaultPrivacyWriteReview[]` | レビュー済み台帳を書く | `:910-921` |
| `SourceVaultRegisterPrivacyProbe` / `SourceVaultPrivacyConformanceTest[sym|All]` | 適合テスト | `:932-933`・`:963-984` |

### 3.2 NBAccess (判定と LLM の文脈)

| 関数 | 一言 | 行 |
|---|---|---|
| `NBCellPrivacyLevel[nb, idx]` / `NBIsAccessible` | セルの PL、`PL <= AccessLevel` | `:2409-2415`・`:2427-2430` |
| `NBGetCloudPublishable[path]` / `NBSetNotebookPrivate` | ノートの宣言 | `:13342`・`:2365-2383` |
| `NBFileSpec` / `NBPrivacyLevelToRoutes` / `NBFileHeaderPeek` | ファイルの PL と送り先 | `:7781-7788`・`:7807-7818`・usage `:1693-1709` |
| `NBGetProviderMaxAccessLevel` / `NBProviderCanAccess` / `NBLocalLLMEffectiveMaxAccessLevel` / `NBModelCanHandleAccessLevel` | 送り先の上限 | `:6940-6945`・`:7061-7078`・`:7086-7109` |
| `NBMakeContextPacket[nb, accessSpec]` | LLM に渡すセルの束。`PL > AccessLevel` のセルは伏せる (置物は 1 行、機密の Output はスキーマだけ、他は「非表示」) | `:11116-11190` |
| `NBExecuteHeldExpr[heldExpr, accessSpec]` | 提案コードの実行 (OwnerCode で束縛、EvaluationPrivacy を記録) | `:9622` |
| `NBRedactExecutionResult` | 結果を LLM に戻す前の伏せ字。機密変数・Out[n] の参照、`EvaluationPrivacy > AccessLevel` ならスキーマだけ | `:10945-11049` |
| `NBNoteEvaluationPrivacy` | 透かしの合流点 | `:10520-10522` |
| `NBMakeRuntimeAccessSpec` / `NBAuthorize` | runtime の accessSpec・統合の判定 | `:9956`・`:11684` |
| `NBRegisterConfidentialHead[name, level:1.0]` | 機密を生むヘッドの表 (`$NBConfidentialHeads`) | `:6146-6149` |
| `NBRegisterApprovalHeads` / `NBRegisterApprovalSetSymbols` / `NBRegisterTrustedPackageHeads` | 承認の要る頭・代入・信頼するパッケージ | `:5414`・`:5432` |
| `NBMarkCellConfidential[nb, idx, level, "PLOrigin"->…]` / `NBMarkCellDependent` | セルの印 (level > 0.5 で赤背景) | usage `:407-414`・`:444-450` |
| `NBOnWorkTasks` / `NBOnWorkTaskSafeExtract` | 作業ノートの項目をアクセスレベルで射影 (本文は読まない・評価しない) | usage `:1711-1743`、定義 `:15208` |
| `NBAuditPackageSource[files]` | policy lint (構文木) | `NBAccess_policylint.wl:36-52` |

### 3.3 保存時の暗号化と解錠 (`SourceVault_atrest.wl`)

| 関数 | 一言 | 行 |
|---|---|---|
| `SourceVaultAtRestTier[pl, al]` / `SourceVaultAtRestClassInfo` / `SourceVaultAtRestStoreOf[path]` | 段・分類・保管先 | `:244`・`:230-242`・`:268-275` |
| `SourceVaultAtRestShouldEncryptQ` / `SourceVaultAtRestWriteBytes` / `ReadBytes` | ファイルの読み書き | usage `:61-62`・`:81-84` |
| `SourceVaultAtRestEncodeBytes` / `VerifyBytes` / `DecodeBytes` | ByteArray の入口。Purpose は nbcell-read・nbcell-edit・nbindex-search・nbindex-merge・person-lookup・person-lookup-roster | usage `:143-148` |
| `SourceVaultAtRestCanAskQ[]` | 今の評価が解錠を尋ねられるか | usage `:133-134` |
| `SourceVaultAtRestWithReadScope[expr]` | 読み出しの解錠をひと区切りにする | usage `:135-136` |
| `SourceVaultAtRestRefusalMark[]` / `SourceVaultAtRestRefusalsSince[mark]` | 断った読み出しの通し番号と集計 `<|Count, KeyGroups, Categories, Classes, Reasons|>` | `:1154`・`:1156-1161` |
| `SourceVaultAtRestUnlock[]` / `SourceVaultAtRestLock[]` | 全組の解錠 (最長 2 時間・使わない 30 分、FE 専用) と施錠 | `:1194-1238`・`:1240-1252` |

### 3.4 セルの暗号化 (`SourceVault_nbenc.wl`) と索引 (`SourceVault_nbindex.wl`)

| 関数 | 一言 | 行 |
|---|---|---|
| `SourceVaultNBEncPlaceholderQ` / `CellInfo` / `FileCells` / `Schema` | 置物を鍵なしで読む | usage `:108-117` |
| `SourceVaultNBEncUnlock[nb]` / `Lock` / `Status` | ノート単位の解錠 | `:1373`・`:1392-1399` |
| `SourceVaultNBEncDisplay[uuid, hint]` | 表示 (メモリの表を引くだけ) | `:1503-1507` |
| `SourceVaultNBEncDeclare[nb, …]` | 選んだセルをその場で置物に | `:5074-5085` |
| `SourceVaultNBIndexScan` / `NoteNotebook` / `Cells` / `Missing` / `Status` / `SchemaSearch` / `WriteShard` / `Merge` / `Close` | 索引の道具 | usage `:36-65`、`Cells` 定義 `:388` |
| `SourceVaultNotebookSearch[語, "AccessLevel"->L]` | 段をまたぐ検索 | `:753-820` |
| `SourceVaultNotebookSearchView[]` | 検索の View (結果と検索語はメモリだけ) | `:1153-1158` |
| `SourceVaultCoursePersonLookup` | 名簿・成績・セルを 1 回のタッチで引く | usage `:77-86` |

### 3.5 release・MCP・匿名化・その他

| 関数 | 一言 | 行 |
|---|---|---|
| `SourceVaultRegisterReleaseContext` / `SourceVaultEvaluateReleasePolicy[source, ctx]` | `<|"Decision"->"Permit"|"Deny","Why","PolicyDigest","Context"|>` | `SourceVault_searchindex.wl:359`・`:429-470` |
| `SourceVaultEstimateOutputPrivacy[jobSpec]` | LLM 出力の PL = 観測した入力の Max (`"PrivacyInheritancePolicy" -> "MaxObservedInput"`) | `SourceVault_mcp.wl:189-195`・`:901-955` |
| `SourceVaultBindingPrivacyMax[bindings]` | wiring の束縛の PL の Max、判定不能は 0.85 | `SourceVault_wiring.wl:112-114` |
| `SourceVaultConfidentialContextQ[nb]` | 評価文脈が confidential か (4 つの規則) | `SourceVault_wiring.wl:162-171` |
| `SourceVaultAnonymizeUnlistedClassQ` / `SourceVaultAnonymizeFilterUnlisted` | 匿名化成果物は一覧・検索に載せない | `SourceVault_anonymize.wl:192-202` |
| `SourceVaultRequestDeclassification` / `SourceVaultApproveDeclassification` / `SourceVaultAnonymize` | declassify の手続き (承認は FE だけ、TargetLevel は "0.45" か "0.2") | `:132-153`・`:411-419` |
| `SourceVaultAnonymizeComposedPrivacy[spec]` | 集約・結合物の PL (単純 Max では決めない。複数 subject の個別値を含む集約は 1.0) | `:294-297` |
| `SourceVaultAnonymizeExposureGuard[intent]` | 送り出しの累積を見て Permit / RequireOwnerApproval / Deny | `:305-311` |
| `SourceVaultWebGuardDeclareContext` / `SourceVaultWebGuardSessionStage` / `SourceVaultWebGuardConversation` | 関所への文脈 PL の申告、会話の高水位の段 | `SourceVault_webguard.wl:76`・`:218-221`・`:240-244` |
| `SourceVaultOwnerKeyStatus[]` / `SourceVaultOwnerKeyVerifyAssertion` | セキュリティキーの状態・署名の検証 (読むだけ) | `SourceVault_ownerkey.wl:38-51` |
| `SourceVaultRegisterFunctionContract` / `SourceVaultValidateCallExpression` | 関数契約 (引数・オプション・初期化)。privacy 契約とは別物 | `SourceVault_contracts.wl:48-51`・`:89-96` |

---

## 4. いまあるグラフ・リンク・類似度・索引の仕組み (privacy の面から見た現状)

| 仕組み | PL の持ち方 | ふるい方 | 契約・出口 |
|---|---|---|---|
| 発表用 KG (`SourceVault_knowledgegraph.wl`) | グラフとノードに PL (既定 0.0)。辺には無い | `ReleaseCeiling` 0.5 で withheld (`:1424`) | 自モジュールで登録 (`:3166-3205`)、出口 `iKGResult` |
| ノートブックのセルの索引 (`nbindex`) | 行の PL = Max[スキーマ 0.3, ノートの PL] | 引く前に段で分ける (I0 / I3) + 行の PL ≤ AccessLevel | 自モジュールで登録 (`:1165-1203`)、機密ヘッド 1.0 |
| 横断リンク (`SourceVault_crosslink.wl`) | link row に `"PrivacyLevel"` が入るのは summaries provider だけ (`:332`。oops・mailbrowse の行には無い) | AccessLevel のオプションは無い (crosslink.wl で `AccessLevel` 0 行) | 契約は privacy.wl の暫定表 (`SourceVault_privacy.wl:1160-1191`) |
| 全文検索 (`searchindex`) | source の PL・Tags・State | `"ReleaseContext"` 必須 (`:1000-1001`)、引いた後で `SourceVaultEvaluateReleasePolicy` | — |
| KB / Graph-RAG (`kb`) | source の PL | release context `kb-public` 0.35 / `kb-local` 0.85 | 契約 5 行 |
| メールの構造 (`mailstructure`)・oops (`oopsseed`・`knowledgehome`) | PL は 1.0 まで許し、タグ (`NoCloudLLM` ほか) で分ける | release context の DenyTags | privacy.wl の暫定表 |
| mining | 記録に `"AccessLevel"` (既定 0.85)。「importance は AccessLevel / SafetyState / release gate を緩めない (順位だけ)」(`SourceVault_mining.wl:185`・`:244`) | 未確認 | mining.wl の中に契約の登録は 0 行。privacy.wl の暫定表に 3 行 |
| 作業ノートの一覧 (`NBOnWorkTasks`) | 項目ごとに段 (0.5 / 0.7 / 1.0) | 射影 | NBAccess |
| 横断の要約 (`SourceVaultSummaries`、provider `notebookcells` ほか) | 行の `"PrivacyLevel"` | 引いた後で落とす (文16:75-83) | `iSVCatalogPrivateResult` / `iSVCatalogPrivateView` (`SourceVault.wl:4329-4346`) |

文16:75-83 の現状の指摘は今も当てはまる: **「引いた後で結果を PL で落とす」経路がほとんどで、段で索引を分けているのは nbindex だけ**。ノート本文の全文索引は無い。

確かめた事実 (Grep、直下の正本): `SourceVault_crosslink.wl`・`SourceVault_mailbrowse.wl`・`SourceVault_oopsseed.wl`・`SourceVault_kb.wl`・`SourceVault_knowledgehome.wl`・`SourceVault_mining.wl`・`SourceVault_mailstructure.wl`・`SourceVault_searchindex.wl` には、`SourceVaultNotePrivacy`・`SourceVaultPrivateView`・`SourceVaultPrivateResult`・`NBNoteEvaluationPrivacy`・`NBRegisterConfidentialHead` の呼び出しが 0 行。`iSVCatalogPrivateResult` などの共通の補助を使うのは `SourceVault.wl` と `SourceVault_todo.wl` だけ。つまり crosslink は「Private / View」と宣言されている (`SourceVault_privacy.wl:1184`) が、モジュールの中に正準 exit の呼び出しは無い。透かしが付くかは下で呼ぶ関数しだいで、実測 (適合テスト) は未確認。the KG がこれらを部品にするとき、**宣言があることと透かしが付くことを同じに扱えない**。

---

## 5. PL・AL・暗号化の扱い (7 つの問いへの答え)

### 5.1 PL の段の意味と AL との関係

2.1 節の表と 2.2 節のとおり。まとめると次の 4 つの境で動きが変わる。

- **0.5**: クラウド LLM に出せる上限 (セルは 0.5 を含む、ファイル・索引・MCP は含まない)。マークが付く。Dropbox に平文で置ける上限。
- **0.85**: 判定できないものの既定。私的ストアの既定。「0.5 のクラウド閾値を超えるため、明示ダウングレードしない限りクラウド sink へ出ない」(`SourceVault_core.wl:185-187`)。
- **0.95**: セキュリティキーの段。暗号化が義務。索引 I3。LLM に見せるのは置物の 1 行だけ。
- **1.0**: Private 宣言・未分類・名簿と成績。`SourceVaultCoursePersonLookup` は L = 1 でだけ名簿と成績を読む (`SourceVault_nbindex.wl:80-82`)。

所有者がセルに付ける値はパレットの 5 つ (秘匿1 0.95 / ローカル 0.6 / 制限 0.26 / 要確認 0.1 / 公開 0.0、文16:5085-5120)。

### 5.2 アクセスレベル別の索引 (文書 16) の実装と、the KG が従う決まり

実装されているのは I0 と I3 の 2 段 (2.6 節)。the KG の索引・キャッシュ・グラフが従うべき決まりを、コードと文書から拾うと次の 9 つ。

1. **段は「引ける人」で分ける**。アクセスレベル L の検索は L 以下の段を全部引いて合わせる (文16:385-457)。
2. **平文の段に置けるのは、行の PL が 0.5 以下になる項目だけ**。行は端点のパス・名前も出すので、行の PL は「項目の PL」と「入れ物 (ノート) の PL」の高い方 (`SourceVault_nbindex.wl:358-363`)。確かめられないときは 1.0。
3. **平文の段は機ごとの LocalState に置く** (`LocalState/nbindex/i0.json`、同期しない、作り直せる派生データ。文16:926-934)。LocalState の AL は 0.94。
4. **上の段は公開鍵で書き、読むときだけキーを求める**。書く所は平文が手元にあるうちに呼ぶ (`SourceVaultNBIndexWriteShard`、`:18`)。鍵の組は中身 (nbcell) と索引 (nbindex) で分ける (D5)。
5. **MCP・service・Dynamic・既定の Button・裏のタスクは上の段を引けない** (`:22`)。メモリに開いている索引も使えない。
6. **引けなかった段は Failure にせず、理由と数と次の手を返す** (`"Secure"` の `"Status"` と `"Hint"`、`:764-781`)。空の結果を「データが無い」と取り違えさせない。
7. **検索語を記録しない** (氏名でありうる。llmlog・来歴・診断に書かない、`:30`、文16:420-434)。
8. **復号した断片は JSON として読む** (式として評価しない)。ファイル名は決まった形だけ受ける (Dropbox の競合コピーを読まない、`:23-24`)。
9. **blind index は採らない** (文16:445-452)。

### 5.3 派生物 (要約・索引・辺・埋め込み) の PL と、PL の違う 2 ノードを結ぶ辺

コードと文書にある決まり:

- **入力の最大値を引き継ぐ・下げない**。「派生物は値を引き継ぐ。成績の要約は成績として扱う。下げたいときは匿名化の手続き (declassify) を通す」(文13:345-368)。実装は `SourceVaultNotePrivacy` (Max・非降下、`SourceVault_privacy.wl:319-343`)、`SourceVaultEstimateOutputPrivacy` (`SourceVault_mcp.wl:916-919`・`:954`)、`SourceVaultBindingPrivacyMax` (`SourceVault_wiring.wl:112-114`)、`iKGPL` (`SourceVault_knowledgegraph.wl:279-280`)。
- **判定できないものは 0.85** (`SourceVault_privacy.wl:206-207`・`:348-370`)。別の DB の PL が分からないときは 1.0 (`SourceVault_knowledgegraph.wl:2518-2520`)。
- **集約は Max より上がりうる**。複数の subject の個別値を含む集約は 1.0 (`SourceVaultAnonymizeComposedPrivacy`、`SourceVault_anonymize.wl:294-297`)。
- **依存の出力は 0.75、元の PL を `dependentLevel` に残し、暗号化の区分は `Max[0.75, 元の PL]`** (文16:4834-4901)。
- **要約をクラウドで作ってよいのは 0.49 以下のセルだけ** (文16:75-83)。安全な要約の段 (I1) は declassify を通したものだけ。
- **出力の PL と「評価が触れた PL」は別** (D3)。「透かしの数だけでは決めない」(文16:4903-4938)。

**辺の PL**: 辺に PL を持たせて判定する実装は見つからなかった (knowledgegraph.wl の辺に PL の項目は無い、crosslink の行は一部だけ)。以下は既存の決まりからの解釈で、仕様で決める必要がある。

- 辺の行が見せるもの (両端の ID・題名・パス・辺の種類・タグ・要約) で決める。**辺の行の PL = Max[見せる端点の項目の PL, 辺自身のラベル・要約の PL]**。nbindex の「行の PL = Max[スキーマ, ノート]」と同じ考え。
- 片方の端点が上の段のとき、下の段のグラフには辺そのものを置かない (辺があること自体が情報。置物の「ある」は 0.3 で出しているので、**「相手がある」ことだけを出す形 (端点を置物の 1 行にする) は 0.3 の前例がある**)。
- taint の区別を借りる: 内容を運ぶ辺 (SummarizedFrom・ExtractedFrom・QuotedFrom・Contains・DerivedFrom) は相手の PL を継承し、参照の辺 (Cites・RelatedTo・SameTopic) は端点の PL を継承させない (`SourceVault_taint.wl:64-67`)。ただし参照の辺でも、辺の行の PL は上の決まりで決まる。
- ハイパー辺 (ノード集合) の要約は、成員の Max。成員に複数の人の個別値が入れば 1.0 (ComposedPrivacy)。
- 埋め込み・類似度: 埋め込みは元の文から復元されうる派生物なので元の PL を継承する。0.5 を超える文の埋め込みをクラウドで作らない。PL の違う 2 ノードの類似度の値は高い方の PL。**埋め込みに PL を付けて扱う実装は未確認** (この領域のファイルには無い)。

### 5.4 機密 View をノートブックに出すときの決まり

- **出口**: View 系は `SourceVaultPrivateView[expr, pl]` で返す (≥ 0.5 で赤枠 + PL バッジ、`SourceVault_privacy.wl:634-644`)。Core 系は `SourceVaultPrivateResult` (透かしだけ、`:605-608`)。契約は Class Private / Exit View か Result か Head (`:1060-1062`)。
- **View を作る評価が何も読まない場合は、枠を自分で描く**。`SourceVaultNotebookSearchView` は `SourceVaultPrivateView` を使わない (「評価に PL を記録するので使わない。View を作る評価は何も読まない」`SourceVault_nbindex.wl:1143-1150`)。検索はボタンの評価で行い、そこで PL が記録される。結果と検索語はカーネルのメモリだけに置いて Dynamic で描く (出力セル・保存したファイルに入らない、`:31-32`・`:1193`)。**補助 View の手本**。
- **セルの印**: 透かしが ≥ 0.5 なら入力セルを同期で印、出力は CellEpilog で印 (`:319-343`・`:470-503`)。PL ≥ 0.95 の出力は置物に替える (`iPSealOrMarkOutput` `:441-448`、`$SourceVaultNBEncReplaceOutputs`)。
- **パレット**: パレット型ノートはセルマークの対象にしない (`iPMarkableNotebookQ` `:260-262`、`CurrentValue[nb, WindowFrame] =!= "Palette"`)。機密の表示は表示先の赤枠が担う。NBAccess.wl の側に `"Palette"` の判定は 0 行 (grep)。メモリには「印の経路は 2 つ」とあるが、2 つ目の経路の所在は未確認。
- **probe**: `SourceVaultRegisterPrivacyProbe` の呼び出しは直下の .wl には無く (定義だけ)、`test codes/SourceVault_privacy_conformance_test.wls` (9 行) と `SourceVault_privacy_test.wls` (8 行) にある。新しい関数の probe は適合テストのファイルに足す (`test codes/SourceVault_privacy_gate.wls:17`)。
- **機密ヘッド**: 関数名を `NBRegisterConfidentialHead[name, level]` に載せると、提案コードがその頭を使うだけで結果が伏せられる (`NBTextUsesConfidentialHead` `NBAccess.wl:6161-6164`)。パスを返すだけの関数も Private にしている (「名前に人の名前が入りうる」`SourceVault_nbenc.wl:5110`)。
- **FE の決まり** (0.95 方策の R 規則 `…spec_v0_2.md:229-239`、文16:184-193): Dynamic・割り込みの評価から FE を書き換えない。ボタンは `Method -> "Queued"`。表示の関数はメモリの表を引くだけ (`SourceVaultNBEncDisplay` `SourceVault_nbenc.wl:1503-1507`、`TrackedSymbols :> {$SourceVaultNBEncEpoch}`)。

### 5.5 新しい公開関数を足したときの手続き (実例つき)

`test codes/SourceVault_privacy_gate.wls:1-22` が手順の正本。

1. **privacy 契約を自分のモジュールの末尾で登録する** (`SourceVault_privacy.wl:1052-1055` の規約。手本は `SourceVault_maildb.wl:5627-5663`)。実例:
   - nbindex `SourceVault_nbindex.wl:1178-1197`: `<|"Class"->"Private","Exit"->"Head","Sources"->{"notebook"},"Module"->…,"Note"->…|>`、Result、Internal + `"NoDataFlow"` の 3 組。
   - nbenc `SourceVault_nbenc.wl:5146-5192`。knowledgegraph `SourceVault_knowledgegraph.wl:3166-3205` (Private / Internal / Public)。
   - 弱結合の形: `Quiet @ Check[If[Length[DownValues[SourceVault`SourceVaultRegisterPrivacyContract]] > 0, …], Null]`。
2. **Private なら正準 exit を通す** (`SourceVaultPrivateView` / `SourceVaultPrivateResult` / `SourceVaultNotePrivacyOf`)。
3. **私的ストアを新しく作るなら `SourceVaultDeclarePrivacySource`** に Level と Readers を書く (実例 `SourceVault_issues.wl:5007`)。Readers には、内部ヘルパー経由で読む public 関数を漏れなく書く (別の Private 文脈は監査グラフの外、`SourceVault_privacy.wl:710-712`・`:1039-1040`)。
4. **機密ヘッド**: `NBAccess`NBRegisterConfidentialHead[name, level]` (実例 `SourceVault_nbindex.wl:1199-1203`、`SourceVault_nbenc.wl:5194-5198`)。
5. **承認ヘッド**: 鍵に触れる・書き込む・消す・守りの設定を変えるものは `NBRegisterApprovalHeads` (実例 `SourceVault_nbindex.wl:1174-1176`、`SourceVault_nbenc.wl:5133-5139`)、設定の変数は `NBRegisterApprovalSetSymbols` (`SourceVault_nbenc.wl:5141-5144`)。
6. **probe を適合テストに足す** (`test codes/SourceVault_privacy_conformance_test.wls`)。
7. **レビュー済み台帳を更新**: `SourceVaultPrivacyWriteReview[]` → `SourceVault_info/privacy/privacy_reviewed.m`。
8. **関所を通す**: `wolframscript -file "test codes/SourceVault_privacy_gate.wls"`。検査 1 = Source 監査 (台帳に無い `::usage` があれば FAIL)、検査 2 = Runtime 監査 (私的ストアに到達するのに未宣言、Public / Internal で理由なし → FAIL)。
9. **policy lint**: `NBAuditPackageSource` (`NBAccess_policylint.wl:36-52`)。規則は SEP-CELL / SEP-ATTR / SEP-PRIVATE / SEP-GLOBAL / SEP-CELLOBJ (`:72-92`)、CRED-SYSCRED / CRED-LITERAL (`:93-100`)、PRIV-NB-READ / PRIV-NB-WRITE / PRIV-LLM-CHANNEL / PRIV-EGRESS-LLM / PRIV-LEVEL-LITERAL / PRIV-MODEL-OVERRIDE (`:102-125`)、ACC-ELEVATED / ACC-UNTRUSTED (`:126-133`)。waiver は `:PolicyWaiver: RuleID 理由` (`:18-19`)。the KG のコードに直接効くもの: .nb を `NotebookImport` などで直に読まない (PRIV-NB-READ)、TaggingRules を直に読まない (SEP-ATTR)、`LLMSynthesize` を直に呼ばない (PRIV-LLM-CHANNEL)、AccessLevel を 0.7 以上の定数で書かない (ACC-ELEVATED)、AccessLevel を呼び出し側の引数から決めない (ACC-UNTRUSTED)、PL を 0.5 未満の定数で決め打ちしない (PRIV-LEVEL-LITERAL)。文16:1026 に「一覧の関数の既定のアクセスレベルを 1.0 にしていた所を指摘され 0.5 に下げた」実例。
10. **wiring・関数契約** (任意): `SourceVaultRegisterFunctionContract` (`SourceVault_contracts.wl:48-51`) は引数とオプションの契約で、privacy の登録とは別。LLM の提案式の検証 (`SourceVaultCallContractValidatorHook` `:114-120`) に使われる。nbindex・nbenc には登録が無い (この 2 ファイルで `SourceVaultRegisterFunctionContract` 0 行)。

### 5.6 鍵の解錠「使う時点で尋ね、範囲を狭く」「tick では尋ねない」の実装

- **尋ねられる評価の判定** `iATAskableQ[]` (`SourceVault_atrest.wl:1294-1296`): `$Notebooks` かつ `! $SynchronousEvaluation` かつ `! MathLink`IsPreemptive[]` かつ `MathLink`PreemptionEnabledQ[] =!= False`。つまり FE の通常のセルの評価と `Method -> "Queued"` の Button だけ。公開の口は `SourceVaultAtRestCanAskQ[]`。
- **範囲** `$iATReadUnlockCaps = <|"IdleSeconds"->60,"MaxSeconds"->600|>` (`:1290`)。評価単位で、評価の終わり・使わない 60 秒・最長 10 分・画面のロック・スリープで閉じる (`iATReadSweep` `:1339-1355`、20 秒ごとの掃除は FE に触れない `:1357-1359`)。尋ねる文は用途と組を示す (`iATReadAskText` `:1361-1370`)。
- **尋ねられない評価では断って数える** (`iATReadUnlockKey` `:1372-1377` → `iATNoteRefusal` `:1146-1152`)。取り消した後は同じ評価でもう尋ねない。
- **広い解錠は別の口**: `SourceVaultAtRestUnlock[]` (`:1194-1238`、FE でなければ `NoFrontEnd`、上限 7200 / 1800 秒)。ノート単位の解錠 `SourceVaultNBEncUnlock[nb]` (最長 2 時間・30 分、文16:298-307)。メモリ (feedback 11-28) のとおり、日常の手順にしない。service には預けない (文13:796-803)。
- **runtime (ClaudeEval) の側** `claudecode.wl:51263-51306`: 提案コードは tick で動くので段 1 を読めず断られる。実行の前後で `SourceVaultAtRestRefusalMark` / `RefusalsSince` を取り、断りがあれば結果に `"AtRestRefused"` を付けて案内を 1 回出す。自動で評価し直さない。承認ボタンの本体 (Queued) では `SourceVaultAtRestWithReadScope` でひと区切りにして実行する。
- **索引の側** `iNBXCanAskQ[]` (`SourceVault_nbindex.wl:896`) も同じ口を使う。

**補助 View が裏で動くときに守ること** (上からの帰結):
1. Dynamic・ScheduledTask・既定の Button の中では平文の段だけを引く。解錠を尋ねない・待たない。
2. 上の段があることは数と理由で見せる (`"Secure"` の形)。空を「無い」と見せない。
3. 上の段を引くのは、所有者が押す `Method -> "Queued"` のボタンか、所有者のセルの評価だけ。段の既定は 0.5 (`SourceVault_nbindex.wl:1152-1153`)。
4. 裏の処理で断りが出たら `RefusalMark` / `RefusalsSince` で数えて知らせる。黙って空を返さない。
5. 復号した中身をノートブックの式・出力セル・ファイル・ログに置かない。メモリだけ、期間つき。
6. FE に触るタスクは初めに `Stack[]` に CallFrontEnd があるか見る (`iPFETalkingQ` `SourceVault_privacy.wl:577`)。

### 5.7 LLM に渡す文脈を作るときの関所

所有者のノートブックから LLM へ出る道は次の順に関所がある。

1. **送り先を決める**: 依頼を書いたセルとノートの PL (`iClaudeEvalRequiredLevelNow` `claudecode.wl:5959-5967`) を送り先の上限 `iClaudeCloudMaxLevel[modelSpec] = Min[0.5, 登録の上限]` (`:5971-5972`) と比べる。超えるなら `$ClaudePrivateModel` に替えるか断る (`iClaudeEvalPrivacyGuard` `:5973-6004`、入口 `iClaudeQueryPrivacyResolve` `:22015`)。番人を通らない入口がある: `ClaudeSpec`・`ContinueUpdate`・`ClaudeUpdateDocumentation`・`ClaudeQuerySync`・`ClaudeQueryBg`・`ClaudeQueryAsync` (文16:5021-5083)。
2. **文脈を作る**: `NBMakeContextPacket[nb, accessSpec]` が `PL > AccessLevel` のセルを伏せる (`NBAccess.wl:11157-11190`)。置物は 1 行、機密の Output はスキーマだけ (`$NBSendDataSchema`)。旧い経路 `iCaptureNotebookContext` は 0.75 未満の上限を 0.5 に丸める (文16:4940-4960)。
3. **ツールの結果を戻す**: `NBExecuteHeldExpr` が評価スコープの透かしを `EvaluationPrivacy` に記録し、`NBRedactExecutionResult` が `EvaluationPrivacy > AccessLevel` ならスキーマだけにする (`NBAccess.wl:11017-11036`)。機密ヘッド表の頭を使う式も同じ。ファイルの読み出しは `$NBFileReadHooks` (`:10499-10512`)。
4. **検索の結果**: `SourceVaultSearch` は `"ReleaseContext"` 必須、`SourceVaultEvaluateReleasePolicy` (PL ≤ MaxPrivacyLevel・タグ・State ∈ {Approved, Published, Released}・期限、`SourceVault_searchindex.wl:427-470`)。匿名化成果物 (Unlisted) は先に Deny (`:434-438`)。
5. **MCP**: `filters.accessLevelMax` の上限は trust domain で決まる (Cloud / Unknown 0.49、Local 1.0、`SourceVault_mcp.wl:716-719`・`:768-773`)。アクセス要求のツールの `accessLevelMax` は拘束しない値で、上限は承認者がかける (「Requested ceiling (not binding; approver caps it)」`:4337`)。LM Studio のローカル LLM の MCP は SourceVault だけ (運用の不変条件、メモリ)。
6. **外向き (Web)**: ローカル LLM に送る直前に文脈 PL = `Max[評価セルの PL, 要求の PL, 評価スコープの透かし]` を関所に申告 (`iWebGuardContextPL` `claudecode.wl:18466-18475`、`iWebGuardDeclareContext` `:18476-18491`)。会話の高水位が PrivatePL (0.5) 以上で `$SourceVaultWebGuardPrivateStage = "Restrict"` なら外部検索を外し、取得は検索結果に出た URL と許可したホストだけ (`SourceVault_webguard.wl:208-217`)。高水位は会話ごとで、下がらない (`:240-251`)。
7. **別チャネル禁止**: `LLMSynthesize` などは lint で Error (PRIV-LLM-CHANNEL)。`ClaudeQuerySync[prompt, "PrivacyLevel" -> pl]` を使う。wiring の LLM は既定で PL 1.0 (ローカル) で呼ぶ (`SourceVault_wiring.wl:144-147`)。

**補助 View の LLM チャット欄が従うべき経路** (帰結):
- 文脈に入れる KG のノード・辺・要約は、その PL の最大を文脈 PL として送り先の上限と比べる。> 0.5 (または送り先の上限) の項目が 1 つでも入るならローカル LLM に送るか、その項目を伏せる (置物の 1 行・スキーマ)。0.5 ちょうどの向きは「セル」の側か「索引」の側かを仕様で決める (KG の行は索引なので < 0.5 の側が既存の決まりに合う、解釈)。
- 送る直前に関所へ文脈 PL を申告する道 (`iWebGuardDeclareContext`) を通る入口を使う。直接の HTTP・`LLMSynthesize` は使わない。
- LLM がツールで KG を引く場合、その関数を機密ヘッド表と privacy 契約に載せ、結果は `NBRedactExecutionResult` を通す。
- 0.95 以上のノードは、チャット欄からは置物の 1 行だけ。中身を使うのは所有者が Queued のボタンで開いたときで、開いてもクラウドには渡さない (「復号とモデルへの提供は別の判定」)。
- チャットの履歴は会話の高水位を上げる。機密を読んだ後の同じ会話は外向きが絞られる。

---

## 6. the KG に再利用できる部品

1. **正準 exit と透かし**: `SourceVaultNotePrivacyOf[rows]`・`SourceVaultPrivateResult`・`SourceVaultPrivateView`。KG の行に `"PrivacyLevel"` を入れておけば、行の最大がそのまま記録される。
2. **段つき検索の戻り値の形**: `SourceVaultNotebookSearch` の `<|"Tiers","Results","Counts","PrivacyLevel","Secure"-><|"Status","Hint",…|>|>`。the KG の検索・近傍の取得にそのまま使える。
3. **行の PL の式**: `iNBXRowPL` (項目の PL と入れ物の PL の Max、確かめられないときは 1.0) と `iNBXNotebookPL` (宣言を `NBGetCloudPublishable` で読む。決まりを 2 か所に書かない)。
4. **メモリだけの View**: `SourceVaultNotebookSearchView` (`SourceVault_nbindex.wl:1125-1158`)。枠を自分で描く・結果はメモリ・10 分で消す・ボタンは Queued・`DynamicEvaluationTimeout -> 30`・カーネル再起動後の「もう一度使う」ボタン。
5. **平文の段 + 暗号化の段の置き場と鍵**: `LocalState/<name>/` (平文、機ごと) と `PrivateVault/<name>/shards|segments` (SVEF v2)。入口は `SourceVaultAtRestEncodeBytes` / `DecodeBytes` (Purpose を足す必要あり)。鍵の組を KG 用に 1 つ足す形 (`$SourceVaultKeyGroups` に追加、`SourceVault_atrest.wl:197-204` が前例)。
6. **セルの身元**: 置物の `CellUUID` と論理パス `nbcell/<CellUUID>`。ファイルの場所に依らない。
7. **項目の射影**: `NBOnWorkTasks` の 0.5 / 0.7 / 1.0 の段。作業ノートのノードを段ごとに出す前例で、本文を読まず評価もしない (`NBOnWorkTaskSafeExtract`)。
8. **辺の種類の区別**: `$svTaintCarry` と `SourceVaultTaintEdgeCarriesContentQ`。辺に `"CarriesContent"` を持たせる前例。
9. **グラフをまたぐ PL**: `iKGPL` と `SourceVaultKGSuggestPastSlides` の Max (分からない相手は 1.0)。
10. **集約の PL**: `SourceVaultAnonymizeComposedPrivacy`。ハイパー辺の要約に使える。
11. **release context**: KG 用の context を登録すれば、既存の `SourceVaultSearch` の経路 (ReleaseContext 必須) に乗る。タグでクラウド可否を分ける前例 (`NoCloudLLM`)。
12. **解錠の口**: `SourceVaultAtRestCanAskQ`・`SourceVaultAtRestWithReadScope`・`SourceVaultAtRestRefusalMark` / `RefusalsSince`。
13. **手続きの雛形**: nbindex の末尾 (`SourceVault_nbindex.wl:1162-1203`) が、機密ヘッド・承認ヘッド・契約の登録の最小の実例。関所は `test codes/SourceVault_privacy_gate.wls`。
14. **Principal**: `SourceVaultPrincipalOwnerQ[]`。MCP・Model からの呼び出しを上の段から外す判定に使える。
15. **スキーマの 1 行**: `NBEncryptedCellLine` と `iMakeResultSchema` (`NBAccess.wl:11088-11110`)。上の段のノードを下の段に「ある」とだけ見せる形。

---

## 7. the KG から見て欠けているもの

1. **辺の PL の決まりが無い**。発表用 KG の辺に PL は無く、crosslink の link row は一部の provider だけが PL を持つ。PL の違う 2 ノードを結ぶ辺・ハイパー辺・辺の要約の PL を決める関数も無い (5.3 節は解釈)。
2. **段で分けた索引は nbindex (置物セル) だけ**。メール・oops・Eagle・論文・作業ノート本文・KG には、引く前に段で分ける索引が無い (引いた後で落とす)。I1 (安全な要約) と I2 (OS の鍵) は未実装。段 2 (0.5 < PL < 0.95) の中身を置く索引の段が無く、nbcell2 のセルの断片も I3 に入れている (文16:4487-4596)。
3. **埋め込み・類似度の PL の扱いが無い** (この領域のコードに無い。別領域の調査で確かめる)。埋め込みをどの LLM で作ってよいか、どこに置くかの決まりも無い。
4. **KG の保管先が私的ストアとして宣言されていない**。knowledgegraph の契約は `"Sources" -> {"knowledgegraph"}` だが、`SourceVaultDeclarePrivacySource["knowledgegraph", …]` は無い (直下の宣言は 6 つだけ)。Runtime 監査の到達の検査は KG の保管先を見ていない (ラベルだけ)。the KG の保管先を作るなら宣言と Readers が要る。
5. **契約の宣言と実際の透かしが結び付いていない**。crosslink・oopsseed・kb・knowledgehome・mining・mailstructure・searchindex・mailbrowse の中に正準 exit の呼び出しが 0 行 (4 章)。契約は privacy.wl の暫定表にある (モジュール名の出現: crosslink 7・oopsseed 13・mailbrowse 17・mailstructure 5・mining 3・knowledgehome 1 行。kb は自モジュールに 5 行、searchindex は暫定表にも自モジュールにも 0 行)。the KG がこれらを結ぶとき、結果の PL を the KG の側で付け直す必要がある。
6. **PL の名前と向きが不揃い**。mining は `"AccessLevel"`、ほかは `"PrivacyLevel"`。0.5 ちょうどの扱いがセルと索引で逆。保管先の AL は atrest (表に無い場所 0) と nbenc (0.5) で別の関数。the KG の行の共通スキーマで揃える必要がある。
7. **メール・oops はタグで、ノートは PL で、KB は release context で分けている**。1 つのグラフに入れたとき、どれを正とするかの写像 (タグ `NoCloudLLM` → PL いくつ、など) が無い。
8. **「現在地」(フォーカス中のノート・セル) の PL を補助 View に渡す口が無い**。`iWebGuardContextPL` は ClaudeEval の内側の値で、公開の関数ではない。`SourceVaultConfidentialContextQ[nb]` (`SourceVault_wiring.wl:162-171`) は真偽だけ。
9. **補助 View の検索語・チャット文の記録の決まりが一般化されていない**。「検索語を記録しない」は nbindex の決まりで、llmlog は私的ストア 0.85。0.95 以上の語がチャット欄に入ったときの llmlog の扱いは未確認。
10. **巨大グラフを一望する UI の PL**。全体図はノードの題名を大量に出すので、行の PL の最大で図全体が決まる (現行の KG は `iKGPL` = 全ノードの Max)。段ごとに図を分けて描く・上の段のノードを置物で描く仕組みは無い。
11. **段 1 のノードを結ぶ辺を「追加し続ける」ときの書き込み**。書くのは公開鍵で済む (I3 の前例) が、既存の暗号化した辺の更新・削除・まとめ直し (Merge) は解錠が要る。追記だけで運用する設計が要る。
12. **Dropbox で 2 台に同期するグラフの AL**。PrivateVault は 0.5、LocalState は 0.94。0.5 < PL < 0.95 のノード・辺を同期したいなら段 2 (機ごとの DPAPI) では 2 台目で読めない (nbcell2 が Inline で鍵をどう運ぶかは未確認)。

---

## 8. 罠

1. **release policy は core でなく searchindex** (冒頭の訂正)。
2. **0.5 ちょうど**: セルは送る、ファイル・索引・MCP は送らない (0.49)。KG の行をどちらに倣うかを書かないと実装者ごとに分かれる。
3. **AccessLevel の既定を 1.0 にしない**。一覧の関数で 1.0 にして lint (ACC-ELEVATED) に指摘された実例 (文16:1026)。既定は 0.5。呼び出し側の引数で上げられる形も ACC-UNTRUSTED。
4. **尋ねられない評価で空が返る**。tick・Dynamic・既定の Button・MCP では段 1 が断られ、呼んだ関数が空・Missing を返す。LLM が別の原因を作文した実例 (`claudecode.wl:51263-51273`)。`RefusalMark` で数える。
5. **既定の Button は割り込みの評価で約 5 秒で無言中断**。FE を書き換える・解錠するボタンは `Method -> "Queued"` (`…spec_v0_2.md:34`・`:234`)。Queued の Button は In の番号を進めないので、解錠の範囲を `SourceVaultAtRestWithReadScope` で切らないと前の解錠と混ざる (`claudecode.wl:51292-51293`)。
6. **`SourceVaultPrivateView` は評価に PL を記録する**。何も読まない View の組み立てで使うと、入力セルに印が付く。枠は自分で描く (`SourceVault_nbindex.wl:1143`)。
7. **パレットから開いた機密 View でパレットが赤く塗られる** (2026-09-01 の事例、`SourceVault_privacy.wl:253-262`)。パレットのボタンから補助 View を開くなら、開いた先の窓で印を付ける。
8. **Dynamic の中で一覧を計算しない・FE を書き換えない** (R1)。`TrackedSymbols` を明示し、本体は時間で切る。FE と tick の probe が重なって止まった事例 (`SourceVault_privacy.wl:226-236`)。
9. **平文の側 (TaggingRules) は MAC の外**。厳しくする向きにだけ信じる。置物の印は nbenc だけが変える (`NBMarkCellConfidential` は置物に `Failure["EncryptedCell"]`)。
10. **「機密セルが 1 つでもあるとノート全体が 1.0」を索引に持ち込まない** (`SourceVault_nbindex.wl:247`)。全部 1.0 になって平文の段が空になる。
11. **パスも機密**。ノートのパス・フォルダ名に人の名前が入りうるので、パスを返すだけの関数も Private・1.0 にしている (`SourceVault_nbenc.wl:5110-5131`)。KG のノード ID にパスを使わない。
12. **検索語・チャット文をログに書かない** (0.95 以上の段)。atrest の記録に残すのは用途・鍵の名前・件数だけ。
13. **別の Private 文脈は監査グラフの外** (`$svPContexts` は 5 文脈だけ、`SourceVault_privacy.wl:710-712`)。新しいファイルで独自の Private 文脈を切ると、Runtime 監査が到達を見落とす。Readers に書く。
14. **完全修飾の向き**。`iSVResolvePath` は `SourceVault``、`iSVLooksLikeLLMError` は `SourceVault`Private``。反対側を完全修飾で書くと空の双子ができる (メモリ)。後から読まれるパッケージのシンボルは必ず完全修飾 (`SourceVault_crosslink.wl:33-35`)。
15. **.wl の日本語は `\:XXXX` のことがある** (NBAccess.wl・knowledgegraph.wl・claudecode.wl)。日本語の語で Grep して 0 件でも無いとは限らない。
16. **復号した断片は式として評価しない** (JSON)。Dropbox の競合コピーの名前を読まない。
17. **試験は所有者の spool・freeze log・保管先から外す** (メモリ)。試験のカーネルは同時に 2 つまで (文16:4895)。FE の動きは隠れた FE で確かめてから渡す。
18. **卒論関連は「暗号化しない」と決めただけで、PL は 1.0 のまま** (`SourceVault_atrest.wl:216`)。at-rest の例外を release の例外と取り違えない。
19. **匿名化成果物 (Unlisted) は一覧・検索・カタログに載せない** (`SourceVault_anonymize.wl:192-202`)。the KG の一望の UI に載せると決まりを破る。系譜の参照 (OriginRef・MapRef) を低い段の行に入れない。
20. **`LLMSynthesize` にモデル名だけ渡すと送り先はカーネルの既定しだい** (メモリ)。lint でも Error。

---

## 9. 未確認の点と次に確かめること

| 項目 | 状態 | 次に確かめる所 |
|---|---|---|
| I1 (安全な要約の段)・I2 の実装 | nbindex.wl の冒頭は 2 段だけと書く。I1 の実装は探していない | `SourceVault_nbindex.wl` 全体を `I1` で Grep、文16 の 11 章の後半 |
| mining の `"AccessLevel"` の判定の中身 | usage の行だけ読んだ | `SourceVault_mining.wl:563-600` と読み出しの関数 |
| crosslink・oops・kb・knowledgehome の結果に透かしが実際に付くか | モジュール内の呼び出し 0 行までは確認。下位の関数の経路と適合テストの結果は未確認 | `test codes/SourceVault_privacy_conformance_test.wls` の probe の一覧、`SourceVaultPrivacyAudit["Mode"->"Runtime"]` の実行 (カーネルが要る) |
| `SourceVaultPrivacyAudit` が今 OK か、台帳と現状の差 | 実行していない (カーネル禁止) | 関所のスクリプトを所有者の環境で実行 |
| パレットの印の 2 つ目の経路 | メモリに「2 つ」とあるが所在は未確認 (NBAccess.wl に `"Palette"` 0 行) | メモリ `palette-button-confidential-markers.md`、`NBInstallConfidentialEpilog` の本体 |
| `NBGetContext`・`NBOnWorkTasks` (`NBAccess.wl:15208`)・`NBAuthorize` (`:11684`) の本体 | usage と定義の行だけ | 本体を読む |
| `iATStores` に表に無い場所を 0 とする動き (atrest) と nbenc の 0.5 の食い違いが the KG の保管先にどう効くか | 2 つの関数があることまで | the KG の置き場を決めてから `SourceVaultAtRestStoreOf` を当てる |
| nbcell2 (段 2、Inline) の鍵が 2 台目でどう読めるか | 未確認 | `SourceVault_atrest.wl:197-204` の前後と文16:4487-4596 |
| 埋め込み・類似度の PL、ローカル LLM だけで作る決まり | この領域のファイルには無い | 別領域 (kb・mining・SlideWorkflow の KG) の調査メモ |
| SlideWorkflow.wl の PL の扱い (PrivacyLevel 134 行) | 行数だけ数えた | 別領域の調査メモ |
| llmlog に入るチャット文・検索語の PL と保管の段 | 私的ストア 0.85 と宣言されていることだけ | `SourceVault_privacy.wl:1034-1047` の Readers、llmlog の書き手 |
| 文書 12・14・15 の関連節、`SourceVault_LocalLLM_Security_Spec.md`、`sourcevault_anonymization_spec_v1_0.md` の本文 | 読んでいない (文書 16・13 と 0.95 方策 v0.2 の一部だけ) | 仕様を書く前に、文書 12 の P7・8.9 節と文書 14 の 4.1 節 |
| `SourceVault_info/docs/api_*.md` | 読んでいない (コードの usage を正とした) | — |
| `SourceVaultEvaluateReleasePolicy` を the KG の行 (ノード・辺) にそのまま当てられるか (source の形の前提) | 判定の条件まで (`:427-470`) | `SourceVault_searchindex.wl:429` の前後で source から PL・Tags・State を取り出す所 |
| 0.5 ちょうどを the KG の行でどちらに倒すか、辺の PL の式、ハイパー辺の要約の PL、上の段のノードを下の段でどう見せるか | 所有者の決定が要る (5.3 節・5.7 節は解釈) | 仕様の「決めること」に挙げる |
