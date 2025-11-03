const mongoose = require("mongoose");
const salesItemSchema = new mongoose.Schema({
  item_id: { type: String, required: true, unique: true },
  sale_id: { type: String, required: true },
  product_id: { type: String, required: true },
  item_name: { type: String, required: true },
  hsn_code: { type: String },
  product_type: {
    type: String, enum: ["product","service","expense","asset"],
    default: "product", required: true
  },
  unit: { type: String, required: true },
  quantity: { type: Number, required: true },
  rate: { type: Number, required: true },
  amount: { type: Number, required: true },
  gst_rate: { type: Number, required: true },
  cgst_amount: { type: Number, default: 0 },
  sgst_amount: { type: Number, default: 0 },
  igst_amount: { type: Number, default: 0 },
  total_amount: { type: Number, required: true },
  batch_no: { type: String },
  expiry_date: { type: Date },
  created_by: { type: String, required: true },
  created_by_id: { type: String, required: true },
  created_at: { type: Date, default: Date.now },
  company_id: { type: String, required: true },
  company_name: { type: String, required: true },
});
module.exports = mongoose.model("SalesItem", salesItemSchema);
