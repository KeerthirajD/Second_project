// routes/dashboardRoutes.js
const express = require("express");
const router = express.Router();
const authMiddleware = require("../middleware/authMiddleware");
const companyContext = require("../middleware/companyContext");
const { getDashboardStats } = require("../controllers/dashboardController");
router.get("/", authMiddleware, companyContext, getDashboardStats);
module.exports = router;

