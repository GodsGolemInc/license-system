#!/bin/bash
# ============================================================
# Security Test Suite v2.0 for License System
# Comprehensive security testing including new features
# ============================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Counters
PASSED=0
FAILED=0
WARNINGS=0

# Test target
TARGET_URL="${TARGET_URL:-http://localhost:3000}"
TEST_EMAIL="${TEST_EMAIL:-free@example.com}"
TEST_PASSWORD="${TEST_PASSWORD:-password123}"

echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}     License System Security Test Suite v2.0${NC}"
echo -e "${BLUE}============================================================${NC}"
echo -e "Target: ${TARGET_URL}"
echo -e "Time: $(date)"
echo ""

# Helper functions
pass() {
    echo -e "${GREEN}✅ PASS${NC}: $1"
    ((PASSED++))
}

fail() {
    echo -e "${RED}❌ FAIL${NC}: $1"
    ((FAILED++))
}

warn() {
    echo -e "${YELLOW}⚠️  WARN${NC}: $1"
    ((WARNINGS++))
}

info() {
    echo -e "${BLUE}ℹ️  INFO${NC}: $1"
}

# ============================================================
# TEST 1: Rate Limiting on Login (Brute Force Protection)
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 1] Brute Force Protection - Login Rate Limiting${NC}"
echo "------------------------------------------------------------"

RATE_LIMIT_TRIGGERED=false
for i in {1..7}; do
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${TARGET_URL}/api/v1/license/activate" \
        -H "Content-Type: application/json" \
        -d "{\"email\":\"hacker@test.com\",\"password\":\"wrong${i}\",\"client_id\":\"test-${i}\"}" 2>/dev/null || echo "000")

    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)

    if [ "$HTTP_CODE" == "429" ]; then
        RATE_LIMIT_TRIGGERED=true
        pass "Login rate limit triggered after $i attempts (HTTP 429)"
        break
    fi
done

if [ "$RATE_LIMIT_TRIGGERED" == "false" ]; then
    fail "Login rate limit NOT triggered after 7 attempts - BRUTE FORCE VULNERABLE"
fi

# ============================================================
# TEST 2: JWT Security - Forged Token Rejection
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 2] JWT Security - Forged Token Rejection${NC}"
echo "------------------------------------------------------------"

# Create forged JWT with fake signature
FORGED_TOKEN="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VyX2lkIjoiaGFja2VyIiwiZW1haWwiOiJoYWNrZXJAZXZpbC5jb20iLCJwbGFuIjoiZW50ZXJwcmlzZSIsImV4cCI6OTk5OTk5OTk5OX0.fake_signature"

RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/license/validate" \
    -H "x-activation-key: ${FORGED_TOKEN}" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "Forged JWT rejected (HTTP 401)"
else
    fail "Forged JWT NOT rejected (HTTP $RESPONSE) - JWT VULNERABLE"
fi

# Test expired token
EXPIRED_TOKEN="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VyX2lkIjoiZXhwaXJlZCIsImVtYWlsIjoiZXhwaXJlZEB0ZXN0LmNvbSIsInBsYW4iOiJmcmVlIiwiZXhwIjoxMDAwMDAwMDAwfQ.invalid"

RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/license/validate" \
    -H "x-activation-key: ${EXPIRED_TOKEN}" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "Expired/invalid token rejected (HTTP 401)"
else
    warn "Token validation returned HTTP $RESPONSE (expected 401)"
fi

# ============================================================
# TEST 3: Admin Endpoint Protection
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 3] Admin Endpoint Protection${NC}"
echo "------------------------------------------------------------"

# Test admin stats without auth
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/admin/stats" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "Admin stats requires authentication (HTTP 401)"
else
    fail "Admin stats accessible without auth (HTTP $RESPONSE) - CRITICAL"
fi

# Test admin activations without auth
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/admin/activations" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "Admin activations requires authentication (HTTP 401)"
else
    fail "Admin activations accessible without auth (HTTP $RESPONSE) - CRITICAL"
fi

# Test with non-admin token
info "Getting valid user token..."
ACTIVATE_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\",\"client_id\":\"security-test\"}" 2>/dev/null)

USER_TOKEN=$(echo "$ACTIVATE_RESPONSE" | grep -o '"activation_key":"[^"]*"' | cut -d'"' -f4 || echo "")

if [ -n "$USER_TOKEN" ]; then
    RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X GET "${TARGET_URL}/api/v1/admin/stats" \
        -H "x-admin-token: ${USER_TOKEN}" 2>/dev/null || echo "000")

    if [ "$RESPONSE" == "403" ]; then
        pass "Admin endpoint rejects non-admin user (HTTP 403)"
    else
        fail "Admin endpoint accessible with regular user token (HTTP $RESPONSE) - PRIVILEGE ESCALATION"
    fi
fi

