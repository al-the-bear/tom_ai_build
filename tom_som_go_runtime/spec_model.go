package somruntime

// spec_model.go — in-memory representation of the exported TomSpecs class graph
// (the spec-model meta-data file), a faithful port of
// `tom_som_dart_runtime/lib/src/spec_model.dart` (and the TypeScript
// `spec_model.ts`).
//
// The model is a class graph, not an expanded tree: each class appears once and
// field elementType / type references are followed on demand by a traversal.
// This is the "reflection" surface — it describes any document's structure,
// independent of the values a concrete document holds.

import (
	"encoding/json"
	"regexp"
	"strconv"
	"strings"
	"time"
)

// Field render kinds, mirroring the exporter's classification.
const (
	SpecFieldKindList    = "list"
	SpecFieldKindForm    = "form"
	SpecFieldKindSection = "section"
	SpecFieldKindContent = "content"
	SpecFieldKindEnum    = "enum"
	SpecFieldKindComplex = "complex"
	SpecFieldKindScalar  = "scalar"
)

var fieldKindValues = map[string]bool{
	SpecFieldKindList:    true,
	SpecFieldKindForm:    true,
	SpecFieldKindSection: true,
	SpecFieldKindContent: true,
	SpecFieldKindEnum:    true,
	SpecFieldKindComplex: true,
	SpecFieldKindScalar:  true,
}

// ParseFieldKind parses a raw kind string, falling back to scalar.
func ParseFieldKind(raw string) string {
	if fieldKindValues[raw] {
		return raw
	}
	return SpecFieldKindScalar
}

// SpecAnnotation is a single annotation captured losslessly from the model
// source (som_multiplatform_spec_model.md §5.3): its name and the resolved
// argument map.
type SpecAnnotation struct {
	Name      string                 `json:"name"`
	Arguments map[string]interface{} `json:"arguments"`
	// rawArguments is the JSON text Arguments was decoded from (nil for an
	// annotation built in code): the link readers take the key order of a
	// string → string argument from it (spec_model_links.go).
	rawArguments json.RawMessage
}

// Argument returns the resolved value of a named annotation argument.
func (a *SpecAnnotation) Argument(key string) interface{} {
	if a.Arguments == nil {
		return nil
	}
	return a.Arguments[key]
}

// KindLink is a list-valued taxonomy annotation: a set of enum codes plus an
// optional explanatory note.
//
// The model states where a subtree is headed with two such annotations, which
// share this shape exactly — `@CodeSpecKind(List<CodeSpecPart>, {note})` names
// the CodeSpecs part(s) a section type must be realised as
// (`codespecs_mapping.md` §9.1/§9.5), and
// `@FollowUpKind(List<FollowUpProcess>, {note})` names the downstream
// *process(es)* a non-code subtree feeds (codespecs_mapping.md §8.3). One reader
// serves both; which annotation a link came from is expressed by which accessor
// produced it.
//
// Obtaining a link at all means the annotation is present. That matters: a node
// with no link (a nil *KindLink) has not been classified yet, whereas a link
// with empty Kinds is a recorded decision that the section belongs to no member
// of that taxonomy. The two are different statements, so they are a nil pointer
// and an empty slice rather than one nullable list.
type KindLink struct {
	// Kinds are the enum code names with their type prefix stripped —
	// `validation`, not `CodeSpecPart.validation`; `doc`, not
	// `FollowUpProcess.doc`.
	//
	// Both annotations are list-valued because one section can be realised as
	// several parts, or feed several processes; consumers must handle all of
	// them, not just the first.
	Kinds []string
	// Note is the annotation's free-text `note`, explaining the classification;
	// "" when it carries none (this package's usual absent-string convention).
	Note string
}

