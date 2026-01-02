# 📡 API エンドポイント完全リファレンス

## 📖 このドキュメントについて

ライセンスシステムの全APIエンドポイントの詳細仕様、リクエスト/レスポンス形式、認証要件、エラーコードを網羅的に解説します。

## 🌐 ベースURL

```
http://localhost:3000/api/v1
```

**本番環境**: `https://api.yourdomain.com/api/v1`

## 🔐 認証方式

### 認証タイプ

```mermaid
graph TB
    A[API エンドポイント] --> B{認証要件}
    B -->|不要| C[公開エンドポイント]
    B -->|任意| D[プレミアム機能]
    B -->|必須| E[保護エンドポイント]

    C --> F[/health, /plans]
    D --> G[/service/echo]
    E --> H[/license/validate, /license/deactivate]

    style C fill:#ccffcc
    style D fill:#fff4cc
    style E fill:#ffcccc
```

### 認証ヘッダー

```http
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
```

**JWT構造 (ES256アルゴリズム)**:
```json
{
  "header": {
    "alg": "ES256",
    "typ": "JWT"
  },
  "payload": {
    "license_id": "550e8400-e29b-41d4-a716-446655440000",
    "client_id": "demo-client-001",
    "plan": "premium_monthly",
    "iat": 1736784000,
    "exp": 1768320000,
    "iss": "license-server"
  }
}
```

## 📋 エンドポイント一覧

### システム関連

| エンドポイント | メソッド | 認証 | 説明 |
|--------------|---------|------|------|
| `/health` | GET | 不要 | ヘルスチェック |
| `/plans` | GET | 不要 | プラン情報取得 |

### ライセンス管理

| エンドポイント | メソッド | 認証 | 説明 |
|--------------|---------|------|------|
| `/license/activate` | POST | 不要 | ライセンス有効化 |
| `/license/validate` | GET | 必須 | ライセンス検証 |
| `/license/status` | GET | 必須 | ライセンス状態確認 |
| `/license/deactivate` | DELETE | 必須 | ライセンス無効化 |

### サービス利用

| エンドポイント | メソッド | 認証 | 説明 |
|--------------|---------|------|------|
| `/service/echo` | POST | 任意 | エコーサービス |

---

## 🔧 エンドポイント詳細

### 1. ヘルスチェック

#### GET /health

サーバーの稼働状況を確認します。

**リクエスト:**
```http
GET /api/v1/health HTTP/1.1
Host: localhost:3000
```

**レスポンス (200 OK):**
```json
{
  "status": "healthy",
  "timestamp": "2025-01-13T18:00:00.000Z",
  "version": "1.0.0",
  "signature": "MEUCIQDz7..."
}
```

**フィールド説明:**
- `status`: "healthy" | "degraded" | "unhealthy"
- `timestamp`: サーバー時刻 (ISO 8601形式)
- `version`: APIバージョン
- `signature`: ECDSA署名 (改ざん検知用)

**エラーレスポンス:**

なし（常に200を返す）

---

### 2. プラン情報取得

#### GET /plans

利用可能なライセンスプランの情報を取得します。

**リクエスト:**
```http
GET /api/v1/plans HTTP/1.1
Host: localhost:3000
```

**レスポンス (200 OK):**
```json
{
  "status": "success",
  "plans": [
    {
      "plan_type": "free",
      "price": 0,
      "billing_cycle": "forever",
      "max_requests_per_hour": 10,
      "max_message_length": 100,
      "features": {
        "echo": true,
        "advancedEcho": false
      }
    },
    {
      "plan_type": "premium_monthly",
      "price": 9.99,
      "billing_cycle": "monthly",
      "max_requests_per_hour": 1000,
      "max_message_length": 10000,
      "features": {
        "echo": true,
        "advancedEcho": true,
        "bulkOperation": true,
        "priority": true
      }
    },
    {
      "plan_type": "premium_yearly",
      "price": 99.99,
      "billing_cycle": "yearly",
      "max_requests_per_hour": 1000,
      "max_message_length": 10000,
      "features": {
        "echo": true,
        "advancedEcho": true,
        "bulkOperation": true,
        "priority": true
      }
    },
    {
      "plan_type": "enterprise",
      "price": 499.99,
      "billing_cycle": "yearly",
      "max_requests_per_hour": -1,
      "max_message_length": -1,
      "features": {
        "echo": true,
        "advancedEcho": true,
        "bulkOperation": true,
        "priority": true,
        "customIntegration": true,
        "dedicatedSupport": true
      }
    }
  ],
  "signature": "MEUCIQCx3..."
}
```

