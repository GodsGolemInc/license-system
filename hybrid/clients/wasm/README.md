# Hybrid License System - WebAssembly Client

**WebAssemblyクライアント** - Nimコンパイル版ブラウザクライアント

## 概要

Hybrid License System WASM ClientはNimで書かれたコードをWebAssemblyにコンパイルし、ブラウザ上で動作するライセンス管理クライアントです。JavaScriptから呼び出し可能なAPIを提供し、ネイティブに近い性能でライセンス操作を実行します。

### 主な特徴

- **🚀 高性能**: Nim→WASM変換によるネイティブレベルの実行速度
- **🔐 セキュア**: メモリ安全性が保証されたNimコード
- **🌐 クロスプラットフォーム**: あらゆるモダンブラウザで動作
- **📦 軽量**: 最適化ビルドで数十KB
- **🔌 簡単統合**: JavaScriptから簡単に呼び出し可能
- **💾 ステート管理**: アクティベーションキーのメモリ保存

## 前提条件

### ビルド環境
- Nim 2.0.0 以上
- Emscripten SDK (emsdk)
- Node.js 18.x 以上 (開発サーバー用)

### ランタイム環境
- モダンブラウザ (WebAssembly サポート必須)
  - Chrome 57+
  - Firefox 52+
  - Safari 11+
  - Edge 16+

## セットアップ

### 1. Emscripten のインストール

```bash
# Emscripten SDK をダウンロード
git clone https://github.com/emscripten-core/emsdk.git
cd emsdk

# 最新版をインストール
./emsdk install latest
./emsdk activate latest

# 環境変数を設定
source ./emsdk_env.sh
```

### 2. プロジェクトのビルド

```bash
cd clients/wasm

# 依存関係のインストール
nimble install -d

# 開発ビルド (デバッグ情報付き)
nimble build

# 本番ビルド (最適化・軽量化)
nimble buildOptimized
```

ビルド成果物:
- `dist/license_client.js` - JavaScript グルーコード
- `dist/license_client.wasm` - WebAssembly バイナリ

## 使い方

### デモページの起動

```bash
# ビルド後、デモHTMLを開く
nimble demo

# または、シンプルなHTTPサーバーを起動
python3 -m http.server 8080
# ブラウザで http://localhost:8080/demo.html を開く
```

### HTML統合

```html
<!DOCTYPE html>
<html>
<head>
  <title>License Client</title>
</head>
<body>
  <h1>Hybrid License Client</h1>

  <!-- WASM モジュールとラッパーを読み込み -->
  <script src="dist/license_client.js"></script>
  <script src="src/wrapper.js"></script>

  <script>
    let client;

    // WASM モジュール初期化
    Module.onRuntimeInitialized = function() {
      client = new HybridLicenseClient(Module);
      client.initialize({ apiUrl: 'http://localhost:3000' });

      console.log('Client initialized, version:', client.getVersion());
    };

    // ライセンスアクティベーション
    async function activate() {
      try {
        const result = await client.activate(
          'premium@example.com',
          'password123',
          'browser-001'
        );
        console.log('Activation successful:', result.data);
      } catch (error) {
        console.error('Activation failed:', error.message);
      }
    }

    // ライセンス検証
    async function validate() {
      try {
        const result = await client.validate();
        console.log('License valid:', result.data);
      } catch (error) {
        console.error('Validation failed:', error.message);
      }
    }
  </script>

  <button onclick="activate()">Activate License</button>
  <button onclick="validate()">Validate License</button>
</body>
</html>
```

### JavaScript API

#### 初期化

```javascript
const client = new HybridLicenseClient(Module);
await client.initialize({ apiUrl: 'http://localhost:3000' });
```

#### ライセンスアクティベーション

```javascript
const result = await client.activate(
  'user@example.com',  // Email
  'password123',       // Password
  'my-device-001'      // Client ID
);

console.log('Activation Key:', client.getActivationKey());
console.log('User:', result.data.email);
console.log('Plan:', result.data.plan);
```

**レスポンス:**
```json
{
  "success": true,
  "data": {
    "user_id": "uuid",
    "email": "user@example.com",
    "plan": "premium_monthly",
    "license_id": "license-abc-123",
    "client_id": "my-device-001",
    "activation_key": "eyJhbGciOiJIUzI1NiIs...",
    "activated_at": "2025-06-24T12:00:00.000Z"
  },
  "timestamp": "2025-06-24T12:00:00.000Z"
}
```

#### ライセンス検証

```javascript
// 保存されたキーを使用
const result = await client.validate();

// または、明示的にキーを指定
const result = await client.validate('eyJhbGciOiJIUzI1NiIs...');

console.log('Plan:', result.data.user.plan);
console.log('Limits:', result.data.limits);
console.log('Features:', result.data.features);
```

**レスポンス:**
```json
{
  "success": true,
  "data": {
    "valid": true,
    "user": {
      "user_id": "uuid",
      "email": "user@example.com",
      "plan": "premium_monthly"
    },
    "plan": {
      "name": "Premium (Monthly)",
      "description": "Full access with priority support",
      "price": "$29.99/month"
    },
    "limits": {
      "max_licenses": 5,
      "api_rate_limit": 1000,
      "support_level": "priority"
    },
    "features": [
      {"name": "Advanced API Access", "enabled": true},
      {"name": "Priority Support", "enabled": true}
    ]
  },
  "timestamp": "2025-06-24T12:00:00.000Z"
}
```

