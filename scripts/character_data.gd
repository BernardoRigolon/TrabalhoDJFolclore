class_name CharacterData
extends Resource

@export var id: StringName = &"character"
@export var display_name: String = "Personagem"
@export var sprite_frames: SpriteFrames
@export var node_scale: float = 0.2
@export var collision_size: Vector2 = Vector2(125, 197)
@export var collision_offset: Vector2 = Vector2(60.5, -4.5)
@export var sprite_offset: Vector2 = Vector2(56, -2)
@export var muzzle_offset: Vector2 = Vector2(12, -2)
@export var speed: float = 100.0
@export var jump_velocity: float = -270.0
@export var max_health: int = 28
@export var default_facing: int = 1
@export var projectile_scene: PackedScene = null
@export var invert_horizontal_movement: bool = false
