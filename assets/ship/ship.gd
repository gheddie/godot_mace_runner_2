class_name Ship
extends RigidBody3D

const MOVE_FORCE: float = 35.0
const STRAFE_FACTOR: float = 1.5
const THRUST_UP_FORCE: float = 25.0
const MAX_ASCENT: float = 1000.0
const LINEAR_DAMPING: float = 3.0

const ROTATION_DIFF = 0.05
const CAMERA_SWING_FACTOR = 5.0
const MAX_CAMERA_SWING_UP_DEGREES = 40.0
const MAX_CAMERA_SWING_DOWN_DEGREES = 20.0
const CAMERA_SWINGBACK_FACTOR = 250.0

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

@export_group("Raketen-Waffe")
@export var rocketCooldown: float = 1.6
@export var rocketDamage: float = 100.0
@export var rocketSpeed: float = 14.0
@export var rocketTurnSpeed: float = 10.0
@export var rocketMaxRange: float = 35.0
@export var rocketLockAngleDegrees: float = 45.0
@export var rocketHomingDelay: float = 0.25
@export var rocketMinGroundClearance: float = 0.35

@export_group("Soundeffekte")
@export var thrusterLoopSound: AudioStream
@export var rocketFireSound: AudioStream
@export var rocketExplosionSound: AudioStream
@export var weaponSwitchSound: AudioStream
@export var lockOnSound: AudioStream
@export var shieldHitSound: AudioStream
@export var hullHitSound: AudioStream
@export var explosionSound: AudioStream

var thrusterAudioPlayer: AudioStreamPlayer3D
var uiAudioPlayer: AudioStreamPlayer

var currentHealth: float
var currentShield: float
var timeSinceLastHit: float = 0.0
var isDestroyed: bool = false
var activeWeapon: WeaponSlot = WeaponSlot.PRIMARY

var rocketCooldownTimer: float = 0.0
var lockedTarget: Node3D = null
var lockReticle: TextureRect = null
var rocketCooldownBar: ProgressBar = null
var isRocketPathBlocked: bool = false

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
var isAltitudeLocked: bool = false
var targetAltitude: float = 0.0
var canLockOnRelease: bool = false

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
var blockedSlotStyle: StyleBoxFlat

var offscreenArrowContainer: Control
var offscreenArrowTexture: ImageTexture
var droneArrows: Dictionary = {}

func _ready() -> void:
	gravity_scale = 1.5
	linear_damp = LINEAR_DAMPING
	angular_damp = 10.0
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	axis_lock_angular_z = true
	
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	shipCamera.current = true
	body_rotation = rotation.y
	
	currentHealth = maxHealth
	currentShield = maxShield
	setupHud()
	setupAudio()
	updateWeaponHud()

func setupAudio() -> void:
	thrusterAudioPlayer = AudioStreamPlayer3D.new()
	thrusterAudioPlayer.stream = thrusterLoopSound
	thrusterAudioPlayer.autoplay = false
	thrusterAudioPlayer.max_distance = 50.0
	add_child(thrusterAudioPlayer)
	
	uiAudioPlayer = AudioStreamPlayer.new()
	add_child(uiAudioPlayer)

func playUiSound(stream: AudioStream, pitchMin: float = 0.95, pitchMax: float = 1.05) -> void:
	if stream == null or uiAudioPlayer == null:
		return
	uiAudioPlayer.stream = stream
	uiAudioPlayer.pitch_scale = randf_range(pitchMin, pitchMax)
	uiAudioPlayer.play()

