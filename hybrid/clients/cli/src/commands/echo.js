/**
 * Echo Command
 * Calls the echo service to test plan-based features
 */

const chalk = require('chalk');
const ora = require('ora');
const api = require('../api');
const config = require('../config');

/**
 * Execute echo command
 * @param {object} options - Command options
 */
async function execute(options) {
  const { message } = options;

  // Check if activation key is stored
  if (!config.hasActivationKey()) {
    console.error(chalk.red('❌ No activation key found'));
    console.log(chalk.yellow('💡 Run "license-cli activate" first to activate your license'));
    process.exit(1);
  }

  // Validate message input
  if (!message) {
    console.error(chalk.red('❌ Error: message is required'));
    console.log(chalk.yellow('Usage: license-cli echo --message "your message"'));
    process.exit(1);
  }

  const { activationKey } = config.getActivation();
  const spinner = ora('Calling echo service...').start();

  try {
    // Call echo API
    const result = await api.echoService(activationKey, message);

    if (result.success) {
      spinner.succeed(chalk.green('✅ Echo service responded!'));

      console.log();
      console.log(chalk.cyan('📨 Echo Response:'));
      console.log(chalk.white(`   Original:  ${result.data.original}`));
      console.log(chalk.white(`   Echoed:    ${result.data.echo}`));
      console.log(chalk.white(`   Uppercase: ${result.data.uppercase}`));

      // Display features based on plan
      if (result.data.premium_feature) {
        console.log(chalk.magenta(`   ⭐ Reversed:  ${result.data.premium_feature}`));
      }

      if (result.data.enterprise_feature) {
        console.log(chalk.yellow(`   💎 Base64:    ${result.data.enterprise_feature}`));
      }

      console.log();
      console.log(chalk.cyan('ℹ️  Service Info:'));
      console.log(chalk.white(`   Plan:      ${result.data.plan}`));
      console.log(chalk.white(`   User:      ${result.data.user_id}`));
      console.log(chalk.white(`   Timestamp: ${result.timestamp}`));

      // Display feature availability
      console.log();
      if (!result.data.premium_feature && !result.data.enterprise_feature) {
        console.log(chalk.gray('💡 Upgrade to Premium or Enterprise for advanced features:'));
        console.log(chalk.gray('   - Premium: String reversal'));
        console.log(chalk.gray('   - Enterprise: Base64 encoding'));
      } else if (!result.data.enterprise_feature) {
        console.log(chalk.gray('💡 Upgrade to Enterprise for Base64 encoding feature'));
      }
    } else {
      spinner.fail(chalk.red('❌ Echo service failed'));
      console.error(chalk.red(`   Error: ${result.error?.message || 'Unknown error'}`));
      process.exit(1);
    }
  } catch (error) {
    spinner.fail(chalk.red('❌ Echo service failed'));
    console.error(chalk.red(`   Error: ${error.message}`));
    process.exit(1);
  }
}

module.exports = {
  execute
};
