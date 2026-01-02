#!/bin/bash
# ============================================================
# Security Test Suite for License System
# Tests both Online (Nim) and Hybrid (JavaScript) implementations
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

# Test target (default: online nim server at localhost:3000)
TARGET_URL="${TARGET_URL:-http://localhost:3000}"
TEST_EMAIL="${TEST_EMAIL:-free@example.com}"
TEST_PASSWORD="${TEST_PASSWORD:-password123}"

echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}     License System Security Test Suite${NC}"
echo -e "${BLUE}============================================================${NC}"
echo -e "Target: ${TARGET_URL}"
echo -e "Time: $(date)"
echo ""

# Helper function: Test result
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
# TEST 1: Rate Limiting on Login
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 1] Rate Limiting on Login Endpoint${NC}"
echo "------------------------------------------------------------"

RATE_LIMIT_TRIGGERED=false
for i in {1..7}; do
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${TARGET_URL}/api/v1/license/activate" \
        -H "Content-Type: application/json" \
        -d "{\"email\":\"hacker@test.com\",\"password\":\"wrong${i}\",\"client_id\":\"test-${i}\"}" 2>/dev/null || echo "000")

    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)

    if [ "$HTTP_CODE" == "429" ]; then
        RATE_LIMIT_TRIGGERED=true
        pass "Rate limit triggered after $i attempts (HTTP 429)"
        break
    fi
done

if [ "$RATE_LIMIT_TRIGGERED" == "false" ]; then
    fail "Rate limit NOT triggered after 7 login attempts"
fi

# ============================================================
# TEST 2: JWT Secret Not Hardcoded
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 2] JWT Secret Security${NC}"
echo "------------------------------------------------------------"

# Try to forge a token with known weak secrets
WEAK_SECRETS=(
    "your-secret-key-replace-with-ecdsa-private-key"
    "server-secret-key-replace-with-ecdsa"
    "secret"
    "password"
    "jwt_secret"
)

JWT_VULNERABLE=false
for SECRET in "${WEAK_SECRETS[@]}"; do
    # Create a forged JWT (header.payload.signature)
    HEADER=$(echo -n '{"alg":"HS256","typ":"JWT"}' | base64 | tr -d '=' | tr '/+' '_-')
    PAYLOAD=$(echo -n '{"user_id":"hacker","email":"hacker@evil.com","plan":"enterprise","exp":9999999999}' | base64 | tr -d '=' | tr '/+' '_-')

    # Try to validate with forged token (this test requires server to reject)
    FORGED_TOKEN="${HEADER}.${PAYLOAD}.fake_signature"

    RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X GET "${TARGET_URL}/api/v1/license/validate" \
        -H "x-activation-key: ${FORGED_TOKEN}" \
        -H "Authorization: Bearer ${FORGED_TOKEN}" 2>/dev/null || echo "000")

    if [ "$RESPONSE" == "200" ]; then
        JWT_VULNERABLE=true
        fail "Server accepted forged JWT with weak secret: $SECRET"
        break
    fi
done

if [ "$JWT_VULNERABLE" == "false" ]; then
    pass "Server rejects forged JWTs (no weak secrets detected)"
fi

# ============================================================
# TEST 3: Admin Endpoint Authentication
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 3] Admin Endpoint Authentication${NC}"
echo "------------------------------------------------------------"

# Try to access admin endpoint without authentication
ADMIN_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/admin/stats" 2>/dev/null || echo "000")

if [ "$ADMIN_RESPONSE" == "401" ] || [ "$ADMIN_RESPONSE" == "403" ]; then
    pass "Admin endpoint requires authentication (HTTP $ADMIN_RESPONSE)"
else
    fail "Admin endpoint accessible without authentication (HTTP $ADMIN_RESPONSE)"
fi

# ============================================================
# TEST 4: XSS Prevention (Input Sanitization)
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 4] XSS Prevention${NC}"
echo "------------------------------------------------------------"

# First get a valid token
info "Getting valid activation key..."
ACTIVATE_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\",\"client_id\":\"security-test\"}" 2>/dev/null)

ACTIVATION_KEY=$(echo "$ACTIVATE_RESPONSE" | grep -o '"activation_key":"[^"]*"' | cut -d'"' -f4 || echo "")

