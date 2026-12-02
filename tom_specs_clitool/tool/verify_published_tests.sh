#!/usr/bin/env bash
# Runs every published release package's own tests THE WAY A CONSUMER WOULD:
# from the archive on pub.dev, against dependencies resolved from pub.dev, in a
# directory with no workspace siblings.
#
# WHY IT EXISTS. `tomspecs :gate-shipped-paths` is a LEXICAL gate — it reads path
# literals — and it reported `tom_som_dart_runtime` clean while two of that
# package's shipped tests could not run from a hosted install at all, because
# they build their paths from `Directory.current` plus components rather than
# from a `../` literal. Worse, the fixtures those tests read were UNTRACKED in
# git, so `dart pub publish` (which ships what git knows about) would have left
# them out of the archive entirely: the shipped test would have failed for a
# consumer while passing in the workspace. No check that reads source can see
# that. Only running the archive can.
#
# WHAT IT DOWNLOADS, and why that rather than a reconstruction. It fetches the
# ACTUAL archive from pub.dev rather than rebuilding one from `git ls-files`
# minus `.pubignore`. A reconstruction re-implements pub's packaging rules and
# would have reproduced the very bug above — the untracked-fixture case is
# invisible unless the thing you run is the thing that shipped.
#
# WHEN IT IS FAITHFUL, which is the whole reason this is a RELEASE STEP and not
# a standing gate. The archive's tests are only meaningful against the archive's
# dependencies. `tom_doc_specs`'s local tree once failed this simulation for a
# combination that does not exist on pub.dev at all — its local code against a
# published `tom_doc_scanner` that predated the fixes it relies on — and a check
# that reports that as a failure teaches a reader to ignore it. So this runs
# AFTER a lockstep publish, when local and published agree by construction, and
# it refuses to start when they do not: `tomspecs :gate-release-drift` is the
# precondition, and `--allow-drift` is the deliberate override.
#
# PREFLIGHT, the same question one step earlier. `--preflight` runs each
# member's own `dart test` on the LOCAL tree, before anything is uploaded. A
# package whose shipped test is stale is otherwise caught only by the run above,
# after the publish — which is how `tom_specs_model` 1.4.0 reached pub.dev with a
# round-trip test whose counts predated a model change, and cost a lockstep
# 1.4.1 of three packages. Nothing else runs these suites routinely: the
# conformance driver runs the SOM runtimes and facades, the clitool suite runs
# the clitool. Preflight skips the drift precondition, since local and published
# are expected to differ before a publish, and is the step before
# `dart pub publish` in the release procedure (the clitool README).
#
# Usage:  ./tool/verify_published_tests.sh [--preflight] [--strict]
#                                          [--allow-drift] [--log-dir DIR]
#                                          [package ...]
#
#   --preflight    run each member's own tests on the local tree (pre-publish)
#   --strict       a skip is a failure (the right setting for a release gate)
#
# A member that ships no tests BY DESIGN — it has no test/ directory, or its
# .pubignore keeps test/ out of the archive (tom_specs_clitool's suite reads the
# workspace on purpose) — is reported as NONE and is neither a pass nor a skip:
# there is nothing a consumer could run, so --strict does not fail on it. A
# member whose local tree ships tests but whose archive carries none FAILS: the
# packaging lost them.
#   --allow-drift  run even when the release-drift gate is red; the verdict is
#                  then not a statement about what is published
#
# Exit 0 only when every package ran and passed (and, under --strict, nothing
# was skipped). Like `run_all_suites.sh` it does NOT abort on the first failure,
# and the summary can never read "all passed" while anything was skipped.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"          # tom_specs_clitool/tool
CLITOOL="$(dirname "$HERE")"                    # tom_specs_clitool
ROOT="$(dirname "$CLITOOL")"                     # ai_build
CONTAINER="$(cd "$ROOT/../.." && pwd)"           # tom_agent_container

STRICT=0
ALLOW_DRIFT=0
PREFLIGHT=0
LOG_DIR=""
SELECTED=()
while [ $# -gt 0 ]; do
  case "$1" in
    --preflight) PREFLIGHT=1; shift ;;
    --strict) STRICT=1; shift ;;
    --allow-drift) ALLOW_DRIFT=1; shift ;;
    --log-dir) LOG_DIR="$2"; shift 2 ;;
    -h|--help) sed -n '2,54p' "$0"; exit 0 ;;
    *) SELECTED+=("$1"); shift ;;
  esac
