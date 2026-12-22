class_name MuzzleBlast
extends Node3D
## Один выстрел: вспышка, искры и клуб дыма. Создаётся на каждый выстрел и сам себя удаляет,
## поэтому дым прошлого выстрела не обрывается, когда стреляют серией.

const LIFE: float = 2.5
const FLASH_TIME: float = 0.06

@onready var _flash: Sprite3D = $Flash
@onready var _light: OmniLight3D = $Light
@onready var _light_energy: float = _light.light_energy


## Подстраивает вспышку под оружие. Вызывать до add_child.
func configure(stats: WeaponStats) -> void:
	scale = Vector3.ONE * stats.blast_scale
	($Light as OmniLight3D).light_energy = stats.blast_light
	($Sparks as GPUParticles3D).amount = stats.blast_sparks
	($Smoke as GPUParticles3D).amount = stats.blast_smoke


func _ready() -> void:
	_flash.frame = randi() % (_flash.hframes * _flash.vframes)
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.85, 1.2)
	for particles: GPUParticles3D in [$Smoke, $Sparks]:
		particles.emitting = true
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(_flash, ^"modulate:a", 0.0, FLASH_TIME).set_ease(Tween.EASE_IN)
	tween.tween_property(_flash, ^"scale", _flash.scale * 1.4, FLASH_TIME)
	tween.tween_property(_light, ^"light_energy", 0.0, FLASH_TIME * 1.6).from(_light_energy)
	get_tree().create_timer(LIFE, false).timeout.connect(queue_free)
