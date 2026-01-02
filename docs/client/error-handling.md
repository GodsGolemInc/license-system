# ⚠️ エラーハンドリング

## 📖 このドキュメントについて

クライアント側のエラー処理、エラー分類、リトライ戦略、ユーザーフレンドリーなエラーメッセージの実装を説明します。

## 🎯 エラーハンドリングの目的

```mermaid
graph TB
    A[Error Handling] --> B[エラー検知]
    A --> C[適切な対応]
    A --> D[ユーザー体験向上]

    B --> E[エラー分類]
    B --> F[ログ記録]

    C --> G[リトライ]
    C --> H[フォールバック]

    D --> I[わかりやすいメッセージ]
    D --> J[回復手段の提示]

    style A fill:#e1f5ff
    style B fill:#fff4e1
    style C fill:#ccffcc
    style D fill:#ffe1e1
```

## 📊 エラー分類

### エラータイプ

```mermaid
graph TB
    A[Error Types] --> B[Network Errors]
    A --> C[HTTP Errors]
    A --> D[Validation Errors]
    A --> E[Signature Errors]
    A --> F[File Errors]
    A --> G[Application Errors]

    B --> B1[Connection Failed]
    B --> B2[Timeout]
    B --> B3[DNS Resolution]

    C --> C1[4xx Client Errors]
    C --> C2[5xx Server Errors]

    D --> D1[Invalid Input]
    D --> D2[Missing Fields]

    E --> E1[Signature Missing]
    E --> E2[Signature Invalid]

    F --> F1[File Not Found]
    F --> F2[Permission Denied]

    G --> G1[Logic Errors]
    G --> G2[Unexpected State]

    style A fill:#e1f5ff
```

## 🔍 エラー検知と分類

### 統一エラーハンドラー

```javascript
// client/src/error-handler.js
const chalk = require('chalk');

/**
 * エラー分類
 */
const ErrorType = {
  NETWORK: 'NETWORK',
  HTTP: 'HTTP',
  VALIDATION: 'VALIDATION',
  SIGNATURE: 'SIGNATURE',
  FILE: 'FILE',
  APPLICATION: 'APPLICATION'
};

/**
 * エラー情報を分析
 * @param {Error} error - エラーオブジェクト
 * @returns {Object} エラー情報
 */
function analyzeError(error) {
  // ネットワークエラー
  if (error.code === 'ECONNREFUSED') {
    return {
      type: ErrorType.NETWORK,
      code: 'CONNECTION_REFUSED',
      message: 'Cannot connect to server',
      recoverable: true,
      userMessage: 'サーバーに接続できません。サーバーが起動しているか確認してください。'
    };
  }

  if (error.code === 'ETIMEDOUT' || error.code === 'ESOCKETTIMEDOUT') {
    return {
      type: ErrorType.NETWORK,
      code: 'TIMEOUT',
      message: 'Request timeout',
      recoverable: true,
      userMessage: 'リクエストがタイムアウトしました。ネットワーク接続を確認してください。'
    };
  }

  if (error.code === 'ENOTFOUND') {
    return {
      type: ErrorType.NETWORK,
      code: 'DNS_RESOLUTION_FAILED',
      message: 'Cannot resolve hostname',
      recoverable: false,
      userMessage: 'サーバーのホスト名を解決できません。URLを確認してください。'
    };
  }

  // HTTPエラー（axios response error）
  if (error.response) {
    const status = error.response.status;
    const data = error.response.data;

    return {
      type: ErrorType.HTTP,
      code: data.code || `HTTP_${status}`,
      message: data.error || error.message,
      httpStatus: status,
      recoverable: status >= 500 || status === 429,  // 5xxまたはレート制限
      userMessage: getHttpErrorMessage(status, data)
    };
  }

  // 署名エラー
  if (error.message && error.message.includes('signature')) {
    return {
      type: ErrorType.SIGNATURE,
      code: 'SIGNATURE_VERIFICATION_FAILED',
      message: error.message,
      recoverable: false,
      userMessage: '署名検証に失敗しました。レスポンスが改ざんされている可能性があります。'
    };
  }

  // ファイルエラー
  if (error.code && error.code.startsWith('E') && error.syscall) {
    return {
      type: ErrorType.FILE,
      code: error.code,
      message: error.message,
      recoverable: false,
      userMessage: `ファイル操作エラー: ${error.message}`
    };
  }

  // バリデーションエラー
  if (error.name === 'ValidationError') {
    return {
      type: ErrorType.VALIDATION,
      code: 'VALIDATION_ERROR',
      message: error.message,
      recoverable: false,
      userMessage: `入力エラー: ${error.message}`
    };
  }

  // その他のアプリケーションエラー
  return {
    type: ErrorType.APPLICATION,
    code: 'UNKNOWN_ERROR',
    message: error.message || 'Unknown error occurred',
    recoverable: false,
    userMessage: `エラーが発生しました: ${error.message || '不明なエラー'}`
  };
}

module.exports = { ErrorType, analyzeError };
```

