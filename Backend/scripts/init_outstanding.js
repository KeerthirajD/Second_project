// scripts/init_outstanding.js
'use strict';
const mongoose = require('mongoose');
require('dotenv').config();
const Sale = require('../models/sale');       // adjust path if needed
const Purchase = require('../models/purchase'); // adjust path if needed
const MONGO = process.env.MONGO_URI_GLOBAL || process.env.MONGO_URI || 'mongodb://localhost:27017/yourdb';
(async () => {
  try {
    await mongoose.connect(MONGO, { useNewUrlParser: true, useUnifiedTopology: true });
    console.log('Connected to MongoDB for migration');
    // Sales
    const sRes = await Sale.updateMany(
      { $or: [{ outstanding_amount: { $exists: false } }, { outstanding_amount: null }] },
      [{ $set: { outstanding_amount: "$total_amount", status: { $cond: [{ $lte: ["$total_amount", 0] }, "settled", "open"] } } }]
    );
    console.log('Sales updated:', sRes.matchedCount, sRes.modifiedCount);
    // Purchases
    const pRes = await Purchase.updateMany(
      { $or: [{ outstanding_amount: { $exists: false } }, { outstanding_amount: null }] },
      [{ $set: { outstanding_amount: "$total_amount", status: { $cond: [{ $lte: ["$total_amount", 0] }, "settled", "open"] } } }]
    );
    console.log('Purchases updated:', pRes.matchedCount, pRes.modifiedCount);
    console.log('Migration complete');
    process.exit(0);
  } catch (err) {
    console.error('Migration error:', err && (err.stack || err.message || err));
    process.exit(1);
  }
})();
