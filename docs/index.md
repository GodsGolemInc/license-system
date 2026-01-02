# 📚 License Authentication System - Documentation

商用グレードライセンス認証システムの完全ドキュメント

## 🎯 このドキュメントについて

このドキュメントは、Video DownloadHelperのアーキテクチャに基づいた商用レベルのライセンス認証システムを、初学者から上級者まで理解できるように段階的に説明します。

## 📖 目次

### 🚀 チュートリアル（初学者向け）

1. [**はじめに - Getting Started**](./tutorial/01-getting-started.md)
   - システム概要
   - セットアップ手順
   - 最初のライセンス認証

2. [**ECDSA署名を理解する**](./tutorial/02-understanding-ecdsa.md)
   - 公開鍵暗号とは
   - ECDSA P-256の仕組み
   - 署名と検証の実践

3. [**JWT認証を理解する**](./tutorial/03-jwt-authentication.md)
   - JWTの基本
   - ES256アルゴリズム
   - Stateless認証の利点

4. [**レートリミットを実装する**](./tutorial/04-rate-limiting.md)
   - レートリミットの必要性
   - プラン別の制限設計
   - SQLiteでのカウント管理

5. [**完全なフローを理解する**](./tutorial/05-complete-flow.md)
   - アクティベーションフロー
   - 検証フロー
   - エコーサービスの利用

### 🖥️ サーバー実装

- [**サーバー概要**](./server/overview.md)
- [**データベース設計**](./server/database.md)
- [**暗号化モジュール**](./server/crypto.md)
- [**ミドルウェア**](./server/middleware.md)
- [**APIエンドポイント**](./server/endpoints.md)

### 💻 クライアント実装

- [**クライアント概要**](./client/overview.md)
- [**ライセンス管理**](./client/license-management.md)
- [**署名検証**](./client/signature-verification.md)
- [**エラーハンドリング**](./client/error-handling.md)

### 📡 API仕様

- [**API仕様書**](./api/endpoints.md)
- [**リクエスト/レスポンス例**](./api/examples.md)
- [**エラーコード一覧**](./api/error-codes.md)

### 🔐 セキュリティ

- [**セキュリティベストプラクティス**](./security/best-practices.md)
- [**脆弱性対策**](./security/vulnerability-protection.md)
- [**鍵管理**](./security/key-management.md)

## 🎓 推奨学習パス

### 初心者向け（1-2週間）

```mermaid
graph LR
    A[Getting Started] --> B[ECDSA署名]
    B --> C[JWT認証]
    C --> D[完全なフロー]
    D --> E[実際に動かしてみる]
```

1. チュートリアルを順番に読む
2. 各章のコード例を実際に動かす
3. サーバー・クライアントのコードを読む
4. 自分で機能を追加してみる

### 中級者向け（3-5日）

```mermaid
graph LR
    A[アーキテクチャ理解] --> B[サーバー実装詳細]
    B --> C[クライアント実装詳細]
    C --> D[セキュリティ強化]
    D --> E[カスタマイズ]
```

1. アーキテクチャ全体を把握
2. サーバー・クライアントの実装を深掘り
3. セキュリティのベストプラクティスを学習
4. 自分のプロジェクトに応用

### 上級者向け（1-2日）

```mermaid
graph LR
    A[コード全体を読む] --> B[セキュリティ監査]
    B --> C[パフォーマンス最適化]
    C --> D[本番環境対応]
```

1. 全コードをレビュー
2. セキュリティ監査を実施
3. 本番環境向けの改善を検討
4. スケーラビリティの向上

## 🔍 システム全体像（概要）

```mermaid
graph TB
    subgraph "クライアント"
        A[Echo Client] --> B[License Module]
        B --> C[Signature Verification]
    end

    subgraph "サーバー"
        D[Express Server] --> E[Middleware]
        E --> F[Database]
        E --> G[Crypto Module]
    end

    A -->|HTTPS + ECDSA署名| D
    D -->|署名付きレスポンス| A

    style A fill:#e1f5ff
    style D fill:#fff4e1
    style F fill:#f0f0f0
```

## 📊 技術スタック

| レイヤー | 技術 | 目的 |
|---------|------|------|
| **暗号化** | ECDSA P-256 | 署名・検証 |
| **認証** | JWT (ES256) | Stateless認証 |
| **サーバー** | Node.js + Express | REST API |
| **データベース** | SQLite3 | ライセンス管理 |
| **クライアント** | Node.js CLI | エコーサービス |

## 🎯 学習目標

このドキュメントを読み終えると、以下ができるようになります：

- ✅ ECDSA署名の仕組みを理解できる
- ✅ JWT認証を実装できる
- ✅ レートリミットを設計できる
- ✅ 商用レベルのライセンスシステムを構築できる
- ✅ セキュリティのベストプラクティスを適用できる

## 📝 表記規則

このドキュメントでは、以下の表記を使用します：

> **💡 Tip**: 便利な情報や補足説明

> **⚠️ Warning**: 注意が必要な事項

> **🔒 Security**: セキュリティに関する重要な情報

> **📌 Note**: 追加の説明や参考情報

## 🚀 さっそく始めましょう！

準備ができたら、[**チュートリアル01: はじめに**](./tutorial/01-getting-started.md) から始めてください。

---

**Happy Learning! 🎓**
