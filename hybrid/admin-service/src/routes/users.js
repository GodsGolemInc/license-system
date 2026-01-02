/**
 * Users Routes
 * User management endpoints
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
 * Get user list with pagination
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
      parseInt(req.query.limit || config.pagination.defaultLimit.toString(), 10),
      config.pagination.maxLimit
    );
    const offset = (page - 1) * limit;

    // Search parameter
    const search = req.query.search || '';

    // Build query
    let query = `
      SELECT
        u.user_id,
        u.email,
        u.created_at,
        u.last_login,
        u.is_active,
        u.role,
        s.plan_type,
        COUNT(l.license_id) as license_count
      FROM users u
      LEFT JOIN subscriptions s ON u.user_id = s.user_id AND s.status = 'active'
      LEFT JOIN licenses l ON s.subscription_id = l.subscription_id
    `;

    const params = [];

    if (search) {
      query += ' WHERE u.email LIKE ?';
      params.push(`%${search}%`);
    }

    query += `
      GROUP BY u.user_id
      ORDER BY u.created_at DESC
      LIMIT ? OFFSET ?
    `;

    params.push(limit, offset);

    const users = db.prepare(query).all(...params);

    // Get total count
    let countQuery = 'SELECT COUNT(*) as count FROM users';
    const countParams = [];

    if (search) {
      countQuery += ' WHERE email LIKE ?';
      countParams.push(`%${search}%`);
    }

    const total = db.prepare(countQuery).get(...countParams).count;

    res.json({
      success: true,
      data: {
        users,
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
    console.error('❌ Error fetching users:', error);
    res.status(500).json({
      success: false,
      error: {
        code: 'INTERNAL_ERROR',
        message: 'Failed to fetch users'
      },
      timestamp: new Date().toISOString()
    });
  }
});

/**
 * GET /:userId
 * Get user details
 */
router.get('/:userId', (req, res) => {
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

    const { userId } = req.params;

    // Get user info
    const user = db.prepare(`
      SELECT user_id, email, created_at, last_login, is_active, role
      FROM users
      WHERE user_id = ?
    `).get(userId);

    if (!user) {
      return res.status(404).json({
        success: false,
        error: {
          code: 'USER_NOT_FOUND',
          message: 'User not found'
        },
        timestamp: new Date().toISOString()
      });
    }

    // Get subscriptions
    const subscriptions = db.prepare(`
      SELECT subscription_id, plan_type, status, start_date, end_date
      FROM subscriptions
      WHERE user_id = ?
      ORDER BY start_date DESC
    `).all(userId);

    // Get licenses
    const licenses = db.prepare(`
      SELECT
        l.license_id,
        l.client_id,
        l.activated_at,
        l.last_validated,
        l.validation_count,
        l.is_active,
        s.plan_type
      FROM licenses l
      JOIN subscriptions s ON l.subscription_id = s.subscription_id
      WHERE s.user_id = ?
      ORDER BY l.activated_at DESC
    `).all(userId);

    // Get login attempts (last 10)
    const loginAttempts = db.prepare(`
      SELECT attempt_time, success, ip_address, failure_reason
      FROM login_attempts
      WHERE email = ?
      ORDER BY attempt_time DESC
      LIMIT 10
    `).all(user.email);

    res.json({
      success: true,
      data: {
        user,
        subscriptions,
        licenses,
        loginAttempts
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('❌ Error fetching user details:', error);
    res.status(500).json({
      success: false,
      error: {
        code: 'INTERNAL_ERROR',
        message: 'Failed to fetch user details'
      },
      timestamp: new Date().toISOString()
    });
  }
});

module.exports = router;
