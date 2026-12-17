# Harness Decay Check & Lesson-Filing Guide

Harnesses rot because every rule, hook, skill, and check was added to cover a
weakness in a past model or workflow. Models improve; assumptions do not update
themselves.

---

## 1. Filing Lessons in the Right Layer

Whenever an agent makes a mistake worth preventing permanently, **never** add
an ALL-CAPS warning to a prompt. Instead, classify the failure and file it as
infrastructure in the layer that owns it:

| Failure Observed | Permanent Fix | Owning Layer |
|---|---|---|
| Agent lacked visibility into logs, schema, or API behavior | Add a read-only inspection script/doc and link it in `AGENTS.md` map | **Harness (tools / map)** |
| Raw grep hits or large files bloated main context during exploration | Add read-only `.agents/agents/explorer.md` on a fast/cheap tier returning `<= 200`-word `file:line` summaries | **Harness / Graph (context)** |
| Agent repeated a dead end from an earlier session | Record it in `PROGRESS.md` (active task) or `decisions.md` (permanent ADR) | **Harness (memory)** |
| Agent edited migrations, `.env`, generated files, or added unapproved deps | Add `permissions.deny` or `permissions.ask` in `.claude/settings.json` | **Harness (walls)** |
| Agent violated package/layer boundaries | Add a `depguard` / `no-restricted-imports` / `import-linter` rule and prove it fails red → green | **Loop (sensor)** |
| Agent claimed "fixed" without reproducing the bug | Require failing-test-first + unified `check` command in CI | **Loop (sensor)** |
| Agent looped 5+ times on the same error | Enforce stall exit (same error twice → stop & escalate) and 3-attempt cap | **Loop (exits)** |
| Agent missed edge cases or weakened tests in shared/auth code | Gate Cleanup-undo changes with read-only `.agents/agents/reviewer.md` | **Graph (L2 judge)** |
| UI code drifted from Paper/Figma specs or bypassed design tokens | Add opt-in `.agents/agents/designer.md` + `Paper file: <name>` or `Figma file: <URL>` in `AGENTS.md` | **Graph (design gate)** |
| Doc comments or Markdown docs contradicted actual code behavior | Add opt-in explicit-invocation `.agents/agents/editor.md` (`@editor`) | **Graph (doc audit)** |
| Trivial doc fix and risky migration had the same review path | Apply Undo-Price Gate tiers (One-click / Cleanup / No undo) | **Graph (gates)** |

---

## 2. Running a Decay Check (On Major Model Upgrades)

Run this audit whenever switching to a new frontier model generation (or every
quarter on active repositories):

1. Open the repository's `agent-harness.md` guardrail registry (and list
   `.agents/skills/`, `.agents/agents/`, `.agents/hooks/`, `.claude/settings.json`,
   and linter rules).
2. For each rule, hook, skill, or subagent, ask:
   - *What concrete failure class was this added for?*
   - *Is this dependency/tool still used in the repository?* (Cross-check skills
     against `go.mod`, `package.json`, `pyproject.toml`, `Cargo.toml`.)
   - *Does a pinned model alias inside a subagent (e.g., `model: haiku` or
     `model: sonnet`) still beat `model: inherit` on cost/latency without
     hurting quality? (Keep `reviewer` on `model: inherit`.)*
   - *If a `PostToolUse` hook is enabled, is it still `< 3s` and file/package-scoped
     without causing false noise during multi-file refactors?*
3. For any questionable prose rule or advisory hook:
   - Temporarily remove or relax it on a scratch branch.
   - Run 2–3 representative tasks on the new model.
   - **Same or better results** → delete it (reduce context overhead).
   - **Worse results** → keep it and record the concrete reason in
     `agent-harness.md`.
4. **Never prune deterministic low-cost sensors** (`depguard`, `-race`,
   `tsc -b`, `permissions.deny` for `.env` / `rm -rf`, `permissions.ask` for
   migrations) — mechanical safety checks stay cheap and permanent regardless of
   model strength.
5. Also run a periodic codebase sweep with the new model:
   > *"Read this project's harness, docs, and configs and identify anything
   > broken, stale, inconsistent, or no longer needed. List findings with file
   > references for review before changing anything."*
