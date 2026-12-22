shader_type spatial;
render_mode cull_disabled;
// Листва и трава: качаются на ветру, просвечивают на солнце. Альфа вершины — насколько качается.

uniform float wind = 0.09;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.4 + world.x * 0.35 + world.z * 0.27) + 0.4 * sin(TIME * 3.7 + world.x * 1.9 + world.y);
	VERTEX.x += sway * wind * COLOR.a;
	VERTEX.z += sway * wind * 0.6 * COLOR.a;
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	// Обе стороны листа освещаются одинаково, иначе крона рябит чёрным.
	NORMAL = normalize(mix(FRONT_FACING ? NORMAL : -NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.55));
	BACKLIGHT = ALBEDO * 0.6;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
}
