package somruntime

// spec_derive_fields.go — DeriveFields: the derived places of one document,
// written (`tom_specs_model_rules.md` §9.7). A port of
// `tom_som_dart_runtime/lib/src/spec_derive_fields.dart` (and the TypeScript,
// JavaScript and Python `spec_derive_fields` modules); it applies the
// SpecLinkFix entries SpecLinkValidator collects.

import (
	"sort"
	"strings"
	"time"
)

// The kinds of SpecDeriveChange.
const (
	// SpecDeriveChangeValue: a value written.
	SpecDeriveChangeValue = "value"
	// SpecDeriveChangeRowAdded: a row added.
	SpecDeriveChangeRowAdded = "rowAdded"
	// SpecDeriveChangeRowRemoved: a row removed (under review: every value of
	// it proposed for deletion).
	SpecDeriveChangeRowRemoved = "rowRemoved"
)

// SpecDeriveChange is one place DeriveFields wrote.
type SpecDeriveChange struct {
	// Step is the step that wrote it: 1 (link ends and rows), 2 (derived
	// values, repeats, `@SameAs` copies), 3 (counts, products, ranks).
	Step int
	// Kind is SpecDeriveChangeValue, SpecDeriveChangeRowAdded or
	// SpecDeriveChangeRowRemoved.
	Kind string
	// Path is the value's path, or the row's.
	Path string
	// Field is the form field (KSpecHeadlineField for a headline), "" for
	// content and rows.
	Field string
	// OldValue is the value before (for a row, empty).
	OldValue string
	// NewValue is the value after (for a row, empty).
	NewValue string
}

// ToJSON is the canonical JSON form.
func (c SpecDeriveChange) ToJSON() map[string]any {
	out := map[string]any{"step": c.Step, "kind": c.Kind, "path": c.Path, "old": c.OldValue, "new": c.NewValue}
	if c.Field != "" {
		out["field"] = c.Field
	}
	return out
}

// SpecDeriveResult is what DeriveFields did.
type SpecDeriveResult struct {
	// Document is the document written: the one given, or its copy on a dry
	// run.
	Document *SpecDocument
	// Changes are every place written, in the order written.
	Changes []SpecDeriveChange
	// Unresolved is what it could not write, with the code: `unmarkable` (a
	// change it cannot mark exactly in a document under review, left as it
	// was), `derivedLookupMiss` (a lookup without exactly one row).
	Unresolved []SpecValidationError
	// Renamed are the list items it renumbered, old path → new: the document
	// ends with every list numbered `<list>-1 … <list>-n` (as its YAML reads
	// back), so an item that moved up after a removal, or a row it added, has
	// a new path. Changes and Unresolved name the new paths already; a caller
	// holding paths of its own carries them through this map. Not part of the
	// JSON form.
	Renamed map[string]string
	// Refusal is why the release write path (SpecDeriveOptions.Changes)
	// wrote nothing — a *SpecChangeRefusal, or the writer's error; nil
	// otherwise. Not part of the JSON form.
	Refusal error
}

// ToJSON is the canonical JSON form (the document as its stores).
func (r *SpecDeriveResult) ToJSON() map[string]any {
	changes := []any{}
	for _, c := range r.Changes {
		changes = append(changes, c.ToJSON())
	}
	return map[string]any{
		"changes":    changes,
		"unresolved": specValidationErrorsJSON(r.Unresolved),
		"document":   r.Document.ToJSON(),
	}
}

