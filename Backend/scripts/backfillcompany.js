// scripts/combinedBackfill.js
require("dotenv").config();
const mongoose = require("mongoose");
const getCompanyConnection = require("../utils/companyDbManager");
const initializeCompanyDb = require("../utils/initializeCompanyDb");
const Company = require("../models/global/Company");
const UserDirectory = require("../models/global/UserDirectory");

async function updateGlobalMissingCompanyIds(companyOverride) {
  // This part replicates your original backfillcompany.js behavior
  try {
    const Product = require("../models/product");
    const Sale = require("../models/sale");
    const SalesItem = require("../models/salesItem");

    const COMPANY = companyOverride || process.argv[2] || "DEFAULT_CO";
    const USER_ID = "seed";
    const USERNAME = "seed";

    const commonSet = { company_id: COMPANY, created_by_id: USER_ID, created_by: USERNAME };

    const pr = await Product.updateMany({ company_id: { $exists: false } }, { $set: commonSet });
    const sr = await Sale.updateMany({ company_id: { $exists: false } }, { $set: commonSet });
    const ir = await SalesItem.updateMany({ company_id: { $exists: false } }, { $set: commonSet });

    console.log("Global collections patched:");
    console.log("  Products updated:", pr.modifiedCount);
    console.log("  Sales updated:", sr.modifiedCount);
    console.log("  SaleItems updated:", ir.modifiedCount);
  } catch (err) {
    console.warn("updateGlobalMissingCompanyIds warning:", err && (err.message || err));
  }
}

function getTenantModel(conn, schemaPath, modelName) {
  const schema = require(schemaPath).schema;
  return conn.models[modelName] || conn.model(modelName, schema);
}

async function processCompany(companyDoc) {
  const companyId = String(companyDoc.company_id || companyDoc._id);
  const companyName = companyDoc.company_name || "";

  console.log(`\n--- Processing company: ${companyName} (${companyId}) ---`);
  const conn = await getCompanyConnection(companyId);

  // Ensure tenant DB has models registered
  const Product = getTenantModel(conn, "../models/product", "Product");
  const Sale = getTenantModel(conn, "../models/sale", "Sale");
  const SalesItem = getTenantModel(conn, "../models/salesItem", "SalesItem");
  const CompanyUser = getTenantModel(conn, "../models/company/User", "CompanyUser");

  // 1) Ensure tenant items have company_id set (if missing)
  try {
    const commonSet = { company_id: companyId, created_by: "seed", created_by_id: "seed" };
    const pr = await Product.updateMany({ company_id: { $exists: false } }, { $set: commonSet });
    const sr = await Sale.updateMany({ company_id: { $exists: false } }, { $set: commonSet });
    const ir = await SalesItem.updateMany({ company_id: { $exists: false } }, { $set: commonSet });

    console.log(`  Tenant patched counts - products:${pr.modifiedCount}, sales:${sr.modifiedCount}, items:${ir.modifiedCount}`);
  } catch (err) {
    console.warn(`  Tenant update company_id warning for ${companyId}:`, err && err.message);
  }

  // 2) Sync company users into global UserDirectory
  try {
    const users = await CompanyUser.find({}).lean().exec();
    console.log(`  Found ${users.length} company users to sync`);

    for (const u of users) {
      try {
        if (!u.email) {
          console.warn(`    skipping user without email in company ${companyId}`, u);
          continue;
        }
        const email = String(u.email).toLowerCase();
        const existing = await UserDirectory.findOne({ email });

        const companyEntry = { company_id: companyId, role: u.role || "user" };

        if (existing) {
          const has = (existing.companies || []).some(c => String(c.company_id) === String(companyId));
          if (!has) {
            existing.companies.push(companyEntry);
            // if tenant user has hashed password, optionally update directory's password
            if (u.password) {
              existing.password = u.password;
            }
            await existing.save();
            console.log(`    Updated directory user: ${email} (added company)`);
          } else {
            // optionally update password if missing
            if (!existing.password && u.password) {
              existing.password = u.password;
              await existing.save();
              console.log(`    Directory user password filled: ${email}`);
            } else {
              // nothing to do
            }
          }
        } else {
          // create new directory record
          const newUd = new UserDirectory({
            email,
            password: u.password || undefined,
            companies: [companyEntry],
          });
          await newUd.save();
          console.log(`    Created directory user: ${email}`);
        }
      } catch (innerErr) {
        console.warn(`    Failed to sync user ${u.email} for company ${companyId}:`, innerErr && innerErr.message);
      }
    }
  } catch (err) {
    console.warn(`  Failed to read/sync company users for ${companyId}:`, err && err.message);
  }
}

(async () => {
  try {
    const globalUri = process.env.MONGO_URI_GLOBAL || process.env.MONGO_URI || process.env.MONGO_URI_GLOBAL;
    if (!globalUri) {
      console.error("Missing MONGO_URI_GLOBAL (or MONGO_URI) in .env. Aborting.");
      process.exit(1);
    }

    // connect to global db
    await mongoose.connect(globalUri, { useNewUrlParser: true, useUnifiedTopology: true });
    console.log("Connected to Global DB:", globalUri);

    // 0) optionally update global collections if user passed COMPANY override or used older script behavior
    const COMPANY_OVERRIDE = process.argv[2]; // optional first arg
    if (COMPANY_OVERRIDE) {
      console.log("Running global collection patch with COMPANY_OVERRIDE:", COMPANY_OVERRIDE);
      await updateGlobalMissingCompanyIds(COMPANY_OVERRIDE);
    } else {
      console.log("No COMPANY_OVERRIDE provided — skipping global collection patch step.");
    }

    // 1) fetch all companies from global Company collection
    const companies = await Company.find({}).lean().exec();
    console.log(`Found ${companies.length} companies in global DB.`);

    for (const c of companies) {
      try {
        await processCompany(c);
      } catch (err) {
        console.warn(`Error processing company ${c.company_name || c.company_id}:`, err && err.message);
      }
    }

    console.log("\nBackfill completed successfully.");
    process.exit(0);
  } catch (err) {
    console.error("Backfill encountered an error:", err && (err.stack || err.message || err));
    process.exit(1);
  }
})();
