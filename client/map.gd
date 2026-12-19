extends Node2D
var roads:PackedVector2Array
func _draw():
	if not roads.is_empty():
		draw_multiline(roads,Color("9ca3af"),3.,false)