done

if [ -z "$LOG_DIR" ]; then
  LOG_DIR="$CONTAINER/ztmp/published_tests_$(date +%Y%m%d_%H%M%S)"
fi
mkdir -p "$LOG_DIR"
# Absolute, because the runs below work in directories of their own: a
# relative --log-dir would name a different folder in each of them, and every
# log write (and so every run) would fail.
LOG_DIR="$(cd "$LOG_DIR" && pwd)"

# The Dart members of the release set, read from the committed manifest rather
# than listed here: two lists of the release scope would be one too many.
# `mapfile` is bash 4+; macOS still ships 3.2 as /bin/bash, and a driver that
# silently reads nothing there would report "all passed" over no packages.
PACKAGES=()
while IFS= read -r line; do
  [ -n "$line" ] && PACKAGES+=("$line")
done < <(
  awk '/^release_set:/{f=1;next} /^[a-z0-9_]+:/{f=0} f && /^  [a-z0-9_]+:/{
        gsub(/:/,"",$1); print $1" "$2 }' "$CLITOOL/tool/release_set.yaml"
)

# COUNTED A SECOND WAY, because the first way was wrong. The key regex read
# `[a-z_]+` and so skipped `tom_som_dart_v0` for its digit -- and the run then
# reported "5 passed" over eight of nine members without saying anything was
# missing. A driver whose subject can shrink silently is worse than no driver.
# This counts the block's entries by a rule that shares nothing with the parse
# above, so both would have to be wrong the same way.
expected=$(awk '/^release_set:/{f=1;next} /^[^ #]/{f=0} f && NF && $1 !~ /^#/{n++} END{print n+0}'   "$CLITOOL/tool/release_set.yaml")
if [ "${#PACKAGES[@]}" -ne "$expected" ]; then
  echo "verify_published_tests: parsed ${#PACKAGES[@]} release member(s) but the" >&2
  echo "  manifest's release_set: block has $expected. The parse is dropping one," >&2
  echo "  which would silently shrink what this driver covers." >&2
  exit 1
fi
if [ "${#PACKAGES[@]}" -eq 0 ]; then
  echo "verify_published_tests: no release members parsed from release_set.yaml" >&2
  exit 1
fi

RESULTS=()
passed=0; failed=0; skipped=0; none=0

# Why <dir> ships no tests by design, or nothing when it ships them: no test/
# directory, or a .pubignore line that excludes test/.
no_tests_by_design() {
  local d="$1"
  if [ ! -d "$d/test" ]; then echo "no test/ directory"; return; fi
  if [ -f "$d/.pubignore" ] && grep -Eq '^/?test/?$' "$d/.pubignore"; then
    echo ".pubignore keeps test/ out of the archive"
  fi
}

want() {
  [ "${#SELECTED[@]}" -eq 0 ] && return 0
  local p
  for p in "${SELECTED[@]}"; do [ "$p" = "$1" ] && return 0; done
  return 1
}

# ── preflight: each member's own suite, on the local tree ──────────────────
if [ "$PREFLIGHT" -eq 1 ]; then
  for entry in "${PACKAGES[@]}"; do
    name="${entry%% *}"
    dir="$CONTAINER/${entry##* }"
    want "$name" || continue
    log="$LOG_DIR/$name.preflight.log"
    if [ ! -d "$dir/test" ]; then
      RESULTS+=("NONE $name — no test/ directory")
      none=$((none+1)); continue
    fi
    echo "== preflight $name =="
    if ! ( cd "$dir" && dart pub get > "$log" 2>&1 ); then
      RESULTS+=("FAIL $name — 'dart pub get' failed")
      failed=$((failed+1)); tail -n 15 "$log" | sed 's/^/    /'; continue
    fi
    if ( cd "$dir" && dart test >> "$log" 2>&1 ); then
      RESULTS+=("PASS $name")
      passed=$((passed+1))
    else
      RESULTS+=("FAIL $name — its own tests fail on the local tree; do not publish")
      failed=$((failed+1)); tail -n 25 "$log" | sed 's/^/    /'
    fi
  done
  echo
  echo "== preflight summary =="
  for r in "${RESULTS[@]}"; do echo "  $r"; done
  echo "  logs: $LOG_DIR"
  echo
  if [ "$failed" -gt 0 ]; then
    echo "FAILED: $passed passed, $failed failed, $skipped skipped."
    exit 1
  fi
  if [ "$skipped" -gt 0 ] && [ "$STRICT" -eq 1 ]; then
    echo "FAILED (--strict): $passed passed, 0 failed, $skipped skipped."
    exit 1
  fi
  echo "Preflight: $passed release member suite(s) pass on the local tree, $skipped skipped, $none without tests by design."
  exit 0
