package somruntime

// spec_change_set.go — the change set of a release written: change items
// added, taken, removed, dropped and moved in its `PRM`
// (`tom_specs_release_cycles.md` §RCY-MOD, the planning of a release). A port
// of the Dart reference `release/spec_change_set.dart`.
//
// ApplyChangeSetOps is the `PRM` half of a change item: the extension's
// planning tool writes the todo half (`change_item` on the todo). It is
// planning state, not a specification change: no change marks and no
// heading change ids are written.

import (
	"errors"
	"fmt"
	"regexp"
	"strconv"
	"strings"
)

// SpecChangeSetRefusalCode says why an operation of ApplyChangeSetOps is
// refused.
type SpecChangeSetRefusalCode string

// The refusal codes.
const (
	// SpecChangeSetRefusalInvalidOp: the operation does not read.
	SpecChangeSetRefusalInvalidOp SpecChangeSetRefusalCode = "invalidOp"
	// SpecChangeSetRefusalReleaseClosed: the release is `released` or
	// `withdrawn`.
	SpecChangeSetRefusalReleaseClosed SpecChangeSetRefusalCode = "releaseClosed"
	// SpecChangeSetRefusalInitialDevelopment: the initial development has no
	// change set.
	SpecChangeSetRefusalInitialDevelopment SpecChangeSetRefusalCode = "initialDevelopment"
	// SpecChangeSetRefusalKindRefusesCategory: the release's kind does not
	// take the category.
	SpecChangeSetRefusalKindRefusesCategory SpecChangeSetRefusalCode = "kindRefusesCategory"
	// SpecChangeSetRefusalFeatureBlocked: a category C item links a feature
	// a dependency change still unavailable for the release needs.
	SpecChangeSetRefusalFeatureBlocked SpecChangeSetRefusalCode = "featureBlocked"
	// SpecChangeSetRefusalTodoInSet: an item of the change set names the
	// todo already.
	SpecChangeSetRefusalTodoInSet SpecChangeSetRefusalCode = "todoInSet"
	// SpecChangeSetRefusalWrongStatus: the item's status does not allow the
	// operation.
	SpecChangeSetRefusalWrongStatus SpecChangeSetRefusalCode = "wrongStatus"
	// SpecChangeSetRefusalUnknownItem: no item of the change set has the id.
	SpecChangeSetRefusalUnknownItem SpecChangeSetRefusalCode = "unknownItem"
	// SpecChangeSetRefusalUnknownLink: a link is no feature, requirement or
	// stage; with the Blueprint, one no entry declares.
	SpecChangeSetRefusalUnknownLink SpecChangeSetRefusalCode = "unknownLink"
)

// SpecChangeSetError is a whole call refused: the document holds no release
// (`prmInvalid`).
type SpecChangeSetError struct {
	Message string
}

func (e *SpecChangeSetError) Error() string { return "prmInvalid: " + e.Message }

// ToJSON is the canonical JSON form `{code, message}`.
func (e *SpecChangeSetError) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", "prmInvalid")
	m.Set("message", e.Message)
	return m
}

// SpecChangeCategoryLetters maps the categories as the operations write them,
// A to F, to the model's names.
func SpecChangeCategoryLetters() map[string]string {
	return map[string]string{"A": "aRequest", "B": "bInternal", "C": "cFeature",
		"D": "dFix", "E": "eCoreIdea", "F": "fDefect"}
}

// SpecChangeSources are the sources a change item comes from
// (`ChangeSource`).
func SpecChangeSources() []string {
	return []string{"request", "issue", "feature", "stage", "team"}
}

// csetLinkFields are the link prefixes and the form field each goes to, in
// order.
var csetLinkFields = [][2]string{
	{"FPE-", "features"}, {"FRE-", "requirements"}, {"TERQ-", "requirements"},
	{"SECRQ-", "requirements"}, {"ORRQ-", "requirements"}, {"STAGE-", "stages"},
}

// SpecChangeLinkFields maps the link prefixes to the form field each goes
// to: features, requirements, stages.
func SpecChangeLinkFields() map[string]string {
	out := map[string]string{}
	for _, p := range csetLinkFields {
		out[p[0]] = p[1]
	}
	return out
}

// SpecRemovableItemStatuses are the statuses an item may be removed in.
func SpecRemovableItemStatuses() []string { return []string{"proposed", "taken"} }

