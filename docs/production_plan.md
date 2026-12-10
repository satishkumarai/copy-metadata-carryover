# Production Implementation Plan — Adopting `COPY = ( COMMENTS, TAGS, GRANTS )`

**Goal:** no table redeploy can silently remove comments, tags or grants.
**Scope:** permanent and transient tables replaced by `CREATE OR REPLACE` (DDL scripts,
CTAS rebuilds, `LIKE`/`CLONE` refreshes, dbt table materializations, stored procedures).
**Out of scope:** `CREATE OR ALTER` / DCM `DEFINE TABLE` (the parameter is rejected there), views,
dynamic tables, other object types.

---

## Phase 0 — Baseline (read-only)

Find every statement that replaces tables, and every replace that has already lost metadata.

```sql
-- Who runs CREATE OR REPLACE TABLE, how often, and does it restate metadata?
SELECT user_name, role_name,
       COUNT(*)                                                   AS replaces,
       COUNT_IF(query_text ILIKE '%COPY GRANTS%'
             OR query_text ILIKE '%COPY = (%'
             OR query_text ILIKE '%COPY=(%')                      AS with_copy
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE start_time > DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND query_type IN ('CREATE_TABLE', 'CREATE_TABLE_AS_SELECT')
  AND query_text ILIKE 'CREATE OR REPLACE%TABLE%'
  AND execution_status = 'SUCCESS'
GROUP BY 1, 2
ORDER BY replaces DESC;
```

Outputs: a list of pipelines, service users and repos that own table replaces. Also note which
target tables carry tags (`ACCOUNT_USAGE.TAG_REFERENCES`) or grants to consumer roles.

## Phase 1 — Standard

| Situation | Clause |
|---|---|
| Redeploying a governed table (default) | `COPY = (COMMENTS, TAGS, GRANTS)` |
| Deliberately changing the table comment | `COPY = (TAGS, GRANTS)`, then `ALTER TABLE … SET COMMENT` |
| Deliberately resetting access | `COPY = (COMMENTS, TAGS)`, then explicit grants |
| Renaming or retyping a column | Same clause, then re-apply that column's comment and tags |
| Table relies on schema future grants instead of explicit grants | Omit `GRANTS`; future grants apply to the new table |
| Streams depend on the table | Prefer `ALTER TABLE` / `CREATE OR ALTER`; replace makes streams stale regardless |

Record this in your SQL style guide and PR template.

## Phase 2 — Guardrails

1. **Drift check**: deploy `sql/06_production_pattern.sql` (`SNAPSHOT_METADATA`) into a shared
   admin schema, parameterised for database/schema. Pipelines call it before and after
   each replace and fail if the diff returns rows.
2. **Static check in CI**: reject `CREATE OR REPLACE TABLE` without a `COPY = (` or `COPY GRANTS`
   clause (grep/sqlfluff rule) unless the file has an explicit `-- copy-exempt: <reason>` marker.
3. **Detective control**: a daily Snowflake Alert on `ACCOUNT_USAGE.QUERY_HISTORY` for replaces
   without a copy clause against tables that carry tags.

## Phase 3 — Rollout

| Step | Environment | Exit criteria |
|---|---|---|
| 1 | Dev | `tests/run_tests.py` 11/11 in your account; style guide merged |
| 2 | Test / CI | Drift check wired into 1–2 pilot pipelines; zero false positives for one week |
| 3 | Prod (pilot) | Pilot pipelines in prod; consumers see no access errors |
| 4 | Prod (all) | CI rule enforced; alert live; Phase 0 query shows `with_copy ≈ replaces` |

**Rollback:** the clause only adds metadata, so you roll it back by removing it. A wrong replace
can be recovered with Time Travel (`UNDROP TABLE` after renaming the replacement, or
`CREATE TABLE … CLONE … BEFORE (STATEMENT => '<query_id>')`). The statement is atomic: if carry-over
fails, the old table is left unchanged.

## Phase 4 — Operate

- **Monitoring:** drift-check failures, alert hits, and access-denied errors on replaced tables.
- **Ownership:** the platform team owns the procedure, CI rule and alert. Pipeline owners own their clauses.
- **Privileges:** no extra privileges are needed beyond those for the `CREATE OR REPLACE`.
  Note that `TAGS` carry-over doesn't require `APPLY` on the tag, so the deploying role
  can preserve classifications it couldn't set itself. Treat that as intended behaviour.
- **Grant audit nuance:** `SHOW GRANTS` lists the replacing role as the grantor of copied privileges,
  with a new timestamp. Audit queries must not treat that as a new grant.
- **Cost:** no extra compute is expected beyond the DDL itself (not measured). Each replace still
  keeps the old table in Time Travel/Fail-safe storage. That cost is unchanged.

## Known limitations

- Not supported in `CREATE OR ALTER TABLE` (verified: `Invalid operation COPY without OR REPLACE.`).
- Column metadata matches on name and data type. Renamed or retyped columns get nothing.
- Replaced-table comments always win, including empty strings.
- Streams on the table go stale after any replace.
- Masking and row access policies aren't one of the kinds this parameter carries, so they weren't
  tested here. Verify policy behaviour separately.
