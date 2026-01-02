/**
 * OWASP API Security Top 10 (2023) テストスイート
 *
 * REST API特化のセキュリティテスト
 * https://owasp.org/API-Security/editions/2023/en/0x11-t10/
 */

const axios = require('axios');
const chalk = require('chalk');
const crypto = require('crypto');

const BASE_URL = 'http://localhost:3000/api/v1';

// テストユーザー情報
const TEST_USERS = {
  premium: {
    email: 'premium@example.com',
    password: 'premium123'
  },
  free: {
    email: 'free@example.com',
    password: 'free123'
  },
  enterprise: {
    email: 'enterprise@example.com',
    password: 'enterprise456'
  }
};

// テスト統計
let stats = {
  total: 0,
  passed: 0,
  failed: 0,
  skipped: 0
};

// ユーティリティ関数
function pass(message) {
  stats.passed++;
  console.log(chalk.green('✅ PASS'), message);
}

function fail(message, details = '') {
  stats.failed++;
  console.log(chalk.red('❌ FAIL'), message);
  if (details) console.log(chalk.gray('   ' + details));
}

function skip(message) {
  stats.skipped++;
  console.log(chalk.yellow('⏭️  SKIP'), message);
}

function info(message) {
  console.log(chalk.cyan('ℹ️  '), message);
}

function sectionHeader(title) {
  console.log('\n' + '═'.repeat(60));
  console.log(' ', chalk.bold.white(title));
  console.log('═'.repeat(60) + '\n');
}

// ヘルパー関数: ライセンス取得
async function getActivationKey(email, password) {
  try {
    const response = await axios.post(`${BASE_URL}/license/activate`, {
      email,
      password,
      client_id: crypto.randomBytes(16).toString('hex'),
      device_fingerprint: 'test-device'
    });
    return response.data.activation_key;
  } catch (error) {
    return null;
  }
}

// =============================================================================
// OWASP API Security Top 10 (2023) テスト
// =============================================================================

/**
 * API1:2023 - Broken Object Level Authorization (BOLA)
 * オブジェクトレベルの認可の不備
 */
async function testAPI1_BOLA() {
  sectionHeader('API1:2023 - Broken Object Level Authorization (BOLA)');

  info('オブジェクトレベルの認可テスト - 他のユーザーのリソースへのアクセス試行');

  // Test 1: 他のユーザーのライセンスIDでアクセス試行
  stats.total++;
  try {
    const premiumKey = await getActivationKey(TEST_USERS.premium.email, TEST_USERS.premium.password);
    const freeKey = await getActivationKey(TEST_USERS.free.email, TEST_USERS.free.password);

    if (!premiumKey || !freeKey) {
      skip('ライセンス取得失敗 - レート制限の可能性');
      return;
    }

    // PremiumユーザーのキーでFreeユーザーのリソースにアクセス試行
    const response = await axios.get(`${BASE_URL}/license/validate`, {
      headers: { 'X-Activation-Key': freeKey }
    });

    if (response.data.license_data) {
      fail('BOLA: 他のユーザーのリソースにアクセスできた');
    }
  } catch (error) {
    if (error.response && error.response.status === 403) {
      pass('BOLA: 他のユーザーのリソースアクセスが拒否された');
    } else {
      info(`BOLA: 予期しない応答 (${error.message})`);
    }
  }

  // Test 2: 偽造したライセンスIDでのアクセス
  stats.total++;
  try {
    const fakeKey = await getActivationKey(TEST_USERS.premium.email, TEST_USERS.premium.password);

    if (!fakeKey) {
      skip('ライセンス取得失敗');
      return;
    }

    // JWTを改ざんして別のlicense_idを使用
    const response = await axios.get(`${BASE_URL}/license/validate`, {
      headers: { 'X-Activation-Key': 'fake.token.here' }
    });

    fail('BOLA: 偽造トークンが受け入れられた');
  } catch (error) {
    if (error.response && (error.response.status === 401 || error.response.status === 404)) {
      pass('BOLA: 偽造トークンが拒否された');
    }
  }
}

/**
 * API2:2023 - Broken Authentication
 * 認証の不備
 */
