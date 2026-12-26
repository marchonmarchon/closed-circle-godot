extends "res://core/WorldState.gd"
const Perception=preload("res://world/Perception.gd")
const Navigation=preload("res://world/Navigation.gd")
const Society=preload("res://social/Society.gd")
const Physical=preload("res://world/Physical.gd")
const Mind=preload("res://characters/Mind.gd")
const Planner=preload("res://intelligence/Planner.gd")
const Actions=preload("res://world/Actions.gd")
const Checkpoint=preload("res://core/Checkpoint.gd")

func replay(seed_value,entries,until_frame,free=false):
	start_case(seed_value,free)
	var index=0
	while frame<until_frame and phase=="Watch":
		while index<entries.size() and entries[index][0]==frame:
			var e=entries[index]
			index+=1
			match e[1]:
				"call": gather()
				"power": toggle_power()
				"lock": lock_door(e[3][0])
				"rescue": rescue()
				"door": toggle(e[3][0])
				"move": move_prop(e[3][0],e[3][1])
		advance(0.05)

func toggle(i):
	if i<0 or i>=4 or phase!="Watch" or culprit>=0 or locks[i]: return
	for p in people:
		if doors[i] and p.pos.distance_to(DOORS[i])<30: return
	doors[i]=not doors[i]
	emit_event("door",-1,[i,doors[i]])
	_replan_all()
	_record(NAMES[i]+" door toggled")

func move_prop(i,r,actor=-1):
	if i<0 or i>=4 or phase!="Watch" or culprit>=0: return
	if r.grow(24).has_point(DOORS[i]) or not ROOMS[i].grow(-15).encloses(r): return
	for p in people:
		if r.grow(15).has_point(p.pos): return
	furniture[i]=r
	if equipment[i].docked: equipment[i].pos=r.get_center()
	emit_event("move" if actor==-1 else "rearrange",actor,[i,r])
	_replan_all()

func advance(delta):
	if phase!="Watch" or paused: return
	carry+=delta*speed
	while carry+0.00000001>=0.05 and phase=="Watch" and not paused:
		carry=maxf(0,carry-0.05)
		frame+=1
		tick(0.05)

func chronicle(kind,args):
	history.append([clock,kind]+args)
	emit_event(kind,-1,args)

func explain(i):
	var p=people[i]
	return [p.objective+"   /   "+p.why, "Plan   "+", ".join(p.plan), "Fear %d    Anger %d    Hope %d    Guilt %d"%[p.mood.fear,p.mood.anger,p.mood.hope,p.mood.guilt],"Seed %d    •    %d recorded events"%[initial_seed,journal.size()]]

func _pause():
	paused = not paused
	emit_event("pause",-1,[paused])

func _speed():
	speed = 1.0 if speed >= 4.0 else speed * 2.0

func _record(s: String):
	events.append("%05.1f  %s" % [clock,s])
	if events.size() > 150: events.pop_front()
	logged.emit()

func _walkable(v: Vector2) -> bool:
	return Navigation._walkable(self,v)

func _plan(p: Dictionary, goal: int):
	return Navigation._plan(self,p,goal)

func _visible(a: Vector2,b: Vector2) -> bool:
	return Perception._visible(self,a,b)

func _replan_all():
	for p in people:
		if not p.route.is_empty(): _plan(p,p.goal)

func _choose_goal(i: int) -> int:
	var p: Dictionary = people[i]
	if p.injury>15 and p.target<0 and p.commitment<0:
		p.objective="Seek treatment"
		p.why="Injury limits speed"
		p.plan=["travel","treatment"]
		return 3
	if p.buddy>=0 and p.target<0 and p.commitment<0 and p.need<45 and p.last.has(p.buddy) and p.last[p.buddy].room!=zone(p.pos):
		p.why="Following a protection pact"
		p.objective="Follow "+cast[p.buddy]
		p.plan=["follow"]
		return p.last[p.buddy].room
	if p.target>=0:
		if p.tool<0:
			p.supply=-1
			var cost=INF
			for r in range(4):
				if p.missing.get(r,-100)+30>clock or p.blocked.get(r,-100)+10>clock: continue
				var distance=p.pos.distance_to(p.known_tools.get(r,furniture[r].get_center()))
				if distance<cost:
					cost=distance
					p.supply=r
			if p.supply>=0:
				p.objective="Check supplies"
				var loc=zone(p.known_tools.get(p.supply,furniture[p.supply].get_center()))
				return loc if loc>=0 else p.supply
		elif p.last.has(p.target) and clock-p.last[p.target].time<25:
			p.objective="Look for "+cast[p.target]
			return p.last[p.target].room
	if p.invite>=0 and clock<p.until_time and p.blocked.get(p.invite,-100)+10<=clock:
		p.objective="Join crew meeting"
		return p.invite
	return Planner.routine(self,i)

