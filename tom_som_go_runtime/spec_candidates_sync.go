package somruntime

// The specification's open scope in the candidates group
// (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
// :spec-candidates-sync`): the plan that keeps a product's candidates group
// level with the Solution Blueprint's deferred features and the features of
// its stage plan that are not delivered yet. A port of the Dart runtime's
// `spec_candidates_sync.dart`; the conformance tier
// `candidates_sync_cases.json` holds the ports to one outcome.
//
// The sync computes; it writes nothing. The plan (format
// `candidates-sync-plan/1.0`) is applied by the extension through its todo
// writers (`tomAi_syncSpecTodos`).
//
//   - What becomes a candidate: every deferred feature (`DFSCP`), and every
//     feature of the stage plan (`FPE` with a target stage) whose target
//     stage no released `PRM` delivered, that no released `PRM` delivered and
//     that no release in work has in its scope: its delivery record lists the
//     feature with another status than `Not in this release`.
//   - A deferred feature that is a feature of the register (its `feature`
//     names it) is no candidate of its own while the feature is one: the
//     feature's candidate carries the deferred item's text; delivered or in a
//     release in work, it follows the feature. Linked to a feature outside
//     the stage plan, it stays a candidate.
//   - Groups: one group per stage holding its features, one group for all
//     deferred features, both inside the product's candidates group.
//   - One way for the content: a changed feature updates its candidate's
//     title and description. A candidate with `change_item`, or inside a
//     group with one, is taken and never touched.
//   - Removed or delivered: the candidate is cancelled with a note, never
//     deleted.
//   - Blocked: the dependency changes of the product's releases (the `PRM`s'
//     `DEPCH` entries, a withdrawn release's left out) that name a feature in
//     `neededBy.features`, its target stage in `neededBy.stages` or a
//     deferred item in `neededBy.deferred` block its candidate: the entry's
//     generated todos (`generated`) that are still open go into
//     `blocked_by`; an entry that names it but has no generated todo yet is
//     the finding `unfiledDependency`.

import (
	"regexp"
	"sort"
	"strings"
)

// CandidatesSyncPlanFormat is the plan's format id.
const CandidatesSyncPlanFormat = "candidates-sync-plan"

// CandidatesSyncPlanVersion is the plan's format version.
const CandidatesSyncPlanVersion = "1.0"

// CandidatesSyncPlanSchemaID is the `$id` of the plan's JSON Schema (bundled
// with `tomspecs`).
const CandidatesSyncPlanSchemaID = "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/" +
	"candidates-sync-plan/1.0/candidates-sync-plan.schema.json"

// CandidateFlow is the candidate flow every synced candidate runs,
// `candidate@<product>`.
const CandidateFlow = "candidate"

// CandidateFlowAccepted is the candidate flow's status a synced candidate is
// written at.
const CandidateFlowAccepted = "accepted"

// CandidateCategoryFeature is the category of a synced candidate: a planned
// or deferred feature.
const CandidateCategoryFeature = "C"

// CandidateClosedStatuses are the todo statuses at which a candidate is no
// longer the sync's to manage.
func CandidateClosedStatuses() []string { return []string{"cancelled", "completed"} }

const (
	csFeature  = "FPE"
	csStage    = "STAGE"
	csDeferred = "DFSCP"
)

var (
	csListItemSegment = regexp.MustCompile(`-LST-[0-9]+$`)
	csDepEntry        = regexp.MustCompile(`^DEP-[1-9][0-9]*$`)
	csNotIDChar       = regexp.MustCompile(`[^a-z0-9]`)
	csNotLetter       = regexp.MustCompile(`[^a-z]`)
)

// SpecCandidatesSyncPlan is the plan: the groups to make sure of, the
// candidates to create, update, move and cancel, and what the sync could not
// resolve. Every list holds JSON objects in the shape of the schema
// `candidates-sync-plan/1.0`.
type SpecCandidatesSyncPlan struct {
	Quest, Product, Blueprint, IDStem string
	// CandidatesGroup is the product's candidates group (`<quest>/<id>`);
	// nil when it has none yet.
	CandidatesGroup *string
	// Releases are the released releases the sync read, by label.
	Releases                                   []string
	EnsureGroups, Create, Update, Move, Cancel []*YamlMap
	Findings                                   []*YamlMap
}

