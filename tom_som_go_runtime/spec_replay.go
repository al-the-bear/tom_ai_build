package somruntime

// spec_replay.go — a replay: another line's released release run again as a
// new patch release, once the release that receives it is past Phase 3
// (`tom_specs_release_cycles.md` §RCY-PAR-REP): Replay, and the debt recorded
// before it (OweReplay, OwedReplayStates). Beside the take-in
// (spec_take_in.go): it writes the release part's lists through the same
// helpers.

import (
	"regexp"
	"strconv"
	"strings"
)

// SpecReplayRefusalCode is why Replay or OweReplay refuses.
type SpecReplayRefusalCode string

const (
	// SpecReplayRefusalPrmInvalid: a release document holds no release
	// (`PRM`).
	SpecReplayRefusalPrmInvalid SpecReplayRefusalCode = "prmInvalid"
	// SpecReplayRefusalNotReleased: the release replayed, or the release the
	// replay is set up on, is not released.
	SpecReplayRefusalNotReleased SpecReplayRefusalCode = "notReleased"
	// SpecReplayRefusalProductMismatch: the releases are releases of
	// different products.
	SpecReplayRefusalProductMismatch SpecReplayRefusalCode = "productMismatch"
	// SpecReplayRefusalAlreadyTakenIn: the release that receives the replay
	// took the version in already.
	SpecReplayRefusalAlreadyTakenIn SpecReplayRefusalCode = "alreadyTakenIn"
	// SpecReplayRefusalWrongDirection: results flow forward only
	// (TakeInFlowsForward).
	SpecReplayRefusalWrongDirection SpecReplayRefusalCode = "wrongDirection"
	// SpecReplayRefusalUnknownItem: a selected item is no item of the
	// replayed release, or one it dropped or moved.
	SpecReplayRefusalUnknownItem SpecReplayRefusalCode = "unknownItem"
	// SpecReplayRefusalNothingToReplay: the replayed release has no item left
	// to replay.
	SpecReplayRefusalNothingToReplay SpecReplayRefusalCode = "nothingToReplay"
	// SpecReplayRefusalKindRefusesCategory: a patch release takes no item of
	// the category (ReleaseCategoryCondition): the item is planned by hand.
	SpecReplayRefusalKindRefusesCategory SpecReplayRefusalCode = "kindRefusesCategory"
	// SpecReplayRefusalNotInWork: the release that owes the replay is no
	// longer in work (`released` or `withdrawn`).
	SpecReplayRefusalNotInWork SpecReplayRefusalCode = "notInWork"
)

// SpecReplayRefusal is a refused replay: nothing is written.
type SpecReplayRefusal struct {
	Code SpecReplayRefusalCode
	// Concerns is what it concerns, when one thing (a version, a change
	// item); nil otherwise.
	Concerns *string
	Message  string
}

func (r *SpecReplayRefusal) Error() string { return string(r.Code) + ": " + r.Message }

// ToJSON is the canonical JSON form: `{code, concerns, message}`.
func (r *SpecReplayRefusal) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", string(r.Code))
	m.Set("concerns", twmOptStr(r.Concerns))
	m.Set("message", r.Message)
	return m
}

// SpecReplayedItem is one item set up by a replay.
type SpecReplayedItem struct {
	// Item is the new item's id in the replay's change set; Replaces the item
	// it replays, `<version>:CHI-ITEM-<n>`.
	Item, Replaces string
	// Title and Category are copied; nil when absent.
	Title, Category *string
}

// ToJSON is the canonical JSON form.
func (i SpecReplayedItem) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("item", i.Item)
	m.Set("replaces", i.Replaces)
	m.Set("title", twmOptStr(i.Title))
	m.Set("category", twmOptStr(i.Category))
	return m
}

// SpecReplayResult is what Replay sets up: the new patch release folder, its
// `PRM` holding the replayed items and the version in its `replays`.
type SpecReplayResult struct {
	// Folder is the new release folder (CreateReleaseFolder); its Prm holds
	// the change set and the `replays` entry.
	Folder *SpecReleaseFolder
	// Replayed is the version replayed.
	Replayed string
	// Items are the items set up, in the replayed release's order.
	Items []SpecReplayedItem
}

// ToJSON is the canonical JSON form (without the documents).
func (r *SpecReplayResult) ToJSON() *YamlMap {
	items := []interface{}{}
	for _, i := range r.Items {
		items = append(items, i.ToJSON())
	}
	m := NewYamlMap()
	m.Set("folder", r.Folder.ToJSON())
	m.Set("replayed", r.Replayed)
	m.Set("items", items)
	return m
}

