extends CharacterBody2D

enum State { CHASE, ATTACK, COOLDOWN, DEAD }

@export var speed: float = 120.0
## Distance (origin to origin) at which the enemy starts a bite.
@export var bite_range: float = 20.0
@export var damage: int = 1
## Points the player gets for killing this enemy.
@export var score_value: int = 10
@export var max_health: int = 3
@export var attack_cooldown: float = 0.5
## Seconds after the bite animation starts until damage is applied.
## Set this to match the "hit" frame of your bite animation.
@export var bite_hit_delay: float = 0.3
## Total seconds the bite attack lasts (roughly the full bite animation length).
## Must be >= bite_hit_delay.
@export var bite_duration: float = 0.6
## How far (pixels) the sprite jitters when the enemy is hit, and for how long.
@export var hit_shake_strength: float = 3.0
@export var hit_shake_duration: float = 0.15
## Camera shake when this enemy is hit / killed (pixels), and how long it lasts.
@export var hit_camera_shake: float = 1.5
@export var death_camera_shake: float = 3.5
@export var camera_shake_duration: float = 0.15
## Knockback when hit: starting push speed (pixels/s) and how fast it fades (pixels/s per second).
@export var knockback_strength: float = 220.0
@export var knockback_decay: float = 900.0
## Prints position and distance on every bite. Turn off once the mystery damage is found.
@export var debug_bite_log: bool = true

var health: int
var state: State = State.CHASE
var player: Node2D = null
var _shake_tween: Tween
var _knockback: Vector2 = Vector2.ZERO
var _anim_rest_pos: Vector2

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D
@onready var dead_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D2
func _ready() -> void:
	health = max_health
	add_to_group("enemies")
	player = get_tree().get_first_node_in_group("player") as Node2D
	_anim_rest_pos = anim.position

	# Looping animations never emit animation_finished, so force these off.
	_set_no_loop("bite")
	_set_no_loop("death")

	if not anim.animation_finished.is_connected(_on_anim_finished):
		anim.animation_finished.connect(_on_anim_finished)

	_play_if_exists("walk")


func _physics_process(delta: float) -> void:
	# Knockback fades out over time and is added on top of normal movement.
	var kb := _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, knockback_decay * delta)

	if state != State.CHASE:
		velocity = kb
		move_and_slide()
		return

	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D
		return

	var to_player := player.global_position - global_position
	var dist := to_player.length()

	# Distance only. The Detection_Area is no longer used for biting, so a
	# large or misplaced area shape can't make the enemy hit from far away.
	if dist <= bite_range:
		_start_bite()
		return

	if dist > 1.0:
		velocity = to_player.normalized() * speed + kb
		move_and_slide()
		_update_walk_anim(to_player)


func _start_bite() -> void:
	if state != State.CHASE:
		return
	state = State.ATTACK
	velocity = Vector2.ZERO

	if is_instance_valid(player):
		var dx := player.global_position.x - global_position.x
		if abs(dx) > 0.1:
			anim.flip_h = dx < 0

	if anim.sprite_frames.has_animation("bite"):
		anim.stop()
		anim.frame = 0
		anim.play("bite")

	# Timer-based attack: does not depend on animation_finished or FPS,
	# so the enemy can never get stuck in ATTACK.
	await get_tree().create_timer(bite_hit_delay, false).timeout
	if not is_inside_tree() or state != State.ATTACK:
		return
	_apply_bite_damage()

	var remaining := maxf(bite_duration - bite_hit_delay, 0.0)
	if remaining > 0.0:
		await get_tree().create_timer(remaining, false).timeout
	if not is_inside_tree() or state != State.ATTACK:
		return
	_enter_cooldown()


func _on_anim_finished() -> void:
	# Only death is handled here. The bite is handled by timers above.
	if anim.animation == "death" and state == State.DEAD:
		queue_free()


func _apply_bite_damage() -> void:
	if not is_instance_valid(player):
		return

	var dist := global_position.distance_to(player.global_position)
	if debug_bite_log:
		print("BITE | ", name, " pos: ", global_position, " | player pos: ", player.global_position, " | dist: ", snappedf(dist, 0.1), " | visible: ", visible, " | z: ", z_index)

	var in_range := dist <= (bite_range + 8.0)
	if in_range and player.has_method("take_damage"):
		player.take_damage(damage)


func _enter_cooldown() -> void:
	if state == State.DEAD:
		return
	state = State.COOLDOWN
	velocity = Vector2.ZERO

	if not _play_if_exists("Idle") and not _play_if_exists("idle"):
		anim.stop() # no idle animation, so freeze instead of looking stuck on a bite frame

	await get_tree().create_timer(attack_cooldown, false).timeout

	if not is_inside_tree() or state == State.DEAD:
		return
	state = State.CHASE
	_play_if_exists("walk")


func _update_walk_anim(dir: Vector2) -> void:
	if abs(dir.x) > 0.1:
		anim.flip_h = dir.x < 0
	if anim.sprite_frames.has_animation("walk") and anim.animation != "walk":
		anim.play("walk")


## hit_from = world position the hit came from (bullet / explosion). Used for knockback direction.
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
		if anim.sprite_frames.has_animation("death"):
			anim.play("death")
		else:
			queue_free()
		return

	await get_tree().create_timer(0.1, false).timeout
	if is_inside_tree() and state != State.DEAD:
		anim.modulate = Color.WHITE


# ---------- hit knockback ----------

func _apply_knockback(hit_from: Vector2) -> void:
	var origin := hit_from
	if not origin.is_finite():
		# No source given: push away from the player.
		origin = player.global_position if is_instance_valid(player) else global_position

	var dir := global_position - origin
	if dir.length() < 0.1:
		dir = Vector2.RIGHT.rotated(randf() * TAU)
	_knockback = dir.normalized() * knockback_strength


# ---------- hit shake ----------

func _shake() -> void:
	# Shake only the sprite (not the body) so collisions and movement aren't affected.
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()

	var steps := 6
	var step_time := hit_shake_duration / steps
	_shake_tween = create_tween()
	for i in steps:
		var falloff := 1.0 - float(i) / float(steps)  # shake settles down
		var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * hit_shake_strength * falloff
		_shake_tween.tween_property(anim, "position", _anim_rest_pos + jitter, step_time)
	_shake_tween.tween_property(anim, "position", _anim_rest_pos, step_time)


# ---------- helpers ----------

func is_dead() -> bool:
	return state == State.DEAD


func _set_no_loop(anim_name: StringName) -> void:
	if anim.sprite_frames != null and anim.sprite_frames.has_animation(anim_name):
		anim.sprite_frames.set_animation_loop(anim_name, false)


func _play_if_exists(anim_name: StringName) -> bool:
	if anim.sprite_frames != null and anim.sprite_frames.has_animation(anim_name):
		anim.play(anim_name)
		return true
	return false