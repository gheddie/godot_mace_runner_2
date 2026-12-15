@tool
extends StaticBody3D

@export_group("Positionslichter")
@export var blinkEnabled: bool = false
@export var blinkSpeed: float = 2.5
@export var minEnergy: float = 0.2
@export var maxEnergy: float = 4.5
@export_enum("Gleichmäßig (Pulsieren)", "Stroboskop (Doppelblitz)", "Lauflicht (Reihenfolge)") var blinkMode: int = 1

var lampMaterials: Array[StandardMaterial3D] = []
var timePassed: float = 0.0

func _ready() -> void:
	_collect_materials()

func _collect_materials() -> void:
	lampMaterials.clear()
	var model := get_node_or_null("SpaceshipBody")
	if model == null:
		return
	
	for i in range(1, 9):
		var posiNode := model.get_node_or_null("Posi" + str(i)) as MeshInstance3D
		if posiNode != null and posiNode.material_override is StandardMaterial3D:
			# Eigenes Material pro Lampe duplizieren, damit Lauflichter einzeln leuchten können
			var uniqueMat := posiNode.material_override.duplicate() as StandardMaterial3D
			posiNode.material_override = uniqueMat
			lampMaterials.append(uniqueMat)

func _process(delta: float) -> void:
	if lampMaterials.is_empty():
		_collect_materials()
		if lampMaterials.is_empty():
			return
	
	if not blinkEnabled:
		for mat in lampMaterials:
			mat.emission_energy_multiplier = maxEnergy
		return
	
	timePassed += delta * blinkSpeed
	
	match blinkMode:
		0: # Gleichmäßiges Sinus-Pulsieren
			var wave := (sin(timePassed * TAU) + 1.0) * 0.5
			var energy := lerpf(minEnergy, maxEnergy, wave)
			for mat in lampMaterials:
				mat.emission_energy_multiplier = energy
				
		1: # Realistischer Flugzeug-/Raumschiff-Stroboskop-Doppelblitz
			var cycle := fmod(timePassed, 1.0)
			var isFlash := (cycle < 0.08) or (cycle >= 0.16 and cycle < 0.24)
			var energy := maxEnergy if isFlash else minEnergy
			for mat in lampMaterials:
				mat.emission_energy_multiplier = energy
				
		2: # Lauflicht von Posi1 bis Posi8
			for idx in range(lampMaterials.size()):
				var phase := fmod(timePassed - (float(idx) / float(lampMaterials.size())), 1.0)
				if phase < 0.0:
					phase += 1.0
				var pulse := clampf(1.0 - (phase * 4.0), 0.0, 1.0)
				lampMaterials[idx].emission_energy_multiplier = lerpf(minEnergy, maxEnergy, pulse)