// SpecOweReplayResult is what OweReplay records.
type SpecOweReplayResult struct {
	// Prm is the release document with the owed replay recorded; unchanged
	// when it was owed already.
	Prm *SpecDocument
	// Version is the version owed a replay; Entry the entry's id
	// (`OWEREP-OWED-<n>`), the new one or the one recording the debt already.
	Version, Entry string
	// AlreadyOwed: the debt was recorded already; nothing new written.
	AlreadyOwed bool
}

// ToJSON is the canonical JSON form (without the document).
func (r *SpecOweReplayResult) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("version", r.Version)
	m.Set("entry", r.Entry)
	m.Set("alreadyOwed", r.AlreadyOwed)
	return m
}

// SpecOwedReplayState is an owed replay and whether it is settled.
type SpecOwedReplayState struct {
	// Owed is the entry recording the debt.
	Owed SpecOwedReplay
	// SettledBy are the release documents of the product whose `replays`
	// name the version (by their names), in the order given; empty while it
	// is open.
	SettledBy []string
}

// Settled reports whether some release document of the product replays the
// version.
func (s SpecOwedReplayState) Settled() bool { return len(s.SettledBy) > 0 }

// ToJSON is the canonical JSON form.
func (s SpecOwedReplayState) ToJSON() *YamlMap {
	owed := NewYamlMap()
	owed.Set("path", s.Owed.Path)
	owed.Set("id", s.Owed.ID)
	owed.Set("version", twmOptStr(s.Owed.Version))
	owed.Set("date", twmOptStr(s.Owed.Date))
	m := NewYamlMap()
	m.Set("owed", owed)
	m.Set("settled", s.Settled())
	m.Set("settledBy", tkinStrs(s.SettledBy))
	return m
}

// SpecReplayRequest is what Replay takes: the released release Items is the
// replay of, the released release Onto it is set up on, the new release's
// Version and Line (nil: that of Onto), Select (nil: every item it did not
// drop or move), and as CreateReleaseFolder takes them Releases, PrmName,
// Schemas, Date and Author.
type SpecReplayRequest struct {
	Items    *SpecDocument
	Onto     SpecReleaseFolderBase
	Version  string
	Line     *string
	Select   []string
	Releases []*SpecRelease
	PrmName  *string
	Schemas  *SpecSchemaResolver
	Date     *string
	Author   *string
}

var rplyItemIDRE = regexp.MustCompile(`^CHI-ITEM-([1-9][0-9]*)$`)

