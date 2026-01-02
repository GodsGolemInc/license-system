# 🔐 セキュリティベストプラクティス

## 📖 このドキュメントについて

ライセンスシステムを安全に運用するためのセキュリティベストプラクティス、推奨設定、脅威モデル、対策手法を包括的に解説します。

## 🎯 セキュリティ目標

### CIAトライアド

```mermaid
graph TB
    A[Security Goals] --> B[Confidentiality<br/>機密性]
    A --> C[Integrity<br/>完全性]
    A --> D[Availability<br/>可用性]

    B --> E[データ暗号化]
    B --> F[アクセス制御]

    C --> G[ECDSA署名]
    C --> H[入力検証]

    D --> I[レート制限]
    D --> J[冗長化]

    style A fill:#e1f5ff
    style B fill:#ccffcc
    style C fill:#fff4cc
    style D fill:#ffcccc
```

### 脅威モデル

```mermaid
graph TB
    A[Threat Model] --> B[外部攻撃者]
    A --> C[悪意あるユーザー]
    A --> D[内部脅威]

    B --> E[DDoS攻撃]
    B --> F[中間者攻撃]
    B --> G[総当たり攻撃]

    C --> H[ライセンス共有]
    C --> I[レート制限回避]
    C --> J[APIの不正利用]

    D --> K[秘密鍵漏洩]
    D --> L[データベース侵害]
    D --> M[ログへの不正アクセス]

    style A fill:#e1f5ff
```

---

## 🔑 暗号化とキー管理

### ECDSA P-256 実装のベストプラクティス

#### 1. 鍵ペア生成

**✅ 推奨される方法:**
```bash
# OpenSSL を使用した安全な鍵生成
openssl ecparam -genkey -name prime256v1 -out private_key.pem
openssl ec -in private_key.pem -pubout -out public_key.pem

# 権限設定 (Unix系)
chmod 600 private_key.pem  # 所有者のみ読み書き
chmod 644 public_key.pem   # 全員読み取り可
```

**❌ 避けるべき方法:**
```bash
# 弱い鍵アルゴリズム
openssl ecparam -genkey -name secp192k1  # ❌ P-192は非推奨

# 不適切な権限
chmod 777 private_key.pem  # ❌ 全員アクセス可能
```

---

#### 2. 秘密鍵の保管

**本番環境での推奨方法:**

```mermaid
graph LR
    A[Private Key] --> B{Storage Method}
    B -->|Best| C[Hardware Security Module]
    B -->|Good| D[Key Management Service]
    B -->|Acceptable| E[Encrypted File System]
    B -->|Not Recommended| F[Plain Text File]

    style C fill:#ccffcc
    style D fill:#fff4cc
    style E fill:#ffe1cc
    style F fill:#ffcccc
```

**具体的な実装例:**

**Option 1: AWS KMS (推奨)**
```javascript
const AWS = require('aws-sdk');
const kms = new AWS.KMS({ region: 'us-east-1' });

// 秘密鍵の暗号化
async function encryptPrivateKey(plaintext) {
  const params = {
    KeyId: 'arn:aws:kms:us-east-1:123456789012:key/12345678-1234-1234-1234-123456789012',
    Plaintext: plaintext
  };
  const { CiphertextBlob } = await kms.encrypt(params).promise();
  return CiphertextBlob;
}

// 秘密鍵の復号化
async function decryptPrivateKey(ciphertext) {
  const params = { CiphertextBlob: ciphertext };
  const { Plaintext } = await kms.decrypt(params).promise();
  return Plaintext.toString('utf-8');
}
```

**Option 2: 環境変数 + 暗号化 (開発環境)**
```bash
# .env.encrypted (AES-256で暗号化)
PRIVATE_KEY_ENCRYPTED=U2FsdGVkX1+...

# 復号化スクリプト
openssl enc -aes-256-cbc -d -in .env.encrypted -out .env
```

**Option 3: ファイル暗号化 (最低限)**
```bash
# GPG で秘密鍵を暗号化
gpg --symmetric --cipher-algo AES256 private_key.pem

# 復号化
gpg --decrypt private_key.pem.gpg > private_key.pem
chmod 600 private_key.pem
```

