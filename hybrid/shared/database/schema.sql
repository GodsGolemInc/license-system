-- License System - Hybrid Implementation
-- Database Schema (SQLite)
-- Compatible with online implementation + microservices extensions

-- ============================================================
-- Users Table
-- ============================================================
CREATE TABLE IF NOT EXISTS users (
  user_id TEXT PRIMARY KEY,
  email TEXT UNIQUE NOT NULL,
  password_hash TEXT NOT NULL,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  last_login TEXT,
  is_active INTEGER DEFAULT 1,
  role TEXT DEFAULT 'user',  -- user, admin, superadmin

  -- Microservices extensions
  updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
  deleted_at TEXT,  -- Soft delete support
  metadata TEXT  -- JSON field for extensibility
);

CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
CREATE INDEX IF NOT EXISTS idx_users_role ON users(role);
CREATE INDEX IF NOT EXISTS idx_users_is_active ON users(is_active);

-- ============================================================
-- Subscriptions Table
-- ============================================================
CREATE TABLE IF NOT EXISTS subscriptions (
  subscription_id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  plan_type TEXT NOT NULL,  -- free, premium_monthly, enterprise_monthly
  status TEXT NOT NULL,  -- active, suspended, cancelled, expired
  start_date TEXT NOT NULL,
  end_date TEXT,

  -- Microservices extensions
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
  cancelled_at TEXT,
  renewal_date TEXT,
  auto_renew INTEGER DEFAULT 1,
  metadata TEXT,  -- JSON field for plan-specific settings

  FOREIGN KEY (user_id) REFERENCES users(user_id)
);

CREATE INDEX IF NOT EXISTS idx_subscriptions_user_id ON subscriptions(user_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_status ON subscriptions(status);
CREATE INDEX IF NOT EXISTS idx_subscriptions_plan_type ON subscriptions(plan_type);

-- ============================================================
-- Licenses Table
-- ============================================================
CREATE TABLE IF NOT EXISTS licenses (
  license_id TEXT PRIMARY KEY,
  subscription_id TEXT NOT NULL,
  client_id TEXT NOT NULL,
  activation_key TEXT UNIQUE NOT NULL,  -- JWT token
  activated_at TEXT DEFAULT CURRENT_TIMESTAMP,
  last_validated TEXT,
  validation_count INTEGER DEFAULT 0,
  is_active INTEGER DEFAULT 1,
  device_fingerprint TEXT,

  -- Microservices extensions
  expires_at TEXT,
  revoked_at TEXT,
  revoke_reason TEXT,
  ip_address TEXT,
  user_agent TEXT,
  metadata TEXT,  -- JSON field for device info

  FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id)
);

CREATE INDEX IF NOT EXISTS idx_licenses_subscription_id ON licenses(subscription_id);
CREATE INDEX IF NOT EXISTS idx_licenses_client_id ON licenses(client_id);
CREATE INDEX IF NOT EXISTS idx_licenses_activation_key ON licenses(activation_key);
CREATE INDEX IF NOT EXISTS idx_licenses_is_active ON licenses(is_active);

-- ============================================================
-- Rate Limits Table (API Gateway)
-- ============================================================
CREATE TABLE IF NOT EXISTS rate_limits (
  user_id TEXT NOT NULL,
  endpoint TEXT NOT NULL,
  request_count INTEGER DEFAULT 0,
  window_start TEXT NOT NULL,
  window_end TEXT NOT NULL,

  -- Microservices extensions
  ip_address TEXT,
  reset_at TEXT,

  PRIMARY KEY (user_id, endpoint, window_start)
);

CREATE INDEX IF NOT EXISTS idx_rate_limits_window ON rate_limits(window_start, window_end);
CREATE INDEX IF NOT EXISTS idx_rate_limits_ip ON rate_limits(ip_address);

-- ============================================================
-- Login Attempts Table (Auth Service)
-- ============================================================
CREATE TABLE IF NOT EXISTS login_attempts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  email TEXT NOT NULL,
  ip_address TEXT NOT NULL,
  attempt_time TEXT NOT NULL,
  success INTEGER DEFAULT 0,  -- 0 = failed, 1 = success

  -- Microservices extensions
  user_agent TEXT,
  failure_reason TEXT,
  geo_location TEXT,  -- Country/city for analytics
  metadata TEXT  -- JSON field for additional context
);

