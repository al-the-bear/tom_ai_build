package somruntime

// spec_section_history.go — one section's history through a release, read
// from the release's round change reports (`tom_specs_release_cycles.md`
// §RCY-MRK-RND; the report format, `tom_specs_change_report.md`).
//
// ReadSpecChangeReport reads a round report: its embedded section (checked
// against `change-report/1.1`) and its changed sections as they stood and
// stand. SectionHistory takes the reports of one release, in round order,
// follows one section through them — by its path, and once known by its
// section-id chain — and writes the history document. Finding the reports,
// ordering them and writing the file are the caller's
// (`tomspecs :spec-section-history`).

import (
	"regexp"
	"strconv"
	"strings"
)

// SpecSectionHistoryRefusalCode is why reports are not read, or no history
// is written from them.
type SpecSectionHistoryRefusalCode string

const (
	// SpecSectionHistoryRefusalReportInvalid: a report does not read.
	SpecSectionHistoryRefusalReportInvalid SpecSectionHistoryRefusalCode = "reportInvalid"
	// SpecSectionHistoryRefusalNotRound: a report given is not a round report.
	SpecSectionHistoryRefusalNotRound SpecSectionHistoryRefusalCode = "notRound"
	// SpecSectionHistoryRefusalMixedReleases: the reports are of more than
	// one release.
	SpecSectionHistoryRefusalMixedReleases SpecSectionHistoryRefusalCode = "mixedReleases"
)

// SpecSectionHistoryRefusalCodes lists every SpecSectionHistoryRefusalCode,
// in declaration order.
func SpecSectionHistoryRefusalCodes() []SpecSectionHistoryRefusalCode {
	return []SpecSectionHistoryRefusalCode{SpecSectionHistoryRefusalReportInvalid,
		SpecSectionHistoryRefusalNotRound, SpecSectionHistoryRefusalMixedReleases}
}

// SpecSectionHistoryRefusal is reports ReadSpecChangeReport or SectionHistory
// does not take.
type SpecSectionHistoryRefusal struct {
	Code SpecSectionHistoryRefusalCode
	// Concerns is the report it concerns (its name), when one.
	Concerns *string
	// Message is what is wrong, in words.
	Message string
}

// Error implements the error interface.
func (r *SpecSectionHistoryRefusal) Error() string {
	return "SpecSectionHistoryRefusal(" + string(r.Code) + "): " + r.Message
}

// ToJSON is the canonical JSON form.
func (r *SpecSectionHistoryRefusal) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", string(r.Code))
	m.Set("concerns", vcmpOptStr(r.Concerns))
	m.Set("message", r.Message)
	return m
}

// SpecChangeReportSection is one changed section of a change report
// (`CS-<n>`).
type SpecChangeReportSection struct {
	Number   int
	Document string
	// Path is the section's path (the earlier one for a removed item).
	Path string
	// Chain is its section-id chain.
	Chain string
	// Start is its part at the round start; nil when it did not exist then.
	Start *string
	// Now is the same at the round's end; nil when it was removed.
	Now *string
}

// ToJSON is the canonical JSON form.
func (s *SpecChangeReportSection) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("number", s.Number)
	m.Set("document", s.Document)
	m.Set("path", s.Path)
	m.Set("chain", s.Chain)
	m.Set("start", vcmpOptStr(s.Start))
	m.Set("now", vcmpOptStr(s.Now))
	return m
}

// SpecChangeReport is a change report as ReadSpecChangeReport reads it.
type SpecChangeReport struct {
	// Name is what the report is called (its file).
	Name string
	// Data is the embedded section's value.
	Data *YamlMap
	// Sections are the changed sections, in the report's order.
	Sections []*SpecChangeReportSection
}

func (r *SpecChangeReport) str(key string) string {
	s, _ := r.Data.GetOr(key).(string)
	return s
}

func (r *SpecChangeReport) optStr(key string) *string {
	if s, ok := r.Data.GetOr(key).(string); ok {
		return &s
	}
	return nil
}

// Kind is `round` or `base-to-release`.
func (r *SpecChangeReport) Kind() string { return r.str("kind") }

// Product is the product of the release.
func (r *SpecChangeReport) Product() string { return r.str("product") }

