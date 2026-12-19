---
name: ai-readiness
description: >-
  Audits, bootstraps, hardens, or runs model-upgrade decay checks on any
  repository for AI agent readiness across the three layers of reliable agent
  systems: Harness (root map, bounded contracts, durable memory, permission
  walls, curated skills), Loop (deterministic sensors, failing-test-first,
  honest exits), and Graph (right-sized undo-price gates and independent
  read-only reviewers). Use when the user asks to assess AI readiness, apply
  harness engineering, slim a bloated AGENTS.md/CLAUDE.md, consolidate
  .agents/.claude symlinks, prune unused skills, diagnose why an agent keeps
  failing, or run a decay check after a model upgrade.
---

# AI Readiness — Harness, Loop & Graph Engineering

Turn any repository into an execution environment where AI coding agents
reliably finish the job instead of claiming "should pass" on broken work.

Core mental model — three nested layers, fixed top-down (fix the first "no"):

1. **Harness (the space)** — *Can the agent do the work?* Root map, bounded
   contract, narrow tools/skills, durable memory, mechanical permission walls.
2. **Loop (the time)** — *Did the agent prove the work?* Objective sensors
   (lint, typecheck, tests, race detector, build), failing-test-first, honest
   exits (success, stall-twice, attempt budget).
3. **Graph (the route)** — *What happens next, and who checks it?* Undo-price
   gates and separate-context read-only reviewers — only where earned.

Reply to the user in the user's conversation language; author repo docs and
templates in English unless the repository uses another convention.

---

## Mode Selection

Pick the mode that matches the user's request:

- **Mode 1 — Audit & Score (read-only)**: user asks to evaluate, score, or
  inspect a repository's AI readiness. Make **zero** edits.
- **Mode 2 — Harden / Bootstrap**: user asks to make a repository AI-ready,
  refactor `AGENTS.md`, add permission walls, enforce architectural boundaries,
  or set up a harness. Follow the 4-Step Rollout below.
- **Mode 3 — Triage & Decay Check**: user asks why an agent keeps failing or
  wants to prune obsolete rules/skills/hooks after a model upgrade.

---

## Mode 1: Audit & Score (Read-Only)

1. Run the deterministic scanner first (no edits):
   ```sh
   sh ~/.agents/skills/ai-readiness/scripts/audit.sh <repo_root>
   ```
2. Read [references/checklist.md](./references/checklist.md) and inspect the
   files flagged by `audit.sh` (`AGENTS.md`, `CLAUDE.md`, `.claude/settings.json`,
   linter configs, `Makefile`/`package.json`, CI workflows, installed skills vs.
   dependency manifests).
3. Produce a concise **AI Readiness Scorecard**:
   - Status per layer (**Harness**, **Loop**, **Graph**): `PASS` / `PARTIAL` / `MISSING`.
   - Concrete evidence (exact file paths, line/byte counts, unused skills found,
     prose-only rules lacking mechanical checks, flaky/missing sensors).
   - Prioritized action list ordered strictly **Harness → Loop → Graph**.

---

## Mode 2: Harden / Bootstrap (4-Step Rollout)

Before editing, check `git status --short` and never entangle pre-existing
uncommitted user work. Confirm key choices (target branch/PR, skills to prune,
protected paths) with the user when making broad changes.

### Step 1 — Harness Basics: Map, Contract & Durable Memory
- Keep root `AGENTS.md` under **120 lines / 8 KB** (if larger, it risks
  truncation and dilutes attention). Use [resources/agents-md-template.md](./resources/agents-md-template.md).
- Point `CLAUDE.md` to `@AGENTS.md` (single source of truth; never duplicate).
- Move encyclopedic conventions and feature specs verbatim into focused topic
  docs under `docs/` (or `<app>/docs/`) — zero domain knowledge lost.
- Create a durable ADR log (`decisions.md`) using
  [resources/decisions-template.md](./resources/decisions-template.md) so future
  sessions do not relitigate accepted choices.
- Add `PROGRESS.md` to `.gitignore` for local multi-session scratch memory.

### Step 2 — Loop: Deterministic Sensors & Dual-Encoded Rules
- Provide **one** fast unified verification command (`make check`, `npm run check`,
  `just check`) covering lint + typecheck + unit tests + build, plus a full
  command when integration tests need services.
- Enable race detection / strict type checks where the stack supports them
  (see per-stack table in [references/checklist.md](./references/checklist.md));
  fix flaky or racy tests so sensors are trustworthy.
- **Write every architectural rule twice**: keep short prose in `AGENTS.md` and
  enforce import/layer boundaries mechanically in the repo linter (`depguard`,
  `eslint`/`dependency-cruiser`, `import-linter`, etc.) and CI.
- **Show the red**: deliberately violate every new mechanical check once with a
  temporary probe to prove it catches the failure, then revert the probe and
  verify green.
- **Fast scoped `PostToolUse` hook (optional)**: for repos with fast unit tests
  or linters (`< 3s`), wire a file/package-scoped hook via `.agents/hooks/`
  (symlinked in `.claude/hooks/`) using
  [resources/post-edit-hook-template.md](./resources/post-edit-hook-template.md).
  Silent on pass, concise tail on fail — **never** run a slow full test suite
  on every `Edit`/`Write`, and never treat it as a replacement for the unified
  end-of-task check.

