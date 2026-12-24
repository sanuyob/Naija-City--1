shader_type canvas_item;
// Grades the drone camera picture: cool tint, scanlines, rolling band, grid.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float boot = 1.0;

float noise(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float glitch = (1.0 - boot) * 0.06;
	uv.x += (noise(vec2(floor(uv.y * 40.0), floor(TIME * 20.0))) - 0.5) * glitch;
	float shift = 0.0012 + glitch * 0.2;
	vec3 colour = vec3(
		texture(screen, uv + vec2(shift, 0.0)).r,
		texture(screen, uv).g,
		texture(screen, uv - vec2(shift, 0.0)).b);
	float luma = dot(colour, vec3(0.299, 0.587, 0.114));
	colour = mix(colour, vec3(luma * 0.45, luma * 0.95, luma * 1.05), 0.6);
	colour *= 0.9 + 0.1 * sin(FRAGCOORD.y * 2.1);
	colour += vec3(0.02, 0.14, 0.18) * pow(fract(UV.y - TIME * 0.22), 18.0);
	vec2 cell = abs(fract(FRAGCOORD.xy / 80.0) - 0.5);
	colour += vec3(0.0, 0.07, 0.09) * step(0.492, max(cell.x, cell.y));
	float edge = distance(UV, vec2(0.5));
	colour *= 1.0 - smoothstep(0.42, 0.78, edge) * 0.65;
	COLOR = vec4(colour * boot + (noise(UV + fract(TIME)) - 0.5) * 0.05, 1.0);
}