// IsEmpty reports whether the plan changes nothing: the candidates group is
// level.
func (p *SpecCandidatesSyncPlan) IsEmpty() bool {
	return len(p.EnsureGroups) == 0 && len(p.Create) == 0 && len(p.Update) == 0 && len(p.Move) == 0 &&
		len(p.Cancel) == 0
}

// ToJSON is the plan file's JSON (`candidates-sync-plan/1.0`).
func (p *SpecCandidatesSyncPlan) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("format", CandidatesSyncPlanFormat)
	m.Set("formatVersion", CandidatesSyncPlanVersion)
	m.Set("quest", p.Quest)
	m.Set("product", p.Product)
	m.Set("blueprint", p.Blueprint)
	m.Set("idStem", p.IDStem)
	if p.CandidatesGroup == nil {
		m.Set("candidatesGroup", nil)
	} else {
		m.Set("candidatesGroup", *p.CandidatesGroup)
	}
	m.Set("releases", csStrs(p.Releases))
	m.Set("ensureGroups", csMaps(p.EnsureGroups))
	m.Set("create", csMaps(p.Create))
	m.Set("update", csMaps(p.Update))
	m.Set("move", csMaps(p.Move))
	m.Set("cancel", csMaps(p.Cancel))
	m.Set("findings", csMaps(p.Findings))
	return m
}

// CandidatesSyncIDStem is the id stem of the candidates the sync files for
// product: the product without a leading `tom_` and without other characters
// than letters and digits, then `cand` (`tom_uam` → `uamcand`).
func CandidatesSyncIDStem(product string) string {
	p := strings.TrimPrefix(product, "tom_")
	return csNotIDChar.ReplaceAllString(p, "") + "cand"
}

// CandidatesFileOf is the file synced candidates and their groups are created
// in.
func CandidatesFileOf(quest string) string { return "candidates." + quest + ".todo.yaml" }

// CandidatesSyncOptions are the options of PlanCandidatesSync.
type CandidatesSyncOptions struct {
	// Quest is the product's quest; every candidate is created there.
	Quest string
	// Product is the product.
	Product string
	// BlueprintSource is the Blueprint as a candidate's `source` names it
	// (`blueprintSource`).
	BlueprintSource string
	// Releases are the product's releases: those with status `released`
	// count for the stages and features they delivered, those in work for
	// their scope, and every one not withdrawn for its dependency changes.
	Releases []*SpecRelease
	// Todos is the snapshot of the quests' todos.
	Todos []SpecDepTodo
}

// PlanCandidatesSync plans the sync of the product's candidates group with
// blueprint.
func PlanCandidatesSync(blueprint *SpecDocument, model *SpecModel, options CandidatesSyncOptions) *SpecCandidatesSyncPlan {
	s := &csSync{doc: blueprint, model: model, quest: options.Quest, product: options.Product,
		bp: options.BlueprintSource, releases: options.Releases, todos: options.Todos,
		file: CandidatesFileOf(options.Quest), stem: CandidatesSyncIDStem(options.Product),
		byRef: map[string]*SpecDepTodo{}, parentOf: map[string]string{}}
	return s.run()
}

type csItem struct {
	kind, id, path, listID string
}

type csWanted struct {
	kind, id, title string
	description     *string
	group           string
	// dependencies are the dependency changes that need it, in the order
	// found.
	dependencies []csNeed
}

// csNeed is a dependency change that needs a candidate: the entry as the
// findings name it (`<product>@<version>#DEP-<n>`) and the todos filed for
// it.
type csNeed struct {
	label string
	todos []string
}

// csMergedNeeds is a followed by the needs of b it does not hold yet (by
// label).
func csMergedNeeds(a, b []csNeed) []csNeed {
	out := []csNeed{}
	for _, lists := range [][]csNeed{a, b} {
		for _, n := range lists {
			seen := false
			for _, o := range out {
				if o.label == n.label {
					seen = true
					break
				}
			}
			if !seen {
				out = append(out, n)
			}
		}
	}
	return out
}

type csManaged struct {
	w    *csWanted
	live *SpecDepTodo
}

