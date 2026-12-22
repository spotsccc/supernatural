# Общие классы

Через них части игры общаются друг с другом. Менять их можно только вместе с теми, кто ими пользуется: сначала написать в тред «Реализовать демку игры».

| Что | Где | Как пользоваться |
| --- | --- | --- |
| Урон | `game/core/damage_info.gd` | Хост создаёт `DamageInfo` и зовёт `цель.apply_damage(info)`. Метод есть у врагов, хитбоксов и игрока. Освящённый патрон — `is_blessed`. |
| Враг | `game/enemies/enemy.gd`, `enemy_stats.gd` | Все враги наследуют `Enemy` и лежат в группе `enemies`. Неуязвимость призрака и голема — в `_filter_damage`, пролёт пули насквозь — `lets_through(is_blessed)`, толчок игрока — `shove(direction, speed, stun)`: зовёт хост, кого нельзя сдвинуть, тот его не замечает. Подробнее в [enemies.md](enemies.md) и [strong_enemies.md](strong_enemies.md). |
| Круг из соли | `game/items/salt/` | Хост: `SaltCircle.place(tree, точка)`. |
| Тряска камеры | `game/effects/ground_shake.gd` | `GroundShake.at(tree, точка, сила, радиус)`, у каждого игрока своя. |
| Шум | `game/core/noise_bus.gd` | `NoiseBus.report(вид, точка)` из любого места. Враги на хосте слушают `noise_made` и спрашивают `noise.is_heard_at(...)`. |
| Дом | `game/core/house.gd` | Корень сцены дома, `bounds` охватывает подвал и второй этаж. `House.find_at(tree, точка)`. |
| Предметы | `game/items/` | Виды в `Items.ALL`, содержимое слота — `ItemStack`. На землю кладёт `WorldItemSpawner.drop(...)`. |
| Инвентарь | `game/player/components/inventory.gd` | Нода `Inventory` у игрока. Меняет только хост. |
| Взаимодействие | `game/core/interactable.gd` | Двери, сундуки, свечи, подъём напарника наследуют `Interactable`. Луч и кнопка живут у игрока. |
| Забег | `game/core/run_state.gd` | `RunState`: фаза, таймер, `run_seed`, выбранный сильный враг, итог. |
| Лобби и слоты | `game/network/lobby.gd` | `Lobby.slots`. Сигнал `bot_needed` просит бота. Подробнее в [network.md](network.md). |
| Появление игроков | `game/network/player_spawner.gd` | Места старта — `Marker3D` в группе `player_spawns`. |
| Боты | `game/bots/bot_director.gd` | Автозагрузка `Bots`. Бот — обычный `Player`, которого на хосте ведёт дочерний узел `BotBrain`. В тестах: `Bots.add_brain(player)`. Подробнее в [bots.md](bots.md). |
| Факел | `game/player/torch/hand_torch.gd` | Горит ли, решает `Player.is_torch_lit`, видят все. Сам факел — `player.torch`, группа `torches`. Свет и яркость — узел `Torch` в `player.tscn`. Вплотную к стене свой свет убавляется, в зале церкви тень даёт только свой факел. У чужих факелов радиус света меньше, это ради частоты кадров. |
| Итоги забега | `game/network/run_stats.gd` | Подъём: `RunStats.add_revive(id_спасателя, id_поднятого)`. Убийства считаются сами по сигналу `Enemy.died`. |
| Город | `game/world/town.gd` | Дома, лут, спящие и улики по зерну. Подробнее в [town.md](town.md). |
| Пробные сцены | `game/playtest/` | Дом, церковь и сильные враги без забега целиком. Подробнее в [playtests.md](playtests.md). |

Игроки лежат в группе `players`. Имя ноды — id игрока в сети, у ботов отрицательное число.
У игрока есть нода `Vitals` со свойствами `is_downed`, `is_dead` и сигналами `downed`, `revived`, `died`. Враги выбирают целью только тех, у кого оба свойства `false`.

Ночь собирает тред «Ночь в церкви» из трёх частей:

- враг: `enemy.start_night(точка_алтаря)` будит его и ведёт к алтарю. Хост зовёт метод дважды: с точкой входа в церковь, потом с точкой алтаря. Повторный вызов только меняет цель;
- город: `Marker3D` в группах `night_spawn` (край карты, откуда приходят волны), `altar`, `holy_water` (3 штуки), `whetstone`, `bell`; `Area3D` в группе `church_grounds` с маской 1 охватывает зал и пять метров вокруг него, где Тьма не ранит; `ReflectionProbe` в группе `church_air` — сам зал, по нему Тьма рисуется;
- ночь: сцена `game/night/night.tscn` лежит в корне города под именем `Night` с нулевым положением и по этим меткам ставит свои сцены алтаря, флаконов, точила и колокола.

Сцены врагов для волн указаны в `game/night/night_stats.tres`.

Входы в церковь — `Marker3D` в группе `church_entrance` с именами `Gate`, `SideDoor`, `Breach`. Голем входит только через `Gate`: проём не уже 2,6 м и не ниже 3 м.

Слои физики: 1 мир и игроки, 3 хитбоксы, 4 тела врагов, 5 ragdoll, 6 взаимодействие.

# Кто что правит

| Часть | Папки |
| --- | --- |
| Враги | `game/enemies/`, `game/effects/` |
| Оружие | `game/player/weapon/` |
| Игрок | `game/player/`, кроме `weapon/`; `game/items/`; `game/ui/hud/` |
| Город | `game/world/` |
| Ночь | `game/night/` |
| Лобби и сеть | `game/network/`, `game/ui/`, кроме `hud/` |
| Боты | `game/bots/` |
| Пробные сцены | `game/playtest/` |
| Общие классы | `game/core/`, `tests/`, `project.godot` — тред «Реализовать демку игры» |

Новую клавишу или автозагрузку в `project.godot` можно добавить самому, одной строкой, без пересохранения всего файла.

# Как сдавать работу

Pull request в `main`. До него: влить в себя свежую версию этой ветки, пройти `tests/run_all.sh`, добавить в `tests/` проверку своих правил.
