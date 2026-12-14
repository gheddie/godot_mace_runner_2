class_name TestDrone
extends CharacterBody3D

@export_group("Bewegung & Distanz")
@export var moveSpeed: float = 3.5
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
var isExploding: bool = false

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
	if isExploding or targetShip == null:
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
	if isExploding:
		return
	if body is Bullet:
		takeDamage(hitDamage)
		body.onEnemyHit()

func takeDamage(amount: float) -> void:
	if isExploding:
		return
		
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
		triggerExplosion()

func triggerExplosion() -> void:
	isExploding = true
	
	# 1. Drohne unsichtbar machen und Kollisionen sofort abschalten
	$BodyMesh.visible = false
	$EyeMesh.visible = false
	$HealthBarSprite.visible = false
	$DroneLight.visible = false
	$CollisionShape3D.set_deferred("disabled", true)
	hitBox.set_deferred("monitoring", false)
	hitBox.set_deferred("monitorable", false)
	
	# 2. Partikel-Explosion (Funken & Feuerball-Trümmer) erzeugen
	var particles := CPUParticles3D.new()
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 36
	particles.lifetime = 0.65
	particles.direction = Vector3.ZERO
	particles.spread = 180.0
	particles.gravity = Vector3(0.0, -3.5, 0.0)
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 8.5
	particles.scale_amount_min = 0.4
	particles.scale_amount_max = 1.2
	
	var scaleCurve := Curve.new()
	scaleCurve.add_point(Vector2(0.0, 1.0))
	scaleCurve.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = scaleCurve
	
	var particleMat := StandardMaterial3D.new()
	particleMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particleMat.vertex_color_use_as_albedo = true
	particleMat.emission_enabled = true
	particleMat.emission = Color(1.0, 0.45, 0.05)
	particleMat.emission_energy_multiplier = 5.0
	
	var particleMesh := SphereMesh.new()
	particleMesh.radius = 0.08
	particleMesh.height = 0.16
	particleMesh.material = particleMat
	particles.mesh = particleMesh
	
	var colorRamp := Gradient.new()
	colorRamp.set_color(0, Color(1.0, 0.9, 0.4, 1.0))
	colorRamp.set_color(1, Color(1.0, 0.15, 0.0, 0.0))
	particles.color_ramp = colorRamp
	add_child(particles)
	
	# 3. Expandierende Feuerkugel (Schockwelle)
	var flashMesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	
	var flashMat := StandardMaterial3D.new()
	flashMat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flashMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flashMat.albedo_color = Color(1.0, 0.55, 0.1, 0.9)
	flashMat.emission_enabled = true
	flashMat.emission = Color(1.0, 0.4, 0.05)
	flashMat.emission_energy_multiplier = 6.0
	sphere.material = flashMat
	flashMesh.mesh = sphere
	add_child(flashMesh)
	
	# 4. Helles Explosionslicht, das den Nebel kurzzeitig erhellt
	var explosionLight := OmniLight3D.new()
	explosionLight.light_color = Color(1.0, 0.5, 0.1)
	explosionLight.light_energy = 10.0
	explosionLight.omni_range = 8.0
	explosionLight.light_volumetric_fog_energy = 2.5
	explosionLight.shadow_enabled = false
	add_child(explosionLight)
	
	# 5. Animation (Licht blitzartig ausblenden, Feuerball ausdehnen und auflösen)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(explosionLight, "light_energy", 0.0, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(flashMesh, "scale", Vector3(3.2, 3.2, 3.2), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flashMat, "albedo_color:a", 0.0, 0.35)
	
	# Nach Abschluss der Partikel die gesamte Drohnen-Node löschen
	get_tree().create_timer(0.8).timeout.connect(queue_free)
