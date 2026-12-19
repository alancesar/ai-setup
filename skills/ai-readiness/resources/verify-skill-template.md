# `verify` Skill Template

Read when a repository has an app, CLI, or service that unit tests alone cannot prove works, or when defining "done" for a long or unattended task.

Unit tests can pass on a broken feature. Two pieces close that gap:

1. **Acceptance tests written before the code.** They check the result from the outside, as a user would, and are much shorter to review than the final diff.
2. **A `verify` skill** with the exact steps to run the app and exercise a change. Claude Code reminds the agent to follow it before committing. It is still an instruction the agent can skip, which is why `scripts/check.sh` and the Stop hook exist.

## Acceptance tests first

Prompt the agent with: the change and why; the target folder (for example `tests/acceptance/`); what could look fine and still be wrong; test real flows from the outside so any correct solution passes; for behavior that must not change, capture today's outputs on generated inputs; keep the set small; show which tests fail today and why, then stop for review.

Prefer test types that catch real breakage:

| Type | Use when |
|---|---|
| End-to-end | A user-visible flow must work (browser automation, a real CLI run, HTTP against the running service) |
| Property | An invariant must hold for many inputs (round-trips, ordering, idempotency) |
| Differential | Old and new code must agree (migrations, rewrites, refactors) |

After a human reviews and commits them, protect them: add `Edit(./tests/acceptance/**)` to `permissions.deny` and list the folder in CODEOWNERS. In cloud sessions the local deny rules may not apply, so diff that folder against the reviewed commit before merging.

## Skill file (`.claude/skills/verify/SKILL.md`, canonical in `.agents/skills/verify/`)

```markdown
---
name: verify
description: Runs this project's app and exercises a change end to end before it is committed. Use before committing or opening a PR, when asked to verify, test the app, or check that a change works for real.
---

# Verify

Works from a fresh clone, headless, with test data only. Never use real credentials.

## Start
1. Install: `<exact install command>`
2. Services: `<exact command>` (wait until `<health check>` succeeds)
3. Seed test data: `<exact command>`
4. Run: `<exact command>`; ready when `<log line or URL responds>`

## For every change
1. Exercise the changed part the way a user would: `<example command / URL / flow>`.
2. Try one thing that should fail (bad input, missing permission) and confirm it fails the right way.
3. Show the output or a screenshot in the report. A claim without output does not count.

## Stop
`<exact teardown command>`

## Known slow or flaky parts
- <record them here when found, with the workaround>
```

## Prove it

Have an agent follow the skill in a fresh clone in a temporary folder and fix every step that does not work as written. Record slow or flaky steps in the skill.
