/**
 * Admin Service Configuration
 * Configuration for admin dashboard and API
 */

require('dotenv').config();

module.exports = {
  // Server Configuration
  server: {
    port: parseInt(process.env.ADMIN_SERVICE_PORT || '3002', 10),
    host: process.env.ADMIN_SERVICE_HOST || '0.0.0.0',
    env: process.env.NODE_ENV || 'development'
  },

  // Database Configuration
  database: {
    path: process.env.DATABASE_PATH || '../shared/database/licenses.db'
  },

  // Admin Authentication
  admin: {
    username: process.env.ADMIN_USERNAME || 'admin',
    password: process.env.ADMIN_PASSWORD || 'admin123'
  },

  // Inter-service Authentication
  serviceSecret: process.env.SERVICE_SECRET || 'shared-secret-between-services',

  // CORS Configuration
  cors: {
    origins: (process.env.CORS_ORIGINS || 'http://localhost:3000,http://localhost:3002')
      .split(',')
      .map(origin => origin.trim()),
    credentials: true
  },

  // Session Configuration
  session: {
    secret: process.env.SESSION_SECRET || 'admin-session-secret-change-in-production',
    maxAge: 24 * 60 * 60 * 1000 // 24 hours
  },

  // Logging
  logging: {
    level: process.env.LOG_LEVEL || 'info',
    format: process.env.LOG_FORMAT || 'combined'
  },

  // Pagination
  pagination: {
    defaultLimit: 20,
    maxLimit: 100
  },

  // Validation
  validate() {
    if (!this.admin.username || !this.admin.password) {
      throw new Error('ADMIN_USERNAME and ADMIN_PASSWORD must be set');
    }

    if (this.admin.password.length < 8) {
      console.warn('⚠️  ADMIN_PASSWORD should be at least 8 characters for security');
    }

    return true;
  }
};