### HTTPエラーメッセージ

```javascript
/**
 * HTTPステータスコードに応じたユーザーメッセージ
 */
function getHttpErrorMessage(status, data) {
  switch (status) {
    case 400:
      return `入力エラー: ${data.error || 'リクエストが不正です'}`;

    case 401:
      return '認証に失敗しました。メールアドレスとパスワードを確認してください。';

    case 403:
      if (data.code === 'NO_ACTIVE_SUBSCRIPTION') {
        return 'アクティブなサブスクリプションがありません。プランに登録してください。';
      }
      if (data.code === 'LICENSE_DEACTIVATED') {
        return 'ライセンスが無効化されています。';
      }
      return 'アクセスが拒否されました。';

    case 404:
      return 'リクエストされたリソースが見つかりません。';

    case 429:
      const retryAfter = data.retry_after || 3600;
      const minutes = Math.ceil(retryAfter / 60);
      return `レート制限に達しました。${minutes}分後に再試行してください。`;

    case 500:
      return 'サーバーエラーが発生しました。しばらく待ってから再試行してください。';

    case 502:
    case 503:
    case 504:
      return 'サーバーが一時的に利用できません。しばらく待ってから再試行してください。';

    default:
      return `サーバーエラー (${status}): ${data.error || 'エラーが発生しました'}`;
  }
}

module.exports = { getHttpErrorMessage };
```

## 🎨 ユーザーフレンドリーなエラー表示

### エラー表示関数

```javascript
/**
 * エラーを整形して表示
 * @param {Error} error - エラーオブジェクト
 */
function displayError(error) {
  const errorInfo = analyzeError(error);

  console.log('\n' + chalk.red('━'.repeat(60)));
  console.log(chalk.red.bold('  ❌ エラーが発生しました'));
  console.log(chalk.red('━'.repeat(60)));

  // エラーメッセージ
  console.log(chalk.white('\n' + errorInfo.userMessage));

  // エラータイプ
  console.log(chalk.gray(`\nエラータイプ: ${errorInfo.type}`));
  console.log(chalk.gray(`エラーコード: ${errorInfo.code}`));

  // リカバリー可能性
  if (errorInfo.recoverable) {
    console.log(chalk.yellow('\n✓ このエラーは再試行により回復する可能性があります'));
  }

  // HTTPエラーの場合の詳細情報
  if (errorInfo.type === ErrorType.HTTP && errorInfo.httpStatus === 429) {
    const data = error.response?.data;
    if (data?.upgrade_url) {
      console.log(chalk.blue(`\n💡 プランをアップグレードすることで制限を解除できます:`));
      console.log(chalk.blue(`   ${data.upgrade_url}`));
    }
  }

  // 対処方法の提案
  displayRecoverySuggestions(errorInfo);

  console.log(chalk.red('━'.repeat(60)) + '\n');
}

/**
 * 対処方法の提案
 */
function displayRecoverySuggestions(errorInfo) {
  console.log(chalk.cyan('\n📝 対処方法:'));

  switch (errorInfo.type) {
    case ErrorType.NETWORK:
      if (errorInfo.code === 'CONNECTION_REFUSED') {
        console.log('  1. サーバーが起動しているか確認してください');
        console.log('  2. ファイアウォール設定を確認してください');
        console.log('  3. サーバーのURLが正しいか確認してください');
      } else if (errorInfo.code === 'TIMEOUT') {
        console.log('  1. ネットワーク接続を確認してください');
        console.log('  2. サーバーの負荷が高い可能性があります。しばらく待ってから再試行してください');
      }
      break;

    case ErrorType.HTTP:
      if (errorInfo.httpStatus === 401) {
        console.log('  1. メールアドレスとパスワードを確認してください');
        console.log('  2. アカウントが有効か確認してください');
      } else if (errorInfo.httpStatus === 429) {
        console.log('  1. しばらく待ってから再試行してください');
        console.log('  2. プランをアップグレードして制限を緩和できます');
      } else if (errorInfo.httpStatus >= 500) {
        console.log('  1. しばらく待ってから再試行してください');
        console.log('  2. 問題が続く場合はサポートに連絡してください');
      }
      break;

    case ErrorType.SIGNATURE:
      console.log('  1. 公開鍵ファイルが正しいか確認してください');
      console.log('  2. サーバーとクライアントのバージョンが一致しているか確認してください');
      console.log('  3. 中間者攻撃の可能性があります。セキュアな環境から再試行してください');
      break;

    case ErrorType.FILE:
      console.log('  1. ファイルのパーミッションを確認してください');
      console.log('  2. ディスク容量が十分か確認してください');
      break;

    case ErrorType.VALIDATION:
      console.log('  1. 入力内容を確認してください');
      console.log('  2. 必須フィールドが入力されているか確認してください');
      break;

    default:
      console.log('  1. 再試行してください');
      console.log('  2. 問題が続く場合はサポートに連絡してください');
  }
}

module.exports = { displayError };
```

