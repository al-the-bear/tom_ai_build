package somruntime

// The release document `PRM` (`D14ProductReleaseManagement`) read into one
// model with the release's working copy of the Solution Blueprint
// (`tom_specs_model_rules.md` §2.7; `tom_specs_release_cycles.md`
// §RCY-PRM-CHK).
//
// ReadSpecRelease finds the two in a SpecDocumentSet and answers typed views
// of the `PRM`'s parts: the release, its change set, its providers,
// dependency changes, synchronization points, impact set reference and
// delivery record. Every value is read as written — enum values as their
// names (`inWork`, `fDefect`), dates as their text — so a view says what the
// document holds and the checks (ReleaseChecks) say what is wrong with it.
// Navigation follows the model's member names, so the views read any model
// that declares the `PRM`'s classes. Optional values are pointers (nil: not
// set); the JSON forms are the corpus's, key order included.

import (
	"math"
	"strconv"
	"strings"
)

// --- JSON helpers -------------------------------------------------------------

func relJS(v *string) string {
	if v == nil {
		return "null"
	}
	return jsJSONString(*v)
}

func relJB(v *bool) string {
	if v == nil {
		return "null"
	}
	if *v {
		return "true"
	}
	return "false"
}

func relJL(v []string) string {
	parts := make([]string, len(v))
	for i, s := range v {
		parts[i] = jsJSONString(s)
	}
	return "[" + strings.Join(parts, ",") + "]"
}

type relJSONer interface{ ToJSON() string }

func relJO[T relJSONer](v []T) string {
	parts := make([]string, len(v))
	for i, x := range v {
		parts[i] = x.ToJSON()
	}
	return "[" + strings.Join(parts, ",") + "]"
}

func relStrPtr(s string) *string { return &s }

func relBoolPtr(b bool) *bool { return &b }

func relIsReleaseSpace(c byte) bool {
	return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == '\v'
}

func relTrim(s string, space func(byte) bool) string {
	a, b := 0, len(s)
	for a < b && space(s[a]) {
		a++
	}
	for b > a && space(s[b-1]) {
		b--
	}
	return s[a:b]
}

// --- the records --------------------------------------------------------------

// SpecTakenInRelease is a release taken in (`REL.takenIn`).
type SpecTakenInRelease struct {
	Path, ID      string
	Version, Date *string
}

// ToJSON is the record's compact JSON form.
func (r SpecTakenInRelease) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"version\":" + relJS(r.Version) + ",\"date\":" + relJS(r.Date) + "}"
}

// SpecReplayedRelease is a release replayed (`REL.replays`).
type SpecReplayedRelease struct {
	Path, ID string
	Version  *string
}

// ToJSON is the record's compact JSON form.
func (r SpecReplayedRelease) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"version\":" + relJS(r.Version) + "}"
}

// SpecOwedReplay is a replay the release owes (`REL.owedReplays`).
type SpecOwedReplay struct {
	Path, ID      string
	Version, Date *string
}

// ToJSON is the record's compact JSON form.
func (r SpecOwedReplay) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"version\":" + relJS(r.Version) + ",\"date\":" + relJS(r.Date) + "}"
}

// SpecReleasePart is the `REL` part: the release itself. Path is its form's
// path.
type SpecReleasePart struct {
	Path                                              string
	Product, Version, Kind, Line, ReleasePath, Status *string
	Base, PlannedStart, ActualStart, PlannedRelease   *string
	ActualRelease, Tag, NextReview                    *string
	TakenIn                                           []SpecTakenInRelease
	Replays                                           []SpecReplayedRelease
	OwedReplays                                       []SpecOwedReplay
}

// ToJSON is the record's compact JSON form.
func (r SpecReleasePart) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"product\":" + relJS(r.Product) +
		",\"version\":" + relJS(r.Version) + ",\"kind\":" + relJS(r.Kind) +
		",\"line\":" + relJS(r.Line) + ",\"releasePath\":" + relJS(r.ReleasePath) +
		",\"status\":" + relJS(r.Status) + ",\"base\":" + relJS(r.Base) +
		",\"plannedStart\":" + relJS(r.PlannedStart) +
		",\"actualStart\":" + relJS(r.ActualStart) +
		",\"plannedRelease\":" + relJS(r.PlannedRelease) +
		",\"actualRelease\":" + relJS(r.ActualRelease) + ",\"tag\":" + relJS(r.Tag) +
		",\"nextReview\":" + relJS(r.NextReview) + ",\"takenIn\":" + relJO(r.TakenIn) +
		",\"replays\":" + relJO(r.Replays) + ",\"owedReplays\":" + relJO(r.OwedReplays) +
		"}"
}

