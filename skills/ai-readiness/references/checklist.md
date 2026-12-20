# AI Readiness Checklist — Harness, Loop & Graph

Use this rubric in **Mode 1 (Audit & Score)** and **Mode 2 (Harden)**. Always
evaluate and fix top-down: **Harness → Loop → Graph**.

---

## 1. Harness Layer (The Space — *Can the agent do the work?*)

| # | Criterion | Pass | Partial | Fail |
|---|---|---|---|---|
| H1 | **Bounded contract** | `AGENTS.md` requires stating `goal`, `constraints`, `non_goals`, and `done_when` before non-trivial edits, plus explicit forbidden actions. | Mentions goals/constraints but omits `non_goals` or forbidden actions. | No task contract guidance. |
| H2 | **Root map, not manual** | `AGENTS.md` <= 120 lines / 8 KB pointing to focused topic docs; `CLAUDE.md` delegates via `@AGENTS.md`. | 121–150 lines or minor duplication across `AGENTS.md`/`CLAUDE.md`. | > 150 lines / 10 KB (truncation risk) or missing root map. |
| H3 | **Narrow tools & curated skills** | Repo skills live canonically in `.agents/skills/` (symlinked to `.claude/skills/`) and match actual project dependencies; 0 broken symlinks. | Minor unused skills or non-symlink duplicates in `.claude/`. | Junk drawer of unused framework/library skills (>25% unused) or broken symlinks. |
| H4 | **Memory outside chat** | Durable ADR log (`decisions.md`) records accepted architectural choices; `PROGRESS.md` is gitignored for multi-session scratch state. | Only one of ADR log or `PROGRESS.md` convention exists. | Decisions live only in chat history. |
| H5 | **Walls, not wishes (dual-encoding)** | High-blast-radius rules are dual-encoded: prose in `AGENTS.md` + mechanical `permissions.deny` (`.env`, `rm -rf`, force push, generated specs) and `permissions.ask` (migrations, dependency manifests, volume resets) in `.claude/settings.json`. | Only advisory hooks or partial deny/ask rules. | Dangerous actions are only discouraged in prose. |
| H6 | **Guardrail registry & traces** | `agent-harness.md` documents why every active guardrail exists and how to run a decay check; CI/command outputs provide readable failure trails. | Guardrails exist without documented rationale. | Undocumented ad-hoc rules accumulating rot. |

## 2. Loop Layer (The Time — *Did the agent prove the work?*)

| # | Criterion | Pass | Partial | Fail |
|---|---|---|---|---|
| L1 | **Unified deterministic check** | One command (`make check`, `npm run check`, `just check`) runs lint + typecheck + unit tests + build. Optional fast file/package-scoped `PostToolUse` hook (`< 3s`) may give early feedback without replacing the unified check. | Commands exist separately; easy for an agent to run only a subset, or slow full suite wired into `PostToolUse`. | No repeatable local check command. |
| L2 | **Failing test first** | Workflow explicitly requires writing/running a failing test ("show the red") before fixing bugs or changing behavior. | Mentioned loosely without verification evidence rule. | Agent writes code first and self-reports "should pass". |
| L3 | **Write every architectural rule twice** | Package/layer import boundaries are enforced mechanically in the linter & CI (not prose-only), and verified red → green. | Style linters exist, but architectural boundaries are prose-only. | No automated linting in CI. |
| L4 | **Honest exits (success, stall, budget)** | Explicit stop rules: `EXPECTED vs SAW` feedback, stall exit (same error twice → stop & escalate), hard attempt cap (e.g., 3). | Attempt cap exists without stall detection. | "Keep trying" loops with no stall or budget exit. |
| L5 | **Reliable, race/type-checked sensors** | Tests run with race detector (`go test -race`) / strict typecheck (`tsc -b`, `mypy`/`pyright`, `cargo check`) locally and in CI; no chronic flakes. | Tests exist but lack race/type checks or have known flakes. | Missing tests or broken/untrusted test suite. |
| L6 | **Anti-reward-hacking** | Explicit rule + independent review check forbidding deleting/weakening existing tests to reach green. | Mentioned only informally. | Nothing detects weakened/deleted assertions. |

## 3. Graph Layer (The Route — *What happens next, and who checks it?*)

| # | Criterion | Pass | Partial | Fail |
|---|---|---|---|---|
| G1 | **Single loop first** | Keeps orchestration lean; adds subagents/nodes only where failure modes genuinely split (e.g., `explorer` on a fast tier when search bloats main context; no premature multi-agent tree). | Some unnecessary ceremony, still manageable. | Complex multi-agent graph built before a single loop works. |
| G2 | **Undo-price gates** | Explicit 3-tier gate table in `AGENTS.md`: *One-click undo* (green check), *Cleanup undo* (green + independent review), *No undo* (human approval). | Informal review habits without undo-cost tiers. | Same gate for typos and DB migrations, or no human gate on irreversible actions. |
| G3 | **Independent L2 reviewer** | Read-only reviewer subagent (`.agents/agents/reviewer.md`, `model: inherit`, no `Edit`/`Write`, symlinked in `.claude/agents/`) verifies diff, callers, and test integrity in a separate context for Cleanup-undo diffs. | Reviewer exists but has write tools, is downgraded below the implementer's model tier, or runs in the same thread. | Implementer always grades its own work. |
| G4 | **Canonical `.agents/` layout** | Subagents and hooks live canonically under `.agents/{agents,hooks}` and are symlinked into `.claude/{agents,hooks}`. | Files live only in `.claude/`. | Duplicated divergent copies across tool folders. |
| G5 | **Independent parallel checks** | CI and local checks run independent test/lint suites in parallel where possible; join requires ALL checks green. | Checks run serially even when independent. | No CI gate on PRs. |
| G6 | **Side effects after pauses** | Irreversible/external actions (PR creation, deploy, DB patches, deletes) occur only after human approval or idempotency checks. | Most side effects gated, minor gaps. | Automation triggers unapproved destructive or duplicate side effects. |

