# Member 6: Reporting backend verification

## API contract

Both read-only endpoints use the existing authentication and admin/pharmacist role middleware.

- `GET /api/reports/sales?from=YYYY-MM-DD&to=YYYY-MM-DD`: inclusive business-timezone dates, at most 367 inclusive days and 10,000 rows. Returns rows plus transaction count and sales, paid and credit totals (decimal strings).
- `GET /api/reports/stock`: active medicines and active batches, including medicines with no batches. Returns physical and sellable quantities plus low-stock status and aggregate totals. Sellable quantities follow the existing FEFO and low-stock function's expiry-date rule (expiry date >= database CURRENT_DATE). Low stock means sellable quantity <= reorder level.
- Invalid dates or excess row counts return 400 rather than partial totals. Requests without authentication return 401.

## Verification

From `medixmart-backend`:

```sh
node --test tests/unit/report_routes.test.js
node tests/integration/run_reports_test.js
```

The isolated route-handler suite passed all six tests in a Node.js 22.16.0 environment on 2027-01-01. The suite mocks the database and middleware; it checks route registration and roles, date validation, exact cents, empty results, stock totals and limits.

The read-only HTTP/PostgreSQL integration script is committed but has not been executed. It requires installed npm dependencies, initialized local test database and an active seeded admin. Use test data, never a production database. No passwords or JWT secrets are included in this documentation. The full team regression suite, Flutter reports screen, CSV/Excel exports and UAT remain pending. Do not merge the draft until team review, feature-freeze approval and integration checks are complete.
