class_name BlessingSelectUI
extends Control
## 축복 3지선다 — 석조 타로카드. 카드 3장이 동시에 0.15초 만에 떠오르고(뒤집기 없음),
## 등급은 위쪽 로마 숫자·이름 글자색으로만 구분한다. 마우스를 올리면 8px 떠오르며 1.05배,
## 클릭하면 picked(번호)를 내보낸다. 숫자 키는 DungeonRun이 받아 같은 길로 처리한다.

signal picked(index: int)

const SCENE := "res://scenes/BlessingSelectUI.tscn"
const FRAME := preload("res://assets/ui/tarot/tarot_frame.png")
const ART := "res://assets/ui/tarot/%s.png"
const LAYOUT := "res://assets/ui/tarot/tarot_layout.json"
## 등급 글자색: 일반 흰색 / 희귀 하늘색 / 전설 주황색 / 신화 금색 (데이터의 epic은 전설 색을 쓴다)
const RARITY_TEXT := {"common": Color(0.96, 0.96, 0.98), "rare": Color(0.5, 0.82, 1.0), "epic": Color(1.0, 0.62, 0.25),
	"legendary": Color(1.0, 0.62, 0.25), "mythic": Color(1.0, 0.85, 0.35)}
const ROMAN := ["I", "II", "III", "IV", "V"]
const CARD_W := 170.0
const GAP := 14.0
const TOP := 36.0
const POP_TIME := 0.15
const INK := Color(0.2, 0.14, 0.08)

var offer: Array = []
var _cards: Array = []
var _glows: Array = []
var _hover := -1
var _detail: Label
var _done := false


static func open(parent: Node, list: Array) -> BlessingSelectUI:
	var ui: BlessingSelectUI = load(SCENE).instantiate()
	ui.offer = list
	parent.add_child(ui)
	return ui


func _ready() -> void:
	size = Vector2(640, 360)      # 부모(HUD)가 CanvasLayer라 앵커 대신 화면 크기를 직접 준다
	var dim := ColorRect.new()
	dim.color = Color(0.32, 0.24, 0.16, 0.42)      # 밝은 테마: 따뜻한 옅은 베일
	dim.size = size
	add_child(dim)
	var title := Game.label("에테르의 축복 — 한 장을 고르세요", 12, Color(0.6, 0.95, 1.0))
	title.add_theme_font_override("font", Game.BOLD)
	title.size = Vector2(640, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 3)
	add_child(title)

	var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var n := offer.size()
	var gap := GAP if n <= 3 else 6.0      # 도박사의 가호로 4장이 되면 간격을 줄여 카드를 덜 좁힌다
	var w := minf(CARD_W, (628.0 - (n - 1) * gap) / n)
	var k: float = w / float(lay["size"][0])
	var h: float = float(lay["size"][1]) * k
	var x0 := (640.0 - (n * w + (n - 1) * gap)) * 0.5
	for i in n:
		_build_card(i, Rect2(x0 + i * (w + gap), TOP, w, h), k, lay)

	var strip := ColorRect.new()      # 아래 설명 두 줄이 전투 HUD 글자와 겹쳐 보이지 않게 가린다
	strip.color = Color(Game.CREAM, 0.95)
	strip.position = Vector2(0, TOP + h + 2)
	strip.size = Vector2(640, 360.0 - (TOP + h + 2))
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	_detail = Game.label("", 12, Color(0.92, 0.93, 0.98))
	_detail.size = Vector2(640, 16)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.position = Vector2(0, TOP + h + 4)
	add_child(_detail)
	var hint := Game.label("숫자 키 %s  또는  클릭" % " · ".join(range(1, n + 1).map(func(v) -> String: return str(v))), 12, Color(1, 1, 1, 0.55))
	hint.size = Vector2(640, 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, TOP + h + 19)
	add_child(hint)
	_show_detail(-1)
	Sfx.play("card")
	if Game.dev.has("hovercard"):      # 개발용: 마우스 없이 떠오른 카드 모양을 확인한다
		get_tree().create_timer(POP_TIME + 0.05).timeout.connect(_set_hover.bind(int(Game.dev["hovercard"]) % n))


