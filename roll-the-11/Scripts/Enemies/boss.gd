extends CharacterBody2D

enum State { CHASE, DASH, SLAM, VOLLEY, DEAD }

## boss_sheet.png (48x48 cells: row 0 = walk, row 1 = attack, row 2 = death).
@export var sheet: Texture2D
@export var boss_name: String = "VAMPIRE LORD"
@export var max_health: int = 80
@export var speed: float = 42.0
## Points the player gets for the kill.
@export var score_value: int = 500

@export_group("Slam attack")
## Starts a slam when the player is this close.
@export var slam_range: float = 46.0
## Radius of the red warning circle and of the damage.
@export var slam_radius: float = 64.0
@export var slam_damage: int = 2
## Seconds the red circle grows before the slam lands (the player's time to run).
@export var slam_windup: float = 0.7
@export var slam_recovery: float = 0.4
@export var slam_cooldown: float = 2.2

@export_group("Shadow Dash")
@export var dash_min_range: float = 85.0
@export var dash_max_range: float = 240.0
@export var dash_speed: float = 290.0
@export var dash_windup: float = 0.45
@export var dash_duration: float = 0.28
@export var dash_cooldown: float = 4.5
@export var dash_contact_damage: int = 1

@export_group("Fireball volley")
## The fireball scene (same one the imp uses).
@export var fireball_scene: PackedScene
@export var volley_count: int = 10
## Seconds between volleys.
@export var volley_interval: float = 4.0
@export var fireball_speed: float = 130.0
@export var fireball_damage: int = 1

@export_group("Enrage (below 50% health)")
@export var enrage_speed_multiplier: float = 1.5
@export var enrage_volley_interval: float = 2.5
@export var enrage_nova_radius: float = 95.0

@export_group("Feedback")
@export var show_health_bar: bool = true
@export var hit_shake_strength: float = 2.0
@export var hit_camera_shake: float = 1.0
@export var knockback_strength: float = 60.0
@export var slam_sound: AudioStream
@export var dash_sound: AudioStream
@export var roar_sound: AudioStream
@export var death_sound: AudioStream

# Sheet layout
const CELL := Vector2i(48, 48)
# The slam happens around the boss's feet, not its sprite center.
const FEET_OFFSET := Vector2(0, 10)

var health: int
var state: State = State.CHASE
var player: Node2D = null

var _enraged: bool = false
var _slam_cd: float = 1.0
var _volley_cd: float = 1.2
var _dash_cd: float = 3.2
var _volley_pattern_index: int = 0

var _slam_progress: float = 0.0   # 0..1 while winding up
var _shock_t: float = 0.0         # >0 while the slam shockwave is showing
var _nova_t: float = 0.0          # >0 while the enrage blood nova expands

var _dash_dir: Vector2 = Vector2.ZERO
var _dash_telegraphing: bool = false
var _dash_active: bool = false
var _dash_hit_dealt: bool = false
var _ghost_timer: float = 0.0

var _knockback: Vector2 = Vector2.ZERO
var _anim_rest_pos: Vector2
var _shake_tween: Tween
var _bar: ProgressBar
var _bar_fill: StyleBoxFlat

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D


func _ready() -> void:
	health = max_health
	add_to_group("enemies")
	player = get_tree().get_first_node_in_group("player") as Node2D
	_anim_rest_pos = anim.position

	if fireball_scene == null:
		push_warning("Boss: 'fireball_scene' is not assigned in the Inspector.")

	_build_animations()
	if show_health_bar:
		_build_health_bar()
	anim.animation_finished.connect(_on_anim_finished)
	_play("walk")

	# Entrance: the whole screen feels it.
	get_tree().call_group("camera_shake", "shake", 6.0, 0.5)
	_play_sound(roar_sound)


