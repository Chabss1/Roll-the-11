extends CanvasLayer

@export var roll_manager: RollManager
@export var die_color: Color = Color(0.96, 0.96, 0.98)
@export var eleven_color: Color = Color(1.0, 0.24, 0.94)
@export var flash_color: Color = Color(1.0, 0.35, 0.96, 0.75)

@export_group("11 Event Juice")
@export var hitstop_scale: float = 0.2
@export var hitstop_duration: float = 0.25
@export var camera_punch_zoom: Vector2 = Vector2(1.12, 1.12)
@export var camera_punch_duration: float = 0.35
@export var eleven_glow_color: Color = Color(1.0, 0.25, 0.95, 1.0)
@export var eleven_trail_color: Color = Color(1.0, 0.2, 0.92, 0.85)

@export_group("Audio & Low Rolls")
@export var low_roll_threshold: int = 2
@export var low_roll_sfx: AudioStream
@export var eleven_sfx: AudioStream
## Short click played on every flicker of the die while spinning (e.g. dice_tick.wav).
@export var tick_sfx: AudioStream
@export var tick_volume_db: float = -6.0
@export var music_bus_name: String = "Music"
@export var music_boost_db: float = 4.0
@export var distortion_effect_index: int = -1

const DARK := Color(0.1, 0.1, 0.18)

@onready var _root: Control = $Root
@onready var _title: Label = $Root/Center/Box/Title
@onready var _die: PanelContainer = $Root/Center/Box/Die
@onready var _number: Label = $Root/Center/Box/Die/Number
@onready var _icon: TextureRect = $Root/Center/Box/Icon
@onready var _weapon_name: Label = $Root/Center/Box/WeaponName

var _die_style: StyleBoxFlat
var _flash_rect: ColorRect
var _sfx_player: AudioStreamPlayer
var _tick_player: AudioStreamPlayer
var _active: bool = false
var _eleven_wave_active: bool = false
var _base_music_db: float = 0.0
var _pop_tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_die_style = (_die.get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
	_die.add_theme_stylebox_override("panel", _die_style)
	_die.pivot_offset = _die.custom_minimum_size / 2.0

	_setup_flash_overlay()
	_setup_sfx_player()
	_capture_music_baseline()

	_root.visible = false

	if roll_manager == null:
		push_warning("RollUI: assign the RollManager in the Inspector.")
		return

	roll_manager.spin_tick.connect(_on_spin_tick)
	roll_manager.weapon_rolled.connect(_on_weapon_rolled)

	var parent := get_parent()
	if parent != null:
		if parent.has_signal("wave_started") and not parent.wave_started.is_connected(_on_wave_started):
			parent.wave_started.connect(_on_wave_started)
		if parent.has_signal("wave_cleared") and not parent.wave_cleared.is_connected(_on_wave_cleared):
			parent.wave_cleared.connect(_on_wave_cleared)


func _exit_tree() -> void:
	# Never leave slow-motion or boosted music behind when the scene is left or restarted.
	Engine.time_scale = 1.0
	_set_eleven_audio_state(false)


func _setup_flash_overlay() -> void:
	_flash_rect = ColorRect.new()
	_flash_rect.name = "ScreenFlash"
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(flash_color.r, flash_color.g, flash_color.b, 0.0)
	add_child(_flash_rect)


func _setup_sfx_player() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "RollSfxPlayer"
	_sfx_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_sfx_player)

	# Separate player for the ticks so they never cut off the result sound.
	_tick_player = AudioStreamPlayer.new()
	_tick_player.name = "RollTickPlayer"
	_tick_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_tick_player)


func _capture_music_baseline() -> void:
	var bus_idx := AudioServer.get_bus_index(music_bus_name)
	if bus_idx >= 0:
		_base_music_db = AudioServer.get_bus_volume_db(bus_idx)


func _begin() -> void:
	_active = true
	_root.visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.12)

	_title.text = "ROLLING..."
	_die_style.bg_color = die_color
	_number.add_theme_color_override("font_color", DARK)
	_icon.modulate.a = 0.0
	_weapon_name.modulate.a = 0.0


func _on_spin_tick(number: int) -> void:
	if not _active:
		_begin()
	_number.text = str(number)
	_play_tick()
	_die.rotation_degrees = randf_range(-14.0, 14.0)
	_pop(1.12, 0.06)


