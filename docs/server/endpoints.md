# 📡 APIエンドポイント

## 📖 このドキュメントについて

ライセンス認証システムの全APIエンドポイント、リクエスト/レスポンス形式、エラーハンドリングの詳細を説明します。

## 🎯 API概要

### ベースURL

```
http://localhost:3000/api/v1
```

### 認証方式

```http
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
```

### レスポンス形式

全てのレスポンスはJSON形式で、ECDSA署名が含まれます。

```json
{
  "data": { ... },
  "signature": "MEUCIQDz7..."
}
```

## 📋 エンドポイント一覧

```mermaid
graph TB
    A[API v1] --> B[License Endpoints]
    A --> C[Service Endpoints]

    B --> D[POST /license/activate]
    B --> E[GET /license/validate]
    B --> F[GET /license/status]
    B --> G[POST /license/deactivate]

    C --> H[POST /service/echo]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ccffcc
```

## 1️⃣ POST /api/v1/license/activate

ライセンスをアクティベート（有効化）します。

### リクエスト

**エンドポイント:**
```
POST /api/v1/license/activate
```

**Headers:**
```http
Content-Type: application/json
```

**Body:**
```json
{
  "email": "premium@example.com",
  "password": "password123",
  "client_id": "demo-client-001"
}
```

**フィールド:**
| フィールド | 型 | 必須 | 説明 |
|-----------|------|------|------|
| email | string | ✅ | ユーザーのメールアドレス |
| password | string | ✅ | パスワード |
| client_id | string | ✅ | クライアント識別子 |

### レスポンス

**成功（201 Created）:**
```json
{
  "status": "activated",
  "license_id": "550e8400-e29b-41d4-a716-446655440000",
  "activation_key": "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...",
  "plan_type": "premium_monthly",
  "expires_at": "2025-12-31T23:59:59.000Z",
  "message": "License activated successfully",
  "signature": "MEUCIQDz7M..."
}
```

**エラー（400 Bad Request）:**
```json
{
  "error": "Missing required fields: email",
  "code": "VALIDATION_ERROR"
}
```

**エラー（401 Unauthorized）:**
```json
{
  "error": "Invalid credentials",
  "code": "INVALID_CREDENTIALS"
}
```

**エラー（403 Forbidden）:**
```json
{
  "error": "No active subscription found",
  "code": "NO_ACTIVE_SUBSCRIPTION"
}
```

### 実装

```javascript
app.post('/api/v1/license/activate', async (req, res) => {
  try {
    const { email, password, client_id } = req.body;

    // 1. バリデーション
    if (!email || !password || !client_id) {
      return res.status(400).json({
        error: 'Missing required fields',
        code: 'VALIDATION_ERROR'
      });
    }

    // 2. ユーザー認証
    const user = authenticateUser(email, password);
    if (!user) {
      return res.status(401).json({
        error: 'Invalid credentials',
        code: 'INVALID_CREDENTIALS'
      });
    }

    // 3. サブスクリプション確認
    const subscription = getActiveSubscription(user.user_id);
    if (!subscription) {
      return res.status(403).json({
        error: 'No active subscription found',
        code: 'NO_ACTIVE_SUBSCRIPTION'
      });
    }

    // 4. デバイスフィンガープリント生成
    const deviceFingerprint = crypto.createHash('sha256')
      .update(`${req.headers['user-agent']}|${req.ip}`)
      .digest('hex');

    // 5. JWT生成
    const activationKey = generateAccessToken({
      sub: user.user_id,
      plan: subscription.plan_type,
      client_id: client_id
    });

    // 6. ライセンス保存
    const licenseId = createLicense(
      subscription.subscription_id,
      client_id,
      activationKey,
      deviceFingerprint
    );

    // 7. レスポンス構築
    const response = {
      status: 'activated',
      license_id: licenseId,
      activation_key: activationKey,
      plan_type: subscription.plan_type,
      expires_at: subscription.end_date,
      message: 'License activated successfully'
    };

    // 8. ECDSA署名
    const signedResponse = signResponse(response);

    // 9. レスポンス返却
    res.status(201).json(signedResponse);

  } catch (error) {
    console.error('Activation error:', error);
    res.status(500).json({
      error: 'Internal server error',
      code: 'INTERNAL_ERROR'
    });
  }
});
```

## 2️⃣ GET /api/v1/license/validate

