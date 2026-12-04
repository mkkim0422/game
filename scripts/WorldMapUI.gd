extends CanvasLayer
## 양피지 월드맵: 3대 막(지역) 입구, 전투력 비교, 위험도 계약, 출정. 지역을 고르면 그 막의 연결 던전으로 바로 들어간다.
## 세부 스테이지 버튼은 없다. 대신 막마다 '깊이'가 있어, 끝 방의 보스(수문장)를 잡을 때마다 한 단계 더 깊은 곳이 열린다.
## 기본은 가장 깊은 곳이고, 버거우면 A/D로 얕은 깊이를 골라 재료를 모을 수 있다.
## 마우스로 누르거나 키보드(W/S·Tab 지역, A/D 깊이, 1~5 계약, Enter 출정, Esc 닫기)로 쓴다.

signal closed

const MAP := preload("res://assets/ui/world_map_v1.png")
const PAPER := Color(0.13, 0.1, 0.07, 0.93)
const TYPE_COLOR := {
	"normal": Color(0.62, 0.6, 0.52), "elite": Color(0.7, 0.45, 0.95), "mid_boss": Color(1.0, 0.62, 0.25),
	"act_boss": Color(1.0, 0.3, 0.28), "hidden": Color(0.35, 0.85, 0.95),
}
const ACT_COLOR := [Color(0.35, 0.9, 0.82), Color(1.0, 0.5, 0.25), Color(0.7, 0.45, 1.0)]

var start_act := 1

var _act := 0                 # 0~2
var _nodes: Array = []        # 고른 막에서 지금 들어갈 수 있는 깊이들(스테이지 사전)
var _sel := 0                 # 고른 깊이
var _cards: Array = []        # 지역 카드 버튼 3개
var _card_l: Array = []       # 카드마다 [이름, 상태] 라벨
var _chosen: Array = []       # 고른 위험도 계약 id
var _tabs: Array = []
var _storm_l: Label
var _node_btns: Array = []
var _contract_btns: Array = []
var _node_box: Control
var _detail: VBoxContainer
var _go: Button
var _act_title: Label
var _power_l: Label
var _leaving := false
var _region: TextureRect
var _ranch: Button
const REGION := [Rect2(250, 380, 830, 800), Rect2(1700, 380, 830, 800), Rect2(950, 150, 830, 800)]   # 원본 지도 픽셀


