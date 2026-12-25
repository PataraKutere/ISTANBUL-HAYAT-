extends Node3D
func _ready():
	var file = FileAccess.open("res://data/kayisdagi.json", FileAccess.READ)
	if file == null:
		push_error("Missing real OSM data")
		return
	var data = JSON.parse_string(file.get_as_text())
	var mesh = ImmediateMesh.new()
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.18,0.19,0.21)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for road in data.roads:
		var p = road.points
		for i in range(p.size()-1):
			var a = Vector3(p[i][0],0.03,p[i][1])
			var b = Vector3(p[i+1][0],0.03,p[i+1][1])
			var d = (b-a).normalized().cross(Vector3.UP)*3.0
			if a.distance_to(b)<0.01: continue
			for v in [a-d,b-d,b+d,a-d,b+d,a+d]:
				mesh.surface_add_vertex(v)
	mesh.surface_end()
	var instance = MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)
	var walls = ImmediateMesh.new()
	var wallmat = StandardMaterial3D.new()
	wallmat.albedo_color = Color(0.65,0.61,0.55)
	wallmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	walls.surface_begin(Mesh.PRIMITIVE_TRIANGLES,wallmat)
	for building in data.buildings:
		var p = building.points
		var h = clampf(float(building.tags.get("building:levels","3"))*3.0,3.0,60.0)
		for i in range(p.size()-1):
			var a = Vector3(p[i][0],0,p[i][1])
			var b = Vector3(p[i+1][0],0,p[i+1][1])
			var u = Vector3.UP*h
			for v in [a,b,b+u,a,b+u,a+u]:
				walls.surface_add_vertex(v)
		var polygon = PackedVector2Array()
		for i in range(p.size()-1):
			polygon.append(Vector2(p[i][0],p[i][1]))
		var indices = Geometry2D.triangulate_polygon(polygon)
		for i in indices:
			walls.surface_add_vertex(Vector3(polygon[i].x,h,polygon[i].y))
	walls.surface_end()
	var buildings = MeshInstance3D.new()
	buildings.mesh = walls
	add_child(buildings)
	var ground = MeshInstance3D.new()
	var plane = PlaneMesh.new()
	plane.size = Vector2(3000,3000)
	ground.mesh = plane
	add_child(ground)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-30,0)
	add_child(sun)
	var camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0,180,200)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var label = Label.new()
	label.text = "Kayışdağı | © OpenStreetMap contributors (ODbL)"
	add_child(label)
