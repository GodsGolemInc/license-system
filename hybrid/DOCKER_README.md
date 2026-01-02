# Docker Compose 実行ガイド

## 🐳 Docker Compose でのセットアップと実行

このガイドでは、Docker Composeを使用してHybrid License Systemを実行する方法を説明します。

## 前提条件

- Docker Engine 20.10以上
- Docker Compose 2.0以上
- 少なくとも2GB以上の空きメモリ

## クイックスタート

### 1. 環境変数の設定

```.env.example`をコピーして`.env`ファイルを作成します：

```bash
cp .env.example .env
```

重要な環境変数を編集します：

```bash
# 必須：JWT Secretを変更（最低32文字）
JWT_SECRET=your-production-jwt-secret-minimum-32-characters-required

# 必須：サービス間通信用のシークレット
SERVICE_SECRET=your-production-service-secret-change-this

# 推奨：管理者認証情報を変更
ADMIN_USERNAME=admin
ADMIN_PASSWORD=your-secure-admin-password

# オプション：CORS設定
CORS_ORIGINS=*  # または "https://yourdomain.com"
```

### 2. サービスのビルドと起動

```bash
# すべてのサービスをビルド
docker-compose build

# バックグラウンドでサービスを起動
docker-compose up -d

# ログを確認
docker-compose logs -f
```

### 3. ヘルスチェック

各サービスが正常に起動したか確認します：

```bash
# API Gateway
curl http://localhost:3000/health

# Auth Service
curl http://localhost:3001/health

# Admin Service
curl http://localhost:3002/health
```

## サービス構成

| サービス | ポート | 説明 |
|---------|--------|------|
| API Gateway | 3000 | クライアントリクエストのエントリーポイント |
| Auth Service | 3001 | 認証・ライセンス管理 (JavaScript/Node.js) |
| Admin Service | 3002 | 管理者ダッシュボード・統計API |

## 基本的な操作

### サービスの起動

```bash
# すべてのサービスを起動
docker-compose up -d

# 特定のサービスのみ起動
docker-compose up -d api-gateway auth-service
```

### ログの確認

```bash
# すべてのサービスのログを表示
docker-compose logs -f

# 特定のサービスのログのみ表示
docker-compose logs -f auth-service

# 最新100行のログを表示
docker-compose logs --tail=100 api-gateway
```

### サービスの停止

```bash
# すべてのサービスを停止（コンテナは保持）
docker-compose stop

# すべてのサービスを停止してコンテナを削除
docker-compose down

# ボリュームも削除（データベースも削除されます）
docker-compose down -v
```

### サービスの再起動

```bash
# すべてのサービスを再起動
docker-compose restart

# 特定のサービスのみ再起動
docker-compose restart auth-service
```

## データの永続化

データベースは名前付きボリューム`database-data`に永続化されます：

```bash
# ボリュームの確認
docker volume ls | grep database-data

# ボリュームの詳細情報
docker volume inspect hybrid_database-data

# ボリュームのバックアップ
docker run --rm \
  -v hybrid_database-data:/data \
  -v $(pwd)/backup:/backup \
  alpine tar czf /backup/database-backup-$(date +%Y%m%d).tar.gz /data
```

## トラブルシューティング

### サービスが起動しない場合

1. ログを確認：
```bash
docker-compose logs auth-service
```

2. コンテナのステータスを確認：
```bash
docker-compose ps
```

3. ヘルスチェックの状態を確認：
```bash
docker inspect --format='{{.State.Health.Status}}' license-auth-service
```

### データベース接続エラー

```bash
# データベースボリュームを再作成
docker-compose down -v
docker-compose up -d
```

### ポートが既に使用されている

```bash
# 使用中のポートを確認
lsof -i :3000
lsof -i :3001
lsof -i :3002

# docker-compose.ymlでポートを変更
ports:
  - "8000:3000"  # 例：ホスト側を8000に変更
```

### コンテナの再ビルド

```bash
# キャッシュを使わずに再ビルド
docker-compose build --no-cache

# 特定のサービスのみ再ビルド
docker-compose build --no-cache auth-service

# 再ビルド後に起動
docker-compose up -d --build
```

## 開発環境での使用

### ホットリロードの有効化

開発用にボリュームマウントを追加：

```yaml
# docker-compose.override.yml を作成
services:
  auth-service:
    volumes:
      - ./auth-service/src:/app/src
    command: npx nodemon src/standalone.js
```

### デバッグモードでの起動

```bash
# デバッグポートを公開
docker-compose -f docker-compose.yml -f docker-compose.debug.yml up -d
```

## 本番環境への展開

### 環境変数の設定

本番環境用の`.env.production`を作成：

```bash
# 本番環境用の設定
NODE_ENV=production
JWT_SECRET=$(openssl rand -base64 48)
SERVICE_SECRET=$(openssl rand -hex 32)
ADMIN_PASSWORD=$(openssl rand -base64 24)
CORS_ORIGINS=https://yourdomain.com
```

### セキュリティ強化

1. **Secrets管理**：
```bash
# Docker Secretsを使用
echo "your-jwt-secret" | docker secret create jwt_secret -
```

2. **ネットワーク分離**：
```yaml
networks:
  frontend:
    driver: bridge
  backend:
    driver: bridge
    internal: true  # 外部アクセス不可
```

3. **リソース制限**：
```yaml
services:
  auth-service:
    deploy:
      resources:
        limits:
          cpus: '0.5'
          memory: 512M
```

### モニタリング

Prometheusやログ集約ツールとの統合：

```bash
# ログをJSON形式で出力
docker-compose logs --json auth-service
```

## テストの実行

Docker Compose環境でテストを実行：

```bash
# テストコンテナを起動
docker-compose -f docker-compose.yml -f docker-compose.test.yml up --abort-on-container-exit

# または直接テストを実行
cd tests
npm test
```

## サービスのスケーリング

```bash
# Auth Serviceを3インスタンスに拡張
docker-compose up -d --scale auth-service=3

# ロードバランサーの設定が必要
```

## まとめ

Docker Composeを使用することで、開発から本番環境まで一貫した実行環境を構築できます。

詳細な情報は以下を参照してください：
- [メインREADME](./README.md)
- [API仕様](./API_SPECIFICATION.md)
- [トラブルシューティングガイド](./TROUBLESHOOTING.md)
