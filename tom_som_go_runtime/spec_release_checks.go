package somruntime

// The checks of a release's `PRM` together with its set
// (`tom_specs_model_rules.md` §2.7, the seven checks;
// `tom_specs_release_cycles.md` §RCY-PRM-CHK).
//
// ReleaseChecks runs the checks one release can decide alone: references,
// categories, blocked features, heading change ids, defect details and
// delivery. ReleaseLineFindings runs the one that needs a product's other
// releases: version, base and the releases in work per line.

import (
	"regexp"
	"sort"
	"strings"
)

// SpecReleaseFindingCode says which check found a finding; findings sort by
// it in the order the constants are declared.
type SpecReleaseFindingCode int

// The finding codes, in the order findings sort by.
const (
	// SpecReleaseFindingPrmReference: a reference names nothing it may name.
	SpecReleaseFindingPrmReference SpecReleaseFindingCode = iota
	// SpecReleaseFindingPrmCategory: the release kind does not take an item's
	// category.
	SpecReleaseFindingPrmCategory
	// SpecReleaseFindingPrmBlockedFeature: a feature needs a dependency change
	// still unavailable.
	SpecReleaseFindingPrmBlockedFeature
	// SpecReleaseFindingPrmUnnamedChange: a heading change id names no item.
	SpecReleaseFindingPrmUnnamedChange
	// SpecReleaseFindingPrmUnchangedItem: a changed item no heading names.
	SpecReleaseFindingPrmUnchangedItem
	// SpecReleaseFindingPrmDefectDetail: a category F item's defect detail
	// lacks a part.
	SpecReleaseFindingPrmDefectDetail
	// SpecReleaseFindingPrmClarificationOrigin: a clarification origin names
	// no category F item.
	SpecReleaseFindingPrmClarificationOrigin
	// SpecReleaseFindingPrmDelivery: the delivery record disagrees with the
	// change set or the status.
	SpecReleaseFindingPrmDelivery
	// SpecReleaseFindingPrmVersion: a version is not unique in its product.
	SpecReleaseFindingPrmVersion
	// SpecReleaseFindingPrmBase: a base is no released release of the
	// product.
	SpecReleaseFindingPrmBase
	// SpecReleaseFindingPrmLineInWork: a line has more than one release that
	// is not an emergency in work.
	SpecReleaseFindingPrmLineInWork
)

var specReleaseFindingCodeNames = []string{
	"prmReference", "prmCategory", "prmBlockedFeature", "prmUnnamedChange",
	"prmUnchangedItem", "prmDefectDetail", "prmClarificationOrigin", "prmDelivery",
	"prmVersion", "prmBase", "prmLineInWork",
}

// Name is the code's name (`prmReference`, …).
func (c SpecReleaseFindingCode) Name() string {
	if int(c) >= 0 && int(c) < len(specReleaseFindingCodeNames) {
		return specReleaseFindingCodeNames[c]
	}
	return ""
}

// SpecReleaseFinding is one finding of the release checks.
type SpecReleaseFinding struct {
	Code SpecReleaseFindingCode
	// Document is the `PRM`'s name.
	Document string
	Path     string
	Message  string
	// Info is severity `info`, else `finding`.
	Info     bool
	Field    *string
	Concerns *string
}

// Severity is `finding` or `info`.
func (f SpecReleaseFinding) Severity() string {
	if f.Info {
		return "info"
	}
	return "finding"
}

// ToJSON is `{code, severity, document, path, field, concerns, message}`.
func (f SpecReleaseFinding) ToJSON() string {
	return "{\"code\":\"" + f.Code.Name() + "\",\"severity\":\"" + f.Severity() +
		"\",\"document\":" + jsJSONString(f.Document) +
		",\"path\":" + jsJSONString(f.Path) + ",\"field\":" + relJS(f.Field) +
		",\"concerns\":" + relJS(f.Concerns) +
		",\"message\":" + jsJSONString(f.Message) + "}"
}

// SpecReleaseKinds are the release kinds, in the model's order
// (`ReleaseKind`).
func SpecReleaseKinds() []string {
	return []string{"initial", "emergency", "patch", "minor", "major"}
}

// SpecChangeCategories are the change categories A to F, in the model's
// order (`ChangeCategory`).
func SpecChangeCategories() []string {
	return []string{"aRequest", "bInternal", "cFeature", "dFix", "eCoreIdea", "fDefect"}
}

