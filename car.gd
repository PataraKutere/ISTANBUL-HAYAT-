extends VehicleBody3D
var held = {}
var driving_buttons: Dictionary = {}
var driving_edit = false
var driving_touch = -1
var driving_selected: TouchScreenButton
var exploration_mode = false
var indoor_mode = false
var reverse_engaged = false
var fuel_available = true
var imported_wheels: Array[Node3D] = []
var wheel_rest = {}
var wheel_spin = 0.0
var speed_label: Label
var rollover_time: float = 0.0
var vehicle_model: Node3D
var fallback_visuals: Array[Node3D] = []
var motor_audio: AudioStreamPlayer3D
func _ready():
	motor_audio = AudioStreamPlayer3D.new()
	var wave = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 22050
	var samples = PackedByteArray()
	samples.resize(44100)
	for i in range(22050):
		var t = float(i)/22050.0
		var value = sin(TAU*45.0*t)*0.5+sin(TAU*90.0*t)*0.25+sin(TAU*135.0*t)*0.12
		samples.encode_s16(i*2,int(value*9000))
	wave.data = samples
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = 22050
	motor_audio.stream = wave
	motor_audio.volume_db = -20.0
	add_child(motor_audio)
	motor_audio.play()
	continuous_cd = true
	collision_layer = 1
	collision_mask = 1
	mass = 1000
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0,-0.48,0)
	angular_damp = 3.0
	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(1.8,0.7,4)
	shape.shape = box
	shape.position.y = 0.45
	add_child(shape)
	var model_path = "res://assets/vehicles/sedan.glb"
	if ResourceLoader.exists(model_path):
		var model = load(model_path).instantiate()
		vehicle_model = model
		add_child(model)
		preload("res://assets/vehicle_fit.gd").fit(model,4.0,-0.1)
		collect_visual_wheels(model)
	var body = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = box.size
	body.mesh = mesh
	body.position = shape.position
	add_child(body)
	body.visible = not ResourceLoader.exists(model_path)
	fallback_visuals.append(body)
	for x in [-0.85,0.85]:
		for z in [-1.3,1.3]:
			var wheel = VehicleWheel3D.new()
			wheel.position = Vector3(x,0.25,z)
			wheel.wheel_radius = 0.35
			wheel.wheel_rest_length = 0.25
			wheel.suspension_travel = 0.20
			wheel.suspension_stiffness = 36.0
			wheel.damping_compression = 0.85
			wheel.damping_relaxation = 0.95
			wheel.suspension_max_force = 6000.0
			wheel.wheel_friction_slip = 3.0
			wheel.use_as_traction = true
			wheel.use_as_steering = z > 0
			add_child(wheel)
			var visual = MeshInstance3D.new()
			var tire = CylinderMesh.new()
			tire.top_radius = 0.35
			tire.bottom_radius = 0.35
			tire.height = 0.22
			visual.mesh = tire
			visual.rotation.z = PI/2
			wheel.add_child(visual)
			visual.visible = not ResourceLoader.exists(model_path)
			fallback_visuals.append(visual)
	var layer = CanvasLayer.new()
	add_child(layer)
	speed_label = Label.new()
	speed_label.position = Vector2(24,24)
	speed_label.add_theme_font_size_override("font_size",32)
	layer.add_child(speed_label)
	var explore = Button.new()
	explore.text = "Keşif: Kapalı"
	explore.position = Vector2(24,70)
	layer.add_child(explore)
	explore.pressed.connect(func():
		exploration_mode = not exploration_mode
		explore.text = "Keşif: Açık" if exploration_mode else "Keşif: Kapalı"
	)
	var reset = Button.new()
	reset.text = "Aracı düzelt"
	reset.position = Vector2(24,112)
	layer.add_child(reset)
	reset.pressed.connect(right_vehicle)
	var controls = Control.new()
	layer.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edit = Button.new()
	edit.text = "Sürüş düzeni"
	edit.position = Vector2(24,520)
	layer.add_child(edit)
	edit.pressed.connect(func():
		driving_edit = not driving_edit
		held.clear()
		edit.text = "Sürüşü kaydet" if driving_edit else "Sürüş düzeni"
		if not driving_edit:
			var cfg = ConfigFile.new()
			cfg.load("user://settings.cfg")
			for key in driving_buttons:
				cfg.set_value("driving_layout",key,driving_buttons[key].position/get_viewport().get_visible_rect().size)
			cfg.save("user://settings.cfg")
	)
	for spec in [["Sol","◀",false,0],["Sağ","▶",false,1],["Gaz","GAZ",true,0],["Fren","FREN",true,1]]:
		var button = TouchScreenButton.new()
		var rect = RectangleShape2D.new()
		rect.size = Vector2(108,92)
		button.shape = rect
		button.shape_centered = true
		var panel = Panel.new()
		panel.position = Vector2(-54,-46)
		panel.size = rect.size
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style = StyleBoxFlat.new()
		style.bg_color = Color(0.08,0.10,0.14,0.75)
		style.set_corner_radius_all(18)
		style.set_border_width_all(2)
		style.border_color = Color(0.8,0.85,0.9,0.65)
		panel.add_theme_stylebox_override("panel",style)
		button.add_child(panel)
		var label = Label.new()
		label.text = spec[1]
		label.size = rect.size
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",26)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(label)
		controls.add_child(button)
		var key = spec[0]
		driving_buttons[key] = button
		button.pressed.connect(func(): held[key] = not driving_edit; style.bg_color = Color(0.2,0.45,0.65,0.9))
		button.released.connect(func(): held[key] = false; style.bg_color = Color(0.08,0.10,0.14,0.75))
		var layout = func():
			var viewport_size = get_viewport().get_visible_rect().size
			var scale_factor = clampf(viewport_size.y/480.0,0.55,1.5)
			button.scale = Vector2.ONE*scale_factor
			var margin = 70.0*scale_factor
			var spacing = 125.0*scale_factor
			if spec[2]:
				button.position = Vector2(viewport_size.x-margin,viewport_size.y-margin-spacing*(1-int(spec[3])))
			else:
				button.position = Vector2(margin+spacing*int(spec[3]),viewport_size.y-margin)
			var cfg = ConfigFile.new()
			cfg.load("user://settings.cfg")
			if cfg.has_section_key("driving_layout",key):
				button.position = cfg.get_value("driving_layout",key)*viewport_size
		get_viewport().size_changed.connect(layout)
		layout.call()
