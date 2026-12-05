---
paths:
  - "**/.claude/**"
  - "**/AGENTS.md"
  - "**/CLAUDE.local.md"
  - "**/CLAUDE.md"
  - "**/SKILL.md"
  - "**/agents/*.md"
  - "**/rules/**/*.md"
---

# Instructions

When creating or revising instructions for AI agents:

- Use these forms of language:
  - imperative language for instructions (`Use`, `Check`, `Prefer`, `Do not`);
  - neutral declarative language for facts, definitions and context.
- Avoid first- and second-person phrasing, such as `I`, `you`, `you should` or `make sure to`, unless identity, ownership or preference is semantically important.
- Keep procedures explicit, ordered and actionable.
- Keep the result concise and natural rather than mechanically converting every sentence into an imperative.
- Write instructions concrete enough to verify, such as the exact command to run.
- Name a project command by how it is invoked (`composer test`) and leave its definition to the project configuration, such as `composer.json`.
- State the target behaviour rather than only the unwanted one, because naming a behaviour makes it more likely.
- Keep a prohibition only as a hard guardrail, such as a security, data-loss, remote-operation or tool limit, and pair it with the positive target where one exists.
- Write the `description` of a skill or agent so that it can be chosen from the listing:
  - start with a verb that names its task;
  - give one trigger per use case;
  - name each trigger once, without synonyms.
- Add no emphasis such as `IMPORTANT` or capitals.
- Enforce a rule that guards a secret or an irreversible operation with a hook or a permission rule as well as an instruction.
- When the settings file is write-protected, show the hook or permission rule for the user to add.
- Put an instruction that applies to one project only in that project's `CLAUDE.md` or `.claude/rules/`, not in `~/.claude`.
- Before adding a rule, check that no existing rule covers it and that Claude would act differently without it.

When revising existing instructions:

- Preserve all requirements, constraints, exceptions, paths, commands, terminology and technical meaning.
- Introduce no new rules, assumptions, abstractions or behaviour.
- Do not weaken requirements or remove meaningful distinctions.
- Preserve the existing Markdown structure unless changing it clearly improves procedural clarity.
