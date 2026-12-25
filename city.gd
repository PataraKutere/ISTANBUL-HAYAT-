extends Node3D
var terrain = preload("res://terrain.gd").new()
var building_chunks = {}
var road_chunks = {}
var active_road_chunks = {}
var active_chunks = {}
var player: Node3D
var property_room: Node3D
var property_return: Vector3
var inside_property = false
var garage_mode = false
var garage_car_return: Transform3D
var garage_car_inside = false
var gallery_mode = false
var parking_clock: float = 0.0
var follow_camera: Camera3D
var camera_zoom: float = 1.0
var camera_button: Button
var spawn_position: Vector3
var spawn_ready = false
var career: Node
var daylight: DirectionalLight3D
var city_clock: float = 9.0
var city_environment: Environment
var weather_clock = 0.0
var rain_amount = 0.0
var weather_target = 0.0
var weather_label: Label
var property_controls: Array[Button] = []
var property_menu_open = false
var hud_edit = false
var hud_drag: Button
var hud_drag_offset = Vector2.ZERO
var editable_buttons: Array[Button] = []
var minimap_camera: Camera3D
var minimap_target: Label
var minimap_view: SubViewport
var route_mesh: MeshInstance3D
var route_clock = 0.0
var road_graph = AStar3D.new()
var road_nodes: Dictionary = {}
var cached_route: PackedVector3Array = []
var route_origin_id = -1
var route_target_id = -1
var ambience: AudioStreamPlayer
var walker: CharacterBody3D
var on_foot = false
var exit_button: Button
var last_chunk = Vector2i(99999,99999)
var shared_plaster: NoiseTexture2D
var shared_asphalt: NoiseTexture2D
var pedestrian_actors: Array[Node3D] = []
var pedestrian_routes: Array = []
var pedestrian_clock = 0.0
var pedestrian_update_accumulator = 0.0
var lighting_update_clock = 0.0
var pending_chunks: Array[Vector2i] = []
func _process(_delta):
	if spawn_ready and is_instance_valid(career) and is_instance_valid(player):
		parking_clock += _delta
		if parking_clock >= 15.0:
			parking_clock = 0.0
			if player.linear_velocity.length() < 1.0 and not inside_property:
				var save = ConfigFile.new()
				save.load("user://career.cfg")
				save.set_value("parking","position",player.global_position)
				save.set_value("parking","heading",player.rotation.y)
				save.save("user://career.cfg")
	update_pedestrians(_delta)
	if is_instance_valid(minimap_camera) and is_instance_valid(player):
		var focus = walker if on_foot and is_instance_valid(walker) else player
		minimap_camera.global_position = focus.global_position+Vector3.UP*220.0
		if is_instance_valid(minimap_target) and is_instance_valid(career):
			minimap_target.text = "K ↑ | Serbest sürüş" if career.phase == 0 else "K ↑ | %s %d m" % [career.bearing,roundi(focus.global_position.distance_to(career.pickup if career.phase == 1 else career.destination))]
	route_clock += _delta
	if route_clock >= 0.5:
		route_clock = 0.0
		refresh_route_indicator()
	weather_clock += _delta
	if weather_clock > 180.0:
		weather_clock = 0.0
		weather_target = 0.65 if weather_target < 0.1 else 0.0
	rain_amount = move_toward(rain_amount,weather_target,_delta*0.025)
	if is_instance_valid(ambience):
		ambience.volume_db = -45.0 if inside_property else lerpf(-30.0,-20.0,rain_amount)
	if is_instance_valid(city_environment):
		city_environment.fog_enabled = rain_amount > 0.05
		city_environment.fog_density = rain_amount*0.012
	if is_instance_valid(weather_label):
		weather_label.text = "%02d:%02d | %s" % [int(city_clock),int(fmod(city_clock,1.0)*60.0),"Sisli" if rain_amount>0.1 else "Açık"]
	city_clock = fposmod(city_clock+_delta/60.0,24.0)
	lighting_update_clock += _delta
	if is_instance_valid(daylight) and lighting_update_clock >= 0.25:
		lighting_update_clock = 0.0
		var sun_height = sin((city_clock-6.0)*PI/12.0)
		daylight.rotation_degrees.x = -sun_height*75.0
		daylight.light_energy = maxf(0.0,sun_height)*1.15*(1.0-rain_amount*0.6)
		daylight.shadow_enabled = sun_height>0.12
		if is_instance_valid(city_environment):
			city_environment.ambient_light_energy = lerpf(0.20,0.58,clampf(sun_height,0.0,1.0))
		if is_instance_valid(player):
			for lamp in get_tree().get_nodes_in_group("street_lights"):
				lamp.visible = sun_height<0.15 and lamp.global_position.distance_to(player.global_position)<45.0
	if is_instance_valid(career) and is_instance_valid(player):
		if not inside_property:
			career.tick(walker.global_position if on_foot else player.global_position,walker.velocity.length() if on_foot else player.linear_velocity.length())
		player.fuel_available = career.fuel > 0.0
	if is_instance_valid(follow_camera) and is_instance_valid(player):
		var subject = walker if on_foot else player
		var forward = subject.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var target = subject.global_position - forward*(4.0 if on_foot else 6.5)*camera_zoom + Vector3.UP*(2.5 if on_foot else 3.2)*camera_zoom
		var look = subject.global_position+Vector3.UP*1.2
		var query = PhysicsRayQueryParameters3D.create(look,target)
		var excluded: Array[RID] = [player.get_rid()]
		if is_instance_valid(walker): excluded.append(walker.get_rid())
		query.exclude = excluded
		var obstruction = get_world_3d().direct_space_state.intersect_ray(query)
		if not obstruction.is_empty():
			target = obstruction.position+(look-obstruction.position).normalized()*0.35
		follow_camera.global_position = follow_camera.global_position.lerp(target,1.0-exp(-5.0*_delta))
		follow_camera.look_at(subject.global_position+Vector3.UP*1.2,Vector3.UP)
		follow_camera.rotation.z = 0.0
	if is_instance_valid(player) and spawn_ready:
		refresh_chunks()
		if not inside_property and player.position.y < terrain.height(player.position.x,player.position.z)-3.0:
			player.freeze = true
			player.position = spawn_position
			player.linear_velocity = Vector3.ZERO
			player.angular_velocity = Vector3.ZERO
			player.freeze = false
func refresh_chunks():
	var focus = walker if on_foot and is_instance_valid(walker) else player
	var key = Vector2i(floori(focus.position.x/128.0),floori(focus.position.z/128.0))
	if inside_property: return
	if key == last_chunk:
		if not pending_chunks.is_empty():
			load_city_chunk(pending_chunks.pop_front())
		return
	pending_chunks.clear()
	last_chunk = key
	terrain.stream_around(focus.position.x,focus.position.z)
	for old in active_road_chunks.keys():
		if absi(old.x-key.x)>3 or absi(old.y-key.y)>3:
			active_road_chunks[old].queue_free()
			active_road_chunks.erase(old)
	for old in active_chunks.keys():
		if absi(old.x-key.x)>3 or absi(old.y-key.y)>3:
			active_chunks[old].queue_free()
			active_chunks.erase(old)
	for x in range(key.x-2,key.x+3):
		for z in range(key.y-2,key.y+3):
			var k = Vector2i(x,z)
			if not spawn_ready or (absi(x-key.x)<=1 and absi(z-key.y)<=1):
				load_city_chunk(k)
			elif (road_chunks.has(k) and not active_road_chunks.has(k)) or (building_chunks.has(k) and not active_chunks.has(k)):
				pending_chunks.append(k)
func load_city_chunk(k: Vector2i):
	if road_chunks.has(k) and not active_road_chunks.has(k):
		active_road_chunks[k] = build_road_chunk(road_chunks[k])
	if building_chunks.has(k) and not active_chunks.has(k):
		active_chunks[k] = build_chunk(building_chunks[k])
