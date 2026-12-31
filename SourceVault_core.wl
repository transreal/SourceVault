(* ::Package:: *)

(* ============================================================
   SourceVault_core.wl -- SourceVault 検索拡張 Phase 0 core 基盤

   This file is encoded in UTF-8.
   Load via: Block[{$CharacterEncoding = "UTF-8"}, Get["SourceVault_core.wl"]]

   仕様書: sourcevault_websearch_extension_spec_v0_10.md
     §8.2a  Immutable snapshot store 基盤
     §17.12 SourceVault 排他制御 / transaction 仕様

   位置づけ:
     仕様 §2.4 / §8.13 が指定する「既存 SourceVault.wl の core extension」を、
     既存ファイルを書き換えず新規ファイルとして SourceVault` 文脈へ追加する。
     SourceVault_searchindex.wl / SourceVault_servicemanager.wl はこの core helper
     を利用する。load order: SourceVault.wl -> SourceVault_core.wl
                            -> SourceVault_searchindex.wl -> SourceVault_servicemanager.wl

   設計原則 (§17.12.1):
     1. LLM / ASR / TTS / OCR / HTTP / Discord / shell 実行中は data lock を保持しない。
     2. 書き込みは append-only event directory (one-event-one-file)。
     3. blob は content-addressed storage に create-only で書く。
     4. 既存 object の破壊的更新禁止。active pointer は pointer event の追加で表現。
     5. lock 取得は atomic directory creation (advisory file lock に依存しない)。
     6. WL に明示 fsync が無い前提。一貫性は checksum 検証 + replay + idempotent ID。
     7. CommandID / EventID は CreateUUID[] を既定。
     8. 既定は同一 host 上の複数 process。異 host stale lock は operator review。

   識別子フォーマット:
     event id      "evt:" <> CreateUUID[]
     blob ref      "blob:sha256:" <> <hex64>
     snapshot ref  "snapshot:" <> <class> <> ":" <> <hex64>
     digest        "sha256:" <> <hex64>

   非衝突方針:
     private helper は SourceVault`CorePrivate` 文脈に置き、既存 SourceVault`Private`
     (iEnsureDir / iHexHash 等) と隔離する。
   ============================================================ *)

BeginPackage["SourceVault`"]

(* ---- root ---- *)
$SourceVaultCoreRoot::usage =
  "$SourceVaultCoreRoot は core storage の root directory override。\n" <>
  "未設定 (Automatic) の場合は SourceVault`$SourceVaultRoots[\"PrivateVault\"] を使う。\n" <>
  "どちらも解決できない場合、core API は fail-closed する (推測 fallback しない)。";

SourceVaultCoreRoot::usage =
  "SourceVaultCoreRoot[] は core storage root の絶対パスを返す。解決できなければ Failure を返す。";

(* ---- root registry / resolver (spec v6 §3.4: service-loadable root API) ----
   core は root 解決ロジックを複製せず、注入値 (service kernel) か bootstrap が
   設定済みの SourceVault`$SourceVaultRoots (main kernel) を読む薄いアクセサとする。 *)
SourceVaultRootAssociation::usage =
  "SourceVaultRootAssociation[] は現在有効な root 解決結果 (Association) を返す。\n" <>
  "service kernel に $SourceVaultInjectedRoots が注入されていればそれを最優先し、\n" <>
  "次に main kernel で bootstrap が設定した SourceVault`$SourceVaultRoots を読む。";

SourceVaultResolveRoots::usage =
  "SourceVaultResolveRoots[] は SourceVaultRootAssociation[] の別名。";

SourceVaultRoot::usage =
  "SourceVaultRoot[key] は root key (\"PrivateVault\"/\"Tmp\"/\"LocalState\" 等) のパスを返す。\n" <>
  "未解決なら Missing[\"NotResolved\", key]。";

SourceVaultMachineTag::usage =
  "SourceVaultMachineTag[] はこの機の正準 MachineTag ($MachineName の英数字・-・_ 以外を - に潰したもの、大小文字は保持)。\n" <>
  "診断 spool・正準診断ログ・issues の inbox/outbox・Writer 刻印はすべてこの表記を使う (03 v0.4 §2.1 Inc0-b、2026-11-09)。\n" <>
  "SourceVaultMachineTag[name] は与えた名前を同じ規則で正規化する (純関数)。";

SourceVaultULID::usage =
  "SourceVaultULID[] は ULID (48 bit の UNIX ミリ秒 + 80 bit の乱数を Crockford base32 で 26 文字に、辞書順 = 時刻順) を返す。\n" <>
  "来歴台帳の EntityId (\"ent-\" <> ULID) / ActivityId (\"act-\") / EventId の採番はこれ 1 つに統一する (03 v0.4 §4.1、レビュー 07 D-21、2026-11-09)。\n" <>
  "taint / anomaly / knowledgehome / routine の private 実装 (iTaintULID / iAnomULID / iKHULID / iSVRtnULID) は同じ形式だが、時刻を\n" <>
  "AbsoluteTime[] - AbsoluteTime[{1970,1,1,0,0,0}, TimeZone -> 0] で取るため JST 機では 18 時間進んでいる。ここは UnixTime[] 基準 (正しい UTC ミリ秒)。";

(* ---- principal (主体) の束縛 (03 v0.4 §6.1 / §11.6、レビュー 07 I-01、2026-11-09) ---- *)
$SourceVaultPrincipal::usage =
  "$SourceVaultPrincipal は、いま評価しているコードの主体 (Principal) を表す動的変数。値は
" <>
  "  <|\"Kind\" -> \"OwnerFE\" | \"OwnerCode\" | \"Service\" | \"Model\" | \"MCP\", \"Channel\" -> _, \"Ticket\" -> _|>。
" <>
  "Block で束縛するのは次の 5 か所だけで、それ以外では束縛しない:
" <>
  "  (1) SourceVaultOwnerTicketDialog (FE の所有者操作) が OwnerFE、(2) NBExecuteHeldExpr (ノートで評価する提案コード) が OwnerCode、
" <>
  "  (3) SourceVaultMCPCallTool (MCP クライアント。_mcpClient の自己申告は ClaimedClient に記録するだけ) が MCP、
" <>
  "  (4) claudecode の tool loop (iExecSourceVaultToolCall) が Model、(5) service の hook (iSMSafeHook / issue forward) が Service。
" <>
  "未束縛 (値なし) は最も制限的な Model として扱う (SourceVaultPrincipal[])。webguard の \"Actor\" / DeclareContext、MCP の
" <>
  "authoredBy などの自己申告は、この変数から導く (02 v1.2 P0-12)。同一カーネルのコードがこの変数を書き換えられる限界は
" <>
  "03 表 1.1 の 4 行目のとおり (代入は NBAccess の $NBApprovalSetSymbols で承認対象)。";

SourceVaultPrincipal::usage =
  "SourceVaultPrincipal[] は現在の主体を正規化した Association で返す。$SourceVaultPrincipal が未束縛か不正なら
" <>
  "<|\"Kind\" -> \"Model\", \"Channel\" -> Missing[\"Unbound\"], \"Ticket\" -> Missing[], \"Bound\" -> False|> (fail-closed)。
" <>
  "SourceVaultPrincipal[\"Kind\"] は Kind だけを返す。";

SourceVaultPrincipalOwnerQ::usage =
  "SourceVaultPrincipalOwnerQ[] は現在の主体が所有者 (Kind が OwnerFE か OwnerCode) のとき True。未束縛は False。";

(* ---- security profile (03 v0.4 §5.4 / 7 章 SecurityProfile の最小形、レビュー 07 I-08、2026-11-09) ---- *)
$SourceVaultSecurityProfile::usage =
  "$SourceVaultSecurityProfile は \"production\" (既定) か \"development\"。development は試験専用で、所有者 ticket の
" <>
  "development 発行器 ($SourceVaultOwnerTicketDevelopmentKeyRef、SourceVault_autotrigger.wl) を有効にする。
" <>
  "production でその鍵が設定されていると SourceVaultSecurityProfileCheck[] が Violations に出す。代入は NBAccess の承認対象。";

SourceVaultSecurityProfileCheck::usage =
  "SourceVaultSecurityProfileCheck[] は現在の profile と登録済みの検査 (SourceVaultRegisterSecurityProfileCheck) を評価し、
" <>
  "<|\"Profile\", \"Status\" -> \"OK\" | \"Violations\", \"Violations\" -> {<|\"Code\", \"Severity\", \"Message\", \"Check\"|>..}, \"Checks\"|> を返す。
" <>
  "組み込みの検査: production で development 鍵 ($SourceVaultOwnerTicketDevelopmentKeyRef) が設定されている (Error)、
" <>
  "production で所有者 ticket の鍵 ($SourceVaultOwnerTicketKeyRef) が未設定 (Warning)、profile の値が不正 (Error)。
" <>
  "03 v0.4 7 章の SecurityProfile 部品の前身 (最小形、2026-11-09)。";

SourceVaultRegisterSecurityProfileCheck::usage =
  "SourceVaultRegisterSecurityProfileCheck[name, f] は検査 f[profile] -> {<|\"Code\", \"Severity\" -> \"Error\" | \"Warning\", \"Message\"|>..} を
" <>
  "name で登録する (冪等。モジュールがロード時に呼ぶ)。SourceVaultSecurityProfileCheck[] が評価する。";

SourceVaultSetRoot::usage =
  "SourceVaultSetRoot[key, path] は root 設定を変更する (SourceVault`$SourceVaultRoots を更新)。\n" <>
  "設定変更のみで既存データの移動は行わない (spec v6 §3.9)。移行は別 migration command を使う。";

SourceVaultRootConfigHash::usage =
  "SourceVaultRootConfigHash[] は現在の root 構成の SHA256 hex を返す。\n" <>
  "main kernel と service kernel の root 一致検証 (health check) に使う。";

SourceVaultStorageDir::usage =
  "SourceVaultStorageDir[class] は storage class (\"Raw\"/\"Meta\"/\"Parsed\"/\"Attachments\"/\"Compiled\"/\"LocalState\") の絶対パスを返す。";

$SourceVaultInjectedRoots::usage =
  "$SourceVaultInjectedRoots は service kernel 起動時に run.wls から注入される root snapshot (Association)。\n" <>
  "main kernel では通常未設定。設定時は root 解決で最優先される (start-time snapshot, spec v6 §3.8)。";

$SourceVaultInjectedRootHash::usage =
  "$SourceVaultInjectedRootHash は注入された root 構成の hash。health check で main kernel と比較する。";

(* ---- 開きっぱなしファイルハンドルの列挙 / 明示解放 (Dropbox 競合コピー対策) ---- *)
SourceVaultFileStreams::usage =
  "SourceVaultFileStreams[] は vault 配下 (全 root + mail store) のファイルを指す開きっぱなしの\n" <>
  "stream (InputStream/OutputStream) を列挙する。SourceVaultFileStreams[path] は path\n" <>
  "(ファイルまたはディレクトリ) 配下に限定する。正常時は常に {} (読み書き完了後に stream は残らない)。\n" <>
  "残っていれば Abort / Throw / TimeConstrained 打ち切りが Open〜Close の間に当たったリーク。";

SourceVaultReleaseFileStreams::usage =
  "SourceVaultReleaseFileStreams[] は vault 配下の開きっぱなし stream を全て Close して\n" <>
  "OS ファイルハンドルを解放する (保持中は Dropbox が同期できず conflicted copy の原因になる)。\n" <>
  "SourceVaultReleaseFileStreams[path] は対象をファイル/ディレクトリ配下に限定する。\n" <>
  "戻り値 <|\"Status\",\"Released\",\"Files\"|>。書込み操作の途中では呼ばないこと\n" <>
  "(呼び出し元が使用中の stream も閉じてしまうため、top-level でのみ呼ぶ)。\n" <>
  "オプション \"MinAgeSeconds\" -> n (既定 0) を指定すると、繰り返し呼ぶ間に読み書き位置が\n" <>
  "n 秒以上動いていない stream だけを閉じる。ScheduledTask / polling tick から呼ぶときは必須:\n" <>
  "tick は評価中のメインカーネルに割り込むので、使用中の stream を閉じるとカーネルが落ちる。";

(* ---- digest / snapshot store (§8.2a) ---- *)
SourceVaultCanonicalizeForDigest::usage =
  "SourceVaultCanonicalizeForDigest[assoc, opts] は assoc を digest 用 canonical JSON 文字列に正規化する。\n" <>
  "Association の key を再帰 sort し、DateObject を UTC ISO-8601 文字列化し、揮発 field を除く。\n" <>
  "オプション: \"DropFields\" -> {追加除外 key...}。";

SourceVaultSnapshotDigest::usage =
  "SourceVaultSnapshotDigest[assoc, opts] は canonical JSON の UTF-8 bytes の SHA256 を \"sha256:<hex>\" で返す。";

SourceVaultSaveImmutableSnapshot::usage =
  "SourceVaultSaveImmutableSnapshot[class, assoc, opts] は assoc を immutable snapshot として保存する。\n" <>
  "戻り値 <|\"Status\", \"Ref\", \"Digest\", \"Path\", \"Class\", \"Existed\"|>。\n" <>
  "オプション: \"Alias\" -> aliasName (alias 割当)。同一内容の再保存は idempotent。";

SourceVaultLoadImmutableSnapshot::usage =
  "SourceVaultLoadImmutableSnapshot[ref] は snapshot ref または \"class/alias\" を読み、検証済み assoc を返す。";

(* ---- privacy invariant (phase 1): 不変スナップショットの privacy ---- *)
$SourceVaultDefaultObjectPrivacyLevel::usage =
  "$SourceVaultDefaultObjectPrivacyLevel は privacy 未指定オブジェクトの既定 privacy level (0.85)。\n" <>
  "0.5 のクラウド閾値を超えるため、明示ダウングレードしない限りクラウド sink へ出ない (fail-closed)。";

SourceVaultSnapshotPrivacyLevel::usage =
  "SourceVaultSnapshotPrivacyLevel[ref] は content-addressed 不変スナップショット\n" <>
  "(snapshot:class:hex / class/alias / sv://snapshot/class/hex) の privacy level を返す。\n" <>
  "privacy サイドレコードがあればその Level、無ければ $SourceVaultDefaultObjectPrivacyLevel (0.85)。\n" <>
  "read-only。変更は NBAccess`NBSetSnapshotPrivacyLevel 経由のみ。";

SourceVaultSnapshotPrivacyRecord::usage =
  "SourceVaultSnapshotPrivacyRecord[ref] は不変スナップショットの privacy サイドレコード Association を返す\n" <>
  "(キー Level / Source / Present / Class / Hex / Ref / Encrypted)。未設定でも既定値で返す。";

SourceVaultImmutableSnapshotExistsQ::usage =
  "SourceVaultImmutableSnapshotExistsQ[ref] は不変スナップショット本体がストアに存在するか判定する。";

SourceVaultSetImmutableSnapshotPrivacyLevel::usage =
  "SourceVaultSetImmutableSnapshotPrivacyLevel[ref, level] は不変スナップショットの privacy サイドレコードを\n" <>
  "設定する (本体は不変なので別ファイル)。戻り値 <|\"Status\",\"Ref\",\"OldPrivacyLevel\",\"NewPrivacyLevel\",\"Lowered\",...|>。\n" <>
  "サンクションされた呼び出し経路は NBAccess`NBSetSnapshotPrivacyLevel (承認ゲート付き) のみ。";

SourceVaultReadSnapshot::usage =
  "SourceVaultReadSnapshot[id] は SourceVaultLoadImmutableSnapshot の別名。";

SourceVaultVerifyImmutableSnapshot::usage =
  "SourceVaultVerifyImmutableSnapshot[ref] は保存済み snapshot の digest を再計算して整合を返す。";

SourceVaultAllocateSnapshotAlias::usage =
  "SourceVaultAllocateSnapshotAlias[class, alias, ref, opts] は alias -> ref を割り当てる。\n" <>
  "同 alias に異なる ref を割り当てようとすると NameCollision で拒否する (idempotent)。";

(* ---- lock primitive (§17.12.2) ---- *)
SourceVaultTryLock::usage =
  "SourceVaultTryLock[lockName, opts] は atomic directory creation で lock を一度だけ試みる。\n" <>
  "戻り値 <|\"Acquired\" -> True|False, \"Handle\", \"Reason\", ...|>。\n" <>
  "オプション: \"TTLSeconds\" (既定 30)。同一 host の期限切れ lock は自動回収する。";

SourceVaultWithLock::usage =
  "SourceVaultWithLock[lockName, body, opts] は lock を取得して body を評価し、必ず lock を解放する。\n" <>
  "取得できなければ Failure[\"LockTimeout\", ...] を返す。body は lock 取得まで評価されない。\n" <>
  "オプション: \"TimeoutSeconds\" (既定 5), \"TTLSeconds\" (既定 30)。";

SourceVaultReleaseLock::usage =
  "SourceVaultReleaseLock[handle] は SourceVaultTryLock が返した lock handle を解放する。";

SourceVaultRecoverLocks::usage =
  "SourceVaultRecoverLocks[opts] は同一 host の期限切れ (stale) lock を回収する。\n" <>
  "異 host の lock は回収せず NeedsOperatorRecovery として報告する。";

(* ---- event log (§17.12.5) ---- *)
SourceVaultAppendEvent::usage =
  "SourceVaultAppendEvent[event, opts] は event を append-only event directory に one-event-one-file で commit する。\n" <>
  "EventID が無ければ \"evt:\"<>CreateUUID[] を付与し、Digest と CreatedAtUTC を補う。\n" <>
  "同一 EventID の再 commit は digest 一致なら idempotent 成功、不一致なら EventIdCollision。";

SourceVaultTransactionLog::usage =
  "SourceVaultTransactionLog[opts] は event directory の event を新しい順に返す。\n" <>
  "オプション: \"Limit\" (既定 100), \"EventClass\" -> filter, " <>
  "\"Since\" -> \"YYYY-MM-DD\" (CreatedAtUTC の日付がこの日以降の event だけ。古い日付フォルダを読まない。既定 All)。";

(* ---- blob commit (§17.12.6) ---- *)
SourceVaultCommitBlob::usage =
  "SourceVaultCommitBlob[data, opts] は ByteArray / String を content-addressed blob として create-only で保存する。\n" <>
  "戻り値 <|\"Status\", \"Hash\", \"BlobRef\", \"Path\", \"Existed\"|>。hash 不一致の既存 blob は Corruption で fail-closed。\n" <>
  "オプション: \"Meta\" -> assoc (meta.json に保存)、\"AtRestClass\" -> \"Blob\" (既定。保存時の暗号化の分類)。" <>
  "所有者が「暗号化しない」と決めた分類 (SourceVaultAtRestExemptClassQ が True。今は卒論関連の \"ThesisBlob\") を渡すと、" <>
  "暗号化する blobs/ とは別の置き場 openblobs/ に平文で書く。それ以外の名前は \"Blob\" と同じ扱い (暗号化の強制に従う)。";

SourceVaultBlobRefs::usage =
  "SourceVaultBlobRefs[hash, opts] は blob hash を参照する snapshot / event を走査して参照元を返す。";

SourceVaultReadBlob::usage =
  "SourceVaultReadBlob[hashOrRef] は content-addressed blob を読み、hash 検証済み bytes を返す (SourceVaultCommitBlob の読み出し対)。\n" <>
  "hashOrRef: \"blob:sha256:<hex>\" | \"sha256:<hex>\" | <hex64> | \"sv://hash/sha256/<hex>\"。\n" <>
  "戻り値 <|\"Status\",\"Hash\",\"Bytes\"->ByteArray,\"Path\",\"Meta\"|>。読み出し時に hash を再計算し不一致は Corruption で fail-closed。\n" <>
  "暗号化しない分類の置き場 (openblobs/) に同じ hash があればそちらを読む (解錠が要らない。\"Open\" -> True)。\n" <>
  "main kernel 用 storage primitive であり MCP / 低trust へは公開しない。";

SourceVaultResolveArtifactContent::usage =
  "SourceVaultResolveArtifactContent[uriOrId, opts] は deposit 済み artifact (sv://artifact/<id> / <id> / sv://hash/sha256/<hex>) の\n" <>
  "内容を PrivacyLevel 付きで解決する main-kernel sanctioned reader。生データを PrivacyLevel なしで返すことはなく、\n" <>
  "PrivacyLevel 欠落は fail-closed で既定値になる。サンクションされた表示経路は NBAccess`NBInsertArtifactCell\n" <>
  "(privacy marking 付きノートブック表示) であり、MCP / 低trust projection へは公開しない。\n" <>
  "戻り値 <|Status, ArtifactId, Ref, MediaKind(\"Image\"|\"Video\"|\"Text\"|\"Binary\"), MediaType, PrivacyLevel,\n" <>
  "Bytes|Text, File, Filename|>。opts: \"Materialize\" -> Automatic (Video/Binary のみ vault 内 materialized/ へファイル化) | True | False。";

$SourceVaultRateLimits::usage =
  "$SourceVaultRateLimits は SourceVaultRateLimit の key 別設定 (<|key -> <|\"Limit\",\"WindowSeconds\"|>|>)。\n" <>
  "既定: Ingest 120/h, ComfyUISubmit 60/h, Default 600/h。過剰実行 (runaway loop / LLM 生成コードの暴走) 対策。";

SourceVaultRateLimit::usage =
  "SourceVaultRateLimit[key] は key の sliding-window 実行回数を記録し、上限内なら <|\"Allowed\"->True,...|> を、\n" <>
  "超過なら <|\"Allowed\"->False, \"Count\", \"Limit\", \"WindowSeconds\"|> を返す (カーネル内 in-memory)。\n" <>
  "高コスト/副作用のある公開関数 (SourceVaultIngest, SourceVaultComfyUIQueuePrompt 等) が entry で呼ぶ。\n" <>
  "NBAccess の trusted-package head 免除 (SourceVault* 承認不要) に対する実行時の防波堤。";

(* ---- pointer (§17.12.7) ---- *)
SourceVaultAtomicUpdatePointer::usage =
  "SourceVaultAtomicUpdatePointer[name, value, opts] は pointer を更新する。\n" <>
  "内部では active-pointer lock の下で pointer event を追加し、active.json cache を更新する。\n" <>
  "戻り値 <|\"Status\", \"Name\", \"Sequence\", \"Value\", \"EventRef\"|>。";

SourceVaultPointerReplay::usage =
  "SourceVaultPointerReplay[name, opts] は pointer event を replay し、最大 Sequence の検証済み値を返す。\n" <>
  "戻り値 <|\"Status\", \"Value\", \"Sequence\", \"EventCount\", \"CacheConsistent\"|>。";

SourceVaultPointerHistory::usage =
  "SourceVaultPointerHistory[name] は pointer の検証済み event 履歴を Sequence 昇順で返す。\n" <>
  "各要素 <|\"Sequence\", \"Value\", \"CreatedAtUTC\"|>。rollback 等で前版を辿るのに使う。";

(* ---- GC / retention (§17.12.10) ---- *)
SourceVaultGCGracePeriod::usage =
  "SourceVaultGCGracePeriod[] は in-flight blob 保護の既定 grace period (秒) を返す。";

SourceVaultGCDryRun::usage =
  "SourceVaultGCDryRun[opts] は削除せずに GC 候補 blob を報告する。SourceVaultRunGC[\"ConfirmDelete\"->False] と同じ。";

SourceVaultRunGC::usage =
  "SourceVaultRunGC[opts] は未参照かつ retention 期限切れの blob を回収する。\n" <>
  "既定は dry-run。実削除には \"ConfirmDelete\" -> True が必要。\n" <>
  "grace period 内の blob / in-flight write / replay 失敗 vault は削除しない (fail-closed)。";

SourceVaultRetentionPlan::usage =
  "SourceVaultRetentionPlan[scope, opts] は blob 群の参照状態と retention 判定の計画を返す (削除しない)。";

(* ---- consistency / test (§17.12.11) ---- *)
SourceVaultCheckVaultConsistency::usage =
  "SourceVaultCheckVaultConsistency[opts] は vault の不変条件を検査し報告を返す。\n" <>
  "検査: event digest 一致 / EventID 一意 / pointer sequence 単調 / cache 整合 / blob hash 整合 / orphan tmp / stale lock。";

SourceVaultConcurrentWriteTest::usage =
  "SourceVaultConcurrentWriteTest[opts] は append / blob / pointer の並行書込と idempotency / collision 検出を検証する。\n" <>
  "オプション: \"Processes\" (既定 2), \"PerProcessEvents\" (既定 100), \"Parallel\" -> True|False。\n" <>
  "戻り値に Passed と不変条件チェック結果を含む。";

Begin["`CorePrivate`"]

(* このファイルの絶対パス (subkernel から再 Get するため) *)
$coreFile = Replace[$InputFileName, Except[_String?(StringLength[#] > 0 &)] :> Missing["Unknown"]];

(* ============================================================
   基本ヘルパ
   ============================================================ *)

iEnsureDir[d_String] := (
  If[! DirectoryQ[d], Quiet @ CreateDirectory[d, CreateIntermediateDirectories -> True]];
  d
);

(* 文字列を UTF-8 bytes として書く (BOM / encoding 事故回避)。
   WithCleanup で Abort / TimeConstrained 打ち切り時も Close を保証 (handle リーク防止)。 *)
iWriteStringUTF8[path_String, str_String] := Module[{strm},
  iEnsureDir[DirectoryName[path]];
  strm = Quiet @ OpenWrite[path, BinaryFormat -> True];
  If[Head[strm] =!= OutputStream, Return[$Failed]];
  WithCleanup[
    BinaryWrite[strm, StringToByteArray[str, "UTF-8"]],
    Quiet @ Close[strm]];
  path
];

(* 2026-12-29: str が最後まで書けたか (大きさが UTF-8 の byte 数と同じか)。iWriteStringUTF8 は BinaryWrite が途中で
   失敗しても path を返すので、書けたかどうかが大事な書き手はこれも確かめる。ファイルが無ければ False。 *)
iWroteAllQ[path_String, str_String] :=
  FileExistsQ[path] && Quiet[FileByteCount[path]] === Length[StringToByteArray[str, "UTF-8"]];

(* 2026-11-14: 毎回新しく開いたストリームで読む。ReadByteArray[パス] は、同じファイルを開いたままのストリームが
   カーネルにあると、それを使い回して今の位置から読み、欠けた内容を返す。大きさが FileByteCount と一致しなければ $Failed。 *)
iReadFileFresh[path_String] := Module[{s, b},
  s = Quiet @ Check[OpenRead[path, BinaryFormat -> True], $Failed];
  If[Head[s] =!= InputStream, Return[$Failed]];
  b = WithCleanup[Quiet @ ReadByteArray[s], Close[s]];
  If[b === EndOfFile, b = StringToByteArray["", "UTF-8"]];
  If[ByteArrayQ[b] && Length[b] === Quiet @ Check[FileByteCount[path], -1], b, $Failed]];

iReadStringUTF8[path_String] := Module[{b},
  b = iReadFileFresh[path];
  If[ByteArrayQ[b], ByteArrayToString[b, "UTF-8"], $Failed]
];

(* SHA256 hex (modern standard form) *)
iSHA256Hex[ba_ByteArray] := ToLowerCase @ Hash[ba, "SHA256", "HexString"];
iSHA256Hex[s_String] := iSHA256Hex[StringToByteArray[s, "UTF-8"]];

(* DateObject -> UTC ISO-8601 文字列 *)
iUTCString[d_DateObject] := Module[{u},
  u = Quiet @ TimeZoneConvert[d, 0];
  If[Head[u] =!= DateObject, u = d];
  DateString[u, {"Year", "-", "Month", "-", "Day", "T",
     "Hour", ":", "Minute", ":", "Second", "Z"}]
];
iUTCNow[] := iUTCString[Now];

(* UTC 文字列を path 用に安全化 (: を - に) *)
iSafeStamp[s_String] := StringReplace[s, {":" -> "-"}];

(* JSON encode / decode。canonical 用に必ず使う。
   RawJSON が encode できない None / Missing / DateObject を安全化する
   (option 既定値の None などが record に紛れても落ちないように)。 *)
iJSONSafe[x_] := Which[
  x === None, Null,
  Head[x] === Missing, Null,
  Head[x] === DateObject, iUTCString[x],
  AssociationQ[x], Association @ KeyValueMap[#1 -> iJSONSafe[#2] &, x],
  ListQ[x], iJSONSafe /@ x,
  True, x];
(* utf8fix: ExportString["RawJSON"] の戻り値は UTF-8 byte の Latin-1 表現
   (1 byte = 1 文字) なので、そのまま iWriteStringUTF8 へ渡すと二重 encode で
   file が文字化けする。ExportByteArray / ImportByteArray 経由にして
   iToJSON は常に「本物の文字を持つ WL 文字列」を返す。
   digest (iSHA256Hex) もこの文字列基準 = 素の UTF-8 bytes 基準になる。 *)
iToJSON[expr_] := Quiet @ Check[
  ByteArrayToString[
    ExportByteArray[iJSONSafe[expr], "RawJSON", "Compact" -> True], "UTF-8"],
  $Failed];
iFromJSON[str_String] := Quiet @ Check[
  ImportByteArray[StringToByteArray[str, "UTF-8"], "RawJSON"], $Failed];

(* root 解決 (§5.4 fail-closed: 推測 fallback しない) *)
iResolveRoot[] := Module[{r},
  r = SourceVault`$SourceVaultCoreRoot;
  If[! StringQ[r] || StringLength[r] == 0,
    r = Quiet @ SourceVault`$SourceVaultRoots["PrivateVault"]];
  If[! StringQ[r] || StringLength[r] == 0,
    Return[Failure["SourceVaultCoreRootUnresolved", <|
      "MessageTemplate" -> "core storage root が未解決です。$SourceVaultCoreRoot を設定するか SourceVaultInitialize を実行してください。"
    |>]]];
  iEnsureDir[r];
  r
];

(* public accessor *)
SourceVaultCoreRoot[] := iResolveRoot[];

(* ---- root registry / resolver (spec v6 §3.4) ----
   薄いアクセサ: 注入値 (service kernel) を最優先し、無ければ bootstrap が
   設定した SourceVault`$SourceVaultRoots (main kernel) を読む。core 自身は
   dropbox 解決ロジックを持たないため、main/service で同一規則になり drift しない。
   どちらも未設定なら空 association を返す (fail-soft; 呼び出し側で Missing 扱い)。 *)
SourceVaultRootAssociation[] := Module[{inj, boot},
  inj = SourceVault`$SourceVaultInjectedRoots;
  If[AssociationQ[inj], Return[inj]];
  boot = SourceVault`$SourceVaultRoots;
  If[AssociationQ[boot], Return[boot]];
  <||>
];

SourceVaultResolveRoots[] := SourceVaultRootAssociation[];

SourceVaultRoot[key_String] :=
  Lookup[SourceVaultRootAssociation[], key, Missing["NotResolved", key]];

(* Inc0-b (03 v0.4 §2.1, 2026-11-09): MachineTag の表記を 1 か所に。以前は claudecode の spool が
   小文字、diagnostics / issues が大小文字保持で、同じ機が 2 つの名前で記録されていた。
   各モジュールの private 実装 (iSVDiagMachineTag / iSVISMachineTag / iClaudeDiagMachineTag) は
   core がロード済みならここへ委譲し、単体ロード時だけ同じ式を自前で持つ。 *)
SourceVaultMachineTag[name_String] := StringReplace[name,
  Except[LetterCharacter | DigitCharacter | "-" | "_"] .. -> "-"];
SourceVaultMachineTag[] := SourceVaultMachineTag[ToString[$MachineName]];

(* ULID (03 v0.4 §4.1、2026-11-09 第 3 週): 48 bit の UNIX ミリ秒 + 80 bit の乱数、Crockford base32 26 文字。
   ミリ秒は UnixTime[] (整数秒、UTC) + AbsoluteTime[] の小数部。同じミリ秒内の単調性は保証しない (ULID 仕様の任意項目)。 *)
$iSVCrockford = Characters["0123456789ABCDEFGHJKMNPQRSTVWXYZ"];
iSVCrockford[n_Integer, len_Integer] := StringJoin @ $iSVCrockford[[IntegerDigits[Max[n, 0], 32, len] + 1]];
SourceVaultULID[] := iSVCrockford[UnixTime[]*1000 + Floor[1000*FractionalPart[AbsoluteTime[]]], 10] <>
  iSVCrockford[RandomInteger[{0, 2^80 - 1}], 16];

(* ---- principal (I-01, 2026-11-09): 読み出しだけ。束縛は 5 つの束縛点が Block で行う。 ---- *)
$iSVPrincipalKinds = {"OwnerFE", "OwnerCode", "Service", "Model", "MCP"};
iSVPrincipalDefault[] := <|"Kind" -> "Model", "Channel" -> Missing["Unbound"], "Ticket" -> Missing[], "Bound" -> False|>;
SourceVaultPrincipal[] := Module[{p},
  p = If[ValueQ[$SourceVaultPrincipal], $SourceVaultPrincipal, Missing["Unbound"]];
  If[! AssociationQ[p] || ! MemberQ[$iSVPrincipalKinds, Lookup[p, "Kind", None]],
    Return[iSVPrincipalDefault[]]];
  Join[<|"Channel" -> Missing["Unknown"], "Ticket" -> Missing[]|>, p, <|"Bound" -> True|>]];
SourceVaultPrincipal["Kind"] := Lookup[SourceVaultPrincipal[], "Kind", "Model"];
SourceVaultPrincipal[key_String] := Lookup[SourceVaultPrincipal[], key, Missing["KeyAbsent", key]];
SourceVaultPrincipalOwnerQ[] := MemberQ[{"OwnerFE", "OwnerCode"}, SourceVaultPrincipal["Kind"]];

(* ---- security profile (I-08, 2026-11-09): 最小形 ---- *)
If[! StringQ[$SourceVaultSecurityProfile], $SourceVaultSecurityProfile = "production"];
If[! AssociationQ[$iSVSecurityProfileChecks], $iSVSecurityProfileChecks = <||>];
SourceVaultRegisterSecurityProfileCheck[name_String, f_] := ($iSVSecurityProfileChecks[name] = f; name);
SourceVaultRegisterSecurityProfileCheck[___] := $Failed;
iSVSecurityProfileValue[] :=
  If[MemberQ[{"production", "development"}, $SourceVaultSecurityProfile], $SourceVaultSecurityProfile, "production"];
(* 組み込みの検査。所有者 ticket の鍵変数は SourceVault_autotrigger.wl が定義する公開記号 (ここでは名前を参照するだけ)。 *)
iSVBuiltinSecurityProfileChecks[prof_String] := Join[
  If[! MemberQ[{"production", "development"}, $SourceVaultSecurityProfile],
    {<|"Code" -> "InvalidSecurityProfile", "Severity" -> "Error",
       "Message" -> "$SourceVaultSecurityProfile must be \"production\" or \"development\" (treated as production)."|>}, {}],
  If[prof === "production" && StringQ[SourceVault`$SourceVaultOwnerTicketDevelopmentKeyRef] &&
      SourceVault`$SourceVaultOwnerTicketDevelopmentKeyRef =!= "",
    {<|"Code" -> "DevelopmentTicketKeyInProduction", "Severity" -> "Error",
       "Message" -> "$SourceVaultOwnerTicketDevelopmentKeyRef is set while the security profile is production; the development ticket issuer must not exist in production (03 v0.4 5.4, review 07 I-08)."|>}, {}],
  If[prof === "production" && ! (StringQ[SourceVault`$SourceVaultOwnerTicketKeyRef] && SourceVault`$SourceVaultOwnerTicketKeyRef =!= ""),
    {<|"Code" -> "OwnerTicketKeyUnset", "Severity" -> "Warning",
       "Message" -> "$SourceVaultOwnerTicketKeyRef is not set; owner tickets cannot be issued until the owner registers the HMAC key (SourceVaultOwnerTicketDialog)."|>}, {}]];
SourceVaultSecurityProfileCheck[] := Module[{prof = iSVSecurityProfileValue[], v},
  v = Join[
    Append[#, "Check" -> "Builtin"] & /@ iSVBuiltinSecurityProfileChecks[prof],
    Flatten[KeyValueMap[Function[{nm, f}, Module[{r = Quiet @ Check[f[prof], $Failed]},
        If[ListQ[r], Append[#, "Check" -> nm] & /@ Select[r, AssociationQ],
          {<|"Code" -> "CheckFailed", "Severity" -> "Error",
             "Message" -> "security profile check " <> nm <> " failed to evaluate", "Check" -> nm|>}]]],
      $iSVSecurityProfileChecks]]];
  <|"Profile" -> prof,
    "Status" -> If[AnyTrue[v, Lookup[#, "Severity", "Error"] === "Error" &], "Violations", "OK"],
    "Violations" -> v, "Checks" -> 1 + Length[$iSVSecurityProfileChecks]|>];

(* 設定変更のみ。データ移行は行わない (spec v6 §3.9)。注入値がある service kernel では
   restart / reload まで反映されない点に注意 (spec v6 §3.8)。 *)
SourceVaultSetRoot[key_String, path_String] := Module[{cur},
  cur = SourceVault`$SourceVaultRoots;
  If[! AssociationQ[cur], cur = <||>];
  SourceVault`$SourceVaultRoots = Append[cur, key -> path];
  path
];

SourceVaultRootConfigHash[] := Module[{a = SourceVaultRootAssociation[]},
  If[! AssociationQ[a] || Length[a] == 0,
    "",
    Hash[KeySort[a], "SHA256", "HexString"]]
];

SourceVaultStorageDir[class_String] := Module[{pv},
  If[class === "LocalState", Return[SourceVaultRoot["LocalState"]]];
  pv = SourceVaultRoot["PrivateVault"];
  If[! StringQ[pv],
    Return[Failure["SourceVaultRootUnresolved", <|"Key" -> "PrivateVault"|>]]];
  Switch[class,
    "Raw",         FileNameJoin[{pv, "raw", "by-hash"}],
    "Meta",        FileNameJoin[{pv, "raw", "meta"}],
    "Parsed",      FileNameJoin[{pv, "parsed"}],
    "Attachments", FileNameJoin[{pv, "attachments"}],
    "Compiled",    FileNameJoin[{pv, "compiled", "public"}],
    _,             Failure["SourceVaultUnknownStorageClass", <|"Class" -> class|>]
  ]
];

(* ---- 開きっぱなしファイルハンドルの列挙 / 明示解放 ----
   実測 (2026-07-16): WL のメッセージ系失敗は評価を止めないので Close まで到達するが、
   Abort / Throw / TimeConstrained 打ち切りが Open〜Close の間に当たると stream が
   カーネル終了まで残る。開いた write ハンドルは Dropbox 同期を止め、複数マシンが
   同じ shard を書く mail store 等で conflicted copy を生む (kernel kill で一斉同期
   する現象の正体)。ここで Streams[] を走査して vault 配下の stray stream を Close する。
   呼び出しは top-level のみ (書込み中の呼び出し元 stream も閉じるため)。

   2026-11-02: tick は「境界」ではない。ScheduledTask は評価中のメインカーネルに割り込むので、
   ReadByteArray の途中の stream を tick から Close すると復帰後にカーネルが落ちる
   (WolframRTL_Kernel.dll の AV。診断 tick の StrayStreamsReleased と同じ秒に 3 回クラッシュ)。
   tick からは "MinAgeSeconds" を付けて、位置が動かないまま残っている stream だけを閉じる。 *)

iStreamPathCanon[p_String] := Module[{e},
  e = Quiet @ Check[ExpandFileName[p], p];
  If[! StringQ[e], e = p];
  If[$OperatingSystem === "Windows",
    ToLowerCase @ StringReplace[e, "/" -> "\\"], e]];

iVaultStreamPrefixes[] := Module[{roots, extras},
  roots = Values @ SourceVaultRootAssociation[];
  extras = {SourceVault`$SourceVaultCoreRoot,
    SourceVault`$SourceVaultMailStoreRoot,
    If[Length[DownValues[SourceVault`SourceVaultMailStoreRoot]] > 0,
      Quiet @ Check[SourceVault`SourceVaultMailStoreRoot[], $Failed], $Failed]};
  DeleteDuplicates[iStreamPathCanon /@
    Select[Join[roots, extras], StringQ[#] && StringLength[#] > 0 &]]];

iStreamUnderQ[st_, prefixes_List] := Module[{n = First[st, ""], c},
  If[! StringQ[n] || n === "" || MemberQ[{"stdout", "stderr"}, n], Return[False]];
  c = iStreamPathCanon[n];
  AnyTrue[prefixes, (c === # || StringStartsQ[c, # <> $PathnameSeparator]) &]];

SourceVaultFileStreams[] :=
  Select[Streams[], iStreamUnderQ[#, iVaultStreamPrefixes[]] &];
SourceVaultFileStreams[prefix_String] :=
  With[{p = iStreamPathCanon[prefix]}, Select[Streams[], iStreamUnderQ[#, {p}] &]];

iReleaseStreams[sts_List] := (
  Quiet[Close /@ sts];
  <|"Status" -> "OK", "Released" -> Length[sts],
    "Files" -> DeleteDuplicates[First[#, ""] & /@ sts]|>);

If[! AssociationQ[$iStreamWatch], $iStreamWatch = <||>];

(* sts のうち、読み書き位置が minAge 秒以上変わっていないものを返す。初回に見た stream は
   経過 0 秒なので必ず除外される。範囲外 (prefix 指定時の他 stream) の記録は保持し、
   閉じられた stream の記録だけ落とす。 *)
iStreamsIdleFor[sts_List, minAge_] := Module[{now = AbsoluteTime[], live = Streams[], watch},
  If[! (NumericQ[minAge] && minAge > 0), Return[sts, Module]];
  watch = KeySelect[$iStreamWatch, MemberQ[live, #] &];
  Scan[
    Function[st,
      With[{pos = Quiet @ Check[StreamPosition[st], None], prev = Lookup[watch, st, None]},
        If[! AssociationQ[prev] || prev["Position"] =!= pos,
          watch[st] = <|"Since" -> now, "Position" -> pos|>]]],
    sts];
  $iStreamWatch = watch;
  Select[sts, now - watch[#]["Since"] >= minAge &]];

Options[SourceVaultReleaseFileStreams] = {"MinAgeSeconds" -> 0};
SourceVaultReleaseFileStreams[opts : OptionsPattern[]] :=
  iReleaseStreams[iStreamsIdleFor[SourceVaultFileStreams[], OptionValue["MinAgeSeconds"]]];
SourceVaultReleaseFileStreams[prefix_String, opts : OptionsPattern[]] :=
  iReleaseStreams[iStreamsIdleFor[SourceVaultFileStreams[prefix], OptionValue["MinAgeSeconds"]]];

iSub[parts__] := Module[{r = iResolveRoot[]},
  If[FailureQ[r], r, FileNameJoin[{r, parts}]]
];

(* 一時ファイルのパス (2026-12-29): ふだんは <パス>.tmp.<番号>.<8 桁>。それが Windows のパスの上限 (259 字) に近いときは、
   同じフォルダの短い名前 .tmp.<8 桁> にする (SourceVault_nbenc.wl の iNBETmpPathFor と同じ考え。同じフォルダなので改名は効く)。
   短い名前もファイル名に ".tmp." を含み ".json" / ".blob" で終わらないので、一覧には入らず、残骸 (OrphanTmp) としては数えられる *)
$iMaxTmpPathLength = 255;
iTmpName[target_String] := With[{r = StringTake[CreateUUID[], 8]},
  With[{t = target <> ".tmp." <> ToString[$ProcessID] <> "." <> r},
    If[StringLength[t] <= $iMaxTmpPathLength, t, FileNameJoin[{DirectoryName[target], ".tmp." <> r}]]]];

(* create-only commit: target が無ければ rename、有れば既存とみなす。
   Windows の RenameFile は宛先存在時に失敗する (= create-only セマンティクスに合致, §17.12.6) *)
iCommitCreateOnly[tmp_String, target_String] := Module[{r},
  iEnsureDir[DirectoryName[target]];
  If[FileExistsQ[target], Return["Exists"]];
  r = Quiet @ RenameFile[tmp, target, OverwriteTarget -> False];
  Which[
    StringQ[r] || r === target, "Created",
    FileExistsQ[target], "Exists",  (* race: 別 process が先に作った *)
    True, "Failed"
  ]
];

(* ---- 保存時の暗号化 (SourceVault_atrest.wl) への弱結合 (2026-11-14) ----
   暗号化したファイルは「元の名前 + .sve」。読み手は .sve があれば atrest で検証して復号し、平文に黙って戻らない。
   書き手は $SourceVaultAtRestEnforce に入った鍵の組の分類だけを暗号化する (atrest が無ければ平文のまま = 従来どおり)。 *)
iSVARAvailable[] := Length[DownValues[SourceVault`SourceVaultAtRestReadBytes]] > 0;
iSVARShould[path_String, class_String] :=
  iSVARAvailable[] && TrueQ[Quiet @ SourceVault`SourceVaultAtRestShouldEncryptQ[path, class]];
iSVAREncQ[path_String] := FileExistsQ[path <> ".sve"];
iSVARAnyQ[path_String] := FileExistsQ[path] || FileExistsQ[path <> ".sve"];
iSVARNotLoaded[] := Failure["AtRestNotLoaded", <|"MessageTemplate" ->
  "暗号化したファイル (.sve) を読むには SourceVault_atrest.wl が要ります。"|>];
(* ByteArray | Missing["NotFound"] | Failure | $Failed *)
iSVARReadBytes[path_String] := Which[
  iSVAREncQ[path], If[iSVARAvailable[], SourceVault`SourceVaultAtRestReadBytes[path], iSVARNotLoaded[]],
  FileExistsQ[path], iReadFileFresh[path],
  True, Missing["NotFound"]];
(* String | Failure | $Failed (平文だけなら従来の iReadStringUTF8 と同じ) *)
iSVARReadString[path_String] := Module[{b},
  If[! iSVAREncQ[path], Return[iReadStringUTF8[path]]];
  b = iSVARReadBytes[path];
  If[ByteArrayQ[b], ByteArrayToString[b, "UTF-8"], b]];
(* 暗号化して書く。Failure なら平文には戻らない。 *)
iSVARWrite[path_String, bytes_ByteArray, class_String, pl_ : Automatic] :=
  SourceVault`SourceVaultAtRestWriteBytes[path, bytes, class, "PL" -> pl];
(* dir 以下の論理名 (平文と .sve を 1 つに、.sve を外した名前) *)
iSVARFileNames[pat_String, dir_String, lv_ : Infinity] :=
  DeleteDuplicates[StringReplace[#, RegularExpression["\\.sve$"] -> ""] & /@
    Select[Join[FileNames[pat, dir, lv], FileNames[pat <> ".sve", dir, lv]], ! StringContainsQ[FileNameTake[#], ".tmp."] &]];

$pid := $ProcessID;
$host := $MachineName;

(* ============================================================
   §8.2a  Digest / Canonicalization
   ============================================================ *)

$volatileFields = {
  "CreatedAtUTC", "StoredAtUTC", "CreatedBy", "BuildHost",
  "RuntimeResolved", "LocalPath", "ResolvedCredential",
  "ProcessID", "LastAccessedAtUTC", "Digest"
};

iCanonical[x_, drop_List] := Which[
  AssociationQ[x],
    KeySort @ Association @ KeyValueMap[
      Function[{k, v}, k -> iCanonical[v, drop]],
      KeyDrop[x, drop]],
  ListQ[x],
    Function[e, iCanonical[e, drop]] /@ x,
  Head[x] === DateObject,
    iUTCString[x],
  True, x
];

Options[SourceVaultCanonicalizeForDigest] = {"DropFields" -> {}};
SourceVaultCanonicalizeForDigest[assoc_Association, OptionsPattern[]] := Module[
  {drop, canon, json},
  drop = Union[$volatileFields, OptionValue["DropFields"]];
  canon = iCanonical[assoc, drop];
  json = iToJSON[canon];
  If[! StringQ[json],
    Return[Failure["CanonicalizeFailed", <|
      "MessageTemplate" -> "canonical JSON への変換に失敗しました。"|>]]];
  json
];

Options[SourceVaultSnapshotDigest] = Options[SourceVaultCanonicalizeForDigest];
SourceVaultSnapshotDigest[assoc_Association, opts:OptionsPattern[]] := Module[{json},
  json = SourceVaultCanonicalizeForDigest[assoc, opts];
  If[FailureQ[json], Return[json]];
  "sha256:" <> iSHA256Hex[json]
];

iBareDigest[d_String] := StringReplace[d, "sha256:" -> ""];

(* ============================================================
   §8.2a  Immutable snapshot store
   ============================================================ *)

iSnapshotPath[class_String, digestHex_String] :=
  iSub["snapshots", class, StringTake[digestHex, 2], digestHex <> ".json"];

(* 2026-12-29: alias 名をファイル名にする。Windows ではコロン (文字コード 58) が代替データストリームの区切りになり、
   svlatency:<id> のような alias はファイルにならず保存されなかった。ファイル名に使えない文字 (32 未満の制御文字と
   34 42 47 58 60 62 63 92 124) と、符号の印にするパーセント (37) だけを、% と大文字 2 桁の 16 進にする (コロンは %3A)。
   ほかの文字 (日本語を含む) はそのままなので、これらを含まない alias のファイル名は従来と同じ。記録の "Alias" は元の名前。 *)
iAliasFileName[alias_String] := StringJoin[
  If[# < 32 || MemberQ[{34, 37, 42, 47, 58, 60, 62, 63, 92, 124}, #],
    "%" <> ToUpperCase[IntegerString[#, 16, 2]], FromCharacterCode[#]] & /@ ToCharacterCode[alias]];

iAliasPath[class_String, alias_String] :=
  iSub["snapshot-alias", class, iAliasFileName[alias] <> ".ref.json"];

Options[SourceVaultSaveImmutableSnapshot] = {"Alias" -> None, "AliasOverwrite" -> False};
SourceVaultSaveImmutableSnapshot[class_String, assoc_Association, OptionsPattern[]] := Module[
  {digest, hex, path, ref, stored, json, status, aliasName, aliasRes, arWrite},
  digest = SourceVaultSnapshotDigest[assoc];
  If[FailureQ[digest], Return[digest]];
  hex = iBareDigest[digest];
  path = iSnapshotPath[class, hex];
  If[FailureQ[path], Return[path]];
  ref = "snapshot:" <> class <> ":" <> hex;
  (* 保存内容: 元 assoc に SnapshotClass / Digest / StoredAtUTC を付与する。
     これらは digest 計算対象外 (verify 時に KeyDrop して元 assoc を復元できる)。
     元 assoc の key は一切書き換えない (ObjectClass 等は assoc 側が持つ)。 *)
  stored = Join[assoc, <|
    "SnapshotClass" -> class,
    "Digest" -> digest,
    "StoredAtUTC" -> iUTCNow[]|>];
  Which[
    iSVARAnyQ[path],
    status = "Existed",
    (* 2026-11-14: 分類の鍵の組が強制されていれば暗号化して書く (平文は書かない) *)
    iSVARShould[path, class],
    json = iToJSON[stored];
    If[! StringQ[json], Return[Failure["JSONEncodeFailed", <|"Class" -> class|>]]];
    arWrite = iSVARWrite[path, StringToByteArray[json, "UTF-8"], class,
      With[{p = Lookup[assoc, "PrivacyLevel", Automatic]}, If[NumericQ[p], p, Automatic]]];
    If[FailureQ[arWrite], Return[arWrite]];
    status = "Created",
    True,
    json = iToJSON[stored];
    If[! StringQ[json], Return[Failure["JSONEncodeFailed", <|"Class" -> class|>]]];
    Module[{tmp = iTmpName[path], c},
      If[FailureQ[iWriteStringUTF8[tmp, json]],
        Return[Failure["WriteFailed", <|"Path" -> tmp|>]]];
      c = iCommitCreateOnly[tmp, path];
      Quiet @ If[FileExistsQ[tmp], DeleteFile[tmp]];
      status = If[c === "Failed", Return[Failure["CommitFailed", <|"Path" -> path|>]], "Created"]
    ]
  ];
  aliasName = OptionValue["Alias"];
  If[StringQ[aliasName],
    aliasRes = SourceVaultAllocateSnapshotAlias[class, aliasName, ref,
      "Overwrite" -> TrueQ[OptionValue["AliasOverwrite"]]];
    If[FailureQ[aliasRes], Return[aliasRes]]
  ];
  <|"Status" -> "OK", "Ref" -> ref, "Digest" -> digest, "Path" -> path,
    "Class" -> class, "Existed" -> (status === "Existed")|>
];

Options[SourceVaultAllocateSnapshotAlias] = {"Overwrite" -> False};
SourceVaultAllocateSnapshotAlias[class_String, alias_String, ref_String, OptionsPattern[]] := Module[
  {path, existing, rec, json, tmp, written, commit, same = False, collision, existedBefore = False, updated = False},
  collision[] := Failure["NameCollision", <|
    "MessageTemplate" -> "alias `1` は既に別 ref に割り当て済みです ( \"Overwrite\"->True で張り替え可 )。",
    "Alias" -> alias, "Existing" -> If[AssociationQ[existing], Lookup[existing, "Ref"], Missing["Unreadable"]],
    "Requested" -> ref|>];
  path = iAliasPath[class, alias];
  If[FailureQ[path], Return[path]];
  If[FileExistsQ[path],
    existedBefore = True;
    existing = iFromJSON[iReadStringUTF8[path]];
    Which[
      AssociationQ[existing] && Lookup[existing, "Ref"] === ref,
        Return[<|"Status" -> "OK", "Alias" -> alias, "Ref" -> ref, "Existed" -> True, "Updated" -> False|>],
      (* Overwrite: 同一 alias を新 ref に張り替える (immutable blob は残し alias ポインタのみ更新)。
         同 id で内容を変えて再 build するケース (rebuildable index) 用。既定 (create-only) は不変。 *)
      TrueQ[OptionValue["Overwrite"]],
        updated = True,
      True,
        Return[collision[]]]
  ];
  rec = <|"Alias" -> alias, "Class" -> class, "Ref" -> ref, "CreatedAtUTC" -> iUTCNow[]|>;
  json = iToJSON[rec];
  If[! StringQ[json], Return[Failure["JSONEncodeFailed", <|"Class" -> class, "Alias" -> alias|>]]];
  (* 2026-12-29: 新規も張り替えも、一時ファイルを最後まで書いてから改名し、書けなければ Failure を返す
     (新規は、書けなくても OK を返していた)。 *)
  tmp = iTmpName[path];
  written = Quiet[iWriteStringUTF8[tmp, json]] === tmp && iWroteAllQ[tmp, json];
  commit = Which[! written, None, updated, "Exists", True, iCommitCreateOnly[tmp, path]];
  (* 新規のつもりが、別のプロセスに先に作られていた: 同じ Ref なら成功、Overwrite なら張り替え、ほかは NameCollision *)
  If[commit === "Exists" && ! updated,
    existedBefore = True;
    existing = iFromJSON[iReadStringUTF8[path]];
    same = AssociationQ[existing] && Lookup[existing, "Ref"] === ref;
    updated = ! same && TrueQ[OptionValue["Overwrite"]]];
  (* 張り替えは上書きの改名で行い、古い alias を先に消さない。失敗なら古い alias がそのまま残る。 *)
  If[written && updated,
    commit = If[StringQ[Quiet @ RenameFile[tmp, path, OverwriteTarget -> True]], "Replaced", "Failed"]];
  Quiet @ If[FileExistsQ[tmp], DeleteFile[tmp]];
  Which[
    ! written, Return[Failure["WriteFailed", <|"Path" -> tmp|>]],
    commit === "Exists" && ! same, Return[collision[]],
    ! MemberQ[{"Created", "Replaced", "Exists"}, commit], Return[Failure["CommitFailed", <|"Path" -> path|>]]];
  <|"Status" -> "OK", "Alias" -> alias, "Ref" -> ref, "Existed" -> existedBefore, "Updated" -> updated|>
];

iResolveRef[ref_String] := Module[{class, hex, aliasPath, rec},
  Which[
    StringMatchQ[ref, "snapshot:" ~~ __ ~~ ":" ~~ __],
      Module[{rest = StringDrop[ref, StringLength["snapshot:"]], p},
        p = StringPosition[rest, ":"][[-1, 1]];
        class = StringTake[rest, p - 1];
        hex = StringDrop[rest, p];
        {class, hex}],
    StringContainsQ[ref, "/"],  (* class/alias: 最初の / で 2 つに分ける (alias は / を含んでよい, 2026-12-29) *)
      Module[{p = StringPosition[ref, "/", 1][[1, 1]], alias},
        class = StringTake[ref, p - 1]; alias = StringDrop[ref, p];
        If[class === "" || alias === "", Return[$Failed]];
        aliasPath = iAliasPath[class, alias];
        If[! FileExistsQ[aliasPath], Return[$Failed]];
        rec = iFromJSON[iReadStringUTF8[aliasPath]];
        If[! AssociationQ[rec], Return[$Failed]];
        iResolveRef[Lookup[rec, "Ref"]]],
    True, $Failed
  ]
];

SourceVaultLoadImmutableSnapshot[ref_String, opts___] := Module[{r, class, hex, path, str, rec},
  r = iResolveRef[ref];
  If[r === $Failed, Return[Failure["SnapshotRefUnresolved", <|"Ref" -> ref|>]]];
  {class, hex} = r;
  path = iSnapshotPath[class, hex];
  If[FailureQ[path], Return[path]];
  If[! iSVARAnyQ[path], Return[Failure["SnapshotNotFound", <|"Ref" -> ref, "Path" -> path|>]]];
  str = iSVARReadString[path];
  (* 暗号文の検証に失敗したときは atrest の Failure (理由つき) をそのまま返す *)
  If[FailureQ[str], Return[str]];
  rec = iFromJSON[str];
  If[! AssociationQ[rec], Return[Failure["SnapshotCorrupt", <|"Ref" -> ref|>]]];
  rec
];

SourceVaultReadSnapshot[id_String, opts___] := SourceVaultLoadImmutableSnapshot[id, opts];

SourceVaultVerifyImmutableSnapshot[ref_String, opts___] := Module[
  {rec, storedDigest, recomputed, payload},
  rec = SourceVaultLoadImmutableSnapshot[ref];
  If[FailureQ[rec], Return[rec]];
  storedDigest = Lookup[rec, "Digest", Missing[]];
  (* digest は保存時付与 field を除いた元内容で再計算する *)
  payload = KeyDrop[rec, {"Digest", "StoredAtUTC", "SnapshotClass"}];
  recomputed = SourceVaultSnapshotDigest[payload];
  <|"Status" -> If[recomputed === storedDigest, "Valid", "Mismatch"],
    "Ref" -> ref, "StoredDigest" -> storedDigest, "Recomputed" -> recomputed,
    "Valid" -> (recomputed === storedDigest)|>
];

(* ============================================================
   §8.2a-priv  Immutable snapshot privacy side-record (privacy invariant phase 1)

   不変スナップショットは content-addressed (digest 固定) なので privacy を内容へ
   焼き込めない (焼き込むと再指定不可)。privacy は ref をキーにした可変サイドレコードで
   保持する。レコード非存在 = $SourceVaultDefaultObjectPrivacyLevel (0.85)。
   サイドレコードの書き込みはサンクション経路 (NBAccess`NBSetSnapshotPrivacyLevel ->
   SourceVault`SourceVaultSetSnapshotPrivacyLevel -> SourceVaultSetImmutableSnapshotPrivacyLevel)
   からのみ行う。本体ファイルは一切書き換えない。
   ============================================================ *)

$SourceVaultDefaultObjectPrivacyLevel = 0.85;

iSnapshotPrivacyPath[class_String, digestHex_String] :=
  iSub["snapshot-privacy", class, StringTake[digestHex, UpTo[2]], digestHex <> ".json"];

(* "snapshot:class:hex" / "class/alias" / "sv://snapshot/class/hex" -> {class, hex} | $Failed *)
iSVResolveSnapshotClassHex[ref_String] := Module[{r, rest, parts},
  r = iResolveRef[ref];
  If[r =!= $Failed, Return[r]];
  If[StringStartsQ[ref, "sv://snapshot/"],
    rest = StringDrop[ref, StringLength["sv://snapshot/"]];
    parts = StringSplit[rest, "/"];
    If[Length[parts] === 2 && parts[[1]] =!= "" && parts[[2]] =!= "",
      Return[{parts[[1]], parts[[2]]}]]];
  $Failed
];

SourceVaultImmutableSnapshotExistsQ[ref_String] := Module[{ch, class, hex, path},
  ch = iSVResolveSnapshotClassHex[ref];
  If[ch === $Failed, Return[False]];
  {class, hex} = ch;
  path = iSnapshotPath[class, hex];
  If[FailureQ[path], Return[False]];
  TrueQ[iSVARAnyQ[path]]
];

SourceVaultSnapshotPrivacyRecord[ref_String] := Module[
  {ch, class, hex, path, rec, default, enc},
  default[c_, h_] := <|"Level" -> $SourceVaultDefaultObjectPrivacyLevel,
    "Source" -> "Default", "Present" -> False, "Encrypted" -> False,
    "Class" -> c, "Hex" -> h,
    "Ref" -> If[StringQ[c] && StringQ[h], "snapshot:" <> c <> ":" <> h, ref]|>;
  ch = iSVResolveSnapshotClassHex[ref];
  If[ch === $Failed, Return[default[Missing[], Missing[]]]];
  {class, hex} = ch;
  (* 2026-11-14: "Encrypted" は記録の値でなく、本体が .sve で置かれているかで決める *)
  enc = With[{sp = iSnapshotPath[class, hex]}, StringQ[sp] && iSVAREncQ[sp]];
  path = iSnapshotPrivacyPath[class, hex];
  If[FailureQ[path] || ! FileExistsQ[path], Return[Join[default[class, hex], <|"Encrypted" -> enc|>]]];
  rec = Quiet @ iFromJSON[iReadStringUTF8[path]];
  If[! AssociationQ[rec], Return[Join[default[class, hex], <|"Encrypted" -> enc|>]]];
  Join[<|"Present" -> True, "Class" -> class, "Hex" -> hex,
    "Ref" -> "snapshot:" <> class <> ":" <> hex|>, rec, <|"Encrypted" -> enc|>]
];

SourceVaultSnapshotPrivacyLevel[ref_String] := Module[{lv},
  lv = Lookup[SourceVaultSnapshotPrivacyRecord[ref], "Level",
    $SourceVaultDefaultObjectPrivacyLevel];
  If[NumericQ[lv], N[Clip[lv, {0.0, 1.0}]], $SourceVaultDefaultObjectPrivacyLevel]
];

(* サイドレコード writer (internal)。本体は触らない。create/overwrite。 *)
iSVWriteSnapshotPrivacy[ref_String, assoc_Association] := Module[
  {ch, class, hex, path, dir, rec, json},
  ch = iSVResolveSnapshotClassHex[ref];
  If[ch === $Failed, Return[Failure["SnapshotRefUnresolved", <|"Ref" -> ref|>]]];
  {class, hex} = ch;
  path = iSnapshotPrivacyPath[class, hex];
  If[FailureQ[path], Return[path]];
  dir = DirectoryName[path];
  Quiet @ If[! DirectoryQ[dir], CreateDirectory[dir, CreateIntermediateDirectories -> True]];
  rec = Join[assoc, <|"Class" -> class, "Hex" -> hex,
    "Ref" -> "snapshot:" <> class <> ":" <> hex, "UpdatedAtUTC" -> iUTCNow[]|>];
  json = iToJSON[rec];
  If[! StringQ[json], Return[Failure["JSONEncodeFailed", <|"Ref" -> ref|>]]];
  If[FailureQ[iWriteStringUTF8[path, json]],
    Return[Failure["WriteFailed", <|"Path" -> path|>]]];
  <|"Status" -> "OK", "Path" -> path, "Ref" -> rec["Ref"]|>
];

SourceVaultSetImmutableSnapshotPrivacyLevel[ref_String, level_?NumericQ] := Module[
  {lv, oldLv, lowered, wr, ts},
  If[! SourceVaultImmutableSnapshotExistsQ[ref],
    Return[<|"Status" -> "Failed", "Reason" -> "SnapshotNotFound", "Ref" -> ref|>]];
  lv = N[Clip[level, {0.0, 1.0}]];
  oldLv = SourceVaultSnapshotPrivacyLevel[ref];
  lowered = NumericQ[oldLv] && lv < oldLv;
  ts = iUTCNow[];
  wr = iSVWriteSnapshotPrivacy[ref, <|"Level" -> lv, "Source" -> "Manual",
    "PrivacyLevelSetAt" -> ts, "Encrypted" -> False|>];
  If[FailureQ[wr],
    Return[<|"Status" -> "Failed", "Reason" -> "PrivacyWriteFailed",
      "Ref" -> ref, "Detail" -> wr|>]];
  <|"Status" -> "OK", "Ref" -> Lookup[wr, "Ref", ref],
    "SnapshotKind" -> "Immutable",
    "OldPrivacyLevel" -> oldLv, "NewPrivacyLevel" -> lv,
    "Lowered" -> lowered, "PrivacyLevelSource" -> "Manual", "SetAt" -> ts|>
];

(* ============================================================
   §17.12.2  Lock primitive (atomic directory creation)
   ============================================================ *)

(* lock 名は "active-pointer:<id>" 等コロンを含む。Windows はディレクトリ名に
   : < > " / \ | ? * を使えないため安全化する。名前衝突を避けるため : は二重 _ にする。 *)
iSafeLockName[name_String] :=
  StringReplace[name, {":" -> "__", "<" -> "_", ">" -> "_", "\"" -> "_",
    "/" -> "_", "\\" -> "_", "|" -> "_", "?" -> "_", "*" -> "_"}];
iLockDir[name_String] := iSub["runtime", "locks", iSafeLockName[name] <> ".lockdir"];

iWriteLockMeta[lockDir_String, ttl_] := Module[{now, owner, hb},
  now = Now;
  owner = <|"LockName" -> FileBaseName[lockDir], "Owner" -> CreateUUID[],
    "PID" -> $pid, "Host" -> $host,
    "AcquiredAtUTC" -> iUTCString[now],
    "ExpiresAtUTC" -> iUTCString[now + Quantity[ttl, "Seconds"]],
    "TTLSeconds" -> ttl|>;
  hb = <|"HeartbeatCounter" -> 0, "UpdatedAtUTC" -> iUTCString[now]|>;
  iWriteStringUTF8[FileNameJoin[{lockDir, "owner.json"}], iToJSON[owner]];
  iWriteStringUTF8[FileNameJoin[{lockDir, "heartbeat.json"}], iToJSON[hb]];
  owner
];

iReadLockOwner[lockDir_String] := Module[{p = FileNameJoin[{lockDir, "owner.json"}]},
  If[FileExistsQ[p], iFromJSON[iReadStringUTF8[p]], Missing["NoOwner"]]
];

(* 同一 host かつ ExpiresAtUTC を過ぎていれば stale *)
iLockStaleQ[owner_] := Module[{exp},
  If[! AssociationQ[owner], Return[True]];  (* owner.json 無し/壊れ = 回収可 *)
  If[Lookup[owner, "Host"] =!= $host, Return[False]];  (* 異 host は自動回収しない *)
  exp = Quiet @ DateObject[Lookup[owner, "ExpiresAtUTC", ""], TimeZone -> 0];
  If[Head[exp] =!= DateObject, Return[True]];
  Now > exp
];

iForceReleaseLockDir[lockDir_String] :=
  Quiet @ If[DirectoryQ[lockDir], DeleteDirectory[lockDir, DeleteContents -> True]];

Options[SourceVaultTryLock] = {"TTLSeconds" -> 30};
SourceVaultTryLock[name_String, OptionsPattern[]] := Module[
  {ttl, lockDir, created, owner, existing},
  ttl = OptionValue["TTLSeconds"];
  lockDir = iLockDir[name];
  If[FailureQ[lockDir], Return[lockDir]];
  iEnsureDir[DirectoryName[lockDir]];  (* locks/ 親を非 atomic に確保 (race は無害) *)
  created = Quiet @ CreateDirectory[lockDir, CreateIntermediateDirectories -> False];
  If[StringQ[created],
    owner = iWriteLockMeta[lockDir, ttl];
    Return[<|"Acquired" -> True,
      "Handle" -> <|"LockName" -> name, "LockDir" -> lockDir,
        "Owner" -> Lookup[owner, "Owner"], "PID" -> $pid, "Host" -> $host|>,
      "Reason" -> "Created"|>]
  ];
  (* 取得失敗: stale 判定 *)
  existing = iReadLockOwner[lockDir];
  If[AssociationQ[existing] && Lookup[existing, "Host"] =!= $host,
    Return[<|"Acquired" -> False, "Reason" -> "NeedsOperatorRecovery",
      "Owner" -> existing|>]];
  If[iLockStaleQ[existing],
    iForceReleaseLockDir[lockDir];
    created = Quiet @ CreateDirectory[lockDir, CreateIntermediateDirectories -> False];
    If[StringQ[created],
      owner = iWriteLockMeta[lockDir, ttl];
      Return[<|"Acquired" -> True,
        "Handle" -> <|"LockName" -> name, "LockDir" -> lockDir,
          "Owner" -> Lookup[owner, "Owner"], "PID" -> $pid, "Host" -> $host|>,
        "Reason" -> "RecoveredStale"|>]]
  ];
  <|"Acquired" -> False, "Reason" -> "Held", "Owner" -> existing|>
];

SourceVaultReleaseLock[handle_Association] := Module[{lockDir, owner},
  lockDir = Lookup[handle, "LockDir", Missing[]];
  If[! StringQ[lockDir], Return[Failure["BadLockHandle", <|"Handle" -> handle|>]]];
  (* owner 同一性を確認してから解放 (他者の lock を消さない) *)
  owner = iReadLockOwner[lockDir];
  If[AssociationQ[owner] && Lookup[owner, "Owner"] =!= Lookup[handle, "Owner"],
    Return[<|"Status" -> "NotOwner", "LockDir" -> lockDir|>]];
  iForceReleaseLockDir[lockDir];
  <|"Status" -> "Released", "LockName" -> Lookup[handle, "LockName"]|>
];
SourceVaultReleaseLock[_] := Failure["BadLockHandle", <||>];

(* 指数 backoff つき取得 *)
iAcquireWithTimeout[name_String, timeout_, ttl_] := Module[
  {deadline, waitMs = 25, res},
  deadline = AbsoluteTime[] + timeout;
  While[True,
    res = SourceVaultTryLock[name, "TTLSeconds" -> ttl];
    If[FailureQ[res], Return[res]];
    If[TrueQ[Lookup[res, "Acquired"]], Return[res]];
    If[Lookup[res, "Reason"] === "NeedsOperatorRecovery",
      Return[Failure["LockNeedsOperatorRecovery", <|"LockName" -> name, "Owner" -> Lookup[res, "Owner"]|>]]];
    If[AbsoluteTime[] >= deadline,
      Return[Failure["LockTimeout", <|
        "MessageTemplate" -> "lock `1` を `2` 秒以内に取得できませんでした。",
        "LockName" -> name, "TimeoutSeconds" -> timeout|>]]];
    Pause[Min[waitMs, 500]/1000.];
    waitMs = Min[waitMs*2, 500];
  ]
];

SetAttributes[SourceVaultWithLock, HoldRest];
SourceVaultWithLock[name_String, body_, opts___] := Module[
  {o, timeout, ttl, acq, handle, res, aborted = False},
  o = Association @ Cases[Flatten[{opts}], _Rule];
  timeout = Lookup[o, "TimeoutSeconds", 5];
  ttl = Lookup[o, "TTLSeconds", 30];
  acq = iAcquireWithTimeout[name, timeout, ttl];
  If[FailureQ[acq], Return[acq]];
  handle = Lookup[acq, "Handle"];
  res = CheckAbort[
    Check[body, $Failed],
    aborted = True; $Aborted
  ];
  SourceVaultReleaseLock[handle];
  If[aborted, Abort[]];
  res
];

Options[SourceVaultRecoverLocks] = {};
SourceVaultRecoverLocks[opts___] := Module[{dir, lockDirs, recovered = {}, needsOp = {}, owner},
  dir = iSub["runtime", "locks"];
  If[FailureQ[dir], Return[dir]];
  If[! DirectoryQ[dir], Return[<|"Status" -> "OK", "Recovered" -> {}, "NeedsOperatorRecovery" -> {}|>]];
  lockDirs = Select[FileNames["*.lockdir", dir], DirectoryQ];
  Do[
    owner = iReadLockOwner[ld];
    Which[
      AssociationQ[owner] && Lookup[owner, "Host"] =!= $host,
        AppendTo[needsOp, <|"LockDir" -> ld, "Owner" -> owner|>],
      iLockStaleQ[owner],
        iForceReleaseLockDir[ld]; AppendTo[recovered, FileBaseName[ld]]
    ],
    {ld, lockDirs}];
  <|"Status" -> "OK", "Recovered" -> recovered, "NeedsOperatorRecovery" -> needsOp|>
];

(* ============================================================
   §17.12.5  Event log (one-event-one-file)
   ============================================================ *)

iEventDir[utcStr_String] := Module[{d},
  (* utcStr = YYYY-MM-DDThh:mm:ssZ *)
  d = DateList[DateObject[utcStr, TimeZone -> 0]];
  iSub["events", IntegerString[d[[1]], 10, 4],
    IntegerString[d[[2]], 10, 2], IntegerString[d[[3]], 10, 2]]
];

SourceVaultAppendEvent[event_Association, opts___] := Module[
  {ev, eid, createdUTC, payload, digest, dir, base, target, sidecar, str, c, lockRes},
  eid = Lookup[event, "EventID", "evt:" <> CreateUUID[]];
  createdUTC = Lookup[event, "CreatedAtUTC", iUTCNow[]];
  ev = Join[event, <|"EventID" -> eid, "CreatedAtUTC" -> createdUTC|>];
  (* digest は Digest field を除いた内容で算出 *)
  digest = SourceVaultSnapshotDigest[KeyDrop[ev, "Digest"]];
  If[FailureQ[digest], Return[digest]];
  ev = Join[ev, <|"Digest" -> digest|>];
  dir = iEventDir[createdUTC];
  If[FailureQ[dir], Return[dir]];
  base = StringReplace[eid, ":" -> "_"];
  target = FileNameJoin[{dir, base <> ".json"}];
  sidecar = FileNameJoin[{dir, base <> ".sha256"}];
  str = iToJSON[ev];
  If[! StringQ[str], Return[Failure["JSONEncodeFailed", <|"EventID" -> eid|>]]];
  lockRes = SourceVaultWithLock["vault-write-event",
    Module[{tmp, commit, existing},
      If[FileExistsQ[target],
        (* idempotency: 同 EventID の既存 event と digest 比較 *)
        existing = iFromJSON[iReadStringUTF8[target]];
        If[AssociationQ[existing] && Lookup[existing, "Digest"] === digest,
          <|"Status" -> "OK", "EventID" -> eid, "Digest" -> digest,
            "Path" -> target, "Idempotent" -> True, "Ref" -> "event:" <> eid|>,
          <|"Status" -> "EventIdCollision", "EventID" -> eid,
            "Existing" -> Lookup[existing, "Digest"], "New" -> digest|>],
        (* 新規 commit *)
        tmp = iTmpName[target];
        iWriteStringUTF8[tmp, str];
        commit = iCommitCreateOnly[tmp, target];
        Quiet @ If[FileExistsQ[tmp], DeleteFile[tmp]];
        If[commit === "Failed",
          <|"Status" -> "CommitFailed", "EventID" -> eid|>,
          iWriteStringUTF8[sidecar, digest];
          <|"Status" -> "OK", "EventID" -> eid, "Digest" -> digest,
            "Path" -> target, "Idempotent" -> False, "Ref" -> "event:" <> eid|>]
      ]],
    "TimeoutSeconds" -> 5];
  If[FailureQ[lockRes], Return[lockRes]];
  lockRes
];

iAllEventFiles[] := Module[{dir = iSub["events"]},
  If[FailureQ[dir] || ! DirectoryQ[dir], {},
    FileNames["*.json", dir, Infinity]]
];

(* since (UTC の "YYYY-MM-DD") より前の日付フォルダを開かない。
   iEventDir はフォルダを $TimeZone の日付で切るので CreatedAtUTC の日付と 1 日ずれうる
   (JST だと 2026-10-18T20:40Z は 2026/10/19 に入る)。1 日余分に開き、厳密な比較は呼び手が行う。 *)
iEventFilesSince[since_String] := Module[{dir = iSub["events"], cut, years, days},
  If[FailureQ[dir] || ! DirectoryQ[dir], Return[{}]];
  cut = DateString[AbsoluteTime[since] - 86400, {"Year", "-", "Month", "-", "Day"}];
  years = Select[FileNames["*", dir], DirectoryQ];
  days = Select[FileNames["*", FileNames["*", years]],
    OrderedQ[{cut, StringReplace[FileNameTake[#, -3], {"\\" -> "-", "/" -> "-"}]}] &];
  If[days === {}, {}, FileNames["*.json", days]]
];

(* ---- 2026-11-28: EventClass つきの読みの索引 ----
   全件読みは 45,106 件で 1 回 20 秒 (一覧 3.2 秒 + 読み 15.7 秒、温まった状態で実測)。Cerezo は講義名から回を探すたびに
   これを行い、保存時の暗号化の問い合わせの窓が出るまで 20 秒待たせていた。
   索引 = 日フォルダ (events の深さ 3 のフォルダ) ごとに「更新時刻・調べた時刻・ファイル名 → そのファイルに現れる EventClass の値」。
   - イベントは 1 件 1 ファイルで、作るだけで書き換えない。だからファイル名ごとに 1 回読めば足りる。
   - フォルダにファイルが入る・消える・名前が変わると、そのフォルダの更新時刻が変わる (NTFS。Dropbox が他の機の記録を
     遅れて古い日のフォルダに置いても同じ)。変わったフォルダだけ一覧し直し、新しいファイルだけ読む。
   - 更新時刻は 1 秒単位 (実測)。調べた時刻の 2 秒前より後に変わったフォルダは、次も一覧し直す。
   - 日フォルダの中にさらにフォルダがあれば、そのフォルダは毎回すべて一覧し直す (中の変化は日フォルダの時刻に出ない)。
   - 深さ 0〜2 のフォルダに直接置かれた .json は、毎回一覧して読む。
   - 読めなかったファイル・JSON として読めないファイル (書きかけのおそれ) は「該当なし」と覚えず、毎回読み直す。
   - 値に \ を含む EventClass は "*" (どの問い合わせにも候補) として覚える。
   - 索引は LocalState/events-index/ に JSON で保存する (機ごと。評価される形式にしない)。保存できなければメモリだけ。
   - 使うのは "EventClass" が文字列で "Since" が無いときだけ。候補のファイルから先の作り方 (部分一致・パース・
     EventClass の厳密な一致・並べ替え・Limit) は従来どおりなので、結果は全件読みと同じ。索引の道で何か失敗すれば全件読みに戻る。 *)
If[! AssociationQ[$iEvIndex], $iEvIndex = <||>];
If[! ValueQ[$iEvIndexEnabled], $iEvIndexEnabled = True];
$iEvIndexVersion = 1;
$iEvIndexRecentSeconds = 2;
$iEvIndexPersistEvery = 120;   (* 小さな変化の保存は 2 分に 1 回まで (今日のフォルダは書かれるたびに変わる) *)
$iEvClassRegex = RegularExpression["\"EventClass\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\""];

iEvIndexFile[dir_String] := Module[{ls = SourceVaultRoot["LocalState"]},
  If[! StringQ[ls] || StringLength[ls] == 0, None,
    FileNameJoin[{ls, "events-index", StringTake[iSHA256Hex[iStreamPathCanon[dir]], 16] <> ".json"}]]];

iEvIndexLoad[dir_String] := Module[{f = iEvIndexFile[dir], b, a},
  If[f === None || ! FileExistsQ[f], Return[<||>]];
  b = iReadFileFresh[f];
  a = If[ByteArrayQ[b], Quiet @ Check[ImportByteArray[b, "RawJSON"], $Failed], $Failed];
  If[AssociationQ[a] && Lookup[a, "Version", 0] === $iEvIndexVersion && Lookup[a, "EventsDir", ""] === iStreamPathCanon[dir] &&
      AssociationQ[Lookup[a, "Folders", Null]] &&
      AllTrue[Values[a["Folders"]], AssociationQ[#] && AssociationQ[Lookup[#, "Files", Null]] && ListQ[Lookup[#, "Retry", Null]] &],
    a["Folders"], <||>]];

iEvIndexSave[dir_String, folders_Association] := Module[{f = iEvIndexFile[dir], tmp, bytes},
  If[f === None, Return[$Failed]];
  bytes = Quiet @ Check[ExportByteArray[<|"Version" -> $iEvIndexVersion, "EventsDir" -> iStreamPathCanon[dir],
      "Machine" -> ToString[$MachineName], "SavedAt" -> iUTCNow[], "Folders" -> folders|>, "RawJSON", "Compact" -> True], $Failed];
  If[! ByteArrayQ[bytes], Return[$Failed]];
  iEnsureDir[DirectoryName[f]];
  tmp = iTmpName[f];
  If[iWriteBytesFile[tmp, bytes] === $Failed, Quiet @ DeleteFile[tmp]; Return[$Failed]];
  If[! StringQ[Quiet @ RenameFile[tmp, f, OverwriteTarget -> True]], Quiet @ DeleteFile[tmp]; Return[$Failed]];
  f];
iWriteBytesFile[path_String, bytes_ByteArray] := Module[{s},
  s = Quiet @ OpenWrite[path, BinaryFormat -> True];
  If[Head[s] =!= OutputStream, Return[$Failed]];
  WithCleanup[BinaryWrite[s, bytes], Quiet @ Close[s]];
  path];

(* 1 つのファイルに現れる EventClass の値の一覧。読めない・JSON でない (書きかけのおそれ) なら $Failed *)
iEvClassesOf[path_String] := Module[{s = iReadStringUTF8[path], raw, ev},
  If[! StringQ[s], Return[$Failed]];
  raw = StringCases[s, $iEvClassRegex :> "$1"];
  If[raw === {},
    ev = iFromJSON[s];
    Return[Which[! AssociationQ[ev], $Failed, StringQ[Lookup[ev, "EventClass", Null]], {"*"}, True, {}]]];
  DeleteDuplicates[If[StringContainsQ[#, "\\"],
      With[{d = Quiet @ Check[ImportString["[\"" <> # <> "\"]", "RawJSON"], $Failed]}, If[MatchQ[d, {_String}], First[d], "*"]], #] & /@ raw]];

iEvRel[base_String, p_String] := StringDrop[p, StringLength[base] + 1];

(* 索引を今の events に合わせる。<|"Folders" -> .., "Loose" -> {深さ 0〜2 の .json}|> か $Failed *)
iEvIndexRefresh[dir_String] := Module[
  {key = iStreamPathCanon[dir], st, folders, now = AbsoluteTime[], years, months, days, rels, loose, changed = False, newFiles = 0},
  st = Lookup[$iEvIndex, key, None];
  If[! AssociationQ[st], st = <|"Folders" -> iEvIndexLoad[dir], "PersistedAt" -> now|>];
  folders = st["Folders"];
  years = Select[FileNames["*", dir], DirectoryQ];
  months = Select[FileNames["*", years], DirectoryQ];
  days = Select[FileNames["*", months], DirectoryQ];
  loose = FileNames["*.json", Join[{dir}, years, months]];
  rels = iEvRel[dir, #] & /@ days;
  If[! SubsetQ[rels, Keys[folders]], folders = KeyTake[folders, rels]; changed = True];
  MapThread[Function[{d, r}, Module[{e = Lookup[folders, r, None], m, nested, names, files, retry, todo},
      m = Quiet @ Check[AbsoluteTime[FileDate[d, "Modification"]], None];
      If[! (AssociationQ[e] && NumericQ[m] && e["Mtime"] === m && NumericQ[e["ScannedAt"]] && m < e["ScannedAt"] - $iEvIndexRecentSeconds &&
            ! TrueQ[e["Nested"]] && e["Retry"] === {}),
        nested = FileNames["*", d, {2}] =!= {};
        names = iEvRel[d, #] & /@ If[nested, FileNames["*.json", d, Infinity], FileNames["*.json", d]];
        files = If[AssociationQ[e], KeyTake[e["Files"], names], <||>];
        retry = {};
        todo = Union[Complement[names, Keys[files]], If[AssociationQ[e], Intersection[e["Retry"], names], {}]];
        Scan[Function[n, With[{c = iEvClassesOf[FileNameJoin[{d, n}]]},
            If[ListQ[c], files[n] = c; newFiles++, AppendTo[retry, n]]]], todo];
        If[! AssociationQ[e] || e["Mtime"] =!= m || Sort[Keys[e["Files"]]] =!= Sort[Keys[files]] || e["Retry"] =!= retry || todo =!= {}, changed = True];
        folders[r] = <|"Mtime" -> If[NumericQ[m], m, Null], "ScannedAt" -> now, "Nested" -> nested, "Files" -> files, "Retry" -> retry|>]]],
    {days, rels}];
  st = <|"Folders" -> folders, "PersistedAt" -> st["PersistedAt"]|>;
  If[changed && (newFiles > 200 || now - st["PersistedAt"] >= $iEvIndexPersistEvery || ! KeyExistsQ[$iEvIndex, key]),
    If[StringQ[iEvIndexSave[dir, folders]], st["PersistedAt"] = now]];
  $iEvIndex[key] = st;
  <|"Folders" -> folders, "Loose" -> loose|>];

(* EventClass が cls になりうるファイル (全件読みのうち、部分一致・厳密な一致を通りうるもの全部) *)
iEvIndexCandidates[cls_String] := Module[{dir = iSub["events"], ix},
  If[FailureQ[dir] || ! DirectoryQ[dir], Return[{}]];
  ix = iEvIndexRefresh[dir];
  If[! AssociationQ[ix], Return[$Failed]];
  Join[
    Flatten[KeyValueMap[Function[{r, e},
        FileNameJoin[{dir, r, #}] & /@ Join[Keys[Select[e["Files"], MemberQ[#, cls] || MemberQ[#, "*"] &]], e["Retry"]]],
      ix["Folders"]]],
    ix["Loose"]]];

Options[SourceVaultTransactionLog] = {"Limit" -> 100, "EventClass" -> All, "Since" -> All};
SourceVaultTransactionLog[OptionsPattern[]] := Module[{files, strs, evs, limit, cls, since},
  limit = OptionValue["Limit"]; cls = OptionValue["EventClass"]; since = OptionValue["Since"];
  (* 性能 (2026-11-04): 全件読みは OS のファイルキャッシュが冷えていると 42,617 件で ~225s かかる
     (温まっていれば ~3s)。期間で足りる呼び手は "Since" で読むフォルダを絞る。
     2026-11-28: EventClass を指定し Since が無いときは索引で候補のファイルだけを読む (上の節) *)
  files = Which[
    StringQ[since], iEventFilesSince[since],
    StringQ[cls] && TrueQ[$iEvIndexEnabled],
      With[{c = Quiet @ Check[iEvIndexCandidates[cls], $Failed]},
        If[ListQ[c] && AllTrue[c, StringQ], c, iAllEventFiles[]]],
    True, iAllEventFiles[]];
  strs = iReadStringUTF8 /@ files;
  (* 性能 (2026-07-22): EventClass 指定時は「クラス名を含まない本文」を **パース前に** 捨てる。
     event は 1 件 1 ファイルで、読み込み自体は安い (実測 17,448 件で ~1.1s) が JSON パースは
     1 件あたり ms 級かかる。旧実装は全件パースしてから EventClass/Limit を適用していたため、
     どちらを指定しても I/O とパース量が一切減らず、event 総数に線形で悪化していた
     (17,448 件で 1 スキャン ~100s)。これを 3 回呼ぶ anomaly collector が service ループを
     300s 占有し、tick の TimeConstrained 満了 → Abort → サービス自滅まで起きた。
     粗い部分一致なので取りこぼしは無い (厳密判定は直後の Select が従来どおり行う)。 *)
  If[StringQ[cls], strs = Select[strs, StringQ[#] && StringContainsQ[#, cls] &]];
  evs = Select[iFromJSON /@ strs, AssociationQ];
  If[cls =!= All, evs = Select[evs, Lookup[#, "EventClass"] === cls &]];
  If[StringQ[since], evs = Select[evs,
    OrderedQ[{since, StringTake[Lookup[#, "CreatedAtUTC", ""], UpTo[10]]}] &]];
  evs = ReverseSortBy[evs, Lookup[#, "CreatedAtUTC", ""] &];
  If[IntegerQ[limit], Take[evs, UpTo[limit]], evs]
];

(* ============================================================
   §17.12.6  Blob commit (content-addressed)
   ============================================================ *)

iBlobPath[hex_String] :=
  iSub["blobs", "sha256", StringTake[hex, 2], StringTake[hex, {3, 4}], hex <> ".blob"];

(* 2026-12-23 (所有者の決定: 卒論関連のファイルは暗号化しない): 暗号化しない分類の blob の置き場。
   blobs/ は分類 "Blob" (提出物の組、段 1) で、強制されていれば必ず暗号化する。その約束を崩さないよう、
   暗号化しない分類は別のフォルダ openblobs/ に置く (保存時の暗号化の移行・集計は blobs/ を「全部暗号化するもの」として数える)。
   どの分類を暗号化しないかは atrest の表 ($SourceVaultAtRestExemptClasses) だけが決める。呼び出し側の指定だけでは外れない:
   atrest が無いカーネル・表に無い名前・分類表に載っている名前は、これまでどおり "Blob" として blobs/ に書く *)
iOpenBlobPath[hex_String] :=
  iSub["openblobs", "sha256", StringTake[hex, 2], StringTake[hex, {3, 4}], hex <> ".blob"];
iBlobOpenClassQ[cls_] := StringQ[cls] && cls =!= "Blob" &&
  Length[DownValues[SourceVault`SourceVaultAtRestExemptClassQ]] > 0 &&
  TrueQ[Quiet @ SourceVault`SourceVaultAtRestExemptClassQ[cls]];

iToBytes[data_ByteArray] := data;
iToBytes[data_String] := StringToByteArray[data, "UTF-8"];
iToBytes[_] := $Failed;

Options[SourceVaultCommitBlob] = {"Meta" -> <||>, "AtRestClass" -> "Blob"};
SourceVaultCommitBlob[data_, OptionsPattern[]] := Module[
  {bytes, hex, path, metaPath, existed, tmp, commit, existingHex, meta, enc, cls, open},
  bytes = iToBytes[data];
  If[bytes === $Failed,
    Return[Failure["UnsupportedBlobData", <|
      "MessageTemplate" -> "blob data は ByteArray または String を指定してください。"|>]]];
  hex = iSHA256Hex[bytes];
  cls = OptionValue["AtRestClass"];
  open = iBlobOpenClassQ[cls];
  path = If[open, iOpenBlobPath[hex], iBlobPath[hex]];
  If[FailureQ[path], Return[path]];
  metaPath = StringReplace[path, ".blob" -> ".meta.json"];
  enc = ! open && iSVARShould[path, "Blob"];
  Which[
    iSVARAnyQ[path],
    (* hash 整合確認 (§17.12.6-4,5)。2026-11-14: .sve なら atrest で検証・復号してから比べる *)
    With[{eb = iSVARReadBytes[path]},
      If[FailureQ[eb], Return[eb]];
      existingHex = If[ByteArrayQ[eb], iSHA256Hex[eb], ""]];
    If[existingHex =!= hex,
      Return[Failure["BlobCorruption", <|
        "MessageTemplate" -> "既存 blob の hash が path と一致しません (vault corruption)。",
        "Path" -> path|>]]];
    existed = True,
    (* 新規・暗号化 (2026-11-14: "Blob" の鍵の組が強制されているとき。平文は書かない) *)
    enc,
    With[{w = iSVARWrite[path, bytes, "Blob"]}, If[FailureQ[w], Return[w]]];
    existed = False,
    (* 新規 *)
    True,
    tmp = iTmpName[path];
    iEnsureDir[DirectoryName[path]];
    Module[{strm = Quiet @ OpenWrite[tmp, BinaryFormat -> True]},
      If[Head[strm] =!= OutputStream, Return[Failure["BlobWriteFailed", <|"Path" -> tmp|>]]];
      WithCleanup[BinaryWrite[strm, bytes], Quiet @ Close[strm]]];
    commit = iCommitCreateOnly[tmp, path];
    Quiet @ If[FileExistsQ[tmp], DeleteFile[tmp]];
    If[commit === "Failed", Return[Failure["BlobCommitFailed", <|"Path" -> path|>]]];
    existed = False
  ];
  meta = Join[<|"Hash" -> hex, "Bytes" -> Length[bytes], "CreatedAtUTC" -> iUTCNow[]|>,
    OptionValue["Meta"], If[open, <|"AtRestClass" -> cls|>, <||>]];
  (* .meta.json にはファイル名などが入るので、本体と同じく暗号化する *)
  If[! iSVARAnyQ[metaPath],
    If[enc,
      With[{w = iSVARWrite[metaPath, StringToByteArray[iToJSON[meta], "UTF-8"], "Blob"]}, If[FailureQ[w], Return[w]]],
      iWriteStringUTF8[metaPath, iToJSON[meta]]]];
  <|"Status" -> "OK", "Hash" -> hex, "BlobRef" -> "blob:sha256:" <> hex,
    "Path" -> path, "Existed" -> existed, "Open" -> open|>
];

SourceVaultBlobRefs[hash_String, opts___] := Module[{hex, refs = {}, files, str, unreadable = 0},
  hex = iBareDigest[StringReplace[hash, "blob:sha256:" -> ""]];
  (* snapshot / event JSON 中に hash 文字列が現れる箇所を参照とみなす (保守的)。
     2026-11-14: 暗号化した snapshot (.json.sve) も復号して見る。読めないものは Unreadable に数え、Complete -> False。 *)
  files = Join[
    Module[{d = iSub["snapshots"]}, If[DirectoryQ[d], iSVARFileNames["*.json", d, Infinity], {}]],
    iAllEventFiles[]];
  Do[
    str = iSVARReadString[f];
    If[! StringQ[str], unreadable++];
    If[StringQ[str] && StringContainsQ[str, hex], AppendTo[refs, f]],
    {f, files}];
  <|"Hash" -> hex, "RefCount" -> Length[refs], "Refs" -> refs, "Unreadable" -> unreadable,
    "Complete" -> (unreadable === 0)|>
];

(* ============================================================
   Blob read + artifact content resolve (sanctioned reader)
   - SourceVaultReadBlob: CommitBlob の読み出し対 (hash 検証付き)。
   - SourceVaultResolveArtifactContent: sv://artifact/<id> を DerivedArtifact
     snapshot -> blob と辿り、必ず PrivacyLevel を伴って内容を返す。
     表示の正準経路は NBAccess`NBInsertArtifactCell (privacy marking と一体)。
     MCP / 低trust projection へは公開しない。
   ============================================================ *)

