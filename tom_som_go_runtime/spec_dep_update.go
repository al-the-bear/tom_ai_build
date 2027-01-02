package somruntime

// spec_dep_update.go — the dependency update (`tom_specs_release_cycles.md`
// §RCY-DEP-UPD; `tomspecs :spec-dep-update`): what is to be filed for the
// release document `PRM`'s dependency changes, the back-sync of the todos
// already filed, the double check, the planning state written into the
// entries, and the proposals for a person. A port of the Dart runtime's
// `spec_dep_update.dart`; the conformance tier `dep_update_cases.json` holds
// the two to one outcome.
//
// The update computes; it writes nothing but the `PRM`'s dependency changes,
// and those only through SpecDepUpdateResult.WriteTo. The todo side is a plan
// (SpecDepUpdatePlan, format `dependency-update-plan/1.0`) the extension
// applies through its todo writers, and its record of what it created comes
// back through ApplyDependencyUpdate.
//
// Like CheckDependencies it reads no file: the todos are a SpecDepTodo
// snapshot, the interface extracts and the provider releases' statuses are
// given by the caller, so it runs alike in every runtime.

import (
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// SpecDepUpdatePlanFormat is the plan's format id.
const SpecDepUpdatePlanFormat = "dependency-update-plan"

// SpecDepUpdatePlanVersion is the plan's format version.
const SpecDepUpdatePlanVersion = "1.0"

// SpecDepUpdatePlanSchemaID is the `$id` of the plan's JSON Schema (bundled
// with `tomspecs`).
const SpecDepUpdatePlanSchemaID = "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/" +
	"dependency-update-plan/1.0/dependency-update-plan.schema.json"

// SpecDepUpdateAppliedFormat is the format id of the extension's record of
// what it created.
const SpecDepUpdateAppliedFormat = "dependency-update-applied"

// SpecDepTrackingFlow is the owner's tracking flow, `tracking@<owner quest>`,
// on every filed todo.
const SpecDepTrackingFlow = "tracking"

// SpecDepUpdateOnEvent are the events every filed todo raises the dependency
// update on (a fresh copy each call).
func SpecDepUpdateOnEvent() []interface{} {
	out := []interface{}{}
	for _, when := range []string{"status", "flow", "member_added"} {
		m := NewYamlMap()
		m.Set("when", when)
		m.Set("action", "dependency_update")
		out = append(out, m)
	}
	return out
}

// SpecDepChangesMediaType is the media type of the release document's
// dependency changes (`DEPCH`).
const SpecDepChangesMediaType = "application/vnd.tom.tomspecs.dependency-changes+yaml"

// SpecDepPlanningPlaces are the places of a dependency change entry the
// dependency update writes on its own (planning state, dependency change
// 1.2), as JSON Pointers into the entry. A change confined to them is a
// planning write, never a change of the specification (SpecPlanningWrites).
func SpecDepPlanningPlaces() []string {
	return []string{
		"/spec/generated",
		"/spec/state",
		"/spec/plannedAvailability",
		"/spec/providerRelease",
		"/spec/providerReleaseStatus",
	}
}

// SpecPlanningWrites is the planning writes among changes, the changes of an
// embedded value of the content def (DiffEmbeddedValues): by index, the
// changes of every entry of the dependency changes (media type
// SpecDepChangesMediaType) whose changes are all at or below a
// SpecDepPlanningPlaces place — the entry's other fields unchanged. An entry
// added or removed whole, or one with any other change, contributes none.
// Empty for any other value.
func SpecPlanningWrites(def *SpecEmbeddedContent, changes []SpecEmbeddedChange) map[int]bool {
	out := map[int]bool{}
	if def == nil || def.MediaType != SpecDepChangesMediaType {
		return out
	}
	places := SpecDepPlanningPlaces()
	atPlace := func(pointer string) bool {
		for _, p := range places {
			if pointer == p || strings.HasPrefix(pointer, p+"/") {
				return true
			}
		}
		return false
	}
	byEntry := map[string][]int{}
	mixed := map[string]bool{}
	for i, c := range changes {
		if c.Key == nil {
			continue
		}
		byEntry[*c.Key] = append(byEntry[*c.Key], i)
		if !atPlace(c.Pointer) {
			mixed[*c.Key] = true
		}
	}
	for k, idx := range byEntry {
		if mixed[k] {
			continue
		}
		for _, i := range idx {
			out[i] = true
		}
	}
	return out
}

// SpecDepEntryStates are the entry states (`spec.state`, dependency change
// 1.2), in the order the update derives them.
func SpecDepEntryStates() []string {
	return []string{"to-file", "filed", "accepted", "agreed", "in-work", "available", "refused", "withdrawn"}
}

// SpecDepAgreedStates are the entry states at which the interface is agreed:
// a feature needing only such entries is takeable.
func SpecDepAgreedStates() []string { return []string{"agreed", "in-work", "available"} }

// SpecDepTrackingStatusOfState is the tracking flow's status for an entry
// state (`tracking.flow.yaml`: filed, accepted, in-work, delivered, refused,
// withdrawn). `to-file` has none: nothing is filed to track.
func SpecDepTrackingStatusOfState() map[string]string {
	return map[string]string{
		"filed":     "filed",
		"accepted":  "accepted",
		"agreed":    "accepted",
		"in-work":   "in-work",
		"available": "delivered",
		"refused":   "refused",
		"withdrawn": "withdrawn",
	}
}

// DepGroupTrackingStatus is the tracking flow of a group shared by several
// entries, from the tracking statuses of the entries its members serve:
// `withdrawn` when every entry is, `refused` when every one left is refused,
// `delivered` when every one left has ended, `in-work` while one is in work
// or delivered, `accepted` when one is accepted, else `filed`; ok false for
// none (left alone).
func DepGroupTrackingStatus(statuses []string) (status string, ok bool) {
	if len(statuses) == 0 {
		return "", false
	}
	open := []string{}
	for _, s := range statuses {
		if s != "withdrawn" {
			open = append(open, s)
		}
	}
	if len(open) == 0 {
		return "withdrawn", true
	}
	every := func(f func(string) bool) bool {
		for _, s := range open {
			if !f(s) {
				return false
			}
		}
		return true
	}
	if every(func(s string) bool { return s == "refused" }) {
		return "refused", true
	}
	if every(func(s string) bool { return s == "delivered" || s == "refused" }) {
		return "delivered", true
	}
	for _, s := range open {
		if s == "in-work" || s == "delivered" {
			return "in-work", true
		}
	}
	if relContains(open, "accepted") {
		return "accepted", true
	}
	return "filed", true
}

// SpecDepRefusedFlowStatuses are the flow statuses that refuse a filed todo.
func SpecDepRefusedFlowStatuses() []string { return []string{"refused", "rejected"} }

// SpecDepNegotiationOutcomes are the negotiation's end statuses whose
// interface is a proposal.
func SpecDepNegotiationOutcomes() []string { return []string{"agreed", "modified"} }

// SpecDepProposalKind is the kind of a proposal for a person.
type SpecDepProposalKind string

const (
	// SpecDepProposalInterfaceChanged: the provider edited the body
	// (`depBodyDrift` theirs, both or unknown): its interface is proposed for
	// our integration specification.
	SpecDepProposalInterfaceChanged SpecDepProposalKind = "interfaceChanged"
	// SpecDepProposalNegotiationOutcome: a negotiation ended `agreed` or
	// `modified` with an interface that differs from ours: the agreed
	// interface is proposed as ours.
	SpecDepProposalNegotiationOutcome SpecDepProposalKind = "negotiationOutcome"
	// SpecDepProposalBodyRefresh: our interface section changed since the
	// body was filed (`depBodyDrift` ours): the refreshed body is proposed to
	// the provider.
	SpecDepProposalBodyRefresh SpecDepProposalKind = "bodyRefresh"
	// SpecDepProposalMemberAdded: the provider added a member to a filed
	// group (`depAddedTodo`).
	SpecDepProposalMemberAdded SpecDepProposalKind = "memberAdded"
	// SpecDepProposalTodoDeleted: a filed todo was deleted (`depRefDeleted`):
	// refile it, or mark the entry refused.
	SpecDepProposalTodoDeleted SpecDepProposalKind = "todoDeleted"
)

// SpecDepProposalKinds is every SpecDepProposalKind, in declaration order.
func SpecDepProposalKinds() []SpecDepProposalKind {
	return []SpecDepProposalKind{SpecDepProposalInterfaceChanged, SpecDepProposalNegotiationOutcome,
		SpecDepProposalBodyRefresh, SpecDepProposalMemberAdded, SpecDepProposalTodoDeleted}
}

// SpecDepUpdateRefusal is the update refused, nothing written: the `PRM`'s
// dependency changes do not read (`embeddedParse`, `embeddedMissing`) or are
// no list (`embeddedSchema`), or the applied record does not fit the plan
// (`appliedInvalid`).
type SpecDepUpdateRefusal struct {
	// Code is the refusal's code.
	Code string
	// Message is prose for the reader.
	Message string
}

// Error implements the error interface.
func (r *SpecDepUpdateRefusal) Error() string {
	return "SpecDepUpdateRefusal(" + r.Code + "): " + r.Message
}

// SpecDepUpdatePlan is the plan: what the extension applies on the todo side,
// what the update derived, and what it wrote into the `PRM`. Every list holds
// JSON maps in the shape of the schema `dependency-update-plan/1.0`.
type SpecDepUpdatePlan struct {
	// Release (`<product>@<version>`), Prm (the `PRM` as a `source` names
	// it), OwnerQuest and IDStem (the id stem of the todos it files).
	Release, Prm, OwnerQuest, IDStem string
	// Create, Update, Place, Proposals and Messages: todos to create, fields
	// to set on existing todos, reference todos to place in other quests,
	// proposals for a person, and messages to other quests' quest masters.
	Create, Update, Place, Proposals, Messages []*YamlMap
	// Derived is the takeable features and ready stages, never written.
	Derived *YamlMap
	// PrmWrites is what this run wrote into the `PRM` (`entry`, `field`,
	// `old`, `new`).
	PrmWrites []*YamlMap
	// Check is the double check after the writes.
	Check *SpecDepCheckResult
}

func depMaps(l []*YamlMap) []interface{} {
	out := make([]interface{}, len(l))
	for i, m := range l {
		out[i] = m
	}
	return out
}

// ToJSON is the plan file's JSON (`dependency-update-plan/1.0`).
func (p *SpecDepUpdatePlan) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("format", SpecDepUpdatePlanFormat)
	m.Set("formatVersion", SpecDepUpdatePlanVersion)
	m.Set("release", p.Release)
	m.Set("prm", p.Prm)
	m.Set("ownerQuest", p.OwnerQuest)
	m.Set("idStem", p.IDStem)
	m.Set("create", depMaps(p.Create))
	m.Set("update", depMaps(p.Update))
	m.Set("place", depMaps(p.Place))
	m.Set("proposals", depMaps(p.Proposals))
	m.Set("messages", depMaps(p.Messages))
	m.Set("derived", p.Derived)
	m.Set("prmWrites", depMaps(p.PrmWrites))
	m.Set("check", p.Check.ToJSON())
	return m
}

