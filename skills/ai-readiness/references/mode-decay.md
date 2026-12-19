# Mode 3 — Triage & Model-Upgrade Decay Check

Read when an agent keeps making the same kind of mistake, after switching to a new model generation, or every quarter on an active repository.

Harnesses rot. Every rule, hook, skill, and check was added to cover a weakness in some past model or workflow; models improve, and the assumptions do not update themselves. The two halves of this mode are adding the right fix for a real failure and removing fixes that are no longer needed.

---

## 1. Triage: file each lesson in the layer that owns it

Fix a recurring mistake with a tool, sensor, wall, or gate in the owning layer. Adding emphasis or capitals to prompt prose does not change behavior reliably and costs context on every run. Use the symptom matrix in [checklist.md](./checklist.md#symptom--layer-triage-matrix) to find the layer, then:

| Failure observed | Permanent fix | Layer |
|---|---|---|
| Agent lacked visibility into logs, schema, or API behavior | A read-only inspection script or doc, linked from `AGENTS.md` | Harness (tools / map) |
| Search output or large files flooded the main context | Read-only `explorer` on a fast tier returning `<= 200`-word `file:line` summaries | Harness / Graph |
| Agent repeated a dead end from an earlier session | `PROGRESS.md` (active task) or `docs/decisions.md` (permanent) | Harness (memory) |
| Agent edited migrations, `.env`, generated files, or added dependencies | `permissions.deny` / `permissions.ask` | Harness (walls) |
| Agent violated package or layer boundaries | A boundary lint rule, proved red → green | Loop (sensor) |
| Agent claimed "fixed" without reproducing the bug | Failing test first + `scripts/check.sh` in CI | Loop (sensor) |
| Agent stopped with failing checks | Stop hook with `exit 2` and a retry cap | Loop (hook) |
| Agent looped on the same error | Stall exit (same error twice → stop) and a 3-attempt cap | Loop (exits) |
| Agent weakened tests or edited the check to pass | Edit-deny on tests and `check.sh`, CODEOWNERS, reviewer test-integrity check | Loop / Graph |
| Agent missed edge cases in shared or auth code | Read-only `reviewer` on cleanup-undo diffs | Graph (judge) |
| Trivial fix and risky migration got the same review | Undo-price gate tiers + risky paths in CODEOWNERS | Graph (gates) |

Every fix gets a row in `docs/agent-harness.md`: the failure, the limitation it works around, and how to test removing it.

### Mine reviews for recurring problems

Every few weeks, go through review comments and reverts on the last ~50 merged PRs (`gh pr list --state merged --limit 50`, `gh pr view <n> --comments`). For each problem that appeared at least twice and is not covered by CI or `REVIEW.md`, propose a test, a lint rule, or one `REVIEW.md` line, and let a human approve it. Record rejected approaches with their reason in `docs/decisions.md` so they are not proposed again.

---

## 2. Decay check (on model upgrades)

1. **Baseline.** Run the regression evals for the repo's skills and agents on the new model, if they exist (trigger prompts, non-trigger near misses, and capability cases; the `ai-setup` repo keeps its own under `evals/`), and run `/doctor prompt-audit` on the instruction files. Without a baseline you cannot tell whether a removal helped.
2. **Inventory.** Open `docs/agent-harness.md` and list `.agents/skills/`, `.agents/agents/`, `.agents/hooks/`, `.claude/settings.json`, and linter rules. For each item ask:
   - Which failure was it added for, and does that failure still happen on this model?
   - Is its dependency or tool still used? (Cross-check skills against `go.mod`, `package.json`, `pyproject.toml`, `Cargo.toml`.)
   - Does a pinned fast-tier model in a subagent (`model: haiku` or `model: Gemini Helium (Medium)`) still beat `inherit` on cost without hurting quality? Keep `reviewer` on `inherit`.
   - Is a `PostToolUse` hook still `< 3s` and quiet during multi-file refactors?
3. **Remove one component at a time.** On a scratch branch, remove or relax a single rule, hook, or skill, and run its "how to test removal" procedure (or 2–3 representative tasks plus the regression evals). Removing several at once makes it impossible to tell which one mattered.
   - Same or better → delete it and its registry row.
   - Worse → keep it and record the date and result in the registry.
4. **Never prune the cheap deterministic safety checks:** deny rules for secrets and irreversible commands, boundary linters, race and type checks, the CI gate, CODEOWNERS. They cost almost nothing and protect against mistakes you cannot take back, whatever the model.
5. **Sweep.** Ask the new model:
   > Read this project's harness, docs, and configs and identify anything broken, stale, inconsistent, or no longer needed. List findings with file references for review before changing anything.
