class_name PlacementSystem
extends Node3D
## Free-form placement. Shows a preview of the equipped placeable at the mouse, and spawns
## placed objects on every peer. The preview and the server use the same check, find_problem().

const REACH := 4.0
const ROTATE_SPEED := deg_to_rad(150.0)
## World, players and guards.
const BLOCKING_LAYERS := 0b111
## Objects need this much free height.
const CLEARANCE := 2.0

var _ghost: Node3D
var _ghost_id := ""
var _ghost_size := Vector3.ONE
var _ghost_material := make_ghost_material()
var _yaw := 0.0
var _problem := ""
var _next_name := 0

@onready var _spawner: MultiplayerSpawner = $Spawner


func _ready() -> void:
	add_to_group("placement_system")
	_spawner.spawn_function = _create


static func find(tree: SceneTree) -> PlacementSystem:
	return tree.get_first_node_in_group("placement_system")


## The Visual part of a placeable, without its collision or networking.
static func make_visual(id: String) -> Node3D:
	return take_visual(Game.get_recipe(id).scene)


## The Visual child of any scene, on its own.
static func take_visual(scene_path: String) -> Node3D:
	var source: Node = load(scene_path).instantiate()
	var visual: Node3D = source.get_node("Visual")
	source.remove_child(visual)
	source.free()
	return visual


static func make_ghost_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.3, 1.0, 0.4, 0.5)
	return material


static func apply_ghost_material(visual: Node3D, material: Material) -> void:
	for mesh: GeometryInstance3D in visual.find_children("*", "GeometryInstance3D", true, false):
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func size_of(id: String) -> Vector3:
	var source: Placeable = load(Game.get_recipe(id).scene).instantiate()
	var size := source.size
	source.free()
	return size


## Why an object cannot go here, or "" if it can.
func find_problem(size: Vector3, at: Transform3D) -> String:
	var corners := Placeable.corners(size, at)
	var areas := get_tree().get_nodes_in_group("build_areas")
	if not areas.any(func(area): return area.contains(corners)):
		return "You can only build in the brewing room."
	var box := BoxShape3D.new()
	var height := maxf(size.y, CLEARANCE)
	box.size = Vector3(size.x, height, size.z)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	# Start just above the ground so the floor does not count.
	query.transform = at.translated_local(Vector3.UP * (height / 2.0 + 0.05))
	query.collision_mask = BLOCKING_LAYERS
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return "Something is in the way."
	# Overlap tests ignore mesh faces that point away from the box, so an object inside a
	# larger one can be missed. Lowering a thin slab onto the spot always meets its top.
	box.size.y = 0.05
	query.transform = at.translated_local(Vector3.UP * height)
	query.motion = Vector3.DOWN * (height - 0.1)
	if space.cast_motion(query)[1] < 1.0:
		return "Something is in the way."
	return ""


# --- Preview, local player only ---

func _physics_process(delta: float) -> void:
	var player := Net.local_player()
	var id := ""
	if player and not player.busy and not Game.over and Horse.ridden_by(player) == null:
		var item := player.equipped_item()
		if not item.is_empty() and Game.is_placeable(item):
			id = item.id
	if id != _ghost_id:
		_set_ghost(id)
	if _ghost == null:
		return
	if Input.is_action_pressed("rotate_item"):
		_yaw = wrapf(_yaw + ROTATE_SPEED * delta, -PI, PI)
	var offset := player.ground_point(get_viewport().get_mouse_position()) - player.global_position
	var point := player.global_position + offset.limit_length(REACH)
	_ghost.global_transform = Transform3D(Basis(Vector3.UP, _yaw), point)
	_problem = find_problem(_ghost_size, _ghost.global_transform)
	_ghost_material.albedo_color = Color(0.3, 1.0, 0.4, 0.5) if _problem == "" else Color(1.0, 0.25, 0.2, 0.5)


func _set_ghost(id: String) -> void:
	_ghost_id = id
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if id == "":
		return
	_ghost_size = size_of(id)
	_ghost = make_visual(id)
	add_child(_ghost)
	apply_ghost_material(_ghost, _ghost_material)


## Places the previewed object, or says why it cannot be placed.
func place_ghost() -> void:
	if _ghost == null:
		return
	if _problem != "":
		Game.say(_problem)
		return
	_request_place.rpc_id(1, Net.local_player().equipped, _ghost_id, _ghost.global_position, _yaw)


func pick_up(placeable: Placeable) -> void:
	_request_pick_up.rpc_id(1, placeable.get_path())


# --- Server ---

## Removes everything that was placed.
func clear() -> void:
	for placeable: Placeable in get_tree().get_nodes_in_group("placeables"):
		placeable.queue_free()
	_update_navigation()


## A guard breaks an object that is in the way. What was inside lands on the ground.
func smash(placeable: Placeable) -> void:
	var items := placeable.contents()
	for i in items.size():
		var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / items.size()) * (0.0 if items.size() == 1 else 0.6)
		ItemDrops.find(get_tree()).drop(items[i], placeable.global_position + offset)
	Game.tell_all("A guard smashed a %s!" % Game.get_recipe(placeable.item_id).name)
	placeable.queue_free()
	_update_navigation()


@rpc("any_peer", "call_local", "reliable")
func _request_place(index: int, id: String, point: Vector3, yaw: float) -> void:
	var player := _sender()
	if player == null or not point.is_finite() or not is_finite(yaw) \
			or player.global_position.distance_to(point) > REACH + Player.REACH_TOLERANCE:
		return
	var recipe := Game.get_recipe(id)
	if not recipe.has("scene"):
		return
	var problem := find_problem(size_of(id), Transform3D(Basis(Vector3.UP, yaw), point))
	if problem != "":
		Game.tell(player, problem)
		return
	var item := player.take_gear(index, id)
	if item.is_empty():
		return
	_next_name += 1
	_spawner.spawn({"id": id, "quality": item.quality, "name": "%s_%d" % [id, _next_name], "point": point, "yaw": yaw})
	_update_navigation()


@rpc("any_peer", "call_local", "reliable")
func _request_pick_up(path: NodePath) -> void:
	var player := _sender()
	var placeable := get_node_or_null(path) as Placeable
	if player == null or placeable == null or placeable.is_queued_for_deletion() \
			or not placeable.can_pick_up() or not player.can_reach(placeable):
		return
	if player.add_item(Game.make_item(Game.get_recipe(placeable.item_id), placeable.quality)):
		placeable.queue_free()
		_update_navigation()
	else:
		Game.tell(player, "Pack is full.")


func _sender() -> Player:
	if not multiplayer.is_server() or Game.over:
		return null
	return Net.get_player(multiplayer.get_remote_sender_id())


func _update_navigation() -> void:
	get_tree().call_group("level_navigation", "refresh")


## Runs on every peer for each placed object.
func _create(data: Dictionary) -> Node:
	var placeable: Placeable = load(Game.get_recipe(data.id).scene).instantiate()
	placeable.name = data.name
	placeable.item_id = data.id
	placeable.quality = data.quality
	placeable.transform = Transform3D(Basis(Vector3.UP, data.yaw), data.point)
	return placeable
