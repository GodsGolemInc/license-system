#!/bin/bash
# ============================================================
# Feature Test Suite for License System v2.0
# Tests new features: Usage Analytics, 2FA, License Transfer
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

# Test target
TARGET_URL="${TARGET_URL:-http://localhost:3000}"
TEST_EMAIL="${TEST_EMAIL:-free@example.com}"
TEST_PASSWORD="${TEST_PASSWORD:-password123}"

echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}     License System v2.0 Feature Test Suite${NC}"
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

info() {
    echo -e "${BLUE}ℹ️  INFO${NC}: $1"
}

# ============================================================
# SETUP: Get activation key
# ============================================================
echo ""
echo -e "${YELLOW}[SETUP] Getting activation key...${NC}"
echo "------------------------------------------------------------"

ACTIVATE_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/activate" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\",\"client_id\":\"feature-test\"}" 2>/dev/null)

ACTIVATION_KEY=$(echo "$ACTIVATE_RESPONSE" | grep -o '"activation_key":"[^"]*"' | cut -d'"' -f4 || echo "")

if [ -z "$ACTIVATION_KEY" ]; then
    echo -e "${RED}❌ Failed to get activation key. Is the server running?${NC}"
    echo "Response: $ACTIVATE_RESPONSE"
    exit 1
fi

info "Activation key obtained: ${ACTIVATION_KEY:0:50}..."

# ============================================================
# TEST 1: Usage Analytics - Get Usage Report
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 1] Usage Analytics API${NC}"
echo "------------------------------------------------------------"

USAGE_RESPONSE=$(curl -s -X GET "${TARGET_URL}/api/v1/usage/report" \
    -H "x-activation-key: ${ACTIVATION_KEY}" 2>/dev/null)

if echo "$USAGE_RESPONSE" | grep -q '"user_id"'; then
    pass "Usage report endpoint returns user data"
else
    fail "Usage report endpoint failed: $USAGE_RESPONSE"
fi

if echo "$USAGE_RESPONSE" | grep -q '"metrics"'; then
    pass "Usage report includes metrics array"
else
    fail "Usage report missing metrics"
fi

# ============================================================
# TEST 2: Admin Dashboard - System Stats
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 2] Admin Dashboard API${NC}"
echo "------------------------------------------------------------"

# Test without admin token (should fail)
ADMIN_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/admin/stats" 2>/dev/null)

if [ "$ADMIN_RESPONSE" == "401" ]; then
    pass "Admin stats requires authentication (HTTP 401)"
else
    fail "Admin stats accessible without auth (HTTP $ADMIN_RESPONSE)"
fi

# Test admin activations endpoint
ACTIVATIONS_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X GET "${TARGET_URL}/api/v1/admin/activations" 2>/dev/null)

if [ "$ACTIVATIONS_RESPONSE" == "401" ]; then
    pass "Admin activations requires authentication (HTTP 401)"
else
    fail "Admin activations accessible without auth (HTTP $ACTIVATIONS_RESPONSE)"
fi

# ============================================================
# TEST 3: Two-Factor Authentication - Registration
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 3] Two-Factor Authentication API${NC}"
echo "------------------------------------------------------------"

# Test 2FA registration
TFA_REGISTER_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/2fa/register" \
    -H "x-activation-key: ${ACTIVATION_KEY}" 2>/dev/null)

if echo "$TFA_REGISTER_RESPONSE" | grep -q '"secret"'; then
    pass "2FA registration returns secret"
    TOTP_SECRET=$(echo "$TFA_REGISTER_RESPONSE" | grep -o '"secret":"[^"]*"' | cut -d'"' -f4)
    info "TOTP Secret: ${TOTP_SECRET}"
else
    # May fail if 2FA already enabled
    if echo "$TFA_REGISTER_RESPONSE" | grep -q '"2FA_ALREADY_ENABLED"'; then
        info "2FA already enabled for this user"
        pass "2FA registration handles already-enabled case"
    else
        fail "2FA registration failed: $TFA_REGISTER_RESPONSE"
    fi
fi

if echo "$TFA_REGISTER_RESPONSE" | grep -q '"qr_url"'; then
    pass "2FA registration returns QR code URL"
fi

# Test 2FA verify without code
TFA_VERIFY_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/2fa/verify" \
    -H "x-activation-key: ${ACTIVATION_KEY}" \
    -H "Content-Type: application/json" \
    -d '{"code":"000000"}' 2>/dev/null)

