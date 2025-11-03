// scripts/smoke_test.js
// Node >=12 (uses only core modules). Usage:
// TOKEN=<your_jwt> COMPANY_ID=<company_id> BASE_URL=http://localhost:5000 node scripts/smoke_test.js
const http = require('http');
const https = require('https');
const { URL } = require('url');
const BASE_URL = process.env.BASE_URL || 'http://localhost:5000';
const TOKEN = process.env.TOKEN || '';
const COMPANY_ID = process.env.COMPANY_ID || '';
if (!TOKEN || !COMPANY_ID) {
  console.warn('Warning: TOKEN or COMPANY_ID not provided. Some requests may fail.\nSet them via env vars: TOKEN=<jwt> COMPANY_ID=<id>');
}
function fetchJson(method, path, body = null, headers = {}) {
  return new Promise((resolve, reject) => {
    try {
      const url = new URL(path, BASE_URL);
      const lib = url.protocol === 'https:' ? https : http;
      const data = body ? JSON.stringify(body) : null;
      const defaultHeaders = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };
      if (TOKEN) defaultHeaders['Authorization'] = `Bearer ${TOKEN}`;
      if (COMPANY_ID) {
        defaultHeaders['company_id'] = COMPANY_ID;
        defaultHeaders['x-company-id'] = COMPANY_ID;
      }
      const opts = {
        method,
        hostname: url.hostname,
        port: url.port || (url.protocol === 'https:' ? 443 : 80),
        path: url.pathname + url.search,
        headers: { ...defaultHeaders, ...headers },
        timeout: 10000,
      };
      const req = lib.request(opts, (res) => {
        let raw = '';
        res.setEncoding('utf8');
        res.on('data', (chunk) => raw += chunk);
        res.on('end', () => {
          let parsed = raw;
          try { parsed = raw ? JSON.parse(raw) : null; } catch (e) {}
          resolve({ status: res.statusCode, body: parsed, raw });
        });
      });
      req.on('error', (err) => reject(err));
      req.on('timeout', () => {
        req.destroy();
        reject(new Error('Request timeout'));
      });
      if (data) req.write(data);
      req.end();
    } catch (err) {
      reject(err);
    }
  });
}
(async () => {
  console.log('BASE_URL:', BASE_URL);
  console.log('Starting smoke tests...\n');
  // 1) List bill-transactions
  try {
    console.log('1) GET /api/bill-transactions');
    const r1 = await fetchJson('GET', '/api/bill-transactions');
    console.log('  status:', r1.status);
    console.log('  body sample:', Array.isArray(r1.body) ? `array(${r1.body.length})` : typeof r1.body);
  } catch (e) {
    console.error('  error:', e.message || e);
  }
  // 2) Create a bill-transaction (may fail if referenced bills do not exist) — example payload
  try {
    console.log('\n2) POST /api/bill-transactions (example create)');
    const payload = {
      inter_trans_id: `SMOKE-${Date.now()}`,
      txn_type: 'purchase_to_sale', // or 'sale_to_purchase'
      date: new Date().toISOString(),
      payment_mode: 'cash',
      total_amount: 100.0,
      allocations: [
        // NOTE: Replace PCH-1 and SAL-2 with actual IDs in your DB for meaningful success
        { source_bill_type: 'purchase', source_bill_id: 'PCH-1', target_bill_type: 'sale', target_bill_id: 'SAL-2', adjusted_amount: 50.0 },
        { source_bill_type: 'purchase', source_bill_id: 'PCH-2', target_bill_type: 'sale', target_bill_id: 'SAL-2', adjusted_amount: 50.0 }
      ]
    };
    const r2 = await fetchJson('POST', '/api/bill-transactions', payload);
    console.log('  status:', r2.status);
    console.log('  body:', r2.body ? (r2.body.message || r2.body) : r2.raw);
  } catch (e) {
    console.error('  error:', e.message || e);
  }
  // 3) List open sale bills (used by UI allocate screen)
  try {
    console.log('\n3) GET /api/bill-transactions/bills/sale/open');
    const r3 = await fetchJson('GET', '/api/bill-transactions/bills/sale/open');
    console.log('  status:', r3.status);
    console.log('  body sample:', Array.isArray(r3.body) ? `array(${r3.body.length})` : typeof r3.body);
  } catch (e) {
    console.error('  error:', e.message || e);
  }
  // 4) (Optional legacy) List open sale bills via legacy route
  try {
    console.log('\n4) GET /api/transactions/bills/sale/open (legacy)');
    const r4 = await fetchJson('GET', '/api/transactions/bills/sale/open');
    console.log('  status:', r4.status);
    console.log('  body sample:', Array.isArray(r4.body) ? `array(${r4.body.length})` : typeof r4.body);
  } catch (e) {
    console.error('  error:', e.message || e);
  }

  console.log('\nSmoke tests finished.');
})();
