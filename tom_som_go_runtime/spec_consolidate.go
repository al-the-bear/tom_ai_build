package somruntime

// spec_consolidate.go — the consolidation of a major
// (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): what its released
// releases delivered, read from their release documents' delivery records
// (`DLR`), the one place delivery is recorded. A port of the Dart reference
// `release/spec_consolidate.dart`.
//
// Consolidate is pure: it takes the releases as read (*SpecRelease, each
// with its release's Blueprint copy) and answers a *SpecConsolidation.
// Finding the folders and writing the report are the caller's
// (`tomspecs :spec-consolidate`).

import (
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// SpecConsolidationFindingCode says why a consolidation reports a release or
// an item; findings sort by it in the order the constants are declared.
type SpecConsolidationFindingCode int

// The finding codes, in their order.
const (
	// SpecConsolidationDeliveredWithoutRelease: a delivery record names an
	// item delivered while its release is not `released`.
	SpecConsolidationDeliveredWithoutRelease SpecConsolidationFindingCode = iota
	// SpecConsolidationDeliveredTwice: one feature or change item delivered
	// by two releases of one line, a replay excepted.
	SpecConsolidationDeliveredTwice
	// SpecConsolidationNotReleased: a release given whose `PRM` is not
	// `released`: reported, its content left out.
	SpecConsolidationNotReleased
	// SpecConsolidationBaseMissing: a release whose base is neither among
	// the releases given nor the major's first release.
	SpecConsolidationBaseMissing
)

var specConsolidationFindingCodeNames = []string{
	"deliveredWithoutRelease", "deliveredTwice", "notReleased", "baseMissing",
}

// Name is the code's name (`deliveredTwice`, …).
func (c SpecConsolidationFindingCode) Name() string {
	if int(c) >= 0 && int(c) < len(specConsolidationFindingCodeNames) {
		return specConsolidationFindingCodeNames[c]
	}
	return ""
}

// SpecConsolidationFinding is one finding of a consolidation.
type SpecConsolidationFinding struct {
	Code SpecConsolidationFindingCode
	// Release is the release it concerns (`<product>@<version>`), Document
	// its release document's name.
	Release, Document string
	// Concerns is what it concerns: an item, a feature, a version; nil for
	// none.
	Concerns *string
	Message  string
}

// ToJSON is the canonical JSON form.
func (f SpecConsolidationFinding) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", f.Code.Name())
	m.Set("release", f.Release)
	m.Set("document", f.Document)
	m.Set("concerns", rfoldOpt(f.Concerns))
	m.Set("message", f.Message)
	return m
}

// SpecConsolidatedEntry is what delivered one feature, requirement or stage.
type SpecConsolidatedEntry struct {
	ID string
	// DeliveredBy is the version of the release that delivered it first;
	// nil when none did.
	DeliveredBy *string
	// DeliveredIn are every release that delivered it, in version order.
	DeliveredIn []string
	// SwitchedOffIn are the releases that switched it off (features only).
	SwitchedOffIn []string
	// Planned: declared by the newest Blueprint or named by a change item.
	Planned bool
}

// ToJSON is the canonical JSON form.
func (e SpecConsolidatedEntry) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("id", e.ID)
	m.Set("deliveredBy", rfoldOpt(e.DeliveredBy))
	m.Set("deliveredIn", rfoldStrs(e.DeliveredIn))
	m.Set("switchedOffIn", rfoldStrs(e.SwitchedOffIn))
	m.Set("planned", e.Planned)
	return m
}

// SpecConsolidatedItem is one change item of the major:
// `<version>:CHI-ITEM-<n>`, at its original release.
type SpecConsolidatedItem struct {
	Item string
	// Release is the version of the release whose change set holds it.
	Release string
	// Title and Status as that change set holds them (nil when its release
	// was not given).
	Title, Status *string
	// Delivered: a delivery record says it was delivered, itself or by a
	// replay.
	Delivered bool
	// DeliveredIn are the releases that delivered it, in version order.
	DeliveredIn []string
	// Lines are the lines (`<major>.<minor>`) it was delivered on.
	Lines []string
	// ReplayedBy are the items replaying it, in version order.
	ReplayedBy []string
	// Replaces is the item it replays, for a replay; nil else.
	Replaces *string
}

