const { Schema } = require("mongoose");
const bcrypt = require("bcryptjs");
module.exports = (conn) => {
  const CompanyUserSchema = new Schema({
    user_id: { type: String, required: true, unique: true },
    name: { type: String, required: true },
    email: { type: String, required: true },
    password: { type: String, required: true }, // ✅ ADDED
    role: { type: String, enum: ["staff", "manager", "admin"], default: "staff" },
    company_id: { type: String, required: true },
    created_by: { type: String },
    created_by_id: { type: String },
  }, { timestamps: true });
  // Add pre-save hook for password hashing
  CompanyUserSchema.pre('save', async function(next) {
    if (!this.isModified('password')) return next();
    this.password = await bcrypt.hash(this.password, 10);
    next();
  });
  return conn.models.CompanyUser || conn.model("CompanyUser", CompanyUserSchema);
};