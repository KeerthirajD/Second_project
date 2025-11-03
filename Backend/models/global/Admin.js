const mongoose = require("mongoose");
const adminSchema = new mongoose.Schema(
  {
    name: { type: String, required: true },        // Full name
    email: { type: String, required: true, unique: true },
    password: { type: String, required: true },
  },
  { timestamps: true } // auto createdAt & updatedAt
);
module.exports = mongoose.model("Admin", adminSchema);