type csSync struct {
	doc                                        *SpecDocument
	model                                      *SpecModel
	quest, product, bp, file, stem             string
	releases                                   []*SpecRelease
	todos                                      []SpecDepTodo
	byRef                                      map[string]*SpecDepTodo
	parentOf                                   map[string]string
	ensureGroups, create, update, move, cancel []*YamlMap
	findings                                   []*YamlMap
}

func (s *csSync) source(id string) string { return "tomspecs:" + s.bp + "#" + id }

func csClosed(status *string) bool {
	return status != nil && csContains(CandidateClosedStatuses(), *status)
}

func csIs(status *string, v string) bool { return status != nil && *status == v }

func (s *csSync) run() *SpecCandidatesSyncPlan {
	for i := range s.todos {
		s.byRef[s.todos[i].Ref] = &s.todos[i]
	}
	for i := range s.todos {
		t := &s.todos[i]
		if t.Deleted {
			continue
		}
		for _, member := range t.Members {
			m := csMemberRef(t, member)
			if _, ok := s.parentOf[m]; !ok {
				s.parentOf[m] = t.Ref
			}
		}
	}

	// --- The Blueprint.
	items := s.items()
	var stages, features, deferred []csItem
	stageIDs := map[string]bool{}
	for _, i := range items {
		switch i.kind {
		case csStage:
			stages = append(stages, i)
			stageIDs[i.id] = true
		case csFeature:
			features = append(features, i)
		case csDeferred:
			deferred = append(deferred, i)
		}
	}

	// --- What the released releases delivered.
	used := []string{}
	deliveredStages := map[string]string{}
	deliveredFeatures := map[string]string{}
	putIfAbsent := func(m map[string]string, k, v string) {
		if _, ok := m[k]; !ok {
			m[k] = v
		}
	}
	for _, r := range s.releases {
		if !csIs(r.Release.Status, "released") || !csIs(r.Release.Product, s.product) {
			continue
		}
		label := r.Label()
		used = append(used, label)
		for _, st := range r.DeliveryRecord.StagesDelivered {
			putIfAbsent(deliveredStages, st, label)
		}
		for _, f := range r.DeliveryRecord.FeatureStatus {
			if f.Feature != nil && f.Status != nil && strings.ToLower(*f.Status) == "delivered" {
				putIfAbsent(deliveredFeatures, *f.Feature, label)
			}
		}
		deliveredItems := map[string]bool{}
		for _, i := range r.DeliveryRecord.Items {
			if i.Delivered != nil && *i.Delivered && i.ChangeItem != nil {
				deliveredItems[*i.ChangeItem] = true
			}
		}
		for _, i := range r.ChangeItems {
			if !csIs(i.Status, "delivered") && !deliveredItems[i.ID] {
				continue
			}
			for _, f := range i.Features {
				putIfAbsent(deliveredFeatures, f, label)
			}
		}
	}
	// What a release in work has in its scope: every feature its delivery
	// record lists with another status than `Not in this release`.
	inWorkFeatures := map[string]string{}
	for _, r := range s.releases {
		if !csIs(r.Release.Status, "inWork") || !csIs(r.Release.Product, s.product) {
			continue
		}
		for _, f := range r.DeliveryRecord.FeatureStatus {
			status := ""
			if f.Status != nil {
				status = csNotLetter.ReplaceAllString(strings.ToLower(*f.Status), "")
			}
			if f.Feature != nil && status != "" && status != "notinthisrelease" {
				putIfAbsent(inWorkFeatures, *f.Feature, r.Label())
			}
		}
	}

	// --- The dependency changes of the product's releases, by what they
	// name in `neededBy`.
	needsFeature := map[string][]csNeed{}
	needsStage := map[string][]csNeed{}
	needsDeferred := map[string][]csNeed{}
	for _, r := range s.releases {
		if csIs(r.Release.Status, "withdrawn") || !csIs(r.Release.Product, s.product) {
			continue
		}
		for _, d := range r.DependencyChanges {
			n := csNeed{label: r.Label() + "#" + d.ID, todos: []string{}}
			for _, g := range d.Generated {
				if g.Todo != nil {
					n.todos = append(n.todos, *g.Todo)
				}
			}
			for _, f := range d.NeededByFeatures {
				needsFeature[f] = append(needsFeature[f], n)
			}
			for _, st := range d.NeededByStages {
				needsStage[st] = append(needsStage[st], n)
			}
			for _, x := range d.NeededByDeferred {
				needsDeferred[x] = append(needsDeferred[x], n)
			}
		}
	}

	// --- The candidates the specification asks for, and why the others are
	// not.
	wanted := []*csWanted{}
	notWanted := map[string]string{}
	stageTitles := map[string]string{}
	includedIn := map[string]string{}
	for _, st := range stages {
		stageTitles[st.id] = s.title(st.path, nil, true, st.id)
		for _, f := range SplitReleaseList(s.field(st.path, "includedFeatures")) {
			putIfAbsent(includedIn, f, st.id)
		}
	}
	for _, f := range features {
		target := s.field(f.path, "targetStage")
		if target == nil {
			if v, ok := includedIn[f.id]; ok {
				target = &v
			}
		}
		if target == nil {
			notWanted[f.id] = "it is no longer in the stage plan"
			continue
		}
		stageDelivered, stageOK := deliveredStages[*target]
		featureDelivered, featureOK := deliveredFeatures[f.id]
		if featureOK || stageOK {
			by := stageDelivered
			if featureOK {
				by = featureDelivered
			}
			notWanted[f.id] = "it was delivered by " + by
			continue
		}
		if inWork, ok := inWorkFeatures[f.id]; ok {
			notWanted[f.id] = "it is in the scope of " + inWork + ", in work"
			continue
		}
		if !stageIDs[*target] {
			s.finding("unknownStage", "the target stage "+*target+" names no stage of the stage plan", f.id, "")
		}
		wanted = append(wanted, &csWanted{
			kind:         "feature",
			id:           f.id,
			title:        s.title(f.path, nil, true, f.id),
			description:  s.field(f.path, "featureDescription"),
			group:        "stage/" + *target,
			dependencies: csMergedNeeds(needsFeature[f.id], needsStage[*target]),
		})
	}
	featureIDs := map[string]bool{}
	for _, f := range features {
		featureIDs[f.id] = true
	}
	for _, d := range deferred {
		if delivered, ok := deliveredFeatures[d.id]; ok {
			notWanted[d.id] = "it was delivered by " + delivered
			continue
		}
		text := s.field(d.path, "itemDescription")
		linked := s.field(d.path, "feature")
		if linked != nil && !featureIDs[*linked] {
			s.finding("unknownFeature", "the deferred item names "+*linked+", no feature of the register", d.id, "")
		} else if linked != nil {
			at := -1
			for i, w := range wanted {
				if w.id == *linked {
					at = i
					break
				}
			}
			if at >= 0 {
				// One candidate: the feature's, carrying the deferred item.
				w := wanted[at]
				deferredText := s.deferredDescription(d.path, text)
				parts := []string{}
				if w.description != nil {
					parts = append(parts, *w.description)
				}
				if deferredText != nil {
					parts = append(parts, "Deferred item "+d.id+": "+*deferredText)
				}
				description := strings.Join(parts, "\n\n")
				deps := csMergedNeeds(w.dependencies, needsDeferred[d.id])
				wanted[at] = &csWanted{kind: w.kind, id: w.id, title: w.title, description: &description,
					group: w.group, dependencies: deps}
				notWanted[d.id] = "it is the feature " + *linked + ", whose candidate it is"
				continue
			}
			if why, ok := notWanted[*linked]; ok && !strings.HasPrefix(why, "it is no longer") {
				notWanted[d.id] = "it is the feature " + *linked + ": " + why
				continue
			}
		}
		var firstLine *string
		if text != nil {
			l := strings.TrimSpace(strings.Split(*text, "\n")[0])
			firstLine = &l
		}
		wanted = append(wanted, &csWanted{
			kind:         "deferred",
			id:           d.id,
			title:        s.title(d.path, firstLine, false, d.id),
			description:  s.deferredDescription(d.path, text),
			group:        "deferred",
			dependencies: csMergedNeeds(needsDeferred[d.id], nil),
		})
	}
	deferredListID := ""
	if len(deferred) > 0 {
		deferredListID = deferred[0].listID
	}

	// --- The todos the sync owns: this product's, filed from a Blueprint.
	owned := map[string][]*SpecDepTodo{}
	ownedOrder := []string{}
	for i := range s.todos {
		t := &s.todos[i]
		if t.Deleted || t.Quest() != s.quest || !csIs(t.Product, s.product) {
			continue
		}
		id, ok := csFragmentOf(t.Source)
		if !ok {
			continue
		}
		if _, seen := owned[id]; !seen {
			ownedOrder = append(ownedOrder, id)
		}
		owned[id] = append(owned[id], t)
	}
	for _, id := range ownedOrder {
		l := owned[id]
		sort.SliceStable(l, func(a, b int) bool { return l[a].Ref < l[b].Ref })
	}

	var candidatesGroup *string
	sortedTodos := make([]*SpecDepTodo, len(s.todos))
	for i := range s.todos {
		sortedTodos[i] = &s.todos[i]
	}
	sort.SliceStable(sortedTodos, func(a, b int) bool { return sortedTodos[a].Ref < sortedTodos[b].Ref })
	for _, t := range sortedTodos {
		if t.Deleted || !csIs(t.GroupKind, "candidates") || !csIs(t.Product, s.product) {
			continue
		}
		if csClosed(t.Status) {
			continue
		}
		ref := t.Ref
		candidatesGroup = &ref
		break
	}

	find := func(id string) (*SpecDepTodo, bool) {
		var live *SpecDepTodo
		taken := false
		for _, t := range owned[id] {
			if csIs(t.Status, "cancelled") {
				continue
			}
			if s.isTaken(t) || csIs(t.Status, "completed") {
				taken = true
				continue
			}
			if live == nil {
				live = t
			} else {
				s.finding("duplicateCandidate", t.Ref+" is a second candidate of "+id+" beside "+live.Ref+
					"; only "+live.Ref+" is kept level", id, t.Ref)
			}
		}
		if taken {
			return nil, true
		}
		return live, false
	}

	// --- The groups.
	groupRefs := map[string]string{}
	groupsNeeded := []string{}
	managed := []csManaged{}
	for _, w := range wanted {
		live, taken := find(w.id)
		if taken {
			continue
		}
		managed = append(managed, csManaged{w: w, live: live})
		if !csContains(groupsNeeded, w.group) {
			groupsNeeded = append(groupsNeeded, w.group)
		}
	}
	candidatesKey := "candidates"
	if candidatesGroup != nil {
		candidatesKey = *candidatesGroup
	}
	if candidatesGroup == nil && len(managed) > 0 {
		s.ensureGroups = append(s.ensureGroups, csObj(
			"key", "candidates",
			"kind", "candidates",
			"quest", s.quest,
			"file", s.file,
			"stem", s.stem,
			"title", "Candidates of "+s.product,
			"product", s.product,
		))
	}
	orderedGroups := []string{}
	for _, st := range stages {
		if csContains(groupsNeeded, "stage/"+st.id) {
			orderedGroups = append(orderedGroups, "stage/"+st.id)
		}
	}
	for _, g := range groupsNeeded {
		if strings.HasPrefix(g, "stage/") && !stageIDs[g[6:]] {
			orderedGroups = append(orderedGroups, g)
		}
	}
	if csContains(groupsNeeded, "deferred") {
		orderedGroups = append(orderedGroups, "deferred")
	}
	groupID := func(key string) string {
		if key == "deferred" {
			return deferredListID
		}
		return key[6:]
	}
	for _, key := range orderedGroups {
		isDeferred := key == "deferred"
		id := groupID(key)
		var title, description string
		if isDeferred {
			title = "Deferred features"
			description = "The deferred features of the Solution Blueprint."
		} else {
			name, ok := stageTitles[id]
			if !ok {
				name = id
			}
			title = "Stage " + name
			description = "The open features of stage " + id + " of the Solution Blueprint."
		}
		live, _ := find(id)
		if live != nil {
			groupRefs[key] = live.Ref
			s.updateTodo(live, []csField{
				{"title", title}, {"description", description}, {"source", s.source(id)},
			}, id)
			if !csSameParent(s.parentOf, live.Ref, candidatesGroup) {
				s.moveTodo(live, candidatesKey, id)
			}
			continue
		}
		groupRefs[key] = key
		kind := "stage"
		if isDeferred {
			kind = "deferred"
		}
		s.ensureGroups = append(s.ensureGroups, csObj(
			"key", key,
			"kind", kind,
			"quest", s.quest,
			"file", s.file,
			"stem", s.stem,
			"title", title,
			"description", description,
			"source", s.source(id),
			"product", s.product,
			"group", candidatesKey,
		))
	}

	// --- The candidates.
	for _, mg := range managed {
		w, live := mg.w, mg.live
		blockers := s.blockers(w)
		group := groupRefs[w.group]
		if live == nil {
			c := csObj(
				"key", w.kind+"/"+w.id,
				"kind", w.kind,
				"item", w.id,
				"quest", s.quest,
				"file", s.file,
				"stem", s.stem,
				"title", w.title,
			)
			if w.description != nil {
				c.Set("description", *w.description)
			}
			c.Set("source", s.source(w.id))
			c.Set("product", s.product)
			c.Set("category", CandidateCategoryFeature)
			c.Set("group", group)
			if len(blockers) == 0 {
				c.Set("status", "not-started")
			} else {
				c.Set("status", "blocked")
				c.Set("blocked_by", csStrs(blockers))
			}
			c.Set("processes", []interface{}{csObj("process", CandidateFlow, "owner", s.product,
				"status", CandidateFlowAccepted)})
			s.create = append(s.create, c)
			continue
		}
		var desc interface{}
		if w.description != nil {
			desc = *w.description
		}
		fields := []csField{{"title", w.title}, {"description", desc}, {"source", s.source(w.id)}}
		had := []string{}
		for _, b := range live.BlockedBy {
			had = append(had, s.local(b))
		}
		sort.Strings(had)
		if !csSameList(had, blockers) {
			fields = append(fields, csField{"blocked_by", csStrs(blockers)})
		}
		if len(blockers) > 0 && csIs(live.Status, "not-started") {
			fields = append(fields, csField{"status", "blocked"})
		} else if len(blockers) == 0 && csIs(live.Status, "blocked") {
			fields = append(fields, csField{"status", "not-started"})
		}
		s.updateTodo(live, fields, w.id)
		if !csSameParent(s.parentOf, live.Ref, &group) {
			s.moveTodo(live, group, w.id)
		}
	}

	// --- What the specification no longer asks for.
	wantedIDs := map[string]bool{}
	for _, mg := range managed {
		wantedIDs[mg.w.id] = true
	}
	for _, g := range orderedGroups {
		wantedIDs[groupID(g)] = true
	}
	cancelled := map[string]bool{}
	leftOver := []*SpecDepTodo{}
	for _, id := range ownedOrder {
		if wantedIDs[id] {
			continue
		}
		for _, t := range owned[id] {
			if s.isTaken(t) || csClosed(t.Status) {
				continue
			}
			if csIs(t.Status, "group") {
				leftOver = append(leftOver, t)
				continue
			}
			cancelled[t.Ref] = true
			note := "Cancelled by the candidates sync: it was removed from the specification."
			if why, ok := notWanted[id]; ok {
				note = "Cancelled by the candidates sync: " + why + "."
			}
			s.cancel = append(s.cancel, csObj(
				"todo", t.Ref,
				"quest", s.quest,
				"file", s.fileOf(t),
				"source", csOpt(t.Source),
				"kind", "candidate",
				"item", id,
				"note", note,
			))
		}
	}
	for _, g := range leftOver {
		open := false
		for _, member := range g.Members {
			m := csMemberRef(g, member)
			if cancelled[m] {
				continue
			}
			moved := false
			for _, x := range s.move {
				if x.GetOr("todo") == m {
					moved = true
					break
				}
			}
			if moved {
				continue
			}
			if t := s.byRef[m]; t != nil && !t.Deleted && !csClosed(t.Status) {
				open = true
				break
			}
		}
		if open {
			continue
		}
		id, _ := csFragmentOf(g.Source)
		s.cancel = append(s.cancel, csObj(
			"todo", g.Ref,
			"quest", s.quest,
			"file", s.fileOf(g),
			"source", csOpt(g.Source),
			"kind", "group",
			"item", id,
			"note", "Cancelled by the candidates sync: no open feature of "+id+" is left.",
		))
	}

	byTodo := func(l []*YamlMap) {
		sort.SliceStable(l, func(a, b int) bool {
			return depJSONText(l[a].GetOr("todo")) < depJSONText(l[b].GetOr("todo"))
		})
	}
	byTodo(s.update)
	byTodo(s.move)
	byTodo(s.cancel)
	return &SpecCandidatesSyncPlan{
		Quest: s.quest, Product: s.product, Blueprint: s.bp, IDStem: s.stem,
		CandidatesGroup: candidatesGroup, Releases: used,
		EnsureGroups: csNonNil(s.ensureGroups), Create: csNonNil(s.create), Update: csNonNil(s.update),
		Move: csNonNil(s.move), Cancel: csNonNil(s.cancel), Findings: csNonNil(s.findings),
	}
}

