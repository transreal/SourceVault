(* ::Package:: *)

(* :Title: SourceVault_thekgadapters.wl -- the built-in adapters of the KG *)
(* :Context: SourceVault` *)
(* :CodePrivacyLevel: 0.0 *)
(* :Summary:
   Each adapter reads one store of SourceVault through its public functions and gives rows (nodes and hyperedges) to
   SourceVault_thekg.wl, which shapes, splits and keeps them (specification 03, section 8). Load after SourceVault_thekg.wl.
     kg            the slide knowledge graphs           Fast
     slideproject  the index of the slide notebooks     Fast
     registries    translated notebooks, computation notebooks, decks   Fast
     sources       papers and other sources   Fast (the Eagle items that other rows name: Slow)
     onwork        the notebooks below $onWork          Fast
     mail          the metadata index of the mails      Fast (its threads, series and businesses: Slow)
     oops          the archive of the mailing list, when the owner has loaded it   NeedsLoaded, tier l only
   Rules
     - weak coupling: a function of another file is called only when it is defined; a failure becomes "Status" and "Reason".
     - no path, folder, mailbox name or subject goes into an Id, a "Ref" or an alias.
     - Stamp gives {"Unavailable", reason} when the store cannot be read, and Read then answers "Unavailable" with that reason.
       (A Missing[...] from Stamp would end the reading before the options of the caller are looked at.)
     - every function of an adapter works only inside the core (SourceVault`TheKGPrivate`$iTKGInCore); elsewhere it reads nothing and says "Refused".
       Two functions are for the view and answer outside the core: iTKAOOPSState (what is in memory) and iTKAKGNodeNow (one node of a graph).
     - when the options of an adapter (ctx["Options"]) hold any input, NO store is read: what is not given counts as empty.
       kg "Graphs", "Background" | slideproject "Rows" | registries "Paper", "Compute", "Decks" | sources "Rows", "EagleRows", "Online" |
       onwork "Tasks", "TasksLow", "FileLevels" (<|path -> level of the file|>; not given: the levels of the rows stand) | mail "IndexRows", "WorkItems", "SeriesRows", "SeriesDecisions" | oops "OOPSState" | all: "SourceRows" (URI of a snapshot -> source), "Roots" (<|"$onWork" -> dir|>) *)

BeginPackage["SourceVault`"];

$SourceVaultTheKGNotebookLinks::usage = "$SourceVaultTheKGNotebookLinks (default True): the KG shows the link from a mail to the notebook that was made from it, at privacy level 0.7 or above. False: these links are not made.";
$SourceVaultTheKGGraphDefaultPL::usage = "$SourceVaultTheKGGraphDefaultPL (default Automatic) is the privacy level the KG gives to a knowledge graph whose file declares none. Automatic: the value of the knowledge graph layer (0). A number: that level.";

Begin["`TheKGAdaptersPrivate`"];

If[! ValueQ[SourceVault`$SourceVaultTheKGNotebookLinks], SourceVault`$SourceVaultTheKGNotebookLinks = True];
If[! ValueQ[SourceVault`$SourceVaultTheKGGraphDefaultPL], SourceVault`$SourceVaultTheKGGraphDefaultPL = Automatic];

(* part of every stamp: raise it when the rows of an adapter change their content *)
$iTKAVersion = 5;

(* ---------------- 1. helpers ---------------- *)
iTKADef[f_] := Length[DownValues[f]] > 0;
(* the functions of SourceVault_thekg.wl that the adapters use *)
iTKAId[a___] := SourceVault`TheKGPrivate`iTKGMakeId[a];
iTKAPL[x_] := SourceVault`TheKGPrivate`iTKGPL[x];
iTKAKey[x_] := SourceVault`TheKGPrivate`iTKGExprKey[x];
(* the value of a call into another store ($Failed after a Throw); a message on the way does not make the value bad: the caller looks at its form *)
(* but it is counted, and the reading says how many there were ("MessageInStore") *)
If[! IntegerQ[$iTKANoisy], $iTKANoisy = 0];
iTKACall[f_, a___] := With[{r = SourceVault`TheKGPrivate`iTKGRun[f, a]}, If[TrueQ[Last[r]], $iTKANoisy++]; First[r]];
(* True while the core calls an adapter. The functions of the adapters (and the readings at a raised level) look at it themselves: a wrapper
   around them could be taken apart. *)
iTKAInCoreQ[] := TrueQ[SourceVault`TheKGPrivate`$iTKGInCore];
$iTKARefused = Missing["Refused"];

iTKAStr[s_String] := s;
iTKAStr[_] := "";
iTKAList[l_List] := l;
iTKAList[_] := {};
iTKARows[l_] := Select[iTKAList[l], AssociationQ];
iTKAStrings[l_List] := Select[l, StringQ[#] && StringTrim[#] =!= "" &];
iTKAStrings[s_String] := iTKAStrings[StringTrim /@ StringSplit[s, "," | ";" | "\:3001" | "\:ff0c"]];
iTKAStrings[_] := {};
iTKAGet[r_, k_] := iTKAStr[Lookup[r, k, ""]];

(* the other stores write 2026/12/26 09:05, 2026-12-26 ... and DateObject *)
iTKADate[s_String] := StringReplace[StringTrim[s], RegularExpression["^(\\d{4})/(\\d{2})/(\\d{2})"] -> "$1-$2-$3"];
iTKADate[d_DateObject] := d;
iTKADate[_] := "";

(* a title that is a path becomes the name of the file *)
iTKALabel[s_String] := If[SourceVault`TheKGPrivate`iTKGPathLikeQ[s], FileBaseName[Last[StringSplit[s, "/" | "\\"], s]], s];
iTKALabel[_] := "";

iTKANode[id_String, kind_String, r_Association] := Join[<|"Id" -> id, "Kind" -> kind|>, r, <|"Label" -> iTKALabel[Lookup[r, "Label", ""]]|>];
iTKANode[_, _, _] := Nothing;
(* one hyperedge of the D layer; Nothing when a member has no Id or a pair would join a thing with itself *)
iTKAEdge[type_String, ms_List, pl_, source_String, more_Association : <||>] := With[{ids = If[AssociationQ[#], Lookup[#, "Id", None], #] & /@ ms},
  If[ids === {} || ! VectorQ[ids, StringQ] || (Length[ids] === 2 && SameQ @@ ids), Nothing,
    Join[<|"Type" -> type, "Layer" -> "D", "Basis" -> "Deterministic", "Members" -> ms, "PrivacyLevel" -> pl|>, KeyDrop[more, "Provenance"],
      <|"Provenance" -> Join[<|"Source" -> source|>, Lookup[more, "Provenance", <||>]]|>]]];

iTKAWarn[name_String, n_Integer] := If[n > 0, {<|"Warning" -> name, "Count" -> n|>}, {}];
iTKANo[reason_String] := ($iTKANoisy = 0; <|"Status" -> "Unavailable", "Reason" -> reason, "Nodes" -> {}, "Edges" -> {}, "Warnings" -> {}|>);
(* rows at or above the ceiling are not given to the core; how many there were is said *)
iTKAResult[ctx_, status_String, reason_String, nodes_List, edges_List, warnings_List] := Module[{top = iTKAPL[Lookup[ctx, "TierCeiling", 0.95]], n, e, noisy = $iTKANoisy},
  $iTKANoisy = 0;
  n = Select[nodes, iTKAPL[Lookup[#, "PrivacyLevel", 1.]] < top &]; e = Select[edges, iTKAPL[Lookup[#, "PrivacyLevel", 1.]] < top &];
  <|"Status" -> status, "Reason" -> reason, "Nodes" -> n, "Edges" -> e,
    "Warnings" -> Join[warnings, iTKAWarn["AboveCeiling", Length[nodes] - Length[n] + Length[edges] - Length[e]], iTKAWarn["MessageInStore", noisy]]|>];

iTKAOptions[ctx_] := Replace[Lookup[ctx, "Options", <||>], Except[_Association] -> <||>];
iTKALiveQ[ctx_] := iTKAOptions[ctx] === <||>;
iTKARoots[ctx_] := Lookup[iTKAOptions[ctx], "Roots", Automatic];

(* What Stamp read is used by the Read that follows, so a store is read once. It is not used after two minutes. That Read drops it, and the
   end of the build ("Done") drops what no Read has taken. *)
If[! AssociationQ[$iTKAHeld], $iTKAHeld = <||>];
iTKAHold[name_String, v_] := ($iTKAHeld[name] = {AbsoluteTime[], v}; v);
SetAttributes[iTKATake, HoldRest];
iTKATake[name_String, read_] := With[{h = Lookup[$iTKAHeld, name, None]},
  $iTKAHeld = KeyDrop[$iTKAHeld, name];
  If[MatchQ[h, {_?NumericQ, _}] && AbsoluteTime[] - First[h] < 120., Last[h], read]];
(* the same for a second adapter that needs the rows, too: a look does not drop them *)
If[! AssociationQ[$iTKAShared], $iTKAShared = <||>];
iTKAShare[name_String, v_] := ($iTKAShared[name] = {AbsoluteTime[], v}; v);
SetAttributes[iTKALook, HoldRest];
iTKALook[name_String, read_] := With[{h = Lookup[$iTKAShared, name, None]}, If[MatchQ[h, {_?NumericQ, _}] && AbsoluteTime[] - First[h] < 120., Last[h], read]];
(* the end of a build: no row of a store stays in the kernel *)
iTKADone[] := If[! iTKAInCoreQ[], $iTKARefused, $iTKAHeld = $iTKAShared = $iTKASourceIds = $iTKATables = <||>; $iTKASourceIdsAt = 0.; Null];

(* ---- references that other stores keep -> Id ---- *)
(* <|URI of a snapshot -> Id of the source|>, of the sources below 0.95. In memory only, during a build; no title. *)
If[! AssociationQ[$iTKASourceIds], $iTKASourceIds = <||>];
If[! NumericQ[$iTKASourceIdsAt], $iTKASourceIdsAt = 0.];
iTKASourceMap[rows_] := Association[Map[With[{u = iTKAGet[#, "URI"], id = iTKAId["Source", iTKAGet[#, "Id"]]}, If[u =!= "" && StringQ[id] && iTKAPL[Lookup[#, "PrivacyLevel", 1.]] < 0.95, u -> id, Nothing]] &, iTKARows[rows]]];
iTKASourceRows[] := If[iTKADef[SourceVault`SourceVaultSources],
  iTKACall[Function[SourceVault`SourceVaultSources["", "FetchMetadata" -> False, "Format" -> "Rows"]]], Missing["ModuleNotLoaded"]];
iTKASourceMapFor[ctx_] := Which[
  ! iTKALiveQ[ctx], iTKASourceMap[Lookup[iTKAOptions[ctx], "SourceRows", {}]],
  AbsoluteTime[] - $iTKASourceIdsAt < 120., $iTKASourceIds,
  True, $iTKASourceIdsAt = AbsoluteTime[]; $iTKASourceIds = iTKASourceMap[iTKASourceRows[]]];

iTKAPathId[p_String, ctx_] := With[{h = If[StringMatchQ[p, RegularExpression["\\$(?:onWork|offWork|packageDirectory)[/\\\\].+"]],
    SourceVault`TheKGPrivate`iTKGPathKeyHash[p], SourceVault`TheKGPrivate`iTKGPathHash[p, iTKARoots[ctx]]]},
  If[StringQ[h], iTKAId["NotebookByPathHash", h], Missing["Unrecognized"]]];
iTKARef[s0_String, ctx_] := Module[{s = StringTrim[s0], r},
  If[s === "", Return[Missing["Unrecognized"]]];
  r = SourceVault`TheKGPrivate`iTKGReadRef[s];
  Which[
    StringQ[r], r,
    MatchQ[r, {"Alias", _String}] && StringStartsQ[Last[r], "nbid:"], iTKAId["NotebookById", StringDrop[Last[r], 5]],
    StringStartsQ[s, "sv://snapshot/"], Lookup[iTKASourceMapFor[ctx], s, Missing["Unrecognized"]],
    StringEndsQ[s, ".nb", IgnoreCase -> True] && ! StringContainsQ[s, "://"], iTKAPathId[s, ctx],
    True, Missing["Unrecognized"]]];
iTKARef[_, _] := Missing["Unrecognized"];

(* the file behind the hash of a path, found when it is asked for: the slide index first, then the file names below $onWork and
   $offWork. No file is opened. The tables <|hash -> path|> stay in this kernel for 30 seconds (a view asks for many notebooks in a row),
   never on the disk; a hash that is not in a table older than 2 seconds is looked for in a new one. *)
If[! AssociationQ[$iTKATables], $iTKATables = <||>];
iTKAScanFiles[dirs_List] := iTKAList[Quiet[FileNames["*.nb", dirs, Infinity]]];
iTKAHashTable[pairs_List] := Association[Reverse[Select[pairs, StringQ[First[#]] &]]];
iTKAMakeTable["Slides", _] := iTKAHashTable[Map[SourceVault`TheKGPrivate`iTKGPathKeyHash[iTKAGet[#, "Path"]] -> iTKAGet[#, "Notebook"] &, iTKARows[iTKASlideRows[]]]];
iTKAMakeTable["Files", roots_] := With[{hash = SourceVault`TheKGPrivate`iTKGPathHash}, iTKAHashTable[Map[hash[#] -> # &, iTKAScanFiles[Select[Values[roots], DirectoryQ]]]]];
iTKATable[name_String, roots_, age_] := With[{h = Lookup[$iTKATables, name, None]}, If[MatchQ[h, {_?NumericQ, roots, _}] && AbsoluteTime[] - First[h] < age, Last[h],
  With[{t = iTKAMakeTable[name, roots]}, $iTKATables[name] = {AbsoluteTime[], roots, t}; t]]];
iTKAFindNotebook[h_String] := Module[{roots, ok = StringQ[#] && # =!= "" && FileExistsQ[#] &, hit = None},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  roots = KeyTake[SourceVault`TheKGPrivate`iTKGDefaultRoots[], {"$onWork", "$offWork"}];
  Do[hit = Lookup[iTKATable[t[[1]], roots, t[[2]]], h, None]; If[ok[hit], Break[]], {t, {{"Slides", 30.}, {"Files", 30.}, {"Files", 2.}}}];
  If[ok[hit], hit, Missing["NotFound"]]];
iTKAFindNotebook[_] := Missing["NotFound"];
iTKAOpen[action_String, args_Association, pl_] := <|"PrivacyLevel" -> pl, "Open" -> <|"Action" -> action, "Args" -> args|>|>;
(* :PolicyWaiver: PRIV-LEVEL-LITERAL nothing was read or found, so nothing is disclosed; the core keeps its own answer at the level of the row *)
iTKANoOpen[] := <|"PrivacyLevel" -> 0., "Open" -> Missing["NotFound"]|>;

(* ---------------- 2. kg: the knowledge graphs of the slides ---------------- *)
(* the state of a file. Its time has whole seconds only, so the content belongs to it when the file is not large. *)
iTKAFileMark[p_] := With[{st = SourceVault`TheKGPrivate`iTKGFileStamp[p]},
  If[ListQ[st] && st[[2]] <= 8*2^20, Append[st, Quiet @ Check[FileHash[p, "SHA256", All, "HexString"], None]], st]];
iTKAKGStamp[] := Module[{root, files},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  If[! iTKADef[SourceVault`SourceVaultKGList] || ! iTKADef[SourceVault`SourceVaultKGLoad] || ! iTKADef[SourceVault`SourceVaultKGRoot], Return[{"Unavailable", "ModuleNotLoaded"}]];
  root = iTKACall[SourceVault`SourceVaultKGRoot];
  If[! StringQ[root], Return[{"Unavailable", "NoData"}]];
  files = Join @@ (iTKAList[Quiet[FileNames["*.json", FileNameJoin[{root, #}]]]] & /@ {"graphs", "background"});
  {$iTKAVersion, iTKAKey[SourceVault`$SourceVaultTheKGGraphDefaultPL], iTKAKey[Map[Replace[iTKAFileMark[#], {p_, r__} :> {FileNameTake[p], r}] &, files]]}];

(* a text of a node or a background record: a string, or one string per language *)
iTKAKGText[r_, k_] := With[{v = Lookup[r, k, ""]}, Which[
  StringQ[v], v,
  AssociationQ[v] && iTKADef[SourceVault`SourceVaultKGText], iTKAStr[SourceVault`SourceVaultKGText[r, k]],
  AssociationQ[v], iTKAStr[Lookup[v, "ja", First[Values[v], ""]]],
  True, ""]];
(* the strings of any field, whatever its form: a string, a list, or one of these per language. What is no string is left out. *)
iTKAKGPieces[r_, k_] := Module[{v = Lookup[r, k, ""], t = "", some},
  some[x_] := iTKAStrings[If[StringQ[x], {x}, iTKAList[x]]];
  If[AssociationQ[v],
    v = Select[If[StringQ[#], #, some[#]] & /@ v, some[#] =!= {} &];
    If[iTKADef[SourceVault`SourceVaultKGText], t = SourceVault`SourceVaultKGText[Append[r, k -> v], k]];
    v = If[some[t] =!= {}, t, SelectFirst[Join[Lookup[v, {"ja", iTKAGet[r, "PrimaryLanguage"]}, None], Values[v]], # =!= None &, ""]]];
  StringTrim /@ some[v]];
(* The text of a node or a background record in its row: the fields that say what it is about, each string once. A graph made from slides has no
   "Summary" but at its root. "Talk" (what is spoken) and "Text" (the whole paragraph) are not in the list. The core keeps 400 characters of a text,
   and the lexical index 400 of title, text, tags and aliases together: 300 leave room for the tags and the aliases. *)
$iTKAKGBodyKeys = {"Summary", "Gist", "Lead", "Points", "Details"};
$iTKAKGBodyMax = 300;
iTKAKGBody[r_] := Module[{seen = {}, new, parts},
  parts = Map[Function[k, new = Select[DeleteDuplicates[iTKAKGPieces[r, k]], ! MemberQ[seen, #] &]; seen = Join[seen, new]; StringRiffle[new, " / "]], $iTKAKGBodyKeys];
  StringTake[StringRiffle[DeleteCases[parts, ""], "\n"], UpTo[$iTKAKGBodyMax]]];
iTKASubgraphQ[g_] := iTKAGet[g, "Kind"] === "Subgraph" && iTKAGet[g, "Parent"] =!= "";

(* the graphs of the store: {{graph, True when its file declares no level}, ...} and warnings *)
iTKAKGLoadAll[] := Module[{list, hash, rows, bad = 0},
  list = iTKACall[SourceVault`SourceVaultKGList];
  If[! ListQ[list], Return[$Failed]];
  list = Select[iTKARows[list], iTKAGet[#, "GraphId"] =!= "" &];
  hash = Count[list, _?(StringContainsQ[#["GraphId"], "#"] &)];
  list = Select[list, ! StringContainsQ[#["GraphId"], "#"] &];
  rows = Map[With[{t = iTKAKGLoadRow[#]}, If[ListQ[t], t, bad++; Nothing]] &, list];
  {rows, Join[iTKAWarn["GraphIdWithHash", hash], iTKAWarn["GraphNotRead", bad]]}];
(* the graph of one row of the list: {graph, True when its file declares no level} | None *)
iTKAKGLoadRow[r_] := With[{g = iTKACall[SourceVault`SourceVaultKGLoad, r["GraphId"]]},
  (* the name of the file is a short form of the GraphId: two graphs may meet in one file *)
  (* the loading writes the time of the loading into "UpdatedAtUTC": the time of the file is that of the row *)
  If[AssociationQ[g] && iTKAGet[g, "GraphId"] === r["GraphId"], {Append[g, "UpdatedAtUTC" -> iTKAGet[r, "UpdatedAtUTC"]], iTKANoLevelQ[iTKAGet[r, "File"]]}, None]];
(* looked at only when the owner has set a level for such graphs *)
iTKANoLevelQ[file_String] := NumericQ[SourceVault`$SourceVaultTheKGGraphDefaultPL] &&
  With[{j = If[file === "", $Failed, SourceVault`TheKGPrivate`iTKGReadJSON[file]]}, ! AssociationQ[j] || ! NumericQ[Lookup[j, "PrivacyLevel", None]]];

iTKAKGRead[ctx_] := Module[{o = iTKAOptions[ctx], got, warn = {}, gs, bgs, status = "OK", reason = "", hash},
  If[! iTKAInCoreQ[], Return[iTKANo["Refused"]]];
  If[iTKALiveQ[ctx],
    With[{s = iTKAKGStamp[]}, If[First[s] === "Unavailable", Return[iTKANo[Last[s]]]]];
    got = iTKAKGLoadAll[];
    If[got === $Failed, Return[iTKANo["Error"]]];
    {gs, warn} = got;
    bgs = If[iTKADef[SourceVault`SourceVaultKGBackgroundList], iTKACall[SourceVault`SourceVaultKGBackgroundList], {}];
    If[! ListQ[bgs], bgs = {}; status = "Partial"; reason = "Error"],
    gs = Select[iTKARows[Lookup[o, "Graphs", {}]], iTKAGet[#, "GraphId"] =!= "" &];
    hash = Count[gs, _?(StringContainsQ[#["GraphId"], "#"] &)]; warn = iTKAWarn["GraphIdWithHash", hash];
    gs = {#, ! NumericQ[Lookup[#, "PrivacyLevel", None]]} & /@ Select[gs, ! StringContainsQ[#["GraphId"], "#"] &];
    bgs = Lookup[o, "Background", {}]];
  With[{r = iTKAKGRows[gs, iTKARows[bgs], ctx]},
    iTKAResult[ctx, status, reason, r["Nodes"], r["Edges"], Join[warn, r["Warnings"]]]]];

(* pure: {{graph, True when its file declares no level}, ...} -> <|GraphId -> level|> *)
iTKAKGLevels[gs_List] := Module[{default = SourceVault`$SourceVaultTheKGGraphDefaultPL, byId, own, gpl},
  byId = iTKAKGById[gs];
  own = Association[#[[1]]["GraphId"] -> If[#[[2]], If[NumericQ[default], iTKAPL[default], 0.], iTKAPL[Lookup[#[[1]], "PrivacyLevel", 1.]]] & /@ gs];
  (* a part of a graph is at least at the level of its mother, over any number of steps; a mother that is not there, or a ring of parts, gives 1 *)
  gpl[g_] := Module[{x = g, seen = {}, m = 0.}, While[KeyExistsQ[own, x] && ! MemberQ[seen, x],
      m = Max[m, own[x]]; If[! iTKASubgraphQ[byId[x]], Return[m, Module]]; AppendTo[seen, x]; x = byId[x]["Parent"]]; 1.];
  Association[# -> gpl[#] & /@ Keys[own]]];
iTKAKGById[gs_List] := Association[#[[1]]["GraphId"] -> #[[1]] & /@ gs];
(* The knowledge graph layer writes texts of a node from the nodes under it: those of the nodes that it makes to stand for others (a cluster of
   SourceVaultKGBalance, a section of SourceVaultKGSetToc), which have no level of their own, and the "Gist" of any section.
   So a made node is not below the level of any node under it. Any other node keeps its level.
   From which nodes a Gist was written is not in the file, and those nodes may be under another section by now, or under this one in a part only.
   So a Gist is shown only where no node of the graph and of its mothers has a level of its own above the level at which the Gist would be shown.
   A copy (iTKAKGOrigin) is shown without its Gist: that was written in another graph.
   -> {level, the node as it may be shown at that level}. "under" is the value of iTKAKGBelow for the node, "top" that of iTKAKGTop for its graph,
   "carry" what iTKAKGCarry gives. *)
iTKAKGGistQ[pl_, top_] := top <= pl;
iTKAKGAsOf[graphPL_, x_, under_, top_, carry_] := With[{pl = Max[graphPL, iTKAKGOwnPL[x, carry], If[TrueQ[Lookup[x, "Cluster", False]] || TrueQ[Lookup[x, "Toc", False]], under, 0.]]},
  {pl, If[iTKAKGGistQ[pl, top] && iTKAKGOrigin[x] === None, x, KeyDrop[x, "Gist"]]}];
(* ---- copies ----
   SourceVaultKGImportNodes copies nodes into another graph and names the source of each in "Origin". The copy has the texts of its source, so it is
   not below the level of the graph it came from, nor below what the source has of its own: its level, and, when it is a copy itself, what its own
   source has. What the source has from the nodes under it does not count. A graph that is not there (or cannot be read) counts for nothing.
   Any other form of "Origin" is no copy. -> {GraphId, NodeId} | None *)
iTKAKGOrigin[x_] := With[{o = Lookup[x, "Origin", None]}, If[AssociationQ[o], With[{p = {iTKAGet[o, "Graph"], iTKAGet[o, "Id"]}}, If[MemberQ[p, ""], None, p]], None]];
iTKAKGOwnPL[x_, carry_] := Max[iTKAPL[Lookup[x, "PrivacyLevel", 0.]], Lookup[carry, Key[iTKAKGOrigin[x]], 0.]];
iTKAKGSel[g_] := If[iTKASubgraphQ[g], AssociationThread[iTKAStrings[Lookup[g, "Selection", {}]], True], <||>];
(* some graphs and a function GraphId -> graph (or anything else when it is not there) -> <|{GraphId, NodeId} -> the nodes there, None when the graph
   is not there|> for every origin that the copies of the graphs lead to, over any number of copies. Each is looked at once, so a ring ends. A node
   that a part selects from its mother is the node of the mother. The rows give the graphs of the store, iTKAKGNodeNow loads what is asked for. *)
iTKAKGFollow[gs_List, graphOf_] := Module[{seen = <||>, known = <||>, info, place, from, todo},
  info[g_] := If[KeyExistsQ[known, g], known[g], known[g] = With[{x = graphOf[g]}, If[AssociationQ[x], {iTKAKGSel[x], GroupBy[iTKARows[Lookup[x, "Nodes", {}]], iTKAGet[#, "Id"] &], iTKAGet[x, "Parent"]}, None]]];
  place[g_, n_] := Module[{x = g, past = {}, t}, While[t = info[x]; t =!= None && ! MemberQ[past, x] && KeyExistsQ[t[[1]], n], AppendTo[past, x]; x = t[[3]]]; If[t === None, {}, Lookup[t[[2]], n, {}]]];
  from[ns_] := DeleteCases[DeleteDuplicates[iTKAKGOrigin /@ ns], None];
  todo = from[Join @@ (iTKARows[Lookup[#, "Nodes", {}]] & /@ gs)];
  While[todo =!= {},
    Scan[Function[o, seen[o] = If[info[First[o]] === None, None, place @@ o]], todo];
    todo = Select[from[Join @@ Select[seen[#] & /@ todo, ListQ]], ! KeyExistsQ[seen, #] &]];
  seen];
(* pure: what iTKAKGFollow gives and <|GraphId -> level|> -> <|{GraphId, NodeId} -> the level that a copy of the node takes from there|> *)
iTKAKGCarry[seen_, own_] := If[seen === <||>, <||>, Module[{there = Select[seen, ListQ], users},
  users = GroupBy[Join @@ KeyValueMap[Function[{o, ns}, {iTKAKGOrigin[#], o} & /@ ns], there], First -> Last];
  iTKAKGSpread[KeyValueMap[Function[{o, ns}, o -> Max[Lookup[own, First[o], 1.], iTKAPL[Lookup[#, "PrivacyLevel", 0.]] & /@ ns]], there], Lookup[users, Key[#], {}] &]]];
(* pure: {place -> level, ...} and a function place -> the places that take its level -> <|place -> the highest level that comes to it|>.
   The highest level first: every place is met once, so a ring ends *)
iTKAKGSpread[from_List, above_] := Module[{best = <||>, new, next},
  new[l_] := Select[DeleteDuplicates[l], ! KeyExistsQ[best, #] &];
  KeyValueMap[Function[{pl, l}, next = new[l]; While[next =!= {}, Scan[(best[#] = pl) &, next]; next = new[Join @@ (above /@ next)]]], Reverse[KeySort[GroupBy[from, Last -> First]]]];
  best];
(* pure: <|GraphId -> graph|>, <|GraphId -> level|> and the levels of the origins -> {{GraphId, NodeId} -> level, ...} of the nodes with a level of their own above their graph *)
iTKAKGHigh[byId_, own_, carry_] := Join @@ KeyValueMap[Function[{gid, g}, Map[With[{p = iTKAKGOwnPL[#, carry]}, If[p > own[gid], {gid, iTKAGet[#, "Id"]} -> p, Nothing]] &, iTKARows[Lookup[g, "Nodes", {}]]]], byId];
(* pure: the graphs and the high nodes -> <|GraphId -> the highest of the levels of the high nodes of the graph and of its mothers|>; nothing without high nodes *)
iTKAKGTop[_, {}] := <||>;
iTKAKGTop[byId_, high_List] := Module[{own = GroupBy[high, (#[[1, 1]] &) -> Last, Max], up},
  up[g_] := Module[{x = g, seen = {}, m = 0.}, While[KeyExistsQ[byId, x] && ! MemberQ[seen, x], m = Max[m, Lookup[own, x, 0.]]; AppendTo[seen, x]; x = If[iTKASubgraphQ[byId[x]], byId[x]["Parent"], ""]]; m];
  Association[# -> up[#] & /@ Keys[byId]]];
(* pure: the graphs and the high nodes -> <|{GraphId, NodeId} -> the highest of their levels at or under the node|>, without the nodes that have none.
   Under a node is what the edges "Contains" and the "Children" of the Toc lead to, over any number of steps; a node that a part selects from its
   mother goes on in the mother, too. One walk upwards from the high nodes. *)
iTKAKGBelow[_, {}] := <||>;
iTKAKGBelow[byId_, high_List] := Module[{parents, parts, above, toc},
  toc[g_] := With[{t = Lookup[g, "Toc", None]}, If[AssociationQ[t], Replace[Lookup[t, "Children", None], Except[_Association] -> <||>], <||>]];
  parents[gid_] := parents[gid] = GroupBy[Join[{iTKAGet[#, "To"], iTKAGet[#, "From"]} & /@ Select[iTKARows[Lookup[byId[gid], "Edges", {}]], iTKAGet[#, "EdgeKind"] === "Contains" &],
    Join @@ KeyValueMap[Function[{p, c}, {#, p} & /@ iTKAStrings[iTKAList[c]]], toc[byId[gid]]]], First -> Last];
  parts = Map[AssociationThread[iTKAStrings[Lookup[#, "Selection", {}]], True] &, #] & /@ GroupBy[Select[byId, iTKASubgraphQ], #["Parent"] &];
  above[{g_, n_}] := Join[{g, #} & /@ Lookup[parents[g], n, {}], {#, n} & /@ Keys[Select[Lookup[parts, g, <||>], KeyExistsQ[#, n] &]]];
  iTKAKGSpread[high, above]];

(* pure: the graphs and the background records -> rows *)
iTKAKGRows[gs_List, bgs_List, ctx_] := Module[{byId, sel, own = iTKAKGLevels[gs], owner, nid, nodes, npl, refs, carry, high, below, top, texts, bgId, bgNodes, edges, unknown = 0},
  byId = iTKAKGById[gs];
  sel = Map[iTKAKGSel, byId];
  (* the nodes that a part selects from its mother are the nodes of the mother *)
  owner[g_, n_] := Module[{x = g, seen = {}}, While[! MemberQ[seen, x] && KeyExistsQ[sel, x] && KeyExistsQ[sel[x], n], AppendTo[seen, x]; x = byId[x]["Parent"]]; x];
  nid[g_, n_] := nid[g, n] = iTKAId["KGNode", owner[g, n], n];
  (* {graph, Id, node} of every node that is the graph's own *)
  refs = Join @@ KeyValueMap[Function[{gid, g}, Map[Function[x, With[{n = iTKAGet[x, "Id"]},
      With[{id = If[n === "" || KeyExistsQ[sel[gid], n], None, iTKAId["KGNode", gid, n]]}, If[StringQ[id], {gid, id, x}, Nothing]]]], iTKARows[Lookup[g, "Nodes", {}]]]], byId];
  carry = iTKAKGCarry[iTKAKGFollow[Values[byId], Lookup[byId, #, None] &], own];
  high = iTKAKGHigh[byId, own, carry]; below = iTKAKGBelow[byId, high]; top = iTKAKGTop[byId, high];
  nodes = Association[Map[Function[t, With[{gid = t[[1]], v = iTKAKGAsOf[own[t[[1]]], t[[3]], Lookup[below, Key[{t[[1]], iTKAGet[t[[3]], "Id"]}], 0.], Lookup[top, t[[1]], 0.], carry]}, With[{x = Last[v]}, t[[2]] -> <|"Label" -> iTKAKGText[x, "Label"], "Text" -> iTKAKGBody[x], "Surface" -> iTKAStrings[iTKAList[Lookup[x, "Aliases", {}]]],
    "Date" -> iTKAGet[byId[gid], "UpdatedAtUTC"], "PrivacyLevel" -> First[v], "Tags" -> iTKAStrings[iTKAList[Lookup[x, "Domains", {}]]],
    "Ref" -> <|"GraphId" -> gid, "NodeId" -> x["Id"]|>|>]]], refs]];
  npl = #["PrivacyLevel"] & /@ nodes; texts = #["Text"] & /@ nodes;

  (* the shared background: a record collects the labels of the nodes that were joined to it, so it is as private as the highest of them. It was made
     from the fields of a node, and nothing says from which nodes its Gist was written: the Gist is not shown *)
  bgId[b_] := If[StringQ[b] && StringStartsQ[b, "bg:" | "bg-"], iTKAId["KGBackground", b], Missing["None"]];
  With[{users = GroupBy[Select[{bgId[Lookup[Last[#], "BackgroundRef", None]], npl[#[[2]]]} & /@ refs, StringQ[First[#]] &], First -> Last, Max]},
    bgNodes = Map[Function[b, With[{id = bgId[Lookup[b, "Id", None]], in = iTKAStrings[Lookup[b, "Graphs", {}]]},
      If[! SubsetQ[Keys[own], in], unknown++];
      iTKANode[id, "KGBackground", <|"Label" -> iTKAKGText[b, "Label"], "Text" -> iTKAKGBody[KeyDrop[b, "Gist"]], "Surface" -> iTKAStrings[Lookup[b, "Aliases", {}]],
        "Date" -> iTKAGet[b, "CreatedAtUTC"], "PrivacyLevel" -> Max[iTKAPL[Lookup[b, "PrivacyLevel", 0.]], Lookup[users, id, 0.], Lookup[own, in, 1.]],
        "Ref" -> <|"BackgroundId" -> iTKAGet[b, "Id"]|>|>]]], bgs]];
  npl = Join[npl, Association[#["Id"] -> #["PrivacyLevel"] & /@ bgNodes]];
  edges = Join[
    Flatten[Map[iTKAKGGraphEdges[#, own[#["GraphId"]], sel[#["GraphId"]], nid, npl, texts, below, Lookup[top, #["GraphId"], 0.], ctx] &, Values[byId]]],
    Flatten[Map[iTKAKGNodeEdges[Sequence @@ #, nid, npl, bgId] &, refs]]];
  <|"Nodes" -> Join[KeyValueMap[iTKANode[#1, "KGNode", #2] &, nodes], bgNodes], "Edges" -> edges, "Warnings" -> iTKAWarn["BackgroundOfUnknownGraph", unknown]|>];

iTKAMax[npl_, pl_, ids_List] := Max[pl, Lookup[npl, Select[ids, StringQ], 0.]];
(* the hyperedges of one graph *)
iTKAKGGraphEdges[g_, pl_, sel_, nid_, npl_, texts_, below_, top_, ctx_] := Module[{gid = g["GraphId"], sub = iTKASubgraphQ[g], ids, root, rootId, about, set, setId, parts, links, origins, date = iTKAGet[g, "UpdatedAtUTC"], title = iTKALabel[iTKAGet[g, "Title"]]},
  root = Lookup[g, "Root", None]; ids = Select[iTKAGet[#, "Id"] & /@ iTKARows[Lookup[g, "Nodes", {}]], # =!= "" &];
  rootId = If[StringQ[root] && MemberQ[ids, root], nid[gid, root], None];
  (* what the graph is about: the text in the row of its root. The root is a member, so the set is never below its level *)
  about = If[StringQ[rootId], Lookup[texts, rootId, ""], ""];
  setId = iTKAId["Graph", gid];
  set = If[sub,
    With[{ms = DeleteDuplicates[Select[nid[gid, #] & /@ Keys[sel], StringQ]]},
      iTKAEdge["Subgraph", ms, iTKAMax[npl, pl, ms], "KnowledgeGraph",
        (* the reference sv://kg/<GraphId> does not say that the graph is a part of another one: it is led here by the alias *)
        <|"Id" -> iTKAId["Subgraph", gid], "Label" -> title, "Summary" -> iTKAGet[g, "Description"], "T1" -> date, "Aliases" -> {setId}, "Provenance" -> <|"GraphId" -> gid, "Parent" -> g["Parent"]|>|>]],
    With[{ms = DeleteDuplicates[Select[nid[gid, #] & /@ ids, StringQ]]},
      iTKAEdge["Graph", Map[<|"Id" -> #, "Role" -> If[# === rootId, "root", "member"]|> &, ms], iTKAMax[npl, pl, ms], "KnowledgeGraph",
        Join[<|"Id" -> setId, "Label" -> title, "T1" -> date, "Provenance" -> <|"GraphId" -> gid, "GraphKind" -> iTKAGet[g, "Kind"]|>|>, If[about === "", <||>, <|"Summary" -> about|>]]]]];
  (* The title and the Gist of a part are those of its section, a made node with the Id of the part: the set is not below that node, either.
     The section may be gone while the part is still there: the set is not below any node under its members, whether the section is there or not *)
  parts = Map[With[{ms = DeleteDuplicates[Select[nid[gid, #] & /@ iTKAStrings[Lookup[#, "Members", {}]], StringQ]]},
      If[iTKAGet[#, "Id"] === "" || ms === {}, Nothing, With[{ppl = Max[iTKAMax[npl, pl, Append[ms, nid[gid, #["Id"]]]], Lookup[below, Key[{gid, #}], 0.] & /@ iTKAStrings[#["Members"]]]},
        iTKAEdge["Section", <|"Id" -> #, "Role" -> "part"|> & /@ ms, ppl, "KnowledgeGraph",
          Join[<|"Id" -> iTKAId["Section", gid, #["Id"]], "Label" -> iTKAKGText[#, "Label"]|>, If[iTKAKGGistQ[ppl, top], <|"Summary" -> iTKAKGText[#, "Gist"]|>, <||>], <|"T1" -> date,
            "Provenance" -> <|"GraphId" -> gid, "PartId" -> #["Id"], "PartRole" -> iTKAGet[#, "Role"]|>|>]]]]] &, iTKARows[Lookup[g, "Parts", {}]]];
  links = Map[With[{a = nid[gid, iTKAGet[#, "From"]], b = nid[gid, iTKAGet[#, "To"]], kind = iTKAGet[#, "EdgeKind"]},
      (* between two nodes of the mother the hyperedge is the one of the mother *)
      If[kind === "" || (KeyExistsQ[sel, iTKAGet[#, "From"]] && KeyExistsQ[sel, iTKAGet[#, "To"]]), Nothing,
        iTKAEdge[kind, {a, b}, iTKAMax[npl, pl, {a, b}], "KnowledgeGraph",
          <|"Provenance" -> Join[<|"GraphId" -> gid|>, Select[<|"KGWeight" -> Lookup[#, "Weight", None], "KGConfidence" -> Lookup[#, "Confidence", None], "KGOrder" -> Lookup[#, "Order", None],
              "KGOrderKind" -> Lookup[#, "OrderKind", None], "KGOrigin" -> Lookup[#, "Origin", None]|>, NumericQ[#] || StringQ[#] || BooleanQ[#] &]]|>]]] &, iTKARows[Lookup[g, "Edges", {}]]];
  (* what the graph was made from (a part takes these from its mother) *)
  origins = If[sub || ! AssociationQ[set], {}, Join[
    With[{c = Lookup[g, "Compute", None]}, If[AssociationQ[c],
      {iTKAEdge["Derives", {SelectFirst[{iTKAId["ComputeNotebook", iTKAGet[c, "Id"]], iTKARef[iTKAGet[c, "URI"], ctx]}, StringQ, None], setId}, set["PrivacyLevel"], "KGCompute", <|"Provenance" -> <|"GraphId" -> gid|>|>]}, {}]],
    DeleteDuplicatesBy[Map[iTKAEdge["Derives", {SelectFirst[{iTKARef[iTKAGet[#, "Reference"], ctx], iTKARef[iTKAGet[#, "Locator"], ctx]}, StringQ, None], setId},
        set["PrivacyLevel"], "KGSources", <|"Provenance" -> <|"GraphId" -> gid|>|>] &, iTKARows[Lookup[g, "Sources", {}]]], #["Members"] &]]];
  {set, parts, links, origins}];
(* the hyperedges that one node names itself *)
iTKAKGNodeEdges[gid_, id_, n_, nid_, npl_, bgId_] := Module[{o = Lookup[n, "Origin", None], b = bgId[Lookup[n, "BackgroundRef", None]], origin, links, far},
  origin = If[AssociationQ[o], With[{t = nid[iTKAGet[o, "Graph"], iTKAGet[o, "Id"]]}, iTKAEdge["SameConcept", {id, t}, iTKAMax[npl, 0., {id, t}], "KGOrigin", <|"Provenance" -> <|"GraphId" -> gid|>|>]], {}];
  links = Map[With[{p = StringSplit[#, "#", 2]}, If[Length[p] =!= 2 || Last[p] === "", Nothing,
      far = nid[If[First[p] === "", gid, First[p]], Last[p]];
      iTKAEdge["Supports", {id, far}, iTKAMax[npl, 0., {id, far}], "KGLinks", <|"Provenance" -> <|"GraphId" -> gid|>|>]]] &, DeleteDuplicates[iTKAStrings[iTKAList[Lookup[n, "Links", {}]]]]];
  (* the knowledge graph layer joined the node to the background by the likeness of the labels: a candidate, never more *)
  {origin, links, If[StringQ[b], iTKAEdge["SameConcept", {id, b}, iTKAMax[npl, 0., {id, b}], "KGBackgroundRef",
    <|"Layer" -> "S", "Basis" -> "Similarity", "Status" -> "Proposed", "Weight" -> 0.3, "Provenance" -> <|"GraphId" -> gid, "OriginalBasis" -> "Similarity"|>|>], {}]}];
iTKAKGResolve[id_, _] := If[! iTKAInCoreQ[], $iTKARefused, iTKAOpen["Set", <|"Id" -> id|>, 0.]];

(* ---- what a node holds now: for the view, which calls it when the owner presses a button ----
   ref: the "Ref" of the row of a KGNode. Answers <|"PrivacyLevel", "Graph", "Label", "Parts" -> {{name of the field, text}, ...}, "Slides"|>, or
   {status, reason} as the functions of the view that open a thing. Reads by the public functions of the knowledge graph layer, which record the
   level of what they read; writes nothing, uses no front end and no model. The level is made by the rule of the rows, so the graphs that the copies
   in the graph and in its mothers come from are read, too, with their mothers. *)
$iTKAKGNodeKeys = {"Lead", "Points", "Details", "Summary", "Gist", "Talk", "Cite", "Text"};
$iTKAKGPartMax = 4000;
(* a graph of the store, read once in a call of iTKAKGNodeNow: {graph, no level declared} | None. $iTKAKGLoaded and $iTKAKGFiles are local to the call *)
iTKAKGLoadOnce[id_] := If[KeyExistsQ[$iTKAKGLoaded, id], $iTKAKGLoaded[id], $iTKAKGLoaded[id] = If[id === "" || StringContainsQ[id, "#"], None, Module[{row},
  (* the file of a graph is asked for only when the owner has set a level for the graphs that declare none *)
  If[NumericQ[SourceVault`$SourceVaultTheKGGraphDefaultPL] && $iTKAKGFiles === None, $iTKAKGFiles = iTKARows[If[iTKADef[SourceVault`SourceVaultKGList], iTKACall[SourceVault`SourceVaultKGList], {}]]];
  row = If[$iTKAKGFiles === None, <|"GraphId" -> id|>, SelectFirst[$iTKAKGFiles, iTKAGet[#, "GraphId"] === id &, None]];
  If[AssociationQ[row], iTKAKGLoadRow[row], None]]]];
(* the graph and the graphs it is a part of, the graph first: {{graph, no level declared}, ...}; {} when the graph is not there. One that is not there,
   or a ring, ends the list, and iTKAKGLevels then gives 1. *)
iTKAKGChain[gid_String] := Module[{id = gid, out = {}, t},
  While[id =!= "" && FreeQ[#[[1]]["GraphId"] & /@ out, id],
    t = iTKAKGLoadOnce[id];
    If[! ListQ[t], Break[]];
    AppendTo[out, t]; id = If[iTKASubgraphQ[t[[1]]], iTKAGet[t[[1]], "Parent"], ""]];
  out];
iTKAKGNodeNow[ref_Association] := Block[{$iTKANoisy = 0, $iTKAKGLoaded = <||>, $iTKAKGFiles = None}, Quiet[Module[{gid = iTKAGet[ref, "GraphId"], nid = iTKAGet[ref, "NodeId"], chain, g, x, src, byId, seen, own, carry, high, pl},
  If[gid === "" || nid === "", Return[{"Failed", "BadArguments"}, Module]];
  If[! iTKADef[SourceVault`SourceVaultKGLoad], Return[{"Unavailable", "ModuleNotLoaded"}, Module]];
  chain = iTKAKGChain[gid];
  If[chain === {}, Return[{"NotFound", "FileNotFound"}, Module]];
  g = chain[[1, 1]]; x = SelectFirst[iTKARows[Lookup[g, "Nodes", {}]], iTKAGet[#, "Id"] === nid &, None];
  If[x === None, Return[{"NotFound", "FileNotFound"}, Module]];
  byId = iTKAKGById[chain]; seen = iTKAKGFollow[Values[byId], Replace[iTKAKGLoadOnce[#], {t_, _} :> t] &];
  own = iTKAKGLevels[DeleteDuplicates[Join[chain, Join @@ (iTKAKGChain /@ DeleteDuplicates[First /@ Keys[seen]])]]];
  carry = iTKAKGCarry[seen, own]; high = iTKAKGHigh[byId, own, carry];
  {pl, x} = iTKAKGAsOf[own[gid], x, Lookup[iTKAKGBelow[byId, high], Key[{gid, nid}], 0.], Lookup[iTKAKGTop[byId, high], gid, 0.], carry];
  src = Lookup[x, "Source", <||>];
  <|"PrivacyLevel" -> pl, "Graph" -> iTKALabel[iTKAGet[g, "Title"]], "Label" -> iTKALabel[iTKAKGText[x, "Label"]],
    "Parts" -> Select[{#, StringTake[StringRiffle[iTKAKGPieces[x, #], "\n"], UpTo[$iTKAKGPartMax]]} & /@ $iTKAKGNodeKeys, Last[#] =!= "" &],
    "Slides" -> If[AssociationQ[src], Select[iTKAList[Lookup[src, "Slides", {}]], IntegerQ], {}]|>]]];
iTKAKGNodeNow[___] := {"Failed", "BadArguments"};

(* ---------------- 3. slideproject: the slide notebooks ---------------- *)
(* the index is never made here ("Rescan" -> False) *)
iTKASlideRows[] := If[iTKADef[SourceVault`SourceVaultSlideNotebooks],
  iTKACall[Function[SourceVault`SourceVaultSlideNotebooks["", "IncludeSlides" -> True, "Rescan" -> False]]], Missing["ModuleNotLoaded"]];
iTKASlideWhy[rows_] := Which[MatchQ[rows, Missing["ModuleNotLoaded"]], "ModuleNotLoaded", ! ListQ[rows], "Error", rows === {}, "NoIndex", True, ""];
(* The level, the title and the keywords of a row are those of the last scan, its summary is read now; and the row has the day of its file only.
   So the head of every file is read here for its level now: the row takes the higher one. A row whose file is not there or cannot be read is
   not given ("StaleIndexRow"). -> {rows, how many were left out, why there are none} *)
(* the level of a notebook file by its own head: the declaration and the mark of the status cell; None when it cannot be read. onwork asks, too:
   the level of a row of NBOnWorkTasks is that of the declaration alone. It asks with headed = True: its title was read from the notebook itself, so
   when the head of the file shows no status cell (the "Header" of the answer is Missing["NoStatusCell"] or Missing["ParseFailed"]), the level says
   nothing about the mark: None. Missing["NotInert"] is a status cell that was found and searched for the mark, with more than plain boxes and
   strings in it (a date with a time, a coloured text): its level counts *)
iTKAFileLevel[file_String, headed_ : False] := With[{p = If[file === "", None, iTKACall[Function[NBAccess`NBFileHeaderPeek[file,
    (* :PolicyWaiver: ACC-ELEVATED constant; only the level of the notebook is taken from the answer, to raise that of the row (slideproject, onwork) *)
    NBAccess`PrivacySpec -> <|"AccessLevel" -> 1.0|>, "WithoutHeader" -> True]]]]},
  If[AssociationQ[p] && Lookup[p, "Status", ""] === "OK" && NumericQ[Lookup[p, "PrivacyLevel", None]] && (! headed || MatchQ[Lookup[p, "Header", None], _Association | Missing["NotInert"]]), iTKAPL[p["PrivacyLevel"]], None]];
iTKASlideNow[] := Module[{raw = iTKAShare["slideproject", iTKASlideRows[]], why, rows},
  why = iTKASlideWhy[raw]; If[why =!= "", Return[{{}, 0, why}]];
  If[! iTKADef[NBAccess`NBFileHeaderPeek], Return[{{}, 0, "ModuleNotLoaded"}]];
  raw = iTKARows[raw];
  rows = Map[With[{l = iTKAFileLevel[iTKAGet[#, "Notebook"]]}, If[l === None, Nothing, Append[#, "PrivacyLevel" -> Max[l, iTKAPL[Lookup[#, "PrivacyLevel", 1.]]]]]] &, raw];
  {rows, Length[raw] - Length[rows], ""}];
iTKASlideStamp[] := If[! iTKAInCoreQ[], $iTKARefused, With[{t = iTKAHold["slideproject", iTKASlideNow[]]},
  If[t[[3]] =!= "", {"Unavailable", t[[3]]}, {$iTKAVersion, iTKAKey[Most[t]]}]]];
iTKASlideRead[ctx_] := Module[{rows, stale, why, ids, nodes, groups, projects, cites, lost},
  If[! iTKAInCoreQ[], Return[iTKANo["Refused"]]];
  {rows, stale, why} = If[iTKALiveQ[ctx], iTKATake["slideproject", iTKASlideNow[]], With[{x = Lookup[iTKAOptions[ctx], "Rows", {}]}, {x, 0, iTKASlideWhy[x]}]];
  If[why =!= "", Return[iTKANo[why]]];
  rows = iTKARows[rows];
  ids = SourceVault`TheKGPrivate`iTKGPathKeyHash[iTKAGet[#, "Path"]] & /@ rows;
  lost = Count[ids, _Missing]; rows = Pick[rows, StringQ /@ ids]; ids = Select[ids, StringQ];
  rows = MapThread[Join[#1, <|"iHash" -> #2, "iId" -> iTKAId["NotebookByPathHash", #2], "iPL" -> iTKAPL[Lookup[#1, "PrivacyLevel", 1.]]|>] &, {rows, ids}];
  nodes = Map[With[{nb = iTKAGet[#, "NotebookId"], pr = iTKAGet[#, "ProjectId"]},
    iTKANode[#["iId"], "Notebook", <|"Label" -> iTKAGet[#, "Title"], "Text" -> iTKAGet[#, "Summary"], "Tags" -> iTKAStrings[Lookup[#, "Keywords", {}]], "Date" -> iTKADate[Lookup[#, "Modified", ""]],
      "PrivacyLevel" -> #["iPL"], "Ref" -> Join[<|"PathHash" -> #["iHash"]|>, If[nb === "", <||>, <|"NotebookId" -> nb|>],
        (* "dir:<folder>" is the name of a folder *)
        If[StringStartsQ[pr, "slp-"], <|"ProjectId" -> pr|>, <||>]],
      "Aliases" -> Join[{"nbpath:" <> #["iHash"]}, If[nb === "", {}, {"nbid:" <> nb}]]|>]] &, rows];
  groups = Select[GroupBy[rows, iTKAGet[#, "ProjectId"] &], Length[#] >= 2 &];
  projects = KeyValueMap[Function[{p, g}, With[{pid = iTKAId["Project", p], last = First[ReverseSortBy[g, {iTKAGet[#, "Modified"], #["iId"]} &]], ds = Select[iTKADate[Lookup[#, "Modified", ""]] & /@ g, StringQ[#] && # =!= "" &]},
    If[StringQ[pid], iTKAEdge["Project", DeleteDuplicates[#["iId"] & /@ g], Max[#["iPL"] & /@ g], "SlideProject",
      <|"Id" -> pid, "Label" -> iTKALabel[iTKAGet[last, "Title"]], "T0" -> First[Sort[ds], ""], "T1" -> Last[Sort[ds], ""],
        "Provenance" -> <|"By" -> If[StringStartsQ[p, "dir:"], "Folder", "ProjectId"]|>|>], Nothing]]], groups];
  cites = Flatten[Map[Function[r, Map[iTKAEdge["Cites", {r["iId"], #}, r["iPL"], "SlideSources"] &,
    DeleteDuplicates[Select[iTKARef[#, ctx] & /@ iTKAStrings[iTKAList[Lookup[r, "Sources", {}]]], StringQ]]]], rows]];
  iTKAResult[ctx, "OK", "", nodes, Join[projects, cites], Join[iTKAWarn["OutsideRoot", lost], iTKAWarn["StaleIndexRow", stale]]]];
(* "slp-...", "dir:<folder>" -> the project *)
iTKASlideNormalize[s_] := Which[! iTKAInCoreQ[], $iTKARefused, StringQ[s] && StringStartsQ[s, "slp-" | "dir:"], iTKAId["Project", s], True, Missing["Unrecognized"]];
(* The path is found now; the core gives the answer the level of the node. A notebook that is here with its 0.7 reading only ("Projected")
   does not give its path: that is at the level of the notebook (NBAccess). It is opened through Locate, which the core allows to the owner's
   direct evaluation only. *)
$iTKAProjectedPL = 0.7;
iTKANotebookResolve[id_, ref_] := Which[
  ! iTKAInCoreQ[], $iTKARefused,
  ! StringStartsQ[id, "sv://object/nb-"], iTKAOpen["Set", <|"Id" -> id|>, 0.],
  TrueQ[Lookup[ref, "Projected", False]], iTKAOpen["Notebook", <|"PathHash" -> iTKAGet[ref, "PathHash"]|>, $iTKAProjectedPL],
  True, With[{p = iTKAFindNotebook[Lookup[ref, "PathHash", None]]}, If[StringQ[p], iTKAOpen["Notebook", <|"Path" -> p|>, 0.], iTKANoOpen[]]]];
(* the function of the core that calls a Locate can be called by itself, so a Locate looks at the principal, too *)
iTKALocateQ[] := iTKAInCoreQ[] && TrueQ[SourceVault`TheKGPrivate`iTKGDirectQ[]];
iTKANotebookLocate[ref_] := If[! iTKALocateQ[], $iTKARefused, With[{p = iTKAFindNotebook[Lookup[ref, "PathHash", None]]}, If[StringQ[p], <|"Path" -> p|>, p]]];

(* ---------------- 4. registries: translated notebooks, computation notebooks, decks ---------------- *)
iTKARegistryRows[] := <|
  "Paper" -> If[iTKADef[SourceVault`SourceVaultPaperNotebooks], iTKACall[SourceVault`SourceVaultPaperNotebooks], Missing["ModuleNotLoaded"]],
  "Compute" -> If[iTKADef[SourceVault`SourceVaultComputeNotebooks], iTKACall[SourceVault`SourceVaultComputeNotebooks], Missing["ModuleNotLoaded"]],
  "Decks" -> If[iTKADef[SourceVault`SourceVaultSlideDeckRegistry], iTKACall[SourceVault`SourceVaultSlideDeckRegistry], Missing["ModuleNotLoaded"]]|>;
iTKARegistryStamp[] := If[! iTKAInCoreQ[], $iTKARefused, With[{r = iTKAShare["registries", iTKAHold["registries", iTKARegistryRows[]]]},
  If[NoneTrue[r, ListQ], {"Unavailable", If[AllTrue[r, MissingQ], "ModuleNotLoaded", "Error"]}, {$iTKAVersion, iTKAKey[r]}]]];
(* an old registration has no language *)
iTKALanguage[x_] := With[{l = iTKAGet[x, "TargetLanguage"]}, If[StringTrim[l] === "", "und", l]];
iTKARegistryRead[ctx_] := Module[{r, paper, compute, decks, bad, status = "OK", reason = "", nodes, edges, pid, cid, did, pl, src},
  If[! iTKAInCoreQ[], Return[iTKANo["Refused"]]];
  r = If[iTKALiveQ[ctx], iTKATake["registries", iTKARegistryRows[]], Join[<|"Paper" -> {}, "Compute" -> {}, "Decks" -> {}|>, KeyTake[iTKAOptions[ctx], {"Paper", "Compute", "Decks"}]]];
  bad = Select[r, ! ListQ[#] &];
  If[Length[bad] === 3, Return[iTKANo[If[AllTrue[bad, MissingQ], "ModuleNotLoaded", "Error"]]]];
  If[bad =!= <||>, status = "Partial"; reason = If[AllTrue[bad, MissingQ], "ModuleNotLoaded", "Error"]];
  {paper, compute, decks} = iTKARows[r[#]] & /@ {"Paper", "Compute", "Decks"};
  pl[x_] := iTKAPL[Lookup[x, "PrivacyLevel", 1.]];
  (* a registration made by hand can have a path as its source: no Id is made of it, and it is counted *)
  pid[x_] := If[SourceVault`TheKGPrivate`iTKGPathLikeQ[iTKAGet[x, "SourceId"]], Missing["Unrecognized"], iTKAId["PaperNotebook", iTKAGet[x, "SourceId"], iTKALanguage[x]]];
  cid[x_] := iTKAId["ComputeNotebook", iTKAGet[x, "Id"]]; did[x_] := iTKAId["Deck", iTKAGet[x, "Id"]];
  nodes = Join[
    Map[iTKANode[pid[#], "PaperNotebook", <|"Home" -> "papernb", "Label" -> iTKAGet[#, "Title"], "Date" -> iTKADate[Lookup[#, "UpdatedAtUTC", ""]], "PrivacyLevel" -> pl[#],
      "Tags" -> iTKAStrings[{iTKAGet[#, "TargetLanguage"]}], "Ref" -> <|"SourceId" -> iTKAGet[#, "SourceId"], "Language" -> iTKALanguage[#]|>|>] &, paper],
    Map[iTKANode[cid[#], "ComputeNotebook", <|"Home" -> "computenb", "Label" -> iTKAGet[#, "Title"], "Date" -> iTKADate[Lookup[#, "UpdatedAtUTC", ""]], "PrivacyLevel" -> pl[#],
      "Ref" -> <|"ComputeId" -> iTKAGet[#, "Id"]|>, "Aliases" -> iTKAStrings[{iTKAGet[#, "URI"]}]|>] &, compute],
    Map[iTKANode[did[#], "Deck", <|"Home" -> "slidedeck", "Label" -> iTKAGet[#, "Title"], "Surface" -> iTKAStrings[Lookup[#, "Aliases", {}]], "Date" -> iTKADate[Lookup[#, "UpdatedAtUTC", ""]], "PrivacyLevel" -> pl[#],
      "Ref" -> <|"DeckId" -> iTKAGet[#, "Id"]|>, "Aliases" -> iTKAStrings[{iTKAGet[#, "SlideURL"]}]|>] &, decks]];
  src[x_] := SelectFirst[{iTKARef[iTKAGet[x, "SourceId"], ctx], iTKARef[iTKAGet[x, "URI"], ctx]}, StringQ, None];
  edges = Join[
    Map[iTKAEdge["Derives", {src[#], pid[#]}, pl[#], "PaperNotebook"] &, paper],
    Flatten[Map[Function[x, Map[iTKAEdge["Cites", {cid[x], #}, pl[x], "ComputeSources"] &,
      DeleteDuplicates[Select[iTKARef[iTKAGet[#, "Ref"], ctx] & /@ iTKARows[Lookup[x, "Sources", {}]], StringQ]]]], compute]],
    (* the hyperedge stays only when the notebook of the file is a node; the core looks at that *)
    Map[iTKAEdge["Derives", {With[{f = iTKAGet[#, "DeckFile"]}, If[f === "", None, iTKAPathId[f, ctx]]], did[#]}, pl[#], "DeckFile"] &, decks]];
  iTKAResult[ctx, status, reason, nodes, edges, iTKAWarn["PaperSourceIsPath", Count[paper, _?(SourceVault`TheKGPrivate`iTKGPathLikeQ[iTKAGet[#, "SourceId"]] &)]]]];
iTKARegistryNormalize[a_] := Which[! iTKAInCoreQ[], $iTKARefused,
  AssociationQ[a] && StringQ[Lookup[a, "SourceId", None]], iTKAId["PaperNotebook", a["SourceId"], iTKALanguage[a]], True, Missing["Unrecognized"]];
(* the registration behind a "Ref", and its notebook now *)
iTKARegistryRow[ref_] := Module[{rows},
  rows = iTKARows[Which[
    KeyExistsQ[ref, "SourceId"] && iTKADef[SourceVault`SourceVaultPaperNotebooks], iTKACall[SourceVault`SourceVaultPaperNotebooks],
    KeyExistsQ[ref, "ComputeId"] && iTKADef[SourceVault`SourceVaultComputeNotebooks], iTKACall[SourceVault`SourceVaultComputeNotebooks],
    KeyExistsQ[ref, "DeckId"] && iTKADef[SourceVault`SourceVaultSlideDeckRegistry], iTKACall[SourceVault`SourceVaultSlideDeckRegistry],
    True, {}]];
  SelectFirst[rows, Which[
    KeyExistsQ[ref, "SourceId"], iTKAGet[#, "SourceId"] === ref["SourceId"] && iTKALanguage[#] === Lookup[ref, "Language", ""],
    KeyExistsQ[ref, "ComputeId"], iTKAGet[#, "Id"] === ref["ComputeId"], True, iTKAGet[#, "Id"] === Lookup[ref, "DeckId", None]] &, None]];
iTKARegistryFile[r_] := SelectFirst[{iTKAGet[r, "Notebook"], iTKAGet[r, "DeckFile"]}, # =!= "" && FileExistsQ[#] && StringEndsQ[#, ".nb", IgnoreCase -> True] &, Missing["NotFound"]];
iTKARegistryResolve[id_, ref_] := Module[{r, nb, pl},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  r = iTKARegistryRow[ref];
  If[! AssociationQ[r], Return[iTKANoOpen[]]];
  nb = iTKARegistryFile[r]; pl = iTKAPL[Lookup[r, "PrivacyLevel", 1.]];
  Which[
    StringStartsQ[iTKAGet[r, "SlideURL"], "https://" | "http://"], iTKAOpen["URL", <|"URL" -> r["SlideURL"]|>, pl],
    StringQ[nb], iTKAOpen["Notebook", <|"Path" -> nb|>, pl],
    True, iTKANoOpen[]]];
iTKARegistryLocate[ref_] := If[! iTKALocateQ[], $iTKARefused, With[{r = iTKARegistryRow[ref]}, With[{p = If[AssociationQ[r], iTKARegistryFile[r], Missing["NotFound"]]}, If[StringQ[p], <|"Path" -> p|>, p]]]];

(* ---------------- 5. sources: papers and other sources, and the Eagle items that other rows name ---------------- *)
iTKAEagleIdOf[s_String] := Which[
  StringStartsQ[s, "eagle:"], StringDrop[s, 6],
  StringStartsQ[s, "sv://object/eagle-"], Quiet[URLDecode[StringDrop[s, 18]]],
  True, Nothing];
iTKAEagleIdOf[_] := Nothing;
(* the ids in the graphs, read once per state of the store *)
If[! ListQ[$iTKAGraphEagle], $iTKAGraphEagle = {None, {}}];
iTKAGraphEagleIds[] := Module[{s = iTKAKGStamp[], root},
  If[First[s] === "Unavailable", Return[{}]];
  If[First[$iTKAGraphEagle] === s, Return[Last[$iTKAGraphEagle]]];
  root = iTKACall[SourceVault`SourceVaultKGRoot];
  $iTKAGraphEagle = {s, Union[Flatten[Map[Function[f, With[{j = SourceVault`TheKGPrivate`iTKGReadJSON[f]},
    If[AssociationQ[j], Map[{iTKAEagleIdOf[iTKAGet[#, "Reference"]], iTKAEagleIdOf[iTKAGet[#, "Locator"]]} &, iTKARows[Lookup[j, "Sources", {}]]], {}]]],
    iTKAList[Quiet[FileNames["*.json", FileNameJoin[{root, "graphs"}]]]]]]]};
  Last[$iTKAGraphEagle]];
(* the rows that slideproject and registries have read in this build are used again *)
iTKAEagleIds[] := Module[{r = iTKALook["registries", iTKARegistryRows[]], slides = iTKALook["slideproject", iTKASlideRows[]]}, Union[Flatten[{iTKAGraphEagleIds[],
  Map[iTKAEagleIdOf, Flatten[iTKAStrings[iTKAList[Lookup[#, "Sources", {}]]] & /@ iTKARows[slides]]],
  Map[iTKAEagleIdOf[iTKAGet[#, "Ref"]] &, Flatten[iTKARows[Lookup[#, "Sources", {}]] & /@ iTKARows[r["Compute"]]]],
  Map[iTKAEagleIdOf[iTKAGet[#, "SourceId"]] &, iTKARows[r["Paper"]]]}]]];
(* by its name: SourceVault_series.wl asks Names[...] whether this function is there, so the symbol must not be made here *)
iTKAEagleOnlineQ[] := With[{n = "SourceVault`SourceVaultEagleLibraryOnlineQ"}, Names[n] === {} || With[{f = Symbol[n]}, ! iTKADef[f] || TrueQ[iTKACall[f]]]];
iTKAEagleReadyQ[] := iTKADef[SourceVault`SourceVaultEagleItem] && iTKADef[SourceVault`SourceVaultEagleSummaryRow];
iTKASourceGather[] := With[{rows = iTKASourceRows[]}, {rows, If[ListQ[rows], iTKAEagleIds[], {}]}];
(* The state of the library for the named items, without a reading of it: the file that Eagle rewrites with every change (by the function with
   which SourceVault_eagle.wl itself notices one), the files of the summaries (they hold the level that the owner gave) and the settings of
   the levels. A slow build reads the items again when it has changed. *)
iTKAEagleRecord[id_] := With[{p = If[iTKADef[SourceVault`Private`iSVEGSummaryPath], iTKACall[SourceVault`Private`iSVEGSummaryPath, id], None]}, If[StringQ[p], p, None]];
iTKAEagleState[ids_List, online_] := iTKAKey[{
  If[online && iTKADef[SourceVault`Private`iSVEGMtimeStamp] && StringQ[SourceVault`$SourceVaultEagleLibrary], iTKACall[SourceVault`Private`iSVEGMtimeStamp, SourceVault`$SourceVaultEagleLibrary], None],
  Map[With[{p = iTKAEagleRecord[#]}, If[p === None, None, iTKAFileMark[p]]] &, ids],
  {SourceVault`$SourceVaultEagleLibrary, SourceVault`$SourceVaultEaglePrivacyLevel, SourceVault`$SourceVaultEagleCloudPublishablePL, SourceVault`$SourceVaultEagleCloudPublishableTag}}];
(* a row that an earlier reading found, at the level that its summary has now when that is higher *)
iTKAEagleKeep[n_] := With[{p = iTKAEagleRecord[iTKAGet[Lookup[n, "Ref", <||>], "EagleId"]]}, With[{j = If[p === None || ! FileExistsQ[p], None, SourceVault`TheKGPrivate`iTKGReadJSON[p]]},
  If[AssociationQ[j] && NumericQ[Lookup[j, "PrivacyLevel", None]], Append[n, "PrivacyLevel" -> Max[iTKAPL[j["PrivacyLevel"]], iTKAPL[n["PrivacyLevel"]]]], n]]];
$iTKASourceKeys = {"Id", "URI", "URL", "Title", "Summary", "Date", "PrivacyLevel", "Tags"};
iTKASourceStamp[] := Module[{rows, ids, ready, online},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  {rows, ids} = iTKAHold["sources", iTKASourceGather[]];
  If[! ListQ[rows], Return[{"Unavailable", If[MissingQ[rows], "ModuleNotLoaded", "Error"]}]];
  (* all that Read uses: a level that was raised must not wait for the next new source *)
  {$iTKAVersion, iTKAKey[Sort[KeyTake[#, $iTKASourceKeys] & /@ iTKARows[rows]]], iTKAKey[ids],
    If[ids === {}, None, ready = iTKAEagleReadyQ[]; online = iTKAEagleOnlineQ[]; {ready, online, If[ready, iTKAEagleState[ids, online], None]}]}];
iTKASourceRead[ctx_] := Module[{o = iTKAOptions[ctx], rows, ids, eagle = {}, kept = {}, status = "OK", reason = "", miss = 0, skipped = 0, nodes, row},
  If[! iTKAInCoreQ[], Return[iTKANo["Refused"]]];
  If[iTKALiveQ[ctx],
    {rows, ids} = iTKATake["sources", iTKASourceGather[]];
    If[! ListQ[rows], Return[iTKANo[If[MissingQ[rows], "ModuleNotLoaded", "Error"]]]];
    $iTKASourceIds = iTKASourceMap[rows]; $iTKASourceIdsAt = AbsoluteTime[];
    Which[
      ids === {}, Null,
      ! iTKAEagleReadyQ[], status = "Partial"; reason = "ModuleNotLoaded",
      ! iTKAEagleOnlineQ[], status = "Partial"; reason = "Offline",
      (* one item is enough for SourceVault_eagle.wl to look through the whole library: only a slow build asks for it *)
      ! TrueQ[Lookup[ctx, "Slow", False]], status = "Partial"; reason = "SlowSkipped"; skipped = Length[ids],
      True, eagle = Map[Function[i, With[{x = iTKACall[SourceVault`SourceVaultEagleItem, i]}, With[{y = If[AssociationQ[x], iTKACall[SourceVault`SourceVaultEagleSummaryRow, x], None]},
        If[AssociationQ[y], Join[y, <|"Id" -> i|>], miss++; Nothing]]]], ids]];
    (* the library is not read now: the items that an earlier reading found stay *)
    If[status === "Partial", kept = With[{c = SourceVault`TheKGPrivate`iTKGCache["sources"], want = AssociationThread[iTKAId["EagleItem", #] & /@ ids, True]},
      If[AssociationQ[c], iTKAEagleKeep /@ Select[c["Nodes"], #["Kind"] === "EagleItem" && KeyExistsQ[want, #["Id"]] &], {}]]],
    rows = Lookup[o, "Rows", {}]; eagle = Lookup[o, "EagleRows", {}];
    If[Lookup[o, "Online", True] === False, eagle = {}; status = "Partial"; reason = "Offline"]];
  row[x_] := <|"Label" -> iTKAGet[x, "Title"], "Text" -> iTKAGet[x, "Summary"], "Date" -> iTKADate[Lookup[x, "Date", ""]], "PrivacyLevel" -> iTKAPL[Lookup[x, "PrivacyLevel", 1.]],
    "Tags" -> iTKAStrings[Lookup[x, "Tags", {}]], "Aliases" -> iTKAStrings[{iTKAGet[x, "URI"], iTKAGet[x, "URL"]}]|>;
  nodes = Join[
    Map[iTKANode[iTKAId["Source", iTKAGet[#, "Id"]], "Source", Join[row[#], <|"Ref" -> <|"SourceId" -> iTKAGet[#, "Id"], "URI" -> iTKAGet[#, "URI"]|>|>]] &, iTKARows[rows]],
    Map[iTKANode[iTKAId["EagleItem", iTKAGet[#, "Id"]], "EagleItem", Join[row[#], <|"Home" -> "eagle", "Ref" -> <|"EagleId" -> iTKAGet[#, "Id"]|>|>]] &, iTKARows[eagle]], kept];
  iTKAResult[ctx, status, reason, nodes, {}, Join[iTKAWarn["EagleItemNotFound", miss], iTKAWarn["EagleSkipped", skipped]]]];
(* The address of a snapshot is an alias of its node, so the core finds it in the table of the tier: no "Normalize" here. *)
iTKASourceResolve[id_, ref_] := Which[
  ! iTKAInCoreQ[], $iTKARefused,
  KeyExistsQ[ref, "EagleId"], iTKAOpen["Eagle", <|"Id" -> ref["EagleId"]|>, 0.],
  StringStartsQ[iTKAGet[ref, "URI"], "sv://"], iTKAOpen["Source", <|"URI" -> ref["URI"]|>, 0.],
  True, iTKANoOpen[]];

(* ---------------- 6. onwork: the notebooks below $onWork ---------------- *)
(* The only place of the KG that reads above 0.95. Level 1.0 gives the path (for its hash) and the mail that a notebook was made from.
   The level of a notebook is the higher one of its row (the declaration) and of its file (iTKAFileLevel: the mark of the status cell, too);
   the file is read only when the row is below 0.95. One that cannot be read, or whose head shows no status cell, counts as 0.95 or above.
   What leaves: for a notebook below 0.95 its title and keywords at that level; for the others only what level 0.7 discloses, at 0.7
   ("HeldToLowReading" counts those that the reading of the file has moved there); the link to the mail at 0.7 or above. The paths and the other fields are dropped here. The "Ref" of a node of the second kind says
   "Projected", so that Resolve does not give the path of its notebook. *)
iTKAOnWorkFull[] := If[! iTKAInCoreQ[], $iTKARefused, iTKACall[Function[NBAccess`NBOnWorkTasks[
  (* :PolicyWaiver: ACC-ELEVATED constant, and only inside the core (iTKAInCoreQ); the path is only hashed and the mail id only linked (owner's link of 2026-11-16), titles of notebooks at 0.95 or above come from the 0.7 reading *)
  NBAccess`PrivacySpec -> <|"AccessLevel" -> 1.0|>, "IncludeDone" -> True, "MaxFiles" -> 20000]]]];
iTKAOnWorkLow[] := If[! iTKAInCoreQ[], $iTKARefused, iTKACall[Function[NBAccess`NBOnWorkTasks[
  (* :PolicyWaiver: ACC-ELEVATED constant, and only inside the core; the staged projection (title, keywords) that NBAccess discloses at 0.7, kept at 0.7 *)
  NBAccess`PrivacySpec -> <|"AccessLevel" -> 0.7|>, "IncludeDone" -> True, "MaxFiles" -> 20000]]]];
iTKAOnWorkWhy[rows_] := Which[ListQ[rows], "", MatchQ[rows, Failure["NBOnWorkNoDirectory", _]], "NoData", True, "Error"];
iTKAOnWorkLink[] := SourceVault`$SourceVaultTheKGNotebookLinks =!= False;
iTKAOnWorkStamp[] := Module[{rows, why},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  If[! iTKADef[NBAccess`NBOnWorkTasks], Return[{"Unavailable", "ModuleNotLoaded"}]];
  rows = iTKAHold["onwork", iTKAOnWorkLow[]]; why = iTKAOnWorkWhy[rows];
  If[why =!= "", Return[{"Unavailable", why}]];
  {$iTKAVersion, iTKAOnWorkLink[], iTKAKey[Sort[Map[{iTKAGet[#, "FileDigest"], With[{d = Lookup[#, "ModificationDate", None]}, If[DateObjectQ[d], AbsoluteTime[d], 0]]} &, iTKARows[rows]]]]}];
(* the level of the file behind a row; None: not known. With inputs from the caller no file is read *)
iTKAOnWorkLevel[ctx_, path_String] := Which[! iTKAInCoreQ[], None, iTKALiveQ[ctx], iTKAFileLevel[path, True], ! KeyExistsQ[iTKAOptions[ctx], "FileLevels"], 0.,
  True, With[{l = Lookup[Replace[iTKAOptions[ctx]["FileLevels"], Except[_Association] -> <||>], path, None]}, If[NumericQ[l], iTKAPL[l], None]]];
iTKAOnWorkRead[ctx_] := Module[{o = iTKAOptions[ctx], full, low, why, items, lost = 0, dark = 0, held = 0, nodes, byTask, mails, needs},
  If[! iTKAInCoreQ[], Return[iTKANo["Refused"]]];
  If[iTKALiveQ[ctx],
    If[! iTKADef[NBAccess`NBOnWorkTasks], Return[iTKANo["ModuleNotLoaded"]]];
    low = iTKATake["onwork", iTKAOnWorkLow[]]; why = iTKAOnWorkWhy[low]; If[why =!= "", Return[iTKANo[why]]];
    full = iTKAOnWorkFull[]; why = iTKAOnWorkWhy[full]; If[why =!= "", Return[iTKANo[why]]],
    full = Lookup[o, "Tasks", {}]; low = Lookup[o, "TasksLow", {}]];
  low = Association[iTKAGet[#, "FileDigest"] -> # & /@ Select[iTKARows[low], iTKAGet[#, "FileDigest"] =!= "" &]];
  (* {what may be shown, level, whether that is the 0.7 reading only, digest, hash, mail} *)
  items = Map[Function[r, Module[{pl = iTKAPL[Lookup[r, "PrivacyLevel", 1.]], d = iTKAGet[r, "FileDigest"], h, seen, dim},
      h = SourceVault`TheKGPrivate`iTKGPathHash[iTKAGet[r, "Path"], iTKARoots[ctx]];
      dim = ! pl < 0.95;
      If[StringQ[h] && ! dim, With[{l = iTKAOnWorkLevel[ctx, iTKAGet[r, "Path"]]}, If[l === None || ! Max[pl, l] < 0.95, dim = True; held++, pl = Max[pl, l]]]];
      seen = If[dim, pl = $iTKAProjectedPL; Lookup[low, d, None], r];
      Which[! StringQ[h], lost++; Nothing, ! AssociationQ[seen], dark++; Nothing,
        True, <|"Row" -> KeyTake[seen, {"Title", "Keywords", "TaskId", "DependsOn", "ModificationDate"}], "PL" -> pl, "Projected" -> dim, "Digest" -> d, "Hash" -> h, "Id" -> iTKAId["NotebookByPathHash", h], "Mail" -> iTKAGet[r, "MailRecordId"]|>]]],
    iTKARows[full]];
  nodes = Map[iTKANode[#["Id"], "Notebook", <|"Label" -> iTKAGet[#["Row"], "Title"], "Tags" -> iTKAStrings[Lookup[#["Row"], "Keywords", {}]], "Date" -> iTKADate[Lookup[#["Row"], "ModificationDate", ""]],
      "PrivacyLevel" -> #["PL"], "Ref" -> Join[<|"PathHash" -> #["Hash"], "FileDigest" -> #["Digest"]|>, If[#["Projected"], <|"Projected" -> True|>, <||>]],
      "Aliases" -> Join[{"nbpath:" <> #["Hash"]}, If[#["Digest"] === "", {}, {"nbdigest:" <> #["Digest"]}]]|>] &, items];
  mails = If[iTKAOnWorkLink[], Map[If[#["Mail"] === "", Nothing, iTKAEdge["Derives", {iTKAId["Mail", #["Mail"]], #["Id"]}, Max[#["PL"], 0.7], "NotebookMailLink"]] &, items], {}];
  (* a TaskId that two notebooks carry names none of them *)
  byTask = Map[First, Select[GroupBy[Select[items, iTKAGet[#["Row"], "TaskId"] =!= "" &], #["Row"]["TaskId"] &], Length[#] === 1 &]];
  needs = Flatten[Map[Function[x, Map[With[{b = Lookup[byTask, #, None]}, If[b === None, Nothing, iTKAEdge["Prerequisite", {b["Id"], x["Id"]}, Max[b["PL"], x["PL"]], "DependsOn"]]] &,
    DeleteDuplicates[iTKAStrings[Lookup[x["Row"], "DependsOn", {}]]]]], items]];
  iTKAResult[ctx, "OK", "", nodes, Join[mails, needs], Join[iTKAWarn["OutsideRoot", lost], iTKAWarn["NoLowReading", dark], iTKAWarn["HeldToLowReading", held]]]];

(* ---------------- 7. mail: the metadata index ---------------- *)
(* {number, bytes, newest time, hash of the contents} of the index files: no name, for a name is that of a mailbox *)
iTKAMailFiles[] := Module[{root = If[iTKADef[SourceVault`SourceVaultMailStoreRoot], iTKACall[SourceVault`SourceVaultMailStoreRoot], None]},
  If[! StringQ[root] || ! DirectoryQ[root], Return[iTKAFileSum[{}]]];
  iTKAFileSum[Quiet[FileNames["*.svmailidx", root, 2]]]];
iTKAFileSum[files_] := With[{f = Cases[iTKAFileMark /@ iTKAList[files], {_, _Integer, _?NumericQ, ___}]}, {Length[f], Total[f[[All, 2]]], Max[f[[All, 3]], 0], iTKAKey[Sort[f[[All, 4 ;;]]]]}];
(* the same of the ledger of the series layer: what the owner confirmed, rejected or put together changes the sets, not the index *)
iTKALedgerFiles[] := Module[{root = SourceVault`$SourceVaultMailWorkRoot, r},
  If[! iTKADef[SourceVault`SourceVaultMailWorkItems], Return[iTKAFileSum[{}]]];
  If[! StringQ[root], r = If[iTKADef[SourceVault`SourceVaultMailStoreRoot], iTKACall[SourceVault`SourceVaultMailStoreRoot], None]; root = If[StringQ[r], FileNameJoin[{r, "work"}], None]];
  If[! StringQ[root] || ! DirectoryQ[root], iTKAFileSum[{}], iTKAFileSum[Quiet[FileNames["events-*.jsonl", root]]]]];
iTKAMailStamp[] := Which[! iTKAInCoreQ[], $iTKARefused, ! iTKADef[SourceVault`SourceVaultMailSearchIndex], {"Unavailable", "ModuleNotLoaded"},
  True, With[{f = iTKAMailFiles[]}, If[First[f] === 0, {"Unavailable", "NoIndex"}, {$iTKAVersion, f, iTKALedgerFiles[]}]]];
iTKAMailRead[ctx_] := Module[{rows, nodes, sets},
  If[! iTKAInCoreQ[], Return[iTKANo["Refused"]]];
  If[iTKALiveQ[ctx],
    With[{s = iTKAMailStamp[]}, If[First[s] === "Unavailable", Return[iTKANo[Last[s]]]]];
    rows = iTKACall[SourceVault`SourceVaultMailSearchIndex, ""],
    rows = Lookup[iTKAOptions[ctx], "IndexRows", {}]];
  If[! ListQ[rows], Return[iTKANo["Error"]]];
  rows = iTKARows[rows];
  (* a row without a level is private: iTKAPL gives 1. for anything that is not a number *)
  nodes = Map[iTKANode[iTKAId["Mail", iTKAGet[#, "RecordId"]], "Mail", <|"Label" -> iTKAGet[#, "Subject"], "Text" -> iTKAGet[#, "Summary"], "Tags" -> iTKAStrings[{iTKAGet[#, "Category"]}],
    "Date" -> iTKADate[Lookup[#, "Date", ""]], "PrivacyLevel" -> iTKAPL[Lookup[#, "PrivacyLevel", 1.]], "Ref" -> <|"RecordId" -> iTKAGet[#, "RecordId"]|>|>] &, rows];
  sets = If[TrueQ[Lookup[ctx, "Slow", False]], iTKAMailSets[rows, ctx], None];
  If[AssociationQ[sets],
    iTKAResult[ctx, Lookup[sets, "Status", "OK"], Lookup[sets, "Reason", ""], nodes, iTKAList[Lookup[sets, "Edges", {}]], iTKAList[Lookup[sets, "Warnings", {}]]],
    iTKAResult[ctx, "Partial", "SlowSkipped", nodes, {}, {}]]];
(* the mailbox is looked up now and is not kept *)
iTKAMailResolve[id_, ref_] := Module[{rid = iTKAGet[ref, "RecordId"], r, mbox},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  If[rid === "", Return[iTKAOpen["Set", <|"Id" -> id|>, 0.]]];
  r = If[iTKADef[SourceVault`SourceVaultMailIndexGet], iTKACall[SourceVault`SourceVaultMailIndexGet, rid], None];
  If[! AssociationQ[r], Return[iTKANoOpen[]]];
  mbox = SelectFirst[{iTKAGet[r, "MBox"], First[StringSplit[iTKAGet[r, "ShardKey"], "/"], ""]}, # =!= "" &, ""];
  iTKAOpen["Mail", <|"RecordId" -> rid, "MBox" -> mbox|>, iTKAPL[Lookup[r, "PrivacyLevel", 1.]]]];

(* ---------------- 7b. mail: Thread, Series, Business (Slow) ----------------
   Thread    a work item of the series layer: one occurrence of a matter, that is the mails of one thread without a long pause.
             A thread of one mail is given only when a Series or a Business holds it.
   Series    the threads of one title pattern ("SeriesMemberId") and of the patterns that the owner put together with it.
             "SeriesId" is not used: it also covers patterns that joined by a likeness.
   Business  the threads of a business that the owner confirmed.
   RelatedTo (layer S, proposed) a pattern that joined a series by a likeness: the set of that pattern and the set of the series.
   The WorkId is "wrk-" and the first mail that the series layer sees. It does not depend on the option "Window", but it moves when
   an older mail of the thread is fetched and when the first mail grows older than $SourceVaultSeriesWindow; hence the alias threadof:. *)
iTKAWhen[x_] := If[NumberQ[x], SourceVault`TheKGPrivate`iTKGIso[x, True], iTKADate[x]];
$iTKASeriesTypes = {"Series", "RelatedTo"};
$iTKAMailSetTypes = {"Thread", "Series", "Business", "RelatedTo"};
(* the sets that an earlier slow reading found *)
iTKAMailKept[types_List] := With[{c = SourceVault`TheKGPrivate`iTKGCache["mail"]}, If[AssociationQ[c], Select[c["Edges"], MemberQ[types, #["Type"]] &], {}]];
(* the readings of the series layer (work items, series, decisions of the owner); no title is embedded on the way (that would ask a model server) *)
iTKAMailWork[] := Block[{SourceVault`$SourceVaultSeriesEmbedAutoMax = 0},
  {iTKACall[SourceVault`SourceVaultMailWorkItems, "Window" -> SourceVault`$SourceVaultSeriesWindow],
    If[iTKADef[SourceVault`SourceVaultSeriesDiscover],
      iTKACall[SourceVault`SourceVaultSeriesDiscover, "Window" -> SourceVault`$SourceVaultSeriesWindow, "IncludeNotifications" -> True, "IncludeRejected" -> True], $Failed],
    If[iTKADef[SourceVault`SourceVaultSeriesDecisions], iTKACall[SourceVault`SourceVaultSeriesDecisions], $Failed]}];
(* pure: what the owner decided, as rows of the same form. SeriesDiscover leaves out a series that has no period before it looks at the
   decisions, so a pattern without one would look undecided. "SeriesId" of a work item is the series that its pattern belongs to; a pattern
   that the owner decided on never joins one by a likeness (SourceVault_series.wl, iSVSRSeriesModel), so two of them in one series were put
   together by the owner. The level 1. says nothing of a label: there is none. *)
iTKADecisionRows[items_List, dec_Association] := Module[{main = KeyDrop[Association[Map[iTKAGet[#, "SeriesMemberId"] -> iTKAGet[#, "SeriesId"] &, items]], ""]},
  KeyValueMap[Function[{sid, ms}, <|"SeriesId" -> sid, "Status" -> Lookup[dec, sid, "Proposed"], "PrivacyLevel" -> 1.,
      "Members" -> Map[<|"SeriesId" -> #, "Status" -> dec[#], "JoinedBy" -> Missing["Owner"]|> &, ms]|>],
    GroupBy[Select[Keys[dec], KeyExistsQ[main, #] &], main]]];
iTKAMailSets[rows_List, ctx_] := Module[{o = iTKAOptions[ctx], items, series, dec, got, old = {}},
  If[iTKALiveQ[ctx],
    If[! iTKADef[SourceVault`SourceVaultMailWorkItems], Return[<|"Status" -> "Partial", "Reason" -> "ModuleNotLoaded", "Edges" -> iTKAMailKept[$iTKAMailSetTypes], "Warnings" -> {}|>]];
    {items, series, dec} = iTKAMailWork[];
    items = If[AssociationQ[items], Lookup[items, "Items", $Failed], $Failed];
    If[! ListQ[items], Return[<|"Status" -> "Partial", "Reason" -> "Error", "Edges" -> iTKAMailKept[$iTKAMailSetTypes], "Warnings" -> {}|>]],
    items = Lookup[o, "WorkItems", {}]; series = Lookup[o, "SeriesRows", {}]; dec = Lookup[o, "SeriesDecisions", <||>]];
  (* the rows of SeriesDiscover come after those of the decisions: they have the labels *)
  series = If[ListQ[series] && AssociationQ[dec], Join[iTKADecisionRows[iTKARows[items], dec], iTKARows[series]], $Failed];
  (* without the rows of the series it is not known what the owner rejected: no new Series, the old ones stay *)
  If[! ListQ[series], old = iTKAMailKept[$iTKASeriesTypes]];
  got = iTKAMailSetRows[rows, iTKARows[items], If[ListQ[series], series, None], Flatten[Map[#["Id"] & /@ #["Members"] &, old]]];
  If[ListQ[series], <|"Status" -> "OK", "Reason" -> "", "Edges" -> got[[1]], "Warnings" -> got[[2]]|>,
    <|"Status" -> "Partial", "Reason" -> "Error", "Edges" -> Join[got[[1]], old], "Warnings" -> got[[2]]|>]];

(* pure: one work item -> its thread. A mail that is not in the index has no level here: 1. *)
iTKAThreadOf[item_, plOf_] := Module[{mails = DeleteDuplicates[iTKAStrings[iTKAList[Lookup[item, "RecordIds", {}]]]], ids, id = iTKAId["MailThread", iTKAGet[item, "WorkId"]], biz = Lookup[item, "Business", None]},
  ids = iTKAId["Mail", #] & /@ mails;
  If[! StringQ[id] || ids === {} || ! VectorQ[ids, StringQ], Return[Nothing]];
  <|"Id" -> id, "First" -> First[mails], "Mails" -> ids, "PL" -> Max[Lookup[plOf, mails, 1.]], "Label" -> iTKAGet[item, "Subject"],
    "T0" -> iTKAWhen[Lookup[item, "FirstDate", ""]], "T1" -> iTKAWhen[Lookup[item, "Date", ""]], "Pattern" -> iTKAGet[item, "SeriesMemberId"],
    "Business" -> If[AssociationQ[biz], iTKAGet[biz, "BusinessId"], ""], "BusinessName" -> If[AssociationQ[biz], iTKAGet[biz, "Name"], ""]|>];
iTKASpan[ts_List] := <|"T0" -> First[Sort[DeleteCases[#["T0"] & /@ ts, ""]], ""], "T1" -> Last[Sort[DeleteCases[#["T1"] & /@ ts, ""]], ""]|>;
iTKATop[ts_List] := Max[#["PL"] & /@ ts];
iTKALatest[ts_List] := Last[SortBy[ts, {#["T1"], #["Id"]} &]];

(* pure: the index rows, the work items and the rows of the series (None: not known; "held" names the threads that the
   old Series hold) -> {hyperedges, warnings} *)
iTKAMailSetRows[rows_List, items_List, series_, held_List : {}] := Module[{plOf, threads, biz, sets = <||>, seriesEdges = {}, likeEdges = {}, joined = {}, lone = 0, used, threadEdges, bizEdges},
  plOf = GroupBy[Map[{iTKAGet[#, "RecordId"], iTKAPL[Lookup[#, "PrivacyLevel", 1.]]} &, rows], First -> Last, Max];
  threads = DeleteDuplicatesBy[Map[iTKAThreadOf[#, plOf] &, items], #["Id"] &];
  biz = KeyDrop[GroupBy[threads, #["Business"] &], ""];
  bizEdges = KeyValueMap[Function[{b, ts}, iTKAEdge["Business", #["Id"] & /@ ts, iTKATop[ts], "MailWorkItems",
    Join[<|"Id" -> iTKAId["Business", b], "Label" -> First[ts]["BusinessName"], "Provenance" -> <|"NamedBy" -> "Owner"|>|>, iTKASpan[ts]]]], KeySelect[biz, StringQ[iTKAId["Business", #]] &]];
  If[ListQ[series], {sets, joined, seriesEdges} = iTKASeriesSets[threads, series];
    lone = Count[joined, _?(! SubsetQ[Keys[sets], #["Pair"]] &)];
    likeEdges = Map[Function[j, iTKAEdge["RelatedTo", iTKAId["Series", #] & /@ j["Pair"], Max[iTKATop[sets[#]] & /@ j["Pair"]], "SeriesDiscover",
      <|"Layer" -> "S", "Basis" -> "Similarity", "Status" -> "Proposed", "Weight" -> 0.3, "Provenance" -> <|"OriginalBasis" -> j["Basis"], "Score" -> j["Score"]|>|>]],
      Select[joined, SubsetQ[Keys[sets], #["Pair"]] &]]];
  used = AssociationThread[Join[#["Id"] & /@ Flatten[{Values[sets], Values[biz]}], held], True];
  threadEdges = Map[Function[t, iTKAEdge["Thread", MapIndexed[<|"Id" -> #1, "Role" -> If[#2 === {1}, "first", "member"]|> &, t["Mails"]], t["PL"], "MailWorkItems",
    <|"Id" -> t["Id"], "Label" -> t["Label"], "T0" -> t["T0"], "T1" -> t["T1"], "Aliases" -> {"threadof:" <> t["First"]}|>]], Select[threads, Length[#["Mails"]] > 1 || KeyExistsQ[used, #["Id"]] &]];
  {Join[threadEdges, seriesEdges, bizEdges, likeEdges], Join[iTKAWarn["BadWorkItem", Length[items] - Length[threads]], iTKAWarn["JoinedPatternWithoutSet", lone]]}];

(* pure: -> {<|pattern -> its threads|>, the patterns that joined by a likeness, the Series} *)
iTKASeriesSets[threads_List, series_List] := Module[{fold = <||>, of = <||>, rejected = <||>, joined = {}, sets, own},
  Scan[Function[s, Module[{main = iTKAGet[s, "SeriesId"], ms = Select[iTKARows[Lookup[s, "Members", {}]], iTKAGet[#, "SeriesId"] =!= "" &], sure},
    Scan[If[Lookup[#, "Status", ""] === "Rejected", rejected[#["SeriesId"]] = True, of[#["SeriesId"]] = {#, s}] &, ms];
    (* what the owner put together *)
    sure = #["SeriesId"] & /@ Select[ms, Lookup[#, "JoinedBy", None] === Missing["Owner"] && Lookup[#, "Status", ""] === "Confirmed" &];
    If[MemberQ[sure, main], Scan[If[# =!= main, fold[#] = main] &, sure]];
    joined = {joined, Map[Function[m, With[{j = m["JoinedBy"]}, <|"Pair" -> {main, m["SeriesId"]}, "Basis" -> iTKAGet[j, "Basis"], "Score" -> With[{x = Lookup[j, "Score", 0.]}, If[NumberQ[x], N[x], 0.]]|>]],
      Select[ms, AssociationQ[Lookup[#, "JoinedBy", None]] && Lookup[#, "Status", ""] =!= "Rejected" && #["SeriesId"] =!= main &]]}]], series];
  own = KeySelect[GroupBy[threads, #["Pattern"] &], StringQ[iTKAId["Series", #]] && ! KeyExistsQ[rejected, #] &];
  sets = Select[GroupBy[Flatten[KeyValueMap[Function[{p, ts}, {Lookup[fold, p, p], #} & /@ ts], own], 1], First -> Last], Length[#] > 1 &];
  {sets, Flatten[joined], KeyValueMap[Function[{p, ts}, Module[{m, s, tag, by = "Subject", merged = Keys[Select[fold, # === p &]]},
    {m, s} = Lookup[of, p, {<||>, <||>}];
    tag = iTKALatest[ts]["Label"];
    (* The label of a pattern is written by the local model from all mails of the pattern. It is used only when these are the mails of
       this set and nothing above the level of the set was read for it. *)
    If[iTKAGet[m, "Label"] =!= "" && Lookup[m, "Count", -1] === Length[Lookup[own, p, {}]] && iTKAPL[Lookup[s, "PrivacyLevel", 1.]] <= iTKATop[ts], tag = m["Label"]; by = "LocalModel"];
    iTKAEdge["Series", #["Id"] & /@ ts, iTKATop[ts], "MailWorkItems", Join[<|"Id" -> iTKAId["Series", p], "Label" -> tag, "Aliases" -> (iTKAId["Series", #] & /@ merged),
      "Provenance" -> <|"LabelBy" -> by, "Confirmed" -> (Lookup[m, "Status", ""] === "Confirmed")|>|>, iTKASpan[ts]]]]], sets]}];

(* ---------------- 8. oops: the archive of the mailing list ----------------
   Read only when the owner has loaded it in this kernel; it is never loaded from here, and no file of it is opened.
   Every row is at $iTKAOOPSLevel or above, so it is in tier l only. The text of a mail is not given (only its subject). *)
(* :PolicyWaiver: PRIV-LEVEL-LITERAL the floor of the specification (25-5) for all that comes from the archive *)
$iTKAOOPSLevel = 0.85;
iTKAOOPSState[] := With[{s = SourceVault`$svOOPSState}, If[AssociationQ[s] && TrueQ[Lookup[s, "Loaded", False]], s, None]];
iTKAOOPSStamp[] := Module[{s = iTKAOOPSState[], st},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  If[s === None, Return[{"Unavailable", "NotLoaded"}]];
  st = If[iTKADef[SourceVault`SourceVaultOOPSStatus], iTKACall[SourceVault`SourceVaultOOPSStatus], None];
  {$iTKAVersion, If[AssociationQ[st], KeyTake[st, {"MailCount", "SessionCount", "TopicCount", "Files"}], None], Length[iTKAList[Lookup[s, #, {}]]] & /@ {"Mails", "Sessions", "QuoteEdges"}}];
(* "Thu, 3 Nov 1994 12:34:56 +0900" -> ISO 8601 *)
$iTKAMonths = AssociationThread[{"jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"} -> Range[12]];
$iTKAMailDate = RegularExpression["(?<!\\d)(\\d{1,2})[ \\-]+([A-Za-z]{3})[a-z]*\\.?[ \\-]+(\\d{4}|\\d{2})(?!\\d)(?:\\s+(\\d{1,2}):(\\d{2})(?::(\\d{2}))?)?(?:\\s*([+-]\\d{4}))?"];
iTKAMailDate[s_String] := Module[{c = StringCases[s, $iTKAMailDate :> {"$1", "$2", "$3", "$4", "$5", "$6", "$7"}, 1], m, y, two},
  If[c === {}, Return[SourceVault`TheKGPrivate`iTKGDate[iTKADate[s]]]];
  c = First[c]; m = Lookup[$iTKAMonths, ToLowerCase[c[[2]]], 0]; y = FromDigits[c[[3]]];
  If[m === 0, Return[""]];
  If[StringLength[c[[3]]] === 2, y += If[y < 70, 2000, 1900]];
  two[x_] := IntegerString[If[x === "", 0, FromDigits[x]], 10, 2];
  StringJoin[IntegerString[y, 10, 4], "-", two[ToString[m]], "-", two[c[[1]]], If[c[[4]] === "", "", "T" <> two[c[[4]]] <> ":" <> two[c[[5]]] <> ":" <> two[c[[6]]] <> c[[7]]]]];
iTKAMailDate[_] := "";
(* "sv://mail/12" -> 12; anything else (a page of the web) -> None *)
iTKACounter[s_String] := With[{c = StringCases[s, RegularExpression["^sv://mail/(\\d+)$"] :> "$1"]}, If[c === {}, None, FromDigits[First[c]]]];
iTKACounter[_] := None;
(* <|"<ns>:<id>" -> {counter...}|>: the marks [ns id] in the text of the mails, by the rule of SourceVault_oopsseed.wl *)
iTKATopicIndex[mails_List] := GroupBy[Flatten[Map[Function[m, {#, m["Counter"]} & /@ DeleteDuplicates[
  StringCases[iTKAGet[m, "Body"], RegularExpression["\\[([A-Za-z]+)[ \\t]*([0-9]+)\\]"] -> "$1:$2"]]], mails], 1], First -> Last, Union];
(* the number of a topic without leading zeros, as in the dictionary *)
iTKATopicKey[k_String] := With[{p = StringSplit[k, ":"]}, If[Length[p] === 2 && StringMatchQ[p[[2]], DigitCharacter ..], p[[1]] <> ":" <> ToString[FromDigits[p[[2]]]], k]];

iTKAOOPSRead[ctx_] := Module[{s, topics = None, rows},
  If[! iTKAInCoreQ[], Return[iTKANo["Refused"]]];
  If[iTKALiveQ[ctx],
    s = iTKAOOPSState[];
    If[s === None, Return[iTKANo["NotLoaded"]]];
    If[iTKADef[SourceVault`Private`iSVOOPSEnsureTopicMailIndex], topics = iTKACall[SourceVault`Private`iSVOOPSEnsureTopicMailIndex]],
    s = Lookup[iTKAOptions[ctx], "OOPSState", None];
    If[! AssociationQ[s] || ! TrueQ[Lookup[s, "Loaded", False]], Return[iTKANo["NotLoaded"]]]];
  If[! ListQ[Lookup[s, "Mails", None]], Return[iTKANo["Error"]]];
  rows = iTKAOOPSRows[s, topics];
  iTKAResult[ctx, "OK", "", rows[[1]], rows[[2]], rows[[3]]]];
(* pure: the state of the archive and the topic index (None: made here) -> {nodes, hyperedges, warnings} *)
iTKAOOPSRows[s_Association, topics_] := Module[{raw = iTKARows[s["Mails"]], mails, byC, plOf, dateOf, top, id, nodes, threads, cites, index, entries, sets, known},
  mails = Select[raw, IntegerQ[Lookup[#, "Counter", None]] && Lookup[#, "Counter"] >= 0 &];
  byC = GroupBy[mails, #["Counter"] &];
  (* a mail without a level is private: 1. *)
  plOf = Map[Max[$iTKAOOPSLevel, iTKAPL[Lookup[#, "PrivacyLevel", 1.]] & /@ #] &, byC];
  byC = First /@ byC; dateOf = iTKAMailDate[Lookup[#, "Date", ""]] & /@ byC;
  id[c_] := iTKAId["OOPSMail", c];
  top[cs_] := Max[$iTKAOOPSLevel, Lookup[plOf, cs, 1.]];
  nodes = KeyValueMap[Function[{c, m}, iTKANode[id[c], "OOPSMail", <|"Label" -> iTKAGet[m, "Subject"], "Date" -> dateOf[c], "PrivacyLevel" -> plOf[c], "Ref" -> <|"Counter" -> c|>|>]], byC];
  (* the sessions: the same subject without Re:, or an explicit quotation, at most some hundred mails apart. One mail alone is no thread. *)
  threads = Map[Function[t, With[{cs = Union[Select[iTKAList[Lookup[t, "MailCounters", {}]], IntegerQ]]}, If[Length[cs] < 2, Nothing,
    iTKAEdge["Thread", MapIndexed[<|"Id" -> id[#1], "Role" -> If[#2 === {1}, "first", "member"]|> &, cs], top[cs], "OOPSSessions",
      <|"Id" -> iTKAId["OOPSThread", First[cs]], "Label" -> iTKAGet[t, "Subject"], "T0" -> Lookup[dateOf, First[cs], ""], "T1" -> Lookup[dateOf, Last[cs], ""],
        "Provenance" -> <|"Method" -> "SameSubjectOrQuotation", "SessionKind" -> iTKAGet[t, "SessionKind"]|>|>]]]], iTKARows[Lookup[s, "Sessions", {}]]];
  cites = Select[Map[{iTKACounter[Lookup[#, "FromMailRef", None]], iTKACounter[Lookup[#, "ToMailRef", None]], iTKAGet[#, "QuoteEdgeId"], iTKAGet[#, "QuoteKind"]} &, iTKARows[Lookup[s, "QuoteEdges", {}]]],
    KeyExistsQ[byC, #[[1]]] && KeyExistsQ[byC, #[[2]]] &];
  cites = Map[iTKAEdge["Cites", {id[#[[1]]], id[#[[2]]]}, top[#[[{1, 2}]]], "OOPSQuoteEdges", <|"Provenance" -> <|"QuoteEdgeId" -> #[[3]], "QuoteKind" -> #[[4]]|>|>] &, DeleteDuplicatesBy[cites, #[[{1, 2}]] &]];
  index = If[AssociationQ[topics], topics, iTKATopicIndex[Values[byC]]];
  index = Merge[KeyValueMap[iTKATopicKey[#1] -> Select[iTKAList[#2], KeyExistsQ[byC, #] &] &, index], Union @@ # &];
  (* only what the dictionary names is a topic: [abc 12] in a text can be anything *)
  entries = iTKARows[Lookup[Replace[Lookup[s, "Dict", <||>], Except[_Association] -> <||>], "Entries", {}]];
  known = Association[Map[iTKAGet[#, "Namespace"] <> ":" <> ToString[Lookup[#, "LocalId", ""]] -> # &, Reverse[entries]]];
  sets = KeyValueMap[Function[{k, cs}, If[cs === {} || ! KeyExistsQ[known, k], Nothing, With[{e = known[k]},
    iTKAEdge["Topic", id /@ cs, top[cs], "OOPSTopicMarks", <|"Id" -> iTKAId["Topic", e["Namespace"], e["LocalId"]], "Label" -> iTKAGet[e, "CanonicalLabel"], "Surface" -> iTKAStrings[iTKAList[Lookup[e, "SurfaceForms", {}]]],
      "T0" -> Lookup[dateOf, First[cs], ""], "T1" -> Lookup[dateOf, Last[cs], ""]|>]]]], index];
  {nodes, Join[threads, cites, sets], Join[iTKAWarn["MailWithoutCounter", Length[raw] - Length[mails]], iTKAWarn["TopicNotInDictionary", Length[Complement[Keys[index], Keys[known]]]]]}];
(* what is not in this kernel has nothing to open: opening it would load the whole archive *)
iTKAOOPSResolve[id_, ref_] := Module[{s = iTKAOOPSState[], p, t},
  If[! iTKAInCoreQ[], Return[$iTKARefused]];
  p = SourceVault`TheKGPrivate`iTKGSplitId[id];
  Which[
    ! AssociationQ[p] || Lookup[p, "Type", ""] === "Topic" || StringStartsQ[id, "sv://relation/"], iTKAOpen["Set", <|"Id" -> id|>, $iTKAOOPSLevel],
    s === None, <|"PrivacyLevel" -> $iTKAOOPSLevel, "Open" -> Missing["NotLoaded"]|>,
    Lookup[p, "Kind", ""] === "OOPSMail", iTKAOpen["OOPSMail", <|"Counter" -> p["Counter"]|>, $iTKAOOPSLevel],
    (* the name of a session holds its last mail, which can change: looked up now *)
    True, t = SelectFirst[iTKARows[Lookup[s, "Sessions", {}]], StringStartsQ[iTKAGet[#, "MailSessionId"], "svmailsession:" <> ToString[Lookup[p, "Counter", ""]] <> "-"] &, None];
      If[AssociationQ[t], iTKAOpen["OOPSThread", <|"Id" -> t["MailSessionId"]|>, $iTKAOOPSLevel], iTKAOpen["Set", <|"Id" -> id|>, $iTKAOOPSLevel]]]];

(* ---------------- 9. registration ---------------- *)
iTKANone[_] := If[! iTKAInCoreQ[], $iTKARefused, Missing["Unrecognized"]];
$iTKAAdapters = <|
  "kg" -> <|"Kinds" -> {"KGNode", "KGBackground"}, "Home" -> "knowledgegraph", "Prefixes" -> {"kgn", "kgb"}, "GroupTypes" -> {"graph", "subgraph", "section"}, "Cost" -> "Fast", "Phase" -> 1,
    "Stamp" -> iTKAKGStamp, "Read" -> iTKAKGRead, "Normalize" -> iTKANone, "Resolve" -> iTKAKGResolve|>,
  "slideproject" -> <|"Kinds" -> {"Notebook"}, "Home" -> "slideproject", "Prefixes" -> {"nb"}, "GroupTypes" -> {"project"}, "Cost" -> "Fast", "Phase" -> 1,
    "Stamp" -> iTKASlideStamp, "Read" -> iTKASlideRead, "Normalize" -> iTKASlideNormalize, "Resolve" -> iTKANotebookResolve, "Locate" -> iTKANotebookLocate|>,
  "registries" -> <|"Kinds" -> {"PaperNotebook", "ComputeNotebook", "Deck"}, "Home" -> "registries", "Prefixes" -> {"pnb", "cnb", "deck"}, "GroupTypes" -> {}, "Cost" -> "Fast", "Phase" -> 1,
    "Stamp" -> iTKARegistryStamp, "Read" -> iTKARegistryRead, "Normalize" -> iTKARegistryNormalize, "Resolve" -> iTKARegistryResolve, "Locate" -> iTKARegistryLocate|>,
  "sources" -> <|"Kinds" -> {"Source", "EagleItem"}, "Home" -> "sources", "Prefixes" -> {"src", "eagle"}, "GroupTypes" -> {}, "Cost" -> "Fast", "Phase" -> 1,
    "Stamp" -> iTKASourceStamp, "Read" -> iTKASourceRead, "Normalize" -> iTKANone, "Resolve" -> iTKASourceResolve|>,
  "onwork" -> <|"Kinds" -> {"Notebook"}, "Home" -> "onwork", "Prefixes" -> {"nb"}, "GroupTypes" -> {}, "Cost" -> "Fast", "Phase" -> 1,
    "Stamp" -> iTKAOnWorkStamp, "Read" -> iTKAOnWorkRead, "Normalize" -> iTKANone, "Resolve" -> iTKANotebookResolve, "Locate" -> iTKANotebookLocate|>,
  "mail" -> <|"Kinds" -> {"Mail"}, "Home" -> "mail", "Prefixes" -> {"svmail"}, "GroupTypes" -> {"thread", "series", "business"}, "Cost" -> "Fast", "Phase" -> 1,
    "Stamp" -> iTKAMailStamp, "Read" -> iTKAMailRead, "Normalize" -> iTKANone, "Resolve" -> iTKAMailResolve|>,
  "oops" -> <|"Kinds" -> {"OOPSMail"}, "Home" -> "oops", "Prefixes" -> {"oopsmail"}, "GroupTypes" -> {"topic", "thread"}, "Cost" -> "NeedsLoaded", "Phase" -> 1,
    "Stamp" -> iTKAOOPSStamp, "Read" -> iTKAOOPSRead, "Normalize" -> iTKANone, "Resolve" -> iTKAOOPSResolve|>|>;
(* with inputs from the caller the state of the real store does not matter, and it is not looked at *)
iTKAStampOf[f_] := ($iTKANoisy = 0; If[! iTKAInCoreQ[], $iTKARefused, If[AssociationQ[SourceVault`TheKGPrivate`$iTKGStampOptions] && SourceVault`TheKGPrivate`$iTKGStampOptions =!= <||>, {$iTKAVersion, "Given"}, f[]]]);
iTKARegister[] := If[iTKADef[SourceVault`TheKGPrivate`iTKGPutAdapter],
  KeyValueMap[Function[{name, spec}, With[{f = spec["Stamp"]}, SourceVault`TheKGPrivate`iTKGPutAdapter[name, Join[spec, <|"Stamp" -> Function[iTKAStampOf[f]], "Done" -> iTKADone|>]]]], $iTKAAdapters], Missing["ModuleNotLoaded"]];
iTKARegister[];
If[iTKADef[SourceVault`TheKGPrivate`iTKGRegisterPublic], Quiet @ Check[SourceVault`TheKGPrivate`iTKGRegisterPublic[
  <|"Module" -> "SourceVault_thekgadapters.wl", "Settings" -> {"$SourceVaultTheKGNotebookLinks", "$SourceVaultTheKGGraphDefaultPL"}|>], Null]];

End[];

EndPackage[];
