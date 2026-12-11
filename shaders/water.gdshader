shader_type spatial;
// Agua para renderer Mobile: olas por vértice (suma de senos), color por
// ruido, espuma en las crestas y fresnel. Sin depth/screen texture.
render_mode cull_disabled;

uniform vec3 deep : source_color = vec3(0.02, 0.2, 0.38);
uniform vec3 shallow : source_color = vec3(0.1, 0.62, 0.7);
uniform vec3 foam_color : source_color = vec3(0.92, 0.97, 1.0);
uniform sampler2D noise : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float wave_height = 0.12;

varying vec3 world_pos;

float height(vec2 p, float t) {
	return sin(dot(p, vec2(0.86, 0.51)) * 0.55 + t * 1.3) * 0.6
		+ sin(dot(p, vec2(-0.37, 0.93)) * 0.9 + t * 1.9) * 0.3
		+ sin(dot(p, vec2(0.66, -0.75)) * 1.7 + t * 2.6) * 0.1;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = height(wp.xz, TIME) * wave_height;
	float e = 0.15;
	float hx = height(wp.xz + vec2(e, 0.0), TIME) * wave_height;
	float hz = height(wp.xz + vec2(0.0, e), TIME) * wave_height;
	VERTEX.y += h;
	NORMAL = normalize(vec3(h - hx, e, h - hz));
	world_pos = wp + vec3(0.0, h, 0.0);
}

void fragment() {
	vec2 uv1 = world_pos.xz * 0.05 + vec2(TIME * 0.012, TIME * 0.007);
	vec2 uv2 = world_pos.xz * 0.12 - vec2(TIME * 0.009, -TIME * 0.014);
	float n = texture(noise, uv1).r * 0.55 + texture(noise, uv2).r * 0.45;
	float crest = clamp((world_pos.y + 1.0) / 0.12 * 0.5 + 0.5, 0.0, 1.0);
	float foam = smoothstep(0.7, 0.8, n * 0.7 + crest * 0.3);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 col = mix(shallow, deep, clamp(n * 0.9, 0.0, 1.0));
	col = mix(col, vec3(0.6, 0.8, 0.95), fres * 0.6);
	ALBEDO = mix(col, foam_color, foam * 0.55);
	ROUGHNESS = mix(0.06, 0.5, foam);
	SPECULAR = 0.7;
}
