#!/bin/bash

# Test Runner Script
# Starts services, runs tests, and generates reports

set -e

COLOR_GREEN='\033[0;32m'
COLOR_YELLOW='\033[1;33m'
COLOR_RED='\033[0;31m'
COLOR_BLUE='\033[0;34m'
COLOR_RESET='\033[0m'

echo -e "${COLOR_BLUE}🧪 Hybrid License System - Test Runner${COLOR_RESET}"
echo ""

# Parse arguments
TEST_TYPE="${1:-all}"  # all, integration, e2e
COVERAGE="${2:-false}"

cd "$(dirname "$0")"

# Step 1: Check if services are running
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 1: Checking Services"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

SERVICES_RUNNING=true

if ! curl -s http://localhost:3000/health > /dev/null 2>&1; then
    echo -e "${COLOR_YELLOW}⚠️  API Gateway not running${COLOR_RESET}"
    SERVICES_RUNNING=false
fi

if ! curl -s http://localhost:3001/health > /dev/null 2>&1; then
    echo -e "${COLOR_YELLOW}⚠️  Auth Service not running${COLOR_RESET}"
    SERVICES_RUNNING=false
fi

if ! curl -s http://localhost:3002/health > /dev/null 2>&1; then
    echo -e "${COLOR_YELLOW}⚠️  Admin Service not running${COLOR_RESET}"
    SERVICES_RUNNING=false
fi

if [ "$SERVICES_RUNNING" = false ]; then
    echo ""
    echo -e "${COLOR_YELLOW}Starting services...${COLOR_RESET}"
    cd ..
    docker-compose up -d
    cd tests

    echo "Waiting for services to be ready..."
    sleep 10

    # Verify services are now running
    if curl -s http://localhost:3000/health > /dev/null 2>&1; then
        echo -e "${COLOR_GREEN}✅ Services started successfully${COLOR_RESET}"
    else
        echo -e "${COLOR_RED}❌ Failed to start services${COLOR_RESET}"
        echo "Check logs with: docker-compose logs"
        exit 1
    fi
else
    echo -e "${COLOR_GREEN}✅ All services running${COLOR_RESET}"
fi

echo ""

# Step 2: Install dependencies if needed
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 2: Installing Dependencies"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ ! -d "node_modules" ]; then
    echo "Installing npm packages..."
    npm install
else
    echo -e "${COLOR_GREEN}✅ Dependencies already installed${COLOR_RESET}"
fi

echo ""

# Step 3: Run tests
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 3: Running Tests"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

case $TEST_TYPE in
  integration)
    echo "Running integration tests only..."
    if [ "$COVERAGE" = "true" ]; then
      npm run test:coverage -- integration/
    else
      npm run test:integration
    fi
    ;;

  e2e)
    echo "Running E2E tests only..."
    if [ "$COVERAGE" = "true" ]; then
      npm run test:coverage -- e2e/
    else
      npm run test:e2e
    fi
    ;;

  all|*)
    echo "Running all tests..."
    if [ "$COVERAGE" = "true" ]; then
      npm run test:coverage
    else
      npm test
    fi
    ;;
esac

TEST_EXIT_CODE=$?

echo ""

# Step 4: Display results
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 4: Results"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ $TEST_EXIT_CODE -eq 0 ]; then
    echo -e "${COLOR_GREEN}✅ All tests passed!${COLOR_RESET}"

    if [ "$COVERAGE" = "true" ]; then
        echo ""
        echo "Coverage report generated at:"
        echo "  coverage/lcov-report/index.html"
        echo ""
        echo "Open with: open coverage/lcov-report/index.html"
    fi
else
    echo -e "${COLOR_RED}❌ Some tests failed${COLOR_RESET}"
    echo "Check the output above for details"
fi

echo ""

exit $TEST_EXIT_CODE
