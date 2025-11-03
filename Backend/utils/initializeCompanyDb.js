// utils/initializeCompanyDb.js
const getCompanyConnection = require("./companyDbManager");
async function initializeCompanyDb(companyId) {
  const conn = await getCompanyConnection(companyId);
  // Initialize collections/schemas here if needed
  // For example:
  const UserSchema = require("../models/company/user").schema;
  conn.model("CompanyUser", UserSchema);
  console.log(`✅ Company DB initialized: ${companyId}`);
  return conn;
}
module.exports = initializeCompanyDb;