func _ready():
	add_child(terrain)
	if not terrain.load_grid():
		push_error("Missing SRTM terrain")
		return
	var file = FileAccess.open("res://data/kayisdagi.json", FileAccess.READ)
	if file == null:
		push_error("Missing real OSM data")
		return
	var data = JSON.parse_string(file.get_as_text())
	build_navigation_graph(data.roads)
	for road in data.roads:
		for i in range(road.points.size()-1):
			var a = Vector2(road.points[i][0],road.points[i][1])
			var b = Vector2(road.points[i+1][0],road.points[i+1][1])
			if a.distance_to(b)<0.01: continue
			var count = maxi(1,ceili(a.distance_to(b)/4.0))
			for j in range(count):
				var p = a.lerp(b,float(j)/count)
				var q = a.lerp(b,float(j+1)/count)
				var mid = (p+q)*0.5
				var k = Vector2i(floori(mid.x/128.0),floori(mid.y/128.0))
				if not road_chunks.has(k): road_chunks[k] = []
				road_chunks[k].append({"points":[[p.x,p.y],[q.x,q.y]],"tags":road.tags,"junction_start":j==0,"junction_end":j==count-1})
	for building in data.buildings:
		var p = building.points[0]
		var key = Vector2i(floori(p[0]/128.0),floori(p[1]/128.0))
		if not building_chunks.has(key): building_chunks[key] = []
		building_chunks[key].append(building)
	var world = WorldEnvironment.new()
	var env = Environment.new()
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20,0.48,0.82)
	sky_mat.sky_horizon_color = Color(0.73,0.83,0.93)
	sky_mat.ground_horizon_color = Color(0.65,0.72,0.78)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75,0.81,0.9)
	env.ambient_light_energy = 0.58
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_light_color = Color(0.68,0.76,0.84)
	world.environment = env
	city_environment = env
	add_child(world)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-30,0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.light_energy = 1.15
	add_child(sun)
	daylight = sun
	var camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0,180,200)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var car = preload("res://car.gd").new()
	var best = INF
	for road in data.roads:
		if road.tags.get("highway","") not in ["residential","tertiary","secondary"]: continue
		for i in range(road.points.size()-1):
			var a = Vector2(road.points[i][0],road.points[i][1])
			var b = Vector2(road.points[i+1][0],road.points[i+1][1])
			var p = (a+b)*0.5
			if absf(p.x)>750.0 or absf(p.y)>680.0: continue
			var k = Vector2i(floori(p.x/128.0),floori(p.y/128.0))
			if not building_chunks.has(k): continue
			if p.length_squared() >= best: continue
			best = p.length_squared()
			car.position = Vector3(p.x,terrain.height(p.x,p.y)+1.0,p.y)
			car.rotation.y = atan2(b.x-a.x,b.y-a.y)
	if best == INF:
		push_error("No safe interior road spawn")
		return
	car.freeze = true
	add_child(car)
	player = car
	spawn_position = car.position + Vector3.UP * 0.8
	car.position = spawn_position
	var parking = ConfigFile.new()
	if parking.load("user://career.cfg") == OK:
		var saved: Vector3 = parking.get_value("parking","position",spawn_position)
		var key = Vector2i(floori(saved.x/128.0),floori(saved.z/128.0))
		if saved.is_finite() and road_chunks.has(key) and absf(saved.y-terrain.height(saved.x,saved.z))<4.0:
			car.position = Vector3(saved.x,terrain.height(saved.x,saved.z)+1.2,saved.z)
			car.rotation.y = float(parking.get_value("parking","heading",car.rotation.y))
	refresh_chunks()
	await get_tree().physics_frame
	await get_tree().physics_frame
	car.freeze = false
	spawn_ready = true
	follow_camera = camera
	camera.global_position = car.global_position-car.global_transform.basis.z*8.0+Vector3.UP*4.0
	camera.look_at(car.global_position+Vector3.UP*1.2)
	
	var traffic = preload("res://traffic.gd").new()
	add_child(traffic)
	traffic.setup(data.roads,terrain)
	traffic.focus = player
	setup_pedestrians(data.roads)
	career = preload("res://career.gd").new()
	add_child(career)
	career.setup(data.roads,terrain,self)
	var layer = CanvasLayer.new()
	add_child(layer)
	var hud_theme = Theme.new()
	hud_theme.default_font_size = 18
	var hud_style = StyleBoxFlat.new()
	hud_style.bg_color = Color(0.055,0.085,0.12,0.88)
	hud_style.set_corner_radius_all(8)
	hud_style.set_content_margin_all(8)
	hud_theme.set_stylebox("normal","Button",hud_style)
	var hud_pressed = hud_style.duplicate()
	hud_pressed.bg_color = Color(0.12,0.35,0.48,0.95)
	hud_theme.set_stylebox("pressed","Button",hud_pressed)
	ambience = AudioStreamPlayer.new()
	var ambient_wave = AudioStreamWAV.new()
	ambient_wave.format = AudioStreamWAV.FORMAT_16_BITS
	ambient_wave.mix_rate = 22050
	var noise = PackedByteArray()
	noise.resize(88200)
	var rng = RandomNumberGenerator.new()
	rng.seed = 34034
	var filtered = 0.0
	for i in range(44100):
		filtered = lerpf(filtered,rng.randf_range(-1.0,1.0),0.035)
		noise.encode_s16(i*2,int(filtered*6000.0*sin(PI*float(i)/44100.0)))
	ambient_wave.data = noise
	ambient_wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ambient_wave.loop_end = 44100
	ambience.stream = ambient_wave
	ambience.volume_db = -30.0
	add_child(ambience)
	ambience.play()
	weather_label = Label.new()
	weather_label.position = Vector2(220,240)
	layer.add_child(weather_label)
	exit_button = Button.new()
	exit_button.text = "Araçtan in"
	exit_button.position = Vector2(24,156)
	layer.add_child(exit_button)
	exit_button.pressed.connect(toggle_vehicle)
	var home_button = Button.new()
	home_button.text = "Ev / Çıkış"
	home_button.position = Vector2(24,244)
	layer.add_child(home_button)
	home_button.pressed.connect(toggle_home)
	var garage_button = Button.new()
	garage_button.text = "Garaj / Çıkış"
	garage_button.position = Vector2(24,288)
	layer.add_child(garage_button)
	garage_button.pressed.connect(toggle_garage)
	var gallery_button = Button.new()
	gallery_button.text = "Araç galerisi"
	gallery_button.position = Vector2(24,420)
	layer.add_child(gallery_button)
	gallery_button.pressed.connect(toggle_gallery)
	var buy_button = Button.new()
	buy_button.text = "SUV satın al"
	buy_button.position = Vector2(220,200)
	layer.add_child(buy_button)
	buy_button.pressed.connect(buy_gallery_vehicle)
	var park_button = Button.new()
	park_button.text = "Garaja park et"
	park_button.position = Vector2(24,376)
	layer.add_child(park_button)
	park_button.pressed.connect(park_owned_vehicle)
	var switch_button = Button.new()
	switch_button.text = "Araç değiştir"
	switch_button.position = Vector2(24,332)
	layer.add_child(switch_button)
	switch_button.pressed.connect(switch_owned_vehicle)
	property_controls.assign([home_button,garage_button,gallery_button,buy_button,park_button,switch_button])
	for control in property_controls: control.hide()
	var property_menu = Button.new()
	property_menu.text = "Mülkiyet"
	property_menu.position = Vector2(24,244)
	layer.add_child(property_menu)
	home_button.position.y = 288
	garage_button.position.y = 332
	switch_button.position.y = 376
	park_button.position.y = 420
	gallery_button.position.y = 464
	property_menu.pressed.connect(func():
		property_menu_open = not property_menu_open
		for control in property_controls: control.visible = property_menu_open
	)
	apply_vehicle_selection()
	for control in layer.get_children():
		if control is Button:
			control.theme = hud_theme
	camera_button = Button.new()
	camera_button.theme = hud_theme
	camera_button.text = "Kamera: Normal"
	camera_button.position = Vector2(24,200)
	layer.add_child(camera_button)
	camera_button.pressed.connect(func():
		camera_zoom = 1.5 if camera_zoom == 1.0 else (0.65 if camera_zoom == 1.5 else 1.0)
		camera_button.text = "Kamera: "+("Uzak" if camera_zoom == 1.5 else ("Yakın" if camera_zoom == 0.65 else "Normal"))
	)
	route_mesh = MeshInstance3D.new()
	var route_material = StandardMaterial3D.new()
	route_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	route_material.albedo_color = Color(0.1,0.85,1.0)
	route_mesh.material_override = route_material
	add_child(route_mesh)
	for control in layer.get_children():
		if control is Button:
			editable_buttons.append(control)
			control.name = "HUD_"+str(editable_buttons.size())
			var settings = ConfigFile.new()
			settings.load("user://settings.cfg")
			control.position = settings.get_value("layout",str(control.name),control.position)
			control.gui_input.connect(func(event): edit_hud_input(control,event))
	var edit_button = Button.new()
	edit_button.text = "Tuş düzeni"
	edit_button.position = Vector2(24,68)
	edit_button.theme = hud_theme
	layer.add_child(edit_button)
	edit_button.pressed.connect(func():
		hud_edit = not hud_edit
		edit_button.text = "Düzeni kaydet" if hud_edit else "Tuş düzeni"
		for control in editable_buttons: control.mouse_filter = Control.MOUSE_FILTER_STOP
		if not hud_edit:
			var settings = ConfigFile.new()
			settings.load("user://settings.cfg")
			for control in editable_buttons: settings.set_value("layout",str(control.name),control.position)
			settings.save("user://settings.cfg")
	)
	var map_panel = VBoxContainer.new()
	map_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_panel.offset_left = -210
	map_panel.offset_right = -12
	map_panel.offset_top = 12
	layer.add_child(map_panel)
	var map_container = SubViewportContainer.new()
	map_container.custom_minimum_size = Vector2(192,144)
	map_container.stretch = true
	map_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_panel.add_child(map_container)
	minimap_view = SubViewport.new()
	minimap_view.size = Vector2i(192,144)
	minimap_view.world_3d = get_world_3d()
	minimap_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	map_container.add_child(minimap_view)
	minimap_camera = Camera3D.new()
	minimap_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	minimap_camera.size = 180.0
	minimap_view.add_child(minimap_camera)
	minimap_camera.rotation_degrees = Vector3(-90,0,0)
	minimap_camera.current = true
	minimap_target = Label.new()
	map_panel.add_child(minimap_target)
	var map_toggle = Button.new()
	map_toggle.text = "Harita aç / kapa"
	map_toggle.theme = hud_theme
	map_panel.add_child(map_toggle)
	var map_settings = ConfigFile.new()
	map_settings.load("user://settings.cfg")
	map_container.visible = bool(map_settings.get_value("hud","minimap",true))
	map_toggle.pressed.connect(func():
		map_container.visible = not map_container.visible
		var saved = ConfigFile.new()
		saved.load("user://settings.cfg")
		saved.set_value("hud","minimap",map_container.visible)
		saved.save("user://settings.cfg")
	)
	var start_layer = CanvasLayer.new()
	start_layer.name = "MainMenu"
	start_layer.layer = 20
	start_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(start_layer)
	var backdrop = ColorRect.new()
	backdrop.color = Color(0.025,0.05,0.08,0.97)
	start_layer.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center = CenterContainer.new()
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var menu = VBoxContainer.new()
	menu.add_theme_constant_override("separation",16)
	center.add_child(menu)
	var heading = Label.new()
	heading.text = "İSTANBUL HAYAT"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",36)
	menu.add_child(heading)
	var subtitle = Label.new()
	subtitle.text = "Kayışdağı • Açık dünya yaşam simülasyonu"
	menu.add_child(subtitle)
	var play = Button.new()
	play.name = "ContinueButton"
	play.text = "Şehre gir / Devam et"
	play.theme = hud_theme
	play.custom_minimum_size = Vector2(300,58)
	menu.add_child(play)
	play.pressed.connect(func():
		start_layer.hide()
		get_tree().paused = false
	)
	var quality = Button.new()
	var preferences = ConfigFile.new()
	preferences.load("user://settings.cfg")
	var performance = bool(preferences.get_value("graphics","performance",false))
	daylight.directional_shadow_max_distance = 40.0 if performance else 110.0
	quality.text = "Grafik: Performans" if performance else "Grafik: Kalite"
	quality.theme = hud_theme
	menu.add_child(quality)
	var hud_scale = Button.new()
	hud_scale.theme = hud_theme
	var large_controls = bool(preferences.get_value("hud","large_controls",false))
	hud_theme.default_font_size = 22 if large_controls else 18
	hud_scale.text = "Kontroller: Büyük" if large_controls else "Kontroller: Normal"
	menu.add_child(hud_scale)
	var joystick_side = Button.new()
	joystick_side.theme = hud_theme
	joystick_side.text = "Joystick: Sağ" if bool(preferences.get_value("hud","joystick_right",false)) else "Joystick: Sol"
	menu.add_child(joystick_side)
	joystick_side.pressed.connect(func():
		var settings = ConfigFile.new()
		settings.load("user://settings.cfg")
		var right = not bool(settings.get_value("hud","joystick_right",false))
		settings.set_value("hud","joystick_right",right)
		settings.save("user://settings.cfg")
		joystick_side.text = ("Joystick: Sağ" if right else "Joystick: Sol") + " (sonraki açılış)"
	)
	hud_scale.pressed.connect(func():
		var large = hud_theme.default_font_size == 18
		hud_theme.default_font_size = 22 if large else 18
		hud_scale.text = "Kontroller: Büyük" if large else "Kontroller: Normal"
		var settings = ConfigFile.new()
		settings.load("user://settings.cfg")
		settings.set_value("hud","large_controls",large)
		settings.save("user://settings.cfg")
	)
	quality.pressed.connect(func():
		daylight.directional_shadow_max_distance = 40.0 if daylight.directional_shadow_max_distance > 40.0 else 110.0
		quality.text = "Grafik: Performans" if daylight.directional_shadow_max_distance == 40.0 else "Grafik: Kalite"
		preferences.load("user://settings.cfg")
		preferences.set_value("graphics","performance",daylight.directional_shadow_max_distance == 40.0)
		preferences.save("user://settings.cfg")
	)
	if DisplayServer.get_name() == "headless":
		start_layer.hide()
	else:
		get_tree().paused = true
	var menu_button = Button.new()
	menu_button.text = "Duraklat"
	menu_button.theme = hud_theme
	menu_button.position = Vector2(24,112)
	menu_button.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(menu_button)
	menu_button.pressed.connect(func():
		get_tree().paused = not get_tree().paused
		menu_button.text = "Devam et" if get_tree().paused else "Duraklat"
	)
	var label = Label.new()
	label.text = "Kayışdağı | © OpenStreetMap contributors (ODbL)"
	add_child(label)

