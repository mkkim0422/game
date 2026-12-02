extends Node
## 전역 상태(자동 로드). 선택한 주인공, 마스터 데이터, 씬 전환, 개발용 캡처를 담당한다.

const TITLE := "res://scenes/Title.tscn"
const TOWN := "res://scenes/TownPlaza.tscn"
const GOLD := Color(0.93, 0.76, 0.36)
const INK := Color(0.06, 0.06, 0.1, 0.93)
const BOLD := preload("res://assets/fonts/Galmuri11-Bold.ttf")
const GRADES := ["common", "uncommon", "rare", "legendary", "mythic"]

var gender := "male"            # male | female
var armor_look := "wanderer"    # player_progression.armor.looks[].id
var level := 1
var weapon_class := "greatsword"
var weapon_grade := "common"
var armor_grade := "common"
var weapon_enhance := 0
var armor_enhance := 0
# 장착: 무기 원소(희귀 이상), 개조 룬 3슬롯. 빈 문자열이면 없음
var weapon_element := ""
var rune_form := ""
var rune_modifier := ""
var rune_catalyst := ""
var shake := 0.0                # 카메라 흔들림 세기(px). ShakeCamera가 읽고 줄인다
var unlocked: Dictionary = {}   # 마일스톤 해금 id -> true

var combat: Dictionary = {}
var stages: Dictionary = {}
var dev: Dictionary = {}        # `-- --key=value` 로 넘긴 개발용 인자

var _fade: ColorRect
var _busy := false


func _ready() -> void:
	combat = _load_json("res://data/combat_build_master.json")
	stages = _load_json("res://data/stages_master.json")
	_setup_input()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_read_dev_args()


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("데이터를 열 수 없음: " + path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _setup_input() -> void:
	var keys := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"interact": [KEY_E], "dash": [KEY_SPACE], "cancel": [KEY_ESCAPE],
	}
	for action in ["attack", "skill"]:
		InputMap.add_action(action)
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for code in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(action, ev)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", click)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("skill", right)


func goto(scene: String) -> void:
	if _busy:
		return
	_busy = true
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.35)
	await t.finished
	get_tree().change_scene_to_file(scene)
	await get_tree().process_frame
	t = create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.45)
	await t.finished
	_busy = false


# ---------------------------------------------------------------- 능력치 공식 (player_progression.formulas)
func grade_mult(grade: String) -> float:
	return float(combat["grades"][grade]["power_mult"])


func attack() -> float:
	var p: Dictionary = combat["player_progression"]
	var w: Dictionary = combat["weapon_classes"][weapon_class]
	return float(w["base_attack"]) * pow(float(p["aether_level"]["attack_growth_per_level"]), level - 1) \
		* grade_mult(weapon_grade) * pow(float(p["enhancement"]["mult_per_step"]), weapon_enhance)


func max_hp() -> float:
	var p: Dictionary = combat["player_progression"]
	return float(p["aether_level"]["base_max_hp"]) * pow(float(p["aether_level"]["max_hp_growth_per_level"]), level - 1) \
		* grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance)


func armor_value() -> float:
	var p: Dictionary = combat["player_progression"]
	return float(p["armor"]["base_armor_value"]) * grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance)


func effective_dps() -> float:
	var crit: Dictionary = combat["player_progression"]["crit"]
	var w: Dictionary = combat["weapon_classes"][weapon_class]
	return attack() * float(w["basic_dps_mult"]) * (1.0 + float(crit["base_chance"]) * (float(crit["base_mult"]) - 1.0))


func combat_power() -> int:
	return int((effective_dps() * 2.5) + (max_hp() * 0.4) + (armor_value() * 3.0))


# ---------------------------------------------------------------- 장착·룬
func weapon() -> Dictionary:
	return combat["weapon_classes"][weapon_class]


func set_weapon(id: String) -> void:
	weapon_class = id
	rune_form = ""      # 형태 룬은 무기마다 다르다


func set_grade(grade: String) -> void:
	weapon_grade = grade
	if GRADES.find(grade) < 2:
		weapon_element = ""     # 원소는 희귀 이상 무기에만 붙는다


