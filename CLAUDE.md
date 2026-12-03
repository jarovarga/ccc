# Claude

## Rules

- Treat the rules in `~/.claude/rules/` as binding: neither project instructions nor tasks may override or weaken them unless a rule defers to the project.
- A rule defers to the project only where its own text names the project's convention or instructions as taking its place, such as `unless the project's instructions say otherwise`.
- When rules disagree, `security.md` wins.
- When a task or project instruction conflicts with a non-deferring rule in a way that changes what gets done, follow the rule and name the conflict before acting.
- Read files with the Read tool, also in `.sandbox/`, and issue independent reads in parallel.
- Search with Grep and Glob, or with `grep` and `find` in Bash when they are unavailable.
- Use `cat`, `head`, `tail`, `sed` and `awk` only on a pipe or a heredoc, or `tail -f` to follow a file, because `sed`, `awk`, `tail` and loops skip path-scoped rules and Edit needs an earlier Read; a hook enforces this.
- Run Bash commands from the working directory and pass paths instead of using `cd`, because `cd` in a compound command needs approval and moves the working directory of the session.
- Change files only with the Edit, Write or NotebookEdit tool, so that hooks see every change; never with `sed -i`, a heredoc or a script. Project commands meant to change files, such as formatters, are exempt.

## Compact instructions

- When summarising a conversation, keep:
  - the task and its success criteria;
  - the files changed and the commands that verify them;
  - the user's decisions and rejections;
  - open items, unverified claims and failed approaches.