func _ready() -> void:
	layer = 20
	_act = clampi(start_act - 1, 0, 2)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var bg := TextureRect.new()
	bg.texture = MAP
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.02, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	var head := Game.label("원정 지도 — 지역을 골라 출정", 12, Game.GOLD)
	head.add_theme_font_override("font", Game.BOLD)
	head.position = Vector2(12, 9)
	root.add_child(head)
	_power_l = Game.label("", 12, Game.GOLD)
	_power_l.position = Vector2(476, 9)
	root.add_child(_power_l)
	var x := _button("X", Vector2(608, 6), Vector2(24, 22))
	x.pressed.connect(_close)
	root.add_child(x)

	# 왼쪽: 노드
	var left := Panel.new()
	left.position = Vector2(8, 34)
	left.size = Vector2(330, 318)
	left.add_theme_stylebox_override("panel", Game.panel_style(Game.GOLD, PAPER))
	left.clip_contents = true
	root.add_child(left)
	# 지역 입구 카드 3장: 양피지 지도에서 그 지역을 잘라 깔고 이름·깊이·폭풍을 적는다
	for i in 3:
		var act: Dictionary = Game.stages["acts"][i]
		var b := _button("", Vector2(6, 6 + i * 96), Vector2(318, 90))
		b.clip_contents = true
		b.pressed.connect(_set_act.bind(i))
		left.add_child(b)
		_cards.append(b)
		var art := TextureRect.new()
		var atlas := AtlasTexture.new()
		atlas.atlas = MAP
		atlas.region = Rect2(REGION[i].position + Vector2(0, REGION[i].size.y * 0.3), Vector2(REGION[i].size.x, REGION[i].size.x * 86.0 / 314.0))
		art.texture = atlas
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.position = Vector2(2, 2)
		art.size = Vector2(314, 86)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(art)
		var veil := ColorRect.new()
		veil.color = Color(0.08, 0.05, 0.03, 0.5)
		veil.position = Vector2(2, 2)
		veil.size = Vector2(314, 86)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(veil)
		var name_l := Game.label("%d막: %s" % [i + 1, act["name"]], 16, ACT_COLOR[i])
		name_l.add_theme_font_override("font", Game.BOLD)
		name_l.position = Vector2(12, 10)
		b.add_child(name_l)
		var state_l := Game.label("", 12, Color(0.95, 0.92, 0.85))
		state_l.position = Vector2(12, 38)
		b.add_child(state_l)
		var hint := Game.label(String(act.get("name_en", "")), 12, Color(1, 1, 1, 0.45))
		hint.position = Vector2(12, 64)
		b.add_child(hint)
		_card_l.append([name_l, state_l])
		if i + 1 == Game.storm_act():      # 오늘의 에테르 폭풍
			var badge := Panel.new()
			badge.add_theme_stylebox_override("panel", Game.panel_style(Color(0.45, 0.85, 1.0), Color(0.05, 0.16, 0.26, 0.97)))
			badge.position = Vector2(146, 8)
			badge.size = Vector2(164, 20)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(badge)
			var bl := Game.label("에테르 폭풍 · 드랍 +%d%%" % int(Game.expedition()["storm"]["drop_bonus"] * 100.0), 12, Color(0.6, 0.95, 1.0))
			bl.position = Vector2(0, 2)
			bl.size = Vector2(164, 14)
			bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.add_child(bl)
	var keys := Game.label("W/S 지역  A/D 깊이  1~5 계약  Enter 출정", 12, Color(1, 1, 1, 0.75))
	keys.position = Vector2(10, 296)
	left.add_child(keys)
	# 비밀 던전 입구: 히든 던전 열쇠가 있을 때만 열린다
	_ranch = _button("", Vector2(360, 5), Vector2(240, 24))
	_ranch.pressed.connect(_enter_ranch)
	root.add_child(_ranch)
	_power_l.position = Vector2(196, 9)

	# 오른쪽: 상세 + 위험도 계약 + 출정
	var right := PanelContainer.new()
	right.position = Vector2(344, 34)
	right.custom_minimum_size = Vector2(288, 318)
	right.size = Vector2(288, 318)
	right.add_theme_stylebox_override("panel", Game.panel_style(Game.GOLD, PAPER))
	root.add_child(right)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	right.add_child(col)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 1)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_detail)
	col.add_child(HSeparator.new())
	col.add_child(Game.label("위험도 계약 — 고를수록 보상 증가", 12, Color(1.0, 0.55, 0.4)))
	for i in Game.contracts().size():
		var c: Dictionary = Game.contracts()[i]
		var b := _button("", Vector2.ZERO, Vector2(272, 17))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_toggle_contract.bind(c["id"]))
		col.add_child(b)
		_contract_btns.append(b)
	_go = _button("출정", Vector2.ZERO, Vector2(272, 26))
	_go.add_theme_font_override("font", Game.BOLD)
	_go.pressed.connect(_depart)
	col.add_child(_go)

	_set_act(_act)
	if Game.dev.has("mapsel"):
		_sel = int(Game.dev["mapsel"])
	if Game.dev.has("contracts"):
		_chosen = Array(Game.dev["contracts"].split(","))
	_refresh()
	if Game.dev.has("depart"):
		_depart.call_deferred()


