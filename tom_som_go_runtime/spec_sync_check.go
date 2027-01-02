package somruntime

// spec_sync_check.go — the cross-product check over shared sections
// (`tom_specs_model_rules.md` §9.7.1, `tom_specs_release_cycles.md`
// §RCY-SYN-CHK): two products that share an interface each hold it in their
// own specification, declared one interface by an entry of each side's
// shared sections register (`SHSEC`).
//
// SyncCheck is pure: it takes both sides' document sets and the agreed
// versions as data and answers one verdict per shared section. Reading the
// release folders and the agreed extracts, and writing the agreed versions,
// are the caller's (`tomspecs :spec-sync-check`, `:spec-sync-agree`).

import (
	"regexp"
	"sort"
	"strings"
)

// SpecSyncVerdict is the verdict on one shared section.
type SpecSyncVerdict string

const (
	// SpecSyncVerdictEqual: both copies agree with the agreed version (under
	// `subset`: our copy is contained in the partner's).
	SpecSyncVerdictEqual SpecSyncVerdict = "equal"
	// SpecSyncVerdictChangedHere: only our copy differs from the agreed
	// version: the partner follows.
	SpecSyncVerdictChangedHere SpecSyncVerdict = "changedHere"
	// SpecSyncVerdictChangedThere: only the partner's copy differs from the
	// agreed version: we follow.
	SpecSyncVerdictChangedThere SpecSyncVerdict = "changedThere"
	// SpecSyncVerdictConflict: both copies differ from the agreed version,
	// and differently; without an agreed version, the two copies differ.
	SpecSyncVerdictConflict SpecSyncVerdict = "conflict"
	// SpecSyncVerdictOneSided: declared on one side only, the declarations
	// do not pair, or a declared path does not resolve.
	SpecSyncVerdictOneSided SpecSyncVerdict = "oneSided"
	// SpecSyncVerdictNotComparable: the comparable values agree, but a place
	// exists in one side's model version only.
	SpecSyncVerdictNotComparable SpecSyncVerdict = "notComparable"
	// SpecSyncVerdictPartnerUnavailable: the partner's document set was not
	// given or not readable.
	SpecSyncVerdictPartnerUnavailable SpecSyncVerdict = "partnerUnavailable"
)

// SpecSyncVerdicts are the verdicts in declaration order.
func SpecSyncVerdicts() []SpecSyncVerdict {
	return []SpecSyncVerdict{SpecSyncVerdictEqual, SpecSyncVerdictChangedHere, SpecSyncVerdictChangedThere,
		SpecSyncVerdictConflict, SpecSyncVerdictOneSided, SpecSyncVerdictNotComparable,
		SpecSyncVerdictPartnerUnavailable}
}

// KSyncCleanVerdicts are the verdicts that are no difference.
var KSyncCleanVerdicts = []SpecSyncVerdict{SpecSyncVerdictEqual, SpecSyncVerdictNotComparable}

// KBlueprintSectionID is the section id of the Solution Blueprint's root,
// which holds the register.
const KBlueprintSectionID = "SBP"

// KSharedSectionsListID is the section id of the shared sections register's
// list.
const KSharedSectionsListID = "SHSEC-SHAR-LST"

// SpecSharedSection is one entry of a shared sections register (`SHSEC`).
type SpecSharedSection struct {
	// Path and ID are the entry's path and its id (`SHSEC-SHAR-<n>`).
	Path, ID string
	// Name is the share's name: the entry's headline.
	Name *string
	// The form's values as written (trimmed; nil when empty).
	LocalSection, PartnerProduct, PartnerSection, Role *string
	// Relation is `equal` (the default when empty) or `subset`.
	Relation string
	// AgreedVersion is the release whose agreed extract holds the last
	// agreed state; nil before the first agreement.
	AgreedVersion *string
}

// FormPath is the path of the entry's form.
func (s SpecSharedSection) FormPath() string { return s.Path + "/content" }

// ToJSON is the canonical JSON form.
func (s SpecSharedSection) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("path", s.Path)
	m.Set("id", s.ID)
	m.Set("name", vcmpOptStr(s.Name))
	m.Set("localSection", vcmpOptStr(s.LocalSection))
	m.Set("partnerProduct", vcmpOptStr(s.PartnerProduct))
	m.Set("partnerSection", vcmpOptStr(s.PartnerSection))
	m.Set("relation", s.Relation)
	m.Set("role", vcmpOptStr(s.Role))
	m.Set("agreedVersion", vcmpOptStr(s.AgreedVersion))
	return m
}

