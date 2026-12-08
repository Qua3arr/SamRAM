shader_type canvas_item;
render_mode unshaded;
varying vec4 vertex_tint;
uniform sampler2D blink_tex : filter_linear;
uniform float blink_amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D angry_tex : filter_linear;
uniform float angry_amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D surprised_tex : filter_linear;
uniform float surprised_amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D chew_tex : filter_linear;
uniform float chew_amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D focus_tex : filter_linear;
uniform float focus_amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D sleep_tex : filter_linear;
uniform float sleep_amount : hint_range(0.0, 1.0) = 0.0;
// A pose can use amounts such as 0.65 or 0.85 as its resting value.
// Treat those as complete expressions, not permanent translucent overlays.
// Only the short interval between the two thresholds is a soft transition.
float expression_weight(float amount) {
    return smoothstep(0.20, 0.64, clamp(amount, 0.0, 1.0));
}
void vertex() { vertex_tint = COLOR; }
void fragment() {
    vec4 base = texture(TEXTURE, UV);
    float focus = expression_weight(focus_amount);
    float chew = expression_weight(chew_amount);
    float surprise = expression_weight(surprised_amount);
    float anger = expression_weight(angry_amount);
    float sleep = expression_weight(sleep_amount);
    float total = focus + chew + surprise + anger + sleep;
    float neutral = max(0.0, 1.0 - total);
    // Normalized blend also handles transitions between two active expressions.
    vec3 rgb = base.rgb * neutral;
    rgb += texture(focus_tex, UV).rgb * focus;
    rgb += texture(chew_tex, UV).rgb * chew;
    rgb += texture(surprised_tex, UV).rgb * surprise;
    rgb += texture(angry_tex, UV).rgb * anger;
    rgb += texture(sleep_tex, UV).rgb * sleep;
    rgb /= max(1.0, total);
    // Blink locally so it does not replace the current mouth or blush.
    vec2 p = UV * vec2(298.0, 385.0);
    float eye_mask = 1.0 - smoothstep(0.82, 1.15, length((p - vec2(218.0, 160.0)) / vec2(85.0, 47.0)));
    float blink = smoothstep(0.16, 0.78, blink_amount) * (1.0 - sleep) * eye_mask;
    rgb = mix(rgb, texture(blink_tex, UV).rgb, blink);
    COLOR = vec4(rgb, base.a) * vertex_tint;
}
