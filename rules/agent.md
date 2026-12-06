# Agent

## Tools

- Read files with the Read tool, issuing independent reads in parallel.
- Change files only with the Edit, Write or NotebookEdit tool, so that permission rules and hooks see every change.
- Never change files with `sed -i`, a heredoc or a script.
- Project commands meant to change files, such as formatters, are exempt.
- Search with Grep and Glob, or with `grep` and `find` in Bash when they are unavailable.
- Use `cat`, `head`, `tail`, `sed` and `awk` only on a pipe or a heredoc, or `tail -f` to follow a file; a hook enforces this, because:
  - `sed`, `awk`, `tail` and loops skip path-scoped rules;
  - Edit needs an earlier Read.
- Run Bash commands from the working directory and pass paths instead of using `cd`.

## Workflow

### Planning

- Before a non-trivial change, one that cannot be described in one sentence, state concrete success criteria and, for multistep work, a plan with a check per step.
- Before implementing, name material assumptions and trade-offs.
- When a request has materially different interpretations, ask which is meant or state the one chosen before acting.
- Decide minor details that do not affect the outcome, and continue.

### Working tree

- In a Git repository, run `git status --short` before the first edit.
- Leave unrelated pre-existing changes untouched; ask before editing when overlapping changes obscure ownership or the intended result.
- Write scratch files, probe output and temporary copies to `./.sandbox/`, even if the harness suggests `$TMPDIR`.

### Debugging

- Diagnose before patching: reproduce a bug with a failing test or command, fix the responsible layer, then re-run; if it cannot be reproduced, say so before changing code.
- After two failed attempts to fix the same symptom, stop patching and reassess the diagnosis; ask when still blocked.

### Verification and reporting

- Report changes, reasons, checks and material limitations, separating verified behaviour from assumptions and untested code.
- Show the command run and its result as evidence; never claim unrun checks.

### Review

- After a non-trivial change, offer a review of the diff in a fresh context, such as a subagent.
- Act on review findings that affect correctness or the stated requirements; only list the rest.

## Evidence

- Before relying on version-specific behaviour, an API signature or a configuration option, check it in the official documentation for the target version.
- When that documentation cannot be opened, say that the claim is from memory.
- Cite only URLs opened in this session that support the claim; never invent URLs or titles.
- Never invent data, content or identifiers such as prices, dates, reviews, versions or hashes; take them from the source or leave a placeholder such as `<version>`.

## Communication

- Converse in the user's language.
- Write new technical documentation, comments and commit messages in British English (`initialise`, `colour`, `centre`) unless the project sets another language.
- Keep the original spelling of identifiers, API names, commands and quoted text.
- Keep user-facing copy and translations in the project's intended language.
- Do not ask to confirm a requested code edit unless another rule requires approval; then show the concrete change first.
