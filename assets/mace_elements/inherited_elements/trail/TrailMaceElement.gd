class_name TrailMaceElement

extends BaseMaceElement

@onready var trail: Node3D = $trail
@onready var dock: MeshInstance3D = $trail/Fork/EndMarker

@onready var delimiter1: MeshInstance3D = $trail/Delimiter1
@onready var delimiter2: MeshInstance3D = $trail/Delimiter2
@onready var delimiter3: MeshInstance3D = $trail/Delimiter3
@onready var delimiter4: MeshInstance3D = $trail/Delimiter4

@onready var door: Door = $Door

static var sharedLightMaterial: StandardMaterial3D

func _ready() -> void:
	door.open()
	setupOrangeLights()

func setupOrangeLights() -> void:
	var orangeColor := Color(1.0, 0.45, 0.0)
	
	if sharedLightMaterial == null:
		sharedLightMaterial = StandardMaterial3D.new()
		sharedLightMaterial.albedo_color = orangeColor
		sharedLightMaterial.emission_enabled = true
		sharedLightMaterial.emission = orangeColor
		sharedLightMaterial.emission_energy_multiplier = 3.0
	
	var foundLights = trail.find_children("Light*", "MeshInstance3D", true, false)
	for node in foundLights:
		var lightMesh := node as MeshInstance3D
		if lightMesh:
			lightMesh.set_surface_override_material(0, sharedLightMaterial)
			
			var omniLight := OmniLight3D.new()
			omniLight.light_color = orangeColor
			omniLight.light_energy = 1.5
			omniLight.omni_range = 4.0
			omniLight.omni_attenuation = 1.5
			omniLight.shadow_enabled = false
			
			var offsetToCenter: float = -signf(lightMesh.position.z) * 0.25
			omniLight.position = Vector3(0.0, 0.2, offsetToCenter)
			
			lightMesh.add_child(omniLight)

func getInstanceId() -> String:
	return str("Trail@", str(get_instance_id()))

func getDockPosition() -> Vector3:
	return dock.global_position

func onBodyEntered(body: Node3D) -> void:
	if body is Ship:
		print(str("entered --> ", str(body)))
		onShipEntered()

func onBodyExited(body: Node3D) -> void:
	if body is Ship:
		print(str("exited --> ", str(body)))		

func extend(extendedElement: BaseMaceElement) -> void:
	print(str("extending trail element --> ", str(get_instance_id())))
	var createdSuccessor: BaseMaceElement
	if (getRandom()):
		createdSuccessor = MaceElementFactoryInstance.buildTrailElement()
	else:
		createdSuccessor = MaceElementFactoryInstance.buildForkElement()
	createdSuccessor.acceptPosition(getDockPosition())
	var newRotation = extendedElement.rotationDegrees
	createdSuccessor.rotateY(newRotation)
	createdSuccessor.rotationDegrees = newRotation
	get_tree().get_current_scene().add_child(createdSuccessor)

func removeDoor() -> void:
	door.queue_free()
