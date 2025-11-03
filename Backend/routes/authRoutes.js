// routes/authRoutes.js
const express = require("express");
const router = express.Router();
const authController = require("../controllers/authController");
// ---------------- AUTH ROUTES ----------------
router.post("/register-admin", authController.registerAdmin);
// ✅ Unified login (admin + company users)
router.post("/login", authController.login);
// ⚠️ Deprecated: company user login
router.post("/company-user-login", authController.companyUserLogin);
module.exports = router;
