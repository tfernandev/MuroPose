extends Node3D
## MuroPose: la pared sale del agua y avanza por el muelle con un agujero;
## poné al muñeco en la pose justa o te tira al agua.
## Controles: A / ← brazo izquierdo · S / ↓ piernas · D / → brazo derecho
## (en el celular, los tres botones de abajo). Botón "Skin" arriba.

enum Phase { PLAYING, FALLEN, GAME_OVER }

const WATER_Y := Ragdoll.WATER_Y
const PIER_START := -0.6
const PIER_END := 26.0
const PIER_HALF_W := 2.6
const SPAWN_Z := 33.0
const WALL_STOP_Z := -0.8
const WALL_RISE_SPEED := 6.0
const WALL_COLORS: Array[Color] = [
	Color(0.15, 0.5, 0.95), Color(0.95, 0.3, 0.5), Color(0.55, 0.3, 0.95), Color(0.1, 0.72, 0.6), Color(1.0, 0.6, 0.1),
]
const SAVE_PATH := "user://muropose.cfg"

var rig: PoseRig
var wall: PoseWall
var ragdoll: Ragdoll
var phase := Phase.PLAYING
var score := 0
var lives := 3
var fallen_time := 0.0
var skin := 0
var rng := RandomNumberGenerator.new()

var cam: Camera3D
var cam_base: Transform3D
var cam_follow: Transform3D  # cámara suavizada (sigue al ragdoll)
var shake := 0.0
var buoys: Array[Node3D] = []

var score_label: Label
var hearts: Array[TextureRect] = []
var heart_full: Texture2D
var heart_empty: Texture2D
var msg_label: Label
var skin_button: Button


func _ready() -> void:
	rng.randomize()
	_load()
	_build_world()
	rig = PoseRig.new()
	rig.name = "Muneco"
	add_child(rig)
	Looks.apply_skin(rig, skin)
	Ragdoll.warm_up(rig)
	_build_hud()
	_warm_up_splash()
	rig.drop_in()
	_spawn_wall()


# ---------------------------------------------------------------- mundo

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.2, 0.47, 0.9)
	sm.sky_horizon_color = Color(0.72, 0.86, 0.97)
	sm.ground_bottom_color = Color(0.05, 0.2, 0.35)
	sm.ground_horizon_color = Color(0.72, 0.86, 0.97)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.fog_enabled = true
	e.fog_light_color = Color(0.7, 0.83, 0.95)
	e.fog_density = 0.006
	e.fog_sky_affect = 0.0
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.1
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)

	# Mar
	var water := MeshInstance3D.new()
	water.name = "Agua"
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 240)
	plane.subdivide_width = 150
	plane.subdivide_depth = 150
	water.mesh = plane
	water.material_override = Looks.water_material()
	water.position = Vector3(0, WATER_Y, 20)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	var bottom := StaticBody3D.new()
	var bs := CollisionShape3D.new()
	bs.shape = WorldBoundaryShape3D.new()
	bottom.add_child(bs)
	bottom.position.y = WATER_Y - 6.0
	add_child(bottom)

	_build_pier()
	_place_props()

	cam = Camera3D.new()
	cam.name = "Camara"
	cam.position = Vector3(2.4, 2.6, -5.0)
	cam.fov = 60
	add_child(cam)
	cam.look_at(Vector3(0, 0.95, 4.0))
	cam_base = cam.transform
	cam_follow = cam_base


func _build_pier() -> void:
	var length := PIER_END - PIER_START
	var pier := StaticBody3D.new()
	pier.name = "Muelle"
	pier.position = Vector3(0, -0.25, PIER_START + length / 2.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(PIER_HALF_W * 2, 0.5, length)
	shape.shape = box
	pier.add_child(shape)
	var deck := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	deck.mesh = bm
	deck.material_override = Looks.planks_material()
	pier.add_child(deck)
	add_child(pier)

	# Bordes de seguridad amarillos y pilotes
	var trim := Looks.trim_material(Color(1.0, 0.78, 0.1))
	for sx in [-1.0, 1.0]:
		var edge := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.12, 0.04, length)
		edge.mesh = em
		edge.material_override = trim
		edge.position = Vector3(sx * (PIER_HALF_W - 0.1), 0.02, PIER_START + length / 2.0)
		add_child(edge)
		var z := PIER_START + 0.4
		while z < PIER_END:
			var post := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.16
			cm.bottom_radius = 0.18
			cm.height = 3.2
			cm.radial_segments = 10
			post.mesh = cm
			post.material_override = Looks.post_material()
			post.position = Vector3(sx * (PIER_HALF_W + 0.05), -1.3, z)
			add_child(post)
			z += 3.2
	var front := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(PIER_HALF_W * 2, 0.06, 0.12)
	front.mesh = fm
	front.material_override = trim
	front.position = Vector3(0, 0.02, PIER_START + 0.06)
	add_child(front)