func playSoundAtPosition(stream: AudioStream, pos: Vector3, pitchMin: float = 0.9, pitchMax: float = 1.1) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.pitch_scale = randf_range(pitchMin, pitchMax)
	get_tree().get_current_scene().add_child(player)
	player.global_position = pos
	player.finished.connect(player.queue_free)
	player.play()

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
	setupOffscreenIndicators()
	setupLockOnReticle()
	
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
	
	blockedSlotStyle = StyleBoxFlat.new()
	blockedSlotStyle.bg_color = Color(0.35, 0.05, 0.05, 0.55)
	blockedSlotStyle.border_color = Color(0.95, 0.15, 0.1, 0.8)
	blockedSlotStyle.set_border_width_all(1)
	blockedSlotStyle.set_corner_radius_all(6)
	blockedSlotStyle.set_content_margin_all(10)
	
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
	
	rocketCooldownBar = ProgressBar.new()
	rocketCooldownBar.max_value = 1.0
	rocketCooldownBar.value = 1.0
	rocketCooldownBar.show_percentage = false
	rocketCooldownBar.custom_minimum_size = Vector2(56, 5)
	var cdBg := StyleBoxFlat.new()
	cdBg.bg_color = Color(0.15, 0.15, 0.2, 0.9)
	cdBg.set_corner_radius_all(2)
	rocketCooldownBar.add_theme_stylebox_override("background", cdBg)
	var cdFill := StyleBoxFlat.new()
	cdFill.bg_color = Color(1.0, 0.65, 0.1, 1.0)
	cdFill.set_corner_radius_all(2)
	rocketCooldownBar.add_theme_stylebox_override("fill", cdFill)
	rocketWeaponBox.get_child(0).add_child(rocketCooldownBar)

func setupLockOnReticle() -> void:
	var size: int = 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var col := Color(1.0, 0.35, 0.05, 0.95)
	var cornerLen: int = 16
	
	for i in range(4, 4 + cornerLen):
		for t in range(4, 7):
			img.set_pixel(i, t, col)
			img.set_pixel(t, i, col)
			img.set_pixel(size - 1 - i, t, col)
			img.set_pixel(size - 1 - t, i, col)
			img.set_pixel(i, size - 1 - t, col)
			img.set_pixel(t, size - 1 - i, col)
			img.set_pixel(size - 1 - i, size - 1 - t, col)
			img.set_pixel(size - 1 - t, size - 1 - i, col)
	
	lockReticle = TextureRect.new()
	lockReticle.name = "RocketLockReticle"
	lockReticle.texture = ImageTexture.create_from_image(img)
	lockReticle.size = Vector2(size, size)
	lockReticle.pivot_offset = Vector2(size * 0.5, size * 0.5)
	lockReticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lockReticle.visible = false
	hudLayer.add_child(lockReticle)

func setupOffscreenIndicators() -> void:
	offscreenArrowContainer = Control.new()
	offscreenArrowContainer.name = "OffscreenArrows"
	offscreenArrowContainer.set_anchors_preset(Control.PRESET_FULL_RECT)
	offscreenArrowContainer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hudLayer.add_child(offscreenArrowContainer)
	offscreenArrowTexture = createOffscreenArrowIcon()

func createOffscreenArrowIcon() -> ImageTexture:
	var size: int = 36
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	
	var fillCol := Color(1.0, 0.12, 0.08, 0.95)
	var borderCol := Color(1.0, 0.65, 0.55, 1.0)
	
	for x in range(6, size - 4):
		var progress: float = float(x - 6) / float(size - 11)
		var halfHeight: int = int((1.0 - progress) * (size * 0.42))
		var centerY: int = size / 2
		for y in range(centerY - halfHeight, centerY + halfHeight + 1):
			if x <= 8 or y <= centerY - halfHeight + 1 or y >= centerY + halfHeight - 1:
				img.set_pixel(x, y, borderCol)
			else:
				img.set_pixel(x, y, fillCol)
	
	return ImageTexture.create_from_image(img)

func updateOffscreenArrows() -> void:
	if shipCamera == null or offscreenArrowContainer == null:
		return
	
	var viewportSize: Vector2 = get_viewport().get_visible_rect().size
	var screenCenter: Vector2 = viewportSize * 0.5
	var margin: float = 48.0
	var maxBounds: Vector2 = screenCenter - Vector2(margin, margin)
	
	var activeDrones := get_tree().get_nodes_in_group("drones")
	var validIds: Array = []
	
	for node in activeDrones:
		var drone := node as Node3D
		if not is_instance_valid(drone) or drone.get("isExploding") == true:
			continue
		
		var id: int = drone.get_instance_id()
		validIds.append(id)
		
		if shipCamera.is_position_in_frustum(drone.global_position):
			if droneArrows.has(id):
				droneArrows[id].visible = false
			continue
		
		var arrow: TextureRect
		if droneArrows.has(id):
			arrow = droneArrows[id]
		else:
			arrow = TextureRect.new()
			arrow.texture = offscreenArrowTexture
			arrow.size = Vector2(36, 36)
			arrow.pivot_offset = Vector2(18, 18)
			offscreenArrowContainer.add_child(arrow)
			droneArrows[id] = arrow
		
		arrow.visible = true
		
		var localPos: Vector3 = shipCamera.global_transform.affine_inverse() * drone.global_position
		var dir2D := Vector2(localPos.x, -localPos.y)
		if dir2D.length_squared() < 0.0001:
			dir2D = Vector2.DOWN
		dir2D = dir2D.normalized()
		
		var scaleX: float = maxBounds.x / maxf(absf(dir2D.x), 0.001)
		var scaleY: float = maxBounds.y / maxf(absf(dir2D.y), 0.001)
		var edgeScale: float = minf(scaleX, scaleY)
		
		var screenPos: Vector2 = screenCenter + dir2D * edgeScale
		arrow.position = screenPos - arrow.pivot_offset
		arrow.rotation = dir2D.angle()
	
	for id in droneArrows.keys():
		if not validIds.has(id):
			droneArrows[id].queue_free()
			droneArrows.erase(id)

