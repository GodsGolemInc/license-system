# 🎫 チュートリアル03: JWT認証を理解する

## 📖 この章で学ぶこと

- JWT（JSON Web Token）の基本概念
- ES256アルゴリズム（ECDSA + JWT）
- Stateless認証の利点
- トークンの構造と検証
- 実際のコード例で理解を深める

## 🎯 なぜJWTが必要なのか？

### 従来の認証方式の問題点

```mermaid
sequenceDiagram
    participant Client
    participant Server
    participant Database

    Client->>Server: ログイン（email/password）
    Server->>Database: 認証情報確認
    Database-->>Server: ✅ OK
    Server->>Database: セッションID保存
    Server-->>Client: セッションID（Cookie）

    Note over Client,Server: 以降のリクエスト

    Client->>Server: リクエスト + セッションID
    Server->>Database: セッション確認
    Database-->>Server: セッションデータ
    Server-->>Client: レスポンス

    style Database fill:#ffcccc
```

**問題点:**
1. **サーバー負荷**: リクエストごとにデータベースアクセスが必要
2. **スケーラビリティ**: セッション情報を全サーバーで共有する必要がある
3. **メモリ消費**: 大量のセッション情報をサーバーで管理

### JWTによる解決

```mermaid
sequenceDiagram
    participant Client
    participant Server
    participant Database

    Client->>Server: ログイン（email/password）
    Server->>Database: 認証情報確認（1回のみ）
    Database-->>Server: ✅ OK
    Server->>Server: JWT生成（署名付き）
    Server-->>Client: JWT

    Note over Client,Server: 以降のリクエスト

    Client->>Server: リクエスト + JWT
    Server->>Server: JWT署名検証（DBアクセス不要）
    Server-->>Client: レスポンス

    style Server fill:#ccffcc
```

**メリット:**
1. **Stateless**: サーバーに状態を保存しない
2. **スケーラブル**: どのサーバーでも検証可能
3. **パフォーマンス**: データベースアクセス不要
4. **セキュア**: ECDSA署名で改ざん防止

## 📦 JWTの構造

### 3つの部分から構成

```
eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLWlkIiwicGxhbiI6InByZW1pdW0ifQ.signature
│                                      │                                          │
└─────────── Header ──────────────────┴────────── Payload ────────────────────────┴── Signature
```

```mermaid
graph LR
    A[JWT Token] --> B[Header]
    A --> C[Payload]
    A --> D[Signature]

    B --> E[Algorithm: ES256<br/>Type: JWT]
    C --> F[User ID<br/>Plan Type<br/>Expiration]
    D --> G[ECDSA Signature<br/>改ざん防止]

    style B fill:#e1f5ff
    style C fill:#fff4e1
    style D fill:#ffe1e1
```

### 1. Header（ヘッダー）

**役割**: 署名アルゴリズムとトークンタイプの指定

```json
{
  "alg": "ES256",  // ECDSA P-256 + SHA-256
  "typ": "JWT"     // トークンタイプ
}
```

**Base64エンコード後:**
```
eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9
```

### 2. Payload（ペイロード）

**役割**: 実際のデータ（クレーム）を格納

```json
{
  "sub": "550e8400-e29b-41d4-a716-446655440000",  // Subject（ユーザーID）
  "plan": "premium_monthly",                      // プラン種別
  "client_id": "demo-client-001",                 // クライアントID
  "iat": 1699564800,                              // Issued At（発行日時）
  "exp": 1731100800                               // Expiration（有効期限）
}
```

**Base64エンコード後:**
```
eyJzdWIiOiI1NTBlODQwMC1lMjliLTQxZDQtYTcxNi00NDY2NTU0NDAwMDAiLCJwbGFuIjoicHJlbWl1bV9tb250aGx5IiwiY2xpZW50X2lkIjoiZGVtby1jbGllbnQtMDAxIiwiaWF0IjoxNjk5NTY0ODAwLCJleHAiOjE3MzExMDA4MDB9
```

### 3. Signature（署名）

**役割**: Header + Payload の改ざん防止

```javascript
// 署名の計算方法
signature = ECDSA_P256(
  base64(header) + "." + base64(payload),
  privateKey
)
```

**署名検証:**
```javascript
isValid = ECDSA_Verify(
  base64(header) + "." + base64(payload),
  signature,
  publicKey
)
```

