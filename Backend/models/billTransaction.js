// backend/models/billTransaction.js
const mongoose = require('mongoose');
const allocationSchema = new mongoose.Schema({
  allocation_id: { type: String, required: true, unique: false },
  source_bill_id: { type: String, required: true },
  source_bill_type: { type: String, enum: ['purchase','sale'], required: true },
  target_bill_id: { type: String, required: true },
  target_bill_type: { type: String, enum: ['purchase','sale'], required: true },
  adjusted_amount: { type: Number, required: true, min: 0 },
  notes: { type: String },
}, { _id: false });
const billTransactionSchema = new mongoose.Schema({
  transaction_id: { type: String, required: true, unique: true },
  receipt_id: { type: String }, // human readable
  inter_trans_id: { type: String, required: true }, // mandatory
  txn_type: { type: String, enum: ['purchase_to_sale','sale_to_purchase'], required: true },
  date: { type: Date, required: true, default: Date.now },
  payment_mode: { type: String, enum: ['cash'], required: true, default: 'cash' },
  total_amount: { type: Number, required: true, min: 0 },
  amount_paid: { type: Number, default: 0, min: 0 },
  status: { type: String, enum: ['open','partial','settled'], default: 'open' },
  notes: { type: String },
  company_id: { type: String, required: true },
  created_by_id: { type: String, required: true },
  created_by: { type: String, required: true },
  allocations: { type: [allocationSchema], default: [] },
}, { timestamps: true });
// Unique inter_trans_id per company - enforce at DB level
billTransactionSchema.index({ company_id: 1, inter_trans_id: 1 }, { unique: true });
// Optional index: for quick lookup by transaction_id
billTransactionSchema.index({ transaction_id: 1 }, { unique: true });
// Export both schema and a default-connection model.
// This allows tenant controller to register the schema on tenant connections.
const BillTransactionModel = (mongoose.models && mongoose.models.BillTransaction) ? mongoose.models.BillTransaction : mongoose.model('BillTransaction', billTransactionSchema);
module.exports = {
  schema: billTransactionSchema,
  model: BillTransactionModel,
  modelName: 'BillTransaction'
};