func _audible(a: Vector2,b: Vector2) -> bool:
	return Perception._audible(self,a,b)

func _observe(i: int,kind: String,subject: String,detail: String):
	Mind.remember(people[i],clock,kind,subject,detail)
	emit_event("observation",i,[kind,subject,detail])

func _social_step():
	for i in range(people.size()):
		var p: Dictionary = people[i]
		p.social = minf(100,p.social+float([1.4,0.5,0.9,1.1,0.7,1.2][i]))
		for j in range(i+1,people.size()):
			var q: Dictionary = people[j]
			var key = "%d:%d" % [i,j]
			if dark_at(p) or dark_at(q) or not _visible(p.pos,q.pos) or p.pos.distance_to(q.pos)>100: continue
			if clock-float(cooldowns.get(key,-30.0))<20.0: continue
			cooldowns[key] = clock
			p.social = maxf(0,p.social-25)
			q.social = maxf(0,q.social-25)
			var a = i if rng.randf()<0.5 else j
			var b = j if a == i else i
			encounter(a,b)
			dialogue.emit(a,b)
			break

func _say(i: int,j: int,line: String):
	var p: Dictionary = people[i]
	var q: Dictionary = people[j]
	var msg: String = p.name+" to "+q.name+": "+line
	emit_event("speech",i,[j,line])
	_record(msg)
	for k in range(people.size()):
		if k == i or _audible(p.pos,people[k].pos):
			people[k].mem.append(msg)
			if people[k].mem.size()>200: people[k].mem.pop_front()
			_observe(k,"speech",p.name,line)

func start_case(seed_value,free=false):
	peaceful=free
	rng.seed = seed_value
	initial_seed=seed_value
	frame=0
	carry=0.0
	journal.clear()
	generation += 1
	phase = "Watch"
	paused = false
	online = false
	speed = 1
	clock = 0
	social_tick = 0
	selected = 0
	drag = -1
	choice = -1
	culprit = -1
	victim = -1
	incident = 0
	result_text = ""
	people.clear()
	events.clear()
	found.clear()
	notes.clear()
	cooldowns.clear()
	doors = [true,true,true,true]
	furniture = [Rect2(65,110,85,45),Rect2(440,110,85,45),Rect2(65,530,85,45),Rect2(440,530,85,45)]
	meeting = 0
	owners=[-1,-1,-1,-1]
	history=[]
	rescued=false
	blackout=false
	tags = [0,1,2,3,4,5]
	for i in range(6):
		var j = rng.randi_range(i,5)
		var tmp = tags[i]
		tags[i] = tags[j]
		tags[j] = tmp
		var room = tags[i]%4
		people.append({"name":cast[i],"pos":ROOMS[room].get_center()+Vector2(60 if tags[i]>=4 else 0,0),"room":room,"goal":room,"route":[],"wait":float(i)+2,"need":0.0,"mem":[],"relationships":[0,0,0,0,0,0],"social":20.0,"observations":[],"objective":"On watch"})
		var p=people[i]
		p.merge({"target":-1,"supply":-1,"tool":-1,"invite":-1,"until_time":0.0,"last":{},"stress":rng.randi_range(15,55),"nerve":rng.randi_range(0,25),"grudge":[0,0,0,0,0,0],"reason":"","taken":0.0,"started":0.0,"losses":0,"switch_time":-1.0,"clash":-1.0,"spoken":0})
		Mind.initialize(p,i,rng)
	Physical.init(self)
	Society.initialize(self)
	refresh.emit()
	_record("Free watch • The crew remembers last winter’s lost expedition." if peaceful else "The relief launch has five seats. Six of us are stranded.")
	if not peaceful: _record("Radio deadline 03:00. Try to keep everyone alive or investigate a death.")

