#!/usr/bin/env bash
# Status line command. Claude Code writes a JSON object to stdin and shows the
# output under the prompt. Nothing it prints reaches the model, so it costs no
# tokens and cannot invalidate the prompt cache.
#
# Shows on one line the model, the reasoning effort with the glyphs that
# Claude Code shows when the effort changes, the usage of the auto-compact
# window (0% while Claude Code reports none), and the 5-hour (session) and
# 7-day (week) rate limits (subscribers only) with the time until the 5-hour
# reset and the local weekday and time of the 7-day reset, both dimmed. After
# the context usage come, dimmed and without a separator, × with the number of
# compactions in the session, counted by compact.sh, and the session cost.
#
# A field that the input lacks is left out.
set -euo pipefail

# Colours only when NO_COLOR is unset. Green, yellow and red are the success,
# warning and error colours of the dark Claude Code theme, in 24-bit colour.
if [[ -z "${NO_COLOR:-}" ]]; then
  colours=(
    --arg green $'\033[38;2;78;186;101m' --arg yellow $'\033[38;2;255;193;7m'
    --arg red $'\033[38;2;255;107;128m' --arg dim $'\033[2m'
    --arg reset $'\033[0m'
  )
else
  colours=(
    --arg green '' --arg yellow '' --arg red '' --arg dim '' --arg reset ''
  )
fi

input=$(cat)

# The compactions of the session that compact.sh counted, shown after the
# context usage, which a compaction resets. The session ID names the file, so
# it must not hold a path separator or a dot.
# Like compact.sh, it trusts no link and no directory of another user.
compactions=''
count_dir="${TMPDIR:-/tmp}/ccc-compact"
session=$(jq -r '.session_id? | strings' <<<"${input}") || session=''
if [[ "${session}" =~ ^[A-Za-z0-9-]+$ && ! -L "${count_dir}" \
  && -O "${count_dir}" ]]; then
  count_file="${count_dir}/${session}"
  if [[ -f "${count_file}" && ! -L "${count_file}" ]]; then
    IFS= read -r compactions <"${count_file}" || true
  fi
fi
if [[ "${compactions}" =~ ^[0-9]+$ ]]; then
  compactions=$((10#${compactions}))
else
  compactions=''
fi

# The C locale keeps the weekday of the 7-day reset in English.
LC_ALL=C jq -r "${colours[@]}" --arg compactions "${compactions}" '
  def paint($colour): $colour + . + $reset;
  def pad: tostring | if length < 2 then "0" + . else . end;
  # Fill of the circle by quarters; the number always follows it.
  def circle:
    if . < 13 then "○" elif . < 38 then "◔" elif . < 63 then "◑"
    elif . < 88 then "◕" else "●" end;
  def level($warning; $error):
    if . >= $error then $red elif . >= $warning then $yellow else $green end;
  # A percentage as a circle coloured by its level, the label and the number.
  # The rate limits warn at 70% and 90%; the context sooner, at 60% and 80%,
  # because Claude Code compacts before the auto-compact window is full.
  def gauge($label; $warning; $error):
    round | level($warning; $error) as $colour
    | (circle | paint($colour)) + " " + $label + "\(.)%";
  def gauge($label): gauge($label; 70; 90);
  def minutes:
    (. / 60 | floor) as $m
    | if $m >= 60 then "\($m / 60 | floor)h\($m % 60 | pad)m"
      else "\($m)m" end;
  def usd: (. * 100 | round) as $c | "$\($c / 100 | floor).\($c % 100 | pad)";
  def effort:
    {"low": "○", "medium": "◐", "high": "●", "xhigh": "◉", "max": "◈"}[.]
      as $glyph
    | (if $glyph then $glyph + " " else "" end) + .;

  (.fast_mode == true) as $fast
  | [
      (.model.display_name? | strings
        | . + (if $fast then " fast" else "" end)),
      (.effort.level? | strings | effort),
      # The usage is null at the start and after /compact until the next
      # response; the field still shows, as 0%.
      ([(.context_window? | objects
          | (.used_percentage | numbers) // 0 | gauge(""; 60; 80)),
        ($compactions | select(. != "" and . != "0")
          | "×" + . | paint($dim)),
        (.cost.total_cost_usd? | numbers | usd | paint($dim))]
        | select(length > 0) | join(" ")),
      (.rate_limits.five_hour? | objects
        | (.used_percentage? | numbers | gauge("5h "))
          + ((.resets_at? | numbers | . - now | select(. > 0)
              | " " + (minutes | paint($dim))) // "")),
      (.rate_limits.seven_day? | objects
        | (.used_percentage? | numbers | gauge("7d "))
          + ((.resets_at? | numbers | select(. > now)
              | " " + (strflocaltime("%a %H:%M") | paint($dim))) // ""))
    ]
  | select(length > 0) | join(" · ")
' <<<"${input}"
