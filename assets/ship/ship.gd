class_name Ship
extends RigidBody3D

const MAX_SPEED: float = 0.5
const ROTATION_DIFF = 0.05
const STRAFE_FACTOR = 1.5
const CAMERA_SWING_FACTOR = 5.0
const MAX_CAMERA_SWING_UP_DEGREES = 40.0
const MAX_CAMERA_SWING_DOWN_DEGREES = 20.0
const CAMERA_SWINGBACK_FACTOR = 250.0
const MAX_ASCENT = 1000.0
const THRUST_UP_FORCE = 25.0

enum WeaponSlot { PRIMARY, ROCKET }

@export_group("Schild & Hülle")
@export var maxHealth: float = 100.0
@export var maxShield: float = 100.0
@export var shieldRegenDelay: float = 3.0
@export var shieldRegenRate: float = 15.0

@export_group("Hover & Boden-Ausrichtung")
@export var hoverHeight: float = 0.35
@export var hoverStiffness: float = 180.0
@export var hoverDamping: float = 22.0
@export var surfaceAlignSpeed: float = 8.0
@export var maxSlopeAngleDegrees: float = 50.0

var currentHealth: float
var currentShield: float
var timeSinceLastHit: float = 0.0
var isDestroyed: bool = false
var activeWeapon: WeaponSlot = WeaponSlot.PRIMARY

var speed := 1.0
var body_rotation: float
var currentSurfaceNormal: Vector3 = Vector3.UP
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

var primaryWeaponBox: PanelContainer
var rocketWeaponBox: PanelContainer
var activeSlotStyle: StyleBoxFlat
var inactiveSlotStyle: StyleBoxFlat

func _ready() -> void:
	gravity_scale = 1.5
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	shipCamera.current = true
	body_rotation = rotation.y
	
	currentHealth = maxHealth
	currentShield = maxShield
	setupHud()
	updateWeaponHud()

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
	
	setupWeaponHud()
	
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

func setupWeaponHud() -> void:
	activeSlotStyle = StyleBoxFlat.new()
	activeSlotStyle.bg_color = Color(1.0, 0.45, 0.0, 0.35)
	activeSlotStyle.border_color = Color(1.0, 0.55, 0.1, 0.95)
	activeSlotStyle.set_border_width_all(2)
	activeSlotStyle.set_corner_radius_all(6)
	activeSlotStyle.set_content_margin_all(10)
	
	inactiveSlotStyle = StyleBoxFlat.new()
	inactiveSlotStyle.bg_color = Color(0.05, 0.05, 0.08, 0.7)
	inactiveSlotStyle.border_color = Color(0.35, 0.35, 0.42, 0.5)
	inactiveSlotStyle.set_border_width_all(1)
	inactiveSlotStyle.set_corner_radius_all(6)
	inactiveSlotStyle.set_content_margin_all(10)
	
	var weaponContainer := HBoxContainer.new()
	weaponContainer.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	weaponContainer.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	weaponContainer.offset_top = 24
	weaponContainer.offset_right = -24
	weaponContainer.add_theme_constant_override("separation", 10)
	hudLayer.add_child(weaponContainer)
	
	primaryWeaponBox = createWeaponSlotBox("LASER", createPrimaryWeaponIcon())
	weaponContainer.add_child(primaryWeaponBox)
	
	rocketWeaponBox = createWeaponSlotBox("RAKETE", createRocketWeaponIcon())
	weaponContainer.add_child(rocketWeaponBox)

func createWeaponSlotBox(titleText: String, iconTexture: Texture2D) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(76, 76)
	box.add_theme_stylebox_override("panel", inactiveSlotStyle)
	
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	box.add_child(vbox)
	
	var iconRect := TextureRect.new()
	iconRect.texture = iconTexture
	iconRect.custom_minimum_size = Vector2(36, 36)
	iconRect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	iconRect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(iconRect)
	
	var label := Label.new()
	label.text = titleText
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))
	vbox.add_child(label)
	
	return box

func createPrimaryWeaponIcon() -> ImageTexture:
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var col := Color(1.0, 0.85, 0.3, 1.0)
	for y in range(6, 30):
		for x in range(10, 14):
			img.set_pixel(x, y, col)
		for x in range(22, 26):
			img.set_pixel(x, y, col)
	for y in range(4, 8):
		for x in range(9, 15):
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
		for x in range(21, 27):
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
	return ImageTexture.create_from_image(img)

func createRocketWeaponIcon() -> ImageTexture:
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bodyCol := Color(1.0, 0.5, 0.15, 1.0)
	var tipCol := Color(1.0, 0.85, 0.3, 1.0)
	for y in range(4, 12):
		var halfWidth: int = int((y - 3) * 0.65)
		for x in range(18 - halfWidth, 18 + halfWidth + 1):
			img.set_pixel(x, y, tipCol)
	for y in range(12, 27):
		for x in range(14, 23):
			img.set_pixel(x, y, bodyCol)
	for y in range(22, 30):
		var finSpan: int = int((y - 21) * 0.7)
		for x in range(14 - finSpan, 14):
			img.set_pixel(x, y, tipCol)
		for x in range(23, 23 + finSpan):
			img.set_pixel(x, y, tipCol)
	return ImageTexture.create_from_image(img)

