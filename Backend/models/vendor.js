// backend/models/vendor.js
const mongoose = require('mongoose');

const vendorSchema = new mongoose.Schema({
  vendor_id: { type: String, required: true, unique: true },
  name: { type: String, required: true },
  gst_number: { type: String },
  phone: { type: String },
  email: { type: String },
  address: { type: String },
  company_id: { type: String, required: true }, // tenant
  created_by: { type: String },
}, { timestamps: true });

module.exports = mongoose.model('Vendor', vendorSchema);