func createWeaponSlotBox(titleText: String, iconTexture: Texture2D) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(76, 84)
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
		if isRocketPathBlocked:
			rocketWeaponBox.add_theme_stylebox_override("panel", blockedSlotStyle)
			rocketWeaponBox.modulate = Color(1.0, 0.6, 0.6, 0.65)
		else:
			rocketWeaponBox.add_theme_stylebox_override("panel", inactiveSlotStyle)
			rocketWeaponBox.modulate = Color(1.0, 1.0, 1.0, 1.0)
	else:
		primaryWeaponBox.add_theme_stylebox_override("panel", inactiveSlotStyle)
		rocketWeaponBox.add_theme_stylebox_override("panel", activeSlotStyle)
		rocketWeaponBox.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if crossHair:
		crossHair.set_mode(activeWeapon)

func switchWeapon() -> void:
	if activeWeapon == WeaponSlot.PRIMARY:
		if willRocketHitGround():
			return
		activeWeapon = WeaponSlot.ROCKET
	else:
		activeWeapon = WeaponSlot.PRIMARY
	playUiSound(weaponSwitchSound, 1.0, 1.0)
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
	updateOffscreenArrows()
	updateRocketSystem(delta)

func willRocketHitGround() -> bool:
	if shipCamera == null or get_world_3d() == null:
		return false
	
	var origin: Vector3 = getRocketAimOrigin()
	var launchDir: Vector3 = getRocketAimDirection(origin)
	var spawnPos: Vector3 = origin + launchDir * 0.55
	launchDir = getRocketAimDirection(spawnPos)
	
	var targetRef: Node3D = lockedTarget
	if not is_instance_valid(targetRef):
		targetRef = findClosestVisibleDrone()
	
	var spaceState := get_world_3d().direct_space_state
	var excludeList: Array[RID] = [get_rid()]
	
	var startFloorQuery := PhysicsRayQueryParameters3D.create(spawnPos + Vector3.UP * 0.2, spawnPos - Vector3.UP * rocketMinGroundClearance)
	startFloorQuery.exclude = excludeList
	startFloorQuery.collision_mask = 1
	if spaceState.intersect_ray(startFloorQuery):
		return true
	
	var simPos: Vector3 = spawnPos
	var simVel: Vector3 = launchDir * (rocketSpeed * 0.75)
	var dt: float = 0.03
	var simDuration: float = rocketHomingDelay + 0.45
	var elapsed: float = 0.0
	
	while elapsed < simDuration:
		elapsed += dt
		if elapsed >= rocketHomingDelay and is_instance_valid(targetRef) and targetRef.get("isExploding") != true:
			var toTarget: Vector3 = targetRef.global_position - simPos
			if toTarget.length() <= 0.75:
				return false
			var desiredDir: Vector3 = toTarget.normalized()
			var newDir: Vector3 = simVel.normalized().slerp(desiredDir, clampf(rocketTurnSpeed * dt, 0.0, 1.0)).normalized()
			simVel = newDir * rocketSpeed
		
		var nextPos: Vector3 = simPos + simVel * dt
		
		var pathQuery := PhysicsRayQueryParameters3D.create(simPos, nextPos)
		pathQuery.exclude = excludeList
		pathQuery.collision_mask = 1
		var hit := spaceState.intersect_ray(pathQuery)
		if hit:
			if hit["normal"].dot(Vector3.UP) > 0.55:
				return true
			return false
		
		var clearanceQuery := PhysicsRayQueryParameters3D.create(nextPos, nextPos - Vector3.UP * rocketMinGroundClearance)
		clearanceQuery.exclude = excludeList
		clearanceQuery.collision_mask = 1
		if spaceState.intersect_ray(clearanceQuery):
			return true
		
		simPos = nextPos
	
	return false

