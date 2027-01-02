package somruntime

// spec_change_marks.go — the write path of a release in work (SOM §11.9.3,
// *Release change marks*; SOM §11.2, the heading change ids `changes`): the
// section a changed value belongs to (SpecChangeSectionOf), a document as
// the release has it so far (SpecReleaseView), and the one writer every
// writer of a release goes through (SpecChangeWriter). Whether a write is
// marked at all, and the release a `PRM` records, are in spec_change_mode.go.
//
// Every value SpecChangeWriter writes is marked against the value's round
// original with the context's change items (ChangeMarkText), and every
// section it changes accumulates the items in its heading change ids — the
// section a value belongs to and no parent. Structural writes: a new list
// item gets the items in its own heading's change ids and its values are
// written plain; a removed list item puts them on the heading of its list; a
// moved or renamed item keeps its ids and gets the items. The document-set
// operations run plain on the release's view of a document
// (SpecReleaseView) and hand the result to SpecChangeWriter.Adopt.
//
// A port of the Dart reference `release/spec_change_marks.dart` (by way of
// the C++ runtime's SpecChangeWriter).

import (
	"errors"
	"regexp"
	"sort"
	"strings"
	"time"
)

// SpecChangeContext is what a release write is attributed to: the active
// change items, and the author and time of its attribution tokens (SOM
// §11.9.3).
type SpecChangeContext struct {
	// ChangeItems are the change items the write serves, as named.
	ChangeItems []string
	// Author is the review member the marks are attributed to; "" for none.
	Author string
	// At is the change time the marks record; "" for the writer's clock.
	At string
}

// ToJSON is the canonical JSON form: `{changeItems, author, at}`.
func (c SpecChangeContext) ToJSON() map[string]any {
	author, at := any(nil), any(nil)
	if c.Author != "" {
		author = c.Author
	}
	if c.At != "" {
		at = c.At
	}
	return map[string]any{"changeItems": annStringsJSON(c.ChangeItems), "author": author, "at": at}
}

// SpecChangeMode is whether the writes of a release are marked
// (SpecChangeModeOf).
type SpecChangeMode string

const (
	// SpecChangeModePlain writes values as given: no release, a release not
	// in work, the initial development, a release without a change set, or a
	// released one written with allowReleased.
	SpecChangeModePlain SpecChangeMode = "plain"
	// SpecChangeModeMarked writes values as release change marks naming the
	// context's change items, and the sections changed accumulate them in
	// their heading change ids.
	SpecChangeModeMarked SpecChangeMode = "marked"
)

// SpecChangeRefusalCode is why a write of a release is refused.
type SpecChangeRefusalCode string

const (
	// SpecChangeRefusalReleasedFolder: the release is `released` or
	// `withdrawn`; its folder is closed to writes unless the caller passes
	// allowReleased.
	SpecChangeRefusalReleasedFolder SpecChangeRefusalCode = "releasedFolder"
	// SpecChangeRefusalNoActiveChangeItems: the release is in work and marks
	// its changes, but the write names no change item.
	SpecChangeRefusalNoActiveChangeItems SpecChangeRefusalCode = "noActiveChangeItems"
	// SpecChangeRefusalChangeItemInvalid: a change item of the write is
	// neither `CHI-ITEM-<n>` nor `<version>:CHI-ITEM-<n>`, or is named twice.
	SpecChangeRefusalChangeItemInvalid SpecChangeRefusalCode = "changeItemInvalid"
	// SpecChangeRefusalReviewMarkInTheWay: the write would change a passage a
	// reviewer's proposal holds.
	SpecChangeRefusalReviewMarkInTheWay SpecChangeRefusalCode = "reviewMarkInTheWay"
)

// SpecChangeRefusal is a write of a release refused; nothing was written
// (SOM §11.9.3).
type SpecChangeRefusal struct {
	Code    SpecChangeRefusalCode
	Message string
	// Path is the value's document path; nil for none.
	Path *string
	// Field is the value's field (a form field or the headline); nil for
	// none.
	Field *string
}

func (e *SpecChangeRefusal) Error() string { return e.Message }

// ToJSON is the canonical JSON form: `{code, path, field, message}`.
func (e *SpecChangeRefusal) ToJSON() map[string]any {
	return map[string]any{
		"code": string(e.Code), "path": nullableString(e.Path), "field": nullableString(e.Field),
		"message": e.Message,
	}
}

func chgIsUnder(path, prefix string) bool {
	return path == prefix || strings.HasPrefix(path, prefix+"/")
}

var chgItemPathRE = regexp.MustCompile(`^(.*)-([0-9]+)$`)