## 🔐 ES256アルゴリズム

### ES256 = ECDSA + SHA-256

```mermaid
graph TB
    A[ES256] --> B[ECDSA P-256]
    A --> C[SHA-256]

    B --> D[楕円曲線暗号]
    B --> E[256ビット鍵]

    C --> F[ハッシュ関数]
    C --> G[256ビット出力]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#f0f0f0
```

**他のアルゴリズムとの比較:**

| アルゴリズム | 説明 | 鍵サイズ | セキュリティ |
|-------------|------|---------|-------------|
| **HS256** | HMAC + SHA-256 | 256ビット | ⚠️ 共有秘密鍵 |
| **RS256** | RSA + SHA-256 | 2048ビット | ✅ 公開鍵暗号 |
| **ES256** | ECDSA + SHA-256 | 256ビット | ✅ 公開鍵暗号（最適） |

**ES256を選ぶ理由:**
1. **セキュリティ**: 公開鍵暗号（秘密鍵が漏れない）
2. **効率**: RSAより小さい鍵サイズ
3. **高速**: 署名・検証が高速
4. **標準**: RFC 7519で推奨

## 🛠️ JWTの生成と検証

### JWT生成（サーバー側）

```javascript
// server/src/crypto.js
const jwt = require('jsonwebtoken');
const fs = require('fs');

// ECDSA P-256 秘密鍵の読み込み
const privateKey = fs.readFileSync('./keys/private_key.pem', 'utf8');

/**
 * JWTトークンを生成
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

// 使用例
const activationToken = generateAccessToken({
  sub: userId,               // ユーザーID
  plan: 'premium_monthly',   // プラン種別
  client_id: 'demo-001'      // クライアントID
});

console.log('JWT Token:', activationToken);
// eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOi...
```

### JWT検証（サーバー側）

```javascript
// server/src/crypto.js
const publicKey = fs.readFileSync('./keys/public_key.pem', 'utf8');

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
    } else {
      throw error;
    }
  }
}

// 使用例
try {
  const decoded = verifyAccessToken(activationToken);
  console.log('Decoded payload:', decoded);
  // {
  //   sub: '550e8400-...',
  //   plan: 'premium_monthly',
  //   client_id: 'demo-001',
  //   iat: 1699564800,
  //   exp: 1731100800,
  //   iss: 'license-server'
  // }

} catch (error) {
  console.error('Token verification failed:', error.message);
}
```

### JWT検証（クライアント側）

```javascript
// client/src/license.js
const publicKey = fs.readFileSync('./keys/public_key.pem', 'utf8');

/**
 * クライアント側でのJWT検証
 * @param {string} token - アクティベーションキー
 * @returns {Object} デコードされたペイロード
 */
function verifyActivationKey(token) {
  try {
    // 公開鍵で検証
    const decoded = jwt.verify(token, publicKey, {
      algorithms: ['ES256']
    });

    // 有効期限の確認
    if (decoded.exp && decoded.exp < Date.now() / 1000) {
      throw new Error('License has expired');
    }

    return decoded;

  } catch (error) {
    throw new Error(`Invalid activation key: ${error.message}`);
  }
}
```

## 🔍 JWTのデコード

### Base64デコードで中身を見る

```javascript
// JWT Token
const token = 'eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLWlkIiwicGxhbiI6InByZW1pdW0ifQ.signature';

// '.' で分割
const [headerB64, payloadB64, signatureB64] = token.split('.');

// Base64デコード
const header = JSON.parse(Buffer.from(headerB64, 'base64').toString());
const payload = JSON.parse(Buffer.from(payloadB64, 'base64').toString());

console.log('Header:', header);
// { alg: 'ES256', typ: 'JWT' }

console.log('Payload:', payload);
// { sub: 'user-id', plan: 'premium' }
```

> **🔒 Security**: JWTの内容は誰でも読めます（Base64は暗号化ではない）。機密情報（パスワードなど）を入れてはいけません。

## 🧪 実験: JWTを試してみよう

### 準備

```bash
cd license-system/server
npm install
```

### 実験用スクリプト

