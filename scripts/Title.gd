extends Control
## 타이틀 화면: 남/여 주인공 선택 + 게임 시작.
## 조작: ←/→ (A/D) 선택, Enter/Space/E 시작, 마우스 클릭도 가능.

const HERO := "res://assets/sprites/hero/hero_%s_r0_c0.png"
const GENDERS := ["male", "female"]
const NAMES := {"male": "치즈냥 용사", "female": "은빛냥 용사"}

var _cards: Dictionary = {}
var _start: Button
var _hint: Label
var _t := 0.0
var _starting := false
var _continue_btn: Button
var _confirm_new := false     # 저장이 있을 때 새 게임은 한 번 더 눌러야 시작한다


func _ready() -> void:
	# 아래쪽에 옅은 크림 안개를 깔아 진한 글씨가 읽히게 한다(밝은 낮 테마)
	var grad := Gradient.new()
	grad.set_color(0, Color(Game.CREAM, 0))
	grad.set_color(1, Color(Game.CREAM, 0.78))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.position = Vector2(0, 200)
	shade.size = Vector2(640, 160)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	# 제목: 크림 글씨 + 로열 블루 굵은 테두리
	var logo := Game.label("에테르의 광장", 32, Color(0.95, 0.9, 0.66))
	logo.add_theme_font_override("font", Game.BOLD)
	logo.add_theme_color_override("font_outline_color", Game.ROYAL_D)
	logo.add_theme_constant_override("outline_size", 9)
	logo.set_meta("ui_keep", true)
	logo.position = Vector2(0, 14)
	logo.size = Vector2(640, 40)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(logo)
	var sub_l := Game.label("고양이 용사의 햇살 모험", 12, Color(0.95, 0.93, 0.84))
	sub_l.add_theme_color_override("font_outline_color", Game.ROYAL)
	sub_l.add_theme_constant_override("outline_size", 4)
	sub_l.set_meta("ui_keep", true)
	sub_l.position = Vector2(0, 52)
	sub_l.size = Vector2(640, 16)
	sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub_l)

	var ask := Game.label("주인공을 고르세요", 12, Color(1, 0.93, 0.75))
	ask.position = Vector2(0, 236)
	ask.size = Vector2(640, 16)
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(ask)

	for i in GENDERS.size():
		_make_card(GENDERS[i], Vector2(236 + i * 88, 254))

	_start = Button.new()
	_start.text = "게임 시작"
	_start.position = Vector2(260, 326)
	_start.size = Vector2(120, 24)
	_start.focus_mode = Control.FOCUS_NONE
	_start.add_theme_font_override("font", load("res://assets/fonts/Galmuri11-Bold.ttf"))
	_start.add_theme_font_size_override("font_size", 12)
	_primary(_start, true)
	_start.pressed.connect(_begin)
	add_child(_start)
	if Save.has_save():
		# 저장이 있으면 이어하기가 주 버튼, 새 게임은 옆으로
		var info := Save.peek()
		_continue_btn = Button.new()
		_continue_btn.text = "이어하기"
		_continue_btn.position = Vector2(196, 326)
		_continue_btn.size = Vector2(120, 24)
		_continue_btn.focus_mode = Control.FOCUS_NONE
		_continue_btn.add_theme_font_override("font", load("res://assets/fonts/Galmuri11-Bold.ttf"))
		_continue_btn.add_theme_font_size_override("font_size", 12)
		_primary(_continue_btn, true)
		_continue_btn.pressed.connect(_continue)
		add_child(_continue_btn)
		_start.text = "새 게임"
		_start.position = Vector2(324, 326)
		_primary(_start, false)
		var saved := Game.label("저장: Lv.%d · 클리어 %d곳 · %s" % [int(info.get("level", 1)), info.get("cleared", {}).size(),
			String(info.get("saved_at", "")).replace("T", " ")], 12, Color(0.75, 0.95, 1.0))
		saved.position = Vector2(0, 218)
		saved.size = Vector2(640, 16)
		saved.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(saved)

	_hint = Game.label("← → 선택   Enter 시작" if _continue_btn == null else "Enter 이어하기", 12, Color(0.8, 0.82, 0.9, 0.9))
	_hint.position = Vector2(392 if _continue_btn == null else 452, 331)
	add_child(_hint)

	_select(Game.gender)
	if Game.dev.has("continue") and _continue_btn != null:
		_continue.call_deferred()
	elif Game.dev.has("autostart"):
		_confirm_new = true
		_begin.call_deferred()


