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
var _altar: Node2D = null     # 전직의 제단
var _altar_gem: Polygon2D
var _altar_beam: Polygon2D
var _altar_glow: Sprite2D
var _adv_l: Label             # "전직 가능" HUD 알림

# 전투 HUD
var _hp_fill: ColorRect
var _shield_fill: ColorRect
var _hp_l: Label
var _loadout_l: Label
var _rune_l: Label
var _slot_l: Array = []
var _lo_row := 0
var _lo_lines: Array = []
var _lo_desc: Label
var _map: Node = null         # 열려 있는 월드맵 UI
var _ui: Node = null          # 열려 있는 시설 화면(연금 제단·가방·대장간·용광로)
var pet: Pet                  # 데리고 다니는 수호 펫(없으면 숨는다)
var phud: PlayerHud           # 경험치 바·골드·획득 로그
const UI_SCENES := {"alchemy": "res://scenes/AlchemyUI.tscn", "inventory": "res://scenes/InventoryUI.tscn",
	"forge": "res://scenes/ForgeUI.tscn", "furnace": "res://scenes/FurnaceUI.tscn", "board": "res://scenes/BoardUI.tscn",
	"wardrobe": "res://scenes/WardrobeUI.tscn"}
const SPOT_UI := {"circle": "alchemy", "storage": "inventory", "smithy": "forge", "furnace": "furnace", "board": "board", "mirror": "wardrobe"}   # 지점 id -> 여는 화면

func _ready() -> void:
	cfg = Game._load_json("res://data/town_plaza.json")
	k = MAP_W / float(cfg["ref_width"])
	# 발밑(노드 원점) 기준 Y-정렬: 허수아비·거울·가림막보다 위쪽(뒤)에 서면 그 뒤로 가려진다
	y_sort_enabled = true
	$Props.y_sort_enabled = true
	$Enemies.y_sort_enabled = true
	_build_grid()
	_build_walls()
	_build_occluders()
	_build_lights()
	_build_props()
	_build_npcs()
	_build_hud()
	player.position = w(cfg["spawn"])
	pet = Pet.make(player)
	add_child(pet)
	_apply_dev_args()
	pet.snap()


func w(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) * k


# ---------------------------------------------------------------- 격자·충돌
func _in_any(list: Array, p: Vector2) -> bool:
	for item in list:
		if item.has("poly"):      # 대각선 계단·옹벽은 다각형(ref 좌표)으로 적는다
			if not item.has("_poly"):
				var pts := PackedVector2Array()
				for q in item["poly"]:
					pts.append(Vector2(q[0], q[1]))
				item["_poly"] = pts
			if Geometry2D.is_point_in_polygon(p, item["_poly"]):
				return true
			continue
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


## 배경 그림에서 키 큰 물체만 다시 잘라 Y-정렬 층에 올린다. base(ref y)보다 위에 서 있으면 물체가 플레이어를 가린다
func _build_occluders() -> void:
	var tex: Texture2D = $Map.texture
	var px := tex.get_width() / float(cfg["ref_width"])     # ref → 원본 그림 픽셀
	for o in cfg.get("occluders", []):
		var r: Array = o["rect"]
		var s := Sprite2D.new()
		s.texture = tex
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		s.centered = false
		if o.has("sprite"):          # 구멍이 뚫린 오려 낸 그림(아치 사이로 캐릭터가 보인다)
			s.texture = load(o["sprite"])
		else:
			s.region_enabled = true
			s.region_rect = Rect2(r[0] * px, r[1] * px, (r[2] - r[0]) * px, (r[3] - r[1]) * px)
		s.scale = $Map.scale
		s.position = Vector2(r[0], o["base"]) * k
		s.offset = Vector2(0, (r[1] - float(o["base"])) * px)
		$Props.add_child(s)


func _build_props() -> void:
	# 배경 그림에 없는 '모습의 거울'은 직접 그린다
	for s in cfg["spots"]:
		if s["kind"] == "dummy":
			# 배경에서 떼어 낸 허수아비. sprite_px는 원본 그림(3168px) 좌표라 절반으로 줄여 놓는다
			var d := EnemyBase.new()
			d.display_name = s["name"]
			d.is_dummy = true
			d.hit_radius = 14.0
			d.hit_offset = Vector2(0, -30)
			d.position = Vector2(s["foot_px"][0], s["foot_px"][1]) * 0.5
			$Enemies.add_child(d)
			d.setup(load(s["sprite"]), 0.5, Vector2(s["foot_px"][0] - s["sprite_px"][0], s["foot_px"][1] - s["sprite_px"][1]), true)
		if s["kind"] == "altar":
			_build_altar(s)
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


## 전직의 제단: 3단 돌 받침 위에 떠 있는 수정. 전직할 수 있게 되면 빛이 세지고 빛기둥이 선다
func _build_altar(s: Dictionary) -> void:
	var n := Node2D.new()
	n.position = w(s["prop"])
	$Props.add_child(n)
	_px(n, Vector2(-17, 6), Vector2(34, 4), Color(0, 0, 0, 0.35))             # 그림자
	_px(n, Vector2(-16, 0), Vector2(32, 7), Color(0.26, 0.27, 0.33))          # 받침 1단
	_px(n, Vector2(-16, 0), Vector2(32, 2), Color(0.42, 0.44, 0.52))
	_px(n, Vector2(-12, -6), Vector2(24, 6), Color(0.31, 0.32, 0.39))         # 2단
	_px(n, Vector2(-12, -6), Vector2(24, 2), Color(0.5, 0.52, 0.6))
	_px(n, Vector2(-8, -11), Vector2(16, 5), Color(0.36, 0.37, 0.45))         # 3단
	_px(n, Vector2(-8, -11), Vector2(16, 1), Color(0.86, 0.7, 0.3))           # 금테
	_px(n, Vector2(-14, 2), Vector2(3, 3), Color(0.86, 0.7, 0.3))             # 룬 장식
	_px(n, Vector2(11, 2), Vector2(3, 3), Color(0.86, 0.7, 0.3))
	_altar_gem = Polygon2D.new()                                               # 떠 있는 수정
	_altar_gem.polygon = PackedVector2Array([Vector2(0, -9), Vector2(5, 0), Vector2(0, 9), Vector2(-5, 0)])
	_altar_gem.color = Color(1.0, 0.86, 0.45)
	_altar_gem.position = Vector2(0, -24)
	n.add_child(_altar_gem)
	var shine := Polygon2D.new()
	shine.polygon = PackedVector2Array([Vector2(0, -6), Vector2(2, 0), Vector2(0, 3), Vector2(-2, 0)])
	shine.color = Color(1, 1, 1, 0.85)
	_altar_gem.add_child(shine)
	_altar_beam = Polygon2D.new()                                              # 전직 가능할 때만 보이는 빛기둥
	_altar_beam.polygon = PackedVector2Array([Vector2(-9, -12), Vector2(9, -12), Vector2(5, -150), Vector2(-5, -150)])
	_altar_beam.color = Color(1.0, 0.85, 0.4, 0.28)
	_altar_beam.material = _add_material()
	_altar_beam.visible = false
	n.add_child(_altar_beam)
	_altar_glow = _glow(n.position + Vector2(0, -20), Color("#ffd873"), 46, 0.4)
	$Lights.add_child(_altar_glow)
	_altar = n


## 제단과 HUD 알림을 지금 전직 상태에 맞춘다(매 프레임)
func _update_altar() -> void:
	if _altar == null:
		return
	var ready := Game.can_advance()
	_altar_gem.position.y = -24.0 + sin(_t * 2.2) * 2.0
	_altar_gem.color = Color(1.0, 0.86, 0.45) if not Game.advanced else Color(0.55, 0.95, 1.0)
	_altar_beam.visible = ready
	_altar_beam.modulate.a = 0.7 + 0.3 * sin(_t * 4.0)
	_altar_glow.modulate.a = (0.75 + 0.25 * sin(_t * 4.0)) if ready else (0.3 + 0.08 * sin(_t * 1.5))
	_adv_l.visible = ready and open_spot == null and _map == null and _ui == null
	if _adv_l.visible:
		_adv_l.modulate.a = 0.75 + 0.25 * sin(_t * 5.0)


## 전직 의식: 제단에서 빛기둥이 솟고, 화면이 번쩍이고, 전광판(화면 위 띠)에 세 직업의 전직과 보상이 차례로 뜬다
func _advance_ceremony() -> void:
	if not Game.advance():
		return
	var at: Vector2 = _altar.position
	player.can_move = false
	Sfx.play("bless")
	Sfx.play("bell", 0.8)
	Game.add_shake(2.5)
	for i in 3:
		var beam := Polygon2D.new()
		var half := 30.0 - i * 9.0
		beam.polygon = PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half * 0.6, -420), Vector2(-half * 0.6, -420)])
		beam.color = [Color(1.0, 0.3, 0.2, 0.3), Color(0.5, 1.0, 0.7, 0.3), Color(0.5, 0.6, 1.0, 0.35)][i]      # 기사·호크아이·아크메이지의 색
		beam.material = _add_material()
		beam.position = at
		beam.z_index = 40
		add_child(beam)
		var tw := beam.create_tween()
		tw.tween_property(beam, "scale:x", 1.0, 0.3).from(0.05).set_ease(Tween.EASE_OUT)
		tw.tween_interval(3.2)
		tw.tween_property(beam, "modulate:a", 0.0, 1.2)
		tw.tween_callback(beam.queue_free)
	for i in 3:
		CombatFx.spawn(self, "ring", {"pos": at, "r0": 10, "r1": 150.0 + i * 50.0, "color": Color(1.0, 0.85, 0.4), "dur": 0.6 + i * 0.25, "width": 5.0, "z": 41})
		CombatFx.spawn(self, "ring", {"pos": player.position, "r0": 6, "r1": 40.0 + i * 16.0, "color": Color.WHITE, "dur": 0.4 + i * 0.2, "width": 3.0, "z": 41})
	AdvanceFx.sparks(self, at + Vector2(0, -24), Color(1.0, 0.85, 0.4), 40, 220.0)
	AdvanceFx.sparks(self, player.position + Vector2(0, -20), Color(1.0, 1.0, 0.8), 24, 150.0)
	var flash := ColorRect.new()                                               # 화면 번쩍
	flash.color = Color(1.0, 0.95, 0.75, 0.7)
	flash.size = Vector2(640, 360)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(flash)
	var tf := flash.create_tween()
	tf.tween_property(flash, "color:a", 0.0, 0.7)
	tf.tween_callback(flash.queue_free)
	# 전광판: 화면 위쪽 띠
	var board := PanelContainer.new()
	var st := Game.panel_style()
	st.set_content_margin_all(8)
	board.add_theme_stylebox_override("panel", st)
	board.position = Vector2(110, 58)
	board.custom_minimum_size = Vector2(420, 0)
	hud.add_child(board)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	board.add_child(box)
	var head := Game.label("★ 전직 완료 ★", 16, Game.GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var lines: Array = []
	var colors := {"greatsword": Color(1.0, 0.55, 0.45), "bow": Color(0.6, 1.0, 0.75), "staff": Color(0.65, 0.75, 1.0)}
	for cls in Game.WEAPON_KEYS:
		var a: Dictionary = Game.advancement()["classes"][cls]
		var wc: Dictionary = Game.combat["weapon_classes"][cls]
		lines.append(["%s → %s   우클릭 「%s」 · %s" % [wc["class_name"], a["name"], a["skill"]["name"], a["passive"]["note"]], colors[cls]])
	lines.append(["옷장에 전직 기념 모자 3종이 열렸습니다 (O 키)", Color(1.0, 0.9, 0.55)])
	for ln in lines:
		var l := Game.label(ln[0], 12, ln[1])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.modulate.a = 0.0
		box.add_child(l)
		var tl := l.create_tween()
		tl.tween_interval(0.35 * (box.get_child_count() - 1))
		tl.tween_property(l, "modulate:a", 1.0, 0.3)
	var tb := board.create_tween()
	tb.tween_interval(6.5)
	tb.tween_property(board, "modulate:a", 0.0, 0.8)
	tb.tween_callback(board.queue_free)
	player.hp = Game.max_hp()
	player.refresh_loadout()
	player.refresh_wardrobe()
	_refresh_power()
	_refresh_loadout_hud()
	get_tree().create_timer(1.2).timeout.connect(func() -> void:
		if open_spot == null and _map == null and _ui == null:
			player.can_move = true)


## 마을 주민 생활 모션. 그림은 기존 캐릭터 스프라이트를 색만 바꿔 쓴다(대장장이 = 갑옷 차림, 약초상 = 녹색 두건)
func _build_npcs() -> void:
	var by_id: Dictionary = {}
	for s in cfg["spots"]:
		by_id[s["id"]] = s
	var chars := "res://assets/sprites/characters/char_%s.png"
	var smith := TownNpc.new()
	smith.role = "smith"
	smith.frames = [load(chars % "r0_c2")]
	smith.tint = Color(1.0, 0.82, 0.68)
	smith.position = _npc_spot(w(by_id["smithy"]["pos"]) + Vector2(-34, -4))
	var herb := TownNpc.new()
	herb.role = "herb"
	herb.frames = [load(chars % "r0_c4"), load(chars % "r1_c4")]
	var g := w(by_id["greenhouse"]["pos"])
	herb.a = _npc_spot(g + Vector2(-46, 16))
	herb.b = _npc_spot(g + Vector2(46, 16))
	herb.position = herb.a
	for n in [smith, herb]:
		n.player = player
		n.fx = $Fx
		$Props.add_child(n)


## 걸을 수 있는 가장 가까운 자리(주민이 담이나 건물 위에 서지 않게)
func _npc_spot(p: Vector2) -> Vector2:
	var g: Dictionary = cfg["grid"]
	for radius in range(0, 8):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var q := p + Vector2(dx, dy) * _cc
				if not _blocked(int(q.y / _cc), int((q.x - float(g["offset_x"])) / _cc)):
					return q
	return p


# ---------------------------------------------------------------- HUD
func _build_hud() -> void:
	var title := Game.label("에테르 광장", 12, Game.GOLD)
	title.position = Vector2(212, 5)      # 왼쪽 위는 프로필 카드(PlayerHud)
	hud.add_child(title)
	_district_l = Game.label("", 12, Color(0.8, 0.9, 1.0))
	_district_l.position = Vector2(212, 21)
	hud.add_child(_district_l)

	_power_l = Game.label("", 12, Color.WHITE)
	_power_l.position = Vector2(340, 5)
	_power_l.size = Vector2(292, 16)
	_power_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(_power_l)
	_refresh_power()

	var hint := Game.label("WASD 이동 · Shift 질주 · Space 대시 · E 상호작용 · I 가방 · C 캐릭터 · O 옷장", 12, Color(1, 1, 1, 0.55))
	hint.position = Vector2(8, 335)
	hud.add_child(hint)
	_build_combat_hud()
	phud = PlayerHud.new()
	phud.player = player      # 프로필 카드(고양이 얼굴·체력·자원·골드)
	phud.log_bottom = 278.0
	hud.add_child(phud)
	phud.open_character.connect(func() -> void:
		if _ui == null and _map == null:
			_open_ui("character"))
	_adv_l = Game.label("★ 전직할 수 있습니다 — 광장 마법진 오른쪽 「전직의 제단」에서 E", 12, Color(1.0, 0.88, 0.45))
	_adv_l.position = Vector2(0, 62)      # 왼쪽 위 프로필 카드(4~56) 아래
	_adv_l.size = Vector2(640, 16)
	_adv_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_adv_l.visible = false
	hud.add_child(_adv_l)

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



func _build_combat_hud() -> void:
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.6)
	back.position = Vector2(8, 39)
	back.size = Vector2(92, 7)
	hud.add_child(back)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.86, 0.2, 0.22)
	_hp_fill.position = Vector2(9, 40)
	_hp_fill.size = Vector2(90, 5)
	hud.add_child(_hp_fill)
	_shield_fill = ColorRect.new()
	_shield_fill.color = Color(0.45, 0.88, 1.0, 0.9)
	_shield_fill.position = Vector2(9, 40)
	_shield_fill.size = Vector2(0, 2)
	hud.add_child(_shield_fill)
	_hp_l = Game.label("", 12, Color.WHITE)
	_hp_l.position = Vector2(104, 33)
	hud.add_child(_hp_l)
	for old in [back, _hp_fill, _shield_fill, _hp_l]:      # 예전 체력 바: 값은 계속 맞추되 보이지 않는다(프로필 카드가 대신)
		old.visible = false

	_loadout_l = Game.label("", 12, Game.GOLD)
	_loadout_l.position = Vector2(8, 282)
	hud.add_child(_loadout_l)
	_rune_l = Game.label("", 12, Color(0.75, 0.9, 1.0))
	_rune_l.position = Vector2(8, 296)
	hud.add_child(_rune_l)
	var row := HBoxContainer.new()
	row.position = Vector2(8, 311)
	row.add_theme_constant_override("separation", 4)
	hud.add_child(row)
	for i in 3:
		var box := PanelContainer.new()
		var st := Game.panel_style(Color(0.45, 0.46, 0.55), Color(0.05, 0.05, 0.09, 0.8))
		st.set_content_margin_all(3)
		box.add_theme_stylebox_override("panel", st)
		row.add_child(box)
		var l := Game.label("", 12, Color.WHITE)
		box.add_child(l)
		_slot_l.append(l)
	player.loadout_changed.connect(_refresh_loadout_hud)
	_refresh_loadout_hud()


