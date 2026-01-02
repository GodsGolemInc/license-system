# 💡 API リクエスト/レスポンス実例集

## 📖 このドキュメントについて

実際に動作するcurlコマンドと、それに対するレスポンスの実例を網羅的に紹介します。コピー&ペーストで即座に試せる実践的なサンプル集です。

## 🚀 クイックスタート

### 前提条件

```bash
# サーバーが起動していることを確認
cd server
npm start

# 別のターミナルでテスト実行
```

### 環境変数の設定

```bash
# ベースURLを環境変数に設定
export BASE_URL="http://localhost:3000/api/v1"

# Activation Keyを保存する変数（後で使用）
export ACTIVATION_KEY=""
```

---

## 📋 基本的な使い方

### 例1: ヘルスチェック

**リクエスト:**
```bash
curl -X GET "$BASE_URL/health"
```

**レスポンス:**
```json
{
  "status": "healthy",
  "timestamp": "2025-01-13T18:00:00.000Z",
  "version": "1.0.0",
  "signature": "MEUCIQDz7y9xT2vK4gH3rJ8wY1pN5mQ6fR7sL9uV2eX4kW8aZgIgT5hK3jL6mN9oP1qR2sT4uV5wX7yZ8aB1cD2eF3gH4iJ="
}
```

**成功判定:**
- HTTPステータス: `200 OK`
- `status`: `"healthy"`
- `signature`: 改ざんされていない署名

---

### 例2: プラン情報取得

**リクエスト:**
```bash
curl -X GET "$BASE_URL/plans" | jq
```

**レスポンス:**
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

**jqでの情報抽出:**
```bash
# プラン名のみ抽出
curl -s "$BASE_URL/plans" | jq -r '.plans[].plan_type'
# 出力: free, premium_monthly, premium_yearly, enterprise

# プレミアムプランの価格のみ抽出
curl -s "$BASE_URL/plans" | jq '.plans[] | select(.plan_type | contains("premium")) | {plan_type, price}'
```

---

## 🔐 ライセンス管理の例

### 例3: ライセンス有効化 (Premium Monthly)

**リクエスト:**
```bash
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123def456"
  }' | jq
```

**レスポンス:**
```json
{
  "status": "activated",
  "message": "License activated successfully",
  "activation_key": "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJsaWNlbnNlX2lkIjoiNTUwZTg0MDAtZTI5Yi00MWQ0LWE3MTYtNDQ2NjU1NDQwMDAwIiwiY2xpZW50X2lkIjoiZGVtby1jbGllbnQtMDAxIiwicGxhbiI6InByZW1pdW1fbW9udGhseSIsImlhdCI6MTczNjc4NDAwMCwiZXhwIjoxNzY4MzIwMDAwLCJpc3MiOiJsaWNlbnNlLXNlcnZlciJ9.MEUCIQDz7y9xT2vK4gH3rJ8wY1pN5mQ6fR7sL9uV2eX4kW8aZgIgT5hK3jL6mN9oP1qR2sT4uV5wX7yZ8aB1cD2eF3gH4iJ=",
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

**Activation Keyを環境変数に保存:**
```bash
export ACTIVATION_KEY=$(curl -s -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123def456"
  }' | jq -r '.activation_key')

echo "Activation Key: $ACTIVATION_KEY"
```

---

### 例4: ライセンス有効化 (Enterprise)

**リクエスト:**
```bash
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "enterprise@example.com",
    "password": "enterprise456",
    "client_id": "demo-client-002",
    "device_fingerprint": "xyz789ghi012"
  }' | jq