// SpecReleaseCategoryCell is one category a release kind takes, with its
// condition (`yes`, `urgent`, `fixSized` or `notBlocked`).
type SpecReleaseCategoryCell struct {
	Category, Condition string
}

// SpecReleaseCategoryRow is a release kind with the categories it takes, in
// the model's order.
type SpecReleaseCategoryRow struct {
	Kind  string
	Cells []SpecReleaseCategoryCell
}

// ReleaseCategoryTable is which categories each release kind takes
// (`tom_specs_release_cycles.md` §RCY-MOD-KND), in the model's order. The
// initial development accepts no category.
func ReleaseCategoryTable() []SpecReleaseCategoryRow {
	return []SpecReleaseCategoryRow{
		{"initial", nil},
		{"emergency", []SpecReleaseCategoryCell{{"dFix", "urgent"}, {"fDefect", "urgent"}}},
		{"patch", []SpecReleaseCategoryCell{{"aRequest", "fixSized"}, {"dFix", "yes"}, {"fDefect", "yes"}}},
		{"minor", []SpecReleaseCategoryCell{{"aRequest", "yes"}, {"bInternal", "yes"},
			{"cFeature", "notBlocked"}, {"dFix", "yes"}, {"fDefect", "yes"}}},
		{"major", []SpecReleaseCategoryCell{{"aRequest", "yes"}, {"bInternal", "yes"},
			{"cFeature", "yes"}, {"dFix", "yes"}, {"eCoreIdea", "yes"}, {"fDefect", "yes"}}},
	}
}

// ReleaseCategoryCondition is the condition on which a release of kind takes
// an item of category; ok false when it does not take it.
func ReleaseCategoryCondition(kind, category string) (string, bool) {
	for _, row := range ReleaseCategoryTable() {
		if row.Kind != kind {
			continue
		}
		for _, c := range row.Cells {
			if c.Category == category {
				return c.Condition, true
			}
		}
		return "", false
	}
	return "", false
}

// ReleaseCategoryTableJSON is ReleaseCategoryTable as compact JSON.
func ReleaseCategoryTableJSON() string {
	rows := []string{}
	for _, row := range ReleaseCategoryTable() {
		cells := []string{}
		for _, c := range row.Cells {
			cells = append(cells, jsJSONString(c.Category)+":"+jsJSONString(c.Condition))
		}
		rows = append(rows, jsJSONString(row.Kind)+":{"+strings.Join(cells, ",")+"}")
	}
	return "{" + strings.Join(rows, ",") + "}"
}

func relHasKind(kind string) bool {
	for _, row := range ReleaseCategoryTable() {
		if row.Kind == kind {
			return true
		}
	}
	return false
}

// ReleaseRegistryIDs are the ids the list entries of documents declare, by
// the section id of their element class (`FPE`, `FRE`, `STAGE`, …): each
// entry's stored id, else its positional one, in list order (lists sorted by
// path).
func ReleaseRegistryIDs(model *SpecModel, documents []*SpecDocument) map[string][]string {
	refl := NewSpecReflection(model)
	ids := map[string][]string{}
	for _, d := range documents {
		lists := d.ListPaths()
		sort.Strings(lists)
		for _, listPath := range lists {
			listRes := refl.Resolve(listPath)
			pattern := ""
			var stem string
			if listRes != nil && listRes.Field != nil {
				pattern = listRes.Field.SectionIDPattern
				stem = listRes.Field.Name
			} else {
				stem = listPath[strings.LastIndexByte(listPath, '/')+1:]
			}
			for i, item := range d.ListItems(listPath) {
				r := refl.Resolve(item)
				if r == nil || r.TargetClass == nil || r.TargetClass.SectionID == "" {
					continue
				}
				sectionID := r.TargetClass.SectionID
				stored, has := d.ItemSectionID(item)
				id := EffectiveListItemSectionID(stored, has, pattern, i+1, stem)
				if !relContains(ids[sectionID], id) {
					ids[sectionID] = append(ids[sectionID], id)
				}
			}
		}
	}
	return ids
}

// ReleaseChecks are the checks of the release of set
// (`tom_specs_model_rules.md` §2.7, checks 1 to 5 and 7). A set without a
// `PRM` answers no finding. atGate: the defect details are complete at a
// gate, so a missing part is a finding; before it, an info entry. Sorted by
// code, then path, field, concerns and message. An error when the release
// does not read (ReadSpecRelease).
func ReleaseChecks(set *SpecDocumentSet, atGate bool) ([]SpecReleaseFinding, error) {
	release, err := ReadSpecRelease(set)
	if err != nil {
		return nil, err
	}
	if release == nil {
		return []SpecReleaseFinding{}, nil
	}
	return ReleaseFindings(release, atGate), nil
}