func zone(v):
	for r in range(ROOMS.size()):
		if ROOMS[r].grow(-10).has_point(v): return r
	return -1

func badge(i):
	return ["Amber","Indigo","Jade"][int(tags[i])%3]+" / "+["wave","star"][int(tags[i]) / 3]

func inspect_room(r):
	if phase!="Search": return
	if r not in found: found.append(r)
	refresh.emit()
	notice.emit(notes[r])

func verdict(i):
	if phase!="Trial" or i==victim or i<0 or i>=6: return
	emit_event("vote",-1,[i])
	phase = "Aftermath"
	result_text = ("Correct verdict" if i==culprit else "Wrong verdict")+"\n\nYou accused "+cast[i]+". "+cast[culprit]+" killed "+cast[victim]+" in the "+scene_name()+" with the "+weapon_name()+".\n\nOnly "+cast[culprit]+" wore "+badge(culprit)+". The equipment trace and distress scan identify the same badge. " +people[culprit].reason+""
	result_text+="\n\n%ds   Decision   ·   %ds   Item taken   ·   %ds   Attack"%[people[culprit].started,people[culprit].taken,incident]
	refresh.emit()

func _save():
	var ok=Checkpoint.write(self)
	refresh.emit()
	notice.emit("Checkpoint saved." if ok else "Cannot write checkpoint.")

func _load():
	if Checkpoint.read(self):
		refresh.emit()
	else:
		notice.emit("Cannot load checkpoint.")

func change(next_phase):
	phase=next_phase
	refresh.emit()

func scene_name():
	if victim<0: return NAMES[meeting]
	var place=zone(people[victim].pos)
	if place>=0: return NAMES[place]
	return "upper landing" if people[victim].pos.x>=800 else "central corridor"

func weapon_name():
	return TOOLS[people[culprit].tool]

func invite(i,r):
	var p=people[i]
	p.invite=r
	p.until_time=clock+18
	if p.target<0 and p.transit<0:
		p.route.clear()
		p.wait=0.3

func gather():
	if culprit>=0: return
	emit_event("call",-1,[])
	for i in range(6): invite(i,0)
	_record("Intercom • All crew to the lounge.")

func abandon(i):
	var p=people[i]
	if p.tool>=0:
		owners[p.tool]=-1
		equipment[p.tool].pos=p.pos
		equipment[p.tool].history.append([frame,"drop",i,p.pos])
		emit_event("drop",i,[p.tool,p.pos])
	p.tool=-1
	p.switch_time=-1.0
	p.target=-1
	p.supply=-1
	p.route.clear()
	p.wait=1
	chronicle("cancel",[i])

func rescue():
	if culprit>=0: return
	emit_event("rescue",-1,[])
	rescued=true
	for i in range(6):
		if people[i].target>=0: abandon(i)
		people[i].stress=0
	_record("Intercom • A second boat is confirmed. Everyone has a seat.")
	refresh.emit()

