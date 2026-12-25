#!/usr/bin/env bash
# Checks the output of the status line command for sample input and counts of
# compactions.
set -o nounset
set -o pipefail

# shellcheck source=lib/check.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/check.sh" || exit 1

readonly STATUS_LINE="${CCC_ROOT}/hooks/statusline.sh"
readonly GREEN=$'\033[38;2;78;186;101m' YELLOW=$'\033[38;2;255;193;7m'
readonly RED=$'\033[38;2;255;107;128m' DIM=$'\033[2m' RESET=$'\033[0m'

# Fails unless the status line prints exactly the expected line for the JSON
# input; colours stay off unless the third argument is "colour".
assert_line() {
  local input=$1 expected=$2 mode=${3:-plain} actual status=0
  if [[ "${mode}" == colour ]]; then
    actual=$(env -u NO_COLOR "${BASH}" -- "${STATUS_LINE}" <<<"${input}") \
      || status=$?
  else
    actual=$(NO_COLOR=1 "${BASH}" -- "${STATUS_LINE}" <<<"${input}") \
      || status=$?
  fi
  if [[ "${status}" -ne 0 ]]; then
    fail "exit ${status} for ${input}"
    return
  fi
  [[ "${actual}" == "${expected}" ]] \
    || fail "got '${actual}', expected '${expected}' for ${input}"
}

# The countdown depends on the clock, so each reset lies 30 seconds inside a
# minute and a slow run cannot change the printed minutes.
now=$(date +%s) || exit 1

# The status line reads the compaction counts under TMPDIR, so the test gives
# it its own. macOS mktemp ignores TMPDIR without a template.
WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/statusline.test.XXXXXX") || exit 1
readonly WORK_DIR
trap 'rm -rf -- "${WORK_DIR}"' EXIT
export TMPDIR="${WORK_DIR}"
mkdir -p -- "${WORK_DIR}/ccc-compact" || exit 1
printf '2\n' >"${WORK_DIR}/ccc-compact/abc-1" || exit 1
printf '0\n' >"${WORK_DIR}/ccc-compact/zero-2" || exit 1
printf 'x\n' >"${WORK_DIR}/ccc-compact/bad-3" || exit 1
printf '5\n' >"${WORK_DIR}/escape" || exit 1
printf '09\n' >"${WORK_DIR}/ccc-compact/zeros-5" || exit 1
printf '3' >"${WORK_DIR}/ccc-compact/no-newline-6" || exit 1
printf '1\n' >"${WORK_DIR}/ccc-compact/one-7" || exit 1
printf '10\n' >"${WORK_DIR}/ccc-compact/ten-8" || exit 1

begin 'empty input prints nothing'
assert_line '{}' ''

begin 'session start without usage'
assert_line '{"model": {"display_name": "Opus 5.5"},
  "effort": {"level": "high"}, "cost": {"total_cost_usd": 0},
  "context_window": {"used_percentage": null}}' \
  "Opus 5.5 · ● high · ○ 0% \$0.00"

begin 'context usage after /compact shows as 0%'
assert_line '{"session_id": "abc-1", "context_window": {"used_percentage": null}}' \
  '○ 0% ×2'
assert_line '{"context_window": {}}' '○ 0%'

begin 'all fields in order'
assert_line '{"model": {"display_name": "Opus 5.5"},
  "effort": {"level": "medium"}, "cost": {"total_cost_usd": 0.1},
  "context_window": {"used_percentage": 3},
  "rate_limits": {
    "five_hour": {"used_percentage": 17, "resets_at": '"$((now + 14430))"'},
    "seven_day": {"used_percentage": 83}}}' \
  "Opus 5.5 · ◐ medium · ○ 3% \$0.10 · ◔ 5h 17% 4h00m · ◕ 7d 83%"

begin 'fast mode'
assert_line '{"model": {"display_name": "Opus 5.5"}, "fast_mode": true}' \
  'Opus 5.5 fast'

begin 'effort glyphs'
for pair in 'low ○' 'medium ◐' 'high ●' 'xhigh ◉' 'max ◈'; do
  assert_line '{"effort": {"level": "'"${pair%% *}"'"}}' \
    "${pair#* } ${pair%% *}"
done
assert_line '{"effort": {"level": "other"}}' 'other'

begin 'circle filled by quarters'
for pair in '12 ○' '13 ◔' '37 ◔' '38 ◑' '62 ◑' '63 ◕' '87 ◕' '88 ●'; do
  assert_line '{"context_window": {"used_percentage": '"${pair%% *}"'}}' \
    "${pair#* } ${pair%% *}%"
done
assert_line '{"context_window": {"used_percentage": 12.6}}' '◔ 13%'

