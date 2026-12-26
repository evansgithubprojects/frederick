extends Camera3D
## Follows the local player from a fixed angle, and fades whatever hides them.
##
## Everything in the level is sorted into occluders once play starts. An occluder is a set of
## meshes that fade together, such as a tree or a tower with its roof. Bounding boxes are
## used instead of physics, because treetops and roofs have no collision.

const FADED := 0.7
const FADE_TIME := 0.25
## Lower and smaller things than this cannot hide a player.
const MIN_TOP := 1.0
const MIN_SIZE := 0.3
## Added around every box, so an object fades before it hides half of the player.
const MARGIN := 0.2
## A model slot with this many solid parts is a building, whose walls fade one by one.
const BUILDING_PARTS := 3
## Checks aim at the player's legs, so low objects count too.
const AIM_HEIGHT := 0.4
## Only occluders this close are checked. The list is renewed when the player has moved a bit.
const NEAR := 16.0
const RENEW_DISTANCE := 2.0

@export var offset := Vector3(0.0, 15.0, 10.0)

var _target: Player
var _occluders: Array[Occluder] = []
var _near: Array[Occluder] = []
var _near_point := Vector3.INF
## Placed objects come and go, so their occluders are kept by node.
var _placed := {}
var _collected := false


class Occluder:
	var meshes: Array[GeometryInstance3D] = []
	var boxes: Array[AABB] = []
	## Around all boxes, to rule out most occluders with one test.
	var bounds := AABB()
	var hiding := false
	var amount := 0.0

	func add(mesh: GeometryInstance3D) -> void:
		meshes.append(mesh)
		# Placeholders that a model replaced still fade, but take up no room.
		if not mesh.is_visible_in_tree() or mesh.layers == 0:
			return
		var box := (mesh.global_transform * mesh.get_aabb()).grow(MARGIN)
		bounds = box if boxes.is_empty() else bounds.merge(box)
		boxes.append(box)

	func can_hide() -> bool:
		var real := bounds.grow(-MARGIN)
		return not boxes.is_empty() and real.end.y >= MIN_TOP and real.size.y >= MIN_SIZE \
			and maxf(real.size.x, real.size.z) >= MIN_SIZE

	func hides(from: Vector3, to: Vector3) -> bool:
		return bounds.intersects_segment(from, to) \
			and boxes.any(func(box): return box.intersects_segment(from, to))

	func fade(step: float) -> void:
		var goal := FADED if hiding else 0.0
		if amount == goal:
			return
		amount = move_toward(amount, goal, step)
		for mesh in meshes:
			if is_instance_valid(mesh):
				mesh.transparency = amount


func _physics_process(delta: float) -> void:
	if _target == null:
		_target = Net.local_player()
		if _target == null:
			return
		look_at_from_position(offset, Vector3.UP)
	var goal := _target.global_position + offset
	if global_position.distance_to(goal) > 15.0:
		global_position = goal
	global_position = global_position.lerp(goal, minf(1.0, 8.0 * delta))
	# The loading screen draws and fades everything itself.
	if not Net.loading:
		_find_hiding()


func _process(delta: float) -> void:
	var step := FADED * delta / FADE_TIME
	for occluder in _near:
		occluder.fade(step)
	for occluder: Occluder in _placed.values():
		occluder.fade(step)


func _find_hiding() -> void:
	if not _collected:
		_collected = true
		_collect(get_parent())
	_update_placed()
	var to := _target.global_position + Vector3.UP * AIM_HEIGHT
	if to.distance_to(_near_point) > RENEW_DISTANCE:
		_near_point = to
		# Those still fading back stay in the list until they are done.
		_near = _occluders.filter(func(occluder):
			return occluder.amount > 0.0 or occluder.bounds.grow(NEAR).has_point(to))
	for occluder in _near:
		occluder.hiding = occluder.hides(global_position, to)
	for occluder: Occluder in _placed.values():
		occluder.hiding = occluder.hides(global_position, to)


func _update_placed() -> void:
	for node in _placed.keys():
		if not is_instance_valid(node):
			_placed.erase(node)
	for node: Node3D in get_tree().get_nodes_in_group("placeables"):
		if not _placed.has(node):
			_placed[node] = _make_occluder(_meshes_in(node))


# --- Sorting the level into occluders ---

func _collect(level: Node) -> void:
	var used := {}
	for slot in _find_level_nodes(level, func(node): return node is ModelSlot):
		var solid: Array = slot.placeholders.filter(func(part): return part is CSGShape3D and part.use_collision)
		var meshes := _meshes_in(slot)
		for part in slot.placeholders:
			for mesh in _meshes_in(part):
				if mesh not in meshes:
					meshes.append(mesh)
		if solid.size() >= BUILDING_PARTS:
			continue
		for mesh in meshes:
			used[mesh] = true
		_keep(_make_occluder(meshes))
	# Whatever belongs to no slot, or to a building, fades on its own.
	for mesh: GeometryInstance3D in _find_level_nodes(level, _is_mesh):
		if not used.has(mesh):
			_keep(_make_occluder([mesh]))


func _keep(occluder: Occluder) -> void:
	if occluder.can_hide():
		_occluders.append(occluder)


func _make_occluder(meshes: Array) -> Occluder:
	var occluder := Occluder.new()
	for mesh: GeometryInstance3D in meshes:
		occluder.add(mesh)
	return occluder


func _is_mesh(node: Node) -> bool:
	return node is GeometryInstance3D and not node is Label3D and not node is GPUParticles3D


func _meshes_in(node: Node) -> Array:
	var found := node.find_children("*", "GeometryInstance3D", true, false).filter(_is_mesh)
	if _is_mesh(node):
		found.append(node)
	return found


## Searches everything except characters, roofs that fade themselves, and what this camera carries.
func _find_level_nodes(node: Node, matches: Callable) -> Array[Node]:
	var found: Array[Node] = []
	if node == self or node is CharacterBody3D or node is BuildingRoof or node is Placeable \
			or node is CanvasLayer or node.is_in_group("horses"):
		return found
	if matches.call(node):
		found.append(node)
	for child in node.get_children():
		found.append_array(_find_level_nodes(child, matches))
	return found
