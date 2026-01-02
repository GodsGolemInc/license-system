#!/usr/bin/env node
/**
 * Echo Service Client with License Authentication
 * 商用グレードライセンス認証システムのデモクライアント
 */

require('dotenv').config();
const axios = require('axios');
const readline = require('readline-sync');
const chalk = require('chalk');

const {
  verifyServerSignature,
  saveLicense,
  loadLicense,
  deleteLicense,
  displayLicenseInfo
} = require('./license');

const SERVER_URL = process.env.LICENSE_SERVER_URL || 'http://localhost:3000';
const CLIENT_ID = process.env.CLIENT_ID || 'demo-client-001';

/**
 * ライセンスアクティベーション
 */
async function activateLicense() {
  console.log(chalk.blue('\n🔐 License Activation'));
  console.log('='.repeat(60));

  const email = readline.question('Email: ');
  const password = readline.question('Password: ', { hideEchoBack: true });

  console.log('\n⏳ Activating license...');

  try {
    const response = await axios.post(`${SERVER_URL}/api/v1/license/activate`, {
      email,
      password,
      client_id: CLIENT_ID
    });

    // 署名検証
    verifyServerSignature(response.data);
    console.log(chalk.green('✅ Signature verified'));

    // ライセンス保存
    saveLicense(response.data.activation_key, response.data);

    console.log(chalk.green('\n✅ License activated successfully!'));
    displayLicenseInfo(response.data);

  } catch (error) {
    if (error.response) {
      console.error(chalk.red(`\n❌ Activation failed: ${error.response.data.error || error.message}`));
    } else {
      console.error(chalk.red(`\n❌ Network error: ${error.message}`));
    }
  }
}

/**
 * ライセンス検証
 */
async function validateLicense() {
  console.log(chalk.blue('\n🔍 License Validation'));
  console.log('='.repeat(60));

  const savedLicense = loadLicense();

  const headers = {};
  if (savedLicense && savedLicense.activation_key) {
    headers['X-Activation-Key'] = savedLicense.activation_key;
    console.log('🔑 Using saved activation key');
  } else {
    console.log('ℹ️  No activation key found (free tier mode)');
  }

  try {
    const response = await axios.get(`${SERVER_URL}/api/v1/license/validate`, { headers });

    // 署名検証
    verifyServerSignature(response.data);
    console.log(chalk.green('✅ Signature verified'));

    console.log(chalk.green('\n✅ License is valid'));

    console.log('\n' + '='.repeat(60));
    console.log('📊 License Details');
    console.log('='.repeat(60));
    console.log(`Status: ${response.data.status}`);
    console.log(`Premium: ${response.data.premium ? 'Yes' : 'No'}`);
    console.log(`Plan: ${response.data.plan_type}`);

    console.log('\n📏 Limits:');
    console.log(`  Max Requests/Hour: ${response.data.limits.max_requests_per_hour || 'Unlimited'}`);
    console.log(`  Max Message Length: ${response.data.limits.max_message_length} chars`);

    console.log('\n✨ Features:');
    for (const [feature, enabled] of Object.entries(response.data.features)) {
      const status = enabled ? chalk.green('✓') : chalk.red('✗');
      console.log(`  ${status} ${feature}`);
    }

    if (response.data.upgrade_url) {
      console.log(chalk.yellow(`\n⬆️  Upgrade: ${response.data.upgrade_url}`));
    }

    console.log('='.repeat(60) + '\n');

  } catch (error) {
    if (error.response) {
      console.error(chalk.red(`\n❌ Validation failed: ${error.response.data.error || error.message}`));
    } else {
      console.error(chalk.red(`\n❌ Network error: ${error.message}`));
    }
  }
}

/**
 * ライセンス状態確認
 */
async function checkStatus() {
  console.log(chalk.blue('\n📋 License Status'));
  console.log('='.repeat(60));

  const savedLicense = loadLicense();

  if (!savedLicense || !savedLicense.activation_key) {
    console.log(chalk.yellow('⚠️  No active license found'));
    console.log('ℹ️  Run "npm run activate" to activate a license\n');
    return;
  }

  const headers = {
    'X-Activation-Key': savedLicense.activation_key
  };

  try {
    const response = await axios.get(`${SERVER_URL}/api/v1/license/status`, { headers });

    // 署名検証
    verifyServerSignature(response.data);

    displayLicenseInfo(response.data);

  } catch (error) {
    if (error.response) {
      console.error(chalk.red(`❌ ${error.response.data.error || error.message}\n`));
    } else {
      console.error(chalk.red(`❌ Network error: ${error.message}\n`));
    }
  }
}

