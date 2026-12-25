extends RefCounted
static func bounds(node: Node3D, root: Node3D) -> AABB:
	var result = AABB()
	var found = false
	if node is MeshInstance3D and node.mesh != null:
		result = (root.global_transform.affine_inverse()*node.global_transform)*node.get_aabb()
		found = true
	for child in node.get_children():
		if child is Node3D:
			var b = bounds(child,root)
			if b.has_volume():
				result = result.merge(b) if found else b
				found = true
	return result
static func fit(model: Node3D, length: float, bottom: float):
	var b = bounds(model,model)
	if not b.has_volume(): return
	if b.size.x > b.size.z:
		model.rotation.y = PI/2
	var rotated = model.transform*b
	var factor = length/maxf(rotated.size.z,0.01)
	model.scale = Vector3.ONE*factor
	rotated = model.transform*b
	model.position += Vector3(-rotated.get_center().x,bottom-rotated.position.y,-rotated.get_center().z)
