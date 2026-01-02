/**
 * Middleware Module Tests
 */

const {
  validateLicense,
  rateLimitMiddleware,
  loggerMiddleware,
  errorHandler
} = require('../src/middleware');

const { STATUS_CODES, ERROR_MESSAGES } = require('../../shared/constants');

// Mock dependencies
jest.mock('../src/crypto', () => ({
  verifyAccessToken: jest.fn()
}));

jest.mock('../src/database', () => ({
  getLicenseByActivationKey: jest.fn(),
  checkRateLimit: jest.fn()
}));

const { verifyAccessToken } = require('../src/crypto');
const { getLicenseByActivationKey, checkRateLimit } = require('../src/database');

describe('Middleware Module', () => {
  let mockReq, mockRes, mockNext;

  beforeEach(() => {
    mockReq = {
      headers: {},
      planType: 'free',
      license: null
    };

    mockRes = {
      status: jest.fn().mockReturnThis(),
      json: jest.fn().mockReturnThis(),
      setHeader: jest.fn(),
      on: jest.fn()
    };

    mockNext = jest.fn();

    // Reset all mocks
    jest.clearAllMocks();
  });

  describe('validateLicense', () => {
    test('should pass through without activation key (free tier)', () => {
      mockReq.headers = {};

      validateLicense(mockReq, mockRes, mockNext);

      expect(mockReq.license).toBeNull();
      expect(mockReq.planType).toBe('free');
      expect(mockNext).toHaveBeenCalled();
    });

    test('should reject invalid JWT token', () => {
      mockReq.headers['x-activation-key'] = 'invalid-token';
      verifyAccessToken.mockReturnValue(null);

      validateLicense(mockReq, mockRes, mockNext);

      expect(mockRes.status).toHaveBeenCalledWith(STATUS_CODES.UNAUTHORIZED);
      expect(mockRes.json).toHaveBeenCalledWith({
        error: ERROR_MESSAGES.INVALID_TOKEN
      });
      expect(mockNext).not.toHaveBeenCalled();
    });

    test('should reject when license not found in database', () => {
      mockReq.headers['x-activation-key'] = 'valid-token';
      verifyAccessToken.mockReturnValue({ sub: 'user-123' });
      getLicenseByActivationKey.mockReturnValue(null);

      validateLicense(mockReq, mockRes, mockNext);

      expect(mockRes.status).toHaveBeenCalledWith(STATUS_CODES.UNAUTHORIZED);
      expect(mockNext).not.toHaveBeenCalled();
    });

    test('should reject inactive license', () => {
      mockReq.headers['x-activation-key'] = 'valid-token';
      verifyAccessToken.mockReturnValue({ sub: 'user-123' });
      getLicenseByActivationKey.mockReturnValue({
        is_active: 0,
        plan_type: 'premium_monthly'
      });

      validateLicense(mockReq, mockRes, mockNext);

      expect(mockRes.status).toHaveBeenCalledWith(STATUS_CODES.UNAUTHORIZED);
      expect(mockNext).not.toHaveBeenCalled();
    });

    test('should reject expired subscription', () => {
      mockReq.headers['x-activation-key'] = 'valid-token';
      verifyAccessToken.mockReturnValue({ sub: 'user-123' });
      getLicenseByActivationKey.mockReturnValue({
        is_active: 1,
        plan_type: 'premium_monthly',
        end_date: '2020-01-01T00:00:00.000Z' // Past date
      });

      validateLicense(mockReq, mockRes, mockNext);

      expect(mockRes.status).toHaveBeenCalledWith(STATUS_CODES.FORBIDDEN);
      expect(mockRes.json).toHaveBeenCalledWith({
        error: ERROR_MESSAGES.LICENSE_EXPIRED
      });
      expect(mockNext).not.toHaveBeenCalled();
    });

    test('should accept valid license with future expiration', () => {
      const futureDate = new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString();
      mockReq.headers['x-activation-key'] = 'valid-token';
      verifyAccessToken.mockReturnValue({ sub: 'user-123' });
      getLicenseByActivationKey.mockReturnValue({
        is_active: 1,
        plan_type: 'premium_monthly',
        end_date: futureDate,
        license_id: 'license-123',
        user_id: 'user-123'
      });

      validateLicense(mockReq, mockRes, mockNext);

      expect(mockReq.license).toBeDefined();
      expect(mockReq.planType).toBe('premium_monthly');
      expect(mockReq.userId).toBe('user-123');
      expect(mockNext).toHaveBeenCalled();
    });

    test('should accept license without end_date (perpetual)', () => {
      mockReq.headers['x-activation-key'] = 'valid-token';
      verifyAccessToken.mockReturnValue({ sub: 'user-123' });
      getLicenseByActivationKey.mockReturnValue({
        is_active: 1,
        plan_type: 'free',
        end_date: null,
        license_id: 'license-123',
        user_id: 'user-123'
      });

      validateLicense(mockReq, mockRes, mockNext);

      expect(mockNext).toHaveBeenCalled();
    });
  });

  describe('rateLimitMiddleware', () => {
    test('should allow request when under limit', () => {
      mockReq.planType = 'free';
      mockReq.license = null;
      checkRateLimit.mockReturnValue({ allowed: true, remaining: 5 });

      rateLimitMiddleware(mockReq, mockRes, mockNext);

      expect(mockRes.setHeader).toHaveBeenCalledWith('X-RateLimit-Limit', expect.any(Number));
      expect(mockRes.setHeader).toHaveBeenCalledWith('X-RateLimit-Remaining', 5);
      expect(mockNext).toHaveBeenCalled();
    });

    test('should reject when rate limit exceeded', () => {
      mockReq.planType = 'free';
      checkRateLimit.mockReturnValue({ allowed: false, remaining: 0 });

      rateLimitMiddleware(mockReq, mockRes, mockNext);

      expect(mockRes.status).toHaveBeenCalledWith(STATUS_CODES.TOO_MANY_REQUESTS);
      expect(mockRes.json).toHaveBeenCalledWith(expect.objectContaining({
        error: ERROR_MESSAGES.RATE_LIMIT_EXCEEDED,
        retryAfter: 3600
      }));
      expect(mockNext).not.toHaveBeenCalled();
    });

    test('should use license_id when available', () => {
      mockReq.planType = 'premium_monthly';
      mockReq.license = { license_id: 'license-abc' };
      checkRateLimit.mockReturnValue({ allowed: true, remaining: 990 });

      rateLimitMiddleware(mockReq, mockRes, mockNext);

      expect(checkRateLimit).toHaveBeenCalledWith(
        'license-abc',
        expect.any(Number),
        expect.any(Number)
      );
      expect(mockNext).toHaveBeenCalled();
    });

    test('should use null for anonymous requests', () => {
      mockReq.planType = 'free';
      mockReq.license = null;
      checkRateLimit.mockReturnValue({ allowed: true, remaining: 9 });

      rateLimitMiddleware(mockReq, mockRes, mockNext);

      expect(checkRateLimit).toHaveBeenCalledWith(
        null,
        expect.any(Number),
        expect.any(Number)
      );
    });

    test('should include upgrade_url in rate limit response', () => {
      checkRateLimit.mockReturnValue({ allowed: false, remaining: 0 });

      rateLimitMiddleware(mockReq, mockRes, mockNext);

      expect(mockRes.json).toHaveBeenCalledWith(expect.objectContaining({
        upgrade_url: expect.any(String)
      }));
    });
  });

  describe('loggerMiddleware', () => {
    test('should call next immediately', () => {
      loggerMiddleware(mockReq, mockRes, mockNext);
      expect(mockNext).toHaveBeenCalled();
    });

    test('should register finish event handler', () => {
      loggerMiddleware(mockReq, mockRes, mockNext);
      expect(mockRes.on).toHaveBeenCalledWith('finish', expect.any(Function));
    });

    test('should handle planType in logging', () => {
      mockReq.planType = 'enterprise';
      mockReq.method = 'GET';
      mockReq.path = '/api/test';

      loggerMiddleware(mockReq, mockRes, mockNext);

      expect(mockRes.on).toHaveBeenCalled();
    });

    test('should default to anonymous if no planType', () => {
      delete mockReq.planType;
      mockReq.method = 'POST';
      mockReq.path = '/api/v1/test';

      loggerMiddleware(mockReq, mockRes, mockNext);

      expect(mockNext).toHaveBeenCalled();
    });
  });

  describe('errorHandler', () => {
    test('should return 500 status code', () => {
      const error = new Error('Test error');

      errorHandler(error, mockReq, mockRes, mockNext);

      expect(mockRes.status).toHaveBeenCalledWith(STATUS_CODES.INTERNAL_ERROR);
    });

    test('should return service unavailable message', () => {
      const error = new Error('Test error');

      errorHandler(error, mockReq, mockRes, mockNext);

      expect(mockRes.json).toHaveBeenCalledWith(expect.objectContaining({
        error: ERROR_MESSAGES.SERVICE_UNAVAILABLE
      }));
    });

    test('should include error message in development', () => {
      const originalEnv = process.env.NODE_ENV;
      process.env.NODE_ENV = 'development';

      const error = new Error('Detailed error message');

      errorHandler(error, mockReq, mockRes, mockNext);

      expect(mockRes.json).toHaveBeenCalledWith(expect.objectContaining({
        message: 'Detailed error message'
      }));

      process.env.NODE_ENV = originalEnv;
    });

    test('should not include error message in production', () => {
      const originalEnv = process.env.NODE_ENV;
      process.env.NODE_ENV = 'production';

      const error = new Error('Sensitive error message');

      errorHandler(error, mockReq, mockRes, mockNext);

      const response = mockRes.json.mock.calls[0][0];
      expect(response.message).toBeUndefined();

      process.env.NODE_ENV = originalEnv;
    });
  });
});
