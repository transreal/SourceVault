# SourceVault_kb API Reference

## Overview
Low-latency Graph-RAG knowledge base for VRCRealtime voice answers. Existing MCP search (web/mail/eagle/PDFIndex embedding) can take tens of seconds — too slow for realtime voice. This layer pre-builds everything so that query time is BM25 + in-memory graph propagation only (tens of ms).
Indexing unit: "slide" and "figure". Text cells are bundled per slide; figure cells get vision-read captions merged into the same slide as surrounding text.
Not plain chunk RAG but Graph-RAG: builds a Deck -- Slide -- Chunk -- Topic graph, propagates 2 hops from BM25/topic seeds to pull in context (adjacent slides, other sessions on the same topic), then aggregates back to slide level.
Reuses: BM25 (SourceVaultBuildLexicalStats / SourceVaultLexicalRank), EntityDictionary for term variation, SourceVaultEvaluateReleasePolicy for release gating, PDFIndex chunks (ingested once, not queried live), optional dense embeddings (SourceVaultEmbedTexts / RegisterHTTPEmbeddingProvider).
Three idempotent, independently re-runnable stages: 1) ingest (notebook/PDF/text → source document, no LLM), 2) caption (figure → vision description, hash-cached, budgeted), 3) build (source + caption → chunk + graph + BM25 index).
Load order: [SourceVault](https://github.com/transreal/SourceVault) → [SourceVault_core](https://github.com/transreal/SourceVault_core) → [SourceVault_lexical](https://github.com/transreal/SourceVault_lexical) → [SourceVault_searchindex](https://github.com/transreal/SourceVault_searchindex) → SourceVault_kb. Optional deps: [SlideWorkflow](https://github.com/transreal/SlideWorkflow) (deck splitting), [PDFIndex](https://github.com/transreal/PDFIndex) (PDF chunk ingest), claudecode (vision captioning).
Storage layout: <root>/kb/<kbId>/{manifest.json, sources/<sourceId>.wxf, media/<hash>.png, captions.wxf, index.wxf}.
Short forms: every function taking kbId also accepts a call without kbId (uses $SourceVaultKBDefaultId), e.g. SourceVaultKBBuild[opts], SourceVaultKBStatus[], SourceVaultKBIngestSlideDeck[nbPath, opts].

## Configuration / Globals
### $SourceVaultKBVersion
型: String
Version string of SourceVault_kb.wl.
### $SourceVaultKBDefaultId
型: String, 初期値: "cn"
Default KB name used when kbId is omitted (MCP / local voice bridge default to this KB).
### $SourceVaultKBReleaseContext
型: String, 初期値: "kb-public"
Default release context name for the KB.
### SourceVaultKBRegisterDefaults[] → Association
Registers the KB release contexts ("kb-public" = cloud-allowed, MaxPrivacyLevel 0.35; "kb-local" = local TTS only, MaxPrivacyLevel 0.85). Runs automatically on load; idempotent. Returns <|"Status"->"OK"|"Skipped", ...|> ("Skipped" with Reason "SearchIndexUnavailable" when SourceVaultRegisterReleaseContext is not loaded).

## KB Management
### SourceVaultKBRoot[kbId] → String
Storage directory for the KB. Prefers PrivateVault (shared vault) over LocalState; falls back to LocalState and then $TemporaryDirectory. kbId defaults to $SourceVaultKBDefaultId.
### SourceVaultKBList[] → List of String
Lists created KB ids.
### SourceVaultKBStatus[kbId] → Association
KB state: source/slide/figure counts (total and uncaptioned), chunk/node/edge counts, build timestamp, whether loaded in memory. Keys include KBId, Root, Sources, Slides, Passages, Figures, CaptionedFigures, PendingFigures, ChunkCount, NodeCount, EdgeCount, TopicCount, ReleaseContext, BuiltAtUTC, Loaded.
### SourceVaultKBSources[kbId] → List of Association
Overview of ingested source documents (no body text). Fields: SourceId, Kind, Title, Slides, Passages, Figures, PrivacyLevel, IngestedAtUTC.
### SourceVaultKBLoad[kbId] → Association
Loads the built KB index into memory (subsequent searches run entirely in memory). Fails with "KBNotBuilt" if index.wxf is missing. Auto-reloads when index has been rebuilt since last load (detects stamp change), so a running service picks up a rebuilt index on its next query without restart. Returns <|"Status"->"Loaded","KBId","ChunkCount","NodeCount","BuiltAtUTC","ElapsedSeconds"|>.
### SourceVaultKBUnload[kbId] → Association
Releases the in-memory KB. Returns <|"Status"->"Unloaded","KBId"|>.
### SourceVaultKBLoadedQ[kbId] → True | False
Whether the KB is currently loaded in memory.

## Ingest
### SourceVaultKBIngestSlideDeck[kbId, nbPath, opts]
Parses one slide notebook and stores per-slide text plus figures (rendered PNG + hash) as a source document. No LLM call (figure captions are filled later by SourceVaultKBCaptionFigures). Skips re-parsing if file size/mtime/SlideNotes digest is unchanged, unless "Force"->True; when only the PrivacyLevel differs, only the level is rewritten (Status "PrivacyUpdated", the index needs a rebuild).
→ Association (<|"Status"->"OK"|"Unchanged"|"PrivacyUpdated", "KBId", "SourceId", "PrivacyLevel", "Slides", "ElapsedSeconds"|> or Failure: "NotebookNotFound", "InvalidSourceId")
Options: "SourceId" -> Automatic (default: file base name), "Title" -> Automatic, "PrivacyLevel" -> Automatic (the notebook's own public declaration: CloudPublishable True → 0.0, undeclared/Private → 0.3; a number given explicitly wins; fail-closed: NBAccess unreadable → 0.3), "Tags" -> {}, "RenderFigures" -> Automatic (True if front end available), "MaxFiguresPerSlide" -> 4, "FigureImageWidth" -> 1024, "IncludeCode" -> False, "Force" -> False, "MaxSlideCharacters" -> 1500, "SlideNotes" -> <||> (Association slideIndex -> narration text; becomes the chunk body for image-only slides that have no extractable text), "Verbose" -> True
### SourceVaultKBRefreshDeckPrivacy[kbId, opts] → Association
Updates the PrivacyLevel of ingested slide decks to match each notebook's own public declaration (TaggingRules > SourceVault > CloudPublishable, read with NBAccess`NBGetCloudPublishable): Public → 0.0; undeclared or Private → 0.3 (a deck whose declaration was removed returns to 0.3). Only sources whose level follows the declaration are touched — those ingested with "PrivacyLevel" -> Automatic (PrivacySource "Declaration") and older sources without PrivacySource still at the former default 0.3; explicitly given levels (PrivacySource "Explicit") are left alone. Rebuilds the index when anything changed. A running service reloads a rebuilt index on its next query.
Options: "Rebuild" -> True, "ReleaseContext" -> Automatic (the one the index was last built with), "DryRun" -> False
Returns: <|"Status", "KBId", "Changed" -> {<|"SourceId", "From", "To"|>...}, "Skipped", "Rebuilt"|>
### SourceVaultKBIngestSlideDecks[kbId, dirOrFiles, opts]
Batch-ingests multiple slide notebooks; a directory is searched recursively for .nb files.
→ Association (batch summary)
Options: all SourceVaultKBIngestSlideDeck options, plus "FileNamePattern" -> "*.nb", "Exclude" -> {substring...}, "MaxFiles" -> Automatic
### SourceVaultKBIngestPDFCollection[kbId, collection, opts]
Imports chunks from an existing PDFIndex collection into the KB (e.g. student handbook reuse). PDFIndex is read once at ingest time (PDFIndex.wl is auto-loaded from the package directory if needed); search never touches it, keeping queries fast. Fails with "PDFIndexUnavailable", "PDFIndexLoadFailed", "NoChunks".
→ Association
Options: "Group" -> None (registered search group name; inherits PrivacyLevel/ReleaseContext), "Docs" -> All (list of docId to include), "PrivacyLevel" -> Automatic (from group's AssignPrivacyLevel or 0.3; raised to the highest "privacy" among the ingested docs if that is greater, unknown doc privacy counts as 1.0 — one level per source, so split confidential PDFs into a separate SourceId via "Docs"), "Tags" -> {}, "MaxChunks" -> Automatic, "SourceId" -> Automatic (default "pdf-<collection>[-<group>]"), "Title" -> Automatic, "Verbose" -> True
### SourceVaultKBIngestTexts[kbId, sourceId, items, opts]
Ingests arbitrary text fragments as a source document (web-fetched content, hand-added notes). items is a list of strings, or a list of <|"Title","Text","URL","Locator"|>.
→ Association (<|"Status"->"OK", "KBId", "SourceId", "Passages", "PrivacyLevel"|> or Failure: "NoTexts", "SourceSaveFailed")
Options: "Title" -> Automatic (default: sourceId), "PrivacyLevel" -> 0.0, "Tags" -> {}, "Kind" -> "Texts", "Replace" -> True (False appends after existing passages instead of overwriting), "Verbose" -> False

## Figure Captioning
### SourceVaultKBPendingFigures[kbId] → List of Association
Figures without a generated caption yet. Fields: FigureId, Hash, SourceId, SlideIndex, SlideTitle, HasImage. HasImage is also True when MediaFile is empty in the record but media/<Hash>.png exists (figures ingested without a front end are captioned once the PNG is placed).
### SourceVaultKBCaptionFigures[kbId, opts]
Reads uncaptioned figures via vision, combining surrounding slide text/title as context, and writes captions + keywords to the hash-keyed cache (re-runnable, resumes where it left off).
→ Association (run summary)
Options: "MaxFigures" -> 20, "CaptionFn" -> Automatic (Automatic uses ClaudeCode`ClaudeQueryBg; else fn[{prompt, Image}]), "SourceId" -> All, "TimeConstraint" -> 120 (seconds per figure), "Verbose" -> True
### SourceVaultKBSetCaption[kbId, figureId, caption, opts] → Association
Manually sets a figure's caption (no LLM call) — for correcting misreads or replacing sensitive figures.
Options: "Keywords" -> {}

## Build
### SourceVaultKBBuild[kbId, opts]
Builds chunks / graph / BM25 index from ingested sources and figure captions, and saves it (seconds). Re-run after adding sources. Applies build-time release gate: only chunks that Permit under the release context are indexed (fail-closed); auto-registers default release contexts if unregistered. PDFCollection/Texts/Web sources become passage chunks; slide decks become slide + figure chunks.
→ Association (<|"Status", "ChunkCount", "ExcludedChunks", ...|> or Failure: "NoSources", "NoChunks", "AllChunksDenied", "UnregisteredReleaseContext")
Options: "ReleaseContext" -> Automatic (default $SourceVaultKBReleaseContext), "Dense" -> False (no embeddings), "MaxChunkCharacters" -> 1500, "IncludePendingFigures" -> False, "MaxTopics" -> 3000, "EntityStream" -> False (True only when using the synonym dictionary), "Load" -> True (load into memory right after build), "Verbose" -> True

## Search & Answer
### SourceVaultKBSearch[kbId, query, opts]
Core Graph-RAG search: BM25 + topic seeds propagate through the graph for Hops iterations, chunk scores aggregate to slide level, request-time release gate filters results. Short form SourceVaultKBSearch[query, opts] uses $SourceVaultKBDefaultId.
→ List of Association (slide-level results) or Failure
Options: "Limit" -> 5, "RetrievalDepth" -> 40, "Hops" -> 3 (chunk→slide→adjacent slide→chunk needs 3 hops), "Damping" -> 0.45, "UseGraph" -> True, "UseDense" -> False, "ReleaseContext" -> Automatic, "DeadlineMs" -> 400, "SourceId" -> All, "MaxCharactersPerResult" -> 700, "FrontierCap" -> 240, "Explain" -> False
### SourceVaultKBAnswer[kbId, question, opts]
Low-latency voice-answer builder. No LLM call; assembles a cited ContextText and a short AnswerText from search results. If the question names a single ordinal session (e.g. "第9回"/"#9"), resolves the source deterministically by numeric match before searching (BM25 alone confuses "第9回" with "第19回"). Short form SourceVaultKBAnswer[question, opts] uses $SourceVaultKBDefaultId.
→ Association <|"Status","Route","ContextText","AnswerText","Citations","Results","Count","MaxPrivacyLevel","ElapsedMs","KBId"|>
Options: all SourceVaultKBSearch options, plus "MaxContextCharacters" -> 1200, "MaxAnswerCharacters" -> 160, "TPO" -> None (registered TPOProfile name for optional topic gating)
例: SourceVaultKBAnswer["cn", "第9回の計算と自然では何を扱った?"]
### SourceVaultKBNeighbors[kbId, seed, opts]
Graph-RAG seeded by a node instead of a query: propagates k hops from seed (e.g. "the page currently open") and returns nearby chunks aggregated to slide level. Use for context-aware follow-up ("what's near this") rather than keyword search. Short form SourceVaultKBNeighbors[seed, opts] uses $SourceVaultKBDefaultId.
→ List of Association (slide-level results) or Failure ("SeedNotFound")
seed: node id string (e.g. "s:<sourceId>:<slideIndex>"; a bare sourceId-style string is also tried with "s:" prefix), or {sourceId, slideIndex}, or <|"SourceId","SlideIndex"|>
Options: "Hops" -> 2, "Damping" -> 0.45, "Limit" -> 5, "ReleaseContext" -> Automatic, "IncludeSeed" -> False (exclude the seed slide itself from results), "MaxCharactersPerResult" -> 700, "FrontierCap" -> 240, "DeadlineMs" -> 400

## Graph / View
### SourceVaultKBGraph[kbId, opts]
Returns the KB graph as a Graph object for inspection/viewing. Short form SourceVaultKBGraph[opts] uses $SourceVaultKBDefaultId.
→ Graph
Options: "Center" -> None (node id to center BFS on), "Radius" -> 2, "MaxVertices" -> 200, "Kinds" -> All (restrict to node kinds: "Chunk","Slide","Deck","Topic")
### SourceVaultKBSearchView[kbId, query, opts]
Displays SourceVaultKBSearch results as a Dataset (view layer; columns 順/得点/資料/位置/図/本文/PL). Short form SourceVaultKBSearchView[query, opts] uses $SourceVaultKBDefaultId.
→ Dataset | Style["該当なし", Gray]
Options: same as SourceVaultKBSearch
### SourceVaultKBExplain[kbId, query, opts] → Association
Debug function returning the breakdown of seeds, graph propagation, and scoring for a query.