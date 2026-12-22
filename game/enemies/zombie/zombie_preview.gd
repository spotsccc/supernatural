extends Node3D
## Тестовая сцена модели зомби.
## 1–7 — анимации (см. ANIMS), пробел — пауза.

const ANIMS := [
	"walk_orc",
	"walk_mummy",
	"walk_frankenstein",
	"walk_injured",
	"walk_human",
	"run",
	"attack_hook",
]

@onready var _anim: AnimationPlayer = $Zombie.find_child("AnimationPlayer", true, false)
@onready var _label: Label = $Label


func _ready() -> void:
	for anim_name in _anim.get_animation_list():
		_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_play(0)


func _play(index: int) -> void:
	_anim.play(ANIMS[index])
	_label.text = "%d: %s   (1–7 — сменить, пробел — пауза)" % [index + 1, ANIMS[index]]


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode >= KEY_1 and event.keycode < KEY_1 + ANIMS.size():
		_play(event.keycode - KEY_1)
	elif event.keycode == KEY_SPACE:
		if _anim.is_playing():
			_anim.pause()
		else:
			_anim.play()


func _process(delta: float) -> void:
	$Zombie.rotate_y(delta * 0.4)
