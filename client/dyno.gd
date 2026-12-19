extends Control
var points:PackedVector2Array
var small:=false

func _draw():
	for row in 4:
		var y=size.y*row/3.
		draw_line(Vector2(0,y),Vector2(size.x,y),Color("ffffff30"),1.)
	for series in 2:
		var line=PackedVector2Array()
		for i in points.size():
			line.append(Vector2(size.x*i/64.,size.y*(1.-points[i][series]/(550. if series==0 else 375.))))
		draw_polyline(line,Color("f59e0b") if series==0 else Color("e2e8f0"),2.,true)
