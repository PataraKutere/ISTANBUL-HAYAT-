extends SceneTree
func _initialize():
	call_deferred("run_test")
func run_test():
	var world = Node3D.new()
	root.add_child(world)
	var ground = StaticBody3D.new()
	var collision = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(100,1,100)
	collision.shape = box
	ground.add_child(collision)
	ground.position.y = -0.5
	world.add_child(ground)
	var car = preload("res://car.gd").new()
	car.position.y = 1
	world.add_child(car)
	await physics_frame
	if car.get_children().filter(func(n): return n is VehicleWheel3D).size() != 4:
		push_error("Vehicle wheel count failed")
		quit(1)
		return
	for i in range(90):
		await physics_frame
	var start = car.global_position
	car.held["Gaz"] = true
	for i in range(180):
		await physics_frame
	if car.global_position.distance_to(start) < 0.5 or absf(car.global_position.y) > 5:
		push_error("Vehicle movement failed")
		quit(1)
		return
	print("Vehicle movement test passed")
	quit(0)
