//! `spec_embedded_yaml` — the YAML reader behind
//! [`parse_embedded_yaml`](crate::spec_embedded::parse_embedded_yaml): one
//! YAML 1.2 document read into a node tree that keeps each node's line and
//! each scalar's span, as the Dart reference's `package:yaml` node tree does.
//!
//! The crate's [`crate::yaml`] reader covers only the constrained
//! `*.tomspecs.yaml` subset and keeps no positions, so an embedded value — a
//! YAML block an author writes by hand — gets this fuller reader: block
//! mappings and sequences (compact sequences under a key included), flow
//! collections, plain scalars over several lines, single- and double-quoted
//! scalars with their escapes and folding, literal and folded block scalars
//! with chomping and indentation indicators, comments, anchors and aliases
//! (expanded), tags (`!!str` keeps a plain scalar a string; other tags are
//! read past), `---` / `...` around the one document.
//!
//! Plain scalars are read by the YAML 1.2 core schema (null, bool, int in
//! decimal / `0o` / `0x`, float, `.inf`, `.nan`; everything else, dates
//! included, a string). A repeated mapping key is an error at the repeat, as
//! `package:yaml` raises it. Not read: explicit keys (`? `), directives
//! (`%YAML`) and a second document — each an error at its line.
//!
//! Positions are counted in characters; a node's line is 1-based. The error
//! messages are this reader's own (the line is the cross-runtime contract,
//! the text after `the YAML does not parse: ` is not).

use std::collections::HashMap;

use crate::json::Json;

/// A node of the read tree.
#[derive(Debug, Clone)]
pub(crate) struct YNode {
    /// The 1-based line the node starts on.
    pub line: usize,
    pub kind: YKind,
}

#[derive(Debug, Clone)]
pub(crate) enum YKind {
    /// A scalar: its value by the core schema and its span `[start, end)` in
    /// characters.
    Scalar {
        value: Json,
        start: usize,
        end: usize,
    },
    Map(Vec<(YNode, YNode)>),
    Seq(Vec<YNode>),
}

/// A read failure: the message and the 1-based line.
pub(crate) type YError = (String, usize);

type YResult<T> = Result<T, YError>;

/// Reads the one YAML document of `text`.
pub(crate) fn read_yaml(text: &str) -> YResult<YNode> {
    let chars: Vec<char> = text.chars().collect();
    let mut line_starts = vec![0usize];
    for (i, c) in chars.iter().enumerate() {
        if *c == '\n' {
            line_starts.push(i + 1);
        }
    }
    let mut p = YParser {
        chars,
        pos: 0,
        line_starts,
        anchors: HashMap::new(),
    };
    p.document()
}

struct YParser {
    chars: Vec<char>,
    pos: usize,
    line_starts: Vec<usize>,
    anchors: HashMap<String, YNode>,
}

/// The indentation of the next content line: its column, or `None` at the
/// end of the document (the end of the text or a document marker).
type Indent = Option<usize>;

impl YParser {
    // -- positions ---------------------------------------------------------

    fn line_of(&self, pos: usize) -> usize {
        match self.line_starts.binary_search(&pos) {
            Ok(i) => i + 1,
            Err(i) => i,
        }
    }

    fn col_of(&self, pos: usize) -> usize {
        pos - self.line_starts[self.line_of(pos) - 1]
    }

    fn err<T>(&self, message: &str, pos: usize) -> YResult<T> {
        Err((message.to_string(), self.line_of(pos.min(self.chars.len()))))
    }

    fn peek(&self) -> Option<char> {
        self.chars.get(self.pos).copied()
    }

    fn peek_at(&self, pos: usize) -> Option<char> {
        self.chars.get(pos).copied()
    }

    fn is_blank_or_end(&self, pos: usize) -> bool {
        matches!(self.peek_at(pos), None | Some(' ' | '\t' | '\n' | '\r'))
    }

    fn at_eol(&self) -> bool {
        matches!(self.peek(), None | Some('\n' | '\r'))
    }

    fn skip_inline_space(&mut self) {
        while matches!(self.peek(), Some(' ' | '\t')) {
            self.pos += 1;
        }
    }

    /// Skips spaces and a comment to the end of the line; false when other
    /// content stands there. At a line start (after a block scalar) it is at
    /// the end of the line before.
    fn skip_to_eol(&mut self) -> bool {
        if self.pos >= self.chars.len()
            || (self.pos > 0 && self.peek_at(self.pos - 1) == Some('\n'))
        {
            return true;
        }
        self.skip_inline_space();
        if self.peek() == Some('#')
            && (self.pos == 0 || matches!(self.peek_at(self.pos - 1), Some(' ' | '\t' | '\n')))
        {
            while !self.at_eol() {
                self.pos += 1;
            }
        }
        if self.peek() == Some('\r') {
            self.pos += 1;
        }
        self.at_eol()
    }

    fn is_doc_marker(&self, pos: usize, marker: &str) -> bool {
        if self.col_of(pos) != 0 {
            return false;
        }
        let m: Vec<char> = marker.chars().collect();
        (0..3).all(|k| self.peek_at(pos + k) == Some(m[k])) && self.is_blank_or_end(pos + 3)
    }

