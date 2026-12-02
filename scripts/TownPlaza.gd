extends Node2D
## 마을 광장(허브). 배치·충돌·상호작용 지점은 data/town_plaza.json에서 읽어 만든다.
## 60x28칸(24px) 격자: walk 영역 안이고 block 영역 밖인 칸만 걸을 수 있다.

const MAP_W := 1584.0
const GENDER_NAME := {"male": "남자", "female": "여자"}

@onready var player: CharacterBody2D = $Player
@onready var cam: Camera2D = $Player/Camera
@onready var hud: CanvasLayer = $Hud

var cfg: Dictionary = {}
var k := 1.0                 # ref 좌표 -> 월드 좌표
var grid: Array = []         # grid[row][col] = 걸을 수 있음 (충돌 격자)
var _cc := 12.0
var _ccols := 120
var _crows := 56
var near = null              # 지금 상호작용 가능한 지점
var open_spot = null         # 패널이 열려 있는 지점

var _t := 0.0
var _glows: Array = []
var _glow_tex: GradientTexture2D
var _prompt: PanelContainer
var _prompt_l: Label
var _panel: PanelContainer
var _box: VBoxContainer
var _district_l: Label
var _power_l: Label
var _district := ""
var _mirror_ui: Dictionary = {}

# 허수아비 DPS 측정
var _combo := 0
var _atk_cd := 0.0
var _hits: Array = []        # [시각, 피해]
var _streak_start := 0.0
var _last_hit := -99.0
var _best_dps := 0.0
var _dps_l: Label


func _ready() -> void:
	cfg = Game._load_json("res://data/town_plaza.json")
	k = MAP_W / float(cfg["ref_width"])
	_build_grid()
	_build_walls()
	_build_lights()
	_build_props()
	_build_hud()
	player.position = w(cfg["spawn"])
	_apply_dev_args()


func w(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) * k


# ---------------------------------------------------------------- 격자·충돌
func _in_any(list: Array, p: Vector2) -> bool:
	for item in list:
		var r: Array = item["rect"]
		if p.x >= r[0] and p.x < r[2] and p.y >= r[1] and p.y < r[3]:
			return true
	return false


func _build_grid() -> void:
	# 배치 격자는 60x28칸(24px)이지만 충돌은 그 절반(12px) 단위로 판정해 계단·담 가장자리를 맞춘다
	var g: Dictionary = cfg["grid"]
	_cc = float(g.get("collision_cell", g["cell"]))
	_ccols = int(round(g["cols"] * g["cell"] / _cc))
	_crows = int(round(g["rows"] * g["cell"] / _cc))
	for r in _crows:
		var row: Array = []
		for c in _ccols:
			var center := Vector2(g["offset_x"] + (c + 0.5) * _cc, (r + 0.5) * _cc) / k
			row.append(_in_any(cfg["walk"], center) and not _in_any(cfg["block"], center))
		grid.append(row)


func _blocked(r: int, c: int) -> bool:
	if r < 0 or r >= _crows or c < 0 or c >= _ccols:
		return true
	return not grid[r][c]


func _build_walls() -> void:
	var g: Dictionary = cfg["grid"]
	var cell := _cc
	var cols := _ccols
	for r in range(-1, _crows + 1):
		var c := -4
		while c < cols + 4:
			if not _blocked(r, c):
				c += 1
				continue
			var start := c
			while c < cols + 4 and _blocked(r, c):
				c += 1
			var shape := RectangleShape2D.new()
			shape.size = Vector2((c - start) * cell, cell)
			var cs := CollisionShape2D.new()
			cs.shape = shape
			cs.position = Vector2(g["offset_x"] + (start + c) * 0.5 * cell, (r + 0.5) * cell)
			$Walls.add_child(cs)


# ---------------------------------------------------------------- 빛·입자
func _add_material() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


func _glow(pos: Vector2, color: Color, radius: float, alpha: float) -> Sprite2D:
	if _glow_tex == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = grad
		_glow_tex.width = 128
		_glow_tex.height = 128
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
	var s := Sprite2D.new()
	s.texture = _glow_tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.material = _add_material()
	s.position = pos
	s.scale = Vector2.ONE * (radius * 2.0 / 128.0)
	s.modulate = Color(color.r, color.g, color.b, alpha)
	return s


