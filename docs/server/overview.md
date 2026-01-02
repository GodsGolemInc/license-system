# 🖥️ サーバー概要

## 📖 このドキュメントについて

ライセンス認証サーバーの全体的なアーキテクチャ、主要コンポーネント、動作原理を説明します。

## 🎯 サーバーの役割

```mermaid
graph TB
    A[License Server] --> B[認証・認可]
    A --> C[ライセンス管理]
    A --> D[レート制限]
    A --> E[デモサービス]

    B --> F[JWT発行]
    B --> G[署名生成]

    C --> H[発行]
    C --> I[検証]
    C --> J[無効化]

    D --> K[プラン別制限]
    D --> L[リクエストログ]

    E --> M[エコーサービス]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ccffcc
    style D fill:#ffe1e1
    style E fill:#f0f0f0
```

### 主要機能

1. **ライセンス管理**: アクティベーション、検証、無効化
2. **認証・認可**: JWT + ECDSA P-256署名
3. **レート制限**: プラン別のリクエスト数制御
4. **デモサービス**: エコーサービスでライセンス機能を実証

## 🏗️ アーキテクチャ

### ディレクトリ構造

```
server/
├── src/
│   ├── server.js           # メインサーバー（Express）
│   ├── database.js         # SQLiteデータベース管理
│   ├── crypto.js           # ECDSA署名・JWT生成
│   └── middleware.js       # 認証・レートリミット
├── keys/
│   ├── private_key.pem     # ECDSA秘密鍵（Git管理外）
│   └── public_key.pem      # ECDSA公開鍵
├── package.json            # 依存関係
├── .env                    # 環境変数
└── database.sqlite         # データベースファイル（自動生成）
```

### レイヤーアーキテクチャ

```mermaid
graph TB
    A[API Layer] --> B[Middleware Layer]
    B --> C[Business Logic Layer]
    C --> D[Data Access Layer]
    D --> E[Database]

    A1[Express Routes] --> A
    B1[Authentication] --> B
    B2[Rate Limiting] --> B
    B3[Logging] --> B
    C1[License Management] --> C
    C2[User Management] --> C
    C3[Crypto Operations] --> C
    D1[Database Queries] --> D

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ccffcc
    style D fill:#ffe1e1
    style E fill:#f0f0f0
```

## 🧩 主要コンポーネント

### 1. Express Server（server.js）

```mermaid
graph LR
    A[Client Request] --> B[Express App]
    B --> C[Route Handler]
    C --> D[Middleware Chain]
    D --> E[Business Logic]
    E --> F[Response]

    style B fill:#e1f5ff
```

**役割:**
- HTTPリクエストの受信
- ルーティング
- ミドルウェアの適用
- レスポンスの返却

**主要エンドポイント:**
```javascript
POST   /api/v1/license/activate    // ライセンス有効化
GET    /api/v1/license/validate    // ライセンス検証
GET    /api/v1/license/status      // ライセンス状態確認
POST   /api/v1/license/deactivate  // ライセンス無効化
POST   /api/v1/service/echo        // エコーサービス
```

### 2. Database Module（database.js）

```mermaid
graph TB
    A[Database Module] --> B[SQLite3]
    A --> C[Schema Management]
    A --> D[Query Execution]
    A --> E[Data Validation]

    B --> F[Users]
    B --> G[Subscriptions]
    B --> H[Licenses]
    B --> I[Request Logs]

    style A fill:#e1f5ff
    style B fill:#ccffcc
```

**役割:**
- データベース接続管理
- スキーマ作成・マイグレーション
- CRUD操作
- トランザクション管理

**主要テーブル:**
- `users`: ユーザー情報
- `subscriptions`: サブスクリプション情報
- `licenses`: ライセンス情報
- `request_logs`: リクエストログ

### 3. Crypto Module（crypto.js）

```mermaid
graph TB
    A[Crypto Module] --> B[ECDSA Signing]
    A --> C[JWT Operations]
    A --> D[Hash Functions]

    B --> E[Sign Response]
    B --> F[Verify Signature]

    C --> G[Generate Token]
    C --> H[Verify Token]

    D --> I[SHA-256]
    D --> J[bcrypt]

    style A fill:#e1f5ff
    style B fill:#ffe1e1
    style C fill:#fff4e1
```