// ReleaseFindings are ReleaseChecks of a release already read.
func ReleaseFindings(release *SpecRelease, atGate bool) []SpecReleaseFinding {
	c := &relChecks{r: release, atGate: atGate, out: []SpecReleaseFinding{}}
	c.references()
	c.categories()
	c.blockedFeatures()
	c.changeIDs()
	c.defects()
	c.delivery()
	return SortReleaseFindings(c.out)
}

// SortReleaseFindings sorts findings in place into the order ReleaseChecks
// answers them (stable) and answers them.
func SortReleaseFindings(findings []SpecReleaseFinding) []SpecReleaseFinding {
	or := func(s *string) string {
		if s == nil {
			return ""
		}
		return *s
	}
	sort.SliceStable(findings, func(i, j int) bool {
		a, b := findings[i], findings[j]
		if a.Code != b.Code {
			return a.Code < b.Code
		}
		if a.Path != b.Path {
			return a.Path < b.Path
		}
		if af, bf := or(a.Field), or(b.Field); af != bf {
			return af < bf
		}
		if ac, bc := or(a.Concerns), or(b.Concerns); ac != bc {
			return ac < bc
		}
		return a.Message < b.Message
	})
	return findings
}

// ReleaseLineOf is the line of a release: its `line`, else `<major>.x` of its
// version, else "".
func ReleaseLineOf(release SpecReleasePart) string {
	if !relIsEmpty(release.Line) {
		return *release.Line
	}
	version := ""
	if release.Version != nil {
		version = *release.Version
	}
	if dot := strings.IndexByte(version, '.'); dot > 0 {
		return version[:dot] + ".x"
	}
	return ""
}

var relISODate = regexp.MustCompile(`^[0-9]{4}-[0-9]{2}-[0-9]{2}`)

// relDateOf is the `YYYY-MM-DD` an ISO 8601 date or date-time starts with,
// or "" with ok false.
func relDateOf(v *string) (string, bool) {
	if v == nil {
		return "", false
	}
	m := relISODate.FindString(*v)
	return m, m != ""
}

// DependencyChangeAvailable reports whether the dependency change d is
// available for a release planned for plannedRelease: every todo it filed
// is completed, or it is due on or before the planned date.
func DependencyChangeAvailable(d SpecDependencyChange, plannedRelease *string) bool {
	if len(d.Generated) > 0 {
		all := true
		for _, g := range d.Generated {
			if !relIs(g.Status, "completed") {
				all = false
				break
			}
		}
		if all {
			return true
		}
	}
	dueText := d.Due
	if d.PlannedAvailability != nil {
		dueText = d.PlannedAvailability
	}
	due, okDue := relDateOf(dueText)
	planned, okPlanned := relDateOf(plannedRelease)
	return okDue && okPlanned && due <= planned
}

// ReleaseLineFindings is check 6 over a product's releases: every version
// unique in its product (`prmVersion`), every base a released release of the
// product (`prmBase`), at most one release that is not an emergency in work
// per line (`prmLineInWork`). In the order given.
func ReleaseLineFindings(releases []*SpecRelease) []SpecReleaseFinding {
	out := []SpecReleaseFinding{}
	seen := map[string]*SpecRelease{}
	inWork := map[string]*SpecRelease{}
	finding := func(code SpecReleaseFindingCode, document, path, message, field, concerns string) SpecReleaseFinding {
		return SpecReleaseFinding{Code: code, Document: document, Path: path, Message: message,
			Field: relStrPtr(field), Concerns: relStrPtr(concerns)}
	}
	for _, r := range releases {
		rel := r.Release
		product := ""
		if rel.Product != nil {
			product = *rel.Product
		}
		if !relIsEmpty(rel.Version) {
			version := *rel.Version
			key := product + "@" + version
			if other, ok := seen[key]; ok {
				out = append(out, finding(SpecReleaseFindingPrmVersion, r.PrmName, rel.Path,
					"version "+version+" of "+product+" is the version of "+other.PrmName+" too",
					"version", other.PrmName))
			} else {
				seen[key] = r
			}
		}
		if !relIsEmpty(rel.Base) && !relIs(rel.Kind, "initial") {
			base := *rel.Base
			var found *SpecRelease
			for _, o := range releases {
				if relEq(o.Release.Product, rel.Product) && relEq(o.Release.Version, rel.Base) {
					found = o
					break
				}
			}
			if found == nil {
				out = append(out, finding(SpecReleaseFindingPrmBase, r.PrmName, rel.Path,
					"the base "+base+" is no release of "+product, "base", base))
			} else if !relIs(found.Release.Status, "released") {
				status := "without a status"
				if found.Release.Status != nil {
					status = *found.Release.Status
				}
				out = append(out, finding(SpecReleaseFindingPrmBase, r.PrmName, rel.Path,
					"the base "+base+" is "+status+", not released", "base", found.PrmName))
			}
		}
		if relIs(rel.Status, "inWork") && !relIs(rel.Kind, "emergency") {
			line := ReleaseLineOf(rel)
			key := product + "@" + line
			if other, ok := inWork[key]; ok {
				out = append(out, finding(SpecReleaseFindingPrmLineInWork, r.PrmName, rel.Path,
					"line "+line+" of "+product+" has "+other.PrmName+
						" in work already; one release that is not an emergency is in work per line",
					"status", other.PrmName))
			} else {
				inWork[key] = r
			}
		}
	}
	return out
}

