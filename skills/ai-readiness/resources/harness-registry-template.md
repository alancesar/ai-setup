# Agent Harness Registry & Maintenance

Why each automated guardrail in this repository exists, and how to prevent
harness rot when models change.

---

## Guardrail Registry

Every important rule is written twice: once as short guidance (`AGENTS.md` or a
linked doc) and once as a deterministic check or permission wall that cannot be
skimmed past.

| Guardrail | Layer | Where | Failure class prevented |
|---|---|---|---|
| `<Linter & formatter>` | Harness / Loop | `<config file>`, `<CI workflow>` | Style drift, unchecked errors, non-idiomatic code |
| `<Boundary check (e.g., depguard / eslint / import-linter)>` | Harness / Loop | `<config file>` | Upper/pure packages accidentally importing infrastructure layers |
| `<Unified check + race/typecheck>` | Loop | `<Makefile / package.json>`, `<CI workflow>` | Data races, type errors, partial self-reported verification |
| `.claude/settings.json` `permissions.deny` | Harness (Wall) | `.claude/settings.json` | Reading/overwriting `.env`, `rm -rf`, force-push, editing generated files |
| `.claude/settings.json` `permissions.ask` | Harness / Graph (No-undo gate) | `.claude/settings.json` | Unapproved edits to migrations or dependency manifests, volume resets, `git reset --hard` |
| `reviewer` subagent (`model: inherit`, no `Edit`/`Write`) | Graph (L2 Judge) | `.agents/agents/reviewer.md` (symlinked in `.claude/agents/`) | Same-context self-review blind spots, missed caller regressions, and test weakening on Cleanup-undo diffs |
| `explorer` subagent (`model: haiku`, read-only, opt-in) | Harness / Graph (Context isolation) | `.agents/agents/explorer.md` (symlinked in `.claude/agents/`) | Raw grep hits and long files polluting the main planning context or burning frontier tokens |
| `designer` subagent (`model: inherit`, read-only on repo files, opt-in) | Graph (Design gate) | `.agents/agents/designer.md` (symlinked in `.claude/agents/`), `Paper file:` / `Figma file:` in `AGENTS.md` | Visual drift from Paper/Figma, missing UI states, and loose colors/spacing bypassing design tokens |
| `editor` subagent (`model: inherit`, explicit `@editor` only, opt-in) | Graph (Doc audit) | `.agents/agents/editor.md` (symlinked in `.claude/agents/`) | Stale or inaccurate doc comments, inline comments, and Markdown docs drifting from implementation |
| `PostToolUse` scoped hook (`< 3s`, opt-in) | Loop (Early sensor) | `.agents/hooks/post-edit-check.sh` (symlinked in `.claude/hooks/`), `.claude/settings.json` | Slow feedback on local lint/unit regressions during edits (never replaces unified `check`) |
| `docs/decisions.md` + local `PROGRESS.md` | Harness (Memory) | `docs/decisions.md`, `.gitignore`, `AGENTS.md` | Re-litigating accepted ADRs or losing dead ends across sessions |

---

## Filing Lessons in the Right Layer

When an agent repeats the same class of mistake, fix the owning layer instead of
adding capitalized prompt warnings:

- **Couldn't see or safely run something** → fix the **harness** (tool, doc map,
  permission wall, or `PROGRESS.md`).
- **Claimed "done" without proof or spun on the same error** → fix the **loop**
  (failing test first, unified check, boundary linter, stall exit).
- **Self-graded a high-impact change** → fix the **graph** (independent
  read-only reviewer or undo-price gate).

---

## Decay Check (On Major Model Upgrades)

1. For each rule, hook, skill, or subagent above, ask which failure class it was
   added for and whether its dependency/tool is still used.
2. Temporarily disable questionable prose rules or hooks on a scratch branch and
   run representative tasks.
3. If quality is the same or better, delete it; if worse, keep it and update the
   rationale above. Keep cheap deterministic safety checks (`permissions.deny`,
   boundary linters, `-race`/typechecks) permanent.
