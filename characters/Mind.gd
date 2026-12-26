extends RefCounted

const TRAITS=["sociability","empathy","assertiveness","conscientiousness","neuroticism","curiosity","impulsivity","loyalty","ambition","suspicion","morality","adaptability"]
const EMOTIONS=["fear","anger","hope","loneliness","guilt","grief","paranoia","confidence","exhaustion","boredom","desperation"]

static func initialize(p,i,rng):
	p.traits={}
	p.missing={}
	p.blocked={}
	for t in TRAITS: p.traits[t]=rng.randi_range(15,85)
	p.traits.sociability=[90,20,58,70,40,65][i]
	p.traits.empathy=[60,45,95,40,58,55][i]
	p.mood={}
	for e in EMOTIONS: p.mood[e]=0.0
	p.mood.hope=55
	p.mood.confidence=p.traits.assertiveness
	p.beliefs={}
	p.plan=[]
	p.scores={}
	p.why="Settling in"
	p.commit_until=0.0
	p.decided=-1
	p.interruptions=0

static func remember(p,time,kind,subject,detail):
	var confidence=0.45 if kind=="rumor" else 1.0
	var entry={"time":time,"kind":kind,"subject":subject,"detail":detail,"confidence":confidence}
	p.observations.append(entry)
	p.beliefs[kind+"|"+subject]=entry.duplicate()
	if p.observations.size()>200: p.observations.pop_front()
	if kind=="rumor": p.mood.paranoia+=p.traits.suspicion*0.15
	if kind=="sound": p.mood.fear+=20
	if kind=="sight": p.mood.grief+=p.traits.empathy*0.6
	if kind=="gathering": react(p,"peace")

static func react(p,event):
	var m=p.mood
	if event=="dispute":
		m.anger+=16+p.traits.impulsivity*0.15
		m.fear+=p.traits.neuroticism*0.2
		m.hope-=9
		m.confidence-=4
	if event=="peace":
		m.anger*=0.4
		m.hope+=15
		m.fear*=0.6
		m.confidence+=6
	for k in m: m[k]=clampf(m[k],0,100)

static func update(p,time):
	var m=p.mood
	m.loneliness=p.social
	m.boredom+=0.3 if p.route.is_empty() else -0.15
	m.exhaustion+=0.32 if not p.route.is_empty() else -0.18
	m.desperation=0.6*p.stress+0.4*(100-m.hope)
	m.fear+=0.004*m.paranoia-0.15
	m.anger-=p.traits.adaptability*0.005
	m.paranoia*=0.99
	m.guilt+=p.traits.morality*0.01 if p.target>=0 else -0.2
	for k in m: m[k]=clampf(m[k],0,100)
	for k in p.beliefs.keys():
		var b=p.beliefs[k]
		b.confidence*=0.995
		if time-b.time>120: p.beliefs.erase(k)
	for j in p.last.keys():
		if time-p.last[j].time>35: p.last.erase(j)
