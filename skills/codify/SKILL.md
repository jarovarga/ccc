---
name: codify
description: Turn an instruction of the user into a rule in `~/.claude/rules/local/codex.md` (`/codify <instruction>`).
argument-hint: "<instruction>"
disable-model-invocation: true
---

# Codify

Instruction: $ARGUMENTS

If the instruction is empty, ask the user for it and stop.

1. Use `~/.claude/rules/local/codex.md` as the target; it loads in every session.
   If the instruction applies to one project or one type of file only, say where it belongs instead and stop.
2. Read `codex.md` and compare the instruction with it and with the loaded rules:
   - if a rule already covers it, quote that rule with its path and stop;
   - if a rule contradicts it, show both and propose a replacement instead of an addition.
3. Read `~/.claude/rules/instructions.md` and write the rule as it prescribes: one list item, or a section with a heading when several items belong together.
4. If `codex.md` would exceed 2 KB with the rule, say so and propose which rules to move into a file with `paths` or to remove.
5. Show the exact text to add to `codex.md`.
6. Write it with the Edit tool; the user approves the write in the permission prompt. Change no other file.
7. If the write is refused, report the error and give no workaround.