```

**レスポンス:**
```json
{
  "status": "activated",
  "message": "License activated successfully",
  "activation_key": "eyJhbGci...",
  "license_data": {
    "license_id": "660f9511-f3ac-52e5-b827-557766551111",
    "user_email": "enterprise@example.com",
    "plan_type": "enterprise",
    "status": "activated",
    "activated_at": "2025-01-13T18:00:00.000Z",
    "expires_at": "2026-01-13T23:59:59.000Z",
    "max_requests_per_hour": -1,
    "features": {
      "echo": true,
      "advancedEcho": true,
      "bulkOperation": true,
      "priority": true,
      "customIntegration": true,
      "dedicatedSupport": true
    }
  },
  "signature": "MEUCIQCy4..."
}
```

**特徴:**
- `max_requests_per_hour: -1` (無制限)
- `expires_at`: 1年後
- `customIntegration`, `dedicatedSupport` 機能が有効

---

### 例5: ライセンス検証

**リクエスト:**
```bash
curl -X GET "$BASE_URL/license/validate" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq
```

**レスポンス (有効な場合):**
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

**レスポンス (無効な場合):**
```json
{
  "status": "error",
  "error": "Invalid activation key",
  "message": "The provided activation key is invalid or expired",
  "signature": "MEUCI..."
}
```

**HTTPステータスコード:**
- 有効: `200 OK`
- 無効: `401 Unauthorized`

---

### 例6: ライセンス状態確認

**リクエスト:**
```bash
curl -X GET "$BASE_URL/license/status" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq
```

**レスポンス:**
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

**使用状況の確認:**
```bash
# 残りリクエスト数を確認
curl -s "$BASE_URL/license/status" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq '.usage.remaining_requests'
# 出力: 875
```

---

### 例7: ライセンス無効化

**リクエスト:**
```bash
curl -X DELETE "$BASE_URL/license/deactivate" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq
```

**レスポンス:**
```json
{
  "status": "deactivated",
  "message": "License deactivated successfully",
  "license_id": "550e8400-e29b-41d4-a716-446655440000",
  "deactivated_at": "2025-01-13T19:00:00.000Z",
  "signature": "MEUCIQCy4..."
}
```

**確認:**
```bash
# 無効化後に検証すると401エラーになる
curl -X GET "$BASE_URL/license/validate" \
  -H "X-Activation-Key: $ACTIVATION_KEY"
# 出力: {"status": "error", "error": "Invalid activation key", ...}
```

---

## 🎯 サービス利用の例

### 例8: エコーサービス (Freeプラン)

**リクエスト:**
```bash
curl -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -d '{"message": "Hello, World!"}' | jq
```

**レスポンス:**
```json
{
  "status": "success",
  "echo": "HELLO, WORLD!",
  "plan_type": "free",
  "premium": false,
  "signature": "MEUCIQDa5..."
}
```

**特徴:**
- 認証ヘッダーなし → Freeプラン扱い
- メッセージは大文字変換のみ
- `premium: false`

---

### 例9: エコーサービス (Premiumプラン)

**リクエスト:**
```bash
curl -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -H "X-Activation-Key: $ACTIVATION_KEY" \
  -d '{"message": "Hello, Premium!"}' | jq
```

**レスポンス:**
```json
{
  "status": "success",
  "echo": "[PREMIUM] HELLO, PREMIUM!",
  "plan_type": "premium_monthly",
  "premium": true,
  "signature": "MEUCIQDb6..."
}
```

**特徴:**
- 認証ヘッダーあり → Premiumプラン扱い
- `[PREMIUM]` プレフィックスが付加
- `premium: true`

---

### 例10: 長いメッセージのエコー

**リクエスト (Premiumプラン):**
```bash
curl -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -H "X-Activation-Key: $ACTIVATION_KEY" \
  -d '{
    "message": "This is a very long message that exceeds the free plan limit of 100 characters. Premium plans support up to 10,000 characters per message, which is perfect for complex use cases!"
  }' | jq
```

**レスポンス:**
```json
{
  "status": "success",
  "echo": "[PREMIUM] THIS IS A VERY LONG MESSAGE THAT EXCEEDS THE FREE PLAN LIMIT OF 100 CHARACTERS. PREMIUM PLANS SUPPORT UP TO 10,000 CHARACTERS PER MESSAGE, WHICH IS PERFECT FOR COMPLEX USE CASES!",
  "plan_type": "premium_monthly",
  "premium": true,
  "signature": "MEUCIQDc7..."
}
```

**Freeプランで同じメッセージを送ると:**
```bash
curl -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -d '{"message": "This is a very long message..."}' | jq
```

**レスポンス (エラー):**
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

## ⚠️ エラーケースの例

### 例11: 認証失敗 (無効なパスワード)

**リクエスト:**
```bash
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "wrongpassword",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123"
  }' | jq
```

**レスポンス:**
```json
{
  "status": "error",
  "error": "Authentication failed",
  "message": "Invalid email or password",
  "signature": "MEUCI..."
}
```

**HTTPステータス:** `401 Unauthorized`

---

### 例12: ユーザー未登録

**リクエスト:**
```bash
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "nonexistent@example.com",
    "password": "anypassword",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123"
  }' | jq
```

**レスポンス:**
```json
{
  "status": "error",
  "error": "User not found",
  "message": "No account exists with this email address",
  "signature": "MEUCI..."
}
```

**HTTPステータス:** `404 Not Found`

---

### 例13: レート制限超過

**リクエスト (Freeプランで11回目のリクエスト):**
```bash
# Freeプランは10回/時間まで
for i in {1..11}; do
  echo "Request $i"
  curl -X POST "$BASE_URL/service/echo" \
    -H "Content-Type: application/json" \
    -d '{"message": "Test"}' \
    -w "\nHTTP Status: %{http_code}\n\n"
  sleep 1