// SpecEvidenceRun is one run of a category F item's evidence.
type SpecEvidenceRun struct {
	Path, ID                           string
	Side, Commit, Date, Result, Record *string
}

// ToJSON is the record's compact JSON form.
func (r SpecEvidenceRun) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"side\":" + relJS(r.Side) + ",\"commit\":" + relJS(r.Commit) +
		",\"date\":" + relJS(r.Date) + ",\"result\":" + relJS(r.Result) +
		",\"record\":" + relJS(r.Record) + "}"
}

// SpecGapClosure is a place where the same gap was closed.
type SpecGapClosure struct {
	Path, ID        string
	Place, ClosedBy *string
}

// ToJSON is the record's compact JSON form.
func (r SpecGapClosure) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"place\":" + relJS(r.Place) + ",\"closedBy\":" + relJS(r.ClosedBy) + "}"
}

// SpecDefectDetail is a category F item's defect detail.
type SpecDefectDetail struct {
	Path                  string
	RootCause, EscapeNote *string
	Clarifications        []string
	RegressionTests       []string
	Evidence              []SpecEvidenceRun
	SameGapElsewhere      []SpecGapClosure
}

// ToJSON is the record's compact JSON form.
func (r SpecDefectDetail) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"rootCause\":" +
		relJS(r.RootCause) + ",\"clarifications\":" + relJL(r.Clarifications) +
		",\"regressionTests\":" + relJL(r.RegressionTests) +
		",\"escapeNote\":" + relJS(r.EscapeNote) + ",\"evidence\":" + relJO(r.Evidence) +
		",\"sameGapElsewhere\":" + relJO(r.SameGapElsewhere) + "}"
}

// SpecChangeItem is an item of the change set (`CHI-ITEM-<n>`).
type SpecChangeItem struct {
	Path, ID                                                      string
	Title, Category, Todo, Source, Status, StatusReason, Replaces *string
	Features, Requirements, Stages                                []string
	IntendedEffect, Exclusions, UserVisibleOutcome                *string
	// Defect is the item's defect detail; nil when it holds none.
	Defect *SpecDefectDetail
}

// FormPath is the path of the item's form.
func (r SpecChangeItem) FormPath() string { return r.Path + "/content" }

// ToJSON is the record's compact JSON form.
func (r SpecChangeItem) ToJSON() string {
	defect := "null"
	if r.Defect != nil {
		defect = r.Defect.ToJSON()
	}
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"title\":" + relJS(r.Title) + ",\"category\":" + relJS(r.Category) +
		",\"todo\":" + relJS(r.Todo) + ",\"source\":" + relJS(r.Source) +
		",\"features\":" + relJL(r.Features) +
		",\"requirements\":" + relJL(r.Requirements) + ",\"stages\":" + relJL(r.Stages) +
		",\"status\":" + relJS(r.Status) + ",\"statusReason\":" + relJS(r.StatusReason) +
		",\"replaces\":" + relJS(r.Replaces) +
		",\"intendedEffect\":" + relJS(r.IntendedEffect) +
		",\"exclusions\":" + relJS(r.Exclusions) +
		",\"userVisibleOutcome\":" + relJS(r.UserVisibleOutcome) +
		",\"defect\":" + defect + "}"
}

// SpecProvider is a provider of the release.
type SpecProvider struct {
	Path, ID                                                          string
	Name, Kind, Quest, Repository, ForkOrOrganisation, SpecRoot, Flow *string
}

// ToJSON is the record's compact JSON form.
func (r SpecProvider) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"name\":" + relJS(r.Name) + ",\"kind\":" + relJS(r.Kind) +
		",\"quest\":" + relJS(r.Quest) + ",\"repository\":" + relJS(r.Repository) +
		",\"forkOrOrganisation\":" + relJS(r.ForkOrOrganisation) +
		",\"specRoot\":" + relJS(r.SpecRoot) + ",\"flow\":" + relJS(r.Flow) + "}"
}

// SpecGeneratedTodo is a todo a dependency change filed (`spec.generated`).
type SpecGeneratedTodo struct {
	Todo, Flow, FlowStatus, Status *string
}

// ToJSON is the record's compact JSON form.
func (r SpecGeneratedTodo) ToJSON() string {
	return "{\"todo\":" + relJS(r.Todo) + ",\"flow\":" + relJS(r.Flow) +
		",\"flowStatus\":" + relJS(r.FlowStatus) + ",\"status\":" + relJS(r.Status) +
		"}"
}

