![Mutagent](.claude-plugin/icon.png)

# unsupervised (Claude plugin)

The `unsupervised` skill as a Claude Code plugin: your agent installs
[Architech](https://docs.mutagent.io/architech/overview), Mutagent's software-engineering harness,
onboards your repository and hands its build work to Architech's Software
Factory, which turns an idea or a board issue into a reviewed pull request. By
default you approve every plan and every merge.

This folder is generated from the skill at the root of
[mutagent-io/unsupervised](https://github.com/mutagent-io/unsupervised) by `.github/scripts/build-claude-plugin.sh`;
change the root files, not these.

## Install

In Claude Code:

```text
/plugin marketplace add mutagent-io/unsupervised
/plugin install unsupervised@unsupervised
```

Then run `/unsupervised` (the menu lists it as `/unsupervised:unsupervised`),
or ask about Architech or the software factory. Other ways to install, for
Claude Code, Codex and other agents: [the main README](https://github.com/mutagent-io/unsupervised#quick-start).

## What it runs, downloads and sends

The plugin is Markdown instructions. The headless runner ships as a bash
block in `skills/unsupervised/references/run-headless.md`; your agent extracts
it unchanged into a run folder and runs it with `bash`. There are no hooks, no
MCP servers and no telemetry, and the plugin sends nothing anywhere by itself.
Everything below happens through your agent's shell, and your agent asks you
first.

- **Downloads the Architech installer** to a file, the way the
  [install docs](https://docs.mutagent.io/architech/install) show, and shows it to you. You run it in your own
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
  [GitHub issues](https://github.com/mutagent-io/unsupervised/issues)

Licensed under the [MIT License](LICENSE).
