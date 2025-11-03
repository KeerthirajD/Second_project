const { v4: uuidv4 } = require("uuid");
const getCompanyConnection = require("../utils/companyDbManager");
const getProductModel = (conn) => {
  const schema = require("../models/product").schema;
  try {
    return conn.model("Product");
  } catch (e) {
    return conn.model("Product", schema);
  }
}
// ---------------- CREATE ----------------
exports.createProduct = async (req, res) => {
  try {
    const companyIdRaw = req.company_id || (req.user && req.user.company_id) || null;
    if (!companyIdRaw) {
      return res.status(400).json({ error: "Valid company_id is required" });
    }
    const companyId = String(companyIdRaw);
    const username = String(req.user.username);
    const createdById = String(req.user.id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Product = getProductModel(conn);
    const body = req.body || {};
    // Validation
    const requiredFields = ['name', 'unit'];
    for (const field of requiredFields) {
      if (!body[field]) {
        return res.status(400).json({ error: `${field} is required` });
      }
    }
    body.product_id = body.product_id || uuidv4();
    body.company_id = companyId;
    body.created_by = username;
    body.created_by_id = createdById;
    const newProduct = await new Product(body).save();
    return res.status(201).json({ message: "Product created", product: newProduct });
  } catch (err) {
    console.error("createProduct error:", err);
    return res.status(500).json({ error: err.message });
  }
};
// ---------------- LIST ----------------
exports.getProducts = async (req, res) => {
  try {
    const companyIdRaw = req.company_id || (req.user && req.user.company_id) || null;
    if (!companyIdRaw) {
      return res.status(400).json({ error: "Valid company_id is required" });
    }
    const companyId = String(companyIdRaw);
    const userId = String(req.user.id);
    const role = String(req.user.role || "").toLowerCase();
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Product = getProductModel(conn);
    let query = { company_id: companyId };
    if (role !== "admin") {
      query.created_by_id = userId;
    }
    const products = await Product.find(query).sort({ createdAt: -1 });
    console.log('getProducts: query', query, '-> count', Array.isArray(products) ? products.length : 'n/a');
    return res.json(products);
  } catch (err) {
    console.error("getProducts error:", err);
    return res.status(500).json({ error: err.message });
  }
};
// ---------------- UPDATE ----------------
exports.updateProduct = async (req, res) => {
  try {
    const userId = String(req.user.id);
    const role = String(req.user.role || "").toLowerCase();
    const companyIdRaw = req.company_id || (req.user && req.user.company_id) || null;
    if (!companyIdRaw) {
      return res.status(400).json({ error: "Valid company_id is required" });
    }
    const companyId = String(companyIdRaw);
    const { product_id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Product = getProductModel(conn);
    // In updateProduct function, replace lines 77-78:
    const product = await Product.findOne({ product_id, company_id: companyId });
    if (!product) return res.status(404).json({ error: "Product not found" });
    if (role !== "admin" && product.created_by_id !== userId) {
      return res.status(403).json({ error: "Not authorized to update this product" });
    }
    const protectedFields = ['product_id', 'company_id', 'created_by', 'created_by_id', 'createdAt', 'updatedAt'];
    const updates = {};
    for (const key of Object.keys(req.body || {})) {
      if (!protectedFields.includes(key)) {
        updates[key] = req.body[key];
      }
    }
    const updated = await Product.findOneAndUpdate(
      {product_id, company_id: companyId },
      { $set: updates },
      { new: true }
    );
    return res.json({ message: "Product updated", product: updated });
  } catch (err) {
    console.error("updateProduct error:", err);
    return res.status(500).json({ error: err.message });
  }
};
// ---------------- DELETE ----------------
exports.deleteProduct = async (req, res) => {
  try {
    const companyIdRaw = req.company_id || (req.user && req.user.company_id) || null;
    if (!companyIdRaw) {
      return res.status(400).json({ error: "Valid company_id is required" });
    }
    const companyId = String(companyIdRaw);
    const userId = String(req.user.id);
    const role = String(req.user.role || "").toLowerCase();
    const { product_id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Product = getProductModel(conn);
    const product = await Product.findOne({ product_id, company_id: companyId });
    if (!product) return res.status(404).json({ error: "Product not found" });
    if (role !== "admin" && String(product.created_by_id) !== userId) {
      return res.status(403).json({ error: "Not allowed to delete this product" });
    }
    await Product.deleteOne({ product_id, company_id: companyId });
    return res.json({ message: "Product deleted" });
  } catch (err) {
    console.error("deleteProduct error:", err);
    return res.status(500).json({ error: err.message });
  }
};