// SpecDependencyChange is one dependency change, an entry of the embedded
// list `DEPCH`. Path is the embedded list's content leaf.
type SpecDependencyChange struct {
	Path, ID                                              string
	Title, Status, Due, Provider, Form, InterfacePath     *string
	NeededByChangeItems, NeededByFeatures, NeededByStages []string
	// NeededByDeferred is `spec.neededBy.deferred` (dependency change 1.5):
	// the Blueprint's deferred scope items (`DFSCP-…`) that wait for the
	// change.
	NeededByDeferred                                     []string
	ByContract, ByImplementation, NeededByRelease, State *string
	PlannedAvailability, ProviderRelease                 *string
	ProviderReleaseStatus                                *string
	ChangeItems                                          []string
	Generated                                            []SpecGeneratedTodo
	// Entry is the entry as read (a *YamlMap).
	Entry interface{}
}

// Address is `<path>#<id>`, the entry's address.
func (d SpecDependencyChange) Address() string { return d.Path + "#" + d.ID }

// NeededByProduct is the product of `spec.neededBy.release`
// (`<product>@<version>`), or nil.
func (d SpecDependencyChange) NeededByProduct() *string {
	if d.NeededByRelease == nil {
		return nil
	}
	at := strings.IndexByte(*d.NeededByRelease, '@')
	if at < 0 {
		return nil
	}
	return relStrPtr((*d.NeededByRelease)[:at])
}

// NeededByVersion is the version of `spec.neededBy.release`, or nil.
func (d SpecDependencyChange) NeededByVersion() *string {
	if d.NeededByRelease == nil {
		return nil
	}
	at := strings.IndexByte(*d.NeededByRelease, '@')
	if at < 0 {
		return relStrPtr(*d.NeededByRelease)
	}
	return relStrPtr((*d.NeededByRelease)[at+1:])
}

// NeededByOtherRelease reports whether a later release (another version than
// version) needs it.
func (d SpecDependencyChange) NeededByOtherRelease(version *string) bool {
	v := d.NeededByVersion()
	return v != nil && *v != "" && (version == nil || *v != *version)
}

// ToJSON is the record's compact JSON form.
func (d SpecDependencyChange) ToJSON() string {
	return "{\"id\":" + jsJSONString(d.ID) + ",\"title\":" + relJS(d.Title) +
		",\"status\":" + relJS(d.Status) + ",\"due\":" + relJS(d.Due) +
		",\"provider\":" + relJS(d.Provider) + ",\"form\":" + relJS(d.Form) +
		",\"interface\":" + relJS(d.InterfacePath) +
		",\"neededBy\":{\"changeItems\":" + relJL(d.NeededByChangeItems) +
		",\"features\":" + relJL(d.NeededByFeatures) +
		",\"stages\":" + relJL(d.NeededByStages) +
		",\"deferred\":" + relJL(d.NeededByDeferred) +
		",\"byContract\":" + relJS(d.ByContract) +
		",\"byImplementation\":" + relJS(d.ByImplementation) +
		",\"release\":" + relJS(d.NeededByRelease) + "},\"state\":" + relJS(d.State) +
		",\"plannedAvailability\":" + relJS(d.PlannedAvailability) +
		",\"providerRelease\":" + relJS(d.ProviderRelease) +
		",\"providerReleaseStatus\":" + relJS(d.ProviderReleaseStatus) +
		",\"changeItems\":" + relJL(d.ChangeItems) +
		",\"generated\":" + relJO(d.Generated) + "}"
}

// SpecSyncPoint is a synchronization point with a partner product.
type SpecSyncPoint struct {
	Path, ID                                        string
	PartnerProduct, PartnerRelease, Position, State *string
	AgreedDate, Decision                            *string
	SharedSections                                  []string
	// SharedSectionsPath is the path of the shared sections' reference form;
	// nil when the model declares none.
	SharedSectionsPath *string
}

// ToJSON is the record's compact JSON form.
func (r SpecSyncPoint) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"partnerProduct\":" + relJS(r.PartnerProduct) +
		",\"partnerRelease\":" + relJS(r.PartnerRelease) +
		",\"position\":" + relJS(r.Position) + ",\"state\":" + relJS(r.State) +
		",\"agreedDate\":" + relJS(r.AgreedDate) + ",\"decision\":" + relJS(r.Decision) +
		",\"sharedSections\":" + relJL(r.SharedSections) + "}"
}

// SpecDeliveredItem is an entry of the delivery record.
type SpecDeliveredItem struct {
	Path, ID                                  string
	ChangeItem                                *string
	Delivered, Released, AcceptancePassed     *bool
	DependenciesInProduction, EnabledForUsers *bool
	DocumentationUpdated                      *bool
}

// SpecDeliveryCondition is one condition of a delivered item: its name and
// its value (nil: not recorded).
type SpecDeliveryCondition struct {
	Name  string
	Value *bool
}

