extends Control
var rev := 0.
var limit := 6200.
func _draw():
	var center = size*.5
	var radius = size.x*.47
	var start = PI*.78
	var sweep = PI*1.44
	draw_arc(center,radius,start,start+sweep,96,Color("454b55"),4,true)
	var end = clampf(rev/limit,0.,1.)
	for region in [[0.,.76,"e2e8f0"],[.76,.92,"f59e0b"],[.92,1.,"e6392e"]]:
		if end>region[0]:
			draw_arc(center,radius,start+sweep*region[0],start+sweep*minf(end,region[1]),80,Color(region[2]),5,true)
	for i in 25:
		var axis=Vector2.from_angle(start+sweep*i/24.)
		draw_line(center+axis*(radius-9.),center+axis*(radius-(16. if i%4==0 else 12.)),Color("9ca3af"),1.5,true)
