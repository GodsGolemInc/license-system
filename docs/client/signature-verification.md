# 🔏 署名検証

## 📖 このドキュメントについて

クライアント側のECDSA署名検証、改ざん検知、セキュリティ実装の詳細を説明します。

## 🎯 署名検証の目的

```mermaid
graph TB
    A[署名検証] --> B[改ざん検知]
    A --> C[送信元確認]
    A --> D[完全性保証]

    B --> E[データ変更の検出]
    C --> F[サーバー正当性確認]
    D --> G[中間者攻撃防止]

    style A fill:#e1f5ff
    style B fill:#ffe1e1
    style C fill:#fff4e1
    style D fill:#ccffcc
```

### なぜ署名検証が必要か？

**問題: 署名なしの通信**
```mermaid
sequenceDiagram
    participant Client
    participant Attacker
    participant Server

    Client->>Server: ライセンス認証リクエスト
    Server->>Client: plan: premium_monthly

    Note over Attacker: 通信を傍受
    Attacker->>Attacker: データ改ざん<br/>premium → free
    Attacker->>Client: 改ざんされたデータ

    Note over Client: ❌ 気づかずに<br/>改ざんデータを使用
```

**解決: 署名検証**
```mermaid
sequenceDiagram
    participant Client
    participant Attacker
    participant Server

    Client->>Server: ライセンス認証リクエスト
    Server->>Server: 秘密鍵で署名
    Server->>Client: データ + 署名

    Note over Attacker: 通信を傍受
    Attacker->>Attacker: データ改ざん<br/>premium → free
    Attacker->>Client: 改ざんデータ + 古い署名

    Client->>Client: 公開鍵で署名検証
    Note over Client: ✅ 署名無効！<br/>改ざんを検知して拒否
```

## 🔐 ECDSA署名検証の仕組み

### 検証フロー

```mermaid
sequenceDiagram
    autonumber
    participant Response as Server Response
    participant Extract as 署名抽出
    participant JSON as JSON化
    participant Verify as ECDSA検証
    participant Key as 公開鍵

    Response->>Extract: {data, signature}
    Extract->>Extract: 署名を分離

    Extract->>JSON: データ部分のみ
    JSON->>JSON: JSON.stringify()

    JSON->>Verify: JSONメッセージ
    Extract->>Verify: 署名（Base64）
    Key->>Verify: 公開鍵

    Verify->>Verify: ECDSA P-256検証<br/>SHA-256(message) + signature + publicKey

    alt 検証成功
        Verify-->>Response: ✅ Valid
    else 検証失敗
        Verify-->>Response: ❌ Invalid (改ざん検知)
    end
```

## 💻 実装

### 公開鍵の読み込み

```javascript
// client/src/license.js
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const chalk = require('chalk');

// 公開鍵のパス
const PUBLIC_KEY_PATH = path.join(__dirname, '../keys/public_key.pem');

// 公開鍵の読み込み
let publicKey;
try {
  publicKey = fs.readFileSync(PUBLIC_KEY_PATH, 'utf8');
  console.log(chalk.green('✅ ECDSA P-256 public key loaded'));
} catch (error) {
  console.error(chalk.red('❌ Failed to load public key:'), error.message);
  throw new Error('Public key is required for signature verification');
}

module.exports = { publicKey };
```

### 署名検証関数

```javascript
/**
 * サーバーレスポンスの署名を検証
 * @param {Object} response - サーバーからのレスポンス
 * @returns {boolean} 検証結果
 * @throws {Error} 署名が無効な場合
 */
function verifyServerSignature(response) {
  // ステップ1: 署名の存在確認
  const { signature, ...dataWithoutSignature } = response;

  if (!signature) {
    throw new Error('No signature found in response');
  }

  // ステップ2: データ部分のみをJSON文字列化
  // 重要: キーの順序を保持するため、元のオブジェクトの順序を使用
  const message = JSON.stringify(dataWithoutSignature);

  // ステップ3: SHA-256ハッシュ計算のための検証オブジェクト作成
  const verify = crypto.createVerify('SHA256');

  // ステップ4: メッセージをハッシュ化
  verify.update(message);
  verify.end();

  // ステップ5: 公開鍵でECDSA署名検証
  const isValid = verify.verify(publicKey, signature, 'base64');

  // ステップ6: 検証失敗時はエラー
  if (!isValid) {
    throw new Error('Invalid signature! Response may have been tampered with.');
  }

  return true;
}

module.exports = { verifyServerSignature };
```

### 使用例

```javascript
// ライセンスアクティベーション時
async function activateLicense() {
  try {
    const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
      email,
      password,
      client_id: CLIENT_ID
    });

    // 署名検証
    verifyServerSignature(response.data);
    console.log(chalk.green('✅ Signature verified'));

    // 署名が有効なのでデータを信頼できる
    saveLicense(response.data.activation_key, response.data);

  } catch (error) {
    if (error.message.includes('signature')) {
      console.error(chalk.red('❌ Response signature invalid!'));
      console.log('The response may have been tampered with.');
    }
  }
}
```

