# 🔑 暗号鍵管理完全ガイド

## 📖 このドキュメントについて

暗号鍵のライフサイクル全体（生成、保管、配布、ローテーション、廃棄）における最適な管理手法を解説します。

## 🔄 鍵ライフサイクル

### ライフサイクル全体図

```mermaid
graph TB
    A[Key Lifecycle] --> B[1. Generation<br/>鍵生成]
    B --> C[2. Storage<br/>保管]
    C --> D[3. Distribution<br/>配布]
    D --> E[4. Usage<br/>使用]
    E --> F[5. Rotation<br/>ローテーション]
    F --> G[6. Revocation<br/>失効]
    G --> H[7. Destruction<br/>破棄]

    style A fill:#e1f5ff
    style B fill:#ccffcc
    style H fill:#ffcccc
```

---

## 🔨 1. 鍵生成 (Key Generation)

### ECDSA P-256 鍵ペアの生成

#### 推奨される生成方法

**Option 1: OpenSSL コマンドライン (推奨)**
```bash
# 秘密鍵生成
openssl ecparam -genkey -name prime256v1 -out private_key.pem

# 公開鍵抽出
openssl ec -in private_key.pem -pubout -out public_key.pem

# 秘密鍵の検証
openssl ec -in private_key.pem -text -noout

# 権限設定 (Unix系)
chmod 600 private_key.pem  # 所有者のみ読み書き
chmod 644 public_key.pem   # 全員読み取り可
```

**Option 2: Node.js スクリプト**
```javascript
const crypto = require('crypto');
const fs = require('fs');

function generateECDSAKeyPair() {
  const { privateKey, publicKey } = crypto.generateKeyPairSync('ec', {
    namedCurve: 'prime256v1',  // P-256 curve
    publicKeyEncoding: {
      type: 'spki',
      format: 'pem'
    },
    privateKeyEncoding: {
      type: 'pkcs8',
      format: 'pem',
      cipher: 'aes-256-cbc',     // 秘密鍵を暗号化
      passphrase: process.env.KEY_PASSPHRASE  // パスフレーズ保護
    }
  });

  // ファイルに保存
  fs.writeFileSync('keys/private_key.pem', privateKey, { mode: 0o600 });
  fs.writeFileSync('keys/public_key.pem', publicKey, { mode: 0o644 });

  console.log('✅ ECDSA P-256 key pair generated successfully');

  return { privateKey, publicKey };
}

// 実行
generateECDSAKeyPair();
```

**Option 3: Hardware Security Module (HSM) - 本番環境推奨**
```bash
# AWS CloudHSM の例
aws cloudhsm create-key \
  --cluster-id cluster-abc123 \
  --key-spec ECC_NIST_P256
```

---

### 鍵生成時のベストプラクティス

#### ✅ 推奨される方法

```mermaid
graph TB
    A[Key Generation] --> B{Entropy Source}
    B -->|Best| C[Hardware RNG<br/>TPM, HSM]
    B -->|Good| D[/dev/urandom<br/>OS-provided CSPRNG]
    B -->|Not Recommended| E[Pseudo-random<br/>Math.random]

    C --> F[High Quality Keys]
    D --> F
    E --> G[Weak Keys ❌]

    style F fill:#ccffcc
    style G fill:#ffcccc
```

**高品質な乱数生成:**
```javascript
// ✅ 暗号学的に安全な乱数生成器 (CSPRNG)
const crypto = require('crypto');

function generateSecureRandom(length) {
  return crypto.randomBytes(length);
}

// ❌ 暗号学的に安全でない (絶対に使用しない)
function insecureRandom(length) {
  return Math.random().toString(36).substring(2, length + 2);  // ❌
}
```

**鍵強度の検証:**
```bash
# 秘密鍵の検証
openssl ec -in private_key.pem -text -noout

# 出力例:
# Private-Key: (256 bit)
# priv:
#     00:ab:cd:ef:... (32バイト)
# pub:
#     04:12:34:56:... (65バイト: 0x04 + X座標32バイト + Y座標32バイト)
# ASN1 OID: prime256v1
# NIST CURVE: P-256

# 公開鍵の検証
openssl ec -pubin -in public_key.pem -text -noout
```