// SpecDepUpdateResult is what PlanDependencyUpdate and ApplyDependencyUpdate
// answer: the plan and the dependency changes as they are to be written.
type SpecDepUpdateResult struct {
	// Plan is the plan.
	Plan *SpecDepUpdatePlan
	// Entries is the `DEPCH` value to write: every entry, the planning state
	// brought in.
	Entries []interface{}
	// Path is the path of the dependency changes' embedded member.
	Path string
}

// ChangesPrm reports whether the run changes the `PRM`.
func (r *SpecDepUpdateResult) ChangesPrm() bool { return len(r.Plan.PrmWrites) > 0 }

// WriteTo writes Entries into prm (the release's `PRM`) with SetEmbedded:
// canonical YAML, no change marks. Nothing is written when nothing changed.
// schemas nil: the bundled copies.
func (r *SpecDepUpdateResult) WriteTo(prm *SpecDocument, model *SpecModel, schemas *SpecSchemaResolver) error {
	if !r.ChangesPrm() {
		return nil
	}
	return prm.SetEmbedded(r.Path, r.Entries, model, schemas)
}

var (
	depStemNonWord  = regexp.MustCompile(`[^a-z0-9]`)
	depStemNonDigit = regexp.MustCompile(`[^0-9]`)
	depPhaseDigit   = regexp.MustCompile(`[1-9]`)
	depFullDate     = regexp.MustCompile(`^[0-9]{4}-[0-9]{2}-[0-9]{2}$`)
	depStageItem    = regexp.MustCompile(`/STAGE-STAG-LST-([0-9]+)(/|$)`)
)

// DepUpdateIDStem is the id stem of the todos the update files for release:
// the product without a leading `tom_` and without underscores, `dep`, and
// the version's digits (`tom_uam@1.1.0` → `uamdep110`).
func DepUpdateIDStem(release *SpecRelease) string {
	product := depOr(release.Release.Product, "product")
	product = strings.TrimPrefix(product, "tom_")
	product = depStemNonWord.ReplaceAllString(product, "")
	digits := depStemNonDigit.ReplaceAllString(depOr(release.Release.Version, ""), "")
	return product + "dep" + digits
}

// SpecDepUpdateOptions are the options of PlanDependencyUpdate and
// ApplyDependencyUpdate.
type SpecDepUpdateOptions struct {
	// Todos is the todo snapshot.
	Todos []SpecDepTodo
	// OwnerQuest is the owning product's quest; every todo is created there.
	OwnerQuest string
	// PrmSource is the `PRM` as a `source` names it
	// (`<product-folder>/releases/<version>/<file>`); its last segment is the
	// check's PrmFile.
	PrmSource string
	// InterfaceBodies is the current interface extract of each entry
	// (`DEP-<n>` → fragment text, SpecDepFragmentMediaType), the body of
	// what is filed and the `ours` side of a proposal.
	InterfaceBodies map[string]string
	// ProviderReleases is the status (`ReleaseStatus`) of a TomSpecs
	// provider's release in its `PRM`, by `<product>@<version>`.
	ProviderReleases map[string]string
	// PhaseDates is the date of our phases (`phase4` → `YYYY-MM-DD`) a filed
	// todo's `due` is taken from (`byContract`, `byImplementation`); a phase
	// without a date files no `due`.
	PhaseDates map[string]string
	// The check's options as CheckDependencies takes them.
	Unreadable     []string
	OtherReleases  []*SpecRelease
	ExcusedEntries map[string]bool
	Gate           *string
	IntegrationAt  map[string]*SpecDocument
}

// PlanDependencyUpdate plans the dependency update of release against
// options.Todos (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD).
// A *SpecDepUpdateRefusal when the dependency changes do not read.
func PlanDependencyUpdate(release *SpecRelease, options SpecDepUpdateOptions) (*SpecDepUpdateResult, error) {
	if err := depRefuseUnreadable(release); err != nil {
		return nil, err
	}
	u := newDepUpdate(release, options, nil)
	entries := u.backSync()
	u.fileTodos()
	return u.finish(entries, options), nil
}