// SpecChangeSetOp is one operation on a change set: Op is `add`, `take`,
// `remove`, `drop` or `move`; the other fields are those the operation reads
// (nil when not given).
type SpecChangeSetOp struct {
	Op                                                      string
	Item, Todo, Category, Title, Source, Status, Reason, To *string
	Links                                                   []string
}

// SpecChangeSetOpFromJSON reads json (a *YamlMap) as an operation. Values
// are taken as written; what does not fit is refused when the operation is
// applied (`invalidOp`).
func SpecChangeSetOpFromJSON(json *YamlMap) SpecChangeSetOp {
	s := func(k string) *string {
		v := json.GetOr(k)
		if v == nil {
			return nil
		}
		t := csetDartString(v)
		return &t
	}
	op := ""
	if v := s("op"); v != nil {
		op = *v
	}
	var links []string
	switch l := json.GetOr("links").(type) {
	case []interface{}:
		links = []string{}
		for _, x := range l {
			links = append(links, csetDartString(x))
		}
	case nil:
		links = SplitReleaseList(nil)
	default:
		t := csetDartString(l)
		links = SplitReleaseList(&t)
	}
	return SpecChangeSetOp{Op: op, Item: s("item"), Todo: s("todo"), Category: s("category"),
		Title: s("title"), Source: s("source"), Links: links, Status: s("status"),
		Reason: s("reason"), To: s("to")}
}

// csetDartString is v as Dart's string interpolation writes it.
func csetDartString(v interface{}) string {
	switch t := v.(type) {
	case string:
		return t
	case bool:
		return strconv.FormatBool(t)
	case int:
		return strconv.Itoa(t)
	case nil:
		return "null"
	}
	return fmt.Sprint(v)
}

// ToJSON is the canonical JSON form (given fields only).
func (o SpecChangeSetOp) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("op", o.Op)
	opt := func(k string, v *string) {
		if v != nil {
			m.Set(k, *v)
		}
	}
	opt("item", o.Item)
	opt("todo", o.Todo)
	opt("category", o.Category)
	opt("title", o.Title)
	opt("source", o.Source)
	if len(o.Links) > 0 {
		m.Set("links", rfoldStrs(o.Links))
	}
	opt("status", o.Status)
	opt("reason", o.Reason)
	opt("to", o.To)
	return m
}

// SpecChangeSetOpResult is what one operation did, or why it was refused.
type SpecChangeSetOpResult struct {
	// Index is the operation's position in the list, from 0.
	Index int
	Op    string
	// Item is the item it wrote or concerned; nil when none.
	Item *string
	// Status is the item's status after the operation (`removed` for a
	// remove); nil when it was refused.
	Status *string
	// Confirm is what the planning review confirms: `fixSized`, `urgent`.
	Confirm []string
	// Refused is why it was refused; "" when it was not.
	Refused SpecChangeSetRefusalCode
	// Message is the refusal in words; nil when it was not refused.
	Message *string
}

// ToJSON is the canonical JSON form.
func (r SpecChangeSetOpResult) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("index", r.Index)
	m.Set("op", r.Op)
	m.Set("item", rfoldOpt(r.Item))
	m.Set("status", rfoldOpt(r.Status))
	m.Set("confirm", rfoldStrs(r.Confirm))
	if r.Refused == "" {
		m.Set("refused", nil)
	} else {
		ref := NewYamlMap()
		ref.Set("code", string(r.Refused))
		ref.Set("message", rfoldOpt(r.Message))
		m.Set("refused", ref)
	}
	return m
}

// SpecChangeSetResult is what ApplyChangeSetOps answers.
type SpecChangeSetResult struct {
	// Ops are every operation's result, in order.
	Ops []SpecChangeSetOpResult
	// Prm is the new `PRM` when every operation was applied; nil when one
	// was refused.
	Prm *SpecDocument
	// FeatureCheck is `run` with a Blueprint, else `notRun`.
	FeatureCheck string
}

// Applied reports whether every operation was applied.
func (r *SpecChangeSetResult) Applied() bool { return r.Prm != nil }

// Refusals are the refused operations.
func (r *SpecChangeSetResult) Refusals() []SpecChangeSetOpResult {
	out := []SpecChangeSetOpResult{}
	for _, o := range r.Ops {
		if o.Refused != "" {
			out = append(out, o)
		}
	}
	return out
}

// ToJSON is the canonical JSON form.
func (r *SpecChangeSetResult) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("applied", r.Applied())
	m.Set("featureCheck", r.FeatureCheck)
	ops := make([]interface{}, len(r.Ops))
	for i, o := range r.Ops {
		ops[i] = o.ToJSON()
	}
	m.Set("ops", ops)
	return m
}

