// Package tests runs the shared-corpus conformance suite against the Go generic
// runtime (tom_som_go_runtime).
//
// It loads the language-agnostic conformance corpus produced from the Dart
// reference (`tom_som_conformance/corpus`) and asserts the Go port reproduces
// every golden byte-for-byte and matches every behavioural case:
//
//   - model meta-data loads (root + class structure);
//   - state.json loads and re-serialises identically;
//   - hierarchical YAML encode (v2, tree-based) == expected.tomspecs.yaml
//     (byte-for-byte);
//   - YAML decode → memory equals state.json, and → encode is byte-stable +
//     preserves the stamp;
//   - the YAML reader reads every line of a text or refuses it
//     (yaml_reader_cases.json);
//   - the SOM §4.2/§21 editability contract (classification + refusal message);
//   - reflection resolution cases;
//   - validation cases;
//   - the imperative operations script;
//   - the generic editor script (YRD7);
//   - the SOM §14 DocSpecs tier (one case per violation rule);
//   - embedded YAML sections, the DocSpecs side (embedded_cases.json:
//     conformance_embedded_test.go);
//   - the portable text-pattern subset (match spans + compile rejections);
//   - the query surface (match lists, cursor laziness, the projection walk);
//   - the Phase-4 CodeSpecs extract generator (routing verdicts, the per-area
//     YAML/Markdown goldens, the verbatim-copy guard, `ROUTE-TOTAL`);
//   - the Phase-4 Stage-A gate (CodeSpecsGate, checks A1–A5);
//   - reading extracts and the gate record back (the byte-stable extract read,
//     the gate record's shape checks, scoping a tree of extracts);
//   - the constrained node-creation gate (per-code rejections + the script);
//   - the Markdown load/apply operations (SpecDocumentFromMarkdown,
//     ApplyMarkdownResult);
//   - the DocSpecs section-body replacement (DocSpecsReplaceSectionBody);
//   - assembling one document from fragments (AssembleSpecDocuments);
//   - review annotations (SpecReviewAnnotations, SOM §11.9);
//   - stripped renditions and the merge back of an edited one (SOM §11.10:
//     strip_cases.json, strip_merge_cases.json);
//   - the section-link readers and the place / filter grammar
//     (link_reader_cases.json), the link checks of one document
//     (link_validation_cases.json) and the typed values and headlines under
//     review (the typedCases of inline_mark_cases.json /
//     change_mark_cases.json), `tom_specs_model_rules.md` §9.7
//     (conformance_links_test.go).
//
// `go test ./tests/` is the native runner; exit 0 == all green.
package tests

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"strconv"
	"strings"
	"testing"
	"time"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const corpusRel = "../../tom_som_conformance/corpus"
const modelVersion = "1.0"

type checker struct {
	t      *testing.T
	passed int
	failed []string
}

func (c *checker) check(name string, cond bool, detail string) {
	if cond {
		c.passed++
		return
	}
	if detail != "" {
		c.failed = append(c.failed, name+": "+detail)
	} else {
		c.failed = append(c.failed, name)
	}
}

func (c *checker) finish() {
	total := c.passed + len(c.failed)
	if len(c.failed) > 0 {
		for _, f := range c.failed {
			c.t.Errorf("  - %s", f)
		}
		c.t.Fatalf("FAIL: %d/%d checks failed", len(c.failed), total)
	}
	c.t.Logf("OK: %d checks passed", total)
}

func readCorpus(t *testing.T, name string) string {
	b, err := os.ReadFile(filepath.Join(corpusRel, name))
	if err != nil {
		t.Fatalf("read corpus %s: %v", name, err)
	}
	return string(b)
}

func readJSON(t *testing.T, name string, v interface{}) {
	if err := json.Unmarshal([]byte(readCorpus(t, name)), v); err != nil {
		t.Fatalf("parse corpus %s: %v", name, err)
	}
}

func canonJSON(t *testing.T, v interface{}) string {
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatalf("marshal: %v", err)
	}
	return string(b)
}

func loadModel(t *testing.T) *som.SpecModel {
	m, err := som.SpecModelFromJSON([]byte(readCorpus(t, "model.meta.json")))
	if err != nil {
		t.Fatalf("load model: %v", err)
	}
	return m
}

func docFromState(state *som.DocumentJson) *som.SpecDocument {
	doc := som.NewSpecDocument()
	doc.LoadJSON(state)
	return doc
}

func byteDiff(label, actual, expected string) string {
	if actual == expected {
		return ""
	}
	aLines := splitLines(actual)
	eLines := splitLines(expected)
	max := len(aLines)
	if len(eLines) > max {
		max = len(eLines)
	}
	for idx := 0; idx < max; idx++ {
		a, e := "<EOF>", "<EOF>"
		if idx < len(aLines) {
			a = aLines[idx]
		}
		if idx < len(eLines) {
			e = eLines[idx]
		}
		if a != e {
			return label + ": first diff at line " + itoa(idx+1) + ": got " + quote(a) + " want " + quote(e)
		}
	}
	return label + ": differ (len got " + itoa(len(actual)) + " want " + itoa(len(expected)) + ")"
}

func splitLines(s string) []string {
	var out []string
	cur := ""
	for _, r := range s {
		if r == '\n' {
			out = append(out, cur)
			cur = ""
		} else {
			cur += string(r)
		}
	}
	out = append(out, cur)
	return out
}

func quote(s string) string {
	b, _ := json.Marshal(s)
	return string(b)
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	neg := n < 0
	if neg {
		n = -n
	}
	var buf [20]byte
	i := len(buf)
	for n > 0 {
		i--
		buf[i] = byte('0' + n%10)
		n /= 10
	}
	if neg {
		i--
		buf[i] = '-'
	}
	return string(buf[i:])
}

func optName(s string) string {
	if s == "" {
		return "<nil>"
	}
	return s
}

func TestConformance(t *testing.T) {
	if st, err := os.Stat(corpusRel); err != nil || !st.IsDir() {
		t.Fatalf("corpus not found at %s", corpusRel)
	}
	c := &checker{t: t}
	model := loadModel(t)

	tree, err := som.BuildSomMetaTree(model, "")
	if err != nil {
		t.Fatalf("BuildSomMetaTree: %v", err)
	}

	testModelMeta(c, model)
	testStamp(c, t, model)
	testEditability(c, t)
	testStateRoundTrip(c, t)
	testYamlEncode(c, t, tree)
	testYamlDecodeRoundTrip(c, t, tree)
	testYamlReview(c, t, model, tree)
	testYamlReader(c, t, model)
	testMarkdownExport(c, t, model)
	testMarkdownRoundTrip(c, t, model)
	testMarkdownMemoryLanding(c, t, model)
	testMarkdownImportRejections(c, t, model)
	testMarkdownApply(c, t, model)
	testReflection(c, t, model)
	testValidation(c, t, model)
	testOperations(c, t)
	testEditor(c, t, model)
	testDeprecatedFields(c, t)
	testPreambleProse(c, t)
	testSectionId(c, t)
	testSchemaId(c, t)
	testSerializationOrder(c, t)
	testDocSpecs(c, t)
	testEmbedded(c, t)
	testNotation(c, t)
	testStripCases(c, t, model)
	testStripMergeCases(c, t, model)
	testDocSpecsReplace(c, t)
	testDocSpecsPaths(c, t, model)
	testAssembly(c, t)
	testListMove(c, t, model)
	testPattern(c, t)
	testQuery(c, t, model)
	testProjection(c, t, model)
	testCodeSpecsExtract(c, t, model)
	testCodeSpecsRecords(c, t)
	testCodeSpecsGate(c, t)
	testCursor(c, t, model)
	testNodeCreation(c, t, model)
	testNodeCreationScript(c, t, model)
	testAnnotations(c, t, model, tree)
	testTeamAnnotations(c, t, model, tree)
	testReviewMerge(c, t, model)
	testReviewForm(c, t, model, tree)
	testInlineMarks(c, t, model, tree)
	testChangeMarks(c, t, model, tree)
	testAnswers(c, t, model)
	testValueMarkdown(c, t, model)
	testGenerationUnits(c, t, model)
	testTypedValues(c, t)
	testImpactWalk(c, t)
	testLinkReaders(c, t)
	testLinkValidation(c, t)
	setModelCache := &setModels{t: t}
	testDeriveFields(c, t)
	testDocumentSet(c, t, setModelCache)
	testPrefillBackfill(c, t, setModelCache)
	testLinkRendition(c, t, setModelCache)
	testSetRendition(c, t, setModelCache)
	testRenditionSchemaTier(c, t, setModelCache)

	c.finish()
}

func testModelMeta(c *checker, model *som.SpecModel) {
	root := model.Roots[0]
	c.check("model.root.sectionId", root.SectionID == "DEMO", root.SectionID)
	c.check("model.root.type", root.Type == "Demo", root.Type)
	c.check("model.classCount", len(model.Classes) == 20, itoa(len(model.Classes)))
	demo := model.ClassNamed("Demo")
	c.check("model.Demo.found", demo != nil, "")
	if demo != nil {
		var names []string
		for _, f := range demo.Fields {
			names = append(names, f.Name)
		}
		want := []string{"title", "summary", "priority", "count", "ratio", "score", "details", "items", "refs", "cards", "meta", "control", "notes", "mixed", "registry", "deliverables"}
		c.check("model.Demo.fields", sliceEq(names, want), join(names))
	}
}

// stampCaseTable mirrors corpus/stamp_cases.json — the cross-language stamp
// contract. Ages are whole seconds and thresholds whole days so the table
// carries no language's duration type.
type stampCaseTable struct {
	DefaultMaxAgeDays int `json:"defaultMaxAgeDays"`
	Cases             []struct {
		Name   string          `json:"name"`
		Model  json.RawMessage `json:"model"`
		Expect struct {
			GeneratedAtEpochSeconds *int64  `json:"generatedAtEpochSeconds"`
			MetaSchemaVersion       *int    `json:"metaSchemaVersion"`
			ClassCount              *int    `json:"classCount"`
			RootCount               *int    `json:"rootCount"`
			ContainerRoot           *string `json:"containerRoot"`
			ActualClassCount        int     `json:"actualClassCount"`
			ActualRootCount         int     `json:"actualRootCount"`
		} `json:"expect"`
		Check struct {
			NowEpochSeconds     int64    `json:"nowEpochSeconds"`
			MaxAgeDays          int      `json:"maxAgeDays"`
			AgeSeconds          *int64   `json:"ageSeconds"`
			IsAged              bool     `json:"isAged"`
			ClassCountDisagrees bool     `json:"classCountDisagrees"`
			RootCountDisagrees  bool     `json:"rootCountDisagrees"`
			CountsDisagree      bool     `json:"countsDisagree"`
			IsStale             bool     `json:"isStale"`
			Warnings            []string `json:"warnings"`
		} `json:"check"`
	} `json:"cases"`
}

// testStamp asserts the generation stamp: the five keys the exporter writes,
// and the staleness verdict every runtime must reach from the same input.
func testStamp(c *checker, t *testing.T, model *som.SpecModel) {
	// The shared model fixture carries the stamp, minus containerRoot (it is a
	// single synthetic document with no container class).
	c.check("stamp.meta.generatedAt",
		model.GeneratedAt != nil && model.GeneratedAt.Unix() == 1784534400, "")
	c.check("stamp.meta.metaSchemaVersion",
		model.MetaSchemaVersion != nil && *model.MetaSchemaVersion == 1, "")
	c.check("stamp.meta.classCount",
		model.ClassCount != nil && *model.ClassCount == len(model.Classes), "")
	c.check("stamp.meta.rootCount",
		model.RootCount != nil && *model.RootCount == len(model.Roots), "")
	c.check("stamp.meta.containerRoot", model.ContainerRoot == "", model.ContainerRoot)

	var table stampCaseTable
	readJSON(t, "stamp_cases.json", &table)
	c.check("stamp.defaultMaxAgeDays",
		int64(table.DefaultMaxAgeDays) == int64(som.DefaultMaxSnapshotAge/(24*time.Hour)), "")
	for _, kase := range table.Cases {
		name := kase.Name
		loaded, err := som.SpecModelFromJSON(kase.Model)
		if err != nil {
			t.Fatalf("stamp case %s: %v", name, err)
		}
		want := kase.Expect
		var gotEpoch *int64
		if loaded.GeneratedAt != nil {
			e := loaded.GeneratedAt.Unix()
			gotEpoch = &e
		}
		c.check("stamp["+name+"].generatedAt", eqInt64Ptr(gotEpoch, want.GeneratedAtEpochSeconds), "")
		c.check("stamp["+name+"].metaSchemaVersion",
			eqIntPtr(loaded.MetaSchemaVersion, want.MetaSchemaVersion), "")
		c.check("stamp["+name+"].classCount", eqIntPtr(loaded.ClassCount, want.ClassCount), "")
		c.check("stamp["+name+"].rootCount", eqIntPtr(loaded.RootCount, want.RootCount), "")
		wantContainer := ""
		if want.ContainerRoot != nil {
			wantContainer = *want.ContainerRoot
		}
		c.check("stamp["+name+"].containerRoot", loaded.ContainerRoot == wantContainer,
			loaded.ContainerRoot)
		c.check("stamp["+name+"].actualClassCount", len(loaded.Classes) == want.ActualClassCount, "")
		c.check("stamp["+name+"].actualRootCount", len(loaded.Roots) == want.ActualRootCount, "")

		wc := kase.Check
		got := loaded.CheckStamp(
			time.Duration(wc.MaxAgeDays)*24*time.Hour,
			time.Unix(wc.NowEpochSeconds, 0).UTC())
		var ageSeconds *int64
		if got.Age != nil {
			s := int64(*got.Age / time.Second)
			ageSeconds = &s
		}
		c.check("stamp["+name+"].ageSeconds", eqInt64Ptr(ageSeconds, wc.AgeSeconds), "")
		c.check("stamp["+name+"].isAged", got.IsAged() == wc.IsAged, "")
		c.check("stamp["+name+"].classCountDisagrees",
			got.ClassCountDisagrees() == wc.ClassCountDisagrees, "")
		c.check("stamp["+name+"].rootCountDisagrees",
			got.RootCountDisagrees() == wc.RootCountDisagrees, "")
		c.check("stamp["+name+"].countsDisagree", got.CountsDisagree() == wc.CountsDisagree, "")
		c.check("stamp["+name+"].isStale", got.IsStale() == wc.IsStale, "")
		c.check("stamp["+name+"].warnings", sliceEq(got.Warnings(), wc.Warnings),
			join(got.Warnings()))
	}
}

// editabilityCaseTable mirrors corpus/editability_cases.json — the SOM §4.2/§21
// version contract. `documentVersion` and `message` are pointers because the
// corpus spells "no stamp" and "no refusal" as JSON null; Go's facade takes a
// non-nullable string, so a nil stamp maps to "" (the CS4-D2 sentinel).
type editabilityCaseTable struct {
	Cases []struct {
		Name            string  `json:"name"`
		Generated       string  `json:"generated"`
		DocumentVersion *string `json:"documentVersion"`
		Editability     string  `json:"editability"`
		Rejects         bool    `json:"rejects"`
		Message         *string `json:"message"`
		WriteStamp      *string `json:"writeStamp"`
		KeepWriteStamp  *string `json:"keepWriteStamp"`
	} `json:"cases"`
}

// editabilityToken maps a corpus token — spelled as the Dart constant name — to
// the Go port's own spelling.
func editabilityToken(t *testing.T, token string) som.SomEditability {
	switch token {
	case "editable":
		return som.SomEditabilityEditable
	case "readOnlyCrossMajor":
		return som.SomEditabilityReadOnlyCrossMajor
	case "rejectedNewerMinor":
		return som.SomEditabilityRejectedNewerMinor
	case "invalidVersion":
		return som.SomEditabilityInvalidVersion
	}
	t.Fatalf("unknown editability token: %s", token)
	return som.SomEditabilityEditable
}

// testEditability asserts the §4.2/§21 version check. The classifier and the
// check are one rule seen twice — `rejects` is just "the classification is not
// editable" — so asserting both is what makes a port that classifies right and
// refuses wrong fail. The message is pinned because `invalidVersion` is one
// outcome with two causes, and the message is where they separate.
func testEditability(c *checker, t *testing.T) {
	var table editabilityCaseTable
	readJSON(t, "editability_cases.json", &table)
	for _, kase := range table.Cases {
		name := kase.Name
		documentVersion := ""
		if kase.DocumentVersion != nil {
			documentVersion = *kase.DocumentVersion
		}
		want := editabilityToken(t, kase.Editability)
		got := som.SomEditabilityFor(kase.Generated, documentVersion)
		c.check("editability["+name+"].classification", got == want, itoa(int(got)))

		raised := ""
		if err := som.CheckSomModelVersion(kase.Generated, documentVersion); err != nil {
			var ve *som.SomVersionError
			if !errors.As(err, &ve) {
				t.Fatalf("editability case %s: unexpected error type %T", name, err)
			}
			raised = ve.Message
		}
		c.check("editability["+name+"].rejects", (raised != "") == kase.Rejects, optName(raised))
		wantMessage := ""
		if kase.Message != nil {
			wantMessage = *kase.Message
		}
		c.check("editability["+name+"].message", raised == wantMessage, optName(raised))
		// A JSON null ("may not be written") is the Go port's "".
		wantStamp, wantKept := "", ""
		if kase.WriteStamp != nil {
			wantStamp = *kase.WriteStamp
		}
		if kase.KeepWriteStamp != nil {
			wantKept = *kase.KeepWriteStamp
		}
		stamp := som.SomWriteStamp(kase.Generated, documentVersion, false)
		c.check("editability["+name+"].writeStamp", stamp == wantStamp, optName(stamp))
		kept := som.SomWriteStamp(kase.Generated, documentVersion, true)
		c.check("editability["+name+"].keepWriteStamp", kept == wantKept, optName(kept))
	}
}

func eqIntPtr(a, b *int) bool {
	if a == nil || b == nil {
		return a == nil && b == nil
	}
	return *a == *b
}

func eqInt64Ptr(a, b *int64) bool {
	if a == nil || b == nil {
		return a == nil && b == nil
	}
	return *a == *b
}

func testStateRoundTrip(c *checker, t *testing.T) {
	var state som.DocumentJson
	readJSON(t, "state.json", &state)
	doc := docFromState(&state)
	got := canonJSON(t, doc.ToJSON())
	want := canonJSON(t, &state)
	c.check("state.toJson", got == want, "got "+got+" want "+want)
}

func testYamlEncode(c *checker, t *testing.T, tree *som.SomMetaTree) {
	var state som.DocumentJson
	readJSON(t, "state.json", &state)
	doc := docFromState(&state)
	expected := readCorpus(t, "expected.tomspecs.yaml")
	actual, err := som.EncodeYaml(doc, tree, modelVersion)
	if err != nil {
		c.check("yaml.encode", false, err.Error())
		return
	}
	c.check("yaml.encode", actual == expected, byteDiff("yaml.encode", actual, expected))
}

func testYamlDecodeRoundTrip(c *checker, t *testing.T, tree *som.SomMetaTree) {
	expected := readCorpus(t, "expected.tomspecs.yaml")
	contents, err := som.DecodeYaml(expected, tree)
	if err != nil {
		c.check("yaml.decode.stamp", false, err.Error())
		return
	}
	c.check("yaml.decode.stamp", contents.ModelVersion == modelVersion, contents.ModelVersion)

	// The decoded memory equals the canonical state (the hierarchical decode
	// lands the same sparse stores state.json describes).
	var canonical som.DocumentJson
	readJSON(t, "state.json", &canonical)
	got := canonJSON(t, contents.Document.ToJSON())
	want := canonJSON(t, &canonical)
	c.check("yaml.decode.memory", got == want, "got "+got+" want "+want)

	stamp := contents.ModelVersion
	if stamp == "" {
		stamp = modelVersion
	}
	actual, err := som.EncodeYaml(contents.Document, tree, stamp)
	if err != nil {
		c.check("yaml.decode.reencode", false, err.Error())
		return
	}
	c.check("yaml.decode.reencode", actual == expected, byteDiff("yaml.decode.reencode", actual, expected))
}

// yamlReviewCaseTable mirrors corpus/yaml_review_cases.json — the opaque
// `review:` pass: "roundTrip" cases expect the exact re-encoded YAML text,
// "stale" cases the sorted stale review paths after removing removeItems.
type yamlReviewCaseTable struct {
	Cases []struct {
		Name        string          `json:"name"`
		Op          string          `json:"op"`
		Yaml        string          `json:"yaml"`
		RemoveItems []string        `json:"removeItems"`
		Expect      json.RawMessage `json:"expect"`
	} `json:"cases"`
}

