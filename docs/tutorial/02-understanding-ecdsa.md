# 🔐 チュートリアル02: ECDSA署名を理解する

## 📖 この章で学ぶこと

- 公開鍵暗号の基本概念
- ECDSA P-256の仕組み
- 署名と検証の実践
- なぜRSAより効率的なのか
- 実際のコード例で理解を深める

## 🎯 なぜ署名が必要なのか？

### 問題: 通信の改ざん

```mermaid
sequenceDiagram
    participant Client
    participant Attacker
    participant Server

    Client->>Server: ライセンス認証リクエスト
    Server->>Client: ライセンスデータ

    Note over Attacker: 通信を傍受！
    Attacker->>Attacker: データを改ざん<br/>plan: free → premium
    Attacker->>Client: 改ざんされたデータ

    Note over Client: ❌ 偽のプレミアムライセンス<br/>で動作してしまう！
```

**問題点:**
- サーバーからの正規レスポンスかどうか検証できない
- 中間者攻撃でデータが改ざんされる可能性
- 無料版ユーザーがプレミアム機能を不正に使えてしまう

### 解決策: デジタル署名

```mermaid
sequenceDiagram
    participant Client
    participant Attacker
    participant Server

    Client->>Server: ライセンス認証リクエスト
    Server->>Server: 秘密鍵で署名生成
    Server->>Client: ライセンスデータ + 署名

    Note over Attacker: 通信を傍受！
    Attacker->>Attacker: データを改ざん<br/>plan: free → premium
    Attacker->>Client: 改ざんされたデータ<br/>+ 古い署名

    Client->>Client: 公開鍵で署名検証
    Note over Client: ✅ 署名が無効！<br/>改ざんを検知して拒否
```

**メリット:**
- サーバーの秘密鍵でしか署名を生成できない
- クライアントは公開鍵で改ざんを検知できる
- 中間者攻撃を防止

## 🔑 公開鍵暗号とは？

### 基本概念

```mermaid
graph LR
    A[秘密鍵<br/>Private Key] -->|署名生成| B[署名<br/>Signature]
    C[公開鍵<br/>Public Key] -->|署名検証| B

    style A fill:#ffcccc
    style C fill:#ccffcc
    style B fill:#cce5ff
```

**2つの鍵の役割:**

| 鍵の種類 | 保有者 | 用途 | 公開 |
|---------|--------|------|------|
| **秘密鍵** | サーバーのみ | 署名生成 | ❌ 絶対に秘密 |
| **公開鍵** | 誰でも | 署名検証 | ✅ 配布OK |

### 重要な特性

1. **一方向性**: 公開鍵から秘密鍵を逆算することは不可能
2. **改ざん検知**: データが1ビットでも変わると署名検証が失敗
3. **否認防止**: 秘密鍵の所有者しか署名を生成できない

## 📐 ECDSA P-256 の仕組み

### ECDSAとは？

**Elliptic Curve Digital Signature Algorithm（楕円曲線デジタル署名アルゴリズム）**

```mermaid
graph TB
    A[ECDSA P-256] --> B[楕円曲線]
    A --> C[デジタル署名]

    B --> D[prime256v1]
    B --> E[256ビット]

    C --> F[SHA-256ハッシュ]
    C --> G[署名生成]
    C --> H[署名検証]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#f0f0f0
```

**P-256の特徴:**

- **曲線名**: prime256v1（NIST推奨）
- **鍵サイズ**: 256ビット
- **セキュリティ強度**: RSA 3072ビット相当
- **署名サイズ**: 約64バイト（RSAの1/6）
- **処理速度**: RSAより高速

### 楕円曲線の数学（簡略版）

楕円曲線の方程式:
```
y² = x³ + ax + b
```

**P-256の具体的なパラメータ:**
```
p = 2²⁵⁶ - 2²²⁴ + 2¹⁹² + 2⁹⁶ - 1
a = -3
b = 41058363725152142129326129780047268409114441015993725554835256314039467401291
```

> **💡 Tip**: 数学的詳細を理解する必要はありません。「非常に複雑な計算により、秘密鍵から公開鍵を生成することは簡単だが、逆は不可能」という特性だけ覚えておけばOKです。