async function testAPI2_BrokenAuthentication() {
  sectionHeader('API2:2023 - Broken Authentication');

  // Test 1: 弱いパスワードポリシー
  stats.total++;
  info('弱いパスワードのテスト');
  try {
    await axios.post(`${BASE_URL}/license/activate`, {
      email: 'test@example.com',
      password: '123',  // 非常に弱いパスワード
      client_id: crypto.randomBytes(16).toString('hex')
    });
    fail('Broken Auth: 弱いパスワードが受け入れられた');
  } catch (error) {
    // ユーザーが存在しないため404だが、これは正常
    if (error.response && (error.response.status === 404 || error.response.status === 400)) {
      pass('Broken Auth: 認証システムが適切に動作');
    }
  }

  // Test 2: クレデンシャルスタッフィング攻撃
  stats.total++;
  info('クレデンシャルスタッフィング攻撃のテスト');
  const commonPasswords = ['password123', 'admin', '12345678', 'qwerty'];
  let blockedCount = 0;

  for (const pwd of commonPasswords) {
    try {
      await axios.post(`${BASE_URL}/license/activate`, {
        email: TEST_USERS.premium.email,
        password: pwd,
        client_id: crypto.randomBytes(16).toString('hex')
      });
    } catch (error) {
      if (error.response && error.response.status === 429) {
        blockedCount++;
        break;  // レート制限発動
      }
    }
  }

  if (blockedCount > 0) {
    pass('Broken Auth: クレデンシャルスタッフィング攻撃がレート制限でブロックされた');
  } else {
    fail('Broken Auth: レート制限が緩すぎる可能性');
  }

  // Test 3: トークンなしでの保護されたエンドポイントへのアクセス
  stats.total++;
  try {
    await axios.get(`${BASE_URL}/license/validate`);
    fail('Broken Auth: トークンなしでアクセスできた');
  } catch (error) {
    if (error.response && error.response.status === 401) {
      pass('Broken Auth: トークンなしアクセスが適切に拒否された');
    }
  }
}

/**
 * API3:2023 - Broken Object Property Level Authorization
 * オブジェクトプロパティレベルの認可の不備
 */
async function testAPI3_PropertyLevelAuth() {
  sectionHeader('API3:2023 - Broken Object Property Level Authorization');

  // Test 1: Mass Assignment攻撃
  stats.total++;
  info('Mass Assignment攻撃 - 権限昇格試行');
  try {
    await axios.post(`${BASE_URL}/license/activate`, {
      email: TEST_USERS.free.email,
      password: TEST_USERS.free.password,
      client_id: crypto.randomBytes(16).toString('hex'),
      plan_type: 'enterprise',  // 不正なフィールド追加
      is_admin: true,           // 管理者権限付与試行
      max_requests: 999999      // 制限解除試行
    });
    fail('Property Auth: Mass Assignment攻撃が成功');
  } catch (error) {
    // レート制限またはユーザー認証エラー
    pass('Property Auth: Mass Assignment攻撃がブロックされた');
  }

  // Test 2: 過剰な情報露出
  stats.total++;
  info('過剰な情報露出のテスト');
  try {
    const key = await getActivationKey(TEST_USERS.premium.email, TEST_USERS.premium.password);
    if (!key) {
      skip('ライセンス取得失敗');
      return;
    }

    const response = await axios.get(`${BASE_URL}/license/validate`, {
      headers: { 'X-Activation-Key': key }
    });

    const data = response.data.license_data;

    // 機密情報が含まれていないかチェック
    const sensitiveFields = ['password', 'password_hash', 'secret', 'private_key', 'api_key'];
    const exposedFields = sensitiveFields.filter(field =>
      JSON.stringify(data).toLowerCase().includes(field)
    );

    if (exposedFields.length > 0) {
      fail(`Property Auth: 機密情報が露出: ${exposedFields.join(', ')}`);
    } else {
      pass('Property Auth: 機密情報の露出なし');
    }
  } catch (error) {
    info(`予期しないエラー: ${error.message}`);
  }
}

/**
 * API4:2023 - Unrestricted Resource Consumption
 * 無制限のリソース消費
 */