// testYamlReview runs each yaml_review_cases.json case exactly like the Dart
// reference's _runYamlReviewCase.
func testYamlReview(c *checker, t *testing.T, model *som.SpecModel, tree *som.SomMetaTree) {
	var table yamlReviewCaseTable
	readJSON(t, "yaml_review_cases.json", &table)
	c.check("yamlReview.cases", len(table.Cases) > 0, "no cases in yaml_review_cases.json")
	for _, rc := range table.Cases {
		tag := "yamlReview[" + rc.Name + "]"
		contents, err := som.DecodeYaml(rc.Yaml, tree)
		if err != nil {
			c.check(tag, false, err.Error())
			continue
		}
		switch rc.Op {
		case "roundTrip":
			var want string
			if err := json.Unmarshal(rc.Expect, &want); err != nil {
				c.check(tag, false, "bad expect: "+err.Error())
				continue
			}
			got, err := som.EncodeYamlWithReview(
				contents.Document, tree, contents.ModelVersion, contents.Review)
			if err != nil {
				c.check(tag, false, err.Error())
				continue
			}
			c.check(tag, got == want, byteDiff(tag, got, want))
		case "stale":
			var want []string
			if err := json.Unmarshal(rc.Expect, &want); err != nil {
				c.check(tag, false, "bad expect: "+err.Error())
				continue
			}
			for _, item := range rc.RemoveItems {
				contents.Document.RemoveListItem(item)
			}
			got := som.StaleReviewPaths(model, contents.Document, contents.Review)
			c.check(tag, sliceEq(got, want), join(got))
		case "typedReview":
			var want interface{}
			if err := json.Unmarshal(rc.Expect, &want); err != nil {
				c.check(tag, false, "bad expect: "+err.Error())
				continue
			}
			got := toGenericJSON(t, typedReview(contents.Review))
			c.check(tag, reflect.DeepEqual(got, want), canonJSON(t, got)+" != "+canonJSON(t, want))
		default:
			c.check(tag, false, "unknown op "+rc.Op)
		}
	}
}

// yamlReaderCaseTable mirrors corpus/yaml_reader_cases.json (tom_specs
// yamlstrict1): the YAML reader reads every line of a text or refuses it.
type yamlReaderCaseTable struct {
	Cases []struct {
		Name     string `json:"name"`
		Kind     string `json:"kind"`
		RootType string `json:"rootType"`
		Text     string `json:"text"`
		Expect   struct {
			Refused bool            `json:"refused"`
			Value   json.RawMessage `json:"value"`
		} `json:"expect"`
	} `json:"cases"`
}

// testYamlReader runs each yaml_reader_cases.json case like the Dart
// reference's group `yaml_reader_cases.json`: a `parse` case reads `text` with
// the runtime's YAML reader, a `decode` case with the document decoder. A
// refused case accepts only a *YamlSyntaxError or a *SpecYamlFormatException,
// never a value; a value case compares the value read as JSON, every scalar a
// string. The line a refusal names is pinned by tests/yaml_test.go.
func testYamlReader(c *checker, t *testing.T, model *som.SpecModel) {
	var table yamlReaderCaseTable
	readJSON(t, "yaml_reader_cases.json", &table)
	c.check("yamlReader.cases", len(table.Cases) > 0, "no cases in yaml_reader_cases.json")
	for _, rc := range table.Cases {
		tag := "yamlReader[" + rc.Name + "]"
		var value interface{}
		var err error
		switch rc.Kind {
		case "parse":
			value, err = som.YamlParse(rc.Text)
		case "decode":
			tree, terr := som.BuildSomMetaTree(model, rc.RootType)
			if terr != nil {
				c.check(tag, false, "BuildSomMetaTree: "+terr.Error())
				continue
			}
			var contents *som.SpecYamlContents
			if contents, err = som.DecodeYaml(rc.Text, tree); err == nil {
				value = contents.Document.ToJSON()
			}
		default:
			c.check(tag, false, "unknown kind "+rc.Kind)
			continue
		}
		if rc.Expect.Refused {
			var se *som.YamlSyntaxError
			var fe *som.SpecYamlFormatException
			switch {
			case err == nil:
				c.check(tag, false, "read a value, expected a refusal")
			case errors.As(err, &se), errors.As(err, &fe):
				c.check(tag, true, "")
			default:
				c.check(tag, false, "refused with another error: "+err.Error())
			}
			continue
		}
		if err != nil {
			c.check(tag, false, err.Error())
			continue
		}
		var want interface{}
		if jerr := json.Unmarshal(rc.Expect.Value, &want); jerr != nil {
			c.check(tag, false, "bad expect: "+jerr.Error())
			continue
		}
		got := toGenericJSON(t, yamlStrings(value))
		c.check(tag, reflect.DeepEqual(got, want), canonJSON(t, got)+" != "+canonJSON(t, want))
	}
}

// yamlStrings is a value of the YAML reader with every mapping a
// map[string]interface{} and every scalar its text, for the JSON comparison of
// yaml_reader_cases.json.
func yamlStrings(v interface{}) interface{} {
	switch x := v.(type) {
	case *som.YamlMap:
		out := map[string]interface{}{}
		for _, k := range x.Keys() {
			out[k] = yamlStrings(x.GetOr(k))
		}
		return out
	case []interface{}:
		out := make([]interface{}, len(x))
		for i, e := range x {
			out[i] = yamlStrings(e)
		}
		return out
	case string:
		return x
	case nil:
		return nil
	default:
		b, _ := json.Marshal(x)
		return string(b)
	}
}

// typedReview is the typed reading of a review value in the corpus's tagged
// form (yaml_review_cases.json, op typedReview): a map as [key, value] pairs
// sorted by key, a list in order, an int as its decimal text, a float as the
// review writer prints it (som.FormatYamlFloat), a string as itself.
func typedReview(v interface{}) interface{} {
	switch x := v.(type) {
	case nil:
		return map[string]interface{}{"type": "null"}
	case *som.YamlMap:
		if x == nil {
			return map[string]interface{}{"type": "null"}
		}
		keys := append([]string(nil), x.Keys()...)
		sort.Strings(keys)
		pairs := []interface{}{}
		for _, k := range keys {
			pairs = append(pairs, []interface{}{k, typedReview(x.GetOr(k))})
		}
		return map[string]interface{}{"type": "map", "value": pairs}
	case []interface{}:
		items := []interface{}{}
		for _, it := range x {
			items = append(items, typedReview(it))
		}
		return map[string]interface{}{"type": "list", "value": items}
	case bool:
		return map[string]interface{}{"type": "bool", "value": x}
	case int:
		return map[string]interface{}{"type": "int", "value": strconv.Itoa(x)}
	case int64:
		return map[string]interface{}{"type": "int", "value": strconv.FormatInt(x, 10)}
	case float64:
		return map[string]interface{}{"type": "float", "value": som.FormatYamlFloat(x)}
	case string:
		return map[string]interface{}{"type": "string", "value": x}
	}
	return map[string]interface{}{"type": "unknown"}
}

// --- markdown conformance (SOM §11) -----------------------------------------

// The layout this runtime emits: `tables` (SOM §11.4, §11.5). Its export
// golden is expected.tables.md; expected.tomspecs.md, the `Field:`-line
// layout, is parsed only.
const (
	emittedLayout = "tables"
	exportGolden  = "expected." + emittedLayout + ".md"
)

func testMarkdownExport(c *checker, t *testing.T, model *som.SpecModel) {
	var state som.DocumentJson
	readJSON(t, "state.json", &state)
	doc := docFromState(&state)
	expected := readCorpus(t, exportGolden)
	actual, err := som.NewSpecDocumentMarkdown(model, doc).ExportRoot(model.Roots[0])
	if err != nil {
		c.check("md.export", false, err.Error())
		return
	}
	c.check("md.export", actual == expected, byteDiff("md.export", actual, expected))
}

func testMarkdownRoundTrip(c *checker, t *testing.T, model *som.SpecModel) {
	golden := readCorpus(t, exportGolden)
	var state som.DocumentJson
	readJSON(t, "state.json", &state)
	doc := docFromState(&state)
	parsed := som.NewSpecDocumentMarkdown(model, doc).Parse(golden)
	c.check("md.parse.clean", len(parsed.Rejections) == 0, rejDetail(parsed))
	reDoc := som.NewSpecDocument()
	reDoc.LoadJSON(&som.DocumentJson{
		Content:   parsed.Content,
		Forms:     parsed.Forms,
		Lists:     parsed.Lists,
		Headlines: parsed.Headlines,
		CodeSpecs: parsed.CodeSpecs,
		Units:     parsed.Units,
	})
	// YRD3: the stored item id and stored headline round-trip through md.
	c.check("md.parse.storedId",
		reDoc.ItemSectionIDOr("DEMO/REF-LST-1") == "REF-SPEC",
		reDoc.ItemSectionIDOr("DEMO/REF-LST-1"))
	c.check("md.parse.headline",
		reDoc.HeadlineOr("DEMO/REF-LST-1") == "Reference to the Spec",
		reDoc.HeadlineOr("DEMO/REF-LST-1"))
	actual, err := som.NewSpecDocumentMarkdown(model, reDoc).ExportRoot(model.Roots[0])
	if err != nil {
		c.check("md.parse.reexport", false, err.Error())
		return
	}
	c.check("md.parse.reexport", actual == golden, byteDiff("md.parse.reexport", actual, golden))
}

// Markdown/YAML convergence: parsing either golden (`expected.tables.md`, the
// reading view's tables, and `expected.tomspecs.md`, the `Field:` lines) and
// applying it must reproduce `state.json` (the YAML-route memory) exactly,
// proving both formats converge on one in-memory document (SOM §8).
func testMarkdownMemoryLanding(c *checker, t *testing.T, model *som.SpecModel) {
	var canonical som.DocumentJson
	readJSON(t, "state.json", &canonical)
	want := canonJSON(t, &canonical)
	for _, golden := range []struct{ label, file string }{
		{"tables", exportGolden},
		{"fields", "expected.tomspecs.md"},
	} {
		imported, err := som.SpecDocumentFromMarkdown(readCorpus(t, golden.file), model)
		if err != nil {
			c.check("md.land."+golden.label+".clean", false, err.Error())
			continue
		}
		c.check("md.land."+golden.label+".clean", len(imported.Rejections()) == 0, rejDetail(imported.Result))
		got := canonJSON(t, imported.Document.ToJSON())
		c.check("md.land."+golden.label+".memory", got == want, "got "+got+" want "+want)
	}
}

// markdownApplyCaseTable mirrors corpus/markdown_apply_cases.json — the SOM
// §11.7 load/apply operations: SpecDocumentFromMarkdown into a fresh document,
// and ApplyMarkdownResult as a full overwrite of the covered roots (refused on
// rejections unless allowed). Expect is kept as raw JSON and compared as the
// decoded generic shape, so numbers compare as JSON numbers.
type markdownApplyCaseTable struct {
	// Schema is the DocSpecs schema the readingView cases validate the applied
	// document against, for its `rejectedBlock` findings.
	Schema string `json:"schema"`
	Cases  []struct {
		Name            string            `json:"name"`
		ReadingView     bool              `json:"readingView"`
		Op              string            `json:"op"`
		Base            *som.DocumentJson `json:"base"`
		Markdown        string            `json:"markdown"`
		AllowRejections bool              `json:"allowRejections"`
		Expect          json.RawMessage   `json:"expect"`
	} `json:"cases"`
}

// testMarkdownApply runs each markdown_apply_cases.json case exactly like the
// Dart reference's _runMarkdownApplyCase and deep-compares the outcome record
// {refused, rejectionCount, document} with the case's expectation.
func testMarkdownApply(c *checker, t *testing.T, model *som.SpecModel) {
	var table markdownApplyCaseTable
	readJSON(t, "markdown_apply_cases.json", &table)
	c.check("mdApply.cases", len(table.Cases) > 0, "no cases in markdown_apply_cases.json")
	var schema *som.DocSpecsSchema
	if table.Schema != "" {
		var err error
		if schema, err = som.DocSpecsSchemaFromYamlText(table.Schema); err != nil {
			t.Fatalf("markdown_apply_cases.json schema: %v", err)
		}
	}
	for _, mc := range table.Cases {
		tag := "mdApply[" + mc.Name + "]"
		var got map[string]interface{}
		switch mc.Op {
		case "fromMarkdown":
			imported, err := som.SpecDocumentFromMarkdown(mc.Markdown, model)
			if err != nil {
				c.check(tag, false, err.Error())
				continue
			}
			got = map[string]interface{}{
				"refused":        false,
				"rejectionCount": len(imported.Rejections()),
				"document":       imported.Document.ToJSON(),
			}
		case "apply":
			document := docFromState(mc.Base)
			parsed := som.NewSpecDocumentMarkdown(model, document).Parse(mc.Markdown)
			refused := document.ApplyMarkdownResult(parsed, mc.AllowRejections) != nil
			got = map[string]interface{}{
				"refused":        refused,
				"rejectionCount": len(parsed.Rejections),
				"document":       document.ToJSON(),
			}
			// The validator reports every kept block as `rejectedBlock`
			// (DocSpecs RN-11), with the document path it stands in.
			if mc.ReadingView {
				found, err := som.ValidateSpecDocument(model, document, schema, "Demo")
				if err != nil {
					c.check(tag, false, err.Error())
					continue
				}
				blocks := []interface{}{}
				for _, v := range found {
					if v.Rule == som.DocSpecsRuleRejectedBlock {
						blocks = append(blocks, map[string]interface{}{"line": v.Line, "path": v.Path})
					}
				}
				got["rejectedBlocks"] = blocks
			}
		default:
			c.check(tag, false, "unknown op "+mc.Op)
			continue
		}
		var gotAny, wantAny interface{}
		if err := json.Unmarshal([]byte(canonJSON(t, got)), &gotAny); err != nil {
			t.Fatalf("%s: re-decode: %v", tag, err)
		}
		if err := json.Unmarshal(mc.Expect, &wantAny); err != nil {
			t.Fatalf("%s: decode expect: %v", tag, err)
		}
		c.check(tag, reflect.DeepEqual(gotAny, wantAny),
			"got "+canonJSON(t, gotAny)+" want "+canonJSON(t, wantAny))
	}
}

// markdownImportCaseTable mirrors corpus/markdown_import_cases.json — the SOM
// §11.7 rejection protocol. `Anchor` is a pointer because the corpus spells "no
// anchor" as JSON null while the Go port carries "" as that sentinel.
type markdownImportCaseTable struct {
	Cases []struct {
		Name        string `json:"name"`
		ReadingView bool   `json:"readingView"`
		// ReadableHeader is present on the readable-header cases (nil when
		// absent).
		ReadableHeader json.RawMessage `json:"readableHeader"`
		Markdown       string          `json:"markdown"`
		Rejections     []struct {
			Line    int     `json:"line"`
			Reason  string  `json:"reason"`
			Anchor  *string `json:"anchor"`
			Message string  `json:"message"`
		} `json:"rejections"`
		Document som.DocumentJson `json:"document"`
		// CodeSpecs / Units, when a case names them, are the heading-comment
		// values the parse result holds (read trimmed); nil when absent.
		CodeSpecs map[string]string `json:"codeSpecs"`
		Units     map[string]string `json:"units"`
	} `json:"cases"`
}

// The SOM §11.7 rejection protocol: nothing is silently dropped. Each case
// asserts both halves together — the full (line, reason, anchor, message)
// report *and* the document that still landed. A port that drops an unplaceable
// block fails the first; one that reports it and abandons the rest of the parse
// fails the second.
func testMarkdownImportRejections(c *checker, t *testing.T, model *som.SpecModel) {
	var table markdownImportCaseTable
	readJSON(t, "markdown_import_cases.json", &table)
	for _, kase := range table.Cases {
		name := kase.Name
		parsed := som.NewSpecDocumentMarkdown(model, som.NewSpecDocument()).Parse(kase.Markdown)
		c.check("md.reject["+name+"].count",
			len(parsed.Rejections) == len(kase.Rejections),
			rejDetail(parsed))
		for i, want := range kase.Rejections {
			if i >= len(parsed.Rejections) {
				break
			}
			got := parsed.Rejections[i]
			anchor := ""
			if want.Anchor != nil {
				anchor = *want.Anchor
			}
			tag := "md.reject[" + name + "][" + itoa(i) + "]"
			c.check(tag+".line", got.Line == want.Line, itoa(got.Line))
			c.check(tag+".reason", got.Reason == want.Reason, got.Reason)
			c.check(tag+".anchor", got.Anchor == anchor, got.Anchor)
			c.check(tag+".message", got.Message == want.Message, got.Message)
		}
		landed := som.NewSpecDocument()
		landed.LoadJSON(&som.DocumentJson{
			Content:   parsed.Content,
			Forms:     parsed.Forms,
			Lists:     parsed.Lists,
			Headlines: parsed.Headlines,
		})
		want := kase.Document
		gotJSON := canonJSON(t, landed.ToJSON())
		wantJSON := canonJSON(t, &want)
		c.check("md.reject["+name+"].landed", gotJSON == wantJSON,
			"got "+gotJSON+" want "+wantJSON)
		// A case naming the readable header holds it (SOM §11.1); null is none.
		if kase.ReadableHeader != nil {
			var want *string
			if err := json.Unmarshal(kase.ReadableHeader, &want); err != nil {
				t.Fatalf("md.reject[%s]: readableHeader: %v", name, err)
			}
			w := ""
			if want != nil {
				w = *want
			}
			c.check("md.reject["+name+"].readableHeader", parsed.ReadableHeader == w,
				"got "+strconv.Quote(parsed.ReadableHeader))
		}
		// A case naming heading-comment values holds them too (read trimmed).
		for _, kv := range []struct {
			key       string
			got, want map[string]string
		}{
			{"codeSpecs", parsed.CodeSpecs, kase.CodeSpecs},
			{"units", parsed.Units, kase.Units},
		} {
			if kv.want == nil {
				continue
			}
			got := kv.got
			if got == nil {
				got = map[string]string{}
			}
			g, w := canonJSON(t, got), canonJSON(t, kv.want)
			c.check("md.reject["+name+"]."+kv.key, g == w, "got "+g+" want "+w)
		}
	}
}

func rejDetail(r *som.SpecMarkdownResult) string {
	out := ""
	for i, rej := range r.Rejections {
		if i > 0 {
			out += "; "
		}
		out += rej.String()
	}
	return out
}

type reflCase struct {
	Path        string  `json:"path"`
	Resolves    bool    `json:"resolves"`
	Kind        string  `json:"kind"`
	Field       *string `json:"field"`
	TargetClass *string `json:"targetClass"`
	IsValueLeaf bool    `json:"isValueLeaf"`
}

func testReflection(c *checker, t *testing.T, model *som.SpecModel) {
	refl := som.NewSpecReflection(model)
	var cases []reflCase
	readJSON(t, "reflection_cases.json", &cases)
	for _, cc := range cases {
		res := refl.Resolve(cc.Path)
		if !cc.Resolves {
			c.check("reflect["+cc.Path+"].none", res == nil, "expected no resolution")
			continue
		}
		if res == nil {
			c.check("reflect["+cc.Path+"].some", false, "expected resolution, got nil")
			continue
		}
		c.check("reflect["+cc.Path+"].kind", res.Kind == cc.Kind, res.Kind+" != "+cc.Kind)
		fieldName := ""
		if res.Field != nil {
			fieldName = res.Field.Name
		}
		c.check("reflect["+cc.Path+"].field", optEq(fieldName, cc.Field), optName(fieldName)+" != "+optStr(cc.Field))
		target := ""
		if res.TargetClass != nil {
			target = res.TargetClass.Name
		}
		c.check("reflect["+cc.Path+"].target", optEq(target, cc.TargetClass), optName(target)+" != "+optStr(cc.TargetClass))
		c.check("reflect["+cc.Path+"].leaf", res.IsValueLeaf() == cc.IsValueLeaf, "")
	}
}

type valCase struct {
	Name string `json:"name"`
	// Model names another corpus model file the case is validated with
	// ("" for `model.meta.json`).
	Model  string           `json:"model"`
	State  som.DocumentJson `json:"state"`
	Errors []struct {
		Path string `json:"path"`
		Code string `json:"code"`
	} `json:"errors"`
}

func testValidation(c *checker, t *testing.T, model *som.SpecModel) {
	var cases []valCase
	readJSON(t, "validation_cases.json", &cases)
	for _, cc := range cases {
		state := cc.State
		doc := docFromState(&state)
		// A case naming another corpus model (`model`) is validated with it.
		m := model
		if cc.Model != "" {
			loaded, err := som.SpecModelFromJSON([]byte(readCorpus(t, cc.Model)))
			if err != nil {
				t.Fatalf("validate[%s]: model %s: %v", cc.Name, cc.Model, err)
			}
			m = loaded
		}
		errs := som.ValidateDocument(m, doc)
		var got [][2]string
		for _, e := range errs {
			got = append(got, [2]string{e.Path, e.Code})
		}
		var want [][2]string
		for _, e := range cc.Errors {
			want = append(want, [2]string{e.Path, e.Code})
		}
		c.check("validate["+cc.Name+"]", pairsEq(got, want), canonJSON(t, got)+" != "+canonJSON(t, want))
	}
}

// --- DocSpecs-tier conformance (SOM §14) ------------------------------------

type docSpecsViolationCase struct {
	Rule string `json:"rule"`
	// SectionID is null in the corpus when the violation has no section to
	// point at; Go's zero value "" is this port's stand-in for that null, which
	// is what the runtime itself emits.
	SectionID string `json:"sectionId"`
	Line      int    `json:"line"`
}

