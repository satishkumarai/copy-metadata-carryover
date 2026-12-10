-- =============================================================================
-- 02_copy_comments_tags_grants.sql — Carry over everything in one clause
-- Run 00_setup.sql first.
-- =============================================================================
USE SCHEMA COPY_DEMO_DB.PUBLIC;

-- Add a new column; restate nothing else
CREATE OR REPLACE TABLE ORDERS (
    order_id      NUMBER,
    order_total   NUMBER(12,2),
    order_channel VARCHAR COMMENT 'Sales channel the order arrived through'
) COPY = (COMMENTS, TAGS, GRANTS);

-- Expected / observed:
--   table comment        -> 'One row per customer order'   (carried)
--   ORDER_ID, ORDER_TOTAL -> original comments              (name + type matched)
--   ORDER_CHANNEL        -> inline comment                  (no match in old table)
--   tag PII = 'none'                                         (carried)
--   SELECT -> COPY_DEMO_READER                               (carried)
SELECT 'table' AS item, comment AS value FROM INFORMATION_SCHEMA.TABLES WHERE table_name = 'ORDERS'
UNION ALL
SELECT 'column:' || column_name, comment FROM INFORMATION_SCHEMA.COLUMNS WHERE table_name = 'ORDERS'
UNION ALL
SELECT 'tag:' || tag_name, tag_value
FROM TABLE(INFORMATION_SCHEMA.TAG_REFERENCES('COPY_DEMO_DB.PUBLIC.ORDERS', 'table'))
UNION ALL
SELECT 'grant:' || privilege_type, grantee FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES
WHERE table_name = 'ORDERS' AND privilege_type <> 'OWNERSHIP';
