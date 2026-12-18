extends RefCounted
## Skeleton in the same rest space as the skin. UV stores bone family and age
## (the gradual darkening of the posterior ribs and the caudal rays).
const N := 16
var points := PackedVector3Array()
var normals := PackedVector3Array()
var marks := PackedVector2Array()
var indices := PackedInt32Array()

func _ring(center: Vector3, u: Vector3, v: Vector3, mark: Vector2, first: bool) -> void:
	var start := points.size()
	for i in N:
		var a := TAU*i/N
		var delta := cos(a)*u + sin(a)*v
		var p := center + delta
		if mark.x == 1:
			var x := (p.x+9)/4.4
			var y := (p.y-5+x*0.7)/2.15
			p.z *= 1.0 - 0.48*exp(-x*x-y*y)
		points.append(p)
		normals.append((cos(a)*u/u.length_squared()+sin(a)*v/v.length_squared()).normalized())
		marks.append(mark)
		if not first:
			var k := start+i
			var m := start+(i+1)%N
			indices.append_array(PackedInt32Array([k-N,k,m,m,m-N,k-N]))

func _caps(start: int) -> void:
	var end := points.size()-N
	for j in range(1,N-1):
		indices.append_array(PackedInt32Array([start,start+j,start+j+1,end,end+j+1,end+j]))

# Parallel-transport the section to avoid twisting at the rib heads.
func _bone(path: Array, age := 0.0, family := 2) -> void:
	var start := points.size()
	var u := Vector3.ZERO
	for i in path.size():
		var d: Vector4 = path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]
		var axis := Vector3(d.x,d.y,d.z).normalized()
		if i == 0:
			u = Vector3.UP if absf(axis.y)<0.9 else Vector3.RIGHT
		u = u.slide(axis).normalized()
		var p: Vector4 = path[i]
		_ring(Vector3(p.x,p.y,p.z),u*p.w,axis.cross(u)*p.w,Vector2(family,age),i==0)
	_caps(start)

func _skull() -> void:
	# Stepped premaxilla, rising frontal shield, temple and occipital condyle.
	for s in [Vector4(-41,-2,-5,2),Vector4(-38,2,-6,6),Vector4(-35,5,-5,8),
			Vector4(-32,11,-3,9),Vector4(-28,16,-1,10),Vector4(-24,20,0,11),
			Vector4(-20,20.2,0,12),Vector4(-16,19,-1,12),Vector4(-12,17,-2,12),
			Vector4(-10,16,-2,11.5),Vector4(-8,15,-1,11.5),Vector4(-6,13,0,10),
			Vector4(-4,9,2,8),Vector4(-2,8,4,4)]:
		_ring(Vector3(s.x,(s.y+s.z)*0.5,0),Vector3.UP*(s.y-s.z)*0.5,Vector3.BACK*s.w,Vector2(1,0),points.is_empty())
	_caps(0)
	for side in [-1,1]:
		_bone([Vector4(-24,1,side*4,0.7),Vector4(-18,0,side*7,1.1),
			Vector4(-11,-2,side*9,1.6),Vector4(-6,0,side*9,2),Vector4(-3,5,side*6,1.4)],0.4)
		_bone([Vector4(-17,6,side*10,0.6),Vector4(-12,8,side*11,1.5),
			Vector4(-8,8,side*11,1.2),Vector4(-5,6,side*9,0.6)],0.15)

func _ribs() -> void:
	for i in 7:
		var t := i/6.0
		var x := 0.5+5.05*i
		var y := 8.3-7*t
		var beam := 11.5-8*t
		for side in [-1,1]:
			var z: float = side*beam
			_bone([Vector4(x-2,y,0,1.25-t*0.7),Vector4(x,y,z*0.64,2.1-t),
				Vector4(x+1,y-2,z*0.88,2-t),Vector4(x+0.8,y-5+t,z,1.8-t),
				Vector4(x-1,y-10+4*t,z*0.75,1.45-0.75*t),Vector4(x-2,y-13.5+6*t,z*0.43,0.48-0.22*t)],t)
	# Individually flared centra and neural spines.
	var line := [Vector3(-4,6,0),Vector3(1,6,0),Vector3(6,5,0),Vector3(11,3,0),
		Vector3(16,2,0),Vector3(21,1,0),Vector3(26,0,0),Vector3(31,0,0),
		Vector3(35,0.2,0),Vector3(39,1.5,0),Vector3(43,4,0),Vector3(46,7,0),Vector3(48,10,0)]
	for i in line.size()-1:
		var path := []
		var rad := 2.1-0.11*i
		for fraction in [0.0,0.45,0.98]:
			var p: Vector3 = line[i].lerp(line[i+1],fraction)
			path.append(Vector4(p.x,p.y,p.z,rad*(0.67 if fraction==0.45 else 1.0)))
		_bone(path,0.38+i*0.053)
	for side in [-1,1]:
		var start := Vector4(46,6,0,1.0)
		if side == 1:
			_bone([start,Vector4(49,13,4,2.0),Vector4(50,21,8,1.9),Vector4(50,31,12,0.4)],0.84)
		else:
			_bone([start,Vector4(52,12,-4,2.2),Vector4(59,15,-8,1.6),Vector4(68,24,-12,0.4)],0.92)

func build(jaw: bool) -> ArrayMesh:
	if jaw:
		for side in [-1,1]:
			_bone([Vector4(-35,-9,0,0.65),Vector4(-31,-8,side*6,1.15),
				Vector4(-24,-6,side*10,1),Vector4(-17,-4,side*12,1.1),
				Vector4(-10,-5,side*12,1.4),Vector4(-5,-4,side*10,1.7),
				Vector4(-2,-1,side*8,2.0)],0.22,3)
	else:
		_skull()
		_ribs()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = marks
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