/**
 * エコーサービスを使用
 */
async function useEchoService() {
  console.log(chalk.blue('\n🔊 Echo Service'));
  console.log('='.repeat(60));

  const savedLicense = loadLicense();

  const headers = {};
  if (savedLicense && savedLicense.activation_key) {
    headers['X-Activation-Key'] = savedLicense.activation_key;
    console.log('🔑 Using saved activation key');
  } else {
    console.log(chalk.yellow('⚠️  No activation key (free tier mode)'));
  }

  const message = readline.question('\nEnter message to echo: ');

  if (!message) {
    console.log(chalk.red('❌ Message cannot be empty'));
    return;
  }

  console.log('⏳ Sending message...');

  try {
    const response = await axios.post(
      `${SERVER_URL}/api/v1/service/echo`,
      { message },
      { headers }
    );

    console.log(chalk.green('\n✅ Response received:'));
    console.log('\n' + '='.repeat(60));
    console.log('📨 Echo Response');
    console.log('='.repeat(60));
    console.log(`Original: ${response.data.original}`);
    console.log(`Echo: ${chalk.cyan(response.data.echo)}`);
    console.log(`Length: ${response.data.length} characters`);
    console.log(`Plan: ${response.data.plan}`);
    console.log(`Premium Features: ${response.data.premium_features_used ? 'Yes' : 'No'}`);
    console.log('='.repeat(60) + '\n');

    // レート制限情報を表示
    if (response.headers['x-ratelimit-limit']) {
      console.log(`⏱️  Rate Limit: ${response.headers['x-ratelimit-remaining']}/${response.headers['x-ratelimit-limit']} remaining\n`);
    }

  } catch (error) {
    if (error.response) {
      console.error(chalk.red(`\n❌ ${error.response.data.error || error.message}`));

      if (error.response.data.upgrade_url) {
        console.log(chalk.yellow(`⬆️  Upgrade: ${error.response.data.upgrade_url}\n`));
      }
    } else {
      console.error(chalk.red(`\n❌ Network error: ${error.message}\n`));
    }
  }
}

/**
 * インタラクティブメニュー
 */
async function interactiveMenu() {
  console.log(chalk.bold.blue('\n╔════════════════════════════════════════════════════════╗'));
  console.log(chalk.bold.blue('║     License-Protected Echo Service Client v1.0        ║'));
  console.log(chalk.bold.blue('╚════════════════════════════════════════════════════════╝\n'));

  while (true) {
    console.log(chalk.yellow('Menu:'));
    console.log('  1. Activate License');
    console.log('  2. Validate License');
    console.log('  3. Check License Status');
    console.log('  4. Use Echo Service');
    console.log('  5. Deactivate License');
    console.log('  0. Exit');

    const choice = readline.question('\nSelect option: ');

    switch (choice) {
      case '1':
        await activateLicense();
        break;
      case '2':
        await validateLicense();
        break;
      case '3':
        await checkStatus();
        break;
      case '4':
        await useEchoService();
        break;
      case '5':
        deleteLicense();
        console.log(chalk.green('✅ License deactivated\n'));
        break;
      case '0':
        console.log(chalk.green('\n👋 Goodbye!\n'));
        process.exit(0);
      default:
        console.log(chalk.red('❌ Invalid option\n'));
    }
  }
}

// メイン実行
(async () => {
  const args = process.argv.slice(2);

  if (args.length === 0) {
    await interactiveMenu();
  } else {
    const command = args[0];

    switch (command) {
      case 'activate':
        await activateLicense();
        break;
      case 'validate':
        await validateLicense();
        break;
      case 'status':
        await checkStatus();
        break;
      case 'echo':
        await useEchoService();
        break;
      case 'deactivate':
        deleteLicense();
        console.log(chalk.green('✅ License deactivated\n'));
        break;
      default:
        console.log(chalk.red(`❌ Unknown command: ${command}`));
        console.log('\nAvailable commands:');
        console.log('  activate   - Activate license');
        console.log('  validate   - Validate license');
        console.log('  status     - Check license status');
        console.log('  echo       - Use echo service');
        console.log('  deactivate - Deactivate license');
    }

    process.exit(0);
  }
})();
