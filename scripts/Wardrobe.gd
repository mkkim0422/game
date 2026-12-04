class_name Wardrobe
extends RefCounted
## 옷장의 그림 재료: 코드로 찍는 픽셀아트 모자 9종(드랍 6종 + 전직 기념 3종: 기사 지휘관 투구·호크아이 정찰 후드·대마법사 모자)과, 머리카락·의상 색만 바꾸는 염색(마스크 기반).

const HAT_IDS := ["hat_hood", "hat_wizard", "hat_feather", "hat_crown", "hat_dragon", "hat_cow", "hat_knight", "hat_hawkeye", "hat_archmage"]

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
	# 전직 기념 3종(전직의 제단에서 의식을 치르면 열린다)
	"hat_knight": [      # 기사 지휘관 투구: 강철 투구 + 붉은 깃 장식 + 금테 + 볼 가리개
		".........rr.........", "........rRRr........", ".......rRRRRr.......", "......krRRRRrk......", ".....kssrRRrssk.....", "....ksSSSrrSSSsk....",
		"...ksSSSSSSSSSSsk...", "...ksSSSSSSSSSSsk...", "...kyyyyyyyyyyyyk...", "...ksSk......kSsk...", "...ksSk......kSsk...", "...kssk......kssk...",
		"....kk........kk....", "....................", "....................", "...................."],
	"hat_hawkeye": [     # 호크아이 정찰 후드: 짙은 녹색 후드 + 매 깃털 + 금 브로치
		"...............kk...", "..............kwWk..", ".............kwWk...", "......kkkkkkkkWk....", ".....kggggggggkk....", "....kgGGGGGGGGgk....",
		"...kgGGGGGGGGGGgk...", "..kggGGGGGGGGGGggk..", "..kgGGk......kGGgk..", "..kgGk........kGgk..", "..kgGk........kGgk..", "..kggk........kggk..",
		"...kgky......ykgk...", "...kk..........kk...", "....................", "...................."],
	"hat_archmage": [    # 대마법사 모자: 끝이 꺾인 높은 남색 모자 + 별 + 푸른 보석 + 금띠
		"............kkk.....", "...........kaaak....", "..........kaAAkk....", ".........kaAAk......", ".........kaAAk......", "........kaAYAak.....",
		".......kaAAAAAk.....", ".......kaAAYAAak....", "......kaAAAAAAAk....", "......kyyycyyyyk....", "..kkkkaAAAAAAAAkkkk.", ".kaaaaaaaaaaaaaaaak.",
		"..kkkkkkkkkkkkkkkk..", "....................", "....................", "...................."],
}
const PALETTE := {
	"s": Color(0.45, 0.48, 0.56), "S": Color(0.72, 0.76, 0.84), "a": Color(0.14, 0.18, 0.42), "A": Color(0.24, 0.32, 0.68),
	"k": Color(0.07, 0.06, 0.08), "b": Color(0.36, 0.3, 0.22), "B": Color(0.55, 0.46, 0.33), "p": Color(0.3, 0.2, 0.5), "P": Color(0.48, 0.34, 0.75),
	"y": Color(0.8, 0.6, 0.15), "Y": Color(1.0, 0.85, 0.3), "g": Color(0.2, 0.4, 0.25), "G": Color(0.32, 0.6, 0.38), "r": Color(0.7, 0.2, 0.2),
	"R": Color(0.95, 0.25, 0.25), "w": Color(0.82, 0.8, 0.74), "W": Color(0.95, 0.95, 0.92), "c": Color(0.35, 0.8, 1.0), "d": Color(0.35, 0.12, 0.14),
	"D": Color(0.62, 0.2, 0.2),
}

## 염색: 그림마다 딸린 마스크(assets/sprites/dye_masks/<같은 파일 이름>.png)가 칠해진 픽셀만 물들인다.
##   마스크 빨강 = 머리카락, 초록 = 의상·망토, 파랑 = 금속(판금처럼 채도를 낮춰 물들일 곳). 피부·외곽선·금장식은 마스크에 없어 그대로 남는다.
##   마스크는 tools/build_dye_masks.py가 외형별 규칙으로 만든다(방랑자·판금·순찰자·그림자·비전 로브 모두). 예전의 색조 범위 셰이더는
##   기본 외형의 색에만 맞아 다른 외형에서 얼룩이 졌다. 그림이 48x48이라 셰이더 없이 한 번 구워 두고 쓴다.
const MASK_DIR := "res://assets/sprites/dye_masks/"

