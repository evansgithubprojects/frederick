extends NavigationRegion3D
## Bakes the guards' navmesh. The level geometry is read once; placed objects are added as
## obstructions, so placing something only needs a quick rebake in the background.
##
## The first bake happens before anything is placed. It is kept on a map of its own, the open
## map, which tells guards where the way would be if nothing blocked it.

var _source := NavigationMeshSourceGeometryData3D.new()
var _ready_to_bake := false
var _baking := false
var _outdated := false
var _has_mesh := false
var _open_map := RID()
var _open_region := RID()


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
	if not _open_map.is_valid():
		_make_open_map(mesh)
	navigation_mesh = mesh
	_has_mesh = true
	if _outdated:
		refresh()


func _exit_tree() -> void:
	if _open_map.is_valid():
		NavigationServer3D.free_rid(_open_region)
		NavigationServer3D.free_rid(_open_map)


## The way from one point to another as if nothing had been placed.
func open_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_open_map, from, to, true)


func _make_open_map(mesh: NavigationMesh) -> void:
	_open_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_open_map, mesh.cell_size)
	NavigationServer3D.map_set_cell_height(_open_map, mesh.cell_height)
	NavigationServer3D.map_set_use_async_iterations(_open_map, false)
	NavigationServer3D.map_set_active(_open_map, true)
	_open_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(_open_region, false)
	NavigationServer3D.region_set_transform(_open_region, global_transform)
	NavigationServer3D.region_set_navigation_mesh(_open_region, mesh)
	NavigationServer3D.region_set_map(_open_region, _open_map)
