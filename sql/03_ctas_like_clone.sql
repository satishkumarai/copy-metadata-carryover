-- =============================================================================
-- 03_ctas_like_clone.sql — COPY = ( ... ) in CTAS, LIKE and CLONE forms
-- =============================================================================
USE SCHEMA COPY_DEMO_DB.PUBLIC;

-- Fresh target with metadata
CREATE OR REPLACE TABLE TARGET (a NUMBER COMMENT 'target col') COMMENT = 'target table';
ALTER TABLE TARGET SET TAG PII = 'x';
GRANT SELECT ON TABLE TARGET TO ROLE COPY_DEMO_READER;

-- Template / clone source
CREATE OR REPLACE TABLE TEMPLATE_SRC (a NUMBER COMMENT 'template col') COMMENT = 'template table';

-- 1) CTAS: rebuild data, keep governance
CREATE OR REPLACE TABLE TARGET COPY = (COMMENTS, TAGS, GRANTS)
AS SELECT 1::NUMBER AS a;

-- 2) LIKE: new empty structure, keep governance
CREATE OR REPLACE TABLE TARGET LIKE TEMPLATE_SRC COPY = (COMMENTS, TAGS, GRANTS);

-- 3) CLONE: mixing the legacy COPY GRANTS keyword with the new parameter is allowed
CREATE OR REPLACE TABLE TARGET CLONE TEMPLATE_SRC COPY GRANTS COPY = (COMMENTS, TAGS);

-- Observed: 1 SELECT grant, 1 tag, comment 'target table' (replaced table wins over
-- the CLONE/LIKE source comment)
SELECT
  (SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES WHERE table_name = 'TARGET' AND privilege_type = 'SELECT') AS select_grants,
  (SELECT COUNT(*) FROM TABLE(INFORMATION_SCHEMA.TAG_REFERENCES('COPY_DEMO_DB.PUBLIC.TARGET', 'table')))           AS tags,
  (SELECT comment  FROM INFORMATION_SCHEMA.TABLES WHERE table_name = 'TARGET')                                     AS table_comment;
