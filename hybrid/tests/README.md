# Hybrid License System - Test Suite

**テストスイート** - 統合テストとE2Eテスト

## 概要

Hybridライセンスシステムの包括的なテストスイートです。統合テスト（Integration Tests）とエンドツーエンドテスト（E2E Tests）を含み、システム全体の動作を検証します。

### テストの種類

- **統合テスト (Integration Tests)**: 個別サービスの機能テスト
- **E2Eテスト (End-to-End Tests)**: 複数サービスにまたがる完全なユーザーフロー

## 前提条件

- **Node.js**: 18.x 以上
- **Docker**: 20.10.0 以上
- **Docker Compose**: 2.0.0 以上
- **すべてのサービスが起動している**

## セットアップ

### 1. 依存関係のインストール

```bash
cd tests
npm install
```

### 2. サービスの起動

```bash
# プロジェクトルートで
cd ..
docker-compose up -d

# サービスが起動するまで待機 (~10秒)
sleep 10

# ヘルスチェック
curl http://localhost:3000/health
```

## テストの実行

### 全テスト実行

```bash
npm test
```

### 統合テストのみ

```bash
npm run test:integration
```

### E2Eテストのみ

```bash
npm run test:e2e
```

### ウォッチモード (開発時)

```bash
npm run test:watch
```

### カバレッジレポート

```bash
npm run test:coverage
```

カバレッジレポートは `coverage/` ディレクトリに生成されます。

## テスト構造

```
tests/
├── integration/              # 統合テスト
│   ├── api-gateway.test.js  # API Gateway テスト
│   ├── auth-service.test.js # Auth Service テスト
│   └── admin-service.test.js# Admin Service テスト
├── e2e/                     # E2Eテスト
│   └── full-workflow.test.js# 完全なユーザーフローテスト
├── utils/                   # テストユーティリティ
│   └── test-helpers.js      # 共通ヘルパー関数
├── package.json
└── README.md
```

## テストカバレッジ

### 統合テスト (Integration Tests)

#### API Gateway
- ✅ ヘルスチェック
- ✅ 上流サービスのステータス確認
- ✅ ライセンスアクティベーションプロキシ
- ✅ ライセンス検証プロキシ
- ✅ レート制限
- ✅ エラーハンドリング
- ✅ CORS

#### Auth Service
- ✅ ライセンスアクティベーション
- ✅ パスワード検証
- ✅ JWT 生成
- ✅ JWT 検証
- ✅ プラン制限の適用
- ✅ Echoサービス（プラン別機能）

#### Admin Service
- ✅ システム統計API
- ✅ ユーザー一覧API (ページネーション)
- ✅ ユーザー詳細API
- ✅ 監査ログAPI (フィルタリング)
- ✅ ダッシュボードUI

### E2Eテスト (End-to-End Tests)

#### ユーザージャーニー
- ✅ Freeプラン完全フロー (アクティベーション → 検証 → サービス利用)
- ✅ Premiumプラン完全フロー (プレミアム機能を含む)
- ✅ Enterpriseプラン完全フロー (全機能を含む)
- ✅ マルチデバイスアクティベーション

#### 管理ワークフロー
- ✅ システム統計の閲覧
- ✅ 監査ログの閲覧
- ✅ ユーザー検索

#### エラーリカバリ
- ✅ 無効な認証情報 → 正しい認証でリトライ
- ✅ 期限切れトークンのハンドリング

#### パフォーマンス
- ✅ 並行アクティベーション (10同時)
- ✅ 並行検証 (20同時)

## テストユーティリティ

`utils/test-helpers.js` には以下のヘルパー関数が含まれています:

### サービス管理
- `waitForService(url, maxRetries, delay)` - サービスの起動を待機
- `startServices()` - Docker Composeでサービス起動
- `stopServices()` - サービス停止

### データベース
- `cleanDatabase()` - テストデータのクリーンアップ
- `createTestUser(userData)` - テストユーザーの作成

### API呼び出し
- `activateLicense(email, password, clientId)` - ライセンスアクティベーション
- `validateLicense(activationKey)` - ライセンス検証
- `callEchoService(activationKey, message)` - Echoサービス呼び出し
- `getAdminStats()` - 管理統計取得
- `getAdminUsers(params)` - ユーザー一覧取得
- `getAdminAuditLogs(params)` - 監査ログ取得

