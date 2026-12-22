#!/bin/sh
# Все проверки без окна. Путь к Godot 4.8 передаётся в GODOT.
# Правила в одном процессе вписывать не нужно, хватает имени файла *_test.tscn:
# такие проверки идут одновременно и быстрее настоящего времени.
# Проверку по настоящей сети назови *net_test.tscn, а роли её процессов впиши в конец этого файла.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
LOGS="$(mktemp -d)"
trap 'rm -rf "$LOGS"' EXIT
failed=0

# Сцены, которые без роли не запускаются.
is_network_only() {
	case "$1" in *net_test.tscn | */lobby_test.tscn) return 0 ;; esac
	return 1
}

# Одна сцена в нескольких процессах, по процессу на роль. Идут по очереди: порт у всех один.
run_network() {
	scene="$1"
	shift
	log="$LOGS/net_$scene"
	: > "$log"
	pids=""
	for role in "$@"; do
		"$GODOT" --headless --path . "res://tests/$scene.tscn" -- "$role" >> "$log" 2>&1 &
		pids="$pids $!"
	done
	for pid in $pids; do
		wait "$pid" || { echo "ПРОВАЛ по сети: $scene"; failed=1; }
	done
	cat "$log"
	if grep -q 'Node not found: "Town' "$log"; then
		echo "НЕ СОШЛОСЬ: хост создал что-то в городе раньше, чем его загрузил клиент"
		failed=1
	fi
}

for scene in tests/*_test.tscn; do
	is_network_only "$scene" && continue
	name="$(basename "$scene" .tscn)"
	{ "$GODOT" --headless --fixed-fps 60 --quit-after 100000 --path . "res://$scene" > "$LOGS/$name.log" 2>&1; echo $? > "$LOGS/$name.code"; } &
done
wait
for log in "$LOGS"/*.log; do
	cat "$log"
	# Скрипт с ошибкой разбора сам не выйдет: его остановит --quit-after, но с кодом 0.
	[ "$(cat "${log%.log}.code")" = 0 ] && ! grep -q "SCRIPT ERROR" "$log" || { echo "ПРОВАЛ: $(basename "$log" .log)"; failed=1; }
done

run_network net_test host client
run_network night_test host client
run_network strong_enemy_net_test host client
run_network player_net_test host client
run_network weapon_net_test host client
run_network lobby_test host stay leave
exit $failed