## 🔍 署名検証のテストケース

### 正常なレスポンス

```javascript
// test/signature-verification.test.js
const { verifyServerSignature } = require('../src/license');

describe('Signature Verification', () => {
  test('should verify valid signature', () => {
    // サーバーから受信した正常なレスポンス
    const response = {
      status: 'activated',
      license_id: '550e8400-e29b-41d4-a716-446655440000',
      plan_type: 'premium_monthly',
      signature: 'MEUCIQDz7M...'  // 有効な署名
    };

    // 検証成功を期待
    expect(() => verifyServerSignature(response)).not.toThrow();
  });
});
```

### データ改ざんの検知

```javascript
test('should detect tampered data', () => {
  // 元のレスポンス
  const response = {
    status: 'activated',
    plan_type: 'premium_monthly',
    signature: 'MEUCIQDz7M...'  // 元の署名
  };

  // データを改ざん
  response.plan_type = 'enterprise';  // premium → enterprise

  // 検証失敗を期待
  expect(() => verifyServerSignature(response))
    .toThrow('Invalid signature');
});
```

### 署名の偽造検知

```javascript
test('should detect forged signature', () => {
  const response = {
    status: 'activated',
    plan_type: 'premium_monthly',
    signature: 'FAKE_SIGNATURE_HERE'  // 偽の署名
  };

  // 検証失敗を期待
  expect(() => verifyServerSignature(response))
    .toThrow('Invalid signature');
});
```

### 署名なしレスポンス

```javascript
test('should reject response without signature', () => {
  const response = {
    status: 'activated',
    plan_type: 'premium_monthly'
    // signature フィールドなし
  };

  // 検証失敗を期待
  expect(() => verifyServerSignature(response))
    .toThrow('No signature found');
});
```

## 🛡️ セキュリティ考慮事項

### JSON文字列化の注意点

```javascript
/**
 * 署名検証時のJSON文字列化
 *
 * 重要: サーバー側とクライアント側で同じJSON文字列を生成する必要がある
 */

// ❌ 問題のあるコード
const message1 = JSON.stringify({ b: 2, a: 1 });  // {"b":2,"a":1}
const message2 = JSON.stringify({ a: 1, b: 2 });  // {"a":1,"b":2}
// キーの順序が異なるため、署名が一致しない

// ✅ 解決策: サーバーからのレスポンスをそのまま使用
// サーバー側がキーの順序を制御し、クライアント側はそれを保持
const { signature, ...dataWithoutSignature } = response;
const message = JSON.stringify(dataWithoutSignature);
```

### タイミング攻撃対策

```javascript
/**
 * 定時間比較を使用した署名検証
 * （Node.js crypto.timingSafeEqualは同じ長さのBufferが必要なため、
 *  verify()メソッドを使用する方が安全）
 */
function verifyServerSignatureTimingSafe(response) {
  const { signature, ...dataWithoutSignature } = response;

  if (!signature) {
    throw new Error('No signature found in response');
  }

  const message = JSON.stringify(dataWithoutSignature);
  const verify = crypto.createVerify('SHA256');
  verify.update(message);
  verify.end();

  // crypto.verify()は内部で定時間比較を行う
  const isValid = verify.verify(publicKey, signature, 'base64');

  if (!isValid) {
    throw new Error('Invalid signature! Response may have been tampered with.');
  }

  return true;
}
```

### 公開鍵の完全性確認

```javascript
/**
 * 公開鍵のハッシュを確認（Optional）
 */
function verifyPublicKeyIntegrity() {
  const publicKeyContent = fs.readFileSync(PUBLIC_KEY_PATH, 'utf8');

  // 期待されるSHA-256ハッシュ（サーバー管理者から提供）
  const expectedHash = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';

  // 実際のハッシュ計算
  const actualHash = crypto.createHash('sha256')
    .update(publicKeyContent)
    .digest('hex');

  if (actualHash !== expectedHash) {
    throw new Error('Public key integrity check failed! Key may have been tampered with.');
  }

  console.log(chalk.green('✅ Public key integrity verified'));
  return true;
}

module.exports = { verifyPublicKeyIntegrity };
```

## 🧪 統合テスト

### 実際のサーバーとの通信テスト

```javascript
// test/integration/signature.test.js
const axios = require('axios');
const { verifyServerSignature } = require('../../src/license');

describe('Signature Verification Integration', () => {
  const SERVER_URL = 'http://localhost:3000';

  test('should verify real server response', async () => {
    // 実際のサーバーへリクエスト
    const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
      email: 'premium@example.com',
      password: 'password123',
      client_id: 'test-client-001'
    });

    // 署名検証
    expect(() => verifyServerSignature(response.data)).not.toThrow();
  });

  test('should detect tampered server response', async () => {
    const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
      email: 'premium@example.com',
      password: 'password123',
      client_id: 'test-client-001'
    });

    // データを改ざん
    response.data.plan_type = 'enterprise';

    // 検証失敗を期待
    expect(() => verifyServerSignature(response.data))
      .toThrow('Invalid signature');
  });
});
```