// SharedSectionsOf is the shared sections register of set: every entry of
// every `SHSEC-SHAR-LST` list of its documents (the Blueprint first), each id
// once, in list order.
func SharedSectionsOf(set *SpecDocumentSet) []SpecSharedSection {
	out := []SpecSharedSection{}
	seen := map[string]bool{}
	var names []string
	blueprint, hasBlueprint := set.NameOf(KBlueprintSectionID)
	if hasBlueprint {
		names = append(names, blueprint)
	}
	for _, n := range set.Names() {
		if !hasBlueprint || n != blueprint {
			names = append(names, n)
		}
	}
	for _, name := range names {
		doc := set.Get(name)
		var lists []string
		for _, l := range doc.ListPaths() {
			segs := SpecPathSegments(l)
			if segs[len(segs)-1] == KSharedSectionsListID {
				lists = append(lists, l)
			}
		}
		vcmpSortStrings(lists)
		for _, list := range lists {
			for i, item := range doc.ListItems(list) {
				stored, has := doc.ItemSectionID(item)
				id := EffectiveListItemSectionID(stored, has, "SHSEC-SHAR-xxx", i+1, "sharedSections")
				if seen[id] {
					continue
				}
				seen[id] = true
				f := func(field string) *string {
					v, ok := doc.FormField(item+"/content", field)
					if !ok {
						return nil
					}
					return vcmpNonEmpty(strings.TrimSpace(v))
				}
				relation := "equal"
				if r := f("relation"); r != nil {
					relation = *r
				}
				var name *string
				if h, ok := doc.Headline(item); ok {
					name = vcmpStrPtr(h)
				}
				out = append(out, SpecSharedSection{Path: item, ID: id, Name: name,
					LocalSection: f("localSection"), PartnerProduct: f("partnerProduct"),
					PartnerSection: f("partnerSection"), Role: f("role"), Relation: relation,
					AgreedVersion: f("agreedVersion")})
			}
		}
	}
	return out
}

// SpecSyncSide is one side of a check: a product and its document set, read
// with its own model (its model version stamp).
type SpecSyncSide struct {
	// Product is the product's id, as the other side's register names it.
	Product string
	// Set is the product's documents.
	Set *SpecDocumentSet
	// ModelVersion is the model version stamp its documents were read with
	// (`major.minor`), "" when not known.
	ModelVersion string
}

// Model is the side's model.
func (s SpecSyncSide) Model() *SpecModel { return s.Set.Model }

// SpecSyncAgreed is the agreed version of one shared section: a fragment
// holding the section at Path, read with Model (nil: our side's).
type SpecSyncAgreed struct {
	Document *SpecDocument
	Path     string
	Model    *SpecModel
}

// SpecSyncDiffEntry is one difference of a shared section: a value at Path
// (relative to the section), Old and New (nil: absent on that side).
type SpecSyncDiffEntry struct {
	Path     string
	Old, New *string
}

// ToJSON is the canonical JSON form.
func (e SpecSyncDiffEntry) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("path", e.Path)
	m.Set("old", vcmpOptStr(e.Old))
	m.Set("new", vcmpOptStr(e.New))
	return m
}

// SpecSyncSectionResult is the verdict on one shared section.
type SpecSyncSectionResult struct {
	// Section is the register entry's id on the side that declares it.
	Section string
	// Side is `ours` or `partner` (an entry only the partner's register
	// holds).
	Side string
	// OurPath and PartnerPath are the section's path in ours and in the
	// partner's specification.
	OurPath, PartnerPath *string
	// Relation is the relation as declared: `equal` or `subset`.
	Relation string
	// Role is our role as declared: `provider` or `consumer`.
	Role *string
	// Verdict is the verdict.
	Verdict SpecSyncVerdict
	// Reason is why, for `oneSided`, `notComparable` and
	// `partnerUnavailable`.
	Reason *string
	// Entries are the differences.
	Entries []SpecSyncDiffEntry
	// NotComparable are the places only one side's model version has.
	NotComparable []string
	// OurChangeItems and PartnerChangeItems are the heading change ids at
	// and below the section, on each side.
	OurChangeItems, PartnerChangeItems []string
	// Agreed is whether an agreed version was compared with.
	Agreed bool
}

// ToJSON is the canonical JSON form.
func (r SpecSyncSectionResult) ToJSON() *YamlMap {
	entries := make([]interface{}, len(r.Entries))
	for i, e := range r.Entries {
		entries[i] = e.ToJSON()
	}
	relation := r.Relation
	if relation == "" {
		relation = "equal"
	}
	m := NewYamlMap()
	m.Set("section", r.Section)
	m.Set("side", r.Side)
	m.Set("ourPath", vcmpOptStr(r.OurPath))
	m.Set("partnerPath", vcmpOptStr(r.PartnerPath))
	m.Set("relation", relation)
	m.Set("role", vcmpOptStr(r.Role))
	m.Set("verdict", string(r.Verdict))
	m.Set("reason", vcmpOptStr(r.Reason))
	m.Set("agreed", r.Agreed)
	m.Set("entries", entries)
	m.Set("notComparable", syncStrs(r.NotComparable))
	m.Set("ourChangeItems", syncStrs(r.OurChangeItems))
	m.Set("partnerChangeItems", syncStrs(r.PartnerChangeItems))
	return m
}