func _name_of(d: Dictionary, none := "없음") -> String:
	return d["name"] if not d.is_empty() else none


func _refresh_loadout_hud() -> void:
	var w := Game.weapon()
	var grade: String = Game.combat["grades"][Game.weapon_grade]["name"]
	var el := ""
	if Game.weapon_element != "":
		el = " · " + Game.combat["elements"][Game.weapon_element]["name"]
	_loadout_l.text = "%s · %s%s      %s   (I 가방 · O 옷장)" % [w["name"], grade, el, Game.weapon_slots_text()]
	_rune_l.text = "룬  %s / %s / %s" % [_name_of(Game.form_rune(), "형태 없음"), _name_of(Game.modifier(), "부여 없음"), _name_of(Game.catalyst(), "촉매 없음")]
	_refresh_power()


func _update_combat_hud() -> void:
	var max_hp := Game.max_hp()
	_hp_fill.size.x = 90.0 * clampf(player.hp / max_hp, 0.0, 1.0)
	_shield_fill.size.x = 90.0 * clampf(player.shield / max_hp, 0.0, 1.0)
	_hp_l.text = "%d / %d%s" % [int(player.hp), int(max_hp), ("  +%d" % int(player.shield)) if player.shield > 0.5 else ""]
	_slot_l[0].text = "좌클릭 " + Game.weapon()["basic_attack"]["name"]
	var skill := Game.skill_def()
	var charges := ""
	if Game.skill_max_charges() > 1:
		charges = " x%d" % player.skill_charges
	if player.skill_charges > 0:
		_slot_l[1].text = "우클릭 %s%s" % [skill["name"], charges]
		_slot_l[1].modulate = Color(1, 0.92, 0.55)
	else:
		_slot_l[1].text = "우클릭 %s  %.1f" % [skill["name"], player.skill_cd]
		_slot_l[1].modulate = Color(0.55, 0.55, 0.62)
	if player.dash_cd > 0.0:
		_slot_l[2].text = "Space 대시  %.1f" % player.dash_cd
		_slot_l[2].modulate = Color(0.55, 0.55, 0.62)
	else:
		_slot_l[2].text = "Space 대시"
		_slot_l[2].modulate = Color(0.6, 0.95, 1.0)


func _refresh_power() -> void:
	_power_l.text = "Lv.%d %s   전투력 %d" % [Game.level, Game.class_title(), Game.combat_power()]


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
	if Game.FACILITIES_OPEN and SPOT_UI.has(s["id"]):
		return false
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
		"altar":
			var a: Dictionary = Game.advancement()
			var boss_ok := int(Game.cleared.get(String(a["require_stage"]), 0)) > 0
			if Game.advanced:
				_line("전직을 마쳤습니다.", Game.GOLD)
			else:
				_line("[%s] 에테르 레벨 %d 이상 (지금 Lv.%d)" % ["달성" if Game.level >= int(a["require_level"]) else "미달", int(a["require_level"]), Game.level],
					Color(0.6, 1.0, 0.65) if Game.level >= int(a["require_level"]) else Color(1, 0.55, 0.5))
				_line("[%s] 1막 최종 보스 '가라앉은 왕' 처치" % ("달성" if boss_ok else "미달"), Color(0.6, 1.0, 0.65) if boss_ok else Color(1, 0.55, 0.5))
			_box.add_child(HSeparator.new())
			for cls in Game.WEAPON_KEYS:
				var ac: Dictionary = a["classes"][cls]
				_line("%s → %s (%s) · %s" % [Game.combat["weapon_classes"][cls]["class_name"], ac["name"], ac["name_en"], ac["passive"]["note"]], Color(1, 0.9, 0.5))
				_line("   우클릭 「%s」 %s" % [ac["skill"]["name"], ac["skill"]["brief"]], Color(0.92, 0.92, 0.96))
		"mirror":
			_build_mirror_ui()
		"loadout":
			_build_loadout_ui()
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
	_panel.custom_minimum_size.x = 420.0 if s["kind"] == "altar" else 0.0
	_line("E / Esc 닫기", Color(0.6, 0.62, 0.72))
	_panel.visible = true
	_place(_panel, -1)
	_place.call_deferred(_panel, -1)


func _close() -> void:
	open_spot = null
	player.can_move = true
	_panel.visible = false
	Save.save()         # 거울에서 바꾼 성별·외형을 남긴다


## 시설 화면을 연다. kind: alchemy | inventory | forge | furnace
func _open_ui(kind: String) -> Node:
	if _ui != null:
		return _ui
	_ui = load(UI_SCENES[kind]).instantiate() if UI_SCENES.has(kind) else CharacterUI.new()
	player.can_move = false
	_prompt.visible = false
	add_child(_ui)
	var opened := _ui
	_ui.closed.connect(func() -> void:
		opened.queue_free()
		if _ui == opened:
			_ui = null
		player.can_move = true
		# 장비·외형이 바뀌었을 수 있으니 손에 든 무기·체력·전투력 표시를 맞춘다
		player.refresh_look()
		player.refresh_loadout()
		player.hp = Game.max_hp()
		_refresh_power()
		_refresh_loadout_hud())
	if kind == "alchemy":
		_ui.mythic.connect(_mythic_pillar)
	if kind == "board":      # 게시판의 '월드맵' 버튼: 게시판을 닫고 지도를 편다
		_ui.open_map.connect(func() -> void:
			opened.close()
			_open_map(Game.storm_act() if Game.open_acts().has(Game.storm_act()) else 1))
	return _ui


## 신화 연성: 광장 마법진 위로 황금 빛기둥이 솟는다
func _mythic_pillar() -> void:
	var at := Vector2.ZERO
	for s in cfg["spots"]:
		if s["id"] == "circle":
			at = w(s["pos"])
	for i in 3:
		var beam := Polygon2D.new()
		var half := 34.0 - i * 11.0
		beam.polygon = PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half * 0.7, -420), Vector2(-half * 0.7, -420)])
		beam.color = Color(1.0, 0.85 - i * 0.05, 0.35 + i * 0.2, 0.3)
		beam.material = _add_material()
		beam.position = at
		beam.z_index = 40
		add_child(beam)
		var tw := beam.create_tween()
		tw.tween_property(beam, "scale:x", 1.0, 0.25).from(0.05).set_ease(Tween.EASE_OUT)
		tw.tween_interval(5.0)
		tw.tween_property(beam, "modulate:a", 0.0, 1.5)
		tw.tween_callback(beam.queue_free)
	var ring := _glow(at, Color(1.0, 0.85, 0.4), 150.0, 0.9)
	if ring.get_parent() == null:
		add_child(ring)
	var tr := ring.create_tween()
	tr.tween_interval(5.0)
	tr.tween_property(ring, "modulate:a", 0.0, 1.5)
	tr.tween_callback(ring.queue_free)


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


# ---------------------------------------------------------------- 무기 거치대(장착 패널)
func _loadout_rows() -> Array:
	var c := Game.combat
	var forms: Array = [""]
	for r in Game.weapon()["form_runes"]:
		forms.append(r["id"])
	var mods: Array = [""]
	for r in c["skill_runes"]["modifier_pool"]:
		mods.append(r["id"])
	var cats: Array = [""]
	for r in c["skill_runes"]["catalyst_pool"]:
		cats.append(r["id"])
	return [
		{"key": "weapon", "name": "무기", "options": c["weapon_classes"].keys(), "value": Game.weapon_class},
		{"key": "grade", "name": "등급", "options": Game.GRADES, "value": Game.weapon_grade},
		{"key": "element", "name": "원소", "options": [""] + c["elements"].keys(), "value": Game.weapon_element},
		{"key": "form", "name": "슬롯1 형태", "options": forms, "value": Game.rune_form},
		{"key": "modifier", "name": "슬롯2 부여", "options": mods, "value": Game.rune_modifier},
		{"key": "catalyst", "name": "슬롯3 촉매", "options": cats, "value": Game.rune_catalyst},
	]


## 선택지 하나의 [표시 이름, 설명]
func _loadout_text(key: String, value: String) -> Array:
	var c := Game.combat
	match key:
		"weapon":
			var w: Dictionary = c["weapon_classes"][value]
			return ["%s (%s)" % [w["name"], Game.class_title(String(value))], "%s — 좌클릭 %s · 우클릭 %s" % [w["role"], w["basic_attack"]["name"], w["skill"]["name"]]]
		"grade":
			var g: Dictionary = c["grades"][value]
			return [g["name"], "공격력 배율 x%.1f%s" % [g["power_mult"], "" if g["element"] else " · 원소 불가(희귀부터)"]]
		"element":
			if value == "":
				return ["없음", "원소 없는 무기"]
			return [c["elements"][value]["name"], c["elements"][value]["effect"]]
	if value == "":
		return ["없음", "비워 둠"]
	var rune: Dictionary = {"form": Game._find(Game.weapon()["form_runes"], value),
		"modifier": Game._find(c["skill_runes"]["modifier_pool"], value),
		"catalyst": Game._find(c["skill_runes"]["catalyst_pool"], value)}[key]
	return [rune["name"], rune["effect"]]


func _build_loadout_ui() -> void:
	_lo_lines.clear()
	for i in 6:
		_lo_lines.append(_line("", Color.WHITE))
	_box.add_child(HSeparator.new())
	_lo_desc = _line("", Color(0.8, 0.95, 1.0), true)
	_lo_desc.custom_minimum_size = Vector2(300, 30)
	_line("W / S 항목   A / D 변경   — 닫고 허수아비를 쳐 보세요", Color(1, 0.9, 0.5))
	_refresh_loadout_ui()


func _refresh_loadout_ui() -> void:
	var rows := _loadout_rows()
	for i in rows.size():
		var r: Dictionary = rows[i]
		var text: Array = _loadout_text(r["key"], r["value"])
		var on := i == _lo_row
		_lo_lines[i].text = "%s %s   ◀ %s ▶" % ["▶" if on else "  ", r["name"], text[0]]
		_lo_lines[i].add_theme_color_override("font_color", Game.GOLD if on else Color(0.82, 0.82, 0.88))
		if on:
			_lo_desc.text = text[1]


func _loadout_input(e: InputEvent) -> bool:
	var rows := _loadout_rows()
	if e.is_action_pressed("move_up"):
		_lo_row = (_lo_row - 1 + rows.size()) % rows.size()
	elif e.is_action_pressed("move_down"):
		_lo_row = (_lo_row + 1) % rows.size()
	elif e.is_action_pressed("move_left") or e.is_action_pressed("move_right"):
		var r: Dictionary = rows[_lo_row]
		var opts: Array = r["options"]
		var step := -1 if e.is_action_pressed("move_left") else 1
		var value: String = opts[(opts.find(r["value"]) + step + opts.size()) % opts.size()]
		match r["key"]:
			"weapon": Game.set_weapon(value)
			"grade": Game.set_grade(value)
			"element": Game.set_element(value)
			"form": Game.rune_form = value
			"modifier": Game.rune_modifier = value
			"catalyst": Game.rune_catalyst = value
		player.refresh_loadout()
	else:
		return false
	Sfx.play("ui")
	_refresh_loadout_ui()
	_place.call_deferred(_panel, -1)
	return true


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
		if s["kind"] == "dummy":
			continue
		var dist := player.position.distance_to(w(s["pos"]))
		if dist <= float(s["radius"]) * k and dist < best:
			best = dist
			near = s
	if open_spot == null and _map == null and _ui == null and near != null:
		var lock := "  (잠김)" if _is_locked(near) else ""
		var text := "[E] %s — %s%s" % [near["name"], near["role"], lock]
		if near["kind"] == "altar":
			text = "[E] 전직의 제단 — %s" % ("전직 의식을 시작한다" if Game.can_advance() else ("전직 완료 · 내용 보기" if Game.advanced else "전직 조건 보기"))
		if _prompt_l.text != text or not _prompt.visible:
			_prompt_l.text = text
			_prompt.visible = true
			_place(_prompt, 262)
	else:
		_prompt.visible = false

	_update_combat_hud()
	_update_altar()


func _open_map(act: int) -> void:
	_map = preload("res://scenes/WorldMapUI.tscn").instantiate()
	_map.start_act = act
	player.can_move = false
	_prompt.visible = false
	add_child(_map)
	_map.closed.connect(func() -> void:
		_map.queue_free()
		_map = null
		player.can_move = true)


func _unhandled_input(e: InputEvent) -> void:
	if _map != null or _ui != null:
		return
	if open_spot != null:
		if open_spot["kind"] == "mirror" and _mirror_input(e):
			return
		if open_spot["kind"] == "loadout" and _loadout_input(e):
			return
		if e.is_action_pressed("interact") or e.is_action_pressed("cancel"):
			_close()
		return
	if e.is_action_pressed("interact") and near != null:
		Sfx.play("ui")
		if near["kind"] == "portal":
			Game.portal_return()
		elif near["kind"] == "altar" and Game.can_advance():
			_advance_ceremony()
		elif near["kind"] == "worldmap" or (near["kind"] == "pillar" and not _is_locked(near)):
			_open_map(int(near.get("act", 1)))
		elif SPOT_UI.has(near["id"]) and not _is_locked(near):
			_open_ui(SPOT_UI[near["id"]])
		else:
			_open(near)
	elif e.is_action_pressed("inventory"):
		Sfx.play("ui")
		_open_ui("inventory")
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_C:      # 캐릭터(스탯·펫)
		Sfx.play("ui")
		_open_ui("character")
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_O:      # 옷장
		Sfx.play("ui")
		_open_ui("wardrobe")
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_3:
		_switch_weapon(e.physical_keycode - KEY_1)


## 숫자 키 1~3: 대검·활·지팡이로 바꿔 든다
func _switch_weapon(i: int) -> void:
	if Game.switch_class(Game.WEAPON_KEYS[i]):
		Sfx.play("ui")
		player.refresh_loadout()
		player.hp = Game.max_hp()
	else:
		Sfx.play("deny")


# ---------------------------------------------------------------- 개발용
## 귀환 포탈로 왔으면 도착 지점 옆에 던전으로 돌아가는 포탈이 열려 있다
func _build_return_portal() -> void:
	cfg["spots"] = cfg["spots"].filter(func(s) -> bool: return s["id"] != "return_portal")
	if Game.parked == null:
		return
	var at: Vector2 = player.position + Vector2(0, 34)
	var portal := Portal.new()
	portal.position = at
	add_child(portal)
	portal.z_index = 0          # 마을 배경 그림(z 0) 바로 위, 캐릭터 아래에 깔리게 한다
	move_child(portal, $Map.get_index() + 1)
	cfg["spots"].append({"id": "return_portal", "kind": "portal", "name": "귀환 포탈", "role": "아까 그 던전으로 돌아간다",
		"pos": [at.x / k, at.y / k], "radius": 34.0 / k})
	if (Game.dev.has("portaltest") or Game.dev.has("portalfight")) and not Game.dev.has("portalstay"):
		get_tree().create_timer(2.0).timeout.connect(Game.portal_return)


func _apply_dev_args() -> void:
	_build_return_portal()
	var dev := Game.dev
	if dev.has("map"):
		_open_map.call_deferred(int(dev["map"]))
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
	if dev.has("nohud"):
		hud.visible = false
	if dev.has("grid"):
		var ov := Node2D.new()
		ov.z_index = 50
		add_child(ov)
		ov.draw.connect(_draw_overlay.bind(ov))
		ov.queue_redraw()
	if dev.has("ui"):        # --ui=alchemy|inventory|forge|furnace [--uitab=1] : 시설 화면을 바로 연다
		_dev_ui.call_deferred()
	if dev.has("geartest"):      # --scene=town --geartest : 장비 5칸·인챈트·세이브 변환·옷장 자가 검사
		_gear_selftest.call_deferred()
	if dev.has("loop"):
		_loop.call_deferred()
	if dev.has("open"):
		for s in cfg["spots"]:
			if s["id"] == dev["open"]:
				player.position = w(s["pos"])
				_open.call_deferred(s)