## 🔧 デバッグ

### 署名検証のデバッグ出力

```javascript
/**
 * デバッグ用の詳細な署名検証
 */
function verifyServerSignatureDebug(response) {
  console.log(chalk.blue('\n🔍 Signature Verification Debug'));
  console.log('='.repeat(60));

  // ステップ1: 署名の存在確認
  const { signature, ...dataWithoutSignature } = response;

  console.log('1. Signature present:', signature ? chalk.green('✓') : chalk.red('✗'));
  if (!signature) {
    throw new Error('No signature found in response');
  }

  console.log('2. Signature (truncated):', signature.substring(0, 20) + '...');

  // ステップ2: データのJSON化
  const message = JSON.stringify(dataWithoutSignature);
  console.log('3. Message to verify:');
  console.log('  ', message.substring(0, 100) + '...');
  console.log('   Length:', message.length, 'bytes');

  // ステップ3: SHA-256ハッシュ計算
  const messageHash = crypto.createHash('sha256').update(message).digest('hex');
  console.log('4. Message SHA-256 hash:');
  console.log('  ', messageHash);

  // ステップ4: 署名検証
  const verify = crypto.createVerify('SHA256');
  verify.update(message);
  verify.end();

  const isValid = verify.verify(publicKey, signature, 'base64');

  console.log('5. Verification result:', isValid ? chalk.green('✅ Valid') : chalk.red('❌ Invalid'));
  console.log('='.repeat(60) + '\n');

  if (!isValid) {
    throw new Error('Invalid signature! Response may have been tampered with.');
  }

  return true;
}

module.exports = { verifyServerSignatureDebug };
```

### 使用例

```bash
# デバッグモード有効化
DEBUG=signature npm start
```

**出力例:**
```
🔍 Signature Verification Debug
============================================================
1. Signature present: ✓
2. Signature (truncated): MEUCIQDz7M...
3. Message to verify:
   {"status":"activated","license_id":"550e8400-e29b-41d4-a716-446655440000","plan_type":"premium_monthly"}...
   Length: 234 bytes
4. Message SHA-256 hash:
   a1b2c3d4e5f6...
5. Verification result: ✅ Valid
============================================================
```

## 📊 パフォーマンス

### 署名検証のオーバーヘッド

| 操作 | 時間 | 説明 |
|-----|------|------|
| JSON文字列化 | ~0.5ms | データのシリアライズ |
| SHA-256ハッシュ | ~1ms | メッセージハッシュ計算 |
| ECDSA検証 | ~8ms | P-256署名検証 |
| **合計** | **~10ms** | 総検証時間 |

### 最適化戦略

```javascript
/**
 * 署名検証のキャッシュ
 * 同じレスポンスを複数回検証しないようにする
 */
const verificationCache = new Map();

function verifyServerSignatureCached(response) {
  const cacheKey = JSON.stringify(response);

  // キャッシュチェック
  if (verificationCache.has(cacheKey)) {
    console.log(chalk.blue('ℹ️  Using cached verification result'));
    return verificationCache.get(cacheKey);
  }

  // 検証実行
  const result = verifyServerSignature(response);

  // キャッシュに保存（最大1000エントリ）
  if (verificationCache.size >= 1000) {
    const firstKey = verificationCache.keys().next().value;
    verificationCache.delete(firstKey);
  }
  verificationCache.set(cacheKey, result);

  return result;
}

module.exports = { verifyServerSignatureCached };
```

## 🚨 エラーメッセージ

### ユーザーフレンドリーなエラー表示

```javascript
/**
 * 署名検証エラーのハンドリング
 */
function handleSignatureError(error) {
  console.error(chalk.red('\n❌ Signature Verification Failed'));
  console.log('='.repeat(60));

  if (error.message.includes('No signature')) {
    console.log('The server response does not contain a signature.');
    console.log('This might indicate:');
    console.log('  • Server configuration error');
    console.log('  • Outdated server version');
    console.log('  • Network proxy removing the signature');
  } else if (error.message.includes('Invalid signature')) {
    console.log('The signature verification failed.');
    console.log('This might indicate:');
    console.log('  • Response was tampered with (Man-in-the-Middle attack)');
    console.log('  • Incorrect public key');
    console.log('  • Server/Client clock skew');
  } else {
    console.log('An unexpected error occurred during signature verification.');
    console.log('Error:', error.message);
  }

  console.log('\n⚠️  For security reasons, this response will be rejected.');
  console.log('='.repeat(60) + '\n');
}

module.exports = { handleSignatureError };
```

## 🔗 関連ドキュメント

- [クライアント概要](./overview.md) - システムアーキテクチャ
- [ライセンス管理](./license-management.md) - ライセンス操作
- [暗号化モジュール](../server/crypto.md) - サーバー側の署名生成

---

**次のステップ**: [エラーハンドリング](./error-handling.md)を読んで、エラー処理の全体像を理解しましょう。