**フィールド説明:**
- `plan_type`: プラン識別子
- `price`: 価格 (USD)
- `billing_cycle`: 請求サイクル
- `max_requests_per_hour`: 時間あたり最大リクエスト数 (-1は無制限)
- `max_message_length`: 最大メッセージ長 (-1は無制限)
- `features`: 利用可能機能のマップ

---

### 3. ライセンス有効化

#### POST /license/activate

ユーザー認証情報を使用してライセンスを有効化し、Activation Keyを発行します。

**リクエスト:**
```http
POST /api/v1/license/activate HTTP/1.1
Host: localhost:3000
Content-Type: application/json

{
  "email": "premium@example.com",
  "password": "premium123",
  "client_id": "demo-client-001",
  "device_fingerprint": "abc123def456"
}
```

**リクエストボディ:**
```typescript
interface ActivateRequest {
  email: string;           // ユーザーメールアドレス
  password: string;        // パスワード
  client_id: string;       // クライアント識別子
  device_fingerprint: string; // デバイスフィンガープリント (SHA-256)
}
```

**レスポンス (200 OK):**
```json
{
  "status": "activated",
  "message": "License activated successfully",
  "activation_key": "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJsaWNlbnNlX2lkIjoiNTUwZTg0MDAtZTI5Yi00MWQ0LWE3MTYtNDQ2NjU1NDQwMDAwIiwiY2xpZW50X2lkIjoiZGVtby1jbGllbnQtMDAxIiwicGxhbiI6InByZW1pdW1fbW9udGhseSIsImlhdCI6MTczNjc4NDAwMCwiZXhwIjoxNzY4MzIwMDAwLCJpc3MiOiJsaWNlbnNlLXNlcnZlciJ9.MEUCIQDz7y9...",
  "license_data": {
    "license_id": "550e8400-e29b-41d4-a716-446655440000",
    "user_email": "premium@example.com",
    "plan_type": "premium_monthly",
    "status": "activated",
    "activated_at": "2025-01-13T18:00:00.000Z",
    "expires_at": "2025-12-31T23:59:59.000Z",
    "max_requests_per_hour": 1000,
    "features": {
      "echo": true,
      "advancedEcho": true,
      "bulkOperation": true,
      "priority": true
    }
  },
  "signature": "MEUCIQDz7y9..."
}
```

**シーケンス図:**
```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Server
    participant Database
    participant Crypto

    Client->>Server: POST /activate<br/>{email, password, client_id}
    Server->>Database: ユーザー認証<br/>bcrypt.compare()
    Database-->>Server: ✅ 認証成功

    Server->>Database: サブスクリプション取得
    Database-->>Server: plan_type, expires_at

    Server->>Crypto: JWT生成<br/>jwt.sign(payload, privateKey, ES256)
    Crypto-->>Server: activation_key (JWT)

    Server->>Database: ライセンス作成<br/>INSERT INTO licenses
    Database-->>Server: license_id

    Server->>Crypto: レスポンス署名<br/>ECDSA.sign(response, privateKey)
    Crypto-->>Server: signature

    Server-->>Client: 200 OK<br/>{activation_key, license_data, signature}
```

**エラーレスポンス:**

**401 Unauthorized** - 認証失敗
```json
{
  "status": "error",
  "error": "Authentication failed",
  "message": "Invalid email or password",
  "signature": "MEUCI..."
}
```

**404 Not Found** - ユーザー未登録
```json
{
  "status": "error",
  "error": "User not found",
  "message": "No account exists with this email address",
  "signature": "MEUCI..."
}
```

**409 Conflict** - 既に有効化済み
```json
{
  "status": "error",
  "error": "License already active",
  "message": "This client already has an active license",
  "signature": "MEUCI..."
}
```

---

### 4. ライセンス検証

#### GET /license/validate

Activation Keyの有効性を検証します。

**リクエスト:**
```http
GET /api/v1/license/validate HTTP/1.1
Host: localhost:3000
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
```

**レスポンス (200 OK):**
```json
{
  "status": "valid",
  "license_data": {
    "license_id": "550e8400-e29b-41d4-a716-446655440000",
    "user_email": "premium@example.com",
    "plan_type": "premium_monthly",
    "status": "activated",
    "activated_at": "2025-01-13T18:00:00.000Z",
    "expires_at": "2025-12-31T23:59:59.000Z",
    "max_requests_per_hour": 1000,
    "features": {
      "echo": true,
      "advancedEcho": true,
      "bulkOperation": true,
      "priority": true
    }
  },
  "signature": "MEUCIQCx3..."
}
```

