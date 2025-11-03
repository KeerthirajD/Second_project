// middleware/companyContext.js
const mongoose = require("mongoose");
const getCompanyConnection = require("../utils/companyDbManager");
const Company = require("../models/global/Company"); // global Company model

function normalizeId(v) {
  if (v === undefined || v === null) return null;
  const s = String(v).trim();
  if (!s) return null;
  const lower = s.toLowerCase();
  if (lower === "undefined" || lower === "null" || lower === "nan") return null;
  return s;
}

function normalizeName(v) {
  if (v === undefined || v === null) return "";
  return String(v).trim();
}

module.exports = async (req, res, next) => {
  try {
    // temporary debug: show incoming company headers
    const rawHeaders = {
      'x-company-id': req.headers['x-company-id'],
      'company_id': req.headers['company_id'],
      'x-company': req.headers['x-company'],
      'companyid': req.headers['companyid'],
      'company-id': req.headers['company-id'],
      'x-company-name': req.headers['x-company-name'],
      'company_name': req.headers['company_name'],
      'company-name': req.headers['company-name']
    };
    console.log('companyContext: incoming company headers:', rawHeaders);

    const headerCompanyId = normalizeId(
      req.headers["x-company-id"] ||
      req.headers["company_id"] ||
      req.headers["x-company"] ||
      req.headers["companyid"] ||
      req.headers["company-id"]
    );

    const headerCompanyName = normalizeName(
      req.headers["company_name"] ||
      req.headers["x-company-name"] ||
      req.headers["company-name"]
    );

    const user = req.user || null;
    const tokenCompanyId = user ? normalizeId(user.company_id) : null;
    const tokenCompanyName = user ? normalizeName(user.company_name || user.companyName || "") : "";

    const companyId = headerCompanyId || tokenCompanyId;
    console.log('companyContext: derived companyId ->', companyId, '(headerCompanyId:', headerCompanyId, ', tokenCompanyId:', tokenCompanyId, ')');
    if (!companyId) {
      return res.status(400).json({ error: "Valid company_id is required" });
    }

    let companyName = headerCompanyName || tokenCompanyName || "";

    // If companyName missing, try to lookup in global Company safely (avoid casting errors)
    if (!companyName) {
      try {
        const q = { $or: [{ company_id: companyId }] };
        if (mongoose.Types.ObjectId.isValid(companyId)) {
          q.$or.push({ _id: mongoose.Types.ObjectId(companyId) });
        }
        const doc = await Company.findOne(q).select("company_name").lean();
        if (doc && doc.company_name) companyName = String(doc.company_name);
      } catch (e) {
        // non-fatal (log for debugging)
        console.warn("companyContext: unable to lookup company_name:", e && e.message);
      }
    }

    // get connection (companyDbManager may accept companyName too; this call works if your manager signature is getCompanyConnection(companyId) )
    req.companyConn = await getCompanyConnection(companyId, companyName);

    req.company_id = companyId;
    req.company_name = companyName || null;
    console.log('companyContext: set req.company_id =', req.company_id, ', req.company_name =', req.company_name);

    if (!req.user) req.user = {};
    req.user.company_id = companyId;
    if (companyName) req.user.company_name = companyName;

    return next();
  } catch (err) {
    console.error("companyContext error:", err && (err.stack || err.message || err));
    return res.status(500).json({ error: "Internal server error" });
  }
};
