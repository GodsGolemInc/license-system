// Popup UI Logic for License System Browser Extension

const SERVER_URL = 'http://localhost:3000';

// DOM Elements
const messageDiv = document.getElementById('message');
const notActivatedView = document.getElementById('not-activated-view');
const activatedView = document.getElementById('activated-view');
const activateForm = document.getElementById('activate-form');
const deactivateBtn = document.getElementById('deactivate-btn');

// Show message to user
function showMessage(text, type = 'error') {
  messageDiv.className = type;
  messageDiv.textContent = text;
  messageDiv.style.display = 'block';

  setTimeout(() => {
    messageDiv.style.display = 'none';
  }, 5000);
}

// Load license data from storage
async function loadLicenseData() {
  const result = await chrome.storage.local.get(['licenseData', 'activationKey']);
  return result;
}

// Save license data to storage
async function saveLicenseData(data) {
  await chrome.storage.local.set({
    licenseData: data,
    activationKey: data.activation_key
  });
}

// Clear license data
async function clearLicenseData() {
  await chrome.storage.local.remove(['licenseData', 'activationKey']);
}

// Activate license
async function activateLicense(email, password) {
  try {
    const response = await fetch(`${SERVER_URL}/api/v1/license/activate`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        email,
        password,
        client_id: 'browser-extension-' + Date.now(),
        device_fingerprint: navigator.userAgent
      })
    });

    if (!response.ok) {
      const error = await response.json();
      throw new Error(error.error || 'Activation failed');
    }

    const data = await response.json();

    // TODO: Verify signature with WASM module
    // const isValid = await verifySignature(data);
    // if (!isValid) throw new Error('Signature verification failed');

    await saveLicenseData(data);
    showMessage('✓ License activated successfully!', 'success');
    await updateUI();

  } catch (error) {
    showMessage('Activation failed: ' + error.message, 'error');
  }
}

// Validate license
async function validateLicense(activationKey) {
  try {
    const response = await fetch(`${SERVER_URL}/api/v1/license/validate`, {
      method: 'GET',
      headers: {
        'X-Activation-Key': activationKey
      }
    });

    if (!response.ok) {
      const error = await response.json();
      throw new Error(error.error || 'Validation failed');
    }

    const data = await response.json();

    // TODO: Verify signature with WASM module
    // const isValid = await verifySignature(data);
    // if (!isValid) throw new Error('Signature verification failed');

    return data;

  } catch (error) {
    console.error('Validation error:', error);
    return null;
  }
}

// Update UI based on license status
async function updateUI() {
  const { licenseData, activationKey } = await loadLicenseData();

  if (activationKey) {
    // Validate current license
    const validationData = await validateLicense(activationKey);

    if (validationData && validationData.status === 'valid') {
      // Show activated view
      notActivatedView.classList.add('hidden');
      activatedView.classList.remove('hidden');

      // Update plan info
      document.getElementById('plan-name').textContent =
        validationData.plan_type.toUpperCase();

      if (licenseData && licenseData.expires_at) {
        const expiresAt = new Date(licenseData.expires_at);
        document.getElementById('expires-at').textContent =
          `Expires: ${expiresAt.toLocaleDateString()}`;
      }

      // Update features
      const features = validationData.features;
      document.getElementById('feature-echo').textContent =
        features.echo ? '✓' : '❌';
      document.getElementById('feature-advanced').textContent =
        features.advancedEcho ? '✓' : '❌';
      document.getElementById('feature-bulk').textContent =
        features.bulkOperation ? '✓' : '❌';
      document.getElementById('feature-priority').textContent =
        features.priority ? '✓' : '❌';

      // Update limits
      const limits = validationData.limits;
      document.getElementById('limit-hour').textContent =
        limits.max_requests_per_hour === 2147483647 ? 'Unlimited' : limits.max_requests_per_hour;
      document.getElementById('limit-day').textContent =
        limits.max_requests_per_day === 2147483647 ? 'Unlimited' : limits.max_requests_per_day;
      document.getElementById('limit-length').textContent =
        limits.max_message_length + ' chars';

    } else {
      // License invalid, clear and show activation
      await clearLicenseData();
      showNotActivated();
    }
  } else {
    showNotActivated();
  }
}

function showNotActivated() {
  notActivatedView.classList.remove('hidden');
  activatedView.classList.add('hidden');
}

// Event Listeners
activateForm.addEventListener('submit', async (e) => {
  e.preventDefault();

  const email = document.getElementById('email').value;
  const password = document.getElementById('password').value;

  await activateLicense(email, password);
});

deactivateBtn.addEventListener('click', async () => {
  if (confirm('Are you sure you want to deactivate your license?')) {
    await clearLicenseData();
    showMessage('License deactivated', 'success');
    await updateUI();
  }
});

// Initialize UI on load
document.addEventListener('DOMContentLoaded', updateUI);

// TODO: Load and initialize WASM module for signature verification
// async function loadWASM() {
//   try {
//     const wasmModule = await import('../wasm/license_client.js');
//     await wasmModule.default(); // Initialize WASM
//     console.log('WASM module loaded successfully');
//   } catch (error) {
//     console.error('Failed to load WASM module:', error);
//   }
// }
//
// loadWASM();