func _place_props() -> void:
	var props: Node3D = preload("res://assets/props.glb").instantiate()
	var isla: Node3D = props.get_node("Isla")
	var boya: Node3D = props.get_node("Boya")
	for spec in [[Vector3(-13, 0, 21), 1.3, 0.4], [Vector3(15, 0, 31), 1.6, 2.1],
			[Vector3(-26, 0, 48), 2.4, 1.0], [Vector3(30, 0, 60), 2.8, 3.0], [Vector3(9, 0, 8), 0.8, 5.0]]:
		var i: Node3D = isla.duplicate()
		i.position = spec[0] + Vector3(0, WATER_Y, 0)
		i.scale = Vector3.ONE * spec[1]
		i.rotation.y = spec[2]
		add_child(i)
	for z in [3.0, 9.0, 15.0, 21.0, 27.0]:
		for sx in [-1.0, 1.0]:
			var b: Node3D = boya.duplicate()
			b.position = Vector3(sx * 4.3, WATER_Y - 0.1, z + sx * 1.5)
			add_child(b)
			buoys.append(b)
	props.free()


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in buoys.size():
		var b := buoys[i]
		b.position.y = WATER_Y - 0.1 + sin(t * 1.6 + i * 1.3) * 0.08
		b.rotation.x = sin(t * 1.2 + i) * 0.12
		b.rotation.z = cos(t * 1.4 + i * 0.7) * 0.12
	# Cámara: sigue al muñeco cuando cae al agua; si no, vuelve a su lugar.
	var goal := cam_base
	if ragdoll and ragdoll.bodies.has("Hips"):
		var hips: Vector3 = ragdoll.bodies["Hips"].global_position
		var look := hips.lerp(Vector3(0, 0, 0), 0.25)
		var side := 1.0 if hips.x >= 0.0 else -1.0  # del lado donde cayó (el muelle no lo tapa)
		goal = Transform3D(Basis(), look + Vector3(3.6 * side, 3.2, -4.2)).looking_at(look)
	var k := 1.0 - exp(-3.5 * delta)
	cam_follow = Transform3D(cam_follow.basis.slerp(goal.basis, k), cam_follow.origin.lerp(goal.origin, k))
	# Sacudida de cámara
	shake = maxf(shake - delta * 2.5, 0.0)
	var s := shake * shake
	cam.transform = cam_follow
	cam.translate_object_local(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * 0.25 * s)


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)

	score_label = _label(root, 40, Control.PRESET_TOP_LEFT, Vector2(24, 16))
	# Corazones dibujados (el glifo ♥ no existe en la fuente de Android)
	heart_full = _heart_texture(true)
	heart_empty = _heart_texture(false)
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hbox.position += Vector2(-24, 18)
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hbox)
	for i in 3:
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(44, 40)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hbox.add_child(tr)
		hearts.append(tr)
	msg_label = _label(root, 64, Control.PRESET_CENTER_TOP, Vector2(0, 110))
	msg_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	skin_button = Button.new()
	skin_button.set_anchors_preset(Control.PRESET_CENTER_TOP)
	skin_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	skin_button.position.y = 14
	skin_button.custom_minimum_size = Vector2(220, 56)
	skin_button.focus_mode = Control.FOCUS_NONE
	skin_button.add_theme_font_size_override("font_size", 24)
	skin_button.pressed.connect(next_skin)
	root.add_child(skin_button)

	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.position.y -= 24
	bar.add_theme_constant_override("separation", 24)
	root.add_child(bar)
	for spec in [["◀ Brazo izq", 0], ["Piernas", 2], ["Brazo der ▶", 1]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(250, 100)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 30)
		b.pressed.connect(_on_limb.bind(spec[1]))
		bar.add_child(b)
	_refresh_hud()


