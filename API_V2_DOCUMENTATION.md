# 📚 License System API v2.1 Documentation

**Version**: 2.1.0
**Date**: 2025-12-01
**License**: Apache-2.0

---

## 🆕 New Features in v2.1

### 5. Multi-Tenancy Support
- Organization-based tenant isolation
- Per-organization user and license limits
- Tenant-scoped data access control

### 6. Admin Management
- Separate admin login endpoint
- Role-based access control (RBAC)
- Three-tier role system: user, admin, superadmin

### 7. Organization Management
- Create, read, update, deactivate organizations
- Organization-specific settings and plans
- Resource limit enforcement

### 8. User Management
- Admin can manage users within their organization
- Superadmin can manage all users system-wide
- Role promotion/demotion with audit trail

---

## 🆕 Features in v2.0

### 1. Two-Factor Authentication (2FA/TOTP)
- RFC 6238 compliant TOTP implementation
- Compatible with Google Authenticator, Authy, etc.
- QR code URL generation for easy setup

### 2. License Transfer
- Transfer licenses between users
- 24-hour token expiration for security
- Email verification for recipient

### 3. Usage Analytics
- Track API usage per user
- Endpoint-level metrics
- Response time monitoring

### 4. Enhanced Admin Dashboard
- Real-time system statistics
- Recent activation history
- Database-backed metrics

---

## 🔐 Authentication

All authenticated endpoints require one of the following headers:

| Header | Description |
|--------|-------------|
| `x-activation-key` | JWT token from `/api/v1/license/activate` |
| `x-admin-token` | Admin JWT token from `/api/v1/admin/login` |

### JWT Token Claims

**User Token (`x-activation-key`):**
```json
{
  "user_id": "user-xxx",
  "email": "user@example.com",
  "plan": "premium_monthly",
  "role": "user",
  "iat": 1733011200,
  "exp": 1735603200,
  "nbf": 1733011200,
  "iss": "license-server"
}
```

**Admin Token (`x-admin-token`):**
```json
{
  "user_id": "admin-xxx",
  "email": "admin@example.com",
  "plan": "enterprise",
  "role": "admin",
  "org_id": "org-xxx",
  "iat": 1733011200,
  "exp": 1735603200,
  "nbf": 1733011200,
  "iss": "license-server"
}
```

### 🎭 Role-Based Access Control (RBAC)

| Role | Scope | Capabilities |
|------|-------|--------------|
| `user` | Self | Manage own licenses, 2FA, profile |
| `admin` | Organization | Manage users/licenses within own organization |
| `superadmin` | System | Full system access, manage all organizations |

**Permission Matrix:**

| Action | user | admin | superadmin |
|--------|:----:|:-----:|:----------:|
| Manage own license | ✅ | ✅ | ✅ |
| View org users | ❌ | ✅ | ✅ |
| Create org users | ❌ | ✅ | ✅ |
| Deactivate org users | ❌ | ✅ | ✅ |
| Change user roles | ❌ | ❌ | ✅ |
| Create organizations | ❌ | ❌ | ✅ |
| View all organizations | ❌ | ❌ | ✅ |
| System statistics | ❌ | ✅* | ✅ |

*Admin sees only their organization's statistics

---

## 📖 API Endpoints

### Core Endpoints (Existing)

#### POST /api/v1/license/activate
Activate a license with email and password.

**Request:**
```json
{
  "email": "user@example.com",
  "password": "password123",
  "client_id": "unique-client-identifier"
}
```

**Response:**
```json
{
  "status": "activated",
  "license_id": "uuid",
  "activation_key": "jwt-token",
  "plan_type": "premium_monthly",
  "expires_at": "2026-12-01T00:00:00Z"
}
```

#### GET /api/v1/license/validate
Validate an activation key.

**Headers:** `x-activation-key: {token}`

**Response:**
```json
{
  "status": "valid",
  "premium": true,
  "plan_type": "premium_monthly",
  "user_id": "user-id",
  "limits": {...},
  "features": {...}
}
```

---

### Two-Factor Authentication (2FA)

#### POST /api/v1/2fa/register
Register 2FA for the authenticated user.

**Headers:** `x-activation-key: {token}`

**Response:**
```json
{
  "secret": "BASE32SECRET",
  "qr_url": "otpauth://totp/LicenseSystem:user@example.com?secret=...",
  "message": "Scan QR code with authenticator app"
}
```

#### POST /api/v1/2fa/verify
Verify TOTP code and enable 2FA.

**Headers:** `x-activation-key: {token}`

**Request:**
```json
{
  "code": "123456"
}
```

