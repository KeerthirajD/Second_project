// controllers/billTransactionsController.js
const { v4: uuidv4 } = require('uuid');
const getCompanyConnection = require('../utils/companyDbManager');
const getModels = require('../utils/modelLoader');

/**
 * Helper: get or register BillTransaction model on tenant connection.
 * Prefer the modelLoader output; fallback to requiring the model file and registering its schema.
 */
function getBillTransactionModel(conn) {
  if (!conn) throw new Error('Connection required');

  // Try loader first
  try {
    const models = getModels(conn) || {};
    if (models.BillTransaction) return models.BillTransaction;
  } catch (e) {
    console.warn('getBillTransactionModel: loader failed:', e && e.message);
  }

  // Fallback: require the billTransaction module and register its schema on tenant connection
  const bt = require('../models/billTransaction');
  const schema = (bt && bt.schema) || (bt && bt.model && bt.model.schema) || null;
  if (!schema) {
    throw new Error('BillTransaction schema not found in models/billTransaction');
  }

  if (conn.models && conn.models.BillTransaction) return conn.models.BillTransaction;

  try {
    return conn.model('BillTransaction', schema);
  } catch (e) {
    // concurrency fallback
    return (conn.models && conn.models.BillTransaction) ? conn.models.BillTransaction : conn.model('BillTransaction', schema);
  }
}

/**
 * findBill - robust finder: use loader to find Sale/Purchase models on tenant connection,
 * then search by sale_id/purchase_id, invoice_number, bill_number or _id.
 * Returns a Mongoose document (not lean) so caller can save().
 */
async function findBill(conn, billType, billId, companyId) {
  if (!billId) return null;
  const rawId = String(billId || '').trim();

  // Get models from loader (returns { Sale, Purchase, ... })
  const models = getModels(conn) || {};
  const Sale = models.Sale || (conn.models && conn.models.Sale);
  const Purchase = models.Purchase || (conn.models && conn.models.Purchase);

  let Model = null;
  if (billType === 'sale') Model = Sale;
  else if (billType === 'purchase') Model = Purchase;
  if (!Model) {
    console.warn(`findBill: No model for billType=${billType} on tenant connection`);
    return null;
  }

  // Try fields in order: sale_id/purchase_id, invoice_number/bill_number, _id
  const idField = billType === 'sale' ? 'sale_id' : 'purchase_id';

  // Use non-lean docs so caller can save()
  let doc = await Model.findOne({ [idField]: rawId, company_id: companyId });
  if (doc) return doc;

  doc = await Model.findOne({ company_id: companyId, $or: [{ invoice_number: rawId }, { bill_number: rawId }] });
  if (doc) return doc;

  // case-insensitive regex fallback
  const regex = new RegExp('^' + rawId.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '$', 'i');
  doc = await Model.findOne({ [idField]: { $regex: regex }, company_id: companyId });
  if (doc) return doc;

  doc = await Model.findOne({ company_id: companyId, $or: [{ invoice_number: { $regex: regex } }, { bill_number: { $regex: regex } }] });
  if (doc) return doc;

  // fallback to _id
  try {
    doc = await Model.findOne({ _id: rawId, company_id: companyId });
    if (doc) return doc;
  } catch (e) { /* ignore invalid ObjectId */ }

  return null;
}

/**
 * createTransaction
 * Main allocation flow: validate allocations, create transaction doc, apply allocations to bills.
 */
