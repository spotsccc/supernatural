shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Луч в пыльном воздухе: ярче у щели, к полу тает, внутри медленно плывёт пыль.

uniform vec3 color : source_color = vec3(1.0, 0.85, 0.6);
uniform float power = 0.2;

varying vec3 world_pos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	float fade = mix(1.0, 0.25, UV.y) * smoothstep(1.0, 0.93, UV.y);
	float dust = 0.55 + 0.9 * noise(world_pos * 2.6 + vec3(TIME * 0.05, -TIME * 0.09, TIME * 0.03));
	// У самой камеры луч гаснет, иначе он заливает экран, когда проходишь сквозь него.
	float near = smoothstep(0.15, 1.0, -VERTEX.z);
	ALBEDO = color * power * edge * fade * dust * near;
}
