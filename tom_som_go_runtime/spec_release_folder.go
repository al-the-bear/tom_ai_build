package somruntime

// spec_release_folder.go — a release folder created from its base release's
// folder (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI; the
// release document `PRM`, `tom_specs_model_rules.md` §2.7). A port of the
// Dart reference `release/spec_release_folder.dart`.
//
// CreateReleaseFolder is pure: it takes the base folder's documents and its
// `PRM` as data and answers what the new folder holds — every base document
// with its heading change ids stripped, and a new `PRM` with its release part
// filled in and the base's open state carried over. Reading and writing the
// files is the caller's (`tomspecs :spec-release-create`).

import (
	"errors"
	"sort"
	"strings"
)

// SpecReleaseFolderRefusalCode says why a release folder is not created; the
// checks run in the order of the constants.
type SpecReleaseFolderRefusalCode string

// The refusal codes, in the order the checks run.
const (
	// SpecReleaseFolderRefusalKindInvalid: the kind is none of
	// SpecReleaseKinds.
	SpecReleaseFolderRefusalKindInvalid SpecReleaseFolderRefusalCode = "kindInvalid"
	// SpecReleaseFolderRefusalProductMissing: no product is named.
	SpecReleaseFolderRefusalProductMissing SpecReleaseFolderRefusalCode = "productMissing"
	// SpecReleaseFolderRefusalVersionInvalid: the version is not semantic.
	SpecReleaseFolderRefusalVersionInvalid SpecReleaseFolderRefusalCode = "versionInvalid"
	// SpecReleaseFolderRefusalInitialWithBase: the initial development has
	// no base.
	SpecReleaseFolderRefusalInitialWithBase SpecReleaseFolderRefusalCode = "initialWithBase"
	// SpecReleaseFolderRefusalBaseMissing: a release other than the initial
	// development needs its base.
	SpecReleaseFolderRefusalBaseMissing SpecReleaseFolderRefusalCode = "baseMissing"
	// SpecReleaseFolderRefusalBasePrmInvalid: the base's release document
	// holds no release.
	SpecReleaseFolderRefusalBasePrmInvalid SpecReleaseFolderRefusalCode = "basePrmInvalid"
	// SpecReleaseFolderRefusalProductMismatch: the base is a release of
	// another product.
	SpecReleaseFolderRefusalProductMismatch SpecReleaseFolderRefusalCode = "productMismatch"
	// SpecReleaseFolderRefusalBaseNotReleased: the base is not released.
	SpecReleaseFolderRefusalBaseNotReleased SpecReleaseFolderRefusalCode = "baseNotReleased"
	// SpecReleaseFolderRefusalBaseVersionInvalid: the base's version is not
	// semantic.
	SpecReleaseFolderRefusalBaseVersionInvalid SpecReleaseFolderRefusalCode = "baseVersionInvalid"
	// SpecReleaseFolderRefusalVersionNotAbove: the version is not above the
	// base's.
	SpecReleaseFolderRefusalVersionNotAbove SpecReleaseFolderRefusalCode = "versionNotAbove"
	// SpecReleaseFolderRefusalVersionBump: the part of the version that
	// rises does not fit the kind.
	SpecReleaseFolderRefusalVersionBump SpecReleaseFolderRefusalCode = "versionBump"
	// SpecReleaseFolderRefusalVersionUsed: another release of the product
	// has the version.
	SpecReleaseFolderRefusalVersionUsed SpecReleaseFolderRefusalCode = "versionUsed"
	// SpecReleaseFolderRefusalLineInWork: a release that is not an emergency
	// is in work on the line already.
	SpecReleaseFolderRefusalLineInWork SpecReleaseFolderRefusalCode = "lineInWork"
	// SpecReleaseFolderRefusalBaseDocuments: the base's documents do not
	// form a document set.
	SpecReleaseFolderRefusalBaseDocuments SpecReleaseFolderRefusalCode = "baseDocuments"
	// SpecReleaseFolderRefusalBaseDependencyChanges: the base's dependency
	// changes do not read.
	SpecReleaseFolderRefusalBaseDependencyChanges SpecReleaseFolderRefusalCode = "baseDependencyChanges"
)

