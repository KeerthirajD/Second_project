// scripts/check_controller.js
console.log('Checking transactionsController...');
try {
  const ctrl = require('../controllers/transactionsController'); // run this from routes/ or adjust path
  console.log('Type:', typeof ctrl);
  console.log('Keys:', ctrl ? Object.keys(ctrl) : ctrl);
} catch (err) {
  console.error('Require error:', err && (err.stack || err.message));
}