---

## 🔐 2. 鍵保管 (Key Storage)

### 保管方法のセキュリティレベル

```mermaid
graph LR
    A[Storage Methods] --> B[Level 1: HSM<br/>★★★★★]
    A --> C[Level 2: KMS<br/>★★★★☆]
    A --> D[Level 3: Encrypted File<br/>★★★☆☆]
    A --> E[Level 4: Environment Variable<br/>★★☆☆☆]
    A --> F[Level 5: Plain File<br/>★☆☆☆☆]

    style B fill:#ccffcc
    style C fill:#e6ffcc
    style D fill:#ffffcc
    style E fill:#ffe6cc
    style F fill:#ffcccc
```

### Level 1: Hardware Security Module (HSM)

**AWS CloudHSM の使用例:**
```javascript
const AWS = require('aws-sdk');
const cloudhsm = new AWS.CloudHSM({ region: 'us-east-1' });

// HSM内で鍵を生成
async function generateKeyInHSM() {
  const params = {
    ClusterId: 'cluster-abc123',
    KeySpec: 'ECC_NIST_P256',
    KeyUsage: 'SIGN_VERIFY'
  };

  const result = await cloudhsm.createKey(params).promise();
  return result.KeyId;
}

// HSMを使用して署名
async function signWithHSM(keyId, message) {
  const params = {
    KeyId: keyId,
    Message: Buffer.from(message),
    MessageType: 'RAW',
    SigningAlgorithm: 'ECDSA_SHA_256'
  };

  const result = await cloudhsm.sign(params).promise();
  return result.Signature;
}
```

---

### Level 2: Key Management Service (KMS)

**AWS KMS の使用例:**
```javascript
const AWS = require('aws-sdk');
const kms = new AWS.KMS({ region: 'us-east-1' });

// 秘密鍵の暗号化
async function encryptPrivateKeyWithKMS(plaintext) {
  const params = {
    KeyId: 'arn:aws:kms:us-east-1:123456789012:key/12345678-1234-1234-1234-123456789012',
    Plaintext: plaintext
  };

  const result = await kms.encrypt(params).promise();
  return result.CiphertextBlob.toString('base64');
}

// 秘密鍵の復号化
async function decryptPrivateKeyWithKMS(ciphertext) {
  const params = {
    CiphertextBlob: Buffer.from(ciphertext, 'base64')
  };

  const result = await kms.decrypt(params).promise();
  return result.Plaintext.toString('utf-8');
}

// 使用例
async function loadPrivateKeyFromKMS() {
  const encryptedKey = fs.readFileSync('keys/private_key_encrypted.pem', 'utf-8');
  const privateKey = await decryptPrivateKeyWithKMS(encryptedKey);
  return privateKey;
}
```

---

### Level 3: 暗号化ファイル