func _dev_ui() -> void:
	var ui := _open_ui(Game.dev["ui"])
	if Game.dev.has("uitab"):
		if ui.has_method("set_tab"):
			ui.set_tab(int(Game.dev["uitab"]))
		else:
			ui._set_tab(int(Game.dev["uitab"]))
	if Game.dev.has("craft"):
		for i in int(Game.dev["craft"]):
			await ui.craft()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## --loop : 연금술 뽑기 → 장착·강화 → 출정 → (던전 자동 플레이) → 귀환 → 분해 → 저장 까지 한 바퀴를 스스로 돌린다
func _loop() -> void:
	await _wait(0.8)
	if Game.loop_phase == 0:
		Game.loop_phase = 1
		Game.test("loop", "1 광장 도착 · " + Game.digest())
		var al := _open_ui("alchemy")
		await _wait(0.4)
		await Game.snap("1_alchemy")
		for t in ["weapon", "armor", "trinket"]:      # trinket = 반지·귀걸이 중 하나
			al.target = t
			al.refresh()
			await al.craft()
			await _wait(0.3)
		await Game.snap("2_crafted")
		Game.pity = 100.0          # 천장 100% → 신화 확정 경로
		al.mats = ["heart", "ember", "mana"]
		al.target = "weapon"
		al.refresh()
		await _wait(0.2)
		await Game.snap("3_pity_full")
		await al.craft()
		await _wait(0.7)
		await Game.snap("4_mythic")
		await _wait(2.6)
		al.close()
		await _wait(0.4)
		await Game.snap("5_pillar")
		var inv := _open_ui("inventory")
		await _wait(0.3)
		await Game.snap("6_inventory")
		inv.equip_best()
		await _wait(0.3)
		await Game.snap("7_equipped")
		inv.close()
		await _wait(0.3)
		var forge := _open_ui("forge")
		await _wait(0.2)
		for i in 3:
			forge.enhance_selected()
			await _wait(0.25)
		await Game.snap("8_forge")
		forge.set_tab(1)
		await _wait(0.2)
		await Game.snap("9_runes")
		forge.close()
		await _wait(0.3)
		var board := _open_ui("board")
		await _wait(0.3)
		await Game.snap("9a_board_day1")
		board.claim_supply()
		await _wait(0.3)
		await Game.snap("9b_supply_claimed")
		board.set_tab(1)
		await _wait(0.3)
		await Game.snap("9c_bounties")
		board.close()
		await _wait(0.3)
		Save.save()
		Game.test("loop", "2 출정 전 · " + Game.digest())
		_open_map(1)
		await _wait(0.5)
		await Game.snap("10_worldmap")
		Game.start_run(Game.dev.get("loopstage", "a1_s05"), [])
	else:
		Game.test("loop", "3 귀환 · " + Game.digest())
		var board2 := _open_ui("board")
		await _wait(0.3)
		await Game.snap("10a_board_day2")
		board2.claim_supply()
		await _wait(0.3)
		board2.set_tab(1)
		await _wait(0.3)
		await Game.snap("10b_bounties_done")
		for i in 3:
			board2.claim_bounty(i)
		await _wait(0.3)
		await Game.snap("10c_bounties_new")
		board2.close()
		await _wait(0.3)
		var fur := _open_ui("furnace")
		await _wait(0.3)
		await Game.snap("11_furnace")
		fur.dismantle_now()
		await _wait(0.4)
		await Game.snap("12_dismantled")
		fur.close()
		await _wait(0.3)
		var inv2 := _open_ui("inventory")
		await _wait(0.3)
		await Game.snap("13_final")
		inv2.close()
		Save.save()
		print("TEST digest ", Game.digest())
		print("TEST SUMMARY ", Game.test_count)
		await _wait(0.5)
		get_tree().quit()


func _draw_overlay(ov: Node2D) -> void:
	var g: Dictionary = cfg["grid"]
	var cell := _cc
	for r in _crows:
		for c in _ccols:
			var rect := Rect2(g["offset_x"] + c * cell, r * cell, cell, cell)
			if not grid[r][c]:
				ov.draw_rect(rect, Color(1, 0.15, 0.15, 0.3))
	for c in range(0, int(g["cols"]) + 1, 5):
		var x: float = g["offset_x"] + c * float(g["cell"])
		ov.draw_line(Vector2(x, 0), Vector2(x, 672), Color(1, 1, 1, 0.25), 1.0)
	for r in range(0, int(g["rows"]) + 1, 5):
		ov.draw_line(Vector2(72, r * float(g["cell"])), Vector2(1512, r * float(g["cell"])), Color(1, 1, 1, 0.25), 1.0)
	if Game.dev.has("ticks"):     # ref 좌표 눈금(50 간격, 100마다 숫자) — 충돌 맞출 때 쓴다
		var font := ThemeDB.fallback_font
		for x in range(0, 2600, 50):
			ov.draw_line(Vector2(x * k, 0), Vector2(x * k, 672), Color(1, 1, 0.3, 0.5 if x % 100 == 0 else 0.2), 0.5)
		for y in range(0, 1100, 50):
			ov.draw_line(Vector2(0, y * k), Vector2(1600, y * k), Color(0.3, 1, 1, 0.5 if y % 100 == 0 else 0.2), 0.5)
		for x in range(0, 2600, 100):
			for y in range(0, 1100, 100):
				ov.draw_string(font, Vector2(x * k + 1, y * k + 6), "%d,%d" % [x, y], HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(1, 1, 1, 0.9))
		return
	for s in cfg["spots"]:
		ov.draw_arc(w(s["pos"]), float(s["radius"]) * k, 0, TAU, 32, Color(1, 0.9, 0.2, 0.9), 1.5)


# ---------------------------------------------------------------- 자가 검사(--geartest)
func _check(name: String, ok: bool, detail := "") -> void:
	print("TEST check %s %s %s" % ["PASS" if ok else "FAIL", name, detail])


func _gear_selftest() -> void:
	await _wait(0.3)
	if Game.dev.has("skillpettest"):      # 개발용: 마지막 묶음(스킬·펫·관리자 맵·의상 방향·하보크 연사)만 빠르게
		await _skill_pet_map_selftest()
		await _outfit_havoc_selftest()
		await _sunny_ui_selftest()
		print("TEST geartest done")
		get_tree().quit()
		return
	# ① 예전 저장(버전 1: 쌍단검·해머·장신구 3칸) 불러오기
	var old := Game.to_save()
	old["version"] = 1
	for key in ["hats_owned", "dyes_owned", "hat", "hat_show", "hair_dye", "cloth_dye"]:
		old.erase(key)
	old["inventory"] = [
		{"uid": 1, "slot": "weapon", "cls": "daggers", "grade": "rare", "enhance": 5, "element": "fire"},
		{"uid": 2, "slot": "armor", "cls": "", "grade": "common", "enhance": 2, "element": ""},
		{"uid": 3, "slot": "trinket", "cls": "", "grade": "rare", "enhance": 0, "element": ""},
		{"uid": 4, "slot": "weapon", "cls": "hammer", "grade": "legendary", "enhance": 9, "element": ""}]
	old["equipped"] = {"weapon": 1, "armor": 2, "trinket": 3}
	old["next_uid"] = 5
	old["runes"] = {"form": "dg_fan", "modifier": "", "catalyst": ""}
	Game.from_save(old)
	var a := Game.item(1)
	var b := Game.item(4)
	var c := Game.item(3)
	_check("migrate_daggers", a["cls"] == "greatsword" and a["grade"] == "rare" and int(a["enhance"]) == 5, Game.item_name(a))
	_check("migrate_hammer", b["cls"] == "greatsword" and b["grade"] == "legendary" and int(b["enhance"]) == 9, Game.item_name(b))
	_check("migrate_trinket", c["slot"] == "ring" and c["opts"].has("crit_chance") and int(Game.equipped["ring1"]) == 3, str(c["opts"]))
	_check("new_slots_default", int(Game.equipped["ring2"]) == -1 and int(Game.equipped["earring"]) == -1 and Game.weapon_class == "greatsword" and Game.rune_form == "", str(Game.equipped))
	player.refresh_loadout()
	# ② 3직업 전환(1~3 키와 같은 길)
	Game.add_item("weapon", "rare", "bow")
	Game.add_item("weapon", "uncommon", "staff")
	var seen: Array = []
	for i in 3:
		_switch_weapon(i)
		seen.append(Game.weapon_class)
		await _wait(0.1)
	_check("class_switch", seen == ["greatsword", "bow", "staff"] and Game.combat["weapon_classes"].size() == 3, str(seen))
	_check("switch_picks_best", Game.switch_class("greatsword") and int(Game.equipped["weapon"]) == 4, Game.item_name(Game.item(int(Game.equipped["weapon"]))))
	# ③ 반지 2칸: 빈 칸 우선, 다 차면 1번과 교체. 귀걸이 1칸
	var r2 := Game.add_item("ring", "rare", "", "", 2)
	var r3 := Game.add_item("ring", "legendary", "", "", 3)
	var e1 := Game.add_item("earring", "rare", "", "", 3)
	Game.equip(int(r2["uid"]))
	_check("ring_fills_empty", int(Game.equipped["ring1"]) == 3 and int(Game.equipped["ring2"]) == int(r2["uid"]), str(Game.equipped))
	Game.equip(int(r3["uid"]))
	_check("ring_replaces_first", int(Game.equipped["ring1"]) == int(r3["uid"]) and int(Game.equipped["ring2"]) == int(r2["uid"]), str(Game.equipped))
	Game.equip(int(e1["uid"]))
	_check("earring_slot", int(Game.equipped["earring"]) == int(e1["uid"]) and e1["opts"].has("max_hp_pct") and e1["opts"].has("armor_pct"), str(e1["opts"]))
	var ms_lo := 9.0
	var ms_hi := 0.0
	for i in 400:      # 반지·귀걸이 이동 속도 옵션은 어느 막·등급에서도 +8% ~ +18% 안에서 나온다
		var ro: Dictionary = Game.roll_options(["ring", "earring"][i % 2], Game.GRADES[i % Game.GRADES.size()], 1 + i % 3)
		if ro.has("move_speed"):
			ms_lo = minf(ms_lo, float(ro["move_speed"]))
			ms_hi = maxf(ms_hi, float(ro["move_speed"]))
	_check("move_speed_option_range", ms_lo >= 0.08 and ms_hi <= 0.18 and ms_hi > ms_lo, "%.3f ~ %.3f" % [ms_lo, ms_hi])
	_check("ring_lines", r3["opts"].has("attack_pct") and r3["opts"].size() >= 3 and r3["opts"].size() <= 4, str(r3["opts"]))
	_check("act_scaling", float(Game.roll_options("ring", "rare", 3)["attack_pct"]) > float(Game.roll_options("ring", "rare", 1)["attack_pct"]), "")
	# ④ 인챈트
	Game.materials["scroll_normal"] = 50
	Game.materials["scroll_blessed"] = 50
	Game.materials["scroll_cursed"] = 50
	var w := Game.add_item("weapon", "rare", "greatsword")
	var wid := int(w["uid"])
	Game.dev["enchantroll"] = "0.99"       # 확률 구간이면 반드시 실패하는 주사위
	for i in 6:
		Game.enchant(wid, "scroll_normal")
	_check("safe_to_6", int(w["enhance"]) == 6 and not Game.item(wid).is_empty(), "+%d" % int(w["enhance"]))
	Game.dev["enchantdelta"] = "4"
	var res := Game.enchant(wid, "scroll_cursed")
	_check("cursed_at_6_safe_plus4", res["ok"] and int(w["enhance"]) == 10 and is_equal_approx(float(res["chance"]), 1.0), "+%d" % int(w["enhance"]))
	_check("chance_table", is_equal_approx(Game.enchant_chance({"slot": "weapon", "enhance": 7}), 0.5) and is_equal_approx(Game.enchant_chance({"slot": "armor", "enhance": 8}), 0.35)
		and is_equal_approx(Game.enchant_chance({"slot": "weapon", "enhance": 9}), 0.2) and is_equal_approx(Game.enchant_chance({"slot": "weapon", "enhance": 12}), 0.1)
		and is_equal_approx(Game.enchant_chance({"slot": "ring", "enhance": 3}), 1.0) and is_equal_approx(Game.enchant_chance({"slot": "ring", "enhance": 4}), 0.5)
		and is_equal_approx(Game.enchant_chance({"slot": "earring", "enhance": 5}), 0.3) and is_equal_approx(Game.enchant_chance({"slot": "ring", "enhance": 7}), 0.15), "")
	Game.dev["enchantroll"] = "0.05"       # 10% 구간도 통과하는 주사위
	Game.dev["enchantdelta"] = "3"
	res = Game.enchant(wid, "scroll_blessed")
	_check("blessed_plus3_on_success", res["ok"] and int(w["enhance"]) == 13, "+%d" % int(w["enhance"]))
	Game.equip(wid)
	var crystals := int(Game.materials.get("broken_crystal", 0))
	Game.dev["enchantroll"] = "0.99"
	res = Game.enchant(wid, "scroll_blessed")
	_check("fail_destroys_any_scroll", res["destroyed"] and Game.item(wid).is_empty() and int(Game.materials.get("broken_crystal", 0)) > crystals
		and int(Game.equipped["weapon"]) != wid and not Game.item(int(Game.equipped["weapon"])).is_empty(), "결정 +%d" % int(res["shards"]))
	var w2 := Game.add_item("weapon", "common", "bow")
	Game.dev["enchantdelta"] = "-1"
	res = Game.enchant(int(w2["uid"]), "scroll_cursed")
	_check("cursed_floor_zero", res["ok"] and int(w2["enhance"]) == 0, "+%d" % int(w2["enhance"]))
	Game.dev["enchantdelta"] = "1"
	var before := Game.gear("attack_pct")
	var ring_now := Game.item(int(Game.equipped["ring1"]))
	var base := float(ring_now["opts"]["attack_pct"])
	Game.enchant(int(ring_now["uid"]), "scroll_normal")
	Game.enchant(int(ring_now["uid"]), "scroll_normal")
	_check("option_scales_10pct", is_equal_approx(Game.gear("attack_pct") - before, base * (pow(1.1, 2) - 1.0)), "%.4f → %.4f" % [before, Game.gear("attack_pct")])
	var atk0 := Game.attack()
	var eq := Game.item(int(Game.equipped["weapon"]))
	var e0 := int(eq["enhance"])
	eq["enhance"] = 0
	Game.apply_equipped()
	var a0 := Game.attack()
	eq["enhance"] = 1
	Game.apply_equipped()
	_check("base_scales_10pct", is_equal_approx(Game.attack() / a0, 1.1), "%.3f" % (Game.attack() / a0))
	eq["enhance"] = e0
	Game.apply_equipped()
	for step in [[7, "푸른 오라"], [9, "황금 오라"], [11, "붉은 신화 오라"]]:
		Game.weapon_enhance = int(step[0])
		_check("aura_%d" % int(step[0]), String(Game.weapon_aura().get("name", "")) == step[1] and player._area() > 1.0, String(Game.weapon_aura().get("name", "")))
	Game.apply_equipped()
	player.refresh_loadout()
	Game.dev.erase("enchantroll")
	Game.dev.erase("enchantdelta")
	# ⑤ 고유 장비
	var u := Game.make_unique("u_red_sword")
	Game.take_item(u)
	_check("unique_fixed_opts", Game.item_name(u).contains("붉은 비룡의 심장검") and u["opts"].has("lifesteal") and u["cls"] == "greatsword", Game.item_name(u))
	# ⑥ 옷장: 모자 표시/벗기, 염색 셰이더, 도감 보너스
	var drop0 := Game.gear("drop_rate")
	Game.unlock_cosmetic("hat_crown")
	Game.unlock_cosmetic("dye_blood")
	Game.unlock_cosmetic("dye_cobalt")
	_check("collection_bonus", is_equal_approx(Game.gear("drop_rate") - drop0, 0.015) and is_equal_approx(Game.gear("gold_gain"), 0.03 + _opt_sum("gold_gain")), "드랍 +%.3f" % (Game.gear("drop_rate") - drop0))
	Game.hat = "hat_crown"
	Game.hat_show = true
	player.refresh_wardrobe()
	var on: bool = player._hat.visible and player._hat.texture is ImageTexture
	Game.hat_show = false
	player.refresh_wardrobe()
	_check("hat_toggle", on and not player._hat.visible, "")
	var all_hats := true
	for id in Wardrobe.HAT_IDS:
		var tex := Wardrobe.hat_texture(id)
		if not (tex is ImageTexture) or tex.get_width() != 20 or tex.get_image().get_used_rect().size.x < 10:
			all_hats = false
	_check("nine_hat_textures", all_hats and Wardrobe.HAT_IDS.size() == 9, "")
	Game.hair_dye = "dye_cobalt"
	Game.cloth_dye = "dye_blood"
	player.refresh_wardrobe()
	# 염색은 마스크로 구운 그림이다: 염색하면 다른 그림이 되고(머리·의상 픽셀이 실제로 바뀜), 지우면 원래 그림으로 돌아온다
	var base_tex: Texture2D = player._base["down"][0]
	var dyed_tex: Texture2D = player._frames["down"][0]
	_check("dye_on", dyed_tex != base_tex and _dye_diff(base_tex, dyed_tex) > 150, "바뀐 픽셀 %d" % _dye_diff(base_tex, dyed_tex))
	# 모든 외형·성별: 마스크가 있고, 염색하면 픽셀이 바뀌되 피부색(살구색)과 검은 외곽선은 하나도 바뀌지 않는다
	var all_ok := true
	var detail := ""
	for look in Game.looks():
		for g in ["male", "female"]:
			var t: Texture2D = load("res://assets/sprites/hero/hero_%s_r0_c0.png" % g) if look["id"] == "wanderer" else load(look[g])
			var d: Texture2D = Wardrobe.dyed(t, "dye_cobalt", "dye_blood")
			var changed := _dye_diff(t, d)
			var hurt := _dye_diff(t, d, true)
			detail += "%s/%s %d " % [look["id"], g, changed]
			if changed < 150 or hurt > 0:
				all_ok = false
				detail += "(피부·외곽선 %d!) " % hurt
	_check("dye_all_looks", all_ok, detail)
	Game.hair_dye = ""
	Game.cloth_dye = ""
	player.refresh_wardrobe()
	_check("dye_off", player._frames["down"][0] == player._base["down"][0], "")
	# ⑦ 새 저장(버전 2) 왕복
	Game.hat = "hat_crown"
	Game.hair_dye = "dye_cobalt"
	var snap := Game.to_save()
	var eq_before := str(Game.equipped)
	var count := Game.inventory.size()
	Game.from_save(JSON.parse_string(JSON.stringify(snap)))
	_check("save_roundtrip_v2", int(snap["version"]) == 2 and str(Game.equipped) == eq_before and Game.inventory.size() == count and Game.hat == "hat_crown"
		and Game.hair_dye == "dye_cobalt" and Game.hats_owned.has("hat_crown") and Game.dyes_owned.size() == 2 and Game.item(int(u["uid"]))["unique"] == "u_red_sword", eq_before)
	var wd := _open_ui("wardrobe")
	await _wait(0.2)
	wd.change(2, 1)
	wd.change(3, 1)
	wd.change(4, 1)
	wd.change(5, 1)
	_check("wardrobe_ui", true, "모자 %s / 보이기 %s / 머리 %s / 의상 %s" % [Game.hat, Game.hat_show, Game.hair_dye, Game.cloth_dye])
	wd.close()
	await _wait(0.2)
	var fg := _open_ui("forge")
	await _wait(0.2)
	fg.close()
	await _wait(0.2)
	var inv := _open_ui("inventory")
	await _wait(0.2)
	# ⑧ 가방의 염색약: 처음 쓰면 한 병이 줄며 해금되고 색이 입혀진다. 해금한 색은 병이 줄지 않고, 남는 병은 판다
	Game.dyes_owned.erase("dye_moss")
	Game.materials["dye_moss"] = 2
	Game.hair_dye = ""
	Game.cloth_dye = ""
	inv.tab = 2
	inv.sel = Game.dyes_in_bag().find("dye_moss")
	inv.refresh()
	inv.use_dye("hair")
	var first_ok: bool = Game.dyes_owned.has("dye_moss") and int(Game.materials["dye_moss"]) == 1 and Game.hair_dye == "dye_moss" and player._frames["down"][0] != player._base["down"][0]
	inv.use_dye("cloth")
	var again_ok: bool = int(Game.materials["dye_moss"]) == 1 and Game.cloth_dye == "dye_moss"
	var gold0: int = Game.gold
	inv.sell_dye()
	_check("dye_bag_use", first_ok and again_ok and int(Game.materials["dye_moss"]) == 0 and Game.gold == gold0 + int(Game.combat["gear"]["drops"]["dye_sell_gold"]),
		"첫 사용 %s · 재사용 %s · 남은 병 %d" % [first_ok, again_ok, int(Game.materials["dye_moss"])])
	inv.close()
	await _wait(0.2)
	# ⑨ 일반~희귀 일괄 분해: +0 일반·고급·희귀만 녹고, 강화한 장비·전설·고유·장착 중인 장비는 남는다
	var j1 := Game.add_item("ring", "common", "", "", 1)
	var j2 := Game.add_item("earring", "rare", "", "", 1)
	var keep1 := Game.add_item("ring", "rare", "", "", 1)
	keep1["enhance"] = 1
	var keep2 := Game.add_item("ring", "legendary", "", "", 1)
	var keep3 := Game.make_unique("u_red_sword")
	Game.take_item(keep3)
	var worn: Array = Game.EQUIP_SLOTS.map(func(sl) -> int: return int(Game.equipped[sl]))
	var fu := _open_ui("furnace")
	await _wait(0.2)
	fu.bulk_now()
	var left: Array = Game.inventory.map(func(it) -> int: return int(it["uid"]))
	var none_bulk: bool = Game.inventory.all(func(it) -> bool:
		return Game.is_equipped(it) or int(it["enhance"]) > 0 or String(it["unique"]) != "" or not Game.BULK_GRADES.has(it["grade"]))
	_check("bulk_dismantle_safe", not left.has(int(j1["uid"])) and not left.has(int(j2["uid"])) and left.has(int(keep1["uid"])) and left.has(int(keep2["uid"]))
		and left.has(int(keep3["uid"])) and none_bulk and worn == Game.EQUIP_SLOTS.map(func(sl) -> int: return int(Game.equipped[sl])), "남은 장비 %d점" % left.size())
	fu.close()
	await _wait(0.2)
	await _advance_selftest()
	await _stat_pet_selftest()
	await _vfx_proc_selftest()
	await _rescale_admin_selftest()
	await _skill_pet_map_selftest()
	await _outfit_havoc_selftest()
	await _sunny_ui_selftest()
	# 마지막: 방치형 사냥터(자동 전투·5종 펫·골드 성장·보스 도전·관리자). 끝나면 사냥터 쪽에서 "geartest done"을 찍고 끝낸다
	Game.run = {}
	Game.dev["arenatest"] = "1"
	Game.start_arena(0)


