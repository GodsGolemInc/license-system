## License System - BDD Test Suite
## t-wada Style Test-Driven Development
## Run: nim c -r tests/test_all.nim
##
## Test Coverage:
## - Types Module: Plan types, limits, features, JSON conversion
## - Crypto Module: Password hashing, JWT generation/verification, device fingerprinting
## - TOTP Module: Base32 encoding/decoding, TOTP generation/verification, URI generation
## - Database Module: User/subscription/license CRUD, rate limiting, 2FA, multi-tenancy

import std/[os, times]

# Set test environment
putEnv("JWT_SECRET", "test-secret-key-for-development-minimum-32-characters-long")

echo ""
echo "╔══════════════════════════════════════════════════════════════╗"
echo "║     LICENSE SYSTEM - BDD TEST SUITE (t-wada Style)          ║"
echo "║     Following Test-Driven Development Best Practices        ║"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""
echo "Started at: ", now().format("yyyy-MM-dd HH:mm:ss")
echo ""

# Import all test modules - tests run automatically
import test_types
import test_crypto
import test_totp
import test_database

echo ""
echo "Test execution completed."
