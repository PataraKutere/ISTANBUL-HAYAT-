extends VehicleBody3D
var held = {}
var speed_label: Label
func _ready():
	mass = 1000
	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(1.8,0.7,4)
	shape.shape = box
	shape.position.y = 0.45
	add_child(shape)
	var body = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = box.size
	body.mesh = mesh
	body.position = shape.position
	add_child(body)
	for x in [-0.85,0.85]:
		for z in [-1.3,1.3]:
			var wheel = VehicleWheel3D.new()
			wheel.position = Vector3(x,0.25,z)
			wheel.wheel_radius = 0.35
			wheel.wheel_rest_length = 0.25
			wheel.suspension_travel = 0.25
			wheel.suspension_stiffness = 30.0
			wheel.suspension_max_force = 6000.0
			wheel.wheel_friction_slip = 3.0
			wheel.use_as_traction = z < 0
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
	var layer = CanvasLayer.new()
	add_child(layer)
	speed_label = Label.new()
	speed_label.position = Vector2(24,24)
	speed_label.add_theme_font_size_override("font_size",32)
	layer.add_child(speed_label)
	for spec in [["Sol",Vector2(85,620)],["Sağ",Vector2(220,620)],["Gaz",Vector2(1190,490)],["Fren",Vector2(1190,620)]]:
		var button = TouchScreenButton.new()
		var rect = RectangleShape2D.new()
		rect.size = Vector2(110,85)
		button.shape = rect
		button.position = spec[1]
		var label = Label.new()
		label.text = spec[0]
		label.add_theme_font_size_override("font_size",28)
		label.position = Vector2(-35,-15)
		button.add_child(label)
		layer.add_child(button)
		var key = spec[0]
		button.pressed.connect(func(): held[key] = true)
		button.released.connect(func(): held[key] = false)
func _physics_process(delta):
	var gas = Input.is_physical_key_pressed(KEY_W) or held.get("Gaz",false)
	var stop = Input.is_physical_key_pressed(KEY_S) or held.get("Fren",false)
	var left = Input.is_physical_key_pressed(KEY_A) or held.get("Sol",false)
	var right = Input.is_physical_key_pressed(KEY_D) or held.get("Sağ",false)
	var speed = linear_velocity.length()
	speed_label.text = "%d km/sa" % roundi(speed*3.6)
	engine_force = 650.0 if gas and not stop and speed < 28.0 else 0.0
	if stop and not gas and speed < 0.7:
		engine_force = -250.0
	brake = 100.0 if stop and engine_force >= 0.0 else 0.0
	steering = move_toward(steering,(float(left)-float(right))*lerpf(0.45,0.12,clampf(linear_velocity.length()/25.0,0.0,1.0)),delta*2)