    /// Moves to the first content character of the next content line (from
    /// the start of the current line when the position is at a line start,
    /// else from the next line), skipping blank and comment lines. `None` at
    /// the end of the text or before a document marker (the position is then
    /// on the marker).
    fn next_content_line(&mut self) -> YResult<Indent> {
        if self.pos > 0 && self.pos <= self.chars.len() && self.peek_at(self.pos - 1) != Some('\n')
        {
            while !matches!(self.peek(), None | Some('\n')) {
                self.pos += 1;
            }
            if self.peek() == Some('\n') {
                self.pos += 1;
            }
        }
        loop {
            if self.pos >= self.chars.len() {
                return Ok(None);
            }
            let start = self.pos;
            let mut i = start;
            while self.peek_at(i) == Some(' ') {
                i += 1;
            }
            let mut j = i;
            while matches!(self.peek_at(j), Some(' ' | '\t')) {
                j += 1;
            }
            match self.peek_at(j) {
                None => {
                    self.pos = j;
                    return Ok(None);
                }
                Some('\n') | Some('\r') => {
                    self.pos = j;
                    while !matches!(self.peek(), None | Some('\n')) {
                        self.pos += 1;
                    }
                    if self.peek() == Some('\n') {
                        self.pos += 1;
                    }
                    continue;
                }
                Some('#') => {
                    self.pos = j;
                    while !matches!(self.peek(), None | Some('\n')) {
                        self.pos += 1;
                    }
                    if self.peek() == Some('\n') {
                        self.pos += 1;
                    }
                    continue;
                }
                _ => {}
            }
            if j != i {
                return self.err("a tab character is not allowed as indentation", i);
            }
            self.pos = i;
            if self.is_doc_marker(i, "---") || self.is_doc_marker(i, "...") {
                return Ok(None);
            }
            if self.peek() == Some('%') && i == start {
                return self.err("directives are not supported", i);
            }
            return Ok(Some(i - start));
        }
    }

    // -- the document ------------------------------------------------------

    fn document(&mut self) -> YResult<YNode> {
        let mut indent = self.next_content_line()?;
        if indent.is_none() && self.is_doc_marker(self.pos, "---") {
            self.pos += 3;
            if self.skip_to_eol() {
                indent = self.next_content_line()?;
            } else {
                indent = Some(self.col_of(self.pos));
            }
        }
        let node = match indent {
            None => YNode {
                line: 1,
                kind: YKind::Scalar {
                    value: Json::Null,
                    start: 0,
                    end: 0,
                },
            },
            Some(_) => {
                let node = self.block_node(-1, true)?;
                if !self.skip_to_eol() {
                    return self.err("unexpected content after the value", self.pos);
                }
                node
            }
        };
        let rest = self.next_content_line()?;
        if rest.is_some() {
            return self.err("unexpected content after the document", self.pos);
        }
        if self.pos < self.chars.len() {
            if self.is_doc_marker(self.pos, "...") {
                self.pos += 3;
                if !self.skip_to_eol() {
                    return self.err("unexpected content after the document end", self.pos);
                }
                if self.next_content_line()?.is_some() || self.pos < self.chars.len() {
                    return self.err("only one document is expected", self.pos);
                }
            } else {
                return self.err("only one document is expected", self.pos);
            }
        }
        Ok(node)
    }

    // -- block context -----------------------------------------------------

    /// The node at the position. `parent` is the indentation of the block
    /// holding it (-1 at the top); `block` says a block mapping or sequence
    /// may start here (the node starts a line, or follows `- `).
    fn block_node(&mut self, parent: i64, block: bool) -> YResult<YNode> {
        let start = self.pos;
        let (anchor, tag) = self.properties()?;
        let node = if (anchor.is_some() || tag.is_some()) && self.skip_to_eol() {
            // The node itself starts on a following line.
            let props_line = self.line_of(start);
            match self.next_content_line()? {
                Some(ind) if ind as i64 > parent => {
                    let mut n = self.block_node(parent, true)?;
                    n.line = props_line;
                    n
                }
                _ => {
                    // An empty node; the position is on the next content line
                    // already, so step back to the properties' line end.
                    self.pos = start;
                    while !self.at_eol() {
                        self.pos += 1;
                    }
                    YNode {
                        line: props_line,
                        kind: YKind::Scalar {
                            value: Json::Null,
                            start: self.pos,
                            end: self.pos,
                        },
                    }
                }
            }
        } else {
            let mut n = self.block_content(parent, block)?;
            if tag.as_deref() == Some("!!str") {
                if let YKind::Scalar { value, start, end } = &n.kind {
                    if !matches!(value, Json::Str(_)) {
                        let text: String = self.chars[*start..*end].iter().collect();
                        n.kind = YKind::Scalar {
                            value: Json::Str(text),
                            start: *start,
                            end: *end,
                        };
                    }
                }
            }
            n.line = self.line_of(start).min(n.line);
            n
        };
        if let Some(a) = anchor {
            self.anchors.insert(a, node.clone());
        }
        Ok(node)
    }

    /// Reads `&anchor` and `!tag` properties in any order.
    fn properties(&mut self) -> YResult<(Option<String>, Option<String>)> {
        let mut anchor = None;
        let mut tag = None;
        loop {
            match self.peek() {
                Some('&') if anchor.is_none() => {
                    self.pos += 1;
                    let name = self.name();
                    if name.is_empty() {
                        return self.err("an anchor needs a name", self.pos);
                    }
                    anchor = Some(name);
                    self.skip_inline_space();
                }
                Some('!') if tag.is_none() => {
                    let s = self.pos;
                    while !self.is_blank_or_end(self.pos) {
                        self.pos += 1;
                    }
                    tag = Some(self.chars[s..self.pos].iter().collect());
                    self.skip_inline_space();
                }
                _ => return Ok((anchor, tag)),
            }
        }
    }

    fn name(&mut self) -> String {
        let s = self.pos;
        while !self.is_blank_or_end(self.pos)
            && !matches!(self.peek(), Some(',' | '[' | ']' | '{' | '}'))
        {
            self.pos += 1;
        }
        self.chars[s..self.pos].iter().collect()
    }

