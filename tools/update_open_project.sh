#!/bin/sh
# Обновить main в папке, которая открыта в редакторе Godot. Закрывать редактор не нужно.
#   GODOT=/путь/к/godot tools/update_open_project.sh /папка/проекта /папка/для/подготовки
# Новые текстуры, модели и звуки импортируем заранее в отдельной копии: когда редактор
# импортирует их сам, он может зависнуть. В проект приходят уже готовые файлы.
# Перед запуском останови игру и сохрани открытые сцены.
# После обновления сразу попроси редактор о полном сканировании (в godot-ai это filesystem_manage scan).
# Без него он при возврате в окно сам импортирует новые файлы из старых папок.
# BRANCH — ветка вместо main.
set -eu
GODOT="${GODOT:-godot}"
BRANCH="${BRANCH:-main}"
tools="$(cd "$(dirname "$0")" && pwd)"
project="$(cd "$1" && pwd)"
mkdir -p "$2"
stage="$(cd "$2" && pwd)/project"
stop() { echo "НЕ ОБНОВЛЕНО: $1" >&2; exit 1; }

# Игра догружает файлы по ходу, поэтому под ней ничего не меняем.
# Смотрим только на процессы самого Godot: чужая команда в терминале тоже может
# упоминать --remote-debug и папку проекта, например поиск по журналу.
check_game() {
	ps -axo pid=,comm= > "$stage.ps" || stop "не вижу список программ, не могу проверить, идёт ли игра"
	while read -r pid program; do
		case "${program##*/}" in [Gg]odot*) ;; *) continue ;; esac
		command="$(ps -p "$pid" -o command= || true)"
		case "$command" in *--remote-debug*) ;; *) continue ;; esac
		case "$command" in *"$project"*) stop "идёт игра, останови её (⌘.)" ;; esac
	done < "$stage.ps"
}

# project.godot, который отличается от прежнего только видом, а не настройками.
only_restyled() {
	[ "$1" = project.godot ] || return 1
	git show "$old:$1" > "$stage.before" && cp "$1" "$stage.now"
	"$GODOT" --headless -s "$tools/same_settings.gd" -- "$stage.before" "$stage.now" > /dev/null 2>&1
}

# Правки человека не трогаем. Файл, который уже совпадает с новым, не мешает:
# Godot сам переписывает .import и project.godot в свой вид.
check_edits() {
	git status --porcelain --untracked-files=all | cut -c4- > "$stage.edits"
	git diff --name-only HEAD "$target" > "$stage.incoming"
	while IFS= read -r file; do
		grep -qxF -- "$file" "$stage.incoming" || continue
		[ "$(git hash-object -- "$file" 2> /dev/null)" = "$(git rev-parse -q --verify "$target:$file")" ] \
			|| only_restyled "$file" || stop "в файле $file есть свои правки, а в main он тоже изменился"
	done < "$stage.edits"
}

cd "$project"
[ "$(git branch --show-current)" = "$BRANCH" ] || stop "открыта ветка не $BRANCH"
git fetch -q origin "$BRANCH"
target="$(git rev-parse FETCH_HEAD)"
old="$(git rev-parse HEAD)"
[ "$old" != "$target" ] || { echo "Уже свежий $BRANCH"; exit 0; }
git merge-base --is-ancestor HEAD "$target" || stop "в папке есть свои коммиты"
check_game
check_edits

# Копия на APFS почти не занимает места, а готовый импорт в ней уже есть.
if [ -e "$stage" ]; then
	[ -e "$stage.ours" ] || stop "папка $stage уже занята, убери её или выбери другую"
	rm -rf "${stage:?}"
fi
: > "$stage.ours"
cp -Rc "$project" "$stage" 2> /dev/null || cp -R "$project" "$stage"
(
	cd "$stage"
	git reset -q --hard "$target"
	"$GODOT" --headless --import --path . > "$stage.log" 2>&1
) || stop "импорт в копии не прошёл, журнал: $stage.log"
if grep -E "SCRIPT ERROR|Parse Error|Error importing|Failed loading" "$stage.log"; then
	stop "импорт в копии прошёл с ошибками, журнал: $stage.log"
fi
changed="$(git -C "$stage" status --porcelain --untracked-files=no)"
[ -z "$changed" ] || stop "импорт поменял файлы, их надо закоммитить в $BRANCH: $changed"

# Пока шёл импорт, могли запустить игру или что-то поправить.
check_game
check_edits
[ "$(git rev-parse HEAD)" = "$old" ] || stop "папку обновил кто-то ещё"

# Сначала готовый импорт, потом исходники: редактор увидит их уже вместе.
for file in "$stage"/.godot/imported/*; do
	here=".godot/imported/$(basename "$file")"
	cmp -s "$file" "$here" || cp -p "$file" "$here"
done
while IFS= read -r file; do
	grep -qxF -- "$file" "$stage.incoming" || continue
	# Чужих правок здесь уже нет, это проверено выше. Готовый файл не переписываем,
	# чтобы редактор не решил, что он изменился.
	if [ "$(git hash-object -- "$file")" = "$(git rev-parse "$target:$file")" ]; then git add -- "$file"; else git checkout -q -- "$file"; fi
done < "$stage.edits"
git merge -q --ff-only "$target"
echo "Обновлено: $(git log -1 --format='%h %s')"
reload=""
git diff --quiet "$old" "$target" -- addons || reload=1
only_restyled project.godot || reload=1
[ -z "$reload" ] || echo "НУЖНО: «Проект → Перезагрузить текущий проект», изменились настройки или плагины"
echo "Теперь попроси редактор пересканировать файлы (filesystem_manage scan) и перечитать открытые сцены:"
git diff --name-only "$old" "$target" -- '*.tscn' '*.scn'