# ------------------------------------------------------------ setup
func _build_animations() -> void:
	if anim.sprite_frames != null and anim.sprite_frames.has_animation("walk"):
		return

	if sheet == null:
		push_warning("Boss: assign boss_sheet.png to the Sheet slot in the Inspector.")
		return

	var frames := SpriteFrames.new()
	frames.remove_animation("default")

	_add_row(frames, "walk", 0, 4, 6.0, true)
	_add_row(frames, "attack", 1, 4, 6.0, false)
	_add_row(frames, "death", 2, 5, 8.0, false)
	anim.sprite_frames = frames


func _add_row(frames: SpriteFrames, anim_name: String, row: int, count: int, fps: float, loop: bool) -> void:
	frames.add_animation(anim_name)
	frames.set_animation_speed(anim_name, fps)
	frames.set_animation_loop(anim_name, loop)
	for i in count:
		var tex := AtlasTexture.new()
		tex.atlas = sheet
		tex.region = Rect2(i * CELL.x, row * CELL.y, CELL.x, CELL.y)
		frames.add_frame(anim_name, tex)


func _build_health_bar() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.offset_left = -210.0
	box.offset_right = 210.0
	box.offset_top = 18.0

	var label := Label.new()
	label.text = boss_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	box.add_child(label)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(420, 18)
	_bar.show_percentage = false
	_bar.max_value = max_health
	_bar.value = max_health
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.04, 0.08, 0.85)
	bg.set_border_width_all(2)
	bg.border_color = Color(0.1, 0.1, 0.18)
	_bar_fill = StyleBoxFlat.new()
	_bar_fill.bg_color = Color(0.78, 0.12, 0.2)
	_bar.add_theme_stylebox_override("background", bg)
	_bar.add_theme_stylebox_override("fill", _bar_fill)
	box.add_child(_bar)


# ------------------------------------------------------------ behaviour
func _process(delta: float) -> void:
	if state == State.SLAM or _dash_telegraphing or _shock_t > 0.0 or _nova_t > 0.0 or _enraged:
		queue_redraw()
	if _shock_t > 0.0:
		_shock_t = maxf(_shock_t - delta, 0.0)
	if _nova_t > 0.0:
		_nova_t = maxf(_nova_t - delta, 0.0)


func _physics_process(delta: float) -> void:
	var kb := _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, 500.0 * delta)
	_slam_cd -= delta
	_volley_cd -= delta
	_dash_cd -= delta

	# Handle active Shadow Dash movement
	if state == State.DASH:
		if _dash_active:
			var spd := dash_speed * (1.2 if _enraged else 1.0)
			velocity = _dash_dir * spd
			move_and_slide()

			_ghost_timer -= delta
			if _ghost_timer <= 0.0:
				_ghost_timer = 0.04
				_spawn_afterimage()

			# Deal contact damage once during the dash
			if not _dash_hit_dealt and is_instance_valid(player):
				var d := player.global_position.distance_to(global_position + FEET_OFFSET)
				if d <= 26.0 and player.has_method("take_damage"):
					_dash_hit_dealt = true
					player.take_damage(dash_contact_damage)
		else:
			velocity = Vector2.ZERO
			move_and_slide()
		return

	if state != State.CHASE:
		velocity = kb
		move_and_slide()
		return

	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D
		velocity = kb
		move_and_slide()
		return

	var to_player := player.global_position - (global_position + FEET_OFFSET)
	var dist := to_player.length()
	if absf(to_player.x) > 4.0:
		anim.flip_h = to_player.x < 0.0

	# 1. Ranged pressure: Fireball Volley (checked before Shadow Dash so it isn't starved out)
	if _volley_cd <= 0.0 and fireball_scene != null and dist > slam_range:
		_start_volley()
		return

	# 2. Close range: Ground Slam
	if dist <= slam_range and _slam_cd <= 0.0:
		_start_slam()
		return

	# 3. Mid-to-long range: Shadow Dash gap-closer
	if _dash_cd <= 0.0 and dist >= dash_min_range and dist <= dash_max_range:
		_start_dash(to_player.normalized())
		return

	var move_speed := speed * (enrage_speed_multiplier if _enraged else 1.0)
	if dist > slam_range * 0.8:
		velocity = to_player.normalized() * move_speed + kb
	else:
		velocity = kb
	move_and_slide()
	_play("walk")


