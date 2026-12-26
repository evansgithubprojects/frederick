extends Node3D
## The king's clerk. Accepts perfect Healing Salves toward a prisoner's quota.


func prompt(player: Player) -> String:
	if player.pack.any(func(i): return i.kind == "potion"):
		return "[E] Deliver salves"
	return "\"The king wants %d more perfect salves.\"" % (player.quota - player.delivered)


func interact(player: Player) -> void:
	if not player.jailed:
		return
	var potions := player.take_potions()
	var good := potions.filter(func(p): return p.id == "salve" and p.quality == Game.MAX_QUALITY).size()
	if potions.is_empty():
		return
	if good < potions.size():
		Game.tell(player, "The clerk accepts %d and pours out the rest. \"Only perfect ones!\"" % good)
	else:
		Game.tell(player, "The clerk accepts %d." % good)
	player.deliver(good)
