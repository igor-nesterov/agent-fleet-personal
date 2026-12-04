---
name: csproj-file-editing
description: 'Create, edit, or refactor .csproj and MSBuild configuration (.props, .targets, Directory.Build.*, Directory.Packages.props), custom targets, and inline tasks. Use before changing project files, build properties, imports, items, dependencies, task implementations, or build validation. Not needed for ordinary C# source changes or running an unchanged build.'
---

# C# Project and MSBuild File Editing

## Scope and entry

Load before editing project or MSBuild configuration. Apply only relevant
sections; do not introduce a build framework or refactor unrelated files.
This skill does not change agent ownership, implementation authorization,
review requirements, or existing build/CI gates.

Guidance targets modern SDK-style .NET projects. First identify project
style, supported SDK/TFMs, build hosts, and repository conventions. Do not
apply SDK-specific assumptions to legacy projects or upgrade SDK, TFM,
language version, packages, or tools without task authorization.

## 1. Inspect before editing

- Read the affected project and relevant imports, nearest directory
  configuration, `global.json`, package management, and tool manifests.
- Trace where changed properties/items are first consumed and which
  projects, configurations, frameworks, and runtime identifiers are affected.
- Identify existing extension points, tasks, validators, and tests before
  adding logic. Prefer documented public SDK contracts over private targets.
- Preserve foreign edits, formatting, import order, and existing behavior
  outside the requested change. Do not modify installed SDK/MSBuild files.

## 2. Choose the simplest suitable mechanism

| Need | Starting point |
| --- | --- |
| Change supported build behavior | Documented property or item |
| Supported file/build operation | Existing MSBuild task |
| Coordinate operations | Focused custom target |
| Shared overridable defaults | `Directory.Build.props` |
| Shared orchestration or late configuration | `Directory.Build.targets` or focused imported `.targets` |
| Small dependency-light operation | Inline task, when justified |
| Substantial build-specific logic | Compiled task with explicit inputs/outputs |
| Fixture/application assertions | Ordinary tests, if execution contract permits |

- Keep project identity, frameworks, dependencies, items, and small
  project-specific targets in `.csproj`.
- Use `.props` for early defaults/declarations and `.targets` for
  orchestration, task registration, and dependent configuration.
- Extract genuinely shared configuration, not arbitrary XML fragments.
  Keep meaningful responsibility boundaries; avoid speculative files.
- Put substantial algorithms, parsing, and validation in independently
  testable ordinary code. Moving CDATA to `.targets` alone does not do this.
- Document reusable imports' configurable properties, required items,
  outputs, and extension points. Use distinctive names to avoid collisions;
  underscore prefixes indicate convention, not access control.

## 3. Preserve evaluation and import semantics

- Evaluation precedes target execution. Set values before first consumption.
  Already-evaluated derived properties do not recompute when inputs change.
- Use conditional defaults so consumers can override:

  ```xml
  <PropertyGroup>
    <RepositoryBuildLabel Condition="'$(RepositoryBuildLabel)' == ''">local</RepositoryBuildLabel>
  </PropertyGroup>
  ```

- Compute dependent properties after their inputs receive intended values.
  A late `.targets` assignment cannot fix an earlier consumer.
- Command-line properties are normally global and can propagate to project
  references; ordinary later assignments do not normally override them.
- Use evaluation-time values for tooling/import consumers. Use target-time
  property/item groups only for execution-dependent values.
- `<Project Sdk="Microsoft.NET.Sdk">` imports SDK props before the body and
  SDK targets after it. Use explicit SDK imports only when placement requires
  them, replacing the `Sdk` attribute rather than duplicating imports.
- Actual import position controls behavior, not filename extension.
  Never blindly alphabetize imports or property assignments.
- Directory build files are discovered upward from each project, not the
  solution. Discovery normally stops at the nearest match. Explicitly import
  parents when inheritance is needed, without recursive self-imports.
- `Directory.Build.props` is early through `Microsoft.Common.props`;
  `Directory.Build.targets` is later through `Microsoft.Common.targets`,
  after NuGet package targets. Neither guarantees every SDK value exists.
- Anchor declaring-file-relative paths with `$(MSBuildThisFileDirectory)`.
  Match special filenames' case for case-sensitive systems.
- Shared configuration affects tests, tools, and task projects too.
  Narrow scope or add justified conditions for different project categories.
