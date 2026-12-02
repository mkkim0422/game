extends CharacterBody2D
## 주인공. 16포즈 시트(앞·뒤·옆 + 동작)를 쓰고 좌우는 flip_h로 뒤집는다.

const SPEED := 110.0
const HERO := "res://assets/sprites/hero/hero_%s_r%d_c%d.png"

@onready var spr: Sprite2D = $Sprite

var can_move := true
var facing := "down"      # down | up | side
var facing_left := false
var _frames: Dictionary = {}
var _walk_t := 0.0
var _attack_t := 0.0
var _single := false      # 외형 갑옷은 정면 그림 한 장뿐


func _ready() -> void:
	refresh_look()


func refresh_look() -> void:
	var g := Game.gender
	_single = Game.armor_look != "wanderer"
	if _single:
		var tex: Texture2D = load(Game.look_info(Game.armor_look)[g])
		_frames = {"down": [tex, tex], "up": [tex, tex], "side": [tex, tex], "attack": [tex, tex]}
	else:
		_frames = {
			"down": [load(HERO % [g, 0, 0]), load(HERO % [g, 0, 1])],
			"up": [load(HERO % [g, 0, 2]), load(HERO % [g, 0, 3])],
			"side": [load(HERO % [g, 0, 4]), load(HERO % [g, 0, 5])],
			"attack": [load(HERO % [g, 1, 2]), load(HERO % [g, 1, 3])],
		}
	spr.texture = _frames["down"][0]


func play_attack(duration := 0.22) -> void:
	_attack_t = duration


func _physics_process(delta: float) -> void:
	var v := Vector2.ZERO
	if can_move:
		v = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = v * SPEED
	move_and_slide()

	if v != Vector2.ZERO:
		_walk_t += delta
		if absf(v.x) >= absf(v.y):
			facing = "side"
			facing_left = v.x < 0
		else:
			facing = "down" if v.y > 0 else "up"
	else:
		_walk_t = 0.0

	var step := int(_walk_t / 0.16) % 2
	if _attack_t > 0.0:
		_attack_t -= delta
		spr.texture = _frames["attack"][0 if _attack_t > 0.1 else 1]
		spr.flip_h = facing_left
	else:
		spr.texture = _frames[facing][step]
		# 옆모습 원본은 오른쪽을 본다
		spr.flip_h = facing_left if (facing == "side" or _single) else false
	# 걸을 때 살짝 통통 튀게
	spr.position.y = -1.0 if (v != Vector2.ZERO and step == 1) else 0.0
