package somruntime

// spec_backfill.go — Backfill: the accepted end state of the Phase 3
// documents, carried into the Blueprint (DP-part-operations-2). A port of
// `tom_som_dart_runtime/lib/src/spec_backfill.dart` (a `part of`
// `spec_document_set.dart` there; and the TypeScript, JavaScript and Python
// `spec_backfill` modules); it reads the comparison internals of SpecSetCheck.

import (
	"sort"
	"strconv"
	"strings"
	"time"
)

// Why Backfill refuses a set.
const (
	// SpecBackfillSetHasMarks: a document holds an inline mark or an
	// annotation block.
	SpecBackfillSetHasMarks = "setHasMarks"
	// SpecBackfillNoBlueprint: the set has no Blueprint.
	SpecBackfillNoBlueprint = "noBlueprint"
)

// The kinds of SpecBackfillChange.
const (
	// SpecBackfillChangeValue: a value written or cleared.
	SpecBackfillChangeValue = "value"
	// SpecBackfillChangeElementAdded: an element added.
	SpecBackfillChangeElementAdded = "elementAdded"
	// SpecBackfillChangeElementRemoved: an element removed.
	SpecBackfillChangeElementRemoved = "elementRemoved"
	// SpecBackfillChangeRevision: the history entry.
	SpecBackfillChangeRevision = "revision"
	// SpecBackfillChangeDerived: a derived place rewritten.
	SpecBackfillChangeDerived = "derived"
)

// The reasons of SpecBackfillLeft besides a finding's resolution.
const (
	// SpecBackfillLeftHeldHere: the Blueprint holds the value: the agent
	// corrects the Phase 3 document.
	SpecBackfillLeftHeldHere = "heldHere"
	// SpecBackfillLeftMayBeAdded: under `subset`, not carried in.
	SpecBackfillLeftMayBeAdded = "mayBeAdded"
)

// SpecBackfillError is why Backfill refuses a set.
type SpecBackfillError struct {
	// Code is SpecBackfillSetHasMarks or SpecBackfillNoBlueprint.
	Code string
	// Places are the places holding marks, in document order.
	Places []SpecSyncPlace
	// Message is the prose for the reader.
	Message string
}

// Error implements the error interface.
func (e *SpecBackfillError) Error() string {
	return "SpecBackfillError(" + e.Code + "): " + e.Message
}

// ToJSON is the canonical JSON form (no message).
func (e *SpecBackfillError) ToJSON() map[string]any {
	places := []any{}
	for _, p := range e.Places {
		places = append(places, p.ToJSON())
	}
	return map[string]any{"code": e.Code, "places": places}
}

// SpecBackfillChange is one place Backfill wrote in the Blueprint.
type SpecBackfillChange struct {
	// Pair is the pair the change belongs to; empty for the revision entry
	// and the derived places written after it.
	Pair string
	// Kind is a SpecBackfillChange kind constant.
	Kind string
	// Path is the value's path, or the element's.
	Path string
	// Field is the form field (KSpecHeadlineField for a headline), "" for
	// content and elements.
	Field string
	// OldValue is the value before (for an element, its id before).
	OldValue string
	// NewValue is the value after (for an element, its id after).
	NewValue string
}

// ToJSON is the canonical JSON form.
func (c SpecBackfillChange) ToJSON() map[string]any {
	out := map[string]any{"pair": c.Pair, "kind": c.Kind, "path": c.Path, "old": c.OldValue, "new": c.NewValue}
	if c.Field != "" {
		out["field"] = c.Field
	}
	return out
}

// SpecBackfillLeft is a finding Backfill left, with the reason.
type SpecBackfillLeft struct {
	// Finding is the finding.
	Finding SpecSyncFinding
	// Reason is SpecBackfillLeftHeldHere, SpecBackfillLeftMayBeAdded, or the
	// finding's resolution (`agent`, `info`).
	Reason string
}

