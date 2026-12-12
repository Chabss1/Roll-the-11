class_name BossFireball
extends Area2D

@export_group("Sprite Sheet Animation")
## 4-frame horizontal strip (or grid) used if AnimatedSprite2D has no matching animation.
@export var sheet: Texture2D
@export var h_frames: int = 4
@export var v_frames: int = 1
@export var anim_name: String = "fire"
@export var anim_fps: float = 12.0
@export var sprite_angle_offset_degrees: float = -90.0
@export var fix_upside_down: bool = true

var direction: Vector2 = Vector2.ZERO:
	set(value):
		direction = value
		if is_node_ready():
			_update_orientation()

var speed: float = 160.0
var damage: int = 1
var lifetime: float = 4.0

var _spawn_grace: float = 0.05

@onready var sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D


func _ready() -> void:
	add_to_group("enemy_projectiles")
	body_entered.connect(_on_body_entered)

	var notifier := get_node_or_null("VisibleOnScreenNotifier2D") as VisibleOnScreenNotifier2D
	if notifier != null:
		notifier.screen_exited.connect(queue_free)

	_setup_animation()
	_update_orientation()


func _process(delta: float) -> void:
	if _spawn_grace > 0.0:
		_spawn_grace -= delta

	if direction == Vector2.ZERO:
		return

	position += direction * speed * delta
	_update_orientation()

	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("enemies"):
		return

	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage)
		queue_free()
		return

	if _spawn_grace > 0.0:
		return

	queue_free()


func _setup_animation() -> void:
	if sprite == null:
		return

	# Build from the sprite sheet if no SpriteFrames or animation exists yet
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim_name):
		if sheet != null:
			var frames := sprite.sprite_frames if sprite.sprite_frames != null else SpriteFrames.new()
			if frames.has_animation("default") and frames.get_frame_count("default") == 0:
				frames.remove_animation("default")
			if not frames.has_animation(anim_name):
				frames.add_animation(anim_name)
			frames.clear(anim_name)
			frames.set_animation_speed(anim_name, anim_fps)
			frames.set_animation_loop(anim_name, true)

			var cols := maxi(h_frames, 1)
			var rows := maxi(v_frames, 1)
			var cell_w := float(sheet.get_width()) / float(cols)
			var cell_h := float(sheet.get_height()) / float(rows)

			for r in rows:
				for c in cols:
					var atlas := AtlasTexture.new()
					atlas.atlas = sheet
					atlas.region = Rect2(c * cell_w, r * cell_h, cell_w, cell_h)
					frames.add_frame(anim_name, atlas)

			sprite.sprite_frames = frames

	if sprite.sprite_frames == null:
		return

	if sprite.sprite_frames.has_animation(anim_name):
		sprite.play(anim_name)
	else:
		var names := sprite.sprite_frames.get_animation_names()
		if not names.is_empty():
			sprite.play(names[0])


func _update_orientation() -> void:
	if direction == Vector2.ZERO:
		return

	rotation = direction.angle() + deg_to_rad(sprite_angle_offset_degrees)
	if sprite != null and fix_upside_down:
		sprite.flip_v = direction.x < 0.0