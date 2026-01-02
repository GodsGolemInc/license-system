# 🔧 ミドルウェア

## 📖 このドキュメントについて

Express.jsミドルウェアの実装、認証フロー、レートリミット、ロギングの詳細を説明します。

## 🎯 ミドルウェアの役割

```mermaid
graph LR
    A[Client Request] --> B[Auth Middleware]
    B --> C[Rate Limit Middleware]
    C --> D[Logging Middleware]
    D --> E[Route Handler]
    E --> F[Response]

    B -->|401| G[Unauthorized]
    C -->|429| H[Too Many Requests]

    style B fill:#e1f5ff
    style C fill:#fff4e1
    style D fill:#ccffcc
    style G fill:#ffcccc
    style H fill:#ffcccc
```

### 主要ミドルウェア

1. **認証ミドルウェア**: JWT検証とライセンス確認
2. **レートリミットミドルウェア**: プラン別リクエスト制限
3. **ロギングミドルウェア**: リクエスト/レスポンスのログ記録
4. **エラーハンドリングミドルウェア**: 統一的なエラー処理

## 🔐 認証ミドルウェア

### 概要

```mermaid
sequenceDiagram
    autonumber
    participant Request
    participant Middleware
    participant JWT
    participant Database

    Request->>Middleware: X-Activation-Key header

    alt ヘッダーなし
        Middleware->>Request: 無料版として処理
    else ヘッダーあり
        Middleware->>JWT: verifyAccessToken()

        alt JWT無効
            JWT-->>Request: 401 Unauthorized
        else JWT有効
            JWT-->>Middleware: decoded payload
            Middleware->>Database: ライセンス確認

            alt ライセンス非アクティブ
                Database-->>Request: 403 Forbidden
            else ライセンスアクティブ
                Database-->>Middleware: license data
                Middleware->>Request: req.licenseInfo設定
            end
        end
    end
```

### 実装

```javascript
// server/src/middleware.js
const { verifyAccessToken } = require('./crypto');
const { getLicenseByActivationKey, updateLicenseValidation } = require('./database');
const { STATUS_CODES, ERROR_MESSAGES } = require('../../shared/constants');

/**
 * ライセンス認証ミドルウェア
 * JWT検証とライセンス状態確認を行う
 */
function licenseValidationMiddleware(req, res, next) {
  // X-Activation-Key ヘッダーからトークン取得
  const activationKey = req.headers['x-activation-key'];

  // ヘッダーがない場合は無料版として扱う
  if (!activationKey) {
    req.licenseInfo = {
      plan_type: 'free',
      premium: false,
      license_id: null,
      user_id: null,
      client_id: req.body.client_id || 'anonymous'
    };
    return next();
  }

  try {
    // ステップ1: JWT検証
    const decoded = verifyAccessToken(activationKey);

    // ステップ2: ライセンスデータベース確認
    const license = getLicenseByActivationKey(activationKey);

    if (!license) {
      return res.status(STATUS_CODES.FORBIDDEN).json({
        error: ERROR_MESSAGES.INVALID_LICENSE,
        code: 'LICENSE_NOT_FOUND'
      });
    }

    // ステップ3: ライセンスアクティブ状態確認
    if (!license.is_active) {
      return res.status(STATUS_CODES.FORBIDDEN).json({
        error: ERROR_MESSAGES.INACTIVE_LICENSE,
        code: 'LICENSE_DEACTIVATED'
      });
    }

    // ステップ4: ライセンス情報をリクエストに設定
    req.licenseInfo = {
      license_id: license.license_id,
      user_id: decoded.sub,
      plan_type: decoded.plan,
      client_id: decoded.client_id,
      premium: decoded.plan !== 'free'
    };

    // ステップ5: 最終検証日時を更新
    updateLicenseValidation(license.license_id);

    next();

  } catch (error) {
    console.error('License validation error:', error);

    // JWT関連エラー
    if (error.message.includes('expired')) {
      return res.status(STATUS_CODES.UNAUTHORIZED).json({
        error: ERROR_MESSAGES.TOKEN_EXPIRED,
        code: 'TOKEN_EXPIRED'
      });
    }

    if (error.message.includes('Invalid')) {
      return res.status(STATUS_CODES.UNAUTHORIZED).json({
        error: ERROR_MESSAGES.INVALID_TOKEN,
        code: 'INVALID_TOKEN'
      });
    }

    // その他のエラー
    return res.status(STATUS_CODES.INTERNAL_SERVER_ERROR).json({
      error: ERROR_MESSAGES.INTERNAL_ERROR,
      code: 'INTERNAL_ERROR'
    });
  }
}

module.exports = { licenseValidationMiddleware };
```

