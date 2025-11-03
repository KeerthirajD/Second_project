// backend/utils/modelLoader.js
// Auto-load all model files from ../models and register them on a provided mongoose connection.
// Returns a map of registered models: { ModelName: Model }

const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');

const MODELS_DIR = path.join(__dirname, '..', 'models');

function toPascalCase(filename) {
  // e.g. "sale.js" -> "Sale", "bill-transaction.js" -> "BillTransaction"
  const name = filename.replace(/\.[^/.]+$/, ''); // strip ext
  return name
    .split(/[\s-_\.]+/)
    .map(s => s.charAt(0).toUpperCase() + s.slice(1))
    .join('');
}

function tryRequire(fullPath) {
  try {
    // require is cached; this will throw if module not found or broken
    return require(fullPath);
  } catch (err) {
    return { __requireError: err };
  }
}

function registerExportOnConn(conn, exportObj, inferredName) {
  // exportObj could be:
  //  - a Mongoose Model (function with .modelName, .schema)
  //  - an object { schema: Schema, model: Model, modelName: 'X' }
  //  - a Schema directly
  //  - something else (ignore)
  try {
    if (!exportObj) return null;

    // If require failed, exportObj.__requireError present
    if (exportObj.__requireError) throw exportObj.__requireError;

    // If it's already a Mongoose Model instance
    if (typeof exportObj === 'function' && exportObj.modelName && exportObj.schema) {
      const name = exportObj.modelName || inferredName;
      // If model exists on this conn, reuse
      if (conn.models && conn.models[name]) return conn.models[name];
      return conn.model(name, exportObj.schema);
    }

    // If object shape { model: Model } or { modelName, schema }
    if (exportObj.model && typeof exportObj.model === 'function' && exportObj.model.modelName) {
      const name = exportObj.model.modelName || exportObj.modelName || inferredName;
      if (conn.models && conn.models[name]) return conn.models[name];
      return conn.model(name, exportObj.model.schema || (exportObj.schema || exportObj.model.schema));
    }

    // If exported is a schema or { schema: Schema }
    if (exportObj.schema && exportObj.schema.constructor && exportObj.schema.constructor.name === 'Schema') {
      const name = exportObj.modelName || inferredName;
      if (conn.models && conn.models[name]) return conn.models[name];
      return conn.model(name, exportObj.schema);
    }

    // If directly exported a Schema
    if (exportObj.constructor && exportObj.constructor.name === 'Schema') {
      const name = inferredName;
      if (conn.models && conn.models[name]) return conn.models[name];
      return conn.model(name, exportObj);
    }

    // If exported a function that looks like a factory returning model on default connection,
    // try to use its modelName if present
    if (typeof exportObj === 'function' && exportObj.modelName) {
      const name = exportObj.modelName || inferredName;
      if (conn.models && conn.models[name]) return conn.models[name];
      return conn.model(name, exportObj.schema);
    }

    // If exportObj is a plain object where keys might contain a model class, try to detect
    // common keys
    const candidates = ['model', 'Model', 'schema', 'Schema', 'default'];
    for (const k of candidates) {
      if (exportObj[k]) {
        try {
          return registerExportOnConn(conn, exportObj[k], inferredName);
        } catch (e) {
          // continue
        }
      }
    }

    // Nothing we know how to register
    return null;
  } catch (err) {
    // bubble up
    throw err;
  }
}

/**
 * loadModelsForConnection(conn)
 *
 * - scans backend/models directory for .js files
 * - requires each file
 * - attempts to register each model or schema on the provided connection `conn`
 * - returns an object map of the registered models on that connection
 */
function loadModelsForConnection(conn) {
  if (!conn) throw new Error('A mongoose connection instance is required');

  const registered = {};

  let files = [];
  try {
    files = fs.readdirSync(MODELS_DIR);
  } catch (err) {
    console.warn('modelLoader: could not read models directory:', MODELS_DIR, err && err.message);
    return registered;
  }

  files.forEach(file => {
    if (!file.endsWith('.js')) return;
    const fullPath = path.join(MODELS_DIR, file);

    // Require the file and try to register
    const required = tryRequire(fullPath);
    const inferredName = toPascalCase(file);

    if (required && required.__requireError) {
      // Log but continue
      console.warn(`modelLoader: couldn't require "${file}"`, required.__requireError.message);
      // optionally attach stack if in debug
      // console.debug(required.__requireError.stack);
      return;
    }

    try {
      const model = registerExportOnConn(conn, required, inferredName);

      if (model) {
        const name = model.modelName || inferredName;
        registered[name] = model;
        // debug line
        // console.log(`modelLoader: registered ${name} from ${file}`);
      } else {
        // Could not register; try fallback: if the default connection already has it, use that schema
        // Attempt to use mongoose.models[inferredName] as fallback
        if (mongoose.models && mongoose.models[inferredName]) {
          // attach the same model schema to tenant conn
          const schema = mongoose.models[inferredName].schema;
          try {
            const modelOnConn = conn.models && conn.models[inferredName] ? conn.models[inferredName] : conn.model(inferredName, schema);
            registered[inferredName] = modelOnConn;
          } catch (e) {
            console.warn(`modelLoader: fallback registration failed for ${inferredName} from ${file}:`, e && e.message);
          }
        } else {
          // no way to register this file automatically
          // console.debug(`modelLoader: skipped ${file} (export not recognized)`);
        }
      }
    } catch (err) {
      console.warn(`modelLoader: failed to register model from ${file}:`, err && err.message);
    }
  });

  // Also ensure any models already present on the connection are included
  if (conn.modelNames && typeof conn.modelNames === 'function') {
    conn.modelNames().forEach(name => {
      if (!registered[name] && conn.models && conn.models[name]) {
        registered[name] = conn.models[name];
      }
    });
  }

  return registered;
}

module.exports = loadModelsForConnection;
