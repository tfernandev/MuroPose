shader_type spatial;
// Tablones de madera procedurales en coordenadas de mundo (no necesita UVs).
// Tablas de `plank_width` a lo ancho (X), con juntas a lo largo (Z).

uniform vec3 wood_light : source_color = vec3(0.62, 0.4, 0.22);
uniform vec3 wood_dark : source_color = vec3(0.36, 0.2, 0.1);
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float plank_width = 0.34;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

void fragment() {
	vec2 p = abs(wn.y) > 0.5 ? wp.xz : (abs(wn.x) > 0.5 ? vec2(wp.y * 3.0, wp.z) : vec2(wp.x, wp.y * 3.0));
	float idx = floor(p.x / plank_width);
	float f = fract(p.x / plank_width);
	float r = hash(idx);
	float seg = fract((p.y + r * 7.0) / (2.2 + r * 1.6));
	float g = texture(grain, vec2(p.x * 0.7 + r, p.y * 0.05)).r;
	vec3 c = mix(wood_dark, wood_light, clamp(g * 0.9 + (r - 0.5) * 0.35, 0.0, 1.0));
	float gap = smoothstep(0.0, 0.035, f) * smoothstep(1.0, 0.965, f)
		* smoothstep(0.0, 0.008, seg) * smoothstep(1.0, 0.992, seg);
	ALBEDO = c * mix(0.3, 1.0, gap);
	ROUGHNESS = 0.85;
}
