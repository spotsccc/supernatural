#!/bin/sh
# Все проверки без окна. Путь к Godot 4.8 передаётся в GODOT.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . res://tests/core_test.tscn || exit 1
"$GODOT" --headless --fixed-fps 60 --path . res://tests/enemy_test.tscn || exit 1
"$GODOT" --headless --path . res://tests/night_test.tscn || exit 1

# Проверка по настоящей сети: хост и клиент в двух процессах.
run_pair() {
	"$GODOT" --headless --path . "$1" -- host &
	host=$!
	"$GODOT" --headless --path . "$1" -- client
	client_code=$?
	wait $host
	host_code=$?
	[ "$client_code" -eq 0 ] && [ "$host_code" -eq 0 ]
}

run_pair res://tests/net_test.tscn || exit 1
run_pair res://tests/night_test.tscn
