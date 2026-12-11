extends CharacterBody2D
## Ranged enemy: walks into range, keeps its distance, and shoots fireballs at the player.

enum State { MOVE, SHOOT, DEAD }

## The fireball scene (root = Area2D with fireball.gd).
@export var fireball_scene: PackedScene
@export var speed: float = 70.0
## Starts shooting when the player is closer than this.
@export var shoot_range: float = 220.0
## Backs away if the player gets closer than this.
@export var keep_distance: float = 110.0
@export var max_health: int = 2
@export var damage: int = 1
## Points the player gets for killing this enemy.
@export var score_value: int = 15
## Seconds between shots.
@export var attack_cooldown: float = 1.5
## Seconds after the attack animation starts until the fireball is released.
@export var shoot_delay: float = 0.35
## Total seconds the attack lasts (roughly the attack animation length). Must be >= shoot_delay.
@export var shoot_duration: float = 0.6
@export var fireball_speed: float = 160.0
@export var fireball_lifetime: float = 4.0

@export_group("Hit feedback")
@export var hit_shake_strength: float = 3.0
@export var hit_shake_duration: float = 0.15
@export var hit_camera_shake: float = 1.5
@export var death_camera_shake: float = 3.5
@export var camera_shake_duration: float = 0.15
@export var knockback_strength: float = 220.0
@export var knockback_decay: float = 900.0

## Prints the animation names found on this enemy.
@export var debug_log: bool = true

# Animation names used by this enemy (must match the SpriteFrames).
const ANIM_ATTACK := "attack"
const ANIM_DEATH := "death"
const ANIM_WALK_UP := "walk_up"
const ANIM_WALK_DOWN := "walk_down"
const ANIM_WALK_LEFT := "walk_left"
const ANIM_WALK_RIGHT := "walk_right"

var health: int
var state: State = State.MOVE
var player: Node2D = null

var _cooldown_left: float = 1.0  # short delay before the first shot
var _knockback: Vector2 = Vector2.ZERO
var _shake_tween: Tween
var _anim_rest_pos: Vector2

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D
@onready var dead_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D2

func _ready() -> void:
	health = max_health
	add_to_group("enemies")
	player = get_tree().get_first_node_in_group("player") as Node2D
	_anim_rest_pos = anim.position

	if debug_log:
		print("Imp animations: ", anim.sprite_frames.get_animation_names())

	# Looping animations never emit animation_finished.
	for n in [ANIM_ATTACK, ANIM_DEATH]:
		if anim.sprite_frames.has_animation(n):
			anim.sprite_frames.set_animation_loop(n, false)

	if not anim.animation_finished.is_connected(_on_anim_finished):
		anim.animation_finished.connect(_on_anim_finished)

	_show_facing(Vector2.DOWN, false)


func _physics_process(delta: float) -> void:
	# Knockback fades out over time and is added on top of normal movement.
	var kb := _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, knockback_decay * delta)
	_cooldown_left -= delta

	if state != State.MOVE:
		velocity = kb
		move_and_slide()
		return

	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D
		velocity = kb
		move_and_slide()
		return

	var to_player := player.global_position - global_position
	var dist := to_player.length()

	if dist <= shoot_range and _cooldown_left <= 0.0:
		_start_shoot()
		return

	var move_dir := Vector2.ZERO
	if dist > shoot_range:
		move_dir = to_player.normalized()    # too far: approach
	elif dist < keep_distance:
		move_dir = -to_player.normalized()   # too close: back away

	velocity = move_dir * speed + kb
	move_and_slide()

	# Always faces the player (even when backing away); walks while moving, stands still otherwise.
	_show_facing(to_player, move_dir != Vector2.ZERO)


func _start_shoot() -> void:
	if state != State.MOVE:
		return
	state = State.SHOOT
	velocity = Vector2.ZERO
	_play(ANIM_ATTACK, true)

	# Timer-based, so the imp can never get stuck in SHOOT.
	await get_tree().create_timer(shoot_delay, false).timeout
	if not is_inside_tree() or state != State.SHOOT:
		return
	_fire()

	var rest := maxf(shoot_duration - shoot_delay, 0.0)
	if rest > 0.0:
		await get_tree().create_timer(rest, false).timeout
		if not is_inside_tree() or state != State.SHOOT:
			return

	state = State.MOVE
	_cooldown_left = attack_cooldown


