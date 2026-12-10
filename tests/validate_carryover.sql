-- =============================================================================
-- tests/validate_carryover.sql — Self-contained assertions. Each query returns
-- one row: TEST_NAME, PASSED (BOOLEAN). Run after sql/00_setup.sql.
-- Executed by tests/run_tests.py, but it also runs fine in a worksheet.
-- =============================================================================
USE SCHEMA COPY_DEMO_DB.PUBLIC;

-- Fixture
CREATE OR REPLACE TABLE T_ORDERS (
    order_id    NUMBER       COMMENT 'pk',
    order_total NUMBER(12,2) COMMENT 'usd'
) COMMENT = 'orders';
ALTER TABLE T_ORDERS SET TAG PII = 'none';
ALTER TABLE T_ORDERS MODIFY COLUMN order_total SET TAG PII = 'financial';
GRANT SELECT ON TABLE T_ORDERS TO ROLE COPY_DEMO_READER;

CREATE OR REPLACE TABLE T_ORDERS (
    order_id      NUMBER,
    order_total   NUMBER(12,2),
    order_channel VARCHAR COMMENT 'inline'
) COMMENT = 'should be ignored' COPY = (COMMENTS, TAGS, GRANTS);

SELECT 'table_comment_carried' AS test_name,
       comment = 'orders' AS passed
FROM INFORMATION_SCHEMA.TABLES WHERE table_name = 'T_ORDERS';

SELECT 'column_comments_carried',
       COUNT_IF(column_name = 'ORDER_ID' AND comment = 'pk')
     + COUNT_IF(column_name = 'ORDER_TOTAL' AND comment = 'usd') = 2
FROM INFORMATION_SCHEMA.COLUMNS WHERE table_name = 'T_ORDERS';

SELECT 'new_column_keeps_inline_comment', comment = 'inline'
FROM INFORMATION_SCHEMA.COLUMNS WHERE table_name = 'T_ORDERS' AND column_name = 'ORDER_CHANNEL';

SELECT 'table_tag_carried', COUNT(*) = 1
FROM TABLE(INFORMATION_SCHEMA.TAG_REFERENCES('COPY_DEMO_DB.PUBLIC.T_ORDERS', 'table'))
WHERE tag_name = 'PII' AND tag_value = 'none';

SELECT 'column_tag_carried', COUNT(*) = 1
FROM TABLE(INFORMATION_SCHEMA.TAG_REFERENCES_ALL_COLUMNS('COPY_DEMO_DB.PUBLIC.T_ORDERS', 'table'))
WHERE level = 'COLUMN' AND column_name = 'ORDER_TOTAL' AND tag_value = 'financial';

SELECT 'grant_carried', COUNT(*) = 1
FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES
WHERE table_name = 'T_ORDERS' AND privilege_type = 'SELECT' AND grantee = 'COPY_DEMO_READER';

-- Retyped column must NOT receive a comment
CREATE OR REPLACE TABLE T_ORDERS (order_id VARCHAR, order_total NUMBER(12,2)) COPY = (COMMENTS, TAGS, GRANTS);

SELECT 'retyped_column_loses_comment', comment IS NULL
FROM INFORMATION_SCHEMA.COLUMNS WHERE table_name = 'T_ORDERS' AND column_name = 'ORDER_ID';

-- Only named kinds carry over
CREATE OR REPLACE TABLE T_ORDERS (order_id VARCHAR, order_total NUMBER(12,2)) COPY = (COMMENTS);

SELECT 'unnamed_kind_grants_dropped', COUNT(*) = 0
FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES
WHERE table_name = 'T_ORDERS' AND privilege_type = 'SELECT';

-- CTAS keeps governance
CREATE OR REPLACE TABLE T_CTAS (a NUMBER) COMMENT = 'ctas';
GRANT SELECT ON TABLE T_CTAS TO ROLE COPY_DEMO_READER;
CREATE OR REPLACE TABLE T_CTAS COPY = (COMMENTS, GRANTS) AS SELECT 1::NUMBER AS a;

SELECT 'ctas_comment_and_grant_carried',
       (SELECT comment FROM INFORMATION_SCHEMA.TABLES WHERE table_name = 'T_CTAS') = 'ctas'
   AND (SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES
         WHERE table_name = 'T_CTAS' AND privilege_type = 'SELECT') = 1;