    fn block_content(&mut self, parent: i64, block: bool) -> YResult<YNode> {
        let c = match self.peek() {
            Some(c) => c,
            None => return self.err("a value is expected", self.pos),
        };
        let col = self.col_of(self.pos);
        if c == '-' && self.is_blank_or_end(self.pos + 1) {
            if !block {
                return self.err("a block sequence is not allowed here", self.pos);
            }
            return self.block_seq(col);
        }
        if c == '?' && self.is_blank_or_end(self.pos + 1) {
            return self.err("explicit mapping keys are not supported", self.pos);
        }
        if c == '|' || c == '>' {
            return self.block_scalar(parent);
        }
        if block {
            let save = self.pos;
            if let Some(key) = self.implicit_key()? {
                return self.block_map(col, key);
            }
            self.pos = save;
        }
        let node = self.inline_value(parent)?;
        let save = self.pos;
        self.skip_inline_space();
        if self.peek() == Some(':') && self.is_blank_or_end(self.pos + 1) {
            return self.err("a mapping is not allowed here", self.pos);
        }
        self.pos = save;
        Ok(node)
    }

    /// A key on one line followed by `:` and a blank: the key node, with the
    /// position after the `:`. `None` (position unchanged) when the line does
    /// not start a mapping entry.
    fn implicit_key(&mut self) -> YResult<Option<YNode>> {
        let save = self.pos;
        let start_line = self.line_of(self.pos);
        let key = match self.peek() {
            Some('[') | Some('{') | Some('"') | Some('\'') | Some('*') => {
                match self.flow_node_in_block() {
                    Ok(k) => k,
                    Err(_) => {
                        self.pos = save;
                        return Ok(None);
                    }
                }
            }
            _ => match self.plain_key() {
                Some(k) => k,
                None => {
                    self.pos = save;
                    return Ok(None);
                }
            },
        };
        if self.line_of(self.pos) != start_line {
            self.pos = save;
            return Ok(None);
        }
        self.skip_inline_space();
        if self.peek() == Some(':') && self.is_blank_or_end(self.pos + 1) {
            self.pos += 1;
            return Ok(Some(key));
        }
        self.pos = save;
        Ok(None)
    }

    /// A plain scalar on one line that ends at `: ` / `:` at the line end.
    fn plain_key(&mut self) -> Option<YNode> {
        let start = self.pos;
        if !self.plain_may_start(start, false) {
            return None;
        }
        let mut end = start;
        let mut i = start;
        loop {
            match self.peek_at(i) {
                None | Some('\n') | Some('\r') => return None,
                Some(':') if self.is_blank_or_end(i + 1) => break,
                Some('#') if i > start && matches!(self.peek_at(i - 1), Some(' ' | '\t')) => {
                    return None
                }
                Some(' ') | Some('\t') => i += 1,
                Some(_) => {
                    i += 1;
                    end = i;
                }
            }
        }
        self.pos = end;
        Some(self.plain_node(start, end, None))
    }

    fn plain_may_start(&self, pos: usize, flow: bool) -> bool {
        match self.peek_at(pos) {
            None => false,
            Some(c) => match c {
                '-' | '?' | ':' => {
                    // An indicator starts a plain scalar only when a safe
                    // character follows it.
                    let next = self.peek_at(pos + 1);
                    let blank = matches!(next, None | Some(' ' | '\t' | '\n' | '\r'));
                    let flow_indicator = matches!(next, Some(',' | '[' | ']' | '{' | '}'));
                    !(blank || (flow && flow_indicator))
                }
                ',' | '[' | ']' | '{' | '}' | '#' | '&' | '*' | '!' | '|' | '>' | '\'' | '"'
                | '%' | '@' | '`' => false,
                ' ' | '\t' | '\n' | '\r' => false,
                _ => true,
            },
        }
    }

    fn plain_node(&self, start: usize, end: usize, text: Option<String>) -> YNode {
        let raw: String = match text {
            Some(t) => t,
            None => self.chars[start..end].iter().collect(),
        };
        YNode {
            line: self.line_of(start),
            kind: YKind::Scalar {
                value: core_scalar(&raw),
                start,
                end,
            },
        }
    }

    fn block_map(&mut self, col: usize, first_key: YNode) -> YResult<YNode> {
        let line = first_key.line;
        let mut entries: Vec<(YNode, YNode)> = Vec::new();
        let mut key = Some(first_key);
        loop {
            let k = match key.take() {
                Some(k) => k,
                None => {
                    let key_pos = self.pos;
                    match self.implicit_key()? {
                        Some(k) => k,
                        None => {
                            if self.peek() == Some('-') && self.is_blank_or_end(self.pos + 1) {
                                return self.err("a block sequence is not allowed here", key_pos);
                            }
                            return self.err("a mapping key is expected", key_pos);
                        }
                    }
                }
            };
            if entries.iter().any(|(e, _)| same_node(e, &k)) {
                return Err(("Duplicate mapping key.".to_string(), k.line));
            }
            // The position is after the `:`.
            let colon_end = self.pos;
            self.skip_inline_space();
            let mut pending: Option<(Indent, usize)> = None;
            let value = if self.skip_to_eol_peek() {
                self.skip_to_eol();
                let mark = self.pos;
                let ind = self.next_content_line()?;
                match ind {
                    Some(i) if i > col => self.block_node(col as i64, true)?,
                    Some(i)
                        if i == col
                            && self.peek() == Some('-')
                            && self.is_blank_or_end(self.pos + 1) =>
                    {
                        self.block_seq(col)?
                    }
                    _ => {
                        pending = Some((ind, mark));
                        YNode {
                            line: self.line_of(colon_end.saturating_sub(1)),
                            kind: YKind::Scalar {
                                value: Json::Null,
                                start: colon_end,
                                end: colon_end,
                            },
                        }
                    }
                }
            } else {
                let v = self.block_node(col as i64, false)?;
                if !self.skip_to_eol() {
                    return self.err("unexpected content after a mapping value", self.pos);
                }
                v
            };
            entries.push((k, value));
            let (ind, mark) = match pending {
                Some(p) => p,
                None => {
                    let mark = self.pos;
                    (self.next_content_line()?, mark)
                }
            };
            match ind {
                Some(i) if i == col => continue,
                Some(i) if i > col => {
                    return self.err("this line is indented more than its mapping", self.pos)
                }
                _ => {
                    self.pos = mark;
                    break;
                }
            }
        }
        Ok(YNode {
            line,
            kind: YKind::Map(entries),
        })
    }

