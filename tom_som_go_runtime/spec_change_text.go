package somruntime

// spec_change_text.go — release change marks written into a value (SOM
// §11.9.3, *Release change marks*): ChangeMarkText, the text-level step of the
// write path of a release in work (SpecChangeWriter). A port of the Dart
// reference `changeMarkText` (spec_review_annotations.dart) by way of the C++
// runtime.

import (
	"sort"
	"strconv"
	"strings"
	"unicode/utf8"
)

// SpecChangeMarkedText is a value written as release change marks
// (ChangeMarkText, SOM §11.9.3).
type SpecChangeMarkedText struct {
	// Text is the value as written (the current value when nothing changed or
	// the write was refused).
	Text string
	// Exact reports whether accepting the marks gives exactly the new text and
	// rejecting them the round original.
	Exact bool
	// Changed reports whether the value changed.
	Changed bool
	// RefusedMark is the markup of the reviewer's proposal the write would
	// have touched, when it was refused; nil otherwise.
	RefusedMark *string
}

// Refused reports whether the write was refused.
func (t SpecChangeMarkedText) Refused() bool { return t.RefusedMark != nil }

// ToJSON is the canonical JSON form: `{text, exact, changed, refusedMark}`.
func (t SpecChangeMarkedText) ToJSON() map[string]any {
	return map[string]any{
		"text": t.Text, "exact": t.Exact, "changed": t.Changed, "refusedMark": nullableString(t.RefusedMark),
	}
}

// ChangeMarkText writes text into the value current of a release in work as
// release change marks (SOM §11.9.3, *Release change marks*), the write path
// every writer of a release goes through (SpecChangeWriter): marked against
// the round original, every new mark with an attribution token for author and
// changedAt ("" for none) and a change-item token naming the items of the
// release change marks it overlaps, then changeItems; review marks stay
// separate marks where they are (an edit touching one is refused, naming it);
// lines and release change marks the write leaves alone are kept as written.
// With canonical (a Markdown value) a text that differs from the release's
// only in canonical form is no change.
func ChangeMarkText(current, text string, changeItems []string, author, changedAt string,
	canonical bool) SpecChangeMarkedText {
	if text == current {
		return SpecChangeMarkedText{Text: current, Exact: true}
	}
	if canonical {
		clean := SpecNormalizeValueMarkdown(annCleanOf(text))
		if clean == SpecNormalizeValueMarkdown(annCleanOf(current)) {
			return SpecChangeMarkedText{Text: current, Exact: true}
		}
	}
	clean := annCleanOf(text)
	if clean == annCleanOf(current) {
		return SpecChangeMarkedText{Text: current, Exact: true}
	}
	if byLine, ok := chgMarkByLine(current, clean, changeItems, author, changedAt); ok {
		return byLine
	}
	return chgMarkHolding(current, clean, changeItems, author, changedAt)
}

// chgRange is a range of chgRejectedRanges.
type chgRange struct{ from, to int }

// chgRejectedRanges is the range each mark covers in the value with every
// mark rejected, counted in non-whitespace characters: its start, and its end
// (equal for an insertion or a comment).
func chgRejectedRanges(value string, marks []*annMark) []chgRange {
	out := make([]chgRange, 0, len(marks))
	n, pos := 0, 0
	for _, m := range marks {
		n += annNonSpaceCount(value[pos:m.start])
		ext := annNonSpaceCount(annMarkReplacement(m, false))
		out = append(out, chgRange{n, n + ext})
		n += ext
		pos = m.end
	}
	return out
}

// chgRangesOverlap reports whether two ranges overlap: they share a
// character, or one is empty and lies within or at an edge of the other.
func chgRangesOverlap(a, b chgRange) bool {
	if a.from == a.to {
		return b.from <= a.from && a.from <= b.to
	}
	if b.from == b.to {
		return a.from <= b.from && b.from <= a.to
	}
	return a.from < b.to && b.from < a.to
}

