class_name Ship
extends RigidBody3D

const MAX_SPEED: float = 0.5
const ROTATION_DIFF = 0.05
const STRAFE_FACTOR = 1.5
const CAMERA_SWING_FACTOR = 5.0
const MAX_CAMERA_SWING_DEGREES = 20.0
const CAMERA_SWINGBACK_FACTOR = 250.0
const MAX_ASCENT = 1000.0
const THRUST_UP_FORCE = 25.0

@export_group("Schild & Hülle")
@export var maxHealth: float = 100.0
@export var maxShield: float = 100.0
@export var shieldRegenDelay: float = 3.0
@export var shieldRegenRate: float = 15.0

var currentHealth: float
var currentShield: float
var timeSinceLastHit: float = 0.0
var isDestroyed: bool = false

var speed := 1.0
var body_rotation: float
var mouse_motion := Vector2.ZERO

var moveForward: bool = false
var moveBackward: bool = false

var turnRight: bool = false
var turnLeft: bool = false

var swingLeft: bool = false
var swingRight: bool = false

var boostUp: bool = false

@onready var weapon1: Weapon = $WeaponHolder/Weapon1
@onready var weapon2: Weapon = $WeaponHolder/Weapon2
@onready var castLeft: RayCast3D = $RayCastLeft
@onready var castRight: RayCast3D = $RayCastRight
@onready var weaponHolder: Node3D = $WeaponHolder

@onready var boostFwRight: VfxBoost = $Thrusters/BoostFwRight
@onready var boostFwLeft: VfxBoost = $Thrusters/BoostFwLeft
@onready var boostBwRight: VfxBoost = $Thrusters/BoostBwRight
@onready var boostBwLeft: VfxBoost = $Thrusters/BoostBwLeft

@onready var boostRight: VfxBoost = $Thrusters/BoostRight
@onready var boostLeft: VfxBoost = $Thrusters/BoostLeft
@onready var boostRightSwing: VfxBoost = $Thrusters/BoostRightSwing
@onready var boostLeftSwing: VfxBoost = $Thrusters/BoostLeftSwing

@onready var boostUwFront: VfxBoost = $Thrusters/BoostUwFront
@onready var boostUwLeft: VfxBoost = $Thrusters/BoostUwLeft
@onready var boostUwRight: VfxBoost = $Thrusters/BoostUwRight

@onready var defaultCenterContainer: CenterContainer = $CenterContainerDefault
@onready var shipCamera: Camera3D = $WeaponHolder/Camera3D
@onready var crossHair: CrossHairDefault = $CenterContainerDefault/CrossHairDefault
@onready var floorRayCast: RayCast3D = $FloorRayCast

var hudLayer: CanvasLayer
var shieldBar: ProgressBar
var healthBar: ProgressBar
var hitFlashRect: ColorRect
var gameOverLabel: Label

var shieldBubbleMesh: MeshInstance3D
var shieldMaterial: ShaderMaterial
var shieldImpactIntensity: float = 0.0
var shieldActiveAlpha: float = 1.0

func _ready() -> void:
	gravity_scale = 1.5
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	shipCamera.current = true
	
	currentHealth = maxHealth
	currentShield = maxShield
	setupShieldVisual()
	setupHud()

func setupShieldVisual() -> void:
	shieldBubbleMesh = MeshInstance3D.new()
	shieldBubbleMesh.name = "ShieldBubble"
	shieldBubbleMesh.position = Vector3(-0.15, 0.08, 0.0)
	shieldBubbleMesh.scale = Vector3(1.15, 0.65, 0.78)
	shieldBubbleMesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

