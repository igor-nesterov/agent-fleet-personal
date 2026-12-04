# Agents Fleet

```text
        ___     _____ _         _
       /   |   / ___/| |       / /___  ___  ___  ___
      / /| |  / /_   | |      / / __ \/ _ \/ _ \/ __/
     / ___ | / __/   | |     / / /_/ /  __/  __/ /_
    /_/  |_|/_/      |_|____/ /\____/\___/\___/\__/
                       /_____/

         A G E N T S   F L E E T
```

**Your AI team. Assembled.**

A curated set of GitHub Copilot agents, skills, and instructions —
designed to feel like they were always part of your repo.

---

## Beautifully organized

| | |
| --- | --- |
| `agents/` | Custom agent definitions. One Markdown file per agent. |
| `hooks/` | Copilot lifecycle hooks for cross-model subagent compatibility and guardrails. |
| `skills/` | Agent skills. One folder per skill, each with a `SKILL.md`. |
| `copilot-instructions.md` | Repository-wide Copilot guidance. |

---

## Meet the fleet

Each agent is a single Markdown file with a YAML front matter header —
a name, a description, and the instructions that shape how it thinks.

| Agent | What it does |
| --- | --- |
| **TeamLead** | Orchestrates planning, implementation, and specialist verification across the fleet. |
| **analyst** | Turns an objective into a DAG execution plan: task decomposition, wave scheduling, agent assignment, risk analysis. |
| **codebase-researcher** | Explores codebase patterns, dependencies, and architecture using cost-controlled research modes. |
| **devils-advocate** | The challenge function. Attacks assumptions, hunts edge cases, calls out over-engineering and logic gaps. |
| **dotnet-lead** | Head of the .NET/C# department. Decomposes slices and blends work across 4 senior C# specialists (`senior-csharp-architect`, `senior-csharp-developer`, `senior-csharp-integrator`, `senior-csharp-sdet`). |
| **senior-csharp-architect** | Internal C# architect: complex core .NET implementation and final code/test synthesis. |
| **senior-csharp-developer** | Internal C# developer: parallel non-overlapping slices and independent candidate implementation. |
| **senior-csharp-integrator** | Internal C# integration engineer: DTOs, DI wiring, configuration plumbing, mechanical edits, and temporary worktree ops. |
| **senior-csharp-sdet** | Internal C# SDET: adversarial CRAP/duplication/mutation/UML audit and unit-test edge-case breaker. |
| **code-quality-engineer** | Removes dead code, reduces complexity and duplication, and improves naming without changing behavior. |
| **independent-reviewer** | Brutally honest independent review of C# code and new NuGet dependencies. Only wakes up for C#/NuGet changes. |
| **application-security-engineer** | Reviews source trust, sensitive data handling, destination isolation, contracts, and plan coverage. |
| **diagnostics-engineer** | Root-cause analysis for .NET and Azure — stack traces, regression bisection, repro. Diagnoses only; never patches. |
| **technical-writer** | Produces technical documentation, README files, API docs, diagrams, and walkthroughs. |
| **devops-engineer** | Infrastructure and deployment: Bicep, rollouts, environments, pipelines. |
| **release-engineer** | Takes a merged commit to a safely deployed release. Repeatable, auditable, low-risk. |
| **test-engineer** | Independent behavioral verification. Runs targeted tests and edits tests or fixtures only. |
| **performance-engineer** | Reproducible benchmarks and measurement-backed analysis. No production edits or unauthorized prod load. |
| **Monitorist** | Authors, validates, and troubleshoots Azure Monitor alert rules, templates, and thresholds. |
| **communication-manager** | Sends authorized Microsoft Teams messages through WorkIQ. |

**How they work together.** `TeamLead` receives the objective and asks
`analyst` for a plan. `codebase-researcher` gathers context and
`devils-advocate` pressure-tests assumptions. Specialists then execute their
slice — for `.NET` code, `TeamLead` delegates a single atomic task to
`dotnet-lead`, which loads [`csharp-divergence`](skills/csharp-divergence/SKILL.md)
to slice, challenge, and blend work across its 4 multi-model C# workers
(enforced by `.github/hooks/dotnet-lead-guard.ps1`) and returns one verified
implementation for downstream review and release gates.

Run `pwsh -NoProfile -File .github\skills\csharp-divergence\tests\Test-DepartmentEvidence.ps1`
from the repository root to check the candidate seals and test-evidence decisions.
These offline fixtures do not run a live agent session.

## On-demand skills

| Skill | When it loads |
| --- | --- |
| [`csharp-divergence`](skills/csharp-divergence/SKILL.md) | `dotnet-lead` before routing, slicing, challenging, or blending .NET implementation work across its 4 internal workers. |
| [`dotnet-engineering`](skills/dotnet-engineering/SKILL.md) | All 4 internal C# workers before writing, refactoring, or testing .NET code. |
| [`dotnet-architecture`](skills/dotnet-architecture/SKILL.md) | `dotnet-lead`, C# workers, `analyst`, `devils-advocate`, and `independent-reviewer` when designing or reviewing .NET architecture, boundaries, or modernization. |
| [`csharp-best-practices`](skills/csharp-best-practices/SKILL.md) | C# workers before writing, refactoring, or reviewing any C# code. |

**Make your own.** Drop a new `<name>.agent.md` into `agents/` with a
`name` and `description` in the front matter. It shows up automatically.

---

## Optional integrations

See [MCP setup](../README.md#mcp-setup) to connect WorkIQ, Azure, or your own Azure DevOps organization.

---

## Ready in seconds

Copy this folder into your repository for the agents, hooks, and skills.
Agents that call external services also need the corresponding integration.

```text
your-repo/
└── .github/
    ├── agents/
    ├── hooks/
    ├── skills/
    └── copilot-instructions.md
```

---

## Designed to be shared

Every agent is plain Markdown — readable, reviewable, and versioned
alongside your code. Fork it, extend it, make it yours.

*Crafted for GitHub Copilot.*
