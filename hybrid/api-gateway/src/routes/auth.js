/**
 * Authentication Routes
 * Proxy to Auth Service (Nim)
 */

const express = require('express');
const axios = require('axios');
const config = require('../config');

const router = express.Router();

// Create axios instance for Auth Service
const authServiceClient = axios.create({
  baseURL: config.services.auth.url,
  timeout: config.services.auth.timeout,
  headers: {
    'X-Service-Secret': config.serviceSecret
  }
});

/**
 * POST /activate
 * Activate a license
 */
router.post('/activate', async (req, res, next) => {
  try {
    const { email, password, client_id } = req.body;

    // Validate request
    if (!email || !password || !client_id) {
      return res.status(400).json({
        success: false,
        error: {
          code: 'INVALID_REQUEST',
          message: 'Missing required fields: email, password, client_id'
        },
        timestamp: new Date().toISOString()
      });
    }

    // Forward to Auth Service
    const response = await authServiceClient.post('/api/v1/license/activate', {
      email,
      password,
      client_id
    });

    res.status(response.status).json(response.data);
  } catch (error) {
    // Handle Auth Service errors
    if (error.response) {
      // Service returned an error response
      res.status(error.response.status).json(error.response.data);
    } else if (error.code === 'ECONNREFUSED') {
      // Service is unavailable
      res.status(503).json({
        success: false,
        error: {
          code: 'SERVICE_UNAVAILABLE',
          message: 'Authentication service is currently unavailable'
        },
        timestamp: new Date().toISOString()
      });
    } else {
      // Other errors
      next(error);
    }
  }
});

/**
 * GET /validate
 * Validate a license
 */
router.get('/validate', async (req, res, next) => {
  try {
    // Accept activation key from either X-Activation-Key or Authorization: Bearer header
    let activationKey = req.headers['x-activation-key'];

    if (!activationKey && req.headers.authorization) {
      const authHeader = req.headers.authorization;
      if (authHeader.startsWith('Bearer ')) {
        activationKey = authHeader.substring(7);
      }
    }

    if (!activationKey) {
      return res.status(400).json({
        success: false,
        error: {
          code: 'MISSING_ACTIVATION_KEY',
          message: 'X-Activation-Key or Authorization Bearer header is required'
        },
        timestamp: new Date().toISOString()
      });
    }

    // Forward to Auth Service using Authorization header
    const response = await authServiceClient.get('/api/v1/license/validate', {
      headers: {
        'Authorization': `Bearer ${activationKey}`
      }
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
          message: 'Authentication service is currently unavailable'
        },
        timestamp: new Date().toISOString()
      });
    } else {
      next(error);
    }
  }
});

/**
 * POST /echo
 * Echo service (demo)
 */
router.post('/echo', async (req, res, next) => {
  try {
    const { message } = req.body;

    if (!message) {
      return res.status(400).json({
        success: false,
        error: {
          code: 'INVALID_REQUEST',
          message: 'Missing required field: message'
        },
        timestamp: new Date().toISOString()
      });
    }

    // Accept activation key from either X-Activation-Key or Authorization: Bearer header
    let activationKey = req.headers['x-activation-key'];

    if (!activationKey && req.headers.authorization) {
      const authHeader = req.headers.authorization;
      if (authHeader.startsWith('Bearer ')) {
        activationKey = authHeader.substring(7);
      }
    }

    // Forward to Auth Service using Authorization header
    const headers = activationKey ? { 'Authorization': `Bearer ${activationKey}` } : {};
    const response = await authServiceClient.post('/api/v1/service/echo', { message }, { headers });

    res.status(response.status).json(response.data);
  } catch (error) {
    if (error.response) {
      res.status(error.response.status).json(error.response.data);
    } else if (error.code === 'ECONNREFUSED') {
      res.status(503).json({
        success: false,
        error: {
          code: 'SERVICE_UNAVAILABLE',
          message: 'Authentication service is currently unavailable'
        },
        timestamp: new Date().toISOString()
      });
    } else {
      next(error);
    }
  }
});

module.exports = router;
