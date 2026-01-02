#!/bin/bash

# Start all services with IPv4

cd "$(dirname "$0")"

# Auth Service
cd auth-service
JWT_SECRET="test-secret-key-for-development-minimum-32-characters-long" \
DATABASE_PATH="../shared/database/licenses.db" \
AUTH_SERVICE_HOST="127.0.0.1" \
node src/standalone.js > auth.log 2>&1 &
echo "Auth Service started (PID: $!)"
AUTH_PID=$!

# Admin Service  
cd ../admin-service
DATABASE_PATH="../shared/database/licenses.db" \
ADMIN_SERVICE_HOST="127.0.0.1" \
ADMIN_USERNAME="admin" \
ADMIN_PASSWORD="admin123" \
node src/server.js > admin.log 2>&1 &
echo "Admin Service started (PID: $!)"
ADMIN_PID=$!

# Wait for services to start
sleep 3

# API Gateway
cd ../api-gateway
AUTH_SERVICE_URL="http://127.0.0.1:3001" \
ADMIN_SERVICE_URL="http://127.0.0.1:3002" \
GATEWAY_HOST="127.0.0.1" \
JWT_SECRET="test-secret-key-for-development-minimum-32-characters-long" \
node src/server.js > gateway.log 2>&1 &
echo "API Gateway started (PID: $!)"
GATEWAY_PID=$!

echo ""
echo "All services started!"
echo "Auth Service PID: $AUTH_PID"
echo "Admin Service PID: $ADMIN_PID"  
echo "API Gateway PID: $GATEWAY_PID"
