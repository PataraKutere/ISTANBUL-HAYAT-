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
