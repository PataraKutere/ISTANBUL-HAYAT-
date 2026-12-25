# SPDX-License-Identifier: CC0-1.0
extends Node3D
func part(mesh:Mesh, pos:Vector3, color:Color):
	var v = MeshInstance3D.new()
	v.mesh = mesh
	v.position = pos
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	v.material_override = mat
	add_child(v)
	return v
func box(size:Vector3,pos:Vector3,color:Color):
	var m = BoxMesh.new()
	m.size = size
	return part(m,pos,color)
func _ready():
	var model_path = "res://assets/vehicles/suv_traffic.glb" if get_instance_id()%2 == 0 else "res://assets/vehicles/sedan_traffic.glb"
	if ResourceLoader.exists(model_path):
		var model = load(model_path).instantiate()
		add_child(model)
		preload("res://assets/vehicle_fit.gd").fit(model,4.0,-0.8)
		return
	rotation.y = PI
	var paint = Color(0.18,0.32,0.52)
	box(Vector3(1.72,0.58,3.85),Vector3(0,-0.12,0),paint)
	box(Vector3(1.45,0.56,1.85),Vector3(0,0.43,0.15),Color(0.09,0.15,0.19))
	box(Vector3(1.49,0.09,1.8),Vector3(0,0.75,0.15),paint)
	for x in [-0.87,0.87]:
		for z in [-1.2,1.2]:
			var wheel = CylinderMesh.new()
			wheel.top_radius = 0.32
			wheel.bottom_radius = 0.32
			wheel.height = 0.21
			var v = part(wheel,Vector3(x,-0.46,z),Color(0.035,0.035,0.04))
			v.rotation.z = PI/2
	for x in [-0.6,0.6]:
		box(Vector3(0.38,0.16,0.06),Vector3(x,0.03,-1.94),Color(0.95,0.95,0.8))
		box(Vector3(0.38,0.16,0.06),Vector3(x,0.03,1.94),Color(0.8,0.03,0.02))