if echo "$TFA_VERIFY_RESPONSE" | grep -q '"INVALID_CODE"\|"NO_PENDING_2FA"'; then
    pass "2FA verify rejects invalid code"
else
    fail "2FA verify should reject invalid code: $TFA_VERIFY_RESPONSE"
fi

# ============================================================
# TEST 4: License Transfer - Initiate Transfer
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 4] License Transfer API${NC}"
echo "------------------------------------------------------------"

# First, we need a license ID
LICENSE_ID=$(echo "$ACTIVATE_RESPONSE" | grep -o '"license_id":"[^"]*"' | cut -d'"' -f4 || echo "")

if [ -z "$LICENSE_ID" ]; then
    info "No license ID found, testing with dummy ID"
    LICENSE_ID="test-license-001"
fi

# Test transfer initiation
TRANSFER_RESPONSE=$(curl -s -X POST "${TARGET_URL}/api/v1/license/transfer" \
    -H "x-activation-key: ${ACTIVATION_KEY}" \
    -H "Content-Type: application/json" \
    -d "{\"to_email\":\"premium@example.com\",\"license_id\":\"${LICENSE_ID}\",\"reason\":\"Testing transfer\"}" 2>/dev/null)

if echo "$TRANSFER_RESPONSE" | grep -q '"transfer_token"'; then
    pass "License transfer initiation returns transfer token"
    TRANSFER_TOKEN=$(echo "$TRANSFER_RESPONSE" | grep -o '"transfer_token":"[^"]*"' | cut -d'"' -f4)
    info "Transfer token: ${TRANSFER_TOKEN:0:20}..."
elif echo "$TRANSFER_RESPONSE" | grep -q '"LICENSE_NOT_FOUND"\|"UNAUTHORIZED"'; then
    info "License not found or unauthorized (expected for new activations)"
    pass "License transfer handles invalid license properly"
else
    fail "License transfer failed unexpectedly: $TRANSFER_RESPONSE"
fi

# Test transfer without auth
TRANSFER_NO_AUTH=$(curl -s -o /dev/null -w "%{http_code}" \
    -X POST "${TARGET_URL}/api/v1/license/transfer" \
    -H "Content-Type: application/json" \
    -d '{"to_email":"test@example.com","license_id":"test"}' 2>/dev/null)

if [ "$TRANSFER_NO_AUTH" == "401" ]; then
    pass "License transfer requires authentication (HTTP 401)"
else
    fail "License transfer accessible without auth (HTTP $TRANSFER_NO_AUTH)"
fi

# ============================================================
# TEST 5: API Endpoint Availability
# ============================================================
echo ""
echo -e "${YELLOW}[TEST 5] API Endpoint Availability${NC}"
echo "------------------------------------------------------------"

# Test all new endpoints exist
ENDPOINTS=(
    "GET:/api/v1/usage/report"
    "GET:/api/v1/admin/stats"
    "GET:/api/v1/admin/activations"
    "POST:/api/v1/2fa/register"
    "POST:/api/v1/2fa/verify"
    "POST:/api/v1/2fa/disable"
    "POST:/api/v1/license/transfer"
    "POST:/api/v1/license/transfer/complete"
)

for endpoint in "${ENDPOINTS[@]}"; do
    METHOD=$(echo "$endpoint" | cut -d':' -f1)
    PATH=$(echo "$endpoint" | cut -d':' -f2)

    RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X "$METHOD" "${TARGET_URL}${PATH}" \
        -H "Content-Type: application/json" \
        -d '{}' 2>/dev/null)

    # 401 or 400 means endpoint exists but requires auth/data
    if [ "$RESPONSE" != "404" ]; then
        pass "Endpoint exists: $METHOD $PATH (HTTP $RESPONSE)"
    else
        fail "Endpoint not found: $METHOD $PATH"
    fi
done

# ============================================================
# Summary
# ============================================================
echo ""
echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}                    TEST SUMMARY${NC}"
echo -e "${BLUE}============================================================${NC}"
echo -e "${GREEN}Passed${NC}: $PASSED"
echo -e "${RED}Failed${NC}: $FAILED"
echo ""

if [ $FAILED -gt 0 ]; then
    echo -e "${RED}❌ SOME TESTS FAILED${NC}"
    exit 1
else
    echo -e "${GREEN}✅ ALL FEATURE TESTS PASSED${NC}"
    exit 0
fi
