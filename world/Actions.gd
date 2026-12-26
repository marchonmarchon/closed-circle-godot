extends RefCounted

static func allowed(s,i,verb,arg):
	if s.phase!="Watch" or s.culprit>=0 or i<0 or i>=s.people.size(): return false
	var p=s.people[i]
	match verb:
		"take": return arg>=0 and arg<s.owners.size() and s.owners[arg]==-1 and p.tool<0 and p.pos.distance_to(s.equipment[arg].pos)<=72 and ((s.equipment[arg].docked and s.zone(p.pos)==arg) or (not s.equipment[arg].docked and s._visible(p.pos,s.equipment[arg].pos)))
		"confront": return not s.rescued and arg>=0 and arg<s.people.size() and i!=arg and arg==p.target and p.tool>=0 and s.owners[p.tool]==i and s._visible(p.pos,s.people[arg].pos) and p.pos.distance_to(s.people[arg].pos)<=65
		"rest": return s.zone(p.pos) in [3,6]
		"eat","read": return s.zone(p.pos)=={"eat":2,"read":1,"rest":3}[verb]
	return false

static func arrive(s,i):
	var p=s.people[i]
	var verb=["meet","read","eat","rest","meet","meet","rest","meet"][p.room]
	if not allowed(s,i,verb,p.room): return
	p.task={"verb":verb,"end":s.frame+40,"room":p.room}
	p.wait=maxf(2.1,p.wait)
	s.emit_event("begin",i,[verb])

static func progress(s,i):
	var p=s.people[i]
	if not p.has("task"): return
	var v=p.task.verb
	if not p.route.is_empty() or not allowed(s,i,v,p.room):
		p.erase("task")
		p.interruptions+=1
		s.emit_event("interrupt",i,[v])
		return
	if s.frame<p.task.end: return
	match v:
		"eat": p.need=0
		"rest": p.mood.exhaustion=0
		"read":
			p.mood.boredom=0
			s._observe(i,"read","Logbook","The relief ship is late.")
	p.erase("task")
	s.emit_event("complete",i,[v])