func _build_lights() -> void:
	for l in cfg["lights"]:
		var color := Color(l["color"])
		var pos := w(l["pos"])
		var radius := float(l["radius"]) * k
		var s := _glow(pos, color, radius, float(l["strength"]))
		$Lights.add_child(s)
		_glows.append({"node": s, "alpha": float(l["strength"]), "speed": float(l["pulse"]), "phase": randf() * TAU})
		var n := int(l.get("motes", 0))
		if n > 0:
			var p := CPUParticles2D.new()
			p.position = pos
			p.amount = n
			p.lifetime = 2.2
			p.preprocess = 2.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = radius * 0.45
			p.direction = Vector2(0, -1)
			p.spread = 25.0
			p.gravity = Vector2(0, -14)
			p.initial_velocity_min = 4.0
			p.initial_velocity_max = 14.0
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.0
			if l.get("swirl", false):
				p.orbit_velocity_min = 0.25
				p.orbit_velocity_max = 0.5
				p.gravity = Vector2.ZERO
			var ramp := Gradient.new()
			ramp.set_color(0, Color(color.r, color.g, color.b, 0.0))
			ramp.add_point(0.25, color.lightened(0.4))
			ramp.set_color(2, Color(color.r, color.g, color.b, 0.0))
			p.color_ramp = ramp
			p.material = _add_material()
			$Lights.add_child(p)


func _px(parent: Node, pos: Vector2, size: Vector2, color: Color) -> void:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _build_props() -> void:
	# 배경 그림에 없는 '모습의 거울'은 직접 그린다
	for s in cfg["spots"]:
		if s["kind"] == "dummy":
			# 배경에서 떼어 낸 허수아비. sprite_px는 원본 그림(3168px) 좌표라 절반으로 줄여 놓는다
			var d := Sprite2D.new()
			d.texture = load(s["sprite"])
			d.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			d.centered = false
			d.scale = Vector2(0.5, 0.5)
			d.position = Vector2(s["sprite_px"][0], s["sprite_px"][1]) * 0.5
			$Props.add_child(d)
		if s["kind"] != "mirror":
			continue
		var n := Node2D.new()
		n.position = w(s["prop"])
		$Props.add_child(n)
		_px(n, Vector2(-9, 4), Vector2(18, 3), Color(0, 0, 0, 0.35))            # 그림자
		_px(n, Vector2(-2, -2), Vector2(4, 7), Color(0.36, 0.24, 0.12))          # 받침
		_px(n, Vector2(-7, 3), Vector2(14, 3), Color(0.45, 0.31, 0.15))
		_px(n, Vector2(-8, -30), Vector2(16, 28), Color(0.78, 0.6, 0.24))        # 금테
		_px(n, Vector2(-9, -28), Vector2(18, 24), Color(0.78, 0.6, 0.24))
		_px(n, Vector2(-6, -28), Vector2(12, 24), Color(0.42, 0.72, 0.86))       # 유리
		_px(n, Vector2(-6, -28), Vector2(12, 8), Color(0.72, 0.92, 1.0))
		_px(n, Vector2(-4, -26), Vector2(2, 14), Color(1, 1, 1, 0.75))           # 반사광
		_px(n, Vector2(-2, -33), Vector2(4, 3), Color(0.95, 0.8, 0.4))           # 장식
		var g := _glow(n.position + Vector2(0, -16), Color("#8fe9ff"), 30, 0.35)
		$Lights.add_child(g)
		_glows.append({"node": g, "alpha": 0.35, "speed": 1.5, "phase": 0.0})


