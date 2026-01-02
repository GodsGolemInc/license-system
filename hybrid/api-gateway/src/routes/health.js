/**
 * Health Check Routes
 * Simple health check endpoint for monitoring
 */

const express = require('express');
const axios = require('axios');
const config = require('../config');

const router = express.Router();

/**
 * GET /health
 * Health check endpoint for API Gateway and upstream services
 */
router.get('/', async (req, res) => {
  const startTime = Date.now();

  // Check upstream services
  const services = {
    'auth-service': { url: `${config.services.auth.url}/health`, status: 'unknown' },
    'admin-service': { url: `${config.services.admin.url}/health`, status: 'unknown' }
  };

  // Check each service (with timeout)
  const serviceChecks = Object.keys(services).map(async (serviceName) => {
    try {
      const response = await axios.get(services[serviceName].url, { timeout: 2000 });
      services[serviceName].status = response.status === 200 ? 'healthy' : 'degraded';
      services[serviceName].responseTime = Date.now() - startTime;
    } catch (error) {
      services[serviceName].status = 'unhealthy';
      services[serviceName].error = error.message;
    }
  });

  await Promise.all(serviceChecks);

  // Determine overall status
  const allHealthy = Object.values(services).every(s => s.status === 'healthy');
  const anyUnhealthy = Object.values(services).some(s => s.status === 'unhealthy');

  const overallStatus = allHealthy ? 'healthy' : anyUnhealthy ? 'unhealthy' : 'degraded';
  const statusCode = overallStatus === 'healthy' ? 200 : overallStatus === 'degraded' ? 200 : 503;

  res.status(statusCode).json({
    service: 'api-gateway',
    status: overallStatus,
    version: '1.0.0',
    timestamp: new Date().toISOString(),
    uptime: process.uptime(),
    services
  });
});

module.exports = router;