// chgListOf is the list an item path `<list>-<n>` belongs to; ok false when
// it is none.
func chgListOf(itemPath string) (string, bool) {
	m := chgItemPathRE.FindStringSubmatch(itemPath)
	if m == nil {
		return "", false
	}
	return m[1], true
}

func chgSorted(v []string) []string {
	out := append([]string{}, v...)
	sort.Strings(out)
	k := 0
	for i, s := range out {
		if i == 0 || s != out[k-1] {
			out[k] = s
			k++
		}
	}
	return out[:k]
}

// chgCopyOf is a copy of doc's stores (unbound).
func chgCopyOf(doc *SpecDocument) *SpecDocument {
	out := NewSpecDocument()
	out.LoadJSON(doc.ToJSON())
	out.ModelVersion = doc.ModelVersion
	return out
}

// chgPair is one renamed item path, old → new.
type chgPair struct{ from, to string }

// chgRenamedPath is path after renamed: the longest old item path it equals
// or lies beneath is replaced.
func chgRenamedPath(renamed []chgPair, path string) string {
	best := -1
	for i, kv := range renamed {
		if chgIsUnder(path, kv.from) && (best < 0 || len(kv.from) > len(renamed[best].from)) {
			best = i
		}
	}
	if best < 0 {
		return path
	}
	return renamed[best].to + path[len(renamed[best].from):]
}

// chgPut sets key to value in the ordered pairs m (replacing in place).
func chgPut(m []chgPair, key, value string) []chgPair {
	for i := range m {
		if m[i].from == key {
			m[i].to = value
			return m
		}
	}
	return append(m, chgPair{key, value})
}

// SpecChangeSectionOf is the section the value at valuePath belongs to (SOM
// §11.2): a body (`…/content`) belongs to its parent; any other value is a
// section of its own.
func SpecChangeSectionOf(valuePath string) string {
	if slash := strings.LastIndexByte(valuePath, '/'); slash > 0 && valuePath[slash+1:] == "content" {
		return valuePath[:slash]
	}
	return valuePath
}

// SpecReleaseView is a copy of document as the release has it so far: every
// release change mark accepted, in content, form fields and headlines; the
// review marks left as written. An embedded member of model (when given) is
// written canonically again. What an operation that does not know release
// change marks runs on before its result is adopted. The copy is unbound.
func SpecReleaseView(document *SpecDocument, model *SpecModel, schemas *SpecSchemaResolver) *SpecDocument {
	view := chgCopyOf(document)
	for _, p := range view.ContentPaths() {
		v := view.ContentOr(p)
		if !HasReleaseChangeMarks(v) {
			continue
		}
		t := AcceptReleaseChangesText(v)
		if model != nil {
			if c, ok := EmbeddedCanonicalText(model, p, t, schemas); ok {
				t = c
			}
		}
		view.setContentRaw(p, t)
	}
	for _, p := range view.FormPaths() {
		for _, f := range view.FormFieldNames(p) {
			if v := view.FormFieldOr(p, f); HasReleaseChangeMarks(v) {
				view.SetFormField(p, f, AcceptReleaseChangesText(v))
			}
		}
	}
	for _, p := range view.HeadlinePaths() {
		if v := view.HeadlineOr(p); HasReleaseChangeMarks(v) {
			view.SetHeadline(p, AcceptReleaseChangesText(v))
		}
	}
	return view
}

// SpecReleaseViews is the release's view of every document of a set, as it
// is before an operation runs (Befores, by name), and a set of copies of them
// the operation runs on (Views).
type SpecReleaseViews struct {
	Befores []SpecNamedDocument
	Views   *SpecDocumentSet
}

// SpecReleaseViewsOf is the release views of set.
func SpecReleaseViewsOf(set *SpecDocumentSet) (*SpecReleaseViews, error) {
	var befores, copies []SpecNamedDocument
	for _, n := range set.Names() {
		befores = append(befores, SpecNamedDocument{Name: n, Document: SpecReleaseView(set.Get(n), set.Model, nil)})
	}
	for _, e := range befores {
		copies = append(copies, SpecNamedDocument{Name: e.Name, Document: chgCopyOf(e.Document)})
	}
	views, err := NewSpecDocumentSet(set.Model, copies)
	if err != nil {
		return nil, err
	}
	return &SpecReleaseViews{Befores: befores, Views: views}, nil
}

// SpecChangeWriter is the one write path of a release in work.
type SpecChangeWriter struct {
	document  *SpecDocument
	context   SpecChangeContext
	model     *SpecModel
	schemas   *SpecSchemaResolver
	changedAt string
	added     []string
}

