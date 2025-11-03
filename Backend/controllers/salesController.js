// controllers/salesController.js (patch for createSale)
const { v4: uuidv4 } = require("uuid");
const getCompanyConnection = require("../utils/companyDbManager");
const getModels = require("../utils/modelLoader");
exports.createSale = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const userId = String(req.user.id);
    const username = String(req.user.username);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const { Sale, SalesItem, Product, BillHistory } = getModels(conn);
    // incoming shape
    const incomingSale = { ...(req.body?.sale || {}) };
    const items = Array.isArray(req.body?.items) ? req.body.items : [];
    // ensure required company/user info
    incomingSale.company_id = companyId;
    incomingSale.created_by_id = userId;
    incomingSale.created_by = username;
    // <-- auto-fill company_name from middleware or user token if available
    incomingSale.company_name = incomingSale.company_name ||
                                req.company_name ||
                                (req.user && req.user.company_name) ||
                                "Unknown Company";
    // generate sale_id if not provided
    if (!incomingSale.sale_id || !String(incomingSale.sale_id).trim()) {
      incomingSale.sale_id = `S-${uuidv4().split('-')[0]}`;
    }
    // If client didn't supply invoice_number, use sale_id as fallback
    if (!incomingSale.invoice_number || !String(incomingSale.invoice_number).trim()) {
      incomingSale.invoice_number = incomingSale.sale_id;
    }
    // Compute totals from items if missing:
    let computedTotal = 0;
    let computedGst = 0;
    for (const it of items) {
      const qty = Number(it.quantity || 0);
      const rate = Number(it.rate || 0);
      const gstRate = Number(it.gst_rate ?? it.gstRate ?? 0);
      const amount = Number((qty * rate) || it.amount || 0);
      const gstAmount = Number((amount * (gstRate / 100)) || 0);
      const totalItem = Number((amount + gstAmount) || it.total_amount || 0);
      computedTotal += totalItem;
      computedGst += gstAmount;
    }
    // If client provided total_amount/total_gst, keep them; otherwise use computed values
    incomingSale.total_amount = (incomingSale.total_amount !== undefined && incomingSale.total_amount !== null)
      ? Number(incomingSale.total_amount)
      : Number(computedTotal);
    incomingSale.total_gst = (incomingSale.total_gst !== undefined && incomingSale.total_gst !== null)
      ? Number(incomingSale.total_gst)
      : Number(computedGst);
    // Basic validation: require invoice_number and a non-negative total_amount
    if (!incomingSale.invoice_number) {
      return res.status(400).json({ error: "invoice_number is required" });
    }
    if (Number.isNaN(incomingSale.total_amount) || incomingSale.total_amount < 0) {
      return res.status(400).json({ error: "total_amount is required and must be >= 0" });
    }
    // build and save sale doc
    const saleDoc = await new Sale({
      sale_id: incomingSale.sale_id,
      invoice_number: incomingSale.invoice_number,
      sale_date: incomingSale.sale_date ? new Date(incomingSale.sale_date) : new Date(),
      cust_vendor_id: incomingSale.cust_vendor_id || incomingSale.customer_id || '',
      bill_to: incomingSale.bill_to || '',
      ship_to: incomingSale.ship_to || '',
      total_amount: Number(incomingSale.total_amount),
      total_gst: Number(incomingSale.total_gst),
      total_cgst: Number(incomingSale.total_cgst || 0),
      total_sgst: Number(incomingSale.total_sgst || 0),
      total_igst: Number(incomingSale.total_igst || 0),
      round_off: Number(incomingSale.round_off || 0),
      payment_type: incomingSale.payment_type || 'cash',
      created_by_id: userId,
      created_by: username,
      company_id: companyId,
      company_name: incomingSale.company_name,
      outstanding_amount: incomingSale.total_amount,
      status: incomingSale.status || 'open'
    }).save();
    // create items (SalesItem) - generate item ids and save, update product stock like before
    for (const raw of items) {
      const qty = Number(raw.quantity || 0);
      const rate = Number(raw.rate || 0);
      const gstRate = Number(raw.gst_rate ?? raw.gstRate ?? 0);
      const amount = Number(raw.amount ?? (qty * rate) ?? 0);
      const gstAmount = Number((amount * gstRate / 100) || 0);
      const totalItem = Number(raw.total_amount ?? (amount + gstAmount));
      const itemDoc = {
        item_id: raw.item_id || uuidv4(),
        sale_id: saleDoc.sale_id,
        product_id: raw.product_id || null,
        item_name: raw.item_name || raw.description || 'Unknown',
        description: raw.description || '',
        unit: raw.unit || 'pcs',
        quantity: qty,
        rate,
        amount,
        gst_rate: gstRate,
        total_amount: totalItem,
        created_by: username,
        created_by_id: userId,
        company_id: companyId,
        company_name: incomingSale.company_name,
      };
      await new SalesItem(itemDoc).save();
      // decrement product stock if product exists — include company filter if Product is tenant-scoped
      if (itemDoc.product_id && qty !== 0) {
        try {
          await Product.updateOne(
            { product_id: itemDoc.product_id, company_id: companyId },
            { $inc: { current_stock: -qty } }
          );
        } catch (uErr) {
          console.warn('Product stock update failed for', itemDoc.product_id, uErr && (uErr.message || uErr));
          // continue — do not abort whole sale just because product stock update failed
        }
      }
    }
    // history
    await new BillHistory({
      type: 'create',
      billId: saleDoc.sale_id,
      action: `Bill created (Invoice ${saleDoc.invoice_number})`,
      created_by: username
    }).save();
    return res.status(201).json({ message: 'Sale created', sale: saleDoc });
  } catch (err) {
    console.error('createSale error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};
// ---------------- UPDATE ----------------
exports.updateSale = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const userId = String(req.user.id);
    const username = String(req.user.username);
    const { sale_id } = req.params;
    const conn = await getCompanyConnection(companyId);
    const { Sale, SalesItem, Product, BillHistory } = getModels(conn);
    // incoming sale + items
    const incomingSale = { ...(req.body?.sale || {}) };
    const incomingItems = Array.isArray(req.body?.items) ? req.body.items : [];
    const existing = await Sale.findOne({ sale_id, company_id: companyId });
    if (!existing) return res.status(404).json({ error: "Sale not found" });
    // ensure company info
    incomingSale.company_id = companyId;
    incomingSale.company_name = incomingSale.company_name || existing.company_name || "Unknown Company";
    // 1) restore stock for old items
    const oldItems = await SalesItem.find({ sale_id, company_id: companyId });
    for (const it of oldItems) {
      const qty = Number(it.quantity || 0);
      if (qty !== 0 && it.product_id) {
        await Product.updateOne(
          { product_id: it.product_id },
          { $inc: { current_stock: qty } }
        );
      }
    }
    // 2) remove old items
    await SalesItem.deleteMany({ sale_id, company_id: companyId });
    // 3) create new items by looking up product info
    let totalAmount = 0;
    let totalGst = 0;
    for (const raw of incomingItems) {
      const productId = raw.product_id || raw.productId;
      const quantity = Number(raw.quantity || 0);
      // Lookup product in tenant DB
      const prod = await Product.findOne({ product_id: productId }).lean();
      // If product not found, create a minimal item using incoming data (avoid crashing)
      const itemName = prod?.name || raw.item_name || "Unknown";
      const unit = prod?.unit || raw.unit || "pc";
      const rate = prod?.selling_price != null ? Number(prod.selling_price) : Number(raw.rate || 0);
      const gstRate = prod?.gst_rate != null ? Number(prod.gst_rate) : Number(raw.gst_rate || 0);
      const amount = Number((quantity * rate).toFixed(6));
      const gstAmount = Number((amount * (gstRate / 100)).toFixed(6));
      const total_item_amount = Number((amount + gstAmount).toFixed(6));
      const itemDoc = {
        item_id: uuidv4(),
        sale_id,
        product_id: productId || null,
        item_name: itemName,
        hsn_code: prod?.hsn_code || raw.hsn_code || null,
        product_type: prod?.product_type || raw.product_type || "product",
        unit,
        quantity,
        rate,
        amount,
        gst_rate: gstRate,
        cgst_amount: gstAmount / 2,
        sgst_amount: gstAmount / 2,
        igst_amount: 0,
        total_amount: total_item_amount,
        batch_no: raw.batch_no || null,
        expiry_date: raw.expiry_date ? new Date(raw.expiry_date) : null,
        created_by: username,
        created_by_id: userId,
        company_id: companyId,
        company_name: incomingSale.company_name,
      };
      await new SalesItem(itemDoc).save();
      // decrement product stock
      if (productId && quantity !== 0) {
        await Product.updateOne(
          { product_id: productId },
          { $inc: { current_stock: -quantity } }
        );
      }
      totalAmount += total_item_amount;
      totalGst += gstAmount;
    }
    // 4) update sale document (invoice_number and sale_date are optional)
    const saleUpdate = {
      ...incomingSale,
      total_amount: Number(totalAmount.toFixed(6)),
      total_gst: Number(totalGst.toFixed(6)),
      sale_date: incomingSale.sale_date ? new Date(incomingSale.sale_date) : existing.sale_date,
    };
    const updatedSale = await Sale.findOneAndUpdate(
      { sale_id, company_id: companyId },
      { $set: saleUpdate },
      { new: true }
    );
    // 5) history
    await new BillHistory({
      type: "update",
      billId: sale_id,
      action: "Bill updated",
      created_by: username,
    }).save();
    return res.json({ message: "Sale updated", sale: updatedSale });
  } catch (err) {
    console.error("updateSale error:", err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || "Internal server error" });
  }
};
// ---------------- DELETE ----------------
exports.deleteSale = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const username = String(req.user.username);
    const { sale_id } = req.params;
    const conn = await getCompanyConnection(companyId);
    const { Sale, SalesItem, Product, BillHistory } = getModels(conn);
    const existing = await Sale.findOne({ sale_id, company_id: companyId });
    if (!existing) return res.status(404).json({ error: "Sale not found" });
    const items = await SalesItem.find({ sale_id, company_id: companyId });
    for (const it of items) {
      await Product.updateOne(
        { product_id: it.product_id },
        { $inc: { current_stock: it.quantity } }
      );
    }
    await SalesItem.deleteMany({ sale_id, company_id: companyId });
    await Sale.findOneAndDelete({ sale_id, company_id: companyId });
    await new BillHistory({
      type: "delete",
      billId: sale_id,
      action: "Bill deleted",
      created_by: username,
    }).save();
    return res.json({ message: "Sale deleted successfully" });
  } catch (err) {
    console.error("deleteSale error:", err);
    return res.status(500).json({ error: err.message });
  }
};
// ---------------- LIST SALES ----------------
exports.getSales = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = await getCompanyConnection(companyId);
    const { Sale } = getModels(conn);
    const sales = await Sale.find({ company_id: companyId }).sort({ sale_date: -1 });
    return res.json(sales);
  } catch (err) {
    console.error("getSales error:", err);
    return res.status(500).json({ error: err.message });
  }
};
// ---------------- LIST SALE ITEMS ----------------
exports.getSaleItems = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { sale_id } = req.params;
    const conn = await getCompanyConnection(companyId);
    const { Sale, SalesItem } = getModels(conn);
    const sale = await Sale.findOne({ sale_id, company_id: companyId });
    if (!sale) return res.status(404).json({ error: "Sale not found" });
    const items = await SalesItem.find({ sale_id, company_id: companyId });
    return res.json(items);
  } catch (err) {
    console.error("getSaleItems error:", err);
    return res.status(500).json({ error: err.message });
  }
};
// ---------------- GET SINGLE SALE (DETAILS) ----------------
// controllers/salesController.js
// add this function (or replace existing getSale / getSaleDetails)
exports.getSaleDetails = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { sale_id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const { Sale, SalesItem } = getModels(conn);
    // find sale document
    const sale = await Sale.findOne({ sale_id, company_id: companyId }).lean();
    if (!sale) {
      return res.status(404).json({ error: "Sale not found" });
    }
    // find items (may be empty)
    const items = await SalesItem.find({ sale_id, company_id: companyId }).lean();
    // return consolidated shape
    return res.json({
      sale,
      items,
    });
  } catch (err) {
    console.error("getSaleDetails error:", err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || "Internal server error" });
  }
};
// ---------------- HISTORY ----------------
exports.getHistory = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { sale_id } = req.params;
    const conn = await getCompanyConnection(companyId);
    const { Sale, BillHistory } = getModels(conn);
    const sale = await Sale.findOne({ sale_id, company_id: companyId });
    if (!sale) return res.status(404).json({ error: "Sale not found" });
    const history = await BillHistory.find({ billId: sale_id }).sort({ createdAt: -1 });
    return res.json(history);
  } catch (err) {
    console.error("getHistory error:", err);
    return res.status(500).json({ error: err.message });
  }
};
// ---------------- SALES SUMMARY ----------------
exports.getSalesSummary = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const { Sale } = getModels(conn);
    const totalSales = await Sale.countDocuments({ company_id: companyId });
    const totalAmount = await Sale.aggregate([
      { $match: { company_id: companyId } },
      { $group: { _id: null, total: { $sum: "$total_amount" } } }
    ]);
    const summary = {
      total_sales: totalSales,
      total_amount: totalAmount.length > 0 ? totalAmount[0].total : 0,
      average_amount: totalSales > 0 ? (totalAmount.length > 0 ? totalAmount[0].total / totalSales : 0) : 0
    };
    return res.json(summary);
  } catch (err) {
    console.error("getSalesSummary error:", err);
    return res.status(500).json({ error: err.message });
  }
};