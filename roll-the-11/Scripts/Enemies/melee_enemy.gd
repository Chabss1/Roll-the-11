extends CharacterBody2D

enum State { CHASE, ATTACK, COOLDOWN, DEAD }

@export var speed: float = 120.0
## Distance (origin to origin) at which the enemy starts a bite.
@export var bite_range: float = 20.0
@export var damage: int = 1
@export var max_health: int = 3
@export var attack_cooldown: float = 0.5
## Seconds after the bite animation starts until damage is applied.
## Set this to match the "hit" frame of your bite animation.
@export var bite_hit_delay: float = 0.3
## Total seconds the bite attack lasts (roughly the full bite animation length).
## Must be >= bite_hit_delay.
@export var bite_duration: float = 0.6
## Prints position and distance on every bite. Turn off once the mystery damage is found.
@export var debug_bite_log: bool = true

var health: int
var state: State = State.CHASE
var player: Node2D = null

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D


func _ready() -> void:
	health = max_health
	add_to_group("enemies")
	player = get_tree().get_first_node_in_group("player") as Node2D

	# Looping animations never emit animation_finished, so force these off.
	_set_no_loop("bite")
	_set_no_loop("death")

	if not anim.animation_finished.is_connected(_on_anim_finished):
		anim.animation_finished.connect(_on_anim_finished)

	_play_if_exists("walk")


func _physics_process(_delta: float) -> void:
	if state != State.CHASE:
		velocity = Vector2.ZERO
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
		velocity = to_player.normalized() * speed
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
	await get_tree().create_timer(bite_hit_delay).timeout
	if not is_inside_tree() or state != State.ATTACK:
		return
	_apply_bite_damage()

	var remaining := maxf(bite_duration - bite_hit_delay, 0.0)
	if remaining > 0.0:
		await get_tree().create_timer(remaining).timeout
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

	await get_tree().create_timer(attack_cooldown).timeout

	if not is_inside_tree() or state == State.DEAD:
		return
	state = State.CHASE
	_play_if_exists("walk")


func _update_walk_anim(dir: Vector2) -> void:
	if abs(dir.x) > 0.1:
		anim.flip_h = dir.x < 0
	if anim.sprite_frames.has_animation("walk") and anim.animation != "walk":
		anim.play("walk")


func take_damage(amount: int) -> void:
	if state == State.DEAD:
		return

	health -= amount
	anim.modulate = Color(1.0, 0.3, 0.3)

	if health <= 0:
		state = State.DEAD
		velocity = Vector2.ZERO
		$CollisionShape2D.set_deferred("disabled", true)
		anim.modulate = Color.WHITE
		if anim.sprite_frames.has_animation("death"):
			anim.play("death")
		else:
			queue_free()
		return

	await get_tree().create_timer(0.1).timeout
	if is_inside_tree() and state != State.DEAD:
		anim.modulate = Color.WHITE


# ---------- helpers ----------

func _set_no_loop(anim_name: StringName) -> void:
	if anim.sprite_frames != null and anim.sprite_frames.has_animation(anim_name):
		anim.sprite_frames.set_animation_loop(anim_name, false)


func _play_if_exists(anim_name: StringName) -> bool:
	if anim.sprite_frames != null and anim.sprite_frames.has_animation(anim_name):
		anim.play(anim_name)
		return true
	return false