// ToJSON is the canonical JSON form.
func (l SpecBackfillLeft) ToJSON() map[string]any {
	return map[string]any{"finding": l.Finding.ToJSON(), "reason": l.Reason}
}

// SpecBackfillResult is what Backfill did.
type SpecBackfillResult struct {
	// Blueprint is the Blueprint written: the set's own, or its copy on a dry
	// run.
	Blueprint *SpecDocument
	// Changes are every place written, in the order written.
	Changes []SpecBackfillChange
	// Left are every finding in scope it did not resolve, with the reason.
	Left []SpecBackfillLeft
	// Renamed are the list items the closing derivation renumbered, old path
	// → new (empty: none). Not part of the JSON form.
	Renamed map[string]string
}

// ToJSON is the canonical JSON form (the Blueprint as its stores).
func (r *SpecBackfillResult) ToJSON() map[string]any {
	changes := []any{}
	for _, c := range r.Changes {
		changes = append(changes, c.ToJSON())
	}
	left := []any{}
	for _, l := range r.Left {
		left = append(left, l.ToJSON())
	}
	return map[string]any{"changes": changes, "left": left, "blueprint": r.Blueprint.ToJSON()}
}

// SpecBackfillOptions are the options of Backfill.
type SpecBackfillOptions struct {
	// Pairs (non-nil) keeps those pairs (by section id) only.
	Pairs []string
	// Path (non-empty) keeps the findings at or below this Blueprint path.
	Path string
	// DryRun writes a copy of the Blueprint.
	DryRun bool
	// Author is the revision entry's author, "" for the newest entry's (the
	// document's author stays the document's).
	Author string
	// Date is the revision entry's date, "" for today.
	Date string
	// Changes is a release in work (SOM §11.9.3, *Release change marks*), or
	// nil: the run works on the release's view of the set, and what it writes
	// into the Blueprint is written as release change marks of the context's
	// items (SpecChangeWriter.Adopt).
	Changes *SpecChangeContext
}