- Use documented directory import controls only when discovery is insufficient.
  Solution-level `.props`/`.targets` do not replace project-level files.
  `Directory.Build.rsp` command-line defaults need not apply in the IDE.
- Do not rewrite imports during a target expecting reevaluation.

## 4. Extend targets and items safely

- Give custom targets unique names; do not replace `Build`, `BeforeBuild`,
  or `AfterBuild`. Attach through `BeforeTargets`/`AfterTargets`.
- Declare prerequisites with `DependsOnTargets`, including everything needed
  for direct invocation. `AfterTargets` is not a prerequisite declaration.
- Select hooks by input availability and output consumers, not name alone.
  Textual target order does not establish execution order.
- When extending documented `*DependsOn` properties, preserve existing
  values and assign where later imports will not overwrite the extension.
- Check per-project, per-framework, outer multitargeting, and design-time
  execution. Avoid expensive validation or side effects during IDE work.
- Use properties for scalars, items for collections, item transforms for
  source/output relationships, and built-in list-aware tasks over shell loops.
- Batch by metadata only when grouping is intended: batching is not
  necessarily once per file. Preserve useful output-item metadata.
- Use `ItemDefinitionGroup` for appropriate shared metadata defaults.
  Declare execution-dependent file lists after their files can exist.
- Avoid expensive repository-wide evaluation globs. Preserve SDK default
  source globs; use `Update` for metadata and `Remove` for exclusions rather
  than duplicate explicit `Compile` entries.
- Consider customizable item declarations in `.props` so consumers can
  `Remove`/`Update`. Property and item evaluation have distinct passes;
  they are not simply interleaved XML assignments.

## 5. Incrementality, outputs, and cleanup

- For file-producing targets, declare meaningful `Inputs`/`Outputs`, using
  one-to-one transforms where appropriate. Handle partial incremental runs.
- Track source/configuration/tool/expectation changes and input additions
  or deletions. Arbitrary property values are not automatically timestamp
  inputs. Timestamp checks do not prove complete semantic invalidation.
- Never invent output files or success stamps merely to suppress validation.
  A validator cache must account for fixtures, expectations, allowed outputs,
  and validator implementation.
- Ensure output items remain available when a producer is skipped.
- Generate into suitable intermediate/output directories, separated by
  project, configuration, framework, and runtime identifier as needed.
  Do not collapse outputs into shared absolute `OutDir` unintentionally.
- Track generated files through supported `FileWrites` timing/path behavior
  or focused cleanup targets. A separate `Clean` must work without item
  state left by a previous process.
- Delete only known generated artifacts. Validate cleanup paths; never
  delete broad directories through empty or unchecked properties.

## 6. Custom tasks and external inline source

- Prefer current `RoslynCodeTaskFactory` over older `CodeTaskFactory`.
  Keep inline tasks small; consider compilation overhead and dependencies.
- For substantial logic, use ordinary testable components with a thin task
  adapter. Do not create a task assembly merely to replace clear XML.
- Derive from `Microsoft.Build.Utilities.Task`, or `ToolTask` for executable
  wrappers. Mark required inputs `[Required]` and outputs `[Output]`.
- Use `ITaskItem`/`ITaskItem[]` when file metadata matters. Preserve metadata
  and use explicit contracts, not hidden global state.
- Ensure task assemblies/dependencies exist before invocation and support
  every required MSBuild host.
- Use MSBuild logging, not `Console.WriteLine`. Include relevant paths,
  parameters, expected/actual values, and actionable error context.
  Failed tasks log errors and return failure; successful tasks log no errors.
  Parsing/I/O errors must not become empty data or apparent success.

When externalizing an existing inline fragment, preserve execution contract:

```xml
<Code Type="Fragment"
      Language="cs"
      Source="$(MSBuildThisFileDirectory)build/ValidateSettings.cs" />
```

- Keep `ParameterGroup` and task-level `Using` declarations. Fragment source
  contains a method body, not a class or `Execute()` declaration.
- Set `Type` explicitly: `Source` defaults to `Class`. Class source needs a
  complete task class, parameter properties, and matching `UsingTask` name.
- If source beneath an SDK application must not compile into that application:

  ```xml
  <ItemGroup>
    <Compile Remove="build/ValidateSettings.cs" />
  </ItemGroup>
  ```

