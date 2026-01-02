# 💻 クライアント概要

## 📖 このドキュメントについて

ライセンス認証クライアントの全体的なアーキテクチャ、主要コンポーネント、動作原理を説明します。

## 🎯 クライアントの役割

```mermaid
graph TB
    A[Echo Client] --> B[ユーザーインターフェース]
    A --> C[ライセンス管理]
    A --> D[署名検証]
    A --> E[サービス利用]

    B --> F[CLI メニュー]
    B --> G[入力処理]

    C --> H[アクティベーション]
    C --> I[検証]
    C --> J[ファイル保存]

    D --> K[ECDSA検証]
    D --> L[エラー検知]

    E --> M[エコーサービス]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ccffcc
    style D fill:#ffe1e1
    style E fill:#f0f0f0
```

### 主要機能

1. **ライセンス管理**: アクティベーション、検証、状態確認、無効化
2. **署名検証**: サーバーレスポンスの改ざん検知
3. **ファイル管理**: ライセンス情報のローカル保存
4. **サービス利用**: エコーサービスの実行

## 🏗️ アーキテクチャ

### ディレクトリ構造

```
client/
├── src/
│   ├── client.js           # メインクライアント（CLI）
│   └── license.js          # ライセンス管理・署名検証
├── keys/
│   └── public_key.pem      # ECDSA公開鍵（サーバーから配布）
├── package.json            # 依存関係
├── .env                    # 環境変数
└── .license                # ライセンスファイル（自動生成）
```

### レイヤーアーキテクチャ

```mermaid
graph TB
    A[Presentation Layer] --> B[Business Logic Layer]
    B --> C[Data Access Layer]
    C --> D[Storage]

    A1[CLI Menu] --> A
    A2[Input Handling] --> A

    B1[License Management] --> B
    B2[Signature Verification] --> B
    B3[API Communication] --> B

    C1[File Operations] --> C
    C2[HTTP Client] --> C

    D1[.license File] --> D
    D2[keys/ Directory] --> D

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ccffcc
    style D fill:#ffe1e1
```

## 🧩 主要コンポーネント

### 1. CLI Interface（client.js）

```mermaid
graph LR
    A[User Input] --> B[CLI Menu]
    B --> C[Command Dispatcher]
    C --> D[License Module]
    C --> E[Service Module]

    D --> F[API Call]
    E --> F

    F --> G[Response]
    G --> H[Display]

    style B fill:#e1f5ff
```

**役割:**
- ユーザー入力の受付
- インタラクティブメニュー表示
- コマンドのディスパッチ
- 結果の表示

**主要機能:**
```javascript
// メニュー項目
1. Activate License      // ライセンス有効化
2. Validate License      // ライセンス検証
3. Check License Status  // ライセンス状態確認
4. Use Echo Service      // エコーサービス使用
5. Deactivate License    // ライセンス無効化
0. Exit                  // 終了
```

### 2. License Module（license.js）

```mermaid
graph TB
    A[License Module] --> B[Signature Verification]
    A --> C[File Management]
    A --> D[Display Functions]

    B --> E[verifyServerSignature]

    C --> F[saveLicense]
    C --> G[loadLicense]
    C --> H[deleteLicense]

    D --> I[displayLicenseInfo]

    style A fill:#e1f5ff
    style B fill:#ffe1e1
    style C fill:#ccffcc
```

**役割:**
- ECDSA署名検証
- ライセンスファイルの読み書き
- ライセンス情報の表示

## 🔄 動作フロー

### アクティベーションフロー

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant CLI
    participant License
    participant Server
    participant FileSystem

    User->>CLI: email/password入力
    CLI->>Server: POST /activate
    Server-->>CLI: {activation_key, signature}

    CLI->>License: verifyServerSignature()
    License->>License: ECDSA検証

    alt 署名無効
        License-->>User: ❌ Invalid signature!
    else 署名有効
        License->>FileSystem: .license保存
        FileSystem-->>License: ✅ Saved
        License-->>User: ✅ Activated!
    end
