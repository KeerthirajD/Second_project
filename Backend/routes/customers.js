// backend/routes/customers.js
const router = require('express').Router();
const auth = require('../middleware/authMiddleware');
const companyContext = require('../middleware/companyContext');
const customers = require('../controllers/customersController');

router.get('/', auth, companyContext, customers.listCustomers);
router.post('/', auth, companyContext, customers.createCustomer);

module.exports = router;
