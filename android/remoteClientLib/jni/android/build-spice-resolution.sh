#!/usr/bin/env bash
# Builds the thin libspice-resolution.so JNI shim (arm64-v8a) used to request a remote
# resolution over the SPICE main channel. Only needs the NDK: every spice/glib symbol is
# resolved at run time from the already-loaded libraries.
set -euo pipefail

NDK="${ANDROID_NDK_HOME:-/opt/homebrew/share/android-commandlinetools/ndk/28.2.13676358}"
API="${API_LEVEL:-23}"
CC="$NDK/toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android${API}-clang"

if [ ! -x "$CC" ]; then
    echo "compiler not found: $CC" >&2
    echo "set ANDROID_NDK_HOME to your NDK path" >&2
    exit 1
fi

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$SRC_DIR/../../../app/src/main/jniLibs/arm64-v8a"
# libspice.so (aSPICE glue) and libgstreamer_android.so (glib/gobject) are already packaged
# in the APK; link against them instead of resolving their symbols at run time.
SPICE_LIB_DIR="$SRC_DIR/../../../remoteClientLib/src/main/jniLibs/arm64-v8a"

mkdir -p "$OUT_DIR"
"$CC" -shared -fPIC -O2 -Wall -Wextra \
    -Wl,-z,max-page-size=16384 \
    -o "$OUT_DIR/libspice-resolution.so" \
    "$SRC_DIR/spice-resolution.c" \
    -L"$SPICE_LIB_DIR" -lspice -lgstreamer_android \
    -llog
echo "built $OUT_DIR/libspice-resolution.so"
