class_name Weapon

extends StaticBody3D

@onready var trigger: MeshInstance3D = $weapon/Cylinder_001/Trigger

var bullet: PackedScene = preload("res://assets/bullet/Bullet.tscn")	
var bulletInstance: Bullet

var rigidBulletTemplate: PackedScene = preload("res://assets/bullet/RigidBullet.tscn")	

@onready var weaponAnim: AnimationPlayer = $weapon/AnimationPlayer

@onready var shootingRaycast: RayCast3D = $ShootingRaycast

func shoot() -> void:
	if !weaponAnim.is_playing():
		weaponAnim.play("ShootAction")
		flyBullet()

func flyBullet() -> void:	
	bulletInstance = bullet.instantiate()
	bulletInstance.position = trigger.global_position
	bulletInstance.transform.basis = trigger.global_transform.basis
	get_tree().get_current_scene().add_child(bulletInstance)	
	"""
	var bullet_instance = rigidBulletTemplate.instantiate()
	# Get the muzzle's global position and direction
	var muzzle_position = trigger.global_transform.origin
	var muzzle_direction = trigger.global_transform.basis.z # Or transform.x for local forward
	# Add bullet to the scene tree
	get_tree().get_root().add_child(bullet_instance)
	bullet_instance.global_transform.origin = muzzle_position
	# Apply an impulse (force) to make it move
	bullet_instance.apply_central_impulse(muzzle_direction * 500) # Adjust force (500) as needed [4, 9]
	"""
