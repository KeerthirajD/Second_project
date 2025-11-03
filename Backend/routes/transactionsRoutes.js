// routes/transactionsRoutes.js
const express = require("express");
const router = express.Router();
const authMiddleware = require("../middleware/authMiddleware");
const companyContext = require("../middleware/companyContext");
const {
  createTransaction,
  getBillAllocations,
  listOpenBills
} = require("../controllers/transactionsController");
router.post("/", authMiddleware, companyContext, createTransaction);
router.get("/bill/:type/:id/allocations", authMiddleware, companyContext, getBillAllocations);
router.get("/bills/:type/open", authMiddleware, companyContext, listOpenBills);
module.exports = router;

