# Agent Harness Registry & Maintenance

Read when adding, changing, or removing a guardrail, and on every model upgrade (decay check).

Every rule, hook, skill, and subagent was added to work around a limitation of some model or workflow. Recording which one, and how you would know it is no longer needed, is what lets you remove it later instead of letting the harness grow forever.

---

## Guardrail Registry

| Guardrail | Layer | Where | Failure it prevents | Limitation it works around | How to test removal | Removable? |
|---|---|---|---|---|---|---|
| `<Linter & formatter>` | Loop | `<config>`, CI | Style drift, unchecked errors | — (cheap deterministic check) | — | No (permanent) |
| `<Boundary check (depguard / eslint / import-linter)>` | Loop | `<config>` | Upper layers importing infrastructure | — | — | No (permanent) |
| `scripts/check.sh` + CI job `check` | Loop | `scripts/check.sh`, `.github/workflows/` | Self-reported "should pass" on broken work | Agents stop before verifying | — | No (permanent) |
| Stop hook (`on-stop.sh`, cloud only) | Loop | `.claude/hooks/`, `.claude/settings.json` | Ending a session with failing checks | Agents skip the final check after long runs or compaction | Disable on a scratch branch; run 3 long tasks; count sessions ending red | When the model reliably runs checks unprompted |
| `permissions.deny` (secrets, irreversible git/gh, check files) | Harness (wall) | `.claude/settings.json` | Leaked secrets, lost work, self-edited checks | — (irreversible actions) | — | No (permanent) |
| `permissions.ask` (migrations, manifests) | Harness / Graph | `.claude/settings.json` | Unapproved schema or dependency changes | — | — | No (permanent) |
| CODEOWNERS + branch protection | Graph | `.github/CODEOWNERS`, GitHub settings | Merging changes to what decides "pass" | — | — | No (permanent) |
| `reviewer` subagent (`model: inherit`, read-only) | Graph (L2 judge) | `.agents/agents/reviewer.md` | Self-review blind spots, caller regressions, weakened tests | Authors grade their own work leniently | Compare defects caught on 10 Cleanup-undo PRs with and without it | Unlikely |
| `explorer` subagent (fast tier: `haiku` / `Gemini Helium (Medium)`, opt-in) | Harness / Graph | `.agents/agents/explorer.md` | Raw search output filling the main context | Context window size and cost | Run 3 broad searches inline; compare context used and answer quality | When context is no longer the bottleneck |
| `designer` subagent (opt-in) | Graph (design gate) | `.agents/agents/designer.md`, `Paper file:` in `AGENTS.md` | UI drift from Paper, loose tokens | Agents invent styles without a design reference | Ship 3 UI changes without it; count drift found in review | When drift stops appearing |
| `editor` subagent (explicit only, opt-in) | Graph (doc audit) | `.agents/agents/editor.md` | Stale or wrong comments and docs | Docs drift silently from code | — (on demand) | Keep while used |
| `PostToolUse` scoped hook (`< 3s`, opt-in) | Loop (early sensor) | `.agents/hooks/post-edit-check.sh` | Slow feedback on local regressions | Long loops before the agent notices a break | Disable; compare repair attempts per task | When it adds noise or no speed |
| `<Prose rule in AGENTS.md>` | Harness | `AGENTS.md` | `<observed failure>` | `<model behavior it corrects>` | Remove on a scratch branch; rerun the regression evals | `<yes/no + date checked>` |
| `docs/decisions.md` + local `PROGRESS.md` | Harness (memory) | `docs/`, `.gitignore` | Relitigating ADRs, retrying dead ends | No memory across sessions | — | No |

---

## Filing Lessons in the Right Layer

When an agent repeats the same class of mistake, fix the owning layer instead of adding emphasis to prompt prose:

- **Couldn't see or safely run something** → **harness** (tool, doc, permission wall, or `PROGRESS.md`).
- **Claimed "done" without proof or spun on the same error** → **loop** (failing test first, `check.sh`, Stop hook, stall exit).
- **Self-graded a high-impact change** → **graph** (independent reviewer, undo-price gate, CODEOWNERS).

Add a registry row in the same change.

---

## Decay Check (On Major Model Upgrades)

1. Run the regression evals (if any) on the new model to get a baseline.
2. Pick **one** removable row at a time. Remove it on a scratch branch and run the "How to test removal" procedure.
3. Same or better → delete it and its row. Worse → keep it and update the row with the date and result.
4. Never remove the rows marked permanent: they are cheap, deterministic, and protect against irreversible mistakes regardless of model strength.