## 레벨업 스탯·수호 펫·공용 HUD·단축키 자가 검사(--geartest의 마지막)
func _stat_pet_selftest() -> void:
	var per := int(Game.stat_cfg()["points_per_level"])
	# ① 예전 저장(스탯·펫 없음) → 레벨에 맞는 포인트 소급 + 레벨 조건 펫(강아지 Lv.5, 요정 Lv.12) 자동 해금
	Game.level = 14
	var old := Game.to_save()
	for key in ["stats", "stat_points", "pets_owned", "pet"]:
		old.erase(key)
	Game.from_save(old)
	_check("old_save_stat_points", Game.stat_points == 13 * per and Game.stat_spent() == 0, "Lv.14 → %d점" % Game.stat_points)
	_check("old_save_pets_unlocked", Game.pets_owned.has("dog") and Game.pets_owned.has("fairy") and not Game.pets_owned.has("calf") and Game.pet == "dog", str(Game.pets_owned))
	var lv4 := Game.to_save()
	lv4.erase("stats")
	lv4.erase("pets_owned")
	lv4.erase("pet")
	lv4["level"] = 4
	Game.from_save(lv4)
	_check("old_save_low_level", Game.stat_points == 3 * per and Game.pets_owned.is_empty() and Game.pet == "", "Lv.4 → %d점, 펫 %d" % [Game.stat_points, Game.pets_owned.size()])
	# ② 레벨업마다 3점, Lv.5에서 강아지
	Game.xp = 0
	Game.add_xp(Game.xp_to_next())
	_check("levelup_points_and_dog", Game.level == 5 and Game.stat_points == 4 * per and Game.pets_owned.has("dog"), "Lv.%d 포인트 %d" % [Game.level, Game.stat_points])
	# ③ 스탯 분배: 힘 +2.5% 공격, 민첩 치명 +0.5%, 체력 HP +18·방어 +1.5, 지혜 마나 +12·스킬 +2.5%
	Game.level = 20
	Game.stats = {"str": 0, "agi": 0, "vit": 0, "wis": 0}
	Game.stat_points = 19 * per
	var atk0 := Game.attack()
	var crit0 := Game.crit_chance()
	var hp0 := Game.max_hp()
	var arm0 := Game.armor_value()
	Game.stat_add("str", 4)
	Game.stat_add("agi", 2)
	Game.stat_add("vit", 3)
	Game.stat_add("wis", 5)
	var over := Game.stat_add("str", 999)
	_check("stat_allocate", is_equal_approx(Game.attack() / atk0, 1.1) and is_equal_approx(Game.crit_chance() - crit0, 0.01)
		and is_equal_approx(Game.max_hp() - hp0, 54.0) and is_equal_approx(Game.armor_value() - arm0, 4.5)
		and is_equal_approx(Game.stat("max_mana"), 60.0) and is_equal_approx(Game.stat("skill_damage"), 0.125)
		and Game.stat_points == 19 * per - 14 and not over,
		"공격 ×%.3f 치명 +%.3f HP +%.0f 방어 +%.1f 마나 +%.0f" % [Game.attack() / atk0, Game.crit_chance() - crit0, Game.max_hp() - hp0, Game.armor_value() - arm0, Game.stat("max_mana")])
	if not Game.switch_class("staff"):      # 지팡이가 없으면 하나 만든다(무작위 드랍으로 만들면 가끔 안 나와 검사가 깨졌다)
		Game.add_item("weapon", "common", "staff")
		Game.switch_class("staff")
	player.refresh_loadout()
	_check("wis_mana_max", is_equal_approx(player._res_max(), float(player._resource()["max"]) + 60.0), "마나 최대 %.0f" % player._res_max())
	Game.switch_class("greatsword")
	player.refresh_loadout()
	var saved := Game.to_save()
	Game.from_save(saved)
	_check("stat_save_roundtrip", int(Game.stats["str"]) == 4 and int(Game.stats["wis"]) == 5 and Game.stat_points == 19 * per - 14, str(Game.stats))
	var atk_mid := Game.attack()      # 무기를 바꿔 들었을 수 있으니 초기화 직전 값과 비교한다(힘 4 = ×1.1)
	var back := Game.stat_reset()
	_check("stat_reset", back == 14 and Game.stat_spent() == 0 and Game.stat_points == 19 * per and is_equal_approx(Game.attack() * 1.1, atk_mid) and Game.stat("max_hp") == 0.0, "반환 %d" % back)
	# ④ 캐릭터 창(C): 열리고, 1 키로 힘 +1, Esc로 닫힌다. 가방이 열려 있으면 C가 캐릭터 창을 열지 않는다(가방 안의 C는 가방 몫)
	_ui_key(KEY_C)
	await _wait(0.1)
	var cui := _ui as CharacterUI
	_check("character_ui_opens_with_c", cui != null)
	if cui != null:
		_ui_key(KEY_1)
		_ui_key(KEY_Q)
		await _wait(0.05)
		_check("character_ui_keys", int(Game.stats["str"]) == 1 and cui.tab == 1, "힘 %d 탭 %d" % [int(Game.stats["str"]), cui.tab])
		cui.close()
		await _wait(0.1)
	_open_ui("inventory")
	await _wait(0.1)
	_ui_key(KEY_C)
	await _wait(0.1)
	_check("hotkey_c_blocked_in_bag", _ui != null and not (_ui is CharacterUI))
	_ui.close()
	await _wait(0.1)
	var used: Dictionary = {}
	for code in [KEY_TAB, KEY_T, KEY_E, KEY_1, KEY_R, KEY_O, KEY_I, KEY_SHIFT, KEY_C, KEY_SPACE]:
		used[code] = true
	_check("hotkey_table_unique", used.size() == 10 and InputMap.action_get_events("sprint").any(func(ev) -> bool: return ev is InputEventKey and ev.physical_keycode == KEY_SHIFT)
		and InputMap.action_get_events("interact").any(func(ev) -> bool: return ev is InputEventKey and ev.physical_keycode == KEY_E))
	# ⑤ 공용 HUD: 경험치 바·골드(만 미만은 쉼표, 그 위는 K/M/B/T)·스탯 버튼·로그 4줄
	Game.gold = 1234567
	await _wait(0.8)
	_check("hud_gold_commas", phud._gold_l.text == "1.23M" and Game.big(9999) == "9,999" and Game.commas(1000) == "1,000" and Game.commas(999) == "999", phud._gold_l.text)
	_check("hud_exp_label", phud._xp_l.text.begins_with("Lv.%d  EXP " % Game.level) and phud._stat_b.visible == (Game.stat_points > 0), phud._xp_l.text)
	for i in 6:
		Game.feed.emit("검사 %d" % i, Color.WHITE)
	_check("hud_log_max4", phud.lines() == ["검사 2", "검사 3", "검사 4", "검사 5"], str(phud.lines()))
	# ⑥ 펫: 충돌 없음, 순간 따라오기, 먹이로 레벨업(크기·효율), 알 부화, 송아지 보너스
	Game.set_pet("dog")
	await _wait(0.1)
	_check("pet_no_collision", pet.visible and not ((pet as Object) is CollisionObject2D) and pet.find_children("*", "CollisionObject2D", true, false).is_empty())
	var from := player.global_position
	player.global_position = from + Vector2(600, 0)
	await _wait(0.05)
	var snapped := pet.global_position.distance_to(player.global_position) < 40.0
	player.global_position = from
	await _wait(0.05)
	_check("pet_follow_snap", snapped and pet.global_position.distance_to(player.global_position) < 40.0, "거리 %.0f" % pet.global_position.distance_to(player.global_position))
	var s1: float = pet._sprite.scale.x
	Game.gold = 100000
	Game.materials["broken_crystal"] = 100
	var fed := Game.feed_pet("dog", "gold") and Game.feed_pet("dog", "crystal")
	await _wait(0.05)
	_check("pet_level_growth", fed and Game.pet_level("dog") == 3 and is_equal_approx(Game.pet_mult("dog"), 1.3) and pet._sprite.scale.x > s1 * 1.1, "Lv.%d 배율 %.2f 크기 %.2f→%.2f" % [Game.pet_level("dog"), Game.pet_mult("dog"), s1, pet._sprite.scale.x])
	Game.feed_pet("dog", "gold")
	Game.feed_pet("dog", "gold")
	_check("pet_level_cap", Game.pet_level("dog") == 5 and Game.pet_feed_cost("dog", "gold") == -1 and not Game.feed_pet("dog", "gold"))
	Game.materials["egg_red"] = 1
	_check("pet_egg_hatch", Game.hatch_egg("egg_red") and Game.pets_owned.has("drake_red") and not Game.materials.has("egg_red") and not Game.hatch_egg("egg_red"))
	Game.unlock_pet("calf")
	Game.set_pet("calf")
	_check("pet_calf_bonus", is_equal_approx(Game.pet_bonus("magnet"), 0.7) and is_equal_approx(Game.pet_bonus("drop_rate"), 0.15) and not Game.set_pet("drake_blue"))
	var ps := Game.to_save()
	Game.from_save(ps)
	_check("pet_save_roundtrip", Game.pet == "calf" and Game.pet_level("dog") == 5 and Game.pets_owned.has("drake_red"), str(Game.pets_owned))