## 🔄 リトライ戦略

### 指数バックオフリトライ

```javascript
/**
 * 指数バックオフ付きリトライ
 * @param {Function} fn - リトライする関数
 * @param {Object} options - リトライオプション
 * @returns {Promise<any>} 結果
 */
async function retryWithBackoff(fn, options = {}) {
  const {
    maxRetries = 3,
    initialDelay = 1000,  // 1秒
    maxDelay = 30000,     // 30秒
    factor = 2,           // 指数
    retryableErrors = [ErrorType.NETWORK, ErrorType.HTTP]
  } = options;

  let lastError;
  let delay = initialDelay;

  for (let attempt = 1; attempt <= maxRetries; attempt++) {
    try {
      console.log(chalk.blue(`\n⏳ 試行 ${attempt}/${maxRetries}...`));
      return await fn();

    } catch (error) {
      lastError = error;
      const errorInfo = analyzeError(error);

      // リトライ可能なエラーか確認
      if (!errorInfo.recoverable || !retryableErrors.includes(errorInfo.type)) {
        throw error;
      }

      // 最後の試行の場合はエラーを投げる
      if (attempt === maxRetries) {
        break;
      }

      // レート制限の場合は指定された時間待機
      if (errorInfo.httpStatus === 429) {
        const retryAfter = (error.response?.data?.retry_after || 60) * 1000;
        console.log(chalk.yellow(`⏱️  レート制限: ${retryAfter / 1000}秒待機します...`));
        await sleep(retryAfter);
        continue;
      }

      // 指数バックオフ
      console.log(chalk.yellow(`⏱️  ${delay / 1000}秒待機してリトライします...`));
      await sleep(delay);

      // 次回の遅延時間を計算（最大値を超えないようにする）
      delay = Math.min(delay * factor, maxDelay);
    }
  }

  // 全てのリトライが失敗
  console.log(chalk.red(`\n❌ ${maxRetries}回のリトライが全て失敗しました`));
  throw lastError;
}

/**
 * 指定時間待機
 */
function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

module.exports = { retryWithBackoff };
```

### 使用例

```javascript
// ライセンスアクティベーション with リトライ
async function activateLicenseWithRetry(email, password, clientId) {
  try {
    const result = await retryWithBackoff(
      async () => {
        const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
          email,
          password,
          client_id: clientId
        });

        verifyServerSignature(response.data);
        return response.data;
      },
      {
        maxRetries: 3,
        initialDelay: 2000,
        factor: 2
      }
    );

    console.log(chalk.green('✅ アクティベーション成功'));
    return result;

  } catch (error) {
    displayError(error);
    throw error;
  }
}
```

## 🛡️ グレースフルデグラデーション

### フォールバック戦略

```javascript
/**
 * フォールバック付きライセンス検証
 */
async function validateLicenseWithFallback() {
  try {
    // オンライン検証を試みる
    const response = await axios.get(`${SERVER_URL}/api/v1/license/validate`, {
      headers: { 'X-Activation-Key': activationKey }
    });

    verifyServerSignature(response.data);
    return {
      online: true,
      data: response.data
    };

  } catch (error) {
    const errorInfo = analyzeError(error);

    // ネットワークエラーの場合はオフライン検証
    if (errorInfo.type === ErrorType.NETWORK) {
      console.log(chalk.yellow('⚠️  オンライン検証失敗。オフラインモードで動作します。'));

      const license = loadLicense();
      if (license && license.license_data) {
        return {
          online: false,
          data: {
            status: 'valid',
            premium: license.license_data.plan_type !== 'free',
            plan_type: license.license_data.plan_type,
            offline_mode: true
          }
        };
      }
    }

    throw error;
  }
}
```

## 📝 ログ記録

### エラーログ

