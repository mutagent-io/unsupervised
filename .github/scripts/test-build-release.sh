#!/usr/bin/env bash
# Dry run of the release build: the tarball and notes the release job publishes.
#
#   .github/scripts/test-build-release.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUILD="$ROOT/.github/scripts/build-release.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
VERSION="$(sed -n 's/^  skill_version: "\(.*\)"$/\1/p' "$ROOT/SKILL.md")"

PASS=0; FAILN=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "ok   $1"
  else FAILN=$((FAILN + 1)); echo "FAIL $1: expected [$2], got [$3]"; fi
}

out="$("$BUILD" --tag "v$VERSION" --out "$WORK/dist" 2>&1)" || true
ASSET="$WORK/dist/unsupervised-v$VERSION.tar.gz"
check "builds unsupervised-v<version>.tar.gz" yes "$([ -f "$ASSET" ] && echo yes || echo "no: $out")"

if [ -f "$ASSET" ]; then
  mkdir -p "$WORK/x" && tar -xzf "$ASSET" -C "$WORK/x"
  check "unpacks to one unsupervised/ folder" "unsupervised" "$(ls "$WORK/x")"
  for f in SKILL.md AGENTS.md README.md LICENSE CHANGELOG.md references/dispatch.md references/install.md \
           assets/icon.png assets/brief-template.md scripts/run-headless.sh agents/openai.yaml \
           .claude-plugin/plugin.json .claude-plugin/marketplace.json; do
    check "ships $f" yes "$([ -f "$WORK/x/unsupervised/$f" ] && echo yes || echo no)"
  done
  check "ships .codex-plugin/plugin.json" yes \
    "$([ -f "$WORK/x/unsupervised/.codex-plugin/plugin.json" ] && echo yes || echo no)"
  # The tarball has no plugins/: its marketplace installs the root plugin.
  check "the tarball's marketplace installs the root plugin" "./" "$(python3 -c '
import json, sys
print([p for p in json.load(open(sys.argv[1]))["plugins"] if p["name"] == "unsupervised"][0]["source"])' \
    "$WORK/x/unsupervised/.claude-plugin/marketplace.json" 2>&1)"
  check "the tarball's marketplace entry is the repo one but for source" "" "$(python3 -c '
import json, sys
a, b = (json.load(open(f)) for f in sys.argv[1:])
for m in (a, b):
    for p in m["plugins"]: p.pop("source")
print("" if a == b else "differs")' "$ROOT/.claude-plugin/marketplace.json" \
    "$WORK/x/unsupervised/.claude-plugin/marketplace.json" 2>&1)"
  if command -v claude >/dev/null 2>&1; then  # not in the scripts CI job; offline, in an empty config
    mkdir -p "$WORK/claude-home"
    cl() { (cd "$WORK/claude-home" && HOME="$WORK/claude-home" CLAUDE_CONFIG_DIR="$WORK/claude-config" claude "$@"); }
    check "claude installs the plugin from the unpacked tarball" yes \
      "$(cl plugin marketplace add "$WORK/x/unsupervised" >/dev/null 2>&1 \
         && cl plugin install unsupervised@unsupervised >/dev/null 2>&1 \
         && cl plugin list 2>&1 | grep -q "Version: $VERSION" && echo yes || echo no)"
  else
    echo "skip tarball install check: no claude CLI on PATH"
  fi
  check "the runner stays executable" yes "$([ -x "$WORK/x/unsupervised/scripts/run-headless.sh" ] && echo yes || echo no)"
  extras=""
  for d in .github evals .git plugins .agents; do
    if [ -e "$WORK/x/unsupervised/$d" ]; then extras="$extras $d"; fi
  done
  check "no CI, eval or directory-plugin files in the skill tarball" "" "$extras"
  check "exactly one SKILL.md in the tarball, the root one" "./unsupervised/SKILL.md" \
    "$(cd "$WORK/x" && find . -name SKILL.md)"
fi

# The OpenAI plugin directory upload: one plugin root (unsupervised/), one Codex manifest,
# the skill under skills/mutagent/ (developers.openai.com/plugins/deploy/submission-errors).
# Codex names a plugin skill <plugin>:<skill name>, so this one is $unsupervised:mutagent.
ZIP="$WORK/dist/unsupervised-openai-v$VERSION.zip"
check "builds unsupervised-openai-v<version>.zip" yes "$([ -f "$ZIP" ] && echo yes || echo "no: $out")"

if [ -f "$ZIP" ]; then
  mkdir -p "$WORK/z" && unzip -q "$ZIP" -d "$WORK/z"
  P="$WORK/z/unsupervised"
  check "zip holds one plugin root, no siblings" "unsupervised" "$(ls -A "$WORK/z")"
  for f in .codex-plugin/plugin.json LICENSE README.md skills/mutagent/SKILL.md skills/mutagent/AGENTS.md \
           skills/mutagent/references/dispatch.md skills/mutagent/references/install.md \
           skills/mutagent/scripts/run-headless.sh skills/mutagent/assets/icon.png \
           skills/mutagent/assets/brief-template.md skills/mutagent/agents/openai.yaml; do
    check "zip ships $f" yes "$([ -f "$P/$f" ] && echo yes || echo no)"
  done
  check "exactly one SKILL.md, at skills/mutagent/" "./skills/mutagent/SKILL.md" \
    "$(cd "$P" && find . -name SKILL.md)"
  check "the zipped skill is named mutagent, like its folder" "mutagent" \
    "$(sed -n '2,/^---$/s/^name: //p' "$P/skills/mutagent/SKILL.md")"
  check "the zipped SKILL.md is the root one but for its name line" "" "$(diff \
    <(awk 'NR > 1 && /^---$/ { fm = 1 } !fm && $0 == "name: unsupervised" { $0 = "name: mutagent" } 1' "$ROOT/SKILL.md") \
    "$P/skills/mutagent/SKILL.md")"
  # shellcheck disable=SC2016  # the expected line holds a literal $
  check "the zipped default_prompt invokes \$unsupervised:mutagent" \
    '  default_prompt: "Use $unsupervised:mutagent to set up Architech in this repository."' \
    "$(grep '^  default_prompt:' "$P/skills/mutagent/agents/openai.yaml")"
  check "the zipped openai.yaml is the repo one but for default_prompt" "" "$(diff \
    <(grep -v '^  default_prompt:' "$ROOT/agents/openai.yaml") \
    <(grep -v '^  default_prompt:' "$P/skills/mutagent/agents/openai.yaml"))"
  check "the zipped skill's relative links resolve" "" "$(python3 -c '