**役割:**
- ECDSA P-256署名の生成・検証
- JWT（ES256）の発行・検証
- パスワードのハッシュ化・検証
- デバイスフィンガープリント生成

### 4. Middleware（middleware.js）

```mermaid
sequenceDiagram
    participant Request
    participant MW1 as Auth MW
    participant MW2 as Rate MW
    participant MW3 as Log MW
    participant Handler

    Request->>MW1: リクエスト
    MW1->>MW1: JWT検証
    MW1->>MW2: next()
    MW2->>MW2: レート確認
    MW2->>MW3: next()
    MW3->>MW3: ログ記録
    MW3->>Handler: next()
    Handler-->>Request: レスポンス
```

**役割:**
- ライセンス認証
- レートリミット適用
- リクエストロギング
- エラーハンドリング

## 🔄 リクエストフロー

### 全体フロー

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant Express
    participant Middleware
    participant Logic
    participant Database
    participant Crypto

    Client->>Express: HTTP Request
    Express->>Middleware: Apply Middleware Chain
    Middleware->>Middleware: Authentication
    Middleware->>Middleware: Rate Limiting
    Middleware->>Logic: Execute Business Logic
    Logic->>Database: Data Operations
    Database-->>Logic: Data Results
    Logic->>Crypto: Sign Response
    Crypto-->>Logic: Signed Response
    Logic-->>Express: Response Object
    Express-->>Client: HTTP Response
```

### アクティベーションフロー（詳細）

```mermaid
flowchart TB
    A[POST /activate] --> B{入力検証}
    B -->|NG| C[400 Bad Request]
    B -->|OK| D[ユーザー認証]

    D --> E{認証成功？}
    E -->|No| F[401 Unauthorized]
    E -->|Yes| G[サブスクリプション確認]

    G --> H{有効？}
    H -->|No| I[403 Forbidden]
    H -->|Yes| J[JWT生成]

    J --> K[ライセンスDB保存]
    K --> L[ECDSA署名]
    L --> M[201 Created]

    style C fill:#ffcccc
    style F fill:#ffcccc
    style I fill:#ffcccc
    style M fill:#ccffcc
```

## 📡 API設計

### RESTful原則

```mermaid
graph LR
    A[RESTful API] --> B[Resource-Based]
    A --> C[HTTP Methods]
    A --> D[Status Codes]
    A --> E[Stateless]

    B --> F[/licenses]
    B --> G[/users]
    B --> H[/service]

    C --> I[POST: 作成]
    C --> J[GET: 取得]
    C --> K[DELETE: 削除]

    D --> L[200: OK]
    D --> M[401: Unauthorized]
    D --> N[429: Too Many Requests]

    style A fill:#e1f5ff
```

### バージョニング戦略

```
/api/v1/license/activate    ← バージョン番号をURLに含める
/api/v2/license/activate    ← 将来の互換性のため
```

### レスポンス形式

```javascript
// 成功レスポンス
{
  "status": "activated",
  "data": {
    "license_id": "...",
    "activation_key": "...",
    "plan_type": "premium_monthly"
  },
  "signature": "MEUCIQDz7..."  // ECDSA署名
}

// エラーレスポンス
{
  "error": "Rate limit exceeded",
  "code": "RATE_LIMIT_EXCEEDED",
  "details": {
    "limit": 10,
    "window": "1 hour",
    "retry_after": 3540
  }
}
```

## 🔐 セキュリティ

### 多層防御

```mermaid
graph TB
    A[Security Layers] --> B[Transport Layer]
    A --> C[Authentication Layer]
    A --> D[Authorization Layer]
    A --> E[Data Layer]

    B --> F[HTTPS/TLS 1.3]
    C --> G[JWT + ECDSA]
    D --> H[Role-Based Access]
    E --> I[Encrypted Storage]

    style A fill:#e1f5ff
    style B fill:#ffe1e1
    style C fill:#ffe1e1
    style D fill:#ffe1e1
    style E fill:#ffe1e1
