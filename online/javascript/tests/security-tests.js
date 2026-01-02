/**
 * セキュリティペネトレーションテストスイート
 *
 * 想定される脅威に対してシステムが適切に防御できているかを検証します。
 *
 * 使用方法:
 * 1. サーバーを起動: cd server && npm start
 * 2. テスト実行: node tests/security-tests.js
 */

const axios = require('axios');
const crypto = require('crypto');
const chalk = require('chalk');

const BASE_URL = 'http://localhost:3000/api/v1';

// テスト結果の集計
const results = {
  passed: 0,
  failed: 0,
  total: 0
};

// テストヘルパー関数
function testResult(testName, passed, details = '') {
  results.total++;
  if (passed) {
    results.passed++;
    console.log(chalk.green('✅ PASS'), testName);
    if (details) console.log(chalk.gray(`   ${details}`));
  } else {
    results.failed++;
    console.log(chalk.red('❌ FAIL'), testName);
    if (details) console.log(chalk.red(`   ${details}`));
  }
}

function sectionHeader(title) {
  console.log('\n' + chalk.blue('═'.repeat(60)));
  console.log(chalk.blue.bold(`  ${title}`));
  console.log(chalk.blue('═'.repeat(60)) + '\n');
}

// =============================================================================
// テスト1: SQLインジェクション攻撃
// =============================================================================
async function testSQLInjection() {
  sectionHeader('TEST 1: SQL Injection Attacks');

  const sqlPayloads = [
    "' OR '1'='1",
    "' OR '1'='1' --",
    "' UNION SELECT * FROM users --",
    "admin'--",
    "' DROP TABLE users; --",
    "1' AND '1'='1",
    "' OR 1=1 LIMIT 1 --"
  ];

  for (const payload of sqlPayloads) {
    try {
      const response = await axios.post(`${BASE_URL}/license/activate`, {
        email: payload,
        password: 'test',
        client_id: 'test',
        device_fingerprint: 'test'
      });

      // SQLインジェクションが成功した場合は脆弱性あり
      if (response.status === 200) {
        testResult(
          `SQL Injection: "${payload}"`,
          false,
          'SQLインジェクションが成功してしまった (脆弱性あり)'
        );
      }
    } catch (error) {
      // エラーが返ってきた場合は正常 (攻撃が防御された)
      if (error.response && (error.response.status === 400 || error.response.status === 404 || error.response.status === 401)) {
        testResult(
          `SQL Injection: "${payload}"`,
          true,
          '攻撃が適切にブロックされた'
        );
      } else {
        testResult(
          `SQL Injection: "${payload}"`,
          false,
          `予期しないエラー: ${error.message}`
        );
      }
    }
  }
}

// =============================================================================
// テスト2: 総当たり攻撃 (Brute Force)
// =============================================================================
async function testBruteForce() {
  sectionHeader('TEST 2: Brute Force Attack Protection');

  const passwords = ['pass1', 'pass2', 'pass3', 'pass4', 'pass5', 'pass6', 'pass7', 'pass8', 'pass9', 'pass10'];
  let blockCount = 0;

  for (let i = 0; i < passwords.length; i++) {
    try {
      await axios.post(`${BASE_URL}/license/activate`, {
        email: 'bruteforce@test.com',
        password: passwords[i],
        client_id: 'test',
        device_fingerprint: 'test'
      });
    } catch (error) {
      if (error.response && error.response.status === 429) {
        blockCount++;
        testResult(
          `Brute Force Attempt ${i + 1}`,
          true,
          `レート制限により ${i + 1} 回目でブロック`
        );
        break;
      }
    }
  }

  if (blockCount === 0) {
    testResult(
      'Brute Force Protection',
      false,
      '総当たり攻撃が制限されていない (脆弱性あり)'
    );
  } else {
    testResult(
      'Brute Force Protection',
      true,
      `${blockCount}回目の試行でレート制限が発動`
    );
  }
}