// NoArtifactLink is the third routing verdict: `@NoArtifact(NoArtifactReason,
// {note})` — the section feeds neither a CodeSpecs part nor a follow-up process
// (`codespecs_mapping.md` §8.3).
//
// Single-valued where KindLink is a list, and the asymmetry is the point: a
// section can feed several parts or several processes at once, but it is
// unrouted for exactly one reason. That reason is what makes the absence of the
// other two markers readable as a decision rather than an omission, which is
// what `tom_specs_model_rules.md` §10.2 invariant `ROUTE-TOTAL` checks.
type NoArtifactLink struct {
	// Reason is the `NoArtifactReason` code name with its type prefix stripped —
	// `container`, not `NoArtifactReason.container`. One of `container`,
	// `overview`, `view`.
	Reason string
	// Note is the annotation's free-text `note`, "" when it carries none. On an
	// `overview` this customarily names the routed section that states the
	// material normatively.
	Note string
}

// --- shared annotation reading ----------------------------------------------
//
// The reference keeps these lookups in one `mixin AnnotatedSpecNode` shared by
// its class and field nodes. Go has no mixins, so the bodies live here as
// package functions over the annotation slice and SpecClass / SpecField each
// expose them as one-line methods — the same "defined once" property, spelled
// the way the rest of this package already spells shared behaviour.

// annotationNamed returns the annotation named name, or nil when absent.
func annotationNamed(annotations []*SpecAnnotation, name string) *SpecAnnotation {
	for _, a := range annotations {
		if a.Name == name {
			return a
		}
	}
	return nil
}

// kindLinkFrom reads a KindLink out of the annotation named name, taking the
// code list from the argument named listArgument — `kinds` for `@CodeSpecKind`,
// `processes` for `@FollowUpKind`. Returns nil when the node carries no such
// annotation (see KindLink for why absent and empty differ).
func kindLinkFrom(annotations []*SpecAnnotation, name, listArgument string) *KindLink {
	a := annotationNamed(annotations, name)
	if a == nil {
		return nil
	}
	kinds := []string{}
	if raw, ok := a.Argument(listArgument).([]interface{}); ok {
		for _, k := range raw {
			if k == nil {
				continue
			}
			kinds = append(kinds, StripEnumPrefix(bridgeStr(k)))
		}
	}
	return &KindLink{Kinds: kinds, Note: bridgeStr(a.Argument("note"))}
}

// noArtifactLinkFrom reads the `@NoArtifact` verdict, or nil when the node
// carries no such annotation. An annotation with no `reason` argument reads as
// `container`, the reference's default.
func noArtifactLinkFrom(annotations []*SpecAnnotation) *NoArtifactLink {
	a := annotationNamed(annotations, "NoArtifact")
	if a == nil {
		return nil
	}
	reason := "container"
	if raw := a.Argument("reason"); raw != nil {
		reason = bridgeStr(raw)
	}
	return &NoArtifactLink{
		Reason: StripEnumPrefix(reason),
		Note:   bridgeStr(a.Argument("note")),
	}
}

// StripEnumPrefix turns `CodeSpecPart.validation` into `validation`. A name
// already given bare is returned unchanged, so readers do not depend on how the
// exporter chose to spell the enum constant. Splitting on the last dot rather
// than a fixed prefix keeps this working for any code enum the model adds.
func StripEnumPrefix(raw string) string {
	if dot := strings.LastIndex(raw, "."); dot >= 0 {
		return raw[dot+1:]
	}
	return raw
}

