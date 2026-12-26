class_name Smelter
extends Node3D
## Melts ore into metal bars while everyone does something else. Players put in one ore at a
## time, and anyone can take the finished bars. The server owns the contents.

const SMELT_TIME := 4.0
## Ore and finished bars together.
const CAPACITY := 4
const ORE := "ore"
const BAR := "metal_bar"

# Synced from the server.
## Pieces of ore still inside, including the one being smelted.
var ore := 0
var bars := 0
## Of the piece being smelted, from 0 to 1.
var progress := 0.0


func _ready() -> void:
	add_to_group("smelters")


func reset() -> void:
	ore = 0
	bars = 0
	progress = 0.0


func prompt(player: Player) -> String:
	if _can_add(player):
		return "[E] Smelt %s" % Game.INGREDIENTS[ORE].name
	if bars > 0:
		return "Pack is full" if player.pack.size() >= Player.PACK_SLOTS \
			else "[E] Take %s" % Game.INGREDIENTS[BAR].name
	return "Smelting, no need to wait" if ore > 0 else "Bring %s to smelt" % Game.INGREDIENTS[ORE].name


## Runs on the server.
func interact(player: Player) -> void:
	if _can_add(player):
		player.remove_ingredients([ORE])
		ore += 1
	elif bars > 0 and player.add_item({"kind": "ingredient", "id": BAR}):
		bars -= 1


func _can_add(player: Player) -> bool:
	return ore + bars < CAPACITY and player.has_ingredients([ORE])


func _process(delta: float) -> void:
	if multiplayer.is_server() and ore > 0 and not Game.over:
		progress += delta / SMELT_TIME
		if progress >= 1.0:
			progress = 0.0
			ore -= 1
			bars += 1
	var lines := PackedStringArray()
	if ore > 0:
		lines.append("Smelting %d%%" % floori(progress * 100.0) + (" (%d waiting)" % (ore - 1) if ore > 1 else ""))
	if bars > 0:
		lines.append("%d bar%s ready" % [bars, "" if bars == 1 else "s"])
	$Status.text = "\n".join(lines)
	$Glow.light_energy = 3.0 if ore > 0 else 1.0


func _mcp_state() -> Dictionary:
	return {"ore": ore, "bars": bars, "progress": progress}
