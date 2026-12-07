#!/usr/bin/env bash
# Build and run the QuantumScene unit tests.
#
# The scene renderer is pure (CoreGraphics/CoreText only), so the test target
# compiles Sources/QuantumScene.swift alone — no AppKit, no frameworks beyond
# what swiftc links by default on macOS.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BUILD="$ROOT/build/test"
mkdir -p "$BUILD"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "error: swiftc not found. Install Xcode Command Line Tools: xcode-select --install" >&2
  exit 1
fi

# swiftc only accepts top-level code in a file named main.swift, so stage the
# test entry point (same pattern as scripts/build.sh).
cp tests/test_main.swift "$BUILD/main.swift"

swiftc -target "$(uname -m)-apple-macosx14.0" \
  -module-cache-path "$ROOT/build/.module-cache" \
  Sources/QuantumColors.swift Sources/QuantumScene.swift "$BUILD/main.swift" \
  -o "$BUILD/TestScene"

"$BUILD/TestScene"