// ApplyDependencyUpdate writes the extension's record of what it created
// (applied, format `dependency-update-applied`: `created`, each `{key,
// entry, todo, flow?, flowStatus?, status?}`) into the entries' `generated`,
// then back-syncs and re-checks as PlanDependencyUpdate does; the plan's
// `create` and `place` are then empty for what was applied.
//
// A *SpecDepUpdateRefusal: `appliedInvalid` for a record of another format
// or naming an entry the `PRM` lacks, and what PlanDependencyUpdate refuses.
func ApplyDependencyUpdate(release *SpecRelease, applied *YamlMap,
	options SpecDepUpdateOptions) (*SpecDepUpdateResult, error) {
	if err := depRefuseUnreadable(release); err != nil {
		return nil, err
	}
	if applied == nil || applied.GetOr("format") != SpecDepUpdateAppliedFormat {
		return nil, &SpecDepUpdateRefusal{"appliedInvalid",
			"the applied record is no " + SpecDepUpdateAppliedFormat + " record"}
	}
	ids := map[string]bool{}
	for _, d := range release.DependencyChanges {
		ids[d.ID] = true
	}
	byEntry := map[string][]*YamlMap{}
	created, _ := applied.GetOr("created").([]interface{})
	for _, x := range created {
		c, _ := x.(*YamlMap)
		var entry, todo string
		okEntry, okTodo := false, false
		if c != nil {
			entry, okEntry = c.GetOr("entry").(string)
			todo, okTodo = c.GetOr("todo").(string)
		}
		if !okEntry || !okTodo {
			return nil, &SpecDepUpdateRefusal{"appliedInvalid", "every created todo names its entry and its todo"}
		}
		if !ids[entry] {
			return nil, &SpecDepUpdateRefusal{"appliedInvalid",
				"the applied record names " + entry + ", which the PRM does not have"}
		}
		m := NewYamlMap()
		m.Set("todo", todo)
		for _, k := range []string{"flow", "flowStatus", "status"} {
			if v := c.GetOr(k); v != nil {
				m.Set(k, v)
			}
		}
		byEntry[entry] = append(byEntry[entry], m)
	}
	u := newDepUpdate(release, options, byEntry)
	entries := u.backSync()
	u.fileTodos()
	return u.finish(entries, options), nil
}

func depRefuseUnreadable(release *SpecRelease) error {
	if release.DependencyChangesError != nil {
		return &SpecDepUpdateRefusal{*release.DependencyChangesError,
			"the dependency changes (" + release.DependencyChangesPath + ") do not read as YAML; nothing is " +
				"written until a person repairs the block"}
	}
	// A block that reads, but as no list, holds no entry the update could
	// rewrite without losing what a person wrote there.
	path := release.DependencyChangesPath
	text, ok := release.Prm().Content(path)
	if !ok || strings.TrimSpace(text) == "" {
		return nil
	}
	if v, _, err := release.Prm().Embedded(path); err == nil {
		if _, isList := v.([]interface{}); isList {
			return nil
		}
	}
	return &SpecDepUpdateRefusal{"embeddedSchema",
		"the dependency changes (" + path + ") are no list of entries; nothing is written until a person " +
			"repairs the block"}
}

// depUpdatePhaseNumber is the phase number in `phase4`, `beforePhase4`;
// `beforeRelease` is 9.
func depUpdatePhaseNumber(v *string) (int, bool) {
	if v == nil {
		return 0, false
	}
	if *v == "beforeRelease" {
		return 9, true
	}
	m := depPhaseDigit.FindString(*v)
	if m == "" {
		return 0, false
	}
	n, _ := strconv.Atoi(m)
	return n, true
}

func depUpdatePhaseOr(v *string, fallback int) int {
	if n, ok := depUpdatePhaseNumber(v); ok {
		return n
	}
	return fallback
}

// depStrings is an insertion-ordered map of string lists.
type depStrings struct {
	keys []string
	m    map[string][]string
}

func newDepStrings() *depStrings { return &depStrings{m: map[string][]string{}} }

// ensure makes key present (an empty list when it is new).
func (o *depStrings) ensure(key string) {
	if _, ok := o.m[key]; !ok {
		o.keys = append(o.keys, key)
		o.m[key] = []string{}
	}
}

// addUnique adds v under key unless it is there.
func (o *depStrings) addUnique(key, v string) {
	o.ensure(key)
	if !relContains(o.m[key], v) {
		o.m[key] = append(o.m[key], v)
	}
}

type depUpdate struct {
	r                        *SpecRelease
	ownerQuest, prmSource    string
	bodies, providerReleases map[string]string
	phaseDates               map[string]string
	applied                  map[string][]*YamlMap
	byRef                    map[string]*SpecDepTodo
	refOrder                 []string
	stem                     string
	create, update, place    []*YamlMap
	messages, writes         []*YamlMap
	states                   map[string]string
	generated                map[string][]*YamlMap
	generatedOrder           []string
	placeIn                  map[string][]string
	placeOut                 map[string]map[string]bool
	groupsListed             map[string]string
	groupsOrder              []string
	trackingStatusOfState    map[string]string
}

func newDepUpdate(r *SpecRelease, o SpecDepUpdateOptions, applied map[string][]*YamlMap) *depUpdate {
	u := &depUpdate{r: r, ownerQuest: o.OwnerQuest, prmSource: o.PrmSource, bodies: o.InterfaceBodies,
		providerReleases: o.ProviderReleases, phaseDates: o.PhaseDates, applied: applied,
		byRef: map[string]*SpecDepTodo{}, states: map[string]string{}, generated: map[string][]*YamlMap{},
		placeIn: map[string][]string{}, placeOut: map[string]map[string]bool{}, groupsListed: map[string]string{},
		trackingStatusOfState: SpecDepTrackingStatusOfState()}
	if u.bodies == nil {
		u.bodies = map[string]string{}
	}
	if u.providerReleases == nil {
		u.providerReleases = map[string]string{}
	}
	if u.phaseDates == nil {
		u.phaseDates = map[string]string{}
	}
	if u.applied == nil {
		u.applied = map[string][]*YamlMap{}
	}
	for i := range o.Todos {
		t := &o.Todos[i]
		had, ok := u.byRef[t.Ref]
		if !ok {
			u.refOrder = append(u.refOrder, t.Ref)
		}
		if !ok || (had.Deleted && !t.Deleted) {
			u.byRef[t.Ref] = t
		}
	}
	u.stem = DepUpdateIDStem(r)
	return u
}

func (u *depUpdate) prmFile() string {
	parts := strings.Split(u.prmSource, "/")
	return parts[len(parts)-1]
}

func (u *depUpdate) ownerFile() string { return "todos." + u.ownerQuest + ".todo.yaml" }

func (u *depUpdate) sourceOf(d SpecDependencyChange) string {
	return "tomspecs:" + u.prmSource + "#" + d.ID
}

func (u *depUpdate) providerOf(d SpecDependencyChange) *SpecProvider {
	for i := range u.r.Providers {
		if d.Provider != nil && u.r.Providers[i].ID == *d.Provider {
			return &u.r.Providers[i]
		}
	}
	return nil
}

// ref is the todo of a `todo` value as Dart's `'$v'` names it.
func (u *depUpdate) ref(v interface{}) *SpecDepTodo { return u.byRef[depJSONText(v)] }

// --- Back-sync ----------------------------------------------------------------

