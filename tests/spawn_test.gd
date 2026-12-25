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
	var wall: CollisionShape3D
	for chunk in city.active_chunks.values():
		for body in chunk.get_children():
			if body is StaticBody3D:
				for shape in body.get_children():
					if shape is CollisionShape3D and shape.shape is BoxShape3D and shape.shape.size.x > 4.0:
						wall = shape
						break
			if is_instance_valid(wall): break
		if is_instance_valid(wall): break
	if not is_instance_valid(wall):
		push_error("No real building wall collider found")
		quit(1)
		return
	var normal = wall.global_transform.basis.z.normalized()
	var center = wall.global_position
	center.y = city.terrain.height(center.x,center.z)+1.0
	var state = city.get_world_3d().direct_space_state
	for side in [-1.0,1.0]:
		var query = PhysicsRayQueryParameters3D.create(center+normal*side*2.0,center-normal*side*0.1)
		query.exclude = [city.player.get_rid()]
		var hit = state.intersect_ray(query)
		if hit.is_empty() or not hit.collider is StaticBody3D:
			push_error("Real building wall missing collision on side "+str(side))
			quit(1)
			return
	if not city.player.continuous_cd:
		push_error("Vehicle CCD disabled")
		quit(1)
		return
	print("Real building two-sided wall and vehicle CCD regression passed")
	# Drive the actual player rigid body into the streamed wall.
	var car = city.player
	var start = center+normal*7.0
	start.y = city.terrain.height(start.x,start.z)+1.0
	car.freeze = true
	car.global_position = start
	car.rotation = Vector3(0,atan2(-normal.x,-normal.z),0)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await physics_frame
	car.freeze = false
	car.linear_velocity = -normal*18.0
	for i in range(60):
		await physics_frame
		if (car.global_position-center).dot(normal) < -0.5:
			push_error("Player vehicle penetrated real building wall")
			quit(1)
			return
	print("Moving player vehicle wall regression passed")
	quit(0)