func encounter(a,b):
	var p=people[a]
	var q=people[b]
	if peaceful and rng.randf()<0.65:
		_say(a,b,["Who wants to play cards?","There's a new book upstairs.","Let's make lunch.","Did you hear the foghorn?","I've sorted the parcels.","Can we rehearse today?"][a])
		_say(b,a,["Count me in.","Give me a minute.","I can help.","Tell me more.","I'm off duty.","Meet me after the broadcast."][b])
		Society.bond(self,a,b,2,"chat")
		Society.bond(self,b,a,2,"chat")
		return
	var tension=0.20+(p.stress+q.stress)/390.0-p.relationships[b]*0.035
	if not rescued and rng.randf()<clampf(tension*(0.38 if peaceful else 0.79),0.08,0.8):
		_say(a,b,["I need you off the list.","Your name wasn't on the original roster.","I need that seat for a patient.","Who put you ahead of me?","Your luggage is already off the boat.","The mainland cleared me first."][a])
		_say(b,a,["We agreed to draw lots.","I've got a copy of the list.","I won't be left here.","Who told you that?","Don't touch my things.","I'll check with the mainland."][b])
		q.grudge[a]+=2
		q.losses+=1
		Mind.react(q,"dispute")
		q.clash=clock
		q.stress=mini(100,q.stress+24)
		p.stress=mini(100,p.stress+8)
		Society.bond(self,a,b,-1,"argument")
		Society.bond(self,b,a,-4,"argument")
		chronicle("dispute",[b,a])
		for k in range(6):
			if k!=a and k!=b and _audible(p.pos,people[k].pos):
				_observe(k,"dispute",p.name,"I heard "+p.name+" challenge "+q.name+"'s place.")
				Society.bond(self,k,a,-1,"witness")
	elif p.grudge[b]>0 or q.grudge[a]>0:
		_say(a,b,"I'm sorry. Let's take our chances together.")
		_say(b,a,"All right. Put both names back.")
		for pair in [[a,b],[b,a]]:
			var u=people[pair[0]]
			u.grudge[pair[1]]=0
			Mind.react(u,"peace")
			u.stress=maxi(0,u.stress-30)
			Society.bond(self,pair[0],pair[1],4,"peace")
			if u.target==pair[1]: abandon(pair[0])
	else:
		var topic=rng.randi_range(0,1)
		_say(a,b,OPENERS[a][topic])
		_say(b,a,REPLIES[b][topic])
		Society.bond(self,a,b,2,"chat")
		Society.bond(self,b,a,2,"chat")
		q.stress=maxi(0,q.stress-9)
		if not rescued and a in [3,4] and share_rumor(a,b):
			return
		if p.bonds[b].trust>20 and p.commitment<0 and q.commitment<0:
			_say(a,b,"Meet me in the library?")
			invite(a,1)
			invite(b,1)

func share_rumor(a,b):
	for ob in people[a].observations.slice(-15):
		if ob.kind!="dispute" or ob.subject==cast[b]: continue
		var subject=cast.find(ob.subject)
		if subject<0 or people[b].relationships[a]<0: continue
		var key="rumor-%d-%d"%[b,subject]
		if cooldowns.has(key): continue
		cooldowns[key]=clock
		_say(a,b,"Keep this between us. "+ob.detail)
		_observe(b,"rumor",cast[a],"Secondhand from "+cast[a]+": "+ob.detail)
		Society.bond(self,b,subject,-2,"rumor")
		people[b].stress=mini(100,people[b].stress+6)
		chronicle("rumor",[a,b,subject])
		return true
	return false