    /// Whether only spaces and a comment stand before the line end (the
    /// position is not moved).
    fn skip_to_eol_peek(&mut self) -> bool {
        let save = self.pos;
        let r = self.skip_to_eol();
        self.pos = save;
        r
    }

    fn block_seq(&mut self, col: usize) -> YResult<YNode> {
        let line = self.line_of(self.pos);
        let mut items = Vec::new();
        loop {
            // At a `-` in column `col`.
            let dash = self.pos;
            self.pos += 1;
            self.skip_inline_space();
            let mut pending: Option<(Indent, usize)> = None;
            let item = if self.skip_to_eol_peek() {
                self.skip_to_eol();
                let mark = self.pos;
                let ind = self.next_content_line()?;
                match ind {
                    Some(i) if i > col => self.block_node(col as i64, true)?,
                    _ => {
                        pending = Some((ind, mark));
                        YNode {
                            line: self.line_of(dash),
                            kind: YKind::Scalar {
                                value: Json::Null,
                                start: dash + 1,
                                end: dash + 1,
                            },
                        }
                    }
                }
            } else {
                let v = self.block_node(col as i64, true)?;
                if !self.skip_to_eol() {
                    return self.err("unexpected content after a sequence entry", self.pos);
                }
                v
            };
            items.push(item);
            let (ind, mark) = match pending {
                Some(p) => p,
                None => {
                    let mark = self.pos;
                    (self.next_content_line()?, mark)
                }
            };
            match ind {
                Some(i)
                    if i == col
                        && self.peek() == Some('-')
                        && self.is_blank_or_end(self.pos + 1) =>
                {
                    continue
                }
                Some(i) if i > col => {
                    return self.err("this line is indented more than its sequence", self.pos)
                }
                _ => {
                    self.pos = mark;
                    break;
                }
            }
        }
        Ok(YNode {
            line,
            kind: YKind::Seq(items),
        })
    }

    /// A value that is no block collection: a flow collection, a quoted or
    /// plain scalar, an alias.
    fn inline_value(&mut self, parent: i64) -> YResult<YNode> {
        match self.peek() {
            Some('[') | Some('{') => self.flow_collection(),
            Some('"') => self.double_quoted(),
            Some('\'') => self.single_quoted(),
            Some('*') => self.alias(),
            _ => self.block_plain(parent),
        }
    }

    fn alias(&mut self) -> YResult<YNode> {
        let at = self.pos;
        self.pos += 1;
        let name = self.name();
        match self.anchors.get(&name) {
            Some(n) => Ok(n.clone()),
            None => self.err("Undefined alias.", at),
        }
    }

    /// A plain scalar in block context, continued on following lines indented
    /// more than `parent`.
    fn block_plain(&mut self, parent: i64) -> YResult<YNode> {
        let start = self.pos;
        if !self.plain_may_start(start, false) {
            return self.err("unexpected character", start);
        }
        let mut text = String::new();
        let (seg, mut end, mut ended_by_comment) = self.plain_segment(false);
        text.push_str(&seg);
        loop {
            if ended_by_comment || !self.at_eol() {
                break;
            }
            // Look at the following lines.
            let save = self.pos;
            let mut breaks = 0;
            let mut i = self.pos;
            let mut next: Option<usize> = None;
            while i < self.chars.len() {
                // i is at a line end.
                if self.peek_at(i) == Some('\r') {
                    i += 1;
                }
                if self.peek_at(i) != Some('\n') {
                    break;
                }
                i += 1;
                let line_start = i;
                while matches!(self.peek_at(i), Some(' ' | '\t')) {
                    i += 1;
                }
                match self.peek_at(i) {
                    None => break,
                    Some('\n') | Some('\r') => {
                        breaks += 1;
                        continue;
                    }
                    Some(_) => {
                        let mut ind = 0;
                        while self.peek_at(line_start + ind) == Some(' ') {
                            ind += 1;
                        }
                        let comment = self.peek_at(i) == Some('#');
                        if (ind as i64) > parent
                            && !comment
                            && !self.is_doc_marker(line_start, "---")
                            && !self.is_doc_marker(line_start, "...")
                        {
                            next = Some(i);
                        }
                        break;
                    }
                }
            }
            let at = match next {
                Some(at) => at,
                None => {
                    self.pos = save;
                    break;
                }
            };
            self.pos = at;
            let (seg, seg_end, by_comment) = self.plain_segment(false);
            if seg.is_empty() {
                self.pos = save;
                break;
            }
            if breaks == 0 {
                text.push(' ');
            } else {
                for _ in 0..breaks {
                    text.push('\n');
                }
            }
            text.push_str(&seg);
            end = seg_end;
            ended_by_comment = by_comment;
        }
        self.pos = end;
        Ok(self.plain_node(start, end, Some(text)))
    }