**AES-256-GCM による秘密鍵の暗号化:**
```javascript
const crypto = require('crypto');
const fs = require('fs');

// 秘密鍵の暗号化
function encryptPrivateKey(plaintext, encryptionKey) {
  const iv = crypto.randomBytes(16);
  const cipher = crypto.createCipheriv('aes-256-gcm', encryptionKey, iv);

  let encrypted = cipher.update(plaintext, 'utf8', 'hex');
  encrypted += cipher.final('hex');

  const authTag = cipher.getAuthTag();

  return {
    encrypted,
    iv: iv.toString('hex'),
    authTag: authTag.toString('hex')
  };
}

// 秘密鍵の復号化
function decryptPrivateKey(encryptedData, encryptionKey) {
  const decipher = crypto.createDecipheriv(
    'aes-256-gcm',
    encryptionKey,
    Buffer.from(encryptedData.iv, 'hex')
  );

  decipher.setAuthTag(Buffer.from(encryptedData.authTag, 'hex'));

  let decrypted = decipher.update(encryptedData.encrypted, 'hex', 'utf8');
  decrypted += decipher.final('utf8');

  return decrypted;
}

// 実装例
function saveEncryptedKey() {
  const privateKey = fs.readFileSync('keys/private_key.pem', 'utf8');
  const encryptionKey = crypto.scryptSync(process.env.KEY_PASSWORD, 'salt', 32);

  const encrypted = encryptPrivateKey(privateKey, encryptionKey);
  fs.writeFileSync('keys/private_key_encrypted.json', JSON.stringify(encrypted));

  console.log('✅ Private key encrypted and saved');
}

function loadEncryptedKey() {
  const encrypted = JSON.parse(fs.readFileSync('keys/private_key_encrypted.json', 'utf8'));
  const encryptionKey = crypto.scryptSync(process.env.KEY_PASSWORD, 'salt', 32);

  const privateKey = decryptPrivateKey(encrypted, encryptionKey);
  return privateKey;
}
```

---

### Level 4: 環境変数

**環境変数での保管 (開発環境のみ推奨):**
```bash
# .env ファイル (Gitにコミットしない)
PRIVATE_KEY="-----BEGIN EC PRIVATE KEY-----
MHcCAQEEII...
-----END EC PRIVATE KEY-----"

PUBLIC_KEY="-----BEGIN PUBLIC KEY-----
MFkwEwYH...
-----END PUBLIC KEY-----"
```

**dotenv を使用した読み込み:**
```javascript
require('dotenv').config();

const privateKey = process.env.PRIVATE_KEY.replace(/\\n/g, '\n');
const publicKey = process.env.PUBLIC_KEY.replace(/\\n/g, '\n');
```

**⚠️ 注意事項:**
- 本番環境では使用しない
- `.env` ファイルを `.gitignore` に追加
- 環境変数は暗号化されていない

---

### Level 5: 平文ファイル (非推奨)

```bash
# ❌ 絶対に本番環境で使用しない
keys/
  private_key.pem  # 暗号化なし、平文で保存 ❌
  public_key.pem
```

**リスク:**
- サーバー侵害時に即座に鍵が漏洩
- バックアップから漏洩の可能性
- 誤ってGitにコミットした場合に永久に記録

---

## 📤 3. 鍵配布 (Key Distribution)

### 公開鍵の配布方法

#### 方法1: アプリケーションに同梱

```bash
# クライアントアプリに公開鍵を組み込む
client/
  keys/
    public_key.pem  # ✅ 公開鍵は秘密情報ではない

# package.jsonで配布物に含める
{
  "files": [
    "keys/public_key.pem"
  ]
}
```

---

#### 方法2: HTTPS経由でダウンロード

**サーバー側エンドポイント:**
```javascript
app.get('/api/v1/keys/public', (req, res) => {
  const publicKey = fs.readFileSync('keys/public_key.pem', 'utf8');

  res.setHeader('Content-Type', 'application/x-pem-file');
  res.setHeader('Content-Disposition', 'attachment; filename="public_key.pem"');
  res.send(publicKey);
});
```

**クライアント側ダウンロード:**
```javascript
async function downloadPublicKey() {
  const response = await axios.get('https://api.yourdomain.com/api/v1/keys/public');
  const publicKey = response.data;

  fs.writeFileSync('keys/public_key.pem', publicKey);
  console.log('✅ Public key downloaded');
}
```

---

#### 方法3: パッケージリポジトリ

```bash
# npm パッケージとして配布
npm install @yourdomain/license-client

# 公開鍵がnode_modules内に含まれる
node_modules/@yourdomain/license-client/keys/public_key.pem
```

---

### 鍵配布時のベストプラクティス

**完全性の保証:**
```bash
# 公開鍵のSHA-256ハッシュを公開
sha256sum public_key.pem
# 出力: a3b5c7d9e1f2... public_key.pem

# クライアント側で検証
echo "a3b5c7d9e1f2... public_key.pem" | sha256sum -c -
# 出力: public_key.pem: OK
```