type docSpecsCase struct {
	Name        string                  `json:"name"`
	ReadingView bool                    `json:"readingView"`
	TomSpecs    bool                    `json:"tomSpecs"`
	Markdown    string                  `json:"markdown"`
	Violations  []docSpecsViolationCase `json:"violations"`
}

// testDocSpecs replays the shared DocSpecs corpus: one schema, one case per
// §14 rule. Matching the Dart reference's rule/sectionId/line triples is what
// proves this port *implements* each rule rather than merely declaring its
// name — a rule with no case is invisible, not weakly covered.
func testDocSpecs(c *checker, t *testing.T) {
	schema, err := som.DocSpecsSchemaFromYamlText(readCorpus(t, "docspecs_schema.yaml"))
	if err != nil {
		t.Fatalf("docspecs schema: %v", err)
	}
	c.check("docspecs.schemaWarnings", len(schema.Warnings) == 0, join(schema.Warnings))
	c.check("docspecs.rootSectionId", schema.RootSectionID() == "D00", schema.RootSectionID())

	validator := som.NewDocSpecsValidator(schema)
	// A case flagged `tomSpecs` (the reading notation's TomSpecs-only rules)
	// is validated in TomSpecs mode.
	tomSpecsValidator := som.NewDocSpecsValidatorWithTomSpecs(schema, true)
	var cases []docSpecsCase
	readJSON(t, "docspecs_cases.json", &cases)
	covered := map[string]bool{}
	for _, cc := range cases {
		// The reading view's cases (`readingView`: table forms, list bodies,
		// styled-div headings) run here as in Dart and TypeScript (tspubnondart65).
		var got [][3]string
		use := validator
		if cc.TomSpecs {
			use = tomSpecsValidator
		}
		for _, v := range use.ValidateMarkdown(cc.Markdown) {
			got = append(got, [3]string{v.Rule, v.SectionID, itoa(v.Line)})
		}
		var want [][3]string
		for _, v := range cc.Violations {
			want = append(want, [3]string{v.Rule, v.SectionID, itoa(v.Line)})
			covered[v.Rule] = true
		}
		c.check("docspecs["+cc.Name+"]", triplesEq(got, want),
			canonJSON(t, got)+" != "+canonJSON(t, want))
	}

	// The embedded YAML rules (SOM §11.3 rule 7) are exercised by
	// `embedded_cases.json` (its `docspecs` cases, testEmbedded).
	for _, rule := range embeddedDocSpecsRules(t) {
		covered[rule] = true
	}
	var uncovered []string
	for _, rule := range som.DocSpecsAllRules {
		if !covered[rule] {
			uncovered = append(uncovered, rule)
		}
	}
	c.check("docspecs.ruleCoverage", len(uncovered) == 0, "uncovered: "+join(uncovered))
}

// notationTable mirrors corpus/notation_cases.json: text values with the
// elements and findings ScanNotation reports, and DocSpecs documents with the
// notation rules the validator reports.
type notationTable struct {
	Cases []struct {
		Name     string        `json:"name"`
		Text     string        `json:"text"`
		TomSpecs bool          `json:"tomSpecs"`
		Elements []interface{} `json:"elements"`
		Findings []struct {
			Code     string `json:"code"`
			Severity string `json:"severity"`
			Line     int    `json:"line"`
		} `json:"findings"`
	} `json:"cases"`
	ValidatorCases []struct {
		Name       string                  `json:"name"`
		TomSpecs   bool                    `json:"tomSpecs"`
		Markdown   string                  `json:"markdown"`
		Violations []docSpecsViolationCase `json:"violations"`
	} `json:"validatorCases"`
}

// testNotation runs the reading notation (notation_cases.json): each text
// value scanned with ScanNotation — its elements (UTF-16 start/end,
// line/endLine, source/content, nesting) and findings — and the validator
// cases, the nine notation rules of the embedded DocSpecs validator (DocSpecs
// specification, Reading Notation RN-1 … RN-13).
func testNotation(c *checker, t *testing.T) {
	var table notationTable
	readJSON(t, "notation_cases.json", &table)
	c.check("notation.cases", len(table.Cases) > 0 && len(table.ValidatorCases) > 0,
		"no cases in notation_cases.json")
	codes := map[string]bool{}
	for _, cc := range table.Cases {
		scan := som.ScanNotation(cc.Text, cc.TomSpecs)
		elements := make([]interface{}, 0, len(scan.Elements))
		for _, e := range scan.Elements {
			elements = append(elements, e.ToJSON(cc.Text))
		}
		findings := make([]interface{}, 0, len(scan.Findings))
		for _, f := range scan.Findings {
			findings = append(findings, f.ToJSON())
		}
		wantElements := cc.Elements
		if wantElements == nil {
			wantElements = []interface{}{}
		}
		got, want := canonJSON(t, elements), canonJSON(t, wantElements)
		c.check("notation.scan["+cc.Name+"].elements", got == want, got+" != "+want)
		wantFindings := make([]interface{}, 0, len(cc.Findings))
		for _, f := range cc.Findings {
			wantFindings = append(wantFindings, map[string]interface{}{
				"code": f.Code, "severity": f.Severity, "line": f.Line,
			})
			codes[f.Code] = true
		}
		got, want = canonJSON(t, findings), canonJSON(t, wantFindings)
		c.check("notation.scan["+cc.Name+"].findings", got == want, got+" != "+want)
	}
	var uncovered []string
	for _, code := range som.NotationFindingCodes {
		if !codes[code.String()] {
			uncovered = append(uncovered, code.String())
		}
	}
	c.check("notation.codeCoverage", len(uncovered) == 0, "uncovered: "+join(uncovered))

	schema, err := som.DocSpecsSchemaFromYamlText(readCorpus(t, "docspecs_schema.yaml"))
	if err != nil {
		t.Fatalf("docspecs schema: %v", err)
	}
	for _, cc := range table.ValidatorCases {
		validator := som.NewDocSpecsValidatorWithTomSpecs(schema, cc.TomSpecs)
		var got [][3]string
		for _, v := range validator.ValidateMarkdown(cc.Markdown) {
			got = append(got, [3]string{v.Rule, v.SectionID, itoa(v.Line)})
		}
		var want [][3]string
		for _, v := range cc.Violations {
			want = append(want, [3]string{v.Rule, v.SectionID, itoa(v.Line)})
		}
		c.check("notation.validate["+cc.Name+"]", triplesEq(got, want),
			canonJSON(t, got)+" != "+canonJSON(t, want))
	}
}

// docSpecsPathTable mirrors corpus/docspecs_path_cases.json: a DocSpecs
// schema and SOM documents whose rendition heading map and path-bound schema
// findings every port must agree on (SOM §14).
type docSpecsPathTable struct {
	Schema string `json:"schema"`
	Cases  []struct {
		Name         string            `json:"name"`
		RootType     string            `json:"rootType"`
		State        som.DocumentJson  `json:"state"`
		HeadingPaths map[string]string `json:"headingPaths"`
		Violations   []struct {
			Rule      string  `json:"rule"`
			Line      int     `json:"line"`
			SectionID *string `json:"sectionId"`
			Path      *string `json:"path"`
		} `json:"violations"`
	} `json:"cases"`
}

// testDocSpecsPaths asserts ToMarkdownWithMap's heading map and that
// ValidateSpecDocument binds each finding to its document path.
func testDocSpecsPaths(c *checker, t *testing.T, model *som.SpecModel) {
	var table docSpecsPathTable
	readJSON(t, "docspecs_path_cases.json", &table)
	c.check("docspecsPaths.cases", len(table.Cases) > 0, "no cases in docspecs_path_cases.json")
	schema, err := som.DocSpecsSchemaFromYamlText(table.Schema)
	if err != nil {
		t.Fatalf("docspecs_path_cases schema: %v", err)
	}
	optStr := func(s string) *string {
		if s == "" {
			return nil
		}
		return &s
	}
	type row struct {
		Rule      string  `json:"rule"`
		Line      int     `json:"line"`
		SectionID *string `json:"sectionId"`
		Path      *string `json:"path"`
	}
	for _, cc := range table.Cases {
		state := cc.State
		doc := docFromState(&state)
		rendition, err := doc.ToMarkdownWithMap(model, cc.RootType)
		if err != nil {
			c.check("docspecsPaths["+cc.Name+"].render", false, err.Error())
			continue
		}
		gotMap := map[string]string{}
		for line, path := range rendition.HeadingPaths {
			gotMap[itoa(line)] = path
		}
		got, want := canonJSON(t, gotMap), canonJSON(t, cc.HeadingPaths)
		c.check("docspecsPaths["+cc.Name+"].headingPaths", got == want, got+" != "+want)

		violations, err := som.ValidateSpecDocument(model, doc, schema, cc.RootType)
		if err != nil {
			c.check("docspecsPaths["+cc.Name+"].validate", false, err.Error())
			continue
		}
		gotRows := []row{}
		for _, v := range violations {
			gotRows = append(gotRows, row{v.Rule, v.Line, optStr(v.SectionID), optStr(v.Path)})
		}
		wantRows := []row{}
		for _, v := range cc.Violations {
			wantRows = append(wantRows, row{v.Rule, v.Line, v.SectionID, v.Path})
		}
		got, want = canonJSON(t, gotRows), canonJSON(t, wantRows)
		c.check("docspecsPaths["+cc.Name+"].violations", got == want, got+" != "+want)
	}
}

type opCase struct {
	Op       string          `json:"op"`
	Expect   json.RawMessage `json:"expect"`
	Path     string          `json:"path"`
	Value    string          `json:"value"`
	Field    string          `json:"field"`
	ListPath string          `json:"listPath"`
	Prefix   string          `json:"prefix"`
	ItemPath string          `json:"itemPath"`
}

func testOperations(c *checker, t *testing.T) {
	doc := som.NewSpecDocument()
	var cases []opCase
	readJSON(t, "operations_cases.json", &cases)
	for n, op := range cases {
		tag := "op[" + itoa(n) + "]." + op.Op
		switch op.Op {
		case "isEmpty":
			var exp bool
			json.Unmarshal(op.Expect, &exp)
			c.check(tag, doc.IsEmpty() == exp, "")
		case "setContent":
			doc.SetContent(op.Path, op.Value)
		case "content":
			var exp *string
			json.Unmarshal(op.Expect, &exp)
			val, ok := doc.Content(op.Path)
			if exp == nil {
				c.check(tag, !ok, "expected unset")
			} else {
				c.check(tag, ok && val == *exp, val)
			}
		case "setFormField":
			doc.SetFormField(op.Path, op.Field, op.Value)
		case "formField":
			var exp *string
			json.Unmarshal(op.Expect, &exp)
			val, ok := doc.FormField(op.Path, op.Field)
			if exp == nil {
				c.check(tag, !ok, "expected unset")
			} else {
				c.check(tag, ok && val == *exp, val)
			}
		case "addListItem":
			var exp string
			json.Unmarshal(op.Expect, &exp)
			got := doc.AddListItem(op.ListPath)
			c.check(tag, got == exp, got+" != "+exp)
		case "listItems":
			var exp []string
			json.Unmarshal(op.Expect, &exp)
			c.check(tag, sliceEq(doc.ListItems(op.ListPath), exp), join(doc.ListItems(op.ListPath)))
		case "listItemCount":
			var exp int
			json.Unmarshal(op.Expect, &exp)
			c.check(tag, doc.ListItemCount(op.ListPath) == exp, itoa(doc.ListItemCount(op.ListPath)))
		case "setHeadline":
			doc.SetHeadline(op.Path, op.Value)
		case "headline":
			var exp *string
			json.Unmarshal(op.Expect, &exp)
			val, ok := doc.Headline(op.Path)
			if exp == nil {
				c.check(tag, !ok, "expected unset")
			} else {
				c.check(tag, ok && val == *exp, val)
			}
		case "hasValuesUnder":
			var exp bool
			json.Unmarshal(op.Expect, &exp)
			c.check(tag, doc.HasValuesUnder(op.Prefix) == exp, "")
		case "removeListItem":
			var exp bool
			json.Unmarshal(op.Expect, &exp)
			c.check(tag, doc.RemoveListItem(op.ItemPath) == exp, "")
		default:
			c.check(tag+".unknown", false, op.Op)
		}
	}
}

// --- generic editor conformance (YRD7) --------------------------------------

type editorCase struct {
	Op         string          `json:"op"`
	Path       string          `json:"path"`
	Field      string          `json:"field"`
	ListPath   string          `json:"listPath"`
	ItemPath   string          `json:"itemPath"`
	Prefix     string          `json:"prefix"`
	Month      int             `json:"month"`
	Day        int             `json:"day"`
	ExpectPath string          `json:"expectPath"`
	ExpectID   *string         `json:"expectId"`
	Value      json.RawMessage `json:"value"`
	Expect     json.RawMessage `json:"expect"`
}

// jsonAny decodes a corpus value/expectation into the dynamic shape the editor
// speaks. An absent key and a JSON null both land as nil (the "unset" value).
func jsonAny(t *testing.T, raw json.RawMessage) any {
	if len(raw) == 0 {
		return nil
	}
	var v any
	if err := json.Unmarshal(raw, &v); err != nil {
		t.Fatalf("decode editor value %s: %v", string(raw), err)
	}
	return v
}

func jsonString(t *testing.T, raw json.RawMessage) string {
	var s string
	if len(raw) == 0 {
		return ""
	}
	if err := json.Unmarshal(raw, &s); err != nil {
		t.Fatalf("decode editor string %s: %v", string(raw), err)
	}
	return s
}

func jsonStringPtr(t *testing.T, raw json.RawMessage) *string {
	if len(raw) == 0 {
		return nil
	}
	var s *string
	if err := json.Unmarshal(raw, &s); err != nil {
		t.Fatalf("decode editor string %s: %v", string(raw), err)
	}
	return s
}

// valueEq compares an editor value against a corpus expectation.
//
// encoding/json lands every JSON number in a float64 when the target is `any`,
// while the editor returns the model's own type (an int for an `int` leaf), so
// numbers are compared numerically rather than by dynamic type — the corpus
// pins the *value*, and the store text it produced is pinned separately by the
// rawContent / rawFormField expectations.
func valueEq(got, want any) bool {
	if got == nil || want == nil {
		return got == nil && want == nil
	}
	if gf, ok := asFloat64(got); ok {
		wf, ok := asFloat64(want)
		return ok && gf == wf
	}
	return got == want
}