---

#### 3. 鍵のローテーション

**推奨ローテーション計画:**

```mermaid
sequenceDiagram
    autonumber
    participant Admin
    participant Server
    participant Database
    participant Clients

    Admin->>Server: 新しい鍵ペア生成
    Server->>Database: 新旧両方の公開鍵を登録
    Server->>Clients: 新公開鍵を配布

    Note over Server,Clients: 移行期間 (30日)

    Server->>Server: 新秘密鍵で署名開始
    Server->>Server: 旧秘密鍵での検証も許可

    Note over Server,Clients: 全クライアント更新確認

    Server->>Database: 旧公開鍵を削除
    Admin->>Server: 旧秘密鍵を安全に削除
```

**実装例:**
```javascript
// 鍵バージョニング
const KEY_VERSIONS = {
  'v1': {
    privateKey: loadPrivateKey('keys/v1/private_key.pem'),
    publicKey: loadPublicKey('keys/v1/public_key.pem'),
    validUntil: new Date('2025-12-31')
  },
  'v2': {
    privateKey: loadPrivateKey('keys/v2/private_key.pem'),
    publicKey: loadPublicKey('keys/v2/public_key.pem'),
    validUntil: new Date('2026-12-31')
  }
};

function getActiveKey() {
  return KEY_VERSIONS['v2']; // 最新版を使用
}

function verifyWithAllKeys(signature, message) {
  for (const [version, keys] of Object.entries(KEY_VERSIONS)) {
    if (new Date() < keys.validUntil) {
      if (verifySignature(keys.publicKey, signature, message)) {
        return { valid: true, version };
      }
    }
  }
  return { valid: false };
}
```

---

## 🔒 認証とアクセス制御

### JWT セキュリティ

#### 1. JWT の安全な生成

**✅ 推奨される設定:**
```javascript
const jwt = require('jsonwebtoken');

function generateSecureToken(payload) {
  return jwt.sign(payload, privateKey, {
    algorithm: 'ES256',              // ✅ ECDSA P-256
    expiresIn: '365d',               // ✅ 有効期限設定
    issuer: 'license-server',        // ✅ 発行者明記
    audience: 'license-client',      // ✅ 対象明記
    jwtid: uuidv4(),                 // ✅ ユニークID
    notBefore: '0s'                  // ✅ 即座に有効
  });
}
```

**❌ 避けるべき設定:**
```javascript
// 弱いアルゴリズム
jwt.sign(payload, privateKey, { algorithm: 'HS256' }); // ❌ 対称鍵

// 無期限トークン
jwt.sign(payload, privateKey, {}); // ❌ expiresIn未設定

// none アルゴリズム
jwt.sign(payload, '', { algorithm: 'none' }); // ❌ 署名なし
```

---

#### 2. JWT 検証の実装

**完全な検証例:**
```javascript
function verifySecureToken(token) {
  try {
    // 検証オプション
    const options = {
      algorithms: ['ES256'],              // ✅ 許可するアルゴリズムを限定
      issuer: 'license-server',           // ✅ 発行者検証
      audience: 'license-client',         // ✅ 対象検証
      clockTolerance: 30                  // ✅ 時刻のずれを30秒許容
    };

    const decoded = jwt.verify(token, publicKey, options);

    // 追加のカスタム検証
    if (!decoded.license_id || !decoded.plan) {
      throw new Error('Missing required claims');
    }

    // JTI (JWT ID) の重複チェック (リプレイ攻撃対策)
    if (isJtiRevoked(decoded.jti)) {
      throw new Error('Token has been revoked');
    }

    return decoded;

  } catch (error) {
    console.error('JWT verification failed:', error.message);
    throw new Error('Invalid activation key');
  }
}

// JTI ブラックリスト管理
const revokedJtis = new Set();

function revokeJti(jti, expiresAt) {
  revokedJtis.add(jti);

  // 期限切れ後に自動削除
  const ttl = new Date(expiresAt) - new Date();
  setTimeout(() => revokedJtis.delete(jti), ttl);
}

function isJtiRevoked(jti) {
  return revokedJtis.has(jti);
}
```

