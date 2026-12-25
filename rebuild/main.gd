extends Node3D
var player: CharacterBody3D
var camera: Camera3D
var direction := Vector2.ZERO
var buttons := {}
func _ready():
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55,-30,0)
	add_child(light)
	var ground := StaticBody3D.new()
	add_child(ground)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(100,1,100)
	collision.shape = shape
	ground.add_child(collision)
	ground.position.y = -0.5
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh.mesh = box
	ground.add_child(mesh)
	player = CharacterBody3D.new()
	add_child(player)
	player.position.y = 1
	var collider := CollisionShape3D.new()
	collider.shape = CapsuleShape3D.new()
	player.add_child(collider)
	var marker := MeshInstance3D.new()
	marker.mesh = CapsuleMesh.new()
	player.add_child(marker)
	camera = Camera3D.new()
	add_child(camera)
	camera.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	for item in [["↑",Vector2(0,-1),Vector2(90,450)],["↓",Vector2(0,1),Vector2(90,590)],["←",Vector2(-1,0),Vector2(20,520)],["→",Vector2(1,0),Vector2(160,520)]]:
		var b := Button.new()
		b.text = item[0]
		b.position = item[2]
		b.size = Vector2(65,65)
		ui.add_child(b)
		var d: Vector2 = item[1]
		b.button_down.connect(func(): buttons[d] = true)
		b.button_up.connect(func(): buttons.erase(d))
func _physics_process(delta):
	direction = Vector2.ZERO
	for d in buttons:
		direction += d
	direction += Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	direction = direction.limit_length()
	player.velocity.x = direction.x * 5
	player.velocity.z = direction.y * 5
	player.velocity.y -= 9.8 * delta
	player.move_and_slide()
	camera.position = player.position + Vector3(0,5,8)
	camera.look_at(player.position)
