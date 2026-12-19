extends RefCounted
## A single closed subdivision cage. Every point carries both ends of the
## jaw stroke. The cheek, palate, fin roots and caudal fan share vertices.

const N := 20
const M := 10
const ZERO := Vector4.ZERO
# x, upper lip, crown, beam. The last station is the rounded commissure.
const HEAD := [
	Vector4(-44,-6,-4,3), Vector4(-43.8,-6,1,6),
	Vector4(-41,-6,9,10), Vector4(-37,-5,18,13),
	Vector4(-31,-4,23.1,15), Vector4(-24,-2,25.6,17),
	Vector4(-19,0,26,17), Vector4(-14,1,25,16.5),
	Vector4(-11,0.5,24,16), Vector4(-9,0,23,15.7)]
const CHIN := [
	Vector4(-41,-5.5,-9,4), Vector4(-40,-5.6,-12,7),
	Vector4(-38,-5.8,-14,10), Vector4(-34,-4.7,-15,13),
	Vector4(-30,-3.6,-15,14), Vector4(-24,-1.8,-14,16),
	Vector4(-19,-0.6,-13,16.6), Vector4(-14,0.5,-12,16.5),
	Vector4(-11,0,-11,16), Vector4(-9,-0.5,-10.5,15.7)]
# x, dorsal, ventral, half beam. One rest unit per reference texel.
const BODY := [
	Vector4(-6,22,-10,15.3), Vector4(-3,21,-10,15),
	Vector4(0,19,-10,14), Vector4(4,17,-10,13),
	Vector4(8,14,-11,12), Vector4(12,12,-11,10),
	Vector4(16,10,-11,9), Vector4(20,9,-10,8),
	Vector4(24,8,-8,7), Vector4(28,6,-6,6),
	Vector4(32,5,-6,5), Vector4(36,5,-5,4),
	Vector4(40,6,-2,3.5), Vector4(43,8,1,3)]
# Living profile. Keep the cutaway cage in its original bone space.
const MELON := [
	Vector4(-45,-0.6,0.1,2), Vector4(-44.6,0,6,6),
	Vector4(-42.3,0.4,12.5,10), Vector4(-39,0,17.6,13.5),
	Vector4(-33,-2.6,24,17), Vector4(-27,-5.3,26.2,18.5),
	Vector4(-21,-6.95,26.6,18.8), Vector4(-15,-8.4,26.3,18),
	Vector4(-11,-9.2,25.3,17), Vector4(-8,-9.8,24,16)]
const MANDIBLE := [
	Vector4(-43.4,-7.2,-8,2), Vector4(-42.7,-7.5,-10.2,6),
	Vector4(-41,-7.6,-12.9,10), Vector4(-38,-7.4,-14.6,13),
	Vector4(-33,-7.3,-14.8,16), Vector4(-27,-8.3,-14.9,18),
	Vector4(-21,-9.9,-14.4,18.5), Vector4(-15,-10.5,-14.6,17.8),
	Vector4(-11,-10.1,-14.5,17), Vector4(-8,-9.9,-14.3,16)]
const STOCK := [
	Vector4(-4,22,-14,15.3), Vector4(-1,20,-13.8,15),
	Vector4(2,17.3,-13.6,14.6), Vector4(5,15,-12.7,14),
	Vector4(9,12,-12.4,12), Vector4(13,9,-12.3,10.5),
	Vector4(17,6.7,-12.1,9), Vector4(22,4.3,-11.6,8),
	Vector4(28,2.3,-10.4,6.6), Vector4(34,0.9,-9,5.4),
	Vector4(39,0.8,-7.8,4.3), Vector4(43,1.3,-6,3.6),
	Vector4(46,2.1,-4.3,3.2), Vector4(49,3.4,-2.6,2.9)]
const EYE := Vector2(-26.4,1.35)
const HINGE := Vector3(-8,-9,0)
const BITE := 1.12
const TEETH := 20
const WEB_STEPS := 16