---

### パスワード管理

#### 1. bcrypt のベストプラクティス

**✅ 推奨される実装:**
```javascript
const bcrypt = require('bcrypt');

// パスワードハッシュ化
async function hashPassword(plainPassword) {
  const saltRounds = 12; // ✅ 2025年時点の推奨値
  const hash = await bcrypt.hash(plainPassword, saltRounds);
  return hash;
}

// パスワード検証
async function verifyPassword(plainPassword, hash) {
  const isValid = await bcrypt.compare(plainPassword, hash);

  // タイミング攻撃対策: 常に一定時間かける
  await new Promise(resolve => setTimeout(resolve, 100));

  return isValid;
}
```

**パスワードポリシー:**
```javascript
function validatePasswordStrength(password) {
  const requirements = [
    { regex: /.{12,}/, message: '12文字以上必要です' },
    { regex: /[a-z]/, message: '小文字を含める必要があります' },
    { regex: /[A-Z]/, message: '大文字を含める必要があります' },
    { regex: /[0-9]/, message: '数字を含める必要があります' },
    { regex: /[^a-zA-Z0-9]/, message: '記号を含める必要があります' }
  ];

  const errors = [];
  for (const req of requirements) {
    if (!req.regex.test(password)) {
      errors.push(req.message);
    }
  }

  // 一般的なパスワードのブラックリストチェック
  const commonPasswords = ['password123', 'admin123', 'qwerty123'];
  if (commonPasswords.includes(password.toLowerCase())) {
    errors.push('よく使われるパスワードは使用できません');
  }

  return { valid: errors.length === 0, errors };
}
```

---

#### 2. パスワードリセットの安全な実装

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant Client
    participant Server
    participant Email
    participant Database

    User->>Client: パスワードリセット要求
    Client->>Server: POST /password-reset-request
    Server->>Database: リセットトークン生成<br/>(SHA-256, 有効期限1時間)
    Database-->>Server: トークン保存完了
    Server->>Email: リセットリンク送信
    Email-->>User: メール受信

    User->>Client: リセットリンククリック
    Client->>Server: GET /password-reset?token=...
    Server->>Database: トークン検証
    Database-->>Server: ✅ 有効

    User->>Client: 新パスワード入力
    Client->>Server: POST /password-reset<br/>{token, newPassword}
    Server->>Server: パスワード強度検証
    Server->>Database: bcryptでハッシュ化して更新
    Server->>Database: トークン無効化
    Database-->>Server: 完了
    Server-->>Client: ✅ リセット成功
```

**実装例:**
```javascript
// パスワードリセットトークン生成
function generateResetToken() {
  const token = crypto.randomBytes(32).toString('hex');
  const hash = crypto.createHash('sha256').update(token).digest('hex');
  const expiresAt = new Date(Date.now() + 3600000); // 1時間後

  db.prepare(`
    INSERT INTO password_reset_tokens (user_id, token_hash, expires_at)
    VALUES (?, ?, ?)
  `).run(userId, hash, expiresAt.toISOString());

  return token; // メールに送信（ハッシュ前の値）
}

// パスワードリセット実行
async function resetPassword(token, newPassword) {
  const hash = crypto.createHash('sha256').update(token).digest('hex');

  // トークン検証
  const resetToken = db.prepare(`
    SELECT * FROM password_reset_tokens
    WHERE token_hash = ? AND expires_at > datetime('now') AND used = 0
  `).get(hash);

  if (!resetToken) {
    throw new Error('Invalid or expired reset token');
  }

  // パスワード強度検証
  const { valid, errors } = validatePasswordStrength(newPassword);
  if (!valid) {
    throw new Error(`Weak password: ${errors.join(', ')}`);
  }

  // パスワード更新
  const passwordHash = await bcrypt.hash(newPassword, 12);
  db.prepare(`UPDATE users SET password_hash = ? WHERE user_id = ?`)
    .run(passwordHash, resetToken.user_id);

  // トークンを使用済みにする
  db.prepare(`UPDATE password_reset_tokens SET used = 1 WHERE token_hash = ?`)
    .run(hash);

  return { success: true };
}
```

---

## 🛡️ 入力検証とサニタイゼーション

### 1. 入力検証の階層

```mermaid
graph TB
    A[User Input] --> B[Format Validation]
    B --> C[Type Validation]
    C --> D[Range Validation]
    D --> E[Business Logic Validation]

    B --> F{Valid Format?}
    F -->|No| G[❌ Reject]
    F -->|Yes| C

    C --> H{Valid Type?}
    H -->|No| G
    H -->|Yes| D

    D --> I{Valid Range?}
    I -->|No| G
    I -->|Yes| E

    E --> J{Business Rules OK?}
    J -->|No| G
    J -->|Yes| K[✅ Accept]

    style K fill:#ccffcc
    style G fill:#ffcccc