// --- helpers ------------------------------------------------------------------

var (
	relChangedItemStatuses   = []string{"specified", "realized", "delivered"}
	relLeftItemStatuses      = []string{"dropped", "moved"}
	relCodeOnlyRootCauses    = []string{"f1TestNotDerived", "f2TestWrong"}
	relFeatureRegistry       = []string{"FPE"}
	relRequirementRegistries = []string{"FRE", "TERQ", "SECRQ", "ORRQ"}
	relStageRegistry         = []string{"STAGE"}
	// relDeferredRegistry is the deferred scope register of the Blueprint.
	relDeferredRegistry      = []string{"DFSCP"}
	relSharedSectionRegistry = []string{"SHSEC"}
)

func relContains(v []string, s string) bool {
	for _, x := range v {
		if x == s {
			return true
		}
	}
	return false
}

func relContainsPtr(v []string, s *string) bool { return s != nil && relContains(v, *s) }

func relIsEmpty(s *string) bool { return s == nil || *s == "" }

func relIs(s *string, v string) bool { return s != nil && *s == v }

func relEq(a, b *string) bool {
	if a == nil || b == nil {
		return a == nil && b == nil
	}
	return *a == *b
}

func relIsCheckSpace(c byte) bool { return c == ' ' || c == '\t' || c == '\n' || c == '\r' }

// relChecks is one run of the checks of a release.
type relChecks struct {
	r           *SpecRelease
	atGate      bool
	out         []SpecReleaseFinding
	declaredIDs map[string][]string
}

func (c *relChecks) add(code SpecReleaseFindingCode, path, message string, field, concerns *string, info bool) {
	c.out = append(c.out, SpecReleaseFinding{Code: code, Document: c.r.PrmName, Path: path,
		Message: message, Info: info, Field: field, Concerns: concerns})
}

func (c *relChecks) taken() []*SpecChangeItem {
	v := []*SpecChangeItem{}
	for i := range c.r.ChangeItems {
		if !relContainsPtr(relLeftItemStatuses, c.r.ChangeItems[i].Status) {
			v = append(v, &c.r.ChangeItems[i])
		}
	}
	return v
}

func (c *relChecks) itemIDs() map[string]bool {
	ids := map[string]bool{}
	for _, i := range c.r.ChangeItems {
		ids[i.ID] = true
	}
	return ids
}

// specDocuments are the set's documents but the `PRM`, in set order.
func (c *relChecks) specDocuments() []*SpecDocument {
	v := []*SpecDocument{}
	for _, n := range c.r.Set.Names() {
		if n != c.r.PrmName {
			v = append(v, c.r.Set.Get(n))
		}
	}
	return v
}

func (c *relChecks) declared() map[string][]string {
	if c.declaredIDs == nil {
		c.declaredIDs = ReleaseRegistryIDs(c.r.Set.Model, c.specDocuments())
	}
	return c.declaredIDs
}

// --- 1. References ---

