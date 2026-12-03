class_name Wardrobe
extends RefCounted
## 옷장의 그림 재료: 코드로 찍는 픽셀아트 모자 6종과, 머리카락·의상 색만 바꾸는 염색 셰이더.

const HAT_IDS := ["hat_hood", "hat_wizard", "hat_feather", "hat_crown", "hat_dragon", "hat_cow"]

## 모자 그림(20x16). 한 글자 = 한 픽셀, '.'은 투명. 아래 PALETTE의 글자를 쓴다
const HATS := {
	"hat_hood": [
		"....................", "....................", "......kkkkkkkk......", ".....kbbbbbbbbk.....", "....kbbBBBBBBbbk....", "...kbbBBBBBBBBbbk...",
		"...kbBBBBBBBBBBbk...", "..kbbBBBBBBBBBBbbk..", "..kbBBk......kBBbk..", "..kbBk........kBbk..", "..kbBk........kBbk..", "..kbbk........kbbk..",
		"...kbk........kbk...", "...kk..........kk...", "....................", "...................."],
	"hat_wizard": [
		"...........kk.......", "..........kppk......", ".........kpPpk......", "........kpPPpk......", "........kpPPpk......", ".......kpPPPpk......",
		"......kpPPyPPpk.....", "......kpPPPPPpk.....", ".....kpPPPPPPPpk....", ".....kyyyyyyyyyk....", "..kkkpPPPPPPPPPpkkk.", ".kppppppppppppppppk.",
		"..kkkkkkkkkkkkkkkk..", "....................", "....................", "...................."],
	"hat_feather": [
		"..............kk....", ".............kwwk...", "............kwWwk...", "...........kwWwk....", "......kkkkkkwWk.....", ".....kgggggkwk......",
		"....kgGGGGGgkk......", "...kgGGGGGGGgk......", "...kgGGGGGGGgk......", "...krrrrrrrrrk......", ".kkgggggggggggkkk...", "kgggggggggggggggk...",
		".kkkkkkkkkkkkkkk....", "....................", "....................", "...................."],
	"hat_crown": [
		"....................", "....................", "....................", "....................", "...k....kk....k.....", "..kyk..kyyk..kyk....",
		"..kyyk.kyyk.kyyk....", "..kyYykyYYykyYyk....", "..kyYYyYYYYyYYyk....", "..kyYYRYYcYYRYyk....", "..kyYYYYYYYYYYyk....", "..kyyyyyyyyyyyyk....",
		"...kkkkkkkkkkkk.....", "....................", "....................", "...................."],
	"hat_dragon": [
		"..k..............k..", ".kwk............kwk.", ".kwwk..........kwwk.", "..kwwk........kwwk..", "..kwWwkkkkkkkkwWwk..", "...kwwkddddddkwwk...",
		"....kkddDDDDddkk....", "....kdDDDDDDDDdk....", "...kdDDDDRRDDDDdk...", "...kdDDDDDDDDDDdk...", "...kdDk......kDdk...", "...kddk......kddk...",
		"....kk........kk....", "....................", "....................", "...................."],
	"hat_cow": [
		"..kk............kk..", ".kwwk..........kwwk.", ".kwwwk........kwwwk.", "..kwwkkkkkkkkkkwwk..", "..kkyyyyyyyyyyyykk..", "..kyYYYYkkYYYYYYyk..",
		"..kyYYYkkkkYYYYYyk..", "..kyYYYYkkYYYkkYyk..", "..kyYkYYYYYYkkkkyk..", "..kyYYYYYYYYYkkYyk..", "..kyYk........kYyk..", "..kyyk........kyyk..",
		"...kk..........kk...", "....................", "....................", "...................."],
}
const PALETTE := {
	"k": Color(0.07, 0.06, 0.08), "b": Color(0.36, 0.3, 0.22), "B": Color(0.55, 0.46, 0.33), "p": Color(0.3, 0.2, 0.5), "P": Color(0.48, 0.34, 0.75),
	"y": Color(0.8, 0.6, 0.15), "Y": Color(1.0, 0.85, 0.3), "g": Color(0.2, 0.4, 0.25), "G": Color(0.32, 0.6, 0.38), "r": Color(0.7, 0.2, 0.2),
	"R": Color(0.95, 0.25, 0.25), "w": Color(0.82, 0.8, 0.74), "W": Color(1.0, 1.0, 0.96), "c": Color(0.35, 0.8, 1.0), "d": Color(0.35, 0.12, 0.14),
	"D": Color(0.62, 0.2, 0.2),
}