func syncStrs(items []string) []interface{} {
	out := make([]interface{}, len(items))
	for i, s := range items {
		out[i] = s
	}
	return out
}

// SpecSyncResult is what SyncCheck answers.
type SpecSyncResult struct {
	// Product and PartnerProduct are our product and the partner's.
	Product, PartnerProduct string
	// PartnerAvailable is whether the partner's documents were given.
	PartnerAvailable bool
	// Sections are one result per shared section: ours in register order,
	// then the ones only the partner declares.
	Sections []SpecSyncSectionResult
}

// Clean reports whether every section is `equal` or `notComparable`.
func (r *SpecSyncResult) Clean() bool {
	for _, s := range r.Sections {
		clean := false
		for _, v := range KSyncCleanVerdicts {
			if s.Verdict == v {
				clean = true
			}
		}
		if !clean {
			return false
		}
	}
	return true
}

// Counts is the number of sections per verdict, every verdict named.
func (r *SpecSyncResult) Counts() *YamlMap {
	m := NewYamlMap()
	for _, v := range SpecSyncVerdicts() {
		n := 0
		for _, s := range r.Sections {
			if s.Verdict == v {
				n++
			}
		}
		m.Set(string(v), n)
	}
	return m
}

// ToJSON is the canonical JSON form.
func (r *SpecSyncResult) ToJSON() *YamlMap {
	sections := make([]interface{}, len(r.Sections))
	for i, s := range r.Sections {
		sections[i] = s.ToJSON()
	}
	m := NewYamlMap()
	m.Set("product", r.Product)
	m.Set("partnerProduct", r.PartnerProduct)
	m.Set("partnerAvailable", r.PartnerAvailable)
	m.Set("clean", r.Clean())
	m.Set("counts", r.Counts())
	m.Set("sections", sections)
	return m
}

// SyncCheck checks the shared sections ours declares with partnerProduct
// against the partner's copies (partner; nil: not given or not readable) and
// the agreed versions (agreed, by our register entry's id)
// (`tom_specs_release_cycles.md` §RCY-SYN-CHK). only (a synchronization
// point's sections; nil: every one) keeps only those of our entries, and
// leaves out the partner's unpaired ones.
func SyncCheck(ours SpecSyncSide, partner *SpecSyncSide, partnerProduct string,
	agreed map[string]SpecSyncAgreed, only []string) *SpecSyncResult {
	var mine []SpecSharedSection
	for _, e := range SharedSectionsOf(ours.Set) {
		if e.PartnerProduct != nil && *e.PartnerProduct == partnerProduct &&
			(only == nil || vcmpContains(only, e.ID)) {
			mine = append(mine, e)
		}
	}
	sections := []SpecSyncSectionResult{}
	if partner == nil {
		for _, e := range mine {
			_, isAgreed := agreed[e.ID]
			sections = append(sections, SpecSyncSectionResult{Section: e.ID, Side: "ours",
				OurPath: e.LocalSection, PartnerPath: e.PartnerSection, Relation: e.Relation, Role: e.Role,
				Verdict: SpecSyncVerdictPartnerUnavailable,
				Reason:  vcmpStrPtr("the documents of " + partnerProduct + " were not given or are not readable"),
				Agreed:  isAgreed})
		}
		return &SpecSyncResult{Product: ours.Product, PartnerProduct: partnerProduct, PartnerAvailable: false,
			Sections: sections}
	}

	var theirs []SpecSharedSection
	for _, e := range SharedSectionsOf(partner.Set) {
		if e.PartnerProduct != nil && *e.PartnerProduct == ours.Product {
			theirs = append(theirs, e)
		}
	}
	paired := map[string]bool{}
	for _, e := range mine {
		var match *SpecSharedSection
		for i := range theirs {
			t := theirs[i]
			if !paired[t.ID] && syncSamePlace(partner.Set, t.LocalSection, e.PartnerSection) &&
				syncSamePlace(ours.Set, t.PartnerSection, e.LocalSection) {
				match = &theirs[i]
				break
			}
		}
		if match != nil {
			paired[match.ID] = true
		}
		var a *SpecSyncAgreed
		if x, ok := agreed[e.ID]; ok {
			a = &x
		}
		sections = append(sections, syncCheckOne(ours, *partner, e, match, a))
	}
	if only == nil {
		for _, t := range theirs {
			if paired[t.ID] {
				continue
			}
			sections = append(sections, SpecSyncSectionResult{Section: t.ID, Side: "partner",
				OurPath: t.PartnerSection, PartnerPath: t.LocalSection, Relation: t.Relation,
				Role: syncOtherRole(t.Role), Verdict: SpecSyncVerdictOneSided,
				Reason: vcmpStrPtr(partnerProduct + " declares " + t.ID + "; " + ours.Product +
					" declares no share of " + syncOr(t.PartnerSection, "(no path)") + " with it")})
		}
	}
	return &SpecSyncResult{Product: ours.Product, PartnerProduct: partnerProduct, PartnerAvailable: true,
		Sections: sections}
}

