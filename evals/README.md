# Evals for the skills and agents

Read when changing a skill or agent description, its instructions, or after a model upgrade (the decay check in [mode-decay.md](../skills/ai-readiness/references/mode-decay.md)).

Each file in [`cases/`](./cases/) covers one skill or agent:

| Field | What it checks |
|---|---|
| `trigger` | Prompts that should invoke the target, in the phrasings users actually type (English and Portuguese) |
| `non_trigger` | Near misses that should **not** invoke it: the same vocabulary, a different job |
| `capability` | Realistic tasks with a fixture, the expected outcomes, and how to grade them |

Capability cases graduate to regression once they pass reliably. When a real run goes wrong, add the prompt here before fixing the instructions, so the fix is measured.

## Trigger evals (automated)

```sh
evals/run-triggers.sh evals/cases/ai-readiness.json            # one run per prompt
evals/run-triggers.sh evals/cases/milestone-runner.json --k 3  # pass^3: all 3 runs must agree
```

- It runs `claude -p` in **plan mode** in a scratch git repo, so nothing here is touched, and reads the transcript for a `Skill` (or `Agent`) call naming the target.
- The scratch repo has one commit, an `origin` remote, `TODO.md` and `ROADMAP.md`, and `gh` is a stub that answers `issue view|list`, `pr view|list`, `repo view`, `auth status` and `api` with canned data (issues 12, 13 and 15 in milestone 4). Without this the model checks the environment, finds nothing, and stops before it considers the skill, which made trigger results meaningless. Prompts that need other data get a clear "unsupported" error from the stub.
- **It costs real tokens:** about $0.15–0.25 per prompt with the default model. `--budget` caps each run (default $0.30), and `--model` tests another model.
- Output is one `PASS` / `FAIL` / `ERROR` line per prompt plus a `SUMMARY` line. An `ERROR` is a run that failed or hit the budget: an infrastructure problem, not a trigger result, so rerun it instead of counting it.
- The skills and agents under test must be installed where Claude Code finds them (`~/.claude/skills`, `~/.claude/agents`, or via `npx skills add`), and the installed copy must be the version you want to test.
- Use `--k 3` for `milestone-runner`: a workflow skill has to trigger every time, not just once.

## Capability evals (manual for now)

For each `capability` case:

1. Build the fixture in a clean temporary repo (a fresh `git init` or a worktree with no unrelated history), with fake secrets only.
2. Run the prompt in a new session and save the transcript.
3. Grade the **outcome**, not the path: check the `expected` items with code where the `grader` says so (`git status`, file contents, exit codes, a transcript `grep`), and with a rubric otherwise.
4. **Read the transcript.** A pass you have not inspected can hide a lucky path or a gamed check. Note tool calls, tokens, and errors along with the verdict: `evals/tool-calls.sh <transcript.jsonl> [name-prefix]` counts calls per tool and sums token use (for example, `mcp__paper__` for the `designer` cases that limit Paper calls).
5. If a case fails on every run, suspect the case (ambiguous prompt, broken fixture) before the skill.

Record the model, date, and results in the PR that changes the skill or agent. For a change meant to cut cost, run the same case on the old and new version of the agent and record both `tool-calls.sh` summaries.
