extends CanvasLayer
## 양피지 월드맵: 액트 탭, 스테이지 20개 + 열쇠 던전 5개 노드, 전투력 비교, 위험도 계약, 출정.
## 마우스로 누르거나 키보드(A/D·W/S 노드, Tab 액트, 1~5 계약, Enter 출정, Esc 닫기)로 쓴다.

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
var _nodes: Array = []        # 현재 탭의 스테이지 사전 (정규 20 + 열쇠 5)
var _sel := 0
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

	# 위: 액트 탭
	for i in 3:
		var act: Dictionary = Game.stages["acts"][i]
		var b := _button("%d. %s" % [i + 1, act["name"]], Vector2(8 + i * 154, 6), Vector2(152, 22))
		b.pressed.connect(_set_act.bind(i))
		root.add_child(b)
		_tabs.append(b)
		if i + 1 == Game.storm_act():      # 오늘의 에테르 폭풍 배지
			var badge := Panel.new()
			badge.add_theme_stylebox_override("panel", Game.panel_style(Color(0.45, 0.85, 1.0), Color(0.05, 0.16, 0.26, 0.97)))
			badge.position = Vector2(118, -4)
			badge.size = Vector2(34, 12)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(badge)
			var bl := Game.label("폭풍", 12, Color(0.6, 0.95, 1.0))
			bl.position = Vector2(0, -1)
			bl.size = Vector2(34, 14)
			bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.add_child(bl)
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
	# 고른 액트의 지역을 양피지 지도에서 확대해 노드 밑에 깐다
	_region = TextureRect.new()
	_region.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_region.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_region.stretch_mode = TextureRect.STRETCH_SCALE
	_region.position = Vector2(1, 1)
	_region.size = Vector2(328, 316)
	_region.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_region)
	var veil := ColorRect.new()
	veil.color = Color(0.1, 0.07, 0.04, 0.38)
	veil.position = Vector2(1, 1)
	veil.size = Vector2(328, 316)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(veil)
	_act_title = Game.label("", 12, Game.GOLD)
	_act_title.add_theme_font_override("font", Game.BOLD)
	_act_title.position = Vector2(10, 7)
	left.add_child(_act_title)
	_storm_l = Game.label("폭풍 · 드랍률 +%d%%" % int(Game.expedition()["storm"]["drop_bonus"] * 100.0), 12, Color(0.55, 0.92, 1.0))
	_storm_l.position = Vector2(180, 7)
	left.add_child(_storm_l)
	_node_box = Control.new()
	_node_box.position = Vector2(10, 30)
	left.add_child(_node_box)
	var legend := HBoxContainer.new()
	legend.position = Vector2(10, 278)
	legend.add_theme_constant_override("separation", 8)
	left.add_child(legend)
	for item in [["normal", "일반"], ["elite", "정예"], ["mid_boss", "중간 보스"], ["act_boss", "액트 보스"], ["hidden", "열쇠"]]:
		legend.add_child(Game.label("■" + item[1], 12, TYPE_COLOR[item[0]]))
	var keys := Game.label("A/D·W/S 선택  Tab 액트  1~5 계약  Enter 출정  Esc", 12, Color(1, 1, 1, 0.75))
	keys.position = Vector2(10, 296)
	left.add_child(keys)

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
	_sel = 0
	var act: Dictionary = Game.stages["acts"][i]
	var atlas := AtlasTexture.new()
	atlas.atlas = MAP
	atlas.region = REGION[i]
	_region.texture = atlas
	_nodes.clear()
	for id in act["stages"]:
		_nodes.append(Game.stage(id))
	for id in act["hidden_dungeons"]:
		_nodes.append(Game.stage(id))
	# 처음에는 아직 안 깬 열린 스테이지 중 가장 앞의 것을 고른다
	for n in 20:
		if Game.stage_lock_reason(_nodes[n]) == "" and not Game.cleared.has(_nodes[n]["id"]):
			_sel = n
			break
	for c in _node_box.get_children():
		_node_box.remove_child(c)
		c.queue_free()
	_node_btns.clear()
	# 정규 20개: 5개씩 4줄, 지그재그 길
	for n in 20:
		var row := n / 5
		var c := n % 5
		if row % 2 == 1:
			c = 4 - c
		var pos := Vector2(8 + c * 62, row * 44)
		if n < 19:
			var link := ColorRect.new()
			link.color = Color(0.85, 0.75, 0.5, 0.45)
			if (n + 1) % 5 == 0:
				link.position = pos + Vector2(21, 26)
				link.size = Vector2(2, 18)
			else:
				link.position = Vector2(8 + mini(c, c + (1 if row % 2 == 0 else -1)) * 62 + 44, row * 44 + 12)
				link.size = Vector2(18, 2)
			_node_box.add_child(link)
		_add_node(n, pos, Vector2(44, 26), "%d-%d" % [i + 1, n + 1])
	var hl := Game.label("열쇠 던전", 12, TYPE_COLOR["hidden"])
	hl.position = Vector2(0, 184)
	_node_box.add_child(hl)
	for h in 5:
		_add_node(20 + h, Vector2(8 + h * 62, 202), Vector2(44, 26), "열쇠%d" % (h + 1))
	_refresh()


