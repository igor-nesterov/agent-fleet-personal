---
name: log-search
description: 'Search and correlate operational logs in Azure Data Explorer (Kusto). Use for recent events, stack traces, correlation IDs, version observations, error trends, and before/after deployment comparisons.'
argument-hint: '<question> [cluster/database/table] [UTC window] [scope filters] [deployment boundary]'
---

# Log Search

Use the Azure MCP Kusto tools or an available read-only Azure Data Explorer connection. Use only a cluster and database supplied by the caller or selected in their authenticated connection. If the target is missing or ambiguous, ask for it. Never assume a production target.

## Discover and query

1. Establish the question, output (sample rows or aggregate), UTC interval, and scope. For the selected target, consult the optional [Kusto catalog](./references/kusto-catalog.md). If its table or schema details are missing, stale, or incomplete, discover tables with `.show tables` and inspect `TableName | getschema` to find the timestamp and relevant fields. Do not guess column names or values.
2. Filter first by a half-open interval (`Timestamp >= startTime and Timestamp < endTime`, substituting the verified timestamp column) and the narrowest applicable service, environment, operation, or correlation ID. Expand the window only with the caller's agreement.
3. Use server-side `summarize`, `bin()`, and joins for counts and trends. To retrieve evidence, project only the necessary fields and use an explicit limit; sort by timestamp descending before taking the newest N.
4. For a trace or error pattern, use the resulting IDs and bounded interval to fetch representative messages or stacks. Never treat a limited sample as an exhaustive count.

## Interpret results

- **Versions:** Verify the field represents a product or build version, not an event schema version. Report first- and last-seen UTC for each observed value in the window. An observation does not establish a release history.
- **Before/after:** Use a caller-supplied or verified deployment boundary. Compare `[boundary - beforeDuration, boundary)` and `[boundary, boundary + afterDuration)` with identical tables, scope filters, and grouping. State the boundary source, durations, and coverage; report deltas only when comparable.
- **Categories and trends:** Use verified error codes or exception types, or document how a reproducible message signature was derived. Retain an `unknown` bucket; report per-bucket counts for trend questions.
- **Provenance:** Return the target, UTC interval, filters, query, and any sampling, throttling, or truncation. Distinguish no matching rows from missing access or incomplete coverage. Report observed relationships without asserting causation or recommending a release action.

Treat logs as sensitive. Do not commit raw rows, credentials, or exports. Do not mutate monitoring or service state.
