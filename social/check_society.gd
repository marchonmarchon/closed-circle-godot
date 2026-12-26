extends RefCounted

static func run(g):
	g.start_case(31,true)
	g.toggle_power()
	g.lock_door(0)
	g.toggle(0)
	assert(not g.power and g.locks[0] and not g.doors[0])
	g.lock_door(0)
	g.toggle(0)
	assert(g.doors[0])
	assert(not g._visible(Vector2(200,200),Vector2(1000,200)))
	assert(not g._walkable(Vector2(1200,120)))
	var item=g.items[0]
	g.people[0].pos=item.pos
	g.people[1].pos=item.pos+Vector2(35,0)
	assert(g.Physical.transfer(g,0,0,0))
	assert(not g.Physical.transfer(g,0,1,1))
	assert(g.Physical.transfer(g,0,0,1))
	assert(g.Physical.transfer(g,0,1,-1))
	assert(item.history.size()==3 and item.holder==-1 and item.owner==0)
	var tally={}
	for n in range(10):
		g.start_case(n,true)
		for t in range(300):
			g.advance(1.0)
			assert(g.phase=="Watch" and g.culprit==-1)
			for it in g.items:
				for i in range(6):
					assert((it.id in g.people[i].inventory)==(it.holder==i))
					if it.holder==i: assert(it.pos==g.people[i].pos)
			for p in g.people:
				assert(g._walkable(p.pos))
				assert(p.bonds.size()==6)
				for q in g.people:
					if p.name!=q.name: assert(p.pos.distance_to(q.pos)>=25.99)
			if t==44:
				g._save()
				g.advance(5)
				var data=var_to_bytes(g.Checkpoint.snapshot(g))
				g._load()
				g.advance(5)
				assert(data==var_to_bytes(g.Checkpoint.snapshot(g)))
		for e in g.journal:
			var key=e[1]
			if key=="completed": key+=" "+e[3][0]
			tally[key]=tally.get(key,0)+1
	for key in ["lift","stairs","use","transfer","rearrange","attendance","bond","weather"]:
		assert(tally.has(key))
	print("SOCIETY PASS ",tally)

static func endurance(g):
	g.start_case(123,true)
	var last=[]
	var idle=[0,0,0,0,0,0]
	var longest=0
	for p in g.people: last.append(p.pos)
	for t in range(3600):
		g.advance(1)
		for i in range(6):
			var p=g.people[i]
			idle[i]=idle[i]+1 if last[i]==p.pos else 0
			longest=maxi(longest,idle[i])
			last[i]=p.pos
			assert(g._walkable(p.pos))
			for j in range(i): assert(p.pos.distance_to(g.people[j].pos)>=25.99)
		assert(idle.min()<120)
		assert(longest<600)
	print("ENDURANCE PASS ",longest," stationary seconds, ",g.groups.size()," groups")
