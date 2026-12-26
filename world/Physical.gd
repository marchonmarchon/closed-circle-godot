extends RefCounted
const PORTALS=[Vector2(80,350),Vector2(680,350)]
const OFFSET=Vector2(800,0)
const SUPPLIES=["cards","journal","meal","kit","instrument","lamp","ballot","cards"]
const LOCATIONS=[0,1,2,3,4,5,0,1]

static func init(s):
	s.items=[]
	s.equipment=[]
	for r in range(4):
		s.equipment.append({"home":r,"pos":s.furniture[r].get_center(),"docked":true,"history":[]})
	s.weather="Clear"
	s.power=true
	s.locks=[false,false,false,false]
	s.queue=[[],[]]
	for i in range(6):
		var p=s.people[i]
		p.merge({"inventory":[],"retries":0,"yielding":false,"known_tools":{},"origin":"","injury":0.0,"skill":1 if i==2 else 0,"velocity":0.0,"transit":-1,"boarding":0,"buddy":-1,"trip":-1,"next_use":0,"rested":0})
	for id in range(SUPPLIES.size()):
		var r=LOCATIONS[id]
		s.items.append({"id":id,"type":SUPPLIES[id],"holder":-1,"owner":-1,"pos":s.ROOMS[r].get_center()+Vector2(25 if id<6 else -25,35),"condition":100,"history":[],"reserved":-1})

static func available(s,kind,room,members):
	for it in s.items:
		if it.type==kind and it.condition>0 and (it.holder in members or (it.holder<0 and s.zone(it.pos)==room)): return true
	return false

static func transfer(s,id,actor,to):
	if s.phase!="Watch" or s.culprit>=0 or id<0 or id>=s.items.size() or actor<0 or actor>=6 or to< -1 or to>=6: return false
	var item=s.items[id]
	var p=s.people[actor]
	if item.holder==to or item.reserved>=0: return false
	if item.holder==-1:
		if to!=actor or p.pos.distance_to(item.pos)>62 or not s._visible(p.pos,item.pos): return false
	elif item.holder!=actor: return false
	if to>=0:
		if s.people[to].inventory.size()>=2: return false
		if to!=actor and (p.pos.distance_to(s.people[to].pos)>62 or not s._visible(p.pos,s.people[to].pos)): return false
	if item.holder>=0: p.inventory.erase(id)
	if to>=0:
		s.people[to].inventory.append(id)
		if item.owner<0: item.owner=to
	item.holder=to
	item.pos=p.pos if to<0 else s.people[to].pos
	item.history.append([s.frame,actor,to,item.pos])
	s.emit_event("transfer",actor,[id,to,item.pos])
	return true

static func portal(s,p):
	var i=s.people.find(p)
	var lane=p.transit
	var line=s.queue[lane]
	if lane==1 and not s.power:
		line.erase(i)
		p.transit=-1
		p.route.clear()
		p.wait=0
		return
	if i not in line: line.append(i)
	if line[0]!=i: return
	p.boarding-=1
	if p.boarding>0: return
	if p.boarding< -60:
		line.erase(i)
		p.transit=-1
		p.wait=1
		p.blocked[p.goal]=s.clock
		return
	var end=PORTALS[lane]+(OFFSET if p.pos.x<800 else Vector2.ZERO)
	for q in s.people:
		if q.pos.distance_to(end)<27:
			p.boarding=mini(-1,p.boarding)
			if q.transit>=0:
				line.erase(i)
				p.transit=-1
				p.wait=0.5
				p.route.clear()
				p.trip=-1
			return
	line.pop_front()
	p.transit=-1
	p.pos=end
	p.route.clear()
	s.emit_event("lift" if lane else "stairs",i,[end])
	s._plan(p,p.goal)

static func step(s):
	if int(s.clock)%30==0:
		s.weather=["Clear","Rain","Fog"][s.rng.randi_range(0,2)]
		s.emit_event("weather",-1,[s.weather])
	for i in range(6):
		var p=s.people[i]
		if p.transit>=0: continue
		var r=s.zone(p.pos)
		if r==5 and s.weather=="Rain" and s.rng.randf()<0.05 and p.injury==0:
			p.injury=32
			s._record(p.name+" slipped on the wet deck.")
			s.emit_event("injury",i,[32])
		if r==3 and p.injury>0:
			p.injury=maxf(0,p.injury-4)
			s.emit_event("treatment",i,[p.injury])
		if p.next_use>s.clock or p.commitment>=0: continue
		if p.inventory.is_empty():
			for it in s.items:
				if it.holder==-1 and it.condition>0 and (it.type in ["meal","kit","cards"] or p.commitment>=0) and transfer(s,it.id,i,i):
					p.next_use=s.clock+5
					break
		else:
			var it=s.items[p.inventory[0]]
			it.condition=maxi(0,it.condition-1)
			if it.type=="meal":
				p.need=0
				if r==2: it.condition=100
			if it.type=="kit":
				p.injury=maxf(0,p.injury-12)
				for j in range(6):
					if s.people[j].injury>0 and s._visible(p.pos,s.people[j].pos) and p.pos.distance_to(s.people[j].pos)<65:
						s.people[j].injury=maxf(0,s.people[j].injury-12-p.skill*4)
						s.Society.bond(s,j,i,3,"care")
						s.emit_event("care",i,[j])
			if it.type=="journal": s._observe(i,"read","Journal","Reviewed the duty list.")
			if it.type in ["instrument","cards"]: p.mood.boredom=0
			s.emit_event("use",i,[it.id,it.condition])
			var gifted=false
			for j in range(6):
				if i==j or s.people[j].inventory.size()>0: continue
				if p.relationships[j]>=1 and transfer(s,it.id,i,j):
					s.Society.bond(s,j,i,3,"care")
					s.people[j].next_use=s.clock+5
					gifted=true
					break
			if not gifted and r>=0: transfer(s,it.id,i,-1)
			p.next_use=s.clock+10

static func follow_items(s,p):
	for id in p.inventory: s.items[id].pos=p.pos
	if p.tool>=0: s.equipment[p.tool].pos=p.pos