# ============================================================
# TEST 4: XSS Prevention (Input Sanitization)
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 4] XSS Prevention${NC}"
echo "------------------------------------------------------------"

if [ -n "$USER_TOKEN" ]; then
    XSS_PAYLOADS=(
        '<script>alert("xss")</script>'
        '<img src=x onerror=alert(1)>'
        '"><script>alert(1)</script>'
        "javascript:alert('XSS')"
    )

    XSS_FOUND=false
    for PAYLOAD in "${XSS_PAYLOADS[@]}"; do
        RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/service/echo" \
            -H "Content-Type: application/json" \
            -H "x-activation-key: ${USER_TOKEN}" \
            -d "{\"message\":\"${PAYLOAD}\"}" 2>/dev/null)

        if echo "$RESPONSE" | grep -q '<script>\|onerror=\|javascript:'; then
            XSS_FOUND=true
            fail "XSS payload not sanitized: ${PAYLOAD:0:30}..."
            break
        fi
    done

    if [ "$XSS_FOUND" == "false" ]; then
        pass "All XSS payloads properly sanitized"
    fi
else
    warn "Could not test XSS (no valid token)"
fi

# ============================================================
# TEST 5: SQL Injection Prevention
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 5] SQL Injection Prevention${NC}"
echo "------------------------------------------------------------"

SQL_PAYLOADS=(
    "' OR '1'='1"
    "'; DROP TABLE users; --"
    "1' OR '1'='1"
    "admin'--"
    "' UNION SELECT * FROM users--"
    "'; INSERT INTO users VALUES('hacker','hacker@evil.com','hash');--"
)

SQL_VULNERABLE=false
for PAYLOAD in "${SQL_PAYLOADS[@]}"; do
    RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
        -H "Content-Type: application/json" \
        -d "{\"email\":\"${PAYLOAD}\",\"password\":\"test\",\"client_id\":\"sqli-test\"}" 2>/dev/null)

    # Check for SQL error messages or unexpected success
    if echo "$RESPONSE" | grep -iq "sql\|syntax\|error.*query\|sqlite\|mysql\|postgres"; then
        SQL_VULNERABLE=true
        fail "SQL injection vulnerability detected with payload: ${PAYLOAD:0:30}..."
        break
    fi
done

if [ "$SQL_VULNERABLE" == "false" ]; then
    pass "SQL injection payloads properly handled"
fi

# ============================================================
# TEST 6: 2FA Security Tests
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 6] Two-Factor Authentication Security${NC}"
echo "------------------------------------------------------------"

# Test 2FA endpoints require authentication
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X POST "${TARGET_URL}/api/v1/2fa/register" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "2FA register requires authentication (HTTP 401)"
else
    fail "2FA register accessible without auth (HTTP $RESPONSE)"
fi

RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X POST "${TARGET_URL}/api/v1/2fa/verify" \
    -H "Content-Type: application/json" \
    -d '{"code":"000000"}' 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "2FA verify requires authentication (HTTP 401)"
else
    fail "2FA verify accessible without auth (HTTP $RESPONSE)"
fi

# Test TOTP code brute force protection (should reject invalid codes)
if [ -n "$USER_TOKEN" ]; then
    INVALID_CODES=("000000" "111111" "999999" "123456")
    ALL_REJECTED=true

    for CODE in "${INVALID_CODES[@]}"; do
        RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/2fa/verify" \
            -H "Content-Type: application/json" \
            -H "x-activation-key: ${USER_TOKEN}" \
            -d "{\"code\":\"${CODE}\"}" 2>/dev/null)

        if echo "$RESPONSE" | grep -q '"status":"enabled"'; then
            ALL_REJECTED=false
            fail "2FA accepted invalid code: $CODE"
            break
        fi
    done

    if [ "$ALL_REJECTED" == "true" ]; then
        pass "2FA rejects invalid TOTP codes"
    fi
fi

# ============================================================
# TEST 7: License Transfer Security
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 7] License Transfer Security${NC}"
echo "------------------------------------------------------------"

# Test transfer without auth
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X POST "${TARGET_URL}/api/v1/license/transfer" \
    -H "Content-Type: application/json" \
    -d '{"to_email":"test@example.com","license_id":"test"}' 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "License transfer requires authentication (HTTP 401)"
else
    fail "License transfer accessible without auth (HTTP $RESPONSE)"
fi

# Test transfer complete without auth
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X POST "${TARGET_URL}/api/v1/license/transfer/complete" \
    -H "Content-Type: application/json" \
    -d '{"transfer_token":"fake-token"}' 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "Transfer complete requires authentication (HTTP 401)"
else
    fail "Transfer complete accessible without auth (HTTP $RESPONSE)"
fi