// SpecReleaseFolderRefusal is a release folder CreateReleaseFolder does not
// create.
type SpecReleaseFolderRefusal struct {
	Code SpecReleaseFolderRefusalCode
	// Concerns is what it concerns, when one thing; nil else.
	Concerns *string
	// Set is the refusal of the base's document set, for baseDocuments.
	Set *SpecDocumentSetError
	// Message is what is wrong, in words.
	Message string
}

func (e *SpecReleaseFolderRefusal) Error() string {
	return "SpecReleaseFolderRefusal(" + string(e.Code) + "): " + e.Message
}

// ToJSON is the canonical JSON form `{code, concerns, set, message}`.
func (e *SpecReleaseFolderRefusal) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", string(e.Code))
	m.Set("concerns", rfoldOpt(e.Concerns))
	if e.Set != nil {
		m.Set("set", rfoldSetErrorJSON(e.Set))
	} else {
		m.Set("set", nil)
	}
	m.Set("message", e.Message)
	return m
}

// rfoldSetErrorJSON is the ordered JSON form of a document-set refusal.
func rfoldSetErrorJSON(e *SpecDocumentSetError) *YamlMap {
	m := NewYamlMap()
	m.Set("refusal", e.Refusal)
	m.Set("documents", rfoldStrs(e.Documents))
	if e.ClassName != "" {
		m.Set("className", e.ClassName)
	}
	return m
}

func rfoldOpt(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

func rfoldStrs(items []string) []interface{} {
	out := make([]interface{}, len(items))
	for i, s := range items {
		out[i] = s
	}
	return out
}

// SpecReleaseFolderBase is the base release of a new release folder: its
// documents and its `PRM`.
type SpecReleaseFolderBase struct {
	// Documents are the base's documents by file name, in the order read;
	// the files of one root are fragments of one document.
	Documents []SpecNamedDocument
	// PrmName is the file name of the base's release document.
	PrmName string
	// Prm is the base's release document.
	Prm *SpecDocument
}

// SpecReleaseFolder is what a new release folder holds.
type SpecReleaseFolder struct {
	// PrmName is the file name of the new release document.
	PrmName string
	// Prm is the new release document.
	Prm *SpecDocument
	// Documents are the base's documents with their heading change ids
	// stripped, by the base's file names in the base's order.
	Documents []SpecNamedDocument
	// Stripped are, per document, the paths whose heading change ids were
	// stripped, sorted; a document that held none is left out (base order).
	Stripped []SpecReleaseFolderStripped
	// Release is the release part written: product, version, kind, line,
	// status and base (nil for the initial development), in that order.
	Release []SpecReleaseFolderField
	// CarriedDependencyChanges and LeftDependencyChanges are the base's
	// dependency changes carried over and left behind, by id.
	CarriedDependencyChanges, LeftDependencyChanges []string
	// CarriedSyncPoints and LeftSyncPoints are the base's synchronization
	// points carried over and left behind, by id.
	CarriedSyncPoints, LeftSyncPoints []string
	// CarriedProviders are the base's providers carried over, by id.
	CarriedProviders []string
}

// SpecReleaseFolderStripped is one document's stripped paths.
type SpecReleaseFolderStripped struct {
	Document string
	Paths    []string
}

// SpecReleaseFolderField is one field of the release part written.
type SpecReleaseFolderField struct {
	Name  string
	Value *string
}

// ReleaseField is the value of the release part's field name, nil when none.
func (f *SpecReleaseFolder) ReleaseField(name string) *string {
	for _, x := range f.Release {
		if x.Name == name {
			return x.Value
		}
	}
	return nil
}

// ToJSON is the canonical JSON form (without the documents).
func (f *SpecReleaseFolder) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("prm", f.PrmName)
	rel := NewYamlMap()
	for _, x := range f.Release {
		rel.Set(x.Name, rfoldOpt(x.Value))
	}
	m.Set("release", rel)
	names := make([]string, len(f.Documents))
	for i, d := range f.Documents {
		names[i] = d.Name
	}
	m.Set("documents", rfoldStrs(names))
	st := NewYamlMap()
	for _, s := range f.Stripped {
		st.Set(s.Document, rfoldStrs(s.Paths))
	}
	m.Set("stripped", st)
	carried := NewYamlMap()
	carried.Set("dependencyChanges", rfoldStrs(f.CarriedDependencyChanges))
	carried.Set("synchronizationPoints", rfoldStrs(f.CarriedSyncPoints))
	carried.Set("providers", rfoldStrs(f.CarriedProviders))
	m.Set("carried", carried)
	left := NewYamlMap()
	left.Set("dependencyChanges", rfoldStrs(f.LeftDependencyChanges))
	left.Set("synchronizationPoints", rfoldStrs(f.LeftSyncPoints))
	m.Set("left", left)
	return m
}

