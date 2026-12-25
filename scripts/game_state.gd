extends Node
## Item data and shared run state. Autoloaded as "Game".
## Only the server changes run state; it pushes every change to the other peers.
## Per-player state (pack, sentence) lives on the Player.

signal message(text: String)

const GOLD_GOAL := 200
const INGREDIENT_LOAD := 1
const POTION_LOAD := 2

const INGREDIENTS := {
	"frostcap": {"name": "Frostcap", "color": Color(0.45, 0.8, 1.0)},
	"nightshade": {"name": "Nightshade", "color": Color(0.65, 0.3, 0.95)},
	"emberroot": {"name": "Emberroot", "color": Color(1.0, 0.45, 0.15)},
	"wood": {"name": "Wood", "color": Color(0.6, 0.4, 0.22), "legal": true, "icon": "wood"},
	"yarrow": {"name": "Yarrow", "color": Color(1.0, 0.9, 0.5), "legal": true},
	"silverleaf": {"name": "Silverleaf", "color": Color(0.75, 0.85, 0.8), "legal": true},
}

## "station" is where it is made. "gear" is equipped and used rather than sold, and does not
## look suspicious. "use" is the control hint shown while it is equipped. "scene" makes it
## placeable (see placeable.gd). "icon" picks a drawing in item_slots.gd; the default is a flask.
const RECIPES: Array[Dictionary] = [
	{"id": "sleep", "name": "Sleeping Draught", "station": "cauldron",
		"needs": ["frostcap", "nightshade"], "price": 20, "color": Color(0.5, 0.5, 1.0)},
	{"id": "wolf", "name": "Wolfsblood Tonic", "station": "cauldron",
		"needs": ["frostcap", "emberroot"], "price": 30, "color": Color(0.75, 0.15, 0.2)},
	{"id": "dragon", "name": "Dragon's Breath", "station": "cauldron",
		"needs": ["nightshade", "emberroot"], "price": 40, "color": Color(1.0, 0.5, 0.1)},
	{"id": "swift", "name": "Swiftfoot Tonic", "station": "cauldron",
		"needs": ["frostcap", "frostcap"], "gear": true, "use": "Drink",
		"effect": "run faster than guards", "color": Color(0.3, 0.9, 1.0)},
	{"id": "snaps", "name": "Bang Snaps", "station": "bench",
		"needs": ["emberroot", "emberroot"], "gear": true, "use": "Throw", "count": 3,
		"effect": "distract guards", "color": Color(0.8, 0.6, 0.35), "icon": "snaps"},
	{"id": "storage_crate", "name": "Storage Crate", "station": "bench",
		"needs": ["wood", "wood"], "gear": true, "use": "Place",
		"scene": "res://scenes/placeables/storage_crate.tscn",
		"effect": "holds 8 items for the team", "color": Color(0.62, 0.42, 0.24), "icon": "crate"},
	{"id": "salve", "name": "Healing Salve", "station": "dungeon",
		"needs": ["yarrow", "silverleaf"], "legal": true,
		"effect": "for the king's quota", "color": Color(0.6, 0.9, 0.5)},
]

const STATION_NAMES := {
	"cauldron": "Hideout cauldron",
	"bench": "Crafting bench",
	"dungeon": "Dungeon cauldron",
}

## Indexed by the number of good stirs (0-3).
const QUALITY_NAMES := ["Swill", "Weak", "Fine", "Perfect"]
const QUALITY_MULTIPLIERS := [0.5, 0.75, 1.0, 1.5]
const SWIFT_SECONDS := [3.0, 4.5, 6.0, 8.0]

var gold := 0
var over := false


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)


func reset() -> void:
	_apply.rpc(0, false)


func add_gold(amount: int) -> void:
	_apply.rpc(gold + amount, over or gold + amount >= GOLD_GOAL)


func spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	_apply.rpc(gold - amount, over)
	return true


## Shows a message on this machine only.
func say(text: String) -> void:
	message.emit(text)


## Shows a message to one player. Call on the server.
func tell(player: Player, text: String) -> void:
	_receive_message.rpc_id(player.get_multiplayer_authority(), text)


## Shows a message to everyone. Call on the server.
func tell_all(text: String) -> void:
	_receive_message.rpc(text)


func potion_price(potion: Dictionary) -> int:
	return roundi(get_recipe(potion.id).price * QUALITY_MULTIPLIERS[potion.quality])


func get_recipe(id: String) -> Dictionary:
	for recipe in RECIPES:
		if recipe.id == id:
			return recipe
	return {}


## The item a finished recipe produces.
func make_item(recipe: Dictionary, quality: int) -> Dictionary:
	var item := {"kind": "gear" if recipe.has("gear") else "potion", "id": recipe.id, "quality": quality}
	if recipe.has("count"):
		item["count"] = recipe.count
	return item


## How much an item adds to the suspicion load.
func item_load(item: Dictionary) -> int:
	if item.kind == "gear":
		return 0
	if item.kind == "potion":
		return 0 if get_recipe(item.id).has("legal") else POTION_LOAD
	return 0 if INGREDIENTS[item.id].has("legal") else INGREDIENT_LOAD


func item_name(item: Dictionary) -> String:
	if item.kind == "gear":
		return get_recipe(item.id).name
	if item.kind == "potion":
		return "%s %s" % [QUALITY_NAMES[item.quality], get_recipe(item.id).name]
	return INGREDIENTS[item.id].name


func item_color(item: Dictionary) -> Color:
	return INGREDIENTS[item.id].color if item.kind == "ingredient" else get_recipe(item.id).color


func item_icon(item: Dictionary) -> String:
	if item.kind == "ingredient":
		return INGREDIENTS[item.id].get("icon", "herb")
	return get_recipe(item.id).get("icon", "flask")


func is_placeable(item: Dictionary) -> bool:
	return item.kind == "gear" and get_recipe(item.id).has("scene")


## One line about an item: its name plus what matters most about it.
func item_summary(item: Dictionary) -> String:
	if item.id == "swift":
		return "%s, %.1f s" % [item_name(item), SWIFT_SECONDS[item.quality]]
	if item.kind == "potion" and get_recipe(item.id).has("price"):
		return "%s, sells for %d gold" % [item_name(item), potion_price(item)]
	return item_name(item)


## Name of the equipped item's action, or "" if it cannot be used.
func use_name(item: Dictionary) -> String:
	return "" if item.kind == "ingredient" else get_recipe(item.id).get("use", "")


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_apply.rpc_id(id, gold, over)


@rpc("authority", "call_local", "reliable")
func _apply(new_gold: int, new_over: bool) -> void:
	gold = new_gold
	over = new_over


@rpc("authority", "call_local", "reliable")
func _receive_message(text: String) -> void:
	message.emit(text)
