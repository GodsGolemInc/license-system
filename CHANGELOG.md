# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.0.1] - 2026-01-03

### Added

#### Core Features
- License activation with email/password authentication
- License validation with JWT tokens
- Plan-based rate limiting (Free, Premium, Enterprise)
- Demo echo service with plan-based features
- Health check endpoint

#### JavaScript Implementation (online/javascript/)
- Express.js-based license server
- SQLite database with better-sqlite3
- ECDSA P-256 signature support
- bcrypt password hashing
- Comprehensive test suite (127 tests, 93%+ coverage)

#### Nim Implementation (online/nim/)
- High-performance Jester-based server
- TOTP/2FA support
- Multi-tenant organization management
- License transfer functionality
- Comprehensive test suite (143 tests)

#### Hybrid Implementation (hybrid/)
- Microservices architecture
- API Gateway with rate limiting
- Auth Service (JavaScript standalone)
- Admin Service with dashboard
- Docker Compose deployment
- Integration and E2E tests

#### Documentation
- API specification
- Implementation comparison guide
- Security audit report

### Security
- bcrypt password hashing (cost factor 12)
- JWT authentication (HS256/ES256)
- Rate limiting (5 login attempts per 15 minutes)
- XSS protection with input sanitization
- HMAC-SHA256 response signing

### Infrastructure
- Docker support with health checks
- SQLite database with WAL mode
- Environment-based configuration