// items are the feature register, stage plan and deferred list of the
// Blueprint root, in document order.
func (s *csSync) items() []csItem {
	refl := NewSpecReflection(s.model)
	out := []csItem{}
	lists := s.doc.ListPaths()
	sort.Strings(lists)
	for _, listPath := range lists {
		// The Blueprint's own lists; a file holding another root too (a
		// detail document's copy) never doubles a feature.
		if !strings.HasPrefix(listPath, SpecReleaseBlueprintRootSectionID+"/") {
			continue
		}
		listID := listPath[strings.LastIndexByte(listPath, '/')+1:]
		pattern, stem := "", listID
		if res := refl.Resolve(listPath); res != nil && res.Field != nil {
			pattern, stem = res.Field.SectionIDPattern, res.Field.Name
		}
		for i, item := range s.doc.ListItems(listPath) {
			res := refl.Resolve(item)
			if res == nil || res.TargetClass == nil {
				continue
			}
			kind := res.TargetClass.SectionID
			if kind != csFeature && kind != csStage && kind != csDeferred {
				continue
			}
			stored, has := s.doc.ItemSectionID(item)
			id := EffectiveListItemSectionID(stored, has, pattern, i+1, stem)
			out = append(out, csItem{kind: kind, id: id, path: item, listID: listID})
		}
	}
	return out
}

