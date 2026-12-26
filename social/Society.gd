extends RefCounted
const AXES=["affection","trust","respect","fear","resentment","dependency","attraction","familiarity","suspicion","obligation"]
const CATALOG=[
	["rehearsal","Station band",4,"instrument"],
	["election","Crew council",0,"ballot"],
	["first aid training","First responders",3,"kit"],
	["debate","Opposition",1,"journal"],
	["patrol","Watch partners",5,"lamp"],
	["concert","Station band",4,"instrument"],
	["games","Recreation club",0,"cards"],
	["shared meal","Mess committee",2,"meal"],
	["investigation","Inquiry team",1,"journal"],
	["party","Recreation club",0,"cards"],
	["emergency meeting","Crew council",0,"ballot"],
	["study session","Study group",1,"journal"],
	["memorial","Remembrance circle",5,"lamp"],
	["pact","Mutual protection",3,"kit"],
	["private meeting","Secret alliance",1,"cards"]]

static func initialize(s):
	s.groups=[]
	s.activities=[]
	for i in range(6):
		var p=s.people[i]
		p.bonds=[]
		p.next_event=8+i*4+s.rng.randi_range(0,9)
		p.commitment=-1
		for j in range(6):
			var b={}
			for k in AXES: b[k]=0.0
			if i!=j:
				b.trust=p.traits.loyalty/10.0
				b.suspicion=p.traits.suspicion/10.0
				b.attraction=s.rng.randi_range(0,10)
			p.bonds.append(b)

static func bond(s,i,j,delta,why):
	if i==j: return
	var p=s.people[i]
	var b=p.bonds[j]
	b.familiarity=minf(100,b.familiarity+2)
	b.affection=clampf(b.affection+delta*(1+b.attraction/60),-100,100)
	b.trust=clampf(b.trust+delta,-100,100)
	b.respect=clampf(b.respect+delta*0.65,-100,100)
	b.suspicion=clampf(b.suspicion-delta,0,100)
	b.resentment=clampf(b.resentment-delta,0,100)
	b.fear=clampf(b.fear-delta*p.traits.neuroticism/70.0,0,100)
	if why=="care":
		b.obligation=minf(100,b.obligation+6)
		b.dependency=minf(100,b.dependency+3)
	p.relationships[j]=clampi(roundi((b.trust+b.affection-b.resentment-b.suspicion-b.fear)*0.25),-100,100)
	s.emit_event("bond",i,[j,delta,why])

static func propose(s,i,index):
	var p=s.people[i]
	if p.commitment>=0 or p.target>=0 or p.transit>=0: return
	var spec=CATALOG[index]
	var members=[i]
	for j in range(6):
		if j==i: continue
		var q=s.people[j]
		if q.commitment>=0 or q.target>=0: continue
		if q.transit>=0: continue
		if not s._audible(p.pos,q.pos) and not (index in [0,5,1,10] and s.power): continue
		var b=q.bonds[i]
		s._observe(j,"invite",p.name,"Invitation to "+spec[0])
		if b.trust+b.obligation+q.social*0.4+q.traits.sociability*0.22-b.fear-b.suspicion>8:
			members.append(j)
		if members.size()==2 and index in [13,14]: break
	if members.size()<2: return
	var id=s.activities.size()
	var event={"id":id,"host":i,"kind":index,"members":members,"start":s.clock+23,"end":s.clock+31,"stage":"preparing","present":[]}
	s.activities.append(event)
	for it in s.items:
		if it.type==spec[3] and it.holder<0 and s.zone(it.pos)==spec[2] and it.reserved<0:
			it.reserved=id
			break
	for j in members:
		s.people[j].commitment=id
		s.invite(j,spec[2])
		s.people[j].until_time=event.end
	s._record(p.name+" invites "+str(members.size()-1)+" to a "+spec[0]+" in "+s.NAMES[spec[2]]+".")
	if index in [0,5,1,10] and s.power: s._record("Intercom • "+p.name+" calls for a "+spec[0]+".")
	s.emit_event("propose",i,[spec[0],members])

