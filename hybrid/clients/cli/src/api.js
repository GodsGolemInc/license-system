/**
 * API Client
 * Handles all HTTP requests to the API Gateway
 */

const axios = require('axios');
const config = require('./config');

// Create axios instance with default config
const createClient = () => {
  const baseURL = config.get('apiBaseUrl');
  const timeout = config.get('timeout');

  return axios.create({
    baseURL,
    timeout,
    headers: {
      'Content-Type': 'application/json',
      'User-Agent': 'hybrid-license-cli/1.0.0'
    }
  });
};

/**
 * Activate license
 * @param {string} email - User email
 * @param {string} password - User password
 * @param {string} clientId - Client identifier
 * @returns {Promise<object>} Activation response
 */
async function activateLicense(email, password, clientId) {
  const client = createClient();

  try {
    const response = await client.post('/api/v1/license/activate', {
      email,
      password,
      client_id: clientId
    });

    return response.data;
  } catch (error) {
    if (error.response) {
      // Server responded with error status
      throw new Error(error.response.data.error?.message || 'Activation failed');
    } else if (error.request) {
      // Request made but no response
      throw new Error('No response from server. Is the API Gateway running?');
    } else {
      // Error setting up request
      throw new Error(error.message);
    }
  }
}

/**
 * Validate license
 * @param {string} activationKey - JWT token
 * @returns {Promise<object>} Validation response
 */
async function validateLicense(activationKey) {
  const client = createClient();

  try {
    const response = await client.get('/api/v1/license/validate', {
      headers: {
        'Authorization': `Bearer ${activationKey}`
      }
    });

    return response.data;
  } catch (error) {
    if (error.response) {
      throw new Error(error.response.data.error?.message || 'Validation failed');
    } else if (error.request) {
      throw new Error('No response from server. Is the API Gateway running?');
    } else {
      throw new Error(error.message);
    }
  }
}

/**
 * Call echo service (demo feature)
 * @param {string} activationKey - JWT token
 * @param {string} message - Message to echo
 * @returns {Promise<object>} Echo response
 */
async function echoService(activationKey, message) {
  const client = createClient();

  try {
    const response = await client.post('/api/v1/service/echo', {
      message
    }, {
      headers: {
        'Authorization': `Bearer ${activationKey}`
      }
    });

    return response.data;
  } catch (error) {
    if (error.response) {
      throw new Error(error.response.data.error?.message || 'Echo service failed');
    } else if (error.request) {
      throw new Error('No response from server. Is the API Gateway running?');
    } else {
      throw new Error(error.message);
    }
  }
}

/**
 * Health check
 * @returns {Promise<object>} Health status
 */
async function healthCheck() {
  const client = createClient();

  try {
    const response = await client.get('/health');
    return response.data;
  } catch (error) {
    throw new Error('Health check failed: ' + error.message);
  }
}

module.exports = {
  activateLicense,
  validateLicense,
  echoService,
  healthCheck
};