// FormFieldSpec is a single form field within a @Form content section.
type FormFieldSpec struct {
	Name     string `json:"name"`
	Label    string `json:"label"`
	Type     string `json:"type"`
	Hint     string `json:"hint"`
	Required bool   `json:"required"`
	// EnumValues holds the enum constant names when Type is a model enum;
	// empty for non-enum field types. Lets consumers validate and convert
	// values without the analyzer.
	EnumValues []string `json:"enumValues"`
	// RefersTo holds the registry key(s) this field's value is an id drawn
	// from, each written `<SECTIONID>.<formFieldName>`; empty for a
	// non-reference field. A reference field holds a free-text id that must
	// already be declared by some entry of the named registry, so a runtime can
	// resolve it and report a dangling id instead of generating broken code.
	RefersTo []string `json:"refersTo"`
	// CountOf holds the entries this field's value counts (`Field.countOf`,
	// vsctsa43), each `<SECTIONID>` or `<SECTIONID>.<formField>=<value>`;
	// empty for a field that states no count. The instance tier holds the
	// stated number to the document (`countMismatch`).
	CountOf []string `json:"countOf"`
	// Multiple is whether this reference field holds several comma-separated
	// ids (`Field.multiple`, uamtc17); a reference field without it holds one,
	// and the instance tier reports a list in it (`multipleReferences`).
	Multiple bool `json:"multiple"`
	// ProductOf holds the operands this field's value is the product of
	// (`Field.productOf`, uamtc10), each `<field>` (a field of the same form)
	// or `<FORMSID>.<field>` (a field of the form beside it); empty for a field
	// that states no product. The instance tier holds the stated number to the
	// operands (`derivedValueMismatch`).
	ProductOf []string `json:"productOf"`
	// RankOf names the sibling field of the same form whose score this field's
	// value ranks, highest first (`Field.rankOf`, uamtc10); empty for a field
	// that states no rank.
	RankOf string `json:"rankOf"`
	// Code is whether the value is code rather than prose (`Field.code`): the
	// markdown codec writes it as an inline code span and unwraps it on import
	// (SOM §11.4 rule 8). Omitted from the export when false.
	Code bool `json:"code"`
	// URL is whether the value is a URL (`Field.url`): stored bare and never
	// normalized as Markdown; the markdown codec writes a value that is one
	// URL as an autolink and reads the autolink back bare (SOM §11.3, §11.4).
	// Omitted from the export when false.
	URL bool `json:"url"`
	// MultiParagraph is whether the field's values hold paragraphs or blocks
	// (`Field.multiParagraph`): the markdown renderer writes them as a
	// `Field:` paragraph, never as a row of the form table (SOM §11.4).
	// Omitted from the export when false.
	MultiParagraph bool `json:"multiParagraph"`
	// Deprecated is why the field is deprecated and where its value belongs
	// now (`Field.deprecated`), or "" for a live field. The writers refuse a
	// non-empty value for a deprecated field (SpecEditor.SetFormValue) and
	// DeprecatedFieldFindings reports a filled one as a warning.
	Deprecated string `json:"deprecated"`
	// DerivedFrom is the derivation this field's value follows
	// (`Field.derivedFrom`, `tom_specs_model_rules.md` §9.7), or nil when it
	// states none.
	DerivedFrom *SpecDerivation `json:"-"`
	// InverseOf names the other ends of the link this reference field is one
	// end of (`Field.inverseOf`), or nil when it states none.
	InverseOf *SpecInverseOf `json:"-"`
	// SummaryOf is the detailed list this multi-valued reference field
	// summarises (`Field.summaryOf`), or nil when it states none.
	SummaryOf *SpecSummaryOf `json:"-"`
}

// SpecField is a single field of a SpecClass.
type SpecField struct {
	Name string `json:"name"`
	Kind string `json:"kind"`
	Doc  string `json:"doc"`
	Help string `json:"help"`
	// Headline is the `@Headline(text)` default headline (YRD4), "" when
	// unannotated. Render precedence: stored headline > this default > name
	// derivation.
	Headline           string            `json:"headline"`
	SectionID          string            `json:"sectionId"`
	SectionIDPattern   string            `json:"sectionIdPattern"`
	SerializationOrder *int              `json:"serializationOrder"`
	ElementType        string            `json:"elementType"`
	ElementIsComplex   bool              `json:"elementIsComplex"`
	Min                *int              `json:"min"`
	ContentType        string            `json:"contentType"`
	SectionType        string            `json:"sectionType"`
	EnumType           string            `json:"enumType"`
	EnumValues         []string          `json:"enumValues"`
	Type               string            `json:"type"`
	FormFields         []*FormFieldSpec  `json:"formFields"`
	Annotations        []*SpecAnnotation `json:"annotations"`
}

