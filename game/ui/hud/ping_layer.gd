class_name PingLayer
extends Control
## Рисует поверх мира метки всей команды и лежачих напарников. Что за краем экрана, прижимает к краю.

const MARGIN: float = 40.0
const RADIUS: float = 9.0
const FONT_SIZE: int = 14
const FADE_TIME: float = 1.0
const ENEMY_COLOR: Color = Color("ef5a4a")
const ITEM_COLOR: Color = Color("f2d27a")
const DOWNED_COLOR: Color = Color("f0a24e")
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.7)
## Метка висит чуть выше цели, чтобы не закрывать её.
const PING_HEIGHT: float = 0.35
const DOWNED_HEIGHT: float = 1.0

var _player: Player


func setup(player: Player) -> void:
	_player = player


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if _player == null or camera == null:
		return
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var player: Player = node as Player
		if player == null:
			continue
		if player.vitals.is_downed and player != _player:
			var point: Vector3 = player.global_position + Vector3.UP * DOWNED_HEIGHT
			_draw_marker(camera, point, DOWNED_COLOR, "%s ранен" % Hud.get_title(player), true)
		if is_instance_valid(player.pinger.target):
			_draw_ping(camera, player.pinger)


func _draw_ping(camera: Camera3D, pinger: Pinger) -> void:
	var item: WorldItem = pinger.target as WorldItem
	var color: Color = ENEMY_COLOR if item == null else ITEM_COLOR
	color.a = minf(pinger.time_left / FADE_TIME, 1.0)
	var title: String = "Враг" if item == null else item.get_prompt(_player)
	_draw_marker(camera, pinger.get_point() + Vector3.UP * PING_HEIGHT, color, title, false)


func _draw_marker(camera: Camera3D, point: Vector3, color: Color, title: String, is_cross: bool) -> void:
	var place: Vector2 = _project(camera, point)
	var dark := Color(SHADOW, SHADOW.a * color.a)
	if is_cross:
		for pass_index in 2:
			var width: float = 8.0 if pass_index == 0 else 4.0
			var paint: Color = dark if pass_index == 0 else color
			draw_line(place - Vector2(RADIUS, 0.0), place + Vector2(RADIUS, 0.0), paint, width)
			draw_line(place - Vector2(0.0, RADIUS), place + Vector2(0.0, RADIUS), paint, width)
	else:
		draw_colored_polygon(_diamond(place, RADIUS + 2.0), dark)
		draw_colored_polygon(_diamond(place, RADIUS), color)
	var distance: float = _player.get_eyes().origin.distance_to(point)
	var text: String = "%s, %d м" % [title, roundi(distance)]
	var font: Font = get_theme_default_font()
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var text_place := Vector2(clampf(place.x - width / 2.0, 8.0, size.x - width - 8.0), place.y - RADIUS - 8.0)
	draw_string_outline(font, text_place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, dark)
	draw_string(font, text_place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


func _diamond(center: Vector2, radius: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius,
	])


func _project(camera: Camera3D, point: Vector3) -> Vector2:
	var place: Vector2 = camera.unproject_position(point)
	if camera.is_position_behind(point):
		# За спиной проекция перевёрнута: разворачиваем и уводим к нижнему краю.
		place = Vector2(size.x - place.x, size.y)
	return place.clamp(Vector2(MARGIN, MARGIN), size - Vector2(MARGIN, MARGIN))
