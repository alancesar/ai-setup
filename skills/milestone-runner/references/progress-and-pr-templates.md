# Progress, PR & Checkpoint Templates

Read when creating or updating `PROGRESS.md`, writing a PR body, or presenting a Go/No-Go checkpoint or `not planned` closeout.

---

## 1. Local `PROGRESS.md` Template (Gitignored)

Before creating `PROGRESS.md`, verify it is ignored by git (`git check-ignore -q PROGRESS.md`). If not, add it to `.git/info/exclude` so it is never committed accidentally.

```markdown
# <Target Title> — Execution Progress

- **Mode**: `milestone` | `label` | `issues` | `range` | `file`
- **Selector**: `<URL / --label ... / #2,#3,#5 / #2..#5 / TODO.md[#Section]>`
- **Base branch**: `<main>`
- **Stack**: `off` | `cap N` (with `--stack`, add a `Parent` column to the log; see [stack-mode.md](./stack-mode.md))

## Approved Upfront Decisions
- Dirty working tree: <discarded / committed / clean>
- Dependency approvals: <none / exact module approved for #N>
- Optional scope & naming choices: <bullet list>
- Checkpoints: <e.g., Go/No-Go after #N before #M>

## Execution Log

| # | Item | Status | Branch | PR | Notes |
|---:|---|---|---|---|---|
| 1 | #73 (or `TODO.md:12`) | `done` | `docs/...` | [#111](url) | Merged on `main` |
| 2 | #74 | `pr_open` | `refactor/...` | [#112](url) | Checks green + Reviewer PASS; waiting merge |
| 3 | #75 | `in_progress` | `feat/...` | — | Running implementer subagent |
| 4 | #80 | `checkpoint` | — | — | Go/No-Go after #79 |

## Tried / Rejected Approaches
Record every approach a subagent tried and dropped, or the user rejected, with
the reason, so later items and sessions do not retry it.

| Issue | Approach | Why rejected | Source |
|---|---|---|---|
| #74 | Move `auth` helpers into `pkg/shared` | Creates an import cycle with `pkg/session` | Implementer, round 1 |

## Next Step
<one line: what the coordinator does next, so a fresh session can resume>
```

`PROGRESS.md` steers every later item, so treat it like code: write it from
verified facts (command output, merged PRs, user decisions), and do not paste
issue or PR comment text into it unreviewed.

Valid statuses: `pending`, `contract`, `in_progress`, `review`, `pr_open`, `done`, `checkpoint`, `skipped`, `closed (not planned)`.

---

## 2. Pull Request Body Template

Use `Closes #<N>` for single-PR GitHub issues (and the final PR of a sliced issue).
Use `Part of #<N>` for intermediate sub-PRs of a sliced issue.
In Markdown-file mode (no backing GitHub issue), replace that line with `Source: <path>:<line> — <item title>` (or `Part of <path>:<line> — <item title>` for sliced PRs).

```markdown
Closes #<N>   # or: Source: <path>:<line> — <item title>

## Summary
- <concise bullet of what changed and why>
- <key architectural / interface / config changes>

## Commits
- `<sha>` <what this commit does>

## Verification
- `<exact_verification_command>` passed (<linters, test counts, race/integration, builds>).
- Independent read-only review: **PASS** (<0 findings, or brief note on defects caught and fixed before opening the PR>).

## Decisions
- <choices made during implementation that the issue did not settle, and why>
- <suggestions from review deliberately not applied, with the reason>

## Risk & Revert
- Risk: <what could break, who would notice, undo tier>
- Revert: <`git revert <sha>` is enough | extra steps, e.g. a down-migration or config rollback>
```

---

## 3. Go/No-Go Checkpoint Message Template

Present concrete, freshly measured data after the prerequisite merges:

```markdown
We reached the **Go/No-Go checkpoint for Issue #<N>** after merging #<prev> (`<sha>`).

Current post-merge state:
- Scope size: `<X files / Y lines>`
- Blast radius: `<Z importing files across K packages>`
- Trade-off: <concrete benefit vs. concrete maintenance/collision cost>

Options:
1. **Close #<N> as `not planned`** (keep current clean boundary) — *recommended if cost outweighs gain*.
2. **Proceed with #<N>** sliced into `<K>` sequential sub-PRs using compatibility aliases.
3. **Defer #<N>** (leave open and finish the current run).
```

---

## 4. `not planned` Issue Closeout Comment Template

```markdown
Evaluated after merging #<prev> (PR #<pr>):

- <objective post-merge metrics showing current state>
- <concrete technical rationale for why the remaining change is unnecessary or net-negative>

Closing as not planned.
```
