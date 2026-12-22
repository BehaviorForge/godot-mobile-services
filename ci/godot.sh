#!/usr/bin/env bash
set -euo pipefail
mkdir -p build
cd build
base=https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable
fetch() {
  curl --retry 3 -fsSL "${base}_$1" -o "$1"
  echo "$2  $1" | sha256sum -c -
}
fetch linux.x86_64.zip cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4
unzip -qo linux.x86_64.zip
mv Godot_v4.7.2-stable_linux.x86_64 godot
fetch export_templates.tpz f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011
unzip -p export_templates.tpz templates/android_source.zip > android_source.zip
