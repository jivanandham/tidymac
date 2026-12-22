#!/bin/bash
# Build TidyMac Rust library for SwiftUI integration
# Produces a universal (arm64 + x86_64) dylib

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OUTPUT_DIR="$PROJECT_DIR/TidyMac/Libraries"

echo "🔨 Building TidyMac Rust library..."

cd "$PROJECT_DIR"

# Rust may be installed without being on this shell's PATH yet.
if ! command -v cargo >/dev/null 2>&1 && [ -f "$HOME/.cargo/env" ]; then
    . "$HOME/.cargo/env"
fi
if ! command -v cargo >/dev/null 2>&1; then
    echo "❌ Rust is needed to build TidyMac, and cargo was not found."
    echo "   Install it from https://rustup.rs, open a new Terminal window and try again."
    exit 1
fi

# Build for current architecture (release)
cargo build --release

# Determine architecture
ARCH=$(uname -m)
if [ "$ARCH" = "arm64" ]; then
    DYLIB_PATH="$PROJECT_DIR/target/release/libtidymac.dylib"
else
    DYLIB_PATH="$PROJECT_DIR/target/release/libtidymac.dylib"
fi

# Create output directory
mkdir -p "$OUTPUT_DIR"

# Copy dylib and give it an @rpath install name
cp "$DYLIB_PATH" "$OUTPUT_DIR/libtidymac.dylib"
install_name_tool -id "@rpath/libtidymac.dylib" "$OUTPUT_DIR/libtidymac.dylib"

# Copy header
cp "$PROJECT_DIR/ffi/tidymac.h" "$OUTPUT_DIR/tidymac.h"

# Create module.modulemap for Swift
cat > "$OUTPUT_DIR/module.modulemap" << 'EOF'
module TidyMacFFI {
    header "tidymac.h"
    link "tidymac"
    export *
}
EOF

echo "✅ Built successfully!"
echo "   Library: $OUTPUT_DIR/libtidymac.dylib"
echo "   Header:  $OUTPUT_DIR/tidymac.h"
echo "   Module:  $OUTPUT_DIR/module.modulemap"
