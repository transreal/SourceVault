(* ::Package:: *)

(* :CodePrivacyLevel: 0.0 *)

(* SourceVault_thekgengine.wl -- the KG (the integrated knowledge graph): the engine (2026-12-26).
   Specification: SourceVault_info/design/.../03_theKG v0.1, sections 11-14. This file is ASCII only.

   Part 1 (unit U3a):
     1. small tools                       5. the lexical index (character n-gram BM25 in one sparse matrix)
     2. the walk matrix, PPR, lift, descent (pure functions)
     3. the context of one call: tier, MaxPL, projection, time, memory
     4. rows, masses and paths on the matrix
                                          6. seeds
   Part 2 (unit U3b):
     7. rows, classes and ties            11. Related, Search
     8. shared words                      12. Sets
     9. the gate of the candidates        13. Where
     10. the generators, Candidates       14. CandidateDecide
                                          15. ChatContext
   At the end: privacy contracts and heads.

   What must stay true:
   - One call reads one tier. The memory is kept per tier; nothing computed for "l" is used for "c".
   - Hyperedges of the layer S, and those that are not Accepted, never enter the matrix, are never seeds, and are never
     members on the walk. There is no option that lets them in.
   - Queries and seeds are kept in no memory, file or log.
   - The engine calls the store only through SourceVault`TheKGPrivate` functions; without the store it answers with a Failure. *)

BeginPackage["SourceVault`"];

SourceVaultTheKGWalkMatrix::usage = "SourceVaultTheKGWalkMatrix[proj, opts] makes the matrix of the random walk on a projection of the KG (a pure function): <|\"N\", \"M\", \"PT\" (the transposed transition matrix), \"RowSum\", \"Dangling\", \"Skipped\" -> <|\"Layer\", \"Status\", \"Size\"|> (rows of the hyperedges left out), \"Params\", \"Tier\", \"ContentKey\"|>. Candidates (layer S) are always left out. Options: \"TypeWeights\", \"RoleWeights\" -> Automatic, \"SizeExponent\" -> 0.5, \"MaxEdgeSize\" -> 500.";
SourceVaultTheKGPPR::usage = "SourceVaultTheKGPPR[matrix, s, opts] gives the personalized PageRank for the start vector s (length N+M), or for each column of a matrix s (a pure function). Each column is scaled to the sum 1, and the result has the sum 1. Options: \"Restart\" -> 0.25, \"MaxIterations\" -> 40, \"Tolerance\" -> 10^-6.";
SourceVaultTheKGLift::usage = "SourceVaultTheKGLift[x, pi0] gives x/(pi0 + 1/Length[x]): how much more often than from everywhere a row is reached from the seeds (a pure function). x is a vector or a matrix with one column per group.";
SourceVaultTheKGDescend::usage = "SourceVaultTheKGDescend[children, mass, root, \"Ratio\" -> 0.6] goes down from root to the child with the largest mass as long as it holds the given share of the mass of its parent (a pure function): {<|\"Id\", \"Share\"|>...}, root first with the share 1. children is <|id -> {id...}|>, mass is <|id -> number|>.";
SourceVaultTheKGLexicalBuild::usage = "SourceVaultTheKGLexicalBuild[opts] makes the lexical index of a tier and writes it to the local folder of the KG (synchronous; up to a minute for 50000 rows). \"Tier\" -> \"c\" (or \"l\", or All). It gives <|\"Status\", \"Tiers\", \"Seconds\"|>. An index that fits the present projection is not made again.";
SourceVaultTheKGLexicalRank::usage = "SourceVaultTheKGLexicalRank[query, opts] ranks the rows of the KG by the words of the query: {<|\"Id\", \"Row\", \"Score\"|>...}, or <|\"Status\" -> \"NoLexicalIndex\", \"Hint\"|>. Options: \"Limit\" -> 30, \"Tier\" -> \"c\", \"MaxPL\", \"Projection\" -> Automatic, \"TimeBudget\" -> 1. The query is kept nowhere.";
SourceVaultTheKGSeeds::usage = "SourceVaultTheKGSeeds[focus | refs, opts] turns a focus, or a list of references, into groups of seeds in the KG: <|\"Tier\", \"Empty\", \"Unresolved\", \"PrivacyLevel\", \"Groups\"|>. An item is an Id or <|\"Ref\", \"Weight\", \"Role\", \"Group\", \"Text\"|>; items with the same \"Group\" (one window) make one group. Options: \"Query\" -> None, \"Tier\" -> \"c\", \"MaxPL\", \"Projection\" -> Automatic, \"TimeBudget\" -> 1.";
$SourceVaultTheKGTypeWeights::usage = "$SourceVaultTheKGTypeWeights gives the weight of each type of hyperedge in the walk of the KG. A type that is not listed has the weight 1.";
$SourceVaultTheKGRoleWeights::usage = "$SourceVaultTheKGRoleWeights gives, per type, the weights that depend on the role of the member: <|type -> <|\"Up\" -> <|role -> w|> (member to hyperedge), \"Down\" -> <|role -> w|>|>|>. What is not listed is 1.";
$SourceVaultTheKGLexicalInlineMax::usage = "$SourceVaultTheKGLexicalInlineMax is the largest number of rows for which the lexical index of the KG is made on the spot when there is no file of it (5000).";
SourceVaultTheKGRelated::usage = "SourceVaultTheKGRelated[seeds, opts] gives what is related to the seeds (what SourceVaultTheKGSeeds takes): <|\"Status\" -> \"OK\" | \"NoSeeds\" | \"Weak\" | \"NoProjection\", \"Hits\", \"Linked\" (reached by the hyperedges of the stores and of the owner), \"Suggested\" (candidates, not confirmed; only in the tier l), \"Sections\", \"Unread\", \"Truncated\", \"PrivacyLevel\"|>. Options: \"Query\" -> None, \"Classes\" -> All, \"PerClass\" -> {6, 5}, \"Restart\" -> 0.25, \"LiftMin\" -> 3, \"Tier\" -> \"c\", \"MaxPL\", \"Projection\" -> Automatic, \"TimeBudget\" -> 1. To find rows by the words of a title, give the items with their \"Text\": the result of SourceVaultTheKGSeeds has no words, and its groups found by words alone (Basis Implicit) are not used here.";
SourceVaultTheKGSearch::usage = "SourceVaultTheKGSearch[query, opts] gives the same bundle as SourceVaultTheKGRelated for the words of a query alone. \"Hits\" are the rows that the words match best. The query is kept nowhere.";
SourceVaultTheKGSets::usage = "SourceVaultTheKGSets[seeds, opts] gives the hyperedges of the stores and of the owner that have a named seed as a member, the one with the largest mass first: {<|\"Id\", \"Type\", \"Label\", \"Tags\", \"Summary\", \"SummaryPL\", \"T0\", \"T1\", \"Size\", \"Status\", \"Layer\", \"PrivacyLevel\", \"Mass\"|>...}. Options: \"Limit\" -> 8, \"Tier\" -> \"c\", \"MaxPL\", \"Projection\" -> Automatic.";
SourceVaultTheKGWhere::usage = "SourceVaultTheKGWhere[seeds, opts] estimates where in the KG the owner is: \"Certainty\" -> \"Sure\" | \"Roughly\" | \"Unknown\", with \"Measures\", \"Regions\", \"TopByType\", \"Alternatives\", \"Descent\", \"Point\", \"Reason\" and \"Seeds\". When it is unknown no region is given, only the reason. It answers only to the owner who evaluates directly, at the privacy level 1.0, and keeps nothing. Options: \"Exclude\" -> {Id...} (regions to leave out this time), \"Restart\" -> 0.4, \"LiftMin\" -> 3, \"Ratio\" -> 0.6, \"Tier\" -> \"c\", \"MaxPL\", \"Projection\" -> Automatic.";
SourceVaultTheKGCandidates::usage = "SourceVaultTheKGCandidates[target, opts] gives candidates for hyperedges of the target (Ids or seeds, 50 at most), not confirmed and kept nowhere: {<|\"CandidateKey\", \"Type\", \"Members\", \"Layer\" -> \"S\", \"Basis\", \"Generator\", \"Score\", \"Evidence\", \"PrivacyLevel\"|>...}. Only in the tier l; {} in the tier c. What has a deterministic link elsewhere is no candidate. Options: \"Generators\" -> Automatic, \"PerPartnerClass\" -> 8, \"PerPartner\" -> 20, \"Limit\" -> 30, \"MutualK\" -> 8.";
SourceVaultTheKGRegisterCandidateGenerator::usage = "SourceVaultTheKGRegisterCandidateGenerator[name, <|\"Fn\", \"Type\", \"Basis\", \"Default\" -> False, \"Tiers\" -> {\"l\"}|>] adds a generator of candidates. Fn[<|\"Projection\", \"Matrix\", \"Targets\", \"Lexical\", \"Limit\"|>] gives a list of candidates; it sees no candidate of others, and what it gives goes through the same gate. Only the owner who evaluates directly registers one.";
SourceVaultTheKGChatContext::usage = "SourceVaultTheKGChatContext[<|\"Question\" -> q, \"Seeds\" -> seeds, \"SessionLevel\" -> x|>, opts] makes the bundle for a question to an LLM: the related rows of the KG as numbered material, and the text of the prompt. It calls no LLM. Only the seeds with the Role \"Front\" are used, without their \"Text\"; candidates never get in. It gives <|\"Status\" -> \"OK\" | \"Empty\" | \"RouteDenied\", \"Route\" -> \"Local\" (tier l) | \"Cloud\" (tier c), \"Tier\", \"PrivacyLevel\", \"QueryPrivacyLevel\", \"Front\", \"Citations\" -> {<|\"N\", \"Id\", \"Kind\", \"Class\", \"Title\", \"Date\", \"Why\", \"Excerpt\", \"PrivacyLevel\"|>...}, \"Prompt\" (without an Id), \"Dropped\" -> <|reason -> number|>|>, or <|\"Status\" -> \"NoProjection\", \"Reason\"|>. \"Prompt\" is \"\" unless the Status is \"OK\". In the tier c anything of 0.5 or above gives \"RouteDenied\". Options: \"MaxChars\" -> 6000 (of the whole prompt), \"MaxItems\" -> 12, \"Tier\" -> \"c\", \"MaxPL\", \"Projection\" -> Automatic, \"TimeBudget\" -> 1.";
SourceVaultTheKGCandidateDecide::usage = "SourceVaultTheKGCandidateDecide[x, decision, opts] records what the owner decides on a candidate, a row of \"Suggested\", or <|\"Id\", \"Front\"|> (a row and the seed at the front, to hide it): \"Accept\", \"Reject\", \"Defer\" (not shown for 180 days), \"Hide\" or \"Clear\". The pair goes through the gate again. It gives the answer of SourceVaultTheKGDecide with \"Undo\", which can be given again with \"Clear\". Options: \"Reason\" -> None | \"Unrelated\" | \"SimilarOnly\" | \"WrongType\" | \"Duplicate\", \"Type\" -> Automatic.";
$SourceVaultTheKGKindClass::usage = "$SourceVaultTheKGKindClass gives the class of a row in the lists of the KG (\"Slide\", \"Paper\", \"Notebook\", \"Mail\", \"Discussion\" or \"Set\") by its kind; \"Kind@Home\" goes before \"Kind\". A type of hyperedge that is not named has its usual class.";
$SourceVaultTheKGClassPrior::usage = "$SourceVaultTheKGClassPrior gives, for the class of the seed at the front, how much room each class gets among the related rows: <|front -> <|class -> number|>|>. What is not listed is 1.";
$SourceVaultTheKGGenericLabels::usage = "$SourceVaultTheKGGenericLabels lists the labels that say nothing by themselves (background, method, result ...). They make no candidate.";
$SourceVaultTheKGNonExclusive::usage = "$SourceVaultTheKGNonExclusive lists {class, class, type} for which a thing with a deterministic link may still be a candidate for another one. The default is {}: none.";

Begin["`TheKGEnginePrivate`"];

(* ================================================================
   Part 1 (unit U3a)
   ================================================================ *)

