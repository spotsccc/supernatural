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

# С этой настройкой открытый редактор сам пересжимает текстуру, как только увидит её на модели.
# Когда их много, он может зависнуть, поэтому способ сжатия выбираем сразу.
waiting="$(grep -rl --include='*.import' --exclude-dir=.godot 'detect_3d/compress_to=1' .)"
if [ -n "$waiting" ]; then
	echo "НЕ СОШЛОСЬ: поставь detect_3d/compress_to=0, а для текстур моделей ещё compress/mode=2, и повтори импорт:"
	echo "$waiting"
	failed=1
fi

# Сцены, которые без роли не запускаются.
is_network_only() {
	case "$1" in *net_test.tscn | */lobby_test.tscn) return 0 ;; esac
	return 1
}

# На Linux с правами root каждой проверке по сети даём свою сеть: порт у всех один,
# а так они не мешают друг другу и идут одновременно. Иначе идут по очереди.
LOOPBACK_UP='import fcntl, socket, struct
fcntl.ioctl(socket.socket(), 0x8914, struct.pack("16sh", b"lo", 0x41))'
own_net=""
unshare -n python3 -c "$LOOPBACK_UP" 2> /dev/null && own_net=1

# Одна сцена в нескольких процессах, по процессу на роль.
run_roles() {
	scene="$1"
	shift
	pids=""
	for role in "$@"; do
		"$GODOT" --headless --path . "res://tests/$scene.tscn" -- "$role" 2>&1 &
		pids="$pids $!"
	done
	code=0
	for pid in $pids; do
		wait "$pid" || code=1
	done
	return $code
}

if [ "$1" = --roles ]; then
	shift
	python3 -c "$LOOPBACK_UP"
	run_roles "$@"
	exit $?
fi

run_network() {
	if [ -n "$own_net" ]; then
		{ unshare -n sh tests/run_all.sh --roles "$@" > "$LOGS/$1.net" 2>&1; echo $? > "$LOGS/$1.code"; } &
	else
		run_roles "$@" > "$LOGS/$1.net" 2>&1
		echo $? > "$LOGS/$1.code"
	fi
}

# Один процесс: имя журнала, сцена, аргументы после «--».
run_local() {
	name="$1"
	scene="$2"
	shift 2
	{ "$GODOT" --headless --fixed-fps 60 --quit-after 100000 --path . "res://$scene" -- "$@" > "$LOGS/$name.log" 2>&1; echo $? > "$LOGS/$name.code"; } &
}

for scene in tests/*_test.tscn; do
	is_network_only "$scene" && continue
	name="$(basename "$scene" .tscn)"
	if [ "$name" = town_test ]; then
		# Самая долгая проверка: 200 зёрен делим на четыре процесса.
		for first in 1 51 101 151; do
			run_local "${name}_$first" "$scene" 50 "$first"
		done
		continue
	fi
	run_local "$name" "$scene"
done
wait
for log in "$LOGS"/*.log; do
	cat "$log"
	# Скрипт с ошибкой разбора или зависшая проверка сами не выйдут: их остановит --quit-after, но с кодом 0.
	[ "$(cat "${log%.log}.code")" = 0 ] && ! grep -q "SCRIPT ERROR\|НЕ СОШЛОСЬ" "$log" || { echo "ПРОВАЛ: $(basename "$log" .log)"; failed=1; }
done

run_network net_test host client
run_network night_test host client
run_network strong_enemy_net_test host client
run_network player_net_test host client
run_network weapon_net_test host client
run_network lobby_test host stay leave
wait
for log in "$LOGS"/*.net; do
	cat "$log"
	[ "$(cat "${log%.net}.code")" = 0 ] && ! grep -q "SCRIPT ERROR" "$log" || { echo "ПРОВАЛ по сети: $(basename "$log" .net)"; failed=1; }
	if grep -q 'Node not found: "Town' "$log"; then
		echo "НЕ СОШЛОСЬ: хост создал что-то в городе раньше, чем его загрузил клиент"
		failed=1
	fi
done
exit $failed
