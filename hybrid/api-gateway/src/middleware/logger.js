/**
 * Custom Logger Middleware
 * Logs request details for monitoring and debugging
 */

/**
 * Logger middleware
 * Logs incoming requests with timestamp, method, path, and IP
 */
const logger = (req, res, next) => {
  const start = Date.now();

  // Log request
  console.log(`[${new Date().toISOString()}] ${req.method} ${req.path} - ${req.ip}`);

  // Log response on finish
  res.on('finish', () => {
    const duration = Date.now() - start;
    const status = res.statusCode;
    const statusEmoji = status < 400 ? '✅' : '❌';

    console.log(
      `${statusEmoji} [${new Date().toISOString()}] ` +
      `${req.method} ${req.path} - ` +
      `${status} - ${duration}ms - ${req.ip}`
    );
  });

  next();
};

module.exports = logger;
