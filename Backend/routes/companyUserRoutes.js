const express = require("express");
const router = express.Router();
const authMiddleware = require("../middleware/authMiddleware");
const companyContext = require("../middleware/companyContext");
const {
  createCompanyUser,
  getCompanyUsers,
  deleteCompanyUser
} = require("../controllers/companyUserController");
router.use(authMiddleware);
router.use(companyContext);
// Routes
router.post("/", createCompanyUser);
router.get("/", getCompanyUsers);
router.delete("/:id", deleteCompanyUser);
module.exports = router;