// Version is the release's version.
func (r *SpecChangeReport) Version() string { return r.str("version") }

// Round is the round (`round-2`); nil for a report that is no round report.
func (r *SpecChangeReport) Round() *string { return r.optStr("round") }

// Step is the review's step folder, or nil.
func (r *SpecChangeReport) Step() *string { return r.optStr("step") }

// FromCommit is the commit the round started at.
func (r *SpecChangeReport) FromCommit() *string { return r.optStr("fromCommit") }

// ToCommit is the commit the round ended at.
func (r *SpecChangeReport) ToCommit() *string { return r.optStr("toCommit") }

// Changes are every change entry, in the report's order.
func (r *SpecChangeReport) Changes() []*YamlMap {
	var out []*YamlMap
	l, _ := r.Data.GetOr("changes").([]interface{})
	for _, c := range l {
		if m, ok := c.(*YamlMap); ok {
			out = append(out, m)
		}
	}
	return out
}

// PlanningWrites are the dependency update's planning writes, in the
// report's order; empty for a report that lists none.
func (r *SpecChangeReport) PlanningWrites() []*YamlMap {
	var out []*YamlMap
	l, _ := r.Data.GetOr("planningWrites").([]interface{})
	for _, c := range l {
		if m, ok := c.(*YamlMap); ok {
			out = append(out, m)
		}
	}
	return out
}

var (
	shistChangesHeading = regexp.MustCompile(`^## <!--\[CHANGES\]-->`)
	shistSectionHeading = regexp.MustCompile(`^### <!--\[CS-([0-9]+)\]--> (.*)$`)
	shistPartHeading    = regexp.MustCompile(`^#### <!--\[(START|NOW)-[0-9]+\]-->`)
	shistFence          = regexp.MustCompile("^(`{3,})([A-Za-z]*)$")
)

// ReadSpecChangeReport reads the change report markdown (`change-report/1.0`
// or `1.2`), called name. Its embedded section is checked against
// `change-report.schema.json`, found by schemas (nil: the bundled copies).
// Refused with a *SpecSectionHistoryRefusal (`reportInvalid`).
func ReadSpecChangeReport(markdown, name string, schemas *SpecSchemaResolver) (*SpecChangeReport, error) {
	invalid := func(why string) error {
		n := name
		return &SpecSectionHistoryRefusal{Code: SpecSectionHistoryRefusalReportInvalid, Message: name + ": " + why,
			Concerns: &n}
	}
	lines := strings.Split(markdown, "\n")
	var yaml *string
	inChanges := false
	sections := []*SpecChangeReportSection{}
	var cs []string
	var document, path, start, now, part *string
	finish := func() error {
		if cs == nil {
			return nil
		}
		if document == nil || path == nil {
			return invalid("CS-" + cs[1] + " names no Document or Path")
		}
		title := cs[2]
		prefix := *document + ": "
		chain := title
		if strings.HasPrefix(title, prefix) {
			chain = title[len(prefix):]
		}
		n, _ := strconv.Atoi(cs[1])
		sections = append(sections, &SpecChangeReportSection{Number: n, Document: *document, Path: *path,
			Chain: chain, Start: start, Now: now})
		cs = nil
		document, path, start, now, part = nil, nil, nil, nil, nil
		return nil
	}
	for k := 0; k < len(lines); k++ {
		line := lines[k]
		if open := shistFence.FindStringSubmatch(line); open != nil {
			close := -1
			for j := k + 1; j < len(lines); j++ {
				if lines[j] == open[1] {
					close = j
					break
				}
			}
			if close < 0 {
				return nil, invalid("the fenced block at line " + strconv.Itoa(k+1) + " is not closed")
			}
			text := strings.Join(lines[k+1:close], "\n")
			switch {
			case cs != nil && part != nil && *part == "START":
				start = &text
			case cs != nil && part != nil && *part == "NOW":
				now = &text
			case inChanges:
				if yaml == nil {
					yaml = &text
				}
			}
			part = nil
			k = close
			continue
		}
		if shistChangesHeading.MatchString(line) {
			if err := finish(); err != nil {
				return nil, err
			}
			inChanges = true
			continue
		}
		if h := shistSectionHeading.FindStringSubmatch(line); h != nil {
			if err := finish(); err != nil {
				return nil, err
			}
			cs = h
			continue
		}
		if p := shistPartHeading.FindStringSubmatch(line); p != nil {
			s := p[1]
			part = &s
			continue
		}
		if strings.HasPrefix(line, "#") {
			if err := finish(); err != nil {
				return nil, err
			}
			inChanges = false
			continue
		}
		if cs == nil {
			continue
		}
		if strings.HasPrefix(line, "Document: ") {
			s := line[len("Document: "):]
			document = &s
		} else if strings.HasPrefix(line, "Path: ") {
			s := line[len("Path: "):]
			path = &s
		}
	}
	if err := finish(); err != nil {
		return nil, err
	}

	if yaml == nil {
		return nil, invalid("it has no CHANGES section with a block")
	}
	parsed := ParseEmbeddedYaml(*yaml)
	value, isMap := parsed.Value.(*YamlMap)
	if !parsed.OK() || !isMap {
		return nil, invalid("its CHANGES block does not read as a YAML map")
	}
	resolver := schemas
	if resolver == nil {
		resolver = NewSpecSchemaResolver(nil, "", nil)
	}
	schema := resolver.Resolve(KChangeReportSchemaID)
	if schema == nil {
		return nil, invalid("the schema " + KChangeReportSchemaID + " is not found")
	}
	result := NewSpecJsonSchemaChecker(resolver).Check(value, schema, KChangeReportSchemaID)
	if len(result.Errors) > 0 {
		e := result.Errors[0]
		at := e.Path
		if at == "" {
			at = "/"
		}
		return nil, invalid("its CHANGES block fails change-report/1.1 at " + at + ": " + e.Message)
	}
	return &SpecChangeReport{Name: name, Data: value, Sections: sections}, nil
}

