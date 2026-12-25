extends CharacterBody3D
var held = {}
var stick = Vector2.ZERO
var touch_id = -1
var stick_origin = Vector2.ZERO
var visual: Node3D
var animation: AnimationPlayer
var clip: String = ""
var controls: CanvasLayer
var joystick_right = false
var joystick_radius = 70.0
func _ready():
	var collider = CollisionShape3D.new()
	var capsule = CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	collider.shape = capsule
	collider.position.y = 0.85
	add_child(collider)
	var path = "res://assets/people/pedestrian.glb"
	if ResourceLoader.exists(path):
		visual = load(path).instantiate()
		add_child(visual)
		var players = visual.find_children("*","AnimationPlayer",true,false)
		if not players.is_empty():
			animation = players[0]
			for name in animation.get_animation_list():
				if name != "RESET":
					clip = name
					animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
					break
	controls = CanvasLayer.new()
	add_child(controls)
	var ring = Panel.new()
	var settings = ConfigFile.new()
	settings.load("user://settings.cfg")
	joystick_right = bool(settings.get_value("hud","joystick_right",false))
	joystick_radius = 85.0 if bool(settings.get_value("hud","large_controls",false)) else 70.0
	ring.size = Vector2.ONE*joystick_radius*2.0
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1,0.1,0.1,0.35)
	style.set_corner_radius_all(int(joystick_radius))
	ring.add_theme_stylebox_override("panel",style)
	controls.add_child(ring)
	var layout = func():
		var screen = get_viewport().get_visible_rect().size
		ring.position = Vector2(screen.x-ring.size.x-24 if joystick_right else 24,screen.y-ring.size.y-24)
	get_viewport().size_changed.connect(layout)
	layout.call()
func _physics_process(delta):
	var x = float(Input.is_physical_key_pressed(KEY_D) or held.get("Sağ",false))-float(Input.is_physical_key_pressed(KEY_A) or held.get("Sol",false))
	var z = float(Input.is_physical_key_pressed(KEY_W) or held.get("İleri",false))-float(Input.is_physical_key_pressed(KEY_S) or held.get("Geri",false))
	x = clampf(x+stick.x,-1,1)
	z = clampf(z-stick.y,-1,1)
	var camera = get_viewport().get_camera_3d()
	var forward = -camera.global_transform.basis.z if camera else Vector3.FORWARD
	forward.y = 0
	forward = forward.normalized()
	var direction = (forward*z+forward.cross(Vector3.UP)*x).limit_length()
	var target_speed = 3.5
	velocity.x = move_toward(velocity.x,direction.x*target_speed,delta*14.0)
	velocity.z = move_toward(velocity.z,direction.z*target_speed,delta*14.0)
	velocity.y = -0.5 if is_on_floor() else velocity.y-9.8*delta
	move_and_slide()
	if direction.length()>0.1:
		rotation.y = lerp_angle(rotation.y,atan2(direction.x,direction.z),minf(1.0,delta*12.0))
		if animation and not clip.is_empty() and not animation.is_playing(): animation.play(clip)
	elif animation:
		animation.pause()

func _input(event):
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1 and (event.position.x > get_viewport().get_visible_rect().size.x*0.6 if joystick_right else event.position.x < get_viewport().get_visible_rect().size.x*0.4) and event.position.y > get_viewport().get_visible_rect().size.y*0.55:
			touch_id = event.index
			stick_origin = event.position
			stick = Vector2.ZERO
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			stick = Vector2.ZERO
	elif event is InputEventScreenDrag and event.index == touch_id:
		stick = ((event.position-stick_origin)/joystick_radius).limit_length()
		if stick.length() < 0.12: stick = Vector2.ZERO
