## License Server Main Entry Point
## RESTful API server using Jester framework
## Compile with -d:debug to enable debug logging

import std/[json, strutils, times, random, os, posix, options]
import pkg/jester
import db_connector/db_sqlite
import crypto, database, totp, debug
import ../../shared/types

randomize()

# Global instances (thread-local for GC-safe async access)
# Note: Jester runs in single-threaded mode (--threads:off), so threadvar behaves like global
var db {.threadvar.}: Database
var cryptoService {.threadvar.}: CryptoService
var isShuttingDown {.threadvar.}: bool

proc generateUUID(): string =
  ## Generate simple UUID
  let chars = "0123456789abcdef"
  result = ""
  for i in 0..<36:
    if i in [8, 13, 18, 23]:
      result.add('-')
    else:
      result.add(chars[rand(15)])

proc sanitizeInput*(input: string): string =
  ## Sanitize user input to prevent XSS
  ## ✅ SECURITY: Escape HTML special characters
  result = input
    .replace("<", "&lt;")
    .replace(">", "&gt;")
    .replace("\"", "&quot;")
    .replace("'", "&#x27;")
    .replace("/", "&#x2F;")
    .replace("`", "&#x60;")

proc setupDatabase() =
  ## Initialize database
  let dbPath = getEnv("DB_PATH", "license_system.db")
  debugLog("🔍 [DEBUG] setupDatabase() called")
  debugLog("🔍 [DEBUG] Database path: " & dbPath)

  # Check if database is new BEFORE creating it
  let isNewDatabase = not fileExists(dbPath)
  debugLog("🔍 [DEBUG] Is new database: " & $isNewDatabase)

  debugLog("🔍 [DEBUG] Calling newDatabase()...")
  db = newDatabase(dbPath)
  debugLog("🔍 [DEBUG] Calling initTables()...")
  db.initTables()

  # Insert demo data if database was new
  if isNewDatabase:
    infoLog("📝 Inserting demo data...")
    db.insertDemoData()
    infoLog("✅ Demo data inserted successfully")
  else:
    infoLog("ℹ️  Database already exists, skipping demo data insertion")


proc setupCrypto() =
  ## Initialize crypto service
  let privateKeyPath = getEnv("PRIVATE_KEY_PATH", "../keys/private_key.pem")
  let publicKeyPath = getEnv("PUBLIC_KEY_PATH", "../keys/public_key.pem")
  cryptoService = newCryptoService(privateKeyPath, publicKeyPath)

# ===== Initialize services at module load time (INLINE) =====
echo "🚀 Initializing license server..."
stdout.flushFile()

# Initialize shutdown flag
isShuttingDown = false

# Initialize database (inline to ensure immediate execution)
let dbPath = getEnv("DB_PATH", "license_system.db")
debugLog("🔍 [DEBUG] Database path: " & dbPath)
let isNewDatabase = not fileExists(dbPath)
debugLog("🔍 [DEBUG] Is new database: " & $isNewDatabase)
db = newDatabase(dbPath)
db.initTables()
if isNewDatabase:
  infoLog("📝 Inserting demo data...")
  db.insertDemoData()
  infoLog("✅ Demo data inserted")

# Initialize crypto (inline)
let privateKeyPath = getEnv("PRIVATE_KEY_PATH", "../keys/private_key.pem")
let publicKeyPath = getEnv("PUBLIC_KEY_PATH", "../keys/public_key.pem")
cryptoService = newCryptoService(privateKeyPath, publicKeyPath)

echo "✅ Server initialized successfully"
stdout.flushFile()

# ===== API Routes =====

settings:
  port = Port(3000)
  bindAddr = "0.0.0.0"

