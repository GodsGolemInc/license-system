/**
 * Configuration Management
 * Handles storing and retrieving CLI configuration
 */

const Conf = require('conf');
const path = require('path');

// Configuration schema
const schema = {
  apiBaseUrl: {
    type: 'string',
    default: 'http://localhost:3000'
  },
  activationKey: {
    type: 'string',
    default: ''
  },
  email: {
    type: 'string',
    default: ''
  },
  clientId: {
    type: 'string',
    default: ''
  },
  timeout: {
    type: 'number',
    default: 10000
  }
};

// Create configuration instance
const config = new Conf({
  projectName: 'hybrid-license-cli',
  schema,
  clearInvalidConfig: false
});

/**
 * Get configuration value
 * @param {string} key - Configuration key
 * @returns {any} Configuration value
 */
function get(key) {
  if (key) {
    return config.get(key);
  }
  return config.store;
}

/**
 * Set configuration value
 * @param {string} key - Configuration key
 * @param {any} value - Configuration value
 */
function set(key, value) {
  config.set(key, value);
}

/**
 * Delete configuration value
 * @param {string} key - Configuration key
 */
function remove(key) {
  config.delete(key);
}

/**
 * Clear all configuration
 */
function clear() {
  config.clear();
}

/**
 * Get configuration file path
 * @returns {string} Configuration file path
 */
function getPath() {
  return config.path;
}

/**
 * Check if activation key is stored
 * @returns {boolean} True if activation key exists
 */
function hasActivationKey() {
  const key = config.get('activationKey');
  return key && key.length > 0;
}

/**
 * Store activation key and related info
 * @param {string} activationKey - JWT token
 * @param {string} email - User email
 * @param {string} clientId - Client ID
 */
function storeActivation(activationKey, email, clientId) {
  config.set('activationKey', activationKey);
  config.set('email', email);
  config.set('clientId', clientId);
}

/**
 * Get stored activation info
 * @returns {object} Activation info
 */
function getActivation() {
  return {
    activationKey: config.get('activationKey'),
    email: config.get('email'),
    clientId: config.get('clientId')
  };
}

module.exports = {
  get,
  set,
  remove,
  clear,
  getPath,
  hasActivationKey,
  storeActivation,
  getActivation
};