    /// One line of a plain scalar from the position: its text (trailing
    /// blanks trimmed), its end, and whether a comment ended it. The position
    /// is left after the text (at the stopping character or line end).
    fn plain_segment(&mut self, flow: bool) -> (String, usize, bool) {
        let start = self.pos;
        let mut end = start;
        let mut i = start;
        let mut by_comment = false;
        loop {
            match self.peek_at(i) {
                None | Some('\n') | Some('\r') => break,
                Some(':')
                    if self.is_blank_or_end(i + 1)
                        || (flow
                            && matches!(
                                self.peek_at(i + 1),
                                Some(',' | '[' | ']' | '{' | '}')
                            )) =>
                {
                    break
                }
                Some('#') if i > start && matches!(self.peek_at(i - 1), Some(' ' | '\t')) => {
                    by_comment = true;
                    break;
                }
                Some(',' | '[' | ']' | '{' | '}') if flow => break,
                Some(' ') | Some('\t') => i += 1,
                Some(_) => {
                    i += 1;
                    end = i;
                }
            }
        }
        let stop_eol = matches!(self.peek_at(i), None | Some('\n' | '\r'));
        self.pos = if by_comment {
            let mut j = i;
            while !matches!(self.peek_at(j), None | Some('\n' | '\r')) {
                j += 1;
            }
            j
        } else if stop_eol {
            i
        } else {
            end
        };
        (self.chars[start..end].iter().collect(), end, by_comment)
    }

    /// A literal (`|`) or folded (`>`) block scalar; the position is left at
    /// the start of the first line it does not hold.
    fn block_scalar(&mut self, parent: i64) -> YResult<YNode> {
        let start = self.pos;
        let folded = self.peek() == Some('>');
        self.pos += 1;
        let mut chomp = 'c';
        let mut explicit: Option<usize> = None;
        for _ in 0..2 {
            match self.peek() {
                Some('+') if chomp == 'c' => {
                    chomp = '+';
                    self.pos += 1;
                }
                Some('-') if chomp == 'c' => {
                    chomp = '-';
                    self.pos += 1;
                }
                Some(d) if explicit.is_none() && d.is_ascii_digit() && d != '0' => {
                    explicit = Some(d as usize - '0' as usize);
                    self.pos += 1;
                }
                _ => {}
            }
        }
        if !self.skip_to_eol() {
            return self.err("unexpected text after a block scalar indicator", self.pos);
        }
        let base = if parent < 0 { 0 } else { parent as usize };
        // Move past the header line.
        while !matches!(self.peek(), None | Some('\n')) {
            self.pos += 1;
        }
        if self.peek() == Some('\n') {
            self.pos += 1;
        }
        let mut indent = explicit.map(|d| if parent < 0 { d } else { base + d });
        let mut lines: Vec<String> = Vec::new();
        let mut end = self.pos;
        let mut last_content_end = start + 1;
        loop {
            if self.pos >= self.chars.len() {
                break;
            }
            let line_start = self.pos;
            let mut i = line_start;
            while self.peek_at(i) == Some(' ') {
                i += 1;
            }
            let spaces = i - line_start;
            let blank = matches!(self.peek_at(i), None | Some('\n' | '\r'));
            if blank {
                lines.push(String::new());
                let mut j = i;
                while !matches!(self.peek_at(j), None | Some('\n')) {
                    j += 1;
                }
                if let Some(ind) = indent {
                    if spaces > ind {
                        // Spaces beyond the indentation are content.
                        let l = lines.last_mut().unwrap();
                        *l = " ".repeat(spaces - ind);
                    }
                }
                self.pos = if self.peek_at(j) == Some('\n') {
                    j + 1
                } else {
                    j
                };
                end = self.pos;
                continue;
            }
            let ind = match indent {
                Some(ind) => ind,
                None => {
                    if parent >= 0 && spaces as i64 <= parent {
                        break;
                    }
                    indent = Some(spaces);
                    spaces
                }
            };
            if spaces < ind {
                break;
            }
            if self.is_doc_marker(line_start, "---") || self.is_doc_marker(line_start, "...") {
                break;
            }
            let mut j = line_start + ind;
            let content_start = j;
            while !matches!(self.peek_at(j), None | Some('\n')) {
                j += 1;
            }
            let mut text: String = self.chars[content_start..j].iter().collect();
            if text.ends_with('\r') {
                text.pop();
            }
            lines.push(text);
            last_content_end = j;
            self.pos = if self.peek_at(j) == Some('\n') {
                j + 1
            } else {
                j
            };
            end = self.pos;
        }
        self.pos = end;
        // Trailing blank lines are the chomping's.
        let mut trailing = 0;
        while lines.last().is_some_and(|l| l.is_empty()) {
            lines.pop();
            trailing += 1;
        }
        let mut body = if folded {
            fold_lines(&lines)
        } else {
            lines.join("\n")
        };
        if !lines.is_empty() {
            match chomp {
                '-' => {}
                '+' => {
                    body.push('\n');
                    for _ in 0..trailing {
                        body.push('\n');
                    }
                }
                _ => body.push('\n'),
            }
        } else if chomp == '+' {
            for _ in 0..trailing {
                body.push('\n');
            }
        }
        Ok(YNode {
            line: self.line_of(start),
            kind: YKind::Scalar {
                value: Json::Str(body),
                start,
                end: last_content_end.max(start + 1),
            },
        })
    }

    // -- quoted scalars ----------------------------------------------------

