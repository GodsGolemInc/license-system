# Hybrid License System CLI

**コマンドラインクライアント** - Hybridライセンスシステム用CLI

## 概要

Hybrid License System CLIは、ライセンスのアクティベーション、検証、管理を行うためのコマンドラインツールです。API Gatewayと通信し、ユーザーフレンドリーなインターフェースでライセンス操作を提供します。

### 主な機能

- **🔐 ライセンスアクティベーション**: メール・パスワードでライセンス取得
- **✅ ライセンス検証**: JWT トークンの検証とプラン情報表示
- **🔊 Echoサービス**: プラン別機能のデモ実行
- **⚙️ 設定管理**: アクティベーションキーの永続化
- **🏥 ヘルスチェック**: API Gateway の状態確認
- **📊 情報表示**: 保存されたライセンス情報の表示

## インストール

### 前提条件
- Node.js 18.x 以上
- npm または yarn

### セットアップ

```bash
cd clients/cli
npm install

# グローバルインストール (オプション)
npm link
```

### 環境変数 (オプション)

`.env` ファイルを作成してデフォルト設定を上書き可能:
```bash
API_BASE_URL=http://localhost:3000
TIMEOUT=10000
```

## 使い方

### 基本コマンド

```bash
# ヘルプ表示
license-cli --help

# バージョン確認
license-cli --version

# API Gateway のヘルスチェック
license-cli health
```

### ライセンスアクティベーション

```bash
license-cli activate \
  --email user@example.com \
  --password yourpassword \
  --client-id my-laptop-001
```

**出力例:**
```
✅ License activated successfully!

📋 License Information:
   Email:        user@example.com
   User ID:      550e8400-e29b-41d4-a716-446655440000
   Plan:         premium_monthly
   License ID:   license-abc-123
   Client ID:    my-laptop-001
   Activated At: 6/24/2025, 12:00:00 PM

   Config stored at: ~/.config/hybrid-license-cli/config.json

💡 Tip: Use "license-cli validate" to check your license status
```

アクティベーションキー（JWT）は自動的に設定ファイルに保存されます。

### ライセンス検証

```bash
license-cli validate
```

**出力例:**
```
✅ License is valid!

👤 User Information:
   Email:    user@example.com
   User ID:  550e8400-e29b-41d4-a716-446655440000
   Plan:     premium_monthly

📊 Plan Details:
   Name:        Premium (Monthly)
   Description: Full access with priority support
   Price:       $29.99/month

⚙️  Plan Limits:
   Max Licenses:   5
   API Rate Limit: 1000 req/min
   Support Level:  priority

✨ Features:
   ✅ Advanced API Access
   ✅ Priority Support
   ✅ Custom Integrations
```

### Echoサービス実行

```bash
license-cli echo --message "Hello World"
```

**出力例（Premiumプラン）:**
```
✅ Echo service responded!

📨 Echo Response:
   Original:  Hello World
   Echoed:    Hello World
   Uppercase: HELLO WORLD
   ⭐ Reversed:  dlroW olleH

ℹ️  Service Info:
   Plan:      premium_monthly
   User:      550e8400-e29b-41d4-a716-446655440000
   Timestamp: 2025-06-24T12:00:00.000Z

💡 Upgrade to Enterprise for Base64 encoding feature
```

プラン別の機能:
- **Free**: 基本Echo + Uppercase
- **Premium**: + Reversed (文字列反転)
- **Enterprise**: + Base64 encoding

### 設定管理

```bash
# 現在の設定を表示
license-cli config --show

# 設定ファイルのパスを表示
license-cli config --path

# 設定をリセット
license-cli config --reset
```

### ライセンス情報表示

```bash
license-cli info
```

**出力例:**
```
📋 Stored License Information:
   Email:          user@example.com
   Client ID:      my-laptop-001
   Activation Key: ***...abc123def

   Config file: ~/.config/hybrid-license-cli/config.json

💡 Run "license-cli validate" to check if your license is still valid
```

## グローバルオプション

