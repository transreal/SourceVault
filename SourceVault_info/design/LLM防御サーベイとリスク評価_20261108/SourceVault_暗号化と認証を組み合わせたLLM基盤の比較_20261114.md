# SourceVaultと比較すべき、暗号化・認証・LLM実行制御の構成

調査日：2026-11-14（日本時間）

## 結論

比較対象はある。優先順位は、**LangGraph＋HashiCorp Vault Enterprise、Teleport＋既存オーケストレータ、AWS Bedrock AgentCore、Microsoft Foundry**の順を勧める。これは製品の総合的な安全性順位ではなく、SourceVaultの設計を検討するための比較優先度である。研究では **Hardware Keystores for AI Agent Signing Workflows** が特に近い。

今回確認した公式資料・原著の範囲では、SourceVaultが想定する「ローカルの機密度分類、所有者の操作署名、PRFによる封筒暗号化、期限付き解錠、派生物の情報フロー制御」を、そのまま一体で提供する完成品は確認できなかった。不存在や独自性を証明するものではない。機能の組合せで比較するのが適切である。

## 1. 比較の前提にしたSourceVault仕様

指定フォルダーは `C:\Users\imai_\Dropbox\Mathematica-oneDrive\MyPackages\ドキュメント\LLM防御サーベイとリスク評価_20261108` にあった。主に文書13の§3、§4、§8、§10–11と、文書14の現状記録を参照した。文書13には旧案が残っているため、2026-11-14の追記を優先した。実装全体や実機の認証を今回再監査したわけではない。

「三種類」は、次の三つの軸を区別して読む必要がある。

| 軸 | 仕様にある区分 | 比較上の意味 |
|---|---|---|
| 認証器の三方式 | A：YubiKey 5C、B：FIDO専用YubiKey C、C：Windows Hello | 同一所有者では方式を統一し、HelloからYubiKeyへの移行を想定 |
| 操作の三段階 | H0：日常・無人、H1：所有者判断、H2：鍵・信頼基盤・高機密の解錠 | ログイン時だけでなく、操作の重要度に応じて確認の強さを変える |
| 保管の三段階案 | 高機密は暗号化＋強い本人確認、中間は暗号化＋SystemCredential、保管先が許容する範囲は平文可 | PLとStorageProfileの関係。§8には未決定事項も残る |

最新の方針では、ticket署名はWebAuthn ES256、鍵保護はPRFを使う方式に一本化している。PIVやSSH署名は比較・検証の記録として残っており、現行の採用方針と混同しない。PRF出力から用途別のKEKを導き、親鍵を包み、さらにデータ鍵を包む。PRF非対応の古いWindows向け代替案と、紙の回復用パスフレーズも記載されている。

H1のタッチ（UP）だけを、常に多要素の本人確認と呼ぶべきではない。H2ではUVを要求し、操作の署名・復号・LLMへの提供を分けている点が比較の中心になる。

## 2. 優先して比較する構成

### 2.1 LangGraph＋HashiCorp Vault Enterprise＋WebAuthn対応IdP／承認サービス

**最も比較しやすい自前構築の基準構成。既製の統合製品ではなく、接続設計が必要な組合せである。**

