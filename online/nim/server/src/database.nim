## Database Module for License System
## SQLite database operations
## Compile with -d:debug to enable debug logging

import std/[strutils, times, options]
import db_connector/db_sqlite
import ../../shared/types
import crypto
import debug

type
  Database* = ref object
    db*: DbConn

proc newDatabase*(dbPath: string): Database =
  ## Create new database connection
  debugLog("🔍 [DEBUG] newDatabase() called with path: " & dbPath)
  result = Database()
  debugLog("🔍 [DEBUG] Opening database connection...")
  result.db = open(dbPath, "", "", "")
  debugLog("✅ [DEBUG] Database connection opened successfully")


proc initTables*(self: Database) =
  ## Initialize database tables
  debugLog("🔍 [DEBUG] initTables() called")

  # ✅ NEW: Organizations table for multi-tenancy
  debugLog("🔍 [DEBUG] Creating organizations table...")
  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS organizations (
      org_id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      slug TEXT UNIQUE NOT NULL,
      plan_type TEXT DEFAULT 'free',
      max_users INTEGER DEFAULT 5,
      max_licenses INTEGER DEFAULT 10,
      is_active INTEGER DEFAULT 1,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP,
      updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
      settings TEXT DEFAULT '{}'
    )
  """)

  debugLog("🔍 [DEBUG] Creating users table...")
  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS users (
      user_id TEXT PRIMARY KEY,
      email TEXT UNIQUE NOT NULL,
      password_hash TEXT NOT NULL,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP,
      last_login TEXT,
      is_active INTEGER DEFAULT 1,
      role TEXT DEFAULT 'user',
      org_id TEXT,
      FOREIGN KEY (org_id) REFERENCES organizations(org_id)
    )
  """)

  # Add org_id column if not exists (migration for existing DBs)
  try:
    self.db.exec(sql"ALTER TABLE users ADD COLUMN org_id TEXT")
  except:
    discard

  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS subscriptions (
      subscription_id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      plan_type TEXT NOT NULL,
      status TEXT NOT NULL,
      start_date TEXT NOT NULL,
      end_date TEXT,
      org_id TEXT,
      FOREIGN KEY (user_id) REFERENCES users(user_id),
      FOREIGN KEY (org_id) REFERENCES organizations(org_id)
    )
  """)

  # Add org_id column if not exists (migration)
  try:
    self.db.exec(sql"ALTER TABLE subscriptions ADD COLUMN org_id TEXT")
  except:
    discard

  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS licenses (
      license_id TEXT PRIMARY KEY,
      subscription_id TEXT NOT NULL,
      client_id TEXT NOT NULL,
      activation_key TEXT UNIQUE NOT NULL,
      activated_at TEXT DEFAULT CURRENT_TIMESTAMP,
      last_validated TEXT,
      validation_count INTEGER DEFAULT 0,
      is_active INTEGER DEFAULT 1,
      device_fingerprint TEXT,
      FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id)
    )
  """)

  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS rate_limits (
      user_id TEXT NOT NULL,
      endpoint TEXT NOT NULL,
      request_count INTEGER DEFAULT 0,
      window_start TEXT NOT NULL,
      PRIMARY KEY (user_id, endpoint)
    )
  """)

  # ✅ SECURITY: Login attempts tracking table
  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS login_attempts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      email TEXT NOT NULL,
      ip_address TEXT NOT NULL,
      attempt_time TEXT NOT NULL,
      success INTEGER DEFAULT 0
    )
  """)

  # Create index for fast lookup
  self.db.exec(sql"""
    CREATE INDEX IF NOT EXISTS idx_login_attempts_email_time
    ON login_attempts(email, attempt_time DESC)
  """)

  self.db.exec(sql"""
    CREATE INDEX IF NOT EXISTS idx_login_attempts_ip_time
    ON login_attempts(ip_address, attempt_time DESC)
  """)

  # ✅ NEW: Usage metrics table for analytics
  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS usage_metrics (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      endpoint TEXT NOT NULL,
      request_count INTEGER DEFAULT 1,
      data_transferred INTEGER DEFAULT 0,
      response_time_ms REAL,
      timestamp TEXT DEFAULT CURRENT_TIMESTAMP
    )
  """)

  self.db.exec(sql"""
    CREATE INDEX IF NOT EXISTS idx_usage_metrics_user_time
    ON usage_metrics(user_id, timestamp DESC)
  """)

  # ✅ NEW: License transfer requests table
  self.db.exec(sql"""
    CREATE TABLE IF NOT EXISTS transfer_requests (
      transfer_id TEXT PRIMARY KEY,
      transfer_token TEXT UNIQUE NOT NULL,
      from_user_id TEXT NOT NULL,
      to_email TEXT NOT NULL,
      to_user_id TEXT,
      license_id TEXT NOT NULL,
      reason TEXT,
      status TEXT DEFAULT 'pending',
      expires_at TEXT NOT NULL,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP,
      completed_at TEXT,
      FOREIGN KEY (license_id) REFERENCES licenses(license_id)
    )
  """)

  self.db.exec(sql"""
    CREATE INDEX IF NOT EXISTS idx_transfer_requests_token
    ON transfer_requests(transfer_token)
  """)

  # ✅ NEW: Add 2FA columns to users table (if not exist)
  try:
    self.db.exec(sql"ALTER TABLE users ADD COLUMN totp_secret TEXT")
  except:
    discard  # Column already exists

  try:
    self.db.exec(sql"ALTER TABLE users ADD COLUMN totp_secret_temp TEXT")
  except:
    discard

  try:
    self.db.exec(sql"ALTER TABLE users ADD COLUMN two_factor_enabled INTEGER DEFAULT 0")
  except:
    discard

  debugLog("✅ [DEBUG] All tables created successfully (including new features)")


proc createUser*(self: Database, userId, email, passwordHash: string): bool =
  ## Create new user
  try:
    self.db.exec(sql"""
      INSERT INTO users (user_id, email, password_hash)
      VALUES (?, ?, ?)
    """, userId, email, passwordHash)
    result = true
  except:
    result = false

proc getUserByEmail*(self: Database, email: string): Option[Row] =
  ## Get user by email

  # Safety check for nil
  if self.isNil or self.db.isNil:
    return none(Row)

  try:
    let row = self.db.getRow(sql"""
      SELECT user_id, email, password_hash, is_active
      FROM users
      WHERE email = ?
    """, email)

    if row[0] != "":
      result = some(row)
    else:
      result = none(Row)
  except:
    return none(Row)

proc createSubscription*(self: Database, subscriptionId, userId: string,
                        planType: PlanType, endDate: DateTime): bool =
  ## Create new subscription
  try:
    self.db.exec(sql"""
      INSERT INTO subscriptions (subscription_id, user_id, plan_type, status, start_date, end_date)
      VALUES (?, ?, ?, 'active', datetime('now'), ?)
    """, subscriptionId, userId, $planType, endDate.format("yyyy-MM-dd HH:mm:ss"))
    result = true
  except:
    result = false

proc getActiveSubscription*(self: Database, userId: string): Option[Row] =
  ## Get active subscription for user
  let row = self.db.getRow(sql"""
    SELECT subscription_id, plan_type, end_date, status
    FROM subscriptions
    WHERE user_id = ? AND status = 'active'
    ORDER BY end_date DESC
    LIMIT 1
  """, userId)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc createLicense*(self: Database, licenseId, subscriptionId, clientId,
                   activationKey, deviceFingerprint: string): bool =
  ## Create new license
  try:
    self.db.exec(sql"""
      INSERT INTO licenses (license_id, subscription_id, client_id, activation_key, device_fingerprint)
      VALUES (?, ?, ?, ?, ?)
    """, licenseId, subscriptionId, clientId, activationKey, deviceFingerprint)
    result = true
  except:
    result = false

proc getLicenseByKey*(self: Database, activationKey: string): Option[Row] =
  ## Get license by activation key
  let row = self.db.getRow(sql"""
    SELECT l.license_id, l.subscription_id, l.is_active, l.validation_count,
           s.user_id, s.plan_type, s.status, s.end_date
    FROM licenses l
    JOIN subscriptions s ON l.subscription_id = s.subscription_id
    WHERE l.activation_key = ?
  """, activationKey)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc updateValidationCount*(self: Database, licenseId: string) =
  ## Increment validation count
  self.db.exec(sql"""
    UPDATE licenses
    SET validation_count = validation_count + 1,
        last_validated = datetime('now')
    WHERE license_id = ?
  """, licenseId)

proc checkRateLimit*(self: Database, userId, endpoint: string, limit: int): bool =
  ## Check if user is within rate limit
  ## Returns true if allowed, false if limit exceeded

  let now = now()
  let windowStart = now - initDuration(hours = 1)

  # Get current count
  let row = self.db.getRow(sql"""
    SELECT request_count, window_start
    FROM rate_limits
    WHERE user_id = ? AND endpoint = ?
  """, userId, endpoint)

  let nowFormatted = now.format("yyyy-MM-dd HH:mm:ss")

  if row[0] == "":
    # First request, create entry
    self.db.exec(sql"""
      INSERT INTO rate_limits (user_id, endpoint, request_count, window_start)
      VALUES (?, ?, 1, ?)
    """, userId, endpoint, nowFormatted)
    return true

  let count = parseInt(row[0])
  let storedWindowStart = parse(row[1], "yyyy-MM-dd HH:mm:ss", utc())

  # Check if window has expired
  if storedWindowStart < windowStart:
    # Reset window
    self.db.exec(sql"""
      UPDATE rate_limits
      SET request_count = 1, window_start = ?
      WHERE user_id = ? AND endpoint = ?
    """, nowFormatted, userId, endpoint)
    return true

  # Check limit
  if count >= limit:
    return false

  # Increment count
  self.db.exec(sql"""
    UPDATE rate_limits
    SET request_count = request_count + 1
    WHERE user_id = ? AND endpoint = ?
  """, userId, endpoint)

  return true

proc checkLoginAttempts*(self: Database, email, ipAddress: string): bool =
  ## Check if login attempts exceeded rate limit
  ## Returns true if allowed, false if rate limit exceeded
  ## ✅ SECURITY: Rate limit: 5 attempts per 15 minutes per email OR IP

  # Safety check for nil
  if self.isNil or self.db.isNil:
    return true  # Fail open if database is not available

  try:
    let nowTime = now()
    let windowStart = nowTime - initDuration(minutes = 15)
    let windowStartStr = windowStart.format("yyyy-MM-dd HH:mm:ss")

    # Check email-based attempts
    let emailRow = self.db.getRow(sql"""
      SELECT COUNT(*) FROM login_attempts
      WHERE email = ? AND attempt_time > ? AND success = 0
    """, email, windowStartStr)

    if emailRow[0] == "":
      return true  # No data, allow

    let emailAttempts = parseInt(emailRow[0])
    if emailAttempts >= 5:
      return false  # Rate limit exceeded for email

    # Check IP-based attempts
    let ipRow = self.db.getRow(sql"""
      SELECT COUNT(*) FROM login_attempts
      WHERE ip_address = ? AND attempt_time > ? AND success = 0
    """, ipAddress, windowStartStr)

    if ipRow[0] == "":
      return true  # No data, allow

    let ipAttempts = parseInt(ipRow[0])
    if ipAttempts >= 5:
      return false  # Rate limit exceeded for IP

    return true  # Allowed
  except:
    # On error, allow the login attempt (fail open for availability)
    return true

proc recordLoginAttempt*(self: Database, email, ipAddress: string, success: bool) =
  ## Record a login attempt (successful or failed)
  ## ✅ SECURITY: Used for brute-force protection

  # Safety check for nil
  if self.isNil or self.db.isNil:
    return  # Silently skip if database is not available

  try:
    let successInt = if success: 1 else: 0
    let nowStr = now().format("yyyy-MM-dd HH:mm:ss")

    self.db.exec(sql"""
      INSERT INTO login_attempts (email, ip_address, attempt_time, success)
      VALUES (?, ?, ?, ?)
    """, email, ipAddress, nowStr, successInt)
  except:
    # Silently fail - don't block login on logging errors
    discard

proc cleanOldLoginAttempts*(self: Database) =
  ## Clean login attempts older than 24 hours
  ## Call this periodically to prevent database growth

  self.db.exec(sql"""
    DELETE FROM login_attempts
    WHERE attempt_time < datetime('now', '-24 hours')
  """)

proc close*(self: Database) =
  ## Close database connection
  self.db.close()

proc insertDemoData*(self: Database) =
  ## Insert demo users for testing
  debugLog("🔍 [DEBUG] insertDemoData() called")
  debugLog("🔍 [DEBUG] Creating demo user accounts...")

  let freeUser = (
    id: "free-user-001",
    email: "free@example.com",
    password: hashPassword("password123")
  )

  let premiumUser = (
    id: "premium-user-001",
    email: "premium@example.com",
    password: hashPassword("password123")
  )

  let enterpriseUser = (
    id: "enterprise-user-001",
    email: "enterprise@example.com",
    password: hashPassword("password123")
  )

  let adminUser = (
    id: "admin-user-001",
    email: "admin@example.com",
    password: hashPassword("admin123")
  )

  let superadminUser = (
    id: "superadmin-user-001",
    email: "superadmin@example.com",
    password: hashPassword("superadmin123")
  )

  debugLog("🔍 [DEBUG] Creating free user...")
  discard self.createUser(freeUser.id, freeUser.email, freeUser.password)
  debugLog("🔍 [DEBUG] Creating premium user...")
  discard self.createUser(premiumUser.id, premiumUser.email, premiumUser.password)
  debugLog("🔍 [DEBUG] Creating enterprise user...")
  discard self.createUser(enterpriseUser.id, enterpriseUser.email, enterpriseUser.password)
  debugLog("🔍 [DEBUG] Creating admin user...")
  discard self.createUser(adminUser.id, adminUser.email, adminUser.password)
  self.db.exec(sql"UPDATE users SET role = 'admin' WHERE user_id = ?", adminUser.id)
  debugLog("🔍 [DEBUG] Creating superadmin user...")
  discard self.createUser(superadminUser.id, superadminUser.email, superadminUser.password)
  self.db.exec(sql"UPDATE users SET role = 'superadmin' WHERE user_id = ?", superadminUser.id)

  # Create subscriptions
  let endDate = now() + initDuration(days = 365)

  debugLog("🔍 [DEBUG] Creating subscriptions...")
  discard self.createSubscription("sub-free-001", freeUser.id, ptFree, endDate)
  discard self.createSubscription("sub-premium-001", premiumUser.id, ptPremium, endDate)
  discard self.createSubscription("sub-enterprise-001", enterpriseUser.id, ptEnterprise, endDate)

  debugLog("✅ [DEBUG] Demo data inserted successfully")


# ===== NEW FEATURE: Usage Analytics =====

proc recordUsageMetric*(self: Database, userId, endpoint: string,
                        dataTransferred: int = 0, responseTimeMs: float = 0.0) =
  ## Record API usage metric
  try:
    self.db.exec(sql"""
      INSERT INTO usage_metrics (user_id, endpoint, data_transferred, response_time_ms)
      VALUES (?, ?, ?, ?)
    """, userId, endpoint, dataTransferred, responseTimeMs)
  except:
    discard  # Don't fail on analytics errors

proc getUsageReport*(self: Database, userId: string,
                     startDate, endDate: string): seq[Row] =
  ## Get usage report for user
  result = self.db.getAllRows(sql"""
    SELECT
      endpoint,
      COUNT(*) AS total_requests,
      SUM(data_transferred) AS total_data,
      AVG(response_time_ms) AS avg_response_time,
      DATE(timestamp) AS day
    FROM usage_metrics
    WHERE user_id = ?
      AND timestamp BETWEEN ? AND ?
    GROUP BY endpoint, DATE(timestamp)
    ORDER BY day DESC
  """, userId, startDate, endDate)

proc getSystemStats*(self: Database): tuple[
    totalUsers: int, activeSubscriptions: int, activeLicenses: int,
    totalRequests: int, avgResponseTime: float] =
  ## Get system-wide statistics for admin dashboard

  let userCount = self.db.getValue(sql"SELECT COUNT(*) FROM users")
  let subCount = self.db.getValue(sql"""
    SELECT COUNT(*) FROM subscriptions WHERE status = 'active'
  """)
  let licenseCount = self.db.getValue(sql"""
    SELECT COUNT(*) FROM licenses WHERE is_active = 1
  """)
  let requestCount = self.db.getValue(sql"""
    SELECT COUNT(*) FROM usage_metrics
    WHERE timestamp > datetime('now', '-24 hours')
  """)
  let avgResponse = self.db.getValue(sql"""
    SELECT AVG(response_time_ms) FROM usage_metrics
    WHERE timestamp > datetime('now', '-24 hours')
  """)

  result.totalUsers = if userCount != "": parseInt(userCount) else: 0
  result.activeSubscriptions = if subCount != "": parseInt(subCount) else: 0
  result.activeLicenses = if licenseCount != "": parseInt(licenseCount) else: 0
  result.totalRequests = if requestCount != "": parseInt(requestCount) else: 0
  result.avgResponseTime = if avgResponse != "": parseFloat(avgResponse) else: 0.0

proc getRecentActivations*(self: Database, limit: int = 100): seq[Row] =
  ## Get recent license activations for admin dashboard
  result = self.db.getAllRows(sql"""
    SELECT
      l.license_id,
      u.email,
      l.client_id,
      l.activated_at,
      s.plan_type
    FROM licenses l
    JOIN subscriptions s ON l.subscription_id = s.subscription_id
    JOIN users u ON s.user_id = u.user_id
    ORDER BY l.activated_at DESC
    LIMIT ?
  """, limit)


# ===== NEW FEATURE: License Transfer =====

proc createTransferRequest*(self: Database, transferId, transferToken,
                            fromUserId, toEmail, licenseId, reason: string,
                            expiresAt: string): bool =
  ## Create a license transfer request
  try:
    self.db.exec(sql"""
      INSERT INTO transfer_requests
        (transfer_id, transfer_token, from_user_id, to_email, license_id, reason, expires_at)
      VALUES (?, ?, ?, ?, ?, ?, ?)
    """, transferId, transferToken, fromUserId, toEmail, licenseId, reason, expiresAt)
    result = true
  except:
    result = false

proc getTransferRequest*(self: Database, transferToken: string): Option[Row] =
  ## Get transfer request by token
  let row = self.db.getRow(sql"""
    SELECT transfer_id, from_user_id, to_email, to_user_id, license_id,
           reason, status, expires_at, created_at
    FROM transfer_requests
    WHERE transfer_token = ? AND status = 'pending'
  """, transferToken)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc completeTransferRequest*(self: Database, transferToken, toUserId: string): bool =
  ## Complete a transfer request
  try:
    # Update transfer request status
    self.db.exec(sql"""
      UPDATE transfer_requests
      SET status = 'completed', to_user_id = ?, completed_at = datetime('now')
      WHERE transfer_token = ?
    """, toUserId, transferToken)
    result = true
  except:
    result = false

proc getLicenseById*(self: Database, licenseId: string): Option[Row] =
  ## Get license by ID
  let row = self.db.getRow(sql"""
    SELECT l.license_id, l.subscription_id, s.user_id, l.is_active
    FROM licenses l
    JOIN subscriptions s ON l.subscription_id = s.subscription_id
    WHERE l.license_id = ?
  """, licenseId)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc transferLicenseOwnership*(self: Database, licenseId, newSubscriptionId: string): bool =
  ## Transfer license to new subscription
  try:
    self.db.exec(sql"""
      UPDATE licenses
      SET subscription_id = ?
      WHERE license_id = ?
    """, newSubscriptionId, licenseId)
    result = true
  except:
    result = false


# ===== NEW FEATURE: Two-Factor Authentication =====

proc setTotpSecretTemp*(self: Database, userId, secret: string): bool =
  ## Set temporary TOTP secret (before verification)
  try:
    self.db.exec(sql"""
      UPDATE users
      SET totp_secret_temp = ?
      WHERE user_id = ?
    """, secret, userId)
    result = true
  except:
    result = false

proc getTotpSecretTemp*(self: Database, userId: string): string =
  ## Get temporary TOTP secret
  result = self.db.getValue(sql"""
    SELECT totp_secret_temp FROM users WHERE user_id = ?
  """, userId)

proc enableTwoFactor*(self: Database, userId, secret: string): bool =
  ## Enable 2FA for user
  try:
    self.db.exec(sql"""
      UPDATE users
      SET totp_secret = ?,
          totp_secret_temp = NULL,
          two_factor_enabled = 1
      WHERE user_id = ?
    """, secret, userId)
    result = true
  except:
    result = false

proc disableTwoFactor*(self: Database, userId: string): bool =
  ## Disable 2FA for user
  try:
    self.db.exec(sql"""
      UPDATE users
      SET totp_secret = NULL,
          totp_secret_temp = NULL,
          two_factor_enabled = 0
      WHERE user_id = ?
    """, userId)
    result = true
  except:
    result = false

proc getTotpSecret*(self: Database, userId: string): string =
  ## Get TOTP secret for user
  result = self.db.getValue(sql"""
    SELECT totp_secret FROM users WHERE user_id = ?
  """, userId)

proc isTwoFactorEnabled*(self: Database, userId: string): bool =
  ## Check if 2FA is enabled for user
  let enabled = self.db.getValue(sql"""
    SELECT two_factor_enabled FROM users WHERE user_id = ?
  """, userId)
  result = enabled == "1"

proc getUserById*(self: Database, userId: string): Option[Row] =
  ## Get user by ID
  let row = self.db.getRow(sql"""
    SELECT user_id, email, password_hash, is_active, role, two_factor_enabled, org_id
    FROM users
    WHERE user_id = ?
  """, userId)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)


# ===== NEW FEATURE: Multi-Tenancy & Organization Management =====

proc createOrganization*(self: Database, orgId, name, slug: string,
                         planType: string = "free",
                         maxUsers: int = 5, maxLicenses: int = 10): bool =
  ## Create a new organization
  try:
    self.db.exec(sql"""
      INSERT INTO organizations (org_id, name, slug, plan_type, max_users, max_licenses)
      VALUES (?, ?, ?, ?, ?, ?)
    """, orgId, name, slug, planType, maxUsers, maxLicenses)
    result = true
  except:
    result = false

proc getOrganizationById*(self: Database, orgId: string): Option[Row] =
  ## Get organization by ID
  let row = self.db.getRow(sql"""
    SELECT org_id, name, slug, plan_type, max_users, max_licenses,
           is_active, created_at, settings
    FROM organizations
    WHERE org_id = ?
  """, orgId)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc getOrganizationBySlug*(self: Database, slug: string): Option[Row] =
  ## Get organization by slug
  let row = self.db.getRow(sql"""
    SELECT org_id, name, slug, plan_type, max_users, max_licenses,
           is_active, created_at, settings
    FROM organizations
    WHERE slug = ?
  """, slug)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc updateOrganization*(self: Database, orgId, name: string,
                         planType: string, maxUsers, maxLicenses: int): bool =
  ## Update organization settings
  try:
    self.db.exec(sql"""
      UPDATE organizations
      SET name = ?, plan_type = ?, max_users = ?, max_licenses = ?,
          updated_at = datetime('now')
      WHERE org_id = ?
    """, name, planType, maxUsers, maxLicenses, orgId)
    result = true
  except:
    result = false

proc deactivateOrganization*(self: Database, orgId: string): bool =
  ## Deactivate an organization (soft delete)
  try:
    self.db.exec(sql"""
      UPDATE organizations SET is_active = 0, updated_at = datetime('now')
      WHERE org_id = ?
    """, orgId)
    result = true
  except:
    result = false

proc getAllOrganizations*(self: Database, limit: int = 100): seq[Row] =
  ## Get all organizations (admin only)
  result = self.db.getAllRows(sql"""
    SELECT org_id, name, slug, plan_type, max_users, max_licenses,
           is_active, created_at
    FROM organizations
    ORDER BY created_at DESC
    LIMIT ?
  """, limit)

proc getOrganizationUserCount*(self: Database, orgId: string): int =
  ## Get number of users in organization
  let count = self.db.getValue(sql"""
    SELECT COUNT(*) FROM users WHERE org_id = ?
  """, orgId)
  result = if count != "": parseInt(count) else: 0

proc getOrganizationLicenseCount*(self: Database, orgId: string): int =
  ## Get number of active licenses in organization
  let count = self.db.getValue(sql"""
    SELECT COUNT(*) FROM licenses l
    JOIN subscriptions s ON l.subscription_id = s.subscription_id
    WHERE s.org_id = ? AND l.is_active = 1
  """, orgId)
  result = if count != "": parseInt(count) else: 0


# ===== NEW FEATURE: Admin User Management =====

proc createUserWithRole*(self: Database, userId, email, passwordHash: string,
                          role: string = "user", orgId: string = ""): bool =
  ## Create user with specific role and organization
  try:
    if orgId == "":
      self.db.exec(sql"""
        INSERT INTO users (user_id, email, password_hash, role)
        VALUES (?, ?, ?, ?)
      """, userId, email, passwordHash, role)
    else:
      self.db.exec(sql"""
        INSERT INTO users (user_id, email, password_hash, role, org_id)
        VALUES (?, ?, ?, ?, ?)
      """, userId, email, passwordHash, role, orgId)
    result = true
  except:
    result = false

proc updateUserRole*(self: Database, userId, role: string): bool =
  ## Update user role (admin only)
  try:
    self.db.exec(sql"""
      UPDATE users SET role = ? WHERE user_id = ?
    """, role, userId)
    result = true
  except:
    result = false

proc updateUserOrganization*(self: Database, userId, orgId: string): bool =
  ## Move user to different organization
  try:
    self.db.exec(sql"""
      UPDATE users SET org_id = ? WHERE user_id = ?
    """, orgId, userId)
    result = true
  except:
    result = false

proc deactivateUser*(self: Database, userId: string): bool =
  ## Deactivate user (soft delete)
  try:
    self.db.exec(sql"""
      UPDATE users SET is_active = 0 WHERE user_id = ?
    """, userId)
    result = true
  except:
    result = false

proc activateUser*(self: Database, userId: string): bool =
  ## Reactivate user
  try:
    self.db.exec(sql"""
      UPDATE users SET is_active = 1 WHERE user_id = ?
    """, userId)
    result = true
  except:
    result = false

proc getUsersByOrganization*(self: Database, orgId: string, limit: int = 100): seq[Row] =
  ## Get all users in an organization
  result = self.db.getAllRows(sql"""
    SELECT user_id, email, role, is_active, created_at, last_login
    FROM users
    WHERE org_id = ?
    ORDER BY created_at DESC
    LIMIT ?
  """, orgId, limit)

proc getAllUsers*(self: Database, limit: int = 100): seq[Row] =
  ## Get all users (superadmin only)
  result = self.db.getAllRows(sql"""
    SELECT u.user_id, u.email, u.role, u.is_active, u.created_at, u.last_login,
           u.org_id, o.name as org_name
    FROM users u
    LEFT JOIN organizations o ON u.org_id = o.org_id
    ORDER BY u.created_at DESC
    LIMIT ?
  """, limit)

proc getUserByEmailWithRole*(self: Database, email: string): Option[Row] =
  ## Get user by email including role and org info
  let row = self.db.getRow(sql"""
    SELECT u.user_id, u.email, u.password_hash, u.is_active, u.role,
           u.org_id, u.two_factor_enabled, o.name as org_name
    FROM users u
    LEFT JOIN organizations o ON u.org_id = o.org_id
    WHERE u.email = ?
  """, email)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc getAdminUsers*(self: Database, limit: int = 100): seq[Row] =
  ## Get all admin and superadmin users
  result = self.db.getAllRows(sql"""
    SELECT user_id, email, role, is_active, created_at, last_login, org_id
    FROM users
    WHERE role IN ('admin', 'superadmin')
    ORDER BY role, created_at DESC
    LIMIT ?
  """, limit)


# ===== Tenant-Isolated Queries =====

proc getUsersByOrgEmail*(self: Database, email: string, orgId: string): Option[Row] =
  ## Get user by email within specific organization
  let row = self.db.getRow(sql"""
    SELECT user_id, email, password_hash, is_active, role
    FROM users
    WHERE email = ? AND org_id = ?
  """, email, orgId)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc getActiveSubscriptionByOrg*(self: Database, userId, orgId: string): Option[Row] =
  ## Get active subscription for user within organization
  let row = self.db.getRow(sql"""
    SELECT subscription_id, plan_type, end_date, status
    FROM subscriptions
    WHERE user_id = ? AND org_id = ? AND status = 'active'
    ORDER BY end_date DESC
    LIMIT 1
  """, userId, orgId)

  if row[0] != "":
    result = some(row)
  else:
    result = none(Row)

proc getLicensesByOrg*(self: Database, orgId: string, limit: int = 100): seq[Row] =
  ## Get all licenses for organization
  result = self.db.getAllRows(sql"""
    SELECT l.license_id, l.client_id, l.is_active, l.activated_at,
           u.email, s.plan_type
    FROM licenses l
    JOIN subscriptions s ON l.subscription_id = s.subscription_id
    JOIN users u ON s.user_id = u.user_id
    WHERE s.org_id = ?
    ORDER BY l.activated_at DESC
    LIMIT ?
  """, orgId, limit)

proc getSystemStatsByOrg*(self: Database, orgId: string): tuple[
    totalUsers: int, activeSubscriptions: int, activeLicenses: int,
    totalRequests: int] =
  ## Get organization-specific statistics
  let userCount = self.db.getValue(sql"""
    SELECT COUNT(*) FROM users WHERE org_id = ?
  """, orgId)
  let subCount = self.db.getValue(sql"""
    SELECT COUNT(*) FROM subscriptions WHERE org_id = ? AND status = 'active'
  """, orgId)
  let licenseCount = self.db.getValue(sql"""
    SELECT COUNT(*) FROM licenses l
    JOIN subscriptions s ON l.subscription_id = s.subscription_id
    WHERE s.org_id = ? AND l.is_active = 1
  """, orgId)
  let requestCount = self.db.getValue(sql"""
    SELECT COUNT(*) FROM usage_metrics um
    JOIN users u ON um.user_id = u.user_id
    WHERE u.org_id = ? AND um.timestamp > datetime('now', '-24 hours')
  """, orgId)

  result.totalUsers = if userCount != "": parseInt(userCount) else: 0
  result.activeSubscriptions = if subCount != "": parseInt(subCount) else: 0
  result.activeLicenses = if licenseCount != "": parseInt(licenseCount) else: 0
  result.totalRequests = if requestCount != "": parseInt(requestCount) else: 0