```

### 2. 実装例

**完全な入力検証:**
```javascript
const validator = require('validator');

function validateActivationRequest(body) {
  const errors = [];

  // 1. Format Validation
  if (!body.email || typeof body.email !== 'string') {
    errors.push('Email is required and must be a string');
  } else if (!validator.isEmail(body.email)) {
    errors.push('Email format is invalid');
  }

  if (!body.password || typeof body.password !== 'string') {
    errors.push('Password is required and must be a string');
  } else if (body.password.length < 8) {
    errors.push('Password must be at least 8 characters');
  }

  // 2. Type Validation
  if (body.client_id && typeof body.client_id !== 'string') {
    errors.push('Client ID must be a string');
  }

  // 3. Range Validation
  if (body.email && body.email.length > 255) {
    errors.push('Email must not exceed 255 characters');
  }

  // 4. Pattern Validation
  const clientIdPattern = /^[a-zA-Z0-9\-_]+$/;
  if (body.client_id && !clientIdPattern.test(body.client_id)) {
    errors.push('Client ID contains invalid characters');
  }

  // 5. XSS対策: HTMLタグのエスケープ
  if (body.email) {
    body.email = validator.escape(body.email);
  }

  return { valid: errors.length === 0, errors, sanitized: body };
}
```

**SQLインジェクション対策:**
```javascript
// ✅ プリペアドステートメント使用
function getUserByEmail(email) {
  return db.prepare(`SELECT * FROM users WHERE email = ?`).get(email);
}

// ❌ 文字列連結 (脆弱)
function getUserByEmailUnsafe(email) {
  return db.exec(`SELECT * FROM users WHERE email = '${email}'`); // ❌ SQLi脆弱性
}
```

---

## 🚦 レート制限とDDoS対策

### 1. 多層レート制限

```mermaid
graph TB
    A[Incoming Request] --> B[Layer 1: Global Rate Limit]
    B --> C[Layer 2: IP-based Rate Limit]
    C --> D[Layer 3: User-based Rate Limit]
    D --> E[Layer 4: Endpoint-specific Rate Limit]

    B -->|Exceeded| F[429 Too Many Requests]
    C -->|Exceeded| F
    D -->|Exceeded| F
    E -->|Exceeded| F

    E -->|Within Limits| G[✅ Process Request]

    style G fill:#ccffcc
    style F fill:#ffcccc
```

### 2. 実装例

**階層的レート制限:**
```javascript
const rateLimit = require('express-rate-limit');
const RedisStore = require('rate-limit-redis');
const Redis = require('ioredis');

const redis = new Redis();

// Layer 1: グローバル制限
const globalLimiter = rateLimit({
  store: new RedisStore({ client: redis }),
  windowMs: 15 * 60 * 1000, // 15分
  max: 1000,                 // 全体で1000リクエスト
  message: 'Too many requests from this server, please try again later.'
});

// Layer 2: IP単位制限
const ipLimiter = rateLimit({
  store: new RedisStore({ client: redis }),
  windowMs: 60 * 60 * 1000, // 1時間
  max: 100,                 // IPあたり100リクエスト
  keyGenerator: (req) => req.ip,
  message: 'Too many requests from this IP, please try again later.'
});