// NewSpecChangeWriter is a writer for document attributing its writes to
// context; model, schemas and clock may be nil (clock: the time when the
// context names none; nil the system clock). Refused with a
// *SpecChangeRefusal (`noActiveChangeItems` when the context names no change
// item, `changeItemInvalid` when an item is not one or is named twice); an
// error too when the author is not a member id or the time is invalid.
func NewSpecChangeWriter(document *SpecDocument, context SpecChangeContext, model *SpecModel,
	schemas *SpecSchemaResolver, clock func() string) (*SpecChangeWriter, error) {
	w := &SpecChangeWriter{document: document, context: context, model: model, schemas: schemas}
	switch {
	case context.At != "":
		at, err := NormalizeReviewTime(context.At)
		if err != nil {
			return nil, err
		}
		w.changedAt = at
	case clock != nil:
		w.changedAt = clock()
	default:
		w.changedAt = SystemReviewTime(time.Now())
	}
	if len(context.ChangeItems) == 0 {
		return nil, &SpecChangeRefusal{Code: SpecChangeRefusalNoActiveChangeItems,
			Message: "the release marks its changes, and the write names no change item"}
	}
	if problem := ChangesProblem(context.ChangeItems); problem != "" {
		return nil, &SpecChangeRefusal{Code: SpecChangeRefusalChangeItemInvalid,
			Message: "the change items of the write are not a list of change items: " + problem}
	}
	if context.Author != "" && !IsReviewMemberID(context.Author) {
		return nil, errors.New("is not a member id")
	}
	return w, nil
}

// Document is the document the writer writes.
func (w *SpecChangeWriter) Document() *SpecDocument { return w.document }

// Context is what the writes are attributed to.
func (w *SpecChangeWriter) Context() SpecChangeContext { return w.context }

// Model is the document's model; nil when not given.
func (w *SpecChangeWriter) Model() *SpecModel { return w.model }

// ChangedAt is the change time the marks record.
func (w *SpecChangeWriter) ChangedAt() string { return w.changedAt }

// RecordChange adds the context's change items to the heading change ids of
// the section sectionPath (SOM §11.2): first-written order, no item twice.
func (w *SpecChangeWriter) RecordChange(sectionPath string) {
	ids, _ := w.document.Changes(sectionPath)
	ids = append([]string{}, ids...)
	grew := false
	for _, item := range w.context.ChangeItems {
		found := false
		for _, x := range ids {
			if x == item {
				found = true
				break
			}
		}
		if !found {
			ids = append(ids, item)
			grew = true
		}
	}
	if grew {
		w.document.SetChanges(sectionPath, ids)
	}
}

func (w *SpecChangeWriter) isNew(path string) bool {
	for _, a := range w.added {
		if chgIsUnder(path, a) {
			return true
		}
	}
	return false
}

func (w *SpecChangeWriter) isEmbedded(path, field string) bool {
	return field == "" && w.model != nil && SpecEmbeddedContentAt(w.model, path) != nil
}

func (w *SpecChangeWriter) isMarkdown(path, field string) bool {
	return w.model != nil && SpecValueIsMarkdown(NewSpecReflection(w.model), path, field)
}

func (w *SpecChangeWriter) get(path, field string) string {
	switch field {
	case KSpecHeadlineField:
		return w.document.HeadlineOr(path)
	case "":
		return w.document.ContentOr(path)
	}
	return w.document.FormFieldOr(path, field)
}

func (w *SpecChangeWriter) set(path, field, value string) error {
	switch field {
	case KSpecHeadlineField:
		w.document.SetHeadline(path, value)
	case "":
		return w.document.SetContent(path, value)
	default:
		w.document.SetFormField(path, field, value)
	}
	return nil
}

// SpecChangeSectionOfField is the section a value at path / field ("" for
// content) belongs to: a headline's is its own.
func SpecChangeSectionOfField(path, field string) string {
	if field == KSpecHeadlineField {
		return path
	}
	return SpecChangeSectionOf(path)
}

func (w *SpecChangeWriter) mark(path, field, current, text string) (SpecChangeMarkedText, error) {
	r := ChangeMarkText(current, text, w.context.ChangeItems, w.context.Author, w.changedAt,
		w.isMarkdown(path, field))
	if r.Refused() {
		where := path
		if field != "" {
			where += " / " + field
		}
		p := path
		refusal := &SpecChangeRefusal{Code: SpecChangeRefusalReviewMarkInTheWay, Path: &p,
			Message: "the change at " + where + " touches the proposal " + *r.RefusedMark +
				"; decide it first, or change the text beside it"}
		if field != "" {
			f := field
			refusal.Field = &f
		}
		return r, refusal
	}
	return r, nil
}

