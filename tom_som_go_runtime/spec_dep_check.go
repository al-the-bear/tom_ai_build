package somruntime

// spec_dep_check.go — the dependency double check
// (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
// :spec-dep-check`): the two records of every dependency change and every
// change item — the release document `PRM` and the todo files — compared,
// read-only. A port of the Dart runtime's `spec_dep_check.dart`; the
// conformance tier `dep_check_cases.json` holds the two to one outcome.
//
// The `PRM` side is a *SpecRelease; the todo side is a neutral snapshot,
// SpecDepTodo, which the caller reads from the todo files, so the check
// itself reads no file.

import (
	"errors"
	"regexp"
	"strconv"
	"strings"
)

// SpecDepCheckCode is the code of a double-check finding.
type SpecDepCheckCode string

const (
	// SpecDepCheckDepNotFiled: a dependency change none of whose generated
	// todos resolves to a live record.
	SpecDepCheckDepNotFiled SpecDepCheckCode = "depNotFiled"
	// SpecDepCheckDepOrphanTodo: a todo whose source names an entry the PRM
	// does not have.
	SpecDepCheckDepOrphanTodo SpecDepCheckCode = "depOrphanTodo"
	// SpecDepCheckDepStateMismatch: an entry's recorded status or flow status
	// differs from its todo's, or the todo carries no source back to it.
	SpecDepCheckDepStateMismatch SpecDepCheckCode = "depStateMismatch"
	// SpecDepCheckDepBodyDrift: a todo's interface extract differs from the
	// interface section.
	SpecDepCheckDepBodyDrift SpecDepCheckCode = "depBodyDrift"
	// SpecDepCheckDepAddedTodo: a member of a generated group no entry lists.
	SpecDepCheckDepAddedTodo SpecDepCheckCode = "depAddedTodo"
	// SpecDepCheckDepNotAvailable: a taken change item needs an entry that is
	// not available (or agreed) in time.
	SpecDepCheckDepNotAvailable SpecDepCheckCode = "depNotAvailable"
	// SpecDepCheckDepUnneeded: no change item, feature, stage or deferred
	// item needs the entry any more.
	SpecDepCheckDepUnneeded SpecDepCheckCode = "depUnneeded"
	// SpecDepCheckDepMissing: an interface of the integration specification
	// uses a provider and has no dependency change.
	SpecDepCheckDepMissing SpecDepCheckCode = "depMissing"
	// SpecDepCheckDepRefDeleted: a generated todo resolves to a deleted record.
	SpecDepCheckDepRefDeleted SpecDepCheckCode = "depRefDeleted"
	// SpecDepCheckCiNoTodo: a change item names no todo, or one that is not
	// live.
	SpecDepCheckCiNoTodo SpecDepCheckCode = "ciNoTodo"
	// SpecDepCheckCiTodoNotInSet: a todo's change_item names an item the
	// change set does not have, or one left.
	SpecDepCheckCiTodoNotInSet SpecDepCheckCode = "ciTodoNotInSet"
	// SpecDepCheckCiStateMismatch: a change item's status and its todo's
	// disagree.
	SpecDepCheckCiStateMismatch SpecDepCheckCode = "ciStateMismatch"
	// SpecDepCheckCiTwoTodos: a change item named by two todos.
	SpecDepCheckCiTwoTodos SpecDepCheckCode = "ciTwoTodos"
	// SpecDepCheckTodoFileUnreadable: a todo file that does not parse.
	SpecDepCheckTodoFileUnreadable SpecDepCheckCode = "todoFileUnreadable"
)

// SpecDepCheckCodes is every SpecDepCheckCode, in declaration order.
func SpecDepCheckCodes() []SpecDepCheckCode {
	return []SpecDepCheckCode{
		SpecDepCheckDepNotFiled, SpecDepCheckDepOrphanTodo, SpecDepCheckDepStateMismatch,
		SpecDepCheckDepBodyDrift, SpecDepCheckDepAddedTodo, SpecDepCheckDepNotAvailable,
		SpecDepCheckDepUnneeded, SpecDepCheckDepMissing, SpecDepCheckDepRefDeleted,
		SpecDepCheckCiNoTodo, SpecDepCheckCiTodoNotInSet, SpecDepCheckCiStateMismatch,
		SpecDepCheckCiTwoTodos, SpecDepCheckTodoFileUnreadable,
	}
}

