/**
 * Standalone Auth Service v2.0 (JavaScript version)
 * Security Hardened with new features:
 * - 2FA (TOTP)
 * - License Transfer
 * - Usage Analytics
 * - Enhanced Admin Dashboard
 *
 * License: Apache-2.0
 * Copyright 2025 Gods & Golem, Inc.
 */

const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const crypto = require('crypto');
const Database = require('better-sqlite3');
const path = require('path');

const app = express();
const PORT = process.env.AUTH_SERVICE_PORT || 3001;
const DB_PATH = process.env.DB_PATH || path.join(__dirname, '../../shared/database/licenses.db');

// ✅ SECURITY: JWT_SECRET must be set from environment
const JWT_SECRET = process.env.JWT_SECRET;
if (!JWT_SECRET || JWT_SECRET.length < 32) {
  console.error('❌ SECURITY ERROR: JWT_SECRET environment variable must be set and be at least 32 characters!');
  console.error('   Example: JWT_SECRET="your-secure-secret-key-minimum-32-chars" npm start');
  process.exit(1);
}

// ✅ SECURITY: Rate limiting for login attempts (in-memory store)
const loginAttempts = new Map();
const MAX_LOGIN_ATTEMPTS = 5;
const LOGIN_WINDOW_MS = 15 * 60 * 1000; // 15 minutes

function checkLoginRateLimit(ip, email) {
  const key = `${ip}:${email}`;
  const now = Date.now();
  const attempts = loginAttempts.get(key) || [];

  // Remove old attempts
  const recentAttempts = attempts.filter(t => now - t < LOGIN_WINDOW_MS);
  loginAttempts.set(key, recentAttempts);

  return recentAttempts.length < MAX_LOGIN_ATTEMPTS;
}

function recordLoginAttempt(ip, email) {
  const key = `${ip}:${email}`;
  const attempts = loginAttempts.get(key) || [];
  attempts.push(Date.now());
  loginAttempts.set(key, attempts);
}

// ✅ SECURITY: Input sanitization for XSS prevention
function sanitizeInput(input) {
  if (typeof input !== 'string') return input;
  return input
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#x27;')
    .replace(/\//g, '&#x2F;')
    .replace(/`/g, '&#x60;');
}

// Middleware
app.use(express.json({ limit: '10kb' })); // ✅ SECURITY: Limit body size

// Initialize database
let db;
try {
  db = new Database(DB_PATH);
  console.log('✅ Database connected:', DB_PATH);

  // Seed demo accounts if empty
  const userCount = db.prepare('SELECT COUNT(*) as count FROM users').get().count;
  if (userCount === 0) {
    console.log('📝 Seeding demo accounts...');
    seedDemoAccounts();
  }
} catch (error) {
  console.error('❌ Database connection failed:', error.message);
  process.exit(1);
}

function seedDemoAccounts() {
  const hashedPassword = bcrypt.hashSync('password123', 12);
  const now = new Date().toISOString();

  const accounts = [
    { email: 'free@example.com', plan: 'free' },
    { email: 'premium@example.com', plan: 'premium_monthly' },
    { email: 'enterprise@example.com', plan: 'enterprise_monthly' }
  ];

  accounts.forEach(acc => {
    const userId = `user-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;

    db.prepare(`
      INSERT OR IGNORE INTO users (user_id, email, password_hash, created_at, is_active, role)
      VALUES (?, ?, ?, ?, 1, 'user')
    `).run(userId, acc.email, hashedPassword, now);

    const subscriptionId = `sub-${userId}`;
    db.prepare(`
      INSERT OR IGNORE INTO subscriptions (subscription_id, user_id, plan_type, status, start_date, end_date)
      VALUES (?, ?, ?, 'active', ?, datetime('now', '+1 year'))
    `).run(subscriptionId, userId, acc.plan, now);
  });

  console.log('✅ Demo accounts seeded');
}

// Health check
app.get('/health', (req, res) => {
  res.json({
    service: 'auth-service',
    status: 'healthy',
    version: '1.0.0',
    timestamp: new Date().toISOString(),
    uptime: process.uptime()
  });
});