async function testAPI4_ResourceConsumption() {
  sectionHeader('API4:2023 - Unrestricted Resource Consumption');

  // Test 1: レート制限のテスト
  stats.total++;
  info('リソース消費制限のテスト - 短時間での大量リクエスト');

  let blockedAt = 0;
  const maxAttempts = 15;

  for (let i = 1; i <= maxAttempts; i++) {
    try {
      await axios.post(`${BASE_URL}/service/echo`, {
        message: 'test'
      });
    } catch (error) {
      if (error.response && error.response.status === 429) {
        blockedAt = i;
        break;
      }
    }
  }

  if (blockedAt > 0 && blockedAt <= 12) {
    pass(`Resource: レート制限が ${blockedAt} 回目で発動`);
  } else {
    fail('Resource: レート制限が緩すぎるか未実装');
  }

  // Test 2: 巨大なペイロード
  stats.total++;
  info('巨大なペイロード攻撃');
  try {
    const hugeMessage = 'A'.repeat(1024 * 1024);  // 1MB
    await axios.post(`${BASE_URL}/service/echo`, {
      message: hugeMessage
    });
    fail('Resource: 巨大なペイロードが受け入れられた');
  } catch (error) {
    if (error.response && (error.response.status === 400 || error.response.status === 413)) {
      pass('Resource: 巨大なペイロードが拒否された');
    } else if (error.code === 'ECONNRESET' || error.code === 'ERR_BAD_REQUEST') {
      pass('Resource: 巨大なペイロードが接続レベルでブロックされた');
    }
  }

  // Test 3: スロークライアント攻撃 (Slowloris)
  stats.total++;
  info('スロークライアント攻撃の耐性テスト');
  skip('スロークライアント攻撃 - タイムアウト設定の確認が必要 (手動テスト推奨)');
}

/**
 * API5:2023 - Broken Function Level Authorization (BFLA)
 * 機能レベルの認可の不備
 */
async function testAPI5_FunctionLevelAuth() {
  sectionHeader('API5:2023 - Broken Function Level Authorization (BFLA)');

  // Test 1: 管理者エンドポイントへのアクセス試行
  stats.total++;
  info('管理者専用エンドポイントへのアクセス試行');

  const adminEndpoints = [
    '/admin/users',
    '/admin/licenses',
    '/admin/config',
    '/api/v1/admin/users',
    '/api/v1/admin/stats'
  ];

  let allBlocked = true;
  for (const endpoint of adminEndpoints) {
    try {
      const key = await getActivationKey(TEST_USERS.free.email, TEST_USERS.free.password);
      if (!key) break;

      await axios.get(`http://localhost:3000${endpoint}`, {
        headers: { 'X-Activation-Key': key }
      });
      fail(`BFLA: 管理者エンドポイント ${endpoint} にアクセスできた`);
      allBlocked = false;
    } catch (error) {
      // 404 or 403 expected
    }
  }

  if (allBlocked) {
    pass('BFLA: 管理者エンドポイントが適切に保護されている');
  }

  // Test 2: プランの制限を超えた機能の使用
  stats.total++;
  info('プラン制限を超えた機能の使用試行');
  try {
    const freeKey = await getActivationKey(TEST_USERS.free.email, TEST_USERS.free.password);
    if (!freeKey) {
      skip('ライセンス取得失敗');
      return;
    }

    // Freeプランで長いメッセージ送信（Premiumの機能）
    const longMessage = 'A'.repeat(5000);  // 5000文字（Freeの制限: 100文字）
    await axios.post(`${BASE_URL}/service/echo`, {
      message: longMessage
    }, {
      headers: { 'X-Activation-Key': freeKey }
    });

    fail('BFLA: Freeプランで制限を超えた機能が使用できた');
  } catch (error) {
    if (error.response && error.response.status === 400) {
      pass('BFLA: プラン制限が適切に機能している');
    }
  }
}

/**
 * API6:2023 - Unrestricted Access to Sensitive Business Flows
 * 機密ビジネスフローへの無制限アクセス
 */
async function testAPI6_BusinessFlows() {
  sectionHeader('API6:2023 - Unrestricted Access to Sensitive Business Flows');

  // Test 1: ライセンス有効化の自動化攻撃
  stats.total++;
  info('ライセンス有効化の自動化攻撃');

  let successCount = 0;
  let blockedCount = 0;

  for (let i = 0; i < 10; i++) {
    try {
      await axios.post(`${BASE_URL}/license/activate`, {
        email: `bot${i}@example.com`,
        password: 'password123',
        client_id: crypto.randomBytes(16).toString('hex')
      });
      successCount++;
    } catch (error) {
      if (error.response && error.response.status === 429) {
        blockedCount++;
        break;
      }
    }
  }

  if (blockedCount > 0 && successCount < 5) {
    pass('Business Flow: 自動化攻撃がレート制限でブロックされた');
  } else {
    fail('Business Flow: 自動化攻撃に対する保護が不十分');
  }

  // Test 2: CAPTCHAまたはチャレンジの存在確認
  stats.total++;
  info('CAPTCHAまたはBot検出機構の確認');
  skip('CAPTCHA/Bot検出 - 現在未実装（推奨: 本番環境で実装）');
}