func syncOr(s *string, fallback string) string {
	if s == nil {
		return fallback
	}
	return *s
}

func syncOtherRole(role *string) *string {
	if role == nil {
		return nil
	}
	switch *role {
	case "provider":
		return vcmpStrPtr("consumer")
	case "consumer":
		return vcmpStrPtr("provider")
	}
	return nil
}

func syncCheckOne(ours, partner SpecSyncSide, e SpecSharedSection, match *SpecSharedSection,
	agreed *SpecSyncAgreed) SpecSyncSectionResult {
	result := func(verdict SpecSyncVerdict, reason *string, entries []SpecSyncDiffEntry, notComparable,
		ourItems, partnerItems []string) SpecSyncSectionResult {
		return SpecSyncSectionResult{Section: e.ID, Side: "ours", OurPath: e.LocalSection,
			PartnerPath: e.PartnerSection, Relation: e.Relation, Role: e.Role, Verdict: verdict, Reason: reason,
			Entries: entries, NotComparable: notComparable, OurChangeItems: ourItems,
			PartnerChangeItems: partnerItems, Agreed: agreed != nil}
	}
	oneSided := func(reason string) SpecSyncSectionResult {
		return result(SpecSyncVerdictOneSided, vcmpStrPtr(reason), nil, nil, nil, nil)
	}
	if match == nil {
		return oneSided(partner.Product + " declares no share of " + syncOr(e.PartnerSection, "(no path)") +
			" with " + ours.Product)
	}
	roles := map[string]bool{}
	roles[syncOr(e.Role, "\x00")] = true
	roles[syncOr(match.Role, "\x00")] = true
	if len(roles) != 2 || !roles["provider"] || !roles["consumer"] {
		return oneSided("the two declarations do not pair a provider with a consumer (" +
			syncOr(e.Role, "-") + ", " + syncOr(match.Role, "-") +
			"): each consumer is checked against the provider only")
	}
	ourAt := ResolveSharedSection(ours.Set, syncOr(e.LocalSection, ""))
	theirAt := ResolveSharedSection(partner.Set, syncOr(e.PartnerSection, ""))
	if ourAt == nil {
		return oneSided(syncOr(e.LocalSection, "(no path)") + " holds nothing in " + ours.Product)
	}
	if theirAt == nil {
		return oneSided(syncOr(e.PartnerSection, "(no path)") + " holds nothing in " + partner.Product)
	}
	ourDoc := ours.Set.Get(ourAt.Document)
	theirDoc := partner.Set.Get(theirAt.Document)
	o := SharedSectionValues(ours.Model(), ourDoc, ourAt.Path)
	t := SharedSectionValues(partner.Model(), theirDoc, theirAt.Path)
	ourItems := syncChangeItems(ourDoc, ourAt.Path)
	partnerItems := syncChangeItems(theirDoc, theirAt.Path)
	subset := e.Relation == "subset"

	notComparable := map[string]bool{}
	comparableOnly := func(side map[string]string, other *SpecModel, otherSection string) {
		for key := range side {
			if !syncPlaceExists(other, otherSection, key) {
				notComparable[key] = true
				delete(side, key)
			}
		}
	}
	comparableOnly(o, partner.Model(), theirAt.Path)
	comparableOnly(t, ours.Model(), ourAt.Path)
	var a map[string]string
	if agreed != nil {
		model := agreed.Model
		if model == nil {
			model = ours.Model()
		}
		a = SharedSectionValues(model, agreed.Document, agreed.Path)
		for key := range a {
			if !syncPlaceExists(ours.Model(), ourAt.Path, key) || !syncPlaceExists(partner.Model(), theirAt.Path, key) {
				notComparable[key] = true
				delete(a, key)
			}
		}
	}
	nc := make([]string, 0, len(notComparable))
	for k := range notComparable {
		nc = append(nc, k)
	}
	vcmpSortStrings(nc)

	settled := func() SpecSyncVerdict {
		if len(nc) == 0 {
			return SpecSyncVerdictEqual
		}
		return SpecSyncVerdictNotComparable
	}
	var entries []SpecSyncDiffEntry
	var verdict SpecSyncVerdict
	if a == nil {
		entries = syncDiff(o, t, subset)
		if len(entries) == 0 {
			verdict = settled()
		} else {
			verdict = SpecSyncVerdictConflict
		}
	} else {
		here := syncDiff(a, o, false)
		there := syncDiff(a, t, subset)
		switch {
		case len(here) == 0 && len(there) == 0:
			entries = nil
			verdict = settled()
		case len(there) == 0:
			entries, verdict = here, SpecSyncVerdictChangedHere
		case len(here) == 0:
			entries, verdict = there, SpecSyncVerdictChangedThere
		default:
			entries = syncDiff(o, t, subset)
			if len(entries) == 0 {
				verdict = settled()
			} else {
				verdict = SpecSyncVerdictConflict
			}
		}
	}
	var reason *string
	if verdict == SpecSyncVerdictNotComparable {
		reason = vcmpStrPtr("places one model version has only: " + strings.Join(nc, ", "))
	}
	return result(verdict, reason, entries, nc, ourItems, partnerItems)
}

