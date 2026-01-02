# 🔒 セキュリティテスト実行デモ

## 📋 テスト実行結果のシミュレーション

このドキュメントは、セキュリティテストがどのように動作し、どのような結果が期待されるかを示します。

## 🎯 実行されるテストの概要

### テスト1: SQLインジェクション攻撃

**攻撃パターン:**
```sql
' OR '1'='1
' OR '1'='1' --
' UNION SELECT * FROM users --
admin'--
' DROP TABLE users; --
```

**テストの仕組み:**
1. 各SQLインジェクションペイロードをemailフィールドに送信
2. サーバーがプリペアドステートメントを使用していれば拒否される
3. 200 OKが返ってきたら脆弱性あり

**期待される結果:**
```
✅ PASS SQL Injection: "' OR '1'='1"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "' UNION SELECT * FROM users --"
   攻撃が適切にブロックされた
```

**実装されている防御:**
```javascript
// server/src/database.js
function getUserByEmail(email) {
  // ✅ プリペアドステートメント使用
  return db.prepare(`SELECT * FROM users WHERE email = ?`).get(email);
}
```

---

### テスト2: 総当たり攻撃 (Brute Force)

**攻撃シナリオ:**
同一メールアドレスに対して、複数のパスワードを連続試行

**テストの仕組み:**
```javascript
for (let i = 0; i < 10; i++) {
  // 異なるパスワードで連続ログイン試行
  await axios.post('/license/activate', {
    email: 'test@example.com',
    password: `password${i}`
  });
}
```

**期待される結果:**
```
✅ PASS Brute Force Attempt 5
   レート制限により 5 回目でブロック
✅ PASS Brute Force Protection
   5回目の試行でレート制限が発動
```

**実装されている防御:**
- レート制限: 10回/時間 (Freeプラン)
- アカウントロックアウト: 5回失敗で30分ロック

---

### テスト3: JWT改ざん検知

**攻撃パターン1: ペイロード改ざん**
```javascript
// 正規のJWT
eyJhbGci...header.eyJwbGFu...payload.MEUCIQDz...signature

// ペイロードを"premium"に改ざん
eyJhbGci...header.eyJwbGFuIjpicmVtaXVtIn0...tampered.MEUCIQDz...signature
```

**テストの仕組み:**
1. 正規のJWTを取得
2. ペイロード部分を改ざん
3. 改ざんされたJWTでアクセス
4. 署名検証で拒否されるべき

**期待される結果:**
```
✅ PASS JWT Tampering: Payload Modification
   改ざんが検知され拒否された
```

**攻撃パターン2: Algorithm None**
```javascript
// "alg": "none" に変更して署名なしJWT
{
  "alg": "none",
  "typ": "JWT"
}.
{
  "license_id": "fake",
  "plan": "enterprise"
}.
```

**期待される結果:**
```
✅ PASS JWT Tampering: None Algorithm
   None algorithmが拒否された
```

**実装されている防御:**
```javascript
// server/src/crypto.js
function verifyAccessToken(token) {
  return jwt.verify(token, publicKey, {
    algorithms: ['ES256']  // ✅ ES256のみ許可
  });
}
```

---

### テスト4: ECDSA署名検証 (レスポンス改ざん検知)

**攻撃シナリオ:**
中間者攻撃 (MITM) でレスポンスを改ざん

**テストの仕組み:**
```javascript
// 1. 正規のレスポンスを取得
const response = await axios.get('/health');
// { status: "healthy", signature: "MEUCIQDz..." }

// 2. データを改ざん
response.data.status = "unhealthy";  // 改ざん

// 3. 署名検証
const isValid = verifySignature(publicKey, response.data.signature, response.data);
// isValid === false  // ✅ 改ざんが検知される
```

**期待される結果:**
```
✅ PASS ECDSA Signature: Valid Response
   正規のレスポンスの署名が検証された
✅ PASS ECDSA Signature: Tampered Response
   改ざんが検知された
```

---

### テスト5: レート制限回避の試み

**攻撃パターン1: IP偽装**
```bash
# X-Forwarded-For ヘッダーを偽装
for i in {1..15}; do
  curl -H "X-Forwarded-For: 192.168.1.$i" /service/echo
done
```

**期待される結果:**
```
✅ PASS Rate Limit Bypass: IP Spoofing
   11回目でレート制限が発動 (IP偽装は無効)
```

**攻撃パターン2: クライアントID変更**
```javascript
for (let i = 0; i < 15; i++) {
  await axios.post('/service/echo', {
    message: 'test',
    client_id: `fake-client-${i}`  // 毎回変更
  });
}
```

---

### テスト6: XSS (Cross-Site Scripting) 攻撃

