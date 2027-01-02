//! The helpers of the case runners that write a golden log (embedded_cases,
//! release_check_cases, release_mark_cases, change_write_cases): the ordered
//! JSON data model of the outcomes, the log's field forms, and the check of a
//! log against the committed `rust.log` and, byte for byte, the Dart
//! reference's `dart.log`.

use super::*;

use tom_som_rust_runtime::spec_json_encode;

/// An ordered JSON object of the key/value pairs `kv`.
pub(super) fn obj(kv: Vec<(&str, Json)>) -> Json {
    Json::Object(kv.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

/// Sets `key` of the object `o` to `value` (appended when new).
pub(super) fn set(o: &mut Json, key: &str, value: Json) {
    if let Json::Object(pairs) = o {
        match pairs.iter_mut().find(|(k, _)| k == key) {
            Some(slot) => slot.1 = value,
            None => pairs.push((key.to_string(), value)),
        }
    }
}

/// A JSON string.
pub(super) fn s(v: &str) -> Json {
    Json::Str(v.to_string())
}

/// `v`, or JSON null.
pub(super) fn opt_s(v: Option<&str>) -> Json {
    v.map(s).unwrap_or(Json::Null)
}

/// `n`, or JSON null.
pub(super) fn opt_n(n: Option<usize>) -> Json {
    n.map(|n| Json::Int(n as i64)).unwrap_or(Json::Null)
}

/// `items` as a JSON list of strings.
pub(super) fn strs(items: &[String]) -> Json {
    Json::Array(items.iter().map(|i| s(i)).collect())
}

/// `v` as compact JSON, keys in order.
pub(super) fn text(v: &Json) -> String {
    spec_json_encode(v)
}

/// The member `k` of the object `v`; `None` when `v` is none or lacks it.
pub(super) fn get<'j>(v: Option<&'j Json>, k: &str) -> Option<&'j Json> {
    match v? {
        j @ Json::Object(_) => j.get(k),
        _ => None,
    }
}

/// The string member `k` of `v`; `""` when absent.
pub(super) fn gs(v: &Json, k: &str) -> String {
    get(Some(v), k)
        .and_then(|x| x.as_str())
        .unwrap_or("")
        .to_string()
}

/// The string member `k` of `v`, or `None`.
pub(super) fn gs_opt(v: &Json, k: &str) -> Option<String> {
    get(Some(v), k).and_then(|x| x.as_str()).map(str::to_string)
}

/// The boolean member `k` of `v`; false when absent.
pub(super) fn gb(v: &Json, k: &str) -> bool {
    get(Some(v), k).and_then(|x| x.as_bool()).unwrap_or(false)
}

/// The integer member `k` of `v`; 0 when absent.
pub(super) fn gi(v: &Json, k: &str) -> i64 {
    match get(Some(v), k) {
        Some(Json::Int(n)) => *n,
        Some(Json::Float(f)) => *f as i64,
        _ => 0,
    }
}

/// `v` as a list; empty when it is none.
pub(super) fn list(v: Option<&Json>) -> Vec<Json> {
    match v {
        Some(Json::Array(items)) => items.clone(),
        _ => Vec::new(),
    }
}

/// The list `v` as strings (a non-string item as its JSON text).
pub(super) fn str_list(v: Option<&Json>) -> Vec<String> {
    list(v)
        .iter()
        .map(|x| match x {
            Json::Str(s) => s.clone(),
            other => text(other),
        })
        .collect()
}

/// Whether `a` and `b` are the same JSON value, key order aside and numbers
/// compared by value.
pub(super) fn same(a: &Json, b: &Json) -> bool {
    match (a, b) {
        (Json::Int(x), Json::Float(y)) | (Json::Float(y), Json::Int(x)) => (*x as f64) == *y,
        (Json::Array(x), Json::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| same(p, q))
        }
        (Json::Object(x), Json::Object(y)) => {
            x.len() == y.len()
                && x.iter()
                    .all(|(k, v)| y.iter().any(|(k2, v2)| k == k2 && same(v, v2)))
        }
        _ => a == b,
    }
}