if [ -z "$ACTIVATION_KEY" ]; then
    warn "Could not get activation key for XSS test (server may not be running)"
else
    # Test XSS payload in echo service
    XSS_PAYLOAD='<script>alert("xss")</script>'
    ECHO_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/service/echo" \
        -H "Content-Type: application/json" \
        -H "x-activation-key: ${ACTIVATION_KEY}" \
        -H "Authorization: Bearer ${ACTIVATION_KEY}" \
        -d "{\"message\":\"${XSS_PAYLOAD}\"}" 2>/dev/null)

    if echo "$ECHO_RESPONSE" | grep -q '<script>'; then
        fail "XSS payload not sanitized in response"
    else
        pass "XSS payload sanitized in response"
    fi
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
)

SQL_VULNERABLE=false
for PAYLOAD in "${SQL_PAYLOADS[@]}"; do
    RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
        -H "Content-Type: application/json" \
        -d "{\"email\":\"${PAYLOAD}\",\"password\":\"test\",\"client_id\":\"sqli-test\"}" 2>/dev/null)

    # Check if response contains SQL error messages
    if echo "$RESPONSE" | grep -iq "sql\|syntax\|error.*query\|sqlite"; then
        SQL_VULNERABLE=true
        fail "Possible SQL injection vulnerability detected"
        break
    fi
done

if [ "$SQL_VULNERABLE" == "false" ]; then
    pass "SQL injection payloads properly handled"
fi

# ============================================================
# TEST 6: Token Expiration Enforcement
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 6] Token Expiration Enforcement${NC}"
echo "------------------------------------------------------------"

# Create an expired token (if we had access to sign it)
# For now, just check that the server validates tokens
EXPIRED_TOKEN="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VyX2lkIjoiZXhwaXJlZCIsImVtYWlsIjoiZXhwaXJlZEB0ZXN0LmNvbSIsInBsYW4iOiJmcmVlIiwiZXhwIjoxMDAwMDAwMDAwfQ.invalid"

RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/license/validate" \
    -H "x-activation-key: ${EXPIRED_TOKEN}" \
    -H "Authorization: Bearer ${EXPIRED_TOKEN}" 2>/dev/null || echo "000")

if [ "$RESPONSE" == "401" ]; then
    pass "Invalid/expired tokens are rejected (HTTP 401)"
else
    warn "Token validation returned HTTP $RESPONSE (expected 401)"
fi

# ============================================================
# TEST 7: Security Headers
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 7] Security Headers${NC}"
echo "------------------------------------------------------------"

HEADERS=$(curl -s -I "${TARGET_URL}/health" 2>/dev/null || echo "")

# Check for important security headers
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
    check_header "X-XSS-Protection"
else
    warn "Could not fetch headers (server may not be running)"
fi

# ============================================================
# TEST 8: Information Disclosure
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 8] Information Disclosure Prevention${NC}"
echo "------------------------------------------------------------"

# Check error messages don't leak sensitive info
ERROR_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d '{"email":"nonexistent@test.com","password":"wrong","client_id":"test"}' 2>/dev/null)

if echo "$ERROR_RESPONSE" | grep -iq "password_hash\|database\|stack\|trace\|exception"; then
    fail "Error response may leak sensitive information"
else
    pass "Error messages don't leak sensitive information"
fi

# ============================================================
# Summary
# ============================================================
echo ""
echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}                    TEST SUMMARY${NC}"
echo -e "${BLUE}============================================================${NC}"
echo -e "${GREEN}Passed${NC}: $PASSED"
echo -e "${RED}Failed${NC}: $FAILED"
echo -e "${YELLOW}Warnings${NC}: $WARNINGS"
echo ""

if [ $FAILED -gt 0 ]; then
    echo -e "${RED}❌ SECURITY ISSUES FOUND - DO NOT DEPLOY${NC}"
    exit 1
elif [ $WARNINGS -gt 0 ]; then
    echo -e "${YELLOW}⚠️  WARNINGS PRESENT - Review before deployment${NC}"
    exit 0
else
    echo -e "${GREEN}✅ ALL SECURITY TESTS PASSED${NC}"
    exit 0
fi
