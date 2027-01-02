//! `spec_change_text` — release change marks written into a value (SOM
//! §11.9.3, *Release change marks*): [`change_mark_text`], the text-level step
//! of the write path of a release in work
//! ([`SpecChangeWriter`](crate::SpecChangeWriter)). A port of the Dart
//! reference `changeMarkText` (spec_review_annotations.dart) by way of the Go
//! and C++ runtimes. A child module of `spec_review_annotations`: it reads the
//! parsed marks of a value the way the review operations do.

use super::*;

/// A value written as release change marks ([`change_mark_text`], SOM
/// §11.9.3).
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct SpecChangeMarkedText {
    /// The value as written (the current value when nothing changed or the
    /// write was refused).
    pub text: String,
    /// Whether accepting the marks gives exactly the new text and rejecting
    /// them the round original.
    pub exact: bool,
    /// Whether the value changed.
    pub changed: bool,
    /// The markup of the reviewer's proposal the write would have touched,
    /// when it was refused; `None` otherwise.
    pub refused_mark: Option<String>,
}

impl SpecChangeMarkedText {
    /// Whether the write was refused.
    pub fn refused(&self) -> bool {
        self.refused_mark.is_some()
    }

    /// The canonical JSON form: `{text, exact, changed, refusedMark}`.
    pub fn to_json(&self) -> Json {
        json_obj(vec![
            ("text", json_str(&self.text)),
            ("exact", Json::Bool(self.exact)),
            ("changed", Json::Bool(self.changed)),
            ("refusedMark", json_opt(&self.refused_mark)),
        ])
    }

    fn same(text: &str) -> SpecChangeMarkedText {
        SpecChangeMarkedText {
            text: text.to_string(),
            exact: true,
            changed: false,
            refused_mark: None,
        }
    }
}

/// Writes `text` into the value `current` of a release in work as release
/// change marks (SOM §11.9.3, *Release change marks*), the write path every
/// writer of a release goes through
/// ([`SpecChangeWriter`](crate::SpecChangeWriter)): marked against the round
/// original, every new mark with an attribution token for `author` and
/// `changed_at` (`""` for none) and a change-item token naming the items of
/// the release change marks it overlaps, then `change_items`; review marks
/// stay separate marks where they are (an edit touching one is refused,
/// naming it); lines and release change marks the write leaves alone are kept
/// as written. With `canonical` (a Markdown value) a text that differs from
/// the release's only in canonical form is no change.
pub fn change_mark_text(
    current: &str,
    text: &str,
    change_items: &[String],
    author: &str,
    changed_at: &str,
    canonical: bool,
) -> SpecChangeMarkedText {
    if text == current {
        return SpecChangeMarkedText::same(current);
    }
    if canonical {
        let clean = spec_normalize_value_markdown(&clean_of(text));
        if clean == spec_normalize_value_markdown(&clean_of(current)) {
            return SpecChangeMarkedText::same(current);
        }
    }
    let clean = clean_of(text);
    if clean == clean_of(current) {
        return SpecChangeMarkedText::same(current);
    }
    if let Some(by_line) = mark_by_line(current, &clean, change_items, author, changed_at) {
        return by_line;
    }
    mark_holding(current, &clean, change_items, author, changed_at)
}

/// A range of [`rejected_ranges`].
#[derive(Debug, Clone, Copy)]
struct Range {
    from: usize,
    to: usize,
}

/// The range each mark covers in the value with every mark rejected, counted
/// in non-whitespace characters: its start, and its end (equal for an
/// insertion or a comment).
fn rejected_ranges(value: &str, marks: &[Mark]) -> Vec<Range> {
    let mut out = Vec::with_capacity(marks.len());
    let mut n = 0;
    let mut pos = 0;
    for m in marks {
        n += non_space_count(&value[pos..m.start]);
        let ext = non_space_count(&mark_replacement(m, false));
        out.push(Range {
            from: n,
            to: n + ext,
        });
        n += ext;
        pos = m.end;
    }
    out
}

/// Whether two ranges overlap: they share a character, or one is empty and
/// lies within or at an edge of the other.
fn ranges_overlap(a: Range, b: Range) -> bool {
    if a.from == a.to {
        return b.from <= a.from && a.from <= b.to;
    }
    if b.from == b.to {
        return a.from <= b.from && b.from <= a.to;
    }
    a.from < b.to && b.from < a.to
}

