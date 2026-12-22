#!/usr/bin/env bash
set -euo pipefail
./android/build.sh
python3 android/google/build.py
godot=${GODOT_BIN:-build/godot}
"$godot" --headless --path example --import 2>&1 | tee build/import.log
"$godot" --headless --path example --script test.gd 2>&1 | tee build/test.log
grep -q 'Desktop fallback passed' build/test.log
grep -q "Native dispatch passed" build/test.log
"$godot" --headless --path example --quit-after 3 2>&1 | tee build/demo.log
! grep -E '(SCRIPT )?ERROR:' build/{import,test,demo}.log || exit 1
python3 -m unittest discover -s tests -v