// syncDiff is the differences of to from from, sorted by place. Under subset
// only the places from holds count.
func syncDiff(from, to map[string]string, subset bool) []SpecSyncDiffEntry {
	keySet := map[string]bool{}
	for k := range from {
		keySet[k] = true
	}
	if !subset {
		for k := range to {
			keySet[k] = true
		}
	}
	keys := make([]string, 0, len(keySet))
	for k := range keySet {
		keys = append(keys, k)
	}
	vcmpSortStrings(keys)
	out := []SpecSyncDiffEntry{}
	for _, k := range keys {
		x, hx := from[k]
		y, hy := to[k]
		if hx != hy || x != y {
			var op, np *string
			if hx {
				op = vcmpStrPtr(x)
			}
			if hy {
				np = vcmpStrPtr(y)
			}
			out = append(out, SpecSyncDiffEntry{Path: k, Old: op, New: np})
		}
	}
	return out
}

// syncSamePlace reports whether a and b name one place of set.
func syncSamePlace(set *SpecDocumentSet, a, b *string) bool {
	if a == nil || b == nil {
		return false
	}
	if *a == *b {
		return true
	}
	x, y := ResolveSharedSection(set, *a), ResolveSharedSection(set, *b)
	return x != nil && y != nil && x.Document == y.Document && x.Path == y.Path
}

// SpecResolvedSection is a section of a document set: the document's name
// and the section's storage path.
type SpecResolvedSection struct {
	Document string
	Path     string
}

// ResolveSharedSection is the section path names in set, or nil when no
// document holds values under it. A segment may name a list item by its
// position (`EXTINT-ITEM-LST-1`) or by its section id (`EXTINT-ITEM-1`,
// stored or positional).
func ResolveSharedSection(set *SpecDocumentSet, path string) *SpecResolvedSection {
	if path == "" {
		return nil
	}
	refl := NewSpecReflection(set.Model)
	for _, n := range set.Names() {
		doc := set.Get(n)
		segs := SpecPathSegments(path)
		cur := segs[0]
		if !doc.HasValuesUnder(cur) {
			continue
		}
		ok := true
		for _, seg := range segs[1:] {
			cand := cur + "/" + seg
			if refl.Resolve(cand) != nil && doc.HasValuesUnder(cand) {
				cur = cand
				continue
			}
			found := ""
			for _, l := range doc.ListPaths() {
				if !strings.HasPrefix(l, cur+"/") || strings.Contains(l[len(cur)+1:], "/") {
					continue
				}
				items := doc.ListItems(l)
				pattern := ""
				if res := refl.Resolve(l); res != nil && res.Field != nil {
					pattern = res.Field.SectionIDPattern
				}
				lsegs := SpecPathSegments(l)
				for i := 0; i < len(items) && found == ""; i++ {
					stored, has := doc.ItemSectionID(items[i])
					if EffectiveListItemSectionID(stored, has, pattern, i+1, lsegs[len(lsegs)-1]) == seg {
						found = items[i]
					}
				}
				if found != "" {
					break
				}
			}
			if found == "" {
				ok = false
				break
			}
			cur = found
		}
		if ok && doc.HasValuesUnder(cur) {
			return &SpecResolvedSection{Document: n, Path: cur}
		}
	}
	return nil
}

// syncChangeItems are the heading change ids at and below path, sorted,
// each once.
func syncChangeItems(doc *SpecDocument, path string) []string {
	set := map[string]bool{}
	for _, p := range doc.ChangesPaths() {
		if p == path || strings.HasPrefix(p, path+"/") || syncItemOf(p, path) {
			ids, _ := doc.Changes(p)
			for _, id := range ids {
				if id != "" {
					set[id] = true
				}
			}
		}
	}
	out := make([]string, 0, len(set))
	for k := range set {
		out = append(out, k)
	}
	vcmpSortStrings(out)
	return out
}

// syncItemOf reports whether p is an item of the list path, or lies under
// one: `<path>-<n>` followed by the end or `/`.
func syncItemOf(p, path string) bool {
	if !strings.HasPrefix(p, path+"-") {
		return false
	}
	rest := p[len(path)+1:]
	i := 0
	for i < len(rest) && rest[i] >= '0' && rest[i] <= '9' {
		i++
	}
	return i > 0 && (i == len(rest) || rest[i] == '/')
}

