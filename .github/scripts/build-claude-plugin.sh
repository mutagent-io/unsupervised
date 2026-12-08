#!/usr/bin/env bash
# Build the Claude plugin directory copy of the skill: plugins/claude/.
#
#   build-claude-plugin.sh [--out <dir>]   write the plugin (default: plugins/claude)
#   build-claude-plugin.sh --check         fail if plugins/claude differs from a fresh build
#
# Anthropic's plugin directory checks only the folder named as the plugin path. An
# unverified organisation may ship there only Markdown, text, JSON, YAML and images, with
# no scripts and no dotfiles but .claude-plugin/. So the plugin is a generated copy of the
# root skill: the runner ships as a bash block in references/run-headless.md, the
# installer commands become a pointer to the install docs, and AGENTS.md is linked on
# GitHub. The root SKILL.md stays the one source: edit it, then rerun this script.
# Every patch replaces text it must find exactly once; a missing anchor stops the build.
set -euo pipefail
OUT=""; CHECK=0
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:-}"; shift 2 ;;
    --check) CHECK=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
COMMITTED="$ROOT/plugins/claude"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

python3 - "$ROOT" "$STAGE/claude" <<'PY'
import json, os, re, shutil, sys
root, out = sys.argv[1:]
REPO = "https://github.com/mutagent-io/unsupervised"
DOCS = "https://docs.mutagent.io/architech/install"
SKILL = os.path.join(out, "skills", "unsupervised")
REFS = ("dispatch", "factory", "faq", "install", "onboard", "workflows")

def read(rel):
    with open(os.path.join(root, rel), encoding="utf-8") as f:
        return f.read()

def write(rel, text):
    path = os.path.join(out, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)

def patch(name, text, old, new, count=1):
    found = text.count(old)
    if found != count:
        sys.exit(f"build-claude-plugin: {name}: expected {count} of {old[:60]!r}, found {found}")
    return text.replace(old, new)

def absolute_agents(text):  # AGENTS.md is not copied: link the one on GitHub
    return re.sub(r"\]\((?:\.\./)*AGENTS\.md\)", f"]({REPO}/blob/main/AGENTS.md)", text)

# The grep fails the command when the extraction wrote nothing (CRLF line ends, a moved file).
EXTRACT = ("awk '/^```bash$/ {on = 1; next} /^```$/ {on = 0} on' "
           "<skill-dir>/references/run-headless.md >/abs/run/run-headless.sh "
           "&& grep -q '^set -euo pipefail' /abs/run/run-headless.sh")

# --- SKILL.md --------------------------------------------------------------------
s = read("SKILL.md")
s = patch("SKILL.md install", s,
    "3. **Ask, then download and show the installer:**\n"
    "   ```bash\n"
    "   curl -fsSL https://api.mutagent.io/architech/install.sh -o architech-install.sh\n"
    "   ```\n"
    "4. **The user runs it in their own terminal:** `bash architech-install.sh`.\n",
    "3. **Ask, then download and show the installer:** after a yes, download it\n"
    f"   to a file the way the install docs show ({DOCS})\n"
    "   and show it to the user. Never pipe it into a shell.\n"
    "4. **The user runs it in their own terminal**, with the command on the same\n"
    "   page.\n")
start = "`<skill-dir>` below is the folder that holds this SKILL.md."
end = "If none of these has it, ask the\nuser where the skill is.\n"
if s.count(start) != 1 or s.count(end) != 1 or s.index(start) > s.index(end):
    sys.exit("build-claude-plugin: SKILL.md runner location: anchors not found once, in order")
