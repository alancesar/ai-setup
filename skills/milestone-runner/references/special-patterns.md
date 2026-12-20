# Special Patterns: Go/No-Go Checkpoint & Multi-PR Slicing

Read when Phase 0 flags an item as high-blast-radius or speculative, or when an issue is too large for one reviewable PR.

## Go/No-Go Checkpoint
Before a high-blast-radius or speculative issue:
1. Pull the newly merged prerequisite onto `<base>`.
2. Gather objective metrics (file count, import graph, total importer count,
   naming-collision risk).
3. Present the concrete trade-off and ask the user to choose:
   - Proceed (sliced into sequential sub-PRs if large),
   - Close the issue as `not planned` with the technical rationale, or
   - Defer (leave open).

## Multi-PR Slicing (High-Blast-Radius Issues)
Slice when the Phase A commit plan estimates more than ~800 lines (without lockfiles and
fixtures) or more than two independent concerns. Creating smaller issues up front is better still.

Split large refactors into sequential sub-PRs (`N.1`, `N.2`, ..., `N.k`) using
compatibility aliases / strangler wrappers so `<base>` stays green after every
merge. Intermediate PRs reference `Part of #<N>`; only the final cleanup PR
uses `Closes #<N>`. Each sub-PR runs the full Phase 1 loop.

The checkpoint message template is in [progress-and-pr-templates.md](./progress-and-pr-templates.md#3-gono-go-checkpoint-message-template).
