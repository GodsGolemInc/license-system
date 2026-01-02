# 🔒 セキュリティテストガイド

## 📖 概要

このディレクトリには、ライセンスシステムのセキュリティを検証するための包括的なテストスイートが含まれています。

## 🎯 テストの目的

- **脆弱性の早期発見**: OWASP Top 10を含む一般的な脆弱性を検出
- **防御機能の検証**: 実装したセキュリティ対策が正しく動作するか確認
- **継続的なセキュリティ**: CI/CDパイプラインに統合して継続的に監視

## 📋 テストカバレッジ

### 自動テスト (security-tests.js)

| # | テスト項目 | 検証内容 | OWASP |
|---|----------|---------|-------|
| 1 | SQLインジェクション | プリペアドステートメントによる防御 | A03 |
| 2 | 総当たり攻撃 | レート制限とアカウントロックアウト | A07 |
| 3 | JWT改ざん | 署名検証とアルゴリズム制限 | A08 |
| 4 | レスポンス改ざん | ECDSA署名による完全性保証 | A08 |
| 5 | レート制限回避 | IP偽装やクライアントID変更の防御 | - |
| 6 | XSS攻撃 | 入力サニタイゼーションとエスケープ | A03 |
| 7 | 権限昇格 | アクセス制御とプラン別制限 | A01 |
| 8 | 入力検証 | バリデーションとフォーマットチェック | A03 |
| 9 | セッション管理 | トークン有効期限と無効化 | A07 |
| 10 | HTTPS設定 | TLS強制とセキュリティヘッダー | A02, A05 |

## 🚀 クイックスタート

### 1. 依存関係のインストール

```bash
cd tests
npm install axios chalk
```

### 2. サーバーの起動

```bash
# 別のターミナルで
cd server
npm start
```

### 3. テストの実行

```bash
node security-tests.js
```

### 期待される出力

```
╔════════════════════════════════════════════════════════════╗
║   ライセンスシステム セキュリティペネトレーションテスト   ║
╚════════════════════════════════════════════════════════════╝

⚠️  このテストは攻撃シミュレーションを含みます
⚠️  テスト環境でのみ実行してください

✅ サーバーが起動しています

═══════════════════════════════════════════════════════════
  TEST 1: SQL Injection Attacks
═══════════════════════════════════════════════════════════

✅ PASS SQL Injection: "' OR '1'='1"
   攻撃が適切にブロックされた
✅ PASS SQL Injection: "' OR '1'='1' --"
   攻撃が適切にブロックされた
...

═══════════════════════════════════════════════════════════
  テスト結果サマリー
═══════════════════════════════════════════════════════════

総テスト数: 45
✅ 成功: 43
❌ 失敗: 2

合格率: 95.56%

⚠️  いくつかのセキュリティテストが失敗しました
   失敗したテストを確認し、セキュリティ対策を強化してください
```

## 📊 テスト結果の解釈

### ✅ 成功 (PASS)

セキュリティ対策が正しく機能しています。攻撃が適切にブロックされました。

### ❌ 失敗 (FAIL)

脆弱性が検出されました。以下の対応が必要です：

1. **失敗の詳細を確認**: テスト出力の詳細メッセージを読む
2. **該当コードを特定**: 脆弱な実装箇所を探す
3. **修正を実施**: セキュリティドキュメントを参照して修正
4. **再テスト**: 修正後に再度テストを実行

## 🔍 個別テストの実行

特定のテストのみを実行したい場合は、コードを編集してください：

```javascript
// security-tests.js の最後の部分

async function runAllTests() {
  // ... (省略)

  // 特定のテストのみ実行
  await testSQLInjection();
  // await testBruteForce();  // コメントアウトして無効化
  // await testJWTTampering();

  // ... (省略)
}
```

## 🛠️ カスタムテストの追加

新しいセキュリティテストを追加する場合：

```javascript
// テスト関数のテンプレート
async function testYourFeature() {
  sectionHeader('TEST X: Your Feature Name');

  try {
    // 攻撃シミュレーション
    const response = await axios.post(`${BASE_URL}/your-endpoint`, {
      malicious: 'payload'
    });

    // 攻撃が成功した場合は脆弱性あり
    testResult(
      'Your Feature: Attack Scenario',
      false,
      '攻撃が成功した (脆弱性あり)'
    );

  } catch (error) {
    // エラーが返ってきた場合は正常
    if (error.response && error.response.status === 400) {
      testResult(
        'Your Feature: Attack Scenario',
        true,
        '攻撃が適切にブロックされた'
      );
    }
  }
}

// runAllTests() に追加
await testYourFeature();
```