// IsExpandable reports whether expanding this field reveals further tree nodes.
func (f *SpecField) IsExpandable() bool {
	return f.Kind == SpecFieldKindList || f.Kind == SpecFieldKindComplex
}

// Annotation returns the named annotation on this field, or nil.
func (f *SpecField) Annotation(name string) *SpecAnnotation {
	return annotationNamed(f.Annotations, name)
}

// HasAnnotation reports whether the annotation named name is present on this
// field. For markers that carry no arguments, presence *is* the whole statement.
func (f *SpecField) HasAnnotation(name string) bool {
	return f.Annotation(name) != nil
}

// CodeSpecKind returns the `@CodeSpecKind` link, or nil when this field carries
// no such annotation. A field-level link overrides its class's routing for that
// field alone.
func (f *SpecField) CodeSpecKind() *KindLink {
	return kindLinkFrom(f.Annotations, "CodeSpecKind", "kinds")
}

// FollowUpKind returns the `@FollowUpKind` link, or nil when this field carries
// no such annotation — which downstream process(es) this subtree feeds instead
// of becoming CodeSpecs code (codespecs_mapping.md §8.3).
func (f *SpecField) FollowUpKind() *KindLink {
	return kindLinkFrom(f.Annotations, "FollowUpKind", "processes")
}

// NoArtifact returns the `@NoArtifact` verdict, or nil when this field carries
// no such annotation — the recorded decision that the section produces nothing
// downstream (`codespecs_mapping.md` §8.3).
func (f *SpecField) NoArtifact() *NoArtifactLink {
	return noArtifactLinkFrom(f.Annotations)
}

// SpecClass is a model class with its fields.
type SpecClass struct {
	Name      string `json:"name"`
	SectionID string `json:"sectionId"`
	Doc       string `json:"doc"`
	Help      string `json:"help"`
	// Headline is the class-level `@Headline(text)` default headline (YRD4),
	// "" when unannotated. A field-level `@Headline` on the instantiating
	// field wins over this.
	Headline    string            `json:"headline"`
	MapsTo      string            `json:"mapsTo"`
	DetailedIn  string            `json:"detailedIn"`
	Fields      []*SpecField      `json:"fields"`
	Annotations []*SpecAnnotation `json:"annotations"`
}

// FieldNamed returns the field with the given name, or nil.
func (c *SpecClass) FieldNamed(name string) *SpecField {
	for _, f := range c.Fields {
		if f.Name == name {
			return f
		}
	}
	return nil
}

// Annotation returns the named annotation on this class, or nil.
func (c *SpecClass) Annotation(name string) *SpecAnnotation {
	return annotationNamed(c.Annotations, name)
}

// HasAnnotation reports whether the annotation named name is present on this
// class. For markers that carry no arguments, presence *is* the whole statement.
func (c *SpecClass) HasAnnotation(name string) bool {
	return c.Annotation(name) != nil
}

// CodeSpecKind returns the `@CodeSpecKind` link, or nil when this class carries
// no such annotation. See KindLink for why absent and empty differ.
func (c *SpecClass) CodeSpecKind() *KindLink {
	return kindLinkFrom(c.Annotations, "CodeSpecKind", "kinds")
}

// FollowUpKind returns the `@FollowUpKind` link, or nil when this class carries
// no such annotation — which downstream process(es) this subtree feeds instead
// of becoming CodeSpecs code (codespecs_mapping.md §8.3).
func (c *SpecClass) FollowUpKind() *KindLink {
	return kindLinkFrom(c.Annotations, "FollowUpKind", "processes")
}

