@tool
class_name CrossHairDefault
extends Control

const TOP_OFFSET = 100

var zoomFactor: int

func _draw() -> void:
	
	print(str("drawing with zoom factor -->"), str(zoomFactor))
	
	var sizeFactor: int = calculateSizeFactor()
	
	draw_circle(Vector2(0,-sizeFactor), 3, Color.WHITE)
	
	draw_line(Vector2(16,-sizeFactor), Vector2(24,-sizeFactor), Color.MAGENTA, 2.0)
	draw_line(Vector2(-16,-sizeFactor), Vector2(-24,-sizeFactor), Color.MAGENTA, 2.0)
	
	draw_line(Vector2(0,16-sizeFactor), Vector2(0,24-sizeFactor), Color.MAGENTA, 2.0)
	draw_line(Vector2(0,-16-sizeFactor), Vector2(0,-24-sizeFactor), Color.MAGENTA, 2.0)
	
	draw_string(ThemeDB.fallback_font, Vector2(64, 64), str(zoomFactor), HORIZONTAL_ALIGNMENT_LEFT, -1, ThemeDB.fallback_font_size)	

func calculateSizeFactor() -> int:
	"""
	if zoomFactor == 0:
		return TOP_OFFSET
	else:
		return TOP_OFFSET * zoomFactor
		"""
	return TOP_OFFSET
