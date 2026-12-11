
extends CanvasLayer

@export var arena: Node
@export var wave_sound: AudioStream
@export var boss_wave_sound: AudioStream
@export var font_path: String = "res://Asset/UI/Minecraft.ttf"
@export var final_wave: int = 11
@export var hold_duration: float = 2.0

const BANNER_WIDTH := 320.0
const BANNER_HEIGHT := 56.0

var _banner_panel: PanelContainer
var _title_label: Label
var _sub_label: Label
var _sfx: AudioStreamPlayer
var _tween: Tween


func _ready() -> void:
    layer = 15
    add_to_group("wave_banner")

    _build_ui()

    _sfx = AudioStreamPlayer.new()
    add_child(_sfx)

    var target := arena if arena != null else get_parent()

    if target != null:
        if target.has_signal("wave_announced") and not target.wave_announced.is_connected(show_wave):
            target.wave_announced.connect(show_wave)


func _build_ui() -> void:
    _banner_panel = PanelContainer.new()
    _banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

    _banner_panel.anchor_left = 0.0
    _banner_panel.anchor_right = 0.0
    _banner_panel.anchor_top = 0.16
    _banner_panel.anchor_bottom = 0.16

    _banner_panel.custom_minimum_size = Vector2(BANNER_WIDTH, BANNER_HEIGHT)
    _banner_panel.size = Vector2(BANNER_WIDTH, BANNER_HEIGHT)

    _banner_panel.offset_top = -BANNER_HEIGHT * 0.5
    _banner_panel.offset_bottom = BANNER_HEIGHT * 0.5

    _banner_panel.visible = false

    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.08, 0.08, 0.14, 0.88)

    style.border_width_left = 2
    style.border_width_right = 2
    style.border_width_top = 2
    style.border_width_bottom = 2

    style.border_color = Color(1.0, 0.24, 0.94, 0.9)

    style.corner_radius_top_left = 6
    style.corner_radius_top_right = 6
    style.corner_radius_bottom_left = 6
    style.corner_radius_bottom_right = 6

    style.content_margin_left = 20
    style.content_margin_right = 20
    style.content_margin_top = 8
    style.content_margin_bottom = 8

    _banner_panel.add_theme_stylebox_override("panel", style)

    add_child(_banner_panel)

    var box := VBoxContainer.new()
    box.alignment = BoxContainer.ALIGNMENT_CENTER

    _banner_panel.add_child(box)

    var font: Font = load(font_path) as Font if not font_path.is_empty() and ResourceLoader.exists(font_path) else null

    _title_label = Label.new()
    _title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _title_label.add_theme_font_size_override("font_size", 24)

    if font != null:
        _title_label.add_theme_font_override("font", font)

    box.add_child(_title_label)

    _sub_label = Label.new()
    _sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _sub_label.add_theme_font_size_override("font_size", 12)

    if font != null:
        _sub_label.add_theme_font_override("font", font)

    box.add_child(_sub_label)


func show_wave(wave_num: int) -> void:
    var is_boss := wave_num >= final_wave

    _title_label.text = "WAVE %d" % wave_num

    _title_label.add_theme_color_override(
        "font_color",
        Color(1.0, 0.24, 0.94) if is_boss else Color(1.0, 0.95, 0.4)
    )

    if is_boss:
        _sub_label.text = "FINAL WAVE — BOSS INCOMING!"
    else:
        _sub_label.text = "ROLLING FOR WAVE %d..." % wave_num

    _sub_label.visible = true

    var stream := boss_wave_sound if (is_boss and boss_wave_sound != null) else wave_sound

    if stream != null:
        _sfx.stream = stream
        _sfx.play()

    if _tween != null and _tween.is_valid():
        _tween.kill()

    var viewport_w := get_viewport().get_visible_rect().size.x
    var panel_w := maxf(_banner_panel.size.x, BANNER_WIDTH)
    var center_x := (viewport_w - panel_w) * 0.5

    _banner_panel.size.x = panel_w
    _banner_panel.position.x = -panel_w - 40.0
    _banner_panel.modulate.a = 1.0
    _banner_panel.visible = true

    # Slide into the center.
    _tween = create_tween()

    _tween.tween_property(
        _banner_panel,
        "position:x",
        center_x,
        0.5
    ).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

    # Stay visible for 2 seconds.
    _tween.tween_interval(maxf(hold_duration, 2.0))


func hide_wave() -> void:
    if not _banner_panel.visible:
        return

    if _tween != null and _tween.is_valid():
        _tween.kill()

    var viewport_w := get_viewport().get_visible_rect().size.x

    # Slide out when roulette starts.
    _tween = create_tween()

    _tween.tween_property(
        _banner_panel,
        "position:x",
        viewport_w + 40.0,
        0.4
    ).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

    _tween.tween_callback(func() -> void:
        _banner_panel.visible = false
    )
