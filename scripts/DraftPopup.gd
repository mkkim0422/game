class_name DraftPopup
extends CanvasLayer
## 판 한정 3지선다 카드 창. 열리면 전투가 멈추고(get_tree().paused = true) 이 창만 돈다(PROCESS_MODE_ALWAYS).
## 카드를 고르거나(클릭·1~3 키), [자동 선택 ON]이면 잠깐 보여 준 뒤 알아서 고른다. 닫히면(장면이 바뀌어 사라져도) 반드시 멈춤을 푼다.
## 고르는 규칙·카드 풀은 Game.draft_options / draft_pick.

signal picked(card: Dictionary)

const CARD := Vector2(150, 150)
var cards: Array = []
var chest := false
var auto_pick_t := 0.55       # 자동 선택이면 이만큼 보여 준 뒤 고른다
var _buttons: Array = []
var _auto_b: Button
var _t := 0.0
var _done := false
static var showing := 0       # 열려 있는 카드 창 수


static func open(parent: Node, from_chest: bool) -> DraftPopup:
	var d := DraftPopup.new()
	d.chest = from_chest
	d.cards = Game.draft_options(3, from_chest)
	parent.add_child(d)
	return d


func _ready() -> void:
	layer = 40
	showing += 1
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.08, 0.06, 0.55)
	dim.size = Vector2(640, 360)
	add_child(dim)
	var title := Game.label("황금 보급 상자!" if chest else "레벨 업! 하나를 고르세요", 18, Game.GOLD)
	title.add_theme_font_override("font", Game.BOLD)
	title.add_theme_color_override("font_outline_color", Color(0.25, 0.15, 0.05))
	title.add_theme_constant_override("outline_size", 4)
	title.position = Vector2(0, 38)
	title.size = Vector2(640, 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var x0 := 320.0 - (cards.size() * CARD.x + (cards.size() - 1) * 12.0) * 0.5
	for i in cards.size():
		_buttons.append(_card(cards[i], Rect2(Vector2(x0 + i * (CARD.x + 12.0), 78), CARD), i))
	_auto_b = Button.new()
	_auto_b.focus_mode = Control.FOCUS_NONE
	_auto_b.position = Vector2(250, 244)
	_auto_b.size = Vector2(140, 22)
	_auto_b.add_theme_font_size_override("font_size", 12)
	_auto_b.pressed.connect(toggle_auto)
	add_child(_auto_b)
	_paint_auto()
	Game.test("draft_open", "%s %s" % ["상자" if chest else "레벨업", ", ".join(cards.map(func(c) -> String: return "%s(%s)" % [c["name"], c["kind"]]))])


func _card(c: Dictionary, r: Rect2, i: int) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.position = r.position
	b.size = r.size
	var evo := String(c["kind"]) == "evo"
	for st_name in ["normal", "hover", "pressed"]:
		var sb := Game.panel_style(Color(0.85, 0.25, 0.25) if evo else Game.GOLD_EDGE, Game.CREAM)
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(3 if evo else 2)
		if st_name == "hover":
			sb.bg_color = Game.CREAM.lightened(0.3)
		b.add_theme_stylebox_override(st_name, sb)
	b.pressed.connect(pick.bind(i))
	add_child(b)
	var kind_text: String = {"weapon": "보조 무기", "passive": "패시브", "evo": "★ 초월 진화 ★", "gold": "보너스", "heal": "보너스"}[String(c["kind"])]
	var k := Game.label(kind_text, 11, Color(0.8, 0.2, 0.2) if evo else Color(0.4, 0.45, 0.6))
	k.position = Vector2(0, 8)
	k.size = Vector2(r.size.x, 14)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(k)
	var dot := ColorRect.new()      # 종류 보석
	dot.color = Color(0.95, 0.35, 0.3) if evo else (Color(0.95, 0.7, 0.2) if c["kind"] == "weapon" else Color(0.35, 0.65, 0.95))
	dot.position = Vector2(r.size.x * 0.5 - 14, 28)
	dot.size = Vector2(28, 28)
	b.add_child(dot)
	var n := Game.label(String(c["name"]), 14, Game.TEXT_DARK)
	n.add_theme_font_override("font", Game.BOLD)
	n.position = Vector2(4, 62)
	n.size = Vector2(r.size.x - 8, 18)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.clip_text = true
	b.add_child(n)
	var lv_text := ("NEW!" if int(c["lv"]) == 1 else "Lv.%d → %d" % [int(c["lv"]) - 1, int(c["lv"]) + 0]) if int(c["lv"]) > 0 and not evo else ""
	var lv := Game.label(lv_text, 12, Color(0.75, 0.45, 0.05))
	lv.position = Vector2(0, 82)
	lv.size = Vector2(r.size.x, 14)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(lv)
	var dsc := Game.label(String(c["desc"]), 11, Color(0.25, 0.3, 0.45))
	dsc.position = Vector2(8, 100)
	dsc.size = Vector2(r.size.x - 16, 44)
	dsc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dsc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(dsc)
	for l in [k, n, lv, dsc]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _paint_auto() -> void:
	_auto_b.text = "자동 선택 %s" % ("ON" if Game.auto_card else "OFF")
	for st_name in ["normal", "hover", "pressed"]:
		_auto_b.add_theme_stylebox_override(st_name, Game.button_style("on" if Game.auto_card else "plain", st_name))


func toggle_auto() -> void:
	Game.auto_card = not Game.auto_card
	_paint_auto()


## 자동 선택 우선순위: 진화 → 가진 보조 무기 올리기 → 새 보조 무기 → 패시브 → 나머지
func best_index() -> int:
	var best := 0
	var score := -INF
	for i in cards.size():
		var c: Dictionary = cards[i]
		var sc: float = {"evo": 100.0, "weapon": 50.0, "passive": 20.0}.get(String(c["kind"]), 0.0) + (10.0 if int(c["lv"]) > 1 else 0.0)
		if sc > score:
			score = sc
			best = i
	return best


func _process(delta: float) -> void:
	_t += delta
	if not _done and Game.auto_card and _t >= auto_pick_t:
		pick(best_index())


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode >= KEY_1 and e.physical_keycode < KEY_1 + cards.size():
		pick(e.physical_keycode - KEY_1)
		get_viewport().set_input_as_handled()


func pick(i: int) -> void:
	if _done or i < 0 or i >= cards.size():
		return
	_done = true
	Game.draft_pick(cards[i])
	Sfx.play("bless", 1.3)
	picked.emit(cards[i])
	close()


func close() -> void:
	queue_free()


## 안전장치: 어떤 길로 사라지든(골라서 닫힘·장면 전환·사망 정리) 멈춤을 푼다(허브가 열려 있으면 그대로)
func _exit_tree() -> void:
	showing = maxi(0, showing - 1)
	if get_tree() != null and GearHub.showing <= 0:
		get_tree().paused = false