ライセンスの有効性を検証します。

### リクエスト

**エンドポイント:**
```
GET /api/v1/license/validate
```

**Headers:**
```http
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9... (optional)
```

### レスポンス

**成功（200 OK）- Premium:**
```json
{
  "status": "valid",
  "premium": true,
  "plan_type": "premium_monthly",
  "user_id": "550e8400-e29b-41d4-a716-446655440000",
  "subscription": {
    "plan": "premium_monthly",
    "expires_at": "2025-12-31T23:59:59.000Z"
  },
  "limits": {
    "max_requests_per_hour": 1000,
    "max_requests_per_day": 10000,
    "max_message_length": 10000
  },
  "features": {
    "echo": true,
    "advancedEcho": true,
    "bulkOperation": true,
    "priority": true
  },
  "timestamp": 1699564800,
  "signature": "MEUCIQDz7..."
}
```

**成功（200 OK）- Free:**
```json
{
  "status": "valid",
  "premium": false,
  "plan_type": "free",
  "limits": {
    "max_requests_per_hour": 10,
    "max_requests_per_day": 50,
    "max_message_length": 100
  },
  "features": {
    "echo": true,
    "advancedEcho": false,
    "bulkOperation": false,
    "priority": false
  },
  "upgrade_url": "http://localhost:3000/api/v1/license/upgrade",
  "timestamp": 1699564800,
  "signature": "MEUCIQDz7..."
}
```

### 実装