func asFloat64(v any) (float64, bool) {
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

func str(v any) string {
	b, _ := json.Marshal(v)
	return string(b)
}

// deprecatedFieldCase is one step of deprecated_field_cases.json.
type deprecatedFieldCase struct {
	Op              string          `json:"op"`
	Path            string          `json:"path"`
	Field           string          `json:"field"`
	Value           json.RawMessage `json:"value"`
	Expect          json.RawMessage `json:"expect"`
	MessageContains []string        `json:"messageContains"`
}

// testDeprecatedFields replays deprecated_field_cases.json: the corpus model
// with deprecated form fields, one ordered script on one document. The
// editor refuses a non-empty value for a deprecated field (and writes
// nothing), DeprecatedFieldFindings lists the filled ones, ValidateDocument
// never reports them, and clearing stays allowed.
func testDeprecatedFields(c *checker, t *testing.T) {
	var table struct {
		Model string                `json:"model"`
		Steps []deprecatedFieldCase `json:"steps"`
	}
	readJSON(t, "deprecated_field_cases.json", &table)
	model, err := som.SpecModelFromJSON([]byte(readCorpus(t, table.Model)))
	if err != nil {
		t.Fatalf("load model %s: %v", table.Model, err)
	}
	doc := som.NewSpecDocument()
	ed := som.NewSpecEditorForModel(doc, model)
	for n, s := range table.Steps {
		tag := "deprecatedFields[" + itoa(n) + "]." + s.Op + " " + s.Path + "#" + s.Field
		switch s.Op {
		case "formFieldDeprecated":
			fields, err := ed.FormFields(s.Path)
			var spec *som.FormFieldSpec
			for _, ff := range fields {
				if ff.Name == s.Field {
					spec = ff
				}
			}
			exp := jsonStringPtr(t, s.Expect)
			if err != nil || spec == nil {
				c.check(tag, false, "no such form field")
			} else if exp == nil {
				c.check(tag, spec.Deprecated == "", spec.Deprecated)
			} else {
				c.check(tag, spec.Deprecated == *exp, spec.Deprecated)
			}
		case "setFormValueThrows":
			err := ed.SetFormValue(s.Path, s.Field, jsonAny(t, s.Value))
			if err == nil {
				c.check(tag, false, "expected an error")
				break
			}
			ok := true
			for _, want := range s.MessageContains {
				if !strings.Contains(err.Error(), want) {
					ok = false
				}
			}
			c.check(tag, ok, err.Error())
		case "setFormValue":
			if err := ed.SetFormValue(s.Path, s.Field, jsonAny(t, s.Value)); err != nil {
				c.check(tag, false, err.Error())
			}
		case "setRawFormField":
			doc.SetFormField(s.Path, s.Field, jsonString(t, s.Value))
		case "rawFormField":
			val, ok := doc.FormField(s.Path, s.Field)
			exp := jsonStringPtr(t, s.Expect)
			if exp == nil {
				c.check(tag, !ok, "expected unset, got "+val)
			} else {
				c.check(tag, ok && val == *exp, val)
			}
		case "deprecatedFieldFindings":
			got := []map[string]string{}
			for _, f := range som.DeprecatedFieldFindings(model, doc) {
				got = append(got, map[string]string{
					"path": f.Path, "field": f.Field, "value": f.Value, "reason": f.Reason,
				})
			}
			var exp []map[string]string
			if err := json.Unmarshal(s.Expect, &exp); err != nil {
				t.Fatalf("decode %s expect: %v", tag, err)
			}
			if exp == nil {
				exp = []map[string]string{}
			}
			c.check(tag, canonJSON(t, got) == canonJSON(t, exp), canonJSON(t, got))
		case "validateDocument":
			got := []string{}
			for _, v := range som.ValidateDocument(model, doc) {
				got = append(got, v.String())
			}
			var exp []string
			if err := json.Unmarshal(s.Expect, &exp); err != nil {
				t.Fatalf("decode %s expect: %v", tag, err)
			}
			if exp == nil {
				exp = []string{}
			}
			c.check(tag, sliceEq(got, exp), join(got))
		default:
			c.check(tag+".unknown", false, s.Op)
		}
	}
}

// preambleProseCase is one step of preamble_prose_cases.json.
type preambleProseCase struct {
	Op     string          `json:"op"`
	Path   string          `json:"path"`
	Field  string          `json:"field"`
	Value  json.RawMessage `json:"value"`
	Expect json.RawMessage `json:"expect"`
}

// testPreambleProse replays preamble_prose_cases.json: the corpus model, one
// ordered script on one document. setFormField and setContent write the
// document directly, PreambleProseFindings lists the forms whose preamble
// holds prose once its annotations are left out, and ValidateDocument never
// reports them.
func testPreambleProse(c *checker, t *testing.T) {
	var table struct {
		Model string              `json:"model"`
		Steps []preambleProseCase `json:"steps"`
	}
	readJSON(t, "preamble_prose_cases.json", &table)
	model, err := som.SpecModelFromJSON([]byte(readCorpus(t, table.Model)))
	if err != nil {
		t.Fatalf("load model %s: %v", table.Model, err)
	}
	doc := som.NewSpecDocument()
	for n, s := range table.Steps {
		tag := "preambleProse[" + itoa(n) + "]." + s.Op + " " + s.Path
		switch s.Op {
		case "setFormField":
			doc.SetFormField(s.Path, s.Field, jsonString(t, s.Value))
		case "setContent":
			doc.SetContent(s.Path, jsonString(t, s.Value))
		case "preambleProseFindings":
			got := []map[string]string{}
			for _, f := range som.PreambleProseFindings(model, doc) {
				got = append(got, map[string]string{"path": f.Path, "text": f.Text})
			}
			var exp []map[string]string
			if err := json.Unmarshal(s.Expect, &exp); err != nil {
				t.Fatalf("decode %s expect: %v", tag, err)
			}
			if exp == nil {
				exp = []map[string]string{}
			}
			c.check(tag, canonJSON(t, got) == canonJSON(t, exp), canonJSON(t, got))
		case "validateDocument":
			got := []string{}
			for _, v := range som.ValidateDocument(model, doc) {
				got = append(got, v.String())
			}
			var exp []string
			if err := json.Unmarshal(s.Expect, &exp); err != nil {
				t.Fatalf("decode %s expect: %v", tag, err)
			}
			if exp == nil {
				exp = []string{}
			}
			c.check(tag, sliceEq(got, exp), join(got))
		default:
			c.check(tag+".unknown", false, s.Op)
		}
	}
}

// testEditor replays the shared editor script: YRD7's generic, meta-validated
// modification API (SpecEditor) — typed value/form-field round-trips through
// the shared boundary helpers, enum domain validation, and the structural
// create/clear ops.
//
// The script is stateful and ordered, so it runs start to finish against one
// document; a `*Throws` step only has to fail, and the steps after it are what
// prove it left the document alone.
func testEditor(c *checker, t *testing.T, model *som.SpecModel) {
	doc := som.NewSpecDocument()
	ed := som.NewSpecEditorForModel(doc, model)
	var cases []editorCase
	readJSON(t, "editor_cases.json", &cases)
	for n, s := range cases {
		tag := "editor[" + itoa(n) + "]." + s.Op
		switch s.Op {
		case "setValue":
			if err := ed.SetValue(s.Path, jsonAny(t, s.Value)); err != nil {
				c.check(tag+" "+s.Path, false, err.Error())
			}
		case "value":
			got, err := ed.Value(s.Path)
			c.check(tag+" "+s.Path, err == nil && valueEq(got, jsonAny(t, s.Expect)),
				str(got))
		case "valueThrows":
			_, err := ed.Value(s.Path)
			c.check(tag+" "+s.Path, err != nil, "expected an error")
		case "setValueThrows":
			c.check(tag+" "+s.Path, ed.SetValue(s.Path, jsonAny(t, s.Value)) != nil,
				"expected an error")
		case "setContent": // raw store write (bypasses the typed boundary)
			doc.SetContent(s.Path, jsonString(t, s.Value))
		case "setRawFormField": // raw form write (bypasses the typed boundary)
			doc.SetFormField(s.Path, s.Field, jsonString(t, s.Value))
		case "valueUnreadable":
			// Stored text the declared type cannot read: the typed read refuses
			// it rather than answering nil.
			_, err := ed.Value(s.Path)
			c.check(tag+" "+s.Path, err != nil, "expected an error")
		case "formValueUnreadable":
			_, err := ed.FormValue(s.Path, s.Field)
			c.check(tag+" "+s.Path+"#"+s.Field, err != nil, "expected an error")
		case "rawContent":
			val, ok := doc.Content(s.Path)
			exp := jsonStringPtr(t, s.Expect)
			if exp == nil {
				c.check(tag+" "+s.Path, !ok, "expected unset")
			} else {
				c.check(tag+" "+s.Path, ok && val == *exp, val)
			}
		case "setFormValue":
			if err := ed.SetFormValue(s.Path, s.Field, jsonAny(t, s.Value)); err != nil {
				c.check(tag+" "+s.Path+"#"+s.Field, false, err.Error())
			}
		case "formValue":
			got, err := ed.FormValue(s.Path, s.Field)
			c.check(tag+" "+s.Path+"#"+s.Field,
				err == nil && valueEq(got, jsonAny(t, s.Expect)), str(got))
		case "formValueThrows":
			_, err := ed.FormValue(s.Path, s.Field)
			c.check(tag+" "+s.Path+"#"+s.Field, err != nil, "expected an error")
		case "setFormValueThrows":
			c.check(tag+" "+s.Path+"#"+s.Field,
				ed.SetFormValue(s.Path, s.Field, jsonAny(t, s.Value)) != nil,
				"expected an error")
		case "rawFormField":
			val, ok := doc.FormField(s.Path, s.Field)
			exp := jsonStringPtr(t, s.Expect)
			if exp == nil {
				c.check(tag+" "+s.Path+"#"+s.Field, !ok, "expected unset")
			} else {
				c.check(tag+" "+s.Path+"#"+s.Field, ok && val == *exp, val)
			}
		case "formFieldNames":
			fields, err := ed.FormFields(s.Path)
			var names []string
			for _, ff := range fields {
				names = append(names, ff.Name)
			}
			var exp []string
			json.Unmarshal(s.Expect, &exp)
			c.check(tag+" "+s.Path, err == nil && sliceEq(names, exp), join(names))
		case "formFieldNamesThrows":
			_, err := ed.FormFields(s.Path)
			c.check(tag+" "+s.Path, err != nil, "expected an error")
		case "setHeadline":
			if err := ed.SetHeadline(s.Path, jsonString(t, s.Value)); err != nil {
				c.check(tag+" "+s.Path, false, err.Error())
			}
		case "headline":
			got, err := ed.Headline(s.Path)
			c.check(tag+" "+s.Path, err == nil && optEq(got, jsonStringPtr(t, s.Expect)),
				optName(got))
		case "headlineThrows":
			_, err := ed.Headline(s.Path)
			c.check(tag+" "+s.Path, err != nil, "expected an error")
		case "itemSectionId":
			got := doc.ItemSectionIDOr(s.ItemPath)
			c.check(tag+" "+s.ItemPath, optEq(got, jsonStringPtr(t, s.Expect)),
				optName(got))
		case "addListItem":
			p, err := ed.AddListItem(s.ListPath, "", s.Month, s.Day)
			if err != nil {
				c.check(tag+" "+s.ListPath, false, err.Error())
				break
			}
			c.check(tag+" "+s.ListPath, p == s.ExpectPath, p+" != "+s.ExpectPath)
			if s.ExpectID != nil {
				got := doc.ItemSectionIDOr(p)
				c.check(tag+" id "+s.ListPath, got == *s.ExpectID, got+" != "+*s.ExpectID)
			}
		case "addListItemThrows":
			_, err := ed.AddListItem(s.ListPath, "", s.Month, s.Day)
			c.check(tag+" "+s.ListPath, err != nil, "expected an error")
		case "removeListItem":
			var exp bool
			json.Unmarshal(s.Expect, &exp)
			c.check(tag+" "+s.ItemPath, ed.RemoveListItem(s.ItemPath) == exp, "")
		case "clearSection":
			if err := ed.ClearSection(s.Path); err != nil {
				c.check(tag+" "+s.Path, false, err.Error())
			}
		case "clearSectionThrows":
			c.check(tag+" "+s.Path, ed.ClearSection(s.Path) != nil, "expected an error")
		case "hasValuesUnder":
			var exp bool
			json.Unmarshal(s.Expect, &exp)
			c.check(tag+" "+s.Prefix, doc.HasValuesUnder(s.Prefix) == exp, "")
		default:
			c.check(tag+".unknown", false, s.Op)
		}
	}
}

// --- section-id conformance (AA1 criteria 3–6) -----------------------------

type sectionIdTwoLetterCase struct {
	Month  int    `json:"month"`
	Day    int    `json:"day"`
	Expect string `json:"expect"`
}

type sectionIdGenerateCase struct {
	Pattern  string   `json:"pattern"`
	Month    int      `json:"month"`
	Day      int      `json:"day"`
	Existing []string `json:"existing"`
	Expect   string   `json:"expect"`
}

type sectionIdOpCase struct {
	Op         string          `json:"op"`
	ListPath   string          `json:"listPath"`
	Pattern    string          `json:"pattern"`
	Month      int             `json:"month"`
	Day        int             `json:"day"`
	ExpectId   string          `json:"expectId"`
	ExpectPath string          `json:"expectPath"`
	Expect     json.RawMessage `json:"expect"`
	ItemPath   string          `json:"itemPath"`
	Id         string          `json:"id"`
}

type sectionIdCases struct {
	TwoLetterDate []sectionIdTwoLetterCase `json:"twoLetterDate"`
	Generate      []sectionIdGenerateCase  `json:"generate"`
	DocumentOps   []sectionIdOpCase        `json:"documentOps"`
	ListAdd       struct {
		Steps []sectionIdListAddStep `json:"steps"`
	} `json:"listAdd"`
}

// sectionIdListAddStep is one step of the listAdd script: the SomList
// facade's add / addContent with an explicit section id or a generated one
// (AA1 criterion 5). Optional corpus fields decode as pointers so an absent
// value is told from a zero one.
type sectionIdListAddStep struct {
	Op        string          `json:"op"`
	ListPath  string          `json:"listPath"`
	Pattern   *string         `json:"pattern"`
	Content   string          `json:"content"`
	SectionID *string         `json:"sectionId"`
	Month     *int            `json:"month"`
	Day       *int            `json:"day"`
	Expect    json.RawMessage `json:"expect"`
}

// isCollision reports whether err is (or wraps) a SpecSectionIDCollision
// (criterion-5 guard).
func isCollision(err error) bool {
	var c *som.SpecSectionIDCollision
	return errors.As(err, &c)
}

// testSchemaId replays schema_id_cases.json: the DocSpecs schema id of a
// `@Document` title (SOM §11.1).
func testSchemaId(c *checker, t *testing.T) {
	var cases []struct {
		Title  string `json:"title"`
		Expect string `json:"expect"`
	}
	readJSON(t, "schema_id_cases.json", &cases)
	for _, tc := range cases {
		got := som.SpecMarkdownKebabCase(tc.Title)
		c.check("schemaId["+tc.Title+"]", got == tc.Expect, got+" != "+tc.Expect)
	}
}

func testSectionId(c *checker, t *testing.T) {
	var cases sectionIdCases
	readJSON(t, "section_id_cases.json", &cases)

	// Criterion 4: the two-letter day code.
	for _, tc := range cases.TwoLetterDate {
		got := som.EncodeTwoLetterDate(tc.Month, tc.Day)
		c.check("sectionId.twoLetterDate["+itoa(tc.Month)+"/"+itoa(tc.Day)+"]",
			got == tc.Expect, got+" != "+tc.Expect)
	}

	// Criteria 3 & 6: generated id = prefix + day + (max-for-day + 1).
	for _, tc := range cases.Generate {
		got := som.GenerateListItemSectionID(tc.Pattern, tc.Month, tc.Day, tc.Existing)
		c.check("sectionId.generate["+tc.Pattern+"]", got == tc.Expect, got+" != "+tc.Expect)
	}

	// Criteria 5 & 6 at the document level.
	doc := som.NewSpecDocument()
	for i, s := range cases.DocumentOps {
		tag := "sectionId.op[" + itoa(i) + "]." + s.Op
		switch s.Op {
		case "addGen":
			genID := som.GenerateListItemSectionID(s.Pattern, s.Month, s.Day, doc.ListItemSectionIDs(s.ListPath))
			c.check(tag+".id", genID == s.ExpectId, genID+" != "+s.ExpectId)
			p, err := doc.AddListItemWithSectionID(s.ListPath, genID)
			c.check(tag+".add", err == nil, "unexpected error")
			c.check(tag+".path", p == s.ExpectPath, p+" != "+s.ExpectPath)
		case "sectionIds":
			var exp []string
			json.Unmarshal(s.Expect, &exp)
			got := doc.ListItemSectionIDs(s.ListPath)
			c.check(tag, sliceEq(got, exp), join(got)+" != "+join(exp))
		case "removeListItem":
			var exp bool
			json.Unmarshal(s.Expect, &exp)
			c.check(tag, doc.RemoveListItem(s.ItemPath) == exp, "")
		case "override":
			if err := doc.SetItemSectionID(s.ItemPath, s.Id); err != nil {
				c.check(tag, false, "unexpected error: "+err.Error())
			}
		case "overrideThrows":
			c.check(tag, isCollision(doc.SetItemSectionID(s.ItemPath, s.Id)), "expected collision")
		case "addExplicitThrows":
			_, err := doc.AddListItemWithSectionID(s.ListPath, s.Id)
			c.check(tag, isCollision(err), "expected collision")
		default:
			c.check(tag+".unknown", false, s.Op)
		}
	}

	// AA1 criterion 5 through the SomList facade: add / addContent with an
	// explicit section id, generated ids for a date, and a pattern-less list
	// ignoring the id. One document for the whole script.
	listDoc := som.NewSpecDocument()
	for i, s := range cases.ListAdd.Steps {
		tag := "sectionId.listAdd[" + itoa(i) + "]." + s.Op
		pattern := ""
		if s.Pattern != nil {
			pattern = *s.Pattern
		}
		list := som.NewSomList(listDoc, s.ListPath,
			func(_ *som.SpecDocument, p string) string { return p }, pattern)
		var p string
		var err error
		switch s.Op {
		case "add":
			switch {
			case s.SectionID != nil:
				p, err = list.AddWithID(*s.SectionID)
			case s.Month != nil:
				p = list.AddOn(*s.Month, *s.Day)
			default:
				p = list.Add()
			}
		case "addContent":
			switch {
			case s.SectionID != nil:
				p, err = list.AddContentWithID(s.Content, *s.SectionID)
			case s.Month != nil:
				p = list.AddContentOn(s.Content, *s.Month, *s.Day)
			default:
				p = list.AddContent(s.Content)
			}
		default:
			c.check(tag+".unknown", false, s.Op)
			continue
		}
		got := map[string]any{}
		if err != nil {
			if isCollision(err) {
				got["error"] = "collision"
			} else {
				got["error"] = err.Error()
			}
		} else {
			got["path"] = p
			if v, ok := listDoc.Content(p + "/content"); ok {
				got["content"] = v
			} else {
				got["content"] = nil
			}
		}
		ids := listDoc.ListItemSectionIDs(s.ListPath)
		if ids == nil {
			ids = []string{}
		}
		got["sectionIds"] = ids
		items := listDoc.ListItems(s.ListPath)
		if items == nil {
			items = []string{}
		}
		got["items"] = items
		gotJSON, mErr := json.Marshal(got)
		if mErr != nil {
			t.Fatalf("marshal listAdd result: %v", mErr)
		}
		gotAny := jsonAny(t, gotJSON)
		want := jsonAny(t, s.Expect)
		c.check(tag, reflect.DeepEqual(gotAny, want), canonJSON(t, gotAny)+" != "+canonJSON(t, want))
	}
}

// --- serialization-order conformance (AA1 criterion 7) ---------------------

type serializationOrderCases struct {
	Model             json.RawMessage `json:"model"`
	ContentPaths      []string        `json:"contentPaths"`
	ExpectedOrder     []string        `json:"expectedOrder"`
	FormPath          string          `json:"formPath"`
	FormFields        []string        `json:"formFields"`
	ExpectedFormOrder []string        `json:"expectedFormOrder"`
}

func testSerializationOrder(c *checker, t *testing.T) {
	var cases serializationOrderCases
	readJSON(t, "serialization_order_cases.json", &cases)
	model, err := som.SpecModelFromJSON(cases.Model)
	if err != nil {
		t.Fatalf("serialization order model: %v", err)
	}
	order := som.NewSpecSerializationOrder(model)

	gotPaths := order.OrderPaths(cases.ContentPaths)
	c.check("serialOrder.orderPaths", sliceEq(gotPaths, cases.ExpectedOrder),
		join(gotPaths)+" != "+join(cases.ExpectedOrder))

	gotFields := order.OrderFormFields(cases.FormPath, cases.FormFields)
	c.check("serialOrder.orderFormFields", sliceEq(gotFields, cases.ExpectedFormOrder),
		join(gotFields)+" != "+join(cases.ExpectedFormOrder))
}

// --- portable text pattern / query / node creation (SOM §9) -----------------

// freshDoc rebuilds the shared fixture document from state.json. The stateful
// scripts below each mutate their document, so every one of them starts from
// its own copy — the Go equivalent of the reference's `_buildDocument()`.
func freshDoc(t *testing.T) *som.SpecDocument {
	var state som.DocumentJson
	readJSON(t, "state.json", &state)
	return docFromState(&state)
}

// nullable renders this port's "" (its stand-in for the reference's null) back
// as a JSON null, so the record maps below compare against the corpus verbatim.
func nullable(s string) any {
	if s == "" {
		return nil
	}
	return s
}

// spanPairs renders match spans as the corpus's [start, end] pairs. Always a
// non-nil slice, so a spanless match encodes as `[]` and not `null`.
func spanPairs(spans []som.SpecMatchSpan) [][2]int {
	out := [][2]int{}
	for _, s := range spans {
		out = append(out, [2]int{s.Start, s.End})
	}
	return out
}

type patternCase struct {
	Pattern         string  `json:"pattern"`
	Regex           bool    `json:"regex"`
	CaseInsensitive bool    `json:"caseInsensitive"`
	Error           bool    `json:"error"`
	Text            string  `json:"text"`
	Spans           [][]int `json:"spans"`
}

// testPattern replays the portable pattern subset: the spans every runtime must
// report for a match case, and the compile rejection every runtime must raise
// for an out-of-subset source.
//
// Go's `regexp` cannot stand in here: RE2 is leftmost-longest where the
// reference is leftmost-first with backtracking, and the spans *are* the
// contract — hence the hand-written matcher this table is pointed at.
func testPattern(c *checker, t *testing.T) {
	var cases []patternCase
	readJSON(t, "pattern_cases.json", &cases)
	rejections, accepts := 0, 0
	for _, cc := range cases {
		tag := "pattern[" + quote(cc.Pattern) + "]"
		if cc.Error {
			rejections++
			_, err := som.CompileSomTextPattern(cc.Pattern, cc.CaseInsensitive)
			var pErr *som.SomPatternError
			c.check(tag+".rejected", errors.As(err, &pErr),
				"expected a SomPatternError")
			continue
		}
		accepts++
		var p *som.SomTextPattern
		if cc.Regex {
			compiled, err := som.CompileSomTextPattern(cc.Pattern, cc.CaseInsensitive)
			if err != nil {
				c.check(tag+".compile", false, err.Error())
				continue
			}
			p = compiled
		} else {
			p = som.NewSomTextPatternLiteral(cc.Pattern, cc.CaseInsensitive)
		}
		got := canonJSON(t, spanPairs(p.AllMatches(cc.Text)))
		want := canonJSON(t, cc.Spans)
		c.check(tag+" over "+quote(cc.Text), got == want, got+" != "+want)
		c.check(tag+".hasMatch", p.HasMatch(cc.Text) == (len(cc.Spans) > 0), "")
	}
	// A table of matches alone would let a port accept everything; a table of
	// rejections alone would let one reject everything.
	c.check("pattern.table.rejections", rejections > 0, "no rejection case")
	c.check("pattern.table.matches", accepts > 0, "no match case")
}

// queryWire is a SpecQuery in its corpus form. Every pointer is nil when the key
// is absent, which is what makes "dimension unset" distinguishable from
// "dimension set to the zero value" — `{"caseInsensitive": false}` and `{}` are
// the same query only because the reference defaults that flag to false, while
// `{"kinds": []}` (admit nothing) and `{}` (admit everything) are not.
//
// Kept in the test rather than in the runtime: the decode belongs to the corpus
// format, not to the API (the reference keeps its `_queryFromJson` here too).
type queryWire struct {
	Text            *string   `json:"text"`
	Regex           *bool     `json:"regex"`
	CaseInsensitive *bool     `json:"caseInsensitive"`
	Kinds           *[]string `json:"kinds"`
	ClassName       *string   `json:"className"`
	SectionIDExact  *string   `json:"sectionIdExact"`
	SectionIDPrefix *string   `json:"sectionIdPrefix"`
	PathGlob        *string   `json:"pathGlob"`
	MapsTo          *string   `json:"mapsTo"`
	DetailedIn      *string   `json:"detailedIn"`
	State           *string   `json:"state"`
}

func queryFromJSON(t *testing.T, raw json.RawMessage) som.SpecQuery {
	var w queryWire
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &w); err != nil {
			t.Fatalf("decode query %s: %v", string(raw), err)
		}
	}
	q := som.SpecQuery{
		Text:            w.Text,
		ClassName:       w.ClassName,
		SectionIDExact:  w.SectionIDExact,
		SectionIDPrefix: w.SectionIDPrefix,
		PathGlob:        w.PathGlob,
		MapsTo:          w.MapsTo,
		DetailedIn:      w.DetailedIn,
		State:           w.State,
	}
	if w.Regex != nil {
		q.Regex = *w.Regex
	}
	if w.CaseInsensitive != nil {
		q.CaseInsensitive = *w.CaseInsensitive
	}
	if w.Kinds != nil {
		// A non-nil (even empty) slice is the "kinds dimension supplied" signal;
		// leaving it nil is what admits every kind.
		kinds := []string{}
		kinds = append(kinds, *w.Kinds...)
		q.Kinds = kinds
	}
	return q
}

func matchRecord(m som.SpecQueryMatch) map[string]any {
	return map[string]any{
		"path":     m.Path,
		"kind":     m.Kind,
		"classId":  nullable(m.ClassID),
		"headline": nullable(m.Headline),
		"snippet":  nullable(m.Snippet),
		"spans":    spanPairs(m.MatchSpans),
	}
}

type queryCase struct {
	Name    string          `json:"name"`
	Query   json.RawMessage `json:"query"`
	Matches json.RawMessage `json:"matches"`
}

