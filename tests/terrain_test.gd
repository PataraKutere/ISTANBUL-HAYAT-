extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var terrain = preload("res://terrain.gd").new()
	root.add_child(terrain)
	if not terrain.load_grid():
		push_error("SRTM grid missing")
		quit(1)
		return
	terrain.build()
	await physics_frame
	await physics_frame
	for p in [Vector2.ZERO,Vector2(100,100),Vector2(-200,300),Vector2(terrain.west*terrain.X+60,-terrain.north*terrain.Z+60),Vector2(terrain.east*terrain.X-60,-terrain.south*terrain.Z-60)]:
		var h = terrain.height(p.x,p.y)
		var q = PhysicsRayQueryParameters3D.create(Vector3(p.x,h+100,p.y),Vector3(p.x,h-100,p.y))
		q.hit_back_faces = true
		var hit = root.world_3d.direct_space_state.intersect_ray(q)
		if hit.is_empty() or absf(hit.position.y-h)>5.0:
			push_error("Terrain collision mismatch at %s expected %s hit %s" % [p,h,hit])
			quit(1)
			return
	print("SRTM terrain collision regression passed")
	quit(0)
