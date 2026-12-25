extends PanelContainer
## Lists recipes by station. Built from Game.RECIPES, so new recipes appear by themselves.
## Prisoners see only the dungeon's recipes, and everyone else sees only the others.
## Shown while the key is held. The game keeps running.

const DUNGEON_STATION := "dungeon"

var _in_dungeon := false

@onready var _text: RichTextLabel = $Text


func _ready() -> void:
	visible = false
	_text.text = _build_text()


func _process(_delta: float) -> void:
	visible = Input.is_action_pressed("recipe_book") and not Net.loading
	var player := Net.local_player()
	var in_dungeon := player != null and player.jailed
	if in_dungeon != _in_dungeon:
		_in_dungeon = in_dungeon
		_text.text = _build_text()


func _build_text() -> String:
	var stations: Array[String] = []
	for recipe in Game.RECIPES:
		if (recipe.station == DUNGEON_STATION) == _in_dungeon and recipe.station not in stations:
			stations.append(recipe.station)

	var text := "[center][font_size=26]Recipe book[/font_size][/center]\n"
	for station in stations:
		text += "\n[font_size=20][color=#ffcf70]%s[/color][/font_size]\n[table=3]" % \
			Game.STATION_NAMES.get(station, station.capitalize())
		for recipe in Game.RECIPES:
			if recipe.station == station:
				text += _recipe_row(recipe)
		text += "[/table]\n"
	return text.strip_edges()


func _recipe_row(recipe: Dictionary) -> String:
	var needs: Array = Game.needs_with_counts(recipe).map(func(need):
		var ingredient: Dictionary = Game.material_info(need[0])
		return _colored("%d %s" % [need[1], ingredient.name], ingredient.color))
	var result := Game.recipe_result(recipe)
	if recipe.has("count"):
		result = "makes %d, %s" % [recipe.count, result]
	result = "[color=%s]%s[/color]" % ["#ffcf40" if recipe.has("price") else "#9aa3b5", result]
	var row := ""
	for cell: String in [_colored(recipe.name, recipe.color), " + ".join(needs), result]:
		row += "[cell expand=1 padding=4,3,16,3]%s[/cell]" % cell
	return row


func _colored(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.lightened(0.35).to_html(false), text]