### Step 3 — Harness Hardening: Walls, Canonical Layout & Pruning
- Add dual-encoded permission walls in `.claude/settings.json` using
  [resources/claude-settings-template.json](./resources/claude-settings-template.json):
  - `permissions.deny`: secrets (`.env*`), irreversible git/gh commands (`reset --hard`, `checkout --`, `clean`, `stash drop`, `restore`, `gh pr merge`), publish/deploy, recursive deletion (`rm -rf`),
    force-push (`git push --force` / `-f`), hand-editing generated specs.
  - `permissions.ask`: database migrations/patches, dependency manifests
    (`go.mod`, `package.json`, `pyproject.toml`, `Cargo.toml`), volume resets,
    direct DB CLI (`psql`).
- Consolidate repo customizations canonically under `.agents/{skills,agents,hooks}`
  and create relative symlinks (`../../.agents/...`) in `.claude/{skills,agents,hooks}`.
- Cross-check installed repo skills against actual dependency manifests and
  prune unused framework/library skills (and update any skill lockfile).
- Record every active guardrail and its rationale in `agent-harness.md` using
  [resources/harness-registry-template.md](./resources/harness-registry-template.md).
- For long-running, unattended, or cloud sessions, also use:
  [resources/claude-settings-notes.md](./resources/claude-settings-notes.md) (which rule goes where, path syntax, text-matching limits),
  [resources/user-settings-snippet.md](./resources/user-settings-snippet.md) (sandbox, home-folder denies, `autoMode`; handed to the human),
  [resources/check-sh-template.md](./resources/check-sh-template.md),
  [resources/stop-hook-template.md](./resources/stop-hook-template.md),
  [resources/verify-skill-template.md](./resources/verify-skill-template.md) (acceptance tests first),
  [resources/review-md-template.md](./resources/review-md-template.md), and
  [resources/ci-codeowners-template.md](./resources/ci-codeowners-template.md).

### Step 4 — Graph: Right-Sized Gates & Independent Judge
- Add an **Undo-Price Gate** table in `AGENTS.md`:
  - *One-click undo* (docs, tests, isolated fixes) → ship on green unified check.
  - *Cleanup undo* (shared helpers, auth, API contracts, UI) → green checks +
    separate-context read-only review.
  - *No undo* (migrations, destructive deletes, prod deploys, force push) →
    explicit human approval.
- Add a read-only adversarial reviewer subagent (`.agents/agents/reviewer.md`,
  `model: inherit`, no `Edit`/`Write`, symlinked in `.claude/agents/reviewer.md`)
  using [resources/reviewer-agent-template.md](./resources/reviewer-agent-template.md)
  (includes caller/impact verification on modified shared symbols).
- **Scale-up / Context Isolation (opt-in when earned)**: keep **single loop +
  `reviewer`** as the default. On large codebases where raw grep hits or large
  file reads bloat the main context or waste frontier tokens, add a read-only
  `explorer` subagent (`.agents/agents/explorer.md`, symlinked in
  `.claude/agents/explorer.md`) using
  [resources/explorer-agent-template.md](./resources/explorer-agent-template.md):
  - **Model tiering rule**: pin a fast/cheap tier (e.g., `model: haiku`) for
    read-only exploration returning `<= 200`-word summaries with `file:line`
    citations; keep `model: inherit` on the L2 `reviewer` so review never runs
    on a weaker model than the implementer.
  - Only delegate mechanical batch edits if earned, and **never** sign off on
    *Cleanup-undo* diffs from summaries alone without sensor evidence and
    actual diff review.
- **Opt-in specialized subagents (only when earned)**: do not install these by
  default; add them only when the repository actually needs the gate:
  - **`designer`** (`.agents/agents/designer.md`, `model: inherit`, read-only on
    repo files, symlinked in `.claude/agents/designer.md`) using
    [resources/designer-agent-template.md](./resources/designer-agent-template.md)
    — for UI repositories designed in Paper. Gates visual changes before and
    after implementation; record `Paper file: <name>` in root `AGENTS.md` so it
    resolves the right Paper project automatically.
  - **`editor`** (`.agents/agents/editor.md`, `model: inherit`, explicit
    invocation only, symlinked in `.claude/agents/editor.md`) using
    [resources/editor-agent-template.md](./resources/editor-agent-template.md)
    — for repositories with substantial doc comments or Markdown docs. Audits
    every factual claim against the implementation and edits only comments and
    prose, never executable code.

---

## Mode 3: Triage & Model-Upgrade Decay Check

Load [references/decay-check.md](./references/decay-check.md):
- For recurring failures: map symptom → owning layer (Harness / Loop / Graph)
  and add a tool, sensor, wall, or gate — never pad prompts with ALL CAPS.
- On model upgrades: test removing older guardrails/skills/hooks on a scratch
  branch; delete what no longer improves quality and document why keepers stay.

---

## Verification Protocol

Before reporting completion in Mode 2:
1. Re-run `sh ~/.agents/skills/ai-readiness/scripts/audit.sh <repo_root>` and
   confirm `AGENTS.md` size (< 120 lines / < 8 KB), 0 broken symlinks, valid
   JSON/YAML configs, and all doc links resolving.
2. Prove every newly added linter/boundary check fails on a temporary violation
   and passes cleanly once reverted.
3. Run the repo's unified check command and report exact command evidence.

## Hard Don'ts

- Never turn `AGENTS.md` into a manual; split detail into linked docs.
- Never build a multi-node agent graph before a single harness + loop earns it.
- Never let the implementing context grade its own Cleanup-undo diff, and never
  downgrade the L2 `reviewer` below the implementer's reasoning tier or sign off
  on Cleanup-undo changes from summaries alone.
- Never run a slow full test suite inside a `PostToolUse` hook on every
  `Edit`/`Write` (mid-refactor edits will fail noisily and burn latency).
- Never delete or weaken existing tests to make sensors pass.
- Never leave unused library skills bloating repo context.
