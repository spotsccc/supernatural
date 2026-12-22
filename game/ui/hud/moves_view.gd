class_name MovesView
extends Control
## Сколько толчков и рывков осталось. Видно, только пока запас не полный: иначе кнопка, на которую
## герой не отвечает от усталости, казалась бы сломанной.

const PIP: Vector2 = Vector2(14.0, 4.0)
const GAP: float = 4.0
const TITLE_WIDTH: float = 52.0
const ROW_WIDTH: float = 124.0
const FONT_SIZE: int = 11
const FULL: Color = Color("e6dfd0")
const EMPTY: Color = Color(0.9, 0.87, 0.8, 0.22)

var _moves: Dictionary[String, Charges] = {}
var _shown: Array[int] = []


func setup(moves: Dictionary[String, Charges]) -> void:
	_moves = moves


func _process(_delta: float) -> void:
	var fresh: Array[int] = []
	for move: Charges in _moves.values():
		fresh.append(move.left)
	if fresh != _shown:
		_shown = fresh
		queue_redraw()


func _draw() -> void:
	var x: float = 0.0
	for title: String in _moves:
		var move: Charges = _moves[title]
		if move.left < move.maximum:
			draw_string(get_theme_default_font(), Vector2(x, 10.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, FULL)
			for i: int in move.maximum:
				draw_rect(Rect2(Vector2(x + TITLE_WIDTH + i * (PIP.x + GAP), 4.0), PIP), FULL if i < move.left else EMPTY)
		x += ROW_WIDTH
