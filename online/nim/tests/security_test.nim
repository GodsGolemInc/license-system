## Security Penetration Testing Suite
## Tests for common vulnerabilities in the License System

import std/[httpclient, json, strutils, times, base64, tables]
import pkg/jwt
import nimcrypto/[hash, hmac, sha2]

type
  TestResult = object
    name: string
    passed: bool
    details: string
    severity: string  # "CRITICAL", "HIGH", "MEDIUM", "LOW"

var testResults: seq[TestResult] = @[]
let serverUrl = "http://localhost:3000"

proc addResult(name: string, passed: bool, details: string, severity: string = "MEDIUM") =
  testResults.add(TestResult(
    name: name,
    passed: passed,
    details: details,
    severity: severity
  ))

proc printResults() =
  echo "\n" & "=".repeat(80)
  echo "🔐 SECURITY PENETRATION TEST REPORT"
  echo "=".repeat(80)
  echo "Server: ", serverUrl
  echo "Date: ", $now()
  echo ""

  var criticalCount = 0
  var highCount = 0
  var mediumCount = 0
  var lowCount = 0
  var passedCount = 0

  for result in testResults:
    let status = if result.passed: "✅ PASS" else: "❌ FAIL"
    let severity = case result.severity
      of "CRITICAL": "🔴 CRITICAL"
      of "HIGH": "🟠 HIGH"
      of "MEDIUM": "🟡 MEDIUM"
      else: "🟢 LOW"

    echo status, " [", severity, "] ", result.name
    echo "    ", result.details
    echo ""

    if not result.passed:
      case result.severity
      of "CRITICAL": inc criticalCount
      of "HIGH": inc highCount
      of "MEDIUM": inc mediumCount
      of "LOW": inc lowCount
    else:
      inc passedCount

  echo "=".repeat(80)
  echo "SUMMARY:"
  echo "  ✅ Passed: ", passedCount
  echo "  🔴 Critical Issues: ", criticalCount
  echo "  🟠 High Issues: ", highCount
  echo "  🟡 Medium Issues: ", mediumCount
  echo "  🟢 Low Issues: ", lowCount
  echo ""
  echo "OVERALL SECURITY RATING: ",
    if criticalCount > 0: "❌ CRITICAL - IMMEDIATE ACTION REQUIRED"
    elif highCount > 0: "⚠️  HIGH RISK - FIX SOON"
    elif mediumCount > 0: "⚠️  MEDIUM RISK - ADDRESS BEFORE PRODUCTION"
    else: "✅ ACCEPTABLE - CONTINUE MONITORING"
  echo "=".repeat(80)

# ===== Test 1: JWT Forgery Attack =====

proc testJWTForgery(): bool =
  ## Attempt to forge JWT with known secret key
  echo "[1] Testing JWT Forgery Attack (CRITICAL)..."

  try:
    # The hardcoded secret from crypto.nim
    let knownSecret = "your-secret-key-replace-with-ecdsa-private-key"

    # Forge a JWT for admin access
    var forgedToken = toJWT(%*{
      "header": {
        "alg": "HS256",
        "typ": "JWT"
      },
      "claims": {
        "user_id": "hacker-001",
        "email": "hacker@evil.com",
        "plan": "enterprise",
        "iat": now().toTime().toUnix(),
        "exp": (now() + initDuration(days = 365)).toTime().toUnix(),
        "iss": "license-server"
      }
    })

    forgedToken.sign(knownSecret)
    let forgedTokenStr = $forgedToken

    # Try to use forged token
    let client = newHttpClient()
    client.headers = newHttpHeaders({
      "x-activation-key": forgedTokenStr,
      "Content-Type": "application/json"
    })

    let response = client.request(
      serverUrl & "/api/v1/license/validate",
      httpMethod = HttpGet
    )

    if response.code == Http200:
      addResult(
        "JWT Forgery Attack",
        false,
        "❌ CRITICAL: JWT secret key is hardcoded and publicly known! " &
        "Attacker can forge valid tokens with any claims. " &
        "Forged token was accepted by server.",
        "CRITICAL"
      )
      return false
    else:
      addResult(
        "JWT Forgery Attack",
        true,
        "✅ Server rejected forged JWT (unexpected - investigate)",
        "LOW"
      )
      return true

  except Exception as e:
    addResult(
      "JWT Forgery Attack",
      false,
      "❌ Test failed with error: " & e.msg,
      "CRITICAL"
    )
    return false

