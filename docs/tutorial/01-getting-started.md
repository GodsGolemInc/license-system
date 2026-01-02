# 🚀 チュートリアル01: はじめに

## 📖 この章で学ぶこと

- ライセンス認証システムの全体像
- セットアップ手順
- 最初のライセンス認証を体験
- 基本的な用語の理解

## 🎯 システム概要

このライセンス認証システムは、商用グレードのアーキテクチャを採用しています。

### なぜライセンス認証が必要なのか？

```mermaid
graph LR
    A[無料版ユーザー] -->|制限あり| B[基本機能]
    C[有料版ユーザー] -->|制限なし| D[全機能]
    D --> E[優先サポート]
    D --> F[高速処理]

    style A fill:#ffcccc
    style C fill:#ccffcc
```

**ビジネス的なメリット:**
1. **収益化**: 無料版で試用、有料版で収益
2. **差別化**: プラン別の機能制限
3. **リソース管理**: レートリミットで過負荷防止
4. **不正利用防止**: 認証による正規ユーザー管理

### システムの3つの主要コンポーネント

```mermaid
graph TB
    subgraph "1. ライセンスサーバー"
        A[Express.js API]
        B[SQLite Database]
        C[ECDSA署名]
    end

    subgraph "2. エコークライアント"
        D[CLI Interface]
        E[License Manager]
        F[Signature Verifier]
    end

    subgraph "3. 通信プロトコル"
        G[HTTPS/TLS]
        H[JWT Token]
        I[ECDSA Signature]
    end

    D -->|Request| A
    A -->|Signed Response| D
    E --> H
    A --> C
    F --> I

    style A fill:#e1f5ff
    style D fill:#fff4e1
    style G fill:#f0f0f0
```

## 🛠️ セットアップ

### 前提条件

- **Node.js**: v16.0.0 以上
- **npm**: v8.0.0 以上
- **ターミナル**: Bash/Zsh/PowerShell

### ステップ1: 依存関係のインストール

```bash
# プロジェクトルートに移動
cd license-system

# セットアップスクリプトを実行
./setup.sh
```

**何が起こるか？**

```mermaid
sequenceDiagram
    participant User
    participant Setup Script
    participant npm

    User->>Setup Script: ./setup.sh
    Setup Script->>npm: cd server && npm install
    npm-->>Setup Script: ✅ サーバー依存関係完了
    Setup Script->>npm: cd client && npm install
    npm-->>Setup Script: ✅ クライアント依存関係完了
    Setup Script-->>User: ✅ セットアップ完了
```

### ステップ2: サーバーの起動

**ターミナル1:**

```bash
cd server
npm start
```

**出力例:**

```
🚀 License Server Started
============================================================
📍 Server: http://localhost:3000
🔐 ECDSA: P-256 (prime256v1)
📊 Database: SQLite3
🌐 Environment: development
============================================================

📝 Demo Accounts:
  Free Tier:       free@example.com / password123
  Premium Tier:    premium@example.com / password123
  Enterprise Tier: enterprise@example.com / password123
```

> **💡 Tip**: このターミナルはサーバーのログを表示し続けます。閉じないでください。

### ステップ3: クライアントの起動

**ターミナル2（新しいターミナルを開く）:**

```bash
cd client
npm start
```

**インタラクティブメニューが表示されます:**

```
╔════════════════════════════════════════════════════════╗
║     License-Protected Echo Service Client v1.0        ║
╚════════════════════════════════════════════════════════╝

Menu:
  1. Activate License
  2. Validate License
  3. Check License Status
  4. Use Echo Service
  5. Deactivate License
  0. Exit

Select option:
```

## 🎓 基本的な用語

### 1. ECDSA (Elliptic Curve Digital Signature Algorithm)

楕円曲線暗号を使ったデジタル署名方式。

```mermaid
graph LR
    A[メッセージ] --> B[秘密鍵で署名]
    B --> C[署名付きメッセージ]
    C --> D[公開鍵で検証]
    D --> E{検証結果}
    E -->|成功| F[改ざんなし]
    E -->|失敗| G[改ざんあり]

    style F fill:#ccffcc
    style G fill:#ffcccc
```

**特徴:**
- RSAより鍵サイズが小さい（256bit = RSA 3072bit相当）
- 高速な署名・検証
- モバイルデバイスに最適

### 2. JWT (JSON Web Token)

JSON形式の認証トークン。

```
eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.
eyJzdWIiOiJ1c2VyLWlkIiwicGxhbiI6InByZW1pdW0ifQ.
signature-here
```

**構造:**

```mermaid
graph LR
    A[Header] --> D[Base64 Encode]
    B[Payload] --> D
    C[Signature] --> E[JWT Token]
    D --> E

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ffe1e1
```

### 3. レートリミット

時間あたりのリクエスト数を制限する仕組み。