// Backfill carries the end state of the Phase 3 documents into the
// Blueprint, as plain values (DP-part-operations-2): for every shared place
// whose holder is the Phase 3 document, the holder's value — a differing or
// missing value written, a value the Phase 3 document emptied cleared, an
// element only in the Phase 3 document added (with its stored section id,
// after its nearest preceding neighbour the Blueprint holds, or first), an
// element only in the Blueprint removed (DP-part-operations-3).
//
// It leaves `detailOnly` places, a `heldHere` place the documents disagree on,
// an element that under `subset` may be added, and every finding across two
// documents: each is listed in SpecBackfillResult.Left with the reason.
//
// It refuses a set holding any inline mark or annotation block
// (*SpecBackfillError, `setHasMarks`, the places named). It writes only the
// Blueprint; when it changed anything it adds one entry to the Blueprint's
// revision history (the `RVENT` list) naming the pairs, and rewrites the
// Blueprint's derived places (DeriveFields, plain). A second run right after
// the first writes nothing.
//
// The Phase 3 documents are compared as derived: each a copy with its derived
// places derived and its `inverseOf` ends completed across the set (an end
// whose other end another Phase 3 document holds gets the id that end names),
// as the Blueprint, which holds both ends in one document, derives them after
// the write. The documents themselves are not changed; the links across two
// documents are still listed as left, read in the documents as they are.
func Backfill(set *SpecDocumentSet, options SpecBackfillOptions) (*SpecBackfillResult, error) {
	if options.Changes != nil {
		return backfillInRelease(set, options)
	}
	scope := pairScope(options.Pairs)
	bpName, ok := set.NameOf(set.BlueprintRoot)
	if !ok {
		return nil, &SpecBackfillError{Code: SpecBackfillNoBlueprint, Places: []SpecSyncPlace{},
			Message: "the set holds no Blueprint"}
	}
	refl := set.Refl

	// No review in progress.
	marked := []SpecSyncPlace{}
	for _, name := range set.Names() {
		doc := set.Get(name)
		rootType := set.RootOf(name)
		root := ""
		for _, r := range refl.Model.Roots {
			if r.Type == rootType {
				root = refl.RootSegment(r)
				break
			}
		}
		seen := map[string]bool{}
		for _, a := range NewSpecReviewAnnotations(doc, "").List() {
			field := ""
			if a.Field != nil {
				field = *a.Field
			}
			k := a.Path + "#" + field
			if seen[k] {
				continue
			}
			seen[k] = true
			marked = append(marked, SpecSyncPlace{Document: name, Root: root, Path: a.Path, Field: field})
		}
	}
	if len(marked) > 0 {
		return nil, &SpecBackfillError{
			Code:   SpecBackfillSetHasMarks,
			Places: marked,
			Message: "the set holds " + strconv.Itoa(len(marked)) + " value(s) with inline marks or " +
				"annotation blocks; backfill carries the end state of an accepted " +
				"review, so decide them first",
		}
	}

	bpDoc := set.Get(bpName)
	target := bpDoc
	if options.DryRun {
		target = NewSpecDocument()
		target.LoadJSON(bpDoc.ToJSON())
	}
	// The Blueprint is compared with the Phase 3 documents as derived: the
	// Blueprint's own derivation, run after the write, would otherwise put
	// back what the comparison removed, and every run would undo the one
	// before.
	// The run's date: the revision entry's day, and the date every derivation
	// of the run writes into the ids it generates.
	date := options.Date
	if date == "" {
		date = time.Now().Format("2006-01-02")
	}
	derived, err := derivedPhase3(set, bpName, date)
	if err != nil {
		return nil, err
	}
	c := NewSpecSetCheck(derived)
	index := 0
	for _, p := range derived.Pairs() {
		if scope == nil || scope[p.SectionID] {
			c.ComparePair(p, index)
		}
		index++
	}
	c.CompareLinkRows(scope, index)
	index++
	// The links across two documents are the agent's; they are listed as
	// left, read in the documents as they are.
	cross := NewSpecSetCheck(set)
	cross.CrossChecks(scope, index)
	c.Out = append(c.Out, cross.Out...)
	sort.SliceStable(c.Out, func(i, j int) bool {
		a, b := c.Out[i], c.Out[j]
		if a.Order != b.Order {
			return a.Order < b.Order
		}
		if a.Key != b.Key {
			return a.Key < b.Key
		}
		return SpecSyncCodeIndex(a.Finding.Code) < SpecSyncCodeIndex(b.Finding.Code)
	})

	inScope := func(f SpecSyncFinding) bool {
		return options.Path == "" || f.Blueprint.Path == options.Path ||
			strings.HasPrefix(f.Blueprint.Path, options.Path+"/")
	}

	// The Blueprint before the run: an id a derived list loses because the
	// run removed its row follows the rows; any other stays and is reported.
	baseline := NewSpecDocument()
	baseline.LoadJSON(target.ToJSON())
	w := &specBackfill{set: derived, doc: target, name: bpName, changes: []SpecBackfillChange{}, pairs: map[string]bool{}}
	var renamed map[string]string
	left := []SpecBackfillLeft{}
	var apply []SpecSetFound
	for _, o := range c.Out {
		f := o.Finding
		if !inScope(f) {
			continue
		}
		if f.Resolution == SpecSyncResolutionBackfill {
			apply = append(apply, o)
			continue
		}
		reason := f.Resolution
		switch {
		case f.Holder == SpecSyncHolderBlueprint:
			reason = SpecBackfillLeftHeldHere
		case f.Code == SpecSyncCodeSharedElementMayBeAdded:
			reason = SpecBackfillLeftMayBeAdded
		}
		left = append(left, SpecBackfillLeft{Finding: f, Reason: reason})
	}
	w.apply(apply)
	if len(w.changes) > 0 {
		w.revisionEntry(options.Author, date)
		// The rows were just levelled from the document that holds them: no
		// row is proposed for a derived reference list, and only the ids whose
		// rows the run removed leave it. The derivation stays inside the
		// pairs / the path.
		derived := DeriveFields(set.Model, target, SpecDeriveOptions{
			At:                     date,
			NoUnbackedRowProposals: true,
			Baseline:               baseline,
			Scope:                  backfillScope(set, scope, options.Path),
		})
		// DeriveFields ends with the lists numbered positionally: the changes
		// made before it name the paths the document holds now.
		w.renameChanges(derived.Renamed)
		renamed = derived.Renamed
		for _, d := range derived.Changes {
			w.changes = append(w.changes, SpecBackfillChange{
				Kind: SpecBackfillChangeDerived, Path: d.Path, Field: d.Field,
				OldValue: d.OldValue, NewValue: d.NewValue,
			})
		}
	}
	return &SpecBackfillResult{Blueprint: target, Changes: w.changes, Left: left, Renamed: renamed}, nil
}