func _start_dash(dir: Vector2) -> void:
	state = State.DASH
	_dash_dir = dir
	_dash_telegraphing = true
	_dash_active = false
	_dash_hit_dealt = false
	_hold_frame("attack", 0)
	anim.modulate = Color(1.4, 0.4, 0.6)
	queue_redraw()

	var windup := dash_windup * (0.75 if _enraged else 1.0)
	await get_tree().create_timer(windup, false).timeout
	if not is_inside_tree() or state != State.DASH:
		_dash_telegraphing = false
		return

	# Lunge forward!
	_dash_telegraphing = false
	_dash_active = true
	_ghost_timer = 0.0
	_hold_frame("attack", 2)
	anim.modulate = Color.WHITE
	_play_sound(dash_sound if dash_sound != null else slam_sound)
	get_tree().call_group("camera_shake", "shake", 3.5, 0.2)

	await get_tree().create_timer(dash_duration, false).timeout
	if not is_inside_tree() or state != State.DASH:
		_dash_active = false
		return

	_dash_active = false
	_dash_cd = dash_cooldown * (0.7 if _enraged else 1.0)

	# If the dash landed right next to the player and slam is ready, chain straight into a Slam!
	if is_instance_valid(player) and _slam_cd <= 0.4:
		var d := player.global_position.distance_to(global_position + FEET_OFFSET)
		if d <= slam_range * 1.15:
			_start_slam()
			return

	state = State.CHASE
	_play("walk")


func _start_slam() -> void:
	state = State.SLAM
	velocity = Vector2.ZERO
	_slam_progress = 0.0
	_hold_frame("attack", 1)   # arms up

	var windup := slam_windup * (0.8 if _enraged else 1.0)
	var t := create_tween()
	t.tween_property(self, "_slam_progress", 1.0, windup)

	await get_tree().create_timer(windup, false).timeout
	if not is_inside_tree() or state != State.SLAM:
		return

	# SLAM!
	_hold_frame("attack", 3)
	_shock_t = 0.3
	_slam_progress = 1.0
	get_tree().call_group("camera_shake", "shake", 7.0, 0.35)
	_play_sound(slam_sound)
	if is_instance_valid(player):
		var d := player.global_position.distance_to(global_position + FEET_OFFSET)
		if d <= slam_radius and player.has_method("take_damage"):
			player.take_damage(slam_damage)

	# Enraged slams also shoot 4 cardinal shock-fireballs!
	if _enraged and fireball_scene != null:
		_fire_custom_ring(4, PI * 0.25, fireball_speed * 0.9)

	await get_tree().create_timer(slam_recovery, false).timeout
	if not is_inside_tree() or state != State.SLAM:
		return
	_slam_progress = 0.0
	state = State.CHASE
	_slam_cd = slam_cooldown
	_play("walk")


func _start_volley() -> void:
	state = State.VOLLEY
	velocity = Vector2.ZERO
	_hold_frame("attack", 1)   # arms up

	await get_tree().create_timer(0.55, false).timeout
	if not is_inside_tree() or state != State.VOLLEY:
		return

	_hold_frame("attack", 3)
	var use_spiral := (_volley_pattern_index % 2 == 1)
	_volley_pattern_index += 1

	if use_spiral:
		# Sweeping spiral burst
		var shots := volley_count + (4 if _enraged else 0)
		var base_angle := (player.global_position - global_position).angle() if is_instance_valid(player) else 0.0
		for i in shots:
			if not is_inside_tree() or state != State.VOLLEY:
				return
			var angle := base_angle + float(i) * (TAU / float(shots)) * 1.5
			_spawn_single_fireball(Vector2.RIGHT.rotated(angle), fireball_speed * 1.1)
			await get_tree().create_timer(0.055, false).timeout
	else:
		# Classic 360 ring (+ staggered second ring when enraged)
		_fire_ring(0.0)
		if _enraged:
			await get_tree().create_timer(0.32, false).timeout
			if not is_inside_tree() or state != State.VOLLEY:
				return
			_fire_ring(PI / float(maxi(volley_count, 1)))

	await get_tree().create_timer(0.4, false).timeout
	if not is_inside_tree() or state != State.VOLLEY:
		return
	state = State.CHASE
	_volley_cd = enrage_volley_interval if _enraged else volley_interval
	_play("walk")


