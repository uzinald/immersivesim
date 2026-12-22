extends RefCounted
## Builds June's skirt around her body. At 0% weight it follows the outline of the
## exported skirt; at 100% the belly has pushed the waist down and it hugs her.
## Bones and the "Thin" shape come from the body, so the two move together.

const CENTER := Vector2(0.0, -0.08) # x, z of the axis the skirt wraps
const LOW := 0.80
const STEP := 0.01
const LEVELS := 46
const AROUND := 96
const DOWN := 20
const GAP := 0.009
# Fitted weights, linear in between. The last is the base mesh.
const KEYS := ["Thin", "W25", "W50", "W75"]
const PLEATS := 24
# Waist and hem heights at 100% weight. Only the middle of the front is pushed
# right down under the belly; the sides stay up on the hips.
const WAIST_FRONT := 0.945
const WAIST_SIDE := 1.13
const WAIST_BACK := 1.15
const HEM_FRONT := 0.84
const HEM_SIDE := 0.885


## Returns [surface arrays, blend shape arrays]; the shapes are named KEYS.
static func build(skirt: MeshInstance3D, body: MeshInstance3D) -> Array:
	var skin := body.mesh as ArrayMesh
	var heavy := skin.surface_get_arrays(0)
	var thin: Array = skin.surface_get_blend_shape_arrays(0)[0]
	var old: Array = (skirt.mesh as ArrayMesh).surface_get_blend_shape_arrays(0)[0]
	var index: PackedInt32Array = heavy[Mesh.ARRAY_INDEX]
	var arm := _arm_vertices(body, heavy)
	var flare := _radii(old[Mesh.ARRAY_VERTEX],
		(skirt.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_INDEX], PackedByteArray())
	var edges := _edges(old[Mesh.ARRAY_VERTEX])

	# One ring mesh per key, then the base at 100%.
	var points: Array[PackedVector3Array] = []
	var uvs := PackedVector2Array()
	for key in KEYS.size() + 1:
		var w := float(key) / KEYS.size()
		var shaped := PackedVector3Array()
		for n in heavy[Mesh.ARRAY_VERTEX].size():
			shaped.append((thin[Mesh.ARRAY_VERTEX][n] as Vector3).lerp(heavy[Mesh.ARRAY_VERTEX][n], w))
		var hug := _radii(shaped, index, arm)
		var ring := PackedVector3Array()
		for j in DOWN + 1:
			var v := float(j) / DOWN
			for i in AROUND + 1:
				var turn := TAU * (i % AROUND) / AROUND
				var face := cos(turn)
				var out := Vector2(sin(turn), face)
				var waist := lerpf(WAIST_SIDE, WAIST_FRONT, face * face) if face > 0.0 \
					else lerpf(WAIST_SIDE, WAIST_BACK, -face)
				var edge := _edge(edges, turn).lerp(
					Vector2(waist, lerpf(HEM_SIDE, HEM_FRONT, maxf(face, 0.0))), w)
				var y := lerpf(edge.x, edge.y, v)
				var close := _sample(hug, i, y) + GAP
				# Leave room where the fitted rows bridge the fold below the belly.
				close += 0.018 * smoothstep(0.0, 0.5, w) * smoothstep(0.45, 0.95, face) \
					* smoothstep(0.83, 0.93, y) * (1.0 - smoothstep(0.95, 1.02, y))
				var reach := lerpf(close, maxf(close, _sample(flare, i, y)),
					smoothstep(0.0, 0.45, v) * (1.0 - w))
				var flat := CENTER + out * (reach + 0.005 * v * absf(sin(turn * PLEATS * 0.5)))
				ring.append(Vector3(flat.x, y, flat.y))
				if key == 0:
					uvs.append(Vector2(float(i) / AROUND, v))
		points.append(ring)

	var indices := PackedInt32Array()
	for j in DOWN:
		for i in AROUND:
			var a := j * (AROUND + 1) + i
			var c := a + AROUND + 1
			indices.append_array([a, a + 1, c, a + 1, c + 1, c])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var shapes := []
	for key in KEYS.size():
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		_surface(shape, points[key])
		shapes.append(shape)
	_surface(arrays, points[KEYS.size()])
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_weigh(arrays, [points[KEYS.size()], points[0]], heavy, thin[Mesh.ARRAY_VERTEX], arm)
	skirt.skin = body.skin
	skirt.skeleton = body.skeleton
	var material := skirt.material_override as ShaderMaterial
	material.set_shader_parameter("diffuse_map", _cloth())
	material.set_shader_parameter("detail_map", null)
	return [arrays, shapes]