// testQuery replays the query surface twice over: once draining each cursor (the
// match list, in order) and once asking only for Count. The second pass is the
// same fact from the other side — a port that implements ToList by draining but
// Count by returning the candidate count passes the first and fails the second.
func testQuery(c *checker, t *testing.T, model *som.SpecModel) {
	var cases []queryCase
	readJSON(t, "query_cases.json", &cases)
	doc := freshDoc(t)
	engine := som.NewSpecQueryEngine(model, doc)
	for _, cc := range cases {
		cursor, err := engine.Query(queryFromJSON(t, cc.Query))
		if err != nil {
			c.check("query["+cc.Name+"]", false, err.Error())
			continue
		}
		got := []map[string]any{}
		for _, m := range cursor.ToList() {
			got = append(got, matchRecord(m))
		}
		var want []map[string]any
		if err := json.Unmarshal(cc.Matches, &want); err != nil {
			t.Fatalf("decode matches for %s: %v", cc.Name, err)
		}
		if want == nil {
			want = []map[string]any{}
		}
		gotJSON, wantJSON := canonJSON(t, got), canonJSON(t, want)
		c.check("query["+cc.Name+"]", gotJSON == wantJSON, gotJSON+" != "+wantJSON)

		counted, err := engine.Query(queryFromJSON(t, cc.Query))
		if err != nil {
			c.check("query["+cc.Name+"].count", false, err.Error())
			continue
		}
		c.check("query["+cc.Name+"].count", counted.Count() == len(want),
			itoa(counted.Count())+" != "+itoa(len(want)))
	}
}

// testProjection replays the full tier-1 index walk: every node of the
// structural closure, in document order, with its facets and searchable strings.
func testProjection(c *checker, t *testing.T, model *som.SpecModel) {
	doc := freshDoc(t)
	engine := som.NewSpecQueryEngine(model, doc)
	got := []map[string]any{}
	for _, p := range engine.ProjectNodes() {
		strings := p.SearchableStrings
		if strings == nil {
			strings = []string{}
		}
		got = append(got, map[string]any{
			"path":              p.Path,
			"kind":              p.Kind,
			"classId":           nullable(p.ClassID),
			"sectionId":         nullable(p.SectionID),
			"mapsTo":            nullable(p.MapsTo),
			"detailedIn":        nullable(p.DetailedIn),
			"headline":          nullable(p.Headline),
			"searchableStrings": strings,
			"hasValue":          p.HasValue,
		})
	}
	var want []map[string]any
	readJSON(t, "projection_cases.json", &want)
	gotJSON, wantJSON := canonJSON(t, got), canonJSON(t, want)
	c.check("projection.walk", gotJSON == wantJSON, gotJSON+" != "+wantJSON)

	// ProjectNode is the incremental-refresh entry point the walk is built from;
	// re-projecting one path must reproduce that path's committed record.
	if len(want) > 0 {
		path, _ := want[0]["path"].(string)
		single := engine.ProjectNode(path)
		c.check("projection.single["+path+"]",
			single != nil && single.Path == path && single.Kind == want[0]["kind"], "")
		c.check("projection.single.dangling",
			engine.ProjectNode("NOPE/nope") == nil, "expected nil for a dangling path")
	}
}

// codeSpecsExtractTable mirrors corpus/codespecs_extract_cases.json — the
// Phase-4 extract contract. `catalog` and `model` stay raw because they are fed
// straight back to the runtime's own decoders, which is the point: the runner
// must exercise the loaders every consumer uses, not a second reading of the
// same bytes.
type codeSpecsExtractTable struct {
	Catalog    json.RawMessage        `json:"catalog"`
	Routings   json.RawMessage        `json:"routings"`
	Extracts   []codeSpecsExtractWant `json:"extracts"`
	ErrorCases []codeSpecsErrorCase   `json:"errorCases"`
	// CatalogErrorCases are malformed catalogues that must fail to load with a
	// message naming the bad row.
	CatalogErrorCases []codeSpecsCatalogErrorCase `json:"catalogErrorCases"`
	RootCases         []codeSpecsRootCase         `json:"rootCases"`
	StepCases         json.RawMessage             `json:"stepCases"`
}

// codeSpecsRootCase is one row of the `rootCases` table — the root-scoping
// contract of `codespecs_prompt.md` §5. RootType is absent when the case leaves
// the root to the default, which in Go is the same empty string.
type codeSpecsRootCase struct {
	Name     string           `json:"name"`
	Model    json.RawMessage  `json:"model"`
	State    som.DocumentJson `json:"state"`
	RootType string           `json:"rootType"`
	Expect   struct {
		Fails           bool     `json:"fails"`
		Root            string   `json:"root"`
		DocumentRoot    string   `json:"documentRoot"`
		RoutingVerdicts []string `json:"routingVerdicts"`
		Paths           []string `json:"paths"`
		Path            string   `json:"path"`
		ClassName       string   `json:"className"`
		MessageContains string   `json:"messageContains"`
	} `json:"expect"`
}

type codeSpecsExtractWant struct {
	Area         string          `json:"area"`
	CanonicalID  string          `json:"canonicalId"`
	Part         string          `json:"part"`
	DocumentRoot string          `json:"documentRoot"`
	FileStem     string          `json:"fileStem"`
	Projects     []string        `json:"projects"`
	CitableParts []string        `json:"citableParts"`
	Entries      json.RawMessage `json:"entries"`
	Yaml         string          `json:"yaml"`
	Markdown     string          `json:"markdown"`
}

type codeSpecsErrorCase struct {
	Name   string           `json:"name"`
	Model  json.RawMessage  `json:"model"`
	State  som.DocumentJson `json:"state"`
	Expect struct {
		Path            string `json:"path"`
		ClassName       string `json:"className"`
		MessageContains string `json:"messageContains"`
		RoutingVerdict  string `json:"routingVerdict"`
	} `json:"expect"`
}

// codeSpecsCatalogErrorCase is one row of the `catalogErrorCases` table: a
// whole catalogue whose load must fail, and a fragment of the message — the
// row label and the missing key — every runtime pins.
type codeSpecsCatalogErrorCase struct {
	Name    string          `json:"name"`
	Catalog json.RawMessage `json:"catalog"`
	Expect  struct {
		MessageContains string `json:"messageContains"`
	} `json:"expect"`
}

// codeSpecsStepCases recomputes `stepCases` of codespecs_extract_cases.json:
// the steps as read back, the step numbers per area in catalogue order, and the
// same for the catalogue with its `steps` key removed.
func codeSpecsStepCases(t *testing.T, catalogJSON json.RawMessage) map[string]any {
	catalog, err := som.CodeSpecsAreaCatalogFromJSON(catalogJSON)
	if err != nil {
		t.Fatalf("load codespecs catalog: %v", err)
	}
	var stripped map[string]json.RawMessage
	if err := json.Unmarshal(catalogJSON, &stripped); err != nil {
		t.Fatalf("decode codespecs catalog: %v", err)
	}
	delete(stripped, "steps")
	legacyJSON, err := json.Marshal(stripped)
	if err != nil {
		t.Fatalf("encode legacy codespecs catalog: %v", err)
	}
	legacy, err := som.CodeSpecsAreaCatalogFromJSON(legacyJSON)
	if err != nil {
		t.Fatalf("load legacy codespecs catalog: %v", err)
	}
	byArea := func(c *som.CodeSpecsAreaCatalog) map[string]any {
		out := map[string]any{}
		for _, a := range c.Areas {
			numbers := []int{}
			for _, s := range c.StepsFor(a) {
				numbers = append(numbers, s.Number)
			}
			out[a.Code] = numbers
		}
		return out
	}
	steps := []map[string]any{}
	for _, s := range catalog.Steps {
		steps = append(steps, map[string]any{
			"number":    s.Number,
			"title":     s.Title,
			"slice":     s.Slice,
			"placedBy":  s.PlacedBy,
			"areaCodes": s.AreaCodes,
		})
	}
	return map[string]any{
		"steps":       steps,
		"stepsByArea": byArea(catalog),
		"legacy": map[string]any{
			"steps":       len(legacy.Steps),
			"areas":       len(legacy.Areas),
			"stepsByArea": byArea(legacy),
		},
	}
}

// testCodeSpecsExtract replays the Phase-4 extract generator: the routing
// verdicts, the per-area extracts (record + the two goldens, byte for byte), the
// verbatim-copy guard `codespecs_derivation_contract.md` §2.8 C1 rests on, the
// exclusion of a @FollowUpKind subtree, and the `ROUTE-TOTAL` error cases.
func testCodeSpecsExtract(c *checker, t *testing.T, model *som.SpecModel) {
	var table codeSpecsExtractTable
	readJSON(t, "codespecs_extract_cases.json", &table)

	catalog, err := som.CodeSpecsAreaCatalogFromJSON(table.Catalog)
	if err != nil {
		t.Fatalf("load codespecs catalog: %v", err)
	}
	extractor, err := som.NewCodeSpecsExtractor(model, freshDoc(t), catalog, "")
	if err != nil {
		t.Fatalf("bind codespecs extractor: %v", err)
	}

	// 1. The verdicts reproduce the committed diagnostic.
	gotRoutings := []map[string]any{}
	for _, r := range extractor.Routings() {
		gotRoutings = append(gotRoutings, map[string]any{
			"path":       r.Path,
			"className":  r.ClassName,
			"verdict":    r.Verdict,
			"values":     r.Values,
			"note":       nullable(r.Note),
			"declaredAt": r.DeclaredAt,
		})
	}
	var wantRoutings []map[string]any
	if err := json.Unmarshal(table.Routings, &wantRoutings); err != nil {
		t.Fatalf("decode codespecs routings: %v", err)
	}
	gotJSON, wantJSON := canonJSON(t, gotRoutings), canonJSON(t, wantRoutings)
	c.check("codespecs.routings", gotJSON == wantJSON, gotJSON+" != "+wantJSON)

	// 1b. The §4.4.6 authoring-step table reads back as committed — and the same
	// catalogue with `steps` deleted loads and answers every area with no steps.
	var wantSteps any
	if err := json.Unmarshal(table.StepCases, &wantSteps); err != nil {
		t.Fatalf("decode codespecs stepCases: %v", err)
	}
	gotStepsJSON := canonJSON(t, codeSpecsStepCases(t, table.Catalog))
	wantStepsJSON := canonJSON(t, wantSteps)
	c.check("codespecs.stepCases", gotStepsJSON == wantStepsJSON,
		gotStepsJSON+" != "+wantStepsJSON)

	// 2. The extracts reproduce the committed goldens byte for byte.
	extracts, err := extractor.ExtractAll()
	if err != nil {
		c.check("codespecs.extractAll", false, err.Error())
		return
	}
	c.check("codespecs.extracts.count", len(extracts) == len(table.Extracts),
		itoa(len(extracts))+" != "+itoa(len(table.Extracts)))
	for i, want := range table.Extracts {
		if i >= len(extracts) {
			break
		}
		x := extracts[i]
		tag := "codespecs.extract[" + want.Area + "]"
		got := map[string]any{
			"area":         x.Area.Code,
			"canonicalId":  x.Area.CanonicalID,
			"part":         x.Area.KindValue(),
			"documentRoot": x.DocumentRoot,
			"fileStem":     x.FileStem(),
			"projects":     x.Projects,
			"citableParts": x.CitableParts,
		}
		wantHead := map[string]any{
			"area":         want.Area,
			"canonicalId":  want.CanonicalID,
			"part":         want.Part,
			"documentRoot": want.DocumentRoot,
			"fileStem":     want.FileStem,
			"projects":     want.Projects,
			"citableParts": want.CitableParts,
		}
		gotJSON, wantJSON = canonJSON(t, got), canonJSON(t, wantHead)
		c.check(tag, gotJSON == wantJSON, gotJSON+" != "+wantJSON)

		gotEntries := []map[string]any{}
		for _, e := range x.Entries {
			gotEntries = append(gotEntries, codeSpecsEntryRecord(e))
		}
		var wantEntries []map[string]any
		if err := json.Unmarshal(want.Entries, &wantEntries); err != nil {
			t.Fatalf("decode %s entries: %v", want.Area, err)
		}
		if wantEntries == nil {
			wantEntries = []map[string]any{}
		}
		gotJSON, wantJSON = canonJSON(t, gotEntries), canonJSON(t, wantEntries)
		c.check(tag+".entries", gotJSON == wantJSON, gotJSON+" != "+wantJSON)

		c.check(tag+".yaml", x.ToYaml() == want.Yaml,
			byteDiff(tag+".yaml", x.ToYaml(), want.Yaml))
		c.check(tag+".markdown", x.ToMarkdown() == want.Markdown,
			byteDiff(tag+".markdown", x.ToMarkdown(), want.Markdown))
	}

	// 3. Every emitted value occurs verbatim in the source document. The guard
	//    `codespecs_derivation_contract.md` §2.8 C1 rests on, carried in the
	//    corpus rather than left to each port's own conscience: the generator may
	//    copy and index, it may not compose. Membership, not substring — that is
	//    what makes "verbatim" mean verbatim rather than "derived from".
	var state som.DocumentJson
	readJSON(t, "state.json", &state)
	stored := map[string]bool{}
	for _, v := range state.Content {
		stored[v] = true
	}
	for _, section := range state.Forms {
		for _, v := range section {
			stored[v] = true
		}
	}
	c.check("codespecs.stored.nonEmpty", len(stored) > 0, "")
	for _, x := range extracts {
		for _, e := range x.Entries {
			c.check("codespecs.verbatim["+x.Area.Code+" "+e.Path+"]", stored[e.Value],
				quote(e.Value)+" was not copied from the document")
		}
	}

	// 4. A @FollowUpKind subtree contributes to no extract. `Control` is
	//    populated, and populated distinctively, so its absence cannot be an
	//    accident of an empty section. `alice` covers the other half: a
	//    @NoArtifact section's own leaf does not contribute either.
	for _, excluded := range []string{"Controlled summary", "ctrl-owner", "alice"} {
		emitted := false
		for _, x := range extracts {
			for _, e := range x.Entries {
				if e.Value == excluded {
					emitted = true
				}
			}
		}
		c.check("codespecs.excluded["+excluded+"]", !emitted,
			"routed into an extract it must not reach")
	}

	// 5. `ROUTE-TOTAL`: a section carrying none of the three verdicts is a hard
	//    error for ExtractAll and a reported verdict for Routings.
	//
	//    Each case carries its own model and state rather than mutating the
	//    shared fixture: `model.meta.json` is a VALID model by construction
	//    (§10.2 holds over it), and a port should not have to break it to run
	//    this case. `state` is the ordinary `state.json` shape, so every runtime
	//    already has the loader.
	for _, cc := range table.ErrorCases {
		tag := "codespecs.error[" + cc.Name + "]"
		errModel, err := som.SpecModelFromJSON(cc.Model)
		if err != nil {
			c.check(tag+".model", false, err.Error())
			continue
		}
		state := cc.State
		errExtractor, err := som.NewCodeSpecsExtractor(errModel, docFromState(&state), catalog, "")
		if err != nil {
			c.check(tag+".bind", false, err.Error())
			continue
		}

		_, err = errExtractor.ExtractAll()
		var bad *som.CodeSpecsExtractError
		if !errors.As(err, &bad) {
			c.check(tag, false, "expected a CodeSpecsExtractError, got "+errString(err))
			continue
		}
		c.check(tag+".path", bad.Path == cc.Expect.Path, bad.Path)
		c.check(tag+".className", bad.ClassName == cc.Expect.ClassName, bad.ClassName)
		c.check(tag+".message", strings.Contains(bad.Message, cc.Expect.MessageContains),
			bad.Message)

		// Routings reports the same node instead of failing — that is what a
		// diagnostic is for.
		verdicts := []string{}
		for _, r := range errExtractor.Routings() {
			if r.Path == cc.Expect.Path {
				verdicts = append(verdicts, r.Verdict)
			}
		}
		c.check(tag+".routing",
			sliceEq(verdicts, []string{cc.Expect.RoutingVerdict}), join(verdicts))
	}

	// 5b. A malformed catalogue row fails naming the row, never loading as 0 or
	//     "" — every runtime pins the same message fragment, so the row label
	//     is part of the contract.
	for _, cc := range table.CatalogErrorCases {
		tag := "codespecs.catalogError[" + cc.Name + "]"
		_, err := som.CodeSpecsAreaCatalogFromJSON(cc.Catalog)
		if err == nil {
			c.check(tag+".raised", false, "the catalogue loaded")
			continue
		}
		c.check(tag+".message", strings.Contains(err.Error(), cc.Expect.MessageContains),
			err.Error())
	}

	// 6. Root scoping (`codespecs_prompt.md` §5): the walk starts at ONE root.
	//    The models here carry two, because over a single-root model "walks the
	//    named root" and "walks every root" give the same answer.
	for _, rc := range table.RootCases {
		tag := "codespecs.root[" + rc.Name + "]"
		rootModel, err := som.SpecModelFromJSON(rc.Model)
		if err != nil {
			c.check(tag+".model", false, err.Error())
			continue
		}
		state := rc.State
		x, err := som.NewCodeSpecsExtractor(rootModel, docFromState(&state), catalog, rc.RootType)
		if rc.Expect.Fails {
			var bad *som.CodeSpecsExtractError
			if !errors.As(err, &bad) {
				c.check(tag+".thrown", false, "expected a CodeSpecsExtractError, got "+errString(err))
				continue
			}
			c.check(tag+".path", bad.Path == rc.Expect.Path, bad.Path)
			c.check(tag+".className", bad.ClassName == rc.Expect.ClassName, bad.ClassName)
			c.check(tag+".message", strings.Contains(bad.Message, rc.Expect.MessageContains),
				bad.Message)
			continue
		}
		if err != nil {
			c.check(tag+".bind", false, err.Error())
			continue
		}
		c.check(tag+".root", x.Root.Type == rc.Expect.Root, x.Root.Type)
		// Routings and ExtractAll walk the same resolved root, so the verdict
		// sequence is scoped too — that is what makes the bare @Document root
		// of case 2 the corpus's documentRoot producer.
		rootVerdicts := []string{}
		for _, r := range x.Routings() {
			rootVerdicts = append(rootVerdicts, r.Verdict)
		}
		c.check(tag+".routingVerdicts",
			sliceEq(rootVerdicts, rc.Expect.RoutingVerdicts), join(rootVerdicts))
		rootExtracts, err := x.ExtractAll()
		if err != nil {
			c.check(tag+".extractAll", false, err.Error())
			continue
		}
		c.check(tag+".documentRoot", rootExtracts[0].DocumentRoot == rc.Expect.DocumentRoot,
			rootExtracts[0].DocumentRoot)
		paths := []string{}
		for _, g := range rootExtracts {
			for _, e := range g.Entries {
				paths = append(paths, e.Path)
			}
		}
		c.check(tag+".paths", sliceEq(paths, rc.Expect.Paths), join(paths))
	}
}

func codeSpecsEntryRecord(e som.CodeSpecsExtractEntry) map[string]any {
	// Always a non-nil slice, so no units encodes as `[]` like the corpus.
	units := append([]string{}, e.Units...)
	return map[string]any{
		"sectionId":   e.SectionID,
		"headline":    nullable(e.Headline),
		"instanceId":  nullable(e.InstanceID),
		"path":        e.Path,
		"className":   e.ClassName,
		"fieldName":   e.FieldName,
		"formField":   nullable(e.FormField),
		"routedBy":    e.RoutedBy,
		"routedAt":    e.RoutedAt,
		"routingNote": nullable(e.RoutingNote),
		"units":       units,
		"value":       e.Value,
	}
}

func errString(err error) string {
	if err == nil {
		return "<nil>"
	}
	return err.Error()
}

type cursorStep struct {
	Op       string          `json:"op"`
	Query    json.RawMessage `json:"query"`
	N        int             `json:"n"`
	ItemPath string          `json:"itemPath"`
	Expect   json.RawMessage `json:"expect"`
}

// testCursor replays the cursor script: laziness (Count does not consume, Take
// does) and the per-step re-validation against the live document — a list item
// removed after the cursor opened is skipped, not returned as a stale path.
func testCursor(c *checker, t *testing.T, model *som.SpecModel) {
	var steps []cursorStep
	readJSON(t, "cursor_cases.json", &steps)
	doc := freshDoc(t)
	engine := som.NewSpecQueryEngine(model, doc)
	var cursor *som.SpecQueryCursor
	for n, s := range steps {
		tag := "cursor[" + itoa(n) + "]." + s.Op
		switch s.Op {
		case "open":
			opened, err := engine.Query(queryFromJSON(t, s.Query))
			if err != nil {
				c.check(tag, false, err.Error())
				continue
			}
			cursor = opened
		case "count":
			var exp int
			json.Unmarshal(s.Expect, &exp)
			c.check(tag, cursor != nil && cursor.Count() == exp, itoa(cursor.Count()))
		case "take":
			got := []string{}
			for _, m := range cursor.Take(s.N) {
				got = append(got, m.Path)
			}
			var exp []string
			json.Unmarshal(s.Expect, &exp)
			c.check(tag+" "+itoa(s.N), sliceEq(got, exp), join(got)+" != "+join(exp))
		case "next":
			var exp *string
			json.Unmarshal(s.Expect, &exp)
			m := cursor.Next()
			if exp == nil {
				c.check(tag, m == nil, "expected the cursor to be exhausted")
			} else {
				c.check(tag, m != nil && m.Path == *exp, optName(matchPath(m)))
			}
		case "toList":
			got := []string{}
			for _, m := range cursor.ToList() {
				got = append(got, m.Path)
			}
			var exp []string
			json.Unmarshal(s.Expect, &exp)
			c.check(tag, sliceEq(got, exp), join(got)+" != "+join(exp))
		case "removeListItem":
			doc.RemoveListItem(s.ItemPath)
		default:
			c.check(tag+".unknown", false, s.Op)
		}
	}
}