## 🛠️ 署名の生成と検証

### 署名生成フロー

```mermaid
sequenceDiagram
    autonumber
    participant Data as レスポンスデータ
    participant Hash as SHA-256
    participant Sign as 署名生成
    participant Key as 秘密鍵

    Data->>Hash: JSON文字列化
    Hash->>Hash: SHA-256ハッシュ計算
    Hash->>Sign: ハッシュ値
    Key->>Sign: 秘密鍵提供
    Sign->>Sign: ECDSA署名計算
    Sign-->>Data: 署名（Base64）
```

**実際のコード:**

```javascript
// サーバー側（署名生成）
const crypto = require('crypto');
const fs = require('fs');

// 秘密鍵の読み込み
const privateKey = fs.readFileSync('./keys/private_key.pem', 'utf8');

function signResponse(responseData) {
  // 1. レスポンスをJSON文字列化
  const message = JSON.stringify(responseData);

  // 2. SHA-256ハッシュ計算のための署名オブジェクト作成
  const sign = crypto.createSign('SHA256');

  // 3. メッセージをハッシュ化
  sign.update(message);
  sign.end();

  // 4. 秘密鍵でECDSA署名生成
  const signature = sign.sign(privateKey, 'base64');

  // 5. 署名付きレスポンス
  return {
    ...responseData,
    signature: signature
  };
}

// 使用例
const response = {
  status: 'activated',
  plan_type: 'premium_monthly',
  license_id: '550e8400-e29b-41d4-a716-446655440000'
};

const signedResponse = signResponse(response);
console.log(signedResponse);
// {
//   status: 'activated',
//   plan_type: 'premium_monthly',
//   license_id: '...',
//   signature: 'MEUCIQDz7...'  ← ECDSA署名
// }
```

### 署名検証フロー

```mermaid
sequenceDiagram
    autonumber
    participant Response as 署名付きレスポンス
    participant Extract as 署名抽出
    participant Hash as SHA-256
    participant Verify as 署名検証
    participant Key as 公開鍵

    Response->>Extract: 署名を分離
    Extract->>Hash: データ部分のみJSON化
    Hash->>Hash: SHA-256ハッシュ計算
    Hash->>Verify: ハッシュ値
    Extract->>Verify: 署名値
    Key->>Verify: 公開鍵提供
    Verify->>Verify: ECDSA検証計算

    alt 検証成功
        Verify-->>Response: ✅ 改ざんなし
    else 検証失敗
        Verify-->>Response: ❌ 改ざん検知
    end
```

**実際のコード:**

```javascript
// クライアント側（署名検証）
const crypto = require('crypto');
const fs = require('fs');

// 公開鍵の読み込み
const publicKey = fs.readFileSync('./keys/public_key.pem', 'utf8');

function verifyServerSignature(response) {
  // 1. 署名を分離
  const { signature, ...dataWithoutSignature } = response;

  if (!signature) {
    throw new Error('No signature found in response');
  }

  // 2. データ部分のみJSON文字列化
  const message = JSON.stringify(dataWithoutSignature);

  // 3. SHA-256ハッシュ計算のための検証オブジェクト作成
  const verify = crypto.createVerify('SHA256');

  // 4. メッセージをハッシュ化
  verify.update(message);
  verify.end();

  // 5. 公開鍵でECDSA署名検証
  const isValid = verify.verify(publicKey, signature, 'base64');

  if (!isValid) {
    throw new Error('Invalid signature! Response may have been tampered with.');
  }

  return true;
}

// 使用例
try {
  const response = {
    status: 'activated',
    plan_type: 'premium_monthly',
    license_id: '550e8400-e29b-41d4-a716-446655440000',
    signature: 'MEUCIQDz7...'
  };

  verifyServerSignature(response);
  console.log('✅ Signature verified - データは改ざんされていません');

} catch (error) {
  console.error('❌ Signature verification failed:', error.message);
}
```

## 🔬 実験: 改ざん検知を体験

### 実験1: 正常なレスポンス

