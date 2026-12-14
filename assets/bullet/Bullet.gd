class_name Bullet

extends CharacterBody3D

const SPEED = 5000.0
const LIFETIME = 3.0

func _ready() -> void:
	get_tree().create_timer(LIFETIME).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
	var motion: Vector3 = transform.basis * Vector3(0.0, 0.0, -SPEED) * delta
	var collision := move_and_collide(motion)
	if collision:
		var collider := collision.get_collider()
		if collider and collider.has_method("takeDamage"):
			collider.takeDamage(25.0)
		onEnemyHit()

func onEnemyHit() -> void:
	queue_free()
