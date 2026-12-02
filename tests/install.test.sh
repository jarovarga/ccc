#!/usr/bin/env bash
# Checks install.sh with the repository as a local source, so that no network
# is used: what it copies, how it builds settings.json, what it keeps and what
# it removes on a later run.
set -o nounset
set -o pipefail

# shellcheck source=lib/check.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/check.sh" || exit 1

readonly INSTALLER="${CCC_ROOT}/install.sh"

# macOS mktemp ignores TMPDIR without a template, and the sandbox allows
# writes only there.
WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/install.test.XXXXXX") || exit 1
readonly WORK_DIR
trap 'rm -rf -- "${WORK_DIR}"' EXIT
readonly TARGET="${WORK_DIR}/claude"
readonly SETTINGS="${TARGET}/settings.json"

# Runs the installer on the test target. Arguments: the topics.
install() {
  CLAUDE_CONFIG_DIR="${TARGET}" CCC_SOURCE="${CCC_ROOT}" \
    "${BASH}" -- "${INSTALLER}" "$@" >/dev/null 2>&1
}

# Fails unless the file exists in the target. Argument: the relative path.
assert_installed() {
  [[ -f "${TARGET}/$1" ]] || fail "$1 not installed"
}

# Fails if the file exists in the target. Argument: the relative path.
assert_absent() {
  [[ ! -e "${TARGET}/$1" ]] || fail "$1 still installed"
}

begin 'first run installs the core and the named topics'
install git github || fail "install git github failed"
assert_installed CLAUDE.md
assert_installed hooks/read.sh
assert_installed hooks/lib/shell.sh
assert_installed hooks/git.sh
assert_installed hooks/github.sh
assert_installed rules/security.md
assert_installed rules/git.md
assert_installed rules/local/codex.md
assert_installed agents/Explore.md
assert_installed skills/session/SKILL.md
assert_absent hooks/protected.sh
[[ -x "${TARGET}/hooks/read.sh" ]] || fail "hooks/read.sh not executable"

begin 'settings combine the core and the topics'
assert_jq "${SETTINGS}" '[.hooks.PreToolUse[].hooks[].command] | sort == [
  "~/.claude/hooks/git.sh", "~/.claude/hooks/github.sh",
  "~/.claude/hooks/read.sh"]'
assert_jq "${SETTINGS}" '.permissions.deny | index("Bash(sudo *)") != null'
assert_jq "${SETTINGS}" '.permissions.deny | index("Bash(git push*)") != null'
assert_jq "${SETTINGS}" '.sandbox.excludedCommands == ["gh *"]'
assert_jq "${SETTINGS}" '.sandbox.enabled == true'

begin 'personal settings and local rules kept'
printf '{"model": "opus", "permissions": {"allow": ["Bash(make *)"]}}\n' \
  >"${TARGET}/ccc.local.json" || exit 1
printf 'mine\n' >"${TARGET}/rules/local/mine.md" || exit 1
printf 'edited\n' >"${TARGET}/rules/local/codex.md" || exit 1
install || fail "install without topics failed"
assert_jq "${SETTINGS}" '.model == "opus"'
assert_jq "${SETTINGS}" '.permissions.allow | index("Bash(make *)") != null'
assert_jq "${SETTINGS}" \
  '.permissions.allow | index("Edit(./.sandbox/**)") != null'
assert_installed rules/local/mine.md
[[ "$(<"${TARGET}/rules/local/codex.md")" == edited ]] \
  || fail "rules/local/codex.md overwritten"
[[ -f "${SETTINGS}.bak" ]] || fail "settings.json.bak missing"

begin 'remembered topics reused'
assert_installed hooks/github.sh
[[ "$(<"${TARGET}/ccc.conf")" == $'git\ngithub' ]] \
  || fail "ccc.conf does not list git and github"

begin 'removed files and topics cleaned up'
printf 'old\n' >"${TARGET}/hooks/old.sh" || exit 1
printf 'hooks/old.sh\n' >>"${TARGET}/ccc.manifest" || exit 1
install git || fail "install git failed"
assert_absent hooks/old.sh
assert_absent hooks/github.sh
assert_absent rules/github.md
assert_installed hooks/git.sh
assert_jq "${SETTINGS}" '(.sandbox.excludedCommands // []) == []'

begin 'unknown topic rejected'
if install ../etc; then
  fail "a path as a topic was accepted"
fi
if install nosuchtopic; then
  fail "an unknown topic was accepted"
fi

finish
