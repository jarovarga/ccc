# Claude Code Config (CCC)

```text
 ██████╗ ██████╗ ██████╗
██╔════╝██╔════╝██╔════╝
██║     ██║     ██║
██║     ██║     ██║
╚██████╗╚██████╗╚██████╗
 ╚═════╝ ╚═════╝ ╚═════╝
```

[![CI](https://github.com/jarovarga/ccc/actions/workflows/ci.yml/badge.svg)](https://github.com/jarovarga/ccc/actions/workflows/ci.yml)

A personal, user-level [Claude Code](https://code.claude.com) configuration.

> [!note]
> Built for the CLI. The desktop app loads the instructions and rules, but not the settings, skills or agents.

## Features

- A strict sandbox with a closed network and blocked credential files; it is the security boundary. Commands may listen on local ports, so that a dev server or test database runs in the sandbox.
- Permission rules that deny credential reads and commands run through a shell wrapper, so that Claude runs the command directly, and ask only before bulk deletions, wiping file contents and editing `.mcp.json`; everything else is left to auto mode.
- A hook that blocks reading files through Bash, because only the Read tool loads path-scoped rules.
- Lower limits for compaction, tool output, web searches and subagents, so that the context and the cost of a session stay bounded.
- No features that act without a request, such as recaps, prompt suggestions, continuing after a usage limit, or Code Mode, whose scripts run outside the sandbox.
- Nothing synced from or published to the claude.ai account, and no attribution in commits and pull requests.
- Session transcripts kept for 14 days, as they can hold sensitive data.
- Replies in the user's language; documentation, comments and commit messages in British English.
- Rules for agent workflow, security and writing instructions.
- A status line with the model, the effort, the context and rate limit usage, the number of compactions, and the session cost.
- A read-only `Explore` agent on Haiku that follows these rules.
- A `/session` command that saves the state of the work and resumes it in a new session.
- A `/codify` command that turns an instruction into a rule and adds it to the local rules after approval.

The [settings reference](https://code.claude.com/docs/en/settings-reference) describes each setting.

## Installation

Install or update the core and the chosen [opt-in topics](docs/opt-in.md) in a terminal, outside Claude Code:

```bash
curl -fsSL https://raw.githubusercontent.com/jarovarga/ccc/main/install.sh | bash -s -- code git github rtk
```

- A later run without topics installs the ones remembered in `~/.claude/ccc.conf`; naming topics replaces them.
- `~/.claude/settings.json` is updated in place, and the previous one is kept as `settings.json.bak`.
- Your own settings and changes, including those Claude Code writes, stay; settings the repository has dropped are removed unless you changed them.
- `~/.claude/ccc.settings.json` records what the last run installed and is not meant to be edited.
- Files that an earlier run installed and the repository no longer has are removed; `rules/local/` is never overwritten.
- `CCC_REF` installs another branch, tag or commit.

## Limitations

- Permission rules match the text of a command, so another form of it, such as an absolute path or `bash -lc`, gets past them; only the sandbox holds.
- An allow rule for a WebFetch domain also opens that domain to sandboxed commands.
- On macOS, sandboxed `/usr/bin/curl` trusts only the roots in `/etc/ssl/cert.pem` and fails with exit code 60 for hosts chained to other roots; set `CURL_CA_BUNDLE` in the project that needs them.
- With `CLAUDE_CONFIG_DIR` set, as for another install target or in `tests/qa.sh`, the instructions, rules and skills still name `~/.claude`, because `install.sh` rewrites the paths only in `settings.json`.

## Design

Each check sits in the layer that can hold it:

- The sandbox is the security boundary for files and the network.
- Permission rules and hooks guard only secrets and operations that cannot be undone, such as reading credentials, force-pushing or discarding uncommitted work.
- Rules govern everything else, and auto mode approves routine work, so that it does not prompt.

## Contents

| Path | Purpose |
| --- | --- |
| `agents/` | Subagents that replace or extend the built-in ones. |
| `docs/` | Documentation of the configuration. |
| `hooks/` | Scripts that Claude Code runs itself, outside the conversation, and in `hooks/lib/` the library that the Bash hooks share. |
| `opt-in/` | Optional topics to add as needed, each with its own `README.md`. |
| `rules/` | Rules that Claude follows in every project, such as for workflow and security. |
| `skills/` | Skills and slash commands that the user or Claude can start. |
| `tests/` | A quality assurance script for a live session and automated tests for the configuration. |
| `CLAUDE.md` | Instructions that Claude loads at the start of every session. |
| `install.sh` | Installer that downloads the repository and sets up `~/.claude`. |
| `settings.json` | User settings for permissions, the sandbox and the interface. |

## Local rules

`rules/local/` holds rules of your own, such as personal preferences or settings of one machine.

- `codex.md` starts empty and loads in every session.
- A rule for some files only goes into its own file with `paths`.
- Claude can edit the directory; in auto mode an edit there does not prompt.
- `/codify` writes new rules there.
- `install.sh` creates only the files that are missing there.

> [!tip]
> To keep lasting rules apart from the state of the work, add this to `codex.md`:
>
> ```markdown
> ## Memory
>
> - When the user asks to remember something, propose `/codify <instruction>`, or save it to the project's auto memory when it applies to that project only.
> - Write `.sandbox/context.md` only through `/session save`.
> ```

## Compatibility

Requires Claude Code 2.1.354 or later and at least macOS 15 (Sequoia). Updates install no older version, but an older one still starts.

The hooks and the status line need `jq` on the `PATH`; macOS includes it as `/usr/bin/jq`. Without it, `hooks/read.sh` blocks every Bash call.

## Tests

Quality assurance in Claude Code with this configuration instead of `~/.claude`:

```bash
tests/qa.sh
```

Automated tests (each named after what it checks):

```bash
tests/run.sh
```

> [!note]
> Check `debug.log` for the output of failed tests.

## Documentation

| Path | Purpose |
| --- | --- |
| [docs/opt-in.md](docs/opt-in.md) | The layout of the optional topics. |
| [docs/ssh.md](docs/ssh.md) | A persistent SSH agent on macOS and SSH commit signing that work in the sandbox. |
| [docs/statusline.md](docs/statusline.md) | The fields, glyphs and colours of the status line. |

## Security

To report a vulnerability, see [SECURITY.md](SECURITY.md).

## License

ISC, see [LICENSE](LICENSE).
