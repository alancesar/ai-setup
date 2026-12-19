# ai-setup

Collection of reusable AI coding agent skills, subagents, and setup configurations.

## Skills

| Skill | Description |
| :--- | :--- |
| [`ai-readiness`](./skills/ai-readiness/SKILL.md) | Audits, bootstraps, hardens, or runs model-upgrade decay checks on repositories across Harness, Loop, and Graph layers. |
| [`milestone-runner`](./skills/milestone-runner/SKILL.md) | Executes GitHub issues sequentially (by milestone, label, list, or range) with fresh per-issue subagents, independent read-only review gates, local `PROGRESS.md` memory, and human merge checkpoints. |

## Agents

| Agent | Description |
| :--- | :--- |
| [`designer`](./agents/designer.md) | Read-only design gatekeeper between a repository's Paper design file and its UI/frontend code. |
| [`editor`](./agents/editor.md) | Explicit-invocation technical writer and copy editor for code comments, doc comments, and Markdown documentation. |
| [`explorer`](./agents/explorer.md) | Fast, read-only codebase researcher (`haiku`) returning concise summaries (`<= 200` words) with `file:line` citations. |
| [`reviewer`](./agents/reviewer.md) | Independent read-only adversarial code reviewer for Cleanup-undo changes (`model: inherit`). |

### Configuring `designer` for a repository

Add the Paper project name (or `fileId` / URL) to the target repository's `AGENTS.md` so `designer` resolves it automatically:

```markdown
Paper file: <Paper project name>
```

If omitted, `designer` tries matching the repository name via Paper's `list_resources` and blocks with a list of candidates whenever it is missing or ambiguous.

## Usage

### Install skills via `skills` CLI

```sh
npx skills add alancesar/ai-setup
```

### Symlink locally

```sh
# Skills
ln -s "$(pwd)/skills/ai-readiness" ~/.agents/skills/ai-readiness
ln -s "$(pwd)/skills/milestone-runner" ~/.agents/skills/milestone-runner

# Agents
ln -s "$(pwd)/agents/designer.md" ~/.agents/agents/designer.md
ln -s "$(pwd)/agents/editor.md" ~/.agents/agents/editor.md
ln -s "$(pwd)/agents/explorer.md" ~/.agents/agents/explorer.md
ln -s "$(pwd)/agents/reviewer.md" ~/.agents/agents/reviewer.md
```


## Contributing

Run `scripts/check.sh` before opening a PR; CI runs the same script. When you change a skill or agent's description or instructions, run its trigger evals in [`evals/`](./evals/README.md). See [AGENTS.md](./AGENTS.md) for the conventions agents follow in this repo.
