shader_type canvas_item;
render_mode unshaded;

uniform float intensity : hint_range(0.0, 1.0) = 0.5;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float phase = 0.0;
uniform float real_mode : hint_range(0.0, 1.0) = 0.0;

float line_segment(vec2 p, vec2 a, vec2 b, float thickness) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
	return 1.0 - smoothstep(thickness, thickness * 1.85, length(pa - ba * h));
}

float node_glow(vec2 p, vec2 c, float r) {
	float d = length(p - c);
	return 1.0 - smoothstep(r, r * 1.9, d);
}

vec2 node_pos(float x, float idx, float count) {
	float y = (idx + 0.5) / count;
	float y_pad = mix(0.12, 0.07, step(5.0, count));
	y = mix(y_pad, 1.0 - y_pad, y);
	return vec2(x, y);
}

float pulse_on_segment(vec2 p, vec2 a, vec2 b, float t, float radius) {
	vec2 pos = mix(a, b, t);
	return 1.0 - smoothstep(radius, radius * 1.9, length(p - pos));
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * 2.0 - 1.0;
	float t = phase;
	float learned = smoothstep(-0.1, 0.2, progress - uv.x + 0.15);
	float act = clamp(0.35 + intensity * 0.75, 0.0, 1.2);

	vec3 bg_top = vec3(0.018, 0.045, 0.078);
	vec3 bg_bottom = vec3(0.028, 0.085, 0.125);
	vec3 color = mix(bg_top, bg_bottom, smoothstep(0.0, 1.0, uv.y));

	float vignette = 1.0 - 0.28 * dot(p * vec2(0.95, 1.12), p * vec2(0.95, 1.12));
	color *= clamp(vignette, 0.60, 1.0);

	float frame = smoothstep(0.0, 0.02, uv.x) * smoothstep(0.0, 0.02, uv.y) * smoothstep(0.0, 0.02, 1.0 - uv.x) * smoothstep(0.0, 0.02, 1.0 - uv.y);
	color *= mix(0.80, 1.0, frame);

	float micro_grid_x = (1.0 - smoothstep(0.0, 0.010, abs(fract(uv.x * 24.0) - 0.5))) * 0.08;
	float micro_grid_y = (1.0 - smoothstep(0.0, 0.016, abs(fract(uv.y * 12.0) - 0.5))) * 0.05;
	color += vec3(0.015, 0.045, 0.060) * (micro_grid_x + micro_grid_y);

	// Neural network layer layout
	const float x0 = 0.10;
	const float x1 = 0.34;
	const float x2 = 0.62;
	const float x3 = 0.88;

	vec3 line_color = mix(vec3(0.10, 0.26, 0.38), vec3(0.18, 0.82, 0.78), learned);
	vec3 pulse_color = mix(vec3(0.30, 0.55, 0.95), vec3(0.52, 0.98, 0.88), 0.6 + 0.4 * sin(t * 1.3));
	vec3 node_color = mix(vec3(0.16, 0.42, 0.58), vec3(0.42, 0.96, 0.82), learned);

	float network_lines = 0.0;
	float pulse_glow = 0.0;
	float node_sum = 0.0;
	
	// Layer 0 (4) -> Layer 1 (6)
	for (int i = 0; i < 4; i++) {
		vec2 a = node_pos(x0, float(i), 4.0);
		node_sum += node_glow(uv, a, 0.014);
		for (int j = 0; j < 6; j++) {
			vec2 b = node_pos(x1, float(j), 6.0);
			network_lines += line_segment(uv, a, b, 0.0035);
			float speed = 0.22 + float(i + j) * 0.013 + intensity * 0.10;
			float pulse_t = fract(t * speed + float(i * 7 + j * 3) * 0.073);
			pulse_glow += pulse_on_segment(uv, a, b, pulse_t, 0.012);
		}
	}

	// Layer 1 (6) -> Layer 2 (6)
	for (int i = 0; i < 6; i++) {
		vec2 a = node_pos(x1, float(i), 6.0);
		node_sum += node_glow(uv, a, 0.014);
		for (int j = 0; j < 6; j++) {
			vec2 b = node_pos(x2, float(j), 6.0);
			network_lines += line_segment(uv, a, b, 0.0033);
			float speed = 0.26 + float(i + j) * 0.011 + intensity * 0.12;
			float pulse_t = fract(t * speed + float(i * 5 + j * 11) * 0.051);
			pulse_glow += pulse_on_segment(uv, a, b, pulse_t, 0.010);
		}
	}

	// Layer 2 (6) -> Layer 3 (3)
	for (int i = 0; i < 6; i++) {
		vec2 a = node_pos(x2, float(i), 6.0);
		node_sum += node_glow(uv, a, 0.014);
		for (int j = 0; j < 3; j++) {
			vec2 b = node_pos(x3, float(j), 3.0);
			network_lines += line_segment(uv, a, b, 0.0038);
			float speed = 0.30 + float(i + j) * 0.016 + intensity * 0.15;
			float pulse_t = fract(t * speed + float(i * 3 + j * 13) * 0.081);
			pulse_glow += pulse_on_segment(uv, a, b, pulse_t, 0.013);
		}
	}
	for (int j = 0; j < 3; j++) {
		node_sum += node_glow(uv, node_pos(x3, float(j), 3.0), 0.015);
	}

	// Subtle classifier regions behind output layer
	float output_glow = exp(-10.0 * abs(uv.x - x3)) * (0.35 + 0.65 * learned);
	color += vec3(0.02, 0.10, 0.14) * output_glow;

	// Add all network elements
	color += line_color * network_lines * (0.06 + 0.12 * act);
	color += pulse_color * pulse_glow * mix(0.18, 0.28, real_mode) * act;
	color += node_color * node_sum * mix(0.22, 0.30, real_mode);

	// Bottom training timeline / learning band
	float band_y = 0.88;
	float band = smoothstep(0.09, 0.0, abs(uv.y - band_y));
	float trail = smoothstep(progress - 0.20, progress + 0.02, uv.x);
	float head = exp(-80.0 * abs(uv.x - progress));
	vec3 band_color = mix(vec3(0.08, 0.22, 0.30), vec3(0.30, 0.94, 0.82), trail);
	color += band_color * band * 0.28;
	color += vec3(0.38, 1.0, 0.90) * head * band * 0.36;

	// Real mode gets extra compute sparkles, virtual mode gets softer lab scan
	if (real_mode > 0.5) {
		float compute = 0.0;
		for (int i = 0; i < 8; i++) {
			float fi = float(i);
			vec2 c = vec2(fract(0.11 * fi + t * (0.03 + fi * 0.002)), 0.15 + 0.10 * fi + 0.02 * sin(t * 0.9 + fi));
			compute += exp(-48.0 * length((uv - c) * vec2(1.4, 5.2)));
		}
		color += vec3(0.25, 0.88, 0.95) * compute * 0.10;
	} else {
		float scan = exp(-70.0 * abs(uv.y - (0.20 + 0.58 * fract(t * 0.06))));
		color += vec3(0.16, 0.48, 0.70) * scan * 0.10;
	}

	color = clamp(color, vec3(0.0), vec3(1.0));
	COLOR = vec4(color, 1.0);
}
