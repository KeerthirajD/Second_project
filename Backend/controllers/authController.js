// controllers/authController.js
const bcrypt = require("bcryptjs");
const jwt = require("jsonwebtoken");
const Admin = require("../models/global/Admin");
const Company = require("../models/global/Company");
const UserDirectory = require("../models/global/UserDirectory");
// ---------------- REGISTER ADMIN ----------------
exports.registerAdmin = async (req, res) => {
  try {
    const { email, password, name } = req.body;
    if (!email || !password || !name) {
      return res.status(400).json({ error: "name, email and password are required" });
    }
    const existing = await Admin.findOne({ email }).lean();
    if (existing) {
      return res.status(409).json({ error: "Admin with this email already exists" });
    }
    const hash = await bcrypt.hash(password, 10);
    const admin = await new Admin({ email, password: hash, name }).save();
    return res.status(201).json({
      message: "Admin registered",
      admin_id: admin._id.toString(),
    });
  } catch (err) {
    console.error("registerAdmin error:", err);
    return res.status(500).json({ error: "Internal server error" });
  }
};
// ---------------- UNIFIED LOGIN ----------------
exports.login = async (req, res) => {
  try {
    const { email, password, company_id } = req.body;
    if (!email || !password) {
      return res.status(400).json({ error: "email and password are required" });
    }

    // ---------- 1. Try admin login ----------
    const admin = await Admin.findOne({ email }).lean();
    if (admin) {
      const ok = await bcrypt.compare(password, admin.password);
      if (!ok) return res.status(401).json({ error: "Invalid credentials" });

      const payload = {
        id: admin._id.toString(),
        email: admin.email,
        role: "admin",
        username: admin.name || admin.email,
      };

      const token = jwt.sign(payload, process.env.JWT_SECRET, { expiresIn: "8h" });

      const companies = await Company.find({ owner_id: admin._id })
        .select("company_id company_name gst_number address")
        .lean();

      return res.json({
        token,
        role: "admin",
        companies: companies.map((c) => ({
          company_id: String(c.company_id || c._id),
          company_name: c.company_name,
          gst_number: c.gst_number || null,
          address: c.address || null,
        })),
      });
    }
    // ---------- 2. Try company user login ----------
    const user = await UserDirectory.findOne({ email }).lean();
    if (!user) return res.status(404).json({ error: "User not found" });
    const ok = await bcrypt.compare(password, user.password);
    if (!ok) return res.status(401).json({ error: "Invalid credentials" });
    // Ensure they are linked to a company
    let comp = null;
    if (company_id) {
      comp = user.companies.find((c) => c.company_id === company_id);
      if (!comp) {
        return res.status(403).json({ error: "User does not belong to this company" });
      }
    } else if (user.companies.length > 0) {
      // Auto-select first company if none provided
      comp = user.companies[0];
    }
    if (!comp) {
      return res.status(400).json({ error: "No valid company assigned to user" });
    }
    const payload = {
      id: user._id.toString(),
      email: user.email,
      role: "companyUser",
      company_id: comp.company_id,
      companyRole: comp.role || "user",
    };
    const token = jwt.sign(payload, process.env.JWT_SECRET, { expiresIn: "8h" });
    return res.json({
      token,
      role: "companyUser",
      company_id: comp.company_id,
    });
  } catch (err) {
    console.error("login error:", err);
    return res.status(500).json({ error: "Internal server error" });
  }
};
// ---------------- DEPRECATED: COMPANY USER LOGIN ----------------
// controllers/authController.js (companyUserLogin)
exports.companyUserLogin = async (req, res) => {
  try {
    const { email, password, company_id } = req.body;
    if (!email || !password || !company_id) {
      return res.status(400).json({ error: "email, password, and company_id are required" });
    }
    const user = await UserDirectory.findOne({ email }).lean();
    if (!user) return res.status(404).json({ error: "User not found" });
    const ok = await bcrypt.compare(password, user.password);
    if (!ok) return res.status(401).json({ error: "Invalid credentials" });
    // ensure user is a member of the requested company and determine role
    const comp = (user.companies || []).find((c) => String(c.company_id) === String(company_id));
    if (!comp) {
      return res.status(403).json({ error: "User does not belong to this company" });
    }
    const companyDoc = await Company.findOne({ company_id: company_id }).lean();
    const company_name = companyDoc ? companyDoc.company_name : null;
    // sign token and include company_id + companyRole in payload
    const payload = {
      id: user._id.toString(),
      email: user.email,
      role: comp.role || "companyUser",
      company_id,       // top-level role type
    };
    const token = jwt.sign(payload, process.env.JWT_SECRET, { expiresIn: "8h" });
    // Optionally find company name to send (use your global Company collection)
    return res.json({
      token,
      role: payload.role ,
      company_id,
      company_name: company_name,
    });
  } catch (err) {
    console.error("companyUserLogin error:", err);
    return res.status(500).json({ error: "Internal server error" });
  }
};