    fn double_quoted(&mut self) -> YResult<YNode> {
        let start = self.pos;
        self.pos += 1;
        let mut out = String::new();
        loop {
            let c = match self.peek() {
                Some(c) => c,
                None => return self.err("a double-quoted scalar is not closed", self.pos),
            };
            match c {
                '"' => {
                    self.pos += 1;
                    break;
                }
                '\\' => {
                    let e = match self.peek_at(self.pos + 1) {
                        Some(e) => e,
                        None => return self.err("an escape is not closed", self.pos),
                    };
                    self.pos += 2;
                    match e {
                        '0' => out.push('\0'),
                        'a' => out.push('\u{7}'),
                        'b' => out.push('\u{8}'),
                        't' | '\t' => out.push('\t'),
                        'n' => out.push('\n'),
                        'v' => out.push('\u{B}'),
                        'f' => out.push('\u{C}'),
                        'r' => out.push('\r'),
                        'e' => out.push('\u{1B}'),
                        ' ' => out.push(' '),
                        '"' => out.push('"'),
                        '/' => out.push('/'),
                        '\\' => out.push('\\'),
                        'N' => out.push('\u{85}'),
                        '_' => out.push('\u{A0}'),
                        'L' => out.push('\u{2028}'),
                        'P' => out.push('\u{2029}'),
                        'x' | 'u' | 'U' => {
                            let n = match e {
                                'x' => 2,
                                'u' => 4,
                                _ => 8,
                            };
                            let hex: String =
                                (0..n).filter_map(|k| self.peek_at(self.pos + k)).collect();
                            let v = if hex.len() == n {
                                u32::from_str_radix(&hex, 16).ok()
                            } else {
                                None
                            };
                            match v.and_then(char::from_u32) {
                                Some(ch) => out.push(ch),
                                None => return self.err("an invalid escape", self.pos),
                            }
                            self.pos += n;
                        }
                        '\n' | '\r' => {
                            if e == '\r' && self.peek() == Some('\n') {
                                self.pos += 1;
                            }
                            // An escaped line break: the next line's leading
                            // blanks are dropped.
                            while matches!(self.peek(), Some(' ' | '\t')) {
                                self.pos += 1;
                            }
                        }
                        _ => return self.err("an invalid escape", self.pos - 1),
                    }
                }
                '\n' | '\r' => self.fold_quoted_break(&mut out),
                _ => {
                    out.push(c);
                    self.pos += 1;
                }
            }
        }
        Ok(YNode {
            line: self.line_of(start),
            kind: YKind::Scalar {
                value: Json::Str(out),
                start,
                end: self.pos,
            },
        })
    }

    fn single_quoted(&mut self) -> YResult<YNode> {
        let start = self.pos;
        self.pos += 1;
        let mut out = String::new();
        loop {
            let c = match self.peek() {
                Some(c) => c,
                None => return self.err("a single-quoted scalar is not closed", self.pos),
            };
            match c {
                '\'' => {
                    if self.peek_at(self.pos + 1) == Some('\'') {
                        out.push('\'');
                        self.pos += 2;
                    } else {
                        self.pos += 1;
                        break;
                    }
                }
                '\n' | '\r' => self.fold_quoted_break(&mut out),
                _ => {
                    out.push(c);
                    self.pos += 1;
                }
            }
        }
        Ok(YNode {
            line: self.line_of(start),
            kind: YKind::Scalar {
                value: Json::Str(out),
                start,
                end: self.pos,
            },
        })
    }

    /// A line break inside a quoted scalar: trailing blanks before it
    /// dropped, then a space (one break) or a line feed per empty line, the
    /// next line's leading blanks dropped.
    fn fold_quoted_break(&mut self, out: &mut String) {
        while out.ends_with(' ') || out.ends_with('\t') {
            out.pop();
        }
        let mut breaks = 0;
        loop {
            if self.peek() == Some('\r') {
                self.pos += 1;
            }
            if self.peek() != Some('\n') {
                break;
            }
            self.pos += 1;
            breaks += 1;
            while matches!(self.peek(), Some(' ' | '\t')) {
                self.pos += 1;
            }
            if !matches!(self.peek(), Some('\n' | '\r')) {
                break;
            }
        }
        if breaks <= 1 {
            out.push(' ');
        } else {
            for _ in 1..breaks {
                out.push('\n');
            }
        }
    }

    // -- flow context ------------------------------------------------------

    /// A flow node in block context (a key candidate): a flow collection, a
    /// quoted scalar or an alias.
    fn flow_node_in_block(&mut self) -> YResult<YNode> {
        match self.peek() {
            Some('[') | Some('{') => self.flow_collection(),
            Some('"') => self.double_quoted(),
            Some('\'') => self.single_quoted(),
            _ => self.alias(),
        }
    }

    fn skip_flow_space(&mut self) {
        loop {
            match self.peek() {
                Some(' ' | '\t' | '\n' | '\r') => self.pos += 1,
                Some('#')
                    if self.pos == 0
                        || matches!(self.peek_at(self.pos - 1), Some(' ' | '\t' | '\n')) =>
                {
                    while !matches!(self.peek(), None | Some('\n')) {
                        self.pos += 1;
                    }
                }
                _ => return,
            }
        }
    }