func _physics_process(delta):
	var gas = not driving_edit and (Input.is_physical_key_pressed(KEY_W) or held.get("Gaz",false))
	var stop = Input.is_physical_key_pressed(KEY_S) or held.get("Fren",false)
	var left = Input.is_physical_key_pressed(KEY_A) or held.get("Sol",false)
	var right = Input.is_physical_key_pressed(KEY_D) or held.get("Sağ",false)
	var horizontal = Vector3(linear_velocity.x,0,linear_velocity.z)
	var speed = horizontal.length()
	if is_instance_valid(motor_audio):
		motor_audio.pitch_scale = lerpf(0.85,2.8,clampf(speed/38.0,0.0,1.0))
		motor_audio.volume_db = lerpf(-24.0,-12.0,clampf(speed/30.0,0.0,1.0))
	var signed_speed = horizontal.dot(global_transform.basis.z.normalized())
	if gas: reverse_engaged = false
	elif stop and speed < 0.7: reverse_engaged = true
	elif not stop: reverse_engaged = false
	speed_label.text = ("GARAJ | " if indoor_mode else "") + "%s  %d km/sa" % ["R" if reverse_engaged else "D",roundi(speed*3.6)]
	var limit = 3.0 if indoor_mode else (48.0 if exploration_mode else 38.0)
	var power = 900.0 if indoor_mode else (4800.0 if exploration_mode else 3600.0)
	if speed > limit:
		var capped = horizontal.normalized()*limit
		linear_velocity = Vector3(capped.x,linear_velocity.y,capped.z)
		speed = limit
	engine_force = lerpf(power,950.0,clampf(speed/limit,0.0,1.0)) if gas and not stop and speed < limit else 0.0
	if stop and not gas and reverse_engaged:
		engine_force = (-650.0 if indoor_mode else -1400.0) if speed < (3.0 if indoor_mode else 7.0) else 0.0
	brake = 180.0 if (stop and not reverse_engaged) or (gas and signed_speed < -0.7) else (18.0 if not gas and not stop else 0.0)
	if brake > 0.0 or not fuel_available: engine_force = 0.0
	steering = move_toward(steering,(float(left)-float(right))*lerpf(0.34,0.055,clampf(speed/12.0,0.0,1.0)),delta*1.4)
	var up = global_transform.basis.y.normalized()
	var correction = up.cross(Vector3.UP)
	var grounded = 0
	for child in get_children():
		if child is VehicleWheel3D and child.is_in_contact(): grounded += 1
	if grounded >= 2:
		var tilt_rate = angular_velocity-Vector3.UP*angular_velocity.y
		apply_torque(correction*5200.0-tilt_rate*1400.0)
	if up.dot(Vector3.UP) < 0.35 and speed < 2.0:
		rollover_time += delta
		if rollover_time > 1.5: right_vehicle()
	else:
		rollover_time = 0.0