// SpecDepTodoProcess is the process entry of a todo as the check reads it
// (a flow) with its status. Owner is the quest whose flow it is; nil for the
// todo's own quest.
type SpecDepTodoProcess struct {
	Process       string
	Owner, Status *string
}

// SpecDepTodoProcessFromJSON reads one `processes` entry as the todo file
// holds it.
func SpecDepTodoProcessFromJSON(json *YamlMap) SpecDepTodoProcess {
	return SpecDepTodoProcess{
		Process: depJSONText(json.GetOr("process")),
		Owner:   depJSONStr(json, "owner"),
		Status:  depJSONStr(json, "status"),
	}
}

// SpecDepTodo is one todo as the double check reads it: a record of the
// quests' todo files (live, archived or deleted), pointers already resolved.
type SpecDepTodo struct {
	// Ref is `<quest>/<id>`.
	Ref string
	// The fields the check reads, as written.
	Status, Source, ChangeItem, Body, BodyType *string
	// Due is its `due` date, as written (the provider's expected
	// availability).
	Due *string
	// File is the file it was read from (for the reader).
	File *string
	// Deleted reports whether the record is deleted (in a `-deleted` sibling).
	Deleted bool
	// Processes are its `processes` entries.
	Processes []SpecDepTodoProcess
	// Members are a group's members (`comprised_of`), each `<quest>/<id>`.
	Members []string
	// Title and Description, as written (the candidates sync compares them).
	Title, Description *string
	// GroupKind (`candidates`) and Product, as written.
	GroupKind, Product *string
	// BlockedBy are the todos blocking it (`blocked_by`), as written.
	BlockedBy []string
	// Dependencies are the todos it depends on inside its group.
	Dependencies []string
	// FiledByTodo is the todo whose work filed it (`filed_by.todo`).
	FiledByTodo *string
}

// Quest is the quest part of Ref.
func (t *SpecDepTodo) Quest() string {
	if at := strings.IndexByte(t.Ref, '/'); at >= 0 {
		return t.Ref[:at]
	}
	return ""
}

// SpecDepTodoFromJSON reads the snapshot form the conformance cases use.
func SpecDepTodoFromJSON(json *YamlMap) SpecDepTodo {
	strs := func(key string) []string {
		out := []string{}
		l, _ := json.GetOr(key).([]interface{})
		for _, x := range l {
			out = append(out, depJSONText(x))
		}
		return out
	}
	processes := []SpecDepTodoProcess{}
	if l, ok := json.GetOr("processes").([]interface{}); ok {
		for _, p := range l {
			m, _ := p.(*YamlMap)
			if m == nil {
				m = NewYamlMap()
			}
			processes = append(processes, SpecDepTodoProcessFromJSON(m))
		}
	}
	var filedBy *string
	if m, ok := json.GetOr("filed_by").(*YamlMap); ok && m != nil {
		if v := m.GetOr("todo"); v != nil {
			s := depJSONText(v)
			filedBy = &s
		}
	}
	deleted, _ := json.GetOr("deleted").(bool)
	return SpecDepTodo{
		Ref:          depJSONText(json.GetOr("ref")),
		Status:       depJSONStr(json, "status"),
		Source:       depJSONStr(json, "source"),
		ChangeItem:   depJSONStr(json, "change_item"),
		Body:         depJSONStr(json, "body"),
		BodyType:     depJSONStr(json, "body_type"),
		Due:          depJSONStr(json, "due"),
		File:         depJSONStr(json, "file"),
		Deleted:      deleted,
		Processes:    processes,
		Members:      strs("members"),
		Title:        depJSONStr(json, "title"),
		Description:  depJSONStr(json, "description"),
		GroupKind:    depJSONStr(json, "group_kind"),
		Product:      depJSONStr(json, "product"),
		BlockedBy:    strs("blocked_by"),
		Dependencies: strs("dependencies"),
		FiledByTodo:  filedBy,
	}
}

// depJSONStr is the string member key of json, nil when absent or no string.
func depJSONStr(json *YamlMap, key string) *string {
	if s, ok := json.GetOr(key).(string); ok {
		return &s
	}
	return nil
}

// depJSONText is v as Dart's `'$v'` prints it.
func depJSONText(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case bool:
		return strconv.FormatBool(t)
	}
	return SpecJSONEncode(v)
}

