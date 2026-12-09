shader_type canvas_item;
render_mode unshaded;

uniform float intensity : hint_range(0.0, 1.0) = 0.5;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float phase = 0.0;

void fragment() {
	vec2 grid = vec2(8.0 + floor(intensity * 16.0), 5.0 + floor(intensity * 7.0));
	vec2 coord = UV * grid;
	vec2 cell = floor(coord);
	vec2 f = fract(coord) - 0.5;
	float seed = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float signal = 0.5 + 0.5 * sin(phase * 2.4 - cell.x * 0.65 + seed * 6.28);
	float learned = 1.0 - smoothstep(progress - 0.12, progress + 0.12, (cell.x + 0.5) / grid.x);
	float node = 1.0 - smoothstep(0.12, 0.25, length(f));
	float link = (1.0 - smoothstep(0.025, 0.065, abs(f.y))) * 0.30;
	vec3 base = vec3(0.045, 0.08, 0.115);
	vec3 active = mix(vec3(0.12, 0.34, 0.48), vec3(0.29, 0.88, 0.70), learned);
	vec3 color = base + active * (node * (0.25 + 0.65 * signal) + link * (0.3 + 0.7 * signal));
	COLOR = vec4(color, 1.0);
}