```mermaid
graph TB
    A[リクエスト] --> B{制限チェック}
    B -->|10回以下| C[許可]
    B -->|10回超過| D[拒否 429]
    C --> E[カウント+1]

    style C fill:#ccffcc
    style D fill:#ffcccc
```

## 🧪 最初のライセンス認証

### 体験1: 無料版でエコーサービスを使う

```bash
# クライアントで "4" を選択
Select option: 4

# メッセージを入力
Enter message to echo: Hello World

# レスポンス
✅ Response received:
Original: Hello World
Echo: Hello World
Length: 11 characters
Plan: free
Premium Features: No

⏱️  Rate Limit: 9/10 remaining
```

**何が起こったか？**

```mermaid
sequenceDiagram
    participant Client
    participant Server
    participant Database

    Client->>Server: POST /api/v1/service/echo
    Note over Client,Server: X-Activation-Key なし（無料版）

    Server->>Database: レートリミットチェック
    Database-->>Server: 9/10 remaining

    Server->>Server: メッセージ処理（通常）
    Server-->>Client: { echo: "Hello World" }

    Note over Client: レスポンス表示
```

### 体験2: プレミアム版にアップグレード

```bash
# クライアントで "1" を選択
Select option: 1

# 認証情報を入力
Email: premium@example.com
Password: password123

# 成功
⏳ Activating license...
✅ Signature verified
💾 License saved to: ./.license

✅ License activated successfully!

📜 License Information
Status: activated
Plan: premium_monthly
Expires: 2025-12-31T23:59:59.000Z
```

**内部で何が起こったか？**

```mermaid
sequenceDiagram
    participant Client
    participant Server
    participant Database
    participant Crypto

    Client->>Server: POST /api/v1/license/activate
    Note over Client,Server: email + password + client_id

    Server->>Database: ユーザー認証
    Database-->>Server: ✅ User found

    Server->>Database: サブスクリプション確認
    Database-->>Server: ✅ Premium active

    Server->>Crypto: JWT生成 (ES256)
    Crypto-->>Server: activation_key

    Server->>Database: ライセンス保存

    Server->>Crypto: レスポンス署名
    Crypto-->>Server: signature

    Server-->>Client: { activation_key, signature }

    Client->>Client: 署名検証
    Client->>Client: .license ファイルに保存
```

### 体験3: プレミアム機能を使う

```bash
# 再度エコーサービスを使用
Select option: 4

Enter message to echo: Premium User

✅ Response received:
Original: Premium User
Echo: [PREMIUM] PREMIUM USER    ← 大文字変換！
Length: 12 characters
Plan: premium_monthly
Premium Features: Yes            ← プレミアム機能有効！

⏱️  Rate Limit: 999/1000 remaining  ← 制限が大幅に増加！
```

**プレミアム版との違い:**

| 項目 | 無料版 | プレミアム版 |
|-----|-------|-------------|
| レート制限 | 10/時間 | 1000/時間 |
| メッセージ変換 | なし | 大文字変換 |
| メッセージ長 | 100文字 | 10,000文字 |
| 優先処理 | ❌ | ✅ |

## 🔍 内部動作の理解

### ライセンス検証フロー全体

```mermaid
sequenceDiagram
    autonumber
    participant C as Client
    participant S as Server
    participant M as Middleware
    participant D as Database
    participant Cr as Crypto

    C->>S: POST /echo + X-Activation-Key
    S->>M: リクエスト受信

    M->>Cr: JWT検証
    Cr-->>M: ✅ Valid token

    M->>D: ライセンス取得
    D-->>M: License data

    M->>D: レートリミットチェック
    D-->>M: ✅ 許可

    M->>S: next() - 処理続行

    S->>S: エコー処理

    S->>Cr: レスポンス署名
    Cr-->>S: Signature

    S-->>C: { echo, signature }

    C->>C: 署名検証
    C->>C: 結果表示
```

### ファイル保存

**`.license` ファイルの内容:**

```json
{
  "activation_key": "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...",
  "license_data": {
    "status": "activated",
    "plan_type": "premium_monthly",
    "expires_at": "2025-12-31T23:59:59.000Z"
  },
  "saved_at": "2025-01-13T18:00:00.000Z"
}
```

> **🔒 Security**: このファイルには秘密情報（JWT）が含まれるため、`.gitignore` に追加すべきです。

## ✅ チェックポイント

この章を終えて、以下を確認してください：

- [ ] サーバーとクライアントが起動できた
- [ ] 無料版でエコーサービスを使用できた
- [ ] プレミアム版にアクティベーションできた
- [ ] プレミアム機能の違いを体験できた
- [ ] 基本的な用語を理解できた

## 🎯 次のステップ

基本的な使い方を体験できました！

次の章では、**ECDSA署名の仕組み**を深く理解します：
👉 [チュートリアル02: ECDSA署名を理解する](./02-understanding-ecdsa.md)

---

**質問や問題があれば、[Issue](https://github.com/your-repo/issues)を作成してください。**
