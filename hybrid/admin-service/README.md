# Admin Service

**管理サービス** - ライセンスシステムのダッシュボードと管理APIを提供

## 概要

Admin ServiceはHybridライセンスシステムのバックオフィス機能を提供するマイクロサービスです。Web UIダッシュボードと管理用REST APIを統合し、システム全体の監視と管理を可能にします。

### 主な機能

- **📊 リアルタイムダッシュボード**: ユーザー・ライセンス統計の可視化
- **👥 ユーザー管理**: ユーザー一覧、詳細情報、検索機能
- **📝 監査ログ**: システム全体のアクティビティログ閲覧
- **📈 統計API**: システムメトリクスの取得とモニタリング
- **🔍 フィルタリング**: 柔軟な検索とページネーション
- **⚡ 自動更新**: 30秒ごとのダッシュボード自動更新

## アーキテクチャ

```
┌─────────────────┐
│  Web Browser    │
│  (Dashboard UI) │
└────────┬────────┘
         │ HTTP
         ▼
┌─────────────────────────────┐
│    Admin Service (Port 3002) │
│  ┌─────────────────────────┐ │
│  │  Express.js Server      │ │
│  ├─────────────────────────┤ │
│  │  Static File Serving    │ │  → Dashboard HTML/CSS/JS
│  │  REST API Routes        │ │  → /api/v1/admin/*
│  │  Database Access        │ │  → better-sqlite3
│  └─────────────────────────┘ │
└──────────────┬──────────────┘
               │
               ▼
        ┌─────────────┐
        │  SQLite DB  │
        │ (Shared)    │
        └─────────────┘
```

## API エンドポイント

### Health Check
```
GET /health
```
**Response:**
```json
{
  "service": "admin-service",
  "status": "healthy",
  "version": "1.0.0",
  "timestamp": "2025-06-24T12:00:00.000Z",
  "uptime": 123.456
}
```

### 統計情報取得
```
GET /api/v1/admin/stats
```
**Response:**
```json
{
  "success": true,
  "data": {
    "totalUsers": 150,
    "activeUsers": 75,
    "totalLicenses": 200,
    "activeLicenses": 180,
    "planDistribution": {
      "free": 50,
      "premium_monthly": 30,
      "enterprise_monthly": 20
    },
    "requestsLastHour": 1234,
    "requestsLastDay": 15678,
    "averageResponseTime": 120
  },
  "timestamp": "2025-06-24T12:00:00.000Z"
}
```

### ユーザー一覧取得
```
GET /api/v1/admin/users?page=1&limit=10&search=example
```
**Query Parameters:**
- `page` (optional): ページ番号 (default: 1)
- `limit` (optional): 1ページあたりの件数 (default: 50, max: 200)
- `search` (optional): メールアドレスの部分一致検索

**Response:**
```json
{
  "success": true,
  "data": {
    "users": [
      {
        "user_id": "uuid",
        "email": "user@example.com",
        "created_at": "2025-01-01T00:00:00.000Z",
        "last_login": "2025-06-24T12:00:00.000Z",
        "is_active": 1,
        "role": "user",
        "plan_type": "premium_monthly",
        "license_count": 3
      }
    ],
    "pagination": {
      "page": 1,
      "limit": 10,
      "total": 150,
      "totalPages": 15
    }
  }
}
```

### ユーザー詳細取得
```
GET /api/v1/admin/users/:userId
```
**Response:**
```json
{
  "success": true,
  "data": {
    "user": { /* user object */ },
    "subscriptions": [ /* subscription array */ ],
    "licenses": [ /* license array */ ],
    "loginAttempts": [ /* last 10 login attempts */ ]
  }
}
```

### 監査ログ取得
```
GET /api/v1/admin/audit-logs?page=1&limit=50&userId=uuid&action=login&serviceName=auth-service&status=success
```
**Query Parameters:**
- `page` (optional): ページ番号
- `limit` (optional): 1ページあたりの件数 (max: 200)
- `userId` (optional): ユーザーIDでフィルタ
- `action` (optional): アクション名でフィルタ
- `serviceName` (optional): サービス名でフィルタ (api-gateway, auth-service, admin-service)
- `status` (optional): ステータスでフィルタ (success, failure)

**Response:**
```json
{
  "success": true,
  "data": {
    "logs": [
      {
        "id": 1,
        "user_id": "uuid",
        "action": "login",
        "service_name": "auth-service",
        "status": "success",
        "timestamp": "2025-06-24T12:00:00.000Z"
      }
    ],
    "pagination": {
      "page": 1,
      "limit": 50,
      "total": 500,
      "totalPages": 10
    }
  }
}
```

## ダッシュボード機能

ブラウザで `http://localhost:3002/` にアクセスすると、管理ダッシュボードが表示されます。