// SpecFinishedDependencyChangeStatuses are the dependency change statuses
// of a finished change: it is not carried over.
func SpecFinishedDependencyChangeStatuses() []string { return []string{"completed", "cancelled"} }

// SpecOpenSyncPointStates are the synchronization point states of a point
// not yet reached: it is carried over.
func SpecOpenSyncPointStates() []string { return []string{"open", "differences"} }

// SpecReleaseFolderAuthor is the author a new `PRM`'s first revision entry
// names when the caller names none.
const SpecReleaseFolderAuthor = "tomspecs :spec-release-create"

// SpecNewReleaseStatus is the status a new release folder's `PRM` is written
// with.
const SpecNewReleaseStatus = "planned"

// SpecReleaseFolderRequest is what CreateReleaseFolder creates: Product,
// Version and Kind are required; Line defaults to `<major>.x`, PrmName to
// `<product>.prm.tomspecs.yaml`, Author to SpecReleaseFolderAuthor.
type SpecReleaseFolderRequest struct {
	Product, Version, Kind string
	Line                   *string
	// Base is the base release; nil for the initial development.
	Base *SpecReleaseFolderBase
	// Releases are the product's other releases (releases of other
	// products are ignored).
	Releases []*SpecRelease
	PrmName  *string
	Schemas  *SpecSchemaResolver
	// Date, when given, writes the `PRM`'s first revision entry.
	Date, Author *string
}