uniform vec4 shield_color : source_color = vec4(0.15, 0.75, 1.0, 1.0);
uniform vec4 hit_color : source_color = vec4(0.6, 0.95, 1.0, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.14;
uniform float rim_power : hint_range(0.5, 8.0) = 3.2;
uniform float impact_strength : hint_range(0.0, 1.0) = 0.0;
uniform float active_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	
	// Feines Hex-/Energie-Wellenmuster ueber die Oberflaeche
	float wave = sin(VERTEX.x * 18.0 + TIME * 3.0) * cos(VERTEX.y * 18.0 - TIME * 2.2) * sin(VERTEX.z * 18.0 + TIME * 2.5);
	float grid = smoothstep(0.65, 0.95, abs(wave)) * 0.25;
	float pulse = 0.85 + 0.15 * sin(TIME * 3.5);
	
	vec3 col = mix(shield_color.rgb, hit_color.rgb, impact_strength);
	float alpha = (fresnel * (base_alpha + grid * 0.12) * pulse + fresnel * impact_strength * 0.65) * active_alpha;
	
	ALBEDO = col * (1.8 + impact_strength * 2.5);
	ALPHA = clamp(alpha, 0.0, 0.95);
}
"""
	shieldMaterial = ShaderMaterial.new()
	shieldMaterial.shader = shader
	sphere.material = shieldMaterial
	shieldBubbleMesh.mesh = sphere
	add_child(shieldBubbleMesh)

func updateShieldVisual(delta: float) -> void:
	if shieldMaterial == null or shieldBubbleMesh == null:
		return
	
	shieldImpactIntensity = move_toward(shieldImpactIntensity, 0.0, delta * 3.2)
	
	var targetActive: float = 0.0
	if currentShield > 0.0 and not isDestroyed:
		# Sanftes Ein-/Ausblenden je nach Schildstaerke
		targetActive = clampf(0.35 + 0.65 * (currentShield / maxShield), 0.0, 1.0)
	
	shieldActiveAlpha = move_toward(shieldActiveAlpha, targetActive, delta * 2.5)
	shieldBubbleMesh.visible = shieldActiveAlpha > 0.01
	
	shieldMaterial.set_shader_parameter("impact_strength", shieldImpactIntensity)
	shieldMaterial.set_shader_parameter("active_alpha", shieldActiveAlpha)

func setupHud() -> void:
	hudLayer = CanvasLayer.new()
	hudLayer.name = "ShipHUD"
	add_child(hudLayer)
	
	hitFlashRect = ColorRect.new()
	hitFlashRect.set_anchors_preset(Control.PRESET_FULL_RECT)
	hitFlashRect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitFlashRect.color = Color(1.0, 0.1, 0.05, 0.0)
	hudLayer.add_child(hitFlashRect)
	
	var panel := PanelContainer.new()
	panel.position = Vector2(24, 24)
	panel.custom_minimum_size = Vector2(260, 0)
	var panelStyle := StyleBoxFlat.new()
	panelStyle.bg_color = Color(0.05, 0.05, 0.08, 0.7)
	panelStyle.border_color = Color(1.0, 0.45, 0.0, 0.6)
	panelStyle.set_border_width_all(1)
	panelStyle.set_corner_radius_all(6)
	panelStyle.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", panelStyle)
	hudLayer.add_child(panel)
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)
	
	var shieldLabel := Label.new()
	shieldLabel.text = "SCHILD"
	shieldLabel.add_theme_font_size_override("font_size", 12)
	shieldLabel.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	vbox.add_child(shieldLabel)
	
	shieldBar = createStyledBar(Color(0.2, 0.75, 1.0), maxShield)
	vbox.add_child(shieldBar)
	
	var healthLabel := Label.new()
	healthLabel.text = "HÜLLE"
	healthLabel.add_theme_font_size_override("font_size", 12)
	healthLabel.add_theme_color_override("font_color", Color(1.0, 0.55, 0.15))
	vbox.add_child(healthLabel)
	
	healthBar = createStyledBar(Color(1.0, 0.45, 0.0), maxHealth)
	vbox.add_child(healthBar)
	
	gameOverLabel = Label.new()
	gameOverLabel.text = "SCHIFF ZERSTÖRT\nNeustart..."
	gameOverLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameOverLabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gameOverLabel.set_anchors_preset(Control.PRESET_CENTER)
	gameOverLabel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	gameOverLabel.grow_vertical = Control.GROW_DIRECTION_BOTH
	gameOverLabel.add_theme_font_size_override("font_size", 32)
	gameOverLabel.add_theme_color_override("font_color", Color(1.0, 0.25, 0.1))
	gameOverLabel.visible = false
	hudLayer.add_child(gameOverLabel)

func createStyledBar(fillColor: Color, maxVal: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = maxVal
	bar.value = maxVal
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(230, 14)
	
	var bgStyle := StyleBoxFlat.new()
	bgStyle.bg_color = Color(0.12, 0.12, 0.16, 0.9)
	bgStyle.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bgStyle)
	
	var fillStyle := StyleBoxFlat.new()
	fillStyle.bg_color = fillColor
	fillStyle.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fillStyle)
	return bar

func _process(delta: float) -> void:
	updateShieldVisual(delta)
	if isDestroyed:
		return
	fireBoosters()
	updateShieldRegen(delta)

func updateShieldRegen(delta: float) -> void:
	timeSinceLastHit += delta
	if timeSinceLastHit >= shieldRegenDelay and currentShield < maxShield:
		currentShield = minf(currentShield + shieldRegenRate * delta, maxShield)
		shieldBar.value = currentShield

func takeDamage(amount: float) -> void:
	if isDestroyed:
		return
	
	timeSinceLastHit = 0.0
	var remainingDamage: float = amount
	var shieldHit := false
	
	if currentShield > 0.0:
		shieldHit = true
		shieldImpactIntensity = 1.0
		var absorbed: float = minf(currentShield, remainingDamage)
		currentShield -= absorbed
		remainingDamage -= absorbed
		shieldBar.value = currentShield
	
	if remainingDamage > 0.0:
		currentHealth = maxf(currentHealth - remainingDamage, 0.0)
		healthBar.value = currentHealth
	
	triggerHitFeedback(shieldHit)
	
	if currentHealth <= 0.0:
		handleShipDestroyed()

func triggerHitFeedback(shieldHit: bool) -> void:
	if hitFlashRect == null:
		return
	hitFlashRect.color = Color(0.2, 0.7, 1.0, 0.22) if shieldHit else Color(1.0, 0.1, 0.05, 0.3)
	var tween := create_tween()
	tween.tween_property(hitFlashRect, "color:a", 0.0, 0.25)

func handleShipDestroyed() -> void:
	isDestroyed = true
	moveForward = false
	moveBackward = false
	turnLeft = false
	turnRight = false
	swingLeft = false
	swingRight = false
	boostUp = false
	fireBoosters()
	
	$Body.visible = false
	$WeaponHolder/Weapon1.visible = false
	$WeaponHolder/Weapon2.visible = false
	if shieldBubbleMesh:
		shieldBubbleMesh.visible = false
	$Collider.set_deferred("disabled", true)
	freeze = true
	
	if gameOverLabel:
		gameOverLabel.visible = true
	
	var particles := CPUParticles3D.new()
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 48
	particles.lifetime = 0.8
	particles.spread = 180.0
	particles.gravity = Vector3(0.0, -3.0, 0.0)
	particles.initial_velocity_min = 3.5
	particles.initial_velocity_max = 9.0
	
	var particleMat := StandardMaterial3D.new()
	particleMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particleMat.emission_enabled = true
	particleMat.emission = Color(1.0, 0.45, 0.05)
	particleMat.emission_energy_multiplier = 5.0
	
	var particleMesh := SphereMesh.new()
	particleMesh.radius = 0.09
	particleMesh.height = 0.18
	particleMesh.material = particleMat
	particles.mesh = particleMesh
	add_child(particles)
	
	get_tree().create_timer(2.0).timeout.connect(func():
		if is_inside_tree():
			get_tree().reload_current_scene()
	)

func fireBoosters() -> void:
	boostFwRight.visible = moveForward
	boostFwLeft.visible = moveForward
	
	boostBwRight.visible = moveBackward
	boostBwLeft.visible = moveBackward
	
	boostRight.visible = turnLeft
	boostLeft.visible = turnRight
	
	boostRightSwing.visible = swingLeft
	boostLeftSwing.visible = swingRight
	
	boostUwFront.visible = boostUp
	boostUwLeft.visible = boostUp
	boostUwRight.visible = boostUp
	
func _physics_process(_delta: float) -> void:
	if isDestroyed:
		return
	handle_rotation(mouse_motion)
	handleLookAround(mouse_motion, _delta)
	
	var velocity := Vector3.ZERO
	
	if Input.is_action_pressed('move_forward'):
		velocity.x -= clamp(speed, 0.0, MAX_SPEED)
		moveForward = true
	else:
		moveForward = false
		
	if Input.is_action_pressed('move_backward'):
		velocity.x += clamp(speed, 0.0, MAX_SPEED)
		moveBackward = true
	else:
		moveBackward = false
		
	if Input.is_action_pressed('turn_right'):
		velocity.z -= clamp(speed, 0.0, MAX_SPEED) * STRAFE_FACTOR
		turnRight = true
	else:
		turnRight = false
		
	if Input.is_action_pressed('turn_left'):
		velocity.z += clamp(speed, 0.0, MAX_SPEED) * STRAFE_FACTOR
		turnLeft = true
	else:
		turnLeft = false
		
	rotation.y = body_rotation
	apply_impulse(velocity.rotated(Vector3.UP, rotation.y), Vector3.ZERO)
	thrust_upwards()
	if Input.is_action_pressed("shoot"):
		shoot()
		
	mouse_motion = Vector2.ZERO

func shoot() -> void:
	weapon1.shoot()
	weapon2.shoot()
	
func thrust_upwards() -> void:
	if global_position.y <= MAX_ASCENT:
		if Input.is_action_pressed("thrust_upwards"):
			apply_force(Vector3(0,THRUST_UP_FORCE,0),Vector3(0,0,0))
			boostUp = true
		else:
			boostUp = false

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			mouse_motion = -event.relative * 0.001
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func handle_rotation(motion: Vector2) -> void:
	if !Input.is_action_pressed("look_around"):
		body_rotation += motion.x
		if motion.x == 0.0:
			swingLeft = false
			swingRight = false
		else:
			if motion.x > 0.0:
				swingLeft = true
			else:
				swingRight = true

func handleLookAround(motion: Vector2, _delta: float) -> void:
	if Input.is_action_pressed("look_around"):
		swingLeft = false
		swingRight = false
		var absX = abs(weaponHolder.rotation_degrees.x)
		var absY = abs(weaponHolder.rotation_degrees.y)
		if weaponHolder.rotation_degrees.x >= -MAX_CAMERA_SWING_DEGREES and weaponHolder.rotation_degrees.x <= MAX_CAMERA_SWING_DEGREES:
			weaponHolder.rotation_degrees.x -= mouse_motion.y * _delta * 1000.0 * CAMERA_SWING_FACTOR
		else:
			if weaponHolder.rotation_degrees.x >= 0.0:
				weaponHolder.rotation_degrees.x = MAX_CAMERA_SWING_DEGREES
			else:
				weaponHolder.rotation_degrees.x = -MAX_CAMERA_SWING_DEGREES
		weaponHolder.rotation_degrees.y += mouse_motion.x * _delta * 1000.0 * CAMERA_SWING_FACTOR
	else:
		swingBackCamera(_delta)
		
func swingBackCamera(_delta: float) -> void:
	if weaponHolder.rotation_degrees.x > 0:
		weaponHolder.rotation_degrees.x -= 1.0 * CAMERA_SWINGBACK_FACTOR * _delta
	if weaponHolder.rotation_degrees.x < 0:
		weaponHolder.rotation_degrees.x += 1.0 * CAMERA_SWINGBACK_FACTOR * _delta
		
	if weaponHolder.rotation_degrees.y > 270:
		weaponHolder.rotation_degrees.y -= 1.0 * CAMERA_SWINGBACK_FACTOR * _delta
	if weaponHolder.rotation_degrees.y < 270:
		weaponHolder.rotation_degrees.y += 1.0 * CAMERA_SWINGBACK_FACTOR * _delta
		
	if weaponHolder.rotation_degrees.z > 0:
		weaponHolder.rotation_degrees.z -= 1.0 * CAMERA_SWINGBACK_FACTOR * _delta
	if weaponHolder.rotation_degrees.z < 0:
		weaponHolder.rotation_degrees.z += 1.0 * CAMERA_SWINGBACK_FACTOR * _delta

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if floorRayCast.is_colliding():
		var normal: Vector3 = floorRayCast.get_collision_normal()
		var dotNormal: float = normal.dot(Vector3.UP)
		if dotNormal > 0.9:
			print(str("floor --> "), str(dotNormal))
		else:
			print(str("NO floor --> "), str(dotNormal))