func (c *relChecks) registry(blueprintChecked bool, path, field string, ids, registries []string, what string) {
	if !blueprintChecked {
		return
	}
	for _, id := range ids {
		found := false
		for _, g := range registries {
			if relContains(c.declared()[g], id) {
				found = true
				break
			}
		}
		if found {
			continue
		}
		c.add(SpecReleaseFindingPrmReference, path,
			what+" "+id+" is declared by no entry of "+strings.Join(registries, ", ")+" in the set",
			relStrPtr(field), relStrPtr(id), false)
	}
}

func (c *relChecks) item(ids map[string]bool, path, field string, id *string, what string) {
	if relIsEmpty(id) || ids[*id] {
		return
	}
	c.add(SpecReleaseFindingPrmReference, path, what+" "+*id+" is no item of the change set",
		relStrPtr(field), id, false)
}

func (c *relChecks) provider(providerIDs map[string]bool, path, field string, id *string) {
	if relIsEmpty(id) || providerIDs[*id] {
		return
	}
	c.add(SpecReleaseFindingPrmReference, path, "provider "+*id+" is no provider of the release",
		relStrPtr(field), id, false)
}

func (c *relChecks) version(path, field string, version *string, what string) {
	if relIsEmpty(version) || IsReleaseVersion(*version) {
		return
	}
	c.add(SpecReleaseFindingPrmReference, path,
		what+" \""+*version+"\" is no release version (major.minor.patch)",
		relStrPtr(field), version, false)
}

func (c *relChecks) neededByRelease(at string, d SpecDependencyChange, product *string) {
	const field = "spec.neededBy.release"
	named := d.NeededByProduct()
	if named != nil && product != nil && *named != *product {
		c.add(SpecReleaseFindingPrmReference, at,
			"the release "+*d.NeededByRelease+" that needs the dependency change is one of "+
				*named+", not of "+*product,
			relStrPtr(field), d.NeededByRelease, false)
	}
	c.version(at, field, d.NeededByVersion(), "the release that needs it")
}

func (c *relChecks) interfaceRef(at string, path *string) {
	if relIsEmpty(path) {
		return
	}
	set := c.r.Set
	root := *path
	if slash := strings.IndexByte(root, '/'); slash >= 0 {
		root = root[:slash]
	}
	known := false
	for _, x := range set.Model.Roots {
		if root == x.SectionID {
			known = true
			break
		}
	}
	name, hasName := "", false
	if known {
		name, hasName = set.NameOf(root)
	}
	field := relStrPtr("spec.interface")
	if known && !hasName {
		c.add(SpecReleaseFindingPrmReference, at,
			"the interface "+*path+" is in a "+root+
				" document the set does not hold; it is not checked",
			field, path, true)
		return
	}
	if known && set.Get(name).HasValuesUnder(*path) {
		return
	}
	message := "the interface " + *path + " names no document root of the model"
	if known {
		message = "the interface " + *path + " holds nothing in " + name
	}
	c.add(SpecReleaseFindingPrmReference, at, message, field, path, false)
}

func relOne(v *string) []string {
	if relIsEmpty(v) {
		return []string{}
	}
	return []string{*v}
}

