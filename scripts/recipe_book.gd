extends PanelContainer
## Lists every recipe by station. Built from Game.RECIPES, so new recipes appear by themselves.
## Shown while the key is held. The game keeps running.

@onready var _text: RichTextLabel = $Text


func _ready() -> void:
	visible = false
	_text.text = _build_text()


func _process(_delta: float) -> void:
	visible = Input.is_action_pressed("recipe_book") and not Net.loading


func _build_text() -> String:
	var stations: Array[String] = []
	for recipe in Game.RECIPES:
		if recipe.station not in stations:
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
	var needs: Array = recipe.needs.map(func(id):
		var ingredient: Dictionary = Game.INGREDIENTS[id]
		return _colored(ingredient.name, ingredient.color))
	var result: String = recipe.effect if recipe.has("effect") else "sells for %d gold" % recipe.price
	if recipe.has("count"):
		result = "makes %d, %s" % [recipe.count, result]
	var row := ""
	for cell: String in [_colored(recipe.name, recipe.color), " + ".join(needs), result]:
		row += "[cell expand=1 padding=4,3,16,3]%s[/cell]" % cell
	return row


func _colored(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.lightened(0.35).to_html(false), text]