// SpecDeriveOptions are the options of DeriveFields.
type SpecDeriveOptions struct {
	// Marked writes every change as inline marks (SOM §11.9.3), for a
	// document under review, and reads values as proposed (pending marks
	// accepted); false writes plain values. The reference runtimes default it
	// to true.
	Marked bool
	// Author is the review member the marks are attributed to, "" for none.
	Author string
	// At is the change time the marks record, "" for now.
	At string
	// DryRun works on a copy of the document.
	DryRun bool
	// NoUnbackedRowProposals turns off what the reference runtimes'
	// `proposeUnbackedRows` (default true) does: a stored reference list
	// naming ids no source row gives keeps its value and gets the missing
	// rows proposed. With it set the value follows the rows, as after
	// Backfill has levelled the rows from the document that holds them.
	//
	// With it set no row is proposed, the value is left as it is and the
	// ids are listed in SpecDeriveResult.Unresolved (derivedValueUnbacked) —
	// except an id a row of Baseline gave: the caller removed that row, and
	// the value follows the rows.
	NoUnbackedRowProposals bool
	// Baseline (with NoUnbackedRowProposals) is the document before the
	// caller changed its rows; nil: none.
	Baseline *SpecDocument
	// Scope (non-nil) are the paths at or below which places are written,
	// the derived numbers included; a derivation outside stays as it is.
	// nil: everywhere.
	Scope []string
	// ReadProposed is whether values holding pending review marks are read
	// with the marks accepted (as proposed), else with them rejected; nil
	// (the default): as Marked says.
	ReadProposed *bool
	// Changes is a release in work (SOM §11.9.3, *Release change marks*), or
	// nil: the derivation runs plain on the release's view of the document
	// (SpecReleaseView), reading the review marks still pending as proposed,
	// and every change is written as release change marks of the context's
	// items (SpecChangeWriter.Adopt); Marked and Author then do not apply (At
	// still dates generated ids). A place that follows the revision history is
	// written plain instead.
	Changes *SpecChangeContext
}

// readProposed is whether options read pending marks as proposed.
func (o SpecDeriveOptions) readProposed() bool {
	if o.ReadProposed != nil {
		return *o.ReadProposed
	}
	return o.Marked
}

// DeriveFields recomputes the derived places of doc (`tom_specs_model_rules.md`
// §9.7) in three steps, each reading the result of the one before:
//
//  1. the missing `inverseOf` ends inside the document, the missing
//     `@ExtractsLinks` rows in `generate` mode, and the stale generated rows
//     removed (a link row left with no value at all goes too);
//  2. `@DerivedFrom` values and lists, `@SummaryOf` `repeats`, and every
//     `@SameAs` copy from its holder;
//  3. `countOf`, `productOf` and `rankOf`.
//
// Then each `@SameAs` copy's lists take their holder's order, and the
// document's lists are numbered `<list>-1 … <list>-n`, so the result is the
// document its YAML reads back as (SOM §12); the paths it reports are the new
// ones, and SpecDeriveResult.Renamed maps the old.
//
// With options.Marked (a document under review) every change is written as
// inline marks attributed to options.Author at options.At, and values are read
// as proposed (pending marks accepted); without it values are written plain.
// A change it cannot mark exactly is left as it was and listed as
// `unmarkable`. It never writes another document. A second run right after the
// first writes nothing. options.DryRun works on a copy.
func DeriveFields(model *SpecModel, doc *SpecDocument, options SpecDeriveOptions) *SpecDeriveResult {
	target := doc
	if options.DryRun {
		target = NewSpecDocument()
		target.LoadJSON(doc.ToJSON())
	}
	if options.Changes != nil {
		r, err := deriveInRelease(model, target, options)
		if err != nil {
			return &SpecDeriveResult{Document: target, Changes: []SpecDeriveChange{},
				Unresolved: []SpecValidationError{}, Refusal: err}
		}
		return r
	}
	d := &specDeriver{
		model:           model,
		doc:             target,
		marked:          options.Marked,
		readProposed:    options.readProposed(),
		author:          options.Author,
		at:              options.At,
		changes:         []SpecDeriveChange{},
		unresolved:      []SpecValidationError{},
		unresolvedKeys:  map[string]bool{},
		proposeUnbacked: !options.NoUnbackedRowProposals,
		scope:           options.Scope,
	}
	if options.Baseline != nil && options.NoUnbackedRowProposals {
		d.baselineValues = NewSpecLinkValidator(model, options.Baseline, options.readProposed()).Run().DerivedValues
	}
	var clock func() string
	if options.At != "" {
		at := options.At
		clock = func() string { return at }
	}
	d.api = NewSpecReviewAnnotationsWithClock(target, "", clock)
	d.run()
	renamed := d.renumber()
	changes, unresolved := d.changes, d.unresolved
	if len(renamed) > 0 {
		changes = make([]SpecDeriveChange, len(d.changes))
		for i, c := range d.changes {
			c.Path = specRenamedPath(renamed, c.Path)
			changes[i] = c
		}
		unresolved = make([]SpecValidationError, len(d.unresolved))
		for i, e := range d.unresolved {
			e.Path = specRenamedPath(renamed, e.Path)
			unresolved[i] = e
		}
	}
	return &SpecDeriveResult{Document: target, Changes: changes, Unresolved: unresolved, Renamed: renamed}
}

