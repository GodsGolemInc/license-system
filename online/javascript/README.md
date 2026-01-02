# License System - JavaScript Implementation

## Overview

This is the **original JavaScript/Node.js implementation** of the License System. It provides a RESTful API for license management, authentication, and validation.

## Technology Stack

- **Runtime**: Node.js v18+
- **Framework**: Express.js
- **Database**: SQLite3
- **Authentication**: JWT (JSON Web Tokens)
- **Password Hashing**: bcrypt
- **Cryptography**: ECDSA P-256 signatures

## Directory Structure

```
implementations/javascript/
├── server/                 # Main server implementation
│   ├── src/               # Source code
│   │   ├── routes/        # API route handlers
│   │   ├── services/      # Business logic services
│   │   ├── models/        # Database models
│   │   └── utils/         # Utility functions
│   ├── keys/              # RSA key pairs for signing
│   ├── package.json       # Dependencies
│   └── .env              # Environment configuration
└── mock-server/           # Mock server for testing
    └── src/              # Mock server source
```

## Quick Start

### Prerequisites

- Node.js v18 or higher
- npm or yarn

### Installation

```bash
cd implementations/javascript/server
npm install
```

### Environment Configuration

Create a `.env` file in the `server/` directory:

```env
PORT=3000
JWT_SECRET=your-super-secret-jwt-key-min-32-chars
DB_PATH=./license_system.db
PRIVATE_KEY_PATH=./keys/private_key.pem
PUBLIC_KEY_PATH=./keys/public_key.pem
```

### Generate RSA Keys

```bash
cd server/keys
# Generate private key
openssl ecparam -genkey -name prime256v1 -noout -out private_key.pem

# Generate public key from private key
openssl ec -in private_key.pem -pubout -out public_key.pem
```

### Running the Server

```bash
# Development mode with auto-reload
npm run dev

# Production mode
npm start
```

The server will start on `http://localhost:3000`.

## API Endpoints

### Authentication

#### POST `/api/v1/license/activate`
Activate a license with email and password.

**Request:**
```json
{
  "email": "user@example.com",
  "password": "password123",
  "client_id": "client-001",
  "device_fingerprint": "optional-device-id"
}
```

**Response:**
```json
{
  "status": "activated",
  "license_id": "uuid",
  "activation_key": "jwt-token",
  "plan_type": "free|premium_monthly|enterprise_monthly",
  "expires_at": "2026-11-21T12:00:00Z",
  "message": "License activated successfully",
  "timestamp": 1763694494,
  "signature": "base64-signature"
}
```

### Validation

#### GET `/api/v1/license/validate`
Validate an activation key.

**Headers:**
```
X-Activation-Key: jwt-token
```

**Response:**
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
  "features": ["feature1", "feature2"],
  "timestamp": 1763694494,
  "signature": "base64-signature"
}
```

### Service API

#### POST `/api/v1/service/echo`
Echo service with rate limiting.

**Request:**
```json
{
  "message": "Hello, World!"
}
```

**Response:**
```json
{
  "original": "Hello, World!",
  "echo": "[PREMIUM] HELLO, WORLD!",
  "length": 13,
  "plan": "premium_monthly",
  "timestamp": "2025-11-21T12:00:00Z",
  "premium_features_used": true,
  "sanitized": false,
  "signature": "base64-signature"
}
```

## Demo Accounts

The system includes three demo accounts for testing:

| Email | Password | Plan Type |
|-------|----------|-----------|
| `free@example.com` | `password123` | Free |
| `premium@example.com` | `password123` | Premium Monthly |
| `enterprise@example.com` | `password123` | Enterprise Monthly |

## Security Features

✅ **Implemented Security Measures:**

1. **Password Hashing**: bcrypt with cost factor 12
2. **JWT Authentication**: Secure token-based authentication
3. **Rate Limiting**: 5 login attempts per 15 minutes per email/IP
4. **XSS Protection**: Input sanitization for all user inputs
5. **HMAC-SHA256 Signatures**: Response integrity verification
6. **Environment Variables**: No hardcoded secrets
7. **Admin Authentication**: Role-based access control

## Testing

```bash
# Run tests
npm test

# Run tests with coverage
npm run test:coverage

# Test demo accounts
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{"email":"free@example.com","password":"password123","client_id":"test"}'
```

## Development

### Code Structure

- **Routes** (`src/routes/`): API endpoint definitions
- **Services** (`src/services/`): Business logic and database operations
- **Models** (`src/models/`): Data models and schemas
- **Utils** (`src/utils/`): Cryptography, validation, and helper functions

### Adding New Endpoints

1. Create a new route file in `src/routes/`
2. Implement the business logic in `src/services/`
3. Register the route in the main server file
4. Add tests in `tests/`

## Performance

- **Throughput**: ~1000 requests/second (single instance)
- **Response Time**: ~50ms (p50), ~100ms (p99)
- **Database**: SQLite3 (suitable for up to 100,000 licenses)

For production deployments with higher throughput requirements, consider:
- Using PostgreSQL or MySQL instead of SQLite
- Load balancing across multiple instances
- Redis for session management and rate limiting

## Troubleshooting

### Common Issues

**Issue**: "JWT_SECRET not set"
**Solution**: Set the `JWT_SECRET` environment variable in `.env`

**Issue**: "Database file not found"
**Solution**: The database will be created automatically on first run

**Issue**: "Port 3000 already in use"
**Solution**: Change the `PORT` in `.env` or kill the process using port 3000

## Migration to Nim

For information about migrating to the Nim implementation, see:
- [Nim Implementation README](../nim/README.md)
- [Implementation Comparison](../../docs/comparison/IMPLEMENTATION_COMPARISON.md)

## License

Copyright © 2025 GodsGolemInc. All rights reserved.

## Support

For issues and questions:
- GitHub Issues: [Create an issue](https://github.com/GodsGolemInc/license-system/issues)
- Documentation: See `../../docs/` directory