```

### 実装されているセキュリティ機能

1. **暗号化通信**: HTTPS/TLS 1.3
2. **署名検証**: ECDSA P-256
3. **トークン認証**: JWT with ES256
4. **パスワードハッシュ**: bcrypt
5. **レート制限**: プラン別制限
6. **入力検証**: バリデーション
7. **SQLインジェクション対策**: プリペアドステートメント
8. **CORS設定**: オリジン制限

## 📊 パフォーマンス

### 最適化手法

```mermaid
graph LR
    A[Performance] --> B[Database Indexing]
    A --> C[Connection Pooling]
    A --> D[Caching]
    A --> E[Async Processing]

    B --> F[license_id index]
    B --> G[timestamp index]

    C --> H[DB Connection Pool]

    D --> I[JWT Verification Cache]

    E --> J[Background Logging]

    style A fill:#e1f5ff
```

### ベンチマーク（参考値）

| エンドポイント | レスポンス時間 | スループット |
|-------------|--------------|------------|
| /activate | ~100ms | 100 req/sec |
| /validate | ~50ms | 200 req/sec |
| /echo | ~30ms | 500 req/sec |

**測定環境:**
- CPU: Intel Core i7
- RAM: 16GB
- DB: SQLite in-memory mode

## 🛠️ 開発ツール

### 使用技術スタック

```javascript
{
  "runtime": "Node.js 16+",
  "framework": "Express.js 4.18+",
  "database": "SQLite3 5.1+",
  "crypto": "jsonwebtoken, Node.js crypto",
  "validation": "express-validator",
  "logging": "winston"
}
```

### 開発コマンド

```bash
# 開発サーバー起動
npm run dev           # nodemon使用（自動リロード）

# 本番サーバー起動
npm start             # 通常起動

# テスト実行
npm test              # Jest使用

# データベースリセット
npm run db:reset      # database.sqliteを削除して再作成

# 鍵ペア再生成
npm run keys:generate # ECDSA P-256鍵ペア生成
```

## 🔍 デバッグ

### ログレベル

```javascript
// 環境変数でログレベル設定
LOG_LEVEL=debug npm start

// ログレベル: error, warn, info, debug
```

### デバッグモード

```bash
# デバッグ情報を詳細に出力
DEBUG=* npm start

# 特定モジュールのみ
DEBUG=license:* npm start
```

## 📈 監視とメトリクス

### 監視項目

```mermaid
graph TB
    A[Monitoring] --> B[Availability]
    A --> C[Performance]
    A --> D[Security]
    A --> E[Business]

    B --> F[Uptime: 99.9%]
    C --> G[Response Time: < 100ms]
    D --> H[Failed Auth: < 1%]
    E --> I[Active Licenses]

    style A fill:#e1f5ff
```

### ヘルスチェック

```bash
# サーバー状態確認
curl http://localhost:3000/health

# レスポンス例
{
  "status": "healthy",
  "uptime": 3600,
  "database": "connected",
  "timestamp": "2025-01-13T18:00:00.000Z"
}
```

## 🚀 デプロイ

### 環境変数

```bash
# .env ファイル
PORT=3000
DATABASE_PATH=./database.sqlite
PRIVATE_KEY_PATH=./keys/private_key.pem
PUBLIC_KEY_PATH=./keys/public_key.pem
JWT_EXPIRATION=365d
LOG_LEVEL=info
NODE_ENV=production
```

### 本番環境推奨設定

```bash
# PM2で起動（プロセス管理）
pm2 start src/server.js --name license-server

# クラスターモード（複数プロセス）
pm2 start src/server.js -i max

# Dockerコンテナ化
docker build -t license-server .
docker run -p 3000:3000 -v /secure/keys:/app/keys license-server
```

## 🔗 関連ドキュメント

- [データベース設計](./database.md) - スキーマ詳細
- [暗号化モジュール](./crypto.md) - ECDSA/JWT実装
- [ミドルウェア](./middleware.md) - 認証・レート制限
- [APIエンドポイント](./endpoints.md) - API詳細仕様

---

**次のステップ**: [データベース設計](./database.md)を読んで、データモデルを理解しましょう。
