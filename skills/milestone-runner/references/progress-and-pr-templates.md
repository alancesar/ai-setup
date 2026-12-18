# Progress, PR & Checkpoint Templates

---

## 1. Local `PROGRESS.md` Template (Gitignored)

Before creating `PROGRESS.md`, verify it is ignored by git (`git check-ignore -q PROGRESS.md`). If not, add it to `.git/info/exclude` so it is never committed accidentally.

```markdown
# <Target Title> — Execution Progress

- **Mode**: `milestone` | `label` | `issues` | `range`
- **Selector**: `<URL / --label ... / #2,#3,#5 / #2..#5>`
- **Base branch**: `<main>`

## Approved Upfront Decisions
- Dirty working tree: <discarded / committed / clean>
- Dependency approvals: <none / exact module approved for #N>
- Optional scope & naming choices: <bullet list>
- Checkpoints: <e.g., Go/No-Go after #N before #M>

## Execution Log

| # | Issue | Status | Branch | PR | Notes |
|---:|---|---|---|---|---|
| 1 | #73 | `done` | `docs/...` | [#111](url) | Merged on `main` |
| 2 | #74 | `pr_open` | `refactor/...` | [#112](url) | Checks green + Reviewer PASS; waiting merge |
| 3 | #75 | `in_progress` | `feat/...` | — | Running implementer subagent |
| 4 | #80 | `checkpoint` | — | — | Go/No-Go after #79 |
```

Valid statuses: `pending`, `in_progress`, `review`, `pr_open`, `done`, `checkpoint`, `skipped`, `closed (not planned)`.

---

## 2. Pull Request Body Template

Use `Closes #<N>` for single-PR issues (and the final PR of a sliced issue).
Use `Part of #<N>` for intermediate sub-PRs of a sliced issue.

```markdown
Closes #<N>

## Summary
- <concise bullet of what changed and why>
- <key architectural / interface / config changes>

## Verification
- `<exact_verification_command>` passed (<linters, test counts, race/integration, builds>).
- Independent read-only review: **PASS** (<0 findings, or brief note on defects caught and fixed before opening the PR>).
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
