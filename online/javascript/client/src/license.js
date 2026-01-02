/**
 * ライセンス管理モジュール (クライアント側)
 * 署名検証、ライセンス保存・読み込み
 */

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const jwt = require('jsonwebtoken');

// 公開鍵の読み込み (サーバーから配布された鍵)
const PUBLIC_KEY_PATH = path.join(__dirname, '../keys/public_key.pem');
let publicKey;

try {
  publicKey = fs.readFileSync(PUBLIC_KEY_PATH, 'utf8');
  console.log('🔐 Public key loaded successfully');
} catch (error) {
  console.error('❌ Failed to load public key:', error.message);
  process.exit(1);
}

/**
 * サーバーレスポンスの署名を検証
 */
function verifyServerSignature(response) {
  if (!response.signature) {
    throw new Error('No signature in response');
  }

  const { signature, ...dataWithoutSignature } = response;
  const message = JSON.stringify(dataWithoutSignature);

  const verify = crypto.createVerify('SHA256');
  verify.update(message);
  verify.end();

  const isValid = verify.verify(publicKey, signature, 'base64');

  if (!isValid) {
    throw new Error('Invalid signature! Response may have been tampered with.');
  }

  return true;
}

/**
 * JWT トークンをデコード (検証なしで内容を確認)
 */
function decodeToken(token) {
  try {
    return jwt.decode(token);
  } catch (error) {
    return null;
  }
}

/**
 * ライセンスをファイルに保存
 */
function saveLicense(activationKey, licenseData) {
  const licenseFilePath = process.env.LICENSE_FILE || './.license';

  const data = {
    activation_key: activationKey,
    license_data: licenseData,
    saved_at: new Date().toISOString()
  };

  fs.writeFileSync(licenseFilePath, JSON.stringify(data, null, 2));
  console.log(`💾 License saved to: ${licenseFilePath}`);
}

/**
 * ライセンスをファイルから読み込み
 */
function loadLicense() {
  const licenseFilePath = process.env.LICENSE_FILE || './.license';

  if (!fs.existsSync(licenseFilePath)) {
    return null;
  }

  try {
    const data = fs.readFileSync(licenseFilePath, 'utf8');
    return JSON.parse(data);
  } catch (error) {
    console.error('Failed to load license:', error.message);
    return null;
  }
}

/**
 * ライセンスを削除
 */
function deleteLicense() {
  const licenseFilePath = process.env.LICENSE_FILE || './.license';

  if (fs.existsSync(licenseFilePath)) {
    fs.unlinkSync(licenseFilePath);
    console.log('🗑️  License deleted');
  }
}

/**
 * ライセンス情報を表示
 */
function displayLicenseInfo(licenseData) {
  console.log('\n' + '='.repeat(60));
  console.log('📜 License Information');
  console.log('='.repeat(60));
  console.log(`Status: ${licenseData.status || 'Unknown'}`);
  console.log(`Plan: ${licenseData.plan_type || 'Free'}`);

  if (licenseData.license_id) {
    console.log(`License ID: ${licenseData.license_id}`);
  }

  if (licenseData.expires_at) {
    console.log(`Expires: ${new Date(licenseData.expires_at).toLocaleString()}`);
  }

  if (licenseData.activated_at) {
    console.log(`Activated: ${new Date(licenseData.activated_at).toLocaleString()}`);
  }

  if (licenseData.validation_count !== undefined) {
    console.log(`Validations: ${licenseData.validation_count}`);
  }

  console.log('='.repeat(60) + '\n');
}

module.exports = {
  verifyServerSignature,
  decodeToken,
  saveLicense,
  loadLicense,
  deleteLicense,
  displayLicenseInfo,
  publicKey
};