exports.createTransaction = async (req, res) => {
  let session = null;
  let useTransaction = false;
  try {
    const companyId = String(req.user.company_id);
    const userId = String(req.user.id || '');
    const username = String(req.user.username || 'unknown');
    const conn = req.companyConn || await getCompanyConnection(companyId);

    // Prefer loader models when available
    const models = getModels(conn) || {};
    const BillTransactionModel = models.BillTransaction || getBillTransactionModel(conn);

    const {
      receipt_id,
      inter_trans_id: incoming_inter_trans_id,
      txn_type,
      date,
      payment_mode,
      total_amount,
      notes,
      allocations
    } = req.body || {};

    let inter_trans_id = incoming_inter_trans_id && String(incoming_inter_trans_id).trim();
    if (!inter_trans_id) inter_trans_id = `ITX-${uuidv4().split('-')[0]}`;

    const allocList = Array.isArray(allocations) ? allocations : [];
    if (!txn_type || (txn_type !== 'purchase_to_sale' && txn_type !== 'sale_to_purchase')) {
      return res.status(400).json({ error: 'txn_type must be purchase_to_sale or sale_to_purchase' });
    }
    if (allocList.length === 0) {
      return res.status(400).json({ error: 'allocations array is required and cannot be empty' });
    }

    const totalAlloc = allocList.reduce((s, a) => s + Number(a.adjusted_amount || a.applied_amount || 0), 0);
    const providedTotal = Number(total_amount || totalAlloc);
    if (Math.abs(providedTotal - totalAlloc) > 0.001) {
      return res.status(400).json({ error: 'total_amount must equal sum of allocations' });
    }

    // idempotency: check unique inter_trans_id (index also enforced on schema)
    const existing = await BillTransactionModel.findOne({ inter_trans_id: String(inter_trans_id), company_id: companyId }).lean();
    if (existing) {
      return res.status(409).json({ error: 'inter_trans_id already used for this company', transaction: existing });
    }

    // Normalize allocations and validate referenced bills
    const normalizedAlloc = [];
    for (const a of allocList) {
      const source_bill_type = (a.source_bill_type || a.bill_type || '').toLowerCase();
      const source_bill_id = a.source_bill_id || a.bill_id || a.billId || a.id || '';
      const target_bill_type = (a.target_bill_type || '').toLowerCase();
      const target_bill_id = a.target_bill_id || a.targetBillId || a.target_id || a.target || '';

      if (!source_bill_type || !source_bill_id || !target_bill_type || !target_bill_id) {
        return res.status(400).json({ error: 'each allocation must have source_bill_id, source_bill_type, target_bill_id, target_bill_type' });
      }

      // findBill returns a Mongoose doc (not lean)
      const sDoc = await findBill(conn, source_bill_type, source_bill_id, companyId);
      if (!sDoc) return res.status(400).json({ error: 'allocation source bill not found: ' + source_bill_id });
      const tDoc = await findBill(conn, target_bill_type, target_bill_id, companyId);
      if (!tDoc) return res.status(400).json({ error: 'allocation target bill not found: ' + target_bill_id });

      const amt = Number(a.adjusted_amount || a.applied_amount || a.amount || 0);
      if (amt <= 0) return res.status(400).json({ error: 'adjusted_amount must be > 0' });

      // check over-allocation for source
      const sourceOutstanding = (typeof sDoc.outstanding_amount !== 'undefined' && sDoc.outstanding_amount !== null) ? Number(sDoc.outstanding_amount) : Number(sDoc.total_amount || 0);
      if (amt > sourceOutstanding + 0.0001) {
        return res.status(400).json({ error: `allocation amount ${amt} exceeds source outstanding (${sourceOutstanding}) for ${source_bill_id}` });
      }

      // check target outstanding
      const targetOutstanding = (typeof tDoc.outstanding_amount !== 'undefined' && tDoc.outstanding_amount !== null) ? Number(tDoc.outstanding_amount) : Number(tDoc.total_amount || 0);
      if (amt > targetOutstanding + 0.0001) {
        return res.status(400).json({ error: `allocation amount ${amt} exceeds target outstanding (${targetOutstanding}) for ${target_bill_id}` });
      }

      normalizedAlloc.push({
        allocation_id: a.allocation_id || uuidv4(),
        source_bill_id: String(source_bill_id),
        source_bill_type,
        target_bill_id: String(target_bill_id),
        target_bill_type,
        adjusted_amount: amt,
        notes: a.notes || ''
      });
    }

    // Try to start a session & begin transaction if supported; fallback for standalone MongoDB
    // ---------- robust replica-set detection and session handling ----------
let session = null;
let useTransaction = false;

try {
  // Ask server whether it's part of a replica set / mongos.
  // Use admin().command('isMaster') for broad compatibility; 'hello' is newer.
  const admin = conn.db.admin();
  let isMasterInfo;
  try {
    isMasterInfo = await admin.command({ ismaster: 1 });
  } catch (e) {
    // try 'hello' if ismaster not available
    try { isMasterInfo = await admin.command({ hello: 1 }); } catch (e2) { isMasterInfo = null; }
  }

  const isReplicaSet = !!(isMasterInfo && (isMasterInfo.setName || isMasterInfo.msg === 'isdbgrid' || isMasterInfo.ismaster === true && isMasterInfo.setName));
  // isdbgrid -> mongos
  if (!isReplicaSet) {
    console.warn('MongoDB is not a replica set member/mongos. Running without transactions.');
    session = null;
    useTransaction = false;
  } else {
    // safe to start session + transaction
    session = await conn.startSession();
    session.startTransaction();
    useTransaction = true;
  }
} catch (err) {
  // Defensive fallback: if anything goes wrong, do not use transactions
  console.warn('Could not start transaction session; proceeding without transactions:', err && err.message);
  try { if (session) await session.endSession(); } catch (_) {}
  session = null;
  useTransaction = false;
}


    // Use the tenant-registered model class to construct document
    const TxCtor = (models && models.BillTransaction) ? models.BillTransaction : (conn.modelNames && conn.modelNames().includes('BillTransaction') ? conn.model('BillTransaction') : BillTransactionModel);

    const txDoc = new TxCtor({
      transaction_id: uuidv4(),
      receipt_id: receipt_id || undefined,
      inter_trans_id: String(inter_trans_id),
      txn_type,
      date: date ? new Date(date) : new Date(),
      payment_mode: payment_mode || 'cash',
      total_amount: providedTotal,
      notes: notes || '',
      company_id: companyId,
      created_by_id: userId,
      created_by: username,
      allocations: normalizedAlloc,
      amount_paid: Number(req.body.amount_paid || 0),
      status: 'open'
    });

    await txDoc.save(useTransaction && session ? { session } : {});

    // helper to apply one allocation to a bill doc (uses findBill so we always work with the Mongoose doc)
    async function applyToBill(modelType, billId, appliedAmount) {
      const billDoc = await findBill(conn, modelType, billId, companyId);
      if (!billDoc) throw new Error(`${modelType} bill not found: ${billId}`);

      const totalAmt = Number(billDoc.total_amount || billDoc.totalAmount || 0);
      billDoc.outstanding_amount = (typeof billDoc.outstanding_amount !== 'undefined' && billDoc.outstanding_amount !== null) ? Number(billDoc.outstanding_amount) : totalAmt;

      if (appliedAmount > billDoc.outstanding_amount + 0.0001) {
        throw new Error(`Attempt to apply ${appliedAmount} exceeds outstanding (${billDoc.outstanding_amount}) on ${modelType}:${billId}`);
      }

      billDoc.outstanding_amount = Number(billDoc.outstanding_amount) - Number(appliedAmount);
      if (billDoc.outstanding_amount <= 0) {
        billDoc.outstanding_amount = 0;
        billDoc.status = 'settled';
      } else if (billDoc.outstanding_amount < totalAmt) {
        billDoc.status = 'partial';
      } else {
        billDoc.status = 'open';
      }

      billDoc.allocations = billDoc.allocations || [];
      billDoc.allocations.push({
        allocation_id: uuidv4(),
        transaction_id: txDoc.transaction_id,
        applied_amount: appliedAmount,
        created_at: new Date()
      });

      await billDoc.save(useTransaction && session ? { session } : {});
      return billDoc;
    }

    // Apply allocations - first subtract from sources
    for (const al of normalizedAlloc) {
      await applyToBill(al.source_bill_type, al.source_bill_id, al.adjusted_amount);
    }

    // Then apply aggregated amounts to targets
    const targetTotals = {};
    for (const al of normalizedAlloc) {
      const key = `${al.target_bill_type}::${al.target_bill_id}`;
      targetTotals[key] = (targetTotals[key] || 0) + al.adjusted_amount;
    }
    for (const key of Object.keys(targetTotals)) {
      const [tType, tId] = key.split('::');
      await applyToBill(tType, tId, targetTotals[key]);
    }

    // update tx status
    if (txDoc.amount_paid <= 0) txDoc.status = 'open';
    else if (txDoc.amount_paid >= txDoc.total_amount) txDoc.status = 'settled';
    else txDoc.status = 'partial';
    await txDoc.save(useTransaction && session ? { session } : {});

    // commit transaction if we started one
    if (useTransaction && session) {
      await session.commitTransaction();
      session.endSession();
    }

    return res.status(201).json({ message: 'Transaction created', transaction: txDoc });
  } catch (err) {
    if (useTransaction && session) {
      try { await session.abortTransaction(); } catch (_) {}
      try { session.endSession(); } catch (_) {}
    }
    console.error('createTransaction error:', err && (err.stack || err.message || err));
    if (err && err.code === 11000) {
      return res.status(409).json({ error: 'Duplicate key error', detail: err.keyValue || null });
    }
    return res.status(400).json({ error: err.message || String(err) });
  }
};