## 📝 手動ペネトレーションテスト

自動テストでカバーできない項目については、手動テストを実施してください。

### テスト手順書

1. [手動ペネトレーションテストガイド](./penetration-test-guide.md)を参照
2. チェックリストに従ってテストを実施
3. 発見した問題を記録
4. セキュリティチームにレポート

## 🔄 CI/CDへの統合

GitHub Actions での実行例：

```yaml
# .github/workflows/security-tests.yml
name: Security Tests

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

jobs:
  security-tests:
    runs-on: ubuntu-latest

    steps:
      - uses: actions/checkout@v3

      - name: Setup Node.js
        uses: actions/setup-node@v3
        with:
          node-version: '18'

      - name: Install Server Dependencies
        working-directory: ./server
        run: npm install

      - name: Install Test Dependencies
        working-directory: ./tests
        run: npm install axios chalk

      - name: Start Server
        working-directory: ./server
        run: npm start &

      - name: Wait for Server
        run: sleep 5

      - name: Run Security Tests
        working-directory: ./tests
        run: node security-tests.js

      - name: Upload Test Results
        if: always()
        uses: actions/upload-artifact@v3
        with:
          name: security-test-results
          path: tests/results.txt
```

## 🚨 アラートと通知

### Slack通知の設定

テスト失敗時にSlackに通知する場合：

```javascript
// security-tests.js の最後に追加

async function notifySlack(results) {
  if (results.failed > 0) {
    const webhookUrl = process.env.SLACK_WEBHOOK_URL;

    await axios.post(webhookUrl, {
      text: `⚠️ セキュリティテスト失敗: ${results.failed}/${results.total}`,
      blocks: [
        {
          type: 'section',
          text: {
            type: 'mrkdwn',
            text: `*セキュリティテスト結果*\n成功: ${results.passed}\n失敗: ${results.failed}\n合格率: ${((results.passed / results.total) * 100).toFixed(2)}%`
          }
        }
      ]
    });
  }
}

// runAllTests() の最後に追加
await notifySlack(results);
```

## 📚 追加リソース

### ドキュメント

- [セキュリティベストプラクティス](../docs/security/best-practices.md)
- [脆弱性対策ガイド](../docs/security/vulnerability-protection.md)
- [鍵管理ガイド](../docs/security/key-management.md)

### 外部ツール

```bash
# OWASP ZAP (動的スキャン)
docker run -t owasp/zap2docker-stable zap-baseline.py -t http://localhost:3000

# npm audit (依存関係の脆弱性)
cd server && npm audit

# Snyk (継続的監視)
snyk test
snyk monitor
```

## ⚠️ 重要な注意事項

### 本番環境でのテスト

- **絶対に本番環境でペネトレーションテストを実行しないでください**
- テスト環境またはステージング環境のみで実行
- 本番環境のテストが必要な場合は、事前に関係者全員の承認を得る

### 法的考慮事項

- 自分が管理するシステムのみをテスト
- 第三者のシステムに対する攻撃シミュレーションは違法
- ペネトレーションテストは適切な許可の下で実施

### 倫理的ハッキング

このテストは「ホワイトハット」の精神で実施してください：

- ✅ システムのセキュリティを向上させる目的
- ✅ 発見した脆弱性を責任を持って報告
- ❌ 悪意を持った攻撃や不正アクセス

## 🆘 トラブルシューティング

### テストが実行できない

```bash
# サーバーが起動しているか確認
curl http://localhost:3000/api/v1/health

# ポートが使用されているか確認
lsof -i :3000

# 依存関係を再インストール
cd tests
rm -rf node_modules
npm install axios chalk
```

### テストが全て失敗する

```bash
# サーバーのログを確認
cd server
npm start

# 別のターミナルでテスト実行
cd tests
node security-tests.js
```

### 特定のテストが失敗する

1. 失敗したテストのコードを確認
2. サーバー側の実装を確認
3. セキュリティドキュメントを参照
4. 必要に応じて修正

## 📞 サポート

問題が発生した場合：

1. [GitHub Issues](https://github.com/yourproject/issues)で報告
2. セキュリティ関連の問題は security@yourdomain.com に連絡
3. ドキュメントを確認: `docs/`ディレクトリ

---

**最終更新**: 2025-01-13
**バージョン**: 1.0.0