// CreateReleaseFolder is the release folder of a release of req.Product at
// req.Version of req.Kind created from req.Base (§RCY-FLD-CRE): every base
// document (or fragment) with every heading change id stripped; a new `PRM`
// with its release part filled in (status `planned`, base the base's
// version), the base's providers, its dependency changes not yet finished
// and its synchronization points not yet reached copied with their ids;
// with a date, the `PRM`'s first revision entry. The initial development
// gets no document and a `PRM` without a base. An error is a
// *SpecReleaseFolderRefusal; the checks run in the order of
// SpecReleaseFolderRefusalCode.
func CreateReleaseFolder(model *SpecModel, req SpecReleaseFolderRequest) (*SpecReleaseFolder, error) {
	refuse := func(code SpecReleaseFolderRefusalCode, message string, concerns *string) error {
		return &SpecReleaseFolderRefusal{Code: code, Message: message, Concerns: concerns}
	}
	product, version, kind, base := req.Product, req.Version, req.Kind, req.Base
	str := func(s string) *string { return &s }

	if !relContains(SpecReleaseKinds(), kind) {
		return nil, refuse(SpecReleaseFolderRefusalKindInvalid,
			"the kind "+kind+" is none of "+strings.Join(SpecReleaseKinds(), ", "), str(kind))
	}
	if product == "" {
		return nil, refuse(SpecReleaseFolderRefusalProductMissing, "the release names no product", nil)
	}
	if !IsReleaseVersion(version) {
		return nil, refuse(SpecReleaseFolderRefusalVersionInvalid,
			"the version "+version+" is not semantic (major.minor.patch)", str(version))
	}
	if kind == "initial" && base != nil {
		return nil, refuse(SpecReleaseFolderRefusalInitialWithBase,
			"the initial development is created without a base", str(base.PrmName))
	}
	if kind != "initial" && base == nil {
		return nil, refuse(SpecReleaseFolderRefusalBaseMissing,
			rfoldArticle(kind)+" "+kind+" release is created from its base release", nil)
	}

	var baseRelease *SpecRelease
	if base != nil {
		if set, err := NewSpecDocumentSet(model, []SpecNamedDocument{{Name: base.PrmName, Document: base.Prm}}); err == nil {
			baseRelease, _ = ReadSpecRelease(set)
		}
		if baseRelease == nil {
			return nil, refuse(SpecReleaseFolderRefusalBasePrmInvalid,
				base.PrmName+" is no release document (PRM)", str(base.PrmName))
		}
		rel := baseRelease.Release
		if rel.Product == nil || *rel.Product != product {
			other := "no product"
			if rel.Product != nil {
				other = *rel.Product
			}
			return nil, refuse(SpecReleaseFolderRefusalProductMismatch,
				"the base "+baseRelease.Label()+" is a release of "+other+", not of "+product, str(base.PrmName))
		}
		if !relIs(rel.Status, "released") {
			status := "without a status"
			if rel.Status != nil {
				status = *rel.Status
			}
			tail := ""
			if relIs(rel.Status, "withdrawn") {
				tail = "; a withdrawn release is never a base"
			}
			return nil, refuse(SpecReleaseFolderRefusalBaseNotReleased,
				"the base "+baseRelease.Label()+" is "+status+", not released"+tail, str(base.PrmName))
		}
		baseVersion := ""
		if rel.Version != nil {
			baseVersion = *rel.Version
		}
		if !IsReleaseVersion(baseVersion) {
			shown := baseVersion
			if shown == "" {
				shown = "(none)"
			}
			return nil, refuse(SpecReleaseFolderRefusalBaseVersionInvalid,
				"the base's version "+shown+" is not semantic", str(base.PrmName))
		}
		if CompareReleaseVersions(version, baseVersion) <= 0 {
			return nil, refuse(SpecReleaseFolderRefusalVersionNotAbove,
				"the version "+version+" is not above the base "+baseVersion, str(baseVersion))
		}
		bump, ok := ReleaseVersionBump(baseVersion, version)
		wanted := "patch"
		if kind == "major" || kind == "minor" {
			wanted = kind
		}
		if !ok || bump != wanted {
			step := "no major, minor or patch step"
			if ok {
				step = "a " + bump + " step"
			}
			tail := ""
			if kind == "emergency" {
				tail = " of the production release"
			}
			return nil, refuse(SpecReleaseFolderRefusalVersionBump,
				"from "+baseVersion+", "+version+" is "+step+"; "+rfoldArticle(kind)+" "+kind+
					" release is a "+wanted+" step"+tail, str(baseVersion))
		}
	}

	name := product + ".prm.tomspecs.yaml"
	if req.PrmName != nil {
		name = *req.PrmName
	}
	line := rfoldLineOf(version)
	if req.Line != nil {
		line = *req.Line
	}
	var baseVersion *string
	if baseRelease != nil {
		baseVersion = baseRelease.Release.Version
	}
	release := []SpecReleaseFolderField{
		{"product", str(product)}, {"version", str(version)}, {"kind", str(kind)},
		{"line", str(line)}, {"status", str(SpecNewReleaseStatus)}, {"base", baseVersion},
	}
	builder, err := newRfoldPrmBuilder(model, req.Schemas)
	if err != nil {
		return nil, err
	}
	builder.release(release)

	// The line checks: the new release taken as in work, after the others.
	var mine []*SpecRelease
	for _, r := range req.Releases {
		if relIs(r.Release.Product, product) {
			mine = append(mine, r)
		}
	}
	if len(mine) > 0 {
		const probeName = "\u0000new"
		probe := NewSpecDocument()
		probe.LoadJSON(builder.doc.ToJSON())
		probe.SetFormField(builder.releaseForm(), "status", "inWork")
		set, err := NewSpecDocumentSet(model, []SpecNamedDocument{{Name: probeName, Document: probe}})
		if err != nil {
			return nil, err
		}
		probeRelease, err := ReadSpecRelease(set)
		if err != nil {
			return nil, err
		}
		var findings []SpecReleaseFinding
		for _, f := range ReleaseLineFindings(append(append([]*SpecRelease{}, mine...), probeRelease)) {
			if f.Document == probeName {
				findings = append(findings, f)
			}
		}
		for _, f := range findings {
			if f.Code == SpecReleaseFindingPrmVersion {
				return nil, refuse(SpecReleaseFolderRefusalVersionUsed,
					"the version "+version+" of "+product+" is the version of "+rfoldDeref(f.Concerns)+" already",
					f.Concerns)
			}
		}
		for _, f := range findings {
			if f.Code == SpecReleaseFindingPrmLineInWork {
				return nil, refuse(SpecReleaseFolderRefusalLineInWork,
					"line "+line+" of "+product+" has "+rfoldDeref(f.Concerns)+
						" in work already; one release that is not an emergency is in work per line",
					f.Concerns)
			}
		}
	}

	documents := []SpecNamedDocument{}
	stripped := []SpecReleaseFolderStripped{}
	if base != nil {
		if len(base.Documents) > 0 {
			if _, err := SpecDocumentSetFromFragments(model, base.Documents); err != nil {
				var se *SpecDocumentSetError
				if errors.As(err, &se) {
					return nil, &SpecReleaseFolderRefusal{Code: SpecReleaseFolderRefusalBaseDocuments,
						Message: "the base's documents do not form a document set: " + se.Message, Set: se}
				}
				return nil, err
			}
		}
		for _, nd := range base.Documents {
			cp := NewSpecDocument()
			cp.LoadJSON(nd.Document.ToJSON())
			cp.SetEmbeddedBinding(nd.Document.EmbeddedBinding())
			paths := cp.ChangesPaths()
			sort.Strings(paths)
			for _, p := range paths {
				cp.SetChanges(p, nil)
			}
			if len(paths) > 0 {
				stripped = append(stripped, SpecReleaseFolderStripped{Document: nd.Name, Paths: paths})
			}
			documents = append(documents, SpecNamedDocument{Name: nd.Name, Document: cp})
		}
	}

	carriedDeps, leftDeps := []string{}, []string{}
	carriedSync, leftSync := []string{}, []string{}
	providers := []string{}
	if baseRelease != nil {
		if baseRelease.DependencyChangesError != nil {
			return nil, refuse(SpecReleaseFolderRefusalBaseDependencyChanges,
				"the base's dependency changes do not read ("+*baseRelease.DependencyChangesError+")",
				str(baseRelease.DependencyChangesPath))
		}
		for _, p := range baseRelease.Providers {
			builder.copyItem(base.Prm, p.Path, "providers", p.ID)
			providers = append(providers, p.ID)
		}
		for _, s := range baseRelease.SyncPoints {
			if relContainsPtr(SpecOpenSyncPointStates(), s.State) {
				builder.copyItem(base.Prm, s.Path, "synchronizationPoints", s.ID)
				carriedSync = append(carriedSync, s.ID)
			} else {
				leftSync = append(leftSync, s.ID)
			}
		}
		entries := []interface{}{}
		for _, d := range baseRelease.DependencyChanges {
			if relContainsPtr(SpecFinishedDependencyChangeStatuses(), d.Status) {
				leftDeps = append(leftDeps, d.ID)
			} else {
				entries = append(entries, rfoldOwnedBy(d, version))
				carriedDeps = append(carriedDeps, d.ID)
			}
		}
		if len(entries) > 0 {
			if err := builder.dependencyChanges(entries); err != nil {
				return nil, err
			}
		}
	}

	if req.Date != nil && *req.Date != "" {
		author := SpecReleaseFolderAuthor
		if req.Author != nil && *req.Author != "" {
			author = *req.Author
		}
		from := ""
		if baseVersion != nil {
			from = " from its base " + *baseVersion
		}
		builder.revision(version, *req.Date, author,
			"The release document of "+product+"@"+version+" ("+kind+") created"+from+".")
	}

	return &SpecReleaseFolder{
		PrmName: name, Prm: builder.doc, Documents: documents, Stripped: stripped, Release: release,
		CarriedDependencyChanges: carriedDeps, LeftDependencyChanges: leftDeps,
		CarriedSyncPoints: carriedSync, LeftSyncPoints: leftSync, CarriedProviders: providers,
	}, nil
}

