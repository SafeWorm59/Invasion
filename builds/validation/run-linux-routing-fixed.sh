#!/usr/bin/env bash
cd /mnt/c/Users/Mae/Downloads/Invasion || exit 90
GODOT=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
timeout 180 "$GODOT" --headless --path . --script res://tests/lungs_minion_routing_test.gd --verbose >/tmp/invasion-linux-routing-fixed.log 2>&1
status=$?
grep -E 'PASS|FAIL|ERROR|WARNING|ObjectDB|resources still|Leaked instance|Resource still|LUNGS_MINION' /tmp/invasion-linux-routing-fixed.log | tail -40
exit "$status"
