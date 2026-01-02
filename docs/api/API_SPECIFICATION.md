# License System - Unified API Specification

**Version**: 1.0.0
**Last Updated**: 2025-11-21
**Implementations**: JavaScript (Node.js), Nim

---

## Overview

This document defines the unified API specification implemented by both JavaScript and Nim versions of the License System. Both implementations provide 100% API compatibility.

## Base URL

```
http://localhost:3000/api/v1
```

## Authentication

The API uses JWT (JSON Web Tokens) for authentication. Tokens are obtained through the `/license/activate` endpoint and must be included in the `X-Activation-Key` header for protected endpoints.

---

## Endpoints

### 1. Health Check

#### `GET /health`

Check server health status.

**Response:**
```json
{
  "status": "ok",
  "timestamp": "2025-11-21T12:00:00Z"
}
```

---

### 2. License Activation

#### `POST /api/v1/license/activate`

Activate a license with email and password credentials.

**Request Body:**
```json
{
  "email": "user@example.com",
  "password": "password123",
  "client_id": "client-001",
  "device_fingerprint": "optional-device-id"
}
```

**Success Response (200):**
```json
{
  "status": "activated",
  "license_id": "uuid-v4",
  "activation_key": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "plan_type": "free|premium_monthly|enterprise_monthly",
  "expires_at": "2026-11-21T12:00:00Z",
  "message": "License activated successfully",
  "timestamp": 1763694494,
  "signature": "base64-encoded-signature"
}
```

**Error Responses:**

- **401 Unauthorized** - Invalid credentials
```json
{
  "error": "Invalid credentials",
  "code": "AUTH_FAILED"
}
```

- **404 Not Found** - No active subscription
```json
{
  "error": "No active subscription found",
  "code": "NO_SUBSCRIPTION"
}
```

- **429 Too Many Requests** - Rate limit exceeded (5 attempts per 15 minutes)
```json
{
  "error": "Too many login attempts",
  "code": "RATE_LIMIT_EXCEEDED",
  "retry_after": 900,
  "message": "Please try again in 15 minutes"
}
```

---

### 3. License Validation

#### `GET /api/v1/license/validate`

Validate an activation key and retrieve license information.

**Headers:**
```
X-Activation-Key: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
```

**Success Response (200):**
```json
{
  "status": "valid",
  "premium": true,
  "plan_type": "premium_monthly",
  "user_id": "user-001",
  "limits": {
    "maxRequestsPerHour": 1000,
    "maxMessageLength": 10000
  },
  "features": ["advanced_analytics", "priority_support"],
  "timestamp": 1763694494,
  "signature": "base64-encoded-signature"
}
```

**Error Responses:**

- **401 Unauthorized** - Missing or invalid token
```json
{
  "error": "Missing activation key",
  "code": "MISSING_KEY"
}
```

- **404 Not Found** - License not found
```json
{
  "error": "License not found",
  "code": "LICENSE_NOT_FOUND"
}
```

---

### 4. Echo Service

#### `POST /api/v1/service/echo`

Echo service with rate limiting and plan-based features.

**Headers:**
```
X-Activation-Key: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9... (optional)
```

**Request Body:**
```json
{
  "message": "Hello, World!"
}
```

**Success Response (200):**
```json
{
  "original": "Hello, World!",
  "echo": "[PREMIUM] HELLO, WORLD!",
  "length": 13,
  "plan": "premium_monthly",
  "timestamp": "2025-11-21T12:00:00Z",
  "premium_features_used": true,
  "sanitized": false,
  "signature": "base64-encoded-signature"
}
```

**Error Responses:**

- **429 Too Many Requests** - Rate limit exceeded
```json
{
  "error": "Rate limit exceeded",
  "code": "RATE_LIMIT_EXCEEDED",
  "limit": 100,
  "window": "1 hour"
}
```

- **400 Bad Request** - Message too long
```json
{
  "error": "Message too long",
  "code": "MESSAGE_TOO_LONG",
  "max_length": 1000
}
```

---

### 5. Admin Statistics

#### `GET /api/v1/admin/stats`

Retrieve server statistics (admin only).

