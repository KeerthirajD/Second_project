// routes/payments.js
const express = require('express');
const router = express.Router();
const authMiddleware = require('../middleware/authMiddleware');
const companyContext = require('../middleware/companyContext');
const paymentsController = require('../controllers/paymentsController');

router.delete('/:allocationId', authMiddleware, companyContext, paymentsController.deleteAllocation);

module.exports = router;
