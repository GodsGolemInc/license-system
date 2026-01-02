# 📄 ライセンス管理

## 📖 このドキュメントについて

クライアント側のライセンス管理機能、ファイル操作、状態管理の詳細を説明します。

## 🎯 ライセンス管理の役割

```mermaid
graph TB
    A[License Management] --> B[Activation]
    A --> C[Validation]
    A --> D[Storage]
    A --> E[Display]

    B --> F[アクティベーション処理]
    C --> G[検証処理]
    D --> H[ファイル保存/読み込み]
    E --> I[情報表示]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ccffcc
    style D fill:#ffe1e1
    style E fill:#f0f0f0
```

## 🔐 ライセンスアクティベーション

### 概要

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant Client
    participant Server
    participant FileSystem

    User->>Client: email/password入力
    Client->>Client: バリデーション

    Client->>Server: POST /activate<br/>{email, password, client_id}

    alt 認証失敗
        Server-->>User: ❌ 401 Invalid credentials
    else 認証成功
        Server-->>Client: {activation_key, license_data, signature}

        Client->>Client: verifyServerSignature()

        alt 署名無効
            Client-->>User: ❌ Invalid signature!
        else 署名有効
            Client->>FileSystem: saveLicense()
            FileSystem-->>Client: ✅ Saved
            Client-->>User: ✅ License activated!
        end
    end
```

### 実装

```javascript
// client/src/client.js
const axios = require('axios');
const readline = require('readline-sync');
const chalk = require('chalk');
const { verifyServerSignature, saveLicense, displayLicenseInfo } = require('./license');

const SERVER_URL = process.env.LICENSE_SERVER_URL || 'http://localhost:3000';
const CLIENT_ID = process.env.CLIENT_ID || 'demo-client-001';

/**
 * ライセンスアクティベーション
 */
async function activateLicense() {
  console.log(chalk.blue('\n🔐 License Activation'));
  console.log('='.repeat(60));

  // ステップ1: ユーザー入力
  const email = readline.question('Email: ');
  const password = readline.question('Password: ', { hideEchoBack: true });

  // ステップ2: 入力バリデーション
  if (!email || !password) {
    console.error(chalk.red('❌ Email and password are required'));
    return;
  }

  if (!validateEmail(email)) {
    console.error(chalk.red('❌ Invalid email format'));
    return;
  }

  console.log('\n⏳ Activating license...');

  try {
    // ステップ3: サーバーへリクエスト
    const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
      email,
      password,
      client_id: CLIENT_ID
    });

    // ステップ4: 署名検証
    verifyServerSignature(response.data);
    console.log(chalk.green('✅ Signature verified'));

    // ステップ5: ライセンス保存
    saveLicense(response.data.activation_key, response.data);

    // ステップ6: 成功メッセージ
    console.log(chalk.green('\n✅ License activated successfully!'));
    displayLicenseInfo(response.data);

  } catch (error) {
    handleActivationError(error);
  }
}

/**
 * メールアドレスバリデーション
 */
function validateEmail(email) {
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  return emailRegex.test(email);
}

/**
 * アクティベーションエラーハンドリング
 */
function handleActivationError(error) {
  if (error.response) {
    const status = error.response.status;
    const data = error.response.data;

    switch (status) {
      case 400:
        console.error(chalk.red(`\n❌ Validation error: ${data.error}`));
        break;
      case 401:
        console.error(chalk.red('\n❌ Invalid credentials'));
        console.log('Please check your email and password.');
        break;
      case 403:
        console.error(chalk.red('\n❌ No active subscription'));
        console.log('Please subscribe to a plan first.');
        break;
      default:
        console.error(chalk.red(`\n❌ Activation failed: ${data.error || error.message}`));
    }
  } else if (error.code === 'ECONNREFUSED') {
    console.error(chalk.red('\n❌ Cannot connect to server'));
    console.log('Please check if the server is running.');
  } else {
    console.error(chalk.red(`\n❌ Network error: ${error.message}`));
  }
}

module.exports = { activateLicense };
```

## ✅ ライセンス検証

### 実装

```javascript
/**
 * ライセンス検証
 */
async function validateLicense() {
  console.log(chalk.blue('\n🔍 License Validation'));
  console.log('='.repeat(60));

  // ステップ1: ライセンスファイル読み込み
  const savedLicense = loadLicense();

  const headers = {};
  if (savedLicense && savedLicense.activation_key) {
    headers['X-Activation-Key'] = savedLicense.activation_key;
    console.log('🔑 Using saved activation key');
  } else {
    console.log('ℹ️  No activation key found (free tier mode)');
  }

  try {
    // ステップ2: サーバーへリクエスト
    const response = await axios.get(`${SERVER_URL}/api/v1/license/validate`, { headers });

    // ステップ3: 署名検証
    verifyServerSignature(response.data);
    console.log(chalk.green('✅ Signature verified'));

    // ステップ4: 結果表示
    console.log(chalk.green('\n✅ License is valid'));

    displayValidationResult(response.data);

  } catch (error) {
    handleValidationError(error);
  }
}