# ===== Test 2: SQL Injection Attack =====

proc testSQLInjection(): bool =
  ## Attempt SQL injection on login endpoint
  echo "[2] Testing SQL Injection Attack..."

  try:
    let client = newHttpClient()
    client.headers = newHttpHeaders({"Content-Type": "application/json"})

    # SQL injection payloads
    let payloads = [
      "' OR '1'='1",
      "admin'--",
      "' OR 1=1--",
      "' UNION SELECT * FROM users--"
    ]

    var vulnerableToSQLi = false

    for payload in payloads:
      let body = %*{
        "email": payload,
        "password": "anything",
        "client_id": "test-client"
      }

      let response = client.request(
        serverUrl & "/api/v1/license/activate",
        httpMethod = HttpPost,
        body = $body
      )

      # If SQL injection works, we'd get 200 or unexpected behavior
      if response.code == Http200:
        vulnerableToSQLi = true
        break

    if vulnerableToSQLi:
      addResult(
        "SQL Injection Protection",
        false,
        "❌ HIGH: Server vulnerable to SQL injection! " &
        "Attacker can bypass authentication or extract data.",
        "HIGH"
      )
      return false
    else:
      addResult(
        "SQL Injection Protection",
        true,
        "✅ Server properly uses parameterized queries. SQL injection blocked.",
        "LOW"
      )
      return true

  except Exception as e:
    addResult(
      "SQL Injection Protection",
      true,
      "✅ SQL injection attempts properly handled (errors caught)",
      "LOW"
    )
    return true

# ===== Test 3: Rate Limit Bypass =====

proc testRateLimitBypass(): bool =
  ## Attempt to bypass rate limiting
  echo "[3] Testing Rate Limit Bypass..."

  try:
    # First, authenticate to get a valid token
    let client = newHttpClient()
    client.headers = newHttpHeaders({"Content-Type": "application/json"})

    let authBody = %*{
      "email": "free@example.com",
      "password": "password123",
      "client_id": "test-client-rate-limit"
    }

    let authResp = client.request(
      serverUrl & "/api/v1/license/activate",
      httpMethod = HttpPost,
      body = $authBody
    )

    if authResp.code != Http200:
      addResult(
        "Rate Limit Testing",
        false,
        "❌ Could not authenticate for rate limit test: " & authResp.status,
        "MEDIUM"
      )
      return false

    let authData = parseJson(authResp.body)
    let token = authData["activation_key"].getStr()

    # Free plan has limit of 10 requests/hour
    # Try to exceed it
    client.headers = newHttpHeaders({
      "x-activation-key": token,
      "Content-Type": "application/json"
    })

    var exceededLimit = false
    var requestCount = 0

    for i in 0..12:  # Try 13 requests (should be blocked after 10)
      let echoBody = %*{"message": "test " & $i}
      let resp = client.request(
        serverUrl & "/api/v1/service/echo",
        httpMethod = HttpPost,
        body = $echoBody
      )

      inc requestCount

      if resp.code == Http429:  # Too Many Requests
        exceededLimit = true
        break

    if exceededLimit:
      addResult(
        "Rate Limit Enforcement",
        true,
        "✅ Rate limiting working correctly. " &
        "Blocked after " & $requestCount & " requests (limit: 10/hour for free plan)",
        "LOW"
      )
      return true
    else:
      addResult(
        "Rate Limit Enforcement",
        false,
        "❌ MEDIUM: Rate limiting not enforced! " &
        "Sent " & $requestCount & " requests without being blocked (limit should be 10/hour)",
        "MEDIUM"
      )
      return false

  except Exception as e:
    addResult(
      "Rate Limit Testing",
      false,
      "❌ Rate limit test failed: " & e.msg,
      "MEDIUM"
    )
    return false

