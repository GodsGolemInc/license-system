// Content Script for License System Extension
// Injected into web pages to provide license-protected features

console.log('License System content script loaded');

// Inject license client API into page
(function() {
  'use strict';

  // Create license client namespace
  window.LicenseSystemClient = {
    // Check if license is activated
    async isActivated() {
      return new Promise((resolve) => {
        chrome.runtime.sendMessage({ action: 'getLicense' }, (response) => {
          resolve(!!response.activationKey);
        });
      });
    },

    // Get current license data
    async getLicenseData() {
      return new Promise((resolve) => {
        chrome.runtime.sendMessage({ action: 'getLicense' }, (response) => {
          resolve(response.licenseData);
        });
      });
    },

    // Validate license
    async validate() {
      return new Promise((resolve, reject) => {
        chrome.runtime.sendMessage({ action: 'getLicense' }, (response) => {
          if (!response.activationKey) {
            reject(new Error('No activation key found'));
            return;
          }

          chrome.runtime.sendMessage(
            { action: 'validateLicense', activationKey: response.activationKey },
            (validateResponse) => {
              if (validateResponse.success) {
                resolve(validateResponse.data);
              } else {
                reject(new Error(validateResponse.error));
              }
            }
          );
        });
      });
    },

    // Use echo service
    async echo(message) {
      return new Promise((resolve, reject) => {
        chrome.runtime.sendMessage({ action: 'getLicense' }, (response) => {
          chrome.runtime.sendMessage(
            {
              action: 'useEchoService',
              activationKey: response.activationKey || '',
              message: message
            },
            (echoResponse) => {
              if (echoResponse.success) {
                resolve(echoResponse.data);
              } else {
                reject(new Error(echoResponse.error));
              }
            }
          );
        });
      });
    }
  };

  // Notify page that license client is ready
  const event = new CustomEvent('license-system-ready', {
    detail: { version: '1.0.0' }
  });
  document.dispatchEvent(event);

  console.log('LicenseSystemClient API injected into page');
})();

// Example: Automatically add license badge to page
(async function() {
  try {
    const licenseData = await window.LicenseSystemClient.getLicenseData();

    if (licenseData) {
      const badge = document.createElement('div');
      badge.id = 'license-system-badge';
      badge.style.cssText = `
        position: fixed;
        bottom: 20px;
        right: 20px;
        background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
        color: white;
        padding: 10px 20px;
        border-radius: 25px;
        font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
        font-size: 12px;
        font-weight: 600;
        box-shadow: 0 4px 12px rgba(0, 0, 0, 0.3);
        z-index: 999999;
        cursor: pointer;
        transition: transform 0.2s;
      `;

      badge.textContent = `🔐 License: ${licenseData.plan_type.toUpperCase()}`;

      badge.addEventListener('mouseenter', () => {
        badge.style.transform = 'scale(1.05)';
      });

      badge.addEventListener('mouseleave', () => {
        badge.style.transform = 'scale(1)';
      });

      badge.addEventListener('click', () => {
        chrome.runtime.sendMessage({ action: 'openPopup' });
      });

      document.body.appendChild(badge);
    }
  } catch (error) {
    console.error('Failed to add license badge:', error);
  }
})();
