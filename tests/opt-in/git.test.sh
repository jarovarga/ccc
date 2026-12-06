#!/usr/bin/env bash
# Checks the settings of the opt-in git topic and which Bash calls its hook
# blocks.
set -o nounset
set -o pipefail

# shellcheck source=../lib/check.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/check.sh" || exit 1

readonly SETTINGS="${CCC_ROOT}/opt-in/git/settings.json"
readonly BLOCK=2 ALLOW=0

begin 'only topic keys'
assert_jq "${SETTINGS}" 'keys == ["hooks", "includeGitInstructions",
  "permissions", "sandbox"]'
assert_jq "${SETTINGS}" '.permissions | keys == ["deny"]'
assert_jq "${SETTINGS}" '.sandbox | keys == ["filesystem"]'
assert_jq "${SETTINGS}" \
  '.sandbox.filesystem | keys == ["allowRead", "denyWrite"]'

begin 'blocking hook'
assert_jq "${SETTINGS}" '.hooks == {"PreToolUse": [{"matcher": "Bash",
  "hooks": [{"command": "~/.claude/hooks/git.sh", "onFailure": "block",
    "timeout": 10, "type": "command"}]}]}'

begin 'built-in Git instructions off'
assert_jq "${SETTINGS}" '.includeGitInstructions == false'

begin 'git writes denied'
assert_jq "${SETTINGS}" '.sandbox.filesystem.denyWrite | sort
  == ["~/**/.git/config", "~/**/.git/hooks"]'
assert_jq "${SETTINGS}" '[.permissions.deny[]
  | select(startswith("Bash(") | not)] | sort
  == ["Edit(~/**/.git/config)", "Edit(~/**/.git/hooks/**)"]'

begin 'only git signers readable'
assert_jq "${SETTINGS}" '.sandbox.filesystem.allowRead
  == ["~/.config/git/allowed_signers"]'

begin 'destructive git commands denied'
assert_jq "${SETTINGS}" '[.permissions.deny[] | select(startswith("Bash("))]
  | sort == ([
  "checkout *-- *", "clean*", "filter-repo*", "gc --prune*",
  "reflog expire*", "reset --hard*", "restore*", "stash clear*",
  "switch *--discard-changes*", "switch *--force*", "switch -f*",
  "worktree remove *--force*", "worktree remove -f*"
] | map("Bash(git " + . + ")", "Bash(git -C * " + . + ")") | sort)'

# macOS mktemp ignores TMPDIR without a template, and the sandbox allows
# writes only there.
WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/git.test.XXXXXX") || exit 1
readonly WORK_DIR
trap 'rm -rf -- "${WORK_DIR}"' EXIT
HOOK=$(install_hook "${CCC_ROOT}/opt-in/git/hooks/git.sh" \
  "${WORK_DIR}") || exit 1
readonly HOOK

# Fails unless the hook exits with the expected code for the command.
# Arguments: expected exit code, command.
assert_hook() {
  local json status=0
  json=$(jq -n --arg command "$2" \
    '{hook_event_name: "PreToolUse", tool_name: "Bash",
      tool_input: {command: $command}}') || {
    fail "jq failed for $2"
    return
  }
  "${BASH}" -- "${HOOK}" <<<"${json}" >/dev/null 2>&1 || status=$?
  [[ "${status}" -eq "$1" ]] \
    || fail "exit ${status}, expected $1 for $2"
}

begin 'other commands pass'
assert_hook "${ALLOW}" 'ls -la'
assert_hook "${ALLOW}" 'echo git; npm test --no-verify'

begin 'ordinary git passes'
assert_hook "${ALLOW}" 'git status --short'
assert_hook "${ALLOW}" 'git commit -m "x"'
assert_hook "${ALLOW}" 'git commit -am "fix" --amend'
assert_hook "${ALLOW}" 'git commit -uno -m "x"'
assert_hook "${ALLOW}" 'git commit -c HEAD'
assert_hook "${ALLOW}" 'git -C repo log -n 5'
assert_hook "${ALLOW}" 'git revert -n HEAD'
assert_hook "${ALLOW}" 'git checkout main'
assert_hook "${ALLOW}" 'git checkout -b feature'
assert_hook "${ALLOW}" 'git stash'
assert_hook "${ALLOW}" 'git stash pop'
assert_hook "${ALLOW}" 'git branch -d feature'
assert_hook "${ALLOW}" 'git branch --list'
assert_hook "${ALLOW}" 'git merge --no-verify-signatures main'
assert_hook "${ALLOW}" 'git log -- --no-verify'
assert_hook "${ALLOW}" 'git -C -c status'
assert_hook "${ALLOW}" 'git --attr-source HEAD log -n 1'

