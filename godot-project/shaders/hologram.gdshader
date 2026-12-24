shader_type spatial;
// Projected-light look: additive, edge glow, rolling scanlines and flicker.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.15, 0.85, 1.0, 1.0);
uniform float strength = 0.6;
uniform float build = 1.0;

varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
	float lines = 0.65 + 0.35 * step(0.45, fract(height * 70.0 - TIME * 3.0));
	float sweep = pow(fract(height * 2.2 - TIME * 0.8), 14.0);
	float flicker = 0.93 + 0.07 * sin(TIME * 47.0) * sin(TIME * 13.0);
	ALBEDO = tint.rgb * (0.35 + rim * 1.1 + sweep * 1.4) * lines * flicker;
	ALPHA = clamp(tint.a * strength * build * (0.55 + rim * 0.6 + sweep), 0.0, 1.0);
}
