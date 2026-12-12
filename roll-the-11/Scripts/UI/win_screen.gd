class_name WinScreen
extends CanvasLayer

const MAIN_MENU_SCENE := "res://Scenes/UI/title_screen.tscn"


@export var arena: Node
@export var fade_duration: float = 0.35
@export var pause_on_win: bool = true

@onready var _overlay: ColorRect = get_node_or_null("Overlay") as ColorRect
@onready var _card: Control = get_node_or_null("Center/Card") as Control
@onready var _title_label: Label = get_node_or_null("Center/Card/Margin/VBox/TitleLabel") as Label
@onready var _subtitle_label: Label = get_node_or_null("Center/Card/Margin/VBox/SubtitleLabel") as Label
@onready var _stats_label: Label = get_node_or_null("Center/Card/Margin/VBox/StatsLabel") as Label
@onready var _restart_button: Button = get_node_or_null("Center/Card/Margin/VBox/Buttons/RestartButton") as Button
@onready var _main_menu_button: Button = get_node_or_null("Center/Card/Margin/VBox/Buttons/MainMenuButton") as Button

var _shown: bool = false


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    visible = false

    if _restart_button != null:
        _restart_button.pressed.connect(_on_restart_pressed)

    if _main_menu_button != null:
        _main_menu_button.pressed.connect(_on_main_menu_pressed)

    _connect_to_arena()


func _connect_to_arena() -> void:
    var target := arena
    if target == null and get_parent() != null and get_parent().has_signal("game_won"):
        target = get_parent()
    if target == null and get_tree().current_scene != null:
        if get_tree().current_scene.has_signal("game_won"):
            target = get_tree().current_scene
        else:
            target = _find_node_with_signal(get_tree().current_scene, "game_won")

    if target != null and target.has_signal("game_won") and not target.game_won.is_connected(show_win_screen):
        target.game_won.connect(show_win_screen)


func _find_node_with_signal(root: Node, sig_name: String) -> Node:
    for child in root.get_children():
        if child.has_signal(sig_name):
            return child
        var found := _find_node_with_signal(child, sig_name)
        if found != null:
            return found
    return null


func show_win_screen() -> void:
    if _shown:
        return
    _shown = true

    _stop_player_movement_and_shooting()

    if pause_on_win:
        get_tree().paused = true

    if _title_label != null and _title_label.text.is_empty():
        _title_label.text = "VICTORY!"

    if _subtitle_label != null and _subtitle_label.text.is_empty():
        _subtitle_label.text = "Wave 11 Cleared — Vampire Lord Defeated"

    _refresh_stats_text()

    visible = true
    if _overlay != null:
        var c := _overlay.color
        _overlay.color = Color(c.r, c.g, c.b, 0.0)
    if _card != null:
        _card.modulate.a = 0.0
        _card.scale = Vector2(0.92, 0.92)
        _card.pivot_offset = _card.size * 0.5

    var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    if _overlay != null:
        tw.tween_property(_overlay, "color:a", 0.78, fade_duration)
    if _card != null:
        tw.tween_property(_card, "modulate:a", 1.0, fade_duration)
        tw.tween_property(_card, "scale", Vector2.ONE, fade_duration)

    if _restart_button != null:
        _restart_button.grab_focus()


func _stop_player_movement_and_shooting() -> void:
    var player := get_tree().get_first_node_in_group("player")
    if player == null:
        return

    player.set_meta("victory_locked", true)

    if "velocity" in player:
        player.velocity = Vector2.ZERO
    if player is CharacterBody2D:
        (player as CharacterBody2D).velocity = Vector2.ZERO

    # Stop movement & input processing on the player
    if player is Node:
        player.set_process_input(false)
        player.set_process_unhandled_input(false)

    # Disable weapon controller / shooting nodes if present
    var weapon_ctrl := player.get_node_or_null("WeaponController")
    if weapon_ctrl != null:
        weapon_ctrl.set_meta("victory_locked", true)
        if "can_fire" in weapon_ctrl:
            weapon_ctrl.can_fire = false
        if "can_shoot" in weapon_ctrl:
            weapon_ctrl.can_shoot = false
        if "shooting_enabled" in weapon_ctrl:
            weapon_ctrl.shooting_enabled = false
        weapon_ctrl.set_process(false)
        weapon_ctrl.set_physics_process(false)
        weapon_ctrl.set_process_input(false)
        weapon_ctrl.set_process_unhandled_input(false)


func _refresh_stats_text() -> void:
    if _stats_label == null:
        return

    var stats_node := get_tree().get_first_node_in_group("game_stats")
    if stats_node == null:
        _stats_label.visible = false
        return

    var parts: Array[String] = []
    if "wave" in stats_node:
        parts.append("Wave: %s" % str(stats_node.wave))
    if "score" in stats_node:
        parts.append("Score: %s" % str(stats_node.score))
    elif "total_score" in stats_node:
        parts.append("Score: %s" % str(stats_node.total_score))
    if "kills" in stats_node:
        parts.append("Kills: %s" % str(stats_node.kills))

    if parts.is_empty():
        _stats_label.visible = false
    else:
        _stats_label.text = "  •  ".join(parts)
        _stats_label.visible = true


func _on_restart_pressed() -> void:
    get_tree().paused = false
    get_tree().reload_current_scene()


func _on_main_menu_pressed() -> void:
    get_tree().paused = false
    if ResourceLoader.exists(MAIN_MENU_SCENE):
        get_tree().change_scene_to_file(MAIN_MENU_SCENE)
    else:
        push_warning("WinScreen: scene not found '%s'. Fix MAIN_MENU_SCENE at the top of this script." % MAIN_MENU_SCENE)
        get_tree().reload_current_scene()