type specBackfill struct {
	set     *SpecDocumentSet
	doc     *SpecDocument
	name    string
	changes []SpecBackfillChange
	pairs   map[string]bool
}

func (w *specBackfill) write(pair, path, field, value string) {
	old := specGetValue(w.doc, path, field)
	if strings.TrimSpace(old) == strings.TrimSpace(value) {
		return
	}
	specSetValue(w.doc, path, field, value)
	w.pairs[pair] = true
	w.changes = append(w.changes, SpecBackfillChange{
		Pair: pair, Kind: SpecBackfillChangeValue, Path: path, Field: field, OldValue: old, NewValue: value,
	})
}

func (w *specBackfill) idOf(item string) string { return specItemID(w.set.Refl, w.doc, item) }

// backfillIDs are the ids to add to one reference field.
type backfillIDs struct {
	pair string
	add  []string
}

func backfillRel(key string) string {
	body := key[2:]
	if hash := strings.Index(body, "#"); hash >= 0 {
		return body[:hash]
	}
	return body
}

// applyLinkRows applies the link rows: a converse the Phase 3 row says at
// least as much as goes, a row held only at the other end comes in with every
// value the Phase 3 row holds, and a row held at both ends takes the Phase 3
// type and text. A row at neither end, or one saying more here, is the
// agent's and never reaches this.
func (w *specBackfill) applyLinkRows(found []SpecSetFound) {
	doc := w.doc
	for _, o := range found {
		f := o.Finding
		if f.Code != SpecSyncCodeSharedLinkRowConverse && f.Code != SpecSyncCodeSharedLinkRowOnlyInBlueprint {
			continue
		}
		if !doc.RemoveListItem(f.Blueprint.Path) {
			continue
		}
		w.pairs[f.Pair] = true
		w.changes = append(w.changes, SpecBackfillChange{
			Pair: f.Pair, Kind: SpecBackfillChangeElementRemoved, Path: f.Blueprint.Path,
			OldValue: f.Blueprint.valueOr(),
		})
	}
	for _, o := range found {
		f := o.Finding
		if f.Code != SpecSyncCodeSharedLinkRowDiffers {
			continue
		}
		w.write(f.Pair, f.Blueprint.Path, f.Blueprint.Field, f.Detail.valueOr())
	}
	for _, o := range found {
		f := o.Finding
		if f.Code != SpecSyncCodeSharedLinkRowMissing {
			continue
		}
		source := w.set.Get(f.Detail.Document)
		row := f.Detail.Path
		item := doc.AddListItem(f.Blueprint.Path)
		w.pairs[f.Pair] = true
		w.changes = append(w.changes, SpecBackfillChange{
			Pair: f.Pair, Kind: SpecBackfillChangeElementAdded, Path: item,
			NewValue: f.Detail.valueOr(),
		})
		under := func(p string) bool { return p == row || strings.HasPrefix(p, row+"/") }
		for _, p := range sortedCopy(source.FormPaths()) {
			if !under(p) {
				continue
			}
			for _, field := range sortedCopy(source.FormFieldNames(p)) {
				if v, _ := source.FormField(p, field); v != "" {
					doc.SetFormField(item+p[len(row):], field, v)
				}
			}
		}
		for _, p := range sortedCopy(source.ContentPaths()) {
			if !under(p) {
				continue
			}
			if v, _ := source.Content(p); v != "" {
				doc.SetContent(item+p[len(row):], v)
			}
		}
		for _, p := range sortedCopy(source.HeadlinePaths()) {
			if !under(p) {
				continue
			}
			if v, _ := source.Headline(p); v != "" {
				doc.SetHeadline(item+p[len(row):], v)
			}
		}
	}
}