```javascript
const normalResponse = {
  status: 'activated',
  plan_type: 'premium_monthly',
  signature: 'MEUCIQDz7...'  // 正しい署名
};

verifyServerSignature(normalResponse);
// ✅ Signature verified
```

### 実験2: データを改ざん

```javascript
const tamperedResponse = {
  status: 'activated',
  plan_type: 'enterprise',  // ← premium_monthly から変更
  signature: 'MEUCIQDz7...'  // 古い署名のまま
};

verifyServerSignature(tamperedResponse);
// ❌ Error: Invalid signature! Response may have been tampered with.
```

### 実験3: 署名を改ざん

```javascript
const tamperedSignature = {
  status: 'activated',
  plan_type: 'premium_monthly',
  signature: 'FAKE_SIGNATURE_HERE'  // ← 偽の署名
};

verifyServerSignature(tamperedSignature);
// ❌ Error: Invalid signature! Response may have been tampered with.
```

## 📊 ECDSA vs RSA 比較

### パフォーマンス比較

| 項目 | ECDSA P-256 | RSA 3072 |
|-----|-------------|----------|
| **セキュリティ強度** | 128ビット | 128ビット |
| **鍵サイズ（秘密鍵）** | 256ビット | 3072ビット |
| **鍵サイズ（公開鍵）** | 256ビット | 3072ビット |
| **署名サイズ** | 64バイト | 384バイト |
| **署名生成速度** | 高速 | 遅い |
| **署名検証速度** | 高速 | 遅い |
| **モバイル向き** | ✅ 最適 | ⚠️ 重い |

### 速度ベンチマーク（参考値）

```mermaid
graph LR
    A[署名生成] --> B[ECDSA: 0.5ms]
    A --> C[RSA: 2.0ms]

    D[署名検証] --> E[ECDSA: 0.8ms]
    D --> F[RSA: 0.1ms]

    style B fill:#ccffcc
    style C fill:#ffcccc
    style E fill:#ccffcc
    style F fill:#ccffcc
```

**選択の理由:**

- **ECDSA P-256を採用する理由**:
  - ブラウザ拡張機能として軽量
  - モバイルデバイスでも高速
  - ネットワーク帯域幅を節約（署名サイズ小）
  - Video DownloadHelperも採用している実績

- **RSAが有利な場面**:
  - 署名検証だけが大量に必要な場合（検証が高速）
  - レガシーシステムとの互換性が必要な場合

## 🔐 鍵の生成と管理

### 鍵ペアの生成

```bash
# ECDSA P-256 鍵ペアの生成
# 1. 秘密鍵の生成
openssl ecparam -name prime256v1 -genkey -noout -out private_key.pem

# 2. 公開鍵の抽出
openssl ec -in private_key.pem -pubout -out public_key.pem
```

**生成された鍵の形式:**

```
# private_key.pem（秘密鍵）
-----BEGIN EC PRIVATE KEY-----
MHcCAQEEIAb8...（Base64エンコードされたバイナリ）...
-----END EC PRIVATE KEY-----

# public_key.pem（公開鍵）
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZI...（Base64エンコードされたバイナリ）...
-----END PUBLIC KEY-----
```

### セキュリティベストプラクティス

```mermaid
graph TB
    A[鍵管理] --> B[秘密鍵]
    A --> C[公開鍵]

    B --> D[❌ Gitにコミットしない]
    B --> E[❌ ハードコードしない]
    B --> F[✅ 環境変数で管理]
    B --> G[✅ ファイルパーミッション制限]

    C --> H[✅ クライアントに配布OK]
    C --> I[✅ Gitにコミット可能]

    style B fill:#ffcccc
    style C fill:#ccffcc
```

**秘密鍵の保護:**

```bash
# ファイルパーミッションを制限（Linuxのみ）
chmod 600 private_key.pem  # 所有者のみ読み書き可能

# .gitignoreに追加
echo "private_key.pem" >> .gitignore

# 環境変数で読み込み
export PRIVATE_KEY_PATH=/secure/path/private_key.pem
```

## 🧪 ハンズオン: 署名を試してみよう

### 準備

