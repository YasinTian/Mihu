#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ARCH="${1:-arm64}"
case "$ARCH" in
  arm64|aarch64)
    GOARCH="arm64"
    TARGET="aarch64-linux-ohos"
    ABI_DIR="arm64-v8a"
    ;;
  amd64|x86_64)
    GOARCH="amd64"
    TARGET="x86_64-linux-ohos"
    ABI_DIR="x86_64"
    ;;
  *)
    echo "Unsupported arch: $ARCH (use arm64 or amd64)" >&2
    exit 1
    ;;
esac

OHOS_GO_ROOT="${OHOS_GO_ROOT:-$HOME/.local/share/ohos-go}"
OHOS_NATIVE_HOME="${OHOS_NATIVE_HOME:-/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/native}"

if [ ! -x "$OHOS_GO_ROOT/bin/go" ]; then
  echo "ohos-go not found at $OHOS_GO_ROOT/bin/go" >&2
  exit 1
fi

if [ ! -x "$OHOS_NATIVE_HOME/llvm/bin/clang" ]; then
  echo "OpenHarmony NDK clang not found at $OHOS_NATIVE_HOME/llvm/bin/clang" >&2
  exit 1
fi

OUT_DIR="$PROJECT_ROOT/entry/libs/$ABI_DIR"
INC_DIR="$PROJECT_ROOT/entry/src/main/cpp/include"
mkdir -p "$OUT_DIR" "$INC_DIR"

export GOOS="openharmony"
export GOARCH="$GOARCH"
export CGO_ENABLED="1"
export CC="$OHOS_NATIVE_HOME/llvm/bin/clang --target=$TARGET --sysroot=$OHOS_NATIVE_HOME/sysroot -D__MUSL__"
export CXX="$OHOS_NATIVE_HOME/llvm/bin/clang++ --target=$TARGET --sysroot=$OHOS_NATIVE_HOME/sysroot -D__MUSL__"
export AR="$OHOS_NATIVE_HOME/llvm/bin/llvm-ar"
export CGO_CFLAGS="-Wno-unused-command-line-argument"
export CGO_LDFLAGS="-Wl,-z,max-page-size=16384 -Wl,-soname,libmihomo_core.so"

echo "Building libmihomo_core.so for $ABI_DIR ($TARGET)..."
cd "$SCRIPT_DIR"
"$OHOS_GO_ROOT/bin/go" build \
  -buildmode=c-shared \
  -trimpath \
  -tags "with_gvisor,no_easytier,no_zerotier,no_tailscale,no_naive" \
  -ldflags "-s -w" \
  -o "$OUT_DIR/libmihomo_core.so" \
  .

cp -f "$OUT_DIR/libmihomo_core.h" "$INC_DIR/libmihomo_core.h"
cp -f "$SCRIPT_DIR/bridge.h" "$INC_DIR/bridge.h"
rm -f "$OUT_DIR/libmihomo_core.h"

echo "Built: $OUT_DIR/libmihomo_core.so"
ls -lh "$OUT_DIR/libmihomo_core.so"