func rfoldDeref(s *string) string {
	if s == nil {
		return "null"
	}
	return *s
}

// rfoldOwnedBy is d's entry as the release version carries it over: an
// entry this release needs (`spec.neededBy.release` naming version) becomes
// its own, the key dropped; any other unchanged.
func rfoldOwnedBy(d SpecDependencyChange, version string) interface{} {
	v := d.NeededByVersion()
	if v == nil || *v != version {
		return d.Entry
	}
	entry, ok := d.Entry.(*YamlMap)
	if !ok {
		return d.Entry
	}
	spec, ok := entry.GetOr("spec").(*YamlMap)
	if !ok {
		return d.Entry
	}
	neededBy, ok := spec.GetOr("neededBy").(*YamlMap)
	if !ok {
		return d.Entry
	}
	nb := NewYamlMap()
	for _, k := range neededBy.Keys() {
		if k != "release" {
			nb.Set(k, neededBy.GetOr(k))
		}
	}
	sp := NewYamlMap()
	for _, k := range spec.Keys() {
		if k == "neededBy" {
			sp.Set(k, nb)
		} else {
			sp.Set(k, spec.GetOr(k))
		}
	}
	out := NewYamlMap()
	for _, k := range entry.Keys() {
		if k == "spec" {
			out.Set(k, sp)
		} else {
			out.Set(k, entry.GetOr(k))
		}
	}
	return out
}

