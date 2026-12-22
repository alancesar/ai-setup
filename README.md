# ai-setup

Collection of reusable AI coding agent skills, subagents, and setup configurations.

## Skills

| Skill | Description |
| :--- | :--- |
| [`ai-readiness`](./skills/ai-readiness/SKILL.md) | Audits, bootstraps, hardens, or runs model-upgrade decay checks on repositories across Harness, Loop, and Graph layers. |
| [`branch-cleanup`](./skills/branch-cleanup/SKILL.md) | Updates the default branch and deletes, locally and on the remote, the branches whose pull request was merged or that the default branch already contains. |
| [`milestone-runner`](./skills/milestone-runner/SKILL.md) | Executes GitHub issues (by milestone, label, list, or range) or Markdown task lists (`TODO.md`, `ROADMAP.md`) sequentially with fresh per-item subagents, independent read-only review gates, local `PROGRESS.md` memory, and human merge checkpoints. |

## Agents

| Agent | Description |
| :--- | :--- |
| [`designer`](./agents/designer.md) | Design gatekeeper between a repository's Paper design file and its UI/frontend code: edits the Paper file, never the code. |
| [`editor`](./agents/editor.md) | Explicit-invocation technical writer and copy editor for code comments, doc comments, and Markdown documentation. |
| [`explorer`](./agents/explorer.md) | Fast, read-only codebase researcher (fast tier: `haiku` on Claude, `flash` on Gemini) returning concise summaries (`<= 200` words) with `file:line` citations. |
| [`reviewer`](./agents/reviewer.md) | Independent read-only adversarial code reviewer for Cleanup-undo changes (`model: inherit`, `effort: high`). |

### Configuring `designer` for a repository

Add the Paper file to the target repository's `AGENTS.md` so `designer` resolves it automatically. Include the file's URL (copied from the browser) or its `fileId`: with it, `designer` opens the file directly instead of searching the workspace by name on every run.

```markdown
Paper file: <Paper project name> (<Paper file URL or fileId>)
```

A name alone still works, but `designer` then matches it through Paper's `list_resources` and reports the `fileId` to add. If the line is omitted, `designer` tries matching the repository name the same way and blocks with a list of candidates whenever it is missing or ambiguous.

### Model families (Claude and Gemini)

`reviewer`, `designer`, and `editor` default to `model: inherit` so they match the parent session on either provider. Subagents that pin a tier (currently `explorer`) default to Claude names in `agents/` and are mapped automatically by [`scripts/setup.sh`](./scripts/setup.sh) and by `ai-readiness` during repository bootstrap:

| Tier | Claude | Gemini (Antigravity) |
| :--- | :--- | :--- |
| Fast / low-cost | `haiku` | `flash` |
| Balanced | `sonnet` | `pro` |
| Deep reasoning | `opus` | `pro` |
| Frontier | `fable` | `pro` |
| Match parent | `inherit` | `inherit` |

Antigravity agent files accept only `inherit`, `flash`, or `pro` in `model:` ([subagent docs](https://antigravity.google/docs/subagents/)). Picker names such as Gemini Helium, Neon, or Carbon and their reasoning levels apply to the model picker and the `agy --model` CLI, not to agent frontmatter. Antigravity discovers agents in the workspace `.agents/agents/` and globally in `~/.gemini/config/agents/`.

## Usage

### Local setup script (recommended)

`scripts/setup.sh` installs skills and agents into `~/.agents`, asks whether you use **Claude** or **Gemini**, symlinks skills and the agents that need no change, and renders the others: pinned agents get the matching `model:` tier, and for Gemini the Claude-only `effort:` line is removed:

```sh
# Interactive (prompts for Claude or Gemini)
sh scripts/setup.sh

# Non-interactive
sh scripts/setup.sh --family claude
sh scripts/setup.sh --family gemini
sh scripts/setup.sh --family gemini --agents-only --target ~/.gemini/config
```

For Claude, the script also links each skill and agent into `~/.claude/skills` and `~/.claude/agents` (or under `$CLAUDE_CONFIG_DIR`), because Claude Code does not read `~/.agents`. It never replaces something you already have there: it prints a `WARN` line, links the rest, and exits with an error so you notice. With `--skills-only`, pass `--family claude` to get these links; with `--target`, only that directory is written.

### Install skills via `skills` CLI

```sh
npx skills add alancesar/ai-setup
```

### Manual symlinks (Claude defaults)

The skills call their scripts through `~/.agents/skills`, and Claude Code reads `~/.claude`, so link both:

```sh
mkdir -p ~/.agents/skills ~/.agents/agents ~/.claude/skills ~/.claude/agents
for d in ~/.agents ~/.claude; do
  for s in ai-readiness branch-cleanup milestone-runner; do ln -s "$(pwd)/skills/$s" "$d/skills/$s"; done
  for a in designer editor explorer reviewer; do ln -s "$(pwd)/agents/$a.md" "$d/agents/$a.md"; done
done
```

## Contributing

Run `scripts/check.sh` before opening a PR; CI runs the same script. When you change a skill or agent's description or instructions, run its trigger evals in [`evals/`](./evals/README.md). See [AGENTS.md](./AGENTS.md) for the conventions agents follow in this repo.
