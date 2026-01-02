# ⚠️ エラーコード完全リファレンス

## 📖 このドキュメントについて

ライセンスシステムで発生する全てのエラーコード、HTTPステータス、原因、解決策を網羅的に解説します。

## 🔢 エラーコード体系

### エラーレスポンス共通フォーマット

```json
{
  "status": "error",
  "error": "エラータイプ",
  "message": "ユーザー向けメッセージ",
  "details": {
    "追加情報キー": "値"
  },
  "signature": "MEUCIQDz7..."
}
```

### エラー分類

```mermaid
graph TB
    A[Error Types] --> B[4xx Client Errors]
    A --> C[5xx Server Errors]

    B --> D[400 Bad Request]
    B --> E[401 Unauthorized]
    B --> F[403 Forbidden]
    B --> G[404 Not Found]
    B --> H[409 Conflict]
    B --> I[429 Too Many Requests]

    C --> J[500 Internal Server Error]
    C --> K[503 Service Unavailable]

    style B fill:#ffe1cc
    style C fill:#ffcccc
```

---

## 🔴 4xx クライアントエラー

### 400 Bad Request

#### エラーコード: `MISSING_REQUIRED_FIELD`

**原因:** 必須フィールドが欠落している

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Missing required field",
  "message": "The 'email' field is required",
  "missing_field": "email",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`

**解決策:**
```bash
# ✅ 修正後
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "user@example.com",
    "password": "password123",
    "client_id": "client-001",
    "device_fingerprint": "abc123"
  }'
```

---

#### エラーコード: `INVALID_EMAIL_FORMAT`

**原因:** メールアドレスの形式が不正

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Invalid email format",
  "message": "Please provide a valid email address",
  "provided_email": "invalid-email",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`

**解決策:**
```bash
# ❌ 不正
{"email": "invalid-email"}

# ✅ 正常
{"email": "user@example.com"}
```

---

#### エラーコード: `MESSAGE_TOO_LONG`

**原因:** メッセージ長がプラン制限を超過

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Message too long",
  "message": "Message exceeds maximum length of 100 characters",
  "max_length": 100,
  "actual_length": 150,
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /service/echo`

**プラン別制限:**
| プラン | 最大長 |
|-------|--------|
| Free | 100文字 |
| Premium | 10,000文字 |
| Enterprise | 無制限 (-1) |

**解決策:**
```bash
# Freeプランの場合はメッセージを短縮
{"message": "Short message"}

# またはPremiumプランにアップグレード
```

---

#### エラーコード: `INVALID_REQUEST_BODY`

**原因:** リクエストボディのJSON形式が不正

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Invalid request body",
  "message": "Request body must be valid JSON",
  "parse_error": "Unexpected token } in JSON at position 45",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`
- `POST /service/echo`

**解決策:**
```bash
# ❌ 不正なJSON
curl -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -d '{message: "Test"}'  # クォート不足

# ✅ 正しいJSON
curl -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -d '{"message": "Test"}'
```

---

### 401 Unauthorized

#### エラーコード: `AUTHENTICATION_FAILED`

**原因:** メールアドレスまたはパスワードが誤っている

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Authentication failed",
  "message": "Invalid email or password",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`

**解決策:**
```bash
# 正しい認証情報を使用
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123"
  }'
```

---

#### エラーコード: `INVALID_ACTIVATION_KEY`

**原因:** Activation Keyが無効または期限切れ

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Invalid activation key",
  "message": "The provided activation key is invalid or expired",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `GET /license/validate`
- `GET /license/status`
- `DELETE /license/deactivate`

**解決策:**
```bash
# 1. ライセンスを再度有効化
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{...}'

# 2. 新しいActivation Keyを使用
export ACTIVATION_KEY="新しいキー"
```

---

#### エラーコード: `MISSING_ACTIVATION_KEY`

**原因:** 認証が必須のエンドポイントでヘッダーが欠落

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Missing activation key",
  "message": "X-Activation-Key header is required",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `GET /license/validate`
- `GET /license/status`
- `DELETE /license/deactivate`

**解決策:**
```bash
# ✅ ヘッダーを追加
curl -X GET "$BASE_URL/license/validate" \
  -H "X-Activation-Key: $ACTIVATION_KEY"