// SpecSectionRound is one round of a section's history.
type SpecSectionRound struct {
	// Report is the report it comes from.
	Report *SpecChangeReport
	// Section is the section as the report holds it.
	Section *SpecChangeReportSection
	// Changes are the report's changes of the section, in the report's order.
	Changes []*YamlMap
}

// ChangeItems are the change items of its changes, in order, each once.
func (r *SpecSectionRound) ChangeItems() []string {
	items := []string{}
	for _, c := range r.Changes {
		l, _ := c.GetOr("changeItems").([]interface{})
		for _, x := range l {
			if s, ok := x.(string); ok && !vcmpContains(items, s) {
				items = append(items, s)
			}
		}
	}
	return items
}

// Unattributed is how many of its changes were made without a mark.
func (r *SpecSectionRound) Unattributed() int {
	n := 0
	for _, c := range r.Changes {
		if b, _ := c.GetOr("unattributed").(bool); b {
			n++
		}
	}
	return n
}

// ToJSON is the canonical JSON form.
func (r *SpecSectionRound) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("report", r.Report.Name)
	m.Set("round", vcmpOptStr(r.Report.Round()))
	m.Set("step", vcmpOptStr(r.Report.Step()))
	m.Set("fromCommit", vcmpOptStr(r.Report.FromCommit()))
	m.Set("toCommit", vcmpOptStr(r.Report.ToCommit()))
	m.Set("path", r.Section.Path)
	m.Set("chain", r.Section.Chain)
	m.Set("changeItems", rendStrs(r.ChangeItems()))
	m.Set("unattributed", r.Unattributed())
	m.Set("added", r.Section.Start == nil)
	m.Set("removed", r.Section.Now == nil)
	return m
}

// SpecSectionHistory is what SectionHistory answers.
type SpecSectionHistory struct {
	// Section is the section's path as asked.
	Section string
	// Document is the document, when the rounds name one; nil without
	// history.
	Document *string
	// Chain is the section's section-id chain (its latest); nil without
	// history.
	Chain *string
	// Reports are the reports read, in order.
	Reports []*SpecChangeReport
	// Rounds are the rounds that changed the section, in order.
	Rounds []*SpecSectionRound
	// Markdown is the history document; nil without history.
	Markdown *string
}

// HasHistory reports whether any report holds the section.
func (h *SpecSectionHistory) HasHistory() bool { return len(h.Rounds) > 0 }

// NewestCommit is the newest end commit of the reports read.
func (h *SpecSectionHistory) NewestCommit() *string {
	if len(h.Reports) == 0 {
		return nil
	}
	return h.Reports[len(h.Reports)-1].ToCommit()
}