// NoArtifact returns the `@NoArtifact` verdict, or nil when this class carries
// no such annotation — the recorded decision that the section produces nothing
// downstream (`codespecs_mapping.md` §8.3).
func (c *SpecClass) NoArtifact() *NoArtifactLink {
	return noArtifactLinkFrom(c.Annotations)
}

// SpecRoot is a document root (a class carrying @Document).
type SpecRoot struct {
	Type        string `json:"type"`
	Title       string `json:"title"`
	SectionID   string `json:"sectionId"`
	Description string `json:"description"`
	Doc         string `json:"doc"`
}

// DefaultMaxSnapshotAge is how old a snapshot may get before CheckStamp calls
// it aged.
//
// A fortnight: long enough that a healthy working copy is never nagged, short
// enough that structural feedback keyed to a snapshot's paths is not recorded
// against a model that has moved past them.
const DefaultMaxSnapshotAge = 14 * 24 * time.Hour

// stampPattern is the generation-stamp timestamp grammar, spelled out rather
// than delegated to time.Parse: `YYYY-MM-DDTHH:MM:SS`, an optional fractional
// part, and an optional `Z` / `±HH:MM` / `±HHMM` offset.
//
// Every SOM runtime carries this same grammar. Delegating to each platform's
// own parser would make the accepted set differ by language — several of the
// nine have no date library at all — and a stamp that reads on one platform and
// not another is exactly the divergence the shared corpus exists to catch.
var stampPattern = regexp.MustCompile(
	`^(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|z|[+-]\d{2}:?\d{2})?$`)

// daysInMonth is the length of month in year, Gregorian. Used to reject a day
// that does not exist rather than letting it roll into the next month:
// time.Date would turn 31 February into 3 March, while several other SOM
// runtimes' date types reject it outright — so the grammar rejects it
// everywhere.
func daysInMonth(year, month int) int {
	if month != 2 {
		return [12]int{31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}[month-1]
	}
	if year%4 == 0 && (year%100 != 0 || year%400 == 0) {
		return 29
	}
	return 28
}

// ParseStampTimestamp parses a generation-stamp timestamp to UTC, returning nil
// when it is unreadable.
//
// A timestamp carrying no zone is read as UTC — a staleness verdict that
// changed with the reader's timezone would be a defect in its own right, and
// one the other eight SOM runtimes could not mirror anyway (several have no
// timezone database).
//
// Anything outside the grammar — or carrying an out-of-range field — degrades
// to nil rather than erroring: an unreadable stamp is not worth failing a whole
// model over.
func ParseStampTimestamp(raw string) *time.Time {
	m := stampPattern.FindStringSubmatch(strings.TrimSpace(raw))
	if m == nil {
		return nil
	}
	year, _ := strconv.Atoi(m[1])
	month, _ := strconv.Atoi(m[2])
	day, _ := strconv.Atoi(m[3])
	hour, _ := strconv.Atoi(m[4])
	minute, _ := strconv.Atoi(m[5])
	second, _ := strconv.Atoi(m[6])
	if month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month) {
		return nil
	}
	if hour > 23 || minute > 59 || second > 59 {
		return nil
	}
	// Right-pad the fraction to nanoseconds; a longer fraction is truncated.
	frac := m[7]
	if len(frac) > 9 {
		frac = frac[:9]
	}
	frac += strings.Repeat("0", 9-len(frac))
	nanos, _ := strconv.Atoi(frac)
	value := time.Date(year, time.Month(month), day, hour, minute, second, nanos, time.UTC)
	if zone := m[8]; zone != "" && zone != "Z" && zone != "z" {
		digits := strings.ReplaceAll(zone[1:], ":", "")
		oh, _ := strconv.Atoi(digits[:2])
		om, _ := strconv.Atoi(digits[2:])
		offset := time.Duration(oh)*time.Hour + time.Duration(om)*time.Minute
		if zone[0] == '-' {
			value = value.Add(offset)
		} else {
			value = value.Add(-offset)
		}
	}
	return &value
}