// Conditions are the conditions of a delivered item, by name, in order.
func (r SpecDeliveredItem) Conditions() []SpecDeliveryCondition {
	return []SpecDeliveryCondition{
		{"released", r.Released},
		{"acceptancePassed", r.AcceptancePassed},
		{"dependenciesInProduction", r.DependenciesInProduction},
		{"enabledForUsers", r.EnabledForUsers},
		{"documentationUpdated", r.DocumentationUpdated},
	}
}

// ToJSON is the record's compact JSON form.
func (r SpecDeliveredItem) ToJSON() string {
	out := "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"changeItem\":" + relJS(r.ChangeItem) + ",\"delivered\":" + relJB(r.Delivered)
	for _, c := range r.Conditions() {
		out += ",\"" + c.Name + "\":" + relJB(c.Value)
	}
	return out + "}"
}

// SpecSwitchedOffFeature is a feature switched off.
type SpecSwitchedOffFeature struct {
	Path, ID            string
	Feature, Dependency *string
}

// ToJSON is the record's compact JSON form.
func (r SpecSwitchedOffFeature) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"feature\":" + relJS(r.Feature) + ",\"dependency\":" + relJS(r.Dependency) + "}"
}

// SpecFeatureStatus is a feature's status.
type SpecFeatureStatus struct {
	Path, ID        string
	Feature, Status *string
}

// ToJSON is the record's compact JSON form.
func (r SpecFeatureStatus) ToJSON() string {
	return "{\"path\":" + jsJSONString(r.Path) + ",\"id\":" + jsJSONString(r.ID) +
		",\"feature\":" + relJS(r.Feature) + ",\"status\":" + relJS(r.Status) + "}"
}

// SpecDeliveryRecord is the delivery record.
type SpecDeliveryRecord struct {
	Path string
	// Present is whether the record holds any value.
	Present         bool
	StagesDelivered []string
	ChangeReport    *string
	Items           []SpecDeliveredItem
	SwitchedOff     []SpecSwitchedOffFeature
	FeatureStatus   []SpecFeatureStatus
}

// FormPath is the path of the record's form.
func (r SpecDeliveryRecord) FormPath() string { return r.Path + "/content" }

// ToJSON is the record's compact JSON form.
func (r SpecDeliveryRecord) ToJSON() string {
	present := "false"
	if r.Present {
		present = "true"
	}
	return "{\"path\":" + jsJSONString(r.Path) + ",\"present\":" + present +
		",\"stagesDelivered\":" + relJL(r.StagesDelivered) +
		",\"changeReport\":" + relJS(r.ChangeReport) + ",\"items\":" + relJO(r.Items) +
		",\"switchedOff\":" + relJO(r.SwitchedOff) +
		",\"featureStatus\":" + relJO(r.FeatureStatus) + "}"
}

// SpecChangeItemRef is a change item as a heading's change ids or an
// `origin` name it: Version is set (non-nil) for `<version>:CHI-ITEM-<n>`.
type SpecChangeItemRef struct {
	Version *string
	ID      string
}

// ParseSpecChangeItemRef reads text as a change item; ok false when it names
// none.
func ParseSpecChangeItemRef(text string) (SpecChangeItemRef, bool) {
	n, ok := ParseChangeItem(text)
	if !ok {
		return SpecChangeItemRef{}, false
	}
	r := SpecChangeItemRef{ID: n.ID}
	if n.Version != "" {
		r.Version = relStrPtr(n.Version)
	}
	return r, true
}

// Qualified reports whether the reference names a version.
func (r SpecChangeItemRef) Qualified() bool { return r.Version != nil }

// String is the reference as written.
func (r SpecChangeItemRef) String() string {
	if r.Version != nil {
		return *r.Version + ":" + r.ID
	}
	return r.ID
}

// SplitReleaseList is a comma-separated value as its items, trimmed, empty
// ones dropped.
func SplitReleaseList(value *string) []string {
	out := []string{}
	if value == nil {
		return out
	}
	for _, part := range strings.Split(*value, ",") {
		if t := relTrim(part, relIsReleaseSpace); t != "" {
			out = append(out, t)
		}
	}
	return out
}

// --- the release --------------------------------------------------------------

// The section ids of the two roots a release is read from.
const (
	// SpecReleasePrmRootSectionID is the section id of the release
	// document's root.
	SpecReleasePrmRootSectionID = "PRM"
	// SpecReleaseBlueprintRootSectionID is the section id of the Solution
	// Blueprint's root.
	SpecReleaseBlueprintRootSectionID = "SBP"
)

