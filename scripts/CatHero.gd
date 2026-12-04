class_name CatHero
extends RefCounted
## 고양이 용사 그림(tools/build_cat_hero.py가 만든 프레임 시트)을 잘라 방향·모션별 텍스처로 돌려준다.
##   외형(wanderer·plate·ranger·shadow·arcane) × 성별마다 시트 한 장 + 같은 자리의 염색 마스크 한 장.
##   염색은 시트 통째로 한 번 굽는다(Wardrobe._tint_image와 같은 계산): 빨강 = 포인트 천(머리 염색약), 초록 = 의상(의상 염색약).
##   털·눈·수염·외곽선·금장식은 마스크에 없어 색이 변하지 않는다.

const DIR := "res://assets/sprites/cat/"
const LOOKS := ["wanderer", "plate", "ranger", "shadow", "arcane"]
## Player가 쓰는 묶음: 걷기 2장·대기 2장(꼬리 살랑·눈 깜빡)·공격 2장·대시 2장·도약 1장씩
const SETS := {
	"down": ["down_walk0", "down_walk1"], "up": ["up_walk0", "up_walk1"], "side": ["side_walk0", "side_walk1"],
	"down_idle": ["down_idle0", "down_idle1"], "up_idle": ["up_idle0", "up_idle1"], "side_idle": ["side_idle0", "side_idle1"],
	"attack": ["attack0", "attack1"], "dash": ["dash0", "dash1"],
	"jump_down": ["jump_down", "jump_down"], "jump_up": ["jump_up", "jump_up"], "jump_side": ["jump_side", "jump_side"],
}

const BODY := "male"      # 주인공은 고양이 용사(치즈냥) 한 명. 그림 파일 이름(cat_<외형>_male.png)에만 남은 꼬리표다 — 성별 선택은 없다
static var _meta: Dictionary = {}
static var _cache: Dictionary = {}       # "외형|성별|머리염색|의상염색" -> {묶음: [텍스처, 텍스처]}
static var _ears: Dictionary = {}


static func meta() -> Dictionary:
	if _meta.is_empty():
		_meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "cat_meta.json"))
	return _meta


static func look_id(look: String) -> String:
	return look if LOOKS.has(look) else "wanderer"


## 프레임 이름 -> 머리(모자 자리)가 기본 자리에서 옮겨 간 만큼(px, 오른쪽을 볼 때 기준)
static func head_offset(frame: String) -> Vector2:
	var h: Array = meta()["head"].get(frame, [0, 0])
	return Vector2(float(h[0]), float(h[1]))


static func frames(look: String, hair := "", cloth := "") -> Dictionary:
	look = look_id(look)
	var key := "%s|%s|%s" % [look, hair, cloth]
	if _cache.has(key):
		return _cache[key]
	if _cache.size() > 24:
		_cache.clear()
	var sheet: Image = (load(DIR + "cat_%s_%s.png" % [look, BODY]) as Texture2D).get_image()
	if sheet.is_compressed():
		sheet.decompress()
	sheet.convert(Image.FORMAT_RGBA8)
	if hair != "" or cloth != "":
		var mask: Image = (load(DIR + "cat_%s_%s_mask.png" % [look, BODY]) as Texture2D).get_image()
		sheet = _tint(sheet, mask, Wardrobe.dye_color(hair), Wardrobe.dye_color(cloth))
	var out := _slice(sheet)
	_cache[key] = out
	return out


## 모자를 썼을 때 모자 위에 겹치는 귀(같은 묶음 구조)
static func ears() -> Dictionary:
	if not _ears.has(BODY):
		var img: Image = (load(DIR + "cat_ears_%s.png" % BODY) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		_ears[BODY] = _slice(img)
	return _ears[BODY]


static func _slice(sheet: Image) -> Dictionary:
	var names: Array = meta()["frames"]
	var n := int(meta()["cell"])
	var tex := {}
	for i in names.size():
		tex[names[i]] = ImageTexture.create_from_image(sheet.get_region(Rect2i(i * n, 0, n, n)))
	var out := {}
	for set_name in SETS:
		out[set_name] = [tex[SETS[set_name][0]], tex[SETS[set_name][1]]]
	out["_names"] = {}
	for set_name in SETS:
		out["_names"][set_name] = SETS[set_name]
	return out


## 마스크 부위별로 따로 펴서 칠한다(포인트 천 · 의상). 의상 마스크의 금속(파랑)은 채도를 낮춘다
static func _tint(src: Image, mask: Image, hair: Color, cloth: Color) -> Image:
	var m: Image = mask.duplicate()
	if m.is_compressed():
		m.decompress()
	m.convert(Image.FORMAT_RGBA8)
	# 프레임마다 따로 펴면 프레임끼리 밝기가 달라져 깜빡인다 → 시트 전체를 한 번에
	return Wardrobe._tint_image(src, m, hair, cloth)