// field is the first non-empty value of the form field name in a form of the
// item.
func (s *csSync) field(item, name string) *string {
	forms := []string{}
	for _, f := range s.doc.FormPaths() {
		if !strings.HasPrefix(f, item+"/") {
			continue
		}
		nested := false
		for _, seg := range strings.Split(f[len(item)+1:], "/") {
			if csListItemSegment.MatchString(seg) {
				nested = true
				break
			}
		}
		if !nested {
			forms = append(forms, f)
		}
	}
	sort.Strings(forms)
	for _, f := range forms {
		if v, ok := s.doc.FormField(f, name); ok {
			if v = strings.TrimSpace(v); v != "" {
				return &v
			}
		}
	}
	return nil
}

// title is the item's stored headline, else fallback, else (useName) its
// `name` field, else id.
func (s *csSync) title(path string, fallback *string, useName bool, id string) string {
	if h, ok := s.doc.Headline(path); ok {
		return h
	}
	if fallback != nil {
		return *fallback
	}
	if useName {
		if v := s.field(path, "name"); v != nil {
			return *v
		}
	}
	return id
}

func (s *csSync) deferredDescription(path string, text *string) *string {
	lines := []string{}
	if text != nil {
		lines = append(lines, *text)
	}
	if phase := s.field(path, "targetPhase"); phase != nil {
		lines = append(lines, "Target phase: "+*phase)
	}
	if reason := s.field(path, "deferralReason"); reason != nil {
		lines = append(lines, "Deferral reason: "+*reason)
	}
	if len(lines) == 0 {
		return nil
	}
	out := strings.Join(lines, "\n\n")
	return &out
}