routes:
  # Health check
  get "/health":
    if isShuttingDown:
      resp Http503, $(%*{
        "status": "shutting_down",
        "timestamp": $now(),
        "message": "Server is gracefully shutting down"
      })
    else:
      resp Http200, $(%*{
        "status": "ok",
        "timestamp": $now()
      })

  # ===== Admin Dashboard UI =====

  get "/dashboard":
    ## Serve admin dashboard HTML
    try:
      let dashboardPath = getAppDir() / "static" / "dashboard.html"
      if fileExists(dashboardPath):
        let content = readFile(dashboardPath)
        resp Http200, {"Content-Type": "text/html; charset=utf-8"}, content
      else:
        resp Http404, $(%*{
          "error": "Dashboard not found",
          "path": dashboardPath
        })
    except:
      resp Http500, $(%*{
        "error": "Failed to load dashboard"
      })

  # ===== Authentication API =====

  post "/api/v1/license/activate":
    ## Activate license with email and password
    ## ✅ SECURITY: Rate limited to 5 attempts per 15 minutes
    try:
      let body = parseJson(request.body)
      let email = body["email"].getStr()
      let password = body["password"].getStr()
      let clientId = body["client_id"].getStr()
      let deviceFingerprint = body.getOrDefault("device_fingerprint").getStr(
        generateDeviceFingerprint(request.headers["user-agent"], request.ip)
      )

      # ✅ SECURITY FIX: Check login rate limit (5 attempts per 15 minutes)
      if not db.checkLoginAttempts(email, request.ip):
        resp Http429, $(%*{
          "error": "Too many login attempts",
          "code": "RATE_LIMIT_EXCEEDED",
          "retry_after": 900,
          "message": "Please try again in 15 minutes"
        })

      # Verify user credentials
      debugLog("🔍 [DEBUG] Looking up user: " & email)
      let userOpt = db.getUserByEmail(email)
      if userOpt.isNone:
        debugLog("❌ [DEBUG] User not found: " & email)
        # ✅ SECURITY: Record failed attempt
        db.recordLoginAttempt(email, request.ip, success = false)

        resp Http401, $(%*{
          "error": "Invalid credentials",
          "code": "AUTH_FAILED"
        })

      let user = userOpt.get()
      debugLog("✅ [DEBUG] User found: " & user[1])
      debugLog("🔍 [DEBUG] Verifying password...")
      let passwordValid = verifyPassword(password, user[2])  # password_hash is at index 2
      debugLog("🔍 [DEBUG] Password valid: " & $passwordValid)
      if not passwordValid:
        debugLog("❌ [DEBUG] Password verification failed")
        # ✅ SECURITY: Record failed attempt
        db.recordLoginAttempt(email, request.ip, success = false)

        resp Http401, $(%*{
          "error": "Invalid credentials",
          "code": "AUTH_FAILED"
        })

      # ✅ SECURITY: Record successful attempt
      db.recordLoginAttempt(email, request.ip, success = true)

      let userId = user[0]

      # Get active subscription
      let subOpt = db.getActiveSubscription(userId)
      if subOpt.isNone:
        resp Http404, $(%*{
          "error": "No active subscription found",
          "code": "NO_SUBSCRIPTION"
        })

      let subscription = subOpt.get()
      let planType = parseEnum[PlanType](subscription[1])  # plan_type
      let endDate = parse(subscription[2], "yyyy-MM-dd HH:mm:ss")  # end_date

      # Generate JWT activation key
      let activationKey = cryptoService.generateJWT(userId, email, $planType)

      # Create license record
      let licenseId = generateUUID()
      let subscriptionId = subscription[0]

      if not db.createLicense(licenseId, subscriptionId, clientId, activationKey, deviceFingerprint):
        resp Http500, $(%*{
          "error": "Failed to create license",
          "code": "LICENSE_CREATION_FAILED"
        })

      # Prepare response
      let responseData = %*{
        "status": "activated",
        "license_id": licenseId,
        "activation_key": activationKey,
        "plan_type": $planType,
        "expires_at": endDate.format("yyyy-MM-dd'T'HH:mm:ss'Z'"),
        "message": "License activated successfully",
        "timestamp": now().toTime().toUnix()
      }

      # Sign response
      let signature = cryptoService.signData(responseData)
      responseData["signature"] = %signature

      resp Http200, $responseData

    except JsonParsingError:
      resp Http400, $(%*{
        "error": "Invalid JSON",
        "code": "INVALID_JSON"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  get "/api/v1/license/validate":
    ## Validate license key
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      if activationKey == "":
        resp Http401, $(%*{
          "error": "Missing activation key",
          "code": "MISSING_KEY"
        })

      # Verify JWT
      let claims = cryptoService.verifyJWT(activationKey)

      # Get license from database
      let licenseOpt = db.getLicenseByKey(activationKey)
      if licenseOpt.isNone:
        resp Http404, $(%*{
          "error": "License not found",
          "code": "LICENSE_NOT_FOUND"
        })

      let license = licenseOpt.get()
      let planType = parseEnum[PlanType](license[5])  # plan_type
      let userId = license[4]  # user_id

      # Update validation count
      db.updateValidationCount(license[0])  # license_id

      # Prepare response
      let limits = getPlanLimits(planType)
      let features = getPlanFeatures(planType)

      let responseData = %*{
        "status": "valid",
        "premium": planType != ptFree,
        "plan_type": $planType,
        "user_id": userId,
        "limits": limits.toJson(),
        "features": features.toJson(),
        "timestamp": now().toTime().toUnix()
      }

      # Sign response
      let signature = cryptoService.signData(responseData)
      responseData["signature"] = %signature

      resp Http200, $responseData

    except ValueError:
      resp Http401, $(%*{
        "error": "Invalid or expired token",
        "code": "INVALID_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  # ===== Service API =====

  post "/api/v1/service/echo":
    ## Echo service with rate limiting
    ## ✅ SECURITY: XSS protection with input sanitization
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      var userId = "anonymous"
      var planType = ptFree

      # If authenticated, get user info
      if activationKey != "":
        let claims = cryptoService.verifyJWT(activationKey)
        userId = claims["user_id"].getStr()
        planType = parseEnum[PlanType](claims["plan"].getStr())

      # Check rate limit
      let limits = getPlanLimits(planType)
      if not db.checkRateLimit(userId, "echo", limits.maxRequestsPerHour):
        resp Http429, $(%*{
          "error": "Rate limit exceeded",
          "code": "RATE_LIMIT_EXCEEDED",
          "limit": limits.maxRequestsPerHour,
          "window": "1 hour"
        })

      # Parse request
      let body = parseJson(request.body)
      let rawMessage = body["message"].getStr()

      # ✅ SECURITY FIX: Sanitize input to prevent XSS
      let message = sanitizeInput(rawMessage)

      # Check message length
      if message.len > limits.maxMessageLength:
        resp Http400, $(%*{
          "error": "Message too long",
          "code": "MESSAGE_TOO_LONG",
          "max_length": limits.maxMessageLength
        })

      # Process message based on plan
      var echoMessage = message
      if planType != ptFree:
        echoMessage = "[PREMIUM] " & message.toUpperAscii()

      # Prepare response
      let responseData = %*{
        "original": message,
        "echo": echoMessage,
        "length": message.len,
        "plan": $planType,
        "timestamp": $now(),
        "premium_features_used": planType != ptFree,
        "sanitized": rawMessage != message  # ✅ SECURITY: Indicate if input was sanitized
      }

      # Sign response
      let signature = cryptoService.signData(responseData)
      responseData["signature"] = %signature

      resp Http200, $responseData

    except JsonParsingError:
      resp Http400, $(%*{
        "error": "Invalid JSON",
        "code": "INVALID_JSON"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  # ===== Admin API =====

  get "/api/v1/admin/stats":
    ## Get server statistics (admin only)
    ## ✅ SECURITY: Requires admin authentication
    try:
      # ✅ SECURITY FIX: Require authentication
      var token = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          token = headerVal[0]

      if token == "":
        resp Http401, $(%*{
          "error": "Admin authentication required",
          "code": "MISSING_ADMIN_TOKEN"
        })

      # Verify admin token
      let claims = cryptoService.verifyJWT(token)

      # ✅ SECURITY FIX: Check admin role
      let role = claims.getOrDefault("role").getStr("user")
      if role != "admin":
        resp Http403, $(%*{
          "error": "Admin role required",
          "code": "INSUFFICIENT_PRIVILEGES",
          "your_role": role
        })

      # Return admin statistics from database
      let stats = db.getSystemStats()
      resp Http200, $(%*{
        "total_users": stats.totalUsers,
        "active_subscriptions": stats.activeSubscriptions,
        "active_licenses": stats.activeLicenses,
        "requests_today": stats.totalRequests,
        "avg_response_time_ms": stats.avgResponseTime,
        "server_version": "2.0.0",
        "timestamp": $now()
      })

    except ValueError as e:
      resp Http401, $(%*{
        "error": "Invalid admin token",
        "code": "INVALID_ADMIN_TOKEN",
        "details": e.msg
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": "Internal error",
        "code": "INTERNAL_ERROR",
        "details": e.msg
      })

  get "/api/v1/admin/activations":
    ## Get recent license activations (admin only)
    try:
      var token = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          token = headerVal[0]

      if token == "":
        resp Http401, $(%*{
          "error": "Admin authentication required",
          "code": "MISSING_ADMIN_TOKEN"
        })

      let claims = cryptoService.verifyJWT(token)
      let role = claims.getOrDefault("role").getStr("user")
      if role != "admin":
        resp Http403, $(%*{
          "error": "Admin role required",
          "code": "INSUFFICIENT_PRIVILEGES"
        })

      let activations = db.getRecentActivations(100)
      var activationsArray = newJArray()
      for row in activations:
        activationsArray.add(%*{
          "license_id": row[0],
          "email": row[1],
          "client_id": row[2],
          "activated_at": row[3],
          "plan_type": row[4]
        })

      resp Http200, $(%*{
        "activations": activationsArray,
        "count": activationsArray.len,
        "timestamp": $now()
      })

    except ValueError as e:
      resp Http401, $(%*{
        "error": "Invalid admin token",
        "code": "INVALID_ADMIN_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  # ===== Usage Analytics API =====

  get "/api/v1/usage/report":
    ## Get usage report for authenticated user
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      if activationKey == "":
        resp Http401, $(%*{
          "error": "Authentication required",
          "code": "MISSING_KEY"
        })

      let claims = cryptoService.verifyJWT(activationKey)
      let userId = claims["user_id"].getStr()

      # Get date range from query params (default: last 30 days)
      let endDate = now().format("yyyy-MM-dd HH:mm:ss")
      let startDate = (now() - initDuration(days = 30)).format("yyyy-MM-dd HH:mm:ss")

      let report = db.getUsageReport(userId, startDate, endDate)
      var metrics = newJArray()
      for row in report:
        metrics.add(%*{
          "endpoint": row[0],
          "total_requests": parseInt(row[1]),
          "total_data_bytes": parseInt(row[2]),
          "avg_response_time_ms": parseFloat(row[3]),
          "date": row[4]
        })

      resp Http200, $(%*{
        "user_id": userId,
        "start_date": startDate,
        "end_date": endDate,
        "metrics": metrics,
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "error": "Invalid token",
        "code": "INVALID_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  # ===== Two-Factor Authentication API =====

  post "/api/v1/2fa/register":
    ## Register 2FA for user (generate secret and QR code URL)
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      if activationKey == "":
        resp Http401, $(%*{
          "error": "Authentication required",
          "code": "MISSING_KEY"
        })

      let claims = cryptoService.verifyJWT(activationKey)
      let userId = claims["user_id"].getStr()
      let email = claims["email"].getStr()

      # Check if 2FA already enabled
      if db.isTwoFactorEnabled(userId):
        resp Http400, $(%*{
          "error": "2FA already enabled",
          "code": "2FA_ALREADY_ENABLED"
        })

      # Generate TOTP secret
      let secret = generateTotpSecret()

      # Store temporary secret
      if not db.setTotpSecretTemp(userId, secret):
        resp Http500, $(%*{
          "error": "Failed to store secret",
          "code": "INTERNAL_ERROR"
        })

      # Generate QR code URL
      let qrUrl = getTotpUri(secret, email, "LicenseSystem")

      resp Http200, $(%*{
        "secret": secret,
        "qr_url": qrUrl,
        "message": "Scan QR code with authenticator app, then verify with /api/v1/2fa/verify"
      })

    except ValueError:
      resp Http401, $(%*{
        "error": "Invalid token",
        "code": "INVALID_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  post "/api/v1/2fa/verify":
    ## Verify TOTP code and enable 2FA
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      if activationKey == "":
        resp Http401, $(%*{
          "error": "Authentication required",
          "code": "MISSING_KEY"
        })

      let claims = cryptoService.verifyJWT(activationKey)
      let userId = claims["user_id"].getStr()

      let body = parseJson(request.body)
      let code = body["code"].getStr()

      # Get temporary secret
      let secret = db.getTotpSecretTemp(userId)
      if secret == "":
        resp Http400, $(%*{
          "error": "No pending 2FA registration",
          "code": "NO_PENDING_2FA"
        })

      # Verify TOTP code
      if not verifyTotp(secret, code):
        resp Http400, $(%*{
          "error": "Invalid verification code",
          "code": "INVALID_CODE"
        })

      # Enable 2FA
      if not db.enableTwoFactor(userId, secret):
        resp Http500, $(%*{
          "error": "Failed to enable 2FA",
          "code": "INTERNAL_ERROR"
        })

      resp Http200, $(%*{
        "status": "enabled",
        "message": "Two-factor authentication enabled successfully"
      })

    except JsonParsingError:
      resp Http400, $(%*{
        "error": "Invalid JSON",
        "code": "INVALID_JSON"
      })
    except ValueError:
      resp Http401, $(%*{
        "error": "Invalid token",
        "code": "INVALID_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  post "/api/v1/2fa/disable":
    ## Disable 2FA for user
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      if activationKey == "":
        resp Http401, $(%*{
          "error": "Authentication required",
          "code": "MISSING_KEY"
        })

      let claims = cryptoService.verifyJWT(activationKey)
      let userId = claims["user_id"].getStr()

      let body = parseJson(request.body)
      let code = body["code"].getStr()

      # Verify current TOTP code before disabling
      let secret = db.getTotpSecret(userId)
      if secret == "" or not verifyTotp(secret, code):
        resp Http400, $(%*{
          "error": "Invalid verification code",
          "code": "INVALID_CODE"
        })

      # Disable 2FA
      if not db.disableTwoFactor(userId):
        resp Http500, $(%*{
          "error": "Failed to disable 2FA",
          "code": "INTERNAL_ERROR"
        })

      resp Http200, $(%*{
        "status": "disabled",
        "message": "Two-factor authentication disabled"
      })

    except JsonParsingError:
      resp Http400, $(%*{
        "error": "Invalid JSON",
        "code": "INVALID_JSON"
      })
    except ValueError:
      resp Http401, $(%*{
        "error": "Invalid token",
        "code": "INVALID_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  # ===== License Transfer API =====

  post "/api/v1/license/transfer":
    ## Initiate license transfer to another user
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      if activationKey == "":
        resp Http401, $(%*{
          "error": "Authentication required",
          "code": "MISSING_KEY"
        })

      let claims = cryptoService.verifyJWT(activationKey)
      let fromUserId = claims["user_id"].getStr()

      let body = parseJson(request.body)
      let toEmail = sanitizeInput(body["to_email"].getStr())
      let licenseId = body["license_id"].getStr()
      let reason = sanitizeInput(body.getOrDefault("reason").getStr("User requested transfer"))

      # Verify license belongs to user
      let licenseOpt = db.getLicenseById(licenseId)
      if licenseOpt.isNone:
        resp Http404, $(%*{
          "error": "License not found",
          "code": "LICENSE_NOT_FOUND"
        })

      let license = licenseOpt.get()
      if license[2] != fromUserId:  # user_id
        resp Http403, $(%*{
          "error": "You don't own this license",
          "code": "UNAUTHORIZED"
        })

      # Generate transfer token
      let transferId = generateUUID()
      let transferToken = generateUUID()
      let expiresAt = (now() + initDuration(hours = 24)).format("yyyy-MM-dd HH:mm:ss")

      # Create transfer request
      if not db.createTransferRequest(transferId, transferToken, fromUserId, toEmail, licenseId, reason, expiresAt):
        resp Http500, $(%*{
          "error": "Failed to create transfer request",
          "code": "INTERNAL_ERROR"
        })

      resp Http200, $(%*{
        "status": "pending",
        "transfer_token": transferToken,
        "to_email": toEmail,
        "license_id": licenseId,
        "expires_at": expiresAt,
        "message": "Transfer initiated. Recipient must complete transfer within 24 hours."
      })

    except JsonParsingError:
      resp Http400, $(%*{
        "error": "Invalid JSON",
        "code": "INVALID_JSON"
      })
    except ValueError:
      resp Http401, $(%*{
        "error": "Invalid token",
        "code": "INVALID_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  post "/api/v1/license/transfer/complete":
    ## Complete license transfer (recipient accepts)
    try:
      var activationKey = ""
      if request.headers.hasKey("x-activation-key"):
        let headerVal = seq[string](request.headers["x-activation-key"])
        if headerVal.len > 0:
          activationKey = headerVal[0]

      if activationKey == "":
        resp Http401, $(%*{
          "error": "Authentication required",
          "code": "MISSING_KEY"
        })

      let claims = cryptoService.verifyJWT(activationKey)
      let toUserId = claims["user_id"].getStr()
      let toEmail = claims["email"].getStr()

      let body = parseJson(request.body)
      let transferToken = body["transfer_token"].getStr()

      # Get transfer request
      let transferOpt = db.getTransferRequest(transferToken)
      if transferOpt.isNone:
        resp Http400, $(%*{
          "error": "Invalid or expired transfer token",
          "code": "INVALID_TRANSFER_TOKEN"
        })

      let transfer = transferOpt.get()
      let licenseId = transfer[4]  # license_id
      let expectedEmail = transfer[2]  # to_email
      let expiresAt = transfer[7]  # expires_at

      # Verify recipient email matches
      if toEmail != expectedEmail:
        resp Http403, $(%*{
          "error": "Transfer not intended for this user",
          "code": "WRONG_RECIPIENT"
        })

      # Check expiration
      let expiryTime = parse(expiresAt, "yyyy-MM-dd HH:mm:ss")
      if now() > expiryTime:
        resp Http400, $(%*{
          "error": "Transfer token has expired",
          "code": "TRANSFER_EXPIRED"
        })

      # Get recipient's active subscription
      let subOpt = db.getActiveSubscription(toUserId)
      if subOpt.isNone:
        resp Http400, $(%*{
          "error": "Recipient has no active subscription",
          "code": "NO_SUBSCRIPTION"
        })

      let newSubscriptionId = subOpt.get()[0]

      # Transfer license ownership
      if not db.transferLicenseOwnership(licenseId, newSubscriptionId):
        resp Http500, $(%*{
          "error": "Failed to transfer license",
          "code": "TRANSFER_FAILED"
        })

      # Mark transfer as completed
      discard db.completeTransferRequest(transferToken, toUserId)

      resp Http200, $(%*{
        "status": "completed",
        "license_id": licenseId,
        "new_owner": toUserId,
        "message": "License transfer completed successfully"
      })

    except JsonParsingError:
      resp Http400, $(%*{
        "error": "Invalid JSON",
        "code": "INVALID_JSON"
      })
    except ValueError:
      resp Http401, $(%*{
        "error": "Invalid token",
        "code": "INVALID_TOKEN"
      })
    except Exception as e:
      resp Http500, $(%*{
        "error": e.msg,
        "code": "INTERNAL_ERROR"
      })

  # ===== Admin Login API =====

  post "/api/v1/admin/login":
    ## Admin login endpoint (separate from user login)
    try:
      let body = parseJson(request.body)
      let email = sanitizeInput(body["email"].getStr())
      let password = body["password"].getStr()

      # Get client IP for rate limiting
      var clientIp = request.ip
      if request.headers.hasKey("x-forwarded-for"):
        let fwdHeader = seq[string](request.headers["x-forwarded-for"])
        if fwdHeader.len > 0:
          clientIp = fwdHeader[0].split(",")[0].strip()

      # ✅ SECURITY: Check rate limit
      if not db.checkLoginAttempts(email, clientIp):
        resp Http429, $(%*{
          "success": false,
          "error": {
            "code": "RATE_LIMIT_EXCEEDED",
            "message": "Too many login attempts. Try again in 15 minutes."
          }
        })

      # Get user with role info
      let userOpt = db.getUserByEmailWithRole(email)
      if userOpt.isNone:
        db.recordLoginAttempt(email, clientIp, false)
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "INVALID_CREDENTIALS", "message": "Invalid email or password"}
        })

      let user = userOpt.get()
      let userId = user[0]
      let storedHash = user[2]
      let isActive = user[3]
      let role = user[4]
      let orgId = user[5]

      # Check if user is admin/superadmin
      if role notin ["admin", "superadmin"]:
        db.recordLoginAttempt(email, clientIp, false)
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "NOT_ADMIN", "message": "Admin access required"}
        })

      # Verify password
      if not verifyPassword(password, storedHash):
        db.recordLoginAttempt(email, clientIp, false)
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "INVALID_CREDENTIALS", "message": "Invalid email or password"}
        })

      # Check if user is active
      if isActive != "1":
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "USER_DISABLED", "message": "Account is disabled"}
        })

      # Record successful login
      db.recordLoginAttempt(email, clientIp, true)

      # Generate admin JWT token
      let adminToken = cryptoService.generateJWT(userId, email, plan = "admin", role = role, orgId = orgId)

      resp Http200, $(%*{
        "success": true,
        "data": {
          "user_id": userId,
          "email": email,
          "role": role,
          "org_id": orgId,
          "admin_token": adminToken
        },
        "timestamp": $now()
      })

    except JsonParsingError:
      resp Http400, $(%*{
        "success": false,
        "error": {"code": "INVALID_JSON", "message": "Invalid JSON body"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

  # ===== Organization Management API (Admin Only) =====

  post "/api/v1/admin/organizations":
    ## Create new organization (superadmin only)
    try:
      var adminToken = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          adminToken = headerVal[0]

      if adminToken == "":
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "MISSING_ADMIN_TOKEN", "message": "Admin authentication required"}
        })

      let claims = cryptoService.verifyJWT(adminToken)
      let role = claims.getOrDefault("role").getStr("user")
      if role != "superadmin":
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "SUPERADMIN_REQUIRED", "message": "Superadmin role required"}
        })

      let body = parseJson(request.body)
      let name = sanitizeInput(body["name"].getStr())
      let slug = sanitizeInput(body["slug"].getStr())
      let planType = body.getOrDefault("plan_type").getStr("free")
      let maxUsers = body.getOrDefault("max_users").getInt(5)
      let maxLicenses = body.getOrDefault("max_licenses").getInt(10)

      let orgId = "org-" & generateUUID()

      if not db.createOrganization(orgId, name, slug, planType, maxUsers, maxLicenses):
        resp Http400, $(%*{
          "success": false,
          "error": {"code": "CREATE_FAILED", "message": "Failed to create organization (slug may already exist)"}
        })

      resp Http201, $(%*{
        "success": true,
        "data": {
          "org_id": orgId,
          "name": name,
          "slug": slug,
          "plan_type": planType,
          "max_users": maxUsers,
          "max_licenses": maxLicenses
        },
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "success": false,
        "error": {"code": "INVALID_TOKEN", "message": "Invalid admin token"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

  get "/api/v1/admin/organizations":
    ## List all organizations (admin/superadmin)
    try:
      var adminToken = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          adminToken = headerVal[0]

      if adminToken == "":
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "MISSING_ADMIN_TOKEN", "message": "Admin authentication required"}
        })

      let claims = cryptoService.verifyJWT(adminToken)
      let role = claims.getOrDefault("role").getStr("user")
      if role notin ["admin", "superadmin"]:
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "ADMIN_REQUIRED", "message": "Admin role required"}
        })

      let orgs = db.getAllOrganizations(100)
      var orgsArray = newJArray()
      for org in orgs:
        let userCount = db.getOrganizationUserCount(org[0])
        let licenseCount = db.getOrganizationLicenseCount(org[0])
        orgsArray.add(%*{
          "org_id": org[0],
          "name": org[1],
          "slug": org[2],
          "plan_type": org[3],
          "max_users": parseInt(org[4]),
          "max_licenses": parseInt(org[5]),
          "is_active": org[6] == "1",
          "created_at": org[7],
          "current_users": userCount,
          "current_licenses": licenseCount
        })

      resp Http200, $(%*{
        "success": true,
        "data": {
          "organizations": orgsArray,
          "count": orgsArray.len
        },
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "success": false,
        "error": {"code": "INVALID_TOKEN", "message": "Invalid admin token"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

  get "/api/v1/admin/organizations/@orgId":
    ## Get organization details (admin/superadmin)
    try:
      var adminToken = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          adminToken = headerVal[0]

      if adminToken == "":
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "MISSING_ADMIN_TOKEN", "message": "Admin authentication required"}
        })

      let claims = cryptoService.verifyJWT(adminToken)
      let role = claims.getOrDefault("role").getStr("user")
      let adminOrgId = claims.getOrDefault("org_id").getStr("")

      # Admin can only see their own org, superadmin can see all
      if role == "admin" and adminOrgId != @"orgId":
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "ACCESS_DENIED", "message": "Cannot access other organization"}
        })

      if role notin ["admin", "superadmin"]:
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "ADMIN_REQUIRED", "message": "Admin role required"}
        })

      let orgOpt = db.getOrganizationById(@"orgId")
      if orgOpt.isNone:
        resp Http404, $(%*{
          "success": false,
          "error": {"code": "NOT_FOUND", "message": "Organization not found"}
        })

      let org = orgOpt.get()
      let stats = db.getSystemStatsByOrg(@"orgId")

      resp Http200, $(%*{
        "success": true,
        "data": {
          "org_id": org[0],
          "name": org[1],
          "slug": org[2],
          "plan_type": org[3],
          "max_users": parseInt(org[4]),
          "max_licenses": parseInt(org[5]),
          "is_active": org[6] == "1",
          "created_at": org[7],
          "settings": org[8],
          "stats": {
            "total_users": stats.totalUsers,
            "active_subscriptions": stats.activeSubscriptions,
            "active_licenses": stats.activeLicenses,
            "requests_today": stats.totalRequests
          }
        },
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "success": false,
        "error": {"code": "INVALID_TOKEN", "message": "Invalid admin token"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

  # ===== User Management API (Admin Only) =====

  post "/api/v1/admin/users":
    ## Create new user (admin/superadmin)
    try:
      var adminToken = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          adminToken = headerVal[0]

      if adminToken == "":
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "MISSING_ADMIN_TOKEN", "message": "Admin authentication required"}
        })

      let claims = cryptoService.verifyJWT(adminToken)
      let adminRole = claims.getOrDefault("role").getStr("user")
      let adminOrgId = claims.getOrDefault("org_id").getStr("")

      if adminRole notin ["admin", "superadmin"]:
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "ADMIN_REQUIRED", "message": "Admin role required"}
        })

      let body = parseJson(request.body)
      let email = sanitizeInput(body["email"].getStr())
      let password = body["password"].getStr()
      let newRole = body.getOrDefault("role").getStr("user")
      var orgId = body.getOrDefault("org_id").getStr("")

      # Admin can only create users in their org
      if adminRole == "admin":
        if newRole in ["admin", "superadmin"]:
          resp Http403, $(%*{
            "success": false,
            "error": {"code": "CANNOT_CREATE_ADMIN", "message": "Admin cannot create admin users"}
          })
        orgId = adminOrgId  # Force same org

      # Check organization limits
      if orgId != "":
        let orgOpt = db.getOrganizationById(orgId)
        if orgOpt.isSome:
          let maxUsers = parseInt(orgOpt.get()[4])
          let currentUsers = db.getOrganizationUserCount(orgId)
          if currentUsers >= maxUsers:
            resp Http400, $(%*{
              "success": false,
              "error": {"code": "USER_LIMIT_REACHED", "message": "Organization user limit reached"}
            })

      let userId = "user-" & generateUUID()
      let passwordHash = hashPassword(password)

      if not db.createUserWithRole(userId, email, passwordHash, newRole, orgId):
        resp Http400, $(%*{
          "success": false,
          "error": {"code": "CREATE_FAILED", "message": "Failed to create user (email may already exist)"}
        })

      resp Http201, $(%*{
        "success": true,
        "data": {
          "user_id": userId,
          "email": email,
          "role": newRole,
          "org_id": orgId
        },
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "success": false,
        "error": {"code": "INVALID_TOKEN", "message": "Invalid admin token"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

  get "/api/v1/admin/users":
    ## List users (admin sees own org, superadmin sees all)
    try:
      var adminToken = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          adminToken = headerVal[0]

      if adminToken == "":
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "MISSING_ADMIN_TOKEN", "message": "Admin authentication required"}
        })

      let claims = cryptoService.verifyJWT(adminToken)
      let role = claims.getOrDefault("role").getStr("user")
      let adminOrgId = claims.getOrDefault("org_id").getStr("")

      if role notin ["admin", "superadmin"]:
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "ADMIN_REQUIRED", "message": "Admin role required"}
        })

      var users: seq[Row]
      if role == "superadmin":
        users = db.getAllUsers(100)
      else:
        users = db.getUsersByOrganization(adminOrgId, 100)

      var usersArray = newJArray()
      for user in users:
        if role == "superadmin":
          usersArray.add(%*{
            "user_id": user[0],
            "email": user[1],
            "role": user[2],
            "is_active": user[3] == "1",
            "created_at": user[4],
            "last_login": user[5],
            "org_id": user[6],
            "org_name": user[7]
          })
        else:
          usersArray.add(%*{
            "user_id": user[0],
            "email": user[1],
            "role": user[2],
            "is_active": user[3] == "1",
            "created_at": user[4],
            "last_login": user[5]
          })

      resp Http200, $(%*{
        "success": true,
        "data": {
          "users": usersArray,
          "count": usersArray.len
        },
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "success": false,
        "error": {"code": "INVALID_TOKEN", "message": "Invalid admin token"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

  put "/api/v1/admin/users/@userId/role":
    ## Update user role (superadmin only)
    try:
      var adminToken = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          adminToken = headerVal[0]

      if adminToken == "":
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "MISSING_ADMIN_TOKEN", "message": "Admin authentication required"}
        })

      let claims = cryptoService.verifyJWT(adminToken)
      let role = claims.getOrDefault("role").getStr("user")

      if role != "superadmin":
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "SUPERADMIN_REQUIRED", "message": "Superadmin role required"}
        })

      let body = parseJson(request.body)
      let newRole = body["role"].getStr()

      if newRole notin ["user", "admin", "superadmin"]:
        resp Http400, $(%*{
          "success": false,
          "error": {"code": "INVALID_ROLE", "message": "Invalid role. Must be user, admin, or superadmin"}
        })

      if not db.updateUserRole(@"userId", newRole):
        resp Http400, $(%*{
          "success": false,
          "error": {"code": "UPDATE_FAILED", "message": "Failed to update role"}
        })

      resp Http200, $(%*{
        "success": true,
        "data": {
          "user_id": @"userId",
          "new_role": newRole
        },
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "success": false,
        "error": {"code": "INVALID_TOKEN", "message": "Invalid admin token"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

  delete "/api/v1/admin/users/@userId":
    ## Deactivate user (admin/superadmin)
    try:
      var adminToken = ""
      if request.headers.hasKey("x-admin-token"):
        let headerVal = seq[string](request.headers["x-admin-token"])
        if headerVal.len > 0:
          adminToken = headerVal[0]

      if adminToken == "":
        resp Http401, $(%*{
          "success": false,
          "error": {"code": "MISSING_ADMIN_TOKEN", "message": "Admin authentication required"}
        })

      let claims = cryptoService.verifyJWT(adminToken)
      let adminRole = claims.getOrDefault("role").getStr("user")
      let adminOrgId = claims.getOrDefault("org_id").getStr("")

      if adminRole notin ["admin", "superadmin"]:
        resp Http403, $(%*{
          "success": false,
          "error": {"code": "ADMIN_REQUIRED", "message": "Admin role required"}
        })

      # Check target user exists and org access
      let userOpt = db.getUserById(@"userId")
      if userOpt.isNone:
        resp Http404, $(%*{
          "success": false,
          "error": {"code": "NOT_FOUND", "message": "User not found"}
        })

      let targetUser = userOpt.get()
      let targetOrgId = targetUser[6]  # org_id column
      let targetRole = targetUser[4]   # role column

      # Admin can only deactivate users in their org
      if adminRole == "admin":
        if targetOrgId != adminOrgId:
          resp Http403, $(%*{
            "success": false,
            "error": {"code": "ACCESS_DENIED", "message": "Cannot access users in other organizations"}
          })
        # Admin cannot deactivate other admins
        if targetRole in ["admin", "superadmin"]:
          resp Http403, $(%*{
            "success": false,
            "error": {"code": "CANNOT_DEACTIVATE_ADMIN", "message": "Admin cannot deactivate admin users"}
          })

      if not db.deactivateUser(@"userId"):
        resp Http400, $(%*{
          "success": false,
          "error": {"code": "DEACTIVATE_FAILED", "message": "Failed to deactivate user"}
        })

      resp Http200, $(%*{
        "success": true,
        "data": {
          "user_id": @"userId",
          "status": "deactivated"
        },
        "timestamp": $now()
      })

    except ValueError:
      resp Http401, $(%*{
        "success": false,
        "error": {"code": "INVALID_TOKEN", "message": "Invalid admin token"}
      })
    except Exception as e:
      resp Http500, $(%*{
        "success": false,
        "error": {"code": "INTERNAL_ERROR", "message": e.msg}
      })

# ===== Graceful Shutdown =====

proc cleanup() =
  ## Cleanup resources before shutdown
  echo ""
  echo "🛑 Shutting down gracefully..."
  stdout.flushFile()

  # Close database connection
  try:
    echo "📦 Closing database connection..."
    stdout.flushFile()
    db.close()
    echo "✅ Database connection closed"
    stdout.flushFile()
  except Exception as e:
    echo "⚠️  Error closing database: " & e.msg
    stdout.flushFile()

  echo "✅ Cleanup completed"
  stdout.flushFile()

proc handleSignal(sig: cint) {.noconv.} =
  ## Signal handler for SIGTERM and SIGINT
  if isShuttingDown:
    echo ""
    echo "⚠️  Force shutdown requested, exiting immediately..."
    stdout.flushFile()
    quit(1)

  isShuttingDown = true
  echo ""
  echo "📡 Received shutdown signal (", sig, ")"
  stdout.flushFile()
  cleanup()
  quit(0)

proc setupSignalHandlers() =
  ## Setup signal handlers for graceful shutdown
  # Setup SIGINT handler (Ctrl+C)
  setControlCHook(proc() {.noconv.} =
    handleSignal(SIGINT)
  )

  # Note: SIGTERM handling requires platform-specific implementation
  # For production use with Docker/systemd, use SIGINT or implement
  # SIGTERM handling via external process manager

# Setup signal handlers
setupSignalHandlers()
echo "✅ Signal handlers configured (Ctrl+C for graceful shutdown)"
stdout.flushFile()

# ===== Server Initialization =====
# Initialization happens at module load time (see above before routes block)