iBlobHexFrom[s_String] := Module[{h = s},
  h = StringReplace[h,
    {"sv://hash/sha256/" -> "", "blob:sha256:" -> "", "sha256:" -> ""}];
  If[StringMatchQ[h, RegularExpression["[0-9a-fA-F]{64}"]], ToLowerCase[h], $Failed]];
iBlobHexFrom[_] := $Failed;

SourceVaultReadBlob[hashOrRef_String, ___] := Module[{hex, path, bytes, metaPath, meta, openPath, open = False},
  hex = iBlobHexFrom[hashOrRef];
  If[hex === $Failed, Return[<|"Status" -> "Error", "Reason" -> "BadHash"|>]];
  (* 2026-12-23: 暗号化しない分類の置き場 (openblobs/) に同じ hash があれば、そちらを読む。中身は同じ (下で hash を確かめる) で、
     解錠が要らない。同じファイルが暗号化する側 (blobs/) にもあるとき、卒論のファイルを開くだけで鍵を尋ねない *)
  openPath = iOpenBlobPath[hex];
  path = If[StringQ[openPath] && FileExistsQ[openPath], open = True; openPath, iBlobPath[hex]];
  If[FailureQ[path] || ! iSVARAnyQ[path],
    Return[<|"Status" -> "Error", "Reason" -> "BlobNotFound", "Hash" -> hex|>]];
  (* 2026-11-14: .sve なら atrest で検証・復号 (失敗の理由は Reason に atrest の tag) *)
  bytes = iSVARReadBytes[path];
  If[FailureQ[bytes],
    Return[<|"Status" -> "Error", "Reason" -> bytes[[1]], "Path" -> path, "Encrypted" -> True|>]];
  If[Head[bytes] =!= ByteArray,
    Return[<|"Status" -> "Error", "Reason" -> "BlobReadFailed", "Path" -> path|>]];
  If[iSHA256Hex[bytes] =!= hex,
    Return[<|"Status" -> "Error", "Reason" -> "BlobCorruption", "Path" -> path|>]];
  metaPath = StringReplace[path, ".blob" -> ".meta.json"];
  meta = If[iSVARAnyQ[metaPath], iFromJSON[iSVARReadString[metaPath]], <||>];
  <|"Status" -> "OK", "Hash" -> hex, "Bytes" -> bytes, "Path" -> path,
    "Encrypted" -> iSVAREncQ[path], "Open" -> open,
    "Meta" -> If[AssociationQ[meta], meta, <||>]|>];

