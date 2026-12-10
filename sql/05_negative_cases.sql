-- =============================================================================
-- 05_negative_cases.sql — Statements that MUST fail (run one at a time)
-- Observed error for both: "SQL compilation error: Invalid operation COPY without OR REPLACE."
-- =============================================================================
USE SCHEMA COPY_DEMO_DB.PUBLIC;

-- COMMENTS / TAGS require OR REPLACE
CREATE TABLE NEG_1 (a NUMBER) COPY = (COMMENTS);

-- CREATE OR ALTER TABLE does not support the parameter
CREATE OR ALTER TABLE NEG_2 (a NUMBER) COPY = (COMMENTS);