**エラーレスポンス:**

**401 Unauthorized** - 無効なActivation Key
```json
{
  "status": "error",
  "error": "Invalid activation key",
  "message": "The provided activation key is invalid or expired",
  "signature": "MEUCI..."
}
```

**403 Forbidden** - ライセンス期限切れ
```json
{
  "status": "error",
  "error": "License expired",
  "message": "Your license has expired. Please renew your subscription.",
  "expires_at": "2024-12-31T23:59:59.000Z",
  "signature": "MEUCI..."
}
```

---

### 5. ライセンス状態確認

#### GET /license/status

現在のライセンスの詳細状態を確認します（使用状況含む）。

**リクエスト:**
```http
GET /api/v1/license/status HTTP/1.1
Host: localhost:3000
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
```

**レスポンス (200 OK):**
```json
{
  "status": "success",
  "license_data": {
    "license_id": "550e8400-e29b-41d4-a716-446655440000",
    "user_email": "premium@example.com",
    "plan_type": "premium_monthly",
    "status": "activated",
    "activated_at": "2025-01-13T18:00:00.000Z",
    "expires_at": "2025-12-31T23:59:59.000Z",
    "max_requests_per_hour": 1000
  },
  "usage": {
    "requests_this_hour": 125,
    "remaining_requests": 875,
    "last_request_at": "2025-01-13T18:45:00.000Z"
  },
  "signature": "MEUCIQDx9..."
}
```

**フィールド説明:**
- `usage.requests_this_hour`: 現在の1時間内のリクエスト数
- `usage.remaining_requests`: 残りリクエスト数
- `usage.last_request_at`: 最後のリクエスト時刻

---

### 6. ライセンス無効化

#### DELETE /license/deactivate

ライセンスを無効化します（デバイス解除）。

**リクエスト:**
```http
DELETE /api/v1/license/deactivate HTTP/1.1
Host: localhost:3000
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
```

**レスポンス (200 OK):**
```json
{
  "status": "deactivated",
  "message": "License deactivated successfully",
  "license_id": "550e8400-e29b-41d4-a716-446655440000",
  "deactivated_at": "2025-01-13T19:00:00.000Z",
  "signature": "MEUCIQCy4..."
}
```

**エラーレスポンス:**

**401 Unauthorized** - 無効なActivation Key
```json
{
  "status": "error",
  "error": "Invalid activation key",
  "message": "Cannot deactivate: activation key is invalid",
  "signature": "MEUCI..."
}
```

**404 Not Found** - ライセンスが存在しない
```json
{
  "status": "error",
  "error": "License not found",
  "message": "No active license found for this activation key",
  "signature": "MEUCI..."
}
```

---

### 7. エコーサービス

#### POST /service/echo

メッセージをエコーバックするデモサービス。プレミアム機能のテスト用。

**リクエスト (Freeプラン):**
```http
POST /api/v1/service/echo HTTP/1.1
Host: localhost:3000
Content-Type: application/json

{
  "message": "Hello, World!"
}
```

**レスポンス (200 OK) - Freeプラン:**
```json
{
  "status": "success",
  "echo": "HELLO, WORLD!",
  "plan_type": "free",
  "premium": false,
  "signature": "MEUCIQDa5..."
}
```

**リクエスト (Premiumプラン):**
```http
POST /api/v1/service/echo HTTP/1.1
Host: localhost:3000
X-Activation-Key: eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...
Content-Type: application/json

{
  "message": "Hello, Premium!"
}
```

**レスポンス (200 OK) - Premiumプラン:**
```json
{
  "status": "success",
  "echo": "[PREMIUM] HELLO, PREMIUM!",
  "plan_type": "premium_monthly",
  "premium": true,
  "signature": "MEUCIQDb6..."
}
```

**プラン別の動作:**

```mermaid
graph TB
    A[Echo Request] --> B{Authentication Header?}
    B -->|なし| C[Free Plan]
    B -->|あり| D[Premium Plan]

    C --> E[大文字変換のみ]
    D --> F[大文字変換 + [PREMIUM] プレフィックス]

    E --> G[Rate Limit: 10/hour]
    F --> H[Rate Limit: 1000/hour]

    style C fill:#ffcccc
    style D fill:#ccffcc
```