```

---

#### エラーコード: `JWT_VERIFICATION_FAILED`

**原因:** JWT署名の検証に失敗

**レスポンス例:**
```json
{
  "status": "error",
  "error": "JWT verification failed",
  "message": "Invalid JWT signature",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- 全ての認証必須エンドポイント

**考えられる原因:**
1. Activation Keyが改ざんされている
2. サーバーの秘密鍵が変更された
3. JWT形式が不正

**解決策:**
```bash
# 新しいActivation Keyを取得
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{...}'
```

---

### 403 Forbidden

#### エラーコード: `LICENSE_EXPIRED`

**原因:** ライセンスの有効期限が切れている

**レスポンス例:**
```json
{
  "status": "error",
  "error": "License expired",
  "message": "Your license has expired. Please renew your subscription.",
  "expires_at": "2024-12-31T23:59:59.000Z",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `GET /license/validate`
- `POST /service/echo`

**解決策:**
```bash
# サブスクリプションを更新後、再度有効化
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{...}'
```

---

#### エラーコード: `LICENSE_REVOKED`

**原因:** ライセンスが管理者によって無効化されている

**レスポンス例:**
```json
{
  "status": "error",
  "error": "License revoked",
  "message": "Your license has been revoked. Please contact support.",
  "revoked_at": "2025-01-13T18:00:00.000Z",
  "reason": "Terms of service violation",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- 全ての認証必須エンドポイント

**解決策:**
サポートに問い合わせる必要があります。

---

#### エラーコード: `FEATURE_NOT_AVAILABLE`

**原因:** 現在のプランでは利用できない機能

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Feature not available",
  "message": "This feature requires a premium subscription",
  "required_plan": "premium_monthly",
  "current_plan": "free",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /service/echo` (advancedEcho機能)

**解決策:**
```bash
# プレミアムプランにアップグレード
# または機能要件を満たすプランのライセンスを有効化
```

---

### 404 Not Found

#### エラーコード: `USER_NOT_FOUND`

**原因:** 指定されたメールアドレスのユーザーが存在しない

**レスポンス例:**
```json
{
  "status": "error",
  "error": "User not found",
  "message": "No account exists with this email address",
  "email": "nonexistent@example.com",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`

**解決策:**
```bash
# 正しいメールアドレスを使用
# またはデモアカウントを使用:
# - free@example.com
# - premium@example.com
# - enterprise@example.com
```

---

#### エラーコード: `LICENSE_NOT_FOUND`

**原因:** 指定されたライセンスが存在しない

**レスポンス例:**
```json
{
  "status": "error",
  "error": "License not found",
  "message": "No active license found for this activation key",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `DELETE /license/deactivate`

**解決策:**
```bash
# ライセンスが既に無効化されているか確認
curl -X GET "$BASE_URL/license/validate" \
  -H "X-Activation-Key: $ACTIVATION_KEY"
```

---

#### エラーコード: `SUBSCRIPTION_NOT_FOUND`

**原因:** ユーザーにアクティブなサブスクリプションがない

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Subscription not found",
  "message": "No active subscription found for this user",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`

**解決策:**
サブスクリプションを購入する必要があります（デモでは事前登録済み）。

---

#### エラーコード: `ENDPOINT_NOT_FOUND`

**原因:** 存在しないエンドポイントへのリクエスト

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Endpoint not found",
  "message": "The requested endpoint does not exist",
  "path": "/api/v1/invalid/path",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- 存在しない全てのパス

**解決策:**
```bash
# エンドポイントのスペルを確認
# 正しいパス: /api/v1/license/activate
# 誤ったパス: /api/v1/licence/activate
```

---

### 409 Conflict

#### エラーコード: `LICENSE_ALREADY_ACTIVE`

**原因:** 同じclient_idで既にライセンスが有効化されている

**レスポンス例:**
```json
{
  "status": "error",
  "error": "License already active",
  "message": "This client already has an active license",
  "client_id": "demo-client-001",
  "existing_license_id": "550e8400-e29b-41d4-a716-446655440000",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`

**解決策:**
```bash
# Option 1: 既存ライセンスを無効化してから再有効化
curl -X DELETE "$BASE_URL/license/deactivate" \
  -H "X-Activation-Key: $OLD_ACTIVATION_KEY"

curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{...}'

# Option 2: 異なるclient_idを使用
{"client_id": "demo-client-002"}
```

---

#### エラーコード: `DEVICE_LIMIT_REACHED`

**原因:** デバイス数の上限に達している

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Device limit reached",
  "message": "Maximum number of devices reached for this subscription",
  "max_devices": 3,
  "active_devices": 3,
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /license/activate`

**プラン別制限:**
| プラン | 最大デバイス数 |
|-------|--------------|
| Free | 1 |
| Premium | 3 |
| Enterprise | 10 |

**解決策:**
```bash
# いずれかのデバイスを無効化
curl -X DELETE "$BASE_URL/license/deactivate" \
  -H "X-Activation-Key: $DEVICE_TO_REMOVE"
```

---

### 429 Too Many Requests

#### エラーコード: `RATE_LIMIT_EXCEEDED`

**原因:** レート制限を超過した

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Rate limit exceeded",
  "message": "You have exceeded the rate limit for your plan",
  "limit": 10,
  "window": 3600,
  "retry_after": 3452,
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- `POST /service/echo`
- その他の全エンドポイント

**プラン別制限:**
```mermaid
graph LR
    A[Rate Limits] --> B[Free: 10/hour]
    A --> C[Premium: 1000/hour]
    A --> D[Enterprise: Unlimited]

    style B fill:#ffcccc
    style C fill:#fff4cc
    style D fill:#ccffcc
```

**解決策:**
```bash
# 1. retry_after秒数待機
RETRY_AFTER=$(curl -s -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -d '{"message": "Test"}' | jq -r '.retry_after')

sleep $RETRY_AFTER

# 2. プレミアムプランにアップグレード
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    ...
  }'
```

---

## 🔴 5xx サーバーエラー

### 500 Internal Server Error

#### エラーコード: `INTERNAL_SERVER_ERROR`

**原因:** サーバー内部で予期しないエラーが発生

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Internal server error",
  "message": "An unexpected error occurred. Please try again later.",
  "error_id": "550e8400-e29b-41d4-a716-446655440000",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- 全てのエンドポイント

**解決策:**
1. しばらく待ってからリトライ
2. エラーが継続する場合はサポートに連絡（error_idを含める）

---

#### エラーコード: `DATABASE_ERROR`

**原因:** データベース接続またはクエリエラー

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Database error",
  "message": "Unable to process request due to database issue",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- データベースアクセスを伴う全エンドポイント

**解決策:**
サーバー管理者がデータベース接続を確認する必要があります。

---

#### エラーコード: `SIGNING_ERROR`

**原因:** ECDSA署名の生成に失敗

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Signing error",
  "message": "Failed to generate response signature",
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- 全てのエンドポイント

**解決策:**
サーバー管理者が秘密鍵の存在と権限を確認する必要があります。

---

### 503 Service Unavailable

#### エラーコード: `SERVICE_UNAVAILABLE`

**原因:** サーバーがメンテナンス中または過負荷

**レスポンス例:**
```json
{
  "status": "error",
  "error": "Service unavailable",
  "message": "The service is temporarily unavailable. Please try again later.",
  "retry_after": 300,
  "signature": "MEUCI..."
}
```

**発生するエンドポイント:**
- 全てのエンドポイント

**解決策:**
```bash
# retry_after秒数待機してリトライ
sleep 300
curl -X GET "$BASE_URL/health"
```

---

## 🔍 エラーハンドリングのベストプラクティス

### 1. エラーレスポンスの構造化

```javascript
// クライアント側エラーハンドリング例
async function handleApiRequest(url, options) {
  try {
    const response = await fetch(url, options);
    const data = await response.json();

    // 署名検証
    verifyServerSignature(data);

    if (!response.ok) {
      throw new ApiError(data.error, data.message, response.status, data);
    }

    return data;

  } catch (error) {
    if (error instanceof ApiError) {
      handleApiError(error);
    } else {
      handleNetworkError(error);
    }
  }
}

class ApiError extends Error {
  constructor(errorType, message, statusCode, details) {
    super(message);
    this.name = 'ApiError';
    this.errorType = errorType;
    this.statusCode = statusCode;
    this.details = details;
  }
}
```

---

### 2. リトライ戦略

```javascript
async function retryableRequest(url, options, maxRetries = 3) {
  let retries = 0;

  while (retries < maxRetries) {
    try {
      const response = await fetch(url, options);
      const data = await response.json();

      // 429エラーの場合
      if (response.status === 429) {
        const retryAfter = data.retry_after || 60;
        console.log(`Rate limited. Retrying after ${retryAfter} seconds...`);
        await sleep(retryAfter * 1000);
        retries++;
        continue;
      }

      // 5xxエラーの場合
      if (response.status >= 500) {
        console.log(`Server error. Retry ${retries + 1}/${maxRetries}...`);
        await sleep(Math.pow(2, retries) * 1000); // Exponential backoff
        retries++;
        continue;
      }

      return data;

    } catch (error) {
      console.error(`Request failed: ${error.message}`);
      retries++;
      if (retries >= maxRetries) {
        throw new Error(`Max retries (${maxRetries}) exceeded`);
      }
    }
  }
}
```

---

### 3. エラー分類とユーザーメッセージ

```javascript
function getUserFriendlyMessage(error) {
  const messages = {
    // 4xx Client Errors
    'AUTHENTICATION_FAILED': 'メールアドレスまたはパスワードが正しくありません。',
    'INVALID_ACTIVATION_KEY': 'ライセンスキーが無効です。再度ログインしてください。',
    'LICENSE_EXPIRED': 'ライセンスの有効期限が切れています。更新してください。',
    'RATE_LIMIT_EXCEEDED': 'リクエスト制限に達しました。しばらくお待ちください。',
    'MESSAGE_TOO_LONG': 'メッセージが長すぎます。短くしてください。',
    'USER_NOT_FOUND': 'アカウントが見つかりません。登録済みか確認してください。',
    'LICENSE_ALREADY_ACTIVE': 'このデバイスは既に有効化されています。',

    // 5xx Server Errors
    'INTERNAL_SERVER_ERROR': 'サーバーエラーが発生しました。しばらく待ってから再試行してください。',
    'SERVICE_UNAVAILABLE': 'サービスが一時的に利用できません。後でお試しください。',
    'DATABASE_ERROR': 'データベースエラーが発生しました。サポートに連絡してください。',

    // Default
    'UNKNOWN_ERROR': '予期しないエラーが発生しました。'
  };

  return messages[error.errorType] || messages['UNKNOWN_ERROR'];
}
```

---

### 4. エラーログの記録

```javascript
function logError(error, context) {
  const errorLog = {
    timestamp: new Date().toISOString(),
    errorType: error.errorType,
    message: error.message,
    statusCode: error.statusCode,
    context: context,
    details: error.details,
    stack: error.stack
  };

  // ログファイルまたはログサービスに送信
  console.error(JSON.stringify(errorLog, null, 2));

  // 本番環境では外部ログサービスに送信
  // sendToLogService(errorLog);
}
```

---

## 📊 エラー統計

### エラー頻度マトリクス

| エラーコード | 頻度 | 重大度 | 自動リトライ |
|-------------|------|--------|------------|
| `RATE_LIMIT_EXCEEDED` | 高 | 低 | ✅ はい (retry_after後) |
| `AUTHENTICATION_FAILED` | 中 | 中 | ❌ いいえ |
| `INVALID_ACTIVATION_KEY` | 中 | 中 | ❌ いいえ |
| `LICENSE_EXPIRED` | 低 | 高 | ❌ いいえ |
| `INTERNAL_SERVER_ERROR` | 低 | 高 | ✅ はい (exponential backoff) |
| `SERVICE_UNAVAILABLE` | 低 | 高 | ✅ はい (retry_after後) |

---

## 🧪 エラーテストシナリオ

### シナリオ1: 認証エラーのテスト

```bash
# 無効なパスワード
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "wrongpassword",
    "client_id": "test-001",
    "device_fingerprint": "abc"
  }' | jq

# 期待結果: HTTP 401, error: "Authentication failed"
```

---

### シナリオ2: レート制限のテスト

```bash
# Freeプランで連続リクエスト
for i in {1..11}; do
  echo "Request $i"
  curl -s -X POST "$BASE_URL/service/echo" \
    -H "Content-Type: application/json" \
    -d '{"message": "Test"}' \
    -w "\nHTTP: %{http_code}\n" | jq -c '{status, error, retry_after}'
  sleep 1
done

# 期待結果: 最初の10回は成功、11回目は HTTP 429
```

---

### シナリオ3: 無効なライセンスキーのテスト

```bash
# 存在しないActivation Key
curl -X GET "$BASE_URL/license/validate" \
  -H "X-Activation-Key: invalid.key.here" | jq

# 期待結果: HTTP 401, error: "Invalid activation key"
```

---

## 🔗 関連ドキュメント

- [エンドポイント完全リファレンス](./endpoints.md) - 全エンドポイントの詳細仕様
- [リクエスト/レスポンス例](./examples.md) - 実際のAPI呼び出し例
- [エラーハンドリング実装](../client/error-handling.md) - クライアント側エラー処理

---

**次のステップ**: [セキュリティベストプラクティス](../security/best-practices.md)を読んで、安全な実装を学びましょう。
