# ⏱️ チュートリアル04: レートリミットを実装する

## 📖 この章で学ぶこと

- レートリミットの必要性
- プラン別の制限設計
- SQLiteでのカウント管理
- リクエストログの記録
- 制限超過時の処理

## 🎯 なぜレートリミットが必要なのか？

### 問題: 無制限のリクエスト

```mermaid
sequenceDiagram
    participant Attacker
    participant Server
    participant Database

    loop 無限ループ
        Attacker->>Server: POST /echo
        Server->>Database: 処理
        Database-->>Server: 結果
        Server-->>Attacker: レスポンス
    end

    Note over Server,Database: サーバー過負荷！<br/>他のユーザーに影響
```

**発生する問題:**
1. **サーバー過負荷**: CPU・メモリ・帯域幅の消費
2. **DoS攻撃**: 意図的な大量リクエストでサービス停止
3. **不公平**: 一部ユーザーがリソースを独占
4. **コスト増加**: クラウドサービスの課金増加

### 解決策: レートリミット

```mermaid
sequenceDiagram
    participant Client
    participant Middleware
    participant Service

    Client->>Middleware: POST /echo
    Middleware->>Middleware: カウント確認

    alt 制限内
        Middleware->>Service: リクエスト転送
        Service-->>Middleware: 処理結果
        Middleware->>Middleware: カウント+1
        Middleware-->>Client: ✅ 200 OK
    else 制限超過
        Middleware-->>Client: ❌ 429 Too Many Requests
    end
```

**メリット:**
1. **リソース保護**: サーバー負荷を制御
2. **公平性**: 全ユーザーに均等なアクセス機会
3. **収益化**: プラン別の制限で差別化
4. **セキュリティ**: ブルートフォース攻撃の防止

## 📊 プラン別制限設計

### 3つのティア

```mermaid
graph TB
    A[レートリミット] --> B[Free Tier]
    A --> C[Premium Tier]
    A --> D[Enterprise Tier]

    B --> E[10 requests/hour]
    B --> F[100 chars/message]

    C --> G[1000 requests/hour]
    C --> H[10,000 chars/message]

    D --> I[Unlimited]
    D --> J[1,000,000 chars/message]

    style B fill:#ffcccc
    style C fill:#ccffcc
    style D fill:#cce5ff
```

### 制限の詳細

```javascript
// shared/constants.js
const PLAN_LIMITS = {
  free: {
    max_requests_per_hour: 10,
    max_requests_per_day: 50,
    max_message_length: 100,
    features: {
      echo: true,
      advancedEcho: false,
      bulkOperation: false,
      priority: false
    }
  },
  premium_monthly: {
    max_requests_per_hour: 1000,
    max_requests_per_day: 10000,
    max_message_length: 10000,
    features: {
      echo: true,
      advancedEcho: true,     // 大文字変換
      bulkOperation: true,     // 一括処理
      priority: true           // 優先処理
    }
  },
  enterprise: {
    max_requests_per_hour: null,  // 無制限
    max_requests_per_day: null,
    max_message_length: 1000000,
    features: {
      echo: true,
      advancedEcho: true,
      bulkOperation: true,
      priority: true
    }
  }
};
```

### なぜこの設計？

```mermaid
graph LR
    A[Free Tier] -->|体験版| B[基本機能を試せる]
    A -->|制限| C[10req/時間で十分]

    D[Premium] -->|実用版| E[本格的に使える]
    D -->|制限| F[1000req/時間]

    G[Enterprise] -->|商用版| H[制限なし]
    G -->|機能| I[全機能＋サポート]

    style A fill:#ffcccc
    style D fill:#ccffcc
    style G fill:#cce5ff
```

**ビジネス的な観点:**
1. **Free**: 製品の価値を体験してもらう
2. **Premium**: 個人・小規模ビジネス向け
3. **Enterprise**: 大規模ビジネス・重要業務向け

## 🗄️ データベース設計

### リクエストログテーブル

