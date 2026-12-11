class_name PoseWall
extends Node3D
## Pared que avanza hacia el jugador con un agujero recortado (CSG) a partir
## de la silueta de una pose objetivo.

const WIDTH := 4.6
const HEIGHT := 3.3
const THICK := 0.3
const PAD := 0.07  # holgura del agujero alrededor de la silueta
const SKIRT := 1.4  # la pared sigue por debajo del muelle (sale del agua)

var target_state: Array = []
var hole: Array = []
var speed := 5.0
var checked := false
var passed := false
var sink_wait := 0.0
var _mat: StandardMaterial3D


func build(state: Array, silhouette: Array, color: Color) -> void:
	target_state = state.duplicate()
	hole = silhouette
	_mat = Looks.wall_material(color)

	var csg := CSGCombiner3D.new()
	csg.name = "Muro"
	add_child(csg)
	var box := CSGBox3D.new()
	box.size = Vector3(WIDTH, HEIGHT + SKIRT, THICK)
	box.position = Vector3(0, (HEIGHT - SKIRT) / 2.0, 0)
	box.material = _mat
	csg.add_child(box)

	var depth := THICK * 3.0
	for seg in hole:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var r: float = seg[2] + PAD
		for p in [a, b]:
			var cyl := CSGCylinder3D.new()
			cyl.operation = CSGShape3D.OPERATION_SUBTRACTION
			cyl.radius = r
			cyl.height = depth
			cyl.sides = 20
			cyl.rotation_degrees.x = 90
			cyl.position = Vector3(p.x, p.y, 0)
			cyl.material = _mat
			csg.add_child(cyl)
		var len := a.distance_to(b)
		if len > 0.001:
			var cut := CSGBox3D.new()
			cut.operation = CSGShape3D.OPERATION_SUBTRACTION
			cut.size = Vector3(len, r * 2.0, depth)
			cut.position = Vector3((a.x + b.x) / 2.0, (a.y + b.y) / 2.0, 0)
			cut.rotation.z = (b - a).angle()
			cut.material = _mat
			csg.add_child(cut)


func flash(color: Color) -> void:
	var tw := create_tween()
	tw.tween_property(_mat, "albedo_color", color, 0.12)
