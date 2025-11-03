// routes/billTransactionsRoutes.js
const express = require('express');
const router = express.Router();
const authMiddleware = require('../middleware/authMiddleware');
const companyContext = require('../middleware/companyContext');
const billTransactionsController = require('../controllers/billTransactionsController');
// Create & list
router.post('/', authMiddleware, companyContext, billTransactionsController.createTransaction);
router.get('/',  authMiddleware, companyContext, billTransactionsController.listTransactions);
// ---- Specific non-id routes MUST come before :id ----
router.get('/summary',          authMiddleware, companyContext, billTransactionsController.summaryTransactions);
router.get('/bills/:type/open', authMiddleware, companyContext, billTransactionsController.listOpenBills);
// Id routes (constrain the pattern so words like 'summary' won't match)
router.get('/:id([A-Za-z0-9-]+)',    authMiddleware, companyContext, billTransactionsController.getTransaction);
router.put('/:id([A-Za-z0-9-]+)',    authMiddleware, companyContext, billTransactionsController.updateTransaction);
router.delete('/:id([A-Za-z0-9-]+)', authMiddleware, companyContext, billTransactionsController.deleteTransaction);
module.exports = router;
