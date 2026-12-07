class_name WeaponData
extends Resource

## The rolled number (1-11) that gives this weapon. 11 = the OP one.
@export_range(1, 11) var number: int = 1
@export var display_name: String = "Weapon"
## Shown on the roll screen later.
@export var icon: Texture2D

@export_group("Scenes")
## The weapon that is shown in the player's hands (e.g. pistol.tscn).
## Optional: add a Marker2D named "Muzzle" at the barrel tip so bullets come out of the gun.
@export var weapon_scene: PackedScene
## The bullet scene (e.g. pistol_bullet.tscn). Its root must be an Area2D with projectile.gd.
## Leave empty to use a plain colored circle.
@export var projectile_scene: PackedScene

@export_group("Stats")
@export var damage: int = 1
## Shots per second.
@export var fire_rate: float = 1.5
## Projectiles per shot.
@export var projectiles: int = 1
## Total spread angle (degrees) the projectiles are fanned across.
@export var spread_degrees: float = 0.0
@export var projectile_speed: float = 400.0
## How many extra enemies a projectile passes through before disappearing.
@export var pierce: int = 0
## How far a bullet travels before it disappears.
@export var attack_range: float = 300.0

@export_group("Fallback bullet (only if no Projectile Scene)")
@export var projectile_radius: float = 5.0
@export var projectile_color: Color = Color(1.0, 0.9, 0.3)