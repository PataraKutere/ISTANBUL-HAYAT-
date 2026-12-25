extends Node3D
var grid = []
var n = 0
var west = -0.01
var east = 0.01
var south = -0.007
var north = 0.007
const X = 111320.0 * 0.754927
const Z = 111320.0
func load_grid():
	var f = FileAccess.open("res://data/elevation.json",FileAccess.READ)
	if f == null: return false
	var d = JSON.parse_string(f.get_as_text())
	n = int(d.size)
	grid = d.elevation
	var b = d.get("bounds",[40.974,29.154,40.988,29.174])
	south = float(b[0])-40.981
	west = float(b[1])-29.164
	north = float(b[2])-40.981
	east = float(b[3])-29.164
	return n > 1 and grid.size() == n*n and east > west and north > south
func height(x:float,z:float)->float:
	if n < 2: return 0.0
	var u = clampf((x/X-west)/(east-west),0,1)*(n-1)
	var v = clampf((-z/Z-south)/(north-south),0,1)*(n-1)
	var i = mini(int(u),n-2)
	var j = mini(int(v),n-2)
	var a = float(grid[j*n+i])
	var b = float(grid[j*n+i+1])
	var c = float(grid[(j+1)*n+i+1])
	var d = float(grid[(j+1)*n+i])
	var fx = u-i
	var fy = v-j
	if fx >= fy: return a+(b-a)*fx+(c-b)*fy
	return a+(d-a)*fy+(c-d)*fx
var patches = {}
var streamed_key = Vector2i(99999,99999)
func build():
	build_patch(0,0,n-1,n-1)
func stream_around(x:float,z:float):
	var key = Vector2i(floori(x/128.0),floori(z/128.0))
	if key == streamed_key: return
	streamed_key = key
	for old in patches.keys():
		if absi(old.x-key.x)>3 or absi(old.y-key.y)>3:
			patches[old].queue_free()
			patches.erase(old)
	var bounds = {}
	for j in range(n-1):
		for i in range(n-1):
			var px = ((i+0.5)/(n-1)*(east-west)+west)*X
			var pz = (-south-(j+0.5)/(n-1)*(north-south))*Z
			var k = Vector2i(floori(px/128.0),floori(pz/128.0))
			if absi(k.x-key.x)>2 or absi(k.y-key.y)>2 or patches.has(k): continue
			var cell = Rect2i(i,j,1,1)
			bounds[k] = bounds[k].merge(cell) if bounds.has(k) else cell
	for k in bounds:
		var rect: Rect2i = bounds[k]
		patches[k] = build_patch(rect.position.x,rect.position.y,rect.end.x,rect.end.y)
func build_patch(i0:int,j0:int,i1:int,j1:int):
	var m = SurfaceTool.new()
	m.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(j0,j1):
		for i in range(i0,i1):
			for p in [Vector2(i,j),Vector2(i+1,j+1),Vector2(i+1,j),Vector2(i,j),Vector2(i,j+1),Vector2(i+1,j+1)]:
				var x = (p.x/(n-1)*(east-west)+west)*X
				var z = (-south-p.y/(n-1)*(north-south))*Z
				m.add_vertex(Vector3(x,height(x,z),z))
	m.generate_normals()
	var instance = MeshInstance3D.new()
	instance.mesh = m.commit()
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.31,0.39,0.23)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = mat
	add_child(instance)
	instance.create_trimesh_collision()
	var body = instance.get_child(0)
	var collision = body.get_child(0)
	collision.shape.backface_collision = true
	return instance
