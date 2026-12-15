class_name HomingRocket
extends Area3D

@export var speed: float = 28.0
@export var turnSpeed: float = 5.5
@export var damage: float = 65.0
@export var lifetime: float = 6.0

var target: Node3D = null
var shooter: Node3D = null
var velocity: Vector3 = Vector3.ZERO
var hasExploded: bool = false

func _ready() -> void:
	top_level = true
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	
	if get_child_count() == 0:
		buildDefaultVisuals()
	
	velocity = -global_transform.basis.z.normalized() * speed
	
	get_tree().create_timer(lifetime).timeout.connect(func():
		if is_inside_tree() and not hasExploded:
			explode()
	)

func setup(newTarget: Node3D, newShooter: Node3D = null) -> void:
	target = newTarget
	shooter = newShooter

func buildDefaultVisuals() -> void:
	var colShape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	colShape.shape = sphere
	add_child(colShape)
	
	var bodyMeshInstance := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.08
	cyl.height = 0.55
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.35, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.05)
	mat.emission_energy_multiplier = 2.5
	cyl.material = mat
	bodyMeshInstance.mesh = cyl
	bodyMeshInstance.rotation_degrees.x = 90.0
	add_child(bodyMeshInstance)
	
	var trail := CPUParticles3D.new()
	trail.position = Vector3(0.0, 0.0, 0.3)
	trail.amount = 36
	trail.lifetime = 0.35
	trail.local_coords = false
	trail.direction = Vector3(0.0, 0.0, 1.0)
	trail.spread = 12.0
	trail.gravity = Vector3.ZERO
	trail.initial_velocity_min = 1.5
	trail.initial_velocity_max = 3.5
	var trailMat := StandardMaterial3D.new()
	trailMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trailMat.emission_enabled = true
	trailMat.emission = Color(1.0, 0.65, 0.15)
	trailMat.emission_energy_multiplier = 4.0
	var trailMesh := SphereMesh.new()
	trailMesh.radius = 0.06
	trailMesh.height = 0.12
	trailMesh.material = trailMat
	trail.mesh = trailMesh
	add_child(trail)

func _physics_process(delta: float) -> void:
	if hasExploded:
		return
	
	var forwardDir: Vector3 = -global_transform.basis.z.normalized()
	if is_instance_valid(target) and target.is_inside_tree():
		var targetPos: Vector3 = target.global_position
		var desiredDir: Vector3 = (targetPos - global_position).normalized()
		if desiredDir.length_squared() > 0.0001:
			forwardDir = forwardDir.slerp(desiredDir, clampf(turnSpeed * delta, 0.0, 1.0)).normalized()
			look_at(global_position + forwardDir, Vector3.UP)
	
	velocity = forwardDir * speed
	global_position += velocity * delta

func _on_body_entered(body: Node) -> void:
	if hasExploded or body == shooter:
		return
	applyHit(body)
	explode()

func _on_area_entered(area: Area3D) -> void:
	if hasExploded:
		return
	var ownerNode: Node = area.get_parent()
	if area == shooter or ownerNode == shooter:
		return
	if area.has_method("takeDamage") or area.has_method("take_damage"):
		applyHit(area)
		explode()
	elif ownerNode and (ownerNode.has_method("takeDamage") or ownerNode.has_method("take_damage")):
		applyHit(ownerNode)
		explode()

func applyHit(hitNode: Node) -> void:
	if not is_instance_valid(hitNode):
		return
	if hitNode.has_method("takeDamage"):
		hitNode.takeDamage(damage)
	elif hitNode.has_method("take_damage"):
		hitNode.take_damage(damage)

func explode() -> void:
	if hasExploded:
		return
	hasExploded = true
	
	var particles := CPUParticles3D.new()
	particles.top_level = true
	particles.global_position = global_position
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 32
	particles.lifetime = 0.55
	particles.spread = 180.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 8.0
	
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.05)
	mat.emission_energy_multiplier = 5.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.08
	mesh.height = 0.16
	mesh.material = mat
	particles.mesh = mesh
	
	get_tree().current_scene.add_child(particles)
	get_tree().create_timer(0.7).timeout.connect(func():
		if is_instance_valid(particles):
			particles.queue_free()
	)
	queue_free()
