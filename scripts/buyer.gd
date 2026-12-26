extends Node3D
## Buys everything the player carries that has a price.


func can_be_drugged() -> bool:
	return true


func fall_asleep(seconds: float) -> void:
	$Drugging.sleep(seconds)


func reset() -> void:
	$Drugging.wake()


func _process(_delta: float) -> void:
	$Bubble.text = "Zz" if $Drugging.asleep else ""


func prompt(player: Player) -> String:
	if $Drugging.asleep:
		return "Fast asleep. No business for now"
	var value := player.sale_value()
	if value > 0:
		return "[E] Sell potions for %d gold" % value
	if player.pack.is_empty():
		return "\"Bring me potions, not excuses.\""
	return "\"I only buy illegal potions. None of that.\""


func interact(player: Player) -> void:
	if $Drugging.asleep:
		return
	var total := player.sell_all()
	if total > 0:
		Game.tell(player, "Sold for %d gold." % total)
		Game.add_gold(total)
