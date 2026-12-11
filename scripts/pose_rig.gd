class_name PoseRig
extends Node3D
## Muñeco importado de Blender (assets/muneco.glb) posado por estados.
##
## Cada pose define, por hueso, su dirección (eje Y del hueso) y su eje de
## flexión (eje X). Codos y rodillas giran sobre el eje X del hueso padre, igual
## que las bisagras del ragdoll, así una pose es siempre anatómicamente válida.
## La silueta (cápsulas 2D en el plano XY del mundo) sirve para generar el
## agujero de la pared y para chequear si el muñeco entra.

const ARM_STATES: PackedStringArray = ["abajo", "cruz", "arriba", "codo", "jarra"]
const LEG_STATES: PackedStringArray = ["parado", "abierto", "agachado"]
const Z := Vector3(0, 0, 1)
const UP := Vector3(0, 1, 0)
const FOOT_DIR := Vector3(0, -0.255892, 0.966705)
const ANKLE_REST_Y := 0.075
const BLEND_SPEED := 14.0

# Radios de silueta (m), coherentes con las piezas modeladas en Blender.
const R_TORSO := 0.19
const R_HEAD := 0.12
const R_ARM := 0.055
const R_THIGH := 0.07
const R_SHIN := 0.06
const R_FOOT := 0.05

## [brazo izquierdo, brazo derecho, piernas]
var state: Array[int] = [0, 0, 0]
var skeleton: Skeleton3D
var bone := {}            # nombre -> índice
var order: Array[int] = []
var cur_q := {}           # índice -> Quaternion global (espacio del esqueleto)
var cur_h := 0.0
var target_q := {}
var target_h := 0.0
var model: Node3D

# Animaciones procedurales (se suman a la pose; no cambian la silueta)
var _t := 0.0
var _celebrate_t := -1.0
var _saved_state: Array[int] = []
var _drop_t := -1.0
const CELEBRATE_TIME := 0.75
const JUMP_HEIGHT := 0.45
const DROP_HEIGHT := 4.5


func _ready() -> void:
	model = preload("res://assets/muneco.glb").instantiate()
	model.name = "Modelo"
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in skeleton.get_bone_count():
		bone[skeleton.get_bone_name(i)] = i
	order = _hierarchy_order()
	set_state([0, 0, 0], true)


func _process(delta: float) -> void:
	_t += delta
	var t := 1.0 - exp(-BLEND_SPEED * delta)
	for i in order:
		cur_q[i] = (cur_q[i] as Quaternion).slerp(target_q[i], t)
	cur_h = lerpf(cur_h, target_h, t)
	if _celebrate_t >= 0.0:
		_celebrate_t += delta
		if _celebrate_t >= CELEBRATE_TIME:
			_celebrate_t = -1.0
			set_state(_saved_state)
	if _drop_t >= 0.0:
		_drop_t += delta
	_apply()


## ¿Está en una animación que bloquea el control?
func busy() -> bool:
	return _celebrate_t >= 0.0 or (_drop_t >= 0.0 and _drop_y() > 0.0)


## Festejo: salta con los brazos arriba y vuelve a la pose que tenía.
func celebrate() -> void:
	_saved_state = state.duplicate()
	set_state([2, 2, 0])
	_celebrate_t = 0.0


## Reaparece cayendo desde arriba, con un aplastón al tocar el piso.
func drop_in() -> void:
	_drop_t = 0.0
	model.scale = Vector3.ONE


func _drop_y() -> float:
	if _drop_t < 0.0:
		return 0.0
	return maxf(DROP_HEIGHT - 0.5 * 14.0 * _drop_t * _drop_t, 0.0)


## Altura extra (salto / caída) y deformación al aterrizar.
func _anim_offset() -> float:
	var y := 0.0
	if _celebrate_t >= 0.0:
		y += JUMP_HEIGHT * sin(PI * clampf(_celebrate_t / (CELEBRATE_TIME * 0.8), 0.0, 1.0))
	if _drop_t >= 0.0:
		y += _drop_y()
		var land_t := _drop_t - sqrt(2.0 * DROP_HEIGHT / 14.0)
		if land_t >= 0.0:
			var s := exp(-land_t * 9.0) * sin(land_t * 22.0) * 0.18
			model.scale = Vector3(1.0 + s * 0.6, 1.0 - s, 1.0 + s * 0.6)
			if land_t > 0.6:
				_drop_t = -1.0
				model.scale = Vector3.ONE
	return y


