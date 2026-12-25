extends Node3D
var agents = []
var elevation = null
func setup(roads, terrain = null):
	elevation = terrain
	var mesh = BoxMesh.new()
	mesh.size = Vector3(1.7,1.4,3.8)
	for road in roads:
		if agents.size() >= 24: break
		if road.tags.get("highway","") not in ["residential","secondary","tertiary"]: continue
		if road.points.size() < 3: continue
		var points = PackedVector3Array()
		for p in road.points:
			points.append(Vector3(p[0],0.8 + (terrain.height(p[0],p[1]) if terrain != null else 0.0),p[1]))
		var car = AnimatableBody3D.new()
		var visual = preload("res://assets/traffic_car.gd").new()
		car.add_child(visual)
		var collision = CollisionShape3D.new()
		var shape = BoxShape3D.new()
		shape.size = mesh.size
		collision.shape = shape
		car.add_child(collision)
		car.sync_to_physics = false
		add_child(car)
		car.position = points[0]
		agents.append({"node":car,"points":points,"target":1,"direction":1})
func _physics_process(delta):
	for a in agents:
		var car = a.node
		var target = a.points[a.target]
		var previous = a.points[a.target-a.direction]
		var forward = (target-previous)
		forward.y = 0.0
		var lane = forward.normalized().cross(Vector3.UP)*1.4
		target += lane
		if elevation != null: target.y = elevation.height(target.x,target.z)+0.8
		var offset = target-car.position
		if offset.length() < 0.4:
			if a.target == a.points.size()-1: a.direction = -1
			elif a.target == 0: a.direction = 1
			a.target += a.direction
		else:
			car.look_at(target,Vector3.UP)
			var query = PhysicsRayQueryParameters3D.create(car.global_position,car.global_position+offset.normalized()*5.0)
			query.exclude = [car.get_rid()]
			var occupied = false
			if offset.length() < 8.0:
				for other in agents:
					if other.node != car and other.node.position.distance_to(target) < 4.0 and other.node.get_instance_id() < car.get_instance_id():
						occupied = true
						break
			if not occupied and car.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
				car.position = car.position.move_toward(target,7.0*delta)
				if elevation != null: car.position.y = elevation.height(car.position.x,car.position.z)+0.8