// SetValue writes text at path / field ("" for content, KSpecHeadlineField
// for the headline) as release change marks against the value's round
// original, and adds the items to its section's heading change ids when it
// changed. A value under a list item this writer added is written plain. An
// embedded member (with the model) is read as YAML and written through
// SetEmbedded. Refused with a *SpecChangeRefusal (`reviewMarkInTheWay`).
func (w *SpecChangeWriter) SetValue(path, field, text string) (SpecChangeMarkedText, error) {
	current := w.get(path, field)
	if w.isNew(path) {
		if err := w.set(path, field, text); err != nil {
			return SpecChangeMarkedText{}, err
		}
		return SpecChangeMarkedText{Text: w.get(path, field), Exact: true, Changed: current != text}, nil
	}
	if w.isEmbedded(path, field) && text != "" {
		if parsed := ParseEmbeddedYaml(text); parsed.OK() {
			if err := w.SetEmbedded(path, parsed.Value); err != nil {
				return SpecChangeMarkedText{}, err
			}
			now := w.get(path, field)
			return SpecChangeMarkedText{Text: now, Exact: true, Changed: now != current}, nil
		}
	}
	r, err := w.mark(path, field, current, text)
	if err != nil {
		return r, err
	}
	if r.Changed {
		if err := w.set(path, field, r.Text); err != nil {
			return r, err
		}
		w.RecordChange(SpecChangeSectionOfField(path, field))
	}
	return r, nil
}

// SetContent is SetValue of a content value.
func (w *SpecChangeWriter) SetContent(path, text string) (SpecChangeMarkedText, error) {
	return w.SetValue(path, "", text)
}

// SetFormField is SetValue of a form field.
func (w *SpecChangeWriter) SetFormField(path, field, text string) (SpecChangeMarkedText, error) {
	return w.SetValue(path, field, text)
}

// SetHeadline is SetValue of a headline.
func (w *SpecChangeWriter) SetHeadline(path, text string) (SpecChangeMarkedText, error) {
	return w.SetValue(path, KSpecHeadlineField, text)
}

// MarkAgainst marks the value at path / field, already written, as a change
// against earlier (its round original).
func (w *SpecChangeWriter) MarkAgainst(path, field, earlier string) (SpecChangeMarkedText, error) {
	current := w.get(path, field)
	clean := ReleaseCleanText(current)
	r, err := w.mark(path, field, earlier, clean)
	if err != nil {
		return r, err
	}
	// No change: the value is its clean text — the earlier text itself, or,
	// for a Markdown value that only differs from it in form, the text as
	// written.
	text := clean
	if r.Changed {
		text = r.Text
	}
	if text != current {
		if err := w.set(path, field, text); err != nil {
			return r, err
		}
		w.RecordChange(SpecChangeSectionOfField(path, field))
	}
	return SpecChangeMarkedText{Text: text, Exact: r.Exact, Changed: text != current}, nil
}

// SetEmbedded writes value (the JSON data model) at the embedded member path
// as SpecSetEmbedded does, with the changes to its prose strings (a string
// whose schema declares `contentMediaType: text/markdown`) written as release
// change marks inside the string; every other changed key is written as
// given and recorded only through the heading change ids of the member's
// section. Needs the model.
func (w *SpecChangeWriter) SetEmbedded(path string, value interface{}) error {
	if w.model == nil {
		return errors.New("the change writer needs the model for " + path)
	}
	def := SpecEmbeddedContentAt(w.model, path)
	current := w.document.ContentOr(path)
	if w.isNew(path) || def == nil {
		return w.document.SetEmbedded(path, value, w.model, w.schemas)
	}
	var old interface{}
	hasOld := false
	if current != "" && !IsEmbeddedRenditionText(current) {
		if parsed := ParseEmbeddedYaml(current); parsed.OK() {
			old, hasOld = parsed.Value, true
		}
	}
	resolver := w.schemas
	if resolver == nil {
		resolver = NewSpecSchemaResolver(nil, "", nil)
	}
	view := EmbeddedSchemaView(def, resolver)
	merged := value
	if hasOld && old != nil {
		m, err := w.mergeEmbedded(path, old, value, view, def.ItemKey)
		if err != nil {
			return err
		}
		merged = m
	}
	if err := w.document.SetEmbedded(path, merged, w.model, w.schemas); err != nil {
		return err
	}
	if w.document.ContentOr(path) != current {
		w.RecordChange(SpecChangeSectionOf(path))
	}
	return nil
}

