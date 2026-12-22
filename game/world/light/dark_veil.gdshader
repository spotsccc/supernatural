shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Тьма вокруг церкви: чёрный воздух, который съедает любой свет. Для каждой точки экрана считается,
// сколько метров взгляд прошёл сквозь неё. Внутри зала воздух чистый, поэтому свечи видны из любого угла,
// а за порогом с фонариком видно лишь несколько метров.

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
/** Переводит точку мира в оси церковного зала, центр зала в нуле. */
uniform mat4 to_hall;
/** Половина ширины и длины зала. */
uniform vec2 hall_half = vec2(6.3, 10.3);
/** На сколько метров Тьма ещё не дошла до стен церкви. */
uniform float distance_left = 0.0;
/** Сколько света теряется на метре. */
uniform float density = 0.0;
/** Высота стены Тьмы, пока она далеко. */
uniform float wall_height = 45.0;
uniform vec3 tint : source_color = vec3(0.004, 0.006, 0.008);

const float FAR = 420.0;
// Глубже этого уже всё черно, считать дальше незачем.
const float REACH = 36.0;
const int STEPS = 9;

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

float air(vec3 p) {
	vec2 q = abs(p.xz) - hall_half;
	float outside = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	// Клубы: пока Тьма далеко, они крупные, у стен церкви мелкие.
	float size = clamp(distance_left * 0.12, 0.0, 9.0);
	float wisps = noise(p * mix(0.55, 0.09, size / 9.0) + vec3(0.0, -TIME * 0.12, TIME * 0.07));
	float inside = smoothstep(0.0, 0.4 + size, outside - distance_left + (wisps - 0.5) * 2.0 * size);
	float top = wall_height * (0.45 + 0.9 * wisps);
	float low = mix(1.0, smoothstep(top, top * 0.35, p.y), smoothstep(4.0, 30.0, distance_left));
	return inside * low * (0.65 + 0.7 * wisps);
}

float march(vec3 from, vec3 dir, float a, float b) {
	b = min(b, a + REACH);
	if (b <= a) {
		return 0.0;
	}
	float sum = 0.0;
	float previous = a;
	for (int i = 1; i <= STEPS; i++) {
		// Шаги растут с расстоянием: рядом с краем нужна точность.
		float k = float(i) / float(STEPS);
		float next = mix(a, b, k * k);
		sum += air(from + dir * (previous + next) * 0.5) * (next - previous);
		previous = next;
	}
	return sum;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(depth, 0.000001), 1.0);
	vec3 offset = view.xyz / view.w;
	float seen = depth <= 0.000001 ? FAR : min(length(offset), FAR);
	vec3 from = (to_hall * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 dir = normalize(mat3(to_hall) * mat3(INV_VIEW_MATRIX) * offset);
	// Где взгляд пересекает чистую область. Она бесконечна вверх, поэтому хватает двух осей.
	vec2 clear = hall_half + max(distance_left * 0.86 - 1.0, 0.0);
	vec2 flat_dir = mix(vec2(0.00001), dir.xz, step(0.00001, abs(dir.xz)));
	vec2 t0 = (-clear - from.xz) / flat_dir;
	vec2 t1 = (clear - from.xz) / flat_dir;
	float enter = max(max(min(t0.x, t1.x), min(t0.y, t1.y)), 0.0);
	float leave = min(max(t0.x, t1.x), max(t0.y, t1.y));
	float path = 0.0;
	if (leave > enter) {
		path = march(from, dir, 0.0, min(enter, seen)) + march(from, dir, leave, seen);
	} else {
		path = march(from, dir, 0.0, seen);
	}
	ALBEDO = tint;
	ALPHA = 1.0 - exp(-path * density);
}