func updateRocketSystem(delta: float) -> void:
	if rocketCooldownTimer > 0.0:
		rocketCooldownTimer = maxf(rocketCooldownTimer - delta, 0.0)
	if rocketCooldownBar:
		rocketCooldownBar.value = 1.0 - (rocketCooldownTimer / maxf(rocketCooldown, 0.01))
	
	var blockedNow: bool = willRocketHitGround()
	if blockedNow != isRocketPathBlocked:
		isRocketPathBlocked = blockedNow
		if isRocketPathBlocked and activeWeapon == WeaponSlot.ROCKET:
			activeWeapon = WeaponSlot.PRIMARY
		updateWeaponHud()
	
	if activeWeapon != WeaponSlot.ROCKET or shipCamera == null:
		lockedTarget = null
		if lockReticle:
			lockReticle.visible = false
		return
	
	var camPos: Vector3 = shipCamera.global_position
	var camForward: Vector3 = -shipCamera.global_transform.basis.z
	var bestTarget: Node3D = null
	var bestAngle: float = deg_to_rad(rocketLockAngleDegrees)
	
	for node in get_tree().get_nodes_in_group("drones"):
		var drone := node as Node3D
		if not is_instance_valid(drone) or drone.get("isExploding") == true:
			continue
		if not shipCamera.is_position_in_frustum(drone.global_position):
			continue
		
		var toDrone: Vector3 = drone.global_position - camPos
		var dist: float = toDrone.length()
		if dist > rocketMaxRange or dist < 0.2:
			continue
		
		var angle: float = camForward.angle_to(toDrone.normalized())
		if angle < bestAngle:
			bestAngle = angle
			bestTarget = drone
	
	if bestTarget != null and bestTarget != lockedTarget:
		playUiSound(lockOnSound, 1.0, 1.0)
	lockedTarget = bestTarget
	
	if lockReticle:
		if is_instance_valid(lockedTarget):
			lockReticle.visible = true
			var screenPos: Vector2 = shipCamera.unproject_position(lockedTarget.global_position)
			lockReticle.position = screenPos - lockReticle.pivot_offset
			lockReticle.rotation += delta * 2.5
		else:
			lockReticle.visible = false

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
	playUiSound(shieldHitSound if shieldHit else hullHitSound)
	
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
	isAltitudeLocked = false
	canLockOnRelease = false
	fireBoosters()
	
	if offscreenArrowContainer:
		offscreenArrowContainer.visible = false
	if lockReticle:
		lockReticle.visible = false
	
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
	playSoundAtPosition(explosionSound, global_position)
	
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
	
	var isThrusting: bool = moveForward or moveBackward or turnLeft or turnRight or boostUp
	if thrusterAudioPlayer and thrusterLoopSound:
		if isThrusting:
			if not thrusterAudioPlayer.playing:
				thrusterAudioPlayer.play()
			var targetPitch: float = 1.25 if (moveForward or boostUp) else 1.05
			thrusterAudioPlayer.pitch_scale = move_toward(thrusterAudioPlayer.pitch_scale, targetPitch, 0.05)
		else:
			if thrusterAudioPlayer.playing:
				thrusterAudioPlayer.pitch_scale = move_toward(thrusterAudioPlayer.pitch_scale, 0.8, 0.05)
				if thrusterAudioPlayer.pitch_scale <= 0.82:
					thrusterAudioPlayer.stop()

func _physics_process(delta: float) -> void:
	if isDestroyed:
		return
	
	handle_rotation(mouse_motion)
	handleLookAround(delta)
	
	moveForward = Input.is_action_pressed("move_forward")
	moveBackward = Input.is_action_pressed("move_backward")
	turnRight = Input.is_action_pressed("turn_right")
	turnLeft = Input.is_action_pressed("turn_left")
	
	var isThrustPressed: bool = Input.is_action_pressed("thrust_upwards")
	
	if Input.is_action_just_pressed("thrust_upwards"):
		if isAltitudeLocked:
			isAltitudeLocked = false
			canLockOnRelease = false
			gravity_scale = 1.5
			sleeping = false
		else:
			canLockOnRelease = true
	
	boostUp = isThrustPressed and canLockOnRelease and global_position.y <= MAX_ASCENT
	
	if not isThrustPressed and canLockOnRelease:
		canLockOnRelease = false
		if not isNearFloor():
			isAltitudeLocked = true
			targetAltitude = global_position.y
			gravity_scale = 0.0
	
	if Input.is_action_pressed("shoot"):
		shoot()
		
	mouse_motion = Vector2.ZERO