func think():
	Physical.step(self)
	Society.step(self)

	for i in range(6):
		var p=people[i]
		for j in range(6):
			if i==j: continue
			var q=people[j]
			var r=zone(q.pos)
			if r>=0 and not dark_at(q) and _visible(p.pos,q.pos):
				p.last[j]={"pos":q.pos,"room":r,"time":clock}
		Mind.update(p,clock)
		if rescued or peaceful: continue
		p.stress=clampi(p.stress+(1 if p.need>35 or p.social>45 else 0),0,100)
		if p.transit>=0: continue
		if p.target<0:
			var best=107+p.traits.morality*0.14
			for j in range(6):
				if p.grudge[j]<=0 or p.losses<2 or p.commitment>=0: continue
				var score=p.stress+p.nerve+12*p.grudge[j]+p.mood.anger*0.08-p.relationships[j]*2
				if score>best:
					best=score
					p.target=j
			if p.target>=0:
				p.reason=p.name+" feared losing a seat after "+cast[p.target]+" challenged their place."
				p.started=clock
				p.route.clear()
				p.wait=0
				chronicle("intent",[i,p.target])
			continue
		if clock-p.started>60 or p.stress<30:
			p.grudge[p.target]=0
			abandon(i)
			continue
		if p.tool<0:
			for t in range(4):
				var it=equipment[t]
				if owners[t]<0 and not it.docked and _visible(p.pos,it.pos) and not dark_at(p):
					p.known_tools[t]=it.pos
					p.missing.erase(t)
					if p.pos.distance_to(it.pos)<55: p.supply=t
			var r=p.supply
			if r>=0 and zone(p.pos)==r and p.pos.distance_to(furniture[r].get_center())<=72 and (owners[r]!=-1 or p.pos.distance_to(equipment[r].pos)>72):
				p.missing[r]=clock
				p.supply=-1
				p.wait=0
				_observe(i,"missing",TOOLS[r],"The shelf was empty.")
				continue
			if not Actions.allowed(self,i,"take",r): continue
			p.origin=NAMES[zone(p.pos)] if zone(p.pos)>=0 else "corridor"
			equipment[r].docked=false
			equipment[r].pos=p.pos
			equipment[r].history.append([frame,"take",i,p.pos])
			owners[r]=i
			p.tool=r
			p.taken=clock
			p.route.clear()
			p.wait=0
			chronicle("pickup",[i,r])
			for k in range(6):
				if k!=i and not dark_at(p) and _visible(people[k].pos,p.pos):
					_observe(k,"pickup",p.name,"I saw "+p.name+" take the "+TOOLS[r]+".")
			continue
		var q=people[p.target]
		if not Actions.allowed(self,i,"confront",p.target): continue
		var observers=[]
		for k in range(6):
			if k!=i and k!=p.target and _visible(p.pos,people[k].pos) and not dark_at(people[k]): observers.append(k)
		if not observers.is_empty() and zone(p.pos)==1 and p.nerve>=12 and p.switch_time<0:
			p.switch_time=clock
			chronicle("lights",[i])
			_record("Library circuit tripped. Emergency lights in five seconds.")
			for k in observers: _observe(k,"switch",p.name,"I saw "+p.name+" at the light controls.")
			continue
		if not observers.is_empty() and not dark_at(p) and p.stress+p.nerve<114:
			if clock-p.spoken>10 and _audible(p.pos,q.pos):
				p.spoken=clock
				_say(i,p.target,"Can we settle this in the infirmary?")
				if q.relationships[i]>=-3 and q.commitment<0:
					invite(p.target,3)
					p.last[p.target]={"room":3,"pos":ROOMS[3].get_center(),"time":clock}
					p.route.clear()
					p.wait=1
			continue
		resolve_case(i,p.target,observers)
		return
	if not peaceful and clock>=180:
		phase="Aftermath"
		result_text="Everyone survived.\n\n"+("The second boat brought all six home." if rescued else "The crew held out until radio contact returned. The station arranged a second crossing.")
		refresh.emit()

func resolve_case(i,j,observers):
	var p=people[i]
	culprit=i
	victim=j
	incident=clock
	equipment[p.tool].pos=people[j].pos
	equipment[p.tool].history.append([frame,"scene",i,people[j].pos])
	meeting=maxi(0,zone(people[j].pos))%4
	blackout=dark_at(p)
	chronicle("incident",[i,j,p.tool])
	var erased=p.nerve>12 and observers.is_empty()
	if erased: chronicle("wipe",[i,p.tool])
	for k in range(6):
		if k in [i,j]: continue
		if k in observers and not blackout and _visible(people[k].pos,people[j].pos):
			_observe(k,"sight",cast[i],"I saw "+cast[i]+" strike "+cast[j]+" with the "+weapon_name()+".")
		elif _audible(people[k].pos,people[j].pos):
			_observe(k,"sound","Impact","I heard an impact near "+scene_name()+". I couldn't see who did it.")
	var mark=badge(i).split(" / ")
	notes[meeting]="Scene • "+cast[j]+" was found in the "+scene_name()+" beside the "+weapon_name()+". "+("The handle has been wiped." if erased else "The handle carries a partial print.")
	notes[(meeting+1)%4]="Equipment record • At %ds the %s left the %s. "%[p.taken,weapon_name(),p.origin]+("The handle is clean, but the checkout pad retained " if erased else "The handle retained ")+mark[0]+" enamel."
	notes[(meeting+2)%4]="Distress recorder • At %ds the second badge pressed against %s's sensor bore a %s stamp."%[clock,cast[j],mark[1]]
	notes[(meeting+3)%4]="Station log • "+("Library lights failed during the struggle. " if blackout else ("Power was off. " if not power else "Power was on at the scene. "))+"Each crew badge has a unique enamel and stamp. Compare both with the crew roster."
	_record("An impact. The crew calls for help.")
	drag=-1
	refresh.emit()