// Activate license
app.post('/api/v1/license/activate', (req, res) => {
  try {
    const { email, password, client_id } = req.body;
    const clientIp = req.ip || req.headers['x-forwarded-for'] || req.connection.remoteAddress;

    if (!email || !password || !client_id) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_FIELDS', message: 'Email, password, and client_id are required' }
      });
    }

    // ✅ SECURITY: Check login rate limit
    if (!checkLoginRateLimit(clientIp, email)) {
      return res.status(429).json({
        success: false,
        error: {
          code: 'RATE_LIMIT_EXCEEDED',
          message: 'Too many login attempts. Please try again in 15 minutes.',
          retryAfter: 900
        }
      });
    }

    // Get user
    const user = db.prepare('SELECT * FROM users WHERE email = ?').get(email);
    if (!user) {
      // ✅ SECURITY: Record failed attempt
      recordLoginAttempt(clientIp, email);
      return res.status(401).json({
        success: false,
        error: { code: 'INVALID_CREDENTIALS', message: 'Invalid email or password' }
      });
    }

    // Verify password
    if (!bcrypt.compareSync(password, user.password_hash)) {
      // ✅ SECURITY: Record failed attempt
      recordLoginAttempt(clientIp, email);
      return res.status(401).json({
        success: false,
        error: { code: 'INVALID_CREDENTIALS', message: 'Invalid email or password' }
      });
    }

    // Get active subscription
    const subscription = db.prepare(`
      SELECT * FROM subscriptions
      WHERE user_id = ? AND status = 'active'
      ORDER BY start_date DESC LIMIT 1
    `).get(user.user_id);

    if (!subscription) {
      return res.status(403).json({
        success: false,
        error: { code: 'NO_ACTIVE_SUBSCRIPTION', message: 'No active subscription found' }
      });
    }

    // Generate JWT (include client_id to make each activation unique)
    const payload = {
      userId: user.user_id,
      email: user.email,
      plan: subscription.plan_type,
      clientId: client_id,
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + (365 * 24 * 60 * 60) // 1 year
    };

    const activationKey = jwt.sign(payload, JWT_SECRET);

    // Create/update license
    const now = new Date().toISOString();

    // Check if license already exists for this subscription + client
    const existingLicense = db.prepare(`
      SELECT license_id, activation_key FROM licenses
      WHERE subscription_id = ? AND client_id = ?
    `).get(subscription.subscription_id, client_id);

    let finalActivationKey;
    let finalLicenseId;

    if (existingLicense) {
      // Update existing license (reuse existing activation_key)
      finalActivationKey = existingLicense.activation_key;
      finalLicenseId = existingLicense.license_id;
      db.prepare(`
        UPDATE licenses
        SET activated_at = ?,
            last_validated = ?,
            validation_count = validation_count + 1,
            is_active = 1
        WHERE license_id = ?
      `).run(now, now, existingLicense.license_id);
    } else {
      // Create new license with new activation key
      finalLicenseId = `lic-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
      finalActivationKey = activationKey;
      db.prepare(`
        INSERT INTO licenses (license_id, subscription_id, client_id, activation_key, activated_at, last_validated, validation_count, is_active)
        VALUES (?, ?, ?, ?, ?, ?, 1, 1)
      `).run(finalLicenseId, subscription.subscription_id, client_id, activationKey, now, now);
    }

    // Update last_login
    db.prepare('UPDATE users SET last_login = ? WHERE user_id = ?').run(now, user.user_id);

    res.json({
      success: true,
      data: {
        user_id: user.user_id,
        email: user.email,
        plan: subscription.plan_type,
        license_id: finalLicenseId,
        client_id: client_id,
        activation_key: finalActivationKey,
        activated_at: now
      },
      timestamp: now
    });
  } catch (error) {
    console.error('Activation error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Validate license
app.get('/api/v1/license/validate', (req, res) => {
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_TOKEN', message: 'Authorization token required' }
      });
    }

    const token = authHeader.substring(7);

    // Verify JWT
    let payload;
    try {
      payload = jwt.verify(token, JWT_SECRET);
    } catch (error) {
      return res.status(401).json({
        success: false,
        error: { code: 'INVALID_TOKEN', message: 'Invalid or expired token' }
      });
    }

    // Get plan limits
    const planLimits = {
      free: { max_licenses: 1, api_rate_limit: 100, support_level: 'community' },
      premium_monthly: { max_licenses: 5, api_rate_limit: 1000, support_level: 'priority' },
      enterprise_monthly: { max_licenses: 999999, api_rate_limit: 10000, support_level: 'dedicated' }
    };

    const limits = planLimits[payload.plan] || planLimits.free;

    res.json({
      success: true,
      data: {
        valid: true,
        user: {
          user_id: payload.userId,
          email: payload.email,
          plan: payload.plan
        },
        plan: {
          name: payload.plan.replace('_', ' ').replace(/\b\w/g, l => l.toUpperCase()),
          description: 'Plan description',
          price: payload.plan === 'free' ? 'Free' : '$29.99/month'
        },
        limits,
        features: []
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Validation error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Echo service
app.post('/api/v1/service/echo', (req, res) => {
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_TOKEN', message: 'Authorization token required' }
      });
    }

    const token = authHeader.substring(7);
    const payload = jwt.verify(token, JWT_SECRET);
    const { message } = req.body;

    const response = {
      original: message,
      echo: message,
      uppercase: message.toUpperCase(),
      plan: payload.plan,
      user_id: payload.userId
    };

    // Premium feature
    if (payload.plan === 'premium_monthly' || payload.plan === 'enterprise_monthly') {
      response.premium_feature = message.split('').reverse().join('');
    }

    // Enterprise feature
    if (payload.plan === 'enterprise_monthly') {
      response.enterprise_feature = Buffer.from(message).toString('base64');
    }

    res.json({
      success: true,
      data: response,
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    res.status(401).json({
      success: false,
      error: { code: 'INVALID_TOKEN', message: 'Invalid token' }
    });
  }
});

// ============================================================
// v2.0 NEW FEATURES
// ============================================================

// ✅ TOTP Implementation (RFC 6238)
const TOTP_DIGITS = 6;
const TOTP_PERIOD = 30;
const BASE32_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

function base32Encode(buffer) {
  let bits = '';
  for (const byte of buffer) {
    bits += byte.toString(2).padStart(8, '0');
  }
  let result = '';
  for (let i = 0; i < bits.length; i += 5) {
    const chunk = bits.substr(i, 5).padEnd(5, '0');
    result += BASE32_ALPHABET[parseInt(chunk, 2)];
  }
  return result;
}

function base32Decode(encoded) {
  let bits = '';
  for (const char of encoded.toUpperCase()) {
    const index = BASE32_ALPHABET.indexOf(char);
    if (index === -1) continue;
    bits += index.toString(2).padStart(5, '0');
  }
  const bytes = [];
  for (let i = 0; i + 8 <= bits.length; i += 8) {
    bytes.push(parseInt(bits.substr(i, 8), 2));
  }
  return Buffer.from(bytes);
}

function generateTotpSecret() {
  return base32Encode(crypto.randomBytes(20));
}

function generateTotp(secret, timeCounter = null) {
  if (timeCounter === null) {
    timeCounter = Math.floor(Date.now() / 1000 / TOTP_PERIOD);
  }
  const secretBuffer = base32Decode(secret);
  const timeBuffer = Buffer.alloc(8);
  timeBuffer.writeBigInt64BE(BigInt(timeCounter));

  const hmac = crypto.createHmac('sha1', secretBuffer);
  hmac.update(timeBuffer);
  const hash = hmac.digest();

  const offset = hash[hash.length - 1] & 0x0f;
  const code = ((hash[offset] & 0x7f) << 24) |
               ((hash[offset + 1] & 0xff) << 16) |
               ((hash[offset + 2] & 0xff) << 8) |
               (hash[offset + 3] & 0xff);

  return (code % Math.pow(10, TOTP_DIGITS)).toString().padStart(TOTP_DIGITS, '0');
}

function verifyTotp(secret, code, window = 1) {
  const currentCounter = Math.floor(Date.now() / 1000 / TOTP_PERIOD);
  for (let i = -window; i <= window; i++) {
    if (generateTotp(secret, currentCounter + i) === code) {
      return true;
    }
  }
  return false;
}

function getTotpUri(secret, email, issuer = 'LicenseSystem') {
  return `otpauth://totp/${encodeURIComponent(issuer)}:${encodeURIComponent(email)}?secret=${secret}&issuer=${encodeURIComponent(issuer)}&algorithm=SHA1&digits=${TOTP_DIGITS}&period=${TOTP_PERIOD}`;
}

