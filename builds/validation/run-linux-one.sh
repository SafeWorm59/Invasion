#!/usr/bin/env bash
cd /mnt/c/Users/Mae/Downloads/Invasion || exit 90
GODOT=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
timeout 180 "$GODOT" --headless --path . --script res://tests/arena_geometry_test.gd >/tmp/invasion-linux-one.log 2>&1
status=$?
printf 'LINUX_TEST_EXIT=%s\n' "$status"
printf '%s\n' '--- captured Godot output ---'
tail -80 /tmp/invasion-linux-one.log
exit "$status"
