---
name: conventional-commit
description: 'Prompt and workflow for generating conventional commit messages using a structured XML format. Guides users to create standardized, descriptive commit messages in line with the Conventional Commits specification, including instructions, examples, and validation.'
---

### Instructions

```xml
	<description>This file contains a prompt template for generating conventional commit messages. It provides instructions, examples, and formatting guidelines to help users write standardized, descriptive commit messages in accordance with the Conventional Commits specification.</description>
```

### Workflow

**Follow these steps:**

1. Run `git status` to review changed files.
2. Run `git diff` or `git diff --cached` to inspect changes.
3. Draft the commit message using the structure below. Stop here unless the user explicitly requested or approved committing these changes for this task. Invoking this skill, requesting a branch, or passing review is not authorization.
4. With authorization, stage only the requested changes. If that would include unrelated staged work, stop before staging and preserve the index.
5. Verify the staged diff matches the approved scope, then commit:

```bash
git commit -m "type(scope): description"
```

6. Report the local commit. Do not push or merge without separate authorization.

### Commit Message Structure

```xml
<commit-message>
	<type>feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert</type>
	<scope>()</scope>
	<description>A short, imperative summary of the change</description>
	<body>(optional: more detailed explanation)</body>
	<footer>(optional: e.g. BREAKING CHANGE: details, or issue references)</footer>
</commit-message>
```

### Examples

```xml
<examples>
	<example>feat(parser): add ability to parse arrays</example>
	<example>fix(ui): correct button alignment</example>
	<example>docs: update README with usage instructions</example>
	<example>refactor: improve performance of data processing</example>
	<example>chore: update dependencies</example>
	<example>feat!: send email on registration (BREAKING CHANGE: email service required)</example>
</examples>
```

### Validation

```xml
<validation>
	<type>Must be one of the allowed types. See <reference>https://www.conventionalcommits.org/en/v1.0.0/#specification</reference></type>
	<scope>Optional, but recommended for clarity.</scope>
	<description>Required. Use the imperative mood (e.g., "add", not "added").</description>
	<body>Optional. Use for additional context.</body>
	<footer>Use for breaking changes or issue references.</footer>
</validation>
```

### Risk Rating

Prefix every commit description with `[Low]`, `[Medium]`, or `[High]` to signal how dangerous the PR change is (blast radius, reversibility, and impact on users/data).

- `[Low]` — docs, comments, tests, isolated non-breaking tweaks.
- `[Medium]` — behavior or logic changes with limited blast radius.
- `[High]` — breaking changes, migrations, security/auth, infra, or data-loss risk.

Example: `[High] feat(auth): rotate signing keys on login`

### Final Step

```xml
<final-step>
	<cmd>git commit -m "type(scope): description"</cmd>
	<note>Run only after the authorization and staged-diff checks above. Include body and footer if needed.</note>
</final-step>
```
