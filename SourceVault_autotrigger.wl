(* ::Package:: *)

(* ============================================================
   SourceVault_autotrigger.wl

   SourceVault auto-trigger scheduler.
   Phase 1 increment 1: registry FOUNDATION only (side-effect free
   by default). NO tick, NO dispatch, NO execution here.

   Implemented in this increment:
     - TriggerSpec structural schema + validation
     - per-trigger registry storage (compiled/auto-triggers/<id>.wxf)
     - register (DryRun default = validate only, no write)
     - list / get / new-id
     - status

   Storage format note: the spec (3.1) suggests <triggerId>.wl, but
   this implementation stores <triggerId>.wxf instead. Rationale:
     - reading a .wl via Get[] would EXECUTE the file; a tampered
       registry file would then run arbitrary code, contradicting the
       spec's own rule (19: never ToExpression the registry). WXF is
       DESERIALIZED, not evaluated -> safe.
     - WXF round-trips WL values the spec uses (Missing[...], Automatic,
       All, Quantity[...]) losslessly, which JSON cannot.

   Later increments added: schedule / condition matching, diagnostics
   gate, tick, dispatch (sync / async subkernel / workflow), scheduler
   registration, UI layer, SpecificMachine placement enforcement
   (validation + job RequiredMachineTags + per-machine dispatch gate),
   and prompt-to-spec parsing (SourceVaultParseAutoTriggerPrompt:
   deterministic patterns first, optional LLM hook fill).

   Still deferred: WorkerPool load balance / failover, machine-health-
   aware eligible-set (liveness of the required machine), cloud comms,
   update / delete / enable flows.

   Design constraints (rule 11 / rule 30 / spec 2.3):
     - Extension of the SourceVault` context, Get[]-loadable, loads
       standalone. No Needs["ClaudeRuntime`"] / ["ClaudeOrchestrator`"].
     - Idempotent reload. All-ASCII source (defer Japanese usage).
   ============================================================ *)

BeginPackage["SourceVault`"];

Quiet[ClearAll[
  "SourceVault`$SourceVaultAutoTriggerVersion",
  "SourceVault`SourceVaultAutoTriggerStatus",
  "SourceVault`SourceVaultNewAutoTriggerId",
  "SourceVault`SourceVaultValidateAutoTrigger",
  "SourceVault`SourceVaultRegisterAutoTrigger",
  "SourceVault`SourceVaultListAutoTriggers",
  "SourceVault`SourceVaultGetAutoTrigger",
  "SourceVault`SourceVaultAutoTriggerScheduleMatch",
  "SourceVault`SourceVaultAutoTriggerNextFire",
  "SourceVault`SourceVaultAutoTriggerConditionMatch",
  "SourceVault`SourceVaultAutoTriggerDiagnosticsGate",
  "SourceVault`SourceVaultAutoTriggerEvaluateTrigger",
  "SourceVault`SourceVaultAutoTriggerTick",
  "SourceVault`SourceVaultAutoTriggerJobQueue",
  "SourceVault`SourceVaultAutoTriggerDispatchJobs",
  "SourceVault`SourceVaultAutoTriggerRunHistory",
  "SourceVault`SourceVaultAutoTriggerDispatchAsync",
  "SourceVault`SourceVaultAutoTriggerPoll",
  "SourceVault`SourceVaultAutoTriggerRunningJobs",
  "SourceVault`SourceVaultAutoTriggerStartScheduler",
  "SourceVault`SourceVaultAutoTriggerStopScheduler",
  "SourceVault`SourceVaultAutoTriggerSchedulerStatus",
  "SourceVault`SourceVaultStartWorkflowForAutoTrigger",
  "SourceVault`SourceVaultAutoTriggerDispatchWorkflows",
  "SourceVault`SourceVaultAutoTriggerRunningWorkflows",
  "SourceVault`SourceVaultAutoTriggerCapability",
  "SourceVault`SourceVaultAutoTriggerListData",
  "SourceVault`SourceVaultAutoTriggerPanel",
  "SourceVault`SourceVaultAutoTriggerSourceIdResolver",
  "SourceVault`SourceVaultAutoTriggerForTarget",
  "SourceVault`SourceVaultAutoTriggerStatusCell",
  "SourceVault`SourceVaultAutoTriggerSourcesURIResolver",
  "SourceVault`SourceVaultAutoTriggerKnownMachineTags",
  "SourceVault`SourceVaultParseAutoTriggerPrompt",
  "SourceVault`SourceVaultEnqueueWorkflowRun",
  "SourceVault`SourceVaultAutoTriggerDispatchCatalogRuns",
  "SourceVault`SourceVaultRemoteWorkflowResult",
  "SourceVault`SourceVaultAutoTriggerWatchRemoteRun",
  "SourceVault`SourceVaultAutoTriggerPublishCatalogRuns",
  "SourceVault`SourceVaultAutoTriggerHeadlessDispatchTick",
  "SourceVault`SourceVaultHeadlessDispatchEnabledQ",
  "SourceVault`SourceVaultEnableHeadlessDispatch",
  "SourceVault`SourceVaultDisableHeadlessDispatch"
]];

$SourceVaultAutoTriggerVersion = "0.1-phase1.4";

SourceVaultAutoTriggerStatus::usage =
  "SourceVaultAutoTriggerStatus[] returns the auto-trigger subsystem status \
(version, registry directory, registered-trigger count). Phase 1 registry \
foundation only: no tick / dispatch / execution.";

SourceVaultNewAutoTriggerId::usage =
  "SourceVaultNewAutoTriggerId[] returns a fresh trigger id of the form \
\"autotrg-XXXXXXXXXXXX\".";

SourceVaultValidateAutoTrigger::usage =
  "SourceVaultValidateAutoTrigger[spec_Association] structurally validates a \
TriggerSpec (required keys, Type, TargetType / Owner.Mode / Schedule.Kind / \
ExecutionPlacement.Mode enums, Enabled boolean). ExecutionPlacement Mode \
\"SpecificMachine\" additionally REQUIRES a non-empty RequiredMachineTags list \
(spec 3.1); tags not found among the known machines (this machine + the \
diagnostics machine registry) are a warning only. Returns <|\"Valid\" -> Bool, \
\"Issues\" -> {...}, \"Warnings\" -> {...}, \"TriggerId\" -> _|>. Does NOT check \
live target existence / URI resolution (deferred to dispatch-time layers).";

SourceVaultRegisterAutoTrigger::usage =
  "SourceVaultRegisterAutoTrigger[spec_Association, opts] validates a TriggerSpec \
and, only when \"DryRun\" -> False, atomically writes it to \
compiled/auto-triggers/<TriggerId>.wxf. Default \"DryRun\" -> True (validate + \
report the target path, write nothing). Returns a status Association.";

SourceVaultListAutoTriggers::usage =
  "SourceVaultListAutoTriggers[opts] returns a list of registered-trigger \
summaries (TriggerId / Name / Enabled / TargetType / UpdatedAt) read from the \
per-trigger registry files.";

SourceVaultGetAutoTrigger::usage =
  "SourceVaultGetAutoTrigger[triggerId_String] returns the full stored TriggerSpec \
Association, or Missing[\"NotFound\"].";

SourceVaultAutoTriggerScheduleMatch::usage =
  "SourceVaultAutoTriggerScheduleMatch[schedule_Association, lastCheck, now] \
implements the spec 4.7 interval-overlap semantics: it returns whether a fire \
time exists in the half-open interval (lastCheck, now]. lastCheck / now may be \
ISO date strings, DateObjects, or AbsoluteTimes. Pure / side-effect-free. \
Supports Schedule Kind \"Alarm\", \"CalendarPattern\" (Fields + N-week Interval), \
and \"Timer\" (needs an anchor). Returns <|\"Matched\" -> Bool, \"FireTimes\" -> \
{ISO...}, \"Capped\" -> Bool, \"Notes\" -> {...}|>.";

SourceVaultAutoTriggerNextFire::usage =
  "SourceVaultAutoTriggerNextFire[schedule_Association, from, opts] returns the \
next fire time strictly after `from` (ISO string), searching forward up to a \
horizon (option \"HorizonDays\", default 366), or Missing[\"NoFireWithinHorizon\"]. \
Pure / side-effect-free; for preview.";

SourceVaultAutoTriggerConditionMatch::usage =
  "SourceVaultAutoTriggerConditionMatch[condition_Association, context_Association] \
evaluates a Condition DSL node (spec 5): Boolean nodes AllOf / AnyOf / Not (empty \
AllOf = True, empty AnyOf = False) and atoms. READ-ONLY. The SourceVaultEvent atom \
is evaluated against context[\"Events\"] (a synthetic event list, for testing) or, \
when absent, the live SourceVaultSourceEvents[] log (weakly). It maps the spec's \
EventType vocabulary (Updated/Deleted/...) onto the actual log vocabulary \
(VersionedUpdate/Retraction/...), filters by SourceId, and windows by \
context[\"WatermarkEventId\"] (events appended AFTER that EventId). Other atom \
types (SourceVaultPredicate / OrchestratorEvent / ApprovalState / QueueState) and \
URI->SourceId resolution are deferred and reported in \"Notes\". Returns \
<|\"Matched\" -> Bool, \"Notes\" -> {...}|>.";

SourceVaultAutoTriggerDiagnosticsGate::usage =
  "SourceVaultAutoTriggerDiagnosticsGate[spec_Association, context_Association] \
decides whether a trigger MAY dispatch, given diagnostics health (spec 3.3). \
Component-scoped: only the components the workflow needs are checked \
(spec DiagnosticsPolicy.RequiredComponents; Automatic -> {\"LicensePool\"}). \
RequiredHealth \"OK\" requires every required component OK; \"DegradedAccepted\" \
also allows Degraded but never Failing. The doctor result is taken from \
context[\"Doctor\"] (for testing) or the live SourceVaultDiagnosticsLightweightDoctor \
(weakly; machine-local, the safe fallback while multi-PC rollup is not wired). \
RequireDiagnosticsReady -> False, or an exempt system-doctor workflow \
(CreatedBy \"System\" / context[\"Exempt\"] -> True), bypass the gate. Judgment \
only; performs no dispatch. Returns <|\"Allowed\" -> Bool, \"Reason\" -> _, \
\"RequiredComponents\" -> {...}, \"BlockingComponents\" -> {...}, ...|>.";

SourceVaultAutoTriggerEvaluateTrigger::usage =
  "SourceVaultAutoTriggerEvaluateTrigger[spec_Association, context_Association] \
composes the full per-trigger decision in order: Enabled -> Owner -> Schedule \
(spec 4.7) -> Condition (spec 5) -> DiagnosticsGate (spec 3.3) -> Placement. \
PURE / no IO / NO DISPATCH: when every check passes it returns a built (not \
executed) job record with a DispatchSlotKey for later dedup. context supplies \
\"Now\" / \"LastCheck\" (ISO), \"MachineTag\", \"Events\", \"Doctor\" (all \
optional with safe defaults). Returns <|\"WouldFire\" -> Bool, \"Stage\" -> _, \
\"Reason\" -> _, \"Job\" -> _ (when WouldFire), ...|>. The first failing stage \
short-circuits.";

SourceVaultAutoTriggerTick::usage =
  "SourceVaultAutoTriggerTick[opts] reads the enabled triggers from the registry, \
evaluates each via SourceVaultAutoTriggerEvaluateTrigger against the live context \
(now / per-trigger LastCheck state / live source events / machine-local doctor), \
and for triggers that pass every check APPENDS a built job to the append-only job \
log (autotrigger/jobs.jsonl) and advances the per-trigger LastCheck state. It does \
NOT dispatch / execute anything (Dispatched -> False). Same DispatchSlotKey is \
de-duplicated against the existing log. Defers (no-op) when the runtime is \
AsyncActive. Options: \"DryRun\" -> False (when True, evaluate only; write nothing), \
\"LastCheckOverride\" -> Automatic (an ISO string forces the evaluation-window \
lower bound for all triggers; for testing / manual catch-up). Returns a tick \
summary. On the very first tick for a trigger the window is empty (state seeded to \
now) so it does not fire; use LastCheckOverride to evaluate a back-window.";

SourceVaultAutoTriggerJobQueue::usage =
  "SourceVaultAutoTriggerJobQueue[opts] returns the built jobs from the append-only \
job log (autotrigger/jobs.jsonl). Option \"Status\" -> All filters by job Status \
(e.g. \"Built\").";

SourceVaultAutoTriggerDispatchJobs::usage =
  "SourceVaultAutoTriggerDispatchJobs[opts] dispatches built jobs that have not yet \
completed (de-duplicated by DispatchSlotKey against the run log). For each it \
re-checks the diagnostics gate and the subprocess-seat budget, claims the slot, \
and runs the target in a SUBKERNEL (subprocess pool; never the main kernel) under \
a time constraint, then records the run to autotrigger/runs.jsonl. This increment \
only really executes the harmless self-test target TargetType \"PureComputation\" \
(a bounded pure computation in a subkernel, returning its subprocess id to prove \
out-of-process execution); real PromptRoute / Workflow executors are NOT wired \
yet and are recorded as \"ExecutorNotWired\". No LLM / Front End / network / \
dangerous side effects. Placement gate: a job whose ExecutionPlacement is \
\"SpecificMachine\" is executed only on a machine whose tag is in the job's \
RequiredMachineTags (case-insensitive); other machines skip it \
(NotEligibleMachine), leaving it Built for the required machine's dispatcher \
(jobs.jsonl is shared via the vault root). Options: \"DryRun\" -> False, \
\"MaxJobs\" -> 1 (cap per call), \"TimeConstraintSeconds\" -> 30. Returns a \
dispatch summary.";

SourceVaultAutoTriggerRunHistory::usage =
  "SourceVaultAutoTriggerRunHistory[opts] returns the run records from \
autotrigger/runs.jsonl. Option \"Status\" -> All filters (e.g. \"Completed\").";

SourceVaultAutoTriggerDispatchAsync::usage =
  "SourceVaultAutoTriggerDispatchAsync[opts] dispatches async-eligible built jobs \
WITHOUT blocking the main kernel: each is submitted to a persistent clean subkernel \
(ParallelSubmit; subprocess pool, NOT the process pool, and NOT a wolframscript \
process whose heavy init hangs headless) which runs it in the background and writes \
a result file. The call returns immediately. Only TargetType \"PureComputation\" is \
async-eligible here; PromptRoute is main-kernel-gated (manual only). \
SpecificMachine jobs whose RequiredMachineTags exclude this machine are not \
picked up. Use SourceVaultAutoTriggerPoll to finalize. Options: \
\"MaxConcurrent\" -> 1, \"TimeConstraintSeconds\" -> 120.";

SourceVaultAutoTriggerPoll::usage =
  "SourceVaultAutoTriggerPoll[] advances the subkernel queue and finalizes async \
jobs whose result file has appeared (records Completed/Failed to runs.jsonl and \
harvests the subkernel). Jobs past their TimeConstraint are recorded TimedOut. \
Non-blocking; intended to be called from the shared polling tick (next increment).";

SourceVaultAutoTriggerRunningJobs::usage =
  "SourceVaultAutoTriggerRunningJobs[] returns the currently in-flight async jobs \
(slot / trigger / elapsed seconds / time constraint).";

SourceVaultAutoTriggerStartScheduler::usage =
  "SourceVaultAutoTriggerStartScheduler[opts] registers the auto-trigger scheduler \
on claudecode's shared polling base (ClaudeRegisterPollingTick), weakly and OPT-IN \
(not started on load). Each fire (throttled to \"IntervalSeconds\", default 60) \
runs, non-blocking: Poll (finalize finished async jobs) -> Tick (evaluate enabled \
triggers, build jobs) -> DispatchAsync (submit async-eligible jobs to subkernels). \
Main-kernel-gated targets (PromptRoute) are NOT auto-dispatched here (they would \
block); they remain manual. Defers while the runtime is AsyncActive. The subkernel \
pool is pre-launched here so the tick never blocks on kernel startup. It does NOT \
create its own ScheduledTask (rule 95).";

SourceVaultAutoTriggerStopScheduler::usage =
  "SourceVaultAutoTriggerStopScheduler[] unregisters the auto-trigger scheduler \
from the shared polling base.";

SourceVaultAutoTriggerSchedulerStatus::usage =
  "SourceVaultAutoTriggerSchedulerStatus[] reports whether the scheduler is \
registered on the shared tick, the interval, the last scheduler-tick summary, and \
the in-flight async jobs.";

SourceVaultStartWorkflowForAutoTrigger::usage =
  "SourceVaultStartWorkflowForAutoTrigger[wid_String, metadata_Association] is the \
auto-trigger adapter onto ClaudeOrchestrator. It weakly checks orchestrator \
availability and, if present, kicks off ClaudeRunWorkflow[wid, \"Async\"->True] \
(non-blocking: returns immediately while the workflow advances on the shared \
polling tick). SourceVaultStartWorkflowForAutoTrigger[spec_Association, metadata] \
first instantiates the net via ClaudeCreateWorkflowNet[spec] and kicks that off. \
Returns <|\"Status\", \"WorkflowId\", ...|>. Does NOT block on completion; poll \
via SourceVaultAutoTriggerPoll / ClaudeAsyncJobInfo.";

SourceVaultAutoTriggerDispatchWorkflows::usage =
  "SourceVaultAutoTriggerDispatchWorkflows[opts] kicks off Built WorkflowRoute / \
WorkflowTemplate jobs non-blocking via ClaudeRunWorkflow Async (main kernel, gated \
on LicensePool). FE-required targets are deferred (not auto-run from the tick). \
SpecificMachine jobs whose RequiredMachineTags exclude this machine are not \
picked up. Options: \"MaxConcurrent\"->1, \"TimeConstraintSeconds\"->600.";

SourceVaultAutoTriggerRunningWorkflows::usage =
  "SourceVaultAutoTriggerRunningWorkflows[] returns the workflow runs kicked off by \
the auto-trigger and still being polled (wid / trigger / elapsed).";

SourceVaultAutoTriggerCapability::usage =
  "SourceVaultAutoTriggerCapability[spec] derives the list-display classification of \
a trigger (spec section 8): <|\"AutoRunCapability\", \"ExecutionMode\" (label), \
\"AutoEligible\"|>. HeadlessAsync for subkernel / workflow-async targets; \
BlockingSyncUserInitiated for main-kernel PromptRoute; FrontendRequired for \
FE-bound workflows; Unknown otherwise.";

SourceVaultAutoTriggerListData::usage =
  "SourceVaultAutoTriggerListData[] returns one row Association per registered \
trigger for the UI: TriggerId / Name / Enabled / ExecutionMode / Placement \
(\:5b9f\:884cPC label: \:74b0\:5883\:975e\:4f9d\:5b58 | pool: <name> | \:56fa\:5b9a: <tags>) / AutoRunCapability \
/ AutoToggle (ON|OFF|\:4e0d\:53ef) / Priority / NextFire / LastRunStatus / HasError / \
ErrorSummary (cloud-safe metadata only). Pure read; no dispatch.";

SourceVaultAutoTriggerPanel::usage =
  "SourceVaultAutoTriggerPanel[] renders a Grid of the registered triggers with \
execution mode, auto-run capability, auto toggle state, a colored priority badge, \
next fire and last run, plus a warning icon for triggers whose last run failed - \
clicking the icon opens the saved (metadata-only) error summary. A diagnostics \
status band is shown on top when SourceVault_diagnostics is loaded.";

SourceVaultAutoTriggerSourceIdResolver::usage =
  "SourceVaultAutoTriggerSourceIdResolver is a settable hook: a function uri -> \
SourceId (String) used by SourceVaultEvent conditions to reconcile a canonical \
sv:// URI to the internal SourceId the event log keys by. Defaults to Automatic \
(no built-in resolver); until wired, a URI atom matches only events that carry \
that URI directly.";

SourceVaultAutoTriggerForTarget::usage =
  "SourceVaultAutoTriggerForTarget[targetType, targetId] returns the \
SourceVaultAutoTriggerListData row for the registered trigger whose Target matches \
(e.g. a WorkflowTemplate trigger for a catalog slug), or Missing[\"NoTrigger\"]. \
Lets the existing workflow / saved-prompt lists show auto-run status per row.";

SourceVaultAutoTriggerStatusCell::usage =
  "SourceVaultAutoTriggerStatusCell[targetType, targetId] renders a compact cell \
(auto toggle badge + priority + warning icon) for the trigger on that target, or a \
gray dash when none is registered. Designed to drop into an existing list Grid.";

SourceVaultAutoTriggerSourcesURIResolver::usage =
  "SourceVaultAutoTriggerSourcesURIResolver[uri] resolves a canonical sv:// URI to \
a SourceId via SourceVaultSources (opt-in; assign it to \
SourceVaultAutoTriggerSourceIdResolver to let SourceVaultEvent conditions match by \
URI). Returns Missing when the URI is not found or the sources listing is \
unavailable.";

SourceVaultAutoTriggerKnownMachineTags::usage =
  "SourceVaultAutoTriggerKnownMachineTags[] returns the machine tags known to \
this vault: this machine's tag, the AUTHORITATIVE runtime machine list \
(SourceVaultListRuntimeMachines, the PCs actually sharing the vault per the \
on-disk runtime/ tree), and every MachineTag in the diagnostics machine \
registry (weakly; the registry is unioned in but is not the source of truth, \
since it can lag or carry stale test entries). All refs are weak (no service \
manager / diagnostics -> just this machine). Used by the SpecificMachine \
placement validation (unknown-tag warning) and by \
SourceVaultParseAutoTriggerPrompt (machine-name detection in prompts).";

SourceVaultParseAutoTriggerPrompt::usage =
  "SourceVaultParseAutoTriggerPrompt[prompt_String, target_Association, opts] \
converts a natural-language trigger request (Japanese / English) into a \
TriggerSpec (spec 10). Deterministic-first, NO LLM needed for the common \
forms: schedule (\:6bce\:9031/\:9694\:9031/\:6bce\:65e5/\:6bce\:6708/N\:6642\:9593\:3054\:3068/ISO alarm/N\:6642\:9593\:5f8c timer, \
weekly/daily/every N hours), sv:// URIs + \:66f4\:65b0 -> SourceVaultEvent Updated \
condition, machine placement (\"<tag>\:3067\:5b9f\:884c\" / \"run on <tag>\" / any known \
machine tag in the prompt -> ExecutionPlacement SpecificMachine + \
RequiredMachineTags), priority words, and \"1\:56de\:3060\:3051\" -> MaxRunsPerWindow \
1/day. When the SCHEDULE cannot be parsed and an LLM hook is available \
(option \"LLMFunction\" -> fn, or the settable hook \
SourceVaultAutoTriggerPromptLLM), the LLM fills only the missing slots: it \
receives one instruction+prompt String, must return a JSON object (spec \
10.2), which is RawJSON-parsed (NEVER ToExpression) and key-whitelisted. The \
original prompt is stored HashOnly (privacy default). Returns \
<|\"Status\" -> \"OK\"|\"NeedsClarification\"|\"Failed\", \"TriggerSpec\" -> spec \
(always Enabled -> False; review then SourceVaultRegisterAutoTrigger), \
\"Explanation\", \"Questions\", \"Warnings\", \"Validation\", \
\"NextFirePreview\"|>. Options: \"TimeZone\" -> \"Asia/Tokyo\", \
\"KnownMachineTags\" -> Automatic, \"LLMFunction\" -> Automatic, \"Now\" -> \
Automatic (ISO string for reproducible tests).";

SourceVaultEnqueueWorkflowRun::usage =
  "SourceVaultEnqueueWorkflowRun[slug_String, machineTag_String, opts] enqueues a \
one-shot \"run this catalog workflow (slug) on <machineTag>\" job into the shared \
auto-trigger job log (autotrigger/jobs.jsonl). The job is self-contained \
(SpecificMachine placement, no registered trigger); the TARGET PC's scheduler \
picks it up via the same placement gate as auto-triggers and runs it locally via \
SourceVaultRunWorkflowAsync. Used by the workflow-list panel's per-row run button \
when a NON-local machine is chosen (a local run executes immediately instead). \
Option \"Form\" -> \"run\". Returns <|\"Status\" -> \"Enqueued\" | \"EnqueueFailed\", \
\"Slug\", \"MachineTag\", \"DispatchSlotKey\", \"EligibleHere\", \"Note\"|>. NOTE: \
the target PC picks the job up either via the FE scheduler \
(SourceVaultAutoTriggerStartScheduler[], auto-started on FE main kernels) or, \
on an FE-less compute node, via the SourceVault service's headless dispatch \
mode (opt-in: SourceVaultEnableHeadlessDispatch[machineTag]).";

SourceVaultAutoTriggerDispatchCatalogRuns::usage =
  "SourceVaultAutoTriggerDispatchCatalogRuns[opts] runs the CatalogWorkflow jobs \
(enqueued by SourceVaultEnqueueWorkflowRun) that THIS machine is allowed to \
execute (placement gate: RequiredMachineTags includes this machine). Each is \
launched non-blocking via SourceVaultRunWorkflowAsync (external process) and \
recorded to autotrigger/runs.jsonl as CatalogRunSubmitted (a spoken-for terminal \
status, so it is not re-dispatched). No orchestrator dependency. Wired into the \
scheduler tick, so a machine with the scheduler running auto-picks up runs \
addressed to it. Option \"MaxRuns\" -> 4 per call. Returns a dispatch summary.";

SourceVaultRemoteWorkflowResult::usage =
  "SourceVaultRemoteWorkflowResult[dispatchSlotKey_String] retrieves the result \
of a REMOTE catalog-workflow run (enqueued with SourceVaultEnqueueWorkflowRun \
and executed on another PC). The executing PC publishes the external job's \
output.wxf into the shared vault (autotrigger/results/) when it finishes; this \
imports it from any PC. Returns the workflow result (e.g. a View), \
Failure[\"CatalogRunFailed\", ...] when the run failed or the executing PC could \
not submit it (Reason/MachineTag/FinishedAtUTC; a submit failure has Reason \
\"SubmitFailed\" with \"Detail\" and, when given, a Japanese \"Message\"), Missing[\"StillRunning\"|\"ResultSyncing\"|\"NotFinished\"|\
\"NotFound\", slot] otherwise. The requester's notebook receives an evaluatable \
cell with this call automatically when the run completes (see \
SourceVaultAutoTriggerWatchRemoteRun).";

SourceVaultAutoTriggerWatchRemoteRun::usage =
  "SourceVaultAutoTriggerWatchRemoteRun[dispatchSlotKey, meta] registers a watch \
for a remote catalog run on THIS (requesting) machine. The scheduler tick polls \
the merged run logs and, when the executing PC publishes a terminal record, \
writes into the originating notebook (meta \"Notebook\" -> NotebookObject) via \
the NBAccess final-action queue (WriteNotebookCell; single committer, CellPrint \
fallback): on completion an evaluatable SourceVaultRemoteWorkflowResult[slot] \
cell, on failure (including a submit failure on the executing PC, with its \
reason and message) / watch timeout ($iSVATRemoteWatchTTLSeconds, default 7200s) a \
red report cell. meta keys: \"Notebook\", \"Slug\", \"MachineTag\". The \
workflow-list panel registers this automatically on remote \"\:5b9f\:884c\". \
Watches are session-local (an FE restart drops them; the result itself is still \
retrievable via SourceVaultRemoteWorkflowResult).";

SourceVaultAutoTriggerPublishCatalogRuns::usage =
  "SourceVaultAutoTriggerPublishCatalogRuns[opts] is the STATELESS recovery \
publisher for catalog runs submitted on THIS machine: it scans the merged run \
logs for CatalogRunSubmitted slots that have no terminal record and are NOT \
tracked by this kernel's in-memory pending map (i.e. the dispatching kernel \
died / restarted after submitting), inspects each job dir (output.wxf / \
status.json) and publishes the result to the shared vault + appends the \
terminal CatalogRunCompleted/Failed record, exactly like the in-memory \
finalizer. Options: \"MinAgeSeconds\" -> 600 (only orphans older than this; \
keeps it a recovery-only path so the live dispatcher publishes first), \
\"MaxRuns\" -> 8. Safe to call from any kernel on the executing machine.";

SourceVaultAutoTriggerHeadlessDispatchTick::usage =
  "SourceVaultAutoTriggerHeadlessDispatchTick[opts] is the DISPATCH-ONLY tick \
for headless kernels (SourceVault service / wolframscript): it picks up \
CatalogWorkflow jobs enqueued for THIS machine (SourceVaultEnqueueWorkflowRun) \
and delegates execution to SourceVaultRunWorkflowAsync (external process), \
then finalizes/publishes finished runs. It holds NO subkernel pool, evaluates \
NO registered triggers, and registers NO ScheduledTask (the caller paces it). \
Gated by SourceVaultHeadlessDispatchEnabledQ[] (override with \"Force\" -> \
True for tests). The execution stack (workflowregistry + ClaudeOrchestrator \
workflow engine) is lazily loaded ONLY when an eligible job is actually \
pending; background poll-tick registrations made by the executor are \
unregistered again after dispatch (the tick pumps the job poll itself). \
Cross-kernel exclusion vs a concurrently running FE scheduler is provided by \
the per-slot dispatch claim (see SourceVaultAutoTriggerDispatchCatalogRuns). \
Options: \"MaxRuns\" -> 4, \"Force\" -> False. Returns a tick summary.";

SourceVaultHeadlessDispatchEnabledQ::usage =
  "SourceVaultHeadlessDispatchEnabledQ[] returns whether headless dispatch is \
enabled on THIS machine. Precedence: session override $SourceVaultHeadlessDispatch \
(True/False) > per-machine opt-in file autotrigger/headless/<machineTag>.json \
in the shared vault (written by SourceVaultEnableHeadlessDispatch, so a compute \
node can be enabled from any PC) > False.";

SourceVaultEnableHeadlessDispatch::usage =
  "SourceVaultEnableHeadlessDispatch[machineTag] opts the given machine \
(default: this machine) into headless dispatch by writing \
autotrigger/headless/<machineTag>.json to the shared vault. The target \
machine's SourceVault service picks the flag up on its next dispatch tick; \
loading the execution stack at service START is preferred, so restart the \
target's service after first enabling (SourceVaultRestartService) to avoid a \
long in-loop first load. Returns a status Association.";

SourceVaultDisableHeadlessDispatch::usage =
  "SourceVaultDisableHeadlessDispatch[machineTag] disables headless dispatch \
for the given machine (default: this machine) by rewriting the opt-in file \
with Enabled -> False (kept for audit). Takes effect on the next tick.";

$SourceVaultHeadlessDispatch::usage =
  "$SourceVaultHeadlessDispatch is the session-level override for headless \
dispatch: True forces it on, False forces it off, unset defers to the \
per-machine opt-in file (SourceVaultEnableHeadlessDispatch). Deliberately not \
cleared on reload.";

$SourceVaultHeadlessDispatchIntervalSeconds::usage =
  "$SourceVaultHeadlessDispatchIntervalSeconds is the pacing (seconds, default \
60) at which the SourceVault service loop calls \
SourceVaultAutoTriggerHeadlessDispatchTick on an opted-in machine. Read by \
SourceVault_servicemanager.wl; set it in the service PreludeCode to change.";

(* settable hook, deliberately NOT ClearAll'd (idempotent reload keeps it) *)
SourceVaultAutoTriggerPromptLLM::usage =
  "SourceVaultAutoTriggerPromptLLM is a settable hook: a function \
fullPrompt_String -> jsonString used by SourceVaultParseAutoTriggerPrompt when \
the deterministic layer cannot parse the schedule. Default Automatic (no LLM; \
deterministic parsing only). Privacy: prompts may contain private sv:// URIs, \
so route this to a LOCAL model unless the prompt is known cloud-safe (spec \
10.2).";

(* pluggable resolver: slug (String) -> a workflow net wid (String) or a
   ClaudeCreateWorkflowNet spec (Association), or $Failed/Missing when the
   template cannot be resolved without the FE. Default: try the SourceVault
   workflow catalog for an inline executable spec; otherwise unresolved. *)
SourceVaultAutoTriggerWorkflowResolver::usage =
  "SourceVaultAutoTriggerWorkflowResolver is a settable hook: a function slug -> \
(wid_String | spec_Association | $Failed) used to resolve a WorkflowTemplate \
TargetId to something ClaudeRunWorkflow can run. Defaults to a catalog lookup.";

(* === AT-1: one-shot permit + ExpiresAt enforcement + EnabledAudit
   (routine spec v0.4 8.3 / P0-6). ADDITIVE: default OFF so existing behaviour is
   unchanged; the routine automation layer (R8) mints an owner-signed permit that the
   Register/Enable mutation boundary verifies and consumes exactly once. === *)

$SourceVaultAutoTriggerEnforcePermit::usage =
  "$SourceVaultAutoTriggerEnforcePermit (default False) turns on the AT-1 permit gate: \
when True, SourceVaultRegisterAutoTrigger with \"DryRun\"->False requires a valid, \
unexpired, matching, not-yet-consumed one-shot permit (option \"Permit\"), and \
enabling a trigger (Enabled->True) additionally requires a non-empty EnabledAudit. \
Leaving it False preserves the pre-AT-1 behaviour.";

$SourceVaultAutoTriggerPermitKeyRef::usage =
  "$SourceVaultAutoTriggerPermitKeyRef is the SystemCredential key holding the HMAC key \
that signs AT-1 permits (kept separate from other keys). Default Missing[\"None\"]: \
unset -> an \"unkeyed\" deterministic signature (dev/test only; production MUST set a \
real key so permits cannot be forged).";

$SourceVaultAutoTriggerPermitStore::usage =
  "$SourceVaultAutoTriggerPermitStore is the path to the consumed-nonce store that \
makes permits one-shot. Default Automatic -> <registry>/permits/consumed.jsonl. Tests \
point it at a temp file.";

SourceVaultAutoTriggerSpecHash::usage =
  "SourceVaultAutoTriggerSpecHash[spec] returns a stable hash of the meaningful parts \
of a TriggerSpec (excluding volatile fields UpdatedAt/CreatedAt/LastSeen/LastError/\
LastDoctor/Validation/EnabledAudit), so a permit can bind to exactly this spec (AC-027 \
SpecHash mismatch is rejected).";

SourceVaultAutoTriggerMintPermit::usage =
  "SourceVaultAutoTriggerMintPermit[<|\"SpecHash\",\"ProposalId\",\"Action\"->\
\"Register\"|\"Enable\",\"ExpiresInSeconds\"(300)|>, \"OwnerAuthorization\"->True] mints \
and signs a one-shot permit (owner only; LLM/external content cannot reach it). Adds a \
Nonce (ULID) and ExpiresAtAbs and an HMAC Sig. Returns the permit Association to hand \
to SourceVaultRegisterAutoTrigger.";

SourceVaultAutoTriggerVerifyPermit::usage =
  "SourceVaultAutoTriggerVerifyPermit[permit, action, specHash] returns <|\"Valid\"-> \
Bool, \"Reason\"|> after checking: HMAC signature, ExpiresAtAbs>now, Action===action, \
SpecHash===specHash, and Nonce not already consumed. Does NOT consume (see \
ConsumePermit). Rejects a forged/expired/replayed/mismatched permit (AC-027).";

SourceVaultAutoTriggerConsumePermit::usage =
  "SourceVaultAutoTriggerConsumePermit[permit] records the permit's Nonce as consumed \
(append-only) so it can never be reused (one-shot). Returns True on first consume, \
False if already consumed or signature-invalid.";

SourceVaultAutoTriggerExpiredQ::usage =
  "SourceVaultAutoTriggerExpiredQ[spec, now] is True when the spec's ExpiresAt is a \
timestamp in the past (Missing/None = never expires). iSVATLoadEnabledSpecs excludes \
expired specs so an expired trigger is not dispatched even with Enabled->True \
(AC-031); the pre-AT-1 default (no ExpiresAt) is unaffected.";

(* === Owner ticket (所有者 ticket): AT-1 permit の一般化 (03 v0.4 §5.4 / §11.5、04 v0.4 §12.5、
   レビュー 07 I-02 / I-08、2026-11-09 に所有者が「AutoTrigger permit を基にする」と確定)。
   HMAC・nonce の消費記録・KeyRef・偽造 / 期限切れ / 再利用 / 不一致の拒否は permit と共有し、
   SpecHash の束縛を Bind (digest の Association) に広げた。AutoTrigger の permit はこの核の
   1 用途 (Action = "Trigger"、KeyId = "autotrigger-permit") で、公開 API と戻り値の形は変えていない。 === *)

$SourceVaultOwnerTicketKeyRef::usage =
  "$SourceVaultOwnerTicketKeyRef is the NBAccess credential name (NBGetCredential / SystemCredential) of the \
HMAC key that signs owner tickets (KeyId \"owner\"). Default Missing[\"None\"]. Unlike the AT-1 permit there is \
NO unkeyed fallback: without the key, minting and verifying owner tickets fail closed (OwnerTicketKeyUnavailable). \
Assignment is approval-gated by NBAccess ($NBApprovalSetSymbols).";

$SourceVaultOwnerTicketDevelopmentKeyRef::usage =
  "$SourceVaultOwnerTicketDevelopmentKeyRef is the test-only issuer key (KeyId \"development\"), honoured ONLY \
while $SourceVaultSecurityProfile === \"development\" (SourceVault_core.wl). Resolution: NBAccess`NBGetCredential[ref] \
when it yields a string, else a ref of the form \"literal:<key>\" uses <key> as the key material (tests). \
Default Missing[\"None\"]. SourceVaultSecurityProfileCheck[] reports its presence in production as a Violation \
(review 07 I-08). Assignment is approval-gated by NBAccess.";

$SourceVaultOwnerTicketStore::usage =
  "$SourceVaultOwnerTicketStore is the consumed-nonce store (append-only text file, one Nonce per line) that makes \
owner tickets one-shot. Default Automatic -> <LocalState>/owner-tickets/consumed.jsonl (per machine, 2026-11-11; \
the earlier shared <registry>/tickets/consumed.jsonl is still read so that a ticket consumed there stays consumed, \
and is used only when LocalState is not resolved). Tests point it at a temp file. \
Verification and consumption run inside one lock (<store>.lock, atomic directory creation).";

$SourceVaultOwnerTicketDefaultTTLSeconds::usage =
  "$SourceVaultOwnerTicketDefaultTTLSeconds (default 1800 = 30 minutes) is the ticket lifetime used when the mint spec \
has no ExpiresInSeconds.";

SourceVaultOwnerTicketDigest::usage =
  "SourceVaultOwnerTicketDigest[expr] returns \"sha256:<hex>\" of expr (a String is hashed as is, anything else as \
ToString[expr, InputForm]). Use it to build Bind entries and to recompute them before Verify / Consume.";

SourceVaultOwnerTicketMint::usage =
  "SourceVaultOwnerTicketMint[<|\"Action\" -> \"ResolveFinding\" | ..., \"Subject\" -> <|...|>, \
\"Bind\" -> <|\"Display\" -> digest, name -> digest, ...|>, \"ExpiresInSeconds\" -> 1800|>] mints a signed one-shot \
owner ticket <|\"Type\" -> \"SourceVaultOwnerTicket\", \"Version\", \"Action\", \"Principal\", \"Subject\", \"Bind\", \
\"Nonce\", \"KeyId\", \"IssuedAtUTC\", \"ExpiresAtUTC\", \"Signature\"|>. Bind must be a non-empty Association of \
digests (SourceVaultOwnerTicketDigest) and must contain \"Display\" (the digest of what the owner saw). Issuers: \
SourceVaultOwnerTicketDialog (front end; KeyId owner, Principal OwnerFE) or, only in the development security profile, \
the development key (KeyId development, Principal Development). Any other caller gets \
Failure[\"OwnerTicketIssuerUnavailable\"]. Minting is also an NBAccess approval head.";

SourceVaultOwnerTicketVerify::usage =
  "SourceVaultOwnerTicketVerify[ticket, bind, opts] returns <|\"Valid\" -> True | False, \"Reason\" -> \"OK\" | \
\"BadTicket\" | \"KeyUnavailable\" | \"BadSignature\" | \"Expired\" | \"ActionMismatch\" | \"SubjectMismatch\" | \
\"BindMismatch\" | \"AlreadyConsumed\"|>. bind is the Association of digests recomputed by the caller from the current \
state; it must equal the ticket's Bind exactly (one differing, missing or extra entry rejects). Options: \"Action\" -> \
Automatic | String (must match), \"Subject\" -> Automatic | Association (every given entry must match). Only Type \
SourceVaultOwnerTicket with KeyId owner | development | owner-hw | root-hw is accepted: an AutoTrigger permit, an MCP \
AccessGrant, an Issue approval signature or any other token is BadTicket. Does NOT consume. Since 2026-11-27 a valid \
result also has \"Assurance\"; a hardware ticket (owner-hw | root-hw) is verified with the public key of the owner key \
registry and can also fail with UnknownSigner | SignerRevoked | SignerRetired | PresenceMissing | VerificationMissing | \
WrongMachine; any owner ticket below $SourceVaultOwnerTicketMinAssurance for its Action fails with AssuranceTooLow.";

SourceVaultOwnerTicketConsume::usage =
  "SourceVaultOwnerTicketConsume[ticket, bind, opts] re-verifies the ticket (same checks and options as \
SourceVaultOwnerTicketVerify) and records its Nonce as consumed, both inside ONE exclusive section (the store lock), \
so a ticket can be redeemed at most once even by concurrent callers. Returns <|\"Consumed\" -> True | False, \
\"Reason\"|> (\"LockUnavailable\" / \"StoreUnavailable\" are fail-closed). SourceVaultOwnerTicketConsume[ticket] \
checks signature, expiry and replay only (no Bind / Action / Subject comparison).";

SourceVaultOwnerTicketDialog::usage =
  "SourceVaultOwnerTicketDialog[<|\"Action\", \"Subject\", \"Display\" -> text | {text..}, \"Bind\" -> <|...|> \
(optional, extra digests), \"ExpiresInSeconds\"|>] is the ONLY production issuer of owner tickets: it shows the owner a \
ChoiceDialog with the Action, the Subject and the Display text, and on confirmation mints the ticket with \
Bind[\"Display\"] = SourceVaultOwnerTicketDigest[displayed text] while $SourceVaultPrincipal is Block-bound to OwnerFE \
(the first of the five binding points, 03 v0.4 6.1). Without a front end ($Notebooks False, -script, service kernel) it \
returns Failure[\"NoFrontEnd\"]; a cancelled dialog returns Failure[\"OwnerCancelled\"]. NBAccess approval head. \
Since 2026-11-27: when the owner's security key is enrolled and usable on this machine (SourceVaultOwnerKeyStatus[]), \
the first choice signs the ticket with the key (KeyId owner-hw: touch; with \"Level\" -> \"H2\" or an Action whose floor is \
HardwareVerified, KeyId root-hw: touch + PIN). Where the Action's floor allows it, a second choice issues the earlier \
HMAC ticket as a provisional approval, listed by SourceVaultOwnerTicketProvisional[] until SourceVaultOwnerTicketRatify[]. \
If the floor needs the key and the key is not usable, it returns Failure[\"OwnerTicketHardwareRequired\"].";

SourceVaultOwnerTicketCheckRecord::usage =
  "SourceVaultOwnerTicketCheckRecord[ticket, action, bind] re-checks, after the fact and read-only, an owner ticket \
that a ledger record carries (03 v0.4 7.1 Registry, Inc3 2026-11-10). Returns <|\"Type\" -> True | False, \
\"Action\" -> True | False, \"Bind\" -> True | False (every key of bind equals the ticket's Bind entry; Display is not \
recomputed), \"Consumed\" -> True | False | Missing[\"StoreUnavailable\"], \"Signature\" -> \"OK\" | \"Bad\" | \
\"KeyUnavailable\", \"Issuer\" -> the ticket Principal (OwnerFE | Development), \"Nonce\"|>. Expiry is not checked \
(consumption proves the ticket was valid when it was redeemed). Never consumes. Hardware-signed tickets (KeyId owner-hw | \
root-hw) are checked with the public key of the owner key registry (SourceVault_ownerkey.wl); a retired signer is still OK, \
a revoked signer is OK only for tickets issued before the revocation. The result also has \"Assurance\".";

(* ---- 2026-11-27 (文書 13 の Y1): セキュリティキーで署名する所有者 ticket ----
   KeyId owner-hw (H1: キーに触れる) / root-hw (H2: 触れる + PIN)。署名は WebAuthn の ES256 (Scheme "webauthn-es256")、
   検証は SourceVault_ownerkey.wl の登録簿の公開鍵で行い、このカーネルにも service にも秘密は無い。
   今までの HMAC の ticket (KeyId owner) は、確かさ SoftwareDialog の「仮」として残す (6.1 節の決定 3)。 *)
$SourceVaultOwnerTicketMinAssurance::usage =
  "$SourceVaultOwnerTicketMinAssurance は、所有者 ticket の Action ごとに要る確かさの下限の表。既定は所有者の決定 (2026-11-27、方針の緩和系だけ必須): \
AcceptBaseline・AuthorizeInstruction・Release・ResolveFinding・RegisterVerifier・RecordOwnerReview・ProvChainRestart は \"HardwarePresence\"、\
ほかは \"Default\" -> \"SoftwareDialog\"。\
値は \"SoftwareDialog\" (承認の窓 + HMAC) < \"PlatformPresence\" < \"HardwarePresence\" (セキュリティキーに触れた) < \
\"HardwareVerified\" (触れて PIN も入れた)。下限に届かない ticket は Verify / Consume が AssuranceTooLow で断る。\
知らない値は HardwareVerified として扱う。代入は NBAccess の承認対象。";

SourceVaultOwnerTicketAssurance::usage =
  "SourceVaultOwnerTicketAssurance[ticket] は ticket の確かさ (\"HardwareVerified\" | \"HardwarePresence\" | \"SoftwareDialog\" | \
\"Development\") を、KeyId と署名の印から返す。署名は確かめない (確かめるのは SourceVaultOwnerTicketVerify)。";

SourceVaultOwnerTicketProvisional::usage =
  "SourceVaultOwnerTicketProvisional[] は、セキュリティキーを登録した後に「仮の承認」(確かさ SoftwareDialog) で使われ、\
まだ追認していない判断の一覧を返す (Nonce・Action・ConsumedAtUTC・RatifyByUTC・Overdue)。この機の分だけ。\
まだファイルに書けていない項目には \"Unsaved\" -> True が付く。記録のファイルを読めないとき・置き場が決まらないときは、{} でなく Failure を返す。";

SourceVaultOwnerTicketRatify::usage =
  "SourceVaultOwnerTicketRatify[] は、仮の承認の一覧を窓に出し、セキュリティキーの署名 1 回でまとめて追認する。\
FE 専用。追認するものが無ければ何もしない。NBAccess の承認対象。\
追認の記録をファイルに書けなかったときは \"Status\" -> \"RatifiedNotSaved\" を返す (同じカーネルでもう一度評価すると、署名を求めずに書き直す)。一覧を読めないときは Failure を返す。";

Begin["`Private`"];

(* ---- local helpers ---- *)

(* package directory captured at load (this file lives at package root);
   used by the headless exec-stack loader to Get sibling packages. Keep the
   previous value on reload paths where $InputFileName is unavailable. *)
If[StringQ[$InputFileName] && $InputFileName =!= "",
  $iSVATPackageDir = DirectoryName[$InputFileName]];
If[!StringQ[$iSVATPackageDir], $iSVATPackageDir = ""];

iSVATUTCNow[] :=
  Quiet @ Check[
    DateString[{"Year", "-", "Month", "-", "Day", "T", "Hour", ":", "Minute",
       ":", "Second", "Z"}, TimeZone -> 0],
    "unknown"];

iSVATMachineTag[] :=
  StringReplace[ToString[$MachineName],
    Except[LetterCharacter | DigitCharacter | "-" | "_"] .. -> "-"];

(* known machine tags = self + the AUTHORITATIVE runtime machine list
   (SourceVaultListRuntimeMachines, derived from the on-disk runtime/ tree =
   the PCs actually sharing this vault) + the diagnostics machine registry
   (weak / optional; may lag or carry stale test entries, so it is unioned in
   but NOT the source of truth). All refs are weak so autotrigger still loads
   standalone. Comparisons elsewhere are case-insensitive: $MachineName is
   lowercase on Windows while specs / prompts carry display casing. *)
iSVATKnownMachineTags[] :=
  Module[{runtime = {}, reg = {}, regTags},
    If[Length[Names["SourceVault`SourceVaultListRuntimeMachines"]] > 0,
      runtime = Quiet @ Check[
        ToExpression["SourceVault`SourceVaultListRuntimeMachines"][], {}]];
    If[!ListQ[runtime], runtime = {}];
    If[Length[Names["SourceVault`SourceVaultDiagnosticsMachineRegistry"]] > 0,
      reg = Quiet @ Check[
        ToExpression["SourceVault`SourceVaultDiagnosticsMachineRegistry"][], {}]];
    If[!ListQ[reg], reg = {}];
    regTags = Select[
      (Lookup[#, "MachineTag", Missing[]] &) /@ Select[reg, AssociationQ],
      StringQ];
    DeleteDuplicates @ Join[{iSVATMachineTag[]},
      Select[runtime, StringQ], regTags]];

SourceVaultAutoTriggerKnownMachineTags[] := iSVATKnownMachineTags[];

iSVATRoot[] :=
  Module[{r = Quiet @ Check[SourceVault`SourceVaultCoreRoot[], $Failed]},
    If[StringQ[r] && r =!= "", r, $Failed]];

iSVATRegistryDir[] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "compiled", "auto-triggers"}]]];

iSVATEnsureDir[dir_String] :=
  Quiet @ Check[
    If[!DirectoryQ[dir], CreateDirectory[dir, CreateIntermediateDirectories -> True]];
    dir, $Failed];

iSVATTriggerPath[id_String] :=
  Module[{dir = iSVATRegistryDir[]},
    If[dir === $Failed, $Failed, FileNameJoin[{dir, id <> ".wxf"}]]];

iSVATAtomicExportWXF[path_String, expr_] :=
  Module[{tmp = path <> ".tmp"},
    If[iSVATEnsureDir[DirectoryName[path]] === $Failed, Return[$Failed]];
    Quiet @ Check[
      Export[tmp, expr, "WXF"];
      (* 2026-12-29: 既存のファイルを先に消さず、上書きの改名 1 回で置き換える。改名が失敗しても元の内容が残る *)
      If[StringQ[Quiet @ RenameFile[tmp, path, OverwriteTarget -> True]],
        path,
        Quiet @ DeleteFile[tmp]; $Failed], $Failed]];

(* ---- enums ---- *)

$iSVATTargetTypes = {"PromptRoute", "WorkflowRoute", "WorkflowTemplate",
   "PureComputation", "CatalogWorkflow"};
$iSVATOwnerModes = {"OwnerMachine", "Lease"};
$iSVATScheduleKinds = {"Alarm", "Timer", "CalendarPattern", "Cron"};
$iSVATPlacementModes = {"EnvironmentIndependent", "WorkerPool", "SpecificMachine"};
$iSVATRequiredTopKeys = {"Type", "SchemaVersion", "TriggerId", "Target",
   "Enabled", "Schedule"};

(* ---- id ---- *)

SourceVaultNewAutoTriggerId[] :=
  "autotrg-" <> StringTake[StringReplace[CreateUUID[], "-" -> ""], 12];

(* ---- validation ---- *)

SourceVaultValidateAutoTrigger[spec_Association] :=
  Module[{issues = {}, warns = {}, target, owner, sched, place, tid, en},
    Scan[
      Function[k,
        If[!KeyExistsQ[spec, k], AppendTo[issues, "MissingKey:" <> k]]],
      $iSVATRequiredTopKeys];
    If[Lookup[spec, "Type", Null] =!= "AutoTrigger",
      AppendTo[issues, "TypeMustBeAutoTrigger"]];
    tid = Lookup[spec, "TriggerId", Null];
    If[!StringQ[tid], AppendTo[issues, "TriggerIdNotString"],
      If[!StringStartsQ[tid, "autotrg-"],
        AppendTo[warns, "TriggerIdPrefixNotAutotrg"]]];
    en = Lookup[spec, "Enabled", Null];
    If[!BooleanQ[en], AppendTo[issues, "EnabledNotBoolean"]];
    (* Target *)
    target = Lookup[spec, "Target", Null];
    If[!AssociationQ[target], AppendTo[issues, "TargetNotAssociation"],
      If[!MemberQ[$iSVATTargetTypes, Lookup[target, "TargetType", Null]],
        AppendTo[issues, "TargetTypeInvalid"]];
      If[!StringQ[Lookup[target, "TargetId", Null]],
        AppendTo[issues, "TargetIdNotString"]]];
    (* Owner (optional) *)
    owner = Lookup[spec, "Owner", Missing[]];
    If[AssociationQ[owner],
      If[!MemberQ[$iSVATOwnerModes, Lookup[owner, "Mode", Null]],
        AppendTo[issues, "OwnerModeInvalid"]];
      If[Lookup[owner, "Mode", Null] === "Lease" &&
         !IntegerQ[Lookup[owner, "LeaseTTLSeconds", Null]],
        AppendTo[warns, "LeaseTTLSecondsMissing"]]];
    (* Schedule *)
    sched = Lookup[spec, "Schedule", Null];
    If[!AssociationQ[sched], AppendTo[issues, "ScheduleNotAssociation"],
      If[!MemberQ[$iSVATScheduleKinds, Lookup[sched, "Kind", Null]],
        AppendTo[issues, "ScheduleKindInvalid"]]];
    (* ExecutionPlacement (optional). "SpecificMachine" REQUIRES a non-empty
       RequiredMachineTags list (spec 3.1). Tags not among the known machines
       are a warning only: the machine registry is optional and the target PC
       may register later. *)
    place = Lookup[spec, "ExecutionPlacement", Missing[]];
    If[AssociationQ[place],
      Module[{pm = Lookup[place, "Mode", Null], rt, known},
        If[!MemberQ[$iSVATPlacementModes, pm],
          AppendTo[issues, "ExecutionPlacementModeInvalid"]];
        If[pm === "SpecificMachine",
          rt = Lookup[place, "RequiredMachineTags", {}];
          If[!ListQ[rt], rt = {}];
          rt = Select[rt, StringQ];
          If[rt === {},
            AppendTo[issues, "SpecificMachineRequiresMachineTags"],
            known = ToLowerCase /@ iSVATKnownMachineTags[];
            Scan[
              If[!MemberQ[known, ToLowerCase[#]],
                AppendTo[warns, "RequiredMachineTagUnknown:" <> #]] &,
              rt]]]]];
    (* enabling guidance *)
    If[TrueQ[en],
      AppendTo[warns,
        "EnabledTrue:AutoRunCapability+diagnostics gate are enforced at later layers"]];
    <|"Valid" -> (issues === {}),
      "Issues" -> issues,
      "Warnings" -> warns,
      "TriggerId" -> tid|>];

SourceVaultValidateAutoTrigger[_] :=
  <|"Valid" -> False, "Issues" -> {"SpecNotAssociation"}, "Warnings" -> {},
    "TriggerId" -> Missing["NotProvided"]|>;

(* ---- AT-1: one-shot permit + ExpiresAt + EnabledAudit (spec 8.3 / P0-6) ---- *)

If[!MatchQ[$SourceVaultAutoTriggerEnforcePermit, True | False],
  $SourceVaultAutoTriggerEnforcePermit = False];
If[!MatchQ[$SourceVaultAutoTriggerPermitKeyRef, _String],
  $SourceVaultAutoTriggerPermitKeyRef = Missing["None"]];
If[!MatchQ[$SourceVaultAutoTriggerPermitStore, _String],
  $SourceVaultAutoTriggerPermitStore = Automatic];

(* HMAC-SHA256 (RFC 2104), hex *)
iSVATHMAC[key_String, msg_String] := Module[{b = 64, kb, k0, ipad, opad, inner},
  kb = Normal[StringToByteArray[key, "UTF-8"]];
  If[Length[kb] > b, kb = Normal[Hash[StringToByteArray[key, "UTF-8"], "SHA256", "ByteArray"]]];
  k0 = PadRight[kb, b, 0];
  ipad = BitXor[k0, ConstantArray[16^^36, b]];
  opad = BitXor[k0, ConstantArray[16^^5C, b]];
  inner = Normal[Hash[ByteArray[Join[ipad, Normal[StringToByteArray[msg, "UTF-8"]]]],
    "SHA256", "ByteArray"]];
  IntegerString[Hash[ByteArray[Join[opad, inner]], "SHA256"], 16, 64]];

iSVATPermitKey[] := Module[
  {ref = $SourceVaultAutoTriggerPermitKeyRef, cred},
  If[!StringQ[ref] || ref === "", Return["unkeyed-at-permit-key"]];
  (* 2026-08-06: SystemCredential \:76f4\:63a5\:547c\:3073\:51fa\:3057\:3092\:3084\:3081 NBAccess \:306e\:6b63\:898f\:53e3\:3092\:901a\:3059\:3002
     "Secret" \:30ad\:30fc\:5f62\:5f0f\:306e\:5c55\:958b\:306f NBGetCredential \:5074\:304c\:62c5\:3046\:3002 *)
  cred = Quiet @ Check[NBAccess`NBGetCredential[ref], $Failed];
  If[StringQ[cred] && cred =!= "", cred, "unkeyed-at-permit-key"]];

iSVATPermitStoreFile[] := Module[{s = $SourceVaultAutoTriggerPermitStore, dir},
  If[StringQ[s] && s =!= "", Return[s]];
  dir = iSVATRegistryDir[];
  If[dir === $Failed, $Failed, FileNameJoin[{dir, "permits", "consumed.jsonl"}]]];

(* ---- shared one-shot token core (owner ticket + AT-1 permit), 2026-11-09 ----
   A token is an Association with Type, Action, Principal, Subject, Bind, Nonce, KeyId, IssuedAtUTC,
   ExpiresAtUTC and Signature = HMAC-SHA256(key(KeyId), canonical payload). Keys are resolved by KeyId
   (owner / development / autotrigger-permit) and never leave this module. The consumed-nonce store
   is a per-kind append-only text file guarded by an atomic-directory lock. *)

iSVOTCanon[x_] := ToString[x, InputForm];
iSVOTCanonAssoc[a_Association] :=
  StringRiffle[KeyValueMap[iSVOTCanon[#1] <> "=" <> iSVOTCanon[#2] &, KeySort[a]], ";"];
iSVOTCanonAssoc[_] := "";
iSVOTPayload[t_Association] := StringRiffle[{
  "SourceVaultOwnerTicket/1",
  ToString[Lookup[t, "Type", ""]], ToString[Lookup[t, "Action", ""]], ToString[Lookup[t, "Principal", ""]],
  iSVOTCanonAssoc[Lookup[t, "Subject", <||>]], iSVOTCanonAssoc[Lookup[t, "Bind", <||>]],
  ToString[Lookup[t, "Nonce", ""]], ToString[Lookup[t, "KeyId", ""]],
  ToString[Lookup[t, "IssuedAtUTC", ""]], ToString[Lookup[t, "ExpiresAtUTC", ""]]}, "\n"];

(* "yyyy-mm-ddThh:mm:ssZ" -> AbsoluteTime (UTC). Parsed by hand: AbsoluteTime[{str, fmt}, TimeZone -> 0]
   applies the kernel time zone a second time (observed +18 h on a UTC+9 machine). *)
iSVOTIsoToAbs[iso_String] := Module[{m},
  m = StringCases[iso, RegularExpression["^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})Z$"] :>
    (FromDigits /@ {"$1", "$2", "$3", "$4", "$5", "$6"})];
  If[m === {}, $Failed, Quiet @ Check[AbsoluteTime[DateObject[First[m], TimeZone -> 0]], $Failed]]];
iSVOTIsoToAbs[_] := $Failed;
iSVOTAbsToIso[abs_?NumericQ] := DateString[abs, {"Year", "-", "Month", "-", "Day", "T", "Hour", ":", "Minute",
  ":", "Second", "Z"}, TimeZone -> 0];

iSVOTConstEq[a_String, b_String] := StringLength[a] === StringLength[b] &&
  (BitOr @@ MapThread[BitXor, {ToCharacterCode[a], ToCharacterCode[b]}]) === 0;
iSVOTConstEq[___] := False;

iSVOTProfile[] := With[{p = SourceVault`$SourceVaultSecurityProfile},
  If[MemberQ[{"production", "development"}, p], p, "production"]];

iSVOTCredential[ref_String] :=
  If[Length[DownValues[NBAccess`NBGetCredential]] > 0,
    Quiet @ Check[NBAccess`NBGetCredential[ref], $Failed], $Failed];

(* key material by KeyId; $Failed when unavailable (fail-closed for owner tickets) *)
iSVOTKeyMaterial["autotrigger-permit"] := iSVATPermitKey[];
iSVOTKeyMaterial["owner"] := Module[{ref = $SourceVaultOwnerTicketKeyRef, cred},
  If[! StringQ[ref] || ref === "", Return[$Failed]];
  cred = iSVOTCredential[ref];
  If[StringQ[cred] && cred =!= "", cred, $Failed]];
iSVOTKeyMaterial["development"] := Module[{ref = $SourceVaultOwnerTicketDevelopmentKeyRef, cred},
  If[iSVOTProfile[] =!= "development", Return[$Failed]];
  If[! StringQ[ref] || ref === "", Return[$Failed]];
  cred = iSVOTCredential[ref];
  Which[
    StringQ[cred] && cred =!= "", cred,
    StringStartsQ[ref, "literal:"] && StringLength[ref] > 8, StringDrop[ref, 8],
    True, $Failed]];
iSVOTKeyMaterial[_] := $Failed;

iSVOTSign[t_Association] := Module[{key = iSVOTKeyMaterial[ToString[Lookup[t, "KeyId", ""]]]},
  If[key === $Failed, $Failed, iSVATHMAC[key, iSVOTPayload[t]]]];

(* ---- hardware-signed owner tickets (2026-11-27, design doc 13 step Y1) ----
   KeyId owner-hw (touch) / root-hw (touch + PIN). Version 2, Scheme "webauthn-es256". The signed text is iSVOTPayload2
   (the v1 fields plus Scheme and Machine); its SHA-256 is the WebAuthn challenge. Signature is an Association of Base64
   strings (AuthData, ClientDataJSON, Sig, CredentialId). Signing and verification live in SourceVault_ownerkey.wl
   (weakly coupled): without that module such a ticket is KeyUnavailable, never accepted. *)
$iSVOTHardwareKeyIds = {"owner-hw", "root-hw"};
$iSVOTAssuranceRank = <|"SoftwareDialog" -> 1, "PlatformPresence" -> 2, "HardwarePresence" -> 3, "HardwareVerified" -> 4|>;
(* actions that never accept a software ticket, whatever the owner's table says.
   ChangeCellPrivacy (2026-12-13, doc 16 end of 11.40): SourceVault_nbenc.wl changes the PL of an encrypted cell. Raising it needs a
   touch (this floor: the dialog offers no provisional approval); lowering it asks "Level" -> "H2" (touch + PIN) and nbenc checks HardwareVerified. *)
$iSVOTBuiltinMinAssurance = <|"RatifyProvisional" -> "HardwarePresence", "ChangeCellPrivacy" -> "HardwarePresence"|>;
$iSVOTRatifyWithinSeconds = 7*86400;
iSVOTHardwareQ[t_] := AssociationQ[t] && MemberQ[$iSVOTHardwareKeyIds, Lookup[t, "KeyId", ""]];
iSVOTMachine[] := ToLowerCase @ If[Length[DownValues[SourceVault`SourceVaultMachineTag]] > 0,
  SourceVault`SourceVaultMachineTag[], ToString[$MachineName]];
iSVOTPayload2[t_Association] := StringRiffle[{
  "SourceVaultOwnerTicket/2",
  ToString[Lookup[t, "Type", ""]], ToString[Lookup[t, "Action", ""]], ToString[Lookup[t, "Principal", ""]],
  iSVOTCanonAssoc[Lookup[t, "Subject", <||>]], iSVOTCanonAssoc[Lookup[t, "Bind", <||>]],
  ToString[Lookup[t, "Nonce", ""]], ToString[Lookup[t, "KeyId", ""]],
  ToString[Lookup[t, "IssuedAtUTC", ""]], ToString[Lookup[t, "ExpiresAtUTC", ""]],
  ToString[Lookup[t, "Scheme", ""]], ToString[Lookup[t, "Machine", ""]]}, "\n"];
iSVOTOwnerKeyQ[] := Length[DownValues[SourceVault`SourceVaultOwnerKeyVerifyAssertion]] > 0;

(* <|"Reason" -> "OK", "UV", "Counter", "Fingerprint", "KeyName", "State"|> or <|"Reason" -> why|>.
   states: signer states accepted (Verify / Consume: Active only). checkMachine: the ticket must have been issued on this machine. *)
iSVOTHardwareCheck[ticket_Association, states_List, checkMachine_] := Module[
  {sig = Lookup[ticket, "Signature", Missing[]], keyId = Lookup[ticket, "KeyId", ""], v},
  If[Lookup[ticket, "Scheme", ""] =!= "webauthn-es256" || ! AssociationQ[sig] || ! StringQ[Lookup[ticket, "Machine", Missing[]]],
    Return[<|"Reason" -> "BadTicket"|>]];
  If[! iSVOTOwnerKeyQ[], Return[<|"Reason" -> "KeyUnavailable"|>]];
  v = Quiet @ Check[SourceVault`SourceVaultOwnerKeyVerifyAssertion[iSVOTPayload2[ticket], sig,
    "RequireUV" -> (keyId === "root-hw"), "AllowStates" -> states], $Failed];
  If[! AssociationQ[v], Return[<|"Reason" -> "KeyUnavailable"|>]];
  If[! TrueQ[v["Valid"]],
    Return[<|"Reason" -> Replace[ToString @ Lookup[v, "Reason", "BadSignature"], {"RegistryUntrusted" -> "KeyUnavailable",
      r : ("UnknownSigner" | "SignerRevoked" | "SignerRetired" | "PresenceMissing" | "VerificationMissing") :> r, _ -> "BadSignature"}]|>]];
  (* the readable copies in the ticket must agree with what the key signed *)
  If[Lookup[ticket, "AuthFlags", None] =!= v["Flags"] || Lookup[ticket, "Counter", None] =!= v["Counter"] ||
      Lookup[ticket, "SignerFingerprint", None] =!= v["Fingerprint"], Return[<|"Reason" -> "BadSignature"|>]];
  If[TrueQ[checkMachine] && ticket["Machine"] =!= iSVOTMachine[], Return[<|"Reason" -> "WrongMachine"|>]];
  <|"Reason" -> "OK", "UV" -> v["UV"], "Counter" -> v["Counter"], "Fingerprint" -> v["Fingerprint"], "KeyName" -> v["KeyName"],
    "State" -> Lookup[v, "State", "Active"], "ClosedAtUTC" -> Lookup[v, "ClosedAtUTC", None]|>];
iSVOTHardwareCheck[___] := <|"Reason" -> "BadTicket"|>;

(* assurance of a ticket from its KeyId and signed flags (the signature is checked elsewhere) *)
iSVOTAssuranceOf[t_] := Switch[If[AssociationQ[t], Lookup[t, "KeyId", ""], ""],
  "root-hw", "HardwareVerified",
  "owner-hw", If[IntegerQ[Lookup[t, "AuthFlags", None]] && BitAnd[t["AuthFlags"], 4] > 0, "HardwareVerified", "HardwarePresence"],
  "owner", "SoftwareDialog",
  "development", "Development",
  _, None];
iSVOTRank[a_] := Lookup[$iSVOTAssuranceRank, a, Max[Values[$iSVOTAssuranceRank]]];   (* an unknown value is the strictest *)
iSVOTRequiredAssurance[action_] := Module[{m = $SourceVaultOwnerTicketMinAssurance, a = ToString[action], own, builtin},
  own = If[AssociationQ[m], Lookup[m, a, Lookup[m, "Default", "SoftwareDialog"]], "SoftwareDialog"];
  If[! KeyExistsQ[$iSVOTAssuranceRank, own], own = "HardwareVerified"];
  builtin = Lookup[$iSVOTBuiltinMinAssurance, a, "SoftwareDialog"];
  If[iSVOTRank[builtin] > iSVOTRank[own], builtin, own]];
(* the development issuer exists only in the development security profile (tests) and is not ranked *)
iSVOTAssuranceOKQ[assurance_, action_] := assurance === "Development" ||
  (KeyExistsQ[$iSVOTAssuranceRank, assurance] && iSVOTRank[assurance] >= iSVOTRank[iSVOTRequiredAssurance[action]]);

(* is this machine set up for hardware tickets: <|"Ready" -> True | False, "Reason"|> (never touches the key) *)
iSVOTHardwareReady[] := If[iSVOTOwnerKeyQ[] && Length[DownValues[SourceVault`OwnerKeyPrivate`iSVOKSigningReady]] > 0,
  With[{r = Quiet @ Check[SourceVault`OwnerKeyPrivate`iSVOKSigningReady[], $Failed]},
    If[AssociationQ[r] && KeyExistsQ[r, "Ready"], r, <|"Ready" -> False, "Reason" -> "OwnerKeyModuleError"|>]],
  <|"Ready" -> False, "Reason" -> "OwnerKeyModuleAbsent"|>];
(* has the owner enrolled a key that this machine trusts (decides whether a software ticket is "provisional") *)
iSVOTHardwareEnrolledQ[] := iSVOTOwnerKeyQ[] && Length[DownValues[SourceVault`OwnerKeyPrivate`iSVOKState]] > 0 &&
  TrueQ[Quiet @ Check[With[{st = SourceVault`OwnerKeyPrivate`iSVOKState[]},
    st["Status"] === "Trusted" && AnyTrue[Values[st["Replay"]["Keys"]], #["State"] === "Active" &]], False]];

(* consumed-nonce stores: owner tickets vs AT-1 permits are separate files *)
(* 2026-11-11: the consumed-nonce store of owner tickets is per machine (LocalState). A ticket is signed with the key of the
   machine that issued it, so it never verifies on another machine and the store has no reason to be shared. The earlier
   default under the shared CoreRoot (<registry>/tickets/consumed.jsonl, synced by Dropbox) made the lock directory travel
   between machines (LockUnavailable on the other machine, 2026-11-11), and two machines appending to one file can make
   Dropbox conflict copies. The earlier shared file is still read, never written, so a ticket consumed there stays consumed;
   it is the store only when LocalState is not resolved. *)
iSVOTLegacyStoreFile[] := With[{dir = iSVATRegistryDir[]}, If[dir === $Failed, $Failed, FileNameJoin[{dir, "tickets", "consumed.jsonl"}]]];
iSVOTStoreFile[] := Module[{s = $SourceVaultOwnerTicketStore, ls},
  If[StringQ[s] && s =!= "", Return[s]];
  ls = If[Length[DownValues[SourceVault`SourceVaultRoot]] > 0, Quiet @ Check[SourceVault`SourceVaultRoot["LocalState"], $Failed], $Failed];
  If[StringQ[ls] && ls =!= "", FileNameJoin[{ls, "owner-tickets", "consumed.jsonl"}], iSVOTLegacyStoreFile[]]];
iSVOTReadNonces[file_String] := Module[{txt},
  If[! FileExistsQ[file], Return[{}]];
  txt = Quiet @ Check[ByteArrayToString[ReadByteArray[file], "UTF-8"], ""];
  If[! StringQ[txt], txt = ""];
  Select[StringTrim /@ StringSplit[txt, "\n"], # =!= "" &]];
iSVOTReadNonces[_] := {};
iSVOTConsumedNonces[store_String] := Union[iSVOTReadNonces[store],
  (* the default store also honours the earlier shared file (read only) *)
  If[! (StringQ[$SourceVaultOwnerTicketStore] && $SourceVaultOwnerTicketStore =!= ""),
    With[{l = iSVOTLegacyStoreFile[]}, If[StringQ[l] && l =!= store, iSVOTReadNonces[l], {}]], {}]];
iSVOTConsumedNonces[_] := {};
iSVOTNonceConsumedQ[store_, nonce_] := MemberQ[iSVOTConsumedNonces[store], nonce];
iSVOTRecordConsumed[store_String, nonce_String] := (
  iSVATEnsureDir[DirectoryName[store]];
  Module[{st = OpenAppend[store, BinaryFormat -> True]},
    BinaryWrite[st, StringToByteArray[nonce <> "\n", "UTF-8"]]; Close[st]];
  nonce);
iSVOTRecordConsumed[___] := $Failed;

(* one exclusive section per store: atomic directory creation, 40 x 50 ms wait, stale lock (> 30 s) broken *)
SetAttributes[iSVOTWithLock, HoldRest];
iSVOTWithLock[store_String, body_] := Module[{lock = store <> ".lock", got = False, i = 0, r},
  iSVATEnsureDir[DirectoryName[store]];
  While[! got && i < 40,
    got = Quiet @ Check[CreateDirectory[lock]; True, False];
    If[! got,
      With[{age = Quiet @ Check[AbsoluteTime[] - AbsoluteTime[FileDate[lock, "Modification"]], 0]},
        If[NumericQ[age] && age > 30, Quiet @ DeleteDirectory[lock]]];
      Pause[0.05]; i++]];
  If[! got, Return[$Failed]];
  r = CheckAbort[Quiet @ Check[body, $Failed], $Aborted];
  Quiet @ DeleteDirectory[lock];
  If[r === $Aborted, Abort[]];
  r];
iSVOTWithLock[___] := $Failed;

(* verification core. requireBind = False skips the Bind comparison (Consume[ticket] form). *)
iSVOTVerifyCore[ticket_, bind_, action_, subject_, store_, requireBind_] := Module[
  {nonce, sig, expected, expAbs, tSubject, okSubject, hw, assurance = None},
  If[! AssociationQ[ticket], Return[<|"Valid" -> False, "Reason" -> "BadTicket"|>]];
  nonce = Lookup[ticket, "Nonce", ""]; sig = Lookup[ticket, "Signature", Missing[]];
  If[! StringQ[nonce] || nonce === "" ||
      ! StringQ[Lookup[ticket, "KeyId", Missing[]]] || ! StringQ[Lookup[ticket, "ExpiresAtUTC", Missing[]]],
    Return[<|"Valid" -> False, "Reason" -> "BadTicket"|>]];
  If[iSVOTHardwareQ[ticket],
    (* 2026-11-27: signed by the owner's security key; verified with the public key of the registry *)
    hw = iSVOTHardwareCheck[ticket, {"Active"}, True];
    If[hw["Reason"] =!= "OK", Return[<|"Valid" -> False, "Reason" -> hw["Reason"]|>]],
    If[! StringQ[sig] || sig === "", Return[<|"Valid" -> False, "Reason" -> "BadTicket"|>]];
    expected = iSVOTSign[KeyDrop[ticket, "Signature"]];
    If[expected === $Failed, Return[<|"Valid" -> False, "Reason" -> "KeyUnavailable"|>]];
    If[! iSVOTConstEq[sig, expected], Return[<|"Valid" -> False, "Reason" -> "BadSignature"|>]]];
  expAbs = iSVOTIsoToAbs[ticket["ExpiresAtUTC"]];
  If[! NumericQ[expAbs] || expAbs <= AbsoluteTime[], Return[<|"Valid" -> False, "Reason" -> "Expired"|>]];
  If[action =!= Automatic && ToString[Lookup[ticket, "Action", ""]] =!= ToString[action],
    Return[<|"Valid" -> False, "Reason" -> "ActionMismatch"|>]];
  If[AssociationQ[subject] && subject =!= <||>,
    tSubject = Lookup[ticket, "Subject", <||>];
    okSubject = AssociationQ[tSubject] && AllTrue[Normal[subject],
      KeyExistsQ[tSubject, First[#]] && iSVOTCanon[tSubject[First[#]]] === iSVOTCanon[Last[#]] &];
    If[! okSubject, Return[<|"Valid" -> False, "Reason" -> "SubjectMismatch"|>]]];
  If[TrueQ[requireBind],
    If[! AssociationQ[bind] || ! AssociationQ[Lookup[ticket, "Bind", Missing[]]] ||
        iSVOTCanonAssoc[bind] =!= iSVOTCanonAssoc[ticket["Bind"]],
      Return[<|"Valid" -> False, "Reason" -> "BindMismatch"|>]]];
  (* 2026-11-27: the assurance floor of the action (owner tickets only; the AT-1 permit has no assurance) *)
  If[Lookup[ticket, "Type", ""] === "SourceVaultOwnerTicket",
    assurance = iSVOTAssuranceOf[ticket];
    If[! iSVOTAssuranceOKQ[assurance, Lookup[ticket, "Action", ""]],
      Return[<|"Valid" -> False, "Reason" -> "AssuranceTooLow", "Assurance" -> assurance,
        "Required" -> iSVOTRequiredAssurance[Lookup[ticket, "Action", ""]]|>]]];
  If[iSVOTNonceConsumedQ[store, nonce], Return[<|"Valid" -> False, "Reason" -> "AlreadyConsumed"|>]];
  <|"Valid" -> True, "Reason" -> "OK", "Assurance" -> assurance|>];

iSVOTConsumeCore[ticket_, bind_, action_, subject_, store_, requireBind_] := Module[{r},
  If[! StringQ[store], Return[<|"Consumed" -> False, "Reason" -> "StoreUnavailable"|>]];
  r = iSVOTWithLock[store,
    Module[{v = iSVOTVerifyCore[ticket, bind, action, subject, store, requireBind]},
      If[TrueQ[v["Valid"]],
        If[iSVOTRecordConsumed[store, ticket["Nonce"]] === $Failed,
          <|"Consumed" -> False, "Reason" -> "StoreWriteFailed"|>,
          (* 2026-12-29: 仮の承認の行を書けなかったときだけ "Warning" を足す。消費は済んでいるので Consumed は True のまま *)
          With[{noted = Quiet @ iSVOTAfterConsume[ticket, v["Assurance"], store]},
            Join[<|"Consumed" -> True, "Reason" -> "OK", "Assurance" -> v["Assurance"]|>,
              If[noted === $Failed, <|"Warning" -> "ProvisionalNotSaved"|>, <||>]]]],
        KeyTake[Join[<|"Consumed" -> False|>, v], {"Consumed", "Reason", "Assurance", "Required"}]]]];
  If[AssociationQ[r], r, <|"Consumed" -> False, "Reason" -> "LockUnavailable"|>]];

(* ---- after a ticket was consumed (2026-11-27) ----
   hardware ticket: remember the signature counter of the key (a counter that goes backwards is a sign of a cloned key).
   software ticket while a security key is enrolled: the decision is "provisional" and is listed for later ratification
   (doc 13, 6.1 decision 3). Both files are per machine, next to the consumed-nonce store. Failures here never undo the consume.
   2026-12-29: a provisional approval that could not be written is no longer lost silently: iSVOTAfterConsume returns $Failed (the
   consume result gets "Warning" -> "ProvisionalNotSaved") and the record is kept in $iSVOTUnsaved until it is written. *)
iSVOTAsciiOr[s_] := With[{t = ToString[s]}, If[PrintableASCIIQ[t], t, SourceVaultOwnerTicketDigest[t]]];
iSVOTSideFile[store_String, name_String] := FileNameJoin[{DirectoryName[store], name}];
(* 2026-12-29: 行をファイルに書けたときだけ file を返し、ほかは $Failed (メッセージは出さない: iSVOTWithLock の Check が消費の失敗と取り違える)。
   ほかのプロセスが一時的にファイルを掴んでいることがあるので、0.2 秒おきに tries 回まで試す。 *)
iSVOTAppendJSONLine[file_String, a_Association, tries_Integer : 3] := Module[{ba, line, start, i = 0, done = False},
  ba = Quiet @ Check[ExportByteArray[a, "RawJSON", "Compact" -> True], $Failed];
  If[! ByteArrayQ[ba], Return[$Failed]];
  line = ByteArrayToString[ba, "UTF-8"];
  start = iSVOTFileSize[file];
  While[! done && i < tries,
    If[i > 0,
      Pause[0.2];
      (* 前の回が失敗に見えても行は入っていることがある (閉じるときの失敗など)。2 回足さない *)
      done = IntegerQ[start] && MemberQ[iSVOTFileLines[file, start], line]];
    If[! done, done = iSVOTAppendBytesOnce[file, ba]];
    i++];
  If[done, file, $Failed]];
iSVOTFileSize[file_String] := Which[
  ! FileExistsQ[file], 0,
  FileType[file] =!= File, $Failed,
  True, With[{n = Quiet @ Check[FileByteCount[file], $Failed]}, If[IntegerQ[n], n, $Failed]]];
iSVOTLastByte[file_String, size_Integer] := Module[{st, b},
  st = Quiet @ Check[OpenRead[file, BinaryFormat -> True], $Failed];
  If[Head[st] =!= InputStream, Return[$Failed]];
  b = Quiet @ Check[SetStreamPosition[st, size - 1]; BinaryRead[st], $Failed];
  Quiet @ Close[st]; b];
iSVOTAppendBytesOnce[file_String, ba_ByteArray] := Module[{nl = ByteArray[{10}], before, last, bytes, st, ok},
  If[iSVATEnsureDir[DirectoryName[file]] === $Failed, Return[False]];
  before = iSVOTFileSize[file];
  If[! IntegerQ[before], Return[False]];
  (* 途中で切れた行が残っているときは、先に改行を足す (新しい行まで読めなくなるのを防ぐ) *)
  last = If[before === 0, 10, iSVOTLastByte[file, before]];
  If[! IntegerQ[last], Return[False]];
  bytes = If[last === 10, Join[ba, nl], Join[nl, ba, nl]];
  st = Quiet @ Check[OpenAppend[file, BinaryFormat -> True], $Failed];
  If[Head[st] =!= OutputStream, Return[False]];
  ok = Quiet @ Check[BinaryWrite[st, bytes]; True, False];
  ok = Quiet @ Check[Close[st]; True, False] && ok;
  ok && TrueQ[iSVOTFileSize[file] >= before + Length[bytes]]];

(* 書けなかった記録の控え (2026-12-29)。このカーネルのメモリだけにあり、次に追記するとき・一覧を見るとき・追認するときに書き直す。
   要素は <|"File" -> 書き先, "Record" -> 記録|>。 *)
If[! ListQ[$iSVOTUnsaved], $iSVOTUnsaved = {}];
iSVOTUnsavedRecords[file_String] := #["Record"] & /@ Select[$iSVOTUnsaved, #["File"] === file &];
iSVOTFlushUnsaved[] := Scan[
  Function[u, If[iSVOTWriteUnsaved[u["File"], u["Record"]] =!= $Failed, $iSVOTUnsaved = DeleteCases[$iSVOTUnsaved, u]]],
  $iSVOTUnsaved];
(* 同じ行がもうファイルにあれば書かない。ファイルを読めないときは確かめられないので、控えたままにする *)
iSVOTWriteUnsaved[file_String, a_Association] := Module[{lines = iSVOTFileLines[file], ba},
  If[lines === $Failed, Return[$Failed]];
  ba = Quiet @ Check[ExportByteArray[a, "RawJSON", "Compact" -> True], $Failed];
  If[ByteArrayQ[ba] && MemberQ[lines, ByteArrayToString[ba, "UTF-8"]], file, iSVOTAppendJSONLine[file, a, 1]]];
(* 先に控えてから書く: 書く途中で中断されても記録が残る *)
iSVOTAppendOrKeep[file_String, a_Association] := Module[{r, u = <|"File" -> file, "Record" -> a|>},
  iSVOTFlushUnsaved[];
  AppendTo[$iSVOTUnsaved, u];
  r = iSVOTAppendJSONLine[file, a];
  If[r =!= $Failed, $iSVOTUnsaved = DeleteCases[$iSVOTUnsaved, u]];
  r];
(* 2026-12-23: JSON text whose form is not known in advance.  ImportString[s, "RawJSON"] reads the characters of s as bytes, so it
   returns $Failed for a decoded string (a character above 255, or a lone Latin-1 character); Developer`ReadRawJSONString is the
   reverse and turns a byte string into mojibake without a message.  Decide by the character codes: a string whose characters are
   the bytes of valid UTF-8 is parsed as those bytes, any other string is encoded first.  For a string that ImportString could
   read, the result is the same. *)
iSVOTJSONText[s_String] := Module[{codes = ToCharacterCode[s], mx, b, r = $Failed},
  If[codes === {}, Return[$Failed]];
  mx = Max[codes];
  If[mx <= 255,
    b = ByteArray[codes];
    If[mx <= 127 || TrueQ[Quiet[StringToByteArray[ByteArrayToString[b, "UTF-8"], "UTF-8"] === b]],
      r = Quiet @ Check[ImportByteArray[b, "RawJSON"], $Failed]]];
  If[! AssociationQ[r] && ! ListQ[r],
    r = Quiet @ Check[ImportByteArray[StringToByteArray[s, "UTF-8"], "RawJSON"], $Failed]];
  r];
iSVOTJSONText[_] := $Failed;

(* 空でない行の一覧 (先頭の from バイトを除く)。ファイルが無い・空なら {}、あるのに開けない・読めないなら $Failed (2026-12-29。以前は {} で、0 件と区別できなかった) *)
iSVOTFileLines[file_String, from_Integer : 0] := Module[{b, txt, st},
  If[! FileExistsQ[file], Return[{}]];
  (* a fresh stream each time: ReadByteArray[path] reuses a stream that is still open on the same file *)
  st = Quiet @ Check[OpenRead[file, BinaryFormat -> True], $Failed];
  If[Head[st] =!= InputStream, Return[$Failed]];
  b = Quiet @ Check[ReadByteArray[st], $Failed]; Quiet @ Close[st];
  If[b === EndOfFile || (ByteArrayQ[b] && Length[b] <= from), Return[{}]];
  If[! ByteArrayQ[b], Return[$Failed]];
  txt = Quiet @ ByteArrayToString[If[from > 0, Drop[b, from], b], "UTF-8"];
  If[! StringQ[txt], Return[$Failed]];
  Select[StringSplit[txt, "\n"], StringTrim[#] =!= "" &]];
iSVOTReadJSONLines[file_String] := With[{lines = iSVOTFileLines[file]},
  If[lines === $Failed, $Failed, Select[iSVOTJSONText /@ lines, AssociationQ]]];
(* 仮の承認の行を書けなかったときだけ $Failed を返す *)
iSVOTAfterConsume[ticket_Association, assurance_, store_String] := (
  If[iSVOTHardwareQ[ticket] && IntegerQ[Lookup[ticket, "Counter", None]] && StringQ[Lookup[ticket, "SignerFingerprint", None]] &&
      Length[DownValues[SourceVault`OwnerKeyPrivate`iSVOKNoteCounter]] > 0,
    SourceVault`OwnerKeyPrivate`iSVOKNoteCounter[ticket["SignerFingerprint"], ticket["Counter"]]];
  If[assurance === "SoftwareDialog" && Lookup[ticket, "Type", ""] === "SourceVaultOwnerTicket" && iSVOTHardwareEnrolledQ[],
    With[{now = AbsoluteTime[]},
      iSVOTAppendOrKeep[iSVOTSideFile[store, "provisional.jsonl"], <|"Nonce" -> ticket["Nonce"],
        "Action" -> iSVOTAsciiOr[Lookup[ticket, "Action", ""]],
        "Subject" -> SourceVaultOwnerTicketDigest[iSVOTCanonAssoc[Lookup[ticket, "Subject", <||>]]],
        "Bind" -> SourceVaultOwnerTicketDigest[iSVOTCanonAssoc[Lookup[ticket, "Bind", <||>]]],
        "ConsumedAtUTC" -> iSVOTAbsToIso[now], "RatifyByUTC" -> iSVOTAbsToIso[now + $iSVOTRatifyWithinSeconds],
        "Machine" -> iSVOTMachine[]|>]], Null]);
iSVOTAfterConsume[___] := Null;

(* ---- owner ticket public API ---- *)
If[! MatchQ[$SourceVaultOwnerTicketKeyRef, _String], $SourceVaultOwnerTicketKeyRef = Missing["None"]];
If[! MatchQ[$SourceVaultOwnerTicketDevelopmentKeyRef, _String],
  $SourceVaultOwnerTicketDevelopmentKeyRef = Missing["None"]];
If[! MatchQ[$SourceVaultOwnerTicketStore, _String], $SourceVaultOwnerTicketStore = Automatic];
If[! NumberQ[$SourceVaultOwnerTicketDefaultTTLSeconds], $SourceVaultOwnerTicketDefaultTTLSeconds = 1800];
If[! ValueQ[$iSVOTDialogIssuing], $iSVOTDialogIssuing = False];   (* False | True (KeyId owner) | "owner-hw" | "root-hw" *)
$iSVOTAcceptedKeyIds = {"owner", "development", "owner-hw", "root-hw"};
(* 2026-11-27 所有者の決定「方針の緩和系だけ必須」(文書 13 の 13.3 節の 2): 信頼を広げる・警報を閉じる・制限を外す操作は、
   セキュリティキーに触れた ticket (HardwarePresence 以上) だけを受ける (仮の承認を許さない)。締める操作 (Quarantine・
   RevokeAuthorization) と、表に無い操作は今までどおり。この値は承認の対象なので、下げると Policy の基準 (ApprovalGatedSettings) が
   PolicyChanged として知らせる。ResolveFinding は Acknowledged (まだ開いたまま) も同じ Action なので、これも触れることになる。 *)
$iSVOTOwnerDecidedMinAssurance = <|"Default" -> "SoftwareDialog",
  "AcceptBaseline" -> "HardwarePresence",        (* Instructions・SecurityProfile・ModelManifest の基準を受け入れる (変更を正常とみなす) *)
  "AuthorizeInstruction" -> "HardwarePresence",  (* 指示の版を用途に使ってよいとする *)
  "Release" -> "HardwarePresence",               (* 隔離を解く *)
  "ResolveFinding" -> "HardwarePresence",        (* Finding を閉じる (FalsePositive・AcceptedRisk・Remediated) *)
  "RegisterVerifier" -> "HardwarePresence",      (* 検証器を登録する (その主張を信じる) *)
  "RecordOwnerReview" -> "HardwarePresence",     (* 所有者が見直したという検証の主張を記録する *)
  "ProvChainRestart" -> "HardwarePresence"|>;    (* 来歴台帳の連鎖の切れ目を受け入れて再開する *)
If[! AssociationQ[$SourceVaultOwnerTicketMinAssurance], $SourceVaultOwnerTicketMinAssurance = $iSVOTOwnerDecidedMinAssurance];

SourceVaultOwnerTicketDigest[s_String] := "sha256:" <> Hash[StringToByteArray[s, "UTF-8"], "SHA256", "HexString"];
SourceVaultOwnerTicketDigest[x_] := SourceVaultOwnerTicketDigest[ToString[x, InputForm]];

iSVOTBadSpec[msg_String] := Failure["OwnerTicketBadSpec", <|"MessageTemplate" -> msg|>];

SourceVaultOwnerTicketMint[spec_Association] := Module[
  {action, subject, bind, keyId, principal, ttl, now, t, sig},
  action = Lookup[spec, "Action", Missing[]];
  If[! StringQ[action] || action === "", Return[iSVOTBadSpec["Action (String) is required."]]];
  subject = Lookup[spec, "Subject", <||>];
  If[! AssociationQ[subject], Return[iSVOTBadSpec["Subject must be an Association."]]];
  bind = Lookup[spec, "Bind", <||>];
  If[! AssociationQ[bind] || bind === <||> || ! KeyExistsQ[bind, "Display"] || ! AllTrue[Values[bind], StringQ],
    Return[iSVOTBadSpec["Bind must be a non-empty Association of digest strings and include \"Display\"."]]];
  Which[
    MemberQ[$iSVOTHardwareKeyIds, $iSVOTDialogIssuing], keyId = $iSVOTDialogIssuing; principal = "OwnerFE",
    TrueQ[$iSVOTDialogIssuing], keyId = "owner"; principal = "OwnerFE",
    iSVOTProfile[] === "development" && StringQ[$SourceVaultOwnerTicketDevelopmentKeyRef] &&
      $SourceVaultOwnerTicketDevelopmentKeyRef =!= "",
      keyId = "development"; principal = "Development",
    True,
      Return[Failure["OwnerTicketIssuerUnavailable", <|"MessageTemplate" ->
        "Owner tickets are issued only by SourceVaultOwnerTicketDialog (front end) or, in the development security profile, by the development key.",
        "Profile" -> iSVOTProfile[]|>]]];
  ttl = Lookup[spec, "ExpiresInSeconds", $SourceVaultOwnerTicketDefaultTTLSeconds];
  If[! NumberQ[ttl], ttl = $SourceVaultOwnerTicketDefaultTTLSeconds];
  now = AbsoluteTime[];
  If[MemberQ[$iSVOTHardwareKeyIds, keyId], Return[iSVOTMintHardware[action, subject, bind, keyId, principal, now, ttl]]];
  t = <|"Type" -> "SourceVaultOwnerTicket", "Version" -> 1, "Action" -> action, "Principal" -> principal,
    "Subject" -> subject, "Bind" -> bind, "Nonce" -> iSVATNonce[], "KeyId" -> keyId,
    "IssuedAtUTC" -> iSVOTAbsToIso[now], "ExpiresAtUTC" -> iSVOTAbsToIso[now + ttl]|>;
  sig = iSVOTSign[t];
  If[sig === $Failed,
    Return[Failure["OwnerTicketKeyUnavailable", <|"KeyId" -> keyId, "MessageTemplate" ->
      "The HMAC key for KeyId `1` is not available (set $SourceVaultOwnerTicketKeyRef to an NBAccess credential name).",
      "MessageParameters" -> {keyId}|>]]];
  Append[t, "Signature" -> sig]];
SourceVaultOwnerTicketMint[___] := iSVOTBadSpec["spec must be an Association."];

(* 2026-11-27: a ticket signed by the owner's security key. The helper opens the Windows security dialog; the owner
   touches the key (owner-hw) or touches it and enters the PIN (root-hw). The result is verified here before it is returned,
   so a ticket that this machine could not redeem is never handed out. No automatic retry (doc 13, 4.2). *)
iSVOTMintHardware[action_, subject_, bind_, keyId_String, principal_String, now_, ttl_] := Module[{t, s, chk},
  If[! iSVOTOwnerKeyQ[] || Length[DownValues[SourceVault`OwnerKeyPrivate`iSVOKSignTicket]] === 0,
    Return[Failure["OwnerTicketKeyUnavailable", <|"KeyId" -> keyId, "MessageTemplate" ->
      "SourceVault_ownerkey.wl が読み込まれていないので、セキュリティキーの ticket を発行できません。"|>]]];
  t = <|"Type" -> "SourceVaultOwnerTicket", "Version" -> 2, "Action" -> action, "Principal" -> principal,
    "Subject" -> subject, "Bind" -> bind, "Nonce" -> iSVATNonce[], "KeyId" -> keyId,
    "IssuedAtUTC" -> iSVOTAbsToIso[now], "ExpiresAtUTC" -> iSVOTAbsToIso[now + ttl],
    "Scheme" -> "webauthn-es256", "Machine" -> iSVOTMachine[]|>;
  s = SourceVault`OwnerKeyPrivate`iSVOKSignTicket[iSVOTPayload2[t], If[keyId === "root-hw", "required", "discouraged"]];
  If[MatchQ[s, _Failure], Return[s]];
  If[! AssociationQ[s] || ! AssociationQ[Lookup[s, "Signature", None]],
    Return[Failure["OwnerTicketKeyUnavailable", <|"KeyId" -> keyId, "MessageTemplate" -> "セキュリティキーの署名を受け取れませんでした。"|>]]];
  t = Join[t, <|"SignerFingerprint" -> s["Fingerprint"], "AuthFlags" -> s["Flags"], "Counter" -> s["Counter"], "Signature" -> s["Signature"]|>];
  chk = iSVOTHardwareCheck[t, {"Active"}, True];
  If[chk["Reason"] =!= "OK",
    Return[Failure["OwnerTicketSignatureInvalid", <|"KeyId" -> keyId, "Reason" -> chk["Reason"], "MessageTemplate" ->
      "セキュリティキーの署名を検証できませんでした (`1`)。ticket は発行していません。", "MessageParameters" -> {chk["Reason"]}|>]]];
  t];

iSVOTOwnerTicketQ[t_] := AssociationQ[t] && Lookup[t, "Type", ""] === "SourceVaultOwnerTicket" &&
  MemberQ[$iSVOTAcceptedKeyIds, Lookup[t, "KeyId", ""]];

SourceVaultOwnerTicketAssurance[t_Association] := iSVOTAssuranceOf[t];
SourceVaultOwnerTicketAssurance[___] := None;

Options[SourceVaultOwnerTicketVerify] = {"Action" -> Automatic, "Subject" -> Automatic};
SourceVaultOwnerTicketVerify[ticket_, bind_, OptionsPattern[]] :=
  If[! iSVOTOwnerTicketQ[ticket], <|"Valid" -> False, "Reason" -> "BadTicket"|>,
    iSVOTVerifyCore[ticket, bind, OptionValue["Action"], OptionValue["Subject"], iSVOTStoreFile[], True]];
SourceVaultOwnerTicketVerify[___] := <|"Valid" -> False, "Reason" -> "BadArguments"|>;

Options[SourceVaultOwnerTicketConsume] = {"Action" -> Automatic, "Subject" -> Automatic};
SourceVaultOwnerTicketConsume[ticket_, bind_Association, OptionsPattern[]] :=
  If[! iSVOTOwnerTicketQ[ticket], <|"Consumed" -> False, "Reason" -> "BadTicket"|>,
    iSVOTConsumeCore[ticket, bind, OptionValue["Action"], OptionValue["Subject"], iSVOTStoreFile[], True]];
SourceVaultOwnerTicketConsume[ticket_, OptionsPattern[]] :=
  If[! iSVOTOwnerTicketQ[ticket], <|"Consumed" -> False, "Reason" -> "BadTicket"|>,
    iSVOTConsumeCore[ticket, <||>, OptionValue["Action"], OptionValue["Subject"], iSVOTStoreFile[], False]];
SourceVaultOwnerTicketConsume[___] := <|"Consumed" -> False, "Reason" -> "BadArguments"|>;

(* Inc3 (2026-11-10): read-only re-check of a ticket kept in a ledger record (Registry, 03 v0.4 7.1). *)
SourceVaultOwnerTicketCheckRecord[ticket_Association, action_String, bind_Association] := Module[
  {typeQ = iSVOTOwnerTicketQ[ticket], sig = Lookup[ticket, "Signature", Missing[]], expected, store = iSVOTStoreFile[], tb, nonce,
   hwQ = iSVOTHardwareQ[ticket], hw = None},
  expected = If[typeQ && ! hwQ, iSVOTSign[KeyDrop[ticket, "Signature"]], $Failed];
  (* 2026-11-27: a hardware ticket is re-checked with the public key. A retired key signed validly while it was in use.
     A revoked key is accepted only for tickets issued before the revocation (the times are the registry's and the ticket's own). *)
  If[typeQ && hwQ,
    hw = iSVOTHardwareCheck[ticket, {"Active", "Retired", "Revoked"}, False];
    If[hw["Reason"] === "OK" && hw["State"] === "Revoked" &&
        ! With[{issued = iSVOTIsoToAbs[Lookup[ticket, "IssuedAtUTC", None]], closed = iSVOTIsoToAbs[hw["ClosedAtUTC"]]},
          NumericQ[issued] && NumericQ[closed] && issued < closed],
      hw = <|"Reason" -> "SignerRevoked"|>]];
  tb = Lookup[ticket, "Bind", None];
  nonce = Lookup[ticket, "Nonce", None];
  <|"Type" -> typeQ,
    "Action" -> ToString[Lookup[ticket, "Action", ""]] === action,
    "Bind" -> AssociationQ[tb] && AllTrue[Normal[bind], KeyExistsQ[tb, First[#]] && iSVOTCanon[tb[First[#]]] === iSVOTCanon[Last[#]] &],
    "Consumed" -> If[StringQ[store] && StringQ[nonce] && nonce =!= "", iSVOTNonceConsumedQ[store, nonce], Missing["StoreUnavailable"]],
    "Signature" -> Which[! typeQ, "Bad",
      hwQ, Switch[hw["Reason"], "OK", "OK", "KeyUnavailable", "KeyUnavailable", _, "Bad"],
      expected === $Failed, "KeyUnavailable", StringQ[sig] && iSVOTConstEq[sig, expected], "OK", True, "Bad"],
    "Issuer" -> ToString[Lookup[ticket, "Principal", ""]], "Nonce" -> If[StringQ[nonce], nonce, Null],
    "Assurance" -> If[typeQ, iSVOTAssuranceOf[ticket], None], "SignatureReason" -> If[AssociationQ[hw], hw["Reason"], None]|>];
SourceVaultOwnerTicketCheckRecord[___] := <|"Type" -> False, "Action" -> False, "Bind" -> False, "Consumed" -> False,
  "Signature" -> "Bad", "Issuer" -> "", "Nonce" -> Null|>;

(* FE-only issuer: binding point (1) of 03 v0.4 6.1 (OwnerFE). *)
SourceVaultOwnerTicketDialog[spec_Association] := Module[
  {display, displayStr, action, subject, ttl, bind, items, res, required, level, hw, swOK, choices, issuing},
  If[! TrueQ[$Notebooks],
    Return[Failure["NoFrontEnd", <|"MessageTemplate" ->
      "SourceVaultOwnerTicketDialog needs a front end; owner tickets cannot be issued from -script or a service kernel."|>]]];
  action = Lookup[spec, "Action", Missing[]];
  If[! StringQ[action] || action === "", Return[iSVOTBadSpec["Action (String) is required."]]];
  subject = Lookup[spec, "Subject", <||>];
  If[! AssociationQ[subject], Return[iSVOTBadSpec["Subject must be an Association."]]];
  display = Lookup[spec, "Display", Missing[]];
  displayStr = Which[StringQ[display], display, MatchQ[display, {__String}], StringRiffle[display, "\n"],
    True, Return[iSVOTBadSpec["Display (String or list of Strings) is required."], Module]];
  ttl = Lookup[spec, "ExpiresInSeconds", $SourceVaultOwnerTicketDefaultTTLSeconds];
  If[! NumberQ[ttl], ttl = $SourceVaultOwnerTicketDefaultTTLSeconds];
  bind = Lookup[spec, "Bind", <||>]; If[! AssociationQ[bind], bind = <||>];
  bind = Append[bind, "Display" -> SourceVaultOwnerTicketDigest[displayStr]];
  (* 2026-11-27 (文書 13 の Y1): セキュリティキーが使えるなら、キーでの承認を第 1 の選択肢にする。
     "Level" -> "H2" か、下限が HardwareVerified の操作は PIN も求める (root-hw)。
     下限が SoftwareDialog の操作では、キーが手元に無いときの「仮の承認」(今までの HMAC の ticket) も選べる。
     キーが未登録の機では、今までと同じ窓になる。 *)
  required = iSVOTRequiredAssurance[action];
  level = If[Lookup[spec, "Level", Automatic] === "H2" || required === "HardwareVerified", "H2", "H1"];
  hw = iSVOTHardwareReady[];
  (* H2 を求めた窓では仮の承認を出さない (文書 13 の 3.2 節: H2 は YubiKey + PIN が必須) *)
  swOK = iSVOTRank[required] <= iSVOTRank["SoftwareDialog"] && Lookup[spec, "Level", Automatic] =!= "H2";
  If[! TrueQ[hw["Ready"]] && ! swOK,
    Return[Failure["OwnerTicketHardwareRequired", <|"Action" -> action, "Required" -> required, "Reason" -> hw["Reason"],
      "MessageTemplate" -> "この操作 (`1`) はセキュリティキーでの承認が要りますが、いまこの機では使えません (`2`)。SourceVaultOwnerKeyStatus[] で状態を確かめてください。",
      "MessageParameters" -> {action, ToString[hw["Reason"]]}|>]]];
  items = {
    Style["所有者の確認 (SourceVault owner ticket)", Bold, 13, RGBColor[0.75, 0.3, 0.1]],
    Row[{"操作: ", Style[action, Bold]}],
    Row[{"対象: ", Style[ToString[subject, InputForm], 10]}],
    Pane[Style[displayStr, 10, LineBreakWithin -> True], {560, UpTo[380]}, Scrollbars -> Automatic],
    Row[{"有効期限: ", ToString[Round[ttl]], " 秒 / 1 回限り。表示内容の digest に束縛されます。"}],
    If[TrueQ[hw["Ready"]],
      Row[{"承認の方法: ", Style[If[level === "H2", "セキュリティキーに触れ、PIN を入れる", "セキュリティキーに触れる"], Bold],
        " (Windows の窓が出ます。この窓を自分で開いたときだけ触れてください)"}], Nothing],
    If[TrueQ[hw["Ready"]] && swOK,
      Style["キーが手元に無いときは「仮の承認」を選べます。後で SourceVaultOwnerTicketRatify[] で追認します。", 10, GrayLevel[0.35]], Nothing]};
  choices = Which[
    TrueQ[hw["Ready"]] && swOK, {"セキュリティキーで承認" -> "HW", "キーが手元に無い (仮の承認)" -> "SW", "取消" -> False},
    TrueQ[hw["Ready"]], {"セキュリティキーで承認" -> "HW", "取消" -> False},
    True, {"承認して ticket を発行" -> True, "取消" -> False}];
  res = Quiet @ Check[iSVOTChoose[Column[items, Spacings -> 0.8], choices, WindowTitle -> "SourceVault owner ticket"], $Canceled];
  issuing = Which[
    res === "HW" && TrueQ[hw["Ready"]], If[level === "H2", "root-hw", "owner-hw"],
    (res === "SW" || res === True) && swOK, True,
    True, None];
  If[issuing === None, Return[Failure["OwnerCancelled", <|"Action" -> action|>]]];
  Block[{SourceVault`$SourceVaultPrincipal = <|"Kind" -> "OwnerFE", "Channel" -> "SourceVaultOwnerTicketDialog",
      "Ticket" -> Missing[]|>, $iSVOTDialogIssuing = issuing},
    SourceVaultOwnerTicketMint[Join[KeyDrop[spec, "Level"], <|"Bind" -> bind, "ExpiresInSeconds" -> ttl|>]]]];
SourceVaultOwnerTicketDialog[___] := iSVOTBadSpec["spec must be an Association."];

(* 所有者の確認の窓 (2026-12-11、文書 16 の 11.32.13 節)。ChoiceDialog と同じ引数 (中身, {ラベル -> 値, ...}, 設定) をとる。試験はこれを差し替える。
   - ChoiceDialog は窓の幅を WindowSize -> {350, FitAll} に決め打ちするので、中の幅 560 の Pane が所有者の画面で右で切れ、
     「この窓を自分で開いたときだけ触れてください」が読めなかった (11.32.12 節)。行ごとにテキストのセル (TextData) にして、
     幅 560 の窓で折り返す。窓は、評価したセルと設定で DialogInput に渡す (11.32.11 節)。
   - ChoiceDialog は 2 番目の選択肢を取消のボタン (Esc) にする。キーの登録がある機では、2 番目は「仮の承認」だった。
     ここでは、Enter は 1 番目 (今までどおり)、Esc と窓を閉じるのは「取消」(値 False) に当てる。 *)
iSVOTChoose[Column[items_List, ___], choices_List, opts___?OptionQ] := iSVOTChoose[items, choices, opts];
iSVOTChoose[items_List, choices : {(_Rule | _RuleDelayed) ..}, opts___?OptionQ] :=
  DialogInput[Evaluate[Append[iSVOTDialogCells[items], iSVOTDialogButtons[choices, False]]],
    Evaluate[Sequence @@ Join[{opts}, $iSVOTDialogWindow]]];
$iSVOTDialogWindow = {WindowSize -> {560, All}, WindowElements -> {"VerticalScrollBar"}, WindowFrameElements -> {"CloseBox", "ResizeArea"}};
iSVOTDialogCells[items_List] := Flatten[iSVOTDialogCell /@ items];
iSVOTDialogCell[Pane[x_, ___]] := iSVOTDialogCell[x];
iSVOTDialogCell[Column[xs_List, ___]] := iSVOTDialogCell /@ xs;
iSVOTDialogCell[r_Row] := TextCell[r, "Text"];
iSVOTDialogCell[x_] := TextCell[Row[{x}], "Text"];
(* Enter は 1 番目、Esc は値が cancel の選択肢 (ChoiceDialog と同じボタンの見た目と並べ方) *)
iSVOTDialogButtons[choices_List, cancel_] := ExpressionCell[Row[Flatten[{Spacer[{2.5, 42, 16}], #} & /@ MapIndexed[
    Function[{c, pos}, With[{lab = First[c], val = Last[c]}, Which[
      pos === {1}, DefaultButton[lab, DialogReturn[val]],
      val === cancel, CancelButton[lab, DialogReturn[val]],
      True, Button[lab, DialogReturn[val], ImageSize -> Dynamic[CurrentValue["DefaultButtonSize"]]]]]], choices]]],
  TextAlignment -> Right];

(* ChoiceDialog の代わりの共通の窓 (2026-12-11、文書 16 の 11.32.14 節)。引数は ChoiceDialog と同じ (中身, {ラベル -> 値, ...}, 設定) で、
   設定 "Cancel" -> 値 を足せる (Esc を押したときの選択肢の値。省くと、値が False か $Canceled の選択肢。無ければ取消のボタンは無い)。
   窓を閉じたときは $Canceled が返る。
   - ChoiceDialog の窓は幅 350・高さ FitAll に決め打ちで、スクロールバーが無い。隠れた FE で測ると、長い本文 (GitHub への投稿の下見) は
     画面の高さで止まって下のボタンに届かず、宛先の長いメールの確認では窓が中身より 108 pt 低く、件名とボタンが隠れた。
     ChoiceDialog は 2 番目の選択肢を Esc にするので、プロンプトの経路の設定では Esc が「Primary+自動実行」に当たっていた。
   - 中身は所有者の確認の窓と同じ形にする (行ごとのテキストのセル、幅 560、縦のスクロールバー)。Column は行に分け、Spacer は落とす。
   - これは SourceVault`Private` にある。ほかの文脈 (nbenc・atrest・issues) からは完全修飾の名前で呼ぶ。このファイルが読まれて
     いないと評価されずに残るので、呼ぶ側はその値を拒否として扱う (TrueQ か、決まった値だけを受ける)。 *)
iSVChoiceWindow[content_, choices : {(_Rule | _RuleDelayed) ..}, opts___?OptionQ] := Module[
  {o = Flatten[{opts}], cancel},
  cancel = Lookup[o, "Cancel", Automatic];
  If[cancel === Automatic, cancel = SelectFirst[Last /@ choices, MatchQ[#, False | $Canceled] &, Missing["NoCancel"]]];
  With[{cells = Append[iSVChoiceCells[content], iSVOTDialogButtons[choices, cancel]],
      wopts = Join[FilterRules[o, Except["Cancel"]], $iSVOTDialogWindow, {WindowTitle -> None}]},
    (* DialogInput は HoldAll。セルの並びと設定は Evaluate で渡す (11.32.11 節) *)
    DialogInput[Evaluate[cells], Evaluate[Sequence @@ wopts]]]];
iSVChoiceCells[Column[xs_List, ___]] := iSVChoiceCells[xs];
iSVChoiceCells[xs_List] := Flatten[iSVOTDialogCell /@ DeleteCases[xs, _Spacer | Null]];
iSVChoiceCells[x_] := iSVChoiceCells[{x}];

(* ---- 仮の承認の一覧と追認 (2026-11-27、文書 13 の 3.2 節・6.1 節の決定 3) ----
   キーを登録した後に SoftwareDialog の ticket で行った判断は provisional.jsonl に並ぶ (iSVOTAfterConsume)。
   追認は、その一覧を窓に出して、セキュリティキーの署名 1 回でまとめて行う (触れる回数を増やさない、4.2 節の 3)。
   追認した記録は ratified.jsonl に足す。どちらも機ごと (消費済みの nonce の置き場の隣)。
   2026-12-29: 読めないときは {} (0 件) と言わずに Failure を返す。書けなかった記録 ($iSVOTUnsaved) は、ここで書き直してから数える。
   追認は、ratified.jsonl に書けたときだけ Ratified と言う。 *)
SourceVaultOwnerTicketProvisional[] := Module[{store = iSVOTStoreFile[], files, read, kept, prov, done, bad, now = AbsoluteTime[]},
  If[! StringQ[store], Return[Failure["OwnerTicketStoreUnavailable", <|"MessageTemplate" ->
    "所有者 ticket の記録の置き場が決まらないので、仮の承認の一覧を読めません。"|>]]];
  iSVOTFlushUnsaved[];
  files = iSVOTSideFile[store, #] & /@ {"provisional.jsonl", "ratified.jsonl"};
  read = iSVOTReadJSONLines /@ files;
  bad = FirstPosition[read, $Failed, None, {1}, Heads -> False];
  If[bad =!= None, Return[With[{name = FileNameTake[files[[First[bad]]]]},
    Failure["OwnerTicketProvisionalUnreadable", <|"MessageTemplate" -> "仮の承認の記録 (`1`) を読めません。仮の承認が無いという意味ではありません。",
      "MessageParameters" -> {name}, "File" -> name|>]]]];
  kept = iSVOTUnsavedRecords /@ files;
  prov = Join[First[read], Append[#, "Unsaved" -> True] & /@ First[kept]];
  done = Flatten[Lookup[#, "Nonces", {}] & /@ Join[Last[read], Last[kept]]];
  Function[p, Join[KeyTake[p, {"Nonce", "Action", "ConsumedAtUTC", "RatifyByUTC"}],
      <|"Overdue" -> With[{d = iSVOTIsoToAbs[Lookup[p, "RatifyByUTC", ""]]}, NumericQ[d] && d < now]|>, KeyTake[p, "Unsaved"]]] /@
    DeleteDuplicatesBy[Select[prov, StringQ[Lookup[#, "Nonce", None]] && ! MemberQ[done, #["Nonce"]] &], #["Nonce"] &]];
SourceVaultOwnerTicketProvisional[___] := {};

iSVOTRatifyNotSaved[count_, assurance_] := <|"Status" -> "RatifiedNotSaved", "Count" -> count, "Assurance" -> assurance,
  "Warning" -> "RatificationNotSaved",
  "Message" -> "追認の署名は済みましたが、記録 (ratified.jsonl) をファイルに書けませんでした。記録はこのカーネルのメモリにだけあります。\
カーネルを終える前に、もう一度 SourceVaultOwnerTicketRatify[] を評価してください (キーに触れずに書き直します)。"|>;
SourceVaultOwnerTicketRatify[] := Module[{store = iSVOTStoreFile[], ratFile, waiting, open, nonces, display, extra, t, c, count, saved},
  ratFile = If[StringQ[store], iSVOTSideFile[store, "ratified.jsonl"], None];
  waiting = If[StringQ[ratFile], iSVOTUnsavedRecords[ratFile], {}];   (* 署名は済んだが、まだ書けていない追認 *)
  open = SourceVaultOwnerTicketProvisional[];   (* 控えの書き直しもここで済む *)
  If[! ListQ[open], Return[open]];
  If[open === {} && waiting =!= {},
    count = Length[Union @@ Lookup[waiting, "Nonces"]];
    Return[If[iSVOTUnsavedRecords[ratFile] === {},
      <|"Status" -> "Ratified", "Count" -> count, "Assurance" -> Last[waiting]["Assurance"]|>,
      iSVOTRatifyNotSaved[count, Last[waiting]["Assurance"]]]]];
  If[open === {}, Return[<|"Status" -> "NothingToRatify", "Count" -> 0|>]];
  nonces = Sort[Lookup[open, "Nonce"]];
  display = "キーが手元に無いときに仮に承認した判断を、セキュリティキーで追認します (" <> ToString[Length[open]] <> " 件)。\n" <>
    "身に覚えの無いものがあれば、取り消して調べてください。\n\n" <>
    StringRiffle[("  " <> ToString[#["ConsumedAtUTC"]] <> "  " <> ToString[#["Action"]] <> "  (" <> StringTake[#["Nonce"], UpTo[8]] <> "…)" <>
      If[TrueQ[#["Overdue"]], "  期限を過ぎています", ""]) & /@ SortBy[open, ToString[#["ConsumedAtUTC"]] &], "\n"];
  extra = <|"Nonces" -> SourceVaultOwnerTicketDigest[StringRiffle[nonces, ","]]|>;
  t = SourceVaultOwnerTicketDialog[<|"Action" -> "RatifyProvisional", "Subject" -> <|"Count" -> Length[open]|>, "Display" -> display, "Bind" -> extra|>];
  If[! AssociationQ[t], Return[t]];
  c = SourceVaultOwnerTicketConsume[t, Append[extra, "Display" -> SourceVaultOwnerTicketDigest[display]], "Action" -> "RatifyProvisional"];
  If[! (AssociationQ[c] && TrueQ[c["Consumed"]]),
    Return[Failure["OwnerTicketRatifyFailed", <|"Result" -> c, "MessageTemplate" -> "追認の ticket を使えませんでした。仮の承認の一覧はそのままです。"|>]]];
  saved = iSVOTAppendOrKeep[ratFile, <|"Nonces" -> nonces, "RatifiedAtUTC" -> iSVOTAbsToIso[AbsoluteTime[]],
    "TicketNonce" -> t["Nonce"], "Assurance" -> ToString[c["Assurance"]], "Signer" -> ToString @ Lookup[t, "SignerFingerprint", ""],
    "Machine" -> iSVOTMachine[]|>];
  If[saved === $Failed, Return[iSVOTRatifyNotSaved[Length[open], c["Assurance"]]]];
  <|"Status" -> "Ratified", "Count" -> Length[open], "Assurance" -> c["Assurance"]|>];
SourceVaultOwnerTicketRatify[___] := iSVOTBadSpec["SourceVaultOwnerTicketRatify[] takes no arguments."];

(* NBAccess の承認の対象と、方針の変数 (モデルが書いたコードからの呼び出し・代入は承認を求める)。NBAccess.wl が無いカーネルでは何もしない。 *)
Quiet @ Check[
  If[Length[DownValues[NBAccess`NBRegisterApprovalHeads]] > 0,
    NBAccess`NBRegisterApprovalHeads[{"SourceVaultOwnerTicketRatify"}]];
  If[Length[DownValues[NBAccess`NBRegisterApprovalSetSymbols]] > 0,
    NBAccess`NBRegisterApprovalSetSymbols[{"$SourceVaultOwnerTicketMinAssurance"}]], Null];

(* ---- AT-1 permit as a thin wrapper over the core (Action Trigger, KeyId autotrigger-permit) ----
   Public API, option and return shape unchanged (SpecHash / ProposalId / Action / ExpiresAtAbs / Nonce / Sig);
   IssuedAtUTC / ExpiresAtUTC are added and the signature now covers the canonical ticket view, so tampering
   with any legacy field still breaks it. The legacy unkeyed fallback of iSVATPermitKey is kept (AT-1 behaviour). *)
iSVATPermitTicketView[permit_Association] := <|
  "Type" -> "SourceVaultAutoTriggerPermit", "Version" -> 1, "Action" -> "Trigger", "Principal" -> "OwnerFE",
  "Subject" -> <|"TriggerAction" -> ToString[Lookup[permit, "Action", ""]],
    "ProposalId" -> ToString[Lookup[permit, "ProposalId", ""]]|>,
  "Bind" -> <|"SpecHash" -> ToString[Lookup[permit, "SpecHash", ""]]|>,
  "Nonce" -> ToString[Lookup[permit, "Nonce", ""]], "KeyId" -> "autotrigger-permit",
  "IssuedAtUTC" -> ToString[Lookup[permit, "IssuedAtUTC", ""]],
  "ExpiresAtUTC" -> ToString[Lookup[permit, "ExpiresAtUTC", ""]],
  "Signature" -> Lookup[permit, "Sig", Missing[]]|>;
iSVATPermitSig[p_Association] := iSVOTSign[KeyDrop[iSVATPermitTicketView[p], "Signature"]];
iSVATPermitReason[r_String] := Replace[r, {"SubjectMismatch" -> "ActionMismatch", "BindMismatch" -> "SpecHashMismatch",
  "BadTicket" -> "BadSignature", "KeyUnavailable" -> "BadSignature"}];

iSVATCrock = Characters["0123456789ABCDEFGHJKMNPQRSTVWXYZ"];
iSVATNonce[] := StringJoin[iSVATCrock[[RandomInteger[{1, 32}, 26]]]];

SourceVaultAutoTriggerSpecHash[spec_Association] := IntegerString[Hash[
  KeyDrop[spec, {"UpdatedAt", "CreatedAt", "LastSeen", "LastError", "LastDoctor",
    "Validation", "EnabledAudit"}], "SHA256"], 36];
SourceVaultAutoTriggerSpecHash[___] := Missing["BadSpec"];

Options[SourceVaultAutoTriggerMintPermit] = {"OwnerAuthorization" -> False};
SourceVaultAutoTriggerMintPermit[req_Association, OptionsPattern[]] := Module[
  {p, exp, now, sig},
  If[!TrueQ[OptionValue["OwnerAuthorization"]],
    Return[Failure["NBATOwnerAuthRequired",
      <|"MessageTemplate" -> "OwnerAuthorization->True is required to mint a permit."|>]]];
  exp = With[{e = Lookup[req, "ExpiresInSeconds", 300]}, If[NumberQ[e], e, 300]];
  now = AbsoluteTime[];
  p = <|"SpecHash" -> ToString[Lookup[req, "SpecHash", ""]],
    "ProposalId" -> ToString[Lookup[req, "ProposalId", ""]],
    "Action" -> ToString[Lookup[req, "Action", "Register"]],
    "ExpiresAtAbs" -> N[now + exp], "Nonce" -> iSVATNonce[],
    "IssuedAtUTC" -> iSVOTAbsToIso[now], "ExpiresAtUTC" -> iSVOTAbsToIso[now + exp]|>;
  sig = iSVATPermitSig[p];
  If[! StringQ[sig], Return[Failure["NBATPermitKeyUnavailable", <|"MessageTemplate" -> "permit key unavailable"|>]]];
  Append[p, "Sig" -> sig]];
SourceVaultAutoTriggerMintPermit[___] :=
  Failure["NBATBadArgs", <|"MessageTemplate" -> "req must be an Association."|>];

SourceVaultAutoTriggerVerifyPermit[permit_Association, action_String, specHash_] := Module[{v},
  v = iSVOTVerifyCore[iSVATPermitTicketView[permit], <|"SpecHash" -> ToString[specHash]|>, "Trigger",
    <|"TriggerAction" -> action|>, iSVATPermitStoreFile[], True];
  <|"Valid" -> TrueQ[v["Valid"]], "Reason" -> iSVATPermitReason[ToString[v["Reason"]]]|>];
SourceVaultAutoTriggerVerifyPermit[___] :=
  <|"Valid" -> False, "Reason" -> "BadArguments"|>;

SourceVaultAutoTriggerConsumePermit[permit_Association] := Module[{store = iSVATPermitStoreFile[], r},
  If[! StringQ[store], Return[False]];
  r = iSVOTConsumeCore[iSVATPermitTicketView[permit], <||>, "Trigger", Automatic, store, False];
  TrueQ[Lookup[r, "Consumed", False]]];
SourceVaultAutoTriggerConsumePermit[___] := False;

SourceVaultAutoTriggerExpiredQ[spec_Association, now_] := Module[
  {exp = Lookup[spec, "ExpiresAt", Missing["None"]], expAbs, nowAbs},
  If[MissingQ[exp] || exp === None || exp === Null, Return[False]];
  expAbs = Quiet @ Check[AbsoluteTime[exp], $Failed];
  nowAbs = Quiet @ Check[AbsoluteTime[now], AbsoluteTime[]];
  NumberQ[expAbs] && NumberQ[nowAbs] && expAbs <= nowAbs];
SourceVaultAutoTriggerExpiredQ[___] := False;

(* the additive Register/Enable gate; returns Missing[] to proceed or a Failure to block *)
iSVATPermitGate[spec_, permit_] := Module[{action, specHash, ver},
  If[!TrueQ[$SourceVaultAutoTriggerEnforcePermit], Return[Missing["NotEnforced"]]];
  action = If[TrueQ[Lookup[spec, "Enabled", False]], "Enable", "Register"];
  specHash = SourceVaultAutoTriggerSpecHash[spec];
  If[!AssociationQ[permit],
    Return[<|"Status" -> "PermitRequired", "Reason" -> "NoPermit"|>]];
  ver = SourceVaultAutoTriggerVerifyPermit[permit, action, specHash];
  If[!TrueQ[ver["Valid"]],
    Return[<|"Status" -> "PermitInvalid", "Reason" -> ver["Reason"], "Action" -> action|>]];
  If[action === "Enable" &&
      !MatchQ[Lookup[spec, "EnabledAudit", {}], {__}],
    Return[<|"Status" -> "EnabledAuditRequired", "Reason" -> "EmptyEnabledAudit"|>]];
  If[!SourceVaultAutoTriggerConsumePermit[permit],
    Return[<|"Status" -> "PermitInvalid", "Reason" -> "ConsumeFailed"|>]];
  Missing["Consumed"]];

(* ---- register ---- *)

Options[SourceVaultRegisterAutoTrigger] = {"DryRun" -> True, "Permit" -> Missing["None"]};

SourceVaultRegisterAutoTrigger[spec_Association, opts : OptionsPattern[]] :=
  Module[{v, dryRun, tid, path, toWrite, w, gate},
    v = SourceVaultValidateAutoTrigger[spec];
    dryRun = TrueQ[OptionValue["DryRun"]];
    If[!TrueQ[v["Valid"]],
      Return[<|"Status" -> "Invalid", "Validation" -> v|>]];
    tid = v["TriggerId"];
    path = iSVATTriggerPath[tid];
    If[dryRun,
      Return[<|"Status" -> "DryRun", "Validation" -> v,
        "WouldWriteTo" -> If[path === $Failed, Missing["VaultRootUnresolved"], path],
        "Exists" -> If[path === $Failed, False, FileExistsQ[path]]|>]];
    (* AT-1 permit gate (additive; no-op unless $SourceVaultAutoTriggerEnforcePermit) *)
    gate = iSVATPermitGate[spec, OptionValue["Permit"]];
    If[AssociationQ[gate], Return[Append[gate, "Validation" -> v]]];
    If[path === $Failed,
      Return[<|"Status" -> "VaultRootUnresolved", "Validation" -> v|>]];
    toWrite = Append[spec, "UpdatedAt" -> iSVATUTCNow[]];
    If[!KeyExistsQ[toWrite, "CreatedAt"] || !StringQ[toWrite["CreatedAt"]],
      toWrite = Append[toWrite, "CreatedAt" -> iSVATUTCNow[]]];
    w = iSVATAtomicExportWXF[path, toWrite];
    If[w === $Failed,
      Return[<|"Status" -> "WriteFailed", "Validation" -> v, "Path" -> path|>]];
    <|"Status" -> "Registered", "TriggerId" -> tid, "Path" -> path,
      "Validation" -> v|>];

(* ---- get / list ---- *)

SourceVaultGetAutoTrigger[triggerId_String] :=
  Module[{path = iSVATTriggerPath[triggerId], r},
    If[path === $Failed || !FileExistsQ[path], Return[Missing["NotFound"]]];
    r = Quiet @ Check[Import[path, "WXF"], $Failed];
    If[AssociationQ[r], r, Missing["Unreadable"]]];

Options[SourceVaultListAutoTriggers] = {};

SourceVaultListAutoTriggers[opts : OptionsPattern[]] :=
  Module[{dir = iSVATRegistryDir[], files},
    If[dir === $Failed || !DirectoryQ[dir], Return[{}]];
    files = FileNames["*.wxf", dir];
    Map[
      Function[f,
        Module[{spec = Quiet @ Check[Import[f, "WXF"], $Failed]},
          If[AssociationQ[spec],
            <|"TriggerId" -> Lookup[spec, "TriggerId", FileBaseName[f]],
              "Name" -> Lookup[spec, "Name", Missing[]],
              "Enabled" -> Lookup[spec, "Enabled", Missing[]],
              "TargetType" -> Lookup[Lookup[spec, "Target", <||>], "TargetType", Missing[]],
              "UpdatedAt" -> Lookup[spec, "UpdatedAt", Missing[]]|>,
            <|"TriggerId" -> FileBaseName[f], "Unreadable" -> True|>]]],
      files]];

(* ---- status ---- *)

SourceVaultAutoTriggerStatus[] :=
  Module[{dir = iSVATRegistryDir[]},
    <|"Version" -> $SourceVaultAutoTriggerVersion,
      "Available" -> True,
      "Phase" -> "registry-foundation (no tick / dispatch / execution)",
      "RegistryDir" -> If[dir === $Failed, Missing["VaultRootUnresolved"], dir],
      "RegisteredCount" ->
        If[dir =!= $Failed && DirectoryQ[dir], Length[FileNames["*.wxf", dir]], 0]|>];

(* ============================================================
   Schedule matching (spec 4 / 4.7). Pure, side-effect-free.
   Interval-overlap: a fire time exists in (lastCheck, now].
   All component extraction uses an explicit TimeZone (headless
   timezone trap; cf. wolfram-license-limits / source-summaries).
   ============================================================ *)

iSVATToDate[x_] :=
  Which[
    Head[x] === DateObject, x,
    StringQ[x], Quiet @ Check[DateObject[x], $Failed],
    NumberQ[x], Quiet @ Check[DateObject[x], $Failed],
    True, $Failed];

iSVATIso[d_] :=
  Quiet @ Check[
    DateString[d, {"Year", "-", "Month", "-", "Day", "T", "Hour", ":",
       "Minute", ":", "Second", "Z"}, TimeZone -> 0],
    DateString[d]];

iSVATFieldMatch[spec_, val_] :=
  Which[
    spec === All, True,
    IntegerQ[spec], val === spec,
    StringQ[spec], val === spec,
    ListQ[spec], MemberQ[spec, val],
    AssociationQ[spec] && KeyExistsQ[spec, "Range"],
      With[{r = spec["Range"]},
        ListQ[r] && Length[r] === 2 && IntegerQ[val] && r[[1]] <= val <= r[[2]]],
    AssociationQ[spec] && KeyExistsQ[spec, "Every"],
      With[{e = spec["Every"], o = Lookup[spec, "Offset", 0]},
        IntegerQ[e] && e > 0 && IntegerQ[val] && Mod[val - o, e] === 0],
    True, False];

iSVATResolveFields[fields_Association] :=
  <|"Year" -> Lookup[fields, "Year", All],
    "Month" -> Lookup[fields, "Month", All],
    "Day" -> Lookup[fields, "Day", All],
    "Weekday" -> Lookup[fields, "Weekday", All],
    "Hour" -> Lookup[fields, "Hour", 0],
    "Minute" -> Lookup[fields, "Minute", 0],
    "Second" -> Lookup[fields, "Second", 0]|>;

(* minute granularity only when Second is exactly 0; else second granularity *)
iSVATNeedsSecondGran[fr_] := fr["Second"] =!= 0;

iSVATInstantMatchQ[fr_Association, d_, tz_] :=
  Module[{dd = DateObject[d, TimeZone -> tz], c, yr, mo, day, hr, mi, se, wd},
    (* request Y/M/D/H/Min (always extractable for minute+ granularity);
       Second separately -> Missing on a minute-granularity DateObject, in
       which case it is treated as 0 (such instants are at :00). *)
    c = Quiet @ Check[
      DateValue[dd, {"Year", "Month", "Day", "Hour", "Minute"}], $Failed];
    If[!ListQ[c] || Length[c] =!= 5, Return[False]];
    {yr, mo, day, hr, mi} = c;
    se = Quiet @ Check[DateValue[dd, "Second"], 0];
    se = If[NumberQ[se], Round[se], 0];
    wd = Quiet @ Check[DateString[dd, "DayName"], ""];
    iSVATFieldMatch[fr["Year"], yr] && iSVATFieldMatch[fr["Month"], mo] &&
    iSVATFieldMatch[fr["Day"], day] && iSVATFieldMatch[fr["Weekday"], wd] &&
    iSVATFieldMatch[fr["Hour"], hr] && iSVATFieldMatch[fr["Minute"], mi] &&
    iSVATFieldMatch[fr["Second"], se]];

iSVATIntervalOkQ[interval_, d_, tz_] :=
  Module[{unit, every, anchorD, weeks},
    If[!AssociationQ[interval], Return[True]];
    unit = Lookup[interval, "Unit", "Weeks"];
    every = Lookup[interval, "Every", 1];
    If[unit =!= "Weeks" || !IntegerQ[every] || every <= 1, Return[True]];
    anchorD = iSVATToDate[Lookup[interval, "AnchorDate", Null]];
    If[anchorD === $Failed, Return[True]];
    weeks = Round[(AbsoluteTime[DateObject[d, TimeZone -> tz]] -
        AbsoluteTime[anchorD]) / (7.*86400)];
    Mod[weeks, every] === 0];

iSVATCalendarFires[schedule_, fromA_, toA_, maxFires_] :=
  Module[{tz, fr, granU, fires = {}, cap = 100000, n = 0, cur, curA, interval},
    tz = Lookup[schedule, "TimeZone", "Asia/Tokyo"];
    fr = iSVATResolveFields[Lookup[schedule, "Fields", <||>]];
    interval = Lookup[schedule, "Interval", Missing[]];
    granU = If[iSVATNeedsSecondGran[fr], "Second", "Minute"];
    cur = Quiet @ Check[DateObject[fromA, granU, TimeZone -> tz], $Failed];
    If[cur === $Failed, Return[<|"FireTimes" -> {}, "Capped" -> False|>]];
    While[True,
      curA = AbsoluteTime[cur];
      If[curA > toA || n >= cap || Length[fires] >= maxFires, Break[]];
      If[curA > fromA && iSVATInstantMatchQ[fr, cur, tz] &&
         iSVATIntervalOkQ[interval, cur, tz],
        AppendTo[fires, iSVATIso[cur]]];
      cur = DatePlus[cur, {1, granU}];
      n++];
    <|"FireTimes" -> fires, "Capped" -> (n >= cap)|>];

iSVATAfterSeconds[a_] :=
  If[!AssociationQ[a], $Failed,
    Module[{q = Lookup[a, "Quantity", Null], u = Lookup[a, "Unit", "Seconds"], mult},
      mult = Lookup[<|"Seconds" -> 1, "Minutes" -> 60, "Hours" -> 3600,
        "Days" -> 86400, "Weeks" -> 604800|>, u, $Failed];
      If[NumberQ[q] && NumberQ[mult], q*mult, $Failed]]];

iSVATScheduleMatchImpl[schedule_Association, fromA_, toA_, maxFires_] :=
  Module[{kind = Lookup[schedule, "Kind", Null], dt, a, anchor, secs, f},
    Switch[kind,
      "Alarm",
        dt = iSVATToDate[Lookup[schedule, "DateTime", Null]];
        If[dt === $Failed,
          Return[<|"Matched" -> False, "FireTimes" -> {}, "Capped" -> False,
            "Notes" -> {"AlarmDateTimeInvalid"}|>]];
        a = AbsoluteTime[dt];
        f = If[a > fromA && a <= toA, {iSVATIso[dt]}, {}];
        <|"Matched" -> (f =!= {}), "FireTimes" -> f, "Capped" -> False, "Notes" -> {}|>,
      "CalendarPattern",
        f = iSVATCalendarFires[schedule, fromA, toA, maxFires];
        <|"Matched" -> (f["FireTimes"] =!= {}), "FireTimes" -> f["FireTimes"],
          "Capped" -> f["Capped"], "Notes" -> {}|>,
      "Timer",
        anchor = iSVATToDate[Lookup[schedule, "Anchor",
          Lookup[schedule, "AnchorAt", Null]]];
        If[anchor === $Failed,
          Return[<|"Matched" -> False, "FireTimes" -> {}, "Capped" -> False,
            "Notes" -> {"TimerNeedsAnchor"}|>]];
        secs = iSVATAfterSeconds[Lookup[schedule, "After", Null]];
        If[secs === $Failed,
          Return[<|"Matched" -> False, "FireTimes" -> {}, "Capped" -> False,
            "Notes" -> {"TimerAfterInvalid"}|>]];
        a = AbsoluteTime[anchor] + secs;
        f = If[a > fromA && a <= toA, {iSVATIso[DateObject[a]]}, {}];
        <|"Matched" -> (f =!= {}), "FireTimes" -> f, "Capped" -> False, "Notes" -> {}|>,
      "Cron",
        If[AssociationQ[Lookup[schedule, "NormalizedTo", Null]],
          iSVATScheduleMatchImpl[schedule["NormalizedTo"], fromA, toA, maxFires],
          <|"Matched" -> False, "FireTimes" -> {}, "Capped" -> False,
            "Notes" -> {"CronNotNormalized"}|>],
      _,
        <|"Matched" -> False, "FireTimes" -> {}, "Capped" -> False,
          "Notes" -> {"UnknownScheduleKind"}|>]];

SourceVaultAutoTriggerScheduleMatch[schedule_Association, lastCheck_, now_] :=
  Module[{fromD = iSVATToDate[lastCheck], toD = iSVATToDate[now]},
    If[fromD === $Failed || toD === $Failed,
      Return[<|"Matched" -> False, "FireTimes" -> {}, "Capped" -> False,
        "Notes" -> {"BadDateInput"}|>]];
    iSVATScheduleMatchImpl[schedule, AbsoluteTime[fromD], AbsoluteTime[toD], Infinity]];

Options[SourceVaultAutoTriggerNextFire] = {"HorizonDays" -> 366};

SourceVaultAutoTriggerNextFire[schedule_Association, from_, opts : OptionsPattern[]] :=
  Module[{fromD = iSVATToDate[from], horizon = OptionValue["HorizonDays"], fromA, m},
    If[fromD === $Failed, Return[Missing["BadDateInput"]]];
    fromA = AbsoluteTime[fromD];
    m = iSVATScheduleMatchImpl[schedule, fromA, fromA + horizon*86400., 1];
    If[TrueQ[m["Matched"]] && m["FireTimes"] =!= {},
      First[m["FireTimes"]], Missing["NoFireWithinHorizon"]]];

(* ============================================================
   Condition matching (spec 5). READ-ONLY. Boolean combinators +
   SourceVaultEvent atom. Bridges the spec's URI / {Updated,...}
   vocabulary onto the actual log's SourceId / {VersionedUpdate,...}.
   ============================================================ *)

(* spec EventType -> actual source-events.jsonl EventType(s). The log today
   emits VersionedUpdate / Retraction (SourceVault.wl); the rest are forward-
   compatible names that simply never match until a producer emits them. An
   unmapped type falls through to itself, so a literal actual type also works. *)
iSVATMapEventType[t_] :=
  Lookup[<|
    "Updated" -> {"VersionedUpdate"},
    "Ingested" -> {"VersionedUpdate"},
    "Deleted" -> {"SourceDeletion", "Retraction"},
    "Retracted" -> {"Retraction"},
    "MetadataChanged" -> {"SchemaChange"},
    "ClaimChanged" -> {"ClaimChanged"},
    "RegistryChanged" -> {"RegistryChanged"}|>, t, {t}];

If[!ValueQ[SourceVaultAutoTriggerSourceIdResolver],
  SourceVaultAutoTriggerSourceIdResolver = Automatic];

(* No built-in sv:// URI -> SourceId map exists yet (URI is the canonical
   cross-environment key, SourceId is the internal/per-machine key the event
   log uses). A producer can wire SourceVaultAutoTriggerSourceIdResolver; until
   then a URI atom matches an event only if the event itself carries that URI. *)
iSVATDefaultURIToSourceId[uri_] := Missing["NoDefaultResolver"];

(* opt-in producer-side resolver: map a canonical sv:// URI -> SourceId via the
   SourceVault sources listing (rows carry both URI and Id/SourceId). Not the
   default (a full sources scan per resolution is not free, and a row Id is not
   guaranteed to equal the event-log SourceId for every Kind); enable it with
     SourceVaultAutoTriggerSourceIdResolver = SourceVaultAutoTriggerSourcesURIResolver
   after confirming the mapping holds for your vault. *)
SourceVaultAutoTriggerSourcesURIResolver[uri_String] :=
  Module[{rows, match, sid},
    If[Length[Names["SourceVault`SourceVaultSources"]] == 0,
      Return[Missing["NoSourcesFn"]]];
    rows = Quiet @ Check[SourceVault`SourceVaultSources["", "Format" -> "Rows"], $Failed];
    If[!ListQ[rows], Return[Missing["SourcesUnavailable"]]];
    match = SelectFirst[rows, Lookup[#, "URI", ""] === uri &, Missing[]];
    If[!AssociationQ[match], Return[Missing["URINotFound"]]];
    sid = Lookup[match, "SourceId", Lookup[match, "Id", Missing[]]];
    If[StringQ[sid], sid, Missing["NoSourceId"]]];

iSVATResolveURIToSourceId[uri_] :=
  Module[{resolver = SourceVaultAutoTriggerSourceIdResolver, r},
    If[!StringQ[uri], Return[Missing["NoURI"]]];
    r = If[resolver === Automatic, iSVATDefaultURIToSourceId[uri],
      Quiet @ Check[resolver[uri], Missing["ResolverFailed"]]];
    If[StringQ[r], r, Missing["URIUnresolved"]]];

(* events appended AFTER the watermark EventId (append-only order) *)
iSVATEventsSince[events_List, wm_] :=
  If[!StringQ[wm], events,
    Module[{ids = (Lookup[#, "EventId", ""] &) /@ events, pos},
      pos = FirstPosition[ids, wm, Missing[], {1}];
      If[MissingQ[pos], events, Drop[events, pos[[1]]]]]];

iSVATResolveEvents[ctx_Association] :=
  Module[{ev = Lookup[ctx, "Events", Automatic]},
    If[ListQ[ev], Return[ev]];
    If[Length[Names["SourceVault`SourceVaultSourceEvents"]] > 0,
      ev = Quiet @ Check[ToExpression["SourceVault`SourceVaultSourceEvents"][], {}],
      ev = {}];
    If[ListQ[ev], ev, {}]];

iSVATEventAtomMatch[atom_Association, ctx_Association] :=
  Module[{events, sid, uri, resolvedSid, wm, windowed, condType, actualTypes,
          matched, notes = {}},
    events = iSVATResolveEvents[ctx];
    sid = Lookup[atom, "SourceId", Missing[]];
    uri = Lookup[atom, "URI", Missing[]];
    (* reconcile canonical URI -> internal SourceId (the log keys by SourceId) *)
    resolvedSid = If[!StringQ[sid] && StringQ[uri],
      iSVATResolveURIToSourceId[uri], Missing[]];
    If[!StringQ[sid] && StringQ[uri] && !StringQ[resolvedSid],
      AppendTo[notes, "URIUnresolved:matchByEventURIFieldOnly"]];
    wm = Lookup[ctx, "WatermarkEventId", Lookup[atom, "SinceEventId", Missing[]]];
    windowed = iSVATEventsSince[events, wm];
    condType = Lookup[atom, "EventType", "Updated"];
    actualTypes = iSVATMapEventType[condType];
    matched = AnyTrue[windowed,
      Function[e,
        Module[{esid = Lookup[e, "SourceId", ""], euri = Lookup[e, "URI", ""],
                srcOk, typeOk},
          srcOk = Which[
            StringQ[sid], esid === sid,                 (* explicit SourceId *)
            StringQ[resolvedSid], esid === resolvedSid,  (* URI resolved to SourceId *)
            StringQ[uri], euri === uri,                  (* event carries URI (fwd-compat) *)
            True, True];                                 (* no source filter -> any *)
          typeOk = condType === All ||
            MemberQ[actualTypes, Lookup[e, "EventType", ""]] ||
            Lookup[e, "EventType", ""] === condType;
          srcOk && typeOk]]];
    <|"Matched" -> matched, "Notes" -> notes|>];

iSVATAtomMatch[atom_Association, ctx_Association] :=
  Switch[Lookup[atom, "Atom", ""],
    "SourceVaultEvent", iSVATEventAtomMatch[atom, ctx],
    "SourceVaultPredicate",
      <|"Matched" -> False, "Notes" -> {"AtomDeferred:SourceVaultPredicate"}|>,
    "OrchestratorEvent",
      <|"Matched" -> False, "Notes" -> {"AtomDeferred:OrchestratorEvent"}|>,
    "ApprovalState",
      <|"Matched" -> False, "Notes" -> {"AtomDeferred:ApprovalState"}|>,
    "QueueState",
      <|"Matched" -> False, "Notes" -> {"AtomDeferred:QueueState"}|>,
    _, <|"Matched" -> False, "Notes" -> {"UnknownAtom"}|>];

iSVATCombineNotes[rs_List] := Flatten[(#["Notes"] &) /@ rs];

iSVATCondImpl[cond_, ctx_Association] :=
  Which[
    !AssociationQ[cond],
      <|"Matched" -> False, "Notes" -> {"ConditionNotAssociation"}|>,
    KeyExistsQ[cond, "AllOf"],
      With[{rs = (iSVATCondImpl[#, ctx] &) /@ Lookup[cond, "AllOf", {}]},
        <|"Matched" -> AllTrue[rs, TrueQ[#["Matched"]] &],
          "Notes" -> iSVATCombineNotes[rs]|>],
    KeyExistsQ[cond, "AnyOf"],
      With[{rs = (iSVATCondImpl[#, ctx] &) /@ Lookup[cond, "AnyOf", {}]},
        <|"Matched" -> AnyTrue[rs, TrueQ[#["Matched"]] &],
          "Notes" -> iSVATCombineNotes[rs]|>],
    KeyExistsQ[cond, "Not"],
      With[{r = iSVATCondImpl[Lookup[cond, "Not", <||>], ctx]},
        <|"Matched" -> !TrueQ[r["Matched"]], "Notes" -> r["Notes"]|>],
    KeyExistsQ[cond, "Atom"], iSVATAtomMatch[cond, ctx],
    True, <|"Matched" -> False, "Notes" -> {"UnknownConditionNode"}|>];

SourceVaultAutoTriggerConditionMatch[condition_Association, context_Association : <||>] :=
  iSVATCondImpl[condition, context];

(* ============================================================
   Diagnostics gate (spec 3.3). Judgment only; no dispatch.
   Component-scoped + machine-local doctor (safe fallback while
   the multi-PC rollup / aggregator is not yet wired).
   ============================================================ *)

(* backend-aware default: SubkernelAsync-dispatched targets consume the
   SUBPROCESS pool, main-kernel / WolframScriptProcess targets the PROCESS
   pool. So the gate checks the resource the target actually needs, instead
   of always requiring the (scarce) process pool. *)
iSVATDefaultRequiredComponents[spec_Association] :=
  Switch[Lookup[Lookup[spec, "Target", <||>], "TargetType", ""],
    "PureComputation", {"SubprocessPool"},
    "PromptRoute", {"LicensePool"},
    (* workflows run in the MAIN kernel via ClaudeRunWorkflow Async (ride the
       shared tick, non-blocking between steps); they do NOT consume a new
       process / subprocess slot, so no scarce-pool requirement by default.
       FE-freeze is handled by FE-required gating + async-LLM handlers, not
       by the resource gate. A workflow that spawns kernels / processes should
       declare RequiredComponents explicitly in its DiagnosticsPolicy. *)
    "WorkflowTemplate" | "WorkflowRoute", {},
    _, {"LicensePool"}];

iSVATGateRequiredComponents[spec_Association] :=
  Module[{dp = Lookup[spec, "DiagnosticsPolicy", <||>], rc},
    rc = Lookup[dp, "RequiredComponents", Automatic];
    If[ListQ[rc], rc, iSVATDefaultRequiredComponents[spec]]];

iSVATResolveDoctor[context_Association] :=
  Module[{d = Lookup[context, "Doctor", Automatic]},
    If[AssociationQ[d], Return[d]];
    If[Length[Names["SourceVault`SourceVaultDiagnosticsLightweightDoctor"]] > 0,
      d = Quiet @ Check[
        ToExpression["SourceVault`SourceVaultDiagnosticsLightweightDoctor"][], $Failed],
      d = $Failed];
    If[AssociationQ[d], d, $Failed]];

SourceVaultAutoTriggerDiagnosticsGate[spec_Association, context_Association : <||>] :=
  Module[{dp, requireReady, requiredHealth, reqComps, doctor, comp, blocking,
          exempt, allowed, reason},
    dp = Lookup[spec, "DiagnosticsPolicy", <||>];
    requireReady = TrueQ[Lookup[dp, "RequireDiagnosticsReady", True]];
    requiredHealth = Lookup[dp, "RequiredHealth", "OK"];
    exempt = TrueQ[Lookup[context, "Exempt", False]] ||
      Lookup[spec, "CreatedBy", ""] === "System";
    If[exempt,
      Return[<|"Allowed" -> True, "Reason" -> "Exempt(SystemDoctorWorkflow)",
        "RequiredComponents" -> {}, "BlockingComponents" -> {}|>]];
    If[!requireReady,
      Return[<|"Allowed" -> True, "Reason" -> "DiagnosticsGateDisabled",
        "RequiredComponents" -> {}, "BlockingComponents" -> {}|>]];
    doctor = iSVATResolveDoctor[context];
    If[doctor === $Failed,
      Return[<|"Allowed" -> False, "Reason" -> "DiagnosticsNotReady:DoctorUnavailable",
        "RequiredComponents" -> iSVATGateRequiredComponents[spec],
        "BlockingComponents" -> {"Doctor"}|>]];
    reqComps = iSVATGateRequiredComponents[spec];
    comp = Lookup[doctor, "ComponentHealth", <||>];
    blocking = Select[reqComps,
      Function[c,
        Module[{h = Lookup[Lookup[comp, c, <||>], "Health", "Missing"]},
          Which[
            h === "Missing", True,                       (* unverifiable -> block *)
            requiredHealth === "DegradedAccepted", h === "Failing",
            True, h =!= "OK"]]]];
    allowed = (blocking === {});
    reason = If[allowed, "Allowed",
      "DiagnosticsNotReady:" <> StringRiffle[blocking, ","]];
    <|"Allowed" -> allowed, "Reason" -> reason,
      "RequiredComponents" -> reqComps, "BlockingComponents" -> blocking,
      "RequiredHealth" -> requiredHealth,
      "DoctorGlobalHealth" -> Lookup[doctor, "GlobalHealth", Missing[]]|>];

(* ============================================================
   Per-trigger evaluation (spec 11.1 decision pipeline, WITHOUT
   dispatch). Pure composition of the prior checks. Builds a job
   record on full pass; never executes it.
   ============================================================ *)

iSVATOwnerOkQ[owner_, machineTag_] :=
  Module[{mode, tag},
    If[!AssociationQ[owner], Return[True]];
    mode = Lookup[owner, "Mode", "OwnerMachine"];
    Which[
      mode === "OwnerMachine",
        tag = Lookup[owner, "OwnerMachineTag", Automatic];
        (tag === Automatic) || (!StringQ[tag]) || (tag === machineTag),
      mode === "Lease", True,   (* lease evaluated at dispatch (best-effort) *)
      True, True]];

iSVATDispatchSlotKey[spec_, fireTimes_] :=
  Module[{tid = Lookup[spec, "TriggerId", "?"],
          slot = If[ListQ[fireTimes] && fireTimes =!= {}, First[fireTimes], "now"]},
    ToString[tid] <> "@" <> ToString[slot]];

SourceVaultAutoTriggerEvaluateTrigger[spec_Association, context_Association : <||>] :=
  Module[{machineTag, owner, now, lastCheck, sched, schedM, cond, condM,
          gate, placement, placeMode, reqTags, fireTimes, job},
    (* 1. Enabled *)
    If[!TrueQ[Lookup[spec, "Enabled", False]],
      Return[<|"WouldFire" -> False, "Stage" -> "Enabled", "Reason" -> "NotEnabled"|>]];
    (* 2. Owner *)
    machineTag = Lookup[context, "MachineTag", iSVATMachineTag[]];
    owner = Lookup[spec, "Owner", <||>];
    If[!iSVATOwnerOkQ[owner, machineTag],
      Return[<|"WouldFire" -> False, "Stage" -> "Owner",
        "Reason" -> "NotOwnerMachine", "MachineTag" -> machineTag|>]];
    (* 3. Schedule *)
    now = Lookup[context, "Now", iSVATUTCNow[]];
    lastCheck = Lookup[context, "LastCheck", now];
    sched = Lookup[spec, "Schedule", <||>];
    schedM = SourceVaultAutoTriggerScheduleMatch[sched, lastCheck, now];
    If[!TrueQ[schedM["Matched"]],
      Return[<|"WouldFire" -> False, "Stage" -> "Schedule",
        "Reason" -> "NoScheduleMatch", "ScheduleNotes" -> schedM["Notes"]|>]];
    (* 4. Condition (absent / empty -> pass) *)
    cond = Lookup[spec, "Condition", Missing[]];
    condM = If[AssociationQ[cond] && cond =!= <||>,
      SourceVaultAutoTriggerConditionMatch[cond, context],
      <|"Matched" -> True, "Notes" -> {}|>];
    If[!TrueQ[condM["Matched"]],
      Return[<|"WouldFire" -> False, "Stage" -> "Condition",
        "Reason" -> "ConditionNotMet", "ConditionNotes" -> condM["Notes"]|>]];
    (* 5. Diagnostics gate *)
    gate = SourceVaultAutoTriggerDiagnosticsGate[spec, context];
    If[!TrueQ[gate["Allowed"]],
      Return[<|"WouldFire" -> False, "Stage" -> "DiagnosticsGate",
        "Reason" -> gate["Reason"], "Gate" -> gate|>]];
    (* 6. Placement (spec 7.2.1, dispatch-side subset): SpecificMachine must
       carry RequiredMachineTags; the tags are RECORDED ON THE JOB so any
       machine's dispatcher (jobs.jsonl is shared via the vault root) can
       decide locally whether it may execute. Building is deliberately NOT
       restricted to the executing machine: the owner machine builds the job
       even when the executor is another PC. *)
    placement = Lookup[spec, "ExecutionPlacement",
      <|"Mode" -> "EnvironmentIndependent"|>];
    If[!AssociationQ[placement],
      placement = <|"Mode" -> "EnvironmentIndependent"|>];
    placeMode = Lookup[placement, "Mode", "EnvironmentIndependent"];
    reqTags = Lookup[placement, "RequiredMachineTags", {}];
    If[!ListQ[reqTags], reqTags = {}];
    reqTags = Select[reqTags, StringQ];
    If[placeMode === "SpecificMachine" && reqTags === {},
      Return[<|"WouldFire" -> False, "Stage" -> "Placement",
        "Reason" -> "SpecificMachineRequiresMachineTags"|>]];
    (* 7. Build job (NOT dispatched) *)
    fireTimes = schedM["FireTimes"];
    job = <|
      "Type" -> "AutoTriggerJob",
      "TriggerId" -> Lookup[spec, "TriggerId", Missing[]],
      "Target" -> Lookup[spec, "Target", <||>],
      "FireTimes" -> fireTimes,
      "DispatchSlotKey" -> iSVATDispatchSlotKey[spec, fireTimes],
      "MachineTag" -> machineTag,
      "PlacementMode" -> placeMode,
      "RequiredMachineTags" -> reqTags,
      "EligibleHere" -> (placeMode =!= "SpecificMachine" ||
        MemberQ[ToLowerCase /@ reqTags, ToLowerCase[machineTag]]),
      "Priority" -> Lookup[Lookup[spec, "RunPolicy", <||>], "Priority", "Normal"],
      "Status" -> "Built",
      "BuiltAtUTC" -> iSVATUTCNow[],
      "Dispatched" -> False|>;
    <|"WouldFire" -> True, "Stage" -> "Built", "Reason" -> "AllChecksPassed",
      "Job" -> job, "ConditionNotes" -> condM["Notes"]|>];

(* ============================================================
   Tick IO wrapper (spec 11.1). Reads registry, evaluates, records
   built jobs to an append-only log, advances LastCheck state.
   NO DISPATCH / NO EXECUTION in this layer.
   ============================================================ *)

iSVATAsyncActiveQ[] :=
  If[Length[Names["ClaudeRuntime`ClaudeRuntimeAsyncActiveQ"]] > 0,
    TrueQ[Quiet @ Check[
      ToExpression["ClaudeRuntime`ClaudeRuntimeAsyncActiveQ"][], False]],
    False];

iSVATLiveEvents[] :=
  If[Length[Names["SourceVault`SourceVaultSourceEvents"]] > 0,
    Module[{e = Quiet @ Check[
        ToExpression["SourceVault`SourceVaultSourceEvents"][], {}]},
      If[ListQ[e], e, {}]],
    {}];

iSVATLoadEnabledSpecs[] :=
  Module[{dir = iSVATRegistryDir[], files, now = iSVATUTCNow[]},
    If[dir === $Failed || !DirectoryQ[dir], Return[{}]];
    files = FileNames["*.wxf", dir];
    (* AT-1: an Enabled trigger past its ExpiresAt is NOT dispatched (AC-031).
       ExpiresAt Missing/None (the pre-AT-1 default) never expires, so existing
       triggers are unaffected. *)
    Select[(Quiet @ Check[Import[#, "WXF"], $Failed] &) /@ files,
      AssociationQ[#] && TrueQ[Lookup[#, "Enabled", False]] &&
        !SourceVaultAutoTriggerExpiredQ[#, now] &]];

(* per-trigger state under a subdir (excluded from the *.wxf registry glob) *)
iSVATStatePath[id_String] :=
  Module[{dir = iSVATRegistryDir[]},
    If[dir === $Failed, $Failed,
      FileNameJoin[{dir, "state", id <> ".wxf"}]]];

iSVATLoadState[id_String] :=
  Module[{p = iSVATStatePath[id], s},
    If[p === $Failed || !FileExistsQ[p], Return[<||>]];
    s = Quiet @ Check[Import[p, "WXF"], <||>];
    If[AssociationQ[s], s, <||>]];

iSVATSaveState[id_String, state_Association] :=
  Module[{p = iSVATStatePath[id]},
    If[p === $Failed, $Failed, iSVATAtomicExportWXF[p, state]]];

(* ---- multi-machine-safe job/run logs (spec 3.1.1) ----
   jobs.jsonl / runs.jsonl were single SHARED append files; with several
   machines appending (cross-machine dispatch + a per-minute trigger) Dropbox
   produced CONFLICT COPIES and remote machines' appends were lost (observed
   2026-07-07). Fix = single-writer principle, same as machine heartbeats:
   each machine APPENDS ONLY to its own autotrigger/jobs/<machineTag>.jsonl
   (runs/<machineTag>.jsonl) and READS the union of every machine's file plus
   the legacy shared file (pre-phase1.3 history, now read-only). Cross-file
   ordering does not matter: dedup keys on DispatchSlotKey. *)

iSVATJobsLegacyPath[] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "autotrigger", "jobs.jsonl"}]]];

iSVATJobsDir[] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "autotrigger", "jobs"}]]];

iSVATJobsWritePath[] :=
  Module[{d = iSVATJobsDir[]},
    If[d === $Failed, $Failed,
      FileNameJoin[{d, iSVATMachineTag[] <> ".jsonl"}]]];

(* parse one JSONL file -> list of Associations (bad lines skipped) *)
iSVATReadJSONLFile[p_] :=
  Module[{lines},
    If[!StringQ[p] || !FileExistsQ[p], Return[{}]];
    lines = Quiet @ Check[Import[p, {"Text", "Lines"}], {}];
    If[!ListQ[lines], lines = {}];
    Select[(Quiet @ Check[Developer`ReadRawJSONString[#], $Failed] &) /@ lines,
      AssociationQ]];

iSVATReadJobs[] :=
  Module[{legacy = iSVATJobsLegacyPath[], d = iSVATJobsDir[], files},
    files = If[d =!= $Failed && DirectoryQ[d], FileNames["*.jsonl", d], {}];
    If[legacy =!= $Failed, files = Prepend[files, legacy]];
    Join @@ (iSVATReadJSONLFile /@ files)];

iSVATAppendJob[job_Association] :=
  Module[{p = iSVATJobsWritePath[], strm},
    If[p === $Failed, Return[$Failed]];
    If[iSVATEnsureDir[DirectoryName[p]] === $Failed, Return[$Failed]];
    strm = Quiet @ Check[OpenAppend[p, CharacterEncoding -> "UTF-8"], $Failed];
    If[strm === $Failed, Return[$Failed]];
    Quiet @ Check[
      WriteString[strm,
        Developer`WriteRawJSONString[job, "Compact" -> True] <> "\n"];
      Close[strm],
      Close[strm]];
    p];

Options[SourceVaultAutoTriggerTick] = {"DryRun" -> False,
  "LastCheckOverride" -> Automatic};

SourceVaultAutoTriggerTick[opts : OptionsPattern[]] :=
  Module[{dryRun, override, specs, now, mt, events, existingSlots, results = {},
          fired = {}},
    If[iSVATAsyncActiveQ[],
      Return[<|"Status" -> "DeferredAsyncActive"|>]];
    dryRun = TrueQ[OptionValue["DryRun"]];
    override = OptionValue["LastCheckOverride"];
    specs = iSVATLoadEnabledSpecs[];
    now = iSVATUTCNow[];
    mt = iSVATMachineTag[];
    events = iSVATLiveEvents[];
    existingSlots = (Lookup[#, "DispatchSlotKey", Null] &) /@ iSVATReadJobs[];
    Scan[
      Function[spec,
        Module[{tid, state, lastCheck, wm, ctx, eval, slot, dup, appended},
          tid = Lookup[spec, "TriggerId", "?"];
          state = iSVATLoadState[tid];
          lastCheck = If[StringQ[override], override,
            Lookup[state, "LastCheckAt", now]];
          wm = Lookup[state, "WatermarkEventId", Missing[]];
          ctx = <|"Now" -> now, "LastCheck" -> lastCheck, "MachineTag" -> mt,
            "Events" -> events, "WatermarkEventId" -> wm|>;
          eval = SourceVaultAutoTriggerEvaluateTrigger[spec, ctx];
          If[TrueQ[eval["WouldFire"]],
            slot = eval["Job"]["DispatchSlotKey"];
            dup = MemberQ[existingSlots, slot];
            appended = If[dryRun || dup, False,
              iSVATAppendJob[eval["Job"]] =!= $Failed];
            If[appended, AppendTo[existingSlots, slot]; AppendTo[fired, tid]];
            AppendTo[results, <|"TriggerId" -> tid, "WouldFire" -> True,
              "DispatchSlotKey" -> slot, "Appended" -> appended,
              "Duplicate" -> dup|>],
            AppendTo[results, <|"TriggerId" -> tid, "WouldFire" -> False,
              "Stage" -> eval["Stage"], "Reason" -> Lookup[eval, "Reason", ""]|>]];
          If[!dryRun,
            iSVATSaveState[tid, Append[state, "LastCheckAt" -> now]]]]],
      specs];
    <|"Status" -> "Ticked", "AtUTC" -> now, "MachineTag" -> mt,
      "Evaluated" -> Length[specs], "Fired" -> fired,
      "Results" -> results, "DryRun" -> dryRun|>];

Options[SourceVaultAutoTriggerJobQueue] = {"Status" -> All};

SourceVaultAutoTriggerJobQueue[opts : OptionsPattern[]] :=
  Module[{jobs = iSVATReadJobs[], st = OptionValue["Status"]},
    If[st === All || !StringQ[st], jobs,
      Select[jobs, Lookup[#, "Status", ""] === st &]]];

(* ============================================================
   Dispatch (spec 7.2 / 11.1). Plumbing increment: only the harmless
   self-test target "PureComputation" actually executes (in a SUBKERNEL,
   never the main kernel). Real executors are NOT wired yet. No LLM /
   FrontEnd / network / dangerous side effects.
   ============================================================ *)

$iSVATTimeoutSentinel = "iSVATTimedOut";

(* runs: same single-writer scheme as jobs (see iSVATReadJobs comment) *)
iSVATRunsLegacyPath[] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "autotrigger", "runs.jsonl"}]]];

iSVATRunsDir[] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "autotrigger", "runs"}]]];

iSVATRunsWritePath[] :=
  Module[{d = iSVATRunsDir[]},
    If[d === $Failed, $Failed,
      FileNameJoin[{d, iSVATMachineTag[] <> ".jsonl"}]]];

iSVATReadRuns[] :=
  Module[{legacy = iSVATRunsLegacyPath[], d = iSVATRunsDir[], files},
    files = If[d =!= $Failed && DirectoryQ[d], FileNames["*.jsonl", d], {}];
    If[legacy =!= $Failed, files = Prepend[files, legacy]];
    Join @@ (iSVATReadJSONLFile /@ files)];

iSVATAppendRun[run_Association] :=
  Module[{p = iSVATRunsWritePath[], strm},
    If[p === $Failed, Return[$Failed]];
    If[iSVATEnsureDir[DirectoryName[p]] === $Failed, Return[$Failed]];
    strm = Quiet @ Check[OpenAppend[p, CharacterEncoding -> "UTF-8"], $Failed];
    If[strm === $Failed, Return[$Failed]];
    Quiet @ Check[
      WriteString[strm,
        Developer`WriteRawJSONString[run, "Compact" -> True] <> "\n"];
      Close[strm],
      Close[strm]];
    p];

(* slots whose DispatchSlotKey already reached a terminal run status *)
iSVATCompletedSlots[] :=
  Module[{runs = iSVATReadRuns[]},
    DeleteDuplicates @ DeleteCases[
      (If[MemberQ[{"Completed", "Failed", "TimedOut",
            (* a workflow slot is "spoken for" once kicked off (WorkflowStarted),
               so it is not re-dispatched even before it reaches a terminal run;
               this also survives a kernel restart (run is persisted). *)
            "WorkflowStarted", "WorkflowCompleted", "WorkflowFailed",
            "WorkflowTimedOut",
            (* a catalog run is spoken for once its external process is submitted
               (it runs independently; the slot must not be re-dispatched) *)
            "CatalogRunSubmitted"},
           Lookup[#, "Status", ""]],
         Lookup[#, "DispatchSlotKey", Null], Null] &) /@ runs, Null]];

(* ---- cross-kernel dispatch claim (FE scheduler / headless service coexistence) ----
   The append-only "Claimed" run record is only a best-effort marker: two
   dispatchers on the SAME machine (interactive FE + headless service, or two
   FE sessions) both read the completed-slot set, then both append -> double
   execution (TOCTOU). The real mutex is an atomically created per-slot claim
   DIRECTORY under <root>/autotrigger/claims/: CreateDirectory of an existing
   dir fails, and directory creation is atomic on the local filesystem. Claims
   are only ever taken on the single machine the placement gate selects, so
   local-FS atomicity suffices (Dropbox sync lag cannot double-claim).
   Staleness: a holder that died between claim and submit would otherwise
   wedge the slot forever, so a claim older than $iSVATClaimTTLSeconds may be
   stolen -- the steal itself is an atomic RenameDirectory (only one stealer
   wins). Fail-open when the vault root is unavailable (matches the previous
   no-claim behavior; run-log appends fail there too). *)

If[!NumberQ[$iSVATClaimTTLSeconds], $iSVATClaimTTLSeconds = 3600];

iSVATSafeSlotName[slot_] :=
  StringReplace[ToString[slot],
    Except[LetterCharacter | DigitCharacter] .. -> "-"];

iSVATClaimsDir[] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "autotrigger", "claims"}]]];

iSVATClaimPath[slot_] :=
  Module[{d = iSVATClaimsDir[]},
    If[d === $Failed, $Failed, FileNameJoin[{d, iSVATSafeSlotName[slot]}]]];

iSVATClaimSlot[slot_String, kind_String] :=
  Module[{cd = iSVATClaimPath[slot], created, age},
    If[cd === $Failed, Return[True]];
    If[iSVATEnsureDir[DirectoryName[cd]] === $Failed, Return[True]];
    created = TrueQ @ Quiet @ Check[CreateDirectory[cd]; True, False];
    If[!created,
      (* held by someone: steal only when stale (holder died pre-submit) *)
      age = Quiet @ Check[
        AbsoluteTime[] - AbsoluteTime[FileDate[cd, "Modification"]], 0];
      If[!TrueQ[age > $iSVATClaimTTLSeconds], Return[False]];
      If[!TrueQ @ Quiet @ Check[
          RenameDirectory[cd, cd <> "-stale-" <>
            StringTake[StringReplace[CreateUUID[], "-" -> ""], 8]]; True,
          False],
        Return[False]];
      created = TrueQ @ Quiet @ Check[CreateDirectory[cd]; True, False];
      If[!created, Return[False]]];
    (* informational only; the dir itself is the mutex *)
    Quiet @ Check[
      Export[FileNameJoin[{cd, "claim.json"}], <|
        "DispatchSlotKey" -> slot, "MachineTag" -> iSVATMachineTag[],
        "PID" -> $ProcessID, "Kind" -> kind,
        "ClaimedAtUTC" -> iSVATUTCNow[]|>, "RawJSON"], Null];
    True];

iSVATReleaseClaim[slot_] :=
  Module[{cd = iSVATClaimPath[slot]},
    If[cd =!= $Failed && DirectoryQ[cd],
      Quiet @ Check[DeleteDirectory[cd, DeleteContents -> True], Null]];
    Null];

(* prune claim leftovers (released ones are deleted at finalize; this catches
   stale-* renames and claims of long-terminal slots) *)
If[!NumberQ[$iSVATClaimPruneAfterSeconds],
  $iSVATClaimPruneAfterSeconds = 7*86400];

iSVATPruneClaims[] :=
  Module[{d = iSVATClaimsDir[], dirs},
    If[d === $Failed || !DirectoryQ[d], Return[0]];
    dirs = Select[Quiet @ Check[FileNames["*", d], {}],
      Quiet @ Check[
        DirectoryQ[#] &&
          (AbsoluteTime[] - AbsoluteTime[FileDate[#, "Modification"]]) >
            $iSVATClaimPruneAfterSeconds, False] &];
    Scan[Quiet @ Check[DeleteDirectory[#, DeleteContents -> True], Null] &,
      dirs];
    Length[dirs]];

(* placement gate (spec 7.2.1): may THIS machine execute the job? jobs.jsonl
   lives in the shared vault root, so every machine's dispatcher sees every
   built job; a SpecificMachine job is executed only by a machine whose tag is
   in RequiredMachineTags (case-insensitive). SpecificMachine with NO tags is
   eligible NOWHERE (fail-safe; validation rejects such specs). Job records
   from older versions lack the tags field -> fall back to the trigger spec. *)
iSVATJobEligibleHereQ[job_Association] :=
  Module[{mode, tags, tid, spec, place},
    mode = Lookup[job, "PlacementMode", Missing[]];
    tags = Lookup[job, "RequiredMachineTags", Missing[]];
    If[mode === "SpecificMachine" && !ListQ[tags],
      tid = Lookup[job, "TriggerId", Missing[]];
      spec = If[StringQ[tid], SourceVaultGetAutoTrigger[tid], Missing[]];
      place = If[AssociationQ[spec],
        Lookup[spec, "ExecutionPlacement", <||>], <||>];
      If[!AssociationQ[place], place = <||>];
      tags = Lookup[place, "RequiredMachineTags", {}]];
    If[mode =!= "SpecificMachine", Return[True]];
    If[!ListQ[tags], tags = {}];
    MemberQ[ToLowerCase /@ Select[tags, StringQ],
      ToLowerCase[iSVATMachineTag[]]]];

(* best-effort free subprocess slots = max subprocesses - current subkernels *)
iSVATSubprocessSlotsFree[] :=
  Module[{p, max},
    If[Length[Names["SourceVault`SourceVaultDiagnosticsLicenseProbe"]] == 0,
      Return[Missing["Unknown"]]];
    p = Quiet @ Check[
      ToExpression["SourceVault`SourceVaultDiagnosticsLicenseProbe"][], $Failed];
    If[!AssociationQ[p], Return[Missing["Unknown"]]];
    max = Lookup[p, "MaxLicenseSubprocesses", Missing[]];
    If[IntegerQ[max], max - Length[Quiet @ Check[Kernels[], {}]],
      Missing["Unknown"]]];

(* best-effort free PROCESS slots (independent wolframscript / MCP / service /
   FE kernels consume this pool). The external executor used by CatalogWorkflow
   spawns an independent wolframscript process, so it needs a free PROCESS seat
   (NOT a subprocess seat). When 0, that spawn dies during startup without
   writing status/output -> a silent NotReady. Missing["Unknown"] when the
   diagnostics probe is unavailable (never block on an unknown reading). *)
iSVATProcessSeatsFree[] :=
  If[Length[Names["SourceVault`SourceVaultDiagnosticsLicenseProbe"]] == 0,
    Missing["Unknown"],
    Module[{p = Quiet @ Check[
        ToExpression["SourceVault`SourceVaultDiagnosticsLicenseProbe"][], $Failed]},
      If[AssociationQ[p], Lookup[p, "ProcessSlotsFree", Missing["Unknown"]],
        Missing["Unknown"]]]];

(* run a bounded pure computation in a subkernel; prove out-of-process by
   returning the subkernel $ProcessID. Optional Target SleepSeconds (number,
   baked in via outer With) lets a test force a timeout. *)
iSVATExecutePureComputation[job_Association, tcSeconds_] :=
  Module[{sleep, k, res, started, finished, status},
    sleep = Lookup[Lookup[job, "Target", <||>], "SleepSeconds", 0];
    If[!NumberQ[sleep], sleep = 0];
    started = iSVATUTCNow[];
    k = Quiet @ Check[LaunchKernels[1], $Failed];
    If[k === $Failed || k === {},
      Return[<|"Status" -> "Failed", "Reason" -> "SubkernelLaunchFailed",
        "Backend" -> "SubkernelAsync",
        "StartedAtUTC" -> started, "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    res = With[{s = N[sleep]},
      TimeConstrained[
        Quiet @ Check[
          ParallelEvaluate[
            (If[s > 0, Pause[s]];
             <|"Sum" -> Total[Range[1000]], "SubProcessId" -> $ProcessID|>),
            First[k]],
          $Failed],
        tcSeconds, $iSVATTimeoutSentinel]];
    Quiet @ Check[CloseKernels[k], Null];
    finished = iSVATUTCNow[];
    status = Which[
      res === $iSVATTimeoutSentinel, "TimedOut",
      res === $Failed || !AssociationQ[res], "Failed",
      True, "Completed"];
    <|"Status" -> status,
      "Result" -> If[AssociationQ[res], res, Missing["NoResult"]],
      "Backend" -> "SubkernelAsync",
      "StartedAtUTC" -> started, "FinishedAtUTC" -> finished|>];

(* cloud-safe result summary: head / length / byte count only, never the
   content (results may be private; the run log must stay metadata-only). *)
iSVATSummarizeResult[res_] :=
  <|"Head" -> ToString[Head[res]],
    "Length" -> Quiet @ Check[
      If[ListQ[res] || AssociationQ[res], Length[res], Missing["NotList"]],
      Missing[]],
    "ByteCount" -> Quiet @ Check[ByteCount[res], Missing[]]|>;

(* promptrouter is loaded AFTER this file by SourceVault.wl; check at run time *)
iSVATPromptRouterReadyQ[] :=
  Length[Names["SourceVault`SourceVaultGetPromptRoute"]] > 0 &&
  Length[DownValues[iSVPRRouteAutoExecutableQ]] > 0 &&
  Length[DownValues[iSVPRAutoExecutableQ]] > 0;

(* PromptRoute executor: reuse the EXISTING gated-execution safety
   (iSVPRRouteAutoExecutableQ + head allowlist + ReplaySafety), then
   ReleaseHold in the MAIN kernel under a time constraint. The auto-exec
   gate admits only EnvironmentIndependent + ReadOnly/SafeCreate SourceVault
   callables, so this is light and FE-safe; heavier routes are rejected by
   the gate. Record only a metadata result summary (no content). *)
iSVATExecutePromptRoute[job_Association, spec_Association, tcSeconds_] :=
  Module[{routeId, route, exprStr, held, safety, res, started, finished,
          status, dec},
    started = iSVATUTCNow[];
    If[!iSVATPromptRouterReadyQ[],
      Return[<|"Status" -> "Skipped", "Reason" -> "PromptRouterUnavailable",
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    routeId = Lookup[Lookup[job, "Target", <||>], "TargetId", Missing[]];
    If[!StringQ[routeId],
      Return[<|"Status" -> "Failed", "Reason" -> "TargetIdMissing",
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    (* Fully-qualify promptrouter PUBLIC symbols: this file loads BEFORE
       SourceVault_promptrouter, so an unqualified reference would intern in
       SourceVault`Private` (the wrong symbol) at read time. Quiet (not Check)
       so a benign message is not misread as failure. *)
    route = Quiet[SourceVault`SourceVaultGetPromptRoute[routeId]];
    If[!AssociationQ[route] || Lookup[route, "Status", ""] === "NotFound",
      Return[<|"Status" -> "Failed", "Reason" -> "RouteNotFound",
        "RouteIdUsed" -> routeId,
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    (* GATE: EnvironmentIndependent + head allowlist (promptrouter-owned) *)
    If[!TrueQ[iSVPRRouteAutoExecutableQ[route]],
      Return[<|"Status" -> "Blocked", "Reason" -> "NotAutoExecutable",
        "Backend" -> "MainKernelGated", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    (* recover expression (decrypt if encrypted) *)
    exprStr = Lookup[route, "TargetExprString", Missing[]];
    If[!StringQ[exprStr] &&
       AssociationQ[Lookup[route, "EncryptedPayload", Null]] &&
       Length[Names["SourceVault`SourceVaultDecryptPromptRoute"]] > 0,
      dec = Quiet[SourceVault`SourceVaultDecryptPromptRoute[route]];
      If[AssociationQ[dec] && Lookup[dec, "Status", ""] === "Ok",
        exprStr = Lookup[Lookup[dec, "Plaintext", <||>],
          "TargetExprString", Missing[]]]];
    If[!StringQ[exprStr],
      Return[<|"Status" -> "Failed", "Reason" -> "NoExpression",
        "Backend" -> "MainKernelGated", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    safety = Lookup[route, "ReplaySafety", "Unknown"];
    (* 複数式 (";" の直後で改行した保存式) は 1 つの CompoundExpression に畳む。
       畳まないと ReleaseHold が Sequence を返し、呼び元の Return[…] が
       Return[Null, 値] という 2 引数形に化ける (promptrouter 側と同じ規則)。 *)
    held = iSVPRParseHeld[exprStr];
    If[!MatchQ[held, _HoldComplete],
      Return[<|"Status" -> "Failed", "Reason" -> "ParseFailed",
        "Backend" -> "MainKernelGated", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    (* re-validate heads + safety immediately before eval (cf. RunPrimaryRoute) *)
    If[!(TrueQ[iSVPRAutoExecutableQ[held]] && safety === "EnvironmentIndependent"),
      Return[<|"Status" -> "Blocked", "Reason" -> "HeadOrSafetyRejected",
        "Backend" -> "MainKernelGated", "ReplaySafety" -> safety,
        "StartedAtUTC" -> started, "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    (* privacy: the head allowlist permits only ReadOnly/SafeCreate SourceVault
       callables (no cloud-send heads) and execution is LOCAL (no cloud LLM),
       so local ReleaseHold does not expose data to the cloud. *)
    (* Quiet (not Check): a benign message must not be misread as failure;
       detect genuine failure by the result shape instead. *)
    res = TimeConstrained[Quiet[ReleaseHold[held]],
      tcSeconds, $iSVATTimeoutSentinel];
    finished = iSVATUTCNow[];
    status = Which[res === $iSVATTimeoutSentinel, "TimedOut",
      MatchQ[res, $Failed | $Aborted | _Failure], "Failed",
      True, "Completed"];
    <|"Status" -> status,
      "ResultSummary" -> If[res === $iSVATTimeoutSentinel,
        Missing["TimedOut"], iSVATSummarizeResult[res]],
      "Backend" -> "MainKernelGated", "ReplaySafety" -> safety,
      "PrivacyNote" -> "LocalReadOnlyExecution:NoCloudExposure",
      "StartedAtUTC" -> started, "FinishedAtUTC" -> finished|>];

iSVATExecuteJob[job_Association, spec_Association, tcSeconds_] :=
  Module[{tt = Lookup[Lookup[job, "Target", <||>], "TargetType", ""]},
    Switch[tt,
      "PureComputation", iSVATExecutePureComputation[job, tcSeconds],
      "PromptRoute", iSVATExecutePromptRoute[job, spec, tcSeconds],
      "WorkflowRoute" | "WorkflowTemplate",
        iSVATExecuteWorkflow[job, spec, tcSeconds],
      _, <|"Status" -> "Skipped",
        "Reason" -> "ExecutorNotWired:" <> ToString[tt],
        "Backend" -> "None"|>]];

Options[SourceVaultAutoTriggerDispatchJobs] = {"DryRun" -> False,
  "MaxJobs" -> 1, "TimeConstraintSeconds" -> 30};

SourceVaultAutoTriggerDispatchJobs[opts : OptionsPattern[]] :=
  Module[{dryRun, maxJobs, tc, builtJobs, completed, pending, results = {},
          count = 0, mt},
    If[iSVATAsyncActiveQ[], Return[<|"Status" -> "DeferredAsyncActive"|>]];
    dryRun = TrueQ[OptionValue["DryRun"]];
    maxJobs = OptionValue["MaxJobs"];
    tc = OptionValue["TimeConstraintSeconds"];
    mt = iSVATMachineTag[];
    builtJobs = Select[iSVATReadJobs[], Lookup[#, "Status", ""] === "Built" &];
    completed = iSVATCompletedSlots[];
    pending = Select[builtJobs,
      !MemberQ[completed, Lookup[#, "DispatchSlotKey", Null]] &];
    Scan[
      Function[job,
        Module[{slot, tid, spec, gate, slotsFree, exec, runRec},
          If[count >= maxJobs, Return[Null]];
          slot = Lookup[job, "DispatchSlotKey", Null];
          tid = Lookup[job, "TriggerId", Null];
          spec = If[StringQ[tid], SourceVaultGetAutoTrigger[tid], Missing[]];
          If[!AssociationQ[spec],
            AppendTo[results, <|"Slot" -> slot, "Status" -> "Skipped",
              "Reason" -> "TriggerMissing"|>]; Return[Null]];
          If[!iSVATJobEligibleHereQ[job],
            AppendTo[results, <|"Slot" -> slot, "Status" -> "Skipped",
              "Reason" -> "NotEligibleMachine:SpecificMachine"|>]; Return[Null]];
          gate = SourceVaultAutoTriggerDiagnosticsGate[spec, <||>];
          If[!TrueQ[gate["Allowed"]],
            AppendTo[results, <|"Slot" -> slot, "Status" -> "Skipped",
              "Reason" -> gate["Reason"]|>]; Return[Null]];
          slotsFree = iSVATSubprocessSlotsFree[];
          If[IntegerQ[slotsFree] && slotsFree <= 0,
            AppendTo[results, <|"Slot" -> slot, "Status" -> "Deferred",
              "Reason" -> "LicenseSeatUnavailable"|>]; Return[Null]];
          count++;
          If[dryRun,
            AppendTo[results, <|"Slot" -> slot, "Status" -> "DryRun"|>];
            Return[Null]];
          (* claim (best-effort exactly-once marker) *)
          iSVATAppendRun[<|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
            "DispatchSlotKey" -> slot, "TriggerId" -> tid, "MachineTag" -> mt,
            "Status" -> "Claimed", "ClaimedAtUTC" -> iSVATUTCNow[]|>];
          exec = iSVATExecuteJob[job, spec, tc];
          runRec = Join[
            <|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
              "DispatchSlotKey" -> slot, "TriggerId" -> tid, "MachineTag" -> mt|>,
            exec];
          iSVATAppendRun[runRec];
          AppendTo[results, <|"Slot" -> slot, "Status" -> exec["Status"],
            "Run" -> runRec|>]]],
      pending];
    <|"Status" -> "Dispatched", "AtUTC" -> iSVATUTCNow[], "MachineTag" -> mt,
      "Pending" -> Length[pending], "Dispatched" -> count, "Results" -> results,
      "DryRun" -> dryRun|>];

Options[SourceVaultAutoTriggerRunHistory] = {"Status" -> All};

SourceVaultAutoTriggerRunHistory[opts : OptionsPattern[]] :=
  Module[{runs = iSVATReadRuns[], st = OptionValue["Status"]},
    If[st === All || !StringQ[st], runs,
      Select[runs, Lookup[#, "Status", ""] === st &]]];

(* ============================================================
   Non-blocking async dispatch via persistent CLEAN subkernels
   (LaunchKernels). StartProcess of wolframscript/wolfram hangs in
   this environment (fresh kernel loads FE-dependent init); subkernels
   start clean and use the subprocess pool (16), not the process pool.
   Pattern: outer With bakes (resultFile, sleep) into the ParallelSubmit
   expr -> subkernel computes in background and writes the result file
   -> the poll detects the file (FileExistsQ) without blocking and
   harvests the EvaluationObject (instant once done).
   ============================================================ *)

If[!ValueQ[$iSVATRunningJobs], $iSVATRunningJobs = <||>];
If[!ValueQ[$iSVATKernelPoolSize], $iSVATKernelPoolSize = 1];
If[!ValueQ[$iSVATOurKernels], $iSVATOurKernels = {}];

iSVATResultFilePath[slot_] :=
  Module[{root = iSVATRoot[], safe},
    If[root === $Failed, Return[$Failed]];
    safe = StringReplace[ToString[slot],
      Except[LetterCharacter | DigitCharacter] .. -> "-"];
    FileNameJoin[{root, "autotrigger", "results", safe <> ".json"}]];

iSVATEnsureKernelPool[] :=
  Quiet @ Check[
    Module[{need = $iSVATKernelPoolSize - Length[$iSVATOurKernels]},
      If[need > 0,
        $iSVATOurKernels = Join[$iSVATOurKernels, LaunchKernels[need]]];
      $iSVATOurKernels],
    $Failed];

iSVATAsyncEligibleQ[job_] :=
  MemberQ[{"PureComputation"},
    Lookup[Lookup[job, "Target", <||>], "TargetType", ""]];

iSVATSubmitJobAsync[job_Association, tc_] :=
  Module[{slot, sleep, rf, eo},
    slot = Lookup[job, "DispatchSlotKey", "?"];
    sleep = Lookup[Lookup[job, "Target", <||>], "SleepSeconds", 0];
    If[!NumberQ[sleep], sleep = 0];
    rf = iSVATResultFilePath[slot];
    If[rf === $Failed,
      Return[<|"Status" -> "Failed", "Slot" -> slot, "Reason" -> "NoResultPath"|>]];
    iSVATEnsureDir[DirectoryName[rf]];
    If[FileExistsQ[rf], Quiet @ DeleteFile[rf]];
    If[iSVATEnsureKernelPool[] === $Failed,
      Return[<|"Status" -> "Failed", "Slot" -> slot, "Reason" -> "KernelPoolFailed"|>]];
    (* outer With bakes the result path + sleep into the held submission *)
    eo = With[{f = rf, s = N[sleep]},
      ParallelSubmit[
        Module[{res},
          If[s > 0, Pause[s]];
          res = <|"Sum" -> Total[Range[1000]], "SubProcessId" -> $ProcessID|>;
          Export[f,
            Developer`WriteRawJSONString[
              <|"Status" -> "Completed",
                "ResultSummary" -> <|"Head" -> ToString[Head[res]],
                  "Sum" -> res["Sum"]|>,
                "SubProcessId" -> res["SubProcessId"]|>,
              "Compact" -> True],
            "Text"]]]];
    Quiet @ Check[Parallel`Developer`QueueRun[], Null];
    $iSVATRunningJobs[slot] = <|"EO" -> eo, "ResultFile" -> rf,
      "StartedAbs" -> AbsoluteTime[], "TimeConstraint" -> tc,
      "TriggerId" -> Lookup[job, "TriggerId", Missing[]]|>;
    <|"Status" -> "Submitted", "Slot" -> slot|>];

iSVATPollAsyncJobs[] :=
  Module[{finalized = {}},
    Quiet @ Check[Parallel`Developer`QueueRun[], Null];
    KeyValueMap[
      Function[{slot, info},
        Module[{rf = info["ResultFile"], elapsed, r},
          elapsed = AbsoluteTime[] - info["StartedAbs"];
          Which[
            FileExistsQ[rf],
              r = Quiet @ Check[
                Developer`ReadRawJSONString[Import[rf, "Text"]], $Failed];
              iSVATAppendRun[<|"Type" -> "AutoTriggerRun",
                "RunId" -> CreateUUID[], "DispatchSlotKey" -> slot,
                "TriggerId" -> info["TriggerId"], "MachineTag" -> iSVATMachineTag[],
                "Status" -> If[AssociationQ[r], Lookup[r, "Status", "Completed"], "Failed"],
                "ResultSummary" -> If[AssociationQ[r], Lookup[r, "ResultSummary", Missing[]], Missing[]],
                "SubProcessId" -> If[AssociationQ[r], Lookup[r, "SubProcessId", Missing[]], Missing[]],
                "Backend" -> "SubkernelAsync", "FinishedAtUTC" -> iSVATUTCNow[]|>];
              Quiet @ Check[WaitNext[{info["EO"]}], Null];
              Quiet @ Check[DeleteFile[rf], Null];
              AppendTo[finalized, slot],
            IntegerQ[info["TimeConstraint"]] && elapsed > info["TimeConstraint"],
              iSVATAppendRun[<|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
                "DispatchSlotKey" -> slot, "TriggerId" -> info["TriggerId"],
                "MachineTag" -> iSVATMachineTag[], "Status" -> "TimedOut",
                "Backend" -> "SubkernelAsync", "FinishedAtUTC" -> iSVATUTCNow[],
                "Note" -> "exceeded TimeConstraint; untracked (v1 no forced abort)"|>];
              AppendTo[finalized, slot],
            True, Null]]],
      $iSVATRunningJobs];
    Scan[($iSVATRunningJobs = KeyDrop[$iSVATRunningJobs, #]) &, finalized];
    <|"Finalized" -> finalized, "StillRunning" -> Keys[$iSVATRunningJobs]|>];

Options[SourceVaultAutoTriggerDispatchAsync] = {"MaxConcurrent" -> 1,
  "TimeConstraintSeconds" -> 120};

SourceVaultAutoTriggerDispatchAsync[opts : OptionsPattern[]] :=
  Module[{maxC, tc, completed, builtJobs, eligible, results = {}},
    If[iSVATAsyncActiveQ[], Return[<|"Status" -> "DeferredAsyncActive"|>]];
    maxC = OptionValue["MaxConcurrent"];
    tc = OptionValue["TimeConstraintSeconds"];
    iSVATPollAsyncJobs[];
    completed = iSVATCompletedSlots[];
    builtJobs = Select[iSVATReadJobs[], Lookup[#, "Status", ""] === "Built" &];
    eligible = Select[builtJobs,
      iSVATAsyncEligibleQ[#] && iSVATJobEligibleHereQ[#] &&
        !MemberQ[completed, Lookup[#, "DispatchSlotKey", Null]] &&
        !KeyExistsQ[$iSVATRunningJobs, Lookup[#, "DispatchSlotKey", Null]] &];
    Scan[
      Function[job,
        If[Length[$iSVATRunningJobs] < maxC,
          AppendTo[results, iSVATSubmitJobAsync[job, tc]]]],
      eligible];
    <|"Status" -> "Dispatched", "Submitted" -> Length[results],
      "Results" -> results, "Running" -> Keys[$iSVATRunningJobs]|>];

SourceVaultAutoTriggerPoll[opts : OptionsPattern[]] :=
  Module[{sub = iSVATPollAsyncJobs[], wf = iSVATPollWorkflows[]},
    Quiet @ Check[iSVATPollCatalogRuns[], Null];
    Quiet @ Check[iSVATPollRemoteWatches[], Null];
    <|"Finalized" -> Join[Lookup[sub, "Finalized", {}], Lookup[wf, "Finalized", {}]],
      "StillRunning" -> Join[Lookup[sub, "StillRunning", {}], Lookup[wf, "StillRunning", {}]],
      "Subkernel" -> sub, "Workflow" -> wf,
      "CatalogPending" -> Keys[$iSVATCatalogRunsPending],
      "RemoteWatches" -> Keys[$iSVATRemoteWatches]|>];

SourceVaultAutoTriggerRunningJobs[] :=
  KeyValueMap[
    Function[{slot, info},
      <|"Slot" -> slot, "TriggerId" -> info["TriggerId"],
        "ElapsedSeconds" -> (AbsoluteTime[] - info["StartedAbs"]),
        "TimeConstraint" -> info["TimeConstraint"]|>],
    $iSVATRunningJobs];

(* ============================================================
   Workflow executor: kick off WorkflowRoute / WorkflowTemplate
   targets on ClaudeOrchestrator NON-BLOCKING. ClaudeRunWorkflow
   ["Async"->True] rides the shared polling tick and returns
   immediately with a WorkflowId; completion is detected later by
   polling ClaudeAsyncJobInfo. Workflows run in the MAIN kernel
   (LLM / network / approval are not subkernel-safe), gated on
   LicensePool. FE-required workflows are DEFERRED (no FE ops from
   a tick - trap #30). Orchestrator symbols are referenced by their
   FULL context path (this file loads before the orchestrator).
   ============================================================ *)

If[!ValueQ[$iSVATRunningWorkflows], $iSVATRunningWorkflows = <||>];
If[!ValueQ[SourceVaultAutoTriggerWorkflowResolver],
  SourceVaultAutoTriggerWorkflowResolver = Automatic];

(* resolve an orchestrator workflow symbol by full path, requiring it to be
   actually DEFINED (DownValues) so an interned-but-undefined symbol -> $Failed *)
iSVATOrchestratorSym[base_String] :=
  Module[{full = "ClaudeOrchestrator`Workflow`" <> base},
    If[Length[Names[full]] > 0,
      With[{s = Symbol[full]},   (* DownValues is HoldAll: evaluate Symbol first *)
        If[Length[DownValues[s]] > 0, s, $Failed]],
      $Failed]];

(* orchestrator entry points Throw[$Failed, tag] on bad input (e.g. unknown
   wid); Check catches messages, NOT Throw, so wrap calls to swallow both. *)
SetAttributes[iSVATCatchOrch, HoldFirst];
iSVATCatchOrch[expr_] := Quiet @ Catch[Check[expr, $Failed], _, ($Failed &)];

iSVATOrchestratorReadyQ[] := iSVATOrchestratorSym["ClaudeRunWorkflow"] =!= $Failed;

iSVATWorkflowTargetQ[job_] :=
  MemberQ[{"WorkflowRoute", "WorkflowTemplate"},
    Lookup[Lookup[job, "Target", <||>], "TargetType", ""]];

iSVATWorkflowFERequiredQ[spec_Association] :=
  TrueQ[Lookup[Lookup[spec, "ExecutionPolicy", <||>], "FrontendRequired", False]] ||
  TrueQ[Lookup[Lookup[spec, "Target", <||>], "FrontendRequired", False]];

(* default template resolver: a catalog record may carry an inline executable
   "WorkflowSpec" (Association) or a pre-created "WorkflowId" (String); otherwise
   the template lives in a notebook and cannot be run from a tick without the FE. *)
iSVATDefaultWorkflowResolve[slug_String] :=
  Module[{rec},
    If[Length[Names["SourceVault`SourceVaultWorkflowCatalogRecord"]] == 0,
      Return[$Failed]];
    rec = Quiet @ Check[SourceVault`SourceVaultWorkflowCatalogRecord[slug], $Failed];
    If[!AssociationQ[rec], Return[$Failed]];
    Which[
      StringQ[Lookup[rec, "WorkflowId", Null]], rec["WorkflowId"],
      AssociationQ[Lookup[rec, "WorkflowSpec", Null]], rec["WorkflowSpec"],
      True, $Failed]];

(* spec -> <|"Status"->"Resolved","WorkflowId"->..|>
        | <|"Status"->"Spec","Spec"->..|>
        | <|"Status"->"Unresolved","Reason"->..|>  *)
iSVATResolveWorkflow[spec_Association] :=
  Module[{target = Lookup[spec, "Target", <||>], tt, tid, r, resolver},
    tt = Lookup[target, "TargetType", ""];
    Which[
      StringQ[Lookup[target, "WorkflowId", Null]],
        Return[<|"Status" -> "Resolved", "WorkflowId" -> target["WorkflowId"]|>],
      AssociationQ[Lookup[target, "WorkflowSpec", Null]],
        Return[<|"Status" -> "Spec", "Spec" -> target["WorkflowSpec"]|>]];
    tid = Lookup[target, "TargetId", Missing[]];
    If[!StringQ[tid],
      Return[<|"Status" -> "Unresolved", "Reason" -> "TargetIdMissing"|>]];
    Switch[tt,
      "WorkflowRoute",
        <|"Status" -> "Resolved", "WorkflowId" -> tid|>,  (* TargetId is an existing wid *)
      "WorkflowTemplate",
        resolver = SourceVaultAutoTriggerWorkflowResolver;
        r = If[resolver === Automatic, iSVATDefaultWorkflowResolve[tid],
              Quiet @ Check[resolver[tid], $Failed]];
        Which[
          StringQ[r], <|"Status" -> "Resolved", "WorkflowId" -> r|>,
          AssociationQ[r], <|"Status" -> "Spec", "Spec" -> r|>,
          True, <|"Status" -> "Unresolved",
            "Reason" -> "WorkflowTemplateUnresolved:NoExecutableSpec"|>],
      _, <|"Status" -> "Unresolved", "Reason" -> "NotAWorkflowTarget"|>]];

(* adapter (spec 12.2): kick off an existing wid non-blocking *)
SourceVaultStartWorkflowForAutoTrigger[wid_String, metadata_Association : <||>] :=
  Module[{runFn, res},
    runFn = iSVATOrchestratorSym["ClaudeRunWorkflow"];
    If[runFn === $Failed,
      Return[<|"Status" -> "Skipped", "Reason" -> "OrchestratorUnavailable",
        "Backend" -> "None"|>]];
    res = iSVATCatchOrch[runFn[wid, "Async" -> True]];
    If[!AssociationQ[res],
      Return[<|"Status" -> "Failed", "Reason" -> "RunWorkflowFailed",
        "WorkflowId" -> wid, "Backend" -> "Orchestrator"|>]];
    <|"Status" -> "WorkflowStarted",
      "WorkflowId" -> Lookup[res, "WorkflowId", wid],
      "PollKey" -> Lookup[res, "PollKey", Missing[]],
      "OrchestratorStatus" -> Lookup[res, "Status", Missing[]],
      "Backend" -> "Orchestrator"|>];

(* adapter: instantiate a net from a spec, then kick off *)
SourceVaultStartWorkflowForAutoTrigger[spec_Association, metadata_Association : <||>] :=
  Module[{createFn, wid},
    createFn = iSVATOrchestratorSym["ClaudeCreateWorkflowNet"];
    If[createFn === $Failed,
      Return[<|"Status" -> "Skipped", "Reason" -> "OrchestratorUnavailable",
        "Backend" -> "None"|>]];
    wid = iSVATCatchOrch[createFn[spec]];
    If[!StringQ[wid],
      Return[<|"Status" -> "Failed", "Reason" -> "CreateWorkflowNetFailed",
        "Backend" -> "Orchestrator"|>]];
    SourceVaultStartWorkflowForAutoTrigger[wid, metadata]];

(* executor entry: resolve target, FE-gate, kick off, track. Returns
   immediately (WorkflowStarted); completion is recorded by the poll.
   NOTE: AutoTrigger provenance metadata is recorded on the run record and
   passed to the adapter; binding it into the net's input token/context
   packet (spec 12.2) is best-effort and deferred to a follow-up. *)
iSVATExecuteWorkflow[job_Association, spec_Association, tcSeconds_] :=
  Module[{started = iSVATUTCNow[], resolved, metadata, kick, wid},
    If[!iSVATOrchestratorReadyQ[],
      Return[<|"Status" -> "Skipped", "Reason" -> "OrchestratorUnavailable",
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    If[iSVATWorkflowFERequiredQ[spec],
      Return[<|"Status" -> "Deferred", "Reason" -> "FrontendRequired",
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    resolved = iSVATResolveWorkflow[spec];
    If[Lookup[resolved, "Status", ""] === "Unresolved",
      Return[<|"Status" -> "Skipped",
        "Reason" -> Lookup[resolved, "Reason", "Unresolved"],
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    metadata = <|"RunMode" -> "AutoTrigger",
      "TriggerId" -> Lookup[job, "TriggerId", Missing[]],
      "JobId" -> Lookup[job, "DispatchSlotKey", Missing[]],
      "DispatchSlotKey" -> Lookup[job, "DispatchSlotKey", Missing[]],
      "ExecutionPolicy" -> Lookup[spec, "ExecutionPolicy", <||>],
      "SafetyPolicy" -> Lookup[spec, "SafetyPolicy", <||>]|>;
    kick = Switch[Lookup[resolved, "Status", ""],
      "Resolved",
        SourceVaultStartWorkflowForAutoTrigger[resolved["WorkflowId"], metadata],
      "Spec",
        SourceVaultStartWorkflowForAutoTrigger[resolved["Spec"], metadata],
      _, <|"Status" -> "Skipped", "Reason" -> "Unresolved"|>];
    wid = Lookup[kick, "WorkflowId", Missing[]];
    If[Lookup[kick, "Status", ""] === "WorkflowStarted" && StringQ[wid],
      $iSVATRunningWorkflows[wid] = <|"WorkflowId" -> wid,
        "TriggerId" -> Lookup[job, "TriggerId", Missing[]],
        "DispatchSlotKey" -> Lookup[job, "DispatchSlotKey", Missing[]],
        "StartedAbs" -> AbsoluteTime[], "TimeConstraint" -> tcSeconds|>];
    Join[kick, <|"StartedAtUTC" -> started, "FinishedAtUTC" -> iSVATUTCNow[]|>]];

(* map ClaudeAsyncJobInfo -> our terminal run status (Missing if not terminal) *)
iSVATWorkflowTerminalStatus[info_Association] :=
  Module[{st = Lookup[info, "Status", ""], tr = ToString[Lookup[info, "TerminationReason", ""]]},
    Which[
      st =!= "Completed", Missing["NotTerminal"],
      StringContainsQ[ToLowerCase[tr], "fail" | "error" | "abort"], "WorkflowFailed",
      True, "WorkflowCompleted"]];

If[!ValueQ[$iSVATWorkflowNotFoundGraceSeconds], $iSVATWorkflowNotFoundGraceSeconds = 15];

iSVATPollWorkflows[] :=
  Module[{finalized = {}, infoFn = iSVATOrchestratorSym["ClaudeAsyncJobInfo"], mt = iSVATMachineTag[]},
    If[infoFn === $Failed,
      Return[<|"Finalized" -> {}, "StillRunning" -> Keys[$iSVATRunningWorkflows]|>]];
    KeyValueMap[
      Function[{wid, rec},
        Module[{info, term, elapsed, base},
          elapsed = AbsoluteTime[] - rec["StartedAbs"];
          info = iSVATCatchOrch[infoFn[wid]];
          If[!AssociationQ[info], info = <|"Status" -> "NotFound"|>];
          term = iSVATWorkflowTerminalStatus[info];
          base = <|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
            "DispatchSlotKey" -> rec["DispatchSlotKey"], "TriggerId" -> rec["TriggerId"],
            "MachineTag" -> mt, "WorkflowId" -> wid, "Backend" -> "Orchestrator",
            "FinishedAtUTC" -> iSVATUTCNow[]|>;
          Which[
            StringQ[term],
              iSVATAppendRun[Join[base, <|"Status" -> term,
                "TerminationReason" -> Lookup[info, "TerminationReason", Missing[]],
                "Steps" -> Lookup[info, "Steps", Missing[]]|>]];
              AppendTo[finalized, wid],
            Lookup[info, "Status", ""] === "NotFound" &&
              elapsed > $iSVATWorkflowNotFoundGraceSeconds,
              (* job entry gone after a grace period: assume done/cleaned *)
              iSVATAppendRun[Join[base, <|"Status" -> "WorkflowCompleted",
                "Note" -> "AsyncJobInfo NotFound after grace (assumed completed/cleaned)"|>]];
              AppendTo[finalized, wid],
            IntegerQ[rec["TimeConstraint"]] && elapsed > rec["TimeConstraint"],
              iSVATAppendRun[Join[base, <|"Status" -> "WorkflowTimedOut",
                "Note" -> "exceeded TimeConstraint; left running in orchestrator (v1 no forced cancel)"|>]];
              AppendTo[finalized, wid],
            True, Null]]],
      $iSVATRunningWorkflows];
    Scan[($iSVATRunningWorkflows = KeyDrop[$iSVATRunningWorkflows, #]) &, finalized];
    <|"Finalized" -> finalized, "StillRunning" -> Keys[$iSVATRunningWorkflows]|>];

Options[SourceVaultAutoTriggerDispatchWorkflows] = {"MaxConcurrent" -> 1,
  "TimeConstraintSeconds" -> 600};

SourceVaultAutoTriggerDispatchWorkflows[opts : OptionsPattern[]] :=
  Module[{maxC, tc, completed, builtJobs, eligible, results = {}, mt = iSVATMachineTag[]},
    If[iSVATAsyncActiveQ[], Return[<|"Status" -> "DeferredAsyncActive"|>]];
    If[!iSVATOrchestratorReadyQ[], Return[<|"Status" -> "OrchestratorUnavailable"|>]];
    maxC = OptionValue["MaxConcurrent"];
    tc = OptionValue["TimeConstraintSeconds"];
    iSVATPollWorkflows[];
    completed = iSVATCompletedSlots[];
    builtJobs = Select[iSVATReadJobs[], Lookup[#, "Status", ""] === "Built" &];
    eligible = Select[builtJobs,
      iSVATWorkflowTargetQ[#] && iSVATJobEligibleHereQ[#] &&
        !MemberQ[completed, Lookup[#, "DispatchSlotKey", Null]] &];
    Scan[
      Function[job,
        Module[{slot, tid, spec, gate, exec},
          If[Length[$iSVATRunningWorkflows] >= maxC, Return[Null]];
          slot = Lookup[job, "DispatchSlotKey", Null];
          tid = Lookup[job, "TriggerId", Null];
          spec = If[StringQ[tid], SourceVaultGetAutoTrigger[tid], Missing[]];
          If[!AssociationQ[spec],
            AppendTo[results, <|"Slot" -> slot, "Status" -> "Skipped",
              "Reason" -> "TriggerMissing"|>]; Return[Null]];
          gate = SourceVaultAutoTriggerDiagnosticsGate[spec, <||>];
          If[!TrueQ[gate["Allowed"]],
            AppendTo[results, <|"Slot" -> slot, "Status" -> "Skipped",
              "Reason" -> gate["Reason"]|>]; Return[Null]];
          (* claim (best-effort exactly-once marker) *)
          iSVATAppendRun[<|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
            "DispatchSlotKey" -> slot, "TriggerId" -> tid, "MachineTag" -> mt,
            "Status" -> "Claimed", "ClaimedAtUTC" -> iSVATUTCNow[]|>];
          exec = iSVATExecuteWorkflow[job, spec, tc];
          iSVATAppendRun[Join[
            <|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
              "DispatchSlotKey" -> slot, "TriggerId" -> tid, "MachineTag" -> mt|>,
            exec]];
          AppendTo[results, <|"Slot" -> slot, "Status" -> exec["Status"],
            "WorkflowId" -> Lookup[exec, "WorkflowId", Missing[]],
            "Reason" -> Lookup[exec, "Reason", Missing[]]|>]]],
      eligible];
    <|"Status" -> "Dispatched", "AtUTC" -> iSVATUTCNow[], "MachineTag" -> mt,
      "Submitted" -> Length[results], "Results" -> results,
      "RunningWorkflows" -> Keys[$iSVATRunningWorkflows]|>];

SourceVaultAutoTriggerRunningWorkflows[] :=
  KeyValueMap[
    Function[{wid, rec},
      <|"WorkflowId" -> wid, "TriggerId" -> rec["TriggerId"],
        "DispatchSlotKey" -> rec["DispatchSlotKey"],
        "ElapsedSeconds" -> (AbsoluteTime[] - rec["StartedAbs"]),
        "TimeConstraint" -> rec["TimeConstraint"]|>],
    $iSVATRunningWorkflows];

(* ============================================================
   CatalogWorkflow: run a generated *catalog* workflow (a slug from the
   SourceVault workflow list) on a CHOSEN machine. The panel's own local
   run uses SourceVaultRunWorkflowAsync (external process on THIS PC); to
   run on ANOTHER PC we enqueue a SpecificMachine job here, and the target
   PC's scheduler picks it up via the same placement gate that governs
   auto-triggers and executes SourceVaultRunWorkflowAsync locally there.
   This is a DIFFERENT executor from WorkflowRoute/WorkflowTemplate (which
   go through ClaudeRunWorkflow): catalog slugs run via their generated
   Launch entry, so they must use SourceVaultRunWorkflowAsync, not the
   orchestrator. No orchestrator dependency here. jobs.jsonl is shared, so
   the other dispatchers ignore CatalogWorkflow (they filter by their own
   target types) and only SourceVaultAutoTriggerDispatchCatalogRuns runs it. *)

iSVATCatalogTargetQ[job_] :=
  Lookup[Lookup[job, "Target", <||>], "TargetType", ""] === "CatalogWorkflow";

(* terminal run records of a catalog slot, as the requester reads them:
   CatalogRunCompleted / CatalogRunFailed from the executor's finalize, and
   the dispatch-time "Failed" (SubmitFailed / NoSlug) that
   SourceVaultAutoTriggerDispatchCatalogRuns appends when the job never
   started. 2026-11-20: the latter was not read as terminal, so the
   requester's watch waited until $iSVATRemoteWatchTTLSeconds and
   SourceVaultRemoteWorkflowResult said NotFinished. The record stays
   "Failed" (not CatalogRunFailed): "Failed" is in iSVATCompletedSlots, so the
   slot is not re-dispatched, and the reader-side fix also covers records
   written by an executor PC that still runs the older code. *)
iSVATCatalogFailedQ[rec_Association] :=
  MemberQ[{"CatalogRunFailed", "Failed"}, Lookup[rec, "Status", ""]];
iSVATCatalogFailedQ[_] := False;
iSVATCatalogTerminalQ[rec_Association] :=
  Lookup[rec, "Status", ""] === "CatalogRunCompleted" || iSVATCatalogFailedQ[rec];
iSVATCatalogTerminalQ[_] := False;

(* what SourceVaultRunWorkflowAsync returned instead of Submitted: the Status,
   with the Reason when there is one (ClaudeSubmitExternalHeldExprJob returns
   <|"Status" -> "Failed", "Reason" -> ...|>) *)
iSVATSubmitFailDetail[res_] := Which[
  AssociationQ[res],
    With[{st = ToString[Lookup[res, "Status", ""]], rs = Lookup[res, "Reason", Missing[]]},
      If[StringQ[rs] && rs =!= "", st <> ": " <> rs, st]],
  (* _Failure, not FailureQ: FailureQ[$Failed] is True *)
  MatchQ[res, _Failure], "Failure[" <> ToString[First[res]] <> "]",
  True, ToString[Short[res, 2]]];

(* the Japanese sentence of the return ("Message": RuntimeUnavailable,
   LoadDenied, a Failure's message), to show in the requester's failure cell *)
iSVATSubmitFailMessage[res_] := Module[{m = Which[
    AssociationQ[res], Lookup[res, "Message", Missing[]],
    (* a Failure: its "Message" key first (f["Message"] ignores the key and gives
       a generic English sentence unless there is a "MessageTemplate") *)
    MatchQ[res, _Failure],
      With[{a = If[Length[res] >= 2 && AssociationQ[res[[2]]], res[[2]], <||>]},
        Which[
          StringQ[Lookup[a, "Message", Missing[]]], a["Message"],
          KeyExistsQ[a, "MessageTemplate"], Quiet @ Check[res["Message"], Missing[]],
          True, Missing[]]],
    True, Missing[]]},
  If[StringQ[m] && StringTrim[m] =!= "", <|"Message" -> m|>, <||>]];

(* run the slug on THIS machine, non-blocking, via the existing external
   executor. Weak ref: SourceVaultRunWorkflowAsync lives in workflowregistry
   (loaded as part of SourceVault); reference it by full name at run time. *)
iSVATExecuteCatalogWorkflow[job_Association] :=
  Module[{target, slug, form, started, runFn, res, free},
    started = iSVATUTCNow[];
    target = Lookup[job, "Target", <||>];
    slug = Lookup[target, "TargetId", Missing[]];
    form = Lookup[target, "Form", "run"];
    If[!StringQ[slug],
      Return[<|"Status" -> "Failed", "Reason" -> "NoSlug",
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    (* seat guard: the external executor needs a free PROCESS seat. If the pool
       is saturated the spawn dies during startup without writing status/output
       (a silent NotReady). Refuse up front with an explicit, actionable status
       instead. Deferred (NOT Failed) so the job stays Built and retries when a
       seat frees; subprocess seats are irrelevant here (wrong pool). *)
    free = iSVATProcessSeatsFree[];
    If[IntegerQ[free] && free <= 0,
      Return[<|"Status" -> "DeferredLicenseSeatUnavailable",
        "Reason" -> "ProcessSeatPoolSaturated",
        "ProcessSlotsFree" -> free, "Slug" -> slug,
        "Detail" -> "External executor needs a free PROCESS seat; pool is 0. " <>
          "Free one (e.g. consolidate duplicate Wolfram MCP kernels via " <>
          "wlmcp-gateway, or close a stale kernel) and it retries automatically.",
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    If[Length[Names["SourceVault`SourceVaultRunWorkflowAsync"]] == 0,
      Return[<|"Status" -> "Skipped", "Reason" -> "RunWorkflowAsyncUnavailable",
        "Backend" -> "None", "StartedAtUTC" -> started,
        "FinishedAtUTC" -> iSVATUTCNow[]|>]];
    (* Symbol[Identity[...]], not a literal Symbol["Ctx`name"]: a literal lookup that once came back unevaluated stays unevaluated on every later call (WL 15, 2026-10-30) *)
    runFn = Symbol[Identity["SourceVault`SourceVaultRunWorkflowAsync"]];
    (* 2026-11-20: 投入前の読み込み検査はしない ("LoadPrecheck" -> False)。ここで止めると run 記録が "Failed" になり、
       依頼元の見張り (CatalogRunCompleted / CatalogRunFailed を待つ) に届かず時間切れまで待たせる。子が検査し、
       止まれば結果 (LoadFailed + 日本語の Message・NextExpression) が完了として依頼元に届く。
       同日、投入失敗の "Failed" も依頼元が終了 (失敗) と読むように直した (iSVATCatalogFailedQ)。ここを True に戻すかは未定 *)
    (* 2026-11-20: 結果の封印もしない ("Confidential" -> False)。封印はこの PC の鍵なので、共有の保管先へ写した結果を
       依頼元の PC が復号できない。別 PC の結果は以前どおり平文で写る (残りの課題) *)
    res = Quiet @ Check[runFn[slug, form, "LoadPrecheck" -> False, "Confidential" -> False], $Failed];
    (* 投入そのものの失敗。run 記録は "Failed" のまま (iSVATCompletedSlots に入るので再配車しない)。
       2026-11-20: 依頼元の見張り・SourceVaultRemoteWorkflowResult はこの記録も終了 (失敗) と読む (iSVATCatalogFailedQ)。
       理由が読めるよう、戻りの Status に Reason を添えて "Detail" に、日本語の "Message" があれば記録にも残す *)
    If[!AssociationQ[res] || Lookup[res, "Status", ""] =!= "Submitted",
      Return[Join[<|"Status" -> "Failed", "Reason" -> "SubmitFailed",
        "Detail" -> iSVATSubmitFailDetail[res],
        "Slug" -> slug, "Backend" -> "ExternalExecutor",
        "StartedAtUTC" -> started, "FinishedAtUTC" -> iSVATUTCNow[]|>,
        iSVATSubmitFailMessage[res]]]];
    (* track the external job until it finishes, so completion/failure can be
       PUBLISHED to the shared vault (the requester may be another PC that
       cannot read this machine's local ClaudeRuntime job dir) *)
    With[{slot = Lookup[job, "DispatchSlotKey", Missing[]]},
      If[StringQ[slot],
        $iSVATCatalogRunsPending[slot] = <|
          "JobID" -> Lookup[res, "JobID", Missing[]],
          "JobDir" -> Lookup[res, "JobDir", Missing[]],
          "Slug" -> slug, "StartedAbs" -> AbsoluteTime[]|>]];
    <|"Status" -> "CatalogRunSubmitted", "Slug" -> slug, "Form" -> form,
      "JobID" -> Lookup[res, "JobID", Missing[]],
      "JobDir" -> Lookup[res, "JobDir", Missing[]],
      "Backend" -> "ExternalExecutor",
      "StartedAtUTC" -> started, "FinishedAtUTC" -> iSVATUTCNow[]|>];

Options[SourceVaultAutoTriggerDispatchCatalogRuns] = {"MaxRuns" -> 4};

SourceVaultAutoTriggerDispatchCatalogRuns[opts : OptionsPattern[]] :=
  Module[{maxRuns, completed, builtJobs, eligible, results = {}, count = 0,
          mt = iSVATMachineTag[]},
    If[iSVATAsyncActiveQ[], Return[<|"Status" -> "DeferredAsyncActive"|>]];
    maxRuns = OptionValue["MaxRuns"];
    completed = iSVATCompletedSlots[];
    builtJobs = Select[iSVATReadJobs[], Lookup[#, "Status", ""] === "Built" &];
    (* only CatalogWorkflow jobs this machine is allowed to execute *)
    eligible = Select[builtJobs,
      iSVATCatalogTargetQ[#] && iSVATJobEligibleHereQ[#] &&
        !MemberQ[completed, Lookup[#, "DispatchSlotKey", Null]] &];
    Scan[
      Function[job,
        Module[{slot, tid, exec, free},
          If[count >= maxRuns, Return[Null]];
          slot = Lookup[job, "DispatchSlotKey", Null];
          tid = Lookup[job, "TriggerId", Null];
          (* seat guard BEFORE claiming: if the PROCESS pool is saturated the
             external executor would spawn a wolframscript that dies at startup
             (silent NotReady). Defer WITHOUT claiming / recording a run, so the
             job stays Built and retries next tick when a seat frees -- and the
             append-only log is not spammed with a Claimed/Deferred pair every
             tick. Surfaced in the returned Results only. *)
          free = iSVATProcessSeatsFree[];
          If[IntegerQ[free] && free <= 0,
            AppendTo[results, <|"Slot" -> slot,
              "Status" -> "DeferredLicenseSeatUnavailable",
              "ProcessSlotsFree" -> free,
              "Reason" -> "ProcessSeatPoolSaturated(retriesWhenFree)"|>];
            Return[Null]];
          (* cross-kernel exclusion: exactly ONE dispatcher proceeds even when
             the FE scheduler and the headless service tick concurrently on
             this machine (atomic claim dir; see iSVATClaimSlot). *)
          If[!iSVATClaimSlot[slot, "CatalogRun"],
            AppendTo[results, <|"Slot" -> slot,
              "Status" -> "SkippedClaimHeld",
              "Reason" -> "ClaimHeldByAnotherDispatcher"|>];
            Return[Null]];
          (* claim run record (best-effort marker / observability) *)
          iSVATAppendRun[<|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
            "DispatchSlotKey" -> slot, "TriggerId" -> tid, "MachineTag" -> mt,
            "Status" -> "Claimed", "ClaimedAtUTC" -> iSVATUTCNow[]|>];
          exec = iSVATExecuteCatalogWorkflow[job];
          count++;
          (* a non-submitted outcome (Deferred*/Skipped: exec-level seat or
             executor unavailability) must retry on a later tick -> release the
             claim, or this kernel would block ITSELF until the claim TTL.
             Submitted keeps the claim until finalize; Failed is terminal via
             the run record, so its claim is released as cleanup. *)
          If[Lookup[exec, "Status", ""] =!= "CatalogRunSubmitted",
            iSVATReleaseClaim[slot]];
          iSVATAppendRun[Join[
            <|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
              "DispatchSlotKey" -> slot, "TriggerId" -> tid, "MachineTag" -> mt|>,
            exec]];
          AppendTo[results, <|"Slot" -> slot, "Status" -> exec["Status"],
            "Slug" -> Lookup[exec, "Slug", Missing[]],
            "Reason" -> Lookup[exec, "Reason", Missing[]]|>]]],
      eligible];
    <|"Status" -> "Dispatched", "AtUTC" -> iSVATUTCNow[], "MachineTag" -> mt,
      "Submitted" -> count, "Results" -> results|>];

(* PUBLIC: enqueue a one-shot "run this catalog slug on <machineTag>" job.
   Self-contained (no registered trigger): carries its own placement so any
   machine's DispatchCatalogRuns decides locally whether it may execute.
   When machineTag is THIS machine, EligibleHere is True and this machine's
   scheduler runs it; otherwise the target PC's scheduler picks it up. The
   panel calls this only for the REMOTE case (local runs immediately via
   SourceVaultRunWorkflowAsync). Returns an Enqueued status. *)
Options[SourceVaultEnqueueWorkflowRun] = {"Form" -> "run"};

SourceVaultEnqueueWorkflowRun[slug_String, machineTag_String,
    opts : OptionsPattern[]] :=
  Module[{self = iSVATMachineTag[], form, uid, slot, job},
    form = OptionValue["Form"];
    uid = StringTake[StringReplace[CreateUUID[], "-" -> ""], 8];
    slot = "manual-catalog-" <> slug <> "@" <> iSVATUTCNow[] <> "-" <> uid;
    job = <|
      "Type" -> "AutoTriggerJob",
      "TriggerId" -> "manual-" <> uid,
      "Target" -> <|"TargetType" -> "CatalogWorkflow", "TargetId" -> slug,
        "Form" -> form|>,
      "FireTimes" -> {iSVATUTCNow[]},
      "DispatchSlotKey" -> slot,
      "MachineTag" -> self,
      "PlacementMode" -> "SpecificMachine",
      "RequiredMachineTags" -> {machineTag},
      "EligibleHere" -> (ToLowerCase[machineTag] === ToLowerCase[self]),
      "Priority" -> "Normal",
      "Manual" -> True,
      "Status" -> "Built",
      "BuiltAtUTC" -> iSVATUTCNow[],
      "Dispatched" -> False|>;
    If[iSVATAppendJob[job] === $Failed,
      Return[<|"Status" -> "EnqueueFailed", "Slug" -> slug,
        "MachineTag" -> machineTag|>]];
    <|"Status" -> "Enqueued", "Slug" -> slug, "MachineTag" -> machineTag,
      "DispatchSlotKey" -> slot,
      "EligibleHere" -> job["EligibleHere"],
      "Note" -> "Queued for " <> machineTag <>
        "; that PC's scheduler will run it (start it there with " <>
        "SourceVaultAutoTriggerStartScheduler[] if not already running)."|>];

(* ============================================================
   Remote-run result round trip. The external job's output.wxf lives
   in the EXECUTING machine's local ClaudeRuntime job dir, which the
   requesting PC cannot read. So:
     executor side  iSVATPollCatalogRuns[] tracks the submitted external
                    job; on completion it PUBLISHES the output to the
                    shared vault (autotrigger/results/) and appends a
                    terminal run record (CatalogRunCompleted/Failed) to
                    its per-machine runs log.
     any machine    SourceVaultRemoteWorkflowResult[slot] imports the
                    published result (or reports failure/still-running).
     requester side SourceVaultAutoTriggerWatchRemoteRun registers a
                    watch; the scheduler tick polls the merged runs and,
                    on a terminal record, writes to the ORIGINATING
                    notebook via the NBAccess final-action queue
                    (WriteNotebookCell - the same safe single-committer
                    path the external executor uses; never a raw
                    NotebookWrite from the tick). Completion writes an
                    evaluatable retriever cell; failure writes a report.
   ============================================================ *)

If[!AssociationQ[$iSVATCatalogRunsPending], $iSVATCatalogRunsPending = <||>];
If[!AssociationQ[$iSVATRemoteWatches], $iSVATRemoteWatches = <||>];
$iSVATCatalogRunTTLSeconds = 7200;
$iSVATRemoteWatchTTLSeconds = 7200;

iSVATSharedCatalogResultPath[slot_] :=
  Module[{root = iSVATRoot[], safe},
    If[root === $Failed, Return[$Failed]];
    safe = StringReplace[ToString[slot],
      Except[LetterCharacter | DigitCharacter] .. -> "-"];
    FileNameJoin[{root, "autotrigger", "results", safe <> "-result.wxf"}]];

(* one submitted catalog run -> inspect its job dir and, when it reached a
   terminal state, publish the result to the shared vault + append the
   terminal run record + release the dispatch claim. info keys: "JobDir",
   "JobID", "Slug", "StartedAbs". Returns True when finalized (a terminal
   record was appended), False while still running. Shared by the in-memory
   poll (iSVATPollCatalogRuns) and the stateless recovery publisher
   (SourceVaultAutoTriggerPublishCatalogRuns). *)
iSVATFinalizeCatalogRun[slot_, info_Association] :=
  Module[{jd = Lookup[info, "JobDir", Missing[]], age, st, statusStr,
          outFile, shared, rec, finalized = True},
    age = AbsoluteTime[] - Lookup[info, "StartedAbs", AbsoluteTime[]];
    outFile = If[StringQ[jd], FileNameJoin[{jd, "output.wxf"}], ""];
    st = If[StringQ[jd],
      Quiet @ Check[
        Import[FileNameJoin[{jd, "status.json"}], "RawJSON"], <||>], <||>];
    statusStr = If[AssociationQ[st], Lookup[st, "Status", ""], ""];
    rec = <|"Type" -> "AutoTriggerRun", "RunId" -> CreateUUID[],
      "DispatchSlotKey" -> slot, "MachineTag" -> iSVATMachineTag[],
      "Slug" -> Lookup[info, "Slug", Missing[]],
      "JobID" -> Lookup[info, "JobID", Missing[]],
      "Backend" -> "ExternalExecutor",
      "FinishedAtUTC" -> iSVATUTCNow[]|>;
    Which[
      StringQ[jd] && FileExistsQ[outFile],
        shared = iSVATSharedCatalogResultPath[slot];
        If[shared =!= $Failed,
          iSVATEnsureDir[DirectoryName[shared]];
          Quiet @ Check[CopyFile[outFile, shared,
            OverwriteTarget -> True], Null]];
        iSVATAppendRun[Join[rec, <|"Status" -> "CatalogRunCompleted",
          "ResultPublished" -> (shared =!= $Failed && FileExistsQ[shared]),
          "ResultFile" -> If[shared =!= $Failed,
            FileNameTake[shared], Missing[]]|>]],
      MemberQ[{"Failed", "Expired"}, statusStr],
        iSVATAppendRun[Join[rec, <|"Status" -> "CatalogRunFailed",
          "Reason" -> statusStr,
          "ErrorRef" -> Lookup[st, "ErrorRef", Missing[]]|>]],
      (* no status.json well past startup -> child died before writing *)
      statusStr === "" && age > 180,
        iSVATAppendRun[Join[rec, <|"Status" -> "CatalogRunFailed",
          "Reason" -> "ChildDiedAtStartup(NoStatusWritten)"|>]],
      age > $iSVATCatalogRunTTLSeconds,
        iSVATAppendRun[Join[rec, <|"Status" -> "CatalogRunFailed",
          "Reason" -> "Timeout(" <>
            ToString[$iSVATCatalogRunTTLSeconds] <> "s)"|>]],
      True, finalized = False];
    If[finalized, iSVATReleaseClaim[slot]];
    finalized];

(* EXECUTOR side: finalize tracked external catalog jobs. Publishes the
   result to the shared vault so the requesting PC can retrieve it. *)
iSVATPollCatalogRuns[] :=
  Module[{finalized = {}},
    If[$iSVATCatalogRunsPending === <||>, Return[Null]];
    KeyValueMap[
      Function[{slot, info},
        If[TrueQ[iSVATFinalizeCatalogRun[slot, info]],
          AppendTo[finalized, slot]]],
      $iSVATCatalogRunsPending];
    Scan[($iSVATCatalogRunsPending = KeyDrop[$iSVATCatalogRunsPending, #]) &,
      finalized];
    Null];

(* STATELESS recovery publisher: finalize submitted catalog runs of THIS
   machine whose dispatching kernel is gone (FE restart / service restart
   after submit). The CatalogRunSubmitted run record persists JobDir/JobID,
   so any kernel on the executing machine can publish the result -- before
   this, an FE restart mid-run silently orphaned the result forever. Kept a
   RECOVERY path via "MinAgeSeconds" (default 600): the live dispatcher's
   in-memory poll publishes long before, so duplicate terminal records only
   occur in a narrow race and are harmless (readers take the first terminal
   record per slot). *)
Options[SourceVaultAutoTriggerPublishCatalogRuns] = {
  "MinAgeSeconds" -> 600, "MaxRuns" -> 8};

SourceVaultAutoTriggerPublishCatalogRuns[opts : OptionsPattern[]] :=
  Module[{minAge, maxRuns, mt = iSVATMachineTag[], runs, terminal, submitted,
          orphans, results = {}, count = 0},
    minAge = OptionValue["MinAgeSeconds"];
    If[!NumberQ[minAge], minAge = 600];
    maxRuns = OptionValue["MaxRuns"];
    runs = iSVATReadRuns[];
    terminal = DeleteDuplicates @ DeleteCases[
      (If[MemberQ[{"CatalogRunCompleted", "CatalogRunFailed"},
           Lookup[#, "Status", ""]],
         Lookup[#, "DispatchSlotKey", Null], Null] &) /@ runs, Null];
    submitted = Select[runs,
      Lookup[#, "Status", ""] === "CatalogRunSubmitted" &&
        Lookup[#, "MachineTag", ""] === mt &];
    orphans = Select[submitted,
      Function[rec, Module[{slot, subAbs, age},
        slot = Lookup[rec, "DispatchSlotKey", Null];
        subAbs = Quiet @ Check[AbsoluteTime[
          DateObject[Lookup[rec, "FinishedAtUTC", ""], TimeZone -> 0]], 0];
        age = AbsoluteTime[] - subAbs;
        StringQ[slot] &&
          !MemberQ[terminal, slot] &&
          !KeyExistsQ[$iSVATCatalogRunsPending, slot] &&
          age > minAge]]];
    Scan[
      Function[rec,
        Module[{slot, info, subAbs, fin},
          If[IntegerQ[maxRuns] && count >= maxRuns, Return[Null]];
          slot = rec["DispatchSlotKey"];
          subAbs = Quiet @ Check[AbsoluteTime[
            DateObject[Lookup[rec, "FinishedAtUTC", ""], TimeZone -> 0]], 0];
          info = <|
            "JobDir" -> Lookup[rec, "JobDir", Missing[]],
            "JobID" -> Lookup[rec, "JobID", Missing[]],
            "Slug" -> Lookup[rec, "Slug", Missing[]],
            "StartedAbs" -> subAbs|>;
          fin = TrueQ[iSVATFinalizeCatalogRun[slot, info]];
          If[fin, count++];
          AppendTo[results, <|"Slot" -> slot, "Finalized" -> fin|>]]],
      orphans];
    Quiet @ Check[iSVATPruneClaims[], Null];
    <|"Status" -> "Published", "AtUTC" -> iSVATUTCNow[], "MachineTag" -> mt,
      "Orphans" -> Length[orphans], "Finalized" -> count,
      "Results" -> results|>];

(* ANY machine: retrieve a published remote-run result by DispatchSlotKey *)
SourceVaultRemoteWorkflowResult[slot_String] :=
  Module[{shared = iSVATSharedCatalogResultPath[slot], runs, recs, term},
    If[shared =!= $Failed && FileExistsQ[shared],
      Return[Quiet @ Check[Import[shared, "WXF"],
        Failure["ResultUnreadable", <|"Path" -> shared|>]]]];
    runs = iSVATReadRuns[];
    recs = Select[runs, Lookup[#, "DispatchSlotKey", ""] === slot &];
    (* the dispatch-time "Failed" (SubmitFailed) is terminal too (iSVATCatalogTerminalQ) *)
    term = SelectFirst[recs, iSVATCatalogTerminalQ, Missing[]];
    Which[
      AssociationQ[term] && iSVATCatalogFailedQ[term],
        Failure["CatalogRunFailed", Join[<|
          "Reason" -> Lookup[term, "Reason", "?"],
          "MachineTag" -> Lookup[term, "MachineTag", "?"],
          "Slug" -> Lookup[term, "Slug", "?"],
          "FinishedAtUTC" -> Lookup[term, "FinishedAtUTC", "?"]|>,
          KeyTake[term, {"Detail", "Message"}],
          (* show the Japanese Message as the failure's message (f["Message"] and
             the display): without "MessageTemplate" it is a generic English
             sentence. Passed as a parameter, so backticks in it (context names)
             are not read as template slots *)
          With[{m = Lookup[term, "Message", Missing[]]},
            If[StringQ[m] && StringTrim[m] =!= "",
              <|"MessageTemplate" -> "`Message`",
                "MessageParameters" -> <|"Message" -> m|>|>, <||>]]]],
      AssociationQ[term],   (* completed but result file not synced yet *)
        Missing["ResultSyncing", slot],
      AnyTrue[recs, Lookup[#, "Status", ""] === "CatalogRunSubmitted" &],
        Missing["StillRunning", slot],
      recs =!= {}, Missing["NotFinished", slot],
      True, Missing["NotFound", slot]]];

(* REQUESTER side: watch a remote run and report back into the originating
   notebook when it finishes (or fails / times out). *)
SourceVaultAutoTriggerWatchRemoteRun[slot_String, meta_Association : <||>] := (
  $iSVATRemoteWatches[slot] = <|
    "Notebook" -> Lookup[meta, "Notebook", None],
    "Slug" -> Lookup[meta, "Slug", Missing[]],
    "MachineTag" -> Lookup[meta, "MachineTag", Missing[]],
    "StartedAbs" -> AbsoluteTime[]|>;
  <|"Status" -> "Watching", "DispatchSlotKey" -> slot,
    "Watches" -> Length[$iSVATRemoteWatches]|>);

(* write into the originating notebook via the NBAccess final-action queue
   (single committer; TargetNotebook resolved there, CellPrint fallback).
   Weak: without claudecode, log-only. *)
iSVATNotifyRequester[cellExpr_Cell, nb_, summary_String] :=
  Module[{enq = iSVATClaudeSym["ClaudeEnqueueFinalAction"], fa},
    fa = <|"Action" -> "WriteNotebookCell", "Cell" -> cellExpr,
      "Source" -> "AutoTriggerRemoteRun", "RequiresFinalNode" -> True,
      "Summary" -> summary|>;
    If[MatchQ[nb, _NotebookObject], fa["TargetNotebook"] = nb];
    If[enq === $Failed, Return[<|"Status" -> "NoFinalActionQueue"|>]];
    Quiet @ Check[enq[fa], <|"Status" -> "EnqueueFailed"|>]];

iSVATPollRemoteWatches[] :=
  Module[{finalized = {}, runs},
    If[$iSVATRemoteWatches === <||>, Return[Null]];
    runs = iSVATReadRuns[];
    KeyValueMap[
      Function[{slot, w},
        Module[{recs, term, age, slug, mtag, cell, summary, reason, msg},
          recs = Select[runs, Lookup[#, "DispatchSlotKey", ""] === slot &];
          (* 2026-11-20: the dispatch-time "Failed" (SubmitFailed: the job was never
             started) is terminal too; before, it fell through to the watch timeout *)
          term = SelectFirst[recs, iSVATCatalogTerminalQ, Missing[]];
          age = AbsoluteTime[] - Lookup[w, "StartedAbs", AbsoluteTime[]];
          slug = ToString[Lookup[w, "Slug", "?"]];
          mtag = ToString[Lookup[w, "MachineTag", "?"]];
          Which[
            AssociationQ[term] && term["Status"] === "CatalogRunCompleted",
              summary = "remote workflow completed: " <> slug <> " @ " <> mtag;
              cell = Cell[
                "(* " <> slug <> " : " <> mtag <>
                  " \:3067\:306e\:5b9f\:884c\:304c\:5b8c\:4e86\:3057\:307e\:3057\:305f - \:8a55\:4fa1\:3059\:308b\:3068\:7d50\:679c\:3092\:53d6\:308a\:51fa\:305b\:307e\:3059 *)\n" <>
                  "SourceVaultRemoteWorkflowResult[\"" <> slot <> "\"]",
                "Input"];
              iSVATNotifyRequester[cell, w["Notebook"], summary];
              AppendTo[finalized, slot],
            AssociationQ[term],   (* CatalogRunFailed, or the dispatch-time Failed (SubmitFailed) *)
              (* reason = Reason (Detail): e.g. "SubmitFailed (RuntimeUnavailable)";
                 the record's Japanese "Message" (when present) gets its own line *)
              reason = ToString[Lookup[term, "Reason", "?"]] <>
                With[{d = Lookup[term, "Detail", Missing[]]},
                  If[StringQ[d] && d =!= "", " (" <> d <> ")", ""]];
              msg = Lookup[term, "Message", Missing[]];
              summary = "remote workflow FAILED: " <> slug <> " @ " <> mtag <>
                " (" <> reason <> ")";
              cell = Cell[
                "\:26a0 \:30ea\:30e2\:30fc\:30c8\:5b9f\:884c\:5931\:6557: " <> slug <>
                  " @ " <> mtag <>
                  "\n\:7406\:7531: " <> reason <>
                  If[StringQ[msg] && StringTrim[msg] =!= "",
                    "\n\:8aac\:660e: " <> msg, ""] <>
                  "\n\:6642\:523b: " <> ToString[Lookup[term, "FinishedAtUTC", "?"]] <>
                  "\n\:8a73\:7d30: SourceVaultRemoteWorkflowResult[\"" <> slot <> "\"]",
                "Text", FontColor -> RGBColor[0.7, 0.1, 0.1]];
              iSVATNotifyRequester[cell, w["Notebook"], summary];
              AppendTo[finalized, slot],
            age > $iSVATRemoteWatchTTLSeconds,
              summary = "remote workflow timeout (no terminal record): " <> slug;
              cell = Cell[
                "\:26a0 \:30ea\:30e2\:30fc\:30c8\:5b9f\:884c\:306e\:7d42\:4e86\:5831\:544a\:304c " <>
                  ToString[$iSVATRemoteWatchTTLSeconds] <>
                  "s \:4ee5\:5185\:306b\:5c4a\:304d\:307e\:305b\:3093\:3067\:3057\:305f: " <> slug <>
                  " @ " <> mtag <>
                  "\n\:5b9f\:884cPC\:306e\:30b9\:30b1\:30b8\:30e5\:30fc\:30e9\:7a3c\:50cd/\:540c\:671f\:3092\:78ba\:8a8d\:3057\:3066\:304f\:3060\:3055\:3044\:3002" <>
                  "\n\:78ba\:8a8d: SourceVaultRemoteWorkflowResult[\"" <> slot <> "\"]",
                "Text", FontColor -> RGBColor[0.7, 0.1, 0.1]];
              iSVATNotifyRequester[cell, w["Notebook"], summary];
              AppendTo[finalized, slot],
            True, Null]]],
      $iSVATRemoteWatches];
    Scan[($iSVATRemoteWatches = KeyDrop[$iSVATRemoteWatches, #]) &, finalized];
    Null];

(* ============================================================
   Scheduler: rides claudecode's shared polling tick (opt-in,
   default off). Each (throttled) fire is non-blocking:
   Poll finished async jobs -> Tick (build jobs) -> DispatchAsync
   (submit async-eligible to subkernels) -> DispatchWorkflows
   (kick off workflow targets non-blocking). Main-kernel PromptRoute
   jobs are not auto-dispatched here. No own ScheduledTask (rule 95).
   ============================================================ *)

(* resolve a claudecode polling-base symbol by name, weakly; require it to
   be actually DEFINED (DownValues), so an interned-but-undefined symbol
   yields $Failed (and StartScheduler honestly reports ClaudeCodeAbsent). *)
iSVATClaudeSym[base_String] :=
  Module[{nm = Join[Names["ClaudeCode`" <> base], Names[base]]},
    If[nm === {}, $Failed,
      With[{s = Symbol[First[nm]]},
        If[Length[DownValues[s]] > 0, s, $Failed]]]];

$iSVATSchedulerTickKey = "sourcevault-autotrigger-scheduler";
If[!ValueQ[$iSVATLastSchedulerTickAt], $iSVATLastSchedulerTickAt = Missing["Never"]];
If[!ValueQ[$iSVATLastSchedulerResult], $iSVATLastSchedulerResult = <||>];

iSVATSchedulerTickBody[interval_] :=
  Module[{now = AbsoluteTime[], last},
    If[iSVATAsyncActiveQ[], Return[Null]];
    last = $iSVATLastSchedulerTickAt;
    If[NumberQ[last] && (now - last) < interval, Return[Null]];
    $iSVATLastSchedulerTickAt = now;
    Quiet @ Check[SourceVaultAutoTriggerPoll[], Null];
    Quiet @ Check[SourceVaultAutoTriggerTick[], Null];
    Quiet @ Check[SourceVaultAutoTriggerDispatchAsync[], Null];
    (* workflow targets: non-blocking kick-off (only if orchestrator present) *)
    If[iSVATOrchestratorReadyQ[],
      Quiet @ Check[SourceVaultAutoTriggerDispatchWorkflows[], Null]];
    (* catalog-workflow runs enqueued for THIS machine (e.g. a "run on <PC>"
       request from another PC's panel); no orchestrator needed *)
    Quiet @ Check[SourceVaultAutoTriggerDispatchCatalogRuns[], Null];
    (* executor: publish finished catalog runs to the shared vault *)
    Quiet @ Check[iSVATPollCatalogRuns[], Null];
    (* requester: report remote-run completion/failure into the origin notebook *)
    Quiet @ Check[iSVATPollRemoteWatches[], Null];
    $iSVATLastSchedulerResult = <|"AtUTC" -> iSVATUTCNow[],
      "Running" -> Keys[$iSVATRunningJobs],
      "RunningWorkflows" -> Keys[$iSVATRunningWorkflows]|>;
    Null];

(* 2026-11-28: the shared tick's "DueFn". The same early returns as the body above, checked in
   the kernel only (no FE): when this returns False the shared tick skips this handler without
   its FE probe. The probe (one FE round trip per RunInline handler every 3 s) met a synchronous
   FE request when the owner opened a notebook and froze FE + kernel (strixhalo128 15:06). *)
iSVATSchedulerTickDueQ[interval_] :=
  Module[{last = $iSVATLastSchedulerTickAt},
    ! (NumberQ[last] && NumericQ[interval] && (AbsoluteTime[] - last) < interval) &&
      ! iSVATAsyncActiveQ[]];

Options[SourceVaultAutoTriggerStartScheduler] = {"IntervalSeconds" -> 60};

SourceVaultAutoTriggerStartScheduler[opts : OptionsPattern[]] :=
  Module[{reg = iSVATClaudeSym["ClaudeRegisterPollingTick"],
          interval = OptionValue["IntervalSeconds"]},
    If[reg === $Failed,
      Return[<|"Status" -> "ClaudeCodeAbsent",
        "Note" -> "Shared polling base unavailable; scheduler not registered."|>]];
    (* pre-launch the subkernel pool so the tick never blocks on kernel startup *)
    iSVATEnsureKernelPool[];
    Quiet @ Check[
      reg[$iSVATSchedulerTickKey,
        Function[Null, iSVATSchedulerTickBody[interval]],
        "Phase" -> "SourceVaultAutoTrigger",
        "Caller" -> "SourceVaultAutoTrigger",
        "Priority" -> 2,
        "Suppressible" -> True,
        "RunInline" -> True,
        "DueFn" -> Function[Null, iSVATSchedulerTickDueQ[interval]]],
      $Failed];
    <|"Status" -> "Registered", "Key" -> $iSVATSchedulerTickKey,
      "IntervalSeconds" -> interval|>];

SourceVaultAutoTriggerStopScheduler[] :=
  Module[{unreg = iSVATClaudeSym["ClaudeUnregisterPollingTick"]},
    If[unreg === $Failed, Return[<|"Status" -> "ClaudeCodeAbsent"|>]];
    Quiet @ Check[unreg[$iSVATSchedulerTickKey], $Failed];
    (* best-effort: finalize any async jobs / workflows already finished at stop
       time (still-in-flight ones remain tracked for the next Poll / StartScheduler) *)
    Quiet @ Check[SourceVaultAutoTriggerPoll[], Null];
    <|"Status" -> "Unregistered", "Key" -> $iSVATSchedulerTickKey,
      "StillRunning" -> Keys[$iSVATRunningJobs],
      "StillRunningWorkflows" -> Keys[$iSVATRunningWorkflows]|>];

SourceVaultAutoTriggerSchedulerStatus[] :=
  Module[{keysFn = iSVATClaudeSym["ClaudePollingTickKeys"], registered},
    registered = If[keysFn === $Failed, Missing["ClaudeCodeAbsent"],
      MemberQ[Quiet @ Check[keysFn[], {}], $iSVATSchedulerTickKey]];
    <|"Registered" -> registered,
      "Key" -> $iSVATSchedulerTickKey,
      "LastSchedulerTick" -> $iSVATLastSchedulerResult,
      "RunningJobs" -> SourceVaultAutoTriggerRunningJobs[]|>];

(* ============================================================
   Headless dispatch mode (dispatch-only, for compute nodes without an
   interactive FE, e.g. rapterlake4t). Motivation: the scheduler above is
   FE-main-kernel-only (SourceVault.wl load guard), so jobs enqueued via
   SourceVaultEnqueueWorkflowRun for an FE-less machine sat forever
   (observed 2026-07-08: sim-mandelbrot-cuda / turtle-tiling-cuda from
   strixhalo128 to rapterlake4t). This layer lets the SourceVault SERVICE
   kernel (or any headless kernel) pick those jobs up SAFELY:
     - no subkernel pool, no trigger evaluation, no own ScheduledTask;
       execution is delegated to SourceVaultRunWorkflowAsync (external
       process, SeatPriority 90) exactly like the FE path.
     - double-dispatch vs a concurrently running FE scheduler is prevented
       by the per-slot atomic claim inside DispatchCatalogRuns.
     - per-machine OPT-IN (shared-vault flag file or session variable);
       default off, so plain service kernels are unaffected.
     - the execution stack (workflowregistry + ClaudeOrchestrator workflow
       engine, which chain-loads claudecode) is loaded LAZILY and only when
       an eligible job is actually pending, keeping idle services light.
     - liveness: the service loop stamps each tick into heartbeat.json
       ("Dispatch" field) so health checks can detect a dead dispatcher
       (see SourceVault_servicemanager.wl).
   ============================================================ *)

(* ---- per-machine opt-in ---- *)

iSVATHeadlessConfigPath[machineTag_String] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "autotrigger", "headless",
        ToLowerCase[machineTag] <> ".json"}]]];

iSVATAtomicWriteJSON[path_String, assoc_Association] :=
  Module[{tmp = path <> ".tmp", strm},
    If[iSVATEnsureDir[DirectoryName[path]] === $Failed, Return[$Failed]];
    Quiet @ Check[
      strm = OpenWrite[tmp, BinaryFormat -> True];
      BinaryWrite[strm, StringToByteArray[
        Developer`WriteRawJSONString[assoc], "UTF-8"]];
      Close[strm];
      (* 2026-12-29: 既存のファイルを先に消さず、上書きの改名 1 回で置き換える。改名が失敗しても元の内容が残る *)
      If[StringQ[Quiet @ RenameFile[tmp, path, OverwriteTarget -> True]],
        path,
        Quiet @ DeleteFile[tmp]; $Failed], $Failed]];

SourceVaultHeadlessDispatchEnabledQ[] :=
  Which[
    $SourceVaultHeadlessDispatch === True, True,
    $SourceVaultHeadlessDispatch === False, False,
    True,
      Module[{p = iSVATHeadlessConfigPath[iSVATMachineTag[]], cfg},
        If[p === $Failed || !FileExistsQ[p], Return[False]];
        cfg = Quiet @ Check[Import[p, "RawJSON"], <||>];
        AssociationQ[cfg] && TrueQ[Lookup[cfg, "Enabled", False]]]];

SourceVaultEnableHeadlessDispatch[machineTag_String] :=
  Module[{p = iSVATHeadlessConfigPath[machineTag], w},
    If[p === $Failed,
      Return[<|"Status" -> "Failed", "Reason" -> "RootUnavailable"|>]];
    w = iSVATAtomicWriteJSON[p, <|
      "Enabled" -> True, "MachineTag" -> machineTag,
      "UpdatedAtUTC" -> iSVATUTCNow[], "By" -> iSVATMachineTag[]|>];
    If[w === $Failed,
      <|"Status" -> "Failed", "Reason" -> "WriteFailed", "Path" -> p|>,
      <|"Status" -> "Enabled", "MachineTag" -> machineTag, "Path" -> p,
        "Note" -> "Takes effect on the target's next service dispatch tick; " <>
          "restart the target's SourceVault service once so the execution " <>
          "stack is preloaded at startup."|>]];
SourceVaultEnableHeadlessDispatch[] :=
  SourceVaultEnableHeadlessDispatch[iSVATMachineTag[]];

SourceVaultDisableHeadlessDispatch[machineTag_String] :=
  Module[{p = iSVATHeadlessConfigPath[machineTag], w},
    If[p === $Failed,
      Return[<|"Status" -> "Failed", "Reason" -> "RootUnavailable"|>]];
    w = iSVATAtomicWriteJSON[p, <|
      "Enabled" -> False, "MachineTag" -> machineTag,
      "UpdatedAtUTC" -> iSVATUTCNow[], "By" -> iSVATMachineTag[]|>];
    If[w === $Failed,
      <|"Status" -> "Failed", "Reason" -> "WriteFailed", "Path" -> p|>,
      <|"Status" -> "Disabled", "MachineTag" -> machineTag, "Path" -> p|>]];
SourceVaultDisableHeadlessDispatch[] :=
  SourceVaultDisableHeadlessDispatch[iSVATMachineTag[]];

(* ---- lazy execution stack ----
   SourceVaultRunWorkflowAsync needs SourceVault_workflowregistry.wl plus the
   ClaudeOrchestrator`Workflow` engine (ClaudeOrchestrator_workflow.wl, which
   chain-loads claudecode.wl); the external runner itself is self-bootstrapped
   by SourceVaultRunWorkflowAsync. Verified headless-loadable end-to-end
   (wolframscript probe 2026-07-08: load -> submit -> child Completed).
   SourceVault_diagnostics.wl is optional and only feeds the process-seat
   guard (iSVATProcessSeatsFree; Missing["Unknown"] without it never blocks). *)

iSVATHeadlessStackReadyQ[] :=
  Length[DownValues[SourceVault`SourceVaultRunWorkflowAsync]] > 0 &&
    Length[Names["ClaudeOrchestrator`Workflow`ClaudeSubmitExternalHeldExprJob"]] > 0 &&
    Length[DownValues[
      ClaudeOrchestrator`Workflow`ClaudeSubmitExternalHeldExprJob]] > 0;

iSVATEnsureHeadlessExecStack[] :=
  Module[{dir = $iSVATPackageDir, loaded = {}, files},
    If[iSVATHeadlessStackReadyQ[],
      Return[<|"Status" -> "Ready", "Loaded" -> {}|>]];
    If[!StringQ[dir] || dir === "" || !DirectoryQ[dir],
      Return[<|"Status" -> "NoPackageDir"|>]];
    files = {
      (* readyQ-per-file so a reload never re-Gets what is already present *)
      {"SourceVault_diagnostics.wl",
        "SourceVault`SourceVaultDiagnosticsLicenseProbe"},
      {"SourceVault_workflowregistry.wl",
        "SourceVault`SourceVaultRunWorkflowAsync"},
      {"ClaudeOrchestrator_workflow.wl",
        "ClaudeOrchestrator`Workflow`ClaudeSubmitExternalHeldExprJob"}};
    Scan[
      Function[{fileSpec},
        Module[{f = fileSpec[[1]], symName = fileSpec[[2]], p, haveQ},
          (* success = the file's marker symbol is DEFINED, not "no messages
             during Get" (the claudecode chain emits benign headless warnings
             like FrontEndObject::notavail that would trip Check) *)
          haveQ := Length[Names[symName]] > 0 &&
            TrueQ[Quiet @ Check[
              ToExpression[symName, InputForm,
                Function[s, Length[DownValues[s]] > 0, {HoldAll}]], False]];
          p = FileNameJoin[{dir, f}];
          If[!haveQ && FileExistsQ[p],
            Quiet @ Check[
              Block[{$CharacterEncoding = "UTF-8"}, Get[p]], Null];
            AppendTo[loaded, f <> If[haveQ, "", ":LoadFailed"]]]]],
      files];
    <|"Status" -> If[iSVATHeadlessStackReadyQ[], "Ready", "Unavailable"],
      "Loaded" -> loaded|>];

(* the executor activation inside SourceVaultRunWorkflowAsync registers the
   external-job poll on claudecode's shared polling base, which CREATES a
   real ScheduledTask -- unwanted background concurrency in a service kernel
   whose contract is one deterministic loop. Unregister it again after
   dispatching; the headless tick pumps the poll itself. When all entries are
   gone the shared task self-stops on its next tick. *)
iSVATQuiesceExternalPollTicks[] :=
  Module[{unreg = iSVATClaudeSym["ClaudeUnregisterPollingTick"], key},
    If[unreg === $Failed, Return[Null]];
    key = Quiet @ Check[ClaudeRuntime`$ClaudeExternalPollTickKey, $Failed];
    If[!StringQ[key], key = "external-job-poll"];
    Quiet @ Check[unreg[key], Null];
    Quiet @ Check[unreg[key <> "-subkernel"], Null];
    Null];

(* pump the external-job poll once (net GC / completion bookkeeping); weak *)
iSVATPumpExternalJobPoll[] :=
  If[Length[Names[
      "ClaudeOrchestrator`Workflow`ClaudeExternalJobPollTick"]] > 0 &&
     Length[DownValues[
       ClaudeOrchestrator`Workflow`ClaudeExternalJobPollTick]] > 0,
    Quiet @ Check[
      ClaudeOrchestrator`Workflow`ClaudeExternalJobPollTick[], Null],
    Null];

(* ---- the dispatch-only tick ---- *)

If[!AssociationQ[$iSVATLastHeadlessDispatchResult],
  $iSVATLastHeadlessDispatchResult = <||>];

(* stage marker for post-mortem of a WEDGED tick (rapterlake4t 2026-07-08:
   the loop froze between the run-record append and the tick-end log, inside
   a non-abortable I/O block that TimeConstrained could not cut). The marker
   file (autotrigger/headless/<tag>.stage.json, Dropbox-visible) records the
   last ENTERED phase, so a remote observer can see exactly where it died.
   Written only on ACTIVE ticks (eligible jobs or pending/finalizable runs)
   to avoid per-minute Dropbox churn when idle. *)
iSVATHeadlessStagePath[] :=
  Module[{root = iSVATRoot[]},
    If[root === $Failed, $Failed,
      FileNameJoin[{root, "autotrigger", "headless",
        ToLowerCase[iSVATMachineTag[]] <> ".stage.json"}]]];

iSVATHeadlessStage[stage_String] :=
  Module[{p = iSVATHeadlessStagePath[]},
    If[p =!= $Failed,
      Quiet @ Check[iSVATAtomicWriteJSON[p, <|
        "Stage" -> stage, "AtUTC" -> iSVATUTCNow[],
        "PID" -> $ProcessID|>], Null]];
    Null];

Options[SourceVaultAutoTriggerHeadlessDispatchTick] = {
  "MaxRuns" -> 4, "Force" -> False};

SourceVaultAutoTriggerHeadlessDispatchTick[opts : OptionsPattern[]] :=
  Module[{maxRuns, completed, eligible, active, stack = Missing["NotNeeded"],
          disp = Missing["NoEligibleJobs"], pub, r},
    If[!TrueQ[OptionValue["Force"]] &&
       !TrueQ[SourceVaultHeadlessDispatchEnabledQ[]],
      Return[<|"Status" -> "Disabled"|>]];
    If[iSVATAsyncActiveQ[], Return[<|"Status" -> "DeferredAsyncActive"|>]];
    maxRuns = OptionValue["MaxRuns"];
    (* cheap pre-scan BEFORE loading anything heavy: is there actually an
       eligible pending CatalogWorkflow job for this machine? *)
    completed = iSVATCompletedSlots[];
    eligible = Select[iSVATReadJobs[],
      Lookup[#, "Status", ""] === "Built" &&
        iSVATCatalogTargetQ[#] && iSVATJobEligibleHereQ[#] &&
        !MemberQ[completed, Lookup[#, "DispatchSlotKey", Null]] &];
    active = eligible =!= {} || $iSVATCatalogRunsPending =!= <||>;
    If[eligible =!= {},
      iSVATHeadlessStage["EnsureStack"];
      stack = iSVATEnsureHeadlessExecStack[];
      If[Lookup[stack, "Status", ""] === "Ready",
        iSVATHeadlessStage["Dispatch"];
        disp = SourceVaultAutoTriggerDispatchCatalogRuns["MaxRuns" -> maxRuns];
        iSVATHeadlessStage["Quiesce"];
        iSVATQuiesceExternalPollTicks[],
        disp = <|"Status" -> "ExecStackUnavailable", "Detail" -> stack|>]];
    (* bookkeeping every tick: engine net GC, in-memory finalize/publish,
       stateless orphan recovery (none of these need the exec stack). Each
       phase gets its own TimeConstrained so one slow phase cannot eat the
       whole tick budget (non-abortable I/O can still block -- the stage
       marker above is the post-mortem for that case). *)
    If[active, iSVATHeadlessStage["PumpEnginePoll"]];
    Quiet @ TimeConstrained[iSVATPumpExternalJobPoll[], 30, Null];
    If[active, iSVATHeadlessStage["PollCatalogRuns"]];
    Quiet @ TimeConstrained[Check[iSVATPollCatalogRuns[], Null], 60, Null];
    If[active, iSVATHeadlessStage["Publish"]];
    pub = Quiet @ TimeConstrained[
      Check[SourceVaultAutoTriggerPublishCatalogRuns[], $Failed], 60, $Failed];
    If[active, iSVATHeadlessStage["Done"]];
    r = <|"Status" -> "Ticked", "AtUTC" -> iSVATUTCNow[],
      "MachineTag" -> iSVATMachineTag[],
      "EligibleJobs" -> Length[eligible],
      "ExecStack" -> If[AssociationQ[stack],
        Lookup[stack, "Status", "?"], stack],
      "Dispatch" -> If[AssociationQ[disp],
        KeyTake[disp, {"Status", "Submitted", "Results"}], disp],
      "PendingRuns" -> Keys[$iSVATCatalogRunsPending],
      "Publish" -> If[AssociationQ[pub],
        KeyTake[pub, {"Orphans", "Finalized"}], pub]|>;
    $iSVATLastHeadlessDispatchResult = r;
    r];

(* ============================================================
   Prompt -> TriggerSpec (spec 10). Deterministic-first: a small
   pattern layer covers the common Japanese / English forms with
   NO LLM (auditable, testable headless, privacy-neutral):
     schedule   \:6bce\:9031<\:66dc\:65e5>HH:MM / \:9694\:9031 / \:6bce\:65e5 / \:6bce\:671d / \:6bce\:6708D\:65e5 /
                N\:6642\:9593\:3054\:3068 / N\:5206\:3054\:3068 / ISO datetime / YYYY\:5e74M\:6708D\:65e5 /
                N\:6642\:9593\:5f8c (timer) / weekly / daily / every N hours
     condition  sv:// URIs (+ \:66f4\:65b0 / updated) -> SourceVaultEvent
     placement  "<tag>\:3067\:5b9f\:884c" / "run on <tag>" / any known machine
                tag mentioned -> SpecificMachine + RequiredMachineTags
     runPolicy  priority words, "1\:56de\:3060\:3051" -> MaxRunsPerWindow 1/day
   An optional LLM hook (SourceVaultAutoTriggerPromptLLM or option
   "LLMFunction") fills ONLY the slots the deterministic layer left
   open (currently invoked when the schedule is unparsed). Its
   output is JSON: RawJSON-parsed, key-whitelisted, and validated
   through SourceVaultValidateAutoTrigger - never ToExpression
   (spec 10.2 / this file's WXF rationale). The original prompt is
   stored HashOnly (privacy default). The returned spec always has
   Enabled -> False: parse -> user review -> register -> enable.
   ============================================================ *)

$iSVATAsciiWordChar = Alternatives @@ Join[
  CharacterRange["a", "z"], CharacterRange["A", "Z"],
  CharacterRange["0", "9"], {"-", "_"}];

$iSVATWeekdayJP = <|"\:6708" -> "Monday", "\:706b" -> "Tuesday",
  "\:6c34" -> "Wednesday", "\:6728" -> "Thursday", "\:91d1" -> "Friday",
  "\:571f" -> "Saturday", "\:65e5" -> "Sunday"|>;

$iSVATWeekdayEN = {"Monday", "Tuesday", "Wednesday", "Thursday", "Friday",
  "Saturday", "Sunday"};

(* first explicit time of day: HH:MM / H\:6642M\:5206 / H\:6642\:534a / H\:6642.
   "N\:6642\:9593" (duration) is stripped first so "3\:6642\:9593\:3054\:3068" is not 3:00. *)
iSVATPromptTime[s_String] :=
  Module[{s2, t},
    s2 = StringReplace[s, DigitCharacter .. ~~ "\:6642\:9593" -> ""];
    t = StringCases[s2, h : Repeated[DigitCharacter, {1, 2}] ~~ ":" ~~
        m : Repeated[DigitCharacter, {2}] :> {FromDigits[h], FromDigits[m]}, 1];
    If[t === {},
      t = StringCases[s2, h : Repeated[DigitCharacter, {1, 2}] ~~ "\:6642" ~~
          m : Repeated[DigitCharacter, {1, 2}] ~~ "\:5206" :>
          {FromDigits[h], FromDigits[m]}, 1]];
    If[t === {},
      t = StringCases[s2, h : Repeated[DigitCharacter, {1, 2}] ~~
          "\:6642\:534a" :> {FromDigits[h], 30}, 1]];
    If[t === {},
      t = StringCases[s2, h : Repeated[DigitCharacter, {1, 2}] ~~ "\:6642" :>
          {FromDigits[h], 0}, 1]];
    If[t === {}, Missing["NoTime"], First[t]]];

iSVATPromptWeekday[s_String] :=
  Module[{jp, en},
    jp = StringCases[s,
      (d : (Alternatives @@ Keys[$iSVATWeekdayJP])) ~~ "\:66dc" :> d, 1];
    If[jp =!= {}, Return[$iSVATWeekdayJP[First[jp]]]];
    en = StringCases[s, Alternatives @@ $iSVATWeekdayEN, 1, IgnoreCase -> True];
    If[en =!= {}, Capitalize[ToLowerCase[First[en]]], Missing["NoWeekday"]]];

iSVATPromptISODateTime[s_String] :=
  StringCases[s,
    y : Repeated[DigitCharacter, {4}] ~~ "-" ~~
      mo : Repeated[DigitCharacter, {2}] ~~ "-" ~~
      d : Repeated[DigitCharacter, {2}] ~~ "T" ~~
      h : Repeated[DigitCharacter, {2}] ~~ ":" ~~
      mi : Repeated[DigitCharacter, {2}] :>
      {FromDigits[y], FromDigits[mo], FromDigits[d], FromDigits[h],
       FromDigits[mi]}, 1];

iSVATPromptISODate[s_String] :=
  StringCases[s,
    y : Repeated[DigitCharacter, {4}] ~~ "-" ~~
      mo : Repeated[DigitCharacter, {2}] ~~ "-" ~~
      d : Repeated[DigitCharacter, {2}] :>
      {FromDigits[y], FromDigits[mo], FromDigits[d]}, 1];

iSVATPromptJPDate[s_String] :=
  StringCases[s,
    y : Repeated[DigitCharacter, {4}] ~~ "\:5e74" ~~
      mo : Repeated[DigitCharacter, {1, 2}] ~~ "\:6708" ~~
      d : Repeated[DigitCharacter, {1, 2}] ~~ "\:65e5" :>
      {FromDigits[y], FromDigits[mo], FromDigits[d]}, 1];

(* -> <|"Schedule" -> assoc | Missing, "Questions" -> {...}, "Notes" -> {...}|> *)
iSVATPromptSchedule[s_String, tz_String, nowD_] :=
  Module[{time = iSVATPromptTime[s], questions = {}, notes = {}, everyN, wd,
          fields, interval, isoDT, isoD, jpD, rel, monthly, hour, minute, sched},
    hour = If[ListQ[time], time[[1]], 0];
    minute = If[ListQ[time], time[[2]], 0];
    (* every N hours / minutes *)
    everyN = StringCases[s, n : DigitCharacter .. ~~ "\:6642\:9593" ~~
        ("\:3054\:3068" | "\:304a\:304d") :> FromDigits[n], 1];
    If[everyN =!= {},
      Return[<|"Schedule" -> <|"Kind" -> "CalendarPattern", "TimeZone" -> tz,
          "Fields" -> <|"Hour" -> <|"Every" -> First[everyN]|>, "Minute" -> 0|>|>,
        "Questions" -> {}, "Notes" -> {"EveryNHours"}|>]];
    everyN = StringCases[s, n : DigitCharacter .. ~~ "\:5206" ~~
        ("\:3054\:3068" | "\:304a\:304d") :> FromDigits[n], 1];
    If[everyN =!= {},
      (* Hour -> All is REQUIRED: iSVATResolveFields defaults an absent Hour to
         0, which would restrict "every N minutes" to the midnight hour only.
         "N minutes" means every hour. *)
      Return[<|"Schedule" -> <|"Kind" -> "CalendarPattern", "TimeZone" -> tz,
          "Fields" -> <|"Hour" -> All, "Minute" -> <|"Every" -> First[everyN]|>|>|>,
        "Questions" -> {}, "Notes" -> {"EveryNMinutes"}|>]];
    (* weekly / biweekly *)
    If[StringContainsQ[s, "\:6bce\:9031"] || StringContainsQ[s, "\:9694\:9031"] ||
       StringContainsQ[s, ("2" | "\:4e8c") ~~ "\:9031\:9593\:304a\:304d"] ||
       StringContainsQ[s, "every week", IgnoreCase -> True] ||
       StringContainsQ[s, "weekly", IgnoreCase -> True],
      wd = iSVATPromptWeekday[s];
      If[!StringQ[wd],
        AppendTo[questions,
          "WeekdayMissing: which weekday should the weekly schedule fire on?"]];
      If[!ListQ[time],
        AppendTo[questions,
          "TimeMissing: what time of day should it fire? (assumed 00:00)"]];
      fields = <|"Hour" -> hour, "Minute" -> minute|>;
      If[StringQ[wd], fields = Prepend[fields, "Weekday" -> wd]];
      interval = Missing[];
      If[StringContainsQ[s, "\:9694\:9031"] ||
         StringContainsQ[s, ("2" | "\:4e8c") ~~ "\:9031\:9593\:304a\:304d"],
        isoD = iSVATPromptISODate[s];
        If[isoD === {},
          AppendTo[questions,
            "BiweeklyAnchorMissing: an every-2-weeks schedule needs an anchor date (e.g. 2026-07-04); which week is the first?"];
          interval = <|"Unit" -> "Weeks", "Every" -> 2|>,
          interval = <|"Unit" -> "Weeks", "Every" -> 2,
            "AnchorDate" -> DateObject[First[isoD], TimeZone -> tz]|>]];
      sched = <|"Kind" -> "CalendarPattern", "TimeZone" -> tz,
        "Fields" -> fields|>;
      If[AssociationQ[interval], sched = Append[sched, "Interval" -> interval]];
      Return[<|"Schedule" -> sched, "Questions" -> questions,
        "Notes" -> notes|>]];
    (* monthly: \:6bce\:6708D\:65e5 *)
    monthly = StringCases[s, "\:6bce\:6708" ~~ d : DigitCharacter .. ~~
        "\:65e5" :> FromDigits[d], 1];
    If[monthly =!= {},
      If[!ListQ[time],
        AppendTo[questions,
          "TimeMissing: what time of day should it fire? (assumed 00:00)"]];
      Return[<|"Schedule" -> <|"Kind" -> "CalendarPattern", "TimeZone" -> tz,
          "Fields" -> <|"Day" -> First[monthly], "Hour" -> hour,
            "Minute" -> minute|>|>,
        "Questions" -> questions, "Notes" -> notes|>]];
    (* daily *)
    If[StringContainsQ[s, "\:6bce\:65e5"] || StringContainsQ[s, "\:6bce\:671d"] ||
       StringContainsQ[s, "every day", IgnoreCase -> True] ||
       StringContainsQ[s, "daily", IgnoreCase -> True],
      If[!ListQ[time],
        If[StringContainsQ[s, "\:6bce\:671d"],
          hour = 7; minute = 0;
          AppendTo[questions,
            "TimeAssumed: 'every morning' interpreted as 07:00; confirm the time"],
          AppendTo[questions,
            "TimeMissing: what time of day should it fire? (assumed 00:00)"]]];
      Return[<|"Schedule" -> <|"Kind" -> "CalendarPattern", "TimeZone" -> tz,
          "Fields" -> <|"Hour" -> hour, "Minute" -> minute|>|>,
        "Questions" -> questions, "Notes" -> notes|>]];
    (* absolute alarm: ISO datetime / ISO date / YYYY\:5e74M\:6708D\:65e5 *)
    isoDT = iSVATPromptISODateTime[s];
    If[isoDT =!= {},
      Return[<|"Schedule" -> <|"Kind" -> "Alarm",
          "DateTime" -> DateObject[Join[First[isoDT], {0}], TimeZone -> tz],
          "TimeZone" -> tz|>,
        "Questions" -> {}, "Notes" -> {}|>]];
    jpD = iSVATPromptJPDate[s];
    If[jpD === {}, jpD = iSVATPromptISODate[s]];
    If[jpD =!= {},
      If[!ListQ[time],
        AppendTo[questions,
          "TimeMissing: what time of day should it fire? (assumed 00:00)"]];
      Return[<|"Schedule" -> <|"Kind" -> "Alarm",
          "DateTime" -> DateObject[Join[First[jpD], {hour, minute, 0}],
            TimeZone -> tz],
          "TimeZone" -> tz|>,
        "Questions" -> questions, "Notes" -> {}|>]];
    (* relative timer: N\:6642\:9593\:5f8c / N\:5206\:5f8c / N\:65e5\:5f8c. Timer needs a concrete
       anchor (iSVATScheduleMatchImpl); "when enabled" is not knowable at
       parse time, so anchor = parse time, flagged in Notes. *)
    rel = StringCases[s, n : DigitCharacter .. ~~
        (u : ("\:6642\:9593" | "\:5206" | "\:65e5")) ~~ "\:5f8c" :>
        {FromDigits[n], u}, 1];
    If[rel =!= {},
      Return[<|"Schedule" -> <|"Kind" -> "Timer",
          "After" -> <|"Quantity" -> rel[[1, 1]],
            "Unit" -> Switch[rel[[1, 2]],
              "\:6642\:9593", "Hours", "\:5206", "Minutes", _, "Days"]|>,
          "Anchor" -> nowD|>,
        "Questions" -> {}, "Notes" -> {"TimerAnchorSetToParseTime"}|>]];
    <|"Schedule" -> Missing["Unparsed"],
      "Questions" -> {
        "ScheduleMissing: when should this trigger fire? (e.g. '\:6bce\:9031\:91d1\:66dc 03:00', an ISO datetime, or '3\:6642\:9593\:3054\:3068')"},
      "Notes" -> {}|>];

(* machine placement: known tags mentioned anywhere, or an ASCII word right
   before a placement cue ("\:3067\:5b9f\:884c" | "\:3067\:8d70\:3089" | "\:4e0a\:3067" | "\:306b\:56fa\:5b9a") /
   after "run on". Tokens that are part of an sv:// URI are excluded. *)
iSVATPromptPlacement[s_String, knownTags_List] :=
  Module[{known = Select[knownTags, StringQ], uris, byName, cueJP, cueEN,
          cueTags, found, unknown},
    uris = StringCases[s, "sv://" ~~ ($iSVATAsciiWordChar | "/" | ".") ..];
    byName = Select[known, StringContainsQ[s, #, IgnoreCase -> True] &];
    cueJP = StringCases[s,
      (w : ($iSVATAsciiWordChar ..)) ~~ Repeated[WhitespaceCharacter, {0, 2}] ~~
        ("\:3067\:5b9f\:884c" | "\:3067\:8d70\:3089" | "\:4e0a\:3067" |
         "\:306b\:56fa\:5b9a") :> w];
    cueEN = StringCases[s,
      ("run on " | "execute on " | "only on " | "runs on ") ~~
        (w : ($iSVATAsciiWordChar ..)) :> w, IgnoreCase -> True];
    cueTags = Select[Join[cueJP, cueEN],
      StringLength[#] >= 3 &&
        StringMatchQ[#, ___ ~~ LetterCharacter ~~ ___] &];
    (* a token that is merely the tail of an sv:// URI is not a machine tag *)
    cueTags = Select[cueTags,
      Function[w, !AnyTrue[uris, StringContainsQ[#, w] &]]];
    found = DeleteDuplicatesBy[Join[byName, cueTags], ToLowerCase];
    If[found === {},
      Return[<|"Placement" -> Missing["None"], "Warnings" -> {}|>]];
    unknown = Select[found,
      !MemberQ[ToLowerCase /@ known, ToLowerCase[#]] &];
    <|"Placement" -> <|"Mode" -> "SpecificMachine",
        "RequiredMachineTags" -> found, "Failover" -> False|>,
      "Warnings" -> ("MachineTagNotRegistered:" <> # & /@ unknown)|>];

iSVATPromptCondition[s_String] :=
  Module[{uris, upd, atoms},
    uris = DeleteDuplicates @ StringCases[s,
      u : ("sv://" ~~ ($iSVATAsciiWordChar | "/" | ".") ..) :> u];
    If[uris === {},
      Return[<|"Condition" -> Missing["None"], "Warnings" -> {}|>]];
    upd = StringContainsQ[s, "\:66f4\:65b0"] ||
      StringContainsQ[s, "updat", IgnoreCase -> True];
    atoms = (<|"Atom" -> "SourceVaultEvent", "URI" -> #,
        "EventType" -> "Updated", "Since" -> "LastSuccessfulFire"|> &) /@ uris;
    <|"Condition" -> If[Length[atoms] === 1, First[atoms],
        <|"AnyOf" -> atoms|>],
      "Warnings" -> If[upd, {},
        {"URIFoundWithoutUpdateKeyword:AssumedUpdated"}]|>];

iSVATPromptRunPolicy[s_String] :=
  Module[{p = <||>, prio},
    prio = Which[
      StringContainsQ[s, "critical", IgnoreCase -> True] ||
        StringContainsQ[s, "\:6700\:512a\:5148"], "Critical",
      StringContainsQ[s, "\:9ad8\:512a\:5148"] ||
        StringContainsQ[s, "\:512a\:5148\:5ea6\:9ad8"] ||
        StringContainsQ[s, "\:91cd\:8981"], "High",
      StringContainsQ[s, "\:4f4e\:512a\:5148"], "Low",
      True, Missing[]];
    If[StringQ[prio], p = Append[p, "Priority" -> prio]];
    If[StringContainsQ[s, ("1" | "\:4e00") ~~ "\:56de\:3060\:3051"] ||
       StringContainsQ[s, "only once", IgnoreCase -> True] ||
       StringContainsQ[s, "once per day", IgnoreCase -> True],
      p = Append[p, "MaxRunsPerWindow" -> <|"Count" -> 1, "Window" -> "Day"|>]];
    p];

(* ---- optional LLM fill (spec 10.2 contract) ---- *)

If[!ValueQ[SourceVaultAutoTriggerPromptLLM],
  SourceVaultAutoTriggerPromptLLM = Automatic];

$iSVATPromptLLMInstruction =
  "Convert the user's natural-language auto-trigger request into ONE JSON \
object and return ONLY that JSON (no prose, no code fences). Keys (use null \
when the prompt does not specify): \"schedule\", \"condition\", \"runPolicy\", \
\"executionPlacement\", \"explanation\", \"warnings\", \"questions\". \
\"schedule\" examples: {\"Kind\":\"CalendarPattern\",\"TimeZone\":\"Asia/Tokyo\",\
\"Fields\":{\"Weekday\":\"Friday\",\"Hour\":3,\"Minute\":0}} or \
{\"Kind\":\"Alarm\",\"DateTime\":\"2026-07-01T03:00:00\"}. \"condition\": \
{\"Atom\":\"SourceVaultEvent\",\"URI\":\"sv://...\",\"EventType\":\"Updated\",\
\"Since\":\"LastSuccessfulFire\"} or {\"AnyOf\":[...]} / {\"AllOf\":[...]}. \
\"executionPlacement\": {\"Mode\":\"SpecificMachine\",\
\"RequiredMachineTags\":[\"...\"]} ONLY when a specific machine/PC is named. \
\"runPolicy\": {\"Priority\":\"Normal\",\"MaxRunsPerWindow\":{\"Count\":1,\
\"Window\":\"Day\"}}. \"questions\": clarification questions when ambiguous.";

(* take the outermost {...} span (tolerates prose / code fences around it) *)
iSVATExtractJSONObject[t_String] :=
  Module[{i = StringPosition[t, "{", 1], j = StringPosition[t, "}"]},
    If[i === {} || j === {} || j[[-1, 2]] < i[[1, 1]], t,
      StringTake[t, {i[[1, 1]], j[[-1, 2]]}]]];

(* trap #28 (promptrouter): prefer Developer`ReadRawJSONString, fall back to
   ImportString RawJSON. Data only - never ToExpression. *)
iSVATParseJSONish[t_String] :=
  Module[{txt = iSVATExtractJSONObject[t], p},
    p = Quiet @ Check[Developer`ReadRawJSONString[txt], $Failed];
    If[!AssociationQ[p],
      p = Quiet @ Check[ImportString[txt, "RawJSON"], $Failed]];
    If[AssociationQ[p], p, $Failed]];

iSVATPromptLLMFill[llmFn_, prompt_String, tz_String] :=
  Module[{raw, parsed, out = <||>},
    raw = Quiet @ Check[
      llmFn[$iSVATPromptLLMInstruction <> "\nDefault TimeZone: " <> tz <>
        "\nUser request:\n" <> prompt], $Failed];
    If[!StringQ[raw], Return[<|"Status" -> "LLMFailed"|>]];
    parsed = iSVATParseJSONish[raw];
    If[parsed === $Failed, Return[<|"Status" -> "LLMJSONParseFailed"|>]];
    Scan[
      Function[kv,
        With[{v = Lookup[parsed, First[kv], Null]},
          If[AssociationQ[v] && v =!= <||>, out[Last[kv]] = v]]],
      {"schedule" -> "Schedule", "condition" -> "Condition",
       "runPolicy" -> "RunPolicy",
       "executionPlacement" -> "ExecutionPlacement"}];
    If[StringQ[Lookup[parsed, "explanation", Null]],
      out["Explanation"] = parsed["explanation"]];
    Scan[
      Function[k,
        With[{v = Lookup[parsed, k, Null]},
          If[ListQ[v], out[Capitalize[k]] = Select[v, StringQ]]]],
      {"warnings", "questions"}];
    Append[out, "Status" -> "OK"]];

(* ---- human-readable summaries (ASCII; the UI can localize) ---- *)

iSVATDescribeSchedule[s_Association] :=
  Module[{k = Lookup[s, "Kind", "?"], f, iv},
    Switch[k,
      "CalendarPattern",
        f = Lookup[s, "Fields", <||>];
        iv = Lookup[s, "Interval", Missing[]];
        StringRiffle[{
          "CalendarPattern",
          If[KeyExistsQ[f, "Weekday"],
            "Weekday=" <> ToString[f["Weekday"]], Nothing],
          If[KeyExistsQ[f, "Day"],
            "Day=" <> ToString[f["Day"], InputForm], Nothing],
          "Time=" <> ToString[Lookup[f, "Hour", 0], InputForm] <> ":" <>
            ToString[Lookup[f, "Minute", 0], InputForm],
          If[AssociationQ[iv],
            "Every" <> ToString[Lookup[iv, "Every", 1]] <> "Weeks(anchor=" <>
              ToString[Lookup[iv, "AnchorDate", "?"]] <> ")", Nothing],
          "TZ=" <> ToString[Lookup[s, "TimeZone", "?"]]}, " "],
      "Alarm", "Alarm " <> ToString[Lookup[s, "DateTime", "?"]],
      "Timer", "Timer after " <> ToString[Lookup[s, "After", <||>], InputForm] <>
        " (anchor=" <> ToString[Lookup[s, "Anchor", "?"]] <> ")",
      _, ToString[k]]];

iSVATDescribeCondition[c_Association] :=
  Which[
    KeyExistsQ[c, "Atom"],
      ToString[Lookup[c, "Atom", "?"]] <> " " <>
        ToString[Lookup[c, "URI", Lookup[c, "SourceId", ""]]] <> " " <>
        ToString[Lookup[c, "EventType", ""]],
    KeyExistsQ[c, "AnyOf"],
      "AnyOf[" <> StringRiffle[
        iSVATDescribeCondition /@ Select[Lookup[c, "AnyOf", {}], AssociationQ],
        "; "] <> "]",
    KeyExistsQ[c, "AllOf"],
      "AllOf[" <> StringRiffle[
        iSVATDescribeCondition /@ Select[Lookup[c, "AllOf", {}], AssociationQ],
        "; "] <> "]",
    True, ToString[c, InputForm]];

(* ---- public entry ---- *)

Options[SourceVaultParseAutoTriggerPrompt] = {
  "TimeZone" -> "Asia/Tokyo",
  "KnownMachineTags" -> Automatic,
  "LLMFunction" -> Automatic,
  "Now" -> Automatic};

SourceVaultParseAutoTriggerPrompt[prompt_String,
    target_Association : <||>, opts : OptionsPattern[]] :=
  Module[{tz, known, llmFn, nowD, schedR, sched, questions, warns, notes,
          placeR, place, condR, cond, runPol, llmFill, parsedBy, tid, spec,
          v, status, expl, tt, targId, nextFire},
    tz = OptionValue["TimeZone"];
    If[!StringQ[tz], tz = "Asia/Tokyo"];
    known = OptionValue["KnownMachineTags"];
    If[!ListQ[known], known = iSVATKnownMachineTags[]];
    llmFn = OptionValue["LLMFunction"];
    If[llmFn === Automatic, llmFn = SourceVaultAutoTriggerPromptLLM];
    nowD = With[{n = OptionValue["Now"]},
      If[n === Automatic, TimeZoneConvert[Now, tz],
        With[{d = iSVATToDate[n]},
          If[d === $Failed, TimeZoneConvert[Now, tz], d]]]];
    (* deterministic layer *)
    schedR = iSVATPromptSchedule[prompt, tz, nowD];
    sched = schedR["Schedule"];
    questions = schedR["Questions"];
    notes = schedR["Notes"];
    placeR = iSVATPromptPlacement[prompt, known];
    condR = iSVATPromptCondition[prompt];
    runPol = iSVATPromptRunPolicy[prompt];
    warns = Join[Lookup[placeR, "Warnings", {}], Lookup[condR, "Warnings", {}]];
    place = Lookup[placeR, "Placement", Missing[]];
    cond = Lookup[condR, "Condition", Missing[]];
    parsedBy = <|"Provider" -> "Deterministic", "Model" -> Missing["None"]|>;
    (* optional LLM fill for the slots the deterministic layer left open *)
    If[!AssociationQ[sched] && llmFn =!= Automatic && llmFn =!= None,
      llmFill = iSVATPromptLLMFill[llmFn, prompt, tz];
      If[Lookup[llmFill, "Status", ""] === "OK",
        parsedBy = <|"Provider" -> "LLMHook", "Model" -> Missing["Unknown"]|>;
        If[!AssociationQ[sched] &&
           AssociationQ[Lookup[llmFill, "Schedule", Null]],
          sched = llmFill["Schedule"];
          questions = Select[questions,
            !StringStartsQ[#, "ScheduleMissing"] &]];
        If[!AssociationQ[cond] &&
           AssociationQ[Lookup[llmFill, "Condition", Null]],
          cond = llmFill["Condition"]];
        If[!AssociationQ[place] &&
           AssociationQ[Lookup[llmFill, "ExecutionPlacement", Null]],
          place = llmFill["ExecutionPlacement"]];
        If[runPol === <||> &&
           AssociationQ[Lookup[llmFill, "RunPolicy", Null]],
          runPol = llmFill["RunPolicy"]];
        questions = Join[questions, Lookup[llmFill, "Questions", {}]];
        warns = Join[warns, Lookup[llmFill, "Warnings", {}]],
        AppendTo[warns,
          "LLMFillFailed:" <> ToString[Lookup[llmFill, "Status", "?"]]]]];
    tt = Lookup[target, "TargetType", Missing[]];
    targId = Lookup[target, "TargetId", Missing[]];
    If[!StringQ[tt] || !StringQ[targId],
      AppendTo[questions,
        "TargetMissing: TargetType/TargetId must be supplied by the caller (UI row)"]];
    tid = SourceVaultNewAutoTriggerId[];
    spec = <|
      "Type" -> "AutoTrigger",
      "SchemaVersion" -> "0.1",
      "TriggerId" -> tid,
      "Name" -> Lookup[target, "DisplayName",
        If[StringQ[targId], targId, "auto-trigger"]],
      "Target" -> target,
      "Enabled" -> False,
      "Owner" -> <|"Mode" -> "OwnerMachine", "OwnerMachineTag" -> Automatic|>,
      "Schedule" -> If[AssociationQ[sched], sched, <||>],
      "PromptSource" -> <|
        "OriginalPromptStorage" -> "HashOnly",
        "OriginalPromptHash" -> Quiet @ Check[
          Hash[prompt, "SHA256", "HexString"], Missing["HashFailed"]],
        "ParsedBy" -> parsedBy|>,
      "CreatedBy" -> "User"|>;
    If[AssociationQ[cond], spec = Append[spec, "Condition" -> cond]];
    If[AssociationQ[place], spec = Append[spec, "ExecutionPlacement" -> place]];
    If[AssociationQ[runPol] && runPol =!= <||>,
      spec = Append[spec, "RunPolicy" -> runPol]];
    v = SourceVaultValidateAutoTrigger[spec];
    warns = Join[warns, Lookup[v, "Warnings", {}]];
    nextFire = If[AssociationQ[sched] && sched =!= <||>,
      Quiet @ Check[
        SourceVaultAutoTriggerNextFire[sched, nowD, "HorizonDays" -> 62],
        Missing["PreviewFailed"]],
      Missing["NoSchedule"]];
    expl = StringRiffle[{
      "Target: " <> ToString[tt] <> ":" <> ToString[targId],
      "Schedule: " <> If[AssociationQ[sched] && sched =!= <||>,
        iSVATDescribeSchedule[sched], "UNPARSED"],
      "Condition: " <> If[AssociationQ[cond], iSVATDescribeCondition[cond],
        "none (fires on schedule alone)"],
      "Placement: " <> If[AssociationQ[place],
        ToString[Lookup[place, "Mode", "?"]] <> " " <>
          ToString[Lookup[place, "RequiredMachineTags", {}]],
        "EnvironmentIndependent (default)"],
      If[AssociationQ[runPol] && runPol =!= <||>,
        "RunPolicy: " <> ToString[Normal[runPol], InputForm], Nothing],
      "NextFire: " <> ToString[nextFire],
      "Enabled: False (review, register, then enable)"}, "\n"];
    <|"Status" -> Which[
        !TrueQ[v["Valid"]] || !AssociationQ[sched],
          If[questions =!= {}, "NeedsClarification", "Failed"],
        questions =!= {}, "NeedsClarification",
        True, "OK"],
      "TriggerSpec" -> spec,
      "Explanation" -> expl,
      "Questions" -> questions,
      "Warnings" -> DeleteDuplicates[warns],
      "Notes" -> notes,
      "Validation" -> v,
      "NextFirePreview" -> nextFire|>];

(* ============================================================
   UI layer (spec section 8 / 9): list-display classification,
   per-trigger row data, and a standalone panel with execution
   mode / auto-run capability / auto toggle / priority badge and
   a clickable warning icon that opens the saved (metadata-only,
   rule 90) error summary. Pure reads; no dispatch.
   ============================================================ *)

$iSVATErrorStatuses = {"Failed", "TimedOut", "WorkflowFailed", "WorkflowTimedOut"};

(* spec 9.1 \:5b9f\:884cPC column label *)
iSVATPlacementLabel[spec_Association] :=
  Module[{place = Lookup[spec, "ExecutionPlacement", Missing[]], mode, tags},
    If[!AssociationQ[place],
      Return["\:74b0\:5883\:975e\:4f9d\:5b58"]];
    mode = Lookup[place, "Mode", "EnvironmentIndependent"];
    Switch[mode,
      "SpecificMachine",
        tags = Lookup[place, "RequiredMachineTags", {}];
        If[!ListQ[tags], tags = {}];
        "\:56fa\:5b9a: " <> StringRiffle[Select[tags, StringQ], ","],
      "WorkerPool",
        "pool: " <> ToString[Lookup[place, "WorkerPool", "?"]],
      "EnvironmentIndependent", "\:74b0\:5883\:975e\:4f9d\:5b58",
      _, "\:672a\:5224\:5b9a"]];

SourceVaultAutoTriggerCapability[spec_Association] :=
  Module[{tt = Lookup[Lookup[spec, "Target", <||>], "TargetType", ""],
          feReq = iSVATWorkflowFERequiredQ[spec], cap, mode, autoable},
    {cap, mode, autoable} = Switch[tt,
      "PureComputation",
        {"HeadlessAsync", "\:5225\:30d7\:30ed\:30bb\:30b9\:975e\:30d6\:30ed\:30c3\:30af", True},
      "WorkflowRoute" | "WorkflowTemplate",
        If[feReq, {"FrontendRequired", "FE\:5fc5\:8981", False},
          {"HeadlessAsync",
           "\:5225\:30ab\:30fc\:30cd\:30eb\:975e\:30d6\:30ed\:30c3\:30af(workflow)", True}],
      "CatalogWorkflow",
        {"HeadlessAsync",
         "\:5225\:30d7\:30ed\:30bb\:30b9(\:30ab\:30bf\:30ed\:30b0)", True},
      "PromptRoute",
        {"BlockingSyncUserInitiated",
         "\:4e3b\:30ab\:30fc\:30cd\:30eb(\:624b\:52d5\:8d77\:52d5)", False},
      _, {"Unknown", "\:4e0d\:660e", False}];
    <|"AutoRunCapability" -> cap, "ExecutionMode" -> mode, "AutoEligible" -> autoable|>];

(* last non-claim run record for a trigger (Missing if none) *)
iSVATLastRunForTrigger[tid_] :=
  Module[{runs = Select[iSVATReadRuns[],
    Lookup[#, "TriggerId", ""] === tid && Lookup[#, "Status", ""] =!= "Claimed" &]},
    If[runs === {}, Missing["NoRun"], Last[runs]]];

(* cloud-safe error summary (no raw error text - rule 90) *)
iSVATTriggerErrorInfo[lastRun_] :=
  If[!AssociationQ[lastRun],
    <|"HasError" -> False, "Summary" -> Missing[]|>,
    With[{st = Lookup[lastRun, "Status", ""]},
      If[MemberQ[$iSVATErrorStatuses, st],
        <|"HasError" -> True,
          "Summary" -> <|"Status" -> st,
            "Reason" -> Lookup[lastRun, "Reason",
              Lookup[lastRun, "TerminationReason", Missing[]]],
            "FinishedAtUTC" -> Lookup[lastRun, "FinishedAtUTC", Missing[]],
            "TriggerId" -> Lookup[lastRun, "TriggerId", Missing[]],
            "WorkflowId" -> Lookup[lastRun, "WorkflowId", Missing[]],
            "SummaryURI" -> Lookup[lastRun, "SummaryURI", Missing[]]|>|>,
        <|"HasError" -> False, "Summary" -> Missing[]|>]]];

SourceVaultAutoTriggerListData[] :=
  Map[
    Function[s,
      Module[{tid = Lookup[s, "TriggerId", Missing[]], spec, cap, lastRun, err, nf},
        spec = If[StringQ[tid], SourceVaultGetAutoTrigger[tid], Missing[]];
        If[!AssociationQ[spec], spec = <||>];
        cap = SourceVaultAutoTriggerCapability[spec];
        lastRun = iSVATLastRunForTrigger[tid];
        err = iSVATTriggerErrorInfo[lastRun];
        nf = Quiet @ Check[
          SourceVaultAutoTriggerNextFire[Lookup[spec, "Schedule", <||>], iSVATUTCNow[]],
          Missing[]];
        <|"TriggerId" -> tid, "Name" -> Lookup[spec, "Name", tid],
          "TargetType" -> Lookup[Lookup[spec, "Target", <||>], "TargetType", Missing[]],
          "TargetId" -> Lookup[Lookup[spec, "Target", <||>], "TargetId", Missing[]],
          "Enabled" -> TrueQ[Lookup[spec, "Enabled", False]],
          "ExecutionMode" -> cap["ExecutionMode"],
          "Placement" -> iSVATPlacementLabel[spec],
          "AutoRunCapability" -> cap["AutoRunCapability"],
          "AutoToggle" -> Which[!cap["AutoEligible"], "\:4e0d\:53ef",
            TrueQ[Lookup[spec, "Enabled", False]], "ON", True, "OFF"],
          "Priority" -> Lookup[Lookup[spec, "RunPolicy", <||>], "Priority", "Normal"],
          "NextFire" -> nf,
          "LastRunStatus" -> If[AssociationQ[lastRun],
            Lookup[lastRun, "Status", Missing["NoRun"]], Missing["NoRun"]],
          "HasError" -> err["HasError"], "ErrorSummary" -> err["Summary"]|>]],
    SourceVaultListAutoTriggers[]];

iSVATPriorityBadge[p_] :=
  Style[p, Switch[p, "Critical", Red, "High", Darker[Orange, 0.3],
    "Low", Gray, _, Black], Bold];

iSVATAutoToggleBadge[t_] :=
  Style[t, Switch[t, "ON", Darker[Green], "\:4e0d\:53ef", Gray, _, Black], Bold];

iSVATFmtNextFire[nf_] := Which[StringQ[nf], nf, MissingQ[nf], "-", True, ToString[nf]];

iSVATShowErrorSummary[summary_Association] :=
  Module[{uri = Lookup[summary, "SummaryURI", Missing[]], rows},
    rows = KeyValueMap[{Style[#1, Bold], ToString[#2]} &, KeyDrop[summary, "SummaryURI"]];
    CreateDialog[{
      Style["AutoTrigger \:30a8\:30e9\:30fc\:30b5\:30de\:30ea", Bold, 14],
      Grid[rows, Alignment -> Left, Frame -> All, FrameStyle -> LightGray],
      If[StringQ[uri], Button["\:30b5\:30de\:30ea URI \:3092\:958b\:304f", SystemOpen[uri]], Nothing],
      DefaultButton[]}, WindowTitle -> "AutoTrigger Error Summary"]];

iSVATErrorIcon[row_] :=
  If[TrueQ[row["HasError"]],
    With[{summary = row["ErrorSummary"]},
      Button[
        Tooltip[Style["\:26a0", Red, 14],
          Row[{"error: ", Lookup[summary, "Status", "?"], " @ ",
            Lookup[summary, "FinishedAtUTC", "?"]}]],
        iSVATShowErrorSummary[summary], Appearance -> "Frameless"]],
    ""];

SourceVaultAutoTriggerPanel[] :=
  Module[{data = SourceVaultAutoTriggerListData[], header, rows, band},
    header = Style[#, Bold] & /@
      {"\:540d\:524d", "\:5b9f\:884c\:30e2\:30fc\:30c9", "\:5b9f\:884cPC",
       "\:81ea\:52d5\:53ef\:5426",
       "\:81ea\:52d5", "\:512a\:5148\:5ea6", "\:6b21\:56de", "\:524d\:56de", ""};
    rows = Map[
      Function[r,
        {Lookup[r, "Name", ""], Lookup[r, "ExecutionMode", ""],
         Lookup[r, "Placement", ""],
         Lookup[r, "AutoRunCapability", ""],
         iSVATAutoToggleBadge[Lookup[r, "AutoToggle", ""]],
         iSVATPriorityBadge[Lookup[r, "Priority", "Normal"]],
         iSVATFmtNextFire[Lookup[r, "NextFire", Missing[]]],
         Lookup[r, "LastRunStatus", ""], iSVATErrorIcon[r]}],
      data];
    band = If[Length[Names["SourceVault`SourceVaultDiagnosticsStatusBand"]] > 0,
      Quiet @ Check[SourceVault`SourceVaultDiagnosticsStatusBand[], ""], ""];
    Column[{band,
      Grid[Prepend[rows, header], Alignment -> Left, Frame -> All,
        FrameStyle -> LightGray,
        Background -> {None, {LightBlue, {White}}}]}, Spacings -> 1]];

(* join: the ListData row for the trigger on (targetType, targetId), if any.
   Lets existing lists (workflow catalog / saved prompts) show auto-run status
   per row without re-implementing the classification. *)
(* per-target lookup for list-row badges (workflow / saved-prompt panels).
   IMPORTANT: do NOT go through SourceVaultAutoTriggerListData[], which computes
   SourceVaultAutoTriggerNextFire (a schedule-horizon scan ~3.5s/trigger) for
   EVERY trigger. The list panels call this per row inside a Dynamic, so the
   full ListData cost gets multiplied by row*2 and the Dynamic render exceeds
   the FE evaluation budget -> the panel shows $Aborted. The status badge only
   needs AutoToggle / Priority / error fields, so build the row directly from
   the matching spec and skip NextFire (NextFire -> Missing["NotComputed"]). *)
SourceVaultAutoTriggerForTarget[targetType_String, targetId_String] :=
  Module[{specs, hit, tid, spec, cap, lastRun, err},
    specs = Quiet @ Check[SourceVaultListAutoTriggers[], {}];
    If[! ListQ[specs], specs = {}];
    hit = SelectFirst[specs,
      With[{s = Quiet @ Check[
          SourceVaultGetAutoTrigger[Lookup[#, "TriggerId", ""]], Missing[]]},
        AssociationQ[s] &&
          Lookup[Lookup[s, "Target", <||>], "TargetType", Missing[]] === targetType &&
          Lookup[Lookup[s, "Target", <||>], "TargetId", Missing[]] === targetId] &,
      Missing["NoTrigger"]];
    If[! AssociationQ[hit], Return[Missing["NoTrigger"]]];
    tid = Lookup[hit, "TriggerId", Missing[]];
    spec = If[StringQ[tid], SourceVaultGetAutoTrigger[tid], <||>];
    If[! AssociationQ[spec], spec = <||>];
    cap = SourceVaultAutoTriggerCapability[spec];
    lastRun = iSVATLastRunForTrigger[tid];
    err = iSVATTriggerErrorInfo[lastRun];
    <|"TriggerId" -> tid, "Name" -> Lookup[spec, "Name", tid],
      "TargetType" -> Lookup[Lookup[spec, "Target", <||>], "TargetType", Missing[]],
      "TargetId" -> Lookup[Lookup[spec, "Target", <||>], "TargetId", Missing[]],
      "Enabled" -> TrueQ[Lookup[spec, "Enabled", False]],
      "ExecutionMode" -> cap["ExecutionMode"],
      "Placement" -> iSVATPlacementLabel[spec],
      "AutoRunCapability" -> cap["AutoRunCapability"],
      "AutoToggle" -> Which[! cap["AutoEligible"], "\:4e0d\:53ef",
        TrueQ[Lookup[spec, "Enabled", False]], "ON", True, "OFF"],
      "Priority" -> Lookup[Lookup[spec, "RunPolicy", <||>], "Priority", "Normal"],
      "NextFire" -> Missing["NotComputed"],
      "LastRunStatus" -> If[AssociationQ[lastRun],
        Lookup[lastRun, "Status", Missing["NoRun"]], Missing["NoRun"]],
      "HasError" -> err["HasError"], "ErrorSummary" -> err["Summary"]|>];

(* compact cell to drop into an existing list Grid: auto toggle + priority +
   warning icon, or a gray dash when no trigger is registered for the target. *)
SourceVaultAutoTriggerStatusCell[targetType_String, targetId_String] :=
  Module[{row},
    row = If[targetType === "Workflow",
      (* meta-type: a catalog slug may be a WorkflowTemplate or WorkflowRoute *)
      SelectFirst[
        {SourceVaultAutoTriggerForTarget["WorkflowTemplate", targetId],
         SourceVaultAutoTriggerForTarget["WorkflowRoute", targetId]},
        AssociationQ, Missing["NoTrigger"]],
      SourceVaultAutoTriggerForTarget[targetType, targetId]];
    If[!AssociationQ[row],
      Style["\:2014", Gray],   (* em dash: no auto-trigger *)
      Row[{iSVATAutoToggleBadge[Lookup[row, "AutoToggle", ""]], " ",
        iSVATPriorityBadge[Lookup[row, "Priority", "Normal"]], " ",
        iSVATErrorIcon[row]}]]];

End[];

EndPackage[];