done
```

**11回目のレスポンス:**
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

**HTTPステータス:** `429 Too Many Requests`

**retry_after秒数を使ったリトライ:**
```bash
RETRY_AFTER=$(curl -s -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -d '{"message": "Test"}' | jq -r '.retry_after // 0')

if [ "$RETRY_AFTER" -gt 0 ]; then
  echo "Rate limit exceeded. Retrying after $RETRY_AFTER seconds..."
  sleep $RETRY_AFTER
  curl -X POST "$BASE_URL/service/echo" \
    -H "Content-Type: application/json" \
    -d '{"message": "Test"}' | jq
fi
```

---

### 例14: ライセンス期限切れ

**リクエスト (期限切れライセンス):**
```bash
# 期限切れActivation Key（テスト用）
EXPIRED_KEY="eyJhbGci..."

curl -X GET "$BASE_URL/license/validate" \
  -H "X-Activation-Key: $EXPIRED_KEY" | jq
```

**レスポンス:**
```json
{
  "status": "error",
  "error": "License expired",
  "message": "Your license has expired. Please renew your subscription.",
  "expires_at": "2024-12-31T23:59:59.000Z",
  "signature": "MEUCI..."
}
```

**HTTPステータス:** `403 Forbidden`

---

### 例15: 既に有効化済み

**リクエスト (同じclient_idで2回目の有効化):**
```bash
# 1回目: 成功
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123"
  }' | jq

# 2回目: エラー
curl -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123"
  }' | jq
```

**2回目のレスポンス:**
```json
{
  "status": "error",
  "error": "License already active",
  "message": "This client already has an active license",
  "signature": "MEUCI..."
}
```

**HTTPステータス:** `409 Conflict`

---

## 🔄 完全なワークフロー例

### ワークフロー1: 新規ユーザー登録からサービス利用まで

```bash
#!/bin/bash
set -e  # エラーで停止

BASE_URL="http://localhost:3000/api/v1"

echo "=== Step 1: ヘルスチェック ==="
curl -s "$BASE_URL/health" | jq '.status'

echo -e "\n=== Step 2: プラン情報取得 ==="
curl -s "$BASE_URL/plans" | jq '.plans[] | {plan_type, price}'

echo -e "\n=== Step 3: ライセンス有効化 ==="
RESPONSE=$(curl -s -X POST "$BASE_URL/license/activate" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "premium123",
    "client_id": "demo-client-001",
    "device_fingerprint": "abc123"
  }')

echo "$RESPONSE" | jq '.status'

ACTIVATION_KEY=$(echo "$RESPONSE" | jq -r '.activation_key')
echo "Activation Key: ${ACTIVATION_KEY:0:30}..."

echo -e "\n=== Step 4: ライセンス検証 ==="
curl -s "$BASE_URL/license/validate" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq '.status'

echo -e "\n=== Step 5: エコーサービス利用 ==="
curl -s -X POST "$BASE_URL/service/echo" \
  -H "Content-Type: application/json" \
  -H "X-Activation-Key: $ACTIVATION_KEY" \
  -d '{"message": "Hello, Premium!"}' | jq '.echo'

echo -e "\n=== Step 6: 使用状況確認 ==="
curl -s "$BASE_URL/license/status" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq '.usage'

echo -e "\n=== Step 7: ライセンス無効化 ==="
curl -s -X DELETE "$BASE_URL/license/deactivate" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq '.status'

echo -e "\n✅ ワークフロー完了!"
```

**実行:**
```bash
chmod +x workflow.sh
./workflow.sh
```

---

### ワークフロー2: レート制限のテスト

```bash
#!/bin/bash

BASE_URL="http://localhost:3000/api/v1"

echo "=== Freeプランのレート制限テスト (10回/時間) ==="

SUCCESS_COUNT=0
RATE_LIMITED=false