**Headers:**
```
X-Admin-Token: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
```

**Success Response (200):**
```json
{
  "total_users": 3,
  "active_licenses": 3,
  "requests_today": 1234,
  "server_version": "1.0.0",
  "uptime_seconds": 86400
}
```

**Error Responses:**

- **401 Unauthorized** - Missing admin token
```json
{
  "error": "Admin authentication required",
  "code": "MISSING_ADMIN_TOKEN"
}
```

- **403 Forbidden** - Insufficient privileges
```json
{
  "error": "Admin role required",
  "code": "INSUFFICIENT_PRIVILEGES",
  "your_role": "user"
}
```

---

## Plan Types & Limits

### Free Tier
```json
{
  "maxRequestsPerHour": 100,
  "maxMessageLength": 1000,
  "features": []
}
```

### Premium Monthly
```json
{
  "maxRequestsPerHour": 1000,
  "maxMessageLength": 10000,
  "features": ["advanced_analytics", "priority_support"]
}
```

### Enterprise Monthly
```json
{
  "maxRequestsPerHour": 10000,
  "maxMessageLength": 100000,
  "features": ["advanced_analytics", "priority_support", "custom_integrations", "dedicated_account_manager"]
}
```

---

## Security

### Authentication
- **JWT Tokens**: HS256 algorithm with minimum 32-character secret
- **Token Expiry**: 30 days from issue
- **Password Hashing**: bcrypt with cost factor 12

### Rate Limiting
- **Login Attempts**: 5 per 15 minutes per email/IP
- **API Requests**: Plan-based (100-10000 per hour)
- **Response Headers**: Rate limit info in `X-RateLimit-*` headers

### Response Signatures
All responses include an HMAC-SHA256 signature for integrity verification:

```json
{
  "data": {...},
  "signature": "base64-encoded-hmac-sha256"
}
```

---

## Demo Accounts

For testing purposes, the following demo accounts are available:

| Email | Password | Plan Type |
|-------|----------|-----------|
| `free@example.com` | `password123` | Free |
| `premium@example.com` | `password123` | Premium Monthly |
| `enterprise@example.com` | `password123` | Enterprise Monthly |

---

## Implementation-Specific Notes

### JavaScript Implementation
- Uses Express.js framework
- SQLite3 database
- Response time: ~50ms (p50)

### Nim Implementation
- Uses Jester framework
- SQLite3 database (compatible with JavaScript version)
- Response time: ~30ms (p50)
- **Performance**: ~2x faster than JavaScript implementation

---

## Error Codes Reference

| Code | HTTP Status | Description |
|------|-------------|-------------|
| `AUTH_FAILED` | 401 | Invalid email or password |
| `NO_SUBSCRIPTION` | 404 | No active subscription found |
| `RATE_LIMIT_EXCEEDED` | 429 | Too many requests |
| `MISSING_KEY` | 401 | Missing activation key |
| `INVALID_TOKEN` | 401 | Invalid or expired token |
| `LICENSE_NOT_FOUND` | 404 | License not found in database |
| `MESSAGE_TOO_LONG` | 400 | Message exceeds plan limit |
| `INVALID_JSON` | 400 | Malformed JSON in request body |
| `INTERNAL_ERROR` | 500 | Unexpected server error |
| `MISSING_ADMIN_TOKEN` | 401 | Admin authentication required |
| `INSUFFICIENT_PRIVILEGES` | 403 | Admin role required |
| `LICENSE_CREATION_FAILED` | 500 | Failed to create license record |

---

## Compatibility

Both implementations provide **100% API compatibility**. Clients can switch between implementations without code changes.

### Database Compatibility
The SQLite database schema is identical in both implementations, allowing seamless migration.

### Token Compatibility
JWT tokens generated by one implementation can be validated by the other (if using the same `JWT_SECRET`).

---

## See Also

- [JavaScript Implementation](../../implementations/javascript/README.md)
- [Nim Implementation](../../implementations/nim/README.md)
- [Implementation Comparison](../comparison/IMPLEMENTATION_COMPARISON.md)

---

**Copyright © 2025 GodsGolemInc. All rights reserved.**