(* MediaType -> 表示種別。image/gif はアニメーションとしてファイルリンク側 (Video 扱い)。 *)
iArtifactMediaKind[mt_String] := Which[
  mt === "image/gif", "Video",
  StringStartsQ[mt, "image/"], "Image",
  StringStartsQ[mt, "video/"], "Video",
  StringStartsQ[mt, "text/"] || mt === "application/json", "Text",
  True, "Binary"];
iArtifactMediaKind[_] := "Binary";

iArtifactExtFor[mt_, fname_] := Module[{e},
  e = If[StringQ[fname] && FileExtension[fname] =!= "", ToLowerCase @ FileExtension[fname],
    Switch[mt,
      "image/png", "png", "image/jpeg", "jpg", "image/webp", "webp", "image/gif", "gif",
      "video/mp4", "mp4", "video/webm", "webm",
      "text/plain", "txt", "application/json", "json",
      _, "bin"]];
  If[StringQ[e] && e =!= "", e, "bin"]];

iArtifactShouldMaterialize[kind_, Automatic] := MemberQ[{"Video", "Binary"}, kind];
iArtifactShouldMaterialize[_, m_] := TrueQ[m];

(* bytes を vault 内 materialized/ へ content-addressed にファイル化 (temp や
   $packageDirectory には置かない。PL 統制下のディレクトリに閉じる)。 *)
