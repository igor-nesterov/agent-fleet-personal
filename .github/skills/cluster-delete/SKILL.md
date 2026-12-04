---
name: cluster-delete
description: 'Remove a cluster from repository configuration, deployment pipelines, or infrastructure definitions. Repository resource checklist only; not live Azure resource or tenant deletion.'
---

# Delete Cluster

## Scope and identity

- Repository configuration only; no live Azure deletion, certificate rotation, pipeline execution, or tenant deletion.
- Confirm the target, retirement evidence, environment, ownership, and authorized repository scope before proposing edits.
- Resolve the cluster name and deployment aliases from repository mappings, not casing or region abbreviations. Keep active clusters sharing a region or subscription intact.
- Before removing configuration, capture resolved subscription IDs and the source locations that associate them with the target. Never report an unresolved placeholder as a GUID or guess a value.

## Resource checklist

| Resource / source | Repository-only checklist |
| --- | --- |
| Infrastructure, application, and metadata pipelines | Remove target stages and referencing edges; preserve surviving ordering, dependencies, conditions, and gates. |
| Deployment definitions, models, and parameters | Trace references from each pipeline through templates to parameters. Remove only exclusively owned artifacts; preserve shared configuration and inherited dependencies. |
| Application settings | Classify storage, routing, and metadata references by ownership. |
| Maintenance scripts | Update stale target references; retain entries serving other clusters. Do not execute maintenance. |
| Health checks and monitors | Reconcile topology expectations, fixture keys, threshold mappings, and tests. Derive counts from active consumers; preserve coverage of surviving clusters. |
| Documentation | Sync derived counts and source mappings. Label earlier observations as historical, not authorization for live deletion. |

## Whole-repository search and completion

- Search contents and filenames across pipelines, source, scripts, tests, and docs. Include discovered aliases, region spellings, stage IDs, resource/subscription IDs, URLs, and storage endpoints.
- Classify every remaining hit: active target dependency, shared/other active cluster, historical evidence, or unrelated match.
- Remove target-owned active dependencies only; explain retained shared/history hits. Region-only matches are not deletion authority.
- Completion: no active target stages/edges, dangling artifact chains, or undeployed-cluster calibration keys; reconcile tests/docs.
- Check scoped diff whitespace, link casing, artifact references, and stage graph consistency; record validation limits explicitly. Static checks do not prove a successful deployment.

## Final response handoff

- Include the cluster name, resolved subscription ID(s), and captured source locations; explicitly report missing, unresolved, or ambiguous evidence.
- Include the resource group and cluster resource ID or target-specific Azure Portal link when identifiable from repository evidence.
- Subscription IDs are navigation context, not authorization to delete a subscription or cluster. Any manual Azure Portal cleanup requires separate authorization and remains outside this repository-only skill.