// backSync is the entries with the planning state brought in, in their order.
func (u *depUpdate) backSync() []interface{} {
	u.placeTodos()
	out := []interface{}{}
	for _, d := range u.r.DependencyChanges {
		entry := depCopyMap(d.Entry)
		var spec *YamlMap
		if m, ok := entry.GetOr("spec").(*YamlMap); ok && m != nil {
			spec = depCopyMap(m)
		} else {
			spec = NewYamlMap()
		}
		entry.Set("spec", spec)

		gone := u.placeOut[d.ID]
		items := []*YamlMap{}
		for _, g := range d.Generated {
			if g.Todo != nil && gone[*g.Todo] {
				continue
			}
			items = append(items, depItem(g))
		}
		hasTodo := func(v interface{}) bool {
			for _, i := range items {
				if depSame(i.GetOr("todo"), v) {
					return true
				}
			}
			return false
		}
		for _, a := range u.applied[d.ID] {
			if hasTodo(a.GetOr("todo")) {
				continue
			}
			items = append(items, depCopyMap(a))
		}
		for _, ref := range u.placeIn[d.ID] {
			if hasTodo(ref) {
				continue
			}
			m := NewYamlMap()
			m.Set("todo", ref)
			items = append(items, m)
		}
		// Each item as its todo holds it now; a deleted todo keeps its item.
		for _, i := range items {
			t := u.ref(i.GetOr("todo"))
			if !depLive(t) {
				continue
			}
			if t.Status != nil {
				i.Set("status", *t.Status)
			}
			if flow, ok := i.GetOr("flow").(string); ok {
				if p := u.process(t, flow); p != nil && p.Status != nil {
					i.Set("flowStatus", *p.Status)
				}
			}
		}
		// The schema's key order: todo, flow, flowStatus, status.
		for n, i := range items {
			m := NewYamlMap()
			for _, k := range []string{"todo", "flow", "flowStatus", "status"} {
				if v := i.GetOr(k); v != nil {
					m.Set(k, v)
				}
			}
			items[n] = m
		}
		if _, ok := u.generated[d.ID]; !ok {
			u.generatedOrder = append(u.generatedOrder, d.ID)
		}
		u.generated[d.ID] = items

		provider := u.providerOf(d)
		work := u.workItems(d, items)
		due := u.plannedAvailability(work)
		var providerRelease, providerStatus *string
		var candidateTodo *SpecDepTodo
		if relIs(d.Form, "candidate") && len(work) > 0 {
			candidateTodo = u.ref(work[0].GetOr("todo"))
		}
		if depLive(candidateTodo) {
			if ci := candidateTodo.ChangeItem; ci != nil {
				if hash := strings.IndexByte(*ci, '#'); hash > 0 {
					providerRelease = depPtr((*ci)[:hash])
					// A release whose PRM was not read keeps the status recorded.
					if s, ok := u.providerReleases[*providerRelease]; ok {
						providerStatus = depPtr(s)
					} else if relEq(providerRelease, d.ProviderRelease) {
						providerStatus = d.ProviderReleaseStatus
					}
				}
			}
		}
		state := u.state(d, items, work, providerStatus)
		u.states[d.ID] = state

		if len(items) == 0 {
			u.set(d, spec, "generated", nil)
		} else {
			u.set(d, spec, "generated", depMaps(items))
		}
		u.set(d, spec, "state", state)
		if due != nil {
			u.set(d, spec, "plannedAvailability", *due)
		} else {
			u.set(d, spec, "plannedAvailability", depVal(d.PlannedAvailability))
		}
		// A deleted candidate keeps what was recorded.
		if depLive(candidateTodo) {
			u.set(d, spec, "providerRelease", depVal(providerRelease))
			u.set(d, spec, "providerReleaseStatus", depVal(providerStatus))
		}
		out = append(out, entry)

		u.trackingUpdates(d, items, state, provider)
	}
	u.groupTracking()
	return out
}

// --- Placing added members ------------------------------------------------------

func depRefIn(quest, id string) string {
	if strings.Contains(id, "/") {
		return id
	}
	return quest + "/" + id
}

func depIsGroup(t *SpecDepTodo, itemStatus *string) bool {
	if t != nil && t.Status != nil {
		return *t.Status == "group"
	}
	return relIs(itemStatus, "group")
}

// entryOfOwnSource is the entry whose todo source is: an entry of this `PRM`,
// else nil.
func (u *depUpdate) entryOfOwnSource(source *string) *string {
	for _, d := range u.r.DependencyChanges {
		if source != nil && *source == u.sourceOf(d) {
			return depPtr(d.ID)
		}
	}
	return nil
}

// attribute is the entry todo t serves, in this order: its `source` (a
// `tomspecs:` source names its entry or, naming another document, leaves it
// alone); the todo whose work filed it (`filed_by.todo`) when that is an
// entry's todo (anchors); the one entry its `blocked_by` / `dependencies`
// name a todo of. nil: it cannot be attributed.
func (u *depUpdate) attribute(t *SpecDepTodo, anchors map[string]string) *string {
	if t.Source != nil && strings.HasPrefix(*t.Source, "tomspecs:") {
		return u.entryOfOwnSource(t.Source)
	}
	if t.FiledByTodo != nil {
		if by, ok := anchors[depRefIn(t.Quest(), *t.FiledByTodo)]; ok {
			return depPtr(by)
		}
	}
	linked := map[string]bool{}
	var one string
	for _, l := range append(append([]string{}, t.BlockedBy...), t.Dependencies...) {
		if e, ok := anchors[depRefIn(t.Quest(), l)]; ok {
			linked[e] = true
			one = e
		}
	}
	if len(linked) == 1 {
		return depPtr(one)
	}
	return nil
}

// placeTodos attributes every todo the entries hold or their groups comprise
// to its own entry (attribute): one listed under another entry moves there, a
// group member no entry lists joins its entry's `generated`. A group is never
// attributed: a group shared by the entries of one provider is no entry's
// todo. What cannot be attributed stays where it is (an unlisted member is a
// `memberAdded` proposal).
func (u *depUpdate) placeTodos() {
	// The filed todos: the entry their source names is theirs.
	anchors := map[string]string{}
	listedIn := map[string]string{}
	candidates := []string{}
	candidate := func(ref string) {
		if !relContains(candidates, ref) {
			candidates = append(candidates, ref)
		}
	}
	for _, d := range u.r.DependencyChanges {
		for _, g := range d.Generated {
			if g.Todo == nil {
				continue
			}
			ref := *g.Todo
			if _, ok := listedIn[ref]; !ok {
				listedIn[ref] = d.ID
			}
			t := u.byRef[ref]
			if !depLive(t) {
				continue
			}
			switch {
			case depIsGroup(t, g.Status):
				if _, ok := u.groupsListed[ref]; !ok {
					u.groupsListed[ref] = d.ID
					u.groupsOrder = append(u.groupsOrder, ref)
				}
				for _, m := range t.Members {
					candidate(depRefIn(t.Quest(), m))
				}
			case t.Source != nil && *t.Source == u.sourceOf(d):
				anchors[ref] = d.ID
			default:
				candidate(ref)
			}
		}
	}
	// Attributed todos anchor the ones filed by or linked to them.
	attributed := map[string]string{}
	for changed := true; changed; {
		changed = false
		for _, ref := range candidates {
			if _, ok := attributed[ref]; ok {
				continue
			}
			if _, ok := anchors[ref]; ok {
				continue
			}
			t := u.byRef[ref]
			if !depLive(t) || depIsGroup(t, nil) {
				continue
			}
			merged := map[string]string{}
			for k, v := range anchors {
				merged[k] = v
			}
			for k, v := range attributed {
				merged[k] = v
			}
			entry := u.attribute(t, merged)
			if entry == nil {
				continue
			}
			attributed[ref] = *entry
			changed = true
		}
	}
	for _, ref := range candidates {
		entry, ok := attributed[ref]
		if !ok {
			continue
		}
		listed, isListed := listedIn[ref]
		if isListed && listed == entry {
			continue
		}
		if isListed {
			if u.placeOut[listed] == nil {
				u.placeOut[listed] = map[string]bool{}
			}
			u.placeOut[listed][ref] = true
		}
		u.placeIn[entry] = append(u.placeIn[entry], ref)
	}
}

