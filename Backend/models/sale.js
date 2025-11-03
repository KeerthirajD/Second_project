// backend/models/sale.js
const mongoose = require('mongoose');
const saleSchema = new mongoose.Schema({
  sale_id: { type: String, required: true, unique: true },
  invoice_number: { type: String, required: true },
  sale_date: { type: Date, required: true },
  customor_id: { type: String, require: true }, 
  vendor_id: {type: String, require: true},// keep existing field (maps to customer)
  bill_to: { type: String },
  ship_to: { type: String },
  total_amount: { type: Number, required: true },
  total_gst: { type: Number, required: true },
  total_cgst: { type: Number, default: 0 },
  total_sgst: { type: Number, default: 0 },
  total_igst: { type: Number, default: 0 },
  round_off: { type: Number, default: 0 },
  payment_type: { type: String },
  excel_path: { type: String },
  created_by_id: { type: String, required: true },
  created_by: { type: String, required: true },
  created_at: { type: Date, default: Date.now },
  company_id: { type: String, required: true },
  company_name: { type: String, required: true },
  system_time: { type: Date, default: Date.now },
  // ---------- additions for allocations & balances ----------
  outstanding_amount: { type: Number, required: false, default: 0 },
  status: { type: String, enum: ['open','partial','settled'], default: 'open' },
  allocations: [{
    allocation_id: String,
    transaction_id: String,
    applied_amount: Number,
    created_at: { type: Date, default: Date.now }
  }]
}, { timestamps: true });
saleSchema.pre('save', function(next) {
  // Keep existing system_time if present
  this.system_time = this.system_time || new Date();
  // Initialize outstanding/status only for newly created documents
  if (this.isNew) {
    const total = Number(this.total_amount || 0);
    // If outstanding_amount not explicitly set (undefined or null), initialize to total
    if (typeof this.outstanding_amount === 'undefined' || this.outstanding_amount === null) {
      this.outstanding_amount = total;
    }
    // Ensure status matches outstanding_amount
    if (this.outstanding_amount <= 0) {
      this.status = 'settled';
      this.outstanding_amount = 0;
    } else if (this.outstanding_amount < total) {
      this.status = 'partial';
    } else {
      this.status = 'open';
    }
  }
  next();
});
module.exports = mongoose.model("Sale", saleSchema);
