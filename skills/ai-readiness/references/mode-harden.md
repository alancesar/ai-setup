# Mode 2 — Harden / Bootstrap

Read when the user asks to make a repository AI-ready, refactor `AGENTS.md`/`CLAUDE.md`, add permission walls, enforce boundaries, set up a harness, or prepare a repo for long-running or unattended sessions.

## How to work

1. **Look first.** Run the audit ([mode-audit.md](./mode-audit.md)) and check `git status --short`. Do not mix your changes with uncommitted user work: ask whether to commit or set it aside first.
2. **Ask** what you cannot find, one question at a time, each with your best guess: what cannot be undone here, risky paths, who reviews, whether a merge or comment can deploy, which model family the repo uses (**Claude** or **Gemini / Antigravity**) when installing pinned subagents, and the first task and its "done".
3. **Fix on a new branch, riskiest gap first.** For each change, say in two sentences what it protects against, show the diff, and commit once approved. Prefer a small setup the user understands over a complete one.
4. **Add deny rules last**, in one edit: they take effect immediately and block your own edits to the protected files.
5. **Prove it** (see Verification below).
6. **Hand off** what an agent should not do itself: pushing, GitHub settings (branch protection, environments), user settings ([../resources/user-settings-snippet.md](../resources/user-settings-snippet.md)), and cloud environment values, as snippets or steps.

If something blocks you, say what and stop. Working around a block hides it from the person who can fix it.

## Step 1 — Harness basics: map, contract, memory

- Keep root `AGENTS.md` under **120 lines / 8 KB**; past that it risks truncation and dilutes attention. Use [../resources/agents-md-template.md](../resources/agents-md-template.md): only what the code does not show (exact commands, hidden dependencies, constraints, authoritative sources), each rule with its reason, no folder tours, no emphasis in capitals.
- Point `CLAUDE.md` to `@AGENTS.md`, so there is one source of truth.
- Move encyclopedic conventions and feature specs verbatim into focused docs under `docs/`, each starting with a one-line "what / when to read". No domain knowledge is lost, and the agent loads it only when needed.
- Create `docs/decisions.md` from [../resources/decisions-template.md](../resources/decisions-template.md) so sessions do not relitigate accepted choices.
- Add `PROGRESS.md` to `.gitignore` for multi-session scratch memory.

## Step 2 — Loop: sensors and rules written twice

- Provide **one** check command, ideally `scripts/check.sh` ([../resources/check-sh-template.md](../resources/check-sh-template.md)), used by developers, agents, the Stop hook, and CI. It covers lint + typecheck + unit and acceptance tests + build, prints `ERROR:` lines and a summary, and has a `--fast` mode.
- If `AGENTS.md` sets a commit-size budget, add the sensor that enforces it ([../resources/commit-size-template.md](../resources/commit-size-template.md)) to `scripts/check.sh` and CI.
- Enable race detection and strict type checks where the stack supports them (per-stack table in [checklist.md](./checklist.md)); fix flaky tests so the sensors are trusted.
- **Write every architectural rule twice:** a short sentence in `AGENTS.md` and a mechanical boundary check in the linter and CI (`depguard`, `eslint`/`dependency-cruiser`, `import-linter`).
- **Acceptance tests first** for the first real task, plus a `verify` skill ([../resources/verify-skill-template.md](../resources/verify-skill-template.md)).
- **Optional `PostToolUse` hook** for fast (`< 3s`) file-scoped feedback ([../resources/post-edit-hook-template.md](../resources/post-edit-hook-template.md)). Keep it scoped: a full suite on every edit fails noisily mid-refactor and adds latency. It never replaces the end-of-task check.

## Step 3 — Walls, layout, pruning

- Permission walls in `.claude/settings.json` from [../resources/claude-settings-template.json](../resources/claude-settings-template.json); read [../resources/claude-settings-notes.md](../resources/claude-settings-notes.md) first for which rule goes where, path syntax, and the limits of text matching.
  - `deny`: secret files, irreversible git/gh commands, publish/deploy, `rm -rf`, and edits to the files that decide "pass".
  - `ask`: migrations, dependency manifests, volume resets, direct DB CLIs.
  - Remove broad `allow` rules (`Bash(*)`, interpreters, `npm run *`, `git push *`): in auto mode they skip the classifier.
- Canonical layout: `.agents/{skills,agents,hooks}` with relative symlinks (`../../.agents/...`) in `.claude/{skills,agents,hooks}`.
- Cross-check installed skills against the dependency manifests and prune the unused ones (update any skill lockfile).
- Record every guardrail, the limitation it works around, and how to test removing it in `docs/agent-harness.md` ([../resources/harness-registry-template.md](../resources/harness-registry-template.md)).

## Step 4 — Graph: right-sized gates and an independent judge