### 使用例

```javascript
// server/src/server.js
const express = require('express');
const { licenseValidationMiddleware } = require('./middleware');

const app = express();

// 認証が必要なエンドポイント
app.get('/api/v1/license/validate',
  licenseValidationMiddleware,  // JWT検証
  (req, res) => {
    // req.licenseInfo が利用可能
    res.json({
      status: 'valid',
      premium: req.licenseInfo.premium,
      plan_type: req.licenseInfo.plan_type
    });
  }
);
```

## ⏱️ レートリミットミドルウェア

### 概要

```mermaid
flowchart TB
    A[Request] --> B{ライセンス情報取得}
    B --> C[プラン別制限取得]

    C --> D{Enterprise?}
    D -->|Yes| E[無制限]
    D -->|No| F[リクエスト数カウント]

    F --> G{制限超過?}
    G -->|Yes| H[429 Too Many Requests]
    G -->|No| I[処理続行]

    I --> J[レート情報ヘッダー追加]
    J --> K[next]

    style H fill:#ffcccc
    style K fill:#ccffcc
```

### 実装

```javascript
const { PLAN_LIMITS } = require('../../shared/constants');
const { countRecentRequests, getRetryAfter, getResetTime } = require('./database');

/**
 * レートリミットミドルウェア
 * プラン別のリクエスト数制限を適用
 */
function rateLimitMiddleware(req, res, next) {
  try {
    // ステップ1: ライセンス情報取得（前のミドルウェアで設定済み）
    const licenseInfo = req.licenseInfo || { plan_type: 'free' };
    const planType = licenseInfo.plan_type;

    // ステップ2: プラン別制限取得
    const limits = PLAN_LIMITS[planType] || PLAN_LIMITS.free;

    // ステップ3: Enterpriseプランは無制限
    if (limits.max_requests_per_hour === null) {
      console.log(`Rate limit: Unlimited for ${planType}`);
      return next();
    }

    // ステップ4: 識別子取得（license_id または client_id）
    const identifier = licenseInfo.license_id ||
                      licenseInfo.client_id ||
                      req.body.client_id ||
                      'unknown';

    // ステップ5: 過去1時間のリクエスト数カウント
    const requestCount = countRecentRequests(identifier, 'hour');

    console.log(`Rate limit: ${requestCount}/${limits.max_requests_per_hour} for ${planType} (${identifier})`);

    // ステップ6: 制限チェック
    if (requestCount >= limits.max_requests_per_hour) {
      const retryAfter = getRetryAfter(identifier);

      return res.status(STATUS_CODES.TOO_MANY_REQUESTS).json({
        error: ERROR_MESSAGES.RATE_LIMIT_EXCEEDED,
        code: 'RATE_LIMIT_EXCEEDED',
        limit: limits.max_requests_per_hour,
        window: '1 hour',
        retry_after: retryAfter,
        upgrade_url: `${req.protocol}://${req.get('host')}/api/v1/license/upgrade`
      });
    }

    // ステップ7: レート制限情報をヘッダーに追加
    res.setHeader('X-RateLimit-Limit', limits.max_requests_per_hour);
    res.setHeader('X-RateLimit-Remaining', limits.max_requests_per_hour - requestCount);
    res.setHeader('X-RateLimit-Reset', getResetTime());

    next();

  } catch (error) {
    console.error('Rate limit middleware error:', error);
    res.status(STATUS_CODES.INTERNAL_SERVER_ERROR).json({
      error: ERROR_MESSAGES.INTERNAL_ERROR,
      code: 'INTERNAL_ERROR'
    });
  }
}