// ToJSON is the canonical JSON form.
func (i SpecConsolidatedItem) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("item", i.Item)
	m.Set("release", i.Release)
	m.Set("title", rfoldOpt(i.Title))
	m.Set("status", rfoldOpt(i.Status))
	m.Set("replaces", rfoldOpt(i.Replaces))
	m.Set("delivered", i.Delivered)
	m.Set("deliveredIn", rfoldStrs(i.DeliveredIn))
	m.Set("lines", rfoldStrs(i.Lines))
	m.Set("replayedBy", rfoldStrs(i.ReplayedBy))
	return m
}

// SpecNotDelivered is what a major planned and did not deliver.
type SpecNotDelivered struct {
	// Items are change items `taken` or later whose delivery record does not
	// say delivered: `{item, title, status, recorded}`.
	Items []*YamlMap
	// SwitchedOff are features switched off and delivered by no release:
	// `{feature, release, dependency}`.
	SwitchedOff []*YamlMap
	// Stages are stages planned and delivered by no release.
	Stages []string
}

// ToJSON is the canonical JSON form.
func (n SpecNotDelivered) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("items", consMaps(n.Items))
	m.Set("switchedOff", consMaps(n.SwitchedOff))
	m.Set("stages", rfoldStrs(n.Stages))
	return m
}

func consMaps(items []*YamlMap) []interface{} {
	out := make([]interface{}, len(items))
	for i, m := range items {
		out[i] = m
	}
	return out
}

// SpecConsolidation is what Consolidate answers.
type SpecConsolidation struct {
	// Product is the product; nil when none is known.
	Product *string
	// Major is the major, from the released releases' versions; nil when
	// none was released.
	Major *int
	// Releases are the released releases consolidated, in version order;
	// LeftOut the ones left out (not released), by their document's name.
	Releases, LeftOut []string
	// Features, Requirements and Stages: what delivered each.
	Features, Requirements, Stages []SpecConsolidatedEntry
	// Items: per change item of the releases, at its original release.
	Items []SpecConsolidatedItem
	// NotDelivered is what was planned and not delivered.
	NotDelivered SpecNotDelivered
	// OpenDependencyChanges are the dependency changes open in the newest
	// released `PRM`: `{release, id, title, status, provider}`.
	OpenDependencyChanges []*YamlMap
	// Findings, by code, release and what they concern.
	Findings []SpecConsolidationFinding
}

// ToJSON is the canonical JSON form.
func (c *SpecConsolidation) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("product", rfoldOpt(c.Product))
	if c.Major == nil {
		m.Set("major", nil)
	} else {
		m.Set("major", *c.Major)
	}
	m.Set("releases", rfoldStrs(c.Releases))
	m.Set("leftOut", rfoldStrs(c.LeftOut))
	entries := func(es []SpecConsolidatedEntry) []interface{} {
		out := make([]interface{}, len(es))
		for i, e := range es {
			out[i] = e.ToJSON()
		}
		return out
	}
	m.Set("features", entries(c.Features))
	m.Set("requirements", entries(c.Requirements))
	m.Set("stages", entries(c.Stages))
	items := make([]interface{}, len(c.Items))
	for i, it := range c.Items {
		items[i] = it.ToJSON()
	}
	m.Set("items", items)
	m.Set("notDelivered", c.NotDelivered.ToJSON())
	m.Set("openDependencyChanges", consMaps(c.OpenDependencyChanges))
	findings := make([]interface{}, len(c.Findings))
	for i, f := range c.Findings {
		findings[i] = f.ToJSON()
	}
	m.Set("findings", findings)
	return m
}

// SpecTakenItemStatuses are the change item statuses from `taken` on: the
// item was planned into the release's work.
func SpecTakenItemStatuses() []string {
	return []string{"taken", "specified", "realized", "delivered"}
}

var (
	consMinorLine  = regexp.MustCompile(`^([0-9]+)\.([0-9]+)\.`)
	consMajor      = regexp.MustCompile(`^([0-9]+)\.`)
	consItemNumber = regexp.MustCompile(`([0-9]+)$`)
)

// ReleaseMinorLine is the line of version: `<major>.<minor>`; ok false for
// none.
func ReleaseMinorLine(version string) (string, bool) {
	m := consMinorLine.FindStringSubmatch(version)
	if m == nil {
		return "", false
	}
	return m[1] + "." + m[2], true
}

// consLineOr is the line of v, or v itself.
func consLineOr(v string) string {
	if l, ok := ReleaseMinorLine(v); ok {
		return l
	}
	return v
}

func consMajorOf(version string) *int {
	m := consMajor.FindStringSubmatch(version)
	if m == nil {
		return nil
	}
	n, err := strconv.Atoi(m[1])
	if err != nil {
		return nil
	}
	return &n
}

