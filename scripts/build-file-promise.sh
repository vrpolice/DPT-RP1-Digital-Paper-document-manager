#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
OUT="$ROOT/.native-build"
SOURCE="$ROOT/native/file-promise.mm"

[[ "$(uname -s)" == "Darwin" ]] || { echo "File Promise is available only on macOS." >&2; exit 1; }
[[ "$(uname -m)" == "arm64" ]] || { echo "File Promise build currently targets arm64." >&2; exit 1; }

NODE_PREFIX="$(dirname "$(dirname "$(command -v node)")")"
NODE_INCLUDE="$NODE_PREFIX/include/node"
[[ -f "$NODE_INCLUDE/node_api.h" ]] || { echo "Node N-API headers not found at $NODE_INCLUDE." >&2; exit 1; }

mkdir -p "$OUT"
xcrun clang++ -std=c++17 -arch arm64 -fobjc-arc -bundle -undefined dynamic_lookup \
  -framework Cocoa -framework UniformTypeIdentifiers -I"$NODE_INCLUDE" "$SOURCE" -o "$OUT/file-promise.node"
codesign --force --sign - "$OUT/file-promise.node"
echo "$OUT/file-promise.node"
