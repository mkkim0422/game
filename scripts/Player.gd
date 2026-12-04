extends CharacterBody2D
## 주인공: 8방향 이동, 마우스 조준, 좌클릭 연속 공격, 우클릭 무기 스킬, Space 무적 대시.
## 무기는 WeaponPivot에 붙어 조준 방향으로 360도 돈다.
## 공격 수치는 전부 data/combat_build_master.json에서 읽는다(무기, 3슬롯 룬, 원소).

signal loadout_changed
signal died
signal hurt(amount: float)

const SKILL_BUFFER := 0.12     # 우클릭 선입력 시간
const HERO := "res://assets/sprites/hero/hero_%s_r%d_c%d.png"
const ICON_ANGLE := PI / 4.0          # 무기 아이콘 원본은 오른쪽 위(-45도)를 본다
const SKILL_COLOR := Color(1.0, 0.9, 0.55)

@onready var spr: Sprite2D = $Sprite
@onready var pivot: Node2D = $WeaponPivot
@onready var weapon_spr: Sprite2D = $WeaponPivot/Weapon
@onready var offhand: Sprite2D = $WeaponPivot/Offhand

var can_move := true          # 패널이 열려 있으면 false (이동·전투 모두 멈춤)
var hp := 100.0
var shield := 0.0
var _hat: Sprite2D
var res := 0.0                # 무기 자원(활: 남은 화살, 지팡이: 마나). 없는 무기는 쓰지 않는다
var aim := Vector2.RIGHT
var facing := "down"          # down | up | side
var facing_left := false

var dash_cd := 0.0
var skill_cd := 0.0
var skill_charges := 1
var guarding := false
var dead := false
var hazard_slow := 0.0        # 독 웅덩이 등이 매 프레임 채운다
var auto_move := Vector2.ZERO # 자동 테스트(--autoplay)에서 던전이 정해 주는 이동 방향
var _guard_dr := 0.0
var _guard_counter: Dictionary = {}
var _guard_hit := false
var _post_dash := 0.0
var _hurt_t := 0.0
var _hurt_inv := 0.0          # 피격 무적 남은 시간(대시 무적과 구분해 기록하려고 따로 둔다)
var _skill_mult := 1.0
var _chain_n := 0
var _flames: Array = []       # 불타는 발자국 축복: {"pos", "t", "tick"}

var _frames: Dictionary = {}
var _base: Dictionary = {}    # 염색하기 전 원래 그림. _frames는 여기에 지금 염색을 입힌 것
var _single := false          # (예전 한 장짜리 갑옷용. 고양이 용사는 모든 외형이 방향·모션 프레임을 다 가져 늘 false)
var _frame_key := "down_idle0"  # 지금 보이는 고양이 프레임 이름(모자·귀 자리 보정용)
var _ears: Sprite2D            # 모자를 쓰면 모자 위로 귀가 뚫고 나온다
var _frame_set := "down_idle"
var _frame_idx := 0
var _t_alive := 0.0
var _walk_t := 0.0
var sprinting := false        # 질주 중(마을·비전투 자동, 또는 Shift)
var _fin_heal_cd := 0.0       # 막타 회복: 여러 적을 한꺼번에 베어도 한 번만
var _calm_t := 99.0           # 마지막 공격·피격 뒤 흐른 시간. calm_time을 넘으면 비전투
var _sprint_dust := 0.0
var _walk_ph := 0.0           # 걸음 위상(1 = 한 걸음). 속도가 바뀌어도 이어지게 누적한다
var _moving := false
var _squash: Tween
var _pose_t := 0.0            # 공격 포즈 유지 시간
var _since_attack := 99.0

var _atk_cd := 0.0
var _combo := 0
var _combo_reset := 0.0
var _swing := 0.0             # 무기 휘두르기 각도(조준 기준)
var _swing_dir := 1.0
var _res_t := 0.0             # 화살 회복 타이머
var _fire_t := 0.0            # 쏜 직후 느려지는 남은 시간(활·지팡이)
var _shield_atk := -1         # 이 공격으로 보호막을 이미 받았는가(해머: 한 번 휘두를 때 1회)
var _deny_t := 0.0
var _engaged := false         # 휘두르는 중(준비~베기 끝). 끝나면 곧바로 대기 자세로 돌아간다
var _blend := 0.0             # 0 = 대기 자세, 1 = 공격 자세. 손 위치와 무기 각도가 이 값 하나로 같이 움직인다
var _swing_tw: Tween
var _weapon_grow := 1.0       # 막타 때 무기가 커진다
var _push := Vector2.ZERO     # 휘두를 때 몸을 싣는 짧은 전진(속도)
var _push_t := 0.0
var _step_i := 0              # 발 디딤 번호(먼지 내는 박자)
var _kick := 0.0              # 활·지팡이 반동
var _basic_hits := 0
var _next_crit := false
var _impact := 0.0            # 이번 프레임에 낼 화면 흔들림 세기(0이면 흔들지 않는다: 기본 공격 1·2타)
var _impact_crit := false
var _impact_hit := false      # 이번 프레임에 뭔가 맞혔는가(타격음)
var _impact_stop := 0.0       # 이번 프레임에 걸 역경직(초)
var procs := 0               # 타격 시 발동 마법(벼락·유성)이 터진 횟수(자가 검사용)
var chains := 0              # 스킬 처치 연쇄 폭발 횟수(자가 검사용)
var _proc_cd := 0.0
var _callout_t := 0.0
var _sprint_ghost_t := 0.0
var poison_guard := 0.0      # 치유 요정이 독을 풀어 준 뒤 독 웅덩이를 무시하는 남은 시간
var cam_lag := Vector2.ZERO   # 공격 전진 스텝으로 순간 이동한 만큼 카메라를 뒤에 남겨 둔 거리. ShakeCamera가 offset에 더한다

var _dash_t := 0.0
var _dash_dir := Vector2.ZERO
var _dash_speed := 0.0
var _ghost_t := 0.0
var _invuln := 0.0

var _skill_lock := 0.0        # 스킬 시전 중에는 기본 공격을 막는다
var _speed_mult := 1.0
var _skill_seen: Dictionary = {}   # 이번 시전에서 부여 룬 효과를 이미 받은 적
var _zone: Dictionary = {}    # 연막 등 내가 깔아 둔 장판
var _orbs: Array = []
var _orb_t := 0.0
var _orb_tick := 0.0
var _orb_def: Dictionary = {}
var _auto_t := 0.0
var _dash_real := false       # Space 대시인가(스킬 돌진과 구분: 탄성 연출과 대시 강타는 대시에만)
var _dash_tw: Tween
var _strike_t := 0.0          # 대시가 끝난 뒤 '대시 강타'로 나갈 수 있는 남은 시간
var _atk_id := 0              # 대시 캔슬로 끊긴 공격의 뒤늦은 판정을 버리려고 센다
var _biome := -1              # 0 마을, 1~3 던전 지역(발밑 입자 색)


var look: Node2D             # 몸·무기·모자 그림을 담는 노드(Visual). 2.5D 높이는 이 노드의 position.y로만 낸다(몸·충돌은 늘 땅에)
var shadow: Sprite2D         # 땅에 붙은 그림자. 높이 뜨면 작고 옅어진다
var z_lift := 0.0            # 지금 높이(음수 = 위로 뜸)
var _z_tw: Tween
var _z_hold := 0.0           # 이 시간이 지나면 무조건 땅으로(무기 교체·피격·포탈 등 어떤 경우에도 공중에 고정되지 않게)
var _armor_t := 0.0          # 시전 중 슈퍼아머: 맞아도 움찔(붉은 번쩍임)·화면 흔들림이 없다
var _cast_gen := 0           # 시전을 취소하면 1 오른다. 대기 중이던 다음 단계는 이 값이 바뀌었으면 멈춘다
var _loadout_cls := ""
var test_aim := Vector2.INF  # 자가 검사용 조준점(INF면 마우스)
var skill_casts := 0          # 우클릭을 실제로 쓴 횟수(자가 검사용)
var _skill_buf := 0.0        # 우클릭 선입력(0.12초): 잠금·쿨타임이 곧 끝나면 그때 나간다
# ---- 자동 전투(아레나)
var auto_battle := false     # 아레나 [자동 사냥 ON]: auto_move로 걷고, 적이 가까우면 기본 공격·각성기를 알아서 쓴다
var manual_t := 0.0          # 방향키·클릭을 누르면 1.5초 동안 수동 조작이 우선한다
var auto_dash := false       # 자동 전투가 한 번 대시를 부탁한다(쓰면 꺼진다)
var forced_move := Vector2.ZERO   # 보스 돌파 연출: 이 방향으로 질주(입력·자동보다 앞선다)
var _cls_cd: Dictionary = {}  # 무기 계열마다 우클릭 쿨타임 [남은 쿨, 충전 수, 기록한 시각] — 무기를 바꿔도 각자 돈다
static var _shadow_img: Texture2D


func visual_scale() -> float:
	return float(Game.combat["player_base"]["visual_scale"]["scale"])


## 적 탄·근접이 나를 맞혔다고 보는 반경(그림과 함께 0.78배)
func hurt_radius() -> float:
	return float(Game.combat["player_base"]["visual_scale"]["hurt_radius"]) * visual_scale()


func _ready() -> void:
	look = Node2D.new()
	look.name = "Look"
	look.scale = Vector2.ONE * visual_scale()
	add_child(look)
	move_child(look, 0)
	spr.reparent(look, false)
	pivot.reparent(look, false)
	shadow = Sprite2D.new()
	shadow.name = "Shadow"
	shadow.texture = _shadow_tex()
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(shadow)
	move_child(shadow, 0)
	refresh_look()
	refresh_loadout()
	hp = Game.max_hp()
	_build_resource_hud()
	if Game.dev.has("combotest"):
		_combo_test.call_deferred()
	if Game.dev.has("swingtest"):
		_swing_test.call_deferred()


static func _shadow_tex() -> Texture2D:
	if _shadow_img == null:
		var img := Image.create(18, 7, false, Image.FORMAT_RGBA8)
		for y in 7:
			for x in 18:
				var k := pow((x - 8.5) / 9.0, 2) + pow((y - 3.0) / 3.5, 2)
				if k <= 1.0:
					img.set_pixel(x, y, Color(0, 0, 0, 0.32 if k < 0.55 else 0.2))
		_shadow_img = ImageTexture.create_from_image(img)
	return _shadow_img