// SpecDepCheckFinding is one finding of the double check.
type SpecDepCheckFinding struct {
	Code   SpecDepCheckCode
	Detail string
	// Entry, Item, Todo and Side are the parts the finding names; nil when
	// absent.
	Entry, Item, Todo, Side *string
}

// ToJSON is the canonical JSON form (absent parts left out).
func (f SpecDepCheckFinding) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", string(f.Code))
	if f.Entry != nil {
		m.Set("entry", *f.Entry)
	}
	if f.Item != nil {
		m.Set("item", *f.Item)
	}
	if f.Todo != nil {
		m.Set("todo", *f.Todo)
	}
	if f.Side != nil {
		m.Set("side", *f.Side)
	}
	m.Set("detail", f.Detail)
	return m
}

// SpecDepCheckResult is the result: the findings in check order.
type SpecDepCheckResult struct {
	Findings []SpecDepCheckFinding
}

// Outcome is `clean` or `findings`.
func (r *SpecDepCheckResult) Outcome() string {
	if len(r.Findings) == 0 {
		return "clean"
	}
	return "findings"
}

// ToJSON is `{outcome, findings}`.
func (r *SpecDepCheckResult) ToJSON() *YamlMap {
	findings := make([]interface{}, len(r.Findings))
	for i, f := range r.Findings {
		findings[i] = f.ToJSON()
	}
	m := NewYamlMap()
	m.Set("outcome", r.Outcome())
	m.Set("findings", findings)
	return m
}

// SpecDepFragmentMediaType is the media type of an interface extract
// (SOM §12.9).
const SpecDepFragmentMediaType = "application/vnd.tom.tomspecs.fragment+yaml"

// SpecDepAgreedFlowStatuses are the flow statuses of a filed todo at which
// the interface is agreed.
func SpecDepAgreedFlowStatuses() []string { return []string{"agreed", "accepted"} }

// SpecOpenTodoStatuses are the todo statuses of an open todo.
func SpecOpenTodoStatuses() []string {
	return []string{"not-started", "in-progress", "blocked", "decision-needed", "failed",
		"waiting-for-repeat", "group"}
}

var (
	depGatePattern  = regexp.MustCompile(`^G([0-8])(?:\.([12]))?$`)
	depPhasePattern = regexp.MustCompile(`[1-8]`)
)

// PhaseAfterGate is the phase number a gate is followed by: `G<n>.1` stays
// in phase n, `G<n>` and `G<n>.2` lead to n + 1; `GS`, `GE`, `GR` lead past
// every phase (9). ok is false for anything else.
func PhaseAfterGate(gate string) (phase int, ok bool) {
	g := strings.ToUpper(strings.TrimSpace(gate))
	if g == "GS" || g == "GE" || g == "GR" {
		return 9, true
	}
	m := depGatePattern.FindStringSubmatch(g)
	if m == nil {
		return 0, false
	}
	n, _ := strconv.Atoi(m[1])
	if m[2] == "1" {
		return n, true
	}
	return n + 1, true
}

// depPhaseNumber is the phase a `phase<n>` text names, fallback when none.
func depPhaseNumber(phase *string, fallback int) int {
	if phase == nil {
		return fallback
	}
	m := depPhasePattern.FindString(*phase)
	if m == "" {
		return fallback
	}
	n, _ := strconv.Atoi(m)
	return n
}

// SpecDepCheckOptions are the options of CheckDependencies.
type SpecDepCheckOptions struct {
	// Todos is the todo snapshot.
	Todos []SpecDepTodo
	// Unreadable are the todo files that do not parse.
	Unreadable []string
	// OtherReleases are the product's other releases (a todo filed for an
	// entry of one of them for the same interface is shared).
	OtherReleases []*SpecRelease
	// ExcusedEntries are entries not reported unfiled.
	ExcusedEntries map[string]bool
	// Gate is the gate the check runs at; nil for none.
	Gate *string
	// PrmFile is the file name of the release's PRM; nil for any
	// `*.prm.tomspecs.yaml`.
	PrmFile *string
	// IntegrationAt are the integration specification at the commits the
	// interface extracts were taken at, by commit.
	IntegrationAt map[string]*SpecDocument
}

// CheckDependencies runs the double check of release against options.Todos.
func CheckDependencies(release *SpecRelease, options SpecDepCheckOptions) *SpecDepCheckResult {
	c := newDepCheck(release, options)
	return c.run(options.Unreadable)
}

