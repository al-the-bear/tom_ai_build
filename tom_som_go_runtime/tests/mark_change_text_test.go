package tests

// MarkChangeText against a value that is white space alone (SOM §11.9.3),
// before leading punctuation, and for a stretch inside a line — a port of the
// Dart runtime's mark_change_text_test.dart.
//
// A line holding nothing but a mark is a whole line: rejecting an insertion
// there (or accepting a deletion) removes the line, spaces and all, so the
// white-space side comes back empty. Such a change is still one mark, its
// white space outside it, and it counts as exact: a value of white space
// alone reads as empty.

import (
	"regexp"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// mctBlankOr reads white space alone as empty, any other value as written.
func mctBlankOr(v string) string {
	if strings.TrimSpace(v) == "" {
		return ""
	}
	return v
}

func mctShow(v string) string {
	return "'" + strings.ReplaceAll(strings.ReplaceAll(v, "\t", `\t`), "\n", `\n`) + "'"
}

func TestMarkChangeTextAgainstWhiteSpaceAlone(t *testing.T) {
	cases := [][3]string{
		{" ", " each", " {++ each ++}"},
		{" ", " eachone ", " {++ eachone ++} "},
		{" each ", " ", " {-- each --} "},
		{"\t", "\tb", "\t{++ b ++}"},
		{"", " each", " {++ each ++}"},
	}
	for _, c := range cases {
		oldValue, newValue, marked := c[0], c[1], c[2]
		what := mctShow(oldValue) + " -> " + mctShow(newValue)
		r := som.MarkChangeText(oldValue, newValue)
		if r.Text != marked || !r.Exact {
			t.Errorf("%s: got %s exact %v, want %s", what, mctShow(r.Text), r.Exact, mctShow(marked))
		}
		if got := mctBlankOr(som.ApplyInlineMarksText(r.Text, true)); got != mctBlankOr(newValue) {
			t.Errorf("%s: accepted %s", what, mctShow(got))
		}
		if got := mctBlankOr(som.ApplyInlineMarksText(r.Text, false)); got != mctBlankOr(oldValue) {
			t.Errorf("%s: rejected %s", what, mctShow(got))
		}
	}

	// A change inside a line keeps its exact round trip.
	r := som.MarkChangeText("a ", "a b ")
	if r.Text != "a {++ b ++} " || !r.Exact ||
		som.ApplyInlineMarksText(r.Text, true) != "a b " ||
		som.ApplyInlineMarksText(r.Text, false) != "a " {
		t.Errorf("a change inside a line: got %s exact %v", mctShow(r.Text), r.Exact)
	}
}

// An old text that starts with punctuation, words inserted in front of it:
// marking whole words cannot round-trip (` only.` against `.`), so the
// punctuation is split off and only the inserted words are marked. A line
// break in neither text is never written.
func TestMarkChangeTextBeforeLeadingPunctuation(t *testing.T) {
	cases := [][3]string{
		{". Next", " only. Next", " {++ only ++}. Next"},
		{".\nA line.", " only.\nA line.", " {++ only ++}.\nA line."},
		// Whole words round-trip here, so they stay the mark.
		{"x. Next", "x only. Next", "{~~ x. ~> x only. ~~} Next"},
	}
	for _, c := range cases {
		oldValue, newValue, marked := c[0], c[1], c[2]
		r := som.MarkChangeText(oldValue, newValue)
		if r.Text != marked || !r.Exact ||
			som.ApplyInlineMarksText(r.Text, true) != newValue ||
			som.ApplyInlineMarksText(r.Text, false) != oldValue {
			t.Errorf("%s -> %s: got %s exact %v, want %s",
				mctShow(oldValue), mctShow(newValue), mctShow(r.Text), r.Exact, mctShow(marked))
		}
	}

	// Closing punctuation as the tidy rules know it (`.,;:!?)]`): a space
	// before it goes when the mark in front is rejected.
	leads := []string{".", ",", ";", ":", "!", "?", ")", "]", `."`, ".)"}
	inserted := []string{" only", " and more", "x", " (see)", " — so"}
	tails := []string{"", " Next", " Next.", "\nA line.", " a b c."}
	count := 0
	for _, lead := range leads {
		for _, ins := range inserted {
			for _, tail := range tails {
				oldValue := lead + tail
				for _, newValue := range []string{ins + lead + tail, lead + ins + tail} {
					r := som.MarkChangeText(oldValue, newValue)
					what := mctShow(oldValue) + " -> " + mctShow(newValue) + ": " + mctShow(r.Text)
					if !r.Exact ||
						som.ApplyInlineMarksText(r.Text, true) != newValue ||
						som.ApplyInlineMarksText(r.Text, false) != oldValue ||
						strings.Count(r.Text, "\n") != strings.Count(newValue, "\n") {
						t.Errorf("%s", what)
					}
					count++
				}
			}
		}
	}
	if count != 500 {
		t.Errorf("count %d, want 500", count)
	}
}

// A stretch of a line, the line's text around it given: its marks are
// checked in the line, and it is never marked with whole-line marks (track
// changes mark the reviewer's stretch after another author's mark).
const mctAlice = "{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}"

func TestMarkChangeTextInLineAfterAnotherAuthorsMark(t *testing.T) {
	r := som.MarkChangeTextInLine("…", " only…", "Shown "+mctAlice, "")
	if !r.Exact || strings.Contains(r.Text, "\n") {
		t.Fatalf("got %s exact %v", mctShow(r.Text), r.Exact)
	}
	line := "Shown " + mctAlice + r.Text
	if got := som.ApplyInlineMarksText(line, true); got != "Shown on kiosks only…" {
		t.Errorf("accepted %s", mctShow(got))
	}
	if got := som.ApplyInlineMarksText(line, false); got != "Shown …" {
		t.Errorf("rejected %s", mctShow(got))
	}
}

func TestMarkChangeTextInLineWholeValueKeepsWholeLineMarks(t *testing.T) {
	if got := som.MarkChangeText("…", " only…").Text; got != "{-- … --}\n {++ only… ++}" {
		t.Errorf("got %s", mctShow(got))
	}
	if got := som.MarkChangeTextInLine("…", " only…", "", "").Text; got != "{-- … --}\n {++ only… ++}" {
		t.Errorf("in line, nothing around it: got %s", mctShow(got))
	}
}

var (
	mctSpaceBeforeClosing = regexp.MustCompile(` [.,;:!?)\]]`)
	mctGlued              = regexp.MustCompile(`(only|more)[A-Za-z"]|[A-Za-z"](only|and)`)
)

// Lines as an edit leaves them: single spaces, none at a line's ends or
// before closing punctuation, words not glued together. A stretch at the
// start of a line (nothing before it) that gains white space in front is
// left out: no mark inside a line can hold white space a line starts with.
func TestMarkChangeTextInLineEveryStretchRoundTrips(t *testing.T) {
	befores := []string{"X ", "X", "Shown " + mctAlice, "A {-- gone --} b ", ""}
	afters := []string{"", " next.", ".", " {++ more ++} end"}
	olds := []string{"…", "foo bar", "— so", `"quoted"`, ". Next", "x", ""}
	odd := func(l string) bool {
		return strings.Contains(l, "  ") || l != strings.TrimSpace(l) ||
			mctSpaceBeforeClosing.MatchString(l) || mctGlued.MatchString(l)
	}
	count := 0
	for _, before := range befores {
		for _, after := range afters {
			if before == "" && after == "" {
				continue // a whole line
			}
			for _, oldValue := range olds {
				var news []string
				seen := map[string]bool{}
				for _, v := range []string{
					" only" + oldValue,
					"only " + oldValue,
					oldValue + " only",
					oldValue + " and more",
					"only",
					" and more" + oldValue,
				} {
					if !seen[v] {
						seen[v] = true
						news = append(news, v)
					}
				}
				for _, newValue := range news {
					if newValue == oldValue {
						continue
					}
					if before == "" && strings.HasPrefix(newValue, " ") {
						continue
					}
					oldLine := before + oldValue + after
					newLine := before + newValue + after
					plainOld := som.ApplyInlineMarksText(oldLine, false)
					plainNew := som.ApplyInlineMarksText(newLine, true)
					if odd(oldLine) || odd(newLine) || odd(plainOld) || odd(plainNew) {
						continue
					}
					r := som.MarkChangeTextInLine(oldValue, newValue, before, after)
					what := mctShow(before) + " + " + mctShow(oldValue) + " -> " +
						mctShow(newValue) + " + " + mctShow(after) + ": " + mctShow(r.Text)
					line := before + r.Text + after
					if !r.Exact || strings.Contains(r.Text, "\n") ||
						som.ApplyInlineMarksText(line, true) != plainNew ||
						som.ApplyInlineMarksText(line, false) != plainOld {
						t.Errorf("%s", what)
					}
					count++
				}
			}
		}
	}
	if count != 438 {
		t.Errorf("count %d, want 438", count)
	}
}