```sql
CREATE TABLE IF NOT EXISTS request_logs (
  log_id INTEGER PRIMARY KEY AUTOINCREMENT,
  license_id TEXT,                     -- ライセンスID（NULLなら無料版）
  client_id TEXT,                      -- クライアントID
  endpoint TEXT NOT NULL,              -- APIエンドポイント
  method TEXT NOT NULL,                -- HTTPメソッド
  timestamp TEXT DEFAULT CURRENT_TIMESTAMP,  -- リクエスト日時
  ip_address TEXT,                     -- IPアドレス
  user_agent TEXT,                     -- User-Agent
  status_code INTEGER,                 -- HTTPステータスコード
  response_time_ms INTEGER             -- レスポンス時間（ミリ秒）
);

-- インデックス作成（高速化）
CREATE INDEX IF NOT EXISTS idx_request_logs_license
  ON request_logs(license_id, timestamp);

CREATE INDEX IF NOT EXISTS idx_request_logs_client
  ON request_logs(client_id, timestamp);
```

### カウント方式

```mermaid
graph TB
    A[リクエスト受信] --> B{ライセンスあり？}

    B -->|Yes| C[license_id でカウント]
    B -->|No| D[client_id でカウント]

    C --> E[過去1時間の件数取得]
    D --> E

    E --> F{制限超過？}

    F -->|No| G[処理実行]
    F -->|Yes| H[429 Too Many Requests]

    G --> I[ログ記録]

    style H fill:#ffcccc
    style G fill:#ccffcc
```

## 🛠️ レートリミットの実装

### ミドルウェア（server/src/middleware.js）

```javascript
const { PLAN_LIMITS, ERROR_MESSAGES, STATUS_CODES } = require('../../shared/constants');
const { getLicenseById } = require('./database');

/**
 * レートリミットミドルウェア
 */
function rateLimitMiddleware(req, res, next) {
  try {
    // ライセンス情報を取得（前のミドルウェアで設定済み）
    const licenseInfo = req.licenseInfo || { plan_type: 'free' };
    const planType = licenseInfo.plan_type;

    // プラン別制限取得
    const limits = PLAN_LIMITS[planType] || PLAN_LIMITS.free;

    // Enterpriseプランは無制限
    if (limits.max_requests_per_hour === null) {
      return next();
    }

    // リクエスト数をカウント
    const identifier = licenseInfo.license_id || req.body.client_id || 'unknown';
    const requestCount = countRecentRequests(identifier, 'hour');

    console.log(`Rate limit check: ${requestCount}/${limits.max_requests_per_hour} for ${planType}`);

    // 制限チェック
    if (requestCount >= limits.max_requests_per_hour) {
      return res.status(STATUS_CODES.TOO_MANY_REQUESTS).json({
        error: ERROR_MESSAGES.RATE_LIMIT_EXCEEDED,
        limit: limits.max_requests_per_hour,
        window: '1 hour',
        retry_after: getRetryAfter(identifier),
        upgrade_url: 'http://localhost:3000/api/v1/license/upgrade'
      });
    }

    // ヘッダーにレート制限情報を追加
    res.setHeader('X-RateLimit-Limit', limits.max_requests_per_hour);
    res.setHeader('X-RateLimit-Remaining', limits.max_requests_per_hour - requestCount);
    res.setHeader('X-RateLimit-Reset', getResetTime());

    next();

  } catch (error) {
    console.error('Rate limit middleware error:', error);
    res.status(STATUS_CODES.INTERNAL_SERVER_ERROR).json({
      error: ERROR_MESSAGES.INTERNAL_ERROR
    });
  }
}
```

### カウント関数

