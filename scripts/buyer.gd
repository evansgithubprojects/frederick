extends Node3D
## Buys everything the player carries that has a price.


func prompt(player: Player) -> String:
	var value := player.sale_value()
	if value > 0:
		return "[E] Sell potions for %d gold" % value
	if player.pack.is_empty():
		return "\"Bring me potions, not excuses.\""
	return "\"I only buy illegal potions. None of that.\""


func interact(player: Player) -> void:
	var total := player.sell_all()
	if total > 0:
		Game.tell(player, "Sold for %d gold." % total)
		Game.add_gold(total)