iMaterializeArtifactBytes[hex_String, bytes_ByteArray, mt_, fname_] := Module[{ext, path, strm, v},
  ext = iArtifactExtFor[mt, fname];
  path = iSub["materialized", hex <> "." <> ext];
  (* 2026-11-14: 元の blob が暗号化されていれば、平文のファイルを Dropbox 下に残さず、atrest の表示用の置き場
     (LocalState/atrest/view、期限を過ぎたら消す) に置く。段 1 の平文を LocalState に残し続けない。
     atrest が無ければファイル化しない。 *)
  If[With[{bp = iBlobPath[hex]}, StringQ[bp] && iSVAREncQ[bp]],
    If[! iSVARAvailable[] || Length[DownValues[SourceVault`SourceVaultAtRestViewFile]] === 0, Return[Missing["MaterializeFailed"]]];
    v = SourceVault`SourceVaultAtRestViewFile[bytes, hex <> "." <> ext];
    Return[If[StringQ[v], v, Missing["MaterializeFailed"]]]];
  If[FailureQ[path], Return[Missing["MaterializeFailed"]]];
  If[! FileExistsQ[path],
    iEnsureDir[DirectoryName[path]];
    strm = Quiet @ OpenWrite[path, BinaryFormat -> True];
    If[Head[strm] =!= OutputStream, Return[Missing["MaterializeFailed"]]];
    WithCleanup[BinaryWrite[strm, bytes], Quiet @ Close[strm]]];
  path];

(* ArtifactId -> DerivedArtifact snapshot record (scan + セッション cache) *)
If[! AssociationQ[$iArtifactIdRecCache], $iArtifactIdRecCache = <||>];

iFindDerivedArtifactById[artId_String] := Module[{cached, dir, files, rec, found = Missing["NotFound"]},
  cached = Lookup[$iArtifactIdRecCache, artId, Missing[]];
  If[AssociationQ[cached], Return[cached]];
  dir = iSub["snapshots", "DerivedArtifact"];
  If[FailureQ[dir] || ! DirectoryQ[dir], Return[Missing["NotFound"]]];
  files = iSVARFileNames["*.json", dir, Infinity];
  Do[
    rec = With[{s = iSVARReadString[f]}, If[StringQ[s], iFromJSON[s], $Failed]];
    If[AssociationQ[rec] && Lookup[rec, "ArtifactId", ""] === artId,
      found = Join[rec, <|"Ref" -> "snapshot:DerivedArtifact:" <> FileBaseName[f]|>];
      $iArtifactIdRecCache[artId] = found;
      Break[]],
    {f, files}];
  found];

iDefaultObjectPL[] :=
  If[NumericQ[$SourceVaultDefaultObjectPrivacyLevel],
    N[$SourceVaultDefaultObjectPrivacyLevel], 0.85];

(* ============================================================
   Rate limit (過剰実行対策)
   NBAccess は SourceVault* head を承認不要 (trusted package) として扱う。
   その代償として、高コスト/副作用のある公開関数は entry でこの sliding
   window limiter を通し、runaway loop や LLM 生成コードの暴走を止める。
   ============================================================ *)

If[! AssociationQ[$SourceVaultRateLimits],
  $SourceVaultRateLimits = <|
    "Ingest"        -> <|"Limit" -> 120, "WindowSeconds" -> 3600|>,
    "ComfyUISubmit" -> <|"Limit" -> 60,  "WindowSeconds" -> 3600|>,
    "Default"       -> <|"Limit" -> 600, "WindowSeconds" -> 3600|>|>];
If[! AssociationQ[$iSVRateLog], $iSVRateLog = <||>];  (* key -> {absTime..} *)

SourceVaultRateLimit[key_String] := Module[{cfg, lim, win, now, times},
  cfg = Lookup[$SourceVaultRateLimits, key,
    Lookup[$SourceVaultRateLimits, "Default", <||>]];
  If[! AssociationQ[cfg], cfg = <||>];
  lim = With[{l = Lookup[cfg, "Limit", 600]}, If[IntegerQ[l] && l > 0, l, 600]];
  win = With[{w = Lookup[cfg, "WindowSeconds", 3600]}, If[NumericQ[w] && w > 0, w, 3600]];
  now = AbsoluteTime[];
  times = Select[Lookup[$iSVRateLog, key, {}], # > now - win &];
  If[Length[times] >= lim,
    $iSVRateLog[key] = times;
    <|"Allowed" -> False, "Key" -> key, "Count" -> Length[times],
      "Limit" -> lim, "WindowSeconds" -> win,
      "Hint" -> "rate limit 超過。$SourceVaultRateLimits[\"" <> key <>
        "\"] で調整可。意図的な一括処理は window を待つか limit を上げる。"|>,
    $iSVRateLog[key] = Append[times, now];
    <|"Allowed" -> True, "Key" -> key, "Count" -> Length[times] + 1,
      "Limit" -> lim, "WindowSeconds" -> win|>]];
SourceVaultRateLimit[___] := <|"Allowed" -> True, "Key" -> "?", "Count" -> 0|>;

Options[SourceVaultResolveArtifactContent] = {"Materialize" -> Automatic};
SourceVaultResolveArtifactContent[uriOrId_String, OptionsPattern[]] := Module[
  {matOpt, hex, blob, bytes, mt, pl, fname, kind, file = Missing[],
   id, rec, prov, blobRef, text},
  matOpt = OptionValue["Materialize"];
  If[StringStartsQ[uriOrId, "sv://hash/"] || StringStartsQ[uriOrId, "blob:sha256:"],
    (* hash 直接参照: DerivedArtifact record を経ないため PL は fail-closed 既定 *)
    hex = iBlobHexFrom[uriOrId];
    If[hex === $Failed, Return[<|"Status" -> "Error", "Reason" -> "BadURI"|>]];
    blob = SourceVaultReadBlob[hex];
    If[Lookup[blob, "Status", ""] =!= "OK", Return[blob]];
    bytes = blob["Bytes"];
    mt = With[{m = Lookup[blob["Meta"], "MediaType", Missing[]]},
      If[StringQ[m], m, "application/octet-stream"]];
    fname = With[{f = Lookup[blob["Meta"], "Filename", Missing[]]},
      If[StringQ[f], f, Missing[]]];
    pl = iDefaultObjectPL[];
    kind = iArtifactMediaKind[mt];
    If[iArtifactShouldMaterialize[kind, matOpt],
      file = iMaterializeArtifactBytes[hex, bytes, mt, fname]];
    Return[<|"Status" -> "OK", "ArtifactId" -> Missing[],
      "Ref" -> "blob:sha256:" <> hex, "MediaKind" -> kind, "MediaType" -> mt,
      "PrivacyLevel" -> pl, "Bytes" -> bytes, "File" -> file, "Filename" -> fname|>]];
  (* sv://artifact/<id> または bare id *)
  id = StringReplace[uriOrId, "sv://artifact/" -> ""];
  rec = iFindDerivedArtifactById[id];
  If[! AssociationQ[rec],
    Return[<|"Status" -> "Error", "Reason" -> "ArtifactNotFound", "ArtifactId" -> id|>]];
  prov = With[{p = Lookup[rec, "IngestProvenance", <||>]}, If[AssociationQ[p], p, <||>]];
  pl = With[{p = Quiet @ Check[
      Lookup[Lookup[prov, "EffectivePolicy", <||>], "PrivacyLevel", Missing[]], Missing[]]},
    If[NumericQ[p], N[p], Missing[]]];
  If[! NumericQ[pl],
    pl = With[{p = Quiet @ Check[
        SourceVaultSnapshotPrivacyLevel[Lookup[rec, "Ref", ""]], Missing[]]},
      If[NumericQ[p], N[p], Missing[]]]];
  If[! NumericQ[pl], pl = iDefaultObjectPL[]];  (* fail-closed *)
  mt = With[{m = Lookup[prov, "MediaType", Missing[]]}, If[StringQ[m], m, Missing[]]];
  fname = With[{f = Lookup[prov, "Filename", Missing[]]}, If[StringQ[f], f, Missing[]]];
  blobRef = Lookup[prov, "BlobRef", Missing[]];
  If[StringQ[blobRef],
    (* binary artifact: blob から bytes *)
    blob = SourceVaultReadBlob[blobRef];
    If[Lookup[blob, "Status", ""] =!= "OK", Return[blob]];
    bytes = blob["Bytes"];
    If[! StringQ[mt],
      mt = With[{m = Lookup[blob["Meta"], "MediaType", Missing[]]},
        If[StringQ[m], m, "application/octet-stream"]]];
    kind = iArtifactMediaKind[mt];
    If[iArtifactShouldMaterialize[kind, matOpt],
      file = iMaterializeArtifactBytes[blob["Hash"], bytes, mt, fname]];
    <|"Status" -> "OK", "ArtifactId" -> id, "Ref" -> Lookup[rec, "Ref", Missing[]],
      "MediaKind" -> kind, "MediaType" -> mt, "PrivacyLevel" -> pl,
      "Bytes" -> bytes, "File" -> file, "Filename" -> fname|>,
    (* text artifact: record 本文 *)
    text = With[{t = Lookup[rec, "Text", ""]}, If[StringQ[t], t, ""]];
    <|"Status" -> "OK", "ArtifactId" -> id, "Ref" -> Lookup[rec, "Ref", Missing[]],
      "MediaKind" -> "Text", "MediaType" -> If[StringQ[mt], mt, "text/plain"],
      "PrivacyLevel" -> pl, "Text" -> text, "File" -> Missing[], "Filename" -> fname|>]];

(* ============================================================
   §17.12.7  Pointer (event-sourced, no overwrite-rename)
   ============================================================ *)

iPointerEventDir[name_String] := iSub["pointers", name, "events"];
iPointerCachePath[name_String] := iSub["pointers", name, "active.json"];

iPointerEvents[name_String] := Module[{dir = iPointerEventDir[name], files},
  If[FailureQ[dir] || ! DirectoryQ[dir], Return[{}]];
  files = FileNames["*.json", dir];
  Select[iFromJSON[iReadStringUTF8[#]] & /@ files, AssociationQ]
];

(* 2026-12-29: OK は event のファイルが本当にできたときだけ返す。できなければ Failure を返し、cache には触らない
   (正本は event なので、cache だけが進むと Replay の値と食い違う)。cache の書き込みの失敗は致命ではなく "CacheUpdated" で知らせる。
   本体は SourceVaultWithLock の中で評価されるので、Return は使わず Which の値で返す。 *)
SourceVaultAtomicUpdatePointer[name_String, value_, opts___] := Module[{lockRes},
  lockRes = SourceVaultWithLock["active-pointer:" <> name,
    Module[{evs, seq, ev, digest, stamp, dir, target, tmp, json, written, commit, cacheRec, cachePath},
      evs = iPointerEvents[name];
      seq = If[evs === {}, 1, Max[Lookup[#, "Sequence", 0] & /@ evs] + 1];
      ev = <|"EventClass" -> "PointerUpdated", "EventID" -> "evt:" <> CreateUUID[],
        "PointerName" -> name, "Sequence" -> seq, "Value" -> value,
        "CreatedAtUTC" -> iUTCNow[]|>;
      digest = SourceVaultSnapshotDigest[ev];
      ev = Join[ev, <|"Digest" -> digest|>];
      stamp = iSafeStamp[Lookup[ev, "CreatedAtUTC"]] <> "-" <> StringTake[CreateUUID[], 8];
      dir = iPointerEventDir[name];
      target = FileNameJoin[{dir, stamp <> ".json"}];
      tmp = iTmpName[target];
      json = iToJSON[ev];
      (* Quiet: 書き込みの message が SourceVaultWithLock の Check に届くと、下の Failure でなく $Failed が返る *)
      written = StringQ[json] && Quiet[iWriteStringUTF8[tmp, json]] === tmp && iWroteAllQ[tmp, json];
      (* target の名前は時刻と乱数を含むので、"Exists" も成功ではない *)
      commit = If[written, iCommitCreateOnly[tmp, target], None];
      Quiet @ If[FileExistsQ[tmp], DeleteFile[tmp]];
      Which[
        ! written, Failure["WriteFailed", <|"Path" -> tmp, "Pointer" -> name|>],
        commit =!= "Created", Failure["CommitFailed", <|"Path" -> target, "Pointer" -> name|>],
        True,
        (* active.json cache (正本ではない。reader は digest 検証し失敗時 replay) *)
        cacheRec = <|"PointerName" -> name, "Sequence" -> seq, "Value" -> value,
          "Digest" -> digest, "UpdatedAtUTC" -> iUTCNow[]|>;
        cachePath = iPointerCachePath[name];
        json = iToJSON[cacheRec];
        <|"Status" -> "OK", "Name" -> name, "Sequence" -> seq, "Value" -> value,
          "EventRef" -> Lookup[ev, "EventID"],
          "CacheUpdated" -> (StringQ[json] && Quiet[iWriteStringUTF8[cachePath, json]] === cachePath && iWroteAllQ[cachePath, json])|>]
    ], "TimeoutSeconds" -> 5];
  lockRes
];

SourceVaultPointerReplay[name_String, opts___] := Module[
  {evs, valid, top, cachePath, cache, cacheConsistent, seqs},
  evs = iPointerEvents[name];
  If[evs === {}, Return[<|"Status" -> "Empty", "Value" -> Missing["NoPointer"],
    "Sequence" -> 0, "EventCount" -> 0, "CacheConsistent" -> True|>]];
  (* digest 検証 *)
  valid = Select[evs, Function[e,
    SourceVaultSnapshotDigest[KeyDrop[e, "Digest"]] === Lookup[e, "Digest"]]];
  If[valid === {}, Return[Failure["PointerAllEventsCorrupt", <|"Name" -> name|>]]];
  seqs = Lookup[#, "Sequence", 0] & /@ valid;
  top = First @ MaximalBy[valid, Lookup[#, "Sequence", 0] &];
  (* cache 整合 *)
  cachePath = iPointerCachePath[name];
  cache = If[FileExistsQ[cachePath], iFromJSON[iReadStringUTF8[cachePath]], Missing[]];
  cacheConsistent = AssociationQ[cache] && Lookup[cache, "Sequence"] === Lookup[top, "Sequence"];
  <|"Status" -> "OK", "Value" -> Lookup[top, "Value"],
    "Sequence" -> Lookup[top, "Sequence"], "EventCount" -> Length[evs],
    "ValidCount" -> Length[valid], "CacheConsistent" -> cacheConsistent,
    "SequenceDuplicated" -> (Length[seqs] =!= Length[DeleteDuplicates[seqs]])|>
];

SourceVaultPointerHistory[name_String, opts___] := Module[{evs, valid},
  evs = iPointerEvents[name];
  valid = Select[evs, Function[e,
    SourceVaultSnapshotDigest[KeyDrop[e, "Digest"]] === Lookup[e, "Digest"]]];
  SortBy[
    <|"Sequence" -> Lookup[#, "Sequence"], "Value" -> Lookup[#, "Value"],
      "CreatedAtUTC" -> Lookup[#, "CreatedAtUTC"]|> & /@ valid,
    Lookup[#, "Sequence"] &]
];

(* ============================================================
   §17.12.10  GC / retention
   ============================================================ *)

$gcGraceSeconds = 24*3600;
SourceVaultGCGracePeriod[] := $gcGraceSeconds;

iAllBlobFiles[] := Module[{d = iSub["blobs"]},
  If[FailureQ[d] || ! DirectoryQ[d], {}, FileNames["*.blob", d, Infinity]]
];

Options[SourceVaultRunGC] = {"ConfirmDelete" -> False, "GraceSeconds" -> Automatic};
SourceVaultRunGC[OptionsPattern[]] := Module[
  {grace, confirm, consistency, blobs, now, candidates = {}, protected = {}, deleted = {},
   hex, refs, ageSec},
  confirm = TrueQ[OptionValue["ConfirmDelete"]];
  grace = OptionValue["GraceSeconds"] /. Automatic -> $gcGraceSeconds;
  (* replay 失敗 vault では GC しない (§17.12.10 fail-closed) *)
  consistency = SourceVaultCheckVaultConsistency["Quick" -> True];
  If[! TrueQ[Lookup[consistency, "Healthy"]],
    Return[<|"Status" -> "Skipped", "Reason" -> "VaultNotHealthy",
      "Consistency" -> consistency|>]];
  (* 2026-11-14 (保存時の暗号化の計画 段 4): 暗号化した snapshot / blob が 1 つでもある間は GC を止める。
     参照の走査が暗号文を取りこぼすと、暗号化した snapshot からしか参照されない blob を消してしまうため。
     再開は移行の完了と、参照の走査の試験の後 (段 6 以降)。 *)
  If[Module[{sd = iSub["snapshots"], bd = iSub["blobs"]},
      (StringQ[sd] && DirectoryQ[sd] && FileNames["*.sve", sd, Infinity] =!= {}) ||
      (StringQ[bd] && DirectoryQ[bd] && FileNames["*.sve", bd, Infinity] =!= {})],
    Return[<|"Status" -> "Skipped", "Reason" -> "AtRestGCPaused",
      "MessageTemplate" -> "暗号化した snapshot / blob がある間は GC を止めています。"|>]];
  blobs = iAllBlobFiles[];
  now = AbsoluteTime[];
  Do[
    hex = FileBaseName[bf];
    ageSec = now - AbsoluteTime[FileDate[bf, "Modification"]];
    refs = SourceVaultBlobRefs[hex];
    Which[
      Lookup[refs, "RefCount"] > 0, Null,  (* 参照あり: 保持 *)
      ageSec < grace, AppendTo[protected, <|"Hash" -> hex, "Reason" -> "GracePeriod",
        "AgeSeconds" -> Round[ageSec]|>],
      True, AppendTo[candidates, <|"Hash" -> hex, "Path" -> bf,
        "AgeSeconds" -> Round[ageSec]|>]
    ],
    {bf, blobs}];
  If[confirm,
    Do[Quiet @ DeleteFile[Lookup[c, "Path"]];
       Quiet @ DeleteFile[StringReplace[Lookup[c, "Path"], ".blob" -> ".meta.json"]];
       AppendTo[deleted, Lookup[c, "Hash"]],
      {c, candidates}]];
  <|"Status" -> If[confirm, "Deleted", "DryRun"],
    "Candidates" -> candidates, "Deleted" -> deleted,
    "ProtectedByInFlightWrite" -> protected,
    "GraceSeconds" -> grace, "Confirmed" -> confirm|>
];

SourceVaultGCDryRun[opts___] := SourceVaultRunGC["ConfirmDelete" -> False, opts];

SourceVaultRetentionPlan[scope_:All, opts___] := Module[{blobs, plan},
  blobs = iAllBlobFiles[];
  plan = Function[bf, Module[{hex = FileBaseName[bf], refs},
    refs = SourceVaultBlobRefs[hex];
    <|"Hash" -> hex, "RefCount" -> Lookup[refs, "RefCount"],
      "Referenced" -> (Lookup[refs, "RefCount"] > 0),
      "AgeSeconds" -> Round[AbsoluteTime[] - AbsoluteTime[FileDate[bf, "Modification"]]]|>]] /@ blobs;
  <|"Status" -> "OK", "Scope" -> scope, "BlobCount" -> Length[plan], "Plan" -> plan|>
];

(* ============================================================
   §17.12.11  Consistency check / concurrent write test
   ============================================================ *)

Options[SourceVaultCheckVaultConsistency] = {"Quick" -> False};
SourceVaultCheckVaultConsistency[OptionsPattern[]] := Module[
  {quick, eventFiles, evChecks, ids, idUnique, idCollisions = {}, digestMismatches = {},
   sidecarMissing = {}, blobMismatches = {}, orphanTmps = {}, staleLocks = {},
   ptrIssues = {}, pointerNames, blobs, now, healthy, ev, sidecar, hexExp,
   tmpFiles, ld, owner},
  quick = TrueQ[OptionValue["Quick"]];

  (* 1,2: event digest 一致 + EventID 一意 *)
  eventFiles = iAllEventFiles[];
  ids = {};
  Do[
    ev = iFromJSON[iReadStringUTF8[ef]];
    If[AssociationQ[ev],
      AppendTo[ids, Lookup[ev, "EventID"]];
      If[SourceVaultSnapshotDigest[KeyDrop[ev, "Digest"]] =!= Lookup[ev, "Digest"],
        AppendTo[digestMismatches, ef]];
      sidecar = StringReplace[ef, ".json" -> ".sha256"];
      If[! FileExistsQ[sidecar], AppendTo[sidecarMissing, ef]]
    ],
    {ef, eventFiles}];
  (* 同一 EventID で digest が異なる場合のみ collision (path は eventId 由来で本来一意) *)
  idUnique = Length[ids] === Length[DeleteDuplicates[ids]];

  (* 3,4: pointer sequence 単調 + cache 整合 *)
  pointerNames = Module[{d = iSub["pointers"]},
    If[DirectoryQ[d], FileBaseName /@ Select[FileNames["*", d], DirectoryQ], {}]];
  Do[
    Module[{rep = SourceVaultPointerReplay[pn]},
      If[FailureQ[rep], AppendTo[ptrIssues, <|"Pointer" -> pn, "Issue" -> "ReplayFailed"|>]];
      If[AssociationQ[rep] && TrueQ[Lookup[rep, "SequenceDuplicated"]],
        AppendTo[ptrIssues, <|"Pointer" -> pn, "Issue" -> "SequenceDuplicated"|>]];
      If[AssociationQ[rep] && ! TrueQ[Lookup[rep, "CacheConsistent"]],
        AppendTo[ptrIssues, <|"Pointer" -> pn, "Issue" -> "CacheInconsistent"|>]]
    ],
    {pn, pointerNames}];

  (* 5: blob hash 整合 (quick では skip) *)
  If[! quick,
    blobs = iAllBlobFiles[];
    Do[hexExp = FileBaseName[bf];
      If[With[{bb = iReadFileFresh[bf]}, ! ByteArrayQ[bb] || iSHA256Hex[bb] =!= hexExp], AppendTo[blobMismatches, bf]],
      {bf, blobs}]];

  (* 7: orphan tmp (grace 超過) *)
  now = AbsoluteTime[];
  tmpFiles = Module[{r = iResolveRoot[]},
    If[StringQ[r], FileNames["*.tmp.*", r, Infinity], {}]];
  orphanTmps = Select[tmpFiles,
    (now - AbsoluteTime[FileDate[#, "Modification"]]) > $gcGraceSeconds &];

  (* 8: stale lock *)
  Module[{d = iSub["runtime", "locks"]},
    If[DirectoryQ[d],
      Do[owner = iReadLockOwner[ld];
        If[iLockStaleQ[owner], AppendTo[staleLocks, FileBaseName[ld]]],
        {ld, Select[FileNames["*.lockdir", d], DirectoryQ]}]]];

  healthy = idUnique && digestMismatches === {} && idCollisions === {} &&
    blobMismatches === {} && ptrIssues === {};

  <|"Status" -> "OK", "Healthy" -> healthy,
    "EventCount" -> Length[eventFiles],
    "EventIdUnique" -> idUnique,
    "EventDigestMismatches" -> digestMismatches,
    "EventIdCollisions" -> idCollisions,
    "SidecarMissing" -> sidecarMissing,
    "PointerIssues" -> ptrIssues,
    "BlobHashMismatches" -> blobMismatches,
    "OrphanTmp" -> orphanTmps,
    "StaleLocks" -> staleLocks,
    "Quick" -> quick|>
];

(* 単一 kernel での逐次/並行 write 検証 + idempotency / collision 検出 *)
Options[SourceVaultConcurrentWriteTest] = {
  "Processes" -> 2, "PerProcessEvents" -> 100, "Parallel" -> False};
SourceVaultConcurrentWriteTest[OptionsPattern[]] := Module[
  {nProc, perProc, parallel, root, writer, results, allEvents, consistency,
   idemId, idemA, idemB, collId, collA, collB, blobR, blobR2, ptrR, passed, criteria},
  nProc = OptionValue["Processes"];
  perProc = OptionValue["PerProcessEvents"];
  parallel = TrueQ[OptionValue["Parallel"]];
  root = iResolveRoot[];
  If[FailureQ[root], Return[root]];

  writer = Function[{procIdx},
    Table[
      SourceVaultAppendEvent[<|"EventClass" -> "ConcurrentWriteTest",
        "Proc" -> procIdx, "N" -> k, "Payload" -> CreateUUID[]|>],
      {k, perProc}]];

  results =
    If[parallel && Length[Quiet @ Kernels[]] > 0 && StringQ[$coreFile],
      Quiet @ Check[
        ParallelEvaluate[Block[{$CharacterEncoding = "UTF-8"}, Get[$coreFile]];];
        ParallelTable[writer[p], {p, nProc}],
        writer /@ Range[nProc]],
      writer /@ Range[nProc]];

  allEvents = Flatten[results];

  (* idempotency: 同 EventID を 2 回 append → 2 回目 Idempotent True *)
  idemId = "evt:" <> CreateUUID[];
  idemA = SourceVaultAppendEvent[<|"EventID" -> idemId, "EventClass" -> "IdemTest", "V" -> 1|>];
  idemB = SourceVaultAppendEvent[<|"EventID" -> idemId, "EventClass" -> "IdemTest", "V" -> 1|>];

  (* collision: 同 EventID で内容違い → EventIdCollision *)
  collId = "evt:" <> CreateUUID[];
  collA = SourceVaultAppendEvent[<|"EventID" -> collId, "EventClass" -> "CollTest", "V" -> 1|>];
  collB = SourceVaultAppendEvent[<|"EventID" -> collId, "EventClass" -> "CollTest", "V" -> 2|>];

  (* blob idempotency *)
  blobR = SourceVaultCommitBlob["concurrent-test-payload"];
  blobR2 = SourceVaultCommitBlob["concurrent-test-payload"];

  (* pointer *)
  Do[SourceVaultAtomicUpdatePointer["concurrent-test-pointer", k], {k, 5}];
  ptrR = SourceVaultPointerReplay["concurrent-test-pointer"];

  consistency = SourceVaultCheckVaultConsistency[];

  criteria = <|
    "NoEventIdCollisionInBulk" -> AllTrue[allEvents, Lookup[#, "Status"] === "OK" &],
    "IdempotentRetry" -> (Lookup[idemB, "Idempotent"] === True &&
      Lookup[idemA, "Digest"] === Lookup[idemB, "Digest"]),
    "CollisionDetected" -> (Lookup[collA, "Status"] === "OK" &&
      Lookup[collB, "Status"] === "EventIdCollision"),
    "BlobIdempotent" -> (Lookup[blobR, "Hash"] === Lookup[blobR2, "Hash"] &&
      Lookup[blobR2, "Existed"] === True),
    "PointerSequenceOK" -> (Lookup[ptrR, "Sequence"] >= 5 &&
      ! TrueQ[Lookup[ptrR, "SequenceDuplicated"]]),
    "ConsistencyHealthy" -> TrueQ[Lookup[consistency, "Healthy"]]
  |>;
  passed = AllTrue[Values[criteria], TrueQ];

  <|"Status" -> "OK", "Passed" -> passed, "Criteria" -> criteria,
    "Processes" -> nProc, "PerProcessEvents" -> perProc, "Parallel" -> parallel,
    "BulkEventsWritten" -> Length[allEvents],
    "Consistency" -> consistency|>
];

End[]  (* `CorePrivate` *)

EndPackage[]  (* SourceVault` *)
(* ロード時ヘルプは削除。API 一覧は SourceVault_info/docs を参照。 *)
