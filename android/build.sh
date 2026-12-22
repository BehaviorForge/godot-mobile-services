#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
template="${GODOT_ANDROID_TEMPLATE:?Set GODOT_ANDROID_TEMPLATE to android_source.zip}"
jar_path="$sdk/platforms/android-${ANDROID_API:-35}/android.jar"
test -f "$jar_path" || { echo "Missing $jar_path" >&2; exit 1; }
out=example/addons/mobile_services
mkdir -p build "$out"
work=$(mktemp -d "$PWD/build/android.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
unzip -p "$template" libs/release/godot-lib.template_release.aar > "$work/godot.aar"
unzip -p "$work/godot.aar" classes.jar > "$work/godot.jar"
javac --release 11 -proc:none -classpath "$jar_path:$work/godot.jar" -d "$work/classes" android/MobileServices.java
jar cf "$work/classes.jar" -C "$work/classes" .
cp android/AndroidManifest.xml "$work/"
touch "$work/R.txt"
echo '-keep class org.behaviorforge.mobile.MobileServices { *; }' > "$work/proguard.txt"
(cd "$work"; zip -q MobileServices.aar AndroidManifest.xml classes.jar R.txt proguard.txt)
cp "$work/MobileServices.aar" "$out/"