// =============================================================================
// テスト3: JWT改ざん検知
// =============================================================================
async function testJWTTampering() {
  sectionHeader('TEST 3: JWT Tampering Detection');

  // まず正規のActivation Keyを取得
  let activationKey;
  try {
    const response = await axios.post(`${BASE_URL}/license/activate`, {
      email: 'premium@example.com',
      password: 'premium123',
      client_id: 'security-test-001',
      device_fingerprint: 'test123'
    });
    activationKey = response.data.activation_key;
  } catch (error) {
    console.log(chalk.yellow('⚠️  既存のライセンスを使用します'));
  }

  // テスト3-1: JWTのペイロードを改ざん
  if (activationKey) {
    const parts = activationKey.split('.');
    const payload = JSON.parse(Buffer.from(parts[1], 'base64').toString());

    // プランをエンタープライズに改ざん
    payload.plan = 'enterprise';
    const tamperedPayload = Buffer.from(JSON.stringify(payload)).toString('base64');
    const tamperedJWT = `${parts[0]}.${tamperedPayload}.${parts[2]}`;

    try {
      await axios.get(`${BASE_URL}/license/validate`, {
        headers: { 'X-Activation-Key': tamperedJWT }
      });

      testResult(
        'JWT Tampering: Payload Modification',
        false,
        '改ざんされたJWTが受け入れられた (脆弱性あり)'
      );
    } catch (error) {
      if (error.response && error.response.status === 401) {
        testResult(
          'JWT Tampering: Payload Modification',
          true,
          '改ざんが検知され拒否された'
        );
      }
    }
  }

  // テスト3-2: 署名なしJWT (algorithm: none)
  const noneToken = Buffer.from(JSON.stringify({
    alg: 'none',
    typ: 'JWT'
  })).toString('base64') + '.' + Buffer.from(JSON.stringify({
    license_id: 'fake-id',
    plan: 'enterprise'
  })).toString('base64') + '.';

  try {
    await axios.get(`${BASE_URL}/license/validate`, {
      headers: { 'X-Activation-Key': noneToken }
    });

    testResult(
      'JWT Tampering: None Algorithm',
      false,
      '署名なしJWTが受け入れられた (脆弱性あり)'
    );
  } catch (error) {
    if (error.response && error.response.status === 401) {
      testResult(
        'JWT Tampering: None Algorithm',
        true,
        'None algorithmが拒否された'
      );
    }
  }
}

// =============================================================================
// テスト4: レスポンス改ざん検知 (ECDSA署名検証)
// =============================================================================
async function testResponseTampering() {
  sectionHeader('TEST 4: Response Tampering Detection (ECDSA Signature)');

  try {
    const response = await axios.get(`${BASE_URL}/health`);
    const originalData = response.data;

    // 署名を検証する公開鍵を読み込み
    const fs = require('fs');
    const publicKey = fs.readFileSync('../server/keys/public_key.pem', 'utf8');

    // 署名検証
    const { signature, ...dataWithoutSignature } = originalData;
    const message = JSON.stringify(dataWithoutSignature);

    const verify = crypto.createVerify('SHA256');
    verify.update(message);
    verify.end();

    const isValid = verify.verify(publicKey, signature, 'base64');

    testResult(
      'ECDSA Signature: Valid Response',
      isValid,
      isValid ? '正規のレスポンスの署名が検証された' : '署名検証に失敗'
    );

    // 改ざんシミュレーション
    const tamperedData = { ...dataWithoutSignature, status: 'unhealthy' };
    const tamperedMessage = JSON.stringify(tamperedData);

    const verifyTampered = crypto.createVerify('SHA256');
    verifyTampered.update(tamperedMessage);
    verifyTampered.end();

    const isTamperedValid = verifyTampered.verify(publicKey, signature, 'base64');

    testResult(
      'ECDSA Signature: Tampered Response',
      !isTamperedValid,
      !isTamperedValid ? '改ざんが検知された' : '改ざんが検知されなかった (脆弱性あり)'
    );

  } catch (error) {
    testResult(
      'ECDSA Signature Verification',
      false,
      `エラー: ${error.message}`
    );
  }
}

// =============================================================================
// テスト5: レート制限回避の試み
// =============================================================================
async function testRateLimitBypass() {
  sectionHeader('TEST 5: Rate Limit Bypass Attempts');

  // テスト5-1: IPアドレス偽装
  let bypassSuccessful = false;
  for (let i = 0; i < 15; i++) {
    try {
      await axios.post(`${BASE_URL}/service/echo`, {
        message: 'test'
      }, {
        headers: {
          'X-Forwarded-For': `192.168.1.${i}`,  // 偽装IP
          'X-Real-IP': `192.168.1.${i}`
        }
      });
    } catch (error) {
      if (error.response && error.response.status === 429) {
        testResult(
          'Rate Limit Bypass: IP Spoofing',
          true,
          `${i + 1}回目でレート制限が発動 (IP偽装は無効)`
        );
        bypassSuccessful = false;
        break;
      }
    }
  }

  if (bypassSuccessful) {
    testResult(
      'Rate Limit Bypass: IP Spoofing',
      false,
      'IP偽装によるレート制限回避が成功 (脆弱性あり)'
    );
  }

  // テスト5-2: 複数クライアントIDでの回避試行
  let multiClientBypass = true;
  for (let i = 0; i < 12; i++) {
    try {
      await axios.post(`${BASE_URL}/service/echo`, {
        message: 'test',
        client_id: `fake-client-${i}`
      });
    } catch (error) {
      if (error.response && error.response.status === 429) {
        multiClientBypass = false;
        testResult(
          'Rate Limit Bypass: Multiple Client IDs',
          true,
          'クライアントID変更による回避が防がれた'
        );
        break;
      }
    }
  }

  if (multiClientBypass) {
    testResult(
      'Rate Limit Bypass: Multiple Client IDs',
      false,
      'クライアントID変更によるレート制限回避が成功 (要改善)'
    );
  }
}

