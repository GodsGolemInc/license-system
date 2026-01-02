#!/bin/bash

# Build script for License System (Nim Implementation)

set -e  # Exit on error

echo "🚀 Building License System (Nim Implementation)"
echo "================================================"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Functions
function print_step() {
    echo -e "${GREEN}▶${NC} $1"
}

function print_error() {
    echo -e "${RED}✗${NC} $1"
}

function print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

function print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

# Check Nim installation
print_step "Checking Nim installation..."
if ! command -v nim &> /dev/null; then
    print_error "Nim is not installed. Please install Nim 2.0.0 or later."
    exit 1
fi

NIM_VERSION=$(nim --version | head -n 1 | awk '{print $4}')
print_success "Nim $NIM_VERSION found"

# Check Nimble installation
if ! command -v nimble &> /dev/null; then
    print_error "Nimble is not installed."
    exit 1
fi

# Generate ECDSA keys if not exist
print_step "Checking ECDSA keys..."
if [ ! -f "keys/private_key.pem" ]; then
    print_warning "Private key not found. Generating ECDSA P-256 key pair..."
    mkdir -p keys
    openssl ecparam -name prime256v1 -genkey -noout -out keys/private_key.pem
    openssl ec -in keys/private_key.pem -pubout -out keys/public_key.pem
    print_success "Keys generated successfully"
else
    print_success "Keys already exist"
fi

# Build Server
print_step "Building server..."
cd server
nimble install -d -y
nimble build
if [ $? -eq 0 ]; then
    print_success "Server built successfully → bin/license_server"
else
    print_error "Server build failed"
    exit 1
fi
cd ..

# Build Client (WebAssembly)
print_step "Building client (WebAssembly)..."
cd client-wasm
nimble install -d -y
nimble wasm
if [ $? -eq 0 ]; then
    print_success "Client WASM built successfully → browser-extension/wasm/license_client.js"
else
    print_warning "Client WASM build failed (may require additional configuration)"
fi
cd ..

# Create placeholder icons for browser extension
print_step "Creating placeholder icons..."
mkdir -p client-wasm/browser-extension/icons

if command -v convert &> /dev/null; then
    # ImageMagick available
    for size in 16 32 48 128; do
        if [ ! -f "client-wasm/browser-extension/icons/icon-${size}.png" ]; then
            convert -size ${size}x${size} xc:none -fill "#667eea" -draw "circle $((size/2)),$((size/2)) $((size/2)),0" \
                -gravity center -pointsize $((size/2)) -fill white -annotate +0+0 "L" \
                client-wasm/browser-extension/icons/icon-${size}.png
        fi
    done
    print_success "Icons created"
else
    print_warning "ImageMagick not found. Please create icons manually at client-wasm/browser-extension/icons/"
fi

echo ""
echo "================================================"
print_success "Build complete!"
echo ""
echo "📦 Next steps:"
echo ""
echo "1. Start the server:"
echo "   cd server && ./bin/license_server"
echo ""
echo "2. Load browser extension:"
echo "   - Open Chrome/Edge: chrome://extensions"
echo "   - Enable 'Developer mode'"
echo "   - Click 'Load unpacked'"
echo "   - Select: client-wasm/browser-extension/"
echo ""
echo "3. Test the system:"
echo "   - Click the extension icon"
echo "   - Login with: free@example.com / password123"
echo ""
print_warning "Note: ECDSA signature verification is currently using placeholder implementation."
print_warning "For production use, implement actual ECDSA P-256 signature verification."
echo ""
