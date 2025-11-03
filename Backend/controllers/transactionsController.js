// controllers/transactionsController.js
const getCompanyConnection = require("../utils/companyDbManager");
const getModels = require("../utils/modelLoader");

exports.createTransaction = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const { BillHistory } = getModels(conn);

    const { tx_type, date, notes, allocations } = req.body;

    if (!tx_type || !date || !allocations) {
      return res.status(400).json({ error: "tx_type, date, and allocations are required" });
    }

    const transaction = new BillHistory({
      company_id: companyId,
      tx_type,
      date: new Date(date),
      notes: notes || "",
      allocations: allocations || [],
      created_by: req.user.username,
      created_by_id: req.user.id
    });

    await transaction.save();

    return res.status(201).json({ message: "Transaction created", transaction });
  } catch (err) {
    console.error("createTransaction error:", err);
    return res.status(500).json({ error: err.message });
  }
};

exports.getBillAllocations = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { type, id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const { BillHistory } = getModels(conn);

    const allocations = await BillHistory.find({
      company_id: companyId,
      'allocations.bill_type': type,
      'allocations.bill_id': id
    }).lean();

    return res.json(allocations);
  } catch (err) {
    console.error("getBillAllocations error:", err);
    return res.status(500).json({ error: err.message });
  }
};

exports.listOpenBills = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { type } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const { Sale, Purchase } = getModels(conn);

    let bills = [];
    if (type === 'sale') {
      bills = await Sale.find({ 
        company_id: companyId,
        $or: [
          { outstanding_amount: { $gt: 0 } },
          { outstanding_amount: { $exists: false } }
        ]
      }).select('sale_id invoice_number total_amount outstanding_amount sale_date').lean();
    } else if (type === 'purchase') {
      bills = await Purchase.find({ 
        company_id: companyId,
        $or: [
          { outstanding_amount: { $gt: 0 } },
          { outstanding_amount: { $exists: false } }
        ]
      }).select('purchase_id bill_number total_amount outstanding_amount purchase_date').lean();
    }

    return res.json(bills);
  } catch (err) {
    console.error("listOpenBills error:", err);
    return res.status(500).json({ error: err.message });
  }
};

