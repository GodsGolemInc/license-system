#!/bin/bash

# License System Setup Script
# Supports both JavaScript and Nim implementations

set -e  # Exit on error

echo "🚀 License System Setup"
echo "================================"
echo ""
echo "This project includes two implementations:"
echo "  1. JavaScript (Node.js) - Rapid development"
echo "  2. Nim - High performance"
echo "  3. Both implementations"
echo ""

# Function to setup JavaScript implementation
setup_javascript() {
    echo ""
    echo "📦 Setting up JavaScript Implementation..."
    echo "=========================================="

    # Check if Node.js is installed
    if ! command -v node &> /dev/null; then
        echo "❌ Node.js is not installed. Please install Node.js v18+ first."
        echo "   Visit: https://nodejs.org/"
        exit 1
    fi

    echo "✅ Node.js version: $(node --version)"

    # Install server dependencies
    echo ""
    echo "📦 Installing server dependencies..."
    cd implementations/javascript/server
    npm install
    echo "✅ Server dependencies installed"

    # Install client dependencies
    echo ""
    echo "📦 Installing client dependencies..."
    cd ../client
    npm install
    echo "✅ Client dependencies installed"

    # Install mock-server dependencies
    echo ""
    echo "📦 Installing mock-server dependencies..."
    cd ../mock-server
    npm install
    echo "✅ Mock-server dependencies installed"

    cd ../../..

    echo ""
    echo "✅ JavaScript implementation setup complete!"
    echo ""
    echo "To start the JavaScript server:"
    echo "  cd implementations/javascript/server"
    echo "  npm start"
}

# Function to setup Nim implementation
setup_nim() {
    echo ""
    echo "📦 Setting up Nim Implementation..."
    echo "===================================="

    # Check if Nim is installed
    if ! command -v nim &> /dev/null; then
        echo "❌ Nim is not installed. Please install Nim 2.0.0+ first."
        echo "   Visit: https://nim-lang.org/install.html"
        exit 1
    fi

    echo "✅ Nim version: $(nim --version | head -1)"

    # Check if nimble is installed
    if ! command -v nimble &> /dev/null; then
        echo "❌ Nimble is not installed (should come with Nim)."
        exit 1
    fi

    echo ""
    echo "📦 Installing Nim server dependencies..."
    cd implementations/nim/server
    nimble install -y
    echo "✅ Server dependencies installed"

    echo ""
    echo "🔨 Building Nim server..."
    nimble build
    echo "✅ Server built successfully"

    cd ../../..

    echo ""
    echo "✅ Nim implementation setup complete!"
    echo ""
    echo "To start the Nim server:"
    echo "  cd implementations/nim/server"
    echo "  JWT_SECRET=\"test-secret-key-for-development-minimum-32-characters-long\" ./bin/license_server"
}

# Interactive menu
if [ $# -eq 0 ]; then
    echo "Which implementation would you like to set up?"
    echo ""
    read -p "Enter choice [1-3]: " choice
else
    choice=$1
fi

case $choice in
    1)
        setup_javascript
        ;;
    2)
        setup_nim
        ;;
    3)
        setup_javascript
        setup_nim
        ;;
    *)
        echo "❌ Invalid choice. Please run again and select 1, 2, or 3."
        exit 1
        ;;
esac

echo ""
echo "================================"
echo "✅ Setup completed successfully!"
echo "================================"
echo ""
echo "📚 Documentation:"
echo "  - Project Overview: README.md"
echo "  - JavaScript Implementation: implementations/javascript/README.md"
echo "  - Nim Implementation: implementations/nim/README.md"
echo "  - API Specification: docs/api/API_SPECIFICATION.md"
echo "  - Implementation Comparison: docs/comparison/IMPLEMENTATION_COMPARISON.md"
echo ""
echo "🧪 Demo Accounts (both implementations):"
echo "  - free@example.com / password123 (Free tier)"
echo "  - premium@example.com / password123 (Premium tier)"
echo "  - enterprise@example.com / password123 (Enterprise tier)"
echo ""