var _living: bool
var _rest := PackedVector3Array()
var _open := PackedVector3Array()
# oral lining, flipper weight, throat weight, upper gum
var _mark := PackedVector4Array()
var _faces: Array[PackedInt32Array] = []

func _add(p: Vector3, q: Vector3, m := ZERO) -> int:
	_rest.append(p)
	_open.append(q)
	_mark.append(m)
	return _rest.size() - 1

func _quad(a: int,b: int,c: int,d: int) -> void:
	_faces.append(PackedInt32Array([a,b,c,d]))

func _bridge(a: PackedInt32Array, b: PackedInt32Array) -> void:
	for j in a.size() - 1:
		_quad(a[j], b[j], b[j+1], a[j+1])

func _jaw_open(p: Vector3) -> Vector3:
	# The lip opens around the corner of the mouth. Stretch the pouch
	# forward at the symphysis, keeping the back of the jaw in the cheek.
	var reach := smoothstep(0,35,HINGE.x-p.x)
	return HINGE + (p-HINGE).rotated(Vector3.BACK,BITE) + Vector3(-6,-1,0)*reach

func _arc(s: Vector4, lower: bool) -> PackedInt32Array:
	var row := PackedInt32Array()
	for j in N + 1:
		var a := PI * (float(j) / N - 0.5)
		var h := cos(a)
		var p := Vector3(s.x, lerpf(s.y,s.z,h), s.w * sin(a))
		var q := p
		var m := ZERO
		if lower:
			p.z = -p.z
			if _living:
				row.append(_add(p,_jaw_open(p),Vector4(0,0,1,0)))
				continue
			# The lip follows a 52 degree hinge. The pouch stretches progressively
			# less towards the keel and the posterior end of the mandible.
			var heel := smoothstep(-37.0,-8.0,s.x)
			var angle := deg_to_rad(52.0) * (1.0 - 0.31 * heel * h)
			q = (p + Vector3(2,0,0)).rotated(Vector3.BACK,angle) - Vector3(2,0,0)
			q.x += 0.55 * heel * h
			q.y -= (6.1 * h + 1.3) * heel + 1.7 * h * sin(PI * heel)
			q.z *= 1.0 + 0.18 * h
			p.y += 0.7*(1.0-h)
			m.z = 1.0
		else:
			# Full melon above a narrow, slightly overhanging lip.
			p.z *= 1.0 + 0.105 * h * h
			p.x -= 0.95 * h * (1.0-smoothstep(-44.0,-38.0,s.x))
			q = p
		row.append(_add(p,q,m))
	return row

func _lining(row: PackedInt32Array, roof: bool) -> PackedInt32Array:
	var inside := PackedInt32Array([row[N]])
	var angle := 0.0 if roof else (BITE if _living else deg_to_rad(52.0))
	for j in range(1,M):
		var f := float(j) / M
		var bow := sin(PI * f) * (2.5 if roof else -1.65)
		var p := _rest[row[N]].lerp(_rest[row[0]],f) + Vector3.UP * bow
		var q := _open[row[N]].lerp(_open[row[0]],f) + Vector3.UP.rotated(Vector3.BACK,angle) * bow
		inside.append(_add(p,q,Vector4(1,0,1 if _living and not roof else 0,1 if roof else 0)))
	inside.append(row[0])
	return inside

func _cap(ring: PackedInt32Array, tip: int) -> void:
	for j in ring.size():
		var k := (j+1) % ring.size()
		_faces.append(PackedInt32Array([tip,ring[j],ring[k]]))

# Extrude a hole with the winding of the replaced face.
func _join_loop(a: PackedInt32Array, b: PackedInt32Array) -> void:
	for j in a.size():
		var k := (j+1) % a.size()
		_quad(a[j],a[k],b[k],b[j])

