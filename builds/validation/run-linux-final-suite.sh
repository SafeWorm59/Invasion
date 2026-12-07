#!/usr/bin/env bash
cd /mnt/c/Users/Mae/Downloads/Invasion || exit 90
export GODOT_BIN=/home/sertin13/.local/opt/godot-4.7-stable/Godot_v4.7-stable_linux.x86_64
timeout 600 bash scripts/ci/run_godot_tests.sh >/mnt/c/Users/Mae/Downloads/Invasion/builds/validation/linux-final-suite.log 2>&1
status=$?
printf 'LINUX_SUITE_EXIT=%s\n' "$status"
grep -E '^==>|PASS|FAIL|ERROR|WARNING|GODOT_TESTS_' /mnt/c/Users/Mae/Downloads/Invasion/builds/validation/linux-final-suite.log | tail -110
exit "$status"