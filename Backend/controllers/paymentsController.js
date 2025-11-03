// controllers/paymentsController.js
const mongoose = require('mongoose');
const getCompanyConnection = require('../utils/companyDbManager');

function getBillModel(conn, type) {
  // type: 'sale' or 'purchase'
  if (type === 'sale') return conn.models.Sale || require('../models/sale');
  return conn.models.Purchase || require('../models/purchase');
}

// helper: try to find allocation by scanning sales and purchases
async function findBillAndAlloc(conn, allocationId) {
  const Sale = conn.models.Sale || require('../models/sale');
  const Purchase = conn.models.Purchase || require('../models/purchase');

  // search both collections for allocation id
  let bill = await Sale.findOne({ 'allocations.allocation_id': allocationId }).exec();
  if (bill) return { bill, type: 'sale', model: Sale };
  bill = await Purchase.findOne({ 'allocations.allocation_id': allocationId }).exec();
  if (bill) return { bill, type: 'purchase', model: Purchase };
  return null;
}

exports.deleteAllocation = async (req, res) => {
  const { allocationId } = req.params;
  try {
    const conn = req.companyConn || await getCompanyConnection(req.user.company_id);
    const found = await findBillAndAlloc(conn, allocationId);
    if (!found) {
      return res.status(404).json({ error: 'Allocation not found' });
    }
    const { bill, type, model } = found;

    // Remove allocation element
    await model.updateOne(
      { _id: bill._id },
      { $pull: { allocations: { allocation_id: allocationId } } }
    );

    // Re-fetch bill to compute new outstanding
    const updated = await model.findById(bill._id).lean();
    const allocs = (updated.allocations || []);
    const paid = allocs.reduce((s, a) => s + ((a.applied_amount || 0) * 1), 0);
    const total = (updated.total_amount || 0) * 1;
    const newOutstanding = Math.max(0, total - paid);

    // Update outstanding and status
    const newStatus = newOutstanding <= 0 ? 'settled' : (paid > 0 ? 'partial' : 'open');
    await model.updateOne({ _id: bill._id }, { outstanding_amount: newOutstanding, status: newStatus });

    const finalBill = await model.findById(bill._id).lean();
    res.json({ message: 'Allocation deleted', bill: finalBill });
  } catch (err) {
    console.error('deleteAllocation error', err);
    res.status(500).json({ error: err.message || 'Server error' });
  }
};