// rfoldArticle is the article before word: `an` before a vowel, else `a`.
func rfoldArticle(word string) string {
	if word != "" && strings.ContainsRune("aeiou", rune(word[0])) {
		return "an"
	}
	return "a"
}

func rfoldLineOf(version string) string {
	dot := strings.Index(version, ".")
	return version[:dot] + ".x"
}

// rfoldPrmBuilder writes a new `PRM` along the model's member names.
type rfoldPrmBuilder struct {
	model   *SpecModel
	schemas *SpecSchemaResolver
	tree    *SomMetaTree
	doc     *SpecDocument
}

func newRfoldPrmBuilder(model *SpecModel, schemas *SpecSchemaResolver) (*rfoldPrmBuilder, error) {
	rootType := ""
	for _, r := range model.Roots {
		if r.SectionID == SpecReleasePrmRootSectionID {
			rootType = r.Type
			break
		}
	}
	tree, err := BuildSomMetaTree(model, rootType)
	if err != nil {
		return nil, err
	}
	doc := NewSpecDocument()
	doc.SetEmbeddedBinding(NewSpecEmbeddedBinding(model, nil))
	return &rfoldPrmBuilder{model: model, schemas: schemas, tree: tree, doc: doc}, nil
}

func (b *rfoldPrmBuilder) root() string { return b.tree.Root.Segment() }

func (b *rfoldPrmBuilder) member(member string) string {
	if node := b.tree.Root.ChildByMember(member); node != nil {
		return b.root() + "/" + node.Segment()
	}
	return b.root() + "/" + member
}

