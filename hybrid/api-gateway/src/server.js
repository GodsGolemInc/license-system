/**
 * API Gateway - Main Server
 * Entry point for all client requests in the hybrid license system
 */

const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const compression = require('compression');
const config = require('./config');

// Middleware
const rateLimitMiddleware = require('./middleware/rateLimit');
const loggerMiddleware = require('./middleware/logger');
const errorHandler = require('./middleware/errorHandler');

// Routes
const authRoutes = require('./routes/auth');
const adminRoutes = require('./routes/admin');
const healthRoutes = require('./routes/health');

// Validate configuration
try {
  config.validate();
  console.log('✅ Configuration validated successfully');
} catch (error) {
  console.error('❌ Configuration error:', error.message);
  process.exit(1);
}

// Create Express app
const app = express();

// ============================================================
// Middleware Setup
// ============================================================

// Security headers
app.use(helmet(config.security));

// CORS configuration
app.use(cors({
  origin: config.cors.origins,
  credentials: config.cors.credentials,
  methods: config.cors.methods,
  allowedHeaders: config.cors.allowedHeaders
}));

// Compression
app.use(compression());

// Body parsing
app.use(express.json({ limit: '10mb' }));
app.use(express.urlencoded({ extended: true, limit: '10mb' }));

// Logging
if (config.server.env !== 'test') {
  app.use(morgan(config.logging.format));
}
app.use(loggerMiddleware);

// Rate limiting
app.use(rateLimitMiddleware);

// Request timeout
app.use((req, res, next) => {
  req.setTimeout(config.timeout.server);
  res.setTimeout(config.timeout.server);
  next();
});

// ============================================================
// Routes
// ============================================================

// Health check (no rate limiting)
app.use('/health', healthRoutes);

// API routes
app.use('/api/v1/license', authRoutes);
app.use('/api/v1/service', authRoutes);
app.use('/api/v1/admin', adminRoutes);

// Root endpoint
app.get('/', (req, res) => {
  res.json({
    service: 'API Gateway',
    version: '1.0.0',
    status: 'running',
    timestamp: new Date().toISOString(),
    endpoints: {
      health: '/health',
      license_activate: 'POST /api/v1/license/activate',
      license_validate: 'GET /api/v1/license/validate',
      service_echo: 'POST /api/v1/service/echo',
      admin_stats: 'GET /api/v1/admin/stats',
      admin_users: 'GET /api/v1/admin/users'
    }
  });
});

// 404 handler
app.use((req, res) => {
  res.status(404).json({
    success: false,
    error: {
      code: 'NOT_FOUND',
      message: `Endpoint ${req.method} ${req.path} not found`
    },
    timestamp: new Date().toISOString()
  });
});

// Error handler (must be last)
app.use(errorHandler);

// ============================================================
// Server Startup
// ============================================================

const server = app.listen(config.server.port, config.server.host, () => {
  console.log('');
  console.log('🚀 API Gateway Starting');
  console.log('============================================================');
  console.log(`📍 Server: http://${config.server.host}:${config.server.port}`);
  console.log(`🔐 Auth Service: ${config.services.auth.url}`);
  console.log(`👤 Admin Service: ${config.services.admin.url}`);
  console.log(`🌐 Environment: ${config.server.env}`);
  console.log(`🛡️  CORS Origins: ${Array.isArray(config.cors.origins) ? config.cors.origins.join(', ') : config.cors.origins}`);
  console.log(`⏱️  Rate Limit: ${config.rateLimit.maxRequests} requests per ${config.rateLimit.windowMs / 60000} minutes`);
  console.log('============================================================');
  console.log('');
  console.log('✅ API Gateway ready!');
  console.log(`📍 Listening on http://${config.server.host}:${config.server.port}`);
  console.log('');
});

// ============================================================
// Graceful Shutdown
// ============================================================

const gracefulShutdown = (signal) => {
  console.log(`\n⚠️  ${signal} signal received: closing HTTP server`);

  server.close(() => {
    console.log('✅ HTTP server closed');
    process.exit(0);
  });

  // Force close after 10 seconds
  setTimeout(() => {
    console.error('❌ Could not close connections in time, forcefully shutting down');
    process.exit(1);
  }, 10000);
};

process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
process.on('SIGINT', () => gracefulShutdown('SIGINT'));

// Handle uncaught exceptions
process.on('uncaughtException', (error) => {
  console.error('❌ Uncaught Exception:', error);
  gracefulShutdown('uncaughtException');
});

process.on('unhandledRejection', (reason, promise) => {
  console.error('❌ Unhandled Rejection at:', promise, 'reason:', reason);
  gracefulShutdown('unhandledRejection');
});

// Export for testing
module.exports = app;
