#!/usr/bin/env bash
# PostCompact hook. Counts the compactions of each session, so that the status
# line can show the count after the context usage, which a compaction resets.
#
# The count lives in a file named after the session in ccc-compact under
# TMPDIR, so it is temporary and the system may clear it. Nothing is written
# for input without a valid session ID. A failure only loses the count;
# PostCompact cannot block.
set -o nounset
set -o pipefail

readonly STATE_DIR="${TMPDIR:-/tmp}/ccc-compact"
# A session ID names a file, so it must not hold a path separator or a dot.
readonly SESSION_RE='^[A-Za-z0-9-]+$'

# Stops with a reason that Claude Code shows in its hook error notice.
fail() {
  printf 'compact: %s\n' "$*" >&2
  exit 1
}

session=$(jq -r '.session_id? | strings') || fail 'invalid JSON input'
[[ "${session}" =~ ${SESSION_RE} ]] || exit 0

mkdir -m 700 -- "${STATE_DIR}" 2>/dev/null || [[ -d "${STATE_DIR}" ]] \
  || fail "cannot create ${STATE_DIR}"
# In a shared /tmp another user could have created the directory or a link.
[[ ! -L "${STATE_DIR}" && -O "${STATE_DIR}" ]] \
  || fail "${STATE_DIR} is a link or not owned by the user"

file="${STATE_DIR}/${session}"
count=0
[[ -f "${file}" ]] && IFS= read -r count <"${file}"
[[ "${count}" =~ ^[0-9]+$ ]] || count=0

# Written to a temporary file and renamed, so that the status line never reads
# a half-written count; the trap removes it if the hook stops in between.
tmp=$(mktemp "${STATE_DIR}/.${session}.XXXXXX") \
  || fail "cannot create a temporary file in ${STATE_DIR}"
trap 'rm -f -- "${tmp}"' EXIT
printf '%s\n' "$((10#${count} + 1))" >"${tmp}" \
  || fail "cannot write ${tmp}"
mv -f -- "${tmp}" "${file}" || fail "cannot replace ${file}"
