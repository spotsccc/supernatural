class_name HousePlans
## Планировки домов в числах. Дом стоит передней стеной к +Z, пол первого этажа на высоте FLOOR.
## roof_holes — центры проломов в крыше и потолке: под ними на полу лежит пятно света.
## Уровень 0 — первый этаж, 1 — второй, -1 — подвал. Проёмы привязаны к точке на линии стены.

const FLOOR: float = 0.4
const STOREY: float = 3.0
const SLAB: float = 0.2
const STAIR_RUN: float = 4.0
const STAIR_WIDTH: float = 1.6
const WALL: float = 0.3
const PARTITION: float = 0.16


static func all() -> Dictionary[String, Dictionary]:
	return {
		"house_cellar": _cellar_house(), "house_long": _long_house(),
		"house_attic": _two_storey(), "house_tall": _tall_house(), "house_big": _big_house(),
	}


static func door(x: float, z: float, leaf: bool = true) -> Dictionary:
	return {"p": Vector2(x, z), "w": 1.3, "y": 0.0, "h": 2.2, "kind": "door" if leaf else "arch"}


static func front_door(x: float, z: float, w: float = 1.4) -> Dictionary:
	return {"p": Vector2(x, z), "w": w, "y": 0.0, "h": 2.3, "kind": "front"}


static func window(x: float, z: float, w: float = 1.1) -> Dictionary:
	return {"p": Vector2(x, z), "w": w, "y": 0.95, "h": 1.2, "kind": "window"}


static func wall(x0: float, z0: float, x1: float, z1: float) -> Array[Vector2]:
	return [Vector2(x0, z0), Vector2(x1, z1)]


static func room(x0: float, z0: float, x1: float, z1: float, roles: Array) -> Dictionary:
	return {"rect": Rect2(x0, z0, x1 - x0, z1 - z0), "roles": roles}


## Один этаж и погреб.
static func _cellar_house() -> Dictionary:
	return {
		"size": Vector2(12, 9), "storeys": 1, "style": "stone",
		"roof_holes": [Vector2(-2.6, 1.6)],
		"stairs": {"x": -4.4, "z": -3.6, "levels": [-1]},
		"basement": Rect2(-6, -4.5, 7.5, 9),
		"levels": {
			-1: {"walls": [], "openings": [], "rooms": [room(-6, -4.5, 1.5, 4.5, ["cellar"])]},
			0: {
				"walls": [wall(1.0, -4.5, 1.0, 4.5), wall(1.0, 0.0, 6.0, 0.0)],
				"openings": [
					front_door(-1.4, 4.5), window(-4.2, 4.5), window(3.5, 4.5), window(6, 2.2), window(6, -2.2),
					window(-6, 1.2), window(3.6, -4.5), door(1.0, 1.4), door(1.0, -1.5, false),
				],
				"rooms": [
					room(-6, -4.5, 1, 4.5, ["kitchen", "living"]), room(1, 0, 6, 4.5, ["bedroom", "study"]),
					room(1, -4.5, 6, 0, ["bedroom", "workshop", "study"]),
				],
			},
		},
	}


## Длинный одноэтажный дом с двумя выходами.
static func _long_house() -> Dictionary:
	return {
		"size": Vector2(16, 9), "storeys": 1, "style": "timber",
		"roof_holes": [Vector2(-5.6, 1.4), Vector2(5.8, 2.2)],
		"levels": {
			0: {
				"walls": [wall(-3.2, -4.5, -3.2, 4.5), wall(3.2, -4.5, 3.2, 4.5), wall(3.2, 0, 8, 0)],
				"openings": [
					front_door(0.0, 4.5), front_door(-1.6, -4.5), window(-5.6, 4.5), window(2.2, 4.5, 0.9), window(5.6, 4.5),
					window(-5.6, -4.5), window(5.6, -4.5), window(1.5, -4.5), window(-8, 0), window(8, 2.2), window(8, -2.2),
					door(-3.2, 1.5), door(3.2, 2.0), door(3.2, -2.4),
				],
				"rooms": [
					room(-3.2, -4.5, 3.2, 4.5, ["living", "kitchen"]), room(-8, -4.5, -3.2, 4.5, ["kitchen", "workshop"]),
					room(3.2, 0, 8, 4.5, ["bedroom", "study"]), room(3.2, -4.5, 8, 0, ["bedroom", "study"]),
				],
			},
		},
	}


## Два этажа, лестница вдоль задней стены.
static func _two_storey() -> Dictionary:
	return {
		"size": Vector2(11, 9.6), "storeys": 2, "style": "mixed",
		"stairs": {"x": -3.9, "z": -3.9, "levels": [0]},
		"levels": {
			0: {
				"walls": [wall(1.6, -4.8, 1.6, 4.8)],
				"openings": [
					front_door(-0.4, 4.8), window(-3.4, 4.8), window(3.6, 4.8), window(-5.5, 1.0), window(5.5, 1.8),
					window(5.5, -2.2), window(3.6, -4.8), door(1.6, 1.6),
				],
				"rooms": [
					room(-5.5, -4.8, 1.6, 4.8, ["living", "workshop"]), room(1.6, -4.8, 5.5, 4.8, ["kitchen"]),
				],
			},
			1: {
				"walls": [wall(-5.5, -1.8, 5.5, -1.8), wall(0.2, -1.8, 0.2, 4.8)],
				"openings": [
					window(-2.8, 4.8), window(2.9, 4.8), window(-5.5, 1.2), window(5.5, 1.2), window(4.0, -4.8),
					door(-1.3, -1.8), door(1.7, -1.8),
				],
				"rooms": [
					room(-5.5, -1.8, 0.2, 4.8, ["bedroom"]), room(0.2, -1.8, 5.5, 4.8, ["bedroom", "study"]),
					room(-5.5, -4.8, 5.5, -1.8, ["hall"]),
				],
			},
		},
	}