// ToJSON is the canonical JSON form (without the document's text).
func (h *SpecSectionHistory) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("section", h.Section)
	m.Set("document", vcmpOptStr(h.Document))
	m.Set("chain", vcmpOptStr(h.Chain))
	names := make([]interface{}, len(h.Reports))
	for i, r := range h.Reports {
		names[i] = r.Name
	}
	m.Set("reports", names)
	m.Set("newestCommit", vcmpOptStr(h.NewestCommit()))
	rounds := make([]interface{}, len(h.Rounds))
	for i, r := range h.Rounds {
		rounds[i] = r.ToJSON()
	}
	m.Set("rounds", rounds)
	m.Set("noHistory", !h.HasHistory())
	return m
}

// SectionHistory is the history of the section (a document path) through
// the round reports of one release, in round order: every report a round
// report (`notRound`) of the same product and version (`mixedReleases`);
// the section followed from the newest report back by its path and, once
// known, its section-id chain (chain when given; a rename of its id adds the
// old chain); document (nil: any) narrows it to one document; then the
// history document. No report holding the section: no rounds, no document.
// Refused with a *SpecSectionHistoryRefusal.
func SectionHistory(reports []*SpecChangeReport, section string, chain, document *string) (*SpecSectionHistory, error) {
	for _, r := range reports {
		if r.Kind() != "round" {
			n := r.Name
			return nil, &SpecSectionHistoryRefusal{Code: SpecSectionHistoryRefusalNotRound, Concerns: &n,
				Message: r.Name + " is a " + r.Kind() + " report, not a round report"}
		}
	}
	for i := 1; i < len(reports); i++ {
		r, first := reports[i], reports[0]
		if r.Product() != first.Product() || r.Version() != first.Version() {
			n := r.Name
			return nil, &SpecSectionHistoryRefusal{Code: SpecSectionHistoryRefusalMixedReleases, Concerns: &n,
				Message: r.Name + " is of " + r.Product() + " " + r.Version() + ", " + first.Name + " of " +
					first.Product() + " " + first.Version() + ": a history covers one release"}
		}
	}

	chains := []string{}
	if chain != nil {
		chains = append(chains, *chain)
	}
	addChain := func(c string) {
		if !vcmpContains(chains, c) {
			chains = append(chains, c)
		}
	}
	var found []*SpecSectionRound
	for ri := len(reports) - 1; ri >= 0; ri-- {
		r := reports[ri]
		changes := r.Changes()
		for _, s := range r.Sections {
			if document != nil && s.Document != *document {
				continue
			}
			var hit bool
			if len(chains) == 0 {
				hit = s.Path == section
			} else {
				hit = vcmpContains(chains, s.Chain)
			}
			if !hit {
				continue
			}
			addChain(s.Chain)
			var own []*YamlMap
			for _, c := range changes {
				if d, _ := c.GetOr("document").(string); d == s.Document {
					if sec, _ := c.GetOr("section").(string); sec == s.Path {
						own = append(own, c)
					}
				}
			}
			for _, c := range own {
				if w, _ := c.GetOr("what").(string); w != "itemId" {
					continue
				}
				segments := strings.Split(s.Chain, " > ")
				nv, _ := c.GetOr("new").(string)
				old, oldIsStr := c.GetOr("old").(string)
				if _, newIsStr := c.GetOr("new").(string); newIsStr && segments[len(segments)-1] == nv && oldIsStr {
					segments[len(segments)-1] = old
					addChain(strings.Join(segments, " > "))
				}
			}
			found = append([]*SpecSectionRound{{Report: r, Section: s, Changes: own}}, found...)
			break
		}
	}
	if len(found) == 0 {
		return &SpecSectionHistory{Section: section, Document: document, Chain: chain, Reports: reports,
			Rounds: []*SpecSectionRound{}}, nil
	}
	last := found[len(found)-1].Section
	ids := []string{}
	for _, c := range chains {
		segs := strings.Split(c, " > ")
		id := segs[len(segs)-1]
		if !vcmpContains(ids, id) {
			ids = append(ids, id)
		}
	}
	md := shistHistory(section, last, reports, found, ids)
	doc, ch := last.Document, last.Chain
	return &SpecSectionHistory{Section: section, Document: &doc, Chain: &ch, Reports: reports, Rounds: found,
		Markdown: &md}, nil
}

