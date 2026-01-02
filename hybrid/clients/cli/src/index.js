#!/usr/bin/env node

/**
 * Hybrid License System CLI
 * Command-line client for license activation and management
 */

const { program } = require('commander');
const chalk = require('chalk');
const config = require('./config');
const activateCmd = require('./commands/activate');
const validateCmd = require('./commands/validate');
const echoCmd = require('./commands/echo');
const api = require('./api');
const pkg = require('../package.json');

// Configure program
program
  .name('license-cli')
  .description('Command-line client for Hybrid License System')
  .version(pkg.version);

// Global options
program
  .option('--api-url <url>', 'API Gateway base URL', 'http://localhost:3000')
  .option('--timeout <ms>', 'Request timeout in milliseconds', '10000')
  .hook('preAction', (thisCommand) => {
    // Apply global options to config
    const options = thisCommand.opts();
    if (options.apiUrl) {
      config.set('apiBaseUrl', options.apiUrl);
    }
    if (options.timeout) {
      config.set('timeout', parseInt(options.timeout, 10));
    }
  });

// Activate command
program
  .command('activate')
  .description('Activate a license and store the activation key')
  .option('-e, --email <email>', 'User email address')
  .option('-p, --password <password>', 'User password')
  .option('-c, --client-id <clientId>', 'Client identifier (unique device/app ID)')
  .action(async (options) => {
    await activateCmd.execute(options);
  });

// Validate command
program
  .command('validate')
  .description('Validate the stored license')
  .action(async (options) => {
    await validateCmd.execute(options);
  });

// Echo command (demo service)
program
  .command('echo')
  .description('Call the echo service to test plan-based features')
  .option('-m, --message <message>', 'Message to echo')
  .action(async (options) => {
    await echoCmd.execute(options);
  });

// Config command
program
  .command('config')
  .description('Manage CLI configuration')
  .option('-s, --show', 'Show current configuration')
  .option('-r, --reset', 'Reset configuration to defaults')
  .option('--path', 'Show configuration file path')
  .action((options) => {
    if (options.show) {
      console.log(chalk.cyan('📋 Current Configuration:'));
      const cfg = config.get();
      Object.keys(cfg).forEach(key => {
        if (key === 'activationKey') {
          console.log(chalk.white(`   ${key}: ${cfg[key] ? '***' + cfg[key].slice(-8) : '(not set)'}`));
        } else if (key === 'password') {
          console.log(chalk.white(`   ${key}: ********`));
        } else {
          console.log(chalk.white(`   ${key}: ${cfg[key] || '(not set)'}`));
        }
      });
    } else if (options.reset) {
      config.clear();
      console.log(chalk.green('✅ Configuration reset to defaults'));
    } else if (options.path) {
      console.log(chalk.cyan('📁 Configuration file:'));
      console.log(chalk.white(`   ${config.getPath()}`));
    } else {
      console.log(chalk.yellow('Use --show, --reset, or --path'));
    }
  });

// Health command
program
  .command('health')
  .description('Check API Gateway health status')
  .action(async () => {
    try {
      const result = await api.healthCheck();
      console.log(chalk.green('✅ API Gateway is healthy'));
      console.log(chalk.cyan('📊 Status:'));
      console.log(chalk.white(`   Service:  ${result.service}`));
      console.log(chalk.white(`   Status:   ${result.status}`));
      console.log(chalk.white(`   Version:  ${result.version}`));
      console.log(chalk.white(`   Uptime:   ${result.uptime ? result.uptime.toFixed(2) + 's' : 'N/A'}`));

      if (result.services) {
        console.log();
        console.log(chalk.cyan('🔌 Upstream Services:'));
        Object.entries(result.services).forEach(([name, status]) => {
          const icon = status === 'healthy' ? '✅' : '❌';
          console.log(chalk.white(`   ${icon} ${name}: ${status}`));
        });
      }
    } catch (error) {
      console.log(chalk.red('❌ API Gateway is unreachable'));
      console.error(chalk.red(`   Error: ${error.message}`));
      process.exit(1);
    }
  });

// Info command
program
  .command('info')
  .description('Show stored license information')
  .action(() => {
    if (!config.hasActivationKey()) {
      console.log(chalk.yellow('⚠️  No license activated'));
      console.log(chalk.gray('   Run "license-cli activate" to activate a license'));
      return;
    }

    const { activationKey, email, clientId } = config.getActivation();
    console.log(chalk.cyan('📋 Stored License Information:'));
    console.log(chalk.white(`   Email:          ${email || '(not set)'}`));
    console.log(chalk.white(`   Client ID:      ${clientId || '(not set)'}`));
    console.log(chalk.white(`   Activation Key: ***${activationKey ? activationKey.slice(-12) : ''}`));
    console.log();
    console.log(chalk.gray(`   Config file: ${config.getPath()}`));
    console.log();
    console.log(chalk.yellow('💡 Run "license-cli validate" to check if your license is still valid'));
  });

// Parse command line arguments
program.parse();

// Show help if no command provided
if (!process.argv.slice(2).length) {
  program.outputHelp();
}
