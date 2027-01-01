package somruntime

// spec_release_versions.go — the precedence of two release versions
// (CompareReleaseVersions) and the part of a version that rises to another
// (ReleaseVersionBump): shared by the release folder, the take-in and the
// consolidation.

import "strings"

// CompareReleaseVersions compares two semantic versions by precedence
// (Semantic Versioning, item 11): the major, minor and patch numerically,
// then a version with a pre-release below the same version without;
// pre-release identifiers numerically when both are numbers, else by code
// units, a number below a word, fewer identifiers below more. The build part
// is ignored. Negative when a is below b, 0 when equal, positive when above.
// Numbers are compared by their digits (length, then code units), so no
// number is parsed.
func CompareReleaseVersions(a, b string) int {
	ca, pa, hasA := relVersionSplit(a)
	cb, pb, hasB := relVersionSplit(b)
	for i := 0; i < 3; i++ {
		if c := relCompareNumbers(relVersionPart(ca, i), relVersionPart(cb, i)); c != 0 {
			return c
		}
	}
	if !hasA && !hasB {
		return 0
	}
	if !hasA {
		return 1
	}
	if !hasB {
		return -1
	}
	xa, xb := strings.Split(pa, "."), strings.Split(pb, ".")
	for i := 0; i < len(xa) && i < len(xb); i++ {
		na, nb := relVersionNumeric(xa[i]), relVersionNumeric(xb[i])
		var c int
		switch {
		case na && nb:
			c = relCompareNumbers(xa[i], xb[i])
		case na:
			c = -1
		case nb:
			c = 1
		default:
			c = compareCodeUnits(xa[i], xb[i])
		}
		if c != 0 {
			if c < 0 {
				return -1
			}
			return 1
		}
	}
	switch {
	case len(xa) < len(xb):
		return -1
	case len(xa) > len(xb):
		return 1
	}
	return 0
}

// ReleaseVersionBump is which part of base's `major.minor.patch` rises to
// version: `major` (minor and patch 0), `minor` (same major, patch 0),
// `patch` (same major and minor), or false when none does in that form.
func ReleaseVersionBump(base, version string) (string, bool) {
	b, _, _ := relVersionSplit(base)
	v, _, _ := relVersionSplit(version)
	major := relCompareNumbers(relVersionPart(v, 0), relVersionPart(b, 0))
	minor := relCompareNumbers(relVersionPart(v, 1), relVersionPart(b, 1))
	patch := relCompareNumbers(relVersionPart(v, 2), relVersionPart(b, 2))
	if major > 0 {
		if relVersionPart(v, 1) == "0" && relVersionPart(v, 2) == "0" {
			return "major", true
		}
		return "", false
	}
	if major < 0 {
		return "", false
	}
	if minor > 0 {
		if relVersionPart(v, 2) == "0" {
			return "minor", true
		}
		return "", false
	}
	if minor < 0 {
		return "", false
	}
	if patch > 0 {
		return "patch", true
	}
	return "", false
}

// relVersionSplit is version's core parts and its pre-release (and whether
// it has one), the build part dropped.
func relVersionSplit(version string) ([]string, string, bool) {
	v := version
	if plus := strings.Index(v, "+"); plus >= 0 {
		v = v[:plus]
	}
	pre, has := "", false
	if dash := strings.Index(v, "-"); dash >= 0 {
		pre, has = v[dash+1:], true
		v = v[:dash]
	}
	return strings.Split(v, "."), pre, has
}

// relVersionPart is the i-th core part, "" past the end.
func relVersionPart(core []string, i int) string {
	if i < len(core) {
		return core[i]
	}
	return ""
}

func relVersionNumeric(s string) bool {
	if s == "" {
		return false
	}
	for i := 0; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return true
}

func relCompareNumbers(a, b string) int {
	if len(a) != len(b) {
		if len(a) < len(b) {
			return -1
		}
		return 1
	}
	return compareCodeUnits(a, b)
}

// compareCodeUnits compares a and b by UTF-16 code unit, as Dart's
// String.compareTo: -1, 0 or 1.
func compareCodeUnits(a, b string) int {
	if a == b {
		return 0
	}
	if lessUTF16(a, b) {
		return -1
	}
	return 1
}