/**
 * 検証結果表示
 */
function displayValidationResult(data) {
  console.log('\n' + '='.repeat(60));
  console.log('📊 License Details');
  console.log('='.repeat(60));
  console.log(`Status: ${data.status}`);
  console.log(`Premium: ${data.premium ? chalk.green('Yes') : chalk.yellow('No')}`);
  console.log(`Plan: ${data.plan_type}`);

  console.log('\n📏 Limits:');
  console.log(`  Max Requests/Hour: ${data.limits.max_requests_per_hour || 'Unlimited'}`);
  console.log(`  Max Message Length: ${data.limits.max_message_length} chars`);

  console.log('\n✨ Features:');
  for (const [feature, enabled] of Object.entries(data.features)) {
    const status = enabled ? chalk.green('✓') : chalk.red('✗');
    console.log(`  ${status} ${feature}`);
  }

  if (data.upgrade_url) {
    console.log(chalk.yellow(`\n⬆️  Upgrade: ${data.upgrade_url}`));
  }

  console.log('='.repeat(60) + '\n');
}

module.exports = { validateLicense };
```

## 📊 ライセンス状態確認

### 実装

```javascript
/**
 * ライセンス状態確認
 */
async function checkStatus() {
  console.log(chalk.blue('\n📋 License Status'));
  console.log('='.repeat(60));

  // ステップ1: ライセンスファイル読み込み
  const savedLicense = loadLicense();

  if (!savedLicense || !savedLicense.activation_key) {
    console.log(chalk.yellow('⚠️  No active license found'));
    console.log('ℹ️  Run "npm run activate" to activate a license\n');
    return;
  }

  const headers = {
    'X-Activation-Key': savedLicense.activation_key
  };

  try {
    // ステップ2: サーバーへリクエスト
    const response = await axios.get(`${SERVER_URL}/api/v1/license/status`, { headers });

    // ステップ3: 署名検証
    verifyServerSignature(response.data);

    // ステップ4: 詳細情報表示
    displayLicenseInfo(response.data);

  } catch (error) {
    if (error.response) {
      console.error(chalk.red(`❌ ${error.response.data.error || error.message}\n`));
    } else {
      console.error(chalk.red(`❌ Network error: ${error.message}\n`));
    }
  }
}

module.exports = { checkStatus };
```

## 💾 ライセンスファイル管理

### ファイル構造

```json
{
  "activation_key": "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...",
  "license_data": {
    "status": "activated",
    "license_id": "550e8400-e29b-41d4-a716-446655440000",
    "plan_type": "premium_monthly",
    "expires_at": "2025-12-31T23:59:59.000Z"
  },
  "saved_at": "2025-01-13T18:00:00.000Z"
}
```

### 保存処理

```javascript
// client/src/license.js
const fs = require('fs');
const path = require('path');
const chalk = require('chalk');

const LICENSE_FILE = path.join(__dirname, '../.license');

/**
 * ライセンスをファイルに保存
 * @param {string} activationKey - JWTトークン
 * @param {Object} licenseData - ライセンス情報
 */
function saveLicense(activationKey, licenseData) {
  try {
    const licenseInfo = {
      activation_key: activationKey,
      license_data: {
        status: licenseData.status,
        license_id: licenseData.license_id,
        plan_type: licenseData.plan_type,
        expires_at: licenseData.expires_at
      },
      saved_at: new Date().toISOString()
    };

    // JSON形式で保存
    fs.writeFileSync(
      LICENSE_FILE,
      JSON.stringify(licenseInfo, null, 2),
      'utf8'
    );

    // パーミッション設定（Unix系のみ）
    if (process.platform !== 'win32') {
      fs.chmodSync(LICENSE_FILE, 0o600);  // 所有者のみ読み書き可能
    }

    console.log(chalk.green(`💾 License saved to: ${LICENSE_FILE}`));

  } catch (error) {
    console.error(chalk.red('Failed to save license:'), error.message);
    throw error;
  }
}

module.exports = { saveLicense };
```

### 読み込み処理

```javascript
/**
 * ライセンスファイルを読み込み
 * @returns {Object|null} ライセンス情報（存在しない場合はnull）
 */
function loadLicense() {
  try {
    if (!fs.existsSync(LICENSE_FILE)) {
      return null;
    }

    const content = fs.readFileSync(LICENSE_FILE, 'utf8');
    const license = JSON.parse(content);

    // 基本的なバリデーション
    if (!license.activation_key) {
      console.warn(chalk.yellow('⚠️  Invalid license file format'));
      return null;
    }

    return license;

  } catch (error) {
    console.error(chalk.red('Failed to load license:'), error.message);
    return null;
  }
}