begin 'option text in a message passes'
assert_hook "${ALLOW}" 'git commit -m "Never use --no-verify here"'
assert_hook "${ALLOW}" 'git commit -m "Drop git -c and commit -n"'
assert_hook "${ALLOW}" $'git commit -F - <<EOF\nskip --no-verify\nEOF'
assert_hook "${ALLOW}" 'git commit -m "GIT_CONFIG_COUNT=1 is risky"'

begin 'push passes, force-push blocked, a message about it passes'
assert_hook "${ALLOW}" 'git push'
assert_hook "${ALLOW}" 'git push -n'
assert_hook "${ALLOW}" 'git -C repo push origin main'
assert_hook "${ALLOW}" 'git pull'
assert_hook "${BLOCK}" 'git push --force'
assert_hook "${BLOCK}" 'git push -f origin main'
assert_hook "${BLOCK}" 'git push -uf origin main'
assert_hook "${BLOCK}" 'git push --force-with-lease'
assert_hook "${BLOCK}" 'git push --force-with-lease=main:abc123'
assert_hook "${BLOCK}" 'git push origin +main'
assert_hook "${BLOCK}" 'git -C repo push --force origin main'
assert_hook "${BLOCK}" 'git --git-dir=.git push -f'
assert_hook "${BLOCK}" 'rtk bypass git push --force'
assert_hook "${BLOCK}" 'rtk -v bypass git push -f'
assert_hook "${ALLOW}" "git -C repo commit -m 'Fix push --force handling'"
assert_hook "${ALLOW}" 'git commit -m push'

begin 'discarding work blocked'
assert_hook "${BLOCK}" 'git checkout .'
assert_hook "${BLOCK}" 'git checkout -- src/app.php'
assert_hook "${BLOCK}" 'git checkout HEAD -- .'
assert_hook "${BLOCK}" 'git checkout -f main'
assert_hook "${BLOCK}" 'git -C repo checkout --force main'
assert_hook "${BLOCK}" 'git stash drop'
assert_hook "${BLOCK}" 'git stash clear'
assert_hook "${BLOCK}" 'git branch -D feature'
assert_hook "${BLOCK}" 'git branch -dD feature'
assert_hook "${BLOCK}" 'git branch -d --force feature'
assert_hook "${BLOCK}" 'git branch -f main HEAD~1'

begin 'hooks skipped'
assert_hook "${BLOCK}" 'git commit --no-verify -m "x"'
assert_hook "${BLOCK}" 'git commit -m "x" --no-verify'
assert_hook "${BLOCK}" 'git commit --no-v -m "x"'
assert_hook "${BLOCK}" 'git push --no-verify'
assert_hook "${BLOCK}" 'git merge --no-verify main'
assert_hook "${BLOCK}" 'git commit -n -m "x"'
assert_hook "${BLOCK}" 'git commit -an -m "x"'
assert_hook "${BLOCK}" 'git am -n patch.mbox'
assert_hook "${BLOCK}" 'git -C repo --no-pager commit -n'
assert_hook "${BLOCK}" 'git --attr-source HEAD commit -n'
assert_hook "${BLOCK}" '/usr/bin/git commit --no-verify'
assert_hook "${BLOCK}" 'rtk git commit --no-verify -m "x"'
assert_hook "${BLOCK}" 'cd repo && git commit --no-verify'
assert_hook "${BLOCK}" "cd 'repo' && git commit --no-verify"
assert_hook "${BLOCK}" "echo \"\$(git commit --no-verify)\""

begin 'configuration for one command'
assert_hook "${BLOCK}" 'git -c core.hooksPath=/dev/null commit -m "x"'
assert_hook "${BLOCK}" 'git -ccore.pager=cat log'
assert_hook "${BLOCK}" 'git --no-pager -c core.fsmonitor=x status'
assert_hook "${BLOCK}" 'git -C . -c alias.x=!sh log'
assert_hook "${BLOCK}" 'git --config-env=core.pager=PAGER log'
assert_hook "${BLOCK}" 'git --config-env core.pager=PAGER log'

begin 'configuration through the environment'
assert_hook "${BLOCK}" 'GIT_CONFIG_COUNT=1 git log'
assert_hook "${BLOCK}" 'GIT_CONFIG_GLOBAL=/tmp/x git commit -m "x"'
assert_hook "${BLOCK}" 'export GIT_CONFIG_KEY_0=core.hooksPath'
assert_hook "${BLOCK}" 'env GIT_CONFIG_PARAMETERS=x git log'
assert_hook "${BLOCK}" 'declare -x GIT_CONFIG_SYSTEM=/tmp/x'

begin 'IFS expansion blocked'
assert_hook "${BLOCK}" "git\${IFS}commit\${IFS}--no-verify"

begin 'missing library fails'
rm -rf -- "${WORK_DIR}/hooks/lib" || exit 1
status=0
"${BASH}" -- "${HOOK}" <<<'{"tool_input": {"command": "ls"}}' \
  >/dev/null 2>&1 || status=$?
[[ "${status}" -eq 1 ]] || fail "exit ${status} without hooks/lib, expected 1"

finish
