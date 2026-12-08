#!/usr/bin/env bash
# Build the release assets: the skill tarball, the OpenAI plugin ZIP and the release notes.
#
#   build-release.sh --tag v<version> --out <dir>
#
# Writes <dir>/unsupervised-v<version>.tar.gz (unpacks to unsupervised/, the skill
# a user installs; no CI or eval files), <dir>/unsupervised-openai-v<version>.zip (the
# upload for OpenAI's plugin directory, see below) and <dir>/release-notes.md (the
# CHANGELOG entry for that version). Fails if the tag does not match SKILL.md's skill_version.
set -euo pipefail
TAG=""; OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="${2:-}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
if [ -z "$TAG" ] || [ -z "$OUT" ]; then
  echo "usage: build-release.sh --tag v<version> --out <dir>" >&2
  exit 2
fi
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
VERSION="$(sed -n 's/^  skill_version: "\(.*\)"$/\1/p' "$ROOT/SKILL.md")"
if [ "$TAG" != "v$VERSION" ]; then
  echo "tag $TAG does not match SKILL.md skill_version $VERSION" >&2
  exit 1
fi
# Both assets carry the Codex/ChatGPT manifest; the OpenAI ZIP is built from it.
if [ ! -f "$ROOT/.codex-plugin/plugin.json" ]; then
  echo ".codex-plugin/plugin.json is missing: the tarball and the OpenAI ZIP need it" >&2
  exit 1
fi

mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/unsupervised"
(cd "$ROOT" && cp -R SKILL.md AGENTS.md README.md LICENSE CHANGELOG.md references assets scripts agents \
  .claude-plugin .codex-plugin "$STAGE/unsupervised/")
# The repo's marketplace installs plugins/claude, which the tarball leaves out: the
# tarball's marketplace installs its own root instead.
python3 - "$STAGE/unsupervised/.claude-plugin/marketplace.json" <<'PY'
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
old = '      "source": "./plugins/claude",\n'
if text.count(old) != 1:
    sys.exit(f"{path}: expected one line {old.strip()!r}")
with open(path, "w", encoding="utf-8") as f:
    f.write(text.replace(old, '      "source": "./",\n'))
PY
ASSET="$OUT/unsupervised-$TAG.tar.gz"
tar -czf "$ASSET" -C "$STAGE" unsupervised

# OpenAI's directory takes a ZIP with one plugin root whose manifest points "skills" at the
# root skills/ folder, each skill an immediate child (developers.openai.com/plugins/deploy/
# submission-errors). The repo root is the skill, so it moves to skills/mutagent/ whole,
# keeping SKILL.md's relative links. Codex names a plugin skill <plugin>:<skill name> and
# matches $ mentions on that full name only, so the skill is renamed mutagent (the name must
# match its folder, agentskills.io) and is invoked as $unsupervised:mutagent; the ZIP's
# default_prompt says so. Only the Codex manifest ships: a second (Claude) one
# would be converted by the portal (claude_format_normalized). cp -L: no symlinks.
ZIP="$OUT/unsupervised-openai-$TAG.zip"
PLUGIN="$STAGE/openai/unsupervised"
SKILL_DIR="mutagent"
mkdir -p "$PLUGIN/skills/$SKILL_DIR" "$PLUGIN/.codex-plugin"
(cd "$ROOT" && cp -RL README.md LICENSE "$PLUGIN/" \
  && cp -RL SKILL.md AGENTS.md references scripts assets agents "$PLUGIN/skills/$SKILL_DIR/")
find "$PLUGIN" -name .DS_Store -delete
rm -f "$ZIP"
python3 - "$ROOT/.codex-plugin/plugin.json" "$PLUGIN" "$ZIP" "$SKILL_DIR" <<'PY'
import json, os, re, sys, zipfile
src, plugin, out, skill = sys.argv[1:]
skill_root = os.path.join(plugin, "skills", skill)

def rewrite(rel, pattern, line, stop=None):
    # Replace exactly one whole line (before `stop`, when given); anything else stops the build.
    path = os.path.join(skill_root, rel)
    lines = open(path, encoding="utf-8").read().split("\n")
    end = next((i for i, l in enumerate(lines) if i and l == stop), len(lines)) if stop else len(lines)
    hits = [i for i in range(end) if re.fullmatch(pattern, lines[i])]
    if len(hits) != 1:
        sys.exit(f"{rel}: expected one line matching {pattern!r}, found {len(hits)}")
    lines[hits[0]] = line
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

rewrite("SKILL.md", r"name: unsupervised", f"name: {skill}", stop="---")  # frontmatter only
rewrite("agents/openai.yaml", r'  default_prompt: ".*"',
        f'  default_prompt: "Use $unsupervised:{skill} to set up Architech in this repository."')
# The plugin root's README.md sits beside skills/, not in the repo: its relative links to repo
# files (SKILL.md, references/, ...) would break, so they point to GitHub. LICENSE ships here.
readme = os.path.join(plugin, "README.md")
text = open(readme, encoding="utf-8").read()
text = re.sub(r"\]\((?![a-z]+:|#|LICENSE\))([^)\s]+)\)",
              r"](https://github.com/mutagent-io/unsupervised/blob/main/\1)", text)
with open(readme, "w", encoding="utf-8") as f:
    f.write(text)
m = json.load(open(src, encoding="utf-8"))
m["skills"] = "./skills/"
ui = m.get("interface", {})
for key in ("composerIcon", "logo"):  # the repo's ./assets/ is the skill's assets/ here
    if ui.get(key, "").startswith("./assets/"):
        ui[key] = f"./skills/{skill}/" + ui[key][2:]
with open(os.path.join(plugin, ".codex-plugin/plugin.json"), "w", encoding="utf-8") as f:
    f.write(json.dumps(m, indent=2, ensure_ascii=False) + "\n")
base = os.path.dirname(plugin)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for d, dirs, files in os.walk(plugin):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(d, name)
            z.write(path, os.path.relpath(path, base))  # keeps the mode (the runner's x bit)
PY

{
  echo "# unsupervised $TAG"
  echo
  awk -v ver="$VERSION" '
    /^## \[/ { if (on) exit; if (index($0, "[" ver "]")) { on = 1; next } }
    on { print }
  ' "$ROOT/CHANGELOG.md"
} >"$OUT/release-notes.md"

echo "$ASSET"
echo "$ZIP"