// SpecModelStampCheck is the outcome of checking a loaded snapshot's generation
// stamp against its own payload and against the clock — see
// SpecModel.CheckStamp.
//
// The two findings are independent and can both hold at once: IsAged says the
// snapshot is probably behind the live model, while CountsDisagree says the
// file no longer describes itself correctly. Only the second is a defect in the
// file.
type SpecModelStampCheck struct {
	// Age is how long ago the snapshot was generated, or nil when it carries no
	// generatedAt (an older export, or a hand-built model).
	Age *time.Duration
	// MaxAge is the threshold Age was judged against.
	MaxAge time.Duration
	// DeclaredClassCount is the class count the stamp declares, or nil.
	DeclaredClassCount *int
	// ActualClassCount is the number of classes the payload actually carries.
	ActualClassCount int
	// DeclaredRootCount is the document-root count the stamp declares, or nil.
	DeclaredRootCount *int
	// ActualRootCount is the number of roots the payload actually carries.
	ActualRootCount int
}

// IsAged reports whether the snapshot is older than MaxAge. Always false when
// it carries no generatedAt — an unknown age is not evidence of a stale one.
func (c SpecModelStampCheck) IsAged() bool {
	return c.Age != nil && *c.Age > c.MaxAge
}

// ClassCountDisagrees reports whether the declared and actual class counts
// differ.
//
// An absent declaration is not a disagreement: older snapshots predate the
// stamp keys, and reading absent as 0 would make every one of them look
// corrupt.
func (c SpecModelStampCheck) ClassCountDisagrees() bool {
	return c.DeclaredClassCount != nil && *c.DeclaredClassCount != c.ActualClassCount
}

// RootCountDisagrees reports whether the declared and actual root counts
// differ. Absent declarations are ignored, as for ClassCountDisagrees.
func (c SpecModelStampCheck) RootCountDisagrees() bool {
	return c.DeclaredRootCount != nil && *c.DeclaredRootCount != c.ActualRootCount
}

// CountsDisagree reports whether either declared size disagrees with the
// payload.
//
// The exporter derives both counts *from* the payload it writes, so a
// disagreement cannot arise from a normal export — it means the file was edited
// or truncated afterwards.
func (c SpecModelStampCheck) CountsDisagree() bool {
	return c.ClassCountDisagrees() || c.RootCountDisagrees()
}

// IsStale reports whether anything at all was found.
func (c SpecModelStampCheck) IsStale() bool {
	return c.IsAged() || c.CountsDisagree()
}

// Warnings are the findings as ready-to-display sentences, empty when there are
// none. The wording is identical in all nine runtimes.
func (c SpecModelStampCheck) Warnings() []string {
	out := []string{}
	if c.IsAged() {
		days := int64(*c.Age / (24 * time.Hour))
		threshold := int64(c.MaxAge / (24 * time.Hour))
		out = append(out, "Snapshot is "+strconv.FormatInt(days, 10)+
			" days old (threshold "+strconv.FormatInt(threshold, 10)+
			" days) — the model may have moved on since it was exported.")
	}
	if c.ClassCountDisagrees() {
		out = append(out, "Stamp declares "+itoa(*c.DeclaredClassCount)+
			" classes but the snapshot carries "+itoa(c.ActualClassCount)+
			" — it was edited after export.")
	}
	if c.RootCountDisagrees() {
		out = append(out, "Stamp declares "+itoa(*c.DeclaredRootCount)+
			" document roots but the snapshot carries "+itoa(c.ActualRootCount)+
			" — it was edited after export.")
	}
	return out
}

