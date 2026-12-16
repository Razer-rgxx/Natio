shader_type sky;
// 맑은 오후 하늘: 위는 짙은 파랑, 지평선은 옅은 하늘색, 해 둘레 빛, 뭉게구름

uniform vec3 zenith : source_color = vec3(0.13, 0.33, 0.74);
uniform vec3 horizon : source_color = vec3(0.62, 0.76, 0.90);
uniform vec3 ground : source_color = vec3(0.30, 0.30, 0.28);
uniform float energy = 1.25;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform float cover = 0.56;

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(h, 0.0, 1.0), 0.5));
	if (h < 0.0) {
		col = mix(horizon * 0.92, ground, clamp(-h * 5.0, 0.0, 1.0));
	}
	float sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
	vec3 sunc = LIGHT0_COLOR * LIGHT0_ENERGY;
	col += sunc * (pow(sd, 8.0) * 0.18 + pow(sd, 90.0) * 0.5);
	if (h > 0.0) {
		vec2 uv = d.xz / (h + 0.12) * 0.22 + vec2(0.31, 0.17);
		float n = texture(clouds, uv).r * 0.7 + texture(clouds, uv * 2.7 + 0.37).r * 0.3;
		float c = smoothstep(cover, cover + 0.2, n) * smoothstep(0.0, 0.18, h);
		float thick = smoothstep(cover + 0.05, cover + 0.35, n);
		vec3 cc = mix(vec3(1.0, 0.99, 0.97), vec3(0.66, 0.71, 0.79), thick * 0.8);
		cc += sunc * pow(sd, 6.0) * 0.35;
		col = mix(col, cc, c * 0.92);
	}
	col += sunc * smoothstep(0.99955, 0.9998, dot(d, LIGHT0_DIRECTION)) * 40.0;
	COLOR = col * energy;
}