type csetRefuse struct {
	code    SpecChangeSetRefusalCode
	message string
	item    *string
}

// ApplyChangeSetOps applies ops to the change set of the release document
// prm, in order and all or nothing: every operation is checked against the
// change set as the operations before it left it; when one is refused, the
// others are still checked and no document is answered. prm itself is never
// changed. `add` writes a new item with the next number after the highest id;
// `take` sets a proposed item taken; `remove` deletes a proposed or taken
// item; `drop` and `move` set an item from `specified` on dropped or moved
// with its reason. With blueprint (nil: none), links are resolved against
// its registries and a C item's features against the `PRM`'s dependency
// changes (`featureBlocked`). An error is a *SpecChangeSetError when prm
// holds no release.
func ApplyChangeSetOps(model *SpecModel, prm *SpecDocument, ops []SpecChangeSetOp,
	blueprint *SpecDocument) (*SpecChangeSetResult, error) {
	work := NewSpecDocument()
	work.LoadJSON(prm.ToJSON())

	read := func() (*SpecRelease, error) {
		docs := []SpecNamedDocument{{Name: "prm.tomspecs.yaml", Document: work}}
		if blueprint != nil {
			docs = append(docs, SpecNamedDocument{Name: "sbp.tomspecs.yaml", Document: blueprint})
		}
		set, err := NewSpecDocumentSet(model, docs)
		if err != nil {
			return nil, &SpecChangeSetError{Message: "the documents do not form a set: " + err.Error()}
		}
		r, err := ReadSpecRelease(set)
		if err != nil {
			return nil, err
		}
		if r == nil {
			return nil, &SpecChangeSetError{Message: "the release document holds no release (PRM)"}
		}
		return r, nil
	}

	declared := map[string][]string{}
	if blueprint != nil {
		declared = ReleaseRegistryIDs(model, []*SpecDocument{blueprint})
	}
	registries := map[string][]string{
		"features": relFeatureRegistry, "requirements": relRequirementRegistries, "stages": relStageRegistry,
	}

	if _, err := read(); err != nil {
		return nil, err
	}
	results := []SpecChangeSetOpResult{}
	refused := false
	str := func(s string) *string { return &s }
	for index, o := range ops {
		res, rf, err := func() (*SpecChangeSetOpResult, *csetRefuse, error) {
			release, err := read()
			if err != nil {
				return nil, nil, err
			}
			rel := release.Release
			if relIs(rel.Status, "released") || relIs(rel.Status, "withdrawn") {
				v := ""
				if rel.Version != nil {
					v = *rel.Version
				}
				return nil, &csetRefuse{SpecChangeSetRefusalReleaseClosed,
					"the release " + v + " is " + *rel.Status + ": its change set is closed", nil}, nil
			}
			if relIs(rel.Kind, "initial") {
				return nil, &csetRefuse{SpecChangeSetRefusalInitialDevelopment,
					"the initial development has no change set", nil}, nil
			}
			item := func() (*SpecChangeItem, *csetRefuse) {
				if o.Item == nil || *o.Item == "" {
					return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp, o.Op + " names no item", nil}
				}
				for k := range release.ChangeItems {
					if release.ChangeItems[k].ID == *o.Item {
						return &release.ChangeItems[k], nil
					}
				}
				return nil, &csetRefuse{SpecChangeSetRefusalUnknownItem,
					"no item of the change set is " + *o.Item, o.Item}
			}
			statusOf := func(i *SpecChangeItem) string {
				if i.Status == nil {
					return "without a status"
				}
				return *i.Status
			}
			switch o.Op {
			case "add":
				r, rf := csetAdd(o, index, release, work, declared, registries, blueprint != nil)
				return r, rf, nil
			case "take":
				i, rf := item()
				if rf != nil {
					return nil, rf, nil
				}
				if !relIs(i.Status, "proposed") {
					return nil, &csetRefuse{SpecChangeSetRefusalWrongStatus,
						i.ID + " is " + statusOf(i) + "; only a proposed item is taken", str(i.ID)}, nil
				}
				work.SetFormField(i.FormPath(), "status", "taken")
				return &SpecChangeSetOpResult{Index: index, Op: o.Op, Item: str(i.ID), Status: str("taken"),
					Confirm: csetConfirm(rel.Kind, i.Category)}, nil, nil
			case "remove":
				i, rf := item()
				if rf != nil {
					return nil, rf, nil
				}
				if !relContainsPtr(SpecRemovableItemStatuses(), i.Status) {
					return nil, &csetRefuse{SpecChangeSetRefusalWrongStatus,
						i.ID + " is " + statusOf(i) +
							"; only a proposed or taken item is removed (drop or move it instead)", str(i.ID)}, nil
				}
				work.RemoveListItem(i.Path)
				return &SpecChangeSetOpResult{Index: index, Op: o.Op, Item: str(i.ID), Status: str("removed"),
					Confirm: []string{}}, nil, nil
			case "drop", "move":
				i, rf := item()
				if rf != nil {
					return nil, rf, nil
				}
				reason := ""
				if o.Reason != nil {
					reason = strings.TrimSpace(*o.Reason)
				}
				if reason == "" {
					return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp,
						o.Op + " of " + i.ID + " gives no reason", str(i.ID)}, nil
				}
				to := ""
				if o.To != nil {
					to = strings.TrimSpace(*o.To)
				}
				if o.Op == "move" && !IsReleaseVersion(to) {
					shown := "none"
					if to != "" {
						shown = "\"" + to + "\""
					}
					return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp,
						"move of " + i.ID + " names no release version to move to (" + shown + ")", str(i.ID)}, nil
				}
				if !relContainsPtr(relChangedItemStatuses, i.Status) {
					verb := "moved"
					if o.Op == "drop" {
						verb = "dropped"
					}
					tail := ""
					if relContainsPtr(SpecRemovableItemStatuses(), i.Status) {
						tail = " (remove it instead)"
					}
					return nil, &csetRefuse{SpecChangeSetRefusalWrongStatus,
						i.ID + " is " + statusOf(i) + "; only an item from specified on is " + verb + tail,
						str(i.ID)}, nil
				}
				status := "moved"
				why := "to " + to + ": " + reason
				if o.Op == "drop" {
					status, why = "dropped", reason
				}
				work.SetFormField(i.FormPath(), "status", status)
				work.SetFormField(i.FormPath(), "statusReason", why)
				return &SpecChangeSetOpResult{Index: index, Op: o.Op, Item: str(i.ID), Status: str(status),
					Confirm: []string{}}, nil, nil
			}
			return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp,
				"\"" + o.Op + "\" is no operation (add, take, remove, drop, move)", o.Item}, nil
		}()
		if err != nil {
			return nil, err
		}
		if rf != nil {
			refused = true
			it := rf.item
			if it == nil {
				it = o.Item
			}
			msg := rf.message
			results = append(results, SpecChangeSetOpResult{Index: index, Op: o.Op, Item: it,
				Confirm: []string{}, Refused: rf.code, Message: &msg})
			continue
		}
		results = append(results, *res)
	}
	out := &SpecChangeSetResult{Ops: results, FeatureCheck: "run"}
	if blueprint == nil {
		out.FeatureCheck = "notRun"
	}
	if !refused {
		out.Prm = work
	}
	return out, nil
}

