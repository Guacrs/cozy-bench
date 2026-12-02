shader_type spatial;
render_mode diffuse_lambert, specular_disabled, shadows_disabled;

// A cheap ink-and-wash look: flat color, a little paper grain, dark edges.
// No textures, so it stays light on a phone.

uniform vec4 albedo : source_color = vec4(0.9, 0.86, 0.76, 1.0);
uniform float ink_strength : hint_range(0.0, 1.0) = 0.72;
uniform float glow : hint_range(0.0, 2.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(0.62, 0.86, 0.42, 1.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = smoothstep(0.78, 0.22, ndotv);
	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	float blot = 0.5 + 0.5 * sin(world_pos.x * 8.0 + world_pos.y * 5.0);
	vec3 wash = albedo.rgb * (0.84 + 0.12 * grain + 0.08 * blot);
	ALBEDO = mix(wash, vec3(0.14, 0.08, 0.05), edge * ink_strength);
	EMISSION = glow_color.rgb * glow;
	ROUGHNESS = 1.0;
}