func isNearFloor() -> bool:
	if floorRayCast.is_colliding():
		var distanceToFloor: float = global_position.y - floorRayCast.get_collision_point().y
		return distanceToFloor <= hoverHeight * 1.3
	return false

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if isDestroyed:
		return
	
	var step: float = state.step
	updateSurfaceAlignment(state, step)
	
	var localInput := Vector3.ZERO
	if moveForward:
		localInput.x -= 1.0
	if moveBackward:
		localInput.x += 1.0
	if turnRight:
		localInput.z -= STRAFE_FACTOR
	if turnLeft:
		localInput.z += STRAFE_FACTOR
		
	if localInput != Vector3.ZERO:
		localInput = localInput.normalized() * MOVE_FORCE
		var worldForce: Vector3 = state.transform.basis * localInput
		state.apply_central_force(worldForce)
	
	if boostUp:
		state.apply_central_force(Vector3.UP * THRUST_UP_FORCE)
	
	if isAltitudeLocked:
		if floorRayCast.is_colliding():
			var minSafeAltitude: float = floorRayCast.get_collision_point().y + hoverHeight
			if targetAltitude < minSafeAltitude:
				targetAltitude = minSafeAltitude
		
		var altitudeError: float = targetAltitude - state.transform.origin.y
		var springForce: float = altitudeError * hoverStiffness
		var dampingForce: float = -state.linear_velocity.y * hoverDamping
		state.apply_central_force(Vector3.UP * (springForce + dampingForce))
	
	elif floorRayCast.is_colliding():
		var hitPoint: Vector3 = floorRayCast.get_collision_point()
		var distanceToFloor: float = state.transform.origin.y - hitPoint.y
		
		if distanceToFloor < hoverHeight:
			var compression: float = hoverHeight - distanceToFloor
			var springForce: float = compression * hoverStiffness
			var dampingForce: float = -state.linear_velocity.y * hoverDamping
			var totalUpForce: float = maxf(springForce + dampingForce, 0.0)
			state.apply_central_force(Vector3.UP * totalUpForce)

func updateSurfaceAlignment(state: PhysicsDirectBodyState3D, delta: float) -> void:
	floorRayCast.global_basis = Basis.IDENTITY
	floorRayCast.force_raycast_update()
	
	var targetNormal: Vector3 = Vector3.UP
	if floorRayCast.is_colliding():
		var hitPoint: Vector3 = floorRayCast.get_collision_point()
		var distanceToFloor: float = state.transform.origin.y - hitPoint.y
		if distanceToFloor <= hoverHeight * 2.5:
			var hitNormal: Vector3 = floorRayCast.get_collision_normal().normalized()
			var slopeAngle: float = rad_to_deg(hitNormal.angle_to(Vector3.UP))
			if slopeAngle <= maxSlopeAngleDegrees:
				targetNormal = hitNormal
	
	currentSurfaceNormal = currentSurfaceNormal.slerp(targetNormal, clampf(surfaceAlignSpeed * delta, 0.0, 1.0)).normalized()
	
	var yawBasis := Basis(Vector3.UP, body_rotation)
	var yawForward: Vector3 = -yawBasis.x
	var yawRight: Vector3 = -yawBasis.z
	
	var alignedRight: Vector3 = yawForward.cross(currentSurfaceNormal).normalized()
	if alignedRight.length_squared() < 0.0001:
		alignedRight = yawRight
	var alignedForward: Vector3 = currentSurfaceNormal.cross(alignedRight).normalized()
	
	state.transform.basis = Basis(-alignedForward, currentSurfaceNormal, -alignedRight).orthonormalized()

func shoot() -> void:
	if activeWeapon == WeaponSlot.PRIMARY:
		weapon1.shoot()
		weapon2.shoot()
		if crossHair:
			crossHair.trigger_fire()
	else:
		fireRocket()

