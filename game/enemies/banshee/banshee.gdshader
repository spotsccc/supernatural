shader_type spatial;
render_mode cull_disabled;

// mad: 0 милое лицо, 1 безумное. burn: 0 целая, 1 полностью сгорела.
uniform float mad : hint_range(0.0, 1.0) = 0.0;
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mad_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool has_mad = false;
uniform bool has_normal = false;
uniform vec4 ember_color : source_color = vec4(1.0, 0.42, 0.08, 1.0);
uniform float ember_energy = 4.0;
uniform float ember_width = 0.045;
uniform vec4 rim_color : source_color = vec4(0.36, 0.73, 0.65, 1.0);
uniform float rim_energy = 0.5;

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
	// UV2 хранит положение точки в позе покоя, поэтому дыры не ползут при движении.
	vec2 p = UV2 * 9.0;
	float n = vnoise(p) * 0.55 + vnoise(p * 2.3) * 0.3 + vnoise(p * 5.1) * 0.15;
	float edge = n - burn * 1.05;
	if (burn > 0.001 && edge < 0.0) {
		discard;
	}
	vec3 col = texture(albedo_tex, UV).rgb;
	if (has_mad) {
		col = mix(col, texture(mad_tex, UV).rgb, smoothstep(0.15, 0.7, mad));
	}
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	float on = step(0.001, burn);
	float ember = on * (1.0 - smoothstep(0.0, ember_width, edge));
	float char_zone = on * (1.0 - smoothstep(ember_width, ember_width * 3.5, edge));
	ALBEDO = mix(col, vec3(0.02), char_zone);
	ROUGHNESS = 0.8;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = ember_color.rgb * ember * ember_energy + rim_color.rgb * fres * rim_energy * (1.0 - char_zone) * (has_mad ? 1.0 - mad : 1.0);
}