begin 'compactions follow the context usage'
assert_line '{"session_id": "abc-1", "context_window": {"used_percentage": 12},
  "cost": {"total_cost_usd": 0}}' "○ 12% ×2 \$0.00"
assert_line '{"session_id": "abc-1"}' '×2'
assert_line '{"session_id": "abc-1", "context_window": {"used_percentage": 101}}' \
  "${RED}●${RESET} 101% ${DIM}×2${RESET}" colour
assert_line '{"session_id": "zeros-5"}' '×9'
assert_line '{"session_id": "no-newline-6"}' '×3'

begin 'compactions dimmed whatever their number'
assert_line '{"session_id": "one-7"}' "${DIM}×1${RESET}" colour
assert_line '{"session_id": "ten-8"}' "${DIM}×10${RESET}" colour

begin 'no mark without a count'
for session in new-4 zero-2 bad-3 ../escape; do
  assert_line '{"session_id": "'"${session}"'",
    "context_window": {"used_percentage": 12}}' '○ 12%'
done

begin 'no mark from a linked count'
# TMPDIR is exported, so a value set for one call reaches the status line.
mkdir -p -- "${WORK_DIR}/elsewhere" "${WORK_DIR}/link-dir" \
  "${WORK_DIR}/link-file/ccc-compact" || exit 1
printf '7\n' >"${WORK_DIR}/elsewhere/abc-1" || exit 1
ln -s -- "${WORK_DIR}/elsewhere" "${WORK_DIR}/link-dir/ccc-compact" || exit 1
ln -s -- "${WORK_DIR}/elsewhere/abc-1" \
  "${WORK_DIR}/link-file/ccc-compact/abc-1" || exit 1
TMPDIR="${WORK_DIR}/link-dir" assert_line '{"session_id": "abc-1"}' ''
TMPDIR="${WORK_DIR}/link-file" assert_line '{"session_id": "abc-1"}' ''

begin 'countdown to the 5-hour reset'
assert_line '{"rate_limits": {"five_hour": {"used_percentage": 17,
  "resets_at": '"$((now + 2730))"'}}}' '◔ 5h 17% 45m'
assert_line '{"rate_limits": {"five_hour": {"used_percentage": 17,
  "resets_at": '"$((now - 60))"'}}}' '◔ 5h 17%'

begin 'local weekday and time of the 7-day reset'
# 1 January 2100 at 12:40 UTC, a Friday, so the reset stays in the future.
TZ=UTC assert_line '{"rate_limits": {"seven_day": {"used_percentage": 9,
  "resets_at": 4102490400}}}' '○ 7d 9% Fri 12:40'
TZ=XXX-12 assert_line '{"rate_limits": {"seven_day": {"used_percentage": 9,
  "resets_at": 4102490400}}}' '○ 7d 9% Sat 00:40'
assert_line '{"rate_limits": {"seven_day": {"used_percentage": 9,
  "resets_at": '"$((now - 60))"'}}}' '○ 7d 9%'

begin 'resets dimmed'
assert_line '{"rate_limits": {"five_hour": {"used_percentage": 17,
  "resets_at": '"$((now + 2730))"'}}}' \
  "${GREEN}◔${RESET} 5h 17% ${DIM}45m${RESET}" colour
TZ=UTC assert_line '{"rate_limits": {"seven_day": {"used_percentage": 9,
  "resets_at": 4102490400}}}' \
  "${GREEN}○${RESET} 7d 9% ${DIM}Fri 12:40${RESET}" colour

begin 'cost in cents'
assert_line '{"cost": {"total_cost_usd": 1.234}}' "\$1.23"
assert_line '{"cost": {"total_cost_usd": 12.5}}' "\$12.50"

begin 'colours by level'
assert_line '{"context_window": {"used_percentage": 59}}' \
  "${GREEN}◑${RESET} 59%" colour
assert_line '{"context_window": {"used_percentage": 60}}' \
  "${YELLOW}◑${RESET} 60%" colour
assert_line '{"context_window": {"used_percentage": 80}}' \
  "${RED}◕${RESET} 80%" colour
assert_line '{"rate_limits": {"seven_day": {"used_percentage": 69}}}' \
  "${GREEN}◕${RESET} 7d 69%" colour
assert_line '{"rate_limits": {"seven_day": {"used_percentage": 70}}}' \
  "${YELLOW}◕${RESET} 7d 70%" colour
assert_line '{"rate_limits": {"five_hour": {"used_percentage": 90}}}' \
  "${RED}●${RESET} 5h 90%" colour
assert_line '{"effort": {"level": "xhigh"}, "cost": {"total_cost_usd": 0}}' \
  "◉ xhigh · ${DIM}\$0.00${RESET}" colour

finish