    fn flow_collection(&mut self) -> YResult<YNode> {
        let start = self.pos;
        let line = self.line_of(start);
        let seq = self.peek() == Some('[');
        let close = if seq { ']' } else { '}' };
        self.pos += 1;
        let mut items: Vec<YNode> = Vec::new();
        let mut entries: Vec<(YNode, YNode)> = Vec::new();
        loop {
            self.skip_flow_space();
            match self.peek() {
                None => return self.err("a flow collection is not closed", self.pos),
                Some(c) if c == close => {
                    self.pos += 1;
                    break;
                }
                _ => {}
            }
            // An entry: a node, or a pair `key: value`.
            let key = if self.peek() == Some(':') && self.flow_colon_at(self.pos) {
                YNode {
                    line: self.line_of(self.pos),
                    kind: YKind::Scalar {
                        value: Json::Null,
                        start: self.pos,
                        end: self.pos,
                    },
                }
            } else {
                self.flow_node()?
            };
            self.skip_flow_space();
            let pair = self.peek() == Some(':') && self.flow_colon_at(self.pos);
            let value = if pair {
                self.pos += 1;
                self.skip_flow_space();
                match self.peek() {
                    Some(',') => None,
                    Some(c) if c == close => None,
                    None => return self.err("a flow collection is not closed", self.pos),
                    _ => Some(self.flow_node()?),
                }
            } else {
                None
            };
            let null_at = |p: &YParser| YNode {
                line: p.line_of(p.pos),
                kind: YKind::Scalar {
                    value: Json::Null,
                    start: p.pos,
                    end: p.pos,
                },
            };
            if seq {
                if pair {
                    let v = value.unwrap_or_else(|| null_at(self));
                    items.push(YNode {
                        line: key.line,
                        kind: YKind::Map(vec![(key, v)]),
                    });
                } else {
                    items.push(key);
                }
            } else {
                if entries.iter().any(|(e, _)| same_node(e, &key)) {
                    return Err(("Duplicate mapping key.".to_string(), key.line));
                }
                let v = value.unwrap_or_else(|| null_at(self));
                entries.push((key, v));
            }
            self.skip_flow_space();
            match self.peek() {
                Some(',') => {
                    self.pos += 1;
                }
                Some(c) if c == close => {
                    self.pos += 1;
                    break;
                }
                None => return self.err("a flow collection is not closed", self.pos),
                _ => {
                    return self.err(
                        if seq {
                            "Expected ',' or ']'."
                        } else {
                            "Expected ',' or '}'."
                        },
                        self.pos,
                    )
                }
            }
        }
        Ok(YNode {
            line,
            kind: if seq {
                YKind::Seq(items)
            } else {
                YKind::Map(entries)
            },
        })
    }

    /// Whether the `:` at `pos` separates a flow pair (followed by a blank,
    /// a flow indicator or the end).
    fn flow_colon_at(&self, pos: usize) -> bool {
        self.is_blank_or_end(pos + 1)
            || matches!(self.peek_at(pos + 1), Some(',' | '[' | ']' | '{' | '}'))
    }

    fn flow_node(&mut self) -> YResult<YNode> {
        let start = self.pos;
        let (anchor, tag) = self.properties()?;
        if anchor.is_some() || tag.is_some() {
            self.skip_flow_space();
        }
        let node = match self.peek() {
            Some('[') | Some('{') => self.flow_collection()?,
            Some('"') => self.double_quoted()?,
            Some('\'') => self.single_quoted()?,
            Some('*') => self.alias()?,
            Some(',') | Some(']') | Some('}') if anchor.is_some() || tag.is_some() => YNode {
                line: self.line_of(start),
                kind: YKind::Scalar {
                    value: Json::Null,
                    start: self.pos,
                    end: self.pos,
                },
            },
            None => return self.err("a flow collection is not closed", self.pos),
            _ => self.flow_plain()?,
        };
        let mut node = node;
        if tag.as_deref() == Some("!!str") {
            if let YKind::Scalar { value, start, end } = &node.kind {
                if !matches!(value, Json::Str(_)) {
                    let text: String = self.chars[*start..*end].iter().collect();
                    node.kind = YKind::Scalar {
                        value: Json::Str(text),
                        start: *start,
                        end: *end,
                    };
                }
            }
        }
        if let Some(a) = anchor {
            self.anchors.insert(a, node.clone());
        }
        Ok(node)
    }

    /// A plain scalar in flow context, possibly over several lines.
    fn flow_plain(&mut self) -> YResult<YNode> {
        let start = self.pos;
        if !self.plain_may_start(start, true) {
            return self.err("unexpected character in a flow collection", start);
        }
        let mut text = String::new();
        let (seg, mut end, mut by_comment) = self.plain_segment(true);
        text.push_str(&seg);
        while !by_comment && self.at_eol() && self.pos < self.chars.len() {
            let save = self.pos;
            let mut breaks = 0;
            while matches!(self.peek(), Some('\n' | '\r')) {
                if self.peek() == Some('\n') {
                    breaks += 1;
                }
                self.pos += 1;
                while matches!(self.peek(), Some(' ' | '\t')) {
                    self.pos += 1;
                }
            }
            if self.peek().is_none()
                || matches!(self.peek(), Some(',' | ']' | '}' | '#'))
                || (self.peek() == Some(':') && self.flow_colon_at(self.pos))
            {
                self.pos = save;
                break;
            }
            let (seg, seg_end, c) = self.plain_segment(true);
            if seg.is_empty() {
                self.pos = save;
                break;
            }
            if breaks <= 1 {
                text.push(' ');
            } else {
                for _ in 1..breaks {
                    text.push('\n');
                }
            }
            text.push_str(&seg);
            end = seg_end;
            by_comment = c;
        }
        self.pos = end;
        Ok(self.plain_node(start, end, Some(text)))
    }
}

/// Folds the lines of a `>` block scalar: a break between two lines of
/// text becomes a space, empty lines become line feeds, and lines indented
/// beyond the block keep their breaks.
fn fold_lines(lines: &[String]) -> String {
    let mut out = String::new();
    let mut first = true;
    let mut prev_more = false;
    let mut pending = 0;
    for l in lines {
        if l.is_empty() {
            pending += 1;
            continue;
        }
        let more = l.starts_with(' ') || l.starts_with('\t');
        if first {
            for _ in 0..pending {
                out.push('\n');
            }
        } else if !prev_more && !more {
            if pending == 0 {
                out.push(' ');
            } else {
                for _ in 0..pending {
                    out.push('\n');
                }
            }
        } else {
            for _ in 0..=pending {
                out.push('\n');
            }
        }
        out.push_str(l);
        pending = 0;
        prev_more = more;
        first = false;
    }
    out
}

