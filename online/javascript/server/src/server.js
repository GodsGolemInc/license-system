/**
 * License Server - 商用グレードのライセンス認証サーバー
 * Inspired by Video DownloadHelper architecture
 */

require('dotenv').config();
const express = require('express');
const cors = require('cors');

const {
  initDatabase,
  authenticateUser,
  getActiveSubscription,
  createLicense,
  validateLicense: dbValidateLicense
} = require('./database');

const {
  signResponse,
  generateAccessToken,
  generateDeviceFingerprint
} = require('./crypto');

const {
  validateLicense,
  rateLimitMiddleware,
  loggerMiddleware,
  errorHandler
} = require('./middleware');

const {
  STATUS_CODES,
  ERROR_MESSAGES,
  getLimitsForPlan
} = require('../../shared/constants');

const app = express();
const PORT = process.env.PORT || 3000;

// ミドルウェア設定
app.use(cors({ origin: process.env.CORS_ORIGIN || '*' }));
app.use(express.json());
app.use(loggerMiddleware);

// データベース初期化
initDatabase();

// ========================================
// ライセンス管理 API
// ========================================

/**
 * POST /api/v1/license/activate
 * ライセンスアクティベーション
 */
app.post('/api/v1/license/activate', async (req, res) => {
  try {
    const { email, password, client_id } = req.body;

    if (!email || !password || !client_id) {
      return res.status(STATUS_CODES.BAD_REQUEST).json({
        error: 'Email, password, and client_id are required'
      });
    }

    // ユーザー認証
    const user = authenticateUser(email, password);

    if (!user) {
      return res.status(STATUS_CODES.UNAUTHORIZED).json({
        error: ERROR_MESSAGES.INVALID_CREDENTIALS
      });
    }

    // アクティブなサブスクリプション確認
    const subscription = getActiveSubscription(user.user_id);

    if (!subscription) {
      return res.status(STATUS_CODES.FORBIDDEN).json({
        error: ERROR_MESSAGES.NO_ACTIVE_SUBSCRIPTION,
        message: 'Please purchase a subscription to activate'
      });
    }

    // デバイスフィンガープリント生成
    const deviceFingerprint = generateDeviceFingerprint(
      req.headers['user-agent'] || '',
      req.ip
    );

    // JWT アクセストークン生成
    const token = generateAccessToken({
      sub: user.user_id,
      email: user.email,
      plan: subscription.plan_type,
      client_id,
      subscription_id: subscription.subscription_id
    });

    // ライセンス作成
    const licenseId = createLicense(
      subscription.subscription_id,
      client_id,
      token,
      deviceFingerprint
    );

    // レスポンス生成
    const response = {
      status: 'activated',
      license_id: licenseId,
      activation_key: token,
      plan_type: subscription.plan_type,
      expires_at: subscription.end_date,
      message: 'License activated successfully'
    };

    // ECDSA P-256 署名
    const signedResponse = signResponse(response);

    res.status(STATUS_CODES.CREATED).json(signedResponse);

  } catch (error) {
    console.error('Activation error:', error);
    res.status(STATUS_CODES.INTERNAL_ERROR).json({
      error: ERROR_MESSAGES.SERVICE_UNAVAILABLE
    });
  }
});

/**
 * GET /api/v1/license/validate
 * ライセンス検証
 */
app.get('/api/v1/license/validate', validateLicense, (req, res) => {
  try {
    const planType = req.planType;
    const limits = getLimitsForPlan(planType);

    const isPremium = planType !== 'free';

    const response = {
      status: 'valid',
      premium: isPremium,
      plan_type: planType,
      limits: {
        max_requests_per_hour: limits.maxRequestsPerHour,
        max_requests_per_day: limits.maxRequestsPerDay,
        max_message_length: limits.maxMessageLength
      },
      features: limits.features,
      timestamp: Math.floor(Date.now() / 1000)
    };

    if (req.license) {
      response.user_id = req.license.user_id;
      response.subscription = {
        plan: req.license.plan_type,
        expires_at: req.license.end_date
      };

      // Update validation count
      dbValidateLicense(req.license.license_id);
    } else {
      response.upgrade_url = 'http://localhost:3000/api/v1/license/upgrade';
    }

    // ECDSA P-256 署名
    const signedResponse = signResponse(response);

    res.json(signedResponse);

  } catch (error) {
    console.error('Validation error:', error);
    res.status(STATUS_CODES.INTERNAL_ERROR).json({
      error: ERROR_MESSAGES.SERVICE_UNAVAILABLE
    });
  }
});