func _unhandled_input(event):
	var camera = get_tree().get_first_node_in_group("map_camera") as Camera3D
	if camera == null:
		return
	if event is InputEventScreenDrag:
		var scale_factor = maxf(camera.position.y,20.0)/450.0
		camera.position += Vector3(-event.relative.x,0,-event.relative.y)*scale_factor
	elif event is InputEventMagnifyGesture:
		camera.position.y = clampf(camera.position.y/event.factor,25.0,800.0)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.position.y = maxf(25.0,camera.position.y*0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.position.y = minf(800.0,camera.position.y*1.1)

func build_chunk(records):
	var walls = ImmediateMesh.new()
	var windows = SurfaceTool.new()
	windows.begin(Mesh.PRIMITIVE_TRIANGLES)
	var window_count = 0
	var trim = SurfaceTool.new()
	trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim_count = 0
	var doors = SurfaceTool.new()
	doors.begin(Mesh.PRIMITIVE_TRIANGLES)
	var door_count = 0
	var roofs = SurfaceTool.new()
	roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof_count = 0
	var wallmat = StandardMaterial3D.new()
	wallmat.vertex_color_use_as_albedo = true
	wallmat.albedo_color = Color(0.85,0.82,0.77)
	if shared_plaster == null:
		var noise = FastNoiseLite.new()
		noise.frequency = 0.16
		var plaster = NoiseTexture2D.new()
		plaster.width = 128
		plaster.height = 128
		plaster.seamless = true
		plaster.noise = noise
		var ramp = Gradient.new()
		ramp.set_color(0,Color(0.72,0.70,0.67))
		ramp.set_color(1,Color(1.0,0.98,0.94))
		plaster.color_ramp = ramp
		shared_plaster = plaster
	wallmat.albedo_texture = shared_plaster
	wallmat.normal_enabled = true
	if not shared_plaster.has_meta("normal_map"):
		var bump = NoiseTexture2D.new()
		bump.width = 128
		bump.height = 128
		bump.seamless = true
		bump.as_normal_map = true
		bump.bump_strength = 2.0
		bump.noise = shared_plaster.noise
		shared_plaster.set_meta("normal_map",bump)
	wallmat.normal_texture = shared_plaster.get_meta("normal_map")
	wallmat.normal_scale = 0.10
	wallmat.uv1_triplanar = true
	wallmat.uv1_scale = Vector3.ONE*0.5
	wallmat.roughness = 0.9
	wallmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	walls.surface_begin(Mesh.PRIMITIVE_TRIANGLES,wallmat)
	for building in records:
		var p = building.points
		var tint = Color.from_hsv(0.07+float(posmod(int(p[0][0]),7))*0.025,0.12,0.78+float(posmod(int(p[0][1]),5))*0.045)
		var h = clampf(float(building.tags.get("building:levels","3"))*3.0,3.0,60.0)
		for i in range(p.size()-1):
			var a = Vector3(p[i][0],0,p[i][1])
			var b = Vector3(p[i+1][0],0,p[i+1][1])
			var u = Vector3.UP*h
			for v in [a,b,b+u,a,b+u,a+u]:
				walls.surface_set_color(tint)
				walls.surface_set_normal((b-a).cross(Vector3.UP).normalized())
				walls.surface_add_vertex(v + Vector3.UP * terrain.height(v.x,v.z))
			var length = a.distance_to(b)
			if length < 2.0: continue
			var tangent = (b-a).normalized()
			var normal = tangent.cross(Vector3.UP)
			if i == 0 and length >= 2.5:
				var center = (a+b)*0.5+normal*0.055
				var l = center-tangent*0.65
				var q = center+tangent*0.65
				for v in [l,q,q+Vector3.UP*2.3,l,q+Vector3.UP*2.3,l+Vector3.UP*2.3]:
					doors.set_normal(normal)
					doors.add_vertex(v+Vector3.UP*terrain.height(v.x,v.z))
					door_count += 1
			for floor_index in range(mini(12,int(h/3.0))):
				for column in range(mini(20,int(length/2.5))):
					var center = a+tangent*(column+0.5)*2.5+Vector3.UP*(floor_index*3.0+1.65)+normal*0.035
					var left = center-tangent*0.55-Vector3.UP*0.65
					var right = center+tangent*0.55-Vector3.UP*0.65
					for v in [left,right,right+Vector3.UP*1.3,left,right+Vector3.UP*1.3,left+Vector3.UP*1.3]:
						windows.set_normal(normal)
						windows.add_vertex(v+Vector3.UP*terrain.height(v.x,v.z))
						window_count += 1
					var frame_center = center+normal*0.025
					for bar in [Vector4(-0.58,0,0.08,1.42),Vector4(0.58,0,0.08,1.42),Vector4(0,-0.69,1.24,0.08),Vector4(0,0.69,1.24,0.08),Vector4(0,0,0.045,1.30)]:
						var c = frame_center+tangent*bar.x+Vector3.UP*bar.y
						var x = tangent*bar.z*0.5
						var y = Vector3.UP*bar.w*0.5
						for v in [c-x-y,c+x-y,c+x+y,c-x-y,c+x+y,c-x+y]:
							trim.set_normal(normal)
							trim.add_vertex(v+Vector3.UP*terrain.height(v.x,v.z))
							trim_count += 1
					if floor_index > 0 and column%3 == 0:
						var c = center-Vector3.UP*0.78
						var x = tangent*0.85
						var y = normal*0.85
						for v in [c-x,c+x,c+x+y,c-x,c+x+y,c-x+y]:
							trim.set_normal(Vector3.UP)
							trim.add_vertex(v+Vector3.UP*terrain.height(v.x,v.z))
							trim_count += 1
						var front = c+y
						for post in range(7):
							var base = front+tangent*(-0.85+float(post)*1.7/6.0)
							var edge = tangent*0.025
							for v in [base-edge,base+edge,base+edge+Vector3.UP*0.95,base-edge,base+edge+Vector3.UP*0.95,base-edge+Vector3.UP*0.95]:
								trim.set_normal(normal)
								trim.add_vertex(v+Vector3.UP*terrain.height(v.x,v.z))
								trim_count += 1
						var rail = front+Vector3.UP*0.95
						for v in [rail-x,rail+x,rail+x+Vector3.UP*0.07,rail-x,rail+x+Vector3.UP*0.07,rail-x+Vector3.UP*0.07]:
							trim.set_normal(normal)
							trim.add_vertex(v+Vector3.UP*terrain.height(v.x,v.z))
							trim_count += 1
		var polygon = PackedVector2Array()
		for i in range(p.size()-1):
			polygon.append(Vector2(p[i][0],p[i][1]))
		var indices = Geometry2D.triangulate_polygon(polygon)
		var pitched = polygon.size() == 4 and h <= 15.0 and indices.size() == 6
		if pitched:
			var center = (polygon[0]+polygon[1]+polygon[2]+polygon[3])*0.25
			var peak = Vector3(center.x,h+1.5+terrain.height(center.x,center.y),center.y)
			for edge in range(4):
				var a = polygon[edge]
				var b = polygon[(edge+1)%4]
				var va = Vector3(a.x,h+0.04+terrain.height(a.x,a.y),a.y)
				var vb = Vector3(b.x,h+0.04+terrain.height(b.x,b.y),b.y)
				for v in [va,vb,peak]:
					roofs.set_normal((peak-va).cross(vb-va).normalized())
					roofs.add_vertex(v)
					roof_count += 1
		for i in indices:
			walls.surface_set_color(tint)
			walls.surface_set_normal(Vector3.UP)
			walls.surface_add_vertex(Vector3(polygon[i].x,h+terrain.height(polygon[i].x,polygon[i].y),polygon[i].y))
			if not pitched:
				roofs.set_normal(Vector3.UP)
				roofs.add_vertex(Vector3(polygon[i].x,h+0.04+terrain.height(polygon[i].x,polygon[i].y),polygon[i].y))
				roof_count += 1
	walls.surface_end()
	var buildings = MeshInstance3D.new()
	buildings.mesh = walls
	add_child(buildings)
	buildings.create_trimesh_collision()
	for body in buildings.get_children():
		if body is StaticBody3D:
			body.collision_layer = 1
			body.collision_mask = 1
			for collider in body.get_children():
				if collider is CollisionShape3D and collider.shape is ConcavePolygonShape3D:
					collider.shape.backface_collision = true
	# Solid wall strips also prevent tunnelling through thin triangle surfaces.
	var solid_walls = StaticBody3D.new()
	buildings.add_child(solid_walls)
	for building in records:
		var points = building.points
		var height = clampf(float(building.tags.get("building:levels","3"))*3.0,3.0,60.0)
		for i in range(points.size()-1):
			var a = Vector3(points[i][0],0,points[i][1])
			var b = Vector3(points[i+1][0],0,points[i+1][1])
			var length = a.distance_to(b)
			if length < 0.05: continue
			var low = minf(terrain.height(a.x,a.z),terrain.height(b.x,b.z))
			var high = maxf(terrain.height(a.x,a.z),terrain.height(b.x,b.z))+height
			var wall = CollisionShape3D.new()
			var shape = BoxShape3D.new()
			shape.size = Vector3(length+0.2,high-low+0.5,0.45)
			wall.shape = shape
			wall.position = (a+b)*0.5
			wall.position.y = (low+high)*0.5-0.25
			wall.rotation.y = atan2(-(b.z-a.z),b.x-a.x)
			solid_walls.add_child(wall)
	if window_count > 0:
		var facade = MeshInstance3D.new()
		facade.mesh = windows.commit()
		var glass = StandardMaterial3D.new()
		glass.albedo_color = Color(0.23,0.32,0.39)
		glass.roughness = 0.42
		glass.metallic = 0.12
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		facade.material_override = glass
		facade.visibility_range_end = 160.0
		facade.visibility_range_end_margin = 20.0
		facade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		buildings.add_child(facade)
	if trim_count > 0:
		var details = MeshInstance3D.new()
		details.mesh = trim.commit()
		var trim_mat = StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.79,0.78,0.73)
		trim_mat.roughness = 0.85
		trim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		details.material_override = trim_mat
		details.visibility_range_end = 85.0
		details.visibility_range_end_margin = 12.0
		details.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		buildings.add_child(details)
	if door_count > 0:
		var entrances = MeshInstance3D.new()
		entrances.mesh = doors.commit()
		var door_mat = StandardMaterial3D.new()
		door_mat.albedo_color = Color(0.22,0.14,0.09)
		door_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		entrances.material_override = door_mat
		entrances.visibility_range_end = 100.0
		entrances.visibility_range_end_margin = 15.0
		entrances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		buildings.add_child(entrances)
	if roof_count > 0:
		var roof = MeshInstance3D.new()
		roof.mesh = roofs.commit()
		var roof_mat = StandardMaterial3D.new()
		roof_mat.albedo_color = Color(0.42,0.23,0.17)
		roof_mat.roughness = 0.92
		roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		roof.material_override = roof_mat
		buildings.add_child(roof)
	return buildings

