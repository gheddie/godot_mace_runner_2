@tool
class_name CrossHairDefault
extends Control

const TOP_OFFSET = 100

func _draw() -> void:
	var sizeFactor: int = TOP_OFFSET
	
	draw_circle(Vector2(0, -sizeFactor), 3, Color.WHITE)
	
	draw_line(Vector2(16, -sizeFactor), Vector2(24, -sizeFactor), Color.MAGENTA, 2.0)
	draw_line(Vector2(-16, -sizeFactor), Vector2(-24, -sizeFactor), Color.MAGENTA, 2.0)
	
	draw_line(Vector2(0, 16 - sizeFactor), Vector2(0, 24 - sizeFactor), Color.MAGENTA, 2.0)
	draw_line(Vector2(0, -16 - sizeFactor), Vector2(0, -24 - sizeFactor), Color.MAGENTA, 2.0)