# ---------------------------------------------------------------- estados

func cycle(slot: int) -> void:
	var s := state.duplicate()
	var n := ARM_STATES.size() if slot < 2 else LEG_STATES.size()
	s[slot] = (s[slot] + 1) % n
	set_state(s)


func set_state(s: Array, snap := false) -> void:
	state.assign(s)
	var pose := pose_for(state)
	target_q = pose.q
	target_h = pose.h
	if snap:
		cur_q = target_q.duplicate()
		cur_h = target_h
		_apply()


func state_label(s: Array = state) -> String:
	return "%s / %s / %s" % [ARM_STATES[s[0]], LEG_STATES[s[2]], ARM_STATES[s[1]]]


## Rotaciones globales de cada hueso y altura de cadera para un estado.
func pose_for(s: Array) -> Dictionary:
	var f := {}  # nombre -> [dir Y, eje X]
	f["Hips"] = [UP, Vector3.RIGHT]
	f["Spine"] = [UP, Vector3.RIGHT]
	f["Head"] = [UP, Vector3.RIGHT]
	for side in [["L", 1.0, s[0]], ["R", -1.0, s[1]]]:
		var arm := _arm_frame(side[2], side[1])
		f["UpperArm." + side[0]] = [arm.u, arm.a]
		f["Forearm." + side[0]] = [arm.u.rotated(arm.a, deg_to_rad(arm.bend)), arm.a]
		var leg := _leg_frame(s[2], side[1])
		f["Thigh." + side[0]] = [leg.t, leg.k]
		f["Shin." + side[0]] = [leg.t.rotated(leg.k, -deg_to_rad(leg.bend)), leg.k]
		f["Foot." + side[0]] = [FOOT_DIR, Vector3.LEFT]
	var q := {}
	for name in f:
		q[bone[name]] = _frame(f[name][0], f[name][1])
	var glob := fk(q, 0.0)
	var min_ankle := minf(glob[bone["Foot.L"]].origin.y, glob[bone["Foot.R"]].origin.y)
	return {"q": q, "h": ANKLE_REST_Y - min_ankle}


func _arm_frame(st: int, s: float) -> Dictionary:
	# u: dirección del brazo; a: eje de flexión del codo (a × u = hacia donde dobla)
	match ARM_STATES[st]:
		"cruz":
			var u := Vector3(s, 0, 0)
			return {"u": u, "a": u.cross(Z), "bend": 0.0}
		"arriba":
			var u := Vector3(s * 0.24, 0.97, 0).normalized()
			return {"u": u, "a": u.cross(Z), "bend": 0.0}
		"codo":
			var u := Vector3(s, 0, 0)
			return {"u": u, "a": u.cross(UP), "bend": 90.0}
		"jarra":
			var u := Vector3(s * 0.6, -0.8, 0).normalized()
			return {"u": u, "a": Vector3(0, 0, -s), "bend": 110.0}
		_:
			return {"u": Vector3.DOWN, "a": Vector3.DOWN.cross(Z), "bend": 0.0}


func _leg_frame(st: int, s: float) -> Dictionary:
	# t: dirección del muslo; k: eje de la rodilla (la rodilla dobla hacia atrás)
	match LEG_STATES[st]:
		"abierto":
			var t := Vector3(s * 0.42, -0.91, 0).normalized()
			return {"t": t, "k": t.cross(Z), "bend": 0.0}
		"agachado":
			var t := Vector3(s * 0.15, -0.5, 0.86).normalized()
			var k := (Vector3.LEFT - t * Vector3.LEFT.dot(t)).normalized()
			return {"t": t, "k": k, "bend": 95.0}
		_:
			return {"t": Vector3.DOWN, "k": Vector3.LEFT, "bend": 0.0}


static func _frame(y: Vector3, x: Vector3) -> Quaternion:
	y = y.normalized()
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y)).get_rotation_quaternion()


