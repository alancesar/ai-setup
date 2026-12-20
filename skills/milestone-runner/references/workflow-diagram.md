# Workflow Diagram

Read when you want the whole loop at a glance; `SKILL.md` already states every step in prose.

```mermaid
flowchart TD
    P0["Phase 0: Intake & Upfront Alignment"]
    P1A["Sync base branch & create feature branch"]
    P1B0["Implementer Phase A: done contract"]
    P1B["Implementer Phase B: implement (local commit)"]
    P1C{"Needs independent review gate?"}
    P1D["Spawn read-only Reviewer subagent"]
    P1E["Push branch, open PR & WAIT for user"]
    P1F{"User response"}
    P1G["Pull merge, delete branch & kill finished subagents"]
    P2["Phase 2: Closeout & Walkthrough"]

    P0 --> P1A --> P1B0 -->|"approved"| P1B --> P1C
    P1C -->|"No (docs/trivial)"| P1E
    P1C -->|"Yes (code/refactor/API/UI)"| P1D
    P1D -->|"CHANGES_REQUESTED (max 3)"| P1B
    P1D -->|"PASS"| P1E
    P1E --> P1F
    P1F -->|"Changes requested on PR"| P1B
    P1F -->|"Merged"| P1G
    P1G -->|"More issues"| P1A
    P1G -->|"Batch complete"| P2
```