func _on_weapon_rolled(number: int, weapon: WeaponData) -> void:
	if not _active:
		_begin()

	var is_eleven := number == 11
	_number.text = str(number)
	_die.rotation_degrees = 0.0
	_title.text = "CRANKED TO 11!!!" if is_eleven else "YOU ROLLED"
	_die_style.bg_color = eleven_color if is_eleven else die_color
	_number.add_theme_color_override("font_color", Color.WHITE if is_eleven else DARK)
	_pop(1.5 if is_eleven else 1.3, 0.35)

	if weapon != null:
		_icon.texture = weapon.icon
		_weapon_name.text = weapon.display_name
	else:
		_icon.texture = null
		_weapon_name.text = "No weapon"
	_icon.modulate.a = 1.0
	_weapon_name.modulate.a = 1.0

	if is_eleven:
		_trigger_eleven_event()
	elif number <= low_roll_threshold:
		_trigger_low_roll_event()

	_finish()


func _trigger_eleven_event() -> void:
	_eleven_wave_active = true

	# 1. Screen flash + camera shake + camera punch-in
	_play_screen_flash(flash_color, 0.35)
	get_tree().call_group("camera_shake", "shake", 6.0, 0.45)
	_punch_camera()

	# 2. Brief slow-motion hitstop
	_do_slow_mo_hitstop()

	# 3. Persistent magenta glow on player & magenta trail on bullets for the wave
	_set_eleven_wave_visuals(true)

	# 4. Boost music & enable distortion layer for the 11 wave
	_set_eleven_audio_state(true)
	if eleven_sfx != null:
		_play_sfx(eleven_sfx)


func _trigger_low_roll_event() -> void:
	_pop(0.88, 0.22)
	if low_roll_sfx != null:
		_play_sfx(low_roll_sfx)


func _play_screen_flash(color: Color, duration: float) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_rect.color = color
	_flash_tween = create_tween()
	_flash_tween.set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, duration)


func _punch_camera() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var original_zoom := cam.zoom
	var t := create_tween()
	t.set_ignore_time_scale(true)
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(cam, "zoom", original_zoom * camera_punch_zoom, camera_punch_duration * 0.4)
	t.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(cam, "zoom", original_zoom, camera_punch_duration * 0.6)


func _do_slow_mo_hitstop() -> void:
	Engine.time_scale = hitstop_scale
	await get_tree().create_timer(hitstop_duration, true, false, true).timeout
	# Always restore. (Before, it stayed slow if the game was paused at this moment.)
	Engine.time_scale = 1.0


func _set_eleven_wave_visuals(enabled: bool) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		if player.has_method("set_eleven_glow"):
			player.call("set_eleven_glow", enabled, eleven_glow_color)
		elif player is CanvasItem:
			(player as CanvasItem).modulate = eleven_glow_color if enabled else Color.WHITE

	get_tree().call_group("bullets", "set_eleven_trail", enabled, eleven_trail_color)


func _set_eleven_audio_state(enabled: bool) -> void:
	var bus_idx := AudioServer.get_bus_index(music_bus_name)
	if bus_idx < 0:
		return

	AudioServer.set_bus_volume_db(
		bus_idx,
		_base_music_db + music_boost_db if enabled else _base_music_db
	)

	if distortion_effect_index >= 0 and distortion_effect_index < AudioServer.get_bus_effect_count(bus_idx):
		AudioServer.set_bus_effect_enabled(bus_idx, distortion_effect_index, enabled)


func _play_sfx(stream: AudioStream) -> void:
	_sfx_player.stream = stream
	_sfx_player.play()


func _play_tick() -> void:
	if tick_sfx == null:
		return
	_tick_player.stream = tick_sfx
	_tick_player.volume_db = tick_volume_db
	_tick_player.pitch_scale = randf_range(0.92, 1.1)
	_tick_player.play()


func _on_wave_started(_wave: int) -> void:
	if _eleven_wave_active:
		_set_eleven_wave_visuals(true)
		_set_eleven_audio_state(true)


func _on_wave_cleared(_wave: int) -> void:
	if _eleven_wave_active:
		_eleven_wave_active = false
		_set_eleven_wave_visuals(false)
		_set_eleven_audio_state(false)


func _finish() -> void:
	var hold := maxf(roll_manager.result_hold_time - 0.2, 0.1)
	await get_tree().create_timer(hold, true).timeout

	var t := create_tween()
	t.set_ignore_time_scale(true)
	t.tween_property(_root, "modulate:a", 0.0, 0.2)
	await t.finished

	_root.visible = false
	_active = false


func _pop(from_scale: float, time: float) -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_die.scale = Vector2.ONE * from_scale
	_pop_tween = create_tween()
	_pop_tween.set_ignore_time_scale(true)
	_pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_die, "scale", Vector2.ONE, time)