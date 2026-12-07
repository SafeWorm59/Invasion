#!/usr/bin/env bash
set -euo pipefail
cd /mnt/c/Users/Mae/Downloads/Invasion
GODOT=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
for attempt in 1 2 3; do
  timeout 180 "$GODOT" --headless --path . --script res://tests/multiplayer_arena_objective_test.gd >"/mnt/c/Users/Mae/Downloads/Invasion/builds/validation/linux-objective-repeat-$attempt.log" 2>&1
  status=$?
  grep -E 'PASS|FAIL|ERROR|WARNING|ObjectDB|resources still' "/mnt/c/Users/Mae/Downloads/Invasion/builds/validation/linux-objective-repeat-$attempt.log" | tail -12
  test "$status" -eq 0
  if grep -qE 'ObjectDB instances were leaked|resources still in use' "/mnt/c/Users/Mae/Downloads/Invasion/builds/validation/linux-objective-repeat-$attempt.log"; then exit 5; fi
done