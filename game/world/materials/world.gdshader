shader_type spatial;
// Общий материал города: плоский цвет из вершин и лёгкая «ручная» неровность поверх.
// Альфа вершины хранит рисунок: 0 — пятна (камень, штукатурка), 1 — волокна вдоль доски.

uniform float roughness : hint_range(0.0, 1.0) = 0.95;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float contrast : hint_range(0.0, 1.0) = 0.22;

varying vec3 local_pos;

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
	local_pos = VERTEX + 40.0;
}

void fragment() {
	float spots = noise(local_pos * 1.7) * 0.55 + noise(local_pos * 6.0) * 0.3 + noise(local_pos * 19.0) * 0.15;
	float fibre = noise(vec3(UV.x * 1.3, UV.y * 26.0, 0.0)) * 0.6 + noise(vec3(UV.x * 5.0, UV.y * 70.0, 3.0)) * 0.4;
	float grain = mix(spots, fibre, COLOR.a);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (1.0 + (grain - 0.5) * 2.0 * contrast);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = 0.25;
}