// blockers are the open generated todos of the dependency changes that need
// w, as `blocked_by` names them; an entry no todo was filed for yet is a
// finding. A generated todo the snapshot does not hold blocks nothing (the
// dependency check reports it).
func (s *csSync) blockers(w *csWanted) []string {
	out := map[string]bool{}
	for _, dep := range w.dependencies {
		if len(dep.todos) == 0 {
			s.finding("unfiledDependency", "the dependency change "+dep.label+" has no generated todo yet", w.id, "")
			continue
		}
		for _, ref := range dep.todos {
			t := s.byRef[ref]
			if t == nil || t.Deleted || csClosed(t.Status) {
				continue
			}
			out[s.local(t.Ref)] = true
		}
	}
	list := make([]string, 0, len(out))
	for k := range out {
		list = append(list, k)
	}
	sort.Strings(list)
	return list
}

func (s *csSync) local(ref string) string {
	return strings.TrimPrefix(ref, s.quest+"/")
}

func (s *csSync) isTaken(t *SpecDepTodo) bool {
	seen := map[string]bool{}
	at := t
	for at != nil && !seen[at.Ref] {
		seen[at.Ref] = true
		if at.ChangeItem != nil {
			return true
		}
		parent, ok := s.parentOf[at.Ref]
		if !ok {
			return false
		}
		at = s.byRef[parent]
	}
	return false
}