func (c *relChecks) references() {
	rel := c.r.Release
	base := relStrPtr("base")
	if relIs(rel.Kind, "initial") {
		if !relIsEmpty(rel.Base) {
			c.add(SpecReleaseFindingPrmReference, rel.Path,
				"the initial development has no base release, but names "+*rel.Base,
				base, rel.Base, false)
		}
	} else if relIsEmpty(rel.Base) {
		c.add(SpecReleaseFindingPrmReference, rel.Path,
			"a release that is not the initial development names its base release",
			base, nil, false)
	} else {
		c.version(rel.Path, "base", rel.Base, "the base release")
	}
	for _, t := range rel.TakenIn {
		c.version(t.Path+"/content", "version", t.Version, "a release taken in")
	}
	for _, p := range rel.Replays {
		c.version(p.Path+"/content", "version", p.Version, "a replayed release")
	}

	blueprintChecked := c.r.BlueprintName != nil
	if !blueprintChecked {
		rootPath := c.r.ChangeSetPath
		if slash := strings.IndexByte(rootPath, '/'); slash >= 0 {
			rootPath = rootPath[:slash]
		}
		c.add(SpecReleaseFindingPrmReference, rootPath,
			"the set holds no Solution Blueprint: the references into it "+
				"(features, requirements, stages, shared sections) are not checked",
			nil, nil, true)
	}

	ids := c.itemIDs()
	replayed := map[string]bool{}
	for _, p := range rel.Replays {
		if p.Version != nil {
			replayed[*p.Version] = true
		}
	}
	for _, i := range c.r.ChangeItems {
		c.registry(blueprintChecked, i.FormPath(), "features", i.Features, relFeatureRegistry, "feature")
		c.registry(blueprintChecked, i.FormPath(), "requirements", i.Requirements,
			relRequirementRegistries, "requirement")
		c.registry(blueprintChecked, i.FormPath(), "stages", i.Stages, relStageRegistry, "stage")
		if !relIsEmpty(i.Replaces) {
			replaces := *i.Replaces
			ref, ok := ParseSpecChangeItemRef(replaces)
			if !ok || !ref.Qualified() {
				c.add(SpecReleaseFindingPrmReference, i.FormPath(),
					"replaces \""+replaces+"\" is no item of a replayed release, <version>:CHI-ITEM-<n>",
					relStrPtr("replaces"), relStrPtr(replaces), false)
			} else if !replayed[*ref.Version] {
				c.add(SpecReleaseFindingPrmReference, i.FormPath(),
					"replaces "+replaces+", but "+*ref.Version+" is no release this release replays",
					relStrPtr("replaces"), relStrPtr(replaces), false)
			}
		}
		if i.Defect != nil {
			for _, g := range i.Defect.SameGapElsewhere {
				c.item(ids, g.Path+"/content", "closedBy", g.ClosedBy, "the closing item")
			}
		}
	}

	providerIDs := map[string]bool{}
	for _, p := range c.r.Providers {
		providerIDs[p.ID] = true
	}

	for _, s := range c.r.SyncPoints {
		c.provider(providerIDs, s.Path+"/content", "partnerProduct", s.PartnerProduct)
		if s.SharedSectionsPath != nil {
			c.registry(blueprintChecked, *s.SharedSectionsPath, "refs", s.SharedSections,
				relSharedSectionRegistry, "shared section")
		}
	}

	for _, d := range c.r.DependencyChanges {
		at := d.Address()
		c.provider(providerIDs, at, "spec.provider", d.Provider)
		c.interfaceRef(at, d.InterfacePath)
		later := d.NeededByOtherRelease(rel.Version)
		if d.NeededByRelease != nil {
			c.neededByRelease(at, d, rel.Product)
		}
		// A later release's change items are that release's, not this one's.
		if !later {
			for _, id := range d.NeededByChangeItems {
				c.item(ids, at, "spec.neededBy.changeItems", relStrPtr(id), "the change item")
			}
		}
		c.registry(blueprintChecked, at, "spec.neededBy.features", d.NeededByFeatures,
			relFeatureRegistry, "feature")
		c.registry(blueprintChecked, at, "spec.neededBy.stages", d.NeededByStages,
			relStageRegistry, "stage")
		c.registry(blueprintChecked, at, "spec.neededBy.deferred", d.NeededByDeferred,
			relDeferredRegistry, "deferred item")
		// As Dart interpolates it: a missing product or version reads `null`.
		product, version := "null", "null"
		if rel.Product != nil {
			product = *rel.Product
		}
		if rel.Version != nil {
			version = *rel.Version
		}
		own := product + "@" + version + "#"
		for _, q := range d.ChangeItems {
			if !strings.HasPrefix(q, own) {
				continue
			}
			c.item(ids, at, "spec.changeItems", relStrPtr(q[len(own):]), "the change item")
		}
	}

	dlr := c.r.DeliveryRecord
	c.registry(blueprintChecked, dlr.FormPath(), "stagesDelivered", dlr.StagesDelivered,
		relStageRegistry, "stage")
	for _, e := range dlr.Items {
		c.item(ids, e.Path+"/content", "changeItem", e.ChangeItem, "the change item")
	}
	for _, s := range dlr.SwitchedOff {
		c.registry(blueprintChecked, s.Path+"/content", "feature", relOne(s.Feature),
			relFeatureRegistry, "feature")
	}
	for _, f := range dlr.FeatureStatus {
		c.registry(blueprintChecked, f.Path+"/content", "feature", relOne(f.Feature),
			relFeatureRegistry, "feature")
	}
}

// --- 2. Categories ---

