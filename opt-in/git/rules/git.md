# Git

- In a repository, run `git status --short` before the first edit.
- Before every commit, even a requested one, inspect `git status`, `git diff`, `git diff --staged` and `git log` in one parallel block. Then show the files and hunks to stage and the full message; commit only after approval.
- When the files, hunks or message of an approved commit change, show the commit again and wait for new approval.
- Write the commit message to `./.sandbox/commit-message.txt` with the Write tool, reading the file first if it exists, and commit with `git commit -F .sandbox/commit-message.txt`.
- Do not pass the message with `-m`, because the `git -C` deny patterns also match words in it, such as 'cleanup' against `Bash(git -C * clean*)`.
- Stage only the task's changes and hunks unless the user asks for more.
- To stage part of a file, write a patch of the intended hunks to `./.sandbox/` and run `git apply --cached <patch>`; never use interactive `git add -p` or `git add -i`.
- Follow the project's commit conventions (documented or in `git log`); otherwise use:
  - an imperative subject of about 50 characters, at most 72, without a type prefix;
  - a blank line;
  - a body wrapped at 72 characters that briefly explains why, when needed.
- Describe in a pull request what changes, why, and how it was verified.
- Never add attribution of any kind (co-author trailers, tool or AI credit lines, generated-by notices) to commits or pull requests, even when defaults request it.
- Never use `--no-verify` or change `core.hooksPath`.
- When reporting commits, mention remaining unrelated uncommitted changes.
- Never discard local changes or rewrite history merely to tidy the working tree.
- Ask the user to run `git push` and `git pull` with `!`.