module.exports = { loadLicense };
```

### 削除処理

```javascript
/**
 * ライセンスファイルを削除
 */
function deleteLicense() {
  try {
    if (fs.existsSync(LICENSE_FILE)) {
      fs.unlinkSync(LICENSE_FILE);
      console.log(chalk.green('💾 License file deleted'));
    } else {
      console.log(chalk.yellow('ℹ️  No license file found'));
    }

  } catch (error) {
    console.error(chalk.red('Failed to delete license:'), error.message);
    throw error;
  }
}

module.exports = { deleteLicense };
```

## 🗑️ ライセンス無効化

### 実装

```javascript
/**
 * ライセンス無効化
 */
async function deactivateLicense() {
  console.log(chalk.blue('\n🗑️  License Deactivation'));
  console.log('='.repeat(60));

  // ステップ1: ライセンスファイル読み込み
  const savedLicense = loadLicense();

  if (!savedLicense || !savedLicense.activation_key) {
    console.log(chalk.yellow('⚠️  No active license found\n'));
    return;
  }

  // ステップ2: 確認
  const confirm = readline.question(
    chalk.yellow('\n⚠️  Are you sure you want to deactivate? (yes/no): ')
  );

  if (confirm.toLowerCase() !== 'yes') {
    console.log('Deactivation cancelled.\n');
    return;
  }

  const headers = {
    'X-Activation-Key': savedLicense.activation_key
  };

  try {
    // ステップ3: サーバーへリクエスト
    const response = await axios.post(
      `${SERVER_URL}/api/v1/license/deactivate`,
      { reason: 'User requested deactivation' },
      { headers }
    );

    // ステップ4: 署名検証
    verifyServerSignature(response.data);

    // ステップ5: ローカルファイル削除
    deleteLicense();

    // ステップ6: 成功メッセージ
    console.log(chalk.green('\n✅ License deactivated successfully!\n'));

  } catch (error) {
    if (error.response) {
      console.error(chalk.red(`\n❌ Deactivation failed: ${error.response.data.error}\n`));
    } else {
      console.error(chalk.red(`\n❌ Network error: ${error.message}\n`));
    }
  }
}

module.exports = { deactivateLicense };
```

## 📺 情報表示

### ライセンス情報表示

```javascript
/**
 * ライセンス情報を表示
 * @param {Object} licenseData - ライセンス情報
 */
function displayLicenseInfo(licenseData) {
  console.log('\n' + '='.repeat(60));
  console.log('📜 License Information');
  console.log('='.repeat(60));

  if (licenseData.status) {
    const statusColor = licenseData.status === 'activated' ? 'green' : 'yellow';
    console.log(`Status: ${chalk[statusColor](licenseData.status)}`);
  }

  if (licenseData.plan_type) {
    const planColor = licenseData.plan_type === 'free' ? 'yellow' : 'green';
    console.log(`Plan: ${chalk[planColor](licenseData.plan_type)}`);
  }

  if (licenseData.license_id) {
    console.log(`License ID: ${licenseData.license_id}`);
  }

  if (licenseData.activated_at) {
    console.log(`Activated: ${formatDate(licenseData.activated_at)}`);
  }

  if (licenseData.expires_at) {
    const expiresAt = new Date(licenseData.expires_at);
    const daysRemaining = Math.ceil((expiresAt - new Date()) / (1000 * 60 * 60 * 24));

    console.log(`Expires: ${formatDate(licenseData.expires_at)}`);

    if (daysRemaining > 0) {
      const color = daysRemaining < 30 ? 'yellow' : 'green';
      console.log(chalk[color](`  (${daysRemaining} days remaining)`));
    } else {
      console.log(chalk.red('  (Expired)'));
    }
  }

  if (licenseData.validation_count !== undefined) {
    console.log(`Validations: ${licenseData.validation_count} times`);
  }

  if (licenseData.last_validated) {
    console.log(`Last Validated: ${formatDate(licenseData.last_validated)}`);
  }

  console.log('='.repeat(60) + '\n');
}

/**
 * 日時フォーマット
 */
function formatDate(dateString) {
  const date = new Date(dateString);
  return date.toLocaleString('ja-JP', {
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit'
  });
}

module.exports = { displayLicenseInfo };
```

## 🔄 ライセンス更新フロー

### 期限切れ検知

```javascript
/**
 * ライセンス期限確認
 * @param {Object} license - ライセンス情報
 * @returns {Object} 期限状態
 */