// SpecRelease is a release read from its set (ReadSpecRelease).
type SpecRelease struct {
	// Set is the set the release was read from.
	Set *SpecDocumentSet
	// PrmName is the name of the `PRM` document in the set.
	PrmName string
	// BlueprintName is the name of the Blueprint document in the set; nil
	// when none.
	BlueprintName *string
	// Release is the `REL` part.
	Release SpecReleasePart
	// ChangeItems are the items of the change set, in list order.
	ChangeItems []SpecChangeItem
	// ChangeSetPath is the path of the change set list.
	ChangeSetPath string
	// Providers are the release's providers.
	Providers []SpecProvider
	// DependencyChanges are the entries of the embedded list `DEPCH`.
	DependencyChanges []SpecDependencyChange
	// DependencyChangesPath is the embedded list's content leaf.
	DependencyChangesPath string
	// DependencyChangesError is why the embedded dependency change list did
	// not read (a SpecEmbeddedException code); nil when it read or holds
	// nothing.
	DependencyChangesError *string
	// SyncPoints are the synchronization points.
	SyncPoints []SpecSyncPoint
	// ImpactSetPath is the path of the impact set reference's form.
	ImpactSetPath string
	// ImpactSet is the impact set's path; nil when not set.
	ImpactSet *string
	// DeliveryRecord is the delivery record.
	DeliveryRecord SpecDeliveryRecord
}

// Prm is the `PRM` document.
func (r *SpecRelease) Prm() *SpecDocument { return r.Set.Get(r.PrmName) }

// Blueprint is the Blueprint document, or nil.
func (r *SpecRelease) Blueprint() *SpecDocument {
	if r.BlueprintName == nil {
		return nil
	}
	return r.Set.Get(*r.BlueprintName)
}

// Item is the change item id, or nil.
func (r *SpecRelease) Item(id string) *SpecChangeItem {
	for i := range r.ChangeItems {
		if r.ChangeItems[i].ID == id {
			return &r.ChangeItems[i]
		}
	}
	return nil
}

// Label is `<product>@<version>`, the release's name in a product's line.
func (r *SpecRelease) Label() string {
	product, version := "?", "?"
	if r.Release.Product != nil {
		product = *r.Release.Product
	}
	if r.Release.Version != nil {
		version = *r.Release.Version
	}
	return product + "@" + version
}

// ToJSON is the canonical JSON form the corpus compares.
func (r *SpecRelease) ToJSON() string {
	return "{\"prm\":" + jsJSONString(r.PrmName) +
		",\"blueprint\":" + relJS(r.BlueprintName) +
		",\"release\":" + r.Release.ToJSON() +
		",\"changeSet\":" + jsJSONString(r.ChangeSetPath) +
		",\"changeItems\":" + relJO(r.ChangeItems) +
		",\"providers\":" + relJO(r.Providers) +
		",\"dependencyChanges\":" + relJO(r.DependencyChanges) +
		",\"dependencyChangesError\":" + relJS(r.DependencyChangesError) +
		",\"syncPoints\":" + relJO(r.SyncPoints) + ",\"impactSet\":" + relJS(r.ImpactSet) +
		",\"deliveryRecord\":" + r.DeliveryRecord.ToJSON() + "}"
}

// ReadSpecRelease reads the release of set: its `PRM` document (root section
// id `PRM`) and its Blueprint (`SBP`). A set without a `PRM` answers nil.
// An error when the meta tree of the `PRM`'s root does not build.
func ReadSpecRelease(set *SpecDocumentSet) (*SpecRelease, error) {
	prmName, ok := set.NameOf(SpecReleasePrmRootSectionID)
	if !ok {
		return nil, nil
	}
	out := &SpecRelease{Set: set, PrmName: prmName}
	if name, ok := set.NameOf(SpecReleaseBlueprintRootSectionID); ok {
		out.BlueprintName = relStrPtr(name)
	}
	tree, err := BuildSomMetaTree(set.Model, set.RootOf(prmName))
	if err != nil {
		return nil, err
	}
	(&relReader{doc: set.Get(prmName), tree: tree}).read(out)
	return out, nil
}

// --- the reader ---------------------------------------------------------------

func relJoin(path string, node *SomMetaNode) string {
	if node == nil {
		return path
	}
	return path + "/" + node.Segment()
}

func relBoolOf(v *string) *bool {
	if v != nil && *v == "true" {
		return relBoolPtr(true)
	}
	if v != nil && *v == "false" {
		return relBoolPtr(false)
	}
	return nil
}