func (w *specBackfill) apply(found []SpecSetFound) {
	w.applyLinkRows(found)

	doc := w.doc
	// Content only the Blueprint holds is the agent's (resolution `agent`):
	// nothing tells whether the Phase 3 document removed it or the Blueprint
	// gained it later, so no run removes or clears it.

	// 1. Values, and the ids of reference fields.
	ids := map[string]*backfillIDs{}
	var idKeys []string
	idsOf := func(key, pair string) *backfillIDs {
		e, ok := ids[key]
		if !ok {
			e = &backfillIDs{pair: pair}
			ids[key] = e
			idKeys = append(idKeys, key)
		}
		return e
	}
	addOnce := func(list []string, x string) []string {
		if containsString(list, x) {
			return list
		}
		return append(list, x)
	}
	for _, o := range found {
		f := o.Finding
		if strings.HasPrefix(o.Key, "i:") {
			continue
		}
		field := f.Blueprint.Field
		switch f.Code {
		case SpecSyncCodeSharedValueDiffers, SpecSyncCodeSharedValueDiffersInWhitespace,
			SpecSyncCodeSharedValueDiffersInNotation, SpecSyncCodeSharedValueMissing:
			w.write(f.Pair, f.Blueprint.Path, field, o.D.Values[o.Key].Value)
		case SpecSyncCodeSharedElementMissing:
			e := idsOf(f.Blueprint.Path+"#"+field, f.Pair)
			e.add = addOnce(e.add, f.Detail.valueOr())
		}
	}
	for _, key := range idKeys {
		e := ids[key]
		hash := strings.LastIndex(key, "#")
		p, field := key[:hash], key[hash+1:]
		now := []string{}
		for _, s := range strings.Split(specGetValue(doc, p, field), ",") {
			if t := strings.TrimSpace(s); t != "" {
				now = append(now, t)
			}
		}
		for _, x := range e.add {
			if !containsString(now, x) {
				now = append(now, x)
			}
		}
		w.write(e.pair, p, field, strings.Join(now, ", "))
	}

	// 2. Elements only in the Phase 3 document come in, each with every value
	// the pair shares beneath it, then take their place.
	type added struct {
		list  string
		id    string
		order []string
	}
	var additions []added
	for _, o := range found {
		if o.Finding.Code != SpecSyncCodeSharedElementMissing || !strings.HasPrefix(o.Key, "i:") {
			continue
		}
		d := o.D
		rel := o.Key[2:]
		id := rel[strings.LastIndex(rel, "[")+1 : len(rel)-1]
		lst := o.Finding.Blueprint.Path
		detailItem := d.Items[rel]
		item := specAddItem(doc, lst, &id)
		w.pairs[o.Finding.Pair] = true
		w.changes = append(w.changes, SpecBackfillChange{
			Pair: o.Finding.Pair, Kind: SpecBackfillChangeElementAdded, Path: item, NewValue: id,
		})
		// Nested elements first (shortest key first), then the values.
		mapped := map[string]string{detailItem: item}
		var nested []string
		for _, k := range d.ItemKeys {
			if strings.HasPrefix(k, rel+"/") {
				nested = append(nested, k)
			}
		}
		sort.SliceStable(nested, func(i, j int) bool { return len(nested[i]) < len(nested[j]) })
		for _, k := range nested {
			dPath := d.Items[k]
			parentFrom, parentTo, found := "", "", false
			for from, to := range mapped {
				if strings.HasPrefix(dPath, from+"/") && (!found || len(from) > len(parentFrom)) {
					parentFrom, parentTo, found = from, to, true
				}
			}
			if !found {
				continue
			}
			seg := dPath[len(parentFrom)+1:]
			nestedID := k[strings.LastIndex(k, "[")+1 : len(k)-1]
			mapped[dPath] = specAddItem(doc, parentTo+"/"+seg[:strings.LastIndex(seg, "-")], &nestedID)
		}
		into := func(dPath string) (string, bool) {
			bestFrom, bestTo, found := "", "", false
			for from, to := range mapped {
				if (dPath == from || strings.HasPrefix(dPath, from+"/")) && (!found || len(from) > len(bestFrom)) {
					bestFrom, bestTo, found = from, to, true
				}
			}
			if !found {
				return "", false
			}
			return bestTo + dPath[len(bestFrom):], true
		}
		for k, v := range d.Values {
			r := backfillRel(k)
			if r != rel && !strings.HasPrefix(r, rel+"/") {
				continue
			}
			target, ok := into(v.Path)
			if !ok || v.Value == "" {
				continue
			}
			specSetValue(doc, target, v.Field, v.Value)
		}
		// The detail list's order, by id.
		detailDoc := w.set.Get(o.Finding.Detail.Document)
		detailList := detailItem[:strings.LastIndex(detailItem, "-")]
		var order []string
		for _, it := range detailDoc.ListItems(detailList) {
			order = append(order, specItemID(w.set.Refl, detailDoc, it))
		}
		additions = append(additions, added{lst, id, order})
	}
	// Each list takes its new elements in one reorder: an element goes after
	// its nearest preceding neighbour (in the Phase 3 order) the Blueprint
	// holds, or first.
	type entry struct {
		id    string
		order []string
	}
	byList := map[string][]entry{}
	var listOrder []string
	for _, a := range additions {
		if _, ok := byList[a.list]; !ok {
			listOrder = append(listOrder, a.list)
		}
		byList[a.list] = append(byList[a.list], entry{a.id, a.order})
	}
	orders := map[string][]string{}
	for _, lst := range listOrder {
		entries := byList[lst]
		newIDs := map[string]bool{}
		for _, a := range entries {
			newIDs[a.id] = true
		}
		items := doc.ListItems(lst)
		var orderNow []string
		for _, i := range items {
			if !newIDs[w.idOf(i)] {
				orderNow = append(orderNow, i)
			}
		}
		for _, a := range entries {
			item := ""
			for _, i := range items {
				if w.idOf(i) == a.id {
					item = i
					break
				}
			}
			var before []string
			if at := indexOf(a.order, a.id); at >= 0 {
				before = a.order[:at]
			} else if len(a.order) > 0 {
				before = a.order[:len(a.order)-1]
			}
			at := 0
			for j := len(before) - 1; j >= 0; j-- {
				k := -1
				for n, x := range orderNow {
					if w.idOf(x) == before[j] {
						k = n
						break
					}
				}
				if k >= 0 {
					at = k + 1
					break
				}
			}
			orderNow = append(orderNow[:at], append([]string{item}, orderNow[at:]...)...)
		}
		orders[lst] = orderNow
	}
	// The lists numbered positionally; each change is reported at the place
	// it took.
	w.renameChanges(specRenumberLists(w.set.Model, doc, orders))
}