---

## Symptom → Layer Triage Matrix

Find the **first** matching symptom from top to bottom; fix that layer before
touching layers below it:

| Symptom | Broken Layer | Concrete Fix |
|---|---|---|
| You copy-paste logs/errors between terminal and chat | **Harness (tools)** | Expose a read-only command or script the agent can run directly |
| Agent ignores rules buried near the bottom of `AGENTS.md` | **Harness (map)** | Slim `AGENTS.md` to <= 120 lines; split details into linked `docs/*.md` |
| Main context fills up with raw grep hits / 2,000-line files or burns frontier tokens on search | **Harness / Graph (context isolation)** | Add read-only `explorer` subagent (fast/cheap tier: `model: haiku` on Claude or `model: flash` on Gemini, `Read`/`Grep`/`Glob`, `<= 200`-word `file:line` summary) |
| Agent keeps suggesting libraries this repo doesn't use | **Harness (skills)** | Prune unused skills; add `decisions.md` + `ask` wall on dependency manifests |
| Agent retries dead approaches across sessions | **Harness (memory)** | Track `goal / tried / known / next / never` in gitignored `PROGRESS.md` |
| Agent edited migrations, `.env`, or generated files | **Harness (walls)** | Add `permissions.deny` / `permissions.ask` in `.claude/settings.json` |
| `PostToolUse` hook stalls edits or fails noisily mid-refactor | **Loop (hook scope)** | Scope hook to edited file/package (`< 3s`, silent on pass) or move slow suites to end-of-task `make check` |
| Agent says "Fixed! Should pass now" and it's still broken | **Loop (sensor)** | Add unified `check` command; require failing-test-first + command evidence |
| Agent burns tokens repeating the same failing edit | **Loop (exits)** | Require `EXPECTED vs SAW` feedback + stall exit (same error twice → stop) |
| Agent passes tests by weakening/deleting a test | **Loop / Graph** | Dual-encode forbidden test deletion + read-only `.agents/agents/reviewer.md` |
| Agent self-approves subtle bugs in shared/auth code | **Graph (L2 judge)** | Run independent read-only reviewer in a fresh context on Cleanup-undo diffs |
| UI implementation drifts from Paper designs or invents loose tokens/styles | **Graph (design gate, opt-in)** | Add read-only-on-code `.agents/agents/designer.md` (`model: inherit`) and declare `Paper file: <name> (<URL or fileId>)` in `AGENTS.md` |
| Code comments or Markdown docs go stale or contradict implementation | **Graph (doc audit, opt-in)** | Add explicit-invocation `.agents/agents/editor.md` (`@editor`) to audit claims against code and fix prose in place |
| The same class of mistake recurs every week | **All three** | File the lesson in the owning layer (`references/mode-decay.md`), not prompt prose |

---

## Per-Stack Sensor & Boundary Reference

| Stack | Unified Check Pattern | Linter & Formatter | Architectural Boundary Tool | Concurrency / Type Sensor | Dependency Manifest (`ask` wall) |
|---|---|---|---|---|---|
| **Go** | `make check` (`lint` + `test` + `build`) | `golangci-lint` + custom `go/analysis` if needed | `depguard` in `.golangci.yml` (use `list-mode: strict` / `lax` + `"!$test"` for integration-test packages) | `go test -race -short ./...` (and `go test -race ./...` in CI) | `go.mod` / `backend/go.mod` |
| **TypeScript / JS** | `npm run check` (`lint` + `typecheck` + `test` + `build`) | `oxlint` or `eslint` + `prettier` / `biome` | `eslint` `no-restricted-imports` / `eslint-plugin-boundaries` or `dependency-cruiser` | `tsc --noEmit` / `tsc -b` + `vitest run` / `jest` | `package.json` |
| **Python** | `make check` or `uv run` (`ruff` + `mypy`/`pyright` + `pytest`) | `ruff check` + `ruff format --check` | `import-linter` or `tach` | `mypy --strict` / `pyright` + `pytest` | `pyproject.toml` / `requirements*.txt` |
| **Rust** | `cargo check` + `clippy` + `test` (via `Makefile`/`justfile`) | `cargo fmt --check` + `cargo clippy -- -D warnings` | Workspace crate boundaries + `cargo-deny` | Rust compiler + `cargo test` (`cargo nextest`) | `Cargo.toml` |
