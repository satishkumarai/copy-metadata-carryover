-- =============================================================================
-- 04_precedence_and_matching.sql — The rules that surprise people
-- =============================================================================
USE SCHEMA COPY_DEMO_DB.PUBLIC;

-- Rule 1: the replaced table's comment beats your inline COMMENT
CREATE OR REPLACE TABLE P1 (a NUMBER) COMMENT = 'old comment';
CREATE OR REPLACE TABLE P1 (a NUMBER) COMMENT = 'new comment' COPY = (COMMENTS);
SELECT comment FROM INFORMATION_SCHEMA.TABLES WHERE table_name = 'P1';   -- 'old comment'
-- To actually change it: omit COMMENTS, or follow up with ALTER
ALTER TABLE P1 SET COMMENT = 'new comment';

-- Rule 2: an empty string counts as a comment and still wins
CREATE OR REPLACE TABLE P2 (a NUMBER) COMMENT = '';
CREATE OR REPLACE TABLE P2 (a NUMBER) COMMENT = 'new' COPY = (COMMENTS);
SELECT '[' || comment || ']' FROM INFORMATION_SCHEMA.TABLES WHERE table_name = 'P2';  -- '[]'

-- Rule 3: column comments match on name AND data type
CREATE OR REPLACE TABLE P3 (id NUMBER COMMENT 'id comment', amt NUMBER(12,2) COMMENT 'amt comment');
CREATE OR REPLACE TABLE P3 (id VARCHAR, amount NUMBER(12,2)) COPY = (COMMENTS);
SELECT column_name, data_type, comment FROM INFORMATION_SCHEMA.COLUMNS WHERE table_name = 'P3';
-- ID (retyped) -> NULL ; AMOUNT (renamed) -> NULL

-- Rule 4: you only get the kinds you name. COMMENTS alone drops grants and tags.
CREATE OR REPLACE TABLE P4 (a NUMBER);
GRANT SELECT ON TABLE P4 TO ROLE COPY_DEMO_READER;
CREATE OR REPLACE TABLE P4 (a NUMBER) COPY = (COMMENTS);
SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLE_PRIVILEGES
WHERE table_name = 'P4' AND privilege_type = 'SELECT';                    -- 0