## 이펙트·역경직·타격 시 발동 마법·스킬 처치 연쇄 폭발·전직 수치·+5 강화 보스 밸런스 자가 검사
func _vfx_proc_selftest() -> void:
	var cfg: Dictionary = Game.combat
	# ① 전직 각성기·패시브 수치가 설계표와 같은가(비대칭: 기사 넓게, 호크아이 한 줄 가장 세게, 아크메이지 운석+번개)
	var ac: Dictionary = cfg["player_progression"]["advancement"]["classes"]
	var k1: Dictionary = ac["greatsword"]["skill"]
	var k2: Dictionary = ac["bow"]["skill"]
	var k3: Dictionary = ac["staff"]["skill"]
	_check("advance_spec_values", int(k1["radius"]) == 185 and is_equal_approx(float(k1["damage"]), 1.75) and is_equal_approx(float(k1["cooldown"]), 2.2)
		and is_equal_approx(float(k1["windup"]), 0.09) and is_equal_approx(float(k1["ring_gap"]), 0.035) and is_equal_approx(float(k1["hitstop"]), 0.025)
		and is_equal_approx(float(k1["field_damage"]), 0.18) and is_equal_approx(float(k1["stagger"]), 0.35)
		and k1["rings"].map(func(v) -> int: return int(v)) == [70, 125, 185] and int(k1["leap"]) == 130 and int(k1["pull_radius"]) == 200 and int(k1["field_radius"]) == 150
		and int(k2["width"]) == 40 and int(k2["range"]) == 540 and is_equal_approx(float(k2["damage"]), 2.4) and int(k2["backstep"]) == 65 and int(k2["pillars"]) == 5 and is_equal_approx(float(k2["pillar_damage"]), 1.0)
		and int(k3["radius"]) == 115 and is_equal_approx(float(k3["damage"]), 2.5) and int(k3["chain_range"]) == 135 and int(k3["chain_bounces"]) == 4 and is_equal_approx(float(k3["chain_damage"]), 0.85)
		and int(k3["vortex_radius"]) == 135 and int(k3["crater_radius"]) == 110
		and is_equal_approx(float(ac["greatsword"]["passive"]["max_hp_pct"]), 0.12) and is_equal_approx(float(ac["greatsword"]["passive"]["damage_reduction"]), 0.1)
		and is_equal_approx(float(ac["bow"]["passive"]["crit_mult"]), 0.3) and is_equal_approx(float(ac["bow"]["passive"]["pierce_damage"]), 0.15)
		and is_equal_approx(float(ac["staff"]["passive"]["area"]), 0.15) and is_equal_approx(float(ac["staff"]["passive"]["mana_regen"]), 0.2)
		and float(k2["damage"]) + float(k2["pillar_damage"]) > float(k3["damage"]) and float(k3["damage"]) > float(k1["damage"]) and float(k1["radius"]) > float(k3["radius"]))
	# ② 2D 글로우: HDR 1.05·세기 0.25, 게임 화면(층 0)만 번진다
	var env: Environment = Game.world_env.environment if Game.world_env != null else null
	_check("glow_env", env != null and env.glow_enabled and is_equal_approx(env.glow_hdr_threshold, 1.05) and is_equal_approx(env.glow_intensity, 0.25)
		and env.background_canvas_max_layer == 0 and hud.layer >= 1 and bool(ProjectSettings.get_setting("rendering/viewport/hdr_2d", false)))
	# ③ 역경직: 기본 1·2타 0, 막타·치명타·기술은 0.035초
	var hs: Dictionary = cfg["player_base"]["camera"]["hitstop"]
	var d := _test_dummy(player.global_position + Vector2(36, 0))
	await _wait(0.1)
	player._impact_stop = 0.0
	player._deal(d, 1.0, "basic", {"finisher": true})
	var fin_stop: float = player._impact_stop
	_check("hitstop_big_only", is_zero_approx(float(hs["basic"])) and is_equal_approx(float(hs["finisher"]), 0.035) and is_equal_approx(float(hs["crit"]), 0.035)
		and is_equal_approx(float(hs["skill"]), 0.035) and is_equal_approx(float(hs["awakened"]), 0.035) and fin_stop >= 0.034, "막타 역경직 %.3f" % fin_stop)
	# ④ 다층 가산 이펙트·콜아웃이 오류 없이 만들어지고, 가산 혼합이다
	var before: int = player.fx_root().get_child_count()
	CombatFx.impact(player.fx_root(), d.center(), Color(1, 0.5, 0.2), 14.0, 3, 8, 60.0)
	CombatFx.crescents(player.fx_root(), d.center(), 0.0, Color(0.6, 0.9, 1.0), true)
	var co := CombatFx.callout(player.fx_root(), d.center(), "연쇄 폭발!", Game.GOLD)
	var made: int = player.fx_root().get_child_count() - before
	var add_ok := true
	for n in player.fx_root().get_children().slice(before):
		if n is CombatFx and not (n.material is CanvasItemMaterial and n.material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD):
			add_ok = false
	_check("vfx_layers_additive", made >= 12 and add_ok and co.get_theme_constant("outline_size") == 6, "노드 %d개" % made)
	# ⑤ 타격 시 발동 마법: 전설·고유·+7 이상에서만, 반경 75px 0.85배, 내부 쿨타임
	var pc: Dictionary = cfg["gear"]["on_hit_proc"]
	var keep := [Game.weapon_grade, Game.weapon_enhance, int(Game.equipped["weapon"])]
	Game.equipped["weapon"] = -1
	Game.weapon_grade = "rare"
	Game.weapon_enhance = 6
	var no1: bool = player.proc_ready()
	Game.weapon_enhance = 7
	var yes1: bool = player.proc_ready()
	Game.weapon_enhance = 0
	Game.weapon_grade = "legendary"
	var yes2: bool = player.proc_ready()
	player._proc_cd = 0.0
	var n0: int = player.procs
	var kind: String = player.try_proc(d, "bolt")
	var again: String = player.try_proc(d)      # 쿨타임 0.45초 안에는 다시 안 터진다
	var dealt: float = player.proc_blast(d.center(), Color.WHITE, "벼락")
	var expect := Game.attack() * float(pc["damage"])
	_check("on_hit_proc", not no1 and yes1 and yes2 and kind == "bolt" and again == "" and player.procs == n0 + 1
		and absf(dealt / expect - 1.0) < 0.06 and is_equal_approx(float(pc["chance"]), 0.18) and int(pc["radius"]) == 75,
		"피해 %.0f / 기대 %.0f" % [dealt, expect])
	Game.weapon_grade = keep[0]
	Game.weapon_enhance = keep[1]
	Game.equipped["weapon"] = keep[2]
	Game.apply_equipped()
	# ⑥ 우클릭 기술로 처치하면 95px 연쇄 충격파, 충격파로 쓰러진 적도 다시 터진다
	d.queue_free()
	var weak: Array = []
	for i in 3:
		var w := _test_dummy(player.global_position + Vector2(60 + i * 70, 0))      # 70px 간격으로 한 줄(도미노)
		w.is_dummy = false
		w.max_hp = 1.0
		w.hp = 1.0
		weak.append(w)
	await _wait(0.05)
	var c0: int = player.chains
	player._deal(weak[0], 3.0, "skill", {})
	await _wait(0.5)
	_check("skill_kill_chain", player.chains - c0 >= 3 and weak.all(func(w) -> bool: return not is_instance_valid(w) or w.hp <= 0.0)
		and int(cfg["player_base"]["skill_kill_chain"]["radius"]) == 95, "폭발 %d번" % (player.chains - c0))
	# ⑦ +5 안전 강화 기준 막 보스 처치 시간(고르게 찍은 스탯·벼락 기대치 포함, 세 무기 평균 DPS)이 목표의 ±40% 안
	var rows: Array = []
	var ok := true
	for sid in ["a1_s20", "a2_s20", "a3_s20"]:
		var stg: Dictionary = Game.stages["stages"].filter(func(x) -> bool: return x["id"] == sid)[0]
		var g := int(stg["order"])
		var grade: String = "common"
		for pair in cfg["player_progression"]["expected_build"]["grade_by_order"]:
			if g <= int(pair[0]):
				grade = pair[1]
				break
		Game.level = g
		Game.stats = {"str": 0, "agi": 0, "vit": 0, "wis": 0}
		Game.stat_points = (g - 1) * 3
		for id in Game.stats:
			Game.stat_add(id, Game.stat_points / 4 if id != "wis" else Game.stat_points)
		Game.weapon_grade = grade
		Game.weapon_enhance = mini(5, (g - 1) / 4)
		Game.equipped["weapon"] = -1
		var dps := 0.0
		for wc in Game.WEAPON_KEYS:
			Game.weapon_class = wc
			dps += Game.effective_dps() / 3.0
		var crit_adj: float = (1.0 + (0.05 + Game.stat("crit_chance")) * 0.5) / 1.05
		dps *= (1.0 + Game.stat("attack_speed")) * crit_adj * (1.0 + (float(pc["expected_dps_bonus"]) if pc["grades"].has(grade) else 0.0))
		var secs := float(stg["boss"]["hp"]) / dps
		var target := float(cfg["player_progression"]["boss_targets"]["seconds_to_kill"].get(String(stg["boss"]["kind"]), 36))
		ok = ok and absf(secs / target - 1.0) < 0.4
		rows.append("%s %.0f초/목표 %.0f" % [sid, secs, target])
	_check("balance_plus5_boss_time", ok, ", ".join(rows))
	Game.weapon_class = "greatsword"
	Game.equipped["weapon"] = keep[2]
	Game.apply_equipped()


## 캐릭터 원본 비율·카메라 줌·보스 확대·Mobile 렌더러 · 알 가방 사용 · 관리자 패널 자가 검사
func _rescale_admin_selftest() -> void:
	var vs: float = player.visual_scale()
	# ① 플레이어는 원본 비율 1.0(몸·그림·모자·피격 판정 모두). 카메라 기본 줌 0.90, 경계는 0.80~1.00 모두 수용
	var cam: Camera2D = player.get_node("Camera")
	_check("hero_scale_original", player.scale == Vector2.ONE and is_equal_approx(vs, 1.0) and is_equal_approx(player.look.scale.x, 1.0)
		and player.spr.get_parent() == player.look and (player._hat == null or player._hat.get_parent() == player.look)
		and is_equal_approx(player.hurt_radius(), 7.0) and is_equal_approx(player.center().y - player.global_position.y, -13.0),
		"몸 %s 그림 %.2f 피격 %.1fpx" % [str(player.scale), player.look.scale.x, player.hurt_radius()])
	var gh_before: int = player.fx_root().get_child_count()
	player._ghost()
	var gh: Node = player.fx_root().get_child(gh_before)
	_check("afterimage_scale", gh is CombatFx and is_equal_approx(float(gh.p.get("scale", 1.0)), 1.0))
	_check("camera_zoom_default", is_equal_approx(cam.zoom.x, 0.9) and is_equal_approx(cam.zoom.y, 0.9) and cam.limit_right - cam.limit_left >= int(640.0 / 0.8)
		and cam.limit_bottom - cam.limit_top >= int(360.0 / 0.8), "줌 %.2f 경계 %d×%d (0.80이면 %d×%d 필요)" % [cam.zoom.x, cam.limit_right - cam.limit_left, cam.limit_bottom - cam.limit_top, int(640 / 0.8), int(360 / 0.8)])
	_check("renderer_mobile", String(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "mobile" and bool(ProjectSettings.get_setting("rendering/viewport/hdr_2d")))
	# 스킬 반경은 줄지 않는다: 하보크 쇼크(제자리 도약)가 175px 떨어진 적까지 맞힌다(외곽 185px)
	Game.level = maxi(Game.level, 15)
	Game.advanced = true
	Game.switch_class("greatsword")
	player.refresh_loadout()
	player.can_move = false
	var far := _test_dummy(player.global_position + Vector2(175, 0))
	await _wait(0.1)
	var hits0: int = far._log.size()
	player._skill_lock = 0.0
	player.test_aim = player.global_position
	player._cast(Game.skill_def())
	await _wait(0.6)
	player.test_aim = Vector2.INF
	_check("skill_radius_kept", far._log.size() > hits0 and int(Game.combat["player_progression"]["advancement"]["classes"]["bow"]["skill"]["range"]) == 540
		and int(Game.combat["player_progression"]["advancement"]["classes"]["staff"]["skill"]["radius"]) == 115, "175px 적중 %d회" % (far._log.size() - hits0))
	get_tree().call_group("skill_fields", "queue_free")
	far.queue_free()
	player.can_move = true
	# 보스 1.3배: 같은 보스를 1배·1.3배로 만들어 판정 반경을 비교
	var bdef: Dictionary = Game.stage("a1_s20")["boss"].duplicate(true)
	var radii: Array = []
	for mult in [1.0, 1.25]:
		bdef["size_mult"] = mult
		var b := Boss.new()
		b.configure_boss(bdef, 100.0, 1.0, {"id": "", "name": bdef["name"], "ai": "melee_chase", "speed": 60, "hp": 1, "damage": 1})
		b.position = player.global_position + Vector2(0, -400)
		$Enemies.add_child(b)
		b.process_mode = Node.PROCESS_MODE_DISABLED
		radii.append([b.hit_radius, b.sprite.scale.x])
		b.queue_free()
	_check("boss_scale_1_25", is_equal_approx(radii[1][0] / radii[0][0], 1.25) and is_equal_approx(radii[1][1] / radii[0][1], 1.25)
		and is_equal_approx(float(Game.combat["gear"]["drops"]["boss_size"]["dragon"]), 1.25) and is_equal_approx(float(Game.combat["gear"]["drops"]["boss_size"]["final"]), 1.25),
		"판정 %.1f→%.1f 그림 %.2f→%.2f" % [radii[0][0], radii[1][0], radii[0][1], radii[1][1]])
	# ② 알은 가방에서 쓴다: 없으면 부화, 있으면 결정 5개
	Game.pets_owned.erase("drake_blue")
	Game.materials["egg_blue"] = 2
	var inv: Node = _open_ui("inventory")
	await _wait(0.1)
	var r1: String = inv.use_egg("egg_blue")
	var cr := int(Game.materials.get("broken_crystal", 0))
	var r2: String = inv.use_egg("egg_blue")
	inv.close()
	await _wait(0.1)
	_check("egg_use_from_bag", r1 == "hatched" and Game.pets_owned.has("drake_blue") and r2 == "crystal" and int(Game.materials.get("broken_crystal", 0)) == cr + 5
		and not Game.materials.has("egg_blue"), "%s, %s" % [r1, r2])
	# ③ 관리자 패널: F1로 열림, 입력 차단, 생성·강화·치트·워프 준비, F1로 닫힘
	_ui_key(KEY_F1)
	await _wait(0.1)
	var ad: AdminPanel = Game.admin
	_check("admin_opens_f1", ad != null and is_instance_valid(ad) and ad.layer >= 30)
	if ad == null:
		return
	# 세이브 보호: 패널을 처음 열면 기본 ON → 저장 파일에 쓰지 않는다(읽기는 그대로). 끄면 다시 쓴다
	Game.dev["save"] = "geartest_guard"      # 저장이 켜진 상태를 흉내(실제로 save()는 부르지 않는다)
	var guard_on := Game.admin_save_guard and not Save.write_allowed() and Save.enabled()
	ad.toggle_save_guard()
	var guard_off := not Game.admin_save_guard and Save.write_allowed()
	ad.toggle_save_guard()
	Game.dev.erase("save")
	_check("admin_save_guard", guard_on and guard_off and Game.admin_save_guard, "기본 ON·끄면 저장 허용")
	# 런타임 줌 0.80 / 1.00 / 0.90: 카메라에 바로 적용, 저장 안 됨
	var zs: Array = []
	for z in [0.8, 1.0, 0.9]:
		ad.set_zoom(z)
		zs.append(cam.zoom.x)
	_check("admin_zoom_switch", is_equal_approx(zs[0], 0.8) and is_equal_approx(zs[1], 1.0) and is_equal_approx(zs[2], 0.9) and not JSON.stringify(Game.to_save()).contains("zoom"), str(zs))
	var cls_before := Game.weapon_class
	_ui_key(KEY_2)
	await _wait(0.05)
	_check("admin_blocks_input", Game.weapon_class == cls_before and not player.can_move, Game.weapon_class)
	var n_inv := Game.inventory.size()
	var made := ad.generate("w_bow", "legendary", 9, 2)
	var last_bow: Dictionary = Game.inventory[-1]
	var u := ad.generate("w_greatsword", "unique", 12, 1)
	var uniq: Dictionary = Game.inventory[-1]
	var eg := int(Game.materials.get("egg_red", 0))
	ad.generate("egg_red", "", 0, 3)
	var dyes := ad.give_all_dyes()
	var pots := ad.generate("potion:swift", "", 0, 5)      # 마을에서는 0(마시는 것이라 던전에서만)
	var leg := ad.legendary_set()
	_check("admin_generate", made == 2 and last_bow["cls"] == "bow" and last_bow["grade"] == "legendary" and int(last_bow["enhance"]) == 9
		and u == 1 and String(uniq["unique"]) != "" and int(uniq["enhance"]) == 12 and int(Game.materials["egg_red"]) == eg + 3
		and dyes == Game.combat["gear"]["dyes"].size() and pots == 0 and leg == 3 and Game.inventory.size() == n_inv + 3 + 3,
		"가방 %d → %d" % [n_inv, Game.inventory.size()])
	var fe := ad.force_enhance(15)
	_check("admin_force_enhance", fe >= 2 and Game.weapon_enhance == 15 and Game.armor_enhance == 15, "%d점 +%d/+%d" % [fe, Game.weapon_enhance, Game.armor_enhance])
	var atk0 := Game.attack()
	ad.set_mult("atk", 5.0)
	var atk5 := Game.attack()
	ad.toggle("god")
	var hp0: float = player.hp
	var hurt: bool = player.take_damage(99999.0, {"true_damage": true})
	ad.set_mult("atk", 1.0)
	ad.toggle("god")
	var sv := Game.to_save()
	_check("admin_cheats_runtime", is_equal_approx(atk5, atk0 * 5.0) and is_equal_approx(Game.attack(), atk0) and not hurt and is_equal_approx(player.hp, hp0)
		and not Game.cheat["god"] and not sv.has("cheat") and not JSON.stringify(sv).contains("drop100"), "공격 %.0f → %.0f → %.0f" % [atk0, atk5, Game.attack()])
	Game.level = 20      # 앞 검사가 최대 레벨(60)로 올려 둘 수 있다
	Game.xp = 0
	var lv0 := Game.level
	ad.level_up(1)
	ad.unlock_all_pets()
	ad.set_pet_level(5)
	_check("admin_level_pets", Game.level == lv0 + 1 and Game.pets_owned.size() == 5 and Game.pet_level() == 5)
	Game.warp(3, "lair_blue", false)
	var wr: Dictionary = Game.run.duplicate()
	Game.warp(2, "boss", false)
	var wb: Dictionary = Game.run.duplicate()
	Game.run = {}
	_check("admin_warp_setup", int(wr["floor"]) == 2 and String(wr["warp_dragon"]) == "blue" and String(wr["stage"]["id"]).begins_with("a3")
		and int(wb["floor"]) == 3 and String(wb["stage"]["id"]) == "a2_s20")
	_ui_key(KEY_F1)
	await _wait(0.1)
	_check("admin_closes_f1", Game.admin == null and player.can_move)


func _ui_key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)


