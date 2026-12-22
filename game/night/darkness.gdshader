shader_type canvas_item;
// Тьма наползает с краёв экрана и дышит. Середина остаётся видимой, чтобы можно было добежать до церкви.

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.01, 0.035, 0.04);

void fragment() {
	float breath = 0.5 + 0.5 * sin(TIME * 3.0);
	float edge = smoothstep(0.15, 0.75 - 0.1 * breath, length(UV - 0.5));
	COLOR = vec4(tint, clamp(edge * 1.1, 0.12, 0.96) * strength);
}
