shader_type sky;
// Небо города: градиент, рваные облака, солнце или луна, ночью звёзды. Всё ведёт DayNight.

uniform vec3 top_color : source_color = vec3(0.5, 0.62, 0.7);
uniform vec3 horizon_color : source_color = vec3(0.95, 0.85, 0.66);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.93, 0.8);
uniform vec3 disc_color : source_color = vec3(1.0, 0.9, 0.7);
uniform float disc_size = 0.03;
uniform float stars = 0.0;
uniform float cloud_amount = 0.5;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float power = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise(p) * power;
		p = p * 2.1 + 3.7;
		power *= 0.5;
	}
	return sum;
}

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 color = mix(horizon_color, top_color, pow(up, 0.55));
	if (LIGHT0_ENABLED) {
		float angle = acos(clamp(dot(EYEDIR, LIGHT0_DIRECTION), -1.0, 1.0));
		color += disc_color * smoothstep(disc_size, disc_size * 0.85, angle);
		color += disc_color * 0.35 * exp(-angle * 5.0);
	}
	if (EYEDIR.y > 0.01) {
		vec2 plane = EYEDIR.xz / (EYEDIR.y + 0.18);
		vec2 cell = floor(plane * 60.0);
		float star = step(0.992, hash(cell)) * smoothstep(0.35, 0.05, length(fract(plane * 60.0) - 0.5));
		color += vec3(0.7, 0.9, 1.0) * star * stars * up;
		float cloud = smoothstep(1.0 - cloud_amount, 1.25 - cloud_amount, fbm(plane * 1.3 + TIME * 0.004) + 0.1);
		color = mix(color, cloud_color, cloud * 0.85 * smoothstep(0.02, 0.25, EYEDIR.y));
	}
	COLOR = color;
}