func build_road_chunk(records):
	var parent = Node3D.new()
	add_child(parent)
	var mesh = ImmediateMesh.new()
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.43,0.44,0.45)
	if shared_asphalt == null:
		var asphalt_noise = FastNoiseLite.new()
		asphalt_noise.frequency = 0.18
		var asphalt = NoiseTexture2D.new()
		asphalt.width = 128
		asphalt.height = 128
		asphalt.seamless = true
		asphalt.noise = asphalt_noise
		shared_asphalt = asphalt
	mat.albedo_texture = shared_asphalt
	if not shared_asphalt.has_meta("normal_map"):
		var bump = NoiseTexture2D.new()
		bump.width = 128
		bump.height = 128
		bump.seamless = true
		bump.as_normal_map = true
		bump.noise = shared_asphalt.noise
		shared_asphalt.set_meta("normal_map",bump)
	mat.normal_enabled = true
	mat.normal_texture = shared_asphalt.get_meta("normal_map")
	mat.normal_scale = 0.035
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE*0.8
	mat.roughness = 0.96
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for road in records:
		var p = road.points
		for i in range(p.size()-1):
			var a = Vector3(p[i][0],0.22,p[i][1])
			var b = Vector3(p[i+1][0],0.22,p[i+1][1])
			var lanes = clampf(float(road.tags.get("lanes","2")),1.0,8.0)
			var width = clampf(float(road.tags.get("width",str(lanes*3.1))),2.0,28.0)
			if road.tags.get("highway","") in ["footway","path","steps"]:
				width = 1.8
			var d = (b-a).normalized().cross(Vector3.UP)*width*0.5
			if a.distance_to(b)<0.01: continue
			var steps = maxi(1,ceili(a.distance_to(b)/2.0))
			var across = maxi(1,ceili(width/2.0))
			for k in range(steps):
				var start = a.lerp(b,float(k)/steps)
				var finish = a.lerp(b,float(k+1)/steps)
				for w in range(across):
					var left = -d+2.0*d*float(w)/across
					var right = -d+2.0*d*float(w+1)/across
					for v in [start+left,finish+left,finish+right,start+left,finish+right,start+right]:
						mesh.surface_set_normal(Vector3.UP)
						mesh.surface_add_vertex(v + Vector3.UP * terrain.height(v.x,v.z))
	# Fill shared road nodes with junction fans.
	var junctions = {}
	for road in records:
		if road.tags.get("highway","") in ["footway","path","steps"]: continue
		var radius = clampf(float(road.tags.get("width",str(float(road.tags.get("lanes","2"))*3.1))),2.0,28.0)*0.5
		for endpoint in range(road.points.size()):
			if endpoint == 0 and not road.get("junction_start",true): continue
			if endpoint == 1 and not road.get("junction_end",true): continue
			var p = road.points[endpoint]
			var key = Vector2(p[0],p[1])
			junctions[key] = maxf(junctions.get(key,0.0),radius)
	for key in junctions:
		var center = Vector3(key.x,0.24,key.y)
		var radius = junctions[key]*1.06
		for j in range(24):
			var a = TAU*j/24.0
			var b = TAU*(j+1)/24.0
			var da = Vector3(cos(a),0,sin(a))*radius
			var db = Vector3(cos(b),0,sin(b))*radius
			var rings = maxi(1,ceili(radius/2.0))
			for ring in range(rings):
				var inner = float(ring)/rings
				var outer = float(ring+1)/rings
				var p = center+da*inner
				var q = center+db*inner
				var u = center+da*outer
				var v = center+db*outer
				var vertices = [p,u,v] if ring == 0 else [p,u,v,p,v,q]
				for vertex in vertices:
					mesh.surface_set_normal(Vector3.UP)
					mesh.surface_add_vertex(vertex+Vector3.UP*terrain.height(vertex.x,vertex.z))
	mesh.surface_end()
	var marking = StandardMaterial3D.new()
	marking.albedo_color = Color(0.85,0.85,0.78)
	marking.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lines = SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line_count = 0
	for road in records:
		if road.tags.get("highway","") not in ["primary","secondary","tertiary","residential"]: continue
		if road.tags.get("oneway","") == "yes": continue
		var a = Vector3(road.points[0][0],0.29,road.points[0][1])
		var b = Vector3(road.points[1][0],0.29,road.points[1][1])
		var length = a.distance_to(b)
		if length < 1.0: continue
		var tangent = (b-a).normalized()
		var side = tangent.cross(Vector3.UP)*0.065
		for i in range(ceili(length/6.0)):
			var p = a+tangent*i*6.0
			var q = a+tangent*minf(length,i*6.0+2.5)
			for v in [p-side,q-side,q+side,p-side,q+side,p+side]:
				lines.set_normal(Vector3.UP)
				lines.add_vertex(v+Vector3.UP*terrain.height(v.x,v.z))
				line_count += 1
	if line_count > 0:
		var stripes = MeshInstance3D.new()
		stripes.mesh = lines.commit()
		stripes.material_override = marking
		parent.add_child(stripes)
	var instance = MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)
	var lamps = MultiMesh.new()
	var pole = CylinderMesh.new()
	pole.top_radius = 0.065
	pole.bottom_radius = 0.09
	pole.height = 5.5
	lamps.mesh = pole
	lamps.transform_format = MultiMesh.TRANSFORM_3D
	var positions: Array[Vector3] = []
	var occupied_lamp_cells = {}
	for road in records:
		if road.tags.get("highway","") not in ["primary","secondary","tertiary","residential"]: continue
		var a = Vector3(road.points[0][0],0,road.points[0][1])
		var b = Vector3(road.points[1][0],0,road.points[1][1])
		if a.distance_to(b) < 2.0: continue
		var lanes = clampf(float(road.tags.get("lanes","2")),1.0,8.0)
		var half_width = clampf(float(road.tags.get("width",str(lanes*3.1))),2.0,28.0)*0.5
		var p = (a+b)*0.5+(b-a).normalized().cross(Vector3.UP)*(half_width+1.4)
		if posmod(floori(p.x/12.0)+floori(p.z/12.0),3) != 0: continue
		var cell = Vector2i(floori(p.x/18.0),floori(p.z/18.0))
		if occupied_lamp_cells.has(cell): continue
		occupied_lamp_cells[cell] = true
		p.y = terrain.height(p.x,p.z)+2.75
		positions.append(p)
	lamps.instance_count = positions.size()
	for i in range(positions.size()):
		lamps.set_instance_transform(i,Transform3D(Basis.IDENTITY,positions[i]))
	if positions.size() > 0:
		var poles = MultiMeshInstance3D.new()
		poles.multimesh = lamps
		var steel = StandardMaterial3D.new()
		steel.albedo_color = Color(0.35,0.38,0.4)
		poles.material_override = steel
		parent.add_child(poles)
		add_street_details(parent,positions)
	var sidewalk = ImmediateMesh.new()
	var sidewalk_vertices = 0
	var pavement = StandardMaterial3D.new()
	pavement.albedo_color = Color(0.55,0.53,0.50)
	pavement.roughness = 0.92
	pavement.cull_mode = BaseMaterial3D.CULL_DISABLED
	sidewalk.surface_begin(Mesh.PRIMITIVE_TRIANGLES,pavement)
	for road in records:
		if road.tags.get("highway","") not in ["residential","tertiary","secondary","primary"]: continue
		if road.tags.get("sidewalk","") in ["no","none","separate"]: continue
		var p = road.points
		var half_width = clampf(float(road.tags.get("width",str(float(road.tags.get("lanes","2"))*3.1))),2.0,28.0)*0.5
		for i in range(p.size()-1):
			var a = Vector3(p[i][0],0.30,p[i][1])
			var b = Vector3(p[i+1][0],0.30,p[i+1][1])
			if a.distance_to(b)<0.01: continue
			var n = (b-a).normalized().cross(Vector3.UP)
			for side in [-1,1]:
				var inner = n*half_width*side
				var outer = n*(half_width+1.5)*side
				var steps = maxi(1,ceili(a.distance_to(b)/2.0))
				for k in range(steps):
					var start = a.lerp(b,float(k)/steps)
					var finish = a.lerp(b,float(k+1)/steps)
					for v in [start+inner,finish+inner,finish+outer,start+inner,finish+outer,start+outer]:
						sidewalk.surface_set_normal(Vector3.UP)
						sidewalk.surface_add_vertex(v + Vector3.UP * terrain.height(v.x,v.z))
						sidewalk_vertices += 1
	if sidewalk_vertices > 0:
		sidewalk.surface_end()
		var pavement_instance = MeshInstance3D.new()
		pavement_instance.mesh = sidewalk
		parent.add_child(pavement_instance)
	return parent

