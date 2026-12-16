// 빠를 때 화면 가장자리가 흐려지고 어두워지는 효과 (속도감)
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r = length(c);
	vec3 col = vec3(0.0);
	float s = amount * 0.06 * smoothstep(0.1, 0.6, r);
	for (int i = 0; i < 8; i++) {
		col += textureLod(screen_tex, uv - c * s * float(i) / 7.0, 0.0).rgb;
	}
	col /= 8.0;
	float vig = smoothstep(0.95, 0.35, r);
	col *= mix(1.0, vig, 0.18 + amount * 0.3);
	COLOR = vec4(col, 1.0);
}