```

### サービス利用フロー

```mermaid
sequenceDiagram
    autonumber
    participant User
    participant CLI
    participant License
    participant Server

    User->>CLI: メッセージ入力

    CLI->>License: loadLicense()
    License-->>CLI: activation_key

    CLI->>Server: POST /echo<br/>X-Activation-Key: JWT

    Server-->>CLI: {echo, signature}

    CLI->>License: verifyServerSignature()
    License->>License: ECDSA検証

    alt 署名無効
        License-->>User: ❌ Response tampered!
    else 署名有効
        License-->>User: ✅ Echo: [PREMIUM] HELLO!
    end
```

## 📦 依存関係

### package.json

```json
{
  "name": "license-client",
  "version": "1.0.0",
  "description": "License-Protected Echo Service Client",
  "main": "src/client.js",
  "scripts": {
    "start": "node src/client.js",
    "activate": "node src/client.js activate",
    "validate": "node src/client.js validate",
    "echo": "node src/client.js echo"
  },
  "dependencies": {
    "axios": "^1.6.0",          // HTTP client
    "readline-sync": "^1.4.10", // CLI input
    "chalk": "^4.1.2",          // Colored output
    "dotenv": "^16.0.3"         // Environment variables
  }
}
```

### ライブラリの役割

| ライブラリ | 用途 | 説明 |
|-----------|------|------|
| **axios** | HTTP通信 | サーバーとのAPI通信 |
| **readline-sync** | CLI入力 | ユーザー入力の同期的受付 |
| **chalk** | 色付き出力 | ターミナル出力の装飾 |
| **dotenv** | 環境変数 | 設定の外部化 |

## 🔐 セキュリティ

### 公開鍵の配布

```mermaid
graph LR
    A[Server] -->|配布| B[public_key.pem]
    B --> C[Client keys/]
    C --> D[Signature Verification]

    style B fill:#ccffcc
```

**配布方法:**
1. サーバーから直接コピー
2. HTTPSでダウンロード
3. インストーラーに同梱

### ライセンスファイルのセキュリティ

```mermaid
graph TB
    A[.license File] --> B[含まれるもの]
    A --> C[含まれないもの]

    B --> D[activation_key JWT]
    B --> E[license_data]
    B --> F[saved_at timestamp]

    C --> G[❌ パスワード]
    C --> H[❌ 秘密鍵]
    C --> I[❌ 個人情報]

    style B fill:#ccffcc
    style C fill:#ffcccc
```

**.license ファイルの内容:**
```json
{
  "activation_key": "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...",
  "license_data": {
    "status": "activated",
    "plan_type": "premium_monthly",
    "license_id": "550e8400-e29b-41d4-a716-446655440000",
    "expires_at": "2025-12-31T23:59:59.000Z"
  },
  "saved_at": "2025-01-13T18:00:00.000Z"
}
```

**ファイルパーミッション:**
```bash
# 所有者のみ読み書き可能（Unix系）
chmod 600 .license

# Gitで管理しない
echo ".license" >> .gitignore
```

## 🛠️ 開発ツール

### 開発コマンド

```bash
# クライアント起動（インタラクティブモード）
npm start

# コマンド直接実行
npm run activate      # ライセンス有効化
npm run validate      # ライセンス検証
npm run echo          # エコーサービス使用

# 開発モード（デバッグ出力）
DEBUG=* npm start
```

### 環境変数

```bash
# .env ファイル
LICENSE_SERVER_URL=http://localhost:3000
CLIENT_ID=demo-client-001
LOG_LEVEL=info
```

## 📊 エラーハンドリング

### エラー分類

```mermaid
graph TB
    A[Error Types] --> B[Network Errors]
    A --> C[Validation Errors]
    A --> D[Signature Errors]
    A --> E[File Errors]

    B --> F[Connection Failed]
    B --> G[Timeout]

    C --> H[Invalid Input]
    C --> I[Missing Fields]

    D --> J[Signature Mismatch]
    D --> K[Tampered Response]

    E --> L[File Not Found]
    E --> M[Permission Denied]

    style A fill:#e1f5ff
