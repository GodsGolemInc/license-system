## BDD Tests for Crypto Module
## Tests password hashing, JWT generation/verification, device fingerprinting
## Following t-wada's TDD methodology

import std/[unittest, json, os, times, strutils]
import ../src/crypto

# Set test JWT secret before any tests
putEnv("JWT_SECRET", "test-secret-key-for-development-minimum-32-characters-long")

suite "Crypto Module - CryptoService initialization":
  test "should create service with paths":
    let service = newCryptoService("private.pem", "public.pem")
    check(service.privateKeyPath == "private.pem")
    check(service.publicKeyPath == "public.pem")

  test "should load JWT secret from environment":
    let service = newCryptoService("", "")
    check(service.jwtSecret != "")
    check(service.jwtSecret.len > 31)

suite "Crypto Module - Password Hashing":
  test "should hash password to different value":
    let password = "mySecurePassword123"
    let hashed = hashPassword(password)
    check(hashed != password)

  test "should generate bcrypt hash format":
    let hashed = hashPassword("test")
    check(hashed.startsWith("$2"))

  test "should generate hash of correct length":
    let hashed = hashPassword("test")
    check(hashed.len == 60)

  test "should generate different hashes for same password":
    let password = "samePassword"
    let hash1 = hashPassword(password)
    let hash2 = hashPassword(password)
    check(hash1 != hash2)

suite "Crypto Module - Password Verification":
  test "should verify correct password":
    let password = "correctPassword"
    let hashed = hashPassword(password)
    check(verifyPassword(password, hashed) == true)

  test "should reject wrong password":
    let hashed = hashPassword("correctPassword")
    check(verifyPassword("wrongPassword", hashed) == false)

  test "should be case sensitive":
    let hashed = hashPassword("Password")
    check(verifyPassword("password", hashed) == false)

  test "should handle empty password":
    let hashed = hashPassword("")
    check(verifyPassword("", hashed) == true)

  test "should handle special characters":
    let password = "p@$$w0rd!#$%^&*()"
    let hashed = hashPassword(password)
    check(verifyPassword(password, hashed) == true)

  test "should handle unicode characters":
    let password = "パスワード日本語"
    let hashed = hashPassword(password)
    check(verifyPassword(password, hashed) == true)

suite "Crypto Module - JWT Generation":
  test "should generate valid JWT format":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let parts = token.split('.')
    check(parts.len == 3)

  test "should include user claims":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "premium")
    let payload = service.verifyJWT(token)
    check(payload["user_id"].getStr() == "user-123")
    check(payload["email"].getStr() == "test@example.com")
    check(payload["plan"].getStr() == "premium")

  test "should include default role as user":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let payload = service.verifyJWT(token)
    check(payload["role"].getStr() == "user")

  test "should include custom role":
    let service = newCryptoService("", "")
    let token = service.generateJWT("admin-1", "admin@example.com", "enterprise", role = "admin")
    let payload = service.verifyJWT(token)
    check(payload["role"].getStr() == "admin")

  test "should include org_id when provided":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-1", "test@example.com", "free", orgId = "org-123")
    let payload = service.verifyJWT(token)
    check(payload["org_id"].getStr() == "org-123")

  test "should not include org_id when empty":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-1", "test@example.com", "free")
    let payload = service.verifyJWT(token)
    check(not payload.hasKey("org_id"))

  test "should include expiration claim":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let payload = service.verifyJWT(token)
    check(payload.hasKey("exp"))

  test "should include issued-at claim":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let payload = service.verifyJWT(token)
    check(payload.hasKey("iat"))

  test "should include not-before claim":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let payload = service.verifyJWT(token)
    check(payload.hasKey("nbf"))

  test "should include issuer claim":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let payload = service.verifyJWT(token)
    check(payload["iss"].getStr() == "license-server")

  test "should set expiration based on expiresIn":
    let service = newCryptoService("", "")
    let expiresInDays = 7
    let token = service.generateJWT("user-123", "test@example.com", "free", expiresIn = expiresInDays)
    let payload = service.verifyJWT(token)
    let iat = payload["iat"].getInt()
    let exp = payload["exp"].getInt()
    let expectedExpiry = expiresInDays * 24 * 3600
    check(exp - iat == expectedExpiry)

suite "Crypto Module - JWT Verification":
  test "should verify valid token":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let payload = service.verifyJWT(token)
    check(payload["user_id"].getStr() == "user-123")

  test "should reject tampered token":
    let service = newCryptoService("", "")
    let token = service.generateJWT("user-123", "test@example.com", "free")
    let tamperedToken = token & "tampered"
    expect ValueError:
      discard service.verifyJWT(tamperedToken)

  test "should reject malformed token":
    let service = newCryptoService("", "")
    expect ValueError:
      discard service.verifyJWT("not.a.valid.token")

suite "Crypto Module - Data Signing":
  test "should sign JSON data":
    let service = newCryptoService("", "")
    let data = %*{"key": "value", "number": 42}
    let signature = service.signData(data)
    check(signature.len > 0)

  test "should produce consistent signature for same data":
    let service = newCryptoService("", "")
    let data = %*{"key": "value"}
    let sig1 = service.signData(data)
    let sig2 = service.signData(data)
    check(sig1 == sig2)

  test "should produce different signature for different data":
    let service = newCryptoService("", "")
    let data1 = %*{"key": "value1"}
    let data2 = %*{"key": "value2"}
    let sig1 = service.signData(data1)
    let sig2 = service.signData(data2)
    check(sig1 != sig2)

suite "Crypto Module - Device Fingerprint Generation":
  test "should generate fingerprint from user agent and IP":
    let fingerprint = generateDeviceFingerprint(
      "Mozilla/5.0 Chrome/100.0",
      "192.168.1.1"
    )
    check(fingerprint.len > 0)

  test "should include optional screen resolution":
    let fp1 = generateDeviceFingerprint("UA", "IP")
    let fp2 = generateDeviceFingerprint("UA", "IP", screenResolution = "1920x1080")
    check(fp1 != fp2)

  test "should include optional timezone":
    let fp1 = generateDeviceFingerprint("UA", "IP")
    let fp2 = generateDeviceFingerprint("UA", "IP", timezone = "Asia/Tokyo")
    check(fp1 != fp2)

  test "should include optional language":
    let fp1 = generateDeviceFingerprint("UA", "IP")
    let fp2 = generateDeviceFingerprint("UA", "IP", language = "ja-JP")
    check(fp1 != fp2)

  test "should be consistent for same inputs":
    let fp1 = generateDeviceFingerprint(
      "Mozilla/5.0",
      "192.168.1.1",
      "1920x1080",
      "UTC",
      "en-US"
    )
    let fp2 = generateDeviceFingerprint(
      "Mozilla/5.0",
      "192.168.1.1",
      "1920x1080",
      "UTC",
      "en-US"
    )
    check(fp1 == fp2)

  test "should differ for different user agents":
    let fp1 = generateDeviceFingerprint("Chrome", "192.168.1.1")
    let fp2 = generateDeviceFingerprint("Firefox", "192.168.1.1")
    check(fp1 != fp2)

  test "should differ for different IPs":
    let fp1 = generateDeviceFingerprint("Chrome", "192.168.1.1")
    let fp2 = generateDeviceFingerprint("Chrome", "192.168.1.2")
    check(fp1 != fp2)
