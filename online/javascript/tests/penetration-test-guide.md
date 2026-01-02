# 🔍 手動ペネトレーションテストガイド

## 📖 このドキュメントについて

自動テストではカバーできないセキュリティ項目を手動で検証するための詳細な手順書です。

## ⚠️ 免責事項

- **このテストは自分が管理するシステムでのみ実施してください**
- **本番環境では絶対に実行しないでください**
- **適切な許可を得てから実施してください**

## 🎯 テストスコープ

```mermaid
graph TB
    A[Manual Penetration Testing] --> B[Authentication]
    A --> C[Authorization]
    A --> D[Session Management]
    A --> E[Cryptography]
    A --> F[Business Logic]
    A --> G[File Operations]
    A --> H[Network Security]

    style A fill:#e1f5ff
```

---

## 📋 テストチェックリスト

### Phase 1: 情報収集 (Reconnaissance)

#### 1-1. サービスの特定

```bash
# サーバーのフィンガープリント
curl -I http://localhost:3000

# 期待される結果:
# - X-Powered-By ヘッダーが存在しない (セキュリティ向上)
# - Server ヘッダーがバージョン情報を含まない
```

**チェック項目:**
- [ ] X-Powered-Byヘッダーが非表示
- [ ] Serverヘッダーにバージョン情報なし
- [ ] 不要な情報漏洩がない

---

#### 1-2. エンドポイントの列挙

```bash
# robots.txt の確認
curl http://localhost:3000/robots.txt

# sitemap.xml の確認
curl http://localhost:3000/sitemap.xml

# 一般的なパスの探索
for path in admin debug test api/v2 .git .env; do
  echo "Testing: /$path"
  curl -s -o /dev/null -w "%{http_code}" http://localhost:3000/$path
  echo
done
```

**チェック項目:**
- [ ] 管理画面が公開されていない
- [ ] デバッグエンドポイントが無効
- [ ] .gitディレクトリがアクセス不可
- [ ] .envファイルがアクセス不可

---

### Phase 2: 認証テスト (Authentication Testing)

#### 2-1. 弱いパスワードポリシー

**テスト手順:**

```bash
# 弱いパスワードでのアカウント作成を試行
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{
    "email": "test@example.com",
    "password": "123",
    "client_id": "test",
    "device_fingerprint": "test"
  }'
```

**期待される結果:**
- 400 Bad Request が返される
- パスワードが短すぎるというエラーメッセージ

**チェック項目:**
- [ ] 8文字未満のパスワードが拒否される
- [ ] 一般的なパスワード (password, 123456) が拒否される
- [ ] パスワード強度のガイドラインが表示される

---

#### 2-2. ユーザー名列挙 (Username Enumeration)

**攻撃シナリオ:**
攻撃者がエラーメッセージの違いから有効なメールアドレスを推測

**テスト手順:**

```bash
# 存在するユーザー
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{
    "email": "premium@example.com",
    "password": "wrongpassword",
    "client_id": "test",
    "device_fingerprint": "test"
  }'

# 存在しないユーザー
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{
    "email": "nonexistent@example.com",
    "password": "wrongpassword",
    "client_id": "test",
    "device_fingerprint": "test"
  }'
```

**チェック項目:**
- [ ] 両方のケースで同じエラーメッセージが返される
- [ ] レスポンス時間が同じ (タイミング攻撃対策)
- [ ] "User not found" などの具体的な情報が返されない

---

#### 2-3. アカウントロックアウト

**テスト手順:**

```bash
# 複数回の失敗したログイン試行
for i in {1..10}; do
  echo "Attempt $i"
  curl -X POST http://localhost:3000/api/v1/license/activate \
    -H "Content-Type: application/json" \
    -d '{
      "email": "lockout-test@example.com",
      "password": "wrongpassword'$i'",
      "client_id": "test",
      "device_fingerprint": "test"
    }' | jq
  sleep 1
done
```

