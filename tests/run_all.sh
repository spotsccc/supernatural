#!/bin/sh
# Все проверки без окна. Путь к Godot 4.8 передаётся в GODOT.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
failed=0

# Одна сцена в одном процессе.
run_single() {
	"$GODOT" --headless --path . "res://tests/$1.tscn" || failed=1
}

# Одна сцена в нескольких процессах, по процессу на роль: run_network сцена роль роль...
run_network() {
	scene="$1"
	shift
	: > "$LOG"
	pids=""
	for role in "$@"; do
		"$GODOT" --headless --path . "res://tests/$scene.tscn" -- "$role" >> "$LOG" 2>&1 &
		pids="$pids $!"
	done
	for pid in $pids; do
		wait "$pid" || failed=1
	done
	cat "$LOG"
	# Хост создал что-то раньше, чем клиент загрузил город.
	if grep -q 'Node not found: "Town' "$LOG"; then
		echo "НЕ СОШЛОСЬ: хост создал что-то в городе раньше, чем его загрузил клиент" >&2
		failed=1
	fi
}

run_single core_test
run_single steam_test
run_single night_test
run_network net_test host client
run_network night_test host client
run_network lobby_test host stay leave
exit $failed