type depCheck struct {
	r             *SpecRelease
	byRef         map[string]*SpecDepTodo
	order         []string
	others        []*SpecRelease
	excused       map[string]bool
	gate          *string
	prmFile       *string
	integrationAt map[string]*SpecDocument
	iis           *SpecDocument
	tree          *SomMetaTree
	out           []SpecDepCheckFinding
}

func newDepCheck(r *SpecRelease, o SpecDepCheckOptions) *depCheck {
	c := &depCheck{r: r, byRef: map[string]*SpecDepTodo{}, others: o.OtherReleases,
		excused: o.ExcusedEntries, gate: o.Gate, prmFile: o.PrmFile, integrationAt: o.IntegrationAt}
	if c.excused == nil {
		c.excused = map[string]bool{}
	}
	if c.integrationAt == nil {
		c.integrationAt = map[string]*SpecDocument{}
	}
	for i := range o.Todos {
		t := &o.Todos[i]
		had, ok := c.byRef[t.Ref]
		if !ok {
			c.order = append(c.order, t.Ref)
		}
		if !ok || (had.Deleted && !t.Deleted) {
			c.byRef[t.Ref] = t
		}
	}
	if name, ok := r.Set.NameOf("IIS"); ok {
		c.iis = r.Set.Get(name)
		for _, t := range r.Set.Roots() {
			if n, ok := r.Set.NameOf(t); ok && n == name {
				tree, err := BuildSomMetaTree(r.Set.Model, t)
				if err == nil {
					c.tree = tree
				}
				break
			}
		}
	}
	return c
}

func (c *depCheck) model() *SpecModel { return c.r.Set.Model }

func (c *depCheck) add(code SpecDepCheckCode, detail string, entry, item, todo, side *string) {
	c.out = append(c.out, SpecDepCheckFinding{Code: code, Detail: detail, Entry: entry, Item: item,
		Todo: todo, Side: side})
}

// todo is the todo of ref, nil when there is none.
func (c *depCheck) todo(ref *string) *SpecDepTodo {
	if ref == nil {
		return c.byRef[""]
	}
	return c.byRef[*ref]
}

func depLive(t *SpecDepTodo) bool { return t != nil && !t.Deleted }

func depOr(s *string, fallback string) string {
	if s == nil {
		return fallback
	}
	return *s
}

func depPtr(s string) *string { return &s }

// depLocal is the id part of a `<release>#<id>` reference.
func depLocal(ref string) string {
	if at := strings.LastIndexByte(ref, '#'); at >= 0 {
		return ref[at+1:]
	}
	return ref
}

func (c *depCheck) run(unreadable []string) *SpecDepCheckResult {
	for _, f := range unreadable {
		c.add(SpecDepCheckTodoFileUnreadable,
			"the todo file "+f+" does not parse; its todos are not checked", nil, nil, depPtr(f), nil)
	}
	c.entries()
	c.orphans()
	c.addedMembers()
	c.missing()
	c.changeItems()
	out := c.out
	if out == nil {
		out = []SpecDepCheckFinding{}
	}
	return &SpecDepCheckResult{Findings: out}
}

// --- Dependency changes -------------------------------------------------------

// entryOfSource is the entry id a todo's source names in the PRM of of (nil:
// the release checked), or nil when it names none of it.
func (c *depCheck) entryOfSource(source *string, of *SpecRelease) *string {
	rel := of
	if rel == nil {
		rel = c.r
	}
	if source == nil || !strings.HasPrefix(*source, "tomspecs:") {
		return nil
	}
	s := *source
	hash := strings.LastIndexByte(s, '#')
	if hash < 0 {
		return nil
	}
	file := s[len("tomspecs:"):hash]
	version := depOr(rel.Release.Version, "")
	var name *string
	if rel == c.r {
		name = c.prmFile
	}
	inRelease := strings.Contains(file, "/releases/"+version+"/") ||
		strings.HasPrefix(file, "releases/"+version+"/")
	last := file[strings.LastIndexByte(file, '/')+1:]
	named := false
	if name == nil {
		named = strings.HasSuffix(file, ".prm.tomspecs.yaml")
	} else {
		named = last == *name
	}
	if inRelease && named {
		return depPtr(s[hash+1:])
	}
	return nil
}

