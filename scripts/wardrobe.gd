extends Node3D
## Switches a player between their two outfits. Guards know outfits, not faces, so a guard who
## knows one does not know the other, unless they watch the change happen.


func prompt(player: Player) -> String:
	return "[E] Change into your %s" % Player.OUTFIT_NAMES[1 - player.outfit]


## Runs on the server.
func interact(player: Player) -> void:
	var old_key := player.wanted_key()
	player.outfit = 1 - player.outfit
	var witnesses := 0
	for guard: Guard in get_tree().get_nodes_in_group("guards"):
		if old_key in guard.known and guard.can_see(player):
			guard.learn(player.wanted_key())
			witnesses += 1
	Game.tell(player, "A guard watched you change!" if witnesses > 0
		else "You changed into your %s." % Player.OUTFIT_NAMES[player.outfit])
