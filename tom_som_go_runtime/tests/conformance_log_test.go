package tests

// The helpers of the case runners that write a golden log (embedded_cases,
// release_mark_cases, change_write_cases): the ordered JSON data model of the
// outcomes, the log's field forms, and the check of a log against the
// committed `go.log` and, byte for byte, the Dart reference's `dart.log`.

import (
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// clObj is an ordered JSON object of the key/value pairs kv.
func clObj(kv ...interface{}) *som.YamlMap {
	m := som.NewYamlMap()
	for i := 0; i+1 < len(kv); i += 2 {
		m.Set(kv[i].(string), kv[i+1])
	}
	return m
}

// clText is v as compact JSON, keys in order.
func clText(v interface{}) string { return som.SpecJSONEncode(v) }

// clStrs is items as a JSON list.
func clStrs(items []string) []interface{} {
	out := make([]interface{}, len(items))
	for i, s := range items {
		out[i] = s
	}
	return out
}

// clOptStr is s, or JSON null when ok is false.
func clOptStr(s string, ok bool) interface{} {
	if !ok {
		return nil
	}
	return s
}

// clPtr is *s, or JSON null for nil.
func clPtr(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

// clOptInt is n, or JSON null for 0.
func clOptInt(n int) interface{} {
	if n == 0 {
		return nil
	}
	return n
}

// clGet is the member k of the object v; nil when v is none or lacks it.
func clGet(v interface{}, k string) interface{} {
	if m, ok := v.(*som.YamlMap); ok {
		return m.GetOr(k)
	}
	return nil
}

// clHas reports whether the object v holds the member k.
func clHas(v interface{}, k string) bool {
	m, ok := v.(*som.YamlMap)
	return ok && m.Has(k)
}

// clStr is the string member k of v; "" when absent.
func clStr(v interface{}, k string) string {
	s, _ := clGet(v, k).(string)
	return s
}

// clStrOpt is the string member k of v and whether it is one.
func clStrOpt(v interface{}, k string) (string, bool) {
	s, ok := clGet(v, k).(string)
	return s, ok
}

// clBool is the boolean member k of v; false when absent.
func clBool(v interface{}, k string) bool {
	b, _ := clGet(v, k).(bool)
	return b
}

// clInt is the integer member k of v.
func clInt(v interface{}, k string) int {
	switch n := clGet(v, k).(type) {
	case int:
		return n
	case float64:
		return int(n)
	}
	return 0
}

// clList is v as a list; nil when it is none.
func clList(v interface{}) []interface{} {
	l, _ := v.([]interface{})
	return l
}

// clStrList is the list v as strings (a non-string item as its JSON text).
func clStrList(v interface{}) []string {
	var out []string
	for _, x := range clList(v) {
		if s, ok := x.(string); ok {
			out = append(out, s)
		} else {
			out = append(out, clText(x))
		}
	}
	return out
}

// clIsNull reports whether v is JSON null (or absent).
func clIsNull(v interface{}) bool { return v == nil }

// clSame reports whether a and b are the same JSON value, key order aside
// and numbers compared by value.
func clSame(a, b interface{}) bool {
	num := func(v interface{}) (float64, bool) {
		switch n := v.(type) {
		case int:
			return float64(n), true
		case int64:
			return float64(n), true
		case float64:
			return n, true
		}
		return 0, false
	}
	if x, ok := num(a); ok {
		y, ok := num(b)
		return ok && x == y
	}
	if _, ok := num(b); ok {
		return false
	}
	switch ta := a.(type) {
	case nil:
		return b == nil
	case *som.YamlMap:
		tb, ok := b.(*som.YamlMap)
		if !ok || ta.Len() != tb.Len() {
			return false
		}
		for _, k := range ta.Keys() {
			v, ok := tb.Get(k)
			if !ok || !clSame(ta.GetOr(k), v) {
				return false
			}
		}
		return true
	case []interface{}:
		tb, ok := b.([]interface{})
		if !ok || len(ta) != len(tb) {
			return false
		}
		for i := range ta {
			if !clSame(ta[i], tb[i]) {
				return false
			}
		}
		return true
	}
	return a == b
}

// clEsc is s with `\`, line breaks, carriage returns and tabs escaped, as a
// log field holds text.
func clEsc(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		switch s[i] {
		case '\\':
			b.WriteString(`\\`)
		case '\n':
			b.WriteString(`\n`)
		case '\r':
			b.WriteString(`\r`)
		case '\t':
			b.WriteString(`\t`)
		default:
			b.WriteByte(s[i])
		}
	}
	return b.String()
}

// clDart is v as Dart's string interpolation prints it: a string as itself,
// null, a boolean, anything else as compact JSON.
func clDart(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case bool:
		return strconv.FormatBool(t)
	}
	return clText(v)
}

// clOpt is v as a log field: `-` for null, else clDart escaped.
func clOpt(v interface{}) string {
	if v == nil {
		return "-"
	}
	return clEsc(clDart(v))
}

// clReadCases reads the corpus file name with its key order kept.
func clReadCases(t *testing.T, name string) *som.YamlMap {
	v, err := som.SpecDecodeJSON(readCorpus(t, name))
	if err != nil {
		t.Fatalf("parse corpus %s: %v", name, err)
	}
	m, ok := v.(*som.YamlMap)
	if !ok {
		t.Fatalf("corpus %s holds no object", name)
	}
	return m
}

// clLoadModel loads the corpus model name.
func clLoadModel(t *testing.T, name string) *som.SpecModel {
	m, err := som.SpecModelFromJSON([]byte(readCorpus(t, name)))
	if err != nil {
		t.Fatalf("load model %s: %v", name, err)
	}
	return m
}

// clFirstDiff names the first line where actual and expected differ.
func clFirstDiff(actual, expected string) string {
	a := strings.Split(actual, "\n")
	e := strings.Split(expected, "\n")
	n := len(a)
	if len(e) > n {
		n = len(e)
	}
	for i := 0; i < n; i++ {
		x, y := "<EOF>", "<EOF>"
		if i < len(a) {
			x = a[i]
		}
		if i < len(e) {
			y = e[i]
		}
		if x != y {
			return "first diff at line " + strconv.Itoa(i+1) + ": got " + strconv.Quote(x) +
				" want " + strconv.Quote(y)
		}
	}
	return ""
}

// clCheckLog checks log against golden/<dir>/go.log and golden/<dir>/dart.log;
// the environment variable update set to 1 rewrites go.log first.
func clCheckLog(c *checker, prefix, dir, log, update string) {
	golden := filepath.Join(corpusRel, "..", "golden", dir)
	own := filepath.Join(golden, "go.log")
	if os.Getenv(update) == "1" {
		_ = os.MkdirAll(golden, 0o755)
		if err := os.WriteFile(own, []byte(log), 0o644); err != nil {
			c.check(prefix+".log written", false, err.Error())
		}
	}
	mine, err := os.ReadFile(own)
	if err != nil {
		c.check(prefix+".log == golden/"+dir+"/go.log", false, "go.log is missing ("+update+"=1 writes it)")
	} else {
		c.check(prefix+".log == golden/"+dir+"/go.log", string(mine) == log, clFirstDiff(log, string(mine)))
	}
	dart, err := os.ReadFile(filepath.Join(golden, "dart.log"))
	if err != nil {
		c.check(prefix+".log == golden/"+dir+"/dart.log", false, "dart.log is missing")
	} else {
		c.check(prefix+".log == golden/"+dir+"/dart.log", string(dart) == log, clFirstDiff(log, string(dart)))
	}
}