func (c *depCheck) entries() {
	for _, d := range c.r.DependencyChanges {
		if relIs(d.Status, "cancelled") {
			continue
		}
		id := depPtr(d.ID)
		var resolving []SpecGeneratedTodo
		for _, g := range d.Generated {
			if depLive(c.todo(g.Todo)) {
				resolving = append(resolving, g)
			}
		}
		for _, g := range d.Generated {
			if t := c.todo(g.Todo); t != nil && t.Deleted {
				c.add(SpecDepCheckDepRefDeleted,
					"the generated todo "+depOr(g.Todo, "null")+" resolves to a deleted record", id, nil, g.Todo, nil)
			}
		}
		if len(resolving) == 0 && !c.excused[d.ID] {
			detail := "no todo was filed for the dependency change"
			if len(d.Generated) > 0 {
				names := make([]string, len(d.Generated))
				for i, g := range d.Generated {
					names[i] = depOr(g.Todo, "null")
				}
				detail = "none of its generated todos (" + strings.Join(names, ", ") +
					") resolves to a live record"
			}
			c.add(SpecDepCheckDepNotFiled, detail, id, nil, nil, nil)
		}
		for _, g := range resolving {
			t := c.todo(g.Todo)
			c.state(d, g, t)
			c.drift(d, t)
		}
		// An entry a later release needs is filed now and checked like the
		// others, but neither needed by nor counted for this release's gate.
		if d.NeededByOtherRelease(c.r.Release.Version) {
			continue
		}
		c.needed(d)
		c.available(d)
	}
}

func (c *depCheck) state(d SpecDependencyChange, g SpecGeneratedTodo, t *SpecDepTodo) {
	id := depPtr(d.ID)
	ref := depPtr(t.Ref)
	own := c.entryOfSource(t.Source, nil)
	if (own == nil || *own != d.ID) && !c.sharedAccepted(d, t) {
		detail := "the todo carries no source back to the entry"
		if t.Source != nil {
			detail = "the todo's source " + *t.Source + " names another entry, and no release of the " +
				"product has that entry for the same interface"
		}
		c.add(SpecDepCheckDepStateMismatch, detail, id, nil, ref, nil)
	}
	if g.Status != nil && !relEq(g.Status, t.Status) {
		c.add(SpecDepCheckDepStateMismatch,
			"the entry records the status "+*g.Status+", the todo is "+depOr(t.Status, "(none)"), id, nil, ref, nil)
	}
	if g.Flow != nil {
		flow := *g.Flow
		process := flow
		var owner *string
		if at := strings.IndexByte(flow, '@'); at >= 0 {
			process = flow[:at]
			owner = depPtr(flow[at+1:])
		}
		var entry *SpecDepTodoProcess
		for i := range t.Processes {
			p := &t.Processes[i]
			pOwner := depOr(p.Owner, t.Quest())
			if p.Process == process && (owner == nil || pOwner == *owner) {
				entry = p
			}
		}
		if entry == nil {
			c.add(SpecDepCheckDepStateMismatch,
				"the entry records the flow "+flow+", the todo does not run it", id, nil, ref, nil)
		} else if g.FlowStatus != nil && !relEq(g.FlowStatus, entry.Status) {
			c.add(SpecDepCheckDepStateMismatch,
				"the entry records the flow status "+*g.FlowStatus+", the todo's "+flow+" is "+
					depOr(entry.Status, "(none)"), id, nil, ref, nil)
		}
	}
}

func (c *depCheck) sharedAccepted(d SpecDependencyChange, t *SpecDepTodo) bool {
	for _, o := range c.others {
		id := c.entryOfSource(t.Source, o)
		if id == nil {
			continue
		}
		for _, od := range o.DependencyChanges {
			if od.ID == *id && relEq(od.InterfacePath, d.InterfacePath) {
				_, _, drifts := c.driftOf(d, t)
				return !drifts
			}
		}
	}
	return false
}

// differs reports whether the section at path differs between a and b: the
// semantic diff (SpecDiffOf, inline marks read accepted) restricted to path.
// Two documents that do not form a set differ.
func (c *depCheck) differs(a, b *SpecDocument, path string) bool {
	diff, err := SpecDiffOf(c.model(), []SpecNamedDocument{{Name: "integration", Document: a}},
		[]SpecNamedDocument{{Name: "integration", Document: b}}, SpecDiffOptions{Path: path})
	if err != nil {
		var refusal *SpecDiffRefusal
		if errors.As(err, &refusal) {
			return true
		}
		panic(err)
	}
	return !diff.IsEmpty()
}