func _head() -> PackedInt32Array:
	var up := PackedInt32Array()
	var down := PackedInt32Array()
	var roof := PackedInt32Array()
	var floor_row := PackedInt32Array()
	for i in HEAD.size():
		var top := _arc(MELON[i] if _living else HEAD[i],false)
		var jaw := _arc(MANDIBLE[i] if _living else CHIN[i],true)
		var r := _lining(top,true)
		var f := _lining(jaw,false)
		if i == 0:
			var nose := Vector3(-45.4,-0.25,0) if _living else Vector3(-44.4,-5,0)
			_cap(top + r.slice(1,M), _add(nose,nose))
			var chin_tip := Vector3(-43.8,-7.8,0) if _living else Vector3(-41.5,-7.5,0)
			var dropped := _jaw_open(chin_tip) if _living else Vector3(-20.4,-35.7,0)
			_cap(jaw + f.slice(1,M), _add(chin_tip,dropped,Vector4(0,0,1,0)))
		else:
			_bridge(up,top)
			_bridge(down,jaw)
			_bridge(floor_row,f)
			_bridge(roof,r)
		up = top
		down = jaw
		roof = r
		floor_row = f
	# One continuous, concave vault. Its lateral boundaries are the cheek webs.
	var prev := roof
	var cheek := PackedInt32Array()
	var far_side := PackedInt32Array()
	floor_row.reverse()
	for i in range(1,5):
		var t := float(i)/4.0
		var band := floor_row
		if i < 4:
			band = PackedInt32Array()
			for j in M + 1:
				var edge := absf(float(j)/M * 2.0 - 1.0)
				var p := _rest[roof[j]].lerp(_rest[floor_row[j]],t)
				var q := _open[roof[j]].lerp(_open[floor_row[j]],t)
				p.x += sin(PI*t) * (6.5 - 5.8 * edge)
				q.x += sin(PI*t) * (7.0 - 4.1 * edge)
				band.append(_add(p,q,Vector4(1.0 if j > 0 and j < M else 0.0,0,0,0)))
			cheek.append(band[0])
			far_side.insert(0,band[M])
		_bridge(prev,band)
		prev = band
	return up + cheek + down + far_side

const HALF := N + 4
const COUNT := 2 * HALF

func _body_ring(s: Vector4) -> PackedInt32Array:
	var row := PackedInt32Array()
	var center := (s.y + s.z) * 0.5
	for j in COUNT:
		var a := TAU * (j - N/2) / COUNT
		var p := Vector3(s.x, center + cos(a)*(s.y-center), s.w*sin(a))
		var q := p
		var throat := (1.0 - smoothstep(-8,21,s.x)) * (1.0-smoothstep(-0.9,0.3,cos(a)))
		# Follow the displaced keel around the hinge without folding the
		# first belly ring back over the last ring of the jaw.
		var keel := (1.0 - smoothstep(-9,29,s.x)) * smoothstep(-0.08,0.95,-cos(a))
		q.x += 2.9 * throat + 8.4 * keel
		q.y -= 7.25 * throat
		q.z *= 1.0 + 0.21 * throat
		var m := Vector4(0,0,throat,0)
		row.append(_add(p,q,m))
	return row