func csFragmentOf(source *string) (string, bool) {
	if source == nil || !strings.HasPrefix(*source, "tomspecs:") {
		return "", false
	}
	hash := strings.LastIndexByte(*source, '#')
	if hash < 0 {
		return "", false
	}
	id := (*source)[hash+1:]
	if id == "" || csDepEntry.MatchString(id) {
		return "", false
	}
	return id, true
}

// csField is a field an update wants: its key and value; the value a string,
// nil or a JSON list.
type csField struct {
	key   string
	value interface{}
}

func (s *csSync) fileOf(t *SpecDepTodo) string {
	if t.File != nil {
		return *t.File
	}
	return s.file
}

func (s *csSync) updateTodo(t *SpecDepTodo, wanted []csField, id string) {
	changed := NewYamlMap()
	for _, f := range wanted {
		var had *string
		switch f.key {
		case "title":
			had = t.Title
		case "description":
			had = t.Description
		case "source":
			had = t.Source
		case "status":
			had = t.Status
		}
		if f.key == "blocked_by" || f.key == "status" || !csSameValue(had, f.value) {
			changed.Set(f.key, f.value)
		}
	}
	if changed.Len() == 0 {
		return
	}
	s.update = append(s.update, csObj(
		"todo", t.Ref,
		"quest", s.quest,
		"file", s.fileOf(t),
		"source", s.source(id),
		"item", id,
		"fields", changed,
	))
}