/// Where `k` non-whitespace characters of `r` (with its marks `rm`) pass.
fn anchor_place(r: &str, rm: &[Mark], k: usize) -> usize {
    if k == 0 {
        return 0;
    }
    let b = r.as_bytes();
    let (mut n, mut i, mut mi) = (0, 0, 0);
    while i < b.len() {
        if mi < rm.len() && rm[mi].start == i {
            let m = &rm[mi];
            mi += 1;
            if m.kind != SpecMarkKind::Insertion {
                n += non_space_count(&m.text);
            }
            i = m.end;
            if n >= k {
                return i;
            }
            continue;
        }
        if !is_anchor_space(b[i]) {
            n += 1;
        }
        i += 1;
        if n >= k {
            return i;
        }
    }
    b.len()
}

/// The units [`change_mark_text`] keeps or marks again: the lines of
/// `value`, a line break inside one of `marks` (start, end) or inside a
/// fenced code block joining two lines into one unit.
fn line_units(value: &str, marks: &[Range]) -> Vec<String> {
    let lines = split_lines(value);
    let code = code_lines(&lines);
    let mut units: Vec<String> = Vec::new();
    let mut pos = 0;
    for (k, line) in lines.iter().enumerate() {
        let mut joins = false;
        if k > 0 {
            if code[k] && code[k - 1] {
                joins = true;
            } else {
                joins = marks.iter().any(|ab| ab.from + 1 < pos && pos - 1 < ab.to);
            }
        }
        if joins {
            let last = units.last_mut().expect("a unit before");
            last.push('\n');
            last.push_str(line);
        } else {
            units.push(line.clone());
        }
        pos += line.len() + 1;
    }
    units
}

/// One segment of [`mark_by_line`]: units of `current`, new lines, kept.
#[derive(Debug, Clone)]
struct Segment {
    raw: Vec<usize>,
    neu: Vec<String>,
    keep: bool,
}

fn put_segment(segments: &mut Vec<Segment>, raw: &[usize], neu: &[String], keep: bool) {
    if let Some(last) = segments.last_mut() {
        if !last.keep && !keep {
            last.raw.extend_from_slice(raw);
            last.neu.extend_from_slice(neu);
            return;
        }
    }
    segments.push(Segment {
        raw: raw.to_vec(),
        neu: neu.to_vec(),
        keep,
    });
}

fn last_kept(segments: &[Segment]) -> bool {
    segments.last().is_some_and(|s| s.keep)
}

fn mark_ranges(value: &str) -> Vec<Range> {
    parse(value)
        .marks
        .iter()
        .map(|m| Range {
            from: m.start,
            to: m.end,
        })
        .collect()
}

fn is_blank_text(s: &str) -> bool {
    s.chars().all(is_trim_space)
}

fn tok(text: &str) -> Tok {
    Tok {
        text: text.to_string(),
        space: false,
    }
}

/// [`change_mark_text`] line by line (its step 5): `None` when `current` is
/// one unit, or when its units marked one by one do not read back as `clean`
/// and the round original.
fn mark_by_line(
    current: &str,
    clean: &str,
    change_items: &[String],
    author: &str,
    changed_at: &str,
) -> Option<SpecChangeMarkedText> {
    let units = line_units(current, &mark_ranges(current));
    if units.len() < 2 {
        return None;
    }
    let cleans: Vec<Option<String>> = units
        .iter()
        .map(|u| {
            let c = clean_of(u);
            if c.is_empty() && !is_blank_text(u) {
                None
            } else {
                Some(c)
            }
        })
        .collect();
    let mut shown: Vec<usize> = Vec::new();
    let mut shown_texts: Vec<String> = Vec::new();
    for (k, c) in cleans.iter().enumerate() {
        if let Some(c) = c {
            shown.push(k);
            shown_texts.push(c.clone());
        }
    }
    if shown_texts.join("\n") != clean_of(current) {
        return None;
    }
    let target = line_units(clean, &[]);
    let a: Vec<Tok> = shown_texts.iter().map(|t| tok(t)).collect();
    let b: Vec<Tok> = target.iter().map(|t| tok(t)).collect();
    let ops = diff(&a, &b);
    let mut segments: Vec<Segment> = Vec::new();
    let (mut next, mut s, mut t) = (0usize, 0usize, 0usize);
    for (kind, _) in &ops {
        if *kind == 2 {
            put_segment(&mut segments, &[], &[target[t].clone()], false);
            t += 1;
            continue;
        }
        let k = shown[s];
        s += 1;
        let gone: Vec<usize> = (next..k).collect();
        next = k + 1;
        if *kind == 0 {
            if !gone.is_empty() {
                let keep = last_kept(&segments);
                put_segment(&mut segments, &gone, &[], keep);
            }
            put_segment(&mut segments, &[k], &[], true);
            t += 1;
        } else {
            let mut raw = gone;
            raw.push(k);
            put_segment(&mut segments, &raw, &[], false);
        }
    }
    if next < units.len() {
        let rest: Vec<usize> = (next..units.len()).collect();
        let keep = last_kept(&segments);
        put_segment(&mut segments, &rest, &[], keep);
    }
    if !segments.iter().any(|g| !g.keep) {
        return None;
    }
    let mut out: Vec<String> = Vec::new();
    let mut exact = true;
    for g in &segments {
        let run = g
            .raw
            .iter()
            .map(|&k| units[k].as_str())
            .collect::<Vec<_>>()
            .join("\n");
        if g.keep {
            out.push(run);
            continue;
        }
        let r = mark_holding(&run, &g.neu.join("\n"), change_items, author, changed_at);
        if r.refused() {
            return Some(SpecChangeMarkedText {
                text: current.to_string(),
                exact: r.exact,
                changed: false,
                refused_mark: r.refused_mark,
            });
        }
        exact = exact && r.exact;
        if r.text.is_empty() && g.neu.is_empty() {
            continue;
        }
        out.push(r.text);
    }
    let text = out.join("\n");
    if clean_of(&text) != clean
        || apply_inline_marks_text(&text, false) != apply_inline_marks_text(current, false)
    {
        return None;
    }
    let changed = text != current;
    Some(SpecChangeMarkedText {
        text,
        exact,
        changed,
        refused_mark: None,
    })
}