func _fin(rows: Array[PackedInt32Array], i: int, j: int, side: int) -> void:
	var loop := PackedInt32Array([rows[i][j],rows[i+1][j],rows[i+2][j],rows[i+2][j+1],
		rows[i+2][j+2],rows[i+1][j+2],rows[i][j+2],rows[i][j+1]])
	var center := _rest[rows[i+1][j+1]]
	var prev := loop
	for t in [0.06,0.19,0.38,0.59,0.79,0.93,1.0]:
		var ring := PackedInt32Array()
		var f := float(t)
		for k in 8:
			var a := (k - 1) * PI / 4.0
			var chord := sin(a)
			var depth := -cos(a)
			var p := center
			var weight := 0.0
			var bank := 0.0
			if _living and side == 0:
				# Two nested hooks at the nape, one swept dorsal and one caudal spur.
				var width := (4.6 if i == 4 else 3.7)*(1.0-f) + 0.05
				var rise := 9.0*f - 5.1*f*f
				var sweep := 10.0*f*f
				if i == 2:
					rise = 4.0*f - 1.0*f*f
					sweep = 4.9*f*f
				elif i == 4:
					rise = 14.0*f - 13.0*f*f
					sweep = 10.8*f*f
				elif i == 12:
					rise = 12.6*f
					sweep = 0.6*f + 2.2*pow(f,7)
					width *= 0.84
				p += Vector3(sweep+width*chord,rise-0.6*width*chord,depth*width*0.52)
			elif _living:
				var width := (5.0 + 2.0*sin(PI*f))*(1.0-pow(f,2.6)) + 0.08
				p += Vector3(-2.8*f+6.6*f*f+width*chord, -24.7*f+width*chord*0.22,
					side*(32*f+depth*(2.5-2.42*f)))
				bank = width*chord*sin(PI*f)
				weight = f
			elif side == 0:
				var high := 16.0 if i == 8 else (8.0 if i == 3 else 5.2)
				var width := 4.1 * pow(1.0-f,1.18) + 0.32
				p += Vector3((13 if i==8 else 6)*f*f*f+width*chord,high*f-1.4*f*f*f-0.35*width*chord,depth*(1.5*(1-f)+0.1))
			elif side == 2:
				var width := 4.0*(1-f)+0.1
				var sweep := 38.0 if i == 4 else 11.0
				var drop := 14.3 if i==4 else 6.0
				p += Vector3(sweep*pow(f,1.7)+width*chord,-drop*sin(f*1.83)-2.4*sin(PI*4*f)+width*chord*0.65,depth*width*0.45)
				weight = f*0.35
			else:
				var width := (5.5 + 1.2*sin(PI*f)) * (1.0-f*f) + 0.06
				var thick := side * depth * (1.45*(1.0-f)+0.05)
				p += Vector3(-5.0*sin(PI*f)+12*f*f+chord*width,-16*f-9*sin(PI*f)+0.3*chord*width-thick,side*(12*f-0.33*chord*width-0.78*thick))
				weight = f
			var q := p + (_open[rows[i+1][j+1]]-center) * (1.0-f)
			q.y -= 1.48*bank
			# Negative values carry the distance aft of the fin attachment.
			ring.append(_add(p,q,Vector4(0,weight,0,-maxf(0.0,p.x-center.x)*f)))
		_join_loop(prev,ring)
		prev = ring
	# Reuse the root patch centre for the sharp closed tip.
	var tip := rows[i+1][j+1]
	_rest[tip] = (_rest[prev[0]] + _rest[prev[4]]) * 0.5 + Vector3.RIGHT * 0.12
	_open[tip] = _rest[tip]
	_mark[tip] = _mark[prev[0]]
	_cap(prev,tip)

# The tail is the last cross-sections of the spine itself. As the caudal
# stock flattens the span fans out, then folds back to the trailing V.
func _fan(t: float, width: float, height: float, sweep: float) -> PackedInt32Array:
	var row := PackedInt32Array()
	for j in COUNT:
		var a := TAU * (j - N/2) / COUNT
		var s := sin(a)
		var edge := absf(s)
		if _living:
			# Interpolate the leading and trailing rails of each crescent.
			# The rays meet at both tips, with a deep notch between them.
			var f := clampf(t/14.0,0,1)
			var lead := Vector3(50,0.9,0)
			var trail := Vector3(60,8,0)
			if s > 0:
				lead += Vector3(-0.6*edge+18.6*edge*edge,29*edge,3*edge)
				trail += Vector3(8*pow(edge,3),22*edge,3*edge)
			else:
				lead += Vector3(31*edge,-14*edge+16*edge*edge,-3*edge)
				trail += Vector3(21*edge,-9*edge+4*edge*edge,-3*edge)
			var fan := lead.lerp(trail,f)
			var p := Vector3(50,1,0).lerp(fan,width/14.0)
			p += Vector3(-0.6,0.8,-0.6)*height*cos(a)
			row.append(_add(p,p))
			continue
		var bank := 0.93 * smoothstep(-3,5,t)
		var across := width * s
		var along := t + sweep * pow(edge,2.15) + maxf(t,0)*0.37*minf(edge*3,1) - 2.0*smoothstep(2,7,t)*maxf(0,1-edge*4)
		var lift := height * cos(a) + across * bank
		along += (2.2+absf(s)-minf(s,0)*3.4)*smoothstep(3,8,t)
		lift -= (2.0*s+0.9)*smoothstep(18,31,along)
		var p := Vector3(45,6,0) + Vector3(0.51,0.86,0)*along + Vector3(-0.86,0.51,0)*lift + Vector3.BACK*across
		row.append(_add(p,p))
	return row

