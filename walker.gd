extends CharacterBody3D
var held = {}
var visual: Node3D
var animation: AnimationPlayer
var clip: String = ""
var controls: CanvasLayer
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
	for spec in [["Sol","◀",0,1],["Sağ","▶",2,1],["İleri","▲",1,0],["Geri","▼",1,2]]:
		var button = TouchScreenButton.new()
		var shape = RectangleShape2D.new()
		shape.size = Vector2(62,62)
		button.shape = shape
		var label = Label.new()
		label.text = spec[1]
		label.position = Vector2(-30,-30)
		label.size = Vector2(60,60)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",32)
		button.add_child(label)
		controls.add_child(button)
		var key = spec[0]
		button.pressed.connect(func(): held[key] = true)
		button.released.connect(func(): held[key] = false)
		var layout = func():
			var h = get_viewport().get_visible_rect().size.y
			button.position = Vector2(45+spec[2]*70,h-185+spec[3]*70)
		get_viewport().size_changed.connect(layout)
		layout.call()
func _physics_process(delta):
	var x = float(Input.is_physical_key_pressed(KEY_D) or held.get("Sağ",false))-float(Input.is_physical_key_pressed(KEY_A) or held.get("Sol",false))
	var z = float(Input.is_physical_key_pressed(KEY_W) or held.get("İleri",false))-float(Input.is_physical_key_pressed(KEY_S) or held.get("Geri",false))
	var camera = get_viewport().get_camera_3d()
	var forward = -camera.global_transform.basis.z if camera else Vector3.FORWARD
	forward.y = 0
	forward = forward.normalized()
	var direction = (forward*z+forward.cross(Vector3.UP)*x).limit_length()
	velocity.x = direction.x*3.5
	velocity.z = direction.z*3.5
	velocity.y = -0.5 if is_on_floor() else velocity.y-9.8*delta
	move_and_slide()
	if direction.length()>0.1:
		rotation.y = atan2(direction.x,direction.z)
		if animation and not clip.is_empty() and not animation.is_playing(): animation.play(clip)
	elif animation:
		animation.pause()
