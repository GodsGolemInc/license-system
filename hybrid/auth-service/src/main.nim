## Auth Service - Main Server
## High-performance authentication service for license system

import std/[strutils, os, json, times]
import jester
import auth, crypto, database
import ../../shared/types/types

# Configuration
const VERSION = "1.0.0"
let PORT = getEnv("AUTH_SERVICE_PORT", "3001").parseInt
let JWT_SECRET = getEnv("JWT_SECRET", "")
let DB_PATH = getEnv("DB_PATH", "../shared/database/license_system.db")
let PRIVATE_KEY_PATH = getEnv("ECDSA_PRIVATE_KEY_PATH", "../keys/private_key.pem")
let PUBLIC_KEY_PATH = getEnv("ECDSA_PUBLIC_KEY_PATH", "../keys/public_key.pem")
let SERVICE_SECRET = getEnv("SERVICE_SECRET", "shared-secret-between-services")

# Validate configuration
if JWT_SECRET.len < 32:
  echo "❌ ERROR: JWT_SECRET must be at least 32 characters long"
  quit(1)

# Initialize services
echo "🚀 Auth Service Starting"
echo "============================================================"
echo "📍 Port: ", PORT
echo "🔐 JWT Secret: ", JWT_SECRET[0..7], "..." # Show only first 8 chars
echo "📊 Database: ", DB_PATH
echo "🔑 Private Key: ", PRIVATE_KEY_PATH
echo "🌐 Environment: ", getEnv("NODE_ENV", "development")
echo "============================================================"

# Initialize database
var db = newDatabase(DB_PATH)
db.initTables()
db.seedDemoAccounts()

# Initialize crypto service
var cryptoService = newCryptoService(JWT_SECRET, PRIVATE_KEY_PATH, PUBLIC_KEY_PATH)

# Initialize auth service
var authService = newAuthService(db, cryptoService)

