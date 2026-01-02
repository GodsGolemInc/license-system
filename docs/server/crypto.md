# 🔐 暗号化モジュール

## 📖 このドキュメントについて

ライセンス認証システムの暗号化機能、ECDSA署名、JWT発行・検証の実装詳細を説明します。

## 🎯 暗号化モジュールの役割

```mermaid
graph TB
    A[Crypto Module] --> B[ECDSA Signing]
    A --> C[JWT Operations]
    A --> D[Password Hashing]
    A --> E[Fingerprint Generation]

    B --> F[signResponse]
    B --> G[verifySignature]

    C --> H[generateAccessToken]
    C --> I[verifyAccessToken]

    D --> J[bcrypt hash]
    D --> K[bcrypt compare]

    E --> L[SHA-256 hash]

    style A fill:#e1f5ff
    style B fill:#ffe1e1
    style C fill:#fff4e1
    style D fill:#ccffcc
    style E fill:#f0f0f0
```

### 主要機能

1. **ECDSA P-256署名**: レスポンスの改ざん防止
2. **JWT発行・検証**: Stateless認証トークン
3. **パスワードハッシュ**: bcryptによる安全な保存
4. **フィンガープリント生成**: デバイス識別

## 🔑 鍵管理

### 鍵ペア生成

```bash
# ECDSA P-256 鍵ペアの生成

# 1. 秘密鍵生成
openssl ecparam -name prime256v1 -genkey -noout -out private_key.pem

# 2. 公開鍵抽出
openssl ec -in private_key.pem -pubout -out public_key.pem

# 3. 鍵情報の確認
openssl ec -in private_key.pem -text -noout
```

### 鍵ファイル構造

```
keys/
├── private_key.pem     # 秘密鍵（サーバー専用、Git管理外）
└── public_key.pem      # 公開鍵（クライアントに配布）
```

**private_key.pem（秘密鍵）:**
```
-----BEGIN EC PRIVATE KEY-----
MHcCAQEEIAb8j3FqG5H4h1vVaQ8r2p6M3kN9L0sPqXwYtZ7uIcDBoAoGCCqGSM49
AwEHoUQDQgAE9DmBBM6+QgPCFXI+gALS+yy/w+Aie27LmtSZa1Z1V2UuakzRlsLh
+8VLtOJzGpVW2zt4mjR35EXTeaHNCH4lAA==
-----END EC PRIVATE KEY-----
```

**public_key.pem（公開鍵）:**
```
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE9DmBBM6+QgPCFXI+gALS+yy/w+Ai
e27LmtSZa1Z1V2UuakzRlsLh+8VLtOJzGpVW2zt4mjR35EXTeaHNCH4lAA==
-----END PUBLIC KEY-----
```

### 鍵の読み込み

```javascript
// server/src/crypto.js
const fs = require('fs');
const path = require('path');

// 鍵ファイルのパス
const KEYS_DIR = path.join(__dirname, '../keys');
const PRIVATE_KEY_PATH = path.join(KEYS_DIR, 'private_key.pem');
const PUBLIC_KEY_PATH = path.join(KEYS_DIR, 'public_key.pem');

// 鍵の読み込み
const privateKey = fs.readFileSync(PRIVATE_KEY_PATH, 'utf8');
const publicKey = fs.readFileSync(PUBLIC_KEY_PATH, 'utf8');

// 鍵の検証
if (!privateKey || !publicKey) {
  throw new Error('Failed to load ECDSA keys');
}

console.log('✅ ECDSA P-256 keys loaded successfully');
```

## 📝 ECDSA署名

### 署名生成

```javascript
const crypto = require('crypto');

/**
 * ECDSA P-256署名を生成
 * @param {Object} responseData - 署名対象のデータ
 * @returns {Object} 署名付きレスポンス
 */
function signResponse(responseData) {
  // 1. レスポンスをJSON文字列化
  const message = JSON.stringify(responseData);

  // 2. SHA-256ハッシュ計算のための署名オブジェクト作成
  const sign = crypto.createSign('SHA256');

  // 3. メッセージをハッシュ化
  sign.update(message);
  sign.end();

  // 4. 秘密鍵でECDSA署名生成
  const signature = sign.sign(privateKey, 'base64');

  // 5. 署名付きレスポンスを返却
  return {
    ...responseData,
    signature: signature
  };
}

module.exports = { signResponse };
```

### 署名検証