func (w *SpecChangeWriter) mergeEmbedded(path string, old, neu interface{}, view *SpecSchemaView,
	itemKey string) (interface{}, error) {
	switch n := neu.(type) {
	case string:
		_, oldString := old.(string)
		if view != nil && view.IsProse() && (old == nil || oldString) {
			o, _ := old.(string)
			r, err := w.mark(path, "", o, n)
			if err != nil {
				return nil, err
			}
			return r.Text, nil
		}
		return n, nil
	case *YamlMap:
		o, ok := old.(*YamlMap)
		if !ok {
			return n, nil
		}
		out := NewYamlMap()
		for _, k := range n.Keys() {
			v, err := w.mergeEmbedded(path, o.GetOr(k), n.GetOr(k), view.Child(k), "")
			if err != nil {
				return nil, err
			}
			out.Set(k, v)
		}
		return out, nil
	case []interface{}:
		o, ok := old.([]interface{})
		if !ok {
			return n, nil
		}
		items := view.Items()
		out := make([]interface{}, 0, len(n))
		for i, item := range n {
			var match interface{}
			found := false
			var key interface{}
			hasKey := false
			if itemKey != "" {
				if m, ok := item.(*YamlMap); ok {
					key, hasKey = m.Get(itemKey)
				}
			}
			if hasKey {
				for _, x := range o {
					xm, ok := x.(*YamlMap)
					if ok && EmbeddedKeyString(xm.GetOr(itemKey)) == EmbeddedKeyString(key) {
						match, found = x, true
						break
					}
				}
			} else if itemKey == "" && i < len(o) {
				match, found = o[i], true
			}
			if !found || match == nil {
				out = append(out, item)
				continue
			}
			v, err := w.mergeEmbedded(path, match, item, items, "")
			if err != nil {
				return nil, err
			}
			out = append(out, v)
		}
		return out, nil
	}
	return neu, nil
}

// AddListItem adds an item to the list at listPath (with sectionID when not
// ""): the item gets the change items in its own heading's change ids, and
// the values written under it afterwards are plain.
func (w *SpecChangeWriter) AddListItem(listPath, sectionID string) (string, error) {
	var item string
	if sectionID != "" {
		i, err := w.document.AddListItemWithSectionID(listPath, sectionID)
		if err != nil {
			return "", err
		}
		item = i
	} else {
		item = w.document.AddListItem(listPath)
	}
	w.added = append(w.added, item)
	w.RecordChange(item)
	return item, nil
}

// RemoveListItem removes the list item at itemPath: its list's heading gets
// the change items, unless the list itself lies under an item this writer
// added.
func (w *SpecChangeWriter) RemoveListItem(itemPath string) bool {
	list, hasList := chgListOf(itemPath)
	if !w.document.RemoveListItem(itemPath) {
		return false
	}
	kept := w.added[:0]
	for _, a := range w.added {
		if !chgIsUnder(a, itemPath) {
			kept = append(kept, a)
		}
	}
	w.added = kept
	if hasList && !w.isNew(list) {
		w.RecordChange(list)
	}
	return true
}

// MoveListItem moves the list item (SpecDocument.MoveListItem): it keeps its
// heading change ids and gets the change items.
func (w *SpecChangeWriter) MoveListItem(model *SpecModel, itemPath string, toIndex int,
	toList string) (*SpecListItemMove, error) {
	move, err := w.document.MoveListItem(model, itemPath, toIndex, toList)
	if err != nil {
		return nil, err
	}
	var renamed []chgPair
	for k, v := range move.Renamed {
		renamed = append(renamed, chgPair{k, v})
	}
	before := w.added
	w.added = nil
	for _, a := range before {
		r := chgRenamedPath(renamed, a)
		found := false
		for _, x := range w.added {
			found = found || x == r
		}
		if !found {
			w.added = append(w.added, r)
		}
	}
	if !w.isNew(move.Path) {
		w.RecordChange(move.Path)
	}
	return move, nil
}

// SetItemSectionID renames the list item at itemPath to sectionID: it keeps
// its heading change ids and gets the change items.
func (w *SpecChangeWriter) SetItemSectionID(itemPath, sectionID string) error {
	before, had := w.document.ItemSectionID(itemPath)
	if err := w.document.SetItemSectionID(itemPath, sectionID); err != nil {
		return err
	}
	if (!had || before != sectionID) && !w.isNew(itemPath) {
		w.RecordChange(itemPath)
	}
	return nil
}