// chgAnchorPlace is where k non-whitespace characters of r (with its marks
// rm) pass.
func chgAnchorPlace(r string, rm []*annMark, k int) int {
	if k == 0 {
		return 0
	}
	n, i, mi := 0, 0, 0
	for i < len(r) {
		if mi < len(rm) && rm[mi].start == i {
			m := rm[mi]
			mi++
			if m.kind != SpecMarkKindInsertion {
				n += annNonSpaceCount(m.text)
			}
			i = m.end
			if n >= k {
				return i
			}
			continue
		}
		if !annIsAnchorSpace(r[i]) {
			n++
		}
		i++
		if n >= k {
			return i
		}
	}
	return len(r)
}

// chgLineUnits are the units ChangeMarkText keeps or marks again: the lines
// of value, a line break inside one of marks (from, end) or inside a fenced
// code block joining two lines into one unit.
func chgLineUnits(value string, marks []chgRange) []string {
	lines := strings.Split(value, "\n")
	code := annCodeLines(lines)
	var units []string
	pos := 0
	for k, line := range lines {
		joins := false
		if k > 0 {
			if code[k] && code[k-1] {
				joins = true
			} else {
				for _, ab := range marks {
					if ab.from+1 < pos && pos-1 < ab.to {
						joins = true
						break
					}
				}
			}
		}
		if joins {
			units[len(units)-1] += "\n" + line
		} else {
			units = append(units, line)
		}
		pos += len(line) + 1
	}
	return units
}

// chgSegment is one segment of chgMarkByLine: units of current, new lines,
// kept.
type chgSegment struct {
	raw  []int
	neu  []string
	keep bool
}

func chgPutSegment(segments []chgSegment, raw []int, neu []string, keep bool) []chgSegment {
	if len(segments) > 0 && !segments[len(segments)-1].keep && !keep {
		last := &segments[len(segments)-1]
		last.raw = append(last.raw, raw...)
		last.neu = append(last.neu, neu...)
		return segments
	}
	return append(segments, chgSegment{append([]int{}, raw...), append([]string{}, neu...), keep})
}

func chgLastKept(segments []chgSegment) bool {
	return len(segments) > 0 && segments[len(segments)-1].keep
}

func chgMarkRanges(value string) []chgRange {
	var out []chgRange
	for _, m := range annParse(value).marks {
		out = append(out, chgRange{m.start, m.end})
	}
	return out
}

func chgIsBlank(s string) bool {
	return strings.TrimFunc(s, embeddedIsTrimSpace) == ""
}

// chgMarkByLine is ChangeMarkText line by line (its step 5): ok false when
// current is one unit, or when its units marked one by one do not read back
// as clean and the round original.
func chgMarkByLine(current, clean string, changeItems []string, author, changedAt string) (SpecChangeMarkedText, bool) {
	units := chgLineUnits(current, chgMarkRanges(current))
	if len(units) < 2 {
		return SpecChangeMarkedText{}, false
	}
	cleans := make([]*string, len(units))
	for k, u := range units {
		c := annCleanOf(u)
		if c == "" && !chgIsBlank(u) {
			continue
		}
		cleans[k] = &c
	}
	var shown []int
	var shownTexts []string
	for k := range units {
		if cleans[k] != nil {
			shown = append(shown, k)
			shownTexts = append(shownTexts, *cleans[k])
		}
	}
	if strings.Join(shownTexts, "\n") != annCleanOf(current) {
		return SpecChangeMarkedText{}, false
	}
	target := chgLineUnits(clean, nil)
	var a, b []annTok
	for _, t := range shownTexts {
		a = append(a, annTok{text: t})
	}
	for _, t := range target {
		b = append(b, annTok{text: t})
	}
	ops := annDiff(a, b)
	var segments []chgSegment
	next, s, t := 0, 0, 0
	for _, op := range ops {
		if op.kind == 2 {
			segments = chgPutSegment(segments, nil, []string{target[t]}, false)
			t++
			continue
		}
		k := shown[s]
		s++
		var gone []int
		for q := next; q < k; q++ {
			gone = append(gone, q)
		}
		next = k + 1
		if op.kind == 0 {
			if len(gone) > 0 {
				segments = chgPutSegment(segments, gone, nil, chgLastKept(segments))
			}
			segments = chgPutSegment(segments, []int{k}, nil, true)
			t++
		} else {
			segments = chgPutSegment(segments, append(gone, k), nil, false)
		}
	}
	if next < len(units) {
		var rest []int
		for q := next; q < len(units); q++ {
			rest = append(rest, q)
		}
		segments = chgPutSegment(segments, rest, nil, chgLastKept(segments))
	}
	anyMarked := false
	for _, g := range segments {
		anyMarked = anyMarked || !g.keep
	}
	if !anyMarked {
		return SpecChangeMarkedText{}, false
	}
	var out []string
	exact := true
	for _, g := range segments {
		var rawLines []string
		for _, k := range g.raw {
			rawLines = append(rawLines, units[k])
		}
		run := strings.Join(rawLines, "\n")
		if g.keep {
			out = append(out, run)
			continue
		}
		r := chgMarkHolding(run, strings.Join(g.neu, "\n"), changeItems, author, changedAt)
		if r.Refused() {
			return SpecChangeMarkedText{Text: current, Exact: r.Exact, RefusedMark: r.RefusedMark}, true
		}
		exact = exact && r.Exact
		if r.Text == "" && len(g.neu) == 0 {
			continue
		}
		out = append(out, r.Text)
	}
	text := strings.Join(out, "\n")
	if annCleanOf(text) != clean || ApplyInlineMarksText(text, false) != ApplyInlineMarksText(current, false) {
		return SpecChangeMarkedText{}, false
	}
	return SpecChangeMarkedText{Text: text, Exact: exact, Changed: text != current}, true
}