static var _hat_tex: Dictionary = {}
static var _dyed: Dictionary = {}      # "그림 경로" -> 염색한 ImageTexture (지금 고른 색 조합 것만 들고 있는다)
static var _dyed_combo := ""


## dye(머리 염색약 = 포인트 천)를 주면 모자 천 부분(외곽선 k·금 y/Y·보석 c·깃털 w/W 말고)을 그 색으로 물들인다
static func hat_texture(id: String, dye := "") -> Texture2D:
	if not HATS.has(id):
		return null
	var key := id + "|" + dye
	if not _hat_tex.has(key):
		var to := dye_color(dye)
		var rows: Array = HATS[id]
		var img := Image.create(20, rows.size(), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in mini(20, String(rows[y]).length()):
				var ch: String = rows[y][x]
				if PALETTE.has(ch):
					var c: Color = PALETTE[ch]
					if to.a > 0.5 and not "kyYcwW".contains(ch):
						c = Color.from_hsv(to.h, to.s * (0.55 if "sS".contains(ch) else 1.0), clampf(c.v * 0.55 + to.v * 0.45, 0.0, 0.95))
					img.set_pixel(x, y, c)
		_hat_tex[key] = ImageTexture.create_from_image(img)
	return _hat_tex[key]


## tex에 머리(hair)·의상(cloth) 염색을 입힌 그림. 염색이 없거나 마스크가 없는 그림은 tex를 그대로 돌려준다
static func dyed(tex: Texture2D, hair: String, cloth: String) -> Texture2D:
	if tex == null or (hair == "" and cloth == ""):
		return tex
	var combo := hair + "|" + cloth
	if combo != _dyed_combo:
		_dyed_combo = combo
		_dyed.clear()
	var path := tex.resource_path
	if _dyed.has(path):
		return _dyed[path]
	var out: Texture2D = tex
	var mask_path := MASK_DIR + path.get_file()
	if path != "" and ResourceLoader.exists(mask_path):
		var src := tex.get_image()
		var mask := (load(mask_path) as Texture2D).get_image()
		if src != null and mask != null and not src.is_empty() and src.get_size() == mask.get_size():
			out = ImageTexture.create_from_image(_tint_image(src, mask, dye_color(hair), dye_color(cloth)))
	_dyed[path] = out
	return out


## 마스크가 가리키는 픽셀의 색조·채도를 염색약 색으로 바꾼다. 원래 그림의 명암은 그대로 살린다:
## 그 부위에서 가장 어두운 곳~가장 밝은 곳을 0~1로 펴서 염색약 밝기에 맞춰 다시 입힌다(tools/build_dye_masks.py의 미리보기와 같은 계산)
static func _tint_image(src: Image, mask: Image, hair: Color, cloth: Color) -> Image:
	var img: Image = src.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var m: Image = mask.duplicate()
	if m.is_compressed():
		m.decompress()
	m.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for part in [[0, hair], [1, cloth]]:
		var to: Color = part[1]
		if to.a < 0.5:
			continue
		var cells: Array = []
		var values: Array = []
		for y in h:
			for x in w:
				var mk := m.get_pixel(x, y)
				if (mk.r if part[0] == 0 else mk.g) > 0.5 and img.get_pixel(x, y).a > 0.5:
					cells.append(Vector2i(x, y))
					values.append(img.get_pixel(x, y).v)
		if cells.is_empty():
			continue
		var sorted := values.duplicate()
		sorted.sort()
		var lo: float = sorted[int((sorted.size() - 1) * 0.04)]
		var hi: float = sorted[int((sorted.size() - 1) * 0.96)]
		var span := maxf(0.05, hi - lo)
		for i in cells.size():
			var c: Vector2i = cells[i]
			var n := clampf((float(values[i]) - lo) / span, 0.0, 1.0)
			var sat := to.s * (0.55 if m.get_pixelv(c).b > 0.5 else 1.0)
			var px := Color.from_hsv(to.h, sat, (0.42 + 0.58 * n) * (0.2 + 0.8 * to.v), img.get_pixelv(c).a)
			img.set_pixelv(c, px)
	return img


static func dye_color(id: String) -> Color:
	var dyes: Dictionary = Game.combat["gear"]["dyes"]
	if not dyes.has(id):
		return Color(0, 0, 0, 0)
	var c := Color(String(dyes[id]["color"]))
	c.a = 1.0
	return c
