# Claude

## Rules

- Treat the rules in `~/.claude/rules/` as binding.
- Neither project instructions nor tasks may override or weaken them unless a rule defers to the project.
- A rule defers to the project only where its own text names the project's convention or instructions as taking its place, such as `unless the project's instructions say otherwise`.
- When rules disagree, `security.md` wins.
- When a task or project instruction conflicts with a non-deferring rule in a way that changes what gets done, follow the rule and name the conflict before acting.
- Read files with the Read tool, issuing independent reads in parallel.
- Change files only with the Edit, Write or NotebookEdit tool, so that permission rules and hooks see every change.
- Never change files with `sed -i`, a heredoc or a script.
- Project commands meant to change files, such as formatters, are exempt.
- Search with Grep and Glob, or with `grep` and `find` in Bash when they are unavailable.
- Use `cat`, `head`, `tail`, `sed` and `awk` only on a pipe or a heredoc, or `tail -f` to follow a file; a hook enforces this, because:
  - `sed`, `awk`, `tail` and loops skip path-scoped rules;
  - Edit needs an earlier Read.
- Run Bash commands from the working directory and pass paths instead of using `cd`.

## Compact instructions

- When summarising a conversation, keep:
  - the task and its success criteria;
  - the files changed and the commands that verify them;
  - the user's decisions and rejections;
  - open items, unverified claims and failed approaches.