// ---------------------------------------------------------------------------
// The document
// ---------------------------------------------------------------------------

func shistOpt(s *string) string {
	if s == nil {
		return "null"
	}
	return *s
}

func shistHistory(section string, last *SpecChangeReportSection, reports []*SpecChangeReport,
	rounds []*SpecSectionRound, ids []string) string {
	first := reports[0]
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# <!--[SECTION-HISTORY]--> Section History: " + last.Chain)
	w("")
	w("Product: " + first.Product())
	w("Version: " + first.Version())
	w("Document: " + last.Document)
	w("Section: " + section)
	w("Chain: " + last.Chain)
	rs := make([]string, len(reports))
	for i, r := range reports {
		rs[i] = shistOpt(r.Round()) + " (" + r.Name + ")"
	}
	w("Reports: " + strings.Join(rs, ", "))
	w("NewestCommit: " + shistOpt(reports[len(reports)-1].ToCommit()))
	rn := make([]string, len(rounds))
	for i, r := range rounds {
		rn[i] = shistOpt(r.Report.Round())
	}
	w("Rounds: " + strings.Join(rn, ", "))

	base := rounds[0].Section.Start
	lastRound := rounds[len(rounds)-1]
	removed := lastRound.Section.Now == nil
	newest := ""
	if lastRound.Section.Now != nil {
		newest = *lastRound.Section.Now
	} else if lastRound.Section.Start != nil {
		newest = *lastRound.Section.Start
	}
	var marks []SpecReleaseChangeMark
	for _, r := range rounds {
		now := ""
		if r.Section.Now != nil {
			now = *r.Section.Now
		}
		marks = append(marks, ReleaseChangeMarksOf(now)...)
	}
	firstRound := shistOpt(rounds[0].Report.Round())
	w("")
	w("## <!--[THROUGH-RELEASE]--> Through the Release")
	w("")
	if base == nil {
		w("The section did not exist at the release's base: it was added in " + firstRound +
			". Every change of the release is marked, each naming the change items of the round marks it overlaps.")
	} else {
		w("The section as it stood at the release's base (the start of " + firstRound +
			"), every change of the release marked, each naming the change items of the round marks it overlaps.")
	}
	w("")
	baseText := ""
	if base != nil {
		baseText = *base
	}
	w(strings.TrimRightFunc(shistMarkedDiff(shistClean(baseText, ids), shistClean(newest, ids), marks), shistIsSpace))
	if removed {
		items := lastRound.ChangeItems()
		line := "Removed in " + shistOpt(lastRound.Report.Round())
		if len(items) > 0 {
			line += " (" + strings.Join(items, ", ") + ")"
		}
		if lastRound.Unattributed() > 0 {
			line += ", unattributed"
		}
		w("")
		w(line + ".")
	}
	var conflicts []string
	for _, r := range rounds {
		now := ""
		if r.Section.Now != nil {
			now = *r.Section.Now
		}
		for _, c := range ConflictBlocksOf(now) {
			if vcmpContains(conflicts, c) {
				continue
			}
			conflicts = append(conflicts, c)
			w("")
			w("Conflict recorded in " + shistOpt(r.Report.Round()) + ":")
			w("")
			w(c)
		}
	}

	w("")
	w("## <!--[ROUNDS]--> Round by Round")
	for k, r := range rounds {
		s := r.Section
		items := r.ChangeItems()
		w("")
		w("### <!--[ROUND-" + strconv.Itoa(k+1) + "]--> " + shistOpt(r.Report.Round()))
		w("")
		w("Report: " + r.Report.Name)
		if r.Report.Step() != nil {
			w("Step: " + *r.Report.Step())
		}
		w("FromCommit: " + shistOpt(r.Report.FromCommit()))
		w("ToCommit: " + shistOpt(r.Report.ToCommit()))
		w("Path: " + s.Path)
		if len(items) == 0 {
			w("ChangeItems: -")
		} else {
			w("ChangeItems: " + strings.Join(items, ", "))
		}
		w("Unattributed: " + strconv.Itoa(r.Unattributed()))
		descs := make([]string, len(r.Changes))
		for i, c := range r.Changes {
			descs[i] = shistDescribe(c)
		}
		w("Changes: " + strings.Join(descs, "; "))
		w("")
		if s.Start == nil {
			w("Added in this round.\n")
		}
		if s.Now != nil {
			w(strings.TrimRightFunc(shistDisplay(*s.Now), shistIsSpace))
		} else {
			w("Removed in this round; it stood:")
			w("")
			start := ""
			if s.Start != nil {
				start = *s.Start
			}
			w(strings.TrimRightFunc(shistDisplay(start), shistIsSpace))
		}
	}
	return b.String()
}