// ClearSection clears the section at path: every list item beneath it
// removed, every value beneath it written empty as a deletion, its
// `codeSpec` and `units` cleared with the change items on their sections. The
// heading change ids stay. All or nothing (a *SpecChangeRefusal, nothing
// cleared).
func (w *SpecChangeWriter) ClearSection(path string) error {
	before := w.document.ToJSON()
	was := append([]string{}, w.added...)
	if err := w.doClearSection(path); err != nil {
		binding := w.document.EmbeddedBinding()
		w.document.SetEmbeddedBinding(nil)
		w.document.LoadJSON(before)
		w.document.SetEmbeddedBinding(binding)
		w.added = was
		return err
	}
	return nil
}

func (w *SpecChangeWriter) doClearSection(path string) error {
	d := w.document
	var lists []string
	for _, l := range chgSorted(d.ListPaths()) {
		if chgIsUnder(l, path) {
			lists = append(lists, l)
		}
	}
	sort.SliceStable(lists, func(i, j int) bool { return len(lists[i]) < len(lists[j]) })
	for _, list := range lists {
		for _, item := range d.ListItems(list) {
			w.RemoveListItem(item)
		}
	}
	for _, p := range chgSorted(d.ContentPaths()) {
		if chgIsUnder(p, path) {
			if _, err := w.SetValue(p, "", ""); err != nil {
				return err
			}
		}
	}
	for _, p := range chgSorted(d.FormPaths()) {
		if !chgIsUnder(p, path) {
			continue
		}
		for _, f := range chgSorted(d.FormFieldNames(p)) {
			if _, err := w.SetValue(p, f, ""); err != nil {
				return err
			}
		}
	}
	for _, p := range chgSorted(d.HeadlinePaths()) {
		if chgIsUnder(p, path) {
			if _, err := w.SetValue(p, KSpecHeadlineField, ""); err != nil {
				return err
			}
		}
	}
	for _, p := range chgSorted(d.CodeSpecPaths()) {
		if !chgIsUnder(p, path) {
			continue
		}
		d.SetCodeSpec(p, "")
		if !w.isNew(p) {
			w.RecordChange(p)
		}
	}
	for _, p := range chgSorted(d.UnitsPaths()) {
		if !chgIsUnder(p, path) {
			continue
		}
		d.SetUnits(p, "")
		if !w.isNew(p) {
			w.RecordChange(p)
		}
	}
	return nil
}

func chgIsNewHere(p string, fresh bool, addedItems []string) bool {
	if fresh {
		return true
	}
	for _, a := range addedItems {
		if chgIsUnder(p, a) {
			return true
		}
	}
	return false
}

// chgLiveOld reports whether every item an old path lies under survives.
func chgLiveOld(old string, view *SpecDocument, kept map[string]bool) bool {
	prefix := ""
	for _, s := range strings.Split(old, "/") {
		if prefix == "" {
			prefix = s
		} else {
			prefix += "/" + s
		}
		if list, ok := chgListOf(prefix); ok {
			for _, item := range view.ListItems(list) {
				if item == prefix && !kept[prefix] {
					return false
				}
			}
		}
	}
	return true
}

func (w *SpecChangeWriter) adoptValue(p, field, a, v, o string, newHere bool, changedSections *[]string) error {
	if newHere {
		return nil
	}
	if a == v {
		return w.set(p, field, o)
	}
	if field == "" && w.isEmbedded(p, field) && a != "" {
		var oldParsed *SpecEmbeddedParse
		if o != "" {
			oldParsed = ParseEmbeddedYaml(o)
		}
		newParsed := ParseEmbeddedYaml(a)
		def := SpecEmbeddedContentAt(w.model, p)
		if newParsed.OK() && (oldParsed == nil || oldParsed.OK()) {
			resolver := w.schemas
			if resolver == nil {
				resolver = NewSpecSchemaResolver(nil, "", nil)
			}
			schema := EmbeddedSchemaView(def, resolver)
			merged := newParsed.Value
			if oldParsed != nil {
				itemKey := ""
				if def != nil {
					itemKey = def.ItemKey
				}
				m, err := w.mergeEmbedded(p, oldParsed.Value, newParsed.Value, schema, itemKey)
				if err != nil {
					return err
				}
				merged = m
			}
			if err := w.set(p, "", WriteEmbeddedYaml(merged, schema)); err != nil {
				return err
			}
			*changedSections = append(*changedSections, SpecChangeSectionOf(p))
			return nil
		}
	}
	r, err := w.mark(p, field, o, a)
	if err != nil {
		return err
	}
	if err := w.set(p, field, r.Text); err != nil {
		return err
	}
	if r.Changed {
		*changedSections = append(*changedSections, SpecChangeSectionOfField(p, field))
	}
	return nil
}

