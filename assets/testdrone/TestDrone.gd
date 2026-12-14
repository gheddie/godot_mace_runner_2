class_name TestDrone
extends CharacterBody3D

@export_group("Bewegung & Distanz")
@export var moveSpeed: float = 1.5
@export var retreatSpeed: float = 2.5
@export var preferredDistance: float = 2.8
@export var retreatDistance: float = 1.8
@export var turnSpeed: float = 5.0

@export_group("Ausweich- & Flugmuster")
@export var strafeSpeed: float = 2.2
@export var strafeFrequency: float = 1.4
@export var bobbingSpeed: float = 1.6
@export var bobbingFrequency: float = 2.1
@export var dodgeImpulse: float = 4.5

@export_group("Kampf")
@export var maxHealth: float = 100.0
@export var hitDamage: float = 25.0

var currentHealth: float
var targetShip: Node3D = null
var flightTime: float = 0.0
var phaseOffset: float = 0.0
var strafeDirection: float = 1.0
var dodgeVelocity: Vector3 = Vector3.ZERO
var nextDirectionChangeTime: float = 0.0

@onready var healthBar: ProgressBar = $SubViewport/HealthBar
@onready var hitBox: Area3D = $HitBox

func _ready() -> void:
	currentHealth = maxHealth
	healthBar.max_value = maxHealth
	healthBar.value = currentHealth
	targetShip = get_tree().get_current_scene().find_child("Ship", true, false)
	
	# Zufällige Startphase und Richtung, damit mehrere Drohnen nicht synchron fliegen
	phaseOffset = randf() * TAU
	strafeDirection = -1.0 if randf() < 0.5 else 1.0
	nextDirectionChangeTime = randf_range(1.5, 3.5)
	
	hitBox.body_entered.connect(_on_hit_box_body_entered)

func _physics_process(delta: float) -> void:
	if targetShip == null:
		return
		
	flightTime += delta
	
	# Gelegentlicher zufälliger Richtungswechsel für unberechenbares Flugverhalten
	if flightTime >= nextDirectionChangeTime:
		strafeDirection *= -1.0
		nextDirectionChangeTime = flightTime + randf_range(1.5, 3.5)
	
	var currentPos: Vector3 = global_position
	var targetPos: Vector3 = targetShip.global_position
	var toShip: Vector3 = targetPos - currentPos
	var distance: float = toShip.length()
	
	if distance < 0.001:
		return
		
	var forwardDir: Vector3 = toShip / distance
	
	# Sanft zum Schiff ausrichten
	var targetBasis := Basis.looking_at(forwardDir, Vector3.UP)
	global_transform.basis = global_transform.basis.slerp(targetBasis, turnSpeed * delta)
	
	# Lokale Rechts- und Hoch-Achse relativ zur Blickrichtung zum Schiff berechnen
	var rightDir: Vector3 = forwardDir.cross(Vector3.UP).normalized()
	if rightDir.length() < 0.001:
		rightDir = Vector3.RIGHT
	var upDir: Vector3 = rightDir.cross(forwardDir).normalized()
	
	# 1. Vorwärts- / Rückwärts-Bewegung (Abstand halten oder zurückweichen)
	var forwardVelocity := Vector3.ZERO
	if distance > preferredDistance + 0.3:
		forwardVelocity = forwardDir * moveSpeed
	elif distance < retreatDistance:
		# Schiff kommt zu nahe -> zurückweichen
		forwardVelocity = -forwardDir * retreatSpeed
	
	# 2. Seitwärts-Bewegung (Rechts / Links)
	var strafeWave: float = sin(flightTime * strafeFrequency + phaseOffset) * strafeDirection
	var lateralVelocity: Vector3 = rightDir * (strafeWave * strafeSpeed)
	
	# 3. Flughöhen-Änderung (Hoch / Runter mit abweichender Frequenz für organische Kurven)
	var verticalWave: float = cos(flightTime * bobbingFrequency + phaseOffset * 1.3)
	var verticalVelocity: Vector3 = upDir * (verticalWave * bobbingSpeed)
	
	# 4. Ausweich-Impuls bei Treffer sanft abklingen lassen
	dodgeVelocity = dodgeVelocity.lerp(Vector3.ZERO, 6.0 * delta)
	
	velocity = forwardVelocity + lateralVelocity + verticalVelocity + dodgeVelocity
	move_and_slide()
	
	# Falls die Drohne eine Wand berührt, seitliche Richtung sofort umkehren
	if is_on_wall():
		strafeDirection *= -1.0

func _on_hit_box_body_entered(body: Node3D) -> void:
	if body is Bullet:
		takeDamage(hitDamage)
		body.onEnemyHit()

func takeDamage(amount: float) -> void:
	currentHealth = clampf(currentHealth - amount, 0.0, maxHealth)
	healthBar.value = currentHealth
	
	# Bei Treffer ruckartig zur Seite/nach oben ausweichen
	if targetShip != null:
		var toShip := (targetShip.global_position - global_position).normalized()
		var rightDir := toShip.cross(Vector3.UP).normalized()
		var sideSign := -1.0 if randf() < 0.5 else 1.0
		var upSign := -0.5 if global_position.y > 1.8 else 0.8
		dodgeVelocity = (rightDir * sideSign + Vector3.UP * upSign).normalized() * dodgeImpulse
		strafeDirection = sideSign
	
	if currentHealth <= 0.0:
		queue_free()