// shistDart is v as Dart's string interpolation prints it.
func shistDart(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case bool:
		if t {
			return "true"
		}
		return "false"
	}
	return SpecJSONEncode(v)
}

// shistDescribe is how a change entry reads in a round's `Changes:` field.
func shistDescribe(c *YamlMap) string {
	var what string
	switch w := c.GetOr("what").(type) {
	case string:
		switch w {
		case "formField":
			what = "form field " + shistDart(c.GetOr("field"))
		case "item":
			sid := c.GetOr("sectionId")
			if sid == nil {
				sid = c.GetOr("path")
			}
			what = "item " + shistDart(sid)
		case "itemId":
			what = "section id"
		default:
			what = w
		}
	}
	var items []string
	l, _ := c.GetOr("changeItems").([]interface{})
	for _, x := range l {
		items = append(items, shistDart(x))
	}
	out := shistDart(c.GetOr("kind")) + " " + what
	if len(items) > 0 {
		out += " (" + strings.Join(items, ", ") + ")"
	}
	if b, _ := c.GetOr("unattributed").(bool); b {
		out += ", unattributed"
	}
	return out
}

// shistSpace is Dart's `\s` as a character class body.
const shistSpace = `\t\n\v\f\r \x{00a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}\x{feff}`

var (
	shistHashHeading = regexp.MustCompile(`^#+ (.*)$`)
	shistDivHeading  = regexp.MustCompile(`^<div class="heading[0-9]+"[^>]*>(.*)</div>$`)
	shistKeyValue    = regexp.MustCompile(`<!--\[[^\]]*\][^>]*-->[` + shistSpace + `]*`)
	shistAnchor      = regexp.MustCompile(`<a id="[^"]*"></a>[` + shistSpace + `]?`)
	shistHeadingID   = regexp.MustCompile(`<!--\[([^\]]+)\]`)
	shistToken       = regexp.MustCompile(`[` + shistSpace + `]+|[A-Za-z0-9_]+|[^` + shistSpace + `A-Za-z0-9_]`)
)

// shistIsSpace is Dart's whitespace, as String.trim reads it.
func shistIsSpace(r rune) bool {
	switch {
	case r == '\t' || r == '\n' || r == '\v' || r == '\f' || r == '\r' || r == ' ' || r == 0x85 || r == 0xa0 ||
		r == 0x1680 || (r >= 0x2000 && r <= 0x200a) || r == 0x2028 || r == 0x2029 || r == 0x202f ||
		r == 0x205f || r == 0x3000 || r == 0xfeff:
		return true
	}
	return false
}

func shistTrim(s string) string { return strings.TrimFunc(s, shistIsSpace) }

// shistDisplay is a section's part as the history shows it: its heading line
// a bold `Heading:` line without its key-value region, every anchor removed.
func shistDisplay(part string) string {
	lines := strings.Split(part, "\n")
	for k, line := range lines {
		if k == 0 {
			h := shistHashHeading.FindStringSubmatch(line)
			if h == nil {
				h = shistDivHeading.FindStringSubmatch(line)
			}
			if h != nil {
				line = "**Heading:** " + shistKeyValue.ReplaceAllLiteralString(h[1], "")
			}
		}
		lines[k] = shistAnchor.ReplaceAllLiteralString(line, "")
	}
	return strings.Join(lines, "\n")
}