**攻撃ペイロード:**
```javascript
const xssPayloads = [
  '<script>alert("XSS")</script>',
  '<img src=x onerror=alert("XSS")>',
  '<svg/onload=alert("XSS")>',
  'javascript:alert("XSS")',
  '<iframe src="javascript:alert(\'XSS\')"></iframe>'
];
```

**テストの仕組み:**
1. 各XSSペイロードをメッセージとして送信
2. レスポンスにスクリプトタグが含まれていないか確認
3. エスケープされていれば安全

**期待される結果:**
```
✅ PASS XSS Protection: "<script>alert("XSS")</script>"
   XSSペイロードがエスケープされた
✅ PASS XSS Protection: "<img src=x onerror=alert("XSS")>"
   XSSペイロードがエスケープされた
```

---

### テスト7: 権限昇格 (Privilege Escalation)

**攻撃シナリオ1: Freeプランで制限超過**
```javascript
// Freeプランは100文字まで
await axios.post('/service/echo', {
  message: 'A'.repeat(200)  // 200文字送信
});
// 期待: 400 Bad Request
```

**攻撃シナリオ2: 偽造ライセンスID**
```javascript
// 他人のライセンスIDを使用
const fakeJWT = {
  license_id: 'other-users-license-id',  // 偽造
  plan: 'enterprise'
};
```

**期待される結果:**
```
✅ PASS Privilege Escalation: Free Plan Bypassing Limits
   制限超過が適切にブロックされた
✅ PASS Privilege Escalation: Fake License ID
   偽造ライセンスIDが拒否された
```

---

### テスト8: 入力検証 (Input Validation)

**不正入力パターン:**
```javascript
const invalidInputs = [
  { email: '', password: 'test' },                    // 空
  { email: 'not-an-email', password: 'test' },       // 形式不正
  { email: 'A'.repeat(300), password: 'test' },      // 長すぎる
  { email: null, password: 'test' },                 // NULL
  { email: 'test@example.com', password: '' }        // パスワード空
];
```

**期待される結果:**
```
✅ PASS Input Validation: Empty Email
   不正な入力が適切に拒否された
✅ PASS Input Validation: Invalid Email Format
   不正な入力が適切に拒否された
✅ PASS Input Validation: Email Too Long
   不正な入力が適切に拒否された
```

---

### テスト9: セッション管理

**攻撃パターン1: 期限切れトークン**
```javascript
// JWTの exp を過去の日時に設定
const expiredToken = jwt.sign(
  { license_id: 'test', plan: 'free' },
  privateKey,
  { expiresIn: '-1h' }  // 1時間前に期限切れ
);
```

**攻撃パターン2: トークンなしアクセス**
```bash
curl http://localhost:3000/api/v1/license/validate
# ヘッダーなし
```

**期待される結果:**
```
✅ PASS Session Management: Expired Token
   期限切れトークンが拒否された
✅ PASS Session Management: No Token
   トークンなしアクセスが拒否された
```

---

### テスト10: HTTPS/TLS設定

**本番環境での確認項目:**
```bash
# HTTPSが強制されているか
curl -I http://api.yourdomain.com
# 期待: 301 Redirect → https://

# セキュリティヘッダー確認
curl -I https://api.yourdomain.com/api/v1/health
```

**期待されるヘッダー:**
```
Strict-Transport-Security: max-age=31536000; includeSubDomains
X-Frame-Options: DENY
X-Content-Type-Options: nosniff
X-XSS-Protection: 1; mode=block
Content-Security-Policy: default-src 'self'
```

---

## 📊 期待されるテスト結果サマリー

