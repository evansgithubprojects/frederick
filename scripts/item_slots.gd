class_name ItemSlots
extends Control
## Draws a row of item slots. A red corner marks items that look suspicious to guards.
## A gold price marks items the buyer wants; anything without one cannot be sold.

signal slot_clicked(index: int)

const SLOT := 60.0
const GAP := 6.0

@export var slot_count := 6
@export var numbered := false


## Overridden: the items to show.
func _items() -> Array:
	return []


## Overridden: index of the highlighted slot, or -1.
func _selected() -> int:
	return -1


func slot_rect(index: int) -> Rect2:
	var left := (size.x - slot_count * (SLOT + GAP) + GAP) / 2.0
	return Rect2(left + index * (SLOT + GAP), size.y - SLOT, SLOT, SLOT)


func _process(_delta: float) -> void:
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in slot_count:
			if slot_rect(i).has_point(event.position):
				slot_clicked.emit(i)
				accept_event()


func _draw() -> void:
	var items := _items()
	var font := get_theme_default_font()
	for i in slot_count:
		var slot := slot_rect(i)
		var selected := i == _selected()
		draw_rect(slot, Color(0.16, 0.2, 0.3, 0.9) if selected else Color(0.05, 0.07, 0.12, 0.75))
		if i < items.size():
			_draw_item(slot, items[i], font)
		if numbered:
			draw_string(font, slot.position + Vector2(5.0, 15.0), str(i + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 1.0, 1.0, 0.6))
		draw_rect(slot, Color.WHITE if selected else Color(0.4, 0.45, 0.55), false, 3.0 if selected else 1.0)


func _draw_item(slot: Rect2, item: Dictionary, font: Font) -> void:
	var center := slot.get_center() + Vector2(0.0, 3.0)
	var color := Game.item_color(item)
	match Game.item_icon(item):
		"herb":
			draw_rect(Rect2(center + Vector2(-3.0, 0.0), Vector2(6.0, 14.0)), color.darkened(0.4))
			draw_circle(center + Vector2(0.0, -3.0), 11.0, color)
		"wood":
			for y: float in [-9.0, 0.0, 9.0]:
				draw_rect(Rect2(center + Vector2(-16.0, y - 3.5), Vector2(32.0, 7.0)), color.darkened(absf(y) / 40.0))
		"snaps":
			for offset: Vector2 in [Vector2(-8.0, 5.0), Vector2(8.0, 5.0), Vector2(0.0, -7.0)]:
				draw_circle(center + offset, 7.0, color)
		"crate":
			var box := Rect2(center - Vector2(16.0, 13.0), Vector2(32.0, 26.0))
			draw_rect(box, color)
			draw_line(box.position, box.end, color.darkened(0.5), 3.0)
			draw_rect(box, color.darkened(0.5), false, 3.0)
		_:
			draw_rect(Rect2(center + Vector2(-4.0, -18.0), Vector2(8.0, 12.0)), color.lightened(0.5))
			draw_circle(center + Vector2(0.0, 3.0), 13.0, color)
	# One dot per good hit in the skill check.
	for pip in item.get("quality", 0):
		draw_circle(slot.position + Vector2(22.0 + pip * 8.0, 8.0), 2.5, Color.WHITE)
	if item.has("count"):
		draw_string(font, slot.end - Vector2(24.0, 6.0), "x%d" % item.count, HORIZONTAL_ALIGNMENT_RIGHT, 20.0, 14)
	var price := Game.sell_price(item)
	if price > 0:
		var at := Vector2(slot.position.x + 4.0, slot.end.y - 4.0)
		draw_string_outline(font, at, "%dg" % price, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.05, 0.05, 0.08))
		draw_string(font, at, "%dg" % price, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.82, 0.25))
	if Game.item_load(item) > 0:
		var corner := Vector2(slot.end.x, slot.position.y)
		draw_colored_polygon([corner, corner + Vector2(-13.0, 0.0), corner + Vector2(0.0, 13.0)], Color(0.95, 0.2, 0.15))
