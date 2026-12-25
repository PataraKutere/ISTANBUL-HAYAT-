extends Node
var balance: int = 0
var bank_balance: int = 0
var bank_label: Label
var mission_buttons: Array[Button] = []
var completed: int = 0
var experience: int = 0
var career_counts: Dictionary = {}
var total_earned: int = 0
var fuel: float = 100.0
var owned_home = false
var owned_garage = false
var owned_vehicle = false
var active_vehicle: int = 0
var last_position: Vector3
var has_last_position = false
var phase: int = 0
var kind: String = ""
var pickup: Vector3
var destination: Vector3
var reward: int = 0
var points: Array[Vector3] = []
var status: Label
var marker: MeshInstance3D
var bearing: String = ""
var navigation_label: Label3D
var service_button: Button
var service_requested = false
var stations: Array[Vector3] = []
var city_ref: Node3D
var mission_prop: Node3D
var stretcher: Node3D
var service_prop_start: Vector3
var service_animating = false
var passenger_onboard = false
var route_stops: Array[Vector3] = []
var stop_index: int = 0
var stop_dwell: float = 0.0
var service_dwell: float = 0.0
var last_tick_ms: int = 0
func setup(roads, terrain, city):
	city_ref = city
	for road in roads:
		if road.tags.get("highway","") not in ["residential","secondary","tertiary"]: continue
		for i in range(road.points.size()-1):
			var a = Vector2(road.points[i][0],road.points[i][1])
			var b = Vector2(road.points[i+1][0],road.points[i+1][1])
			if a.distance_to(b)<12: continue
			var p = (a+b)*0.5
			if p.x < terrain.west*terrain.X+40 or p.x > terrain.east*terrain.X-40 or p.y < -terrain.north*terrain.Z+40 or p.y > -terrain.south*terrain.Z-40: continue
			points.append(Vector3(p.x,terrain.height(p.x,p.y)+0.3,p.y))
	for p in points:
		var separated = true
		for station in stations:
			if station.distance_to(p)<250.0: separated = false
		if separated and stations.size()<20:
			stations.append(p)
			var sign = Label3D.new()
			sign.text = "YAKIT"
			sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			city.add_child(sign)
			sign.position = p+Vector3.UP*3.0
	var save = ConfigFile.new()
	if save.load("user://career.cfg") == OK:
		balance = maxi(0,int(save.get_value("career","balance",0)))
		bank_balance = maxi(0,int(save.get_value("career","bank",0)))
		completed = maxi(0,int(save.get_value("career","completed",0)))
		experience = maxi(0,int(save.get_value("career","experience",completed*25)))
		career_counts = save.get_value("career","counts",{})
		total_earned = maxi(balance,int(save.get_value("career","total_earned",balance)))
		fuel = clampf(float(save.get_value("career","fuel",100.0)),0.0,100.0)
		owned_home = bool(save.get_value("career","home",false))
		owned_garage = bool(save.get_value("career","garage",false))
		owned_vehicle = bool(save.get_value("career","vehicle",false))
		active_vehicle = clampi(int(save.get_value("career","active_vehicle",0)),0,1) if owned_vehicle else 0
	var layer = CanvasLayer.new()
	add_child(layer)
	var shell = PanelContainer.new()
	shell.position = Vector2(220,40)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.035,0.06,0.09,0.9)
	style.set_corner_radius_all(12)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	shell.add_theme_stylebox_override("panel",style)
	layer.add_child(shell)
	var panel = VBoxContainer.new()
	panel.add_theme_constant_override("separation",8)
	var toggle = Button.new()
	toggle.text = "Meslekler / Market"
	layer.add_child(toggle)
	toggle.position = Vector2(220,0)
	shell.add_child(panel)
	status = Label.new()
	panel.add_child(status)
	var row = GridContainer.new()
	row.columns = 4
	row.visible = false
	panel.add_child(row)
	var shop = HBoxContainer.new()
	panel.add_child(shop)
	shop.visible = false
	row.visible = false
	toggle.pressed.connect(func():
		row.visible = not row.visible
		shop.visible = row.visible
	)
	for item in [["Ev",15000],["Garaj",5000],["Araç",10000]]:
		var purchase = Button.new()
		purchase.text = "%s (%d TL)" % item
		purchase.custom_minimum_size.y = 44
		var already_owned = {"Ev":owned_home,"Garaj":owned_garage,"Araç":owned_vehicle}.get(item[0],false)
		if already_owned:
			purchase.text = item[0]+" ✓"
			purchase.disabled = true
		shop.add_child(purchase)
		purchase.pressed.connect(func():
			if buy_property(item[0],item[1]):
				purchase.text = item[0]+" ✓"
				purchase.disabled = true
		)
	var refuel = Button.new()
	refuel.text = "Yakıt al (100 TL)"
	panel.add_child(refuel)
	refuel.pressed.connect(func():
		if balance >= 100 and fuel < 99.0 and near_station(city.player.global_position) and city.player.linear_velocity.length()<1.0:
			balance -= 100
			fuel = 100.0
			persist_economy()
			update_status()
	)
	for title in ["Kurye","Yük","Taksi","Polis","Ambulans","Minibüs","Otobüs"]:
		var button = Button.new()
		button.text = title
		button.custom_minimum_size = Vector2(90,44)
		row.add_child(button)
		button.pressed.connect(func():
			if city.inside_property: return
			start_job(title,city.walker.global_position if city.on_foot else city.player.global_position)
			if phase != 0: row.visible = false
		)
	service_button = Button.new()
	service_button.text = "İşlemi başlat"
	service_button.hide()
	panel.add_child(service_button)
	service_button.pressed.connect(func(): service_requested = true)
	var cancel = Button.new()
	cancel.text = "Görevi iptal et"
	panel.add_child(cancel)
	cancel.pressed.connect(cancel_job)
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
	navigation_label = Label3D.new()
	navigation_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	navigation_label.font_size = 48
	navigation_label.position = Vector3.UP*3.0
	marker.add_child(navigation_label)
	marker.visible = false
	update_status()
