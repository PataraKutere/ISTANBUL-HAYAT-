extends SceneTree
func _initialize():
	call_deferred("run_test")
func run_test():
	var world = Node3D.new()
	root.add_child(world)
	var ground = StaticBody3D.new()
	var collision = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(500,1,500)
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
	var before_brake = car.linear_velocity.length()
	car.held["Gaz"] = false
	car.held["Fren"] = true
	for i in range(30):
		await physics_frame
	if car.linear_velocity.length() >= before_brake:
		push_error("Brake failed to reduce speed")
		quit(1)
		return
	car.held["Fren"] = false
	car.held["Sol"] = true
	for i in range(30):
		await physics_frame
	if absf(car.steering) < 0.05:
		push_error("Steering input failed")
		quit(1)
		return
	car.held["Sol"] = false
	car.exploration_mode = true
	car.held["Gaz"] = true
	await physics_frame
	await physics_frame
	if car.engine_force <= 2200.0:
		push_error("Exploration power failed")
		quit(1)
		return
	print("Vehicle movement, brake, steering and exploration tests passed")
	quit(0)
