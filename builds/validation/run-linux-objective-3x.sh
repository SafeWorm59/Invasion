#!/usr/bin/env bash
cd /mnt/c/Users/Mae/Downloads/Invasion || exit 90
GODOT=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
for attempt in 1 2 3; do
  timeout 180 "$GODOT" --headless --path . --script res://tests/multiplayer_arena_objective_test.gd >"/tmp/invasion-objective-$attempt.log" 2>&1
  status=$?
  echo "ATTEMPT=$attempt EXIT=$status"
  grep -E 'PASS|FAIL|ERROR|WARNING|ObjectDB|resources still|Leaked instance|Resource still' "/tmp/invasion-objective-$attempt.log" | tail -30
  test "$status" -eq 0 || exit "$status"
done