#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$PROJECT_DIR/build"

clang -fobjc-arc -O2 -Wall -Wextra -Wno-unused-parameter \
  -framework Foundation -lz \
  "$PROJECT_DIR/Sources/LCATCommon.m" \
  "$PROJECT_DIR/Sources/LCATZipArchive.m" \
  "$PROJECT_DIR/Tests/LCAnimeThemeTests.m" \
  -o "$PROJECT_DIR/build/lcat_host_tests"

"$PROJECT_DIR/build/lcat_host_tests"
