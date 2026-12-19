# CI, CODEOWNERS & Branch Protection Template

Read when a repository lets agents open PRs, runs sessions in the cloud or in parallel, or has no CI gate on the default branch.

Once several sessions run on their own, CI is the one control that applies to all of them, whatever each session was told or decided. It only protects you if the files that decide "pass" are protected too.

## Workflow (`.github/workflows/check.yml`)

```yaml
name: check

on:
  pull_request:
  push:
    branches: [main]

permissions:
  contents: read

jobs:
  check:
    name: check            # the exact name branch protection requires
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      # - <set up toolchain>
      - run: scripts/check.sh
  # slow:                  # checks too slow for the Stop hook
  #   name: slow
  #   runs-on: ubuntu-latest
  #   steps: [...]
```

- **No `if:` conditions on required jobs.** GitHub counts a skipped job as passed.
- **No deploy secrets** in PR workflows. CI runs as soon as the agent pushes.

## CODEOWNERS (`.github/CODEOWNERS`)

```text
# Files that decide whether a change passes
/.github/              @<owner-or-team>
/.claude/              @<owner-or-team>
/scripts/check.sh      @<owner-or-team>
/tests/acceptance/     @<owner-or-team>
/REVIEW.md             @<owner-or-team>
/AGENTS.md             @<owner-or-team>
# Dependency and build manifests
/package.json          @<owner-or-team>
# Risky paths (seed from the riskiest of your last 10 merged PRs)
/<auth>/               @<owner-or-team>
/<migrations>/         @<owner-or-team>
```

CODEOWNERS blocks nothing unless branch protection requires code-owner review.

## Branch protection (GitHub settings, done by a human)

On the default branch and every branch that deploys:

- Require a pull request; dismiss approvals when new commits are pushed.
- Require the status check **`check`**, pinned to the GitHub Actions app (anyone with write access can set a status by name otherwise).
- Require review from code owners (solo developers can skip this if merging does not deploy by itself).
- Require conversation resolution (an AI review comment does not block a merge on its own).
- Require the branch to be up to date before merging.
- Do not allow bypassing, **including for administrators**: agents push with your credentials.

Move deploy keys into a GitHub environment that only the default branch can use.

## Prove it

Open a PR with a deliberately failing test and confirm GitHub will not let you merge it. Read-only check of the current rules: `gh api repos/<owner>/<repo>/branches/<branch>/protection` (a 404 means none).