// relScalar is a scalar of the parsed YAML as text: a string as it is, a
// whole number without a fraction, `true` / `false`.
func relScalar(v interface{}) *string {
	switch t := v.(type) {
	case string:
		return relStrPtr(t)
	case bool:
		if t {
			return relStrPtr("true")
		}
		return relStrPtr("false")
	case int:
		return relStrPtr(strconv.Itoa(t))
	case int64:
		return relStrPtr(strconv.FormatInt(t, 10))
	case float64:
		switch {
		case math.IsNaN(t):
			return relStrPtr("NaN")
		case math.IsInf(t, 1):
			return relStrPtr("Infinity")
		case math.IsInf(t, -1):
			return relStrPtr("-Infinity")
		case t == math.Round(t) && math.Abs(t) < 1e18:
			return relStrPtr(strconv.FormatInt(int64(t), 10))
		}
		return relStrPtr(FormatYamlFloat(t))
	}
	return nil
}

func relGet(m interface{}, key string) interface{} {
	if ym, ok := m.(*YamlMap); ok && ym != nil {
		return ym.GetOr(key)
	}
	return nil
}

func relStrs(v interface{}) []string {
	out := []string{}
	if list, ok := v.([]interface{}); ok {
		for _, x := range list {
			if s := relScalar(x); s != nil {
				out = append(out, *s)
			}
		}
	}
	return out
}

func relDependencyChange(path string, entry interface{}) SpecDependencyChange {
	spec := relGet(entry, "spec")
	neededBy := relGet(spec, "neededBy")
	d := SpecDependencyChange{Path: path, Entry: entry}
	if id := relScalar(relGet(entry, "id")); id != nil {
		d.ID = *id
	}
	d.Title = relScalar(relGet(entry, "title"))
	d.Status = relScalar(relGet(entry, "status"))
	d.Due = relScalar(relGet(entry, "due"))
	d.Provider = relScalar(relGet(spec, "provider"))
	d.Form = relScalar(relGet(spec, "form"))
	d.InterfacePath = relScalar(relGet(spec, "interface"))
	d.NeededByChangeItems = relStrs(relGet(neededBy, "changeItems"))
	d.NeededByFeatures = relStrs(relGet(neededBy, "features"))
	d.NeededByStages = relStrs(relGet(neededBy, "stages"))
	d.NeededByDeferred = relStrs(relGet(neededBy, "deferred"))
	d.ByContract = relScalar(relGet(neededBy, "byContract"))
	d.ByImplementation = relScalar(relGet(neededBy, "byImplementation"))
	d.NeededByRelease = relScalar(relGet(neededBy, "release"))
	d.State = relScalar(relGet(spec, "state"))
	d.PlannedAvailability = relScalar(relGet(spec, "plannedAvailability"))
	d.ProviderRelease = relScalar(relGet(spec, "providerRelease"))
	d.ProviderReleaseStatus = relScalar(relGet(spec, "providerReleaseStatus"))
	d.ChangeItems = relStrs(relGet(spec, "changeItems"))
	d.Generated = []SpecGeneratedTodo{}
	if list, ok := relGet(spec, "generated").([]interface{}); ok {
		for _, g := range list {
			if gm, ok := g.(*YamlMap); !ok || gm == nil {
				continue
			}
			d.Generated = append(d.Generated, SpecGeneratedTodo{
				Todo: relScalar(relGet(g, "todo")), Flow: relScalar(relGet(g, "flow")),
				FlowStatus: relScalar(relGet(g, "flowStatus")),
				Status:     relScalar(relGet(g, "status")),
			})
		}
	}
	return d
}

// relItem is an item of a list: its path, its effective section id, its
// form's values.
type relItem struct {
	path string
	id   string
	form map[string]string
}

func (i relItem) f(key string) *string {
	if v, ok := i.form[key]; ok {
		return relStrPtr(v)
	}
	return nil
}

type relReader struct {
	doc  *SpecDocument
	tree *SomMetaTree
}

// form is the values of the class-level form of the section node at path.
func (r *relReader) form(path string, node *SomMetaNode) map[string]string {
	var f *SomMetaNode
	if node != nil {
		f = node.ChildByMember("content")
	}
	seg := "content"
	if f != nil {
		seg = f.Segment()
	}
	formPath := path + "/" + seg
	out := map[string]string{}
	for _, name := range r.doc.FormFieldNames(formPath) {
		out[name] = r.doc.FormFieldOr(formPath, name)
	}
	return out
}

