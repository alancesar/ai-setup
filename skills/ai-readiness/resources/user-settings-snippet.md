# User Settings Snippet (`~/.claude/settings.json`)

Read when hardening a machine for long or unattended sessions. These settings live in **user** settings, not the repo: they apply to every project, `autoMode` is not read from project settings at all, and an agent should never edit them for you. Hand this snippet to the human to merge.

```json
{
  "permissions": {
    "deny": [
      "Read(~/.ssh/**)",
      "Read(~/.aws/**)",
      "Read(~/.config/gh/**)",
      "Read(~/.netrc)",
      "Read(~/.claude.json)"
    ]
  },
  "sandbox": {
    "enabled": true,
    "failIfUnavailable": true,
    "allowUnsandboxedCommands": false,
    "autoAllowBashIfSandboxed": false,
    "credentials": {
      "envVars": [
        { "name": "GITHUB_TOKEN", "mode": "deny" },
        { "name": "GH_TOKEN", "mode": "deny" },
        { "name": "AWS_SECRET_ACCESS_KEY", "mode": "deny" },
        { "name": "NPM_TOKEN", "mode": "deny" }
      ]
    }
  },
  "autoMode": {
    "environment": [
      "$defaults",
      "Trusted source repos: github.com/<owner>/*",
      "Trusted internal hosts: <host>"
    ]
  }
}
```

## Why each setting

- **Home-folder key denies** keep SSH, cloud, and GitHub credentials out of the transcript in every project.
- **`sandbox.enabled` + `failIfUnavailable`**: dependencies, test suites, and build scripts run code you did not write. The sandbox limits the filesystem **and** network together; either alone can be bypassed through the other. `failIfUnavailable` refuses to start rather than silently running unsandboxed.
- **`allowUnsandboxedCommands: false`** removes the escape hatch where a failing command is retried outside the sandbox.
- **`autoAllowBashIfSandboxed: false`** keeps auto mode's classifier (or your prompt) in the loop for sandboxed commands; the sandbox narrows the damage, it does not decide intent.
- **`credentials.envVars` deny** strips tokens from the environment of sandboxed commands. Add one entry per token your shell exports. Tests that need values get a fake-values env file.
- **`autoMode.environment`** tells the classifier which repos and hosts are yours. Keep `"$defaults"` so the built-in entries stay. `/auto-mode-setup` drafts these entries.
- Never put the test runner in `sandbox.excludedCommands`: it is exactly the code you did not write.

The sandbox is a strong limit, not a security boundary. Keep high-stakes actions (merge, deploy, production infrastructure) behind a human.

## Check

Run `/permissions` and `/sandbox` in a new session to confirm the settings loaded. Run `/doctor prompt-audit` after model upgrades.
