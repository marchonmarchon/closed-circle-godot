extends RefCounted
const ROUTINES=[0,1,3,0,2,1]
const EFFECTS={
	"eat":["fed"],"rest":["rested"],"read":["informed"],"meet":["company"],"take":["equipped"],"locate":["located"],"confront":["resolved"],"explore":["visited"]}
const REQUIRES={"confront":["equipped","located"],"take":["near item"],"locate":["sighting"],"eat":["at table"],"meet":["near crew"],"rest":["at bed"],"read":["at shelf"]}

static func expand(goal,facts):
	var todo=[]
	for key in REQUIRES.get(goal,[]):
		if key in facts: continue
		var producer=""
		for verb in EFFECTS:
			if key in EFFECTS[verb]: producer=verb
		if producer=="": todo.append("seek "+key)
		else: todo.append_array(expand(producer,facts))
	todo.append(goal)
	return todo

static func choose(s,i):
	var p=s.people[i]
	var r=s._choose_goal(i)
	if p.target>=0:
		var facts=[]
		if p.tool>=0: facts.append("equipped")
		if p.last.has(p.target): facts.append("sighting")
		p.plan=expand("confront",facts)
		p.why="Grievance with "+s.cast[p.target]
	elif p.invite>=0 and s.clock<p.until_time and r==p.invite:
		p.plan=expand("meet",[])
		p.why="Accepted an invitation"
	s.emit_event("decision",i,[p.why,p.plan,p.scores])
	return r

static func routine(s,i):
	var p=s.people[i]
	var m=p.mood
	var t=p.traits
	var company=s.rng.randi_range(0,3)
	var best=-INF
	for j in p.last:
		var memory=p.last[j]
		var rank=p.relationships[j]*(1+t.loyalty/100.0)-(s.clock-memory.time)
		if rank>best:
			best=rank
			company=memory.room
	var preferred=ROUTINES[i] if s.rng.randf()<0.68 else s.rng.randi_range(4,7)
	var places={"eat":2,"rest":6,"read":1,"meet":company,"explore":preferred if p.room!=preferred else (p.room+s.rng.randi_range(1,7))%8}
	p.scores={"eat":p.need*1.8,"rest":m.exhaustion+m.fear*0.5,"read":t.curiosity*0.35+m.boredom+t.conscientiousness*0.1,"meet":p.social+t.sociability*0.24-m.paranoia*0.3,"explore":30+t.ambition*0.1+s.rng.randf_range(0,20)}
	var winner="explore"
	for verb in p.scores:
		if p.blocked.get(places[verb],-100)+10>s.clock and places[verb]!=s.zone(p.pos): p.scores[verb]-=150
		if p.scores[verb]>p.scores[winner]: winner=verb
	if p.decided is String and s.clock<p.commit_until and p.scores[p.decided]+15>p.scores[winner]:
		winner=p.decided
	else: p.commit_until=s.clock+4
	p.decided=winner
	p.objective={"eat":"Find food","rest":"Recover","read":"Study logs","meet":"Seek company","explore":"Personal routine"}[winner]
	p.plan=expand(winner,[])
	p.why="%s scored %.1f"%[winner,p.scores[winner]]
	return places[winner]