```javascript
const db = require('./database').db;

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

### リクエストログ記録

```javascript
/**
 * リクエストログをデータベースに記録
 * @param {string} licenseId - ライセンスID（オプション）
 * @param {string} clientId - クライアントID
 * @param {string} endpoint - APIエンドポイント
 * @param {string} method - HTTPメソッド
 * @param {string} ipAddress - IPアドレス
 * @param {string} userAgent - User-Agent
 * @param {number} statusCode - HTTPステータスコード
 * @param {number} responseTime - レスポンス時間（ミリ秒）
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

module.exports = {
  rateLimitMiddleware,
  countRecentRequests,
  logRequest,
  getRetryAfter,
  getResetTime
};
```

## 🔄 完全なフロー

### リクエスト処理の流れ

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Server
    participant Auth MW
    participant Rate MW
    participant Service
    participant Database

    Client->>Server: POST /echo<br/>X-Activation-Key: JWT

    Server->>Auth MW: リクエスト検証
    Auth MW->>Auth MW: JWT検証
    Auth MW->>Database: ライセンス情報取得
    Database-->>Auth MW: plan_type: premium

    Auth MW->>Rate MW: next()
    Rate MW->>Database: 過去1時間のリクエスト数
    Database-->>Rate MW: 125 requests

    Rate MW->>Rate MW: 125 < 1000 ？ → OK

    Rate MW->>Service: next()
    Service->>Service: エコー処理
    Service->>Database: リクエストログ記録
    Service-->>Client: ✅ 200 OK<br/>X-RateLimit-Remaining: 875

    Note over Client: 残り875回のリクエストが可能
```

### 制限超過時の処理

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Server
    participant Rate MW
    participant Database

    Client->>Server: POST /echo (11回目)

    Server->>Rate MW: リクエスト検証
    Rate MW->>Database: 過去1時間のリクエスト数
    Database-->>Rate MW: 10 requests

    Rate MW->>Rate MW: 10 >= 10 ？ → 超過

    Rate MW->>Database: 最古リクエスト時刻取得
    Database-->>Rate MW: 45分前

    Rate MW->>Rate MW: リトライ可能まで15分

    Rate MW-->>Client: ❌ 429 Too Many Requests<br/>{<br/>  error: "Rate limit exceeded",<br/>  retry_after: 900,<br/>  upgrade_url: "..."<br/>}

    Note over Client: 15分後に再試行可能
```

## 📈 レスポンスヘッダー

### レート制限情報の提供

```http
HTTP/1.1 200 OK
X-RateLimit-Limit: 1000
X-RateLimit-Remaining: 875
X-RateLimit-Reset: 1699568400
Content-Type: application/json

{
  "echo": "Hello, World!",
  "premium_features_used": true
}
```

**ヘッダーの意味:**
- `X-RateLimit-Limit`: 時間窓あたりの最大リクエスト数
- `X-RateLimit-Remaining`: 残りリクエスト数
- `X-RateLimit-Reset`: 制限がリセットされる時刻（Unix timestamp）

### 制限超過レスポンス

```http
HTTP/1.1 429 Too Many Requests
X-RateLimit-Limit: 10
X-RateLimit-Remaining: 0
X-RateLimit-Reset: 1699568400
Retry-After: 900
Content-Type: application/json

{
  "error": "Rate limit exceeded. Please try again later or upgrade your plan.",
  "limit": 10,
  "window": "1 hour",
  "retry_after": 900,
  "upgrade_url": "http://localhost:3000/api/v1/license/upgrade"
}
```

## 🧪 実験: レートリミットを試す

### テストスクリプト

```javascript
// test_rate_limit.js
const axios = require('axios');

const SERVER_URL = 'http://localhost:3000';

async function testRateLimit() {
  console.log('=== レートリミットテスト ===\n');

  // 無料版で連続リクエスト
  for (let i = 1; i <= 12; i++) {
    try {
      const response = await axios.post(`${SERVER_URL}/api/v1/service/echo`, {
        message: `Test ${i}`
      });

      const remaining = response.headers['x-ratelimit-remaining'];
      console.log(`✅ Request ${i}: Success (Remaining: ${remaining})`);

    } catch (error) {
      if (error.response && error.response.status === 429) {
        console.log(`❌ Request ${i}: Rate limit exceeded`);
        console.log(`   Retry after: ${error.response.data.retry_after} seconds`);
        console.log(`   Upgrade URL: ${error.response.data.upgrade_url}`);
      } else {
        console.error(`❌ Request ${i}: Error -`, error.message);
      }
    }

    // 少し待機（100ms）
    await new Promise(resolve => setTimeout(resolve, 100));
  }
}

testRateLimit();
```

### 実行

```bash
node test_rate_limit.js
```

**期待される出力:**

```
=== レートリミットテスト ===

✅ Request 1: Success (Remaining: 9)
✅ Request 2: Success (Remaining: 8)
✅ Request 3: Success (Remaining: 7)
✅ Request 4: Success (Remaining: 6)
✅ Request 5: Success (Remaining: 5)
✅ Request 6: Success (Remaining: 4)
✅ Request 7: Success (Remaining: 3)
✅ Request 8: Success (Remaining: 2)
✅ Request 9: Success (Remaining: 1)
✅ Request 10: Success (Remaining: 0)
❌ Request 11: Rate limit exceeded
   Retry after: 3540 seconds
   Upgrade URL: http://localhost:3000/api/v1/license/upgrade
❌ Request 12: Rate limit exceeded
   Retry after: 3540 seconds
   Upgrade URL: http://localhost:3000/api/v1/license/upgrade
```

## 🎨 クライアント側の表示

### レート制限情報の表示

```javascript
// client/src/client.js
async function useEchoService() {
  try {
    const response = await axios.post(
      `${SERVER_URL}/api/v1/service/echo`,
      { message },
      { headers }
    );

    console.log(chalk.green('\n✅ Response received:'));
    console.log(`Echo: ${response.data.echo}`);

    // レート制限情報を表示
    if (response.headers['x-ratelimit-limit']) {
      const limit = response.headers['x-ratelimit-limit'];
      const remaining = response.headers['x-ratelimit-remaining'];
      const percentage = (remaining / limit * 100).toFixed(1);

      console.log(`\n⏱️  Rate Limit: ${remaining}/${limit} remaining (${percentage}%)`);

      // 警告表示
      if (remaining < limit * 0.2) {
        console.log(chalk.yellow('⚠️  Warning: Approaching rate limit!'));
        console.log(chalk.yellow('   Consider upgrading your plan.'));
      }
    }

  } catch (error) {
    if (error.response && error.response.status === 429) {
      const data = error.response.data;
      console.error(chalk.red('\n❌ Rate limit exceeded!'));
      console.log(`   Retry after: ${data.retry_after} seconds (${Math.ceil(data.retry_after / 60)} minutes)`);
      console.log(chalk.yellow(`   Upgrade: ${data.upgrade_url}`));
    }
  }
}
```

## 🔧 高度な実装パターン

### スライディングウィンドウ

```javascript
/**
 * スライディングウィンドウ方式のレートリミット
 * より正確な制限が可能（固定ウィンドウの弱点を解消）
 */
