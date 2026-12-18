//! `mark_change_text` against a value that is white space alone (SOM
//! §11.9.3), before leading punctuation, and for a stretch inside a line — a
//! port of the Dart runtime's `mark_change_text_test.dart`.
//!
//! A line holding nothing but a mark is a whole line: rejecting an insertion
//! there (or accepting a deletion) removes the line, spaces and all, so the
//! white-space side comes back empty. Such a change is still one mark, its
//! white space outside it, and it counts as exact: a value of white space
//! alone reads as empty.

use tom_som_rust_runtime::{apply_inline_marks_text, mark_change_text, mark_change_text_in_line};

/// White space alone reads as empty; any other value as written.
fn blank_or(v: &str) -> &str {
    if v.trim().is_empty() {
        ""
    } else {
        v
    }
}

fn show(v: &str) -> String {
    format!("'{}'", v.replace('\t', "\\t").replace('\n', "\\n"))
}

#[test]
fn against_a_value_of_white_space_alone() {
    let cases = [
        (" ", " each", " {++ each ++}"),
        (" ", " eachone ", " {++ eachone ++} "),
        (" each ", " ", " {-- each --} "),
        ("\t", "\tb", "\t{++ b ++}"),
        ("", " each", " {++ each ++}"),
    ];
    for (old_value, new_value, marked) in cases {
        let what = format!("{} -> {}", show(old_value), show(new_value));
        let r = mark_change_text(old_value, new_value);
        assert_eq!(r.text, marked, "{}", what);
        assert!(r.exact, "{}", what);
        let accepted = apply_inline_marks_text(&r.text, true);
        let rejected = apply_inline_marks_text(&r.text, false);
        assert_eq!(blank_or(&accepted), blank_or(new_value), "{}", what);
        assert_eq!(blank_or(&rejected), blank_or(old_value), "{}", what);
    }
}

#[test]
fn a_change_inside_a_line_keeps_its_exact_round_trip() {
    let r = mark_change_text("a ", "a b ");
    assert_eq!(r.text, "a {++ b ++} ");
    assert!(r.exact);
    assert_eq!(apply_inline_marks_text(&r.text, true), "a b ");
    assert_eq!(apply_inline_marks_text(&r.text, false), "a ");
}

/// An old text that starts with punctuation, words inserted in front of it:
/// marking whole words cannot round-trip (` only.` against `.`), so the
/// punctuation is split off and only the inserted words are marked. A line
/// break in neither text is never written.
#[test]
fn before_leading_punctuation() {
    let cases = [
        (". Next", " only. Next", " {++ only ++}. Next"),
        (".\nA line.", " only.\nA line.", " {++ only ++}.\nA line."),
        // Whole words round-trip here, so they stay the mark.
        ("x. Next", "x only. Next", "{~~ x. ~> x only. ~~} Next"),
    ];
    for (old_value, new_value, marked) in cases {
        let r = mark_change_text(old_value, new_value);
        assert_eq!(r.text, marked);
        assert!(r.exact);
        assert_eq!(apply_inline_marks_text(&r.text, true), new_value);
        assert_eq!(apply_inline_marks_text(&r.text, false), old_value);
    }
}

/// Closing punctuation as the tidy rules know it (`.,;:!?)]`): a space before
/// it goes when the mark in front is rejected.
#[test]
fn every_punctuation_led_change_round_trips_and_adds_no_line() {
    let leads = [".", ",", ";", ":", "!", "?", ")", "]", ".\"", ".)"];
    let inserted = [" only", " and more", "x", " (see)", " — so"];
    let tails = ["", " Next", " Next.", "\nA line.", " a b c."];
    let mut count = 0;
    for lead in leads {
        for ins in inserted {
            for tail in tails {
                let old_value = format!("{}{}", lead, tail);
                for new_value in [
                    format!("{}{}{}", ins, lead, tail),
                    format!("{}{}{}", lead, ins, tail),
                ] {
                    let r = mark_change_text(&old_value, &new_value);
                    let what = format!("{} -> {}", show(&old_value), show(&new_value));
                    assert!(r.exact, "{}", what);
                    assert_eq!(
                        apply_inline_marks_text(&r.text, true),
                        new_value,
                        "{}",
                        what
                    );
                    assert_eq!(
                        apply_inline_marks_text(&r.text, false),
                        old_value,
                        "{}",
                        what
                    );
                    assert_eq!(
                        r.text.matches('\n').count(),
                        new_value.matches('\n').count(),
                        "{} wrote {}",
                        what,
                        show(&r.text)
                    );
                    count += 1;
                }
            }
        }
    }
    assert_eq!(count, 500);
}

