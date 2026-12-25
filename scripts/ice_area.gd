@tool
class_name IceArea
extends MeshInstance3D
## A frozen lake. Players slide on it and nothing else changes. The surface is flat, so it needs
## no collision. Add more lakes by adding more of these.

const POINTS := 48

## Width and depth in metres.
@export var size := Vector2(16.0, 12.0):
	set(value):
		size = value
		_build()
## How uneven the shore is, from 0 to 1.
@export_range(0.0, 0.3) var roughness := 0.12:
	set(value):
		roughness = value
		_build()

## The shore, in local x and z.
var outline := PackedVector2Array()


static func is_ice(tree: SceneTree, point: Vector3) -> bool:
	return tree.get_nodes_in_group("ice").any(func(ice: IceArea): return ice.contains(point))


func _ready() -> void:
	add_to_group("ice")
	_build()


func contains(point: Vector3) -> bool:
	var local := to_local(point)
	return Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), outline)


func _build() -> void:
	outline.clear()
	for i in POINTS:
		var angle := TAU * i / POINTS
		var wobble := 1.0 + roughness * (0.6 * sin(angle * 2.0 + 0.7) + 0.4 * sin(angle * 5.0 + 2.0))
		outline.append(Vector2(cos(angle), sin(angle)) * size / 2.0 * wobble)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for i in POINTS:
		var a := outline[i]
		var b := outline[(i + 1) % POINTS]
		for point: Vector2 in [Vector2.ZERO, a, b]:
			surface.add_vertex(Vector3(point.x, 0.0, point.y))
	mesh = surface.commit()