// Layer 3: ユーザー単位制限（プラン別）
function userRateLimiter(req, res, next) {
  const planLimits = {
    free: 10,
    premium_monthly: 1000,
    premium_yearly: 1000,
    enterprise: -1 // 無制限
  };

  const plan = req.licenseInfo?.plan_type || 'free';
  const limit = planLimits[plan];

  if (limit === -1) {
    return next(); // 無制限
  }

  const key = `rate:${req.licenseInfo.license_id}`;
  const windowMs = 3600000; // 1時間

  redis.multi()
    .incr(key)
    .pexpire(key, windowMs)
    .exec((err, results) => {
      if (err) return res.status(500).json({ error: 'Rate limit check failed' });

      const count = results[0][1];

      if (count > limit) {
        return res.status(429).json({
          status: 'error',
          error: 'Rate limit exceeded',
          limit,
          retry_after: Math.ceil(windowMs / 1000)
        });
      }

      next();
    });
}

// Layer 4: エンドポイント固有制限
const echoLimiter = rateLimit({
  windowMs: 60 * 1000, // 1分
  max: 10,             // エンドポイント固有: 毎分10リクエスト
  skipSuccessfulRequests: false
});

// 適用
app.use(globalLimiter);
app.use(ipLimiter);
app.post('/api/v1/service/echo', userRateLimiter, echoLimiter, echoHandler);
```

---

## 📝 ログとモニタリング

### 1. セキュリティログ

**ログすべきイベント:**
```javascript
const securityEvents = {
  // 認証関連
  LOGIN_SUCCESS: 'User logged in successfully',
  LOGIN_FAILURE: 'Login attempt failed',
  PASSWORD_RESET_REQUESTED: 'Password reset requested',
  PASSWORD_CHANGED: 'Password changed',

  // ライセンス関連
  LICENSE_ACTIVATED: 'License activated',
  LICENSE_DEACTIVATED: 'License deactivated',
  LICENSE_VALIDATION_FAILED: 'License validation failed',

  // セキュリティイベント
  RATE_LIMIT_EXCEEDED: 'Rate limit exceeded',
  INVALID_JWT: 'Invalid JWT token detected',
  SIGNATURE_VERIFICATION_FAILED: 'Signature verification failed',
  SQL_INJECTION_ATTEMPT: 'Possible SQL injection attempt detected',
  XSS_ATTEMPT: 'Possible XSS attempt detected'
};

function logSecurityEvent(eventType, details) {
  const logEntry = {
    timestamp: new Date().toISOString(),
    event: eventType,
    severity: getSeverity(eventType),
    details: {
      ip: details.ip,
      userAgent: details.userAgent,
      userId: details.userId,
      licenseId: details.licenseId,
      endpoint: details.endpoint,
      ...details.extra
    }
  };

  // ファイルログ
  fs.appendFileSync('logs/security.log', JSON.stringify(logEntry) + '\n');

  // SIEM連携 (本番環境)
  if (process.env.NODE_ENV === 'production') {
    sendToSIEM(logEntry);
  }

  // アラート (重大度が高い場合)
  if (logEntry.severity === 'CRITICAL') {
    sendAlert(logEntry);
  }
}

function getSeverity(eventType) {
  const severityMap = {
    LOGIN_FAILURE: 'MEDIUM',
    RATE_LIMIT_EXCEEDED: 'MEDIUM',
    INVALID_JWT: 'HIGH',
    SIGNATURE_VERIFICATION_FAILED: 'CRITICAL',
    SQL_INJECTION_ATTEMPT: 'CRITICAL'
  };
  return severityMap[eventType] || 'LOW';
}
```

---

### 2. 異常検知

**自動アラート例:**
```javascript
// 短時間での大量ログイン失敗を検知
function detectBruteForce(email) {
  const key = `login:failures:${email}`;
  const threshold = 5;
  const windowMs = 300000; // 5分

  redis.incr(key, (err, count) => {
    if (count === 1) {
      redis.pexpire(key, windowMs);
    }

    if (count >= threshold) {
      logSecurityEvent('BRUTE_FORCE_DETECTED', {
        email,
        attemptCount: count,
        message: `${count} failed login attempts in 5 minutes`
      });

      // アカウントを一時ロック
      lockAccount(email, 3600000); // 1時間
    }
  });
}

