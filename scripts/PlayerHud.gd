class_name PlayerHud
extends Control
## 마을과 던전에 늘 떠 있는 공용 HUD.
##   맨 아래 전체 폭 경험치 바(Lv.N  EXP n%) + 남은 스탯 포인트가 있으면 깜빡이는 [스탯 +N] 버튼
##   오른쪽 위 골드(동전 아이콘, 쉼표, 숫자가 굴러 올라감)
##   왼쪽 아래 획득 로그(최대 4줄, 3초 뒤 사라짐) — Game.feed 신호를 받는다
##   왼쪽 위 프로필 카드(player를 주면): 고양이 용사 얼굴 액자 + 루비색 체력 바 + 사파이어색 자원 바 + 금화와 골드
##   (밝은 캐주얼 테마: 크림 카드 · 금테 · 진한 남색 글씨)

signal open_character

const BAR_Y := 353.0
const MAX_LINES := 4
const PROFILE := Rect2(4, 4, 200, 52)       # 프로필 카드
const HP_BAR := Rect2(46, 21, 152, 9)
const MP_BAR := Rect2(46, 33, 152, 6)
const RUBY := Color(0.88, 0.16, 0.3)
const SAPPHIRE := Color(0.18, 0.42, 0.9)

var player: Node                      # 주면 프로필 카드(얼굴·체력·자원)를 그린다
var profile_card: Panel
var face: TextureRect
var hp_k := 1.0                       # 자가 검사용: 지금 그린 체력·자원 비율
var mp_k := 1.0
var _face_key := ""
var _name_l: Label
var _hp_num: Label
var _art: Control                     # 카드 위에 그리는 액자·보석 막대·금화(카드보다 위, 얼굴보다 아래)

var gold_pos := Vector2(560, 112)     # 골드 칸 왼쪽 위
var log_bottom := 316.0               # 로그 마지막 줄의 아래 끝
var extra_gold: Callable              # 던전에서 아직 정산 전인 주운 골드

var _xp_fill: ColorRect
var _xp_l: Label
var _stat_b: Button
var _gold_l: Label
var _gold_shown := -1.0
var _gold_target := -1
var _gold_tw: Tween
var _xp_tw: Tween
var _xp_k := -1.0
var _lv := -1
var _log: Array = []                  # [Label, 남은 시간]
var _blink := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if player != null:
		_build_profile()
	# 경험치 바: 둥근 홈 안에 연두→금빛 막대
	var back := Panel.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.36, 0.28, 0.22, 0.75)
	bs.border_color = Game.GOLD_EDGE
	bs.set_border_width_all(1)
	bs.set_corner_radius_all(4)
	back.add_theme_stylebox_override("panel", bs)
	back.position = Vector2(3, BAR_Y - 1)
	back.size = Vector2(634, 8)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_xp_fill = ColorRect.new()
	_xp_fill.color = Color(0.55, 0.85, 0.3)
	_xp_fill.position = Vector2(5, BAR_Y + 1)
	_xp_fill.size = Vector2(0, 4)
	_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_xp_fill)
	_xp_l = Game.label("", 12, Color(0.75, 0.92, 1.0))
	_xp_l.position = Vector2(500, 337)
	_xp_l.size = Vector2(134, 14)
	_xp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_xp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_xp_l)
	_stat_b = Button.new()
	_stat_b.focus_mode = Control.FOCUS_NONE
	_stat_b.add_theme_font_size_override("font_size", 12)
	_stat_b.position = Vector2(564, 316)      # 오른쪽 아래, 경험치 글자 위(기술 카드와 겹치지 않게)
	_stat_b.size = Vector2(72, 18)
	_stat_b.set_meta("ui_keep", true)      # 로열 블루 카드 버튼 위 크림 글씨
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		_stat_b.add_theme_color_override(k, Color(0.95, 0.93, 0.84))
	_stat_b.add_theme_color_override("font_outline_color", Game.ROYAL_D)
	_stat_b.add_theme_constant_override("outline_size", 3)
	for st_name in ["normal", "hover", "pressed"]:
		var sb := Game.button_style("primary", st_name)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 1
		_stat_b.add_theme_stylebox_override(st_name, sb)
	_stat_b.pressed.connect(func() -> void: open_character.emit())
	add_child(_stat_b)

	_gold_l = Game.label("", 12, Game.GOLD)
	_gold_l.position = gold_pos + Vector2(14, -1)
	_gold_l.size = Vector2(60, 14)
	_gold_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_gold_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gold_l)
	Game.feed.connect(add_line)
	refresh(true)


