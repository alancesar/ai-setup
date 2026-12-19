# `REVIEW.md` Template

Read when a repository uses an AI reviewer (the `reviewer` subagent, `/code-review`, or a PR review bot) and its reviews are noisy, miss the same class of bug, or trigger endless review/fix rounds.

`REVIEW.md` is short, written by whoever owns the code, and tells any reviewer what matters here. Put it in CODEOWNERS so a PR cannot change its own review rules.

```markdown
# Review guide

## What failure means here
<The worst thing a bug in this repo can cause, e.g. "a user sees another tenant's data" or "a payment is charged twice". Anything that can cause it is always Important.>

## Evidence
Every claim about behavior cites a file and line. A finding without evidence is dropped.
If a bug is an instance of a pattern, say so and list the other instances, so all of them get fixed.

## Check these when they change
- When `<area>` changes, check `<what broke there last time>`.
- When `<area>` changes, check `<invariant>`.

## Skip
Lockfiles, generated code (`<paths>`), vendored code, and anything CI already checks (formatting, lint, types).

## Severity
- **Important:** can cause the failure above, breaks a contract or caller, loses data, or weakens a test or check.
- **Nit:** style, naming, wording. Report **five at most**; each nit you report gets fixed, and every fix costs another commit and review round.

## Do not
- Suggest speculative hardening for situations the code cannot reach.
- Re-review unchanged code on a second round; review only what changed since the last round.
```

Keep it under a page. Every few weeks, mine the review comments and reverts of recent merged PRs (`gh pr list --state merged`, `gh pr view --comments`) for problems that appeared at least twice; for each one CI and `REVIEW.md` don't cover, propose a test, a lint rule, or one line here.