// Replay sets up a replay of the released release req.Items as a new patch
// release on the released release req.Onto (`tom_specs_release_cycles.md`
// §RCY-PAR-REP): the release folder CreateReleaseFolder creates from Onto
// (kind `patch`), whose change set gets one item per item of Items — the
// ones named by Select, else every item it did not drop or move — with
// title, category and links copied, `replaces: <items version>:<item>`,
// status `proposed` and no todo; its `PRM` gets the version of Items in its
// `replays`.
//
// Refused (*SpecReplayRefusal, nothing set up): `prmInvalid`, `notReleased`
// (Items or Onto), `productMismatch`, `alreadyTakenIn`, `wrongDirection`,
// `unknownItem`, `nothingToReplay`, `kindRefusesCategory`; and the release
// folder's refusals (*SpecReleaseFolderRefusal).
func Replay(model *SpecModel, req SpecReplayRequest) (*SpecReplayResult, error) {
	from, err := rplyReleaseOf(model, req.Items, "the replayed release")
	if err != nil {
		return nil, err
	}
	into, err := rplyReleaseOf(model, req.Onto.Prm, "the release replayed onto")
	if err != nil {
		return nil, err
	}
	if err := rplyCheckReceives(from, into, "replayed onto"); err != nil {
		return nil, err
	}
	if !tkinIs(into.Release.Status, "released") {
		return nil, &SpecReplayRefusal{Code: SpecReplayRefusalNotReleased, Concerns: into.Release.Version,
			Message: "the release replayed onto " + into.Label() + " is " +
				tkinStrOr(into.Release.Status, "without a status") +
				", not released; a replay is set up on a released release"}
	}

	fromVersion := *from.Release.Version
	var replayable []SpecChangeItem
	for _, i := range from.ChangeItems {
		if !tkinIs(i.Status, "dropped") && !tkinIs(i.Status, "moved") {
			replayable = append(replayable, i)
		}
	}
	var chosen []SpecChangeItem
	if req.Select == nil {
		chosen = replayable
	} else {
		for _, id := range req.Select {
			var item *SpecChangeItem
			for k := range replayable {
				if replayable[k].ID == id {
					item = &replayable[k]
					break
				}
			}
			if item == nil {
				left := ""
				for _, i := range from.ChangeItems {
					if i.ID == id {
						left = " (dropped or moved)"
					}
				}
				return nil, &SpecReplayRefusal{Code: SpecReplayRefusalUnknownItem, Concerns: twmStrPtr(id),
					Message: id + " is no item " + from.Label() + " delivered" + left}
			}
			dup := false
			for _, c := range chosen {
				if c.ID == item.ID {
					dup = true
				}
			}
			if !dup {
				chosen = append(chosen, *item)
			}
		}
	}
	if len(chosen) == 0 {
		return nil, &SpecReplayRefusal{Code: SpecReplayRefusalNothingToReplay, Concerns: twmStrPtr(fromVersion),
			Message: from.Label() + " has no item to replay"}
	}
	for _, i := range chosen {
		if _, ok := ReleaseCategoryCondition("patch", tkinStrOr(i.Category, "")); !ok {
			return nil, &SpecReplayRefusal{Code: SpecReplayRefusalKindRefusesCategory,
				Concerns: twmStrPtr(fromVersion + ":" + i.ID),
				Message: "a patch release takes no " + tkinStrOr(i.Category, "uncategorised") + " item: " +
					fromVersion + ":" + i.ID + " is planned by hand"}
		}
	}

	line := req.Line
	if line == nil {
		line = into.Release.Line
	}
	onto := req.Onto
	folder, err := CreateReleaseFolder(model, SpecReleaseFolderRequest{
		Product: tkinStrOr(into.Release.Product, ""), Version: req.Version, Kind: "patch", Line: line,
		Base: &onto, Releases: req.Releases, PrmName: req.PrmName, Schemas: req.Schemas,
		Date: req.Date, Author: req.Author,
	})
	if err != nil {
		return nil, err
	}

	prm := folder.Prm
	fresh, err := rplyReleaseOf(model, prm, "the new release")
	if err != nil {
		return nil, err
	}
	var setUp []SpecReplayedItem
	n := 0
	for _, i := range fresh.ChangeItems {
		if m := rplyItemIDRE.FindStringSubmatch(i.ID); m != nil {
			if k, _ := strconv.Atoi(m[1]); k > n {
				n = k
			}
		}
	}
	for _, i := range chosen {
		n++
		id := "CHI-ITEM-" + strconv.Itoa(n)
		path, err := prm.AddListItemWithSectionID(fresh.ChangeSetPath, id)
		if err != nil {
			return nil, err
		}
		form := path + "/content"
		if i.Title != nil {
			prm.SetHeadline(path, *i.Title)
		}
		for _, field := range []string{"category", "features", "requirements", "stages"} {
			if value, ok := req.Items.FormField(i.FormPath(), field); ok && value != "" {
				prm.SetFormField(form, field, value)
			}
		}
		replaces := fromVersion + ":" + i.ID
		prm.SetFormField(form, "status", "proposed")
		prm.SetFormField(form, "replaces", replaces)
		setUp = append(setUp, SpecReplayedItem{Item: id, Replaces: replaces, Title: i.Title, Category: i.Category})
	}
	if _, err := tkinAddReleaseEntry(model, prm, "replays",
		rplyCapitalised(from.Release.Kind)+" "+fromVersion+" replayed",
		[]tkinValue{{"version", &fromVersion}}); err != nil {
		return nil, err
	}
	return &SpecReplayResult{Folder: folder, Replayed: fromVersion, Items: setUp}, nil
}

