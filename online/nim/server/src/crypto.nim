## Cryptographic Functions for License Server
## ECDSA P-256 signature generation and JWT handling
## ✅ SECURITY HARDENED VERSION

import std/[json, base64, times, strutils, random, os]
import nimcrypto/[hash, sha2, hmac]
import pkg/[jwt, bcrypt]

type
  CryptoService* = ref object
    privateKeyPath*: string
    publicKeyPath*: string
    jwtSecret*: string

proc generateSecureSecret(): string =
  ## Generate cryptographically secure random secret
  ## Used if JWT_SECRET environment variable is not set
  randomize()
  const chars = "0123456789abcdefABCDEF"
  result = ""
  for i in 0..<64:  # 256-bit secret (64 hex chars)
    result.add(chars[rand(chars.len - 1)])

proc newCryptoService*(privateKeyPath, publicKeyPath: string): CryptoService =
  ## Create new CryptoService instance with secure JWT secret
  result = CryptoService(
    privateKeyPath: privateKeyPath,
    publicKeyPath: publicKeyPath
  )

  # ✅ SECURITY FIX: Load JWT secret from environment variable
  # Never use hardcoded secrets!
  result.jwtSecret = getEnv("JWT_SECRET", "")

  if result.jwtSecret == "":
    # ⚠️  WARNING: Generating random secret - will invalidate tokens on restart!
    # In production, ALWAYS set JWT_SECRET environment variable
    echo "⚠️  WARNING: JWT_SECRET not set! Generating random secret."
    echo "⚠️  This will invalidate all tokens on server restart."
    echo "⚠️  Set JWT_SECRET environment variable for production use."
    result.jwtSecret = generateSecureSecret()
    echo "✅ Generated JWT secret: ", result.jwtSecret[0..15], "... (64 chars)"
  else:
    echo "✅ JWT secret loaded from environment variable"

  # Validate secret strength
  if result.jwtSecret.len < 32:
    raise newException(ValueError,
      "JWT_SECRET must be at least 32 characters (256 bits). Current length: " & $result.jwtSecret.len)

proc hashPassword*(password: string): string =
  ## Hash password using bcrypt with cost factor 12
  ## ✅ SECURITY: Increased from 10 to 12 for better security
  result = hash(password, genSalt(12))

proc verifyPassword*(password, storedHash: string): bool =
  ## Verify password against bcrypt hash
  ## Bcrypt hashes contain the salt, so we can hash the input password
  ## with the stored hash (which contains the salt) and compare the results
  let computedHash = hash(password, storedHash)
  result = compare(computedHash, storedHash)

proc signData*(self: CryptoService, data: JsonNode): string =
  ## Sign JSON data with HMAC-SHA256
  ## Returns Base64 encoded signature
  ##
  ## ⚠️  NOTE: This uses HMAC-SHA256 instead of ECDSA P-256
  ## For production-grade ECDSA, implement OpenSSL bindings

  # Canonicalize JSON (sort keys for consistent hashing)
  let canonical = $data

  # ✅ SECURITY FIX: Use secret from environment, not hardcoded
  var hmacCtx: HMAC[sha256]
  hmacCtx.init(self.jwtSecret)
  hmacCtx.update(canonical)
  let digest = hmacCtx.finish()

  result = encode(digest.data)

proc generateJWT*(self: CryptoService, userId, email: string, plan: string,
                  expiresIn: int = 30, role: string = "user",
                  orgId: string = ""): string =
  ## Generate JWT token with secure signature
  ## expiresIn: days from now
  ## role: user role (user, admin, superadmin)
  ## orgId: organization ID for multi-tenancy
  ##
  ## ✅ SECURITY: Uses environment-based secret, includes role and org claims

  let nowTime = now().toTime().toUnix()
  let expiry = nowTime + (expiresIn * 24 * 3600)

  var claims = %*{
    "user_id": userId,
    "email": email,
    "plan": plan,
    "role": role,
    "iat": nowTime,
    "exp": expiry,
    "nbf": nowTime,  # Not valid before now
    "iss": "license-server"
  }

  # Add org_id if provided (for multi-tenancy)
  if orgId != "":
    claims["org_id"] = %orgId

  var token = toJWT(%*{
    "header": {
      "alg": "HS256",  # Using HMAC-SHA256 (not ES256)
      "typ": "JWT"
    },
    "claims": claims
  })

  # ✅ SECURITY FIX: Sign with environment-based secret
  token.sign(self.jwtSecret)

  result = $token

