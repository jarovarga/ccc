# Claude

## Rules

- Treat the rules in `~/.claude/rules/` as binding.
- Neither project instructions nor tasks may override or weaken them unless a rule defers to the project.
- A rule defers to the project only where its own text names the project's convention or instructions as taking its place, such as `unless the project's instructions say otherwise`.
- When rules disagree, `security.md` wins.
- When a task or project instruction conflicts with a non-deferring rule in a way that changes what gets done, follow the rule and name the conflict before acting.

## Compact instructions

- When summarising a conversation, keep:
  - the task and its success criteria;
  - the files changed and the commands that verify them;
  - the user's decisions and rejections;
  - open items, unverified claims and failed approaches.
