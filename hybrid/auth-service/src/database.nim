## Auth Service - Database Module
## SQLite database operations for authentication service

import std/[strutils, times, options, json]
import db_connector/db_sqlite
import ../../shared/types/types
import crypto

type
  Database* = ref object
    db*: DbConn
    path: string

# ============================================================
# Constructor
# ============================================================

proc newDatabase*(dbPath: string): Database =
  ## Create new database connection
  echo "🔍 Connecting to database: ", dbPath
  result = Database(
    path: dbPath
  )
  result.db = open(dbPath, "", "", "")
  echo "✅ Database connection established"

proc close*(self: Database) =
  ## Close database connection
  self.db.close()

# ============================================================
# Table Initialization
# ============================================================

proc initTables*(self: Database) =
  ## Initialize database tables using schema.sql
  echo "🔍 Initializing database tables..."

  # Read and execute schema.sql
  let schemaPath = "../shared/database/schema.sql"
  if fileExists(schemaPath):
    let schema = readFile(schemaPath)
    # Split by semicolon and execute each statement
    for statement in schema.split(';'):
      let trimmed = statement.strip()
      if trimmed.len > 0 and not trimmed.startsWith("--"):
        try:
          self.db.exec(sql(trimmed))
        except:
          # Ignore errors (table may already exist)
          discard
    echo "✅ Database tables initialized from schema.sql"
  else:
    echo "⚠️  schema.sql not found at: ", schemaPath
    echo "⚠️  Creating minimal tables..."

    # Fallback: create minimal tables
    self.db.exec(sql"""
      CREATE TABLE IF NOT EXISTS users (
        user_id TEXT PRIMARY KEY,
        email TEXT UNIQUE NOT NULL,
        password_hash TEXT NOT NULL,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        last_login TEXT,
        is_active INTEGER DEFAULT 1,
        role TEXT DEFAULT 'user'
      )
    """)

    self.db.exec(sql"""
      CREATE TABLE IF NOT EXISTS subscriptions (
        subscription_id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        plan_type TEXT NOT NULL,
        status TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT,
        FOREIGN KEY (user_id) REFERENCES users(user_id)
      )
    """)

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
      CREATE TABLE IF NOT EXISTS login_attempts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        email TEXT NOT NULL,
        ip_address TEXT NOT NULL,
        attempt_time TEXT NOT NULL,
        success INTEGER DEFAULT 0,
        user_agent TEXT,
        failure_reason TEXT
      )
    """)

    echo "✅ Minimal tables created"

# ============================================================
# Demo Account Seeding
# ============================================================

proc seedDemoAccounts*(self: Database) =
  ## Seed demo accounts for testing
  echo "🔍 Seeding demo accounts..."

  let cryptoService = newCryptoService("demo-secret-minimum-32-characters", "", "")

  # Demo accounts data
  let demoAccounts = [
    ("free@example.com", "password123", "free"),
    ("premium@example.com", "password123", "premium_monthly"),
    ("enterprise@example.com", "password123", "enterprise_monthly")
  ]

  for (email, password, planType) in demoAccounts:
    # Check if user already exists
    let existingUser = self.db.getRow(sql"SELECT user_id FROM users WHERE email = ?", email)

    if existingUser[0] == "":
      # Create user
      let userId = generateUUID()
      let passwordHash = cryptoService.hashPassword(password)

      self.db.exec(sql"""
        INSERT INTO users (user_id, email, password_hash, is_active, role)
        VALUES (?, ?, ?, 1, 'user')
      """, userId, email, passwordHash)

      # Create subscription
      let subscriptionId = generateUUID()
      let startDate = now().format("yyyy-MM-dd")
      let endDate = (now() + initDuration(days = 365)).format("yyyy-MM-dd")

      self.db.exec(sql"""
        INSERT INTO subscriptions (subscription_id, user_id, plan_type, status, start_date, end_date)
        VALUES (?, ?, ?, 'active', ?, ?)
      """, subscriptionId, userId, planType, startDate, endDate)

      echo "✅ Created demo account: ", email, " (", planType, ")"
    else:
      echo "✓  Demo account already exists: ", email

  echo "✅ Demo accounts ready"

# ============================================================
# User Operations
# ============================================================

proc getUserByEmail*(self: Database, email: string): Option[User] =
  ## Get user by email address
  let row = self.db.getRow(sql"""
    SELECT user_id, email, password_hash, created_at, last_login, is_active, role
    FROM users WHERE email = ?
  """, email)

  if row[0] == "":
    return none(User)

  return some(User(
    userId: row[0],
    email: row[1],
    passwordHash: row[2],
    createdAt: row[3],
    lastLogin: if row[4] == "": none(string) else: some(row[4]),
    isActive: row[5] == "1",
    role: toUserRole(row[6])
  ))

proc updateLastLogin*(self: Database, userId: string) =
  ## Update user's last login timestamp
  let now = now().format("yyyy-MM-dd HH:mm:ss")
  self.db.exec(sql"UPDATE users SET last_login = ? WHERE user_id = ?", now, userId)

# ============================================================
# Subscription Operations
# ============================================================

proc getActiveSubscription*(self: Database, userId: string): Option[Subscription] =
  ## Get active subscription for a user
  let row = self.db.getRow(sql"""
    SELECT subscription_id, user_id, plan_type, status, start_date, end_date
    FROM subscriptions
    WHERE user_id = ? AND status = 'active'
    ORDER BY start_date DESC
    LIMIT 1
  """, userId)

  if row[0] == "":
    return none(Subscription)

  return some(Subscription(
    subscriptionId: row[0],
    userId: row[1],
    planType: toPlanType(row[2]),
    status: toSubscriptionStatus(row[3]),
    startDate: row[4],
    endDate: if row[5] == "": none(string) else: some(row[5])
  ))

# ============================================================
# License Operations
# ============================================================

proc createOrUpdateLicense*(self: Database, subscriptionId, clientId, activationKey, ipAddress, userAgent, expiresAt: string): string =
  ## Create a new license or update existing one
  ## Returns license ID

  # Check if license already exists for this client
  let existingRow = self.db.getRow(sql"""
    SELECT license_id FROM licenses
    WHERE subscription_id = ? AND client_id = ?
  """, subscriptionId, clientId)

  if existingRow[0] != "":
    # Update existing license
    let licenseId = existingRow[0]
    let now = now().format("yyyy-MM-dd HH:mm:ss")

    self.db.exec(sql"""
      UPDATE licenses SET
        activation_key = ?,
        activated_at = ?,
        is_active = 1,
        ip_address = ?,
        user_agent = ?,
        expires_at = ?
      WHERE license_id = ?
    """, activationKey, now, ipAddress, userAgent, expiresAt, licenseId)

    return licenseId
  else:
    # Create new license
    let licenseId = generateUUID()
    let now = now().format("yyyy-MM-dd HH:mm:ss")

    self.db.exec(sql"""
      INSERT INTO licenses (
        license_id, subscription_id, client_id, activation_key,
        activated_at, is_active, ip_address, user_agent, expires_at
      ) VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?)
    """, licenseId, subscriptionId, clientId, activationKey, now, ipAddress, userAgent, expiresAt)

    return licenseId

proc getLicenseByActivationKey*(self: Database, activationKey: string): Option[License] =
  ## Get license by activation key
  let row = self.db.getRow(sql"""
    SELECT license_id, subscription_id, client_id, activation_key, activated_at,
           last_validated, validation_count, is_active, device_fingerprint,
           expires_at, revoked_at, revoke_reason, ip_address, user_agent
    FROM licenses WHERE activation_key = ?
  """, activationKey)

  if row[0] == "":
    return none(License)

  return some(License(
    licenseId: row[0],
    subscriptionId: row[1],
    clientId: row[2],
    activationKey: row[3],
    activatedAt: row[4],
    lastValidated: if row[5] == "": none(string) else: some(row[5]),
    validationCount: parseInt(row[6]),
    isActive: row[7] == "1",
    deviceFingerprint: if row[8] == "": none(string) else: some(row[8]),
    expiresAt: if row[9] == "": none(string) else: some(row[9]),
    revokedAt: if row[10] == "": none(string) else: some(row[10]),
    revokeReason: if row[11] == "": none(string) else: some(row[11]),
    ipAddress: if row[12] == "": none(string) else: some(row[12]),
    userAgent: if row[13] == "": none(string) else: some(row[13])
  ))

proc updateLicenseValidation*(self: Database, licenseId: string) =
  ## Update license validation timestamp and increment counter
  let now = now().format("yyyy-MM-dd HH:mm:ss")
  self.db.exec(sql"""
    UPDATE licenses SET
      last_validated = ?,
      validation_count = validation_count + 1
    WHERE license_id = ?
  """, now, licenseId)

# ============================================================
# Login Attempt Tracking
# ============================================================

proc countLoginAttempts*(self: Database, email, ipAddress, sinceTime: string): int =
  ## Count failed login attempts for email and IP since given time
  let row = self.db.getRow(sql"""
    SELECT COUNT(*) FROM login_attempts
    WHERE (email = ? OR ip_address = ?)
      AND success = 0
      AND attempt_time >= ?
  """, email, ipAddress, sinceTime)

  return parseInt(row[0])

proc recordLoginAttempt*(self: Database, email, ipAddress, userAgent: string, success: bool, failureReason: string = "") =
  ## Record a login attempt
  let now = now().format("yyyy-MM-dd HH:mm:ss")
  let successInt = if success: 1 else: 0

  self.db.exec(sql"""
    INSERT INTO login_attempts (email, ip_address, attempt_time, success, user_agent, failure_reason)
    VALUES (?, ?, ?, ?, ?, ?)
  """, email, ipAddress, now, successInt, userAgent, failureReason)

# ============================================================
# Audit Logging (for Admin Service integration)
# ============================================================

proc createAuditLog*(self: Database, userId: string, action: AuditAction, resourceType: ResourceType,
                     resourceId, ipAddress, userAgent: string, serviceName: ServiceName,
                     status: AuditStatus, details: JsonNode = nil) =
  ## Create an audit log entry
  let now = now().format("yyyy-MM-dd HH:mm:ss")
  let detailsStr = if details.isNil: "" else: $details

  self.db.exec(sql"""
    INSERT INTO audit_logs (
      user_id, action, resource_type, resource_id, timestamp,
      ip_address, user_agent, service_name, status, details
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  """, userId, $action, $resourceType, resourceId, now, ipAddress, userAgent, $serviceName, $status, detailsStr)