// groupTracking is the tracking flow of every group the entries list, derived
// from the entries its members serve (DepGroupTrackingStatus); a group whose
// members serve no entry takes the entry listing it.
func (u *depUpdate) groupTracking() {
	for _, ref := range u.groupsOrder {
		listing := u.groupsListed[ref]
		g := u.byRef[ref]
		members := map[string]bool{}
		for _, m := range g.Members {
			members[depRefIn(g.Quest(), m)] = true
		}
		entries := []string{}
		for _, id := range u.generatedOrder {
			for _, i := range u.generated[id] {
				todo := depJSONText(i.GetOr("todo"))
				if todo != ref && members[todo] {
					entries = append(entries, id)
					break
				}
			}
		}
		if len(entries) == 0 {
			entries = []string{listing}
		}
		statuses := []string{}
		for _, e := range entries {
			state, ok := u.states[e]
			if !ok {
				continue
			}
			if s, ok := u.trackingStatusOfState[state]; ok {
				statuses = append(statuses, s)
			}
		}
		status, ok := DepGroupTrackingStatus(statuses)
		if !ok {
			continue
		}
		if p := u.process(g, SpecDepTrackingFlow+"@"+u.ownerQuest); p != nil && relIs(p.Status, status) {
			continue
		}
		u.update = append(u.update, depObj("entry", listing, "todo", ref, "quest", g.Quest(),
			"file", "todos."+g.Quest()+".todo.yaml",
			"fields", depObj("processes", []interface{}{
				depObj("process", SpecDepTrackingFlow, "owner", u.ownerQuest, "status", status),
			})))
	}
}

func depItem(g SpecGeneratedTodo) *YamlMap {
	m := NewYamlMap()
	if g.Todo != nil {
		m.Set("todo", *g.Todo)
	}
	if g.Flow != nil {
		m.Set("flow", *g.Flow)
	}
	if g.FlowStatus != nil {
		m.Set("flowStatus", *g.FlowStatus)
	}
	if g.Status != nil {
		m.Set("status", *g.Status)
	}
	return m
}

// process is the last process entry of t that runs flow (`<process>` or
// `<process>@<owner>`), or nil.
func (u *depUpdate) process(t *SpecDepTodo, flow string) *SpecDepTodoProcess {
	process := flow
	var owner *string
	if at := strings.IndexByte(flow, '@'); at >= 0 {
		process = flow[:at]
		owner = depPtr(flow[at+1:])
	}
	var found *SpecDepTodoProcess
	for i := range t.Processes {
		p := &t.Processes[i]
		if p.Process == process && (owner == nil || depOr(p.Owner, t.Quest()) == *owner) {
			found = p
		}
	}
	return found
}

// workItems are the items whose todos do the work: every item but a group's
// for a change entry, else the first that is no group (the update writes the
// primary todo first).
func (u *depUpdate) workItems(d SpecDependencyChange, items []*YamlMap) []*YamlMap {
	work := []*YamlMap{}
	for _, i := range items {
		if i.GetOr("status") != "group" {
			work = append(work, i)
		}
	}
	if relIs(d.Form, "change") || len(work) == 0 {
		return work
	}
	return work[:1]
}

// plannedAvailability is the latest `due` of the live work todos, or nil.
func (u *depUpdate) plannedAvailability(work []*YamlMap) *string {
	var latest *string
	for _, i := range work {
		t := u.ref(i.GetOr("todo"))
		if !depLive(t) || t.Due == nil || !depFullDate.MatchString(*t.Due) {
			continue
		}
		if latest == nil || *t.Due > *latest {
			latest = depPtr(*t.Due)
		}
	}
	return latest
}

// state is the entry's state (`tom_specs_release_cycles.md` §RCY-DEP-BAC),
// the first rule that holds:
//
//  1. `withdrawn`: the owner cancelled the entry;
//  2. `to-file`: nothing is filed;
//  3. the recorded state (else `filed`): no work todo is live (deleted: a
//     proposal asks whether to refile or to mark it refused);
//  4. `refused`: a work todo failed or is cancelled, or its flow is
//     `refused` / `rejected`;
//  5. `available`: a candidate's provider release is `released`; for the
//     other forms every work todo is completed;
//  6. `in-work`: a candidate's provider release is `inWork`; for a change or
//     a fork a work todo is in progress or completed;
//  7. `agreed`: a candidate taken into a provider release; for the other
//     forms a flow at `agreed`;
//  8. `accepted`: a work todo's flow at `accepted`;
//  9. `filed`.
func (u *depUpdate) state(d SpecDependencyChange, items, work []*YamlMap, providerStatus *string) string {
	if relIs(d.Status, "cancelled") {
		return "withdrawn"
	}
	if len(items) == 0 {
		return "to-file"
	}
	todos := []*SpecDepTodo{}
	for _, i := range work {
		if t := u.ref(i.GetOr("todo")); depLive(t) {
			todos = append(todos, t)
		}
	}
	if len(todos) == 0 {
		return depOr(d.State, "filed")
	}
	flows := []string{}
	for _, i := range work {
		if v := i.GetOr("flowStatus"); v != nil {
			flows = append(flows, depJSONText(v))
		}
	}
	anyTodo := func(f func(*SpecDepTodo) bool) bool {
		for _, t := range todos {
			if f(t) {
				return true
			}
		}
		return false
	}
	refused := anyTodo(func(t *SpecDepTodo) bool { return relIs(t.Status, "failed") || relIs(t.Status, "cancelled") })
	for _, f := range flows {
		refused = refused || relContains(SpecDepRefusedFlowStatuses(), f)
	}
	if refused {
		return "refused"
	}
	candidate := relIs(d.Form, "candidate")
	if candidate {
		if relIs(providerStatus, "released") {
			return "available"
		}
	} else if !anyTodo(func(t *SpecDepTodo) bool { return !relIs(t.Status, "completed") }) {
		return "available"
	}
	// Only a change or our fork's change is worked in the todo itself; a
	// negotiation or a watch in progress is no work on the interface.
	worked := relIs(d.Form, "change") || relIs(d.Form, "fork")
	if candidate {
		if relIs(providerStatus, "inWork") {
			return "in-work"
		}
	} else if worked && anyTodo(func(t *SpecDepTodo) bool {
		return relIs(t.Status, "in-progress") || relIs(t.Status, "completed")
	}) {
		return "in-work"
	}
	if candidate {
		if providerStatus != nil {
			return "agreed"
		}
	} else if relContains(flows, "agreed") {
		return "agreed"
	}
	if relContains(flows, "accepted") {
		return "accepted"
	}
	return "filed"
}

// set sets key of spec to value (nil removes it) and records the write when
// the value changed.
func (u *depUpdate) set(d SpecDependencyChange, spec *YamlMap, key string, value interface{}) {
	old := spec.GetOr(key)
	if depSame(old, value) {
		return
	}
	if value == nil {
		depRemoveKey(spec, key)
	} else {
		spec.Set(key, value)
	}
	u.writes = append(u.writes, depObj("entry", d.ID, "field", "spec."+key, "old", old, "new", value))
}

