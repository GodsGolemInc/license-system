/**
 * 暗号化モジュール
 * ECDSA P-256 署名・検証、JWTトークン生成
 */

const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const fs = require('fs');
const path = require('path');

// ECDSA P-256 鍵ペアの読み込み
const PRIVATE_KEY_PATH = path.join(__dirname, '../keys/private_key.pem');
const PUBLIC_KEY_PATH = path.join(__dirname, '../keys/public_key.pem');

let privateKey, publicKey;

try {
  privateKey = fs.readFileSync(PRIVATE_KEY_PATH, 'utf8');
  publicKey = fs.readFileSync(PUBLIC_KEY_PATH, 'utf8');
  console.log('🔐 ECDSA keys loaded successfully');
} catch (error) {
  console.error('❌ Failed to load ECDSA keys:', error.message);
  process.exit(1);
}

/**
 * レスポンスに ECDSA P-256 署名を付与
 * Video DownloadHelperと同じ方式
 */
function signResponse(responseData) {
  const message = JSON.stringify(responseData);
  const sign = crypto.createSign('SHA256');
  sign.update(message);
  sign.end();

  const signature = sign.sign(privateKey, 'base64');

  return {
    ...responseData,
    signature
  };
}

/**
 * 署名を検証
 */
function verifySignature(responseData, signature) {
  const { signature: _, ...dataWithoutSignature } = responseData;
  const message = JSON.stringify(dataWithoutSignature);

  const verify = crypto.createVerify('SHA256');
  verify.update(message);
  verify.end();

  return verify.verify(publicKey, signature, 'base64');
}

/**
 * JWT アクセストークンを生成 (ECDSA P-256)
 */
function generateAccessToken(payload) {
  return jwt.sign(payload, privateKey, {
    algorithm: 'ES256',
    expiresIn: process.env.JWT_EXPIRES_IN || '365d'
  });
}

/**
 * JWT トークンを検証
 */
function verifyAccessToken(token) {
  try {
    return jwt.verify(token, publicKey, {
      algorithms: ['ES256']
    });
  } catch (error) {
    return null;
  }
}

/**
 * デバイスフィンガープリントを生成
 */
function generateDeviceFingerprint(userAgent, ipAddress) {
  const data = `${userAgent}|${ipAddress}`;
  return crypto.createHash('sha256').update(data).digest('hex');
}

/**
 * cyrb53 ハッシュ関数 (Video DownloadHelperと同じ)
 * クライアントID検証用
 */
function cyrb53Hash(str, seed = 0) {
  let h1 = 0xdeadbeef ^ seed;
  let h2 = 0x41c6ce57 ^ seed;

  for (let i = 0, ch; i < str.length; i++) {
    ch = str.charCodeAt(i);
    h1 = Math.imul(h1 ^ ch, 2654435761);
    h2 = Math.imul(h2 ^ ch, 1597334677);
  }

  h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507);
  h1 ^= Math.imul(h2 ^ (h2 >>> 13), 3266489909);
  h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507);
  h2 ^= Math.imul(h1 ^ (h1 >>> 13), 3266489909);

  return 4294967296 * (2097151 & h2) + (h1 >>> 0);
}

module.exports = {
  signResponse,
  verifySignature,
  generateAccessToken,
  verifyAccessToken,
  generateDeviceFingerprint,
  cyrb53Hash,
  publicKey,
  privateKey
};
