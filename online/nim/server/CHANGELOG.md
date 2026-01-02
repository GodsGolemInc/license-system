# Changelog

All notable changes to the License System Nim Server are documented in this file.

## [2.1.0] - 2025-12-02

### Added

#### Admin Dashboard UI
- Web-based admin dashboard at `/dashboard`
- Login form with JWT authentication
- Statistics cards (users, subscriptions, licenses, requests)
- User management table with role/2FA status
- Organization management (superadmin only)
- Recent activations feed
- Auto-refresh every 30 seconds
- Responsive design with Japanese font support

#### Demo Accounts
- `admin@example.com` / `admin123` (admin role)
- `superadmin@example.com` / `superadmin123` (superadmin role)

#### BDD Test Suite (t-wada Style)
- 151 comprehensive tests
- 100% pass rate
- Test coverage for:
  - Types module (25 tests)
  - Crypto module (35 tests)
  - TOTP module (30 tests)
  - Database module (61 tests)

### Fixed

- Time format parsing issue in rate limiting
- Timezone mismatch in login attempt tracking
- Variable naming conflicts with Nim's `result` keyword
- JWT generation parameter order

### Changed

- Improved error messages for admin endpoints
- Enhanced demo data initialization with admin users

## [2.0.0] - 2025-12-01

### Added

#### Security Enhancements (v2.0)
- Two-Factor Authentication (TOTP RFC 6238)
- Brute-force protection with rate limiting
- Device fingerprinting
- Enhanced password hashing (bcrypt cost 12)

#### License Features
- License transfer between users
- Usage analytics tracking
- Multi-tenancy support

#### Admin Features
- Role-based access control (user/admin/superadmin)
- Organization management
- User management API
- System statistics API

### Security

- Rate limiting: 5 login attempts per 15 minutes
- JWT token expiration: 30 days
- TOTP window: ±1 period (30 seconds each side)

## [1.0.0] - 2025-11-21

### Added

- Initial release
- Basic license activation and validation
- User authentication with JWT
- SQLite database backend
- RESTful API with JSON responses
- Health check endpoint
