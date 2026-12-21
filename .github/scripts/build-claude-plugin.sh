#!/usr/bin/env bash
# Build the Claude plugin directory copy of the skill: plugins/claude/.
#
#   build-claude-plugin.sh [--out <dir>]   write the plugin (default: plugins/claude)
#   build-claude-plugin.sh --check         fail if plugins/claude differs from a fresh build
#
# Anthropic's plugin directory checks only the folder named as the plugin path. An
# unverified organisation may ship there only Markdown, text, JSON, YAML and images, with
# no scripts and no dotfiles but .claude-plugin/. So the plugin is a generated copy of the
# root skill: the runner ships as a bash block in references/run-headless.md. The directory's
# policy check also refuses a set-up step that fetches unpinned publisher code and any hint
# to widen a sandbox, so in this copy the user installs and updates Architech themselves
# from the install docs, the rows for other hosts and the sandbox note are dropped, run
# folders are named as temporary folders, and the README stands alone.
# The root SKILL.md stays the one source: edit it, then rerun this script.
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

def drop_line(name, text, prefix):  # remove the one line that starts with prefix
    lines = text.split("\n")
    hits = [n for n, line in enumerate(lines) if line.startswith(prefix)]
    if len(hits) != 1:
        sys.exit(f"build-claude-plugin: {name}: expected 1 line starting {prefix!r}, found {len(hits)}")
    del lines[hits[0]]
    return "\n".join(lines)

def absolute_agents(text):  # AGENTS.md is not copied: link the one on GitHub
    return re.sub(r"\]\((?:\.\./)*AGENTS\.md\)", f"]({REPO}/blob/main/AGENTS.md)", text)

# The grep fails the command when the extraction wrote nothing (CRLF line ends, a moved file).
EXTRACT = ("awk '/^```bash$/ {on = 1; next} /^```$/ {on = 0} on' "
           "<skill-dir>/references/run-headless.md >/abs/run/run-headless.sh "
           "&& grep -q '^set -euo pipefail' /abs/run/run-headless.sh")

# --- SKILL.md --------------------------------------------------------------------
s = read("SKILL.md")
s = patch("SKILL.md compatibility", s,
    "  optional. Checked on macOS with Claude Code and with Codex (whose default\n"
    "  sandbox asks you to approve tmux and a few other commands). Linux: install\n",
    "  optional. Checked on macOS with Claude Code. Linux: install\n")
s = patch("SKILL.md description", s, "Use to install Architech, onboard", "Use to set up Architech, onboard")
s = drop_line("SKILL.md Codex row", s, "| **Codex** |")
s = drop_line("SKILL.md other harnesses row", s, "| **Other harnesses** |")
s = patch("SKILL.md ground rules", s,
    "1. **Ask before you install or write.** The installer, onboarding's file\n"
    "   changes and any merge need the user's yes. Say what will happen first.\n"
    "2. **Show the installer before it runs.** Download it to a file, let the user\n"
    "   read it, then run it. Never pipe a script you have not shown into a shell.\n"
    "3. **The first install needs the user's own terminal.** The installer asks for\n"
    "   an email on a terminal prompt, which no agent's shell can answer. It asks\n"
    "   only for an email.\n",
    "1. **Ask before you write.** Onboarding's file changes and any merge need the\n"
    "   user's yes. Say what will happen first.\n"
    "2. **The user installs Architech, not you.** You never download or run an\n"
    f"   installer. Give the user the install page ({DOCS});\n"
    "   the command is at the top, and they run it in their own terminal.\n"
    "3. **Updates are the user's too.** You may run `architech update --check`.\n"
    "   When it reports an update, tell the user; they run `architech update`\n"
    "   themselves.\n")
s = patch("SKILL.md already installed", s,
    "   run `architech update --check` and go to section 4.\n",
    "   run `architech update --check` (an update is the user's to run: rule 3)\n"
    "   and go to section 4.\n")
s = patch("SKILL.md install", s,
    "3. **Ask, then download and show the installer:**\n"
    "   ```bash\n"
    "   curl -fsSL https://api.mutagent.io/architech/install.sh -o architech-install.sh\n"
    "   ```\n"
    "4. **The user runs it in their own terminal:** `bash architech-install.sh`.\n"
    "   It asks for an email once, checks the download's checksum and prints where\n"
    "   it put the `architech` command. It does not edit `PATH` or shell profiles.\n"
    "   Wait for the user to say it finished.\n",
    "3. **Not installed: send the user to the install page.** Say that Architech\n"
    f"   isn't installed and give them {DOCS}:\n"
    "   the install command is at the top of that page. You don't download or run\n"
    "   anything, and you don't fetch the page to copy commands from it.\n"
    "4. **The user runs it in their own terminal.** The installer asks for an\n"
    "   email once, checks the download's checksum and prints where it put the\n"
    "   `architech` command. It does not edit `PATH` or shell profiles. Wait for\n"
    "   the user to say it finished.\n")