func matchPath(m *som.SpecQueryMatch) string {
	if m == nil {
		return ""
	}
	return m.Path
}

type nodeCreationCase struct {
	Name         string  `json:"name"`
	ParentPath   string  `json:"parentPath"`
	ChildSegment string  `json:"childSegment"`
	ItemID       *string `json:"itemId"`
	Accepted     bool    `json:"accepted"`
	Code         *string `json:"code"`
}

// testNodeCreation replays the stateless creation gate: each probe runs against
// a freshly built document, so the cases are order-independent. A rejection is
// asserted on its code and the parent/child it names — never on message prose,
// which is a port's own wording.
func testNodeCreation(c *checker, t *testing.T, model *som.SpecModel) {
	var cases []nodeCreationCase
	readJSON(t, "node_creation_cases.json", &cases)
	covered := map[string]bool{}
	for _, cc := range cases {
		doc := freshDoc(t)
		itemID := ""
		if cc.ItemID != nil {
			itemID = *cc.ItemID
		}
		err := som.CheckAddNode(model, doc, cc.ParentPath, cc.ChildSegment, itemID)
		c.check("nodeCreate["+cc.Name+"].accepted", (err == nil) == cc.Accepted,
			"expected accepted="+boolStr(cc.Accepted))
		if err == nil {
			continue
		}
		covered[err.Code] = true
		c.check("nodeCreate["+cc.Name+"].code", optEq(err.Code, cc.Code),
			err.Code+" != "+optStr(cc.Code))
		c.check("nodeCreate["+cc.Name+"].parentPath", err.ParentPath == cc.ParentPath,
			err.ParentPath)
		c.check("nodeCreate["+cc.Name+"].childSegment",
			err.ChildSegment == cc.ChildSegment, err.ChildSegment)
	}

	// A code with no case is invisible, not weakly covered.
	var uncovered []string
	for _, code := range som.SpecCreationAllCodes {
		if !covered[code] {
			uncovered = append(uncovered, code)
		}
	}
	c.check("nodeCreate.codeCoverage", len(uncovered) == 0, "uncovered: "+join(uncovered))
}

type nodeCreationStep struct {
	Op           string          `json:"op"`
	ParentPath   string          `json:"parentPath"`
	ChildSegment string          `json:"childSegment"`
	ItemID       *string         `json:"itemId"`
	Month        int             `json:"month"`
	Day          int             `json:"day"`
	ExpectPath   string          `json:"expectPath"`
	ExpectID     *string         `json:"expectId"`
	ExpectCode   string          `json:"expectCode"`
	Expect       json.RawMessage `json:"expect"`
}

// testNodeCreationScript replays the stateful creation script against one
// document: the generated ids and item paths of the accepted adds, the code of
// each rejected one, and the final document state — which is what proves a
// rejected add left the tree untouched.
//
// The reference dates every step `DateTime(2026, month, day)`; the two-letter
// day code only reads the month and day, so this port passes those two through
// (the SpecEditor.AddListItem convention) and the year never enters the id.
func testNodeCreationScript(c *checker, t *testing.T, model *som.SpecModel) {
	var steps []nodeCreationStep
	readJSON(t, "node_creation_script.json", &steps)
	doc := freshDoc(t)
	creator := som.NewSpecNodeCreator(model, doc)
	for n, s := range steps {
		tag := "nodeScript[" + itoa(n) + "]." + s.Op
		itemID := ""
		if s.ItemID != nil {
			itemID = *s.ItemID
		}
		switch s.Op {
		case "add":
			path, err := creator.Add(s.ParentPath, s.ChildSegment, itemID, s.Month, s.Day)
			if err != nil {
				c.check(tag+" "+s.ParentPath+"/"+s.ChildSegment, false, err.Error())
				continue
			}
			c.check(tag+" "+s.ParentPath+"/"+s.ChildSegment, path == s.ExpectPath,
				path+" != "+s.ExpectPath)
			got := doc.ItemSectionIDOr(path)
			c.check(tag+" id "+s.ParentPath+"/"+s.ChildSegment, optEq(got, s.ExpectID),
				optName(got)+" != "+optStr(s.ExpectID))
		case "addThrows":
			// The reference dates this step 2026-03-04; the add is rejected before
			// any id is generated, so the date never reaches the generator.
			_, err := creator.Add(s.ParentPath, s.ChildSegment, itemID, 3, 4)
			var cErr *som.SpecCreationError
			if !errors.As(err, &cErr) {
				c.check(tag+" "+s.ParentPath+"/"+s.ChildSegment, false,
					"expected a SpecCreationError")
				continue
			}
			c.check(tag+" "+s.ParentPath+"/"+s.ChildSegment,
				cErr.Code == s.ExpectCode, cErr.Code+" != "+s.ExpectCode)
		case "finalState":
			var want som.DocumentJson
			if err := json.Unmarshal(s.Expect, &want); err != nil {
				t.Fatalf("decode final state: %v", err)
			}
			got := canonJSON(t, doc.ToJSON())
			expected := canonJSON(t, &want)
			c.check(tag, got == expected, got+" != "+expected)
		default:
			c.check(tag+".unknown", false, s.Op)
		}
	}
}

func boolStr(b bool) string {
	if b {
		return "true"
	}
	return "false"
}

// --- small helpers ---------------------------------------------------------

