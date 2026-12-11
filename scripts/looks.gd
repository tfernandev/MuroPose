class_name Looks
extends RefCounted
## Texturas procedurales (NoiseTexture2D sin costuras, se generan al cargar)
## y skins del muñeco. Todo apto para el renderer Mobile.

const SKINS: PackedStringArray = ["Madera", "Robot", "Neón", "Rayas"]

static var _cache := {}


static func noise_tex(seed: int, freq: float, size := 256, ramp: Gradient = null, normal := false) -> NoiseTexture2D:
	var key := "%d_%f_%d_%s_%s" % [seed, freq, size, ramp, normal]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = size
	t.height = size
	t.seamless = true
	t.generate_mipmaps = true
	if ramp:
		t.color_ramp = ramp
	if normal:
		t.as_normal_map = true
		t.bump_strength = 6.0
	_cache[key] = t
	return t


static func gradient(colors: Array, offsets: Array = []) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	if offsets.is_empty():
		for i in colors.size():
			offsets.append(float(i) / maxf(colors.size() - 1, 1))
	g.offsets = PackedFloat32Array(offsets)
	return g


static func grain_tex() -> NoiseTexture2D:
	return noise_tex(11, 0.02, 256)


static func water_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/water.gdshader")
	m.set_shader_parameter("noise", noise_tex(3, 0.012, 512))
	return m


static func planks_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/planks.gdshader")
	m.set_shader_parameter("grain", grain_tex())
	return m


static func post_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = noise_tex(21, 0.03, 128, gradient([Color(0.16, 0.1, 0.06), Color(0.3, 0.2, 0.12)]))
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(4, 0.4, 4)
	m.roughness = 0.9
	return m


static func trim_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.5
	return m


## Pared tipo panel acolchado: relieve suave + manchas de color.
static func wall_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = noise_tex(5, 0.01, 256, gradient([Color(0.82, 0.82, 0.82), Color.WHITE]))
	m.normal_enabled = true
	m.normal_texture = noise_tex(9, 0.018, 256, null, true)
	m.normal_scale = 0.7
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	m.roughness = 0.75
	m.rim_enabled = true
	m.rim = 0.25
	return m


# ---------------------------------------------------------------- skins

## Material de cada pieza del muñeco según su material original de Blender
## ("Madera" = cuerpo, "Articulacion" = bolas, "Visor" = cara).
static func skin_materials(skin: int) -> Dictionary:
	var key := "skin_%d" % skin
	if _cache.has(key):
		return _cache[key]
	var body := StandardMaterial3D.new()
	var joint := StandardMaterial3D.new()
	var face := StandardMaterial3D.new()
	body.uv1_triplanar = true
	joint.roughness = 0.35
	face.emission_enabled = true
	match SKINS[skin]:
		"Robot":
			body.albedo_color = Color(0.78, 0.8, 0.84)
			body.metallic = 0.85
			body.roughness = 0.32
			body.normal_enabled = true
			body.normal_texture = noise_tex(31, 0.02, 128, null, true)
			body.normal_scale = 0.05
			joint.albedo_color = Color(1.0, 0.45, 0.05)
			joint.metallic = 0.6
			face.albedo_color = Color(0.1, 0, 0)
			face.emission = Color(1.0, 0.15, 0.1)
			face.emission_energy_multiplier = 2.5
		"Neón":
			body.albedo_color = Color(0.06, 0.06, 0.1)
			body.roughness = 0.25
			body.metallic = 0.3
			joint.albedo_color = Color(0.1, 0, 0.1)
			joint.emission_enabled = true
			joint.emission = Color(1.0, 0.1, 0.85)
			joint.emission_energy_multiplier = 2.5
			face.albedo_color = Color(0, 0.1, 0.1)
			face.emission = Color(0.1, 1.0, 0.95)
			face.emission_energy_multiplier = 3.0
		"Rayas":
			var stripes := GradientTexture2D.new()
			stripes.gradient = gradient([Color(0.9, 0.12, 0.15), Color(0.9, 0.12, 0.15), Color(0.97, 0.95, 0.9), Color(0.97, 0.95, 0.9)], [0.0, 0.5, 0.5, 1.0])
			stripes.fill_from = Vector2(0, 0)
			stripes.fill_to = Vector2(0, 1)
			stripes.repeat = GradientTexture2D.REPEAT
			stripes.width = 8
			stripes.height = 64
			body.albedo_texture = stripes
			body.uv1_scale = Vector3(1, 6, 1)
			body.roughness = 0.55
			joint.albedo_color = Color(0.1, 0.2, 0.75)
			face.albedo_color = Color(0.05, 0.05, 0.05)
			face.emission = Color(0.9, 0.9, 1.0)
			face.emission_energy_multiplier = 0.6
		_:  # Madera
			body.albedo_texture = noise_tex(17, 0.035, 256,
				gradient([Color(0.72, 0.44, 0.2), Color(0.93, 0.68, 0.4), Color(0.78, 0.5, 0.26), Color(0.98, 0.76, 0.48)]))
			body.uv1_scale = Vector3(5, 0.5, 5)
			body.roughness = 0.6
			joint.albedo_color = Color(0.12, 0.12, 0.14)
			joint.metallic = 0.7
			face.albedo_color = Color(0.02, 0.2, 0.35)
			face.emission = Color(0.1, 0.6, 1.0)
			face.emission_energy_multiplier = 1.5
	var out := {"Madera": body, "Articulacion": joint, "Visor": face}
	_cache[key] = out
	return out


static func apply_skin(root: Node, skin: int) -> void:
	var mats := skin_materials(skin)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var src: Material = mi.mesh.surface_get_material(0)
		if src and mats.has(src.resource_name):
			mi.material_override = mats[src.resource_name]