static func finish(s,e,attendees):
	var spec=CATALOG[e.kind]
	e.stage="failed"
	if e.host in attendees and attendees.size()>=2 and s.Physical.available(s,spec[3],spec[2],attendees):
		e.stage="completed"
		var group={}
		for item in s.groups:
			if item.name==spec[1] and item.leader in attendees:
				group=item
				break
		if group.is_empty():
			group={"name":spec[1],"members":[],"leader":e.host,"sessions":0}
			s.groups.append(group)
		group.sessions+=1
		var winner=e.host
		var high=-INF
		for i in attendees:
			var p=s.people[i]
			if i not in group.members: group.members.append(i)
			p.social=maxf(0,p.social-30)
			p.stress=maxf(0,p.stress-12)
			if e.kind==7: p.need=0
			if e.kind==12: p.mood.grief=maxf(0,p.mood.grief-25)
			if e.kind==8: s._observe(i,"inquiry","Station","We compared our accounts of the manifest.")
			if e.kind==11: p.traits.curiosity=mini(100,p.traits.curiosity+1)
			if e.kind==10: p.mood.fear*=0.65
			if e.kind==14: p.bonds[e.host].trust+=4
			if e.kind==2: p.skill+=1
			if e.kind==4: p.mood.fear*=0.5
			if e.kind==13: p.buddy=attendees[1] if i==attendees[0] else attendees[0]
			var votes=p.traits.assertiveness*0.1
			for j in attendees:
				if i==j: continue
				votes+=s.people[j].bonds[i].respect
				bond(s,i,j,-2 if e.kind==3 and p.traits.assertiveness>60 else 3,spec[0])
			if votes>high:
				high=votes
				winner=i
			s._observe(i,"gathering",spec[1],"Attended "+spec[0])
		if e.kind==1:
			group.leader=winner
			s._record(s.cast[winner]+" elected by the council.")
	for it in s.items:
		if it.reserved==e.id: it.reserved=-1
	for j in e.members:
		if s.people[j].commitment==e.id:
			s.people[j].commitment=-1
			s.people[j].until_time=0
	s._record(spec[0].capitalize()+" "+e.stage+" • "+str(attendees.size())+" attended.")
	s.emit_event(e.stage,e.host,[spec[0],attendees])

static func step(s):
	for e in s.activities:
		if e.stage in ["failed","completed"]: continue
		if not e.has("prepared") and s.zone(s.people[e.host].pos)==CATALOG[e.kind][2]:
			var room_id=CATALOG[e.kind][2]
			if room_id<4 and s.people[e.host].pos.distance_to(s.furniture[room_id].get_center())<135:
				var rect=s.furniture[room_id]
				rect.position.x+=20 if rect.position.x<s.ROOMS[room_id].position.x+60 else -20
				s.move_prop(room_id,rect,e.host)
				e.prepared=true
		var room=CATALOG[e.kind][2]
		var present=[]
		for j in e.members:
			var p=s.people[j]
			if s.zone(p.pos)==room and p.target<0:
				present.append(j)
				p.wait=maxf(p.wait,1.2)
		if e.stage=="preparing" and e.host in present and present.size()>=2 and s.clock>=e.start-16:
			e.start=s.clock
			e.end=s.clock+7
		if s.clock>=e.start and e.stage=="preparing":
			e.stage="running"
			e.present=present
			s.emit_event("attendance",e.host,[e.id,present])
		if s.clock>=e.end:
			var stayed=[]
			for j in present:
				if j in e.present: stayed.append(j)
			finish(s,e,stayed)
	for i in range(6):
		var p=s.people[i]
		if p.transit>=0: continue
		if s.clock<p.next_event or p.commitment>=0 or p.target>=0: continue
		p.next_event=s.clock+s.rng.randi_range(9,20)
		var options=[[1,10,9],[11,3,6],[2,7,13],[8,14,3],[4,7,13],[0,5,6]][i]
		var k=options[s.rng.randi_range(0,2)]
		if s.peaceful and i==2 and s.clock>90 and not s.cooldowns.has("remembrance"):
			k=12
			s.cooldowns.remembrance=s.clock
		elif p.stress>80: k=10 if i==0 else 13
		if p.need>55 and k!=12: k=7
		if i==5 and not s.groups.any(func(g): return g.name=="Station band") and s.peaceful: k=0
		if i==5 and s.groups.any(func(g): return g.name=="Station band") and not s.activities.any(func(e): return e.kind==5 and e.stage=="completed"): k=5
		if k==5 and not s.groups.any(func(g): return g.name=="Station band"): k=0
		propose(s,i,k)