```javascript
// test_jwt.js
const jwt = require('jsonwebtoken');
const fs = require('fs');

// 鍵の読み込み
const privateKey = fs.readFileSync('./keys/private_key.pem', 'utf8');
const publicKey = fs.readFileSync('./keys/public_key.pem', 'utf8');

// ===== 実験1: JWT生成 =====
console.log('=== 実験1: JWT生成 ===');
const payload = {
  sub: 'user-123',
  plan: 'premium_monthly',
  email: 'test@example.com'
};

const token = jwt.sign(payload, privateKey, {
  algorithm: 'ES256',
  expiresIn: '1h'
});

console.log('生成されたJWT:', token);
console.log('長さ:', token.length, 'バイト\n');

// ===== 実験2: JWTデコード（検証なし）=====
console.log('=== 実験2: JWTデコード（検証なし）===');
const decoded = jwt.decode(token, { complete: true });
console.log('Header:', decoded.header);
console.log('Payload:', decoded.payload);
console.log('\n');

// ===== 実験3: JWT検証（正常）=====
console.log('=== 実験3: JWT検証（正常）===');
try {
  const verified = jwt.verify(token, publicKey, { algorithms: ['ES256'] });
  console.log('✅ 検証成功');
  console.log('Payload:', verified);
} catch (error) {
  console.error('❌ 検証失敗:', error.message);
}
console.log('\n');

// ===== 実験4: JWT改ざん検知 =====
console.log('=== 実験4: JWT改ざん検知 ===');
const [header, payload, signature] = token.split('.');

// ペイロードを改ざん
const tamperedPayload = Buffer.from(JSON.stringify({
  sub: 'user-123',
  plan: 'enterprise',  // ← premium_monthly から変更
  email: 'test@example.com'
})).toString('base64');

const tamperedToken = `${header}.${tamperedPayload}.${signature}`;

try {
  jwt.verify(tamperedToken, publicKey, { algorithms: ['ES256'] });
  console.log('✅ 検証成功（予期しない）');
} catch (error) {
  console.error('❌ 検証失敗（期待通り）:', error.message);
}
console.log('\n');

// ===== 実験5: 有効期限切れ =====
console.log('=== 実験5: 有効期限切れ ===');
const expiredToken = jwt.sign(payload, privateKey, {
  algorithm: 'ES256',
  expiresIn: '1s'  // 1秒で期限切れ
});

// 2秒待機
setTimeout(() => {
  try {
    jwt.verify(expiredToken, publicKey, { algorithms: ['ES256'] });
    console.log('✅ 検証成功（予期しない）');
  } catch (error) {
    console.error('❌ 検証失敗（期待通り）:', error.message);
  }
}, 2000);
```

### 実行

```bash
node test_jwt.js
```

**期待される出力:**

```
=== 実験1: JWT生成 ===
生成されたJWT: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
長さ: 234 バイト

=== 実験2: JWTデコード（検証なし）===
Header: { alg: 'ES256', typ: 'JWT' }
Payload: {
  sub: 'user-123',
  plan: 'premium_monthly',
  email: 'test@example.com',
  iat: 1699564800,
  exp: 1699568400
}

=== 実験3: JWT検証（正常）===
✅ 検証成功
Payload: { sub: 'user-123', plan: 'premium_monthly', ... }

=== 実験4: JWT改ざん検知 ===
❌ 検証失敗（期待通り）: invalid signature

=== 実験5: 有効期限切れ ===
❌ 検証失敗（期待通り）: jwt expired
```

## 🔄 ライセンス認証でのJWT利用

### アクティベーションフロー

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Server
    participant Database
    participant JWT Module

    Client->>Server: POST /activate<br/>{email, password, client_id}

    Server->>Database: ユーザー認証
    Database-->>Server: ✅ User found

    Server->>Database: サブスクリプション確認
    Database-->>Server: ✅ Premium active

    Server->>JWT Module: generateAccessToken({<br/>  sub: user_id,<br/>  plan: premium_monthly,<br/>  client_id<br/>})

    JWT Module->>JWT Module: ECDSA P-256 署名

    JWT Module-->>Server: JWT Token

    Server-->>Client: {<br/>  activation_key: JWT,<br/>  status: "activated"<br/>}

    Client->>Client: .license ファイルに保存
```

### 検証フロー

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Server
    participant JWT Module
    participant Database

    Client->>Server: POST /echo<br/>X-Activation-Key: JWT

    Server->>JWT Module: verifyAccessToken(JWT)

    JWT Module->>JWT Module: 署名検証<br/>（公開鍵使用）

    alt 検証成功
        JWT Module-->>Server: decoded payload
        Server->>Database: ライセンスステータス確認
        Database-->>Server: ✅ Active
        Server->>Server: エコー処理
        Server-->>Client: { echo: "...", premium: true }
    else 検証失敗
        JWT Module-->>Server: ❌ Error
        Server-->>Client: 401 Unauthorized
    end
```

