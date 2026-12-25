extends Node3D
## Buys every potion the player carries.


func prompt(player: Player) -> String:
	if player.pack.any(func(i): return i.kind == "potion"):
		return "[E] Sell potions"
	return "\"Bring me potions, not excuses.\""


func interact(player: Player) -> void:
	var total := 0
	for potion in player.take_potions():
		total += Game.potion_price(potion)
	if total > 0:
		Game.say("Sold for %d gold." % total)
		Game.add_gold(total)