/**
 * GET /api/v1/license/status
 * ライセンス状態確認
 */
app.get('/api/v1/license/status', validateLicense, (req, res) => {
  if (!req.license) {
    return res.json({
      status: 'free_tier',
      message: 'Using free tier. Activate a license for premium features.'
    });
  }

  const response = {
    status: 'active',
    license_id: req.license.license_id,
    plan_type: req.license.plan_type,
    activated_at: req.license.activated_at,
    last_validated: req.license.last_validated,
    validation_count: req.license.validation_count,
    expires_at: req.license.end_date
  };

  // ECDSA P-256 署名
  const signedResponse = signResponse(response);

  res.json(signedResponse);
});

// ========================================
// Echo Service API (デモ用)
// ========================================

/**
 * POST /api/v1/service/echo
 * エコーサービス - 送信されたメッセージを返す
 */
app.post('/api/v1/service/echo',
  validateLicense,
  rateLimitMiddleware,
  (req, res) => {
    try {
      const { message } = req.body;

      if (!message) {
        return res.status(STATUS_CODES.BAD_REQUEST).json({
          error: 'Message is required'
        });
      }

      const planType = req.planType || 'free';
      const limits = getLimitsForPlan(planType);

      // メッセージ長制限チェック
      if (message.length > limits.maxMessageLength) {
        return res.status(STATUS_CODES.BAD_REQUEST).json({
          error: `Message too long. Maximum: ${limits.maxMessageLength} characters`,
          upgrade_url: 'http://localhost:3000/api/v1/license/upgrade'
        });
      }

      // プレミアム機能: メッセージ変換
      let processedMessage = message;

      if (limits.features.advancedEcho) {
        processedMessage = `[PREMIUM] ${message.toUpperCase()}`;
      }

      const response = {
        original: message,
        echo: processedMessage,
        length: message.length,
        plan: planType,
        timestamp: new Date().toISOString(),
        premium_features_used: limits.features.advancedEcho
      };

      res.json(response);

    } catch (error) {
      console.error('Echo service error:', error);
      res.status(STATUS_CODES.INTERNAL_ERROR).json({
        error: ERROR_MESSAGES.SERVICE_UNAVAILABLE
      });
    }
  }
);

// ========================================
// Health Check
// ========================================

app.get('/health', (req, res) => {
  res.json({
    status: 'healthy',
    timestamp: new Date().toISOString(),
    version: '1.0.0'
  });
});

// エラーハンドリング
app.use(errorHandler);

// サーバー起動
app.listen(PORT, () => {
  console.log('\n' + '='.repeat(60));
  console.log('🚀 License Server Started');
  console.log('='.repeat(60));
  console.log(`📍 Server: http://localhost:${PORT}`);
  console.log(`🔐 ECDSA: P-256 (prime256v1)`);
  console.log(`📊 Database: SQLite3`);
  console.log(`🌐 Environment: ${process.env.NODE_ENV || 'development'}`);
  console.log('='.repeat(60) + '\n');
  console.log('📚 API Endpoints:');
  console.log('  POST /api/v1/license/activate  - ライセンスアクティベーション');
  console.log('  GET  /api/v1/license/validate  - ライセンス検証');
  console.log('  GET  /api/v1/license/status    - ライセンス状態確認');
  console.log('  POST /api/v1/service/echo      - エコーサービス');
  console.log('  GET  /health                   - ヘルスチェック');
  console.log('='.repeat(60) + '\n');
});

// Graceful shutdown
process.on('SIGINT', () => {
  console.log('\n👋 Shutting down server...');
  process.exit(0);
});

module.exports = app;
