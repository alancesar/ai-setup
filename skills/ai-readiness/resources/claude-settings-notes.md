# Notes on `claude-settings-template.json`

Read when copying the settings template into a repository or adjusting its rules.

## Which rule goes where

Ask of every action: *if the agent gets this wrong once, can you take it back?*

- **Can't be undone** (discarding uncommitted work, leaking a secret into the transcript, merging, publishing, deploying, deleting data) → `permissions.deny`. A deny rule is checked before auto mode's classifier, so it is a hard no.
- **Needs a human decision but is sometimes right** (migrations, dependency manifests, direct DB access, `git branch -D`, which is needed to clean up after a squash merge) → `permissions.ask`.
- **Wrong code** → no rule. It can be reverted; leave it to the model, the checks, and review.

## Paths

- `/path` is relative to the settings file's project root (not the filesystem root). `//path` is absolute; `~/path` is the home folder.
- `**/.env` matches in every folder. Each variant (`.env.production`) is covered by `**/.env.*`; if the repo commits a `.env.example`, it is denied too, which is usually fine.
- A `Read` deny also blocks `Edit`/`Write` on that path. `Edit` rules cover `Write` and `NotebookEdit`.
- List ignored files that may hold secrets with `git ls-files --others --ignored --exclude-standard --directory` and add a `Read` deny for each.
- The `Edit(/.claude/**)`, `Edit(/scripts/check.sh)`, and `Edit(/tests/acceptance/**)` rules stop the agent from changing what decides "pass". Add them **last** in a hardening session: they take effect immediately and block further edits to those files.

## Limits of text matching

Bash rules match the command text only. `Bash(git checkout -- *)` does not block `sh -c 'git checkout -- .'`, and `Read(**/.env)` does not stop `grep -r`, a script, or `source .env`. Pair deny rules with the sandbox (`user-settings-snippet.md`) and keep secrets out of reachable files where possible. `/rewind` undoes the agent's file edits, not changes made by shell commands.

## Broad allow rules

Remove `allow` entries such as `Bash(*)`, `Bash(python *)`, `Bash(node *)`, `Bash(npm run *)`, and `Bash(git push *)`. In auto mode an allow rule skips the classifier, so a broad one lets anything with that prefix run unreviewed. Trusted hosts and repos go in `autoMode.environment` in user settings instead.

## Repo-specific additions

Have the agent scan scripts, CI config, `Makefile`, and README for commands that publish, deploy, or delete data. For each, propose a deny rule and list the alternate spellings that would **not** match, without running anything or opening secret files.

## Verify

Start a new session from the repository root (project settings are read only from the folder Claude Code starts in) and confirm the rules appear in `/permissions`.