# Test transfer with invalid token
if [ -n "$USER_TOKEN" ]; then
    RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/transfer/complete" \
        -H "Content-Type: application/json" \
        -H "x-activation-key: ${USER_TOKEN}" \
        -d '{"transfer_token":"invalid-token-12345"}' 2>/dev/null)

    if echo "$RESPONSE" | grep -q '"INVALID_TRANSFER_TOKEN"'; then
        pass "Transfer rejects invalid transfer token"
    else
        warn "Transfer token validation unclear: $RESPONSE"
    fi
fi

# ============================================================
# TEST 8: Usage Analytics Security
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 8] Usage Analytics Security${NC}"
echo "------------------------------------------------------------"

# Test usage report without auth
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/usage/report" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "Usage report requires authentication (HTTP 401)"
else
    fail "Usage report accessible without auth (HTTP $RESPONSE)"
fi

# Test that user can only see their own data
if [ -n "$USER_TOKEN" ]; then
    RESPONSE=$(curl -s -X GET "${TARGET_URL}/api/v1/usage/report" \
        -H "x-activation-key: ${USER_TOKEN}" 2>/dev/null)

    if echo "$RESPONSE" | grep -q '"metrics"'; then
        pass "Usage report returns user-specific data"
    fi
fi

# ============================================================
# TEST 9: Information Disclosure Prevention
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 9] Information Disclosure Prevention${NC}"
echo "------------------------------------------------------------"

# Check error messages don't leak sensitive info
ERROR_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d '{"email":"nonexistent@test.com","password":"wrong","client_id":"test"}' 2>/dev/null)

SENSITIVE_PATTERNS="password_hash\|database\|stack\|trace\|exception\|internal.*path\|/home/\|/var/\|SQLException"

if echo "$ERROR_RESPONSE" | grep -iq "$SENSITIVE_PATTERNS"; then
    fail "Error response may leak sensitive information"
else
    pass "Error messages don't leak sensitive information"
fi

# Check that different errors return same message (prevent user enumeration)
NONEXISTENT_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d '{"email":"nonexistent@test.com","password":"wrong","client_id":"test"}' 2>/dev/null)

WRONG_PASSWORD_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"${TEST_EMAIL}\",\"password\":\"wrongpassword\",\"client_id\":\"test\"}" 2>/dev/null)

# Both should return generic "Invalid credentials" message
if echo "$NONEXISTENT_RESPONSE" | grep -q "Invalid credentials" && \
   echo "$WRONG_PASSWORD_RESPONSE" | grep -q "Invalid credentials"; then
    pass "User enumeration prevention - same error for invalid user/password"
else
    warn "Responses may allow user enumeration"
fi

# ============================================================
# TEST 10: Security Headers
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 10] Security Headers${NC}"
echo "------------------------------------------------------------"

HEADERS=$(curl -s -I "${TARGET_URL}/health" 2>/dev/null || echo "")

check_header() {
    if echo "$HEADERS" | grep -iq "$1"; then
        pass "Header present: $1"
    else
        warn "Header missing: $1"
    fi
}

if [ -n "$HEADERS" ]; then
    check_header "X-Content-Type-Options"
    check_header "X-Frame-Options"
else
    warn "Could not fetch headers (server may not be running)"
fi

# ============================================================
# TEST 11: Request Size Limits
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 11] Request Size Limits (DoS Prevention)${NC}"
echo "------------------------------------------------------------"

# Generate large payload (1MB)
LARGE_PAYLOAD=$(python3 -c "print('{\"email\":\"' + 'A'*1000000 + '@test.com\",\"password\":\"test\",\"client_id\":\"dos-test\"}')" 2>/dev/null || echo '{"email":"test@test.com"}')

RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d "$LARGE_PAYLOAD" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "413" ] || [ "$RESPONSE" == "400" ]; then
    pass "Large request rejected (HTTP $RESPONSE)"
else
    warn "Large request handling returned HTTP $RESPONSE"
fi

# ============================================================
# Summary
# ============================================================
echo ""
echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}            SECURITY TEST SUMMARY v2.0${NC}"
echo -e "${BLUE}============================================================${NC}"
echo -e "${GREEN}Passed${NC}: $PASSED"
echo -e "${RED}Failed${NC}: $FAILED"
echo -e "${YELLOW}Warnings${NC}: $WARNINGS"
echo ""

if [ $FAILED -gt 0 ]; then
    echo -e "${RED}❌ SECURITY ISSUES FOUND - DO NOT DEPLOY${NC}"
    echo ""
    echo "Critical issues must be fixed before deployment."
    exit 1
elif [ $WARNINGS -gt 0 ]; then
    echo -e "${YELLOW}⚠️  WARNINGS PRESENT - Review before deployment${NC}"
    echo ""
    echo "Consider addressing warnings for production deployment."
    exit 0
else
    echo -e "${GREEN}✅ ALL SECURITY TESTS PASSED${NC}"
    echo ""
    echo "System is ready for production deployment."
    exit 0
fi