func start_job(title: String, origin: Vector3):
	if phase != 0 or points.size()<2: return
	if is_instance_valid(city_ref) and city_ref.on_foot and title != "Kurye":
		status.text = "Bu meslek için araca binmelisin."
		return
	var nearest = INF
	for p in points:
		var d = p.distance_to(origin)
		if d>35 and d<nearest:
			nearest = d
			pickup = p
	if nearest == INF: return
	var job_level = 1 + floori(float(career_counts.get(title,0))/5.0)
	var target_length = {"Kurye":180.0,"Yük":500.0,"Taksi":350.0,"Polis":280.0,"Ambulans":420.0,"Minibüs":450.0,"Otobüs":600.0}.get(title,350.0)*minf(1.8,1.0+float(job_level-1)*0.1)
	var best = INF
	for p in points:
		var d = absf(p.distance_to(pickup)-target_length)
		if d<best:
			best = d
			destination = p
	if destination.distance_to(pickup)<50: return
	kind = title
	reward = roundi(50+pickup.distance_to(destination)*float({"Kurye":0.4,"Yük":0.7,"Taksi":0.55,"Polis":0.65,"Ambulans":0.8,"Minibüs":0.65,"Otobüs":0.75}.get(title,0.5)))
	reward = roundi(reward*minf(1.5,1.0+float(job_level-1)*0.05))
	route_stops.clear()
	stop_index = 0
	stop_dwell = 0.0
	if kind in ["Minibüs","Otobüs"]:
		var count = 3 if kind == "Minibüs" else 5
		var previous = pickup
		for i in range(1,count):
			var ideal = pickup.lerp(destination,float(i)/count)
			var closest = INF
			var chosen = previous
			for p in points:
				if p.distance_to(previous)<40.0 or p.distance_to(destination)<40.0 or p.distance_to(pickup)<40.0 or route_stops.has(p): continue
				if p.distance_to(ideal)<closest:
					closest = p.distance_to(ideal)
					chosen = p
			if closest < INF:
				route_stops.append(chosen)
				previous = chosen
		route_stops.append(destination)
		reward += route_stops.size()*35
	service_dwell = 0.0
	service_requested = false
	phase = 1
	marker.position = pickup
	marker.visible = true
	spawn_mission_prop()
	update_status()
