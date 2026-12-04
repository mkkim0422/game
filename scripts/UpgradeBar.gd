class_name UpgradeBar
extends Control
## 영구 골드 성장 카드 5종([장비 · 성장] 창의 2번 탭) + 오른쪽 [x1 / x10 / MAX] 구매 배수.
## 창을 열지 않고 사냥 중에 바로 눌러 강해진다. 꾹 누르고 있으면 점점 빨라지며 연속으로 산다.
##   공격력(피해 지수 상승) · 공격 속도(공격·스킬 회전) · 치명타 확률(100% 넘치면 치명타 피해로) · 치명타 피해 · 체력·재생
## 수치와 비용은 data/combat_build_master.json의 idle.upgrades, 계산은 Game.upg_*.

var y_pos := 305.0                 # 카드 줄 위치(허브에서 바꿔 쓴다)
var card := Vector2(70, 45)        # 세 줄: 이름 · 효과 · Lv와 비용
var gap := 3.0
var x0 := 4.0
var right := 636.0
const HOLD_FIRST := 0.32      # 꾹 누르면 이만큼 뒤부터 연속 구매
const HOLD_MIN := 0.04
const ICON_COL := {"atk": Color(0.86, 0.3, 0.22), "aspd": Color(0.95, 0.66, 0.18), "crit": Color(0.62, 0.3, 0.82), "critdmg": Color(0.8, 0.2, 0.45), "hp": Color(0.24, 0.66, 0.36),
	"blade": Color(0.95, 0.78, 0.25), "field": Color(0.3, 0.6, 0.95), "drone": Color(0.7, 0.4, 0.95)}

var player: Node             # 산 레벨을 머리 위에 잠깐 띄운다
var cards: Dictionary = {}    # id -> {"btn": Button, "top": Label, "eff": Label, "lv": Label, "cost": Label}
var mode_b: Button
var bought := 0               # 지금까지 산 레벨 수(자가 검사용)
var _hold := ""
var _hold_t := 0.0
var _hold_n := 0
var _t := 0.0


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(640, 360)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in Game.UPG_IDS.size():
		var id: String = Game.UPG_IDS[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(x0 + i * (card.x + gap), y_pos)
		b.size = card
		b.set_meta("ui_keep", true)
		for st_name in ["normal", "hover", "pressed", "disabled"]:
			var sb := Game.button_style("plain", st_name)
			sb.set_corner_radius_all(8)
			b.add_theme_stylebox_override(st_name, sb)
		b.button_down.connect(_down.bind(id))
		b.button_up.connect(_up)
		add_child(b)
		var top := _l(b, Vector2(15, 1), Game.TEXT_DARK, true, 11)
		var eff := _l(b, Vector2(4, 16), Color(0.2, 0.3, 0.55), false, 10)
		var lv := _l(b, Vector2(4, 30), Game.TEXT_DARK, false, 10)
		var cost := _l(b, Vector2(4, 29), Color(0.6, 0.4, 0.05), true, 11)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var dot := ColorRect.new()      # 카드 왼쪽 위 색 보석(종류 구분)
		dot.color = ICON_COL[id]
		dot.position = Vector2(5, 5)
		dot.size = Vector2(7, 7)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
		cards[id] = {"btn": b, "top": top, "eff": eff, "lv": lv, "cost": cost}
	mode_b = Button.new()
	mode_b.focus_mode = Control.FOCUS_NONE
	var n_cards := Game.UPG_IDS.size()
	mode_b.position = Vector2(x0 + n_cards * (card.x + gap), y_pos)
	mode_b.size = Vector2(right - (x0 + n_cards * (card.x + gap)), card.y)
	mode_b.set_meta("ui_keep", true)
	mode_b.add_theme_font_override("font", Game.BOLD)
	mode_b.add_theme_font_size_override("font_size", 12)
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		mode_b.add_theme_color_override(k, Color(0.95, 0.93, 0.84))
	mode_b.add_theme_color_override("font_outline_color", Game.ROYAL_D)
	mode_b.add_theme_constant_override("outline_size", 3)
	for st_name in ["normal", "hover", "pressed"]:
		mode_b.add_theme_stylebox_override(st_name, Game.button_style("primary", st_name))
	mode_b.pressed.connect(cycle_mode)
	add_child(mode_b)
	refresh()


func _l(parent: Control, pos: Vector2, col: Color, bold: bool, fs := 12) -> Label:
	var l := Game.label("", fs, col)
	l.set_meta("ui_keep", true)
	if bold:
		l.add_theme_font_override("font", Game.BOLD)
	l.position = pos
	l.size = Vector2(card.x - pos.x - 3, 14)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## x1 → x10 → MAX → x1
func cycle_mode() -> void:
	Game.buy_mode = {1: 10, 10: 0, 0: 1}[Game.buy_mode]
	Sfx.play("ui", 1.2)
	Game.test("buy_mode", mode_text())
	refresh()


func mode_text() -> String:
	return "MAX" if Game.buy_mode == 0 else "x%d" % Game.buy_mode


## 한 번 산다(카드를 누르거나, 꾹 누르는 동안 반복). 산 레벨 수
func buy(id: String) -> int:
	var n := Game.upg_buy(id)
	if n > 0:
		bought += n
		Sfx.play("coin", 1.4 + minf(0.6, _hold_n * 0.03))
		var b: Button = cards[id]["btn"]
		b.pivot_offset = b.size * 0.5
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(1.08, 1.08), 0.05)
		tw.tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if player != null and is_instance_valid(player) and _hold_n % 4 == 0:
			player._say("%s Lv.%d" % [Game.upg_def(id)["name"], Game.upg_level(id)], ICON_COL[id].lightened(0.3))
	elif _hold_n == 0:
		Sfx.play("deny", 1.0, 0.2)
	refresh()
	return n


