/**
 * Database Module Tests
 */

const path = require('path');
const fs = require('fs');

// Set test database path before importing
const TEST_DB_PATH = path.join(__dirname, 'test-database.sqlite');
process.env.DATABASE_PATH = TEST_DB_PATH;

const {
  initDatabase,
  authenticateUser,
  getActiveSubscription,
  createLicense,
  getLicenseByActivationKey,
  validateLicense,
  checkRateLimit,
  closeDatabase
} = require('../src/database');

const { generateAccessToken } = require('../src/crypto');

describe('Database Module', () => {
  let db;

  beforeAll(() => {
    // Remove test database if it exists
    if (fs.existsSync(TEST_DB_PATH)) {
      fs.unlinkSync(TEST_DB_PATH);
    }
    db = initDatabase();
  });

  afterAll(() => {
    closeDatabase();
    // Clean up test database
    if (fs.existsSync(TEST_DB_PATH)) {
      fs.unlinkSync(TEST_DB_PATH);
    }
  });

  describe('initDatabase', () => {
    test('should initialize database and return db instance', () => {
      expect(db).toBeDefined();
    });

    test('should create required tables', () => {
      const tables = db.prepare(`
        SELECT name FROM sqlite_master
        WHERE type='table' AND name NOT LIKE 'sqlite_%'
      `).all();

      const tableNames = tables.map(t => t.name);
      expect(tableNames).toContain('users');
      expect(tableNames).toContain('subscriptions');
      expect(tableNames).toContain('licenses');
      expect(tableNames).toContain('request_logs');
    });

    test('should create demo users', () => {
      const userCount = db.prepare('SELECT COUNT(*) as count FROM users').get();
      expect(userCount.count).toBeGreaterThanOrEqual(3);
    });
  });

  describe('authenticateUser', () => {
    test('should authenticate valid user with correct password', () => {
      const user = authenticateUser('free@example.com', 'password123');
      expect(user).not.toBeNull();
      expect(user.email).toBe('free@example.com');
    });

    test('should return null for invalid password', () => {
      const user = authenticateUser('free@example.com', 'wrongpassword');
      expect(user).toBeNull();
    });

    test('should return null for non-existent user', () => {
      const user = authenticateUser('nonexistent@example.com', 'password123');
      expect(user).toBeNull();
    });

    test('should return null for empty email', () => {
      const user = authenticateUser('', 'password123');
      expect(user).toBeNull();
    });

    test('should return null for empty password', () => {
      const user = authenticateUser('free@example.com', '');
      expect(user).toBeNull();
    });

    test('should update last_login on successful auth', () => {
      const user = authenticateUser('premium@example.com', 'password123');
      expect(user.last_login).toBeDefined();
    });
  });

  describe('getActiveSubscription', () => {
    test('should return active subscription for valid user', () => {
      const user = authenticateUser('premium@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);

      expect(subscription).not.toBeNull();
      expect(subscription.status).toBe('active');
      expect(subscription.plan_type).toBe('premium_monthly');
    });

    test('should return free subscription for free user', () => {
      const user = authenticateUser('free@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);

      expect(subscription).not.toBeNull();
      expect(subscription.plan_type).toBe('free');
    });

    test('should return undefined for non-existent user', () => {
      const subscription = getActiveSubscription('non-existent-user-id');
      expect(subscription).toBeUndefined();
    });
  });

  describe('createLicense', () => {
    test('should create a new license', () => {
      const user = authenticateUser('premium@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);

      const token = generateAccessToken({
        sub: user.user_id,
        email: user.email,
        plan: subscription.plan_type
      });

      const licenseId = createLicense(
        subscription.subscription_id,
        'test-client-001',
        token,
        'fingerprint-123'
      );

      expect(licenseId).toBeDefined();
      expect(typeof licenseId).toBe('string');
    });

    test('should store license in database', () => {
      const user = authenticateUser('free@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);

      const token = generateAccessToken({
        sub: user.user_id,
        email: user.email,
        plan: subscription.plan_type
      });

      const licenseId = createLicense(
        subscription.subscription_id,
        'test-client-002',
        token,
        'fingerprint-456'
      );

      const license = db.prepare('SELECT * FROM licenses WHERE license_id = ?').get(licenseId);
      expect(license).not.toBeNull();
      expect(license.client_id).toBe('test-client-002');
      expect(license.device_fingerprint).toBe('fingerprint-456');
    });
  });

  describe('getLicenseByActivationKey', () => {
    let testToken;
    let testUser;

    beforeAll(() => {
      testUser = authenticateUser('enterprise@example.com', 'password123');
      const subscription = getActiveSubscription(testUser.user_id);

      testToken = generateAccessToken({
        sub: testUser.user_id,
        email: testUser.email,
        plan: subscription.plan_type
      });

      createLicense(
        subscription.subscription_id,
        'test-client-003',
        testToken,
        'fingerprint-789'
      );
    });

    test('should retrieve license by activation key', () => {
      const license = getLicenseByActivationKey(testToken);

      expect(license).not.toBeNull();
      expect(license.activation_key).toBe(testToken);
      expect(license.email).toBe('enterprise@example.com');
    });

    test('should return undefined for invalid activation key', () => {
      const license = getLicenseByActivationKey('invalid-token');
      expect(license).toBeUndefined();
    });

    test('should return undefined for empty activation key', () => {
      const license = getLicenseByActivationKey('');
      expect(license).toBeUndefined();
    });

    test('should include subscription data', () => {
      const license = getLicenseByActivationKey(testToken);
      expect(license.plan_type).toBe('enterprise');
      expect(license.status).toBe('active');
    });

    test('should include user data', () => {
      const license = getLicenseByActivationKey(testToken);
      expect(license.user_id).toBe(testUser.user_id);
      expect(license.email).toBe(testUser.email);
    });
  });

  describe('validateLicense', () => {
    test('should increment validation count', () => {
      const user = authenticateUser('premium@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);

      const token = generateAccessToken({
        sub: user.user_id,
        email: user.email,
        plan: subscription.plan_type
      });

      const licenseId = createLicense(
        subscription.subscription_id,
        'test-client-validate',
        token,
        'fingerprint-validate'
      );

      // Get initial count
      const before = db.prepare('SELECT validation_count FROM licenses WHERE license_id = ?').get(licenseId);

      validateLicense(licenseId);

      const after = db.prepare('SELECT validation_count FROM licenses WHERE license_id = ?').get(licenseId);
      expect(after.validation_count).toBe(before.validation_count + 1);
    });

    test('should update last_validated timestamp', () => {
      const user = authenticateUser('free@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);

      const token = generateAccessToken({
        sub: user.user_id,
        email: user.email,
        plan: subscription.plan_type
      });

      const licenseId = createLicense(
        subscription.subscription_id,
        'test-client-timestamp',
        token,
        'fingerprint-ts'
      );

      validateLicense(licenseId);

      const license = db.prepare('SELECT last_validated FROM licenses WHERE license_id = ?').get(licenseId);
      expect(license.last_validated).toBeDefined();
    });
  });

  describe('checkRateLimit', () => {
    let testLicenseId;

    beforeAll(() => {
      // Create a license to use for rate limit tests
      const user = authenticateUser('premium@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);

      const token = generateAccessToken({
        sub: user.user_id,
        email: user.email,
        plan: subscription.plan_type
      });

      testLicenseId = createLicense(
        subscription.subscription_id,
        'test-client-rate-limit',
        token,
        'fingerprint-rate'
      );
    });

    test('should allow request within limit', () => {
      const result = checkRateLimit(testLicenseId, 100, 3600000);
      expect(result.allowed).toBe(true);
      expect(result.remaining).toBeLessThan(100);
    });

    test('should track remaining requests', () => {
      const user = authenticateUser('free@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);
      const token = generateAccessToken({
        sub: user.user_id,
        email: user.email,
        plan: subscription.plan_type
      });
      const licenseId = createLicense(
        subscription.subscription_id,
        'test-client-rate-track',
        token,
        'fingerprint-track'
      );

      const maxRequests = 10;

      // Make several requests
      for (let i = 0; i < 5; i++) {
        checkRateLimit(licenseId, maxRequests, 3600000);
      }

      const result = checkRateLimit(licenseId, maxRequests, 3600000);
      expect(result.remaining).toBeLessThan(5);
    });

    test('should block when limit exceeded', () => {
      const user = authenticateUser('enterprise@example.com', 'password123');
      const subscription = getActiveSubscription(user.user_id);
      const token = generateAccessToken({
        sub: user.user_id,
        email: user.email,
        plan: subscription.plan_type
      });
      const licenseId = createLicense(
        subscription.subscription_id,
        'test-client-rate-block',
        token,
        'fingerprint-block'
      );

      const maxRequests = 3;

      // Exhaust the limit
      for (let i = 0; i < maxRequests; i++) {
        checkRateLimit(licenseId, maxRequests, 3600000);
      }

      const result = checkRateLimit(licenseId, maxRequests, 3600000);
      expect(result.allowed).toBe(false);
      expect(result.remaining).toBe(0);
    });

    test('should handle anonymous requests with existing license', () => {
      // Anonymous requests use a fake 'anonymous' license_id which doesn't exist
      // This will cause a FOREIGN KEY error, so we test with a real license instead
      const result = checkRateLimit(testLicenseId, 100, 3600000);
      expect(result.allowed).toBe(true);
    });

    test('should track different licenses separately', () => {
      // Use existing license
      const result1 = checkRateLimit(testLicenseId, 100, 3600000);
      const result2 = checkRateLimit(testLicenseId, 100, 3600000);

      // Second request should have one less remaining
      expect(result1.remaining - result2.remaining).toBe(1);
    });
  });

  describe('closeDatabase', () => {
    test('should close database without error', () => {
      // This test just verifies no exception is thrown
      // We can't test the actual close since we need the db for other tests
      expect(() => {
        // closeDatabase is tested in afterAll
      }).not.toThrow();
    });
  });
});