func sliceEq(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func pairsEq(a, b [][2]string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func triplesEq(a, b [][3]string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func optEq(got string, want *string) bool {
	if want == nil {
		return got == ""
	}
	return got == *want
}

func optStr(s *string) string {
	if s == nil {
		return "<nil>"
	}
	return *s
}

func join(s []string) string {
	out := ""
	for i, v := range s {
		if i > 0 {
			out += ","
		}
		out += v
	}
	return out
}

// docSpecsReplaceCase is one row of corpus/docspecs_replace_cases.json.
type docSpecsReplaceCase struct {
	Name      string `json:"name"`
	Markdown  string `json:"markdown"`
	SectionID string `json:"sectionId"`
	Body      string `json:"body"`
	Expect    struct {
		Error bool   `json:"error"`
		Text  string `json:"text"`
	} `json:"expect"`
}

// testDocSpecsReplace replays docspecs_replace_cases.json against
// DocSpecsReplaceSectionBody: the error flag must match, and a successful
// replacement must reproduce the expected text byte for byte.
func testDocSpecsReplace(c *checker, t *testing.T) {
	var table struct {
		Cases []docSpecsReplaceCase `json:"cases"`
	}
	readJSON(t, "docspecs_replace_cases.json", &table)
	for _, cc := range table.Cases {
		got, err := som.DocSpecsReplaceSectionBody(cc.Markdown, cc.SectionID, cc.Body)
		name := "docspecsReplace[" + cc.Name + "]"
		if cc.Expect.Error {
			c.check(name, err != nil, "expected an error, got "+strconv.Quote(got))
			continue
		}
		if err != nil {
			c.check(name, false, "unexpected error: "+err.Error())
			continue
		}
		c.check(name, got == cc.Expect.Text,
			strconv.Quote(got)+" != "+strconv.Quote(cc.Expect.Text))
	}
}

// assemblyCase is one row of corpus/assembly_cases.json. Fragments are
// [name, state] pairs, in order; Expect is kept as generic JSON so the
// comparison is against the corpus verbatim.
type assemblyCase struct {
	Name      string              `json:"name"`
	Fragments [][]json.RawMessage `json:"fragments"`
	Expect    interface{}         `json:"expect"`
}

// toGenericJSON round-trips v through encoding/json into the dynamic shape the
// corpus decodes into, so the two compare with reflect.DeepEqual.
func toGenericJSON(t *testing.T, v interface{}) interface{} {
	var out interface{}
	if err := json.Unmarshal([]byte(canonJSON(t, v)), &out); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	return out
}

// runAssemblyCase is a port of the Dart harness's `_runAssemblyCase`: load
// each fragment state into a fresh document, assemble in the given order, and
// report what came out in the corpus's `expect` shape.
func runAssemblyCase(t *testing.T, cc assemblyCase) interface{} {
	var fragments []som.SpecAssemblyFragment
	for _, f := range cc.Fragments {
		var name string
		var state som.DocumentJson
		if len(f) != 2 || json.Unmarshal(f[0], &name) != nil || json.Unmarshal(f[1], &state) != nil {
			t.Fatalf("assembly[%s]: malformed fragment", cc.Name)
		}
		fragments = append(fragments, som.SpecAssemblyFragment{Name: name, Document: docFromState(&state)})
	}
	result := som.SpecDocumentAssemble(fragments)
	var document interface{}
	if result.Document != nil {
		document = toGenericJSON(t, result.Document.ToJSON())
	}
	overlaps := []interface{}{}
	for _, o := range result.Overlaps {
		var field interface{}
		if o.Field != nil {
			field = *o.Field
		}
		frags := []interface{}{}
		for _, f := range o.Fragments {
			frags = append(frags, f)
		}
		overlaps = append(overlaps, map[string]interface{}{
			"store":     o.Store,
			"path":      o.Path,
			"field":     field,
			"fragments": frags,
			"message":   o.Message(),
		})
	}
	return map[string]interface{}{
		"ok":       result.Ok(),
		"document": document,
		"overlaps": overlaps,
	}
}

// testAssembly replays assembly_cases.json: the split-and-reassemble identity
// (the first case's document is `whole`), per-field form merging, and the
// refusing rule per store.
func testAssembly(c *checker, t *testing.T) {
	var table struct {
		Whole interface{}    `json:"whole"`
		Cases []assemblyCase `json:"cases"`
	}
	readJSON(t, "assembly_cases.json", &table)
	c.check("assembly.cases", len(table.Cases) > 0, "no cases in assembly_cases.json")
	for i, cc := range table.Cases {
		got := runAssemblyCase(t, cc)
		c.check("assembly["+cc.Name+"]", reflect.DeepEqual(got, cc.Expect),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, cc.Expect))
		if i == 0 {
			doc := got.(map[string]interface{})["document"]
			c.check("assembly.whole", reflect.DeepEqual(doc, table.Whole),
				"got "+canonJSON(t, doc)+" want "+canonJSON(t, table.Whole))
		}
	}
}

// codeSpecsRecordTable mirrors corpus/codespecs_record_cases.json — reading
// extracts and the gate record back. Expectations stay raw and are compared as
// canonical JSON, the shape the reference's summaries take.
type codeSpecsRecordTable struct {
	ExtractReads []struct {
		Source string          `json:"source"`
		Yaml   string          `json:"yaml"`
		Expect json.RawMessage `json:"expect"`
	} `json:"extractReads"`
	ExtractMinimal struct {
		Source string          `json:"source"`
		Yaml   string          `json:"yaml"`
		Expect json.RawMessage `json:"expect"`
	} `json:"extractMinimal"`
	ExtractErrors []struct {
		Name            string `json:"name"`
		Source          string `json:"source"`
		Yaml            string `json:"yaml"`
		MessageContains string `json:"messageContains"`
	} `json:"extractErrors"`
	GateRecords []struct {
		Name   string          `json:"name"`
		Yaml   string          `json:"yaml"`
		Expect json.RawMessage `json:"expect"`
	} `json:"gateRecords"`
	GateWrites []struct {
		Name     string                   `json:"name"`
		Verdicts []codeSpecsGateEntryJSON `json:"verdicts"`
		Yaml     string                   `json:"yaml"`
		Then     *codeSpecsGateEntryJSON  `json:"then"`
		ThenYaml string                   `json:"thenYaml"`
	} `json:"gateWrites"`
	GateErrors []struct {
		Name            string `json:"name"`
		Yaml            string `json:"yaml"`
		MessageContains string `json:"messageContains"`
		AgainstCatalog  bool   `json:"againstCatalog"`
	} `json:"gateErrors"`
	ScopeCases []struct {
		Name   string          `json:"name"`
		Files  [][2]string     `json:"files"`
		Expect json.RawMessage `json:"expect"`
	} `json:"scopeCases"`
}

type codeSpecsGateEntryJSON struct {
	Area       string `json:"area"`
	Verdict    string `json:"verdict"`
	Resolution string `json:"resolution"`
	Note       string `json:"note"`
	Gaps       []struct {
		SectionID string `json:"sectionId"`
		Required  string `json:"required"`
		Carrier   string `json:"carrier"`
	} `json:"gaps"`
}

func (v codeSpecsGateEntryJSON) entry() som.CodeSpecsGateEntry {
	var gaps []som.CodeSpecsGateGap
	for _, g := range v.Gaps {
		gaps = append(gaps, som.CodeSpecsGateGap{
			SectionID: g.SectionID, Required: g.Required, Carrier: g.Carrier,
		})
	}
	return som.CodeSpecsGateEntry{
		Area: v.Area, Verdict: v.Verdict, Resolution: v.Resolution, Note: v.Note,
		Gaps: gaps,
	}
}

func codeSpecsExtractSummary(x *som.CodeSpecsExtract) map[string]any {
	sectionIDs, values, classNames, headlines := []any{}, []any{}, []any{}, []any{}
	for _, e := range x.Entries {
		sectionIDs = append(sectionIDs, e.SectionID)
		values = append(values, e.Value)
		classNames = append(classNames, e.ClassName)
		headlines = append(headlines, nullable(e.Headline))
	}
	projects := append([]string{}, x.Projects...)
	citable := append([]string{}, x.CitableParts...)
	return map[string]any{
		"area":         x.Area.Code,
		"canonicalId":  x.Area.CanonicalID,
		"part":         x.Area.Part,
		"documentRoot": x.DocumentRoot,
		"projects":     projects,
		"citableParts": citable,
		"entryCount":   len(x.Entries),
		"sectionIds":   sectionIDs,
		"values":       values,
		"classNames":   classNames,
		"headlines":    headlines,
	}
}

func codeSpecsGateSummary(g *som.CodeSpecsGateRecord) map[string]any {
	verdicts := []any{}
	for _, v := range g.Verdicts {
		entry := map[string]any{
			"area":       v.Area,
			"verdict":    v.Verdict,
			"resolution": nullable(v.Resolution),
			"note":       nullable(v.Note),
		}
		// Only when present, so a gap-less entry's summary is unchanged.
		if len(v.Gaps) > 0 {
			gaps := []any{}
			for _, g := range v.Gaps {
				gaps = append(gaps, map[string]any{
					"sectionId": g.SectionID,
					"required":  g.Required,
					"carrier":   g.Carrier,
				})
			}
			entry["gaps"] = gaps
		}
		verdicts = append(verdicts, entry)
	}
	return map[string]any{"verdicts": verdicts}
}

func codeSpecsScopeSummary(s *som.CodeSpecsExtractSet) map[string]any {
	inScope, excluded := []any{}, []any{}
	for _, x := range s.Extracts {
		inScope = append(inScope, x.Area.Code)
	}
	for _, e := range s.Excluded {
		excluded = append(excluded, map[string]any{
			"area":       e.Area,
			"verdict":    e.Verdict,
			"descoped":   e.Descoped,
			"entryCount": e.EntryCount,
			"source":     e.Source,
		})
	}
	return map[string]any{
		"inScope":  inScope,
		"sources":  append([]string{}, s.Sources...),
		"hasGate":  s.Gate != nil,
		"excluded": excluded,
	}
}

// rawCanon re-encodes raw JSON canonically (sorted keys), so it compares with
// canonJSON of a Go map.
func rawCanon(t *testing.T, raw json.RawMessage) string {
	return canonJSON(t, jsonAny(t, raw))
}

func recordErrMessage(err error) (string, bool) {
	var re *som.CodeSpecsRecordError
	if errors.As(err, &re) {
		return re.Message, true
	}
	return errString(err), false
}

// testCodeSpecsRecords runs codespecs_record_cases.json: every extract the
// extractor writes reads back byte-stably, the gate record round-trips and
// checks its shape, and a tree of extracts is scoped by its record with the
// reference's exact errors.
func testCodeSpecsRecords(c *checker, t *testing.T) {
	var table codeSpecsRecordTable
	readJSON(t, "codespecs_record_cases.json", &table)
	var extractTable codeSpecsExtractTable
	readJSON(t, "codespecs_extract_cases.json", &extractTable)
	catalog, err := som.CodeSpecsAreaCatalogFromJSON(extractTable.Catalog)
	if err != nil {
		t.Fatalf("load codespecs catalog: %v", err)
	}

	for _, rc := range table.ExtractReads {
		tag := "records.extractRead[" + rc.Source + "]"
		x, err := som.CodeSpecsExtractFromYaml(rc.Yaml, rc.Source)
		if err != nil {
			c.check(tag, false, err.Error())
			continue
		}
		got, want := canonJSON(t, codeSpecsExtractSummary(x)), rawCanon(t, rc.Expect)
		c.check(tag+".summary", got == want, got)
		out := x.ToYaml()
		c.check(tag+".roundTrip", out == rc.Yaml, byteDiff("ToYaml", out, rc.Yaml))
	}

	if x, err := som.CodeSpecsExtractFromYaml(
		table.ExtractMinimal.Yaml, table.ExtractMinimal.Source,
	); err != nil {
		c.check("records.extractMinimal", false, err.Error())
	} else {
		got := canonJSON(t, codeSpecsExtractSummary(x))
		c.check("records.extractMinimal",
			got == rawCanon(t, table.ExtractMinimal.Expect), got)
	}

	for _, ec := range table.ExtractErrors {
		_, err := som.CodeSpecsExtractFromYaml(ec.Yaml, ec.Source)
		msg, ok := recordErrMessage(err)
		c.check("records.extractError["+ec.Name+"]",
			ok && strings.Contains(msg, ec.MessageContains), msg)
	}

	for _, gc := range table.GateRecords {
		tag := "records.gateRecord[" + gc.Name + "]"
		g, err := som.CodeSpecsGateRecordFromYaml(gc.Yaml, "")
		if err != nil {
			c.check(tag, false, err.Error())
			continue
		}
		got := canonJSON(t, codeSpecsGateSummary(g))
		c.check(tag+".summary", got == rawCanon(t, gc.Expect), got)
		out := g.ToYaml()
		c.check(tag+".toYaml", out == gc.Yaml, byteDiff("ToYaml", out, gc.Yaml))
		err = g.CheckAgainst(catalog, "")
		c.check(tag+".checkAgainst", err == nil, errString(err))
	}

	for _, wc := range table.GateWrites {
		tag := "records.gateWrite[" + wc.Name + "]"
		entries := []som.CodeSpecsGateEntry{}
		for _, v := range wc.Verdicts {
			entries = append(entries, v.entry())
		}
		g, err := som.NewCodeSpecsGateRecord(entries, "")
		if err != nil {
			c.check(tag, false, err.Error())
			continue
		}
		out := g.ToYaml()
		c.check(tag+".yaml", out == wc.Yaml, byteDiff("ToYaml", out, wc.Yaml))
		if wc.Then != nil {
			g, err = g.WithVerdict(wc.Then.entry())
			if err != nil {
				c.check(tag+".then", false, err.Error())
				continue
			}
			out = g.ToYaml()
			c.check(tag+".thenYaml", out == wc.ThenYaml,
				byteDiff("ToYaml", out, wc.ThenYaml))
		}
	}

	for _, ec := range table.GateErrors {
		g, err := som.CodeSpecsGateRecordFromYaml(ec.Yaml, "")
		if err == nil && ec.AgainstCatalog {
			err = g.CheckAgainst(catalog, "")
		}
		msg, ok := recordErrMessage(err)
		c.check("records.gateError["+ec.Name+"]",
			ok && strings.Contains(msg, ec.MessageContains), msg)
	}

	for _, sc := range table.ScopeCases {
		tag := "records.scope[" + sc.Name + "]"
		files := []som.CodeSpecsFile{}
		for _, f := range sc.Files {
			files = append(files, som.CodeSpecsFile{Name: f[0], Text: f[1]})
		}
		var want map[string]json.RawMessage
		if err := json.Unmarshal(sc.Expect, &want); err != nil {
			t.Fatalf("%s: expect: %v", tag, err)
		}
		set, err := som.CodeSpecsExtractSetFromFiles(files)
		if rawErr, isError := want["error"]; isError {
			wantMsg := jsonString(t, rawErr)
			msg, ok := recordErrMessage(err)
			c.check(tag, ok && strings.Contains(msg, wantMsg), msg)
			continue
		}
		if err != nil {
			c.check(tag, false, err.Error())
			continue
		}
		got := canonJSON(t, codeSpecsScopeSummary(set))
		c.check(tag, got == rawCanon(t, sc.Expect), got)
	}
}

// codeSpecsGateTable mirrors corpus/codespecs_gate_cases.json — the Stage-A
// gate, A1–A5. Cases are decoded into raw key maps because the corpus tells
// "key present with null" (no schema / a catalogue without gate tables) from
// "key absent" (take the table default), which a struct field cannot.
type codeSpecsGateTable struct {
	Catalog json.RawMessage              `json:"catalog"`
	Gate    json.RawMessage              `json:"gate"`
	Schema  json.RawMessage              `json:"schema"`
	Cases   []map[string]json.RawMessage `json:"cases"`
}

func isJSONNull(raw json.RawMessage) bool {
	return raw == nil || strings.TrimSpace(string(raw)) == "null"
}

// runGateCase is the Dart harness's `_runGateCase`: a case key that is
// present overrides the table default.
func runGateCase(t *testing.T, table *codeSpecsGateTable, cs map[string]json.RawMessage, meta string) (any, error) {
	var catalogJSON map[string]json.RawMessage
	if err := json.Unmarshal(table.Catalog, &catalogJSON); err != nil {
		return nil, err
	}
	gate := table.Gate
	if v, ok := cs["gate"]; ok {
		gate = v
	}
	if !isJSONNull(gate) {
		catalogJSON["gate"] = gate
	}
	catalogBytes, err := json.Marshal(catalogJSON)
	if err != nil {
		return nil, err
	}
	catalog, err := som.CodeSpecsAreaCatalogFromJSON(catalogBytes)
	if err != nil {
		return nil, err
	}
	schemaRaw := table.Schema
	if v, ok := cs["schema"]; ok {
		schemaRaw = v
	}
	var schema *som.DocSpecsSchema
	if !isJSONNull(schemaRaw) {
		var text string
		if err := json.Unmarshal(schemaRaw, &text); err != nil {
			return nil, err
		}
		if schema, err = som.DocSpecsSchemaFromYamlText(text); err != nil {
			return nil, err
		}
	}
	modelJSON := []byte(meta)
	if v, ok := cs["model"]; ok && !isJSONNull(v) {
		modelJSON = v
	}
	model, err := som.SpecModelFromJSON(modelJSON)
	if err != nil {
		return nil, err
	}
	var state som.DocumentJson
	if err := json.Unmarshal(cs["state"], &state); err != nil {
		return nil, err
	}
	report, err := som.NewCodeSpecsGate(model, docFromState(&state), catalog, schema, "").Run()
	if err != nil {
		return nil, err
	}
	results := []any{}
	for _, r := range report.Results {
		findings := []any{}
		for _, f := range r.Findings {
			findings = append(findings, map[string]any{
				"code": f.Code, "location": f.Location, "message": f.Message,
			})
		}
		var reason any
		if !r.Ran {
			reason = r.NotRunReason
		}
		results = append(results, map[string]any{
			"check":        r.Check.Label(),
			"ran":          r.Ran,
			"notRunReason": reason,
			"findings":     findings,
		})
	}
	got := map[string]any{"passed": report.Passed(), "results": results}
	b, err := json.Marshal(got)
	if err != nil {
		return nil, err
	}
	return jsonAny(t, b), nil
}

// testCodeSpecsGate runs codespecs_gate_cases.json: each case's whole report
// against the Dart reference's.
func testCodeSpecsGate(c *checker, t *testing.T) {
	var table codeSpecsGateTable
	readJSON(t, "codespecs_gate_cases.json", &table)
	meta := readCorpus(t, "model.meta.json")
	c.check("codespecs_gate.cases", len(table.Cases) > 0, "no cases")
	for _, cs := range table.Cases {
		var name string
		_ = json.Unmarshal(cs["name"], &name)
		tag := "codespecs_gate[" + name + "]"
		got, err := runGateCase(t, &table, cs, meta)
		if err != nil {
			c.check(tag, false, err.Error())
			continue
		}
		want := jsonAny(t, cs["expect"])
		c.check(tag, reflect.DeepEqual(got, want), canonJSON(t, got)+" != "+canonJSON(t, want))
	}
}

// listMoveCaseTable mirrors corpus/list_move_cases.json — moving a list item
// (SpecDocument.MoveListItem, vsctsa44) and re-keying the review pass with the
// move's renamed map. Expectations stay generic and are compared as decoded
// JSON.
type listMoveCaseTable struct {
	Cases []struct {
		Name  string           `json:"name"`
		State som.DocumentJson `json:"state"`
		Move  struct {
			ItemPath string `json:"itemPath"`
			ToIndex  int    `json:"toIndex"`
			ToList   string `json:"toList"`
		} `json:"move"`
		Expect json.RawMessage `json:"expect"`
	} `json:"cases"`
	ReviewCases []struct {
		Name    string            `json:"name"`
		Review  json.RawMessage   `json:"review"`
		Renamed map[string]string `json:"renamed"`
		Expect  json.RawMessage   `json:"expect"`
	} `json:"reviewCases"`
}

// generic round-trips v through JSON into the dynamic shape a corpus
// expectation decodes to, so the two compare with reflect.DeepEqual.
func generic(t *testing.T, v any) any {
	var out any
	if err := json.Unmarshal([]byte(canonJSON(t, v)), &out); err != nil {
		t.Fatalf("decode: %v", err)
	}
	return out
}

func testListMove(c *checker, t *testing.T, model *som.SpecModel) {
	var table listMoveCaseTable
	readJSON(t, "list_move_cases.json", &table)
	c.check("listMove.cases", len(table.Cases) > 0, "no cases in list_move_cases.json")
	for _, cc := range table.Cases {
		doc := docFromState(&cc.State)
		result, err := doc.MoveListItem(model, cc.Move.ItemPath, cc.Move.ToIndex, cc.Move.ToList)
		var got any
		var argErr *som.SpecListMoveArgumentError
		var rangeErr *som.SpecListMoveRangeError
		var collision *som.SpecSectionIDCollision
		switch {
		case err == nil:
			got = map[string]any{
				"ok":        true,
				"path":      result.Path,
				"renamed":   result.Renamed,
				"pinnedIds": result.PinnedIDs,
				"document":  doc.ToJSON(),
			}
		case errors.As(err, &collision):
			got = map[string]any{"ok": false, "error": "collision"}
		case errors.As(err, &rangeErr):
			got = map[string]any{"ok": false, "error": "range"}
		case errors.As(err, &argErr):
			got = map[string]any{"ok": false, "error": "argument"}
		default:
			got = map[string]any{"ok": false, "error": err.Error()}
		}
		g, want := generic(t, got), jsonAny(t, cc.Expect)
		c.check("listMove["+cc.Name+"]", reflect.DeepEqual(g, want),
			"got "+canonJSON(t, g)+" want "+canonJSON(t, want))
	}
	for _, cc := range table.ReviewCases {
		var raw map[string]any
		if err := json.Unmarshal(cc.Review, &raw); err != nil {
			t.Fatalf("decode review: %v", err)
		}
		review := som.NewYamlMap()
		for k, v := range raw {
			review.Set(k, v)
		}
		rekeyed := som.RekeyReview(review, cc.Renamed)
		gotMap := map[string]any{}
		for _, k := range rekeyed.Keys() {
			gotMap[k], _ = rekeyed.Get(k)
		}
		g, want := generic(t, gotMap), jsonAny(t, cc.Expect)
		c.check("listMoveReview["+cc.Name+"]", reflect.DeepEqual(g, want),
			"got "+canonJSON(t, g)+" want "+canonJSON(t, want))
	}
}

// --- review annotations (SOM §11.9) -----------------------------------------

// annotationCase is one row of corpus/annotation_cases.json. State, ops and
// expect stay generic JSON so the comparison is against the corpus verbatim.
type annotationCase struct {
	Name      string           `json:"name"`
	State     som.DocumentJson `json:"state"`
	Qualifier *string          `json:"qualifier"`
	Now       *string          `json:"now"`
	Ops       []map[string]any `json:"ops"`
	Expect    any              `json:"expect"`
}

func opString(op map[string]any, key string) string {
	if v, ok := op[key].(string); ok {
		return v
	}
	return ""
}

func opInt(op map[string]any, key string) int {
	if v, ok := op[key].(float64); ok {
		return int(v)
	}
	return 0
}

// opDraft reads an op's `question` through som.SpecQuestionDraftFromJSON, the
// constructor a host receiving drafts as JSON uses.
func opDraft(op map[string]any) som.SpecQuestionDraft {
	raw, err := json.Marshal(op["question"])
	if err != nil {
		panic(err)
	}
	d, err := som.SpecQuestionDraftFromJSON(raw)
	if err != nil {
		panic(err)
	}
	return d
}

// corpusNow is the change time every annotation write records in the
// conformance cases (SOM §11.9.10) unless a case names its own `now`.
const corpusNow = "2026-11-07T14:05+01:00"

// runAnnotationCase is a port of the Dart harness's `_runAnnotationCase`:
// every op runs in order on one document; an op that fails answers
// `{error: true}` and changes nothing.
//
// team renders the results in the extended form team_annotation_cases.json
// pins (SOM §11.9.8); the older case files pin the form without it.
func runAnnotationCase(t *testing.T, model *som.SpecModel, tree *som.SomMetaTree, cc annotationCase, team bool) any {
	state := cc.State
	doc := docFromState(&state)
	qualifier := ""
	if cc.Qualifier != nil {
		qualifier = *cc.Qualifier
	}
	// A fixed clock, so a write's change time (SOM §11.9.10) is the same in
	// every runtime: the case's `now`, else the corpus default.
	now := corpusNow
	if cc.Now != nil {
		now = *cc.Now
	}
	results := applyAnnotationOps(t, model, tree, doc, cc.Ops, now, qualifier, team, cc.Name)
	return toGenericJSON(t, map[string]any{"results": results, "state": doc.ToJSON()})
}

// applyAnnotationOps runs annotation ops in order on doc (a port of the Dart
// harness's `_applyAnnotationOps`): the results, an op that fails answering
// `{error: true}`. caseName names the case in a fatal error.
func applyAnnotationOps(t *testing.T, model *som.SpecModel, tree *som.SomMetaTree, doc *som.SpecDocument,
	ops []map[string]any, now, qualifier string, team bool, caseName string) []any {
	form := som.SpecReviewJSONOptions{Team: team}
	api := som.NewSpecReviewAnnotationsWithClock(doc, qualifier, func() string { return now })
	results := []any{}
	for _, op := range ops {
		var result any
		var err error
		switch name := opString(op, "op"); name {
		case "list":
			list := []any{}
			for _, a := range api.List() {
				list = append(list, a.ToJSONWith(form))
			}
			result = list
		case "counts":
			result = api.Counts().ToJSONWith(form)
		case "nextId":
			result = api.NextCommentID(opInt(op, "floor"))
		case "assignIds":
			result = api.AssignCommentIDs(opInt(op, "floor"))
		case "insertComment":
			result, err = api.InsertComment(opString(op, "path"), opString(op, "field"),
				opInt(op, "afterParagraph"), opString(op, "text"), opString(op, "author"), opString(op, "id"), opString(op, "at"))
		case "insertQuestion":
			err = api.InsertQuestion(opString(op, "path"), opString(op, "field"),
				opInt(op, "afterParagraph"), opDraft(op), opString(op, "at"))
		case "insertQuestionAfterComment":
			err = api.InsertQuestionAfterComment(opString(op, "commentId"), opDraft(op), opString(op, "at"))
		case "setAnswer":
			err = api.SetAnswer(opString(op, "id"), opString(op, "answer"), opString(op, "author"), opString(op, "at"))
		case "editComment":
			err = api.EditComment(opString(op, "id"), opString(op, "text"), opString(op, "at"))
		case "resolve":
			err = api.Resolve(opString(op, "id"))
		case "applyMark":
			accept := true
			if b, ok := op["accept"].(bool); ok {
				accept = b
			}
			err = api.ApplyMark(opString(op, "path"), opString(op, "field"), opInt(op, "index"), accept)
		case "strip":
			result = api.Stripped().ToJSON()
		case "revision":
			result = api.Revision()
		case "paragraphs":
			var paras []som.SpecParagraph
			paras, err = api.Paragraphs(opString(op, "path"), opString(op, "field"))
			list := []any{}
			for _, p := range paras {
				list = append(list, p.ToJSON())
			}
			result = list
		case "listMarks":
			list := []any{}
			for _, m := range api.ListMarks(opString(op, "path")) {
				list = append(list, m.ToJSONWith(form))
			}
			result = list
		case "decideMarks":
			decisions := map[string]som.SpecMarkDecision{}
			if ds, ok := op["decisions"].(map[string]any); ok {
				for id, d := range ds {
					decisions[id] = som.SpecMarkDecision(d.(string))
				}
			}
			revision := opString(op, "revision")
			if revision == "@current" {
				revision = api.Revision()
			}
			var report som.SpecMarkReport
			report, err = api.DecideMarks(decisions, revision)
			if err == nil {
				result = report.ToJSONWith(form)
			}
		case "acceptAll":
			result = api.AcceptAllMarks(opString(op, "path")).ToJSONWith(form)
		case "rejectAll":
			result = api.RejectAllMarks(opString(op, "path")).ToJSONWith(form)
		case "removeAll":
			var report som.SpecMarkReport
			report, err = api.RemoveAllAnnotations()
			if err == nil {
				result = report.ToJSONWith(form)
			}
		case "commentChange":
			revision := opString(op, "revision")
			if revision == "@current" {
				revision = api.Revision()
			}
			result, err = api.CommentChange(opString(op, "id"), opString(op, "text"), opString(op, "author"), revision,
				opString(op, "at"))
		case "editMarkComment":
			revision := opString(op, "revision")
			if revision == "@current" {
				revision = api.Revision()
			}
			err = api.EditMarkComment(opString(op, "id"), opString(op, "text"), revision, opString(op, "at"))
		case "setMarked":
			var marked som.SpecMarkedChange
			marked, err = api.SetMarked(opString(op, "path"), opString(op, "field"), opString(op, "text"),
				opString(op, "author"), opString(op, "at"))
			if err == nil {
				result = marked.ToJSON()
			}
		case "markAgainst":
			var marked som.SpecMarkedChange
			marked, err = api.MarkAgainst(opString(op, "path"), opString(op, "field"), opString(op, "earlier"),
				opString(op, "author"), opString(op, "at"))
			if err == nil {
				result = marked.ToJSON()
			}
		case "validate":
			// The instance tier's findings as `{path, code}`: a marked typed
			// value is read as its old value (SOM §11.9.3).
			result = validationPairs(som.ValidateDocument(model, doc))
		case "typedRead":
			// The typed reading of one value, as the typed accessors read it.
			result = typedRead(model, doc, op)
		case "roundTrip":
			current := canonJSON(t, doc.ToJSON())
			yamlOK := false
			if y, e := som.EncodeYaml(doc, tree, modelVersion); e == nil {
				if back, e := som.DecodeYaml(y, tree); e == nil {
					yamlOK = canonJSON(t, back.Document.ToJSON()) == current
				}
			}
			mdOK := false
			if md, e := som.NewSpecDocumentMarkdown(model, doc).ExportRoot(model.Roots[0]); e == nil {
				if back, e := som.SpecDocumentFromMarkdown(md, model); e == nil {
					mdOK = len(back.Rejections()) == 0 && canonJSON(t, back.Document.ToJSON()) == current
				}
			}
			result = map[string]any{"yaml": yamlOK, "markdown": mdOK}
		default:
			t.Fatalf("annotations[%s]: unknown op %s", caseName, name)
		}
		if err != nil {
			var ae *som.SpecReviewAnnotationError
			if !errors.As(err, &ae) {
				t.Fatalf("annotations[%s]: unexpected error %v", caseName, err)
			}
			result = map[string]any{"error": true}
		}
		results = append(results, result)
	}
	return results
}

// testAnnotations replays annotation_cases.json: listing, counting, id
// assignment, inserting, answering, editing, resolving, applying marks,
// stripping and the YAML / Markdown round trip.
func testAnnotations(c *checker, t *testing.T, model *som.SpecModel, tree *som.SomMetaTree) {
	var table struct {
		Cases []annotationCase `json:"cases"`
	}
	readJSON(t, "annotation_cases.json", &table)
	c.check("annotations.cases", len(table.Cases) > 0, "no cases in annotation_cases.json")
	for _, cc := range table.Cases {
		got := runAnnotationCase(t, model, tree, cc, false)
		want := toGenericJSON(t, cc.Expect)
		c.check("annotations["+cc.Name+"]", reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
}

// testTeamAnnotations replays team_annotation_cases.json (SOM §11.9.8): the
// scripted cases run like annotation_cases.json with the results in their
// team form; the validationCases run like validation_cases.json over the
// corpus model.
func testTeamAnnotations(c *checker, t *testing.T, model *som.SpecModel, tree *som.SomMetaTree) {
	var table struct {
		Cases           []annotationCase `json:"cases"`
		ValidationCases []valCase        `json:"validationCases"`
	}
	readJSON(t, "team_annotation_cases.json", &table)
	c.check("teamAnnotations.cases", len(table.Cases) > 0, "no cases in team_annotation_cases.json")
	c.check("teamAnnotations.validationCases", len(table.ValidationCases) > 0,
		"no validationCases in team_annotation_cases.json")
	for _, cc := range table.Cases {
		got := runAnnotationCase(t, model, tree, cc, true)
		want := toGenericJSON(t, cc.Expect)
		c.check("teamAnnotation["+cc.Name+"]", reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
	for _, cc := range table.ValidationCases {
		state := cc.State
		var got, want [][2]string
		for _, e := range som.ValidateDocument(model, docFromState(&state)) {
			got = append(got, [2]string{e.Path, e.Code})
		}
		for _, e := range cc.Errors {
			want = append(want, [2]string{e.Path, e.Code})
		}
		c.check("teamValidate["+cc.Name+"]", pairsEq(got, want), canonJSON(t, got)+" != "+canonJSON(t, want))
	}
}

// reviewMergeCase is one case of review_merge_cases.json. base, the copies'
// documents and expect stay raw: a SOM case holds document states, a Markdown
// case strings.
type reviewMergeCase struct {
	Name   string          `json:"name"`
	Model  *string         `json:"model"`
	Format string          `json:"format"`
	Base   json.RawMessage `json:"base"`
	Copies []struct {
		MemberID    string          `json:"memberId"`
		DisplayName string          `json:"displayName"`
		Role        string          `json:"role"`
		Document    json.RawMessage `json:"document"`
	} `json:"copies"`
	Options struct {
		Team []struct {
			MemberID    string `json:"memberId"`
			DisplayName string `json:"displayName"`
			Role        string `json:"role"`
		} `json:"team"`
		Date           string `json:"date"`
		Author         string `json:"author"`
		QuestionPrefix string `json:"questionPrefix"`
	} `json:"options"`
	Expect any `json:"expect"`
}

// loadSomModel loads the real model, for the review-merge cases written
// against it.
func loadSomModel(t *testing.T) *som.SpecModel {
	b, err := os.ReadFile(filepath.Join(corpusRel, "..", "..", "tom_som_dart_v0", "meta", "spec_model.meta.json"))
	if err != nil {
		t.Fatalf("read the SOM model: %v", err)
	}
	m, err := som.SpecModelFromJSON(b)
	if err != nil {
		t.Fatalf("load the SOM model: %v", err)
	}
	return m
}

func mustUnmarshal(t *testing.T, raw json.RawMessage, v any) {
	if err := json.Unmarshal(raw, v); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
}

// runReviewMergeCase runs one review_merge_cases.json case: the merged
// document (its state, or the Markdown text) and the report; a refused merge
// answers {error: true}.
func runReviewMergeCase(t *testing.T, models map[string]*som.SpecModel, cc reviewMergeCase) any {
	options := som.SpecReviewMergeOptions{
		Date: cc.Options.Date, Author: cc.Options.Author, QuestionPrefix: cc.Options.QuestionPrefix,
	}
	for _, m := range cc.Options.Team {
		options.Team = append(options.Team, som.SpecReviewMember{
			MemberID: m.MemberID, DisplayName: m.DisplayName, Role: m.Role,
		})
	}
	member := func(k int) som.SpecReviewMember {
		x := cc.Copies[k]
		return som.SpecReviewMember{MemberID: x.MemberID, DisplayName: x.DisplayName, Role: x.Role}
	}
	var result any
	var err error
	if cc.Format == "markdown" {
		var base string
		mustUnmarshal(t, cc.Base, &base)
		var copies []som.SpecReviewedCopy[string]
		for k, x := range cc.Copies {
			var doc string
			mustUnmarshal(t, x.Document, &doc)
			copies = append(copies, som.SpecReviewedCopy[string]{SpecReviewMember: member(k), Document: doc})
		}
		var r *som.SpecReviewMergeResult[string]
		if r, err = som.MergeMarkdownReviews(base, copies, options); err == nil {
			result = map[string]any{"merged": r.Merged, "report": r.Report.ToJSON()}
		}
	} else {
		var model *som.SpecModel
		if cc.Model != nil {
			model = models[*cc.Model]
		}
		var base som.DocumentJson
		mustUnmarshal(t, cc.Base, &base)
		var copies []som.SpecReviewedCopy[*som.SpecDocument]
		for k, x := range cc.Copies {
			var state som.DocumentJson
			mustUnmarshal(t, x.Document, &state)
			copies = append(copies, som.SpecReviewedCopy[*som.SpecDocument]{
				SpecReviewMember: member(k), Document: docFromState(&state),
			})
		}
		var r *som.SpecReviewMergeResult[*som.SpecDocument]
		if r, err = som.MergeReviews(model, docFromState(&base), copies, options); err == nil {
			result = map[string]any{"merged": r.Merged.ToJSON(), "report": r.Report.ToJSON()}
		}
	}
	if err != nil {
		var me *som.SpecReviewMergeError
		if !errors.As(err, &me) {
			t.Fatalf("reviewMerge[%s]: unexpected error %v", cc.Name, err)
		}
		result = map[string]any{"error": true}
	}
	return toGenericJSON(t, result)
}

// testReviewMerge replays review_merge_cases.json: merging reviewed copies
// (SOM §11.9.9) of SOM documents, over the corpus DEMO model or the real SOM
// model, and of plain Markdown.
func testReviewMerge(c *checker, t *testing.T, model *som.SpecModel) {
	var table struct {
		Cases []reviewMergeCase `json:"cases"`
	}
	readJSON(t, "review_merge_cases.json", &table)
	c.check("reviewMerge.cases", len(table.Cases) > 0, "no cases in review_merge_cases.json")
	models := map[string]*som.SpecModel{"demo": model, "som": loadSomModel(t)}
	for _, cc := range table.Cases {
		got := runReviewMergeCase(t, models, cc)
		want := toGenericJSON(t, cc.Expect)
		c.check("reviewMerge["+cc.Name+"]", reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
}

// testInlineMarks replays inline_mark_cases.json: accepting and rejecting
// inline marks in one text (textCases), and the scripted mark review —
// revision, listMarks, decideMarks, acceptAll, rejectAll, removeAll (cases).
func testInlineMarks(c *checker, t *testing.T, model *som.SpecModel, tree *som.SomMetaTree) {
	var table struct {
		TextCases []struct {
			Name   string `json:"name"`
			Text   string `json:"text"`
			Accept string `json:"accept"`
			Reject string `json:"reject"`
		} `json:"textCases"`
		ChangeCommentTextCases []struct {
			Name    string `json:"name"`
			Text    string `json:"text"`
			Accept  string `json:"accept"`
			Reject  string `json:"reject"`
			Removed string `json:"removed"`
		} `json:"changeCommentTextCases"`
		Cases      []annotationCase `json:"cases"`
		TypedCases []annotationCase `json:"typedCases"`
	}
	readJSON(t, "inline_mark_cases.json", &table)
	c.check("inlineMarks.textCases", len(table.TextCases) > 0, "no textCases in inline_mark_cases.json")
	c.check("inlineMarks.cases", len(table.Cases) > 0, "no cases in inline_mark_cases.json")
	for _, tc := range table.TextCases {
		acc := som.ApplyInlineMarksText(tc.Text, true)
		c.check("inlineMarks.text["+tc.Name+"].accept", acc == tc.Accept,
			"got "+strconv.Quote(acc)+" want "+strconv.Quote(tc.Accept))
		rej := som.ApplyInlineMarksText(tc.Text, false)
		c.check("inlineMarks.text["+tc.Name+"].reject", rej == tc.Reject,
			"got "+strconv.Quote(rej)+" want "+strconv.Quote(tc.Reject))
	}
	c.check("inlineMarks.changeCommentTextCases", len(table.ChangeCommentTextCases) > 0,
		"no changeCommentTextCases in inline_mark_cases.json")
	for _, tc := range table.ChangeCommentTextCases {
		acc := som.DecideAllMarksText(tc.Text, true)
		c.check("inlineMarks.changeComments["+tc.Name+"].accept", acc == tc.Accept,
			"got "+strconv.Quote(acc)+" want "+strconv.Quote(tc.Accept))
		rej := som.DecideAllMarksText(tc.Text, false)
		c.check("inlineMarks.changeComments["+tc.Name+"].reject", rej == tc.Reject,
			"got "+strconv.Quote(rej)+" want "+strconv.Quote(tc.Reject))
		removed := som.ApplyInlineMarksText(tc.Text, true)
		c.check("inlineMarks.changeComments["+tc.Name+"].removed", removed == tc.Removed,
			"got "+strconv.Quote(removed)+" want "+strconv.Quote(tc.Removed))
	}
	// Typed values and headlines under review (SOM §11.9.3).
	runTypedMarkCases(c, t, "typedInlineMark", model, tree, table.TypedCases)
	for _, cc := range table.Cases {
		got := runAnnotationCase(t, model, tree, cc, false)
		want := toGenericJSON(t, cc.Expect)
		c.check("inlineMarks["+cc.Name+"]", reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
}

// answerCase is one case of answer_cases.json.
type answerCase struct {
	Name      string `json:"name"`
	Documents []struct {
		Label string           `json:"label"`
		State som.DocumentJson `json:"state"`
	} `json:"documents"`
	Path                  *string         `json:"path"`
	IncludeOpen           bool            `json:"includeOpen"`
	IncludeMarks          bool            `json:"includeMarks"`
	IncludeCommentThreads bool            `json:"includeCommentThreads"`
	Title                 *string         `json:"title"`
	Expect                json.RawMessage `json:"expect"`
}

// answerExpect is the expectation of an answer case.
type answerExpect struct {
	Extracts any    `json:"extracts"`
	Markdown string `json:"markdown"`
}

// testAnswers replays answer_cases.json: extracting a review round's
// answers, comments, open questions, inline comment threads and inline marks
// per document, and rendering them as a step folder's answers.md (SOM
// §11.9.7). Mirrors the Dart harness's `_runAnswerCase`; the markdown compares byte for byte.
func testAnswers(c *checker, t *testing.T, model *som.SpecModel) {
	var table struct {
		Cases []answerCase `json:"cases"`
	}
	readJSON(t, "answer_cases.json", &table)
	c.check("answers.cases", len(table.Cases) > 0, "no cases in answer_cases.json")
	for _, cc := range table.Cases {
		path := ""
		if cc.Path != nil {
			path = *cc.Path
		}
		var extracts []som.SpecAnswerExtract
		var extractsJSON []any
		failed := false
		for _, d := range cc.Documents {
			state := d.State
			x, err := som.ExtractAnswers(model, docFromState(&state), d.Label, path)
			if err != nil {
				c.check("answers["+cc.Name+"].extract", false, err.Error())
				failed = true
				break
			}
			extracts = append(extracts, x)
			extractsJSON = append(extractsJSON, x.ToJSON())
		}
		if failed {
			continue
		}
		var expect answerExpect
		if err := json.Unmarshal(cc.Expect, &expect); err != nil {
			t.Fatalf("answers[%s]: decode expect: %v", cc.Name, err)
		}
		got := toGenericJSON(t, extractsJSON)
		want := toGenericJSON(t, expect.Extracts)
		c.check("answers["+cc.Name+"].extracts", reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
		options := som.DefaultSpecAnswerRenderOptions()
		options.IncludeOpen = cc.IncludeOpen
		options.IncludeMarks = cc.IncludeMarks
		options.IncludeCommentThreads = cc.IncludeCommentThreads
		if cc.Title != nil {
			options.Title = *cc.Title
		}
		md := som.RenderAnswers(extracts, options)
		c.check("answers["+cc.Name+"].markdown", md == expect.Markdown,
			byteDiff("answers["+cc.Name+"].markdown", md, expect.Markdown))
	}
}

// readBlank reads a value of white space alone as empty.
func readBlank(v string) string {
	if strings.TrimSpace(v) == "" {
		return ""
	}
	return v
}

// testChangeMarks replays change_mark_cases.json: writing a change as inline
// marks in one text (textCases), and the scripted setMarked / markAgainst
// ops (cases).
func testChangeMarks(c *checker, t *testing.T, model *som.SpecModel, tree *som.SomMetaTree) {
	var table struct {
		TextCases []struct {
			Name   string `json:"name"`
			Old    string `json:"old"`
			New    string `json:"new"`
			Marked string `json:"marked"`
			Exact  bool   `json:"exact"`
			Accept string `json:"accept"`
			Reject string `json:"reject"`
		} `json:"textCases"`
		StretchCases []struct {
			Name       string `json:"name"`
			Before     string `json:"before"`
			Old        string `json:"old"`
			New        string `json:"new"`
			After      string `json:"after"`
			Marked     string `json:"marked"`
			Exact      bool   `json:"exact"`
			AcceptLine string `json:"acceptLine"`
			RejectLine string `json:"rejectLine"`
		} `json:"stretchCases"`
		Cases      []annotationCase `json:"cases"`
		TypedCases []annotationCase `json:"typedCases"`
	}
	readJSON(t, "change_mark_cases.json", &table)
	c.check("changeMarks.textCases", len(table.TextCases) > 0, "no textCases in change_mark_cases.json")
	c.check("changeMarks.cases", len(table.Cases) > 0, "no cases in change_mark_cases.json")
	for _, tc := range table.TextCases {
		r := som.MarkChangeText(tc.Old, tc.New)
		c.check("changeMarks.text["+tc.Name+"].marked", r.Text == tc.Marked,
			"got "+strconv.Quote(r.Text)+" want "+strconv.Quote(tc.Marked))
		c.check("changeMarks.text["+tc.Name+"].exact", r.Exact == tc.Exact,
			"got "+strconv.FormatBool(r.Exact)+" want "+strconv.FormatBool(tc.Exact))
		acc := som.ApplyInlineMarksText(tc.Marked, true)
		c.check("changeMarks.text["+tc.Name+"].accept", acc == tc.Accept,
			"got "+strconv.Quote(acc)+" want "+strconv.Quote(tc.Accept))
		rej := som.ApplyInlineMarksText(tc.Marked, false)
		c.check("changeMarks.text["+tc.Name+"].reject", rej == tc.Reject,
			"got "+strconv.Quote(rej)+" want "+strconv.Quote(tc.Reject))
		// An exact change gives the new value back on accept and the old one
		// on reject; a value of white space alone reads as empty (a mark
		// alone on its line is a whole line, SOM §11.9.3).
		if tc.Exact {
			c.check("changeMarks.text["+tc.Name+"].acceptIsNew", readBlank(acc) == readBlank(tc.New),
				"got "+strconv.Quote(acc)+" want "+strconv.Quote(tc.New))
			c.check("changeMarks.text["+tc.Name+"].rejectIsOld", readBlank(rej) == readBlank(tc.Old),
				"got "+strconv.Quote(rej)+" want "+strconv.Quote(tc.Old))
		}
	}
	// A stretch of a line, the line's text around it (SOM §11.9.3): marked
	// inline and checked in its line, never with whole-line marks.
	c.check("changeMarks.stretchCases", len(table.StretchCases) > 0, "no stretchCases in change_mark_cases.json")
	for _, sc := range table.StretchCases {
		label := "changeMarks.stretch[" + sc.Name + "]"
		r := som.MarkChangeTextInLine(sc.Old, sc.New, sc.Before, sc.After)
		c.check(label+".marked", r.Text == sc.Marked,
			"got "+strconv.Quote(r.Text)+" want "+strconv.Quote(sc.Marked))
		c.check(label+".exact", r.Exact == sc.Exact,
			"got "+strconv.FormatBool(r.Exact)+" want "+strconv.FormatBool(sc.Exact))
		line := sc.Before + r.Text + sc.After
		acc := som.ApplyInlineMarksText(line, true)
		c.check(label+".acceptLine", acc == sc.AcceptLine,
			"got "+strconv.Quote(acc)+" want "+strconv.Quote(sc.AcceptLine))
		rej := som.ApplyInlineMarksText(line, false)
		c.check(label+".rejectLine", rej == sc.RejectLine,
			"got "+strconv.Quote(rej)+" want "+strconv.Quote(sc.RejectLine))
		if r.Exact {
			wantNew := som.ApplyInlineMarksText(sc.Before+sc.New+sc.After, true)
			c.check(label+".acceptIsNew", sc.AcceptLine == wantNew,
				"got "+strconv.Quote(sc.AcceptLine)+" want "+strconv.Quote(wantNew))
			wantOld := som.ApplyInlineMarksText(sc.Before+sc.Old+sc.After, false)
			c.check(label+".rejectIsOld", sc.RejectLine == wantOld,
				"got "+strconv.Quote(sc.RejectLine)+" want "+strconv.Quote(wantOld))
		}
	}
	// Typed values and headlines written as marks (SOM §11.9.3).
	runTypedMarkCases(c, t, "typedChangeMark", model, tree, table.TypedCases)
	for _, cc := range table.Cases {
		got := runAnnotationCase(t, model, tree, cc, false)
		want := toGenericJSON(t, cc.Expect)
		c.check("changeMarks["+cc.Name+"]", reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
}

// generationUnitCaseTable mirrors corpus/generation_unit_cases.json — the
// generation-unit register (SOM §11.2): SpecGenerationUnits, MappingFor,
// SpecDefaultUnits, a section's units override and SpecStandardEmitters.
type generationUnitCaseTable struct {
	StandardEmitters []string `json:"standardEmitters"`
	Areas            []string `json:"areas"`
	Cases            []struct {
		Name     string           `json:"name"`
		State    som.DocumentJson `json:"state"`
		Sections []string         `json:"sections"`
		Expect   json.RawMessage  `json:"expect"`
	} `json:"cases"`
}

func testGenerationUnits(c *checker, t *testing.T, model *som.SpecModel) {
	var table generationUnitCaseTable
	readJSON(t, "generation_unit_cases.json", &table)
	c.check("generationUnits.standardEmitters",
		reflect.DeepEqual(som.SpecStandardEmitters, table.StandardEmitters),
		"got "+canonJSON(t, som.SpecStandardEmitters)+" want "+canonJSON(t, table.StandardEmitters))
	c.check("generationUnits.cases", len(table.Cases) > 0, "no cases in generation_unit_cases.json")
	for _, cc := range table.Cases {
		doc := docFromState(&cc.State)
		units := som.SpecGenerationUnits(model, doc)
		unitRecords := []any{}
		mappingFor := map[string]any{}
		for _, u := range units {
			mappings := []any{}
			for _, m := range u.Mappings {
				mappings = append(mappings, map[string]any{"area": m.Area, "mapping": m.Mapping})
			}
			emitters := append([]string{}, u.Emitters...)
			unitRecords = append(unitRecords, map[string]any{
				"unitId":   u.UnitID,
				"kind":     u.Kind,
				"path":     u.Path,
				"mappings": mappings,
				"emitters": emitters,
			})
			perArea := map[string]any{}
			for _, a := range table.Areas {
				if mapper, ok := u.MappingFor(a); ok {
					perArea[a] = mapper
				} else {
					perArea[a] = nil
				}
			}
			mappingFor[u.UnitID] = perArea
		}
		defaultUnits := map[string]any{}
		for _, a := range table.Areas {
			defaultUnits[a] = append([]string{}, som.SpecDefaultUnits(units, a)...)
		}
		sectionUnits := map[string]any{}
		for _, p := range cc.Sections {
			if v, ok := doc.Units(p); ok {
				sectionUnits[p] = v
			} else {
				sectionUnits[p] = nil
			}
		}
		got := generic(t, map[string]any{
			"units":        unitRecords,
			"mappingFor":   mappingFor,
			"defaultUnits": defaultUnits,
			"sectionUnits": sectionUnits,
		})
		want := toGenericJSON(t, cc.Expect)
		c.check("generationUnits["+cc.Name+"]", reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
}

// typedValueCase mirrors one case of corpus/typed_value_cases.json: what each
// numeric type reads the input as, written back by its formatter (nil when
// refused), and whether the text is readable for each type. Num is absent for
// a whole value written as a double (a property of the language, not the SOM).
type typedValueCase struct {
	Input    string          `json:"input"`
	Int      *string         `json:"int"`
	Double   *string         `json:"double"`
	Num      json.RawMessage `json:"num"`
	Readable struct {
		Int    bool `json:"int"`
		Double bool `json:"double"`
		Num    bool `json:"num"`
	} `json:"readable"`
}

// testTypedValues replays the canonical typed-value reading (decision
// tspubnondart20 (a), the TypeScript runtime's reading).
func testTypedValues(c *checker, t *testing.T) {
	var table struct {
		Cases []typedValueCase `json:"cases"`
	}
	readJSON(t, "typed_value_cases.json", &table)
	show := func(s *string) string {
		if s == nil {
			return "null"
		}
		return strconv.Quote(*s)
	}
	same := func(got, want *string) bool {
		if got == nil || want == nil {
			return got == nil && want == nil
		}
		return *got == *want
	}
	for _, tc := range table.Cases {
		name := "typedValues[" + strconv.Quote(tc.Input) + "]"
		var gotInt, gotDouble *string
		if n, ok := som.SomParseInt(tc.Input); ok {
			s := som.SomFormatInt(n)
			gotInt = &s
		}
		if f, ok := som.SomParseDouble(tc.Input); ok {
			s := som.SomFormatDouble(f)
			gotDouble = &s
		}
		c.check(name+".int", same(gotInt, tc.Int), show(gotInt)+" != "+show(tc.Int))
		c.check(name+".double", same(gotDouble, tc.Double), show(gotDouble)+" != "+show(tc.Double))
		if tc.Num != nil {
			var wantNum *string
			if err := json.Unmarshal(tc.Num, &wantNum); err != nil {
				t.Fatalf("%s: num: %v", name, err)
			}
			var gotNum *string
			if v, ok := som.SomParseNum(tc.Input); ok {
				var s string
				switch n := v.(type) {
				case int:
					s = som.SomFormatInt(n)
				case float64:
					s = som.SomFormatNum(n)
				}
				gotNum = &s
			}
			c.check(name+".num", same(gotNum, wantNum), show(gotNum)+" != "+show(wantNum))
		}
		c.check(name+".readable.int", som.SomTypedTextReadable("int", tc.Input) == tc.Readable.Int, "")
		c.check(name+".readable.double", som.SomTypedTextReadable("double", tc.Input) == tc.Readable.Double, "")
		c.check(name+".readable.num", som.SomTypedTextReadable("num?", tc.Input) == tc.Readable.Num, "")
	}
}

// impactWalkCaseTable mirrors corpus/impact_walk_cases.json — the impact walk
// of the tom_specs change mode: SpecImpactWalk, SpecImpactLevelOf,
// SpecImpactDocumentFiles and SpecImpactWalkMarkdown.
type impactWalkCaseTable struct {
	Cases []struct {
		Name      string                     `json:"name"`
		Model     json.RawMessage            `json:"model"`
		Documents map[string]json.RawMessage `json:"documents"`
		Listing   []string                   `json:"listing"`
		Tests     []som.SpecImpactFolder     `json:"tests"`
		Code      []som.SpecImpactFolder     `json:"code"`
		Expect    map[string]json.RawMessage `json:"expect"`
	} `json:"cases"`
}

// corpusOrInline returns a corpus file's bytes when raw is a JSON string (the
// file name), else raw itself (an inline object).
func corpusOrInline(t *testing.T, raw json.RawMessage) []byte {
	var name string
	if err := json.Unmarshal(raw, &name); err == nil {
		return []byte(readCorpus(t, name))
	}
	return raw
}

func testImpactWalk(c *checker, t *testing.T) {
	var table impactWalkCaseTable
	readJSON(t, "impact_walk_cases.json", &table)
	c.check("impactWalk.cases", len(table.Cases) > 0, "no cases in impact_walk_cases.json")
	for _, cc := range table.Cases {
		model, err := som.SpecModelFromJSON(corpusOrInline(t, cc.Model))
		if err != nil {
			t.Fatalf("impactWalk[%s]: model: %v", cc.Name, err)
		}
		documents := map[string]*som.SpecDocument{}
		for typ, raw := range cc.Documents {
			var state som.DocumentJson
			if err := json.Unmarshal(corpusOrInline(t, raw), &state); err != nil {
				t.Fatalf("impactWalk[%s]: document %s: %v", cc.Name, typ, err)
			}
			documents[typ] = docFromState(&state)
		}
		walk, err := som.SpecImpactWalk(model, documents)
		if err != nil {
			t.Fatalf("impactWalk[%s]: %v", cc.Name, err)
		}
		level := som.SpecImpactLevelOf(model, walk, cc.Listing, cc.Tests, cc.Code)
		walkJSON := []any{}
		for _, w := range walk {
			walkJSON = append(walkJSON, w.ToJSON())
		}
		got := map[string]any{
			"walk":          generic(t, walkJSON),
			"level":         generic(t, level.ToJSON()),
			"documentFiles": generic(t, som.SpecImpactDocumentFiles(cc.Listing)),
		}
		for _, key := range []string{"walk", "level", "documentFiles"} {
			want := toGenericJSON(t, cc.Expect[key])
			c.check("impactWalk["+cc.Name+"]."+key, reflect.DeepEqual(got[key], want),
				"got "+canonJSON(t, got[key])+" want "+canonJSON(t, want))
		}
		var wantMarkdown string
		if err := json.Unmarshal(cc.Expect["markdown"], &wantMarkdown); err != nil {
			t.Fatalf("impactWalk[%s]: markdown: %v", cc.Name, err)
		}
		gotMarkdown := som.SpecImpactWalkMarkdown(walk, &level)
		c.check("impactWalk["+cc.Name+"].markdown", gotMarkdown == wantMarkdown,
			byteDiff("markdown", gotMarkdown, wantMarkdown))
	}
}
