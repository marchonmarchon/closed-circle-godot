extends RefCounted

static func _plan(s,p: Dictionary, goal: int):
	p.goal = goal
	p.yielding=false
	s.emit_event("route",s.people.find(p),[goal,p.objective])
	var start = Vector2i((p.pos/10.0).round())
	var destination: Vector2 = s.ROOMS[goal].get_center() + Vector2((s.people.find(p)%3-1)*56, -30 if s.people.find(p)<3 else 30)
	if p.target>=0 and p.tool<0 and p.supply>=0:
		destination=p.known_tools.get(p.supply,s.furniture[p.supply].get_center())
	elif p.target>=0 and p.tool>=0 and p.last.has(p.target):
		destination=p.last[p.target].pos
	var crossing=(p.pos.x>=800)!=(goal>=4)
	p.trip=-1
	if crossing:
		p.trip=1 if s.power and (p.injury>0 or absf(p.pos.x-float(int(p.pos.x>=800))*800-680)<300) else 0
		destination=s.Physical.PORTALS[p.trip]+(s.Physical.OFFSET if p.pos.x>=800 else Vector2.ZERO)
	var key=[s.doors.duplicate(),s.furniture.duplicate()]
	if key!=s.layout_key:
		s.layout_key=key
		s.grid.region=Rect2i(0,0,154,64)
		s.grid.cell_size=Vector2(10,10)
		s.grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER
		s.grid.update()
		for y in range(64):
			for x in range(154):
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
	if crossing:
		origin=Vector2i(destination/10)-Vector2i(3,3)
	for y in range(1,6 if crossing else 24):
		for x in range(1,6 if crossing else 34):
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
		if best<INF and not s.grid.is_point_solid(start) and not s.grid.get_point_path(start,finish).is_empty():
			s.emit_event("queue",s.people.find(p),[goal])
		else:
			s.emit_event("unreachable",s.people.find(p),[goal])
		p.blocked[goal]=s.clock
		p.retries+=1
		if p.retries>=2:
			yield_space(s,p)
			p.retries=0

static func _walkable(s,v: Vector2) -> bool:
	if v.x>=800:
		var u=v-Vector2(800,0)
		if Rect2(390,70,88,92).has_point(u): return false
		if Rect2(44,324,672,52).has_point(u): return true
		for j in range(4):
			if s.ROOMS[j].grow(-14).has_point(u): return true
			if absf(u.x-s.DOORS[j].x)<20 and absf(u.y-s.DOORS[j].y)<25: return true
		return false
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

# Find a short, collision-free step that clears a threshold or a stalled queue.
static func yield_space(s,p):
	var best=-INF
	var point=p.pos
	var index=s.people.find(p)
	var offset=Vector2(800,0) if p.pos.x>=800 else Vector2.ZERO
	for k in range(16):
		var direction=Vector2.RIGHT.rotated((k+index)*PI/8)
		for distance in [12,24,36,48,60]:
			var candidate=p.pos+direction*distance
			if not s._walkable(candidate) or not s._walkable(candidate-direction*6): break
			var nearest=100.0
			for q in s.people:
				if q.name!=p.name:
					nearest=minf(nearest,Geometry2D.get_closest_point_to_segment(q.pos,p.pos,candidate).distance_to(q.pos))
			if nearest<25.999: break
			var clearance=100.0
			for q in s.people:
				if q.name!=p.name: clearance=minf(clearance,q.pos.distance_to(candidate))
			var portal=90.0
			for door in s.DOORS: portal=minf(portal,candidate.distance_to(door+offset))
			var score=clearance+portal*0.8+distance*0.2
			if score>best:
				best=score
				point=candidate
	if point!=p.pos:
		p.route=[point]
		p.yielding=true
		p.wait=0
		s.emit_event("yield",index,[point])
