# Stop Losing Table Metadata on CREATE OR REPLACE — `COPY = ( COMMENTS, TAGS, GRANTS )`

A hands-on Snowflake quickstart for the `COPY = ( … )` parameter of `CREATE TABLE`
(released Oct 27, 2026). One clause carries **comments, tags and grants** from the table
being replaced onto its replacement, so redeploys stop silently wiping governance metadata.

> Interactive guide: [`quickstart.html`](quickstart.html) ·
> Article: [`article/medium_article.md`](article/medium_article.md) ·
> Rollout plan: [`docs/production_plan.md`](docs/production_plan.md)

## The one-line change

```sql
CREATE OR REPLACE TABLE orders (
    order_id      NUMBER,
    order_total   NUMBER(12,2),
    order_channel VARCHAR COMMENT 'Sales channel the order arrived through'
) COPY = (COMMENTS, TAGS, GRANTS);
```

## Repository layout

| Path | Purpose |
|---|---|
| `sql/00_setup.sql` | Sandbox DB `COPY_DEMO_DB`, tag `PII`, role `COPY_DEMO_READER`, seed table |
| `sql/01_problem_without_copy.sql` | Shows a plain `CREATE OR REPLACE` dropping comments and grants |
| `sql/02_copy_comments_tags_grants.sql` | The headline example |
| `sql/03_ctas_like_clone.sql` | `COPY = (…)` with CTAS, `LIKE`, `CLONE`, and mixed with `COPY GRANTS` |
| `sql/04_precedence_and_matching.sql` | Comment precedence, empty strings, name+type matching, unnamed kinds |
| `sql/05_negative_cases.sql` | Statements that must fail |
| `sql/06_production_pattern.sql` | Metadata snapshot procedure + drift check around a redeploy |
| `sql/99_teardown.sql` | Drops everything |
| `tests/validate_carryover.sql` | 9 assertion queries (`TEST_NAME`, `PASSED`) |
| `tests/run_tests.py` | Runner: setup → assertions → negative cases → teardown |
| `docs/images/` | Medium article infographics (2400×1350, 16:9 PNG) + `generate_visuals.py` (needs `pymupdf`) |
| `.github/workflows/sql-tests.yml` | Optional CI (key-pair auth via GitHub secrets) |

## Quickstart

```bash
git clone https://github.com/satishkumarai/copy-metadata-carryover.git
cd copy-metadata-carryover
```

**Worksheet path:** run `sql/00_setup.sql` (set `<YOUR_WAREHOUSE>`), then `01` → `06`, then `99_teardown.sql`.

**Automated path:**

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r tests/requirements.txt
export SNOWFLAKE_CONNECTION_NAME=<your_connection>   # or ACCOUNT/USER/ROLE/WAREHOUSE + PRIVATE_KEY_PATH
python tests/run_tests.py
```

Requirements: a role that can `CREATE DATABASE`, `CREATE ROLE` and `CREATE TAG`
(tags need Enterprise Edition or higher). Use a sandbox account.

## Verified behaviour

Run on 2026-12-09 against a Snowflake account using `ACCOUNTADMIN`. Result: **11/11 passed**.

| Behaviour | Observed |
|---|---|
| Table + matching column comments carried | yes |
| New column keeps its inline comment | yes |
| Table-level and column-level tags carried | yes |
| `SELECT` grant carried (non-OWNERSHIP) | yes |
| Replaced comment beats inline `COMMENT =` | yes |
| Empty-string comment still wins | yes |
| Retyped / renamed column loses its comment | yes |
| `COPY = (COMMENTS)` alone drops grants | yes |
| CTAS, `LIKE`, `CLONE` forms accept the parameter | yes |
| `CREATE TABLE … LIKE`/`CLONE src COPY = (GRANTS)` (no OR REPLACE) | source table's grants copied (same as `COPY GRANTS`) |
| `CREATE TABLE … COPY = (COMMENTS)` (no OR REPLACE) | fails: `Invalid operation COPY without OR REPLACE.` |
| `CREATE OR ALTER TABLE … COPY = (…)` | fails with the same error |

## Gotchas

- **Name what you want.** `COPY = (COMMENTS)` does *not* keep grants. Use all three for redeploys.
- **You can't change a comment this way.** The old comment wins. Use `ALTER TABLE … SET COMMENT` after.
- **Streams still go stale.** `CREATE OR REPLACE` drops change history regardless of `COPY`.
- **Future grants:** with grant carry-over the table does not inherit schema future grants.

## Disclaimer

Educational content. Validate against your own Snowflake environment before production use.
Snowflake Chronicles is an independent publication, not affiliated with Snowflake Inc.

Created by [Satish Kumar](https://www.linkedin.com/in/satishkumar-snowflake/) ·
[Snowflake Chronicles](https://medium.com/@snowflakechronicles)
