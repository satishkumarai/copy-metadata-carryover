-- =============================================================================
-- 00_setup.sql — Sandbox for the COPY = ( ... ) quickstart
-- Creates an isolated database, a demo tag and a demo reader role.
-- Replace <YOUR_WAREHOUSE> and run with a role that can CREATE DATABASE and
-- CREATE ROLE (e.g. SYSADMIN + USERADMIN, or ACCOUNTADMIN in a sandbox account).
-- =============================================================================
USE WAREHOUSE <YOUR_WAREHOUSE>;

CREATE DATABASE IF NOT EXISTS COPY_DEMO_DB COMMENT = 'Quickstart: COPY = ( COMMENTS, TAGS, GRANTS )';
CREATE SCHEMA  IF NOT EXISTS COPY_DEMO_DB.PUBLIC;
USE SCHEMA COPY_DEMO_DB.PUBLIC;

-- Governance tag used to prove tag carry-over
CREATE TAG IF NOT EXISTS PII COMMENT = 'Demo classification tag';

-- Downstream consumer role used to prove grant carry-over
CREATE ROLE IF NOT EXISTS COPY_DEMO_READER;
GRANT USAGE ON DATABASE COPY_DEMO_DB TO ROLE COPY_DEMO_READER;
GRANT USAGE ON SCHEMA   COPY_DEMO_DB.PUBLIC TO ROLE COPY_DEMO_READER;

-- Seed table with comments, a tag and a grant
CREATE OR REPLACE TABLE ORDERS (
    order_id    NUMBER        COMMENT 'Primary key assigned by the order service',
    order_total NUMBER(12,2)  COMMENT 'Order total in USD'
) COMMENT = 'One row per customer order';

ALTER TABLE ORDERS SET TAG PII = 'none';
GRANT SELECT ON TABLE ORDERS TO ROLE COPY_DEMO_READER;