// SpecModel is the complete exported model.
type SpecModel struct {
	Roots             []*SpecRoot
	Classes           map[string]*SpecClass
	ModelVersion      int
	ModelVersionLabel string
	// GeneratedAt is when the snapshot was exported (UTC), or nil when it
	// carries no generatedAt — an export predating the key, or a hand-built
	// model.
	GeneratedAt *time.Time
	// MetaSchemaVersion is the *file format's* own version, distinct from
	// ModelVersion (which model the snapshot describes). Nil when undeclared.
	MetaSchemaVersion *int
	// ClassCount is the class count the snapshot declares, or nil when
	// undeclared. Kept separate from len(Classes): the declared value is what
	// the exporter recorded, the actual value is what survived to the reader,
	// and comparing them is the point (CheckStamp).
	ClassCount *int
	// RootCount is the document-root count the snapshot declares, or nil.
	RootCount *int
	// ContainerRoot is the canonical container class — the single true tree
	// root, which is not itself a document and so does not appear in Roots.
	// Empty when the model has no container (e.g. a synthetic export).
	ContainerRoot string
}

// CheckStamp checks the generation stamp against the payload and the clock.
//
// now is injectable so callers (and tests) can evaluate age against a fixed
// instant instead of the wall clock; pass the zero Time for "now".
func (m *SpecModel) CheckStamp(maxAge time.Duration, now time.Time) SpecModelStampCheck {
	if now.IsZero() {
		now = time.Now()
	}
	var age *time.Duration
	if m.GeneratedAt != nil {
		d := now.Sub(*m.GeneratedAt)
		age = &d
	}
	return SpecModelStampCheck{
		Age:                age,
		MaxAge:             maxAge,
		DeclaredClassCount: m.ClassCount,
		ActualClassCount:   len(m.Classes),
		DeclaredRootCount:  m.RootCount,
		ActualRootCount:    len(m.Roots),
	}
}

// ClassNamed returns the class with the given name, or nil.
func (m *SpecModel) ClassNamed(name string) *SpecClass {
	if name == "" {
		return nil
	}
	return m.Classes[name]
}

// IsGenerationInput reports whether root is a generation input rather than an
// authoring document: a document whose root class carries the
// `@CodeSpecsProjection` marker (`codespecs_mapping.md` §8.4) and defines what
// generation reaches rather than what an author writes.
//
// Derived from the class's annotation, never from the root's type name, so the
// next projection to be added is classified too. A root whose class is absent
// from Classes (a synthetic or truncated model) is not a generation input: an
// unknown class is not evidence.
func (m *SpecModel) IsGenerationInput(root *SpecRoot) bool {
	if root == nil {
		return false
	}
	c := m.ClassNamed(root.Type)
	return c != nil && c.HasAnnotation("CodeSpecsProjection")
}

// ModelVersionString is the `major.minor` version string used in the DocSpecs
// markdown declaration (Dart / Python parity — mirrors Python's
// `SpecModel.model_version_string`).
func (m *SpecModel) ModelVersionString() string {
	return SomModelVersionString(m.ModelVersion, m.ModelVersionLabel)
}

// RootByType returns the document root whose Type equals the argument (SOM §21).
// It replaces the recurring "range Roots looking for r.Type == …"
// boilerplate. When no root carries that type it returns a
// rootTypeNotFoundError whose message names the missing type and the ones that
// do exist.
func (m *SpecModel) RootByType(rootType string) (*SpecRoot, error) {
	for _, r := range m.Roots {
		if r.Type == rootType {
			return r, nil
		}
	}
	return nil, errRootType(rootType, m.rootTypes())
}

// rootTypes returns the Type of every root, in root order.
func (m *SpecModel) rootTypes() []string {
	types := make([]string, 0, len(m.Roots))
	for _, r := range m.Roots {
		types = append(types, r.Type)
	}
	return types
}

func errRootType(rootType string, have []string) error {
	return &rootTypeNotFoundError{rootType: rootType, have: have}
}

