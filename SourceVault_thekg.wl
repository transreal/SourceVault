(* ::Package:: *)

(* :CodePrivacyLevel: 0.0 *)

(* SourceVault_thekg.wl -- the KG (the integrated knowledge graph): the store (2026-12-26).
   Specification: SourceVault_info/design/.../03_theKG v0.1. This file is ASCII only.

   The KG keeps no copy of the other stores as its own truth. It has three tables (nodes, hyperedges, incidences),
   derived from the stores by adapters, and its own append-only relation log.

   Part 1 (unit U1a, pure functions; no file is read or written):
     1. small tools and failures          5. the identity of a notebook (hash of its path key)
     2. types and roles (closed)          6. references -> Id (SourceVaultTheKGId)
     3. Ids: build and split              7. shaping of node rows and hyperedge rows
     4. members and Key                   8. assembly: rows -> the projection of one tier
                                          (9. synthetic rows: test codes/_thekg_drafts/thekg_fixture.wl)
   Part 2 (unit U1b): principal, adapter registry and build, relation log, projection files, read / write API, contracts.

   Tiers: "c" = PrivacyLevel < 0.5, "l" = PrivacyLevel < 0.95 (contains c). Nothing about a row outside a tier
   (its Id, a count, a warning) may show in what is made for that tier.
   Never put a path, a folder name, a mail subject or a mailbox name into an Id, a Ref or an alias. *)

BeginPackage["SourceVault`"];

$SourceVaultTheKGRoot::usage = "$SourceVaultTheKGRoot is the folder of the relation log of the KG (Automatic = thekg under the PrivateVault root). Tests set a temporary folder.";
$SourceVaultTheKGLocalRoot::usage = "$SourceVaultTheKGLocalRoot is the machine-local folder of the caches and projections of the KG (Automatic = thekg under the LocalState root). Tests set a temporary folder.";
SourceVaultTheKGId::usage = "SourceVaultTheKGId[ref] gives the Id (a canonical sv:// URI) in the KG of an existing reference: a canonical URI, a mail record id, an OOPS counter (integer), \"<GraphId>#<NodeId>\", src-..., wrk-..., or a seed <|\"Scheme\", \"Value\"|>. It gives Missing[\"NotIngested\"] when the form is known but nothing in the KG carries it, and Missing[\"Unrecognized\"] when the form is not known. It reads no file.";
SourceVaultTheKGEdgeKey::usage = "SourceVaultTheKGEdgeKey[type, members] gives the 16-digit key of a hyperedge. members is a list of Ids or of <|\"Id\", \"Role\", \"Pos\"|>. The key does not depend on the order of the list; roles are first aligned with the table of the type. Failure[\"TheKGBadType\" | \"TheKGBadRole\" | \"TheKGBadArgument\"] otherwise.";
SourceVaultTheKGRegisterAdapter::usage = "SourceVaultTheKGRegisterAdapter[name, spec] registers an adapter: spec has \"Stamp\" -> f[], \"Read\" -> f[ctx], and optionally \"Normalize\" -> f[ref], \"Resolve\" -> f[id, ref], \"Locate\" -> f[ref], \"Done\" -> f[], \"Kinds\", \"Home\" (a short lower-case name), \"Prefixes\", \"GroupTypes\", \"Cost\", \"Phase\". Only the owner, evaluating directly, can register one; the names of the built-in adapters are taken. A row has at least the privacy level of what the adapter read. A quick reading (\"Slow\" -> False) gives all the nodes, too: it may leave out (\"Reason\" -> \"SlowSkipped\") only the types of hyperedges that a slow one alone can make, and those of the last slow reading are kept. It gives <|\"Status\" -> \"OK\" | \"Refused\", ...|> or a Failure.";
SourceVaultTheKGAdapters::usage = "SourceVaultTheKGAdapters[] lists the adapters of the KG with the state of their last reading. It reads no store.";
SourceVaultTheKGBuild::usage = "SourceVaultTheKGBuild[opts] reads the stores through the adapters, folds the relation log and writes the projections of the tiers \"c\" and \"l\" (synchronous). Options: \"Adapters\" -> All (a list of names; None = only put the caches and the relation log together again), \"Slow\" -> False, \"Force\" -> False, \"AdapterOptions\" -> <||>, \"GiveUp\" -> False (True, the owner in person only: throw away the rows of the adapters that are not registered any more and cannot be trusted, and with them the privacy levels they gave; never a built-in one, which SourceVault.wl registers again; the result names them in \"GivenUp\"). \"Status\": \"OK\", \"Partial\" (an adapter was not read well, or \"Incomplete\" -> True: one has to be read again after a build that did not end), \"Busy\" (another build is running on this machine; nothing was changed), \"WriteFailed\" (a file could not be written: build again) or \"MemoryOnly\" (this process cannot write the local folder).";
SourceVaultTheKGStatus::usage = "SourceVaultTheKGStatus[] gives <|\"Built\", \"Incomplete\", \"Generation\", \"Tiers\", \"Unread\", \"Stale\", \"LogNewer\", \"Lexical\", \"LocalRoot\"|>. \"Incomplete\" -> True: a build is writing, or there is an adapter that is not trusted until it is read again; build again (with \"Adapters\" -> All), and one that cannot be read is in \"Unread\" (one that is not registered any more: \"GiveUp\"). \"Generation\" counts the builds. \"LogNewer\" -> True means that SourceVaultTheKGBuild[\"Adapters\" -> None] would show newer relations.";
SourceVaultTheKGProjection::usage = "SourceVaultTheKGProjection[tier] gives the projection of the tier \"c\" or \"l\" (ids, columns, incidence matrices), or Missing[\"NotBuilt\" | \"NotVisible\"]. A caller that is not the owner gets the tier \"c\".";
SourceVaultTheKGNode::usage = "SourceVaultTheKGNode[id, opts] gives the row of a node, or Missing[\"NotFound\"]. Options of all reading functions: \"Tier\" -> \"c\" (or \"l\"), \"MaxPL\" -> Automatic.";
SourceVaultTheKGNodes::usage = "SourceVaultTheKGNodes[opts] gives the rows of the nodes, newest first. Options: \"Kind\", \"Tag\" -> All, \"Limit\" -> Infinity, \"Tier\", \"MaxPL\".";
SourceVaultTheKGEdge::usage = "SourceVaultTheKGEdge[id, opts] gives the row of a hyperedge with its members (\"Label\" and \"Kind\" of each), or Missing[\"NotFound\"]. Options: \"MemberLimit\" -> 50, \"MemberOffset\" -> 0, \"Tier\", \"MaxPL\". \"Size\" is the number of all members.";
SourceVaultTheKGEdges::usage = "SourceVaultTheKGEdges[opts] gives the rows of the hyperedges, without those that were withdrawn. Options: \"Type\", \"Tag\", \"Layer\" -> All, \"Limit\" -> Infinity, \"Tier\", \"MaxPL\".";
SourceVaultTheKGIncident::usage = "SourceVaultTheKGIncident[id, opts] gives the hyperedges that have id as a member, with its \"Role\" and \"Dir\" (\"tail\", \"head\", \"none\") in each: citing and cited are read from the same hyperedge. Options as for SourceVaultTheKGEdges.";
SourceVaultTheKGMapRows::usage = "SourceVaultTheKGMapRows[opts] gives one row per set for the map: <|\"Class\", \"Type\", \"Id\", \"Label\", \"Count\", \"Recent\" (members of the last 30 days), \"T1\", \"PrivacyLevel\"|>. Options: \"Tier\", \"MaxPL\", \"Type\", \"Limit\".";
SourceVaultTheKGResolve::usage = "SourceVaultTheKGResolve[id, opts] gives <|\"Id\", \"Title\", \"PrivacyLevel\", \"Open\" -> <|\"Action\", \"Args\"|>|>: how the thing behind an Id is opened. It opens nothing. Options: \"Tier\", \"MaxPL\".";
SourceVaultTheKGLogEvents::usage = "SourceVaultTheKGLogEvents[opts] gives the events of the relation log in the order of time, without duplicates. Options: \"Tier\", \"MaxPL\", \"Limit\" (the newest).";
SourceVaultTheKGDecisions::usage = "SourceVaultTheKGDecisions[opts] gives the decisions of the owner on candidates, <|key -> <|\"Decision\", \"At\", \"AtUnix\", \"Type\", \"Members\", \"Reason\", \"PrivacyLevel\"|>|>. Options: \"Tier\", \"MaxPL\".";
SourceVaultTheKGAddEdge::usage = "SourceVaultTheKGAddEdge[type, members, opts] adds a hyperedge of the owner to the relation log. members: a list of Ids (of a directed type: the tail, then the head) or of <|\"Id\", \"Role\", \"Pos\"|>. Options: \"Label\", \"Tags\", \"T0\", \"T1\", \"EvidencePL\" -> 0. It gives <|\"Status\" -> \"Added\" | \"Exists\" | \"Refused\", \"Id\", \"Key\", \"NeedsRebuild\"|> or a Failure.";
SourceVaultTheKGAnnotate::usage = "SourceVaultTheKGAnnotate[edgeId, set] gives a hyperedge a label, tags or a summary: set has \"Label\", \"Tags\", \"TagsAdd\", \"TagsRemove\", \"Summary\", \"SummaryPL\", \"SummaryBasis\". A summary at or above 0.5 stays on this machine.";
SourceVaultTheKGRetract::usage = "SourceVaultTheKGRetract[edgeId, \"Reason\" -> None] withdraws a hyperedge that the owner added. Hyperedges derived from the stores cannot be withdrawn: Failure[\"TheKGNotRetractable\"].";
SourceVaultTheKGDecide::usage = "SourceVaultTheKGDecide[<|\"Type\", \"Members\", \"Basis\", \"Score\", \"Suggester\"|>, decision, \"Reason\" -> None] records the owner's decision on a candidate: \"Accept\" (it becomes a hyperedge of the owner), \"Reject\", \"Defer\", \"Hide\", or \"Clear\" (undo).";
SourceVaultTheKGSelfCheck::usage = "SourceVaultTheKGSelfCheck[] is the owner's check of the KG on this machine: counts per tier, the number of rows of the tier \"c\" at or above 0.5 (must be 0), lost hyperedges, unread adapters, seconds. It builds nothing and shows no content.";

Begin["`TheKGPrivate`"];

(* ================================================================
   Part 1. Pure functions
   ================================================================ *)

(* ---------------- settings and tables filled by part 2 ---------------- *)
If[! ValueQ[$SourceVaultTheKGRoot], $SourceVaultTheKGRoot = Automatic];
If[! ValueQ[$SourceVaultTheKGLocalRoot], $SourceVaultTheKGLocalRoot = Automatic];
(* tier -> <|alias -> Id|>, filled when a projection is read *)
If[! AssociationQ[$iTKGAliasTable], $iTKGAliasTable = <||>];
(* True (with Block) only while the core calls a function of an adapter. The built-in adapters read nothing without it. *)
If[! ValueQ[$iTKGInCore], $iTKGInCore = False];
(* the names registered by iTKGPutAdapter *)
If[! ListQ[$iTKGBuiltinAdapters], $iTKGBuiltinAdapters = {}];
(* name -> spec of an adapter (spec 8.1) *)
If[! AssociationQ[$iTKGAdapters], $iTKGAdapters = <||>];

(* ---------------- 1. small tools ---------------- *)
SetAttributes[iTKGDef, HoldFirst];
iTKGDef[f_] := Length[DownValues[f]] > 0;

iTKGFail[tag_String, msg_String, extra_Association : <||>] := Failure[tag, Join[<|"MessageTemplate" -> msg|>, extra]];