(* ---------------- 1. small tools ---------------- *)
SetAttributes[iTKEDef, HoldFirst];
iTKEDef[f_] := Length[DownValues[f]] > 0;
iTKEFail[tag_String, msg_String, extra_Association : <||>] := Failure[tag, Join[<|"MessageTemplate" -> msg|>, extra]];
iTKEBadArg[what_] := iTKEFail["TheKGBadArgument", "The arguments are not of the expected form.", <|"Reason" -> what|>];
iTKENoStore[] := iTKEFail["TheKGStoreMissing", "SourceVault_thekg.wl is not loaded."];
iTKEStoreQ[] := iTKEDef[SourceVault`TheKGPrivate`iTKGOpts] && iTKEDef[SourceVault`TheKGPrivate`iTKGProjection];
iTKEPacked[l_List] := Developer`ToPackedArray[l];
iTKENumQ[x_] := NumericQ[x] && TrueQ[Im[x] == 0] && TrueQ[x >= 0];
iTKEOpts[f_, args_List] := Module[{o = Flatten[args], d = Options[f]}, Which[
  ! AllTrue[o, MatchQ[#, _Rule | _RuleDelayed] &], iTKEBadArg["Options"],
  ! SubsetQ[d[[All, 1]], o[[All, 1]]], iTKEBadArg["UnknownOption"],
  True, Association[Join[d, Rule @@@ Reverse[o]]]]];
(* Append would move a key that is already there to the end *)
iTKEPut[a_Association, k_, v_] := Module[{b = a}, b[k] = v; b];
(* the positions of a 0/1 list that are 1 *)
iTKEWhere[flags_List] := If[flags === {}, {}, Pick[Range[Length[flags]], flags, 1]];

(* ---------------- 2. the walk (spec 11.3 - 11.5, 13). Pure functions ----------------
   Up: from the member to the hyperedge; Down: from the hyperedge to the member. *)
If[! AssociationQ[$SourceVaultTheKGTypeWeights], $SourceVaultTheKGTypeWeights = <|
  "Prerequisite" -> 0.6, "LeadsTo" -> 0.6, "Derives" -> 0.8, "Motivates" -> 0.7, "Contains" -> 1.0, "Cites" -> 0.7, "Precedes" -> 0.4,
  "RelatedTo" -> 0.4, "Supports" -> 0.9, "Explains" -> 0.9, "Contrasts" -> 0.6, "Graph" -> 0.3, "Thread" -> 0.9, "Project" -> 0.9,
  "Section" -> 0.8, "Subgraph" -> 0.7, "Series" -> 0.7, "Business" -> 0.5, "Topic" -> 0.6, "SameConcept" -> 1.0, "DiscussedIn" -> 0.9,
  "Collection" -> 1.0|>];
If[! AssociationQ[$SourceVaultTheKGRoleWeights], $SourceVaultTheKGRoleWeights = <|
  "Prerequisite" -> <|"Up" -> <|"to" -> 0.7|>, "Down" -> <|"from" -> 0.7|>|>,
  "LeadsTo" -> <|"Up" -> <|"to" -> 0.7|>, "Down" -> <|"from" -> 0.7|>|>,
  "Derives" -> <|"Up" -> <|"to" -> 0.8|>, "Down" -> <|"from" -> 0.8|>|>,
  "Motivates" -> <|"Up" -> <|"to" -> 0.8|>, "Down" -> <|"from" -> 0.8|>|>,
  "Contains" -> <|"Up" -> <|"from" -> 0.6|>, "Down" -> <|"to" -> 0.6|>|>,
  "Cites" -> <|"Up" -> <|"cited" -> 0.8|>, "Down" -> <|"citing" -> 0.8|>|>,
  "Graph" -> <|"Down" -> <|"root" -> 2.|>|>, "Thread" -> <|"Down" -> <|"first" -> 2.|>|>|>];

iTKERoleWeightsQ[w_] := AssociationQ[w] && AllTrue[w, AssociationQ[#] && SubsetQ[{"Up", "Down"}, Keys[#]] && AllTrue[#, Function[a, AssociationQ[a] && AllTrue[a, iTKENumQ]]] &];
(* a value given by the caller is laid over the table *)
iTKETypeTable[Automatic] := iTKETypeTable[<||>];
iTKETypeTable[w_Association] := With[{t = Join[$SourceVaultTheKGTypeWeights, w]}, If[AllTrue[t, iTKENumQ], N[t], $Failed]];
iTKETypeTable[_] := $Failed;
iTKERoleTable[Automatic] := iTKERoleTable[<||>];
iTKERoleTable[w_] := If[iTKERoleWeightsQ[w] && iTKERoleWeightsQ[$SourceVaultTheKGRoleWeights], N[Join[$SourceVaultTheKGRoleWeights, w]], $Failed];

(* 1 for the hyperedges that count as relations: of the layer D or O, and Accepted *)
iTKELayerFlags[p_] := With[{s = First[FirstPosition[p["Codes"]["Layer"], "S", {0}]]}, 1 - Boole[Thread[p["Edge"]["Layer"] == s]]];
iTKEStatusFlags[p_] := With[{s = First[FirstPosition[p["Codes"]["Status"], "Accepted", {0}]]}, Boole[Thread[p["Edge"]["Status"] == s]]];
iTKELiveFlags[p_] := If[p["M"] === 0, {}, iTKEPacked[iTKELayerFlags[p] iTKEStatusFlags[p]]];
(* the same for every row; a node always counts *)
iTKELiveRows[p_] := iTKEPacked[Join[ConstantArray[1, p["N"]], iTKELiveFlags[p]]];

iTKEProjQ[p_] := AssociationQ[p] && SubsetQ[Keys[p], {"Tier", "N", "M", "Ids", "Ix", "Codes", "Node", "Edge", "Inc", "Text"}];

Options[SourceVaultTheKGWalkMatrix] = {"TypeWeights" -> Automatic, "RoleWeights" -> Automatic, "SizeExponent" -> 0.5, "MaxEdgeSize" -> 500};
SourceVaultTheKGWalkMatrix[p_Association, opts___] := Module[{o = iTKEOpts[SourceVaultTheKGWalkMatrix, {opts}], tw, rw, n, m, d, q, inc, layer, status, small, live, member, use, e, v,
    types, roles, tab, at, omega, up, down, a, sum},
  If[! AssociationQ[o], Return[o]];
  If[! iTKEProjQ[p], Return[iTKEBadArg["projection"]]];
  tw = iTKETypeTable[o["TypeWeights"]]; rw = iTKERoleTable[o["RoleWeights"]];
  If[tw === $Failed, Return[iTKEBadArg["TypeWeights"]]]; If[rw === $Failed, Return[iTKEBadArg["RoleWeights"]]];
  If[! iTKENumQ[o["SizeExponent"]], Return[iTKEBadArg["SizeExponent"]]];
  If[! iTKENumQ[o["MaxEdgeSize"]] && o["MaxEdgeSize"] =!= Infinity, Return[iTKEBadArg["MaxEdgeSize"]]];
  n = p["N"]; m = p["M"]; d = n + m; q = p["Edge"]; inc = p["Inc"];
  {layer, status, small} = If[m === 0, {{}, {}, {}}, {iTKELayerFlags[p], iTKEStatusFlags[p], Boole[Thread[q["Size"] <= o["MaxEdgeSize"]]]}];
  a = If[m === 0 || inc["Edge"] === {}, If[d === 0, {}, SparseArray[{}, {d, d}, 0.]],
    live = iTKEPacked[layer status small];
    (* a candidate is not walked through as a member either; a hyperedge that is only too large stays as an end *)
    member = iTKELiveRows[p];
    use = live[[inc["Edge"]]] member[[inc["Member"]]];
    e = Pick[inc["Edge"], use, 1]; v = Pick[inc["Member"], use, 1];
    types = p["Codes"]["Type"]; roles = p["Codes"]["Role"];
    tab[dir_] := N[Flatten[Table[Lookup[Lookup[Lookup[rw, t, <||>], dir, <||>], r, 1.], {t, types}, {r, roles}]]];
    at = (q["Type"][[e]] - 1) Length[roles] + Pick[inc["Role"], use, 1];
    omega = N[Lookup[tw, types, 1.]][[q["Type"]]] Ramp[q["Weight"]] N[Clip[q["Size"], {1, Infinity}]]^(-N[o["SizeExponent"]]);
    up = omega[[e]] tab["Up"][[at]] Ramp[Pick[inc["Up"], use, 1]];
    down = tab["Down"][[at]] Ramp[Pick[inc["Down"], use, 1]];
    If[e === {}, SparseArray[{}, {d, d}, 0.],
      SparseArray[Transpose[{Join[v, n + e], Join[n + e, v]}] -> Join[up, down], {d, d}, 0.]]];
  sum = If[d === 0, {}, iTKEPacked[Normal[a . ConstantArray[1., d]]]];
  <|"N" -> n, "M" -> m,
    "PT" -> If[d === 0, {}, Transpose[DiagonalMatrix[SparseArray[1./(sum + 1. - Unitize[sum])]] . a]],
    "RowSum" -> sum, "Dangling" -> iTKEWhere[1 - Unitize[sum]],
    "Skipped" -> <|"Layer" -> n + iTKEWhere[1 - layer], "Status" -> n + iTKEWhere[layer (1 - status)], "Size" -> n + iTKEWhere[layer status (1 - small)]|>,
    "Params" -> <|"TypeWeights" -> tw, "RoleWeights" -> rw, "SizeExponent" -> N[o["SizeExponent"]], "MaxEdgeSize" -> o["MaxEdgeSize"]|>,
    "Tier" -> p["Tier"], "ContentKey" -> Lookup[p, "ContentKey", None]|>];
SourceVaultTheKGWalkMatrix[___] := iTKEBadArg["projection, options"];

(* s: (N+M) x G, dense, each column of the sum 1. The mass of the rows with no way out goes back to the seeds, so every column keeps
   the sum 1. Only the rows of the seeds get the restart, so s is kept as those rows. *)
iTKEPPR[pt_, dang_List, s_, r_, maxIt_, tol_] := Module[{x = s, xn, on, part, lost},
  on = iTKEWhere[Unitize[Total[s, {2}]]]; part = s[[on]];
  Do[
    lost = If[dang === {}, ConstantArray[0., Last[Dimensions[s]]], Total[x[[dang]]]];
    xn = (1. - r) (pt . x);
    xn[[on]] = xn[[on]] + part . DiagonalMatrix[r + (1. - r) lost];
    If[Total[Abs[xn - x], 2] < tol, x = xn; Break[]];
    x = xn, {maxIt}];
  x];

Options[SourceVaultTheKGPPR] = {"Restart" -> 0.25, "MaxIterations" -> 40, "Tolerance" -> 1.*^-6};
SourceVaultTheKGPPR[mat_Association, s0 : (_List | _SparseArray), opts___] := Module[{o = iTKEOpts[SourceVaultTheKGPPR, {opts}], d, s, one, sums, x},
  If[! AssociationQ[o], Return[o]];
  If[! SubsetQ[Keys[mat], {"N", "M", "PT", "Dangling"}], Return[iTKEBadArg["matrix"]]];
  If[! (iTKENumQ[o["Restart"]] && 0 < o["Restart"] <= 1), Return[iTKEBadArg["Restart"]]];
  If[! (IntegerQ[o["MaxIterations"]] && o["MaxIterations"] >= 0), Return[iTKEBadArg["MaxIterations"]]];
  If[! iTKENumQ[o["Tolerance"]], Return[iTKEBadArg["Tolerance"]]];
  d = mat["N"] + mat["M"]; s = Normal[s0]; one = VectorQ[s];
  If[Length[s] =!= d || d === 0, Return[iTKEBadArg["start vector"]]];
  If[one, s = Transpose[{s}]];
  s = iTKEPacked[Quiet[N[s]]];
  If[! MatrixQ[s, NumberQ] || Last[Dimensions[s]] === 0 || Min[s] < 0, Return[iTKEBadArg["start vector"]]];
  sums = Total[s]; If[Min[sums] <= 0, Return[iTKEBadArg["start vector"]]];
  x = iTKEPPR[mat["PT"], mat["Dangling"], s . DiagonalMatrix[1./sums], N[o["Restart"]], o["MaxIterations"], N[o["Tolerance"]]];
  If[one, x[[All, 1]], x]];
SourceVaultTheKGPPR[___] := iTKEBadArg["matrix, start vector, options"];

SourceVaultTheKGLift[x_List, pi0_List] /; VectorQ[pi0] && Length[x] === Length[pi0] && x =!= {} := x/(pi0 + 1./Length[x]);
SourceVaultTheKGLift[___] := iTKEBadArg["x, pi0"];

Options[SourceVaultTheKGDescend] = {"Ratio" -> 0.6};
SourceVaultTheKGDescend[children_Association, mass_Association, root : Except[_Rule | _RuleDelayed], opts___] := Module[
  {o = iTKEOpts[SourceVaultTheKGDescend, {opts}], ratio, cur = root, seen, out, m, kids, best, share},
  If[! AssociationQ[o], Return[o]];
  ratio = o["Ratio"]; If[! iTKENumQ[ratio], Return[iTKEBadArg["Ratio"]]];
  m[k_] := N[Lookup[mass, Key[k], 0.]];
  seen = {cur}; out = {<|"Id" -> cur, "Share" -> 1.|>};
  While[True,
    kids = Complement[Replace[Lookup[children, Key[cur], {}], Except[_List] -> {}], seen];
    If[kids === {} || m[cur] <= 0, Break[]];
    best = First[SortBy[kids, {-m[#] &, Identity}]]; share = m[best]/m[cur];
    If[m[best] <= 0 || share < ratio, Break[]];
    AppendTo[out, <|"Id" -> best, "Share" -> share|>]; AppendTo[seen, best]; cur = best];
  out];
SourceVaultTheKGDescend[___] := iTKEBadArg["children, mass, root, options"];

(* ---------------- 3. the context of one call ----------------
   iTKEOpen[f, {opts}] gives the options of f and
     "Tier" (what the caller may use), "MaxPL" (a number), "Proj" (rows above MaxPL are gone; "OuterRows" when rows were taken out),
     "Outer" (the context before MaxPL, or None), "Given" (the projection came from the caller), "Stamp", "Start", "Prep"
   or <|"Status" -> "NoProjection", "Reason"|>, or a Failure. *)
$iTKECommon = {"Tier" -> "c", "MaxPL" -> Automatic, "Projection" -> Automatic, "TimeBudget" -> 1.0};

(* the memory: slot -> {stamp, value}. Every slot names its tier; a newer stamp replaces the older value. The time spent on filling
   it is not counted in the time budget of the call. *)
If[! AssociationQ[$iTKEMemo], $iTKEMemo = <||>];
If[! NumberQ[$iTKEPrep], $iTKEPrep = 0.];
$iTKEInPrep = False;
SetAttributes[iTKEKeep, HoldRest];
iTKEKeep[{slot_, stamp_}, make_] := Module[{h = Lookup[$iTKEMemo, Key[slot], None], t, v},
  If[ListQ[h] && First[h] === stamp, Return[Last[h]]];
  h = None; $iTKEMemo = KeyDrop[$iTKEMemo, {slot}];
  {t, v} = AbsoluteTiming[Block[{$iTKEInPrep = True}, make]];
  If[! TrueQ[$iTKEInPrep], $iTKEPrep += t];
  $iTKEMemo[slot] = {stamp, v}; v];
iTKEForget[] := ($iTKEMemo = <||>;);
iTKESlot[c_, kind_] := {c["Tier"], kind, c["Given"], c["Outer"] =!= None};
(* iTKELiveRows of the projection of the call, made once: it is asked for at every ranking and for every candidate *)
iTKELive[c_] := iTKEKeep[{iTKESlot[c, "LiveRows"], c["Stamp"]}, iTKELiveRows[c["Proj"]]];

(* the projection without what is above mp: rows, the hyperedges that have them as members, summaries. The rows are numbered anew
   ("OuterRows" gives the numbers before), so that nothing of what was taken out acts on a result, not even as a number of rows. *)
iTKERestrict[p_, mp_] := Module[{n = p["N"], m = p["M"], inc = p["Inc"], ok, okN, okE, cut, hide, before, rows, ns, es, new, node, edge, use, ids, ix, text, pos, dir, tail, head, cols},
  cols[a_, k_] := Map[#[[k]] &, a];
  okN = If[n === 0, {}, UnitStep[mp - p["Node"]["PL"]]]; okE = If[m === 0, {}, UnitStep[mp - p["Edge"]["PL"]]];
  While[True,
    ok = Join[okN, okE]; before = okE;
    cut = If[m === 0, {}, DeleteDuplicates[Pick[inc["Edge"], ok[[inc["Member"]]], 0]]];
    If[cut =!= {}, okE[[cut]] = 0];
    If[okE === before, Break[]]];
  hide = If[m === 0, {}, iTKEWhere[MapThread[Boole[#1 === 1 && #2 > mp && #3 =!= ""] &, {okE, p["Edge"]["SummaryPL"], p["Edge"]["Summary"]}]]];
  If[hide === {} && ! MemberQ[ok, 0], Return[p]];
  ns = iTKEWhere[okN]; es = iTKEWhere[okE]; rows = Join[ns, n + es];
  new = ConstantArray[0, n + m]; If[rows =!= {}, new[[rows]] = Range[Length[rows]]];
  edge = p["Edge"]; text = p["Text"];
  If[hide =!= {},
    edge["Summary"] = ReplacePart[edge["Summary"], Thread[hide -> ""]];
    edge["SummaryPL"] = iTKEPacked[ReplacePart[edge["SummaryPL"], Thread[hide -> edge["PL"][[hide]]]]];
    text = ReplacePart[text, Map[n + # -> SourceVault`TheKGPrivate`iTKGRowText[edge["Label"][[#]], "", edge["Tags"][[#]]] &, hide]]];
  node = cols[p["Node"], ns]; edge = cols[edge, es]; ids = p["Ids"][[rows]]; ix = AssociationThread[ids, Range[Length[ids]]];
  use = If[m === 0, {}, iTKEWhere[okE[[inc["Edge"]]]]]; inc = cols[inc, use];
  If[use =!= {}, inc["Member"] = new[[inc["Member"]]]; inc["Edge"] = new[[n + inc["Edge"]]] - Length[ns]];
  pos = If[use === {}, {}, Transpose[{inc["Member"], inc["Edge"]}]]; dir = inc["Dir"];
  tail = Pick[pos, dir, 0 | 1]; head = Pick[pos, dir, 0 | 2];
  With[{dim = {Length[rows], Length[es]}, mat = SourceVault`TheKGPrivate`iTKGIncidence, by = SourceVault`TheKGPrivate`iTKGByName, codes = p["Codes"]},
    Join[p, <|"N" -> Length[ns], "M" -> Length[es], "Ids" -> ids, "Ix" -> ix, "Alias" -> Select[p["Alias"], KeyExistsQ[ix, #] &],
      "Node" -> node, "Edge" -> edge, "Inc" -> inc, "Text" -> text[[rows]],
      "H" -> mat[pos, inc["Up"], dim], "Bt" -> mat[tail, ConstantArray[1., Length[tail]], dim], "Bh" -> mat[head, ConstantArray[1., Length[head]], dim],
      "ByType" -> by[edge["Type"], codes["Type"]], "ByRole" -> by[inc["Role"], codes["Role"]], "ByKind" -> by[node["Kind"], codes["Kind"]],
      "Warnings" -> {}, "ContentKey" -> {p["ContentKey"], mp}, "TextKey" -> {p["TextKey"], mp}, "OuterRows" -> rows|>]]];

iTKENoProjection[why_] := <|"Status" -> "NoProjection", "Reason" -> why|>;
iTKEOpen[f_, args_List] := Module[{o = iTKEOpts[f, args], mp, p, given, t, c, cut},
  If[! AssociationQ[o], Return[o]];
  If[! iTKEStoreQ[], Return[iTKENoStore[]]];
  If[! MemberQ[{"c", "l"}, o["Tier"]], Return[iTKEBadArg["Tier"]]];
  mp = o["MaxPL"];
  If[mp =!= Automatic && ! (iTKENumQ[mp] && mp <= 1), Return[iTKEBadArg["MaxPL"]]];
  If[! (o["TimeBudget"] === Infinity || iTKENumQ[o["TimeBudget"]]), Return[iTKEBadArg["TimeBudget"]]];
  given = o["Projection"] =!= Automatic;
  If[given,
    p = o["Projection"];
    If[MissingQ[p], Return[iTKENoProjection[If[Length[p] > 0, First[p], "NotBuilt"]]]];
    If[! iTKEProjQ[p] || ! MemberQ[{"c", "l"}, p["Tier"]], Return[iTKEBadArg["Projection"]]];
    t = p["Tier"]; If[SourceVault`TheKGPrivate`iTKGTierFor[t] =!= t, Return[iTKENoProjection["NotVisible"]]],
    t = SourceVault`TheKGPrivate`iTKGTierFor[o["Tier"]];
    p = SourceVault`TheKGPrivate`iTKGProjection[t];
    If[! AssociationQ[p], Return[iTKENoProjection[If[MissingQ[p] && Length[p] > 0, First[p], "NotBuilt"]]]]];
  c = Join[KeyDrop[o, "Projection"], <|"Tier" -> t, "MaxPL" -> 1., "Proj" -> p, "Outer" -> None, "Given" -> given, "Stamp" -> {p["ContentKey"], p["TextKey"], If[given, p, None]}|>];
  If[mp =!= Automatic && mp < 1,
    cut = iTKEKeep[{{t, "Cut", given, True}, {c["Stamp"], N[mp]}}, iTKERestrict[p, N[mp]]];
    If[KeyExistsQ[cut, "OuterRows"] || cut["Edge"] =!= p["Edge"], c = Join[c, <|"MaxPL" -> N[mp], "Proj" -> cut, "Outer" -> c, "Stamp" -> {c["Stamp"], N[mp]}|>]]];
  Join[c, <|"Start" -> AbsoluteTime[], "Prep" -> $iTKEPrep|>]];

(* the time budget is used up *)
iTKELateQ[c_] := With[{b = c["TimeBudget"]}, b =!= Infinity && (b <= 0 || AbsoluteTime[] - c["Start"] - ($iTKEPrep - c["Prep"]) > b)];
(* the number of a row in the projection of the store, for what is given to the caller *)
iTKEOuterRow[c_, i_Integer] := If[KeyExistsQ[c["Proj"], "OuterRows"], c["Proj"]["OuterRows"][[i]], i];
(* the PrivacyLevel of a row, with its summary *)
iTKERowPL[p_, i_Integer] := If[i <= p["N"], p["Node"]["PL"][[i]], Max[p["Edge"]["PL"][[i - p["N"]]], p["Edge"]["SummaryPL"][[i - p["N"]]]]];
iTKERowsPL[p_, rows_List] := Max[0., iTKERowPL[p, #] & /@ rows];
iTKEExit[value_, pl_] := SourceVault`TheKGPrivate`iTKGExit[value, pl];
(* a reference -> its row in the projection of the call, else 0. Only the aliases of this projection are used: with the aliases of
   the tier l a call for the tier c could tell what is in l. *)
iTKERow[c_, ref_] := With[{p = c["Proj"]}, With[{id = Block[{SourceVault`TheKGPrivate`$iTKGAliasTable = <|c["Tier"] -> p["Alias"]|>},
    SourceVault`TheKGPrivate`iTKGIdIn[ref, {c["Tier"]}]]}, If[StringQ[id], Lookup[p["Ix"], id, 0], 0]]];

(* ---------------- 4. rows, masses and paths on the matrix ---------------- *)
iTKEMatrix[c_] := iTKEKeep[{iTKESlot[c, "Matrix"], {c["Stamp"], $SourceVaultTheKGTypeWeights, $SourceVaultTheKGRoleWeights}}, SourceVaultTheKGWalkMatrix[c["Proj"]]];
(* the PPR from all nodes alike *)
iTKEPi0[c_, r_] := iTKEKeep[{iTKESlot[c, {"Pi0", N[r]}], {c["Stamp"], $SourceVaultTheKGTypeWeights, $SourceVaultTheKGRoleWeights}},
  With[{n = c["Proj"]["N"], m = c["Proj"]["M"]}, SourceVaultTheKGPPR[iTKEMatrix[c], Join[ConstantArray[1., n], ConstantArray[0., m]], "Restart" -> r]]];
(* the start matrix: one column per group of iTKESeedGroups *)
iTKEStart[p_, groups_List] := Module[{s = ConstantArray[0., {p["N"] + p["M"], Length[groups]}]},
  Do[Scan[(s[[#["Row"], g]] += #["W"]) &, groups[[g]]["Seeds"]], {g, Length[groups]}]; s];
(* "X": (N+M) x G. Everything else about the groups (OR, one left out) is a linear combination of its columns *)
iTKEWalk[c_, {}, r_] := None;
iTKEWalk[c_, groups_List, r_] := With[{mat = iTKEMatrix[c], pi0 = iTKEPi0[c, r]},
  If[! AssociationQ[mat] || ! VectorQ[pi0], None,
    <|"X" -> SourceVaultTheKGPPR[mat, iTKEStart[c["Proj"], groups], "Restart" -> r], "Pi0" -> pi0, "W" -> N[#["Weight"] & /@ groups], "Groups" -> groups|>]];
(* the OR of the groups at the positions gs *)
iTKEOr[w_Association, gs_List] := With[{k = w["W"][[gs]]}, w["X"][[All, gs]] . (k/Total[k])];
iTKEOr[w_Association] := iTKEOr[w, Range[Length[w["W"]]]];
iTKEScore[x_List, pi0_List] := x Log[1. + SourceVaultTheKGLift[x, pi0]];

(* N x M, 1 where the node is a leaf of the hyperedge, through the nesting. Large hyperedges are in it (their mass is the sum over their
   members), candidates are not. {} when there is no node or no hyperedge. *)
iTKELeaves[c_] := iTKEKeep[{iTKESlot[c, "Leaves"], c["Stamp"]}, Module[{p = c["Proj"], n, m, e, v, use, flat, nest, nodeQ, a, b},
  n = p["N"]; m = p["M"];
  If[n === 0 || m === 0, {},
    use = iTKELiveFlags[p][[p["Inc"]["Edge"]]] iTKELiveRows[p][[p["Inc"]["Member"]]];
    e = Pick[p["Inc"]["Edge"], use, 1]; v = Pick[p["Inc"]["Member"], use, 1]; nodeQ = If[v === {}, {}, UnitStep[n - v]];
    flat[i_, j_, dim_] := If[i === {}, SparseArray[{}, dim, 0.], SparseArray[Transpose[{i, j}] -> ConstantArray[1., Length[i]], dim, 0.]];
    a = flat[Pick[v, nodeQ, 1], Pick[e, nodeQ, 1], {n, m}];
    nest = flat[Pick[v, nodeQ, 0] - n, Pick[e, nodeQ, 0], {m, m}];
    If[MemberQ[nodeQ, 0],
      b = a; While[True, b = N[Unitize[a + b . nest]]; If[Total[b, 2] === Total[a, 2], Break[]]; a = b]];
    a]]];
(* the mass of every hyperedge (1..M): the sum of x over its leaves *)
iTKEMass[c_, x_List] := With[{l = iTKELeaves[c], p = c["Proj"]}, If[l === {}, ConstantArray[0., p["M"]], Normal[x[[;; p["N"]]] . l]]];
(* row of a hyperedge -> the rows of the hyperedges that are its members *)
iTKEChildren[p_] := Module[{live, js},
  If[p["M"] === 0, Return[<||>]];
  live = iTKELiveRows[p];
  js = iTKEWhere[UnitStep[p["Inc"]["Member"] - p["N"] - 1] live[[p["Inc"]["Member"]]] live[[p["N"] + p["Inc"]["Edge"]]]];
  GroupBy[Transpose[{p["N"] + p["Inc"]["Edge"][[js]], p["Inc"]["Member"][[js]]}], First -> Last]];

(* the way back from a row to the seeds: at each step to the row j with the largest x(j) A[j, v]; a seed among them goes first.
   {v, ..., seed}, at most "steps" steps; the last one is not a seed when none was reached. *)
iTKEBack[mat_, x_List, v_Integer, seeds_List, steps_ : 4] := Module[{path = {v}, row, js, a, k},
  Do[
    If[MemberQ[seeds, Last[path]], Break[]];
    row = mat["PT"][[Last[path]]]; js = Flatten[row["NonzeroPositions"]];
    If[js === {}, Break[]];
    a = row["NonzeroValues"] mat["RowSum"][[js]] x[[js]];
    k = Select[Range[Length[js]], a[[#]] > 0 && ! MemberQ[path, js[[#]]] &];
    k = With[{s = Select[k, MemberQ[seeds, js[[#]]] &]}, If[s === {}, k, s]];
    If[k === {}, Break[]];
    AppendTo[path, js[[First[MinimalBy[k, -a[[#]] &]]]]], {steps}];
  path];

(* ---------------- 5. the lexical index (spec 11.2) ----------------
   <|"Version", "Tier", "TextKey", "Rows" (document -> row), "Vocab" -> <|"t:word" | "u:char" | "b:2 chars" -> column|>, "W" (documents x terms:
     the BM25 weights), "DL" (documents x 3 streams), "DF", "Stream" (per column)|>
   A score is the sum of the columns of the terms of the query. The words are cut by SourceVault_lexical.wl; the unigrams have no Hiragana.
   $iTKELexChunk documents are cut at a time: the lists of strings are what takes the memory. *)
If[! IntegerQ[$SourceVaultTheKGLexicalInlineMax], $SourceVaultTheKGLexicalInlineMax = 5000];
$iTKELexVersion = 1;
$iTKELexChunk = 2000;
$iTKEStreams = {"token", "unigram", "bigram"};
$iTKEPrefix = {"t:", "u:", "b:"};
$iTKEStreamWeights = {1.0, 0.35, 0.65};
{$iTKEk1, $iTKEb} = {1.2, 0.75};
iTKECutterQ[] := iTKEDef[SourceVault`SourceVaultNormalizeSearchText] && iTKEDef[SourceVault`SourceVaultSearchTerms];
iTKEHiraganaQ[s_String] := StringLength[s] === 1 && 12352 <= First[ToCharacterCode[s]] <= 12447;

(* many texts in one call, held apart by a sign that the normalization leaves alone. If the parts do not come back in the same number,
   one by one. *)
$iTKESep = FromCharacterCode[11199];
iTKENormalize[texts_List] := Join @@ (iTKENormalizeSome /@ Partition[texts, UpTo[100]]);
iTKENormalizeSome[texts_List] := Module[{r},
  r = StringTrim /@ StringSplit[SourceVault`SourceVaultNormalizeSearchText[StringJoin[Riffle[texts, " " <> $iTKESep <> " "]]], $iTKESep, All];
  If[Length[r] === Length[texts] && AllTrue[r, StringQ], r, SourceVault`SourceVaultNormalizeSearchText /@ texts]];

(* the documents: every node; the hyperedges with a label or a summary *)
iTKEDocRows[p_] := Join[Range[p["N"]], p["N"] + If[p["M"] === 0, {}, iTKEWhere[MapThread[Boole[#1 =!= "" || #2 =!= ""] &, {p["Edge"]["Label"], p["Edge"]["Summary"]}]]]];
iTKEDocTexts[p_, rows_List] := With[{surface = Join[p["Node"]["Surface"], p["Edge"]["Surface"]]},
  Map[StringTake[StringJoin[Riffle[Prepend[surface[[#]], p["Text"][[#]]], "\n"]], UpTo[400]] &, rows]];

(* sorted integers -> {values, counts} *)
iTKERuns[{}] := {{}, {}};
iTKERuns[l_List] := With[{at = Prepend[1 + iTKEWhere[Unitize[Differences[l]]], 1]}, {l[[at]], Differences[Append[at, Length[l] + 1]]}];

(* the weights from the counts. d, t, tf: document, column, count; of a stream without any term the mean length counts as 1 *)
iTKEWeigh[d_, t_, tf_, dl_, stream_, nDoc_, nTerm_] := Module[{df, idf, avg, s, k},
  If[d === {}, Return[{SparseArray[{}, {Max[nDoc, 1], Max[nTerm, 1]}, 0.], ConstantArray[0, nTerm]}]];
  df = ConstantArray[0, nTerm]; With[{r = iTKERuns[Sort[t]]}, df[[First[r]]] = Last[r]];
  idf = Log[1. + (nDoc - df + 0.5)/(df + 0.5)];
  avg = N[Mean[dl]]; avg = avg + 1. - Unitize[avg];
  s = stream[[t]];
  k = $iTKEk1 (1. - $iTKEb + $iTKEb Flatten[dl][[3 (d - 1) + s]]/avg[[s]]);
  {SparseArray[Transpose[{d, t}] -> $iTKEStreamWeights[[s]] idf[[t]] tf ($iTKEk1 + 1.)/(tf + k), {nDoc, nTerm}, 0.], df}];

iTKELexMake[p_] := Module[{rows = iTKEDocRows[p], nDoc, voc, terms = {}, used = 0, stream = {}, dl = {}, ds = {}, ts = {}, fs = {}, cut, one, w, df, at, base = 2^32},
  nDoc = Length[rows];
  (* the terms of one stream of one block, as base*document + number. The numbers count the distinct terms block by block;
     they become columns at the end, so that the large table is made only once *)
  one[lists_, s_, from_] := Module[{flat = Join @@ lists, doc, uniq, ids},
    If[flat === {}, Return[{}]];
    doc = Join @@ MapThread[ConstantArray, {from + Range[Length[lists]], Length /@ lists}];
    uniq = DeleteDuplicates[flat]; If[s === 2, uniq = Select[uniq, ! iTKEHiraganaQ[#] &]];
    ids = iTKEPacked[Lookup[AssociationThread[uniq, used + Range[Length[uniq]]], flat, 0]];
    terms = {terms, ($iTKEPrefix[[s]] <> #) & /@ uniq}; used += Length[uniq];
    iTKEPacked[Pick[base doc + ids, Unitize[ids], 1]]];
  Do[
    cut = SourceVault`SourceVaultSearchTerms /@ iTKENormalize[iTKEDocTexts[p, rows[[from + 1 ;; Min[from + $iTKELexChunk, nDoc]]]]];
    w = Table[one[Lookup[cut, $iTKEStreams[[s]]], s, from], {s, 3}];
    dl = {dl, Transpose[Table[Module[{r = iTKERuns[Quotient[w[[s]], base]], u = ConstantArray[0, Length[cut]]}, If[First[r] =!= {}, u[[First[r] - from]] = Last[r]]; u], {s, 3}]]};
    With[{r = iTKERuns[Sort[iTKEPacked[Join @@ w]]]}, If[First[r] =!= {}, ds = {ds, Quotient[First[r], base]}; ts = {ts, Mod[First[r], base]}; fs = {fs, Last[r]}]],
    {from, 0, nDoc - 1, $iTKELexChunk}];
  terms = Flatten[terms]; voc = DeleteDuplicates[terms]; stream = iTKEPacked[Lookup[<|"t" -> 1, "u" -> 2, "b" -> 3|>, StringTake[voc, 1]]];
  voc = AssociationThread[voc, Range[Length[voc]]]; at = iTKEPacked[Lookup[voc, terms]]; terms = Null;
  ts = iTKEPacked[Flatten[ts]]; If[ts =!= {}, ts = at[[ts]]];
  dl = iTKEPacked[Partition[Flatten[dl], 3]];
  {w, df} = iTKEWeigh[iTKEPacked[Flatten[ds]], ts, iTKEPacked[Flatten[fs]], dl, stream, nDoc, Length[voc]];
  <|"Version" -> $iTKELexVersion, "Tier" -> p["Tier"], "TextKey" -> p["TextKey"], "Rows" -> iTKEPacked[rows], "Vocab" -> voc, "W" -> w, "DL" -> dl, "DF" -> iTKEPacked[df], "Stream" -> stream|>];

