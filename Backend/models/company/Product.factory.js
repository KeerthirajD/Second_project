const { Schema } = require("mongoose");
module.exports = (conn) => {
  const ProductSchema = new Schema({
    name:          { type: String, required: true },
    unit:          { type: String, required: true },
    gst_rate:      { type: Number, default: 0 },
    selling_price: { type: Number, default: 0 },
    current_stock: { type: Number, default: 0 },
    mrp:           { type: Number, default: 0 },
    product_id:    { type: String, default: () => require("uuid").v4(), unique: true, index: true },
    company_id:    { type: String, required: true, index: true },
    description:   { type: String },
    purchase_rate: { type: Number, default: 0 },
  }, { timestamps: true });
  return conn.models.Product || conn.model("Product", ProductSchema);
};
