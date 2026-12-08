shader_type canvas_item;
render_mode unshaded;
varying vec4 vertex_tint;
uniform sampler2D neutral_tex : filter_linear;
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
uniform sampler2D talk_tex : filter_linear;
uniform float talk_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 look_offset = vec2(0.0, 0.0);

float expression_weight(float amount) {
    return smoothstep(0.20, 0.64, clamp(amount, 0.0, 1.0));
}

vec3 face_rgb(vec2 uv) {
    vec4 base = texture(neutral_tex, uv);
    float focus = expression_weight(focus_amount);
    float chew = expression_weight(chew_amount);
    float surprise = expression_weight(surprised_amount);
    float anger = expression_weight(angry_amount);
    float sleep = expression_weight(sleep_amount);
    float total = focus + chew + surprise + anger + sleep;
    float neutral = max(0.0, 1.0 - total);
    vec3 rgb = base.rgb * neutral;
    rgb += texture(focus_tex, uv).rgb * focus;
    rgb += texture(chew_tex, uv).rgb * chew;
    rgb += texture(surprised_tex, uv).rgb * surprise;
    rgb += texture(angry_tex, uv).rgb * anger;
    rgb += texture(sleep_tex, uv).rgb * sleep;
    rgb /= max(1.0, total);

    vec2 p = uv * vec2(298.0, 385.0);
    // Do not mix talking with sleep, chewing or a startled expression.
    float talk = smoothstep(0.28, 0.72, talk_amount) * (1.0 - max(max(chew, surprise), max(sleep, anger)));
    float mouth_mask = 1.0 - smoothstep(0.80, 1.0, length((p - vec2(233.0, 252.0)) / vec2(51.0, 31.0)));
    // The local mouth patch never replaces the eyes or cheeks.
    rgb = clamp(rgb + (texture(talk_tex, uv).rgb - base.rgb) * talk * mouth_mask, vec3(0.0), vec3(1.0));
    float eye_mask = 1.0 - smoothstep(0.82, 1.15, length((p - vec2(218.0, 160.0)) / vec2(85.0, 47.0)));
    float blink = smoothstep(0.16, 0.78, blink_amount) * (1.0 - sleep) * eye_mask;
    rgb = mix(rgb, texture(blink_tex, uv).rgb, blink);
    return rgb;
}

void vertex() {
    vertex_tint = COLOR;
}

void fragment() {
    vec4 base = texture(TEXTURE, UV);
    float sleep = expression_weight(sleep_amount);

    vec2 p = UV * vec2(298.0, 385.0);
    float iris_l = 1.0 - smoothstep(0.78, 1.02, length((p - vec2(193.0, 171.0)) / vec2(15.0, 12.0)));
    float iris_r = 1.0 - smoothstep(0.78, 1.02, length((p - vec2(257.0, 166.0)) / vec2(12.0, 12.0)));
    float iris_mask = max(iris_l, iris_r) * (1.0 - sleep) * (1.0 - smoothstep(0.15, 0.70, blink_amount));
    vec2 uv_offset = clamp(look_offset, vec2(-4.0, -3.0), vec2(4.0, 3.0)) / vec2(298.0, 385.0);
    // Local UV warp, not two translucent iris images.
    vec3 rgb = face_rgb(UV - uv_offset * iris_mask);

    COLOR = vec4(rgb, base.a) * vertex_tint;
}