func indexOf(list []string, x string) int {
	for i, y := range list {
		if y == x {
			return i
		}
	}
	return -1
}

// renameChanges carries the changes through renamed (old item path → new).
func (w *specBackfill) renameChanges(renamed map[string]string) {
	if len(renamed) == 0 {
		return
	}
	for i, c := range w.changes {
		path := specRenamedPath(renamed, c.Path)
		if path == c.Path {
			continue
		}
		c.Path = path
		w.changes[i] = c
	}
}

// backfillScope returns the Blueprint paths a run over pairs and path may
// write: the selected pairs' Blueprint anchors, cut to path; nil: everywhere.
func backfillScope(set *SpecDocumentSet, pairs map[string]bool, path string) []string {
	if pairs == nil {
		if path == "" {
			return nil
		}
		return []string{path}
	}
	under := func(p, of string) bool { return p == of || strings.HasPrefix(p, of+"/") }
	out := []string{}
	for _, p := range set.Pairs() {
		if !pairs[p.SectionID] {
			continue
		}
		switch {
		case path == "" || under(p.BlueprintAnchor, path):
			out = append(out, p.BlueprintAnchor)
		case under(path, p.BlueprintAnchor):
			out = append(out, path)
		}
	}
	return out
}

// revisionEntry adds one entry to the Blueprint's revision history naming the
// pairs: the history entry of the run, its summary naming the backfill. Its
// author is author when the caller names one, else the newest entry's: the
// document's author stays the document's (the header's is derived from the
// history).
func (w *specBackfill) revisionEntry(author, date string) {
	doc := w.doc
	refl := w.set.Refl
	lst := ""
	for _, p := range SpecSectionPositions(refl, w.set.BlueprintRoot) {
		if !p.IsMember || p.Member == nil || p.Member.Kind != SpecFieldKindList {
			continue
		}
		if strings.Contains(p.Path, "-*") {
			continue
		}
		el := refl.ClassNamed(p.Member.ElementType)
		if el == nil || el.SectionID != "RVENT" {
			continue
		}
		lst = p.Path
		break
	}
	if lst == "" {
		return
	}
	items := doc.ListItems(lst)
	last := ""
	if len(items) > 0 {
		last = doc.FormFieldOr(items[len(items)-1]+"/content", "version")
	}
	version := SpecBackfillBump(last)
	if author == "" && len(items) > 0 {
		author = strings.TrimSpace(doc.FormFieldOr(items[len(items)-1]+"/content", "author"))
	}
	item := doc.AddListItem(lst)
	var names []string
	for _, p := range w.set.Pairs() {
		if w.pairs[p.SectionID] && !containsString(names, p.SectionID) {
			names = append(names, p.SectionID)
		}
	}
	var others []string
	for _, n := range w.set.Names() {
		if n != w.name {
			others = append(others, n)
		}
	}
	summary := "Backfilled from " + strings.Join(others, ", ") + ": " + strings.Join(names, ", ")
	for _, fv := range [][2]string{{"version", version}, {"date", date}, {"author", author}, {"summary", summary}} {
		doc.SetFormField(item+"/content", fv[0], fv[1])
	}
	w.changes = append(w.changes, SpecBackfillChange{Kind: SpecBackfillChangeRevision, Path: item, NewValue: version})
}