func consItemNumberOf(key string) int {
	m := consItemNumber.FindStringSubmatch(key)
	if m == nil {
		return 0
	}
	n, _ := strconv.Atoi(m[1])
	return n
}

// consOrderedSet is a set of strings in insertion order.
type consOrderedSet struct {
	items []string
}

func (s *consOrderedSet) add(v string) {
	if !relContains(s.items, v) {
		s.items = append(s.items, v)
	}
}

func (s *consOrderedSet) has(v string) bool { return relContains(s.items, v) }

type consItem struct {
	key, release            string
	title, status, replaces *string
	own                     *SpecChangeItem
	delivering, viaReplay   consOrderedSet
	replayedBy              consOrderedSet
}

type consDelivery struct {
	key, version string
	replay       bool
}

type consSwitched struct {
	off     SpecSwitchedOffFeature
	release *SpecRelease
}

// Consolidate is what the released releases among releases — the releases
// of one major, each read with its release's Blueprint copy — delivered
// (§RCY-PRM-DLV): per feature, requirement and stage the release that
// delivered it first and every one that did; per change item, at its
// original release, its status, whether it was delivered and the releases
// and lines it was delivered on; what was planned and not delivered; the
// dependency changes open in the newest released `PRM`; and the findings
// (deliveredWithoutRelease, deliveredTwice, notReleased, baseMissing).
func Consolidate(releases []*SpecRelease) *SpecConsolidation {
	findings := []SpecConsolidationFinding{}
	released := []*SpecRelease{}
	leftOut := []string{}
	str := func(s string) *string { return &s }
	for _, r := range releases {
		if relIs(r.Release.Status, "released") {
			released = append(released, r)
			continue
		}
		leftOut = append(leftOut, r.PrmName)
		status := "without a status"
		if r.Release.Status != nil {
			status = *r.Release.Status
		}
		findings = append(findings, SpecConsolidationFinding{Code: SpecConsolidationNotReleased,
			Release: r.Label(), Document: r.PrmName,
			Message:  r.Label() + " is " + status + ", not released: its content is left out",
			Concerns: r.Release.Version})
		for _, d := range r.DeliveryRecord.Items {
			if d.Delivered == nil || !*d.Delivered {
				continue
			}
			what := d.ID
			if d.ChangeItem != nil {
				what = *d.ChangeItem
			}
			findings = append(findings, SpecConsolidationFinding{Code: SpecConsolidationDeliveredWithoutRelease,
				Release: r.Label(), Document: r.PrmName,
				Message: "the delivery record of " + r.Label() + " names " + what +
					" delivered, but the release is not released",
				Concerns: str(what)})
		}
	}
	sort.SliceStable(released, func(a, b int) bool {
		return CompareReleaseVersions(*released[a].Release.Version, *released[b].Release.Version) < 0
	})
	versions := []string{}
	for _, r := range released {
		versions = append(versions, *r.Release.Version)
	}
	allVersions := map[string]bool{}
	for _, r := range releases {
		if r.Release.Version != nil {
			allVersions[*r.Release.Version] = true
		}
	}

	// baseMissing: every release after the major's first needs its base.
	for i, r := range released {
		if i == 0 {
			continue
		}
		base := r.Release.Base
		if base != nil && *base != "" && allVersions[*base] {
			continue
		}
		shown := "(none)"
		if base != nil && *base != "" {
			shown = *base
		}
		findings = append(findings, SpecConsolidationFinding{Code: SpecConsolidationBaseMissing,
			Release: r.Label(), Document: r.PrmName,
			Message: "the base " + shown + " of " + r.Label() + " is not among the releases given, and " +
				r.Label() + " is not the major's first",
			Concerns: base})
	}

	// The change items, at their original release.
	items := map[string]*consItem{}
	itemOrder := []string{}
	item := func(key string) *consItem {
		if it, ok := items[key]; ok {
			return it
		}
		it := &consItem{key: key, release: strings.SplitN(key, ":", 2)[0]}
		items[key] = it
		itemOrder = append(itemOrder, key)
		return it
	}
	for _, r := range released {
		v := *r.Release.Version
		for k := range r.ChangeItems {
			i := &r.ChangeItems[k]
			it := item(v + ":" + i.ID)
			it.title, it.status, it.own = i.Title, i.Status, i
			replaces := ""
			if i.Replaces != nil {
				replaces = *i.Replaces
			}
			if rep, ok := ParseSpecChangeItemRef(replaces); ok && rep.Version != nil {
				it.replaces = str(rep.String())
				item(rep.String()).replayedBy.add(it.key)
			}
		}
	}
	// Deliveries: (item key, delivering version, via a replay).
	deliveries := []consDelivery{}
	for _, r := range released {
		v := *r.Release.Version
		for _, d := range r.DeliveryRecord.Items {
			if d.Delivered == nil || !*d.Delivered {
				continue
			}
			ci := ""
			if d.ChangeItem != nil {
				ci = *d.ChangeItem
			}
			ref, ok := ParseSpecChangeItemRef(ci)
			if !ok {
				continue
			}
			key := ref.String()
			if ref.Version == nil {
				key = v + ":" + ref.ID
			}
			it := item(key)
			if ref.Version != nil && it.delivering.has(*ref.Version) {
				l1, ok1 := ReleaseMinorLine(*ref.Version)
				l2, ok2 := ReleaseMinorLine(v)
				if ok1 != ok2 || l1 != l2 {
					// Taken in from another line: counted once, at its
					// original release.
					continue
				}
			}
			it.delivering.add(v)
			deliveries = append(deliveries, consDelivery{key, v, it.replaces != nil})
			if it.replaces != nil {
				item(*it.replaces).delivering.add(v)
				item(*it.replaces).viaReplay.add(v)
			}
		}
	}
	releaseOf := func(version string) *SpecRelease {
		for _, x := range released {
			if relIs(x.Release.Version, version) {
				return x
			}
		}
		return nil
	}
	// deliveredTwice for items: two releases of one line, a replay excepted.
	for _, k := range itemOrder {
		it := items[k]
		lines, byLine := []string{}, map[string][]string{}
		for _, v := range it.delivering.items {
			if it.viaReplay.has(v) {
				continue
			}
			l := consLineOr(v)
			if _, ok := byLine[l]; !ok {
				lines = append(lines, l)
			}
			byLine[l] = append(byLine[l], v)
		}
		for _, line := range lines {
			vs := byLine[line]
			if len(vs) < 2 {
				continue
			}
			r := releaseOf(vs[1])
			findings = append(findings, SpecConsolidationFinding{Code: SpecConsolidationDeliveredTwice,
				Release: r.Label(), Document: r.PrmName,
				Message: it.key + " is delivered by " + strings.Join(vs, " and ") +
					", two releases of line " + line,
				Concerns: str(it.key)})
		}
	}

	// Features, requirements, stages.
	var newest *SpecRelease
	if len(released) > 0 {
		newest = released[len(released)-1]
	}
	declared := map[string][]string{}
	if newest != nil && newest.Blueprint() != nil {
		declared = ReleaseRegistryIDs(newest.Set.Model, []*SpecDocument{newest.Blueprint()})
	}
	declaredOf := func(registries []string) []string {
		out := []string{}
		for _, g := range registries {
			out = append(out, declared[g]...)
		}
		return out
	}
	featureIDs := append([]string{}, declaredOf(relFeatureRegistry)...)
	requirementIDs := append([]string{}, declaredOf(relRequirementRegistries)...)
	stageIDs := append([]string{}, declaredOf(relStageRegistry)...)
	named := func(into *[]string, ids []string) {
		for _, id := range ids {
			if !relContains(*into, id) {
				*into = append(*into, id)
			}
		}
	}
	for _, r := range released {
		for _, i := range r.ChangeItems {
			named(&featureIDs, i.Features)
			named(&requirementIDs, i.Requirements)
			named(&stageIDs, i.Stages)
		}
	}

	// Per release: what it delivered, and whether only through replays.
	type byVersion struct {
		order []string
		only  map[string]bool
	}
	featureBy := map[string]*byVersion{}
	featureOrder := []string{}
	requirementBy := map[string][]string{}
	stageBy := map[string][]string{}
	switchedOff := map[string][]consSwitched{}
	for _, r := range released {
		v := *r.Release.Version
		off := map[string]bool{}
		for _, s := range r.DeliveryRecord.SwitchedOff {
			if s.Feature != nil {
				off[*s.Feature] = true
			}
		}
		for _, s := range r.DeliveryRecord.SwitchedOff {
			if s.Feature != nil {
				switchedOff[*s.Feature] = append(switchedOff[*s.Feature], consSwitched{s, r})
			}
		}
		feature := func(f string, replay bool) {
			if off[f] {
				return
			}
			by, ok := featureBy[f]
			if !ok {
				by = &byVersion{only: map[string]bool{}}
				featureBy[f] = by
				featureOrder = append(featureOrder, f)
			}
			prev, had := by.only[v]
			if !had {
				by.order = append(by.order, v)
				prev = true
			}
			by.only[v] = prev && replay
		}
		for _, d := range deliveries {
			if d.version != v {
				continue
			}
			it, ok := items[d.key]
			if !ok || it.own == nil {
				continue
			}
			for _, f := range it.own.Features {
				feature(f, d.replay)
			}
			for _, q := range it.own.Requirements {
				if !relContains(requirementBy[q], v) {
					requirementBy[q] = append(requirementBy[q], v)
				}
			}
		}
		for _, s := range r.DeliveryRecord.FeatureStatus {
			if s.Feature != nil && relIs(s.Status, "Delivered") {
				feature(*s.Feature, false)
			}
		}
		for _, s := range r.DeliveryRecord.StagesDelivered {
			if !relContains(stageBy[s], v) {
				stageBy[s] = append(stageBy[s], v)
			}
		}
	}
	// deliveredTwice for features, in the order they were first delivered.
	for _, f := range featureOrder {
		by := featureBy[f]
		lines, byLine := []string{}, map[string][]string{}
		for _, v := range versions {
			only, ok := by.only[v]
			if !ok || only {
				continue // not, or by replay only
			}
			l := consLineOr(v)
			if _, ok := byLine[l]; !ok {
				lines = append(lines, l)
			}
			byLine[l] = append(byLine[l], v)
		}
		for _, line := range lines {
			vs := byLine[line]
			if len(vs) < 2 {
				continue
			}
			r := releaseOf(vs[1])
			findings = append(findings, SpecConsolidationFinding{Code: SpecConsolidationDeliveredTwice,
				Release: r.Label(), Document: r.PrmName,
				Message: "feature " + f + " is delivered by " + strings.Join(vs, " and ") +
					", two releases of line " + line,
				Concerns: str(f)})
		}
	}

	ordered := func(vs []string) []string {
		out := []string{}
		for _, v := range versions {
			if relContains(vs, v) {
				out = append(out, v)
			}
		}
		return out
	}
	first := func(vs []string) *string {
		if len(vs) == 0 {
			return nil
		}
		return str(vs[0])
	}
	featureDecl := declaredOf(relFeatureRegistry)
	features := []SpecConsolidatedEntry{}
	for _, f := range featureIDs {
		var keys []string
		if by, ok := featureBy[f]; ok {
			keys = by.order
		}
		ins := ordered(keys)
		offIn := []string{}
		for _, r := range released {
			for _, s := range r.DeliveryRecord.SwitchedOff {
				if relIs(s.Feature, f) {
					offIn = append(offIn, *r.Release.Version)
					break
				}
			}
		}
		planned := relContains(featureDecl, f)
		if !planned {
		outer:
			for _, r := range released {
				for _, i := range r.ChangeItems {
					if relContains(i.Features, f) {
						planned = true
						break outer
					}
				}
			}
		}
		features = append(features, SpecConsolidatedEntry{ID: f, DeliveredBy: first(ins), DeliveredIn: ins,
			SwitchedOffIn: ordered(offIn), Planned: planned})
	}
	requirements := []SpecConsolidatedEntry{}
	for _, q := range requirementIDs {
		ins := ordered(requirementBy[q])
		requirements = append(requirements, SpecConsolidatedEntry{ID: q, DeliveredBy: first(ins),
			DeliveredIn: ins, SwitchedOffIn: []string{}, Planned: true})
	}
	for _, r := range released {
		named(&stageIDs, r.DeliveryRecord.StagesDelivered)
	}
	stagePlanned := append([]string{}, declaredOf(relStageRegistry)...)
	for _, r := range released {
		for _, i := range r.ChangeItems {
			stagePlanned = append(stagePlanned, i.Stages...)
		}
	}
	stages := []SpecConsolidatedEntry{}
	for _, s := range stageIDs {
		ins := ordered(stageBy[s])
		stages = append(stages, SpecConsolidatedEntry{ID: s, DeliveredBy: first(ins), DeliveredIn: ins,
			SwitchedOffIn: []string{}, Planned: relContains(stagePlanned, s)})
	}

	// The items, in release order then by their order in the change set.
	keys := append([]string{}, itemOrder...)
	sort.SliceStable(keys, func(a, b int) bool {
		va, vb := strings.SplitN(keys[a], ":", 2)[0], strings.SplitN(keys[b], ":", 2)[0]
		if c := CompareReleaseVersions(va, vb); c != 0 {
			return c < 0
		}
		return consItemNumberOf(keys[a]) < consItemNumberOf(keys[b])
	})
	itemList := []SpecConsolidatedItem{}
	for _, k := range keys {
		it := items[k]
		ins := []string{}
		for _, v := range versions {
			if it.delivering.has(v) {
				ins = append(ins, v)
			}
		}
		for _, v := range it.delivering.items {
			if !relContains(versions, v) {
				ins = append(ins, v)
			}
		}
		lines := []string{}
		for _, v := range ins {
			if l, ok := ReleaseMinorLine(v); ok && !relContains(lines, l) {
				lines = append(lines, l)
			}
		}
		replayedBy := append([]string{}, it.replayedBy.items...)
		sort.SliceStable(replayedBy, func(a, b int) bool {
			return CompareReleaseVersions(strings.SplitN(replayedBy[a], ":", 2)[0],
				strings.SplitN(replayedBy[b], ":", 2)[0]) < 0
		})
		itemList = append(itemList, SpecConsolidatedItem{Item: k, Release: it.release, Title: it.title,
			Status: it.status, Replaces: it.replaces, Delivered: len(ins) > 0, DeliveredIn: ins,
			Lines: lines, ReplayedBy: replayedBy})
	}

	// What was planned and not delivered.
	notItems := []*YamlMap{}
	for _, r := range released {
		v := *r.Release.Version
		for _, i := range r.ChangeItems {
			if !relContainsPtr(SpecTakenItemStatuses(), i.Status) {
				continue
			}
			key := v + ":" + i.ID
			if items[key].delivering.has(v) {
				continue
			}
			recorded := false
			for _, d := range r.DeliveryRecord.Items {
				if relIs(d.ChangeItem, i.ID) || relIs(d.ChangeItem, key) {
					recorded = true
					break
				}
			}
			m := NewYamlMap()
			m.Set("item", key)
			m.Set("title", rfoldOpt(i.Title))
			m.Set("status", rfoldOpt(i.Status))
			m.Set("recorded", recorded)
			notItems = append(notItems, m)
		}
	}
	notSwitched := []*YamlMap{}
	for _, e := range features {
		if e.DeliveredBy != nil {
			continue
		}
		for _, s := range switchedOff[e.ID] {
			m := NewYamlMap()
			m.Set("feature", e.ID)
			m.Set("release", rfoldOpt(s.release.Release.Version))
			m.Set("dependency", rfoldOpt(s.off.Dependency))
			notSwitched = append(notSwitched, m)
		}
	}
	notStages := []string{}
	for _, e := range stages {
		if e.Planned && e.DeliveredBy == nil {
			notStages = append(notStages, e.ID)
		}
	}

	open := []*YamlMap{}
	if newest != nil {
		for _, d := range newest.DependencyChanges {
			if relContainsPtr(SpecFinishedDependencyChangeStatuses(), d.Status) {
				continue
			}
			m := NewYamlMap()
			m.Set("release", rfoldOpt(newest.Release.Version))
			m.Set("id", d.ID)
			m.Set("title", rfoldOpt(d.Title))
			m.Set("status", rfoldOpt(d.Status))
			m.Set("provider", rfoldOpt(d.Provider))
			open = append(open, m)
		}
	}

	sort.SliceStable(findings, func(a, b int) bool {
		x, y := findings[a], findings[b]
		if x.Code != y.Code {
			return x.Code < y.Code
		}
		if c := compareCodeUnits(x.Release, y.Release); c != 0 {
			return c < 0
		}
		cx, cy := "", ""
		if x.Concerns != nil {
			cx = *x.Concerns
		}
		if y.Concerns != nil {
			cy = *y.Concerns
		}
		return compareCodeUnits(cx, cy) < 0
	})
	var product *string
	if len(released) > 0 {
		product = released[0].Release.Product
	} else if len(releases) > 0 {
		product = releases[0].Release.Product
	}
	var major *int
	if len(versions) > 0 {
		major = consMajorOf(versions[0])
	}
	return &SpecConsolidation{Product: product, Major: major, Releases: versions, LeftOut: leftOut,
		Features: features, Requirements: requirements, Stages: stages, Items: itemList,
		NotDelivered:          SpecNotDelivered{Items: notItems, SwitchedOff: notSwitched, Stages: notStages},
		OpenDependencyChanges: open, Findings: findings}
}