# ---------------------------------------------------------------- cinemática

## Transformaciones globales (espacio del esqueleto) para rotaciones q y altura h.
func fk(q: Dictionary, h: float) -> Dictionary:
	var glob := {}
	for i in order:
		var rest := skeleton.get_bone_rest(i)
		var p := skeleton.get_bone_parent(i)
		var origin: Vector3 = rest.origin + Vector3(0, h, 0) if p < 0 else (glob[p] as Transform3D) * rest.origin
		glob[i] = Transform3D(Basis(q[i]), origin)
	return glob


func current_globals() -> Dictionary:
	return fk(cur_q, cur_h)


func _apply() -> void:
	# Idle: respiración (columna), mirar alrededor (cabeza), leve rebote de cadera.
	var breath := sin(_t * 2.2)
	var idle := {
		bone["Spine"]: Basis(Vector3.RIGHT, deg_to_rad(1.8) * breath),
		bone["Head"]: Basis(Vector3.UP, deg_to_rad(10.0) * sin(_t * 0.55)) * Basis(Vector3.RIGHT, deg_to_rad(-2.0) * breath),
	}
	for i in order:
		var p := skeleton.get_bone_parent(i)
		var g := Basis(cur_q[i])
		var local := g if p < 0 else Basis(cur_q[p]).inverse() * g
		if idle.has(i):
			local = local * idle[i]
		skeleton.set_bone_pose_rotation(i, local.get_rotation_quaternion())
	var hips: int = bone["Hips"]
	var y := cur_h + 0.006 * breath + _anim_offset()
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_rest(hips).origin + Vector3(0, y, 0))


func _hierarchy_order() -> Array[int]:
	var out: Array[int] = []
	var pending: Array[int] = []
	for i in skeleton.get_bone_count():
		pending.append(i)
	while not pending.is_empty():
		for i in pending.duplicate():
			var p := skeleton.get_bone_parent(i)
			if p < 0 or out.has(p):
				out.append(i)
				pending.erase(i)
	return out


# ---------------------------------------------------------------- silueta

## Cápsulas 2D [a: Vector2, b: Vector2, r: float] en el plano XY del mundo.
func silhouette(glob: Dictionary) -> Array:
	var P := func(n: String) -> Vector3: return global_transform * (glob[bone[n]] as Transform3D).origin
	var D := func(n: String) -> Vector3: return global_transform.basis * (glob[bone[n]] as Transform3D).basis.y
	var segs := []
	var add := func(a: Vector3, b: Vector3, r: float) -> void:
		segs.append([Vector2(a.x, a.y), Vector2(b.x, b.y), r])
	add.call(P.call("Hips") + Vector3(0, 0.09, 0), P.call("Spine") + Vector3(0, 0.35, 0), R_TORSO)
	var head: Vector3 = P.call("Head") + Vector3(0, 0.14, 0)
	add.call(head, head, R_HEAD)
	for s in ["L", "R"]:
		var elbow: Vector3 = P.call("Forearm." + s)
		add.call(P.call("UpperArm." + s), elbow, R_ARM)
		add.call(elbow, elbow + D.call("Forearm." + s) * 0.315, R_ARM)
		var knee: Vector3 = P.call("Shin." + s)
		var ankle: Vector3 = P.call("Foot." + s)
		add.call(P.call("Thigh." + s), knee, R_THIGH)
		add.call(knee, ankle, R_SHIN)
		add.call(ankle, ankle + D.call("Foot." + s) * 0.2, R_FOOT)
	return segs


func target_silhouette(s: Array) -> Array:
	var pose := pose_for(s)
	return silhouette(fk(pose.q, pose.h))


## ¿La silueta actual entra en un agujero hecho con `hole` agrandado en `pad`?
func fits(hole: Array, pad: float, tol := 0.012) -> bool:
	for seg in silhouette(current_globals()):
		for k in 8:
			var p: Vector2 = (seg[0] as Vector2).lerp(seg[1], k / 7.0)
			var inside := false
			for h in hole:
				var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, h[0], h[1]))
				if d + seg[2] <= h[2] + pad + tol:
					inside = true
					break
			if not inside:
				return false
	return true
