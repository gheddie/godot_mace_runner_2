class_name TestDrone
extends CharacterBody3D

@export_group("Bewegung & Distanz")
@export var moveSpeed: float = 1.0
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

@export_group("Kampf & Waffen")
@export var maxHealth: float = 100.0
@export var hitDamage: float = 25.0
@export var fireInterval: float = 1.6
@export var attackRange: float = 14.0
@export var droneBulletScene: PackedScene = preload("res://assets/testdrone/DroneBullet.tscn")

@export_group("Ziel-Laser")
@export var laserColor: Color = Color(0.1, 1.0, 0.2, 0.85)
@export var laserThickness: float = 0.018

var currentHealth: float
var targetShip: Node3D = null
var flightTime: float = 0.0
var phaseOffset: float = 0.0
var strafeDirection: float = 1.0
var dodgeVelocity: Vector3 = Vector3.ZERO
var nextDirectionChangeTime: float = 0.0
var isExploding: bool = false
var fireTimer: float = 0.0
var muzzle: Marker3D = null

var laserPivot: Node3D = null
var laserMesh: MeshInstance3D = null
var laserDot: MeshInstance3D = null
var markerSprite: Sprite3D = null

@onready var healthBar: ProgressBar = $SubViewport/HealthBar
@onready var hitBox: Area3D = $HitBox

func _ready() -> void:
	add_to_group("drones")
	currentHealth = maxHealth
	healthBar.max_value = maxHealth
	healthBar.value = currentHealth
	targetShip = get_tree().get_current_scene().find_child("Ship", true, false)
	
	muzzle = get_node_or_null("Muzzle") as Marker3D
	if muzzle == null:
		muzzle = Marker3D.new()
		muzzle.name = "Muzzle"
		muzzle.position = Vector3(0.0, 0.0, -0.45)
		add_child(muzzle)
	
	setupAimLaser()
	setupTargetMarker()
	
	phaseOffset = randf() * TAU
	strafeDirection = -1.0 if randf() < 0.5 else 1.0
	nextDirectionChangeTime = randf_range(1.5, 3.5)
	fireTimer = randf_range(0.6, fireInterval)
	
	hitBox.body_entered.connect(_on_hit_box_body_entered)

func setupTargetMarker() -> void:
	var size: int = 48
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	
	var borderCol := Color(0.15, 0.75, 1.0, 1.0)
	var borderThickness: int = 3
	
	for y in range(6, size - 6):
		var progress: float = float(y - 6) / float(size - 13)
		var halfWidth: int = int((1.0 - progress) * (size * 0.42))
		var centerX: int = size / 2
		for x in range(centerX - halfWidth, centerX + halfWidth + 1):
			if y < 6 + borderThickness or x < centerX - halfWidth + borderThickness or x > centerX + halfWidth - borderThickness:
				img.set_pixel(x, y, borderCol)
	
	var markerMat := StandardMaterial3D.new()
	markerMat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	markerMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	markerMat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	markerMat.no_depth_test = true
	markerMat.disable_fog = true
	markerMat.albedo_texture = ImageTexture.create_from_image(img)
	
	markerSprite = Sprite3D.new()
	markerSprite.name = "TargetMarkerSprite"
	markerSprite.texture = markerMat.albedo_texture
	markerSprite.material_override = markerMat
	markerSprite.position = Vector3(0.0, 0.82, 0.0)
	markerSprite.pixel_size = 0.0055
	markerSprite.render_priority = 10
	add_child(markerSprite)

func setupAimLaser() -> void:
	laserPivot = Node3D.new()
	laserPivot.name = "AimLaserPivot"
	laserPivot.visible = false
	muzzle.add_child(laserPivot)
	
	var laserMat := StandardMaterial3D.new()
	laserMat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	laserMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	laserMat.albedo_color = laserColor
	laserMat.emission_enabled = true
	laserMat.emission = Color(laserColor.r, laserColor.g, laserColor.b)
	laserMat.emission_energy_multiplier = 4.5
	
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = laserThickness * 0.5
	cylinder.bottom_radius = laserThickness * 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 8
	cylinder.material = laserMat
	
	laserMesh = MeshInstance3D.new()
	laserMesh.mesh = cylinder
	laserMesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	laserMesh.position = Vector3(0.0, 0.0, -0.5)
	laserPivot.add_child(laserMesh)
	
	var dotSphere := SphereMesh.new()
	dotSphere.radius = laserThickness * 2.2
	dotSphere.height = laserThickness * 4.4
	dotSphere.material = laserMat
	
	laserDot = MeshInstance3D.new()
	laserDot.mesh = dotSphere
	laserDot.visible = false
	get_tree().get_current_scene().call_deferred("add_child", laserDot)