type specDeriver struct {
	model          *SpecModel
	doc            *SpecDocument
	marked         bool
	readProposed   bool
	author         string
	at             string
	api            *SpecReviewAnnotations
	changes        []SpecDeriveChange
	unresolved     []SpecValidationError
	unresolvedKeys map[string]bool
	// proposeUnbacked: see SpecDeriveOptions.NoUnbackedRowProposals.
	proposeUnbacked bool
	// baselineValues are the derived values of SpecDeriveOptions.Baseline,
	// by `<path>#<field>`.
	baselineValues map[string]string
	// scope: see SpecDeriveOptions.Scope; nil: everywhere.
	scope []string
}

func (d *specDeriver) inScope(path string) bool {
	if d.scope == nil {
		return true
	}
	for _, s := range d.scope {
		if path == s || strings.HasPrefix(path, s+"/") {
			return true
		}
	}
	return false
}

func (d *specDeriver) check() *SpecLinkValidator {
	v := NewSpecLinkValidator(d.model, d.doc, d.readProposed)
	v.ProposeUnbackedRows = d.proposeUnbacked
	v.BaselineValues = d.baselineValues
	return v.Run()
}

func (d *specDeriver) run() {
	// Step 1: link ends and rows. Removals first, so a row removed and a row
	// added for the same id do not cancel out.
	v := d.check()
	var step1 []SpecLinkFix
	for _, f := range v.Fixes {
		if f.Step == 1 {
			step1 = append(step1, f)
		}
	}
	for _, f := range step1 {
		if f.Kind == SpecLinkFixRemoveRow && d.inScope(f.Path) {
			d.removeRow(1, f.Path, f.Empty)
		}
	}
	for _, f := range step1 {
		if f.Kind != SpecLinkFixRemoveRow {
			d.apply(f, v)
		}
	}
	// A row step 1 added may need rows of its own — the other end of a
	// symmetric row proposed for an unbacked derived id: the additions again
	// until nothing moves. Removals are not repeated: a row whose values are
	// proposed for deletion reads as empty and must stay for the review.
	for round := 0; round < 4; round++ {
		before := len(d.changes)
		v = d.check()
		for _, f := range v.Fixes {
			if f.Step == 1 && f.Kind != SpecLinkFixRemoveRow {
				d.apply(f, v)
			}
		}
		if len(d.changes) == before {
			break
		}
	}

	// Step 2: derived values and lists, then (reading them) the repeats and
	// the copies; again until nothing moves, which DERIVE-ACYCLIC bounds.
	for i := 0; i < 4; i++ {
		v = d.check()
		before := len(d.changes)
		for _, f := range v.Fixes {
			if f.Step == 2 && f.Kind != SpecLinkFixCopy {
				d.apply(f, v)
			}
		}
		v = d.check()
		for _, f := range v.Fixes {
			if f.Kind == SpecLinkFixCopy {
				d.apply(f, v)
			}
		}
		if len(d.changes) == before {
			break
		}
	}
	for _, e := range v.Errors {
		if e.Code == SpecValidationCodeDerivedLookupMiss ||
			(!d.proposeUnbacked && e.Code == SpecValidationCodeDerivedValueUnbacked && d.inScope(e.Path)) {
			d.addUnresolved(e)
		}
	}

	// Step 3: counts, products, ranks.
	for _, n := range SpecDerivedNumbers(d.model, d.doc, d.readProposed) {
		if !d.inScope(n.Path) {
			continue
		}
		d.write(3, n.Path, n.Field, n.Value)
	}
}