## 전직·각성기·화면 흔들림·물량 자가 검사(--geartest의 뒷부분)
func _advance_selftest() -> void:
	var adv: Dictionary = Game.advancement()
	var boss_id := String(adv["require_stage"])
	# ① 전직 조건: 레벨과 보스 처치가 둘 다 있어야 한다
	Game.advanced = false
	Game.cleared = {}
	Game.level = 15
	var no_boss := Game.can_advance()
	Game.cleared[boss_id] = 1
	Game.level = 14
	var no_level := Game.can_advance()
	Game.level = 15
	_check("advance_condition", not no_boss and not no_level and Game.can_advance(), "Lv.%d + %s" % [int(adv["require_level"]), boss_id])
	# ② 전직 기능이 없던 때의 저장(조건은 이미 충족)을 불러오면 마을에서 바로 전직할 수 있다
	var old: Dictionary = JSON.parse_string(JSON.stringify(Game.to_save()))
	old.erase("advanced")
	old["level"] = 22
	old["cleared"] = {boss_id: 3, "a2_s01": 1}
	Game.from_save(old)
	_check("advance_old_save_ready", Game.can_advance() and not Game.advanced, "Lv.%d" % Game.level)
	# ③ 제단: 광장에 있고, 걸어갈 수 있는 자리이고, 다가가면 E 대상이 되고, 알림이 뜬다
	var spot: Dictionary = {}
	for s in cfg["spots"]:
		if s["kind"] == "altar":
			spot = s
	var apos: Vector2 = w(spot["pos"]) if not spot.is_empty() else Vector2.ZERO
	var walk_ok: bool = not spot.is_empty() and not _blocked(int(apos.y / _cc), int((apos.x - float(cfg["grid"]["offset_x"])) / _cc))
	player.position = apos
	player.can_move = false
	await _wait(0.15)
	_check("advance_altar_placed", _altar != null and walk_ok and near != null and near["kind"] == "altar" and _adv_l.visible and _altar_beam.visible, "제단 (%.0f, %.0f)" % [apos.x, apos.y])
	# ④ 의식: 세 직업이 한꺼번에 전직하고 모자 3종·각성기·패시브가 열린다
	Game.set_weapon("greatsword")
	var hp_before := Game.max_hp()
	var crit_before := 0.0
	_advance_ceremony()
	await _wait(0.2)
	var names: Array = []
	var skills: Array = []
	for cls in Game.WEAPON_KEYS:
		Game.set_weapon(cls)
		if cls == "bow":
			Game.advanced = false
			crit_before = Game.crit_mult()
			Game.advanced = true
		names.append(Game.class_title())
		skills.append(String(Game.skill_def()["name"]))
	var crit_after := Game.crit_mult()      # 지금 든 것은 지팡이라 0이어야 하므로 활로 다시 잰다
	Game.set_weapon("bow")
	crit_after = Game.crit_mult()
	Game.set_weapon("greatsword")
	var hats_ok: bool = Game.hats_owned.has("hat_knight") and Game.hats_owned.has("hat_hawkeye") and Game.hats_owned.has("hat_archmage")
	_check("advance_ceremony", Game.advanced and not Game.can_advance() and names == ["기사", "호크아이", "아크메이지"] and skills == ["하보크 쇼크", "피어싱 스톰", "아케인 메테오"] and hats_ok,
		"%s / %s" % [" · ".join(names), " · ".join(skills)])
	_check("advance_passives", absf(Game.max_hp() / hp_before - 1.12) < 0.001 and absf(crit_after - crit_before - 0.3) < 0.001 and is_equal_approx(Game.adv("damage_reduction"), 0.1),
		"기사 체력 x%.2f · 호크아이 치명타 배율 +%.2f" % [Game.max_hp() / hp_before, crit_after - crit_before])
	Game.hat = "hat_knight"
	Game.hat_show = true
	player.refresh_wardrobe()
	_check("advance_hat_wearable", player._hat.visible and player._hat.texture is ImageTexture, "기사 지휘관 투구")
	# ⑤ 저장 → 불러오기 뒤에도 전직이 남는다
	var round_trip: Dictionary = JSON.parse_string(JSON.stringify(Game.to_save()))
	Game.from_save(round_trip)
	_check("advance_saved", Game.advanced and Game.hats_owned.has("hat_archmage") and Game.hat == "hat_knight" and String(Game.skill_def()["type"]) in ["havoc_shock", "piercing_storm", "arcane_meteor"],
		"불러온 뒤 우클릭 %s" % Game.skill_def()["name"])
	Game.set_weapon("greatsword")
	Game.rune_form = String(Game.weapon()["form_runes"][0]["id"])
	var rune_first := String(Game.skill_def()["type"]) != "havoc_shock"
	Game.rune_form = ""
	_check("advance_form_rune_first", rune_first and String(Game.skill_def()["type"]) == "havoc_shock", "형태 룬을 끼우면 룬 스킬")

	# ⑥ 화면 흔들림: 전투 흔들림은 2.5px 이하·0.12초 안에 소멸, 기본 공격 1·2타는 흔들지 않는다
	var crit_cfg: Dictionary = Game.combat["player_progression"]["crit"]
	var crit_keep = crit_cfg["base_chance"]
	crit_cfg["base_chance"] = -9.0      # 검사 동안 치명타 없음(피해 비교가 흔들리지 않게)
	Game.rune_modifier = ""
	Game.rune_catalyst = ""
	Game.weapon_element = ""
	Game.shake = 0.0
	Game.add_shake(9.0)
	var capped := Game.shake
	await _wait(0.2)
	_check("shake_capped_and_brief", capped <= 2.5 and capped >= 1.5 and Game.shake == 0.0, "9px 요청 → %.1fpx, 0.2초 뒤 %.1f" % [capped, Game.shake])
	var probe := _test_dummy(apos + Vector2(60, 0))
	await _wait(0.05)
	player._impact = 0.0
	player._deal(probe, 1.0, "basic", {"finisher": false})
	var s_basic: float = player._impact
	var hit_basic: bool = player._impact_hit
	player._impact = 0.0
	player._deal(probe, 1.0, "basic", {"finisher": true})
	var s_fin: float = player._impact
	player._impact = 0.0
	player._deal(probe, 1.0, "basic", {"crit": true})
	var s_crit: float = player._impact
	player._impact = 0.0
	player._deal(probe, 1.0, "skill", {})
	var s_skill: float = player._impact
	player._impact = 0.0
	player._impact_hit = false
	_check("shake_only_on_big_hits", s_basic == 0.0 and hit_basic and s_fin >= 1.5 and s_fin <= 2.5 and s_crit >= 1.5 and s_crit <= 2.5 and s_skill >= 1.5 and s_skill <= 2.5,
		"1·2타 %.1f / 막타 %.1f / 치명타 %.1f / 우클릭 %.1f" % [s_basic, s_fin, s_crit, s_skill])
	# 전진 스텝: 카메라가 캐릭터를 곧바로 따라붙지 않고 뒤에 남았다가 따라잡는다
	player.cam_lag = Vector2.ZERO
	var x0 := player.global_position.x
	player._step_in(Vector2.RIGHT, 30.0, 0.1)
	var worst := 0.0
	for i in 20:
		await get_tree().physics_frame
		worst = minf(worst, player.cam_lag.x)
	var moved := player.global_position.x - x0
	await _wait(0.8)
	_check("lunge_camera_eased", moved > 15.0 and worst < -moved * 0.3 and player.cam_lag.length() < 0.5, "전진 %.0fpx 중 카메라가 %.0fpx 늦게 따라옴 → 0.8초 뒤 %.2f" % [moved, -worst, player.cam_lag.length()])
	probe.queue_free()

	# ⑦ 각성기 비대칭: 보스 하나(단일)에게는 호크아이 > 아크메이지 > 기사, 둘러싼 잡몹 8마리에게는 기사가 전부 맞히고 호크아이가 가장 적게 맞힌다
	Game.dev["autoplay"] = "1"      # 조준·운석 낙하 지점을 가장 가까운 적으로 잡게 한다
	Game.dev["noattack"] = "1"      # 기본 공격은 섞이지 않게
	player.can_move = false
	player.position = apos
	var single: Dictionary = {}
	var multi_n: Dictionary = {}
	var multi_d: Dictionary = {}
	for cls in Game.WEAPON_KEYS:
		Game.set_weapon(cls)
		player.refresh_loadout()
		for ring in [false, true]:
			var ds: Array = []
			if ring:
				for i in 8:
					ds.append(_test_dummy(apos + Vector2.from_angle(TAU * i / 8.0 + 0.2) * 150.0 + Vector2(0, 22)))
			else:
				ds.append(_test_dummy(apos + Vector2(130, 22)))
			var tally := {"dmg": 0.0, "hit": {}}
			for dm in ds:
				dm.hit_taken.connect(func(amount: float, _crit: bool) -> void:
					tally["dmg"] = float(tally["dmg"]) + amount
					tally["hit"][dm.get_instance_id()] = true)
			await _wait(0.1)
			# 조준: 무리 검사에서 기사는 무리 한가운데로(제자리 도약), 나머지는 첫 허수아비를 노린다
			player.test_aim = apos if (ring and cls == "greatsword") else ds[0].global_position
			await player._cast(Game.skill_def())
			await _wait(0.25)
			player.test_aim = Vector2.INF
			player.global_position = apos
			get_tree().call_group("skill_fields", "queue_free")
			if ring:
				multi_n[cls] = tally["hit"].size()
				multi_d[cls] = float(tally["dmg"]) / Game.attack()
			else:
				single[cls] = float(tally["dmg"]) / Game.attack()
			for dm in ds:
				dm.queue_free()
			await _wait(0.1)
	Game.dev.erase("autoplay")
	Game.dev.erase("noattack")
	_check("awakening_single_target_order", single["bow"] > single["staff"] and single["staff"] > single["greatsword"] and single["greatsword"] > 1.5,
		"보스 1마리(공격력 배수): 호크아이 %.2f > 아크메이지 %.2f > 기사 %.2f" % [single["bow"], single["staff"], single["greatsword"]])
	_check("awakening_horde_order", int(multi_n["greatsword"]) == 8 and int(multi_n["staff"]) > int(multi_n["bow"]) and int(multi_n["staff"]) >= 4 and int(multi_n["bow"]) <= 2
		and multi_d["greatsword"] > multi_d["bow"] * 3.0 and multi_d["staff"] > multi_d["bow"] * 2.0,
		"잡몹 8마리: 기사 %d명(%.1f) · 아크메이지 %d명(%.1f) · 호크아이 %d명(%.1f)" % [multi_n["greatsword"], multi_d["greatsword"], multi_n["staff"], multi_d["staff"], multi_n["bow"], multi_d["bow"]])
	crit_cfg["base_chance"] = crit_keep
	Game.set_weapon("greatsword")
	player.refresh_loadout()

	# ⑧ 물량: 방당 합계 1막 4~6, 2막 7~10, 3막 10~15. 늘어난 몫은 체력 35~45%의 빠른 무리이고, 보통 몬스터 수는 막마다 같다
	var want := {1: [4, 6], 2: [7, 10], 3: [10, 15]}
	var horde_ok := true
	var regular_same := true
	for st in Game.stages["stages"]:
		var reg: Array = st["enemies_per_room"]
		var sw: Array = st.get("swarm_per_room", [0, 0])
		var act_i := int(st["act"])
		if int(reg[0]) + int(sw[0]) != int(want[act_i][0]) or int(reg[1]) + int(sw[1]) != int(want[act_i][1]):
			horde_ok = false
		if int(reg[0]) != 4 or int(reg[1]) != 6:
			regular_same = false
	var swd: Dictionary = Game.expedition()["horde"]["swarm"]
	_check("horde_counts_by_act", horde_ok, "1막 4~6 · 2막 7~10 · 3막 10~15")
	_check("horde_extra_is_light_swarm", regular_same and float(swd["hp_mult"]) >= 0.35 and float(swd["hp_mult"]) <= 0.45 and float(swd["speed_mult"]) > 1.0 and float(swd["damage_mult"]) < 1.0,
		"무리 체력 x%.2f · 속도 x%.2f · 피해 x%.2f" % [float(swd["hp_mult"]), float(swd["speed_mult"]), float(swd["damage_mult"])])
	player.can_move = true


