/**
 * Crypto Module Tests
 */

const {
  signResponse,
  verifySignature,
  generateAccessToken,
  verifyAccessToken,
  generateDeviceFingerprint,
  cyrb53Hash,
  publicKey,
  privateKey
} = require('../src/crypto');

describe('Crypto Module', () => {
  describe('Key Loading', () => {
    test('should have loaded private key', () => {
      expect(privateKey).toBeDefined();
      expect(privateKey).toContain('BEGIN EC PRIVATE KEY');
    });

    test('should have loaded public key', () => {
      expect(publicKey).toBeDefined();
      expect(publicKey).toContain('BEGIN PUBLIC KEY');
    });
  });

  describe('signResponse', () => {
    test('should add signature to response data', () => {
      const data = { status: 'ok', value: 123 };
      const signed = signResponse(data);

      expect(signed.signature).toBeDefined();
      expect(signed.status).toBe('ok');
      expect(signed.value).toBe(123);
    });

    test('should generate verifiable signature for same data', () => {
      const data = { a: 1, b: 2 };
      const signed1 = signResponse(data);
      const signed2 = signResponse(data);

      // ECDSA signatures are non-deterministic (random k), but both should verify
      expect(verifySignature(signed1, signed1.signature)).toBe(true);
      expect(verifySignature(signed2, signed2.signature)).toBe(true);
    });

    test('should generate different signature for different data', () => {
      const data1 = { value: 1 };
      const data2 = { value: 2 };
      const signed1 = signResponse(data1);
      const signed2 = signResponse(data2);

      expect(signed1.signature).not.toBe(signed2.signature);
    });

    test('should handle empty object', () => {
      const signed = signResponse({});
      expect(signed.signature).toBeDefined();
    });

    test('should handle nested objects', () => {
      const data = { nested: { deep: { value: 'test' } } };
      const signed = signResponse(data);

      expect(signed.signature).toBeDefined();
      expect(signed.nested.deep.value).toBe('test');
    });
  });

  describe('verifySignature', () => {
    test('should verify valid signature', () => {
      const data = { status: 'valid', timestamp: Date.now() };
      const signed = signResponse(data);

      const isValid = verifySignature(signed, signed.signature);
      expect(isValid).toBe(true);
    });

    test('should reject invalid signature', () => {
      const data = { status: 'valid' };
      const signed = signResponse(data);

      const isValid = verifySignature(signed, 'invalid-signature');
      expect(isValid).toBe(false);
    });

    test('should reject tampered data', () => {
      const data = { status: 'valid', value: 100 };
      const signed = signResponse(data);

      // Tamper with the data
      signed.value = 999;

      const isValid = verifySignature(signed, signed.signature);
      expect(isValid).toBe(false);
    });

    test('should handle missing signature field gracefully', () => {
      const data = { status: 'valid' };
      const signed = signResponse(data);

      // Original data should still verify
      const isValid = verifySignature(data, signed.signature);
      expect(isValid).toBe(true);
    });
  });

  describe('generateAccessToken', () => {
    test('should generate a valid JWT token', () => {
      const payload = { sub: 'user-123', email: 'test@example.com' };
      const token = generateAccessToken(payload);

      expect(token).toBeDefined();
      expect(typeof token).toBe('string');
      expect(token.split('.')).toHaveLength(3);
    });

    test('should include payload in token', () => {
      const payload = { sub: 'user-456', email: 'user@test.com', plan: 'premium' };
      const token = generateAccessToken(payload);
      const decoded = verifyAccessToken(token);

      expect(decoded.sub).toBe(payload.sub);
      expect(decoded.email).toBe(payload.email);
      expect(decoded.plan).toBe(payload.plan);
    });

    test('should set expiration time', () => {
      const payload = { sub: 'user-789' };
      const token = generateAccessToken(payload);
      const decoded = verifyAccessToken(token);

      expect(decoded.exp).toBeDefined();
      expect(decoded.iat).toBeDefined();
      expect(decoded.exp).toBeGreaterThan(decoded.iat);
    });
  });

  describe('verifyAccessToken', () => {
    test('should verify valid token', () => {
      const payload = { sub: 'test-user', role: 'admin' };
      const token = generateAccessToken(payload);
      const decoded = verifyAccessToken(token);

      expect(decoded).not.toBeNull();
      expect(decoded.sub).toBe('test-user');
      expect(decoded.role).toBe('admin');
    });

    test('should return null for invalid token', () => {
      const decoded = verifyAccessToken('invalid.token.here');
      expect(decoded).toBeNull();
    });

    test('should return null for malformed token', () => {
      const decoded = verifyAccessToken('not-a-jwt');
      expect(decoded).toBeNull();
    });

    test('should return null for empty string', () => {
      const decoded = verifyAccessToken('');
      expect(decoded).toBeNull();
    });

    test('should return null for null input', () => {
      const decoded = verifyAccessToken(null);
      expect(decoded).toBeNull();
    });

    test('should return null for undefined input', () => {
      const decoded = verifyAccessToken(undefined);
      expect(decoded).toBeNull();
    });
  });

  describe('generateDeviceFingerprint', () => {
    test('should generate consistent fingerprint for same input', () => {
      const userAgent = 'Mozilla/5.0 Test Browser';
      const ipAddress = '192.168.1.1';

      const fp1 = generateDeviceFingerprint(userAgent, ipAddress);
      const fp2 = generateDeviceFingerprint(userAgent, ipAddress);

      expect(fp1).toBe(fp2);
    });

    test('should generate different fingerprint for different user agent', () => {
      const ip = '10.0.0.1';
      const fp1 = generateDeviceFingerprint('Chrome/100', ip);
      const fp2 = generateDeviceFingerprint('Firefox/100', ip);

      expect(fp1).not.toBe(fp2);
    });

    test('should generate different fingerprint for different IP', () => {
      const ua = 'Test Browser';
      const fp1 = generateDeviceFingerprint(ua, '1.1.1.1');
      const fp2 = generateDeviceFingerprint(ua, '2.2.2.2');

      expect(fp1).not.toBe(fp2);
    });

    test('should return SHA256 hex string (64 characters)', () => {
      const fp = generateDeviceFingerprint('ua', 'ip');
      expect(fp).toHaveLength(64);
      expect(/^[0-9a-f]+$/.test(fp)).toBe(true);
    });

    test('should handle empty strings', () => {
      const fp = generateDeviceFingerprint('', '');
      expect(fp).toBeDefined();
      expect(fp).toHaveLength(64);
    });
  });

  describe('cyrb53Hash', () => {
    test('should return consistent hash for same input', () => {
      const hash1 = cyrb53Hash('hello world');
      const hash2 = cyrb53Hash('hello world');
      expect(hash1).toBe(hash2);
    });

    test('should return different hash for different input', () => {
      const hash1 = cyrb53Hash('hello');
      const hash2 = cyrb53Hash('world');
      expect(hash1).not.toBe(hash2);
    });

    test('should support custom seed', () => {
      const hash1 = cyrb53Hash('test', 0);
      const hash2 = cyrb53Hash('test', 42);
      expect(hash1).not.toBe(hash2);
    });

    test('should handle special characters', () => {
      const hash = cyrb53Hash('!@#$%^&*()');
      expect(typeof hash).toBe('number');
      expect(hash).toBeGreaterThan(0);
    });

    test('should handle unicode', () => {
      const hash = cyrb53Hash('test');
      expect(typeof hash).toBe('number');
    });

    test('should return positive number', () => {
      const hash = cyrb53Hash('any-string');
      expect(hash).toBeGreaterThanOrEqual(0);
    });
  });
});
