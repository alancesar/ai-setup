---
name: ai-readiness
description: >-
  Audits, bootstraps, hardens, or runs model-upgrade decay checks on any
  repository for AI agent readiness across the three layers of reliable agent
  systems: Harness (root map, bounded contracts, durable memory, permission
  walls, curated skills), Loop (deterministic sensors, failing-test-first,
  honest exits, Stop hook), and Graph (right-sized undo-price gates and
  independent read-only reviewers). Use when the user asks to assess AI
  readiness, apply harness engineering, slim a bloated AGENTS.md/CLAUDE.md,
  add deny rules, a sandbox, a Stop hook or CI for agents, prepare a repo for
  long-running or cloud sessions, consolidate .agents/.claude symlinks, prune
  unused skills, diagnose why an agent keeps failing, or run a decay check
  after a model upgrade.
---

# AI Readiness — Harness, Loop & Graph

Turn a repository into an environment where AI coding agents finish the job and prove it, instead of claiming "should pass" on broken work. The core idea: what a human used to do in the loop (steering, approving, saying no, checking) now has to be done by the model, the harness, or the environment.

Three nested layers, fixed top-down (fix the first "no" before moving on):

1. **Harness (the space)** — *Can the agent do the work?* Root map, bounded contract, narrow tools and skills, memory outside chat, permission walls.
2. **Loop (the time)** — *Did the agent prove the work?* One check command, failing test first, a Stop hook, honest exits (success, stall twice, attempt budget).
3. **Graph (the route)** — *Who checks it, and what happens next?* Undo-price gates and separate-context read-only reviewers, only where earned.

Reply in the user's conversation language; write repo docs and templates in English unless the repository uses another convention.

## Pick a mode, then read its file

| Mode | When the user asks to… | Read |
|---|---|---|
| **1 — Audit & Score** (read-only) | evaluate, score, or inspect a repo's AI readiness | [references/mode-audit.md](./references/mode-audit.md) |
| **2 — Harden / Bootstrap** | make a repo AI-ready, slim `AGENTS.md`, add walls, a Stop hook, CI, or set up for long-running / cloud sessions | [references/mode-harden.md](./references/mode-harden.md) |
| **3 — Triage & Decay Check** | find why an agent keeps failing, or prune rules/skills/hooks after a model upgrade | [references/mode-decay.md](./references/mode-decay.md) |

All modes use [references/checklist.md](./references/checklist.md) as the rubric and `scripts/audit.sh` as the first read-only scan:

```sh
sh ~/.agents/skills/ai-readiness/scripts/audit.sh <repo_root> [--json] [--gh]
```

The script only reads the repository, and its output is all the modes need. Its lines start with `OK:`, `WARN:`, or `ERROR:` and end with a summary line.

## Templates (`resources/`)

Read a template only when the mode's steps call for it.

| Need | Template |
|---|---|
| Root map | [agents-md-template.md](./resources/agents-md-template.md) |
| ADR log | [decisions-template.md](./resources/decisions-template.md) |
| Guardrail registry | [harness-registry-template.md](./resources/harness-registry-template.md) |
| Project deny/ask rules | [claude-settings-template.json](./resources/claude-settings-template.json) + [claude-settings-notes.md](./resources/claude-settings-notes.md) |
| Sandbox, home-folder denies, `autoMode` (for the human) | [user-settings-snippet.md](./resources/user-settings-snippet.md) |
| One check command | [check-sh-template.md](./resources/check-sh-template.md) |
| Commit-size sensor | [commit-size-template.md](./resources/commit-size-template.md) |
| Stop hook | [stop-hook-template.md](./resources/stop-hook-template.md) |
| Fast post-edit hook (opt-in) | [post-edit-hook-template.md](./resources/post-edit-hook-template.md) |
| Acceptance tests + `verify` skill | [verify-skill-template.md](./resources/verify-skill-template.md) |
| Reviewer guidance | [review-md-template.md](./resources/review-md-template.md) |
| CI, CODEOWNERS, branch protection | [ci-codeowners-template.md](./resources/ci-codeowners-template.md) |
| Subagents | [reviewer](./resources/reviewer-agent-template.md), [explorer](./resources/explorer-agent-template.md) (opt-in), [designer](./resources/designer-agent-template.md) (opt-in), [editor](./resources/editor-agent-template.md) (opt-in) |

## Principles that apply in every mode

- **Keep `AGENTS.md` a map.** Under 120 lines / 8 KB, only what the code does not show, each rule with its reason. A long file gets truncated and its bottom rules ignored; detail goes in linked docs.
- **Enforce hard rules mechanically.** A rule that must never break becomes a deny rule, hook, or CI check, with one plain sentence in `AGENTS.md`. Prose alone is skimmed past.
- **Add a layer only for a failure you can name**, and say how you will tell whether it helped. Unearned subagents and hooks cost context and attention on every run.
- **Proof over self-report.** A change is done when the check command passes and its output is shown; every new check is shown to fail once before it is trusted.
- **The author never grades its own cleanup-undo change**, and the reviewer never runs on a weaker model than the implementer.
- **Tests and checks are not edited to get to green.** They are how anyone else knows the change works; protect them with deny rules and CODEOWNERS.
- **Secrets stay closed.** Do not open `.env*` or credential files, even to inspect them; read settings by key and count.
- **Leave to the human** what an agent should not do for itself: merges, pushes to protected branches, GitHub settings, and user settings.