// csetConfirm is what the planning review confirms for an item of category
// in a release of kind.
func csetConfirm(kind, category *string) []string {
	out := []string{}
	if relIs(kind, "patch") && relIs(category, "aRequest") {
		out = append(out, "fixSized")
	}
	if relIs(kind, "emergency") {
		out = append(out, "urgent")
	}
	return out
}

var (
	csetTodoRef = regexp.MustCompile(`^[^/\s]+/[^/\s]+$`)
	csetItemID  = regexp.MustCompile(`^CHI-ITEM-([1-9][0-9]*)$`)
)

func csetAdd(o SpecChangeSetOp, index int, release *SpecRelease, work *SpecDocument,
	declared map[string][]string, registries map[string][]string, checkFeatures bool) (*SpecChangeSetOpResult, *csetRefuse) {
	trim := func(s *string) string {
		if s == nil {
			return ""
		}
		return strings.TrimSpace(*s)
	}
	quoted := func(s string) string {
		if s == "" {
			return "none"
		}
		return "\"" + s + "\""
	}
	todo := trim(o.Todo)
	if !csetTodoRef.MatchString(todo) {
		return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp,
			"add names no todo as <quest>/<id> (" + quoted(todo) + ")", nil}
	}
	title := trim(o.Title)
	if title == "" || strings.Contains(title, "\n") {
		return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp, "add of " + todo + " gives no title on one line", nil}
	}
	written := trim(o.Category)
	category, ok := SpecChangeCategoryLetters()[written]
	if !ok {
		if relContains(SpecChangeCategories(), written) {
			category, ok = written, true
		}
	}
	if !ok {
		return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp,
			"add of " + todo + " gives no category A to F (" + quoted(written) + ")", nil}
	}
	var source *string
	if o.Source != nil {
		s := strings.TrimSpace(*o.Source)
		source = &s
		if !relContains(SpecChangeSources(), s) {
			return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp,
				"the source \"" + s + "\" is none of " + strings.Join(SpecChangeSources(), ", "), nil}
		}
	}
	status := "proposed"
	if o.Status != nil {
		status = strings.TrimSpace(*o.Status)
	}
	if status != "proposed" && status != "taken" {
		return nil, &csetRefuse{SpecChangeSetRefusalInvalidOp,
			"an item is added proposed or taken, not \"" + status + "\"", nil}
	}

	kind := ""
	if release.Release.Kind != nil {
		kind = *release.Release.Kind
	}
	if _, ok := ReleaseCategoryCondition(kind, category); !ok {
		art := "a"
		if kind == "emergency" {
			art = "an"
		}
		return nil, &csetRefuse{SpecChangeSetRefusalKindRefusesCategory,
			art + " " + kind + " release takes no " + category + " item", nil}
	}
	for _, i := range release.ChangeItems {
		if relIs(i.Todo, todo) {
			id := i.ID
			return nil, &csetRefuse{SpecChangeSetRefusalTodoInSet,
				"the todo " + todo + " is " + i.ID + " of the change set already", &id}
		}
	}

	fields := []string{"features", "requirements", "stages"}
	byField := map[string][]string{"features": {}, "requirements": {}, "stages": {}}
	for _, raw := range o.Links {
		link := strings.TrimSpace(raw)
		field := ""
		for _, p := range csetLinkFields {
			if strings.HasPrefix(link, p[0]) {
				field = p[1]
				break
			}
		}
		if field == "" {
			return nil, &csetRefuse{SpecChangeSetRefusalUnknownLink,
				"the link \"" + link + "\" is no feature (FPE-), requirement (FRE-, TERQ-, SECRQ-, ORRQ-) or stage (STAGE-)", nil}
		}
		if checkFeatures {
			found := false
			for _, g := range registries[field] {
				if relContains(declared[g], link) {
					found = true
					break
				}
			}
			if !found {
				return nil, &csetRefuse{SpecChangeSetRefusalUnknownLink,
					"the link " + link + " is declared by no entry of " + strings.Join(registries[field], ", ") +
						" in the Blueprint", nil}
			}
		}
		if !relContains(byField[field], link) {
			byField[field] = append(byField[field], link)
		}
	}
	if checkFeatures && category == "cFeature" {
		planned := release.Release.PlannedRelease
		for _, f := range byField["features"] {
			for _, d := range release.DependencyChanges {
				if !relContains(d.NeededByFeatures, f) {
					continue
				}
				if DependencyChangeAvailable(d, planned) {
					continue
				}
				return nil, &csetRefuse{SpecChangeSetRefusalFeatureBlocked,
					"feature " + f + " needs " + d.ID + ", which is still unavailable for this release", nil}
			}
		}
	}

	highest := 0
	for _, i := range release.ChangeItems {
		if m := csetItemID.FindStringSubmatch(i.ID); m != nil {
			if n, err := strconv.Atoi(m[1]); err == nil && n > highest {
				highest = n
			}
		}
	}
	id := "CHI-ITEM-" + strconv.Itoa(highest+1)
	path, err := work.AddListItemWithSectionID(release.ChangeSetPath, id)
	if err != nil {
		var coll *SpecSectionIDCollision
		if !errors.As(err, &coll) {
			panic(err)
		}
		path = work.AddListItem(release.ChangeSetPath)
	}
	form := path + "/content"
	work.SetHeadline(path, title)
	work.SetFormField(form, "category", category)
	work.SetFormField(form, "todo", todo)
	if source != nil {
		work.SetFormField(form, "source", *source)
	}
	for _, k := range fields {
		if v := byField[k]; len(v) > 0 {
			work.SetFormField(form, k, strings.Join(v, ", "))
		}
	}
	work.SetFormField(form, "status", status)
	return &SpecChangeSetOpResult{Index: index, Op: o.Op, Item: &id, Status: &status,
		Confirm: csetConfirm(&kind, &category)}, nil
}
