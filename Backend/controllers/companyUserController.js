// controllers/companyUserController.js
const bcrypt = require("bcryptjs");
const { v4: uuidv4 } = require("uuid");
const getCompanyConnection = require("../utils/companyDbManager");
const UserDirectory = require("../models/global/UserDirectory"); // global directory model
// Helper: get CompanyUser model from tenant DB
function getCompanyUserModel(conn) {
  const schema = require("../models/company/user").schema;
  return conn.models.CompanyUser || conn.model("CompanyUser", schema);
}
async function syncToUserDirectory(createdUser, plainPassword) {
  try {
    if (!createdUser || !createdUser.email) return;
    const email = String(createdUser.email).toLowerCase();
    // Use existing hashed password (createdUser.password) if present; otherwise hash plainPassword
    let hashedPassword = createdUser.password;
    if (!hashedPassword) {
      const pw = plainPassword || Math.random().toString(36) + Date.now();
      hashedPassword = await bcrypt.hash(pw, 10);
    }
    const existing = await UserDirectory.findOne({ email });
    if (existing) {
      // ensure companies array contains this company
      const hasCompany = (existing.companies || []).some(
        (c) => String(c.company_id) === String(createdUser.company_id)
      );
      if (!hasCompany) {
        existing.companies.push({
          company_id: createdUser.company_id,
          role: createdUser.role || "user",
        });
      }
      // Optionally update password (we'll update only if a plain password was provided)
      if (plainPassword) existing.password = hashedPassword;
      await existing.save();
    } else {
      // create new directory user
      await new UserDirectory({
        email,
        password: hashedPassword,
        companies: [
          { company_id: createdUser.company_id, role: createdUser.role || "user" },
        ],
      }).save();
    }
  } catch (err) {
    // Warn but don't fail the creation in company DB
    console.warn("syncToUserDirectory warning:", err && (err.message || err));
  }
}
// ---------------- CREATE ----------------
exports.createCompanyUser = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const createdById = String(req.user.id);
    const createdByName = String(req.user.username || req.user.name || req.user.email || "admin");
    const conn = await getCompanyConnection(companyId);
    const CompanyUser = getCompanyUserModel(conn);
    // Check for duplicate email within this company
    const emailLower = (req.body.email || "").toString().toLowerCase();
    const existingUser = await CompanyUser.findOne({
      email: emailLower,
      company_id: companyId,
    });
    if (existingUser) {
      return res.status(400).json({ error: "User with this email already exists" });
    }
    const body = {
      ...req.body,
      user_id: uuidv4(), // Generate unique user_id
      company_id: companyId,
      created_by_id: createdById,
      created_by: createdByName,
      email: emailLower,
    };
    // hash password if provided
    let plainPassword = null;
    if (body.password) {
      plainPassword = body.password;
      body.password = await bcrypt.hash(body.password, 10);
    }
    const user = new CompanyUser(body);
    await user.save();
    // Prepare response object without password
    const userResponse = user.toObject();
    delete userResponse.password;
    // Sync to global UserDirectory (best-effort; do not fail main response)
    try {
      await syncToUserDirectory(
        {
          email: userResponse.email,
          company_id: userResponse.company_id,
          role: userResponse.role || "user",
          password: user.password, // hashed in DB instance (mongoose doc)
        },
        plainPassword // may be null
      );
    } catch (syncErr) {
      // already handled inside syncToUserDirectory with warn
      console.warn("createCompanyUser: syncToUserDirectory failed:", syncErr && syncErr.message);
    }
    return res.status(201).json({ message: "Company user created", user: userResponse });
  } catch (err) {
    console.error("createCompanyUser error:", err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || "Internal server error" });
  }
};
// ---------------- LIST ----------------
exports.getCompanyUsers = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = await getCompanyConnection(companyId);
    const CompanyUser = getCompanyUserModel(conn);
    const users = await CompanyUser.find({ company_id: companyId }).select("-password");
    return res.json(users);
  } catch (err) {
    console.error("getCompanyUsers error:", err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || "Internal server error" });
  }
};
// ---------------- DELETE ----------------
exports.deleteCompanyUser = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { id } = req.params; // expected user_id
    const conn = await getCompanyConnection(companyId);
    const CompanyUser = getCompanyUserModel(conn);
    const deleted = await CompanyUser.findOneAndDelete({ user_id: id, company_id: companyId });
    if (!deleted) {
      return res.status(404).json({ error: "User not found" });
    }

    // Also remove company reference from global UserDirectory (best-effort)
    try {
      const ud = await UserDirectory.findOne({ email: deleted.email });
      if (ud) {
        ud.companies = (ud.companies || []).filter(c => String(c.company_id) !== String(companyId));
        // If no more companies, you might optionally delete the directory user entirely — choose based on your policy.
        await ud.save();
      }
    } catch (syncErr) {
      console.warn("deleteCompanyUser: failed to update UserDirectory:", syncErr && syncErr.message);
    }
    return res.json({ message: "User deleted" });
  } catch (err) {
    console.error("deleteCompanyUser error:", err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || "Internal server error" });
  }
};

