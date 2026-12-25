extends Node
## Item data and shared run state. Autoloaded as "Game".
## Only the server changes run state; it pushes every change to the other peers.
## Per-player state (pack, sentence) lives on the Player.

signal message(text: String)

const GOLD_GOAL := 200
const INGREDIENT_LOAD := 1
const POTION_LOAD := 2

## An ingredient is illegal only if a contraband recipe needs it, or if it is marked
## "contraband": true because it is illegal in itself. See is_contraband().
const INGREDIENTS := {
	"frostcap": {"name": "Frostcap", "color": Color(0.45, 0.8, 1.0)},
	"nightshade": {"name": "Nightshade", "color": Color(0.65, 0.3, 0.95)},
	"emberroot": {"name": "Emberroot", "color": Color(1.0, 0.45, 0.15)},
	"wood": {"name": "Wood", "color": Color(0.6, 0.4, 0.22), "icon": "wood"},
	"yarrow": {"name": "Yarrow", "color": Color(1.0, 0.9, 0.5)},
	"silverleaf": {"name": "Silverleaf", "color": Color(0.75, 0.85, 0.8)},
}

## "station" is where it is made. "gear" is equipped and used rather than sold, and does not
## look suspicious. "use" is the control hint shown while it is equipped. "scene" makes it
## placeable (see placeable.gd). "icon" picks a drawing in item_slots.gd; the default is a flask.
## "levels" is what the skill check improves, for 0 to 3 good hits, and "level_text" describes it.
## Potions without levels get a better price instead. "difficulty" makes the stirs harder, from
## 0 to 2. Potions that sell for more should need more ingredients and be more difficult.
const RECIPES: Array[Dictionary] = [
	{"id": "sleep", "name": "Sleeping Draught", "station": "cauldron",
		"needs": ["frostcap", "nightshade"], "price": 20, "color": Color(0.5, 0.5, 1.0)},
	{"id": "wolf", "name": "Wolfsblood Tonic", "station": "cauldron",
		"needs": ["frostcap", "emberroot", "emberroot"], "price": 30, "difficulty": 1, "color": Color(0.75, 0.15, 0.2)},
	{"id": "dragon", "name": "Dragon's Breath", "station": "cauldron",
		"needs": ["nightshade", "nightshade", "emberroot", "emberroot"], "price": 40, "difficulty": 2, "color": Color(1.0, 0.5, 0.1)},
	{"id": "swift", "name": "Swiftfoot Tonic", "station": "cauldron",
		"needs": ["frostcap", "frostcap"], "gear": true, "use": "Drink",
		"effect": "run faster than guards", "levels": [3.0, 4.5, 6.0, 8.0], "level_text": "%s s", "color": Color(0.3, 0.9, 1.0)},
	{"id": "snaps", "name": "Bang Snaps", "station": "bench",
		"needs": ["emberroot", "emberroot"], "gear": true, "use": "Throw", "count": 3,
		"effect": "distract guards", "levels": [10.0, 13.0, 16.0, 20.0], "level_text": "%s m bang", "color": Color(0.8, 0.6, 0.35), "icon": "snaps"},
	{"id": "storage_crate", "name": "Storage Crate", "station": "bench",
		"needs": ["wood", "wood"], "gear": true, "use": "Place",
		"scene": "res://scenes/placeables/storage_crate.tscn",
		"effect": "storage for the team", "levels": [4, 6, 8, 10], "level_text": "%s slots", "color": Color(0.62, 0.42, 0.24), "icon": "crate"},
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
const DIFFICULTY_NAMES := ["easy", "tricky", "hard"]
const QUALITY_NAMES := ["Swill", "Weak", "Fine", "Perfect"]
const QUALITY_MULTIPLIERS := [0.5, 0.75, 1.0, 1.5]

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


## What the buyer pays, or 0 if the item cannot be sold. Only recipes with a "price" can.
func sell_price(item: Dictionary) -> int:
	if item.kind != "potion" or not get_recipe(item.id).has("price"):
		return 0
	return roundi(get_recipe(item.id).price * QUALITY_MULTIPLIERS[item.quality])


## A recipe's ingredients with amounts, in recipe order, such as [["emberroot", 2]].
func needs_with_counts(recipe: Dictionary) -> Array:
	var result := []
	for id in recipe.needs:
		if not result.any(func(entry): return entry[0] == id):
			result.append([id, recipe.needs.count(id)])
	return result


## What a recipe's product is for, including whether it can be sold.
func recipe_result(recipe: Dictionary) -> String:
	if recipe.has("price"):
		return "sells for %d gold, %s to brew" % [recipe.price, DIFFICULTY_NAMES[recipe.get("difficulty", 0)]]
	if recipe.has("levels"):
		return "%s, %s to %s, not for sale" % [recipe.effect, _short(recipe.levels[0]),
			recipe.level_text % _short(recipe.levels[-1])]
	return "%s, not for sale" % recipe.effect


## 8.0 becomes "8", and 4.5 stays "4.5".
func _short(value: float) -> String:
	return str(value).trim_suffix(".0")


## What the skill check improved on this item, such as seconds or slots.
func item_level(item: Dictionary) -> float:
	return get_recipe(item.id).levels[item.quality]


## What the player gets for this many good hits.
func quality_preview(recipe: Dictionary, quality: int) -> String:
	if recipe.has("levels"):
		return "So far: " + recipe.level_text % _short(recipe.levels[quality])
	var preview: String = "So far: " + QUALITY_NAMES[quality]
	if recipe.has("price"):
		preview += ", %d gold" % sell_price(make_item(recipe, quality))
	return preview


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


## Illegal products are potions, except those marked "legal". Gear is never illegal.
func is_contraband_recipe(recipe: Dictionary) -> bool:
	return not recipe.has("gear") and not recipe.has("legal")


func is_contraband(item: Dictionary) -> bool:
	if item.kind != "ingredient":
		return is_contraband_recipe(get_recipe(item.id))
	return INGREDIENTS[item.id].has("contraband") or RECIPES.any(func(recipe):
		return item.id in recipe.needs and is_contraband_recipe(recipe))


## How much an item adds to the suspicion load.
func item_load(item: Dictionary) -> int:
	if not is_contraband(item):
		return 0
	return INGREDIENT_LOAD if item.kind == "ingredient" else POTION_LOAD


func item_name(item: Dictionary) -> String:
	if item.kind == "gear":
		return get_recipe(item.id).name
	if item.kind == "potion":
		return "%s %s" % [QUALITY_NAMES[item.quality], get_recipe(item.id).name]
	return INGREDIENTS[item.id].name


## The name plus what the skill check gave it.
func item_title(item: Dictionary) -> String:
	if item.kind == "ingredient" or not get_recipe(item.id).has("levels"):
		return item_name(item)
	return "%s, %s" % [item_name(item), get_recipe(item.id).level_text % _short(item_level(item))]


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
	var summary := item_title(item)
	var price := sell_price(item)
	return summary + (", sells for %d gold" % price if price > 0 else ", not for sale")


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
