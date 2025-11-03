const express = require("express");
const router = express.Router();
const authMiddleware = require("../middleware/authMiddleware");
const { createCompany, getCompanies } = require("../controllers/companyController");
// Apply auth to all company routes
router.use(authMiddleware);
// Routes
router.post("/", createCompany);
router.get("/", getCompanies);
module.exports = router;
