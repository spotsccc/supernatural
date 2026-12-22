shader_type spatial;
render_mode unshaded, blend_mix, cull_back, shadows_disabled, fog_disabled;
// Пламя факела из одной сферы: вытянута в каплю, кончик гуляет, край рыжий и прозрачный, середина светлая.

/** Меньше 1 — предмет в своих руках: не протыкает стены. У напарников 1. */
uniform float z_clip = 0.2;
uniform vec3 core : source_color = vec3(1.0, 0.86, 0.45);
uniform vec3 edge : source_color = vec3(1.0, 0.32, 0.04);
uniform float glow = 1.35;

varying float height;

void vertex() {
	// VERTEX сферы радиусом 1: снизу 0, сверху 1.
	height = VERTEX.y * 0.5 + 0.5;
	float width = pow(1.0 - height, 0.75) * smoothstep(-0.25, 0.3, height) * 1.25;
	float ring = max(length(VERTEX.xz), 0.0001);
	float tongues = 1.0 + 0.28 * height * sin(atan(VERTEX.z, VERTEX.x) * 3.0 + TIME * 7.0);
	VERTEX.xz = VERTEX.xz / ring * width * tongues * step(0.001, ring);
	VERTEX.xz += height * height * 0.55 * vec2(
			sin(TIME * 9.0 + height * 5.0) + 0.5 * sin(TIME * 17.0), cos(TIME * 7.3 + height * 4.0));
	VERTEX.y = height * 4.2;
	Z_CLIP_SCALE = z_clip;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float heat = smoothstep(0.25, 0.95, facing) * (1.0 - height * 0.75);
	ALBEDO = mix(edge, core, heat) * glow;
	ALPHA = smoothstep(0.0, 0.45, facing) * (1.0 - smoothstep(0.75, 1.0, height)) * 0.95;
}
