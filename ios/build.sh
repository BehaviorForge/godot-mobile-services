#!/bin/bash
# Match Apple device export templates, including their DEBUG_ENABLED ABI.
set -euo pipefail
cd "$(dirname "$0")"
: "${GODOT_SOURCE:?Set GODOT_SOURCE to the exact Godot source used by the iOS templates}"
src="$(cd "$GODOT_SOURCE" && pwd)"
if [[ ! -f "$src/core/version_generated.gen.h" && ! -f "$src/core/version_generated.gen.hpp" && ! -f "$src/core/object/gdvirtual.gen.inc" ]]; then
    echo "Generate the Godot iOS headers with SCons first. See README.md." >&2
    exit 1
fi
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
minimum_ios=16.0
target="arm64-apple-ios$minimum_ios"
mkdir -p ../build
export TMPDIR="$(cd ../build && pwd)/"
export CLANG_MODULE_CACHE_PATH="${TMPDIR}modules"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
out=../example/ios/plugins/MobileServices
mkdir -p "$out"
cp MobileServices.gdip "$out/"
xcrun --sdk iphoneos swiftc -target "$target" -sdk "$sdk" -swift-version 5 \
    -parse-as-library -O -module-name BFMobilePurchases -whole-module-optimization -emit-object MobileServices.swift GameCenter.swift -o "$tmp/store.o"
for variant in debug release; do
    flags=(-target "$target" -isysroot "$sdk" -I"$src" -I"$src/platform/ios" -std=c++17
        -fobjc-arc -fmodules -fcxx-modules -fno-exceptions -fno-rtti -O2
        -DIOS_ENABLED -DUNIX_ENABLED -DAPPLE_EMBEDDED_ENABLED -DAPPLE_ENABLED
        -DPTRCALL_ENABLED -DTYPED_METHOD_BIND -DNDEBUG)
    if [[ $variant == debug ]]; then
        flags+=(-DDEBUG_ENABLED)
    fi
    for part in bridge analytics; do
        xcrun --sdk iphoneos clang++ "${flags[@]}" -c "$part.mm" -o "$tmp/$part.o"
    done
    xcrun libtool -static -o "$out/MobileServices.$variant.a" "$tmp/store.o" "$tmp/bridge.o" "$tmp/analytics.o"
done
printf 'Built device-only iOS plugin in %s\n' "$out"