func _make_card(g: String, pos: Vector2) -> void:
	var card := Button.new()
	card.position = pos
	card.size = Vector2(80, 66)
	card.focus_mode = Control.FOCUS_NONE
	card.pressed.connect(_select.bind(g))
	add_child(card)
	var spr := TextureRect.new()
	spr.texture = CatHero.frames("wanderer", g)["down_idle"][0]
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = Vector2(16, 0)
	spr.size = Vector2(48, 48)
	spr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(spr)
	var name_l := Game.label(NAMES[g], 12)
	name_l.position = Vector2(0, 47)
	name_l.size = Vector2(80, 16)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(name_l)
	_cards[g] = {"card": card, "spr": spr, "name": name_l}


func _select(g: String) -> void:
	Game.gender = g
	for key in _cards:
		var on: bool = key == g
		var c: Dictionary = _cards[key]
		var box := Game.panel_style(Game.GOLD if on else Color(0.35, 0.36, 0.45), Color(0.16, 0.13, 0.2, 0.95) if on else Color(0.05, 0.05, 0.09, 0.8))
		if on:
			box.set_border_width_all(2)
		for state in ["normal", "hover", "pressed"]:
			c["card"].add_theme_stylebox_override(state, box)
		c["spr"].modulate = Color.WHITE if on else Color(0.8, 0.8, 0.84)
		c["name"].add_theme_color_override("font_color", Game.GOLD if on else Color(0.6, 0.6, 0.68))
	# 고른 쪽이 한 번 튀어 오른다
	var spr: TextureRect = _cards[g]["spr"]
	var t := create_tween()
	t.tween_property(spr, "position:y", -8.0, 0.09).set_ease(Tween.EASE_OUT)
	t.tween_property(spr, "position:y", 0.0, 0.14).set_ease(Tween.EASE_IN)


func _process(delta: float) -> void:
	_t += delta
	var glow := 0.9 + 0.1 * (0.5 + 0.5 * sin(_t * 4.0))      # 1.0을 넘기면 HDR 글로우로 번진다: 0.9~1.0 사이에서 숨 쉰다
	(_continue_btn if _continue_btn != null else _start).modulate = Color(glow, glow, glow, 1.0)


func _unhandled_input(e: InputEvent) -> void:
	if _starting:
		return
	if e.is_action_pressed("move_left") or e.is_action_pressed("move_right"):
		_select("female" if Game.gender == "male" else "male")
	elif e.is_action_pressed("ui_accept") or e.is_action_pressed("interact"):
		if _continue_btn != null:
			_continue()
		else:
			_begin()


## 새 게임. 저장이 있으면 한 번 더 눌러야 하고, 기존 저장은 따로 보관해 둔다
func _begin() -> void:
	if _starting:
		return
	if _continue_btn != null and not _confirm_new:
		_confirm_new = true
		_start.text = "정말 새로 시작"
		_hint.text = "한 번 더 누르면 새로 시작"
		Sfx.play("deny")
		return
	_starting = true
	_hint.text = "광장으로 이동 중…"
	var g := Game.gender
	Save.backup_before_new_game()
	Game.new_game()
	Game.gender = g
	if not Game.dev.is_empty():
		Game._read_dev_args_again()
	Save.save()
	Game.start_arena(0)      # 새 게임: 1-1 사냥터에서 바로 시작(마을은 사냥터 [마을로] 버튼)


func _continue() -> void:
	if _starting:
		return
	_starting = true
	_hint.text = "저장을 불러오는 중…"
	if not Save.load_game():
		_hint.text = "저장을 읽지 못했습니다"
		_starting = false
		return
	Game.start_arena()      # 이어하기: 마지막 스테이지 사냥터로


## 둥근 베벨 버튼: 주 버튼은 로열 블루 + 크림 글씨, 나머지는 크림 + 남색 글씨
func _primary(b: Button, on: bool) -> void:
	var fg := Color(0.95, 0.93, 0.84) if on else Game.TEXT_DARK
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, fg)
	b.add_theme_color_override("font_outline_color", Game.ROYAL_D if on else Color(Game.TEXT_OUTLINE, 0.85))
	b.add_theme_constant_override("outline_size", 3)
	if on:
		b.set_meta("ui_keep", true)
	else:
		b.remove_meta("ui_keep")
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, Game.button_style("primary" if on else "plain", st))
