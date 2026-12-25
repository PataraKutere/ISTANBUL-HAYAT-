extends SceneTree
func _initialize():
	call_deferred("run_test")
func run_test():
	var world = Node3D.new()
	root.add_child(world)
	var ground = StaticBody3D.new()
	var collision = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(2000,1,2000)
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
	car.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,1,0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.held["Gaz"] = true
	car.held["Fren"] = false
	car.held["Sol"] = false
	car.held["Sağ"] = false
	var peak = 0.0
	var t60 = -1.0
	var t100 = -1.0
	for frame in range(1200):
		await physics_frame
		var kmh = Vector2(car.linear_velocity.x,car.linear_velocity.z).length()*3.6
		peak = maxf(peak,kmh)
		if kmh >= 60.0 and t60 < 0.0: t60 = frame/60.0
		if kmh >= 100.0 and t100 < 0.0: t100 = frame/60.0
	print("Measured peak km/h: ",peak,"; 0-60 seconds: ",t60,"; 0-100 seconds: ",t100)
	if peak > 180.0:
		push_error("Exploration speed limiter regression")
		quit(1)
		return
	if t60 < 0.0 or t100 < 0.0:
		push_error("Acceleration target not reached in 20 seconds")
		quit(1)
		return
	car.held["Sol"] = true
	for frame in range(120):
		await physics_frame
		if car.global_transform.basis.y.dot(Vector3.UP) < 0.5:
			push_error("Vehicle stability regression")
			quit(1)
			return
	car.held["Gaz"] = false
	car.held["Sol"] = false
	car.right_vehicle()
	await physics_frame
	if car.global_transform.basis.y.dot(Vector3.UP) < 0.9:
		push_error("Vehicle recovery failed")
		quit(1)
		return
	car.held["Gaz"] = false
	car.held["Sol"] = false
	ground.rotation.x = -deg_to_rad(8.0)
	car.global_transform = Transform3D(Basis(Vector3.RIGHT,-deg_to_rad(8.0)),Vector3(0,2,0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	for frame in range(90):
		await physics_frame
	var hill_start = car.global_position
	car.held["Gaz"] = true
	for frame in range(300):
		await physics_frame
	print("Hill displacement: ",car.global_position-hill_start)
	if car.global_position.y < hill_start.y+0.5:
		push_error("Uphill driving regression")
		quit(1)
		return
	car.held["Gaz"] = false
	ground.rotation = Vector3.ZERO
	car.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,1,0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	for frame in range(90):
		await physics_frame
	var reverse_start = car.global_position
	car.held["Fren"] = true
	for frame in range(180):
		await physics_frame
		if car.global_transform.basis.y.dot(Vector3.UP) < 0.5:
			push_error("Reverse stability regression")
			quit(1)
			return
	var reverse_distance = reverse_start.z-car.global_position.z
	print("Reverse distance in 3 seconds: ",reverse_distance)
	if reverse_distance < 2.0 or not car.reverse_engaged:
		push_error("Sustained reverse regression")
		quit(1)
		return
	car.held["Sol"] = true
	for frame in range(90):
		await physics_frame
		if car.global_transform.basis.y.dot(Vector3.UP) < 0.5:
			push_error("Reverse steering stability regression")
			quit(1)
			return
	quit(0)