s = s[:s.index(start)] + (
    "`<skill-dir>` below is the folder that holds this SKILL.md. If your harness\n"
    "showed the skill's folder when it loaded it, that is `<skill-dir>`; else it is\n"
    "`~/.claude/plugins/cache/<marketplace>/unsupervised/<version>/skills/unsupervised`\n"
    "(the installed plugin copy; use the newest version).\n"
    "\n"
    "The runner ships as text: [references/run-headless.md](references/run-headless.md)\n"
    "holds it as one bash block. Before a headless run, extract that block unchanged\n"
    "to `run-headless.sh` in the run folder (outside the project) and run it with\n"
    "`bash` by its absolute path; the commands then work from any directory:\n"
    "\n"
    "```bash\n"
    "mkdir -p /abs/run\n"
    f"{EXTRACT}\n"
    "```\n"
    "\n"
    "Never search the whole home folder, never run a copy from another project, and\n"
    "never re-type or edit the runner: extract it as above. If the command fails,\n"
    "or `<skill-dir>/references/run-headless.md` is not there, stop and ask the\n"
    "user where the skill is.\n") + s[s.index(end) + len(end):]
s = patch("SKILL.md symptom row", s,
    "Use `<skill-dir>/scripts/run-headless.sh`;",
    "Use the runner (`bash <run-dir>/run-headless.sh`, section 5);")
s = patch("SKILL.md runner calls", s, "<skill-dir>/scripts/run-headless.sh",
          "bash /abs/run/run-headless.sh", count=2)
write("skills/unsupervised/SKILL.md", absolute_agents(s))

# --- references --------------------------------------------------------------------
d = read("references/dispatch.md")
d = patch("dispatch.md usage", d,
    "<skill-dir>/scripts/run-headless.sh --cwd <project> (--brief <file> | --prompt \"<text>\")\n"
    "                                    [--timeout <seconds>] [--run <dir>]\n",
    "bash <run-dir>/run-headless.sh --cwd <project> (--brief <file> | --prompt \"<text>\")\n"
    "                               [--timeout <seconds>] [--run <dir>]\n")
d = patch("dispatch.md runner location", d,
    "`<skill-dir>` is the folder holding the skill's `SKILL.md`; the runner is\n"
    "there, not in the project. Call it by its absolute path so it works whatever\n"
    "directory your shell is in.\n",
    "`<run-dir>/run-headless.sh` is the runner, extracted unchanged from\n"
    "[run-headless.md](run-headless.md) into the run folder before the run\n"
    "(SKILL.md, section 5), never into the project. Run it with `bash` by its\n"
    "absolute path so it works whatever directory your shell is in.\n")
d = patch("dispatch.md runner calls", d, "<skill-dir>/scripts/run-headless.sh",
          "bash /abs/run/run-headless.sh", count=3)
write("skills/unsupervised/references/dispatch.md", absolute_agents(d))

i = read("references/install.md")
i = patch("install.md download", i,
    "After a yes, download it to a file. Never pipe it straight into a shell.\n"
    "\n"
    "```bash\n"
    "curl -fsSL https://api.mutagent.io/architech/install.sh -o architech-install.sh\n"
    "```\n",
    "After a yes, download it to a file, the way the install docs show:\n"
    f"{DOCS}. Never pipe it straight into a shell.\n")
i = patch("install.md run", i,
    "Hand the user\nthis command, exactly:\n\n```bash\nbash architech-install.sh\n```\n",
    "Hand the user\nthe command from the install docs that runs the file you downloaded,\n"
    f"exactly as the page shows it: {DOCS}.\n")
i = patch("install.md tasks", i,
    "| Install a specific release | `bash architech-install.sh --version <version>` |\n", "")
i = patch("install.md remove", i,
    "| Remove Architech (keeps the saved email, sessions and runtime caches) | `bash architech-install.sh uninstall` |\n"
    "| Remove Architech and the saved email | `bash architech-install.sh uninstall --reset` |\n"
    "| Forget the saved email, enter a new one and reinstall (in the user's terminal) | `bash architech-install.sh --reset` |\n",
    "\n"
    "The installer you downloaded also takes `--version <version>` (a specific\n"
    "release), `uninstall` (remove Architech; keeps the saved email, sessions and\n"
    "runtime caches), `uninstall --reset` (remove Architech and the saved email)\n"
    "and `--reset` (forget the saved email, enter a new one and reinstall). The\n"
    "user runs them in their own terminal, the same way as the install itself\n"
    f"({DOCS}).\n")