/// The placeholder a held release change mark `i` stands for: private-use
/// characters (U+E000, the number, U+E001).
fn hold_token(i: usize) -> String {
    format!("\u{E000}{}\u{E001}", i)
}

struct HeldMarks {
    current: String,
    clean: String,
    markups: Vec<String>,
}

/// `current` with the marks `ks` of `c` standing for their placeholders.
fn with_holds(current: &str, c: &Parsed, ks: &[usize]) -> String {
    let mut out = current.to_string();
    for (i, &k) in ks.iter().enumerate().rev() {
        let m = &c.marks[k];
        out = format!("{}{}{}", &out[..m.start], hold_token(i), &out[m.end..]);
    }
    out
}

/// The characters of `s` (UTF-8), each as its bytes.
fn chars_of(s: &str) -> Vec<&str> {
    let mut out = Vec::new();
    let mut i = 0;
    for c in s.chars() {
        let n = c.len_utf8();
        out.push(&s[i..i + n]);
        i += n;
    }
    out
}

/// For each byte of `a`, its index in `b` when the character diff keeps it,
/// else `None` (the shared start and end matched first).
fn kept_characters(a: &str, b: &str) -> Vec<Option<usize>> {
    let mut out = vec![None; a.len()];
    let ca = chars_of(a);
    let cb = chars_of(b);
    let mut oa = Vec::with_capacity(ca.len());
    let mut off = 0;
    for c in &ca {
        oa.push(off);
        off += c.len();
    }
    let mut ob = Vec::with_capacity(cb.len());
    off = 0;
    for c in &cb {
        ob.push(off);
        off += c.len();
    }
    let mut keep = |i: usize, j: usize| {
        for q in 0..ca[i].len() {
            out[oa[i] + q] = Some(ob[j] + q);
        }
    };
    let mut head = 0;
    while head < ca.len() && head < cb.len() && ca[head] == cb[head] {
        keep(head, head);
        head += 1;
    }
    let mut tail = 0;
    while tail < ca.len() - head
        && tail < cb.len() - head
        && ca[ca.len() - 1 - tail] == cb[cb.len() - 1 - tail]
    {
        keep(ca.len() - 1 - tail, cb.len() - 1 - tail);
        tail += 1;
    }
    let ta: Vec<Tok> = ca[head..ca.len() - tail].iter().map(|c| tok(c)).collect();
    let tb: Vec<Tok> = cb[head..cb.len() - tail].iter().map(|c| tok(c)).collect();
    let (mut i, mut j) = (head, head);
    for (kind, _) in diff(&ta, &tb) {
        match kind {
            0 => {
                keep(i, j);
                i += 1;
                j += 1;
            }
            1 => i += 1,
            _ => j += 1,
        }
    }
    out
}