- Recheck declaring-file-relative paths after moves. External fragments
  remain factory-compiled inline tasks, not independently compiled components.

## 7. Reproducibility and dependency management

- Prefer project references for source-built projects and explicit package
  dependencies, respecting repository central package management.
- Avoid accidental GAC or machine-directory resolution. Necessary file
  references use stable repository-relative or restore-controlled paths.
- Declare prerequisites and versions through repository SDK/tool configuration.
  Do not globally install/change tools during ordinary builds or depend on
  arbitrary `PATH` contents. Prefer side-by-side prerequisites.
- Scope downloads/generated artifacts so cleanup cannot damage other repos.
  Preserve explicit dependencies and relevant-subset builds.
- Do not blindly disable `CopyLocal`, set all references' `Private=false`,
  override private copy targets, or recreate historical `dirs.proj` traversal.
  Preserve runtime and packaging behavior before optimizing copies.

## 8. Conditional validator refactoring

When refactoring an existing build-time validator, preserve its documented
contract; do not introduce new validation requirements into unrelated builds.

- Fixture assertions can move to ordinary tests only if required execution
  and failure gates remain intact. Build-required validation retains an
  MSBuild entry point, preferably a compiled task plus testable validator.
  External `Code Source` is an acceptable smaller refactor.
- Prefer a direct JSON API supported by the project/runtime over JSON-to-XML
  solely for convenience. Parser replacement must preserve comparisons.
- Check how the existing validator handles invalid input, missing values,
  JSON `null`, Boolean `false`, and string `"false"`.
- Preserve diagnostic context, useful aggregated failures, numeric comparison
  semantics, validation timing, and what failure blocks.
- Document which checks validate presence or shape and which use deep equality.
- Cover these guarantees with focused tests before implementation changes.

## 9. Verify affected behavior

1. Use repository build/test commands and supported hosts. Run the smallest
   checks covering changed behavior; XML parsing alone is insufficient.
2. When placement/import order is uncertain, inspect preprocessing:
   `dotnet msbuild .\path\MyProject.csproj -preprocess:expanded.xml`.
   This shows imported content, not an execution trace.
3. When execution/property/task behavior is uncertain, capture a binary log:
   `dotnet build .\path\MyProject.csproj -bl:build.binlog`.
4. As applicable, exercise clean build, no-change build, changed input,
   deleted input/output, direct target invocation, and separate `Clean`.
   Verify expected failures still fail and unrelated outputs survive cleanup.
5. Shared changes require representative affected app/test/tool/multitargeted
   projects. Check supported IDE/CI paths when behavior can differ.
6. If IDE state appears stale, save and reload affected projects/solution
   before attributing failure to MSBuild.
7. Keep diagnostic artifacts out of commits, clean up task-created diagnostics,
   and treat expanded projects/binlogs as sensitive before sharing.
8. Report exact checks/results and unverified paths; do not claim success
   from XML validity or an unrelated passing build.

## Sources and caveats

The 2009 articles provide architectural principles, not modern syntax,
reference-resolution defaults, or performance shortcuts. Validator architecture
and workflow safeguards above are engineering synthesis, not Microsoft mandates.

- [MSBuild best practices](https://learn.microsoft.com/en-us/visualstudio/msbuild/msbuild-best-practices)
- [Customize your build](https://learn.microsoft.com/en-us/visualstudio/msbuild/customize-your-build)
- [Customize by directory](https://learn.microsoft.com/en-us/visualstudio/msbuild/customize-by-directory)
- [Extend the build process](https://learn.microsoft.com/en-us/visualstudio/msbuild/how-to-extend-the-visual-studio-build-process)
- [Inline tasks](https://learn.microsoft.com/en-us/visualstudio/msbuild/msbuild-inline-tasks)
- [Reliable builds, part 1 (2009)](https://learn.microsoft.com/en-us/archive/msdn-magazine/2009/february/msbuild-best-practices-for-creating-reliable-builds-part-1)
- [Reliable builds, part 2 (2009)](https://learn.microsoft.com/en-us/archive/msdn-magazine/2009/march/msbuild-best-practices-for-creating-reliable-builds-part-2)
- [.NET reproducible builds](https://github.com/dotnet/reproducible-builds/blob/main/docs/Reproducible-MSBuild/README.md)