// renumber puts each `@SameAs` copy's lists in its holder's order and numbers
// the document's lists positionally, when it changed anything or a copy's
// order differs; it answers the item paths renamed.
func (d *specDeriver) renumber() map[string]string {
	doc := d.doc
	refl := NewSpecReflection(d.model)
	orders := map[string][]string{}
	isItem := func(path string) bool {
		dash := strings.LastIndex(path, "-")
		return dash > 0 && indexOf(doc.ListItems(path[:dash]), path) >= 0
	}
	for _, pair := range d.check().sameAsPairs() {
		cp, holder := pair[0], pair[1]
		// A copy's list → its holder's list, matching items by id on the way.
		holderOf := func(copyList string) (string, bool) {
			c, h := cp, holder
			for _, seg := range strings.Split(copyList[len(cp)+1:], "/") {
				c = c + "/" + seg
				if !isItem(c) {
					h = h + "/" + seg
					continue
				}
				id := specItemID(refl, doc, c)
				lst := h + "/" + seg[:strings.LastIndex(seg, "-")]
				match := ""
				for _, i := range doc.ListItems(lst) {
					if specItemID(refl, doc, i) == id {
						match = i
						break
					}
				}
				if match == "" {
					return "", false
				}
				h = match
			}
			return h, true
		}
		for _, lst := range doc.ListPaths() {
			if !strings.HasPrefix(lst, cp+"/") {
				continue
			}
			theirs, ok := holderOf(lst)
			if !ok {
				continue
			}
			rank := map[string]int{}
			for i, item := range doc.ListItems(theirs) {
				rank[specItemID(refl, doc, item)] = i
			}
			items := doc.ListItems(lst)
			rankOf := func(item string) int {
				if r, ok := rank[specItemID(refl, doc, item)]; ok {
					return r
				}
				return len(rank)
			}
			order := append([]string{}, items...)
			sort.SliceStable(order, func(a, b int) bool { return rankOf(order[a]) < rankOf(order[b]) })
			for i, x := range order {
				if x != items[i] {
					orders[lst] = order
					break
				}
			}
		}
	}
	if len(d.changes) == 0 && len(orders) == 0 {
		return map[string]string{}
	}
	return specRenumberLists(d.model, doc, orders)
}

func (d *specDeriver) addUnresolved(e SpecValidationError) {
	key := e.Code + " " + e.Path + " " + e.Message
	if !d.unresolvedKeys[key] {
		d.unresolvedKeys[key] = true
		d.unresolved = append(d.unresolved, e)
	}
}

// --- the writes ---------------------------------------------------------------

// specGetValue is the value at path / field of doc ("" content,
// KSpecHeadlineField a headline), "" when unset.
func specGetValue(doc *SpecDocument, path, field string) string {
	switch field {
	case KSpecHeadlineField:
		return doc.HeadlineOr(path)
	case "":
		return doc.ContentOr(path)
	}
	return doc.FormFieldOr(path, field)
}

// specSetValue writes value at path / field of doc ("" clears it).
func specSetValue(doc *SpecDocument, path, field, value string) {
	switch field {
	case KSpecHeadlineField:
		doc.SetHeadline(path, value)
	case "":
		doc.SetContent(path, value)
	default:
		doc.SetFormField(path, field, value)
	}
}