module.exports = { rateLimitMiddleware };
```

### レートリミット関数

```javascript
/**
 * 指定期間内のリクエスト数をカウント
 * @param {string} identifier - license_id または client_id
 * @param {string} window - 'hour' または 'day'
 * @returns {number} リクエスト数
 */
function countRecentRequests(identifier, window = 'hour') {
  const timeWindow = window === 'hour' ? '-1 hours' : '-1 days';

  const result = db.prepare(`
    SELECT COUNT(*) as count
    FROM request_logs
    WHERE (license_id = ? OR client_id = ?)
      AND timestamp >= datetime('now', ?)
  `).get(identifier, identifier, timeWindow);

  return result ? result.count : 0;
}

/**
 * リトライ可能になるまでの秒数を計算
 * @param {string} identifier - license_id または client_id
 * @returns {number} 秒数
 */
function getRetryAfter(identifier) {
  const oldestRequest = db.prepare(`
    SELECT timestamp
    FROM request_logs
    WHERE (license_id = ? OR client_id = ?)
      AND timestamp >= datetime('now', '-1 hours')
    ORDER BY timestamp ASC
    LIMIT 1
  `).get(identifier, identifier);

  if (!oldestRequest) {
    return 0;
  }

  const oldestTime = new Date(oldestRequest.timestamp).getTime();
  const resetTime = oldestTime + (60 * 60 * 1000); // 1時間後
  const now = Date.now();
  const retryAfter = Math.max(0, Math.ceil((resetTime - now) / 1000));

  return retryAfter;
}

/**
 * 制限がリセットされる時刻を取得
 * @returns {number} Unix timestamp
 */
function getResetTime() {
  const now = new Date();
  const resetTime = new Date(now.getTime() + (60 * 60 * 1000)); // 1時間後
  return Math.floor(resetTime.getTime() / 1000);
}
```

## 📝 ロギングミドルウェア

### 実装

```javascript
/**
 * リクエストロギングミドルウェア
 * 全てのAPIリクエストをデータベースに記録
 */
function loggingMiddleware(req, res, next) {
  const startTime = Date.now();

  // レスポンス送信時にログ記録
  res.on('finish', () => {
    const responseTime = Date.now() - startTime;
    const licenseInfo = req.licenseInfo || {};

    logRequest(
      licenseInfo.license_id || null,
      licenseInfo.client_id || req.body.client_id || 'anonymous',
      req.path,
      req.method,
      req.ip,
      req.headers['user-agent'],
      res.statusCode,
      responseTime
    );

    console.log(
      `${req.method} ${req.path} - ${res.statusCode} - ${responseTime}ms - ${licenseInfo.plan_type || 'free'}`
    );
  });

  next();
}

/**
 * リクエストログをデータベースに記録
 */
function logRequest(licenseId, clientId, endpoint, method, ipAddress, userAgent, statusCode, responseTime) {
  try {
    db.prepare(`
      INSERT INTO request_logs (
        license_id, client_id, endpoint, method,
        ip_address, user_agent, status_code, response_time_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    `).run(
      licenseId || null,
      clientId,
      endpoint,
      method,
      ipAddress,
      userAgent,
      statusCode,
      responseTime
    );
  } catch (error) {
    console.error('Failed to log request:', error);
  }
}

module.exports = { loggingMiddleware, logRequest };
```

## ❌ エラーハンドリングミドルウェア

### 実装

```javascript
/**
 * グローバルエラーハンドリングミドルウェア
 * 全ての未処理エラーをキャッチ
 */
function errorHandlerMiddleware(err, req, res, next) {
  console.error('Error occurred:', err);

  // エラースタックトレース（開発環境のみ）
  if (process.env.NODE_ENV === 'development') {
    console.error(err.stack);
  }

  // ステータスコード決定
  const statusCode = err.statusCode || STATUS_CODES.INTERNAL_SERVER_ERROR;

  // エラーレスポンス
  res.status(statusCode).json({
    error: err.message || ERROR_MESSAGES.INTERNAL_ERROR,
    code: err.code || 'INTERNAL_ERROR',
    ...(process.env.NODE_ENV === 'development' && { stack: err.stack })
  });
}

