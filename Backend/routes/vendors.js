// backend/routes/vendors.js
const express = require('express');
const router = express.Router();
const authMiddleware = require('../middleware/authMiddleware');    // same as your other routes
const companyContext = require('../middleware/companyContext');    // populates req.companyConn
const vendorsController = require('../controllers/vendorsController');
// Create
router.post(
  '/',
  authMiddleware,
  companyContext,
  vendorsController.createVendor
);
// List (supports ?q=search&limit=50&skip=0&sort=name,-createdAt)
router.get(
  '/',
  authMiddleware,
  companyContext,
  vendorsController.listVendors
);
// Get one (by vendor_id or _id)
router.get(
  '/:id',
  authMiddleware,
  companyContext,
  vendorsController.getVendor
);
// Update (by vendor_id or _id)
router.put(
  '/:id',
  authMiddleware,
  companyContext,
  vendorsController.updateVendor
);
// Delete (by vendor_id or _id)
router.delete(
  '/:id',
  authMiddleware,
  companyContext,
  vendorsController.deleteVendor
);
module.exports = router;