func _fire() -> void:
	if fireball_scene == null:
		push_warning("Imp: assign the Fireball Scene in the Inspector.")
		return
	if not is_instance_valid(player):
		return

	var node := fireball_scene.instantiate()
	var fireball := node as EnemyFireball
	if fireball == null:
		push_warning("Imp: the fireball scene's root needs fireball.gd attached (root must be an Area2D).")
		node.queue_free()
		return

	var origin := _muzzle_position()
	fireball.direction = (player.global_position - origin).normalized()
	fireball.speed = fireball_speed
	fireball.damage = damage
	fireball.lifetime = fireball_lifetime
	fireball.position = origin  # parent is the scene root at (0,0), so local == global
	get_tree().current_scene.add_child(fireball)


func _muzzle_position() -> Vector2:
	var muzzle := get_node_or_null("Muzzle") as Node2D
	return muzzle.global_position if muzzle != null else global_position


func _on_anim_finished() -> void:
	if state == State.DEAD and anim.animation == ANIM_DEATH:
		queue_free()


## hit_from = world position the hit came from (bullet / explosion), used for knockback direction.
func take_damage(amount: int, hit_from: Vector2 = Vector2.INF) -> void:
	if state == State.DEAD:
		return

	health -= amount
	anim.modulate = Color(1.0, 0.3, 0.3)
	_shake()
	_apply_knockback(hit_from)
	var cam_strength := death_camera_shake if health <= 0 else hit_camera_shake
	get_tree().call_group("camera_shake", "shake", cam_strength, camera_shake_duration)
	hurt_audio.play()
	if health <= 0:
		state = State.DEAD
		get_tree().call_group("game_juice", "on_enemy_killed", global_position, 10)
		get_tree().call_group("game_juice", "spawn_death_burst", global_position, Color("#bd1414"), 20)
		get_tree().call_group("game_stats", "add_kill", score_value)
		dead_audio.play()
		velocity = Vector2.ZERO
		$CollisionShape2D.set_deferred("disabled", true)
		anim.modulate = Color.WHITE
		if not _play(ANIM_DEATH, true):
			queue_free()
		return

	await get_tree().create_timer(0.1, false).timeout
	if is_inside_tree() and state != State.DEAD:
		anim.modulate = Color.WHITE


func is_dead() -> bool:
	return state == State.DEAD


# ---------- hit knockback ----------

func _apply_knockback(hit_from: Vector2) -> void:
	var origin := hit_from
	if not origin.is_finite():
		origin = player.global_position if is_instance_valid(player) else global_position

	var dir := global_position - origin
	if dir.length() < 0.1:
		dir = Vector2.RIGHT.rotated(randf() * TAU)
	_knockback = dir.normalized() * knockback_strength


# ---------- hit shake (sprite only) ----------

func _shake() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()

	var steps := 6
	var step_time := hit_shake_duration / steps
	_shake_tween = create_tween()
	for i in steps:
		var falloff := 1.0 - float(i) / float(steps)
		var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * hit_shake_strength * falloff
		_shake_tween.tween_property(anim, "position", _anim_rest_pos + jitter, step_time)
	_shake_tween.tween_property(anim, "position", _anim_rest_pos, step_time)


# ---------- helpers ----------

## Plays an animation if it exists. restart = start again from frame 0.
func _play(anim_name: String, restart: bool = false) -> bool:
	if not anim.sprite_frames.has_animation(anim_name):
		return false
	if restart:
		anim.stop()
		anim.frame = 0
		anim.play(anim_name)
	elif anim.animation != anim_name or not anim.is_playing():
		anim.play(anim_name)
	return true


## Picks the walk animation that matches the direction the imp is facing.
## moving = true plays it; false shows its first frame (the imp has no idle animation).
func _show_facing(dir: Vector2, moving: bool) -> void:
	var n := ANIM_WALK_DOWN
	if absf(dir.x) > absf(dir.y):
		n = ANIM_WALK_RIGHT if dir.x > 0.0 else ANIM_WALK_LEFT
	else:
		n = ANIM_WALK_DOWN if dir.y > 0.0 else ANIM_WALK_UP

	if not anim.sprite_frames.has_animation(n):
		return
	if moving:
		if anim.animation != n or not anim.is_playing():
			anim.play(n)
	else:
		if anim.animation != n:
			anim.animation = n
		anim.stop()  # stop() also resets to the first frame