function slidingWindowRateLimit(identifier, limit, windowMs) {
  const now = Date.now();
  const windowStart = now - windowMs;

  // ウィンドウ内のリクエスト取得
  const requests = db.prepare(`
    SELECT timestamp
    FROM request_logs
    WHERE (license_id = ? OR client_id = ?)
      AND timestamp >= ?
    ORDER BY timestamp ASC
  `).all(identifier, identifier, new Date(windowStart).toISOString());

  if (requests.length < limit) {
    return { allowed: true, remaining: limit - requests.length };
  }

  // 最古のリクエストから計算
  const oldestTimestamp = new Date(requests[0].timestamp).getTime();
  const retryAfter = Math.ceil((oldestTimestamp + windowMs - now) / 1000);

  return { allowed: false, retryAfter };
}
```

### トークンバケット方式

```javascript
/**
 * トークンバケット方式のレートリミット
 * バースト的なリクエストに対応しつつ、長期的な制限を維持
 */
class TokenBucket {
  constructor(capacity, refillRate) {
    this.capacity = capacity;        // バケット容量
    this.tokens = capacity;          // 現在のトークン数
    this.refillRate = refillRate;    // トークン補充速度（tokens/second）
    this.lastRefill = Date.now();
  }

  refill() {
    const now = Date.now();
    const elapsed = (now - this.lastRefill) / 1000; // 秒単位
    const tokensToAdd = elapsed * this.refillRate;

    this.tokens = Math.min(this.capacity, this.tokens + tokensToAdd);
    this.lastRefill = now;
  }

  consume(tokens = 1) {
    this.refill();

    if (this.tokens >= tokens) {
      this.tokens -= tokens;
      return { allowed: true, remaining: Math.floor(this.tokens) };
    }

    const waitTime = (tokens - this.tokens) / this.refillRate;
    return { allowed: false, retryAfter: Math.ceil(waitTime) };
  }
}

// 使用例
const bucket = new TokenBucket(100, 10);  // 容量100、10トークン/秒補充
const result = bucket.consume(1);
if (result.allowed) {
  // リクエスト処理
}
```

## ✅ チェックポイント

この章を終えて、以下を確認してください：

- [ ] レートリミットの必要性を理解した
- [ ] プラン別制限設計の考え方を理解した
- [ ] SQLiteでのカウント管理を実装できる
- [ ] ミドルウェアパターンを理解した
- [ ] レスポンスヘッダーの意味を把握した

## 🎯 次のステップ

レートリミット実装を理解できました！

次の章では、これまで学んだすべてを統合した**完全なフロー**を学びます：
👉 [チュートリアル05: 完全なフローを理解する](./05-complete-flow.md)

---

**質問や問題があれば、[Issue](https://github.com/your-repo/issues)を作成してください。**