func updateWeaponHud() -> void:
	if primaryWeaponBox == null or rocketWeaponBox == null:
		return
	if activeWeapon == WeaponSlot.PRIMARY:
		primaryWeaponBox.add_theme_stylebox_override("panel", activeSlotStyle)
		rocketWeaponBox.add_theme_stylebox_override("panel", inactiveSlotStyle)
	else:
		primaryWeaponBox.add_theme_stylebox_override("panel", inactiveSlotStyle)
		rocketWeaponBox.add_theme_stylebox_override("panel", activeSlotStyle)
	if crossHair:
		crossHair.set_mode(activeWeapon)

func switchWeapon() -> void:
	activeWeapon = WeaponSlot.ROCKET if activeWeapon == WeaponSlot.PRIMARY else WeaponSlot.PRIMARY
	updateWeaponHud()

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
	updateSurfaceAlignment(_delta)
	handleLookAround(_delta)
	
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
		
	apply_impulse(global_transform.basis * velocity, Vector3.ZERO)
	thrust_upwards()
	if Input.is_action_pressed("shoot"):
		shoot()
		
	mouse_motion = Vector2.ZERO

func updateSurfaceAlignment(_delta: float) -> void:
	floorRayCast.global_basis = Basis.IDENTITY
	floorRayCast.force_raycast_update()
	
	var targetNormal: Vector3 = Vector3.UP
	if floorRayCast.is_colliding():
		var hitPoint: Vector3 = floorRayCast.get_collision_point()
		var distanceToFloor: float = global_position.y - hitPoint.y
		if distanceToFloor <= hoverHeight * 2.5:
			var hitNormal: Vector3 = floorRayCast.get_collision_normal().normalized()
			var slopeAngle: float = rad_to_deg(hitNormal.angle_to(Vector3.UP))
			if slopeAngle <= maxSlopeAngleDegrees:
				targetNormal = hitNormal
	
	currentSurfaceNormal = currentSurfaceNormal.slerp(targetNormal, clampf(surfaceAlignSpeed * _delta, 0.0, 1.0)).normalized()
	
	var yawBasis := Basis(Vector3.UP, body_rotation)
	var yawForward: Vector3 = -yawBasis.x
	var yawRight: Vector3 = -yawBasis.z
	
	var alignedRight: Vector3 = yawForward.cross(currentSurfaceNormal).normalized()
	if alignedRight.length_squared() < 0.0001:
		alignedRight = yawRight
	var alignedForward: Vector3 = currentSurfaceNormal.cross(alignedRight).normalized()
	
	global_transform.basis = Basis(-alignedForward, currentSurfaceNormal, -alignedRight).orthonormalized()

func shoot() -> void:
	if activeWeapon == WeaponSlot.PRIMARY:
		weapon1.shoot()
		weapon2.shoot()
		if crossHair:
			crossHair.trigger_fire()
	else:
		pass
	
func thrust_upwards() -> void:
	if global_position.y <= MAX_ASCENT:
		if Input.is_action_pressed("thrust_upwards"):
			apply_force(Vector3(0,THRUST_UP_FORCE,0),Vector3(0,0,0))
			boostUp = true
		else:
			boostUp = false

func _input(event: InputEvent) -> void:
	if isDestroyed:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			mouse_motion = -event.relative * 0.001
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			switchWeapon()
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

func handleLookAround(_delta: float) -> void:
	if Input.is_action_pressed("look_around"):
		swingLeft = false
		swingRight = false
		var nextRotX: float = weaponHolder.rotation_degrees.x - mouse_motion.y * _delta * 1000.0 * CAMERA_SWING_FACTOR
		weaponHolder.rotation_degrees.x = clampf(nextRotX, -MAX_CAMERA_SWING_UP_DEGREES, MAX_CAMERA_SWING_DOWN_DEGREES)
		weaponHolder.rotation_degrees.y = wrapf(weaponHolder.rotation_degrees.y + mouse_motion.x * _delta * 1000.0 * CAMERA_SWING_FACTOR, -270.0, 90.0)
	else:
		swingBackCamera(_delta)
		
func swingBackCamera(_delta: float) -> void:
	var step: float = CAMERA_SWINGBACK_FACTOR * _delta
	weaponHolder.rotation_degrees.x = move_toward(weaponHolder.rotation_degrees.x, 0.0, step)
	weaponHolder.rotation_degrees.y = move_toward(weaponHolder.rotation_degrees.y, -90.0, step)
	weaponHolder.rotation_degrees.z = move_toward(weaponHolder.rotation_degrees.z, 0.0, step)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if isDestroyed or not floorRayCast.is_colliding():
		return
	
	var hitPoint: Vector3 = floorRayCast.get_collision_point()
	var distanceToFloor: float = global_position.y - hitPoint.y
	
	if distanceToFloor < hoverHeight:
		var compression: float = hoverHeight - distanceToFloor
		var springForce: float = compression * hoverStiffness
		var dampingForce: float = -state.linear_velocity.y * hoverDamping
		var totalUpForce: float = maxf(springForce + dampingForce, 0.0)
		state.apply_central_force(Vector3.UP * totalUpForce)