## 왼쪽 위 프로필 카드: 크림 카드 + 금테 둥근 얼굴 액자(고양이 용사 얼굴) + 이름·레벨 + 체력·자원 바(그림은 _draw)
func _build_profile() -> void:
	gold_pos = Vector2(46, 41)
	profile_card = Panel.new()
	var st := Game.panel_style(Game.GOLD_EDGE, Game.CREAM)
	st.bg_color = Color(Game.CREAM, 0.92)
	st.set_corner_radius_all(10)
	profile_card.add_theme_stylebox_override("panel", st)
	profile_card.position = PROFILE.position
	profile_card.size = PROFILE.size
	profile_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(profile_card)
	_art = Control.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.draw.connect(_draw_profile)
	add_child(_art)
	face = TextureRect.new()
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.position = Vector2(9, 11)
	face.size = Vector2(32, 32)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(face)
	_name_l = Game.label("", 12, Game.TEXT_DARK)
	_name_l.position = Vector2(46, 5)
	_name_l.size = Vector2(88, 14)
	_name_l.clip_text = true
	_name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_l)
	_hp_num = Game.label("", 12, Color(0.55, 0.08, 0.16))
	_hp_num.position = Vector2(134, 5)
	_hp_num.size = Vector2(64, 14)
	_hp_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hp_num)


## 얼굴 액자에 넣을 그림: 지금 외형·성별·염색의 고양이 정면에서 머리 부분만
func _refresh_face() -> void:
	var key := "%s|%s|%s|%s" % [Game.armor_look, Game.gender, Game.hair_dye, Game.cloth_dye]
	if key == _face_key:
		return
	_face_key = key
	var at := AtlasTexture.new()
	at.atlas = CatHero.frames(Game.armor_look, Game.gender, Game.hair_dye, Game.cloth_dye)["down_idle"][0]
	at.region = Rect2(10, 2, 28, 28)
	face.texture = at


func _update_profile() -> void:
	if profile_card == null or player == null or not is_instance_valid(player):
		return
	_refresh_face()
	var max_hp := maxf(1.0, Game.max_hp())
	hp_k = clampf(float(player.hp) / max_hp, 0.0, 1.0)
	var rmax: float = player._res_max()
	if rmax > 0.0:
		mp_k = clampf(float(player.res) / rmax, 0.0, 1.0)
	else:      # 자원이 없는 무기(대검): 우클릭 기술이 다시 차는 정도
		var cd := maxf(0.01, float(Game.skill_def().get("cooldown", 1.0)))
		mp_k = 1.0 if int(player.skill_charges) > 0 else clampf(1.0 - float(player.skill_cd) / cd, 0.0, 1.0)
	_name_l.text = "Lv.%d %s" % [Game.level, "치즈냥" if Game.gender == "male" else "은빛냥"]
	_hp_num.text = "%s/%s" % [Game.big(ceilf(maxf(0.0, float(player.hp)))), Game.big(max_hp)]


func _exit_tree() -> void:
	if Game.feed.is_connected(add_line):
		Game.feed.disconnect(add_line)


func gold_now() -> int:
	return Game.gold + (int(extra_gold.call()) if extra_gold.is_valid() else 0)


static func commas(n: int) -> String:
	return Game.commas(n)


