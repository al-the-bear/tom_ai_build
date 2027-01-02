//! The YAML reader refuses text it cannot read instead of dropping it (tom_specs
//! yamlstrict1, the port of the TypeScript runtime's `tests/yaml_test.ts`).
//!
//! Found by vscode_extension markedold1: a script wrote a mark with a line
//! break into a block scalar and left the next line unindented. The reader
//! skipped that line as "not a mapping entry", the dedent after it ended the
//! top-level mapping, and every line after it was silently left out.
//!
//! - YR-1 a line of a mapping without a key is refused, naming its 1-based line
//! - YR-2 text left after the top-level node (a dedent back into nowhere) is
//!   refused, naming the line
//! - YR-3 the case of the finding: a block scalar ended by an unindented line,
//!   refused, not truncated
//! - YR-4 the document decoder refuses a document holding such a line
//! - YR-5 well-formed YAML reads as before: block scalars with blank lines,
//!   comments, sequences of mappings, an empty text

use std::path::PathBuf;

use tom_som_rust_runtime::spec_document_yaml::{decode_yaml, SpecYamlError};
use tom_som_rust_runtime::spec_meta_bridge::build_som_meta_tree;
use tom_som_rust_runtime::spec_model::SpecModel;
use tom_som_rust_runtime::yaml::{
    yaml_parse, yaml_parse_raw_scalars, yaml_parse_typed, YamlMap, YamlSyntaxError, YamlValue,
};

fn refusal(text: &str) -> YamlSyntaxError {
    match yaml_parse(text) {
        Err(e) => e,
        Ok(v) => panic!("read {:?}, not refused", v),
    }
}

#[test]
fn yr1_keyless_line() {
    let e = refusal(&["a: 1", "no key here", "b: 2", ""].join("\n"));
    assert_eq!(e.line, 2);
    assert_eq!(
        e.message,
        "line 2 cannot be read: a mapping entry needs a key: no key here"
    );
}

#[test]
fn yr2_text_left_over() {
    let e = refusal(&["  a: 1", "b: 2", ""].join("\n"));
    assert_eq!(e.line, 2);
    assert_eq!(
        e.message,
        "line 2 cannot be read: it is not inside the document's top-level node: b: 2"
    );
}

#[test]
fn yr3_the_finding() {
    let text = [
        "a:",
        "  b:",
        "    source: |2-",
        "      first",
        "      BQ-421{++;",
        "DQ-219 (a) — x++}",
        "    rationale: |2-",
        "      r",
        "  c: |2-",
        "    Proposed",
        "",
    ]
    .join("\n");
    let e = refusal(&text);
    assert_eq!(e.line, 6);
    assert_eq!(
        e.message,
        "line 6 cannot be read: a mapping entry needs a key: DQ-219 (a) — x++}"
    );
    // The typed and the raw-scalar readings refuse it too.
    assert_eq!(yaml_parse_typed(&text).unwrap_err().line, 6);
    assert_eq!(yaml_parse_raw_scalars(&text).unwrap_err().line, 6);
}

#[test]
fn yr_long_line_is_cut_at_80() {
    let e = refusal(&format!("a: 1\n{}\n", "x".repeat(100)));
    assert_eq!(
        e.message,
        format!(
            "line 2 cannot be read: a mapping entry needs a key: {}…",
            "x".repeat(79)
        )
    );
}

#[test]
fn yr4_decoder_refuses() {
    let model_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../tom_som_conformance/corpus/model.meta.json");
    let model = SpecModel::from_json_str(&std::fs::read_to_string(model_path).expect("model"))
        .expect("model parses");
    let tree = build_som_meta_tree(&model, "").expect("meta tree");
    // The text is read before the tree is used.
    let text = [
        "version: 2",
        "document:",
        "  X x:",
        "    a: |2-",
        "      one",
        "stray",
        "",
    ]
    .join("\n");
    match decode_yaml(&text, &tree) {
        Err(SpecYamlError::Syntax(e)) => assert_eq!(e.line, 6),
        Err(e) => panic!("refused with another error: {}", e),
        Ok(_) => panic!("decoded, not refused"),
    }
}

#[test]
fn yr5_well_formed() {
    let text = [
        "# a comment",
        "a:",
        "  b: |2-",
        "    one",
        "",
        "    two",
        "  # inside",
        "  c: plain",
        "list:",
        "  - x: 1",
        "    y: 2",
        "  - z",
        "d: |2-",
        "  last",
        "",
    ]
    .join("\n");
    let v = yaml_parse(&text).expect("reads");
    let mut a = YamlMap::new();
    a.insert("b".into(), YamlValue::Str("one\n\ntwo".into()));
    a.insert("c".into(), YamlValue::Str("plain".into()));
    let mut item = YamlMap::new();
    item.insert("x".into(), YamlValue::Int(1));
    item.insert("y".into(), YamlValue::Int(2));
    let mut want = YamlMap::new();
    want.insert("a".into(), YamlValue::Map(a));
    want.insert(
        "list".into(),
        YamlValue::Seq(vec![YamlValue::Map(item), YamlValue::Str("z".into())]),
    );
    want.insert("d".into(), YamlValue::Str("last".into()));
    assert_eq!(v, YamlValue::Map(want));
    assert_eq!(yaml_parse("").unwrap(), YamlValue::Map(YamlMap::new()));
}
