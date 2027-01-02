// The document codec's YAML reader refuses text it cannot read instead of
// dropping it (yaml.go `YamlParse`) — a port of
// `tom_som_typescript_runtime/tests/yaml_test.ts`.
//
// A script wrote a mark with a line break into a block scalar and left the
// next line unindented (`DQ-219 (a) — …` at column 0). The reader skipped that
// line as "not a mapping entry", the dedent after it ended the top-level
// mapping, and every line after it was silently left out: the form field after
// it read empty, a marked write turned into an insertion, and the save dropped
// the rest. PyYAML and the Dart runtime's package:yaml refuse such a file.
//
//	YR-1 a line of a mapping without a key is refused, naming its 1-based line
//	YR-2 text left after the top-level node (a dedent back into nowhere) is
//	     refused, naming the line
//	YR-3 the case of the finding: a block scalar ended by an unindented line,
//	     refused, not truncated
//	YR-4 DecodeYaml of a document holding such a line fails, so no tool reads
//	     it as a shorter document
//	YR-5 well-formed YAML reads as before: block scalars with blank lines,
//	     comments, sequences of mappings, an empty text
package tests

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// yamlSyntaxError is the *YamlSyntaxError err is, or nil (no error, or
// another one).
func yamlSyntaxError(err error) *som.YamlSyntaxError {
	var se *som.YamlSyntaxError
	if errors.As(err, &se) {
		return se
	}
	return nil
}

func TestYamlReaderKeylessLine(t *testing.T) {
	v, err := som.YamlParse(strings.Join([]string{"a: 1", "no key here", "b: 2", ""}, "\n"))
	se := yamlSyntaxError(err)
	if se == nil {
		t.Fatalf("YR-1 refused: got value %v, error %v", v, err)
	}
	if se.Line != 2 {
		t.Errorf("YR-1 line: %d", se.Line)
	}
	if want := "line 2 cannot be read: a mapping entry needs a key: no key here"; se.Message != want {
		t.Errorf("YR-1 message: %q, want %q", se.Message, want)
	}
}

func TestYamlReaderTextLeftOver(t *testing.T) {
	v, err := som.YamlParse(strings.Join([]string{"  a: 1", "b: 2", ""}, "\n"))
	se := yamlSyntaxError(err)
	if se == nil {
		t.Fatalf("YR-2 refused: got value %v, error %v", v, err)
	}
	if se.Line != 2 {
		t.Errorf("YR-2 line: %d", se.Line)
	}
	if want := "line 2 cannot be read: it is not inside the document's top-level node: b: 2"; se.Message != want {
		t.Errorf("YR-2 message: %q, want %q", se.Message, want)
	}
}

func TestYamlReaderTheFinding(t *testing.T) {
	text := strings.Join([]string{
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
	}, "\n")
	for name, parse := range map[string]func(string) (interface{}, error){
		"YamlParse":      som.YamlParse,
		"YamlParseTyped": som.YamlParseTyped,
	} {
		v, err := parse(text)
		se := yamlSyntaxError(err)
		if se == nil {
			t.Fatalf("YR-3 %s refused, not truncated: got value %v, error %v", name, v, err)
		}
		if se.Line != 6 {
			t.Errorf("YR-3 %s the unindented line: %d", name, se.Line)
		}
	}
}

func TestYamlReaderLongLineCut(t *testing.T) {
	long := strings.Repeat("é", 100)
	_, err := som.YamlParse("a: 1\n" + long + "\n")
	se := yamlSyntaxError(err)
	if se == nil {
		t.Fatalf("refused: %v", err)
	}
	want := "line 2 cannot be read: a mapping entry needs a key: " + strings.Repeat("é", 79) + "…"
	if se.Message != want {
		t.Errorf("message: %q", se.Message)
	}
}

func TestYamlReaderDecode(t *testing.T) {
	// The text is read before the tree is used: a tree of no document does.
	text := strings.Join([]string{"version: 2", "document:", "  X x:", "    a: |2-", "      one", "stray", ""}, "\n")
	contents, err := som.DecodeYaml(text, &som.SomMetaTree{})
	var fe *som.SpecYamlFormatException
	if yamlSyntaxError(err) == nil && !errors.As(err, &fe) {
		t.Fatalf("YR-4 DecodeYaml refuses: got contents %v, error %v", contents, err)
	}
}

func TestYamlReaderWellFormed(t *testing.T) {
	text := strings.Join([]string{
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
	}, "\n")
	v, err := som.YamlParse(text)
	if err != nil {
		t.Fatalf("YR-5 reads: %v", err)
	}
	got, _ := json.Marshal(yamlPlain(v))
	want := `{"a":{"b":"one\n\ntwo","c":"plain"},"d":"last","list":[{"x":1,"y":2},"z"]}`
	if string(got) != want {
		t.Errorf("YR-5 reads: %s", got)
	}
	empty, err := som.YamlParse("")
	if err != nil {
		t.Fatalf("YR-5 empty text: %v", err)
	}
	if got, _ := json.Marshal(yamlPlain(empty)); string(got) != "{}" {
		t.Errorf("YR-5 empty text: %s", got)
	}
}

// yamlPlain is v with every *YamlMap a map[string]interface{}, for
// encoding/json.
func yamlPlain(v interface{}) interface{} {
	switch x := v.(type) {
	case *som.YamlMap:
		out := map[string]interface{}{}
		for _, k := range x.Keys() {
			out[k] = yamlPlain(x.GetOr(k))
		}
		return out
	case []interface{}:
		out := make([]interface{}, len(x))
		for i, e := range x {
			out[i] = yamlPlain(e)
		}
		return out
	default:
		return v
	}
}
