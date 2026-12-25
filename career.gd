extends Node
var balance: int = 0
var completed: int = 0
var phase: int = 0
var kind: String = ""
var pickup: Vector3
var destination: Vector3
var reward: int = 0
var points: Array[Vector3] = []
var status: Label
var marker: MeshInstance3D
var bearing: String = ""
func setup(roads, terrain, city):
	for road in roads:
		if road.tags.get("highway","") not in ["residential","secondary","tertiary"]: continue
		for i in range(road.points.size()-1):
			var a = Vector2(road.points[i][0],road.points[i][1])
			var b = Vector2(road.points[i+1][0],road.points[i+1][1])
			if a.distance_to(b)<12: continue
			var p = (a+b)*0.5
			if absf(p.x)>700 or absf(p.y)>650: continue
			points.append(Vector3(p.x,terrain.height(p.x,p.y)+0.3,p.y))
	var save = ConfigFile.new()
	if save.load("user://career.cfg") == OK:
		balance = maxi(0,int(save.get_value("career","balance",0)))
		completed = maxi(0,int(save.get_value("career","completed",0)))
	var layer = CanvasLayer.new()
	add_child(layer)
	var panel = VBoxContainer.new()
	panel.position = Vector2(220,16)
	layer.add_child(panel)
	status = Label.new()
	panel.add_child(status)
	var row = HBoxContainer.new()
	panel.add_child(row)
	for title in ["Kurye","Yük","Taksi"]:
		var button = Button.new()
		button.text = title
		row.add_child(button)
		button.pressed.connect(func(): start_job(title,city.player.global_position))
	marker = MeshInstance3D.new()
	var mesh = CylinderMesh.new()
	mesh.top_radius = 2.0
	mesh.bottom_radius = 2.0
	mesh.height = 0.2
	marker.mesh = mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.1,0.9,0.3)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = mat
	city.add_child(marker)
	marker.visible = false
	update_status()
func start_job(title: String, origin: Vector3):
	if phase != 0 or points.size()<2: return
	var nearest = INF
	for p in points:
		var d = p.distance_to(origin)
		if d>35 and d<nearest:
			nearest = d
			pickup = p
	if nearest == INF: return
	var best = INF
	for p in points:
		var d = absf(p.distance_to(pickup)-350.0)
		if d<best:
			best = d
			destination = p
	if destination.distance_to(pickup)<50: return
	kind = title
	reward = roundi(50+pickup.distance_to(destination)*(0.4 if title=="Kurye" else 0.7 if title=="Yük" else 0.55))
	phase = 1
	marker.position = pickup
	marker.visible = true
	update_status()
func tick(position: Vector3, speed: float):
	if phase == 0: return
	var target = pickup if phase == 1 else destination
	var distance = Vector2(position.x-target.x,position.z-target.z).length()
	var angle = atan2(target.x-position.x,-(target.z-position.z))
	bearing = ["K","KD","D","GD","G","GB","B","KB"][posmod(roundi(angle/(PI/4.0)),8)]
	if distance<5.0 and speed<1.5:
		if phase == 1:
			phase = 2
			marker.position = destination
		else:
			balance += reward
			completed += 1
			phase = 0
			marker.visible = false
			var save = ConfigFile.new()
			save.set_value("career","balance",balance)
			save.set_value("career","completed",completed)
			save.save("user://career.cfg")
	update_status(distance)
func update_status(distance: float = 0.0):
	status.text = "Bakiye: %d TL | Görev: %d" % [balance,completed]
	if phase != 0:
		status.text += "\n%s: %s | %d m | %d TL" % [kind,"Alım noktasına git" if phase==1 else "Teslim noktasına git",roundi(distance),reward]
		status.text += " | Yön: " + bearing