// shistClean is part as the release has it, shown: its release change marks
// accepted, its review marks rejected, its blocks removed — cut to the row of
// one of ids when part is its list's part holding the section as a row.
func shistClean(part string, ids []string) string {
	firstLine := strings.Split(part, "\n")[0]
	shown := shistDisplay(RemoveAnnotationBlocksText(ReleaseCleanText(part)))
	m := shistHeadingID.FindStringSubmatch(firstLine)
	if m == nil || vcmpContains(ids, m[1]) {
		return shown
	}
	if v, ok := shistRowView(shown, ids); ok {
		return v
	}
	return shown
}

// shistCells is the cells of a table row, split at every `|` not escaped.
func shistCells(row string) []string {
	t := shistTrim(row)
	var cells []string
	startAt := 0
	for i := 0; i < len(t); i++ {
		if t[i] == '|' && (i == 0 || t[i-1] != '\\') {
			cells = append(cells, t[startAt:i])
			startAt = i + 1
		}
	}
	cells = append(cells, t[startAt:])
	if len(cells) < 2 {
		return []string{}
	}
	out := []string{}
	for _, c := range cells[1 : len(cells)-1] {
		out = append(out, shistTrim(c))
	}
	return out
}

// shistRowView is the row of shown whose first cell is one of ids, as its
// item's own part; false when no table row names one of ids.
func shistRowView(shown string, ids []string) (string, bool) {
	lines := strings.Split(shown, "\n")
	for k, line := range lines {
		if !strings.HasPrefix(line, "|") {
			continue
		}
		cells := shistCells(line)
		if len(cells) == 0 || !vcmpContains(ids, cells[0]) {
			continue
		}
		h := k
		for h > 0 && strings.HasPrefix(lines[h-1], "|") {
			h--
		}
		if h >= k-1 {
			return "", false
		}
		labels := shistCells(lines[h])
		var b strings.Builder
		b.WriteString("**Heading:** " + cells[0] + "\n\n| TomSpecField | Value |\n| --- | --- |")
		for c := 1; c < len(cells) && c < len(labels); c++ {
			b.WriteString("\n" + SpecMarkdownTableRow([]string{labels[c], cells[c]}))
		}
		return b.String(), true
	}
	return "", false
}

// ---------------------------------------------------------------------------
// The marked difference
// ---------------------------------------------------------------------------

type shistOp struct {
	op, text string
}

// shistLCS is the operations of a longest common subsequence of a and b.
func shistLCS(a, b []string) []shistOp {
	n, m := len(a), len(b)
	dp := make([][]int, n+1)
	for i := range dp {
		dp[i] = make([]int, m+1)
	}
	for i := n - 1; i >= 0; i-- {
		for j := m - 1; j >= 0; j-- {
			switch {
			case a[i] == b[j]:
				dp[i][j] = dp[i+1][j+1] + 1
			case dp[i+1][j] >= dp[i][j+1]:
				dp[i][j] = dp[i+1][j]
			default:
				dp[i][j] = dp[i][j+1]
			}
		}
	}
	var ops []shistOp
	i, j := 0, 0
	for i < n && j < m {
		switch {
		case a[i] == b[j]:
			ops = append(ops, shistOp{"=", a[i]})
			i++
			j++
		case dp[i+1][j] >= dp[i][j+1]:
			ops = append(ops, shistOp{"-", a[i]})
			i++
		default:
			ops = append(ops, shistOp{"+", b[j]})
			j++
		}
	}
	for ; i < n; i++ {
		ops = append(ops, shistOp{"-", a[i]})
	}
	for ; j < m; j++ {
		ops = append(ops, shistOp{"+", b[j]})
	}
	return ops
}

// shistSlide is ops with every run of one kind that ends with the
// whitespace kept right before it moved one token left, as long as it does.
func shistSlide(ops []shistOp) []shistOp {
	o := append([]shistOp{}, ops...)
	for k := 1; k < len(o); k++ {
		if o[k].op == "=" || o[k-1].op != "=" {
			continue
		}
		e := k
		for e+1 < len(o) && o[e+1].op == o[k].op {
			e++
		}
		for k >= 1 && o[k-1].op == "=" && shistTrim(o[k-1].text) == "" && o[e].text == o[k-1].text {
			kind, t := o[k].op, o[k-1].text
			var repl []shistOp
			repl = append(repl, shistOp{kind, t})
			for i := k; i < e; i++ {
				repl = append(repl, shistOp{kind, o[i].text})
			}
			repl = append(repl, shistOp{"=", t})
			rest := append([]shistOp{}, o[e+1:]...)
			o = append(append(o[:k-1], repl...), rest...)
			k--
			e--
		}
		k = e
	}
	return o
}