// driftOf is the side and detail of the body's drift; drifts is false when
// the body agrees with the section, or there is nothing to compare.
func (c *depCheck) driftOf(d SpecDependencyChange, t *SpecDepTodo) (side, detail string, drifts bool) {
	if c.iis == nil || t.Body == nil || !relIs(t.BodyType, SpecDepFragmentMediaType) {
		return "", "", false
	}
	if c.tree == nil {
		return "unknown", "the body is no interface extract that reads: no meta tree of the integration specification", true
	}
	// The interface's own fragment: the first document of the body; the
	// fragments of other documents after it hold referenced entries only.
	own := ExtractBodyDocuments(*t.Body)[0]
	decoded, err := DecodeYaml(own, c.tree)
	if err != nil {
		return "unknown", "the body is no interface extract that reads: " + err.Error(), true
	}
	body := decoded.Document
	header := depHeader(own)
	path, ok := header["path"]
	if !ok {
		path = depOr(d.InterfacePath, "null")
	}
	// A body taken before extracts kept the items ahead of a kept one holds
	// the interface's item at an earlier position: placed back by its id.
	AlignExtract(c.model(), body, c.iis, path)
	if !c.differs(body, c.iis, path) {
		return "", "", false
	}
	iface := depOr(d.InterfacePath, "null")
	commit, hasCommit := header["commit"]
	var at *SpecDocument
	if hasCommit {
		at = c.integrationAt[commit]
	}
	if at == nil {
		shown := "(none)"
		if hasCommit {
			shown = commit
		}
		return "unknown", "the body differs from " + iface + "; the section at the extract's commit " +
			shown + " was not given, so the side is unknown", true
	}
	ours := c.differs(at, c.iis, path)
	theirs := c.differs(at, body, path)
	switch {
	case ours && theirs:
		return "both", "both " + iface + " and the body changed since the extract was taken", true
	case ours:
		return "ours", iface + " changed since the extract was taken; the body is to be refreshed " +
			"(sent to the provider as a proposal)", true
	}
	return "theirs", "the provider edited the body: a proposal for our interface", true
}

func (c *depCheck) drift(d SpecDependencyChange, t *SpecDepTodo) {
	side, detail, drifts := c.driftOf(d, t)
	if !drifts {
		return
	}
	c.add(SpecDepCheckDepBodyDrift, detail, depPtr(d.ID), nil, depPtr(t.Ref), depPtr(side))
}

func (c *depCheck) needed(d SpecDependencyChange) {
	itemNeeds := func(ref string) bool {
		i := c.r.Item(depLocal(ref))
		return i != nil && !relContainsPtr(relLeftItemStatuses, i.Status)
	}
	features := map[string]bool{}
	for _, i := range c.r.ChangeItems {
		if !relContainsPtr(relLeftItemStatuses, i.Status) {
			for _, f := range i.Features {
				features[f] = true
			}
		}
	}
	var bpIDs map[string][]string
	if bp := c.r.Blueprint(); bp != nil {
		bpIDs = ReleaseRegistryIDs(c.model(), []*SpecDocument{bp})
	}
	featureNeeds := func(f string) bool {
		return features[f] || (bpIDs != nil && relContains(bpIDs["FPE"], f))
	}
	stageNeeds := func(s string) bool { return bpIDs == nil || relContains(bpIDs["STAGE"], s) }
	deferredNeeds := func(x string) bool { return bpIDs == nil || relContains(bpIDs["DFSCP"], x) }
	needed := false
	for _, x := range d.NeededByChangeItems {
		needed = needed || itemNeeds(x)
	}
	for _, x := range d.NeededByFeatures {
		needed = needed || featureNeeds(x)
	}
	for _, x := range d.NeededByStages {
		needed = needed || stageNeeds(x)
	}
	for _, x := range d.NeededByDeferred {
		needed = needed || deferredNeeds(x)
	}
	if !needed {
		c.add(SpecDepCheckDepUnneeded,
			"no change item, feature, stage or deferred item needs the dependency change any more",
			depPtr(d.ID), nil, nil, nil)
	}
}

func (c *depCheck) isAvailable(d SpecDependencyChange) bool { return DependencyChangeAvailable(d, nil) }