// releaseForm is the release part's form path.
func (b *rfoldPrmBuilder) releaseForm() string {
	seg := "content"
	if rel := b.tree.Root.ChildByMember("release"); rel != nil {
		if form := rel.ChildByMember("content"); form != nil {
			seg = form.Segment()
		}
	}
	return b.member("release") + "/" + seg
}

func (b *rfoldPrmBuilder) release(fields []SpecReleaseFolderField) {
	for _, f := range fields {
		if f.Value != nil && *f.Value != "" {
			b.doc.SetFormField(b.releaseForm(), f.Name, *f.Value)
		}
	}
}

// copyItem appends a copy of the list item itemPath of from to the list
// member of the root, with the section id id: every value under the item
// but its heading change ids.
func (b *rfoldPrmBuilder) copyItem(from *SpecDocument, itemPath, member, id string) {
	newPath, err := b.doc.AddListItemWithSectionID(b.member(member), id)
	if err != nil {
		newPath = b.doc.AddListItem(b.member(member))
	}
	src := from.ToJSON()
	dst := b.doc.ToJSON()
	under := func(k string) bool {
		return k == itemPath || strings.HasPrefix(k, itemPath+"/") || strings.HasPrefix(k, itemPath+"-")
	}
	re := func(k string) string { return newPath + k[len(itemPath):] }
	copyStore := func(srcM map[string]string, dstM *map[string]string) {
		for k, v := range srcM {
			if !under(k) {
				continue
			}
			if *dstM == nil {
				*dstM = map[string]string{}
			}
			(*dstM)[re(k)] = v
		}
	}
	copyStore(src.Content, &dst.Content)
	for k, fields := range src.Forms {
		if !under(k) {
			continue
		}
		if dst.Forms == nil {
			dst.Forms = map[string]map[string]string{}
		}
		cp := map[string]string{}
		for f, v := range fields {
			cp[f] = v
		}
		dst.Forms[re(k)] = cp
	}
	copyStore(src.Headlines, &dst.Headlines)
	copyStore(src.CodeSpecs, &dst.CodeSpecs)
	copyStore(src.Units, &dst.Units)
	for k, l := range src.Lists {
		if !under(k) {
			continue
		}
		if dst.Lists == nil {
			dst.Lists = map[string]ListJson{}
		}
		items := make([]string, len(l.Items))
		for i, it := range l.Items {
			items[i] = re(it)
		}
		var ids map[string]string
		if l.Ids != nil {
			ids = map[string]string{}
			for p, v := range l.Ids {
				ids[re(p)] = v
			}
		}
		dst.Lists[re(k)] = ListJson{Seq: l.Seq, Items: items, Ids: ids}
	}
	b.doc.LoadJSON(dst)
}

// revision writes the first entry of the revision history, when the model's
// release document has one.
func (b *rfoldPrmBuilder) revision(version, date, author, summary string) {
	if b.tree.Root.ChildByMember("revisionHistory") == nil {
		return
	}
	item, err := b.doc.AddListItemWithSectionID(b.member("revisionHistory"), "RVENT-REVS-1")
	if err != nil {
		item = b.doc.AddListItem(b.member("revisionHistory"))
	}
	b.doc.SetHeadline(item, version)
	form := item + "/content"
	b.doc.SetFormField(form, "version", version)
	b.doc.SetFormField(form, "date", date)
	b.doc.SetFormField(form, "author", author)
	b.doc.SetFormField(form, "summary", summary)
}

func (b *rfoldPrmBuilder) dependencyChanges(entries []interface{}) error {
	seg := "content"
	if node := b.tree.Root.ChildByMember("dependencyChanges"); node != nil {
		if content := node.ChildByMember("content"); content != nil {
			seg = content.Segment()
		}
	}
	return b.doc.SetEmbedded(b.member("dependencyChanges")+"/"+seg, entries, b.model, b.schemas)
}