func add_street_details(parent: Node3D, positions: Array[Vector3]):
	var head = BoxMesh.new()
	head.size = Vector3(0.35,0.15,0.65)
	var crown = SphereMesh.new()
	crown.radius = 1.4
	crown.height = 3.0
	crown.radial_segments = 8
	crown.rings = 4
	var trunk = CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.19
	trunk.height = 2.5
	var trees: Array[Vector3] = []
	var heads: Array[Vector3] = []
	for p in positions:
		heads.append(p+Vector3.UP*2.75)
		if posmod(floori(p.x+p.z),3)==0:
			var lamp = OmniLight3D.new()
			lamp.position = p+Vector3.UP*2.5
			lamp.light_color = Color(1.0,0.83,0.58)
			lamp.light_energy = 1.4
			lamp.omni_range = 13.0
			lamp.shadow_enabled = false
			lamp.visible = false
			parent.add_child(lamp)
			lamp.add_to_group("street_lights")
		if posmod(floori(p.x+p.z),4) == 0:
			var t = p+Vector3(2.0,0,2.0)
			t.y = terrain.height(t.x,t.z)
			trees.append(t)
	add_detail_instances(parent,head,heads,Color(0.75,0.76,0.69),0.0,180.0)
	var benches: Array[Vector3] = []
	for p in positions:
		if posmod(floori(p.x+p.z),13) == 0:
			var q = p+Vector3(1.4,0,1.4)
			q.y = terrain.height(q.x,q.z)
			benches.append(q)
	var seat = BoxMesh.new()
	seat.size = Vector3(1.5,0.12,0.45)
	add_detail_instances(parent,seat,benches,Color(0.35,0.21,0.12),0.48,75.0)
	var back = BoxMesh.new()
	back.size = Vector3(1.5,0.45,0.10)
	var backs: Array[Vector3] = []
	var legs: Array[Vector3] = []
	for q in benches:
		backs.append(q+Vector3(0,0,0.19))
		legs.append(q+Vector3(-0.58,0,0))
		legs.append(q+Vector3(0.58,0,0))
	add_detail_instances(parent,back,backs,Color(0.35,0.21,0.12),0.76,75.0)
	var leg = BoxMesh.new()
	leg.size = Vector3(0.10,0.48,0.36)
	add_detail_instances(parent,leg,legs,Color(0.18,0.18,0.18),0.24,75.0)
	var sign_posts: Array[Vector3] = []
	for p in positions:
		if posmod(floori(p.x+p.z),11) != 0: continue
		var q = p+Vector3(1.0,0,0)
		q.y = terrain.height(q.x,q.z)
		sign_posts.append(q)
	var post = CylinderMesh.new()
	post.top_radius = 0.035
	post.bottom_radius = 0.035
	post.height = 2.2
	add_detail_instances(parent,post,sign_posts,Color(0.5,0.5,0.5),1.1,100.0)
	var sign = CylinderMesh.new()
	sign.top_radius = 0.29
	sign.bottom_radius = 0.29
	sign.height = 0.055
	for p in sign_posts:
		var plate = MeshInstance3D.new()
		plate.mesh = sign
		plate.rotation.x = PI/2
		plate.position = p+Vector3.UP*2.15
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.8,0.8,0.8)
		plate.material_override = mat
		var face = Label3D.new()
		face.text = "30"
		face.font_size = 64
		face.pixel_size = 0.006
		face.modulate = Color(0.06,0.06,0.06)
		face.position = plate.position+Vector3(0,0,0.04)
		face.visibility_range_end = 65.0
		parent.add_child(face)
		plate.visibility_range_end = 100.0
		parent.add_child(plate)
	var rocks: Array[Vector3] = []
	for p in trees:
		if posmod(floori(p.x+p.z),5) == 0:
			var q = p+Vector3(0.7,0,0.6)
			q.y = terrain.height(q.x,q.z)
			rocks.append(q)
	add_environment_model(parent,"rock_large",rocks,0.45,80.0)
	if add_imported_oaks(parent,trees): return
	add_detail_instances(parent,trunk,trees,Color(0.28,0.18,0.10),1.25,200.0)
	add_detail_instances(parent,crown,trees,Color(0.22,0.39,0.15),3.2,90.0)
	var branch_crown = SphereMesh.new()
	branch_crown.radius = 0.95
	branch_crown.height = 1.9
	branch_crown.radial_segments = 7
	branch_crown.rings = 4
	var foliage: Array[Vector3] = []
	for t in trees:
		foliage.append(t+Vector3(0.85,0.3,0.15))
		foliage.append(t+Vector3(-0.65,0.65,0.4))
		foliage.append(t+Vector3(0.1,0.5,-0.75))
	add_detail_instances(parent,branch_crown,foliage,Color(0.28,0.44,0.17),3.2,75.0)
	var far_crown = SphereMesh.new()
	far_crown.radius = 1.4
	far_crown.height = 3.0
	far_crown.radial_segments = 4
	far_crown.rings = 2
	add_detail_instances(parent,far_crown,trees,Color(0.22,0.39,0.15),3.2,200.0,90.0)