```bash
cd license-system/server
npm install
```

### 実験用スクリプト

```javascript
// test_signature.js
const crypto = require('crypto');
const fs = require('fs');

// 鍵の読み込み
const privateKey = fs.readFileSync('./keys/private_key.pem', 'utf8');
const publicKey = fs.readFileSync('./keys/public_key.pem', 'utf8');

// テストデータ
const testData = {
  message: 'Hello, ECDSA!',
  timestamp: Date.now()
};

// 署名生成
console.log('=== 署名生成 ===');
const message = JSON.stringify(testData);
console.log('元のメッセージ:', message);

const sign = crypto.createSign('SHA256');
sign.update(message);
sign.end();
const signature = sign.sign(privateKey, 'base64');
console.log('署名:', signature);

// 署名検証（正常）
console.log('\n=== 署名検証（正常）===');
const verify1 = crypto.createVerify('SHA256');
verify1.update(message);
verify1.end();
const isValid1 = verify1.verify(publicKey, signature, 'base64');
console.log('検証結果:', isValid1 ? '✅ 成功' : '❌ 失敗');

// 署名検証（改ざん）
console.log('\n=== 署名検証（改ざん）===');
const tamperedData = {
  message: 'Hello, TAMPERED!',  // 改ざん
  timestamp: Date.now()
};
const tamperedMessage = JSON.stringify(tamperedData);
console.log('改ざんされたメッセージ:', tamperedMessage);

const verify2 = crypto.createVerify('SHA256');
verify2.update(tamperedMessage);
verify2.end();
const isValid2 = verify2.verify(publicKey, signature, 'base64');
console.log('検証結果:', isValid2 ? '✅ 成功' : '❌ 失敗（期待通り）');
```

### 実行

```bash
node test_signature.js
```

**期待される出力:**

```
=== 署名生成 ===
元のメッセージ: {"message":"Hello, ECDSA!","timestamp":1699564800000}
署名: MEUCIQDz7...（Base64署名）

=== 署名検証（正常）===
検証結果: ✅ 成功

=== 署名検証（改ざん）===
改ざんされたメッセージ: {"message":"Hello, TAMPERED!","timestamp":1699564800000}
検証結果: ❌ 失敗（期待通り）
```

## 🔍 内部動作の深掘り

### SHA-256ハッシュの役割

```mermaid
graph LR
    A[大きなデータ] --> B[SHA-256]
    B --> C[256ビット固定長ハッシュ]

    D[小さなデータ] --> B

    style C fill:#e1f5ff
```

**ハッシュの特性:**
1. **固定長**: どんなに大きなデータでも256ビット（32バイト）
2. **一方向**: ハッシュから元データを復元不可能
3. **衝突耐性**: 異なるデータが同じハッシュになる確率は極小
4. **雪崩効果**: 1ビット変わるとハッシュ全体が変わる

### 署名の数学的構造（簡略版）

```mermaid
graph TB
    A[秘密鍵 d] --> B[乱数 k]
    B --> C[楕円曲線点 R = k×G]
    C --> D[r = R.x mod n]

    E[メッセージハッシュ z] --> F[s = k⁻¹ z + rd mod n]
    D --> F
    A --> F

    F --> G[署名 r, s]

    style A fill:#ffcccc
    style G fill:#ccffcc
```

**署名 = (r, s) の2つの数値:**
- `r`: 楕円曲線上の点のx座標
- `s`: 秘密鍵とハッシュを組み合わせた値

## ✅ チェックポイント

この章を終えて、以下を確認してください：

- [ ] 公開鍵暗号の基本概念を理解した
- [ ] ECDSA P-256の特徴を説明できる
- [ ] 署名生成と検証のコードを読める
- [ ] 改ざん検知の仕組みを理解した
- [ ] 実験用スクリプトを実行できた

## 🎯 次のステップ

ECDSA署名の仕組みを理解できました！

次の章では、**JWTトークン認証**について学びます：
👉 [チュートリアル03: JWT認証を理解する](./03-jwt-authentication.md)

---

**質問や問題があれば、[Issue](https://github.com/your-repo/issues)を作成してください。**