function checkLicenseExpiration(license) {
  if (!license || !license.license_data) {
    return { expired: false, daysRemaining: null };
  }

  const expiresAt = license.license_data.expires_at;
  if (!expiresAt) {
    return { expired: false, daysRemaining: null };  // 無期限
  }

  const expirationDate = new Date(expiresAt);
  const now = new Date();
  const daysRemaining = Math.ceil((expirationDate - now) / (1000 * 60 * 60 * 24));

  return {
    expired: daysRemaining <= 0,
    daysRemaining: daysRemaining,
    warning: daysRemaining > 0 && daysRemaining <= 30
  };
}

/**
 * 期限切れ警告表示
 */
function displayExpirationWarning(license) {
  const status = checkLicenseExpiration(license);

  if (status.expired) {
    console.log(chalk.red('\n⚠️  Your license has expired!'));
    console.log('Please renew your subscription.\n');
    return true;
  }

  if (status.warning) {
    console.log(chalk.yellow(`\n⚠️  Your license will expire in ${status.daysRemaining} days`));
    console.log('Please consider renewing your subscription.\n');
  }

  return false;
}

module.exports = { checkLicenseExpiration, displayExpirationWarning };
```

## 🔐 セキュリティ考慮事項

### ライセンスファイルの保護

```javascript
/**
 * ライセンスファイルのセキュリティチェック
 */
function validateLicenseFileSecurity() {
  if (!fs.existsSync(LICENSE_FILE)) {
    return true;  // ファイルが存在しない場合は問題なし
  }

  // Unix系: パーミッションチェック
  if (process.platform !== 'win32') {
    const stats = fs.statSync(LICENSE_FILE);
    const mode = stats.mode & parseInt('777', 8);

    // 所有者のみ読み書き可能（600）であるべき
    if (mode !== parseInt('600', 8)) {
      console.warn(chalk.yellow('⚠️  License file has insecure permissions'));
      console.log('Fixing permissions...');

      try {
        fs.chmodSync(LICENSE_FILE, 0o600);
        console.log(chalk.green('✅ Permissions fixed'));
      } catch (error) {
        console.error(chalk.red('Failed to fix permissions:'), error.message);
        return false;
      }
    }
  }

  return true;
}

module.exports = { validateLicenseFileSecurity };
```

### 機密情報の扱い

```javascript
/**
 * パスワード入力（エコーバック無効）
 */
function readPasswordSecurely() {
  const password = readline.question('Password: ', {
    hideEchoBack: true,      // パスワードを非表示
    mask: ''                 // マスク文字なし
  });

  // メモリから即座にクリア（ガベージコレクション促進）
  if (global.gc) {
    global.gc();
  }

  return password;
}

/**
 * トークンのマスク表示
 */
function maskToken(token) {
  if (!token || token.length < 20) {
    return '***';
  }

  return `${token.substring(0, 10)}...${token.substring(token.length - 10)}`;
}

module.exports = { readPasswordSecurely, maskToken };
```

## 🧪 テストケース

### ライセンス管理テスト

```javascript
// test/license-management.test.js
const { saveLicense, loadLicense, deleteLicense } = require('../src/license');
const fs = require('fs');

describe('License Management', () => {
  const testLicensePath = './.license.test';
  const LICENSE_FILE = testLicensePath;

  afterEach(() => {
    if (fs.existsSync(testLicensePath)) {
      fs.unlinkSync(testLicensePath);
    }
  });

  test('should save license to file', () => {
    const activationKey = 'eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...';
    const licenseData = {
      status: 'activated',
      license_id: '550e8400-e29b-41d4-a716-446655440000',
      plan_type: 'premium_monthly',
      expires_at: '2025-12-31T23:59:59.000Z'
    };

    saveLicense(activationKey, licenseData);

    expect(fs.existsSync(testLicensePath)).toBe(true);
  });

  test('should load saved license', () => {
    const activationKey = 'eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...';
    const licenseData = {
      status: 'activated',
      plan_type: 'premium_monthly'
    };

    saveLicense(activationKey, licenseData);
    const loaded = loadLicense();

    expect(loaded.activation_key).toBe(activationKey);
    expect(loaded.license_data.plan_type).toBe('premium_monthly');
  });

  test('should return null for non-existent license', () => {
    const loaded = loadLicense();
    expect(loaded).toBeNull();
  });

  test('should delete license file', () => {
    const activationKey = 'test-key';
    const licenseData = { status: 'activated' };

    saveLicense(activationKey, licenseData);
    expect(fs.existsSync(testLicensePath)).toBe(true);

    deleteLicense();
    expect(fs.existsSync(testLicensePath)).toBe(false);
  });
});
```

## 🔗 関連ドキュメント

- [クライアント概要](./overview.md) - システムアーキテクチャ
- [署名検証](./signature-verification.md) - ECDSA署名検証
- [エラーハンドリング](./error-handling.md) - エラー処理パターン

---

**次のステップ**: [署名検証](./signature-verification.md)を読んで、セキュリティ実装を理解しましょう。