// 異常なAPI使用パターンを検知
function detectAnomalousUsage(licenseId) {
  const key = `usage:${licenseId}`;

  redis.zcard(key, (err, count) => {
    if (count > 1000 && isWithinHour(key)) {
      logSecurityEvent('ANOMALOUS_USAGE_DETECTED', {
        licenseId,
        requestCount: count,
        message: 'Unusual spike in API usage detected'
      });
    }
  });
}
```

---

## 🌐 ネットワークセキュリティ

### 1. HTTPS の強制

**Nginxリバースプロキシ設定:**
```nginx
server {
    listen 80;
    server_name api.yourdomain.com;

    # HTTPを強制的にHTTPSにリダイレクト
    return 301 https://$server_name$request_uri;
}

server {
    listen 443 ssl http2;
    server_name api.yourdomain.com;

    # TLS 1.3 のみ許可
    ssl_protocols TLSv1.3;
    ssl_prefer_server_ciphers on;
    ssl_ciphers 'TLS_AES_128_GCM_SHA256:TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256';

    # HSTS (HTTP Strict Transport Security)
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains; preload" always;

    # 証明書設定 (Let's Encrypt推奨)
    ssl_certificate /etc/letsencrypt/live/api.yourdomain.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/api.yourdomain.com/privkey.pem;

    # セキュリティヘッダー
    add_header X-Frame-Options "DENY" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Referrer-Policy "no-referrer-when-downgrade" always;
    add_header Content-Security-Policy "default-src 'self'" always;

    location / {
        proxy_pass http://localhost:3000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

---

### 2. CORS 設定

**安全なCORS設定:**
```javascript
const cors = require('cors');

// ホワイトリスト方式
const allowedOrigins = [
  'https://yourdomain.com',
  'https://app.yourdomain.com'
];

app.use(cors({
  origin: function(origin, callback) {
    // APIツール（Postman等）からのリクエストを許可
    if (!origin) return callback(null, true);

    if (allowedOrigins.indexOf(origin) !== -1) {
      callback(null, true);
    } else {
      callback(new Error('Not allowed by CORS'));
    }
  },
  credentials: true,
  methods: ['GET', 'POST', 'DELETE'],
  allowedHeaders: ['Content-Type', 'X-Activation-Key'],
  exposedHeaders: ['X-RateLimit-Limit', 'X-RateLimit-Remaining'],
  maxAge: 86400 // 24時間
}));
```

---

## 🧪 セキュリティテスト

### 1. 自動セキュリティスキャン

**npm audit:**
```bash
# 依存関係の脆弱性チェック
npm audit

# 自動修正
npm audit fix

# 重大度が高い脆弱性のみ表示
npm audit --audit-level=high
```

**Snyk統合:**
```bash
# Snykインストール
npm install -g snyk

# 認証
snyk auth

# 脆弱性スキャン
snyk test

# 継続的監視
snyk monitor
```

---

### 2. 侵入テスト

**OWASPZAPを使用した自動テスト:**
```bash
# Docker で OWASP ZAP 起動
docker run -t owasp/zap2docker-stable zap-baseline.py \
  -t http://localhost:3000/api/v1 \
  -r zap_report.html
```

**手動侵入テストチェックリスト:**
- [ ] SQL インジェクション
- [ ] XSS (Cross-Site Scripting)
- [ ] CSRF (Cross-Site Request Forgery)
- [ ] 認証バイパス
- [ ] 認可の欠陥
- [ ] セッション管理の脆弱性
- [ ] 機密データの露出
- [ ] XXE (XML External Entities)
- [ ] 安全でないデシリアライゼーション
- [ ] 不十分なログとモニタリング

---

## 🔗 関連ドキュメント

- [脆弱性対策](./vulnerability-protection.md) - 具体的な脆弱性と対策
- [鍵管理](./key-management.md) - 暗号鍵のライフサイクル管理
- [エラーハンドリング](../client/error-handling.md) - クライアント側セキュリティ

---

**次のステップ**: [脆弱性対策](./vulnerability-protection.md)を読んで、OWASP Top 10対策を学びましょう。
