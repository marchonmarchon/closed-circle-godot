extends RefCounted

static func _audible(s,a: Vector2,b: Vector2) -> bool:
	if a.distance_to(b)>220: return false
	var steps = maxi(1,ceili(a.distance_to(b)/4))
	for i in range(steps+1):
		var v = a.lerp(b,float(i)/steps)
		var clear = Rect2(30,310,700,80).has_point(v)
		for r in s.ROOMS:
			if r.grow(-2).has_point(v): clear = true
		for j in range(4):
			if s.doors[j] and Rect2(s.DOORS[j]-Vector2(22,5),Vector2(44,10)).has_point(v): clear = true
		if not clear: return false
	return true

static func _visible(s,a: Vector2,b: Vector2) -> bool:
	if a.distance_to(b)>160: return false
	var steps = maxi(1,ceili(a.distance_to(b)/5))
	for i in range(steps+1):
		var v = a.lerp(b,float(i)/steps)
		var clear = Rect2(30,310,700,80).has_point(v)
		for r in s.ROOMS:
			if r.grow(-2).has_point(v): clear = true
		for j in range(4):
			if s.doors[j] and Rect2(s.DOORS[j]-Vector2(22,5),Vector2(44,10)).has_point(v): clear = true
		for r in s.furniture:
			if r.has_point(v): clear = false
		if not clear: return false
	return true
