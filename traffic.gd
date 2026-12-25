extends Node3D
var agents = []
var elevation = null
var signals = {}
var elapsed = 0.0
var signal_visuals = []
var visual_clock = 0.0
var focus: Node3D
var route_candidates = []
var route_clock = 0.0
func lane_offset(tags: Dictionary) -> float:
	var lanes = clampf(float(tags.get("lanes","2")),1.0,8.0)
	var width = clampf(float(tags.get("width",str(lanes*3.1))),2.0,28.0)
	return 0.0 if lanes == 1.0 else clampf(width*0.25,0.8,1.8)
func signal_green(axis: int, seconds: float) -> bool:
	var phase = fmod(seconds, 24.0)
	return (phase < 10.0 if axis == 0 else phase >= 12.0 and phase < 22.0)
func setup(roads, terrain = null):
	elevation = terrain
	for road in roads:
		if road.tags.get("highway", "") not in ["primary","secondary","tertiary","residential"]: continue
		for i in range(road.nodes.size()):
			var id = str(road.nodes[i])
			signals[id] = signals.get(id,0)+1
	var placed = {}
	for road in roads:
		for i in range(road.nodes.size()):
			var id = str(road.nodes[i])
			if signals.get(id,0) < 3 or placed.has(id): continue
			placed[id] = true
			var p = road.points[i]
			var pole = Node3D.new()
			add_child(pole)
			pole.position = Vector3(p[0]+3.0,terrain.height(p[0]+3.0,p[1]+3.0) if terrain != null else 0.0,p[1]+3.0)
			var stem = MeshInstance3D.new()
			var cylinder = CylinderMesh.new()
			cylinder.top_radius = 0.08
			cylinder.bottom_radius = 0.08
			cylinder.height = 3.2
			stem.mesh = cylinder
			stem.position.y = 1.6
			pole.add_child(stem)
			for axis in [0,1]:
				var lamp = MeshInstance3D.new()
				var housing = BoxMesh.new()
				housing.size = Vector3(0.30,0.82,0.22)
				lamp.mesh = housing
				lamp.position = Vector3(0.22*axis,3.1,0.22*(1-axis))
				var mat = StandardMaterial3D.new()
				mat.albedo_color = Color(0.045,0.045,0.05)
				lamp.material_override = mat
				pole.add_child(lamp)
				lamp.rotation.y = axis*PI/2
				for index in range(3):
					var lens = MeshInstance3D.new()
					var disc = SphereMesh.new()
					disc.radius = 0.095
					disc.height = 0.19
					lens.mesh = disc
					lens.scale.z = 0.35
					lens.position = Vector3(0,0.25-index*0.25,0.12)
					var lens_mat = StandardMaterial3D.new()
					lens_mat.emission_enabled = true
					lens.material_override = lens_mat
					lamp.add_child(lens)
					signal_visuals.append({"material":lens_mat,"axis":axis,"index":index})
	var mesh = BoxMesh.new()
	mesh.size = Vector3(1.7,1.4,3.8)
	for road in roads:
		
		if road.tags.get("highway","") not in ["residential","secondary","tertiary"]: continue
		if road.points.size() < 3: continue
		var points = PackedVector3Array()
		for p in road.points:
			points.append(Vector3(p[0],0.8 + (terrain.height(p[0],p[1]) if terrain != null else 0.0),p[1]))
		var one_way = str(road.tags.get("oneway","no")) in ["yes","1","true","-1"]
		var nodes = road.nodes.duplicate()
		if str(road.tags.get("oneway","no")) == "-1":
			points.reverse()
			nodes.reverse()
		route_candidates.append({"points":points,"nodes":nodes,"one_way":one_way,"lane_offset":lane_offset(road.tags),"cruise":10.0 if road.tags.get("highway","") == "tertiary" else 7.0})
		if agents.size() >= 24: continue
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
		car.position = points[0] + (points[1]-points[0]).normalized().cross(Vector3.UP)*lane_offset(road.tags)
		car.rotation.y = atan2(points[1].x-points[0].x,points[1].z-points[0].z)
		agents.append({"node":car,"points":points,"target":1,"direction":1,"nodes":nodes,"one_way":one_way,"lane_offset":lane_offset(road.tags),"speed":0.0,"cruise":10.0 if road.tags.get("highway","") == "tertiary" else 7.0})
