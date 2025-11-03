const express = require("express");
const router = express.Router(); 
const authMiddleware = require("../middleware/authMiddleware");
const companyContext = require("../middleware/companyContext");
const {
  createSale,
  getSales,
  getSaleDetails,
  updateSale,
  deleteSale,
  getSaleItems,
  getHistory,
  getSalesSummary
} = require("../controllers/salesController");
router.post("/", authMiddleware, companyContext, createSale);
router.get("/", authMiddleware, companyContext, getSales);
router.get("/summary", authMiddleware, companyContext, getSalesSummary);
router.get("/:sale_id", authMiddleware, companyContext, getSaleDetails);
router.put("/:sale_id", authMiddleware, companyContext, updateSale);
router.delete("/:sale_id", authMiddleware, companyContext, deleteSale);
router.get("/:sale_id/items", authMiddleware, companyContext, getSaleItems);
router.get("/:sale_id/history", authMiddleware, companyContext, getHistory);
module.exports = router;