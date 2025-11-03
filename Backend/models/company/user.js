const { Schema } = require("mongoose");
const CompanyUserSchema = new Schema({
  user_id: { type: String, required: true, unique: true },
  name: { type: String, required: true },
  email: { type: String, required: true },
  password: { type: String, required: true }, // hashed
  role: { type: String, enum: ["staff", "manager", "admin"], default: "staff" },
  company_id: { type: String, required: true },
  created_by: { type: String },
  created_by_id: { type: String },
}, { timestamps: true });
module.exports = { schema: CompanyUserSchema };
