# Contributing

1. Fork and branch from `main`.
2. Keep every script runnable against `COPY_DEMO_DB` only; never touch other databases.
3. If you add behaviour, add an assertion to `tests/validate_carryover.sql`
   (one row: `TEST_NAME`, `PASSED`) or a negative case to `tests/run_tests.py`.
4. Run `python tests/run_tests.py` and paste the PASS/FAIL output in your PR.
5. Never commit credentials, private keys or account identifiers.