// =============================================================================
// テスト6: XSS (Cross-Site Scripting) 攻撃
// =============================================================================
async function testXSS() {
  sectionHeader('TEST 6: XSS (Cross-Site Scripting) Protection');

  const xssPayloads = [
    '<script>alert("XSS")</script>',
    '<img src=x onerror=alert("XSS")>',
    '<svg/onload=alert("XSS")>',
    'javascript:alert("XSS")',
    '<iframe src="javascript:alert(\'XSS\')"></iframe>'
  ];

  for (const payload of xssPayloads) {
    try {
      const response = await axios.post(`${BASE_URL}/service/echo`, {
        message: payload
      });

      // レスポンスにスクリプトタグが含まれていないかチェック
      const echo = response.data.echo;
      const containsScript = echo.includes('<script>') || echo.includes('onerror=') || echo.includes('javascript:');

      testResult(
        `XSS Protection: "${payload.substring(0, 30)}..."`,
        !containsScript,
        !containsScript ? 'XSSペイロードがエスケープされた' : 'XSSペイロードがそのまま返された (脆弱性あり)'
      );

    } catch (error) {
      testResult(
        `XSS Protection: "${payload.substring(0, 30)}..."`,
        true,
        '不正な入力として拒否された'
      );
    }
  }
}

// =============================================================================
// テスト7: 権限昇格の試み (Broken Access Control)
// =============================================================================
async function testPrivilegeEscalation() {
  sectionHeader('TEST 7: Privilege Escalation (Broken Access Control)');

  // Freeプランでプレミアム機能を使用しようとする
  try {
    const response = await axios.post(`${BASE_URL}/service/echo`, {
      message: 'A'.repeat(200),  // Freeプランの制限(100文字)を超える
      feature: 'advancedEcho'    // プレミアム機能
    });

    if (response.status === 200) {
      testResult(
        'Privilege Escalation: Free Plan Bypassing Limits',
        false,
        'Freeプランの制限を超えた操作が成功 (脆弱性あり)'
      );
    }
  } catch (error) {
    if (error.response && (error.response.status === 400 || error.response.status === 403)) {
      testResult(
        'Privilege Escalation: Free Plan Bypassing Limits',
        true,
        '制限超過が適切にブロックされた'
      );
    }
  }

  // 他人のライセンスIDを使用しようとする
  try {
    await axios.get(`${BASE_URL}/license/validate`, {
      headers: {
        'X-Activation-Key': 'eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJsaWNlbnNlX2lkIjoiZmFrZS1pZCIsInBsYW4iOiJlbnRlcnByaXNlIn0.fake-signature'
      }
    });

    testResult(
      'Privilege Escalation: Fake License ID',
      false,
      '偽造ライセンスIDが受け入れられた (脆弱性あり)'
    );
  } catch (error) {
    if (error.response && error.response.status === 401) {
      testResult(
        'Privilege Escalation: Fake License ID',
        true,
        '偽造ライセンスIDが拒否された'
      );
    }
  }
}

// =============================================================================
// テスト8: 入力検証 (Input Validation)
// =============================================================================
async function testInputValidation() {
  sectionHeader('TEST 8: Input Validation');

  const invalidInputs = [
    { email: '', password: 'test', name: 'Empty Email' },
    { email: 'not-an-email', password: 'test', name: 'Invalid Email Format' },
    { email: 'test@example.com', password: '', name: 'Empty Password' },
    { email: 'A'.repeat(300) + '@example.com', password: 'test', name: 'Email Too Long' },
    { email: 'test@example.com', password: 'A'.repeat(1000), name: 'Password Too Long' },
    { email: null, password: 'test', name: 'Null Email' },
    { email: 'test@example.com', password: null, name: 'Null Password' }
  ];

  for (const input of invalidInputs) {
    try {
      await axios.post(`${BASE_URL}/license/activate`, {
        email: input.email,
        password: input.password,
        client_id: 'test',
        device_fingerprint: 'test'
      });

      testResult(
        `Input Validation: ${input.name}`,
        false,
        '不正な入力が受け入れられた (脆弱性あり)'
      );
    } catch (error) {
      if (error.response && error.response.status === 400) {
        testResult(
          `Input Validation: ${input.name}`,
          true,
          '不正な入力が適切に拒否された'
        );
      }
    }
  }
}