func (c *depCheck) isAgreed(d SpecDependencyChange) bool {
	if c.isAvailable(d) {
		return true
	}
	for _, g := range d.Generated {
		t := c.todo(g.Todo)
		if !depLive(t) {
			continue
		}
		for _, p := range t.Processes {
			if relContainsPtr(SpecDepAgreedFlowStatuses(), p.Status) {
				return true
			}
		}
	}
	return false
}

func depNeeds(takers []string) string {
	verb := "need"
	if len(takers) == 1 {
		verb = "needs"
	}
	return strings.Join(takers, ", ") + " " + verb
}

func (c *depCheck) available(d SpecDependencyChange) {
	var takers []string
	for _, i := range c.r.ChangeItems {
		if !relContainsPtr(SpecTakenItemStatuses(), i.Status) {
			continue
		}
		takes := false
		for _, x := range d.NeededByChangeItems {
			if depLocal(x) == i.ID {
				takes = true
			}
		}
		for _, f := range i.Features {
			if relContains(d.NeededByFeatures, f) {
				takes = true
			}
		}
		if takes {
			takers = append(takers, i.ID)
		}
	}
	if len(takers) == 0 {
		return
	}
	id := depPtr(d.ID)
	if c.gate == nil {
		if DependencyChangeAvailable(d, c.r.Release.PlannedRelease) {
			return
		}
		c.add(SpecDepCheckDepNotAvailable, depNeeds(takers)+
			" it; it is neither available nor planned available by the release ("+
			depOr(c.r.Release.PlannedRelease, "no planned release date")+")", id, nil, nil, nil)
		return
	}
	g := *c.gate
	next, ok := PhaseAfterGate(g)
	if !ok {
		return
	}
	byContract := depPhaseNumber(d.ByContract, 4)
	byImplementation := depPhaseNumber(d.ByImplementation, 7)
	if byImplementation <= next && !c.isAvailable(d) {
		c.add(SpecDepCheckDepNotAvailable, depNeeds(takers)+" it available before phase "+
			strconv.Itoa(byImplementation)+"; at "+g+" not every todo it filed is completed", id, nil, nil, nil)
	} else if byContract <= next && !c.isAgreed(d) {
		c.add(SpecDepCheckDepNotAvailable, depNeeds(takers)+" it agreed before phase "+
			strconv.Itoa(byContract)+"; at "+g+" no todo it filed is agreed or accepted", id, nil, nil, nil)
	}
}

func (c *depCheck) orphans() {
	ids := map[string]bool{}
	for _, d := range c.r.DependencyChanges {
		ids[d.ID] = true
	}
	for _, ref := range c.order {
		t := c.byRef[ref]
		if t.Deleted {
			continue
		}
		if id := c.entryOfSource(t.Source, nil); id != nil && !ids[*id] {
			c.add(SpecDepCheckDepOrphanTodo, "its source "+*t.Source+" names "+*id+", which the PRM does not have",
				id, nil, depPtr(t.Ref), nil)
		}
	}
}

func (c *depCheck) addedMembers() {
	listed := map[string]bool{}
	for _, d := range c.r.DependencyChanges {
		for _, g := range d.Generated {
			if g.Todo != nil {
				listed[*g.Todo] = true
			}
		}
	}
	for _, d := range c.r.DependencyChanges {
		for _, g := range d.Generated {
			group := c.todo(g.Todo)
			if group == nil || group.Deleted {
				continue
			}
			for _, m := range group.Members {
				ref := m
				if !strings.Contains(m, "/") {
					ref = group.Quest() + "/" + m
				}
				if listed[ref] {
					continue
				}
				c.add(SpecDepCheckDepAddedTodo, "a member of the generated group "+group.Ref+" that no entry lists",
					depPtr(d.ID), nil, depPtr(ref), nil)
			}
		}
	}
}