func (s *csSync) moveTodo(t *SpecDepTodo, to, id string) {
	var from interface{}
	if p, ok := s.parentOf[t.Ref]; ok {
		from = p
	}
	s.move = append(s.move, csObj(
		"todo", t.Ref,
		"quest", s.quest,
		"file", s.fileOf(t),
		"source", s.source(id),
		"item", id,
		"from", from,
		"to", to,
	))
}

func (s *csSync) finding(code, detail, item, todo string) {
	f := csObj("code", code)
	if item != "" {
		f.Set("item", item)
	}
	if todo != "" {
		f.Set("todo", todo)
	}
	f.Set("detail", detail)
	text := SpecJSONEncode(f)
	for _, x := range s.findings {
		if SpecJSONEncode(x) == text {
			return
		}
	}
	s.findings = append(s.findings, f)
}

// csMemberRef is a member m of the group g as `<quest>/<id>`: a todo file
// names a member of the group's own quest by its id alone.
func csMemberRef(g *SpecDepTodo, m string) string {
	if strings.Contains(m, "/") {
		return m
	}
	return g.Quest() + "/" + m
}

func csSameParent(parentOf map[string]string, ref string, want *string) bool {
	p, ok := parentOf[ref]
	if !ok {
		return want == nil
	}
	return want != nil && *want == p
}

func csSameValue(had *string, value interface{}) bool {
	switch v := value.(type) {
	case nil:
		return had == nil
	case string:
		return had != nil && *had == v
	}
	return false
}

func csSameList(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func csContains(l []string, s string) bool {
	for _, x := range l {
		if x == s {
			return true
		}
	}
	return false
}

func csOpt(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

func csObj(kv ...interface{}) *YamlMap {
	m := NewYamlMap()
	for i := 0; i+1 < len(kv); i += 2 {
		m.Set(kv[i].(string), kv[i+1])
	}
	return m
}

func csStrs(l []string) []interface{} {
	out := make([]interface{}, len(l))
	for i, s := range l {
		out[i] = s
	}
	return out
}

func csMaps(l []*YamlMap) []interface{} {
	out := make([]interface{}, len(l))
	for i, m := range l {
		out[i] = m
	}
	return out
}

func csNonNil(l []*YamlMap) []*YamlMap {
	if l == nil {
		return []*YamlMap{}
	}
	return l
}