**エラーレスポンス:**

**429 Too Many Requests** - レート制限超過
```json
{
  "status": "error",
  "error": "Rate limit exceeded",
  "message": "You have exceeded the rate limit for your plan",
  "limit": 10,
  "retry_after": 3452,
  "signature": "MEUCI..."
}
```

**400 Bad Request** - メッセージ長超過
```json
{
  "status": "error",
  "error": "Message too long",
  "message": "Message exceeds maximum length of 100 characters",
  "max_length": 100,
  "signature": "MEUCI..."
}
```

---

## 🔄 リクエストフロー図

### 完全なライセンス認証フロー

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant Client
    participant Server
    participant Database
    participant Crypto

    User->>Client: ライセンス有効化開始
    Client->>Server: POST /activate<br/>{email, password}

    Server->>Database: ユーザー認証
    alt 認証失敗
        Database-->>Server: ❌ Invalid credentials
        Server-->>Client: 401 Unauthorized
        Client-->>User: ❌ Authentication failed
    else 認証成功
        Database-->>Server: ✅ User found

        Server->>Database: サブスクリプション取得
        Database-->>Server: plan_type, expires_at

        Server->>Crypto: JWT生成 (ES256)
        Crypto-->>Server: activation_key

        Server->>Database: ライセンス作成
        Database-->>Server: license_id

        Server->>Crypto: ECDSA署名
        Crypto-->>Server: signature

        Server-->>Client: 200 OK<br/>{activation_key, license_data, signature}

        Client->>Client: 署名検証<br/>verifyServerSignature()

        alt 署名無効
            Client-->>User: ❌ Response tampered!
        else 署名有効
            Client->>Client: .license ファイル保存
            Client-->>User: ✅ Activated!
        end
    end
```

### サービス利用フロー

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant Client
    participant Server
    participant RateLimit
    participant Service

    User->>Client: サービス利用開始
    Client->>Client: .license ファイル読み込み
    Client->>Server: POST /echo<br/>X-Activation-Key: JWT

    Server->>Server: JWT検証<br/>jwt.verify()

    alt JWT無効
        Server-->>Client: 401 Unauthorized
        Client-->>User: ❌ Invalid license
    else JWT有効
        Server->>RateLimit: レート制限チェック

        alt 制限超過
            RateLimit-->>Server: ❌ Limit exceeded
            Server-->>Client: 429 Too Many Requests
            Client-->>User: ❌ Rate limit exceeded
        else 制限内
            RateLimit-->>Server: ✅ OK

            Server->>Service: エコー処理
            Service-->>Server: 結果

            Server->>Server: ECDSA署名
            Server-->>Client: 200 OK<br/>{echo, signature}

            Client->>Client: 署名検証

            alt 署名無効
                Client-->>User: ❌ Response tampered!
            else 署名有効
                Client-->>User: ✅ Echo: [PREMIUM] HELLO!
            end
        end
    end
```

---

## 🔒 セキュリティ

### 署名検証フロー

全てのレスポンスにはECDSA P-256署名が付与されます。

```mermaid
graph TB
    A[Server Response] --> B[Response Data]
    A --> C[ECDSA Signature]

    B --> D[JSON.stringify]
    D --> E[SHA-256 Hash]

    C --> F[Base64 Decode]

    E --> G[Verify with Public Key]
    F --> G

    G --> H{Signature Valid?}
    H -->|Yes| I[✅ Accept Response]
    H -->|No| J[❌ Reject Response]

    style I fill:#ccffcc
    style J fill:#ffcccc
```

**クライアント側検証コード:**
```javascript
function verifyServerSignature(response) {
  const { signature, ...dataWithoutSignature } = response;

  // レスポンスデータのJSON文字列化
  const message = JSON.stringify(dataWithoutSignature);

  // ECDSA検証
  const verify = crypto.createVerify('SHA256');
  verify.update(message);
  verify.end();

  const isValid = verify.verify(publicKey, signature, 'base64');

  if (!isValid) {
    throw new Error('Invalid signature! Response may have been tampered with.');
  }

  return true;
}
```

### レート制限の仕組み

```mermaid
graph TB
    A[Incoming Request] --> B[Extract Client ID]
    B --> C[Get Rate Limit for Plan]

    C --> D{Check Request Count}
    D -->|Within Limit| E[Allow Request]
    D -->|Exceeded| F[Reject with 429]

    E --> G[Increment Counter]
    E --> H[Process Request]

    F --> I[Return retry_after]

    G --> J[Sliding Window<br/>1 hour]

    style E fill:#ccffcc
    style F fill:#ffcccc
```