type rootTypeNotFoundError struct {
	rootType string
	have     []string
}

func (e *rootTypeNotFoundError) Error() string {
	return "no document root with type '" + e.rootType +
		"' (have: " + strings.Join(e.have, ", ") + ")"
}

// SomModelVersionString derives the `major.minor` DocSpecs version string from
// a model's integer version and its optional free-form label (port of Python's
// `som_model_version_string`).
//
// When the label's `+`-stripped core has at least two dot-separated integer
// components, those become `major.minor`; otherwise the result is `<major>.0`.
func SomModelVersionString(major int, label string) string {
	if label != "" {
		core := strings.TrimSpace(strings.SplitN(label, "+", 2)[0])
		parts := strings.Split(core, ".")
		if len(parts) >= 2 {
			maj := strings.TrimSpace(parts[0])
			minor := strings.TrimSpace(parts[1])
			if isSignedDigits(maj) && isSignedDigits(minor) {
				return itoa(atoi(maj)) + "." + itoa(atoi(minor))
			}
		}
	}
	return itoa(major) + ".0"
}

// isSignedDigits reports whether s matches /^[+-]?[0-9]+$/.
func isSignedDigits(s string) bool {
	if s == "" {
		return false
	}
	if s[0] == '+' || s[0] == '-' {
		return isAllDigits(s[1:])
	}
	return isAllDigits(s)
}

// specModelJSON mirrors the on-disk meta-data shape for unmarshalling.
type specModelJSON struct {
	Roots             []*SpecRoot           `json:"roots"`
	Classes           map[string]*SpecClass `json:"classes"`
	ModelVersion      int                   `json:"modelVersion"`
	ModelVersionLabel string                `json:"modelVersionLabel"`
	GeneratedAt       string                `json:"generatedAt"`
	MetaSchemaVersion *int                  `json:"metaSchemaVersion"`
	ClassCount        *int                  `json:"classCount"`
	RootCount         *int                  `json:"rootCount"`
	ContainerRoot     string                `json:"containerRoot"`
}

// SpecModelFromJSON decodes a meta-data JSON document into a SpecModel,
// normalising every field kind through ParseFieldKind.
func SpecModelFromJSON(data []byte) (*SpecModel, error) {
	var raw specModelJSON
	if err := json.Unmarshal(data, &raw); err != nil {
		return nil, err
	}
	if raw.Classes == nil {
		raw.Classes = map[string]*SpecClass{}
	}
	for _, cls := range raw.Classes {
		for _, f := range cls.Fields {
			f.Kind = ParseFieldKind(f.Kind)
			if f.Type == "" {
				// FormFieldSpec defaults its type to "String" (parity with the
				// other ports' fromJson); field types stay as authored.
			}
		}
		for _, ff := range cls.Fields {
			for _, form := range ff.FormFields {
				if form.Type == "" {
					form.Type = "String"
				}
				if form.Label == "" {
					form.Label = form.Name
				}
				// A meta file predating these keys leaves the slices nil; the
				// other ports default them to an empty collection.
				if form.EnumValues == nil {
					form.EnumValues = []string{}
				}
				if form.RefersTo == nil {
					form.RefersTo = []string{}
				}
				if form.CountOf == nil {
					form.CountOf = []string{}
				}
				if form.ProductOf == nil {
					form.ProductOf = []string{}
				}
			}
		}
	}
	return &SpecModel{
		Roots:             raw.Roots,
		Classes:           raw.Classes,
		ModelVersion:      raw.ModelVersion,
		ModelVersionLabel: raw.ModelVersionLabel,
		GeneratedAt:       ParseStampTimestamp(raw.GeneratedAt),
		MetaSchemaVersion: raw.MetaSchemaVersion,
		ClassCount:        raw.ClassCount,
		RootCount:         raw.RootCount,
		ContainerRoot:     raw.ContainerRoot,
	}, nil
}
