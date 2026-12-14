@tool
class_name CrossHairDefault
extends Control

const TOP_OFFSET: float = 100.0

enum Mode { PRIMARY, ROCKET }

var current_mode: Mode = Mode.PRIMARY
var fire_expand: float = 0.0
var pulse_time: float = 0.0

func _process(delta: float) -> void:
	var needs_redraw := false
	if fire_expand > 0.001:
		fire_expand = lerpf(fire_expand, 0.0, clampf(delta * 14.0, 0.0, 1.0))
		needs_redraw = true
	if current_mode == Mode.ROCKET:
		pulse_time += delta * 4.5
		needs_redraw = true
	if needs_redraw:
		queue_redraw()

func set_mode(new_mode: int) -> void:
	current_mode = Mode.ROCKET if new_mode == 1 else Mode.PRIMARY
	queue_redraw()

func trigger_fire() -> void:
	fire_expand = 1.0
	queue_redraw()

func _draw() -> void:
	var center := Vector2(0.0, -TOP_OFFSET)
	var shadow := Color(0.0, 0.0, 0.0, 0.7)
	
	if current_mode == Mode.PRIMARY:
		var cyan := Color(0.25, 0.88, 1.0, 0.95)
		var orange := Color(1.0, 0.5, 0.1, 0.9)
		var gap: float = 12.0 + fire_expand * 8.0
		var length: float = 10.0
		
		# Kontrast-Schatten & Fadenkreuz-Linien
		var dirs := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
		for d in dirs:
			var p1: Vector2 = center + d * gap
			var p2: Vector2 = center + d * (gap + length)
			draw_line(p1, p2, shadow, 4.0)
			draw_line(p1, p2, cyan, 2.0)
		
		# Seitliche Zielbögen
		var arc_r: float = 28.0 + fire_expand * 5.0
		draw_arc(center, arc_r, deg_to_rad(-32.0), deg_to_rad(32.0), 16, shadow, 3.5)
		draw_arc(center, arc_r, deg_to_rad(-32.0), deg_to_rad(32.0), 16, orange, 1.5)
		draw_arc(center, arc_r, deg_to_rad(148.0), deg_to_rad(212.0), 16, shadow, 3.5)
		draw_arc(center, arc_r, deg_to_rad(148.0), deg_to_rad(212.0), 16, orange, 1.5)
		
		# Zentraler Punkt
		draw_circle(center, 3.5, shadow)
		draw_circle(center, 2.0, Color.WHITE)
	else:
		var orange := Color(1.0, 0.45, 0.08, 0.95)
		var gold := Color(1.0, 0.85, 0.3, 0.95)
		var pulse: float = sin(pulse_time) * 2.5
		var box_r: float = 24.0 + pulse + fire_expand * 8.0
		var corner: float = 9.0
		
		# 4 Lock-On Ecken
		var signs := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for s in signs:
			var c: Vector2 = center + Vector2(s.x * box_r, s.y * box_r)
			var h_end: Vector2 = c - Vector2(s.x * corner, 0.0)
			var v_end: Vector2 = c - Vector2(0.0, s.y * corner)
			draw_line(c, h_end, shadow, 4.0)
			draw_line(c, v_end, shadow, 4.0)
			draw_line(c, h_end, orange, 2.0)
			draw_line(c, v_end, orange, 2.0)
		
		# Innere Ziel-Raute
		var d_r: float = 7.0 + fire_expand * 3.0
		var pts := PackedVector2Array([
			center + Vector2(0.0, -d_r),
			center + Vector2(d_r, 0.0),
			center + Vector2(0.0, d_r),
			center + Vector2(-d_r, 0.0),
			center + Vector2(0.0, -d_r)
		])
		draw_polyline(pts, shadow, 3.5)
		draw_polyline(pts, gold, 1.5)
		draw_circle(center, 2.0, Color.WHITE)
