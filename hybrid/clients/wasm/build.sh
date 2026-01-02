#!/bin/bash

# Build script for Hybrid License WASM Client
# Compiles Nim code to WebAssembly using Emscripten

set -e  # Exit on error

echo "🔨 Building Hybrid License WASM Client..."

# Check if Emscripten is available
if ! command -v emcc &> /dev/null; then
    echo "❌ Error: Emscripten not found"
    echo "Please install and activate Emscripten SDK:"
    echo "  git clone https://github.com/emscripten-core/emsdk.git"
    echo "  cd emsdk"
    echo "  ./emsdk install latest"
    echo "  ./emsdk activate latest"
    echo "  source ./emsdk_env.sh"
    exit 1
fi

# Check if Nim is available
if ! command -v nim &> /dev/null; then
    echo "❌ Error: Nim compiler not found"
    echo "Please install Nim: https://nim-lang.org/install.html"
    exit 1
fi

# Create dist directory
mkdir -p dist

# Parse command line arguments
BUILD_TYPE="${1:-dev}"

if [ "$BUILD_TYPE" == "prod" ] || [ "$BUILD_TYPE" == "production" ]; then
    echo "📦 Building production version (optimized)..."
    nim c \
        -d:emscripten \
        -d:release \
        -d:danger \
        --opt:size \
        --passL:"-s EXPORTED_FUNCTIONS=['_malloc','_free']" \
        --passL:"-s ALLOW_MEMORY_GROWTH=1" \
        --passL:"-s MODULARIZE=1" \
        --passL:"-s EXPORT_NAME='createLicenseModule'" \
        -o:dist/license_client.js \
        src/wasm_client.nim

    echo "✅ Production build complete!"
    echo "   Output: dist/license_client.js, dist/license_client.wasm"

    # Show file sizes
    if command -v du &> /dev/null; then
        echo ""
        echo "📊 File sizes:"
        du -h dist/license_client.js
        du -h dist/license_client.wasm
    fi

    # Suggest compression
    echo ""
    echo "💡 Tip: Compress with gzip for smaller transfer size:"
    echo "   gzip -k dist/license_client.wasm"

else
    echo "🔧 Building development version (with debug info)..."
    nim c \
        -d:emscripten \
        --passL:"-s EXPORTED_FUNCTIONS=['_malloc','_free']" \
        --passL:"-s ALLOW_MEMORY_GROWTH=1" \
        --passL:"-s MODULARIZE=1" \
        --passL:"-s EXPORT_NAME='createLicenseModule'" \
        -o:dist/license_client.js \
        src/wasm_client.nim

    echo "✅ Development build complete!"
    echo "   Output: dist/license_client.js, dist/license_client.wasm"
fi

# Copy wrapper.js to dist for convenience
if [ -f src/wrapper.js ]; then
    cp src/wrapper.js dist/wrapper.js
    echo "   Wrapper: dist/wrapper.js"
fi

# Copy demo.html to dist for convenience
if [ -f demo.html ]; then
    cp demo.html dist/demo.html
    echo "   Demo: dist/demo.html"
fi

echo ""
echo "🚀 Build successful!"
echo ""
echo "To test the WASM client:"
echo "  1. Start a local HTTP server:"
echo "     python3 -m http.server 8080"
echo "  2. Open browser:"
echo "     http://localhost:8080/dist/demo.html"
echo ""
echo "Or use nimble:"
echo "  nimble demo"
