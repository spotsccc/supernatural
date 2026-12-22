class_name Hud
extends CanvasLayer
## Экран своего игрока: здоровье, выносливость, слоты, патроны, подсказка, таймер фазы, напарники.
## Только показывает: ничего не решает и ничего не шлёт. У чужих игроков удаляется.

const HURT_ALPHA: float = 0.4
const HURT_FADE: float = 0.5
const LOW_HEALTH: float = 0.3
const COLOR_HEALTH: Color = Color("b8443c")
const COLOR_HEALTH_LOW: Color = Color("ef5a4a")
const COLOR_STAMINA: Color = Color("c9b37e")
const COLOR_EXHAUSTED: Color = Color("6f6757")
const COLOR_TEXT: Color = Color("e6dfd0")
const COLOR_URGENT: Color = Color("f0a24e")
## С этой секунды таймер фазы подсвечивается.
const URGENT_TIME: float = 30.0

const PHASE_TITLES: Dictionary[RunState.Phase, String] = {
	RunState.Phase.DAY: "День",
	RunState.Phase.DUSK: "Сумерки",
	RunState.Phase.WAVE_1: "Ночь, волна 1 из 3",
	RunState.Phase.WAVE_2: "Ночь, волна 2 из 3",
	RunState.Phase.WAVE_3: "Ночь, волна 3 из 3",
}

## Сколько раз предупреждаем, что факел будит спящего. Дальше игрок уже знает.
const TORCH_WARNINGS: int = 3

## Игрок уже зажигал факел, клавишу больше не подсказываем. Помним между забегами.
static var _knows_torch: bool = false
static var _warnings_left: int = TORCH_WARNINGS

var _was_warning: bool = false
var _player: Player
var _slots: Array[SlotView] = []
var _hurt_tween: Tween

@onready var _alive: Control = %Alive
@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_label: Label = %HealthLabel
@onready var _stamina_bar: ProgressBar = %StaminaBar
@onready var _moves: MovesView = %Moves
@onready var _slot_row: HBoxContainer = %SlotRow
@onready var _ammo: Label = %Ammo
@onready var _ammo_note: Label = %AmmoNote
@onready var _prompt: Label = %Prompt
@onready var _prompt_hint: Label = %PromptHint
@onready var _hold_bar: ProgressBar = %HoldBar
@onready var _phase: Label = %Phase
@onready var _timer: Label = %Timer
@onready var _hurt: ColorRect = %Hurt
@onready var _downed: Control = %Downed
@onready var _downed_text: Label = %DownedText
@onready var _downed_time: Label = %DownedTime
@onready var _spectate: Label = %Spectate
@onready var _crosshair: Control = %Crosshair
@onready var _phase_plate: Panel = %PhasePlate
@onready var _team: VBoxContainer = %Team
@onready var _team_plate: PanelContainer = %TeamPlate
@onready var _ping_layer: PingLayer = %PingLayer


func _ready() -> void:
	# Пока игрок не назвал себя, экран пуст: у чужих игроков он так и не появится.
	visible = false
	set_process(false)


func setup(player: Player) -> void:
	_player = player
	_ping_layer.setup(player)
	for i in Inventory.SLOTS:
		var view := SlotView.new()
		view.setup(i)
		_slot_row.add_child(view)
		_slots.append(view)
	player.inventory.changed.connect(_update_slots)
	player.inventory.selected_changed.connect(_update_slots)
	player.vitals.damaged.connect(_flash_hurt)
	_moves.setup({"Толчок": player.shover.charges, "Рывок": player.dodger.charges})
	_update_slots()
	visible = true
	set_process(true)


func _process(_delta: float) -> void:
	var vitals: Vitals = _player.vitals
	_alive.visible = not vitals.is_dead
	_crosshair.visible = vitals.is_active()
	_update_bars(vitals)
	_update_prompt()
	_update_phase()
	_update_downed(vitals)
	_update_team()
	_spectate.visible = vitals.is_dead
	if vitals.is_dead:
		var watched: Player = _player.spectator.target
		_spectate.text = "Живых не осталось" if watched == null \
			else "Вы погибли. Наблюдение: %s\nЛКМ — следующий" % get_title(watched)


## Имя игрока или его номер по порядку появления.
static func get_title(player: Player) -> String:
	return player.display_name if not player.display_name.is_empty() \
		else "Игрок %d" % (player.get_index() + 1)


static func format_time(seconds: float) -> String:
	var whole: int = ceili(seconds)
	return "%d:%02d" % [floori(whole / 60.0), whole % 60]


func _update_bars(vitals: Vitals) -> void:
	var share: float = float(vitals.health) / _player.stats.max_health
	_health_bar.value = share
	_health_bar.self_modulate = COLOR_HEALTH_LOW if share <= LOW_HEALTH else COLOR_HEALTH
	_health_label.text = str(vitals.health)
	_stamina_bar.value = vitals.stamina / _player.stats.max_stamina
	_stamina_bar.self_modulate = COLOR_EXHAUSTED if vitals.is_exhausted else COLOR_STAMINA