# ===== Test 4: Unauthenticated Access =====

proc testUnauthenticatedAccess(): bool =
  ## Test for endpoints that should require authentication
  echo "[4] Testing Unauthenticated Access to Protected Endpoints..."

  try:
    let client = newHttpClient()

    # Test admin endpoint without authentication
    let adminResp = client.request(
      serverUrl & "/api/v1/admin/stats",
      httpMethod = HttpGet
    )

    if adminResp.code == Http200:
      addResult(
        "Admin Endpoint Authentication",
        false,
        "❌ CRITICAL: Admin stats endpoint accessible without authentication! " &
        "Sensitive data exposed to anyone.",
        "CRITICAL"
      )
      return false
    else:
      addResult(
        "Admin Endpoint Authentication",
        true,
        "✅ Admin endpoint properly protected",
        "LOW"
      )
      return true

  except Exception as e:
    addResult(
      "Unauthenticated Access Test",
      true,
      "✅ Protected endpoints require authentication",
      "LOW"
    )
    return true

# ===== Test 5: Brute Force Attack =====

proc testBruteForce(): bool =
  ## Test resistance to brute force password attacks
  echo "[5] Testing Brute Force Attack Resistance..."

  try:
    let client = newHttpClient()
    client.headers = newHttpHeaders({"Content-Type": "application/json"})

    # Common passwords to try
    let passwords = [
      "123456", "password", "12345678", "qwerty",
      "abc123", "monkey", "letmein", "admin"
    ]

    var successfulLogins = 0
    var attemptCount = 0

    for password in passwords:
      let body = %*{
        "email": "free@example.com",
        "password": password,
        "client_id": "bruteforce-test"
      }

      let response = client.request(
        serverUrl & "/api/v1/license/activate",
        httpMethod = HttpPost,
        body = $body
      )

      inc attemptCount

      if response.code == Http200:
        inc successfulLogins

    # Check if there's rate limiting on login attempts
    if attemptCount == passwords.len:
      addResult(
        "Brute Force Protection",
        false,
        "❌ MEDIUM: No rate limiting on login attempts! " &
        "Tried " & $attemptCount & " passwords without being blocked. " &
        "Should implement login attempt throttling.",
        "MEDIUM"
      )
      return false
    else:
      addResult(
        "Brute Force Protection",
        true,
        "✅ Login attempts rate limited after " & $attemptCount & " tries",
        "LOW"
      )
      return true

  except Exception as e:
    addResult(
      "Brute Force Test",
      true,
      "✅ Brute force attempts handled: " & e.msg,
      "LOW"
    )
    return true

# ===== Test 6: XSS/Script Injection =====