// items is the items of the list member of owner at ownerPath.
func (r *relReader) items(ownerPath string, owner *SomMetaNode, member string) []relItem {
	out := []relItem{}
	if owner == nil {
		return out
	}
	list := owner.ChildByMember(member)
	if list == nil {
		return out
	}
	listPath := relJoin(ownerPath, list)
	pattern := list.SectionIDPattern
	if pattern == "" && list.ElementNode != nil {
		pattern = list.ElementNode.SectionIDPattern
	}
	stem := list.MemberName
	if stem == "" {
		stem = list.Segment()
	}
	for i, item := range r.doc.ListItems(listPath) {
		stored, has := r.doc.ItemSectionID(item)
		out = append(out, relItem{
			path: item,
			id:   EffectiveListItemSectionID(stored, has, pattern, i+1, stem),
			form: r.form(item, list.ElementNode),
		})
	}
	return out
}

func (r *relReader) headline(path string) *string {
	if v, ok := r.doc.Headline(path); ok {
		return relStrPtr(v)
	}
	return nil
}

func (r *relReader) formField(path, name string) *string {
	if v, ok := r.doc.FormField(path, name); ok {
		return relStrPtr(v)
	}
	return nil
}

func (r *relReader) read(out *SpecRelease) {
	root := r.tree.Root
	rootPath := root.Segment()

	rel := root.ChildByMember("release")
	relPath := relJoin(rootPath, rel)
	relForm := relItem{path: relPath, form: r.form(relPath, rel)}
	part := &out.Release
	part.Path = relPath + "/content"
	part.Product = relForm.f("product")
	part.Version = relForm.f("version")
	part.Kind = relForm.f("kind")
	part.Line = relForm.f("line")
	part.ReleasePath = relForm.f("path")
	part.Status = relForm.f("status")
	part.Base = relForm.f("base")
	part.PlannedStart = relForm.f("plannedStart")
	part.ActualStart = relForm.f("actualStart")
	part.PlannedRelease = relForm.f("plannedRelease")
	part.ActualRelease = relForm.f("actualRelease")
	part.Tag = relForm.f("tag")
	part.NextReview = relForm.f("nextReview")
	part.TakenIn = []SpecTakenInRelease{}
	for _, i := range r.items(relPath, rel, "takenIn") {
		part.TakenIn = append(part.TakenIn, SpecTakenInRelease{i.path, i.id, i.f("version"), i.f("date")})
	}
	part.Replays = []SpecReplayedRelease{}
	for _, i := range r.items(relPath, rel, "replays") {
		part.Replays = append(part.Replays, SpecReplayedRelease{i.path, i.id, i.f("version")})
	}
	part.OwedReplays = []SpecOwedReplay{}
	for _, i := range r.items(relPath, rel, "owedReplays") {
		part.OwedReplays = append(part.OwedReplays, SpecOwedReplay{i.path, i.id, i.f("version"), i.f("date")})
	}

	changeSet := root.ChildByMember("changeSet")
	out.ChangeItems = []SpecChangeItem{}
	for _, v := range r.items(rootPath, root, "changeSet") {
		var element, defectNode *SomMetaNode
		if changeSet != nil {
			element = changeSet.ElementNode
		}
		if element != nil {
			defectNode = element.ChildByMember("defectDetail")
		}
		defectPath := relJoin(v.path, defectNode)
		ci := SpecChangeItem{Path: v.path, ID: v.id}
		if defectNode != nil && r.doc.HasValuesUnder(defectPath) {
			df := relItem{path: defectPath, form: r.form(defectPath, defectNode)}
			d := &SpecDefectDetail{Path: defectPath}
			d.RootCause = df.f("rootCause")
			d.EscapeNote = df.f("escapeNote")
			d.Clarifications = SplitReleaseList(df.f("clarifications"))
			d.RegressionTests = SplitReleaseList(df.f("regressionTests"))
			d.Evidence = []SpecEvidenceRun{}
			for _, e := range r.items(defectPath, defectNode, "evidence") {
				d.Evidence = append(d.Evidence, SpecEvidenceRun{e.path, e.id, e.f("side"),
					e.f("commit"), e.f("date"), e.f("result"), e.f("path")})
			}
			d.SameGapElsewhere = []SpecGapClosure{}
			for _, g := range r.items(defectPath, defectNode, "sameGapElsewhere") {
				d.SameGapElsewhere = append(d.SameGapElsewhere,
					SpecGapClosure{g.path, g.id, g.f("place"), g.f("closedBy")})
			}
			ci.Defect = d
		}
		ci.Title = r.headline(v.path)
		ci.Category = v.f("category")
		ci.Todo = v.f("todo")
		ci.Source = v.f("source")
		ci.Status = v.f("status")
		ci.StatusReason = v.f("statusReason")
		ci.Replaces = v.f("replaces")
		ci.Features = SplitReleaseList(v.f("features"))
		ci.Requirements = SplitReleaseList(v.f("requirements"))
		ci.Stages = SplitReleaseList(v.f("stages"))
		ci.IntendedEffect = v.f("intendedEffect")
		ci.Exclusions = v.f("exclusions")
		ci.UserVisibleOutcome = v.f("userVisibleOutcome")
		out.ChangeItems = append(out.ChangeItems, ci)
	}
	out.ChangeSetPath = relJoin(rootPath, changeSet)

	out.Providers = []SpecProvider{}
	for _, v := range r.items(rootPath, root, "providers") {
		out.Providers = append(out.Providers, SpecProvider{v.path, v.id, r.headline(v.path),
			v.f("kind"), v.f("quest"), v.f("repository"), v.f("forkOrOrganisation"),
			v.f("specRoot"), v.f("flow")})
	}

	syncNode := root.ChildByMember("synchronizationPoints")
	out.SyncPoints = []SpecSyncPoint{}
	for _, v := range r.items(rootPath, root, "synchronizationPoints") {
		var shared *SomMetaNode
		if syncNode != nil && syncNode.ElementNode != nil {
			shared = syncNode.ElementNode.ChildByMember("sharedSections")
		}
		s := SpecSyncPoint{Path: v.path, ID: v.id,
			PartnerProduct: v.f("partnerProduct"), PartnerRelease: v.f("partnerRelease"),
			Position: v.f("position"), State: v.f("state"), AgreedDate: v.f("agreedDate"),
			Decision: v.f("decision"), SharedSections: []string{}}
		if shared != nil {
			s.SharedSectionsPath = relStrPtr(relJoin(v.path, shared))
			s.SharedSections = SplitReleaseList(r.formField(*s.SharedSectionsPath, "refs"))
		}
		out.SyncPoints = append(out.SyncPoints, s)
	}

	depNode := root.ChildByMember("dependencyChanges")
	out.DependencyChangesPath = relJoin(rootPath, depNode) + "/content"
	out.DependencyChanges = []SpecDependencyChange{}
	value, _, err := SpecEmbedded(r.doc, out.DependencyChangesPath)
	if err != nil {
		if e, ok := err.(*SpecEmbeddedException); ok {
			out.DependencyChangesError = relStrPtr(e.Code)
		} else {
			out.DependencyChangesError = relStrPtr(SpecEmbeddedCodeParse)
		}
	} else if list, ok := value.([]interface{}); ok {
		for _, e := range list {
			if em, ok := e.(*YamlMap); ok && em != nil {
				out.DependencyChanges = append(out.DependencyChanges,
					relDependencyChange(out.DependencyChangesPath, e))
			}
		}
	}

	impactNode := root.ChildByMember("impactSet")
	out.ImpactSetPath = relJoin(rootPath, impactNode) + "/content"
	out.ImpactSet = r.formField(out.ImpactSetPath, "path")

	dlrNode := root.ChildByMember("deliveryRecord")
	dlrPath := relJoin(rootPath, dlrNode)
	dlrForm := relItem{path: dlrPath, form: r.form(dlrPath, dlrNode)}
	dlr := &out.DeliveryRecord
	dlr.Path = dlrPath
	dlr.Present = r.doc.HasValuesUnder(dlrPath)
	dlr.StagesDelivered = SplitReleaseList(dlrForm.f("stagesDelivered"))
	dlr.ChangeReport = dlrForm.f("changeReport")
	dlr.Items = []SpecDeliveredItem{}
	for _, v := range r.items(dlrPath, dlrNode, "items") {
		dlr.Items = append(dlr.Items, SpecDeliveredItem{
			Path: v.path, ID: v.id, ChangeItem: v.f("changeItem"),
			Delivered: relBoolOf(v.f("delivered")), Released: relBoolOf(v.f("released")),
			AcceptancePassed:         relBoolOf(v.f("acceptancePassed")),
			DependenciesInProduction: relBoolOf(v.f("dependenciesInProduction")),
			EnabledForUsers:          relBoolOf(v.f("enabledForUsers")),
			DocumentationUpdated:     relBoolOf(v.f("documentationUpdated")),
		})
	}
	dlr.SwitchedOff = []SpecSwitchedOffFeature{}
	for _, v := range r.items(dlrPath, dlrNode, "switchedOff") {
		dlr.SwitchedOff = append(dlr.SwitchedOff,
			SpecSwitchedOffFeature{v.path, v.id, v.f("feature"), v.f("dependency")})
	}
	dlr.FeatureStatus = []SpecFeatureStatus{}
	for _, v := range r.items(dlrPath, dlrNode, "featureStatus") {
		dlr.FeatureStatus = append(dlr.FeatureStatus,
			SpecFeatureStatus{v.path, v.id, v.f("feature"), v.f("status")})
	}
}
