class_name SlotView
extends PanelContainer
## Один слот инвентаря на экране: клавиша, название и количество.

const WEAPON_SIZE: Vector2 = Vector2(118.0, 58.0)
const POCKET_SIZE: Vector2 = Vector2(98.0, 58.0)
const BACKGROUND: Color = Color(0.05, 0.055, 0.06, 0.62)
const BORDER: Color = Color(0.9, 0.87, 0.8, 0.14)
const BORDER_SELECTED: Color = Color("c9b37e")
const TEXT: Color = Color("e6dfd0")
const TEXT_DIM: Color = Color(0.9, 0.87, 0.8, 0.4)
const BLESSED: Color = Color("f2d27a")
const EMPTY_TITLES: Array[String] = ["Кулаки", "—"]

var _index: int = 0
var _style: StyleBoxFlat = StyleBoxFlat.new()
var _key: Label = Label.new()
var _count: Label = Label.new()
var _title: Label = Label.new()


func setup(index: int) -> void:
	_index = index
	custom_minimum_size = POCKET_SIZE if index >= 2 else WEAPON_SIZE
	_style.bg_color = BACKGROUND
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(3)
	_style.set_content_margin_all(6.0)
	add_theme_stylebox_override(&"panel", _style)
	var column := VBoxContainer.new()
	var top := HBoxContainer.new()
	_key.text = str(index + 1)
	_key.modulate = TEXT_DIM
	_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_constant_override(&"line_spacing", -3)
	for label: Label in [_key, _count]:
		label.add_theme_font_size_override(&"font_size", 12)
		top.add_child(label)
	_title.add_theme_font_size_override(&"font_size", 12)
	column.add_theme_constant_override(&"separation", 0)
	column.add_child(top)
	column.add_child(_title)
	add_child(column)


func show_stack(stack: ItemStack, is_selected: bool) -> void:
	_style.border_color = BORDER_SELECTED if is_selected else BORDER
	_style.set_border_width_all(2 if is_selected else 1)
	_count.text = ""
	if stack == null:
		_title.text = EMPTY_TITLES[_index] if _index < EMPTY_TITLES.size() else ""
		_title.modulate = TEXT_DIM
		return
	_title.text = Items.get_data(stack.id).title
	_title.modulate = TEXT
	if Items.get_data(stack.id).stack_size > 1:
		_count.text = "×%d" % stack.count
	_count.modulate = BLESSED if stack.blessed > 0 else TEXT
