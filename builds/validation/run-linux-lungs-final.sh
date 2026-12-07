#!/usr/bin/env bash
cd /mnt/c/Users/Mae/Downloads/Invasion || exit 90
GODOT=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
timeout 180 "$GODOT" --headless --path . --script res://tests/lungs_minion_routing_test.gd >/mnt/c/Users/Mae/Downloads/Invasion/builds/validation/linux-lungs-routing-final.log 2>&1
status=$?
grep -E 'PASS|FAIL|ERROR|WARNING|ObjectDB|resources still' /mnt/c/Users/Mae/Downloads/Invasion/builds/validation/linux-lungs-routing-final.log | tail -20
exit "$status"