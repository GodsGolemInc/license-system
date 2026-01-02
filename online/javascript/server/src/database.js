/**
 * データベースモジュール (SQLite3)
 * ユーザー、サブスクリプション、ライセンス、ログの管理
 */

const Database = require('better-sqlite3');
const path = require('path');
const bcrypt = require('bcrypt');
const { v4: uuidv4 } = require('uuid');
const { PLAN_TYPES, SUBSCRIPTION_STATUS } = require('../../shared/constants');

const DB_PATH = process.env.DATABASE_PATH || path.join(__dirname, '../database.sqlite');

let db;

/**
 * データベース接続を初期化
 */
function initDatabase() {
  db = new Database(DB_PATH);
  db.pragma('journal_mode = WAL'); // Write-Ahead Logging for better concurrency

  console.log('📦 Database connected:', DB_PATH);

  createTables();
  createDemoData();

  return db;
}

/**
 * テーブル作成
 */
function createTables() {
  // Users テーブル
  db.exec(`
    CREATE TABLE IF NOT EXISTS users (
      user_id TEXT PRIMARY KEY,
      email TEXT UNIQUE NOT NULL,
      password_hash TEXT NOT NULL,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP,
      last_login TEXT,
      is_active INTEGER DEFAULT 1
    )
  `);

  // Subscriptions テーブル
  db.exec(`
    CREATE TABLE IF NOT EXISTS subscriptions (
      subscription_id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      plan_type TEXT NOT NULL,
      status TEXT NOT NULL,
      start_date TEXT NOT NULL,
      end_date TEXT,
      payment_provider TEXT,
      payment_id TEXT,
      FOREIGN KEY (user_id) REFERENCES users(user_id)
    )
  `);

  // Licenses テーブル
  db.exec(`
    CREATE TABLE IF NOT EXISTS licenses (
      license_id TEXT PRIMARY KEY,
      subscription_id TEXT NOT NULL,
      client_id TEXT NOT NULL,
      activation_key TEXT UNIQUE NOT NULL,
      activated_at TEXT DEFAULT CURRENT_TIMESTAMP,
      last_validated TEXT,
      validation_count INTEGER DEFAULT 0,
      device_fingerprint TEXT,
      is_active INTEGER DEFAULT 1,
      FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id)
    )
  `);

  // Request Logs テーブル (レートリミット用)
  db.exec(`
    CREATE TABLE IF NOT EXISTS request_logs (
      log_id INTEGER PRIMARY KEY AUTOINCREMENT,
      license_id TEXT,
      endpoint TEXT NOT NULL,
      request_count INTEGER DEFAULT 1,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP,
      hour_bucket TEXT NOT NULL,
      FOREIGN KEY (license_id) REFERENCES licenses(license_id)
    )
  `);

  // Indexes for performance
  db.exec(`
    CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
    CREATE INDEX IF NOT EXISTS idx_subscriptions_user_status ON subscriptions(user_id, status);
    CREATE INDEX IF NOT EXISTS idx_licenses_activation_key ON licenses(activation_key);
    CREATE INDEX IF NOT EXISTS idx_licenses_client_id ON licenses(client_id);
    CREATE INDEX IF NOT EXISTS idx_request_logs_license_hour ON request_logs(license_id, hour_bucket);
  `);

  console.log('✅ Database tables created');
}

/**
 * デモ用データを作成
 */
function createDemoData() {
  const existingUser = db.prepare('SELECT COUNT(*) as count FROM users').get();

  if (existingUser.count > 0) {
    console.log('📊 Demo data already exists');
    return;
  }

  console.log('🌱 Creating demo data...');

  // デモユーザー作成
  const demoUsers = [
    { email: 'free@example.com', password: 'password123', plan: PLAN_TYPES.FREE },
    { email: 'premium@example.com', password: 'password123', plan: PLAN_TYPES.PREMIUM_MONTHLY },
    { email: 'enterprise@example.com', password: 'password123', plan: PLAN_TYPES.ENTERPRISE }
  ];

  for (const user of demoUsers) {
    const userId = uuidv4();
    const passwordHash = bcrypt.hashSync(user.password, 10);

    db.prepare(`
      INSERT INTO users (user_id, email, password_hash)
      VALUES (?, ?, ?)
    `).run(userId, user.email, passwordHash);

    const subscriptionId = uuidv4();
    const endDate = user.plan === PLAN_TYPES.FREE
      ? null
      : new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString(); // 1 year from now

    db.prepare(`
      INSERT INTO subscriptions (subscription_id, user_id, plan_type, status, start_date, end_date)
      VALUES (?, ?, ?, ?, ?, ?)
    `).run(
      subscriptionId,
      userId,
      user.plan,
      SUBSCRIPTION_STATUS.ACTIVE,
      new Date().toISOString(),
      endDate
    );

    console.log(`  ✓ Created user: ${user.email} (${user.plan})`);
  }

  console.log('✅ Demo data created successfully');
  console.log('\n📝 Demo Accounts:');
  console.log('  Free Tier:       free@example.com / password123');
  console.log('  Premium Tier:    premium@example.com / password123');
  console.log('  Enterprise Tier: enterprise@example.com / password123\n');
}