// trackingUpdates: the owner's tracking flow follows the entry's state
// (SpecDepTrackingStatusOfState) on every live todo it filed but a group
// (groupTracking derives a group's); a todo whose `source` names an earlier
// `PRM` (the entry moved here), or none when placeTodos placed it here, is
// pointed at this one. Nothing else of a filed todo is set: its title,
// description and body are the provider's to edit.
func (u *depUpdate) trackingUpdates(d SpecDependencyChange, items []*YamlMap, state string, provider *SpecProvider) {
	told := false
	for _, i := range items {
		ref := depJSONText(i.GetOr("todo"))
		t := u.byRef[ref]
		if !depLive(t) || depIsGroup(t, nil) {
			continue
		}
		fields := NewYamlMap()
		tracking := u.process(t, SpecDepTrackingFlow+"@"+u.ownerQuest)
		if status, ok := u.trackingStatusOfState[state]; ok && (tracking == nil || !relIs(tracking.Status, status)) {
			fields.Set("processes", []interface{}{
				depObj("process", SpecDepTrackingFlow, "owner", u.ownerQuest, "status", status),
			})
		}
		source := u.sourceOf(d)
		if !relIs(t.Source, source) &&
			(u.movedHere(t.Source, d) || (t.Source == nil && relContains(u.placeIn[d.ID], ref))) {
			fields.Set("source", source)
		}
		if fields.Len() == 0 {
			continue
		}
		u.update = append(u.update, depObj("entry", d.ID, "todo", ref, "quest", t.Quest(),
			"file", "todos."+t.Quest()+".todo.yaml", "fields", fields))
		if state == "withdrawn" && !told && provider != nil && provider.Quest != nil {
			told = true
			what := depOr(d.Title, "")
			if d.Title == nil {
				what = depOr(d.InterfacePath, "null")
			}
			u.messages = append(u.messages, depObj("entry", d.ID, "to", "questMaster", "quest", *provider.Quest,
				"text", u.r.Label()+" withdrew its dependency change "+d.ID+" ("+what+"); the todos filed for it "+
					"are no longer needed by "+u.r.Label()+"."))
		}
	}
}

// movedHere reports whether source names entry d's id in another release's
// `PRM` of the same product folder: the entry moved to this `PRM`.
func (u *depUpdate) movedHere(source *string, d SpecDependencyChange) bool {
	if source == nil || !strings.HasPrefix(*source, "tomspecs:") {
		return false
	}
	s := *source
	hash := strings.LastIndexByte(s, '#')
	if hash < 0 {
		return false
	}
	file := s[len("tomspecs:"):hash]
	here := strings.Split(u.prmSource, "/releases/")
	there := strings.Split(file, "/releases/")
	return len(here) == 2 && len(there) == 2 && here[0] == there[0] && file != u.prmSource
}

// --- Filing ---------------------------------------------------------------------

// fileTodos is the plan's `create` and `place` for every entry nothing was
// filed for.
func (u *depUpdate) fileTodos() {
	groups := map[string]string{} // provider → group key or ref
	for _, d := range u.r.DependencyChanges {
		if relIs(d.Status, "cancelled") || !relIs(d.Form, "change") || len(u.generated[d.ID]) == 0 {
			continue
		}
		for _, i := range u.generated[d.ID] {
			t := u.ref(i.GetOr("todo"))
			if i.GetOr("status") == "group" && depLive(t) {
				key := depOr(d.Provider, "")
				if _, ok := groups[key]; !ok {
					groups[key] = depJSONText(i.GetOr("todo"))
				}
			}
		}
	}
	for _, d := range u.r.DependencyChanges {
		if relIs(d.Status, "cancelled") || len(u.generated[d.ID]) > 0 {
			continue
		}
		provider := u.providerOf(d)
		switch depOr(d.Form, "") {
		case "candidate":
			u.fileCandidate(d, provider)
		case "change":
			u.fileChange(d, provider, groups)
		case "fork":
			u.fileFork(d, provider)
		case "negotiation":
			u.fileNegotiation(d, provider)
		case "product":
			u.fileProduct(d, provider)
		}
	}
}

func depName(p *SpecProvider) string {
	if p == nil {
		return "the provider"
	}
	if p.Name != nil {
		return *p.Name
	}
	return p.ID
}

// dueOf is the date of phase of this release's phase plan: nil for an entry a
// later release needs, whose phases are that release's.
func (u *depUpdate) dueOf(d SpecDependencyChange, phase *string) *string {
	if d.NeededByOtherRelease(u.r.Release.Version) {
		return nil
	}
	n, ok := depUpdatePhaseNumber(phase)
	if !ok {
		return nil
	}
	if v, ok := u.phaseDates["phase"+strconv.Itoa(n)]; ok {
		return depPtr(v)
	}
	return nil
}

// depTodoSpec is what a filed todo carries beyond its entry, role and title.
type depTodoSpec struct {
	flows             []interface{}
	body, userAction  bool
	due               *string
	remind            *YamlMap
	reminders         []interface{}
	group, category   *string
	optional, primary bool
}

func (u *depUpdate) todo(d SpecDependencyChange, role, title string, s depTodoSpec) *YamlMap {
	m := NewYamlMap()
	m.Set("key", d.ID+"/"+role)
	m.Set("entry", d.ID)
	m.Set("role", role)
	m.Set("quest", u.ownerQuest)
	m.Set("file", u.ownerFile())
	m.Set("stem", u.stem)
	m.Set("title", title)
	if entry, ok := d.Entry.(*YamlMap); ok && entry != nil {
		if desc, ok := entry.GetOr("description").(string); ok {
			m.Set("description", desc)
		}
	}
	if s.body {
		if b, ok := u.bodies[d.ID]; ok {
			m.Set("body", b)
			m.Set("body_type", SpecDepFragmentMediaType)
		}
	}
	m.Set("source", u.sourceOf(d))
	if s.category != nil {
		m.Set("category", *s.category)
	}
	if s.userAction {
		m.Set("user_action", true)
	}
	if s.due != nil {
		m.Set("due", *s.due)
	}
	if s.remind != nil {
		m.Set("remind", s.remind)
	}
	if s.reminders != nil {
		m.Set("reminders", s.reminders)
	}
	if s.group != nil {
		m.Set("group", *s.group)
	}
	if s.optional {
		m.Set("optional", true)
	}
	if s.primary {
		m.Set("primary", true)
	}
	processes := []interface{}{depObj("process", SpecDepTrackingFlow, "owner", u.ownerQuest)}
	processes = append(processes, s.flows...)
	m.Set("processes", processes)
	m.Set("on_event", SpecDepUpdateOnEvent())
	return m
}

// depFlow is a `{process, owner?}` entry, owner left out when nil.
func depFlow(process string, owner *string) *YamlMap {
	m := depObj("process", process)
	if owner != nil {
		m.Set("owner", *owner)
	}
	return m
}

func depQuestFile(quest *string) interface{} {
	if quest == nil {
		return nil
	}
	return "todos." + *quest + ".todo.yaml"
}

func (u *depUpdate) fileCandidate(d SpecDependencyChange, p *SpecProvider) {
	var quest *string
	flow := "candidate"
	if p != nil {
		quest = p.Quest
		if p.Flow != nil {
			flow = *p.Flow
		}
	}
	todo := u.todo(d, "candidate", depOr(d.Title, d.ID), depTodoSpec{body: true, category: depPtr("A"),
		due: u.dueOf(d, d.ByContract), primary: true, flows: []interface{}{depFlow(flow, quest)}})
	u.create = append(u.create, todo)
	u.place = append(u.place, depObj("entry", d.ID, "kind", "candidatesGroup", "target", todo.GetOr("key"),
		"quest", depVal(quest), "file", depQuestFile(quest), "provider", depVal(d.Provider),
		"detail", "a reference todo to the candidate in the candidates group of "+depName(p)+
			", through its candidates write path"))
}