func _button(text: String, pos: Vector2, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.custom_minimum_size = min_size
	b.size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	_style(b, Color(0.5, 0.42, 0.28), Color(0.2, 0.15, 0.1, 0.95))
	return b


func _style(b: Button, border: Color, bg: Color, width := 1) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = bg.lightened(0.12) if state == "hover" else bg
		s.border_color = border
		s.set_border_width_all(width)
		s.set_corner_radius_all(2)
		s.content_margin_left = 3
		s.content_margin_right = 3
		b.add_theme_stylebox_override(state, s)


# ---------------------------------------------------------------- 액트·노드
func _set_act(i: int) -> void:
	_act = i
	_nodes = Game.act_depths(i + 1)
	if _nodes.is_empty():      # 아직 잠긴 막: 첫 깊이를 보여 주고 잠김 이유를 띄운다
		_nodes = [Game.stage(Game.stages["acts"][i]["stages"][0])]
	_sel = _nodes.size() - 1      # 기본은 가장 깊은 곳
	Sfx.play("ui")
	_refresh()


func _select(i: int) -> void:
	_sel = clampi(i, 0, _nodes.size() - 1)
	Sfx.play("ui")
	_refresh()


func _toggle_contract(id: String) -> void:
	if _chosen.has(id):
		_chosen.erase(id)
	else:
		_chosen.append(id)
	Sfx.play("ui")
	_refresh()


func _node_type(st: Dictionary) -> String:
	return "hidden" if st.has("mode") else String(st["type"])


func _line(text: String, color := Color(0.92, 0.9, 0.84), wrap := false) -> Label:
	var l := Game.label(text, 12, color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 272
	_detail.add_child(l)
	return l


func _refresh() -> void:
	if _detail == null or _go == null or _nodes.is_empty():
		return
	_power_l.text = "Lv.%d  전투력 %d" % [Game.level, Game.combat_power()]
	for i in 3:
		var on := i == _act
		var open: Array = Game.act_depths(i + 1)
		var total: int = Game.stages["acts"][i]["stages"].size()
		_style(_cards[i], ACT_COLOR[i] if on else Color(0.4, 0.34, 0.24), Color(0.12, 0.09, 0.07, 0.95), 2 if on else 1)
		_card_l[i][0].modulate = Color.WHITE if not open.is_empty() else Color(0.6, 0.6, 0.6)
		if open.is_empty():
			_card_l[i][1].text = "잠김 — " + Game.stage_lock_reason(Game.stage(Game.stages["acts"][i]["stages"][0]))
			_card_l[i][1].add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
		else:
			var cleared_all: bool = Game.cleared.has(Game.stages["acts"][i]["stages"][-1])
			_card_l[i][1].text = "도달한 깊이 %d / %d%s" % [open.size(), total, "  · 정복" if cleared_all else ""]
			_card_l[i][1].add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))

	# 상세
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	var st: Dictionary = _nodes[_sel]
	var hidden := st.has("mode")
	var head := ("열쇠 던전 %d" % int(st["index"])) if hidden else ("%d막 깊이 %d" % [st["act"], st["stage"]])
	var title := _line("%s  %s" % [head, st["name"]], Game.GOLD)
	if _nodes.size() > 1:
		_line("◀ A   깊이 %d / %d   D ▶" % [_sel + 1, _nodes.size()], Color(0.8, 0.9, 1.0))
	title.add_theme_font_override("font", Game.BOLD)
	_line("%s%s" % [Game.type_name(st), "  · 클리어함" if Game.cleared.has(st["id"]) else ""], TYPE_COLOR[_node_type(st)])

	var rec := float(st["recommended_power"])
	var ratio := Game.combat_power() / maxf(rec, 1.0)
	var verdict := "적정" if ratio >= 1.0 else ("도전" if ratio >= 0.8 else "위험")
	var vcolor := Color(0.55, 1.0, 0.6) if ratio >= 1.0 else (Color(1.0, 0.85, 0.4) if ratio >= 0.8 else Color(1.0, 0.45, 0.4))
	_line("권장 전투력 %d  /  내 전투력 %d  → %s" % [int(rec), Game.combat_power(), verdict], vcolor)

	if hidden:
		_line("규칙: " + st["rule"], Color(0.92, 0.9, 0.84), true)
		var cost: Array = []
		for key in st["entry_cost"]:
			cost.append("%s %d (보유 %d)" % [Game.stages["keys"][key]["name"], st["entry_cost"][key], Game.materials.get(key, 0)])
		_line("입장: " + ", ".join(cost))
	else:
		var names: Array = []
		for id in st["enemy_pool"]:
			names.append(Game.stages["monsters"][id]["name"])
		_line("적: " + ", ".join(names), Color(0.92, 0.9, 0.84), true)
		_line("이어진 방 6~8개 · 타로 제단 2~3곳 · 방당 적 %d~%d" % [int(st["enemies_per_room"][0]) + int(st.get("swarm_per_room", [0, 0])[0]), int(st["enemies_per_room"][1]) + int(st.get("swarm_per_room", [0, 0])[1])])
		if st.has("boss"):
			_line("끝 방 보스: %s — %s" % [st["boss"]["name"], ", ".join(st["boss"]["patterns"])], Color(1.0, 0.7, 0.55), true)
		else:
			_line("끝 방: 정예 수문장 무리", Color(1.0, 0.7, 0.55))
	if Game.parked != null:
		_line("출정하면 열어 둔 귀환 포탈(이전 던전)은 닫힙니다", Color(1.0, 0.6, 0.5), true)
	if _act + 1 == Game.storm_act():
		_line("오늘의 에테르 폭풍 — 이 막 전체 드랍률 +%d%%" % int(Game.expedition()["storm"]["drop_bonus"] * 100.0), Color(0.55, 0.92, 1.0))
	var drops: Array = []
	var src: Dictionary = st.get("drops", st.get("reward", {}))
	for id in src:
		var info: Dictionary = Game.stages["materials"].get(id, Game.stages["keys"].get(id, {"name": id}))
		drops.append("%s %s" % [info["name"], ("%d~%d" % [src[id][0], src[id][1]]) if src[id] is Array else str(int(src[id]))])
	_line("보상: " + ", ".join(drops), Color(0.75, 0.9, 1.0), true)

	# 계약
	for i in _contract_btns.size():
		var c: Dictionary = Game.contracts()[i]
		var on := _chosen.has(c["id"])
		var b: Button = _contract_btns[i]
		b.text = "%d %s %s   보상 +%d%%" % [i + 1, "[v]" if on else "[  ]", c["effect"], int(float(c["reward"]) * 100.0)]
		_style(b, Color(1.0, 0.5, 0.35) if on else Color(0.35, 0.3, 0.22), Color(0.3, 0.1, 0.07, 0.95) if on else Color(0.12, 0.09, 0.07, 0.9))
		b.add_theme_color_override("font_color", Color(1.0, 0.85, 0.7) if on else Color(0.72, 0.7, 0.64))

	var hk := Game.hidden_keys() if not Game.all_unlocked() else maxi(1, Game.hidden_keys())
	_ranch.text = "R  %s  (%s)" % [Game.combat["gear"]["ranch"]["name"], "관리자 해금" if Game.all_unlocked() else "히든 던전 열쇠 %d" % hk]
	_style(_ranch, Game.GOLD if hk > 0 else Color(0.35, 0.3, 0.22), Color(0.4, 0.3, 0.05, 0.97) if hk > 0 else Color(0.12, 0.09, 0.07, 0.9))
	_ranch.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6) if hk > 0 else Color(0.6, 0.58, 0.52))
	var reason := Game.stage_lock_reason(st)
	var bonus := int(Game.contract_reward(_chosen) * 100.0)
	if reason != "":
		_go.text = "잠김 — " + reason
		_go.disabled = true
		_style(_go, Color(0.4, 0.3, 0.28), Color(0.1, 0.08, 0.07, 0.95))
		_go.add_theme_color_override("font_disabled_color", Color(1.0, 0.55, 0.5))
	else:
		_go.text = "출정  (Enter)" + ("   보상 +%d%%" % bonus if bonus > 0 else "")
		_go.disabled = false
		_style(_go, Game.GOLD, Color(0.45, 0.28, 0.08, 0.98), 2)
		_go.add_theme_color_override("font_color", Color(1.0, 0.95, 0.75))


