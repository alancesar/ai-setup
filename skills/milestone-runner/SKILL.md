---
name: milestone-runner
description: >-
  Executes a batch of GitHub issues sequentially — selected by milestone
  (URL/number/title), label (e.g. bug, enhancement), explicit issue numbers
  (#2, #3, #5), or issue range (#2..#5) — using a fresh implementer subagent
  per issue, an independent read-only reviewer gate before opening each PR,
  durable local memory in PROGRESS.md, and mandatory human merge checkpoints
  between items. Use when the user asks to work through a milestone, attack a
  milestone ("atacar um milestone"), run a set of labeled/numbered/ranged
  issues one PR at a time, or orchestrate sequential subagent-driven PRs with
  review and merge confirmation between steps.
---

# Milestone Runner — Sequential Subagent & Gated-PR Execution

Execute a batch of GitHub issues from start to finish with clean per-issue
subagent context, independent read-only review before publishing PRs, and an
explicit human merge checkpoint after every item.

Reply to the user in the user's conversation language; write PR bodies,
commits, and repository docs in the repository's language (default English).

---

## Supported Input Modes

Resolve the target batch via [scripts/fetch-issues.sh](./scripts/fetch-issues.sh):

| Mode | Example selector | Ordering rule |
|---|---|---|
| **Milestone** | `https://github.com/<owner>/<repo>/milestone/<n>` or `--milestone <n\|title>` | Topological order by `Blocked by` / `Blocks`; tie-break by issue number ascending |
| **Label(s)** | `--label bug` or `--label bug --label backend` | Open issues matching all labels; topological order; tie-break by number ascending |
| **Explicit list** | `--issues "#2,#3,#5"` or `--issues 2,3,5` | Preserve user-specified order unless `Blocked by` / `Blocks` requires reordering (flag in Phase 0) |
| **Range / mixed** | `--issues "#2..#5"` or `--issues "2..5,8,10..12"` | Expand inclusive range; automatically skip PRs and missing numbers (report them); topological / ascending order |

---

## Core Invariants

1. **One fresh implementer per issue**: Spawn a new subagent for each issue so
   context never leaks across items. Reuse an issue's existing implementer only
   to address reviewer findings or user feedback on that same issue's PR.
2. **Strictly sequential across merges**: Never start item `N+1` until the user
   confirms item `N`'s PR was merged and the local base branch is fast-forwarded
   to `origin/<base>`.
3. **Local commit before review**: On non-trivial / code changes, instruct the
   implementer to commit locally and **not push or open a PR** until the
   independent read-only reviewer returns `PASS`. (Pure docs / one-click-undo
   items may skip straight to push + PR after green checks.)
4. **Separate-context read-only review**: The reviewer has no Edit/Write tools
   and audits `git diff <base>...HEAD` against the task contract. If the repo
   defines `.agents/agents/reviewer.md`, follow it verbatim; otherwise use the
   default checklist in [references/subagent-contracts.md](./references/subagent-contracts.md).
5. **Memory outside chat**: Track approved decisions, branches, PR links, and
   statuses in local `PROGRESS.md` (confirm it is gitignored — never commit it).
6. **Hard boundaries**: Never auto-merge, never force-push, never delete or
   weaken existing tests, and never add dependencies (`go.mod`, `package.json`,
   etc.) without explicit user approval.

---

## Workflow Overview

```mermaid
flowchart TD
    P0["Phase 0: Intake & Upfront Alignment"]
    P1A["Sync base branch & create feature branch"]
    P1B["Spawn fresh Implementer subagent (local commit)"]
    P1C{"Needs independent review gate?"}
    P1D["Spawn read-only Reviewer subagent"]
    P1E["Push branch, open PR & WAIT for user"]
    P1F{"User response"}
    P1G["Pull merge, delete branch & kill finished subagents"]
    P2["Phase 2: Closeout & Walkthrough"]

    P0 --> P1A --> P1B --> P1C
    P1C -->|"No (docs/trivial)"| P1E
    P1C -->|"Yes (code/refactor/API/UI)"| P1D
    P1D -->|"CHANGES_REQUESTED (max 3)"| P1B
    P1D -->|"PASS"| P1E
    P1E --> P1F
    P1F -->|"Changes requested on PR"| P1B
    P1F -->|"Merged"| P1G
    P1G -->|"More issues"| P1A
    P1G -->|"Batch complete"| P2
```

---

## Phase 0 — Pre-Flight Intake & Alignment

Do zero code edits during Phase 0.

1. **Fetch target issues and repo state**:
   - Run `~/.agents/skills/milestone-runner/scripts/fetch-issues.sh <args>` to
     collect milestone metadata (if applicable), every selected issue (state,
     labels, body, `Blocked by` / `Blocks` links), skipped PRs/missing numbers,
     and current open PRs.
   - Run `git status --short && git branch --show-current` to detect any dirty
     working tree on the base branch.
   - Read the repo's root rules (`AGENTS.md` / `CLAUDE.md`), ADR log (if any),
     and verification targets (`Makefile`, `package.json`, linter configs).
2. **Build the execution queue**:
   - Skip issues already `CLOSED` (note them in the intake summary).
   - Sort open issues topologically; flag dependency cycles or reordering.
   - Classify each issue's **undo tier** and required verification command
     (fast unit/lint vs. full integration suite; UI design gate if visual).
   - Flag any high-blast-radius or speculative item for a **Go/No-Go
     checkpoint** (and potential multi-PR slicing) after its prerequisites land.
3. **Align all upfront decisions in ONE batch** before starting item #1:
   - Dirty local working tree (discard vs. commit first).
   - Any new dependency additions or optional scope branches inside issue bodies.
   - Package/naming choices or Go/No-Go checkpoints.
4. **Initialize state** once approved:
   - Create/update local gitignored `PROGRESS.md` using
     [references/progress-and-pr-templates.md](./references/progress-and-pr-templates.md).
   - Publish a live checklist (`update_steps` if available).

---

## Phase 1 — Per-Item Execution Loop

Repeat strictly one item at a time:

### 1. Sync Base & Create Branch
```bash
git checkout <base> && git pull --ff-only origin <base>
git checkout -b <type>/<short-slug>
```
Delete the previous item's merged local branch (`git branch -d <prev-branch>`)
and mark the current item `in_progress` in `PROGRESS.md`.

### 2. Dispatch Implementer Subagent
Use the Implementer Brief template in
[references/subagent-contracts.md](./references/subagent-contracts.md) with:
- Explicit contract (`goal`, `constraints`, `non_goals`, `done_when`).
- Full issue body + relevant approved upfront decisions.
- Repo-specific guardrails (linters, architecture rules, ADRs, exact
  verification command).
- For refactors/splits: require before/after test-function counts proving zero
  tests were dropped or weakened.
- Explicit instruction: **commit locally on the feature branch; do NOT push or
  create the PR yet** (unless the item skips the review gate).

**Quota / Crash Recovery**: If a subagent stops mid-task (rate limit, timeout,
crash), inspect `git status --short` and `git diff --stat` before retrying.
Never discard valid partial work — kill the failed subagent and spawn a
**Continuation Implementer** using the Continuation Brief in
[references/subagent-contracts.md](./references/subagent-contracts.md).

### 3. Independent Read-Only Review Gate
For every code, API, shared-helper, observability, or refactor item:
- Spawn a read-only Reviewer subagent (`research` or read-only agent) with the
  Reviewer Brief in
  [references/subagent-contracts.md](./references/subagent-contracts.md).
- If **`CHANGES_REQUESTED`**: send all blocking/important findings back to the
  **same** Implementer subagent, have it fix, re-run verification, update the
  local commit, and re-verify with the **same** Reviewer subagent.
- **Repair cap**: maximum **3** review-fix rounds. If the same failure repeats
  twice (stall) or the cap is hit, stop and escalate honestly (`EXPECTED` vs
  `SAW`).

### 4. Publish PR & Wait for User Confirmation
Once checks are green and Reviewer returns `PASS`:
1. Push to primary remote (`git push -u origin <branch>`) and create the PR via
   `gh pr create` using the PR template in
   [references/progress-and-pr-templates.md](./references/progress-and-pr-templates.md)
   with `Closes #<N>` (or `Part of #<N>` for intermediate sliced PRs).
2. Kill the finished Reviewer subagent; keep the Implementer alive until merge
   in case the user requests PR adjustments.
3. Update `PROGRESS.md` to `pr_open` with the PR URL.
4. Report a concise summary (PR link, key files, verification output, reviewer
   verdict) and **STOP — wait for user confirmation**.

### 5. Handle User Response
- **Adjustments requested on PR**: message the existing Implementer subagent
  for this issue, push follow-up commit(s), re-verify checks (and re-run
  Reviewer if behavior changed), and re-report to the user.
- **Merge confirmed**: verify `git checkout <base> && git pull --ff-only origin <base>`
  pulls the merge, delete the merged local branch, kill the Implementer
  subagent, mark `done` in `PROGRESS.md`, and advance to the next item.

---

## Special Patterns

### Go/No-Go Checkpoint
Before a high-blast-radius or speculative issue:
1. Pull the newly merged prerequisite onto `<base>`.
2. Gather objective metrics (file count, import graph, total importer count,
   naming-collision risk).
3. Present the concrete trade-off and ask the user to choose:
   - Proceed (sliced into sequential sub-PRs if large),
   - Close the issue as `not planned` with the technical rationale, or
   - Defer (leave open).

### Multi-PR Slicing (High-Blast-Radius Issues)
Split large refactors into sequential sub-PRs (`N.1`, `N.2`, ..., `N.k`) using
compatibility aliases / strangler wrappers so `<base>` stays green after every
merge. Intermediate PRs reference `Part of #<N>`; only the final cleanup PR
uses `Closes #<N>`. Each sub-PR runs the full Phase 1 loop.

---

## Phase 2 — Closeout

1. Close any `not planned` issues (`gh issue close <N> --reason "not planned" --comment "..."`)
   with objective post-merge evidence.
2. **Milestone mode only**: if all milestone issues are closed (`open_issues == 0`),
   close the milestone (`gh api -X PATCH repos/<owner>/<repo>/milestones/<num> -f state=closed`).
   For **label / list / range** runs, confirm all selected open issues are
   resolved (do not touch unrelated milestones).
3. Confirm local repo is clean on `<base>`, synced with `origin/<base>`, with
   zero leftover feature branches or active subagents.
4. Finalize `PROGRESS.md` and present a concise walkthrough summarizing every
   merged PR, commit, test/verification outcome, and architectural decision.
