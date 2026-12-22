#!/bin/sh
# Все проверки без окна. Путь к Godot 4.8 передаётся в GODOT.
# Новую проверку вписывать не нужно, хватает имени файла:
#   *_test.tscn      правила в одном процессе, такие идут одновременно и быстрее настоящего времени
#   *net_test.tscn   настоящая сеть, хост и клиент в двух процессах, по очереди: порт один
#   lobby_flow.tscn  весь путь игрока в трёх процессах
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
LOGS="$(mktemp -d)"
trap 'rm -rf "$LOGS"' EXIT
failed=0

# Одна сцена в нескольких процессах, по процессу на роль: run_roles сцена роль роль...
run_roles() {
	scene="$1"
	shift
	log="$LOGS/roles"
	: > "$log"
	pids=""
	for role in "$@"; do
		"$GODOT" --headless --path . "$scene" -- "$role" >> "$log" 2>&1 &
		pids="$pids $!"
	done
	code=0
	for pid in $pids; do
		wait "$pid" || code=1
	done
	cat "$log"
	# Такая ошибка значит, что хост создал что-то в городе раньше, чем его загрузил клиент.
	if grep -q -e 'Node not found: "Town' -e "SCRIPT ERROR" "$log"; then
		code=1
	fi
	return $code
}

for scene in tests/*_test.tscn; do
	case "$scene" in *net_test.tscn) continue ;; esac
	name="$(basename "$scene" .tscn)"
	{ "$GODOT" --headless --fixed-fps 60 --quit-after 100000 --path . "res://$scene" > "$LOGS/$name.log" 2>&1; echo $? > "$LOGS/$name.code"; } &
done
wait
for log in "$LOGS"/*.log; do
	cat "$log"
	# Скрипт с ошибкой разбора сам не выйдет: его остановит --quit-after, но с кодом 0.
	[ "$(cat "${log%.log}.code")" = 0 ] && ! grep -q "SCRIPT ERROR" "$log" || { echo "ПРОВАЛ: $(basename "$log" .log)"; failed=1; }
done

# night_test умеет работать и в одном процессе, и парой.
for scene in tests/*net_test.tscn tests/night_test.tscn; do
	run_roles "res://$scene" host client || { echo "ПРОВАЛ по сети: $scene"; failed=1; }
done
run_roles res://tests/lobby_flow.tscn host stay leave || { echo "ПРОВАЛ по сети: lobby_flow"; failed=1; }
exit $failed
