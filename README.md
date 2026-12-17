# ai-setup

Collection of reusable AI coding agent skills, subagents, and setup configurations.

## Skills

| Skill | Description |
| :--- | :--- |
| [`ai-readiness`](./skills/ai-readiness/SKILL.md) | Audits, bootstraps, hardens, or runs model-upgrade decay checks on repositories across Harness, Loop, and Graph layers. |

## Agents

| Agent | Description |
| :--- | :--- |
| [`designer`](./agents/designer.md) | Read-only-on-code design gatekeeper between a repository's Paper or Figma design file and its UI/frontend code. |
| [`editor`](./agents/editor.md) | Explicit-invocation technical writer and copy editor for code comments, doc comments, and Markdown documentation. |
| [`explorer`](./agents/explorer.md) | Fast, read-only codebase researcher (`haiku`) returning concise summaries (`<= 200` words) with `file:line` citations. |
| [`reviewer`](./agents/reviewer.md) | Independent read-only adversarial code reviewer for Cleanup-undo changes (`model: inherit`). |

### Configuring `designer` for a repository

Add the Paper project name (or `fileId` / URL) or Figma file URL to the target repository's `AGENTS.md` so `designer` resolves it automatically:

```markdown
Paper file: <Paper project name>
```

or:

```markdown
Figma file: <Figma file or frame URL>
```

If omitted, `designer` attempts backend discovery (matching the repository name in Paper via `list_resources`, or inspecting an active Figma Desktop selection) and blocks whenever the design source is missing or ambiguous.

## Usage

### Install skills via `skills` CLI

```sh
npx skills add alancesar/ai-setup
```

### Symlink locally

```sh
# Skills
ln -s "$(pwd)/skills/ai-readiness" ~/.agents/skills/ai-readiness

# Agents
ln -s "$(pwd)/agents/designer.md" ~/.agents/agents/designer.md
ln -s "$(pwd)/agents/editor.md" ~/.agents/agents/editor.md
ln -s "$(pwd)/agents/explorer.md" ~/.agents/agents/explorer.md
ln -s "$(pwd)/agents/reviewer.md" ~/.agents/agents/reviewer.md
```