// chgHoldToken is the placeholder a held release change mark i stands for:
// private-use characters (U+E000, the number, U+E001).
func chgHoldToken(i int) string {
	return "" + strconv.Itoa(i) + ""
}

type chgHeldMarks struct {
	current, clean string
	markups        []string
}

// chgWithHolds is current with the marks ks of c standing for their
// placeholders.
func chgWithHolds(current string, c *annParsed, ks []int) string {
	out := current
	for i := len(ks) - 1; i >= 0; i-- {
		m := c.marks[ks[i]]
		out = out[:m.start] + chgHoldToken(i) + out[m.end:]
	}
	return out
}

// chgCharsOf are the characters of s (UTF-8), each as its bytes.
func chgCharsOf(s string) []string {
	var out []string
	for i := 0; i < len(s); {
		_, n := utf8.DecodeRuneInString(s[i:])
		out = append(out, s[i:i+n])
		i += n
	}
	return out
}

// chgKeptCharacters is, for each byte of a, its index in b when the
// character diff keeps it, else -1 (the shared start and end matched first).
func chgKeptCharacters(a, b string) []int {
	out := make([]int, len(a))
	for i := range out {
		out[i] = -1
	}
	ca, cb := chgCharsOf(a), chgCharsOf(b)
	oa := make([]int, len(ca))
	for i, off := 0, 0; i < len(ca); i++ {
		oa[i] = off
		off += len(ca[i])
	}
	ob := make([]int, len(cb))
	for i, off := 0, 0; i < len(cb); i++ {
		ob[i] = off
		off += len(cb[i])
	}
	keep := func(i, j int) {
		for q := 0; q < len(ca[i]); q++ {
			out[oa[i]+q] = ob[j] + q
		}
	}
	head := 0
	for head < len(ca) && head < len(cb) && ca[head] == cb[head] {
		keep(head, head)
		head++
	}
	tail := 0
	for tail < len(ca)-head && tail < len(cb)-head && ca[len(ca)-1-tail] == cb[len(cb)-1-tail] {
		keep(len(ca)-1-tail, len(cb)-1-tail)
		tail++
	}
	var ta, tb []annTok
	for q := head; q < len(ca)-tail; q++ {
		ta = append(ta, annTok{text: ca[q]})
	}
	for q := head; q < len(cb)-tail; q++ {
		tb = append(tb, annTok{text: cb[q]})
	}
	i, j := head, head
	for _, op := range annDiff(ta, tb) {
		switch op.kind {
		case 0:
			keep(i, j)
			i++
			j++
		case 1:
			i++
		default:
			j++
		}
	}
	return out
}

