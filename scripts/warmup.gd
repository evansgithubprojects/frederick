class_name Warmup
extends Node3D
## Draws every area and effect once behind the loading screen, so their shaders are compiled
## before play. Each child Marker3D is a place to look at; add one for every new area.
## A marker in the "underground" group is drawn without moonlight, as in the dungeon.

const FRAMES_PER_VIEW := 3

@export var camera: Camera3D
@export var world: Node3D

var underground := false


## Calls `on_progress` with a value from 0 to 1.
func run(on_progress: Callable) -> void:
	var props := _make_props()
	var level_meshes := world.find_children("*", "GeometryInstance3D", true, false)
	var views := get_children().filter(func(child): return child is Marker3D)
	camera.set_physics_process(false)
	for i in views.size():
		var view: Marker3D = views[i]
		underground = view.is_in_group("underground")
		camera.look_at_from_position(view.global_position + camera.offset, view.global_position + Vector3.UP)
		props.global_position = view.global_position
		await _draw_frames()
		# Walls are drawn differently while they fade in front of the player.
		_set_transparency(level_meshes, 0.7)
		await _draw_frames()
		_set_transparency(level_meshes, 0.0)
		on_progress.call(float(i + 1) / views.size())
	underground = false
	props.queue_free()
	camera.set_physics_process(true)


func _draw_frames() -> void:
	for i in FRAMES_PER_VIEW:
		await get_tree().process_frame


func _set_transparency(meshes: Array[Node], amount: float) -> void:
	for mesh: GeometryInstance3D in meshes:
		mesh.transparency = amount


## Everything that is normally hidden or not spawned yet when play starts.
func _make_props() -> Node3D:
	var props := Node3D.new()
	# Never let the props act, only draw.
	props.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(props)

	var snap: BangSnap = Player.BANG_SNAP.instantiate()
	props.add_child(snap)
	snap.position = Vector3(2.0, 0.5, 0.0)
	for part: Node3D in [snap.get_node("Flash"), snap.get_node("Burst")]:
		part.visible = true
	snap.get_node("Burst").transparency = 0.5

	var glow := OmniLight3D.new()
	glow.position = Vector3(-2.0, 1.0, 0.0)
	props.add_child(glow)

	var alert := Label3D.new()
	alert.text = "?! Guards!"
	alert.font_size = 160
	alert.outline_size = 30
	alert.pixel_size = 0.006
	alert.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	alert.no_depth_test = true
	alert.position = Vector3(0.0, 2.0, 0.0)
	props.add_child(alert)

	# Every guard hides one of these until they know the player's outfit.
	var guard: Node = load("res://scenes/guard.tscn").instantiate()
	var ring: Node3D = guard.get_node("Ring")
	guard.remove_child(ring)
	guard.free()
	ring.visible = true
	props.add_child(ring)
	var balls := PlacementSystem.take_visual("res://scenes/metal_balls.tscn")
	balls.position = Vector3(0.0, 0.0, 1.0)
	props.add_child(balls)

	var x := -3.0
	for recipe in Game.RECIPES:
		if not recipe.has("scene"):
			continue
		for ghost: bool in [false, true]:
			var visual := PlacementSystem.make_visual(recipe.id)
			props.add_child(visual)
			visual.position = Vector3(x, 0.0, 2.0)
			if ghost:
				PlacementSystem.apply_ghost_material(visual, PlacementSystem.make_ghost_material())
			x += 1.5
	return props