func updateAimLaser(distanceToShip: float) -> void:
	if laserPivot == null or isExploding or not is_instance_valid(targetShip):
		if laserPivot:
			laserPivot.visible = false
		if is_instance_valid(laserDot):
			laserDot.visible = false
		return
	
	if distanceToShip > attackRange:
		laserPivot.visible = false
		if is_instance_valid(laserDot):
			laserDot.visible = false
		return
	
	var startPos: Vector3 = muzzle.global_position
	var targetPos: Vector3 = targetShip.global_position
	
	var spaceState := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(startPos, targetPos)
	query.exclude = [self.get_rid(), hitBox.get_rid()]
	query.collision_mask = 3
	
	var result := spaceState.intersect_ray(query)
	var endPos: Vector3 = targetPos
	var hitSomething := false
	
	if result:
		endPos = result["position"]
		hitSomething = true
	
	var beamLength: float = startPos.distance_to(endPos)
	if beamLength < 0.05:
		laserPivot.visible = false
		if is_instance_valid(laserDot):
			laserDot.visible = false
		return
	
	laserPivot.visible = true
	laserPivot.look_at(endPos, Vector3.UP)
	laserPivot.scale = Vector3(1.0, 1.0, beamLength)
	
	if is_instance_valid(laserDot):
		laserDot.visible = hitSomething
		laserDot.global_position = endPos

func _physics_process(delta: float) -> void:
	if isExploding or not is_instance_valid(targetShip):
		return
		
	flightTime += delta
	
	if markerSprite:
		markerSprite.position.y = 0.82 + sin(flightTime * 5.0) * 0.04
	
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
	
	var targetBasis := Basis.looking_at(forwardDir, Vector3.UP)
	global_transform.basis = global_transform.basis.slerp(targetBasis, turnSpeed * delta)
	
	var rightDir: Vector3 = forwardDir.cross(Vector3.UP).normalized()
	if rightDir.length() < 0.001:
		rightDir = Vector3.RIGHT
	var upDir: Vector3 = rightDir.cross(forwardDir).normalized()
	
	var forwardVelocity := Vector3.ZERO
	if distance > preferredDistance + 0.3:
		forwardVelocity = forwardDir * moveSpeed
	elif distance < retreatDistance:
		forwardVelocity = -forwardDir * retreatSpeed
	
	var strafeWave: float = sin(flightTime * strafeFrequency + phaseOffset) * strafeDirection
	var lateralVelocity: Vector3 = rightDir * (strafeWave * strafeSpeed)
	
	var verticalWave: float = cos(flightTime * bobbingFrequency + phaseOffset * 1.3)
	var verticalVelocity: Vector3 = upDir * (verticalWave * bobbingSpeed)
	
	dodgeVelocity = dodgeVelocity.lerp(Vector3.ZERO, 6.0 * delta)
	
	velocity = forwardVelocity + lateralVelocity + verticalVelocity + dodgeVelocity
	move_and_slide()
	
	if is_on_wall():
		strafeDirection *= -1.0
	
	updateAimLaser(distance)
	
	if distance <= attackRange:
		fireTimer -= delta
		if fireTimer <= 0.0:
			shootAtShip()
			fireTimer = fireInterval

func shootAtShip() -> void:
	if droneBulletScene == null or not is_instance_valid(targetShip) or muzzle == null:
		return
	
	var bullet := droneBulletScene.instantiate() as Node3D
	get_tree().get_current_scene().add_child(bullet)
	bullet.global_position = muzzle.global_position
	
	var aimDir: Vector3 = (targetShip.global_position - muzzle.global_position).normalized()
	if aimDir.length() > 0.001:
		bullet.look_at(muzzle.global_position + aimDir, Vector3.UP)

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
	
	if is_instance_valid(targetShip):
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
	remove_from_group("drones")
	
	if markerSprite:
		markerSprite.visible = false
	if laserPivot:
		laserPivot.visible = false
	if is_instance_valid(laserDot):
		laserDot.queue_free()
	
	$BodyMesh.visible = false
	$EyeMesh.visible = false
	$HealthBarSprite.visible = false
	$DroneLight.visible = false
	$CollisionShape3D.set_deferred("disabled", true)
	hitBox.set_deferred("monitoring", false)
	hitBox.set_deferred("monitorable", false)
	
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
	
	var explosionLight := OmniLight3D.new()
	explosionLight.light_color = Color(1.0, 0.5, 0.1)
	explosionLight.light_energy = 10.0
	explosionLight.omni_range = 8.0
	explosionLight.light_volumetric_fog_energy = 2.5
	explosionLight.shadow_enabled = false
	add_child(explosionLight)
	
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(explosionLight, "light_energy", 0.0, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(flashMesh, "scale", Vector3(3.2, 3.2, 3.2), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flashMat, "albedo_color:a", 0.0, 0.35)
	
	get_tree().create_timer(0.8).timeout.connect(queue_free)

func _exit_tree() -> void:
	if is_instance_valid(laserDot):
		laserDot.queue_free()
