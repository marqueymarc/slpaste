#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "Building universal release binary (arm64 + x86_64)..."
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build --show-bin-path -c release --arch arm64 --arch x86_64)"
BIN="$BIN_DIR/slpaste"

if [ -f "$BIN" ]; then
    echo "✅ Built universal binary at $BIN"
    file "$BIN"
else
    echo "❌ Expected universal binary not found at $BIN"
    exit 1
fi
