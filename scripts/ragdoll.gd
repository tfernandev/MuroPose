class_name Ragdoll
extends Node3D
## Convierte el muñeco posado en cuerpos rígidos unidos por articulaciones.
## Codos y rodillas: HingeJoint3D sobre el eje de flexión, con límites
## anatómicos. Resto: ConeTwistJoint3D.
## En el agua cada pieza flota (empuje proporcional a lo sumergido) y frena.

signal splashed(position: Vector3, strength: float)

## Nivel del agua (debe coincidir con main.gd y water.gdshader).
const WATER_Y := -1.0
const BUOYANCY := 1.4   # >1 flota
## Flota respecto de un nivel algo más alto que el agua: así queda por encima de
## las olas del shader (±12 cm) y se ve.
const FLOAT_LIFT := 0.14
# El torso flota más que las extremidades: así queda acostado en la superficie.
const BUOYANCY_BY_KIND := {"Spine": 2.6, "Hips": 2.2, "Head": 1.8}
const WATER_DRAG := 2.5

## Signo de la bisagra de Godot/Jolt respecto de "rotación del hijo alrededor
## de +eje". Verificado con tools/test_game.gd.
const HINGE_SIGN := -1.0

const MASS := {
	"Hips": 10.0, "Spine": 20.0, "Head": 5.0,
	"UpperArm": 2.5, "Forearm": 1.8, "Thigh": 8.0, "Shin": 4.0, "Foot": 1.0,
}
# Rango absoluto permitido (grados) de la rotación del hijo alrededor del eje de flexión.
const HINGES := {"Forearm": [0.0, 145.0], "Shin": [-150.0, 0.0]}
const CONES := {
	"Spine": [35.0, 25.0], "Head": [45.0, 40.0], "UpperArm": [80.0, 40.0],
	"Thigh": [60.0, 25.0], "Foot": [25.0, 10.0],
}

var bodies := {}  # nombre de hueso -> RigidBody3D
var joints := {}  # nombre de hueso hijo -> Joint3D
var hinge_rest := {}  # nombre -> ángulo absoluto al crearse (rad)
var _in_water := {}


## Formas de colisión primitivas por pieza (cápsula/esfera/caja desde el AABB
## de la malla), calculadas una sola vez. Antes se usaba create_convex_shape()
## en el momento del choque y eso trababa el juego ~2,8 s.
static var _shape_cache := {}
const SPHERES := ["Cabeza", "Mano"]
const CAPSULES := ["Brazo", "Antebrazo", "Muslo", "Pierna"]
const BOXES := ["Pelvis", "Torso", "Pie"]


static func collision_for(mi: MeshInstance3D) -> Variant:
	var key := mi.mesh.get_instance_id()
	if _shape_cache.has(key):
		return _shape_cache[key]
	var part := String(mi.name).get_slice("_", 0)
	var aabb := mi.mesh.get_aabb()
	var offset := Transform3D(Basis(), aabb.get_center())
	var out = null
	if part in SPHERES:
		var s := SphereShape3D.new()
		s.radius = aabb.size[aabb.get_longest_axis_index()] / 2.0
		out = [s, offset]
	elif part in CAPSULES:
		var c := CapsuleShape3D.new()
		c.radius = minf(aabb.size.x, aabb.size.z) / 2.0
		c.height = maxf(aabb.size.y + c.radius, c.radius * 2.0)
		out = [c, offset]
	elif part in BOXES:
		var b := BoxShape3D.new()
		b.size = aabb.size
		out = [b, offset]
	# Bolas de articulación y visor: solo visuales (sin colisión).
	_shape_cache[key] = out
	return out


## Precalcula las formas para que el choque no tenga costo extra.
static func warm_up(rig: PoseRig) -> void:
	for mi in rig.skeleton.find_children("*", "MeshInstance3D", true, false):
		collision_for(mi)


static func kind(bone_name: String) -> String:
	return bone_name.get_slice(".", 0)


