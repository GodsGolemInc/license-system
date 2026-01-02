/**
 * ミドルウェア
 * 認証、レートリミット、ロギング
 */

const { verifyAccessToken } = require('./crypto');
const { getLicenseByActivationKey, checkRateLimit } = require('./database');
const { getLimitsForPlan, STATUS_CODES, ERROR_MESSAGES } = require('../../shared/constants');

/**
 * ライセンス検証ミドルウェア
 */
function validateLicense(req, res, next) {
  const activationKey = req.headers['x-activation-key'];

  if (!activationKey) {
    // 無料版として扱う (アクティベーションキーなし)
    req.license = null;
    req.planType = 'free';
    return next();
  }

  // JWT検証
  const decoded = verifyAccessToken(activationKey);

  if (!decoded) {
    return res.status(STATUS_CODES.UNAUTHORIZED).json({
      error: ERROR_MESSAGES.INVALID_TOKEN
    });
  }

  // データベースからライセンス取得
  const license = getLicenseByActivationKey(activationKey);

  if (!license || license.is_active !== 1) {
    return res.status(STATUS_CODES.UNAUTHORIZED).json({
      error: ERROR_MESSAGES.INVALID_TOKEN
    });
  }

  // サブスクリプション有効期限チェック
  if (license.end_date && new Date(license.end_date) < new Date()) {
    return res.status(STATUS_CODES.FORBIDDEN).json({
      error: ERROR_MESSAGES.LICENSE_EXPIRED
    });
  }

  // リクエストに認証情報を追加
  req.license = license;
  req.planType = license.plan_type;
  req.userId = license.user_id;

  next();
}

/**
 * レートリミットミドルウェア
 */
function rateLimitMiddleware(req, res, next) {
  const planType = req.planType || 'free';
  const limits = getLimitsForPlan(planType);

  const licenseId = req.license ? req.license.license_id : null;

  // レートリミットチェック
  const rateLimit = checkRateLimit(
    licenseId,
    limits.maxRequestsPerHour,
    parseInt(process.env.RATE_LIMIT_WINDOW_MS) || 3600000
  );

  if (!rateLimit.allowed) {
    return res.status(STATUS_CODES.TOO_MANY_REQUESTS).json({
      error: ERROR_MESSAGES.RATE_LIMIT_EXCEEDED,
      retryAfter: 3600,
      upgrade_url: 'http://localhost:3000/api/v1/license/upgrade'
    });
  }

  // レスポンスヘッダーにレート制限情報を追加
  res.setHeader('X-RateLimit-Limit', limits.maxRequestsPerHour);
  res.setHeader('X-RateLimit-Remaining', rateLimit.remaining);

  next();
}

/**
 * ロギングミドルウェア
 */
function loggerMiddleware(req, res, next) {
  const start = Date.now();

  res.on('finish', () => {
    const duration = Date.now() - start;
    const planType = req.planType || 'anonymous';

    console.log(
      `[${new Date().toISOString()}]`,
      `${req.method} ${req.path}`,
      `- ${res.statusCode}`,
      `- ${duration}ms`,
      `- Plan: ${planType}`
    );
  });

  next();
}

/**
 * エラーハンドリングミドルウェア
 */
function errorHandler(err, req, res, next) {
  console.error('❌ Error:', err);

  res.status(STATUS_CODES.INTERNAL_ERROR).json({
    error: ERROR_MESSAGES.SERVICE_UNAVAILABLE,
    message: process.env.NODE_ENV === 'development' ? err.message : undefined
  });
}

module.exports = {
  validateLicense,
  rateLimitMiddleware,
  loggerMiddleware,
  errorHandler
};