// OweReplay records in the release document release of a release in work
// that it owes a replay of the released release items (the event of a
// release tagged on another line, received once release had passed Phase 3):
// an entry `{version, date}` in its `owedReplays`. A version owed already
// answers AlreadyOwed and changes nothing.
//
// Refused (*SpecReplayRefusal, nothing written): `prmInvalid`, `notReleased`
// (items), `notInWork` (release released or withdrawn), `productMismatch`,
// `alreadyTakenIn`, `wrongDirection`.
func OweReplay(model *SpecModel, release, items *SpecDocument, date *string) (*SpecOweReplayResult, error) {
	from, err := rplyReleaseOf(model, items, "the replayed release")
	if err != nil {
		return nil, err
	}
	into, err := rplyReleaseOf(model, release, "the release in work")
	if err != nil {
		return nil, err
	}
	if status := into.Release.Status; tkinIs(status, "released") || tkinIs(status, "withdrawn") {
		return nil, &SpecReplayRefusal{Code: SpecReplayRefusalNotInWork, Concerns: into.Release.Version,
			Message: into.Label() + " is " + *status + "; nothing is written into a released folder"}
	}
	if err := rplyCheckReceives(from, into, "owing the replay"); err != nil {
		return nil, err
	}
	version := *from.Release.Version
	for _, o := range into.Release.OwedReplays {
		if tkinIs(o.Version, version) {
			return &SpecOweReplayResult{Prm: release, Version: version, Entry: o.ID, AlreadyOwed: true}, nil
		}
	}
	prm := NewSpecDocument()
	prm.LoadJSON(release.ToJSON())
	prm.SetEmbeddedBinding(release.EmbeddedBinding())
	path, err := tkinAddReleaseEntry(model, prm, "owedReplays",
		"Replay of "+strings.ToLower(rplyCapitalised(from.Release.Kind))+" "+version+" owed",
		[]tkinValue{{"version", &version}, {"date", date}})
	if err != nil {
		return nil, err
	}
	entry, ok := prm.ItemSectionID(path)
	if !ok {
		entry = path[strings.LastIndex(path, "/")+1:]
	}
	return &SpecOweReplayResult{Prm: prm, Version: version, Entry: entry, AlreadyOwed: false}, nil
}

// OwedReplayStates are the owed replays of release, each settled once a
// release document of its product among product names the version in its
// `replays` (documents of other products are ignored).
func OwedReplayStates(release *SpecRelease, product []*SpecRelease) []SpecOwedReplayState {
	out := []SpecOwedReplayState{}
	same := func(a, b *string) bool { return (a == nil && b == nil) || (a != nil && b != nil && *a == *b) }
	for _, o := range release.Release.OwedReplays {
		settledBy := []string{}
		for _, r := range product {
			if !same(r.Release.Product, release.Release.Product) {
				continue
			}
			for _, p := range r.Release.Replays {
				if same(p.Version, o.Version) {
					settledBy = append(settledBy, r.PrmName)
					break
				}
			}
		}
		out = append(out, SpecOwedReplayState{Owed: o, SettledBy: settledBy})
	}
	return out
}

// rplyReleaseOf is the release of prm, refused as `prmInvalid` when it holds
// none or no version.
func rplyReleaseOf(model *SpecModel, prm *SpecDocument, what string) (*SpecRelease, error) {
	r, err := SpecReleaseOfPrm(model, prm)
	if err != nil {
		if _, ok := err.(*SpecDocumentSetError); !ok {
			return nil, err
		}
		r = nil
	}
	if r == nil || tkinStrOr(r.Release.Version, "") == "" {
		return nil, &SpecReplayRefusal{Code: SpecReplayRefusalPrmInvalid,
			Message: what + " has no release document (PRM) with a version"}
	}
	return r, nil
}

// rplyCheckReceives is the checks of a release from received by into by
// replay: from released, one product, not taken in, flowing forward.
func rplyCheckReceives(from, into *SpecRelease, what string) error {
	version := *from.Release.Version
	if !tkinIs(from.Release.Status, "released") {
		return &SpecReplayRefusal{Code: SpecReplayRefusalNotReleased, Concerns: twmStrPtr(version),
			Message: "the replayed release " + from.Label() + " is " +
				tkinStrOr(from.Release.Status, "without a status") + ", not released"}
	}
	fp, ip := from.Release.Product, into.Release.Product
	if !((fp == nil && ip == nil) || (fp != nil && ip != nil && *fp == *ip)) {
		return &SpecReplayRefusal{Code: SpecReplayRefusalProductMismatch, Concerns: fp,
			Message: from.Label() + " and " + into.Label() + " are releases of different products"}
	}
	for _, t := range into.Release.TakenIn {
		if tkinIs(t.Version, version) {
			return &SpecReplayRefusal{Code: SpecReplayRefusalAlreadyTakenIn, Concerns: twmStrPtr(version),
				Message: into.Label() + " took " + version + " in already"}
		}
	}
	if !TakeInFlowsForward(from.Release, into.Release) {
		return &SpecReplayRefusal{Code: SpecReplayRefusalWrongDirection, Concerns: twmStrPtr(version),
			Message: "results flow forward only: " + tkinStrOr(from.Release.Kind, "a release") + " " + version +
				" does not flow into " + tkinStrOr(into.Release.Kind, "release") + " " +
				tkinStrOr(into.Release.Version, "null") + " (" + what + ")"}
	}
	return nil
}

// rplyCapitalised is kind with its first letter upper case; `Release` for
// none.
func rplyCapitalised(kind *string) string {
	k := tkinStrOr(kind, "")
	if k == "" {
		k = "release"
	}
	return strings.ToUpper(k[:1]) + k[1:]
}