/**
 * ユーザー認証
 */
function authenticateUser(email, password) {
  const user = db.prepare('SELECT * FROM users WHERE email = ? AND is_active = 1').get(email);

  if (!user) {
    return null;
  }

  const isValidPassword = bcrypt.compareSync(password, user.password_hash);

  if (!isValidPassword) {
    return null;
  }

  // Update last login
  db.prepare('UPDATE users SET last_login = ? WHERE user_id = ?').run(
    new Date().toISOString(),
    user.user_id
  );

  return user;
}

/**
 * アクティブなサブスクリプションを取得
 */
function getActiveSubscription(userId) {
  return db.prepare(`
    SELECT * FROM subscriptions
    WHERE user_id = ? AND status = ?
    AND (end_date IS NULL OR end_date > datetime('now'))
  `).get(userId, SUBSCRIPTION_STATUS.ACTIVE);
}

/**
 * ライセンスを作成
 */
function createLicense(subscriptionId, clientId, activationKey, deviceFingerprint) {
  const licenseId = uuidv4();

  db.prepare(`
    INSERT INTO licenses (license_id, subscription_id, client_id, activation_key, device_fingerprint)
    VALUES (?, ?, ?, ?, ?)
  `).run(licenseId, subscriptionId, clientId, activationKey, deviceFingerprint);

  return licenseId;
}

/**
 * ライセンスをアクティベーションキーで取得
 */
function getLicenseByActivationKey(activationKey) {
  return db.prepare(`
    SELECT l.*, s.*, u.user_id, u.email
    FROM licenses l
    JOIN subscriptions s ON l.subscription_id = s.subscription_id
    JOIN users u ON s.user_id = u.user_id
    WHERE l.activation_key = ? AND l.is_active = 1
  `).get(activationKey);
}

/**
 * ライセンスを検証（validation_countを更新）
 */
function validateLicense(licenseId) {
  db.prepare(`
    UPDATE licenses
    SET last_validated = ?, validation_count = validation_count + 1
    WHERE license_id = ?
  `).run(new Date().toISOString(), licenseId);
}

/**
 * レートリミットチェック
 */
function checkRateLimit(licenseId, maxRequests, windowMs) {
  const hourBucket = new Date(Math.floor(Date.now() / windowMs) * windowMs).toISOString();

  const currentCount = db.prepare(`
    SELECT COALESCE(SUM(request_count), 0) as total
    FROM request_logs
    WHERE license_id = ? AND hour_bucket = ?
  `).get(licenseId || 'anonymous', hourBucket);

  if (currentCount.total >= maxRequests) {
    return { allowed: false, remaining: 0 };
  }

  // Log the request
  const existing = db.prepare(`
    SELECT log_id FROM request_logs
    WHERE license_id = ? AND hour_bucket = ?
  `).get(licenseId || 'anonymous', hourBucket);

  if (existing) {
    db.prepare(`
      UPDATE request_logs
      SET request_count = request_count + 1
      WHERE log_id = ?
    `).run(existing.log_id);
  } else {
    db.prepare(`
      INSERT INTO request_logs (license_id, endpoint, hour_bucket)
      VALUES (?, ?, ?)
    `).run(licenseId || 'anonymous', 'api_request', hourBucket);
  }

  return {
    allowed: true,
    remaining: maxRequests - currentCount.total - 1
  };
}

/**
 * データベースクローズ
 */
function closeDatabase() {
  if (db) {
    db.close();
    console.log('📦 Database closed');
  }
}

// CLI実行時の初期化
if (require.main === module) {
  initDatabase();
  process.exit(0);
}

module.exports = {
  initDatabase,
  authenticateUser,
  getActiveSubscription,
  createLicense,
  getLicenseByActivationKey,
  validateLicense,
  checkRateLimit,
  closeDatabase
};
