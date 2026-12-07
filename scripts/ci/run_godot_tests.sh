#!/usr/bin/env bash
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
FAILED=0
PASSED=0

while IFS= read -r test_file; do
	[[ -n "$test_file" ]] || continue
	printf '\n==> %s\n' "$test_file"
	if "$GODOT_BIN" --headless --path "$ROOT_DIR" --script "res://$test_file"; then
		PASSED=$((PASSED + 1))
	else
		status=$?
		printf 'FAIL: %s (exit %s)\n' "$test_file" "$status" >&2
		FAILED=$((FAILED + 1))
	fi
done < <(find "$ROOT_DIR/tests" -maxdepth 1 -type f -name '*_test.gd' -printf '%f\n' | sort | sed 's#^#tests/#')

if [[ -f "$ROOT_DIR/tests/minion_wall_probe.gd" ]]; then
	printf '\n==> tests/minion_wall_probe.gd\n'
	if "$GODOT_BIN" --headless --path "$ROOT_DIR" --script res://tests/minion_wall_probe.gd; then
		PASSED=$((PASSED + 1))
	else
		status=$?
		printf 'FAIL: tests/minion_wall_probe.gd (exit %s)\n' "$status" >&2
		FAILED=$((FAILED + 1))
	fi
fi

printf '\nGODOT_TESTS_PASSED=%s\nGODOT_TESTS_FAILED=%s\n' "$PASSED" "$FAILED"
[[ "$FAILED" -eq 0 ]]
