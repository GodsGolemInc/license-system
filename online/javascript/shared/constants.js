/**
 * 共通定義ファイル
 * サーバー・クライアント間で共有される定数とユーティリティ
 */

// ライセンスプラン種別
const PLAN_TYPES = {
  FREE: 'free',
  PREMIUM_MONTHLY: 'premium_monthly',
  PREMIUM_YEARLY: 'premium_yearly',
  ENTERPRISE: 'enterprise'
};

// サブスクリプション状態
const SUBSCRIPTION_STATUS = {
  ACTIVE: 'active',
  CANCELLED: 'cancelled',
  EXPIRED: 'expired',
  TRIAL: 'trial'
};

// 無料版の制限
const FREE_TIER_LIMITS = {
  maxRequestsPerHour: 10,
  maxRequestsPerDay: 50,
  maxMessageLength: 100,
  features: {
    echo: true,
    advancedEcho: false,
    bulkOperation: false,
    priority: false
  }
};

// プレミアム版の制限
const PREMIUM_TIER_LIMITS = {
  maxRequestsPerHour: 1000,
  maxRequestsPerDay: 10000,
  maxMessageLength: 10000,
  features: {
    echo: true,
    advancedEcho: true,
    bulkOperation: true,
    priority: true
  }
};

// エンタープライズ版の制限
const ENTERPRISE_TIER_LIMITS = {
  maxRequestsPerHour: null,  // unlimited
  maxRequestsPerDay: null,   // unlimited
  maxMessageLength: 1000000,
  features: {
    echo: true,
    advancedEcho: true,
    bulkOperation: true,
    priority: true,
    dedicatedSupport: true,
    customIntegration: true
  }
};

// HTTPステータスコード
const STATUS_CODES = {
  OK: 200,
  CREATED: 201,
  BAD_REQUEST: 400,
  UNAUTHORIZED: 401,
  FORBIDDEN: 403,
  NOT_FOUND: 404,
  TOO_MANY_REQUESTS: 429,
  INTERNAL_ERROR: 500
};

// エラーメッセージ
const ERROR_MESSAGES = {
  INVALID_CREDENTIALS: 'Invalid email or password',
  NO_ACTIVE_SUBSCRIPTION: 'No active subscription found',
  LICENSE_EXPIRED: 'License has expired',
  RATE_LIMIT_EXCEEDED: 'Rate limit exceeded',
  INVALID_TOKEN: 'Invalid or expired token',
  INSUFFICIENT_PERMISSIONS: 'Insufficient permissions for this operation',
  SERVICE_UNAVAILABLE: 'Service temporarily unavailable'
};

// APIエンドポイント
const API_ENDPOINTS = {
  VALIDATE: '/api/v1/license/validate',
  ACTIVATE: '/api/v1/license/activate',
  DEACTIVATE: '/api/v1/license/deactivate',
  RENEW: '/api/v1/license/renew',
  STATUS: '/api/v1/license/status',
  ECHO: '/api/v1/service/echo'
};

// cyrb53 ハッシュ関数（Video DownloadHelperと同じアルゴリズム）
function cyrb53Hash(str, seed = 0) {
  let h1 = 0xdeadbeef ^ seed;
  let h2 = 0x41c6ce57 ^ seed;

  for (let i = 0, ch; i < str.length; i++) {
    ch = str.charCodeAt(i);
    h1 = Math.imul(h1 ^ ch, 2654435761);
    h2 = Math.imul(h2 ^ ch, 1597334677);
  }

  h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507);
  h1 ^= Math.imul(h2 ^ (h2 >>> 13), 3266489909);
  h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507);
  h2 ^= Math.imul(h1 ^ (h1 >>> 13), 3266489909);

  return 4294967296 * (2097151 & h2) + (h1 >>> 0);
}

// プラン別の制限を取得
function getLimitsForPlan(planType) {
  switch (planType) {
    case PLAN_TYPES.FREE:
      return FREE_TIER_LIMITS;
    case PLAN_TYPES.PREMIUM_MONTHLY:
    case PLAN_TYPES.PREMIUM_YEARLY:
      return PREMIUM_TIER_LIMITS;
    case PLAN_TYPES.ENTERPRISE:
      return ENTERPRISE_TIER_LIMITS;
    default:
      return FREE_TIER_LIMITS;
  }
}

module.exports = {
  PLAN_TYPES,
  SUBSCRIPTION_STATUS,
  FREE_TIER_LIMITS,
  PREMIUM_TIER_LIMITS,
  ENTERPRISE_TIER_LIMITS,
  STATUS_CODES,
  ERROR_MESSAGES,
  API_ENDPOINTS,
  cyrb53Hash,
  getLimitsForPlan
};
