// server.js
'use strict';

const express = require('express');
const cors = require('cors');
const dotenv = require('dotenv');
const mongoose = require('mongoose');
const morgan = require('morgan');
dotenv.config();
const authRoutes = require('./routes/authRoutes');
const companyRoutes = require('./routes/companyRoutes');
const productRoutes = require('./routes/productRoutes');
const salesRoutes = require('./routes/salesRoutes');
const companyUserRoutes = require('./routes/companyUserRoutes');
const billTransactionsRoutes = require('./routes/billTransactionsRoutes');
const purchaseRoutes = require('./routes/purchaseRoutes');
const dashboardRoutes = require('./routes/dashboardRoutes');
const transactionsRoutes = require('./routes/transactionsRoutes');
const app = express();
// ---------- MIDDLEWARE ----------
// CORS setup - allow origins from env var, else open (dev-friendly)
// Set CORS_ORIGINS in .env as comma-separated list for production
// Example: CORS_ORIGINS=http://example.com,http://another.com
const CORS_ORIGINS = (process.env.CORS_ORIGINS || '').split(',').map(s => s.trim()).filter(Boolean);
if (CORS_ORIGINS.length > 0) {
  app.use(cors({ origin: CORS_ORIGINS }));
} else {
  // dev-friendly fallback (open) — set CORS_ORIGINS in .env for production
  app.use(cors());
}
app.use(morgan('dev'));
// parse JSON with larger size (adjust if you need more)
app.use(express.json({ limit: '4mb' }));
// parse URL-encoded bodies (forms)
app.use(express.urlencoded({ extended: true, limit: '2mb' }));
// Add a small middleware to ensure CORS responses include headers your frontend may send
// (Authorization, company_id, x-company-id, Content-Type). This won’t override the main cors()
// configuration but helps browser preflight succeed when using custom headers.
app.use((req, res, next) => {
  res.header('Access-Control-Allow-Headers', 'Content-Type, Authorization, company_id, x-company-id, Accept');
  res.header('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS');
  // short-circuit OPTIONS preflight
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});
// temporary debug logger - prints method and path for every request
// --- put this after app.use(express.json()); ---
app.use((req, res, next) => {
  try {
    // raw incoming url and headers for debugging
    const raw = req.originalUrl || req.url || '';
    console.log('INCOMING ->', req.method, raw);
    // show char codes for the URL to detect stray newline (10) or carriage return (13)
    console.log('URL chars:', raw.split('').map(c => c.charCodeAt(0)));
    // If a literal "%0A" is present (percent-encoded newline) or raw contains newline, sanitize it
    const sanitized = raw.replace(/%0A/g, '').replace(/\r/g, '').replace(/\n/g, '');
    if (sanitized !== raw) {
      console.log(`Sanitized URL -> ${sanitized} (was: ${raw})`);
      // rewrite req.url and req.originalUrl so Express matches correct route
      req.url = sanitized;
      req.originalUrl = sanitized;
    }
  } catch (err) {
    // don't let debug logging crash the app
    console.warn('Debug middleware error:', err && (err.message || err));
  }
  next();
});
// ---------- ENV CHECK ----------
const requiredEnvVars = ['MONGO_URI_GLOBAL', 'JWT_SECRET', 'MONGO_URI_COMPANY_PREFIX'];
const missing = requiredEnvVars.filter(k => !process.env[k]);
if (missing.length) {
  console.error('Missing required env vars:', missing.join(', '));
  process.exit(1);
}
// ---------- GLOBAL DB CONNECTION ----------
const MONGO_URI_GLOBAL = process.env.MONGO_URI_GLOBAL;
(async () => {
  try {
    await mongoose.connect(MONGO_URI_GLOBAL, { useNewUrlParser: true, useUnifiedTopology: true });
    console.log('Connected to Global MongoDB');
  } catch (err) {
    console.error('MongoDB connection error (global):', err.message || err);
    process.exit(1);
  }
})();
// ---------- ROUTES ----------
app.use('/api/auth', authRoutes);
app.use('/api/companies', companyRoutes);
app.use('/api/products', productRoutes);
app.use('/api/sales', salesRoutes);
app.use('/api/company-users', companyUserRoutes);
app.use('/api/bill-transactions', billTransactionsRoutes);
app.use('/api/purchases', purchaseRoutes);
app.use('/api/dashboard', dashboardRoutes);
app.use('/api/transactions', transactionsRoutes);
app.use('/api/customers', require('./routes/customers'));
app.use('/api/vendors', require('./routes/vendors'));
app.use('/api/payments', require('./routes/payments'));
// ---------- DEBUG (dev only) ----------
if (process.env.NODE_ENV !== 'production') {
  app.get('/api/debug/headers', (req, res) => {
    console.log('Received headers (debug):', req.headers);
    res.json({
      company_id: req.headers['company_id'] || req.headers['x-company-id'] || null,
      authorization: req.headers['authorization'] || null,
      allHeaders: req.headers,
    });
  });
}
// ---------- 404 handler (put before error handler) ----------
app.use('*', (req, res) => {
  res.status(404).json({ error: 'Route not found' });
});
// ---------- Error handler (must be last) ----------
app.use((err, req, res, next) => {
  console.error('Unhandled error:', err && (err.stack || err.message || err));
  res.status(500).json({
    error: process.env.NODE_ENV === 'production' ? 'Internal server error' : (err && err.message) || 'Unexpected error'
  });
});
// ---------- START SERVER ----------
const PORT = process.env.PORT || 5000;
app.listen(PORT, () => {
  console.log(`✅ Server running on http://localhost:${PORT}`);
});
