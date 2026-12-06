# Git

Rules, a hook and permissions for working with Git.

## Effect

- Claude shows the files, hunks and message before every commit and commits only after approval.
- Commits follow the project's conventions and carry no attribution.
- Claude asks the user to run `git push` and `git pull` with `!`.
- The built-in Git instructions are off, as they conflict with the rules.
- The hook blocks Git commands that skip the Git hooks (`--no-verify`, `commit -n`, `am -n`) or set configuration for one command (`git -c`, `--config-env`, `GIT_CONFIG_*`).
- The hook also blocks force-push (`push --force`, `-f`, `--force-with-lease`, `+<refspec>`) and commands that discard work Git cannot restore (`checkout .`, `checkout --`, `checkout --force`, `stash drop`, `stash clear`, `branch -D`, `branch --force`), matched by the subcommand, so a commit message that mentions them passes. Claude then takes another way without a prompt.
- Permission rules deny Git commands that cannot be undone, such as `reset --hard`, `clean` and `restore`.
- Neither Claude nor sandboxed commands can write `.git/config` or `.git/hooks` in a repository under the home directory, as their contents can run a program; `git init` there therefore fails in the sandbox, so run it with `!`.
- Sandboxed Git can read `~/.config/git/allowed_signers` to verify SSH signatures, see [docs/ssh.md](../../docs/ssh.md).

> [!note]
> The hook is a safety net: it does not follow `bash -c`, `eval`, scripts, aliases or options inside a variable.

> [!warning]
> Without the topic, only the instruction in the core `rules/security.md` guards against destructive Git commands, and sandboxed commands can write `.git/config` and `.git/hooks` in the working directory.

## Contents

| Path | Purpose |
| --- | --- |
| `hooks/git.sh` | Hook that checks every Git call before it runs. |
| `rules/git.md` | Rules for commits, staging and remote operations. |
| `settings.json` | Registration of the hook, the built-in Git instructions turned off, and permissions and sandbox settings for Git. |

## Requirements

- Install `jq`.
- Add `.sandbox/` to the global Git ignore file, such as `~/.config/git/ignore`, so that the scratch files that `rules/agent.md` puts there stay out of `git status` and commits.
- Install the core `hooks/lib/shell.sh` as `~/.claude/hooks/lib/shell.sh`; without it the hook fails and, through `onFailure: "block"`, blocks every Bash call.

## Tests

Run with the main tests. The test is named after the topic: `git.test.sh`.
