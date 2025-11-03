// testConnection.js
const getCompanyConnection = require("./utils/companyDbManager");

async function testConnection() {
  try {
    console.log("Testing company connection...");
    const conn = await getCompanyConnection("test_company_id");
    console.log("✅ Connection successful!");
    await conn.close();
  } catch (error) {
    console.error("❌ Connection failed:", error.message);
  }
}

testConnection();