func add_detail_instances(parent: Node3D, mesh: Mesh, points: Array[Vector3], color: Color, y: float, distance: float, near: float = 0.0):
	if points.is_empty(): return
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = points.size()
	for i in range(points.size()):
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]+Vector3.UP*y))
	var inst = MultiMeshInstance3D.new()
	inst.multimesh = mm
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	inst.material_override = mat
	inst.visibility_range_begin = near
	inst.visibility_range_end = distance
	inst.lod_bias = 0.65
	inst.visibility_range_end_margin = 15.0
	parent.add_child(inst)

var environment_cache: Dictionary = {}
func collect_environment_parts(node: Node, pose: Transform3D, parts: Array):
	if node is Node3D:
		pose = pose * node.transform
	if node is MeshInstance3D and node.mesh != null:
		parts.append({"mesh":node.mesh,"pose":pose})
	for child in node.get_children():
		collect_environment_parts(child,pose,parts)

func environment_model(name: String) -> Dictionary:
	if environment_cache.has(name): return environment_cache[name]
	var parts: Array = []
	var bounds = AABB()
	var path = "res://assets/environment/"+name+".glb"
	if ResourceLoader.exists(path):
		var scene = load(path).instantiate()
		collect_environment_parts(scene,Transform3D.IDENTITY,parts)
		scene.free()
		for i in range(parts.size()):
			var part = parts[i]
			var b: AABB = part.pose * part.mesh.get_aabb()
			bounds = b if i == 0 else bounds.merge(b)
	var model = {"parts":parts,"bounds":bounds}
	environment_cache[name] = model
	return model