# ---------------------------------------------------------------- HUD
func _build_hud() -> void:
	var title := Game.label("에테르 광장", 12, Game.GOLD)
	title.position = Vector2(8, 5)
	hud.add_child(title)
	_district_l = Game.label("", 12, Color(0.8, 0.9, 1.0))
	_district_l.position = Vector2(8, 21)
	hud.add_child(_district_l)

	_power_l = Game.label("", 12, Color.WHITE)
	_power_l.position = Vector2(340, 5)
	_power_l.size = Vector2(292, 16)
	_power_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(_power_l)
	_refresh_power()

	var hint := Game.label("WASD 이동   E 상호작용   클릭/Space 공격", 12, Color(1, 1, 1, 0.6))
	hint.position = Vector2(8, 341)
	hud.add_child(hint)

	_prompt = PanelContainer.new()
	_prompt.add_theme_stylebox_override("panel", Game.panel_style())
	_prompt.visible = false
	hud.add_child(_prompt)
	_prompt_l = Game.label("", 12)
	_prompt.add_child(_prompt_l)

	_panel = PanelContainer.new()
	var style := Game.panel_style()
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.visible = false
	hud.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	_panel.add_child(_box)

	_dps_l = Game.label("", 12, Color(1, 0.9, 0.4))
	_dps_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dps_l.size = Vector2(120, 32)
	_dps_l.visible = false
	_dps_l.z_index = 20
	$Fx.add_child(_dps_l)


func _refresh_power() -> void:
	_power_l.text = "Lv.%d   전투력 %d" % [Game.level, Game.combat_power()]


func _place(c: Control, y: float) -> void:
	c.reset_size()
	var s := c.get_combined_minimum_size()
	c.size = s
	c.position = Vector2(round((640.0 - s.x) * 0.5), y if y >= 0 else round((360.0 - s.y) * 0.5))