func (u *depUpdate) fileChange(d SpecDependencyChange, p *SpecProvider, groups map[string]string) {
	key := depOr(d.Provider, "")
	group, ok := groups[key]
	if !ok {
		group = "group/" + key
		groups[key] = group
		// By position, then in written order (a stable sort).
		written := []SpecSyncPoint{}
		for _, s := range u.r.SyncPoints {
			if relEq(s.PartnerProduct, d.Provider) {
				written = append(written, s)
			}
		}
		sort.SliceStable(written, func(a, b int) bool {
			return depUpdatePhaseOr(written[a].Position, 9) < depUpdatePhaseOr(written[b].Position, 9)
		})
		phases := []interface{}{}
		for _, s := range written {
			phases = append(phases, depObj("moment", s.ID, "position", depVal(s.Position),
				"members", []interface{}{}))
		}
		var quest *string
		if p != nil {
			quest = p.Quest
		}
		u.create = append(u.create, depObj("key", group, "entry", d.ID, "role", "group", "quest", u.ownerQuest,
			"file", u.ownerFile(), "stem", u.stem,
			"title", "Dependency changes of "+u.r.Label()+" at "+depName(p),
			"status", "group", "source", u.sourceOf(d), "members", []interface{}{}, "phases", phases,
			"processes", []interface{}{depObj("process", SpecDepTrackingFlow, "owner", u.ownerQuest)},
			"on_event", SpecDepUpdateOnEvent()))
		u.place = append(u.place, depObj("entry", d.ID, "kind", "questMaster", "target", group,
			"quest", depVal(quest), "file", depQuestFile(quest), "provider", depVal(d.Provider),
			"detail", "a reference todo to the group in the quest of "+depName(p)+
				", delivered as a request to its quest master, who places it in its own lane"))
	}
	flows := []interface{}{}
	if p != nil && p.Flow != nil {
		flows = append(flows, depFlow(*p.Flow, p.Quest))
	}
	member := u.todo(d, "change", depOr(d.Title, d.ID), depTodoSpec{body: true, group: depPtr(group),
		due: u.dueOf(d, d.ByImplementation), primary: true, flows: flows})
	u.create = append(u.create, member)
	memberKey := depJSONText(member.GetOr("key"))
	for _, c := range u.create {
		if c.GetOr("key") != group {
			continue
		}
		c.Set("members", append(c.GetOr("members").([]interface{}), memberKey))
		phases := c.GetOr("phases").([]interface{})
		if len(phases) == 0 {
			continue
		}
		contract := depUpdatePhaseOr(d.ByContract, 4)
		at := phases[len(phases)-1].(*YamlMap)
		for _, ph := range phases {
			m := ph.(*YamlMap)
			pos, _ := m.GetOr("position").(string)
			var posPtr *string
			if m.GetOr("position") != nil {
				posPtr = &pos
			}
			if depUpdatePhaseOr(posPtr, 9) >= contract {
				at = m
				break
			}
		}
		at.Set("members", append(at.GetOr("members").([]interface{}), memberKey))
	}
}

func (u *depUpdate) fileFork(d SpecDependencyChange, p *SpecProvider) {
	title := depOr(d.Title, d.ID)
	due := u.dueOf(d, d.ByImplementation)
	recheck := depTodoSpec{due: due}
	if due == nil {
		recheck.remind = depObj("rule", "weekly")
	} else {
		recheck.reminders = []interface{}{depObj("before", "P7D", "time", "09:00")}
	}
	u.create = append(u.create,
		u.todo(d, "change", title, depTodoSpec{body: true, primary: true, due: due}),
		u.todo(d, "pullRequest", "File the pull request upstream: "+title, depTodoSpec{userAction: true,
			flows: []interface{}{depObj("process", "pull-request", "owner", u.ownerQuest)}}),
		u.todo(d, "recheck", "Re-check what upstream did: "+title, recheck))
}

func (u *depUpdate) fileNegotiation(d SpecDependencyChange, p *SpecProvider) {
	u.create = append(u.create, u.todo(d, "negotiation",
		"Negotiate with "+depName(p)+": "+depOr(d.Title, d.ID), depTodoSpec{body: true, userAction: true,
			primary: true, due: u.dueOf(d, d.ByContract),
			flows: []interface{}{depObj("process", "negotiation", "owner", u.ownerQuest)}}))
}

func (u *depUpdate) fileProduct(d SpecDependencyChange, p *SpecProvider) {
	u.create = append(u.create,
		u.todo(d, "watch", "Watch the releases of "+depName(p)+": "+depOr(d.Title, d.ID),
			depTodoSpec{primary: true, remind: depObj("rule", "monthly")}),
		u.todo(d, "request", "Ask "+depName(p)+": "+depOr(d.Title, d.ID),
			depTodoSpec{body: true, userAction: true, optional: true}))
}

// --- The check, the proposals, the derived ----------------------------------------

func (u *depUpdate) finish(entries []interface{}, o SpecDepUpdateOptions) *SpecDepUpdateResult {
	after := u.r
	if len(u.writes) > 0 {
		after = u.reread(entries)
	}
	todos := make([]SpecDepTodo, 0, len(u.refOrder))
	for _, ref := range u.refOrder {
		todos = append(todos, *u.byRef[ref])
	}
	prmFile := u.prmFile()
	check := CheckDependencies(after, SpecDepCheckOptions{
		Todos:          todos,
		Unreadable:     o.Unreadable,
		OtherReleases:  o.OtherReleases,
		ExcusedEntries: o.ExcusedEntries,
		Gate:           o.Gate,
		PrmFile:        &prmFile,
		IntegrationAt:  o.IntegrationAt,
	})
	plan := &SpecDepUpdatePlan{
		Release:    u.r.Label(),
		Prm:        u.prmSource,
		OwnerQuest: u.ownerQuest,
		IDStem:     u.stem,
		Create:     depNonNil(u.create),
		Update:     depNonNil(u.update),
		Place:      depNonNil(u.place),
		Proposals:  depNonNil(u.proposals(check)),
		Messages:   depNonNil(u.messages),
		Derived:    u.derived(),
		PrmWrites:  depNonNil(u.writes),
		Check:      check,
	}
	return &SpecDepUpdateResult{Plan: plan, Entries: entries, Path: u.r.DependencyChangesPath}
}

// reread is the release with entries written into a copy of its `PRM`.
func (u *depUpdate) reread(entries []interface{}) *SpecRelease {
	prm := NewSpecDocument()
	prm.LoadJSON(u.r.Prm().ToJSON())
	if err := prm.SetEmbedded(u.r.DependencyChangesPath, entries, u.r.Set.Model, nil); err != nil {
		panic(err)
	}
	docs := []SpecNamedDocument{}
	for _, n := range u.r.Set.Names() {
		d := u.r.Set.Get(n)
		if n == u.r.PrmName {
			d = prm
		}
		docs = append(docs, SpecNamedDocument{Name: n, Document: d})
	}
	set, err := NewSpecDocumentSet(u.r.Set.Model, docs)
	if err != nil {
		panic(err)
	}
	r, err := ReadSpecRelease(set)
	if err != nil {
		panic(err)
	}
	return r
}

// groupOf is the live group the entries list that comprises todo, or nil.
func (u *depUpdate) groupOf(todo *string) interface{} {
	for _, ref := range u.groupsOrder {
		g := u.byRef[ref]
		for _, m := range g.Members {
			if todo != nil && depRefIn(g.Quest(), m) == *todo {
				return ref
			}
		}
	}
	return nil
}

func (u *depUpdate) proposals(check *SpecDepCheckResult) []*YamlMap {
	out := []*YamlMap{}
	for _, f := range check.Findings {
		var t *SpecDepTodo
		if f.Todo != nil {
			t = u.byRef[*f.Todo]
		}
		switch f.Code {
		case SpecDepCheckDepBodyDrift:
			var ours interface{}
			if f.Entry != nil {
				if b, ok := u.bodies[*f.Entry]; ok {
					ours = b
				}
			}
			negotiation := false
			if t != nil {
				for _, p := range t.Processes {
					if p.Process == "negotiation" && relContainsPtr(SpecDepNegotiationOutcomes(), p.Status) {
						negotiation = true
					}
				}
			}
			kind := SpecDepProposalInterfaceChanged
			if relIs(f.Side, "ours") {
				kind = SpecDepProposalBodyRefresh
			} else if negotiation {
				kind = SpecDepProposalNegotiationOutcome
			}
			var theirs interface{}
			if t != nil {
				theirs = depVal(t.Body)
			}
			options := []interface{}{"adopt", "keep"}
			if kind == SpecDepProposalBodyRefresh {
				options = []interface{}{"send", "keep"}
			}
			out = append(out, depObj("kind", string(kind), "entry", depVal(f.Entry), "todo", depVal(f.Todo),
				"concerns", "text", "side", depVal(f.Side), "ours", ours, "theirs", theirs,
				"options", options, "detail", f.Detail))
		case SpecDepCheckDepAddedTodo:
			out = append(out, depObj("kind", string(SpecDepProposalMemberAdded), "entry", depVal(f.Entry),
				"todo", depVal(f.Todo), "group", u.groupOf(f.Todo), "concerns", "todo", "ours", nil,
				"theirs", depVal(f.Todo), "options", []interface{}{"newEntry", "addToEntry", "ignore"},
				"detail", f.Detail))
		case SpecDepCheckDepRefDeleted:
			out = append(out, depObj("kind", string(SpecDepProposalTodoDeleted), "entry", depVal(f.Entry),
				"todo", depVal(f.Todo), "concerns", "todo", "ours", depVal(f.Todo), "theirs", nil,
				"options", []interface{}{"refile", "markRefused"}, "detail", f.Detail))
		}
	}
	return out
}

