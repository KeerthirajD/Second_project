const mongoose = require("mongoose");
const billHistorySchema = new mongoose.Schema({
  type: { type: String, enum: ["create","update","delete"], required: true },
  billId: { type: String, required: true },
  action: { type: String, required: true },
  created_by: { type: String, required: true },
}, { timestamps: true }); // ✅ REMOVED redundant timestamp field
module.exports = mongoose.model("BillHistory", billHistorySchema);