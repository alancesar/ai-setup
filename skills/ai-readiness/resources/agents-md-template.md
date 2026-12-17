# <Project Name>

<One-sentence overview: language/stack, primary purpose, and main apps/services.>

## Working Contract & Verification Loop

- **Contract first.** Before non-trivial edits, state `goal`, `constraints`,
  `non_goals` (what must not be touched), and `done_when`.
- **Forbidden actions.** Never delete or weaken existing tests to make checks
  pass, never run `rm -rf`, and never add dependencies without explicit approval
  (dual-encoded in `.claude/settings.json`).
- **Map, not manual.** Open only the docs in the **Documentation Map** below
  needed for the current task.
- **Memory outside chat.** For long or multi-session tasks, record decisions,
  dead ends, and next steps in local `PROGRESS.md` (gitignored).
- **Failing test first.** For bug fixes and behavior changes, write/run a test
  that fails on current code ("show the red") before fixing it.
- **Evidence, not self-report.** Never claim "done" or "should pass" without
  command output. Run `<unified check command, e.g., make check>` (and
  `<full integration check command>` when touching DB/migrations/integration).
- **Three honest exits.** Report `EXPECTED` vs `SAW` on failures:
  1. **Success** — every `done_when` item has passing command evidence.
  2. **Stall** — same failure twice: stop editing, summarize contract, tried
     dead ends, and observed output, and escalate.
  3. **Budget** — hard cap of 3 repair attempts before escalating.

## Undo-Price Gates

| Undo cost | Examples | Gate |
|---|---|---|
| **One-click undo** | Docs, unit tests, isolated bug fixes | Ship on green `<check command>` |
| **Cleanup undo** | Shared helpers, auth, API contracts, UI changes | Green checks + independent review (`reviewer` in a separate context) |
| **No undo** | DB migrations, destructive deletes, prod deploys, force push | Explicit human approval before executing (enforced via `.claude/settings.json`) |

## Repository Map

| Path | Holds |
|---|---|
| `<src / backend / pkg>` | <core domain / application modules> |
| `<web / frontend>` | <UI app, if applicable> |
| `<migrations / db>` | <schema & migrations> |
| `<docs/>` | <project documentation> |

## Documentation Map

- **Code conventions & patterns** → `docs/conventions.md`
- **Accepted architectural decisions (ADRs — read before structural changes)** → `docs/decisions.md`
- **Domain features & business rules** → `docs/domain-features.md`
- **Agent harness guardrails & decay check** → `docs/agent-harness.md`

## Always-On Invariants

- **Linters win over prose.** Automated lint, boundary checks, type checks, and
  tests are the source of truth. If a doc contradicts them, the checks are right.
- **Agents & hooks layout.** Skills, subagents, and hooks live canonically under
  `.agents/{skills,agents,hooks}` and are symlinked into `.claude/`.
- **Independent reviewer.** `@reviewer` (`.agents/agents/reviewer.md`, read-only)
  reviews Cleanup-undo diffs against contracts, edge cases, test integrity, and
  `docs/decisions.md`.
- **Optional subagents (keep only what is installed).** `@explorer` for fast
  read-only search (`<= 200`-word summaries); `@designer` for Paper/Figma UI
  gates (`Paper file: <name>` or `Figma file: <URL>`); `@editor` (explicit
  invocation only) for auditing comments and Markdown against code.
- **Commits & PRs.** Conventional commits (`feat:`, `fix:`, `refactor:`, `docs:`)
  explaining *why* in the body; keep commits narrow.