func (c *relChecks) categories() {
	kind := c.r.Release.Kind
	if kind == nil || !relHasKind(*kind) {
		message := "the release has no kind, so no category can be checked"
		if kind != nil {
			message = "the kind \"" + *kind + "\" is no release kind (" +
				strings.Join(SpecReleaseKinds(), ", ") + ")"
		}
		c.add(SpecReleaseFindingPrmCategory, c.r.Release.Path, message, relStrPtr("kind"), kind, false)
		return
	}
	field := relStrPtr("category")
	for _, i := range c.taken() {
		category := i.Category
		if category == nil || !relContains(SpecChangeCategories(), *category) {
			message := i.ID + " has no category"
			if category != nil {
				message = i.ID + " has the category \"" + *category + "\", which is none of " +
					strings.Join(SpecChangeCategories(), ", ")
			}
			c.add(SpecReleaseFindingPrmCategory, i.FormPath(), message, field, category, false)
			continue
		}
		condition, ok := ReleaseCategoryCondition(*kind, *category)
		switch {
		case !ok:
			var message string
			if *kind == "initial" {
				message = "the initial development has no change set; " + i.ID + " (" + *category +
					") is not taken"
			} else {
				article := "a"
				if *kind == "emergency" {
					article = "an"
				}
				message = article + " " + *kind + " release takes no " + *category + " item (" + i.ID + ")"
			}
			c.add(SpecReleaseFindingPrmCategory, i.FormPath(), message, field, category, false)
		case condition == "urgent":
			c.add(SpecReleaseFindingPrmCategory, i.FormPath(),
				"an emergency takes "+i.ID+" ("+*category+
					") only when it is urgent: confirmed by a person in the planning review",
				field, category, true)
		case condition == "fixSized":
			c.add(SpecReleaseFindingPrmCategory, i.FormPath(),
				"a patch takes "+i.ID+" ("+*category+
					") only when it is fix-sized: confirmed by a person in the planning review",
				field, category, true)
		}
	}
}

// --- 3. Blocked features ---

func (c *relChecks) blockedFeatures() {
	planned := c.r.Release.PlannedRelease
	for _, i := range c.taken() {
		if !relIs(i.Category, "cFeature") {
			continue
		}
		for _, f := range i.Features {
			for _, d := range c.r.DependencyChanges {
				if !relContains(d.NeededByFeatures, f) || DependencyChangeAvailable(d, planned) {
					continue
				}
				c.add(SpecReleaseFindingPrmBlockedFeature, i.FormPath(),
					"feature "+f+" of "+i.ID+" needs "+d.ID+", which is still unavailable for this release",
					relStrPtr("features"), relStrPtr(d.Address()), false)
			}
		}
	}
}

// --- 4. Heading change ids ---

func (c *relChecks) changeIDs() {
	ids := c.itemIDs()
	takenIn := map[string]bool{}
	for _, t := range c.r.Release.TakenIn {
		if t.Version != nil {
			takenIn[*t.Version] = true
		}
	}
	named := map[string]bool{}
	for _, name := range c.r.Set.Names() {
		d := c.r.Set.Get(name)
		for _, path := range d.ChangesPaths() {
			items, _ := d.Changes(path)
			for _, text := range items {
				ref, ok := ParseSpecChangeItemRef(text)
				if !ok {
					continue // changesMalformed, the instance tier's
				}
				if !ref.Qualified() {
					named[ref.ID] = true
					if ids[ref.ID] {
						continue
					}
					c.add(SpecReleaseFindingPrmUnnamedChange, c.r.ChangeSetPath,
						"the heading change id "+ref.ID+" names no item of the change set",
						nil, relStrPtr(path), false)
				} else if !takenIn[*ref.Version] {
					c.add(SpecReleaseFindingPrmUnnamedChange, c.r.Release.Path,
						"the heading change id "+ref.String()+" names release "+*ref.Version+
							", which is not taken in",
						relStrPtr("takenIn"), relStrPtr(path), false)
				}
			}
		}
	}
	for _, i := range c.r.ChangeItems {
		if !relContainsPtr(relChangedItemStatuses, i.Status) || named[i.ID] {
			continue
		}
		if relIs(i.Category, "fDefect") && i.Defect != nil &&
			relContainsPtr(relCodeOnlyRootCauses, i.Defect.RootCause) {
			continue
		}
		c.add(SpecReleaseFindingPrmUnchangedItem, i.Path,
			i.ID+" is "+*i.Status+" but no heading names it among its change ids", nil, nil, false)
	}
}

// --- 5. Defect details ---

func (c *relChecks) missing(i *SpecChangeItem, at, field, what string) {
	suffix := " yet (a gate requires it)"
	if c.atGate {
		suffix = ""
	}
	c.add(SpecReleaseFindingPrmDefectDetail, at, i.ID+" has no "+what+suffix,
		relStrPtr(field), nil, !c.atGate)
}

