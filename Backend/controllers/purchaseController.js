// controllers/purchaseController.js
const { v4: uuidv4 } = require('uuid');
const getCompanyConnection = require('../utils/companyDbManager');
function getPurchaseModel(conn) {
  try {
    return conn.models.Purchase || conn.model('Purchase', require('../models/purchase').schema);
  } catch (e) {
    const schema = require('../models/purchase').schema;
    return conn.models.Purchase || conn.model('Purchase', schema);
  }
}
exports.createPurchase = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const userId = String(req.user.id || '');
    const username = String(req.user.username || '');
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Purchase = getPurchaseModel(conn);
    const body = req.body.purchase || req.body || {};
    const itemsRaw = Array.isArray(req.body.items) ? req.body.items : (Array.isArray(body.items) ? body.items : []);
    // Generate purchase_id automatically if not provided
    let purchaseId = String(body.purchase_id || body.purchaseId || body.bill_number || body.invoice_number || '').trim();
    if (!purchaseId) {
      // prefix to keep readable: P- + first 8 chars of uuid
      purchaseId = `P-${uuidv4().split('-')[0]}`;
    }
    const invoiceNumber = String(body.invoice_number || body.invoice || purchaseId).trim();
    // Validate total_amount presence
    if (body.total_amount === undefined || body.total_amount === null) {
      return res.status(400).json({ error: 'total_amount is required' });
    }
    // Normalize items defensively
    const normalizedItems = itemsRaw.map((it, idx) => ({
      product_id: it.product_id || it.productId || '',
      item_name: it.item_name || it.description || `Item ${idx + 1}`,
      description: it.description || it.item_name || '',
      quantity: typeof it.quantity === 'number' ? it.quantity : Number(it.quantity || 1),
      unit: it.unit || 'pcs',
      rate: Number(it.rate || 0),
      amount: Number(it.amount ?? (it.rate && it.quantity ? it.rate * it.quantity : 0)),
      gst_rate: Number(it.gst_rate ?? it.gstRate ?? 0),
      total_amount: Number(it.total ?? it.total_amount ?? (it.amount || 0)),
    }));
    const purchaseDoc = new Purchase({
  purchase_id: purchaseId,
  invoice_number: invoiceNumber,
  bill_number: body.bill_number || invoiceNumber,
  purchase_date: body.purchase_date ? new Date(body.purchase_date) : new Date(),
  vendor_id: body.vendor_id || body.cust_vendor_id || body.vendorId || '',
  bill_to: body.bill_to || '',
  ship_to: body.ship_to || '',
  total_amount: Number(body.total_amount),
  total_gst: Number(body.total_gst || 0),
  total_cgst: Number(body.total_cgst || 0),
  total_sgst: Number(body.total_sgst || 0),
  total_igst: Number(body.total_igst || 0),
  round_off: Number(body.round_off || 0),
  payment_type: body.payment_type || 'cash',
  created_by_id: userId,
  created_by: username,
  company_id: companyId,
  company_name: body.company_name || req.company_name || (req.user && req.user.company_name) || 'Unknown',
  outstanding_amount: Number(body.total_amount),
  status: body.status || 'open',
  items: normalizedItems
});
    await purchaseDoc.save();
    return res.status(201).json({ message: 'Purchase created', purchase: purchaseDoc });
  } catch (err) {
    console.error('createPurchase error:', err && (err.stack || err.message || err));
    if (err && err.name === 'ValidationError') {
      return res.status(400).json({ error: err.message });
    }
    if (err && err.code === 11000) {
      return res.status(409).json({ error: `Duplicate key error: ${JSON.stringify(err.keyValue)}` });
    }
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};
exports.listPurchases = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Purchase = getPurchaseModel(conn);
    const docs = await Purchase.find({ company_id: companyId }).sort({ purchase_date: -1 }).lean();
    return res.json(docs);
  } catch (err) {
    console.error('listPurchases error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};
exports.getPurchase = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Purchase = getPurchaseModel(conn);
    const doc = await Purchase.findOne({ purchase_id: req.params.id, company_id: companyId }).lean();
    if (!doc) return res.status(404).json({ error: 'Purchase not found' });
    return res.json(doc);
  } catch (err) {
    console.error('getPurchase error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};
exports.deletePurchase = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Purchase = getPurchaseModel(conn);
    const doc = await Purchase.findOneAndDelete({ purchase_id: req.params.id, company_id: companyId });
    if (!doc) return res.status(404).json({ error: 'Purchase not found' });
    return res.json({ message: 'Purchase deleted' });
  } catch (err) {
    console.error('deletePurchase error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};