// chgHeldReleaseMarks is current and clean with the release change marks the
// edit leaves alone replaced by their placeholders, and those marks as
// written, in order; ok false when there is none. A mark carrying a change
// comment is not held.
func chgHeldReleaseMarks(current, clean string) (chgHeldMarks, bool) {
	c := annParse(current)
	if strings.Contains(current, "") || strings.Contains(clean, "") {
		return chgHeldMarks{}, false
	}
	var candidates []int
	for k, m := range c.marks {
		if !m.release {
			continue
		}
		commented := false
		for _, x := range c.marks {
			if x.quote != nil && x.changeIndex == k {
				commented = true
				break
			}
		}
		if !commented {
			candidates = append(candidates, k)
		}
	}
	if len(candidates) == 0 {
		return chgHeldMarks{}, false
	}
	release := annCleanOf(current)
	spans := make([]*chgRange, len(candidates))
	for i, k := range candidates {
		one := annCleanOf(chgWithHolds(current, c, []int{k}))
		p := chgHoldToken(0)
		at := strings.Index(one, p)
		if at < 0 {
			continue
		}
		before, after := one[:at], one[at+len(p):]
		if len(before)+len(after) <= len(release) && strings.HasPrefix(release, before) &&
			strings.HasSuffix(release, after) {
			spans[i] = &chgRange{len(before), len(release) - len(after)}
		}
	}
	at := chgKeptCharacters(release, clean)
	var kept []int
	var cleanSpans []chgRange
	for i, k := range candidates {
		if spans[i] == nil {
			continue
		}
		from, to := spans[i].from, spans[i].to
		if from == to {
			continue
		}
		first := at[from]
		whole := first >= 0
		for q := from; whole && q < to; q++ {
			whole = at[q] == first+(q-from)
		}
		if !whole {
			continue
		}
		kept = append(kept, k)
		cleanSpans = append(cleanSpans, chgRange{first, first + (to - from)})
	}
	if len(kept) == 0 {
		return chgHeldMarks{}, false
	}
	cln := clean
	for i := len(kept) - 1; i >= 0; i-- {
		sp := cleanSpans[i]
		cln = cln[:sp.from] + chgHoldToken(i) + cln[sp.to:]
	}
	var markups []string
	for _, k := range kept {
		markups = append(markups, current[c.marks[k].start:c.marks[k].end])
	}
	return chgHeldMarks{chgWithHolds(current, c, kept), cln, markups}, true
}

// chgTravels reports whether the comment mark m is a change comment attached
// to a release change mark.
func chgTravels(c *annParsed, m *annMark) bool {
	return m.quote != nil && m.changeIndex >= 0 && c.marks[m.changeIndex].release
}