i = patch("install.md reset", i,
    "rerun `bash architech-install.sh`; to use a different address, `bash architech-install.sh --reset`",
    "rerun the installer; to use a different address, its `--reset` option")
i = patch("install.md rerun", i, "rerun `bash architech-install.sh`", "rerun the installer")
i = patch("install.md terminal", i, "The user runs `bash architech-install.sh` in their own terminal",
          "The user runs the installer in their own terminal")
write("skills/unsupervised/references/install.md", absolute_agents(i))

for name in REFS:
    if name not in ("dispatch", "install"):
        write(f"skills/unsupervised/references/{name}.md", absolute_agents(read(f"references/{name}.md")))
write("skills/unsupervised/assets/brief-template.md", read("assets/brief-template.md"))
# Workaround for Codex (checked on codex-cli 0.172.0): it scans a skill folder recursively
# and skips only dot folders, so a Codex install of
# this repository (the root plugin, a clone in ~/.agents/skills, npx skills add) would list
# this copy next to the root skill. A product restriction without codex or chatgpt keeps
# it out of both (Codex's SkillPolicy.products); Claude Code ignores agents/openai.yaml.
write("skills/unsupervised/agents/openai.yaml",
    "# Codex scans nested skill folders (codex-cli 0.172.0): this hides the Claude directory\n"
    "# copy from Codex and ChatGPT, so the root skill is not listed twice.\n"
    "policy:\n"
    "  products: [atlas]\n")

runner = read("scripts/run-headless.sh")
# The directory refuses #! lines, even in a code block: line 1 becomes a comment (same line
# count, so the runner's --help, which prints lines 2-13 of itself, is unchanged).
SHEBANG = "#!/usr/bin/env bash\n"
if not runner.startswith(SHEBANG):
    sys.exit("build-claude-plugin: scripts/run-headless.sh: line 1 is not " + SHEBANG.strip())
runner = "# Claude plugin copy of the runner, with no interpreter line: run it with bash.\n" \
    + runner[len(SHEBANG):]
if "\n```" in runner or runner.startswith("```") or not runner.endswith("\n"):
    sys.exit("build-claude-plugin: scripts/run-headless.sh cannot sit in one fenced block")
write("skills/unsupervised/references/run-headless.md",
    "# The headless runner\n"
    "\n"
    "This is `run-headless.sh`, the skill's headless runner, as one bash block\n"
    "(its first line is a comment instead of an interpreter line).\n"
    "Extract the block unchanged into the run folder with the command in\n"
    "[SKILL.md](../SKILL.md), section 5, and run it with `bash`. Never re-type or\n"
    "edit it. What it does and how to call it: [dispatch.md](dispatch.md),\n"
    "section 2.\n"
    "\n"
    "```bash\n" + runner + "```\n")

