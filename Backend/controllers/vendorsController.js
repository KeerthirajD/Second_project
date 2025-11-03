// backend/controllers/vendorsController.js
const { v4: uuidv4 } = require('uuid');
const getCompanyConnection = require('../utils/companyDbManager');

// Safe helper to get or create Vendor model on a tenant connection
function getVendorModel(conn) {
  // If already registered on this connection, reuse it
  if (conn.models && conn.models.Vendor) return conn.models.Vendor;

  // Load schema from the model file (works whether file exports a model or we grab its schema)
  let schema = null;
  try {
    // If your models/vendor.js uses module.exports = mongoose.model('Vendor', vendorSchema);
    // we can still access the schema via .schema
    const exported = require('../models/vendor');
    schema = exported.schema || exported.model?.schema || null;
  } catch (e) {
    // Fallback: require again (shouldn't happen unless path is wrong)
    const exported = require('../models/vendor');
    schema = exported.schema || exported.model?.schema || null;
  }
  if (!schema) {
    throw new Error('Vendor schema not found (../models/vendor). Ensure the model file exists.');
  }

  try {
    return conn.model('Vendor', schema);
  } catch (e) {
    // Race-safe: if another request registered it in the meantime
    return conn.models.Vendor;
  }
}

/**
 * POST /api/vendors
 * Body: { name, gst_number?, phone?, email?, address?, vendor_id? }
 */
exports.createVendor = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const username = String(req.user.username || 'system');
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Vendor = getVendorModel(conn);

    const {
      vendor_id,
      name,
      gst_number,
      phone,
      email,
      address,
    } = req.body || {};

    if (!name || String(name).trim().length === 0) {
      return res.status(400).json({ error: 'name is required' });
    }

    // Generate vendor_id if not provided
    const id = (vendor_id && String(vendor_id).trim()) || `V-${uuidv4().slice(0, 8)}`;

    // Enforce uniqueness within company (friendly error if clash)
    const existing = await Vendor.findOne({ vendor_id: id, company_id: companyId }).lean();
    if (existing) {
      return res.status(409).json({ error: 'vendor_id already exists for this company', vendor_id: id });
    }

    const doc = new Vendor({
      vendor_id: id,
      name: String(name).trim(),
      gst_number: gst_number || '',
      phone: phone || '',
      email: email || '',
      address: address || '',
      company_id: companyId,
      created_by: username,
    });

    await doc.save();
    return res.status(201).json({ message: 'Vendor created', vendor: doc });
  } catch (err) {
    console.error('createVendor error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

/**
 * GET /api/vendors
 * Query:
 *  - q: text search (name, gst_number, phone, email)
 *  - limit, skip: pagination
 *  - sort: comma list, e.g. "name,-createdAt"
 */
exports.listVendors = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Vendor = getVendorModel(conn);

    const { q, limit, skip, sort } = req.query || {};
    const match = { company_id: companyId };
    if (q && String(q).trim().length > 0) {
      const rx = new RegExp(String(q).trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
      match.$or = [
        { name: rx },
        { gst_number: rx },
        { phone: rx },
        { email: rx },
        { vendor_id: rx },
      ];
    }

    let cursor = Vendor.find(match);
    // sorting
    if (sort) {
      const sortSpec = {};
      String(sort).split(',').forEach(part => {
        const s = part.trim();
        if (!s) return;
        if (s.startsWith('-')) sortSpec[s.slice(1)] = -1;
        else sortSpec[s] = 1;
      });
      if (Object.keys(sortSpec).length > 0) cursor = cursor.sort(sortSpec);
    } else {
      cursor = cursor.sort({ createdAt: -1 });
    }

    // pagination
    const lim = Math.min(Math.max(parseInt(limit || '50', 10), 1), 200);
    const sk = Math.max(parseInt(skip || '0', 10), 0);
    cursor = cursor.skip(sk).limit(lim);

    const [items, total] = await Promise.all([
      cursor.lean(),
      Vendor.countDocuments(match),
    ]);

    return res.json({
      total,
      count: items.length,
      items,
      page: Math.floor(sk / lim) + 1,
      pageSize: lim,
    });
  } catch (err) {
    console.error('listVendors error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

/**
 * GET /api/vendors/:id
 * :id can be vendor_id or Mongo _id
 */
exports.getVendor = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Vendor = getVendorModel(conn);

    const rawId = String(id).trim();

    let doc = await Vendor.findOne({ vendor_id: rawId, company_id: companyId }).lean();
    if (!doc) {
      // try by _id
      try {
        doc = await Vendor.findOne({ _id: rawId, company_id: companyId }).lean();
      } catch (_) {}
    }

    if (!doc) return res.status(404).json({ error: 'Vendor not found' });
    return res.json(doc);
  } catch (err) {
    console.error('getVendor error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

/**
 * PUT /api/vendors/:id
 * Body: any updatable fields (name, gst_number, phone, email, address)
 * :id is vendor_id (preferred) or _id
 */
exports.updateVendor = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { id } = req.params;
    const updates = req.body || {};
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Vendor = getVendorModel(conn);

    const rawId = String(id).trim();

    const queryByVendorId = { vendor_id: rawId, company_id: companyId };
    let doc = await Vendor.findOneAndUpdate(queryByVendorId, { $set: updates }, { new: true }).lean();

    if (!doc) {
      // try by _id
      try {
        doc = await Vendor.findOneAndUpdate({ _id: rawId, company_id: companyId }, { $set: updates }, { new: true }).lean();
      } catch (_) {}
    }

    if (!doc) return res.status(404).json({ error: 'Vendor not found' });
    return res.json({ message: 'Vendor updated', vendor: doc });
  } catch (err) {
    console.error('updateVendor error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};

/**
 * DELETE /api/vendors/:id
 * :id is vendor_id or _id
 */
exports.deleteVendor = async (req, res) => {
  try {
    const companyId = String(req.user.company_id);
    const { id } = req.params;
    const conn = req.companyConn || await getCompanyConnection(companyId);
    const Vendor = getVendorModel(conn);

    const rawId = String(id).trim();

    let doc = await Vendor.findOneAndDelete({ vendor_id: rawId, company_id: companyId });
    if (!doc) {
      try {
        doc = await Vendor.findOneAndDelete({ _id: rawId, company_id: companyId });
      } catch (_) {}
    }

    if (!doc) return res.status(404).json({ error: 'Vendor not found' });
    return res.json({ message: 'Vendor deleted' });
  } catch (err) {
    console.error('deleteVendor error:', err && (err.stack || err.message || err));
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
};