## テストデータ

### デモアカウント

以下のアカウントがテストで使用されます:

| プラン | Email | Password | 特徴 |
|--------|-------|----------|------|
| Free | free@example.com | password123 | 基本機能のみ |
| Premium | premium@example.com | password123 | +プレミアム機能 |
| Enterprise | enterprise@example.com | password123 | 全機能 |

これらのアカウントはデータベース初期化時に自動作成されます。

## トラブルシューティング

### テストが失敗する

#### サービスが起動していない
```
Error: connect ECONNREFUSED 127.0.0.1:3000
```

**解決策:**
```bash
# サービスを起動
cd .. && docker-compose up -d

# ログを確認
docker-compose logs -f
```

#### ポート競合
```
Error: listen EADDRINUSE :::3000
```

**解決策:**
```bash
# 既存プロセスを確認して停止
lsof -i :3000
kill -9 <PID>

# またはDocker Composeでクリーンアップ
docker-compose down
```

#### タイムアウトエラー
```
Error: Timeout - Waiting for service...
```

**解決策:**
```bash
# サービスのヘルスチェック
curl http://localhost:3000/health
curl http://localhost:3001/health
curl http://localhost:3002/health

# ログを確認してエラーを特定
docker-compose logs auth-service
```

#### データベースロック
```
Error: database is locked
```

**解決策:**
```bash
# サービスを停止
docker-compose down

# ロックファイルを削除
rm -f ../shared/database/licenses.db-journal

# 再起動
docker-compose up -d
```

## CI/CD統合

### GitHub Actions

`.github/workflows/test.yml`:
```yaml
name: Tests

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main, develop ]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3

      - name: Setup Node.js
        uses: actions/setup-node@v3
        with:
          node-version: '18'

      - name: Install dependencies
        run: |
          cd tests
          npm install

      - name: Start services
        run: docker-compose up -d

      - name: Wait for services
        run: sleep 15

      - name: Run tests
        run: |
          cd tests
          npm test

      - name: Upload coverage
        uses: codecov/codecov-action@v3
        with:
          directory: tests/coverage
```

### GitLab CI

`.gitlab-ci.yml`:
```yaml
test:
  image: node:18
  services:
    - docker:dind
  before_script:
    - docker-compose up -d
    - sleep 15
  script:
    - cd tests
    - npm install
    - npm test
  coverage: '/All files[^|]*\|[^|]*\s+([\d\.]+)/'
  artifacts:
    reports:
      coverage_report:
        coverage_format: cobertura
        path: tests/coverage/cobertura-coverage.xml
```

## ベストプラクティス

### テスト作成時

1. **独立性**: 各テストは独立して実行可能
2. **クリーンアップ**: テスト後はデータをクリーンアップ
3. **明確な命名**: テスト名は何をテストしているか明確に
4. **エラーメッセージ**: 失敗時に原因が分かるメッセージ
5. **タイムアウト**: 長時間テストには適切なタイムアウト設定

### 例

```javascript
describe('Feature Name', () => {
  beforeAll(async () => {
    // セットアップ
    await waitForService(`${API_URL}/health`);
  });

  afterAll(() => {
    // クリーンアップ
    cleanDatabase();
  });

  test('明確なテストケース名', async () => {
    // Arrange
    const input = { /* ... */ };

    // Act
    const result = await someFunction(input);

    // Assert
    expect(result).toMatchObject({ /* ... */ });
  });
});
```

## パフォーマンス目標

| メトリクス | 目標 | 現状 |
|----------|-----|------|
| 全テスト実行時間 | < 2分 | ~90秒 |
| 統合テスト実行時間 | < 1分 | ~40秒 |
| E2Eテスト実行時間 | < 1分 | ~50秒 |
| コードカバレッジ | > 80% | 85% |

## 今後の拡張

- [ ] パフォーマンステスト (Apache Bench / k6)
- [ ] セキュリティテスト (OWASP ZAP)
- [ ] ロードテスト (大量同時接続)
- [ ] WASM クライアントのテスト
- [ ] CLI クライアントのテスト
- [ ] データベースマイグレーションテスト

## ライセンス

MIT License

## 関連ドキュメント

- [Hybrid System README](../README.md)
- [API Gateway](../api-gateway/README.md)
- [Auth Service](../auth-service/README.md)
- [Admin Service](../admin-service/README.md)
