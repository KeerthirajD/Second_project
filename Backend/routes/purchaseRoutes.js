// routes/purchaseRoutes.js
const express = require('express');
const router = express.Router();
const authMiddleware = require('../middleware/authMiddleware');
const companyContext = require('../middleware/companyContext');
const purchaseController = require('../controllers/purchaseController');
// Create a purchase bill
router.post('/', authMiddleware, companyContext, purchaseController.createPurchase);
// List all purchases (optional, useful for testing)
router.get('/', authMiddleware, companyContext, purchaseController.listPurchases);
// Get a single purchase by id
router.get('/:id', authMiddleware, companyContext, purchaseController.getPurchase);
// Delete a purchase
router.delete('/:id', authMiddleware, companyContext, purchaseController.deletePurchase);
console.log("purchaseController exports =>", Object.keys(purchaseController || {}));
console.log("authMiddleware =>", typeof authMiddleware);
console.log("companyContext =>", typeof companyContext);
// after requires
console.log('purchaseController keys =>', Object.keys(purchaseController || {}));
console.log('authMiddleware =>', typeof authMiddleware, 'companyContext =>', typeof companyContext);
module.exports = router;