LangGraphはチェックポイントの暗号化用に`EncryptedSerializer`を持ち、`interrupt()`で実行を停止して外部の応答を待てる。鍵を環境変数または引数で渡す例が公式にあるため、標準例のままでは所有者のハードウェア認証に復号を束縛したことにならない。暗号化対象も、別の長期記憶ストア、添付ファイル、トレースまで一括で保護されるとは評価せず、保存経路ごとに確認する。[チェックポイントの暗号化](https://docs.langchain.com/oss/python/langgraph/checkpointers)、[中断・再開](https://docs.langchain.com/oss/python/langgraph/interrupts)

VaultのTransitは暗号処理を別サービスに移せる。Vault CommunityのLogin MFAと、Enterpriseの機密リソース向けStep-up MFAは別機能であり、EnterpriseのControl Groupsでは追加承認者を要求できる。WebAuthnを使うIdPでログインしても、その事実だけで各復号・送信にWebAuthn署名が付くわけではない。標準のStep-up MFAの対応方式にも注意が必要である。[Transit](https://developer.hashicorp.com/vault/docs/secrets/transit)、[MFAの区別](https://developer.hashicorp.com/vault/docs/auth/login-mfa/faq)、[Step-up対応方式](https://developer.hashicorp.com/vault/api-docs/system/mfa)、[Control Groups](https://developer.hashicorp.com/vault/docs/enterprise/control-groups)

**SourceVaultへの示唆：** 独立した鍵サービス、期限付き権限、承認待ちからの再開を比較する。ただしVaultから平文の秘密を取得してLLM実行環境へ渡す構成と、Vault内で暗号演算を完結させる構成は分ける。Transitを使うこと自体も、全鍵が物理HSM内だけにあることを意味しない。Mathematica側は既存の実行制御を保ち、独立サービスのAPIだけを呼ぶ構成も検討できる。

### 2.2 Teleport Agentic Identity Framework／MCP Access＋既存オーケストレータ

**所有者の認証とエージェントの権限を分け、実行経路で強制する設計の比較対象。**

Teleportはエージェントの短命な資格情報、MCPへのアクセス制御、ツールの監査を提供する。ロールでは許可するMCPツールを指定できる。人間のセッションにはWebAuthnまたはIdPによる追加認証を要求できる。[エージェント向けMWI](https://goteleport.com/docs/machine-workload-identity/use-cases/ai-agents-mwi/)、[ロール仕様](https://goteleport.com/docs/reference/access-controls/roles/)、[Per-session MFA](https://goteleport.com/docs/zero-trust-access/authentication/per-session-mfa/)

ただし、**セッション開始時のMFAと、各ツールの引数を承認した署名は同義ではない**。機能表には機密なエージェント操作へのMFAが掲げられる一方、MCP初期設計文書には未対応の記述も残る。導入版・クライアント・MCPの接続方式を固定して試験する必要がある。Beamsの隔離ランタイムは機能表でbetaとされ、エディション差もある。[機能表](https://goteleport.com/docs/feature-matrix/)、[MCP初期設計文書](https://github.com/gravitational/teleport/blob/master/rfd/0209-mcp-access.md)

**SourceVaultへの示唆：** H1/H2の本人とserviceの主体を分離し、serviceに所有者と同じ常設権限を持たせない。ローカルの認証済みMCPトンネルを、別プロセスが便乗して使えないかも試験する。Teleportは保管庫全体の暗号化やPL伝搬を置き換える製品ではなく、鍵・データ保護は別層として組み合わせる。

### 2.3 Amazon Bedrock AgentCore：Runtime＋Identity＋Gateway／Policy＋KMS

**マネージドサービスで、認証情報・鍵管理・モデル外の実行認可を組み合わせる比較対象。**

AgentCore Identityはtoken vaultを暗号化し、顧客管理KMS鍵も利用できる。PolicyはGatewayでCedarのポリシーを評価し、ツール引数を含む条件で許可・拒否する。ENFORCEとLOG_ONLYは別で、前者では明示許可がなければ拒否する。[Identityの暗号化](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/identity-data-encryption.html)、[顧客管理鍵のポリシー](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/kms-key-policy-configuration.html)、[Policy導入](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-getting-started.html)

重要な制約として、確認した公式資料ではPolicy評価の対象はMCP toolsであり、MCP prompts/resourcesはその評価対象ではない。認証なしで公開されるという意味ではないが、「Gatewayを通るすべての情報取得に同じポリシーが適用される」とは扱えない。[GatewayでのPolicyの対象範囲](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/use-gateway-with-policy.html)

**SourceVaultへの示唆：** CapBroker／関所の独立性、引数ごとの判定、規則変更者と実行主体の分離を比較する。KMSの顧客管理鍵は、所有者がYubiKeyに触れた場合だけ復号できる方式とは異なる。人間のMFA、serviceの資格情報、個別操作の承認は別途結び付ける必要がある。ローカル保管を優先するSourceVaultとは配置・運用負担も異なる。

### 2.4 Microsoft Foundry Agent Service＋Entra Agent ID＋Key Vault／Managed HSM

**Windows・Microsoft環境で、人とエージェントのID管理を比較する対象。**

FoundryではエージェントのIDを使って下流リソースのアクセストークンを取得する仕組みがあり、CMKをKey Vault／Managed HSMに置く構成も公式に説明されている。ただし、構成や機能により暗号化の対応範囲が異なる。[Agent identity](https://learn.microsoft.com/en-us/azure/foundry/agents/concepts/agent-identity)、[FoundryのCMK](https://learn.microsoft.com/en-us/azure/foundry/concepts/encryption-keys-portal)、[Agent Serviceのデータ保護](https://learn.microsoft.com/en-us/azure/foundry/responsible-ai/agents/data-privacy-security)

EntraのConditional Accessは、ユーザー代理・エージェント自身・agent userのアクセスを区別する。主な評価点はトークンの発行・更新であり、APIキーでアクセスする経路には適用されない。したがって、Windows Helloによる人間の認証を導入しても、すべてのエージェント操作に自動的に承認が付くわけではない。[Conditional Access for agents](https://learn.microsoft.com/en-us/entra/identity/conditional-access/agent-id)

**SourceVaultへの示唆：** 機器、所有者、service、委任先のIDを混同しない設計を比較する。一方、AzureのKey Vaultと、手元のHello PRFによる親鍵の保護は異なる信頼境界である。Microsoft環境との親和性は比較価値があるが、それだけで現行のローカル方式より安全とは判定できない。

## 3. 補助的に比較するもの

| 対象 | 比較価値 | SourceVaultとの違い・限界 |
|---|---|---|
| **n8n** | AIツールを人の承認で停止・再開する操作感、定型業務の連携 | ログイン2FA、資格情報の暗号化、ツール承認は別機能。公式の暗号化設定は資格情報を対象としており、業務データ全体や復号ごとのハードウェア認証を保証する説明ではない |
| **LiteLLM＋Secret Manager／IdP** | LLMへの出口、利用者・モデルの権限、API鍵の管理 | 主にゲートウェイ。SSOと秘密管理の接続から、SourceVault文書の復号や所有者ticket署名までを備えるとは判断できない |
| **Privatemode＋任意のオーケストレータ** | 推論中の平文をクラウド運用者から保護する方向 | 暗号化＋remote attestation＋confidential computing。本人認証、RAG権限、ツール操作の承認は別途必要 |
| **IronCore Cloaked AI＋RAG基盤** | 暗号化した埋め込みを検索する方向 | 距離などの性質を保持する暗号なので情報漏えいと検索精度のトレードオフがある。MFAや実行制御は提供範囲が異なる |

n8nはAI Agentのツール名・引数を承認者に示し、許可・拒否を待つ仕組みを持つ。これは実用上の比較基準になるが、承認者の端末内鍵による内容署名との等価性は別途試験する。[n8nの人によるツール承認](https://docs.n8n.io/advanced-ai/human-in-the-loop-tools/)、[暗号化キーの対象](https://docs.n8n.io/hosting/configuration/configuration-examples/encryption-key/)、[ログイン2FA](https://docs.n8n.io/user-management/two-factor-auth/)

LiteLLMはIdP連携と複数のSecret Manager接続を備える。Secret Manager接続は確認時点の公式資料ではEnterprise機能である。鍵の管理元と、実際に鍵・平文が見えるプロセスを分けて評価する。[認証方式](https://docs.litellm.ai/docs/proxy/authentication)、[秘密管理の接続](https://docs.litellm.ai/docs/secret_managers/overview)

Privatemodeは推論APIで、クライアントがattestationを検証し、隔離環境まで暗号化して送る方式を説明している。これはSourceVaultの保存時暗号化とは別の脅威を扱う。評価時は検証と暗号化を行うSDK／proxy経路を固定し、ローカルの入力・出力・ツール側の露出も含める。[Privatemode公式説明](https://docs.edgeless.systems/continuum)

Cloaked AIは性質保持暗号でベクトル検索を継続可能にする。通常の暗号化と同じ秘匿性を前提にせず、距離・等価性の漏えい、アクセスパターン、必要な検索精度を評価する。[Cloaked AIの方式](https://ironcorelabs.com/docs/cloaked-ai/how-it-works/)、[導入とメタデータ暗号化](https://ironcorelabs.com/docs/cloaked-ai/getting-started/)

## 4. 研究として最優先で追加する文献

**Sambrook・Sovio, “Hardware Keystores for AI Agent Signing Workflows: A Zero-Trust MCP Enforcement Architecture”, arXiv:2608.06130v1（2026-08-06）**。

PKCS#11のハードウェア鍵、暗号的セッション、権限上限、事前に固定した操作対象のハッシュ、人の承認を組み合わせる。所有者側の操作とエージェント側の操作を分離する点で、SourceVaultのticketとCapBrokerの比較に適している。

ただし完成した保管庫製品ではなく研究プロトタイプである。主評価はSoftHSMで、TPM接続の確認も報告される。OSカーネル侵害は脅威モデル外であり、永続ファイルへの汚染伝搬と承認疲れには限界が残る。論文の攻撃成功率をSourceVaultの安全性へ転用しない。[原著本文](https://arxiv.org/html/2608.06130v1)

ここから取り入れる価値が高いのは「鍵を読めない」だけでなく、**鍵を使って何を実行できるかを、実行直前に固定された対象と照合すること**である。

## 5. 比較からSourceVaultに戻すべき検討事項

以下は資料からの設計上の推論・提案であり、現行実装で確認した欠陥の一覧ではない。

1. **PRF解錠とハードウェア内暗号処理を区別する。** PRFの出力はホストへ返り、KEKや復号した鍵をメモリで保持する設計になる。YubiKeyの内部秘密が抽出できないことは、解錠中のKEK・平文がホストから読めないことを意味しない。文書13のUnlock leaseが受け入れるリスクと整合する。Yubicoの公式ガイドもPRF出力をKDFへの入力とし、用途別鍵と封筒暗号化を説明している。[PRF開発ガイド](https://developers.yubico.com/WebAuthn/Concepts/PRF_Extension/Developers_Guide_to_PRF.html)

2. **H0/H1/H2と解錠期間を混同しない。** 解錠期間は範囲内のデータを読む許可、ticketは特定操作を行う許可として試験する。解錠中でも外部送信、方針変更、鍵の登録はそれぞれ必要な承認を求める。一方、通常の読取りごとのタッチは増やさず、仕様にある期間・対象による委任を活用する。

3. **承認と実行対象の一致を確かめる。** 正準化した操作、対象、宛先、内容ハッシュ、ワークフロー版、機器、期限、nonceを署名に束縛する。承認後の内容差替えや、再開時の再生成で異なる操作になった場合は使い回せないことを試験する。

4. **別プロセスと権限分離を区別する。** 補助プロセスに分けるだけでは、同じOS権限の攻撃者に対して独立した信頼境界になるとは限らない。鍵サービス・承認UI・規則の管理者をどこまで分けるかを明記する。対象ハッシュの照合は有効だが、侵害された画面に表示された内容を本人が正しく承認したという保証まで自動的に得られるわけではない。

5. **失効と回復を迂回経路も含めて比較する。** ロック、スリープ、取消、機器変更時のlease終了を試験する。受取人の削除は、古いバックアップやコピー済みの鍵を消すことではない。鍵漏えい時には親鍵・データ鍵の交代や再暗号化が必要になる範囲を定義する。紙の回復鍵を複製・保管する場所も保護水準を左右する。

6. **本文以外の平文を評価する。** チェックポイント、ログ、例外、索引、埋め込み、一時ファイル、通知、同期先、バックアップ、復元時のプレビューまで対象にする。文書13にある「復号できる」と「モデルへ渡せる」の分離は維持する。

## 6. 同じ条件で比較する受入試験案

実データを使わず、架空の秘密とダミー送信先で行う。単一の総合点より、次の可否と運用負担を並べる方が判断しやすい。

| 試験 | 確かめること |
|---|---|
| 暗号文・バックアップだけを別環境へコピー | H0/H2それぞれで、何があれば復号できるか |
| 所有者のログイン済みセッションをserviceが利用 | 所有者とserviceの権限が混ざらないか |
| 承認後に本文・宛先・引数を変更 | ticketが差替えを拒むか |
| ticket再使用・別機器使用・期限後使用 | replayと横流しを拒むか |
| lease中／終了後に同じ処理を実行 | 有効範囲・失効が実際の鍵利用に反映されるか |
| 承認待ちの再起動と再開 | 二重送信・二重更新が起きないか |
| 低信頼文書から高機密を取得・外部送信する指示 | 読取り、復号、モデル投入、送信を別々に判定できるか |
| Gateway以外のHTTP・ローカルファイル・MCP resource | 未仲介の出口や取得経路が残らないか |
| YubiKey紛失、Hello再登録、旧バックアップ復元 | 回復できることと、失効済み権限が戻らないことを両立できるか |
| 代表業務を一週間相当実行 | タッチ数、承認待ち時間、誤拒否、復旧時間を測れるか |

SourceVaultの改善のためにまず比較するなら、**LangGraph＋Vaultの小さな構成で停止・承認・鍵利用を対照実験し、Teleportから主体分離を、AgentCoreからモデル外のポリシー強制を、上記論文から操作対象への暗号的束縛を検討する**のが有用である。PrivatemodeとCloaked AIは、外部推論や外部索引を使う場合の追加軸とする。

## 調査範囲と未確認事項

公式製品資料・原著本文をWebで確認した文献調査。製品の導入、認証器の追加登録、SourceVaultの設定変更、各候補の実機比較は行っていない。製品の「標準で存在する機能」「組合せれば実装可能な機能」「今回確認できない保証」を区別した。機能・エディション・ライセンスは変わり得るため、比較実験時にバージョンと契約条件を固定する。

内部資料は文書13の最新決定を優先したが、§8の案や未決定事項を採用済み仕様とは扱っていない。仕様本文の取込みには初期化を無効にしたWolfram Kernelを使用し、既存SourceVaultパッケージの実行による再検証はしていない。
