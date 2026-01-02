/**
 * Rate Limiting Middleware
 * Protects API endpoints from abuse
 */

const rateLimit = require('express-rate-limit');
const config = require('../config');

// Create rate limiter
const limiter = rateLimit({
  windowMs: config.rateLimit.windowMs,
  max: config.rateLimit.maxRequests,
  message: {
    success: false,
    error: {
      code: 'RATE_LIMIT_EXCEEDED',
      message: config.rateLimit.message
    },
    timestamp: new Date().toISOString()
  },
  standardHeaders: config.rateLimit.standardHeaders,
  legacyHeaders: config.rateLimit.legacyHeaders,
  // Skip rate limiting for health checks
  skip: (req) => req.path === '/health',
  // Use IP address as key
  keyGenerator: (req) => {
    return req.ip || req.headers['x-forwarded-for'] || req.connection.remoteAddress;
  },
  // Custom handler for rate limit exceeded
  handler: (req, res) => {
    res.status(429).json({
      success: false,
      error: {
        code: 'RATE_LIMIT_EXCEEDED',
        message: config.rateLimit.message,
        retryAfter: Math.ceil(config.rateLimit.windowMs / 1000)
      },
      timestamp: new Date().toISOString()
    });
  }
});

module.exports = limiter;