func build(rig: PoseRig, velocity: Vector3) -> void:
	var sk := rig.skeleton
	var glob := rig.current_globals()
	var xf := rig.global_transform
	var rng := RandomNumberGenerator.new()

	for att in sk.find_children("*", "BoneAttachment3D", false, false):
		var bname: String = att.bone_name
		var idx: int = rig.bone[bname]
		var body := RigidBody3D.new()
		body.name = bname.replace(".", "_")
		body.mass = MASS[kind(bname)]
		body.collision_layer = 2
		body.collision_mask = 1
		body.linear_damp = 0.05
		body.angular_damp = 0.8
		add_child(body)
		body.global_transform = xf * (glob[idx] as Transform3D)
		for mi in att.get_children():
			if mi is MeshInstance3D:
				var m := MeshInstance3D.new()
				m.mesh = mi.mesh
				m.transform = mi.transform
				m.material_override = mi.material_override
				body.add_child(m)
				var col = collision_for(mi)
				if col:
					var cs := CollisionShape3D.new()
					cs.shape = col[0]
					cs.transform = mi.transform * col[1]
					body.add_child(cs)
		body.linear_velocity = velocity + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0, 0.8), 0)
		body.angular_velocity = Vector3(rng.randf_range(-2, 2), rng.randf_range(-2, 2), rng.randf_range(-2, 2))
		bodies[bname] = body

	for bname in bodies:
		var idx: int = rig.bone[bname]
		var p := sk.get_bone_parent(idx)
		if p < 0:
			continue
		var pname := sk.get_bone_name(p)
		var child: RigidBody3D = bodies[bname]
		var parent: RigidBody3D = bodies[pname]
		var pos: Vector3 = child.global_position
		var cdir: Vector3 = child.global_basis.y.normalized()
		var k := kind(bname)
		var joint: Joint3D
		if HINGES.has(k):
			var axis: Vector3 = parent.global_basis.x.normalized()
			var pdir: Vector3 = parent.global_basis.y.normalized()
			var now := atan2(axis.dot(pdir.cross(cdir)), pdir.dot(cdir))
			hinge_rest[bname] = now
			var lo := deg_to_rad(HINGES[k][0]) - now
			var hi := deg_to_rad(HINGES[k][1]) - now
			if HINGE_SIGN < 0:
				var t := lo
				lo = -hi
				hi = -t
			var h := HingeJoint3D.new()
			h.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, lo)
			h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, hi)
			var x := (cdir - axis * cdir.dot(axis)).normalized()
			joint = h
			joint.transform = Transform3D(Basis(x, axis.cross(x), axis), pos)
		else:
			var c := ConeTwistJoint3D.new()
			c.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(CONES[k][0]))
			c.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(CONES[k][1]))
			var y := Vector3.UP if absf(cdir.dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
			var z := cdir.cross(y).normalized()
			joint = c
			joint.transform = Transform3D(Basis(cdir, z.cross(cdir), z), pos)
		joint.name = "J_" + bname.replace(".", "_")
		add_child(joint)
		joint.node_a = joint.get_path_to(parent)
		joint.node_b = joint.get_path_to(child)
		joints[bname] = joint


func _physics_process(delta: float) -> void:
	for bname in bodies:
		var b: RigidBody3D = bodies[bname]
		var depth := WATER_Y + FLOAT_LIFT - b.global_position.y
		if depth < -0.12:
			continue
		var sub := clampf((depth + 0.12) / 0.24, 0.0, 1.0)
		if not _in_water.has(bname) and b.global_position.y < WATER_Y + 0.05:
			_in_water[bname] = true
			var speed := -b.linear_velocity.y
			if speed > 1.0:
				splashed.emit(Vector3(b.global_position.x, WATER_Y, b.global_position.z), clampf(speed / 6.0, 0.2, 1.0) * b.mass / 10.0)
		# empuje + "resorte" que lo saca rápido si se hundió mucho al caer
		var lift: float = BUOYANCY_BY_KIND.get(kind(bname), BUOYANCY) * sub + 3.0 * maxf(depth - 0.25, 0.0)
		b.apply_central_force(Vector3.UP * b.mass * 9.8 * lift)
		b.apply_central_force(-b.linear_velocity * b.mass * WATER_DRAG * sub)
		b.angular_velocity *= 1.0 - minf(1.5 * delta * sub, 1.0)


## Ángulo absoluto actual de una bisagra (mismo sistema que HINGES), en grados.
func hinge_angle(bname: String) -> float:
	var child: RigidBody3D = bodies[bname]
	var parent: RigidBody3D = bodies[_parent_of(bname)]
	var axis := parent.global_basis.x.normalized()
	var pdir := parent.global_basis.y.normalized()
	var cdir := child.global_basis.y.normalized()
	return rad_to_deg(atan2(axis.dot(pdir.cross(cdir)), pdir.dot(cdir)))


func _parent_of(bname: String) -> String:
	return {"Forearm": "UpperArm", "Shin": "Thigh"}[kind(bname)] + "." + bname.get_slice(".", 1)