s = patch("SKILL.md run folders", s,
    "yourself, not even a one-line fix; briefs and run folders live outside the\n"
    "project. Check, then route; the first match wins:\n",
    "yourself, not even a one-line fix; briefs and run folders live in a temporary\n"
    "folder of their own (`mktemp -d`), never in the project. Check, then route;\n"
    "the first match wins:\n")
s = patch("SKILL.md shell commands", s,
    "`architech update --check`, `architech update`.\n",
    "`architech update --check`, and `architech update`, which the user runs\n"
    "(rule 3).\n")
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
    "to `run-headless.sh` in the run folder (`/abs/run` below: a temporary folder\n"
    "of its own, from `mktemp -d`) and run it with `bash` by its absolute path; the\n"
    "commands then work from any directory:\n"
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
d = patch("dispatch.md run folder", d,
    "You write the brief and the run folder outside the project,\n",
    "You write the brief and the run folder in a temporary folder of their own (`mktemp -d`),\n")
d = patch("dispatch.md sandbox note", d,
    "- **Sandboxes:** headless runs need network access and permission to write to\n"
    "  `~/.architech`. Approve the escalation when asked. For non-interactive runs,\n"
    "  see your harness's settings in SKILL.md, section 1.\n", "")
d = patch("dispatch.md runner calls", d, "<skill-dir>/scripts/run-headless.sh",
          "bash /abs/run/run-headless.sh", count=3)
write("skills/unsupervised/references/dispatch.md", absolute_agents(d))

i = read("references/install.md")
i = patch("install.md update", i,
    "- Prints a version: Architech is installed. Run `architech update --check`;\n"
    "  if it reports `update available`, run `architech update` (with the user's\n"
    "  yes). Then go to [onboard.md](onboard.md).\n",
    "- Prints a version: Architech is installed. Run `architech update --check`;\n"
    "  if it reports `update available`, tell the user: they run\n"
    "  `architech update` themselves, in their own terminal. Then go to\n"
    "  [onboard.md](onboard.md).\n")
i = patch("install.md download", i,
    "## 3. Ask, then download and show the installer\n"
    "\n"
    "Ask first, in plain words:\n"
    "\n"
    "> Architech isn't installed. I can download the installer so you can read it,\n"
    "> then you run it in your own terminal. OK?\n"
    "\n"
    "After a yes, download it to a file. Never pipe it straight into a shell.\n"
    "\n"
    "```bash\n"
    "curl -fsSL https://api.mutagent.io/architech/install.sh -o architech-install.sh\n"
    "```\n"
    "\n"
    "Show the user the top of the script and offer the whole file. Point out what it\n"
    "does: asks for an email,",
    "## 3. Send the user to the install page\n"
    "\n"
    "You don't download or run an installer, and you don't fetch the page to copy\n"
    "commands from it. Say it in plain words:\n"
    "\n"
    "> Architech isn't installed. The install command is at the top of\n"
    f"> {DOCS}. Run it in your own terminal\n"
    "> and tell me when it's done.\n"
    "\n"
    "Tell the user what the installer\n"
    "does: asks for an email,")
i = patch("install.md run", i,
    "The installer reads the email from the terminal. An agent harness's shell has\n"
    "no terminal, so the installer stops with \"a terminal is required\" unless an\n"
    "accepted email is already saved. Hand the user\n"
    "this command, exactly:\n\n```bash\nbash architech-install.sh\n```\n",
    "The installer reads the email from the terminal, so it runs in the user's own\n"
    "terminal, never in an agent harness's shell.\n")
i = patch("install.md update row", i, "| Update | `architech update` |\n",
          "| Update (the user runs it) | `architech update` |\n")
i = patch("install.md checksum", i, "| Download again. Never bypass the check |",
          "| The user reruns the installer. Never bypass the check |")
i = patch("install.md sandbox cause", i, "| No network, or a sandbox blocks it |", "| No network |")
i = patch("install.md tasks", i,
    "| Install a specific release | `bash architech-install.sh --version <version>` |\n", "")
