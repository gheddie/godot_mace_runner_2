class_name TestDrone
extends CharacterBody3D

@export var moveSpeed: float = 3.5
@export var stopDistance: float = 1.8
@export var turnSpeed: float = 4.0
@export var maxHealth: float = 100.0
@export var hitDamage: float = 25.0

var currentHealth: float
var targetShip: Node3D = null

@onready var healthBar: ProgressBar = $SubViewport/HealthBar
@onready var hitBox: Area3D = $HitBox

func _ready() -> void:
	currentHealth = maxHealth
	healthBar.max_value = maxHealth
	healthBar.value = currentHealth
	targetShip = get_tree().get_current_scene().find_child("Ship", true, false)
	
	hitBox.body_entered.connect(_on_hit_box_body_entered)

func _physics_process(delta: float) -> void:
	if targetShip == null:
		return
		
	var currentPos: Vector3 = global_position
	var targetPos: Vector3 = targetShip.global_position
	var distance: float = currentPos.distance_to(targetPos)
	
	var directionToShip: Vector3 = (targetPos - currentPos).normalized()
	if directionToShip.length() > 0.001:
		var targetBasis := Basis.looking_at(directionToShip, Vector3.UP)
		global_transform.basis = global_transform.basis.slerp(targetBasis, turnSpeed * delta)
	
	if distance > stopDistance:
		velocity = directionToShip * moveSpeed
	else:
		velocity = Vector3.ZERO
		
	move_and_slide()

func _on_hit_box_body_entered(body: Node3D) -> void:
	if body is Bullet:
		takeDamage(hitDamage)
		body.onEnemyHit()

func takeDamage(amount: float) -> void:
	currentHealth = clampf(currentHealth - amount, 0.0, maxHealth)
	healthBar.value = currentHealth
	if currentHealth <= 0.0:
		queue_free()
