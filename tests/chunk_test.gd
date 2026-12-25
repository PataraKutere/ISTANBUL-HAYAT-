extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var city = load("res://main.tscn").instantiate()
	root.add_child(city)
	city.set_process(false)
	await physics_frame
	if city.active_chunks.is_empty():
		push_error("Initial building chunks missing")
		quit(1)
		return
	var old = city.active_chunks.keys()
	var destination = city.last_chunk
	for k in city.building_chunks:
		if absi(k.x)<=5 and absi(k.y)<=5 and (Vector2(k)-Vector2(city.last_chunk)).length()>6.0:
			destination = k
			break
	if destination == city.last_chunk:
		push_error("No distant interior test destination")
		quit(1)
		return
	city.player.freeze = true
	city.player.position = Vector3(destination.x*128.0+64.0,1000.0,destination.y*128.0+64.0)
	city.refresh_chunks()
	if not city.active_chunks.has(destination):
		push_error("Destination chunk missing")
		quit(1)
		return
	for k in city.active_chunks:
		if absi(k.x-destination.x)>3 or absi(k.y-destination.y)>3:
			push_error("Distant chunk retained")
			quit(1)
			return
	await physics_frame
	await physics_frame
	var x = destination.x*128.0+64.0
	var z = destination.y*128.0+64.0
	var h = city.terrain.height(x,z)
	var query = PhysicsRayQueryParameters3D.create(Vector3(x,h+2,z),Vector3(x,h-2,z))
	query.hit_back_faces = true
	var hit = city.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or absf(hit.position.y-h)>0.5:
		push_error("Streamed terrain collision missing at interior destination")
		quit(1)
		return
	if not city.terrain.patches.has(destination):
		push_error("Destination terrain patch missing")
		quit(1)
		return
	for k in city.terrain.patches:
		if absi(k.x-destination.x)>3 or absi(k.y-destination.y)>3:
			push_error("Distant terrain retained")
			quit(1)
			return
	for k in city.active_road_chunks:
		if absi(k.x-destination.x)>3 or absi(k.y-destination.y)>3:
			push_error("Distant road retained")
			quit(1)
			return
	print("Building chunk transition regression passed")
	quit(0)