## 우클릭 3단계 입체 스킬 · 펫 애니메이션/AI/진화 · 관리자 맵·필드 해금 자가 검사
func _skill_pet_map_selftest() -> void:
	var ac: Dictionary = Game.combat["player_progression"]["advancement"]["classes"]
	var pc: Dictionary = Game.combat["gear"]["on_hit_proc"]
	var pc_keep := [float(pc["chance"]), float(pc["icd"])]
	Game.level = maxi(Game.level, 15)
	Game.advanced = true
	player.can_move = false
	var home := player.global_position
	var cam: Camera2D = player.get_node("Camera")
	# ---- ① 기사 하보크 쇼크: 도약(공중) → 3단 링(안·중간·외곽 각 한 번) → 용암 균열 5틱, 장판 지속 피해는 벼락·유성 없음
	Game.switch_class("greatsword")
	player.refresh_loadout()
	Game.weapon_element = ""
	Game.weapon_enhance = 15      # 벼락·유성 조건(+7 이상)
	pc["chance"] = 0.0            # 링 적중 수만 세려고 먼저 벼락·유성을 끈다
	var ds: Array = [_test_dummy(home + Vector2(55, 0)), _test_dummy(home + Vector2(115, 0)), _test_dummy(home + Vector2(178, 0))]
	await _wait(0.1)
	player.test_aim = home      # 제자리 도약(높이만)
	player._skill_lock = 0.0
	var fields0 := get_tree().get_nodes_in_group("skill_fields").size()
	player._cast(Game.skill_def())
	await _wait(0.04)
	var air: float = player.z_lift
	var air_shadow: float = player.shadow.scale.x
	var lv: SkillField = null
	for i in 40:      # 3단 링이 끝나고 균열이 생길 때까지
		await _wait(0.02)
		var lava: Array = get_tree().get_nodes_in_group("skill_fields").filter(func(f) -> bool: return f.kind == "lava")
		if not lava.is_empty():
			lv = lava[0]
			break
	var ring_hits: Array = ds.map(func(d) -> int: return d._log.size())
	var lv_r: float = lv.radius if lv != null else -1.0
	await _wait(2.9)
	_check("havoc_3stage", air < -10.0 and air_shadow < 1.0 and ring_hits == [1, 1, 1] and is_equal_approx(lv_r, 150.0 * player._area())
		and is_zero_approx(player.z_lift), "높이 %.0f 그림자 %.2f 링 적중 %s(안 55·중간 115·외곽 178px) 균열 %.0f" % [air, air_shadow, str(ring_hits), lv_r])
	_check("lava_field_ticks", ds[0]._log.size() == 1 + 5 and ds[1]._log.size() == 1 + 5
		and get_tree().get_nodes_in_group("skill_fields").size() == fields0, "안 %d 중간 %d (본타 1 + 균열 5틱) · 2.5초 뒤 사라짐" % [ds[0]._log.size(), ds[1]._log.size()])
	# 벼락·유성을 100%로 켜고 한 번 더: 본타는 발동, 균열 지속 피해 동안은 0
	pc["chance"] = 1.0
	pc["icd"] = 0.0
	player._skill_lock = 0.0
	var procs0: int = player.procs
	player._cast(Game.skill_def())
	var p_before_field := -1
	for i in 40:
		await _wait(0.02)
		if get_tree().get_nodes_in_group("skill_fields").size() > fields0:
			p_before_field = player.procs
			break
	await _wait(2.9)
	_check("field_no_proc", p_before_field - procs0 >= 1 and player.procs == p_before_field, "본타 발동 %d · 균열 동안 %d" % [p_before_field - procs0, player.procs - p_before_field])
	pc["chance"] = 0.0      # 나머지 적중 수 검사에 벼락·유성이 섞이지 않게(끝에서 되돌린다)
	for d in ds:
		d.queue_free()
	# ---- 스킬 중 무기 교체: 공중에서 바꾸면 즉시 땅(0), 남은 단계·장판 없음
	player.global_position = home
	player._skill_lock = 0.0
	player._cast(Game.skill_def())
	await _wait(0.04)
	var mid_air: float = player.z_lift
	Game.switch_class("bow")
	player.refresh_loadout()
	var after_swap: float = player.z_lift
	await _wait(0.6)
	_check("swap_resets_z", mid_air < -5.0 and is_zero_approx(after_swap) and is_zero_approx(player.z_lift) and is_zero_approx(player.look.position.y)
		and get_tree().get_nodes_in_group("skill_fields").is_empty() and player._armor_t <= 0.0, "공중 %.0f → 교체 직후 %.0f" % [mid_air, after_swap])
	# ---- ② 호크아이 피어싱 스톰: 백스텝 → 관통 → 0.24초 뒤 화살기둥(직선 위 적마다 한 번)
	Game.weapon_element = ""
	player.global_position = home
	player.test_aim = home + Vector2(300, 0)
	await _wait(0.05)
	var ps: Array = [_test_dummy(home + Vector2(110, 22)), _test_dummy(home + Vector2(330, 22))]
	await _wait(0.1)
	player._skill_lock = 0.0
	var x0: float = player.global_position.x
	player._cast(Game.skill_def())
	await _wait(0.07)
	var hop: float = player.z_lift
	await _wait(0.12)
	var shot_hits: Array = ps.map(func(d) -> int: return d._log.size())
	await _wait(0.5)
	var all_hits: Array = ps.map(func(d) -> int: return d._log.size())
	_check("piercing_3stage", hop < -5.0 and player.global_position.x < x0 - 20.0 and shot_hits == [1, 1] and all_hits == [2, 2] and is_zero_approx(player.z_lift),
		"높이 %.0f 백스텝 %.0fpx 관통 %s → 화살기둥 후 %s" % [hop, x0 - player.global_position.x, str(shot_hits), str(all_hits)])
	for d in ps:
		d.queue_free()
	# ---- ③ 아크메이지 아케인 메테오: 부양 → 0.28초 유성 → 감전 분화구
	Game.switch_class("staff")
	player.refresh_loadout()
	Game.weapon_element = ""
	player.global_position = home
	var mp := home + Vector2(150, 0)
	player.test_aim = mp
	var ms: Array = [_test_dummy(mp + Vector2(0, 13)), _test_dummy(mp + Vector2(70, 13))]
	await _wait(0.1)
	player._skill_lock = 0.0
	player._cast(Game.skill_def())
	await _wait(0.16)
	var hover: float = player.z_lift
	var pre_hits: int = ms[0]._log.size()
	await _wait(0.3)
	var shock: Array = get_tree().get_nodes_in_group("skill_fields").filter(func(f) -> bool: return f.kind == "shock")
	_check("meteor_3stage", hover < -8.0 and pre_hits == 0 and ms[0]._log.size() >= 1 and ms[1]._log.size() >= 1 and shock.size() == 1
		and is_equal_approx(shock[0].radius, 110.0 * player._area()) and is_equal_approx(shock[0].stagger, 0.15),
		"부양 %.0f · 유성 전 %d · 적중 %d/%d · 분화구 %s" % [hover, pre_hits, ms[0]._log.size(), ms[1]._log.size(), str(shock[0].radius) if not shock.is_empty() else "없음"])
	# 층 이동·포탈: 장판은 그 층에만(정리), 시전자가 사라지면 스스로 사라진다
	var ghost := Node2D.new()
	add_child(ghost)
	var orphan := SkillField.make(player.fx_root(), ghost, home, "lava", 60.0, 2.5, 0.05, 0.1)
	ghost.queue_free()
	get_tree().call_group("skill_fields", "queue_free")
	await _wait(0.15)
	_check("field_cleanup", get_tree().get_nodes_in_group("skill_fields").is_empty() and not is_instance_valid(orphan))
	for d in ms:
		d.queue_free()
	# ---- 줌 펀치는 지금 줌(0.80 / 0.90 / 1.00)의 상대값이고 끝나면 정확히 그 줌으로 돌아온다
	var zs: Array = []
	for z in [0.8, 0.9, 1.0]:
		cam.set_base_zoom(z)
		player.zoom_punch(0.05, 0.2)
		await _wait(0.06)
		var peak: float = cam.zoom.x
		await _wait(0.25)
		zs.append([z, peak, cam.zoom.x])
	cam.set_base_zoom(Game.camera_zoom())
	pc["chance"] = pc_keep[0]
	pc["icd"] = pc_keep[1]
	_check("zoom_punch_relative", zs.all(func(r) -> bool: return r[1] > r[0] and is_equal_approx(r[2], r[0])) and is_equal_approx(cam.zoom.x, Game.camera_zoom()), str(zs))
	player.test_aim = Vector2.INF
	Game.switch_class("greatsword")
	player.refresh_loadout()
	player.global_position = home
	# ---- ④ 펫: 프레임 수·프레임이 서로 다름 · 그림자·몸 분리 · 진화 · 강아지 루팅 안전장치 · 요정 치유 · 한 마리만
	var fr_ok := true
	var fr_txt: Array = []
	for id in Game.combat["pets"]["order"]:
		var f: Dictionary = Pet.frames(id)
		var flyer := Pet._is_air_id(id)
		var need := 4 if flyer else 2
		var a0: Image = f["idle" if flyer else "run"][0].get_image()
		var a1: Image = f["idle" if flyer else "run"][2 if flyer else 1].get_image()
		var ok: bool = f["idle"].size() == need and f["run"].size() >= 2 and f["cast"].size() == 1 and a0.get_data() != a1.get_data()
		fr_ok = fr_ok and ok
		fr_txt.append("%s %d/%d/%d" % [id, f["idle"].size(), f["run"].size(), f["cast"].size()])
	_check("pet_frames", fr_ok, " · ".join(fr_txt))
	for id in Game.combat["pets"]["order"]:
		Game.unlock_pet(String(id))
	Game.set_pet("dog")
	Game.pets_owned["dog"] = 1
	await _wait(0.1)
	var sc: Array = []
	for plv in [1, 3, 5]:
		Game.pets_owned["dog"] = plv
		await _wait(0.05)
		sc.append([plv, snappedf(pet._sprite.scale.x, 0.01), pet.stage()])
	_check("pet_evolution", sc == [[1, 1.0, 1], [3, 1.12, 2], [5, 1.22, 3]], str(sc))
	# 달리기: 다리 교차 2프레임이 실제로 번갈아 나오고, 방향 따라 뒤집히고, 몸이 기운다
	pet.frames_seen = {}
	player.global_position = home + Vector2(120, 0)
	var tilt_max := 0.0
	var flips := {}
	for i in 30:
		await _wait(0.02)
		tilt_max = maxf(tilt_max, absf(pet._sprite.rotation))
		flips[pet._sprite.flip_h] = true
	player.global_position = home
	for i in 30:
		await _wait(0.02)
		flips[pet._sprite.flip_h] = true
	var run_seen: int = pet.frames_seen.get("run", {}).size()
	_check("pet_run_anim", run_seen >= 2 and flips.size() == 2 and tilt_max > 0.05 and pet._body.get_parent() == pet and pet._sprite.get_parent() == pet._body,
		"달리기 프레임 %d · 좌우 %d · 기울기 %.2f" % [run_seen, flips.size(), tilt_max])
	# 강아지: 가까운 골드는 달려가 물어 오고, 320px 넘게 벌어지면 즉시 복귀, 2.5초가 넘으면 포기
	var near := FieldDrop.spawn($Enemies, home + Vector2(0, 120), {"kind": "gold", "amount": 1, "burst": 0.0})
	var far := FieldDrop.spawn($Enemies, home + Vector2(0, 700), {"kind": "gold", "amount": 1, "burst": 0.0})
	await _wait(0.8)
	var f0: int = pet.fetches
	pet.fetch(near)
	for i in 60:
		await _wait(0.03)
		if pet.fetches > f0:
			break
	var fetched: bool = pet.fetches > f0
	await _wait(0.4)
	var t0: int = pet.fetch_timeouts
	pet.fetch(far)
	for i in 60:
		await _wait(0.03)
		if pet.fetch_timeouts > t0:
			break
	var gave_up_far: bool = pet.fetch_timeouts > t0 and pet.state in ["return", "follow"] and pet.global_position.distance_to(player.global_position) < 330.0
	await _wait(0.5)
	var drop3 := FieldDrop.spawn($Enemies, home + Vector2(0, 150), {"kind": "gold", "amount": 1, "burst": 0.0})
	await _wait(0.8)
	pet.fetch(drop3)
	pet._st_t = 2.6      # 벽에 막혀 2.5초가 지났다고 친다
	await _wait(0.05)
	var gave_up_time: bool = pet.fetch_timeouts > t0 + 1 and pet.state in ["return", "follow"]
	_check("dog_fetch_safety", fetched and gave_up_far and gave_up_time, "물어옴 %s · 320px 복귀 %s · 2.5초 복귀 %s" % [fetched, gave_up_far, gave_up_time])
	for d in [near, far, drop3]:
		if is_instance_valid(d):
			d.queue_free()
	# 요정: HP 80% 이하 → 머리 위로 날아가 한 바퀴 돈 뒤 치유 빛기둥
	Game.set_pet("fairy")
	Game.pets_owned["fairy"] = 5
	await _wait(0.1)
	player.hp = Game.max_hp() * 0.5
	var hp0: float = player.hp
	pet._skill()
	var states := {}
	for i in 60:
		await _wait(0.03)
		states[pet.state] = true
		if pet.state == "follow" and states.has("heal_spin"):
			break
	_check("fairy_heal_flight", states.has("heal_fly") and states.has("heal_spin") and player.hp > hp0 and pet.trail_points() > 2 and pet.z > 8.0,
		"상태 %s · HP %.0f → %.0f · 꼬리 %d점" % [str(states.keys()), hp0, player.hp, pet.trail_points()])
	player.hp = Game.max_hp()
	var pets_here: Array = get_tree().get_nodes_in_group("pets").filter(func(p) -> bool: return is_ancestor_of(p))
	_check("pet_single", pets_here.size() == 1)
	Game.set_pet("dog")
	# ---- ⑤ 관리자: 전체 해금 / 1막 시작 상태(세이브 보호 ON이면 저장에 안 남음) · 마을 지도 밝히기 예외 · 황금 차원문
	Game.toggle_admin()
	await _wait(0.1)
	var ad: AdminPanel = Game.admin
	var cleared_keep: Dictionary = Game.cleared.duplicate()
	Game.admin_save_guard = true
	var last_stage: Dictionary = Game.stage("a3_s20")
	ad.unlock_all_fields()
	var open_all := Game.stage_lock_reason(last_stage) == "" and Game.all_unlocked() and not Game.unlocked.has("admin_all")
	ad.reset_progress()
	var fresh := Game.stage_lock_reason(Game.stage("a1_s01")) == "" and Game.stage_lock_reason(Game.stage("a1_s06")) != "" and Game.stage_lock_reason(last_stage) != ""
	var kept := Game.cleared == cleared_keep and not JSON.stringify(Game.to_save()).contains("progress_view")
	Game.progress_view = ""
	_check("admin_unlock_fields", open_all and fresh and kept, "전체 %s · 초기 %s · 저장 그대로 %s" % [open_all, fresh, kept])
	var msg := ad.reveal_map()
	_check("admin_reveal_town_guard", msg == "던전 내부에서만 사용 가능합니다")
	var g1 := ad.summon_ranch_gate()
	var g2 := ad.summon_ranch_gate()
	var gates: Array = get_tree().get_nodes_in_group("ranch_gate")
	var gd: float = gates[0].global_position.distance_to(player.global_position) if not gates.is_empty() else -1.0
	var free_spot: bool = not gates.is_empty() and not player.test_move(Transform2D(0.0, gates[0].global_position), Vector2.ZERO)
	_check("admin_ranch_gate", gates.size() == 1 and gd >= 30.0 and gd <= 90.0 and free_spot and g2.contains("이미"), "%s / %s · 거리 %.0f" % [g1, g2, gd])
	for g in gates:
		g.queue_free()
	ad.close()
	await _wait(0.1)
	Game.weapon_enhance = 0
	Game.apply_equipped()
	player.can_move = true


## 그림에서 불투명 픽셀 수 · 특정 색 픽셀 수 · 가장 밝은 채널
func _px_stats(tex: Texture2D, colors: Array = []) -> Dictionary:
	var out := {"opaque": 0, "w": 0, "max": 0.0, "hits": []}
	for c in colors:
		out["hits"].append(0)
	if tex == null:
		return out
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	out["w"] = img.get_width()
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				out["opaque"] += 1
				out["max"] = maxf(out["max"], maxf(c.r, maxf(c.g, c.b)))
				for i in colors.size():
					if c.is_equal_approx(colors[i]) or (absf(c.r - colors[i].r) < 0.006 and absf(c.g - colors[i].g) < 0.006 and absf(c.b - colors[i].b) < 0.006):
						out["hits"][i] += 1
	return out