func shistTokens(s string) []string { return shistToken.FindAllString(s, -1) }

// shistMarkedDiff is newer as older with every difference marked.
func shistMarkedDiff(older, newer string, marks []SpecReleaseChangeMark) string {
	var out []string
	ops := shistLCS(strings.Split(older, "\n"), strings.Split(newer, "\n"))
	k := 0
	for k < len(ops) {
		if ops[k].op == "=" {
			out = append(out, ops[k].text)
			k++
			continue
		}
		var gone, come []string
		for k < len(ops) && ops[k].op != "=" {
			if ops[k].op == "-" {
				gone = append(gone, ops[k].text)
			} else {
				come = append(come, ops[k].text)
			}
			k++
		}
		paired := len(gone)
		if len(come) < paired {
			paired = len(come)
		}
		for p := 0; p < paired; p++ {
			out = append(out, shistMarkedLine(gone[p], come[p], marks))
		}
		for _, g := range gone[paired:] {
			if shistTrim(g) != "" {
				out = append(out, shistMark(g, "", marks))
			}
		}
		for _, c := range come[paired:] {
			if shistTrim(c) == "" {
				out = append(out, c)
			} else {
				out = append(out, shistMark("", c, marks))
			}
		}
	}
	return strings.Join(out, "\n")
}

// shistMarkedLine is newer against older, one line, word by word.
func shistMarkedLine(older, newer string, marks []SpecReleaseChangeMark) string {
	ops := shistSlide(shistLCS(shistTokens(older), shistTokens(newer)))
	var b strings.Builder
	k := 0
	for k < len(ops) {
		if ops[k].op == "=" {
			b.WriteString(ops[k].text)
			k++
			continue
		}
		var gone, come strings.Builder
		for k < len(ops) {
			op, t := ops[k].op, ops[k].text
			if op == "=" {
				e := k
				for e < len(ops) && ops[e].op == "=" && shistTrim(ops[e].text) == "" {
					e++
				}
				if e == k || e == len(ops) || ops[e].op == "=" {
					break
				}
				for w := k; w < e; w++ {
					gone.WriteString(ops[w].text)
					come.WriteString(ops[w].text)
				}
				k = e
				continue
			}
			if op == "-" {
				gone.WriteString(t)
			} else {
				come.WriteString(t)
			}
			k++
		}
		b.WriteString(shistMark(gone.String(), come.String(), marks))
	}
	return b.String()
}

// shistMark is the mark replacing gone by come, with the change items of
// the round marks it overlaps.
func shistMark(gone, come string, marks []SpecReleaseChangeMark) string {
	words := func(s string) map[string]bool {
		out := map[string]bool{}
		for _, t := range shistTokens(s) {
			if shistTrim(t) != "" {
				out[t] = true
			}
		}
		return out
	}
	overlap := func(a, b string) bool {
		x, y := words(a), words(b)
		if len(x) == 0 || len(y) == 0 {
			return false
		}
		all := func(p, q map[string]bool) bool {
			for k := range p {
				if !q[k] {
					return false
				}
			}
			return true
		}
		return all(x, y) || all(y, x)
	}
	items := []string{}
	for _, m := range marks {
		if overlap(m.Removed, gone) || overlap(m.Added, come) {
			for _, i := range m.ChangeItems {
				if !vcmpContains(items, i) {
					items = append(items, i)
				}
			}
		}
	}
	var mark string
	switch {
	case gone == "":
		mark = "{++" + come + "++}"
	case come == "":
		mark = "{--" + gone + "--}"
	default:
		mark = "{~~" + gone + "~>" + come + "~~}"
	}
	if len(items) == 0 {
		return mark
	}
	return mark + FormatChangeToken(items)
}

// ToJSON is the canonical JSON form of a release change mark.
func (m SpecReleaseChangeMark) ToJSON() *YamlMap {
	out := NewYamlMap()
	out.Set("kind", string(m.Kind))
	out.Set("removed", m.Removed)
	out.Set("added", m.Added)
	out.Set("changeItems", rendStrs(m.ChangeItems))
	return out
}
