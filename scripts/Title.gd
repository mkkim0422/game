extends Control
## 타이틀 화면: 남/여 주인공 선택 + 게임 시작.
## 조작: ←/→ (A/D) 선택, Enter/Space/E 시작, 마우스 클릭도 가능.

const HERO := "res://assets/sprites/hero/hero_%s_r0_c0.png"
const GENDERS := ["male", "female"]
const NAMES := {"male": "남자 주인공", "female": "여자 주인공"}

var _cards: Dictionary = {}
var _start: Button
var _hint: Label
var _t := 0.0
var _starting := false


func _ready() -> void:
	# 아래쪽을 어둡게 눌러 글자가 읽히게 한다
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0))
	grad.set_color(1, Color(0.02, 0.02, 0.06, 0.92))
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
	_start.add_theme_color_override("font_color", Color(0.13, 0.07, 0.0))
	_start.add_theme_color_override("font_hover_color", Color(0.13, 0.07, 0.0))
	_start.add_theme_color_override("font_pressed_color", Color(0.13, 0.07, 0.0))
	_start.add_theme_stylebox_override("normal", Game.panel_style(Color(1, 0.95, 0.7), Game.GOLD))
	_start.add_theme_stylebox_override("hover", Game.panel_style(Color.WHITE, Color(1, 0.86, 0.48)))
	_start.add_theme_stylebox_override("pressed", Game.panel_style(Color.WHITE, Color(0.8, 0.62, 0.25)))
	_start.pressed.connect(_begin)
	add_child(_start)

	_hint = Game.label("← → 선택   Enter 시작", 12, Color(0.8, 0.82, 0.9, 0.9))
	_hint.position = Vector2(392, 331)
	add_child(_hint)

	_select(Game.gender)
	if Game.dev.has("autostart"):
		_begin.call_deferred()


func _make_card(g: String, pos: Vector2) -> void:
	var card := Button.new()
	card.position = pos
	card.size = Vector2(80, 66)
	card.focus_mode = Control.FOCUS_NONE
	card.pressed.connect(_select.bind(g))
	add_child(card)
	var spr := TextureRect.new()
	spr.texture = load(HERO % g)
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
		c["spr"].modulate = Color.WHITE if on else Color(0.5, 0.5, 0.6)
		c["name"].add_theme_color_override("font_color", Game.GOLD if on else Color(0.6, 0.6, 0.68))
	# 고른 쪽이 한 번 튀어 오른다
	var spr: TextureRect = _cards[g]["spr"]
	var t := create_tween()
	t.tween_property(spr, "position:y", -8.0, 0.09).set_ease(Tween.EASE_OUT)
	t.tween_property(spr, "position:y", 0.0, 0.14).set_ease(Tween.EASE_IN)


func _process(delta: float) -> void:
	_t += delta
	var glow := 1.0 + 0.12 * (0.5 + 0.5 * sin(_t * 4.0))
	_start.modulate = Color(glow, glow, glow, 1.0)


func _unhandled_input(e: InputEvent) -> void:
	if _starting:
		return
	if e.is_action_pressed("move_left") or e.is_action_pressed("move_right"):
		_select("female" if Game.gender == "male" else "male")
	elif e.is_action_pressed("ui_accept") or e.is_action_pressed("interact"):
		_begin()


func _begin() -> void:
	if _starting:
		return
	_starting = true
	_hint.text = "광장으로 이동 중…"
	Game.goto(Game.TOWN)