**署名付き配布 (高セキュリティ環境):**
```bash
# コード署名証明書で公開鍵に署名
openssl dgst -sha256 -sign code_signing_key.pem -out public_key.pem.sig public_key.pem

# クライアント側で署名検証
openssl dgst -sha256 -verify code_signing_public.pem -signature public_key.pem.sig public_key.pem
```

---

## 🔁 4. 鍵ローテーション (Key Rotation)

### ローテーション計画

```mermaid
gantt
    title 鍵ローテーションタイムライン
    dateFormat YYYY-MM-DD
    section Phase 1
    新鍵ペア生成           :done, p1, 2025-01-01, 1d
    新公開鍵配布開始       :done, p2, 2025-01-02, 7d
    section Phase 2
    移行期間 (両鍵有効)    :active, p3, 2025-01-09, 30d
    新鍵での署名開始       :crit, p4, 2025-01-09, 1d
    旧鍵での検証継続       :p5, 2025-01-09, 30d
    section Phase 3
    クライアント更新確認   :p6, 2025-02-08, 7d
    旧鍵無効化             :crit, p7, 2025-02-15, 1d
    旧鍵削除               :p8, 2025-02-16, 1d
```

### 実装例

**鍵バージョン管理:**
```javascript
const KEY_VERSIONS = {
  'v1': {
    privateKey: loadPrivateKey('keys/v1/private_key.pem'),
    publicKey: loadPublicKey('keys/v1/public_key.pem'),
    createdAt: new Date('2024-01-01'),
    validUntil: new Date('2025-12-31'),
    status: 'deprecated'  // active, deprecated, revoked
  },
  'v2': {
    privateKey: loadPrivateKey('keys/v2/private_key.pem'),
    publicKey: loadPublicKey('keys/v2/public_key.pem'),
    createdAt: new Date('2025-01-01'),
    validUntil: new Date('2026-12-31'),
    status: 'active'
  }
};

// 現在アクティブな鍵を取得
function getActiveKeyVersion() {
  for (const [version, keys] of Object.entries(KEY_VERSIONS)) {
    if (keys.status === 'active' && new Date() < keys.validUntil) {
      return { version, ...keys };
    }
  }
  throw new Error('No active key version found');
}

// 署名 (最新の鍵を使用)
function signResponseWithActiveKey(responseData) {
  const activeKey = getActiveKeyVersion();
  const message = JSON.stringify(responseData);

  const sign = crypto.createSign('SHA256');
  sign.update(message);
  sign.end();

  const signature = sign.sign(activeKey.privateKey, 'base64');

  return {
    ...responseData,
    signature,
    keyVersion: activeKey.version  // 鍵バージョンを明示
  };
}

// 検証 (全ての有効な鍵で試行)
function verifySignatureWithAnyValidKey(response) {
  const { signature, keyVersion, ...dataWithoutSignature } = response;
  const message = JSON.stringify(dataWithoutSignature);

  // 指定された鍵バージョンを優先
  if (keyVersion && KEY_VERSIONS[keyVersion]) {
    const keys = KEY_VERSIONS[keyVersion];
    if (keys.status !== 'revoked' && new Date() < keys.validUntil) {
      if (verifySignature(keys.publicKey, signature, message)) {
        return { valid: true, version: keyVersion };
      }
    }
  }

  // 全ての有効な鍵で試行
  for (const [version, keys] of Object.entries(KEY_VERSIONS)) {
    if (keys.status !== 'revoked' && new Date() < keys.validUntil) {
      if (verifySignature(keys.publicKey, signature, message)) {
        return { valid: true, version };
      }
    }
  }

  return { valid: false };
}

function verifySignature(publicKey, signature, message) {
  const verify = crypto.createVerify('SHA256');
  verify.update(message);
  verify.end();
  return verify.verify(publicKey, signature, 'base64');
}
```

---

### 自動ローテーションスクリプト