## 고양이 용사: 모든 의상 × 성별의 정면·뒷면·옆(좌우)·대기·걷기·공격·대시·도약 그림, 모자·귀, 염색 동기화 · 하보크 쇼크 연사 자가 검사
func _outfit_havoc_selftest() -> void:
	var keep := [Game.armor_look, Game.gender, Game.hair_dye, Game.cloth_dye, Game.hat, Game.hat_show]
	player.can_move = false
	var bad: Array = []
	var n_checked := 0
	var brightest := 0.0
	var eye := Color8(40, 30, 52)
	var ink := Color8(54, 34, 42)
	var fur_of := {"male": Color8(236, 150, 74), "female": Color8(222, 220, 232)}
	for lk in CatHero.LOOKS:
		for g in ["male", "female"]:
			Game.armor_look = lk
			Game.gender = g
			Game.hair_dye = ""
			Game.cloth_dye = ""
			Game.hat = ""
			player.refresh_look()
			player.refresh_wardrobe()
			var tag := "%s/%s" % [lk, g]
			for set_name in CatHero.SETS:
				for k in 2:
					var st := _px_stats(player._frames[set_name][k])
					n_checked += 1
					brightest = maxf(brightest, st["max"])
					if int(st["opaque"]) < 250 or int(st["w"]) != 48:
						bad.append("%s %s%d 빈 그림(%d)" % [tag, set_name, k, int(st["opaque"])])
			# 정면엔 눈이 있고 뒷면엔 없다
			for dir in ["down", "up", "side"]:
				var eyes: int = _px_stats(player._frames[dir][0], [eye])["hits"][0]
				if (dir == "up") != (eyes == 0):
					bad.append("%s %s 눈 픽셀 %d" % [tag, dir, eyes])
			# 실제 방향 전환(걷기·대기): 맞는 묶음 + 좌우 반전
			for d in [[Vector2.DOWN, "down", false], [Vector2.UP, "up", false], [Vector2.RIGHT, "side", false], [Vector2.LEFT, "side", true]]:
				player._since_attack = 9.0
				player._update_visual(0.016, d[0])
				var ok_walk: bool = player._frames[d[1]].has(player.spr.texture) and (player.spr.flip_h == d[2])
				player._update_visual(0.016, Vector2.ZERO)
				var ok_idle: bool = player._frames[d[1] + "_idle"].has(player.spr.texture) and (player.spr.flip_h == d[2])
				if not ok_walk or not ok_idle:
					bad.append("%s %s 걷기 %s 대기 %s" % [tag, str(d[0]), ok_walk, ok_idle])
			# 도약(2.5D 높이) 프레임
			player.z_lift = -10.0
			player._update_visual(0.016, Vector2.ZERO)
			if not String(player._frame_set).begins_with("jump_"):
				bad.append("%s 도약 프레임 없음(%s)" % [tag, player._frame_set])
			player.z_lift = 0.0
			# 염색: 정·후·측·공격·대시 모두 같은 색으로 바뀌고 털·외곽선은 그대로
			var undyed := {}
			for set_name in ["down", "up", "side", "attack", "dash"]:
				undyed[set_name] = player._frames[set_name][0]
			Game.hair_dye = String(Game.combat["gear"]["dyes"].keys()[0])
			Game.cloth_dye = String(Game.combat["gear"]["dyes"].keys()[1])
			player.refresh_wardrobe()
			for set_name in undyed:
				var a2: Texture2D = undyed[set_name]
				var b2: Texture2D = player._frames[set_name][0]
				if a2.get_image().get_data() == b2.get_image().get_data():
					bad.append("%s %s 염색 안 됨" % [tag, set_name])
				var sa: Array = _px_stats(a2, [fur_of[g], ink])["hits"]
				var sb: Array = _px_stats(b2, [fur_of[g], ink])["hits"]
				if sa != sb:
					bad.append("%s %s 털·외곽선 변함 %s→%s" % [tag, set_name, str(sa), str(sb)])
	# 모자 + 귀: 모자를 쓰면 귀가 모자 위에 같은 프레임으로, 대시 땐 모자가 앞으로 숙인 머리를 따라간다
	Game.hat = "hat_wizard"
	Game.hat_show = true
	Game.armor_look = "wanderer"
	player.refresh_look()
	player.refresh_wardrobe()
	var hat_ok := true
	for d in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
		player._since_attack = 9.0
		player._update_visual(0.016, d)
		player._place_hat()
		var ears_tex: Texture2D = CatHero.ears(Game.gender)[player._frame_set][player._frame_idx]
		if not player._ears.visible or player._ears.texture != ears_tex or player._ears.flip_h != player.spr.flip_h or player._hat.flip_h != player.spr.flip_h:
			hat_ok = false
	var stand_x: float = player._hat.position.x
	player._dash_t = 0.1
	player._dash_dir = Vector2.RIGHT
	player._update_visual(0.016, Vector2.ZERO)
	player._place_hat()
	var dash_hat: Vector2 = player._hat.position
	player._dash_t = 0.0
	var hat_dyed: bool = Wardrobe.hat_texture("hat_wizard", String(Game.combat["gear"]["dyes"].keys()[0])).get_image().get_data() != Wardrobe.hat_texture("hat_wizard").get_image().get_data()
	Game.armor_look = keep[0]
	Game.gender = keep[1]
	Game.hair_dye = keep[2]
	Game.cloth_dye = keep[3]
	Game.hat = keep[4]
	Game.hat_show = keep[5]
	player.refresh_look()
	player.refresh_wardrobe()
	_check("cat_all_views", bad.is_empty(), "%d칸 검사 · 문제 %s" % [n_checked, str(bad.slice(0, 6))])
	_check("cat_hdr_safe", brightest <= 0.951, "고양이 그림 가장 밝은 채널 %.3f (0.95 이하)" % brightest)
	_check("cat_hat_ears", hat_ok and dash_hat.x > stand_x + 3.0 and hat_dyed, "귀 겹침 %s · 대시 모자 x %.0f→%.0f · 모자 염색 %s" % [hat_ok, stand_x, dash_hat.x, hat_dyed])
	# ---- 하보크 쇼크 연사: 0.14초에 잠금이 풀려 다시 쓸 수 있고, 높이는 쌓이지 않으며 균열은 동시에 2개까지
	Game.advanced = true
	Game.switch_class("greatsword")
	player.refresh_loadout()
	Game.cheat["no_cd"] = true
	var home := player.global_position
	player.test_aim = home
	player._skill_lock = 0.0
	var c0: int = player.skill_casts
	var max_up := 0.0
	var max_fields := 0
	player._skill()
	var lock0: float = player._skill_lock
	var waited := 0.0
	while player._skill_lock > 0.0 and waited < 0.6:      # 역경직(time_scale)이 끼어도 잠금이 실제로 풀리는지 본다
		await _wait(0.02)
		waited += 0.02
	var unlock_t: float = lock0 if player._skill_lock <= 0.0 else -1.0
	await _wait(0.25)
	for i in 8:
		player._skill_lock = maxf(player._skill_lock, 0.0)
		player._skill()
		for j in 16:
			await _wait(0.01)
			max_up = maxf(max_up, -player.z_lift)
			max_fields = maxi(max_fields, get_tree().get_nodes_in_group("skill_fields").filter(func(f) -> bool: return is_instance_valid(f) and f.kind == "lava").size())
	var spam_casts: int = player.skill_casts - c0
	await _wait(0.4)
	var z_end: float = player.z_lift
	# 선입력: 잠금 중에 누른 우클릭(0.12초 버퍼)이 풀리는 순간 나간다
	player.can_move = true
	player._skill()
	await _wait(0.03)
	var c1: int = player.skill_casts
	player._skill_buf = player.SKILL_BUFFER
	for i in 30:
		await _wait(0.01)
		if player.skill_casts > c1:
			break
	var buffered: bool = player.skill_casts > c1
	player.can_move = false
	await _wait(0.4)
	Game.cheat["no_cd"] = false
	player.test_aim = Vector2.INF
	_check("havoc_fast_unlock", is_equal_approx(unlock_t, 0.14), "잠금 %.2f초 → 풀림 %s(기다린 %.2f초)" % [lock0, unlock_t > 0.0, waited])
	_check("havoc_spam_stable", spam_casts == 9 and max_up <= 26.5 and is_zero_approx(z_end) and is_zero_approx(player.look.position.y) and max_fields <= 2,
		"연사 %d번 · 최고 높이 %.1f · 균열 최대 %d개 · 끝 높이 %.1f" % [spam_casts, max_up, max_fields, z_end])
	_check("skill_input_buffer", buffered, "잠금 중 선입력 → 풀리자마자 시전 %s" % buffered)
	get_tree().call_group("skill_fields", "queue_free")
	player.can_move = true


## 그림의 가장 밝은 채널·평균 명도
func _tex_light(path: String) -> Vector2:
	var tex: Texture2D = load(path)
	if tex == null:
		return Vector2(-1, -1)
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var mx := 0.0
	var sum := 0.0
	var n := 0
	var step := maxi(1, img.get_width() / 96)
	for y in range(0, img.get_height(), step):
		for x in range(0, img.get_width(), step):
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				mx = maxf(mx, maxf(c.r, maxf(c.g, c.b)))
				sum += c.v
				n += 1
	return Vector2(mx, sum / maxf(1.0, n))


static func _max_ch(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b))


## 밝은 테마 자가 검사: ① 액트별 밝은 타일·바탕(0.95 이하) · 어두운 암전 없음 ② HDR 분리(바탕·UI는 0.95 이하, 가산 이펙트만 1.05 넘게)
## ③ 캐주얼 UI(크림 창·로열 블루 제목 띠·진한 글씨·쫀득 버튼)와 고양이 프로필 HUD
func _sunny_ui_selftest() -> void:
	# ---- ① 액트 테마
	var bad: Array = []
	var names: Array = []
	for act in Game.stages["acts"]:
		names.append(String(act["name"]))
		for key in ["floor", "floor_alt", "wall", "wall_broken"]:
			if not act["tiles"].has(key):
				bad.append("%s %s 없음" % [act["id"], key])
				continue
			var lv := _tex_light(String(act["tiles"][key]))
			if lv.x < 0.0 or lv.x > 0.951 or (key.begins_with("floor") and lv.y < 0.45):
				bad.append("%s %s 최대 %.2f 평균 %.2f" % [act["id"], key, lv.x, lv.y])
	var dr: Dictionary = (load("res://scripts/DungeonRun.gd") as GDScript).get_script_constant_map()
	for c in dr["BG"] + dr["CHASM"]:
		if _max_ch(c) > 0.951 or c.v < 0.3:
			bad.append("바탕색 %s" % str(c))
	var src := FileAccess.get_file_as_string("res://scripts/DungeonRun.gd")
	var no_dark: bool = dr["SUNNY"] and not src.contains("CanvasModulate.new()")
	_check("sunny_act_themes", bad.is_empty() and no_dark and names == ["햇살 초원 유적", "황금 사암 협곡", "천공의 황금 성역"],
		"%s · 암전 없음 %s · 문제 %s" % [" / ".join(names), no_dark, str(bad.slice(0, 4))])
	# ---- ② HDR 분리
	var town_l := _tex_light("res://assets/maps/town_plaza_sunny.png")
	var title_l := _tex_light("res://assets/ui/title_sunny.png")
	var mon_l := _tex_light(String(Game.stages["monsters"].values()[0]["sprites"][0])) if Game.stages.has("monsters") else Vector2(0.9, 0.5)
	var ui_cols: Array = [Game.CREAM, Game.CREAM_HI, Game.ROYAL, Game.GOLD_EDGE, Game.TEXT_OUTLINE, Game.panel_style().bg_color, Game.panel_style(Color.WHITE, Color.WHITE).bg_color]
	for kind in ["plain", "primary", "on"]:
		for stt in ["normal", "hover", "pressed"]:
			ui_cols.append(Game.button_style(kind, stt).bg_color)
	var ui_max := 0.0
	for c in ui_cols:
		ui_max = maxf(ui_max, _max_ch(c))
	var fx := CombatFx.spawn(self, "core", {"pos": player.position, "radius": 20.0, "color": Color(1, 0.6, 0.3), "dur": 0.1})
	var add_fx: bool = fx.material is CanvasItemMaterial and (fx.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD
	var env: Environment = Game.world_env.environment
	var hdr_on: bool = bool(ProjectSettings.get_setting("rendering/viewport/hdr_2d", false)) and env.glow_enabled and env.glow_hdr_threshold >= 1.049
	_check("hdr_split", hdr_on and add_fx and town_l.x <= 0.951 and title_l.x <= 0.951 and mon_l.x <= 0.951 and ui_max <= 0.951,
		"HDR %s · 이펙트 가산 %s · 마을 %.2f · 제목 %.2f · 몬스터 %.2f · UI %.2f (0.95 이하) · 임계 %.2f" % [hdr_on, add_fx, town_l.x, title_l.x, mon_l.x, ui_max, env.glow_hdr_threshold])
	# ---- ③ UI: 시설 창 6종 + 캐릭터 창
	var ui_bad: Array = []
	for kind in ["inventory", "character", "wardrobe", "forge", "furnace", "alchemy", "board"]:
		var ui: Node = _open_ui(kind)
		await get_tree().process_frame
		await get_tree().process_frame
		if ui == null or not ui is UiPanel:
			ui_bad.append("%s 안 열림" % kind)
			continue
		var up := ui as UiPanel
		if up.frame_panel == null or up.header_band == null or up.header_labels.is_empty():
			ui_bad.append("%s 제목 띠 %s/%s/%d" % [kind, up.frame_panel != null, up.header_band != null, up.header_labels.size()])
		elif (up.frame_panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.v < 0.8:
			ui_bad.append("%s 창 바탕이 어둡다" % kind)
		var light_text := 0
		var unhooked := 0
		for n in up.root.find_children("*", "Label", true, false) + up.root.find_children("*", "Button", true, false):
			var c := n as Control
			if not c.is_visible_in_tree():
				continue
			if c is Button and not c.has_meta("ui_hooked"):
				unhooked += 1
			if not c.has_meta("ui_keep") and c is Label and c.get_theme_color("font_color").v > 0.62 and c.get_theme_color("font_color").a > 0.3:
				light_text += 1
		if light_text > 0 or unhooked > 0:
			ui_bad.append("%s 밝은 글씨 %d · 움직임 없는 버튼 %d" % [kind, light_text, unhooked])
		up.close()
		await get_tree().process_frame
	# 쫀득 버튼: 누르면 작아졌다가 놓으면 제자리로
	var b := Button.new()
	b.text = "검사"
	b.position = Vector2(300, 200)
	b.size = Vector2(60, 20)
	hud.add_child(b)
	await get_tree().process_frame
	await get_tree().process_frame
	b.button_down.emit()
	await _wait(0.07)
	var pressed_k := b.scale.x
	b.button_up.emit()
	await _wait(0.45)
	var back_k := b.scale.x
	var hooked: bool = b.has_meta("ui_hooked")
	b.queue_free()
	_check("casual_ui_windows", ui_bad.is_empty(), "7개 창 · 문제 %s" % str(ui_bad.slice(0, 4)))
	_check("ui_button_bounce", hooked and pressed_k < 0.97 and absf(back_k - 1.0) < 0.02, "눌림 %.2f → 놓음 %.2f" % [pressed_k, back_k])
	# 프로필 HUD: 고양이 얼굴 액자 + 루비 체력 + 사파이어 자원 + 금화
	await get_tree().process_frame
	player.hp = Game.max_hp() * 0.5
	phud._update_profile()
	var face_ok: bool = phud.face != null and phud.face.texture is AtlasTexture and (phud.face.texture as AtlasTexture).atlas == CatHero.frames(Game.armor_look, Game.gender, Game.hair_dye, Game.cloth_dye)["down_idle"][0]
	var hp_ok := absf(phud.hp_k - clampf(player.hp / Game.max_hp(), 0.0, 1.0)) < 0.02
	var gold_in := Rect2(phud.PROFILE).has_point(phud._gold_l.position + Vector2(4, 6))
	player.hp = Game.max_hp()
	_check("cat_profile_hud", phud.profile_card != null and face_ok and hp_ok and gold_in and phud.mp_k >= 0.0,
		"얼굴 %s · 체력 %.2f · 자원 %.2f · 금화 카드 안 %s · 칠한 UI %d개 · 쫀득 버튼 %d개" % [face_ok, phud.hp_k, phud.mp_k, gold_in, Game.ui_styled, Game.ui_bounced])


## 검사용 허수아비(죽지 않고 맞은 피해만 알려 준다)
func _test_dummy(pos: Vector2) -> EnemyBase:
	var d := EnemyBase.new()
	d.display_name = "검사용 허수아비"
	d.is_dummy = true
	d.hit_radius = 13.0
	d.hit_offset = Vector2(0, -22)
	d.position = pos
	$Enemies.add_child(d)
	return d


## 두 그림에서 색이 달라진 픽셀 수. protected_only면 피부색(살구색)·검은 외곽선 픽셀 가운데 달라진 것만 센다
func _dye_diff(a: Texture2D, b: Texture2D, protected_only := false) -> int:
	var ia := a.get_image()
	var ib := b.get_image()
	if ia == null or ib == null:
		return -1
	if ia.is_compressed():
		ia.decompress()
	if ib.is_compressed():
		ib.decompress()
	var n := 0
	for y in ia.get_height():
		for x in ia.get_width():
			var ca := ia.get_pixel(x, y)
			if ca.a < 0.5 or ca.is_equal_approx(ib.get_pixel(x, y)):
				continue
			var skin := ca.h > 0.02 and ca.h < 0.11 and ca.v > 0.45 and ca.s > 0.18 and ca.s < 0.62
			if not protected_only or skin or ca.v <= 0.13:
				n += 1
	return n


func _opt_sum(key: String) -> float:
	var total := 0.0
	for s in Game.EQUIP_SLOTS:
		var it := Game.item(int(Game.equipped.get(s, -1)))
		if not it.is_empty() and it["opts"].has(key):
			total += float(it["opts"][key]) * pow(1.1, int(it["enhance"]))
	return total