// chgMarkValue is ChangeMarkText for the whole value (its steps 2–4), clean
// the writer's text read clean.
func chgMarkValue(current, clean string, changeItems []string, author, changedAt string) SpecChangeMarkedText {
	c := annParse(current)
	var reviewMarks []*annMark
	for _, m := range c.marks {
		if !m.release && !chgTravels(c, m) {
			reviewMarks = append(reviewMarks, m)
		}
	}
	withProposals := current
	for k := len(c.marks) - 1; k >= 0; k-- {
		m := c.marks[k]
		if m.release {
			reject := false
			withProposals = annReplaceMark(withProposals, m, annMarkReplacement(m, false), &reject)
		} else if chgTravels(c, m) {
			withProposals = annReplaceMark(withProposals, m, "", nil)
		}
	}
	original := ApplyInlineMarksText(withProposals, false)
	marked := MarkChangeText(original, clean)
	var released []*annMark
	oldRanges := chgRejectedRanges(current, c.marks)
	var releasedRanges []chgRange
	for k, m := range c.marks {
		if m.release {
			released = append(released, m)
			releasedRanges = append(releasedRanges, oldRanges[k])
		}
	}
	newMarks := annParse(marked.Text).marks
	newRanges := chgRejectedRanges(marked.Text, newMarks)
	used := make([]bool, len(released))
	wentTo := make([]int, len(released))
	for i := range wentTo {
		wentTo[i] = -1
	}
	var authors []string
	if author != "" {
		authors = []string{author}
	}
	fresh := formatAttributionToken(authors, nil, changedAt)
	type insert struct {
		at, order int
		text      string
	}
	var all []insert
	for j, m := range newMarks {
		if !annIsChangeMark(m.kind) {
			continue
		}
		token, found := "", false
		for i, r := range released {
			if used[i] || r.kind != m.kind || releasedRanges[i].from != newRanges[j].from ||
				annMarkReplacement(r, false) != annMarkReplacement(m, false) ||
				annMarkReplacement(r, true) != annMarkReplacement(m, true) {
				continue
			}
			used[i] = true
			wentTo[i] = j
			token, found = current[r.bodyEnd:r.end], true
			break
		}
		if !found {
			var items []string
			seen := map[string]bool{}
			for i, r := range released {
				if !chgRangesOverlap(releasedRanges[i], newRanges[j]) {
					continue
				}
				if wentTo[i] < 0 {
					wentTo[i] = j
				}
				for _, item := range r.changeItems {
					if !seen[item] {
						seen[item] = true
						items = append(items, item)
					}
				}
			}
			for _, item := range changeItems {
				if !seen[item] {
					seen[item] = true
					items = append(items, item)
				}
			}
			token = fresh + FormatChangeToken(items)
		}
		all = append(all, insert{m.bodyEnd, 0, token})
	}
	order := 1
	for _, m := range c.marks {
		if !chgTravels(c, m) {
			continue
		}
		target := c.marks[m.changeIndex]
		i := 0
		for i < len(released) && released[i] != target {
			i++
		}
		markup := current[m.start:m.end]
		var at int
		if j := wentTo[i]; j >= 0 {
			at = newMarks[j].bodyEnd
		} else {
			at = chgAnchorPlace(marked.Text, newMarks, releasedRanges[i].to)
		}
		all = append(all, insert{at, order, markup})
		order++
	}
	sort.SliceStable(all, func(x, y int) bool {
		if all[x].at != all[y].at {
			return all[x].at < all[y].at
		}
		return all[x].order < all[y].order
	})
	out := marked.Text
	for k := len(all) - 1; k >= 0; k-- {
		out = out[:all[k].at] + all[k].text + out[all[k].at:]
	}
	if len(reviewMarks) > 0 {
		kept, ok := transplantEdits(original, out, withProposals)
		if !ok {
			for _, r := range reviewMarks {
				rs := r.start
				alone := annDecideWhere(current, func(m *annMark) int {
					if m.release {
						return 0
					}
					if m.start == rs {
						return -1
					}
					return 0
				})
				if _, ok := transplantEdits(original, out, alone); !ok {
					refused := current[r.start:r.end]
					return SpecChangeMarkedText{Text: current, Exact: marked.Exact, RefusedMark: &refused}
				}
			}
			r0 := reviewMarks[0]
			refused := current[r0.start:r0.end]
			return SpecChangeMarkedText{Text: current, Exact: marked.Exact, RefusedMark: &refused}
		}
		out = kept
	}
	return SpecChangeMarkedText{Text: out, Exact: marked.Exact, Changed: out != current}
}

// chgMarkHolding is chgMarkValue with the release change marks the edit
// leaves alone held as they are written.
func chgMarkHolding(current, clean string, changeItems []string, author, changedAt string) SpecChangeMarkedText {
	if held, ok := chgHeldReleaseMarks(current, clean); ok {
		r := chgMarkValue(held.current, held.clean, changeItems, author, changedAt)
		if !r.Refused() {
			text := r.Text
			whole := true
			for i, markup := range held.markups {
				p := chgHoldToken(i)
				if strings.Count(text, p) != 1 {
					whole = false
					break
				}
				at := strings.Index(text, p)
				text = text[:at] + markup + text[at+len(p):]
			}
			if whole {
				marks := annParse(text).marks
				all := true
				for _, u := range held.markups {
					found := false
					for _, m := range marks {
						if text[m.start:m.end] == u {
							found = true
							break
						}
					}
					all = all && found
				}
				if all && annCleanOf(text) == clean &&
					ApplyInlineMarksText(text, false) == ApplyInlineMarksText(current, false) {
					return SpecChangeMarkedText{Text: text, Exact: r.Exact, Changed: text != current}
				}
			}
		}
	}
	return chgMarkValue(current, clean, changeItems, author, changedAt)
}