/* ---------------- other handlers (list/get/update/delete/summary/listOpenBills) ---------------- */

exports.listTransactions = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const models = getModels(conn) || {};
    const BillTransaction = models.BillTransaction || getBillTransactionModel(conn);
    const docs = await BillTransaction.find({ company_id: companyId }).sort({ createdAt: -1 }).lean();
    return res.json(docs);
  } catch (err) {
    console.error('listTransactions error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

exports.getTransaction = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const models = getModels(conn) || {};
    const BillTransaction = models.BillTransaction || getBillTransactionModel(conn);
    const doc = await BillTransaction.findOne({ transaction_id: id, company_id: companyId }).lean();
    if (!doc) return res.status(404).json({ error: 'Transaction not found' });
    return res.json(doc);
  } catch (err) {
    console.error('getTransaction error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

exports.deleteTransaction = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const models = getModels(conn) || {};
    const BillTransaction = models.BillTransaction || getBillTransactionModel(conn);
    const doc = await BillTransaction.findOneAndDelete({ transaction_id: id, company_id: companyId });
    if (!doc) return res.status(404).json({ error: 'Transaction not found' });
    return res.json({ message: 'Transaction deleted' });
  } catch (err) {
    console.error('deleteTransaction error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

exports.updateTransaction = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { id } = req.params;
    const updates = req.body || {};
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const models = getModels(conn) || {};
    const BillTransaction = models.BillTransaction || getBillTransactionModel(conn);
    const updated = await BillTransaction.findOneAndUpdate({ transaction_id: id, company_id: companyId }, { $set: updates }, { new: true }).lean();
    if (!updated) return res.status(404).json({ error: 'Transaction not found' });
    return res.json({ message: 'Transaction updated', transaction: updated });
  } catch (err) {
    console.error('updateTransaction error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

exports.summaryTransactions = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const models = getModels(conn) || {};
    const BillTransaction = models.BillTransaction || getBillTransactionModel(conn);
    const { start_date, end_date, txn_type, payment_mode, status } = req.query;
    const match = { company_id: companyId };
    if (txn_type) match.txn_type = txn_type;
    if (payment_mode) match.payment_mode = payment_mode;
    if (status) match.status = status;
    if (start_date || end_date) {
      match.date = {};
      if (start_date) {
        const sd = new Date(start_date);
        if (isNaN(sd)) return res.status(400).json({ error: 'start_date is invalid. Use ISO format YYYY-MM-DD' });
        match.date.$gte = sd;
      }
      if (end_date) {
        const ed = new Date(end_date);
        if (isNaN(ed)) return res.status(400).json({ error: 'end_date is invalid. Use ISO format YYYY-MM-DD' });
        ed.setHours(23,59,59,999);
        match.date.$lte = ed;
      }
    }
    const agg = await BillTransaction.aggregate([
      { $match: match },
      { $group: {
          _id: "$status",
          count: { $sum: 1 },
          totalAmount: { $sum: "$total_amount" },
          totalPaid: { $sum: { $ifNull: ["$amount_paid", 0] } },
          outstanding: { $sum: { $subtract: ["$total_amount", { $ifNull: ["$amount_paid", 0] }] } }
      }},
      { $sort: { _id: 1 } }
    ]);
    const overall = await BillTransaction.aggregate([
      { $match: match },
      { $group: {
        _id: null,
        count: { $sum: 1 },
        totalAmount: { $sum: "$total_amount" },
        totalPaid: { $sum: { $ifNull: ["$amount_paid", 0] } },
        outstanding: { $sum: { $subtract: ["$total_amount", { $ifNull: ["$amount_paid", 0] }] } }
      }}
    ]);
    return res.json({
      filters: { start_date: start_date || null, end_date: end_date || null, txn_type: txn_type || null, payment_mode: payment_mode || null, status: status || null },
      byStatus: agg.map(a => ({ status: a._id, count: a.count, totalAmount: a.totalAmount, totalPaid: a.totalPaid, outstanding: a.outstanding })),
      overall: overall[0] || { count: 0, totalAmount: 0, totalPaid: 0, outstanding: 0 }
    });
  } catch (err) {
    console.error('summaryTransactions error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

exports.listOpenBills = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { type } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    if (!['sale','purchase'].includes(type)) return res.status(400).json({ error: 'Invalid bill type' });
    const modelName = (type === 'sale') ? 'Sale' : 'Purchase';
    const models = getModels(conn) || {};
    const Model = models[modelName] || (conn.models && conn.models[modelName]) || (conn.modelNames && conn.modelNames().includes(modelName) ? conn.model(modelName) : null);
    if (!Model) return res.json([]);
    const docs = await Model.find({ company_id: companyId, $expr: { $gt: [{ $subtract: [ '$total_amount', { $ifNull: ['$adjusted', 0] } ] }, 0 ] } }).lean();
    const normalized = docs.map(d => ({
      ...d,
      id: d.sale_id || d.purchase_id || d._id,
      sale_id: d.sale_id || undefined,
      purchase_id: d.purchase_id || undefined,
      invoice_number: d.invoice_number || d.invoice_no || d.invoice || '',
      total_amount: d.total_amount || d.amount || 0,
      outstanding_amount: (typeof d.outstanding_amount !== 'undefined' && d.outstanding_amount !== null) ? d.outstanding_amount : (d.total_amount || 0),
    }));
    return res.json(normalized);
  } catch (err) {
    console.error('listOpenBills error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};
