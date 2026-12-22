shader_type spatial;
render_mode cull_disabled;

// burn: 0 целая полоса соли, 1 вся выгорела. glow: круг держит призрака.
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 salt_color : source_color = vec4(0.9, 0.9, 0.87, 1.0);
uniform vec4 glow_color : source_color = vec4(0.45, 0.95, 0.85, 1.0);
uniform float glow_energy = 2.5;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// UV.x — метры вдоль круга, UV.y — поперёк полосы от 0 до 1.
	float across = abs(UV.y - 0.5) * 2.0;
	float grain = vnoise(vec2(UV.x * 60.0, UV.y * 9.0)) * 0.55 + vnoise(vec2(UV.x * 14.0, UV.y * 3.0)) * 0.45;
	if (across > 0.35 + grain * 0.75) {
		discard;
	}
	float edge = vnoise(vec2(UV.x * 5.0, UV.y * 2.0)) * 0.7 + grain * 0.3 - burn * 1.02;
	if (burn > 0.001 && edge < 0.0) {
		discard;
	}
	float tip = burn > 0.001 ? 1.0 - smoothstep(0.0, 0.1, edge) : 0.0;
	ALBEDO = salt_color.rgb * (0.75 + 0.35 * grain);
	ROUGHNESS = 0.9;
	float pulse = 0.75 + 0.25 * sin(TIME * 9.0 + UV.x * 4.0);
	EMISSION = glow_color.rgb * glow_energy * glow * (0.35 * pulse + tip);
}
