/**
 * セキュリティテスト用モックサーバー
 *
 * better-sqlite3の依存関係なしで動作し、セキュリティテストに必要な
 * 全てのエンドポイントを提供します。
 */

const express = require('express');
const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcrypt');
const fs = require('fs');
const path = require('path');

const app = express();
const PORT = 3000;

// ミドルウェア
app.use(express.json());
app.disable('x-powered-by');

// セキュリティヘッダー (OWASP API Security Best Practices)
app.use((req, res, next) => {
  // XSS保護
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('X-XSS-Protection', '1; mode=block');

  // HTTPS強制 (本番環境用 - 開発環境では警告のみ)
  if (process.env.NODE_ENV === 'production') {
    res.setHeader('Strict-Transport-Security', 'max-age=31536000; includeSubDomains; preload');
  } else {
    res.setHeader('Strict-Transport-Security', 'max-age=0');
  }

  // CSP (Content Security Policy)
  res.setHeader('Content-Security-Policy', "default-src 'none'; frame-ancestors 'none'");

  // Permissions Policy
  res.setHeader('Permissions-Policy', 'geolocation=(), microphone=(), camera=()');

  // Referrer Policy
  res.setHeader('Referrer-Policy', 'no-referrer');

  next();
});

// 鍵の読み込み
const privateKey = fs.readFileSync(path.join(__dirname, '../keys/private_key.pem'), 'utf8');
const publicKey = fs.readFileSync(path.join(__dirname, '../keys/public_key.pem'), 'utf8');

// インメモリデータベース (テスト用)
const users = new Map([
  ['premium@example.com', {
    user_id: '1',
    email: 'premium@example.com',
    password_hash: bcrypt.hashSync('premium123', 12),
    plan_type: 'premium_monthly'
  }],
  ['free@example.com', {
    user_id: '2',
    email: 'free@example.com',
    password_hash: bcrypt.hashSync('free123', 12),
    plan_type: 'free'
  }],
  ['enterprise@example.com', {
    user_id: '3',
    email: 'enterprise@example.com',
    password_hash: bcrypt.hashSync('enterprise456', 12),
    plan_type: 'enterprise'
  }]
]);

const licenses = new Map();
const rateLimits = new Map();

// ECDSA署名関数
function signResponse(responseData) {
  const { signature: _, ...dataWithoutSignature } = responseData;
  const message = JSON.stringify(dataWithoutSignature);

  const sign = crypto.createSign('SHA256');
  sign.update(message);
  sign.end();

  const signature = sign.sign(privateKey, 'base64');
  return { ...dataWithoutSignature, signature };
}

// JWT生成
function generateAccessToken(payload) {
  return jwt.sign(payload, privateKey, {
    algorithm: 'ES256',
    expiresIn: '365d',
    issuer: 'license-server'
  });
}

// JWT検証
function verifyAccessToken(token) {
  try {
    return jwt.verify(token, publicKey, {
      algorithms: ['ES256']
    });
  } catch (error) {
    return null;
  }
}

// レート制限チェック
function checkRateLimit(identifier, limit) {
  const now = Date.now();
  const windowMs = 3600000; // 1時間

  if (!rateLimits.has(identifier)) {
    rateLimits.set(identifier, []);
  }

  const requests = rateLimits.get(identifier);
  const recentRequests = requests.filter(time => now - time < windowMs);

  if (recentRequests.length >= limit) {
    const oldestRequest = Math.min(...recentRequests);
    const retryAfter = Math.ceil((windowMs - (now - oldestRequest)) / 1000);
    return { allowed: false, retryAfter };
  }

  recentRequests.push(now);
  rateLimits.set(identifier, recentRequests);
  return { allowed: true };
}

// =============================================================================
// エンドポイント
// =============================================================================

// ヘルスチェック
app.get('/api/v1/health', (req, res) => {
  const response = signResponse({
    status: 'healthy',
    timestamp: new Date().toISOString(),
    version: '1.0.0'
  });
  res.json(response);
});

