// Background Service Worker for License System Extension

console.log('License System background service worker loaded');

// Listen for extension installation
chrome.runtime.onInstalled.addListener((details) => {
  if (details.reason === 'install') {
    console.log('License System extension installed');
    // Open welcome page
    chrome.tabs.create({
      url: 'popup/popup.html'
    });
  } else if (details.reason === 'update') {
    console.log('License System extension updated');
  }
});

// Message handler for communication with content scripts
chrome.runtime.onMessage.addListener((request, sender, sendResponse) => {
  console.log('Received message:', request);

  if (request.action === 'getLicense') {
    // Get license data from storage
    chrome.storage.local.get(['licenseData', 'activationKey'], (result) => {
      sendResponse(result);
    });
    return true; // Async response
  }

  if (request.action === 'validateLicense') {
    // Validate license with server
    validateLicense(request.activationKey)
      .then(data => sendResponse({ success: true, data }))
      .catch(error => sendResponse({ success: false, error: error.message }));
    return true; // Async response
  }

  if (request.action === 'useEchoService') {
    // Use echo service
    useEchoService(request.activationKey, request.message)
      .then(data => sendResponse({ success: true, data }))
      .catch(error => sendResponse({ success: false, error: error.message }));
    return true; // Async response
  }
});

// Validate license
async function validateLicense(activationKey) {
  const response = await fetch('http://localhost:3000/api/v1/license/validate', {
    method: 'GET',
    headers: {
      'X-Activation-Key': activationKey
    }
  });

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error || 'Validation failed');
  }

  return await response.json();
}

// Use echo service
async function useEchoService(activationKey, message) {
  const response = await fetch('http://localhost:3000/api/v1/service/echo', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Activation-Key': activationKey || ''
    },
    body: JSON.stringify({ message })
  });

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error || 'Echo service failed');
  }

  return await response.json();
}

// Periodic license validation (every 1 hour)
chrome.alarms.create('validateLicense', {
  periodInMinutes: 60
});

chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === 'validateLicense') {
    chrome.storage.local.get(['activationKey'], async (result) => {
      if (result.activationKey) {
        try {
          const data = await validateLicense(result.activationKey);
          console.log('License validated successfully:', data);
        } catch (error) {
          console.error('License validation failed:', error);
          // Optionally notify user
          chrome.notifications.create({
            type: 'basic',
            iconUrl: '../icons/icon-48.png',
            title: 'License Validation Failed',
            message: 'Please check your license status'
          });
        }
      }
    });
  }
});

// Export functions for testing
if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    validateLicense,
    useEchoService
  };
}
