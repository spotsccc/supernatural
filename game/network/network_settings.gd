class_name NetworkSettings
extends Resource
## Числа сети и лобби. Меняются в network_settings.tres.

@export var port: int = 7777
@export var max_players: int = 4
## Номер приложения в Steam. 480 — общее тестовое приложение Valve, своё стоит 100 $.
@export var steam_app_id: int = 480
## Сколько ждём ответа хоста при подключении, в секундах.
@export var connect_timeout: float = 15.0
## Сколько хост ждёт тех, кто ещё загружает город. Кто не успел, выходит, его место занимает бот.
@export var load_timeout: float = 60.0
## Пауза между концом забега и экраном итогов, чтобы увидеть последний момент.
@export var results_delay: float = 2.0
## Через сколько секунд экран итогов сам вернёт всех в лобби, если хост не нажал кнопку.
@export var results_timeout: float = 60.0