func _update_slots() -> void:
	var inventory: Inventory = _player.inventory
	for i in _slots.size():
		_slots[i].show_stack(inventory.get_slot(i), i == inventory.selected)
	var held: ItemStack = inventory.get_selected()
	_ammo.text = ""
	_ammo_note.text = ""
	if held == null:
		return
	if Items.get_data(held.id).slot == ItemData.Slot.GUN:
		_ammo.text = "%d / %d" % [held.loaded, inventory.count_of(StringName("ammo_" + held.id))]
		if held.loaded_blessed > 0:
			_ammo_note.text = "освящено: %d" % held.loaded_blessed
	elif held.id == &"chainsaw":
		_ammo.text = "%.1f с" % held.fuel
		_ammo_note.text = "бензин"
	elif held.sharp_hits > 0:
		_ammo.text = str(held.sharp_hits)
		_ammo_note.text = "заточенных ударов"


func _update_prompt() -> void:
	var interactor: Interactor = _player.interactor
	var target: Interactable = interactor.target if is_instance_valid(interactor.target) else null
	var progress: float = interactor.get_progress()
	_prompt.text = ""
	_prompt_hint.text = ""
	if _player.bandager.is_bandaging:
		_prompt.text = "Перевязка"
		progress = _player.bandager.get_progress()
	elif target != null and _player.can_act():
		_prompt.text = "[%s] %s" % [_get_key(&"interact"), target.get_prompt(_player)]
		if target.has_quiet_way:
			_prompt_hint.text = "удерживать — тихо"
		elif target.hold_time > 0.0:
			_prompt_hint.text = "удерживать"
	elif _player.salt_placer.is_held() and _player.can_act():
		_prompt_hint.text = "ЛКМ — насыпать круг из соли"
	elif _is_torch_warning():
		_prompt.text = "[%s] погасить факел" % _get_key(&"torch")
		_prompt_hint.text = "свет его будит"
	elif _player.bandager.can_bandage() and _player.vitals.health <= _player.stats.max_health / 2.0:
		_prompt_hint.text = "[%s] удерживать — перевязаться" % _get_key(&"bandage")
	elif _needs_torch_hint():
		_prompt_hint.text = "[%s] зажечь факел" % _get_key(&"torch")
	_hold_bar.visible = progress > 0.0
	_hold_bar.value = progress


func _is_torch_warning() -> bool:
	var is_waking: bool = _player.torch.is_waking_someone() and _player.can_act()
	if _was_warning and not is_waking:
		_warnings_left -= 1
	_was_warning = is_waking
	return is_waking and _warnings_left > 0


## Темно там, где нет солнца: под крышей и ночью.
func _needs_torch_hint() -> bool:
	if _player.is_torch_lit:
		_knows_torch = true
	if _knows_torch or not _player.can_act():
		return false
	return RunState.is_night() or House.find_at(get_tree(), _player.global_position + Vector3.UP) != null


func _get_key(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		if key != null:
			return OS.get_keycode_string(key.physical_keycode)
	return "?"


func _update_phase() -> void:
	var is_running: bool = PHASE_TITLES.has(RunState.phase)
	_phase_plate.visible = is_running
	_phase.visible = is_running
	_timer.visible = is_running
	if is_running:
		var left: float = RunState.get_time_left()
		_phase.text = PHASE_TITLES[RunState.phase]
		_timer.text = format_time(left)
		_timer.modulate = COLOR_URGENT if left <= URGENT_TIME else COLOR_TEXT


func _update_downed(vitals: Vitals) -> void:
	_downed.visible = vitals.is_downed
	if vitals.is_downed:
		_downed_text.text = "Вас поднимают" if vitals.reviver_id != 0 else "Вы ранены. Позовите напарника"
		_downed_time.text = format_time(vitals.bleedout_left)


func _update_team() -> void:
	var mates: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		if node is Player and node != _player:
			mates.append(node as Player)
	_team_plate.visible = not mates.is_empty()
	while _team.get_child_count() < mates.size():
		_team.add_child(Label.new())
	for i in _team.get_child_count():
		var label: Label = _team.get_child(i) as Label
		label.visible = i < mates.size()
		if not label.visible:
			continue
		var vitals: Vitals = mates[i].vitals
		var status: String = str(vitals.health)
		label.modulate = COLOR_TEXT
		if vitals.is_dead:
			status = "погиб"
			label.modulate = COLOR_EXHAUSTED
		elif vitals.is_downed:
			status = "ранен, %s" % format_time(vitals.bleedout_left)
			label.modulate = COLOR_HEALTH_LOW
		label.text = "%s   %s" % [get_title(mates[i]), status]


func _flash_hurt(_amount: int) -> void:
	if _hurt_tween != null:
		_hurt_tween.kill()
	_hurt.modulate.a = HURT_ALPHA
	_hurt_tween = create_tween()
	_hurt_tween.tween_property(_hurt, ^"modulate:a", 0.0, HURT_FADE)