CREATE INDEX IF NOT EXISTS idx_login_attempts_email_time ON login_attempts(email, attempt_time DESC);
CREATE INDEX IF NOT EXISTS idx_login_attempts_ip_time ON login_attempts(ip_address, attempt_time DESC);
CREATE INDEX IF NOT EXISTS idx_login_attempts_success ON login_attempts(success);

-- ============================================================
-- Audit Logs Table (Admin Service)
-- ============================================================
CREATE TABLE IF NOT EXISTS audit_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT,
  action TEXT NOT NULL,  -- login, logout, activate_license, validate_license, etc.
  resource_type TEXT,  -- user, license, subscription
  resource_id TEXT,
  timestamp TEXT DEFAULT CURRENT_TIMESTAMP,
  ip_address TEXT,
  user_agent TEXT,
  service_name TEXT,  -- api-gateway, auth-service, admin-service
  status TEXT,  -- success, failure
  details TEXT,  -- JSON field for action-specific details
  metadata TEXT  -- JSON field for extensibility
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_user_id ON audit_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_action ON audit_logs(action);
CREATE INDEX IF NOT EXISTS idx_audit_logs_timestamp ON audit_logs(timestamp DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_service ON audit_logs(service_name);

-- ============================================================
-- Service Health Table (Monitoring)
-- ============================================================
CREATE TABLE IF NOT EXISTS service_health (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  service_name TEXT NOT NULL,  -- api-gateway, auth-service, admin-service
  status TEXT NOT NULL,  -- healthy, degraded, unhealthy
  timestamp TEXT DEFAULT CURRENT_TIMESTAMP,
  response_time_ms INTEGER,
  memory_usage_mb INTEGER,
  cpu_usage_percent REAL,
  error_count INTEGER DEFAULT 0,
  metadata TEXT  -- JSON field for service-specific metrics
);

CREATE INDEX IF NOT EXISTS idx_service_health_service ON service_health(service_name);
CREATE INDEX IF NOT EXISTS idx_service_health_timestamp ON service_health(timestamp DESC);

-- ============================================================
-- API Keys Table (Inter-service authentication)
-- ============================================================
CREATE TABLE IF NOT EXISTS api_keys (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  key_id TEXT UNIQUE NOT NULL,
  key_hash TEXT NOT NULL,  -- bcrypt hash of the API key
  service_name TEXT NOT NULL,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  expires_at TEXT,
  is_active INTEGER DEFAULT 1,
  permissions TEXT,  -- JSON array of allowed endpoints
  metadata TEXT
);

CREATE INDEX IF NOT EXISTS idx_api_keys_key_id ON api_keys(key_id);
CREATE INDEX IF NOT EXISTS idx_api_keys_service ON api_keys(service_name);
CREATE INDEX IF NOT EXISTS idx_api_keys_is_active ON api_keys(is_active);

-- ============================================================
-- Sessions Table (Admin dashboard)
-- ============================================================
CREATE TABLE IF NOT EXISTS sessions (
  session_id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  expires_at TEXT NOT NULL,
  ip_address TEXT,
  user_agent TEXT,
  is_active INTEGER DEFAULT 1,
  last_activity TEXT DEFAULT CURRENT_TIMESTAMP,
  metadata TEXT,

  FOREIGN KEY (user_id) REFERENCES users(user_id)
);

CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_sessions_expires_at ON sessions(expires_at);
CREATE INDEX IF NOT EXISTS idx_sessions_is_active ON sessions(is_active);

-- ============================================================
-- Plan Features Table (Feature flags)
-- ============================================================
CREATE TABLE IF NOT EXISTS plan_features (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  plan_type TEXT NOT NULL,
  feature_key TEXT NOT NULL,
  feature_value TEXT,  -- Can be boolean, number, or JSON
  description TEXT,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT DEFAULT CURRENT_TIMESTAMP,

  UNIQUE(plan_type, feature_key)
);

CREATE INDEX IF NOT EXISTS idx_plan_features_plan_type ON plan_features(plan_type);

-- ============================================================
-- Default Plan Features
-- ============================================================

-- Free Plan Features
INSERT OR IGNORE INTO plan_features (plan_type, feature_key, feature_value, description) VALUES
('free', 'max_requests_per_hour', '10', 'Maximum API requests per hour'),
('free', 'max_message_length', '100', 'Maximum message length in characters'),
('free', 'advanced_echo', 'false', 'Advanced echo features'),
('free', 'bulk_operations', 'false', 'Bulk operation support'),
('free', 'priority_support', 'false', 'Priority customer support'),
('free', 'custom_integrations', 'false', 'Custom integration support'),
('free', 'analytics', 'false', 'Advanced analytics');

-- Premium Monthly Plan Features
INSERT OR IGNORE INTO plan_features (plan_type, feature_key, feature_value, description) VALUES
('premium_monthly', 'max_requests_per_hour', '1000', 'Maximum API requests per hour'),
('premium_monthly', 'max_message_length', '10000', 'Maximum message length in characters'),
('premium_monthly', 'advanced_echo', 'true', 'Advanced echo features'),
('premium_monthly', 'bulk_operations', 'true', 'Bulk operation support'),
('premium_monthly', 'priority_support', 'true', 'Priority customer support'),
('premium_monthly', 'custom_integrations', 'false', 'Custom integration support'),
('premium_monthly', 'analytics', 'true', 'Advanced analytics');

-- Enterprise Monthly Plan Features
INSERT OR IGNORE INTO plan_features (plan_type, feature_key, feature_value, description) VALUES
('enterprise_monthly', 'max_requests_per_hour', '10000', 'Maximum API requests per hour'),
('enterprise_monthly', 'max_message_length', '1000000', 'Maximum message length in characters'),
('enterprise_monthly', 'advanced_echo', 'true', 'Advanced echo features'),
('enterprise_monthly', 'bulk_operations', 'true', 'Bulk operation support'),
('enterprise_monthly', 'priority_support', 'true', 'Priority customer support'),
('enterprise_monthly', 'custom_integrations', 'true', 'Custom integration support'),
('enterprise_monthly', 'analytics', 'true', 'Advanced analytics'),
('enterprise_monthly', 'dedicated_support', 'true', 'Dedicated account manager');

-- ============================================================
-- Views for Common Queries
-- ============================================================

-- Active Licenses View
CREATE VIEW IF NOT EXISTS active_licenses AS
SELECT
  l.license_id,
  l.subscription_id,
  l.client_id,
  l.activated_at,
  l.last_validated,
  l.validation_count,
  s.plan_type,
  s.status AS subscription_status,
  u.email,
  u.user_id
FROM licenses l
JOIN subscriptions s ON l.subscription_id = s.subscription_id
JOIN users u ON s.user_id = u.user_id
WHERE l.is_active = 1 AND s.status = 'active';

-- User Statistics View
CREATE VIEW IF NOT EXISTS user_statistics AS
SELECT
  u.user_id,
  u.email,
  u.created_at,
  u.last_login,
  s.plan_type,
  COUNT(DISTINCT l.license_id) AS license_count,
  SUM(l.validation_count) AS total_validations
FROM users u
LEFT JOIN subscriptions s ON u.user_id = s.user_id
LEFT JOIN licenses l ON s.subscription_id = l.subscription_id
WHERE u.is_active = 1
GROUP BY u.user_id;

-- ============================================================
-- Triggers for Updated Timestamps
-- ============================================================

-- Update users.updated_at
CREATE TRIGGER IF NOT EXISTS update_users_timestamp
AFTER UPDATE ON users
FOR EACH ROW
BEGIN
  UPDATE users SET updated_at = CURRENT_TIMESTAMP WHERE user_id = NEW.user_id;
END;

-- Update subscriptions.updated_at
CREATE TRIGGER IF NOT EXISTS update_subscriptions_timestamp
AFTER UPDATE ON subscriptions
FOR EACH ROW
BEGIN
  UPDATE subscriptions SET updated_at = CURRENT_TIMESTAMP WHERE subscription_id = NEW.subscription_id;
END;

-- ============================================================
-- Schema Version
-- ============================================================
CREATE TABLE IF NOT EXISTS schema_version (
  version INTEGER PRIMARY KEY,
  applied_at TEXT DEFAULT CURRENT_TIMESTAMP,
  description TEXT
);

INSERT OR IGNORE INTO schema_version (version, description) VALUES
(1, 'Initial schema for hybrid microservices implementation');

-- ============================================================
-- Notes
-- ============================================================
-- 1. This schema is 100% compatible with the online implementation
-- 2. Extensions are additive (new columns with DEFAULT values)
-- 3. All new tables are specific to microservices architecture
-- 4. Indexes are optimized for common query patterns
-- 5. Use metadata JSON fields for future extensibility
-- 6. Triggers ensure timestamp consistency
-- 7. Views provide convenient access to common queries
