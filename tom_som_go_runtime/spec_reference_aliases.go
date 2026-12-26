package somruntime

// spec_reference_aliases.go — the other names a reference may give an entry
// (`tom_specs_model_rules.md` §6.2, rule 8), a port of
// `tom_som_dart_runtime/lib/src/spec_reference_aliases.dart`: a reference to a
// `<X>.@sectionId` registry resolves to an entry named by its section id, by
// the number its headline starts with (`UC-01` for the entry headed
// `UC-01 — Create a tenant`), or by its whole headline
// (`Platform administrator`), when exactly one entry of the field's registries
// carries that name. Internal: not part of the package's surface.

import (
	"regexp"
	"strings"
)

// specHeadlineNumberPattern is Dart's `^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)`.
// RE2 has no lookahead, so the following space (or the end) is matched instead;
// group 1 is the same, the digits being greedy. The space class takes Dart's
// Unicode whitespace, not RE2's ASCII `\s`.
var specHeadlineNumberPattern = regexp.MustCompile(
	`^[\s\v\p{Z}\x{feff}]*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?:[\s\v\p{Z}\x{feff}]|$)`)

// specHeadlineNumber returns the number an entry's headline starts with —
// letters, a hyphen and digits, then a space or the end
// (`FR-74 — Item sharing` → `FR-74`) — and ok=false when there is none.
func specHeadlineNumber(headline string) (string, bool) {
	m := specHeadlineNumberPattern.FindStringSubmatch(headline)
	if m == nil {
		return "", false
	}
	return m[1], true
}

// specReferenceAliases returns the aliases of the entries headlines (entry id →
// its headline): each headline number and each whole headline (trimmed) that
// exactly one entry carries, mapped to that entry's id. A name that is itself
// an entry's id, or that two entries carry, names no entry by alias.
func specReferenceAliases(headlines map[string]string) map[string]string {
	owners := map[string]map[string]bool{}
	add := func(name, id string) {
		if owners[name] == nil {
			owners[name] = map[string]bool{}
		}
		owners[name][id] = true
	}
	for id, headline := range headlines {
		text := strings.TrimSpace(headline)
		if text == "" {
			continue
		}
		add(text, id)
		if number, ok := specHeadlineNumber(text); ok && number != text {
			add(number, id)
		}
	}
	out := map[string]string{}
	for name, ids := range owners {
		if len(ids) != 1 {
			continue
		}
		if _, isID := headlines[name]; isID {
			continue
		}
		for id := range ids {
			out[name] = id
		}
	}
	return out
}