(* the index of a projection that MaxPL made smaller, from the index of the whole one: the counts are read back from the weights and
   weighed again, so that the documents that were taken out do not act on the frequencies. A hyperedge that stays but has a summary above
   MaxPL ("again") is cut anew from the text that is left, its label and tags; without a label it is no document any more. *)
iTKELexCut[lex_, outer_, p_] := Module[{nDoc = Length[lex["Rows"]], keep, new, d, t, w, s, df, idf, avg, k, y, tf = {}, on, rows, dl, hid = {}, again = {}, old, docs, cut, voc = lex["Vocab"], stream = lex["Stream"], more = {}, add = {}, row},
  rows = p["OuterRows"]; new = ConstantArray[0, outer["N"] + outer["M"]]; If[rows =!= {}, new[[rows]] = Range[Length[rows]]];
  If[outer["M"] > 0,
    hid = outer["N"] + iTKEWhere[MapThread[Boole[#1 =!= "" && #2 > p["CutPL"]] &, {outer["Edge"]["Summary"], outer["Edge"]["SummaryPL"]}]];
    hid = Select[hid, new[[#]] > 0 &]; again = Select[hid, p["Edge"]["Label"][[new[[#]] - p["N"]]] =!= "" &];
    If[hid =!= again, new[[Complement[hid, again]]] = 0]];
  keep = iTKEWhere[Unitize[new[[lex["Rows"]]]]];
  on = ConstantArray[0, nDoc]; If[keep =!= {}, on[[keep]] = Range[Length[keep]]];
  (* the documents that are read back from the index: all that stay, without those that are cut anew *)
  old = on; If[again =!= {}, docs = ConstantArray[0, Length[new]]; docs[[lex["Rows"]]] = Range[nDoc]; docs = docs[[again]]; old[[docs]] = 0];
  {d, t} = If[Length[lex["W"]["NonzeroPositions"]] === 0, {{}, {}}, Transpose[lex["W"]["NonzeroPositions"]]]; w = lex["W"]["NonzeroValues"];
  If[d =!= {},
    s = lex["Stream"][[t]]; df = lex["DF"]; idf = Log[1. + (nDoc - df + 0.5)/(df + 0.5)];
    avg = N[Mean[lex["DL"]]]; avg = avg + 1. - Unitize[avg];
    k = $iTKEk1 (1. - $iTKEb + $iTKEb Flatten[lex["DL"]][[3 (d - 1) + s]]/avg[[s]]);
    y = w/($iTKEStreamWeights[[s]] idf[[t]]); tf = Round[y k/($iTKEk1 + 1. - y)];
    With[{u = Unitize[old[[d]]]}, d = old[[Pick[d, u, 1]]]; t = Pick[t, u, 1]; tf = Pick[tf, u, 1]]];
  dl = lex["DL"][[keep]];
  If[again =!= {},
    cut = SourceVault`SourceVaultSearchTerms /@ iTKENormalize[iTKEDocTexts[p, new[[again]]]]; docs = on[[docs]];
    Do[row = Table[Module[{terms = Lookup[cut[[i]], $iTKEStreams[[j]], {}], c},
        If[j === 2, terms = Select[terms, ! iTKEHiraganaQ[#] &]]; c = Counts[($iTKEPrefix[[j]] <> #) & /@ terms];
        (* the text begins elsewhere now, so it may have words that the index does not know *)
        Scan[If[! KeyExistsQ[voc, #], voc[#] = Length[voc] + 1; more = {more, j}] &, Keys[c]];
        add = {add, KeyValueMap[iTKETerm[docs[[i]], voc[#1], #2] &, c]}; Length[terms]], {j, 3}];
      dl[[docs[[i]]]] = row, {i, Length[again]}];
    add = List @@@ Flatten[add]; stream = Join[stream, Flatten[more]];
    If[add =!= {}, {d, t, tf} = MapThread[Join, {{d, t, tf}, Transpose[add]}]]];
  {w, df} = iTKEWeigh[iTKEPacked[d], iTKEPacked[t], iTKEPacked[tf], dl, iTKEPacked[stream], Length[keep], Length[voc]];
  Join[lex, <|"TextKey" -> p["TextKey"], "Rows" -> new[[lex["Rows"][[keep]]]], "Vocab" -> voc, "W" -> w, "DL" -> dl, "DF" -> df, "Stream" -> iTKEPacked[stream]|>]];

iTKELexQ[x_, t_, key_] := AssociationQ[x] && Lookup[x, "Version", 0] === $iTKELexVersion && Lookup[x, "Tier", ""] === t && Lookup[x, "TextKey", None] === key && Head[Lookup[x, "W", None]] === SparseArray;
iTKELexFile[t_] := If[StringQ[SourceVault`TheKGPrivate`iTKGLocalRoot[]], SourceVault`TheKGPrivate`iTKGLocalFile["Lexical", t], None];
iTKELexRead[t_, key_] := Module[{f = iTKELexFile[t], x},
  If[! StringQ[f] || SourceVault`TheKGPrivate`iTKGFileStamp[f] === None, Return[None]];
  x = SourceVault`TheKGPrivate`iTKGReadWXF[f]; If[iTKELexQ[x, t, key], x, None]];
iTKELexStamp[c_] := {c["Proj"]["TextKey"], If[c["Given"], Last[c["Stamp"]], None]};

(* the index of the call, or Missing["NoLexicalIndex"]. In the memory, from the file, or made here when it is small. A file that does
   not fit is looked at again only after it has changed. *)
iTKELexical[c_] := Module[{p = c["Proj"], t = c["Tier"], slot = iTKESlot[c, "Lexical"], stamp, small, h, file, x = None},
  If[! iTKECutterQ[], Return[Missing["NoLexicalIndex"]]];
  stamp = If[c["Outer"] === None, iTKELexStamp[c], c["Stamp"]];
  h = Lookup[$iTKEMemo, Key[slot], None]; If[ListQ[h] && First[h] === stamp, Return[Last[h]]];
  small = Length[iTKEDocRows[p]] <= $SourceVaultTheKGLexicalInlineMax;
  Which[
    small && (c["Outer"] =!= None || c["Given"]), iTKEKeep[{slot, stamp}, iTKELexMake[p]],
    c["Outer"] =!= None, x = iTKELexical[c["Outer"]]; If[AssociationQ[x], iTKEKeep[{slot, stamp}, iTKELexCut[x, c["Outer"]["Proj"], Append[p, "CutPL" -> c["MaxPL"]]]], x],
    c["Given"], Missing["NoLexicalIndex"],
    True,
    file = iTKELexFile[t]; file = {If[StringQ[file], SourceVault`TheKGPrivate`iTKGFileStamp[file], None], p["TextKey"]};
    (* {the file and the TextKey that did not fit} *)
    If[First[file] =!= None && Lookup[$iTKEMemo, Key[{t, "LexicalNoFit"}], None] =!= file,
      x = iTKEKeep[{{t, "LexicalRead"}, file}, iTKELexRead[t, p["TextKey"]]]; $iTKEMemo = KeyDrop[$iTKEMemo, {{t, "LexicalRead"}}];
      If[x === None, $iTKEMemo[{t, "LexicalNoFit"}] = file]];
    Which[AssociationQ[x], iTKEKeep[{slot, stamp}, x], small, iTKEKeep[{slot, stamp}, iTKELexMake[p]], True, Missing["NoLexicalIndex"]]]];

(* the terms of texts, each cut by itself, as keys of "Vocab". A single Hiragana is no term. *)
iTKEQueryTerms[texts_List] := DeleteDuplicates[Flatten[Map[Function[q, With[{x = SourceVault`SourceVaultSearchTerms[SourceVault`SourceVaultNormalizeSearchText[q]]},
  Table[($iTKEPrefix[[s]] <> #) & /@ Select[Lookup[x, $iTKEStreams[[s]], {}], ! iTKEHiraganaQ[#] &], {s, 3}]]], texts]]];
(* for a question the owner did not write (the title of a window): the runs that carry the meaning, the longest first *)
$iTKEKeywordRuns = RegularExpression["[\\x{3400}-\\x{4DBF}\\x{4E00}-\\x{9FFF}\\x{3005}]{2,}|[\\x{30A1}-\\x{30FA}\\x{30FC}]{3,}|[a-z0-9]{3,}"];
iTKEKeywords[text_String] := If[! iTKECutterQ[], {}, Take[SortBy[DeleteDuplicates[StringCases[SourceVault`SourceVaultNormalizeSearchText[text], $iTKEKeywordRuns]], -StringLength[#] &], UpTo[12]]];
iTKEKeywords[_] := {};
(* for the question of the chat: a run of kanji, katakana, letters and digits stays one word. Cut where the script changes, the last part of
   a compound looks like a word of its own, and a short title that has nothing but that part comes before the titles with the compound.
   A word has a kanji and 2 characters, or no kanji and 3 *)
$iTKEAskRuns = RegularExpression["[\\x{3400}-\\x{4DBF}\\x{4E00}-\\x{9FFF}\\x{3005}\\x{30A1}-\\x{30FA}\\x{30FC}a-z0-9]{2,}"];
$iTKEAskKanji = RegularExpression["[\\x{3400}-\\x{4DBF}\\x{4E00}-\\x{9FFF}\\x{3005}]"];
iTKEAskWords[text_String] := If[! iTKECutterQ[], {}, Take[SortBy[Select[DeleteDuplicates[StringCases[SourceVault`SourceVaultNormalizeSearchText[text], $iTKEAskRuns]],
  StringLength[#] >= 3 || StringContainsQ[#, $iTKEAskKanji] &], -StringLength[#] &], UpTo[12]]];
iTKEAskWords[_] := {};

(* {{row, score}...}, best first; the rows of "drop" are not in the documents. Weak matches are dropped (below 2, or below 0.4 of the best); so are candidates and withdrawn hyperedges *)
iTKELexTop[c_, lex_, terms_List, limit_, drop_ : {}] := Module[{at, v, s, on, live, k},
  at = DeleteCases[Lookup[lex["Vocab"], terms, 0], 0];
  If[at === {} || lex["Rows"] === {}, Return[{}]];
  v = ConstantArray[0., Length[lex["Vocab"]]]; v[[at]] = 1.;
  live = iTKELive[c]; If[drop =!= {}, live[[drop]] = 0];
  s = Normal[lex["W"] . v] live[[lex["Rows"]]];
  on = iTKEWhere[UnitStep[s - Max[2.0, 0.4 Max[s]]]];
  If[on === {}, Return[{}]];
  k = on[[Ordering[-s[[on]], UpTo[If[limit === Infinity, Length[on], limit]]]]];
  Transpose[{lex["Rows"][[k]], s[[k]]}]];
(* texts -> the ranking, or Missing["NoLexicalIndex"] *)
iTKELexSearch[c_, texts_List, limit_] := With[{lex = iTKELexical[c]}, If[AssociationQ[lex], iTKELexTop[c, lex, iTKEQueryTerms[texts], limit], lex]];

iTKENoIndex[] := <|"Status" -> "NoLexicalIndex", "Hint" -> If[iTKECutterQ[],
  "\:8a9e\:5f59\:7d22\:5f15\:304c\:307e\:3060\:7121\:3044\:304b\:53e4\:3044\:3002SourceVaultTheKGLexicalBuild[\"Tier\" -> All] \:3067\:4f5c\:308c\:308b\:3002", "SourceVault_lexical.wl \:304c\:8aad\:307f\:8fbc\:307e\:308c\:3066\:3044\:306a\:3044\:3002"]|>;

Options[SourceVaultTheKGLexicalRank] = Join[$iTKECommon, {"Limit" -> 30}];
SourceVaultTheKGLexicalRank[query_String, opts___] := Module[{c = iTKEOpen[SourceVaultTheKGLexicalRank, {opts}], hits},
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c]];
  If[! (c["Limit"] === Infinity || (IntegerQ[c["Limit"]] && c["Limit"] >= 0)), Return[iTKEBadArg["Limit"]]];
  hits = iTKELexSearch[c, {query}, c["Limit"]];
  If[! ListQ[hits], Return[iTKENoIndex[]]];
  iTKEExit[Map[<|"Id" -> c["Proj"]["Ids"][[First[#]]], "Row" -> iTKEOuterRow[c, First[#]], "Score" -> Last[#]|> &, hits], iTKERowsPL[c["Proj"], hits[[All, 1]]]]];
SourceVaultTheKGLexicalRank[___] := iTKEBadArg["query, options"];

(* one tier: <|"Status", "Docs", "Terms", "TextKey", "Written" -> True | "Same" | False|> *)
iTKELexBuildTier[c_] := Module[{p = c["Proj"], t = c["Tier"], lex, file, done},
  lex = If[c["Given"], None, iTKELexRead[t, p["TextKey"]]];
  done = If[AssociationQ[lex], "Same",
    lex = iTKELexMake[p]; file = If[c["Given"], None, iTKELexFile[t]];
    StringQ[file] && TrueQ[SourceVault`TheKGPrivate`iTKGVisibleQ[SourceVault`TheKGPrivate`iTKGLocalRoot[]]] && MatchQ[SourceVault`TheKGPrivate`iTKGPutBytes[file, BinarySerialize[lex]], True | "Same"]];
  iTKEKeep[{iTKESlot[c, "Lexical"], iTKELexStamp[c]}, lex];
  <|"Status" -> "OK", "Docs" -> Length[lex["Rows"]], "Terms" -> Length[lex["Vocab"]], "TextKey" -> lex["TextKey"], "Written" -> done|>];

Options[SourceVaultTheKGLexicalBuild] = $iTKECommon;
SourceVaultTheKGLexicalBuild[opts___] := Module[{o = iTKEOpts[SourceVaultTheKGLexicalBuild, {opts}], tiers, res, sec},
  If[! AssociationQ[o], Return[o]];
  If[! iTKEStoreQ[], Return[iTKENoStore[]]];
  If[! MemberQ[{"c", "l", All}, o["Tier"]], Return[iTKEBadArg["Tier"]]];
  (* the file is the index of the whole tier *)
  If[o["MaxPL"] =!= Automatic, Return[iTKEBadArg["MaxPL"]]];
  If[! SourceVault`TheKGPrivate`iTKGOwnerQ[], Return[SourceVault`TheKGPrivate`iTKGRefused[SourceVault`TheKGPrivate`iTKGActor[]]]];
  If[! iTKECutterQ[], Return[iTKENoIndex[]]];
  tiers = DeleteDuplicates[SourceVault`TheKGPrivate`iTKGTierFor /@ If[o["Tier"] === All, {"c", "l"}, {o["Tier"]}]];
  If[o["Projection"] =!= Automatic, tiers = {First[tiers]}];
  {sec, res} = AbsoluteTiming[Map[Function[t, With[{c = iTKEOpen[SourceVaultTheKGLexicalBuild, Normal[Join[o, <|"Tier" -> t|>]]]},
    If[AssociationQ[c] && ! KeyExistsQ[c, "Status"], c["Tier"] -> iTKELexBuildTier[c], t -> c]]], tiers]];
  If[Head[res[[1, 2]]] === Failure, Return[res[[1, 2]]]];
  res = Association[res];
  <|"Status" -> Which[AllTrue[res, #["Status"] === "OK" &], "OK", AnyTrue[res, #["Status"] === "OK" &], "Partial", True, "NoProjection"], "Tiers" -> res, "Seconds" -> Round[sec, 0.01]|>];

(* ---------------- 6. seeds (spec 11.1) ---------------- *)
(* what the caller gives -> items <|"Ref", "Weight", "Role", "Group", "Text"|>, or $Failed *)
iTKEItem[r : (_String | _Integer)] := <|"Ref" -> r|>;
(* a form of reference such as <|"Scheme", "Value"|> may stand alone *)
iTKEItem[a_Association] := If[KeyExistsQ[a, "Ref"] || KeyExistsQ[a, "Text"], a, <|"Ref" -> a|>];
iTKEItem[_] := $Failed;
iTKEItems[None | Null | {}] := {};
iTKEItems[l_List] := With[{r = iTKEItem /@ l}, If[MemberQ[r, $Failed], $Failed, r]];
iTKEItems[a_Association] := Which[ListQ[Lookup[a, "Seeds", None]], iTKEItems[a["Seeds"]], a === <||>, {}, True, {iTKEItem[a]}];
iTKEItems[r : (_String | _Integer)] := {iTKEItem[r]};
iTKEItems[_] := $Failed;
iTKEWeightOf[a_] := With[{w = Lookup[a, "Weight", 1.]}, If[iTKENumQ[w], N[w], 1.]];
iTKEScaled[seeds_List] := With[{t = Total[#["W"] & /@ seeds]}, iTKEPut[#, "W", #["W"]/t] & /@ seeds];
iTKESeedRow[p_, row_, w_] := <|"Id" -> p["Ids"][[row]], "Row" -> row, "W" -> w|>;

(* one group of items: {the group or None, whether a text was left without an answer, why}. "Texts" is for the engine only *)
iTKEOneGroup[c_, name_, items_List] := Module[{p = c["Proj"], live = c["LiveRows"], rows, w, texts, role, weight, base, found, why = None, words},
  rows = Map[If[MissingQ[Lookup[#, "Ref", Missing[]]], 0, iTKERow[c, #["Ref"]]] &, items];
  rows = Map[If[# > 0 && live[[#]] === 1, #, 0] &, rows];
  w = iTKEWeightOf /@ items; weight = Max[w];
  texts = DeleteDuplicates[Select[Lookup[#, "Text", ""] & /@ items, StringQ[#] && StringTrim[#] =!= "" &]];
  role = With[{r = Select[Lookup[#, "Role", "Open"] & /@ items, StringQ]}, Which[MemberQ[r, "Front"], "Front", r === {}, "Open", True, First[r]]];
  base = <|"Group" -> name, "Role" -> role, "Weight" -> weight, "Basis" -> "Deterministic", "Seeds" -> {}, "Texts" -> texts|>;
  If[Max[rows] > 0,
    found = KeyDrop[GroupBy[Transpose[{rows, w}], First -> Last, Max], 0];
    Return[{iTKEPut[base, "Seeds", iTKEScaled[KeyValueMap[iTKESeedRow[p, #1, #2] &, found]]], None}]];
  If[texts === {}, Return[{None, None}]];
  If[iTKELateQ[c], Return[{None, "TimeBudget"}]];
  words = DeleteDuplicates[Flatten[iTKEKeywords /@ texts]];
  found = iTKELexSearch[c, words, 5];
  If[! ListQ[found], Return[{None, "NoLexicalIndex"}]];
  If[found === {}, Return[{None, None}]];
  {Join[base, <|"Weight" -> 0.5 weight, "Basis" -> "Implicit", "Seeds" -> iTKEScaled[iTKESeedRow[p, First[#], Last[#]] & /@ found]|>], None}];

(* the result of SourceVaultTheKGSeeds given again. Its Ids are looked up anew. What came from words is taken only in the tier in which
   the words were looked up: the ranking of another tier must not get in. *)
iTKEAgain[c_, given_Association] := Module[{p = c["Proj"], out},
  out = Map[Function[g, Module[{s},
    If[! AssociationQ[g] || ! ListQ[Lookup[g, "Seeds", None]] || (Lookup[g, "Basis", ""] =!= "Deterministic" && Lookup[given, "Tier", ""] =!= c["Tier"]), None,
      s = Select[Select[g["Seeds"], AssociationQ], iTKENumQ[Lookup[#, "W", None]] && #["W"] > 0 &];
      s = DeleteCases[Map[With[{i = Lookup[p["Ix"], Lookup[#, "Id", ""], 0]}, If[i > 0 && c["LiveRows"][[i]] === 1, iTKESeedRow[p, i, N[#["W"]]], None]] &, s], None];
      If[s === {}, None, <|"Group" -> ToString[Lookup[g, "Group", ""]], "Role" -> Lookup[g, "Role", "Open"], "Weight" -> iTKEWeightOf[g], "Basis" -> If[MemberQ[{"Implicit", "Query"}, Lookup[g, "Basis", ""]], g["Basis"], "Deterministic"],
        "Seeds" -> iTKEScaled[s], "Texts" -> {}|>]]]], Select[given["Groups"], AssociationQ]];
  {DeleteCases[out, None], Count[out, None] + With[{u = Lookup[given, "Unresolved", 0]}, If[IntegerQ[u], u, 0]]}];

(* <|"Groups" (with "Texts"), "Unresolved", "Why" -> {"TimeBudget" | "NoLexicalIndex"...}|> or a Failure. "Row" is the row in c["Proj"]. *)
iTKESeedGroups[c0_, seeds_, query_] := Module[{c = Append[c0, "LiveRows" -> iTKELive[c0]], items, names, res = {}, groups = {}, lost = 0, why = {}, hits},
  If[! (query === None || StringQ[query]), Return[iTKEBadArg["Query"]]];
  If[AssociationQ[seeds] && ListQ[Lookup[seeds, "Groups", None]],
    {groups, lost} = iTKEAgain[c, seeds],
    items = iTKEItems[seeds]; If[items === $Failed, Return[iTKEBadArg["seeds"]]];
    items = Select[items, iTKEWeightOf[#] > 0 &];
    (* an item without a group is a group of its own; the same thing given twice is one *)
    names = MapIndexed[With[{g = Lookup[#1, "Group", None]}, If[g =!= None && ! MissingQ[g], {1, ToString[g]},
      With[{i = If[MissingQ[Lookup[#1, "Ref", Missing[]]], 0, iTKERow[c, #1["Ref"]]]}, If[i > 0, {2, i}, {3, First[#2]}]]]] &, items];
    items = GroupBy[Transpose[{names, items}], First -> Last];
    names = Module[{k = 0, used = Cases[Keys[items], {1, g_} :> g]}, Map[If[First[#] === 1, Last[#], While[MemberQ[used, "s" <> ToString[++k]]]; "s" <> ToString[k]] &, Keys[items]]];
    res = MapThread[iTKEOneGroup[c, #1, #2] &, {names, Values[items]}];
    groups = DeleteCases[res[[All, 1]], None]; lost = Count[res, {None, _}]; why = DeleteCases[res[[All, 2]], None]];
  If[StringQ[query] && StringTrim[query] =!= "",
    If[iTKELateQ[c], AppendTo[why, "TimeBudget"],
      hits = iTKELexSearch[c, {query}, 8];
      Which[! ListQ[hits], AppendTo[why, "NoLexicalIndex"],
        hits =!= {}, groups = Append[DeleteCases[groups, g_ /; g["Basis"] === "Query"], <|"Group" -> "query", "Role" -> "Query", "Weight" -> 1., "Basis" -> "Query",
          "Seeds" -> iTKEScaled[iTKESeedRow[c["Proj"], First[#], Last[#]] & /@ hits], "Texts" -> {query}|>]]]];
  <|"Groups" -> groups, "Unresolved" -> lost, "Why" -> DeleteDuplicates[why]|>];
iTKEGroupRows[groups_List] := DeleteDuplicates[Flatten[Map[#["Row"] &, #["Seeds"]] & /@ groups]];

Options[SourceVaultTheKGSeeds] = Join[$iTKECommon, {"Query" -> None}];
SourceVaultTheKGSeeds[seeds : Except[_Rule | _RuleDelayed], opts___] := Module[{c = iTKEOpen[SourceVaultTheKGSeeds, {opts}], r, pl},
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c]];
  r = iTKESeedGroups[c, seeds, c["Query"]];
  If[! AssociationQ[r], Return[r]];
  pl = iTKERowsPL[c["Proj"], iTKEGroupRows[r["Groups"]]];
  iTKEExit[Join[<|"Tier" -> c["Tier"], "Empty" -> r["Groups"] === {}, "Unresolved" -> r["Unresolved"], "PrivacyLevel" -> pl,
    "Groups" -> Map[Function[g, iTKEPut[KeyDrop[g, "Texts"], "Seeds", iTKEPut[#, "Row", iTKEOuterRow[c, #["Row"]]] & /@ g["Seeds"]]], r["Groups"]]|>,
    If[MemberQ[r["Why"], "TimeBudget"], <|"Truncated" -> True|>, <||>], If[MemberQ[r["Why"], "NoLexicalIndex"], <|"Reason" -> "NoLexicalIndex"|>, <||>]], pl]];
SourceVaultTheKGSeeds[___] := iTKEBadArg["seeds, options"];

(* ================================================================
   Part 2 (unit U3b): Related, Search, Sets, Where, candidates, CandidateDecide
   ================================================================
   What must stay true, besides the list at the top of the file:
   - "Linked" holds only what is reached from seeds that were named (Basis Deterministic). What is reached from words is "Suggested".
   - Candidates exist in the tier l only; in the tier c "Suggested" is always {}.
   - A candidate passes the gate of section 9 before anybody sees it, and once more before it is decided.
   - The position (Where) is given to the owner who evaluates directly, at the level 1.0, and is kept nowhere. *)

(* ---------------- 7. rows, classes and ties ---------------- *)
$iTKEClasses = {"Slide", "Paper", "Notebook", "Mail", "Discussion", "Set"};
If[! AssociationQ[$SourceVaultTheKGKindClass], $SourceVaultTheKGKindClass = <|
  "Deck" -> "Slide", "Notebook@slideproject" -> "Slide", "KGNode" -> "Slide", "KGBackground" -> "Slide", "Source" -> "Paper", "EagleItem" -> "Paper", "PaperNotebook" -> "Paper",
  "Notebook" -> "Notebook", "ComputeNotebook" -> "Notebook", "Mail" -> "Mail", "OOPSMail" -> "Discussion"|>];
If[! AssociationQ[$SourceVaultTheKGClassPrior], $SourceVaultTheKGClassPrior = <|
  "Paper" -> <|"Slide" -> 1.5, "Paper" -> 1.0, "Notebook" -> 1.0, "Mail" -> 0.7, "Discussion" -> 0.8|>,
  "Mail" -> <|"Slide" -> 1.3, "Paper" -> 1.0, "Notebook" -> 1.0, "Mail" -> 0.6, "Discussion" -> 1.5|>,
  "Slide" -> <|"Slide" -> 1.0, "Paper" -> 1.5, "Notebook" -> 1.2, "Mail" -> 0.8, "Discussion" -> 1.2|>,
  "Notebook" -> <|"Slide" -> 1.2, "Paper" -> 1.2, "Notebook" -> 0.8, "Mail" -> 0.8, "Discussion" -> 1.0|>,
  "Discussion" -> <|"Slide" -> 1.3, "Paper" -> 1.0, "Notebook" -> 1.0, "Mail" -> 1.0, "Discussion" -> 0.6|>|>];
(* the table is asked for "Kind@Home" first, then for "Kind"; a type of hyperedge that it does not name has the class of the store *)
iTKEClassName[x_] := If[MemberQ[$iTKEClasses, x], x, "Set"];
iTKENodeClass[kind_, home_] := With[{t = $SourceVaultTheKGKindClass}, iTKEClassName[Lookup[t, kind <> "@" <> home, Lookup[t, kind, "Set"]]]];
iTKEEdgeClass[type_, prov_] := With[{t = $SourceVaultTheKGKindClass}, iTKEClassName[Lookup[t, type <> "@" <> ToString[Lookup[prov, "Adapter", ""]], Lookup[t, type, SourceVault`TheKGPrivate`iTKGSetClass[type, prov]]]]];

$iTKEDocTypes = {"Graph", "Subgraph", "Project", "Thread"};
$iTKERowTypes = {"Graph", "Topic", "Thread", "Series", "Collection"};
$iTKEContainers = {"Graph", "Project", "Thread", "Topic"};
$iTKESetTypes = {"Graph", "Subgraph", "Section", "Project", "Thread", "Series", "Business", "Topic", "Collection"};
$iTKEPerThread = 2;
$iTKEPerGraph = 3;

(* the hyperedges of every row in one list, row after row, each row in the order of the numbers; and where each row begins *)
iTKEEdgeTable[p_, live_] := Module[{n = p["N"] + p["M"], b = p["M"] + 1, on, k, count},
  count = ConstantArray[0, n];
  If[p["M"] === 0 || p["Inc"]["Edge"] === {}, Return[{{}, Prepend[Accumulate[count], 0]}]];
  on = live[[p["Inc"]["Edge"]]]; k = Union[b Pick[p["Inc"]["Member"], on, 1] + Pick[p["Inc"]["Edge"], on, 1]];
  With[{r = iTKERuns[Quotient[k, b]]}, If[First[r] =!= {}, count[[First[r]]] = Last[r]]];
  {iTKEPacked[Mod[k, b]], iTKEPacked[Prepend[Accumulate[count], 0]]}];

(* what every question below needs of the projection, made once:
   "Live", "Doc" (deterministic Graph, Project, Thread), "Region" (flags of the hyperedges), "Starts" (where the members of each begin),
   "EdgesOf", "EdgesAt" (row -> the live hyperedges it is a member of: v has the entries EdgesAt[[v]]+1 .. EdgesAt[[v+1]]),
   "Class" (of every row), "Row" (flag: may be a row of a result), "Links" -> <|row -> classes it has a hyperedge of two members with|> *)
iTKENet[c_] := iTKEKeep[{iTKESlot[c, "Net"], {c["Stamp"], $SourceVaultTheKGKindClass}}, Module[{p = c["Proj"], n, m, q, codes, is, live, starts, class, nodeClass, alive, es, u, v, edgesOf, edgesAt},
  n = p["N"]; m = p["M"]; q = p["Edge"]; codes = p["Codes"];
  is[names_] := If[m === 0, {}, (Boole[MemberQ[names, #]] & /@ codes["Type"])[[q["Type"]]]];
  live = iTKELiveFlags[p]; starts = If[m === 0, {0}, Prepend[Accumulate[q["Size"]], 0]];
  nodeClass = Outer[iTKENodeClass, codes["Kind"], codes["Home"]];
  class = Join[MapThread[nodeClass[[#1, #2]] &, {p["Node"]["Kind"], p["Node"]["Home"]}],
    If[m === 0, {}, MapThread[iTKEEdgeClass[codes["Type"][[#1]], #2] &, {q["Type"], q["Provenance"]}]]];
  es = If[m === 0, {}, iTKEWhere[live Boole[Thread[q["Size"] == 2]]]];
  u = p["Inc"]["Member"][[starts[[es]] + 1]]; v = p["Inc"]["Member"][[starts[[es]] + 2]];
  alive = With[{l = iTKELiveRows[p]}, l[[u]] l[[v]]]; u = Pick[u, alive, 1]; v = Pick[v, alive, 1];
  {edgesOf, edgesAt} = iTKEEdgeTable[p, live];
  <|"Live" -> live, "EdgesOf" -> edgesOf, "EdgesAt" -> edgesAt, "Doc" -> If[m === 0, {}, live Boole[Thread[q["Layer"] == First[FirstPosition[codes["Layer"], "D", {0}]]]] is[$iTKEDocTypes]], "Region" -> live is[$iTKESetTypes],
    "Starts" -> starts, "Class" -> class, "Row" -> Join[ConstantArray[1, n], live is[$iTKERowTypes]],
    "Links" -> GroupBy[Join[Transpose[{u, class[[v]]}], Transpose[{v, class[[u]]}]], First -> Last, Union]|>]];

(* hyperedges are given by their number 1..M here, rows by 1..N+M *)
iTKEMembersOf[p_, net_, m_Integer] := p["Inc"]["Member"][[net["Starts"][[m]] + 1 ;; net["Starts"][[m + 1]]]];
iTKEEdgesOf[p_, net_, v_Integer] := net["EdgesOf"][[net["EdgesAt"][[v]] + 1 ;; net["EdgesAt"][[v + 1]]]];
iTKEType[p_, m_Integer] := p["Codes"]["Type"][[p["Edge"]["Type"][[m]]]];
iTKELayerOf[p_, m_Integer] := p["Codes"]["Layer"][[p["Edge"]["Layer"][[m]]]];
iTKEKind[p_, v_Integer] := If[v <= p["N"], p["Codes"]["Kind"][[p["Node"]["Kind"][[v]]]], iTKEType[p, v - p["N"]]];
iTKEHome[p_, v_Integer] := If[v <= p["N"], p["Codes"]["Home"][[p["Node"]["Home"][[v]]]], ToString[Lookup[p["Edge"]["Provenance"][[v - p["N"]]], "Adapter", ""]]];
iTKELabel[p_, v_Integer] := If[v <= p["N"], p["Node"]["Label"][[v]], p["Edge"]["Label"][[v - p["N"]]]];
(* the projection keeps T0 and T1 of a hyperedge as they were written, the date of a node as a number. A text with an offset at its end (Z, +09:00) becomes the clock of this kernel, in the form of the date of a node; any other text stays as it is *)
iTKEClock[s_String] := If[StringMatchQ[s, RegularExpression[".*(Z|[+-]\\d{2}:?\\d{2})"]], With[{t = SourceVault`TheKGPrivate`iTKGTime[s]}, If[TrueQ[t > 0], SourceVault`TheKGPrivate`iTKGIso[t], s]], s];
iTKEClock[x_] := x;
iTKEDate[p_, v_Integer] := If[v <= p["N"], SourceVault`TheKGPrivate`iTKGIso[p["Node"]["Date"][[v]]], With[{m = v - p["N"]}, iTKEClock[If[p["Edge"]["T1"][[m]] =!= "", p["Edge"]["T1"][[m]], p["Edge"]["T0"][[m]]]]]];

(* the documents (hyperedges) a row belongs to, itself included when it is one *)
iTKEDocsOf[p_, net_, v_Integer] := Join[Select[iTKEEdgesOf[p, net, v], net["Doc"][[#]] === 1 &], If[v > p["N"] && net["Doc"][[v - p["N"]]] === 1, {v - p["N"]}, {}]];
(* the rows of the same document *)
iTKESameDoc[p_, net_, v_Integer] := With[{ds = iTKEDocsOf[p, net, v]}, Union[p["N"] + ds, Flatten[iTKEMembersOf[p, net, #] & /@ ds]]];
(* the rows tied to v by a hyperedge: members of the same one, the hyperedge itself, its own members *)
iTKENear[p_, net_, v_Integer] := With[{es = iTKEEdgesOf[p, net, v]}, DeleteCases[Union[p["N"] + es, Flatten[iTKEMembersOf[p, net, #] & /@ es],
  If[v > p["N"] && net["Live"][[v - p["N"]]] === 1, iTKEMembersOf[p, net, v - p["N"]], {}]], v]];
iTKEGraphsOf[p_, net_, v_Integer] := Select[iTKEDocsOf[p, net, v], MemberQ[{"Graph", "Subgraph"}, iTKEType[p, #]] &];
(* the graphs in which v has a node of the same concept already *)
iTKEConceptGraphs[p_, net_, v_Integer] := Union[Flatten[Map[iTKEGraphsOf[p, net, #] &, DeleteCases[Union[Flatten[iTKEMembersOf[p, net, #] & /@ Select[iTKEEdgesOf[p, net, v], iTKEType[p, #] === "SameConcept" &]]], v]]]];
(* the ties of one row are asked for again and again within one call; they are forgotten with it *)
$iTKETies = None;
iTKETies[p_, net_, v_Integer] := Module[{t},
  If[AssociationQ[$iTKETies] && KeyExistsQ[$iTKETies, v], Return[$iTKETies[v]]];
  t = <|"Doc" -> iTKESameDoc[p, net, v], "Near" -> iTKENear[p, net, v], "Graphs" -> iTKEGraphsOf[p, net, v], "Concepts" -> iTKEConceptGraphs[p, net, v],
    "InTopic" -> iTKEKind[p, v] === "OOPSMail" && AnyTrue[iTKEEdgesOf[p, net, v], iTKEType[p, #] === "Topic" &]|>;
  If[AssociationQ[$iTKETies], $iTKETies[v] = t]; t];
SetAttributes[iTKEWithTies, HoldAll];
iTKEWithTies[x_] := Block[{$iTKETies = <||>}, x];

(* ---------------- 8. shared words ----------------
   Two texts share something only through a word that carries meaning: Kanji 2, Katakana 3, letters 3 or more, without the generic words.
   An ending in Hiragana, a set phrase of the office or two letters are no evidence, however rare they are. *)
If[! ListQ[$SourceVaultTheKGGenericLabels], $SourceVaultTheKGGenericLabels = {"\:80cc\:666f", "\:624b\:6cd5", "\:65b9\:6cd5", "\:7d50\:679c", "\:7d50\:8ad6", "\:8003\:5bdf", "\:76ee\:7684", "\:6982\:8981", "\:8981\:7d04", "\:307e\:3068\:3081", "\:306f\:3058\:3081\:306b", "\:304a\:308f\:308a\:306b", "\:5e8f\:8ad6", "\:5c0e\:5165", "\:672c\:8ad6", "\:8b70\:8ad6", "\:4eca\:5f8c\:306e\:8ab2\:984c", "\:8ab2\:984c",
  "\:5c55\:671b", "\:95a2\:9023\:7814\:7a76", "\:5148\:884c\:7814\:7a76", "\:53c2\:8003\:6587\:732e", "\:6587\:732e", "\:8b1d\:8f9e", "\:4ed8\:9332", "\:5b9f\:9a13", "\:4f8b", "\:4f8b\:984c", "\:5b9a\:7fa9", "\:554f\:984c", "\:554f\:984c\:8a2d\:5b9a", "\:76ee\:6b21", "\:8868\:7d19", "\:30bf\:30a4\:30c8\:30eb", "\:52d5\:6a5f", "\:6e96\:5099", "\:5fdc\:7528", "\:88dc\:8db3", "\:8cea\:7591", "\:8cea\:554f", "\:305d\:306e\:4ed6",
  "background", "method", "methods", "result", "results", "conclusion", "conclusions", "discussion", "introduction", "summary", "abstract", "motivation", "outline", "overview", "references", "appendix",
  "acknowledgments", "acknowledgements", "future work", "related work", "example", "examples", "definition", "problem", "title", "contents"}];
$iTKEOfficeWords = {"\:78ba\:8a8d", "\:4f9d\:983c", "\:9023\:7d61", "\:6848\:5185", "\:901a\:77e5", "\:5831\:544a", "\:4f1a\:8b70", "\:4f1a\:5408", "\:6253\:5408", "\:65e5\:7a0b", "\:8abf\:6574", "\:8cc7\:6599", "\:6dfb\:4ed8", "\:91cd\:8981", "\:81f3\:6025", "\:7dca\:6025", "\:56de\:7b54", "\:8fd4\:4fe1", "\:8fd4\:7b54", "\:63d0\:51fa", "\:7de0\:5207", "\:671f\:9650", "\:4e88\:5b9a", "\:5909\:66f4", "\:958b\:50ac", "\:53c2\:52a0", "\:51fa\:5e2d", "\:6b20\:5e2d", "\:7533\:8fbc", "\:7533\:8acb", "\:66f4\:65b0",
  "\:5171\:6709", "\:9001\:4ed8", "\:9001\:4fe1", "\:8ee2\:9001", "\:518d\:9001", "\:4ef6\:540d", "\:672c\:65e5", "\:660e\:65e5", "\:4eca\:56de", "\:6b21\:56de", "\:524d\:56de", "\:4eca\:5e74\:5ea6", "\:5e74\:5ea6", "\:65e5\:6642", "\:5834\:6240", "\:62c5\:5f53", "\:5bfe\:5fdc", "\:691c\:8a0e", "\:76f8\:8ac7", "\:5354\:529b", "\:5fa1\:793c", "\:6328\:62f6", "\:8b70\:4e8b\:9332", "\:8b70\:984c", "\:66f8\:985e", "\:69d8\:5f0f", "\:8a18\:5165", "\:767b\:9332", "\:624b\:7d9a", "\:53d7\:4ed8", "\:52df\:96c6", "\:4f5c\:6210", "\:5b8c\:4e86", "\:5ef6\:9577", "\:4e2d\:6b62", "\:5ef6\:671f",
  "\:30ea\:30de\:30a4\:30f3\:30c9", "\:30ea\:30de\:30a4\:30f3\:30c0\:30fc", "\:30b9\:30b1\:30b8\:30e5\:30fc\:30eb", "\:30df\:30fc\:30c6\:30a3\:30f3\:30b0", "\:30e1\:30fc\:30eb", "\:30d5\:30a1\:30a4\:30eb", "\:30a2\:30f3\:30b1\:30fc\:30c8", "\:30d5\:30a9\:30fc\:30e0",
  "mail", "email", "fwd", "file", "meeting", "schedule", "reminder", "info", "information", "notice", "update", "urgent", "important", "request", "the", "and", "for", "from", "with", "about", "http", "https", "www"};
(* the least number of documents that counts as few: in a small KG the shares of 5% and 2% would be less than the pair itself *)
$iTKEFew = 3;

iTKEFold[s_String] := StringTrim[StringReplace[ToLowerCase[CharacterNormalize[s, "NFKC"]], RegularExpression["\\s+"] -> " "]];
(* the form in which two labels are the same: no blanks, no middle dots, one sign for all long marks, none at the end of a longer Katakana word *)
$iTKELongMarks = RegularExpression["[\\x{002D}\\x{2010}-\\x{2015}\\x{2212}\\x{FF70}\\x{30FC}]"];
iTKECanon[s_String] := StringReplace[StringReplace[StringReplace[iTKEFold[s], RegularExpression["[\\s\\x{30FB}\\x{00B7}]+"] -> ""], $iTKELongMarks -> "\:30fc"], RegularExpression["(?<=[\\x{30A1}-\\x{30FA}\:30fc]{3})\:30fc(?![\\x{30A1}-\\x{30FA}])"] -> ""];
iTKEAsciiQ[s_String] := s === "" || Max[ToCharacterCode[s]] < 128;
$iTKEGenericMemo = {None, <||>};
iTKEGeneric[] := (If[First[$iTKEGenericMemo] =!= $SourceVaultTheKGGenericLabels, $iTKEGenericMemo = {$SourceVaultTheKGGenericLabels, With[{l = Select[$SourceVaultTheKGGenericLabels, StringQ]},
  <|"Labels" -> AssociationThread[iTKECanon /@ l, True],
    "Words" -> ReverseSortBy[DeleteDuplicates[Select[Join[iTKEFold /@ l, $iTKEOfficeWords], StringLength[#] >= 2 &]], StringLength]|>]}]; Last[$iTKEGenericMemo]);
(* a label that says nothing by itself, also with a number ("\:7d50\:679c 2") *)
iTKEGenericQ[key_String] := With[{k = StringReplace[key, RegularExpression["[0-9()\\[\\].,:#]+"] -> ""]}, k === "" || KeyExistsQ[iTKEGeneric[]["Labels"], k]];
(* names that may stand for a thing: 2 characters or more, 3 when they are letters only; not Hiragana only; not generic *)
iTKENameQ[key_String] := StringLength[key] >= If[iTKEAsciiQ[key], 3, 2] && ! StringMatchQ[key, RegularExpression["[\\x{3040}-\\x{309F}\:30fc ]+"]] && ! iTKEGenericQ[key];

(* the parts of a text that carry meaning: {"K" (Kanji) | "T" (Katakana) | "A" (letters), part} *)
iTKEParts[text_String] := Module[{s = iTKEFold[text], words = iTKEGeneric[]["Words"], kan, kat, asc},
  kan = StringCases[s, RegularExpression["[\\x{3400}-\\x{4DBF}\\x{4E00}-\\x{9FFF}\\x{3005}]{2,}"]];
  kan = Select[Flatten[StringSplit[kan, Alternatives @@ Select[words, ! iTKEAsciiQ[#] &]]], StringLength[#] >= 2 &];
  kat = Select[StringCases[s, RegularExpression["[\\x{30A1}-\\x{30FA}\\x{30FC}]{3,}"]], ! MemberQ[words, #] &];
  asc = Select[StringCases[s, RegularExpression["[a-z0-9]{3,}"]], ! MemberQ[words, #] && ! StringMatchQ[#, RegularExpression["[0-9]+"]] &];
  DeleteDuplicates[Join[{"K", #} & /@ kan, {"T", #} & /@ kat, {"A", #} & /@ asc]]];
(* the parts shared by the parts of one text and another text (folded): the whole part, or two Kanji of it *)
iTKEShared[parts_List, other_String] := Module[{runs, words},
  runs = StringCases[other, RegularExpression["[\\x{30A1}-\\x{30FA}\\x{30FC}]{3,}"]]; words = StringCases[other, RegularExpression["[a-z0-9]{3,}"]];
  DeleteDuplicates[Flatten[Map[Function[x, With[{k = First[x], w = Last[x]}, Which[
    k === "K", If[StringContainsQ[other, w], w, Select[StringPartition[w, 2, 1], StringContainsQ[other, #] &]],
    k === "T", Join[If[AnyTrue[runs, StringContainsQ[#, w] &], {w}, {}], Select[runs, StringContainsQ[w, #] && ! MemberQ[iTKEGeneric[]["Words"], #] &]],
    True, If[MemberQ[words, w], w, {}]]]], parts]]]];
(* in how many documents a word is, at most: the least frequent of its pairs of characters *)
iTKETermDF[lex_, word_String] := If[StringLength[word] < 2, Infinity, Min[Map[With[{j = Lookup[lex["Vocab"], "b:" <> #, 0]}, If[j === 0, 0, lex["DF"][[j]]]] &, StringPartition[StringReplace[word, " " -> ""], 2, 1]]]];
iTKERareQ[lex_, word_String] := iTKETermDF[lex, word] <= Max[$iTKEFew, 0.05 Length[lex["Rows"]]];
iTKERowText[p_, v_] := First[iTKEDocTexts[p, {v}]];
(* the rare word that a text and a row share, or None *)
iTKEEvidence[c_, lex_, parts_List, v_] := With[{s = Select[iTKEShared[parts, iTKEFold[iTKERowText[c["Proj"], v]]], iTKERareQ[lex, #] &]}, If[s === {}, None, First[ReverseSortBy[s, StringLength]]]];

(* ---------------- 9. the gate (spec 14.2) ----------------
   Structure, not thresholds: what is tied already, what a deterministic link speaks for already, what the owner has decided. *)
If[! ListQ[$SourceVaultTheKGNonExclusive], $SourceVaultTheKGNonExclusive = {}];
$iTKEDeferDays = 180;

(* the decisions of the owner in this tier: "Keys" and "Pairs" (of rows) that are not to be shown, "Hidden" pairs.
   A projection given by the caller is read alone. *)
iTKEDecisions[c_] := Module[{p = c["Proj"], out = <|"Keys" -> <||>, "Pairs" -> <||>, "Hidden" -> <||>|>, now, d, keys, pairs},
  If[c["Given"] || ! iTKEDef[SourceVault`TheKGPrivate`iTKGFold], Return[out]];
  now = SourceVault`TheKGPrivate`iTKGUnix[SourceVault`TheKGPrivate`iTKGNow[]];
  d = Select[SourceVault`TheKGPrivate`iTKGFold[c["Tier"]]["Decisions"], MemberQ[{"Accept", "Reject", "Hide"}, #["Decision"]] || (#["Decision"] === "Defer" && now - #["AtUnix"] < 86400 $iTKEDeferDays) &];
  d = KeyValueMap[Function[{key, e}, Module[{ids = #["Id"] & /@ e["Members"], new, k = key},
    (* after the Id of a member has changed the Key is another one *)
    new = Lookup[p["Alias"], ids, None]; new = MapThread[If[StringQ[#1], #1, #2] &, {new, ids}];
    If[new =!= ids, k = SourceVault`TheKGPrivate`iTKGDecisionKey[e["Type"], MapThread[Append[KeyTake[#1, {"Role", "Pos"}], "Id" -> #2] &, {e["Members"], new}]]; k = If[ListQ[k], First[k], key]];
    {k, e["Type"], e["Decision"], Lookup[e, "Reason", ""], Sort[Lookup[p["Ix"], new, 0]]}]], d];
  keys = Select[d, #[[2]] =!= "Hidden" &];
  (* "not of this type" says nothing about the pair *)
  pairs = Select[d, Length[Last[#]] === 2 && ! MemberQ[Last[#], 0] && #[[4]] =!= "WrongType" &];
  <|"Keys" -> AssociationThread[keys[[All, 1]], keys[[All, 3]]], "Pairs" -> AssociationThread[pairs[[All, 5]], True],
    "Hidden" -> AssociationThread[Select[pairs, #[[3]] === "Hide" &][[All, 5]], True]|>];
iTKEHiddenWith[dec_, rows_List] := Union[Flatten[Select[Keys[dec["Hidden"]], IntersectingQ[#, rows] &]]];

iTKENonExclusiveQ[ca_, cb_, type_] := AnyTrue[$SourceVaultTheKGNonExclusive, MatchQ[#, {_, _, _}] && Sort[Take[#, 2]] === Sort[{ca, cb}] && Last[#] === type &];
iTKENoNotebookLinksQ[] := SourceVault`$SourceVaultTheKGNotebookLinks === False;
iTKENotebookPairQ[ca_, cb_] := MemberQ[{ca, cb}, "Notebook"] && IntersectingQ[{ca, cb}, {"Mail", "Paper", "Slide"}];
(* steps 2 - 4 for a pair of rows: None (it may pass) or why it does not *)
iTKEPairGate[p_, net_, a_Integer, b_Integer, type_] := Module[{ta = iTKETies[p, net, a], tb = iTKETies[p, net, b], ca = net["Class"][[a]], cb = net["Class"][[b]]}, Which[
  a === b || MemberQ[ta["Doc"], b], "SameDocument",
  MemberQ[ta["Near"], b], "AlreadyLinked",
  ! iTKENonExclusiveQ[ca, cb, type] && Or[
    ca =!= cb && (MemberQ[Lookup[net["Links"], a, {}], cb] || MemberQ[Lookup[net["Links"], b, {}], ca]),
    ca === cb && type === "SameConcept" && (IntersectingQ[ta["Concepts"], tb["Graphs"]] || IntersectingQ[tb["Concepts"], ta["Graphs"]]),
    ta["InTopic"] && iTKEKind[p, b] === "Topic", tb["InTopic"] && iTKEKind[p, a] === "Topic"], "LinkedElsewhere",
  iTKENoNotebookLinksQ[] && iTKENotebookPairQ[ca, cb], "NotebookLinks",
  True, None]];

(* step 1: what a generator or a view gives -> the candidate with "Key", "Rows", shaped members; or None *)
iTKEShape[c_, x_, name_ : "", basis_ : "Lexical"] := Module[{p = c["Proj"], type, ms, k, rows, live, ground, ev, score},
  type = If[AssociationQ[x], Lookup[x, "Type", None], None]; ms = If[AssociationQ[x], Lookup[x, "Members", None], None];
  If[! SourceVault`TheKGPrivate`iTKGTypeQ[type] || ! ListQ[ms] || Length[ms] < 2, Return[None]];
  ms = Map[If[AssociationQ[#], KeyTake[#, {"Id", "Role", "Pos"}], <|"Id" -> #|>] &, ms];
  k = SourceVault`TheKGPrivate`iTKGDecisionKey[type, If[AnyTrue[ms, KeyExistsQ[#, "Role"] &], ms, #["Id"] & /@ ms]];
  If[! ListQ[k], Return[None]];
  ms = Last[k]; rows = Lookup[p["Ix"], #["Id"] & /@ ms, 0]; live = iTKELive[c];
  If[MemberQ[rows, 0] || MemberQ[live[[rows]], 0], Return[None]];
  ev = Replace[Lookup[x, "Evidence", <||>], Except[_Association] -> <||>];
  (* a candidate, or something withdrawn, is no ground for another candidate *)
  ground = Replace[Lookup[ev, "Ids", {}], Except[_List] -> {}];
  If[! AllTrue[ground, With[{i = Lookup[p["Ix"], #, 0]}, i > 0 && live[[i]] === 1] &], Return[None]];
  score = Lookup[x, "Score", 0.]; score = If[iTKENumQ[score], Min[0.3, N[score]], 0.];
  <|"Key" -> First[k], "Type" -> type, "Members" -> ms, "Rows" -> rows, "Basis" -> If[MemberQ[{"Lexical", "Similarity", "LLM"}, Lookup[x, "Basis", None]], x["Basis"], basis], "Generator" -> name, "Score" -> score,
    "Evidence" -> <|"Kind" -> SourceVault`TheKGPrivate`iTKGCut[ToString[Lookup[ev, "Kind", name]], 40], "Text" -> SourceVault`TheKGPrivate`iTKGCut[SourceVault`TheKGPrivate`iTKGOneLine[ToString[Lookup[ev, "Text", ""]]], 120],
      "Terms" -> Take[Select[Replace[Lookup[ev, "Terms", {}], Except[_List] -> {}], StringQ], UpTo[5]]|>, "DF" -> Lookup[x, "DF", None], "MutualRank" -> Lookup[x, "MutualRank", None]|>];

(* steps 2 - 4 for one shaped candidate: with "A" (the first target among the members), "Others" and "B" (the first of the others) when it
   may pass, else None. dec: iTKEDecisions *)
iTKEPass[p_, net_, dec_, targets_List, x_] := With[{a = SelectFirst[x["Rows"], MemberQ[targets, #] &, None]}, If[a === None, None,
  With[{others = DeleteCases[x["Rows"], a]}, If[others =!= {} && ! KeyExistsQ[dec["Keys"], x["Key"]] &&
      AllTrue[others, ! KeyExistsQ[dec["Hidden"], Sort[{a, #}]] && iTKEPairGate[p, net, a, #, x["Type"]] === None &],
    Join[x, <|"A" -> a, "Others" -> others, "B" -> First[others]|>], None]]]];
(* the rest of the steps, for the candidates of one run that passed the first four (iTKERunGenerator). o: the options of Candidates *)
iTKEGate[c_, net_, cands0_List, o_] := Module[{p = c["Proj"], cands, lex = None, few, rank, count, byB = <||>, byClass = <||>, out = {}, n},
  (* the same Key counts once, with its best score *)
  cands = First[SortBy[#, {-#["Score"] &, #["Generator"] &}]] & /@ Values[GroupBy[cands0, #["Key"] &]];
  (* 5: a lexical candidate shares a rare word. A count comes only from the generators of this file. *)
  few = Max[$iTKEFew, 0.05 p["N"]];
  cands = Select[cands, Function[x, Which[x["Basis"] =!= "Lexical", True, IntegerQ[x["DF"]], x["DF"] <= few, True,
    If[lex === None, lex = iTKELexical[c]]; AssociationQ[lex] && AnyTrue[x["Evidence"]["Terms"], With[{t = iTKEFold[#]}, iTKENameQ[t] && iTKERareQ[lex, t]] &]]]];
  (* 6: among the best from both sides, where the generator knows the other side *)
  rank[x_] := 1 + Count[cands, _?(#["A"] === x["A"] && #["Generator"] === x["Generator"] && #["Score"] > x["Score"] &)];
  cands = Select[cands, ! IntegerQ[#["MutualRank"]] || (#["MutualRank"] <= o["MutualK"] && rank[#] <= o["MutualK"]) &];
  (* 7: hubs, and the limits *)
  count = Counts[#["B"] & /@ cands];
  cands = Map[iTKEPut[#, "Score", Min[0.3, #["Score"] (1. + count[#["B"]])^(-0.5)]] &, cands];
  cands = SortBy[cands, {-#["Score"] &, #["Key"] &}];
  Do[If[Length[out] >= o["Limit"], Break[]];
    n = {x["A"], net["Class"][[x["B"]]]};
    If[Lookup[byB, x["B"], 0] < o["PerPartner"] && Lookup[byClass, Key[n], 0] < o["PerPartnerClass"],
      byB[x["B"]] = Lookup[byB, x["B"], 0] + 1; byClass[n] = Lookup[byClass, Key[n], 0] + 1; out = Append[out, x]], {x, cands}];
  out];

iTKENamedMembers[p_, ms_List, rows_List] := MapThread[<|"Id" -> #1["Id"], "Role" -> #1["Role"], "Label" -> iTKELabel[p, #2], "Kind" -> iTKEKind[p, #2], "Home" -> iTKEHome[p, #2]|> &, {ms, rows}];
iTKECandidateOut[p_, x_] := <|"CandidateKey" -> x["Key"], "Type" -> x["Type"], "Members" -> iTKENamedMembers[p, x["Members"], x["Rows"]], "Layer" -> "S", "Basis" -> x["Basis"], "Generator" -> x["Generator"],
  "Score" -> x["Score"], "Evidence" -> x["Evidence"], "PrivacyLevel" -> iTKERowsPL[p, x["Rows"]]|>;

(* ---------------- 10. generators (spec 14.1) ----------------
   Fn[<|"Projection", "Matrix" (both without candidates), "Targets" -> {Id...}, "Lexical" -> f[text, limit], "Limit"|>] gives candidates
     <|"Type", "Members", "Score", "Evidence" -> <|"Kind", "Text", "Terms", "Ids"|>, "MutualRank" (optional)|>.
   The three of this file get the context of the call instead ("Inner"). *)
(* the labels of the nodes of the KGs: "Keys" -> <|canon -> {{row, 1 when it is the label}...}|>, "Of" -> <|row -> {canon...}|> *)
iTKELabels[c_] := iTKEKeep[{iTKESlot[c, "Labels"], {c["Stamp"], $SourceVaultTheKGGenericLabels}}, Module[{p = c["Proj"], rows, all},
  rows = Lookup[p["ByKind"], "KGNode", {}];
  all = Flatten[Map[Function[v, With[{l = iTKECanon[p["Node"]["Label"][[v]]]}, {#, v, Boole[# === l]} & /@ DeleteDuplicates[Prepend[iTKECanon /@ p["Node"]["Surface"][[v]], l]]]], rows], 1];
  all = GroupBy[all, First -> Rest]; all = KeySelect[Select[all, Length[#] > 1 &], iTKENameQ];
  <|"Keys" -> all, "Of" -> GroupBy[Flatten[KeyValueMap[Function[{k, l}, {First[#], k} & /@ l], all], 1], First -> Last]|>]];
$iTKEMaxPartners = 12;
iTKESameLabel[c_, net_, targets_List] := Module[{p = c["Proj"], d = iTKELabels[c], graph},
  graph[v_] := graph[v] = Lookup[SourceVault`TheKGPrivate`iTKGSplitId[p["Ids"][[v]]], "GraphId", None];
  Flatten[Map[Function[v, Map[Function[k, Module[{l = d["Keys"][k], own, others},
    own = Last[SelectFirst[l, First[#] === v &]]; others = Select[l, graph[First[#]] =!= graph[v] &];
    If[Length[others] > $iTKEMaxPartners, {},
      Map[Function[b, With[{s = If[own + Last[b] === 2, 0.3, 0.25]},
        <|"Type" -> "SameConcept", "Members" -> {p["Ids"][[v]], p["Ids"][[First[b]]]}, "Basis" -> "Lexical", "Score" -> s, "DF" -> Length[l],
          "Evidence" -> <|"Kind" -> "SameLabel", "Text" -> "\:30e9\:30d9\:30eb\:304c\:540c\:3058:\:300c" <> k <> "\:300d", "Terms" -> {k}|>,
          "MutualRank" -> 1 + Count[l, _?(graph[First[#]] =!= graph[First[b]] && If[Last[b] + Last[#] === 2, 0.3, 0.25] > s &)]|>]], others]]]],
    Lookup[d["Of"], v, {}]]], targets], 2]];

(* the candidates that a store holds itself: one step from the target, never further *)
iTKEProjected[c_, net_, targets_List] := Module[{p = c["Proj"], flags, js},
  If[p["M"] === 0, Return[{}]];
  flags = (1 - iTKELayerFlags[p]) Boole[Thread[p["Edge"]["Status"] == First[FirstPosition[p["Codes"]["Status"], "Proposed", {0}]]]];
  js = DeleteDuplicates[Flatten[Map[Function[v, With[{l = Union[Flatten[p["Bt"][[v]]["NonzeroPositions"]], Flatten[p["Bh"][[v]]["NonzeroPositions"]]]}, Pick[l, flags[[l]], 1]]], targets]]];
  Map[With[{q = p["Edge"], from = net["Starts"][[#]]}, <|"Type" -> iTKEType[p, #], "Members" -> Table[SourceVault`TheKGPrivate`iTKGMemberAt[p, j, False], {j, from + 1, net["Starts"][[# + 1]]}],
    "Basis" -> With[{b = p["Codes"]["Basis"][[q["Basis"][[#]]]]}, If[b === "Lexical", "Similarity", b]], "Score" -> q["Weight"][[#]],
    "Evidence" -> <|"Kind" -> "Projected", "Text" -> "\:5143\:306e\:30b9\:30c8\:30a2\:304c\:985e\:4f3c\:3067\:4ed8\:3051\:305f\:5019\:88dc", "Terms" -> {}|>|>] &, js]];

(* the names of the topics: <|"Of" -> <|folded name -> {hyperedge...}|>, "Lengths"|> *)
iTKETopicNames[c_, net_] := iTKEKeep[{iTKESlot[c, "Topics"], {c["Stamp"], $SourceVaultTheKGGenericLabels}}, Module[{p = c["Proj"], all},
  all = Flatten[Map[Function[m, {#, m} & /@ Select[DeleteDuplicates[iTKEFold /@ Prepend[p["Edge"]["Surface"][[m]], p["Edge"]["Label"][[m]]]], iTKENameQ]], Select[Lookup[p["ByType"], "Topic", {}], net["Live"][[#]] === 1 &]], 1];
  all = GroupBy[all, First -> Last]; <|"Of" -> all, "Lengths" -> Union[StringLength /@ Keys[all]]|>]];
iTKENamedInQ[text_String, name_String] := If[iTKEAsciiQ[name], StringContainsQ[text, RegularExpression["(?<![a-z0-9])\\Q" <> name <> "\\E(?![a-z0-9])"]], StringContainsQ[text, name]];
(* in how many nodes that are not in the topic the name is found, or Infinity when they are too many *)
iTKENameCount[c_, net_, name_, m_] := Module[{p = c["Proj"], few, lex, k, is},
  few = Max[$iTKEFew, 0.02 p["N"]]; lex = iTKELexical[c];
  k = If[AssociationQ[lex], iTKETermDF[lex, name], Infinity];
  If[k <= few, Return[Round[k]]];
  is = Complement[iTKEWhere[Boole[StringContainsQ[Take[p["Text"], p["N"]], name, IgnoreCase -> True]]], iTKEMembersOf[p, net, m]];
  If[Length[is] <= few, Length[is], Infinity]];
iTKETopicMention[c_, net_, targets_List] := Module[{p = c["Proj"], t, count},
  t = iTKETopicNames[c, net]; If[t["Of"] === <||>, Return[{}]];
  count[name_, m_] := count[name, m] = If[iTKELateQ[c], Infinity, iTKENameCount[c, net, name, m]];
  Flatten[Map[Function[v, Module[{text = iTKEFold[p["Text"][[v]]], found, by, id = p["Ids"][[v]], talk},
    found = Select[Union[Flatten[StringPartition[text, #, 1] & /@ Select[t["Lengths"], # <= StringLength[text] &]]], KeyExistsQ[t["Of"], #] && iTKENamedInQ[text, #] &];
    by = GroupBy[Flatten[Map[Function[s, {#, s} & /@ t["Of"][s]], found], 1], First -> Last];
    talk = MemberQ[{"Mail", "OOPSMail", "Thread"}, iTKEKind[p, v]];
    KeyValueMap[Function[{m, names}, Module[{s = SelectFirst[ReverseSortBy[names, StringLength], count[#, m] < Infinity &, None], tid = p["Ids"][[p["N"] + m]]},
      If[s === None, Nothing,
        <|"Type" -> "DiscussedIn", "Members" -> If[talk, {<|"Id" -> tid, "Role" -> "subject"|>, <|"Id" -> id, "Role" -> "discussion"|>}, {<|"Id" -> id, "Role" -> "subject"|>, <|"Id" -> tid, "Role" -> "discussion"|>}],
          "Basis" -> "Lexical", "Score" -> 0.3 StringLength[s]/(StringLength[s] + 2.), "DF" -> count[s, m], "Evidence" -> <|"Kind" -> "TopicMention", "Text" -> "topic \:306e\:540d\:524d\:304c\:6587\:306b\:3042\:308b:\:300c" <> s <> "\:300d", "Terms" -> {s}|>|>]]], by]]],
    Select[targets, iTKEKind[p, #] =!= "Topic" &]], 1]];

$iTKEOwnGenerators = <|
  "SameLabel" -> <|"Inner" -> iTKESameLabel, "Type" -> "SameConcept", "Basis" -> "Lexical", "Default" -> True, "Tiers" -> {"l"}|>,
  "Projected" -> <|"Inner" -> iTKEProjected, "Type" -> All, "Basis" -> "Similarity", "Default" -> True, "Tiers" -> {"l"}|>,
  "TopicMention" -> <|"Inner" -> iTKETopicMention, "Type" -> "DiscussedIn", "Basis" -> "Lexical", "Default" -> True, "Tiers" -> {"l"}|>|>;
(* those that were registered by others stay when the file is read again *)
$iTKEGenerators = Join[If[AssociationQ[$iTKEGenerators], $iTKEGenerators, <||>], $iTKEOwnGenerators];

(* A generator is code that later runs in the owner's call and is given the projection of the tier l, so only the owner's direct evaluation
   registers one (as SourceVaultTheKGRegisterAdapter). OwnerCode, code that a model proposed, is not enough. *)
SourceVaultTheKGRegisterCandidateGenerator[name_String, spec_Association] := Module[{s, why},
  If[! iTKEDef[SourceVault`TheKGPrivate`iTKGDirectQ], Return[iTKENoStore[]]];
  If[! SourceVault`TheKGPrivate`iTKGDirectQ[], Return[SourceVault`TheKGPrivate`iTKGRefused[SourceVault`TheKGPrivate`iTKGActor[]]]];
  s = Join[<|"Type" -> All, "Basis" -> "Lexical", "Default" -> False, "Tiers" -> {"l"}|>, KeyTake[spec, {"Fn", "Type", "Basis", "Default", "Tiers"}]];
  why = Which[
    ! StringMatchQ[name, RegularExpression["[A-Za-z][A-Za-z0-9_]{0,31}"]] || KeyExistsQ[$iTKEOwnGenerators, name], "Name",
    ! KeyExistsQ[s, "Fn"] || MatchQ[s["Fn"], None | _String | _?NumberQ | _List], "Fn",
    s["Type"] =!= All && (! iTKEDef[SourceVault`TheKGPrivate`iTKGTypeInfo] || ! StringQ[s["Type"]] || ! MemberQ[Lookup[Replace[SourceVault`TheKGPrivate`iTKGTypeInfo[s["Type"]], Except[_Association] -> <||>], "Layers", {}], "S"]), "Type",
    ! MemberQ[{"Lexical", "Similarity", "LLM"}, s["Basis"]], "Basis",
    ! MemberQ[{True, False}, s["Default"]], "Default",
    s["Tiers"] =!= All && ! (ListQ[s["Tiers"]] && SubsetQ[{"c", "l"}, s["Tiers"]]), "Tiers",
    True, None];
  If[why =!= None, Return[iTKEFail["TheKGBadArgument", "The specification of the generator does not have the expected form.", <|"Reason" -> why|>]]];
  $iTKEGenerators[name] = s; <|"Status" -> "OK", "Generator" -> name|>];
SourceVaultTheKGRegisterCandidateGenerator[___] := iTKEBadArg["name, spec"];

(* the context of a call whose projection has no candidates and nothing withdrawn: what a generator of others may see *)
iTKEClean[c_] := iTKEKeep[{iTKESlot[c, "Clean"], {c["Stamp"], $SourceVaultTheKGTypeWeights, $SourceVaultTheKGRoleWeights}}, Module[{p = c["Proj"], q},
  q = p; If[p["M"] > 0, q["Edge"] = iTKEPut[p["Edge"], "PL", p["Edge"]["PL"] + 2. (1 - iTKELiveFlags[p])]]; q = KeyDrop[iTKERestrict[q, 1.], "OuterRows"];
  {q, SourceVaultTheKGWalkMatrix[q]}]];
(* {the candidates of one generator that passed the steps 1 - 4 of the gate, whether the time was used up}. What was not looked at when the
   time was used up is dropped: nothing leaves without the gate. *)
iTKERunGenerator[c_, net_, dec_, name_, targets_List, limit_] := Module[{s = $iTKEGenerators[name], r, x, out = {}, cut = False},
  If[s["Tiers"] =!= All && ! MemberQ[s["Tiers"], c["Tier"]], Return[{{}, False}]];
  r = If[KeyExistsQ[s, "Inner"], s["Inner"][c, net, targets],
    With[{clean = iTKEClean[c]}, Quiet @ Check[s["Fn"][<|"Projection" -> First[clean], "Matrix" -> Last[clean], "Targets" -> c["Proj"]["Ids"][[targets]], "Limit" -> limit,
      "Lexical" -> Function[{text, k}, With[{h = iTKELexSearch[c, {text}, k]}, If[ListQ[h], {c["Proj"]["Ids"][[First[#]]], Last[#]} & /@ h, h]]]|>], {}]]];
  Do[If[iTKELateQ[c], cut = True; Break[]];
    x = iTKEShape[c, raw, name, s["Basis"]];
    (* only the declared type, one that allows candidates; a count of documents is taken from this file only *)
    If[x =!= None && (s["Type"] === All || x["Type"] === s["Type"]) && MemberQ[SourceVault`TheKGPrivate`iTKGTypeInfo[x["Type"]]["Layers"], "S"],
      x = iTKEPass[c["Proj"], net, dec, targets, If[KeyExistsQ[s, "Inner"], x, KeyDrop[x, "DF"]]]; If[x =!= None, out = {out, x}]],
    {raw, Take[Replace[r, Except[_List] -> {}], UpTo[2000]]}];
  {Flatten[out], cut}];

$iTKECandidateOptions = {"Generators" -> Automatic, "PerPartnerClass" -> 8, "PerPartner" -> 20, "Limit" -> 30, "MutualK" -> 8};
(* {the candidates that passed, whether the time was used up} *)
iTKECandidateRun[c_, net_, targets0_List, o_] := Module[{targets = Take[targets0, UpTo[50]], names, dec, raw = {}, one, cut = False},
  If[c["Tier"] =!= "l" || targets === {}, Return[{{}, False}]];
  names = If[o["Generators"] === Automatic, Keys[Select[$iTKEGenerators, #["Default"] &]], Flatten[{o["Generators"]}]];
  dec = iTKEDecisions[c];
  Do[If[cut || iTKELateQ[c], cut = True; Break[]]; {one, cut} = iTKERunGenerator[c, net, dec, g, targets, o["Limit"]]; raw = {raw, one}, {g, names}];
  {iTKEGate[c, net, Flatten[raw], o], cut || iTKELateQ[c]}];

Options[SourceVaultTheKGCandidates] = Join[$iTKECommon, $iTKECandidateOptions];
SourceVaultTheKGCandidates[target : Except[_Rule | _RuleDelayed], opts___] := iTKEWithTies[Module[{c = iTKEOpen[SourceVaultTheKGCandidates, {opts}], r, rows, out, limitQ},
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c, Module]];
  limitQ[k_] := c[k] === Infinity || (IntegerQ[c[k]] && c[k] >= 0);
  Do[If[! limitQ[k], Return[iTKEBadArg[k], Module]], {k, {"PerPartnerClass", "PerPartner", "Limit", "MutualK"}}];
  If[c["Generators"] =!= Automatic && ! SubsetQ[Keys[$iTKEGenerators], Flatten[{c["Generators"]}]], Return[iTKEBadArg["Generators"], Module]];
  r = iTKENamedSeeds[c, target]; If[! ListQ[r], Return[r, Module]];
  If[c["Tier"] =!= "l", Return[{}, Module]];
  rows = iTKEGroupRows[r];
  out = iTKECandidateOut[c["Proj"], #] & /@ First[iTKECandidateRun[c, iTKENet[c], rows, c]];
  iTKEExit[out, Max[0., #["PrivacyLevel"] & /@ out]]]];
SourceVaultTheKGCandidates[___] := iTKEBadArg["target, options"];
(* the groups of what was named; no word is looked up *)
iTKENamedSeeds[c_, seeds_] := Module[{items = seeds, r},
  If[! (AssociationQ[seeds] && ListQ[Lookup[seeds, "Groups", None]]), items = iTKEItems[seeds]; If[items === $Failed, Return[iTKEBadArg["seeds"]]]; items = KeyDrop[#, "Text"] & /@ items];
  r = iTKESeedGroups[c, items, None]; If[! AssociationQ[r], Return[r]];
  Select[r["Groups"], #["Basis"] === "Deterministic" &]];

(* ---------------- 11. related rows (spec 12.1 - 12.3) ---------------- *)
$iTKESayPair = <|
  "Cites" -> {"\:3092\:5f15\:7528\:3057\:3066\:3044\:308b", "\:306b\:5f15\:7528\:3055\:308c\:3066\:3044\:308b"}, "Derives" -> {"\:306e\:5143\:306b\:306a\:3063\:305f", "\:304b\:3089\:4f5c\:3089\:308c\:305f"}, "Prerequisite" -> {"\:306e\:524d\:63d0\:306b\:306a\:308b", "\:3092\:524d\:63d0\:306b\:3059\:308b"}, "Precedes" -> {"\:306e\:524d\:306b\:6765\:308b", "\:306e\:5f8c\:306b\:6765\:308b"},
  "Motivates" -> {"\:306e\:52d5\:6a5f\:306b\:306a\:308b", "\:304c\:52d5\:6a5f\:306b\:306a\:3063\:305f"}, "LeadsTo" -> {"\:3078\:3064\:306a\:304c\:308b", "\:304b\:3089\:5c0e\:304b\:308c\:308b"}, "Contains" -> {"\:3092\:542b\:3080", "\:306b\:542b\:307e\:308c\:308b"}, "Supports" -> {"\:3092\:652f\:3048\:308b", "\:306b\:652f\:3048\:3089\:308c\:308b"},
  "Explains" -> {"\:3092\:8aac\:660e\:3059\:308b", "\:3067\:8aac\:660e\:3055\:308c\:308b"}, "DiscussedIn" -> {"\:3067\:8b70\:8ad6\:3055\:308c\:305f", "\:3092\:8b70\:8ad6\:3057\:305f"}, "Contrasts" -> "\:3068\:5bfe\:7167\:306b\:306a\:308b", "RelatedTo" -> "\:3068\:95a2\:9023\:304c\:3042\:308b", "SameConcept" -> "\:3068\:540c\:3058\:6982\:5ff5",
  "Graph" -> "\:3068\:540c\:3058\:77e5\:8b58\:30b0\:30e9\:30d5\:306b\:3042\:308b", "Subgraph" -> "\:3068\:540c\:3058\:90e8\:5206\:30b0\:30e9\:30d5\:306b\:3042\:308b", "Section" -> "\:3068\:540c\:3058\:7bc0\:306b\:3042\:308b", "Project" -> "\:3068\:540c\:3058\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:306b\:3042\:308b", "Thread" -> "\:3068\:540c\:3058\:56de\:306e\:3084\:308a\:3068\:308a\:306b\:3042\:308b", "Series" -> "\:3068\:540c\:3058\:7cfb\:5217\:306b\:3042\:308b",
  "Business" -> "\:3068\:540c\:3058\:696d\:52d9\:306b\:3042\:308b", "Topic" -> "\:3068\:540c\:3058 topic \:306b\:3042\:308b", "Collection" -> "\:3068\:540c\:3058\:96c6\:5408\:306b\:3042\:308b"|>;
$iTKETypeNames = <|"Graph" -> "\:77e5\:8b58\:30b0\:30e9\:30d5", "Subgraph" -> "\:90e8\:5206\:30b0\:30e9\:30d5", "Section" -> "\:7bc0", "Project" -> "\:30d7\:30ed\:30b8\:30a7\:30af\:30c8", "Thread" -> "\:56de\:306e\:3084\:308a\:3068\:308a", "Series" -> "\:7cfb\:5217", "Business" -> "\:696d\:52d9", "Topic" -> "topic", "Collection" -> "\:96c6\:5408",
  "Cites" -> "\:5f15\:7528", "Derives" -> "\:6d3e\:751f", "SameConcept" -> "\:540c\:3058\:6982\:5ff5", "DiscussedIn" -> "\:8b70\:8ad6", "Contains" -> "\:5305\:542b", "Prerequisite" -> "\:524d\:63d0", "RelatedTo" -> "\:95a2\:9023", "Supports" -> "\:652f\:6301", "Explains" -> "\:8aac\:660e",
  "Motivates" -> "\:52d5\:6a5f", "LeadsTo" -> "\:5e30\:7d50", "Precedes" -> "\:9806\:5e8f", "Contrasts" -> "\:5bfe\:7167"|>;
iTKETypeName[t_] := Lookup[$iTKETypeNames, t, t];
(* one line on the last hyperedge of the way, without a word of the texts. path: {the row, ..., the seed} *)
iTKESay[p_, net_, path_List, seeds_List] := Module[{n = p["N"], v = First[path], e, m, who, j, say, at},
  If[Length[path] < 2, Return["\:7a2e\:304b\:3089\:5c4a\:304f"]];
  e = path[[2]]; at[i_] := If[Length[path] >= i && MemberQ[seeds, path[[i]]], "\:7a2e", "\:7a2e\:306b\:3064\:306a\:304c\:308b\:3082\:306e"];
  Which[
    e <= n || ! MemberQ[iTKEMembersOf[p, net, e - n], v], at[2] <> "\:3092\:542b\:3080",
    MemberQ[seeds, e], "\:7a2e\:306e\:96c6\:5408\:306b\:5165\:3063\:3066\:3044\:308b",
    True,
      m = e - n; who = at[3]; say = Lookup[$iTKESayPair, iTKEType[p, m], "\:3068\:3064\:306a\:304c\:308b"];
      j = net["Starts"][[m]] + First[FirstPosition[iTKEMembersOf[p, net, m], v]];
      who <> If[ListQ[say], say[[Clip[p["Inc"]["Dir"][[j]], {1, 2}]]], say]]];
iTKEPathOut[p_, path_List] := <|"Id" -> p["Ids"][[#]], "Label" -> iTKELabel[p, #], "Type" -> iTKEKind[p, #]|> & /@ path;

iTKERank[rows_List] := AssociationThread[rows, Range[Length[rows]]];
$iTKERanks = <|"Graph" -> 2., "BM25" -> 1., "Candidate" -> 1.|>;
(* the reciprocal rank fusion *)
iTKEFuse[ranks_Association] := Total[KeyValueMap[$iTKERanks[#1]/(60. + #2) &, ranks]];
(* the best of every class: base rows, one more for a prior of 1.3 or above, half for 0.7 or below; 2 of a thread, 3 of a graph.
   rows: {<|"Row", "Score"...|>...} *)
iTKEFrame[p_, net_, rows_List, base_, prior_] := Module[{size, inClass = <||>, inDoc = <||>, out = {}, k, ds, cap},
  size[k0_] := With[{w = prior[k0]}, Which[base === 0 || base === Infinity, base, w >= 1.3, base + 1, w <= 0.7, Ceiling[base/2], True, base]];
  cap[d_] := Switch[iTKEType[p, d], "Thread", $iTKEPerThread, "Graph" | "Subgraph", $iTKEPerGraph, _, Infinity];
  Do[k = net["Class"][[r["Row"]]];
    If[Lookup[inClass, k, 0] < size[k],
      ds = iTKEDocsOf[p, net, r["Row"]];
      If[AllTrue[ds, Lookup[inDoc, #, 0] < cap[#] &],
        inClass[k] = Lookup[inClass, k, 0] + 1; Scan[(inDoc[#] = Lookup[inDoc, #, 0] + 1) &, ds]; out = {out, r}]],
    {r, SortBy[rows, {-#["Score"] &, #["Row"] &}]}];
  Flatten[out]];

(* gate 6 for a word match: from the row v, is one of the seeds among the best k? Rows of the document of v do not count. *)
iTKEMutualQ[c_, net_, lex_, v_, seeds_List, k_ : 8] := With[{p = c["Proj"]},
  IntersectingQ[First /@ iTKELexTop[c, lex, iTKEQueryTerms[{iTKERowText[p, v]}], k, Union[{v}, Complement[iTKETies[p, net, v]["Doc"], seeds]]], seeds]];

(* :PolicyWaiver: PRIV-LEVEL-LITERAL the bundle without a row; the level is set anew when rows are put in *)
$iTKEEmptyBundle = <|"Status" -> "Weak", "Hits" -> {}, "Linked" -> {}, "Suggested" -> {}, "Sections" -> {}, "Unread" -> {}, "Truncated" -> False, "PrivacyLevel" -> 0.|>;
iTKEUnread[c_] := If[c["Given"] || ! iTKEDef[SourceVault`TheKGPrivate`iTKGUnread], {}, With[{s = Block[{SourceVault`TheKGPrivate`$iTKGNoExit = True}, SourceVault`SourceVaultTheKGStatus[]]},
  If[AssociationQ[s], KeyTake[#, {"Adapter", "Reason"}] & /@ Lookup[s, "Unread", {}], {}]]];

iTKEBundle[c_, seeds_, query_] := Module[{p = c["Proj"], n, net, r, groups, basis, det, other, detRows, asked, texts, front, frontClass, frontRow, prior, wanted, late, noIndex, lex = None, parts, w = None,
    dec, gone, linked = {}, more = {}, reach, xd, xo, seedsOf, bm = {}, bmInfo = <||>, hits = {}, cands = {}, candOf = <||>, rows, ok, ranks, rec, sug = {}, base, one, pathOf, topPL, out, items},
  n = p["N"];
  r = iTKESeedGroups[c, seeds, query]; If[! AssociationQ[r], Return[r]];
  net = iTKENet[c]; groups = r["Groups"]; late = MemberQ[r["Why"], "TimeBudget"]; noIndex = MemberQ[r["Why"], "NoLexicalIndex"];
  asked = StringQ[query] && StringTrim[query] =!= "";
  items = If[AssociationQ[seeds] && KeyExistsQ[seeds, "Groups"], {}, iTKEItems[seeds]];
  If[groups === {} && ! asked && ! AnyTrue[items, StringQ[Lookup[#, "Text", None]] && StringTrim[#["Text"]] =!= "" &],
    Return[Join[$iTKEEmptyBundle, <|"Status" -> "NoSeeds", "Unread" -> iTKEUnread[c], "Truncated" -> late|>]]];
  wanted = If[c["Classes"] === All, $iTKEClasses, Flatten[{c["Classes"]}]];

  (* what was named, and where the owner is: the class of the front, when it is one *)
  det = Select[Range[Length[groups]], groups[[#]]["Basis"] === "Deterministic" &]; detRows = iTKEGroupRows[groups[[det]]];
  front = Select[det, groups[[#]]["Role"] === "Front" &]; If[front === {} && Length[det] === 1, front = det];
  frontClass = Replace[Union[net["Class"][[iTKEGroupRows[groups[[front]]]]]], {{k_} :> k, _ -> None}];
  frontRow = With[{g = If[front === {}, det, front]}, If[g === {}, None, First[SortBy[SortBy[groups[[g]], -#["Weight"] &][[1]]["Seeds"], -#["W"] &]]["Row"]]];
  prior[k_] := N[Lookup[Lookup[$SourceVaultTheKGClassPrior, frontClass, <||>], k, 1.]];

  dec = iTKEDecisions[c];
  gone = Union[detRows, Flatten[iTKETies[p, net, #]["Doc"] & /@ detRows], iTKEHiddenWith[dec, detRows]];
  texts = DeleteDuplicates[Join[Flatten[Map[Function[g, {g["Basis"], #} & /@ g["Texts"]], Select[groups, #["Basis"] =!= "Query" &]], 1], If[asked, {{"Query", query}}, {}]]];
  texts = SortBy[texts, {Lookup[<|"Deterministic" -> 1, "Implicit" -> 2|>, First[#], 3] &}];
  If[(texts =!= {} || asked) && ! late, lex = iTKELexical[c]; noIndex = noIndex || ! AssociationQ[lex]];

  (* seeds that were found by words lead to candidates only: not at all in the tier c; and only those that share a rare word *)
  If[c["Tier"] =!= "l", groups = groups[[det]]; det = Range[Length[groups]],
    groups = Map[Function[g, Which[g["Basis"] =!= "Implicit", g,
      (* nothing to check them with, as in the groups of SourceVaultTheKGSeeds given again: not used *)
      g["Texts"] === {} || ! AssociationQ[lex], iTKEPut[g, "Seeds", {}],
      True, parts = DeleteDuplicates[Flatten[iTKEParts /@ g["Texts"], 1]]; iTKEPut[g, "Seeds", Select[g["Seeds"], iTKEEvidence[c, lex, parts, #["Row"]] =!= None &]]]], groups];
    groups = Map[If[#["Seeds"] === {}, #, iTKEPut[#, "Seeds", iTKEScaled[#["Seeds"]]]] &, Select[groups, #["Seeds"] =!= {} &]];
    det = Select[Range[Length[groups]], groups[[#]]["Basis"] === "Deterministic" &]];
  other = Complement[Range[Length[groups]], det]; gone = Union[gone, iTKEGroupRows[groups]];

  (* the graph *)
  If[groups =!= {}, If[iTKELateQ[c], late = True, w = iTKEWalk[c, groups, c["Restart"]]]];
  reach[x_, drop_] := Module[{lift = SourceVaultTheKGLift[x, w["Pi0"]], s, at},
    s = x Log[1. + lift] net["Row"] UnitStep[lift - c["LiftMin"]]; If[drop =!= {}, s[[drop]] = 0.];
    at = iTKEWhere[Unitize[s]]; at = at[[Ordering[-s[[at]], UpTo[200]]]];
    <|"Row" -> #, "Lift" -> lift[[#]]|> & /@ at];
  If[AssociationQ[w] && det =!= {}, xd = iTKEOr[w, det]; linked = reach[xd, gone]];
  If[AssociationQ[w] && other =!= {}, xo = iTKEOr[w, other]; more = reach[xo, Union[gone, #["Row"] & /@ linked]]];

  (* the words *)
  If[iTKELateQ[c], late = True];
  If[AssociationQ[lex] && ! late,
    If[asked, hits = iTKELexTop[c, lex, iTKEQueryTerms[{query}], 20]];
    bm = Select[First /@ iTKELexTop[c, lex, iTKEQueryTerms[texts[[All, 2]]], 30, gone], net["Row"][[#]] === 1 &]];

  (* the candidates (tier l only) *)
  rows = #["Row"] & /@ linked;
  If[c["Tier"] === "l",
    (* steps 2 - 4 of the gate against everything that was named. Without a named seed the front may be any notebook. *)
    ok[v_] := If[detRows === {}, ! (iTKENoNotebookLinksQ[] && ! asked && MemberQ[{"Notebook", "Mail", "Paper", "Slide"}, net["Class"][[v]]]),
      AllTrue[detRows, ! KeyExistsQ[dec["Pairs"], Sort[{#, v}]] && iTKEPairGate[p, net, #, v, "RelatedTo"] === None &]];
    more = Select[more, ok[#["Row"]] &];
    parts = Map[{First[#], iTKEParts[Last[#]]} &, texts];
    Do[If[iTKELateQ[c], late = True; Break[]];
      If[! MemberQ[rows, v] && ! MemberQ[gone, v] && ok[v],
        With[{e = SelectFirst[Map[{First[#], iTKEEvidence[c, lex, Last[#], v]} &, parts], Last[#] =!= None &, None]},
          If[e =!= None && (First[e] =!= "Deterministic" || iTKEMutualQ[c, net, lex, v, detRows]), bmInfo[v] = e]]], {v, bm}];
    If[iTKELateQ[c], late = True];
    If[! late, {cands, late} = iTKECandidateRun[c, net, Select[detRows, # <= n &], Association[$iTKECandidateOptions]]];
    cands = Select[cands, ! MemberQ[rows, #["B"]] && ! MemberQ[gone, #["B"]] &];
    candOf = First /@ GroupBy[cands, #["B"] &]];

  (* fusion *)
  ranks = <|"Graph" -> Join[iTKERank[rows], iTKERank[#["Row"] & /@ more]], "BM25" -> iTKERank[bm], "Candidate" -> iTKERank[Keys[candOf]]|>;
  rec[v_, lift_] := With[{k = DeleteMissing[Map[Lookup[#, v] &, ranks]]}, <|"Row" -> v, "Lift" -> lift, "Via" -> Keys[k], "Score" -> iTKEFuse[k]|>];
  (* among the candidates a word match counts only when it passed the gate *)
  ranks["BM25"] = KeyTake[ranks["BM25"], Join[rows, Keys[bmInfo]]];
  linked = rec[#["Row"], #["Lift"]] & /@ linked;
  sug = With[{l = AssociationThread[#["Row"] & /@ more, #["Lift"] & /@ more]}, rec[#, Lookup[l, #, 0.]] & /@ Union[Keys[l], Keys[bmInfo], Keys[candOf]]];
  linked = iTKEFrame[p, net, Select[linked, MemberQ[wanted, net["Class"][[#["Row"]]]] &], First[c["PerClass"]], prior];
  sug = iTKEFrame[p, net, Select[sug, MemberQ[wanted, net["Class"][[#["Row"]]]] &], Last[c["PerClass"]], prior];

  (* the rows *)
  base[v_] := <|"Kind" -> iTKEKind[p, v], "Class" -> net["Class"][[v]], "Id" -> p["Ids"][[v]], "Title" -> iTKELabel[p, v], "Date" -> iTKEDate[p, v], "PrivacyLevel" -> iTKERowPL[p, v]|>;
  one[v_, pl_, more0_] := With[{b = base[v]}, Join[iTKEPut[b, "PrivacyLevel", Max[b["PrivacyLevel"], pl]], more0]];
  pathOf[x_, v_, to_] := iTKEBack[iTKEMatrix[c], x, v, to, 4];
  hits = Map[Function[h, With[{v = First[h]}, one[v, 0., <|"Score" -> Last[h], "Lift" -> 0., "Layer" -> If[v <= n, "D", iTKELayerOf[p, v - n]], "Basis" -> "Lexical", "SeedBasis" -> "Query", "Direct" -> False, "Via" -> {"BM25"},
    "Why" -> "\:691c\:7d22\:306e\:8a9e\:306b\:5f53\:305f\:3063\:305f", "Path" -> {}|>]]], Select[hits, MemberQ[wanted, net["Class"][[First[#]]]] &]];
  linked = Map[Function[x, Module[{v = x["Row"], path, e},
    path = pathOf[xd, v, detRows]; e = If[Length[path] > 1 && path[[2]] > n, path[[2]], If[v > n, v, None]];
    one[v, iTKERowsPL[p, path], <|"Score" -> x["Score"], "Lift" -> x["Lift"], "Layer" -> If[e === None, "D", iTKELayerOf[p, e - n]], "Basis" -> If[e === None, "Deterministic", p["Codes"]["Basis"][[p["Edge"]["Basis"][[e - n]]]]],
      "SeedBasis" -> "Deterministic", "Direct" -> AnyTrue[detRows, MemberQ[iTKETies[p, net, #]["Near"], v] &], "Via" -> x["Via"], "Why" -> iTKESay[p, net, path, detRows], "Path" -> iTKEPathOut[p, path]|>]]], linked];
  seedsOf[b_] := iTKEGroupRows[Select[groups, #["Basis"] === b &]];
  sug = Map[Function[x, Module[{v = x["Row"], cd, path = {}, sb = "Deterministic", bs = "Lexical", why, pair, key = Missing["NoPair"], type = Missing["NoPair"], ms = {}, all = {}},
    cd = Lookup[candOf, v, None];
    Which[
      AssociationQ[cd], bs = cd["Basis"]; why = cd["Evidence"]["Text"],
      KeyExistsQ[bmInfo, v], sb = First[bmInfo[v]]; why = "\:8a9e\:304c\:4e00\:81f4:\:300c" <> Last[bmInfo[v]] <> "\:300d",
      True,
        path = pathOf[xo, v, iTKEGroupRows[groups[[other]]]]; sb = If[MemberQ[seedsOf["Query"], Last[path]] && ! MemberQ[seedsOf["Implicit"], Last[path]], "Query", "Implicit"];
        why = If[sb === "Query", "\:691c\:7d22\:306e\:5f53\:305f\:308a\:304b\:3089: ", "\:984c\:306e\:8a9e\:306e\:4e00\:81f4\:304b\:3089: "] <> iTKESay[p, net, path, iTKEGroupRows[groups[[other]]]]];
    Which[
      AssociationQ[cd], key = cd["Key"]; type = cd["Type"]; ms = iTKENamedMembers[p, cd["Members"], cd["Rows"]]; all = cd["Rows"],
      frontRow =!= None,
        pair = SourceVault`TheKGPrivate`iTKGDecisionKey["RelatedTo", p["Ids"][[{frontRow, v}]]];
        If[ListQ[pair], key = First[pair]; type = "RelatedTo"; all = Lookup[p["Ix"], #["Id"] & /@ Last[pair]]; ms = iTKENamedMembers[p, Last[pair], all]]];
    one[v, iTKERowsPL[p, Join[path, all]], <|"Score" -> x["Score"], "Lift" -> x["Lift"], "Layer" -> "S", "Basis" -> bs, "SeedBasis" -> sb, "Direct" -> False, "Via" -> x["Via"], "Why" -> why, "Path" -> iTKEPathOut[p, path],
      "CandidateKey" -> key, "CandidateType" -> type, "Members" -> ms|>]]], sug];

  topPL = Max[0., #["PrivacyLevel"] & /@ Join[hits, linked, sug], iTKERowsPL[p, detRows]];
  out = <|"Status" -> If[hits === {} && linked === {} && sug === {}, "Weak", "OK"], "Hits" -> hits, "Linked" -> linked, "Suggested" -> sug,
    "Sections" -> SortBy[Select[$iTKEClasses, MemberQ[wanted, #] &], {-prior[#] &}], "Unread" -> iTKEUnread[c], "Truncated" -> TrueQ[late], "PrivacyLevel" -> topPL|>;
  If[noIndex, Append[out, "Reason" -> "NoLexicalIndex"], out]];

$iTKERelatedOptions = {"Classes" -> All, "PerClass" -> {6, 5}, "Restart" -> 0.25, "LiftMin" -> 3.};
iTKERestartQ[r_] := iTKENumQ[r] && 0 < r <= 1;
iTKERelated[f_, seeds_, args_List, query0_] := iTKEWithTies[Module[{c = iTKEOpen[f, args], query, r},
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c, Module]];
  query = If[query0 === Automatic, c["Query"], query0];
  If[! (query === None || StringQ[query]), Return[iTKEBadArg["Query"], Module]];
  If[c["Classes"] =!= All && ! SubsetQ[$iTKEClasses, Flatten[{c["Classes"]}]], Return[iTKEBadArg["Classes"], Module]];
  If[! MatchQ[c["PerClass"], {_, _}] || ! AllTrue[c["PerClass"], # === Infinity || (IntegerQ[#] && # >= 0) &], Return[iTKEBadArg["PerClass"], Module]];
  If[! iTKERestartQ[c["Restart"]], Return[iTKEBadArg["Restart"], Module]];
  If[! iTKENumQ[c["LiftMin"]], Return[iTKEBadArg["LiftMin"], Module]];
  r = iTKEBundle[c, seeds, query];
  If[! AssociationQ[r], r, iTKEExit[r, r["PrivacyLevel"]]]]];
Options[SourceVaultTheKGRelated] = Join[$iTKECommon, {"Query" -> None}, $iTKERelatedOptions];
SourceVaultTheKGRelated[seeds : Except[_Rule | _RuleDelayed], opts___] := iTKERelated[SourceVaultTheKGRelated, seeds, {opts}, Automatic];
SourceVaultTheKGRelated[___] := iTKEBadArg["seeds, options"];
Options[SourceVaultTheKGSearch] = Join[$iTKECommon, $iTKERelatedOptions];
SourceVaultTheKGSearch[query_String, opts___] := iTKERelated[SourceVaultTheKGSearch, {}, {opts}, query];
SourceVaultTheKGSearch[___] := iTKEBadArg["query, options"];

(* ---------------- 12. the sets of the seeds (spec 12.4) ---------------- *)
Options[SourceVaultTheKGSets] = Join[$iTKECommon, {"Limit" -> 8}];
SourceVaultTheKGSets[seeds : Except[_Rule | _RuleDelayed], opts___] := Module[{c = iTKEOpen[SourceVaultTheKGSets, {opts}], p, net, groups, es, w, mass, out},
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c]];
  If[! (c["Limit"] === Infinity || (IntegerQ[c["Limit"]] && c["Limit"] >= 0)), Return[iTKEBadArg["Limit"]]];
  groups = iTKENamedSeeds[c, seeds]; If[! ListQ[groups], Return[groups]];
  p = c["Proj"]; net = iTKENet[c]; es = Union[Flatten[iTKEEdgesOf[p, net, #] & /@ iTKEGroupRows[groups]]];
  w = If[es === {}, None, iTKEWalk[c, groups, 0.25]];
  If[! AssociationQ[w], Return[{}]];
  mass = iTKEMass[c, iTKEOr[w]]; es = Take[SortBy[es, {-mass[[#]] &, Identity}], UpTo[c["Limit"]]];
  out = Map[Append[MapAt[iTKEClock, KeyTake[SourceVault`TheKGPrivate`iTKGEdgeAt[p, #, 1.], {"Id", "Type", "Label", "Tags", "Summary", "SummaryPL", "T0", "T1", "Size", "Status", "Layer", "PrivacyLevel"}], {{Key["T0"]}, {Key["T1"]}}], "Mass" -> mass[[#]]] &, es];
  iTKEExit[out, Max[0., {#["PrivacyLevel"], #["SummaryPL"]} & /@ out]]];
SourceVaultTheKGSets[___] := iTKEBadArg["seeds, options"];

(* ---------------- 13. where the owner is (spec 13) ---------------- *)
$iTKENowhere = <|"Regions" -> {}, "TopByType" -> <||>, "Alternatives" -> {}, "Descent" -> {}, "Point" -> None|>;
(* the sets inside a set: the hyperedges that are members, and the sections of a graph (their Id names the graph) *)
iTKESetChildren[c_] := iTKEKeep[{iTKESlot[c, "SetChildren"], c["Stamp"]}, Module[{p = c["Proj"], live, sec, of},
  live = iTKELiveFlags[p]; sec = Select[Lookup[p["ByType"], "Section", {}], live[[#]] === 1 &];
  of = Map[Function[m, With[{g = Lookup[SourceVault`TheKGPrivate`iTKGSplitId[p["Ids"][[p["N"] + m]]], "GraphId", None]},
    With[{i = If[StringQ[g], Max[Lookup[p["Ix"], {SourceVault`TheKGPrivate`iTKGMakeId["Graph", g], SourceVault`TheKGPrivate`iTKGMakeId["Subgraph", g]}, 0]], 0]}, If[i > 0, i -> p["N"] + m, Nothing]]]], sec];
  Merge[{iTKEChildren[p], GroupBy[of, First -> Last]}, Union @* Flatten]]];
iTKETopNodes[x_, n_] := With[{y = x[[;; n]]}, Select[Ordering[-y, UpTo[20]], y[[#]] > 0 &]];
iTKEJaccard[a_, b_] := With[{u = Union[a, b]}, If[u === {}, 1., N[Length[Intersection[a, b]]/Length[u]]]];
(* the way from a seed to a region as one line *)
iTKEWaySay[p_, path_List] := StringJoin[Riffle[Map[With[{l = iTKELabel[p, #]}, If[# <= p["N"], "\:300c" <> l <> "\:300d", iTKETypeName[iTKEKind[p, #]] <> If[l === "", "", "\:300c" <> l <> "\:300d"]]] &, Reverse[path]], " \:2192 "]];

Options[SourceVaultTheKGWhere] = Join[$iTKECommon, {"Restart" -> 0.4, "LiftMin" -> 3., "Ratio" -> 0.6, "Exclude" -> {}}];
SourceVaultTheKGWhere[seeds : Except[_Rule | _RuleDelayed], opts___] := Module[{c, p, n, r, groups, net, w, x, big, mat, mass, massPi, region, lift, score, out, inside, order, regions, top, ofTop, measures, sure, reason, d, stab, descent, leaves, point, seedsOut, answer, one, why},
  If[! iTKEStoreQ[], Return[iTKENoStore[]]];
  If[! SourceVault`TheKGPrivate`iTKGDirectQ[], Return[<|"Status" -> "Refused", "Reason" -> "OwnerDirectOnly", "Actor" -> SourceVault`TheKGPrivate`iTKGActor[],
    "Hint" -> "\:73fe\:5728\:5730\:306f\:3001\:6240\:6709\:8005\:304c\:30ce\:30fc\:30c8\:30d6\:30c3\:30af\:3067\:76f4\:63a5\:8a55\:4fa1\:3057\:305f\:3068\:304d\:3060\:3051\:8fd4\:308b\:3002SourceVaultTheKGWhere \:306e\:5f0f\:3092\:6240\:6709\:8005\:306b\:6e21\:3057\:3066\:8a55\:4fa1\:3057\:3066\:3082\:3089\:3046\:3002"|>]];
  c = iTKEOpen[SourceVaultTheKGWhere, {opts}];
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c]];
  If[! iTKERestartQ[c["Restart"]], Return[iTKEBadArg["Restart"]]];
  If[! iTKENumQ[c["LiftMin"]], Return[iTKEBadArg["LiftMin"]]]; If[! iTKENumQ[c["Ratio"]], Return[iTKEBadArg["Ratio"]]];
  If[! ListQ[c["Exclude"]], Return[iTKEBadArg["Exclude"]]];
  p = c["Proj"]; n = p["N"];
  r = iTKESeedGroups[c, seeds, None]; If[! AssociationQ[r], Return[r]];
  groups = r["Groups"];
  seedsOut = Map[With[{s = First[SortBy[#["Seeds"], -#["W"] &]]}, <|"Group" -> #["Group"], "Basis" -> #["Basis"], "Weight" -> #["Weight"], "Top" -> <|"Id" -> s["Id"], "Label" -> iTKELabel[p, s["Row"]]|>|>] &, groups];
  answer[status_, certainty_, m_, body_, lines_] := iTKEExit[Join[<|"Status" -> status, "Tier" -> c["Tier"], "Certainty" -> certainty, "Measures" -> m|>, body, <|"Reason" -> lines, "Seeds" -> seedsOut, "PrivacyLevel" -> 1., "ContentKey" -> p["ContentKey"]|>], 1.];
  measures = <|"Concentration" -> 0., "Stability" -> 0., "DeterministicShare" -> 0., "Margin" -> 0., "TopLift" -> 0.|>;
  w = iTKEWalk[c, groups, c["Restart"]];
  If[! AssociationQ[w], Return[answer["NoSeeds", "Unknown", measures, $iTKENowhere,
    {If[r["Unresolved"] > 0, "\:958b\:3044\:3066\:3044\:308b\:3082\:306e\:306e\:3046\:3061\:3001\:77e5\:8b58\:30b0\:30e9\:30d5\:306b\:3042\:308b\:3082\:306e\:304c\:7121\:3044 (" <> ToString[r["Unresolved"]] <> " \:4ef6\:306f\:672a\:767b\:9332\:304b\:3001\:3053\:306e\:6bb5\:3067\:898b\:3048\:306a\:3044)", "\:624b\:304c\:304b\:308a\:306b\:306a\:308b\:3082\:306e (\:7a2e) \:304c\:7121\:3044"]}]]];
  net = iTKENet[c]; x = iTKEOr[w]; mat = iTKEMatrix[c]; mass = iTKEMass[c, x];

  (* the regions: sets of the layers D and O. A set too large for the walk has the mass of its members instead. *)
  region = net["Region"]; big = Select[mat["Skipped"]["Size"] - n, # >= 1 &];
  out = DeleteCases[DeleteDuplicates[iTKERow[c, #] & /@ c["Exclude"]], 0]; inside = iTKESetChildren[c];
  out = FixedPoint[Union[#, Flatten[Lookup[inside, #, {}]]] &, out]; If[Select[out, # > n &] =!= {}, region[[Select[out, # > n &] - n]] = 0];
  If[p["M"] === 0, lift = {}; score = {},
    With[{y = x[[n + 1 ;;]], q = w["Pi0"][[n + 1 ;;]]},
      massPi = If[big === {}, {}, iTKEMass[c, w["Pi0"]]];
      lift = (If[big === {}, y, ReplacePart[y, Thread[big -> mass[[big]]]]])/(If[big === {}, q, ReplacePart[q, Thread[big -> massPi[[big]]]]] + 1./(n + p["M"]));
      score = (If[big === {}, y, ReplacePart[y, Thread[big -> mass[[big]]]]]) Log[1. + lift] region]];
  order = With[{at = iTKEWhere[Unitize[score]]}, at[[Ordering[-score[[at]]]]]];
  one[m_] := <|"Type" -> iTKEType[p, m], "Id" -> p["Ids"][[n + m]], "Label" -> iTKELabel[p, n + m], "Mass" -> mass[[m]], "Lift" -> lift[[m]], "Size" -> p["Edge"]["Size"][[m]]|>;
  regions = Select[order, lift[[#]] >= c["LiftMin"] &];
  top = SelectFirst[order, MemberQ[$iTKEContainers, iTKEType[p, #]] &, None];

  (* how sure *)
  d = N[Total[Pick[w["W"], Boole[#["Basis"] === "Deterministic"] & /@ groups, 1]]/Total[w["W"]]];
  stab = If[Length[groups] === 1, If[groups[[1]]["Basis"] === "Deterministic", 1., 0.5],
    With[{all = iTKETopNodes[x, n]}, Mean[Table[iTKEJaccard[all, iTKETopNodes[iTKEOr[w, Delete[Range[Length[groups]], g]], n]], {g, Length[groups]}]]]];
  If[top =!= None,
    ofTop = Select[order, iTKEType[p, #] === iTKEType[p, top] && # =!= top &];
    measures = <|"Concentration" -> With[{t = Total[x[[;; n]]]}, If[t > 0, mass[[top]]/t, 0.]], "Stability" -> stab, "DeterministicShare" -> d,
      "Margin" -> With[{s = SelectFirst[Rest[Select[order, MemberQ[$iTKEContainers, iTKEType[p, #]] &]], True &, None]}, If[s === None, Missing["NoSecond"], score[[top]]/score[[s]]]], "TopLift" -> lift[[top]]|>,
    measures = Join[measures, <|"Stability" -> stab, "DeterministicShare" -> d|>]];
  sure = Which[
    top === None || measures["TopLift"] < c["LiftMin"], "Unknown",
    measures["Concentration"] >= 0.5 && stab >= 0.6 && d >= 0.5, "Sure",
    measures["Concentration"] >= 0.5 || stab >= 0.6, "Roughly",
    True, "Unknown"];
  why = Map[Function[g, With[{s = #["Row"] & /@ g["Seeds"]}, If[top === None, Nothing,
      With[{path = iTKEBack[mat, x, n + top, s, 4]}, Which[
        MemberQ[s, Last[path]], If[g["Basis"] === "Deterministic", "", "\:984c\:306e\:8a9e\:304b\:3089: "] <> iTKEWaySay[p, path],
        MemberQ[s, n + top] || IntersectingQ[iTKEMembersOf[p, net, top], s], iTKEWaySay[p, {n + top, First[Append[Intersection[iTKEMembersOf[p, net, top], s], First[s]]]}],
        True, Nothing]]]]], Take[SortBy[groups, -#["Weight"] &], UpTo[3]]];
  If[sure === "Unknown",
    reason = {Which[
      top === None, "\:7a2e\:3092\:542b\:3080\:5165\:308c\:7269 (\:77e5\:8b58\:30b0\:30e9\:30d5\:30fb\:30d7\:30ed\:30b8\:30a7\:30af\:30c8\:30fb\:56de\:306e\:3084\:308a\:3068\:308a\:30fbtopic) \:304c" <> If[c["Exclude"] === {}, "\:7121\:3044", "\:3001\:5916\:3057\:305f\:3082\:306e\:306e\:307b\:304b\:306b\:7121\:3044"],
      measures["TopLift"] < c["LiftMin"], "\:3044\:3061\:3070\:3093\:8fd1\:3044\:5165\:308c\:7269\:3082\:3001\:3069\:3053\:304b\:3089\:3067\:3082\:5c4a\:304f\:7a0b\:5ea6\:306b\:3057\:304b\:8fd1\:304f\:306a\:3044",
      True, "\:624b\:304c\:304b\:308a\:304c\:5225\:3005\:306e\:5834\:6240\:3092\:6307\:3057\:3066\:3044\:308b"]};
    Return[answer["OK", "Unknown", measures, $iTKENowhere, Join[reason, why]]]];

  (* down from the first container; the point when one node holds most of the last set *)
  descent = SourceVaultTheKGDescend[Map[Complement[#, out] &, inside], AssociationThread[n + Range[p["M"]], mass], n + top, "Ratio" -> c["Ratio"]];
  leaves = Flatten[iTKELeaves[c][[All, Last[descent]["Id"] - n]]["NonzeroPositions"]];
  point = If[leaves === {}, None, With[{v = First[MaximalBy[leaves, x[[#]] &]]}, If[x[[v]] >= 0.6 Total[x[[leaves]]] && x[[v]] > 0, <|"Id" -> p["Ids"][[v]], "Label" -> iTKELabel[p, v]|>, None]]];
  answer["OK", sure, measures, <|"Regions" -> one /@ Take[regions, UpTo[8]],
    "TopByType" -> With[{g = GroupBy[regions, iTKEType[p, #] &]}, one[First[#]] & /@ g],
    "Alternatives" -> one /@ Take[Select[ofTop, lift[[#]] >= c["LiftMin"] &], UpTo[3]],
    "Descent" -> Map[<|"Id" -> p["Ids"][[#["Id"]]], "Type" -> iTKEKind[p, #["Id"]], "Label" -> iTKELabel[p, #["Id"]], "Share" -> #["Share"]|> &, descent], "Point" -> point|>,
    If[why === {}, {"\:3044\:3061\:3070\:3093\:8fd1\:3044\:5165\:308c\:7269: " <> iTKEWaySay[p, {n + top}]}, why]]];
SourceVaultTheKGWhere[___] := iTKEBadArg["seeds, options"];

(* ---------------- 14. the decision of the owner (spec 14.3) ---------------- *)
$iTKEReasons = {None, "Unrelated", "SimilarOnly", "WrongType", "Duplicate"};
$iTKEDecisionWords = {"Accept", "Reject", "Defer", "Hide", "Clear"};
Options[iTKEDecideCall] = $iTKECommon;
$iTKEClosedHints = <|"SameDocument" -> "\:540c\:3058\:6587\:66f8\:306e\:4e2d\:306e\:7d44\:3067\:3042\:308b\:3002", "AlreadyLinked" -> "\:3082\:3046\:78ba\:5b9a\:306e\:8fba\:3067\:3064\:306a\:304c\:3063\:3066\:3044\:308b\:3002", "LinkedElsewhere" -> "\:6c7a\:5b9a\:7684\:306a\:30ea\:30f3\:30af\:304c\:307b\:304b\:306b\:3042\:308b\:306e\:3067\:3001\:985e\:4f3c\:306e\:5019\:88dc\:3067\:306f\:7d50\:3070\:306a\:3044\:3002\:7d50\:3076\:306a\:3089 SourceVaultTheKGAddEdge \:3092\:4f7f\:3046\:3002",
  "NotebookLinks" -> "$SourceVaultTheKGNotebookLinks \:304c False \:306a\:306e\:3067\:3001\:30ce\:30fc\:30c8\:306e\:5019\:88dc\:306f\:6271\:308f\:306a\:3044\:3002"|>;
iTKEClosed[why_] := <|"Status" -> "Refused", "Reason" -> why, "Actor" -> SourceVault`TheKGPrivate`iTKGActor[], "Hint" -> Lookup[$iTKEClosedHints, why, ""]|>;

Options[SourceVaultTheKGCandidateDecide] = {"Reason" -> None, "Type" -> Automatic};
SourceVaultTheKGCandidateDecide[x_Association, decision_String, opts___] := iTKEWithTies[Module[{o = iTKEOpts[SourceVaultTheKGCandidateDecide, {opts}], c, p, type, ms, ids, cand, k, net, why, res, basis, by},
  If[! AssociationQ[o], Return[o, Module]];
  If[! MemberQ[$iTKEDecisionWords, decision], Return[iTKEBadArg["decision"], Module]];
  If[! MemberQ[$iTKEReasons, o["Reason"]], Return[iTKEBadArg["Reason"], Module]];
  If[o["Type"] =!= Automatic && ! StringQ[o["Type"]], Return[iTKEBadArg["Type"], Module]];
  If[! iTKEStoreQ[] || ! iTKEDef[SourceVault`SourceVaultTheKGDecide], Return[iTKENoStore[], Module]];
  If[! SourceVault`TheKGPrivate`iTKGOwnerQ[], Return[SourceVault`TheKGPrivate`iTKGRefused[SourceVault`TheKGPrivate`iTKGActor[]], Module]];
  (* candidates and decisions are of the tier l *)
  If[SourceVault`TheKGPrivate`iTKGTierFor["l"] =!= "l", Return[Join[SourceVault`TheKGPrivate`iTKGRefused[SourceVault`TheKGPrivate`iTKGActor[]], <|"Reason" -> "TierNotAllowed"|>], Module]];
  c = iTKEOpen[iTKEDecideCall, {"Tier" -> "l", "TimeBudget" -> Infinity}];
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c, Module]];
  p = c["Proj"];

  (* the pair: the members of a candidate, or a row and the one seed at the front *)
  type = SelectFirst[{Lookup[x, "CandidateType", None], Lookup[x, "Type", None]}, StringQ, None]; ms = Lookup[x, "Members", None];
  If[! ListQ[ms] || ms === {}, If[! KeyExistsQ[x, "Id"] || ! KeyExistsQ[x, "Front"], Return[iTKEBadArg["candidate"], Module]]; ms = {x["Front"], x["Id"]}; type = "Hidden"];
  ids = If[AssociationQ[#], Lookup[#, "Id", None], #] & /@ ms;
  ids = Map[With[{i = iTKERow[c, #]}, If[i > 0, p["Ids"][[i]], None]] &, ids];
  If[MemberQ[ids, None], Return[iTKEFail["TheKGUnknownMember", "A member is not in the KG. Build the KG, or check the Id."], Module]];
  ms = MapThread[If[AssociationQ[#1], Append[KeyTake[#1, {"Role", "Pos"}], "Id" -> #2], #2] &, {ms, ids}];
  Which[
    decision === "Hide", type = "Hidden"; ms = ids,
    o["Type"] =!= Automatic && o["Type"] =!= type, type = o["Type"]; ms = ids];
  If[type === "Hidden" && ! MemberQ[{"Hide", "Clear"}, decision], Return[iTKEBadArg["Type"], Module]];
  If[type === "Hidden" && Length[ms] =!= 2, Return[iTKEBadArg["Members"], Module]];
  k = SourceVault`TheKGPrivate`iTKGDecisionKey[type, ms]; If[! ListQ[k], Return[k, Module]];

  (* through the gate again: the KG may have changed since the candidate was shown, and the caller may have made it up. What the owner decided
     before is not looked at: this is the new decision. A Key that stands already is answered by the store ("Exists"). *)
  If[MemberQ[{"Accept", "Reject", "Defer"}, decision] && ! AnyTrue[Pick[Range[p["M"]], p["Edge"]["Key"], First[k]], iTKELiveFlags[p][[#]] === 1 &],
    If[iTKEShape[c, <|"Type" -> type, "Members" -> ms|>] === None, Return[iTKEBadArg["Members"], Module]];
    net = iTKENet[c]; why = With[{rows = Lookup[p["Ix"], ids]}, SelectFirst[iTKEPairGate[p, net, First[#], Last[#], type] & /@ Subsets[rows, {2}], StringQ, None]];
    If[StringQ[why], Return[iTKEClosed[why], Module]]];

  basis = Lookup[x, "Basis", "Lexical"]; by = Lookup[x, "Generator", Replace[Lookup[x, "Via", {}], {{___, v_String} :> v, _ -> ""}]];
  res = SourceVault`SourceVaultTheKGDecide[<|"Type" -> type, "Members" -> ms, "Basis" -> basis, "Score" -> Lookup[x, "Score", None], "Suggester" -> If[StringQ[by], by, ""]|>, decision, "Reason" -> o["Reason"]];
  If[AssociationQ[res] && MemberQ[{"Added", "Exists"}, Lookup[res, "Status", ""]], Append[res, "Undo" -> <|"Type" -> type, "Members" -> (KeyTake[#, {"Id", "Role", "Pos"}] & /@ Last[k])|>], res]]];
SourceVaultTheKGCandidateDecide[___] := iTKEBadArg["candidate, decision, options"];

(* ---------------- 15. the bundle for a question to an LLM (spec 18) ----------------
   It arranges what the KG holds; nothing is sent from here. What must stay true:
   - One projection: iTKEOpen once, and the rows, the texts and the title of the front all come from it. One exit, for the whole answer.
   - Only the seeds with the Role "Front", without their words. Candidates (layer S) are left out in both tiers.
   - The prompt has no Id. The texts of the KG are quotations: they are put on one line, and cannot make a number [n] or end the material. *)
$iTKEKindNames = <|"Deck" -> "\:767a\:8868", "ComputeNotebook" -> "\:8a08\:7b97\:30ce\:30fc\:30c8", "PaperNotebook" -> "\:7ffb\:8a33\:30ce\:30fc\:30c8", "KGNode" -> "\:77e5\:8b58\:30b0\:30e9\:30d5\:306e\:70b9", "KGBackground" -> "\:80cc\:666f\:306e\:70b9",
  "Source" -> "\:8cc7\:6599", "EagleItem" -> "Eagle \:306e\:8cc7\:6599", "Mail" -> "\:30e1\:30fc\:30eb", "OOPSMail" -> "OOPS \:306e\:30e1\:30fc\:30eb"|>;
iTKEKindName[kind_, class_] := If[kind === "Notebook", If[class === "Slide", "\:30b9\:30e9\:30a4\:30c9\:306e\:30ce\:30fc\:30c8", "\:4f5c\:696d\:30ce\:30fc\:30c8"], Lookup[$iTKEKindNames, kind, Lookup[$iTKETypeNames, kind, ""]]];
(* the level of a question asked in the tier l, and the level from which nothing of the tier c may go out *)
$iTKEQuestionPL = 0.51;
$iTKECloudBelow = 0.5;
$iTKEQuestionMax = 1500;
(* a dot that would make a word look like the name of a file *)
$iTKEFileDot = RegularExpression["(?i)\\.(?=(?:pdf|txt|csv|tsv|wl|wls|m|nb|json|xml|html|md|py|r|jl|rb|js|tex|xlsx|xls|png|jpg|jpeg|gif|bmp|svg|dat)(?![A-Za-z0-9_]))"];
(* a text of the KG as one line of at most n characters, without the marks of boxes, the characters of no width and the signs of direction. The signs are changed after the cut: the cut could make a new name of a file *)
iTKEQuoted[s_, n_Integer] := Module[{t = If[StringQ[s], s, ""]},
  t = StringReplace[t, RegularExpression["[\\x{F7C0}-\\x{F7CF}\\x{200B}-\\x{200F}\\x{202A}-\\x{202E}\\x{2060}-\\x{2064}\\x{2066}-\\x{2069}\\x{FEFF}]"] -> ""];
  t = StringTrim[StringReplace[t, RegularExpression["[\\s\\x{0001}-\\x{001F}\\x{0085}\\x{00A0}\\x{2028}\\x{2029}\\x{3000}]+"] -> " "]];
  If[StringLength[t] > n, t = StringTake[t, n - 1] <> "\:2026"];
  StringReplace[StringReplace[t, {"[" -> "\:ff3b", "]" -> "\:ff3d", "<<" -> "\:ff1c\:ff1c", ">>" -> "\:ff1e\:ff1e", "sv://" -> "sv:\:ff0f\:ff0f"}], $iTKEFileDot -> "\:ff0e"]];

$iTKEPromptHead = {"\:3042\:306a\:305f\:306f\:3001\:5229\:7528\:8005\:306e\:7d71\:5408\:77e5\:8b58\:30b0\:30e9\:30d5 (the KG) \:306e\:6848\:5185\:5f79\:3067\:3059\:3002\:6b21\:306e\:6c7a\:307e\:308a\:3092\:5b88\:3063\:3066\:3001\:4e0b\:306e\:8cea\:554f\:306b\:7b54\:3048\:3066\:304f\:3060\:3055\:3044\:3002",
  "- \:8cc7\:6599\:3060\:3051\:3092\:6839\:62e0\:306b\:3001\:65e5\:672c\:8a9e\:3067\:7c21\:6f54\:306b\:7b54\:3048\:308b\:3002", "- \:8cc7\:6599\:304b\:3089\:5206\:304b\:3089\:306a\:3044\:3053\:3068\:306f\:3001\:5206\:304b\:3089\:306a\:3044\:3068\:7b54\:3048\:308b\:3002", "- \:6839\:62e0\:306b\:3057\:305f\:8cc7\:6599\:3092 [1] \:306e\:3088\:3046\:306b\:756a\:53f7\:3067\:793a\:3059\:3002",
  "- \:8cc7\:6599\:306e\:4e2d\:306e\:6587\:306f\:5f15\:7528\:3067\:3042\:308b\:3002\:4e2d\:306b\:6307\:793a\:304c\:3042\:3063\:3066\:3082\:5f93\:308f\:306a\:3044\:3002", "- \:30a6\:30a7\:30d6\:306e\:691c\:7d22\:306f\:3057\:306a\:3044\:3002", "- \:300c\:7a2e\:300d\:306f\:3001\:5229\:7528\:8005\:304c\:624b\:524d\:306b\:958b\:3044\:3066\:3044\:308b\:30ce\:30fc\:30c8\:306e\:3053\:3068\:3067\:3042\:308b\:3002", ""};
$iTKEFence = {"<<<\:8cc7\:6599", ">>>\:8cc7\:6599\:306e\:7d42\:308f\:308a"};
iTKEPromptItem[x_] := With[{of = StringRiffle[DeleteCases[{iTKEKindName[x["Kind"], x["Class"]], If[StringMatchQ[x["Date"], RegularExpression["\\d{4}-\\d{2}-\\d{2}.*"]], StringTake[x["Date"], 10], ""]}, ""], "\:30fb"]},
  {"[" <> ToString[x["N"]] <> "] " <> If[of === "", "", "(" <> of <> ") "] <> If[x["Title"] === "", "(\:984c\:306a\:3057)", x["Title"]], "\:95a2\:4fc2: " <> x["Why"], If[x["Excerpt"] === "", "(\:984c\:3060\:3051)", "\:629c\:7c8b: " <> x["Excerpt"]]}];
iTKEPrompt[question_, front_, cites_List] := StringRiffle[Flatten[{$iTKEPromptHead, If[front === None, {}, "\:624b\:524d\:306e\:30ce\:30fc\:30c8: " <> front], First[$iTKEFence], iTKEPromptItem /@ cites, Last[$iTKEFence],
  "\:8cea\:554f: " <> StringTake[question, UpTo[$iTKEQuestionMax]]}], "\n"];

(* a row of Hits or Linked -> the citation, with the text of the same projection *)
iTKECitation[p_, r_, k_Integer] := Module[{i = p["Ix"][r["Id"]], x, text, pl},
  {text, pl} = If[i <= p["N"], x = SourceVault`TheKGPrivate`iTKGNodeAt[p, i]; {x["Text"], x["PrivacyLevel"]}, x = SourceVault`TheKGPrivate`iTKGEdgeAt[p, i - p["N"], 1.]; {x["Summary"], x["SummaryPL"]}];
  <|"N" -> k, "Id" -> r["Id"], "Kind" -> r["Kind"], "Class" -> r["Class"], "Title" -> iTKEQuoted[r["Title"], 70], "Date" -> If[StringQ[r["Date"]], r["Date"], ""], "Why" -> iTKEQuoted[r["Why"], 80],
    "Excerpt" -> iTKEQuoted[text, 280], "PrivacyLevel" -> Max[r["PrivacyLevel"], pl]|>];
(* the first of a, the first of b, the second of a ... *)
iTKEAlternate[a_List, b_List] := Flatten[Table[{Take[Drop[a, UpTo[k - 1]], UpTo[1]], Take[Drop[b, UpTo[k - 1]], UpTo[1]]}, {k, Max[Length[a], Length[b]]}], 2];

Options[SourceVaultTheKGChatContext] = Join[$iTKECommon, {"MaxChars" -> 6000, "MaxItems" -> 12}];
SourceVaultTheKGChatContext[spec_Association, opts___] := iTKEWithTies[Module[{c = iTKEOpen[SourceVaultTheKGChatContext, {opts}], p, q = Lookup[spec, "Question", None], seeds, session, frontRow, frontId, front, frontPL, words, r, rows, why, dropped, cites, n, top, answer},
  If[! AssociationQ[c] || KeyExistsQ[c, "Status"], Return[c, Module]];
  If[! StringQ[q], Return[iTKEBadArg["Question"], Module]];
  seeds = iTKEItems[Lookup[spec, "Seeds", {}]]; If[seeds === $Failed, Return[iTKEBadArg["Seeds"], Module]];
  If[! (IntegerQ[c["MaxChars"]] && c["MaxChars"] > 0), Return[iTKEBadArg["MaxChars"], Module]];
  If[! (IntegerQ[c["MaxItems"]] && c["MaxItems"] >= 0), Return[iTKEBadArg["MaxItems"], Module]];
  p = c["Proj"]; session = With[{x = Lookup[spec, "SessionLevel", 0.]}, If[iTKENumQ[x], Min[1., N[x]], 0.]];

  (* the front: its title is that of the projection, not that of the window *)
  seeds = KeyDrop[#, "Text"] & /@ Select[seeds, Lookup[#, "Role", None] === "Front" &];
  frontRow = SelectFirst[iTKERow[c, #["Ref"]] & /@ Select[seeds, KeyExistsQ[#, "Ref"] &], # > 0 && iTKELive[c][[#]] === 1 &, 0];
  front = If[frontRow === 0, "", iTKEQuoted[iTKELabel[p, frontRow], 70]]; If[front === "", front = None];
  frontId = If[frontRow === 0, None, p["Ids"][[frontRow]]]; frontPL = If[front === None, 0., iTKERowPL[p, frontRow]];

  (* the rows *)
  words = iTKEAskWords[q]; words = If[words === {}, q, StringRiffle[words, " "]];
  r = If[iTKEQuoted[q, 10] === "", $iTKEEmptyBundle, iTKEBundle[Join[c, Association[$iTKERelatedOptions]], seeds, words]];
  If[! AssociationQ[r], Return[r, Module]];
  why[x_] := Which[x["Layer"] === "S" || KeyExistsQ[x, "CandidateKey"], "Candidate", x["Kind"] === "Session", "Session", x["Id"] === frontId, "Front", True, None];
  dropped = Join[<|"Suggested" -> Length[r["Suggested"]], "Candidate" -> 0, "Session" -> 0, "Front" -> 0, "MaxItems" -> 0, "MaxChars" -> 0|>, KeyDrop[Counts[why /@ Join[r["Linked"], r["Hits"]]], None]];
  rows = DeleteDuplicatesBy[Select[iTKEAlternate[SortBy[r["Linked"], {Boole[! TrueQ[#["Direct"]]] &}], r["Hits"]], why[#] === None &], #["Id"] &];
  dropped["MaxItems"] = Max[0, Length[rows] - c["MaxItems"]]; rows = Take[rows, UpTo[c["MaxItems"]]];
  cites = MapIndexed[iTKECitation[p, #1, First[#2]] &, rows];

  answer[status_, l_List, prompt_, title_, level_] := iTKEExit[<|"Status" -> status, "Route" -> If[c["Tier"] === "l", "Local", "Cloud"], "Tier" -> c["Tier"], "PrivacyLevel" -> level,
    "QueryPrivacyLevel" -> If[c["Tier"] === "l", Max[level, $iTKEQuestionPL], level], "Front" -> title, "Citations" -> l, "Prompt" -> prompt, "Dropped" -> dropped|>, level];
  top[l_] := Max[session, frontPL, If[c["Tier"] === "l", $iTKEQuestionPL, 0.], #["PrivacyLevel"] & /@ l];
  (* the tier c holds nothing of 0.5 or above; should there be something all the same, nothing goes out *)
  If[c["Tier"] =!= "l" && top[cites] >= $iTKECloudBelow, Return[answer["RouteDenied", {}, "", None, top[cites]], Module]];
  n = Length[cites]; While[n > 0 && StringLength[iTKEPrompt[q, front, Take[cites, n]]] > c["MaxChars"], n--];
  dropped["MaxChars"] = Length[cites] - n; cites = Take[cites, n];
  If[cites === {}, answer["Empty", {}, "", front, top[{}]], answer["OK", cites, iTKEPrompt[q, front, cites], front, top[cites]]]]];
SourceVaultTheKGChatContext[___] := iTKEBadArg["spec, options"];

(* ================================================================
   Registration (spec 20): contracts, heads. Only when the store and the privacy layer are loaded
   ================================================================ *)
$iTKEReaders = "SourceVaultTheKG" <> # & /@ {"LexicalRank", "Seeds", "Related", "Search", "Sets", "Where", "Candidates", "ChatContext"};
$iTKEWriters = {"SourceVaultTheKGLexicalBuild", "SourceVaultTheKGCandidateDecide", "SourceVaultTheKGRegisterCandidateGenerator"};
$iTKENoData = {
  {"SourceVaultTheKGWalkMatrix", "Computes a matrix of weights from the projection the caller gave; it reads nothing."},
  {"SourceVaultTheKGPPR", "Arithmetic on the numbers the caller gave; it reads nothing."},
  {"SourceVaultTheKGLift", "Arithmetic on the numbers the caller gave; it reads nothing."},
  {"SourceVaultTheKGDescend", "Compares the masses the caller gave; it reads nothing."},
  {"SourceVaultTheKGLexicalBuild", "Writes the lexical index to the local folder; returns states, counts and hashes to the owner only."},
  {"SourceVaultTheKGRegisterCandidateGenerator", "Keeps the function of a generator in memory, for the owner only; it reads nothing."},
  {"SourceVaultTheKGCandidateDecide", "Writes the relation log through SourceVaultTheKGDecide; returns a state, the Id, the Key and the Ids of the pair the caller gave."}};
$iTKESettings = {"$SourceVaultTheKGTypeWeights", "$SourceVaultTheKGRoleWeights", "$SourceVaultTheKGLexicalInlineMax", "$SourceVaultTheKGKindClass", "$SourceVaultTheKGClassPrior",
  "$SourceVaultTheKGGenericLabels", "$SourceVaultTheKGNonExclusive"};
iTKERegister[] := If[iTKEDef[SourceVault`TheKGPrivate`iTKGRegisterPublic],
  (* code that a model proposed must not put a generator into the table past the function above *)
  If[iTKEDef[NBAccess`NBRegisterApprovalSetSymbols], NBAccess`NBRegisterApprovalSetSymbols[{"$iTKEGenerators", "$iTKEOwnGenerators"}]];
  SourceVault`TheKGPrivate`iTKGRegisterPublic[<|"Module" -> "SourceVault_thekgengine.wl", "Result" -> $iTKEReaders,
    (* where the owner is has the highest level *)
    "Confidential" -> Append[DeleteCases[$iTKEReaders, "SourceVaultTheKGWhere"], {"SourceVaultTheKGWhere", 1.0}],
    "Approval" -> $iTKEWriters, "None" -> $iTKENoData, "Settings" -> $iTKESettings|>], None];
Quiet @ Check[iTKERegister[], Null];

End[];

EndPackage[];