## 지금 값에 맞춘다. instant면 애니메이션 없이 바로
func refresh(instant := false) -> void:
	var k := clampf(float(Game.xp) / maxf(1.0, float(Game.xp_to_next())), 0.0, 1.0) if Game.level < Game.level_cap() else 1.0
	if Game.level != _lv or not is_equal_approx(k, _xp_k):
		var leveled := _lv >= 0 and Game.level > _lv
		_lv = Game.level
		_xp_k = k
		_xp_l.text = "Lv.%d  EXP %d%%" % [Game.level, int(floor(k * 100.0))]
		if _xp_tw != null:
			_xp_tw.kill()
		if instant:
			_xp_fill.size.x = 630.0 * k
		else:
			_xp_tw = create_tween()
			if leveled:      # 레벨이 올랐으면 끝까지 찼다가 다시 차오른다
				_xp_tw.tween_property(_xp_fill, "size:x", 630.0, 0.25)
				_xp_tw.tween_property(_xp_fill, "size:x", 0.0, 0.0)
			_xp_tw.tween_property(_xp_fill, "size:x", 630.0 * k, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_stat_b.visible = Game.stat_points > 0
	_stat_b.text = "스탯 +%d" % Game.stat_points
	var g := gold_now()
	if g != _gold_target:
		_gold_target = g
		if _gold_tw != null:
			_gold_tw.kill()
		if instant or _gold_shown < 0.0:
			_set_gold(float(g))
		else:      # 숫자가 굴러 올라간다(내려갈 때도)
			_gold_tw = create_tween()
			_gold_tw.tween_method(_set_gold, _gold_shown, float(g), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_gold(v: float) -> void:
	_gold_shown = v
	_gold_l.text = Game.big(round(v))


## 아레나: 하단 성장 카드가 자리를 쓰므로 [스탯 +N] 버튼을 옮긴다
func move_stat_button(pos: Vector2) -> void:
	_stat_b.position = pos


func _process(delta: float) -> void:
	refresh()
	_update_profile()
	_blink += delta
	if _stat_b.visible:
		_stat_b.modulate = Color(1, 1, 1, 0.65 + 0.35 * absf(sin(_blink * 3.5)))
	for entry in _log.duplicate():
		entry[1] -= delta
		var l: Label = entry[0]
		if entry[1] <= 0.0:
			l.modulate.a -= delta * 2.5
			if l.modulate.a <= 0.0:
				_log.erase(entry)
				l.queue_free()
				_layout()
	queue_redraw()


## 로그 한 줄을 아래에 붙인다. 4줄을 넘으면 가장 오래된 줄이 빠진다
func add_line(value: String, color: Color) -> void:
	var l := Game.label(value, 12, color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	_log.append([l, 3.0])
	while _log.size() > MAX_LINES:
		var old: Array = _log.pop_front()
		old[0].queue_free()
	_layout()


func lines() -> Array:
	return _log.map(func(e) -> String: return String(e[0].text))


func _layout() -> void:
	for i in _log.size():
		_log[i][0].position = Vector2(8, log_bottom - 14.0 * (_log.size() - i))


func _draw() -> void:
	if profile_card == null:
		_coin(self)
	# 경험치 막대 윗면 하이라이트
	if _xp_fill != null and _xp_fill.size.x > 2.0:
		draw_rect(Rect2(_xp_fill.position, Vector2(_xp_fill.size.x, 1)), Color(0.85, 0.95, 0.55))
	if _art != null:
		_art.queue_redraw()


## 카드 위 그림(_art 노드에 그린다: 카드 Panel이 자식이라 HUD 자신의 _draw는 카드 밑에 깔린다)
func _draw_profile() -> void:
	var fc := Vector2(25, 30)      # 금테 둥근 얼굴 액자
	_art.draw_circle(fc, 20.0, Game.GOLD_EDGE_D)
	_art.draw_circle(fc, 19.0, Game.GOLD_EDGE)
	_art.draw_circle(fc, 17.0, Color(0.62, 0.8, 0.95))
	_art.draw_circle(fc + Vector2(0, 6), 12.0, Color(0.7, 0.86, 0.95))
	_bar(HP_BAR, hp_k, RUBY, Color(0.4, 0.06, 0.12))
	_bar(MP_BAR, mp_k, SAPPHIRE, Color(0.1, 0.16, 0.36))
	_coin(_art)


## 반짝이는 금화 아이콘
func _coin(on: CanvasItem) -> void:
	var c := gold_pos + Vector2(6, 6)
	on.draw_circle(c, 5.5, Color(0.55, 0.36, 0.06))
	on.draw_circle(c, 4.5, Color(0.95, 0.76, 0.2))
	on.draw_circle(c + Vector2(-0.5, -0.5), 3.0, Color(0.95, 0.85, 0.4))
	on.draw_rect(Rect2(c + Vector2(-1, -2), Vector2(2, 4)), Color(0.72, 0.5, 0.1))
	var tw := absf(sin(_blink * 2.2))
	on.draw_rect(Rect2(c + Vector2(-3, -4), Vector2(1, 1)), Color(0.95, 0.95, 0.85, tw))
	on.draw_rect(Rect2(c + Vector2(2, -6), Vector2(1, 3)), Color(0.95, 0.95, 0.85, tw * 0.8))
	on.draw_rect(Rect2(c + Vector2(1, -5), Vector2(3, 1)), Color(0.95, 0.95, 0.85, tw * 0.8))


## 둥근 홈 + 보석색 막대 + 윗면 하이라이트
func _bar(r: Rect2, k: float, col: Color, back: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = back
	sb.border_color = Game.GOLD_EDGE_D
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(r.size.y * 0.5))
	_art.draw_style_box(sb, r.grow(1.0))
	if k > 0.0:
		var fill := StyleBoxFlat.new()
		fill.bg_color = col
		fill.set_corner_radius_all(int(r.size.y * 0.5) - 1)
		_art.draw_style_box(fill, Rect2(r.position, Vector2(maxf(r.size.y, r.size.x * k), r.size.y)))
		_art.draw_rect(Rect2(r.position + Vector2(2, 1), Vector2(maxf(0.0, r.size.x * k - 4.0), 1)), Game._cap(col.lightened(0.45)))