/// `current` and `clean` with the release change marks the edit leaves alone
/// replaced by their placeholders, and those marks as written, in order;
/// `None` when there is none. A mark carrying a change comment is not held.
fn held_release_marks(current: &str, clean: &str) -> Option<HeldMarks> {
    let c = parse(current);
    if current.contains('\u{E000}') || clean.contains('\u{E000}') {
        return None;
    }
    let candidates: Vec<usize> = c
        .marks
        .iter()
        .enumerate()
        .filter(|(k, m)| {
            m.release
                && !c
                    .marks
                    .iter()
                    .any(|x| x.quote.is_some() && x.change_index == Some(*k))
        })
        .map(|(k, _)| k)
        .collect();
    if candidates.is_empty() {
        return None;
    }
    let release = clean_of(current);
    let mut spans: Vec<Option<Range>> = vec![None; candidates.len()];
    for (i, &k) in candidates.iter().enumerate() {
        let one = clean_of(&with_holds(current, &c, &[k]));
        let p = hold_token(0);
        let Some(at) = one.find(&p) else { continue };
        let (before, after) = (&one[..at], &one[at + p.len()..]);
        if before.len() + after.len() <= release.len()
            && release.starts_with(before)
            && release.ends_with(after)
        {
            spans[i] = Some(Range {
                from: before.len(),
                to: release.len() - after.len(),
            });
        }
    }
    let at = kept_characters(&release, clean);
    let mut kept: Vec<usize> = Vec::new();
    let mut clean_spans: Vec<Range> = Vec::new();
    for (i, &k) in candidates.iter().enumerate() {
        let Some(sp) = spans[i] else { continue };
        if sp.from == sp.to {
            continue;
        }
        let Some(first) = at[sp.from] else { continue };
        let whole = (sp.from..sp.to).all(|q| at[q] == Some(first + (q - sp.from)));
        if !whole {
            continue;
        }
        kept.push(k);
        clean_spans.push(Range {
            from: first,
            to: first + (sp.to - sp.from),
        });
    }
    if kept.is_empty() {
        return None;
    }
    let mut cln = clean.to_string();
    for i in (0..kept.len()).rev() {
        let sp = clean_spans[i];
        cln = format!("{}{}{}", &cln[..sp.from], hold_token(i), &cln[sp.to..]);
    }
    let markups = kept
        .iter()
        .map(|&k| current[c.marks[k].start..c.marks[k].end].to_string())
        .collect();
    Some(HeldMarks {
        current: with_holds(current, &c, &kept),
        clean: cln,
        markups,
    })
}

/// Whether the comment mark `m` is a change comment attached to a release
/// change mark.
fn travels(c: &Parsed, m: &Mark) -> bool {
    m.quote.is_some() && m.change_index.is_some_and(|ci| c.marks[ci].release)
}