import pathlib, re, sys
s = pathlib.Path(sys.argv[1])
for f in [s / "SKILL.md", *sorted((s / "references").glob("*.md"))]:
    for t in re.findall(r"\]\(([^)#\s]+)(?:#[^)]*)?\)", f.read_text(encoding="utf-8")):
        if not re.match(r"^[a-z]+:", t) and not (f.parent / t).exists():
            print(f.name, t)' "$P/skills/mutagent" 2>&1 || echo "link check did not run (exit $?)")"
  # The plugin root's README.md sits outside the skill: its links to repo files point to GitHub.
  check "the zipped README links only LICENSE relatively" "LICENSE" "$(python3 -c '
import re, sys
links = re.findall(r"\]\(([^)\s]+)\)", open(sys.argv[1], encoding="utf-8").read())
print(" ".join(sorted({t for t in links if not re.match(r"^([a-z]+:|#)", t)})))' "$P/README.md" 2>&1 \
    || echo "README link check did not run (exit $?)")"
  check "the zipped runner stays executable" yes "$([ -x "$P/skills/mutagent/scripts/run-headless.sh" ] && echo yes || echo no)"
  check "no excluded files in the zip" "" \
    "$(unzip -Z1 "$ZIP" | grep -E '(^|/)(\.git|\.github|\.architech|\.claude-plugin|\.agents|plugins|evals|\.DS_Store)(/|$)' || true)"
  check "no symlinks in the zip" "0" "$(python3 -c '
import sys, zipfile
print(sum((i.external_attr >> 16) & 0o170000 == 0o120000 for i in zipfile.ZipFile(sys.argv[1]).infolist()))' "$ZIP")"
  manifest() { python3 -c '
import json, sys
m = json.load(open(sys.argv[1])); i = m.get("interface", {})
print({"skills": m.get("skills"), "version": m.get("version"), "local": m.get("requires_local_executor"),
       "display": len(i.get("displayName", "")) <= 30, "short": len(i.get("shortDescription", "")) <= 30,
       "icons": [i.get(k) for k in ("logo", "composerIcon")]}[sys.argv[2]])' "$P/.codex-plugin/plugin.json" "$1"; }
  check "zip manifest skills path" "./skills/" "$(manifest skills)"
  check "zip manifest version is skill_version" "$VERSION" "$(manifest version)"
  check "zip manifest requires a local executor" "True" "$(manifest local)"
  check "zip displayName <= 30 chars" "True" "$(manifest display)"
  check "zip shortDescription <= 30 chars" "True" "$(manifest short)"
  icons_ok=yes
  for icon in $(manifest icons | tr -d "[]',"); do
    case "$icon" in ./*) [ -f "$P/$icon" ] || icons_ok="missing $icon" ;; *) icons_ok="not ./ $icon" ;; esac
  done
  check "zip manifest icons resolve inside the zip" yes "$icons_ok"
fi

NOTES="$WORK/dist/release-notes.md"
check "notes start with the release title" "# unsupervised v$VERSION" "$(head -n1 "$NOTES" 2>/dev/null)"
check "notes carry the CHANGELOG entry" yes "$(grep -q '^### ' "$NOTES" 2>/dev/null && echo yes || echo no)"
check "notes drop the CHANGELOG heading" yes \
  "$([ -s "$NOTES" ] && ! grep -qE '^## \[|unreleased' "$NOTES" && echo yes || echo no)"

# The Codex manifest is required: without it the build stops before writing anything.
mkdir "$WORK/nocodex"
tar -C "$ROOT" --exclude=./.git --exclude=./.codex-plugin -cf - . | tar -C "$WORK/nocodex" -xf -
nocodex="$(bash "$WORK/nocodex/.github/scripts/build-release.sh" --tag "v$VERSION" --out "$WORK/nocodex-dist" 2>&1; echo "exit=$?")"
check "refuses to build without .codex-plugin/plugin.json" yes \
  "$(printf '%s' "$nocodex" | grep -q '\.codex-plugin/plugin\.json is missing' \
     && printf '%s' "$nocodex" | grep -qx 'exit=1' && echo yes || echo "no: $nocodex")"
check "writes nothing without the manifest" "" "$(ls -A "$WORK/nocodex-dist" 2>/dev/null)"

check "refuses a tag that does not match skill_version" 1 \
  "$("$BUILD" --tag v9.9.9 --out "$WORK/bad" >/dev/null 2>&1; echo $?)"

echo "$PASS passed, $FAILN failed"
[ "$FAILN" -eq 0 ]