// syncPlaceExists reports whether the relative place key of a section at
// section exists in model.
func syncPlaceExists(model *SpecModel, section, key string) bool {
	res := NewSpecReflection(model).Resolve(syncPlacePath(section, key))
	if res == nil {
		return false
	}
	hash := strings.Index(key, "#")
	if hash < 0 {
		return true
	}
	name := key[hash+1:]
	if res.Field == nil {
		return false
	}
	for _, f := range res.Field.FormFields {
		if f.Name == name {
			return true
		}
	}
	return false
}

var syncBracketID = regexp.MustCompile(`\[[^\]]*\]$`)

// syncPlacePath is the document path of key under section, a list item
// `X[id]` read as `X-1`, a form field `#f` and a headline `@headline`
// dropped; under a share of a whole list, its items beside the list's
// segment.
func syncPlacePath(section, key string) string {
	k := key
	if hash := strings.Index(k, "#"); hash >= 0 {
		k = k[:hash]
	}
	k = strings.TrimSuffix(k, "@headline")
	k = strings.TrimSuffix(k, "/")
	var raw, segs []string
	for _, s := range strings.Split(k, "/") {
		if s != "" {
			raw = append(raw, s)
			if loc := syncBracketID.FindStringIndex(s); loc != nil {
				segs = append(segs, s[:loc[0]]+"-1")
			} else {
				segs = append(segs, s)
			}
		}
	}
	own := SpecPathSegments(section)
	if len(raw) > 0 && strings.HasPrefix(raw[0], own[len(own)-1]+"[") {
		return strings.Join(append(append([]string{}, own[:len(own)-1]...), segs...), "/")
	}
	return strings.Join(append([]string{section}, segs...), "/")
}

// SharedSectionValues is every value of the section at path of doc, keyed
// relative to it: a content leaf by its relative path, a form field
// `<form path>#<field>`, a headline `<path>@headline`; a list item's segment
// written `<list>[<section id>]`. Derived places are left out; empty values
// are absent; texts are read as the release has them.
func SharedSectionValues(model *SpecModel, doc *SpecDocument, path string) map[string]string {
	refl := NewSpecReflection(model)
	out := map[string]string{}
	under := func(p string) bool {
		return p == path || strings.HasPrefix(p, path+"/") || syncItemOf(p, path)
	}
	text := func(v string) string {
		return strings.TrimSpace(SpecCompareViewText(v, SpecCompareViewRelease))
	}
	keyCache := map[string]string{}
	key := func(p string) string {
		if k, ok := keyCache[p]; ok {
			return k
		}
		k := syncRelativeKey(doc, model, path, p)
		keyCache[p] = k
		return k
	}
	derived := func(f *SpecField) bool {
		return f != nil && (f.DerivedFrom() != nil || f.SummaryOf() != nil)
	}
	for _, p := range doc.ContentPaths() {
		if !under(p) {
			continue
		}
		if res := refl.Resolve(p); res != nil && derived(res.Field) {
			continue
		}
		if v := text(doc.ContentOr(p)); v != "" {
			out[key(p)] = v
		}
	}
	for _, p := range doc.FormPaths() {
		if !under(p) {
			continue
		}
		var f *SpecField
		if res := refl.Resolve(p); res != nil {
			f = res.Field
		}
		if derived(f) {
			continue
		}
		for _, name := range doc.FormFieldNames(p) {
			if f != nil {
				skip := false
				for _, spec := range f.FormFields {
					if spec.Name == name {
						skip = spec.DerivedFrom != nil || spec.InverseOf != nil || spec.SummaryOf != nil
						break
					}
				}
				if skip {
					continue
				}
			}
			if v := text(doc.FormFieldOr(p, name)); v != "" {
				out[key(p)+"#"+name] = v
			}
		}
	}
	for _, p := range doc.HeadlinePaths() {
		if !under(p) {
			continue
		}
		v := strings.TrimSpace(doc.HeadlineOr(p))
		if v == "" {
			continue
		}
		k := key(p)
		if k == "" {
			out["@headline"] = v
		} else {
			out[k+"@headline"] = v
		}
	}
	return out
}

// syncRelativeKey is the key of p relative to section.
func syncRelativeKey(doc *SpecDocument, model *SpecModel, section, p string) string {
	full := SpecPathSegments(p)
	own := SpecPathSegments(section)
	anchor := len(own)
	if len(full) >= anchor && full[anchor-1] != own[len(own)-1] {
		anchor--
	}
	var out []string
	prefix := strings.Join(full[:anchor], "/")
	for i := anchor; i < len(full); i++ {
		seg := full[i]
		split, ok := SplitListItemSegment(seg)
		itemPath := prefix + "/" + seg
		if ok {
			listPath := prefix + "/" + split.Base
			items := doc.ListItems(listPath)
			if idx := vcmpIndexOf(items, itemPath); idx >= 0 {
				pattern := ""
				if res := NewSpecReflection(model).Resolve(listPath); res != nil && res.Field != nil {
					pattern = res.Field.SectionIDPattern
				}
				stored, has := doc.ItemSectionID(itemPath)
				id := EffectiveListItemSectionID(stored, has, pattern, idx+1, split.Base)
				out = append(out, split.Base+"["+id+"]")
				prefix = itemPath
				continue
			}
		}
		out = append(out, seg)
		prefix = itemPath
	}
	return strings.Join(out, "/")
}