# Hands rest beside the hips, so the skirt must not fit or follow them.
static func _arm_vertices(body: MeshInstance3D, skin: Array) -> PackedByteArray:
	var skeleton: Skeleton3D = body.get_node(body.skeleton)
	var limb := []
	for i in body.skin.get_bind_count():
		var name := String(body.skin.get_bind_name(i))
		if name.is_empty():
			name = skeleton.get_bone_name(body.skin.get_bind_bone(i))
		name = name.to_lower()
		limb.append(name.contains("arm") or name.contains("hand") or name.contains("finger")
			or name.contains("thumb") or name.contains("wrist") or name.contains("elbow"))
	var found := PackedByteArray()
	found.resize(skin[Mesh.ARRAY_VERTEX].size())
	var count: int = skin[Mesh.ARRAY_BONES].size() / found.size()
	for n in found.size():
		var share := 0.0
		for k in count:
			if limb[skin[Mesh.ARRAY_BONES][n*count + k]]:
				share += skin[Mesh.ARRAY_WEIGHTS][n*count + k]
		found[n] = 1 if share > 0.2 else 0
	return found


static func _surface(arrays: Array, points: PackedVector3Array) -> void:
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var row := AROUND + 1
	for j in DOWN + 1:
		for i in row:
			var across := points[j*row + (i + 1) % AROUND] - points[j*row + (i + AROUND - 1) % AROUND]
			var down := points[mini(j + 1, DOWN)*row + i] - points[maxi(j - 1, 0)*row + i]
			normals.append(down.cross(across).normalized())
			var along := across.normalized()
			tangents.append_array([along.x, along.y, along.z, 1.0])
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents


# Outer radius per height and direction: a hull of each slice, so the cloth
# bridges the thighs and never dips into a crease.
static func _radii(points: PackedVector3Array, index: PackedInt32Array,
		arm: PackedByteArray) -> Array:
	var slices := []
	for k in LEVELS:
		slices.append(PackedVector2Array())
	for t in range(0, index.size(), 3):
		var corners := [points[index[t]], points[index[t+1]], points[index[t+2]]]
		var low := minf(corners[0].y, minf(corners[1].y, corners[2].y))
		var high := maxf(corners[0].y, maxf(corners[1].y, corners[2].y))
		if high < LOW or low > LOW + STEP*LEVELS or (not arm.is_empty() and arm[index[t]]):
			continue
		for k in range(maxi(ceili((low - LOW) / STEP), 0), mini(floori((high - LOW) / STEP) + 1, LEVELS)):
			var y := LOW + STEP*k
			for e in 3:
				var a: Vector3 = corners[e]
				var b: Vector3 = corners[(e + 1) % 3]
				if (a.y - y) * (b.y - y) < 0.0:
					var cut := a.lerp(b, (y - a.y) / (b.y - a.y))
					slices[k].append(Vector2(cut.x, cut.z))
	var table := []
	for k in LEVELS:
		var radius := PackedFloat32Array()
		radius.resize(AROUND)
		if slices[k].size() > 2:
			var hull := Geometry2D.convex_hull(slices[k])
			for i in AROUND:
				var turn := TAU * i / AROUND
				var far := CENTER + Vector2(sin(turn), cos(turn))
				for e in hull.size() - 1:
					var hit = Geometry2D.segment_intersects_segment(CENTER, far, hull[e], hull[e+1])
					if hit != null:
						radius[i] = maxf(radius[i], CENTER.distance_to(hit))
		table.append(radius)
	return table


static func _sample(table: Array, i: int, y: float) -> float:
	var at := clampf((y - LOW) / STEP, 0.0, LEVELS - 1.001)
	var k := int(at)
	var a: float = table[k][i % AROUND]
	var b: float = table[k+1][i % AROUND]
	if a == 0.0 or b == 0.0:
		return maxf(a, b)
	return lerpf(a, b, at - k)


