/**
 * Health Check Route
 * Simple health check for Admin Service
 */

const express = require('express');
const router = express.Router();

router.get('/', (req, res) => {
  res.json({
    service: 'admin-service',
    status: 'healthy',
    version: '1.0.0',
    timestamp: new Date().toISOString(),
    uptime: process.uptime()
  });
});

module.exports = router;