```bash
#!/bin/bash
# key-rotation.sh

set -e

KEYS_DIR="keys"
CURRENT_VERSION=$(cat "$KEYS_DIR/current_version.txt")
NEW_VERSION=$((CURRENT_VERSION + 1))

echo "=== Starting key rotation: v$CURRENT_VERSION → v$NEW_VERSION ==="

# 1. 新しい鍵ペア生成
mkdir -p "$KEYS_DIR/v$NEW_VERSION"
openssl ecparam -genkey -name prime256v1 -out "$KEYS_DIR/v$NEW_VERSION/private_key.pem"
openssl ec -in "$KEYS_DIR/v$NEW_VERSION/private_key.pem" -pubout -out "$KEYS_DIR/v$NEW_VERSION/public_key.pem"
chmod 600 "$KEYS_DIR/v$NEW_VERSION/private_key.pem"
chmod 644 "$KEYS_DIR/v$NEW_VERSION/public_key.pem"

echo "✅ New key pair generated (v$NEW_VERSION)"

# 2. 鍵バージョン更新
echo "$NEW_VERSION" > "$KEYS_DIR/current_version.txt"

# 3. データベースに新鍵を登録
sqlite3 database.db <<EOF
INSERT INTO key_versions (version, public_key, created_at, valid_until, status)
VALUES (
  'v$NEW_VERSION',
  '$(cat "$KEYS_DIR/v$NEW_VERSION/public_key.pem")',
  datetime('now'),
  datetime('now', '+1 year'),
  'active'
);

UPDATE key_versions SET status = 'deprecated' WHERE version = 'v$CURRENT_VERSION';
EOF

echo "✅ Database updated"

# 4. 旧鍵の有効期限設定 (30日後に失効)
REVOKE_DATE=$(date -d "+30 days" +%Y-%m-%d)
echo "旧鍵 (v$CURRENT_VERSION) は $REVOKE_DATE に失効します"

# 5. 管理者に通知
echo "Key rotation completed. Please distribute new public key to clients." | \
  mail -s "[License System] Key Rotation v$NEW_VERSION" admin@yourdomain.com

echo "=== Key rotation completed ==="
```

---

## ❌ 5. 鍵失効 (Key Revocation)

### 失効が必要なシナリオ

```mermaid
graph TB
    A[Key Revocation Triggers] --> B[鍵漏洩の検知]
    A --> C[セキュリティ侵害]
    A --> D[定期ローテーション]
    A --> E[アルゴリズム脆弱性]

    B --> F[即座に失効]
    C --> F
    D --> G[計画的失効]
    E --> F

    style F fill:#ffcccc
    style G fill:#ffffcc
```

### 緊急失効手順

```javascript
// 緊急失効スクリプト
function emergencyKeyRevocation(keyVersion, reason) {
  console.log(`⚠️  EMERGENCY KEY REVOCATION: ${keyVersion}`);
  console.log(`Reason: ${reason}`);

  // 1. データベースで即座に失効
  db.prepare(`
    UPDATE key_versions
    SET status = 'revoked', revoked_at = datetime('now'), revocation_reason = ?
    WHERE version = ?
  `).run(reason, keyVersion);

  // 2. Redis キャッシュから削除
  redis.del(`key:${keyVersion}`);

  // 3. 全てのアクティブセッションを無効化
  db.prepare(`
    UPDATE licenses
    SET status = 'suspended'
    WHERE activation_key LIKE ?
  `).run(`%"keyVersion":"${keyVersion}"%`);

  // 4. 管理者に緊急アラート
  sendUrgentAlert('KEY_REVOKED', {
    keyVersion,
    reason,
    timestamp: new Date().toISOString()
  });

  // 5. セキュリティログに記録
  logSecurityEvent('KEY_REVOKED', {
    keyVersion,
    reason,
    severity: 'CRITICAL',
    action_required: 'All clients must update immediately'
  });

  console.log('✅ Key revoked successfully');
  console.log('⚠️  All clients using this key must update immediately');
}

// 使用例
emergencyKeyRevocation('v1', 'Private key compromised - detected in public repository');
```

