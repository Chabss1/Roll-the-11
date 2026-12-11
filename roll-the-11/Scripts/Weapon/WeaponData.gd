class_name WeaponData
extends Resource

@export_range(1, 11) var number: int = 1
@export var display_name: String = "Weapon"

@export var icon: Texture2D

@export_group("Scenes")

@export var weapon_scene: PackedScene

@export var projectile_scene: PackedScene

@export_group("Sound")
@export var shoot_sound: AudioStream
@export var sound_volume_db: float = 0.0

@export_range(0.0, 0.5) var sound_pitch_variation: float = 0.08

@export_group("Stats")
@export var damage: int = 1
@export var fire_rate: float = 1.5
@export var projectiles: int = 1
@export var spread_degrees: float = 0.0
@export var projectile_speed: float = 400.0
@export var pierce: int = 0
@export var attack_range: float = 300.0

@export_group("Fallback bullet (only if no Projectile Scene)")
@export var projectile_radius: float = 5.0
@export var projectile_color: Color = Color(1.0, 0.9, 0.3)