func _torso() -> void:
	var rows: Array[PackedInt32Array] = [_head()]
	for s in (STOCK if _living else BODY):
		rows.append(_body_ring(s))
	var fins := [Vector3i(1,24,1), Vector3i(1,42,-1), Vector3i(0,9,0), Vector3i(3,9,0),
		Vector3i(5,9,0), Vector3i(8,9,0), Vector3i(4,33,2), Vector3i(7,33,2)]
	if _living:
		fins = [Vector3i(0,24,1),Vector3i(0,42,-1),Vector3i(0,9,0),
			Vector3i(2,9,0),Vector3i(4,9,0),Vector3i(12,9,0)]
	for i in rows.size()-1:
		for j in COUNT:
			var root := false
			for fin in fins:
				if i >= fin.x and i < fin.x+2 and j >= fin.y and j < fin.y+2:
					root = true
			if not root:
				var k := (j+1) % COUNT
				_quad(rows[i][j],rows[i+1][j],rows[i+1][k],rows[i][k])
	for fin in fins:
		_fin(rows,fin.x,fin.y,fin.z)
	var prev := rows.back() as PackedInt32Array
	var rails := [Vector4(0,2.8,2.3,0.6),Vector4(2.5,4.1,2.0,3.0),
			Vector4(5,9,1.7,8),Vector4(7,14,1.1,19.6),
			Vector4(10,14,0.65,16.0),Vector4(14,14,0.1,11)]
	if _living:
		rails = [Vector4(0,1.7,2.7,0),Vector4(0,5,2.3,0),Vector4(0,14,1.1,0),
			Vector4(3,14,0.85,0),Vector4(9,14,0.48,0),Vector4(14,14,0.12,0)]
	for params in rails:
		var ring := _fan(params.x,params.y,params.z,params.w)
		_join_loop(ring,prev)
		prev = ring
	# Close the thin trailing edge across matching port/starboard coordinates.
	for j in range(-2,N+2):
		var k := posmod(2*N+4-j,COUNT)
		var a := posmod(j,COUNT)
		var b := posmod(j+1,COUNT)
		var d := posmod(k-1,COUNT)
		if a == k:
			_faces.append(PackedInt32Array([prev[a],prev[d],prev[b]]))
		elif b == d:
			_faces.append(PackedInt32Array([prev[a],prev[k],prev[b]]))
		else:
			_quad(prev[a],prev[k],prev[d],prev[b])

func _average(ids: PackedInt32Array) -> int:
	var p := Vector3.ZERO
	var q := Vector3.ZERO
	var m := Vector4.ZERO
	for id in ids:
		p += _rest[id]
		q += _open[id]
		m += _mark[id]
	return _add(p/ids.size(),q/ids.size(),m/ids.size())