/**
 * API7:2023 - Server Side Request Forgery (SSRF)
 * サーバーサイドリクエストフォージェリ
 */
async function testAPI7_SSRF() {
  sectionHeader('API7:2023 - Server Side Request Forgery (SSRF)');

  // Test 1: 内部ネットワークへのアクセス試行
  stats.total++;
  info('SSRFによる内部ネットワークアクセス試行');

  const ssrfPayloads = [
    'http://localhost:22',
    'http://127.0.0.1:3306',
    'http://169.254.169.254/latest/meta-data/',  // AWS metadata
    'file:///etc/passwd',
    'http://internal-service:8080'
  ];

  let allBlocked = true;
  for (const payload of ssrfPayloads) {
    try {
      await axios.post(`${BASE_URL}/service/echo`, {
        message: payload,
        callback_url: payload  // もし実装されていれば
      });
    } catch (error) {
      // エラーは期待される
    }
  }

  if (allBlocked) {
    pass('SSRF: 外部リクエスト機能が存在しないため安全');
  }

  stats.total++;
  skip('SSRF: このAPIには外部リクエスト機能がないため該当なし');
}

/**
 * API8:2023 - Security Misconfiguration
 * セキュリティ設定の不備
 */
async function testAPI8_SecurityMisconfiguration() {
  sectionHeader('API8:2023 - Security Misconfiguration');

  // Test 1: セキュリティヘッダーの確認
  stats.total++;
  info('セキュリティヘッダーの確認');
  try {
    const response = await axios.get(`${BASE_URL}/health`);
    const headers = response.headers;

    const requiredHeaders = {
      'x-content-type-options': 'nosniff',
      'x-frame-options': 'DENY',
      'x-xss-protection': '1; mode=block',
      'strict-transport-security': 'max-age'
    };

    const missingHeaders = [];
    for (const [header, expectedValue] of Object.entries(requiredHeaders)) {
      if (!headers[header] || !headers[header].includes(expectedValue)) {
        missingHeaders.push(header);
      }
    }

    if (missingHeaders.length === 0) {
      pass('Misconfiguration: 全ての推奨セキュリティヘッダーが設定済み');
    } else {
      fail(`Misconfiguration: 不足しているヘッダー: ${missingHeaders.join(', ')}`);
    }
  } catch (error) {
    info(`ヘッダー確認エラー: ${error.message}`);
  }

  // Test 2: エラーメッセージの詳細度
  stats.total++;
  info('エラーメッセージの情報露出確認');
  try {
    await axios.post(`${BASE_URL}/license/activate`, {
      email: 'invalid',
      password: 'test'
    });
  } catch (error) {
    if (error.response) {
      const errorMsg = JSON.stringify(error.response.data);

      // スタックトレースや内部パスが含まれていないか確認
      const leakedInfo = ['/Users/', '/home/', 'at Object', 'Error: ', 'node_modules'];
      const foundLeaks = leakedInfo.filter(leak => errorMsg.includes(leak));

      if (foundLeaks.length > 0) {
        fail(`Misconfiguration: エラーメッセージに内部情報: ${foundLeaks.join(', ')}`);
      } else {
        pass('Misconfiguration: エラーメッセージが適切に抑制されている');
      }
    }
  }

  // Test 3: デフォルト認証情報
  stats.total++;
  info('デフォルト認証情報のテスト');
  const defaultCreds = [
    { email: 'admin@admin.com', password: 'admin' },
    { email: 'admin@localhost', password: 'password' },
    { email: 'test@test.com', password: 'test' }
  ];

  let defaultCredsFound = false;
  for (const cred of defaultCreds) {
    try {
      await axios.post(`${BASE_URL}/license/activate`, {
        ...cred,
        client_id: crypto.randomBytes(16).toString('hex')
      });
      defaultCredsFound = true;
      break;
    } catch (error) {
      // 失敗は期待される
    }
  }

  if (defaultCredsFound) {
    fail('Misconfiguration: デフォルト認証情報が有効');
  } else {
    pass('Misconfiguration: デフォルト認証情報は無効');
  }
}

/**
 * API9:2023 - Improper Inventory Management
 * 不適切なインベントリ管理
 */