---

### 失効リスト (CRL) の実装

```javascript
// Certificate Revocation List (CRL) 風の実装
const REVOKED_KEYS = new Set();

// 失効鍵をメモリにロード
function loadRevokedKeys() {
  const revoked = db.prepare(`
    SELECT version FROM key_versions WHERE status = 'revoked'
  `).all();

  REVOKED_KEYS.clear();
  revoked.forEach(row => REVOKED_KEYS.add(row.version));

  console.log(`Loaded ${REVOKED_KEYS.size} revoked keys`);
}

// 鍵が失効しているかチェック
function isKeyRevoked(keyVersion) {
  return REVOKED_KEYS.has(keyVersion);
}

// ミドルウェアで失効チェック
function checkKeyRevocation(req, res, next) {
  const keyVersion = req.headers['x-key-version'];

  if (isKeyRevoked(keyVersion)) {
    logSecurityEvent('REVOKED_KEY_USAGE_ATTEMPT', {
      keyVersion,
      ip: req.ip,
      userAgent: req.headers['user-agent']
    });

    return res.status(401).json({
      status: 'error',
      error: 'Key revoked',
      message: 'The cryptographic key used has been revoked. Please update your client.',
      severity: 'CRITICAL'
    });
  }

  next();
}

// 定期的に失効リストを更新
setInterval(loadRevokedKeys, 60000); // 1分ごと
```

---

## 🗑️ 6. 鍵破棄 (Key Destruction)

### 安全な破棄手順

```mermaid
sequenceDiagram
    autonumber
    participant Admin
    participant Database
    participant FileSystem
    participant BackupSystem
    participant AuditLog

    Admin->>Database: 鍵を'destroyed'にマーク
    Database-->>Admin: ✅ Updated

    Admin->>FileSystem: 秘密鍵ファイル削除
    FileSystem->>FileSystem: shred -vfz -n 10 private_key.pem
    FileSystem-->>Admin: ✅ Securely deleted

    Admin->>BackupSystem: バックアップから除外
    BackupSystem-->>Admin: ✅ Excluded

    Admin->>AuditLog: 破棄を記録
    AuditLog-->>Admin: ✅ Logged

    Admin->>Admin: 確認メール送信
```

### 実装例

**安全な鍵削除スクリプト:**
```bash
#!/bin/bash
# secure-key-deletion.sh

set -e

KEY_VERSION="$1"
if [ -z "$KEY_VERSION" ]; then
  echo "Usage: $0 <key_version>"
  exit 1
fi

KEYS_DIR="keys/$KEY_VERSION"
PRIVATE_KEY="$KEYS_DIR/private_key.pem"

echo "=== Secure Key Deletion: $KEY_VERSION ==="

# 1. データベースで破棄状態にマーク
sqlite3 database.db <<EOF
UPDATE key_versions
SET status = 'destroyed', destroyed_at = datetime('now')
WHERE version = '$KEY_VERSION';
EOF

echo "✅ Database updated (status: destroyed)"

# 2. 秘密鍵の安全な削除 (複数回上書き)
if [ -f "$PRIVATE_KEY" ]; then
  # shred: ファイルを上書きしてから削除
  shred -vfz -n 10 "$PRIVATE_KEY"
  echo "✅ Private key securely deleted (10-pass overwrite)"
else
  echo "⚠️  Private key file not found: $PRIVATE_KEY"
fi

# 3. 公開鍵の削除 (通常削除でOK)
if [ -f "$KEYS_DIR/public_key.pem" ]; then
  rm "$KEYS_DIR/public_key.pem"
  echo "✅ Public key deleted"
fi

# 4. ディレクトリ削除
rmdir "$KEYS_DIR"
echo "✅ Key directory removed"

# 5. 監査ログに記録
echo "$(date -Iseconds) | KEY_DESTROYED | $KEY_VERSION | Admin: $USER" >> logs/audit.log

# 6. 通知
echo "Key $KEY_VERSION destroyed by $USER on $(date)" | \
  mail -s "[License System] Key Destroyed: $KEY_VERSION" admin@yourdomain.com

echo "=== Key deletion completed ==="
```