func (c *depCheck) missing() {
	doc := c.iis
	if doc == nil {
		return
	}
	providers := map[string]bool{}
	for _, p := range c.r.Providers {
		providers[p.ID] = true
	}
	const list = "IIS/externalInterfaces/EIE-INTE-LST"
	for _, item := range doc.ListItems(list) {
		form := item + "/EIE-IDEN"
		v, _ := doc.FormField(form, "provider")
		provider := strings.TrimSpace(v)
		if provider == "" {
			continue
		}
		if asIs, _ := doc.FormField(form, "providerOffersAsIs"); asIs == "true" {
			continue
		}
		covered := false
		for _, d := range c.r.DependencyChanges {
			if !relIs(d.Status, "cancelled") && d.InterfacePath != nil &&
				(*d.InterfacePath == item || strings.HasPrefix(*d.InterfacePath, item+"/")) {
				covered = true
			}
		}
		if covered {
			continue
		}
		detail := "the interface names the provider " + provider + ", which the PRM's providers do not have"
		if providers[provider] {
			detail = "the interface uses " + provider + " and has no dependency change; file one, or record " +
				"that the provider offers it as is"
		}
		c.add(SpecDepCheckDepMissing, detail, depPtr(item), nil, nil, nil)
	}
}

// --- Change items -------------------------------------------------------------

func (c *depCheck) changeItems() {
	label := c.r.Label()
	naming := map[string][]*SpecDepTodo{}
	var namingOrder []string
	for _, ref := range c.order {
		t := c.byRef[ref]
		if t.Deleted || t.ChangeItem == nil {
			continue
		}
		ci := *t.ChangeItem
		hash := strings.IndexByte(ci, '#')
		if hash < 0 || ci[:hash] != label {
			continue
		}
		id := ci[hash+1:]
		i := c.r.Item(id)
		if i == nil || relContainsPtr(relLeftItemStatuses, i.Status) {
			detail := "its change_item names " + id + ", which the change set does not have"
			if i != nil {
				detail = "its change_item names " + id + ", which is " + depOr(i.Status, "null")
			}
			c.add(SpecDepCheckCiTodoNotInSet, detail, nil, depPtr(id), depPtr(t.Ref), nil)
			continue
		}
		if _, ok := naming[id]; !ok {
			namingOrder = append(namingOrder, id)
		}
		naming[id] = append(naming[id], t)
	}
	for _, id := range namingOrder {
		todos := naming[id]
		if len(todos) < 2 {
			continue
		}
		refs := make([]string, len(todos))
		for i, t := range todos {
			refs[i] = t.Ref
		}
		c.add(SpecDepCheckCiTwoTodos, "named by "+strings.Join(refs, ", "), nil, depPtr(id), nil, nil)
	}
	for _, i := range c.r.ChangeItems {
		if relContainsPtr(relLeftItemStatuses, i.Status) {
			continue
		}
		ref := strings.TrimSpace(depOr(i.Todo, ""))
		t := c.byRef[ref]
		if ref == "" || !depLive(t) {
			if ref == "" {
				c.add(SpecDepCheckCiNoTodo, "the item names no todo", nil, depPtr(i.ID), nil, nil)
			} else {
				c.add(SpecDepCheckCiNoTodo, "its todo "+ref+" does not resolve to a live record", nil,
					depPtr(i.ID), depPtr(ref), nil)
			}
			continue
		}
		if relContainsPtr(SpecTakenItemStatuses(), i.Status) && relIs(t.Status, "cancelled") {
			c.add(SpecDepCheckCiStateMismatch, "the item is "+*i.Status+", its todo is cancelled", nil,
				depPtr(i.ID), depPtr(ref), nil)
		} else if relIs(i.Status, "delivered") && relContainsPtr(SpecOpenTodoStatuses(), t.Status) {
			c.add(SpecDepCheckCiStateMismatch, "the item is delivered, its todo is "+*t.Status, nil,
				depPtr(i.ID), depPtr(ref), nil)
		}
	}
}

// depHeader is the `fragment:` header of an extract text, its scalar keys.
func depHeader(text string) map[string]string {
	at := strings.Index(text, "\nfragment:")
	start := at + 1
	if strings.HasPrefix(text, "fragment:") {
		start = 0
	}
	out := map[string]string{}
	if at < 0 && start != 0 {
		return out
	}
	lines := strings.Split(text[start:], "\n")
	for _, line := range lines[1:] {
		if !strings.HasPrefix(line, "  ") {
			break
		}
		l := strings.TrimSpace(line)
		colon := strings.IndexByte(l, ':')
		if colon < 0 {
			continue
		}
		v := strings.TrimSpace(l[colon+1:])
		if v == "null" {
			continue
		}
		if len(v) >= 2 && strings.HasPrefix(v, "\"") && strings.HasSuffix(v, "\"") {
			v = v[1 : len(v)-1]
		}
		out[l[:colon]] = v
	}
	return out
}
