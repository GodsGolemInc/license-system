/**
 * Audit Routes
 * Audit log viewing endpoints
 */

const express = require('express');
const Database = require('better-sqlite3');
const config = require('../config');

const router = express.Router();

// Initialize database
let db;
try {
  db = new Database(config.database.path, { readonly: true });
} catch (error) {
  console.error('❌ Failed to open database:', error.message);
}

/**
 * GET /
 * Get audit logs with pagination and filtering
 */
router.get('/', (req, res) => {
  try {
    if (!db) {
      return res.status(503).json({
        success: false,
        error: {
          code: 'DATABASE_UNAVAILABLE',
          message: 'Database connection unavailable'
        },
        timestamp: new Date().toISOString()
      });
    }

    // Pagination parameters
    const page = parseInt(req.query.page || '1', 10);
    const limit = Math.min(
      parseInt(req.query.limit || '50', 10),
      config.pagination.maxLimit
    );
    const offset = (page - 1) * limit;

    // Filter parameters
    const userId = req.query.userId;
    const action = req.query.action;
    const serviceName = req.query.serviceName;
    const status = req.query.status;

    // Build query
    let query = 'SELECT * FROM audit_logs WHERE 1=1';
    const params = [];

    if (userId) {
      query += ' AND user_id = ?';
      params.push(userId);
    }

    if (action) {
      query += ' AND action = ?';
      params.push(action);
    }

    if (serviceName) {
      query += ' AND service_name = ?';
      params.push(serviceName);
    }

    if (status) {
      query += ' AND status = ?';
      params.push(status);
    }

    query += ' ORDER BY timestamp DESC LIMIT ? OFFSET ?';
    params.push(limit, offset);

    const logs = db.prepare(query).all(...params);

    // Get total count
    let countQuery = 'SELECT COUNT(*) as count FROM audit_logs WHERE 1=1';
    const countParams = [];

    if (userId) {
      countQuery += ' AND user_id = ?';
      countParams.push(userId);
    }

    if (action) {
      countQuery += ' AND action = ?';
      countParams.push(action);
    }

    if (serviceName) {
      countQuery += ' AND service_name = ?';
      countParams.push(serviceName);
    }

    if (status) {
      countQuery += ' AND status = ?';
      countParams.push(status);
    }

    const total = db.prepare(countQuery).get(...countParams).count;

    res.json({
      success: true,
      data: {
        logs,
        pagination: {
          page,
          limit,
          total,
          totalPages: Math.ceil(total / limit)
        }
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('❌ Error fetching audit logs:', error);
    res.status(500).json({
      success: false,
      error: {
        code: 'INTERNAL_ERROR',
        message: 'Failed to fetch audit logs'
      },
      timestamp: new Date().toISOString()
    });
  }
});

module.exports = router;
