class_name WeaponData
extends Resource

## The rolled number (1-11) that gives this weapon. 11 = the OP one.
@export_range(1, 11) var number: int = 1
@export var display_name: String = "Weapon"
@export var damage: int = 1
@export var fire_rate: float = 1.0
## The actual weapon scene your player spawns/equips.
@export var weapon_scene: PackedScene