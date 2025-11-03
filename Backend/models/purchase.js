// backend/models/purchase.js
const mongoose = require('mongoose');
const purchaseItemSchema = new mongoose.Schema({
  product_id: { type: String },
  item_name: { type: String, required: true },
  description: { type: String },
  quantity: { type: Number, default: 1 },
  unit: { type: String, required: true },
  rate: { type: Number, required: true },
  amount: { type: Number, required: true },
  gst_rate: { type: Number, required: true },
  total_amount: { type: Number, required: true },
}, { _id: false });
const purchaseSchema = new mongoose.Schema({
  purchase_id: { type: String, required: true, unique: true }, // equivalent to sale_id
  invoice_number: { type: String, required: true },
  bill_number: { type: String }, // optional alias if other code uses this
  purchase_date: { type: Date, required: true },
  vendor_id: { type: String }, // vendor/customer id field
  bill_to: { type: String },
  ship_to: { type: String },
  total_amount: { type: Number, required: true },
  total_gst: { type: Number, required: true, default: 0 },
  total_cgst: { type: Number, default: 0 },
  total_sgst: { type: Number, default: 0 },
  total_igst: { type: Number, default: 0 },
  round_off: { type: Number, default: 0 },
  payment_type: { type: String, default: 'cash' },
  created_by_id: { type: String, required: true },
  created_by: { type: String, required: true },
  company_id: { type: String, required: true },
  company_name: { type: String, required: true },
  outstanding_amount: { type: Number, default: 0 },
  status: { type: String, enum: ['open','partial','settled'], default: 'open' },
  allocations: { type: Array, default: [] },
  items: { type: [purchaseItemSchema], default: [] },
  system_time: { type: Date, default: Date.now },
}, { timestamps: true });
purchaseSchema.pre('save', function(next) {
  // Keep existing system_time if present
  this.system_time = this.system_time || new Date();
  if (this.isNew) {
    const total = Number(this.total_amount || 0);
    if (typeof this.outstanding_amount === 'undefined' || this.outstanding_amount === null) {
      this.outstanding_amount = total;
    }
    if (this.outstanding_amount <= 0) {
      this.status = 'settled';
      this.outstanding_amount = 0;
    } else if (this.outstanding_amount < total) {
      this.status = 'partial';
    } else {
      this.status = this.status || 'open';
    }
  }
  next();
});
module.exports = mongoose.model('Purchase', purchaseSchema);