for i in {1..15}; do
  echo -n "Request $i: "

  RESPONSE=$(curl -s -w "%{http_code}" -X POST "$BASE_URL/service/echo" \
    -H "Content-Type: application/json" \
    -d '{"message": "Test"}')

  HTTP_CODE="${RESPONSE: -3}"
  BODY="${RESPONSE:0:-3}"

  if [ "$HTTP_CODE" == "200" ]; then
    echo "✅ Success"
    SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
  elif [ "$HTTP_CODE" == "429" ]; then
    echo "❌ Rate limited"
    RATE_LIMITED=true
    RETRY_AFTER=$(echo "$BODY" | jq -r '.retry_after')
    echo "   Retry after: $RETRY_AFTER seconds"
    break
  else
    echo "⚠️  Error (HTTP $HTTP_CODE)"
  fi

  sleep 1
done

echo -e "\n結果:"
echo "成功したリクエスト: $SUCCESS_COUNT"
echo "レート制限に到達: $RATE_LIMITED"
```

---

## 🧪 自動テストスクリプト

### 完全なテストスイート

```bash
#!/bin/bash
set -e

BASE_URL="http://localhost:3000/api/v1"
PASSED=0
FAILED=0

function test_endpoint() {
  local name="$1"
  local method="$2"
  local endpoint="$3"
  local headers="$4"
  local data="$5"
  local expected_status="$6"

  echo -n "Testing: $name... "

  HTTP_CODE=$(curl -s -w "%{http_code}" -X "$method" "$BASE_URL$endpoint" \
    $headers \
    ${data:+-d "$data"} \
    -o /dev/null)

  if [ "$HTTP_CODE" == "$expected_status" ]; then
    echo "✅ PASS (HTTP $HTTP_CODE)"
    PASSED=$((PASSED + 1))
  else
    echo "❌ FAIL (Expected: $expected_status, Got: $HTTP_CODE)"
    FAILED=$((FAILED + 1))
  fi
}

echo "=== API Test Suite ==="
echo

# Test 1: Health check
test_endpoint \
  "Health Check" \
  "GET" \
  "/health" \
  "" \
  "" \
  "200"

# Test 2: Get plans
test_endpoint \
  "Get Plans" \
  "GET" \
  "/plans" \
  "" \
  "" \
  "200"

# Test 3: Activate license (success)
test_endpoint \
  "Activate License (Success)" \
  "POST" \
  "/license/activate" \
  "-H 'Content-Type: application/json'" \
  '{"email":"premium@example.com","password":"premium123","client_id":"test-001","device_fingerprint":"abc"}' \
  "200"

# Test 4: Activate license (invalid password)
test_endpoint \
  "Activate License (Invalid Password)" \
  "POST" \
  "/license/activate" \
  "-H 'Content-Type: application/json'" \
  '{"email":"premium@example.com","password":"wrong","client_id":"test-002","device_fingerprint":"abc"}' \
  "401"

# Test 5: Echo service (free)
test_endpoint \
  "Echo Service (Free)" \
  "POST" \
  "/service/echo" \
  "-H 'Content-Type: application/json'" \
  '{"message":"Test"}' \
  "200"

# Test 6: Validate license (no auth)
test_endpoint \
  "Validate License (No Auth)" \
  "GET" \
  "/license/validate" \
  "" \
  "" \
  "401"

echo
echo "=== Test Results ==="
echo "Passed: $PASSED"
echo "Failed: $FAILED"
echo "Total: $((PASSED + FAILED))"

if [ $FAILED -eq 0 ]; then
  echo "✅ All tests passed!"
  exit 0
else
  echo "❌ Some tests failed."
  exit 1
fi
```

**実行:**
```bash
chmod +x test_suite.sh
./test_suite.sh
```

---

## 📊 レスポンスの解析

### jqを使った高度な抽出

```bash
# プラン別の価格比較
curl -s "$BASE_URL/plans" | jq '
  .plans |
  map({plan_type, price, billing_cycle}) |
  sort_by(.price)'

# プレミアム機能のみ抽出
curl -s "$BASE_URL/plans" | jq '
  .plans[] |
  select(.features.advancedEcho == true) |
  {plan_type, features}'

# 使用状況のパーセンテージ計算
curl -s "$BASE_URL/license/status" \
  -H "X-Activation-Key: $ACTIVATION_KEY" | jq '
  .usage |
  {
    requests_this_hour,
    remaining_requests,
    usage_percentage: ((.requests_this_hour / (.requests_this_hour + .remaining_requests)) * 100)
  }'
```

---

## 🔗 関連ドキュメント

- [エンドポイント完全リファレンス](./endpoints.md) - 全エンドポイントの詳細仕様
- [エラーコード一覧](./error-codes.md) - 全エラーコードの詳細
- [クライアント実装ガイド](../client/overview.md) - クライアント側実装

---

**次のステップ**: [エラーコード一覧](./error-codes.md)を読んで、エラーハンドリングを学びましょう。
