# 🔄 チュートリアル05: 完全なフローを理解する

## 📖 この章で学ぶこと

- アクティベーションの完全なフロー
- 検証の完全なフロー
- エコーサービス利用の完全なフロー
- 全コンポーネントの連携
- 実践的なトラブルシューティング

## 🎯 システム全体像の復習

```mermaid
graph TB
    subgraph "クライアント"
        A[Echo Client] --> B[License Module]
        B --> C[Signature Verification]
    end

    subgraph "サーバー"
        D[Express Server] --> E[Auth Middleware]
        D --> F[Rate Limit Middleware]
        E --> G[Database]
        F --> G
        D --> H[Crypto Module]
    end

    subgraph "セキュリティ"
        I[ECDSA P-256]
        J[JWT ES256]
        K[レートリミット]
    end

    A -->|HTTPS + ECDSA署名| D
    D -->|署名付きレスポンス| A
    H --> I
    E --> J
    F --> K

    style A fill:#e1f5ff
    style D fill:#fff4e1
    style G fill:#f0f0f0
```

**3つの主要フロー:**
1. **アクティベーションフロー**: ライセンスの有効化
2. **検証フロー**: ライセンスの状態確認
3. **サービス利用フロー**: エコーサービスの実行

## 🔐 フロー1: アクティベーション

### 概要

```mermaid
graph LR
    A[ユーザー] -->|email/password| B[クライアント]
    B -->|認証リクエスト| C[サーバー]
    C -->|JWT生成| D[JWT Token]
    D -->|ECDSA署名| E[署名付きレスポンス]
    E -->|検証| B
    B -->|保存| F[.license ファイル]

    style A fill:#e1f5ff
    style C fill:#fff4e1
    style F fill:#ccffcc
```

### 詳細シーケンス

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant Client
    participant Server
    participant Database
    participant Crypto
    participant FileSystem

    User->>Client: email/password入力
    Client->>Client: client_id生成<br/>(cyrb53 hash)

    Note over Client,Server: === ステップ1: 認証リクエスト ===

    Client->>Server: POST /api/v1/license/activate<br/>{email, password, client_id}

    Note over Server: === ステップ2: ユーザー認証 ===

    Server->>Database: SELECT * FROM users<br/>WHERE email = ?
    Database-->>Server: user_id, password_hash

    Server->>Server: bcrypt.compare(password, hash)
    alt 認証失敗
        Server-->>Client: ❌ 401 Invalid credentials
    end

    Note over Server: === ステップ3: サブスクリプション確認 ===

    Server->>Database: SELECT * FROM subscriptions<br/>WHERE user_id = ? AND status = 'active'
    Database-->>Server: plan_type, end_date

    Server->>Server: 有効期限チェック
    alt 期限切れ
        Server-->>Client: ❌ 403 Subscription expired
    end

    Note over Server,Crypto: === ステップ4: JWT生成 ===

    Server->>Crypto: generateAccessToken({<br/>  sub: user_id,<br/>  plan: premium_monthly,<br/>  client_id<br/>})

    Crypto->>Crypto: jwt.sign(payload, privateKey, {<br/>  algorithm: 'ES256',<br/>  expiresIn: '365d'<br/>})

    Crypto-->>Server: activation_key (JWT)

    Note over Server: === ステップ5: ライセンス保存 ===

    Server->>Database: INSERT INTO licenses<br/>(license_id, activation_key, ...)

    Note over Server,Crypto: === ステップ6: レスポンス署名 ===

    Server->>Crypto: signResponse({<br/>  status: 'activated',<br/>  activation_key,<br/>  plan_type,<br/>  expires_at<br/>})

    Crypto->>Crypto: ECDSA署名生成<br/>SHA-256(JSON) + privateKey

    Crypto-->>Server: {data, signature}

    Server-->>Client: ✅ 200 OK<br/>{activation_key, signature, ...}

    Note over Client: === ステップ7: 署名検証 ===

    Client->>Client: verifyServerSignature()<br/>ECDSA検証（公開鍵使用）

    alt 署名無効
        Client->>User: ❌ Invalid signature!
    end

    Note over Client,FileSystem: === ステップ8: ライセンス保存 ===

    Client->>FileSystem: .license ファイルに保存<br/>{activation_key, license_data}

    Client->>User: ✅ License activated!
