const assert = require('node:assert/strict');
const request = require('supertest');
const jwt = require('jsonwebtoken');
const app = require('../../src/app');
const db = require('../../src/config/db');
const config = require('../../src/config/environment');

async function run() {
  // Use an existing seeded account in a local development database; no writes.
  const health = await request(app).get('/api/health');
  assert.equal(health.status, 200, 'A connected local database is required.');
  for (const endpoint of ['/api/reports/stock', '/api/reports/sales?from=2026-01-01&to=2026-01-01']) {
    const unauthenticated = await request(app).get(endpoint);
    assert.equal(unauthenticated.status, 401);
  }
  const { rows } = await db.query(
    "SELECT id, role, token_version FROM users WHERE is_active = TRUE AND role = 'admin' ORDER BY id LIMIT 1"
  );
  assert.ok(rows.length, 'Seed an active admin in the test database first.');
  const user = rows[0];
  const token = jwt.sign({ sub: user.id, role: user.role, token_version: user.token_version }, config.jwt.secret, { expiresIn: '5m' });
  const auth = (endpoint) => request(app).get(endpoint).set('Authorization', 'Bearer ' + token);
  const invalid = await auth('/api/reports/sales?from=2026-02-30&to=2026-03-01');
  assert.equal(invalid.status, 400);
  const invalidToken = await request(app).get('/api/reports/stock').set('Authorization', 'Bearer invalid');
  assert.equal(invalidToken.status, 401);

  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: config.business.timezone, year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(new Date());
  const value = type => parts.find(part => part.type === type).value;
  const day = [value('year'), value('month'), value('day')].join('-');
  const sales = await auth('/api/reports/sales?from=' + day + '&to=' + day);
  assert.equal(sales.status, 200);
  assert.equal(sales.body.success, true);
  const s = sales.body.data;
  assert.equal(s.totals.transactions, s.rows.length);
  for (const field of ['total_amount', 'paid_amount', 'credit_amount']) {
    const cents = s.rows.reduce((sum, row) => sum + Math.round(Number(row[field]) * 100), 0);
    assert.equal(s.totals[field], (cents / 100).toFixed(2));
  }
  const stock = await auth('/api/reports/stock');
  assert.equal(stock.status, 200);
  assert.equal(stock.body.success, true);
  const t = stock.body.data;
  assert.equal(t.totals.medicines, t.rows.length);
  for (const field of ['total_stock', 'sellable_stock']) {
    assert.equal(t.totals[field], t.rows.reduce((sum, row) => sum + row[field], 0));
  }
  for (const row of t.rows) {
    assert.ok(row.total_stock >= row.sellable_stock && row.sellable_stock >= 0);
    assert.equal(row.low_stock, row.sellable_stock <= row.reorder_level);
  }
  assert.equal(t.totals.low_stock, t.rows.filter(row => row.low_stock).length);
  console.log('[TEST] Reports HTTP and PostgreSQL checks passed.');
}
run().catch(err => { console.error('[TEST FAILED]', err.message); process.exitCode = 1; })
  .finally(() => db.closePool());