func getRocketAimOrigin() -> Vector3:
	if is_instance_valid(weapon1) and is_instance_valid(weapon2):
		return (weapon1.global_position + weapon2.global_position) * 0.5
	if is_instance_valid(weaponHolder):
		return weaponHolder.global_position
	return shipCamera.global_position

func getRocketAimDirection(spawnPos: Vector3) -> Vector3:
	if shipCamera == null:
		return -global_transform.basis.x
	
	var screenCenter: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var rayOrigin: Vector3 = shipCamera.project_ray_origin(screenCenter)
	var rayDir: Vector3 = shipCamera.project_ray_normal(screenCenter)
	var aimPoint: Vector3 = rayOrigin + rayDir * rocketMaxRange
	
	var spaceState := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(rayOrigin, aimPoint)
	query.exclude = [get_rid()]
	query.collision_mask = 5
	var hit := spaceState.intersect_ray(query)
	if hit:
		aimPoint = hit["position"]
	
	var dir: Vector3 = aimPoint - spawnPos
	if dir.length_squared() < 0.0001:
		return rayDir.normalized()
	return dir.normalized()

func fireRocket() -> void:
	if rocketCooldownTimer > 0.0 or shipCamera == null:
		return
	if isRocketPathBlocked or willRocketHitGround():
		return
	
	rocketCooldownTimer = rocketCooldown
	if crossHair:
		crossHair.trigger_fire()
	
	var rocket := Node3D.new()
	rocket.name = "HomingRocket"
	
	var bodyMesh := MeshInstance3D.new()
	var bodyCyl := CylinderMesh.new()
	bodyCyl.top_radius = 0.06
	bodyCyl.bottom_radius = 0.06
	bodyCyl.height = 0.55
	var bodyMat := StandardMaterial3D.new()
	bodyMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bodyMat.albedo_color = Color(0.95, 0.95, 1.0)
	bodyMat.emission_enabled = true
	bodyMat.emission = Color(1.0, 0.5, 0.1)
	bodyMat.emission_energy_multiplier = 3.5
	bodyCyl.material = bodyMat
	bodyMesh.mesh = bodyCyl
	bodyMesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	rocket.add_child(bodyMesh)
	
	var tipMesh := MeshInstance3D.new()
	var tipCone := CylinderMesh.new()
	tipCone.top_radius = 0.005
	tipCone.bottom_radius = 0.065
	tipCone.height = 0.2
	var tipMat := StandardMaterial3D.new()
	tipMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tipMat.albedo_color = Color(1.0, 0.2, 0.05)
	tipMat.emission_enabled = true
	tipMat.emission = Color(1.0, 0.25, 0.05)
	tipMat.emission_energy_multiplier = 6.0
	tipCone.material = tipMat
	tipMesh.mesh = tipCone
	tipMesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	tipMesh.position = Vector3(0.0, 0.0, -0.37)
	rocket.add_child(tipMesh)
	
	var exhaustParticles := CPUParticles3D.new()
	exhaustParticles.amount = 32
	exhaustParticles.lifetime = 0.35
	exhaustParticles.local_coords = false
	exhaustParticles.direction = Vector3(0.0, 0.0, 1.0)
	exhaustParticles.spread = 18.0
	exhaustParticles.gravity = Vector3.ZERO
	exhaustParticles.initial_velocity_min = 1.5
	exhaustParticles.initial_velocity_max = 3.5
	var pMat := StandardMaterial3D.new()
	pMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pMat.emission_enabled = true
	pMat.emission = Color(1.0, 0.55, 0.1)
	pMat.emission_energy_multiplier = 6.0
	var pSphere := SphereMesh.new()
	pSphere.radius = 0.045
	pSphere.height = 0.09
	pSphere.material = pMat
	exhaustParticles.mesh = pSphere
	exhaustParticles.position = Vector3(0.0, 0.0, 0.3)
	rocket.add_child(exhaustParticles)
	
	var thrusterLight := OmniLight3D.new()
	thrusterLight.light_color = Color(1.0, 0.55, 0.1)
	thrusterLight.light_energy = 5.0
	thrusterLight.omni_range = 5.0
	thrusterLight.light_volumetric_fog_energy = 1.8
	rocket.add_child(thrusterLight)
	
	var launchDir: Vector3 = getRocketAimDirection(getRocketAimOrigin())
	var spawnPos: Vector3 = getRocketAimOrigin() + launchDir * 0.55
	launchDir = getRocketAimDirection(spawnPos)
	
	var targetRef: Node3D = lockedTarget
	if not is_instance_valid(targetRef):
		targetRef = findClosestVisibleDrone()
	
	get_tree().get_current_scene().add_child(rocket)
	rocket.global_position = spawnPos
	rocket.look_at(spawnPos + launchDir, Vector3.UP)
	playSoundAtPosition(rocketFireSound, spawnPos)
	
	var state := {"vel": launchDir * (rocketSpeed * 0.75), "life": 4.0, "elapsed": 0.0, "exploded": false}
	var shipRid: RID = get_rid()
	
	var explodeFn := func(hitPos: Vector3) -> void:
		if state["exploded"]:
			return
		state["exploded"] = true
		
		var boom := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.45
		s.height = 0.9
		var bMat := StandardMaterial3D.new()
		bMat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bMat.albedo_color = Color(1.0, 0.55, 0.1, 0.95)
		bMat.emission_enabled = true
		bMat.emission = Color(1.0, 0.4, 0.05)
		bMat.emission_energy_multiplier = 8.0
		s.material = bMat
		boom.mesh = s
		get_tree().get_current_scene().add_child(boom)
		boom.global_position = hitPos
		playSoundAtPosition(rocketExplosionSound, hitPos)
		
		var tw := boom.create_tween()
		tw.set_parallel(true)
		tw.tween_property(boom, "scale", Vector3(3.8, 3.8, 3.8), 0.32)
		tw.tween_property(bMat, "albedo_color:a", 0.0, 0.32)
		tw.chain().tween_callback(boom.queue_free)
		rocket.queue_free()
	
	var tree := get_tree()
	var onFrame := Callable()
	onFrame = func() -> void:
		if not is_instance_valid(rocket) or state["exploded"]:
			if tree.process_frame.is_connected(onFrame):
				tree.process_frame.disconnect(onFrame)
			return
		
		var dt: float = get_process_delta_time()
		state["life"] -= dt
		state["elapsed"] += dt
		if state["life"] <= 0.0:
			explodeFn.call(rocket.global_position)
			return
		
		var currentVel: Vector3 = state["vel"]
		if state["elapsed"] >= rocketHomingDelay and is_instance_valid(targetRef) and targetRef.get("isExploding") != true:
			var toTarget: Vector3 = targetRef.global_position - rocket.global_position
			if toTarget.length() <= 0.75:
				if targetRef.has_method("takeDamage"):
					targetRef.takeDamage(rocketDamage)
				explodeFn.call(targetRef.global_position)
				return
			var desiredDir: Vector3 = toTarget.normalized()
			var newDir: Vector3 = currentVel.normalized().slerp(desiredDir, clampf(rocketTurnSpeed * dt, 0.0, 1.0)).normalized()
			currentVel = newDir * rocketSpeed
			state["vel"] = currentVel
		
		var nextPos: Vector3 = rocket.global_position + currentVel * dt
		var spaceState := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(rocket.global_position, nextPos)
		query.exclude = [shipRid]
		query.collision_mask = 5
		var hit := spaceState.intersect_ray(query)
		
		if hit:
			var collider: Object = hit["collider"]
			if collider and collider.has_method("takeDamage"):
				collider.takeDamage(rocketDamage)
			explodeFn.call(hit["position"])
			return
		
		rocket.global_position = nextPos
		if currentVel.length_squared() > 0.001:
			rocket.look_at(rocket.global_position + currentVel, Vector3.UP)
	
	tree.process_frame.connect(onFrame)

func findClosestVisibleDrone() -> Node3D:
	if shipCamera == null:
		return null
	var camPos: Vector3 = shipCamera.global_position
	var bestDrone: Node3D = null
	var bestDist: float = rocketMaxRange
	for node in get_tree().get_nodes_in_group("drones"):
		var drone := node as Node3D
		if not is_instance_valid(drone) or drone.get("isExploding") == true:
			continue
		if not shipCamera.is_position_in_frustum(drone.global_position):
			continue
		var dist: float = camPos.distance_to(drone.global_position)
		if dist < bestDist:
			bestDist = dist
			bestDrone = drone
	return bestDrone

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
