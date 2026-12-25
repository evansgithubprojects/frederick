class_name Plant
extends Node3D
## An ingredient that regrows after it is picked. The server owns `ripe`.

@export_enum("frostcap", "nightshade", "emberroot", "wood", "yarrow", "silverleaf", "ore", "rag") var ingredient := "frostcap"
@export var regrow_time := 25.0

var ripe := true

var _regrow := 0.0


func _ready() -> void:
	dress($Visual, ingredient)


## Gives a plant's Visual the colour and model of an ingredient. Dropped items use it too.
static func dress(visual: Node3D, id: String) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Game.INGREDIENTS[id].color
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.8
	for mesh: MeshInstance3D in visual.get_node("Placeholder").get_children():
		mesh.material_override = material
	visual.get_node("Model").key = id


func _process(delta: float) -> void:
	if multiplayer.is_server() and not ripe:
		_regrow -= delta
		ripe = _regrow <= 0.0
	$Visual.visible = ripe


func reset() -> void:
	ripe = true


func prompt(player: Player) -> String:
	if not ripe:
		return ""
	if player.pack.size() >= Player.PACK_SLOTS:
		return "Pack is full"
	return "[E] Pick %s" % Game.INGREDIENTS[ingredient].name


func interact(player: Player) -> void:
	if ripe and player.add_item({"kind": "ingredient", "id": ingredient}):
		ripe = false
		_regrow = regrow_time
