## BDD Tests for Database Module
## Tests all database operations with in-memory SQLite
## Following t-wada's TDD methodology

import std/[unittest, times, options, os]
import ../src/database
import ../src/crypto
import ../../shared/types

# Set test JWT secret before any crypto operations
putEnv("JWT_SECRET", "test-secret-key-for-development-minimum-32-characters-long")

proc createTestDatabase(): Database =
  ## Create in-memory test database
  let db = newDatabase(":memory:")
  db.initTables()
  return db

suite "Database Module - Initialization":
  test "should create database connection":
    let db = createTestDatabase()
    check(db != nil)
    check(db.db != nil)
    db.close()

  test "should initialize all tables":
    let db = createTestDatabase()
    # Tables should be created without error
    db.close()

suite "Database Module - User Management":
  test "should create a new user":
    let db = createTestDatabase()
    let result = db.createUser("user-001", "test@example.com", hashPassword("password"))
    check(result == true)
    db.close()

  test "should get user by email":
    let db = createTestDatabase()
    let passwordHash = hashPassword("password")
    discard db.createUser("user-001", "test@example.com", passwordHash)

    let userOpt = db.getUserByEmail("test@example.com")
    check(userOpt.isSome)
    check(userOpt.get()[0] == "user-001")
    check(userOpt.get()[1] == "test@example.com")
    db.close()

  test "should return none for non-existent user":
    let db = createTestDatabase()
    let userOpt = db.getUserByEmail("nonexistent@example.com")
    check(userOpt.isSome == false)
    db.close()

  test "should not create duplicate email":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let result = db.createUser("user-002", "test@example.com", hashPassword("pass"))
    check(result == false)
    db.close()

  test "should get user by ID":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let userOpt = db.getUserById("user-001")
    check(userOpt.isSome)
    check(userOpt.get()[1] == "test@example.com")
    db.close()

suite "Database Module - User Role Management":
  test "should create user with role":
    let db = createTestDatabase()
    discard db.createUserWithRole("admin-001", "admin@example.com",
                                   hashPassword("pass"), "admin")
    let userOpt = db.getUserById("admin-001")
    check(userOpt.isSome)
    check(userOpt.get()[4] == "admin")
    db.close()

  test "should create user with role and org":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    discard db.createUserWithRole("user-001", "user@example.com",
                                   hashPassword("pass"), "user", "org-001")
    let userOpt = db.getUserById("user-001")
    check(userOpt.isSome)
    check(userOpt.get()[6] == "org-001")
    db.close()

  test "should update user role":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let result = db.updateUserRole("user-001", "admin")
    check(result == true)

    let userOpt = db.getUserById("user-001")
    check(userOpt.get()[4] == "admin")
    db.close()

  test "should deactivate user":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let result = db.deactivateUser("user-001")
    check(result == true)

    let userOpt = db.getUserById("user-001")
    check(userOpt.get()[3] == "0")
    db.close()

  test "should reactivate user":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    discard db.deactivateUser("user-001")
    let result = db.activateUser("user-001")
    check(result == true)

    let userOpt = db.getUserById("user-001")
    check(userOpt.get()[3] == "1")
    db.close()

suite "Database Module - Organization Management":
  test "should create organization":
    let db = createTestDatabase()
    let result = db.createOrganization("org-001", "Test Org", "test-org")
    check(result == true)
    db.close()

  test "should get organization by ID":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    let orgOpt = db.getOrganizationById("org-001")
    check(orgOpt.isSome)
    check(orgOpt.get()[1] == "Test Org")
    db.close()

  test "should get organization by slug":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    let orgOpt = db.getOrganizationBySlug("test-org")
    check(orgOpt.isSome)
    check(orgOpt.get()[0] == "org-001")
    db.close()

  test "should update organization":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    let result = db.updateOrganization("org-001", "Updated Org", "premium", 20, 50)
    check(result == true)

    let orgOpt = db.getOrganizationById("org-001")
    check(orgOpt.get()[1] == "Updated Org")
    check(orgOpt.get()[3] == "premium")
    db.close()

  test "should deactivate organization":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    let result = db.deactivateOrganization("org-001")
    check(result == true)

    let orgOpt = db.getOrganizationById("org-001")
    check(orgOpt.get()[6] == "0")
    db.close()

  test "should get all organizations":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Org 1", "org-1")
    discard db.createOrganization("org-002", "Org 2", "org-2")
    let orgs = db.getAllOrganizations()
    check(orgs.len > 1)
    db.close()

  test "should count users in organization":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    discard db.createUserWithRole("user-001", "u1@example.com", hashPassword("pass"), "user", "org-001")
    discard db.createUserWithRole("user-002", "u2@example.com", hashPassword("pass"), "user", "org-001")
    let count = db.getOrganizationUserCount("org-001")
    check(count == 2)
    db.close()

