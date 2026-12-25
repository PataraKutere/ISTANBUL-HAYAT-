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
	# Prefer explicitly named front lamps or bumper over guessing from dimensions.
	var markers: Array[Node3D] = []
	front_markers(model,markers)
	if not markers.is_empty():
		var front = Vector3.ZERO
		for marker in markers:
			front += model.to_local(marker.global_position)
		front /= markers.size()
		if (model.transform.basis*(front-b.get_center())).z < -0.05:
			model.rotation.y += PI
	var rotated = model.transform*b
	var factor = length/maxf(rotated.size.z,0.01)
	model.scale = Vector3.ONE*factor
	rotated = model.transform*b
	model.position += Vector3(-rotated.get_center().x,bottom-rotated.position.y,-rotated.get_center().z)

static func front_markers(node: Node3D, result: Array[Node3D]):
	var label = String(node.name).to_lower().replace("_","").replace("-","")
	if "headlight" in label or "frontbumper" in label or "frontlamp" in label or label in ["wheelfl","wheelfr","steerfl","steerfr"]:
		result.append(node)
	for child in node.get_children():
		if child is Node3D:
			front_markers(child,result)
