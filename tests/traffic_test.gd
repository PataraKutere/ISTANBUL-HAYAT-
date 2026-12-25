extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var traffic = preload("res://traffic.gd").new()
	root.add_child(traffic)
	for i in range(240):
		var t = i/10.0
		if traffic.signal_green(0,t) and traffic.signal_green(1,t):
			push_error("Conflicting signal phases")
			quit(1)
			return
	var roads = []
	for i in range(3):
		roads.append({"tags":{"highway":"residential"},"nodes":[i+10,1,i+20],"points":[[i*20.0,-20.0],[0.0,0.0],[i*20.0+10.0,20.0]]})
	traffic.setup(roads)
	if traffic.signal_visuals.size() != 6 or traffic.agents.size() != 3:
		push_error("Junction visual or traffic count mismatch")
		quit(1)
		return
	await physics_frame
	print("Traffic signal regression passed")
	quit(0)