**Response:**
```json
{
  "status": "enabled",
  "message": "Two-factor authentication enabled successfully"
}
```

#### POST /api/v1/2fa/disable
Disable 2FA (requires current TOTP code).

**Headers:** `x-activation-key: {token}`

**Request:**
```json
{
  "code": "123456"
}
```

**Response:**
```json
{
  "status": "disabled",
  "message": "Two-factor authentication disabled"
}
```

---

### License Transfer

#### POST /api/v1/license/transfer
Initiate a license transfer to another user.

**Headers:** `x-activation-key: {token}`

**Request:**
```json
{
  "to_email": "recipient@example.com",
  "license_id": "license-uuid",
  "reason": "Optional reason for transfer"
}
```

**Response:**
```json
{
  "status": "pending",
  "transfer_token": "uuid",
  "to_email": "recipient@example.com",
  "expires_at": "2025-12-02T12:00:00Z",
  "message": "Transfer initiated. Recipient must complete within 24 hours."
}
```

#### POST /api/v1/license/transfer/complete
Complete a pending transfer (recipient action).

**Headers:** `x-activation-key: {token}` (recipient's token)

**Request:**
```json
{
  "transfer_token": "uuid-from-initiation"
}
```

**Response:**
```json
{
  "status": "completed",
  "license_id": "license-uuid",
  "new_owner": "recipient-user-id",
  "message": "License transfer completed successfully"
}
```

---

### Usage Analytics

#### GET /api/v1/usage/report
Get usage report for the authenticated user.

**Headers:** `x-activation-key: {token}`

**Response:**
```json
{
  "user_id": "user-id",
  "start_date": "2025-11-01 00:00:00",
  "end_date": "2025-12-01 00:00:00",
  "metrics": [
    {
      "endpoint": "/api/v1/service/echo",
      "total_requests": 150,
      "total_data_bytes": 12500,
      "avg_response_time_ms": 25.5,
      "date": "2025-11-30"
    }
  ]
}
```

---

### Admin Dashboard

#### GET /dashboard
Web-based admin dashboard UI.

**Description:**
- Serves a responsive HTML dashboard for system administration
- Features login form, statistics, user management, and activity logs
- Auto-refreshes data every 30 seconds

**Access:**
```
http://localhost:3000/dashboard
```

**Demo Accounts:**
| Email | Password | Role |
|-------|----------|------|
| admin@example.com | admin123 | admin |
| superadmin@example.com | superadmin123 | superadmin |

---

#### GET /api/v1/admin/stats
Get system-wide statistics.

**Headers:** `x-admin-token: {admin-jwt}`

**Response:**
```json
{
  "total_users": 100,
  "active_subscriptions": 85,
  "active_licenses": 120,
  "requests_today": 5000,
  "avg_response_time_ms": 15.2,
  "server_version": "2.0.0",
  "timestamp": "2025-12-01T12:00:00Z"
}
```

#### GET /api/v1/admin/activations
Get recent license activations.

**Headers:** `x-admin-token: {admin-jwt}`

**Response:**
```json
{
  "activations": [
    {
      "license_id": "uuid",
      "email": "user@example.com",
      "client_id": "client-001",
      "activated_at": "2025-12-01T10:30:00Z",
      "plan_type": "premium_monthly"
    }
  ],
  "count": 1,
  "timestamp": "2025-12-01T12:00:00Z"
}
```

---

### Admin Authentication (v2.1)

#### POST /api/v1/admin/login
Authenticate as admin or superadmin.

**Rate Limit:** 5 attempts per minute per email

**Request:**
```json
{
  "email": "admin@example.com",
  "password": "secure-password"
}
```

**Response (Success):**
```json
{
  "status": "success",
  "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "user": {
    "user_id": "admin-xxx",
    "email": "admin@example.com",
    "role": "admin",
    "org_id": "org-xxx"
  },
  "expires_in": 2592000
}
```

**Response (Error - Not Admin):**
```json
{
  "error": "INSUFFICIENT_PRIVILEGES",
  "message": "Admin access required"
}
```

**Response (Error - Rate Limited):**
```json
{
  "error": "RATE_LIMIT_EXCEEDED",
  "message": "Too many login attempts. Try again in 60 seconds.",
  "retry_after": 60
}
```

---

### Organization Management (v2.1)

#### POST /api/v1/admin/organizations
Create a new organization.

**Required Role:** `superadmin`

**Headers:** `x-admin-token: {superadmin-jwt}`

**Request:**
```json
{
  "name": "Acme Corporation",
  "slug": "acme-corp",
  "plan_type": "enterprise",
  "max_users": 100,
  "max_licenses": 500,
  "settings": {
    "allow_2fa": true,
    "require_2fa": false,
    "custom_branding": true
  }
}
```

**Response:**
```json
{
  "status": "created",
  "organization": {
    "org_id": "org-1733011200000-abc123",
    "name": "Acme Corporation",
    "slug": "acme-corp",
    "plan_type": "enterprise",
    "max_users": 100,
    "max_licenses": 500,
    "is_active": true,
    "created_at": "2025-12-01T12:00:00Z"
  }
}
```

#### GET /api/v1/admin/organizations
List all organizations.

**Required Role:** `admin` (sees own org only) or `superadmin` (sees all)

**Headers:** `x-admin-token: {admin-jwt}`

**Response (as superadmin):**
```json
{
  "organizations": [
    {
      "org_id": "org-xxx",
      "name": "Acme Corporation",
      "slug": "acme-corp",
      "plan_type": "enterprise",
      "max_users": 100,
      "max_licenses": 500,
      "current_users": 45,
      "current_licenses": 120,
      "is_active": true,
      "created_at": "2025-12-01T12:00:00Z"
    }
  ],
  "count": 1,
  "timestamp": "2025-12-01T12:00:00Z"
}
```

#### GET /api/v1/admin/organizations/:orgId
Get organization details.

**Required Role:** `admin` (own org only) or `superadmin`

**Headers:** `x-admin-token: {admin-jwt}`

**Response:**
```json
{
  "organization": {
    "org_id": "org-xxx",
    "name": "Acme Corporation",
    "slug": "acme-corp",
    "plan_type": "enterprise",
    "max_users": 100,
    "max_licenses": 500,
    "is_active": true,
    "settings": {
      "allow_2fa": true,
      "require_2fa": false,
      "custom_branding": true
    },
    "created_at": "2025-12-01T12:00:00Z",
    "updated_at": "2025-12-01T12:00:00Z"
  },
  "stats": {
    "current_users": 45,
    "current_licenses": 120,
    "active_subscriptions": 40
  }
}
```

---

### User Management (v2.1)

#### POST /api/v1/admin/users
Create a new user within an organization.

**Required Role:** `admin` or `superadmin`

**Headers:** `x-admin-token: {admin-jwt}`

**Request:**
```json
{
  "email": "newuser@example.com",
  "password": "secure-password-123",
  "role": "user",
  "org_id": "org-xxx"
}
```

**Notes:**
- `admin` can only create users in their own organization
- `admin` cannot set role to `admin` or `superadmin`
- `superadmin` can create users in any organization with any role
- User count is checked against organization's `max_users` limit

**Response:**
```json
{
  "status": "created",
  "user": {
    "user_id": "user-1733011200000-xyz789",
    "email": "newuser@example.com",
    "role": "user",
    "org_id": "org-xxx",
    "is_active": true,
    "created_at": "2025-12-01T12:00:00Z"
  }
}
```

**Response (Error - Limit Exceeded):**
```json
{
  "error": "ORG_USER_LIMIT",
  "message": "Organization user limit reached (100/100)"
}
```

#### GET /api/v1/admin/users
List users.

**Required Role:** `admin` (sees own org only) or `superadmin` (sees all)

**Headers:** `x-admin-token: {admin-jwt}`

**Query Parameters:**
- `org_id` (optional, superadmin only): Filter by organization

**Response:**
```json
{
  "users": [
    {
      "user_id": "user-xxx",
      "email": "user@example.com",
      "role": "user",
      "org_id": "org-xxx",
      "is_active": true,
      "two_factor_enabled": false,
      "created_at": "2025-12-01T10:00:00Z",
      "last_login": "2025-12-01T11:30:00Z"
    }
  ],
  "count": 1,
  "timestamp": "2025-12-01T12:00:00Z"
}
```

#### PUT /api/v1/admin/users/:userId/role
Change a user's role.

**Required Role:** `superadmin` only

**Headers:** `x-admin-token: {superadmin-jwt}`

**Request:**
```json
{
  "role": "admin"
}
```

**Valid Roles:** `user`, `admin`, `superadmin`

**Response:**
```json
{
  "status": "updated",
  "user": {
    "user_id": "user-xxx",
    "email": "user@example.com",
    "role": "admin",
    "previous_role": "user"
  }
}
```

#### DELETE /api/v1/admin/users/:userId
Deactivate a user (soft delete).

**Required Role:** `admin` (own org, non-admin users only) or `superadmin`

**Headers:** `x-admin-token: {admin-jwt}`

**Notes:**
- `admin` cannot deactivate other admins or superadmins
- `admin` can only deactivate users in their own organization
- `superadmin` can deactivate any user

**Response:**
```json
{
  "status": "deactivated",
  "user_id": "user-xxx",
  "message": "User has been deactivated"
}
```

**Response (Error - Cannot Deactivate Admin):**
```json
{
  "error": "INSUFFICIENT_PRIVILEGES",
  "message": "Admin cannot deactivate other admins"
}
```

---

## 🚨 Error Codes

| Code | HTTP Status | Description |
|------|-------------|-------------|
| `MISSING_KEY` | 401 | Authentication header missing |
| `INVALID_TOKEN` | 401 | JWT token is invalid or expired |
| `MISSING_ADMIN_TOKEN` | 401 | Admin authentication required |
| `INSUFFICIENT_PRIVILEGES` | 403 | Admin role required |
| `RATE_LIMIT_EXCEEDED` | 429 | Too many requests |
| `2FA_ALREADY_ENABLED` | 400 | 2FA is already enabled |
| `INVALID_CODE` | 400 | TOTP verification code is invalid |
| `NO_PENDING_2FA` | 400 | No pending 2FA registration |
| `LICENSE_NOT_FOUND` | 404 | License does not exist |
| `UNAUTHORIZED` | 403 | User doesn't own the license |
| `INVALID_TRANSFER_TOKEN` | 400 | Transfer token is invalid or expired |
| `WRONG_RECIPIENT` | 403 | Transfer not intended for this user |
| `TRANSFER_EXPIRED` | 400 | Transfer token has expired |
| `NO_SUBSCRIPTION` | 400 | User has no active subscription |
| `ORG_NOT_FOUND` | 404 | Organization does not exist |
| `ORG_USER_LIMIT` | 400 | Organization user limit reached |
| `ORG_LICENSE_LIMIT` | 400 | Organization license limit reached |
| `ORG_INACTIVE` | 403 | Organization is deactivated |
| `USER_NOT_FOUND` | 404 | User does not exist |
| `USER_INACTIVE` | 403 | User is deactivated |
| `SLUG_EXISTS` | 400 | Organization slug already exists |
| `EMAIL_EXISTS` | 400 | User email already exists |
| `INVALID_ROLE` | 400 | Invalid role specified |
| `CANNOT_MODIFY_SELF` | 400 | Cannot modify own role/status |
| `INTERNAL_ERROR` | 500 | Server error |

---

## 🔧 Running Tests

```bash
# Run security tests
cd tests
./security_tests.sh

# Run feature tests (v2.0 features)
./feature_tests.sh

# Both tests require server running:
JWT_SECRET="your-32-char-secret-key-here123" ./src/main
```

---

## 📋 Database Schema (New Tables)

### usage_metrics
```sql
CREATE TABLE usage_metrics (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL,
  endpoint TEXT NOT NULL,
  request_count INTEGER DEFAULT 1,
  data_transferred INTEGER DEFAULT 0,
  response_time_ms REAL,
  timestamp TEXT DEFAULT CURRENT_TIMESTAMP
);
```

### transfer_requests
```sql
CREATE TABLE transfer_requests (
  transfer_id TEXT PRIMARY KEY,
  transfer_token TEXT UNIQUE NOT NULL,
  from_user_id TEXT NOT NULL,
  to_email TEXT NOT NULL,
  to_user_id TEXT,
  license_id TEXT NOT NULL,
  reason TEXT,
  status TEXT DEFAULT 'pending',
  expires_at TEXT NOT NULL,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  completed_at TEXT
);
```

### users (New Columns)
```sql
ALTER TABLE users ADD COLUMN totp_secret TEXT;
ALTER TABLE users ADD COLUMN totp_secret_temp TEXT;
ALTER TABLE users ADD COLUMN two_factor_enabled INTEGER DEFAULT 0;
```

### organizations (v2.1)
```sql
CREATE TABLE organizations (
  org_id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  slug TEXT UNIQUE NOT NULL,
  plan_type TEXT DEFAULT 'free',
  max_users INTEGER DEFAULT 5,
  max_licenses INTEGER DEFAULT 10,
  is_active INTEGER DEFAULT 1,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
  settings TEXT DEFAULT '{}'
);

-- Indexes for performance
CREATE INDEX idx_organizations_slug ON organizations(slug);
CREATE INDEX idx_organizations_is_active ON organizations(is_active);
```

### users (v2.1 - Multi-tenancy Columns)
```sql
ALTER TABLE users ADD COLUMN org_id TEXT REFERENCES organizations(org_id);
ALTER TABLE users ADD COLUMN role TEXT DEFAULT 'user';
ALTER TABLE users ADD COLUMN is_active INTEGER DEFAULT 1;
ALTER TABLE users ADD COLUMN last_login TEXT;

-- Indexes for performance
CREATE INDEX idx_users_org_id ON users(org_id);
CREATE INDEX idx_users_role ON users(role);
CREATE INDEX idx_users_is_active ON users(is_active);
```

### subscriptions (v2.1 - Multi-tenancy Columns)
```sql
ALTER TABLE subscriptions ADD COLUMN org_id TEXT REFERENCES organizations(org_id);

-- Index for tenant queries
CREATE INDEX idx_subscriptions_org_id ON subscriptions(org_id);
```

---

## 🏢 Multi-Tenancy Architecture

### Data Isolation Model

```
┌─────────────────────────────────────────────────────────────┐
│                     SUPERADMIN                              │
│              (Full System Access)                           │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────┐ │
│  │   Organization  │  │   Organization  │  │Organization │ │
│  │      Acme       │  │     Globex      │  │   Initech   │ │
│  │   (org-001)     │  │   (org-002)     │  │  (org-003)  │ │
│  ├─────────────────┤  ├─────────────────┤  ├─────────────┤ │
│  │ Admin: alice@   │  │ Admin: bob@     │  │Admin: carol@│ │
│  │ Users: 45/100   │  │ Users: 20/50    │  │Users: 10/25 │ │
│  │ Licenses: 120   │  │ Licenses: 80    │  │Licenses: 30 │ │
│  └─────────────────┘  └─────────────────┘  └─────────────┘ │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### Query Patterns

**Admin queries (tenant-isolated):**
```sql
-- Admin can only see their organization's data
SELECT * FROM users WHERE org_id = :admin_org_id;
SELECT * FROM licenses WHERE user_id IN (
  SELECT user_id FROM users WHERE org_id = :admin_org_id
);
```

**Superadmin queries (system-wide):**
```sql
-- Superadmin can see all data
SELECT * FROM users;
SELECT * FROM organizations;
```

---

## 🚀 Initial Setup Guide

### 1. Create System Organization

```sql
INSERT INTO organizations (
  org_id, name, slug, plan_type, max_users, max_licenses
) VALUES (
  'org-system-root',
  'System Administration',
  'system',
  'enterprise',
  999,
  9999
);
```

### 2. Create Superadmin User

```bash
# Generate bcrypt hash (cost 12)
# Use any bcrypt tool or the server's hashPassword function

# Example using Node.js:
node -e "const bcrypt = require('bcrypt'); bcrypt.hash('your-secure-password', 12).then(h => console.log(h))"

# Example output: $2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/X4.lN6sYHnZBvK7Wm
```

```sql
INSERT INTO users (
  user_id, email, password_hash, role, org_id, is_active
) VALUES (
  'admin-root-001',
  'superadmin@yourdomain.com',
  '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/X4.lN6sYHnZBvK7Wm',
  'superadmin',
  'org-system-root',
  1
);
```

### 3. First Login

```bash
curl -X POST http://localhost:3000/api/v1/admin/login \
  -H "Content-Type: application/json" \
  -d '{
    "email": "superadmin@yourdomain.com",
    "password": "your-secure-password"
  }'
```

### 4. Create First Organization

```bash
# Use the token from login response
curl -X POST http://localhost:3000/api/v1/admin/organizations \
  -H "Content-Type: application/json" \
  -H "x-admin-token: {superadmin-token}" \
  -d '{
    "name": "My Company",
    "slug": "my-company",
    "plan_type": "professional",
    "max_users": 50,
    "max_licenses": 100
  }'
```

### 5. Create Organization Admin

```bash
curl -X POST http://localhost:3000/api/v1/admin/users \
  -H "Content-Type: application/json" \
  -H "x-admin-token: {superadmin-token}" \
  -d '{
    "email": "admin@mycompany.com",
    "password": "secure-admin-password",
    "role": "admin",
    "org_id": "{org-id-from-step-4}"
  }'
```

---

## 📜 License

Apache License 2.0 - Copyright 2025 Gods & Golem, Inc.

---

**Generated**: 2025-12-01
**Version**: 2.1.0
**Changelog**:
- v2.1.0: Multi-tenancy, Admin management, Organization management, RBAC
- v2.0.0: 2FA/TOTP, License Transfer, Usage Analytics, Admin Dashboard
