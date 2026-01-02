/**
 * Admin Routes
 * Proxy to Admin Service (JavaScript)
 */

const express = require('express');
const axios = require('axios');
const config = require('../config');

const router = express.Router();

// Create axios instance for Admin Service
const adminServiceClient = axios.create({
  baseURL: config.services.admin.url,
  timeout: config.services.admin.timeout,
  headers: {
    'X-Service-Secret': config.serviceSecret
  }
});

/**
 * GET /stats
 * Get system statistics
 */
router.get('/stats', async (req, res, next) => {
  try {
    // Forward to Admin Service
    const response = await adminServiceClient.get('/api/v1/admin/stats');
    res.status(response.status).json(response.data);
  } catch (error) {
    if (error.response) {
      res.status(error.response.status).json(error.response.data);
    } else if (error.code === 'ECONNREFUSED') {
      res.status(503).json({
        success: false,
        error: {
          code: 'SERVICE_UNAVAILABLE',
          message: 'Admin service is currently unavailable'
        },
        timestamp: new Date().toISOString()
      });
    } else {
      next(error);
    }
  }
});

/**
 * GET /users
 * Get user list
 */
router.get('/users', async (req, res, next) => {
  try {
    // Forward query parameters
    const response = await adminServiceClient.get('/api/v1/admin/users', {
      params: req.query
    });
    res.status(response.status).json(response.data);
  } catch (error) {
    if (error.response) {
      res.status(error.response.status).json(error.response.data);
    } else if (error.code === 'ECONNREFUSED') {
      res.status(503).json({
        success: false,
        error: {
          code: 'SERVICE_UNAVAILABLE',
          message: 'Admin service is currently unavailable'
        },
        timestamp: new Date().toISOString()
      });
    } else {
      next(error);
    }
  }
});

/**
 * GET /users/:userId
 * Get user details
 */
router.get('/users/:userId', async (req, res, next) => {
  try {
    const { userId } = req.params;
    const response = await adminServiceClient.get(`/api/v1/admin/users/${userId}`);
    res.status(response.status).json(response.data);
  } catch (error) {
    if (error.response) {
      res.status(error.response.status).json(error.response.data);
    } else if (error.code === 'ECONNREFUSED') {
      res.status(503).json({
        success: false,
        error: {
          code: 'SERVICE_UNAVAILABLE',
          message: 'Admin service is currently unavailable'
        },
        timestamp: new Date().toISOString()
      });
    } else {
      next(error);
    }
  }
});

/**
 * GET /audit-logs
 * Get audit logs
 */
router.get('/audit-logs', async (req, res, next) => {
  try {
    const response = await adminServiceClient.get('/api/v1/admin/audit-logs', {
      params: req.query
    });
    res.status(response.status).json(response.data);
  } catch (error) {
    if (error.response) {
      res.status(error.response.status).json(error.response.data);
    } else if (error.code === 'ECONNREFUSED') {
      res.status(503).json({
        success: false,
        error: {
          code: 'SERVICE_UNAVAILABLE',
          message: 'Admin service is currently unavailable'
        },
        timestamp: new Date().toISOString()
      });
    } else {
      next(error);
    }
  }
});

module.exports = router;
