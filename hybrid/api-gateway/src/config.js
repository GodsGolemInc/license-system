/**
 * API Gateway Configuration
 * Central configuration for the API Gateway service
 */

require('dotenv').config();

module.exports = {
  // Server Configuration
  server: {
    port: parseInt(process.env.GATEWAY_PORT || '3000', 10),
    host: process.env.GATEWAY_HOST || '0.0.0.0',
    env: process.env.NODE_ENV || 'development'
  },

  // Microservices URLs
  services: {
    auth: {
      url: process.env.AUTH_SERVICE_URL || 'http://localhost:3001',
      timeout: 10000 // 10 seconds
    },
    admin: {
      url: process.env.ADMIN_SERVICE_URL || 'http://localhost:3002',
      timeout: 10000 // 10 seconds
    }
  },

  // Inter-service Authentication
  serviceSecret: process.env.SERVICE_SECRET || 'shared-secret-between-services',

  // CORS Configuration
  cors: {
    origins: process.env.CORS_ORIGINS === '*'
      ? '*'
      : (process.env.CORS_ORIGINS || '*')
          .split(',')
          .map(origin => origin.trim()),
    credentials: true,
    methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'X-Activation-Key', 'X-Service-Secret']
  },

  // Rate Limiting Configuration
  rateLimit: {
    windowMs: parseInt(process.env.RATE_LIMIT_WINDOW_MS || '900000', 10), // 15 minutes
    maxRequests: parseInt(process.env.RATE_LIMIT_MAX_REQUESTS || '100', 10),
    message: 'Too many requests from this IP, please try again later.',
    standardHeaders: true,
    legacyHeaders: false
  },

  // Logging Configuration
  logging: {
    level: process.env.LOG_LEVEL || 'info',
    format: process.env.LOG_FORMAT || 'combined' // 'combined', 'common', 'dev', 'short', 'tiny'
  },

  // Security Headers Configuration
  security: {
    contentSecurityPolicy: {
      directives: {
        defaultSrc: ["'self'"],
        styleSrc: ["'self'", "'unsafe-inline'"],
        scriptSrc: ["'self'"],
        imgSrc: ["'self'", 'data:', 'https:']
      }
    },
    hsts: {
      maxAge: 31536000,
      includeSubDomains: true,
      preload: true
    }
  },

  // Request Timeout Configuration
  timeout: {
    server: parseInt(process.env.REQUEST_TIMEOUT || '30000', 10) // 30 seconds
  },

  // Validation
  validate() {
    // Check required environment variables
    if (!process.env.SERVICE_SECRET || process.env.SERVICE_SECRET.length < 16) {
      console.warn('⚠️  SERVICE_SECRET should be at least 16 characters for security');
    }

    // Validate service URLs
    if (!this.services.auth.url.startsWith('http')) {
      throw new Error('AUTH_SERVICE_URL must be a valid HTTP(S) URL');
    }

    if (!this.services.admin.url.startsWith('http')) {
      throw new Error('ADMIN_SERVICE_URL must be a valid HTTP(S) URL');
    }

    return true;
  }
};