// A stretch of a line, the line's text around it given: its marks are checked
// in the line, and it is never marked with whole-line marks (track changes
// mark the reviewer's stretch after another author's mark).
const ALICE: &str = "{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}";

#[test]
fn stretch_words_typed_after_another_authors_mark_before_an_ellipsis() {
    let before = format!("Shown {}", ALICE);
    let r = mark_change_text_in_line("…", " only…", &before, "");
    assert!(r.exact);
    assert!(!r.text.contains('\n'));
    let line = format!("{}{}", before, r.text);
    assert_eq!(
        apply_inline_marks_text(&line, true),
        "Shown on kiosks only…"
    );
    assert_eq!(apply_inline_marks_text(&line, false), "Shown …");
}

#[test]
fn stretch_a_whole_value_keeps_its_whole_line_marks() {
    assert_eq!(
        mark_change_text("…", " only…").text,
        "{-- … --}\n {++ only… ++}"
    );
    assert_eq!(
        mark_change_text_in_line("…", " only…", "", "").text,
        "{-- … --}\n {++ only… ++}"
    );
}

/// ` [.,;:!?)\]]` — a space before closing punctuation.
fn space_before_closing(l: &str) -> bool {
    let b = l.as_bytes();
    b.windows(2)
        .any(|w| w[0] == b' ' && b".,;:!?)]".contains(&w[1]))
}

/// `(only|more)[A-Za-z"]|[A-Za-z"](only|and)` — words glued together.
fn glued(l: &str) -> bool {
    let word = |c: u8| c.is_ascii_alphabetic() || c == b'"';
    let b = l.as_bytes();
    for w in ["only", "more"] {
        for (i, _) in l.match_indices(w) {
            if b.get(i + w.len()).is_some_and(|&c| word(c)) {
                return true;
            }
        }
    }
    for w in ["only", "and"] {
        for (i, _) in l.match_indices(w) {
            if i > 0 && word(b[i - 1]) {
                return true;
            }
        }
    }
    false
}

/// Lines as an edit leaves them: single spaces, none at a line's ends or
/// before closing punctuation, words not glued together. A stretch at the
/// start of a line (nothing before it) that gains white space in front is
/// left out: no mark inside a line can hold white space a line starts with.
#[test]
fn stretch_every_embedded_stretch_round_trips_in_its_line_and_adds_no_line() {
    let shown = format!("Shown {}", ALICE);
    let befores = ["X ", "X", shown.as_str(), "A {-- gone --} b ", ""];
    let afters = ["", " next.", ".", " {++ more ++} end"];
    let olds = ["…", "foo bar", "— so", "\"quoted\"", ". Next", "x", ""];
    let odd = |l: &str| l.contains("  ") || l != l.trim() || space_before_closing(l) || glued(l);
    let mut count = 0;
    for before in befores {
        for after in afters {
            if before.is_empty() && after.is_empty() {
                continue; // a whole line
            }
            for old_value in olds {
                let mut news: Vec<String> = Vec::new();
                for v in [
                    format!(" only{}", old_value),
                    format!("only {}", old_value),
                    format!("{} only", old_value),
                    format!("{} and more", old_value),
                    "only".to_string(),
                    format!(" and more{}", old_value),
                ] {
                    if !news.contains(&v) {
                        news.push(v);
                    }
                }
                for new_value in &news {
                    if new_value == old_value {
                        continue;
                    }
                    if before.is_empty() && new_value.starts_with(' ') {
                        continue;
                    }
                    let old_line = format!("{}{}{}", before, old_value, after);
                    let new_line = format!("{}{}{}", before, new_value, after);
                    let plain_old = apply_inline_marks_text(&old_line, false);
                    let plain_new = apply_inline_marks_text(&new_line, true);
                    if [&old_line, &new_line, &plain_old, &plain_new]
                        .iter()
                        .any(|l| odd(l))
                    {
                        continue;
                    }
                    let r = mark_change_text_in_line(old_value, new_value, before, after);
                    let what = format!(
                        "{} + {} -> {} + {}: {}",
                        show(before),
                        show(old_value),
                        show(new_value),
                        show(after),
                        show(&r.text)
                    );
                    assert!(r.exact, "{}", what);
                    assert!(!r.text.contains('\n'), "{}", what);
                    let line = format!("{}{}{}", before, r.text, after);
                    assert_eq!(apply_inline_marks_text(&line, true), plain_new, "{}", what);
                    assert_eq!(apply_inline_marks_text(&line, false), plain_old, "{}", what);
                    count += 1;
                }
            }
        }
    }
    assert_eq!(count, 438);
}
