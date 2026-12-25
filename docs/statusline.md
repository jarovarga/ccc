# Status line

The status line under the prompt, set by `statusLine` in `settings.json`. It shows the fields on one line, separated by `·` except for the compactions and the cost, which follow the context after a space, and leaves out a field that Claude Code does not provide:

```text
Opus 5.6 · ◐ medium · ◔ 24% ×1 $1.23 · ◑ 5h 52% 1h05m · ○ 7d 9% Fri 12:40
```

## Fields

| Field | Shows |
| --- | --- |
| Model | The model name, followed by `fast` in fast mode. |
| Effort | The reasoning effort with its glyph. |
| Context | The usage of the auto-compact window, `0%` while Claude Code reports none, such as after `/compact` until the next response. |
| Compactions | `×` with the number of compactions in the session, after the context usage, dimmed; left out before the first one. |
| Cost | The session cost in US dollars, dimmed. |
| 5-hour limit | The usage of the session rate limit and the time until it resets, dimmed. Subscribers only. |
| 7-day limit | The usage of the weekly rate limit and the weekday and local time when it resets, dimmed. Subscribers only. |

## Effort

| Glyph | Level |
| --- | --- |
| `○` | `low` |
| `◐` | `medium` |
| `●` | `high` |
| `◉` | `xhigh` |
| `◈` | `max` |

## Usage

Each percentage is rounded and has a circle in front of it that fills by quarters and changes colour with the level:

| Glyph | Usage |
| --- | --- |
| `○` | Below 13% |
| `◔` | 13 to 37% |
| `◑` | 38 to 62% |
| `◕` | 63 to 87% |
| `●` | 88% and more |

| Colour | Context | Rate limits |
| --- | --- | --- |
| Green | Below 60% | Below 70% |
| Yellow | 60 to 79% | 70 to 89% |
| Red | 80% and more | 90% and more |

The context turns red sooner, because Claude Code compacts before the auto-compact window is full.

> [!tip]
> Set `NO_COLOR` to any value to show the status line without colours.

## Compactions

A compaction resets the context usage, so the usage can stay low while the session keeps growing. The `PostCompact` hook `hooks/compact.sh` counts the compactions in a file named after the session in `ccc-compact` under `TMPDIR`, so the count is temporary and the system may clear it.