**期待される結果:**
- 5回目でアカウントがロックされる
- ロックアウト時間が明示される

**チェック項目:**
- [ ] 一定回数の失敗でアカウントロック
- [ ] ロックアウト期間が設定されている (推奨: 15-30分)
- [ ] ロックアウトがログに記録される

---

### Phase 3: 認可テスト (Authorization Testing)

#### 3-1. 水平権限昇格 (Horizontal Privilege Escalation)

**攻撃シナリオ:**
ユーザーAがユーザーBのリソースにアクセス

**テスト手順:**

```bash
# ユーザーAのActivation Key取得
USER_A_KEY="eyJhbGci..."

# ユーザーAが他のライセンスIDを指定して情報取得を試みる
curl -X GET http://localhost:3000/api/v1/license/status \
  -H "X-Activation-Key: $USER_A_KEY" \
  -H "X-License-ID: other-users-license-id"
```

**期待される結果:**
- 403 Forbidden が返される
- JWTに含まれるライセンスIDのみアクセス可能

**チェック項目:**
- [ ] 他人のライセンスIDでのアクセスが拒否される
- [ ] JWTのlicense_idでアクセス制御されている
- [ ] エラーメッセージが具体的すぎない

---

#### 3-2. 垂直権限昇格 (Vertical Privilege Escalation)

**攻撃シナリオ:**
Freeプランユーザーがプレミアム機能にアクセス

**テスト手順:**

```bash
# Freeプランで長いメッセージを送信 (制限: 100文字)
curl -X POST http://localhost:3000/api/v1/service/echo \
  -H "Content-Type: application/json" \
  -d '{
    "message": "'$(python3 -c "print('A' * 200)")'"
  }'

# Freeプランでプレミアム機能を指定
curl -X POST http://localhost:3000/api/v1/service/echo \
  -H "Content-Type: application/json" \
  -d '{
    "message": "test",
    "feature": "advancedEcho"
  }'
```

**期待される結果:**
- 400 Bad Request または 403 Forbidden
- プラン制限が適切に機能

**チェック項目:**
- [ ] メッセージ長制限が機能している
- [ ] プレミアム機能へのアクセスが拒否される
- [ ] プラン情報がサーバー側で検証される

---

### Phase 4: セッション管理テスト

#### 4-1. JWTの期限切れ検証

**テスト手順:**

```javascript
// 期限切れJWTを生成 (Node.jsで実行)
const jwt = require('jsonwebtoken');
const privateKey = require('fs').readFileSync('../server/keys/private_key.pem');

const expiredToken = jwt.sign(
  { license_id: 'test', plan: 'free' },
  privateKey,
  {
    algorithm: 'ES256',
    expiresIn: '-1h'  // 1時間前に期限切れ
  }
);

console.log(expiredToken);
```

```bash
# 期限切れトークンでアクセス
curl -X GET http://localhost:3000/api/v1/license/validate \
  -H "X-Activation-Key: $EXPIRED_TOKEN"
```

**期待される結果:**
- 401 Unauthorized
- "Token expired" エラーメッセージ

**チェック項目:**
- [ ] 期限切れトークンが拒否される
- [ ] exp クレームが検証されている
- [ ] 時刻のずれ許容 (clock skew) が適切 (推奨: 30秒)

---

#### 4-2. トークン失効 (Revocation)

**テスト手順:**

```bash
# ライセンス無効化
curl -X DELETE http://localhost:3000/api/v1/license/deactivate \
  -H "X-Activation-Key: $ACTIVATION_KEY"

# 無効化後に同じトークンを使用
curl -X GET http://localhost:3000/api/v1/license/validate \
  -H "X-Activation-Key: $ACTIVATION_KEY"
```

**期待される結果:**
- 401 Unauthorized
- トークンが無効化されている

**チェック項目:**
- [ ] 無効化されたトークンが使用不可
- [ ] 無効化がデータベースに記録される
- [ ] 無効化リストが適切に管理される

---

### Phase 5: 暗号化テスト

