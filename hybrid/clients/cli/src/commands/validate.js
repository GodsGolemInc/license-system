/**
 * Validate Command
 * Validates the stored license and displays plan information
 */

const chalk = require('chalk');
const ora = require('ora');
const api = require('../api');
const config = require('../config');

/**
 * Execute validate command
 * @param {object} options - Command options
 */
async function execute(options) {
  // Check if activation key is stored
  if (!config.hasActivationKey()) {
    console.error(chalk.red('❌ No activation key found'));
    console.log(chalk.yellow('💡 Run "license-cli activate" first to activate your license'));
    process.exit(1);
  }

  const { activationKey } = config.getActivation();
  const spinner = ora('Validating license...').start();

  try {
    // Call validation API
    const result = await api.validateLicense(activationKey);

    if (result.success) {
      const { user, plan, limits, features } = result.data;

      spinner.succeed(chalk.green('✅ License is valid!'));

      console.log();
      console.log(chalk.cyan('👤 User Information:'));
      console.log(chalk.white(`   Email:    ${user.email}`));
      console.log(chalk.white(`   User ID:  ${user.user_id}`));
      console.log(chalk.white(`   Plan:     ${user.plan}`));

      console.log();
      console.log(chalk.cyan('📊 Plan Details:'));
      console.log(chalk.white(`   Name:        ${plan.name}`));
      console.log(chalk.white(`   Description: ${plan.description}`));
      console.log(chalk.white(`   Price:       ${plan.price}`));

      console.log();
      console.log(chalk.cyan('⚙️  Plan Limits:'));
      console.log(chalk.white(`   Max Licenses:   ${limits.max_licenses === 999999 ? 'Unlimited' : limits.max_licenses}`));
      console.log(chalk.white(`   API Rate Limit: ${limits.api_rate_limit} req/min`));
      console.log(chalk.white(`   Support Level:  ${limits.support_level}`));

      if (features && features.length > 0) {
        console.log();
        console.log(chalk.cyan('✨ Features:'));
        features.forEach(feature => {
          const icon = feature.enabled ? '✅' : '❌';
          console.log(chalk.white(`   ${icon} ${feature.name}`));
        });
      }

      console.log();
      console.log(chalk.gray(`   Timestamp: ${result.timestamp}`));
    } else {
      spinner.fail(chalk.red('❌ Validation failed'));
      console.error(chalk.red(`   Error: ${result.error?.message || 'Unknown error'}`));

      if (result.error?.code === 'INVALID_TOKEN' || result.error?.code === 'TOKEN_EXPIRED') {
        console.log(chalk.yellow('💡 Your license may have expired. Try activating again.'));
        console.log(chalk.yellow('   Run: license-cli activate --email <email> --password <password> --client-id <client-id>'));
      }

      process.exit(1);
    }
  } catch (error) {
    spinner.fail(chalk.red('❌ Validation failed'));
    console.error(chalk.red(`   Error: ${error.message}`));
    process.exit(1);
  }
}

module.exports = {
  execute
};
