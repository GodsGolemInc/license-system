/**
 * Error Handler Middleware
 * Central error handling for the API Gateway
 */

/**
 * Error handler middleware
 * Catches and formats all errors
 */
const errorHandler = (err, req, res, next) => {
  console.error('❌ Error:', err);

  // Default error response
  let status = err.status || 500;
  let code = err.code || 'INTERNAL_ERROR';
  let message = err.message || 'Internal server error';

  // Handle specific error types
  if (err.name === 'ValidationError') {
    status = 400;
    code = 'VALIDATION_ERROR';
  } else if (err.name === 'UnauthorizedError') {
    status = 401;
    code = 'UNAUTHORIZED';
  } else if (err.name === 'ForbiddenError') {
    status = 403;
    code = 'FORBIDDEN';
  } else if (err.name === 'NotFoundError') {
    status = 404;
    code = 'NOT_FOUND';
  } else if (err.code === 'ECONNREFUSED') {
    status = 503;
    code = 'SERVICE_UNAVAILABLE';
    message = 'Upstream service unavailable';
  } else if (err.code === 'ETIMEDOUT' || err.code === 'ESOCKETTIMEDOUT') {
    status = 504;
    code = 'GATEWAY_TIMEOUT';
    message = 'Upstream service timeout';
  }

  // Prepare error response
  const errorResponse = {
    success: false,
    error: {
      code,
      message
    },
    timestamp: new Date().toISOString()
  };

  // Include stack trace in development
  if (process.env.NODE_ENV === 'development' && err.stack) {
    errorResponse.error.stack = err.stack;
  }

  // Send error response
  res.status(status).json(errorResponse);
};

module.exports = errorHandler;