func tick(position: Vector3, speed: float):
	var now = Time.get_ticks_msec()
	var dt = clampf(float(now-last_tick_ms)/1000.0,0.0,0.2)
	last_tick_ms = now
	if has_last_position and speed > 2.0 and (not is_instance_valid(city_ref) or not city_ref.on_foot):
		var distance_traveled = position.distance_to(last_position)
		if distance_traveled < 10.0 and (not is_instance_valid(city_ref) or not city_ref.on_foot): fuel = maxf(0.0,fuel-distance_traveled*0.003)
	last_position = position
	has_last_position = true
	if phase == 0:
		update_status()
		return
	var target = pickup if phase == 1 else destination
	var distance = Vector2(position.x-target.x,position.z-target.z).length()
	var angle = atan2(target.x-position.x,-(target.z-position.z))
	bearing = ["K","KD","D","GD","G","GB","B","KB"][posmod(roundi(angle/(PI/4.0)),8)]
	if distance<5.0 and speed<1.5 and (not is_instance_valid(city_ref) or not city_ref.on_foot or kind == "Kurye"):
		if is_instance_valid(city_ref) and kind == "Kurye":
			if not city_ref.on_foot:
				if is_instance_valid(service_button):
					service_button.hide()
				service_requested = false
				update_status(distance)
				status.text += " | Araçtan in"
				return
			if is_instance_valid(service_button):
				service_button.show()
				service_button.text = mission_instruction()
			if not service_requested: return
			service_requested = false
			if is_instance_valid(service_button): service_button.hide()
		if is_instance_valid(city_ref) and kind in ["Yük","Polis","Ambulans"]:
			if is_instance_valid(service_button):
				service_button.show()
				service_button.text = mission_instruction()
				if not service_requested: return
			var required = 4.0 if kind == "Yük" else 3.0
			if is_instance_valid(mission_prop) and kind == "Yük":
				if not service_animating:
					service_prop_start = mission_prop.global_position
					service_animating = true
				var end_position: Vector3 = city_ref.player.to_global(Vector3(0,0.8,-1.2)) if phase == 1 else target+Vector3(2.5,0.4,0)
				var progress = clampf(service_dwell/required,0.0,1.0)
				mission_prop.global_position = service_prop_start.lerp(end_position,smoothstep(0.0,1.0,progress))+Vector3.UP*sin(progress*PI)*0.65
			if is_instance_valid(mission_prop) and kind in ["Ambulans","Polis"] and phase == 1:
				for ap in mission_prop.find_children("*","AnimationPlayer",true,false):
					if not ap.assigned_animation.is_empty():
						ap.seek(fmod(service_dwell, maxf(0.1,ap.current_animation_length)),true)
			if kind == "Ambulans" and phase == 1 and is_instance_valid(stretcher):
				var target_local: Vector3 = mission_prop.to_local(city_ref.player.to_global(Vector3(0,0,-2.0)))
				stretcher.position = Vector3.ZERO.lerp(target_local,clampf(service_dwell/required,0.0,1.0))
			service_dwell += dt
			if service_dwell < required:
				update_status(distance)
				status.text += " | İşlem: %d%%" % roundi(service_dwell/required*100.0)
				return
			service_animating = false
			service_dwell = 0.0
			service_requested = false
			if is_instance_valid(service_button): service_button.hide()
		if not route_stops.is_empty():
			stop_dwell += dt
			if stop_dwell < 2.0:
				update_status(distance)
				return
		stop_dwell = 0.0
		if phase == 1:
			phase = 2
			passenger_onboard = kind in ["Taksi","Ambulans","Minibüs","Otobüs"]
			if is_instance_valid(mission_prop):
				if is_instance_valid(city_ref) and kind in ["Kurye","Yük"]:
					var carrier = city_ref.walker if city_ref.on_foot else city_ref.player
					mission_prop.reparent(carrier,false)
					mission_prop.position = Vector3(0,0.8,-1.2)
				else:
					mission_prop.visible = false
			if not route_stops.is_empty(): destination = route_stops[0]
			marker.position = destination
		else:
			if not route_stops.is_empty() and stop_index+1 < route_stops.size():
				stop_index += 1
				destination = route_stops[stop_index]
				marker.position = destination
				update_status(position.distance_to(destination))
				return
			balance += reward
			completed += 1
			experience += 25 + mini(75,roundi(reward/20.0))
			career_counts[kind] = int(career_counts.get(kind,0))+1
			total_earned += reward
			phase = 0
			passenger_onboard = false
			marker.visible = false
			if is_instance_valid(mission_prop): mission_prop.queue_free()
			var save = ConfigFile.new()
			save.load("user://career.cfg")
			save.set_value("career","balance",balance)
			save.set_value("career","completed",completed)
			save.set_value("career","experience",experience)
			save.set_value("career","counts",career_counts)
			save.set_value("career","total_earned",total_earned)
			save.set_value("career","fuel",fuel)
			save.save("user://career.cfg")
	else:
		if is_instance_valid(stretcher): stretcher.position = Vector3.ZERO
		if service_animating and is_instance_valid(mission_prop):
			if phase == 2: mission_prop.position = Vector3(0,0.8,-1.2)
			else: mission_prop.global_position = service_prop_start
		service_animating = false
		stop_dwell = 0.0
		service_dwell = 0.0
		service_requested = false
		if is_instance_valid(service_button): service_button.hide()
	update_status(distance)
func update_status(distance: float = 0.0):
	if is_instance_valid(navigation_label) and phase != 0:
		navigation_label.text = "%s\n%d m" % [mission_instruction(),roundi(distance)]
	if is_instance_valid(bank_label): bank_label.text = "Banka: %d TL" % bank_balance
	for button in mission_buttons:
		button.disabled = phase != 0
		button.text = button.text.split(" | ")[0]+" | Sv.%d" % (1+floori(float(career_counts.get(button.text.split(" | ")[0],0))/5.0))
	status.text = "Bakiye: %d TL | Görev: %d | Seviye: %d | XP: %d/100" % [balance,completed,1+floori(experience/100.0),experience%100]
	status.text += " | Yakıt: %d%%" % roundi(fuel)
	if passenger_onboard: status.text += " | Yolcu araçta"
	if phase != 0:
		status.text += "\n%s: %s | %d m | %d TL" % [kind,mission_instruction(),roundi(distance),reward]
		status.text += " | Yön: " + bearing
		if not route_stops.is_empty():
			status.text += " | Durak %d/%d" % [0 if phase == 1 else stop_index+1,route_stops.size()]
			if stop_dwell > 0.0: status.text += " | Yolcu işlemi..."

