-- =============================================================================
-- 01_problem_without_copy.sql — The problem: CREATE OR REPLACE drops metadata
-- =============================================================================
USE SCHEMA COPY_DEMO_DB.PUBLIC;

CREATE OR REPLACE TABLE LOST_DEMO (a NUMBER COMMENT 'keep me') COMMENT = 'keep table';
GRANT SELECT ON TABLE LOST_DEMO TO ROLE COPY_DEMO_READER;

-- A typical redeploy that forgets to restate anything
CREATE OR REPLACE TABLE LOST_DEMO (a NUMBER);

-- Observed: table comment NULL, column comment NULL, 0 SELECT grants
SELECT
  (SELECT comment FROM INFORMATION_SCHEMA.TABLES  WHERE table_name = 'LOST_DEMO') AS table_comment,
  (SELECT comment FROM INFORMATION_SCHEMA.COLUMNS WHERE table_name = 'LOST_DEMO') AS column_comment,
  (SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES
    WHERE table_name = 'LOST_DEMO' AND privilege_type = 'SELECT')                 AS select_grants;
