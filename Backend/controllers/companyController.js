// controllers/companyController.js
const Company = require("../models/global/Company");
const getCompanyConnection = require("../utils/companyDbManager");
const mongoose = require("mongoose");
const { v4: uuidv4 } = require("uuid");
const initializeCompanyDb = require("../utils/initializeCompanyDb");
// ---------------- CREATE COMPANY ----------------
exports.createCompany = async (req, res) => {
  try {
    console.log("createCompany: headers =", {
      origin: req.headers.origin,
      contentType: req.headers["content-type"],
      auth: !!req.headers.authorization,
    });
    console.log("createCompany: raw body =", req.body);
    // Accept multiple possible keys and normalize / trim
    const body = req.body || {};
    const company_name = (body.company_name || body.name || "").toString().trim();
    const gst_number  = (body.gst_number  || body.gstNumber || "").toString().trim();
    const address     = (body.address     || body.addr || "").toString().trim();
    const missing = [];
    if (!company_name) missing.push("company_name");
    if (!gst_number) missing.push("gst_number");
    if (!address) missing.push("address");
    if (missing.length) {
      console.warn("createCompany: missing fields:", missing);
      return res.status(400).json({ error: `${missing.join(", ")} is required` });
    }
    // owner/creator from req.user if available
    const ownerId = req.user && req.user.id ? req.user.id : null;
    if (!ownerId) {
      // If you allow unauthenticated creation, skip this; otherwise return error.
      // return res.status(401).json({ error: "Unauthenticated: owner not found" });
    }
    const companyData = {
      company_id: uuidv4(),
      company_name,
      gst_number,
      address,
      owner_id: ownerId,
    };
    const company = new Company(companyData);
    await company.save();
    console.log("createCompany: saved:", { company_id: company.company_id, company_name: company.company_name });
    // normalized payload for frontend
    const payload = {
      company_id: company.company_id,
      company_name: company.company_name,
      gst_number: company.gst_number,
      address: company.address,
      created_at: company.createdAt ? company.createdAt.toISOString() : new Date().toISOString(),
    };
    return res.status(201).json(payload);
  } catch (err) {
    console.error("createCompany error:", err);
    if (err.name === "ValidationError") {
      return res.status(400).json({ error: err.message });
    }
    if (err.code === 11000) {
      return res.status(409).json({ error: "Duplicate company" });
    }
    return res.status(500).json({ error: "Internal Server Error" });
  }
};
// ---------------- GET COMPANIES ----------------
exports.getCompanies = async (req, res) => {
  try {
    console.log("getCompanies: req.user =", req.user);
    if (req.user?.role !== "admin") {
      console.log("getCompanies: User is not admin, role =", req.user?.role);
      return res.status(403).json({ error: "Only admins can view companies" });
    }
    console.log("getCompanies: Looking for companies with owner_id =", req.user.id);
    const companies = await Company.find({ owner_id: req.user.id }).select(
      "company_id company_name gst_number address createdAt"
    );
    console.log("getCompanies: Found", companies.length, "companies");
    return res.json({ companies });
  } catch (err) {
    console.error("getCompanies error:", err);
    return res.status(500).json({ error: "Server error" });
  }
};
