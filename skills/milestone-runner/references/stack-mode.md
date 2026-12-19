# Stack Mode (`--stack[=N]`)

Read when the user passes `--stack`, or asks to keep working without waiting for each PR to be merged ("empilhar PRs", "não parar a cada PR").

By default the runner stops after every PR and waits for the merge (Core Invariant 2). That keeps each item on a green, merged base, but it leaves the agent idle while the user reviews. Stack mode trades that for review debt: the next item starts on top of the previous item's unmerged branch, so PRs form a chain and the user reviews and merges them in order, in parallel with the agent's work.

## What changes and what does not

| Step | Default | Stack mode |
|---|---|---|
| Branch for item `N+1` | from `origin/<base>` after merge | from item `N`'s branch (its *parent*) |
| PR base | `<base>` | the parent's branch (`<base>` for the bottom of the stack) |
| Waiting | after every PR | only when the stack is full or a stop condition below applies |
| Review gate, done contract, `PROGRESS.md`, human merge | as usual | unchanged; the reviewer diffs against the parent (`git diff <parent>...HEAD`) |

Stack mode relaxes only the "wait for the merge" half of Invariant 2. The user still merges every PR, and nothing is pushed before its review gate passes.

## Depth cap

`--stack` alone means at most 3 open PRs; `--stack=N` sets the cap. When the stack holds `N` open PRs, stop and wait for the bottom one to merge, then continue. A cap bounds how much the user has to review at once and how much work a rejected bottom PR can invalidate. Agree on the cap in Phase 0.

## Which items may stack

The stack is one linear chain: each item's parent is the previous item in the queue, even when it does not depend on it, so there is always a single merge order. Stop and wait for merges (drain the stack to zero) before:

- a Go/No-Go checkpoint, since it needs fresh post-merge metrics;
- an item that touches the files of an item still open, when the earlier PR drew a change request;
- a dependency the user has not yet approved, or any other open decision.

## Loop adjustments

1. **Branch**: `git checkout <parent-branch> && git checkout -b <type>/<slug>`. The implementer brief states the parent branch as the base, and "get your bearings" runs the verification command on it (stop if the parent is red).
2. **Publish**: `gh pr create --base <parent-branch>`. Put a "Stacked on #<parent PR>" line at the top of the PR body, and list the PRs of the chain in order so the user sees what to merge first. `Closes #<N>` only takes effect once the PR reaches `<base>`, so that is expected.
3. **Report and continue**: after publishing, report the PR link as usual, mark it `pr_open` in `PROGRESS.md`, and start the next item without waiting, until a stop condition applies.
4. **Implementers**: keep every open item's implementer alive until its PR merges, so each can answer review feedback. The cap bounds how many are alive.

## When a PR in the stack changes

- **Change requested on a PR below the top**: pause new items. The item's implementer fixes and pushes. Then, bottom-up, merge the updated parent branch into each child branch (`git merge <parent-branch>`), re-run verification, and push. Re-run the reviewer on a child only if the merged change affects its diff.
- **Bottom PR merged**: update `<base>` (`git pull --ff-only`). The next PR's base should now be `<base>`: GitHub retargets it automatically when the merged branch is deleted, otherwise `gh pr edit <n> --base <base>`. Then merge `origin/<base>` into the child branch and re-verify. With squash merges, the child still carries the parent's original commits; merging `<base>` into it reconciles them without rewriting history, and the PR diff shrinks to the child's own changes.
- **Bottom PR closed without merging**: stop, tell the user which children depend on it, and let them decide to revive, replace, or drop the chain.

History is only appended to (Invariant 6): never rebase or force-push a stack branch to repair it. If a merge into a child conflicts and the resolution is not obvious, stop and bring it to the user.

## `PROGRESS.md`

Record `Mode: ... + stack (cap N)` and add a `Parent` column to the execution log, with the parent branch for each row. The `Next Step` line says whether the runner is working or waiting on a merge (and which PR).

## Closeout

Phase 2 starts only once every PR in the stack is merged and `<base>` is synced. Confirm the issues the PRs referenced are closed: a `Closes` line only fires when its PR lands on `<base>`.