# ---------------------------------------------------------------- 2.5D 높이 · 시전 안전장치 · 줌 펀치
## height px만큼 up초에 걸쳐 떠올랐다가 hold초 머문 뒤 down초에 내려온다. 몸(충돌)은 땅에 그대로 있다
func lift(height: float, up: float, down: float, hold := 0.0) -> void:
	if _z_tw != null:
		_z_tw.kill()
	_z_hold = up + hold + down + 0.06
	_z_tw = create_tween()
	_z_tw.tween_method(_set_z, z_lift, -absf(height), maxf(up, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if hold > 0.0:
		_z_tw.tween_interval(hold)
	_z_tw.tween_method(_set_z, -absf(height), 0.0, maxf(down, 0.01)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _set_z(v: float) -> void:
	z_lift = v
	if look != null:
		look.position.y = v


## 높이를 곧바로 땅(0)으로
func reset_z() -> void:
	if _z_tw != null:
		_z_tw.kill()
		_z_tw = null
	_z_hold = 0.0
	_set_z(0.0)


## 시전을 끊는다(무기 교체·포탈): 남은 단계를 버리고 높이·슈퍼아머·무기 크기를 되돌린다
func cancel_cast() -> void:
	_cast_gen += 1
	reset_z()
	_armor_t = 0.0
	_weapon_grow = 1.0
	_skill_lock = 0.0
	_pose_t = 0.0


func _cast_alive(gen: int) -> bool:
	return is_inside_tree() and not dead and gen == _cast_gen


## 카메라 줌 펀치: 지금 줌(0.80/0.90/1.00 무엇이든)에 대한 상대값 k만큼 당겼다가 돌아온다
func zoom_punch(k: float, time: float) -> void:
	if Game.calm_fx:      # 자동 전투: 줌 펀치를 부드럽게
		k *= float(Game.idle_cfg()["arena"]["calm_fx"]["zoom"])
	var cam := get_node_or_null("Camera")
	if cam != null and cam.has_method("punch"):
		cam.punch(k, time)


func fx_root() -> Node:
	var n := get_parent().get_node_or_null("Fx")
	return n if n != null else get_parent()


func center() -> Vector2:
	return global_position + Vector2(0, float(Game.combat["player_base"]["visual_scale"]["center_y"]) * visual_scale())


# ---------------------------------------------------------------- 외형·무기
func refresh_look() -> void:
	# 고양이 용사: 외형 5종 × 성별, 정면·뒷면·옆(오른쪽, 왼쪽은 좌우 반전) 걷기·대기·공격·대시·도약 프레임 전부(CatHero)
	_single = false
	_base = CatHero.frames(Game.armor_look, Game.gender)
	_apply_dye()
	spr.texture = _frames["down_idle"][0]
	_frame_key = "down_idle0"
	spr.scale = Vector2.ONE


## 지금 고른 머리·의상 염색을 모든 자세 그림에 입힌다(그림마다 한 번만 굽고 Wardrobe가 기억해 둔다)
func _apply_dye() -> void:
	_frames = CatHero.frames(Game.armor_look, Game.gender, Game.hair_dye, Game.cloth_dye)


func refresh_loadout() -> void:
	if _loadout_cls != "" and _loadout_cls != Game.weapon_class:
		cancel_cast()      # 시전 중 무기 교체(1~3): 남은 단계를 버리고 땅으로
		_swap_skill_cd(_loadout_cls, Game.weapon_class)
	_loadout_cls = Game.weapon_class
	var tex := Game.weapon_icon()
	weapon_spr.texture = tex
	offhand.visible = Game.weapon_class == "daggers"
	offhand.texture = tex
	if Game.weapon_class == "bow":
		# 활은 가운데를 쥐고, 시위 반대쪽(그림의 왼쪽 위)이 조준 방향을 보게 돌린다
		weapon_spr.offset = Vector2(-16, -16)
		weapon_spr.rotation = 3.0 * PI / 4.0
		weapon_spr.position = Vector2(9, 0)
	else:
		# 손잡이(그림의 왼쪽 아래)가 피벗에 오도록
		weapon_spr.offset = Vector2(-5, -27)
		weapon_spr.rotation = ICON_ANGLE
		weapon_spr.position = Vector2(5, 3 if Game.weapon_class == "daggers" else 0)
	weapon_spr.scale = Vector2(0.72, 0.72)
	offhand.offset = weapon_spr.offset
	offhand.rotation = ICON_ANGLE
	offhand.scale = weapon_spr.scale
	offhand.position = Vector2(5, -5)
	var glow := Game.element_color(Game.weapon_element) if Game.weapon_element != "" else Color.WHITE
	weapon_spr.modulate = Color.WHITE.lerp(glow, 0.35)
	var aura: Dictionary = Game.weapon_aura()
	if not aura.is_empty():      # 강화 오라: 무기가 그 색으로 빛난다
		var ac := Color(String(aura["color"]))
		weapon_spr.modulate = Color(1.0 + ac.r * 0.9, 1.0 + ac.g * 0.9, 1.0 + ac.b * 0.9)
		weapon_spr.scale = Vector2(0.72, 0.72) * (1.0 + (float(aura["size"]) - 1.0) * 0.6)
	var go := Game.GRADES.find(Game.weapon_grade)
	if aura.is_empty() and go >= 2:      # 합성으로 희귀 이상이 되면 무기가 등급 색으로 빛난다(전설·신화는 더 밝게)
		var gc: Color = Game.GRADE_COLOR.get(Game.weapon_grade, Color.WHITE)
		var k := 0.45 if go == 2 else 0.8
		weapon_spr.modulate = Color(1.0 + gc.r * k, 1.0 + gc.g * k, 1.0 + gc.b * k)
	refresh_wardrobe()
	offhand.modulate = weapon_spr.modulate
	_combo = 0
	_engaged = false
	_blend = 0.0
	_weapon_grow = 1.0
	res = _res_max()
	_res_t = 0.0
	_swing = _rest()
	skill_charges = Game.skill_max_charges()
	skill_cd = 0.0
	_clear_orbs()
	hp = minf(hp, Game.max_hp()) if hp < Game.max_hp() else Game.max_hp()
	loadout_changed.emit()


## 옷장 설정(모자·머리 염색·의상 염색)을 캐릭터 그림에 입힌다
func refresh_wardrobe() -> void:
	if _hat == null:
		_hat = Sprite2D.new()
		_hat.z_index = 1
		(look if look != null else self).add_child(_hat)
	_hat.texture = Wardrobe.hat_texture(Game.hat, Game.hair_dye) if Game.hat_show else null
	_hat.visible = _hat.texture != null
	if _ears == null:
		_ears = Sprite2D.new()
		_ears.z_index = 2
		(look if look != null else self).add_child(_ears)
	_ears.visible = _hat.visible
	if not _base.is_empty():
		_apply_dye()


# ---------------------------------------------------------------- 매 프레임
## 지금 자동 전투가 조종하는가(--autoplay 봇, 또는 아레나 자동 사냥 중 수동 입력이 없을 때)
func ai_on() -> bool:
	return Game.dev.has("autoplay") or (auto_battle and manual_t <= 0.0)


func _physics_process(delta: float) -> void:
	_tick(delta)
	var input := Vector2.ZERO
	manual_t = maxf(0.0, manual_t - delta)
	if can_move and not dead:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if auto_battle and (input != Vector2.ZERO or Input.is_action_pressed("attack") or Input.is_action_pressed("skill") or Input.is_action_pressed("dash")):
			if manual_t <= 0.0:
				Game.test("manual_override", "수동 %.1f초" % float(Game.idle_cfg()["arena"]["manual_hold"]))
			manual_t = float(Game.idle_cfg()["arena"]["manual_hold"])      # 수동 입력 우선: 손을 떼고 1.5초 뒤 자동으로
		if ai_on() and input == Vector2.ZERO:
			input = auto_move
		if forced_move != Vector2.ZERO:
			input = forced_move
	Game.calm_fx = auto_battle and ai_on()
	_update_aim()

	var pushing := false
	if _dash_t > 0.0:
		sprinting = false
		_dash_t -= delta
		velocity = _dash_dir * _dash_speed
		_ghost_t -= delta
		if _ghost_t <= 0.0:
			_ghost_t = 0.03
			_ghost()
		_smash_circle(global_position + Vector2(0, -6), 14.0)      # 대시로 들이받은 소품은 부서진다
		if _dash_t <= 0.0:
			_dash_end()
	else:
		sprinting = _wants_sprint(input)
		velocity = input * float(Game.combat["player_base"]["move_speed"]) * _speed_mult * (1.0 + Game.bless("move_speed") + _pas("move_speed") + Game.gear("move_speed") + Game.run_mod("shoes") + Game.potion("move_speed") + Game.stat("move_speed")) * (1.0 - hazard_slow) \
			* (1.0 - (_pas("fire_slow") if _fire_t > 0.0 else 0.0)) * _sprint_mult() * float(Game.cheat["move"])
		if _push_t > 0.0:
			_push_t -= delta
			velocity += _push
			pushing = true
	hazard_slow = 0.0
	if sprinting and velocity.length() > 20.0:      # 질주: 원소빛 반투명 잔상이 궤적으로 남는다
		_sprint_ghost_t -= delta
		if _sprint_ghost_t <= 0.0:
			_sprint_ghost_t = 0.09
			_ghost(_weapon_color().lerp(Color(0.45, 0.85, 1.0), 0.3), 0.2)
	var before := global_position
	move_and_slide()
	# 전진 스텝(자동 전진·막타 스텝)은 캐릭터 속도가 순간적으로 몇 배가 된다. 그 몫만큼 카메라를 뒤에 남겼다가 부드럽게 따라잡게 해서 화면이 튀지 않게 한다
	var camc: Dictionary = Game.combat["player_base"]["camera"]
	if pushing and velocity.length() > 1.0:
		cam_lag -= (global_position - before) * clampf(_push.length() / velocity.length(), 0.0, 1.0) * float(camc["lunge_lag"])
	cam_lag = cam_lag.lerp(Vector2.ZERO, 1.0 - exp(-float(camc["lunge_catchup"]) * delta))

	if can_move and not dead:
		var auto := ai_on()
		if auto:
			_auto_t += delta
		if Input.is_action_just_pressed("dash") or (auto and Game.dev.has("dash") and fmod(_auto_t, 1.5) < delta) or (auto and auto_dash and dash_cd <= 0.0):
			auto_dash = false
			_dash(input)
		if (Input.is_action_pressed("attack") or (auto and not Game.dev.has("noattack") and _nearest_enemy(center(), 230.0) != null)) and _atk_cd <= 0.0 and _skill_lock <= 0.0 and _dash_t <= 0.0:
			_basic()
		var press := Input.is_action_just_pressed("skill")
		if press and (_skill_lock > 0.0 or _dash_t > 0.0 or (skill_charges <= 0 and skill_cd <= SKILL_BUFFER)):
			_skill_buf = SKILL_BUFFER      # 아직 못 쓴다: 선입력으로 받아 두었다가 풀리는 순간 쏜다
			press = false
		if _skill_buf > 0.0 and _skill_lock <= 0.0 and _dash_t <= 0.0 and skill_charges > 0:
			_skill_buf = 0.0
			press = true
		if press or (auto and (Game.dev.has("skill") or auto_battle) and _auto_t > 0.5 and skill_charges > 0 and _skill_lock <= 0.0 and _nearest_enemy(center(), 210.0) != null):      # 봇은 적이 가까이 있을 때만 쓴다
			_skill()

	_update_visual(delta, input)
	_place_hat()
	if _impact_hit:
		Game.hitstop(_impact_stop)
		if _impact > 0.0:      # 막타·치명타·우클릭 기술이 맞았을 때만 흔든다
			Game.add_shake(_impact)
			Game.test("hit_shake", "%.1fpx" % _impact)
		Sfx.play("crit" if _impact_crit else "hit")
		_impact = 0.0
		_impact_stop = 0.0
		_impact_hit = false
		_impact_crit = false


func _tick(delta: float) -> void:
	# 관리자 치트(런타임만): 무적은 체력 고정, 무한 자원, 스킬 쿨타임 0
	if Game.cheat["god"] and not dead:
		hp = Game.max_hp()
	if Game.cheat["inf_res"] and not _resource().is_empty():
		res = _res_max()
	if Game.cheat["no_cd"]:
		skill_charges = Game.skill_max_charges()
		skill_cd = 0.0
	if not dead and Game.upg_regen() > 0.0 and hp < Game.max_hp():      # 체력·재생 카드: 초당 자연 회복
		hp = minf(Game.max_hp(), hp + Game.max_hp() * Game.upg_regen() * delta)
	_proc_cd = maxf(0.0, _proc_cd - delta)
	_callout_t = maxf(0.0, _callout_t - delta)
	_atk_cd = maxf(0.0, _atk_cd - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	_invuln = maxf(0.0, _invuln - delta)
	_skill_lock = maxf(0.0, _skill_lock - delta)
	_pose_t = maxf(0.0, _pose_t - delta)
	_armor_t = maxf(0.0, _armor_t - delta)
	_skill_buf = maxf(0.0, _skill_buf - delta)
	_z_hold = maxf(0.0, _z_hold - delta)
	if _z_hold <= 0.0 and z_lift != 0.0:
		reset_z()      # 안전장치: 높이 연출이 끝났어야 할 때가 지나면 무조건 땅으로
	if shadow != null:
		var hk := clampf(-z_lift / 40.0, 0.0, 1.0)
		shadow.scale = Vector2.ONE * (1.0 - 0.4 * hk)
		shadow.modulate.a = 1.0 - 0.5 * hk
	_kick = move_toward(_kick, 0.0, 40.0 * delta)
	_post_dash = maxf(0.0, _post_dash - delta)
	_strike_t = maxf(0.0, _strike_t - delta)
	_fire_t = maxf(0.0, _fire_t - delta)
	_deny_t = maxf(0.0, _deny_t - delta)
	var rs := _resource()
	if not rs.is_empty() and res < _res_max():
		if rs.has("regen_per_sec"):
			res = minf(_res_max(), res + float(rs["regen_per_sec"]) * _regen_mult() * delta)
		else:
			_res_t += delta * _regen_mult()
			if _res_t >= float(rs["regen_interval"]):
				_res_t = 0.0
				res += 1.0
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_hurt_inv = maxf(0.0, _hurt_inv - delta)
	_tick_flames(delta)
	_since_attack += delta
	_t_alive += delta
	_calm_t += delta
	_fin_heal_cd = maxf(0.0, _fin_heal_cd - delta)
	poison_guard = maxf(0.0, poison_guard - delta)
	_combo_reset -= delta
	if _combo_reset <= 0.0:
		_combo = 0
	if skill_charges < Game.skill_max_charges():
		skill_cd -= delta
		if skill_cd <= 0.0:
			skill_charges += 1
			skill_cd = Game.skill_cooldown() if skill_charges < Game.skill_max_charges() else 0.0
	if not _zone.is_empty():
		_zone["t"] = float(_zone["t"]) - delta
		if float(_zone["t"]) <= 0.0:
			_zone = {}
	_tick_orbs(delta)


## 질주할 상황인가. 마을에서는 항상, 던전에서는 마지막 공격·피격 뒤 calm_time초가 지나면 자동으로 켜진다.
## Shift는 전투 중에도 바로 켜지만, 휘두르는 중·스킬 시전 중·쏜 직후 감속 중에는 걸음을 되찾을 때까지 꺼 둔다.
func _wants_sprint(input: Vector2) -> bool:
	if input == Vector2.ZERO or dead or not can_move:
		return false
	if _engaged or _skill_lock > 0.0 or _fire_t > 0.0 or guarding:
		return false
	if Input.is_action_pressed("sprint") or Game.dev.has("sprint"):
		return true
	if Game.dev.has("nosprint"):
		return false
	return _biome_id() == 0 or _calm_t >= float(Game.combat["player_base"]["sprint"]["calm_time"])


func _sprint_mult() -> float:
	return 1.0 + float(Game.combat["player_base"]["sprint"]["speed_bonus"]) if sprinting else 1.0


## 0 마을, 1~3 던전 지역
func _biome_id() -> int:
	if _biome < 0:
		var dg := get_tree().get_first_node_in_group("dungeon")
		_biome = int(dg.st["act"]) if dg != null else 0
	return _biome


func _attack_speed() -> float:
	var s := 1.0 + Game.bless("attack_speed") + Game.gear("attack_speed") + Game.potion("attack_speed") + Game.stat("attack_speed") + Game.upg_value("aspd")
	if Game.buff("frenzy"):
		s += float(Game.combat["gear"]["shrines"]["frenzy"]["attack_speed"])
	if hp <= Game.max_hp() * 0.3:
		s += Game.bless("low_hp_attack_speed")
	if not _zone.is_empty() and _zone.has("attack_speed") and global_position.distance_to(_zone["pos"]) <= float(_zone["radius"]):
		s += float(_zone["attack_speed"])
	return s


func _update_aim() -> void:
	var target := get_global_mouse_position() if test_aim == Vector2.INF else test_aim
	if ai_on() and test_aim == Vector2.INF:
		var e := _nearest_enemy(center(), 400.0)
		if e != null:
			target = e.center()
	var d := target - center()
	if d.length() > 2.0:
		aim = d.normalized()


func _update_visual(delta: float, input: Vector2) -> void:
	# 방금 공격했으면 조준 방향을, 아니면 걷는 방향을 본다
	# 걷는 중에는 항상 걷는 방향을 본다(위·아래로 걸을 때 옆모습이 섞이지 않게). 서 있을 때만 방금 공격한 조준 방향을 본다
	var look := input if input != Vector2.ZERO else (aim if _since_attack < 0.8 else Vector2.ZERO)
	if look != Vector2.ZERO:
		# 히스테리시스 15%: 지금 보는 축을 바꾸려면 반대 축이 15% 넘게 커야 한다 → 대각선 근처에서 떨리지 않는다
		var ax := absf(look.x)
		var ay := absf(look.y)
		if facing == "side":
			if ay > ax * 1.15:
				facing = "down" if look.y > 0.0 else "up"
		elif ax > ay * 1.15:
			facing = "side"
		elif ay > 0.05:
			facing = "down" if look.y > 0.0 else "up"
		if ax > 0.05:
			facing_left = look.x < 0.0
	if Game.dev.has("face") and _since_attack >= 0.8:      # --face=up|down|side|left : 대기 자세 캡처용
		facing = "side" if Game.dev["face"] == "left" else Game.dev["face"]
		facing_left = Game.dev["face"] == "left"

	var moving := input != Vector2.ZERO and _dash_t <= 0.0
	_walk_t = _walk_t + delta if moving else 0.0
	# 질주로 붙은 속도는 빼고 보폭을 잰 뒤, 질주 중이면 걷기 박자만 anim_rate배로 빠르게 돌린다
	var sd: Dictionary = Game.combat["player_base"]["sprint"]
	var run := sprinting and moving
	var pace := 0.27 / clampf(velocity.length() / _sprint_mult() / float(Game.combat["player_base"]["move_speed"]), 0.6, 1.6) if moving else 0.27
	if run:
		pace /= float(sd["anim_rate"])
		_sprint_dust -= delta
		if _sprint_dust <= 0.0 and not dead:      # 질주 먼지: 발 디딤 먼지 사이사이에 작게 한 점씩
			_sprint_dust = float(sd["dust_interval"])
			_puff(global_position - velocity.normalized() * 3.0, 1, 0.7)
	else:
		_sprint_dust = 0.0
	# 위상은 누적한다. 예전처럼 (걸은 시간 ÷ 지금 보폭)으로 구하면 벽에 비비거나 느려져 속도가 바뀌는 틱마다 위상이 건너뛰어 몸이 튄다
	_walk_ph = _walk_ph + delta / pace if moving else 0.0
	var step := int(_walk_ph) % 2
	# 고양이 용사 프레임 고르기: 대시 > 도약(2.5D 높이) > 공격 자세 > 걷기 > 대기(꼬리 살랑·가끔 눈 깜빡)
	var set_name: String = facing
	var fi := step
	if _dash_t > 0.0:
		set_name = "dash"
		fi = int(_dash_t * 20.0) % 2
		spr.flip_h = _dash_dir.x < 0.0
	elif z_lift < -4.0:
		set_name = "jump_" + facing
		fi = 0
		spr.flip_h = facing_left if facing == "side" else false
	elif _pose_t > 0.0 and facing == "side" and not moving:
		set_name = "attack"
		fi = 1 if _pose_t < 0.16 or _since_attack < 0.12 else 0
		spr.flip_h = aim.x < 0.0
	else:
		if not moving:
			set_name = facing + "_idle"
			fi = 1 if fmod(_t_alive, 2.6) > 2.35 else 0
		spr.flip_h = facing_left if facing == "side" else false
	spr.texture = _frames[set_name][fi]
	_frame_key = String(_frames["_names"][set_name][fi])
	_frame_set = set_name
	_frame_idx = fi

	if _single:
		# 한 장짜리 갑옷: 좌우 반전 + 스쿼시 앤 스트레치로 걷는 느낌을 낸다
		if moving and not _moving:
			_start_squash()
		elif not moving and _moving:
			_stop_squash()
		spr.position.y = 0.0
	elif not dead:
		# 발 디딤 박자에 맞춘 위아래 바운스. 정면·뒷면은 다리 그림이 없으니 좌우로 ±7도 갸우뚱거린다
		var ph := _walk_ph * PI
		spr.position.y = -1.2 * absf(sin(ph)) if moving else 0.0
		var tilt := deg_to_rad(WALK_TILT) * sin(ph) if (moving and facing != "side" and _dash_t <= 0.0) else 0.0
		spr.rotation = lerp_angle(spr.rotation, tilt, minf(1.0, delta * 14.0))
	if moving and not dead:
		var idx := int(_walk_ph)
		if idx != _step_i:
			_step_i = idx
			_dust(idx % 2 == 0)
	else:
		_step_i = -1
	_moving = moving

	# 무기: 조준 방향 + 휘두르기 각도. 왼쪽을 볼 때는 뒤집어 날이 위로 오게 한다
	weapon_spr.scale = Vector2(0.72, 0.72) * _weapon_grow
	# 무기는 WeaponPivot의 자식으로 손잡이가 피벗에 고정돼 있다. 피벗의 위치(손)와 각도는 매 프레임 같은 식에서 한꺼번에 나오므로
	# 손과 칼이 따로 놀지 않는다(지연 보간 없음). 공격 자세 ↔ 대기 자세는 _blend 하나로 섞는다.
	var melee := _melee_class()
	var active := _engaged or _skill_lock > 0.0 or not melee
	_blend = move_toward(_blend, 1.0 if active else 0.0, delta / (0.04 if active else 0.06))
	if not melee:
		_blend = 1.0
	# 공격 자세: 조준 방향 + 휘두르기 각도. 왼쪽을 겨눌 때는 뒤집어 날이 위로 오게 한다
	var a_flip := -1.0 if aim.x < 0.0 else 1.0
	var a_rot := aim.angle() + _swing * a_flip
	var a_hand := Vector2(0, -12) + Vector2(aim.x * 6.0, aim.y * 4.0)      # 손: 몸 중심에서 조준 쪽으로 뻗은 자리
	# 대기 자세: 허리 손에서 칼끝이 땅 쪽 바깥 대각선을 보게 내려 쥔다(하늘로 세우지 않는다)
	var i_dir := 1.0
	var i_ang := 48.0
	var i_hand := Vector2(2.0, -14.0)
	if facing == "side":
		i_dir = -1.0 if facing_left else 1.0
		i_ang = 50.0
		i_hand = Vector2(-8.0 * i_dir, -15.0)
	elif facing == "up":
		# 뒷모습: 몸 뒤에 그리고, 허리 아래로 더 가파르게 내려 머리 옆으로 날이 나오지 않게 한다
		i_ang = 55.0
		i_hand = Vector2(1.0, -13.0)
	var i_rot := (PI if i_dir < 0.0 else 0.0) + deg_to_rad(i_ang) * i_dir
	var k := smoothstep(0.0, 1.0, _blend)
	var flip := a_flip if k > 0.5 else i_dir
	pivot.rotation = lerp_angle(i_rot, a_rot, k)
	pivot.position = i_hand.lerp(a_hand, k)
	pivot.position.y += spr.position.y          # 걸을 때 몸과 같이 오르내린다
	pivot.scale = Vector2(1, flip)
	# 위쪽을 겨누거나 등을 보이고 걸을 때는 무기를 몸 뒤에 그린다
	var want := 0 if ((k > 0.5 and aim.y < -0.35) or (k <= 0.5 and facing == "up")) else 1
	if pivot.get_index() != want:
		pivot.get_parent().move_child(pivot, want)      # 무기·몸은 Look(0.78배 그림 노드) 안에 있다
	var reach := 9.0 if Game.weapon_class == "bow" else 5.0
	weapon_spr.position.x = reach - _kick
	pivot.visible = not dead      # 대기·달리기·대시 모든 구간에서 무기를 앞발에 쥔다
	_weapon_rig(delta)
	if dead:
		return
	if _hurt_t > 0.0:
		spr.modulate = Color(1.0, 0.35, 0.3)
	elif _hurt_inv > 0.0:
		spr.modulate = Color(1, 1, 1, 0.35 if fmod(_hurt_inv, 0.12) < 0.06 else 0.9)     # 피격 무적: 깜빡임
	else:
		spr.modulate = Color(1, 1, 1, 0.75) if _invuln > 0.0 else Color.WHITE


## 활 시위·화살, 지팡이 마력 구슬. 무기 피벗(손) 안에 그려서 무기와 한 몸으로 움직인다(지연 보간 없음).
##   활: 쏜 직후 시위가 튕겨 풀리고(0) 다음 발까지 화살을 걸어 끝까지 당긴다(1). 당길수록 활대가 휘어 몸쪽으로 짧아진다. 쉴 때는 반쯤 당겨 둔다
##   지팡이: 끝 구슬이 늘 은은하게 빛나고, 다음 발을 모으는 동안 차오르며, 스킬 영창 중에는 크게 빛나며 룬 고리가 돈다
var bow_draw := 0.0
var bow_full := 0      # 끝까지 당긴 횟수(자가 검사용)
var bow_release := 0   # 쏘아 시위가 풀린 횟수
var staff_glow := 0.0
var _rig: Node2D
var _orb: Node2D
var _rig_t := 0.0
var _was_full := false
var _last_since := 99.0


func _weapon_rig(delta: float) -> void:
	_rig_t += delta
	if _rig == null:
		_rig = Node2D.new()
		_rig.draw.connect(_draw_rig)
		pivot.add_child(_rig)
		_orb = Node2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_orb.material = m
		_orb.draw.connect(_draw_orb)
		pivot.add_child(_orb)
	var cls := Game.weapon_class
	_rig.visible = cls == "bow"
	_orb.visible = cls == "staff"
	var iv := 0.5
	var b: Dictionary = Game.weapon()["basic_attack"]
	if b.get("tap", b).has("interval"):
		iv = maxf(0.05, float(b.get("tap", b)["interval"]) / _attack_speed())
	var charge := clampf(1.0 - _atk_cd / iv, 0.0, 1.0)
	var fired := _since_attack < _last_since
	if cls == "bow":
		var want := charge if _since_attack < 1.2 else 0.45
		if _since_attack < _last_since:
			bow_release += 1       # 방금 쐈다: 시위를 놓았다
			_was_full = false
		bow_draw = want
		if bow_draw >= 0.95 and not _was_full:
			_was_full = true
			bow_full += 1
		var bend := 1.0 - 0.1 * bow_draw      # 당기면 활대가 휘어 짧아진다
		weapon_spr.scale = Vector2(0.72, 0.72) * _weapon_grow * bend
		weapon_spr.position.x = 9.0 - _kick + 1.5 * bow_draw
		_rig.queue_redraw()
	elif cls == "staff":
		var casting := _skill_lock > 0.0
		staff_glow = 1.0 if casting or fired else (0.35 + 0.55 * charge if _since_attack < 1.2 else 0.3 + 0.1 * sin(_rig_t * 3.0))
		_orb.queue_redraw()


	_last_since = _since_attack


func _draw_rig() -> void:
	var bx := weapon_spr.position.x
	var h := 11.0 * weapon_spr.scale.x / 0.72
	var back := bx - 3.0
	var nock := Vector2(back - 1.0 - 9.0 * bow_draw, 0.0)
	var col := Color(0.95, 0.92, 0.82)
	_rig.draw_line(Vector2(back, -h), nock, col, 1.0)
	_rig.draw_line(Vector2(back, h), nock, col, 1.0)
	if bow_draw > 0.08:      # 걸어 둔 화살: 촉은 활 앞으로, 깃은 시위 쪽
		var tip := Vector2(bx + 8.0, 0.0)
		_rig.draw_line(nock, tip, Color(0.55, 0.38, 0.22), 1.5)
		_rig.draw_colored_polygon(PackedVector2Array([tip + Vector2(3, 0), tip + Vector2(-1, -2), tip + Vector2(-1, 2)]), Color(0.85, 0.88, 0.95))
		_rig.draw_line(nock + Vector2(1, 0), nock + Vector2(-2, -2), Color(0.95, 0.4, 0.3), 1.0)
		_rig.draw_line(nock + Vector2(1, 0), nock + Vector2(-2, 2), Color(0.95, 0.4, 0.3), 1.0)


func _draw_orb() -> void:
	var tip := Vector2(weapon_spr.position.x + 24.0 * weapon_spr.scale.x / 0.72, 0.0)
	var g := staff_glow
	var c := Game.element_color(Game.weapon_element) if Game.weapon_element != "" else Color(0.55, 0.7, 1.0)
	_orb.draw_circle(tip, 3.0 + 5.0 * g, Color(c.r, c.g, c.b, 0.18 + 0.25 * g))
	_orb.draw_circle(tip, 1.8 + 1.4 * g, Color(1.0 + c.r * g, 1.0 + c.g * g, 1.0 + c.b * g, 0.9))
	if g >= 0.99:      # 영창: 구슬 둘레를 도는 룬 고리
		for i in 3:
			var a := _rig_t * 6.0 + TAU * i / 3.0
			_orb.draw_circle(tip + Vector2(cos(a), sin(a)) * 8.0, 1.3, Color(1.4, 1.3, 1.8))
		_orb.draw_arc(tip, 8.0, 0.0, TAU, 20, Color(c.r * 1.3, c.g * 1.3, c.b * 1.3, 0.5), 1.0)


## 발밑 먼지 한 줌. 디딘 발 쪽으로 살짝 치우쳐 나온다
func _dust(left_foot: bool) -> void:
	var side := Vector2(-4.0 if left_foot else 4.0, 0.0) if facing != "side" else Vector2.ZERO
	_puff(global_position + side, 3, 1.0)


## 발밑 입자. 마을은 흙먼지, 1지역 회색 돌먼지, 2지역 붉은 불티(위로 오른다), 3지역 보라색 에테르 입자(천천히 떠오른다)
func _puff(at: Vector2, count: int, power: float) -> void:
	_biome_id()
	var color: Color = [Color(0.86, 0.8, 0.68, 0.75), Color(0.66, 0.67, 0.7, 0.8), Color(1.0, 0.42, 0.16, 0.95), Color(0.74, 0.5, 1.0, 0.9)][_biome]
	var rise: float = [5.0, 5.0, 16.0, 11.0][_biome]
	var life: float = [0.32, 0.34, 0.5, 0.6][_biome]
	for i in count:
		var d := Polygon2D.new()
		var r := randf_range(1.5, 2.6) if _biome < 2 else randf_range(0.9, 1.7)
		d.polygon = PackedVector2Array([Vector2(-r, 0), Vector2(0, -r), Vector2(r, 0), Vector2(0, r)])
		d.color = color.lightened(randf() * 0.25) if _biome >= 2 else color
		d.position = at + Vector2(randf_range(-3, 3), randf_range(-1, 2)) * power
		fx_root().add_child(d)
		var drift := -velocity.normalized() * randf_range(4, 9) * power + Vector2(randf_range(-4, 4) * power, -randf_range(0.5, 1.4) * rise)
		var tw := d.create_tween().set_parallel()
		tw.tween_property(d, "position", d.position + drift, life).set_ease(Tween.EASE_OUT)
		tw.tween_property(d, "scale", Vector2(2.0, 2.0) if _biome < 2 else Vector2(0.4, 0.4), life)
		tw.tween_property(d, "modulate:a", 0.0, life)
		tw.chain().tween_callback(d.queue_free)


## 모자·귀를 지금 몸 프레임에 맞춘다
func _place_hat() -> void:
	if _hat == null or not _hat.visible:
		return
	# 모자는 몸 자세(바운스·갸우뚱·스쿼시)가 정해진 뒤 같은 틱에 따라간다. 먼저 맞추면 한 틱 늦고, 기울기를 빼면 머리와 어긋난다
	# 고양이 머리 꼭대기(모자 자리): 프레임마다 머리가 옮겨 간 만큼(CatHero 메타, 왼쪽을 보면 x 반전)
	var fwd := -1.0 if spr.flip_h else 1.0
	var off := CatHero.head_offset(_frame_key)
	var head := Vector2(off.x * fwd, -37.0 + off.y)
	var lean := 0.21 * fwd if _dash_t > 0.0 else 0.0
	_hat.position = spr.position + (head * spr.scale).rotated(spr.rotation)
	_hat.rotation = spr.rotation + lean
	_hat.flip_h = spr.flip_h
	_hat.scale = spr.scale
	# 귀는 모자 위로: 몸 그림과 같은 프레임·같은 자리
	_ears.texture = CatHero.ears(Game.gender)[_frame_set][_frame_idx]
	_ears.position = spr.position
	_ears.offset = spr.offset
	_ears.rotation = spr.rotation
	_ears.scale = spr.scale
	_ears.flip_h = spr.flip_h


func _start_squash() -> void:
	_stop_squash()
	_squash = create_tween().set_loops()
	_squash.tween_property(spr, "scale", Vector2(1.1, 0.88), 0.11).set_trans(Tween.TRANS_SINE)
	_squash.tween_property(spr, "scale", Vector2(0.92, 1.1), 0.11).set_trans(Tween.TRANS_SINE)


func _stop_squash() -> void:
	if _squash != null and _squash.is_valid():
		_squash.kill()
	_squash = create_tween()
	_squash.tween_property(spr, "scale", Vector2.ONE, 0.08)


# ---------------------------------------------------------------- 대시
func _dash(input: Vector2) -> void:
	if dash_cd > 0.0 or _dash_t > 0.0:
		return
	var d: Dictionary = Game.combat["player_base"]["dash"]
	_cancel_attack()
	_dash_dir = input.normalized() if input != Vector2.ZERO else aim
	_dash_real = true
	_stretch(Vector2(1.35, 0.7) if absf(_dash_dir.x) >= absf(_dash_dir.y) else Vector2(0.7, 1.35))     # 가는 방향으로 길게 늘어난다
	_puff(global_position, 9, 2.2)
	_dash_t = float(d["duration"])
	_dash_speed = float(d["distance"]) / float(d["duration"])
	_invuln = float(d["invulnerable"])
	dash_cd = float(d["cooldown"]) * maxf(0.3, 1.0 + Game.bless("dash_cooldown") + _pas("dash_cooldown"))
	_post_dash = 1.5
	_ghost_t = 0.0
	Sfx.play("dash")
	# 기세의 촉매: 대시할 때마다 스킬 재사용 대기시간 단축
	if skill_charges < Game.skill_max_charges():
		skill_cd += Game.cat("skill_cooldown_on_dash")


## 대시 캔슬: 공격 후딜레이를 끊는다. 아직 판정 전이던 공격은 취소된다(스킬 시전 중에는 휘두르기를 건드리지 않는다)
func _cancel_attack() -> void:
	if _atk_cd > 0.0:
		Game.test("dash_cancel", "남은 후딜레이 %.2f초" % _atk_cd)
	_atk_id += 1
	_atk_cd = 0.0
	_pose_t = 0.0
	_push_t = 0.0
	if _skill_lock <= 0.0:
		if _swing_tw != null and _swing_tw.is_valid():
			_swing_tw.kill()
		_swing = _rest()
		_weapon_grow = 1.0
		_engaged = false


func _stretch(s: Vector2) -> void:
	if _squash != null and _squash.is_valid():
		_squash.kill()
	if _dash_tw != null and _dash_tw.is_valid():
		_dash_tw.kill()
	spr.scale = s


## 짧은 탄성: s로 눌렸다가 탄성 있게 돌아온다(스윙·시전)
func bounce(s: Vector2, time := 0.3) -> void:
	_stretch(s)
	_dash_tw = create_tween()
	_dash_tw.tween_property(spr, "scale", Vector2.ONE, time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_moving = false


## 대시가 끝난 순간: 반동으로 눌렸다가 탄성으로 돌아오고, 0.4초 동안 대시 강타를 낼 수 있다
func _dash_end() -> void:
	if not _dash_real:
		return
	_dash_real = false
	_strike_t = float(Game.combat["player_base"]["dash"]["strike_window"])
	_stretch(Vector2(0.85, 1.15) if absf(_dash_dir.x) >= absf(_dash_dir.y) else Vector2(1.15, 0.85))
	_dash_tw = create_tween()
	_dash_tw.tween_property(spr, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_moving = false          # 한 장짜리 갑옷의 걷기 스쿼시가 다시 시작되게
	_puff(global_position, 6, 1.6)


func _lunge(dir: Vector2, distance: float, time: float, invuln := 0.0) -> void:
	_dash_real = false
	_dash_dir = dir
	_dash_t = time
	_dash_speed = distance / maxf(time, 0.01)
	_invuln = maxf(_invuln, invuln)
	_ghost_t = 0.0


func _ghost(color := Color(0.45, 0.85, 1.0), dur := 0.26) -> void:
	var vs := visual_scale()
	CombatFx.spawn(fx_root(), "ghost", {"pos": global_position + Vector2(0, -19) * vs, "texture": spr.texture, "flip": spr.flip_h,
		"color": color, "dur": dur, "z": 0, "scale": vs})
	if Game.bless("dash_flame") > 0.0:
		_flames.append({"pos": global_position, "t": 2.5, "tick": 0.0})
		CombatFx.spawn(fx_root(), "zone", {"pos": global_position, "radius": 16.0, "color": Color(1.0, 0.45, 0.15), "dur": 2.5, "z": -1})


# ---------------------------------------------------------------- 공통: 대상 찾기·피해
func _enemies() -> Array:
	return get_tree().get_nodes_in_group("enemies")


func _nearest_enemy(from: Vector2, max_dist: float, skip: Array = []) -> EnemyBase:
	var best: EnemyBase = null
	var best_d := max_dist
	for e in _enemies():
		if skip.has(e):
			continue
		var d: float = e.center().distance_to(from) - e.hit_radius
		if d < best_d:
			best_d = d
			best = e
	return best


func _in_circle(pos: Vector2, radius: float) -> Array:
	var out: Array = []
	for e in _enemies():
		if e.center().distance_to(pos) <= radius + e.hit_radius:
			out.append(e)
	return out


func _in_arc(pos: Vector2, dir: Vector2, radius: float, arc_deg: float) -> Array:
	var out: Array = []
	for e in _in_circle(pos, radius):
		var to: Vector2 = e.center() - pos
		# 붙어 있는 적은 각도와 상관없이 맞는다
		if arc_deg >= 360.0 or to.length() <= e.hit_radius + 4.0 or absf(dir.angle_to(to)) <= deg_to_rad(arc_deg) * 0.5 + 0.2:
			out.append(e)
	return out


func _in_line(pos: Vector2, dir: Vector2, length: float, width: float) -> Array:
	var out: Array = []
	for e in _enemies():
		var to: Vector2 = e.center() - pos
		var along := to.dot(dir)
		if along >= -e.hit_radius and along <= length + e.hit_radius and absf(to.dot(dir.orthogonal())) <= width * 0.5 + e.hit_radius:
			out.append(e)
	return out


func _area() -> float:
	return (1.0 + Game.cat("area") + Game.adv("area")) * float(Game.weapon_aura().get("size", 1.0))      # 강화 오라(+7/+9/+11)가 붙으면 베기·검기·폭발이 커진다


## 적 하나에게 피해를 준다. kind: basic | skill
func _deal(e: EnemyBase, mult: float, kind: String, opts: Dictionary = {}) -> void:
	if not is_instance_valid(e):
		return
	var attack := Game.attack()
	var crit: bool = opts.get("crit", false) or randf() < Game.crit_chance() + _pas("crit_chance")
	if kind == "basic" and _next_crit:
		crit = true
		_next_crit = false
	var dmg := attack * mult * randf_range(0.93, 1.07)
	if crit:
		dmg *= Game.crit_mult() + _pas("crit_mult")
	if kind == "skill":
		dmg *= (1.0 + Game.cat("skill_damage")) * _skill_mult * (1.0 + Game.stat("skill_damage"))
	# 이번 판의 축복
	var bonus := 1.0 + Game.bless("damage_mult")
	if not e.is_dummy and e.hp_ratio() >= 0.999:
		bonus += Game.bless("full_hp_damage")
	if _post_dash > 0.0 and Game.bless("post_dash_damage") > 0.0:
		bonus += Game.bless("post_dash_damage")
		_post_dash = 0.0
	if e.has_status("frozen"):
		bonus += Game.bless("frozen_damage")
	if e.is_elite or e.is_boss:
		bonus += Game.bless("elite_boss_damage")
	if hp <= Game.max_hp() * 0.3:
		bonus += Game.bless("low_hp_damage")
	if opts.get("finisher", false):
		bonus += Game.bless("combo_finisher_damage")
	dmg *= bonus
	if opts.get("pierce", false):      # 호크아이: 관통 타격 추가 피해
		dmg *= 1.0 + Game.adv("pierce_damage")
	var mod := Game.modifier()
	if kind == "basic" and e.has_status("curse") and mod.get("on_basic", {}).has("damage_vs_cursed"):
		dmg *= 1.0 + float(mod["on_basic"]["damage_vs_cursed"])
	if opts.has("execute_below") and not e.is_dummy and e.hp_ratio() <= float(opts["execute_below"]):
		dmg *= float(opts.get("execute_mult", 2.0))
	e.take_hit(dmg, {"crit": crit, "dir": e.center() - center(), "big": opts.get("awakened", false)})
	var killed: bool = kind == "skill" and not e.is_dummy and e.hp <= 0.0
	if Game.gear("lifesteal") > 0.0 and not e.is_dummy:
		heal(dmg * Game.gear("lifesteal"), false)
	# 가산 혼합 다층 타격: 기본 근접은 초승달 베기 여러 겹 + 파편, 큰 타격은 순백 코어·별빛·불티까지
	var ecol := _weapon_color()
	var fin: bool = opts.get("finisher", false)
	var heavy: bool = crit or fin or (kind == "skill" and float(opts.get("shake", 3.0)) >= 2.0)
	if kind == "basic" and _melee_class():
		CombatFx.crescents(fx_root(), e.center(), (e.center() - center()).angle(), ecol, heavy)
	else:
		CombatFx.spawn(fx_root(), "burst", {"pos": e.center(), "radius": 16.0 if crit else 11.0, "count": 8 if crit else 5,
			"color": Color(1.3, 1.15, 0.8), "dur": 0.16, "spin": randf() * TAU})
	if heavy:
		CombatFx.impact(fx_root(), e.center(), ecol, 14.0 if crit else 11.0, 3 if crit else 2, 10 if crit else 0)
	# 타격감: 화면 흔들림과 역경직(0.035초)은 콤보 막타·치명타·우클릭 기술 적중에만(기본 공격 1·2타·헛스윙은 화면이 가만히 있다)
	var camc: Dictionary = Game.combat["player_base"]["camera"]
	_impact_hit = true
	if heavy:
		_impact_stop = maxf(_impact_stop, float(camc["hitstop"]["awakened" if opts.get("awakened", false) else ("skill" if kind == "skill" else ("crit" if crit else "finisher"))]))
	if kind == "skill" and float(opts.get("shake", 3.0)) >= 2.0:      # 장판 틱·궤도 구체처럼 잘게 여러 번 맞는 것은 흔들지 않는다
		_impact = maxf(_impact, float(camc["skill"]))
	if kind == "basic" and fin:
		_impact = maxf(_impact, float(camc["finisher"]))
	if crit:
		_impact = maxf(_impact, float(camc["crit"]))
	_impact_crit = _impact_crit or crit
	# 대검: 콤보 막타가 적중하면 최대 체력의 일부를 회복한다(한 번 휘두를 때 한 번만, 허수아비 제외)
	if kind == "basic" and opts.get("finisher", false) and _pas("finisher_heal") > 0.0 and _fin_heal_cd <= 0.0 and not e.is_dummy:
		_fin_heal_cd = 0.3
		heal(Game.max_hp() * _pas("finisher_heal"), false)
		Game.test("finisher_heal", "체력 %.0f" % hp)
	# 근접 무기: 콤보 막타를 맞히거나 적을 처치하면 대시를 바로 다시 쓸 수 있다
	if _melee_class() and dash_cd > 0.0 and kind == "basic" and opts.get("finisher", false):
		dash_cd = 0.0
		Game.test("dash_reset", "막타")
		CombatFx.spawn(fx_root(), "ring", {"pos": global_position, "r0": 4, "r1": 16, "color": Color(0.6, 0.9, 1.0), "dur": 0.18, "width": 2.0})
	_react(e, kind, attack)
	if kind == "basic" and is_instance_valid(e):
		if _pas("stagger") > 0.0 and e.has_method("stagger"):
			e.stagger(_pas("stagger"), (e.center() - center()).normalized() * _pas("knockback"))
		if _pas("hit_stun") > 0.0 and not opts.has("stun"):
			e.stun(_pas("hit_stun"))
		if _pas("shield_on_hit_ratio") > 0.0 and _shield_atk != _atk_id:
			_shield_atk = _atk_id
			shield = minf(Game.max_hp() * _pas("shield_cap_ratio"), shield + Game.max_hp() * _pas("shield_on_hit_ratio"))
			Game.test("hammer_shield", "보호막 %.1f" % shield)
	if opts.has("stun"):
		e.say("기절", Color(1, 0.95, 0.5))
		e.stun(float(opts["stun"]))

	# 무기 원소: 맞을 때마다 상태이상 축적 (지팡이는 2배)
	if Game.weapon_element != "":
		var stacks := int(Game.combat["element_rules"]["buildup_per_hit"])
		stacks = int(stacks * float(Game.weapon().get("passive", {}).get("element_buildup_mult", 1.0)))
		var o: Dictionary = {"duration_mult": 1.0 + Game.bless("status_duration"), "extra_stacks": int(Game.bless("poison_max_stacks")),
			"echo_mult": 1.0 + Game.bless("echo_ratio") / 0.3}
		stacks = int(ceil(stacks * (1.0 + Game.bless("buildup"))))
		if mod.get("element", "") == Game.weapon_element:
			stacks = int(ceil(stacks * 1.5))     # 부여 룬과 같은 원소면 축적 +50%
		e.apply_status(Game.combat["elements"][Game.weapon_element]["status"], stacks, attack, o)
	_apply_modifier(e, kind, dmg, attack)
	if not opts.get("no_proc", false):      # 다단 후속타·잔류 장판은 벼락·유성·연쇄 폭발을 다시 일으키지 않는다
		try_proc(e)
		if killed:
			chain_blast(e.center(), 0)
	# 연쇄 번개 축복: 기본 공격 4타마다 주변 적 3명에게 튄다
	if kind == "basic" and Game.bless("chain_lightning") > 0.0:
		_chain_n += 1
		if _chain_n % 4 == 0:
			var from := e
			var hit: Array = [e]
			for i in 3:
				var next := _nearest_enemy(from.center(), 110.0, hit)
				if next == null:
					break
				CombatFx.spawn(fx_root(), "bolt", {"pos": from.center(), "to": next.center(), "color": Color(1.0, 0.95, 0.4), "dur": 0.2})
				next.take_hit(attack * Game.bless("chain_lightning"), {"color": Color(1.0, 0.95, 0.4), "text": "번개"})
				hit.append(next)
				from = next
			if hit.size() == 1:
				CombatFx.spawn(fx_root(), "bolt", {"pos": e.center() + Vector2(0, -36), "to": e.center(), "color": Color(1.0, 0.95, 0.4), "dur": 0.2})
				e.take_hit(attack * Game.bless("chain_lightning"), {"color": Color(1.0, 0.95, 0.4), "text": "번개"})
			Sfx.play("zap", 1.1, 0.08)


# ---------------------------------------------------------------- 타격 시 발동 마법 · 스킬 처치 연쇄 폭발
## 벼락·유성을 낼 수 있는 무기인가: 전설·신화·고유 무기, 또는 강화 +7 이상
func proc_ready() -> bool:
	var pc: Dictionary = Game.combat["gear"]["on_hit_proc"]
	var it := Game.item(int(Game.equipped.get("weapon", -1)))
	return pc["grades"].has(Game.weapon_grade) or String(it.get("unique", "")) != "" or Game.weapon_enhance >= int(pc["min_enhance"])


## 적중할 때 18% 확률(내부 쿨타임 0.45초)로 천둥 벼락 또는 소형 화염 유성. 터뜨린 종류("" = 안 터짐)
func try_proc(e: EnemyBase, force := "") -> String:
	var pc: Dictionary = Game.combat["gear"]["on_hit_proc"]
	if Game.dev.has("noproc") or not is_instance_valid(e) or (force == "" and (_proc_cd > 0.0 or not proc_ready() or randf() >= float(pc["chance"]))):
		return ""
	_proc_cd = float(pc["icd"])
	procs += 1
	var at := e.center()
	var kind := force if force != "" else ("bolt" if randf() < 0.5 else "meteor")
	Game.test("on_hit_proc", kind)
	if kind == "bolt":
		var sky := at + Vector2(randf_range(-24.0, 24.0), -170.0)
		CombatFx.spawn(fx_root(), "bolt", {"pos": sky, "to": at, "color": Color(0.7, 0.9, 1.4), "dur": 0.24, "z": 14})
		CombatFx.spawn(fx_root(), "bolt", {"pos": sky + Vector2(6, 0), "to": at, "color": Color(1.5, 1.5, 1.5), "dur": 0.16, "z": 14})
		Sfx.play("zap", 0.8, 0.05)
		proc_blast(at, Color(0.55, 0.85, 1.0), "벼락")
	else:
		var delay := float(pc["meteor_delay"])
		AdvanceFx.meteor(fx_root(), at, Color(1.0, 0.5, 0.2), delay)
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if is_inside_tree() and can_process():
				Sfx.play("boom", 1.4, 0.05)
				proc_blast(at, Color(1.0, 0.5, 0.2), "유성"))
	return kind


## 반경 75px 적에게 무기 공격력 × 0.85. 준 피해 합계
func proc_blast(at: Vector2, color: Color, label: String) -> float:
	var pc: Dictionary = Game.combat["gear"]["on_hit_proc"]
	var r := float(pc["radius"])
	CombatFx.impact(fx_root(), at, color, 16.0, 4, 12, r)
	var total := 0.0
	for o in _in_circle(at, r):
		total += o.take_hit(Game.attack() * float(pc["damage"]) * randf_range(0.95, 1.05), {"color": color.lerp(Color.WHITE, 0.3), "text": label})
	return total


## 우클릭 기술로 적을 쓰러뜨린 자리에서 반경 95px 충격파. 충격파로 쓰러진 적도 다시 터진다(최대 3단계)
func chain_blast(at: Vector2, depth: int) -> void:
	var cc: Dictionary = Game.combat["player_base"]["skill_kill_chain"]
	if depth >= int(cc["max_depth"]) or not is_inside_tree() or not can_process():
		return
	chains += 1
	Game.test("chain_blast", "단계 %d" % depth)
	var r := float(cc["radius"])
	var col := Color(1.0, 0.75, 0.3)
	CombatFx.impact(fx_root(), at, col, 12.0, 3, 8, r)
	Sfx.play("boom", 1.25 + 0.1 * depth, 0.04)
	if _callout_t <= 0.0:
		_callout_t = 0.5
		CombatFx.callout(fx_root(), at + Vector2(0, -36), "연쇄 폭발!", Color(1.0, 0.85, 0.35))
	var next: Array = []
	for o in _in_circle(at, r):
		o.take_hit(Game.attack() * float(cc["damage"]), {"color": col, "text": "연쇄"})
		if not o.is_dummy and o.hp <= 0.0:
			next.append(o.center())
	for p in next:
		get_tree().create_timer(float(cc["delay"])).timeout.connect(chain_blast.bind(p, depth + 1))


## 원소 화학 반응. 이미 걸려 있던 상태이상에 맞는 공격이 들어오면 터진다(이번 타격이 거는 상태이상은 다음 타격부터).
##   쇄빙: 빙결 + 전투 해머 또는 번개 속성 → 빙결 해제, 최대 체력 비례 피해
##   맹독 폭발: 중독 + 화염 속성 → 중독 중첩을 터뜨려 주변에 광역 피해
func _react(e: EnemyBase, kind: String, attack: float, force: Array = []) -> void:
	if not is_instance_valid(e) or (not e.is_dummy and e.hp <= 0.0):
		return
	var elems: Array = [Game.weapon_element]
	var mod := Game.modifier()
	if mod.get("element") != null and not mod.get("on_" + kind, {}).is_empty():
		elems.append(mod["element"])
	elems.append_array(force)
	var rules: Dictionary = Game.combat["element_rules"]
	if e.has_status("frozen") and (Game.weapon_class == "hammer" or elems.has("lightning")):
		var r: Dictionary = rules["shatter"]
		e.statuses.erase("frozen")
		var extra := minf(e.max_hp * float(r["boss_max_hp_ratio" if (e.is_boss or e.is_elite) else "max_hp_ratio"]), attack * float(r["cap_attack_mult"]))
		var ice := Color(0.55, 0.85, 1.0)
		CombatFx.shards(fx_root(), e.center(), [ice, Color.WHITE, Color(0.75, 0.93, 1.0)], 14, 1.25)
		CombatFx.spawn(fx_root(), "ring", {"pos": e.center(), "r0": 6, "r1": 40, "color": ice, "dur": 0.3, "width": 4.0})
		Sfx.play("freeze", 1.5)
		Game.add_shake(4.5)
		e.say("쇄빙!", Color(1.0, 0.9, 0.3))
		e.take_hit(extra, {"color": ice, "text": "쇄빙"})
		Game.test("combo_shatter", "%s 추가 피해 %.0f" % [e.display_name, extra])
	if is_instance_valid(e) and e.has_status("poison") and elems.has("fire"):
		var t: Dictionary = rules["toxic_blast"]
		var stacks := int(e.statuses["poison"]["stacks"])
		e.statuses.erase("poison")
		var radius := float(t["radius"]) * _area()
		var dmg := attack * float(t["damage_per_stack"]) * stacks
		var green := Color(0.55, 0.95, 0.3)
		var orange := Color(1.0, 0.5, 0.15)
		CombatFx.spawn(fx_root(), "ring", {"pos": e.center(), "r0": 8, "r1": radius, "color": green, "dur": 0.34, "width": 5.0})
		CombatFx.spawn(fx_root(), "ring", {"pos": e.center(), "r0": 4, "r1": radius * 0.7, "color": orange, "dur": 0.26, "width": 3.0})
		CombatFx.shards(fx_root(), e.center(), [green, orange, Color(0.8, 1.0, 0.4)], 12, 1.4)
		Sfx.play("boom", 1.1)
		Game.add_shake(5.0)
		e.say("맹독 폭발!", green)
		var n := 0
		for o in _in_circle(e.center(), radius):
			n += 1
			o.take_hit(dmg, {"color": orange, "text": "맹독 폭발"})
			if o != e and is_instance_valid(o):
				o.apply_status("burn", 1, attack)
		Game.test("combo_toxic", "%s 중독 %d중첩 → 피해 %.0f, %d명" % [e.display_name, stacks, dmg, n])


## --swingtest : 좌클릭 단발 1회, 이어서 연속 3타를 넣고 자세 값을 기록한다(끝나면 대기 자세 _blend 0 이어야 한다)
func _swing_test() -> void:
	await _wait(1.0)
	aim = Vector2.RIGHT
	_basic()
	for t in [0.05, 0.12, 0.2, 0.3, 0.5]:
		await _wait(t - (0.0 if t == 0.05 else [0.05, 0.12, 0.2, 0.3][[0.12, 0.2, 0.3, 0.5].find(t)]))
		Game.test("swing_pose", "단발 +%.2f초 blend %.2f 각도 %.0f 손 (%.1f, %.1f) 칼자루 (%.1f, %.1f)" % [t, _blend, rad_to_deg(pivot.rotation), pivot.position.x, pivot.position.y, weapon_spr.global_position.x - pivot.global_position.x, weapon_spr.global_position.y - pivot.global_position.y])
	await _wait(1.0)
	_combo = 0
	for i in 3:
		while _atk_cd > 0.0:
			await get_tree().physics_frame
		_basic()
		await _wait(0.1)
		Game.test("swing_pose", "연속 %d타 +0.10초 blend %.2f 각도 %.0f" % [i + 1, _blend, rad_to_deg(pivot.rotation)])
		await _wait(0.2)
		Game.test("swing_pose", "연속 %d타 +0.30초 blend %.2f 각도 %.0f" % [i + 1, _blend, rad_to_deg(pivot.rotation)])
	await _wait(0.5)
	Game.test("swing_pose", "끝 blend %.2f 각도 %.0f engaged %s" % [_blend, rad_to_deg(pivot.rotation), _engaged])


## --combotest : 가장 가까운 적에게 빙결→번개, 중독→화염을 차례로 넣어 두 반응을 눈으로 확인한다
func _combo_test() -> void:
	await _wait(1.2)
	var e := _nearest_enemy(center(), 400.0)
	if e == null:
		return
	e.statuses["frozen"] = {"t": 5.0, "stacks": 1}
	await _wait(0.5)
	_react(e, "basic", Game.attack(), ["lightning"])
	await _wait(1.0)
	if is_instance_valid(e):
		e.apply_status("poison", 3, Game.attack())
		await _wait(0.5)
		_react(e, "basic", Game.attack(), ["fire"])


## 소품 부수기: 원 안의 파괴 가능한 소품
func _smash_circle(pos: Vector2, radius: float) -> void:
	for b in get_tree().get_nodes_in_group("breakables"):
		if b.center().distance_to(pos) <= radius + b.radius:
			b.smash()


## 슬롯 2 부여 룬: 기본 공격(on_basic)과 스킬(on_skill)에 공통으로 얹힌다
func _apply_modifier(e: EnemyBase, kind: String, dmg: float, attack: float) -> void:
	var mod := Game.modifier()
	if mod.is_empty():
		return
	var on: Dictionary = mod.get("on_" + kind, {})
	if on.is_empty():
		return
	if kind == "basic":
		_basic_hits += 1
		if on.has("every_n_hits") and _basic_hits % int(on["every_n_hits"]) != 0:
			return
		if on.has("chance") and randf() > float(on["chance"]) + Game.bless("proc_chance"):
			return
	else:
		# 여러 번 때리는 스킬도 적 하나당 시전 1번만
		if _skill_seen.has(e.get_instance_id()):
			return
		_skill_seen[e.get_instance_id()] = true
	var color := Game.element_color(mod.get("element", "")) if mod.get("element") != null else Color(0.6, 1.0, 0.8)
	# 무기 원소와 다른 원소면 룬 쪽 상태이상은 지속시간 절반
	var o := {"duration_mult": 0.5} if (Game.weapon_element != "" and mod.get("element") != null and mod["element"] != Game.weapon_element) else {}
	if on.has("apply"):
		e.apply_status(on["apply"], int(on.get("stacks", 1)), attack, o)
	if on.has("slow"):
		e.apply_status("slow", 1, attack, {"duration": float(on.get("duration", 2.0))})
		e.say("감속", color)
	if on.has("explosion_damage"):
		var r := float(on["radius"]) * _area()
		CombatFx.spawn(fx_root(), "ring", {"pos": e.center(), "r0": 6, "r1": r, "color": color, "dur": 0.3, "width": 4.0})
		Sfx.play("boom", 1.2, 0.08)
		for other in _in_circle(e.center(), r):
			other.take_hit(attack * float(on["explosion_damage"]), {"color": color, "text": "폭발"})
	if on.has("chain_targets"):
		var from := e
		var hit: Array = [e]
		for i in int(on["chain_targets"]) + int(Game.bless("chain_targets")):
			var next := _nearest_enemy(from.center(), float(on.get("chain_range", 90.0)), hit)
			if next == null:
				break
			CombatFx.spawn(fx_root(), "bolt", {"pos": from.center(), "to": next.center(), "color": color, "dur": 0.18})
			next.take_hit(attack * float(on["chain_damage"]), {"color": color, "text": "전이"})
			hit.append(next)
			from = next
		if hit.size() == 1:
			CombatFx.spawn(fx_root(), "bolt", {"pos": e.center() + Vector2(0, -34), "to": e.center(), "color": color, "dur": 0.18})
		Sfx.play("zap", 1.0, 0.08)
	if on.has("shield_max_hp_ratio"):
		var cap := Game.max_hp() * float(mod.get("on_skill", {}).get("max_shield_ratio", 0.2))
		var gain := Game.max_hp() * float(on["shield_max_hp_ratio"])
		shield = minf(cap, shield + gain)
		Game.test("shield_gain", "보호막 %.1f (상한 %.1f)" % [shield, cap])
		_say("+보호막 %d" % int(gain), Color(0.5, 0.9, 1.0))
	if on.has("leech_ratio"):
		var before := hp
		heal(dmg * float(on["leech_ratio"]))
		Game.test("leech_heal", "피해 %.1f → 회복 %.1f (체력 %.1f → %.1f)" % [dmg, hp - before, before, hp])


func _say(text: String, color: Color) -> void:
	var l := Game.label(text, 12, color)
	l.size = Vector2(120, 14)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = global_position + Vector2(-60, -50)
	l.z_index = 42
	fx_root().add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 14, 0.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.35)
	tw.tween_callback(l.queue_free)


func _wait(seconds: float) -> Signal:
	return get_tree().create_timer(maxf(seconds, 0.001)).timeout


func _weapon_color() -> Color:
	return Game.element_color(Game.weapon_element) if Game.weapon_element != "" else Color(0.9, 0.95, 1.0)


const WALK_TILT := 3.0        # 정면·뒷면 걷기 갸우뚱 각도(도). 7도는 촐싹대 보여서 낮췄다
const REST := 115.0           # 대기 자세: 조준각에서 이만큼 뒤로 젖혀 어깨 뒤에 쥔다


## 지금 든 무기의 고유 특성 값(combat_build_master.json의 passive)
func _pas(key: String, default := 0.0) -> float:
	return float(Game.weapon().get("passive", {}).get(key, default))


## 화살·마나 회복 속도 배율: 무기 강화 +1마다 6%, 장비 옵션(회복 속도)만큼 더 빨라진다
func _regen_mult() -> float:
	return 1.0 + float(_resource().get("regen_per_enhance", 0.0)) * Game.weapon_enhance + Game.gear("regen") + Game.adv("mana_regen") + Game.stat("regen")


## 자원 최대치. 마나는 지혜 스탯만큼 늘어난다(화살통 칸 수는 그대로)
func _res_max() -> float:
	var rs := _resource()
	if rs.is_empty():
		return 0.0
	return float(rs["max"]) + (Game.stat("max_mana") if rs.get("kind", "") == "mana" else 0.0)


## 무기 자원 정의(활: 화살통, 지팡이: 마나). 없으면 빈 Dictionary
func _resource() -> Dictionary:
	return Game.weapon().get("passive", {}).get("resource", {})


## 자원을 쓴다. 모자라면 false(쏘지 못한다). 쏘면 잠깐 느려진다
func _spend(cost: float) -> bool:
	if cost > 0.0 and not Game.buff("frenzy"):      # 광폭화의 신단: 화살·마나 무제한
		if res < cost:
			if _deny_t <= 0.0:
				_deny_t = 0.5
				Sfx.play("deny", 1.0, 0.2)
				_say("%s 부족" % _resource().get("name", "자원"), Color(0.75, 0.8, 0.9))
				Game.test("resource_empty", Game.weapon_class)
			return false
		res -= cost
	if _pas("fire_slow") > 0.0:
		_fire_t = _pas("fire_slow_time", 0.45)
	return true


## 화면 왼쪽 아래에 남은 화살(아이콘)·마나(막대)를 작게 그린다
class ResourceHud extends Node2D:
	var player: Node
	func _process(_delta: float) -> void:
		queue_redraw()
	func _draw() -> void:
		if player == null or not is_instance_valid(player):
			return
		var rs: Dictionary = player._resource()
		if rs.is_empty():
			return
		var line := Color(0.05, 0.05, 0.08, 0.9)
		if rs["kind"] == "ammo":
			for i in int(rs["max"]):
				var x := i * 9.0
				var on: bool = i < int(player.res)
				var c := Color(0.93, 0.86, 0.6) if on else Color(0.3, 0.3, 0.34, 0.8)
				draw_rect(Rect2(x - 1, -1, 7, 14), line)
				draw_colored_polygon(PackedVector2Array([Vector2(x + 2.5, 0), Vector2(x + 5, 4), Vector2(x, 4)]), c)      # 화살촉
				draw_rect(Rect2(x + 2, 4, 1, 6), c)                                                              # 화살대
				draw_rect(Rect2(x + 0.5, 9, 4, 2), Color(0.55, 0.75, 0.5) if on else c)                           # 깃
		else:
			var k := clampf(player.res / player._res_max(), 0.0, 1.0)
			draw_rect(Rect2(-1, 2, 66, 8), line)
			draw_rect(Rect2(0, 3, 64, 6), Color(0.14, 0.16, 0.26))
			draw_rect(Rect2(0, 3, 64.0 * k, 6), Color(0.35, 0.65, 1.0))
			draw_rect(Rect2(0, 3, 64.0 * k, 2), Color(0.7, 0.88, 1.0))


func _build_resource_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var hud := ResourceHud.new()
	hud.player = self
	hud.position = Vector2(8, 272)
	layer.add_child(hud)


func _melee_class() -> bool:
	return Game.weapon()["basic_attack"]["type"] == "melee_arc"


## 지금 무기가 쉬는 각도(조준 기준). 활·지팡이는 앞으로 겨눈다
func _rest() -> float:
	return -deg_to_rad(REST) if _melee_class() else 0.0


func _new_swing() -> Tween:
	if _swing_tw != null and _swing_tw.is_valid():
		_swing_tw.kill()
	_swing_tw = create_tween()
	return _swing_tw


## 스킬용 휘두르기: 부채꼴을 가르고 대기 자세로 돌아간다
func _swing_anim(arc_deg: float, time: float) -> void:
	_swing_dir = -_swing_dir
	var half := deg_to_rad(minf(arc_deg, 200.0)) * 0.5
	_swing = -half * _swing_dir
	var tw := _new_swing()
	tw.tween_property(self, "_swing", half * _swing_dir, maxf(time, 0.05)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "_swing", _rest(), 0.14)


## 기본 공격 한 번 = 완결된 한 번의 휘두르기: 준비 → 전체 궤적 베기 → 곧바로 대기 자세 복귀(합쳐서 약 0.23초).
## style: "down" 위에서 아래 대각선 / "up" 아래에서 위 역방향 / "wide" 넓은 가로 베기 / "slam" 머리 위에서 내려찍기(해머 막타)
## total은 한 사이클 길이. 다음 공격이 더 빨리 나올 수 있는 무기(쌍단검)는 그만큼 줄여서 넘긴다. 반환값: 베기 한가운데까지 걸리는 시간(판정 시점)
func _combo_swing(style: String, radius: float, total: float) -> float:
	var from := -100.0
	var to := 80.0
	match style:
		"up":
			from = 100.0
			to = -80.0
		"wide":
			from = -125.0
			to = 115.0
		"slam":
			from = -140.0
			to = 30.0
	var f := deg_to_rad(from)
	var t := deg_to_rad(to)
	var ready := total * 0.17          # 준비(공격 자세로 들어 올림)
	var sweep := total * 0.44          # 베기
	var hold := total * 0.13           # 끝 자세 팔로스루. 남은 시간(약 0.06초)에 대기 자세로 돌아간다
	var big := style == "wide" or style == "slam"
	_swing_dir = 1.0 if to > from else -1.0
	_swing = f
	_engaged = true
	_weapon_grow = 1.2 if big else 1.0
	var tw := _new_swing()
	tw.tween_interval(ready)
	tw.tween_callback(_slash.bind(f, t, radius * (1.1 if big else 1.0), sweep))
	tw.tween_property(self, "_swing", t, sweep).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_callback(func() -> void:
		_engaged = false
		_weapon_grow = 1.0)
	return ready + sweep * 0.4


## 초승달 베기 궤적: 무기 끝을 따라 휩쓸고 0.15초 잔상으로 남는다. a0·a1은 조준 기준 각도(_swing과 같은 좌표)
func _slash(a0: float, a1: float, radius: float, sweep_time: float) -> void:
	var flip := -1.0 if aim.x < 0.0 else 1.0
	var base := aim.angle()
	var color := _weapon_color()
	var n := 20
	var poly := Polygon2D.new()
	poly.z_index = 10
	poly.position = center()
	var quads: Array = []
	for i in n:
		quads.append(PackedInt32Array([i, i + 1, 2 * n + 1 - i - 1, 2 * n + 1 - i]))
	fx_root().add_child(poly)
	var shape := func(k: float) -> void:
		# k: 0→1 로 궤적이 자라난다. 꼬리는 옅고 머리(칼끝 쪽)는 밝다. 가운데가 두껍고 양 끝이 가는 초승달
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var inner := PackedVector2Array()
		var inner_c := PackedColorArray()
		for i in n + 1:
			var t := float(i) / n
			var ang := base + lerpf(a0, lerpf(a0, a1, k), t) * flip
			pts.append(Vector2.from_angle(ang) * radius)
			cols.append(Color(1, 1, 1, minf(1.0, 0.25 + 1.2 * t)))
			inner.append(Vector2.from_angle(ang) * radius * (1.0 - 0.5 * sin(PI * t)))
			inner_c.append(Color(color, 0.55 * t))
		inner.reverse()
		inner_c.reverse()
		pts.append_array(inner)
		cols.append_array(inner_c)
		poly.polygon = pts
		poly.vertex_colors = cols
		poly.polygons = quads
	shape.call(0.05)
	var tw := poly.create_tween()
	tw.tween_method(shape, 0.05, 1.0, sweep_time).set_ease(Tween.EASE_OUT)
	tw.tween_property(poly, "modulate:a", 0.0, 0.15)
	tw.tween_callback(poly.queue_free)


## 몸을 실어 dir 쪽으로 distance만큼 짧게 전진(대시와 달리 무적·잔상 없음, 벽·절벽 콜라이더에 그대로 막힌다)
func _step_in(dir: Vector2, distance: float, time: float) -> void:
	_push = dir * distance / time
	_push_t = time


# ---------------------------------------------------------------- 기본 공격 (좌클릭 꾹)
func _basic() -> void:
	var b: Dictionary = Game.weapon()["basic_attack"]
	var speed := _attack_speed()
	_since_attack = 0.0
	_calm_t = 0.0
	# 대시 강타: 대시가 끝나고 0.4초 안의 첫 공격은 짧게 돌진하며 피해 +30%
	var dd: Dictionary = Game.combat["player_base"]["dash"]
	var strike := _strike_t > 0.0
	_strike_t = 0.0
	var smult := float(dd["strike_damage_mult"]) if strike else 1.0
	bounce(Vector2(1.12, 0.9), 0.25)      # 스윙 탄성
	if strike:
		_say("대시 강타!", Color(1.0, 0.85, 0.4))
		CombatFx.spawn(fx_root(), "ring", {"pos": global_position, "r0": 6, "r1": 26, "color": Color(1.0, 0.9, 0.6), "dur": 0.2, "width": 3.0})
		Sfx.play("dash", 1.5)
		Game.test("dash_strike", "피해 x%.2f" % smult)
	_atk_id += 1
	var my_id := _atk_id
	if b["type"] == "melee_arc":
		var combo: Array = b["combo"]
		var hit: Dictionary = combo[_combo % combo.size()].duplicate()
		hit["finisher"] = _combo % combo.size() == combo.size() - 1
		hit["damage"] = float(hit["damage"]) * smult
		_combo += 1
		_combo_reset = 0.9
		_atk_cd = (float(hit["windup"]) + float(hit["recover"])) / speed
		_pose_t = _atk_cd
		_combo_reset = maxf(0.9, _atk_cd + 0.45)
		var idx := (_combo - 1) % combo.size()
		var style := "down" if idx % 2 == 0 else "up"
		if hit["finisher"]:
			style = "slam" if float(hit["arc"]) >= 360.0 else "wide"
		var cycle := minf(0.26 if Game.weapon_class == "hammer" else 0.23, _atk_cd * 0.95)
		var hit_at := _combo_swing(style, float(hit["range"]) * _area(), cycle)
		Game.test("swing", "%s %d타 %s 사이클 %.2f초" % [Game.weapon_class, idx + 1, style, cycle])
		# 휘두를 때마다 조준 방향으로 몸을 싣는다. 막타는 전방으로 스텝
		var step := maxf(35.0, float(hit.get("lunge", 0.0))) if hit["finisher"] else (float(dd["strike_lunge"]) if strike else 10.0)
		# 자동 전진: 조준 방향 부채꼴 75px 안에 적이 있으면 그 적 앞 24px까지(최대 24px, 막타는 원래 스텝까지) 미끄러져 붙는다.
		# 이동은 velocity에 실려 move_and_slide로 처리되므로 해자·절벽·벽은 넘지 못한다.
		var lt: EnemyBase = null
		var ld := 75.0
		for e in _in_circle(global_position, 75.0):
			var te: Vector2 = e.global_position - global_position
			if te.length() < ld and absf(aim.angle_to(te)) <= deg_to_rad(50.0):
				ld = te.length()
				lt = e
		if lt != null:
			step = clampf(ld - 24.0, 0.0, maxf(24.0, step))
			if step >= 6.0:
				Game.test("auto_lunge", "%.0fpx (적까지 %.0f)" % [step, ld])
		_step_in(aim, step, 0.12 if hit["finisher"] else (0.1 if strike or lt != null else 0.07))
		if Game.weapon_class == "daggers":
			offhand.position.x = 5.0 + (6.0 if _combo % 2 == 0 else 0.0)
		await _wait(hit_at)     # 칼이 호의 한가운데를 지날 때 판정
		if not is_inside_tree() or my_id != _atk_id:      # 그 사이 대시로 끊었으면 판정도 없다
			return
		_melee(hit)
	else:
		# 활·지팡이: 꾹 누르면 interval마다 한 발
		var shot: Dictionary = b.get("tap", b)
		if not _spend(float(_resource().get("shot_cost", 0.0))):
			_atk_cd = 0.12
			return
		_atk_cd = float(shot["interval"]) / speed
		_pose_t = 0.15
		_kick = 4.0
		if strike:
			_step_in(aim, float(dd["strike_lunge"]) * 0.5, 0.08)
		_shoot(float(shot["damage"]) * smult, float(shot["speed"]), float(shot["range"]), aim, "basic",
			{"splash": float(b.get("splash_radius", 0.0)), "homing": Game.weapon_class == "staff"})


func _melee(hit: Dictionary) -> void:
	var arc := float(hit["arc"])
	var radius := float(hit["range"]) * _area()
	var origin := center()
	if hit.get("finisher", false) and arc < 360.0:
		arc = maxf(arc, 220.0)        # 막타는 넓은 가로 베기
	var targets := _in_circle(origin, radius) if arc >= 360.0 else _in_arc(origin, aim, radius, arc)
	var color := _weapon_color()
	if arc >= 360.0:
		# 전투 해머 2타: 사방으로 퍼지는 충격파
		CombatFx.spawn(fx_root(), "ring", {"pos": global_position, "r0": 8, "r1": radius + 8, "color": color, "dur": 0.32, "width": 5.0})
		CombatFx.spawn(fx_root(), "ring", {"pos": global_position, "r0": 4, "r1": radius * 0.6, "color": Color.WHITE, "dur": 0.22, "width": 2.0})
		Sfx.play("hammer")
	else:
		Sfx.play("hammer" if Game.weapon_class == "hammer" else "swing", 1.5 if Game.weapon_class == "daggers" else 1.0)
	var o := {"shake": 4.0 if Game.weapon_class == "hammer" else (1.4 if Game.weapon_class == "daggers" else 2.6)}
	if hit.has("stun"):
		o["stun"] = hit["stun"]
	o["finisher"] = hit.get("finisher", false)
	for e in targets:
		_deal(e, float(hit["damage"]), "basic", o)
	# 휘두르기 범위에 든 적 투사체(보스 탄 제외)를 베어 없앤다
	for bl in get_tree().get_nodes_in_group("enemy_bullets"):
		var tb: Vector2 = bl.global_position - origin
		if bl.sliceable() and not bl.is_queued_for_deletion() and tb.length() <= radius + 8.0 and (arc >= 360.0 or absf(aim.angle_to(tb)) <= deg_to_rad(arc) * 0.5 + 0.2):
			bl.slice()
	for b in get_tree().get_nodes_in_group("breakables"):
		var to: Vector2 = b.center() - origin
		if to.length() <= radius + b.radius and (arc >= 360.0 or absf(aim.angle_to(to)) <= deg_to_rad(arc) * 0.5 + 0.2):
			b.smash()


## 투사체 한 발. opts: splash(착탄 폭발 반경), homing, pierce, texture, size
func _shoot(mult: float, speed: float, max_range: float, dir: Vector2, kind: String, opts: Dictionary = {}) -> void:
	var pr := Projectile.new()
	pr.velocity = dir * speed
	pr.max_range = max_range
	pr.pierce = int(opts.get("pierce", 0)) + int(Game.bless("pierce"))
	pr.color = _weapon_color()
	pr.radius = float(opts.get("size", 5.0)) * (1.0 + Game.cat("projectile_size"))
	if opts.has("texture"):
		pr.texture = opts["texture"]
	elif Game.weapon_class == "bow":
		pr.texture = load(Game.weapon()["projectile_icons"][Game.weapon_grade])
	if opts.get("homing", false):
		pr.homing = 5.0
	var splash := float(opts.get("splash", 0.0)) * _area()
	pr.on_hit = func(e: EnemyBase) -> void:
		_deal(e, mult, kind, {"shake": 1.8})
		if splash > 0.0:
			CombatFx.spawn(fx_root(), "ring", {"pos": e.center(), "r0": 3, "r1": splash, "color": pr.color, "dur": 0.2})
			for other in _in_circle(e.center(), splash):
				if other != e:
					_deal(other, mult * 0.5, kind, {"shake": 1.0})
		# 갈라지는 탄 축복: 맞은 자리에서 두 갈래로 분열(분열탄은 다시 갈라지지 않는다)
		if Game.bless("split") > 0.0 and not opts.get("no_split", false):
			for i in int(Game.bless("split")):
				var a := (0.6 if i % 2 == 0 else -0.6) * (1 + i / 2)
				_shoot(mult * 0.5, speed, 150.0, dir.rotated(a), kind, {"no_split": true, "from": e.center(), "skip": e, "homing": opts.get("homing", false)})
	fx_root().add_child(pr)
	pr.global_position = opts.get("from", center() + dir * 12.0)
	if opts.has("skip"):
		pr._seen[opts["skip"].get_instance_id()] = true
	Sfx.play("magic" if Game.weapon_class == "staff" else "arrow", 1.0, 0.04)


# ---------------------------------------------------------------- 우클릭 스킬
func _skill() -> void:
	if _skill_lock > 0.0 or _dash_t > 0.0:
		return
	if skill_charges <= 0:
		Sfx.play("deny", 1.0, 0.2)
		return
	if not _spend(float(_resource().get("skill_cost", 0.0))):
		return
	var s := Game.skill_def()
	if skill_charges == Game.skill_max_charges():
		skill_cd = Game.skill_cooldown()
	skill_charges -= 1
	skill_casts += 1
	_skill_seen.clear()
	_since_attack = 0.0
	_calm_t = 0.0
	Sfx.play("skill")
	AdvanceFx.cast_flash(fx_root(), center() + aim * 10.0, _weapon_color().lerp(SKILL_COLOR, 0.4), 18.0 if Game.skill_awakened() else 13.0)      # 시전 섬광
	Game.test("skill_cast", "%s%s" % [s["name"], " (각성기)" if Game.skill_awakened() else ""])
	await _cast(s)
	# 메아리 축복: 시전이 끝나고 0.5초 뒤 약한 위력으로 한 번 더
	if Game.bless("skill_echo") > 0.0 and is_inside_tree() and not dead:
		await _wait(0.5)
		if is_inside_tree() and not dead:
			_skill_mult = Game.bless("skill_echo")
			_skill_seen.clear()
			await _cast(s)
			_skill_mult = 1.0


func _mouse_point(max_range: float) -> Vector2:
	var target := get_global_mouse_position() if test_aim == Vector2.INF else test_aim
	if ai_on() and test_aim == Vector2.INF:
		var e := _nearest_enemy(center(), 400.0)
		if e != null:
			target = e.global_position
	var d := target - global_position
	return global_position + d.limit_length(max_range)


func _aoe(pos: Vector2, radius: float, mult: float, color: Color, opts: Dictionary = {}) -> void:
	CombatFx.spawn(fx_root(), "ring", {"pos": pos, "r0": radius * 0.25, "r1": radius, "color": color, "dur": 0.26, "width": 4.0})
	for e in _in_circle(pos + Vector2(0, -13), radius):
		_deal(e, mult, "skill", opts)
	_smash_circle(pos, radius)


func _cast(s: Dictionary) -> void:
	bounce(Vector2(0.86, 1.16), 0.35)      # 시전 탄성
	var color := _weapon_color().lerp(SKILL_COLOR, 0.4)
	var area := _area()
	var dur_mult := 1.0 + Game.cat("skill_duration")
	match String(s["type"]):
		"havoc_shock":
			# 기사: ① 커서 쪽으로 도약하며 착지점 주변 몹을 빨아들이고 ② 안쪽→중간→외곽 3단 시차 충격파 ③ 용암 균열이 남는다
			var gen := _cast_gen
			var t1 := float(s["windup"])
			var land := _mouse_point(float(s["leap"]))
			var ldir := land - global_position
			var ldist := ldir.length()
			ldir = ldir / ldist if ldist > 2.0 else aim
			reset_z()      # 연사: 앞 시전의 높이가 남아 있어도 땅에서 다시 뛴다(높이가 쌓이지 않는다)
			# 착탄(0.14초) 직후 잠금 해제: 남은 충격파·균열은 뒤에서 계속되고, 그동안 다시 우클릭·이동·대시 가능
			_skill_lock = float(s["unlock_at"])
			_pose_t = _skill_lock
			_armor_t = t1 + float(s["ring_gap"]) * 2.0 + 0.05
			_weapon_grow = 1.35
			if ldist > 2.0:
				_step_in(ldir, ldist, t1)      # 몸(충돌)은 땅으로 미끄러져 가서 벽을 넘지 않는다
			lift(float(s["leap_height"]), t1 * 0.5, t1 * 0.5)
			zoom_punch(0.035, t1 + 0.1)
			_swing_anim(200.0, t1)
			var red := Color(1.0, 0.25, 0.15)
			var gold := Color(1.0, 0.82, 0.3)
			# ① 진공 흡입: 착지 예정점 반경 200px 일반 몬스터를 35px 끌어당긴다(벽 앞에서 멈춘다)
			var pulled := 0
			for e in _in_circle(land + Vector2(0, -13), float(s["pull_radius"]) * area):
				if not e.is_boss and e.has_method("stagger"):
					var pv: Vector2 = (land - e.global_position).limit_length(float(s["pull"]))
					e.stagger(t1 + 0.05, pv)
					pulled += 1
			CombatFx.spawn(fx_root(), "ring", {"pos": land, "r0": float(s["pull_radius"]) * area, "r1": 20.0, "color": Color(1.0, 0.5, 0.3), "dur": t1, "width": 2.0})
			Sfx.play("dash", 0.8)
			await _wait(t1)
			if not _cast_alive(gen):
				return
			# ② 착지 → 역경직 → 3단 시차 충격파 링 + 에너지 기둥
			var hpos := global_position
			Game.hitstop(float(s["hitstop"]))
			zoom_punch(-0.03, 0.22)
			Sfx.play("hammer", 0.8)
			Sfx.play("boom", 1.0)
			AdvanceFx.cracks(fx_root(), hpos, float(s["rings"][2]) * area * 0.8, gold)
			AdvanceFx.core_flash(fx_root(), hpos, 26.0, gold)
			var seen := {}
			var hn := 0
			var rings_done := 0
			for i in 3:
				var rr := float(s["rings"][i]) * area
				var col := red if i != 1 else gold
				CombatFx.spawn(fx_root(), "ring", {"pos": hpos, "r0": rr * 0.55, "r1": rr, "color": col, "dur": 0.26, "width": 7.0 - i * 1.5})
				var pn := 4 + i * 3
				for k in pn:
					var pa := TAU * k / pn + randf_range(-0.15, 0.15) + i * 0.4
					AdvanceFx.pillar(fx_root(), hpos + Vector2(cos(pa), sin(pa) * 0.6) * rr * 0.92, gold if k % 2 == 0 else red, 44.0 + 12.0 * i, 9.0, 0.0)
				AdvanceFx.sparks(fx_root(), hpos, Color(1.0, 0.6, 0.2), 10, 110.0 + 50.0 * i)
				for e in _in_circle(hpos + Vector2(0, -13), rr):
					var id: int = e.get_instance_id()
					if seen.has(id):
						continue
					seen[id] = true
					hn += 1
					_deal(e, float(s["damage"]), "skill", {"shake": 6.0 if i == 0 else 3.0, "awakened": true})
					if is_instance_valid(e) and not e.is_boss and e.has_method("stagger"):      # 바깥으로 밀려나며 경직
						e.stagger(float(s["stagger"]), (e.global_position - hpos).normalized() * float(s["knockback"]))
				_smash_circle(hpos, rr)
				rings_done += 1
				if i < 2:
					await _wait(float(s["ring_gap"]))
					if not _cast_alive(gen):
						return
			# ③ 용암 균열 잔류 장판
			var lava := SkillField.make(fx_root(), self, hpos, "lava", float(s["field_radius"]) * area, float(s["field_time"]) * dur_mult, float(s["field_tick"]), float(s["field_damage"]))
			Game.test("havoc_shock", "도약 %.0fpx · 흡입 %d · 충격파 %d단 외곽 %.0f · %d명 · 균열 %.0f" % [ldist, pulled, rings_done, float(s["rings"][2]) * area, hn, lava.radius])
			await _wait(0.2)
			if gen == _cast_gen:
				_weapon_grow = 1.0
		"piercing_storm":
			# 호크아이: ① 반동 백스텝 ② 초음속 관통탄 + 음속 고리 ③ 0.24초 뒤 궤적 위로 빛의 화살기둥 연쇄 낙하
			var gen2 := _cast_gen
			var sdir := aim
			var t2 := float(s["windup"])
			_skill_lock = t2 + float(s["pillar_delay"]) + 0.25
			_pose_t = _skill_lock
			_armor_t = _skill_lock
			var wind := Color(0.7, 1.0, 0.9)
			_step_in(-sdir, float(s["backstep"]), t2)
			lift(float(s["hop"]), t2 * 0.5, t2 * 0.5)
			_ghost(wind, 0.25)
			zoom_punch(0.03, t2 + 0.12)
			Sfx.play("dash", 1.2)
			for i in 3:      # 활시위에 바람 소용돌이가 감긴다(밖에서 안으로)
				CombatFx.spawn(fx_root(), "ring", {"pos": center(), "r0": 34.0 - i * 6.0, "r1": 8.0, "color": wind, "dur": t2 - 0.02 * i, "width": 2.0, "follow": self, "offset": Vector2(0, -19)})
			await _wait(t2 * 0.5)
			if not _cast_alive(gen2):
				return
			_ghost(wind, 0.22)
			await _wait(t2 * 0.5)
			if not _cast_alive(gen2):
				return
			var sfrom := center() + sdir * 10.0
			var slen := float(s["range"])
			var dg = get_tree().get_first_node_in_group("dungeon")
			if dg != null:      # 벽에 닿으면 거기까지
				for step in range(1, int(slen / 12.0) + 1):
					if dg.shot_blocked(sfrom + sdir * step * 12.0):
						slen = step * 12.0
						break
			_kick = 8.0
			zoom_punch(-0.025, 0.2)
			Sfx.play("arrow", 0.55)
			Sfx.play("zap", 0.7)
			AdvanceFx.trail(fx_root(), sfrom, sfrom + sdir * slen, wind, 16.0)
			var nring := int(s["rings"])
			for i in nring:      # 음속 공기 고리: 화살을 따라 순서대로 터지며 옆의 적을 밀어낸다
				var rp := sfrom + sdir * slen * (i + 0.6) / nring
				get_tree().create_timer(0.025 * i).timeout.connect(func() -> void:
					if not is_inside_tree():
						return
					var rk := CombatFx.spawn(fx_root(), "ring", {"pos": rp, "r0": 4, "r1": 24, "color": wind, "dur": 0.24, "width": 2.5})
					rk.rotation = sdir.angle()
					rk.scale = Vector2(0.4, 1.0)
					for e in _in_circle(rp + Vector2(0, -13), 30.0):
						if not e.is_boss and e.has_method("stagger"):
							e.stagger(0.1, sdir * 22.0))
			var sn := 0
			var line: Array = _in_line(sfrom, sdir, slen, float(s["width"]))
			line.sort_custom(func(a, b) -> bool: return a.center().distance_squared_to(sfrom) < b.center().distance_squared_to(sfrom))
			for e in line:
				sn += 1
				CombatFx.shards(fx_root(), e.center(), [Color.WHITE, wind, Color(1.0, 0.95, 0.6)], 6, 1.1)
				AdvanceFx.sparks(fx_root(), e.center(), wind, 8, 140.0, false)
				_deal(e, float(s["damage"]), "skill", {"shake": 6.0, "awakened": true, "pierce": true})
			for b in get_tree().get_nodes_in_group("breakables"):
				var tb: Vector2 = b.center() - sfrom
				if tb.dot(sdir) >= 0.0 and tb.dot(sdir) <= slen and absf(tb.dot(sdir.orthogonal())) <= float(s["width"]) * 0.5 + b.radius:
					b.smash()
			# ③ 빛의 화살기둥 5개가 궤적을 따라 연쇄 낙하(적마다 한 번, 자기 구간의 기둥에만 맞는다)
			await _wait(float(s["pillar_delay"]))
			if not _cast_alive(gen2):
				return
			var np := int(s["pillars"])
			var seg := slen / np
			var pseen := {}
			var pn2 := 0
			for i in np:
				var pp := sfrom + sdir * seg * (i + 0.5)
				AdvanceFx.pillar(fx_root(), pp + Vector2(0, 13), Color(1.0, 0.95, 0.65), 90.0, 12.0, 0.0)
				CombatFx.spawn(fx_root(), "ring", {"pos": pp + Vector2(0, 13), "r0": 4, "r1": float(s["width"]) * 0.9, "color": Color(1.0, 0.95, 0.65), "dur": 0.2, "width": 2.0})
				for e in _in_line(sfrom, sdir, slen, float(s["width"])):
					var tt: float = (e.center() - sfrom).dot(sdir)
					var id2: int = e.get_instance_id()
					if tt >= seg * i - 4.0 and tt <= seg * (i + 1) + 4.0 and not pseen.has(id2):
						pseen[id2] = true
						pn2 += 1
						_deal(e, float(s["pillar_damage"]), "skill", {"shake": 2.0, "awakened": true, "no_proc": true})
				Sfx.play("zap", 1.3 + i * 0.05, 0.05)
				if i < np - 1:
					await _wait(0.04)
					if not _cast_alive(gen2):
						return
			Game.test("piercing_storm", "백스텝 %.0f · 사거리 %.0f · %d명 관통 · 고리 %d · 화살기둥 %d개 %d명" % [float(s["backstep"]), slen, sn, nring, np, pn2])
		"arcane_meteor":
			# 아크메이지: ① 떠올라 중력 소용돌이로 몹을 모은다 ② 유성 충돌 + 연쇄 번개 ③ 감전 분화구
			var gen3 := _cast_gen
			var mpos := _mouse_point(float(s["cast_range"]))
			var mr := float(s["radius"]) * area
			var vr := float(s["vortex_radius"]) * area
			var mdelay := float(s["delay"])
			_skill_lock = mdelay + 0.2
			_pose_t = _skill_lock
			_armor_t = _skill_lock
			lift(float(s["hover"]), mdelay * 0.5, 0.18, mdelay * 0.5)
			zoom_punch(0.03, mdelay + 0.1)
			AdvanceFx.rune_ring(fx_root(), mpos, vr, color, mdelay)
			AdvanceFx.meteor(fx_root(), mpos, color, mdelay)
			CombatFx.spawn(fx_root(), "ring", {"pos": mpos, "r0": vr, "r1": 10.0, "color": Color(0.7, 0.55, 1.0), "dur": mdelay, "width": 2.0})
			var gathered := 0
			for e in _in_circle(mpos + Vector2(0, -13), vr):      # 중력장: 일반 몬스터를 가운데로
				if not e.is_boss and e.has_method("stagger"):
					e.stagger(mdelay, (mpos - e.global_position).limit_length(float(s["pull"])))
					gathered += 1
			Sfx.play("magic", 0.7)
			await _wait(mdelay)
			if not _cast_alive(gen3):
				return
			Game.hitstop(0.035)
			zoom_punch(-0.03, 0.22)
			AdvanceFx.core_flash(fx_root(), mpos, mr * 0.45, color)
			AdvanceFx.core_flash(fx_root(), mpos, mr * 0.25, Color.WHITE)
			CombatFx.spawn(fx_root(), "ring", {"pos": mpos, "r0": mr * 0.2, "r1": mr, "color": color, "dur": 0.32, "width": 6.0})
			CombatFx.spawn(fx_root(), "ring", {"pos": mpos, "r0": mr * 0.1, "r1": mr * 1.15, "color": Color.WHITE, "dur": 0.4, "width": 2.0})
			AdvanceFx.scorch(fx_root(), mpos, mr * 0.7)
			AdvanceFx.sparks(fx_root(), mpos, color, 26, 200.0)
			Sfx.play("boom", 0.9)
			var struck: Array = _in_circle(mpos + Vector2(0, -13), mr)
			struck.sort_custom(func(a, b) -> bool: return a.center().distance_squared_to(mpos) < b.center().distance_squared_to(mpos))
			for e in struck:
				_deal(e, float(s["damage"]), "skill", {"shake": 6.0, "awakened": true})
			_smash_circle(mpos, mr)
			# 연쇄 번개: 유성에 맞은 적 하나에서 출발해 135px 안의 다른 적으로 4번 튄다(각 0.85배, 벼락·유성은 다시 안 터진다)
			var bounces := 0
			var live: Array = struck.filter(func(e) -> bool: return is_instance_valid(e) and (e.is_dummy or e.hp > 0.0))
			if not live.is_empty():
				var from: EnemyBase = live[0]
				var seen2: Array = [from]
				var zap := Color(0.7, 0.85, 1.0)
				for i in int(s["chain_bounces"]):
					var next := _nearest_enemy(from.center(), float(s["chain_range"]), seen2)
					if next == null:
						break
					bounces += 1
					AdvanceFx.zigzag(fx_root(), from.center(), next.center(), zap)
					AdvanceFx.sparks(fx_root(), next.center(), zap, 6, 100.0, false)
					seen2.append(next)
					_deal(next, float(s["chain_damage"]), "skill", {"shake": 1.0, "awakened": true, "no_proc": true})
					from = next
					if not is_instance_valid(from):
						break
				if bounces > 0:
					Sfx.play("zap", 1.0, 0.05)
			# ③ 감전 분화구
			var crater := SkillField.make(fx_root(), self, mpos, "shock", float(s["crater_radius"]) * area, float(s["crater_time"]) * dur_mult, float(s["crater_tick"]), float(s["crater_damage"]), float(s["crater_stagger"]))
			Game.test("arcane_meteor", "부양 %.0f · 중력장 %d · 반경 %.0f · %d명 · 번개 %d번 · 분화구 %.0f" % [float(s["hover"]), gathered, mr, struck.size(), bounces, crater.radius])
		"sword_wave":
			# 대검: 조준 방향으로 크게 한 번 내려찍고 초승달 검기를 날린다(회전 없음)
			var wdir := aim
			_skill_lock = 0.42
			_pose_t = 0.42
			_weapon_grow = 1.3
			_swing_anim(float(s.get("arc", 150.0)), 0.15)
			await _wait(0.15)
			if not is_inside_tree():
				return
			var wr := float(s["range"]) * area
			CombatFx.spawn(fx_root(), "arc", {"pos": center(), "radius": wr, "angle": wdir.angle(), "arc": float(s.get("arc", 150.0)), "dir": _swing_dir,
				"color": color, "dur": 0.24})
			Sfx.play("hammer", 1.2)
			Sfx.play("swing", 0.8)
			_step_in(wdir, float(s.get("dash", 12.0)), 0.12)      # 전방 짧은 돌진 베기
			lift(5.0, 0.05, 0.08)
			_armor_t = 0.3
			var wave := SwordWave.new()
			wave.dir = wdir
			wave.speed = float(s.get("wave_speed", 330.0))
			wave.max_range = float(s["wave_range"]) * area
			wave.half_width = float(s["wave_width"]) * area * 0.5
			wave.color = color
			var wave_mult := float(s["wave_damage"])
			wave.on_hit = func(e: EnemyBase) -> void:
				_deal(e, wave_mult, "skill", {"shake": 2.5})
			for e in _in_arc(center(), wdir, wr, float(s.get("arc", 150.0))):
				wave.seen[e.get_instance_id()] = true          # 내려찍기에 맞은 적은 검기에 또 맞지 않는다
				_deal(e, float(s["damage"]), "skill", {"shake": 6.0})
			_smash_circle(center() + wdir * wr * 0.55, wr * 0.55)
			fx_root().add_child(wave)
			wave.global_position = center() + wdir * 16.0
			Game.test("sword_wave", "사거리 %.0f" % wave.max_range)
			await _wait(0.2)
			_weapon_grow = 1.0
		"pull_slam":
			# 검을 앞에 내리꽂아 소용돌이를 남긴다: 주변 적을 끌어당기며 피해를 주고 끝에 폭발(캐릭터는 한 번만 내려찍는다)
			var pdir := aim
			var ppos := global_position + pdir * float(s.get("reach", 30.0))
			var pr := float(s["radius"]) * area
			var pdur := float(s["duration"]) * dur_mult
			var pticks := int(s["ticks"])
			_skill_lock = 0.4
			_pose_t = 0.4
			_swing_anim(150.0, 0.15)
			await _wait(0.15)
			if not is_inside_tree():
				return
			Sfx.play("hammer", 1.0)
			CombatFx.spawn(fx_root(), "zone", {"pos": ppos, "radius": pr, "color": color, "dur": pdur + 0.1})
			for i in pticks:
				for e in _in_circle(ppos + Vector2(0, -13), pr):
					if not e.is_boss:
						e.global_position = e.global_position.move_toward(ppos, float(s.get("pull", 40.0)) / pticks * 2.0)
				_aoe(ppos, pr, float(s["damage"]), color, {"shake": 1.6})
				Sfx.play("swing", 1.2)
				await _wait(pdur / pticks)
				if not is_inside_tree():
					return
			if s.has("finisher_damage"):
				_aoe(ppos, pr * 1.25, float(s["finisher_damage"]), Color.WHITE, {"shake": 5.0})
				Sfx.play("boom")
		"self_aoe":
			_skill_lock = float(s.get("windup", 0.3)) + 0.1
			CombatFx.spawn(fx_root(), "zone", {"pos": global_position, "radius": float(s["radius"]) * area, "color": color, "dur": _skill_lock})
			await _wait(float(s.get("windup", 0.3)))
			if not is_inside_tree():
				return
			var nr := float(s["radius"]) * area
			_aoe(global_position, nr, float(s["damage"]), color, {"shake": 5.0})
			Sfx.play("boom")
			# 비전 충격파: 맞은 일반 몬스터를 밀어내고, 가까운 적 몇에게 작은 낙뢰
			var near: Array = _in_circle(center(), nr)
			for e in near:
				if is_instance_valid(e) and not e.is_boss and e.has_method("stagger"):
					e.stagger(0.2, (e.global_position - global_position).normalized() * float(s.get("knockback", 0.0)))
			near = near.filter(func(e) -> bool: return is_instance_valid(e))
			near.sort_custom(func(a, b) -> bool: return a.center().distance_squared_to(center()) < b.center().distance_squared_to(center()))
			var bolts := 0
			for e in near.slice(0, int(s.get("bolts", 0))):
				CombatFx.spawn(fx_root(), "bolt", {"pos": e.center() + Vector2(randf_range(-10, 10), -120), "to": e.center(), "color": Color(0.75, 0.85, 1.4), "dur": 0.2, "z": 14})
				_deal(e, float(s.get("bolt_damage", 0.0)), "skill", {"shake": 1.0, "no_proc": true})
				bolts += 1
			if bolts > 0:
				Sfx.play("zap", 1.2, 0.05)
			Game.test("arcane_nova", "반경 %.0f · 밀쳐냄 · 낙뢰 %d" % [nr, bolts])
		"ground_target_aoe":
			var pos := _mouse_point(float(s.get("cast_range", 240.0)))
			var radius := float(s["radius"]) * area
			var ticks2 := int(s.get("ticks", 1)) if s.has("duration") else 1
			var dur2 := float(s.get("duration", 0.0)) * dur_mult
			var delay := float(s.get("delay", 0.0))
			_skill_lock = 0.25
			CombatFx.spawn(fx_root(), "zone", {"pos": pos, "radius": radius, "color": color, "dur": delay + dur2 + 0.25})
			if delay > 0.0:
				await _wait(delay)
			for i in ticks2:
				if not is_inside_tree():
					return
				_aoe(pos, radius, float(s["damage"]), color, {"shake": 5.0 if ticks2 == 1 else 1.4})
				Sfx.play("boom" if ticks2 == 1 else "arrow", 1.0, 0.05)
				if ticks2 > 1:
					await _wait(dur2 / ticks2)
		"backstep_fan":
			# 활 기본: 조준 반대쪽으로 짧게 물러나며 부채꼴 3연발
			var gen4 := _cast_gen
			var fdir := aim
			_skill_lock = 0.28
			_pose_t = 0.28
			_armor_t = 0.28
			_step_in(-fdir, float(s["backstep"]), 0.12)
			lift(8.0, 0.06, 0.08)
			_ghost(Color(0.7, 1.0, 0.9), 0.22)
			Sfx.play("dash", 1.3)
			await _wait(0.1)
			if not _cast_alive(gen4):
				return
			_kick = 6.0
			var fcount := int(s["count"])
			var fspread := deg_to_rad(float(s["spread"]))
			for i in fcount:
				var fang := fdir.angle() + lerpf(-fspread * 0.5, fspread * 0.5, float(i) / maxi(fcount - 1, 1))
				_shoot(float(s["damage"]), 440.0, float(s["range"]), Vector2.from_angle(fang), "skill")
			Sfx.play("arrow", 0.9)
			Game.test("backstep_fan", "백스텝 %.0f · %d발" % [float(s["backstep"]), fcount])
		"leap_back_volley":
			var origin := global_position
			_lunge(-aim, float(s["leap_back"]), 0.2, float(s["invulnerable"]))
			Sfx.play("dash")
			var radius2 := float(s["radius"]) * area
			var n := int(s["ticks"])
			var dur3 := float(s.get("duration", 1.5)) * dur_mult
			CombatFx.spawn(fx_root(), "zone", {"pos": origin, "radius": radius2, "color": color, "dur": dur3 + 0.2})
			for i in n:
				await _wait(dur3 / n)
				if not is_inside_tree():
					return
				_aoe(origin, radius2, float(s["damage"]), color, {"shake": 1.4})
				Sfx.play("arrow", 1.0, 0.05)
		"blink_strike":
			_blink_to(_nearest_enemy(center(), float(s["blink_range"])), float(s["blink_range"]), float(s["damage"]))
			_next_crit = true
		"blink_chain":
			var done: Array = []
			_skill_lock = 0.14 * int(s["targets"])
			for i in int(s["targets"]):
				var t := _nearest_enemy(center(), float(s["blink_range"]), done)
				if t == null:
					if i == 0:
						_blink_to(null, float(s["blink_range"]), 0.0)
					break
				done.append(t)
				_blink_to(t, float(s["blink_range"]), float(s["damage"]))
				await _wait(0.14)
				if not is_inside_tree():
					return
		"melee_arc":
			_skill_lock = 0.35
			_pose_t = 0.35
			_swing_anim(float(s["arc"]), 0.16)
			await _wait(0.16)
			if not is_inside_tree():
				return
			var r3 := float(s["range"]) * area
			CombatFx.spawn(fx_root(), "arc", {"pos": center(), "radius": r3, "angle": aim.angle(), "arc": float(s["arc"]), "dir": _swing_dir,
				"color": color, "dur": 0.24})
			Sfx.play("hammer", 1.3)
			for e in _in_arc(center(), aim, r3, float(s["arc"])):
				_deal(e, float(s["damage"]), "skill", {"shake": 6.0, "execute_below": s.get("execute_below", 0.0), "execute_mult": s.get("execute_mult", 1.0)})
		"ground_line":
			var hits := int(s.get("hits", 1))
			var dir := aim
			var from := center()
			var seg := float(s["length"]) * area / hits
			_skill_lock = 0.14 * hits + 0.1
			_swing_anim(140.0, 0.1)
			for i in hits:
				var a := from + dir * seg * i
				CombatFx.spawn(fx_root(), "line", {"pos": a, "dir": dir, "length": seg, "width": float(s["width"]), "color": color, "dur": 0.3})
				Sfx.play("hammer", 1.0 + 0.15 * i, 0.02)
				Game.add_shake(3.5)
				var o2 := {"shake": 4.0}
				if s.has("stun"):
					o2["stun"] = s["stun"]
				for e in _in_line(a, dir, seg, float(s["width"])):
					_deal(e, float(s["damage"]), "skill", o2)
				await _wait(0.14)
				if not is_inside_tree():
					return
		"piercing_line":
			var wind := float(s["windup"])
			_skill_lock = wind + 0.1
			_speed_mult = 0.3
			var guide := CombatFx.spawn(fx_root(), "line", {"pos": center(), "dir": aim, "length": 600.0, "width": 2.0, "color": Color(1, 0.4, 0.3), "dur": wind})
			await _wait(wind)
			if not is_inside_tree():
				return
			if is_instance_valid(guide):
				guide.queue_free()
			_speed_mult = 1.0
			_kick = 7.0
			CombatFx.spawn(fx_root(), "line", {"pos": center(), "dir": aim, "length": 600.0, "width": float(s["width"]) * area, "color": color, "dur": 0.28})
			Sfx.play("arrow", 0.6)
			Sfx.play("boom", 1.5)
			for e in _in_line(center(), aim, 600.0, float(s["width"]) * area):
				_deal(e, float(s["damage"]), "skill", {"shake": 6.0})
		"channel_beam":
			var dur4 := float(s["duration"]) * dur_mult
			var n2 := int(s["ticks"])
			_skill_lock = dur4
			_speed_mult = float(s.get("move_speed_mult", 0.4))
			for i in n2:
				var len2 := float(s["length"]) * area
				CombatFx.spawn(fx_root(), "line", {"pos": center(), "dir": aim, "length": len2, "width": float(s["width"]), "color": color, "dur": dur4 / n2 + 0.06})
				Sfx.play("magic", 1.4, 0.1)
				for e in _in_line(center(), aim, len2, float(s["width"])):
					_deal(e, float(s["damage"]), "skill", {"shake": 1.2})
				await _wait(dur4 / n2)
				if not is_inside_tree():
					return
			_speed_mult = 1.0
		"projectile_fan":
			var count := int(s["count"])
			var spread := deg_to_rad(float(s["spread"]))
			_kick = 6.0
			for i in count:
				var ang := aim.angle() + lerpf(-spread * 0.5, spread * 0.5, float(i) / maxi(count - 1, 1))
				_shoot(float(s["damage"]), 420.0, 300.0, Vector2.from_angle(ang), "skill")
		"projectile_ring":
			var count2 := int(s["count"])
			for i in count2:
				_shoot(float(s["damage"]), 360.0, float(s["range"]), Vector2.from_angle(TAU * i / count2), "skill", {"texture": Game.weapon_icon(), "size": 4.0})
			Sfx.play("swing", 1.6)
		"zone_buff":
			var r4 := float(s["radius"]) * area
			var dur5 := float(s["duration"]) * dur_mult
			_zone = {"pos": global_position, "radius": r4, "t": dur5, "attack_speed": float(s.get("attack_speed", 0.0))}
			CombatFx.spawn(fx_root(), "zone", {"pos": global_position, "radius": r4, "color": Color(0.7, 0.72, 0.8), "dur": dur5, "add": false, "z": 0})
			_say("공격 속도 +%d%%" % int(float(s.get("attack_speed", 0.0)) * 100.0), Color(0.85, 0.85, 1.0))
			Sfx.play("blink", 0.7)
		"zone_guard":
			var r5 := float(s["radius"]) * area
			var dur6 := float(s["duration"]) * dur_mult
			var pos2 := global_position
			guarding = true
			_guard_dr = float(s["damage_reduction"])
			_guard_counter = {}
			CombatFx.spawn(fx_root(), "zone", {"pos": pos2, "radius": r5, "color": Color(1.0, 0.85, 0.4), "dur": dur6})
			_say("성역 — 받는 피해 -%d%%" % int(float(s["damage_reduction"]) * 100.0), Color(1.0, 0.9, 0.5))
			await _wait(dur6)
			if not is_inside_tree():
				return
			guarding = false
			_aoe(pos2, r5, float(s.get("release_min_damage", 1.5)), Color(1.0, 0.85, 0.4), {"shake": 5.5})
			Sfx.play("boom")
		"guard_counter":
			var g := float(s["guard_duration"])
			_skill_lock = g + 0.15
			_speed_mult = 0.3
			guarding = true
			_guard_dr = float(s.get("damage_reduction", 0.8))
			_guard_counter = s["counter"]
			_guard_hit = false
			CombatFx.spawn(fx_root(), "zone", {"pos": global_position, "radius": 20.0, "color": Color(0.6, 0.85, 1.0), "dur": g, "follow": self})
			_say("방어", Color(0.6, 0.85, 1.0))
			await _wait(g)
			if not is_inside_tree():
				return
			guarding = false
			_speed_mult = 1.0
			_guard_counter = {}
			# 방어 중 맞지 않았으면 약한 강타(피해 1.0)로 마무리. 맞았다면 그 순간 이미 반격했다
			if not _guard_hit:
				_counter(s["counter"], 1.0)
		"orbitals":
			_clear_orbs()
			_orb_def = s
			_orb_t = float(s["duration"]) * dur_mult
			_orb_tick = 0.0
			for i in int(s["count"]):
				var orb := Projectile.new()
				orb.color = _weapon_color()
				orb.radius = 5.0
				orb.velocity = Vector2.RIGHT
				fx_root().add_child(orb)
				orb.set_physics_process(false)     # 날아가지 않고 내 주위를 돈다(트리에 들어간 뒤에 꺼야 유지됨)
				_orbs.append(orb)
			Sfx.play("magic", 0.8)
		"leap_slam":
			var dest := _mouse_point(float(s["leap_range"]))
			var d := dest - global_position
			_skill_lock = 0.4
			_lunge(d.normalized(), d.length(), 0.24, 0.3)
			Sfx.play("dash", 0.8)
			await _wait(0.26)
			if not is_inside_tree():
				return
			_aoe(global_position, float(s["radius"]) * area, float(s["damage"]), color, {"shake": 6.5, "stun": s.get("stun", 0.5)})
			Sfx.play("hammer")
		_:
			push_warning("구현되지 않은 스킬 형태: %s" % s["type"])


func _blink_to(target: EnemyBase, max_range: float, mult: float) -> void:
	_ghost()
	Sfx.play("blink")
	if target == null:
		_lunge(aim, max_range * 0.6, 0.08, 0.15)
		return
	var dir := (target.global_position - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = aim
	# 적의 등 뒤로. 벽에 끼면 앞쪽에 선다
	var behind := target.global_position + dir * (target.hit_radius + 14.0)
	var front := target.global_position - dir * (target.hit_radius + 14.0)
	global_position = front if test_move(Transform2D(0.0, behind), Vector2.ZERO) else behind
	aim = (target.center() - center()).normalized()
	_ghost()
	_swing_anim(120.0, 0.05)
	CombatFx.spawn(fx_root(), "arc", {"pos": center(), "radius": 34.0, "angle": aim.angle(), "arc": 150.0, "dir": _swing_dir, "color": Color(0.8, 0.6, 1.0), "dur": 0.18})
	_deal(target, mult, "skill", {"shake": 4.5})


func _clear_orbs() -> void:
	for o in _orbs:
		if is_instance_valid(o):
			o.queue_free()
	_orbs.clear()
	_orb_t = 0.0


func _tick_orbs(delta: float) -> void:
	if _orbs.is_empty():
		return
	_orb_t -= delta
	if _orb_t <= 0.0:
		_clear_orbs()
		return
	_orb_tick -= delta
	var hit_now := _orb_tick <= 0.0
	if hit_now:
		_orb_tick = float(_orb_def["hit_interval"])
		_skill_seen.clear()
	var r := float(_orb_def["orbit_radius"]) * _area()
	for i in _orbs.size():
		var o: Projectile = _orbs[i]
		var ang := _orb_t * 4.5 + TAU * i / _orbs.size()
		o.global_position = center() + Vector2.from_angle(ang) * r
		o.velocity = Vector2.from_angle(ang + PI * 0.5)
		o.queue_redraw()
		if hit_now:
			for e in _in_circle(o.global_position, 9.0):
				_deal(e, float(_orb_def["damage"]), "skill", {"shake": 1.2})


func _counter(c: Dictionary, mult: float) -> void:
	_swing_anim(200.0, 0.05)
	_aoe(global_position, float(c["radius"]) * _area(), mult, _weapon_color().lerp(SKILL_COLOR, 0.4), {"shake": 5.0, "stun": c["stun"]})
	Sfx.play("hammer")


func _tick_flames(delta: float) -> void:
	for f in _flames:
		f["t"] = float(f["t"]) - delta
		f["tick"] = float(f["tick"]) - delta
		if float(f["tick"]) <= 0.0:
			f["tick"] = 0.4
			for e in _in_circle(f["pos"] + Vector2(0, -13), 18.0):
				e.take_hit(Game.attack() * Game.bless("dash_flame"), {"color": Color(1.0, 0.5, 0.2), "quiet": true})
				e.apply_status("burn", 1, Game.attack())
	_flames = _flames.filter(func(f) -> bool: return float(f["t"]) > 0.0)


# ---------------------------------------------------------------- 회복·피격·사망
## 무기를 바꿀 때 우클릭 쿨타임을 계열마다 따로 보관하고 꺼낸다. 처음 드는 계열은 바로 쓸 수 있다
func _swap_skill_cd(from_cls: String, to_cls: String) -> void:
	_cls_cd[from_cls] = [skill_cd, skill_charges, _t_alive]
	var mx := Game.skill_max_charges()
	if not _cls_cd.has(to_cls):
		skill_charges = mx
		skill_cd = 0.0
		return
	var e: Array = _cls_cd[to_cls]
	var left := float(e[0]) - (_t_alive - float(e[2]))
	var ch := int(e[1])
	while ch < mx and left <= 0.0:
		ch += 1
		left = left + Game.skill_cooldown() if ch < mx else 0.0
	skill_charges = mini(ch, mx)
	skill_cd = maxf(0.0, left) if skill_charges < mx else 0.0


## 그 계열의 우클릭을 지금 쓸 수 있는가(든 무기는 지금 충전, 안 든 무기는 보관한 쿨타임으로)
func skill_ready(cls: String) -> bool:
	if cls == Game.weapon_class:
		return skill_charges > 0
	if not _cls_cd.has(cls):
		return true
	var e: Array = _cls_cd[cls]
	return int(e[1]) > 0 or float(e[0]) - (_t_alive - float(e[2])) <= 0.0


## 아레나: 쓰러진 자리에서 체력을 가득 채우고 일어난다(페널티 없음)
func revive() -> void:
	dead = false
	hp = Game.max_hp()
	shield = 0.0
	pivot.visible = true
	spr.rotation = 0.0
	spr.modulate = Color.WHITE
	_invuln = 1.5
	reset_z()
	Game.test("player_revive", "")


func heal(amount: float, show := true) -> void:
	if dead:
		return
	amount *= maxf(0.0, 1.0 + Game.contract("healing"))     # 위험도 계약 '말라붙은 샘'
	amount *= 1.0 + Game.stat("heal_eff")                     # 체력 스탯: 흡혈·회복 효율
	var before := hp
	hp = minf(Game.max_hp(), hp + amount)
	if show and hp - before >= 0.5:
		_say("+%d" % int(round(hp - before)), Color(0.5, 1.0, 0.5))


## 적·함정이 부른다. 실제로 맞았으면 true (무적 중이면 false)
## info: from(공격한 적), true_damage(방어력 무시), iframe(맞은 뒤 무적 시간, 기본 0.5초), text, color, quiet
func take_damage(amount: float, info: Dictionary = {}) -> bool:
	if dead or not is_inside_tree() or not can_process():      # 멈춰 둔 던전 안에서는 보스의 예약 공격에 맞지 않는다
		return false
	if Game.cheat["god"]:      # 관리자 무적
		return false
	if _invuln > 0.0:
		Game.test("blocked_by_hit_iframe" if _hurt_inv > 0.0 else "blocked_by_dash_iframe", "피해 %.1f 무시" % amount)
		return false
	var raw := amount
	if guarding:
		amount *= 1.0 - _guard_dr
		if not _guard_counter.is_empty() and not _guard_hit:
			_guard_hit = true
			_say("막았다!", Color(0.6, 0.85, 1.0))
			_counter(_guard_counter, float(_guard_counter["damage"]))
	if not info.get("true_damage", false):
		amount *= 1.0 - Game.damage_reduction()
		amount *= 1.0 - Game.adv("damage_reduction")      # 기사 전직 패시브
		amount *= _pas("damage_taken_mult", 1.0)
		if info.get("melee", false):
			amount *= 1.0 + _pas("melee_damage_taken")
		else:
			amount *= 1.0 - minf(0.6, Game.gear("elem_dr"))      # 탄환·브레스 같은 원소 피해
		var src = info.get("from")
		if src != null and is_instance_valid(src) and src.get("is_boss") == true:
			amount *= 1.0 - minf(0.6, Game.gear("boss_dr"))
		if _engaged and _pas("swing_damage_reduction") > 0.0:
			amount *= 1.0 - _pas("swing_damage_reduction")
			Game.test("swing_guard", "휘두르는 중 피해 감소")
	amount *= 1.0 + Game.bless("damage_taken")
	var absorbed := minf(shield, amount)
	shield -= absorbed
	var before := hp
	hp -= amount - absorbed
	var iframe := float(info.get("iframe", 0.5))
	if iframe > 0.0:
		_invuln = maxf(_invuln, iframe)
		_hurt_inv = iframe
	_hurt_t = 0.0 if _armor_t > 0.0 else 0.18      # 슈퍼아머: 움찔하지 않는다
	_calm_t = 0.0      # 맞으면 질주가 풀린다
	if not Game.run.is_empty():
		Game.run["hits"] = int(Game.run.get("hits", 0)) + 1
	Game.test("hazard_hit" if info.get("true_damage", false) else "player_hit",
		"원피해 %.1f → 방어 후 %.1f (감소율 %d%%) · 보호막 흡수 %.1f · 체력 %.1f → %.1f" % [raw, amount, int(Game.damage_reduction() * 100.0), absorbed, before, hp])
	Game.snap("hurt", 0.05)

	var l := Game.label(("%s -%d" % [info["text"], int(ceil(amount))]) if info.has("text") else ("-%d" % int(ceil(amount))), 12, info.get("color", Color(1.0, 0.3, 0.25)))
	l.add_theme_font_override("font", Game.BOLD)
	l.size = Vector2(120, 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = global_position + Vector2(-60 + randf_range(-8, 8), -52)
	l.z_index = 45
	fx_root().add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 18, 0.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.35)
	tw.tween_callback(l.queue_free)
	if absorbed > 0.5:
		_say("보호막 -%d" % int(absorbed), Color(0.5, 0.9, 1.0))
	if not info.get("quiet", false) and _armor_t <= 0.0:
		var hurt_src = info.get("from")
		var by_boss: bool = hurt_src != null and is_instance_valid(hurt_src) and hurt_src.get("is_boss") == true
		Game.add_shake(float(Game.combat["player_base"]["camera"]["boss_hurt" if by_boss else "hurt"]))
		Sfx.play("hurt", 1.0, 0.1)

	var from = info.get("from")
	if from != null and is_instance_valid(from) and Game.bless("thorns") > 0.0:
		from.take_hit(Game.attack() * Game.bless("thorns"), {"color": Color(0.8, 1.0, 0.6), "text": "반사"})
	hurt.emit(amount)
	if hp <= 0.0:
		if Game.bless("revive_ratio") > 0.0 and not Game.run.get("revive_used", false):
			Game.run["revive_used"] = true
			hp = Game.max_hp() * Game.bless("revive_ratio")
			_invuln = 1.5
			_hurt_inv = 1.5
			_say("두 번째 숨!", Color(1.0, 0.9, 0.5))
			Sfx.play("bless")
		else:
			_die()
	return true


func _die() -> void:
	cancel_cast()
	dead = true
	hp = 0.0
	velocity = Vector2.ZERO
	guarding = false
	pivot.visible = false
	Sfx.play("boom", 0.6)
	Game.add_shake(7.0)
	var tw := create_tween()
	tw.tween_property(spr, "rotation", PI * 0.5, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(spr, "modulate", Color(0.5, 0.5, 0.6, 0.8), 0.5)
	Game.test("player_died", "")
	died.emit()