func _down(id: String) -> void:
	_hold = id
	_hold_n = 0
	buy(id)
	_hold_t = HOLD_FIRST


func _up() -> void:
	_hold = ""


func _process(delta: float) -> void:
	_t += delta
	if _hold != "":
		if not cards[_hold]["btn"].button_pressed:
			_hold = ""
		else:
			_hold_t -= delta
			if _hold_t <= 0.0:
				_hold_n += 1
				buy(_hold)
				_hold_t = maxf(HOLD_MIN, 0.14 - _hold_n * 0.008)      # 누르고 있을수록 빨라진다
	if fmod(_t, 0.15) < delta:
		refresh()


## 카드 글: 이름 Lv · 효과 · 다음 구매 비용(배수 반영). 살 수 없으면 비용이 붉어진다
func refresh() -> void:
	for id in cards:
		var c: Dictionary = cards[id]
		var plan := Game.upg_plan(id)
		var n := int(plan[0])
		c["top"].text = String(Game.upg_def(id)["name"])
		c["lv"].text = "Lv.%d" % Game.upg_level(id)
		c["eff"].text = Game.upg_text(id)
		var maxed := Game.upg_maxed(id)
		if maxed:
			c["cost"].text = "MAX"
		elif n > 0:
			c["cost"].text = Game.big(float(plan[1])) + " G"      # 몇 레벨을 사는지는 오른쪽 배수 버튼(x10·MAX)과 구매 순간의 머리 위 글로 알 수 있다
		else:
			c["cost"].text = (Game.big(Game.upg_cost(id)) + " G") if Game.upg_cost(id) != INF else "∞"
		var ok := n > 0 and not maxed
		c["cost"].add_theme_color_override("font_color", Color(0.6, 0.4, 0.05) if ok else Color(0.75, 0.2, 0.2))
		c["btn"].modulate = Color.WHITE if ok else Color(0.92, 0.9, 0.88)
	mode_b.text = mode_text()
