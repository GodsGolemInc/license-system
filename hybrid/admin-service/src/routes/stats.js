/**
 * Statistics Routes
 * System statistics and analytics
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
 * Get system statistics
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

    // Total users
    const totalUsers = db.prepare('SELECT COUNT(*) as count FROM users').get().count;

    // Active users (logged in last 30 days)
    const thirtyDaysAgo = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000).toISOString();
    const activeUsers = db.prepare(
      'SELECT COUNT(*) as count FROM users WHERE last_login >= ?'
    ).get(thirtyDaysAgo).count;

    // Total licenses
    const totalLicenses = db.prepare('SELECT COUNT(*) as count FROM licenses').get().count;

    // Active licenses
    const activeLicenses = db.prepare(
      'SELECT COUNT(*) as count FROM licenses WHERE is_active = 1'
    ).get().count;

    // Plan distribution
    const planDistribution = db.prepare(`
      SELECT s.plan_type, COUNT(*) as count
      FROM subscriptions s
      WHERE s.status = 'active'
      GROUP BY s.plan_type
    `).all();

    const planDistributionMap = {};
    planDistribution.forEach(row => {
      planDistributionMap[row.plan_type] = row.count;
    });

    // Requests in last hour (from login_attempts as proxy)
    const oneHourAgo = new Date(Date.now() - 60 * 60 * 1000).toISOString();
    const requestsLastHour = db.prepare(
      'SELECT COUNT(*) as count FROM login_attempts WHERE attempt_time >= ?'
    ).get(oneHourAgo).count;

    // Requests in last 24 hours
    const oneDayAgo = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
    const requestsLastDay = db.prepare(
      'SELECT COUNT(*) as count FROM login_attempts WHERE attempt_time >= ?'
    ).get(oneDayAgo).count;

    // Average validation count (as proxy for response time)
    const avgValidations = db.prepare(
      'SELECT AVG(validation_count) as avg FROM licenses WHERE is_active = 1'
    ).get().avg || 0;

    res.json({
      success: true,
      data: {
        totalUsers,
        activeUsers,
        totalLicenses,
        activeLicenses,
        planDistribution: planDistributionMap,
        requestsLastHour,
        requestsLastDay,
        averageResponseTime: Math.round(avgValidations * 10) // Mock response time
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('❌ Error fetching stats:', error);
    res.status(500).json({
      success: false,
      error: {
        code: 'INTERNAL_ERROR',
        message: 'Failed to fetch statistics'
      },
      timestamp: new Date().toISOString()
    });
  }
});

module.exports = router;
