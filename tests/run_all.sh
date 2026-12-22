#!/bin/sh
# Все проверки без окна. Путь к Godot 4.8 передаётся в GODOT.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"

# Проверка в двух процессах: хост и клиент. Порт один, поэтому такие проверки идут по очереди.
run_pair() {
	"$GODOT" --headless --path . "$1" -- host &
	host=$!
	"$GODOT" --headless --path . "$1" -- client
	client_code=$?
	wait $host
	host_code=$?
	[ "$client_code" -eq 0 ] && [ "$host_code" -eq 0 ]
}

"$GODOT" --headless --path . res://tests/core_test.tscn || exit 1
"$GODOT" --headless --path . res://tests/night_test.tscn || exit 1
"$GODOT" --headless --fixed-fps 60 --path . res://tests/enemy_test.tscn || exit 1
"$GODOT" --headless --path . res://tests/player_test.tscn || exit 1
run_pair res://tests/net_test.tscn || exit 1
run_pair res://tests/night_test.tscn || exit 1
run_pair res://tests/player_net_test.tscn || exit 1
"$GODOT" --headless --fixed-fps 60 --path . res://tests/weapon_test.tscn || exit 1
run_pair res://tests/weapon_net_test.tscn || exit 1
