// utils/companyDbManager.js
const mongoose = require("mongoose");
require('dotenv').config();

const connections = {}; // cache

function sanitizeName(name) {
  if (!name) return "";
  // Normalize & remove accents, then keep letters, numbers, dash and underscore.
  return name
    .toString()
    .normalize('NFKD')
    .replace(/[^\w\s-]/g, '')   // remove special chars
    .trim()
    .replace(/\s+/g, '_')       // spaces -> underscore
    .replace(/-+/g, '-')        // collapse dashes
    .replace(/_+/g, '_')        // collapse underscores
    .substring(0, 50);          // limit length for safety
}

async function getCompanyConnection(companyId, companyName = "") {
  if (!companyId || companyId === "undefined") {
    throw new Error("Valid companyId is required");
  }

  // If cached, return existing connection
  if (connections[companyId]) return connections[companyId];

  const prefix = process.env.MONGO_URI_COMPANY_PREFIX;
  if (!prefix) throw new Error("MONGO_URI_COMPANY_PREFIX missing in .env");

  // build dbName: bm_company_<sanitizedName>_<id>  OR bm_company_<id> if no name
  const sanitized = sanitizeName(companyName);
  const suffix = sanitized ? `${sanitized}_${companyId}` : companyId;
  const dbName = `bm_company_${suffix}`;

  // uri: prefix should be like "mongodb://user:pass@host:27017/" (without DB)
  const uri = `${prefix}${dbName}`;

  console.log(`🔗 Connecting to company DB: ${dbName}`);

  try {
    const conn = mongoose.createConnection(uri, {
      useNewUrlParser: true,
      useUnifiedTopology: true,
      dbName,
    });

    // store before wait so duplicates don't attempt double-connections
    connections[companyId] = conn;

    // await connection open (resolve or reject)
    await new Promise((resolve, reject) => {
      conn.once('open', resolve);
      conn.once('error', reject);
    });

    conn.on("error", (err) => {
      console.error(`Company DB error [${companyId}]:`, err);
      delete connections[companyId];
    });

    conn.on("disconnected", () => {
      console.log(`Company DB disconnected [${companyId}]`);
      delete connections[companyId];
    });

    console.log(`Connected to company DB: ${dbName}`);
    return conn;
  } catch (err) {
    console.error(`Failed to connect to company DB [${companyId}]:`, err);
    delete connections[companyId];
    throw err;
  }
}

module.exports = getCompanyConnection;