func mission_instruction() -> String:
	var stages = {"Kurye":["Paketi al","Paketi teslim et"],"Yük":["Yükleme noktasına git","Yükü boşalt"],"Taksi":["Yolcuyu al","Yolcuyu bırak"],"Polis":["İhbar noktasına git","Kontrol noktasına dön"],"Ambulans":["Hasta alım noktasına git","Hastaneye ulaş"],"Minibüs":["İlk durağa git","Sonraki durağa git"],"Otobüs":["İlk durağa git","Sonraki durağa git"]}
	return stages.get(kind,["Alım noktasına git","Teslim noktasına git"])[0 if phase==1 else 1]

func persist_economy():
	var save = ConfigFile.new()
	save.load("user://career.cfg")
	save.set_value("career","balance",balance)
	save.set_value("career","bank",bank_balance)
	save.set_value("career","fuel",fuel)
	save.set_value("career","home",owned_home)
	save.set_value("career","garage",owned_garage)
	save.set_value("career","vehicle",owned_vehicle)
	save.set_value("career","active_vehicle",active_vehicle)
	save.save("user://career.cfg")

func buy_property(kind: String, price: int) -> bool:
	if price <= 0 or balance < price: return false
	match kind:
		"Ev":
			if owned_home: return false
			owned_home = true
		"Garaj":
			if owned_garage: return false
			owned_garage = true
		"Araç":
			if owned_vehicle: return false
			owned_vehicle = true
		_: return false
	balance -= price
	persist_economy()
	update_status()
	return true

func near_station(position: Vector3) -> bool:
	for p in stations:
		if p.distance_to(position)<12.0: return true
	return false

func spawn_mission_prop():
	if not is_instance_valid(city_ref): return
	if is_instance_valid(mission_prop): mission_prop.queue_free()
	if kind in ["Taksi","Ambulans","Minibüs","Otobüs","Polis"] and ResourceLoader.exists("res://assets/people/pedestrian.glb"):
		mission_prop = load("res://assets/people/pedestrian.glb").instantiate()
	else:
		var box = MeshInstance3D.new()
		var mesh = BoxMesh.new()
		mesh.size = Vector3(0.5,0.4,0.5) if kind=="Kurye" else Vector3(0.9,0.7,0.8)
		box.mesh = mesh
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.58,0.36,0.17)
		box.material_override = mat
		mission_prop = box
	city_ref.add_child(mission_prop)
	mission_prop.position = pickup+Vector3(2.5,0.4,0)
	if kind == "Ambulans":
		stretcher = Node3D.new()
		mission_prop.add_child(stretcher)
		var bed = MeshInstance3D.new()
		var bed_mesh = BoxMesh.new()
		bed_mesh.size = Vector3(0.65,0.12,1.9)
		bed.mesh = bed_mesh
		bed.position = Vector3(0.85,0.55,0)
		var fabric = StandardMaterial3D.new()
		fabric.albedo_color = Color(0.95,0.45,0.08)
		bed.material_override = fabric
		stretcher.add_child(bed)
		for x in [0.62,1.08]:
			for z in [-0.65,0.65]:
				var wheel = MeshInstance3D.new()
				var tire = CylinderMesh.new()
				tire.top_radius = 0.12
				tire.bottom_radius = 0.12
				tire.height = 0.08
				wheel.mesh = tire
				wheel.rotation.z = PI/2
				wheel.position = Vector3(x,0.12,z)
				stretcher.add_child(wheel)
	if kind in ["Ambulans","Polis"]:
		for ap in mission_prop.find_children("*","AnimationPlayer",true,false):
			for clip in ap.get_animation_list():
				if clip != "RESET":
					ap.play(clip)
					ap.pause()
					break

func cancel_job():
	service_animating = false
	service_requested = false
	if is_instance_valid(service_button): service_button.hide()
	if phase == 0: return
	phase = 0
	passenger_onboard = false
	marker.visible = false
	if is_instance_valid(mission_prop): mission_prop.queue_free()
	persist_economy()
	update_status()

func transfer_bank(amount: int):
	if amount > 0 and balance < amount: return
	if amount < 0 and bank_balance < -amount: return
	balance -= amount
	bank_balance += amount
	persist_economy()
	update_status()
