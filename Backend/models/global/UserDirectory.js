const mongoose = require("mongoose");
const UserDirectorySchema = new mongoose.Schema(
  {
    email:    { type: String, unique: true, required: true },
    password: { type: String, required: true }, // bcrypt hash
    companies: [
      {
        company_id: { type: String, required: true },
        role:       { type: String, default: "user" },
      },
    ],
  },
  { timestamps: true }
);
module.exports = mongoose.model("UserDirectory", UserDirectorySchema);