func _fire_ring(angle_offset: float) -> void:
	_fire_custom_ring(maxi(volley_count, 1), angle_offset, fireball_speed)


func _fire_custom_ring(count: int, angle_offset: float, spd: float) -> void:
	for i in count:
		var dir := Vector2.RIGHT.rotated(angle_offset + TAU * float(i) / float(count))
		_spawn_single_fireball(dir, spd)


func _spawn_single_fireball(dir: Vector2, spd: float) -> void:
	if fireball_scene == null:
		return
	var node := fireball_scene.instantiate()
	var fireball := node as Node2D
	if fireball == null:
		node.queue_free()
		return
	if "direction" in fireball:
		fireball.direction = dir
	if "speed" in fireball:
		fireball.speed = spd
	if "damage" in fireball:
		fireball.damage = fireball_damage
	fireball.global_position = global_position + Vector2(0, -2)
	get_tree().current_scene.add_child(fireball)


func _enrage() -> void:
	_enraged = true
	_nova_t = 0.45
	_dash_cd = 0.5   # Ready to dash soon after transforming
	anim.self_modulate = Color(1.0, 0.65, 0.65)
	if _bar_fill != null:
		_bar_fill.bg_color = Color(1.0, 0.35, 0.1)

	# Blood Nova pushback if the player is hugging the boss
	if is_instance_valid(player):
		var offset := player.global_position - (global_position + FEET_OFFSET)
		if offset.length() <= enrage_nova_radius and player.has_method("take_damage"):
			player.take_damage(1)

	_crimson_flash()
	get_tree().call_group("camera_shake", "shake", 10.0, 0.65)
	_play_sound(roar_sound)


# ------------------------------------------------------------ damage
func take_damage(amount: int, hit_from: Vector2 = Vector2.INF) -> void:
	if state == State.DEAD:
		return

	health -= amount
	anim.modulate = Color(1.0, 0.3, 0.3)
	_shake_sprite()
	_apply_knockback(hit_from)
	get_tree().call_group("camera_shake", "shake", hit_camera_shake, 0.12)

	if _bar != null:
		create_tween().tween_property(_bar, "value", float(maxi(health, 0)), 0.2)

	if health <= 0:
		_die()
		return

	if not _enraged and health * 2 <= max_health:
		_enrage()

	await get_tree().create_timer(0.08, false).timeout
	if is_inside_tree() and state != State.DEAD and not _dash_telegraphing:
		anim.modulate = Color.WHITE


func _die() -> void:
	state = State.DEAD
	velocity = Vector2.ZERO
	_slam_progress = 0.0
	_dash_telegraphing = false
	_dash_active = false
	queue_redraw()
	get_tree().call_group("game_stats", "add_kill", score_value)
	$CollisionShape2D.set_deferred("disabled", true)
	get_tree().call_group("enemy_projectiles", "queue_free")
	get_tree().call_group("camera_shake", "shake", 12.0, 0.8)
	_play_sound(death_sound)
	anim.modulate = Color.WHITE
	anim.self_modulate = Color.WHITE
	if not _play("death", true):
		queue_free()


func is_dead() -> bool:
	return state == State.DEAD


func _on_anim_finished() -> void:
	if state == State.DEAD and anim.animation == "death":
		queue_free()


func _apply_knockback(hit_from: Vector2) -> void:
	var origin := hit_from
	if not origin.is_finite():
		origin = player.global_position if is_instance_valid(player) else global_position
	var dir := global_position - origin
	if dir.length() < 0.1:
		dir = Vector2.RIGHT.rotated(randf() * TAU)
	_knockback = dir.normalized() * knockback_strength