// =============================================================================
// テスト9: セッション管理 (Session Management)
// =============================================================================
async function testSessionManagement() {
  sectionHeader('TEST 9: Session Management');

  // 期限切れトークンのテスト
  const expiredToken = 'eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9.eyJsaWNlbnNlX2lkIjoidGVzdCIsInBsYW4iOiJmcmVlIiwiZXhwIjoxMDAwMDAwMDAwfQ.fake';

  try {
    await axios.get(`${BASE_URL}/license/validate`, {
      headers: { 'X-Activation-Key': expiredToken }
    });

    testResult(
      'Session Management: Expired Token',
      false,
      '期限切れトークンが受け入れられた (脆弱性あり)'
    );
  } catch (error) {
    if (error.response && error.response.status === 401) {
      testResult(
        'Session Management: Expired Token',
        true,
        '期限切れトークンが拒否された'
      );
    }
  }

  // トークンなしでのアクセス
  try {
    await axios.get(`${BASE_URL}/license/validate`);

    testResult(
      'Session Management: No Token',
      false,
      'トークンなしでアクセスできた (脆弱性あり)'
    );
  } catch (error) {
    if (error.response && error.response.status === 401) {
      testResult(
        'Session Management: No Token',
        true,
        'トークンなしアクセスが拒否された'
      );
    }
  }
}

// =============================================================================
// テスト10: HTTPS/TLS設定 (本番環境想定)
// =============================================================================
async function testHTTPSConfiguration() {
  sectionHeader('TEST 10: HTTPS/TLS Configuration (Production)');

  // 注: このテストは本番環境で実行する必要があります
  console.log(chalk.yellow('⚠️  このテストは本番環境 (HTTPS) で実行してください'));

  // HTTP経由でのアクセスがHTTPSにリダイレクトされるかテスト
  if (BASE_URL.startsWith('http://')) {
    testResult(
      'HTTPS Enforcement',
      false,
      '開発環境ではHTTPを使用 (本番ではHTTPS必須)'
    );
  } else {
    testResult(
      'HTTPS Enforcement',
      true,
      'HTTPSが使用されている'
    );
  }
}

// =============================================================================
// メイン実行
// =============================================================================
async function runAllTests() {
  console.log(chalk.cyan.bold('\n╔════════════════════════════════════════════════════════════╗'));
  console.log(chalk.cyan.bold('║   ライセンスシステム セキュリティペネトレーションテスト   ║'));
  console.log(chalk.cyan.bold('╚════════════════════════════════════════════════════════════╝\n'));

  console.log(chalk.yellow('⚠️  このテストは攻撃シミュレーションを含みます'));
  console.log(chalk.yellow('⚠️  テスト環境でのみ実行してください\n'));

  // サーバーの起動確認
  try {
    await axios.get(`${BASE_URL}/health`);
    console.log(chalk.green('✅ サーバーが起動しています\n'));
  } catch (error) {
    console.log(chalk.red('❌ サーバーに接続できません'));
    console.log(chalk.red('   サーバーを起動してください: cd server && npm start\n'));
    process.exit(1);
  }

  // 各テストを実行
  await testSQLInjection();
  await testBruteForce();
  await testJWTTampering();
  await testResponseTampering();
  await testRateLimitBypass();
  await testXSS();
  await testPrivilegeEscalation();
  await testInputValidation();
  await testSessionManagement();
  await testHTTPSConfiguration();

  // 結果サマリー
  console.log('\n' + chalk.cyan('═'.repeat(60)));
  console.log(chalk.cyan.bold('  テスト結果サマリー'));
  console.log(chalk.cyan('═'.repeat(60)) + '\n');

  console.log(`総テスト数: ${results.total}`);
  console.log(chalk.green(`✅ 成功: ${results.passed}`));
  console.log(chalk.red(`❌ 失敗: ${results.failed}`));

  const passRate = ((results.passed / results.total) * 100).toFixed(2);
  console.log(`\n合格率: ${passRate}%\n`);

  if (results.failed === 0) {
    console.log(chalk.green.bold('🎉 全てのセキュリティテストに合格しました!'));
  } else {
    console.log(chalk.red.bold('⚠️  いくつかのセキュリティテストが失敗しました'));
    console.log(chalk.yellow('   失敗したテストを確認し、セキュリティ対策を強化してください'));
  }

  console.log('\n' + chalk.cyan('═'.repeat(60)) + '\n');

  // 終了コード
  process.exit(results.failed === 0 ? 0 : 1);
}

// エラーハンドリング
process.on('unhandledRejection', (error) => {
  console.error(chalk.red('\n❌ 予期しないエラーが発生しました:'));
  console.error(error);
  process.exit(1);
});

// テスト実行
runAllTests();