#### Echoサービス呼び出し

```javascript
const result = await client.echo('Hello WASM!');

console.log('Original:', result.data.original);
console.log('Echo:', result.data.echo);
console.log('Uppercase:', result.data.uppercase);

// プラン別機能
if (result.data.premium_feature) {
  console.log('Reversed:', result.data.premium_feature);
}
if (result.data.enterprise_feature) {
  console.log('Base64:', result.data.enterprise_feature);
}
```

#### ヘルスチェック

```javascript
const health = await client.healthCheck();
console.log('Status:', health.status);
console.log('Version:', health.version);
console.log('Uptime:', health.uptime);
```

#### その他のユーティリティ

```javascript
// API URL の変更
client.setApiUrl('https://production-api.example.com');
console.log('Current API:', client.getApiUrl());

// アクティベーションキーの管理
client.setActivationKey('eyJhbGciOiJIUzI1NiIs...');
const key = client.getActivationKey();
client.clearActivationKey();

// バージョン確認
console.log('Client version:', client.getVersion());
```

## アーキテクチャ

```
┌─────────────────────────┐
│   Browser JavaScript    │
│  (HybridLicenseClient)  │
└────────────┬────────────┘
             │ calls
             ▼
┌─────────────────────────┐
│  JavaScript Wrapper     │
│  (wrapper.js)           │
│  - Promise API          │
│  - Error handling       │
└────────────┬────────────┘
             │ invokes
             ▼
┌─────────────────────────┐
│  WASM Module (Nim)      │
│  - activateLicense()    │
│  - validateLicense()    │
│  - echoService()        │
│  - healthCheck()        │
└────────────┬────────────┘
             │ HTTP
             ▼
┌─────────────────────────┐
│   API Gateway           │
│   (Port 3000)           │
└─────────────────────────┘
```

## ビルド設定

### 開発ビルド
```bash
nim c -d:emscripten -o:dist/license_client.js src/wasm_client.nim
```

**特徴:**
- デバッグ情報付き
- アサーション有効
- 大きなファイルサイズ (~500KB)

### 本番ビルド (最適化)
```bash
nim c -d:emscripten -d:release -d:danger --opt:size -o:dist/license_client.js src/wasm_client.nim
```

**特徴:**
- 最大最適化
- デバッグ情報なし
- 小さなファイルサイズ (~50KB)
- 高速実行

## デモアカウント

開発環境では以下のアカウントが利用可能:

| プラン | Email | Password |
|--------|-------|----------|
| Free | free@example.com | password123 |
| Premium | premium@example.com | password123 |
| Enterprise | enterprise@example.com | password123 |

## トラブルシューティング

### WASM モジュールが読み込まれない

**症状:**
```
Uncaught ReferenceError: Module is not defined
```

**解決策:**
1. `license_client.js` が `wrapper.js` より先に読み込まれているか確認
2. HTTPサーバー経由でアクセス (file:// プロトコルは不可)
3. CORSヘッダーが正しく設定されているか確認

### Emscripten コンパイルエラー

**症状:**
```
Error: emcc: command not found
```

**解決策:**
```bash
# Emscripten 環境変数を設定
source /path/to/emsdk/emsdk_env.sh

# 確認
emcc --version
```

### API Gateway に接続できない

**症状:**
```
Error: No response from server
```

**解決策:**
1. API Gateway (Port 3000) が起動しているか確認
2. CORS設定を確認
3. ブラウザのコンソールでエラーを確認

### ファイルサイズが大きい

**解決策:**
```bash
# 最適化ビルドを使用
nimble buildOptimized

# さらに圧縮
gzip dist/license_client.wasm
```

## パフォーマンス

### ベンチマーク (本番ビルド)

- **WASMモジュールサイズ**: ~50KB (圧縮: ~15KB)
- **初期化時間**: ~10ms
- **API呼び出しオーバーヘッド**: <1ms
- **メモリ使用量**: ~2MB

### JavaScript CLI との比較

| メトリクス | WASM | JavaScript CLI |
|-----------|------|----------------|
| 起動時間 | 10ms | 50ms |
| メモリ | 2MB | 30MB |
| サイズ | 50KB | N/A |
| 実行速度 | ネイティブ級 | インタープリタ |

## セキュリティ

### 実装済み
- ✅ メモリ安全性 (Nimの型システム)
- ✅ HTTPS対応
- ✅ JWT検証
- ✅ エラーハンドリング

### 推奨事項
- 🔒 本番環境ではHTTPS必須
- 🔒 アクティベーションキーをローカルストレージに保存する場合は暗号化
- 🔒 CORS設定を適切に構成
- 🔒 CSP (Content Security Policy) ヘッダーの設定

## ライセンス

MIT License

## 関連ドキュメント

- [Hybrid System README](../../README.md)
- [API Gateway](../../api-gateway/README.md)
- [Auth Service](../../auth-service/README.md)
- [CLI Client](../cli/README.md)
- [Nim Documentation](https://nim-lang.org/documentation.html)
- [Emscripten Documentation](https://emscripten.org/docs/)