```javascript
app.get('/api/v1/license/validate',
  licenseValidationMiddleware,
  (req, res) => {
    const licenseInfo = req.licenseInfo;
    const planType = licenseInfo.plan_type;
    const limits = PLAN_LIMITS[planType] || PLAN_LIMITS.free;

    const response = {
      status: 'valid',
      premium: licenseInfo.premium,
      plan_type: planType,
      ...(licenseInfo.user_id && { user_id: licenseInfo.user_id }),
      limits: {
        max_requests_per_hour: limits.max_requests_per_hour,
        max_requests_per_day: limits.max_requests_per_day,
        max_message_length: limits.max_message_length
      },
      features: limits.features,
      ...(!licenseInfo.premium && {
        upgrade_url: `${req.protocol}://${req.get('host')}/api/v1/license/upgrade`
      }),
      timestamp: Math.floor(Date.now() / 1000)
    };

    const signedResponse = signResponse(response);
    res.status(200).json(signedResponse);
  }
);
```

## 3️⃣ GET /api/v1/license/status

ライセンスの詳細情報を取得します。

### リクエスト

**エンドポイント:**
```
GET /api/v1/license/status
```

**Headers:**
```http
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9... (required)
```

### レスポンス

**成功（200 OK）:**
```json
{
  "status": "activated",
  "license_id": "550e8400-e29b-41d4-a716-446655440000",
  "plan_type": "premium_monthly",
  "activated_at": "2025-01-13T18:00:00.000Z",
  "last_validated": "2025-01-13T20:00:00.000Z",
  "validation_count": 42,
  "expires_at": "2025-12-31T23:59:59.000Z",
  "signature": "MEUCIQDz7..."
}
```

**エラー（401 Unauthorized）:**
```json
{
  "error": "No activation key provided",
  "code": "NO_ACTIVATION_KEY"
}
```

### 実装

```javascript
app.get('/api/v1/license/status',
  licenseValidationMiddleware,
  (req, res) => {
    const licenseInfo = req.licenseInfo;

    if (!licenseInfo.license_id) {
      return res.status(401).json({
        error: 'No activation key provided',
        code: 'NO_ACTIVATION_KEY'
      });
    }

    const license = getLicenseById(licenseInfo.license_id);
    const subscription = getSubscriptionById(license.subscription_id);

    const response = {
      status: license.is_active ? 'activated' : 'deactivated',
      license_id: license.license_id,
      plan_type: subscription.plan_type,
      activated_at: license.activated_at,
      last_validated: license.last_validated,
      validation_count: license.validation_count,
      expires_at: subscription.end_date
    };

    const signedResponse = signResponse(response);
    res.status(200).json(signedResponse);
  }
);
```

## 4️⃣ POST /api/v1/license/deactivate

ライセンスを無効化します。

### リクエスト

**エンドポイント:**
```
POST /api/v1/license/deactivate
```

**Headers:**
```http
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
Content-Type: application/json
```

**Body:**
```json
{
  "reason": "User requested deactivation"
}
```

### レスポンス

**成功（200 OK）:**
```json
{
  "status": "deactivated",
  "license_id": "550e8400-e29b-41d4-a716-446655440000",
  "message": "License deactivated successfully",
  "signature": "MEUCIQDz7..."
}
```

### 実装

```javascript
app.post('/api/v1/license/deactivate',
  licenseValidationMiddleware,
  (req, res) => {
    const licenseInfo = req.licenseInfo;

    if (!licenseInfo.license_id) {
      return res.status(401).json({
        error: 'No activation key provided',
        code: 'NO_ACTIVATION_KEY'
      });
    }

    // ライセンス無効化
    deactivateLicense(licenseInfo.license_id);

    const response = {
      status: 'deactivated',
      license_id: licenseInfo.license_id,
      message: 'License deactivated successfully'
    };

    const signedResponse = signResponse(response);
    res.status(200).json(signedResponse);
  }
);
```

## 5️⃣ POST /api/v1/service/echo

エコーサービス（デモアプリケーション）を使用します。

### リクエスト

**エンドポイント:**
```
POST /api/v1/service/echo
```

**Headers:**
```http
Content-Type: application/json
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9... (optional)
```

**Body:**
```json
{
  "message": "Hello, World!"
}
```

### レスポンス

**成功（200 OK）- Premium:**
```json
{
  "original": "Hello, World!",
  "echo": "[PREMIUM] HELLO, WORLD!",
  "length": 13,
  "plan": "premium_monthly",
  "timestamp": "2025-01-13T18:00:00.000Z",
  "premium_features_used": true
}
```

**成功（200 OK）- Free:**
```json
{
  "original": "Hello, World!",
  "echo": "Hello, World!",
  "length": 13,
  "plan": "free",
  "timestamp": "2025-01-13T18:00:00.000Z",
  "premium_features_used": false
}
```

**エラー（400 Bad Request）:**
```json
{
  "error": "Message too long. Max length: 100 chars",
  "code": "MESSAGE_TOO_LONG",
  "current_length": 150,
  "max_length": 100,
  "upgrade_url": "http://localhost:3000/api/v1/license/upgrade"
}
```

**エラー（429 Too Many Requests）:**
```json
{
  "error": "Rate limit exceeded. Please try again later or upgrade your plan.",
  "code": "RATE_LIMIT_EXCEEDED",
  "limit": 10,
  "window": "1 hour",
  "retry_after": 3540,
  "upgrade_url": "http://localhost:3000/api/v1/license/upgrade"
}
```

**Response Headers:**
```http
X-RateLimit-Limit: 1000
X-RateLimit-Remaining: 875
X-RateLimit-Reset: 1699568400
```

### 実装

```javascript
app.post('/api/v1/service/echo',
  licenseValidationMiddleware,
  rateLimitMiddleware,
  async (req, res) => {
    try {
      const { message } = req.body;
      const licenseInfo = req.licenseInfo;

      if (!message) {
        return res.status(400).json({
          error: 'Message is required',
          code: 'VALIDATION_ERROR'
        });
      }

      // メッセージ長制限チェック
      const limits = PLAN_LIMITS[licenseInfo.plan_type] || PLAN_LIMITS.free;
      if (message.length > limits.max_message_length) {
        return res.status(400).json({
          error: `Message too long. Max length: ${limits.max_message_length} chars`,
          code: 'MESSAGE_TOO_LONG',
          current_length: message.length,
          max_length: limits.max_message_length,
          upgrade_url: `${req.protocol}://${req.get('host')}/api/v1/license/upgrade`
        });
      }

      // エコー処理（プレミアム機能適用）
      let echoMessage = message;
      let premiumFeaturesUsed = false;

      if (limits.features.advancedEcho) {
        echoMessage = `[PREMIUM] ${message.toUpperCase()}`;
        premiumFeaturesUsed = true;
      }

      // レスポンス構築
      const response = {
        original: message,
        echo: echoMessage,
        length: message.length,
        plan: licenseInfo.plan_type,
        timestamp: new Date().toISOString(),
        premium_features_used: premiumFeaturesUsed
      };

      // リクエストログ記録
      logRequest(
        licenseInfo.license_id,
        licenseInfo.client_id || 'anonymous',
        '/api/v1/service/echo',
        'POST',
        req.ip,
        req.headers['user-agent'],
        200,
        0
      );

      // 署名付きレスポンス
      const signedResponse = signResponse(response);
      res.status(200).json(signedResponse);

    } catch (error) {
      console.error('Echo service error:', error);
      res.status(500).json({
        error: 'Internal server error',
        code: 'INTERNAL_ERROR'
      });
    }
  }
);
```

## 🔍 共通レスポンスヘッダー

### レート制限ヘッダー

```http
X-RateLimit-Limit: 1000              # 制限値
X-RateLimit-Remaining: 875           # 残り回数
X-RateLimit-Reset: 1699568400        # リセット時刻（Unix timestamp）
```

### CORSヘッダー

```http
Access-Control-Allow-Origin: *
Access-Control-Allow-Methods: GET, POST, DELETE
Access-Control-Allow-Headers: Content-Type, X-Activation-Key
```

### セキュリティヘッダー

```http
X-Content-Type-Options: nosniff
X-Frame-Options: DENY
X-XSS-Protection: 1; mode=block
```

## ❌ エラーレスポンス

### エラー形式

```json
{
  "error": "エラーメッセージ",
  "code": "ERROR_CODE",
  "details": {
    "field": "追加情報"
  }
}
```

### エラーコード一覧

| コード | HTTPステータス | 説明 |
|--------|--------------|------|
| VALIDATION_ERROR | 400 | 入力バリデーションエラー |
| MESSAGE_TOO_LONG | 400 | メッセージ長超過 |
| INVALID_CREDENTIALS | 401 | 認証情報が無効 |
| INVALID_TOKEN | 401 | JWTトークンが無効 |
| TOKEN_EXPIRED | 401 | JWTトークンが期限切れ |
| NO_ACTIVATION_KEY | 401 | アクティベーションキーなし |
| NO_ACTIVE_SUBSCRIPTION | 403 | 有効なサブスクリプションなし |
| LICENSE_NOT_FOUND | 403 | ライセンスが見つからない |
| LICENSE_DEACTIVATED | 403 | ライセンスが無効化されている |
| NOT_FOUND | 404 | エンドポイントが存在しない |
| RATE_LIMIT_EXCEEDED | 429 | レート制限超過 |
| INTERNAL_ERROR | 500 | 内部サーバーエラー |

## 📊 APIテスト

### curlコマンド例

#### ライセンスアクティベーション

```bash
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "password123",
    "client_id": "demo-client-001"
  }'