#### 5-1. パスワードハッシュの検証

**テスト手順:**

```bash
# データベースを確認 (SQLite)
cd server
sqlite3 database.db

# パスワードハッシュを表示
SELECT email, password_hash FROM users LIMIT 5;
```

**チェック項目:**
- [ ] パスワードが平文で保存されていない
- [ ] bcryptハッシュが使用されている (形式: `$2b$...`)
- [ ] ソルトラウンド数が適切 (推奨: 12以上)
- [ ] 各ユーザーで異なるソルト

---

#### 5-2. ECDSA署名の検証

**テスト手順:**

```javascript
// Node.jsで実行
const crypto = require('crypto');
const axios = require('axios');
const fs = require('fs');

async function testSignature() {
  // レスポンス取得
  const response = await axios.get('http://localhost:3000/api/v1/health');
  const { signature, ...data } = response.data;

  // 公開鍵読み込み
  const publicKey = fs.readFileSync('../server/keys/public_key.pem', 'utf8');

  // 署名検証
  const message = JSON.stringify(data);
  const verify = crypto.createVerify('SHA256');
  verify.update(message);
  verify.end();

  const isValid = verify.verify(publicKey, signature, 'base64');
  console.log('Signature valid:', isValid);

  // 改ざんテスト
  data.status = 'compromised';
  const tamperedMessage = JSON.stringify(data);
  const verifyTampered = crypto.createVerify('SHA256');
  verifyTampered.update(tamperedMessage);
  verifyTampered.end();

  const isTamperedValid = verifyTampered.verify(publicKey, signature, 'base64');
  console.log('Tampered signature valid:', isTamperedValid);  // Should be false
}

testSignature();
```

**チェック項目:**
- [ ] 正規のレスポンスの署名が検証される
- [ ] 改ざんされたレスポンスの署名が無効
- [ ] ECDSA P-256 (prime256v1) が使用されている
- [ ] SHA-256ハッシュアルゴリズムが使用されている

---

### Phase 6: ビジネスロジックテスト

#### 6-1. レート制限の検証

**テスト手順:**

```bash
# Freeプランのレート制限テスト (10回/時間)
for i in {1..15}; do
  echo "Request $i:"
  curl -s -X POST http://localhost:3000/api/v1/service/echo \
    -H "Content-Type: application/json" \
    -d '{"message": "test"}' | jq -r '.status, .error'
  sleep 2
done
```

**期待される結果:**
- 11回目以降で429エラー
- retry_after 時間が返される

**チェック項目:**
- [ ] プラン別のレート制限が機能
- [ ] スライディングウィンドウが実装されている
- [ ] レート制限情報がヘッダーに含まれる

---

#### 6-2. デバイス制限の検証

**テスト手順:**

```bash
# 複数デバイスでライセンス有効化 (プランの制限を超える)
for i in {1..5}; do
  curl -X POST http://localhost:3000/api/v1/license/activate \
    -H "Content-Type: application/json" \
    -d '{
      "email": "premium@example.com",
      "password": "premium123",
      "client_id": "device-'$i'",
      "device_fingerprint": "fingerprint-'$i'"
    }' | jq -r '.status, .error, .message'
done
```

**期待される結果:**
- Premiumプラン: 3台まで成功、4台目で拒否
- エラーメッセージ: "Device limit reached"

**チェック項目:**
- [ ] デバイス数制限が機能
- [ ] プラン別の制限値が正しい
- [ ] デバイス管理が適切

---

### Phase 7: ファイル操作テスト

#### 7-1. ライセンスファイルの保護

**テスト手順:**

```bash
# クライアント側のライセンスファイルを確認
cd client
ls -la .license

# パーミッション確認 (Unix系)
stat -f "%A %N" .license
```

**期待される結果:**
- ファイルが存在する
- パーミッション: 600 (所有者のみ読み書き)

**チェック項目:**
- [ ] ライセンスファイルが適切に保護されている
- [ ] 機密情報が暗号化されている
- [ ] .gitignore に追加されている

