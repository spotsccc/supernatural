class_name SwingCombo
extends RefCounted
## Какой по счёту идёт взмах: справа, слева, сверху и снова справа. Кто сделал паузу, начинает с первого.
## Хозяин считает для вида, а хост сам для себя: от третьего взмаха зависит, как далеко отлетит враг.

var _next: int = 0
var _last_at: float = -INF
var _source: int = -1


## Номер нового взмаха, с нуля. now — часы в секундах.
func advance(stats: WeaponStats, now: float) -> int:
	if now - _last_at > stats.combo_time or stats.source != _source:
		_next = 0
	_last_at = now
	_source = stats.source
	var index: int = _next
	_next = (_next + 1) % maxi(stats.swing_count, 1)
	return index


static func is_finisher(stats: WeaponStats, index: int) -> bool:
	return stats.swing_count > 1 and index == stats.swing_count - 1
