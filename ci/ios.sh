#!/usr/bin/env bash
set -euo pipefail
mkdir -p build
python3 -m venv build/venv
build/venv/bin/pip install scons==4.9.1
export GODOT_SOURCE="$PWD/build/engine"
git init -q "$GODOT_SOURCE"
git -C "$GODOT_SOURCE" fetch --depth=1 https://github.com/godotengine/godot.git ed1daf0bf001b61586d9930840f2f1394092c079
git -C "$GODOT_SOURCE" checkout --detach FETCH_HEAD
build/venv/bin/scons -C "$GODOT_SOURCE" platform=ios arch=arm64 target=template_release core/version_generated.gen.h core/object/gdvirtual.gen.h core/extension/gdextension_interface.gen.h core/disabled_classes.gen.h
./ios/build.sh
for a in example/ios/plugins/MobileServices/*.a; do
  xcrun lipo "$a" -verify_arch arm64
  xcrun nm -gU "$a" > build/symbols
  for s in bf_mobile_store_init bf_mobile_game_center bf_mobile_analytics_init; do grep -q "$s" build/symbols; done
done
