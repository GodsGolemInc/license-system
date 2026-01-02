# License System - Nim Server

高性能なライセンス管理サーバー (Nim実装)

## 概要

このサーバーは、ソフトウェアライセンスの発行・検証・管理を行うRESTful APIサーバーです。
Jesterフレームワークを使用し、SQLiteデータベースでデータを永続化します。

### 主要機能

- **ライセンス管理**: アクティベーション、検証、転送
- **ユーザー認証**: bcryptパスワードハッシュ、JWT認証
- **二要素認証 (2FA)**: TOTP (RFC 6238) 対応
- **レート制限**: ブルートフォース攻撃防止
- **マルチテナンシー**: 組織ベースのデータ分離
- **管理ダッシュボード**: WebベースのAdmin UI
- **使用状況分析**: APIリクエスト追跡

## クイックスタート

### 必要条件

- Nim 2.0.0+
- SQLite3

### インストール

```bash
cd online/nim/server
nimble install -d  # 依存関係インストール
```

### ビルド

```bash
nim c src/main.nim           # デバッグビルド
nim c -d:release src/main.nim  # リリースビルド
```

### 起動

```bash
export JWT_SECRET="your-secret-key-minimum-32-characters-long"
./src/main
```

サーバーは `http://localhost:3000` で起動します。

## 環境変数

| 変数名 | 説明 | デフォルト |
|--------|------|-----------|
| `JWT_SECRET` | JWT署名用シークレット (32文字以上必須) | なし (必須) |
| `DB_PATH` | SQLiteデータベースパス | `license_system.db` |
| `PORT` | サーバーポート | `3000` |

## API エンドポイント

### 認証

| メソッド | エンドポイント | 説明 |
|----------|----------------|------|
| POST | `/api/v1/license/activate` | ライセンスアクティベーション |
| POST | `/api/v1/license/validate` | ライセンス検証 |
| POST | `/api/v1/admin/login` | 管理者ログイン |

### ライセンス管理

| メソッド | エンドポイント | 説明 |
|----------|----------------|------|
| POST | `/api/v1/license/transfer/request` | 転送リクエスト |
| POST | `/api/v1/license/transfer/complete` | 転送完了 |

### 二要素認証 (2FA)

| メソッド | エンドポイント | 説明 |
|----------|----------------|------|
| POST | `/api/v1/2fa/setup` | 2FA設定開始 |
| POST | `/api/v1/2fa/verify` | 2FA検証 |
| POST | `/api/v1/2fa/disable` | 2FA無効化 |

### 管理者API

| メソッド | エンドポイント | 説明 |
|----------|----------------|------|
| GET | `/api/v1/admin/stats` | システム統計 |
| GET | `/api/v1/admin/users` | ユーザー一覧 |
| GET | `/api/v1/admin/activations` | 最近のアクティベーション |
| GET | `/api/v1/admin/organizations` | 組織一覧 |
| POST | `/api/v1/admin/users` | ユーザー作成 |
| PUT | `/api/v1/admin/users/@userId/role` | ロール更新 |

### ダッシュボード

| メソッド | エンドポイント | 説明 |
|----------|----------------|------|
| GET | `/dashboard` | 管理ダッシュボードUI |
| GET | `/health` | ヘルスチェック |

## 管理ダッシュボード

### アクセス

ブラウザで `http://localhost:3000/dashboard` にアクセス

### デモアカウント

| Email | Password | Role |
|-------|----------|------|
| admin@example.com | admin123 | admin |
| superadmin@example.com | superadmin123 | superadmin |
| free@example.com | password123 | user |
| premium@example.com | password123 | user |
| enterprise@example.com | password123 | user |

### 機能

- **統計カード**: 総ユーザー数、アクティブサブスクリプション、ライセンス数
- **ユーザー管理**: 一覧表示、ロール確認、2FA状態
- **組織管理**: 組織一覧、ユーザー数 (superadminのみ)
- **アクティベーション履歴**: 最近のライセンスアクティベーション

## プラン種別

| プラン | リクエスト/時間 | リクエスト/日 | メッセージ長 |
|--------|----------------|--------------|-------------|
| Free | 10 | 100 | 100文字 |
| Premium | 1,000 | 10,000 | 10,000文字 |
| Enterprise | 無制限 | 無制限 | 1,000,000文字 |

## セキュリティ機能

### レート制限

- ログイン試行: 5回/15分 (IP + メールアドレス単位)
- API リクエスト: プラン別制限

### 認証

- bcryptパスワードハッシュ (コストファクター: 12)
- JWT トークン (HS256)
- TOTP二要素認証 (SHA-1, 6桁, 30秒)

### 入力検証

- XSS防止 (HTMLエスケープ)
- SQLインジェクション防止 (パラメータ化クエリ)
- リクエストボディサイズ制限

## テスト

### BDDテストスイート実行

```bash
export JWT_SECRET="test-secret-key-for-development-minimum-32-characters-long"
nim c -r tests/test_all.nim
```

### テストカバレッジ

| モジュール | テスト数 | 状態 |
|-----------|---------|------|
| Types | 25 | ✅ |
| Crypto | 35 | ✅ |
| TOTP | 30 | ✅ |
| Database | 61 | ✅ |
| **合計** | **151** | ✅ |

## ディレクトリ構造

```
online/nim/server/
├── src/
│   ├── main.nim          # メインエントリーポイント
│   ├── database.nim      # データベース操作
│   ├── crypto.nim        # 暗号化・JWT
│   ├── totp.nim          # TOTP実装
│   ├── debug.nim         # デバッグログ
│   └── static/
│       └── dashboard.html  # 管理ダッシュボードUI
├── tests/
│   ├── test_all.nim      # テストランナー
│   ├── test_types.nim    # 型テスト
│   ├── test_crypto.nim   # 暗号化テスト
│   ├── test_totp.nim     # TOTPテスト
│   └── test_database.nim # DBテスト
├── nim.cfg               # Nim設定
└── README.md             # このファイル
```

## 依存関係

- jester: Webフレームワーク
- jwt: JWT生成・検証
- bcrypt: パスワードハッシュ
- db_connector: SQLite接続
- bearssl: 暗号化ライブラリ

## ライセンス

Apache-2.0

## 関連ドキュメント

- [API仕様書 v2](../../API_V2_DOCUMENTATION.md)
- [セキュリティ監査レポート](../../SECURITY_AUDIT_REPORT.md)
- [改善レポート](../../IMPROVEMENT_REPORT.md)