func collect_visual_wheels(node: Node):
	for child in node.get_children():
		var label = String(child.name).to_lower().replace("_","").replace("-","")
		if child is Node3D and (label in ["wheelfl","wheelfr","wheelrl","wheelrr"] or "tire" in label or ("wheel" in label and not "steer" in label)):
			imported_wheels.append(child)
			wheel_rest[child] = child.transform
		else:
			collect_visual_wheels(child)

func _process(delta):
	var speed = linear_velocity.dot(global_transform.basis.z)
	wheel_spin = fmod(wheel_spin+speed*delta/0.35,TAU)
	for wheel in imported_wheels:
		var rest: Transform3D = wheel_rest[wheel]
		wheel.transform = rest
		if to_local(wheel.global_position).z > 0.4:
			if not "steer" in String(wheel.get_parent().name).to_lower():
				wheel.rotate_object_local(Vector3.UP,steering)
			else:
				wheel.get_parent().rotation.y = steering
		wheel.rotate_object_local(Vector3.RIGHT,wheel_spin)

func right_vehicle():
	rollover_time = 0.0
	reverse_engaged = false
	var heading = rotation.y
	global_transform = Transform3D(Basis(Vector3.UP,heading),global_position+Vector3.UP*1.0)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func select_vehicle_model(slot: int):
	var path = "res://assets/vehicles/suv.glb" if slot == 1 else "res://assets/vehicles/sedan.glb"
	if not ResourceLoader.exists(path): return
	imported_wheels.clear()
	wheel_rest.clear()
	if is_instance_valid(vehicle_model):
		remove_child(vehicle_model)
		vehicle_model.queue_free()
	vehicle_model = load(path).instantiate()
	add_child(vehicle_model)
	preload("res://assets/vehicle_fit.gd").fit(vehicle_model,4.0,-0.1)
	collect_visual_wheels(vehicle_model)
	for visual in fallback_visuals:
		visual.hide()

func _input(event):
	if not driving_edit: return
	if event is InputEventScreenTouch:
		if event.pressed and driving_touch == -1:
			for key in driving_buttons:
				var button: TouchScreenButton = driving_buttons[key]
				if event.position.distance_to(button.position) < 65.0*button.scale.x:
					driving_selected = button
					driving_touch = event.index
					break
		elif not event.pressed and event.index == driving_touch:
			driving_touch = -1
			driving_selected = null
	elif event is InputEventScreenDrag and event.index == driving_touch and is_instance_valid(driving_selected):
		var margin = Vector2(55,48)*driving_selected.scale
		driving_selected.position = (driving_selected.position+event.relative).clamp(margin,get_viewport().get_visible_rect().size-margin)
