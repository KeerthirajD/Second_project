// scripts/check_controllers.js
function dump(name, path) {
  try {
    const mod = require(path);
    console.log(`OK - ${name}:`, typeof mod, Object.keys(mod || {}));
  } catch (err) {
    console.error(`ERROR requiring ${name} (${path}):`, err && (err.stack || err.message));
  }
}

dump('billTransactionsController', '../controllers/billTransactionsController');
dump('transactionsController', '../controllers/transactionsController');
dump('authController', '../controllers/authController'); // optional
