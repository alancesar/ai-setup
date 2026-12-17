# Architectural Decisions Log

Durable record of accepted architectural choices. Read this before proposing
structural refactors, new dependencies, or storage changes so past decisions are
not accidentally reversed.

| ID | Decision | Rationale |
|---|---|---|
| **ADR-01** | **<Decision title>** | <Concrete reason, trade-off accepted, and what alternative was rejected.> |
| **ADR-02** | **Canonical `.agents/` with symlinks into `.claude/`** | Skills (`.agents/skills/`), subagents (`.agents/agents/`), and hooks (`.agents/hooks/`) live canonically under `.agents/` and are symlinked into `.claude/` so all agent harnesses share one source of truth. |
