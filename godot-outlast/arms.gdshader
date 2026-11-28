shader_type spatial;
// Real Outlast arm mesh (Miles) bent at the elbow: upper arm and forearm+hand are rotated by
// R_u / R_f (computed by arms.gd IK) and blended smoothly around the elbow.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform mat3 R_u = mat3(1.0);
uniform mat3 R_f = mat3(1.0);
uniform vec3 E_rest = vec3(20.0, -15.0, 4.6);
uniform float blend_lo = 14.0;
uniform float blend_hi = 25.0;
uniform float glow = 0.5;

void vertex() {
	float w = smoothstep(blend_lo, blend_hi, abs(VERTEX.x));
	vec3 pu = R_u * VERTEX;
	vec3 pf = R_u * E_rest + R_f * (VERTEX - E_rest);
	VERTEX = mix(pu, pf, w);
	NORMAL = normalize(mix(R_u * NORMAL, R_f * NORMAL, w));
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	ALBEDO = c;
	ROUGHNESS = 0.8;
	EMISSION = c * glow;   // keeps the view-model readable in the dark
}