```javascript
/**
 * ECDSA P-256署名を検証
 * @param {Object} response - 署名付きレスポンス
 * @returns {boolean} 検証結果
 * @throws {Error} 署名が無効な場合
 */
function verifySignature(response) {
  // 1. 署名を分離
  const { signature, ...dataWithoutSignature } = response;

  if (!signature) {
    throw new Error('No signature found in response');
  }

  // 2. データ部分のみJSON文字列化
  const message = JSON.stringify(dataWithoutSignature);

  // 3. SHA-256ハッシュ計算のための検証オブジェクト作成
  const verify = crypto.createVerify('SHA256');

  // 4. メッセージをハッシュ化
  verify.update(message);
  verify.end();

  // 5. 公開鍵でECDSA署名検証
  const isValid = verify.verify(publicKey, signature, 'base64');

  if (!isValid) {
    throw new Error('Invalid signature! Response may have been tampered with.');
  }

  return true;
}

module.exports = { verifySignature };
```

### 署名フロー図

```mermaid
sequenceDiagram
    autonumber
    participant Data as Response Data
    participant Crypto as Crypto Module
    participant Hash as SHA-256
    participant ECDSA as ECDSA P-256
    participant Key as Private Key

    Data->>Crypto: signResponse(data)
    Crypto->>Hash: JSON.stringify(data)
    Hash->>Hash: SHA-256 hash calculation
    Hash->>ECDSA: hash value
    Key->>ECDSA: private key
    ECDSA->>ECDSA: ECDSA signature calculation
    ECDSA-->>Crypto: signature (Base64)
    Crypto-->>Data: {data, signature}
```

### 使用例

```javascript
// サーバー側でレスポンスを署名
const response = {
  status: 'activated',
  license_id: '550e8400-e29b-41d4-a716-446655440000',
  plan_type: 'premium_monthly'
};

const signedResponse = signResponse(response);
console.log(signedResponse);
// {
//   status: 'activated',
//   license_id: '550e8400-...',
//   plan_type: 'premium_monthly',
//   signature: 'MEUCIQDz7M...'  ← ECDSA署名
// }
```

## 🎫 JWT Operations

### JWT発行

```javascript
const jwt = require('jsonwebtoken');

/**
 * JWTトークンを生成（ES256アルゴリズム使用）
 * @param {Object} payload - トークンに含めるデータ
 * @returns {string} JWT token
 */
function generateAccessToken(payload) {
  const token = jwt.sign(
    payload,
    privateKey,
    {
      algorithm: 'ES256',      // ECDSA P-256 + SHA-256
      expiresIn: '365d',       // 有効期限: 1年
      issuer: 'license-server' // 発行者
    }
  );

  return token;
}

module.exports = { generateAccessToken };
```

### JWT検証

```javascript
/**
 * JWTトークンを検証
 * @param {string} token - 検証するトークン
 * @returns {Object} デコードされたペイロード
 * @throws {Error} トークンが無効な場合
 */
function verifyAccessToken(token) {
  try {
    const decoded = jwt.verify(
      token,
      publicKey,
      {
        algorithms: ['ES256'],     // ES256のみ許可
        issuer: 'license-server'   // 発行者確認
      }
    );

    return decoded;

  } catch (error) {
    if (error.name === 'TokenExpiredError') {
      throw new Error('Token has expired');
    } else if (error.name === 'JsonWebTokenError') {
      throw new Error('Invalid token');
    } else if (error.name === 'NotBeforeError') {
      throw new Error('Token not yet valid');
    } else {
      throw error;
    }
  }
}

module.exports = { verifyAccessToken };
```

### JWTフロー図

```mermaid
sequenceDiagram
    autonumber
    participant Payload
    participant JWT Module
    participant ECDSA
    participant Key as Private Key

    Note over Payload: === JWT生成 ===

    Payload->>JWT Module: generateAccessToken(payload)
    JWT Module->>JWT Module: Base64(header)
    JWT Module->>JWT Module: Base64(payload)
    JWT Module->>ECDSA: ECDSA署名生成
    Key->>ECDSA: private key
    ECDSA-->>JWT Module: signature
    JWT Module-->>Payload: JWT Token<br/>(header.payload.signature)

    Note over Payload: === JWT検証 ===

    Payload->>JWT Module: verifyAccessToken(token)
    JWT Module->>JWT Module: token分割
    JWT Module->>JWT Module: Base64デコード
    JWT Module->>ECDSA: ECDSA署名検証
    ECDSA-->>JWT Module: valid/invalid
    JWT Module-->>Payload: decoded payload
```

### 使用例