/// Whether two key nodes are the same key (deep equality of their values).
fn same_node(a: &YNode, b: &YNode) -> bool {
    match (&a.kind, &b.kind) {
        (YKind::Scalar { value: x, .. }, YKind::Scalar { value: y, .. }) => x == y,
        (YKind::Seq(x), YKind::Seq(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| same_node(p, q))
        }
        (YKind::Map(x), YKind::Map(y)) => {
            x.len() == y.len()
                && x.iter()
                    .zip(y)
                    .all(|((k1, v1), (k2, v2))| same_node(k1, k2) && same_node(v1, v2))
        }
        _ => false,
    }
}

/// A plain scalar read by the YAML 1.2 core schema.
pub(crate) fn core_scalar(s: &str) -> Json {
    match s {
        "" | "~" | "null" | "Null" | "NULL" => return Json::Null,
        "true" | "True" | "TRUE" => return Json::Bool(true),
        "false" | "False" | "FALSE" => return Json::Bool(false),
        ".inf" | ".Inf" | ".INF" | "+.inf" | "+.Inf" | "+.INF" => {
            return Json::Float(f64::INFINITY)
        }
        "-.inf" | "-.Inf" | "-.INF" => return Json::Float(f64::NEG_INFINITY),
        ".nan" | ".NaN" | ".NAN" => return Json::Float(f64::NAN),
        _ => {}
    }
    if let Some(oct) = s.strip_prefix("0o") {
        if !oct.is_empty() && oct.bytes().all(|c| (b'0'..=b'7').contains(&c)) {
            if let Ok(n) = i64::from_str_radix(oct, 8) {
                return Json::Int(n);
            }
        }
    }
    if let Some(hex) = s.strip_prefix("0x") {
        if !hex.is_empty() && hex.bytes().all(|c| c.is_ascii_hexdigit()) {
            if let Ok(n) = i64::from_str_radix(hex, 16) {
                return Json::Int(n);
            }
        }
    }
    let unsigned = s.strip_prefix(['-', '+']).unwrap_or(s);
    if !unsigned.is_empty() && unsigned.bytes().all(|c| c.is_ascii_digit()) {
        return match s.trim_start_matches('+').parse::<i64>() {
            Ok(n) => Json::Int(n),
            Err(_) => s
                .trim_start_matches('+')
                .parse::<f64>()
                .map(Json::Float)
                .unwrap_or_else(|_| Json::Str(s.to_string())),
        };
    }
    if is_core_float(unsigned) {
        if let Ok(f) = s.trim_start_matches('+').parse::<f64>() {
            return Json::Float(f);
        }
    }
    Json::Str(s.to_string())
}

/// `(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?` (the sign taken off).
fn is_core_float(s: &str) -> bool {
    let b = s.as_bytes();
    let mut i = 0;
    let digits = |i: &mut usize| {
        let s0 = *i;
        while *i < b.len() && b[*i].is_ascii_digit() {
            *i += 1;
        }
        *i - s0
    };
    if i < b.len() && b[i] == b'.' {
        i += 1;
        if digits(&mut i) == 0 {
            return false;
        }
    } else {
        if digits(&mut i) == 0 {
            return false;
        }
        if i < b.len() && b[i] == b'.' {
            i += 1;
            digits(&mut i);
        }
    }
    if i < b.len() && (b[i] == b'e' || b[i] == b'E') {
        i += 1;
        if i < b.len() && (b[i] == b'+' || b[i] == b'-') {
            i += 1;
        }
        if digits(&mut i) == 0 {
            return false;
        }
    }
    i == b.len()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn value(n: &YNode) -> Json {
        match &n.kind {
            YKind::Scalar { value, .. } => value.clone(),
            YKind::Seq(items) => Json::Array(items.iter().map(value).collect()),
            YKind::Map(entries) => Json::Object(
                entries
                    .iter()
                    .map(|(k, v)| (crate::spec_json_schema::dart_to_string(&value(k)), value(v)))
                    .collect(),
            ),
        }
    }

    fn read(text: &str) -> Json {
        value(&read_yaml(text).expect("reads"))
    }

    #[test]
    fn block_and_flow() {
        assert_eq!(
            read("a: 1\nb:\n- x\n- y\nc: {d: [1, 2], e: 'q''s'}\n"),
            Json::parse(r#"{"a":1,"b":["x","y"],"c":{"d":[1,2],"e":"q's"}}"#).unwrap()
        );
    }

    #[test]
    fn scalars() {
        assert_eq!(
            read("a: |\n  x\n  y\nb: >-\n  p\n  q\n\n  r\nc: plain\n  more\nd: \"e\\tf\""),
            Json::parse(r#"{"a":"x\ny\n","b":"p q\nr","c":"plain more","d":"e\tf"}"#).unwrap()
        );
        assert_eq!(core_scalar("1.5"), Json::Float(1.5));
        assert_eq!(core_scalar("-3"), Json::Int(-3));
        assert_eq!(core_scalar("2026-12-08"), Json::Str("2026-12-08".into()));
    }

    #[test]
    fn errors() {
        assert_eq!(read_yaml("a: [1, 2").unwrap_err().1, 1);
        assert_eq!(read_yaml("a: 1\na: 2").unwrap_err().1, 2);
        assert_eq!(read_yaml("a: *x").unwrap_err().1, 1);
    }
}