func _add_node(index: int, pos: Vector2, size: Vector2, text: String) -> void:
	var b := _button(text, pos, size)
	b.pressed.connect(_select.bind(index))
	_node_box.add_child(b)
	_node_btns.append(b)


func _select(i: int) -> void:
	_sel = i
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
	if _act_title == null or _nodes.is_empty():
		return
	var act: Dictionary = Game.stages["acts"][_act]
	_act_title.text = "Act %d · %s" % [_act + 1, act["name"]]
	_act_title.add_theme_color_override("font_color", ACT_COLOR[_act])
	_storm_l.visible = _act + 1 == Game.storm_act()
	_power_l.text = "Lv.%d  전투력 %d" % [Game.level, Game.combat_power()]
	for i in 3:
		var on := i == _act
		_style(_tabs[i], ACT_COLOR[i] if on else Color(0.4, 0.34, 0.24), Color(0.26, 0.19, 0.11, 0.97) if on else Color(0.12, 0.09, 0.07, 0.9), 2 if on else 1)
		_tabs[i].add_theme_color_override("font_color", Color.WHITE if on else Color(0.7, 0.66, 0.58))

	for i in _nodes.size():
		var st: Dictionary = _nodes[i]
		var b: Button = _node_btns[i]
		var locked := Game.stage_lock_reason(st) != ""
		var done := Game.cleared.has(st["id"])
		var color: Color = TYPE_COLOR[_node_type(st)]
		var bg := Color(0.2, 0.15, 0.1, 0.95)
		if locked:
			bg = Color(0.08, 0.07, 0.06, 0.95)
		elif done:
			bg = Color(0.12, 0.26, 0.16, 0.95)
		_style(b, Color.WHITE if i == _sel else (color.darkened(0.45) if locked else color), bg, 2 if i == _sel else 1)
		b.add_theme_color_override("font_color", Color(0.45, 0.43, 0.4) if locked else (Color(0.6, 1.0, 0.7) if done else color.lightened(0.35)))
		b.add_theme_color_override("font_hover_color", Color.WHITE)

	# 상세
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	var st: Dictionary = _nodes[_sel]
	var hidden := st.has("mode")
	var head := ("열쇠 던전 %d" % int(st["index"])) if hidden else ("%d-%d" % [st["act"], st["stage"]])
	var title := _line("%s  %s" % [head, st["name"]], Game.GOLD)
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
		_line("전투 방 %d · 축복 %d회 · 방당 적 %d~%d" % [st["rooms"], st["blessing_picks"], st["enemies_per_room"][0], st["enemies_per_room"][1]])
		if st.has("boss"):
			_line("보스: %s — %s" % [st["boss"]["name"], ", ".join(st["boss"]["patterns"])], Color(1.0, 0.7, 0.55), true)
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


func _depart() -> void:
	var st: Dictionary = _nodes[_sel]
	if _leaving:
		return
	if Game.stage_lock_reason(st) != "":
		Sfx.play("deny", 1.0, 0.2)
		return
	_leaving = true
	Sfx.play("skill")
	Game.start_run(st["id"], _chosen)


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
	elif code == KEY_TAB:
		_set_act((_act + 1) % 3)
		Sfx.play("ui")
	elif code >= KEY_1 and code <= KEY_5:
		_toggle_contract(Game.contracts()[code - KEY_1]["id"])
	elif e.is_action_pressed("move_right"):
		_select((_sel + 1) % _nodes.size())
	elif e.is_action_pressed("move_left"):
		_select((_sel - 1 + _nodes.size()) % _nodes.size())
	elif e.is_action_pressed("move_down"):
		_select(mini(_sel + 5, _nodes.size() - 1))
	elif e.is_action_pressed("move_up"):
		_select(maxi(_sel - 5, 0))
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()
