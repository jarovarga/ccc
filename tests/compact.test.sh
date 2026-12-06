#!/usr/bin/env bash
# Checks that the PostCompact hook counts the compactions of each session.
set -o nounset
set -o pipefail

# shellcheck source=lib/check.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/check.sh" || exit 1

# macOS mktemp ignores TMPDIR without a template, and the sandbox allows
# writes only there.
WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/compact.test.XXXXXX") || exit 1
readonly WORK_DIR
trap 'rm -rf -- "${WORK_DIR}"' EXIT
HOOK=$(install_hook "${CCC_ROOT}/hooks/compact.sh" "${WORK_DIR}") || exit 1
readonly HOOK
readonly STATE_DIR="${WORK_DIR}/tmp/ccc-compact"
mkdir -p -- "${WORK_DIR}/tmp" || exit 1

# Runs the hook with the JSON input and TMPDIR in the work directory; prints
# nothing and returns the hook's exit code.
run_hook() {
  TMPDIR="${WORK_DIR}/tmp" "${BASH}" -- "${HOOK}" <<<"$1" >/dev/null 2>&1
}

# Fails unless the count of the session is the expected one.
# Arguments: the session ID, the expected count.
assert_count() {
  local actual
  if ! IFS= read -r actual <"${STATE_DIR}/$1"; then
    fail "no count for $1"
    return
  fi
  [[ "${actual}" == "$2" ]] || fail "count ${actual}, expected $2 for $1"
}

begin 'each compaction adds one per session'
run_hook '{"session_id": "abc-1", "trigger": "auto"}' || fail 'exit for abc-1'
assert_count abc-1 1
run_hook '{"session_id": "abc-1", "trigger": "manual"}' || fail 'exit for abc-1'
assert_count abc-1 2
run_hook '{"session_id": "def-2", "trigger": "auto"}' || fail 'exit for def-2'
assert_count def-2 1
assert_count abc-1 2

begin 'a damaged count starts again'
printf 'x\n' >"${STATE_DIR}/ghi-3" || exit 1
run_hook '{"session_id": "ghi-3"}' || fail 'exit for ghi-3'
assert_count ghi-3 1

begin 'a count with leading zeros is decimal'
printf '09\n' >"${STATE_DIR}/jkl-4" || exit 1
run_hook '{"session_id": "jkl-4"}' || fail 'exit for jkl-4'
assert_count jkl-4 10

begin 'input without a valid session ID writes nothing'
for input in '{}' '{"session_id": 1}' '{"session_id": "../escape"}' \
  '{"session_id": ""}' '[]'; do
  run_hook "${input}" || fail "exit for ${input}"
done
[[ ! -e "${WORK_DIR}/tmp/escape" ]] || fail 'wrote outside the state directory'
[[ "$(find "${STATE_DIR}" -type f | wc -l | tr -d ' ')" == 4 ]] \
  || fail 'wrote a file for invalid input or left a temporary file'

begin 'a linked state directory is not followed'
rm -rf -- "${WORK_DIR}/tmp" || exit 1
mkdir -p -- "${WORK_DIR}/tmp" "${WORK_DIR}/elsewhere" || exit 1
ln -s -- "${WORK_DIR}/elsewhere" "${STATE_DIR}" || exit 1
run_hook '{"session_id": "abc-1"}' && fail 'exit 0 for a linked directory'
[[ ! -e "${WORK_DIR}/elsewhere/abc-1" ]] || fail 'wrote through the link'
error=$(TMPDIR="${WORK_DIR}/tmp" "${BASH}" -- "${HOOK}" \
  <<<'{"session_id": "abc-1"}' 2>&1 >/dev/null)
[[ "${error}" == 'compact: '*' is a link or not owned by the user' ]] \
  || fail "no reason on stderr: ${error}"

finish
