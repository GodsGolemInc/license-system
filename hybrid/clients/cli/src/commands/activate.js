/**
 * Activate Command
 * Activates a license and stores the activation key
 */

const chalk = require('chalk');
const ora = require('ora');
const api = require('../api');
const config = require('../config');

/**
 * Execute activate command
 * @param {object} options - Command options
 */
async function execute(options) {
  const { email, password, clientId } = options;

  // Validate inputs
  if (!email || !password || !clientId) {
    console.error(chalk.red('❌ Error: email, password, and client-id are required'));
    console.log(chalk.yellow('Usage: license-cli activate --email <email> --password <password> --client-id <client-id>'));
    process.exit(1);
  }

  const spinner = ora('Activating license...').start();

  try {
    // Call activation API
    const result = await api.activateLicense(email, password, clientId);

    if (result.success) {
      // Store activation key
      config.storeActivation(result.data.activation_key, email, clientId);

      spinner.succeed(chalk.green('✅ License activated successfully!'));

      console.log();
      console.log(chalk.cyan('📋 License Information:'));
      console.log(chalk.white(`   Email:        ${result.data.email}`));
      console.log(chalk.white(`   User ID:      ${result.data.user_id}`));
      console.log(chalk.white(`   Plan:         ${result.data.plan}`));
      console.log(chalk.white(`   License ID:   ${result.data.license_id}`));
      console.log(chalk.white(`   Client ID:    ${result.data.client_id}`));
      console.log(chalk.white(`   Activated At: ${new Date(result.data.activated_at).toLocaleString()}`));
      console.log();
      console.log(chalk.gray(`   Config stored at: ${config.getPath()}`));
      console.log();
      console.log(chalk.yellow('💡 Tip: Use "license-cli validate" to check your license status'));
    } else {
      spinner.fail(chalk.red('❌ Activation failed'));
      console.error(chalk.red(`   Error: ${result.error?.message || 'Unknown error'}`));
      process.exit(1);
    }
  } catch (error) {
    spinner.fail(chalk.red('❌ Activation failed'));
    console.error(chalk.red(`   Error: ${error.message}`));
    process.exit(1);
  }
}

module.exports = {
  execute
};