/**
 * 404 Not Foundハンドラー
 */
function notFoundHandler(req, res, next) {
  res.status(STATUS_CODES.NOT_FOUND).json({
    error: 'Endpoint not found',
    code: 'NOT_FOUND',
    path: req.path
  });
}

module.exports = { errorHandlerMiddleware, notFoundHandler };
```

## 🔗 ミドルウェアチェーン

### 完全なミドルウェア構成

```javascript
// server/src/server.js
const express = require('express');
const {
  licenseValidationMiddleware,
  rateLimitMiddleware,
  loggingMiddleware,
  errorHandlerMiddleware,
  notFoundHandler
} = require('./middleware');

const app = express();

// グローバルミドルウェア
app.use(express.json());                    // JSON解析
app.use(express.urlencoded({ extended: true }));  // URLエンコード解析
app.use(loggingMiddleware);                 // ロギング

// CORSヘッダー
app.use((req, res, next) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, DELETE');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, X-Activation-Key');
  next();
});

// APIルート
app.post('/api/v1/license/activate', activateHandler);

app.get('/api/v1/license/validate',
  licenseValidationMiddleware,  // 認証
  validateHandler
);

app.post('/api/v1/service/echo',
  licenseValidationMiddleware,  // 認証
  rateLimitMiddleware,           // レート制限
  echoHandler
);

// エラーハンドリング（最後に配置）
app.use(notFoundHandler);
app.use(errorHandlerMiddleware);
```

### ミドルウェア実行順序

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Express
    participant MW1 as JSON Parser
    participant MW2 as Logging
    participant MW3 as CORS
    participant MW4 as Auth
    participant MW5 as Rate Limit
    participant Handler
    participant Error as Error Handler

    Client->>Express: HTTP Request
    Express->>MW1: express.json()
    MW1->>MW2: loggingMiddleware
    MW2->>MW3: CORS headers
    MW3->>MW4: licenseValidationMiddleware

    alt Auth failed
        MW4->>Error: 401 Error
        Error-->>Client: Error Response
    else Auth success
        MW4->>MW5: rateLimitMiddleware

        alt Rate limit exceeded
            MW5->>Error: 429 Error
            Error-->>Client: Error Response
        else Rate limit OK
            MW5->>Handler: Route Handler
            Handler-->>Client: Success Response
        end
    end
```

## 🧪 ミドルウェアのテスト

### 認証ミドルウェアテスト

```javascript
// test/middleware.test.js
const request = require('supertest');
const app = require('../src/server');
const { generateAccessToken } = require('../src/crypto');

describe('License Validation Middleware', () => {
  test('should allow request with valid token', async () => {
    const token = generateAccessToken({
      sub: 'user-123',
      plan: 'premium_monthly',
      client_id: 'test-001'
    });

    const response = await request(app)
      .get('/api/v1/license/validate')
      .set('X-Activation-Key', token);

    expect(response.status).toBe(200);
    expect(response.body.status).toBe('valid');
  });

  test('should reject request with invalid token', async () => {
    const response = await request(app)
      .get('/api/v1/license/validate')
      .set('X-Activation-Key', 'invalid-token');

    expect(response.status).toBe(401);
    expect(response.body.code).toBe('INVALID_TOKEN');
  });

  test('should allow request without token (free tier)', async () => {
    const response = await request(app)
      .post('/api/v1/service/echo')
      .send({ message: 'test' });

    expect(response.status).toBe(200);
    expect(response.body.plan).toBe('free');
  });
});
```

### レートリミットテスト

