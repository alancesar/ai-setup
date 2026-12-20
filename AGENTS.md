# ai-setup

Reusable skills (`skills/`) and subagents (`agents/`) for AI coding agents. Users install them with `npx skills add` or by symlinking into `~/.agents/`. No application code: the product is Markdown instructions and a few POSIX/Bash scripts.

## Check

Run `scripts/check.sh` before calling any change done (`--verbose` lists every passing check). CI runs the same script on every PR. It covers shellcheck, JSON validity, skill/agent frontmatter, SKILL.md line budget, relative links, and agent/template sync.

## Things the code does not tell you

- `agents/<name>.md` and `skills/ai-readiness/resources/<name>-agent-template.md` are deliberate copies: the skill ships its templates when installed on its own, so symlinks would break. Edit `agents/<name>.md`, then copy it over the template (`cp agents/<name>.md skills/ai-readiness/resources/<name>-agent-template.md`); `check.sh` fails when they differ.
- Scripts under `skills/*/scripts/` run on users' machines from `~/.agents/skills/...`. Keep them read-only (they must never modify the target repo), POSIX `sh` unless the file already uses Bash, and free of dependencies beyond `git`, `jq`, and `gh`.
- `SKILL.md` loads in full whenever a skill triggers, so keep it lean and put mode-specific or rare detail in `references/` with a "read when…" line.
- The reviewer checklist in `skills/milestone-runner/references/subagent-contracts.md` is a condensed fallback of `agents/reviewer.md`, used when no reviewer agent is installed. No check compares them, so update it when you change what the reviewer checks or reports.
- A skill's `description` is its trigger. When you change it, keep both what it does and the user phrasings that should invoke it, and run `evals/run-triggers.sh evals/cases/<name>.json` (it costs tokens, so ask first) to check triggers and near misses.
- `docs/` holds research notes that feed changes to skills and agents; it is input, not instructions.

## Writing style for skills and agents

Plain sentences that state the reason for each rule. No ALL-CAPS emphasis. Add a rule only for a failure that was actually observed, and prefer turning a hard rule into a check (`check.sh`, a deny rule, a hook) over more prose.

## Changes

Conventional commits (`feat(skills):`, `fix(agents):`, `docs:`, `chore:`), one topic per PR. The human merges; agents do not.
