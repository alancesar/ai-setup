# Commit-Size Sensor Template

Read when a repository's `AGENTS.md` sets a commit-size budget and you want a check that fails when a commit or PR goes over it. Prose alone does not stop it: subagents start from zero and do not always read `AGENTS.md`, and a coordinator brief can ask for one big commit.

The script is read-only: it measures `git log` and `git diff` and never changes the repository. It needs only `git`.

## Budget

- About 400 changed lines per commit and 800 per PR, counting added plus deleted lines.
- Lockfiles and fixtures do not count (the `EXCLUDE` list below; adjust it per stack).
- A commit whose body has a `Size-exception: <reason>` line is skipped, so a large mechanical change (a rename, a generated file) can pass with a stated reason that the reviewer sees.
- Merge commits are skipped.

## Script (`scripts/check-commit-size.sh`)

```sh
#!/usr/bin/env sh
# Fails when a commit or the whole branch exceeds the size budget.
# Usage: scripts/check-commit-size.sh [base-ref]   (default: origin/HEAD, then origin/main)
set -u

COMMIT_MAX=${COMMIT_MAX:-400}
PR_MAX=${PR_MAX:-800}
# Pathspecs that do not count (lockfiles, fixtures, snapshots, generated code).
EXCLUDE=':(exclude)*package-lock.json :(exclude)*pnpm-lock.yaml :(exclude)*yarn.lock :(exclude)*go.sum :(exclude)*Cargo.lock :(exclude)*uv.lock :(exclude)*/testdata/* :(exclude)*/fixtures/* :(exclude)*.snap'

base=${1:-$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)}
git rev-parse --verify -q "$base" >/dev/null || { echo "ERROR: commit-size: base ref $base not found"; exit 1; }

# Changed lines (added + deleted) for a diff spec; binary files count as 0.
# shellcheck disable=SC2086
lines() {
  git diff --numstat "$@" -- . $EXCLUDE | awk '$1 != "-" {n += $1 + $2} END {print n + 0}'
}

fail=0
for sha in $(git rev-list --no-merges --reverse "$base..HEAD"); do
  subject=$(git log -1 --format=%s "$sha")
  git log -1 --format=%B "$sha" | grep -q '^Size-exception:' && continue
  n=$(lines "$sha^" "$sha")
  if [ "$n" -gt "$COMMIT_MAX" ]; then
    echo "ERROR: commit-size: $(git rev-parse --short "$sha") \"$subject\" changes $n lines (max $COMMIT_MAX); split it or add a 'Size-exception:' line to the body"
    fail=1
  fi
done

total=$(lines "$base...HEAD")
if [ "$total" -gt "$PR_MAX" ]; then
  echo "ERROR: commit-size: branch changes $total lines against $base (max $PR_MAX); slice it into several PRs"
  fail=1
fi

[ "$fail" -eq 0 ] && echo "OK: commit-size (max $COMMIT_MAX per commit, $PR_MAX per branch)"
exit "$fail"
```

## Wiring

- **`scripts/check.sh`:** call it as one more check (`run commit-size scripts/check-commit-size.sh`). On the default branch it has nothing to measure and passes.
- **CI:** run it on pull requests with `fetch-depth: 0`, so the base ref exists.
- **Protect it:** add the script to `permissions.deny` edit rules and CODEOWNERS next to `check.sh`, because an agent that can edit the limit can pass any commit.

## Optional: hook before `git commit`

A `PreToolUse` hook on `Bash(git commit*)` can warn earlier, while the commit is still staged. It reads `git diff --cached --numstat` and exits `2` with a message on stderr when the staged lines pass `COMMIT_MAX`. It also catches subagents. Keep it as a warning that names the split, because a hard block mid-refactor pushes the agent to game the staging instead of splitting the work.
