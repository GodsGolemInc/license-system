# 🌐 API Gateway (JavaScript/Express.js)

**Central entry point for all client requests in the Hybrid License System**

This is the **API Gateway microservice** in the hybrid implementation, written in JavaScript/Express.js for flexibility and rapid development.

---

## 🎯 Responsibilities

- ✅ Single entry point for all client requests
- ✅ Route requests to appropriate microservices (Auth, Admin)
- ✅ Rate limiting (IP-based and user-based)
- ✅ CORS configuration
- ✅ Unified logging and monitoring
- ✅ Error handling and response formatting
- ✅ Security headers (Helmet.js)
- ✅ Request/response compression

---

## 🚀 Quick Start

### Prerequisites

- **Node.js** 18.0.0+ ([download](https://nodejs.org/))
- **npm** 9.0.0+

### Installation

```bash
# Install dependencies
npm install

# Or use the shorthand
npm i
```

### Configuration

Create a `.env` file or set environment variables:

```bash
# Required
export GATEWAY_PORT=3000
export GATEWAY_HOST=0.0.0.0
export AUTH_SERVICE_URL=http://localhost:3001
export ADMIN_SERVICE_URL=http://localhost:3002
export SERVICE_SECRET="shared-secret-between-services"

# Optional (with defaults)
export CORS_ORIGINS="http://localhost:3000,http://localhost:3002"
export RATE_LIMIT_WINDOW_MS=900000  # 15 minutes
export RATE_LIMIT_MAX_REQUESTS=100
export LOG_LEVEL=info
export NODE_ENV=development
```

### Running

```bash
# Development mode (with auto-reload)
npm run dev

# Production mode
npm start

# Or directly
node src/server.js
```

---

## 📡 API Endpoints

### Health Check

```http
GET /health

Response:
{
  "service": "api-gateway",
  "status": "healthy",
  "version": "1.0.0",
  "timestamp": "2025-11-21T14:30:00Z",
  "uptime": 3600,
  "services": {
    "auth-service": {
      "url": "http://localhost:3001/health",
      "status": "healthy",
      "responseTime": 15
    },
    "admin-service": {
      "url": "http://localhost:3002/health",
      "status": "healthy",
      "responseTime": 12
    }
  }
}
```

### License Endpoints (→ Auth Service)

#### Activate License

```http
POST /api/v1/license/activate
Content-Type: application/json

{
  "email": "user@example.com",
  "password": "password123",
  "client_id": "browser-extension-001"
}
```

#### Validate License

```http
GET /api/v1/license/validate
X-Activation-Key: eyJhbGc...
```

### Service Endpoints (→ Auth Service)

#### Echo Service

```http
POST /api/v1/service/echo
Content-Type: application/json
X-Activation-Key: eyJhbGc... (optional)

{
  "message": "Hello, World!"
}
```

### Admin Endpoints (→ Admin Service)

#### Get Statistics

```http
GET /api/v1/admin/stats
```

#### Get Users

```http
GET /api/v1/admin/users?page=1&limit=10
```

#### Get User Details

```http
GET /api/v1/admin/users/:userId
```

#### Get Audit Logs

```http
GET /api/v1/admin/audit-logs?limit=50
```

---

## 🛡️ Security Features

### 1. Rate Limiting

- **Window**: 15 minutes (configurable)
- **Max Requests**: 100 per window (configurable)
- **Scope**: Per IP address
- **Exception**: Health checks are excluded

### 2. CORS Protection

- **Whitelist**: Configurable allowed origins
- **Credentials**: Enabled
- **Methods**: GET, POST, PUT, DELETE, OPTIONS
- **Headers**: Content-Type, Authorization, X-Activation-Key

### 3. Security Headers (Helmet.js)

- Content Security Policy
- HSTS (HTTP Strict Transport Security)
- X-Frame-Options
- X-Content-Type-Options
- X-XSS-Protection

### 4. Request Validation

- Body size limits (10MB)
- Request timeout (30 seconds)
- JSON parsing errors handled gracefully

### 5. Error Handling

- Centralized error handler
- No stack traces in production
- Sanitized error messages
- Proper HTTP status codes

---

## 🔧 Configuration Reference

| Variable | Default | Description |
|----------|---------|-------------|
| `GATEWAY_PORT` | 3000 | HTTP server port |
| `GATEWAY_HOST` | 0.0.0.0 | Bind address |
| `AUTH_SERVICE_URL` | http://localhost:3001 | Auth Service URL |
| `ADMIN_SERVICE_URL` | http://localhost:3002 | Admin Service URL |
| `SERVICE_SECRET` | (required) | Shared secret for inter-service auth |
| `CORS_ORIGINS` | localhost:3000,3002 | Comma-separated allowed origins |
| `RATE_LIMIT_WINDOW_MS` | 900000 | Rate limit window (15 min) |
| `RATE_LIMIT_MAX_REQUESTS` | 100 | Max requests per window |
| `LOG_LEVEL` | info | Log level (debug, info, warn, error) |
| `LOG_FORMAT` | combined | Morgan log format |
| `REQUEST_TIMEOUT` | 30000 | Request timeout (30 sec) |
| `NODE_ENV` | development | Environment (development, production) |

---

## 📁 Project Structure

```
api-gateway/
├── src/
│   ├── server.js           # Main server entry point
│   ├── config.js           # Configuration management
│   ├── middleware/         # Express middleware
│   │   ├── rateLimit.js    # Rate limiting
│   │   ├── logger.js       # Custom logging
│   │   └── errorHandler.js # Error handling
│   └── routes/             # Route handlers
│       ├── health.js       # Health checks
│       ├── auth.js         # Auth Service proxy
│       └── admin.js        # Admin Service proxy
├── package.json            # npm configuration
├── Dockerfile              # Docker build config
├── .env.example            # Environment template
└── README.md               # This file
```

---

## 🚦 Request Flow

```
Client Request
    ↓
API Gateway (Port 3000)
    ↓
Middleware Chain:
    1. Helmet (security headers)
    2. CORS (origin validation)
    3. Compression (gzip)
    4. Body Parser (JSON)
    5. Morgan/Logger (request logging)
    6. Rate Limiter (abuse protection)
    7. Timeout (request deadline)
    ↓
Route Handler:
    - /health → Health Check
    - /api/v1/license/* → Auth Service (Port 3001)
    - /api/v1/service/* → Auth Service (Port 3001)
    - /api/v1/admin/* → Admin Service (Port 3002)
    ↓
Upstream Service (Nim or JavaScript)
    ↓
Response
    ↓
Error Handler (if error)
    ↓
Client Response
```

---

## 🐳 Docker

### Build Image

```bash
docker build -t license-api-gateway:latest .
```

### Run Container

```bash
docker run -d \
  --name api-gateway \
  -p 3000:3000 \
  -e AUTH_SERVICE_URL=http://auth-service:3001 \
  -e ADMIN_SERVICE_URL=http://admin-service:3002 \
  -e SERVICE_SECRET="your-secret" \
  license-api-gateway:latest
```

### Docker Compose

See the main `docker-compose.yml` in the project root.

---

## 🧪 Testing

### Manual Testing

```bash
# Health check
curl http://localhost:3000/health

# License activation
curl -X POST http://localhost:3000/api/v1/license/activate \
  -H "Content-Type: application/json" \
  -d '{"email":"free@example.com","password":"password123","client_id":"test-001"}'

# License validation
curl http://localhost:3000/api/v1/license/validate \
  -H "X-Activation-Key: YOUR_JWT_TOKEN"
```

### Automated Tests

```bash
npm test
```

### Load Testing

```bash
# Using ApacheBench
ab -n 10000 -c 100 http://localhost:3000/health

# Using wrk
wrk -t4 -c100 -d30s http://localhost:3000/health
```

---

## 📊 Monitoring

### Logs

```bash
# View logs (development)
npm run dev

# View logs (Docker)
docker logs -f api-gateway

# View logs (Docker Compose)
docker-compose logs -f api-gateway
```

### Metrics

The API Gateway logs the following for each request:
- Timestamp
- HTTP method
- Path
- Status code
- Response time
- Client IP

Example log:
```
✅ [2025-11-21T14:30:00.000Z] POST /api/v1/license/activate - 200 - 45ms - ::1
```

---

## 🐛 Troubleshooting

### Gateway won't start

```bash
# Check if port is in use
lsof -i :3000

# Kill process using the port
kill -9 $(lsof -t -i :3000)

# Try different port
GATEWAY_PORT=8000 npm start
```

### Upstream service unavailable

```
Error: SERVICE_UNAVAILABLE
```

Solution: Check if Auth Service and Admin Service are running

```bash
# Check Auth Service
curl http://localhost:3001/health

# Check Admin Service
curl http://localhost:3002/health
```

### CORS errors

```
Access to fetch at 'http://localhost:3000/api/v1/license/activate'
from origin 'http://localhost:8080' has been blocked by CORS policy
```

Solution: Add the origin to CORS_ORIGINS

```bash
export CORS_ORIGINS="http://localhost:3000,http://localhost:3002,http://localhost:8080"
```

### Rate limit exceeded

```
Error: RATE_LIMIT_EXCEEDED
```

Solution: Wait for the rate limit window to reset or increase limits

```bash
export RATE_LIMIT_MAX_REQUESTS=200
export RATE_LIMIT_WINDOW_MS=600000  # 10 minutes
```

---

## 🚀 Production Deployment

### Checklist

- [ ] Use strong SERVICE_SECRET (32+ random characters)
- [ ] Configure CORS_ORIGINS whitelist
- [ ] Set NODE_ENV=production
- [ ] Enable HTTPS/TLS (use reverse proxy like nginx)
- [ ] Set up monitoring and alerts
- [ ] Configure log aggregation
- [ ] Set appropriate rate limits
- [ ] Use process manager (PM2, systemd)
- [ ] Configure firewall rules
- [ ] Set up load balancing (if needed)

### PM2 Deployment

```bash
# Install PM2
npm install -g pm2

# Start with PM2
pm2 start src/server.js --name api-gateway

# View logs
pm2 logs api-gateway

# Restart
pm2 restart api-gateway

# Stop
pm2 stop api-gateway
```

### Nginx Reverse Proxy

```nginx
server {
    listen 80;
    server_name api.example.com;

    location / {
        proxy_pass http://localhost:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_cache_bypass $http_upgrade;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

---

## 📚 Further Reading

- [Express.js Documentation](https://expressjs.com/)
- [Helmet.js Security](https://helmetjs.github.io/)
- [Rate Limiting Best Practices](https://www.npmjs.com/package/express-rate-limit)
- [CORS Guide](https://developer.mozilla.org/en-US/docs/Web/HTTP/CORS)
- [Node.js Production Best Practices](https://nodejs.org/en/docs/guides/nodejs-docker-webapp/)

---

## 📧 Support

For issues and questions:
- Main Documentation: [../README.md](../README.md)
- Auth Service: [../auth-service/README.md](../auth-service/README.md)
- Admin Service: [../admin-service/README.md](../admin-service/README.md)

---

**API Gateway - Hybrid License System v1.0.0**
