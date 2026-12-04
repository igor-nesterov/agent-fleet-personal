---
name: dotnet-architecture
description: Use when designing or reviewing .NET application architecture, boundaries, or modernization.
---

# .NET architecture references

Use these repositories as contextual references, not universal prescriptions.

## Choose a reference

| Situation | GitHub repository | Focus |
|---|---|---|
| Small app or MVP | ardalis/CleanArchitecture, MinimalClean/ | Vertical slices; enforced dependency boundaries |
| Domain-rich application | ardalis/CleanArchitecture | Core, UseCases, Infrastructure; inward dependencies |
| Enterprise SPA or API | jasontaylordev/CleanArchitecture | Application/domain separation; frontend integration |
| Conventional web monolith | NimblePros/eShopOnWeb | ApplicationCore, infrastructure, application workflows |
| Multiple business modules, one deployment | kgrzybek/modular-monolith-with-ddd | Module isolation, DDD, integration contracts |
| Independently deployed services | dotnet/eShop | Service boundaries, messaging, Aspire orchestration |

## Apply

1. Inspect the target application's framework, deployment needs, and existing conventions.
2. Choose the simplest suitable reference; inspect actual code, tests, and architectural documentation.
3. Preserve domain independence and explicit boundaries. Add CQRS, messaging, or event sourcing only when justified.
4. Adapt patterns; do not copy entire templates or assume sample code is production-ready.

## Select a version

Default to main; use master for modular-monolith-with-ddd.
For older targets, inspect release/8.0 (eShop), dotnet8
(eShopOnWeb), or net8.0 (Jason Taylor). Older Clean Architecture
branches can have different layers and endpoint styles.

Check README, global.json, project files, and implementation
differences before borrowing. Pin a tag or commit for reproducibility.
Never mix historical and current APIs blindly or copy obsolete dependencies.