```

### コードの流れ

#### クライアント側（client/src/client.js）

```javascript
async function activateLicense() {
  // 1. ユーザー入力
  const email = readline.question('Email: ');
  const password = readline.question('Password: ', { hideEchoBack: true });

  try {
    // 2. 認証リクエスト
    const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
      email,
      password,
      client_id: CLIENT_ID
    });

    // 3. 署名検証
    verifyServerSignature(response.data);
    console.log(chalk.green('✅ Signature verified'));

    // 4. ライセンス保存
    saveLicense(response.data.activation_key, response.data);

    console.log(chalk.green('\n✅ License activated successfully!'));
    displayLicenseInfo(response.data);

  } catch (error) {
    console.error(chalk.red(`\n❌ Activation failed: ${error.message}`));
  }
}
```

#### サーバー側（server/src/server.js）

```javascript
app.post('/api/v1/license/activate', async (req, res) => {
  try {
    const { email, password, client_id } = req.body;

    // 1. バリデーション
    if (!email || !password || !client_id) {
      return res.status(400).json({ error: 'Missing required fields' });
    }

    // 2. ユーザー認証
    const user = authenticateUser(email, password);
    if (!user) {
      return res.status(401).json({ error: 'Invalid credentials' });
    }

    // 3. サブスクリプション確認
    const subscription = getActiveSubscription(user.user_id);
    if (!subscription) {
      return res.status(403).json({ error: 'No active subscription' });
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
    res.status(500).json({ error: 'Internal server error' });
  }
});
```

## ✅ フロー2: 検証

### 概要

```mermaid
graph LR
    A[クライアント] -->|JWT送信| B[サーバー]
    B -->|JWT検証| C[有効性確認]
    C -->|DB照会| D[ライセンス状態]
    D -->|署名| E[署名付きレスポンス]
    E -->|検証| A

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style D fill:#ccffcc
```

### 詳細シーケンス

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Server
    participant Middleware
    participant Database
    participant Crypto

    Client->>Client: .license ファイルから<br/>activation_key読み込み

    Note over Client,Server: === ステップ1: 検証リクエスト ===

    Client->>Server: GET /api/v1/license/validate<br/>X-Activation-Key: JWT

    Note over Server,Middleware: === ステップ2: JWT検証 ===

    Server->>Middleware: licenseValidationMiddleware

    alt X-Activation-Key なし
        Middleware->>Middleware: 無料版として処理
        Middleware->>Server: req.licenseInfo = {plan: 'free'}
    else X-Activation-Key あり
        Middleware->>Crypto: verifyAccessToken(JWT)
        Crypto->>Crypto: jwt.verify(token, publicKey, {<br/>  algorithms: ['ES256']<br/>})

        alt JWT無効
            Crypto-->>Middleware: ❌ TokenExpiredError
            Middleware-->>Client: 401 Unauthorized
        end

        Crypto-->>Middleware: decoded payload

        Note over Middleware,Database: === ステップ3: ライセンス確認 ===

        Middleware->>Database: SELECT * FROM licenses<br/>WHERE activation_key = ?
        Database-->>Middleware: license_id, is_active

        alt ライセンス非アクティブ
            Middleware-->>Client: ❌ 403 License deactivated
        end

        Middleware->>Server: req.licenseInfo = {<br/>  license_id,<br/>  plan_type,<br/>  user_id<br/>}
    end

    Note over Server: === ステップ4: プラン情報取得 ===

    Server->>Database: SELECT * FROM subscriptions<br/>WHERE subscription_id = ?
    Database-->>Server: plan details

    Note over Server: === ステップ5: レスポンス構築 ===

    Server->>Server: build validation response<br/>{<br/>  status: 'valid',<br/>  premium: true,<br/>  limits: {...},<br/>  features: {...}<br/>}

    Note over Server,Crypto: === ステップ6: レスポンス署名 ===

    Server->>Crypto: signResponse(data)
    Crypto-->>Server: {data, signature}

    Server-->>Client: ✅ 200 OK<br/>{status, premium, limits, signature}

    Note over Client: === ステップ7: 署名検証 ===

    Client->>Client: verifyServerSignature()
    Client->>Client: 結果表示
```

### コードの流れ

#### クライアント側（client/src/client.js）

```javascript
async function validateLicense() {
  const savedLicense = loadLicense();

  const headers = {};
  if (savedLicense && savedLicense.activation_key) {
    headers['X-Activation-Key'] = savedLicense.activation_key;
  }

  try {
    const response = await axios.get(
      `${SERVER_URL}/api/v1/license/validate`,
      { headers }
    );

    // 署名検証
    verifyServerSignature(response.data);

    console.log(chalk.green('\n✅ License is valid'));
    console.log(`Status: ${response.data.status}`);
    console.log(`Premium: ${response.data.premium ? 'Yes' : 'No'}`);
    console.log(`Plan: ${response.data.plan_type}`);

  } catch (error) {
    console.error(chalk.red(`\n❌ Validation failed: ${error.message}`));
  }
}
```

#### サーバー側ミドルウェア（server/src/middleware.js）

```javascript
function licenseValidationMiddleware(req, res, next) {
  const activationKey = req.headers['x-activation-key'];

  if (!activationKey) {
    // 無料版
    req.licenseInfo = { plan_type: 'free', premium: false };
    return next();
  }

  try {
    // JWT検証
    const decoded = verifyAccessToken(activationKey);

    // ライセンス確認
    const license = getLicenseByActivationKey(activationKey);

    if (!license || !license.is_active) {
      return res.status(403).json({ error: 'License is not active' });
    }

    // ライセンス情報を設定
    req.licenseInfo = {
      license_id: license.license_id,
      user_id: decoded.sub,
      plan_type: decoded.plan,
      client_id: decoded.client_id,
      premium: decoded.plan !== 'free'
    };

    // 最終検証日時を更新
    updateLicenseValidation(license.license_id);

    next();

  } catch (error) {
    console.error('License validation error:', error);
    return res.status(401).json({ error: 'Invalid activation key' });
  }
}
```

## 🔊 フロー3: エコーサービス利用

### 概要

```mermaid
graph LR
    A[クライアント] -->|メッセージ+JWT| B[認証MW]
    B -->|検証OK| C[レートMW]
    C -->|制限OK| D[エコー処理]
    D -->|大文字変換| E[レスポンス]
    E -->|署名| F[署名付きレスポンス]
    F --> A

    style B fill:#e1f5ff
    style C fill:#fff4e1
    style D fill:#ccffcc
```

### 詳細シーケンス

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant Client
    participant Server
    participant Auth MW
    participant Rate MW
    participant Service
    participant Database
    participant Crypto

    User->>Client: メッセージ入力<br/>"Hello, World!"

    Client->>Client: .license ファイルから<br/>activation_key読み込み

    Note over Client,Server: === ステップ1: リクエスト送信 ===

    Client->>Server: POST /api/v1/service/echo<br/>X-Activation-Key: JWT<br/>{message: "Hello, World!"}

    Note over Server,Auth MW: === ステップ2: 認証 ===

    Server->>Auth MW: licenseValidationMiddleware
    Auth MW->>Crypto: verifyAccessToken(JWT)
    Crypto-->>Auth MW: decoded: {plan: 'premium_monthly'}

    Auth MW->>Database: ライセンス確認
    Database-->>Auth MW: license active

    Auth MW->>Server: req.licenseInfo = {plan: 'premium_monthly'}

    Note over Server,Rate MW: === ステップ3: レートリミット ===

    Server->>Rate MW: rateLimitMiddleware
    Rate MW->>Database: 過去1時間のリクエスト数
    Database-->>Rate MW: 125 requests

    Rate MW->>Rate MW: 125 < 1000 ？ → OK

    Rate MW->>Server: X-RateLimit-Remaining: 875

    Note over Server,Service: === ステップ4: サービス処理 ===

    Server->>Service: processEcho(message, plan)

    alt Premium機能
        Service->>Service: message.toUpperCase()
        Service->>Service: "[PREMIUM] " + message
    else Free機能
        Service->>Service: message (そのまま)
    end

    Note over Service,Database: === ステップ5: ログ記録 ===

    Service->>Database: INSERT INTO request_logs<br/>(license_id, endpoint, ...)

    Note over Service: === ステップ6: レスポンス構築 ===

    Service->>Service: {<br/>  original: "Hello, World!",<br/>  echo: "[PREMIUM] HELLO, WORLD!",<br/>  length: 13,<br/>  plan: 'premium_monthly',<br/>  premium_features_used: true<br/>}

    Note over Service,Crypto: === ステップ7: レスポンス署名 ===

    Service->>Crypto: signResponse(data)
    Crypto->>Crypto: ECDSA署名生成
    Crypto-->>Service: {data, signature}

    Service-->>Server: response with signature
    Server-->>Client: ✅ 200 OK<br/>X-RateLimit-Remaining: 875<br/>{echo, signature}

    Note over Client: === ステップ8: 署名検証 ===

    Client->>Client: verifyServerSignature()
    Client->>User: ✅ Echo: [PREMIUM] HELLO, WORLD!<br/>⏱️  Rate Limit: 875/1000 remaining
```

### コードの流れ

#### クライアント側（client/src/client.js）

```javascript
async function useEchoService() {
  const savedLicense = loadLicense();

  const headers = {};
  if (savedLicense && savedLicense.activation_key) {
    headers['X-Activation-Key'] = savedLicense.activation_key;
  }

  const message = readline.question('\nEnter message to echo: ');

  try {
    const response = await axios.post(
      `${SERVER_URL}/api/v1/service/echo`,
      { message },
      { headers }
    );

    console.log(chalk.green('\n✅ Response received:'));
    console.log(`Original: ${response.data.original}`);
    console.log(`Echo: ${chalk.cyan(response.data.echo)}`);
    console.log(`Plan: ${response.data.plan}`);
    console.log(`Premium Features: ${response.data.premium_features_used ? 'Yes' : 'No'}`);

    // レート制限情報
    if (response.headers['x-ratelimit-limit']) {
      const limit = response.headers['x-ratelimit-limit'];
      const remaining = response.headers['x-ratelimit-remaining'];
      console.log(`\n⏱️  Rate Limit: ${remaining}/${limit} remaining`);
    }

  } catch (error) {
    if (error.response && error.response.status === 429) {
      console.error(chalk.red('\n❌ Rate limit exceeded!'));
      console.log(`Retry after: ${error.response.data.retry_after} seconds`);
    } else {
      console.error(chalk.red(`\n❌ Error: ${error.message}`));
    }
  }
}
```

#### サーバー側（server/src/server.js）

```javascript
app.post('/api/v1/service/echo',
  licenseValidationMiddleware,  // 認証
  rateLimitMiddleware,           // レート制限
  async (req, res) => {
    try {
      const { message } = req.body;
      const licenseInfo = req.licenseInfo;

      if (!message) {
        return res.status(400).json({ error: 'Message is required' });
      }

      // メッセージ長制限チェック
      const limits = PLAN_LIMITS[licenseInfo.plan_type] || PLAN_LIMITS.free;
      if (message.length > limits.max_message_length) {
        return res.status(400).json({
          error: `Message too long. Max length: ${limits.max_message_length} chars`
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
      res.status(500).json({ error: 'Internal server error' });
    }
  }
);
```

## 🔍 エラーハンドリング

### エラーケース一覧

```mermaid
graph TB
    A[リクエスト] --> B{認証}

    B -->|失敗| C[401 Unauthorized]
    B -->|成功| D{レート制限}

    D -->|超過| E[429 Too Many Requests]
    D -->|OK| F{バリデーション}

    F -->|失敗| G[400 Bad Request]
    F -->|成功| H{処理}

    H -->|エラー| I[500 Internal Server Error]
    H -->|成功| J[200 OK]

    style C fill:#ffcccc
    style E fill:#ffcccc
    style G fill:#ffcccc
    style I fill:#ffcccc
    style J fill:#ccffcc
```

### 主なエラーレスポンス

#### 1. 認証エラー（401）

```json
{
  "error": "Invalid activation key",
  "code": "INVALID_TOKEN",
  "message": "The provided activation key is invalid or has expired"
}
```

#### 2. レート制限超過（429）

```json
{
  "error": "Rate limit exceeded. Please try again later or upgrade your plan.",
  "limit": 10,
  "window": "1 hour",
  "retry_after": 3540,
  "upgrade_url": "http://localhost:3000/api/v1/license/upgrade"
}
```

#### 3. メッセージ長超過（400）

```json
{
  "error": "Message too long. Max length: 100 chars",
  "current_length": 150,
  "max_length": 100,
  "upgrade_url": "http://localhost:3000/api/v1/license/upgrade"
}
```

## 🧪 統合テスト

### 完全なテストシナリオ

```javascript
// test_complete_flow.js
const axios = require('axios');
const chalk = require('chalk');

const SERVER_URL = 'http://localhost:3000';
let activationKey = null;

async function testCompleteFlow() {
  console.log(chalk.bold.blue('=== 統合テスト開始 ===\n'));

  // テスト1: アクティベーション
  console.log('Test 1: License Activation');
  try {
    const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
      email: 'premium@example.com',
      password: 'password123',
      client_id: 'test-client-001'
    });

    activationKey = response.data.activation_key;
    console.log(chalk.green('✅ Activation successful'));
    console.log(`   Plan: ${response.data.plan_type}`);
  } catch (error) {
    console.log(chalk.red('❌ Activation failed'));
    return;
  }

  // テスト2: 検証
  console.log('\nTest 2: License Validation');
  try {
    const response = await axios.get(`${SERVER_URL}/api/v1/license/validate`, {
      headers: { 'X-Activation-Key': activationKey }
    });

    console.log(chalk.green('✅ Validation successful'));
    console.log(`   Premium: ${response.data.premium}`);
    console.log(`   Limits: ${response.data.limits.max_requests_per_hour} req/hour`);
  } catch (error) {
    console.log(chalk.red('❌ Validation failed'));
  }

  // テスト3: エコーサービス（プレミアム機能）
  console.log('\nTest 3: Echo Service (Premium Features)');
  try {
    const response = await axios.post(
      `${SERVER_URL}/api/v1/service/echo`,
      { message: 'Premium User' },
      { headers: { 'X-Activation-Key': activationKey } }
    );

    console.log(chalk.green('✅ Echo successful'));
    console.log(`   Original: ${response.data.original}`);
    console.log(`   Echo: ${response.data.echo}`);
    console.log(`   Premium Features: ${response.data.premium_features_used}`);

    const remaining = response.headers['x-ratelimit-remaining'];
    const limit = response.headers['x-ratelimit-limit'];
    console.log(`   Rate Limit: ${remaining}/${limit}`);
  } catch (error) {
    console.log(chalk.red('❌ Echo failed'));
  }

  // テスト4: レート制限テスト（無料版）
  console.log('\nTest 4: Rate Limiting (Free Tier)');
  let successCount = 0;
  for (let i = 1; i <= 12; i++) {
    try {
      await axios.post(`${SERVER_URL}/api/v1/service/echo`, {
        message: `Test ${i}`
      });
      successCount++;
    } catch (error) {
      if (error.response && error.response.status === 429) {
        console.log(chalk.yellow(`⚠️  Rate limit hit at request ${i}`));
        break;
      }
    }
  }
  console.log(chalk.green(`✅ Sent ${successCount} requests before limit`));

  console.log(chalk.bold.blue('\n=== 統合テスト完了 ==='));
}

testCompleteFlow();
```

## 🎓 トラブルシューティング

### よくある問題と解決方法

#### 問題1: 署名検証エラー

```
❌ Invalid signature! Response may have been tampered with.
```

**原因:**
- 公開鍵が正しくない
- レスポンスが改ざんされた
- JSON文字列化の順序が異なる

**解決策:**
```bash
# 公開鍵を再コピー
cp server/keys/public_key.pem client/keys/

# サーバー再起動
cd server && npm start
```

#### 問題2: JWT期限切れ

```
❌ Token has expired
```

**原因:**
- トークンの有効期限（365日）が切れた

**解決策:**
```bash
# 再アクティベーション
npm start
# メニューから "1. Activate License"
```

#### 問題3: レート制限超過

```
❌ Rate limit exceeded!
Retry after: 3540 seconds
```

**原因:**
- 1時間あたりのリクエスト数を超過

**解決策:**
```bash
# 待機するか、プレミアムにアップグレード
# または、データベースをリセット
rm server/database.sqlite
cd server && npm start  # データベース再作成
```

## 📊 パフォーマンスと最適化

### レスポンス時間の内訳

```mermaid
graph LR
    A[Total: ~50ms] --> B[JWT検証: 5ms]
    A --> C[DB照会: 10ms]
    A --> D[処理: 2ms]
    A --> E[ECDSA署名: 8ms]
    A --> F[ネットワーク: 25ms]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ffcccc
    style E fill:#fff4e1
```

### 最適化のポイント

1. **データベースインデックス**: 高速な照会
2. **接続プーリング**: データベース接続の再利用
3. **キャッシング**: JWT検証結果のキャッシュ
4. **非同期処理**: ログ記録を非同期化

## ✅ チェックポイント

この章を終えて、以下を確認してください：

- [ ] アクティベーションフローを完全に理解した
- [ ] 検証フローを完全に理解した
- [ ] エコーサービスフローを完全に理解した
- [ ] エラーハンドリングを把握した
- [ ] 統合テストを実行できた

## 🎯 次のステップ

おめでとうございます！チュートリアルを完了しました！

次は、より詳細な実装ドキュメントを参照してください：

### サーバー実装
- [サーバー概要](../server/overview.md)
- [データベース設計](../server/database.md)
- [暗号化モジュール](../server/crypto.md)

### クライアント実装
- [クライアント概要](../client/overview.md)
- [ライセンス管理](../client/license-management.md)
- [署名検証](../client/signature-verification.md)

### セキュリティ
- [セキュリティベストプラクティス](../security/best-practices.md)
- [脆弱性対策](../security/vulnerability-protection.md)

---

**質問や問題があれば、[Issue](https://github.com/your-repo/issues)を作成してください。**