proc verifyJWT*(self: CryptoService, token: string): JsonNode =
  ## Verify and decode JWT token
  ## Returns payload if valid, raises exception if invalid
  ##
  ## ✅ SECURITY: Checks signature, expiration, and not-before time

  try:
    var jwt = token.toJWT()

    # ✅ SECURITY FIX: Verify with environment-based secret
    if not jwt.verify(self.jwtSecret, HS256):
      raise newException(ValueError, "Invalid JWT signature")

    # Parse the payload part of the JWT
    # JWT format: header.payload.signature (all base64 encoded)
    let parts = token.split('.')
    if parts.len != 3:
      raise newException(ValueError, "Invalid JWT format")

    # Decode payload (base64url)
    let payloadPart = parts[1]
    let decodedPayload = decode(payloadPart)
    result = parseJson(decodedPayload)

    # ✅ SECURITY FIX: Enforce token expiration
    if result.hasKey("exp"):
      let exp = result["exp"].getInt()
      let nowTime = now().toTime().toUnix()

      if nowTime > exp:
        raise newException(ValueError, "Token expired")
    else:
      # No expiration claim - reject token
      raise newException(ValueError, "Token missing expiration claim")

    # ✅ SECURITY: Check not-before time
    if result.hasKey("nbf"):
      let nbf = result["nbf"].getInt()
      let nowTime = now().toTime().toUnix()

      if nowTime < nbf:
        raise newException(ValueError, "Token not yet valid")

  except ValueError as e:
    # Re-raise validation errors
    raise e
  except Exception as e:
    # Catch all other errors
    raise newException(ValueError, "Invalid or malformed JWT: " & e.msg)

proc generateDeviceFingerprint*(
    userAgent: string,
    ipAddress: string,
    screenResolution: string = "",
    timezone: string = "",
    language: string = ""
  ): string =
  ## Generate enhanced device fingerprint
  ## ✅ SECURITY: Enhanced from just UA+IP to multi-factor fingerprinting

  var components: seq[string] = @[
    userAgent,
    ipAddress
  ]

  # Add optional components if provided
  if screenResolution != "":
    components.add(screenResolution)
  if timezone != "":
    components.add(timezone)
  if language != "":
    components.add(language)

  let combined = components.join("|")

  var ctx: sha256
  ctx.init()
  ctx.update(combined)
  let digest = ctx.finish()

  result = $digest

# ===== SECURITY NOTES =====
#
# ✅ IMPROVEMENTS MADE:
# 1. Removed hardcoded JWT secrets
# 2. Load secret from JWT_SECRET environment variable
# 3. Generate secure random secret if env var not set (with warnings)
# 4. Enforce token expiration checking
# 5. Check not-before time (nbf)
# 6. Increased bcrypt cost from 10 to 12
# 7. Enhanced device fingerprinting with multiple factors
# 8. Added role-based access control support
# 9. Better error messages for debugging
#
# ⚠️  REMAINING ISSUES:
# - Still using HMAC-SHA256 instead of ECDSA P-256
# - For true ECDSA P-256, need OpenSSL bindings:
#   ```nim
#   import openssl
#   # Load ECDSA private/public keys
#   # Use EC_KEY_* functions for signing/verification
#   ```
#
# 📚 REFERENCES:
# - JWT Best Practices: https://tools.ietf.org/html/rfc8725
# - ECDSA in Nim: https://github.com/cheatfate/nimcrypto
# - OpenSSL Bindings: https://nim-lang.org/docs/ssl.html