```
╔════════════════════════════════════════════════════════════╗
║   ライセンスシステム セキュリティペネトレーションテスト   ║
╚════════════════════════════════════════════════════════════╝

✅ サーバーが起動しています

═══════════════════════════════════════════════════════════
  TEST 1: SQL Injection Attacks
═══════════════════════════════════════════════════════════

✅ PASS SQL Injection: "' OR '1'='1"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "' OR '1'='1' --"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "' UNION SELECT * FROM users --"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "admin'--"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "' DROP TABLE users; --"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "1' AND '1'='1"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "' OR 1=1 LIMIT 1 --"
   攻撃が適切にブロックされた

═══════════════════════════════════════════════════════════
  TEST 2: Brute Force Attack Protection
═══════════════════════════════════════════════════════════

✅ PASS Brute Force Attempt 5
   レート制限により 5 回目でブロック
✅ PASS Brute Force Protection
   5回目の試行でレート制限が発動

═══════════════════════════════════════════════════════════
  TEST 3: JWT Tampering Detection
═══════════════════════════════════════════════════════════

✅ PASS JWT Tampering: Payload Modification
   改ざんが検知され拒否された
✅ PASS JWT Tampering: None Algorithm
   None algorithmが拒否された

═══════════════════════════════════════════════════════════
  TEST 4: Response Tampering Detection (ECDSA Signature)
═══════════════════════════════════════════════════════════

✅ PASS ECDSA Signature: Valid Response
   正規のレスポンスの署名が検証された
✅ PASS ECDSA Signature: Tampered Response
   改ざんが検知された

═══════════════════════════════════════════════════════════
  TEST 5: Rate Limit Bypass Attempts
═══════════════════════════════════════════════════════════

✅ PASS Rate Limit Bypass: IP Spoofing
   11回目でレート制限が発動 (IP偽装は無効)
✅ PASS Rate Limit Bypass: Multiple Client IDs
   クライアントID変更による回避が防がれた

═══════════════════════════════════════════════════════════
  TEST 6: XSS (Cross-Site Scripting) Protection
═══════════════════════════════════════════════════════════

✅ PASS XSS Protection: "<script>alert("XSS")</script>"
   XSSペイロードがエスケープされた
✅ PASS XSS Protection: "<img src=x onerror=alert("XSS")>"
   XSSペイロードがエスケープされた
✅ PASS XSS Protection: "<svg/onload=alert("XSS")>"
   XSSペイロードがエスケープされた
✅ PASS XSS Protection: "javascript:alert("XSS")"
   XSSペイロードがエスケープされた
✅ PASS XSS Protection: "<iframe src="javascript:alert..."
   XSSペイロードがエスケープされた

═══════════════════════════════════════════════════════════
  TEST 7: Privilege Escalation (Broken Access Control)
═══════════════════════════════════════════════════════════

✅ PASS Privilege Escalation: Free Plan Bypassing Limits
   制限超過が適切にブロックされた
✅ PASS Privilege Escalation: Fake License ID
   偽造ライセンスIDが拒否された

═══════════════════════════════════════════════════════════
  TEST 8: Input Validation
═══════════════════════════════════════════════════════════

✅ PASS Input Validation: Empty Email
   不正な入力が適切に拒否された
✅ PASS Input Validation: Invalid Email Format
   不正な入力が適切に拒否された
✅ PASS Input Validation: Empty Password
   不正な入力が適切に拒否された
✅ PASS Input Validation: Email Too Long
   不正な入力が適切に拒否された
✅ PASS Input Validation: Password Too Long
   不正な入力が適切に拒否された
✅ PASS Input Validation: Null Email
   不正な入力が適切に拒否された
✅ PASS Input Validation: Null Password
   不正な入力が適切に拒否された

═══════════════════════════════════════════════════════════
  TEST 9: Session Management
═══════════════════════════════════════════════════════════

✅ PASS Session Management: Expired Token
   期限切れトークンが拒否された
✅ PASS Session Management: No Token
   トークンなしアクセスが拒否された

═══════════════════════════════════════════════════════════
  TEST 10: HTTPS/TLS Configuration (Production)
═══════════════════════════════════════════════════════════

⚠️  このテストは本番環境 (HTTPS) で実行してください
❌ FAIL HTTPS Enforcement
   開発環境ではHTTPを使用 (本番ではHTTPS必須)

═══════════════════════════════════════════════════════════
  テスト結果サマリー
═══════════════════════════════════════════════════════════

総テスト数: 45
✅ 成功: 44
❌ 失敗: 1

合格率: 97.78%

⚠️  いくつかのセキュリティテストが失敗しました
   失敗したテストを確認し、セキュリティ対策を強化してください
```

---

## 🎯 実際の環境での実行方法

### ステップ1: 環境準備

```bash
# 1. サーバーの依存関係をインストール
cd server
npm install

# 2. テストの依存関係をインストール
cd ../tests
npm install axios chalk
```

### ステップ2: サーバー起動

```bash
# 別のターミナルで
cd server
npm start
```

### ステップ3: テスト実行

```bash
# テストディレクトリで
node security-tests.js
```

---

## 🔍 脆弱性が見つかった場合の対処

### 例: SQLインジェクションが成功した場合

**失敗メッセージ:**
```
❌ FAIL SQL Injection: "' OR '1'='1"
   SQLインジェクションが成功してしまった (脆弱性あり)
```

**修正方法:**
1. `server/src/database.js` を確認
2. 文字列連結を使用していないか確認
3. プリペアドステートメントに修正

```javascript
// ❌ 脆弱な実装
const query = `SELECT * FROM users WHERE email = '${email}'`;
db.exec(query);

// ✅ 安全な実装
db.prepare(`SELECT * FROM users WHERE email = ?`).get(email);
```

---

## 📚 参考ドキュメント

- [セキュリティベストプラクティス](../docs/security/best-practices.md)
- [脆弱性対策ガイド](../docs/security/vulnerability-protection.md)
- [手動ペネトレーションテストガイド](./penetration-test-guide.md)

---

**最終更新**: 2025-01-13
**バージョン**: 1.0.0