# Jester routes
routes:
  # Health check endpoint
  get "/health":
    let response = %* {
      "service": "auth-service",
      "status": "healthy",
      "version": VERSION,
      "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'"),
      "uptime": 0  # TODO: Track actual uptime
    }
    resp Http200, {"Content-Type": "application/json"}, $response

  # License activation endpoint
  post "/api/v1/license/activate":
    try:
      let body = parseJson(request.body)

      # Validate required fields
      if not body.hasKey("email") or not body.hasKey("password") or not body.hasKey("client_id"):
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": "INVALID_REQUEST",
            "message": "Missing required fields: email, password, client_id"
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }
        resp Http400, {"Content-Type": "application/json"}, $errorResponse

      let email = body["email"].getStr
      let password = body["password"].getStr
      let clientId = body["client_id"].getStr
      let ipAddress = request.ip
      let userAgent = request.headers.getOrDefault("User-Agent")

      # Authenticate and activate license
      let result = authService.activateLicense(email, password, clientId, ipAddress, userAgent)

      if result.success:
        let response = %* {
          "success": true,
          "data": {
            "status": "activated",
            "license_id": result.licenseId,
            "activation_key": result.activationKey,
            "plan_type": $result.planType,
            "expires_at": result.expiresAt,
            "signature": result.signature
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }
        resp Http200, {"Content-Type": "application/json"}, $response
      else:
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": result.errorCode,
            "message": result.errorMessage
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }

        # Determine HTTP status code based on error
        let statusCode = case result.errorCode
          of "INVALID_CREDENTIALS": Http401
          of "ACCOUNT_LOCKED": Http423
          of "RATE_LIMIT_EXCEEDED": Http429
          else: Http400

        resp statusCode, {"Content-Type": "application/json"}, $errorResponse

    except JsonParsingError:
      let errorResponse = %* {
        "success": false,
        "error": {
          "code": "INVALID_JSON",
          "message": "Invalid JSON in request body"
        },
        "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
      }
      resp Http400, {"Content-Type": "application/json"}, $errorResponse

    except Exception as e:
      echo "❌ Error in /api/v1/license/activate: ", e.msg
      let errorResponse = %* {
        "success": false,
        "error": {
          "code": "INTERNAL_ERROR",
          "message": "Internal server error"
        },
        "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
      }
      resp Http500, {"Content-Type": "application/json"}, $errorResponse

  # License validation endpoint
  get "/api/v1/license/validate":
    try:
      let activationKey = request.headers.getOrDefault("X-Activation-Key")

      if activationKey == "":
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": "MISSING_ACTIVATION_KEY",
            "message": "X-Activation-Key header is required"
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }
        resp Http400, {"Content-Type": "application/json"}, $errorResponse

      # Validate license
      let result = authService.validateLicense(activationKey)

      if result.success:
        let response = %* {
          "success": true,
          "data": {
            "status": $result.status,
            "premium": result.premium,
            "plan_type": $result.planType,
            "limits": {
              "maxRequestsPerHour": result.limits.maxRequestsPerHour,
              "maxMessageLength": result.limits.maxMessageLength
            },
            "features": {
              "advancedEcho": result.features.advancedEcho,
              "bulkOperations": result.features.bulkOperations,
              "prioritySupport": result.features.prioritySupport,
              "customIntegrations": result.features.customIntegrations,
              "analytics": result.features.analytics
            },
            "signature": result.signature
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }
        resp Http200, {"Content-Type": "application/json"}, $response
      else:
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": result.errorCode,
            "message": result.errorMessage
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }
        resp Http401, {"Content-Type": "application/json"}, $errorResponse

    except Exception as e:
      echo "❌ Error in /api/v1/license/validate: ", e.msg
      let errorResponse = %* {
        "success": false,
        "error": {
          "code": "INTERNAL_ERROR",
          "message": "Internal server error"
        },
        "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
      }
      resp Http500, {"Content-Type": "application/json"}, $errorResponse

  # Echo service endpoint (demo)
  post "/api/v1/service/echo":
    try:
      let body = parseJson(request.body)

      if not body.hasKey("message"):
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": "INVALID_REQUEST",
            "message": "Missing required field: message"
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }
        resp Http400, {"Content-Type": "application/json"}, $errorResponse

      let message = body["message"].getStr
      let activationKey = request.headers.getOrDefault("X-Activation-Key")

      # Determine plan type from activation key (if provided)
      var planType = ptFree
      var echoMessage = message

      if activationKey != "":
        # Validate and get plan type
        let validationResult = authService.validateLicense(activationKey)
        if validationResult.success:
          planType = validationResult.planType

          # Apply plan-specific transformations
          case planType
          of ptPremiumMonthly:
            echoMessage = "[PREMIUM] " & message.toUpperAscii()
          of ptEnterpriseMonthly:
            echoMessage = "[ENTERPRISE] " & message.toUpperAscii() & " [PRIORITY]"
          else:
            echoMessage = message

      # Check message length limit
      let maxLength = case planType
        of ptFree: 100
        of ptPremiumMonthly: 10000
        of ptEnterpriseMonthly: 1000000

      if message.len > maxLength:
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": "MESSAGE_TOO_LONG",
            "message": "Message exceeds maximum length for " & $planType & " plan",
            "details": {
              "messageLength": message.len,
              "maxLength": maxLength
            }
          },
          "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
        }
        resp Http400, {"Content-Type": "application/json"}, $errorResponse

      # Generate signature
      let signature = cryptoService.signData(echoMessage)

      let response = %* {
        "success": true,
        "data": {
          "echo": echoMessage,
          "plan": $planType,
          "signature": signature
        },
        "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
      }
      resp Http200, {"Content-Type": "application/json"}, $response

    except JsonParsingError:
      let errorResponse = %* {
        "success": false,
        "error": {
          "code": "INVALID_JSON",
          "message": "Invalid JSON in request body"
        },
        "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
      }
      resp Http400, {"Content-Type": "application/json"}, $errorResponse

    except Exception as e:
      echo "❌ Error in /api/v1/service/echo: ", e.msg
      let errorResponse = %* {
        "success": false,
        "error": {
          "code": "INTERNAL_ERROR",
          "message": "Internal server error"
        },
        "timestamp": now().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
      }
      resp Http500, {"Content-Type": "application/json"}, $errorResponse

  # Inter-service endpoint: Verify JWT (for API Gateway)
  post "/internal/verify-jwt":
    try:
      # Verify service secret
      let serviceSecret = request.headers.getOrDefault("X-Service-Secret")
      if serviceSecret != SERVICE_SECRET:
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": "UNAUTHORIZED",
            "message": "Invalid service secret"
          }
        }
        resp Http403, {"Content-Type": "application/json"}, $errorResponse

      let body = parseJson(request.body)
      if not body.hasKey("token"):
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": "INVALID_REQUEST",
            "message": "Missing required field: token"
          }
        }
        resp Http400, {"Content-Type": "application/json"}, $errorResponse

      let token = body["token"].getStr
      let payload = cryptoService.verifyJWT(token)

      if payload.isSome:
        let p = payload.get
        let response = %* {
          "success": true,
          "data": {
            "userId": p.userId,
            "email": p.email,
            "plan": $p.plan,
            "iat": p.iat,
            "exp": p.exp
          }
        }
        resp Http200, {"Content-Type": "application/json"}, $response
      else:
        let errorResponse = %* {
          "success": false,
          "error": {
            "code": "INVALID_TOKEN",
            "message": "Invalid or expired JWT token"
          }
        }
        resp Http401, {"Content-Type": "application/json"}, $errorResponse

    except Exception as e:
      echo "❌ Error in /internal/verify-jwt: ", e.msg
      let errorResponse = %* {
        "success": false,
        "error": {
          "code": "INTERNAL_ERROR",
          "message": "Internal server error"
        }
      }
      resp Http500, {"Content-Type": "application/json"}, $errorResponse

# Start server
echo ""
echo "✅ Auth Service ready!"
echo "📍 Listening on http://0.0.0.0:", PORT
echo ""

# Run server
runForever()