// SpecBackfillBump is the version after v: its last number raised by one (`1.2`
// → `1.3`), `1` when it is empty, `<v>.1` when it holds no number.
func SpecBackfillBump(v string) string {
	end := -1
	for i := len(v) - 1; i >= 0; i-- {
		if v[i] >= '0' && v[i] <= '9' {
			end = i + 1
			break
		}
	}
	if end < 0 {
		if v == "" {
			return "1"
		}
		return v + ".1"
	}
	start := end
	for start > 0 && v[start-1] >= '0' && v[start-1] <= '9' {
		start--
	}
	n, err := strconv.Atoi(v[start:end])
	if err != nil {
		return v + ".1"
	}
	return v[:start] + strconv.Itoa(n+1) + v[end:]
}

// derivedPhase3 is set with each Phase 3 document replaced by a derived copy
// (DeriveFields, plain) whose `inverseOf` ends are also completed across the
// set: an end whose other end is held in another Phase 3 document gets the id
// that end names, as the Blueprint, holding both ends in one document,
// derives it. The documents of set are not changed; the Blueprint is the same
// object. Derived on day, the run's date: a row a derivation adds carries a
// generated id with its date code.
func derivedPhase3(set *SpecDocumentSet, bpName string, day string) (*SpecDocumentSet, error) {
	copies := map[string]*SpecDocument{}
	named := []SpecNamedDocument{}
	for _, n := range set.Names() {
		d := set.Get(n)
		if n != bpName {
			cp := NewSpecDocument()
			cp.LoadJSON(d.ToJSON())
			d = cp
		}
		copies[n] = d
		named = append(named, SpecNamedDocument{Name: n, Document: d})
	}
	derived, err := NewSpecDocumentSet(set.Model, named)
	if err != nil {
		return nil, err
	}
	derive := func() {
		for _, n := range derived.Names() {
			if n != bpName {
				DeriveFields(set.Model, copies[n], SpecDeriveOptions{Marked: false, At: day})
			}
		}
	}
	derive()
	// Each round adds the ids an end names back; a round that adds nothing
	// ends it. An added id can make a derivation inside its document, so each
	// round derives again. The rounds are bounded by the ids the set names.
	for {
		check := NewSpecSetCheck(derived)
		check.CrossChecks(nil, 0)
		added := false
		for _, o := range check.Out {
			f := o.Finding
			if f.Code != SpecSyncCodeCrossInverseMissing {
				continue
			}
			d := f.Detail
			doc := copies[d.Document]
			if doc == nil || d.Document == bpName || d.Field == "" || d.Value == nil {
				continue
			}
			// Written where the end resolves to its form field, as inside one
			// document; an end whose entry holds no such place is the agent's.
			var spec *FormFieldSpec
			if r := derived.Refl.Resolve(d.Path); r != nil && r.Field != nil {
				for _, x := range r.Field.FormFields {
					if x.Name == d.Field {
						spec = x
						break
					}
				}
			}
			if spec == nil {
				continue
			}
			ids := SpecLinkIDs(doc.FormFieldOr(d.Path, d.Field))
			if containsString(ids, *d.Value) {
				continue
			}
			// A single-reference end already naming another id is not
			// written: a second id would break it.
			if len(ids) > 0 && !spec.Multiple {
				continue
			}
			doc.SetFormField(d.Path, d.Field, strings.Join(append(ids, *d.Value), ", "))
			added = true
		}
		if !added {
			return derived, nil
		}
		derive()
	}
}

