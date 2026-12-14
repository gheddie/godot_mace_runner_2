class_name Bullet

extends CharacterBody3D

const SPEED = 5000.0
const LIFETIME = 3.0

func _ready() -> void:
	get_tree().create_timer(LIFETIME).timeout.connect(queue_free)

func _process(delta: float) -> void:
	position += transform.basis * Vector3(0.0, 0.0, -SPEED) * delta

func onEnemyHit() -> void:
	queue_free()