# Catmull-Clark with a single edge point for both incident faces. Validate
# the directed edges before splitting, including at the jaw and fin roots.
func _subdivide() -> void:
	var original := _rest.size()
	var around: Array[PackedInt32Array] = []
	around.resize(original)
	var edges := {}
	var centers := PackedInt32Array()
	for face in _faces:
		var center := _average(face)
		centers.append(center)
		for j in face.size():
			var a := face[j]
			var b := face[(j+1)%face.size()]
			around[a].append(b)
			around[a].append(center)
			var reverse := Vector2i(b,a)
			if edges.has(reverse):
				var point := _average(PackedInt32Array([a,b,edges[reverse],center]))
				edges[reverse] = point
				edges[Vector2i(a,b)] = point
			else:
				assert(not edges.has(Vector2i(a,b)), "repeated half-edge")
				edges[Vector2i(a,b)] = center
	var old := _faces
	_faces = []
	for i in old.size():
		var face := old[i]
		for j in face.size():
			var a := face[j]
			var b := face[(j+1)%face.size()]
			assert(edges.has(Vector2i(b,a)), "open edge")
			_quad(a,edges[Vector2i(a,b)],centers[i],edges[Vector2i(face[j-1],a)])
	var p := _rest.duplicate()
	var q := _open.duplicate()
	var m := _mark.duplicate()
	for i in original:
		var n := around[i].size() * 0.5
		if n == 0:
			continue
		_rest[i] = p[i] * (1.0 - 2.0/n)
		_open[i] = q[i] * (1.0 - 2.0/n)
		_mark[i] = m[i] * (1.0 - 2.0/n)
		for k in around[i]:
			_rest[i] += p[k] / (n*n)
			_open[i] += q[k] / (n*n)
			_mark[i] += m[k] / (n*n)

func _sculpt(points: PackedVector3Array) -> PackedVector3Array:
	for i in points.size():
		var p := points[i]
		if _living:
			if p.x < -20 and p.y > -5 and absf(p.z) > 13:
				var radius := (Vector2(p.x,p.y)-EYE).length()
				var rim := 0.24*exp(-pow((radius-3.1)/0.8,2))
				p.z += signf(p.z)*(rim-0.65*exp(-pow(radius/2.3,2)))
				points[i] = p
			continue
		if p.x < -23 or p.x > 11 or p.y < -2 or absf(p.z) < 10:
			continue
		var x := (p.x+9)/4.4
		var y := (p.y-5 + x*0.7)/2.15
		var brow := 1.65 * exp(-0.43*x*x - 1.35*pow(y-1.15+0.31*x*x,2))
		var pit := 1.52 * exp(-1.4*x*x - 2.3*y*y)
		var cheek := 0.6 * exp(-0.6*pow(x-0.9,2)-pow(y+1.0,2))
		p.z += signf(p.z) * (brow - pit - cheek) * smoothstep(10,15,absf(p.z))
		points[i] = p
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for face in _faces:
		var u := points[face[2]]-points[face[0]]
		var v := points[face[3]]-points[face[1]]
		var n := v.cross(u)
		for k in face:
			normals[k] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	return normals

# Extra oral surfaces share the shell's morph and hinge weights. UV.y is
# 1 for enamel, 2 for the recessed web behind it. UV.x remains fin sweep.
func _oral_point(p: Vector3, lower: float, kind: int, normal: Vector3, data: Array) -> int:
	var index := _add(p,p.lerp(_jaw_open(p),lower))
	data[Mesh.ARRAY_NORMAL].append(normal)
	data[Mesh.ARRAY_CUSTOM1].append(normal.rotated(Vector3.BACK,BITE*lower))
	data[Mesh.ARRAY_TEX_UV].append(Vector2(0,kind))
	data[Mesh.ARRAY_COLOR].append(Color(1,0,lower,0))
	return index

# Sample by arc length around the rounded snout, including the centre seam.
func _gum(profile: Array, side: int) -> PackedVector3Array:
	var rail := PackedVector3Array([Vector3(profile[0].x,profile[0].y,0)])
	for s in profile:
		rail.append(Vector3(s.x,s.y,side*(s.w-0.55)))
	return rail

