# Opt-in

`opt-in/` holds optional topics to add as needed, each as a whole, by naming them to `install.sh` (see the [README](../README.md#installation)).

## Layout

A topic mirrors the layout of `~/.claude`:

| Path | Purpose |
| --- | --- |
| `opt-in/<topic>/agents/` | Subagents, copied into `~/.claude/agents/`. |
| `opt-in/<topic>/hooks/` | Hook scripts, copied into `~/.claude/hooks/`. |
| `opt-in/<topic>/rules/` | Rules, copied into `~/.claude/rules/`. |
| `opt-in/<topic>/skills/` | Skills, copied into `~/.claude/skills/`. |
| `opt-in/<topic>/README.md` | What the topic does, its contents, requirements and tests; not installed. |
| `opt-in/<topic>/settings.json` | Only the keys of the topic, merged into `~/.claude/settings.json`; arrays, such as permission rules, `sandbox.filesystem.allowRead` or the hooks under the `Bash` matcher, are combined with the existing entries, not replaced. |
| `tests/opt-in/<topic>.test.sh` | Tests of the topic, run by `tests/run.sh`. |

A topic has only the directories it needs. A Bash hook of a topic also needs the core `hooks/lib/` in `~/.claude/hooks/lib/`, which `install.sh` always installs. To turn a topic off, run `install.sh` with the remaining topics; it removes the topic's files and keys.