// write writes value at path / field: plainly, or marked against the value
// there (compared from its original, so a change already proposed is not
// proposed again).
func (d *specDeriver) write(step int, path, field, value string) {
	current := specGetValue(d.doc, path, field)
	if !d.marked {
		reading := current
		if d.readProposed {
			reading = ApplyInlineMarksText(current, true)
		}
		if strings.TrimSpace(reading) == strings.TrimSpace(value) {
			return
		}
		specSetValue(d.doc, path, field, value)
	} else {
		if strings.TrimSpace(ApplyInlineMarksText(current, true)) == strings.TrimSpace(value) {
			return
		}
		original := ApplyInlineMarksText(current, false)
		if !MarkChangeText(original, value).Exact {
			what := "the content"
			if field != "" {
				what = "form field \"" + field + "\""
			}
			d.addUnresolved(SpecValidationError{
				Path: path,
				Code: SpecValidationCodeUnmarkable,
				Message: what + " would become \"" + value + "\", a change that cannot " +
					"be marked exactly; it is left for the agent",
			})
			return
		}
		if _, err := d.api.SetMarked(path, field, value, d.author, d.at); err != nil {
			panic(err)
		}
	}
	if now := specGetValue(d.doc, path, field); now != current {
		d.changes = append(d.changes, SpecDeriveChange{
			Step: step, Kind: SpecDeriveChangeValue, Path: path, Field: field,
			OldValue: current, NewValue: now,
		})
	}
}

// specAddItem appends an item to lst, with the section id id unless it is
// nil; a colliding id panics (the reference runtimes raise).
func specAddItem(doc *SpecDocument, lst string, id *string) string {
	if id == nil {
		return doc.AddListItem(lst)
	}
	item, err := doc.AddListItemWithSectionID(lst, *id)
	if err != nil {
		panic(err)
	}
	return item
}

func (d *specDeriver) addRow(step int, lst string, keys []string, values map[string]string) {
	item := specAddItem(d.doc, lst, d.newID(lst))
	d.changes = append(d.changes, SpecDeriveChange{Step: step, Kind: SpecDeriveChangeRowAdded, Path: item})
	for _, k := range keys {
		rel, field := k, ""
		if hash := strings.Index(k, "#"); hash >= 0 {
			rel, field = k[:hash], k[hash+1:]
		}
		d.write(step, item+"/"+rel, field, values[k])
	}
	d.reportRequiredGaps(item)
}

// reportRequiredGaps lists the required fields of a row it added that no
// source gives in unresolved (`missingRequiredField`), so the agent fills them
// rather than the row failing the required-fields check unexplained.
func (d *specDeriver) reportRequiredGaps(item string) {
	refl := NewSpecReflection(d.model)
	for _, form := range sortedCopy(d.doc.FormPaths()) {
		if !strings.HasPrefix(form, item+"/") {
			continue
		}
		res := refl.Resolve(form)
		if res == nil || res.Field == nil {
			continue
		}
		for _, ff := range res.Field.FormFields {
			if !ff.Required {
				continue
			}
			if v, _ := d.doc.FormField(form, ff.Name); strings.TrimSpace(v) != "" {
				continue
			}
			d.addUnresolved(SpecValidationError{
				Path: form,
				Code: SpecValidationCodeMissingRequiredField,
				Message: "form field \"" + ff.Name + "\" is required, but no source gives it " +
					"for the row deriveFields added: fill it",
			})
		}
	}
}

// newID is the id a row added to lst stores: the list's generated id
// (`<prefix><two-letter date><n>`, dated d.at, else today), which no position
// can mean — an anonymous item would take the positional id
// `<prefix><position>`, which a sibling may store already and which a later
// insert moves; nil for a list without a section-id pattern.
func (d *specDeriver) newID(lst string) *string {
	refl := NewSpecReflection(d.model)
	res := refl.Resolve(lst)
	if res == nil || res.Field == nil || res.Field.SectionIDPattern == "" {
		return nil
	}
	date := time.Now()
	if len(d.at) >= 10 {
		if t, err := time.Parse("2006-01-02", d.at[:10]); err == nil {
			date = t
		}
	}
	var ids []string
	for _, i := range d.doc.ListItems(lst) {
		ids = append(ids, specItemID(refl, d.doc, i))
	}
	id := GenerateListItemSectionID(res.Field.SectionIDPattern, int(date.Month()), date.Day(), ids)
	return &id
}