func _physics_process(delta):
	elapsed += delta
	route_clock += delta
	if route_clock > 2.0 and is_instance_valid(focus):
		route_clock = 0.0
		for a in agents:
			if a.node.global_position.distance_to(focus.global_position)<550.0 and not a.get("finished",false): continue
			for attempt in range(40):
				var route = route_candidates.pick_random()
				var distance = route.points[0].distance_to(focus.global_position)
				if distance < 120.0 or distance > 350.0: continue
				a.points = route.points
				a.nodes = route.nodes
				a.one_way = route.one_way
				a.lane_offset = route.lane_offset
				a.finished = false
				a.cruise = route.cruise
				a.target = 1
				a.direction = 1
				a.speed = 0.0
				var initial = route.points[1]-route.points[0]
				initial.y = 0.0
				a.node.position = route.points[0]+initial.normalized().cross(Vector3.UP)*float(a.lane_offset)
				a.node.rotation.y = atan2(initial.x,initial.z)
				break
	visual_clock += delta
	var refresh_lights = visual_clock >= 0.25
	if refresh_lights: visual_clock = 0.0
	for lamp in signal_visuals:
		if not refresh_lights: break
		var phase = fmod(elapsed,24.0)
		var amber = (phase >= 10.0 and phase < 12.0) if lamp.axis == 0 else (phase >= 22.0)
		var active = 1 if amber else (2 if signal_green(lamp.axis,elapsed) else 0)
		var color = [Color.RED,Color(1.0,0.65,0.02),Color.GREEN][lamp.index]
		lamp.material.albedo_color = color if lamp.index == active else color*0.12
		lamp.material.emission = color if lamp.index == active else Color.BLACK
	for a in agents:
		var car = a.node
		if a.get("finished",false): continue
		if is_instance_valid(focus) and car.global_position.distance_squared_to(focus.global_position) > 550.0*550.0: continue
		var target = a.points[a.target]
		var previous = a.points[a.target-a.direction]
		var forward = (target-previous)
		forward.y = 0.0
		var lane = forward.normalized().cross(Vector3.UP)*float(a.lane_offset)
		target += lane
		if elevation != null: target.y = elevation.height(target.x,target.z)+0.8
		var offset = target-car.position
		if offset.length() < 0.4:
			if a.target == a.points.size()-1 and a.one_way:
				a.finished = true
				a.speed = 0.0
				continue
			if a.target == a.points.size()-1: a.direction = -1
			elif a.target == 0: a.direction = 1
			a.target += a.direction
		else:
			var heading = Vector3(offset.x,0.0,offset.z)
			if heading.length_squared() > 0.01:
				car.rotation.y = lerp_angle(car.rotation.y,atan2(heading.x,heading.z),minf(1.0,delta*5.0))
			var query = PhysicsRayQueryParameters3D.create(car.global_position,car.global_position+offset.normalized()*maxf(5.0,float(a.speed)*1.4))
			query.exclude = [car.get_rid()]
			var occupied = false
			var axis = 0 if absf(forward.x) > absf(forward.z) else 1
			if offset.length() < 8.0 and signals.get(str(a.nodes[a.target]),0) >= 3 and not signal_green(axis,elapsed):
				occupied = true
			if offset.length() < 8.0:
				for other in agents:
					if other.node != car and other.node.position.distance_to(target) < 4.0 and other.node.get_instance_id() < car.get_instance_id():
						occupied = true
						break
			var blocked = occupied or not car.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
			var travel = heading.normalized()
			var lateral = travel.cross(Vector3.UP)
			for other in agents:
				if other.node == car: continue
				var separation = other.node.global_position-car.global_position
				var ahead = separation.dot(travel)
				if ahead > 0.0 and ahead < 5.0+float(a.speed)*1.2 and absf(separation.dot(lateral)) < 2.1:
					blocked = true
					break
			for side in [-0.75,0.75]:
				var start = car.global_position+lateral*side
				var probe = PhysicsRayQueryParameters3D.create(start,start+travel*maxf(5.5,float(a.speed)*1.5))
				probe.exclude = [car.get_rid()]
				if not car.get_world_3d().direct_space_state.intersect_ray(probe).is_empty():
					blocked = true
					break
			var desired = 0.0 if blocked else float(a.cruise)
			if offset.length() < 8.0:
				desired = minf(desired,3.5)
			a.speed = move_toward(float(a.speed),desired,delta*(8.0 if blocked else 2.5))
			if not blocked:
				var facing = car.global_transform.basis.z.normalized()
				if facing.dot(heading.normalized()) > 0.94:
					car.position = car.position.move_toward(target,float(a.speed)*delta)
				if elevation != null: car.position.y = elevation.height(car.position.x,car.position.z)+0.8