func (c *relChecks) defects() {
	for _, i := range c.taken() {
		if !relIs(i.Category, "fDefect") {
			continue
		}
		d := i.Defect
		at := i.Path + "/defectDetail"
		if d != nil {
			at = d.Path
		}
		if d == nil || relIsEmpty(d.RootCause) {
			c.missing(i, at, "rootCause", "root cause")
		}
		if d == nil || len(d.Clarifications) == 0 {
			c.missing(i, at, "clarifications", "clarification")
		}
		if d == nil || len(d.RegressionTests) == 0 {
			c.missing(i, at, "regressionTests", "regression test")
		}
		red, green := false, false
		if d != nil {
			for _, e := range d.Evidence {
				red = red || (relIs(e.Side, "base") && relIs(e.Result, "fail"))
				green = green || (relIs(e.Side, "release") && relIs(e.Result, "pass"))
			}
		}
		if !red {
			c.missing(i, at, "evidence", "red run on the base (a base run that fails)")
		}
		if !green {
			c.missing(i, at, "evidence", "green run on the release (a release run that passes)")
		}
		if d == nil || relIsEmpty(d.EscapeNote) {
			c.missing(i, at, "escapeNote", "escape note")
		}
	}

	version := c.r.Release.Version
	if relIsEmpty(version) {
		return
	}
	for _, d := range c.specDocuments() {
		paths := d.FormPaths()
		sort.Strings(paths)
		for _, path := range paths {
			raw, ok := d.FormField(path, "origin")
			if !ok {
				continue
			}
			origin := relTrim(raw, relIsCheckSpace)
			if origin == "" {
				continue
			}
			ref, ok := ParseSpecChangeItemRef(origin)
			if !ok || !relEq(ref.Version, version) {
				continue
			}
			it := c.r.Item(ref.ID)
			if it != nil && relIs(it.Category, "fDefect") {
				continue
			}
			message := "the clarification origin " + origin + " names no item of the change set"
			if it != nil {
				message = "the clarification origin " + origin + " names " + ref.ID +
					", which is no category F item"
			}
			c.add(SpecReleaseFindingPrmClarificationOrigin, c.r.ChangeSetPath, message,
				relStrPtr("origin"), relStrPtr(path), false)
		}
	}
}

// --- 7. Delivery ---

func (c *relChecks) delivery() {
	dlr := c.r.DeliveryRecord
	for _, e := range dlr.Items {
		if e.Delivered == nil || !*e.Delivered {
			continue
		}
		for _, cond := range e.Conditions() {
			if cond.Value != nil && *cond.Value {
				continue
			}
			state := "is not recorded"
			if cond.Value != nil {
				state = "is false"
			}
			name := e.ID
			if e.ChangeItem != nil {
				name = *e.ChangeItem
			}
			c.add(SpecReleaseFindingPrmDelivery, e.Path+"/content",
				name+" is recorded delivered, but "+cond.Name+" "+state,
				relStrPtr(cond.Name), e.ChangeItem, false)
		}
	}
	for _, i := range c.r.ChangeItems {
		if !relIs(i.Status, "delivered") {
			continue
		}
		var entry *SpecDeliveredItem
		for k := range dlr.Items {
			if relIs(dlr.Items[k].ChangeItem, i.ID) {
				entry = &dlr.Items[k]
				break
			}
		}
		if entry == nil {
			c.add(SpecReleaseFindingPrmDelivery, i.FormPath(),
				i.ID+" is delivered, but the delivery record holds no entry for it",
				relStrPtr("status"), nil, false)
		} else if entry.Delivered == nil || !*entry.Delivered {
			c.add(SpecReleaseFindingPrmDelivery, i.FormPath(),
				i.ID+" is delivered, but its delivery record entry says it is not",
				relStrPtr("status"), relStrPtr(entry.Path), false)
		}
	}
	if relIs(c.r.Release.Status, "released") {
		if !dlr.Present {
			c.add(SpecReleaseFindingPrmDelivery, dlr.Path,
				"the release is released, but has no delivery record", nil, nil, false)
		}
		if relIsEmpty(dlr.ChangeReport) {
			c.add(SpecReleaseFindingPrmDelivery, dlr.FormPath(),
				"the release is released, but its delivery record names no release change report",
				relStrPtr("changeReport"), nil, false)
		}
	}
}