func _line(text: String, color := Color.WHITE, wrap := false) -> Label:
	var l := Game.label(text, 12, color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(300, 0)
	_box.add_child(l)
	return l


func _is_locked(s: Dictionary) -> bool:
	return s.has("requires") and not Game.unlocked.has(s["requires"])


func _compare(rec: float) -> String:
	var ratio := Game.combat_power() / maxf(rec, 1.0)
	var verdict := "적정" if ratio >= 1.0 else ("도전" if ratio >= 0.8 else "위험")
	return "권장 전투력 %d / 내 전투력 %d → %s" % [int(rec), Game.combat_power(), verdict]


func _open(s: Dictionary) -> void:
	open_spot = s
	player.can_move = false
	_prompt.visible = false
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_mirror_ui.clear()
	_line(s["name"], Game.GOLD)
	_line(s["role"], Color(0.55, 0.9, 1.0))
	_box.add_child(HSeparator.new())
	_line(s["desc"], Color(0.92, 0.92, 0.96), true)

	match s["kind"]:
		"mirror":
			_build_mirror_ui()
		"pillar":
			var act: Dictionary = Game.stages["acts"][int(s["act"]) - 1]
			var boss_name := ""
			var first: Dictionary = {}
			for st in Game.stages["stages"]:
				if st["id"] == act["stages"][0]:
					first = st
				if st["id"] == act["stages"][-1]:
					boss_name = st["boss"]["name"]
			_line("스테이지 %d · 열쇠 던전 %d · 보스 %s" % [act["stages"].size(), act["hidden_dungeons"].size(), boss_name])
			_line(_compare(float(first["recommended_power"])), Color(1, 0.9, 0.5))
		"info":
			if s["id"] == "board":
				for act in Game.stages["acts"]:
					for st in Game.stages["stages"]:
						if st["id"] == act["stages"][0]:
							_line("%s 1스테이지 — 권장 %d" % [act["name"], int(st["recommended_power"])])
				_line("내 전투력 %d" % Game.combat_power(), Color(1, 0.9, 0.5))
			elif s["id"] == "circle":
				var names: Array = []
				for m in Game.stages["materials"].values():
					names.append("%s 0" % m["name"])
				_line("보유 재료: " + " · ".join(names), Color(1, 0.9, 0.5), true)

	if _is_locked(s):
		_line("잠김 — " + s["requires_text"], Color(1, 0.55, 0.5), true)
	elif s["kind"] == "info":
		_line("기능은 다음 단계에서 연결됩니다.", Color(0.65, 0.68, 0.78))
	_line("E / Esc 닫기", Color(0.6, 0.62, 0.72))
	_panel.visible = true
	_place(_panel, -1)
	_place.call_deferred(_panel, -1)


func _close() -> void:
	open_spot = null
	player.can_move = true
	_panel.visible = false


# ---------------------------------------------------------------- 거울
func _build_mirror_ui() -> void:
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(300, 100)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_box.add_child(pic)
	_mirror_ui = {"pic": pic, "gender": _line("", Color.WHITE), "look": _line("", Color.WHITE)}
	_line("A / D 갑옷 외형   W / S 성별", Color(1, 0.9, 0.5))
	_refresh_mirror()


func _refresh_mirror() -> void:
	var looks := Game.looks()
	var idx := 0
	for i in looks.size():
		if looks[i]["id"] == Game.armor_look:
			idx = i
	_mirror_ui["pic"].texture = load(looks[idx][Game.gender])
	_mirror_ui["gender"].text = "성별   ◀ %s ▶" % GENDER_NAME[Game.gender]
	_mirror_ui["look"].text = "갑옷   ◀ %s ▶   (%d / %d)" % [looks[idx]["name"], idx + 1, looks.size()]
	player.refresh_look()


func _mirror_input(e: InputEvent) -> bool:
	var looks := Game.looks()
	var idx := 0
	for i in looks.size():
		if looks[i]["id"] == Game.armor_look:
			idx = i
	if e.is_action_pressed("move_left"):
		Game.armor_look = looks[(idx - 1 + looks.size()) % looks.size()]["id"]
	elif e.is_action_pressed("move_right"):
		Game.armor_look = looks[(idx + 1) % looks.size()]["id"]
	elif e.is_action_pressed("move_up") or e.is_action_pressed("move_down"):
		Game.gender = "female" if Game.gender == "male" else "male"
	else:
		return false
	_refresh_mirror()
	return true


# ---------------------------------------------------------------- 허수아비
func _nearest_dummy() -> Dictionary:
	for s in cfg["spots"]:
		if s["kind"] == "dummy" and player.position.distance_to(w(s["pos"])) <= float(s["radius"]) * k:
			return s
	return {}


func _attack() -> void:
	if _atk_cd > 0.0:
		return
	var weapon: Dictionary = Game.combat["weapon_classes"][Game.weapon_class]
	var combo: Array = weapon["basic_attack"]["combo"]
	var hit: Dictionary = combo[_combo % combo.size()]
	_combo += 1
	_atk_cd = float(hit["windup"]) + float(hit["recover"])
	player.play_attack(minf(_atk_cd, 0.3))
	var d := _nearest_dummy()
	if d.is_empty():
		return
	var target := w(d["target"])
	player.facing = "side"
	player.facing_left = target.x < player.position.x
	var crit_cfg: Dictionary = Game.combat["player_progression"]["crit"]
	var crit := randf() < float(crit_cfg["base_chance"])
	var dmg := Game.attack() * float(hit["damage"]) * randf_range(0.93, 1.07) * (float(crit_cfg["base_mult"]) if crit else 1.0)
	if _t - _last_hit > 3.0:
		_hits.clear()
		_streak_start = _t
	_last_hit = _t
	_hits.append([_t, dmg])
	_float_text(target + Vector2(randf_range(-8, 8), -24), ("%d!" if crit else "%d") % int(round(dmg)), Color(1, 0.55, 0.2) if crit else Color.WHITE)
	var flash := _glow(target + Vector2(0, -10), Color(1, 0.95, 0.8), 22, 0.9)
	$Fx.add_child(flash)
	var t := create_tween()
	t.tween_property(flash, "modulate:a", 0.0, 0.18)
	t.tween_callback(flash.queue_free)
	_dps_l.position = target + Vector2(-60, -66)


func _float_text(pos: Vector2, text: String, color: Color) -> void:
	var l := Game.label(text, 12, color)
	l.position = pos - Vector2(20, 0)
	l.size = Vector2(40, 14)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.z_index = 30
	$Fx.add_child(l)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(l, "position:y", pos.y - 22, 0.6).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(l.queue_free)


func _update_dps() -> void:
	while not _hits.is_empty() and _t - float(_hits[0][0]) > 5.0:
		_hits.pop_front()
	if _hits.is_empty() or _t - _last_hit > 3.0:
		_dps_l.visible = false
		return
	var total := 0.0
	for h in _hits:
		total += float(h[1])
	var window := clampf(_t - maxf(_streak_start, _t - 5.0), 1.0, 5.0)
	var dps := total / window
	if _t - _streak_start >= 2.0:
		_best_dps = maxf(_best_dps, dps)
	_dps_l.visible = true
	_dps_l.text = "DPS %d\n최고 %d" % [int(dps), int(_best_dps)]


# ---------------------------------------------------------------- 매 프레임
func _district_of(p: Vector2) -> String:
	if p.y < 235 and p.x > 1000 and p.x < 1600:
		return "north"
	if p.x < 800 and p.y < 700:
		return "west"
	if p.y > 775 and p.x < 1700:
		return "south"
	if p.x > 1620:
		return "east"
	return "center"


func _process(delta: float) -> void:
	_t += delta
	_atk_cd = maxf(0.0, _atk_cd - delta)
	for g in _glows:
		g["node"].modulate.a = g["alpha"] * (0.78 + 0.22 * sin(_t * TAU / maxf(g["speed"], 0.1) + g["phase"]))

	var d := _district_of(player.position / k)
	if d != _district:
		_district = d
		_district_l.text = cfg["districts"][d]
		_district_l.modulate.a = 0.0
		create_tween().tween_property(_district_l, "modulate:a", 1.0, 0.4)

	near = null
	var best := INF
	for s in cfg["spots"]:
		var dist := player.position.distance_to(w(s["pos"]))
		if dist <= float(s["radius"]) * k and dist < best:
			best = dist
			near = s
	if open_spot == null and near != null:
		var lock := "  (잠김)" if _is_locked(near) else ""
		var text := "[E] %s — %s%s" % [near["name"], near["role"], lock]
		if _prompt_l.text != text or not _prompt.visible:
			_prompt_l.text = text
			_prompt.visible = true
			_place(_prompt, 306)
	else:
		_prompt.visible = false

	_update_dps()
	if Game.dev.has("hit") and _t > 0.3:
		_attack()


func _unhandled_input(e: InputEvent) -> void:
	if open_spot != null:
		if open_spot["kind"] == "mirror" and _mirror_input(e):
			return
		if e.is_action_pressed("interact") or e.is_action_pressed("cancel"):
			_close()
		return
	if e.is_action_pressed("interact") and near != null:
		_open(near)
	elif e.is_action_pressed("attack"):
		_attack()


# ---------------------------------------------------------------- 개발용
func _apply_dev_args() -> void:
	var dev := Game.dev
	if dev.has("at"):
		var xy: PackedStringArray = dev["at"].split(",")
		player.position = Vector2(float(xy[0]), float(xy[1])) * (k if dev.has("ref") else 1.0)
	if dev.has("zoom"):
		cam.zoom = Vector2.ONE * float(dev["zoom"])
		cam.limit_left = -100000
		cam.limit_top = -100000
		cam.limit_right = 100000
		cam.limit_bottom = 100000
		cam.top_level = true
		cam.position = Vector2(MAP_W * 0.5, 336)
		if dev.has("cam"):
			var cxy: PackedStringArray = dev["cam"].split(",")
			cam.position = Vector2(float(cxy[0]), float(cxy[1]))
	cam.reset_smoothing()
	if dev.has("grid"):
		var ov := Node2D.new()
		ov.z_index = 50
		add_child(ov)
		ov.draw.connect(_draw_overlay.bind(ov))
		ov.queue_redraw()
	if dev.has("open"):
		for s in cfg["spots"]:
			if s["id"] == dev["open"]:
				player.position = w(s["pos"])
				_open.call_deferred(s)


func _draw_overlay(ov: Node2D) -> void:
	var g: Dictionary = cfg["grid"]
	var cell := _cc
	for r in _crows:
		for c in _ccols:
			var rect := Rect2(g["offset_x"] + c * cell, r * cell, cell, cell)
			if not grid[r][c]:
				ov.draw_rect(rect, Color(1, 0.15, 0.15, 0.38))
	for c in range(0, int(g["cols"]) + 1, 5):
		var x: float = g["offset_x"] + c * float(g["cell"])
		ov.draw_line(Vector2(x, 0), Vector2(x, 672), Color(1, 1, 1, 0.25), 1.0)
	for r in range(0, int(g["rows"]) + 1, 5):
		ov.draw_line(Vector2(72, r * float(g["cell"])), Vector2(1512, r * float(g["cell"])), Color(1, 1, 1, 0.25), 1.0)
	for s in cfg["spots"]:
		ov.draw_arc(w(s["pos"]), float(s["radius"]) * k, 0, TAU, 32, Color(1, 0.9, 0.2, 0.9), 1.5)
