#!/usr/bin/env bash
cd /mnt/c/Users/Mae/Downloads/Invasion || exit 90
GODOT_BIN=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
export GODOT_BIN
(timeout 600 bash scripts/ci/run_godot_tests.sh >/tmp/invasion-linux-suite.log 2>&1)
status=$?
printf 'LINUX_SUITE_EXIT=%s\n' "$status"
printf '%s\n' '--- suite summary / failures ---'
grep -E '^==>|PASS|FAIL|ERROR|WARNING|GODOT_TESTS_' /tmp/invasion-linux-suite.log | tail -100
exit "$status"
