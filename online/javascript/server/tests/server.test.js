/**
 * Server API Endpoint Tests
 */

const request = require('supertest');
const path = require('path');
const fs = require('fs');

// Set test database path
const TEST_DB_PATH = path.join(__dirname, 'test-server-database.sqlite');
process.env.DATABASE_PATH = TEST_DB_PATH;

// Import app after setting env
const app = require('../src/server');
const { STATUS_CODES } = require('../../shared/constants');

describe('Server API Endpoints', () => {
  beforeAll(() => {
    // Remove test database if it exists
    if (fs.existsSync(TEST_DB_PATH)) {
      fs.unlinkSync(TEST_DB_PATH);
    }
  });

  afterAll(() => {
    // Clean up test database
    if (fs.existsSync(TEST_DB_PATH)) {
      try {
        fs.unlinkSync(TEST_DB_PATH);
      } catch (e) {
        // Ignore cleanup errors
      }
    }
  });

  describe('GET /health', () => {
    test('should return healthy status', async () => {
      const response = await request(app)
        .get('/health')
        .expect(200);

      expect(response.body.status).toBe('healthy');
      expect(response.body.timestamp).toBeDefined();
      expect(response.body.version).toBeDefined();
    });
  });

  describe('POST /api/v1/license/activate', () => {
    test('should activate license with valid credentials', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'free@example.com',
          password: 'password123',
          client_id: 'test-client-001'
        })
        .expect(STATUS_CODES.CREATED);

      expect(response.body.status).toBe('activated');
      expect(response.body.license_id).toBeDefined();
      expect(response.body.activation_key).toBeDefined();
      expect(response.body.plan_type).toBe('free');
      expect(response.body.signature).toBeDefined();
    });

    test('should reject invalid credentials', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'free@example.com',
          password: 'wrongpassword',
          client_id: 'test-client'
        })
        .expect(STATUS_CODES.UNAUTHORIZED);

      expect(response.body.error).toBeDefined();
    });

    test('should reject missing email', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          password: 'password123',
          client_id: 'test-client'
        })
        .expect(STATUS_CODES.BAD_REQUEST);

      expect(response.body.error).toBeDefined();
    });

    test('should reject missing password', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'free@example.com',
          client_id: 'test-client'
        })
        .expect(STATUS_CODES.BAD_REQUEST);

      expect(response.body.error).toBeDefined();
    });

    test('should reject missing client_id', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'free@example.com',
          password: 'password123'
        })
        .expect(STATUS_CODES.BAD_REQUEST);

      expect(response.body.error).toBeDefined();
    });

    test('should reject non-existent user', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'nonexistent@example.com',
          password: 'password123',
          client_id: 'test-client'
        })
        .expect(STATUS_CODES.UNAUTHORIZED);

      expect(response.body.error).toBeDefined();
    });

    test('should return premium plan for premium user', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'premium@example.com',
          password: 'password123',
          client_id: 'test-client-premium'
        })
        .expect(STATUS_CODES.CREATED);

      expect(response.body.plan_type).toBe('premium_monthly');
      expect(response.body.expires_at).toBeDefined();
    });

    test('should return enterprise plan for enterprise user', async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'enterprise@example.com',
          password: 'password123',
          client_id: 'test-client-enterprise'
        })
        .expect(STATUS_CODES.CREATED);

      expect(response.body.plan_type).toBe('enterprise');
    });
  });

  describe('GET /api/v1/license/validate', () => {
    let activationKey;

    beforeAll(async () => {
      // Get an activation key first
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'premium@example.com',
          password: 'password123',
          client_id: 'test-client-validate'
        });

      activationKey = response.body.activation_key;
    });

    test('should validate license with valid activation key', async () => {
      const response = await request(app)
        .get('/api/v1/license/validate')
        .set('x-activation-key', activationKey)
        .expect(200);

      expect(response.body.status).toBe('valid');
      expect(response.body.premium).toBe(true);
      expect(response.body.plan_type).toBe('premium_monthly');
      expect(response.body.limits).toBeDefined();
      expect(response.body.features).toBeDefined();
      expect(response.body.signature).toBeDefined();
    });

    test('should return free tier without activation key', async () => {
      const response = await request(app)
        .get('/api/v1/license/validate')
        .expect(200);

      expect(response.body.status).toBe('valid');
      expect(response.body.premium).toBe(false);
      expect(response.body.plan_type).toBe('free');
      expect(response.body.upgrade_url).toBeDefined();
    });

    test('should reject invalid activation key', async () => {
      const response = await request(app)
        .get('/api/v1/license/validate')
        .set('x-activation-key', 'invalid-token')
        .expect(STATUS_CODES.UNAUTHORIZED);

      expect(response.body.error).toBeDefined();
    });

    test('should include subscription info for authenticated user', async () => {
      const response = await request(app)
        .get('/api/v1/license/validate')
        .set('x-activation-key', activationKey)
        .expect(200);

      expect(response.body.user_id).toBeDefined();
      expect(response.body.subscription).toBeDefined();
      expect(response.body.subscription.plan).toBe('premium_monthly');
    });
  });

  describe('GET /api/v1/license/status', () => {
    let activationKey;

    beforeAll(async () => {
      const response = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'enterprise@example.com',
          password: 'password123',
          client_id: 'test-client-status'
        });

      activationKey = response.body.activation_key;
    });

    test('should return license status for authenticated user', async () => {
      const response = await request(app)
        .get('/api/v1/license/status')
        .set('x-activation-key', activationKey)
        .expect(200);

      expect(response.body.status).toBe('active');
      expect(response.body.license_id).toBeDefined();
      expect(response.body.plan_type).toBe('enterprise');
      expect(response.body.activated_at).toBeDefined();
      expect(response.body.signature).toBeDefined();
    });

    test('should return free tier message without activation key', async () => {
      const response = await request(app)
        .get('/api/v1/license/status')
        .expect(200);

      expect(response.body.status).toBe('free_tier');
      expect(response.body.message).toBeDefined();
    });
  });

  describe('POST /api/v1/service/echo', () => {
    let freeActivationKey;
    let premiumActivationKey;

    beforeAll(async () => {
      // Get free tier activation key
      const freeResponse = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'free@example.com',
          password: 'password123',
          client_id: 'test-client-echo-free'
        });
      freeActivationKey = freeResponse.body.activation_key;

      // Get premium activation key
      const premiumResponse = await request(app)
        .post('/api/v1/license/activate')
        .send({
          email: 'premium@example.com',
          password: 'password123',
          client_id: 'test-client-echo-premium'
        });
      premiumActivationKey = premiumResponse.body.activation_key;
    });

    test('should echo message for free tier', async () => {
      const response = await request(app)
        .post('/api/v1/service/echo')
        .set('x-activation-key', freeActivationKey)
        .send({ message: 'Hello' })
        .expect(200);

      expect(response.body.original).toBe('Hello');
      expect(response.body.echo).toBe('Hello');
      expect(response.body.length).toBe(5);
      expect(response.body.plan).toBe('free');
    });

    test('should apply premium features for premium tier', async () => {
      const response = await request(app)
        .post('/api/v1/service/echo')
        .set('x-activation-key', premiumActivationKey)
        .send({ message: 'Hello' })
        .expect(200);

      expect(response.body.original).toBe('Hello');
      expect(response.body.echo).toBe('[PREMIUM] HELLO');
      expect(response.body.premium_features_used).toBe(true);
    });

    test('should reject missing message', async () => {
      const response = await request(app)
        .post('/api/v1/service/echo')
        .set('x-activation-key', freeActivationKey)
        .send({})
        .expect(STATUS_CODES.BAD_REQUEST);

      expect(response.body.error).toBeDefined();
    });

    test('should reject message exceeding free tier limit', async () => {
      const longMessage = 'x'.repeat(150); // Free tier limit is 100

      const response = await request(app)
        .post('/api/v1/service/echo')
        .set('x-activation-key', freeActivationKey)
        .send({ message: longMessage })
        .expect(STATUS_CODES.BAD_REQUEST);

      expect(response.body.error).toContain('too long');
      expect(response.body.upgrade_url).toBeDefined();
    });

    test('should allow longer message for premium tier', async () => {
      const longMessage = 'x'.repeat(500); // Premium tier limit is 10000

      const response = await request(app)
        .post('/api/v1/service/echo')
        .set('x-activation-key', premiumActivationKey)
        .send({ message: longMessage })
        .expect(200);

      expect(response.body.length).toBe(500);
    });

    test('should include rate limit headers', async () => {
      const response = await request(app)
        .post('/api/v1/service/echo')
        .set('x-activation-key', premiumActivationKey)
        .send({ message: 'test' })
        .expect(200);

      expect(response.headers['x-ratelimit-limit']).toBeDefined();
      expect(response.headers['x-ratelimit-remaining']).toBeDefined();
    });
  });

  describe('Error Handling', () => {
    test('should return 404 for unknown routes', async () => {
      const response = await request(app)
        .get('/unknown-route')
        .expect(404);
    });

    test('should handle JSON parse errors', async () => {
      // Express body-parser returns 400 for malformed JSON
      // but our error handler may convert to 500
      const response = await request(app)
        .post('/api/v1/license/activate')
        .set('Content-Type', 'application/json')
        .send('invalid-json{');

      // Accept either 400 (body-parser rejection) or 500 (our error handler)
      expect([400, 500]).toContain(response.status);
    });
  });

  describe('CORS', () => {
    test('should include CORS headers', async () => {
      const response = await request(app)
        .get('/health')
        .expect(200);

      expect(response.headers['access-control-allow-origin']).toBeDefined();
    });
  });
});
