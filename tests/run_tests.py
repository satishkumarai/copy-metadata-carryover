"""Run the COPY = ( ... ) carry-over assertions against a Snowflake account.

Connection settings come from environment variables (never hard-code secrets):
  SNOWFLAKE_ACCOUNT, SNOWFLAKE_USER, SNOWFLAKE_ROLE, SNOWFLAKE_WAREHOUSE
  and either SNOWFLAKE_PRIVATE_KEY_PATH (key-pair, recommended)
  or SNOWFLAKE_CONNECTION_NAME (a named connection in connections.toml).

Usage:
  python tests/run_tests.py            # setup -> positive -> negative -> teardown
  python tests/run_tests.py --keep     # leave COPY_DEMO_DB in place for inspection
"""
import argparse
import os
import pathlib
import sys

import snowflake.connector

ROOT = pathlib.Path(__file__).resolve().parent.parent
NEGATIVE_CASES = {
    "copy_without_or_replace_fails":
        "CREATE TABLE COPY_DEMO_DB.PUBLIC.NEG_1 (a NUMBER) COPY = (COMMENTS)",
    "create_or_alter_rejects_copy":
        "CREATE OR ALTER TABLE COPY_DEMO_DB.PUBLIC.NEG_2 (a NUMBER) COPY = (COMMENTS)",
}


def connect():
    if os.getenv("SNOWFLAKE_CONNECTION_NAME"):
        return snowflake.connector.connect(connection_name=os.environ["SNOWFLAKE_CONNECTION_NAME"])
    params = dict(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        role=os.environ.get("SNOWFLAKE_ROLE"),
        warehouse=os.environ.get("SNOWFLAKE_WAREHOUSE"),
    )
    key_path = os.getenv("SNOWFLAKE_PRIVATE_KEY_PATH")
    if key_path:
        params.update(authenticator="SNOWFLAKE_JWT", private_key_file=key_path)
    return snowflake.connector.connect(**params)


def sql_file(name):
    text = (ROOT / name).read_text()
    # Setup's warehouse placeholder is supplied by the connection instead.
    return "\n".join(l for l in text.splitlines() if "<YOUR_WAREHOUSE>" not in l)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--keep", action="store_true")
    args = parser.parse_args()

    conn = connect()
    results = []
    try:
        conn.execute_string(sql_file("sql/00_setup.sql"))
        for cur in conn.execute_string(sql_file("tests/validate_carryover.sql")):
            row = cur.fetchone() if cur.description and len(cur.description) == 2 else None
            if row and isinstance(row[1], bool):
                results.append((row[0], row[1]))

        for name, stmt in NEGATIVE_CASES.items():
            try:
                conn.cursor().execute(stmt)
                results.append((name, False))
            except snowflake.connector.errors.ProgrammingError as exc:
                results.append((name, "without OR REPLACE" in str(exc)))
    finally:
        if not args.keep:
            conn.execute_string((ROOT / "sql/99_teardown.sql").read_text())
        conn.close()

    width = max(len(n) for n, _ in results)
    for name, passed in results:
        print(f"{name:<{width}}  {'PASS' if passed else 'FAIL'}")
    failed = [n for n, p in results if not p]
    print(f"\n{len(results) - len(failed)}/{len(results)} passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