**プラン別制限:**
- **Free**: 10 requests/hour
- **Premium**: 1000 requests/hour
- **Enterprise**: 無制限

---

## 📊 HTTPステータスコード

| コード | 意味 | 使用場面 |
|-------|------|---------|
| **200 OK** | 成功 | 正常なレスポンス |
| **400 Bad Request** | 不正なリクエスト | パラメータ不足、形式エラー |
| **401 Unauthorized** | 認証失敗 | 無効なActivation Key、パスワード誤り |
| **403 Forbidden** | 権限不足 | ライセンス期限切れ、機能制限 |
| **404 Not Found** | リソース未発見 | ユーザー未登録、ライセンス未作成 |
| **409 Conflict** | 競合 | 既に有効化済み |
| **429 Too Many Requests** | レート制限超過 | リクエスト数制限 |
| **500 Internal Server Error** | サーバーエラー | 予期しないエラー |

---

## 🧪 テストシナリオ

### シナリオ1: 初回ライセンス有効化

```bash
# 1. ヘルスチェック
curl http://localhost:3000/api/v1/health

# 2. プラン情報取得
curl http://localhost:3000/api/v1/plans

# 3. ライセンス有効化
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    "client_id": "test-client-001",
    "device_fingerprint": "abc123"
  }'

# 4. Activation Keyを保存（レスポンスから取得）
ACTIVATION_KEY="eyJhbGci..."

# 5. エコーサービス利用
curl -X POST http://localhost:3000/api/v1/service/echo \
  -H "Content-Type: application/json" \
  -H "X-Activation-Key: $ACTIVATION_KEY" \
  -d '{"message": "Hello!"}'
```

### シナリオ2: レート制限テスト

```bash
# Freeプランで11回リクエスト（制限: 10/hour）
for i in {1..11}; do
  echo "Request $i"
  curl -X POST http://localhost:3000/api/v1/service/echo \
    -H "Content-Type: application/json" \
    -d '{"message": "Test"}' \
    -w "\nHTTP Status: %{http_code}\n\n"
  sleep 1
done
```

### シナリオ3: ライセンス管理

```bash
# 1. ライセンス検証
curl http://localhost:3000/api/v1/license/validate \
  -H "X-Activation-Key: $ACTIVATION_KEY"

# 2. ライセンス状態確認
curl http://localhost:3000/api/v1/license/status \
  -H "X-Activation-Key: $ACTIVATION_KEY"

# 3. ライセンス無効化
curl -X DELETE http://localhost:3000/api/v1/license/deactivate \
  -H "X-Activation-Key: $ACTIVATION_KEY"
```

---

## 🔍 トラブルシューティング

### 問題1: 401 Unauthorized

**原因:**
- 無効なActivation Key
- JWTの有効期限切れ
- 署名検証失敗

**解決策:**
```bash
# 1. Activation Keyの有効性確認
curl http://localhost:3000/api/v1/license/validate \
  -H "X-Activation-Key: $ACTIVATION_KEY"

# 2. 再度ライセンス有効化
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{"email": "your@email.com", "password": "yourpass", ...}'
```

### 問題2: 429 Too Many Requests

**原因:**
- レート制限超過

**解決策:**
```bash
# retry_after秒数を確認
curl -X POST http://localhost:3000/api/v1/service/echo \
  -H "Content-Type: application/json" \
  -d '{"message": "Test"}' | jq '.retry_after'

# 指定された秒数待機してリトライ
sleep $RETRY_AFTER
```

### 問題3: Invalid signature

**原因:**
- 公開鍵の不一致
- レスポンスの改ざん

**解決策:**
```bash
# 公開鍵を再取得（サーバーから配布）
cp server/keys/public_key.pem client/keys/public_key.pem

# クライアント再起動
npm start
```

---

## 🔗 関連ドキュメント

- [リクエスト/レスポンス例](./examples.md) - 実際のcurlコマンド例
- [エラーコード一覧](./error-codes.md) - 全エラーコードの詳細
- [サーバーエンドポイント実装](../server/endpoints.md) - サーバー側実装の詳細

---

**次のステップ**: [リクエスト/レスポンス例](./examples.md)を読んで、実際のAPI呼び出しを試してみましょう。
