package somruntime

// spec_change_items.go — the change items of a release as the documents name
// them: `CHI-ITEM-<n>`, an item of the release's change set, or
// `<version>:CHI-ITEM-<n>`, an item of a release taken in (SOM §11.2
// `changes`, SOM §11.9.3 *Release change marks*;
// `tom_specs_release_cycles.md` §RCY-MRK-HDG). A port of the Dart reference
// `release/spec_change_items.dart`.

import (
	"regexp"
	"strconv"
	"strings"
)

// SpecReleaseVersionSource is a semantic version as a release is numbered:
// `major.minor.patch`, with an optional pre-release and build part (`1.4.1`,
// `2.0.0-rc.1`), as a regular expression source without anchors.
const SpecReleaseVersionSource = `(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)` +
	`(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?`

var (
	specReleaseVersionRE = regexp.MustCompile(`^` + SpecReleaseVersionSource + `$`)
	specChangeItemRE     = regexp.MustCompile(`^(?:(` + SpecReleaseVersionSource + `):)?(CHI-ITEM-[1-9][0-9]*)$`)
	specChangeItemIDRE   = regexp.MustCompile(`^CHI-ITEM-[1-9][0-9]*$`)
)

// IsReleaseVersion reports whether version is a release version, whole.
func IsReleaseVersion(version string) bool {
	return specReleaseVersionRE.MatchString(version)
}

// IsChangeItemID reports whether id is an item of the change set,
// `CHI-ITEM-<n>` (n from 1, no leading zero).
func IsChangeItemID(id string) bool {
	return specChangeItemIDRE.MatchString(id)
}

// IsChangeItem reports whether text names a change item, `CHI-ITEM-<n>` or
// the qualified `<version>:CHI-ITEM-<n>`.
func IsChangeItem(text string) bool {
	return specChangeItemRE.MatchString(text)
}

// SpecChangeItemName is a change item split: its Version ("" unqualified)
// and its ID.
type SpecChangeItemName struct {
	Version string
	ID      string
}

// ParseChangeItem splits text into its version and id; ok false when text
// names no change item.
func ParseChangeItem(text string) (SpecChangeItemName, bool) {
	m := specChangeItemRE.FindStringSubmatch(text)
	if m == nil {
		return SpecChangeItemName{}, false
	}
	return SpecChangeItemName{Version: m[1], ID: m[2]}, true
}

// ChangesProblem is why items — a heading's change ids, as written — are not
// a list of distinct change items (SOM §11.9.5 `changesMalformed`), or ""
// when they are. The first problem in item order is named: an empty item, an
// item holding a space, an item of neither form, an item named twice.
func ChangesProblem(items []string) string {
	seen := map[string]bool{}
	for i, item := range items {
		n := strconv.Itoa(i + 1)
		if item == "" {
			return "item " + n + " is empty"
		}
		if strings.ContainsAny(item, " \t") {
			return "item " + n + " (\"" + item + "\") holds a space"
		}
		if !IsChangeItem(item) {
			return "item " + n + " (\"" + item + "\") is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>"
		}
		if seen[item] {
			return "item " + n + " (\"" + item + "\") is named twice"
		}
		seen[item] = true
	}
	return ""
}