```javascript
const fs = require('fs');
const path = require('path');

const LOG_FILE = path.join(__dirname, '../logs/error.log');

/**
 * エラーをログファイルに記録
 * @param {Error} error - エラーオブジェクト
 * @param {Object} context - コンテキスト情報
 */
function logError(error, context = {}) {
  try {
    const errorInfo = analyzeError(error);

    const logEntry = {
      timestamp: new Date().toISOString(),
      type: errorInfo.type,
      code: errorInfo.code,
      message: errorInfo.message,
      stack: error.stack,
      context: context,
      recoverable: errorInfo.recoverable
    };

    // ログディレクトリ作成
    const logDir = path.dirname(LOG_FILE);
    if (!fs.existsSync(logDir)) {
      fs.mkdirSync(logDir, { recursive: true });
    }

    // ログファイルに追記
    fs.appendFileSync(
      LOG_FILE,
      JSON.stringify(logEntry) + '\n',
      'utf8'
    );

  } catch (logError) {
    console.error('Failed to log error:', logError.message);
  }
}

module.exports = { logError };
```

## 🧪 エラーハンドリングのテスト

### テストケース

```javascript
// test/error-handling.test.js
const { analyzeError, ErrorType } = require('../src/error-handler');

describe('Error Handling', () => {
  test('should classify network connection error', () => {
    const error = new Error('Connection refused');
    error.code = 'ECONNREFUSED';

    const info = analyzeError(error);

    expect(info.type).toBe(ErrorType.NETWORK);
    expect(info.code).toBe('CONNECTION_REFUSED');
    expect(info.recoverable).toBe(true);
  });

  test('should classify HTTP 401 error', () => {
    const error = {
      response: {
        status: 401,
        data: { error: 'Invalid credentials', code: 'INVALID_CREDENTIALS' }
      }
    };

    const info = analyzeError(error);

    expect(info.type).toBe(ErrorType.HTTP);
    expect(info.httpStatus).toBe(401);
    expect(info.recoverable).toBe(false);
  });

  test('should classify signature error', () => {
    const error = new Error('Invalid signature! Response may have been tampered with.');

    const info = analyzeError(error);

    expect(info.type).toBe(ErrorType.SIGNATURE);
    expect(info.code).toBe('SIGNATURE_VERIFICATION_FAILED');
    expect(info.recoverable).toBe(false);
  });
});
```

### リトライテスト

```javascript
describe('Retry With Backoff', () => {
  test('should succeed on first attempt', async () => {
    const fn = jest.fn().mockResolvedValue('success');

    const result = await retryWithBackoff(fn, { maxRetries: 3 });

    expect(result).toBe('success');
    expect(fn).toHaveBeenCalledTimes(1);
  });

  test('should retry on network error', async () => {
    const error = new Error('Connection refused');
    error.code = 'ECONNREFUSED';

    const fn = jest.fn()
      .mockRejectedValueOnce(error)
      .mockRejectedValueOnce(error)
      .mockResolvedValue('success');

    const result = await retryWithBackoff(fn, { maxRetries: 3, initialDelay: 100 });

    expect(result).toBe('success');
    expect(fn).toHaveBeenCalledTimes(3);
  });

  test('should throw after max retries', async () => {
    const error = new Error('Connection refused');
    error.code = 'ECONNREFUSED';

    const fn = jest.fn().mockRejectedValue(error);

    await expect(
      retryWithBackoff(fn, { maxRetries: 3, initialDelay: 100 })
    ).rejects.toThrow('Connection refused');

    expect(fn).toHaveBeenCalledTimes(3);
  });
});
```

## 📊 エラー統計

### エラー発生頻度の追跡

```javascript
const errorStats = {
  total: 0,
  byType: {},
  byCode: {}
};

/**
 * エラー統計を記録
 */
function trackErrorStats(error) {
  const errorInfo = analyzeError(error);

  errorStats.total++;

  errorStats.byType[errorInfo.type] = (errorStats.byType[errorInfo.type] || 0) + 1;
  errorStats.byCode[errorInfo.code] = (errorStats.byCode[errorInfo.code] || 0) + 1;
}

/**
 * エラー統計を表示
 */
function displayErrorStats() {
  console.log('\n' + '='.repeat(60));
  console.log('📊 Error Statistics');
  console.log('='.repeat(60));
  console.log(`Total Errors: ${errorStats.total}`);

  console.log('\nBy Type:');
  for (const [type, count] of Object.entries(errorStats.byType)) {
    console.log(`  ${type}: ${count}`);
  }

  console.log('\nBy Code:');
  for (const [code, count] of Object.entries(errorStats.byCode)) {
    console.log(`  ${code}: ${count}`);
  }
  console.log('='.repeat(60) + '\n');
}

module.exports = { trackErrorStats, displayErrorStats };
```

## 🔗 関連ドキュメント

- [クライアント概要](./overview.md) - システムアーキテクチャ
- [ライセンス管理](./license-management.md) - ライセンス操作
- [署名検証](./signature-verification.md) - ECDSA署名検証

---

**次のステップ**: APIドキュメントとセキュリティドキュメントを参照して、システム全体の理解を深めましょう。
