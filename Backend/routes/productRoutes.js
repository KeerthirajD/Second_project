const express = require("express");
const router = express.Router(); // ✅ Use Express's built-in Router
const authMiddleware = require("../middleware/authMiddleware");
const companyContext = require("../middleware/companyContext");
// Import controllers
const {
  createProduct,
  getProducts,
  updateProduct,
  deleteProduct
} = require("../controllers/productController");
// ✅ Apply middleware to specific routes instead of using router.use()
router.post("/", authMiddleware, companyContext, createProduct);
router.get("/", authMiddleware, companyContext, getProducts);
router.put("/:product_id", authMiddleware, companyContext, updateProduct);
router.delete("/:product_id", authMiddleware, companyContext, deleteProduct);
module.exports = router;