- An **undo-price gate** table in `AGENTS.md`: one-click undo → green check; cleanup undo → green check + separate-context review; no undo → human approval. The author does not choose the tier: risky paths go in CODEOWNERS.
- A read-only reviewer ([../resources/reviewer-agent-template.md](../resources/reviewer-agent-template.md), `model: inherit`, `effort: high`, no `Edit`/`Write`) for cleanup-undo diffs, with a short `REVIEW.md` ([../resources/review-md-template.md](../resources/review-md-template.md)). The author's context grades its own work leniently, and a weaker model than the implementer misses what the implementer got wrong.
- Opt-in, only when earned (name the failure each one fixes):
  - `explorer` ([../resources/explorer-agent-template.md](../resources/explorer-agent-template.md), fast tier: `model: haiku` on Claude or `model: flash` on Gemini) when search output floods the main context. Summaries are not evidence: cleanup-undo sign-off still needs the diff and check output.
  - `designer` ([../resources/designer-agent-template.md](../resources/designer-agent-template.md), `model: inherit`) for UI repos designed in Paper; record `Paper file: <name> (<URL or fileId>)` in `AGENTS.md`, because the URL or `fileId` spares the agent a workspace search on every run.
  - `editor` ([../resources/editor-agent-template.md](../resources/editor-agent-template.md), `model: inherit`, explicit invocation) for repos with substantial doc comments or Markdown docs.
- **Model family selection for subagents.** Ask the user whether the repository runs on **Claude** or **Gemini (Antigravity)** before copying any subagent with a pinned tier into `.agents/agents/`. Keep `reviewer`, `designer`, and `editor` on `model: inherit` so they match the parent session; set `model:` on pinned subagents (such as `explorer`, or any repo-specific override) from this mapping. `effort:` is a Claude Code field (a subagent on another model than the session does not get the session's level): remove that line from agents copied for Gemini.

| Tier | Claude | Gemini (Antigravity) | Typical use |
|---|---|---|---|
| Fast / low-cost | `haiku` | `flash` | `explorer` (broad search, context isolation) |
| Balanced | `sonnet` | `pro` | General pinned subagents |
| Deep reasoning | `opus` | `pro` | High-stakes reasoning overrides |
| Frontier | `fable` | `pro` | Frontier overrides |
| Match parent | `inherit` | `inherit` | `reviewer`, `designer`, `editor` |

Antigravity agent files accept only `inherit`, `flash`, or `pro` in `model:`; picker names such as Gemini Helium or Neon are not valid there.

- Keep a single loop plus `reviewer` as the default. A multi-agent graph built before one loop works multiplies its failures.

## Step 5 — Long-running and unattended sessions

Apply when the user runs sessions for hours, in the cloud, or in parallel. Each point replaces something the human used to do in the loop.

| # | Point | Have it when |
|---|---|---|
| 1 | Instructions | `AGENTS.md` holds only what the code doesn't show plus the check command; hard rules are also a deny rule, hook, or CI check |
| 2 | Auto mode | No broad allow rules; trusted repos and hosts in `autoMode.environment` (user settings, keep `"$defaults"`) |
| 3 | Deny rules | A `Read` deny for every ignored secret file; `Bash` denies for commands that discard work, merge, publish, deploy, or delete data; home-folder keys in user settings |
| 4 | Sandbox | User settings: `enabled` + `failIfUnavailable`, no unsandboxed escape, `credentials.envVars` deny for every shell token, test runner not excluded |
| 5 | Cloud environment | Limited network (only needed domains), setup script under 5 minutes, test values as env vars, real keys only as least-scope secrets |
| 6 | Checks | Reviewed acceptance tests for the first task, a `verify` skill, a fast `scripts/check.sh` that works from a fresh Ubuntu clone |
| 7 | Stop hook | `on-stop.sh` with `exit 2` + stderr and a retry cap ([../resources/stop-hook-template.md](../resources/stop-hook-template.md)); hook, settings, `check.sh`, and acceptance tests are edit-denied |
| 8 | CI | `check.sh` on every PR plus slow checks; CODEOWNERS for what decides "pass" and risky paths; branch rules that apply to admins ([../resources/ci-codeowners-template.md](../resources/ci-codeowners-template.md)) |
| 9 | Review | A fresh-context reviewer on every PR plus `REVIEW.md` (failure meaning, file:line evidence, five nits at most) |
| 10 | Parallel work | Each brief states "done" and what is off limits: subagents do not see the conversation, and while Claude Code applies the repo's deny rules and hooks to them, other clients may not. CI catches the rest |

Run unattended or looping agents only in a sandbox, container, or cloud session; the tight perimeter is what justifies fewer approvals. Keep a human on merges, deploys, and production infrastructure.

## Verification

Before reporting completion:

1. Re-run `audit.sh` and confirm `AGENTS.md` size, zero broken symlinks, valid JSON/YAML, and resolving doc links.
2. **Show the red:** violate every new mechanical check once with a temporary probe, confirm it fails, revert, confirm green.
3. **Prove the Stop hook** in a fresh clone in a temporary folder with fake secrets: once as-is with `CLAUDE_CODE_REMOTE=true` (expect exit 0) and once with a deliberately broken test (expect exit 2 and the failure on stderr).
4. Run the repo's check command and report its exact output.
5. Start a new session from the repo root and confirm the rules appear in `/permissions` and the hook in `/hooks`.
6. List what you could not check and the steps left to the human (`/permissions`, `/auto-mode-setup`, `/doctor prompt-audit`, GitHub settings, cloud environment).