```

#### ライセンス検証

```bash
curl -X GET http://localhost:3000/api/v1/license/validate \
  -H "X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9..."
```

#### エコーサービス

```bash
curl -X POST http://localhost:3000/api/v1/service/echo \
  -H "Content-Type: application/json" \
  -H "X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9..." \
  -d '{"message": "Hello, World!"}'
```

### Postmanコレクション

```json
{
  "info": {
    "name": "License System API",
    "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json"
  },
  "item": [
    {
      "name": "Activate License",
      "request": {
        "method": "POST",
        "header": [{"key": "Content-Type", "value": "application/json"}],
        "body": {
          "mode": "raw",
          "raw": "{\n  \"email\": \"premium@example.com\",\n  \"password\": \"password123\",\n  \"client_id\": \"demo-client-001\"\n}"
        },
        "url": {"raw": "http://localhost:3000/api/v1/license/activate"}
      }
    }
  ]
}
```

## 📈 パフォーマンス

### レスポンスタイム目標

| エンドポイント | 目標 | 実測値 |
|-------------|------|--------|
| /activate | < 200ms | ~150ms |
| /validate | < 100ms | ~60ms |
| /status | < 100ms | ~70ms |
| /echo | < 50ms | ~35ms |

### スループット

| プラン | 同時接続数 | リクエスト/秒 |
|--------|----------|-------------|
| Free | 10 | ~50 |
| Premium | 100 | ~500 |
| Enterprise | 1000 | ~5000 |

## 🔗 関連ドキュメント

- [サーバー概要](./overview.md) - システムアーキテクチャ
- [ミドルウェア](./middleware.md) - 認証・レート制限
- [API仕様](../api/endpoints.md) - より詳細なAPI仕様

---

**次のステップ**: [クライアント概要](../client/overview.md)を読んで、クライアント実装を理解しましょう。
