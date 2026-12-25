extends Node3D
var agents = []
func setup(roads):
	var mesh = BoxMesh.new()
	mesh.size = Vector3(1.7,1.4,3.8)
	for road in roads:
		if agents.size() >= 24: break
		if road.tags.get("highway","") not in ["residential","secondary","tertiary"]: continue
		if road.points.size() < 3: continue
		var points = PackedVector3Array()
		for p in road.points:
			points.append(Vector3(p[0],0.8,p[1]))
		var car = MeshInstance3D.new()
		car.mesh = mesh
		add_child(car)
		car.position = points[0]
		agents.append({"node":car,"points":points,"target":1,"direction":1})
func _physics_process(delta):
	for a in agents:
		var car = a.node
		var target = a.points[a.target]
		var offset = target-car.position
		if offset.length() < 0.4:
			if a.target == a.points.size()-1: a.direction = -1
			elif a.target == 0: a.direction = 1
			a.target += a.direction
		else:
			car.look_at(target,Vector3.UP)
			car.position = car.position.move_toward(target,7.0*delta)
