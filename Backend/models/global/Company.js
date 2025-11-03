const mongoose = require("mongoose");
const { v4: uuidv4 } = require("uuid");
const CompanySchema = new mongoose.Schema({
  company_id: { type: String, unique: true, required: true },
  company_name: { type: String, unique: true, required: true },
  gst_number: { type: String, unique: true, required: true },
  address: { type: String},
  owner_id: { type: mongoose.Schema.Types.ObjectId, ref: "Admin", required: true },
}, { timestamps: true });
module.exports = mongoose.model("Company", CompanySchema);