func add_environment_model(parent: Node3D, name: String, points: Array[Vector3], height: float, distance: float) -> bool:
	var model = environment_model(name)
	if model.parts.is_empty(): return false
	if points.is_empty(): return true
	var bounds: AABB = model.bounds
	var scale_factor = height/maxf(bounds.size.y,0.01)
	for part in model.parts:
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part.mesh
		mm.instance_count = points.size()
		for i in range(points.size()):
			var p = points[i]
			var angle = float(posmod(floori(p.x*13+p.z*7),360))*PI/180.0
			var variation = 0.85+float(posmod(floori(p.x*17+p.z*11),31))/100.0
			var basis = Basis(Vector3.UP,angle).scaled(Vector3.ONE*scale_factor*variation)
			var offset = Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
			mm.set_instance_transform(i,Transform3D(basis,p-basis*offset)*part.pose)
		var inst = MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_end = distance
		inst.lod_bias = 0.65
		inst.visibility_range_end_margin = 15.0
		parent.add_child(inst)
	return true

func add_imported_oaks(parent: Node3D, points: Array[Vector3]) -> bool:
	var oaks: Array[Vector3] = []
	var pines: Array[Vector3] = []
	var palms: Array[Vector3] = []
	for p in points:
		var kind = posmod(floori(p.x*7+p.z*3),10)
		if kind < 3 and not environment_model("tree_pine").parts.is_empty():
			pines.append(p)
		elif kind == 9 and not environment_model("tree_palm").parts.is_empty():
			palms.append(p)
		else:
			oaks.append(p)
	if not add_environment_model(parent,"tree_oak",oaks,4.5,180.0): return false
	add_environment_model(parent,"tree_pine",pines,5.5,180.0)
	add_environment_model(parent,"tree_palm",palms,4.8,150.0)
	return true

func setup_pedestrians(roads):
	for road in roads:
		if road.tags.get("highway","") not in ["residential","footway","pedestrian"]: continue
		for i in range(road.points.size()-1):
			var a = Vector3(road.points[i][0],0,road.points[i][1])
			var b = Vector3(road.points[i+1][0],0,road.points[i+1][1])
			if a.distance_to(b)<12.0: continue
			var offset = (b-a).normalized().cross(Vector3.UP)*3.8 if road.tags.get("highway","") == "residential" else Vector3.ZERO
			pedestrian_routes.append([a+offset,b+offset])
	if pedestrian_routes.is_empty(): return
	var path = "res://assets/people/pedestrian.glb"
	if not ResourceLoader.exists(path): return
	var packed = load(path) as PackedScene
	if packed == null: return
	for i in range(mini(24,pedestrian_routes.size())):
		var actor = packed.instantiate() as Node3D
		if actor == null: continue
		add_child(actor)
		actor.visible = false
		var anim = actor.find_children("*","AnimationPlayer",true,false)
		for ap in anim:
			for clip in ap.get_animation_list():
				if "walk" in clip.to_lower() or (ap.get_animation_list().size() == 1 and clip != "RESET"):
					ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
					ap.play(clip)
					break
		pedestrian_actors.append(actor)

func update_pedestrians(delta):
	if pedestrian_actors.is_empty() or not is_instance_valid(player): return
	pedestrian_clock += delta
	pedestrian_update_accumulator += delta
	if pedestrian_update_accumulator < 0.05: return
	pedestrian_update_accumulator = 0.0
	for i in range(pedestrian_actors.size()):
		var route = pedestrian_routes[(i*17)%pedestrian_routes.size()]
		var a: Vector3 = route[0]
		var b: Vector3 = route[1]
		var phase = (pedestrian_clock*1.35+i*3.0)/a.distance_to(b)
		var p = a.lerp(b,pingpong(phase,1.0))
		p.y = terrain.height(p.x,p.z)
		var actor = pedestrian_actors[i]
		var focus = walker if on_foot and is_instance_valid(walker) else player
		actor.visible = p.distance_squared_to(focus.position)<6400.0
		var desired_mode = Node.PROCESS_MODE_INHERIT if actor.visible else Node.PROCESS_MODE_DISABLED
		if actor.process_mode != desired_mode:
			actor.process_mode = desired_mode
		if actor.visible:
			actor.position = p
			var direction = b-a if fposmod(phase,2.0)<1.0 else a-b
			actor.rotation.y = atan2(direction.x,direction.z)

func toggle_vehicle():
	if inside_property and not garage_mode: return
	if not on_foot:
		if player.linear_velocity.length()>1.0: return
		var side = player.global_position+player.global_transform.basis.x*2.2
		side.y = property_room.global_position.y+0.4 if garage_mode else terrain.height(side.x,side.z)+0.4
		walker = preload("res://walker.gd").new()
		add_child(walker)
		walker.global_position = side
		walker.rotation.y = player.rotation.y
		player.freeze = true
		player.held.clear()
		player.set_physics_process(false)
		for child in player.get_children():
			if child is CanvasLayer: child.visible = false
		on_foot = true
		exit_button.text = "Araca bin"
	else:
		if walker.global_position.distance_to(player.global_position)>3.5: return
		on_foot = false
		walker.queue_free()
		player.freeze = false
		player.set_physics_process(true)
		for child in player.get_children():
			if child is CanvasLayer: child.visible = true
		exit_button.text = "Araçtan in"

func room_box(parent: Node3D, pos: Vector3, dimensions: Vector3, color: Color):
	var body = StaticBody3D.new()
	parent.add_child(body)
	body.position = pos
	var mesh = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = dimensions
	mesh.mesh = box
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	body.add_child(mesh)
	var collider = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = dimensions
	collider.shape = shape
	body.add_child(collider)

func toggle_home():
	if not on_foot or not is_instance_valid(walker): return
	if inside_property:
		if garage_car_inside:
			player.global_transform = garage_car_return
			player.linear_velocity = Vector3.ZERO
			player.angular_velocity = Vector3.ZERO
			garage_car_inside = false
			player.indoor_mode = false
		walker.global_position = property_return
		walker.velocity = Vector3.ZERO
		inside_property = false
		garage_mode = false
		gallery_mode = false
		property_room.queue_free()
		return
	if not career.owned_home or career.phase != 0: return
	if walker.global_position.distance_to(spawn_position) > 25.0: return
	property_return = walker.global_position
	property_room = Node3D.new()
	add_child(property_room)
	property_room.position = Vector3(0,2000,0)
	room_box(property_room,Vector3(0,-0.15,0),Vector3(8,0.3,8),Color(0.48,0.34,0.22))
	for x in [-4.0,4.0]:
		room_box(property_room,Vector3(x,1.5,0),Vector3(0.2,3,8),Color(0.85,0.82,0.76))
	for z in [-4.0,4.0]:
		room_box(property_room,Vector3(0,1.5,z),Vector3(8,3,0.2),Color(0.85,0.82,0.76))
	room_box(property_room,Vector3(-2.5,0.35,-2.5),Vector3(1.8,0.7,2.2),Color(0.35,0.48,0.65))
	room_box(property_room,Vector3(2.4,0.45,-2.5),Vector3(1.5,0.9,0.8),Color(0.4,0.26,0.15))
	room_box(property_room,Vector3(-2.5,0.78,-3.1),Vector3(1.65,0.16,0.65),Color(0.92,0.92,0.88))
	room_box(property_room,Vector3(3.4,1.1,1.5),Vector3(0.8,2.2,1.8),Color(0.55,0.38,0.23))
	room_box(property_room,Vector3(-2.8,0.35,1.0),Vector3(1.5,0.7,0.8),Color(0.25,0.35,0.38))
	var lamp = OmniLight3D.new()
	lamp.position = Vector3(0,2.8,0)
	lamp.omni_range = 12.0
	lamp.light_energy = 2.0
	property_room.add_child(lamp)
	inside_property = true
	walker.global_position = property_room.global_position+Vector3(0,0.2,2)
	walker.velocity = Vector3.ZERO