# Top and bottom of the exported skirt in 16 directions.
static func _edges(points: PackedVector3Array) -> PackedVector2Array:
	var found := PackedVector2Array()
	found.resize(16)
	found.fill(Vector2(0.0, 9.0))
	for p in points:
		var i := posmod(roundi(atan2(p.x - CENTER.x, p.z - CENTER.y) / TAU * 16.0), 16)
		found[i] = Vector2(maxf(found[i].x, p.y), minf(found[i].y, p.y))
	return found


static func _edge(edges: PackedVector2Array, turn: float) -> Vector2:
	var at := turn / TAU * 16.0
	var i := int(at)
	var smooth := func(n: int) -> Vector2:
		return (edges[posmod(n - 1, 16)] + edges[posmod(n, 16)]*2.0 + edges[posmod(n + 1, 16)]) / 4.0
	return smooth.call(i).lerp(smooth.call(i + 1), at - i)


# Bone weights from the nearest skin at both weights. Between the legs, mix both
# sides so the cloth stretches instead of tearing when they part.
static func _weigh(arrays: Array, points: Array, skin: Array, thin: PackedVector3Array,
		arm: PackedByteArray) -> void:
	var sets := [skin[Mesh.ARRAY_VERTEX], thin]
	var cells := [_cells(sets[0], arm), _cells(sets[1], arm)]
	var count: int = skin[Mesh.ARRAY_BONES].size() / sets[0].size()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for n in points[0].size():
		var mix := {}
		for s in 2:
			var p: Vector3 = points[s][n]
			var lookups := [[p, 0.5]]
			if absf(p.x) < 0.07 and p.y < 0.92:
				var right := (p.x + 0.07) / 0.14
				lookups = [[Vector3(0.07, p.y, p.z), 0.5*right],
					[Vector3(-0.07, p.y, p.z), 0.5*(1.0 - right)]]
			for look in lookups:
				var best := _nearest(cells[s], sets[s], look[0])
				for k in count:
					var bone: int = skin[Mesh.ARRAY_BONES][best*count + k]
					mix[bone] = mix.get(bone, 0.0) + skin[Mesh.ARRAY_WEIGHTS][best*count + k]*look[1]
		var order := mix.keys()
		order.sort_custom(func(a: int, b: int) -> bool: return mix[a] > mix[b])
		var total := 0.0
		for k in mini(count, order.size()):
			total += mix[order[k]]
		for k in count:
			bones.append(order[k] if k < order.size() else 0)
			weights.append(mix[order[k]] / total if k < order.size() else 0.0)
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights


static func _cells(points: PackedVector3Array, arm: PackedByteArray) -> Dictionary:
	var cells := {}
	for i in points.size():
		if points[i].y > 0.7 and points[i].y < 1.35 and not arm[i]:
			var key := Vector3i((points[i] / 0.03).floor())
			if not cells.has(key):
				cells[key] = []
			cells[key].append(i)
	return cells


static func _nearest(cells: Dictionary, points: PackedVector3Array, p: Vector3) -> int:
	var at := Vector3i((p / 0.03).floor())
	var best := -1
	var closest := INF
	# Widen the search until something is found, then one ring more.
	var last := 12
	var ring := 0
	while ring <= last:
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				for z in range(-ring, ring + 1):
					if maxi(absi(x), maxi(absi(y), absi(z))) != ring:
						continue
					for n: int in cells.get(at + Vector3i(x, y, z), []):
						var gap := p.distance_squared_to(points[n])
						if gap < closest:
							closest = gap
							best = n
		if best >= 0:
			last = mini(last, ring + 1)
		ring += 1
	return maxi(best, 0)


# Grey pleats with two dark stripes above the hem, like the exported skirt.
static func _cloth() -> ImageTexture:
	var image := Image.create_empty(512, 128, false, Image.FORMAT_RGB8)
	for x in 512:
		var fold := fposmod(x * PLEATS / 512.0, 1.0)
		for y in 128:
			var v := y / 127.0
			var color := Color(0.36, 0.37, 0.41).darkened(0.22*fold*smoothstep(0.1, 0.35, v))
			if v < 0.09:
				color = Color(0.27, 0.28, 0.32)
			elif (v > 0.75 and v < 0.81) or (v > 0.87 and v < 0.93):
				color = Color(0.07, 0.07, 0.09)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