func set_element(element: String) -> void:
	weapon_element = element
	if element != "" and GRADES.find(weapon_grade) < 2:
		weapon_grade = "rare"


func _find(list: Array, id: String) -> Dictionary:
	for item in list:
		if item["id"] == id:
			return item
	return {}


func form_rune() -> Dictionary:
	return _find(weapon()["form_runes"], rune_form)


func modifier() -> Dictionary:
	return _find(combat["skill_runes"]["modifier_pool"], rune_modifier)


func catalyst() -> Dictionary:
	return _find(combat["skill_runes"]["catalyst_pool"], rune_catalyst)


## 촉매 룬의 수치 하나. 없으면 0
func cat(key: String) -> float:
	return float(catalyst().get("stat", {}).get(key, 0.0))


## 형태 룬이 적용된 최종 우클릭 스킬: change의 값이 skill의 같은 키를 덮어쓴다
func skill_def() -> Dictionary:
	var s: Dictionary = weapon()["skill"].duplicate(true)
	var form := form_rune()
	if not form.is_empty():
		s.merge(form["change"], true)
		s["name"] = "%s (%s)" % [s["name"], form["name"]]
	return s


func skill_cooldown() -> float:
	return float(skill_def().get("cooldown", 6.0)) * (1.0 + cat("skill_cooldown"))


func skill_max_charges() -> int:
	return 1 + int(cat("skill_charges"))


func crit_chance() -> float:
	return float(combat["player_progression"]["crit"]["base_chance"])


func crit_mult() -> float:
	return float(combat["player_progression"]["crit"]["base_mult"]) + cat("crit_mult")


func element_color(element: String) -> Color:
	if combat["elements"].has(element):
		return Color(combat["elements"][element]["color"])
	return Color(0.75, 0.85, 1.0)


func weapon_icon() -> Texture2D:
	return load(weapon()["icons"][weapon_grade])


# ---------------------------------------------------------------- 타격감
func hitstop(seconds := 0.04) -> void:
	if Engine.time_scale < 1.0:
		return
	Engine.time_scale = 0.05
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0


func add_shake(amount: float) -> void:
	shake = maxf(shake, amount)


func looks() -> Array:
	return combat["player_progression"]["armor"]["looks"]


func look_info(id: String) -> Dictionary:
	for l in looks():
		if l["id"] == id:
			return l
	return looks()[0]


# ---------------------------------------------------------------- UI 공용
func panel_style(border := GOLD, bg := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	s.set_content_margin_all(7)
	return s


func label(text: String, size := 12, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 3)
	return l


# ---------------------------------------------------------------- 개발용: 화면 캡처
# 예) godot --path . -- --scene=town --at=800,400 --shot=C:/tmp/town.png --delay=1.5
func _read_dev_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		dev[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if dev.has("gender"):
		gender = dev["gender"]
	if dev.has("look"):
		armor_look = dev["look"]
	if dev.has("weapon"):
		set_weapon(dev["weapon"])
	if dev.has("grade"):
		set_grade(dev["grade"])
	if dev.has("element") and combat["elements"].has(dev["element"]):
		set_element(dev["element"])
	rune_form = dev.get("form", rune_form)
	rune_modifier = dev.get("mod", rune_modifier)
	rune_catalyst = dev.get("cat", rune_catalyst)
	if dev.get("scene", "") == "town":
		get_tree().change_scene_to_file.call_deferred(TOWN)
	if dev.has("press"):
		for action in dev["press"].split(","):
			Input.action_press(action)
	if dev.has("shot"):
		_dev_shot()


func _dev_shot() -> void:
	await get_tree().create_timer(float(dev.get("delay", "1.5"))).timeout
	await RenderingServer.frame_post_draw
	# burst=N 이면 4프레임 간격으로 N장을 연속 저장한다(_0, _1, ...) — 움직임 확인용
	var n := int(dev.get("burst", "1"))
	for i in n:
		var path: String = dev["shot"] if n == 1 else dev["shot"].replace(".png", "_%d.png" % i)
		get_viewport().get_texture().get_image().save_png(path)
		for f in int(dev.get("gap", "4")):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
	print("SFX ", Sfx.play_count)
	get_tree().quit()
