const { v4: uuidv4 } = require('uuid');
const getCompanyConnection = require('../utils/companyDbManager');

function getCustomerModel(conn) {
  // Load the model schema into the tenant connection
  return conn.models.Customer || require('../models/customer');
}

exports.createCustomer = async (req, res) => {
  try {
    const conn = req.companyConn || await getCompanyConnection(req.user.company_id);
    const Customer = getCustomerModel(conn);

    const cust = new Customer({
      customer_id: `CUST-${uuidv4().slice(0, 8)}`,
      ...req.body,
      company_id: req.user.company_id,
      created_by: req.user.username,
    });

    await cust.save();
    res.status(201).json(cust);
  } catch (err) {
    console.error("createCustomer error:", err);
    res.status(500).json({ error: err.message });
  }
};

exports.listCustomers = async (req, res) => {
  try {
    const conn = req.companyConn || await getCompanyConnection(req.user.company_id);
    const Customer = getCustomerModel(conn);

    const list = await Customer.find({ company_id: req.user.company_id }).lean();
    res.json(list);
  } catch (err) {
    console.error("listCustomers error:", err);
    res.status(500).json({ error: err.message });
  }
};