```

### エラー処理パターン

```javascript
try {
  const response = await axios.post(url, data, { headers });

  // 署名検証
  verifyServerSignature(response.data);

  // 正常処理
  console.log(chalk.green('✅ Success'));

} catch (error) {
  // ネットワークエラー
  if (error.code === 'ECONNREFUSED') {
    console.error(chalk.red('❌ Server not reachable'));
    console.log('Please check if the server is running.');
  }

  // HTTPエラー
  else if (error.response) {
    const status = error.response.status;

    if (status === 401) {
      console.error(chalk.red('❌ Authentication failed'));
    } else if (status === 429) {
      console.error(chalk.red('❌ Rate limit exceeded'));
      console.log(`Retry after: ${error.response.data.retry_after} seconds`);
    }
  }

  // 署名エラー
  else if (error.message.includes('signature')) {
    console.error(chalk.red('❌ Response signature invalid'));
    console.log('The response may have been tampered with.');
  }

  // その他
  else {
    console.error(chalk.red(`❌ Error: ${error.message}`));
  }
}
```

## 📈 パフォーマンス

### レスポンス時間

| 操作 | 時間 | 説明 |
|-----|------|------|
| ライセンス読み込み | ~5ms | .license ファイル読み込み |
| 署名検証 | ~10ms | ECDSA検証 |
| HTTP通信 | ~50ms | サーバーへのリクエスト |
| **合計** | **~65ms** | ユーザー体感時間 |

### メモリ使用量

```
Initial: ~15MB     # Node.js起動時
Loaded: ~25MB      # 依存関係読み込み後
Running: ~30MB     # 実行中
```

## 🧪 テスト

### テストコード例

```javascript
// test/client.test.js
const { verifyServerSignature, saveLicense, loadLicense } = require('../src/license');

describe('Client Functions', () => {
  test('should verify valid signature', () => {
    const response = {
      status: 'success',
      data: { test: 'value' },
      signature: 'MEUCIQDz7...'  // 有効な署名
    };

    expect(() => verifyServerSignature(response)).not.toThrow();
  });

  test('should save and load license', () => {
    const activationKey = 'eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...';
    const licenseData = {
      status: 'activated',
      plan_type: 'premium_monthly'
    };

    saveLicense(activationKey, licenseData);
    const loaded = loadLicense();

    expect(loaded.activation_key).toBe(activationKey);
    expect(loaded.license_data.plan_type).toBe('premium_monthly');
  });
});
```

## 🔍 デバッグ

### デバッグモード

```bash
# 詳細ログ出力
DEBUG=* npm start

# 特定モジュールのみ
DEBUG=license:* npm start
```

### ログ出力例

```
[DEBUG] License file loaded: ./.license
[DEBUG] Activation key found: eyJhbGci...
[DEBUG] Sending request to: http://localhost:3000/api/v1/service/echo
[DEBUG] Response received: 200 OK
[DEBUG] Signature verification: ✅ Valid
[DEBUG] Rate limit: 875/1000 remaining
```

## 📦 配布とインストール

### バイナリ配布

```bash
# pkg でバイナリ化
npm install -g pkg
pkg src/client.js --targets node16-win-x64,node16-macos-x64,node16-linux-x64

# 生成されるファイル
client-win.exe      # Windows
client-macos        # macOS
client-linux        # Linux
```

### インストーラー

```bash
# Electron Forge でデスクトップアプリ化
npm install --save-dev @electron-forge/cli
electron-forge import

# ビルド
npm run make
```

## 🔗 関連ドキュメント

- [ライセンス管理](./license-management.md) - ライセンス操作詳細
- [署名検証](./signature-verification.md) - ECDSA署名検証
- [エラーハンドリング](./error-handling.md) - エラー処理パターン

---

**次のステップ**: [ライセンス管理](./license-management.md)を読んで、ライセンス操作を理解しましょう。