func _build_card(i: int, rect: Rect2, k: float, lay: Dictionary) -> void:
	var b: Dictionary = offer[i]
	var color: Color = RARITY_TEXT.get(b["rarity"], Color.WHITE)
	var card := Control.new()
	card.position = rect.position
	card.size = rect.size
	card.pivot_offset = rect.size * 0.5
	card.set_meta("home", rect.position)
	add_child(card)

	# 떠오른 카드의 은은한 테두리 빛(평소에는 안 보인다)
	var glow := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(color, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(color, 0.45)
	sb.shadow_size = 6
	glow.add_theme_stylebox_override("panel", sb)
	glow.position = Vector2(-1, -1)
	glow.size = rect.size + Vector2(2, 2)
	glow.modulate.a = 0.0
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(glow)
	_glows.append(glow)

	var frame := TextureRect.new()
	frame.texture = FRAME
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.size = rect.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(frame)

	# 가운데 어두운 창: 위쪽은 로마 숫자·이름, 아래쪽은 아르카나 일러스트
	var win: Array = lay["window"]
	var wr := Rect2(float(win[0]) * k, float(win[1]) * k, float(win[2] - win[0]) * k, float(win[3] - win[1]) * k)
	var art_side := wr.size.x
	var art_path: String = ART % b.get("art", "")
	if ResourceLoader.exists(art_path):
		var art := TextureRect.new()
		art.texture = load(art_path)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.position = Vector2(wr.position.x, wr.end.y - art_side)
		art.size = Vector2(art_side, art_side)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(art)
	var line := ColorRect.new()
	line.color = Color(0.45, 0.4, 0.34, 0.9)
	line.position = Vector2(wr.position.x, wr.end.y - art_side - 1)
	line.size = Vector2(wr.size.x, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(line)
	var head_h := wr.size.y - art_side - 1
	var num := Game.label(ROMAN[i] if i < ROMAN.size() else str(i + 1), 12, color)
	num.add_theme_font_override("font", Game.BOLD)
	num.position = Vector2(wr.position.x, wr.position.y + head_h * 0.5 - 16)
	num.size = Vector2(wr.size.x, 15)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(num)
	var name_l := Game.label(b["name"], 12, color)
	name_l.add_theme_font_override("font", Game.BOLD)
	name_l.position = Vector2(wr.position.x, wr.position.y + head_h * 0.5)
	name_l.size = Vector2(wr.size.x, 15)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	card.add_child(name_l)

	# 아래 석조 명판: 짧은 효과 설명
	var pl: Array = lay["plate"]
	var pr := Rect2(float(pl[0]) * k, float(pl[1]) * k, float(pl[2] - pl[0]) * k, float(pl[3] - pl[1]) * k)
	var eff := Game.label(b.get("short", b["effect"]), 12, INK)
	eff.add_theme_constant_override("line_spacing", 0)
	eff.clip_text = true      # 크기를 고정해 가운데 정렬을 지킨다. 좁은 4장 배치에서도 글자가 잘리지 않게 좌우로 6px 여유를 준다
	eff.position = pr.position - Vector2(6, 0)
	eff.size = pr.size + Vector2(12, 0)
	eff.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eff.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(eff)

	for child in card.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_entered.connect(_set_hover.bind(i))
	card.mouse_exited.connect(_clear_hover.bind(i))
	card.gui_input.connect(_on_card_input.bind(i))

	# 세 장이 동시에 0.15초 만에 0.85 → 1.0 으로 떠오른다
	card.scale = Vector2(0.85, 0.85)
	card.modulate.a = 0.0
	var tw := card.create_tween().set_parallel(true)
	tw.tween_property(card, "scale", Vector2.ONE, POP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, POP_TIME * 0.8)
	_cards.append(card)


func _on_card_input(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not _done:
		picked.emit(i)


func _set_hover(i: int) -> void:
	if _done or i == _hover:
		return
	if _hover >= 0:
		_rest(_hover)
	_hover = i
	var card: Control = _cards[i]
	card.z_index = 1
	var home: Vector2 = card.get_meta("home")
	var tw := card.create_tween().set_parallel(true)
	tw.tween_property(card, "position:y", home.y - 8.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2(1.05, 1.05), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var glow: Panel = _glows[i]
	var gt := glow.create_tween().set_loops()      # 은은하게 숨 쉬는 빛
	glow.set_meta("tween", gt)
	gt.tween_property(glow, "modulate:a", 0.95, 0.12 if glow.modulate.a < 0.1 else 0.6).set_trans(Tween.TRANS_SINE)
	gt.tween_property(glow, "modulate:a", 0.5, 0.6).set_trans(Tween.TRANS_SINE)
	_show_detail(i)
	Sfx.play("ui", 1.5)


func _clear_hover(i: int) -> void:
	if _done or _hover != i:
		return
	_rest(i)
	_hover = -1
	_show_detail(-1)


func _rest(i: int) -> void:
	var card: Control = _cards[i]
	card.z_index = 0
	var home: Vector2 = card.get_meta("home")
	var tw := card.create_tween().set_parallel(true)
	tw.tween_property(card, "position:y", home.y, 0.08)
	tw.tween_property(card, "scale", Vector2.ONE, 0.08)
	var glow: Panel = _glows[i]
	if glow.has_meta("tween"):
		(glow.get_meta("tween") as Tween).kill()
	glow.create_tween().tween_property(glow, "modulate:a", 0.0, 0.08)


## 아래 한 줄: 떠오른 카드의 전체 효과 설명과 보유 수
func _show_detail(i: int) -> void:
	if i < 0:
		_detail.text = "카드에 마우스를 올리면 자세한 효과가 보입니다"
		_detail.modulate = Color(1, 1, 1, 0.45)
		return
	var b: Dictionary = offer[i]
	var have := int(Game.run.get("blessings", {}).get(b["id"], 0))
	_detail.text = "%s   (%s)" % [b["effect"], ("보유 %d → %d" % [have, have + 1]) if have > 0 else "새 축복"]
	_detail.modulate = Color.WHITE


## 선택 확정: 고른 카드가 짧게 번쩍이고 창 전체가 바로 사라진다(게임은 이미 전투로 돌아가 있다)
func confirm(i: int) -> void:
	if _done:
		return
	_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in _cards:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card: Control = _cards[i]
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 0.92, 0.85)
	flash.size = card.size
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flash.material = add
	card.add_child(flash)
	Sfx.play("confirm")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(flash, "color:a", 0.0, 0.14)
	tw.tween_property(card, "scale", Vector2(1.1, 1.1), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 0.0, 0.1).set_delay(0.08)
	tw.chain().tween_callback(queue_free)