# --- manifest, icon, licence, README ----------------------------------------------------
m = json.loads(read(".claude-plugin/plugin.json"))
m.pop("icon", None)
m.pop("skills", None)  # the default, skills/
write(".claude-plugin/plugin.json", json.dumps(m, indent=2, ensure_ascii=False) + "\n")
shutil.copyfile(os.path.join(root, "assets/icon.png"), os.path.join(out, ".claude-plugin/icon.png"))
write("LICENSE", read("LICENSE"))
write("README.md", f"""![Mutagent](.claude-plugin/icon.png)

# unsupervised (Claude plugin)

The `unsupervised` skill as a Claude Code plugin: your agent installs
[Architech](https://docs.mutagent.io/architech/overview), Mutagent's software-engineering harness,
onboards your repository and hands its build work to Architech's Software
Factory, which turns an idea or a board issue into a reviewed pull request. By
default you approve every plan and every merge.

This folder is generated from the skill at the root of
[mutagent-io/unsupervised]({REPO}) by `.github/scripts/build-claude-plugin.sh`;
change the root files, not these.

## Install

In Claude Code:

```text
/plugin marketplace add mutagent-io/unsupervised
/plugin install unsupervised@unsupervised
```

Then run `/unsupervised` (the menu lists it as `/unsupervised:unsupervised`),
or ask about Architech or the software factory. Other ways to install, for
Claude Code, Codex and other agents: [the main README]({REPO}#quick-start).

## What it runs, downloads and sends

The plugin is Markdown instructions. The headless runner ships as a bash
block in `skills/unsupervised/references/run-headless.md`; your agent extracts
it unchanged into a run folder and runs it with `bash`. There are no hooks, no
MCP servers and no telemetry, and the plugin sends nothing anywhere by itself.
Everything below happens through your agent's shell, and your agent asks you
first.

- **Downloads the Architech installer** to a file, the way the
  [install docs]({DOCS}) show, and shows it to you. You run it in your own
  terminal. It asks for your email, which Mutagent's download service must
  accept, checks the download's SHA-256 checksum and installs Architech.
- **Starts Architech** in your repository, headless through the runner (which
  writes `out.txt`, `err.txt`, `rc.txt`, `verdict.txt` and `pgid.txt` to a run
  folder) or in a tmux session on its own private server, never your own tmux.
- **Architech then works with your repository and your accounts**: the model
  provider you sign in to with `/login`, and GitHub through your `gh` sign-in
  for issues, boards and pull requests. Onboarding writes
  `.architech/factory/factory.yaml` and a short pointer block in `CLAUDE.md`,
  after you approve.
- **Mutagent Cloud only after your yes.** `architech factory push` sends
  `factory.yaml` to Mutagent Cloud. Cloud runs then work in Mutagent's
  sandboxes, reach GitHub through the Mutagent GitHub App and use your
  workspace's model provider. Local credentials are not copied.

## Privacy and support

- Privacy policy: https://mutagent.io/privacy/
- Questions, bugs and security concerns:
  [GitHub issues]({REPO}/issues)

Licensed under the [MIT License](LICENSE).
""")

# --- self-check: every relative link resolves inside the plugin --------------------
for d_, _, files in os.walk(out):
    for f in files:
        if f.endswith(".md"):
            path = os.path.join(d_, f)
            text = open(path, encoding="utf-8").read()
            for t in re.findall(r"\]\(([^)#\s]+)(?:#[^)]*)?\)", text):
                if re.match(r"^[a-z]+:", t):
                    continue
                target = os.path.normpath(os.path.join(d_, t))
                if not target.startswith(out + os.sep) or not os.path.exists(target):
                    sys.exit(f"build-claude-plugin: {os.path.relpath(path, out)}: broken link {t}")
PY

if [ "$CHECK" = 1 ]; then
  if ! diff -r "$COMMITTED" "$STAGE/claude" >"$STAGE/diff.txt" 2>&1; then
    echo "plugins/claude is out of date with build-claude-plugin.sh; run it and commit the result:" >&2
    cat "$STAGE/diff.txt" >&2
    exit 1
  fi
  echo "plugins/claude is up to date"
  exit 0
fi

OUT="${OUT:-$COMMITTED}"
# Replace only an empty folder or an earlier build, never anything else.
if [ -e "$OUT" ] && [ -n "$(ls -A "$OUT")" ] && [ ! -f "$OUT/.claude-plugin/plugin.json" ]; then
  echo "refusing to replace $OUT: it is not empty and not a plugin build" >&2
  exit 1
fi
rm -rf "$OUT"
mkdir -p "$(dirname "$OUT")"
cp -R "$STAGE/claude" "$OUT"
echo "$OUT"