func toggle_garage():
	if inside_property:
		toggle_home()
		return
	if not on_foot or not is_instance_valid(walker) or not career.owned_garage or career.phase != 0: return
	if walker.global_position.distance_to(spawn_position)>25.0: return
	property_return = walker.global_position
	property_room = Node3D.new()
	add_child(property_room)
	property_room.position = Vector3(0,2000,0)
	room_box(property_room,Vector3(0,-0.15,0),Vector3(12,0.3,10),Color(0.35,0.35,0.35))
	for x in [-6.0,6.0]:
		room_box(property_room,Vector3(x,1.8,0),Vector3(0.2,3.6,10),Color(0.65,0.65,0.65))
	for z in [-5.0,5.0]:
		room_box(property_room,Vector3(0,1.8,z),Vector3(12,3.6,0.2),Color(0.65,0.65,0.65))
	var lamp = OmniLight3D.new()
	lamp.position = Vector3(0,3,0)
	lamp.omni_range = 15.0
	lamp.light_energy = 2.0
	property_room.add_child(lamp)
	inside_property = true
	garage_mode = true
	garage_car_return = player.global_transform
	garage_car_inside = true
	player.indoor_mode = true
	player.global_position = property_room.global_position+Vector3(0,0.7,0)
	player.rotation = Vector3.ZERO
	for slot in range(2):
		if slot == career.active_vehicle or (slot == 1 and not career.owned_vehicle): continue
		var path = "res://assets/vehicles/sedan.glb" if slot == 0 else "res://assets/vehicles/suv.glb"
		if ResourceLoader.exists(path):
			var display = load(path).instantiate()
			property_room.add_child(display)
			preload("res://assets/vehicle_fit.gd").fit(display,4.0,-0.1)
			display.position = Vector3(-3.0+slot*6.0,0.0,-1.5)
	walker.global_position = property_room.global_position+Vector3(0,0.2,2)
	walker.velocity = Vector3.ZERO

func switch_owned_vehicle():
	if not garage_mode or not on_foot or not career.owned_vehicle: return
	career.active_vehicle = 1-career.active_vehicle
	career.persist_economy()
	apply_vehicle_selection()

func apply_vehicle_selection():
	if not is_instance_valid(player): return
	player.mass = 1200.0 if career.active_vehicle == 1 else 1000.0
	player.set_meta("owned_vehicle_slot",career.active_vehicle)
	player.select_vehicle_model(career.active_vehicle)

func park_owned_vehicle():
	if on_foot or inside_property or not career.owned_garage or career.phase != 0: return
	if player.linear_velocity.length()>1.0 or player.global_position.distance_to(spawn_position)>25.0: return
	var save = ConfigFile.new()
	save.load("user://career.cfg")
	save.set_value("parking","position",player.global_position)
	save.set_value("parking","heading",player.rotation.y)
	if save.save("user://career.cfg") == OK:
		toggle_vehicle()
		toggle_garage()

func toggle_gallery():
	if inside_property:
		toggle_home()
		return
	if not on_foot or not is_instance_valid(walker) or career.phase != 0: return
	if walker.global_position.distance_to(spawn_position)>25.0: return
	property_return = walker.global_position
	property_room = Node3D.new()
	add_child(property_room)
	property_room.position = Vector3(0,2000,0)
	room_box(property_room,Vector3(0,-0.15,0),Vector3(16,0.3,12),Color(0.72,0.72,0.72))
	for x in [-8.0,8.0]:
		room_box(property_room,Vector3(x,2,0),Vector3(0.2,4,12),Color(0.7,0.8,0.85))
	for z in [-6.0,6.0]:
		room_box(property_room,Vector3(0,2,z),Vector3(16,4,0.2),Color(0.7,0.8,0.85))
	for slot in range(2):
		var path = "res://assets/vehicles/sedan.glb" if slot == 0 else "res://assets/vehicles/suv.glb"
		if ResourceLoader.exists(path):
			var display = load(path).instantiate()
			property_room.add_child(display)
			preload("res://assets/vehicle_fit.gd").fit(display,4.0,-0.1)
			display.position = Vector3(-4.0+slot*8.0,0.1,-2)
		var sign = Label3D.new()
		sign.add_to_group("gallery_vehicle_sign")
		sign.set_meta("slot",slot)
		sign.text = "Sedan - Mevcut" if slot == 0 else ("SUV - Satın alındı" if career.owned_vehicle else "SUV - 10000 TL (Market)")
		property_room.add_child(sign)
		sign.position = Vector3(-4.0+slot*8.0,2.0,-2)
		var lamp = OmniLight3D.new()
		property_room.add_child(lamp)
		lamp.position = Vector3(-4.0+slot*8.0,3.5,0)
		lamp.omni_range = 12.0
	inside_property = true
	gallery_mode = true
	walker.global_position = property_room.global_position+Vector3(0,0.2,3)
	walker.velocity = Vector3.ZERO

func buy_gallery_vehicle():
	if not gallery_mode or not inside_property or not is_instance_valid(walker): return
	if walker.global_position.distance_to(property_room.global_position+Vector3(4,0,-2))>5.0: return
	if career.buy_property("Araç",10000):
		for sign in get_tree().get_nodes_in_group("gallery_vehicle_sign"):
			if sign.get_meta("slot",0)==1:
				sign.text = "SUV - Satın alındı"

func refresh_route_indicator():
	if not is_instance_valid(route_mesh) or not is_instance_valid(career) or not is_instance_valid(player): return
	route_mesh.visible = career.phase != 0 and not inside_property
	if not route_mesh.visible: return
	var origin = walker.global_position if on_foot else player.global_position
	var target: Vector3 = career.pickup if career.phase == 1 else career.destination
	if road_graph.get_point_count() == 0:
		route_mesh.visible = false
		return
	var start_id = road_graph.get_closest_point(Vector3(origin.x,0,origin.z))
	var end_id = road_graph.get_closest_point(Vector3(target.x,0,target.z))
	if start_id != route_origin_id or end_id != route_target_id:
		cached_route = road_graph.get_point_path(start_id,end_id)
		route_origin_id = start_id
		route_target_id = end_id
	if cached_route.size() < 2:
		route_mesh.visible = false
		return
	var line = ImmediateMesh.new()
	line.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(cached_route.size()-1):
		var a = cached_route[i]
		var b = cached_route[i+1]
		a.y = terrain.height(a.x,a.z)+1.0
		b.y = terrain.height(b.x,b.z)+1.0
		line.surface_add_vertex(a)
		line.surface_add_vertex(b)
	line.surface_end()
	route_mesh.mesh = line

func build_navigation_graph(roads):
	for road in roads:
		if road.tags.get("highway","") in ["footway","steps","path","cycleway","pedestrian"]: continue
		var previous = -1
		for point in road.points:
			var key = Vector2i(roundi(point[0]*2.0),roundi(point[1]*2.0))
			if not road_nodes.has(key):
				var id = road_graph.get_available_point_id()
				road_nodes[key] = id
				road_graph.add_point(id,Vector3(point[0],0,point[1]))
			var current: int = road_nodes[key]
			if previous >= 0 and previous != current:
				var direction = str(road.tags.get("oneway","no"))
				if direction == "-1":
					road_graph.connect_points(current,previous,false)
				else:
					road_graph.connect_points(previous,current,direction not in ["yes","1","true"])
			previous = current

func edit_hud_input(control: Button,event: InputEvent):
	if not hud_edit: return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			hud_drag = control
		else:
			hud_drag = null
		control.accept_event()
	elif (event is InputEventScreenDrag or event is InputEventMouseMotion) and hud_drag == control:
		var limit = (get_viewport().get_visible_rect().size-control.size).max(Vector2.ZERO)
		control.position = (control.position+event.relative).clamp(Vector2.ZERO,limit)
		control.accept_event()