```javascript
// JWT生成
const payload = {
  sub: '550e8400-e29b-41d4-a716-446655440000',  // ユーザーID
  plan: 'premium_monthly',                      // プラン種別
  client_id: 'demo-client-001'                  // クライアントID
};

const token = generateAccessToken(payload);
console.log('JWT Token:', token);
// eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOi...

// JWT検証
try {
  const decoded = verifyAccessToken(token);
  console.log('Decoded payload:', decoded);
  // {
  //   sub: '550e8400-...',
  //   plan: 'premium_monthly',
  //   client_id: 'demo-client-001',
  //   iat: 1699564800,
  //   exp: 1731100800,
  //   iss: 'license-server'
  // }
} catch (error) {
  console.error('Token verification failed:', error.message);
}
```

## 🔒 パスワードハッシュ

### bcryptハッシュ化

```javascript
const bcrypt = require('bcrypt');

const SALT_ROUNDS = 10;  // 計算コスト（10推奨）

/**
 * パスワードをbcryptでハッシュ化
 * @param {string} plainPassword - 平文パスワード
 * @returns {Promise<string>} ハッシュ化されたパスワード
 */
async function hashPassword(plainPassword) {
  const hash = await bcrypt.hash(plainPassword, SALT_ROUNDS);
  return hash;
}

/**
 * パスワードを検証
 * @param {string} plainPassword - 平文パスワード
 * @param {string} hash - ハッシュ化されたパスワード
 * @returns {Promise<boolean>} 一致したか
 */
async function verifyPassword(plainPassword, hash) {
  const isMatch = await bcrypt.compare(plainPassword, hash);
  return isMatch;
}

module.exports = { hashPassword, verifyPassword };
```

### bcryptフロー図

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant bcrypt
    participant Salt
    participant Hash

    Note over User,Hash: === ハッシュ化 ===

    User->>bcrypt: plainPassword
    bcrypt->>Salt: ソルト生成（ランダム）
    Salt-->>bcrypt: salt
    bcrypt->>Hash: hash(password + salt)
    Hash-->>bcrypt: hash
    bcrypt-->>User: $2b$10$abcd...（60文字）

    Note over User,Hash: === 検証 ===

    User->>bcrypt: plainPassword + storedHash
    bcrypt->>bcrypt: storedHashからソルト抽出
    bcrypt->>Hash: hash(password + salt)
    Hash-->>bcrypt: newHash
    bcrypt->>bcrypt: newHash === storedHash ?
    bcrypt-->>User: true/false
```

### 使用例

```javascript
// ユーザー登録時
async function registerUser(email, plainPassword) {
  // パスワードをハッシュ化
  const passwordHash = await hashPassword(plainPassword);
  // $2b$10$abc...（60文字のハッシュ）

  // データベースに保存
  const userId = createUser(email, passwordHash);

  return userId;
}

// ログイン時
async function authenticateUser(email, plainPassword) {
  // ユーザー取得
  const user = getUserByEmail(email);

  if (!user) {
    throw new Error('User not found');
  }

  // パスワード検証
  const isValid = await verifyPassword(plainPassword, user.password_hash);

  if (!isValid) {
    throw new Error('Invalid password');
  }

  return user;
}
```

## 🖨️ デバイスフィンガープリント

### フィンガープリント生成

```javascript
/**
 * デバイスフィンガープリントを生成
 * @param {string} userAgent - User-Agent文字列
 * @param {string} ipAddress - IPアドレス
 * @returns {string} SHA-256ハッシュ（16進数）
 */
function generateDeviceFingerprint(userAgent, ipAddress) {
  const data = `${userAgent}|${ipAddress}`;

  const hash = crypto.createHash('sha256')
    .update(data)
    .digest('hex');

  return hash;
}

module.exports = { generateDeviceFingerprint };
```

### 使用例

```javascript
// アクティベーション時
const deviceFingerprint = generateDeviceFingerprint(
  req.headers['user-agent'],
  req.ip
);
// e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855

// データベースに保存
createLicense(
  subscriptionId,
  clientId,
  activationKey,
  deviceFingerprint
);
```

## 🔍 セキュリティ考慮事項

### 鍵管理

```mermaid
graph TB
    A[Key Management] --> B[秘密鍵]
    A --> C[公開鍵]

    B --> D[❌ Gitにコミットしない]
    B --> E[❌ ハードコードしない]
    B --> F[✅ 環境変数で管理]
    B --> G[✅ ファイルパーミッション制限]
    B --> H[✅ 定期的にローテーション]

    C --> I[✅ クライアントに配布OK]
    C --> J[✅ Gitにコミット可能]

    style B fill:#ffcccc
    style C fill:#ccffcc