func _lip(rail: PackedVector3Array, u: float) -> Vector3:
	var length := 0.0
	for i in rail.size()-1:
		length += rail[i].distance_to(rail[i+1])
	var left := length*u
	for i in rail.size()-1:
		var step := rail[i].distance_to(rail[i+1])
		if left <= step:
			return rail[i].lerp(rail[i+1],left/step)
		left -= step
	return rail[-1]

func _mouth(data: Array) -> void:
	for side in [-1,1]:
		var normal := Vector3.BACK*float(side)
		var gums := [_gum(MELON,side),_gum(MANDIBLE,side)]
		for i in TEETH+1:
			var roof := _lip(gums[0],i/float(TEETH))
			var floor_pt := _lip(gums[1],i/float(TEETH))
			for j in WEB_STEPS+1:
				var t := j/float(WEB_STEPS)
				var p := roof.lerp(floor_pt,t)
				var recess := sin(PI*t)
				p.y += 0.45-0.9*t
				p.z *= 1.0-0.34*recess
				p.x += lerpf(2.2,0.0,i/float(TEETH))*recess
				var k := _oral_point(p,t,2,normal,data)
				_open[k].x += 6.0*recess*(1.0-smoothstep(0,0.55,i/float(TEETH)))
				if i > 0 and j > 0:
					var prev := k-WEB_STEPS-1
					data[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([prev-1,prev,k,k,k-1,prev-1]))
		for row in 2:
			var rail: PackedVector3Array = gums[row]
			var inward := Vector3.UP if row else Vector3.DOWN
			for i in TEETH:
				var u := 0.018+0.94*(i+0.42+0.16*row)/TEETH
				var base := _lip(rail,u)
				var length := (1.15+0.10*sin(i*4.5+row))*(1.0-0.52*smoothstep(0.52,1.0,u))
				var tip := base+inward*length+Vector3(0.08+0.86*(1.0-smoothstep(0.0,0.29,u)),0,-0.23*side)
				var k := _oral_point(tip,row,1,normal,data)
				_open[k] += inward.rotated(Vector3.BACK,BITE*row)*(0.15+0.65*(1.0-smoothstep(0.0,0.35,u)))
				for offset in [-0.36,0.36]:
					_oral_point(_lip(rail,u+0.94*offset/TEETH)-inward*0.35,row,1,normal,data)
				_oral_point(base-inward*0.4-normal*0.6,row,1,normal,data)
				# Let the front teeth follow the outside of the rounded gum on opening.
				for tooth in range(k,k+4):
					_open[tooth].x -= 0.76*(1.0-smoothstep(0.0,0.38,u))
				data[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([k,k+1,k+2,k,k+2,k+3,k,k+3,k+1]))

func build(living := true) -> ArrayMesh:
	_living = living
	_torso()
	for i in 2:
		_subdivide()
	var normals := _sculpt(_rest)
	var opened := _sculpt(_open)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	var colors := PackedColorArray()
	var sweep := PackedVector2Array()
	var indices := PackedInt32Array()
	for m in _mark:
		colors.append(Color(m.x,m.y,m.z,maxf(0,m.w)))
		sweep.append(Vector2(maxf(0,-m.w),0))
	for f in _faces:
		indices.append_array(PackedInt32Array([f[0],f[1],f[2],f[0],f[2],f[3]]))
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_TEX_UV] = sweep
	data[Mesh.ARRAY_CUSTOM1] = opened
	data[Mesh.ARRAY_INDEX] = indices
	if _living:
		_mouth(data)
	data[Mesh.ARRAY_VERTEX] = _rest
	data[Mesh.ARRAY_CUSTOM0] = _open.to_byte_array().to_float32_array()
	data[Mesh.ARRAY_CUSTOM1] = data[Mesh.ARRAY_CUSTOM1].to_byte_array().to_float32_array()
	var mesh := ArrayMesh.new()
	var flags := (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},flags)
	return mesh