## 기본 주인공 그림의 색 분포(실측)에 맞춘 염색 셰이더.
##   머리카락: 청록빛 녹색(색조 0.43~0.59)            의상·망토: 붉은 망토(색조 0.88~1.0)와 어두운 갈색 옷(색조 0~0.065, 명도 0.17~0.38, 채도 0.24 미만)
##   건드리지 않는 것: 피부(색조 0.04~0.09, 명도 0.4 이상) · 남색 외곽선(색조 0.60~0.75) · 얼굴 윤곽의 짙은 선(명도 0.17 이하)
const DYE_SHADER := """
shader_type canvas_item;
uniform vec4 hair : source_color = vec4(0.0);
uniform vec4 cloth : source_color = vec4(0.0);
vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}
vec3 tint(vec3 src, vec3 to) {
	vec3 t = rgb2hsv(to);
	// 원래 그림의 명암(어두운 0.08 ~ 밝은 0.48)은 살리고, 염색약의 밝기만큼 전체를 올리거나 내린다
	float n = clamp((src.z - 0.08) / 0.4, 0.0, 1.0);
	return hsv2rgb(vec3(t.x, t.y, mix(0.42, 1.0, n) * (0.2 + 0.8 * t.z)));
}
varying vec4 tint_in;
void vertex() { tint_in = COLOR; }      // fragment의 COLOR에는 이미 텍스처 색이 곱해져 있어, 꼭짓점 색만 따로 넘긴다
void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 h = rgb2hsv(base.rgb);
	vec3 rgb = base.rgb;
	if (h.z > 0.08 && h.y > 0.08) {
		bool is_hair = h.x > 0.43 && h.x < 0.59;
		// 갈색 옷: 어둡고 채도가 낮다(얼굴 윤곽선은 채도가 더 높거나 더 어둡다). 붉은 망토: 색조 0.88~1.0
		bool is_cloth = ((h.x < 0.065 || h.x > 0.86) && h.z > 0.17 && h.z < 0.38 && h.y < 0.24) || (h.x > 0.88 && h.y > 0.32 && h.z > 0.14);
		if (hair.a > 0.5 && is_hair) { rgb = tint(h, hair.rgb); }
		else if (cloth.a > 0.5 && is_cloth) { rgb = tint(h, cloth.rgb); }
	}
	COLOR = vec4(rgb, base.a) * tint_in;
}
"""

static var _hat_tex: Dictionary = {}
static var _shader: Shader


static func hat_texture(id: String) -> Texture2D:
	if not HATS.has(id):
		return null
	if not _hat_tex.has(id):
		var rows: Array = HATS[id]
		var img := Image.create(20, rows.size(), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in mini(20, String(rows[y]).length()):
				var ch: String = rows[y][x]
				if PALETTE.has(ch):
					img.set_pixel(x, y, PALETTE[ch])
		_hat_tex[id] = ImageTexture.create_from_image(img)
	return _hat_tex[id]


static func dye_material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = DYE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	return m


static func dye_color(id: String) -> Color:
	var dyes: Dictionary = Game.combat["gear"]["dyes"]
	if not dyes.has(id):
		return Color(0, 0, 0, 0)
	var c := Color(String(dyes[id]["color"]))
	c.a = 1.0
	return c
