---
name: cluster-rename
description: 'Placeholder for renaming cluster infrastructure definitions. Use when asked to rename a cluster in repository configuration or IaC; not live tenant operations. No executable procedure yet.'
---

# Rename Cluster

**Status: placeholder.** Scope: renaming cluster configuration and
correlated infrastructure references in the repository, not live tenant
operations.

Do not assume an in-place rename is supported, infer a migration
procedure, edit infrastructure, or run rename commands. Tell the
requester this runbook is not implemented; return `blocked` in
orchestrated mode.

## To Define

- Cluster type, old and new names, environment, and ownership.
- Configuration rename scope and compatibility constraints.
- Reference inventory and ordered changes across dependent artifacts.
- Validation, rollback, and completion evidence.
