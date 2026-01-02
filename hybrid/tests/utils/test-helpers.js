/**
 * Test Helper Utilities
 * Common functions for integration and E2E tests
 */

const axios = require('axios');
const Database = require('better-sqlite3');
const path = require('path');
const { exec } = require('child_process');
const { promisify } = require('util');

const execAsync = promisify(exec);

// Service URLs (using 127.0.0.1 to force IPv4 instead of localhost which may resolve to IPv6)
const API_GATEWAY_URL = process.env.API_GATEWAY_URL || 'http://127.0.0.1:3000';
const AUTH_SERVICE_URL = process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3001';
const ADMIN_SERVICE_URL = process.env.ADMIN_SERVICE_URL || 'http://127.0.0.1:3002';
const DATABASE_PATH = process.env.DATABASE_PATH || path.join(__dirname, '../../shared/database/licenses.db');

// Test data
const TEST_USERS = {
  free: {
    email: 'free@example.com',
    password: 'password123',
    plan: 'free'
  },
  premium: {
    email: 'premium@example.com',
    password: 'password123',
    plan: 'premium_monthly'
  },
  enterprise: {
    email: 'enterprise@example.com',
    password: 'password123',
    plan: 'enterprise_monthly'
  }
};

/**
 * Wait for service to be healthy
 * @param {string} url - Service health endpoint URL
 * @param {number} maxRetries - Maximum retry attempts
 * @param {number} delay - Delay between retries in ms
 * @returns {Promise<boolean>} True if healthy
 */
async function waitForService(url, maxRetries = 30, delay = 1000) {
  for (let i = 0; i < maxRetries; i++) {
    try {
      const response = await axios.get(url, {
        timeout: 5000,
        validateStatus: () => true // Accept any status code
      });
      if (response.status === 200 && response.data.status) {
        console.log(`✅ Service at ${url} is healthy`);
        return true;
      }
    } catch (error) {
      console.log(`⏳ Waiting for service at ${url} (attempt ${i + 1}/${maxRetries}): ${error.message}`);
    }
    await sleep(delay);
  }
  throw new Error(`Service at ${url} did not become healthy after ${maxRetries} retries`);
}

/**
 * Sleep for specified milliseconds
 * @param {number} ms - Milliseconds to sleep
 */
function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

/**
 * Clean test database
 */
function cleanDatabase() {
  const db = new Database(DATABASE_PATH);

  try {
    // Delete test data (keep demo accounts)
    db.exec(`
      DELETE FROM licenses WHERE client_id LIKE 'test-%';
      DELETE FROM login_attempts WHERE email LIKE 'test-%';
      DELETE FROM audit_logs WHERE user_id LIKE 'test-%';
    `);
  } finally {
    db.close();
  }
}

/**
 * Create test user in database
 * @param {object} userData - User data
 * @returns {string} User ID
 */
function createTestUser(userData) {
  const db = new Database(DATABASE_PATH);

  try {
    const userId = `test-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
    const hashedPassword = '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/LewY5GyYWr0pHGFKG'; // password123

    db.prepare(`
      INSERT INTO users (user_id, email, password_hash, created_at, last_login, is_active, role)
      VALUES (?, ?, ?, datetime('now'), NULL, 1, 'user')
    `).run(userId, userData.email, hashedPassword);

    // Create subscription
    const subscriptionId = `sub-${userId}`;
    db.prepare(`
      INSERT INTO subscriptions (subscription_id, user_id, plan_type, status, start_date, end_date, payment_method, payment_id)
      VALUES (?, ?, ?, 'active', datetime('now'), datetime('now', '+1 year'), 'test', 'test-payment')
    `).run(subscriptionId, userId, userData.plan);

    return userId;
  } finally {
    db.close();
  }
}

/**
 * Activate license via API
 * @param {string} email - User email
 * @param {string} password - User password
 * @param {string} clientId - Client ID
 * @returns {Promise<object>} Activation response
 */
async function activateLicense(email, password, clientId) {
  const response = await axios.post(`${API_GATEWAY_URL}/api/v1/license/activate`, {
    email,
    password,
    client_id: clientId
  });
  return response.data;
}

/**
 * Validate license via API
 * @param {string} activationKey - JWT token
 * @returns {Promise<object>} Validation response
 */
async function validateLicense(activationKey) {
  const response = await axios.get(`${API_GATEWAY_URL}/api/v1/license/validate`, {
    headers: {
      'Authorization': `Bearer ${activationKey}`
    }
  });
  return response.data;
}

/**
 * Call echo service via API
 * @param {string} activationKey - JWT token
 * @param {string} message - Message to echo
 * @returns {Promise<object>} Echo response
 */
async function callEchoService(activationKey, message) {
  const response = await axios.post(`${API_GATEWAY_URL}/api/v1/service/echo`, {
    message
  }, {
    headers: {
      'Authorization': `Bearer ${activationKey}`
    }
  });
  return response.data;
}

/**
 * Get admin stats via API
 * @returns {Promise<object>} Stats response
 */
async function getAdminStats() {
  const response = await axios.get(`${ADMIN_SERVICE_URL}/api/v1/admin/stats`);
  return response.data;
}

/**
 * Get admin users via API
 * @param {object} params - Query parameters
 * @returns {Promise<object>} Users response
 */
async function getAdminUsers(params = {}) {
  const response = await axios.get(`${ADMIN_SERVICE_URL}/api/v1/admin/users`, { params });
  return response.data;
}

/**
 * Get admin audit logs via API
 * @param {object} params - Query parameters
 * @returns {Promise<object>} Audit logs response
 */
async function getAdminAuditLogs(params = {}) {
  const response = await axios.get(`${ADMIN_SERVICE_URL}/api/v1/admin/audit-logs`, { params });
  return response.data;
}

/**
 * Start Docker Compose services
 */
async function startServices() {
  const cwd = path.join(__dirname, '../..');
  await execAsync('docker-compose up -d', { cwd });
  await sleep(5000); // Wait for services to initialize
}

/**
 * Stop Docker Compose services
 */
async function stopServices() {
  const cwd = path.join(__dirname, '../..');
  await execAsync('docker-compose down', { cwd });
}

module.exports = {
  // Constants
  API_GATEWAY_URL,
  AUTH_SERVICE_URL,
  ADMIN_SERVICE_URL,
  DATABASE_PATH,
  TEST_USERS,

  // Utilities
  waitForService,
  sleep,
  cleanDatabase,
  createTestUser,

  // API Helpers
  activateLicense,
  validateLicense,
  callEchoService,
  getAdminStats,
  getAdminUsers,
  getAdminAuditLogs,

  // Service Management
  startServices,
  stopServices
};