## 📊 Stateless認証のメリット

### 従来のセッション認証

```mermaid
graph TB
    A[Client 1] --> S[Server 1]
    B[Client 2] --> S
    C[Client 3] --> S

    S --> D[Session Store<br/>Redis/Memcached]

    S2[Server 2] --> D
    S3[Server 3] --> D

    E[Client 4] --> S2
    F[Client 5] --> S3

    style D fill:#ffcccc
```

**課題:**
- セッションストアが必要（Redis/Memcached）
- 全サーバーでセッション共有が必要
- ストアがSPOF（単一障害点）

### JWT Stateless認証

```mermaid
graph TB
    A[Client 1<br/>JWT保持] --> S1[Server 1]
    B[Client 2<br/>JWT保持] --> S1
    C[Client 3<br/>JWT保持] --> S2[Server 2]
    D[Client 4<br/>JWT保持] --> S3[Server 3]

    S1 --> E[公開鍵で検証]
    S2 --> E
    S3 --> E

    style E fill:#ccffcc
```

**メリット:**
- セッションストア不要
- 水平スケーリングが容易
- サーバー間でデータ共有不要
- パフォーマンス向上（DB不要）

### スケーラビリティ比較

```mermaid
graph LR
    A[100 requests/sec] --> B{認証方式}

    B -->|Session| C[Database: 100 queries/sec]
    B -->|JWT| D[Database: 0 queries/sec]

    C --> E[⚠️ DB負荷大]
    D --> F[✅ DB負荷なし]

    style E fill:#ffcccc
    style F fill:#ccffcc
```

## 🔐 セキュリティ考慮事項

### JWTの保存場所

| 保存場所 | セキュリティ | 利便性 | 推奨 |
|---------|-------------|-------|-----|
| **LocalStorage** | ⚠️ XSS脆弱 | ✅ 簡単 | ❌ |
| **Cookie (HttpOnly)** | ✅ XSS耐性 | ✅ 自動送信 | ✅ |
| **Memory** | ✅ XSS耐性 | ⚠️ 再ログイン | ✅ |
| **File (.license)** | ✅ セキュア | ✅ 永続化 | ✅（CLI） |

**推奨実装（Web）:**
```javascript
// HttpOnly Cookie に保存
res.cookie('access_token', jwt, {
  httpOnly: true,    // JavaScriptからアクセス不可
  secure: true,      // HTTPS限定
  sameSite: 'strict' // CSRF対策
});
```

**推奨実装（CLI/Desktop）:**
```javascript
// ファイルシステムに保存（パーミッション制限）
const licenseFile = '.license';
fs.writeFileSync(licenseFile, JSON.stringify({ activation_key: jwt }), {
  mode: 0o600  // 所有者のみ読み書き可能
});
```

### トークンリフレッシュ戦略

```mermaid
sequenceDiagram
    participant Client
    participant Server

    Client->>Server: ログイン
    Server-->>Client: Access Token (短命: 1h)<br/>Refresh Token (長命: 30d)

    Note over Client: 1時間後...

    Client->>Server: リクエスト + Access Token
    Server-->>Client: ❌ 401 Token Expired

    Client->>Server: Refresh Token
    Server->>Server: Refresh Token検証
    Server-->>Client: 新しいAccess Token

    Client->>Server: リクエスト + 新Access Token
    Server-->>Client: ✅ 200 OK
```

## ✅ チェックポイント

この章を終えて、以下を確認してください：

- [ ] JWTの3つの部分（Header/Payload/Signature）を理解した
- [ ] ES256アルゴリズムの仕組みを説明できる
- [ ] Stateless認証のメリットを理解した
- [ ] JWTの生成・検証コードを読める
- [ ] セキュリティ考慮事項を把握した

## 🎯 次のステップ

JWT認証の仕組みを理解できました！

次の章では、**レートリミット実装**について学びます：
👉 [チュートリアル04: レートリミットを実装する](./04-rate-limiting.md)

---

**質問や問題があれば、[Issue](https://github.com/your-repo/issues)を作成してください。**