// backfillInRelease is Backfill with SpecBackfillOptions.Changes: the run
// works on the release's view of the set, and what it writes into the
// Blueprint is written as release change marks (SpecChangeWriter.Adopt).
func backfillInRelease(set *SpecDocumentSet, options SpecBackfillOptions) (*SpecBackfillResult, error) {
	bp, hasBp := set.NameOf(set.BlueprintRoot)
	views, err := SpecReleaseViewsOf(set)
	if err != nil {
		return nil, err
	}
	plain := options
	plain.Changes = nil
	plain.DryRun = false
	r, err := Backfill(views.Views, plain)
	if err != nil {
		return nil, err
	}
	var target *SpecDocument
	if options.DryRun || !hasBp {
		target = NewSpecDocument()
		if hasBp {
			target.LoadJSON(set.Get(bp).ToJSON())
		}
	} else {
		target = set.Get(bp)
	}
	if len(r.Changes) > 0 && hasBp {
		var before *SpecDocument
		for _, b := range views.Befores {
			if b.Name == bp {
				before = b.Document
			}
		}
		writer, err := NewSpecChangeWriter(target, *options.Changes, set.Model, nil, nil)
		if err != nil {
			return nil, err
		}
		if err := writer.Adopt(r.Blueprint, before, r.Renamed); err != nil {
			return nil, err
		}
	}
	out := NewSpecDocument()
	out.LoadJSON(target.ToJSON())
	return &SpecBackfillResult{Blueprint: out, Changes: r.Changes, Left: r.Left, Renamed: r.Renamed}, nil
}