func _case_tick():
	if culprit>=0 and clock-incident>=3:
		phase="Search"
		refresh.emit()

func testimony(i):
	if i==culprit: return "I never touched the "+weapon_name()+". I was looking for the others."
	for kind in ["sight","switch","pickup","sound","dispute","speech"]:
		for ob in people[i].observations.slice(-30):
			if ob.kind==kind and ob.confidence>0.25:
				return ("I heard "+ob.subject+" say: " if kind=="speech" else "")+str(ob.detail).left(115)
	return "I didn't see enough to name anyone."

func library_dark():
	for p in people:
		if p.switch_time>=0 and clock-p.switch_time<5: return true
	return false

func dark_at(p):
	return zone(p.pos)==1 and (library_dark() or not power)

func tick(delta):
	if phase!="Watch": return
	if phase == "Watch" and not paused:
		if culprit >= 0:
			clock += delta
			_case_tick()
			pass
			return
		var dt = delta
		clock += dt
		_case_tick()
		if phase != "Watch" or culprit >= 0: return
		for i in range(people.size()):
			var p: Dictionary = people[i]
			if p.transit>=0:
				Physical.portal(self,p)
				Physical.follow_items(self,p)
				continue
			Actions.progress(self,i)
			p.need = minf(100,p.need+dt*0.8)
			if p.route.is_empty():
				p.velocity=0.0
				p.wait -= dt
				if p.wait <= 0:
					var g = Planner.choose(self,i)
					_plan(p,g)
			else:
				var target: Vector2 = p.route[0]
				var door = -1 if p.yielding else DOORS.find(target)
				if door >= 0 and not doors[door]: continue
				var vmax=85.0-p.injury-0.18*p.mood.exhaustion
				if zone(p.pos)==5 and weather=="Rain": vmax*=0.75
				if p.buddy>=0 and _visible(p.pos,people[p.buddy].pos) and p.pos.distance_to(people[p.buddy].pos)>90: vmax*=0.65
				p.velocity=move_toward(p.velocity,vmax,180*dt)
				var next: Vector2 = p.pos.move_toward(target,p.velocity*dt)
				if not _walkable(next):
					_plan(p,p.goal)
					continue
				var blocked = false
				for j in range(people.size()):
					if j != i and next.distance_to(people[j].pos)<26 and next.distance_to(people[j].pos)<p.pos.distance_to(people[j].pos): blocked = true
				if blocked:
					p.velocity=0
					p.wait += dt
					if p.wait > 1.5:
						p.route = []
						p.wait = 1.0
						Navigation.yield_space(self,p)
					continue
				p.pos = next
				Physical.follow_items(self,p)
				if p.pos.distance_to(target)<0.5:
					p.route.pop_front()
					if p.route.is_empty():
						if p.yielding:
							p.yielding=false
							p.wait=0.25+i*0.12
							continue
						p.retries=0
						if p.trip>=0:
							p.transit=p.trip
							p.boarding=24 if p.trip==1 else 50
							p.trip=-1
							continue
						p.room = p.goal
						p.wait = rng.randf_range(3,8)
						Actions.arrive(self,i)
						
						
						emit_event("arrive",i,[p.room])
						_record(p.name+" entered "+NAMES[p.room])
		social_tick += dt
		if social_tick >= 1.0:
			social_tick -= 1.0
			_social_step()
			think()
			if phase!="Watch": return



func toggle_power():
	if phase!="Watch" or culprit>=0: return
	power=not power
	emit_event("power",-1,[power])
	_record("Station power "+("restored" if power else "lost • lift and library lights offline"))
	_replan_all()

func lock_door(i):
	if i<0 or i>=4 or phase!="Watch" or culprit>=0: return
	if doors[i]: toggle(i)
	if doors[i]: return
	locks[i]=not locks[i]
	emit_event("lock",-1,[i,locks[i]])
	_record(NAMES[i]+(" locked" if locks[i] else " unlocked"))
