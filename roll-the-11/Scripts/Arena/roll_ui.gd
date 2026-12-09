extends CanvasLayer
## The roll screen: a die that flickers through numbers, lands on the result,
## then shows the weapon you got. Attach this to the ROOT (RollUI) of roll_ui.tscn.
## In the arena scene, drag the RollManager node into the "Roll Manager" slot.
##
## Expected node layout (already set up in roll_ui.tscn):
##   RollUI (CanvasLayer)
##   '- Root (Control)
##      |- Dim (ColorRect)
##      '- Center (CenterContainer)
##         '- Box (VBoxContainer)
##            |- Title (Label)
##            |- Die (PanelContainer)
##            |  '- Number (Label)
##            |- Icon (TextureRect)
##            '- WeaponName (Label)

@export var roll_manager: RollManager
@export var die_color: Color = Color(0.96, 0.96, 0.98)
@export var eleven_color: Color = Color(1.0, 0.24, 0.94)

const DARK := Color(0.1, 0.1, 0.18)

@onready var _root: Control = $Root
@onready var _title: Label = $Root/Center/Box/Title
@onready var _die: PanelContainer = $Root/Center/Box/Die
@onready var _number: Label = $Root/Center/Box/Die/Number
@onready var _icon: TextureRect = $Root/Center/Box/Icon
@onready var _weapon_name: Label = $Root/Center/Box/WeaponName

var _die_style: StyleBoxFlat
var _active: bool = false
var _pop_tween: Tween


func _ready() -> void:
	# Own copy of the die style so changing its color never edits the saved resource.
	_die_style = (_die.get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
	_die.add_theme_stylebox_override("panel", _die_style)
	_die.pivot_offset = _die.custom_minimum_size / 2.0

	_root.visible = false

	if roll_manager == null:
		push_warning("RollUI: assign the RollManager in the Inspector.")
		return
	roll_manager.spin_tick.connect(_on_spin_tick)
	roll_manager.weapon_rolled.connect(_on_weapon_rolled)


func _begin() -> void:
	_active = true
	_root.visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.12)

	_title.text = "ROLLING..."
	_die_style.bg_color = die_color
	_number.add_theme_color_override("font_color", DARK)
	# Hidden while spinning, but still takes up space so nothing jumps around.
	_icon.modulate.a = 0.0
	_weapon_name.modulate.a = 0.0


func _on_spin_tick(number: int) -> void:
	if not _active:
		_begin()
	_number.text = str(number)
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
		get_tree().call_group("camera_shake", "shake", 5.0, 0.4)

	_finish()


func _finish() -> void:
	# The RollManager holds the result on screen for result_hold_time, so fade out with it.
	var hold := maxf(roll_manager.result_hold_time - 0.2, 0.1)
	await get_tree().create_timer(hold).timeout

	var t := create_tween()
	t.tween_property(_root, "modulate:a", 0.0, 0.2)
	await t.finished

	_root.visible = false
	_active = false


func _pop(from_scale: float, time: float) -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_die.scale = Vector2.ONE * from_scale
	_pop_tween = create_tween()
	_pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_die, "scale", Vector2.ONE, time)