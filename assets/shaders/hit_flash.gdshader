shader_type canvas_item;
// 피격 시 하얗게 번쩍이고, 상태이상에 걸리면 그 원소 색으로 물든다.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 base = COLOR;
	vec4 c = texture(TEXTURE, UV);
	c.rgb *= base.rgb;
	c.a *= base.a;
	c.rgb = mix(c.rgb, c.rgb * 0.45 + tint.rgb * 0.75, tint_amount);
	c.rgb = mix(c.rgb, vec3(1.0), flash);
	COLOR = c;
}