### 機能一覧
1. **統計カード**
   - 総ユーザー数
   - アクティブユーザー数（過去30日間のログイン）
   - 総ライセンス数
   - アクティブライセンス数

2. **ユーザー一覧テーブル**
   - メールアドレス
   - プランタイプ
   - ライセンス数
   - 最終ログイン
   - ステータス（Active/Inactive）

3. **アクティビティログテーブル**
   - タイムスタンプ
   - アクション
   - サービス名
   - ステータス

4. **自動更新**
   - 30秒ごとにデータ自動更新

## セットアップ

### 前提条件
- Node.js 20.x 以上
- SQLite3
- 共有データベースファイル (hybrid/shared/database/licenses.db)

### インストール

```bash
cd admin-service
npm install
```

### 環境変数

`.env` ファイルを作成:
```bash
# Server
PORT=3002
NODE_ENV=production

# Database
DATABASE_PATH=../shared/database/licenses.db

# Pagination
PAGINATION_DEFAULT_LIMIT=50
PAGINATION_MAX_LIMIT=200

# CORS
CORS_ORIGIN=http://localhost:3000
```

### スタンドアロン実行

```bash
# 開発モード (nodemon)
npm run dev

# 本番モード
npm start
```

### Docker実行

```bash
# ビルド
docker build -t admin-service .

# 実行
docker run -d \
  --name admin-service \
  -p 3002:3002 \
  -v $(pwd)/../shared/database:/app/shared/database \
  -e DATABASE_PATH=/app/shared/database/licenses.db \
  admin-service
```

### Docker Compose実行

プロジェクトルートで:
```bash
docker-compose up -d admin-service
```

## 開発

### ディレクトリ構造

```
admin-service/
├── src/
│   ├── server.js          # Express サーバーエントリーポイント
│   ├── config.js          # 設定管理
│   ├── routes/
│   │   ├── health.js      # ヘルスチェック
│   │   ├── stats.js       # 統計API
│   │   ├── users.js       # ユーザー管理API
│   │   └── audit.js       # 監査ログAPI
│   └── dashboard/
│       └── index.html     # ダッシュボードUI
├── package.json
├── Dockerfile
└── README.md
```

### 開発モード

```bash
npm run dev
```

ファイル変更を検出して自動再起動します。

### テスト

```bash
# ヘルスチェック
curl http://localhost:3002/health

# 統計取得
curl http://localhost:3002/api/v1/admin/stats

# ユーザー一覧
curl "http://localhost:3002/api/v1/admin/users?limit=5"

# ダッシュボード
open http://localhost:3002/
```

## データベース

Admin Serviceは読み取り専用モードでSQLiteデータベースにアクセスします。

### 使用テーブル
- `users` - ユーザー情報
- `subscriptions` - サブスクリプション情報
- `licenses` - ライセンス情報
- `login_attempts` - ログイン試行履歴
- `audit_logs` - 監査ログ（マイクロサービス固有）

### 読み取り専用設定

```javascript
const db = new Database(config.database.path, { readonly: true });
```

これにより、Admin Service経由での不正なデータ変更を防止します。

## セキュリティ

### 実装済み
- ✅ 読み取り専用データベースアクセス
- ✅ 入力値のバリデーション
- ✅ SQLインジェクション対策（プリペアドステートメント）
- ✅ ページネーション制限（最大200件）
- ✅ CORS設定
- ✅ ヘルスチェックエンドポイント

### 推奨追加対策
- 🔒 認証・認可の実装（APIキー、JWT検証）
- 🔒 HTTPS/TLS暗号化
- 🔒 レート制限
- 🔒 監査ログへの管理操作記録
- 🔒 CSRFトークン（POST/PUT/DELETE操作時）

## トラブルシューティング

### データベース接続エラー
```
❌ Failed to open database: unable to open database file
```
**解決策**: DATABASE_PATHが正しいか確認、データベースファイルが存在するか確認

### ポート衝突
```
Error: listen EADDRINUSE :::3002
```
**解決策**: 別のプロセスがポート3002を使用中。`lsof -i :3002` でプロセスを確認

### ダッシュボードが表示されない
**解決策**: `src/dashboard/index.html` が存在するか確認、静的ファイル配信設定を確認

## パフォーマンス

- **起動時間**: ~100ms
- **メモリ使用量**: ~50MB
- **レスポンスタイム**:
  - 統計API: ~10ms
  - ユーザー一覧: ~20ms (50件)
  - 監査ログ: ~15ms (50件)

## ライセンス

MIT License

## 関連ドキュメント

- [Hybrid System README](../README.md)
- [API Gateway](../api-gateway/README.md)
- [Auth Service](../auth-service/README.md)
- [Database Schema](../shared/database/schema.sql)
