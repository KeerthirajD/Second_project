// Backend/models/product.js
const mongoose = require("mongoose");
const { v4: uuidv4 } = require("uuid");
const productSchema = new mongoose.Schema(
  {
    product_id: { type: String, default: uuidv4, unique: true },
    created_by_id: { type: String, required: true },  
    created_by:    { type: String, required: true },  
    company_id: { type: String, required: true },
    product_sku: { type: String },
    part_no: { type: String },
    internal_sku: { type: String },
    blumsmart_universal_sku: { type: String },
    name: { type: String, required: true },
    product_type: {
      type: String,
      enum: ["product", "service", "expense", "asset"],
      default: "product",
      required: true,
    },
    hsn_code: { type: String },
    unit: { type: String, required: true },
    gst_rate: { type: Number, default: 0 },
    selling_price: { type: Number, default: 0 },
    purchase_rate: { type: Number, default: 0 },
    mrp: { type: Number, default: 0 },
    opening_stock: { type: Number, default: 0 },
    current_stock: { type: Number, default: 0 },
    hold_stock: { type: Number, default: 0 },
  },
  { timestamps: true }
);
productSchema.index({ product_id: 1, company_id: 1 }, { unique: true });
productSchema.index({ created_by_id: 1 });
module.exports = mongoose.model("Product", productSchema);