iTKGStr[s_String] := s;
iTKGStr[_] := "";
iTKGOneLine[""] := "";
iTKGOneLine[s_] := StringTrim[StringReplace[iTKGStr[s], RegularExpression["\\s+"] -> " "]];
iTKGCut[s_String, n_Integer] := If[StringLength[s] > n, StringTake[s, n], s];
iTKGStrings[{}] := {};
iTKGStrings[l_List] := DeleteDuplicates[Select[l, StringQ[#] && # =!= "" &]];
iTKGStrings[_] := {};

(* a privacy level that is not a number in 0..1 counts as 1 *)
iTKGPL[x_?NumericQ] := With[{v = Quiet[N[x]]}, If[Head[v] === Real && 0. <= v <= 1., v, 1.]];
iTKGPL[_] := 1.;

iTKGCeiling["c"] = 0.5;
iTKGCeiling["l"] = 0.95;

iTKGSha16[s_String] := StringTake[Hash[StringToByteArray[s, "UTF-8"], "SHA256", "HexString"], 16];
iTKGExprKey[x_] := StringTake[Hash[BinarySerialize[x], "SHA256", "HexString"], 16];

(* what looks like a place on a disk never goes into a Ref, a provenance or an alias *)
$iTKGPathLike = RegularExpression["(?:^|:)[A-Za-z]:[\\\\/]|\\\\|^/|^~/|\\$(?:onWork|offWork|packageDirectory|mathematicaDirectory|dropbox)/"];
iTKGPathLikeQ[s_String] := StringContainsQ[s, $iTKGPathLike];
$iTKGPrivateKeys = {"path", "file", "filename", "filepath", "folder", "directory", "dir", "mbox", "mailbox", "shardkey", "subject"};
iTKGCleanValue[s_String] := If[iTKGPathLikeQ[s], Nothing, s];
iTKGCleanValue[x : (_Integer | _Real | True | False)] := x;
iTKGCleanValue[l_List] := iTKGCleanValue /@ l;
iTKGCleanValue[a_Association] := iTKGCleanRef[a];
iTKGCleanValue[_] := Nothing;
iTKGCleanRef[a_Association] := If[a === <||>, a,
  KeySort[Association[KeyValueMap[Function[{k, v}, If[StringQ[k] && ! MemberQ[$iTKGPrivateKeys, ToLowerCase[k]],
    With[{c = {iTKGCleanValue[v]}}, If[c === {}, Nothing, k -> First[c]]], Nothing]], a]]]];
iTKGCleanRef[_] := <||>;

iTKGCleanAliases[{}] := {};
iTKGCleanAliases[l_List] := Select[iTKGStrings[l],
  If[StringStartsQ[#, "nbpath:"], StringMatchQ[#, RegularExpression["nbpath:[0-9a-f]{16}"]],
    StringContainsQ[#, ":"] && ! iTKGPathLikeQ[#]] &];
iTKGCleanAliases[_] := {};

(* ISO 8601 text -> AbsoluteTime (0. when it is not a date). With an offset it is moved to the local time zone. *)
iTKGDayNumber[y_, m_, d_] := Module[{a = Quotient[14 - m, 12], yy, mm},
  yy = y + 4800 - a; mm = m + 12 a - 3;
  d + Quotient[153 mm + 2, 5] + 365 yy + Quotient[yy, 4] - Quotient[yy, 100] + Quotient[yy, 400] - 32045 - 2415021];
$iTKGIso = RegularExpression["^(\\d{4})-(\\d{2})(?:-(\\d{2})(?:[T ](\\d{2}):(\\d{2})(?::(\\d{2})(?:\\.\\d+)?)?\\s*(Z|[+-]\\d{2}:?\\d{2})?)?)?$"];
iTKGOffset["Z"] = 0;
iTKGOffset[s_String] := If[StringTake[s, 1] === "-", -1, 1] (60 FromDigits[StringTake[s, {2, 3}]] + FromDigits[StringTake[s, -2]]);
iTKGTime[s_String] := Module[{c, n, t},
  If[s === "", Return[0.]];
  c = StringCases[s, $iTKGIso -> {"$1", "$2", "$3", "$4", "$5", "$6", "$7"}, 1];
  If[c === {}, Return[0.]];
  c = First[c];
  n = If[# === "", 0, FromDigits[#]] & /@ Take[c, 6];
  If[! (1 <= n[[2]] <= 12 && n[[3]] <= 31 && n[[4]] <= 24), Return[0.]];
  t = 86400 iTKGDayNumber[n[[1]], n[[2]], Max[1, n[[3]]]] + 3600 n[[4]] + 60 n[[5]] + n[[6]];
  If[c[[7]] =!= "", t += Round[3600 $TimeZone] - 60 iTKGOffset[c[[7]]]];
  N[t]];
iTKGTime[_] := 0.;
iTKGTimes[l_List] := With[{u = DeleteDuplicates[l]}, Lookup[AssociationThread[u, iTKGTime /@ u], l]];
iTKGDate[""] := "";
iTKGDate[s_String] := With[{t = StringTrim[s]}, If[StringMatchQ[t, $iTKGIso], t, ""]];
iTKGDate[d_DateObject] := With[{s = Quiet @ Check[DateString[d, "ISODateTime"], ""]}, If[StringQ[s], s, ""]];
iTKGDate[_] := "";

(* ---------------- 2. types and roles (spec 5.3; a closed vocabulary) ----------------
   "Roles": role -> Dir, in the order of display. "Default": the role of an Id given without a role (undirected types).
   "Symmetric": all roles become "member" before the Key is made. "Single": roles that occur at most once. *)
iTKGArrowType[layers_] := <|"Directed" -> True, "Roles" -> <|"from" -> "tail", "to" -> "head"|>, "Default" -> None, "Symmetric" -> False, "Single" -> {}, "Layers" -> layers|>;
iTKGSetType[roles_List, default_, single_, layers_] := <|"Directed" -> False, "Roles" -> Association[Thread[roles -> "none"]], "Default" -> default,
  "Symmetric" -> False, "Single" -> single, "Layers" -> layers|>;
iTKGSymmetricType[layers_] := <|"Directed" -> False, "Roles" -> <|"member" -> "none"|>, "Default" -> "member", "Symmetric" -> True, "Single" -> {}, "Layers" -> layers|>;
$iTKGTypeTable = Join[
  AssociationMap[iTKGArrowType[{"D", "O"}] &, {"Prerequisite", "Precedes", "Derives", "Motivates", "LeadsTo", "Contains", "Supports", "Explains"}],
  <|"Contrasts" -> iTKGSymmetricType[{"D", "O", "S"}],
    "RelatedTo" -> iTKGSymmetricType[{"D", "O", "S"}],
    "Cites" -> Join[iTKGArrowType[{"D", "O"}], <|"Roles" -> <|"citing" -> "tail", "cited" -> "head"|>|>],
    "Graph" -> iTKGSetType[{"root", "member"}, "member", {"root"}, {"D"}],
    "Subgraph" -> iTKGSetType[{"member"}, "member", {}, {"D"}],
    "Section" -> iTKGSetType[{"part"}, "part", {}, {"D"}],
    "Project" -> iTKGSetType[{"member"}, "member", {}, {"D"}],
    "Thread" -> iTKGSetType[{"first", "member"}, "member", {"first"}, {"D"}],
    "Series" -> iTKGSetType[{"member"}, "member", {}, {"D"}],
    "Business" -> iTKGSetType[{"member"}, "member", {}, {"D"}],
    "Topic" -> iTKGSetType[{"member"}, "member", {}, {"D"}],
    "SameConcept" -> iTKGSymmetricType[{"D", "O", "S"}],
    "DiscussedIn" -> Join[iTKGArrowType[{"O", "S"}], <|"Roles" -> <|"subject" -> "tail", "discussion" -> "head"|>|>],
    "Collection" -> iTKGSetType[{"member"}, "member", {}, {"O"}]|>];

(* role -> its place in the order of the type *)
$iTKGTypeTable = Map[Join[#, <|"Rank" -> AssociationThread[Keys[#["Roles"]], Range[Length[#["Roles"]]]]|>] &, $iTKGTypeTable];

$iTKGTypes = Keys[$iTKGTypeTable];
$iTKGRoleNames = DeleteDuplicates[Flatten[Keys[#["Roles"]] & /@ Values[$iTKGTypeTable]]];
$iTKGKinds = {"KGNode", "KGBackground", "Notebook", "ComputeNotebook", "PaperNotebook", "Deck", "Source", "EagleItem", "Mail", "OOPSMail"};
$iTKGLayers = {"D", "O", "S"};
$iTKGBases = {"Deterministic", "Owner", "Lexical", "Similarity", "LLM"};
$iTKGStatuses = {"Accepted", "Proposed", "Retracted", "Superseded"};

iTKGTypeQ[t_] := StringQ[t] && KeyExistsQ[$iTKGTypeTable, t];
iTKGTypeInfo[t_] := If[iTKGTypeQ[t], $iTKGTypeTable[t], iTKGBadType[t]];
iTKGBadType[t_] := iTKGFail["TheKGBadType", "The type of the hyperedge is not in the table of types.", <|"Type" -> If[StringQ[t], iTKGCut[t, 40], Head[t]], "Allowed" -> $iTKGTypes|>];
iTKGBadRole[t_, why_String] := iTKGFail["TheKGBadRole", "The roles of the members do not fit the type of the hyperedge.",
  <|"Type" -> t, "Reason" -> why, "Allowed" -> Keys[$iTKGTypeTable[t]["Roles"]]|>];
iTKGBadArg[why_String] := iTKGFail["TheKGBadArgument", "The argument does not have the expected form.", <|"Reason" -> why|>];

(* ---------------- 3. Ids (spec 6.1) ----------------
   SourceVault_mcp.wl owns the form of an sv:// URI; its functions are used when they are loaded. The formulas below are
   the same ones (iSVParseSv, SourceVaultBuildURI), restricted to the three name spaces of the KG. *)
$iTKGArity = <|"object" -> 1, "relation" -> 1, "group" -> 2|>;
(* an Id that is canonical already: unreserved characters, and escapes in upper case of the other characters (well-formed UTF-8) *)
$iTKGPlainId = With[{seg = "(?:[A-Za-z0-9._~-]|%(?:[01][0-9A-F]|2[0-9A-CF]|3[A-F]|[46]0|5[B-E]|7[B-DF]|[CD][0-9A-F]%[89AB][0-9A-F]|E[0-9A-F](?:%[89AB][0-9A-F]){2}|F[0-4](?:%[89AB][0-9A-F]){3}))+"},
  RegularExpression["sv://(?:(?:object|relation)/" <> seg <> "|group/" <> seg <> "/" <> seg <> ")"]];

iTKGOwnBuild[ns_String, segs_List] := "sv://" <> ns <> "/" <> StringRiffle[URLEncode /@ segs, "/"];
iTKGBuildId[ns_String, segs_List] := Module[{r},
  If[Lookup[$iTKGArity, ns, -1] =!= Length[segs] || ! AllTrue[segs, StringQ[#] && # =!= "" &], Return[Missing["Unrecognized"]]];
  r = Quiet[If[iTKGDef[SourceVault`SourceVaultBuildURI], SourceVault`SourceVaultBuildURI[ns, segs], iTKGOwnBuild[ns, segs]]];
  If[StringQ[r], r, Missing["Unrecognized"]]];

(* {name space, decoded segments} | Missing["Unrecognized"] *)
iTKGOwnParse[id_String] := Module[{parts, segs},
  parts = StringSplit[StringDrop[id, 5], "/"];
  If[parts === {}, Return[Missing["Unrecognized"]]];
  segs = Rest[parts];
  If[Lookup[$iTKGArity, First[parts], -1] =!= Length[segs] || MemberQ[segs, ""], Return[Missing["Unrecognized"]]];
  {First[parts], Quiet[URLDecode /@ segs]}];
iTKGParse[id_String] := Module[{p},
  If[! StringStartsQ[id, "sv://"], Return[Missing["Unrecognized"]]];
  If[! iTKGDef[SourceVault`SourceVaultParseURI], Return[iTKGOwnParse[id]]];
  p = Quiet[SourceVault`SourceVaultParseURI[id]];
  If[AssociationQ[p] && TrueQ[Lookup[p, "Valid", False]] && KeyExistsQ[$iTKGArity, Lookup[p, "Namespace", ""]],
    {p["Namespace"], p["Segments"]}, Missing["Unrecognized"]]];
iTKGParse[_] := Missing["Unrecognized"];

(* the canonical form of an Id of the KG *)
iTKGCanon[id_String] := If[StringMatchQ[id, $iTKGPlainId], id,
  With[{p = iTKGParse[id]}, If[ListQ[p], iTKGBuildId @@ p, Missing["Unrecognized"]]]];
iTKGCanon[_] := Missing["Unrecognized"];
(* the same for a list, quickly when every Id is canonical already *)
iTKGCanonList[ids_List] := If[VectorQ[ids, StringQ] && ! MemberQ[StringMatchQ[ids, $iTKGPlainId], False], ids, iTKGCanon /@ ids];

iTKGKeyQ[s_] := StringQ[s] && StringTrim[s] =!= "";
(* a graph id must not contain "#" (the key of a node is cut at the first one) *)
iTKGGraphIdQ[s_] := iTKGKeyQ[s] && ! StringContainsQ[s, "#"];
iTKGMatch[s_, re_String] := StringQ[s] && StringMatchQ[s, RegularExpression[re]];
iTKGDigits[n_Integer] := If[n >= 0, ToString[n], ""];
iTKGDigits[s_] := If[iTKGMatch[s, "\\d+"], s, ""];

(* one function per kind of object: iTKGMakeId[kind, parts...] -> Id | Missing["Unrecognized"] *)
iTKGObject[prefix_String, key_] := iTKGBuildId["object", {prefix <> "-" <> key}];
iTKGMakeId["KGNode", g_?iTKGGraphIdQ, n_?iTKGKeyQ] := iTKGObject["kgn", g <> "#" <> n];
iTKGMakeId["KGBackground", s_?iTKGKeyQ] := With[{k = StringReplace[s, StartOfString ~~ ("bg-" | "bg:") -> ""]},
  If[k === "", Missing["Unrecognized"], iTKGObject["kgb", k]]];
iTKGMakeId["Graph", g_?iTKGGraphIdQ] := iTKGBuildId["group", {"graph", g}];
iTKGMakeId["Subgraph", g_?iTKGGraphIdQ] := iTKGBuildId["group", {"subgraph", g}];
iTKGMakeId["Section", g_?iTKGGraphIdQ, p_?iTKGKeyQ] := iTKGBuildId["group", {"section", g <> "#" <> p}];
iTKGMakeId["NotebookById", i_?iTKGKeyQ] := If[iTKGPathLikeQ[i] || StringContainsQ[i, "/"], Missing["Unrecognized"], iTKGObject["nb", "i." <> i]];
iTKGMakeId["NotebookByPathHash", h_] := If[iTKGMatch[h, "[0-9a-f]{16}"], iTKGObject["nb", "p." <> h], Missing["Unrecognized"]];
(* "slp-..." as it is; "dir:<folder>" carries a folder name, so it is hashed *)
iTKGMakeId["Project", p_String] := Which[
  iTKGMatch[p, "slp-[0-9A-Za-z]+"], iTKGBuildId["group", {"project", p}],
  StringStartsQ[p, "dir:"] && StringLength[p] > 4, iTKGBuildId["group", {"project", "dir-" <> iTKGSha16[iTKGLowerKey[StringDrop[p, 4]]]}],
  True, Missing["Unrecognized"]];
iTKGMakeId["ComputeNotebook", i_] := If[iTKGMatch[i, "cnb-\\w+"], iTKGBuildId["object", {i}], Missing["Unrecognized"]];
iTKGMakeId["PaperNotebook", src_?iTKGKeyQ, lang_?iTKGKeyQ] := If[StringContainsQ[lang, "~"] || iTKGPathLikeQ[src], Missing["Unrecognized"], iTKGObject["pnb", src <> "~" <> lang]];
iTKGMakeId["Deck", i_?iTKGKeyQ] := iTKGObject["deck", i];
iTKGMakeId["Source", i_] := If[iTKGMatch[i, "src-\\S.*"], iTKGBuildId["object", {i}], Missing["Unrecognized"]];
iTKGMakeId["EagleItem", i_?iTKGKeyQ] := iTKGObject["eagle", i];
iTKGMakeId["Mail", i_] := If[iTKGMatch[i, "svmail-[0-9A-Za-z._-]+"], iTKGBuildId["object", {i}], Missing["Unrecognized"]];
iTKGMakeId["OOPSMail", n_] := With[{d = iTKGDigits[n]}, If[d === "", Missing["Unrecognized"], iTKGObject["oopsmail", d]]];
iTKGMakeId["MailThread", w_] := If[iTKGMatch[w, "wrk-[0-9A-Za-z._-]+"], iTKGBuildId["group", {"thread", w}], Missing["Unrecognized"]];
iTKGMakeId["Series", w_] := If[iTKGMatch[w, "ser-[0-9A-Za-z._-]+"], iTKGBuildId["group", {"series", w}], Missing["Unrecognized"]];
iTKGMakeId["Business", w_] := If[iTKGMatch[w, "biz-[0-9A-Za-z._-]+"], iTKGBuildId["group", {"business", w}], Missing["Unrecognized"]];
iTKGMakeId["Topic", ns_?iTKGKeyQ, i_] := With[{k = If[IntegerQ[i], ToString[i], i]},
  If[iTKGKeyQ[k] && ! StringContainsQ[ns, ":"], iTKGBuildId["group", {"topic", "oops:" <> ns <> ":" <> k}], Missing["Unrecognized"]]];
iTKGMakeId["OOPSThread", n_] := With[{d = iTKGDigits[n]}, If[d === "", Missing["Unrecognized"], iTKGBuildId["group", {"thread", "oops-" <> d}]]];
iTKGMakeId["Relation", k_] := If[iTKGMatch[k, "[0-9a-f]{16}"], iTKGBuildId["relation", {k}], Missing["Unrecognized"]];
iTKGMakeId[___] := Missing["Unrecognized"];

(* Id -> its parts: <|"Id", "Namespace", "Prefix" | "GroupType", "Key", "Kind" (or "Type"), ...|> | Missing["Unrecognized"].
   The prefix of an object ends at the first "-", the graph id of kgn- and section at the first "#". *)
$iTKGPrefixKind = <|"kgn" -> "KGNode", "kgb" -> "KGBackground", "nb" -> "Notebook", "cnb" -> "ComputeNotebook", "pnb" -> "PaperNotebook",
  "deck" -> "Deck", "src" -> "Source", "eagle" -> "EagleItem", "svmail" -> "Mail", "oopsmail" -> "OOPSMail"|>;
$iTKGGroupTypeName = <|"graph" -> "Graph", "subgraph" -> "Subgraph", "section" -> "Section", "project" -> "Project", "thread" -> "Thread",
  "series" -> "Series", "business" -> "Business", "topic" -> "Topic"|>;
iTKGCut2[s_String, sep_String] := With[{p = StringPosition[s, sep, 1]},
  If[p === {}, {s, ""}, {StringTake[s, p[[1, 1]] - 1], StringDrop[s, p[[1, 2]]]}]];
iTKGSplitId[id_] := Module[{p = iTKGParse[id], ns, segs, base, a, b, more},
  If[! ListQ[p], Return[Missing["Unrecognized"]]];
  {ns, segs} = p;
  base = <|"Id" -> iTKGBuildId[ns, segs], "Namespace" -> ns|>;
  Which[
    ns === "relation", Join[base, <|"Key" -> First[segs]|>],
    ns === "object",
      {a, b} = iTKGCut2[First[segs], "-"];
      more = Switch[a,
        "kgn", AssociationThread[{"GraphId", "NodeId"}, iTKGCut2[b, "#"]],
        "nb", Which[StringStartsQ[b, "i."], <|"NotebookId" -> StringDrop[b, 2]|>, StringStartsQ[b, "p."], <|"PathHash" -> StringDrop[b, 2]|>, True, <||>],
        "pnb", With[{q = StringPosition[b, "~"]}, If[q === {}, <|"SourceId" -> b, "Language" -> ""|>,
          <|"SourceId" -> StringTake[b, q[[-1, 1]] - 1], "Language" -> StringDrop[b, q[[-1, 1]]]|>]],
        "src", <|"SourceId" -> First[segs]|>,
        "svmail", <|"RecordId" -> First[segs]|>,
        "cnb", <|"ComputeId" -> First[segs]|>,
        "oopsmail", <|"Counter" -> If[iTKGDigits[b] === "", Missing["Unrecognized"], FromDigits[b]]|>,
        _, <||>];
      Join[base, <|"Prefix" -> a, "Key" -> b, "Kind" -> Lookup[$iTKGPrefixKind, a, Missing["Unknown"]]|>, more],
    True,
      {a, b} = segs;
      more = Switch[a,
        "graph" | "subgraph", <|"GraphId" -> b|>,
        "section", AssociationThread[{"GraphId", "PartId"}, iTKGCut2[b, "#"]],
        "topic", With[{q = StringSplit[b, ":", 3]}, If[Length[q] === 3, <|"Topic" -> Rest[q]|>, <||>]],
        "thread", If[StringStartsQ[b, "oops-"], <|"Counter" -> If[iTKGDigits[StringDrop[b, 5]] === "", Missing["Unrecognized"], FromDigits[StringDrop[b, 5]]]|>, <|"WorkId" -> b|>],
        _, <||>];
      Join[base, <|"GroupType" -> a, "Key" -> b, "Type" -> Lookup[$iTKGGroupTypeName, a, Missing["Unknown"]]|>, more]]];

(* ---------------- 4. members and Key (spec 5.4) ---------------- *)
iTKGIntText[0] := "0";
iTKGIntText[n_] := ToString[n];
(* The text whose SHA256 is the key (spec 5.4): the type, then one line per member, sorted. *)
iTKGKeyText[type_, members_] := StringJoin[type, "\n", Riffle[Sort[
  StringJoin[Lookup[#, "Role", "member"], "\t", Lookup[#, "Dir", "none"], "\t", iTKGIntText[Lookup[#, "Pos", 0]], "\t", #["Id"]] & /@ members], "\n"]];
(* One SHA256 by Hash costs 0.2 to 0.5 ms in 15.0 whatever the length, and the same row is keyed when it is shaped and again
   for each tier. So the keys of short texts are kept in memory (text -> key; emptied when it grows), and those of many rows are
   computed together (iTKGKeysOfTexts). *)
$iTKGKeyMemo = <||>;
iTKGRemember[t_String, k_String] := (If[StringLength[t] <= 1000, If[Length[$iTKGKeyMemo] >= 200000, $iTKGKeyMemo = <||>]; $iTKGKeyMemo[t] = k]; k);
iTKGKeyOfText[t_String] := With[{k = Lookup[$iTKGKeyMemo, t, None]}, If[k === None, iTKGRemember[t, iTKGSha16[t]], k]];
iTKGEdgeKey[type_, members_] := iTKGKeyOfText[iTKGKeyText[type, members]];

(* SHA256 (FIPS 180-4) of many byte lists that fill the same number of 64-byte blocks, one array operation for all of them.
   -> the first 16 hexadecimal digits of each *)
$iTKGShaK = Table[Floor[2^32 FractionalPart[Prime[i]^(1/3)]], {i, 64}];
$iTKGShaH = Table[Floor[2^32 FractionalPart[Sqrt[Prime[i]]]], {i, 8}];
$iTKGMask = 2^32 - 1;
iTKGRotr[x_, n_] := BitOr[BitShiftRight[x, n], BitAnd[x 2^(32 - n), $iTKGMask]];
iTKGShaMany[bytes_List, blocks_Integer] := Module[{n = Length[bytes], m, w, h, a, b, c, d, e, f, g, hh, t1, t2, s0, s1},
  m = iTKGPacked[Map[Join[#, {128}, ConstantArray[0, 64 blocks - 9 - Length[#]], IntegerDigits[8 Length[#], 256, 8]] &, bytes]];
  m = Transpose[ArrayReshape[m, {n, 16 blocks, 4}].{16777216, 65536, 256, 1}];
  h = ConstantArray[#, n] & /@ $iTKGShaH;
  Do[
    w = ConstantArray[0, {64, n}];
    w[[1 ;; 16]] = m[[16 (q - 1) + 1 ;; 16 q]];
    Do[s0 = w[[i - 15]]; s1 = w[[i - 2]];
      s0 = BitXor[iTKGRotr[s0, 7], iTKGRotr[s0, 18], BitShiftRight[s0, 3]];
      s1 = BitXor[iTKGRotr[s1, 17], iTKGRotr[s1, 19], BitShiftRight[s1, 10]];
      w[[i]] = BitAnd[w[[i - 16]] + s0 + w[[i - 7]] + s1, $iTKGMask], {i, 17, 64}];
    {a, b, c, d, e, f, g, hh} = h;
    Do[
      t1 = hh + BitXor[iTKGRotr[e, 6], iTKGRotr[e, 11], iTKGRotr[e, 25]] + BitXor[g, BitAnd[e, BitXor[f, g]]] + $iTKGShaK[[i]] + w[[i]];
      t2 = BitXor[iTKGRotr[a, 2], iTKGRotr[a, 13], iTKGRotr[a, 22]] + BitOr[BitAnd[a, b], BitAnd[c, BitOr[a, b]]];
      hh = g; g = f; f = e; e = BitAnd[d + t1, $iTKGMask]; d = c; c = b; b = a; a = BitAnd[t1 + t2, $iTKGMask], {i, 64}];
    h = BitAnd[h + {a, b, c, d, e, f, g, hh}, $iTKGMask], {q, blocks}];
  MapThread[StringJoin, {IntegerString[h[[1]], 16, 8], IntegerString[h[[2]], 16, 8]}]];

(* texts -> keys. Texts of up to 8 blocks go together when there are many of them; one of each group is compared with Hash,
   and the whole group is left to Hash should they ever differ. *)
iTKGKeysOfTexts[texts_List] := Module[{todo, bytes, groups},
  todo = Select[DeleteDuplicates[texts], ! KeyExistsQ[$iTKGKeyMemo, #] &];
  If[Length[todo] >= 200,
    bytes = ToCharacterCode[#, "UTF-8"] & /@ todo;
    groups = GroupBy[Transpose[{Ceiling[(Length /@ bytes + 9)/64], todo, bytes}], First -> Rest];
    KeyValueMap[Function[{blocks, g}, If[blocks <= 8 && Length[g] >= 100,
      With[{keys = iTKGShaMany[g[[All, 2]], blocks]}, If[Last[keys] === iTKGSha16[g[[-1, 1]]], MapThread[iTKGRemember, {g[[All, 1]], keys}]]]]], groups]];
  iTKGKeyOfText /@ texts];

iTKGFlow[1.] := 1.;
iTKGFlow[x_?NumericQ] := With[{v = Quiet[N[x]]}, If[Head[v] === Real, Max[v, 1.*^-6], 1.]];
iTKGFlow[_] := 1.;

(* members as given -> the full rows, in the order {role, Pos, Id} | Failure. An undirected hyperedge has each member once. *)
iTKGMembers[type_, members_] := Module[{info, roles, names, ms, ids, rs, n},
  info = iTKGTypeInfo[type];
  If[! AssociationQ[info], Return[info]];
  If[! ListQ[members] || members === {}, Return[iTKGBadArg["Members"]]];
  roles = info["Roles"]; names = Keys[roles];
  ms = If[info["Directed"] && Length[members] === 2 && AllTrue[members, StringQ],
    MapThread[<|"Id" -> #1, "Role" -> #2|> &, {members, names}],
    Replace[members, s_String :> <|"Id" -> s|>, {1}]];
  If[! AllTrue[ms, AssociationQ], Return[iTKGBadArg["Members"]]];
  ids = iTKGCanonList[Lookup[ms, "Id", None]];
  If[! VectorQ[ids, StringQ], Return[iTKGBadArg["MemberId"]]];
  rs = Lookup[ms, "Role", Automatic];
  If[! info["Directed"], rs = Replace[rs, Automatic -> info["Default"], {1}]];
  If[info["Symmetric"], rs = Replace[rs, "from" | "to" -> "member", {1}]];
  If[! AllTrue[rs, MemberQ[names, #] &], Return[iTKGBadRole[type, "UnknownRole"]]];
  If[AnyTrue[info["Single"], Count[rs, #] > 1 &], Return[iTKGBadRole[type, "RoleOnlyOnce"]]];
  If[info["Directed"] && ! AllTrue[names, MemberQ[rs, #] &], Return[iTKGBadRole[type, "MissingRole"]]];
  ms = Sort[Transpose[{Lookup[info["Rank"], rs],
      If[info["Symmetric"], ConstantArray[0, Length[ms]], Replace[Lookup[ms, "Pos", 0], Except[_Integer] -> 0, {1}]], ids, rs,
      iTKGFlow /@ Lookup[ms, "Up", 1.], iTKGFlow /@ Lookup[ms, "Down", 1.]}]];
  If[! DuplicateFreeQ[ids], ms = If[info["Directed"], DeleteDuplicatesBy[ms, #[[{1, 2, 3}]] &], DeleteDuplicatesBy[ms, #[[3]] &]]];
  n = Length[DeleteDuplicates[ids]];
  (* a relation needs two different ends, and nothing is both the tail and the head of the same relation *)
  If[(info["Directed"] || info["Symmetric"]) && n < 2, Return[iTKGBadArg["TwoMembersNeeded"]]];
  If[info["Directed"] && n < Length[ms] && IntersectingQ[Select[ms, #[[1]] === 1 &][[All, 3]], Select[ms, #[[1]] === 2 &][[All, 3]]], Return[iTKGBadArg["SameTailAndHead"]]];
  <|"Id" -> #[[3]], "Role" -> #[[4]], "Dir" -> roles[#[[4]]], "Pos" -> #[[2]], "Up" -> #[[5]], "Down" -> #[[6]]|> & /@ ms];

SourceVaultTheKGEdgeKey[type_, members_] := With[{ms = iTKGMembers[type, members]}, If[ListQ[ms], iTKGEdgeKey[type, ms], ms]];
SourceVaultTheKGEdgeKey[___] := iTKGBadArg["type, members"];

(* ---------------- 5. the identity of a notebook (spec 6.3) ----------------
   path key = <root name>/<relative path in lower case>. Only its hash leaves these functions. *)
$iTKGRootNames = {"$onWork", "$offWork", "$packageDirectory"};
iTKGDefaultRoots[] := Select[AssociationMap[Function[n, If[NameQ["Global`" <> n], Quiet[ToExpression["Global`" <> n]], None]], $iTKGRootNames], StringQ[#] && # =!= "" &];
iTKGSlash[p_String] := StringReplace[p, "\\" -> "/"];
iTKGAbsoluteQ[p_] := StringQ[p] && StringMatchQ[p, RegularExpression["(?s)(?:[A-Za-z]:[\\\\/]|[\\\\/]).+"]];
iTKGLowerKey[key_String] := Module[{a = iTKGCut2[iTKGSlash[key], "/"]}, First[a] <> "/" <> ToLowerCase[Last[a]]];
iTKGPathKey[path_, roots_ : Automatic] := Module[{abs, hits},
  If[! iTKGAbsoluteQ[path], Return[Missing["NotAbsolute"]]];
  abs = iTKGSlash[ExpandFileName[path]];
  hits = KeyValueMap[Function[{name, dir}, With[{d = StringReplace[iTKGSlash[ExpandFileName[dir]], "/" .. ~~ EndOfString -> ""] <> "/"},
      If[StringStartsQ[abs, d, IgnoreCase -> True] && StringLength[abs] > StringLength[d], {StringLength[d], name <> "/" <> ToLowerCase[StringDrop[abs, StringLength[d]]]}, Nothing]]],
    If[AssociationQ[roots], Select[roots, StringQ[#] && # =!= "" &], iTKGDefaultRoots[]]];
  If[hits === {}, Missing["OutsideRoot"], Last[Last[SortBy[hits, First]]]]];
(* absolute path -> 16 digits | Missing["NotAbsolute" | "OutsideRoot"] *)
iTKGPathHash[path_, roots_ : Automatic] := With[{k = iTKGPathKey[path, roots]}, If[StringQ[k], iTKGSha16[k], k]];
(* a key that a store already keeps as "$onWork/Folder/Name.nb" -> 16 digits *)
iTKGPathKeyHash[key_String] := If[StringMatchQ[iTKGSlash[key], RegularExpression["(?s)[^/]+/.+"]], iTKGSha16[iTKGLowerKey[key]], Missing["OutsideRoot"]];
iTKGPathKeyHash[_] := Missing["OutsideRoot"];

(* ---------------- 6. references -> Id (spec 6.2) ----------------
   The only place where a reference of another store is turned into an Id. The table is tried from the top. *)

(* The tiers whose alias table the caller may look into, best first. Part 2 defines iTKGDirectQ[] (the owner evaluates
   directly) and may replace this rule; until then only the lower tier is looked at. *)
iTKGAliasTiers[] := If[iTKGDef[iTKGDirectQ] && TrueQ[iTKGDirectQ[]], {"l", "c"}, {"c"}];
iTKGAlias[alias_String, tiers_List] := With[{t = SelectFirst[tiers, AssociationQ[Lookup[$iTKGAliasTable, #, None]] &, None]},
  If[t === None, Missing["NotIngested"], Lookup[$iTKGAliasTable[t], alias, Missing["NotIngested"]]]];

(* reference -> Id | {"Alias", alias} | Missing["Unrecognized"]: no table is looked at here *)
iTKGReadRef[n_Integer] := iTKGMakeId["OOPSMail", n];
iTKGReadRef[s_String] := Module[{r},
  Which[
    StringMatchQ[s, RegularExpression["(?s)sv://(?:object|group|relation)/.*"]], iTKGCanon[s],
    StringStartsQ[s, "sv://record/svmail-"], iTKGMakeId["Mail", StringDrop[s, 12]],
    StringStartsQ[s, "sv://mail/svmail-"], iTKGMakeId["Mail", StringDrop[s, 10]],
    StringStartsQ[s, "svmail-"], iTKGMakeId["Mail", s],
    StringStartsQ[s, "sv://mail/"], iTKGMakeId["OOPSMail", StringDrop[s, 10]],
    StringStartsQ[s, "svmailsession:"],
      r = StringCases[s, RegularExpression["^svmailsession:(\\d+)-\\d+$"] -> "$1"];
      If[r === {}, Missing["Unrecognized"], iTKGMakeId["OOPSThread", First[r]]],
    StringStartsQ[s, "svtopic:"],
      r = StringCases[s, RegularExpression["(?s)^svtopic:oops:([^:]+):(.+)$"] -> {"$1", "$2"}];
      If[r === {}, Missing["Unrecognized"], iTKGMakeId["Topic", Sequence @@ First[r]]],
    StringStartsQ[s, "sv://kg/"], iTKGMakeId["Graph", StringDrop[s, 8]],
    StringStartsQ[s, "sv://computenb/"], iTKGMakeId["ComputeNotebook", StringDrop[s, 15]],
    StringStartsQ[s, "sv://slidetalk/"], With[{k = StringDrop[s, 15]}, If[StringContainsQ[k, "/"], Missing["Unrecognized"], iTKGMakeId["Deck", k]]],
    StringStartsQ[s, "eagle:"], iTKGMakeId["EagleItem", StringDrop[s, 6]],
    (* any other URI or file: only an alias can know it *)
    StringContainsQ[s, "://"] || iTKGPathLikeQ[s], Missing["Unrecognized"],
    StringContainsQ[s, "#"], iTKGMakeId["KGNode", Sequence @@ iTKGCut2[s, "#"]],
    StringStartsQ[s, "bg-" | "bg:"], iTKGMakeId["KGBackground", s],
    StringStartsQ[s, "cnb-"], iTKGMakeId["ComputeNotebook", s],
    StringStartsQ[s, "src-"], iTKGMakeId["Source", s],
    StringStartsQ[s, "wrk-"], iTKGMakeId["MailThread", s],
    StringStartsQ[s, "ser-"], iTKGMakeId["Series", s],
    StringStartsQ[s, "biz-"], iTKGMakeId["Business", s],
    iTKGMatch[s, "nb-src-\\S+"], {"Alias", "nbref:" <> s},
    iTKGMatch[s, "sln-\\S+"], {"Alias", "nbid:" <> s},
    True, Missing["Unrecognized"]]];
iTKGReadRef[a_Association] := Module[{v},
  Which[
    KeyExistsQ[a, "Scheme"], v = Lookup[a, "Value", None]; iTKGReadScheme[a["Scheme"], v],
    KeyExistsQ[a, "Graph"] && KeyExistsQ[a, "Id"], iTKGMakeId["KGNode", a["Graph"], a["Id"]],
    iTKGKeyQ[Lookup[a, "NotebookUUID", None]], {"Alias", "nbuuid:" <> a["NotebookUUID"]},
    iTKGKeyQ[Lookup[a, "FileDigest", None]], {"Alias", "nbdigest:" <> a["FileDigest"]},
    True, Missing["Unrecognized"]]];
iTKGReadRef[_] := Missing["Unrecognized"];

(* seeds of an observed window (spec 15.1). A subject or a label alone is never guessed at. *)
iTKGReadScheme["Path", p_] := If[! iTKGAbsoluteQ[p], Missing["Unrecognized"],
  With[{h = iTKGPathHash[p]}, If[StringQ[h], {"Alias", "nbpath:" <> h}, Missing["NotIngested"]]]];
iTKGReadScheme["GraphId", g_] := iTKGMakeId["Graph", g];
iTKGReadScheme["KGNode", {g_, n_}] := iTKGMakeId["KGNode", g, n];
iTKGReadScheme["MailRecordId", r_] := iTKGMakeId["Mail", r];
iTKGReadScheme["OOPSCounter", n_] := iTKGMakeId["OOPSMail", n];
iTKGReadScheme["OOPSSession", s_] := If[iTKGMatch[s, "svmailsession:.*"], iTKGReadRef[s], iTKGMakeId["OOPSThread", s]];
iTKGReadScheme["MailThread", w_] := iTKGMakeId["MailThread", w];
iTKGReadScheme["Topic", t_] := If[iTKGMatch[t, "oops:[^:]+:.+"], iTKGReadRef["svtopic:" <> t], Missing["Unrecognized"]];
iTKGReadScheme[___] := Missing["Unrecognized"];

iTKGAskAdapters[ref_] := Module[{hit = Missing["None"], f, r},
  Do[f = If[AssociationQ[a], Lookup[a, "Normalize", None], None];
    If[f =!= None,
      r = iTKGCanon[Quiet @ Check[Block[{$iTKGInCore = True}, f[ref]], None]];
      If[StringQ[r], hit = r; Break[]]], {a, Values[$iTKGAdapters]}];
  hit];

(* what an adapter names is given only when it is in the projection of the caller's tier (the one in memory): an Id made from a
   private reference must not tell that the thing exists *)
iTKGThereQ[id_, tiers_] := AnyTrue[tiers, With[{h = Lookup[$iTKGProj, #, None]}, ListQ[h] && KeyExistsQ[Last[h]["Ix"], id]] &];
iTKGIdIn[ref_, tiers_List] := Module[{r = iTKGReadRef[ref], a},
  (* an Id that was merged into another one of the tier is followed through the alias table *)
  If[StringQ[r], Return[Replace[iTKGAlias[r, tiers], _Missing -> r]]];
  If[MatchQ[r, {"Alias", _String}], r = iTKGAlias[Last[r], tiers],
    If[r === Missing["Unrecognized"] && StringQ[ref], With[{q = iTKGAlias[ref, tiers]}, If[StringQ[q], r = q]]]];
  If[StringQ[r], Return[r]];
  a = iTKGAskAdapters[ref];
  If[StringQ[a], a = Replace[iTKGAlias[a, tiers], _Missing -> a]];
  If[StringQ[a] && iTKGThereQ[a, tiers], a, r]];

SourceVaultTheKGId[ref_] := iTKGIdIn[ref, iTKGAliasTiers[]];
SourceVaultTheKGId[___] := iTKGBadArg["one reference"];

(* ---------------- 7. shaping of rows (spec 5.1, 5.2) ---------------- *)
iTKGNodeRow[r_Association] := Module[{id = iTKGCanon[Lookup[r, "Id", None]], kind = Lookup[r, "Kind", None]},
  Which[
    ! StringQ[id], iTKGBadArg["Id"],
    ! MemberQ[$iTKGKinds, kind], iTKGBadArg["Kind"],
    True,
    <|"Id" -> id, "Kind" -> kind, "Home" -> iTKGStr[Lookup[r, "Home", ""]], "Label" -> iTKGOneLine[Lookup[r, "Label", ""]],
      "Text" -> iTKGCut[iTKGStr[Lookup[r, "Text", ""]], 400], "Surface" -> Take[iTKGStrings[Lookup[r, "Surface", {}]], UpTo[30]],
      "Date" -> iTKGDate[Lookup[r, "Date", ""]], "PrivacyLevel" -> iTKGPL[Lookup[r, "PrivacyLevel", 1.]],
      "Tags" -> iTKGStrings[Lookup[r, "Tags", {}]], "Adapter" -> iTKGStr[Lookup[r, "Adapter", ""]],
      "Ref" -> iTKGCleanRef[Lookup[r, "Ref", <||>]], "Aliases" -> iTKGCleanAliases[Lookup[r, "Aliases", {}]]|>]];
iTKGNodeRow[_] := iTKGBadArg["Row"];

$iTKGLayerBasis = <|"D" -> {"Deterministic"}, "O" -> {"Owner"}, "S" -> {"Similarity", "Lexical", "LLM"}|>;
(* A row that does not say its layer is a candidate (S), unless its basis says otherwise. An S row is never "Accepted" and
   never weighs more than 0.3 (spec 7). *)
iTKGEdgeRow[r_Association] := With[{ms = iTKGMembers[Lookup[r, "Type", None], Lookup[r, "Members", {}]]},
  If[ListQ[ms], iTKGEdgeRowWith[r, ms, iTKGEdgeKey[r["Type"], ms]], ms]];
iTKGEdgeRow[_] := iTKGBadArg["Row"];
(* the same for a list of rows; use this one for many rows *)
iTKGEdgeRows[rows_List] := Module[{ms, ok, keys},
  ms = Map[If[AssociationQ[#], iTKGMembers[Lookup[#, "Type", None], Lookup[#, "Members", {}]], iTKGBadArg["Row"]] &, rows];
  ok = ListQ /@ ms;
  iTKGKeysOfTexts[MapThread[iTKGKeyText[#1["Type"], #2] &, {Pick[rows, ok], Pick[ms, ok]}]];
  MapThread[If[#3, iTKGEdgeRowWith[#1, #2, iTKGEdgeKey[#1["Type"], #2]], #2] &, {rows, ms, ok}]];
iTKGEdgeRowWith[r_, ms_, key_] := Module[{type = r["Type"], id, basis, layer, status, weight, pl, prov, summary},
  basis = Lookup[r, "Basis", Automatic];
  layer = Lookup[r, "Layer", Switch[basis, "Deterministic", "D", "Owner", "O", _, "S"]];
  If[! MemberQ[$iTKGLayers, layer], Return[iTKGBadArg["Layer"]]];
  If[basis === Automatic, basis = First[$iTKGLayerBasis[layer]]];
  If[! MemberQ[$iTKGLayerBasis[layer], basis], Return[iTKGBadArg["Basis"]]];
  status = Lookup[r, "Status", If[layer === "S", "Proposed", "Accepted"]];
  If[! MemberQ[$iTKGStatuses, status], Return[iTKGBadArg["Status"]]];
  weight = Lookup[r, "Weight", 1.];
  weight = If[NumericQ[weight] && Head[N[weight]] === Real && N[weight] >= 0., N[weight], 1.];
  If[layer === "S", weight = Min[weight, 0.3]; If[status === "Accepted", status = "Proposed"]];
  id = Lookup[r, "Id", Automatic];
  id = If[id === Automatic, "sv://relation/" <> key, iTKGCanon[id]];
  If[! StringQ[id], Return[iTKGBadArg["Id"]]];
  prov = iTKGCleanRef[Lookup[r, "Provenance", <||>]];
  pl = iTKGPL[Lookup[r, "PrivacyLevel", 1.]];
  If[KeyExistsQ[prov, "EvidencePL"], pl = Max[pl, iTKGPL[prov["EvidencePL"]]]];
  summary = iTKGStr[Lookup[r, "Summary", ""]];
  <|"Id" -> id, "Type" -> type, "Directed" -> $iTKGTypeTable[type]["Directed"], "Label" -> iTKGCut[iTKGOneLine[Lookup[r, "Label", ""]], 80],
    "Summary" -> summary, "Tags" -> Take[DeleteDuplicates[iTKGCut[#, 40] & /@ iTKGStrings[Lookup[r, "Tags", {}]]], UpTo[20]],
    "T0" -> iTKGDate[Lookup[r, "T0", ""]], "T1" -> iTKGDate[Lookup[r, "T1", ""]], "Weight" -> weight,
    "Layer" -> layer, "Basis" -> basis, "Status" -> status, "Provenance" -> prov, "PrivacyLevel" -> pl,
    "SummaryPL" -> If[KeyExistsQ[r, "SummaryPL"], Max[pl, iTKGPL[r["SummaryPL"]]], pl], "Key" -> key, "Members" -> ms,
    "Surface" -> Take[iTKGStrings[Lookup[r, "Surface", {}]], UpTo[30]], "Aliases" -> iTKGCleanAliases[Lookup[r, "Aliases", {}]]|>];

(* ---------------- 8. assembly (spec 10.1, 10.3, 10.4) ----------------
   iTKGResolveRows: rows -> the rows of one tier with their final Ids and privacy levels.
   iTKGPack: those rows -> the projection. iTKGAssemble = both. No function here touches a file. *)

(* order of preference for rows that describe the same thing *)
iTKGAdapterRank[a_] := If[a === "slideproject", 0, 1];
iTKGNodeOrder[r_] := {iTKGAdapterRank[r["Adapter"]], r["Adapter"], r["PrivacyLevel"], iTKGExprKey[r]};
iTKGFirstText[l_List] := SelectFirst[l, # =!= "" &, ""];
iTKGMergeNodes[id_, {r_}] := If[r["Id"] === id, r, Join[r, <|"Id" -> id|>]];
iTKGMergeNodes[id_, rows0_List] := Module[{rows = SortBy[rows0, iTKGNodeOrder]},
  Join[First[rows], <|"Id" -> id, "Label" -> iTKGFirstText[#["Label"] & /@ rows], "Text" -> iTKGFirstText[#["Text"] & /@ rows],
    "Surface" -> Take[DeleteDuplicates[Flatten[#["Surface"] & /@ rows]], UpTo[30]], "Date" -> iTKGFirstText[#["Date"] & /@ rows],
    "PrivacyLevel" -> Max[#["PrivacyLevel"] & /@ rows], "Tags" -> DeleteDuplicates[Flatten[#["Tags"] & /@ rows]],
    "Ref" -> KeySort[Join @@ Reverse[#["Ref"] & /@ rows]], "Aliases" -> DeleteDuplicates[Flatten[#["Aliases"] & /@ rows]]|>]];

iTKGAliasPart[r_, prefix_String] := Sort[StringDrop[#, StringLength[prefix]] & /@ Select[r["Aliases"], StringStartsQ[#, prefix] &]];

(* Files (path hashes) -> Ids. files: <|hash -> {NotebookId..}|>; claimed: the NotebookIds that a lower tier already used.
   nb-i.<NotebookId> when exactly one file has that NotebookId, else nb-p.<hash>. *)
iTKGNameFiles[files_Association, claimed_List] := Module[{one, count},
  one = Map[If[Length[#] === 1, First[#], None] &, files];
  count = Counts[Flatten[Values[files]]];
  <|"Ids" -> Association[KeyValueMap[Function[{h, i}, h -> If[i =!= None && count[i] === 1 && ! MemberQ[claimed, i],
      Replace[iTKGMakeId["NotebookById", i], _Missing :> iTKGMakeId["NotebookByPathHash", h]], iTKGMakeId["NotebookByPathHash", h]]], one]],
    "Duplicates" -> Sort[Keys[Select[files, AnyTrue[#, count[#] > 1 || MemberQ[claimed, #] &] &]]]|>];

iTKGWarn[name_String, ids_List] := <|"Warning" -> name, "Ids" -> Sort[DeleteDuplicates[ids]]|>;

(* what a row tells of: a notebook is its file. One thing has one level, the highest of all the rows that tell of it. *)
iTKGThing[r_] := With[{h = If[r["Kind"] === "Notebook", First[iTKGAliasPart[r, "nbpath:"], None], None]}, If[h === None, r["Id"], iTKGMakeId["NotebookByPathHash", h]]];
iTKGThingPL[rows_List] := GroupBy[rows, iTKGThing -> (#["PrivacyLevel"] &), Max];

(* rows (shaped) -> {nodes with final Ids sorted by Id, <|old Id -> final Id|>, warnings} *)
iTKGResolveNodes[rows_List] := Module[{hash, nbQ, low, high, level, filesOf, a, b, names, final, moves, finals, groups, warns = {}},
  hash = Map[If[#["Kind"] === "Notebook", First[iTKGAliasPart[#, "nbpath:"], None], None] &, rows];
  nbQ = Map[# =!= None &, hash];
  filesOf[sel_] := With[{p = Pick[Transpose[{hash, rows}], sel]},
    If[p === {}, <||>, KeySort[GroupBy[p, First -> (iTKGAliasPart[Last[#], "nbid:"] &), Union @@ # &]]]];
  names = <||>;
  If[MemberQ[nbQ, True],
    (* a file that is visible in the lower tier is named from the rows of the lower tier alone: its Id is the same in both tiers *)
    level = iTKGThingPL[Pick[rows, nbQ]];
    low = MapThread[#1 && level[iTKGThing[#2]] < iTKGCeiling["c"] &, {nbQ, rows}];
    a = filesOf[low];
    high = MapThread[#1 && ! KeyExistsQ[a, #2] &, {nbQ, hash}];
    b = iTKGNameFiles[filesOf[high], Union @@ Values[a]];
    a = iTKGNameFiles[a, {}];
    names = Join[a["Ids"], b["Ids"]];
    With[{d = Join[a["Duplicates"], b["Duplicates"]]}, If[d =!= {}, AppendTo[warns, iTKGWarn["DuplicateNotebookId", Lookup[names, d]]]]]];
  final = MapThread[If[#1 === None, #2["Id"], names[#1]] &, {hash, rows}];
  (* old Id -> final Id, only where that is one Id *)
  finals = AssociationThread[final, True];
  moves = Join[MapThread[#1["Id"] -> #2 &, {rows, final}], KeyValueMap[iTKGMakeId["NotebookByPathHash", #1] -> #2 &, names]];
  moves = Select[DeleteDuplicates[moves], First[#] =!= Last[#] && ! KeyExistsQ[finals, First[#]] &];
  moves = Map[First, Select[GroupBy[moves, First -> Last, Union], Length[#] === 1 &]];
  groups = KeySort[GroupBy[Transpose[{final, rows}], First -> Last]];
  {KeyValueMap[iTKGMergeNodes, groups], moves, warns}];

iTKGLayerRank = <|"D" -> 0, "O" -> 1, "S" -> 2|>;
iTKGStatusRank = <|"Accepted" -> 0, "Proposed" -> 1, "Superseded" -> 2, "Retracted" -> 3|>;
iTKGEdgeOrder[r_] := {iTKGLayerRank[r["Layer"]], iTKGStatusRank[r["Status"]], -Length[r["Members"]], r["Key"], r["Id"], iTKGExprKey[r]};
iTKGRelationIdQ[id_String] := StringStartsQ[id, "sv://relation/"];

(* the same hyperedge with its members read through the table of moved Ids *)
iTKGMoveMembers[r_, moves_] := Module[{ids = #["Id"] & /@ r["Members"], ms, key},
  If[NoneTrue[ids, KeyExistsQ[moves, #] &], Return[r]];
  ms = iTKGMembers[r["Type"], Map[Join[#, <|"Id" -> Lookup[moves, #["Id"], #["Id"]]|>] &, r["Members"]]];
  If[! ListQ[ms], Return[ms]];
  key = iTKGEdgeKey[r["Type"], ms];
  Join[r, <|"Members" -> ms, "Key" -> key,
    (* the Id of a derived pair is its Key; the Id of an owner's hyperedge is the target of later events and stays *)
    "Id" -> If[iTKGRelationIdQ[r["Id"]] && r["Layer"] =!= "O", iTKGMakeId["Relation", key], r["Id"]]|>]];

(* One layer per Key: D over O over S (spec 7-5). Sets of the D layer that happen to have the same members are different sets.
   -> the rows to keep; Sow[old Id -> kept Id, "Moved"] for the others *)
iTKGOnePerKey[{r_}] := {r};
iTKGOnePerKey[rows0_List] := Module[{rows = SortBy[rows0, iTKGEdgeOrder], keep},
  keep = If[First[rows]["Layer"] === "D", Select[rows, #["Layer"] === "D" &], Take[rows, 1]];
  Scan[If[! MemberQ[#["Id"] & /@ keep, #["Id"]], Sow[#["Id"] -> First[keep]["Id"], "Moved"]] &, Drop[rows, Length[keep]]];
  keep];
iTKGOnePerId[{r_}] := r;
iTKGOnePerId[rows_List] := (If[Length[DeleteDuplicates[#["Key"] & /@ rows]] > 1, Sow[First[rows]["Id"], "DuplicateId"]]; First[SortBy[rows, iTKGEdgeOrder]]);

(* hyperedges whose members are all there, from the inside out. nodePL: <|Id -> PL|> *)
iTKGResolveEdges[rows0_List, nodePL_Association, nodeMoves_Association] := Module[
  {pl = nodePL, moves = nodeMoves, pending, memberIds, ready, out = {}, got, sown, conflicts = {}, dup = {}, loops = {}, follow, left, known, n0, lost},
  follow[id_] := FixedPoint[Lookup[moves, #, #] &, id, 20];
  pending = rows0;
  memberIds[r_] := #["Id"] & /@ r["Members"];
  While[pending =!= {},
    ready = Map[AllTrue[memberIds[#], KeyExistsQ[pl, Lookup[moves, #, #]] &] &, pending];
    If[! MemberQ[ready, True], Break[]];
    got = Pick[pending, ready]; pending = Pick[pending, ready, False];
    sown = Reap[
      If[Length[moves] > 0,
        got = Map[Function[r, With[{q = iTKGMoveMembers[r, moves]},
          If[AssociationQ[q], If[q["Id"] =!= r["Id"], Sow[r["Id"] -> q["Id"], "Moved"]]; q, Sow[r["Id"], "Loop"]; Nothing]]], got]];
      conflicts = Join[conflicts, Select[#["Id"] & /@ got, KeyExistsQ[nodePL, #] &]];
      got = Select[got, ! KeyExistsQ[pl, #["Id"]] &];
      got = Values[GroupBy[got, #["Id"] &, iTKGOnePerId]];
      got = Join @@ Values[GroupBy[got, #["Key"] &, iTKGOnePerKey]];
      , {"Moved", "DuplicateId", "Loop"}][[2]];
    got = Map[Join[#, <|"PrivacyLevel" -> Max[#["PrivacyLevel"], Lookup[pl, memberIds[#]]]|>] &, got];
    dup = Join[dup, Flatten[sown[[2]]]]; loops = Join[loops, Flatten[sown[[3]]]];
    pl = Join[pl, Association[#["Id"] -> #["PrivacyLevel"] & /@ got]];
    out = {out, got};
    With[{m = Select[Flatten[sown[[1]]], ! KeyExistsQ[pl, First[#]] &]},
      If[m =!= {}, moves = Join[moves, Association[Sort[m]]]; moves = Association[# -> follow[#] & /@ Keys[moves]]]]];
  out = SortBy[Flatten[out], #["Id"] &];
  (* what is left: either a member is not in the tier, or the nesting has a cycle *)
  pending = Select[pending, ! KeyExistsQ[pl, #["Id"]] &];
  left = pending; n0 = -1;
  While[Length[left] =!= n0,
    n0 = Length[left];
    known = AssociationThread[#["Id"] & /@ left, True];
    left = Select[left, AllTrue[memberIds[#], KeyExistsQ[pl, Lookup[moves, #, #]] || KeyExistsQ[known, #] &] &]];
  known = AssociationThread[#["Id"] & /@ left, True];
  lost = Map[Function[r, <|"Id" -> r["Id"], "Type" -> r["Type"], "Layer" -> r["Layer"], "Status" -> r["Status"],
      "MissingMembers" -> Select[memberIds[r], ! KeyExistsQ[pl, Lookup[moves, #, #]] &]|>], Select[pending, ! KeyExistsQ[known, #["Id"]] &]];
  <|"Edges" -> out, "Moves" -> moves, "Lost" -> SortBy[DeleteDuplicates[lost], {#["Id"], #["MissingMembers"]} &],
    "Warnings" -> Join[
      If[left === {}, {}, {iTKGWarn["NestingCycle", #["Id"] & /@ left]}],
      If[dup === {}, {}, {iTKGWarn["DuplicateEdgeId", dup]}],
      If[loops === {}, {}, {iTKGWarn["SelfLoop", loops]}],
      If[conflicts === {}, {}, {iTKGWarn["IdConflict", conflicts]}]]|>];

(* <|alias -> Id|> with only the aliases that lead to one Id. Preferred: the file itself for nbpath:, the holder of the NotebookId for nbid:. *)
iTKGOneTarget[alias_, {t_}] := t[[1]];
iTKGOneTarget[alias_, ts_List] := Module[{ids = Union[ts[[All, 1]]], pick},
  If[Length[ids] === 1, Return[First[ids]]];
  pick = Which[
    StringStartsQ[alias, "nbpath:"], Union[Select[ts, Last[#] === "Notebook" &][[All, 1]]],
    StringStartsQ[alias, "nbid:"], Intersection[ids, {iTKGMakeId["NotebookById", StringDrop[alias, 5]]}],
    True, {}];
  If[Length[pick] === 1, First[pick], None]];
iTKGAliasMap[nodes_List, edges_List, moves_Association] := Module[{pairs, g, all},
  pairs = Join[
    Flatten[Function[r, {#, r["Id"], r["Kind"]} & /@ r["Aliases"]] /@ nodes, 1],
    Flatten[Function[r, {#, r["Id"], r["Type"]} & /@ r["Aliases"]] /@ edges, 1],
    KeyValueMap[{#1, #2, "Moved"} &, moves]];
  If[pairs === {}, Return[{<||>, 0}]];
  g = KeySort[GroupBy[pairs, First -> Rest]];
  all = Association[KeyValueMap[#1 -> iTKGOneTarget[#1, #2] &, g]];
  {Select[all, StringQ], Count[Values[all], None]}];

(* rows of the adapters and of the fold -> <|"Tier", "Nodes", "Edges", "Alias", "Warnings", "Lost"|>.
   "Lost" (hyperedges that lack a member) is filled for tier "l" only: tier "c" drops them without a word (spec 9.5-4).
   With a list as fourth argument nodes and edges are shaped already (the caches) and only the hyperedges of that list are not. *)
iTKGResolveRows[nodes_List, edges_List, tier : ("c" | "l"), more_ : None] := Module[{top = iTKGCeiling[tier], ns, es, bad = 0, shape, high, moves, w1, r, ids, alias, amb},
  (* the level of the row is looked at first; a row at or above the ceiling leaves no trace, and neither do the other rows of the same thing *)
  shape[f_, rows_] := Module[{s = Select[rows, AssociationQ[#] && iTKGPL[Lookup[#, "PrivacyLevel", 1.]] < top &], t, ok},
    t = f[s]; ok = Select[t, AssociationQ]; bad += Length[t] - Length[ok];
    Select[ok, #["PrivacyLevel"] < top &]];
  If[ListQ[more],
    ns = Select[nodes, #["PrivacyLevel"] < top &]; es = Join[Select[edges, #["PrivacyLevel"] < top &], shape[iTKGEdgeRows, more]],
    ns = shape[Map[iTKGNodeRow, #] &, nodes]; es = shape[iTKGEdgeRows, edges]];
  high = Select[nodes, AssociationQ[#] && iTKGPL[Lookup[#, "PrivacyLevel", 1.]] >= top &];
  If[high =!= {}, high = iTKGThingPL[Select[If[ListQ[more], high, iTKGNodeRow /@ high], AssociationQ]]; ns = Select[ns, ! KeyExistsQ[high, iTKGThing[#]] &]];
  {ns, moves, w1} = iTKGResolveNodes[ns];
  r = iTKGResolveEdges[es, Association[#["Id"] -> #["PrivacyLevel"] & /@ ns], moves];
  es = r["Edges"];
  ids = AssociationThread[Join[#["Id"] & /@ ns, #["Id"] & /@ es], True];
  {alias, amb} = iTKGAliasMap[ns, es, Select[r["Moves"], KeyExistsQ[ids, #] &]];
  <|"Tier" -> tier, "Nodes" -> ns, "Edges" -> es, "Alias" -> alias,
    "Warnings" -> Join[w1, r["Warnings"], If[amb > 0, {<|"Warning" -> "AmbiguousAlias", "Count" -> amb|>}, {}], If[bad > 0, {<|"Warning" -> "BadRow", "Count" -> bad|>}, {}]],
    "Lost" -> If[tier === "l", r["Lost"], {}]|>];

iTKGPacked[l_List] := Developer`ToPackedArray[l];
iTKGReals[l_List] := Developer`ToPackedArray[N[l]];
iTKGCodes[values_List, names_List] := iTKGPacked[Lookup[AssociationThread[names, Range[Length[names]]], values]];
iTKGColumn[rows_List, key_String] := Map[#[key] &, rows];
iTKGByName[codes_List, names_List] := KeyMap[names[[#]] &, KeySort[iTKGPacked /@ PositionIndex[codes]]];
iTKGIncidence[pos_, val_, dim_] := If[Last[dim] === 0 || First[dim] === 0 || pos === {}, SparseArray[{}, dim, 0.], SparseArray[pos -> val, dim, 0.]];
(* the text for the search: label, then text (or summary), then tags, one part per line *)
iTKGRowText[label_, text_, tags_] := StringJoin[Riffle[DeleteCases[{label, text, StringJoin[Riffle[tags, " "]]}, ""], "\n"]];

iTKGPack[res_Association] := Module[{tier = res["Tier"], ns = res["Nodes"], es = res["Edges"], n, m, ids, ix, codes, node, edge, inc, ms, sizes, col, pos, up, dir, tail, head, sumPL, sumText, text, nSurf, top},
  top = iTKGCeiling[tier];
  n = Length[ns]; m = Length[es];
  ids = Join[iTKGColumn[ns, "Id"], iTKGColumn[es, "Id"]];
  ix = AssociationThread[ids, Range[n + m]];
  codes = <|"Kind" -> $iTKGKinds, "Type" -> $iTKGTypes, "Role" -> $iTKGRoleNames, "Layer" -> $iTKGLayers, "Basis" -> $iTKGBases, "Status" -> $iTKGStatuses,
    "Adapter" -> Union[iTKGColumn[ns, "Adapter"]], "Home" -> Union[iTKGColumn[ns, "Home"]]|>;
  node = <|"Kind" -> iTKGCodes[iTKGColumn[ns, "Kind"], codes["Kind"]], "Home" -> iTKGCodes[iTKGColumn[ns, "Home"], codes["Home"]],
    "Adapter" -> iTKGCodes[iTKGColumn[ns, "Adapter"], codes["Adapter"]], "PL" -> iTKGReals[iTKGColumn[ns, "PrivacyLevel"]],
    "Date" -> iTKGReals[iTKGTimes[iTKGColumn[ns, "Date"]]], "Label" -> iTKGColumn[ns, "Label"], "Tags" -> iTKGColumn[ns, "Tags"],
    "Ref" -> iTKGColumn[ns, "Ref"], "Surface" -> iTKGColumn[ns, "Surface"]|>;
  ms = iTKGColumn[es, "Members"]; sizes = iTKGPacked[Length /@ ms];
  (* a summary made from data above the ceiling is not shown, and neither is its level *)
  sumPL = MapThread[Max, {iTKGColumn[es, "SummaryPL"], iTKGColumn[es, "PrivacyLevel"]}];
  sumText = MapThread[If[#1 < top, #2, ""] &, {sumPL, iTKGColumn[es, "Summary"]}];
  sumPL = MapThread[If[#1 === "", #3, #2] &, {sumText, sumPL, iTKGColumn[es, "PrivacyLevel"]}];
  edge = <|"Type" -> iTKGCodes[iTKGColumn[es, "Type"], codes["Type"]], "Directed" -> iTKGColumn[es, "Directed"],
    "Layer" -> iTKGCodes[iTKGColumn[es, "Layer"], codes["Layer"]], "Basis" -> iTKGCodes[iTKGColumn[es, "Basis"], codes["Basis"]],
    "Status" -> iTKGCodes[iTKGColumn[es, "Status"], codes["Status"]], "PL" -> iTKGReals[iTKGColumn[es, "PrivacyLevel"]], "SummaryPL" -> iTKGReals[sumPL],
    "Weight" -> iTKGReals[iTKGColumn[es, "Weight"]], "T0" -> iTKGColumn[es, "T0"], "T1" -> iTKGColumn[es, "T1"], "Size" -> sizes,
    "Label" -> iTKGColumn[es, "Label"], "Summary" -> sumText, "Tags" -> iTKGColumn[es, "Tags"], "Key" -> iTKGColumn[es, "Key"],
    "Provenance" -> iTKGColumn[es, "Provenance"], "Surface" -> iTKGColumn[es, "Surface"]|>;
  ms = Flatten[ms, 1];
  col[k_] := iTKGColumn[ms, k];
  inc = <|"Edge" -> iTKGPacked[Flatten[MapThread[ConstantArray, {Range[m], sizes}]]], "Member" -> iTKGPacked[Lookup[ix, col["Id"]]],
    "Role" -> iTKGCodes[col["Role"], codes["Role"]], "Dir" -> iTKGPacked[Lookup[<|"none" -> 0, "tail" -> 1, "head" -> 2|>, col["Dir"]]],
    "Pos" -> iTKGPacked[col["Pos"]], "Up" -> iTKGReals[col["Up"]], "Down" -> iTKGReals[col["Down"]]|>;
  pos = If[ms === {}, {}, Transpose[{inc["Member"], inc["Edge"]}]];
  up = inc["Up"]; dir = inc["Dir"];
  tail = Pick[pos, dir, 0 | 1]; head = Pick[pos, dir, 0 | 2];
  text = Join[MapThread[iTKGRowText, {iTKGColumn[ns, "Label"], iTKGColumn[ns, "Text"], iTKGColumn[ns, "Tags"]}],
    MapThread[iTKGRowText, {edge["Label"], sumText, edge["Tags"]}]];
  nSurf = {node["Surface"], edge["Surface"]};
  <|"Version" -> 1, "Tier" -> tier, "N" -> n, "M" -> m,
    "ContentKey" -> iTKGExprKey[{ids, codes, node, edge, inc}], "TextKey" -> iTKGExprKey[{ids, text, nSurf}],
    "Ids" -> ids, "Ix" -> ix, "Alias" -> res["Alias"], "Codes" -> codes, "Node" -> node, "Edge" -> edge, "Inc" -> inc,
    "H" -> iTKGIncidence[pos, up, {n + m, m}], "Bt" -> iTKGIncidence[tail, ConstantArray[1., Length[tail]], {n + m, m}],
    "Bh" -> iTKGIncidence[head, ConstantArray[1., Length[head]], {n + m, m}],
    "ByType" -> iTKGByName[edge["Type"], codes["Type"]], "ByRole" -> iTKGByName[inc["Role"], codes["Role"]], "ByKind" -> iTKGByName[node["Kind"], codes["Kind"]],
    "Text" -> text, "Warnings" -> res["Warnings"]|>];

iTKGAssemble[nodes_List, edges_List, tier : ("c" | "l")] := iTKGPack[iTKGResolveRows[nodes, edges, tier]];
iTKGAssemble[___] := iTKGBadArg["nodes, edges, tier"];

(* ================================================================
   Part 2. The store (unit U1b): principal, adapters and build, relation log, projection, API, contracts
   ================================================================ *)

(* set to True (with Block) by the engine and the views, which record the privacy level themselves. It counts only
   when the owner evaluates directly (iTKGExit). *)
If[! ValueQ[$iTKGNoExit], $iTKGNoExit = False];

(* ---------------- 10. principal, tiers, exit (spec 9.3, 10.1, 20) ----------------
   The actor comes from the bound principal, never from an argument. Unbound = the owner evaluates directly. A binding that
   cannot be read (an unknown kind, a message) counts as a model. *)
iTKGPrincipal[] := With[{v = SourceVault`$SourceVaultPrincipal},
  If[iTKGDef[SourceVault`SourceVaultPrincipal],
    With[{p = Quiet @ Check[SourceVault`SourceVaultPrincipal[], $Failed]},
      Which[
        ! AssociationQ[p], <|"Bound" -> True, "Kind" -> "Model"|>,
        TrueQ[Lookup[p, "Bound", False]], p,
        AssociationQ[v], <|"Bound" -> True, "Kind" -> "Model"|>,
        True, <|"Bound" -> False|>]],
    If[AssociationQ[v], Append[v, "Bound" -> True], <|"Bound" -> False|>]]];
iTKGActor[] := With[{p = iTKGPrincipal[]}, If[TrueQ[p["Bound"]], ToString[Lookup[p, "Kind", "Model"]], "OwnerDirect"]];
$iTKGOwnerActors = {"OwnerDirect", "OwnerFE", "OwnerCode"};
iTKGOwnerQ[] := MemberQ[$iTKGOwnerActors, iTKGActor[]];
iTKGDirectQ[] := MemberQ[{"OwnerDirect", "OwnerFE"}, iTKGActor[]];

(* the tier the caller gets when it asks for one *)
iTKGTierFor["c"] := "c";
iTKGTierFor["l"] := If[iTKGDirectQ[] || (iTKGActor[] === "OwnerCode" &&
      With[{a = Lookup[iTKGPrincipal[], "AccessLevel", None]}, NumericQ[a] && TrueQ[N[a] >= 0.95]]), "l", "c"];
(* replaces the rule of part 1 *)
iTKGAliasTiers[] := Which[iTKGHeldBackQ[], {}, iTKGTierFor["l"] === "l", {"l", "c"}, True, {"c"}];

iTKGRefused[actor_] := <|"Status" -> "Refused", "Reason" -> "OwnerOnly", "Actor" -> actor,
  "Hint" -> "\:3053\:306e\:64cd\:4f5c\:306f\:6240\:6709\:8005\:3060\:3051\:304c\:884c\:3048\:308b\:3002"|>;

(* A result whose level could not be recorded is not given. *)
iTKGExit[value_, pl_] := If[! (TrueQ[$iTKGNoExit] && iTKGDirectQ[]) && iTKGDef[SourceVault`SourceVaultPrivateResult] && NumberQ[pl] && pl > 0.,
  Quiet @ Check[SourceVault`SourceVaultPrivateResult[value, pl], Null];
  If[iTKGDef[SourceVault`SourceVaultEvaluationPrivacy] && iTKGSeenPL[] < pl - 1.*^-9, iTKGFail["TheKGExitFailed", "The privacy level of the result could not be recorded, so the result is not given."], value],
  value];
(* what the present evaluation has read so far *)
iTKGSeenPL[] := If[iTKGDef[SourceVault`SourceVaultEvaluationPrivacy], iTKGPL[Quiet @ Check[SourceVault`SourceVaultEvaluationPrivacy[], 1.]], 0.];

(* the options given to f, over its defaults | Failure *)
iTKGOpts[f_, args_List] := Module[{o = Flatten[args], d = Options[f]},
  Which[
    ! AllTrue[o, MatchQ[#, _Rule | _RuleDelayed] &], iTKGBadArg["Options"],
    ! SubsetQ[d[[All, 1]], o[[All, 1]]], iTKGBadArg["UnknownOption"],
    True, Association[Join[d, Rule @@@ Reverse[o]]]]];
iTKGLimitQ[n_] := n === Infinity || (IntegerQ[n] && n >= 0);

(* ---------------- 11. places, files, time ---------------- *)
iTKGNow[] := If[NumberQ[$iTKGNowOverride], $iTKGNowOverride, AbsoluteTime[]];
iTKGUnix[abs_] := Round[1000 (abs - 3600 $TimeZone)]/1000 - 2208988800;
(* AbsoluteTime -> "yyyy-mm-ddThh:mm:ss" (the date alone at midnight); "" for 0. The inverse of iTKGTime. *)
iTKGIso[t_, full_ : False] := Module[{s, z, era, doe, yoe, doy, mp, d, m, y, day, clock},
  If[! NumberQ[t] || t == 0, Return[""]];
  s = Mod[Floor[t], 86400]; z = Quotient[Floor[t], 86400] - 25567 + 719468;
  era = Quotient[z, 146097]; doe = z - 146097 era;
  yoe = Quotient[doe - Quotient[doe, 1460] + Quotient[doe, 36524] - Quotient[doe, 146096], 365];
  doy = doe - (365 yoe + Quotient[yoe, 4] - Quotient[yoe, 100]); mp = Quotient[5 doy + 2, 153];
  d = doy - Quotient[153 mp + 2, 5] + 1; m = mp + If[mp < 10, 3, -9]; y = yoe + 400 era + If[m <= 2, 1, 0];
  day = IntegerString[y, 10, 4] <> "-" <> IntegerString[m, 10, 2] <> "-" <> IntegerString[d, 10, 2];
  clock = IntegerString[Quotient[s, 3600], 10, 2] <> ":" <> IntegerString[Quotient[Mod[s, 3600], 60], 10, 2] <> ":" <> IntegerString[Mod[s, 60], 10, 2];
  If[s === 0 && ! full, day, day <> "T" <> clock]];
iTKGUTC[abs_] := iTKGIso[abs - 3600 $TimeZone, True] <> "Z";

iTKGStoreRoot[key_String] := With[{r = Quiet @ Check[If[iTKGDef[SourceVault`SourceVaultRoot], SourceVault`SourceVaultRoot[key],
      If[AssociationQ[SourceVault`$SourceVaultRoots], Lookup[SourceVault`$SourceVaultRoots, key, None], None]], None]},
  If[StringQ[r] && r =!= "", r, None]];
iTKGRoot[] := Module[{r},
  If[StringQ[$SourceVaultTheKGRoot] && $SourceVaultTheKGRoot =!= "", Return[$SourceVaultTheKGRoot]];
  r = iTKGStoreRoot["PrivateVault"];
  If[! StringQ[r] && iTKGDef[SourceVault`SourceVaultCoreRoot], r = Quiet @ Check[SourceVault`SourceVaultCoreRoot[], None]];
  If[StringQ[r] && r =!= "", FileNameJoin[{r, "thekg"}], Missing["NotVisible"]]];
(* never the synchronized folder: without a LocalState there is no place *)
iTKGLocalRoot[] := If[StringQ[$SourceVaultTheKGLocalRoot] && $SourceVaultTheKGLocalRoot =!= "", $SourceVaultTheKGLocalRoot,
  With[{r = iTKGStoreRoot["LocalState"]}, If[StringQ[r], FileNameJoin[{r, "thekg"}], Missing["NotVisible"]]]];
(* the folder is there, or could be made: the nearest thing above it that exists is a folder *)
iTKGVisibleQ[dir_String] := If[FileExistsQ[dir], DirectoryQ[dir],
  With[{up = With[{u = DirectoryName[dir]}, If[StringLength[u] > 3, StringReplace[u, ("\\" | "/") ~~ EndOfString -> ""], u]]}, If[up === "" || up === dir, False, iTKGVisibleQ[up]]]];
iTKGVisibleQ[_] := False;
iTKGMakeDir[dir_String] := (If[! DirectoryQ[dir], Quiet @ CreateDirectory[dir, CreateIntermediateDirectories -> True]]; DirectoryQ[dir]);

(* a new stream each time (ReadByteArray[path] would go on in a stream that is open) *)
iTKGReadBytes[p_String] := Module[{s, b, n},
  If[! FileExistsQ[p] || DirectoryQ[p], Return[$Failed]];
  n = Quiet @ Check[FileByteCount[p], -1];
  s = Quiet @ Check[OpenRead[p, BinaryFormat -> True], $Failed];
  If[Head[s] =!= InputStream, Return[$Failed]];
  b = WithCleanup[Quiet @ ReadByteArray[s], Quiet @ Close[s]];
  If[b === EndOfFile, b = ByteArray[{}]];
  If[Head[b] === ByteArray && Length[b] >= n, b, $Failed]];
iTKGRename[tmp_, p_] := Quiet @ Check[RenameFile[tmp, p, OverwriteTarget -> True], $Failed];
(* a file that somebody has open cannot be replaced: again, 8 times, when there is one to replace *)
iTKGReplace[tmp_, p_] := Module[{k = 0, ok},
  While[! (ok = StringQ[iTKGRename[tmp, p]]) && k < 8 && FileExistsQ[p], k++; Pause[Min[0.1 k, 0.3]]];
  ok];
(* <path>.tmp-<8>; near the limit of Windows (259 characters) the short name .tmp-<8> in the same folder (as iATTmpPathFor of atrest) *)
iTKGTmpPathFor[p_String] := With[{r = ".tmp-" <> StringTake[StringDelete[CreateUUID[], "-"], 8]},
  If[StringLength[p <> r] <= 255, p <> r, FileNameJoin[{DirectoryName[p], r}]]];
(* a temporary file, then a rename. True | False *)
iTKGWriteBytes[p_String, b_ByteArray] := Module[{tmp, s, ok},
  If[! iTKGMakeDir[DirectoryName[p]], Return[False]];
  tmp = iTKGTmpPathFor[p];
  s = Quiet @ Check[OpenWrite[tmp, BinaryFormat -> True], $Failed];
  If[Head[s] =!= OutputStream, Return[False]];
  ok = TrueQ[Quiet @ Check[WithCleanup[BinaryWrite[s, b]; True, Close[s]], False]] && Quiet[FileByteCount[tmp]] === Length[b];
  ok = ok && iTKGReplace[tmp, p];
  If[! ok && FileExistsQ[tmp], Quiet @ DeleteFile[tmp]];
  ok];
(* "Same" when the file has these bytes already, else True | False *)
iTKGPutBytes[p_String, b_ByteArray] := If[Quiet[FileExistsQ[p] && FileByteCount[p] === Length[b]] && iTKGReadBytes[p] === b, "Same", iTKGWriteBytes[p, b]];
iTKGPutBytes[___] := False;
iTKGReadWXF[p_String] := With[{b = iTKGReadBytes[p]}, If[Head[b] === ByteArray && Length[b] > 0, Quiet @ Check[BinaryDeserialize[b], $Failed], $Failed]];
(* WriteRawJSONString gives characters, not bytes: UTF-8 once *)
iTKGJSONBytes[x_, tail_ : ""] := Quiet @ Check[StringToByteArray[Developer`WriteRawJSONString[x, "Compact" -> True] <> tail, "UTF-8"], $Failed];
iTKGReadJSON[p_String] := With[{b = iTKGReadBytes[p]}, If[Head[b] === ByteArray && Length[b] > 0,
  Quiet @ Check[Developer`ReadRawJSONString[ByteArrayToString[b, "UTF-8"]], $Failed], $Failed]];
iTKGFileStamp[p_String] := If[FileExistsQ[p], Quiet @ Check[{p, FileByteCount[p], AbsoluteTime[FileDate[p, "Modification"]]}, None], None];
(* the time has whole seconds only: for a projection the head of the file, where its ContentKey is, belongs to the stamp *)
iTKGHead[p_] := Module[{s = Quiet @ Check[OpenRead[p, BinaryFormat -> True], $Failed]},
  If[Head[s] =!= InputStream, None, Hash[WithCleanup[Quiet @ ReadByteArray[s, 256], Quiet @ Close[s]]]]];
iTKGProjStamp[p_] := With[{st = iTKGFileStamp[p]}, If[ListQ[st], Append[st, iTKGHead[p]], st]];

iTKGLocalFile["Cache", a_, t_] := FileNameJoin[{iTKGLocalRoot[], "cache", a <> "-" <> t <> ".wxf"}];
iTKGLocalFile["Proj", t_] := FileNameJoin[{iTKGLocalRoot[], "proj", t <> ".wxf"}];
iTKGLocalFile["Manifest", t_] := FileNameJoin[{iTKGLocalRoot[], "proj", "manifest-" <> t <> ".json"}];
iTKGLocalFile["Lexical", t_] := FileNameJoin[{iTKGLocalRoot[], "lex", t <> ".wxf"}];
iTKGLocalFile["State"] := FileNameJoin[{iTKGLocalRoot[], "state", "build.json"}];

(* what a build made in a process that cannot write the local folder. It belongs to the folder that was asked for,
   and it is given up when another process has built there since ("Disk": the mark of the build that was there). *)
If[! AssociationQ[$iTKGMem], $iTKGMem = <||>];
iTKGDiskState[] := With[{j = If[StringQ[iTKGLocalRoot[]], iTKGReadJSON[iTKGLocalFile["State"]], None]},
  If[AssociationQ[j] && AssociationQ[Lookup[j, "Adapters", None]] && AssociationQ[Lookup[j, "Log", None]], j, None]];
iTKGDiskMark[] := With[{j = iTKGDiskState[]}, If[AssociationQ[j], Lookup[j, {"Generation", "BuiltAtUTC"}, 0], None]];
iTKGMemory[] := Module[{now},
  If[$iTKGMem === <||> || $iTKGMem["Root"] =!= iTKGLocalRoot[], Return[<||>]];
  now = iTKGDiskMark[];
  If[now =!= None && now =!= $iTKGMem["Disk"], $iTKGMem = <||>];
  $iTKGMem];

(* ---------------- 12. the relation log: reading (spec 9.1, 9.2, 9.5) ---------------- *)
iTKGMachine[] := Module[{t},
  t = If[iTKGDef[SourceVault`SourceVaultMachineTag], Quiet @ Check[SourceVault`SourceVaultMachineTag[], ""], ToString[$MachineName]];
  If[! iTKGKeyQ[t], t = "machine"];
  StringReplace[ToLowerCase[t], RegularExpression["[^a-z0-9_]"] -> "_"]];

(* {{file, "rel" | "sum"}...}. Tier c does not look at log/l or at the notes. *)
iTKGLogFiles[tier_] := Module[{root = iTKGRoot[], loc = iTKGLocalRoot[], in},
  in[dir_, pre_] := If[DirectoryQ[dir], {#, pre} & /@ Sort[FileNames[pre <> "-*.jsonl", dir]], {}];
  Join[
    If[StringQ[root], in[FileNameJoin[{root, "log", "c"}], "rel"], {}],
    If[tier === "l" && StringQ[root], in[FileNameJoin[{root, "log", "l"}], "rel"], {}],
    If[tier === "l" && StringQ[loc], in[FileNameJoin[{loc, "notes"}], "sum"], {}]]];
(* a name that this module would not write itself: a copy made by the synchronization. It is read, never written. *)
iTKGOwnNameQ[{file_, pre_}] := StringMatchQ[FileNameTake[file], RegularExpression[pre <> "-[a-z0-9_]+-[0-9]{6}\\.jsonl"]];
iTKGLogStamp[files_List] := iTKGFileStamp[First[#]] & /@ files;
(* {folder, name, size} only: the same on every machine, whenever the file was synchronized *)
iTKGLogHash[tier_] := iTKGExprKey[Sort[{FileNameTake[#[[1]], -2], N[Quiet @ Check[FileByteCount[#[[1]]], -1]]} & /@ iTKGLogFiles[tier]]];

$iTKGOps = {"Assert", "Annotate", "Retract", "Decide"};
$iTKGDecisions = {"Accept", "Reject", "Defer", "Hide", "Clear"};
(* members of a decision. "Hidden" is no type of the table: it only pairs two things that the owner does not want to see together. *)
iTKGPairMembers["Hidden", ms_] := iTKGMembers["RelatedTo", ms];
iTKGPairMembers[type_, ms_] := iTKGMembers[type, ms];
(* {key, members} | Failure *)
iTKGDecisionKey[type_, members_] := With[{ms = iTKGPairMembers[type, members]}, If[ListQ[ms], {iTKGEdgeKey[type, ms], ms}, ms]];

iTKGBareMembers[ms_] := If[ListQ[ms] && AllTrue[ms, AssociationQ], KeyTake[#, {"Id", "Role", "Pos"}] & /@ ms, None];
iTKGOwnTag = "stale-summary";
iTKGTags[l_] := DeleteCases[DeleteDuplicates[iTKGCut[iTKGOneLine[#], 40] & /@ iTKGStrings[l]], "" | iTKGOwnTag];
iTKGHas[a_, k_, test_] := KeyExistsQ[a, k] && test[a[k]];

(* a parsed line -> the event with checked fields | "Bad" | "Unknown" *)
iTKGReadEvent[j_, pre_] := Module[{e, op, k, set},
  If[! AssociationQ[j], Return["Bad"]];
  If[Lookup[j, "v", None] =!= 1 || ! MemberQ[$iTKGOps, Lookup[j, "Op", None]] || (pre === "sum" && j["Op"] =!= "Annotate"), Return["Unknown"]];
  op = j["Op"];
  If[! iTKGKeyQ[Lookup[j, "EventId", None]] || ! NumberQ[Lookup[j, "AtUnix", None]] || ! StringQ[iTKGCanon[Lookup[j, "Edge", None]]], Return["Bad"]];
  e = <|"EventId" -> j["EventId"], "Op" -> op, "At" -> iTKGStr[Lookup[j, "At", ""]], "AtUnix" -> N[j["AtUnix"]], "Machine" -> iTKGStr[Lookup[j, "Machine", ""]],
    "Actor" -> iTKGStr[Lookup[j, "Actor", ""]], "PL" -> iTKGPL[Lookup[j, "PL", 1.]], "Edge" -> iTKGCanon[j["Edge"]]|>;
  (* only the owner makes, names, withdraws and decides; a line of another actor is not applied (spec 7-3) *)
  If[! MemberQ[$iTKGOwnerActors, e["Actor"]], Return["Unknown"]];
  Switch[op,
    "Assert" | "Decide",
      If[op === "Decide" && ! MemberQ[$iTKGDecisions, Lookup[j, "Decision", None]], Return["Bad"]];
      k = If[op === "Decide", iTKGDecisionKey, If[iTKGTypeQ[#1], iTKGDecisionKey[#1, #2], $Failed] &][Lookup[j, "Type", None], iTKGBareMembers[Lookup[j, "Members", None]]];
      If[! ListQ[k] || iTKGMakeId["Relation", First[k]] =!= e["Edge"], Return["Bad"]];
      If[(op === "Assert" || j["Decision"] === "Accept") && ! MemberQ[Lookup[Lookup[$iTKGTypeTable, j["Type"], <||>], "Layers", {}], "O"], Return["Bad"]];
      e = Join[e, <|"Type" -> j["Type"], "Members" -> Last[k], "Key" -> First[k]|>];
      If[op === "Assert",
        Join[e, <|"EvidencePL" -> iTKGPL[Lookup[j, "EvidencePL", 1.]], "Label" -> iTKGStr[Lookup[j, "Label", ""]], "Tags" -> iTKGTags[Lookup[j, "Tags", {}]],
          "T0" -> iTKGDate[Lookup[j, "T0", ""]], "T1" -> iTKGDate[Lookup[j, "T1", ""]]|>],
        Join[e, <|"Decision" -> j["Decision"]|>, KeyTake[Select[j, StringQ[#] || NumberQ[#] &], {"Basis", "Score", "Suggester", "Reason", "Evidence"}]]],
    "Annotate",
      set = Lookup[j, "Set", None];
      If[! AssociationQ[set], Return["Bad"]];
      set = Join[
        If[iTKGHas[set, "Label", StringQ], <|"Label" -> set["Label"]|>, <||>],
        Association[Map[If[iTKGHas[set, #, ListQ], # -> iTKGTags[set[#]], Nothing] &, {"Tags", "TagsAdd", "TagsRemove"}]],
        If[iTKGHas[set, "Summary", StringQ], <|"Summary" -> set["Summary"], "SummaryPL" -> iTKGPL[Lookup[set, "SummaryPL", 1.]], "SummaryBasis" -> iTKGStr[Lookup[set, "SummaryBasis", ""]]|>, <||>],
        <|"LabelPL" -> iTKGPL[Lookup[set, "LabelPL", 0.]]|>];
      Join[e, <|"Set" -> set, "MembersKey" -> iTKGStr[Lookup[j, "MembersKey", ""]]|>],
    "Retract", Join[e, <|"Reason" -> iTKGStr[Lookup[j, "Reason", ""]]|>],
    _, "Unknown"]];

(* one file -> <|"Events", "Bad", "Unknown"|>. A last line without its end is still being written: it is not read. *)
iTKGParseLog[file_, pre_] := iTKGParseLines[iTKGReadBytes[file], pre];
iTKGParseLines[b_, pre_] := Module[{s, lines, evs},
  If[Head[b] =!= ByteArray || Length[b] === 0, Return[<|"Events" -> {}, "Bad" -> 0, "Unknown" -> 0|>]];
  s = Quiet[ByteArrayToString[b, "UTF-8"]];
  If[! StringQ[s], Return[<|"Events" -> {}, "Bad" -> 1, "Unknown" -> 0|>]];
  lines = Select[StringTrim /@ Most[StringSplit[s, "\n", All]], # =!= "" &];
  evs = iTKGReadEvent[Quiet @ Check[Developer`ReadRawJSONString[#], $Failed], pre] & /@ lines;
  <|"Events" -> Select[evs, AssociationQ], "Bad" -> Count[evs, Except["Unknown", _String]], "Unknown" -> Count[evs, "Unknown"]|>];
If[! AssociationQ[$iTKGLogMemo], $iTKGLogMemo = <||>];
iTKGLogOf[{file_, pre_}] := With[{st = iTKGFileStamp[file], m = Lookup[$iTKGLogMemo, file, None]},
  If[ListQ[m] && First[m] === st, Last[m], With[{r = iTKGParseLog[file, pre]}, $iTKGLogMemo[file] = {st, r}; r]]];
(* the lines that this process has just added (bytes) join what is known of the file, when nothing else has happened to it. st: before *)
iTKGLogAdd[file_, st_, pre_, bytes_] := Module[{m = Lookup[$iTKGLogMemo, file, None], new = iTKGFileStamp[file]},
  If[st === None, m = {st, <|"Events" -> {}, "Bad" -> 0, "Unknown" -> 0|>}];
  If[ListQ[m] && First[m] === st && ListQ[new] && new[[2]] === If[st === None, 0, st[[2]]] + Length[bytes],
    $iTKGLogMemo[file] = {new, Merge[{Last[m], iTKGParseLines[bytes, pre]}, If[ListQ[First[#]], Join @@ #, Total[#]] &]}]];

(* order of events: the rank of the actor, then the time, then the EventId *)
iTKGRank[a_] := Which[MemberQ[$iTKGOwnerActors, a], 2, a === "Service", 1, True, 0];
iTKGOrd[e_] := {iTKGRank[e["Actor"]], e["AtUnix"], e["EventId"]};
iTKGLatest[{}] := None;
iTKGLatest[l_List] := Last[SortBy[l, iTKGOrd]];
iTKGLaterQ[a_, b_] := AssociationQ[a] && (! AssociationQ[b] || (iTKGOrd[a] =!= iTKGOrd[b] && OrderedQ[{iTKGOrd[b], iTKGOrd[a]}]));

(* the hyperedges of the owner: all Assert, Accept (of that Key), Retract events of one Id -> one row *)
iTKGFoldEdge[evs_List] := Module[{made, last, retract, dec, assertOK, acceptOK, lab, src},
  made = Select[evs, #["Op"] === "Assert" || (#["Op"] === "Decide" && #["Decision"] === "Accept") &];
  If[made === {}, Return[Nothing]];
  last = iTKGLatest[made]; retract = iTKGLatest[Select[evs, #["Op"] === "Retract" &]]; dec = iTKGLatest[Select[evs, #["Op"] === "Decide" &]];
  assertOK = iTKGLaterQ[iTKGLatest[Select[evs, #["Op"] === "Assert" &]], retract];
  acceptOK = AssociationQ[dec] && dec["Decision"] === "Accept" && iTKGLaterQ[dec, retract];
  lab = iTKGLatest[Select[evs, #["Op"] === "Assert" &]]; If[lab === None, lab = <||>];
  src = If[last["Op"] === "Decide", <|"Source" -> "Decide", "Basis" -> Lookup[last, "Basis", ""], "Suggester" -> Lookup[last, "Suggester", ""]|>, <|"Source" -> "Assert"|>];
  <|"Id" -> last["Edge"], "Type" -> last["Type"], "Members" -> last["Members"], "Key" -> last["Key"], "Layer" -> "O", "Basis" -> "Owner", "Weight" -> 1.,
    "Status" -> If[assertOK || acceptOK, "Accepted", "Retracted"], "Label" -> Lookup[lab, "Label", ""], "Tags" -> Lookup[lab, "Tags", {}],
    "T0" -> Lookup[lab, "T0", ""], "T1" -> Lookup[lab, "T1", ""],
    "PrivacyLevel" -> Max[If[#["Op"] === "Assert", #["EvidencePL"], #["PL"]] & /@ made], "EventPL" -> Max[#["PL"] & /@ made],
    "Provenance" -> Join[<|"Actor" -> last["Actor"], "At" -> last["At"], "EvidencePL" -> Max[If[#["Op"] === "Assert", #["EvidencePL"], #["PL"]] & /@ made]|>, DeleteCases[src, ""]]|>];

(* what the Annotate events say of one Id. The label and the tags of its newest Assert (made | None) are in the row already: they stand
   against what was said before them. "Ops": the tag events after the last full replacement, in the order of time. *)
iTKGFoldNotes[evs_List, made_] := Module[{has, lab, tags, ops, sum, base},
  has[k_] := Select[evs, KeyExistsQ[#["Set"], k] &];
  lab = iTKGLatest[has["Label"]]; tags = iTKGLatest[has["Tags"]]; sum = iTKGLatest[has["Summary"]];
  ops = SortBy[Union[has["TagsAdd"], has["TagsRemove"]], {#["AtUnix"], #["EventId"]} &];
  base = tags;
  If[AssociationQ[made],
    If[made["Label"] =!= "" && iTKGLaterQ[made, lab], lab = None];
    If[made["Tags"] =!= {} && iTKGLaterQ[made, tags], tags = None; base = made]];
  If[AssociationQ[base], ops = Select[ops, OrderedQ[{{base["AtUnix"], base["EventId"]}, {#["AtUnix"], #["EventId"]}}] &]];
  <|"Label" -> If[AssociationQ[lab], lab["Set"]["Label"], None], "Tags" -> If[AssociationQ[tags], tags["Set"]["Tags"], None],
    "Ops" -> Map[{Lookup[#["Set"], "TagsAdd", {}], Lookup[#["Set"], "TagsRemove", {}]} &, ops],
    "LabelPL" -> Max[0., #["Set"]["LabelPL"] & /@ Select[Join[{lab, tags}, ops], AssociationQ]],
    "Summary" -> If[AssociationQ[sum], Append[KeyTake[sum["Set"], {"Summary", "SummaryPL", "SummaryBasis"}], "MembersKey" -> sum["MembersKey"]], None]|>];

(* the fold of a tier: <|"Events", "Edges", "Notes" -> <|Id -> ...|>, "Decisions" -> <|Key -> event|>, "Counts"|> *)
If[! AssociationQ[$iTKGFoldMemo], $iTKGFoldMemo = <||>];
iTKGFold[tier_] := Module[{files = iTKGLogFiles[tier], stamp, m, logs, evs, all, uniq, made, r},
  stamp = {iTKGLogStamp[files], files}; m = Lookup[$iTKGFoldMemo, tier, None];
  If[ListQ[m] && First[m] === stamp, Return[Last[m]]];
  logs = iTKGLogOf /@ files;
  all = Catenate[#["Events"] & /@ logs];
  (* an event above the tier leaves no trace, wherever it was written *)
  all = Select[all, #["PL"] < iTKGCeiling[tier] &];
  uniq = If[Length[#] === 1, First[#], First[SortBy[#, iTKGExprKey]]] & /@ Values[GroupBy[all, #["EventId"] &]];
  evs = SortBy[uniq, {#["AtUnix"], #["EventId"]} &];
  made = iTKGLatest /@ GroupBy[Select[evs, #["Op"] === "Assert" &], #["Edge"] &];
  r = <|"Events" -> evs,
    "Edges" -> SortBy[iTKGFoldEdge /@ Values[GroupBy[Select[evs, #["Op"] =!= "Annotate" &], #["Edge"] &]], #["Id"] &],
    "Notes" -> KeySort[Association[KeyValueMap[#1 -> iTKGFoldNotes[#2, Lookup[made, #1, None]] &, GroupBy[Select[evs, #["Op"] === "Annotate" &], #["Edge"] &]]]],
    "Decisions" -> KeySort[Select[iTKGLatest /@ GroupBy[Select[evs, #["Op"] === "Decide" &], #["Key"] &], #["Decision"] =!= "Clear" &]],
    "Counts" -> <|"Events" -> Length[evs], "Duplicates" -> Length[all] - Length[evs], "BadLines" -> Total[#["Bad"] & /@ logs], "Unknown" -> Total[#["Unknown"] & /@ logs],
      "ConflictFiles" -> Count[files, _?(! iTKGOwnNameQ[#] &)]|>|>;
  $iTKGFoldMemo[tier] = {stamp, r};
  r];

(* labels, tags and summaries on the resolved rows of a tier (their Ids are final) *)
iTKGNoteRow[r_, n_] := Module[{tags = If[ListQ[n["Tags"]], n["Tags"], r["Tags"]], s = n["Summary"], q = r},
  Scan[(tags = DeleteCases[DeleteDuplicates[Join[tags, First[#]]], Alternatives @@ Last[#]]) &, n["Ops"]];
  If[StringQ[n["Label"]], q["Label"] = iTKGCut[iTKGOneLine[n["Label"]], 80]];
  tags = Take[tags, UpTo[20]];
  q["PrivacyLevel"] = Max[r["PrivacyLevel"], n["LabelPL"]];
  If[AssociationQ[s],
    q["Summary"] = s["Summary"]; q["SummaryPL"] = Max[q["PrivacyLevel"], s["SummaryPL"]];
    If[s["Summary"] =!= "" && s["MembersKey"] =!= r["Key"] && s["SummaryPL"] < 0.95, tags = Append[tags, iTKGOwnTag]]];
  q["Tags"] = tags; q["SummaryPL"] = Max[q["SummaryPL"], q["PrivacyLevel"]];
  q];
iTKGApplyNotes[res_, notes_Association] := Module[{es = res["Edges"], pos, target, up, raised, top = iTKGCeiling[res["Tier"]]},
  If[notes === <||> || es === {}, Return[res]];
  pos = AssociationThread[#["Id"] & /@ es, Range[Length[es]]];
  raised = {};
  KeyValueMap[Function[{id, n}, target = If[KeyExistsQ[pos, id], id, Lookup[res["Alias"], id, None]];
    If[KeyExistsQ[pos, target], With[{i = pos[target]}, With[{q = iTKGNoteRow[es[[i]], n]},
      If[q["PrivacyLevel"] < top,
        If[q["PrivacyLevel"] > es[[i]]["PrivacyLevel"], raised = {raised, target}];
        es[[i]] = q]]]]], notes];
  raised = Flatten[raised];
  (* a set that has a raised hyperedge as a member is raised too *)
  While[raised =!= {},
    up = AssociationThread[raised, es[[pos[#]]]["PrivacyLevel"] & /@ raised]; raised = {};
    es = Map[Function[r, With[{m = Max[0., Lookup[up, #["Id"], 0.] & /@ r["Members"]]},
      If[m > r["PrivacyLevel"], raised = {raised, r["Id"]}; Join[r, <|"PrivacyLevel" -> m, "SummaryPL" -> Max[m, r["SummaryPL"]]|>], r]]], es];
    raised = Flatten[raised]];
  Join[res, <|"Edges" -> es|>]];

(* ---------------- 13. the relation log: writing (spec 9.4) ---------------- *)
If[! IntegerQ[$iTKGSeq], $iTKGSeq = 0];
iTKGNewEventId[now_] := "tke-" <> IntegerString[Round[1000 iTKGUnix[now]], 16, 12] <> IntegerString[Mod[++$iTKGSeq, 65536], 16, 4] <> "-" <> StringTake[StringDelete[CreateUUID[], "-"], 8];
iTKGEvent[op_, actor_, pl_, edge_, body_Association] := With[{now = iTKGNow[]},
  Join[<|"v" -> 1, "EventId" -> iTKGNewEventId[now], "Op" -> op, "At" -> iTKGUTC[now], "AtUnix" -> N[iTKGUnix[now]], "Machine" -> iTKGMachine[], "Actor" -> actor,
    "PL" -> pl, "Edge" -> edge|>, DeleteCases[body, None]]];
iTKGMonthOf[ev_] := StringReplace[StringTake[ev["At"], 7], "-" -> ""];
iTKGLogTarget["rel", ev_] := With[{r = iTKGRoot[]}, If[StringQ[r], FileNameJoin[{r, "log", If[ev["PL"] < 0.5, "c", "l"], "rel-" <> iTKGMachine[] <> "-" <> iTKGMonthOf[ev] <> ".jsonl"}], None]];
iTKGLogTarget["sum", ev_] := With[{r = iTKGLocalRoot[]}, If[StringQ[r], FileNameJoin[{r, "notes", "sum-" <> iTKGMachine[] <> "-" <> iTKGMonthOf[ev] <> ".jsonl"}], None]];

iTKGLastByte[p_] := Module[{s = OpenRead[p, BinaryFormat -> True], b}, SetStreamPosition[s, FileByteCount[p] - 1]; b = BinaryRead[s]; Close[s]; b];
(* a line that another writer left unfinished is closed first, so that this one is not lost with it *)
iTKGAppendLine[p_, bytes_] := Module[{n = If[FileExistsQ[p], FileByteCount[p], 0], b = bytes, s},
  If[n > 0 && iTKGLastByte[p] =!= 10, b = Join[ByteArray[{10}], b]];
  s = OpenAppend[p, BinaryFormat -> True];
  If[Head[s] =!= OutputStream, Return[False]];
  WithCleanup[BinaryWrite[s, b], Close[s]];
  FileByteCount[p] === n + Length[b]];
iTKGWriteFail[why_, more_ : "Nothing was written"] := iTKGFail["TheKGLogWriteFailed", "The relation log could not be written. " <> more <> ", and nothing was kept elsewhere; try again.", <|"Reason" -> why|>];
iTKGCanAppendQ[p_] := With[{s = Quiet[OpenAppend[p, BinaryFormat -> True]]}, Head[s] === OutputStream && (Close[s]; True)];
(* {path, "rel" | "sum", bytes}...: every file is opened once before the first line is written. True | "Closed" (nothing written) | False *)
iTKGAppendAll[todo_] := Module[{files = DeleteDuplicates[First /@ todo], st},
  st = AssociationMap[iTKGFileStamp, files];
  If[! AllTrue[files, iTKGCanAppendQ],
    Scan[If[st[#] === None && FileExistsQ[#] && FileByteCount[#] === 0, DeleteFile[#]] &, files]; Return["Closed"]];
  If[! AllTrue[todo, iTKGAppendLine[First[#], Last[#]] &], Return[False]];
  Scan[With[{l = Select[todo, Function[j, First[j] === #]]}, iTKGLogAdd[#, st[#], l[[1, 2]], Join @@ (Last /@ l)]] &, files];
  True];
(* {{"rel" | "sum", event}...} -> True | Failure. One lock for the whole operation of the owner. *)
iTKGAppend[jobs_List] := Module[{todo, r},
  If[! iTKGDef[SourceVault`SourceVaultWithLock], Return[iTKGWriteFail["NoLock"]]];
  todo = Map[{iTKGLogTarget @@ #, First[#], iTKGJSONBytes[Last[#], "\n"]} &, jobs];
  If[! AllTrue[todo, StringQ[First[#]] && Head[Last[#]] === ByteArray && iTKGMakeDir[DirectoryName[First[#]]] &], Return[iTKGWriteFail["NoPlace"]]];
  r = Quiet[SourceVault`SourceVaultWithLock["thekg-log-" <> iTKGMachine[], iTKGAppendAll[todo], "TimeoutSeconds" -> 5]];
  Which[TrueQ[r], True, Head[r] === Failure, iTKGWriteFail["Lock"], r === "Closed", iTKGWriteFail["Write"],
    True, iTKGWriteFail["Write", "Some of its lines may be in the log"]]];

(* ---------------- 14. adapters (spec 8.1) ---------------- *)
$iTKGCosts = {"Fast", "Slow", "NeedsLoaded"};
iTKGCallQ[f_] := MatchQ[f, _Function | _Composition | _RightComposition | _OperatorApplied] || (Head[f] === Symbol && ! MemberQ[{None, Null, Automatic, True, False}, f]);
(* the form of a specification -> the specification that is kept | Failure *)
$iTKGNameForm = "[a-z][a-z0-9_]{0,31}";
iTKGCheckAdapter[name_String, spec_Association] := Module[{why},
  If[KeyExistsQ[spec, "Home"] && ! iTKGMatch[spec["Home"], $iTKGNameForm], Return[iTKGBadArg["Home"]]];
  why = Which[
    ! iTKGMatch[name, $iTKGNameForm] || name === "thekg", "Name",
    ! iTKGCallQ[Lookup[spec, "Stamp", None]], "Stamp",
    ! iTKGCallQ[Lookup[spec, "Read", None]], "Read",
    ! SubsetQ[$iTKGKinds, Replace[Lookup[spec, "Kinds", {}], Except[_List] -> {None}]], "Kinds",
    ! MemberQ[$iTKGCosts, Lookup[spec, "Cost", "Fast"]], "Cost",
    True, None];
  If[why =!= None, Return[iTKGFail["TheKGBadAdapter", "The specification of the adapter does not have the expected form.", <|"Adapter" -> iTKGCut[name, 40], "Reason" -> why|>]]];
  Join[<|"Kinds" -> {}, "Home" -> name, "Prefixes" -> {}, "GroupTypes" -> {}, "Cost" -> "Fast", "Phase" -> 1|>, spec]];
iTKGKeepAdapter[name_, s_] := If[AssociationQ[s], $iTKGAdapters[name] = s; <|"Status" -> "OK", "Adapter" -> name|>, s];
(* the names stand here and not in a variable, which could be set *)
iTKGBuiltinQ[a_] := MemberQ[{"kg", "slideproject", "registries", "sources", "onwork", "mail", "oops"}, a];
(* the built-in adapters (SourceVault_thekgadapters.wl), by name. The first time any principal may do it, for a kernel may load the files while
   a model is bound; after that only the owner's direct evaluation (the file is read again) replaces one, and for others the first one stays. *)
iTKGPutAdapter[name_String, spec_Association] := Which[
  ! iTKGBuiltinQ[name], <|"Status" -> "Refused", "Reason" -> "NotBuiltin"|>,
  KeyExistsQ[$iTKGAdapters, name] && ! iTKGDirectQ[], <|"Status" -> "OK", "Adapter" -> name, "Kept" -> True|>,
  True, With[{k = iTKGKeepAdapter[name, iTKGCheckAdapter[name, spec]]},
    If[AssociationQ[k], $iTKGBuiltinAdapters = Union[$iTKGBuiltinAdapters, {name}]]; k]];
(* From outside: a specification is code that later runs in the owner's build, so only the owner's direct evaluation gives one. OwnerCode
   (code that a model proposed) is not enough. *)
SourceVaultTheKGRegisterAdapter[name_String, spec_Association] := Which[
  ! iTKGDirectQ[], iTKGRefused[iTKGActor[]],
  MemberQ[$iTKGBuiltinAdapters, name], <|"Status" -> "Refused", "Reason" -> "BuiltinName"|>,
  True, iTKGKeepAdapter[name, iTKGCheckAdapter[name, spec]]];
SourceVaultTheKGRegisterAdapter[___] := iTKGBadArg["name, spec"];

$iTKGNoState = <|"Adapters" -> <||>, "Log" -> <||>, "BuiltAtUTC" -> "", "Generation" -> 0|>;
iTKGState[] := With[{m = iTKGMemory[]}, Join[$iTKGNoState, If[KeyExistsQ[m, "State"], m["State"], Replace[iTKGDiskState[], None -> <||>]]]];
iTKGAdapterState[st_, a_] := With[{x = Lookup[st["Adapters"], a, None]}, If[AssociationQ[x], x, <|"Status" -> "NotRead", "Reason" -> ""|>]];

SourceVaultTheKGAdapters[] := With[{st = iTKGState[]}, KeyValueMap[Function[{a, s}, With[{x = iTKGAdapterState[st, a]},
  <|"Adapter" -> a, "Kinds" -> s["Kinds"], "Home" -> s["Home"], "Cost" -> s["Cost"], "Phase" -> s["Phase"], "Status" -> x["Status"], "Reason" -> x["Reason"],
    (* they would tell of a reading that changed the tier l only *)
    If[iTKGDirectQ[], <|"ReadAtUTC" -> Lookup[x, "ReadAtUTC", ""], "Seconds" -> Lookup[x, "Seconds", Missing["NotRead"]]|>, <|"ReadAtUTC" -> Missing["NotShown"], "Seconds" -> Missing["NotShown"]|>]|>]], $iTKGAdapters]];
SourceVaultTheKGAdapters[___] := iTKGBadArg["no argument"];

(* ---------------- 15. build (spec 10.3) ---------------- *)
(* {value, True when something went wrong on the way (a message, a Throw)} *)
iTKGRun[f_, args___] := Module[{val = $Failed, bad},
  bad = Quiet[Check[Catch[Catch[val = f[args]; False, _, True &]], True]];
  {val, bad =!= False}];
(* a function of the adapter a, inside the core -> {value, trouble, level}. level: what an adapter from outside has read while it ran
   (0. for the built-in ones, which give the level of every row themselves) *)
iTKGAskOne[a_, f_, args___] := Block[{$iTKGInCore = True}, Module[{x},
  If[MemberQ[$iTKGBuiltinAdapters, a] || ! iTKGDef[SourceVault`SourceVaultWithPrivacyScope], Return[Append[iTKGRun[f, args], 0.], Module]];
  x = SourceVault`SourceVaultWithPrivacyScope[iTKGRun[f, args]];
  If[AssociationQ[x] && MatchQ[Lookup[x, "Value", None], {_, _}], Append[x["Value"], iTKGPL[Lookup[x, "Privacy", 1.]]], {$Failed, True, 1.}]]];
iTKGRaise[rows_, pl_] := If[pl > 0. && ListQ[rows], Map[If[AssociationQ[#], Append[#, "PrivacyLevel" -> Max[pl, iTKGPL[Lookup[#, "PrivacyLevel", 1.]]]], #] &, rows], rows];

iTKGCacheRows[a_, t_] := Module[{m = Lookup[Lookup[iTKGMemory[], "Cache", <||>], Key[{a, t}], None], x},
  x = If[AssociationQ[m], m, If[StringQ[iTKGLocalRoot[]], iTKGReadWXF[iTKGLocalFile["Cache", a, t]], $Failed]];
  If[AssociationQ[x] && Lookup[x, "Version", 0] === 1 && Lookup[x, "Tier", ""] === t && ListQ[Lookup[x, "Nodes", 0]] && ListQ[Lookup[x, "Edges", 0]], KeyTake[x, {"Nodes", "Edges"}], None]];
(* the rows in a cache are shaped (part 1, 7) and are not shaped again: raise the "Version" when the shape of a row changes *)
(* both files, or nothing *)
iTKGCache[a_] := With[{c = iTKGCacheRows[a, "c"], l = iTKGCacheRows[a, "l"]}, If[AssociationQ[c] && AssociationQ[l], Merge[{c, l}, Apply[Join]], None]];

(* rows as an adapter gave them -> {shaped rows below 0.95, number of rows at or above it, number of rows that have no good form} *)
iTKGTakeRows[f_, rows_] := Module[{l = Replace[rows, Except[_List] -> {}], low, t, ok},
  low = Select[l, ! AssociationQ[#] || iTKGPL[Lookup[#, "PrivacyLevel", 1.]] < 0.95 &];
  t = f[Select[low, AssociationQ]]; ok = Select[t, AssociationQ];
  {Select[ok, #["PrivacyLevel"] < 0.95 &], Length[l] - Length[low] + Count[ok, _?(#["PrivacyLevel"] >= 0.95 &)], Length[low] - Length[ok]}];
iTKGTakeNodes[a_, home_, rows_] := iTKGTakeRows[Function[l, iTKGNodeRow[Join[<|"Home" -> home|>, #, <|"Adapter" -> a|>]] & /@ l], rows];
(* a store derives (D) or suggests (S); only the owner's log makes the layer O *)
iTKGTakeEdges[a_, rows_] := iTKGTakeRows[Function[l, Map[If[AssociationQ[#] && #["Layer"] === "O", iTKGBadArg["Layer"], #] &,
  iTKGEdgeRows[Join[#, <|"Provenance" -> Join[Replace[Lookup[#, "Provenance", <||>], Except[_Association] -> <||>], <|"Adapter" -> a|>]|>] & /@ l]]], rows];

(* one adapter -> <|"Entry" (for the result), "State", "Rows"|> *)
iTKGGather[a_String, o_Association, state_Association] := Module[{spec = $iTKGAdapters[a], old, prev = iTKGAdapterState[state, a], t0 = AbsoluteTime[], s, bad, opt, stamp, r, n, e, status, reason, warns, keep, slow = TrueQ[o["Slow"]], again, carried, above, seen, seen2},
  old = iTKGCache[a]; opt = Lookup[o["AdapterOptions"], a, <||>];
  (* the reading did not work: the rows of the last one stay, and it is said that they are old *)
  keep[why_] := <|"Entry" -> <|"Adapter" -> a, "Status" -> If[old === None, "Unavailable", "Stale"], "Reason" -> why, "Dropped" -> 0, "Read" -> False, "Warnings" -> {}|>,
    "State" -> Join[prev, <|"Status" -> If[old === None, "Unavailable", "Stale"], "Reason" -> why|>], "Rows" -> old|>;
  (* a Stamp that wants to know the options of the caller finds them here (the built-in adapters read no store when there are any) *)
  {s, bad, seen} = Block[{$iTKGStampOptions = opt}, iTKGAskOne[a, spec["Stamp"]]];
  If[s === $Failed, Return[keep["Error"]]];
  If[MissingQ[s], Return[keep[If[Length[s] >= 1 && iTKGKeyQ[s[[1]]], iTKGCut[s[[1]], 40], "Unavailable"]]]];
  stamp = iTKGExprKey[If[opt === <||>, s, {s, opt}]];
  (* "Slow": the rows hold what a slow reading found; "SlowStamp": the state of the store at the last slow reading that was complete *)
  again = TrueQ[o["Force"]] || old === None || Lookup[prev, "Stamp", ""] =!= stamp || (slow && Lookup[prev, "SlowStamp", ""] =!= stamp);
  If[! again, Return[<|"Entry" -> <|"Adapter" -> a, "Status" -> Lookup[prev, "ReadStatus", "OK"], "Reason" -> Lookup[prev, "ReadReason", ""], "Dropped" -> 0, "Read" -> False, "Warnings" -> {}|>,
    "State" -> Join[prev, <|"Status" -> Lookup[prev, "ReadStatus", "OK"], "Reason" -> Lookup[prev, "ReadReason", ""]|>], "Rows" -> old|>]];
  {r, bad, seen2} = iTKGAskOne[a, spec["Read"], <|"TierCeiling" -> 0.95, "Slow" -> slow, "Options" -> opt|>];
  If[! AssociationQ[r], Return[keep["Error"]]];
  status = Lookup[r, "Status", None]; reason = iTKGCut[iTKGStr[Lookup[r, "Reason", ""]], 40];
  If[status === "Unavailable", Return[keep[If[reason === "", "Unavailable", reason]]]];
  If[! MemberQ[{"OK", "Partial"}, status], Return[keep["Error"]]];
  seen = Max[seen, seen2];
  n = iTKGTakeNodes[a, spec["Home"], iTKGRaise[Lookup[r, "Nodes", {}], seen]]; e = iTKGTakeEdges[a, iTKGRaise[Lookup[r, "Edges", {}], seen]];
  warns = Join[Select[Replace[Lookup[r, "Warnings", {}], Except[_List] -> {}], StringQ[#] || AssociationQ[#] &],
    If[bad, {<|"Warning" -> "MessageInRead"|>}, {}], If[n[[3]] + e[[3]] > 0, {<|"Warning" -> "BadRow", "Count" -> n[[3]] + e[[3]]|>}, {}]];
  (* rows at or above the ceiling that the adapter itself left out count as dropped, too *)
  above = Total[Cases[warns, w_Association /; Lookup[w, "Warning", ""] === "AboveCeiling" :> Replace[Lookup[w, "Count", 1], Except[_Integer?NonNegative] -> 1]]];
  (* the slow part was skipped this time: what an earlier slow reading found stays (not from a cache that can hold old rows: iTKGDoubtful),
     and the adapter stays "Partial" *)
  carried = reason === "SlowSkipped" && ! slow && TrueQ[Lookup[prev, "Slow", False]] && Lookup[prev, "Stamp", ""] =!= "" && AssociationQ[old];
  (* only the types that the quick reading does not make itself: a hyperedge of those that is gone is gone *)
  If[carried, With[{have = Union[#["Type"] & /@ e[[1]]]}, e[[1]] = Join[e[[1]], Select[old["Edges"], ! MemberQ[have, #["Type"]] &]]]];
  <|"Entry" -> <|"Adapter" -> a, "Status" -> status, "Reason" -> reason, "Dropped" -> n[[2]] + e[[2]] + above, "Read" -> True, "Warnings" -> warns|>,
    "State" -> <|"Stamp" -> stamp, "Slow" -> slow || carried, "SlowStamp" -> Which[slow, If[status === "OK", stamp, ""], carried, Lookup[prev, "SlowStamp", ""], True, ""], "Status" -> status, "Reason" -> reason, "ReadStatus" -> status, "ReadReason" -> reason,
      "Seconds" -> Round[AbsoluteTime[] - t0, 0.01], "ReadAtUTC" -> iTKGUTC[iTKGNow[]]|>,
    "Rows" -> <|"Nodes" -> n[[1]], "Edges" -> e[[1]]|>|>];

If[! AssociationQ[$iTKGStampOptions], $iTKGStampOptions = <||>];

(* which of the hyperedges may lie in a file of tier c: the row is below 0.5 and every member is there. An adapter does not know the
   level of the nodes of the others, so a low row can name a node that is above; such a row belongs to the files of tier l. *)
iTKGLowEdges[nodes_List, edges_List] := Module[{known, low, ok, pend},
  known = AssociationThread[Flatten[Function[r, {r["Id"],
      If[r["Kind"] === "Notebook", Map[If[StringStartsQ[#, "nbpath:"], iTKGMakeId["NotebookByPathHash", StringDrop[#, 7]], If[StringStartsQ[#, "nbid:"], iTKGMakeId["NotebookById", StringDrop[#, 5]], Nothing]] &, r["Aliases"]], {}]}] /@
        Select[nodes, #["PrivacyLevel"] < 0.5 &]], True];
  low = ConstantArray[False, Length[edges]];
  pend = Flatten[Position[edges, _?(#["PrivacyLevel"] < 0.5 &), {1}, Heads -> False]];
  While[pend =!= {},
    ok = Map[AllTrue[edges[[#]]["Members"], KeyExistsQ[known, #["Id"]] &] &, pend];
    If[! MemberQ[ok, True], Break[]];
    low[[Pick[pend, ok]]] = True;
    known = Join[known, AssociationThread[Map[edges[[#]]["Id"] &, Pick[pend, ok]], True]];
    pend = Pick[pend, ok, False]];
  low];
iTKGSortRows[rows_List] := SortBy[rows, #["Id"] &];
(* <|adapter -> rows|> -> <|{adapter, tier} -> the content of the cache file|>. A row of a thing that another adapter puts at or above 0.5
   goes to the files of tier l. *)
iTKGSplitCaches[rows_Association] := Module[{nodes, edges, flags, sizes, parts, level, lowQ},
  nodes = Join @@ (#["Nodes"] & /@ Values[rows]); edges = Join @@ (#["Edges"] & /@ Values[rows]);
  If[rows === <||>, Return[<||>]];
  level = iTKGThingPL[nodes]; lowQ[r_] := level[iTKGThing[r]] < 0.5;
  flags = iTKGLowEdges[Select[nodes, lowQ], edges]; sizes = Length[#["Edges"]] & /@ Values[rows];
  parts = AssociationThread[Keys[rows], TakeList[flags, sizes]];
  Association[KeyValueMap[Function[{a, r}, Module[{f = parts[a], q = Map[lowQ, r["Nodes"]], make},
    make[t_, ns_, es_] := {a, t} -> <|"Version" -> 1, "Adapter" -> a, "Tier" -> t, "Nodes" -> iTKGSortRows[ns], "Edges" -> iTKGSortRows[es]|>;
    {make["c", Pick[r["Nodes"], q], Pick[r["Edges"], f]], make["l", Pick[r["Nodes"], q, False], Pick[r["Edges"], f, False]]}]], rows]]];

(* does the event speak only of things that are in the projection? *)
iTKGEventRefs[e_] := If[KeyExistsQ[e, "Members"], #["Id"] & /@ e["Members"], {e["Edge"]}];
iTKGKnownQ[proj_, id_] := KeyExistsQ[proj["Ix"], Lookup[proj["Alias"], id, id]];
iTKGEventSeenQ[proj_, e_] := AllTrue[iTKGEventRefs[e], iTKGKnownQ[proj, #] &];

(* one tier -> {projection, manifest}. It is given the rows of its own caches and folds its own log files only. *)
iTKGMakeTier[t_, caches_] := Module[{rows = Values[caches], fold = iTKGFold[t], res, proj, count, names, manifest},
  res = iTKGResolveRows[Catenate[#["Nodes"] & /@ rows], Catenate[#["Edges"] & /@ rows], t, fold["Edges"]];
  res = iTKGApplyNotes[res, fold["Notes"]];
  proj = iTKGPack[res];
  count[l_] := Counts[l];
  names = {count[#["Adapter"] & /@ res["Nodes"]], count[Lookup[#["Provenance"], "Adapter", "thekg"] & /@ res["Edges"]]};
  manifest = <|"Tier" -> t, "N" -> proj["N"], "M" -> proj["M"], "ContentKey" -> proj["ContentKey"], "TextKey" -> proj["TextKey"],
    "ByAdapter" -> Association[# -> <|"Nodes" -> Lookup[names[[1]], #, 0], "Edges" -> Lookup[names[[2]], #, 0]|> & /@ Union @@ (Keys /@ names)],
    (* tier c counts only the events on things that it can see *)
    "Log" -> If[t === "c", Join[fold["Counts"], <|"Events" -> Count[fold["Events"], _?(iTKGEventSeenQ[proj, #] &)]|>], fold["Counts"]]|>;
  If[t === "l", manifest["Lost"] = Count[res["Lost"], _?(#["Layer"] === "O" && #["Status"] =!= "Retracted" &)]];
  {proj, manifest}];

iTKGSameQ[old_, new_] := AssociationQ[old] && old["ContentKey"] === new["ContentKey"] && old["TextKey"] === new["TextKey"] &&
  iTKGExprKey[{old["Alias"], old["Warnings"]}] === iTKGExprKey[{new["Alias"], new["Warnings"]}];

If[! AssociationQ[$iTKGProj], $iTKGProj = <||>];
iTKGHold[t_, stamp_, proj_] := ($iTKGProj[t] = {stamp, proj}; $iTKGAliasTable[t] = proj["Alias"]; proj);
iTKGForget[t_] := ($iTKGProj = KeyDrop[$iTKGProj, t]; $iTKGAliasTable = KeyDrop[$iTKGAliasTable, t];);

(* can this process write the local folder? *)
iTKGWritableQ[] := Module[{r = iTKGLocalRoot[], p},
  If[! StringQ[r] || ! iTKGMakeDir[FileNameJoin[{r, "state"}]], Return[False]];
  p = FileNameJoin[{r, "state", "probe-" <> StringTake[StringDelete[CreateUUID[], "-"], 8]}];
  TrueQ[iTKGWriteBytes[p, ByteArray[{1}]]] && (Quiet[DeleteFile[p]]; True)];

(* One build at a time on this machine (spec 10.5): a folder, for only one process can make it. In it: whose it is, and when that build
   last gave a sign of life. A lock without a sign for 15 minutes was left behind. *)
$iTKGLockSeconds = 900;
iTKGLockDir[] := FileNameJoin[{iTKGLocalRoot[], "state", "build.lock"}];
iTKGLockFile[] := FileNameJoin[{iTKGLockDir[], "owner.json"}];
iTKGLockOwner[] := Module[{k = 0, j},
  While[! AssociationQ[j = iTKGReadJSON[iTKGLockFile[]]] && k < 5 && FileExistsQ[iTKGLockFile[]], k++; Pause[0.05]];
  If[AssociationQ[j], j, <||>]];
iTKGLockMineQ[token_] := Lookup[iTKGLockOwner[], "Token", None] === token;
iTKGLockSign[a_] := TrueQ[iTKGWriteBytes[iTKGLockFile[], iTKGJSONBytes[Append[a, "AtUnix" -> UnixTime[]]]]];
(* False: the lock is not ours any more *)
iTKGLockTouch[token_] := With[{o = iTKGLockOwner[]}, Lookup[o, "Token", None] === token && (iTKGLockSign[o]; True)];
iTKGLockAge[] := With[{t = Lookup[iTKGLockOwner[], "AtUnix", None]},
  Abs[UnixTime[] - If[NumberQ[t], t, Quiet @ Check[UnixTime[FileDate[iTKGLockDir[], "Modification"]], UnixTime[]]]]];
iTKGLockDrop[] := Module[{k = 0}, While[DirectoryQ[iTKGLockDir[]] && k < 5, k++; Quiet @ DeleteDirectory[iTKGLockDir[], DeleteContents -> True]; If[DirectoryQ[iTKGLockDir[]], Pause[0.1]]]];
(* the token of the lock | None *)
iTKGLockTake[] := Module[{token = StringDelete[CreateUUID[], "-"], make},
  make[] := StringQ[Quiet @ Check[CreateDirectory[iTKGLockDir[]], $Failed]];
  If[! make[],
    If[iTKGLockAge[] <= $iTKGLockSeconds, Return[None]];
    iTKGLockDrop[];
    If[! make[], Return[None]]];
  If[iTKGLockSign[<|"Token" -> token, "Pid" -> $ProcessID, "StartedUTC" -> iTKGUTC[AbsoluteTime[]]|>], token, iTKGLockDrop[]; None]];

Options[SourceVaultTheKGBuild] = {"Adapters" -> All, "Slow" -> False, "Force" -> False, "AdapterOptions" -> <||>, "GiveUp" -> False};
SourceVaultTheKGBuild[opts___] := Module[{o = iTKGOpts[SourceVaultTheKGBuild, {opts}], actor = iTKGActor[], sel, disk, token = None},
  If[! AssociationQ[o], Return[o]];
  If[! AssociationQ[o["AdapterOptions"]], Return[iTKGBadArg["AdapterOptions"]]];
  If[! BooleanQ[o["GiveUp"]], Return[iTKGBadArg["GiveUp"]]];
  If[! MemberQ[$iTKGOwnerActors, actor] || (o["GiveUp"] && ! iTKGDirectQ[]), Return[iTKGRefused[actor]]];
  sel = Replace[o["Adapters"], {All | Automatic -> Keys[$iTKGAdapters], None -> {}, s_String -> {s}}];
  If[! ListQ[sel] || ! SubsetQ[Keys[$iTKGAdapters], sel], Return[iTKGBadArg["Adapters"]]];
  sel = DeleteDuplicates[sel]; disk = iTKGWritableQ[];
  (* a build that stays in the memory needs no lock *)
  WithCleanup[token = If[disk, iTKGLockTake[], "Memory"],
    If[token === None, $iTKGBusy, iTKGBuildNow[o, sel, disk, token]],
    If[token =!= None,
      If[disk && iTKGLockMineQ[token], iTKGLockDrop[]];
      Scan[If[iTKGCallQ[Lookup[$iTKGAdapters[#], "Done", None]], iTKGAskOne[#, $iTKGAdapters[#]["Done"]]] &, sel]]]];
$iTKGBusy = <|"Status" -> "Busy", "Tiers" -> <||>, "Adapters" -> {}|>;

(* the adapters whose cache can hold old rows: they were not read since a build that did not end (it leaves the Stamp "", which only a reading
   replaces), or the state of their cache is lost; and those that were read, or have a file, but whose cache cannot be read. As long as there
   is one, the state stays "Incomplete". No rows in the cache is no reason to trust it: the row that puts a thing at 0.6 can be the one that
   was not written. *)
iTKGDoubtful[all_, rows_] := Select[Union[Keys[$iTKGAdapters], Keys[all], Keys[rows], iTKGCacheNames[]], With[{s = Lookup[iTKGAdapterState[<|"Adapters" -> all|>, #], "Stamp", None]},
  s === "" || If[KeyExistsQ[rows, #], s === None, s =!= None || iTKGCacheFileQ[#]]] &];
(* the adapters that have a file in the cache: when the state is lost, one that is not registered is known by its files alone (a folder is no cache) *)
iTKGCacheNames[] := If[StringQ[iTKGLocalRoot[]], Union @@ StringCases[FileNameTake /@ Select[FileNames["*.wxf", DirectoryName[iTKGLocalFile["Cache", "a", "c"]]], ! DirectoryQ[#] &],
  RegularExpression["^(" <> $iTKGNameForm <> ")-[cl]\\.wxf$"] -> "$1"], {}];
iTKGCacheFileQ[a_] := StringQ[iTKGLocalRoot[]] && AnyTrue[{"c", "l"}, FileExistsQ[iTKGLocalFile["Cache", a, #]] &];
(* does writing these bytes change a file of the cache? (no file and no rows: no) *)
iTKGCacheMovesQ[{a_, t_}, c_, b_] := With[{p = iTKGLocalFile["Cache", a, t]}, (FileExistsQ[p] || c["Nodes"] =!= {} || c["Edges"] =!= {}) && iTKGReadBytes[p] =!= b];
(* the build itself, inside the lock *)
iTKGBuildNow[o_, sel_, disk_, token_] := Module[{mark = iTKGDiskMark[], state = iTKGState[], now, got, new, rows, caches, logs, made, written = <|"c" -> False, "l" -> False|>, tiers, entries, ok = True, putQ, st, all, gone, half, bytes, risk},
  (* 1. gather *)
  got = AssociationMap[(If[disk, iTKGLockTouch[token]]; iTKGGather[#, o, state]) &, sel];
  (* what was not read this time is taken as it is on the disk now, not as it was at the start *)
  now = iTKGState[];
  new = Association[KeyValueMap[Function[{a, g}, If[g["Entry"]["Read"] || iTKGAdapterState[now, a] === iTKGAdapterState[state, a], a -> g["State"], Nothing]], got]];
  rows = AssociationMap[If[KeyExistsQ[got, #] && got[#]["Entry"]["Read"], got[#]["Rows"], Replace[iTKGCache[#], None :> If[KeyExistsQ[got, #], got[#]["Rows"], None]]] &,
    Union[Keys[$iTKGAdapters], Keys[now["Adapters"]], iTKGCacheNames[]]];
  rows = KeySort[Select[rows, AssociationQ]]; all = Join[now["Adapters"], new];
  (* one that is not registered any more cannot be read again. Its rows can be what keeps a thing at 0.5 or above, so only the owner gives it
     up ("GiveUp", asked for in person); until then the mark stays. A built-in one is never given up: reading the file registers it again *)
  risk = iTKGDoubtful[all, rows]; gone = If[o["GiveUp"], Select[Complement[risk, Keys[$iTKGAdapters]], ! iTKGBuiltinQ[#] &], {}]; rows = KeyDrop[rows, gone]; all = KeyDrop[all, gone]; risk = Complement[risk, gone]; half = risk =!= {};
  caches = iTKGSplitCaches[rows];
  (* 2. put together: tier c is given the rows of the caches of tier c alone *)
  logs = <|"c" -> iTKGLogHash["c"], "l" -> iTKGLogHash["l"]|>;
  made = <|"c" -> iTKGMakeTier["c", KeySelect[caches, Last[#] === "c" &]], "l" -> iTKGMakeTier["l", caches]|>;
  state = Join[KeyDrop[now, "Incomplete"], <|"v" -> 1, "BuiltAtUTC" -> iTKGUTC[iTKGNow[]], "Log" -> logs, "Adapters" -> KeySort[all]|>, If[half, <|"Incomplete" -> True|>, <||>]];
  (* 3. write. The state says first that the files are incomplete, and which adapters have to be read again: those that were read now, those
     that had to be already, and those whose files change (a row on its way from one file to the other can get lost). Only when all is
     written it says what is there. A file that fails does not keep the others from being written. *)
  If[disk,
    If[! iTKGLockTouch[token], Return[$iTKGBusy]];
    putQ[p_, b_] := iTKGPutBytes[p, b] =!= False; bytes = BinarySerialize /@ caches;
    risk = Union[risk, Select[Keys[got], got[#]["Entry"]["Read"] && got[#]["Rows"] =!= <|"Nodes" -> {}, "Edges" -> {}|> &],
      First /@ Select[Keys[caches], iTKGCacheMovesQ[#, caches[#], bytes[#]] &]];
    ok = putQ[iTKGLocalFile["State"], iTKGJSONBytes[Join[now, <|"v" -> 1, "Incomplete" -> True,
      "Adapters" -> Join[state["Adapters"], Map[Join[#, <|"Stamp" -> "", "SlowStamp" -> "", "Status" -> "Stale", "Reason" -> "WriteFailed"|>] &, KeyTake[state["Adapters"], risk]]]|>]]];
    If[ok,
      $iTKGMem = <||>;
      (* a file that stays here is found again by the next build, and the mark is back *)
      Quiet[DeleteFile[Select[Flatten[Outer[iTKGLocalFile["Cache", #1, #2] &, gone, {"c", "l"}]], FileExistsQ]]];
      ok = And @@ KeyValueMap[putQ[iTKGLocalFile["Cache", Sequence @@ #1], #2] &, bytes];
      KeyValueMap[Function[{t, m}, Module[{p = iTKGLocalFile["Proj", t], w},
        w = If[iTKGSameQ[iTKGLoadProjection[t], First[m]], "Same", iTKGWriteBytes[p, BinarySerialize[First[m]]]];
        written[t] = w === True;
        If[w === True, iTKGHold[t, iTKGProjStamp[p], First[m]]];
        w = {w =!= False, putQ[iTKGLocalFile["Manifest", t], iTKGJSONBytes[Last[m]]]};
        ok = ok && And @@ w]], made];
      ok = ok && putQ[iTKGLocalFile["State"], iTKGJSONBytes[Append[state, "Generation" -> now["Generation"] + 1]]]],
    (* no place to write: everything stays in the memory of this kernel, never in the synchronized folder *)
    $iTKGMem = <|"Root" -> iTKGLocalRoot[], "Disk" -> mark, "Cache" -> caches, "State" -> state, "Proj" -> (First /@ made), "Manifest" -> (Last /@ made)|>];
  tiers = If[iTKGTierFor["l"] === "l", {"c", "l"}, {"c"}];
  entries = Map[Function[a, Module[{e = got[a]["Entry"], q = Map[Lookup[caches, Key[{a, #}], <|"Nodes" -> {}, "Edges" -> {}|>] &, tiers]},
    st = got[a]["State"];
    <|"Adapter" -> a, "Status" -> e["Status"], "Reason" -> e["Reason"], "Nodes" -> Total[Length[#["Nodes"]] & /@ q], "Edges" -> Total[Length[#["Edges"]] & /@ q],
      "Dropped" -> If[Length[tiers] === 2, e["Dropped"], Missing["NotShown"]], "Seconds" -> Lookup[st, "Seconds", 0.], "Read" -> e["Read"],
      "Warnings" -> If[Length[tiers] === 2, e["Warnings"], {}]|>]], sel];
  <|"Status" -> Which[! disk, "MemoryOnly", ! ok, "WriteFailed", ! half && AllTrue[entries, #["Status"] === "OK" &], "OK", True, "Partial"],
    "Tiers" -> AssociationMap[<|KeyTake[First[made[#]], {"N", "M", "ContentKey"}], "Written" -> written[#]|> &, tiers], "Adapters" -> entries, "Incomplete" -> TrueQ[Lookup[iTKGState[], "Incomplete", False]],
    (* when not even the state could be written they are still there *)
    "GivenUp" -> Complement[gone, Keys[iTKGState[]["Adapters"]]]|>];

(* A build that did not end (or is writing now) can have left old rows in a file, at levels that are not theirs any more. Until one has ended
   there is nothing built for anybody but the owner's direct evaluation; nor when the state cannot be read (a folder that is not visible is
   Missing["NotVisible"], later). *)
iTKGHeldBackQ[] := ! iTKGDirectQ[] && With[{m = iTKGMemory[]}, With[{s = If[KeyExistsQ[m, "Proj"], m["State"], iTKGDiskState[]]},
  If[AssociationQ[s], TrueQ[Lookup[s, "Incomplete", False]], iTKGVisibleQ[iTKGLocalRoot[]]]]];
(* the projection of a tier for the inside of the KG: no privacy level is recorded *)
iTKGProjection[t : ("c" | "l")] := If[iTKGHeldBackQ[], Missing["NotBuilt"], iTKGLoadProjection[t]];
(* for the build itself: as it is *)
iTKGLoadProjection[t_] := Module[{m = iTKGMemory[], root = iTKGLocalRoot[], p, st, h, x},
  If[KeyExistsQ[m, "Proj"], Return[iTKGHold[t, None, m["Proj"][t]]]];
  If[! iTKGVisibleQ[root], iTKGForget[t]; Return[Missing["NotVisible"]]];
  p = iTKGLocalFile["Proj", t]; st = iTKGProjStamp[p]; h = Lookup[$iTKGProj, t, None];
  If[st === None, iTKGForget[t]; Return[Missing["NotBuilt"]]];
  If[ListQ[h] && First[h] === st, Return[Last[h]]];
  x = iTKGReadWXF[p];
  If[AssociationQ[x] && Lookup[x, "Version", 0] === 1 && Lookup[x, "Tier", ""] === t && AssociationQ[Lookup[x, "Ix", None]], iTKGHold[t, st, x],
    iTKGForget[t]; Missing["NotBuilt"]]];
iTKGManifest[t_] := Module[{m = iTKGMemory[], j},
  j = If[KeyExistsQ[m, "Manifest"], m["Manifest"][t], If[iTKGVisibleQ[iTKGLocalRoot[]], iTKGReadJSON[iTKGLocalFile["Manifest", t]], $Failed]];
  If[AssociationQ[j], j, None]];

iTKGUnread[st_] := Module[{l = Map[Append[iTKGAdapterState[st, #], "Adapter" -> #] &, Union[Keys[$iTKGAdapters], Keys[st["Adapters"]]]]},
  Map[<|"Adapter" -> #["Adapter"], "Status" -> #["Status"], "Reason" -> If[#["Reason"] === "", #["Status"], #["Reason"]]|> &, Select[l, #["Status"] =!= "OK" &]]];
SourceVaultTheKGStatus[] := Module[{tiers = If[iTKGTierFor["l"] === "l", {"c", "l"}, {"c"}], st = iTKGState[], ms, un, built},
  ms = If[iTKGHeldBackQ[], <||>, Select[AssociationMap[iTKGManifest, tiers], AssociationQ]]; un = iTKGUnread[st]; built = Length[ms] === Length[tiers];
  <|"Built" -> built, "Incomplete" -> TrueQ[Lookup[st, "Incomplete", False]], "Generation" -> If[iTKGDirectQ[], st["Generation"], Missing["NotShown"]], "Tiers" -> Map[KeyTake[#, {"N", "M", "ContentKey", "TextKey"}] &, ms], "Unread" -> un, "Stale" -> (#["Adapter"] & /@ Select[un, #["Status"] === "Stale" &]),
    "LogNewer" -> built && Lookup[st["Log"], Last[tiers], ""] =!= iTKGLogHash[Last[tiers]],
    "Lexical" -> AssociationMap[iTKGVisibleQ[iTKGLocalRoot[]] && FileExistsQ[iTKGLocalFile["Lexical", #]] &, tiers],
    "LocalRoot" -> Which[! iTKGVisibleQ[iTKGLocalRoot[]], Missing["NotVisible"], iTKGDirectQ[], iTKGLocalRoot[], True, Missing["NotShown"]],
    (* :PolicyWaiver: PRIV-LEVEL-LITERAL states, counts and hashes of the tiers that the caller may use; no label, no Id *)
    "BuiltAtUTC" -> st["BuiltAtUTC"], "PrivacyLevel" -> 0.|>];
SourceVaultTheKGStatus[___] := iTKGBadArg["no argument"];

SourceVaultTheKGProjection[tier : ("c" | "l")] := With[{p = iTKGProjection[iTKGTierFor[tier]]},
  If[AssociationQ[p], iTKGExit[p, Max[0., p["Node"]["PL"], p["Edge"]["PL"], p["Edge"]["SummaryPL"]]], p]];
SourceVaultTheKGProjection[___] := iTKGBadArg["tier"];

(* ---------------- 16. reading (spec 19). Every function takes "Tier" and "MaxPL"; every result leaves through iTKGExit. ---------------- *)
$iTKGReadOptions = {"Tier" -> "c", "MaxPL" -> Automatic};
(* the options, with "Proj", the tier the caller may have, and "MaxPL" as a number | Failure | Missing["NotBuilt" | "NotVisible"] *)
iTKGAsk[f_, args_List] := Module[{o = iTKGOpts[f, args], t, p, mp},
  If[! AssociationQ[o], Return[o]];
  If[! MemberQ[{"c", "l"}, o["Tier"]], Return[iTKGBadArg["Tier"]]];
  mp = o["MaxPL"];
  mp = Which[mp === Automatic, 1., NumericQ[mp] && TrueQ[0 <= mp <= 1], N[mp], True, Return[iTKGBadArg["MaxPL"], Module]];
  If[! iTKGLimitQ[Lookup[o, "Limit", 0]], Return[iTKGBadArg["Limit"]]];
  Do[If[! iTKGFilterQ[k, Lookup[o, k, All]], Return[iTKGBadArg[k], Module]], {k, {"Kind", "Type", "Layer", "Tag"}}];
  t = iTKGTierFor[o["Tier"]]; p = iTKGProjection[t];
  If[AssociationQ[p], Join[o, <|"Tier" -> t, "MaxPL" -> mp, "Proj" -> p|>], p]];
iTKGFilterQ[_, All] := True;
iTKGFilterQ[k_, s_String] := iTKGFilterQ[k, {s}];
iTKGFilterQ[k_, l_List] := With[{names = Switch[k, "Kind", $iTKGKinds, "Type", $iTKGTypes, "Layer", $iTKGLayers, _, None]}, If[names === None, AllTrue[l, StringQ], SubsetQ[names, l]]];
iTKGFilterQ[_, _] := False;
iTKGNames[s_String] := {s};
iTKGNames[x_] := x;

(* the rows of an Id in a projection: 1..N nodes, N+1..N+M hyperedges; 0 when it is not there *)
iTKGRowOf[p_, id_] := With[{i = iTKGIdIn[id, {p["Tier"]}]}, If[StringQ[i], Lookup[p["Ix"], i, 0], 0]];

(* the text of the row without the label and the tags that were joined to it (iTKGRowText) *)
iTKGOwnText[text_, label_, tags_] := Module[{t = text, g = StringJoin[Riffle[tags, " "]]},
  If[label =!= "", t = StringDrop[t, Min[StringLength[t], StringLength[label] + 1]]];
  If[g =!= "", t = StringDrop[t, -Min[StringLength[t], StringLength[g] + 1]]];
  t];
(* Id -> its aliases; made once per projection *)
$iTKGBackAlias = <||>;
iTKGAliasesOf[p_, id_] := Module[{t = p["Tier"], h},
  h = Lookup[$iTKGBackAlias, t, {None, <||>}];
  If[First[h] =!= p["Alias"], h = {p["Alias"], GroupBy[Normal[p["Alias"]], Last -> First]}; $iTKGBackAlias[t] = h];
  Lookup[Last[h], id, {}]];
iTKGNodeAt[p_, i_] := With[{q = p["Node"], c = p["Codes"], id = p["Ids"][[i]]},
  <|"Id" -> id, "Kind" -> c["Kind"][[q["Kind"][[i]]]], "Home" -> c["Home"][[q["Home"][[i]]]], "Label" -> q["Label"][[i]],
    "Text" -> iTKGOwnText[p["Text"][[i]], q["Label"][[i]], q["Tags"][[i]]], "Surface" -> q["Surface"][[i]], "Date" -> iTKGIso[q["Date"][[i]]],
    "PrivacyLevel" -> q["PL"][[i]], "Tags" -> q["Tags"][[i]], "Adapter" -> c["Adapter"][[q["Adapter"][[i]]]], "Ref" -> q["Ref"][[i]], "Aliases" -> iTKGAliasesOf[p, id]|>];
(* a hyperedge without its members; a summary above mp is blank *)
iTKGEdgeAt[p_, m_, mp_] := With[{q = p["Edge"], c = p["Codes"]}, With[{show = q["SummaryPL"][[m]] <= mp && q["Summary"][[m]] =!= ""},
  <|"Id" -> p["Ids"][[p["N"] + m]], "Type" -> c["Type"][[q["Type"][[m]]]], "Directed" -> q["Directed"][[m]], "Label" -> q["Label"][[m]],
    "Summary" -> If[show, q["Summary"][[m]], ""], "Tags" -> q["Tags"][[m]], "T0" -> q["T0"][[m]], "T1" -> q["T1"][[m]], "Weight" -> q["Weight"][[m]],
    "Layer" -> c["Layer"][[q["Layer"][[m]]]], "Basis" -> c["Basis"][[q["Basis"][[m]]]], "Status" -> c["Status"][[q["Status"][[m]]]], "Provenance" -> q["Provenance"][[m]],
    "PrivacyLevel" -> q["PL"][[m]], "SummaryPL" -> If[show, q["SummaryPL"][[m]], q["PL"][[m]]], "Key" -> q["Key"][[m]], "Size" -> q["Size"][[m]]|>]];
iTKGMemberAt[p_, j_, named_] := Module[{q = p["Inc"], v, n = p["N"], row},
  v = q["Member"][[j]];
  row = <|"Id" -> p["Ids"][[v]], "Role" -> p["Codes"]["Role"][[q["Role"][[j]]]], "Dir" -> {"none", "tail", "head"}[[q["Dir"][[j]] + 1]], "Pos" -> q["Pos"][[j]],
    "Up" -> q["Up"][[j]], "Down" -> q["Down"][[j]]|>;
  If[! named, Return[row]];
  Join[row, If[v <= n, <|"Label" -> p["Node"]["Label"][[v]], "Kind" -> p["Codes"]["Kind"][[p["Node"]["Kind"][[v]]]], "PrivacyLevel" -> p["Node"]["PL"][[v]]|>,
    <|"Label" -> p["Edge"]["Label"][[v - n]], "Kind" -> p["Codes"]["Type"][[p["Edge"]["Type"][[v - n]]]], "PrivacyLevel" -> p["Edge"]["PL"][[v - n]]|>]]];
(* the highest level of what is shown *)
iTKGTopPL[rows_List] := Max[0., Function[r, {Lookup[r, "PrivacyLevel", 0.], Lookup[r, "SummaryPL", 0.]}] /@ rows];
iTKGOut[rows_List] := iTKGExit[rows, iTKGTopPL[rows]];
iTKGOut[row_Association] := iTKGExit[row, iTKGTopPL[{row}]];

Options[SourceVaultTheKGNode] = $iTKGReadOptions;
SourceVaultTheKGNode[id : (_String | _Integer | _Association), opts___] := Module[{o = iTKGAsk[SourceVaultTheKGNode, {opts}], p, i},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"]; i = iTKGRowOf[p, id];
  If[1 <= i <= p["N"] && p["Node"]["PL"][[i]] <= o["MaxPL"], iTKGOut[iTKGNodeAt[p, i]], Missing["NotFound"]]];
SourceVaultTheKGNode[___] := iTKGBadArg["id, options"];

iTKGWithTag[rows_, tags_, All] := rows;
iTKGWithTag[rows_, tags_, want_] := With[{w = iTKGNames[want]}, Select[rows, IntersectingQ[tags[[#]], w] &]];
iTKGWithCode[rows_, codes_, names_, All] := rows;
iTKGWithCode[rows_, codes_, names_, want_] := With[{w = iTKGNames[want]}, Select[rows, MemberQ[w, names[[codes[[#]]]]] &]];

Options[SourceVaultTheKGNodes] = Join[$iTKGReadOptions, {"Kind" -> All, "Tag" -> All, "Limit" -> Infinity}];
SourceVaultTheKGNodes[opts___] := Module[{o = iTKGAsk[SourceVaultTheKGNodes, {opts}], p, q, is},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"]; q = p["Node"];
  is = Pick[Range[p["N"]], UnitStep[o["MaxPL"] - q["PL"]], 1];
  is = iTKGWithTag[iTKGWithCode[is, q["Kind"], p["Codes"]["Kind"], o["Kind"]], q["Tags"], o["Tag"]];
  is = Take[is[[Ordering[-q["Date"][[is]]]]], UpTo[o["Limit"]]];
  iTKGOut[iTKGNodeAt[p, #] & /@ is]];

(* the hyperedges of ms that pass the filters; those that were withdrawn are left out *)
iTKGEdgeFilter[p_, ms_, o_] := Module[{q = p["Edge"], r},
  r = Select[ms, q["PL"][[#]] <= o["MaxPL"] && q["Status"][[#]] <= 2 &];
  r = iTKGWithCode[iTKGWithCode[r, q["Type"], p["Codes"]["Type"], o["Type"]], q["Layer"], p["Codes"]["Layer"], Lookup[o, "Layer", All]];
  iTKGWithTag[r, q["Tags"], Lookup[o, "Tag", All]]];
iTKGStarts[p_] := Prepend[Accumulate[p["Edge"]["Size"]], 0];

Options[SourceVaultTheKGEdge] = Join[$iTKGReadOptions, {"MemberLimit" -> 50, "MemberOffset" -> 0}];
SourceVaultTheKGEdge[id : (_String | _Association), opts___] := Module[{o = iTKGAsk[SourceVaultTheKGEdge, {opts}], p, m, row, from, n},
  If[! AssociationQ[o], Return[o]];
  If[! iTKGLimitQ[o["MemberLimit"]] || ! (IntegerQ[o["MemberOffset"]] && o["MemberOffset"] >= 0), Return[iTKGBadArg["MemberLimit, MemberOffset"]]];
  p = o["Proj"]; m = iTKGRowOf[p, id] - p["N"];
  If[m < 1 || p["Edge"]["PL"][[m]] > o["MaxPL"], Return[Missing["NotFound"]]];
  row = iTKGEdgeAt[p, m, o["MaxPL"]]; from = iTKGStarts[p][[m]]; n = Min[row["Size"], o["MemberOffset"] + o["MemberLimit"]];
  iTKGOut[Join[row, <|"MemberOffset" -> o["MemberOffset"], "Members" -> Table[iTKGMemberAt[p, from + j, True], {j, o["MemberOffset"] + 1, n}]|>]]];
SourceVaultTheKGEdge[___] := iTKGBadArg["id, options"];

Options[SourceVaultTheKGEdges] = Join[$iTKGReadOptions, {"Type" -> All, "Tag" -> All, "Layer" -> All, "Limit" -> Infinity}];
SourceVaultTheKGEdges[opts___] := Module[{o = iTKGAsk[SourceVaultTheKGEdges, {opts}], p, ms, from},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"]; ms = Take[iTKGEdgeFilter[p, Range[p["M"]], o], UpTo[o["Limit"]]]; from = iTKGStarts[p];
  iTKGOut[Map[Append[iTKGEdgeAt[p, #, o["MaxPL"]], "Members" -> Table[iTKGMemberAt[p, j, False], {j, from[[#]] + 1, from[[# + 1]]}]] &, ms]]];

Options[SourceVaultTheKGIncident] = Options[SourceVaultTheKGEdges];
SourceVaultTheKGIncident[id : (_String | _Integer | _Association), opts___] := Module[{o = iTKGAsk[SourceVaultTheKGIncident, {opts}], p, i, js, at},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"]; i = iTKGRowOf[p, id];
  If[i === 0 || If[i <= p["N"], p["Node"]["PL"][[i]], p["Edge"]["PL"][[i - p["N"]]]] > o["MaxPL"], Return[Missing["NotFound"]]];
  js = Pick[Range[Length[p["Inc"]["Member"]]], p["Inc"]["Member"], i];
  at = First /@ GroupBy[Transpose[{p["Inc"]["Edge"][[js]], js}], First -> Last];
  iTKGOut[Map[Join[iTKGEdgeAt[p, #, o["MaxPL"]], KeyTake[iTKGMemberAt[p, at[#], False], {"Role", "Dir", "Pos"}]] &,
    Take[iTKGEdgeFilter[p, Keys[at], o], UpTo[o["Limit"]]]]]];
SourceVaultTheKGIncident[___] := iTKGBadArg["id, options"];

(* the class of a set (spec 12.3): by its type, a Thread by the store it comes from *)
$iTKGSetClass = <|"Graph" -> "Slide", "Subgraph" -> "Slide", "Section" -> "Slide", "Project" -> "Slide", "Series" -> "Mail", "Business" -> "Mail", "Topic" -> "Discussion"|>;
iTKGSetClass["Thread", prov_] := If[Lookup[prov, "Adapter", ""] === "oops", "Discussion", "Mail"];
iTKGSetClass[type_, _] := Lookup[$iTKGSetClass, type, "Set"];
(* the date of every row: of a hyperedge the latest of its T1 and its members, through the nesting *)
iTKGRowDates[p_] := Module[{n = p["N"], m = p["M"], d, own, e = p["Inc"]["Edge"], v = p["Inc"]["Member"], new, k = 0, last},
  own = iTKGTimes[p["Edge"]["T1"]]; d = Join[p["Node"]["Date"], own];
  If[m === 0, Return[d]];
  last = Accumulate[p["Edge"]["Size"]];
  While[k++ < 20,
    new = MapThread[Max[d[[v[[#1 ;; #2]]]], #3] &, {Prepend[Most[last] + 1, 1], last, own}];
    If[new === d[[n + 1 ;;]], Break[]]; d = Join[d[[;; n]], new]];
  d];
Options[SourceVaultTheKGMapRows] = Join[$iTKGReadOptions, {"Type" -> All, "Limit" -> Infinity}];
SourceVaultTheKGMapRows[opts___] := Module[{o = iTKGAsk[SourceVaultTheKGMapRows, {opts}], p, q, ms, d, from, since, sets, rows},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"]; q = p["Edge"];
  If[p["M"] === 0, Return[{}]];
  sets = Select[$iTKGTypes, ! $iTKGTypeTable[#]["Directed"] && ! $iTKGTypeTable[#]["Symmetric"] &];
  ms = Select[iTKGWithCode[iTKGEdgeFilter[p, Range[p["M"]], o], q["Type"], p["Codes"]["Type"], sets], q["Status"][[#]] === 1 &];
  d = iTKGRowDates[p]; from = iTKGStarts[p]; since = iTKGNow[] - 30 86400;
  rows = Map[Function[m, With[{type = p["Codes"]["Type"][[q["Type"][[m]]]]},
    <|"Class" -> iTKGSetClass[type, q["Provenance"][[m]]], "Type" -> type, "Id" -> p["Ids"][[p["N"] + m]], "Label" -> q["Label"][[m]], "Count" -> q["Size"][[m]],
      "Recent" -> Total[UnitStep[d[[p["Inc"]["Member"][[from[[m]] + 1 ;; from[[m + 1]]]]]] - since]],
      "T1" -> If[q["T1"][[m]] =!= "", q["T1"][[m]], iTKGIso[d[[p["N"] + m]]]], "PrivacyLevel" -> q["PL"][[m]], "Date" -> d[[p["N"] + m]]|>]], ms];
  rows = SortBy[rows, {#["Class"], -#["Recent"], -#["Date"], #["Id"]} &];
  iTKGOut[KeyDrop[#, "Date"] & /@ Take[rows, UpTo[o["Limit"]]]]];

(* how the thing is opened. The adapter finds the path or the mailbox now; nothing of it is kept. *)
Options[SourceVaultTheKGResolve] = $iTKGReadOptions;
SourceVaultTheKGResolve[id : (_String | _Integer | _Association), opts___] := Module[{o = iTKGAsk[SourceVaultTheKGResolve, {opts}], p, i, row, set, a, r, pl, base, seen = 0.},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"]; i = iTKGRowOf[p, id];
  If[i === 0, Return[Missing["NotFound"]]];
  set = i > p["N"]; row = If[set, iTKGEdgeAt[p, i - p["N"], o["MaxPL"]], iTKGNodeAt[p, i]];
  If[row["PrivacyLevel"] > o["MaxPL"], Return[Missing["NotFound"]]];
  base = <|"Id" -> row["Id"], "Kind" -> If[set, row["Type"], row["Kind"]], "Title" -> row["Label"], "PrivacyLevel" -> row["PrivacyLevel"],
    "Open" -> If[set || MemberQ[{"KGNode", "KGBackground"}, row["Kind"]], <|"Action" -> "Set", "Args" -> <|"Id" -> row["Id"]|>|>, Missing["Unavailable"]]|>;
  a = If[set, Lookup[row["Provenance"], "Adapter", ""], row["Adapter"]]; r = Lookup[Lookup[$iTKGAdapters, a, <||>], "Resolve", None];
  If[iTKGCallQ[r], {r, set, seen} = iTKGAskOne[a, r, row["Id"], If[set, row["Provenance"], row["Ref"]]]];
  If[! AssociationQ[r], Return[iTKGOut[base]]];
  pl = Max[row["PrivacyLevel"], iTKGPL[Lookup[r, "PrivacyLevel", 1.]], seen];
  (* the answer of the adapter must fit into the tier too *)
  If[pl >= iTKGCeiling[p["Tier"]] || pl > o["MaxPL"], Return[iTKGOut[Join[base, If[MissingQ[base["Open"]], <|"Open" -> Missing["AboveTier"]|>, <||>]]]]];
  iTKGOut[Join[base, <|"Title" -> If[iTKGKeyQ[Lookup[r, "Title", ""]], r["Title"], base["Title"]], "PrivacyLevel" -> pl,
    "Open" -> If[AssociationQ[Lookup[r, "Open", None]], r["Open"], base["Open"]]|>]]];
SourceVaultTheKGResolve[___] := iTKGBadArg["id, options"];
(* where the file of a node is, for the function that opens it (the answer of that function must not hold the path). Only for the
   owner's direct evaluation -> <|"Path"|> | Missing *)
iTKGLocate[id_] := Module[{p, i, row, f, r},
  If[! iTKGDirectQ[], Return[Missing["Refused"]]];
  p = iTKGProjection["l"]; If[! AssociationQ[p], Return[p]];
  i = iTKGRowOf[p, id]; If[! 1 <= i <= p["N"], Return[Missing["NotFound"]]];
  row = iTKGNodeAt[p, i]; f = Lookup[Lookup[$iTKGAdapters, row["Adapter"], <||>], "Locate", None];
  If[! iTKGCallQ[f], Return[Missing["Unavailable"]]];
  r = First[iTKGAskOne[row["Adapter"], f, row["Ref"]]];
  Which[AssociationQ[r] && iTKGAbsoluteQ[Lookup[r, "Path", None]], iTKGExit[KeyTake[r, "Path"], row["PrivacyLevel"]], MissingQ[r], r, True, Missing["Unavailable"]]];

(* the present level of the members; a member that is not there now counts as the top of tier l *)
iTKGMembersPL[p_, ids_List] := Max[0., Map[With[{i = Lookup[p["Ix"], Lookup[p["Alias"], #, #], 0]}, Which[i === 0, 0.94, i <= p["N"], p["Node"]["PL"][[i]], True, p["Edge"]["PL"][[i - p["N"]]]]] &, ids]];

Options[SourceVaultTheKGLogEvents] = Join[$iTKGReadOptions, {"Limit" -> Infinity}];
SourceVaultTheKGLogEvents[opts___] := Module[{o = iTKGAsk[SourceVaultTheKGLogEvents, {opts}], p, evs},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"]; evs = iTKGFold[o["Tier"]]["Events"];
  If[o["Tier"] === "c", evs = Select[evs, iTKGEventSeenQ[p, #] &]];
  evs = Map[Append[#, "PrivacyLevel" -> Max[#["PL"], Lookup[Lookup[#, "Set", <||>], "SummaryPL", 0.], iTKGMembersPL[p, iTKGEventRefs[#]]]] &, evs];
  evs = Select[evs, #["PrivacyLevel"] <= o["MaxPL"] &];
  iTKGOut[Take[evs, -Min[Length[evs], o["Limit"]]]]];

(* only decisions on things that are in the projection: a pair with something else says nothing now *)
Options[SourceVaultTheKGDecisions] = $iTKGReadOptions;
SourceVaultTheKGDecisions[opts___] := Module[{o = iTKGAsk[SourceVaultTheKGDecisions, {opts}], p, d},
  If[! AssociationQ[o], Return[o]];
  p = o["Proj"];
  d = Map[Function[e, If[iTKGEventSeenQ[p, e], <|"Decision" -> e["Decision"], "At" -> e["At"], "AtUnix" -> e["AtUnix"], "Type" -> e["Type"],
      "Members" -> Map[Lookup[p["Alias"], #["Id"], #["Id"]] &, e["Members"]], "Reason" -> Lookup[e, "Reason", ""],
      "PrivacyLevel" -> Max[e["PL"], iTKGMembersPL[p, iTKGEventRefs[e]]]|>, None]], iTKGFold[o["Tier"]]["Decisions"]];
  d = Select[d, AssociationQ[#] && #["PrivacyLevel"] <= o["MaxPL"] &];
  iTKGExit[d, iTKGTopPL[Values[d]]]];

(* ---------------- 17. writing (spec 9.3). Only the owner; the store of the engine and the views is the same four functions. ---------------- *)
iTKGHighPL[] := iTKGFail["TheKGHighPL", "Rows at or above 0.95 do not enter the KG."];
iTKGNoMember[why_, ids_ : {}] := iTKGFail["TheKGUnknownMember", "A member is not in the KG. Build the KG, or check the Id.", <|"Reason" -> why, "Members" -> ids|>];
iTKGNoEdge[] := iTKGFail["TheKGUnknownEdge", "There is no such hyperedge in the KG."];
iTKGDone[status_, id_, key_, rebuild_] := <|"Status" -> status, "Id" -> id, "Key" -> key, "NeedsRebuild" -> rebuild|>;

(* the members as given (any reference of spec 6.2) -> {key, shaped members, level} | Failure *)
iTKGTakeMembers[type_, members_, p_] := Module[{read, k, ids, un},
  read[r_] := With[{i = iTKGIdIn[r, {"l"}]}, If[StringQ[i], i, r]];
  If[! ListQ[members], Return[iTKGBadArg["Members"]]];
  k = iTKGDecisionKey[type, Map[If[AssociationQ[#] && KeyExistsQ[#, "Id"], Join[KeyTake[#, {"Role", "Pos"}], <|"Id" -> read[#["Id"]]|>], read[#]] &, members]];
  If[! ListQ[k], Return[k]];
  ids = #["Id"] & /@ Last[k]; un = Select[ids, ! KeyExistsQ[p["Ix"], #] &];
  If[un =!= {}, Return[iTKGNoMember["NotInTheKG", un]]];
  (* a candidate is no ground for anything else (spec 7-2) *)
  If[AnyTrue[ids, With[{i = p["Ix"][#] - p["N"]}, i > 0 && p["Codes"]["Layer"][[p["Edge"]["Layer"][[i]]]] === "S"] &], Return[iTKGBadArg["MemberIsACandidate"]]];
  Append[k, iTKGMembersPL[p, ids]]];
(* a hyperedge with this Key that stands: of the stores (projection) or of the owner (the log as it is now) *)
iTKGStanding[p_, key_] := Module[{m = Pick[Range[p["M"]], p["Edge"]["Key"], key], o},
  m = SelectFirst[m, p["Codes"]["Layer"][[p["Edge"]["Layer"][[#]]]] === "D" &, None];
  If[m =!= None, Return[p["Ids"][[p["N"] + m]]]];
  o = SelectFirst[iTKGFold["l"]["Edges"], #["Key"] === key && #["Status"] === "Accepted" &, None];
  If[AssociationQ[o], o["Id"], None]];
iTKGOpenTypeQ[type_] := MemberQ[$iTKGTypeTable[type]["Layers"], "O"];
iTKGNotOpen[type_] := iTKGFail["TheKGBadType", "The owner cannot make a hyperedge of this type.",
  <|"Type" -> If[StringQ[type], iTKGCut[type, 40], Head[type]], "Allowed" -> Select[$iTKGTypes, iTKGOpenTypeQ]|>];

(* an Anchor helps to find the notebook again after its Id changed (P2) *)
iTKGEventMembers[ms_] := Map[Function[m, With[{n = Lookup[iTKGSplitId[m["Id"]], "NotebookId", None]},
  Join[KeyTake[m, {"Id", "Role", "Dir", "Pos"}], If[iTKGKeyQ[n], <|"Anchor" -> <|"NotebookId" -> n|>|>, <||>]]]], ms];
iTKGShort[s_, n_] := With[{t = iTKGCut[iTKGOneLine[s], n]}, If[t === "" || iTKGPathLikeQ[t], None, t]];

(* the start of every writing function: {actor, what this evaluation has read, options, projection of tier l} or the answer *)
iTKGBegin[f_, args_List] := Module[{actor = iTKGActor[], seen = iTKGSeenPL[], o, p},
  If[! MemberQ[$iTKGOwnerActors, actor], Return[iTKGRefused[actor]]];
  o = If[args === {} && Options[f] === {}, <||>, iTKGOpts[f, args]];
  If[! AssociationQ[o], Return[o]];
  p = iTKGProjection["l"];
  If[! AssociationQ[p], Return[iTKGNoMember[First[p]]]];
  {actor, seen, o, p}];

Options[SourceVaultTheKGAddEdge] = {"Label" -> "", "Tags" -> {}, "T0" -> "", "T1" -> "", "EvidencePL" -> 0.};
SourceVaultTheKGAddEdge[type_, members_, opts___] := Module[{b = iTKGBegin[SourceVaultTheKGAddEdge, {opts}], actor, seen, o, p, k, key, ms, pl, ev, id, w},
  If[! ListQ[b], Return[b]];
  {actor, seen, o, p} = b;
  If[! iTKGTypeQ[type] || ! iTKGOpenTypeQ[type], Return[iTKGNotOpen[type]]];
  If[! StringQ[o["Label"]] || ! VectorQ[Flatten[{o["Tags"]}], StringQ], Return[iTKGBadArg["Label, Tags"]]];
  k = iTKGTakeMembers[type, members, p];
  If[! ListQ[k], Return[k]];
  {key, ms, pl} = k; ev = Max[iTKGPL[o["EvidencePL"]], seen]; pl = Max[pl, ev];
  If[pl >= 0.95, Return[iTKGHighPL[]]];
  id = iTKGStanding[p, key];
  If[StringQ[id], Return[iTKGDone["Exists", id, key, ! KeyExistsQ[p["Ix"], id]]]];
  id = iTKGMakeId["Relation", key];
  w = iTKGAppend[{{"rel", iTKGEvent["Assert", actor, pl, id, <|"Type" -> type, "Directed" -> $iTKGTypeTable[type]["Directed"], "Members" -> iTKGEventMembers[ms], "Key" -> key,
    "Label" -> With[{t = iTKGCut[iTKGOneLine[o["Label"]], 80]}, If[t === "", None, t]], "Tags" -> With[{t = Take[iTKGTags[Flatten[{o["Tags"]}]], UpTo[20]]}, If[t === {}, None, t]],
    "T0" -> Replace[iTKGDate[o["T0"]], "" -> None], "T1" -> Replace[iTKGDate[o["T1"]], "" -> None], "EvidencePL" -> ev|>]}}];
  If[TrueQ[w], iTKGDone["Added", id, key, True], w]];
SourceVaultTheKGAddEdge[___] := iTKGBadArg["type, members, options"];

(* the hyperedge as it stands now: of the owner from the log, else from the projection | None *)
iTKGFindEdge[ref_, p_] := Module[{id = iTKGIdIn[ref, {"l"}], o, m, q = p["Edge"]},
  If[! StringQ[id], Return[None]];
  o = SelectFirst[iTKGFold["l"]["Edges"], #["Id"] === id &, None]; m = Lookup[p["Ix"], id, 0] - p["N"];
  Which[
    m >= 1 && p["Codes"]["Layer"][[q["Layer"][[m]]]] =!= "O",
      <|"Id" -> id, "Key" -> q["Key"][[m]], "Layer" -> p["Codes"]["Layer"][[q["Layer"][[m]]]], "Status" -> "Accepted", "PL" -> q["PL"][[m]]|>,
    AssociationQ[o],
      <|"Id" -> id, "Key" -> o["Key"], "Layer" -> "O", "Status" -> o["Status"], "PL" -> If[m >= 1, q["PL"][[m]], With[{ids = #["Id"] & /@ o["Members"]},
        Max[o["EventPL"], If[AllTrue[ids, iTKGKnownQ[p, #] &], iTKGMembersPL[p, ids], 0.]]]]|>,
    True, None]];

(* the hyperedge of the owner as tier c has it: the fold of log/c alone | None *)
iTKGLowEdge[id_] := SelectFirst[iTKGFold["c"]["Edges"], #["Id"] === id &, None];
(* its level in tier c, when it stands there | None *)
iTKGLowPL[e_] := Module[{p = iTKGProjection["c"], m, o},
  If[! AssociationQ[p], Return[None]];
  m = Lookup[p["Ix"], e["Id"], 0] - p["N"]; o = If[e["Layer"] === "O", iTKGLowEdge[e["Id"]], <|"Status" -> "Accepted"|>];
  If[m >= 1 && AssociationQ[o] && o["Status"] === "Accepted", p["Edge"]["PL"][[m]], None]];

$iTKGSetKeys = <|"Label" -> StringQ, "Tags" -> (VectorQ[#, StringQ] &), "TagsAdd" -> (VectorQ[#, StringQ] &), "TagsRemove" -> (VectorQ[#, StringQ] &),
  "Summary" -> StringQ, "SummaryPL" -> NumericQ, "SummaryBasis" -> StringQ|>;
SourceVaultTheKGAnnotate[edgeId_, set_Association] := Module[{b = iTKGBegin[SourceVaultTheKGAnnotate, {}], actor, seen, p, e, lab, pl, spl, jobs = {}, body, w},
  If[! ListQ[b], Return[b]];
  {actor, seen, w, p} = b;
  If[! SubsetQ[Keys[$iTKGSetKeys], Keys[set]] || ! AllTrue[Keys[set], TrueQ[$iTKGSetKeys[#][set[#]]] &] || ! IntersectingQ[Keys[set], {"Label", "Tags", "TagsAdd", "TagsRemove", "Summary"}],
    Return[iTKGBadArg["Set"]]];
  e = iTKGFindEdge[edgeId, p];
  If[! AssociationQ[e], Return[iTKGNoEdge[]]];
  If[e["Layer"] === "S", Return[iTKGBadArg["ACandidateHasNoNotes"]]];
  body[s_] := <|"Set" -> s, "MembersKey" -> e["Key"]|>;
  (* a label has the level of the hyperedge (spec 9.3). It may have been made from what this evaluation has read: then that level counts
     too, and the hyperedge goes up with it. *)
  spl = Max[e["PL"], seen, iTKGPL[Lookup[set, "SummaryPL", 0.]]];
  pl = Max[e["PL"], seen];
  (* what the owner writes by hand goes to the lowest tier that shows the hyperedge, also when tier l has raised it since *)
  If[iTKGDirectQ[], pl = Max[Replace[iTKGLowPL[e], None -> e["PL"]], seen]];
  lab = Join[If[KeyExistsQ[set, "Label"], <|"Label" -> iTKGCut[iTKGOneLine[set["Label"]], 80]|>, <||>], Take[iTKGTags[#], UpTo[20]] & /@ KeyTake[set, {"Tags", "TagsAdd", "TagsRemove"}]];
  If[(lab =!= <||> && pl >= 0.95) || (KeyExistsQ[set, "Summary"] && spl >= 0.95), Return[iTKGHighPL[]]];
  If[lab =!= <||> && seen > 0., lab["LabelPL"] = seen];
  If[KeyExistsQ[set, "Summary"],
    With[{s = <|"Summary" -> set["Summary"], "SummaryPL" -> spl, "SummaryBasis" -> Lookup[set, "SummaryBasis", "Owner"]|>},
      If[spl < 0.5, lab = Join[lab, s], AppendTo[jobs, {"sum", iTKGEvent["Annotate", actor, spl, e["Id"], body[s]]}]]]];
  If[lab =!= <||>, AppendTo[jobs, {"rel", iTKGEvent["Annotate", actor, pl, e["Id"], body[lab]]}]];
  w = iTKGAppend[jobs];
  If[TrueQ[w], iTKGDone["Added", e["Id"], e["Key"], True], w]];
SourceVaultTheKGAnnotate[___] := iTKGBadArg["edgeId, set"];

(* the hyperedge was withdrawn since it was last made, and none of those lines has a reason *)
iTKGNoReasonQ[id_] := Module[{evs = Select[iTKGFold["l"]["Events"], #["Edge"] === id &], made},
  made = iTKGLatest[Select[evs, #["Op"] === "Assert" || (#["Op"] === "Decide" && #["Decision"] === "Accept") &]];
  evs = Select[evs, #["Op"] === "Retract" && iTKGLaterQ[#, made] &];
  evs =!= {} && AllTrue[evs, #["Reason"] === "" &]];
Options[SourceVaultTheKGRetract] = {"Reason" -> None};
SourceVaultTheKGRetract[edgeId_, opts___] := Module[{b = iTKGBegin[SourceVaultTheKGRetract, {opts}], actor, seen, o, p, e, pl, why, w, lowE, low, bare, ev, only},
  If[! ListQ[b], Return[b]];
  {actor, seen, o, p} = b; e = iTKGFindEdge[edgeId, p];
  lowE = If[AssociationQ[e], iTKGLowEdge[e["Id"]], None]; low = AssociationQ[lowE] && lowE["Status"] === "Accepted";
  why = iTKGShort[o["Reason"], 80];
  (* withdrawn already, but without the reason that is given now (its line could not be written): the reason alone is added *)
  only = AssociationQ[e] && why =!= None && ! low && e["Status"] === "Retracted" && iTKGNoReasonQ[e["Id"]];
  Which[
    ! AssociationQ[e], Return[iTKGNoEdge[]],
    e["Layer"] =!= "O", Return[iTKGFail["TheKGNotRetractable", "This hyperedge comes from another store; it is changed there."]],
    e["Status"] =!= "Accepted" && ! low && ! only, Return[iTKGDone["Exists", e["Id"], e["Key"], False]]];
  (* a bare tombstone goes to the lowest tier in which the hyperedge stands (the events that made it there have that level), and both
     tiers read it; the reason in words has the level of what this evaluation has read, and is kept apart when that is a higher tier *)
  pl = Max[e["PL"], seen];
  bare = If[low, lowE["EventPL"], e["PL"]];
  If[bare >= 0.95 || (why =!= None && pl >= 0.95), Return[iTKGHighPL[]]];
  ev[level_, body_] := {"rel", iTKGEvent["Retract", actor, level, e["Id"], body]};
  w = iTKGAppend[Which[
    why === None, {ev[bare, <||>]},
    ! only && bare < 0.5 && pl >= 0.5, {ev[bare, <||>], ev[pl, <|"Reason" -> why|>]},
    True, {ev[pl, <|"Reason" -> why|>]}]];
  If[TrueQ[w], iTKGDone["Added", e["Id"], e["Key"], True], w]];
SourceVaultTheKGRetract[___] := iTKGBadArg["edgeId, options"];

Options[SourceVaultTheKGDecide] = {"Reason" -> None};
SourceVaultTheKGDecide[cand_Association, decision_String, opts___] := Module[{b = iTKGBegin[SourceVaultTheKGDecide, {opts}], actor, seen, o, p, type = Lookup[cand, "Type", None], k, key, ms, pl, id, now, nowC, low, standing, w, body, full},
  If[! ListQ[b], Return[b]];
  {actor, seen, o, p} = b;
  If[! MemberQ[$iTKGDecisions, decision], Return[iTKGBadArg["Decision"]]];
  If[decision === "Accept" && iTKGTypeQ[type] && ! iTKGOpenTypeQ[type], Return[iTKGNotOpen[type]]];
  If[type === "Hidden" && ! MemberQ[{"Hide", "Clear"}, decision], Return[iTKGBadArg["Hidden"]]];
  k = iTKGTakeMembers[type, Lookup[cand, "Members", None], p];
  If[! ListQ[k], Return[k]];
  {key, ms, pl} = k; pl = Max[pl, seen]; id = iTKGMakeId["Relation", key];
  If[pl >= 0.95, Return[iTKGHighPL[]]];
  now = Lookup[iTKGFold["l"]["Decisions"], key, None]; standing = iTKGStanding[p, key];
  (* what tier c has decided on this Key; another decision than the new one must not stay there *)
  nowC = Lookup[iTKGFold["c"]["Decisions"], key, None];
  low = decision =!= "Accept" && AssociationQ[nowC] && nowC["Decision"] =!= decision;
  Which[
    decision === "Accept" && StringQ[standing], Return[iTKGDone["Exists", standing, key, ! KeyExistsQ[p["Ix"], standing]]],
    decision === "Clear" && now === None && ! low, Return[iTKGDone["Exists", id, key, False]],
    MemberQ[{"Reject", "Hide"}, decision] && AssociationQ[now] && now["Decision"] === decision && ! low, Return[iTKGDone["Exists", id, key, False]]];
  body = <|"Decision" -> decision, "Type" -> type, "Members" -> iTKGEventMembers[ms], "Key" -> key|>;
  full = Join[body, <|"Basis" -> If[MemberQ[$iTKGBases, Lookup[cand, "Basis", None]], cand["Basis"], None],
    "Score" -> With[{s = Lookup[cand, "Score", None]}, If[NumericQ[s] && Head[N[s]] === Real, N[s], None]], "Suggester" -> iTKGShort[Lookup[cand, "Suggester", ""], 40],
    "Reason" -> iTKGShort[o["Reason"], 80], "Evidence" -> iTKGShort[Lookup[cand, "Evidence", ""], 120]|>];
  w = iTKGAppend[If[low && pl >= 0.5,
    {{"rel", iTKGEvent["Decide", actor, nowC["PL"], id, body]}, {"rel", iTKGEvent["Decide", actor, pl, id, full]}},
    {{"rel", iTKGEvent["Decide", actor, pl, id, full]}}]];
  If[TrueQ[w], iTKGDone["Added", id, key, True], w]];
SourceVaultTheKGDecide[___] := iTKGBadArg["candidate, decision, options"];

(* ---------------- 18. the check that the owner runs on the real data (spec 22) ---------------- *)
SourceVaultTheKGSelfCheck[] := Module[{tiers = If[iTKGTierFor["l"] === "l", {"c", "l"}, {"c"}], st = iTKGState[], one, r, sec, over, low = 0, raised = 0, back = {}, p, q, torn, half},
  one[t_] := Module[{p, m = iTKGManifest[t]},
    {sec, p} = AbsoluteTiming[iTKGProjection[t]];
    If[! AssociationQ[p], Return[<|"Status" -> First[p]|>]];
    over = Count[Join[p["Node"]["PL"], p["Edge"]["PL"], Pick[p["Edge"]["SummaryPL"], # =!= "" & /@ p["Edge"]["Summary"]]], x_ /; x >= iTKGCeiling[t]];
    <|"Status" -> "OK", "N" -> p["N"], "M" -> p["M"], "TooHigh" -> over, "ByKind" -> (Length /@ p["ByKind"]), "ByType" -> (Length /@ p["ByType"]),
      "Warnings" -> Counts[#["Warning"] & /@ p["Warnings"]], "Log" -> If[AssociationQ[m], m["Log"], <||>], "Lost" -> If[AssociationQ[m], Lookup[m, "Lost", 0], 0], "LoadSeconds" -> If[iTKGDirectQ[], Round[sec, 0.01], Missing["NotShown"]]|>];
  r = AssociationMap[one, tiers];
  (* the files of tier c: rows at or above 0.5 *)
  low = Total[Map[With[{c = iTKGCacheRows[#, "c"]}, If[AssociationQ[c], Count[Join[c["Nodes"], c["Edges"]], _?(#["PrivacyLevel"] >= 0.5 &)], 0]] &, Keys[st["Adapters"]]]];
  (* tier c against tier l: a node of tier c that is at or above 0.5 in tier l, a hyperedge of the owner that was withdrawn in tier l only *)
  If[Length[tiers] === 2 && AllTrue[r, #["Status"] === "OK" &],
    {p, q} = iTKGProjection /@ {"c", "l"};
    raised = Count[Take[p["Ids"], p["N"]], _?(With[{i = Lookup[q["Ix"], Lookup[q["Alias"], #, #], 0]}, 1 <= i <= q["N"] && q["Node"]["PL"][[i]] >= 0.5] &)];
    q = iTKGFold["l"]["Edges"]; q = #["Id"] & /@ Select[q, #["Status"] === "Retracted" &];
    back = Intersection[q, #["Id"] & /@ Select[iTKGFold["c"]["Edges"], #["Status"] === "Accepted" &]]];
  (* a build that did not end, a projection that is not the one of its manifest *)
  half = TrueQ[Lookup[st, "Incomplete", False]];
  torn = Select[tiers, r[#]["Status"] === "OK" && iTKGProjection[#]["ContentKey"] =!= Lookup[Replace[iTKGManifest[#], None -> <||>], "ContentKey", None] &];
  <|"Status" -> Which[half || torn =!= {}, "Failed", ! AllTrue[r, #["Status"] === "OK" &], "NotBuilt", low + raised + Length[back] > 0 || AnyTrue[r, #["TooHigh"] > 0 &], "Failed", True, "OK"],
    "TierCAtOrAbove05" -> low + raised + Lookup[r["c"], "TooHigh", 0], "WithdrawnInTierLOnly" -> Length[back], "Incomplete" -> half, "NotOfManifest" -> torn, "Tiers" -> r, "Lost" -> Lookup[Lookup[r, "l", <||>], "Lost", Missing["NotShown"]], "Unread" -> iTKGUnread[st],
    "BuiltAtUTC" -> st["BuiltAtUTC"], "Seconds" -> If[iTKGDirectQ[], Map[Lookup[#, "Seconds", 0.] &, st["Adapters"]], Missing["NotShown"]]|>];
SourceVaultTheKGSelfCheck[___] := iTKGBadArg["no argument"];

(* ---------------- 19. privacy: sources, contracts, heads (spec 20). Each part only when its owner is loaded. ----------------
   iTKGRegisterPublic is also for the other files of the KG:
     <|"Module" -> file, "Result" -> {names}, "View" -> {names}, "Head" -> {names}, "None" -> {{name, why no data leaves}...}, "Settings" -> {names},
       "Approval" -> {names of functions that write a file}, "Confidential" -> {name | {name, level}...}|> *)
(* 0.94: below 0.95 (what the KG never holds, and where the runtime takes a head for a reader of encrypted stores), and at least the level of
   every row of tier l *)
$iTKGConfidentialLevel = 0.94;
iTKGRegisterPublic[spec_Association] := Module[{get, module = Lookup[spec, "Module", ""], contract},
  get[k_] := Replace[Lookup[spec, k, {}], Except[_List] -> {}];
  If[iTKGDef[SourceVault`SourceVaultRegisterPrivacyContract],
    contract[name_, c_] := SourceVault`SourceVaultRegisterPrivacyContract[name, Join[<|"Module" -> module|>, c]];
    Do[Scan[contract[#, <|"Class" -> "Private", "Exit" -> k, "Sources" -> {"TheKGLocal", "TheKGRelationLog"}|>] &, get[k]], {k, {"Result", "View", "Head"}}];
    Scan[contract[First[#], <|"Class" -> "Internal", "Exit" -> "None", "NoDataFlow" -> Last[#]|>] &, get["None"]];
    Scan[contract[#, <|"Class" -> "Public", "Exit" -> "None", "NoDataFlow" -> "Setting."|>] &, get["Settings"]]];
  If[iTKGDef[NBAccess`NBRegisterApprovalHeads] && get["Approval"] =!= {}, NBAccess`NBRegisterApprovalHeads[get["Approval"]]];
  If[iTKGDef[NBAccess`NBRegisterConfidentialHead],
    Scan[If[StringQ[#], NBAccess`NBRegisterConfidentialHead[#, $iTKGConfidentialLevel], NBAccess`NBRegisterConfidentialHead[First[#], Last[#]]] &, get["Confidential"]]];
  True];

$iTKGReaders = "SourceVaultTheKG" <> # & /@ {"Projection", "Node", "Nodes", "Edge", "Edges", "Incident", "MapRows", "Resolve", "LogEvents", "Decisions"};
$iTKGWriters = "SourceVaultTheKG" <> # & /@ {"AddEdge", "Annotate", "Retract", "Decide", "Build", "RegisterAdapter"};
iTKGRegisterStore[] := (
  (* code that a model proposed must not set these without the owner's approval *)
  If[iTKGDef[NBAccess`NBRegisterApprovalSetSymbols], NBAccess`NBRegisterApprovalSetSymbols[{"$iTKGInCore", "$iTKGNoExit", "$iTKGAdapters", "$iTKGBuiltinAdapters"}]];
  If[iTKGDef[SourceVault`SourceVaultDeclarePrivacySource],
    SourceVault`SourceVaultDeclarePrivacySource["TheKGRelationLog", <|"Level" -> $iTKGConfidentialLevel, "Readers" -> {"SourceVaultTheKGLogEvents", "SourceVaultTheKGBuild", "SourceVaultTheKGDecisions"},
      "Description" -> "The relation log of the KG (log/): structure, short labels, tags and decisions below 0.95."|>];
    SourceVault`SourceVaultDeclarePrivacySource["TheKGLocal", <|"Level" -> $iTKGConfidentialLevel,
      "Readers" -> {"SourceVaultTheKGProjection", "SourceVaultTheKGBuild", "SourceVaultTheKGLexicalBuild", "SourceVaultTheKGLexicalRank"},
      "Description" -> "The machine-local caches, projections, lexical index and notes of the KG, below 0.95."|>]];
  iTKGRegisterPublic[<|"Module" -> "SourceVault_thekg.wl", "Result" -> $iTKGReaders, "Confidential" -> $iTKGReaders, "Approval" -> $iTKGWriters,
    "Settings" -> {"$SourceVaultTheKGRoot", "$SourceVaultTheKGLocalRoot"},
    "None" -> {
      {"SourceVaultTheKGId", "Returns the Id of the reference the caller gave; no label, no path."},
      {"SourceVaultTheKGEdgeKey", "A hash of the type and the Ids the caller gave; it reads nothing."},
      {"SourceVaultTheKGRegisterAdapter", "Keeps the functions of an adapter in memory, for the owner only; it reads nothing."},
      {"SourceVaultTheKGAdapters", "Returns names and states of the adapters."},
      {"SourceVaultTheKGBuild", "Reads the stores into the local files; returns states, counts and hashes, for a caller without the tier l of the tier c only."},
      {"SourceVaultTheKGStatus", "Returns states, counts and hashes; the folder only to the owner."},
      {"SourceVaultTheKGSelfCheck", "Returns counts and seconds."},
      {"SourceVaultTheKGAddEdge", "Writes the relation log; returns a state, the Id and the Key."},
      {"SourceVaultTheKGAnnotate", "Writes the relation log or the local notes; returns a state, the Id and the Key."},
      {"SourceVaultTheKGRetract", "Writes the relation log; returns a state, the Id and the Key."},
      {"SourceVaultTheKGDecide", "Writes the relation log; returns a state, the Id and the Key."}}|>]);
Quiet @ Check[iTKGRegisterStore[], Null];

End[];

EndPackage[];
