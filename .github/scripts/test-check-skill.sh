#!/usr/bin/env bash
# Tests for check_skill.py's workflow checks: SHA pins, checkout credentials and
# the release job's same-repository gate, against throwaway workflow files.
#
#   .github/scripts/test-check-skill.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

PASS=0; FAILN=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "ok   $1"
  else FAILN=$((FAILN + 1)); echo "FAIL $1: expected [$2], got [$3]"; fi
}
SHA=11d5960a326750d5838078e36cf38b85af677262

# Runs one check on a workflow file; prints "pass" or "fail".
run() { # check-function workflow-file-name  (workflow text on stdin)
  local d="$WORK/$RANDOM$RANDOM"
  mkdir -p "$d/.github/workflows"
  cat >"$d/.github/workflows/$2"
  python3 - "$ROOT/.github/scripts" "$d" "$1" <<'PY'
import sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import check_skill
getattr(check_skill, sys.argv[3])(Path(sys.argv[2]))
print("fail" if check_skill.failures else "pass")
PY
}

checkout() { # uses-value persist-credentials-value
  printf 'jobs:\n  a:\n    steps:\n      - uses: %s # v4.4.0\n        with:\n          persist-credentials: %s\n' "$1" "$2"
}

# --- pins and checkout credentials ---
check "unquoted pin and false"      pass "$(checkout "actions/checkout@$SHA" false | run check_workflow_hardening ci.yml)"
check "single-quoted pin"           pass "$(checkout "'actions/checkout@$SHA'" false | run check_workflow_hardening ci.yml)"
check "double-quoted pin"           pass "$(checkout "\"actions/checkout@$SHA\"" false | run check_workflow_hardening ci.yml)"
check "single-quoted false"         pass "$(checkout "actions/checkout@$SHA" "'false'" | run check_workflow_hardening ci.yml)"
check "double-quoted false"         pass "$(checkout "actions/checkout@$SHA" '"false"' | run check_workflow_hardening ci.yml)"
check "quoted tag still unpinned"   fail "$(checkout "'actions/checkout@v4'" false | run check_workflow_hardening ci.yml)"
check "quoted true still persists"  fail "$(checkout "actions/checkout@$SHA" '"true"' | run check_workflow_hardening ci.yml)"
check "checkout without the input"  fail "$(printf 'jobs:\n  a:\n    steps:\n      - uses: actions/checkout@%s\n' "$SHA" | run check_workflow_hardening ci.yml)"
check "with: before uses: counts"   pass "$(printf 'jobs:\n  a:\n    steps:\n      - with:\n          persist-credentials: false\n        uses: actions/checkout@%s\n' "$SHA" | run check_workflow_hardening ci.yml)"
check "next step's input not borrowed" fail "$(printf 'jobs:\n  a:\n    steps:\n      - uses: actions/checkout@%s\n      - uses: actions/checkout@%s\n        with:\n          persist-credentials: false\n' "$SHA" "$SHA" | run check_workflow_hardening ci.yml)"

# --- the release job's same-repository gate ---
release() { # job-if-lines extra-lines
  # shellcheck disable=SC2016  # ${{ }} is GitHub's expression syntax, literal on purpose
  printf 'on:\n  workflow_run:\n    workflows: [Validate]\n    types: [completed]\n\njobs:\n  release:\n%s    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@%s\n        with:\n          ref: ${{ github.event.workflow_run.head_sha }}\n%s' "$1" "$SHA" "$2"
}
GATE="    if: >-
      github.event_name == 'workflow_dispatch' ||
      (github.event.workflow_run.conclusion == 'success' &&
       github.event.workflow_run.head_repository.full_name == github.repository)
"
NOGATE="    if: >-
      github.event_name == 'workflow_dispatch' ||
      github.event.workflow_run.conclusion == 'success'
"
check "guard in the job's if"       pass "$(release "$GATE" "" | run check_release_gate release.yml)"
check "guard misplaced in a step"   fail "$(release "$NOGATE" "      - if: github.event.workflow_run.head_repository.full_name == github.repository
        run: echo hi
" | run check_release_gate release.yml)"
check "guard only in a comment"     fail "$(release "$NOGATE" "# github.event.workflow_run.head_repository.full_name == github.repository
" | run check_release_gate release.yml)"
check "quoted one-line job if"      pass "$(release "    if: \"github.event.workflow_run.conclusion == 'success' && github.event.workflow_run.head_repository.full_name == github.repository\"
" "" | run check_release_gate release.yml)"

check "outdented comment in the job" pass "$(release "$GATE# a comment at column 0 inside the release job
" "" | run check_release_gate release.yml)"
check "comment before the job"      pass "$(release "$GATE" "" | awk '/^  release:$/ { print "# a comment at column 0 inside jobs" } 1' | run check_release_gate release.yml)"
check "extra whitespace in job if"  pass "$(release "    if: >-
      github.event_name == 'workflow_dispatch'  ||
      (github.event.workflow_run.conclusion == 'success'   &&
       github.event.workflow_run.head_repository.full_name   ==   github.repository)
" "" | run check_release_gate release.yml)"

echo "$PASS passed, $FAILN failed"
[ "$FAILN" -eq 0 ]