func _shake_sprite() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	var steps := 5
	_shake_tween = create_tween()
	for i in steps:
		var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * hit_shake_strength * (1.0 - float(i) / steps)
		_shake_tween.tween_property(anim, "position", _anim_rest_pos + jitter, 0.03)
	_shake_tween.tween_property(anim, "position", _anim_rest_pos, 0.03)


# ------------------------------------------------------------ visual polish
func _spawn_afterimage() -> void:
	if anim.sprite_frames == null:
		return
	var tex := anim.sprite_frames.get_frame_texture(anim.animation, anim.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.flip_h = anim.flip_h
	ghost.global_position = anim.global_position
	ghost.scale = anim.global_scale
	ghost.modulate = Color(0.95, 0.15, 0.35, 0.65)
	ghost.z_index = z_index - 1
	get_tree().current_scene.add_child(ghost)

	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.25)
	tw.tween_callback(ghost.queue_free)


func _crimson_flash() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 35
	get_tree().current_scene.add_child(layer)

	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(0.85, 0.05, 0.15, 0.32)
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var tw := layer.create_tween()
	tw.tween_property(rect, "color:a", 0.0, 0.4)
	tw.tween_callback(layer.queue_free)


# ------------------------------------------------------------ drawing
func _draw() -> void:
	var c := FEET_OFFSET

	# Phase 2 pulsing crimson aura under the boss
	if _enraged and state != State.DEAD:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		draw_circle(c, 22.0 + pulse * 6.0, Color(0.9, 0.1, 0.2, 0.18 + 0.10 * pulse))
		draw_arc(c, 24.0 + pulse * 6.0, 0.0, TAU, 48, Color(1.0, 0.2, 0.3, 0.45), 1.5)

	# Shadow Dash telegraph line
	if _dash_telegraphing:
		var end_pt := c + _dash_dir * (dash_speed * dash_duration)
		draw_line(c, end_pt, Color(1.0, 0.15, 0.3, 0.45), 14.0)
		draw_line(c, end_pt, Color(1.0, 0.7, 0.75, 0.85), 2.0)

	# Slam telegraph & impact shockwave
	if state == State.SLAM and _shock_t <= 0.0:
		var p := _slam_progress
		draw_circle(c, slam_radius, Color(1.0, 0.1, 0.1, 0.10 + 0.12 * p))
		draw_arc(c, slam_radius, 0.0, TAU, 64, Color(1.0, 0.25, 0.2, 0.9), 2.0)
		draw_circle(c, slam_radius * p, Color(1.0, 0.15, 0.1, 0.30))
	elif _shock_t > 0.0:
		var k := 1.0 - _shock_t / 0.3
		draw_arc(c, slam_radius * (0.6 + 0.6 * k), 0.0, TAU, 64, Color(1.0, 0.9, 0.7, 1.0 - k), 5.0)

	# Enrage Blood Nova shockwave
	if _nova_t > 0.0:
		var nk := 1.0 - _nova_t / 0.45
		draw_arc(c, enrage_nova_radius * nk, 0.0, TAU, 64, Color(1.0, 0.15, 0.25, 1.0 - nk), 6.0)


# ------------------------------------------------------------ helpers
func _play(anim_name: String, restart: bool = false) -> bool:
	if anim.sprite_frames == null or not anim.sprite_frames.has_animation(anim_name):
		return false
	if restart:
		anim.stop()
		anim.frame = 0
		anim.play(anim_name)
	elif anim.animation != anim_name or not anim.is_playing():
		anim.play(anim_name)
	return true


func _hold_frame(anim_name: String, frame: int) -> void:
	if anim.sprite_frames == null or not anim.sprite_frames.has_animation(anim_name):
		return
	anim.stop()
	anim.animation = anim_name
	anim.frame = frame


func _play_sound(stream: AudioStream) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.finished.connect(p.queue_free)
	get_tree().current_scene.add_child(p)
	p.play()