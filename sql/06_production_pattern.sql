-- =============================================================================
-- 06_production_pattern.sql — Metadata drift guard around a table redeploy
-- 1. snapshot metadata  2. redeploy with COPY = (...)  3. diff
-- =============================================================================
USE SCHEMA COPY_DEMO_DB.PUBLIC;

CREATE TABLE IF NOT EXISTS METADATA_SNAPSHOT (
    snapshot_id   VARCHAR,
    taken_at      TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
    table_name    VARCHAR,
    item_type     VARCHAR,   -- TABLE_COMMENT | COLUMN_COMMENT | TAG | GRANT
    item_key      VARCHAR,
    item_value    VARCHAR
) COMMENT = 'Before/after metadata for redeploy drift checks';

CREATE OR REPLACE PROCEDURE SNAPSHOT_METADATA(P_SNAPSHOT_ID VARCHAR, P_TABLE VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
  fqn VARCHAR DEFAULT 'COPY_DEMO_DB.PUBLIC.' || :P_TABLE;
BEGIN
  INSERT INTO METADATA_SNAPSHOT (snapshot_id, table_name, item_type, item_key, item_value)
    SELECT :P_SNAPSHOT_ID, table_name, 'TABLE_COMMENT', table_name, comment
    FROM INFORMATION_SCHEMA.TABLES WHERE table_schema = 'PUBLIC' AND table_name = :P_TABLE
    UNION ALL
    SELECT :P_SNAPSHOT_ID, table_name, 'COLUMN_COMMENT', column_name || ':' || data_type, comment
    FROM INFORMATION_SCHEMA.COLUMNS WHERE table_schema = 'PUBLIC' AND table_name = :P_TABLE
    UNION ALL
    SELECT :P_SNAPSHOT_ID, :P_TABLE, 'TAG', tag_name || COALESCE('@' || column_name, ''), tag_value
    FROM TABLE(INFORMATION_SCHEMA.TAG_REFERENCES_ALL_COLUMNS(:fqn, 'table'))
    WHERE level = 'COLUMN'   -- skip table tags inherited by every column
    UNION ALL
    SELECT :P_SNAPSHOT_ID, :P_TABLE, 'TAG', tag_name, tag_value
    FROM TABLE(INFORMATION_SCHEMA.TAG_REFERENCES(:fqn, 'table'))
    UNION ALL
    SELECT :P_SNAPSHOT_ID, table_name, 'GRANT', privilege_type || '->' || grantee, grantor
    FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES
    WHERE table_schema = 'PUBLIC' AND table_name = :P_TABLE AND privilege_type <> 'OWNERSHIP';
  RETURN 'snapshot ' || :P_SNAPSHOT_ID || ' taken for ' || :P_TABLE;
END;
$$;

-- Usage
CALL SNAPSHOT_METADATA('before_deploy_001', 'ORDERS');

CREATE OR REPLACE TABLE ORDERS (
    order_id      NUMBER,
    order_total   NUMBER(12,2),
    order_channel VARCHAR COMMENT 'Sales channel the order arrived through'
) COPY = (COMMENTS, TAGS, GRANTS);

CALL SNAPSHOT_METADATA('after_deploy_001', 'ORDERS');

-- Drift = anything present before that is missing or different after.
-- Grant grantor is ignored: Snowflake records the replacing role as grantor.
SELECT b.item_type, b.item_key, b.item_value AS before_value, a.item_value AS after_value
FROM METADATA_SNAPSHOT b
LEFT JOIN METADATA_SNAPSHOT a
  ON a.snapshot_id = 'after_deploy_001'
 AND a.table_name = b.table_name AND a.item_type = b.item_type AND a.item_key = b.item_key
WHERE b.snapshot_id = 'before_deploy_001'
  AND (a.item_key IS NULL OR (b.item_type <> 'GRANT' AND NOT EQUAL_NULL(a.item_value, b.item_value)));
-- Zero rows = no metadata lost. Fail the pipeline otherwise.
