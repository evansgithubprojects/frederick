extends NavigationRegion3D
## Bakes the guards' navmesh. The level geometry is read once; placed objects are added as
## obstructions, so placing something only needs a quick rebake in the background.

var _source := NavigationMeshSourceGeometryData3D.new()
var _ready_to_bake := false
var _baking := false
var _outdated := false
var _has_mesh := false


func _ready() -> void:
	add_to_group("level_navigation")


func is_baked() -> bool:
	return _has_mesh


## Call once on the server.
func setup() -> void:
	# With async updates the map can miss a mesh that is assigned right after startup.
	NavigationServer3D.map_set_use_async_iterations(get_world_3d().navigation_map, false)
	NavigationServer3D.region_set_use_async_iterations(get_rid(), false)
	# CSG collision appears after the first frames.
	await get_tree().physics_frame
	await get_tree().physics_frame
	NavigationServer3D.parse_source_geometry_data(navigation_mesh, _source, self)
	_ready_to_bake = true
	refresh()


func refresh() -> void:
	if not _ready_to_bake:
		return
	if _baking:
		_outdated = true
		return
	_baking = true
	_outdated = false
	_source.clear_projected_obstructions()
	for placeable: Placeable in get_tree().get_nodes_in_group("placeables"):
		if not placeable.is_queued_for_deletion():
			_source.add_projected_obstruction(placeable.footprint(), placeable.global_position.y - 0.5,
				placeable.size.y + 0.5, false)
	var mesh: NavigationMesh = navigation_mesh.duplicate()
	NavigationServer3D.bake_from_source_geometry_data_async(mesh, _source, _on_baked.bind(mesh))


func _on_baked(mesh: NavigationMesh) -> void:
	_baking = false
	navigation_mesh = mesh
	_has_mesh = true
	if _outdated:
		refresh()
