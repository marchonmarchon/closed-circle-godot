extends RefCounted

static func _plan(s,p: Dictionary, goal: int):
	p.goal = goal
	s.emit_event("route",s.people.find(p),[goal,p.objective])
	var start = Vector2i((p.pos/10.0).round())
	var destination: Vector2 = s.ROOMS[goal].get_center() + Vector2((s.people.find(p)%3-1)*56, -30 if s.people.find(p)<3 else 30)
	if p.target>=0 and p.tool<0 and p.supply>=0 and goal==p.supply:
		destination=s.furniture[goal].get_center()
	elif p.target>=0 and p.tool>=0 and p.last.has(p.target):
		destination=p.last[p.target].pos
	var key=[s.doors.duplicate(),s.furniture.duplicate()]
	if key!=s.layout_key:
		s.layout_key=key
		s.grid.region=Rect2i(0,0,74,64)
		s.grid.cell_size=Vector2(10,10)
		s.grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER
		s.grid.update()
		for y in range(64):
			for x in range(74):
				s.grid.set_point_solid(Vector2i(x,y),not s._walkable(Vector2(x,y)*10))
	var occupied=[]
	for other in s.people:
		if other.name==p.name: continue
		var cell=Vector2i((other.pos/10.0).round())
		for y in range(-3,4):
			for x in range(-3,4):
				var v=cell+Vector2i(x,y)
				if v!=start and s.grid.is_in_boundsv(v) and not s.grid.is_point_solid(v) and other.pos.distance_to(Vector2(v)*10)<27:
					s.grid.set_point_solid(v,true)
					occupied.append(v)
	var best=INF
	var finish=start
	var origin=Vector2i(s.ROOMS[goal].position/10)
	for y in range(1,24):
		for x in range(1,34):
			var v=origin+Vector2i(x,y)
			if s.grid.is_point_solid(v): continue
			var d=destination.distance_squared_to(Vector2(v)*10)
			if d<best:
				best=d
				finish=v
	p.route=[]
	if best<INF and not s.grid.is_point_solid(start):
		for point in s.grid.get_point_path(start,finish): p.route.append(point)
	for v in occupied: s.grid.set_point_solid(v,false)
	if p.route.is_empty():
		p.wait=1.5
		p.blocked[goal]=s.clock
		s.emit_event("unreachable",s.people.find(p),[goal])

static func _walkable(s,v: Vector2) -> bool:
	if not Rect2(43,83,674,534).has_point(v): return false
	var inside = Rect2(43,310,674,80).has_point(v)
	for r in s.ROOMS:
		if r.grow(-13).has_point(v): inside = true
	for i in range(4):
		if s.doors[i] and Rect2(s.DOORS[i]-Vector2(15,20),Vector2(30,40)).has_point(v): inside = true
	if not inside: return false
	for r in s.furniture:
		if r.grow(13).has_point(v): return false
	return true