## Два этажа и погреб.
static func _tall_house() -> Dictionary:
	return {
		"size": Vector2(13, 10.6), "storeys": 2, "style": "mixed",
		"roof_holes": [Vector2(-3.9, 1.8)],
		"stairs": {"x": -4.4, "z": -4.4, "levels": [-1, 0]},
		"basement": Rect2(-6.5, -5.3, 8.3, 8.6),
		"levels": {
			-1: {"walls": [], "openings": [], "rooms": [room(-6.5, -5.3, 1.8, 3.3, ["cellar"])]},
			0: {
				"walls": [wall(1.8, -5.3, 1.8, 5.3), wall(1.8, 0.4, 6.5, 0.4)],
				"openings": [
					front_door(-2.0, 5.3), window(-4.9, 5.3), window(0.4, 5.3), window(4.2, 5.3), window(-6.5, 1.4),
					window(6.5, 2.8), window(6.5, -2.4), window(4.2, -5.3), door(1.8, 2.2), door(1.8, -1.8),
				],
				"rooms": [
					room(-6.5, -5.3, 1.8, 5.3, ["living"]), room(1.8, 0.4, 6.5, 5.3, ["kitchen"]),
					room(1.8, -5.3, 6.5, 0.4, ["study", "workshop"]),
				],
			},
			1: {
				"walls": [wall(-6.5, -2.4, 6.5, -2.4), wall(-1.2, -2.4, -1.2, 5.3), wall(2.6, -2.4, 2.6, 5.3)],
				"openings": [
					window(-3.8, 5.3), window(0.7, 5.3), window(4.6, 5.3), window(-6.5, 1.2), window(6.5, 1.2), window(4.0, -5.3),
					door(-2.4, -2.4), door(0.7, -2.4), door(4.4, -2.4),
				],
				"rooms": [
					room(-6.5, -2.4, -1.2, 5.3, ["bedroom"]), room(-1.2, -2.4, 2.6, 5.3, ["study"]),
					room(2.6, -2.4, 6.5, 5.3, ["bedroom"]), room(-6.5, -5.3, 6.5, -2.4, ["hall"]),
				],
			},
		},
	}


## Большой дом: появляется не в каждом забеге.
static func _big_house() -> Dictionary:
	return {
		"size": Vector2(20, 14), "storeys": 2, "style": "mixed",
		"roof_holes": [Vector2(-2.6, 2.4), Vector2(7.4, 1.6)],
		"stairs": {"x": -2.6, "z": -6.1, "levels": [0]},
		"levels": {
			0: {
				"walls": [wall(-4.6, -7, -4.6, 7), wall(4.6, -7, 4.6, 7), wall(-10, -0.6, -4.6, -0.6), wall(4.6, 0.6, 10, 0.6)],
				"openings": [
					front_door(0, 7, 1.8), front_door(-7.4, -7), window(-3.1, 7), window(3.1, 7), window(-7.3, 7), window(7.3, 7),
					window(-10, 3.2), window(-10, -3.8), window(10, 3.8), window(10, -3.2), window(7.3, -7),
					door(-4.6, 2.4), door(-4.6, -3.2), door(4.6, 3.2), door(4.6, -2.2),
				],
				"rooms": [
					room(-4.6, -7, 4.6, 7, ["living"]), room(-10, -0.6, -4.6, 7, ["living", "study"]),
					room(-10, -7, -4.6, -0.6, ["kitchen"]), room(4.6, 0.6, 10, 7, ["study"]),
					room(4.6, -7, 10, 0.6, ["workshop", "kitchen"]),
				],
			},
			1: {
				"walls": [
					wall(-10, -3.9, 10, -3.9), wall(-5, -3.9, -5, 7), wall(0, -3.9, 0, 7), wall(5, -3.9, 5, 7),
				],
				"openings": [
					window(-7.5, 7), window(-2.5, 7), window(2.5, 7), window(7.5, 7), window(-10, 1.4), window(10, 1.4),
					window(5, -7), window(-6.5, -7), door(-7, -3.9), door(-1.6, -3.9), door(2.5, -3.9), door(7, -3.9),
				],
				"rooms": [
					room(-10, -3.9, -5, 7, ["bedroom"]), room(-5, -3.9, 0, 7, ["bedroom", "study"]),
					room(0, -3.9, 5, 7, ["bedroom"]), room(5, -3.9, 10, 7, ["bedroom", "study"]),
					room(-10, -7, 10, -3.9, ["hall"]),
				],
			},
		},
	}