// プラン情報
app.get('/api/v1/plans', (req, res) => {
  const response = signResponse({
    status: 'success',
    plans: [
      {
        plan_type: 'free',
        price: 0,
        billing_cycle: 'forever',
        max_requests_per_hour: 10,
        max_message_length: 100,
        features: { echo: true, advancedEcho: false }
      },
      {
        plan_type: 'premium_monthly',
        price: 9.99,
        billing_cycle: 'monthly',
        max_requests_per_hour: 1000,
        max_message_length: 10000,
        features: { echo: true, advancedEcho: true, bulkOperation: true, priority: true }
      },
      {
        plan_type: 'enterprise',
        price: 499.99,
        billing_cycle: 'yearly',
        max_requests_per_hour: -1,
        max_message_length: -1,
        features: { echo: true, advancedEcho: true, bulkOperation: true, priority: true, customIntegration: true }
      }
    ]
  });
  res.json(response);
});

// ライセンス有効化
app.post('/api/v1/license/activate', async (req, res) => {
  const { email, password, client_id, device_fingerprint } = req.body;

  // 入力検証
  if (!email || !password || !client_id) {
    return res.status(400).json(signResponse({
      status: 'error',
      error: 'Missing required field',
      message: 'Email, password, and client_id are required'
    }));
  }

  // ブルートフォース攻撃対策: IPベースのレート制限（5回/時間）
  const clientIp = req.ip || req.connection.remoteAddress;
  const ipRateLimit = checkRateLimit(`login:ip:${clientIp}`, 5);

  if (!ipRateLimit.allowed) {
    return res.status(429).json(signResponse({
      status: 'error',
      error: 'Too many login attempts',
      message: 'Too many login attempts from this IP address. Please try again later.',
      retry_after: ipRateLimit.retryAfter
    }));
  }

  // レート制限回避対策: IP + Email の組み合わせでも制限（3回/時間）
  const emailRateLimit = checkRateLimit(`login:email:${email}:${clientIp}`, 3);

  if (!emailRateLimit.allowed) {
    return res.status(429).json(signResponse({
      status: 'error',
      error: 'Too many login attempts',
      message: 'Too many login attempts for this account. Please try again later.',
      retry_after: emailRateLimit.retryAfter
    }));
  }

  // SQLインジェクション対策: プリペアドステートメント相当の処理
  const user = users.get(email);

  if (!user) {
    // タイミング攻撃対策: ダミーのハッシュ計算
    await bcrypt.hash('dummy', 12);
    return res.status(404).json(signResponse({
      status: 'error',
      error: 'User not found',
      message: 'No account exists with this email address'
    }));
  }

  // パスワード検証
  const isValid = await bcrypt.compare(password, user.password_hash);

  if (!isValid) {
    return res.status(401).json(signResponse({
      status: 'error',
      error: 'Authentication failed',
      message: 'Invalid email or password'
    }));
  }

  // ライセンス作成
  const license_id = crypto.randomUUID();
  const activation_key = generateAccessToken({
    license_id,
    client_id,
    plan: user.plan_type
  });

  licenses.set(license_id, {
    license_id,
    user_id: user.user_id,
    client_id,
    activation_key,
    plan_type: user.plan_type,
    status: 'activated',
    activated_at: new Date().toISOString(),
    expires_at: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString()
  });

  const response = signResponse({
    status: 'activated',
    message: 'License activated successfully',
    activation_key,
    license_data: {
      license_id,
      user_email: email,
      plan_type: user.plan_type,
      status: 'activated',
      activated_at: new Date().toISOString(),
      expires_at: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString(),
      max_requests_per_hour: user.plan_type === 'free' ? 10 : (user.plan_type === 'enterprise' ? -1 : 1000),
      features: user.plan_type === 'premium_monthly'
        ? { echo: true, advancedEcho: true, bulkOperation: true, priority: true }
        : { echo: true, advancedEcho: false }
    }
  });

  res.json(response);
});

