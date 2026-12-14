class_name DroneBullet
extends Area3D

@export var speed: float = 16.0
@export var damage: float = 10.0
@export var lifetime: float = 3.5

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	get_tree().create_timer(lifetime).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
	global_position += -global_transform.basis.z * speed * delta

func _on_body_entered(body: Node3D) -> void:
	if body is TestDrone:
		return
	if body is Ship:
		if body.has_method("takeDamage"):
			body.takeDamage(damage)
		elif body.has_method("take_damage"):
			body.take_damage(damage)
		elif body.has_method("onHit"):
			body.onHit()
	queue_free()