すべてのコマンドで使用可能:

```bash
# API Gateway URL を変更
license-cli --api-url http://production-api.example.com activate ...

# タイムアウト変更 (ミリ秒)
license-cli --timeout 30000 validate
```

## 設定ファイル

設定は自動的に以下の場所に保存されます:
- **Linux**: `~/.config/hybrid-license-cli/config.json`
- **macOS**: `~/Library/Preferences/hybrid-license-cli/config.json`
- **Windows**: `%APPDATA%\hybrid-license-cli\config.json`

### 設定内容

```json
{
  "apiBaseUrl": "http://localhost:3000",
  "activationKey": "eyJhbGciOiJIUzI1NiIs...",
  "email": "user@example.com",
  "clientId": "my-laptop-001",
  "timeout": 10000
}
```

## デモアカウント

開発環境では以下のアカウントが利用可能:

### Free プラン
```bash
license-cli activate \
  --email free@example.com \
  --password password123 \
  --client-id demo-free
```

### Premium プラン
```bash
license-cli activate \
  --email premium@example.com \
  --password password123 \
  --client-id demo-premium
```

### Enterprise プラン
```bash
license-cli activate \
  --email enterprise@example.com \
  --password password123 \
  --client-id demo-enterprise
```

## エラーハンドリング

### よくあるエラー

#### 1. API Gateway に接続できない
```
❌ No response from server. Is the API Gateway running?
```
**解決策**: API Gateway (Port 3000) が起動しているか確認

#### 2. 認証失敗
```
❌ Error: Invalid credentials
```
**解決策**: メールアドレスとパスワードを確認

#### 3. ライセンスが見つからない
```
❌ No activation key found
```
**解決策**: 先に `license-cli activate` を実行

#### 4. トークン期限切れ
```
❌ Error: JWT token has expired
```
**解決策**: 再度アクティベーションを実行

## 開発

### スクリプト

```bash
# 開発モード実行
npm start -- activate --email test@example.com --password pass --client-id test

# 個別コマンド実行
npm run activate
npm run validate
npm run echo
```

### ディレクトリ構造

```
cli/
├── src/
│   ├── index.js          # CLI エントリーポイント
│   ├── config.js         # 設定管理
│   ├── api.js            # API クライアント
│   └── commands/
│       ├── activate.js   # アクティベーションコマンド
│       ├── validate.js   # 検証コマンド
│       └── echo.js       # Echoコマンド
├── package.json
└── README.md
```

### 依存関係

- **commander**: CLI フレームワーク
- **axios**: HTTP クライアント
- **chalk**: カラー出力
- **ora**: スピナー（ローディング表示）
- **conf**: 設定ファイル管理
- **dotenv**: 環境変数読み込み

## パフォーマンス

- **起動時間**: ~50ms
- **メモリ使用量**: ~30MB
- **ネットワークタイムアウト**: 10秒 (設定可能)

## セキュリティ

### 実装済み
- ✅ JWT トークンの安全な保存
- ✅ パスワードのマスク表示
- ✅ HTTPS 対応 (API URL が https:// の場合)
- ✅ タイムアウト設定

### 推奨事項
- 🔒 本番環境では HTTPS を使用
- 🔒 アクティベーションキーを共有しない
- 🔒 定期的に `validate` でライセンス状態を確認
- 🔒 設定ファイルのパーミッションを適切に設定

## トラブルシューティング

### デバッグモード

```bash
# Node.js デバッグモードで実行
DEBUG=* node src/index.js activate ...

# エラースタックトレース表示
NODE_ENV=development license-cli activate ...
```

### ログ確認

```bash
# API Gateway のログを確認
docker-compose logs -f api-gateway

# Auth Service のログを確認
docker-compose logs -f auth-service
```

## ライセンス

MIT License

## 関連ドキュメント

- [Hybrid System README](../../README.md)
- [API Gateway](../../api-gateway/README.md)
- [Auth Service](../../auth-service/README.md)
- [WASM Client](../wasm/README.md)
