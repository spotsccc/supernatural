#!/bin/sh
# Все проверки без окна. Путь к Godot 4.8 передаётся в GODOT.
# Новую проверку вписывать не нужно, хватает имени файла:
#   *_test.tscn      правила в одном процессе, такие идут одновременно и быстрее настоящего времени
#   *net_test.tscn   настоящая сеть, хост и клиент в двух процессах, по очереди: порт один
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
LOGS="$(mktemp -d)"
trap 'rm -rf "$LOGS"' EXIT
failed=0

run_pair() {
	"$GODOT" --headless --path . "$1" -- host &
	host=$!
	"$GODOT" --headless --path . "$1" -- client
	client_code=$?
	wait $host
	host_code=$?
	[ "$client_code" -eq 0 ] && [ "$host_code" -eq 0 ]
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
	run_pair "res://$scene" || { echo "ПРОВАЛ по сети: $scene"; failed=1; }
done
exit $failed
