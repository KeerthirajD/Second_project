// controllers/dashboardController.js
const getCompanyConnection = require("../utils/companyDbManager");
const getModels = require("../utils/modelLoader");

exports.getDashboardStats = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const { Sale, Product } = getModels(conn);

    // Get product count
    const productCount = await Product.countDocuments({ company_id: companyId });

    // Get sales count
    const salesCount = await Sale.countDocuments({ company_id: companyId });

    // Get total sales amount
    const totalAmount = await Sale.aggregate([
      { $match: { company_id: companyId } },
      { $group: { _id: null, total: { $sum: "$total_amount" } } }
    ]);

    // Get recent sales (last 5)
    const recentSales = await Sale.find({ company_id: companyId })
      .sort({ createdAt: -1 })
      .limit(5)
      .select('invoice_number sale_date total_amount')
      .lean();

    const stats = {
      product_count: productCount,
      sales_count: salesCount,
      total_amount: totalAmount.length > 0 ? totalAmount[0].total : 0,
      recent_sales: recentSales
    };

    return res.json(stats);
  } catch (err) {
    console.error("getDashboardStats error:", err);
    return res.status(500).json({ error: err.message });
  }
};