// Adopt writes after — what an operation made of view, this document's
// release view as it was before the operation — into the document as release
// change marks. renamed maps the item paths the operation renumbered, old →
// new. All or nothing (a *SpecChangeRefusal `reviewMarkInTheWay`; the
// document is left as it was).
func (w *SpecChangeWriter) Adopt(after, view *SpecDocument, renamed map[string]string) error {
	original := chgCopyOf(w.document)
	var inverse, forward []chgPair
	renamedKeys := make([]string, 0, len(renamed))
	for k := range renamed {
		renamedKeys = append(renamedKeys, k)
	}
	sort.Strings(renamedKeys)
	for _, k := range renamedKeys {
		inverse = chgPut(inverse, renamed[k], k)
		forward = append(forward, chgPair{k, renamed[k]})
	}
	fresh := view.IsEmpty()

	kept := map[string]bool{}
	var addedItems, renamedIDs []string
	lists := append([]string{}, after.ListPaths()...)
	sort.Slice(lists, func(i, j int) bool {
		si, sj := strings.Count(lists[i], "/"), strings.Count(lists[j], "/")
		if si != sj {
			return si < sj
		}
		return lists[i] < lists[j]
	})
	for _, list := range lists {
		oldItems := view.ListItems(chgRenamedPath(inverse, list))
		byID := map[string]string{}
		for _, o := range oldItems {
			if id, ok := view.ItemSectionID(o); ok {
				if _, taken := byID[id]; !taken {
					byID[id] = o
				}
			}
		}
		items := after.ListItems(list)
		match := map[string]string{}
		claimed := map[string]bool{}
		for _, item := range items {
			id, ok := after.ItemSectionID(item)
			if !ok {
				continue
			}
			if o, ok := byID[id]; ok && !claimed[o] {
				claimed[o] = true
				match[item] = o
			}
		}
		for _, item := range items {
			if _, ok := match[item]; ok {
				continue
			}
			o := chgRenamedPath(inverse, item)
			isOld := false
			for _, x := range oldItems {
				isOld = isOld || x == o
			}
			if isOld && !claimed[o] {
				claimed[o] = true
				match[item] = o
			}
		}
		for _, item := range items {
			o, ok := match[item]
			if !ok {
				addedItems = append(addedItems, item)
				continue
			}
			kept[o] = true
			if o != chgRenamedPath(inverse, item) {
				inverse = chgPut(inverse, item, o)
				forward = chgPut(forward, o, item)
			}
			a, hasA := after.ItemSectionID(item)
			b, hasB := view.ItemSectionID(o)
			if hasA != hasB || (hasA && a != b) {
				renamedIDs = append(renamedIDs, item)
			}
		}
	}

	binding := w.document.EmbeddedBinding()
	w.document.SetEmbeddedBinding(nil)
	w.document.LoadJSON(after.ToJSON())
	var changedSections []string
	restore := func(err error) error {
		w.document.LoadJSON(original.ToJSON())
		w.document.SetEmbeddedBinding(binding)
		return err
	}
	for _, p := range chgSorted(after.ContentPaths()) {
		old := chgRenamedPath(inverse, p)
		if err := w.adoptValue(p, "", after.ContentOr(p), view.ContentOr(old), original.ContentOr(old),
			chgIsNewHere(p, fresh, addedItems), &changedSections); err != nil {
			return restore(err)
		}
	}
	for _, p := range chgSorted(after.FormPaths()) {
		old := chgRenamedPath(inverse, p)
		for _, f := range chgSorted(after.FormFieldNames(p)) {
			if err := w.adoptValue(p, f, after.FormFieldOr(p, f), view.FormFieldOr(old, f),
				original.FormFieldOr(old, f), chgIsNewHere(p, fresh, addedItems), &changedSections); err != nil {
				return restore(err)
			}
		}
	}
	for _, p := range chgSorted(after.HeadlinePaths()) {
		old := chgRenamedPath(inverse, p)
		if err := w.adoptValue(p, KSpecHeadlineField, after.HeadlineOr(p), view.HeadlineOr(old),
			original.HeadlineOr(old), chgIsNewHere(p, fresh, addedItems), &changedSections); err != nil {
			return restore(err)
		}
	}
	for _, old := range chgSorted(view.ContentPaths()) {
		p := chgRenamedPath(forward, old)
		if _, has := after.Content(p); !chgLiveOld(old, view, kept) || has {
			continue
		}
		if err := w.adoptValue(p, "", "", view.ContentOr(old), original.ContentOr(old),
			chgIsNewHere(p, fresh, addedItems), &changedSections); err != nil {
			return restore(err)
		}
	}
	for _, old := range chgSorted(view.FormPaths()) {
		p := chgRenamedPath(forward, old)
		if !chgLiveOld(old, view, kept) {
			continue
		}
		for _, f := range chgSorted(view.FormFieldNames(old)) {
			if _, has := after.FormField(p, f); has {
				continue
			}
			if err := w.adoptValue(p, f, "", view.FormFieldOr(old, f), original.FormFieldOr(old, f),
				chgIsNewHere(p, fresh, addedItems), &changedSections); err != nil {
				return restore(err)
			}
		}
	}
	for _, old := range chgSorted(view.HeadlinePaths()) {
		p := chgRenamedPath(forward, old)
		if _, has := after.Headline(p); !chgLiveOld(old, view, kept) || has {
			continue
		}
		if err := w.adoptValue(p, KSpecHeadlineField, "", view.HeadlineOr(old), original.HeadlineOr(old),
			chgIsNewHere(p, fresh, addedItems), &changedSections); err != nil {
			return restore(err)
		}
	}
	w.document.SetEmbeddedBinding(binding)

	if fresh {
		roots := map[string]bool{}
		var all []string
		all = append(all, after.ContentPaths()...)
		all = append(all, after.FormPaths()...)
		all = append(all, after.ListPaths()...)
		all = append(all, after.HeadlinePaths()...)
		for _, p := range all {
			root := p
			if slash := strings.IndexByte(p, '/'); slash >= 0 {
				root = p[:slash]
			}
			roots[root] = true
		}
		names := make([]string, 0, len(roots))
		for r := range roots {
			names = append(names, r)
		}
		sort.Strings(names)
		for _, r := range names {
			w.RecordChange(r)
		}
		return nil
	}
	for _, s := range changedSections {
		w.RecordChange(s)
	}
	for _, item := range addedItems {
		if list, ok := chgListOf(item); ok && chgIsNewHere(list, fresh, addedItems) {
			continue
		}
		w.RecordChange(item)
	}
	for _, list := range chgSorted(view.ListPaths()) {
		if !chgLiveOld(list, view, kept) {
			continue
		}
		removed := false
		for _, i := range view.ListItems(list) {
			removed = removed || !kept[i]
		}
		if removed {
			w.RecordChange(chgRenamedPath(forward, list))
		}
	}
	for _, item := range renamedIDs {
		w.RecordChange(item)
	}
	places := append([]string{}, after.CodeSpecPaths()...)
	places = append(places, after.UnitsPaths()...)
	for _, old := range view.CodeSpecPaths() {
		if chgLiveOld(old, view, kept) {
			places = append(places, chgRenamedPath(forward, old))
		}
	}
	for _, old := range view.UnitsPaths() {
		if chgLiveOld(old, view, kept) {
			places = append(places, chgRenamedPath(forward, old))
		}
	}
	for _, p := range chgSorted(places) {
		if chgIsNewHere(p, fresh, addedItems) {
			continue
		}
		old := chgRenamedPath(inverse, p)
		ac, hasAc := after.CodeSpec(p)
		vc, hasVc := view.CodeSpec(old)
		au, hasAu := after.Units(p)
		vu, hasVu := view.Units(old)
		if ac != vc || hasAc != hasVc || au != vu || hasAu != hasVu {
			w.RecordChange(p)
		}
	}
	return nil
}

// RenameIDInRelease is RenameID in a release in work (context, SOM §11.9.3
// *Release change marks*; nil: RenameID plainly): the rename runs on the
// release's view of each document and every value it changes is written as
// release change marks of the context's items; the renamed element keeps its
// heading change ids and gets the items.
func RenameIDInRelease(set *SpecDocumentSet, from, to string, context *SpecChangeContext) ([]SpecRenameChange, error) {
	if context == nil {
		return RenameID(set, from, to)
	}
	views, err := SpecReleaseViewsOf(set)
	if err != nil {
		return nil, err
	}
	result, err := RenameID(views.Views, from, to)
	if err != nil {
		return result, err
	}
	var names []string
	for _, x := range result {
		found := false
		for _, n := range names {
			found = found || n == x.Document
		}
		if !found {
			names = append(names, x.Document)
		}
	}
	for _, name := range names {
		var before *SpecDocument
		for _, b := range views.Befores {
			if b.Name == name {
				before = b.Document
			}
		}
		writer, err := NewSpecChangeWriter(set.Get(name), *context, set.Model, nil, nil)
		if err != nil {
			return result, err
		}
		if err := writer.Adopt(views.Views.Get(name), before, nil); err != nil {
			return result, err
		}
	}
	return result, nil
}