func (d *specDeriver) removeRow(step int, row string, empty bool) {
	if !d.marked || empty {
		if !d.doc.RemoveListItem(row) {
			return
		}
		d.changes = append(d.changes, SpecDeriveChange{Step: step, Kind: SpecDeriveChangeRowRemoved, Path: row})
		return
	}
	// Under review: every value of the row is proposed for deletion; once
	// accepted, the empty row goes with the next run.
	before := len(d.changes)
	under := func(p string) bool { return p == row || strings.HasPrefix(p, row+"/") }
	for _, p := range sortedCopy(d.doc.ContentPaths()) {
		if under(p) {
			d.write(step, p, "", "")
		}
	}
	for _, p := range sortedCopy(d.doc.FormPaths()) {
		if !under(p) {
			continue
		}
		for _, f := range sortedCopy(d.doc.FormFieldNames(p)) {
			d.write(step, p, f, "")
		}
	}
	if len(d.changes) > before {
		removed := SpecDeriveChange{Step: step, Kind: SpecDeriveChangeRowRemoved, Path: row}
		d.changes = append(d.changes[:before], append([]SpecDeriveChange{removed}, d.changes[before:]...)...)
	}
}

func (d *specDeriver) apply(f SpecLinkFix, v *SpecLinkValidator) {
	if !d.inScope(f.Path) {
		return
	}
	switch f.Kind {
	case SpecLinkFixSet:
		d.write(f.Step, f.Path, f.Field, f.Value)
	case SpecLinkFixAppend:
		ids := SpecLinkIDs(v.FormValue(f.Path, f.Field))
		if containsString(ids, f.Value) {
			return
		}
		d.write(f.Step, f.Path, f.Field, strings.Join(append(ids, f.Value), ", "))
	case SpecLinkFixAddRow:
		d.addRow(f.Step, f.Path, f.OrderedValueKeys(), f.Values)
	case SpecLinkFixRemoveRow:
		d.removeRow(f.Step, f.Path, f.Empty)
	case SpecLinkFixList:
		d.applyList(f, v)
	case SpecLinkFixCopy:
		d.applyCopy(f.Path, f.Holder, v)
	}
}

// applyList makes the list hold one element per wanted tuple: elements
// matching no tuple removed, tuples matching no element added.
func (d *specDeriver) applyList(f SpecLinkFix, v *SpecLinkValidator) {
	places := f.OrderedTupleKeys()
	key := func(t map[string]string) string {
		parts := make([]string, 0, len(places))
		for _, p := range places {
			parts = append(parts, t[p])
		}
		return strings.Join(parts, " | ")
	}
	var wanted []string
	for _, t := range f.Tuples {
		wanted = append(wanted, key(t))
	}
	var keep []string
	removeFirst := func(list []string, k string) ([]string, bool) {
		for i, x := range list {
			if x == k {
				return append(list[:i:i], list[i+1:]...), true
			}
		}
		return list, false
	}
	for _, el := range d.doc.ListItems(f.Path) {
		t := map[string]string{}
		for _, p := range places {
			t[p] = v.PlaceValue(p, el)
		}
		k := key(t)
		var found bool
		if wanted, found = removeFirst(wanted, k); found {
			keep = append(keep, k)
		} else {
			d.removeRow(2, el, false)
		}
	}
	for _, t := range f.Tuples {
		k := key(t)
		var found bool
		if keep, found = removeFirst(keep, k); found {
			continue
		}
		values := map[string]string{}
		var keys []string
		probe := f.Path + "-0"
		for _, p := range places {
			r := v.At(p, probe)
			if r == nil {
				continue
			}
			rel := tailFrom(r.Path, len(probe)+1)
			if r.Field() != "" {
				rel = rel + "#" + r.Field()
			}
			linkPutOrdered(values, &keys, rel, t[p])
		}
		d.addRow(2, f.Path, keys, values)
	}
}