// ✅ Initialize v2.0 database tables
try {
  // Organizations table for multi-tenancy
  db.exec(`
    CREATE TABLE IF NOT EXISTS organizations (
      org_id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      slug TEXT UNIQUE NOT NULL,
      plan_type TEXT DEFAULT 'free',
      max_users INTEGER DEFAULT 5,
      max_licenses INTEGER DEFAULT 10,
      is_active INTEGER DEFAULT 1,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP,
      updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
      settings TEXT DEFAULT '{}'
    )
  `);

  db.exec(`
    CREATE TABLE IF NOT EXISTS usage_metrics (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      endpoint TEXT NOT NULL,
      request_count INTEGER DEFAULT 1,
      data_transferred INTEGER DEFAULT 0,
      response_time_ms REAL,
      timestamp TEXT DEFAULT CURRENT_TIMESTAMP
    )
  `);

  db.exec(`
    CREATE TABLE IF NOT EXISTS transfer_requests (
      transfer_id TEXT PRIMARY KEY,
      transfer_token TEXT UNIQUE NOT NULL,
      from_user_id TEXT NOT NULL,
      to_email TEXT NOT NULL,
      to_user_id TEXT,
      license_id TEXT NOT NULL,
      reason TEXT,
      status TEXT DEFAULT 'pending',
      expires_at TEXT NOT NULL,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP,
      completed_at TEXT
    )
  `);

  // Add 2FA columns to users table
  try {
    db.exec('ALTER TABLE users ADD COLUMN totp_secret TEXT');
  } catch (e) { /* Column exists */ }

  try {
    db.exec('ALTER TABLE users ADD COLUMN totp_secret_temp TEXT');
  } catch (e) { /* Column exists */ }

  try {
    db.exec('ALTER TABLE users ADD COLUMN two_factor_enabled INTEGER DEFAULT 0');
  } catch (e) { /* Column exists */ }

  // Add org_id column to users table for multi-tenancy
  try {
    db.exec('ALTER TABLE users ADD COLUMN org_id TEXT');
  } catch (e) { /* Column exists */ }

  // Add org_id column to subscriptions table
  try {
    db.exec('ALTER TABLE subscriptions ADD COLUMN org_id TEXT');
  } catch (e) { /* Column exists */ }

  console.log('✅ v2.0 database tables initialized (with multi-tenancy)');
} catch (error) {
  console.log('ℹ️  v2.0 tables may already exist:', error.message);
}