func _heart_texture(full: bool) -> Texture2D:
	var fill := "#ff3b5c" if full else "none"
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="88" height="80" viewBox="0 0 88 80">
<path d="M44 74 C10 50 4 34 4 22 C4 11 13 4 23 4 C32 4 39 9 44 17 C49 9 56 4 65 4 C75 4 84 11 84 22 C84 34 78 50 44 74 Z"
 fill="%s" stroke="#111" stroke-width="7" stroke-linejoin="round"/>
<path d="M44 74 C10 50 4 34 4 22 C4 11 13 4 23 4 C32 4 39 9 44 17 C49 9 56 4 65 4 C75 4 84 11 84 22 C84 34 78 50 44 74 Z"
 fill="none" stroke="#fff" stroke-width="3" stroke-linejoin="round"/></svg>""" % fill
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)


func _label(parent: Control, size: int, preset: int, offset: Vector2) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.position += offset
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 10)
	parent.add_child(l)
	return l


func _refresh_hud() -> void:
	score_label.text = "Paredes: %d" % score
	for i in hearts.size():
		hearts[i].texture = heart_full if i < lives else heart_empty
	skin_button.text = "Skin: %s ▸" % Looks.SKINS[skin]


func next_skin() -> void:
	skin = (skin + 1) % Looks.SKINS.size()
	Looks.apply_skin(rig, skin)
	_save()
	_refresh_hud()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		skin = clampi(cfg.get_value("muneco", "skin", 0), 0, Looks.SKINS.size() - 1)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("muneco", "skin", skin)
	cfg.save(SAVE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.GAME_OVER:
		if (event is InputEventScreenTouch and event.pressed) or (event is InputEventKey and event.pressed):
			_restart()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_A, KEY_LEFT: _on_limb(0)
			KEY_D, KEY_RIGHT: _on_limb(1)
			KEY_S, KEY_DOWN: _on_limb(2)
			KEY_K: next_skin()


func _on_limb(slot: int) -> void:
	if phase == Phase.PLAYING and not rig.busy():
		rig.cycle(slot)


# ---------------------------------------------------------------- juego

func _physics_process(delta: float) -> void:
	if wall:
		_move_wall(delta)
	if phase == Phase.FALLEN:
		fallen_time += delta
		if fallen_time > 3.2:
			_recover()


## La pared sale del agua, avanza por el muelle y, si el muñeco pasó, sigue y
## se hunde en el mar. Si lo tiró, frena al borde del muelle y se hunde después.
func _move_wall(delta: float) -> void:
	if not wall.checked:
		wall.position.y = minf(wall.position.y + WALL_RISE_SPEED * delta, 0.0)
		wall.position.z -= wall.speed * delta
		if wall.position.z <= 0.0:
			wall.checked = true
			_judge()
		return
	if wall.passed or wall.position.z > WALL_STOP_Z:
		wall.position.z -= wall.speed * delta
	wall.sink_wait -= delta
	if (wall.passed and wall.position.z < -1.0) or (not wall.passed and wall.sink_wait <= 0.0):
		wall.position.y -= 6.0 * delta
	if wall.position.y < -PoseWall.HEIGHT - 0.1:
		wall.queue_free()
		wall = null
		if phase == Phase.PLAYING:
			_spawn_wall()


func random_target(avoid: Array) -> Array:
	while true:
		var s := [rng.randi_range(0, 4), rng.randi_range(0, 4), rng.randi_range(0, 2)]
		if s != avoid and s != [0, 0, 0]:
			return s
	return []


func _spawn_wall(target: Array = []) -> void:
	if target.is_empty():
		target = random_target(rig.state)
	wall = PoseWall.new()
	wall.name = "Pared"
	add_child(wall)
	wall.build(target, rig.target_silhouette(target), WALL_COLORS[score % WALL_COLORS.size()])
	wall.speed = minf(5.0 + score * 0.45, 14.0)
	wall.position = Vector3(0, -PoseWall.HEIGHT - 0.5, SPAWN_Z)


func _judge() -> void:
	if phase != Phase.PLAYING:
		return
	if rig.fits(wall.hole, PoseWall.PAD):
		score += 1
		wall.passed = true
		wall.flash(Color(0.2, 0.85, 0.3))
		rig.celebrate()
		_message(["¡Pasó!", "¡Justo!", "¡Crack!", "¡Bien ahí!"][rng.randi() % 4], 0.8)
	else:
		lives -= 1
		wall.sink_wait = 0.7
		wall.flash(Color(0.9, 0.15, 0.1))
		_fall()
	_refresh_hud()


func _fall() -> void:
	phase = Phase.FALLEN
	fallen_time = 0.0
	shake = 1.0
	ragdoll = Ragdoll.new()
	ragdoll.name = "Ragdoll"
	add_child(ragdoll)
	ragdoll.splashed.connect(splash)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	ragdoll.build(rig, Vector3(side * 1.9, 2.8, -3.2))
	rig.visible = false
	rig.process_mode = Node.PROCESS_MODE_DISABLED
	_message("¡Al agua!" if lives > 0 else "Fin del juego", 2.5)


var _drop_mesh: SphereMesh
var _ring_mesh: TorusMesh


## Crea las mallas/materiales de la salpicadura y la dibuja una vez fuera de
## cámara, así el shader ya está compilado cuando cae el muñeco.
func _warm_up_splash() -> void:
	_drop_mesh = SphereMesh.new()
	_drop_mesh.radius = 0.05
	_drop_mesh.height = 0.1
	_drop_mesh.radial_segments = 6
	_drop_mesh.rings = 3
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.85, 0.95, 1.0, 0.85)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_mesh.material = dm
	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.35
	_ring_mesh.outer_radius = 0.45
	_ring_mesh.rings = 24
	_ring_mesh.ring_segments = 6
	splash(Vector3(0, -30, 0), 0.1)


## Salpicadura: gotas (CPUParticles3D, apto mobile) + anillo de espuma.
func splash(pos: Vector3, strength: float) -> void:
	strength = clampf(strength, 0.1, 1.5)
	var p := CPUParticles3D.new()
	p.mesh = _drop_mesh
	p.amount = int(20 + 50 * strength)
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 1.1
	p.direction = Vector3.UP
	p.spread = 30.0
	p.initial_velocity_min = 2.0 + 2.0 * strength
	p.initial_velocity_max = 4.0 + 3.5 * strength
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)

	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.95, 0.98, 1.0, 0.8)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rm
	ring.position = pos + Vector3(0, 0.08, 0)
	ring.scale = Vector3(0.4, 0.3, 0.4)
	add_child(ring)
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3.ONE * (1.5 + 2.0 * strength) * Vector3(1, 0.3, 1), 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(rm, "albedo_color:a", 0.0, 1.2)
	tw.chain().tween_callback(ring.queue_free)
	if pos.y > -20.0:
		shake = maxf(shake, 0.35 * strength)


func _recover() -> void:
	if lives <= 0:
		phase = Phase.GAME_OVER
		_message("Paredes: %d\nTocá para jugar de nuevo" % score, 0)
		return
	_clear_ragdoll()
	phase = Phase.PLAYING
	if wall == null:
		_spawn_wall()


func _clear_ragdoll() -> void:
	if ragdoll:
		ragdoll.queue_free()
		ragdoll = null
	rig.visible = true
	rig.process_mode = Node.PROCESS_MODE_INHERIT
	rig.set_state([0, 0, 0], true)
	rig.drop_in()


func _restart() -> void:
	score = 0
	lives = 3
	_clear_ragdoll()
	if wall:
		wall.queue_free()
		wall = null
	phase = Phase.PLAYING
	msg_label.text = ""
	_refresh_hud()
	_spawn_wall()


func _message(text: String, seconds: float) -> void:
	msg_label.text = text
	if seconds > 0:
		var shown := text
		get_tree().create_timer(seconds).timeout.connect(func():
			if msg_label.text == shown:
				msg_label.text = "")