```

### ベストプラクティス

#### 1. 秘密鍵の保護

```bash
# ファイルパーミッション制限（所有者のみ読み書き）
chmod 600 keys/private_key.pem

# .gitignoreに追加
echo "keys/private_key.pem" >> .gitignore

# 環境変数で鍵パスを管理
export PRIVATE_KEY_PATH=/secure/path/private_key.pem
```

#### 2. 鍵のローテーション

```bash
# 定期的に鍵を再生成（例: 年次）
./scripts/rotate_keys.sh

# 古い鍵で署名されたトークンは期限切れまで有効
# 新しい鍵で新規トークンを発行
```

#### 3. トークン有効期限

```javascript
// 短命トークン（推奨）
const accessToken = generateAccessToken(payload, {
  expiresIn: '1h'  // 1時間
});

// リフレッシュトークン（長命）
const refreshToken = generateAccessToken(payload, {
  expiresIn: '30d'  // 30日
});
```

## 🧪 テストコード

### ECDSA署名テスト

```javascript
// test/crypto.test.js
const { signResponse, verifySignature } = require('../src/crypto');

describe('ECDSA Signature', () => {
  test('should sign and verify response', () => {
    const response = {
      status: 'success',
      data: { test: 'value' }
    };

    // 署名
    const signed = signResponse(response);
    expect(signed.signature).toBeDefined();

    // 検証
    expect(() => verifySignature(signed)).not.toThrow();
  });

  test('should detect tampered response', () => {
    const response = {
      status: 'success',
      data: { test: 'value' }
    };

    const signed = signResponse(response);

    // データを改ざん
    signed.status = 'tampered';

    // 検証失敗を期待
    expect(() => verifySignature(signed)).toThrow('Invalid signature');
  });
});
```

### JWT検証テスト

```javascript
describe('JWT Operations', () => {
  test('should generate and verify JWT', () => {
    const payload = {
      sub: 'user-123',
      plan: 'premium'
    };

    // トークン生成
    const token = generateAccessToken(payload);
    expect(token).toBeDefined();

    // 検証
    const decoded = verifyAccessToken(token);
    expect(decoded.sub).toBe('user-123');
    expect(decoded.plan).toBe('premium');
  });

  test('should reject expired token', async () => {
    const payload = {
      sub: 'user-123',
      plan: 'premium'
    };

    // 1秒で期限切れ
    const token = jwt.sign(payload, privateKey, {
      algorithm: 'ES256',
      expiresIn: '1s'
    });

    // 2秒待機
    await new Promise(resolve => setTimeout(resolve, 2000));

    // 検証失敗を期待
    expect(() => verifyAccessToken(token)).toThrow('Token has expired');
  });
});
```

## 📊 パフォーマンス

### ベンチマーク結果

| 操作 | 時間 | 説明 |
|-----|------|------|
| ECDSA署名生成 | ~5ms | SHA-256 + ECDSA P-256 |
| ECDSA署名検証 | ~8ms | SHA-256 + ECDSA P-256 |
| JWT生成 | ~5ms | ES256アルゴリズム |
| JWT検証 | ~8ms | ES256アルゴリズム |
| bcryptハッシュ化 | ~100ms | saltRounds=10 |
| bcrypt検証 | ~100ms | saltRounds=10 |
| SHA-256ハッシュ | ~0.5ms | デバイスフィンガープリント |

### 最適化のポイント

```mermaid
graph LR
    A[Optimization] --> B[Caching]
    A --> C[Async Processing]
    A --> D[Rate Limiting]

    B --> E[JWT Verification Cache]
    C --> F[Background Hashing]
    D --> G[Reduce Crypto Operations]

    style A fill:#e1f5ff
```

**実装例:**
```javascript
// JWT検証結果をキャッシュ（5分間）
const jwtCache = new Map();

function verifyAccessTokenCached(token) {
  const cached = jwtCache.get(token);

  if (cached && cached.expires > Date.now()) {
    return cached.decoded;
  }

  const decoded = verifyAccessToken(token);

  jwtCache.set(token, {
    decoded,
    expires: Date.now() + 300000  // 5分
  });

  return decoded;
}
```

## 🔗 関連ドキュメント

- [サーバー概要](./overview.md) - システムアーキテクチャ
- [データベース設計](./database.md) - スキーマ詳細
- [ミドルウェア](./middleware.md) - 認証・レート制限

---

**次のステップ**: [ミドルウェア](./middleware.md)を読んで、認証フローを理解しましょう。