suite "Database Module - Subscription Management":
  test "should create subscription":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    let result = db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    check(result == true)
    db.close()

  test "should get active subscription":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)

    let subOpt = db.getActiveSubscription("user-001")
    check(subOpt.isSome)
    check(subOpt.get()[0] == "sub-001")
    check(subOpt.get()[1] == "premium_monthly")
    db.close()

  test "should return none for no active subscription":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let subOpt = db.getActiveSubscription("user-001")
    check(subOpt.isSome == false)
    db.close()

suite "Database Module - License Management":
  test "should create license":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)

    let result = db.createLicense("lic-001", "sub-001", "client-123",
                                   "activation-key-xxx", "fingerprint-abc")
    check(result == true)
    db.close()

  test "should get license by activation key":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    discard db.createLicense("lic-001", "sub-001", "client-123",
                              "activation-key-xxx", "fingerprint-abc")

    let licOpt = db.getLicenseByKey("activation-key-xxx")
    check(licOpt.isSome)
    check(licOpt.get()[0] == "lic-001")
    db.close()

  test "should get license by ID":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    discard db.createLicense("lic-001", "sub-001", "client-123",
                              "activation-key-xxx", "fingerprint-abc")

    let licOpt = db.getLicenseById("lic-001")
    check(licOpt.isSome)
    check(licOpt.get()[1] == "sub-001")
    db.close()

  test "should update validation count":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    discard db.createLicense("lic-001", "sub-001", "client-123",
                              "activation-key-xxx", "fingerprint-abc")

    db.updateValidationCount("lic-001")
    let licOpt = db.getLicenseByKey("activation-key-xxx")
    check(licOpt.get()[3] == "1")
    db.close()

suite "Database Module - Rate Limiting":
  test "should allow first request":
    let db = createTestDatabase()
    let allowed = db.checkRateLimit("user-001", "/api/v1/echo", 10)
    check(allowed == true)
    db.close()

  test "should track request count":
    let db = createTestDatabase()
    discard db.checkRateLimit("user-001", "/api/v1/echo", 10)
    discard db.checkRateLimit("user-001", "/api/v1/echo", 10)
    let allowed = db.checkRateLimit("user-001", "/api/v1/echo", 10)
    check(allowed == true)
    db.close()

  test "should block when rate limit exceeded":
    let db = createTestDatabase()
    for i in 0..<5:
      discard db.checkRateLimit("user-001", "/api/v1/echo", 5)
    let allowed = db.checkRateLimit("user-001", "/api/v1/echo", 5)
    check(allowed == false)
    db.close()

suite "Database Module - Login Attempts":
  test "should allow login when no attempts":
    let db = createTestDatabase()
    let allowed = db.checkLoginAttempts("test@example.com", "127.0.0.1")
    check(allowed == true)
    db.close()

  test "should record login attempt":
    let db = createTestDatabase()
    db.recordLoginAttempt("test@example.com", "127.0.0.1", false)
    let allowed = db.checkLoginAttempts("test@example.com", "127.0.0.1")
    check(allowed == true)
    db.close()

  test "should block after 5 failed attempts":
    let db = createTestDatabase()
    for i in 0..<5:
      db.recordLoginAttempt("test@example.com", "127.0.0.1", false)
    let allowed = db.checkLoginAttempts("test@example.com", "127.0.0.1")
    check(allowed == false)
    db.close()

  test "should clean old login attempts":
    let db = createTestDatabase()
    db.recordLoginAttempt("test@example.com", "127.0.0.1", false)
    db.cleanOldLoginAttempts()  # Should not fail
    db.close()

suite "Database Module - Two-Factor Authentication":
  test "should set temporary TOTP secret":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let result = db.setTotpSecretTemp("user-001", "TESTSECRET123")
    check(result == true)
    db.close()

  test "should get temporary TOTP secret":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    discard db.setTotpSecretTemp("user-001", "TESTSECRET123")
    let secret = db.getTotpSecretTemp("user-001")
    check(secret == "TESTSECRET123")
    db.close()

  test "should enable two factor authentication":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let result = db.enableTwoFactor("user-001", "PERMANENTSECRET")
    check(result == true)
    check(db.isTwoFactorEnabled("user-001") == true)
    db.close()

  test "should get TOTP secret after enabling":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    discard db.enableTwoFactor("user-001", "PERMANENTSECRET")
    let secret = db.getTotpSecret("user-001")
    check(secret == "PERMANENTSECRET")
    db.close()

  test "should disable two factor authentication":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    discard db.enableTwoFactor("user-001", "PERMANENTSECRET")
    let result = db.disableTwoFactor("user-001")
    check(result == true)
    check(db.isTwoFactorEnabled("user-001") == false)
    db.close()