// SpecSectionExtract is an extract: Document holding the section at Path and
// the Referenced entries of its own document, Fragments the entries of the
// other documents of the set, External the ids named but found in no
// document.
type SpecSectionExtract struct {
	Document   *SpecDocument
	Path       string
	Referenced []string
	External   []string
	// Fragments is a fragment per other document of the set holding
	// referenced entries, in the set's order.
	Fragments []SpecExtractFragment
}

// SpecExtractFragment is a fragment of an extract (SOM §12.9): the document
// Name of the set (its root RootType) with only the Referenced entries kept,
// in their own model places.
type SpecExtractFragment struct {
	// Name is the document's name in the set.
	Name string
	// RootType is the root type the document populates.
	RootType string
	// Document is the document with only the referenced entries kept.
	Document *SpecDocument
	// Referenced is the paths of the referenced entries.
	Referenced []string
}

// SectionExtract is the extract of the section at path of doc
// (`tom_specs_model_rules.md` §9.7.1; SOM §12.9): a document holding the
// section's subtree and, one level deep, the list entries of doc its
// reference fields name. The ids referenced but not found in doc are
// answered in External. SectionExtractInSet looks them up in the other
// documents of a set.
func SectionExtract(model *SpecModel, doc *SpecDocument, path string) *SpecSectionExtract {
	return SectionExtractInSet(model, doc, path, nil)
}

// SectionExtractInSet is SectionExtract with the other documents of set (the
// release's documents; nil: none): an id doc holds no entry of is looked up
// in them (doc itself, when the set holds it, is passed over): the first
// document that holds it gives the entry, the Blueprint looked in last, since
// a Phase 3 document holds the full entry of an id the Blueprint summarises.
// Each document that gives an entry becomes a fragment of its own
// (Fragments, in the set's order): the document with only those entries
// kept, in their own model places. The ids no document holds are answered in
// External.
func SectionExtractInSet(model *SpecModel, doc *SpecDocument, path string, set *SpecDocumentSet) *SpecSectionExtract {
	refl := NewSpecReflection(model)
	inSection := func(p string) bool {
		return p == path || strings.HasPrefix(p, path+"/") || syncItemOf(p, path)
	}
	var ids []string
	for _, p := range doc.FormPaths() {
		if !inSection(p) {
			continue
		}
		res := refl.Resolve(p)
		if res == nil || res.Field == nil {
			continue
		}
		for _, spec := range res.Field.FormFields {
			if len(spec.RefersTo) == 0 {
				continue
			}
			for _, id := range strings.Split(doc.FormFieldOr(p, spec.Name), ",") {
				t := strings.TrimSpace(id)
				if t != "" && !vcmpContains(ids, t) {
					ids = append(ids, t)
				}
			}
		}
	}
	referenced := []string{}
	var missing []string
	for _, id := range ids {
		at, ok := syncItemWithID(doc, model, id)
		if !ok {
			missing = append(missing, id)
		} else if !inSection(at) {
			referenced = append(referenced, at)
		}
	}

	// The ids the section's own document does not hold, from the other
	// documents of the set.
	var others []string
	if set != nil {
		blueprint := ""
		if set.BlueprintRoot != "" {
			blueprint, _ = set.NameOf(set.BlueprintRoot)
		}
		for _, n := range set.Names() {
			if n != blueprint && set.Get(n) != doc {
				others = append(others, n)
			}
		}
		if blueprint != "" && set.Get(blueprint) != doc {
			others = append(others, blueprint)
		}
	}
	found := map[string][]string{}
	external := []string{}
	for _, id := range missing {
		held := false
		for _, n := range others {
			at, ok := syncItemWithID(set.Get(n), model, id)
			if !ok {
				continue
			}
			found[n] = append(found[n], at)
			held = true
			break
		}
		if !held {
			external = append(external, id)
		}
	}
	fragments := []SpecExtractFragment{}
	if set != nil {
		for _, n := range set.Names() {
			paths, ok := found[n]
			if !ok {
				continue
			}
			fragments = append(fragments, SpecExtractFragment{
				Name:       n,
				RootType:   set.RootOf(n),
				Document:   syncKeepOnly(set.Get(n), paths),
				Referenced: paths,
			})
		}
	}
	return &SpecSectionExtract{
		Document:   syncKeepOnly(doc, append([]string{path}, referenced...)),
		Path:       path,
		Referenced: referenced,
		External:   external,
		Fragments:  fragments,
	}
}

