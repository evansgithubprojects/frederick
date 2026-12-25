class_name DroppedItem
extends Node3D
## An item lying on the ground. Anyone can pick it up until it disappears.
## The server owns the timer.

const LIFETIME := 60.0
## Blinks for this long before it disappears.
const WARNING_TIME := 10.0
const BLINK_TIME := 0.25
## Dropped items are drawn at this fraction of their normal size.
const SCALE := 0.55
## Bang snaps are tiny already, so they keep their size.
const SNAP_SCALE := 1.0
const PLANT := "res://scenes/plant.tscn"
const WOOD_PILE := "res://scenes/wood_pile.tscn"
const BANG_SNAP := "res://scenes/bang_snap.tscn"

var item: Dictionary

## Synced, so players who join late see the warning too.
var expiring := false

## Clock time, because summed frame times fall behind on a slow host.
var _dropped_at := Time.get_ticks_msec()
var _blink := 0.0


func _ready() -> void:
	var visual := _make_visual()
	# Potions have no larger version, so the scene's own flask is used.
	$Visual/Flask.visible = visual == null
	if visual:
		$Visual.add_child(visual)
	else:
		_dress_flask()


## A smaller copy of what the item looks like elsewhere, or null for potions.
func _make_visual() -> Node3D:
	var visual: Node3D
	var visual_scale := SCALE
	if item.kind == "ingredient":
		visual = PlacementSystem.take_visual(WOOD_PILE if item.id == "wood" else PLANT)
		Plant.dress(visual, item.id)
	elif Game.is_placeable(item):
		visual = PlacementSystem.make_visual(item.id)
	elif item.id == "snaps":
		visual = PlacementSystem.take_visual(BANG_SNAP)
		visual.position.y = 0.14
		visual_scale = SNAP_SCALE
	else:
		return null
	visual.scale = Vector3.ONE * visual_scale
	return visual


func _dress_flask() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Game.item_color(item)
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.8
	for mesh: MeshInstance3D in $Visual/Flask/Placeholder.get_children():
		mesh.material_override = material


func _process(delta: float) -> void:
	if multiplayer.is_server():
		var age := (Time.get_ticks_msec() - _dropped_at) / 1000.0
		expiring = age > LIFETIME - WARNING_TIME
		if age >= LIFETIME:
			queue_free()
	_blink += delta
	$Visual.visible = not expiring or fmod(_blink, BLINK_TIME * 2.0) < BLINK_TIME


func prompt(player: Player) -> String:
	if player.pack.size() >= Player.PACK_SLOTS:
		return "Pack is full"
	return "[E] Pick up %s" % Game.item_name(item)


func interact(player: Player) -> void:
	if not is_queued_for_deletion() and player.add_item(item):
		queue_free()