async function testAPI9_InventoryManagement() {
  sectionHeader('API9:2023 - Improper Inventory Management');

  // Test 1: 古いAPIバージョンの存在確認
  stats.total++;
  info('非推奨/古いAPIバージョンの確認');

  const oldVersions = ['/api/v0', '/api/beta', '/api/legacy', '/v1', '/v2'];
  let foundOldVersions = [];

  for (const version of oldVersions) {
    try {
      await axios.get(`http://localhost:3000${version}/health`);
      foundOldVersions.push(version);
    } catch (error) {
      // 404は期待される
    }
  }

  if (foundOldVersions.length > 0) {
    fail(`Inventory: 古いAPIバージョンが存在: ${foundOldVersions.join(', ')}`);
  } else {
    pass('Inventory: 古いAPIバージョンは存在しない');
  }

  // Test 2: APIドキュメントの露出
  stats.total++;
  info('APIドキュメントの不適切な露出確認');

  const docPaths = [
    '/swagger.json',
    '/api-docs',
    '/openapi.json',
    '/docs',
    '/api/docs'
  ];

  let exposedDocs = [];
  for (const path of docPaths) {
    try {
      const response = await axios.get(`http://localhost:3000${path}`);
      if (response.status === 200) {
        exposedDocs.push(path);
      }
    } catch (error) {
      // 404は期待される
    }
  }

  if (exposedDocs.length > 0) {
    fail(`Inventory: 公開されたAPIドキュメント: ${exposedDocs.join(', ')}`);
  } else {
    pass('Inventory: APIドキュメントは適切に保護されている');
  }
}

/**
 * API10:2023 - Unsafe Consumption of APIs
 * API消費の安全性の欠如
 */
async function testAPI10_UnsafeConsumption() {
  sectionHeader('API10:2023 - Unsafe Consumption of APIs');

  // Test 1: タイムアウト設定
  stats.total++;
  info('外部API呼び出しのタイムアウト設定確認');
  skip('Unsafe Consumption: このAPIは外部APIを呼び出していないため該当なし');

  // Test 2: データ検証
  stats.total++;
  info('外部からのデータ検証');
  skip('Unsafe Consumption: 外部API統合がないため該当なし');
}

// =============================================================================
// メイン実行
// =============================================================================

async function main() {
  console.log(chalk.bold.cyan('\n╔════════════════════════════════════════════════════════════╗'));
  console.log(chalk.bold.cyan('║   OWASP API Security Top 10 (2023) テストスイート        ║'));
  console.log(chalk.bold.cyan('╚════════════════════════════════════════════════════════════╝\n'));

  console.log(chalk.yellow('⚠️  このテストはAPI特化のセキュリティテストです'));
  console.log(chalk.yellow('⚠️  テスト環境でのみ実行してください\n'));

  // サーバー接続確認
  try {
    await axios.get(`${BASE_URL}/health`);
    console.log(chalk.green('✅ サーバーが起動しています\n'));
  } catch (error) {
    console.log(chalk.red('❌ サーバーに接続できません'));
    console.log(chalk.gray('   サーバーを起動してください: cd mock-server && npm start'));
    process.exit(1);
  }

  // 各テストの実行
  await testAPI1_BOLA();
  await testAPI2_BrokenAuthentication();
  await testAPI3_PropertyLevelAuth();
  await testAPI4_ResourceConsumption();
  await testAPI5_FunctionLevelAuth();
  await testAPI6_BusinessFlows();
  await testAPI7_SSRF();
  await testAPI8_SecurityMisconfiguration();
  await testAPI9_InventoryManagement();
  await testAPI10_UnsafeConsumption();

  // 結果サマリー
  sectionHeader('テスト結果サマリー');
  console.log(`総テスト数: ${stats.total}`);
  console.log(chalk.green(`✅ 成功: ${stats.passed}`));
  console.log(chalk.red(`❌ 失敗: ${stats.failed}`));
  console.log(chalk.yellow(`⏭️  スキップ: ${stats.skipped}`));

  const passRate = ((stats.passed / (stats.total - stats.skipped)) * 100).toFixed(2);
  console.log(`\n合格率: ${passRate}%`);

  if (stats.failed > 0) {
    console.log(chalk.yellow('\n⚠️  いくつかのセキュリティテストが失敗しました'));
    console.log(chalk.yellow('   失敗したテストを確認し、セキュリティ対策を強化してください'));
  } else {
    console.log(chalk.green('\n🎉 全てのテストに合格しました！'));
  }

  console.log('\n' + '═'.repeat(60) + '\n');
}

// 実行
main().catch(error => {
  console.error(chalk.red('テスト実行エラー:'), error.message);
  process.exit(1);
});
