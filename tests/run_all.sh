#!/bin/sh
# Все проверки без окна. Путь к Godot 4.8 передаётся в GODOT.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . res://tests/core_test.tscn || exit 1
"$GODOT" --headless --fixed-fps 60 --path . res://tests/enemy_test.tscn || exit 1
"$GODOT" --headless --path . res://tests/net_test.tscn -- host &
host=$!
"$GODOT" --headless --path . res://tests/net_test.tscn -- client
client_code=$?
wait $host
host_code=$?
[ "$client_code" -eq 0 ] && [ "$host_code" -eq 0 ]
