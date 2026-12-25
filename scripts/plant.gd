class_name Plant
extends Node3D
## An ingredient that regrows after it is picked. The server owns `ripe`.

@export_enum("frostcap", "nightshade", "emberroot", "wood", "yarrow", "silverleaf") var ingredient := "frostcap"
@export var regrow_time := 25.0

var ripe := true

var _regrow := 0.0


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Game.INGREDIENTS[ingredient].color
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.8
	for mesh: MeshInstance3D in $Visual/Placeholder.get_children():
		mesh.material_override = material
	$Visual/Model.key = ingredient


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