**Node.js での実装:**
```javascript
const { execSync } = require('child_process');
const fs = require('fs');

function securelyDeleteKey(keyVersion) {
  const privateKeyPath = `keys/${keyVersion}/private_key.pem`;

  console.log(`🗑️  Securely deleting key: ${keyVersion}`);

  // 1. データベース更新
  db.prepare(`
    UPDATE key_versions
    SET status = 'destroyed', destroyed_at = datetime('now')
    WHERE version = ?
  `).run(keyVersion);

  // 2. 秘密鍵の安全な削除
  if (fs.existsSync(privateKeyPath)) {
    // Unix系: shredコマンド使用
    if (process.platform !== 'win32') {
      execSync(`shred -vfz -n 10 "${privateKeyPath}"`);
    }
    // Windows: 複数回上書き
    else {
      const fileSize = fs.statSync(privateKeyPath).size;
      const randomData = crypto.randomBytes(fileSize);

      // 10回上書き
      for (let i = 0; i < 10; i++) {
        fs.writeFileSync(privateKeyPath, randomData);
      }

      fs.unlinkSync(privateKeyPath);
    }

    console.log('✅ Private key securely deleted');
  }

  // 3. 公開鍵の削除
  const publicKeyPath = `keys/${keyVersion}/public_key.pem`;
  if (fs.existsSync(publicKeyPath)) {
    fs.unlinkSync(publicKeyPath);
    console.log('✅ Public key deleted');
  }

  // 4. 監査ログ
  logSecurityEvent('KEY_DESTROYED', {
    keyVersion,
    timestamp: new Date().toISOString(),
    deletedBy: process.env.USER
  });

  console.log(`✅ Key ${keyVersion} destroyed successfully`);
}

// 使用例
securelyDeleteKey('v1');
```

---

## 📊 鍵管理のベストプラクティスチェックリスト

### 生成
- [ ] 暗号学的に安全な乱数生成器 (CSPRNG) を使用
- [ ] 推奨される鍵長: ECDSA P-256 (256ビット)
- [ ] 鍵生成時にパスフレーズ保護を適用
- [ ] 生成ログを監査証跡に記録

### 保管
- [ ] 本番環境では HSM または KMS を使用
- [ ] 秘密鍵を暗号化して保管
- [ ] ファイルパーミッションを適切に設定 (600)
- [ ] バックアップも暗号化

### 配布
- [ ] 公開鍵のみを配布 (秘密鍵は絶対に配布しない)
- [ ] HTTPS経由で配布
- [ ] SHA-256ハッシュで完全性を確認
- [ ] 配布ログを記録

### ローテーション
- [ ] 定期的なローテーション計画 (年1回推奨)
- [ ] 移行期間を設ける (30日推奨)
- [ ] 鍵バージョン管理を実装
- [ ] クライアント更新の進捗を追跡

### 失効
- [ ] 緊急失効手順を文書化
- [ ] 失効リスト (CRL) を実装
- [ ] 失効時のアラート機能
- [ ] 失効理由を監査ログに記録

### 破棄
- [ ] 安全な削除手法を使用 (shred, 複数回上書き)
- [ ] バックアップからも削除
- [ ] 破棄を監査ログに記録
- [ ] 関係者に通知

---

## 🔗 関連ドキュメント

- [セキュリティベストプラクティス](./best-practices.md) - 一般的なセキュリティ対策
- [脆弱性対策](./vulnerability-protection.md) - OWASP Top 10対策
- [サーバー暗号化実装](../server/crypto.md) - サーバー側の暗号化実装

---

**まとめ**: 暗号鍵は最も重要なセキュリティ資産です。ライフサイクル全体を通じて適切に管理し、定期的に見直しを行いましょう。
