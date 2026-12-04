class_name PlayerHud
extends Control
## 마을과 던전에 늘 떠 있는 공용 HUD.
##   맨 아래 전체 폭 경험치 바(Lv.N  EXP n%) + 남은 스탯 포인트가 있으면 깜빡이는 [스탯 +N] 버튼
##   오른쪽 위 골드(동전 아이콘, 쉼표, 숫자가 굴러 올라감)
##   왼쪽 아래 획득 로그(최대 4줄, 3초 뒤 사라짐) — Game.feed 신호를 받는다

signal open_character

const BAR_Y := 356.0
const MAX_LINES := 4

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
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.65)
	back.position = Vector2(0, BAR_Y)
	back.size = Vector2(640, 4)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_xp_fill = ColorRect.new()
	_xp_fill.color = Color(0.45, 0.85, 1.0)
	_xp_fill.position = Vector2(0, BAR_Y + 1)
	_xp_fill.size = Vector2(0, 2)
	_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_xp_fill)
	_xp_l = Game.label("", 12, Color(0.75, 0.92, 1.0))
	_xp_l.position = Vector2(500, 341)
	_xp_l.size = Vector2(134, 14)
	_xp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_xp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_xp_l)
	_stat_b = Button.new()
	_stat_b.focus_mode = Control.FOCUS_NONE
	_stat_b.add_theme_font_size_override("font_size", 12)
	_stat_b.position = Vector2(430, 339)
	_stat_b.size = Vector2(66, 16)
	_stat_b.add_theme_color_override("font_color", Color(0.13, 0.07, 0.0))
	_stat_b.add_theme_color_override("font_hover_color", Color(0.13, 0.07, 0.0))
	for st_name in ["normal", "hover", "pressed"]:
		var sb := Game.panel_style(Color(1, 0.95, 0.7), Game.GOLD if st_name == "normal" else Color(1, 0.86, 0.48))
		sb.set_content_margin_all(1)
		_stat_b.add_theme_stylebox_override(st_name, sb)
	_stat_b.pressed.connect(func() -> void: open_character.emit())
	add_child(_stat_b)

	_gold_l = Game.label("", 12, Game.GOLD)
	_gold_l.position = gold_pos + Vector2(14, -1)
	_gold_l.size = Vector2(60, 14)
	_gold_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gold_l)
	Game.feed.connect(add_line)
	refresh(true)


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
			_xp_fill.size.x = 640.0 * k
		else:
			_xp_tw = create_tween()
			if leveled:      # 레벨이 올랐으면 끝까지 찼다가 다시 차오른다
				_xp_tw.tween_property(_xp_fill, "size:x", 640.0, 0.25)
				_xp_tw.tween_property(_xp_fill, "size:x", 0.0, 0.0)
			_xp_tw.tween_property(_xp_fill, "size:x", 640.0 * k, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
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
	_gold_l.text = commas(int(round(v)))


func _process(delta: float) -> void:
	refresh()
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
	# 동전 아이콘(픽셀)
	var c := gold_pos + Vector2(6, 6)
	draw_circle(c, 5.0, Color(0.55, 0.38, 0.05))
	draw_circle(c, 4.0, Color(1.0, 0.82, 0.25))
	draw_rect(Rect2(c + Vector2(-1, -2), Vector2(2, 4)), Color(0.7, 0.5, 0.08))
	draw_rect(Rect2(c + Vector2(-3, -3), Vector2(1, 1)), Color(1, 1, 0.85))