```javascript
describe('Rate Limit Middleware', () => {
  test('should enforce rate limit for free tier', async () => {
    const clientId = 'test-client-' + Date.now();

    // 10回リクエスト（制限内）
    for (let i = 0; i < 10; i++) {
      const response = await request(app)
        .post('/api/v1/service/echo')
        .send({ message: 'test', client_id: clientId });

      expect(response.status).toBe(200);
    }

    // 11回目（制限超過）
    const response = await request(app)
      .post('/api/v1/service/echo')
      .send({ message: 'test', client_id: clientId });

    expect(response.status).toBe(429);
    expect(response.body.code).toBe('RATE_LIMIT_EXCEEDED');
    expect(response.body.retry_after).toBeGreaterThan(0);
  });

  test('should not enforce rate limit for enterprise tier', async () => {
    const token = generateAccessToken({
      sub: 'user-123',
      plan: 'enterprise',
      client_id: 'test-001'
    });

    // 100回リクエスト（全て成功すべき）
    for (let i = 0; i < 100; i++) {
      const response = await request(app)
        .post('/api/v1/service/echo')
        .set('X-Activation-Key', token)
        .send({ message: 'test' });

      expect(response.status).toBe(200);
    }
  });
});
```

## 📊 パフォーマンス考慮事項

### ミドルウェアの実行時間

| ミドルウェア | 平均実行時間 | 説明 |
|------------|------------|------|
| JSON Parser | ~1ms | リクエストボディ解析 |
| Logging | ~0.5ms | ログ記録準備 |
| CORS | ~0.1ms | ヘッダー設定 |
| Auth | ~10ms | JWT検証 + DB照会 |
| Rate Limit | ~5ms | DB照会（カウント） |
| **合計** | **~17ms** | ハンドラー実行前 |

### 最適化戦略

```mermaid
graph LR
    A[Optimization] --> B[Database Indexing]
    A --> C[Caching]
    A --> D[Async Operations]

    B --> E[license_id index]
    B --> F[timestamp index]

    C --> G[JWT verification cache]
    C --> H[Rate limit cache]

    D --> I[Background logging]

    style A fill:#e1f5ff
```

**実装例:**
```javascript
// JWT検証結果のキャッシュ
const jwtCache = new LRU({ max: 1000, ttl: 300000 }); // 5分間キャッシュ

function licenseValidationMiddlewareCached(req, res, next) {
  const activationKey = req.headers['x-activation-key'];

  if (!activationKey) {
    req.licenseInfo = { plan_type: 'free', premium: false };
    return next();
  }

  // キャッシュチェック
  const cached = jwtCache.get(activationKey);
  if (cached) {
    req.licenseInfo = cached;
    return next();
  }

  // JWT検証（キャッシュミス時）
  try {
    const decoded = verifyAccessToken(activationKey);
    const license = getLicenseByActivationKey(activationKey);

    const licenseInfo = {
      license_id: license.license_id,
      user_id: decoded.sub,
      plan_type: decoded.plan,
      client_id: decoded.client_id,
      premium: decoded.plan !== 'free'
    };

    // キャッシュに保存
    jwtCache.set(activationKey, licenseInfo);

    req.licenseInfo = licenseInfo;
    next();

  } catch (error) {
    // エラーハンドリング
  }
}
```

## 🔐 セキュリティ考慮事項

### タイミング攻撃対策

```javascript
// 定時間比較を使用
const crypto = require('crypto');

function constantTimeCompare(a, b) {
  return crypto.timingSafeEqual(
    Buffer.from(a),
    Buffer.from(b)
  );
}
```

### レート制限バイパス対策

```javascript
// 複数の識別子でレート制限
function advancedRateLimiting(req) {
  const identifiers = [
    req.licenseInfo?.license_id,
    req.licenseInfo?.client_id,
    req.ip,
    req.headers['user-agent']
  ].filter(Boolean);

  // 全ての識別子で制限チェック
  for (const identifier of identifiers) {
    const count = countRecentRequests(identifier, 'hour');
    if (count >= limit) {
      return false;  // 制限超過
    }
  }

  return true;  // 制限内
}
```

## 🔗 関連ドキュメント

- [サーバー概要](./overview.md) - システムアーキテクチャ
- [暗号化モジュール](./crypto.md) - ECDSA/JWT実装
- [APIエンドポイント](./endpoints.md) - API詳細仕様

---

**次のステップ**: [APIエンドポイント](./endpoints.md)を読んで、各エンドポイントの詳細を理解しましょう。
