/**
 * JavaScript Wrapper for Hybrid License WASM Client
 * Provides convenient Promise-based API for the Nim WASM module
 */

class HybridLicenseClient {
  constructor(wasmModule) {
    this.module = wasmModule;
    this.apiUrl = 'http://localhost:3000';
  }

  /**
   * Initialize the client
   * @param {object} options - Configuration options
   * @param {string} options.apiUrl - API Gateway base URL
   * @returns {Promise<void>}
   */
  async initialize(options = {}) {
    if (options.apiUrl) {
      this.apiUrl = options.apiUrl;
      this.module.setApiUrl(this.apiUrl);
    }
    console.log('Hybrid License Client initialized with API:', this.apiUrl);
  }

  /**
   * Set API Gateway URL
   * @param {string} url - API Gateway base URL
   */
  setApiUrl(url) {
    this.apiUrl = url;
    this.module.setApiUrl(url);
  }

  /**
   * Get current API Gateway URL
   * @returns {string} Current API URL
   */
  getApiUrl() {
    return this.module.getApiUrl();
  }

  /**
   * Activate a license
   * @param {string} email - User email
   * @param {string} password - User password
   * @param {string} clientId - Client identifier
   * @returns {Promise<object>} Activation result
   */
  async activate(email, password, clientId) {
    return new Promise((resolve, reject) => {
      try {
        const resultJson = this.module.activateLicense(email, password, clientId);
        const result = JSON.parse(resultJson);

        if (result.success) {
          // Activation key is automatically stored in WASM module
          resolve(result);
        } else {
          reject(new Error(result.error?.message || 'Activation failed'));
        }
      } catch (error) {
        reject(error);
      }
    });
  }

  /**
   * Validate license
   * @param {string} activationKey - JWT token (optional, uses stored if not provided)
   * @returns {Promise<object>} Validation result
   */
  async validate(activationKey = '') {
    return new Promise((resolve, reject) => {
      try {
        const resultJson = this.module.validateLicense(activationKey);
        const result = JSON.parse(resultJson);

        if (result.success) {
          resolve(result);
        } else {
          reject(new Error(result.error?.message || 'Validation failed'));
        }
      } catch (error) {
        reject(error);
      }
    });
  }

  /**
   * Call echo service
   * @param {string} message - Message to echo
   * @param {string} activationKey - JWT token (optional, uses stored if not provided)
   * @returns {Promise<object>} Echo result
   */
  async echo(message, activationKey = '') {
    return new Promise((resolve, reject) => {
      try {
        const resultJson = this.module.echoService(message, activationKey);
        const result = JSON.parse(resultJson);

        if (result.success) {
          resolve(result);
        } else {
          reject(new Error(result.error?.message || 'Echo service failed'));
        }
      } catch (error) {
        reject(error);
      }
    });
  }

  /**
   * Check API Gateway health
   * @returns {Promise<object>} Health status
   */
  async healthCheck() {
    return new Promise((resolve, reject) => {
      try {
        const resultJson = this.module.healthCheck();
        const result = JSON.parse(resultJson);
        resolve(result);
      } catch (error) {
        reject(error);
      }
    });
  }

  /**
   * Store activation key
   * @param {string} key - JWT token
   */
  setActivationKey(key) {
    this.module.setActivationKey(key);
  }

  /**
   * Get stored activation key
   * @returns {string} Activation key
   */
  getActivationKey() {
    return this.module.getActivationKey();
  }

  /**
   * Clear stored activation key
   */
  clearActivationKey() {
    this.module.clearActivationKey();
  }

  /**
   * Get client version
   * @returns {string} Version string
   */
  getVersion() {
    return this.module.getVersion();
  }
}

// Export for use in browsers and Node.js
if (typeof module !== 'undefined' && module.exports) {
  module.exports = HybridLicenseClient;
}
if (typeof window !== 'undefined') {
  window.HybridLicenseClient = HybridLicenseClient;
}