// syncKeepOnly is a copy of doc holding only the subtrees at roots and the
// list structure that holds them.
func syncKeepOnly(doc *SpecDocument, roots []string) *SpecDocument {
	out := NewSpecDocument()
	out.ModelVersion = doc.ModelVersion
	out.LoadJSON(doc.ToJSON())
	keep := func(p string, roots []string) bool {
		for _, r := range roots {
			if p == r || strings.HasPrefix(p, r+"/") || syncItemOf(p, r) || strings.HasPrefix(r, p+"/") ||
				syncItemOf(r, p) {
				return true
			}
		}
		return false
	}

	// Keep the subtrees and the list structure that holds them; drop
	// everything else.
	for _, p := range out.ContentPaths() {
		if !keep(p, roots) {
			_ = out.SetContent(p, "")
		}
	}
	for _, p := range out.FormPaths() {
		if keep(p, roots) {
			continue
		}
		for _, n := range out.FormFieldNames(p) {
			out.SetFormField(p, n, "")
		}
	}
	for _, p := range out.HeadlinePaths() {
		if !keep(p, roots) {
			out.SetHeadline(p, "")
		}
	}
	for _, p := range out.CodeSpecPaths() {
		if !keep(p, roots) {
			out.SetCodeSpec(p, "")
		}
	}
	for _, p := range out.UnitsPaths() {
		if !keep(p, roots) {
			out.SetUnits(p, "")
		}
	}
	for _, p := range out.ChangesPaths() {
		if !keep(p, roots) {
			out.SetChanges(p, []string{})
		}
	}
	// Only the trailing items a list does not keep go, outer lists first (in
	// path order, as the stores are read): an item before a kept one stays,
	// empty, so the kept item keeps the position its path names.
	lists := out.ListPaths()
	sort.Strings(lists)
	for _, l := range lists {
		items := out.ListItems(l)
		for i := len(items) - 1; i >= 0; i-- {
			item := items[i]
			if keep(item, roots) || out.HasValuesUnder(item) {
				break
			}
			out.RemoveListItem(item)
		}
	}
	return out
}

// ExtractBodyDocuments is the documents of an extract's text (SOM §12.9),
// in order: the text split at each line that is `---` alone (a YAML document
// separator), each part as written; a text without one is one document. The
// first is the fragment of the section's own document, each later one a
// fragment of another document of the set holding its referenced entries.
func ExtractBodyDocuments(text string) []string {
	parts := syncDocumentSeparator.Split(text, -1)
	out := []string{parts[0]}
	for _, p := range parts[1:] {
		if strings.TrimSpace(p) != "" {
			out = append(out, p)
		}
	}
	return out
}

var syncDocumentSeparator = regexp.MustCompile(`(?m)^---$\n?`)

// AlignExtract is fragment, an extract of the section at path, with each
// list item along path at the position path names: each such item is found
// by the stored section id reference holds at that position and moved there,
// empty items standing in for the ones left out. Changes fragment and
// returns it.
func AlignExtract(model *SpecModel, fragment, reference *SpecDocument, path string) *SpecDocument {
	prefix := ""
	for _, seg := range SpecPathSegments(path) {
		target := seg
		if prefix != "" {
			target = prefix + "/" + seg
		}
		split, ok := SplitListItemSegment(seg)
		if ok && prefix != "" {
			listPath := prefix + "/" + split.Base
			id, hasID := reference.ItemSectionID(target)
			items := fragment.ListItems(listPath)
			cur, hasCur := fragment.ItemSectionID(target)
			if hasID && !(vcmpContains(items, target) && hasCur && cur == id) {
				var at []string
				for _, i := range items {
					if s, has := fragment.ItemSectionID(i); has && s == id {
						at = append(at, i)
					}
				}
				if len(at) == 1 && vcmpIndexOf(items, at[0]) < split.Seq-1 {
					item := at[0]
					for len(fragment.ListItems(listPath)) < split.Seq {
						fragment.AddListItem(listPath)
					}
					_, _ = fragment.MoveListItem(model, item, split.Seq-1, "")
				}
			}
		}
		prefix = target
	}
	return fragment
}

// syncItemWithID is the path of the list item of doc whose effective section
// id is id.
func syncItemWithID(doc *SpecDocument, model *SpecModel, id string) (string, bool) {
	refl := NewSpecReflection(model)
	for _, l := range doc.ListPaths() {
		items := doc.ListItems(l)
		pattern, resolved := "", false
		for i, item := range items {
			stored, has := doc.ItemSectionID(item)
			if has && stored == id {
				return item, true
			}
			if has {
				continue
			}
			if !resolved {
				resolved = true
				if res := refl.Resolve(l); res != nil && res.Field != nil {
					pattern = res.Field.SectionIDPattern
				}
			}
			segs := SpecPathSegments(l)
			if EffectiveListItemSectionID("", false, pattern, i+1, segs[len(segs)-1]) == id {
				return item, true
			}
		}
	}
	return "", false
}
