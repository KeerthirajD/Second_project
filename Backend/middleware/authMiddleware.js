// middleware/authMiddleware.js

const jwt = require("jsonwebtoken");
// const User = require("../models/User"); // OPTIONAL: enable if you want DB verification

module.exports = async function authMiddleware(req, res, next) {
  try {
    const header = req.headers.authorization || "";
    const token = header.startsWith("Bearer ") ? header.slice(7).trim() : null;
    if (!token) {
      return res.status(401).json({ message: "Unauthorized" });
    }

    let decoded;
    try {
      decoded = jwt.verify(token, process.env.JWT_SECRET);
      console.log("authMiddleware: token decoded:", decoded);
    } catch (err) {
      console.warn("authMiddleware: token verification failed:", err?.message);
      return res.status(401).json({ message: "Unauthorized" });
    }

    // Derive user info from token claims (fallback to common claim names)
    const userId = decoded.sub || decoded.id || decoded.userId || decoded._id || null;
    const role = (decoded.role || "companyUser").toString().toLowerCase();
    let companyId = decoded.company_id || decoded.companyId || decoded.cid || null;
    // If token lacks companyId, fallback to common headers so logs don't show null
    if (!companyId) {
      const headerCompanyId = req.headers["x-company-id"] ||
        req.headers["company_id"] ||
        req.headers["x-company"] ||
        req.headers["companyid"] ||
        req.headers["company-id"] || null;
      console.log("authMiddleware: headerCompanyId fallback:", headerCompanyId);
      if (headerCompanyId) {
        companyId = String(headerCompanyId).trim();
      }
    }
    const username = decoded.username || decoded.name || decoded.email || "";
    const name = decoded.name || decoded.username || decoded.email || "";

    // Optionally 
    

    // If not using DB verification, attach normalized token data
    req.user = {
      id: userId ? String(userId) : null,
      role: role || "companyUser",
      company_id: companyId ? String(companyId) : null,
      username: username || "",
      name: name || "",
    };
    console.log("authMiddleware: req.user set to:", req.user);

    if (!req.user.id) {
      // token didn't provide an identifier
      return res.status(401).json({ message: "Unauthorized" });
    }

    return next();
  } catch (err) {
    console.error("authMiddleware unexpected error:", err);
    return res.status(500).json({ message: "Internal server error" });
  }
};