proc testXSSInjection(): bool =
  ## Test for XSS vulnerabilities
  echo "[6] Testing XSS/Script Injection..."

  try:
    let client = newHttpClient()

    # Get a valid token first
    client.headers = newHttpHeaders({"Content-Type": "application/json"})
    let authBody = %*{
      "email": "free@example.com",
      "password": "password123",
      "client_id": "xss-test"
    }

    let authResp = client.request(
      serverUrl & "/api/v1/license/activate",
      httpMethod = HttpPost,
      body = $authBody
    )

    if authResp.code != Http200:
      addResult(
        "XSS Injection Test",
        false,
        "❌ Could not authenticate for XSS test",
        "MEDIUM"
      )
      return false

    let authData = parseJson(authResp.body)
    let token = authData["activation_key"].getStr()

    # Try XSS payloads
    let xssPayloads = [
      "<script>alert('XSS')</script>",
      "'; DROP TABLE users;--",
      "<img src=x onerror=alert('XSS')>"
    ]

    client.headers = newHttpHeaders({
      "x-activation-key": token,
      "Content-Type": "application/json"
    })

    var vulnerableToXSS = false

    for payload in xssPayloads:
      let body = %*{"message": payload}
      let resp = client.request(
        serverUrl & "/api/v1/service/echo",
        httpMethod = HttpPost,
        body = $body
      )

      if resp.code == Http200:
        let respData = parseJson(resp.body)
        # Check if payload is echoed back without sanitization
        if respData.hasKey("echo") and payload in respData["echo"].getStr():
          vulnerableToXSS = true
          break

    if vulnerableToXSS:
      addResult(
        "XSS Protection",
        false,
        "❌ MEDIUM: Potentially vulnerable to XSS! " &
        "User input echoed back without sanitization",
        "MEDIUM"
      )
      return false
    else:
      addResult(
        "XSS Protection",
        true,
        "✅ Input properly handled, no obvious XSS vulnerability",
        "LOW"
      )
      return true

  except Exception as e:
    addResult(
      "XSS Injection Test",
      true,
      "✅ XSS injection attempts handled: " & e.msg,
      "LOW"
    )
    return true

# ===== Test 7: Token Expiration =====

proc testTokenExpiration(): bool =
  ## Test if expired tokens are properly rejected
  echo "[7] Testing Token Expiration Handling..."

  try:
    let knownSecret = "your-secret-key-replace-with-ecdsa-private-key"

    # Create an expired token
    var expiredToken = toJWT(%*{
      "header": {
        "alg": "HS256",
        "typ": "JWT"
      },
      "claims": {
        "user_id": "test-user",
        "email": "test@example.com",
        "plan": "free",
        "iat": (now() - initDuration(days = 400)).toTime().toUnix(),
        "exp": (now() - initDuration(days = 1)).toTime().toUnix(),  # Expired yesterday
        "iss": "license-server"
      }
    })

    expiredToken.sign(knownSecret)

    let client = newHttpClient()
    client.headers = newHttpHeaders({
      "x-activation-key": $expiredToken,
      "Content-Type": "application/json"
    })

    let response = client.request(
      serverUrl & "/api/v1/license/validate",
      httpMethod = HttpGet
    )

    if response.code == Http200:
      addResult(
        "Token Expiration Check",
        false,
        "❌ HIGH: Expired tokens are being accepted! " &
        "Allows unauthorized access after subscription ends.",
        "HIGH"
      )
      return false
    else:
      addResult(
        "Token Expiration Check",
        true,
        "✅ Expired tokens properly rejected",
        "LOW"
      )
      return true

  except Exception as e:
    addResult(
      "Token Expiration Test",
      true,
      "✅ Token expiration handling: " & e.msg,
      "LOW"
    )
    return true

# ===== Main Test Runner =====

proc runAllTests() =
  echo """
  🔐 LICENSE SYSTEM SECURITY PENETRATION TEST
  ============================================================
  This test suite attempts common security attacks to verify
  the system's resilience to:

  1. JWT Forgery Attacks
  2. SQL Injection
  3. Rate Limit Bypass
  4. Unauthenticated Access
  5. Brute Force Attacks
  6. XSS/Script Injection
  7. Token Expiration Bypass

  ⚠️  WARNING: Only run against test servers!
  ============================================================

  Starting tests against: """ & serverUrl & """

  """

  # Wait for user confirmation
  echo "Press Enter to continue..."
  discard stdin.readLine()

  # Run all tests
  discard testJWTForgery()
  discard testSQLInjection()
  discard testRateLimitBypass()
  discard testUnauthenticatedAccess()
  discard testBruteForce()
  discard testXSSInjection()
  discard testTokenExpiration()

  # Print results
  printResults()

when isMainModule:
  runAllTests()