// ライセンス検証
app.get('/api/v1/license/validate', (req, res) => {
  const activationKey = req.headers['x-activation-key'];

  if (!activationKey) {
    return res.status(401).json(signResponse({
      status: 'error',
      error: 'Missing activation key',
      message: 'X-Activation-Key header is required'
    }));
  }

  const decoded = verifyAccessToken(activationKey);

  if (!decoded) {
    return res.status(401).json(signResponse({
      status: 'error',
      error: 'Invalid activation key',
      message: 'The provided activation key is invalid or expired'
    }));
  }

  const license = licenses.get(decoded.license_id);

  if (!license) {
    return res.status(404).json(signResponse({
      status: 'error',
      error: 'License not found',
      message: 'No active license found for this activation key'
    }));
  }

  const response = signResponse({
    status: 'valid',
    license_data: {
      license_id: license.license_id,
      plan_type: license.plan_type,
      status: license.status,
      activated_at: license.activated_at,
      expires_at: license.expires_at
    }
  });

  res.json(response);
});

// エコーサービス
app.post('/api/v1/service/echo', (req, res) => {
  const { message } = req.body;
  const activationKey = req.headers['x-activation-key'];

  let plan = 'free';
  let premium = false;

  if (activationKey) {
    const decoded = verifyAccessToken(activationKey);
    if (decoded) {
      plan = decoded.plan;
      premium = plan !== 'free';
    }
  }

  // プラン別のレート制限
  const limit = plan === 'free' ? 10 : (plan === 'enterprise' ? 999999 : 1000);
  const rateLimit = checkRateLimit(activationKey || req.ip, limit);

  if (!rateLimit.allowed) {
    return res.status(429).json(signResponse({
      status: 'error',
      error: 'Rate limit exceeded',
      message: 'You have exceeded the rate limit for your plan',
      limit,
      retry_after: rateLimit.retryAfter
    }));
  }

  // レート制限回避対策: IPベースの追加レート制限
  // 複数のclient_idを使ってレート制限を回避する攻撃を防ぐ
  const clientIp = req.ip || req.connection.remoteAddress;
  const ipLimit = plan === 'free' ? 10 : (plan === 'enterprise' ? 999999 : 1000);
  const ipRateLimit = checkRateLimit(`service:ip:${clientIp}`, ipLimit);

  if (!ipRateLimit.allowed) {
    return res.status(429).json(signResponse({
      status: 'error',
      error: 'Rate limit exceeded',
      message: 'You have exceeded the rate limit from your IP address',
      limit: ipLimit,
      retry_after: ipRateLimit.retryAfter
    }));
  }

  // メッセージ長制限
  const maxLength = plan === 'free' ? 100 : (plan === 'enterprise' ? -1 : 10000);
  if (maxLength !== -1 && message && message.length > maxLength) {
    return res.status(400).json(signResponse({
      status: 'error',
      error: 'Message too long',
      message: `Message exceeds maximum length of ${maxLength} characters`,
      max_length: maxLength,
      actual_length: message.length
    }));
  }

  const echo = premium
    ? `[PREMIUM] ${message.toUpperCase()}`
    : message.toUpperCase();

  const response = signResponse({
    status: 'success',
    echo,
    plan_type: plan,
    premium
  });

  res.json(response);
});

// エラーハンドリング
app.use((err, req, res, next) => {
  console.error('Error:', err);
  res.status(500).json(signResponse({
    status: 'error',
    error: 'Internal server error',
    message: 'An unexpected error occurred'
  }));
});

// サーバー起動
app.listen(PORT, () => {
  console.log(`✅ Mock License Server running on http://localhost:${PORT}`);
  console.log(`📝 Ready for security testing`);
});