/// `s` with `\`, line breaks, carriage returns and tabs escaped, as a log
/// field holds text.
pub(super) fn esc(v: &str) -> String {
    let mut b = String::with_capacity(v.len());
    for c in v.chars() {
        match c {
            '\\' => b.push_str("\\\\"),
            '\n' => b.push_str("\\n"),
            '\r' => b.push_str("\\r"),
            '\t' => b.push_str("\\t"),
            _ => b.push(c),
        }
    }
    b
}

/// `v` as Dart's string interpolation prints it: a string as itself, null, a
/// boolean, anything else as compact JSON.
pub(super) fn dart(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "null".to_string(),
        Some(Json::Str(s)) => s.clone(),
        Some(Json::Bool(b)) => b.to_string(),
        Some(other) => text(other),
    }
}

/// `v` as a log field: `-` for null, else [`dart`] escaped.
pub(super) fn opt(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "-".to_string(),
        other => esc(&dart(other)),
    }
}

/// The first line where `actual` and `expected` differ.
fn first_diff(actual: &str, expected: &str) -> String {
    let a: Vec<&str> = actual.split('\n').collect();
    let e: Vec<&str> = expected.split('\n').collect();
    for i in 0..a.len().max(e.len()) {
        let x = a.get(i).copied().unwrap_or("<EOF>");
        let y = e.get(i).copied().unwrap_or("<EOF>");
        if x != y {
            return format!("first diff at line {}: got {:?} want {:?}", i + 1, x, y);
        }
    }
    String::new()
}

/// Checks `log` against `golden/<dir>/rust.log` and `golden/<dir>/dart.log`;
/// the environment variable `update` set to `1` rewrites `rust.log` first.
pub(super) fn check_log(c: &mut Checker, prefix: &str, dir: &str, log: &str, update: &str) {
    check_log_with(c, prefix, dir, log, update, false);
}

/// [`check_log`], `UPDATE_CORPUS=1` rewriting `rust.log` too (the runners of
/// the release tools, as the Dart and TypeScript ones).
#[allow(dead_code)]
pub(super) fn check_log_or_corpus(
    c: &mut Checker,
    prefix: &str,
    dir: &str,
    log: &str,
    update: &str,
) {
    check_log_with(c, prefix, dir, log, update, true);
}

fn check_log_with(c: &mut Checker, prefix: &str, dir: &str, log: &str, update: &str, corpus: bool) {
    let golden = corpus_dir().join("..").join("golden").join(dir);
    let own = golden.join("rust.log");
    let on = |v: &str| std::env::var(v).as_deref() == Ok("1");
    if on(update) || (corpus && on("UPDATE_CORPUS")) {
        let _ = std::fs::create_dir_all(&golden);
        if let Err(e) = std::fs::write(&own, log) {
            c.check(&format!("{}.log written", prefix), false, &e.to_string());
        }
    }
    match std::fs::read_to_string(&own) {
        Err(_) => c.check(
            &format!("{}.log == golden/{}/rust.log", prefix, dir),
            false,
            &format!("rust.log is missing ({}=1 writes it)", update),
        ),
        Ok(mine) => c.check(
            &format!("{}.log == golden/{}/rust.log", prefix, dir),
            mine == log,
            &first_diff(log, &mine),
        ),
    }
    match std::fs::read_to_string(golden.join("dart.log")) {
        Err(_) => c.check(
            &format!("{}.log == golden/{}/dart.log", prefix, dir),
            false,
            "dart.log is missing",
        ),
        Ok(reference) => c.check(
            &format!("{}.log == golden/{}/dart.log", prefix, dir),
            reference == log,
            &first_diff(log, &reference),
        ),
    }
}
