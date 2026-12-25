extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var city = load("res://main.tscn").instantiate()
	root.add_child(city)
	for i in range(10):
		await physics_frame
	if not city.spawn_ready:
		push_error("City spawn not ready")
		quit(1)
		return
	var menu = city.get_node_or_null("MainMenu")
	var play = menu.find_child("ContinueButton",true,false) if menu else null
	if not is_instance_valid(play) or menu.visible or paused:
		push_error("Headless menu startup regression")
		quit(1)
		return
	menu.show()
	paused = true
	play.pressed.emit()
	if paused or menu.visible:
		push_error("Continue button failed to resume city")
		quit(1)
		return
	print("Main menu continue regression passed")
	city.set_process(false)
	for i in range(1800):
		await physics_frame
		var p = city.player.position
		if p.y < city.terrain.height(p.x,p.z)-1.0:
			push_error("Vehicle fell through actual terrain at frame %s position %s" % [i,p])
			quit(1)
			return
	print("Real city 30 second spawn regression passed")
	quit(0)