fi

# ── the precondition ────────────────────────────────────────────────────────
if [ "$ALLOW_DRIFT" -eq 0 ]; then
  echo "== precondition: local tree == published tree =="
  if ! ( cd "$CLITOOL" && dart run bin/tomspecs.dart :gate-release-drift > "$LOG_DIR/drift.log" 2>&1 ); then
    tail -n 20 "$LOG_DIR/drift.log" | sed 's/^/    /'
    echo
    echo "verify_published_tests: REFUSED — a release member has unpublished changes," >&2
    echo "  so running the published archive would answer a question about a tree that" >&2
    echo "  no longer exists. Publish the set first, or pass --allow-drift." >&2
    exit 1
  fi
  echo "  clean"
fi

for entry in "${PACKAGES[@]}"; do
  name="${entry%% *}"
  dir="${entry##* }"
  want "$name" || continue

  pubspec="$CONTAINER/$dir/pubspec.yaml"
  version="$(awk '/^version:/{print $2; exit}' "$pubspec" 2>/dev/null)"
  log="$LOG_DIR/$name.log"

  if [ -z "$version" ]; then
    RESULTS+=("SKIP $name — no version in $dir/pubspec.yaml")
    skipped=$((skipped+1)); continue
  fi

  echo "== $name $version =="
  work="$LOG_DIR/work/$name"
  rm -rf "$work"; mkdir -p "$work"

  url="https://pub.dev/api/archives/$name-$version.tar.gz"
  if ! curl -fsSL "$url" -o "$work/pkg.tar.gz" 2> "$log"; then
    RESULTS+=("SKIP $name — $version is not on pub.dev yet (propagation can take minutes)")
    skipped=$((skipped+1)); continue
  fi
  tar -xzf "$work/pkg.tar.gz" -C "$work" >> "$log" 2>&1
  rm -f "$work/pkg.tar.gz"

  # A path override in the archive would defeat the whole point; pub excludes it
  # from published archives, and this is the belt to that braces.
  rm -f "$work/pubspec_overrides.yaml"

  if [ ! -d "$work/test" ]; then
    reason="$(no_tests_by_design "$CONTAINER/$dir")"
    if [ -n "$reason" ]; then
      RESULTS+=("NONE $name $version — ships no tests by design ($reason)")
      none=$((none+1))
    else
      RESULTS+=("FAIL $name $version — the archive carries no test/ directory, but the package ships one")
      failed=$((failed+1))
    fi
    continue
  fi

  if ! ( cd "$work" && dart pub get >> "$log" 2>&1 ); then
    RESULTS+=("FAIL $name — 'dart pub get' failed against hosted dependencies")
    failed=$((failed+1))
    tail -n 15 "$log" | sed 's/^/    /'
    continue
  fi

  if ( cd "$work" && dart test >> "$log" 2>&1 ); then
    RESULTS+=("PASS $name $version")
    passed=$((passed+1))
  else
    RESULTS+=("FAIL $name $version — shipped tests do not pass from the archive")
    failed=$((failed+1))
    tail -n 25 "$log" | sed 's/^/    /'
  fi
done

echo
echo "== published-test summary =="
for r in "${RESULTS[@]}"; do echo "  $r"; done
echo "  logs: $LOG_DIR"
echo

if [ "$failed" -gt 0 ]; then
  echo "FAILED: $passed passed, $failed failed, $skipped skipped."
  exit 1
fi
if [ "$skipped" -gt 0 ]; then
  if [ "$STRICT" -eq 1 ]; then
    echo "FAILED (--strict): $passed passed, 0 failed, $skipped skipped."
    exit 1
  fi
  echo "INCOMPLETE: $passed passed, 0 failed, $skipped skipped."
  exit 0
fi
echo "All $passed published packages run their own tests from the archive; $none ship no tests by design."
