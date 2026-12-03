class_name UiPanel
extends CanvasLayer
## 마을 시설 화면(연금 제단·가방·대장간·용광로)의 공통 바탕.
## 화면을 어둡게 덮고, Esc로 닫히며, 글자·버튼·아이콘을 같은 모양으로 만들어 준다.

signal closed

var root: Control
var _closing := false


func _ready() -> void:
	layer = 20
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	build()
	refresh()


func build() -> void:
	pass


func refresh() -> void:
	pass


## 키 입력. 처리했으면 true
func on_key(_e: InputEvent) -> bool:
	return false


func close() -> void:
	if _closing:
		return
	_closing = true
	Sfx.play("ui")
	closed.emit()


func _unhandled_input(e: InputEvent) -> void:
	if _closing:
		return
	if e.is_action_pressed("cancel"):
		close()
	else:
		on_key(e)
	if e is InputEventKey or e is InputEventMouseButton:
		get_viewport().set_input_as_handled()


func key(e: InputEvent, codes: Array) -> bool:
	return e is InputEventKey and e.pressed and not e.echo and codes.has(e.physical_keycode)


# ---------------------------------------------------------------- 부품
func box(rect: Rect2, border := Game.GOLD, bg := Game.INK, parent: Control = null) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", Game.panel_style(border, bg))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else root).add_child(p)
	return p


func text(parent: Control, value: String, pos: Vector2, color := Color.WHITE, width := 0.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Game.label(value, 12, color)
	l.position = pos
	if width > 0.0:
		l.size = Vector2(width, 16)
		l.horizontal_alignment = align
		l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 여러 줄로 접히는 글(폭을 넘으면 줄바꿈, 높이를 넘으면 잘린다)
func para(parent: Control, value: String, rect: Rect2, color := Color.WHITE) -> Label:
	var l := Game.label(value, 12, color)
	l.add_theme_constant_override("line_spacing", -2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(rect.size.x, 0)
	l.clip_text = true
	parent.add_child(l)
	l.position = rect.position
	l.size = rect.size
	return l


func button(parent: Control, value: String, rect: Rect2, on_press: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = value
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 12)
	paint(b, primary)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## 버튼 색: primary는 금색 바탕(주 행동), on은 선택된 상태
func paint(b: Button, primary := false, on := false) -> void:
	var dark := Color(0.13, 0.07, 0.0)
	var fg := dark if primary else (Game.GOLD if on else Color(0.85, 0.87, 0.93))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(state, fg if state != "font_disabled_color" else Color(0.5, 0.5, 0.55))
	var normal := Game.panel_style(Color(1, 0.95, 0.7), Game.GOLD) if primary else Game.panel_style(Game.GOLD if on else Color(0.36, 0.37, 0.46), Color(0.2, 0.16, 0.08, 0.95) if on else Color(0.08, 0.08, 0.13, 0.95))
	var hover := Game.panel_style(Color.WHITE, Color(1, 0.86, 0.48)) if primary else Game.panel_style(Color(1, 0.95, 0.7), Color(0.16, 0.15, 0.22, 0.95))
	for st in [normal, hover]:
		st.set_content_margin_all(2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", Game.panel_style(Color(0.25, 0.25, 0.3), Color(0.07, 0.07, 0.1, 0.95)))


func icon(parent: Control, tex: Texture2D, pos: Vector2, px := 16.0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = pos
	t.size = Vector2(px, px)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


func bar(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.7)
	back.position = rect.position - Vector2(1, 1)
	back.size = rect.size + Vector2(2, 2)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(back)
	var fill := ColorRect.new()
	fill.color = color
	fill.position = rect.position
	fill.size = rect.size
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fill)
	return fill


func clear(node: Control) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## 재료 묶음을 "고철 조각 12 · 마력석 2" 꼴로. have를 주면 모자란 것을 알 수 있게 (보유 n)을 붙인다
func cost_text(cost: Dictionary, with_have := false) -> String:
	var parts: Array = []
	for k in cost:
		if k == "count":
			continue
		var name_k: String = "골드" if k == "gold" else ("천장 +%s%%" % str(int(cost[k])) if k == "pity" else Game.material_name(k))
		if k == "pity":
			parts.append(name_k)
			continue
		var have: int = Game.gold if k == "gold" else int(Game.materials.get(k, 0))
		parts.append("%s %d%s" % [name_k, int(cost[k]), " (보유 %d)" % have if with_have else ""])
	return " · ".join(parts)