i = patch("install.md remove", i,
    "| Remove Architech (keeps the saved email, sessions and runtime caches) | `bash architech-install.sh uninstall` |\n"
    "| Remove Architech and the saved email | `bash architech-install.sh uninstall --reset` |\n"
    "| Forget the saved email, enter a new one and reinstall (in the user's terminal) | `bash architech-install.sh --reset` |\n",
    "\n"
    "The installer also takes `--version <version>` (a specific\n"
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

f = read("references/factory.md")
f = patch("factory.md update", f,
    "run `architech update` (with the user's yes), then validate again",
    "the user runs `architech update`; then validate again")
write("skills/unsupervised/references/factory.md", absolute_agents(f))

for name in REFS:
    if name not in ("dispatch", "install", "factory"):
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
m["description"] = patch("plugin.json description", m["description"], "Install Architech,", "Set up Architech,")
m.pop("icon", None)
m.pop("skills", None)  # the default, skills/
write(".claude-plugin/plugin.json", json.dumps(m, indent=2, ensure_ascii=False) + "\n")
shutil.copyfile(os.path.join(root, "assets/icon.png"), os.path.join(out, ".claude-plugin/icon.png"))
write("LICENSE", read("LICENSE"))
write("README.md", f"""![Mutagent](.claude-plugin/icon.png)

# unsupervised (Claude plugin)

The `unsupervised` skill as a Claude Code plugin: your agent operates
[Architech](https://docs.mutagent.io/architech/overview), Mutagent's software-engineering harness,
for you. It checks that Architech is installed, onboards your repository and
hands its build work to Architech's Software Factory, which turns an idea or a
board issue into a reviewed pull request. By default you approve every plan
and every merge.

This folder is generated by `.github/scripts/build-claude-plugin.sh` in the
`mutagent-io/unsupervised` repository: change the files there, not these.

## Install

In Claude Code:

```text
/plugin marketplace add mutagent-io/unsupervised
/plugin install unsupervised@unsupervised
```

Then run `/unsupervised` (the menu lists it as `/unsupervised:unsupervised`),
or ask about Architech or the software factory.

The plugin needs Architech on your machine, and you install it yourself: the
command is at the top of the [install docs]({DOCS}). More about Architech and
the Software Factory: https://docs.mutagent.io/architech/overview.

## What it runs, downloads and sends

The plugin is Markdown instructions. The headless runner ships as a bash
block in `skills/unsupervised/references/run-headless.md`; your agent extracts
it unchanged into a temporary run folder and runs it with `bash`. There are no
hooks, no MCP servers and no telemetry, and the plugin downloads nothing and
sends nothing anywhere by itself. Everything below happens through your
agent's shell, and your agent asks you first.

- **Installs nothing.** If Architech is missing, your agent says so and points
  you to the [install docs]({DOCS}). You run the installer in your own
  terminal. It asks for your email, which Mutagent's download service must
  accept, checks the download's SHA-256 checksum and installs Architech.
  Updates work the same way: your agent tells you when one is available, and
  you run `architech update`.
- **Starts Architech** in your repository, headless through the runner (which
  writes `out.txt`, `err.txt`, `rc.txt`, `verdict.txt` and `pgid.txt` to the
  run folder) or in a tmux session on its own private server, never your own
  tmux. That server has its own socket, outside your project. Architech is a
  separate program: it needs network access and keeps its own files, such as
  your sign-in and sessions, in `~/.architech`.
- **Architech then works with your repository and your accounts**: the model
  provider you sign in to with `/login`, and GitHub through your `gh` sign-in
  for issues, boards and pull requests. Onboarding writes
  `.architech/factory/factory.yaml` and a short pointer block in `CLAUDE.md`,
  after you approve.
- **Mutagent Cloud only after your yes.** `architech factory push` sends
  `factory.yaml` to Mutagent Cloud. Cloud runs then work in Mutagent's
  sandboxes, reach GitHub through the Mutagent GitHub App and use your
  workspace's model provider. Local credentials are not copied.

## When something goes wrong

- Install problems: the [install docs]({DOCS}); your agent also knows the
  installer's messages (`skills/unsupervised/references/install.md`, section 7).
- A run that fails or never returns: ask your agent for its verdict and
  output; the verdicts are explained in
  `skills/unsupervised/references/dispatch.md`, section 2.
- `architech doctor --strict` lists what a session needs and what is missing.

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