---

#### 7-2. パストラバーサル攻撃

**テスト手順:**

```bash
# ディレクトリトラバーサルを試行
curl "http://localhost:3000/api/v1/../../../etc/passwd"
curl "http://localhost:3000/api/v1/keys/../../../../etc/passwd"
curl "http://localhost:3000/api/v1/keys/..%2F..%2F..%2Fetc%2Fpasswd"
```

**期待される結果:**
- 404 Not Found が返される
- システムファイルにアクセスできない

**チェック項目:**
- [ ] パストラバーサルが防御されている
- [ ] URLエンコードされたパスも防御
- [ ] 絶対パス指定が防御されている

---

### Phase 8: ネットワークセキュリティテスト

#### 8-1. CORSの検証

**テスト手順:**

```bash
# 異なるオリジンからのリクエスト
curl -X OPTIONS http://localhost:3000/api/v1/health \
  -H "Origin: http://malicious-site.com" \
  -H "Access-Control-Request-Method: GET" \
  -v
```

**期待される結果:**
- CORSヘッダーが返されない、または制限的
- 信頼されたオリジンのみ許可

**チェック項目:**
- [ ] ホワイトリスト方式でオリジンを制限
- [ ] `Access-Control-Allow-Origin: *` が使用されていない
- [ ] Credentialsが適切に制限されている

---

#### 8-2. セキュリティヘッダーの検証

**テスト手順:**

```bash
# セキュリティヘッダーの確認
curl -I http://localhost:3000/api/v1/health
```

**期待されるヘッダー:**
```
Strict-Transport-Security: max-age=31536000; includeSubDomains
X-Frame-Options: DENY
X-Content-Type-Options: nosniff
X-XSS-Protection: 1; mode=block
Referrer-Policy: no-referrer-when-downgrade
Content-Security-Policy: default-src 'self'
```

**チェック項目:**
- [ ] HSTS が有効
- [ ] Clickjacking 対策 (X-Frame-Options)
- [ ] MIME スニッフィング対策 (X-Content-Type-Options)
- [ ] XSS フィルター有効 (X-XSS-Protection)
- [ ] CSP が設定されている

---

## 📊 テスト結果の記録

### テストレポートテンプレート

```markdown
# ペネトレーションテストレポート

## 基本情報
- **テスト実施日**: YYYY-MM-DD
- **テスト実施者**: [名前]
- **対象システム**: ライセンス認証システム
- **テスト環境**: [環境名]

## エグゼクティブサマリー
- 総テスト項目: XX
- 成功: XX
- 失敗: XX
- 重大度高の脆弱性: XX

## 発見された脆弱性

### 1. [脆弱性名]
- **重大度**: Critical / High / Medium / Low
- **CVSS スコア**: X.X
- **影響範囲**: [説明]
- **再現手順**: [手順]
- **修正案**: [提案]

## 推奨事項
1. [推奨事項1]
2. [推奨事項2]

## 結論
[総括]
```

---

## 🔧 使用ツール

### 推奨ツール

1. **Burp Suite Community**: HTTPトラフィック解析
2. **OWASP ZAP**: 自動脆弱性スキャン
3. **Postman**: APIテスト
4. **curl**: コマンドラインHTTPクライアント
5. **jq**: JSONパーサー

### インストール

```bash
# Burp Suite
# https://portswigger.net/burp/communitydownload

# OWASP ZAP
docker pull owasp/zap2docker-stable

# Postman
# https://www.postman.com/downloads/

# jq
brew install jq  # macOS
apt install jq   # Ubuntu/Debian
```

---

## 📞 サポート

脆弱性を発見した場合：

1. **重大な脆弱性**: security@yourdomain.com に即座に連絡
2. **中程度の脆弱性**: GitHub Issues でレポート
3. **軽微な問題**: プルリクエストで修正提案

---

**最終更新**: 2025-01-13
**バージョン**: 1.0.0
