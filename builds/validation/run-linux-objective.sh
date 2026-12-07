#!/usr/bin/env bash
cd /mnt/c/Users/Mae/Downloads/Invasion || exit 90
GODOT=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
timeout 180 "$GODOT" --headless --path . --script res://tests/multiplayer_arena_objective_test.gd --verbose >/tmp/invasion-linux-objective-verbose.log 2>&1
status=$?
grep -E 'PASS|FAIL|ERROR|WARNING|ObjectDB|resources still|Leaked instance|Resource still|AudioStream|Ogg' /tmp/invasion-linux-objective-verbose.log | tail -60
exit "$status"
