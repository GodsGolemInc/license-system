/**
 * E2E Tests - Full User Workflows
 * Tests complete user journeys through the system
 */

const {
  API_GATEWAY_URL,
  TEST_USERS,
  waitForService,
  cleanDatabase,
  activateLicense,
  validateLicense,
  callEchoService,
  getAdminStats,
  getAdminUsers,
  getAdminAuditLogs
} = require('../utils/test-helpers');

describe('E2E Tests - Full User Workflows', () => {
  beforeAll(async () => {
    // Ensure all services are healthy
    await waitForService(`${API_GATEWAY_URL}/health`, 5, 2000);
    cleanDatabase();
  }, 60000); // Increase timeout to 60 seconds

  afterAll(() => {
    cleanDatabase();
  });

  describe('Complete User Journey: Free Plan', () => {
    let activationKey;

    test('User activates license', async () => {
      const result = await activateLicense(
        TEST_USERS.free.email,
        TEST_USERS.free.password,
        'e2e-free-001'
      );

      expect(result.success).toBe(true);
      expect(result.data.plan).toBe('free');
      expect(result.data.activation_key).toBeTruthy();

      activationKey = result.data.activation_key;
    });

    test('User validates license', async () => {
      const result = await validateLicense(activationKey);

      expect(result.success).toBe(true);
      expect(result.data.user.email).toBe(TEST_USERS.free.email);
      expect(result.data.limits.max_licenses).toBe(1);
      expect(result.data.limits.api_rate_limit).toBe(100);
    });

    test('User calls echo service - basic features only', async () => {
      const result = await callEchoService(activationKey, 'Hello Free!');

      expect(result.success).toBe(true);
      expect(result.data.echo).toBe('Hello Free!');
      expect(result.data.uppercase).toBe('HELLO FREE!');

      // Free plan should NOT have premium/enterprise features
      expect(result.data.premium_feature).toBeUndefined();
      expect(result.data.enterprise_feature).toBeUndefined();
    });

    test('Admin can view user in dashboard', async () => {
      const result = await getAdminUsers({ search: TEST_USERS.free.email });

      expect(result.success).toBe(true);
      expect(result.data.users.length).toBeGreaterThan(0);

      const user = result.data.users.find(u => u.email === TEST_USERS.free.email);
      expect(user).toBeDefined();
      expect(user.plan_type).toBe('free');
    });
  });

  describe('Complete User Journey: Premium Plan', () => {
    let activationKey;

    test('User activates license', async () => {
      const result = await activateLicense(
        TEST_USERS.premium.email,
        TEST_USERS.premium.password,
        'e2e-premium-001'
      );

      expect(result.success).toBe(true);
      expect(result.data.plan).toBe('premium_monthly');

      activationKey = result.data.activation_key;
    });

    test('User validates license with premium limits', async () => {
      const result = await validateLicense(activationKey);

      expect(result.success).toBe(true);
      expect(result.data.limits.max_licenses).toBe(5);
      expect(result.data.limits.api_rate_limit).toBe(1000);
      expect(result.data.limits.support_level).toBe('priority');
    });

    test('User calls echo service - includes premium features', async () => {
      const result = await callEchoService(activationKey, 'Hello Premium!');

      expect(result.success).toBe(true);
      expect(result.data.echo).toBe('Hello Premium!');
      expect(result.data.uppercase).toBe('HELLO PREMIUM!');

      // Premium plan should have reversed feature
      expect(result.data.premium_feature).toBe('!muimerP olleH');

      // But NOT enterprise feature
      expect(result.data.enterprise_feature).toBeUndefined();
    });
  });

  describe('Complete User Journey: Enterprise Plan', () => {
    let activationKey;

    test('User activates license', async () => {
      const result = await activateLicense(
        TEST_USERS.enterprise.email,
        TEST_USERS.enterprise.password,
        'e2e-enterprise-001'
      );

      expect(result.success).toBe(true);
      expect(result.data.plan).toBe('enterprise_monthly');

      activationKey = result.data.activation_key;
    });

    test('User validates license with enterprise limits', async () => {
      const result = await validateLicense(activationKey);

      expect(result.success).toBe(true);
      expect(result.data.limits.max_licenses).toBe(999999); // Unlimited
      expect(result.data.limits.api_rate_limit).toBe(10000);
      expect(result.data.limits.support_level).toBe('dedicated');
    });

    test('User calls echo service - all features available', async () => {
      const result = await callEchoService(activationKey, 'Hello Enterprise!');

      expect(result.success).toBe(true);
      expect(result.data.echo).toBe('Hello Enterprise!');
      expect(result.data.uppercase).toBe('HELLO ENTERPRISE!');

      // Enterprise plan should have ALL features
      expect(result.data.premium_feature).toBe('!esirpretnE olleH');
      expect(result.data.enterprise_feature).toBeTruthy(); // Base64 encoded
    });
  });

  describe('Multi-Device License Activation', () => {
    test('User can activate on multiple devices', async () => {
      const device1 = await activateLicense(
        TEST_USERS.premium.email,
        TEST_USERS.premium.password,
        'e2e-device-001'
      );

      const device2 = await activateLicense(
        TEST_USERS.premium.email,
        TEST_USERS.premium.password,
        'e2e-device-002'
      );

      expect(device1.success).toBe(true);
      expect(device2.success).toBe(true);

      // Both should have different license IDs
      expect(device1.data.license_id).not.toBe(device2.data.license_id);

      // But same user ID
      expect(device1.data.user_id).toBe(device2.data.user_id);
    });

    test('Admin can see all devices for user', async () => {
      const result = await getAdminUsers({ search: TEST_USERS.premium.email });

      expect(result.success).toBe(true);

      const user = result.data.users.find(u => u.email === TEST_USERS.premium.email);
      expect(user).toBeDefined();

      // Should show multiple licenses
      expect(user.license_count).toBeGreaterThanOrEqual(2);
    });
  });

  describe('Admin Dashboard Workflow', () => {
    test('Admin views system statistics', async () => {
      const result = await getAdminStats();

      expect(result.success).toBe(true);
      expect(result.data).toMatchObject({
        totalUsers: expect.any(Number),
        activeUsers: expect.any(Number),
        totalLicenses: expect.any(Number),
        activeLicenses: expect.any(Number),
        planDistribution: expect.any(Object)
      });

      // Should have data for all plans
      expect(result.data.planDistribution.free).toBeDefined();
      expect(result.data.planDistribution.premium_monthly).toBeDefined();
      expect(result.data.planDistribution.enterprise_monthly).toBeDefined();
    });

    test('Admin views audit logs', async () => {
      const result = await getAdminAuditLogs({ limit: 10 });

      expect(result.success).toBe(true);
      expect(result.data.logs).toBeInstanceOf(Array);
      expect(result.data.pagination).toMatchObject({
        page: expect.any(Number),
        limit: expect.any(Number),
        total: expect.any(Number),
        totalPages: expect.any(Number)
      });
    });

    test('Admin searches for specific user', async () => {
      const result = await getAdminUsers({ search: 'premium' });

      expect(result.success).toBe(true);
      expect(result.data.users.length).toBeGreaterThan(0);

      const premiumUsers = result.data.users.filter(
        u => u.email.includes('premium')
      );
      expect(premiumUsers.length).toBeGreaterThan(0);
    });
  });

  describe('Error Recovery Workflow', () => {
    test('Invalid credentials followed by valid retry', async () => {
      // First attempt with wrong password
      try {
        await activateLicense(
          TEST_USERS.premium.email,
          'wrong_password',
          'e2e-retry-001'
        );
        fail('Should have thrown error');
      } catch (error) {
        expect(error.response.status).toBe(401);
      }

      // Second attempt with correct password
      const result = await activateLicense(
        TEST_USERS.premium.email,
        TEST_USERS.premium.password,
        'e2e-retry-002'
      );

      expect(result.success).toBe(true);
    });

    test('Expired token handling', async () => {
      const expiredToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VyX2lkIjoiMTIzIiwiZXhwIjowfQ.fake';

      try {
        await validateLicense(expiredToken);
        fail('Should have thrown error');
      } catch (error) {
        expect(error.response.status).toBeGreaterThanOrEqual(400);
        expect(error.response.data.success).toBe(false);
      }
    });
  });

  describe('Performance and Scalability', () => {
    test('Concurrent activations', async () => {
      const promises = [];

      for (let i = 0; i < 10; i++) {
        promises.push(
          activateLicense(
            TEST_USERS.free.email,
            TEST_USERS.free.password,
            `e2e-concurrent-${i}`
          )
        );
      }

      const results = await Promise.all(promises);

      expect(results.every(r => r.success)).toBe(true);
      expect(results.length).toBe(10);
    }, 30000);

    test('Concurrent validations', async () => {
      // First activate once
      const activation = await activateLicense(
        TEST_USERS.premium.email,
        TEST_USERS.premium.password,
        'e2e-perf-001'
      );

      const promises = [];

      for (let i = 0; i < 20; i++) {
        promises.push(validateLicense(activation.data.activation_key));
      }

      const results = await Promise.all(promises);

      expect(results.every(r => r.success)).toBe(true);
      expect(results.length).toBe(20);
    }, 30000);
  });
});
