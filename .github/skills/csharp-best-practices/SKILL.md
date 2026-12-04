---
name: csharp-best-practices
description: 'Apply standing design rules when writing, refactoring, or reviewing any C# code. Check contract ownership, one-class-per-file layout, folder placement, and base class naming.'
---

# C# Best Practices

## Expose the contract, not implementation details

Callers express the behavior they want. The method, type, or module that
promises it owns the required checks, sequencing, setup, cleanup, and fallback.
Keep genuine caller-owned choices and failures that need caller action explicit.

Share a side-effect-free predicate when operations need the same decision, but
keep each operation's side effects with that operation. Don't add a forwarding
wrapper that leaves callers responsible for the same hidden requirements.

Review: Can the implementation change without callers changing, as long as
the contract holds? Can each independent operation work on its own?

## Give each top-level class its own file

Put each top-level class in `<ClassName>.cs`, even if it is an abstract base,
an internal class, a mock, or a one-line stub. Similar constructors are not
a reason to put independently maintained classes in the same file.

For a class designed primarily for inheritance, prefer a descriptive name
ending in `Base`, such as `TextFormatterBase` in `TextFormatterBase.cs`.
Follow the project's established naming convention if it differs.

Group classes with the same role in one folder within their project or
feature. First look for the folder that already holds that kind of class.
Reuse it if it exists; otherwise create one named for the role.

Consider a separate file even for a small auxiliary class. Keep it with its
owner only when it has no independent role and reading them together is
clearer (for example, a private nested comparer). Being short is not enough.

Review: Can you find a class by filename and change its behavior without
editing a file that also contains its peers?

## Examples

- [Aspire: keep emulator setup and fallback with their owners](references/aspire-emulators.md)
- [One class per file: a base class and its implementations](references/class-file-layout.md)

To add an example, put one Markdown file in `references/` and link it here under
Examples. Name the rule it illustrates and include real before/after snippets,
the rationale and trade-off, and a behavioral check reviewers can use.