// derived is the features the entries are needed by, each takeable when every
// entry it needs is agreed (`agreed`, `in-work`, `available`); the stages,
// each ready when every feature of it is takeable and every entry it needs
// directly is agreed. Withdrawn entries need nothing.
func (u *depUpdate) derived() *YamlMap {
	active := []SpecDependencyChange{}
	for _, d := range u.r.DependencyChanges {
		if u.states[d.ID] != "withdrawn" {
			active = append(active, d)
		}
	}
	itemFeatures := newDepStrings()
	for _, i := range u.r.ChangeItems {
		if !relContainsPtr(relLeftItemStatuses, i.Status) {
			itemFeatures.ensure(i.ID)
			itemFeatures.m[i.ID] = i.Features
		}
	}
	needs := newDepStrings()
	for _, d := range active {
		for _, f := range d.NeededByFeatures {
			needs.addUnique(f, d.ID)
		}
		for _, c := range d.NeededByChangeItems {
			local := c
			if strings.Contains(c, "#") {
				parts := strings.Split(c, "#")
				local = parts[len(parts)-1]
			}
			for _, f := range itemFeatures.m[local] {
				needs.addUnique(f, d.ID)
			}
		}
	}
	for _, id := range itemFeatures.keys {
		for _, f := range itemFeatures.m[id] {
			needs.ensure(f)
		}
	}
	agreedStates := SpecDepAgreedStates()
	agreed := func(entry string) bool {
		s, ok := u.states[entry]
		return ok && relContains(agreedStates, s)
	}
	featureKeys := append([]string{}, needs.keys...)
	sort.Strings(featureKeys)
	features := []interface{}{}
	takeable := map[string]bool{}
	for _, f := range featureKeys {
		all := true
		waiting := []interface{}{}
		entries := []interface{}{}
		for _, e := range needs.m[f] {
			entries = append(entries, e)
			if !agreed(e) {
				all = false
				waiting = append(waiting, e)
			}
		}
		if all {
			takeable[f] = true
		}
		features = append(features, depObj("feature", f, "takeable", all, "entries", entries,
			"waitingFor", waiting))
	}

	stageFeatures := newDepStrings()
	stageEntries := newDepStrings()
	for _, i := range u.r.ChangeItems {
		if relContainsPtr(relLeftItemStatuses, i.Status) {
			continue
		}
		for _, s := range i.Stages {
			stageFeatures.ensure(s)
			for _, f := range i.Features {
				stageFeatures.addUnique(s, f)
			}
		}
	}
	if bp := u.r.Blueprint(); bp != nil {
		for _, form := range bp.FormPaths() {
			m := depStageItem.FindStringSubmatchIndex(form)
			if m == nil {
				continue
			}
			end := m[1]
			if m[5] > m[4] {
				end--
			}
			item := form[:end]
			id, ok := bp.ItemSectionID(item)
			if !ok {
				id = "STAGE-STAG-" + form[m[2]:m[3]]
			}
			included, ok := bp.FormField(form, "includedFeatures")
			if !ok {
				continue
			}
			for _, f := range SplitReleaseList(&included) {
				stageFeatures.addUnique(id, f)
			}
		}
	}
	for _, d := range active {
		for _, s := range d.NeededByStages {
			stageEntries.addUnique(s, d.ID)
			stageFeatures.ensure(s)
		}
	}
	stageKeys := append([]string{}, stageFeatures.keys...)
	sort.Strings(stageKeys)
	stages := []interface{}{}
	for _, s := range stageKeys {
		fs := append([]string{}, stageFeatures.m[s]...)
		sort.Strings(fs)
		waiting := []interface{}{}
		for _, f := range fs {
			if _, needed := needs.m[f]; !takeable[f] && needed {
				waiting = append(waiting, f)
			}
		}
		entries := []interface{}{}
		for _, e := range stageEntries.m[s] {
			if !agreed(e) {
				entries = append(entries, e)
			}
		}
		fsJSON := make([]interface{}, len(fs))
		for i, f := range fs {
			fsJSON[i] = f
		}
		stages = append(stages, depObj("stage", s, "ready", len(waiting) == 0 && len(entries) == 0,
			"features", fsJSON, "waitingFor", append(waiting, entries...)))
	}
	return depObj("features", features, "stages", stages)
}

// --- helpers ----------------------------------------------------------------------

// depObj is an ordered map of the key-value pairs kv.
func depObj(kv ...interface{}) *YamlMap {
	m := NewYamlMap()
	for i := 0; i+1 < len(kv); i += 2 {
		m.Set(kv[i].(string), kv[i+1])
	}
	return m
}

// depVal is s as a JSON value: nil for a nil pointer.
func depVal(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

func depNonNil(l []*YamlMap) []*YamlMap {
	if l == nil {
		return []*YamlMap{}
	}
	return l
}

// depCopyMap is a deep copy of a parsed map (a new map for anything else).
func depCopyMap(v interface{}) *YamlMap {
	out := NewYamlMap()
	m, ok := v.(*YamlMap)
	if !ok || m == nil {
		return out
	}
	for _, k := range m.Keys() {
		out.Set(k, depCopyValue(m.GetOr(k)))
	}
	return out
}

func depCopyValue(v interface{}) interface{} {
	switch t := v.(type) {
	case *YamlMap:
		return depCopyMap(t)
	case []interface{}:
		out := make([]interface{}, len(t))
		for i, x := range t {
			out[i] = depCopyValue(x)
		}
		return out
	}
	return v
}

// depRemoveKey removes key from m, the other keys in their order.
func depRemoveKey(m *YamlMap, key string) {
	if !m.Has(key) {
		return
	}
	keys := []string{}
	for _, k := range m.Keys() {
		if k != key {
			keys = append(keys, k)
		}
	}
	values := map[string]interface{}{}
	for _, k := range keys {
		values[k] = m.GetOr(k)
	}
	*m = YamlMap{keys: keys, values: values}
}

// depSame is deep equality of parsed values (maps regardless of key order).
func depSame(a, b interface{}) bool {
	switch x := a.(type) {
	case *YamlMap:
		y, ok := b.(*YamlMap)
		if !ok || x == nil || y == nil {
			return ok && x == y
		}
		if x.Len() != y.Len() {
			return false
		}
		for _, k := range x.Keys() {
			if !y.Has(k) || !depSame(x.GetOr(k), y.GetOr(k)) {
				return false
			}
		}
		return true
	case []interface{}:
		y, ok := b.([]interface{})
		if !ok || len(x) != len(y) {
			return false
		}
		for i := range x {
			if !depSame(x[i], y[i]) {
				return false
			}
		}
		return true
	}
	switch b.(type) {
	case *YamlMap, []interface{}:
		return false
	}
	return a == b
}
