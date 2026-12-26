@tool
class_name ModelLibrary
extends Resource
## Every 3D model the game uses. Open res://models.tres and drop in .glb or .tscn files.
## Empty slots keep their placeholder shapes.

@export_group("Characters")
@export var player: PackedScene:
	set(value):
		player = value
		emit_changed()
@export var player_disguise: PackedScene:
	set(value):
		player_disguise = value
		emit_changed()
@export var guard: PackedScene:
	set(value):
		guard = value
		emit_changed()
@export var buyer: PackedScene:
	set(value):
		buyer = value
		emit_changed()
@export var civilian: PackedScene:
	set(value):
		civilian = value
		emit_changed()
@export var clerk: PackedScene:
	set(value):
		clerk = value
		emit_changed()
@export var horse: PackedScene:
	set(value):
		horse = value
		emit_changed()

@export_group("Ingredients")
@export var frostcap: PackedScene:
	set(value):
		frostcap = value
		emit_changed()
@export var nightshade: PackedScene:
	set(value):
		nightshade = value
		emit_changed()
@export var emberroot: PackedScene:
	set(value):
		emberroot = value
		emit_changed()
@export var yarrow: PackedScene:
	set(value):
		yarrow = value
		emit_changed()
@export var silverleaf: PackedScene:
	set(value):
		silverleaf = value
		emit_changed()
@export var ore: PackedScene:
	set(value):
		ore = value
		emit_changed()
@export var metal_bar: PackedScene:
	set(value):
		metal_bar = value
		emit_changed()
@export var rag: PackedScene:
	set(value):
		rag = value
		emit_changed()

@export_group("Props")
@export var cauldron: PackedScene:
	set(value):
		cauldron = value
		emit_changed()
@export var crates: PackedScene:
	set(value):
		crates = value
		emit_changed()
@export var cart: PackedScene:
	set(value):
		cart = value
		emit_changed()
@export var well: PackedScene:
	set(value):
		well = value
		emit_changed()
@export var crafting_bench: PackedScene:
	set(value):
		crafting_bench = value
		emit_changed()
@export var bang_snap: PackedScene:
	set(value):
		bang_snap = value
		emit_changed()
@export var storage_crate: PackedScene:
	set(value):
		storage_crate = value
		emit_changed()
@export var wood: PackedScene:
	set(value):
		wood = value
		emit_changed()
@export var potion: PackedScene:
	set(value):
		potion = value
		emit_changed()
@export var hay: PackedScene:
	set(value):
		hay = value
		emit_changed()
@export var logs: PackedScene:
	set(value):
		logs = value
		emit_changed()
@export var barrel: PackedScene:
	set(value):
		barrel = value
		emit_changed()
@export var low_wall: PackedScene:
	set(value):
		low_wall = value
		emit_changed()
@export var metal_balls: PackedScene:
	set(value):
		metal_balls = value
		emit_changed()
@export var smelter: PackedScene:
	set(value):
		smelter = value
		emit_changed()
@export var wardrobe: PackedScene:
	set(value):
		wardrobe = value
		emit_changed()
@export var poster_board: PackedScene:
	set(value):
		poster_board = value
		emit_changed()
@export var campfire: PackedScene:
	set(value):
		campfire = value
		emit_changed()

@export_group("Nature")
@export var tree: PackedScene:
	set(value):
		tree = value
		emit_changed()
@export var heart_tree: PackedScene:
	set(value):
		heart_tree = value
		emit_changed()
@export var rock: PackedScene:
	set(value):
		rock = value
		emit_changed()
@export var fallen_log: PackedScene:
	set(value):
		fallen_log = value
		emit_changed()
@export var lake: PackedScene:
	set(value):
		lake = value
		emit_changed()

@export_group("Buildings")
@export var keep: PackedScene:
	set(value):
		keep = value
		emit_changed()
@export var stable: PackedScene:
	set(value):
		stable = value
		emit_changed()
@export var stable_roof: PackedScene:
	set(value):
		stable_roof = value
		emit_changed()
@export var tower: PackedScene:
	set(value):
		tower = value
		emit_changed()
@export var shop: PackedScene:
	set(value):
		shop = value
		emit_changed()
@export var shop_roof: PackedScene:
	set(value):
		shop_roof = value
		emit_changed()
@export var barracks: PackedScene:
	set(value):
		barracks = value
		emit_changed()
@export var barracks_roof: PackedScene:
	set(value):
		barracks_roof = value
		emit_changed()