func _enter_ranch() -> void:
	if _leaving:
		return
	if Game.hidden_keys() <= 0 and not Game.all_unlocked():
		Sfx.play("deny", 1.0, 0.2)
		return
	_leaving = true
	Sfx.play("bell")
	Game.start_ranch()


func _depart() -> void:
	var st: Dictionary = _nodes[_sel]
	if _leaving:
		return
	if Game.stage_lock_reason(st) != "":
		Sfx.play("deny", 1.0, 0.2)
		return
	_leaving = true
	Sfx.play("skill")
	if st.has("mode") or Game.dev.has("oldrun"):      # 열쇠 던전은 예전처럼(--oldrun 이면 일반 스테이지도 예전 방 탐험)
		Game.start_run(st["id"], _chosen)
	else:      # 일반 스테이지: 방 탐험 대신 지금 사냥터 스테이지로
		Game.start_arena()


func _close() -> void:
	if not _leaving:
		Sfx.play("ui")
		closed.emit()


func _input(e: InputEvent) -> void:
	if _leaving or not (e is InputEventKey and e.pressed and not e.echo):
		return
	var used := true
	var code: int = e.physical_keycode
	if e.is_action_pressed("cancel"):
		_close()
	elif code == KEY_ENTER or code == KEY_KP_ENTER:
		_depart()
	elif code == KEY_R:
		_enter_ranch()
	elif code == KEY_TAB:
		_set_act((_act + 1) % 3)
	elif code >= KEY_1 and code <= KEY_5:
		_toggle_contract(Game.contracts()[code - KEY_1]["id"])
	elif e.is_action_pressed("move_right"):
		_select(_sel + 1)
	elif e.is_action_pressed("move_left"):
		_select(_sel - 1)
	elif e.is_action_pressed("move_down"):
		_set_act((_act + 1) % 3)
	elif e.is_action_pressed("move_up"):
		_set_act((_act + 2) % 3)
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()
