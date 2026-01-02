/**
 * Admin Service - Main Server
 * Admin dashboard and API for license system management
 */

const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const compression = require('compression');
const path = require('path');
const config = require('./config');

// Routes
const statsRoutes = require('./routes/stats');
const usersRoutes = require('./routes/users');
const auditRoutes = require('./routes/audit');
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

// Security headers (relaxed for dashboard)
app.use(helmet({
  contentSecurityPolicy: false // Allow inline scripts for React dashboard
}));

// CORS configuration
app.use(cors({
  origin: config.cors.origins,
  credentials: config.cors.credentials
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

// ============================================================
// Static Files (Dashboard)
// ============================================================

// Serve dashboard static files
app.use('/dashboard', express.static(path.join(__dirname, 'dashboard/build')));

// ============================================================
// API Routes
// ============================================================

// Health check
app.use('/health', healthRoutes);

// API routes
app.use('/api/v1/admin/stats', statsRoutes);
app.use('/api/v1/admin/users', usersRoutes);
app.use('/api/v1/admin/audit-logs', auditRoutes);

// Root endpoint
app.get('/', (req, res) => {
  res.json({
    service: 'Admin Service',
    version: '1.0.0',
    status: 'running',
    timestamp: new Date().toISOString(),
    endpoints: {
      health: '/health',
      dashboard: '/dashboard',
      stats: 'GET /api/v1/admin/stats',
      users: 'GET /api/v1/admin/users',
      user_detail: 'GET /api/v1/admin/users/:userId',
      audit_logs: 'GET /api/v1/admin/audit-logs'
    }
  });
});

// Dashboard fallback (SPA routing)
app.get('/dashboard/*', (req, res) => {
  res.sendFile(path.join(__dirname, 'dashboard/build/index.html'));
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

// Error handler
app.use((err, req, res, next) => {
  console.error('❌ Error:', err);

  const status = err.status || 500;
  const code = err.code || 'INTERNAL_ERROR';
  const message = err.message || 'Internal server error';

  res.status(status).json({
    success: false,
    error: {
      code,
      message,
      ...(config.server.env === 'development' && { stack: err.stack })
    },
    timestamp: new Date().toISOString()
  });
});

// ============================================================
// Server Startup
// ============================================================

const server = app.listen(config.server.port, config.server.host, () => {
  console.log('');
  console.log('🚀 Admin Service Starting');
  console.log('============================================================');
  console.log(`📍 Server: http://${config.server.host}:${config.server.port}`);
  console.log(`📊 Dashboard: http://${config.server.host}:${config.server.port}/dashboard`);
  console.log(`🗄️  Database: ${config.database.path}`);
  console.log(`🌐 Environment: ${config.server.env}`);
  console.log(`👤 Admin User: ${config.admin.username}`);
  console.log('============================================================');
  console.log('');
  console.log('✅ Admin Service ready!');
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

  setTimeout(() => {
    console.error('❌ Could not close connections in time, forcefully shutting down');
    process.exit(1);
  }, 10000);
};

process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
process.on('SIGINT', () => gracefulShutdown('SIGINT'));

module.exports = app;