suite "Database Module - Usage Analytics":
  test "should record usage metric":
    let db = createTestDatabase()
    db.recordUsageMetric("user-001", "/api/v1/echo", 256, 15.5)
    db.close()

  test "should get system stats":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let stats = db.getSystemStats()
    check(stats.totalUsers == 1)
    db.close()

  test "should get recent activations":
    let db = createTestDatabase()
    discard db.createUser("user-001", "test@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    discard db.createLicense("lic-001", "sub-001", "client-123",
                              "activation-key-xxx", "fingerprint-abc")

    let activations = db.getRecentActivations(10)
    check(activations.len == 1)
    db.close()

suite "Database Module - License Transfer":
  test "should create transfer request":
    let db = createTestDatabase()
    discard db.createUser("user-001", "from@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    discard db.createLicense("lic-001", "sub-001", "client-123",
                              "activation-key-xxx", "fingerprint-abc")

    let expiresAt = (now() + initDuration(days = 7)).format("yyyy-MM-dd HH:mm:ss")
    let result = db.createTransferRequest(
      "transfer-001", "token-abc123", "user-001",
      "to@example.com", "lic-001", "Moving to new account", expiresAt
    )
    check(result == true)
    db.close()

  test "should get transfer request by token":
    let db = createTestDatabase()
    discard db.createUser("user-001", "from@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    discard db.createLicense("lic-001", "sub-001", "client-123",
                              "activation-key-xxx", "fingerprint-abc")

    let expiresAt = (now() + initDuration(days = 7)).format("yyyy-MM-dd HH:mm:ss")
    discard db.createTransferRequest(
      "transfer-001", "token-abc123", "user-001",
      "to@example.com", "lic-001", "Moving", expiresAt
    )

    let transferOpt = db.getTransferRequest("token-abc123")
    check(transferOpt.isSome)
    check(transferOpt.get()[0] == "transfer-001")
    db.close()

  test "should complete transfer request":
    let db = createTestDatabase()
    discard db.createUser("user-001", "from@example.com", hashPassword("pass"))
    discard db.createUser("user-002", "to@example.com", hashPassword("pass"))
    let endDate = now() + initDuration(days = 30)
    discard db.createSubscription("sub-001", "user-001", ptPremium, endDate)
    discard db.createLicense("lic-001", "sub-001", "client-123",
                              "activation-key-xxx", "fingerprint-abc")

    let expiresAt = (now() + initDuration(days = 7)).format("yyyy-MM-dd HH:mm:ss")
    discard db.createTransferRequest(
      "transfer-001", "token-abc123", "user-001",
      "to@example.com", "lic-001", "Moving", expiresAt
    )

    let result = db.completeTransferRequest("token-abc123", "user-002")
    check(result == true)

    # Transfer should no longer be pending
    let transferOpt = db.getTransferRequest("token-abc123")
    check(transferOpt.isSome == false)
    db.close()

suite "Database Module - Demo Data":
  test "should insert demo data successfully":
    let db = createTestDatabase()
    db.insertDemoData()

    # Check free user exists
    let freeUser = db.getUserByEmail("free@example.com")
    check(freeUser.isSome)

    # Check premium user exists
    let premiumUser = db.getUserByEmail("premium@example.com")
    check(premiumUser.isSome)

    # Check enterprise user exists
    let enterpriseUser = db.getUserByEmail("enterprise@example.com")
    check(enterpriseUser.isSome)
    db.close()

suite "Database Module - Tenant Isolation":
  test "should get users by organization":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    discard db.createUserWithRole("user-001", "u1@example.com", hashPassword("pass"), "user", "org-001")
    discard db.createUserWithRole("user-002", "u2@example.com", hashPassword("pass"), "user", "org-001")
    discard db.createUserWithRole("user-003", "u3@example.com", hashPassword("pass"), "user", "")

    let orgUsers = db.getUsersByOrganization("org-001")
    check(orgUsers.len == 2)
    db.close()

  test "should get organization stats":
    let db = createTestDatabase()
    discard db.createOrganization("org-001", "Test Org", "test-org")
    discard db.createUserWithRole("user-001", "u1@example.com", hashPassword("pass"), "user", "org-001")

    let stats = db.getSystemStatsByOrg("org-001")
    check(stats.totalUsers == 1)
    db.close()