/// [`change_mark_text`] for the whole value (its steps 2–4), `clean` the
/// writer's text read clean.
fn mark_value(
    current: &str,
    clean: &str,
    change_items: &[String],
    author: &str,
    changed_at: &str,
) -> SpecChangeMarkedText {
    let c = parse(current);
    let review_marks: Vec<&Mark> = c
        .marks
        .iter()
        .filter(|m| !m.release && !travels(&c, m))
        .collect();
    let mut with_proposals = current.to_string();
    for m in c.marks.iter().rev() {
        if m.release {
            with_proposals =
                replace_mark(&with_proposals, m, &mark_replacement(m, false), Some(false));
        } else if travels(&c, m) {
            with_proposals = replace_mark(&with_proposals, m, "", None);
        }
    }
    let original = apply_inline_marks_text(&with_proposals, false);
    let marked = mark_change_text(&original, clean);
    let old_ranges = rejected_ranges(current, &c.marks);
    let released: Vec<usize> = (0..c.marks.len()).filter(|&k| c.marks[k].release).collect();
    let released_ranges: Vec<Range> = released.iter().map(|&k| old_ranges[k]).collect();
    let new_marks = parse(&marked.text).marks;
    let new_ranges = rejected_ranges(&marked.text, &new_marks);
    let mut used = vec![false; released.len()];
    let mut went_to: Vec<Option<usize>> = vec![None; released.len()];
    let authors: Vec<String> = if author.is_empty() {
        Vec::new()
    } else {
        vec![author.to_string()]
    };
    let time = if changed_at.is_empty() {
        None
    } else {
        Some(changed_at)
    };
    let fresh = format_attribution_token(&authors, &[], time);
    // (at, order, text)
    let mut all: Vec<(usize, usize, String)> = Vec::new();
    for (j, m) in new_marks.iter().enumerate() {
        if !is_change_mark(m.kind) {
            continue;
        }
        let mut token: Option<String> = None;
        for (i, &rk) in released.iter().enumerate() {
            let r = &c.marks[rk];
            if used[i]
                || r.kind != m.kind
                || released_ranges[i].from != new_ranges[j].from
                || mark_replacement(r, false) != mark_replacement(m, false)
                || mark_replacement(r, true) != mark_replacement(m, true)
            {
                continue;
            }
            used[i] = true;
            went_to[i] = Some(j);
            token = Some(current[r.body_end..r.end].to_string());
            break;
        }
        let token = match token {
            Some(t) => t,
            None => {
                let mut items: Vec<String> = Vec::new();
                for (i, &rk) in released.iter().enumerate() {
                    if !ranges_overlap(released_ranges[i], new_ranges[j]) {
                        continue;
                    }
                    if went_to[i].is_none() {
                        went_to[i] = Some(j);
                    }
                    for item in &c.marks[rk].change_items {
                        if !items.contains(item) {
                            items.push(item.clone());
                        }
                    }
                }
                for item in change_items {
                    if !items.contains(item) {
                        items.push(item.clone());
                    }
                }
                format!("{}{}", fresh, format_change_token(&items))
            }
        };
        all.push((m.body_end, 0, token));
    }
    let mut order = 1;
    for m in &c.marks {
        if !travels(&c, m) {
            continue;
        }
        let target = m.change_index.expect("a travelling comment has a change");
        let i = released
            .iter()
            .position(|&k| k == target)
            .expect("the change is a release change mark");
        let markup = current[m.start..m.end].to_string();
        let at = match went_to[i] {
            Some(j) => new_marks[j].body_end,
            None => anchor_place(&marked.text, &new_marks, released_ranges[i].to),
        };
        all.push((at, order, markup));
        order += 1;
    }
    all.sort_by(|x, y| x.0.cmp(&y.0).then(x.1.cmp(&y.1)));
    let mut out = marked.text.clone();
    for (at, _, text) in all.iter().rev() {
        out.insert_str(*at, text);
    }
    if !review_marks.is_empty() {
        match transplant_edits(&original, &out, &with_proposals) {
            Some(kept) => out = kept,
            None => {
                for r in &review_marks {
                    let rs = r.start;
                    let alone = decide_where(current, |m| {
                        if m.release {
                            Some(false)
                        } else if m.start == rs {
                            None
                        } else {
                            Some(false)
                        }
                    });
                    if transplant_edits(&original, &out, &alone).is_none() {
                        return SpecChangeMarkedText {
                            text: current.to_string(),
                            exact: marked.exact,
                            changed: false,
                            refused_mark: Some(current[r.start..r.end].to_string()),
                        };
                    }
                }
                let r0 = review_marks[0];
                return SpecChangeMarkedText {
                    text: current.to_string(),
                    exact: marked.exact,
                    changed: false,
                    refused_mark: Some(current[r0.start..r0.end].to_string()),
                };
            }
        }
    }
    let changed = out != current;
    SpecChangeMarkedText {
        text: out,
        exact: marked.exact,
        changed,
        refused_mark: None,
    }
}

/// [`mark_value`] with the release change marks the edit leaves alone held
/// as they are written.
fn mark_holding(
    current: &str,
    clean: &str,
    change_items: &[String],
    author: &str,
    changed_at: &str,
) -> SpecChangeMarkedText {
    if let Some(held) = held_release_marks(current, clean) {
        let r = mark_value(&held.current, &held.clean, change_items, author, changed_at);
        if !r.refused() {
            let mut text = r.text.clone();
            let mut whole = true;
            for (i, markup) in held.markups.iter().enumerate() {
                let p = hold_token(i);
                if text.matches(p.as_str()).count() != 1 {
                    whole = false;
                    break;
                }
                let at = text.find(&p).expect("one placeholder");
                text = format!("{}{}{}", &text[..at], markup, &text[at + p.len()..]);
            }
            if whole {
                let marks = parse(&text).marks;
                let all = held
                    .markups
                    .iter()
                    .all(|u| marks.iter().any(|m| text[m.start..m.end] == **u));
                if all
                    && clean_of(&text) == clean
                    && apply_inline_marks_text(&text, false)
                        == apply_inline_marks_text(current, false)
                {
                    let changed = text != current;
                    return SpecChangeMarkedText {
                        text,
                        exact: r.exact,
                        changed,
                        refused_mark: None,
                    };
                }
            }
        }
    }
    mark_value(current, clean, change_items, author, changed_at)
}