// applyCopy fills the copy at copyPath from its holder: every value and
// element the holder has and the copy lacks. A value the copy holds already,
// and an element only the copy holds, stay as they are.
func (d *specDeriver) applyCopy(copyPath, holder string, v *SpecLinkValidator) {
	theirs := v.Subtree(holder)
	mine := v.Subtree(copyPath)
	doc := d.doc

	pathIn := func(rel string, create bool) (string, bool) {
		cur := copyPath
		if rel == "" {
			return cur, true
		}
		for _, seg := range strings.Split(rel, "/") {
			bracket := strings.Index(seg, "[")
			if bracket < 0 {
				cur = cur + "/" + seg
				continue
			}
			lst := cur + "/" + seg[:bracket]
			id := seg[bracket+1 : len(seg)-1]
			found := ""
			for _, i := range doc.ListItems(lst) {
				if v.ItemID(i) == id {
					found = i
					break
				}
			}
			switch {
			case found != "":
				cur = found
			case !create:
				return "", false
			default:
				cur = specAddItem(doc, lst, &id)
				v.ItemIDs[cur] = id
				d.changes = append(d.changes, SpecDeriveChange{Step: 2, Kind: SpecDeriveChangeRowAdded, Path: cur})
			}
		}
		return cur, true
	}

	split := func(key string) (string, string, bool) {
		body := key[2:]
		switch key[0] {
		case 'f':
			hash := strings.Index(body, "#")
			return body[:hash], body[hash+1:], true
		case 'c':
			return body, "", true
		case 'h':
			return body, KSpecHeadlineField, true
		}
		return "", "", false
	}

	sortedKeys := func(m map[string]SpecSubtreeValue) []string {
		out := make([]string, 0, len(m))
		for k := range m {
			out = append(out, k)
		}
		sort.Strings(out)
		return out
	}

	// The copy is filled, never overwritten: a place it holds a value at, or
	// an element only it holds, may be the newer side (the Blueprint ahead of
	// its holder); the validator reports it (`sameAsMismatch`).
	for _, k := range sortedKeys(theirs) {
		if strings.HasPrefix(k, "i:") {
			pathIn(k[2:], true)
			continue
		}
		if _, held := mine[k]; held {
			continue
		}
		rel, field, ok := split(k)
		if !ok {
			continue
		}
		path, ok := pathIn(rel, true)
		if !ok {
			continue
		}
		d.write(2, path, field, theirs[k].Value)
	}
}

// deriveInRelease is DeriveFields with SpecDeriveOptions.Changes: the release
// write path.
func deriveInRelease(model *SpecModel, target *SpecDocument, options SpecDeriveOptions) (*SpecDeriveResult, error) {
	writer, err := NewSpecChangeWriter(target, *options.Changes, model, nil, nil)
	if err != nil {
		return nil, err
	}
	before := SpecReleaseView(target, model, nil)
	view := NewSpecDocument()
	view.LoadJSON(before.ToJSON())
	proposed := true
	plain := SpecDeriveOptions{
		Marked:                 false,
		ReadProposed:           &proposed,
		At:                     options.At,
		NoUnbackedRowProposals: options.NoUnbackedRowProposals,
		Baseline:               options.Baseline,
		Scope:                  options.Scope,
	}
	r := DeriveFields(model, view, plain)
	// A place that follows the revision history (a lookup with `newest`, the
	// header's version, date and author) is written plain: the revision entry
	// it follows is the change of record.
	lv := NewSpecLinkValidator(model, view, true).Run()
	for _, c := range r.Changes {
		if c.Field == "" || !lv.HistoryPlaces[c.Path+"#"+c.Field] {
			continue
		}
		v := view.FormFieldOr(c.Path, c.Field)
		target.SetFormField(c.Path, c.Field, v)
		before.SetFormField(c.Path, c.Field, v)
	}
	if len(r.Changes) > 0 || len(r.Renamed) > 0 {
		if err := writer.Adopt(view, before, r.Renamed); err != nil {
			return nil, err
		}
	}
	return &SpecDeriveResult{Document: target, Changes: r.Changes, Unresolved: r.Unresolved, Renamed: r.Renamed}, nil
}