// ✅ Helper: Extract user from activation key
function getUserFromActivationKey(req) {
  const activationKey = req.headers['x-activation-key'];
  if (!activationKey) return null;

  try {
    return jwt.verify(activationKey, JWT_SECRET);
  } catch (e) {
    return null;
  }
}

// ✅ Helper: Check admin privileges
function isAdmin(payload) {
  return payload && payload.role === 'admin';
}

// ============================================================
// v2.0 API ENDPOINTS
// ============================================================

// 2FA Register
app.post('/api/v1/2fa/register', (req, res) => {
  try {
    const user = getUserFromActivationKey(req);
    if (!user) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_KEY', message: 'Activation key required' }
      });
    }

    // Check if 2FA already enabled
    const dbUser = db.prepare('SELECT two_factor_enabled FROM users WHERE user_id = ?').get(user.userId);
    if (dbUser && dbUser.two_factor_enabled) {
      return res.status(400).json({
        success: false,
        error: { code: '2FA_ALREADY_ENABLED', message: 'Two-factor authentication is already enabled' }
      });
    }

    // Generate new secret
    const secret = generateTotpSecret();
    const qrUrl = getTotpUri(secret, user.email);

    // Store temporarily
    db.prepare('UPDATE users SET totp_secret_temp = ? WHERE user_id = ?').run(secret, user.userId);

    res.json({
      success: true,
      data: {
        secret: secret,
        qr_url: qrUrl,
        message: 'Scan QR code with authenticator app, then verify with POST /api/v1/2fa/verify'
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('2FA register error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// 2FA Verify
app.post('/api/v1/2fa/verify', (req, res) => {
  try {
    const user = getUserFromActivationKey(req);
    if (!user) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_KEY', message: 'Activation key required' }
      });
    }

    const { code } = req.body;
    if (!code) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_CODE', message: 'TOTP code required' }
      });
    }

    // Get temp secret
    const dbUser = db.prepare('SELECT totp_secret_temp FROM users WHERE user_id = ?').get(user.userId);
    if (!dbUser || !dbUser.totp_secret_temp) {
      return res.status(400).json({
        success: false,
        error: { code: 'NO_PENDING_2FA', message: 'No pending 2FA registration. Call /api/v1/2fa/register first' }
      });
    }

    // Verify code
    if (!verifyTotp(dbUser.totp_secret_temp, code)) {
      return res.status(400).json({
        success: false,
        error: { code: 'INVALID_CODE', message: 'Invalid TOTP code' }
      });
    }

    // Enable 2FA
    db.prepare(`
      UPDATE users
      SET totp_secret = totp_secret_temp,
          totp_secret_temp = NULL,
          two_factor_enabled = 1
      WHERE user_id = ?
    `).run(user.userId);

    res.json({
      success: true,
      data: {
        status: 'enabled',
        message: 'Two-factor authentication enabled successfully'
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('2FA verify error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// 2FA Disable
app.post('/api/v1/2fa/disable', (req, res) => {
  try {
    const user = getUserFromActivationKey(req);
    if (!user) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_KEY', message: 'Activation key required' }
      });
    }

    const { code } = req.body;
    if (!code) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_CODE', message: 'Current TOTP code required to disable 2FA' }
      });
    }

    // Get current secret
    const dbUser = db.prepare('SELECT totp_secret, two_factor_enabled FROM users WHERE user_id = ?').get(user.userId);
    if (!dbUser || !dbUser.two_factor_enabled) {
      return res.status(400).json({
        success: false,
        error: { code: '2FA_NOT_ENABLED', message: 'Two-factor authentication is not enabled' }
      });
    }

    // Verify code
    if (!verifyTotp(dbUser.totp_secret, code)) {
      return res.status(400).json({
        success: false,
        error: { code: 'INVALID_CODE', message: 'Invalid TOTP code' }
      });
    }

    // Disable 2FA
    db.prepare(`
      UPDATE users
      SET totp_secret = NULL,
          totp_secret_temp = NULL,
          two_factor_enabled = 0
      WHERE user_id = ?
    `).run(user.userId);

    res.json({
      success: true,
      data: {
        status: 'disabled',
        message: 'Two-factor authentication disabled'
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('2FA disable error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// License Transfer - Initiate
app.post('/api/v1/license/transfer', (req, res) => {
  try {
    const user = getUserFromActivationKey(req);
    if (!user) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_KEY', message: 'Activation key required' }
      });
    }

    const { to_email, license_id, reason } = req.body;
    if (!to_email || !license_id) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_FIELDS', message: 'to_email and license_id are required' }
      });
    }

    // Verify user owns the license
    const license = db.prepare(`
      SELECT l.*, s.user_id
      FROM licenses l
      JOIN subscriptions s ON l.subscription_id = s.subscription_id
      WHERE l.license_id = ?
    `).get(license_id);

    if (!license) {
      return res.status(404).json({
        success: false,
        error: { code: 'LICENSE_NOT_FOUND', message: 'License not found' }
      });
    }

    if (license.user_id !== user.userId) {
      return res.status(403).json({
        success: false,
        error: { code: 'UNAUTHORIZED', message: 'You do not own this license' }
      });
    }

    // Create transfer request
    const transferId = `transfer-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
    const transferToken = crypto.randomBytes(32).toString('hex');
    const expiresAt = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString(); // 24 hours

    db.prepare(`
      INSERT INTO transfer_requests (transfer_id, transfer_token, from_user_id, to_email, license_id, reason, expires_at)
      VALUES (?, ?, ?, ?, ?, ?, ?)
    `).run(transferId, transferToken, user.userId, sanitizeInput(to_email), license_id, sanitizeInput(reason || ''), expiresAt);

    res.json({
      success: true,
      data: {
        status: 'pending',
        transfer_token: transferToken,
        to_email: to_email,
        expires_at: expiresAt,
        message: 'Transfer initiated. Recipient must complete transfer within 24 hours.'
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('License transfer error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// License Transfer - Complete
app.post('/api/v1/license/transfer/complete', (req, res) => {
  try {
    const user = getUserFromActivationKey(req);
    if (!user) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_KEY', message: 'Activation key required' }
      });
    }

    const { transfer_token } = req.body;
    if (!transfer_token) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_TOKEN', message: 'transfer_token is required' }
      });
    }

    // Get transfer request
    const transfer = db.prepare(`
      SELECT * FROM transfer_requests WHERE transfer_token = ? AND status = 'pending'
    `).get(transfer_token);

    if (!transfer) {
      return res.status(400).json({
        success: false,
        error: { code: 'INVALID_TRANSFER_TOKEN', message: 'Invalid or expired transfer token' }
      });
    }

    // Check expiration
    if (new Date(transfer.expires_at) < new Date()) {
      db.prepare("UPDATE transfer_requests SET status = 'expired' WHERE transfer_id = ?").run(transfer.transfer_id);
      return res.status(400).json({
        success: false,
        error: { code: 'TRANSFER_EXPIRED', message: 'Transfer request has expired' }
      });
    }

    // Verify recipient email matches
    if (transfer.to_email !== user.email) {
      return res.status(403).json({
        success: false,
        error: { code: 'WRONG_RECIPIENT', message: 'This transfer is not intended for your account' }
      });
    }

    // Get recipient's subscription
    const subscription = db.prepare(`
      SELECT subscription_id FROM subscriptions
      WHERE user_id = ? AND status = 'active'
      ORDER BY start_date DESC LIMIT 1
    `).get(user.userId);

    if (!subscription) {
      return res.status(400).json({
        success: false,
        error: { code: 'NO_SUBSCRIPTION', message: 'Recipient must have an active subscription' }
      });
    }

    // Transfer license
    db.prepare('UPDATE licenses SET subscription_id = ? WHERE license_id = ?')
      .run(subscription.subscription_id, transfer.license_id);

    // Update transfer request
    db.prepare(`
      UPDATE transfer_requests
      SET status = 'completed', to_user_id = ?, completed_at = ?
      WHERE transfer_id = ?
    `).run(user.userId, new Date().toISOString(), transfer.transfer_id);

    res.json({
      success: true,
      data: {
        status: 'completed',
        license_id: transfer.license_id,
        new_owner: user.userId,
        message: 'License transfer completed successfully'
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('License transfer complete error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Usage Report
app.get('/api/v1/usage/report', (req, res) => {
  try {
    const user = getUserFromActivationKey(req);
    if (!user) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_KEY', message: 'Activation key required' }
      });
    }

    const endDate = new Date().toISOString();
    const startDate = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000).toISOString(); // Last 30 days

    const metrics = db.prepare(`
      SELECT endpoint,
             SUM(request_count) as total_requests,
             SUM(data_transferred) as total_data_bytes,
             AVG(response_time_ms) as avg_response_time_ms,
             DATE(timestamp) as date
      FROM usage_metrics
      WHERE user_id = ? AND timestamp BETWEEN ? AND ?
      GROUP BY endpoint, DATE(timestamp)
      ORDER BY date DESC
    `).all(user.userId, startDate, endDate);

    res.json({
      success: true,
      data: {
        user_id: user.userId,
        start_date: startDate,
        end_date: endDate,
        metrics: metrics
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Usage report error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Admin Stats
app.get('/api/v1/admin/stats', (req, res) => {
  try {
    const adminToken = req.headers['x-admin-token'];
    if (!adminToken) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin token required' }
      });
    }

    let payload;
    try {
      payload = jwt.verify(adminToken, JWT_SECRET);
    } catch (e) {
      return res.status(401).json({
        success: false,
        error: { code: 'INVALID_TOKEN', message: 'Invalid admin token' }
      });
    }

    if (!['admin', 'superadmin'].includes(payload.role)) {
      return res.status(403).json({
        success: false,
        error: { code: 'INSUFFICIENT_PRIVILEGES', message: 'Admin role required' }
      });
    }

    // Get stats from database
    const totalUsers = db.prepare('SELECT COUNT(*) as count FROM users').get().count;
    const activeSubscriptions = db.prepare("SELECT COUNT(*) as count FROM subscriptions WHERE status = 'active'").get().count;
    const activeLicenses = db.prepare('SELECT COUNT(*) as count FROM licenses WHERE is_active = 1').get().count;
    const requestsToday = db.prepare(`
      SELECT COALESCE(SUM(request_count), 0) as count
      FROM usage_metrics
      WHERE DATE(timestamp) = DATE('now')
    `).get().count;
    const avgResponseTime = db.prepare(`
      SELECT COALESCE(AVG(response_time_ms), 0) as avg
      FROM usage_metrics
      WHERE timestamp > datetime('now', '-1 day')
    `).get().avg;

    res.json({
      success: true,
      data: {
        total_users: totalUsers,
        active_subscriptions: activeSubscriptions,
        active_licenses: activeLicenses,
        requests_today: requestsToday,
        avg_response_time_ms: Math.round(avgResponseTime * 100) / 100,
        server_version: '2.0.0',
        timestamp: new Date().toISOString()
      }
    });
  } catch (error) {
    console.error('Admin stats error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Admin Activations
app.get('/api/v1/admin/activations', (req, res) => {
  try {
    const adminToken = req.headers['x-admin-token'];
    if (!adminToken) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin token required' }
      });
    }

    let payload;
    try {
      payload = jwt.verify(adminToken, JWT_SECRET);
    } catch (e) {
      return res.status(401).json({
        success: false,
        error: { code: 'INVALID_TOKEN', message: 'Invalid admin token' }
      });
    }

    if (!['admin', 'superadmin'].includes(payload.role)) {
      return res.status(403).json({
        success: false,
        error: { code: 'INSUFFICIENT_PRIVILEGES', message: 'Admin role required' }
      });
    }

    const activations = db.prepare(`
      SELECT l.license_id, u.email, l.client_id, l.activated_at, s.plan_type
      FROM licenses l
      JOIN subscriptions s ON l.subscription_id = s.subscription_id
      JOIN users u ON s.user_id = u.user_id
      ORDER BY l.activated_at DESC
      LIMIT 100
    `).all();

    res.json({
      success: true,
      data: {
        activations: activations,
        count: activations.length,
        timestamp: new Date().toISOString()
      }
    });
  } catch (error) {
    console.error('Admin activations error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// ============================================================
// Admin Login & Multi-Tenancy API (v2.1)
// ============================================================

// Admin Login
app.post('/api/v1/admin/login', (req, res) => {
  try {
    const { email, password } = req.body;
    const clientIp = req.ip || req.headers['x-forwarded-for'] || req.connection.remoteAddress;

    if (!email || !password) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_FIELDS', message: 'Email and password are required' }
      });
    }

    // Check rate limit
    if (!checkLoginRateLimit(clientIp, email)) {
      return res.status(429).json({
        success: false,
        error: { code: 'RATE_LIMIT_EXCEEDED', message: 'Too many login attempts. Try again in 15 minutes.' }
      });
    }

    // Get user with role
    const user = db.prepare(`
      SELECT user_id, email, password_hash, is_active, role, org_id
      FROM users WHERE email = ?
    `).get(email);

    if (!user) {
      recordLoginAttempt(clientIp, email);
      return res.status(401).json({
        success: false,
        error: { code: 'INVALID_CREDENTIALS', message: 'Invalid email or password' }
      });
    }

    // Check if admin/superadmin
    if (!['admin', 'superadmin'].includes(user.role)) {
      recordLoginAttempt(clientIp, email);
      return res.status(403).json({
        success: false,
        error: { code: 'NOT_ADMIN', message: 'Admin access required' }
      });
    }

    // Verify password
    if (!bcrypt.compareSync(password, user.password_hash)) {
      recordLoginAttempt(clientIp, email);
      return res.status(401).json({
        success: false,
        error: { code: 'INVALID_CREDENTIALS', message: 'Invalid email or password' }
      });
    }

    // Check if active
    if (!user.is_active) {
      return res.status(403).json({
        success: false,
        error: { code: 'USER_DISABLED', message: 'Account is disabled' }
      });
    }

    // Generate admin token
    const payload = {
      userId: user.user_id,
      email: user.email,
      role: user.role,
      orgId: user.org_id || '',
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + (30 * 24 * 60 * 60) // 30 days
    };

    const adminToken = jwt.sign(payload, JWT_SECRET);

    res.json({
      success: true,
      data: {
        user_id: user.user_id,
        email: user.email,
        role: user.role,
        org_id: user.org_id,
        admin_token: adminToken
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Admin login error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Helper: Get admin from token
function getAdminFromToken(req) {
  const adminToken = req.headers['x-admin-token'];
  if (!adminToken) return null;

  try {
    return jwt.verify(adminToken, JWT_SECRET);
  } catch (e) {
    return null;
  }
}

// Create Organization (superadmin only)
app.post('/api/v1/admin/organizations', (req, res) => {
  try {
    const admin = getAdminFromToken(req);
    if (!admin) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin authentication required' }
      });
    }

    if (admin.role !== 'superadmin') {
      return res.status(403).json({
        success: false,
        error: { code: 'SUPERADMIN_REQUIRED', message: 'Superadmin role required' }
      });
    }

    const { name, slug, plan_type = 'free', max_users = 5, max_licenses = 10 } = req.body;

    if (!name || !slug) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_FIELDS', message: 'Name and slug are required' }
      });
    }

    const orgId = `org-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;

    try {
      db.prepare(`
        INSERT INTO organizations (org_id, name, slug, plan_type, max_users, max_licenses)
        VALUES (?, ?, ?, ?, ?, ?)
      `).run(orgId, sanitizeInput(name), sanitizeInput(slug), plan_type, max_users, max_licenses);
    } catch (e) {
      return res.status(400).json({
        success: false,
        error: { code: 'CREATE_FAILED', message: 'Failed to create organization (slug may already exist)' }
      });
    }

    res.status(201).json({
      success: true,
      data: {
        org_id: orgId,
        name: name,
        slug: slug,
        plan_type: plan_type,
        max_users: max_users,
        max_licenses: max_licenses
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Create organization error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// List Organizations (admin/superadmin)
app.get('/api/v1/admin/organizations', (req, res) => {
  try {
    const admin = getAdminFromToken(req);
    if (!admin) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin authentication required' }
      });
    }

    if (!['admin', 'superadmin'].includes(admin.role)) {
      return res.status(403).json({
        success: false,
        error: { code: 'ADMIN_REQUIRED', message: 'Admin role required' }
      });
    }

    const orgs = db.prepare(`
      SELECT org_id, name, slug, plan_type, max_users, max_licenses, is_active, created_at
      FROM organizations
      ORDER BY created_at DESC
      LIMIT 100
    `).all();

    const result = orgs.map(org => {
      const userCount = db.prepare('SELECT COUNT(*) as count FROM users WHERE org_id = ?').get(org.org_id).count;
      const licenseCount = db.prepare(`
        SELECT COUNT(*) as count FROM licenses l
        JOIN subscriptions s ON l.subscription_id = s.subscription_id
        WHERE s.org_id = ? AND l.is_active = 1
      `).get(org.org_id).count;

      return {
        ...org,
        is_active: !!org.is_active,
        current_users: userCount,
        current_licenses: licenseCount
      };
    });

    res.json({
      success: true,
      data: {
        organizations: result,
        count: result.length
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('List organizations error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Get Organization Details
app.get('/api/v1/admin/organizations/:orgId', (req, res) => {
  try {
    const admin = getAdminFromToken(req);
    if (!admin) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin authentication required' }
      });
    }

    // Admin can only see their own org
    if (admin.role === 'admin' && admin.orgId !== req.params.orgId) {
      return res.status(403).json({
        success: false,
        error: { code: 'ACCESS_DENIED', message: 'Cannot access other organization' }
      });
    }

    if (!['admin', 'superadmin'].includes(admin.role)) {
      return res.status(403).json({
        success: false,
        error: { code: 'ADMIN_REQUIRED', message: 'Admin role required' }
      });
    }

    const org = db.prepare(`
      SELECT * FROM organizations WHERE org_id = ?
    `).get(req.params.orgId);

    if (!org) {
      return res.status(404).json({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Organization not found' }
      });
    }

    // Get stats
    const userCount = db.prepare('SELECT COUNT(*) as count FROM users WHERE org_id = ?').get(req.params.orgId).count;
    const subCount = db.prepare("SELECT COUNT(*) as count FROM subscriptions WHERE org_id = ? AND status = 'active'").get(req.params.orgId).count;
    const licenseCount = db.prepare(`
      SELECT COUNT(*) as count FROM licenses l
      JOIN subscriptions s ON l.subscription_id = s.subscription_id
      WHERE s.org_id = ? AND l.is_active = 1
    `).get(req.params.orgId).count;

    res.json({
      success: true,
      data: {
        ...org,
        is_active: !!org.is_active,
        stats: {
          total_users: userCount,
          active_subscriptions: subCount,
          active_licenses: licenseCount
        }
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Get organization error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Create User (admin/superadmin)
app.post('/api/v1/admin/users', (req, res) => {
  try {
    const admin = getAdminFromToken(req);
    if (!admin) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin authentication required' }
      });
    }

    if (!['admin', 'superadmin'].includes(admin.role)) {
      return res.status(403).json({
        success: false,
        error: { code: 'ADMIN_REQUIRED', message: 'Admin role required' }
      });
    }

    const { email, password, role = 'user' } = req.body;
    let { org_id } = req.body;

    if (!email || !password) {
      return res.status(400).json({
        success: false,
        error: { code: 'MISSING_FIELDS', message: 'Email and password are required' }
      });
    }

    // Admin can only create users in their org
    if (admin.role === 'admin') {
      if (['admin', 'superadmin'].includes(role)) {
        return res.status(403).json({
          success: false,
          error: { code: 'CANNOT_CREATE_ADMIN', message: 'Admin cannot create admin users' }
        });
      }
      org_id = admin.orgId; // Force same org
    }

    // Check org limits if org specified
    if (org_id) {
      const org = db.prepare('SELECT max_users FROM organizations WHERE org_id = ?').get(org_id);
      if (org) {
        const currentUsers = db.prepare('SELECT COUNT(*) as count FROM users WHERE org_id = ?').get(org_id).count;
        if (currentUsers >= org.max_users) {
          return res.status(400).json({
            success: false,
            error: { code: 'USER_LIMIT_REACHED', message: 'Organization user limit reached' }
          });
        }
      }
    }

    const userId = `user-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
    const passwordHash = bcrypt.hashSync(password, 12);

    try {
      if (org_id) {
        db.prepare(`
          INSERT INTO users (user_id, email, password_hash, role, org_id, is_active)
          VALUES (?, ?, ?, ?, ?, 1)
        `).run(userId, sanitizeInput(email), passwordHash, role, org_id);
      } else {
        db.prepare(`
          INSERT INTO users (user_id, email, password_hash, role, is_active)
          VALUES (?, ?, ?, ?, 1)
        `).run(userId, sanitizeInput(email), passwordHash, role);
      }
    } catch (e) {
      return res.status(400).json({
        success: false,
        error: { code: 'CREATE_FAILED', message: 'Failed to create user (email may already exist)' }
      });
    }

    res.status(201).json({
      success: true,
      data: {
        user_id: userId,
        email: email,
        role: role,
        org_id: org_id || null
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Create user error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// List Users (admin sees own org, superadmin sees all)
app.get('/api/v1/admin/users', (req, res) => {
  try {
    const admin = getAdminFromToken(req);
    if (!admin) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin authentication required' }
      });
    }

    if (!['admin', 'superadmin'].includes(admin.role)) {
      return res.status(403).json({
        success: false,
        error: { code: 'ADMIN_REQUIRED', message: 'Admin role required' }
      });
    }

    let users;
    if (admin.role === 'superadmin') {
      users = db.prepare(`
        SELECT u.user_id, u.email, u.role, u.is_active, u.created_at, u.last_login,
               u.org_id, o.name as org_name
        FROM users u
        LEFT JOIN organizations o ON u.org_id = o.org_id
        ORDER BY u.created_at DESC
        LIMIT 100
      `).all();
    } else {
      users = db.prepare(`
        SELECT user_id, email, role, is_active, created_at, last_login
        FROM users
        WHERE org_id = ?
        ORDER BY created_at DESC
        LIMIT 100
      `).all(admin.orgId);
    }

    res.json({
      success: true,
      data: {
        users: users.map(u => ({ ...u, is_active: !!u.is_active })),
        count: users.length
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('List users error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Update User Role (superadmin only)
app.put('/api/v1/admin/users/:userId/role', (req, res) => {
  try {
    const admin = getAdminFromToken(req);
    if (!admin) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin authentication required' }
      });
    }

    if (admin.role !== 'superadmin') {
      return res.status(403).json({
        success: false,
        error: { code: 'SUPERADMIN_REQUIRED', message: 'Superadmin role required' }
      });
    }

    const { role } = req.body;
    if (!['user', 'admin', 'superadmin'].includes(role)) {
      return res.status(400).json({
        success: false,
        error: { code: 'INVALID_ROLE', message: 'Invalid role. Must be user, admin, or superadmin' }
      });
    }

    db.prepare('UPDATE users SET role = ? WHERE user_id = ?').run(role, req.params.userId);

    res.json({
      success: true,
      data: {
        user_id: req.params.userId,
        new_role: role
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Update user role error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Deactivate User (admin/superadmin)
app.delete('/api/v1/admin/users/:userId', (req, res) => {
  try {
    const admin = getAdminFromToken(req);
    if (!admin) {
      return res.status(401).json({
        success: false,
        error: { code: 'MISSING_ADMIN_TOKEN', message: 'Admin authentication required' }
      });
    }

    if (!['admin', 'superadmin'].includes(admin.role)) {
      return res.status(403).json({
        success: false,
        error: { code: 'ADMIN_REQUIRED', message: 'Admin role required' }
      });
    }

    // Get target user
    const targetUser = db.prepare('SELECT role, org_id FROM users WHERE user_id = ?').get(req.params.userId);
    if (!targetUser) {
      return res.status(404).json({
        success: false,
        error: { code: 'NOT_FOUND', message: 'User not found' }
      });
    }

    // Admin restrictions
    if (admin.role === 'admin') {
      if (targetUser.org_id !== admin.orgId) {
        return res.status(403).json({
          success: false,
          error: { code: 'ACCESS_DENIED', message: 'Cannot access users in other organizations' }
        });
      }
      if (['admin', 'superadmin'].includes(targetUser.role)) {
        return res.status(403).json({
          success: false,
          error: { code: 'CANNOT_DEACTIVATE_ADMIN', message: 'Admin cannot deactivate admin users' }
        });
      }
    }

    db.prepare('UPDATE users SET is_active = 0 WHERE user_id = ?').run(req.params.userId);

    res.json({
      success: true,
      data: {
        user_id: req.params.userId,
        status: 'deactivated'
      },
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('Deactivate user error:', error);
    res.status(500).json({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: error.message }
    });
  }
});

// Start server
app.listen(PORT, () => {
  console.log(`🚀 Auth Service v2.1 (JavaScript) listening on port ${PORT}`);
  console.log(`   Features: 2FA, License Transfer, Usage Analytics, Multi-Tenancy`);
});

// Graceful shutdown
process.on('SIGTERM', () => {
  console.log('SIGTERM received, closing database...');
  db.close();
  process.exit(0);
});
