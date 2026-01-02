/**
 * Constants Module Tests
 */

const {
  PLAN_TYPES,
  SUBSCRIPTION_STATUS,
  FREE_TIER_LIMITS,
  PREMIUM_TIER_LIMITS,
  ENTERPRISE_TIER_LIMITS,
  STATUS_CODES,
  ERROR_MESSAGES,
  API_ENDPOINTS,
  cyrb53Hash,
  getLimitsForPlan
} = require('../../shared/constants');

describe('Constants Module', () => {
  describe('PLAN_TYPES', () => {
    test('should have all required plan types', () => {
      expect(PLAN_TYPES.FREE).toBe('free');
      expect(PLAN_TYPES.PREMIUM_MONTHLY).toBe('premium_monthly');
      expect(PLAN_TYPES.PREMIUM_YEARLY).toBe('premium_yearly');
      expect(PLAN_TYPES.ENTERPRISE).toBe('enterprise');
    });

    test('should have exactly 4 plan types', () => {
      expect(Object.keys(PLAN_TYPES)).toHaveLength(4);
    });
  });

  describe('SUBSCRIPTION_STATUS', () => {
    test('should have all required statuses', () => {
      expect(SUBSCRIPTION_STATUS.ACTIVE).toBe('active');
      expect(SUBSCRIPTION_STATUS.CANCELLED).toBe('cancelled');
      expect(SUBSCRIPTION_STATUS.EXPIRED).toBe('expired');
      expect(SUBSCRIPTION_STATUS.TRIAL).toBe('trial');
    });
  });

  describe('FREE_TIER_LIMITS', () => {
    test('should have correct limits', () => {
      expect(FREE_TIER_LIMITS.maxRequestsPerHour).toBe(10);
      expect(FREE_TIER_LIMITS.maxRequestsPerDay).toBe(50);
      expect(FREE_TIER_LIMITS.maxMessageLength).toBe(100);
    });

    test('should have correct features', () => {
      expect(FREE_TIER_LIMITS.features.echo).toBe(true);
      expect(FREE_TIER_LIMITS.features.advancedEcho).toBe(false);
      expect(FREE_TIER_LIMITS.features.bulkOperation).toBe(false);
      expect(FREE_TIER_LIMITS.features.priority).toBe(false);
    });
  });

  describe('PREMIUM_TIER_LIMITS', () => {
    test('should have correct limits', () => {
      expect(PREMIUM_TIER_LIMITS.maxRequestsPerHour).toBe(1000);
      expect(PREMIUM_TIER_LIMITS.maxRequestsPerDay).toBe(10000);
      expect(PREMIUM_TIER_LIMITS.maxMessageLength).toBe(10000);
    });

    test('should have all features enabled', () => {
      expect(PREMIUM_TIER_LIMITS.features.echo).toBe(true);
      expect(PREMIUM_TIER_LIMITS.features.advancedEcho).toBe(true);
      expect(PREMIUM_TIER_LIMITS.features.bulkOperation).toBe(true);
      expect(PREMIUM_TIER_LIMITS.features.priority).toBe(true);
    });
  });

  describe('ENTERPRISE_TIER_LIMITS', () => {
    test('should have unlimited requests', () => {
      expect(ENTERPRISE_TIER_LIMITS.maxRequestsPerHour).toBeNull();
      expect(ENTERPRISE_TIER_LIMITS.maxRequestsPerDay).toBeNull();
    });

    test('should have large message limit', () => {
      expect(ENTERPRISE_TIER_LIMITS.maxMessageLength).toBe(1000000);
    });

    test('should have all features including enterprise-only', () => {
      expect(ENTERPRISE_TIER_LIMITS.features.dedicatedSupport).toBe(true);
      expect(ENTERPRISE_TIER_LIMITS.features.customIntegration).toBe(true);
    });
  });

  describe('STATUS_CODES', () => {
    test('should have correct HTTP status codes', () => {
      expect(STATUS_CODES.OK).toBe(200);
      expect(STATUS_CODES.CREATED).toBe(201);
      expect(STATUS_CODES.BAD_REQUEST).toBe(400);
      expect(STATUS_CODES.UNAUTHORIZED).toBe(401);
      expect(STATUS_CODES.FORBIDDEN).toBe(403);
      expect(STATUS_CODES.NOT_FOUND).toBe(404);
      expect(STATUS_CODES.TOO_MANY_REQUESTS).toBe(429);
      expect(STATUS_CODES.INTERNAL_ERROR).toBe(500);
    });
  });

  describe('ERROR_MESSAGES', () => {
    test('should have all required error messages', () => {
      expect(ERROR_MESSAGES.INVALID_CREDENTIALS).toBeDefined();
      expect(ERROR_MESSAGES.NO_ACTIVE_SUBSCRIPTION).toBeDefined();
      expect(ERROR_MESSAGES.LICENSE_EXPIRED).toBeDefined();
      expect(ERROR_MESSAGES.RATE_LIMIT_EXCEEDED).toBeDefined();
      expect(ERROR_MESSAGES.INVALID_TOKEN).toBeDefined();
      expect(ERROR_MESSAGES.INSUFFICIENT_PERMISSIONS).toBeDefined();
      expect(ERROR_MESSAGES.SERVICE_UNAVAILABLE).toBeDefined();
    });
  });

  describe('API_ENDPOINTS', () => {
    test('should have all required endpoints', () => {
      expect(API_ENDPOINTS.VALIDATE).toBe('/api/v1/license/validate');
      expect(API_ENDPOINTS.ACTIVATE).toBe('/api/v1/license/activate');
      expect(API_ENDPOINTS.DEACTIVATE).toBe('/api/v1/license/deactivate');
      expect(API_ENDPOINTS.RENEW).toBe('/api/v1/license/renew');
      expect(API_ENDPOINTS.STATUS).toBe('/api/v1/license/status');
      expect(API_ENDPOINTS.ECHO).toBe('/api/v1/service/echo');
    });
  });

  describe('cyrb53Hash', () => {
    test('should return consistent hash for same input', () => {
      const hash1 = cyrb53Hash('test-string');
      const hash2 = cyrb53Hash('test-string');
      expect(hash1).toBe(hash2);
    });

    test('should return different hash for different input', () => {
      const hash1 = cyrb53Hash('test-string-1');
      const hash2 = cyrb53Hash('test-string-2');
      expect(hash1).not.toBe(hash2);
    });

    test('should return different hash with different seed', () => {
      const hash1 = cyrb53Hash('test-string', 0);
      const hash2 = cyrb53Hash('test-string', 1);
      expect(hash1).not.toBe(hash2);
    });

    test('should handle empty string', () => {
      const hash = cyrb53Hash('');
      expect(typeof hash).toBe('number');
    });

    test('should handle unicode characters', () => {
      const hash = cyrb53Hash('Hello, World!');
      expect(typeof hash).toBe('number');
    });
  });

  describe('getLimitsForPlan', () => {
    test('should return FREE_TIER_LIMITS for free plan', () => {
      const limits = getLimitsForPlan(PLAN_TYPES.FREE);
      expect(limits).toEqual(FREE_TIER_LIMITS);
    });

    test('should return PREMIUM_TIER_LIMITS for premium monthly', () => {
      const limits = getLimitsForPlan(PLAN_TYPES.PREMIUM_MONTHLY);
      expect(limits).toEqual(PREMIUM_TIER_LIMITS);
    });

    test('should return PREMIUM_TIER_LIMITS for premium yearly', () => {
      const limits = getLimitsForPlan(PLAN_TYPES.PREMIUM_YEARLY);
      expect(limits).toEqual(PREMIUM_TIER_LIMITS);
    });

    test('should return ENTERPRISE_TIER_LIMITS for enterprise', () => {
      const limits = getLimitsForPlan(PLAN_TYPES.ENTERPRISE);
      expect(limits).toEqual(ENTERPRISE_TIER_LIMITS);
    });

    test('should return FREE_TIER_LIMITS for unknown plan', () => {
      const limits = getLimitsForPlan('unknown');
      expect(limits).toEqual(FREE_TIER_LIMITS);
    });

    test('should return FREE_TIER_LIMITS for undefined', () => {
      const limits = getLimitsForPlan(undefined);
      expect(limits).toEqual(FREE_TIER_LIMITS);
    });

    test('should return FREE_TIER_LIMITS for null', () => {
      const limits = getLimitsForPlan(null);
      expect(limits).toEqual(FREE_TIER_LIMITS);
    });
  });
});
