extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	var g=preload("res://core/Simulation.gd").new()
	g.save_path="user://test-nightwatch.save"
	g.start_case(800)
	assert(not g.Actions.allowed(g,0,"take",-1))
	assert(not g.Actions.allowed(g,1,"confront",0))
	g.doors[0]=false
	assert(not g._audible(Vector2(200,285),Vector2(200,345)))
	g.doors[0]=true
	assert(g._audible(Vector2(200,285),Vector2(200,345)))
	for t in range(100): g.advance(0.1)
	var baseline=var_to_bytes([g.people,g.journal])
	g.start_case(800)
	for t in range(600): g.advance(1.0/60)
	assert(baseline==var_to_bytes([g.people,g.journal]))
	g.start_case(42)
	g.toggle(2)
	g.gather()
	g.advance(5)
	var replay_log=g.journal.duplicate(true)
	g.replay(42,replay_log,100)
	assert(g.journal==replay_log)
	assert(g.doors[2]==false)
	assert(g.people[0].traits.size()==12 and g.people[0].mood.size()==11)
	preload("res://social/check_society.gd").run(g)
	preload("res://social/check_society.gd").endurance(g)
	var cases=0
	var totals={}
	for n in range(101):
		g.start_case(n)
		if n==100: g.rescue()
		if n%10==0:
			for t in range(200): g.advance(0.05)
			g._save()
			for t in range(100): g.advance(0.05)
			var snapshot=var_to_bytes([g.people,g.history,g.rng.state])
			g._load()
			for t in range(100): g.advance(0.05)
			assert(snapshot==var_to_bytes([g.people,g.history,g.rng.state]))
		for t in range(3800):
			g.advance(0.05)
			if g.phase!="Watch": break
		for p in g.people:
			assert(g._walkable(p.pos))
			assert(p.observations.size()<=200)
			if p.tool>=0: assert(g.owners[p.tool]==g.people.find(p))
		for e in g.history: totals[e[1]]=totals.get(e[1],0)+1
		print(n," ",g.phase," ",g.clock," ",g.culprit," ",g.victim)
		if g.phase=="Aftermath":
			assert(g.culprit==-1 and g.clock>=180)
			continue
		assert(n!=100)
		cases+=1
		var killer=g.people[g.culprit]
		assert(killer.losses>=2)
		assert(killer.target==g.victim and killer.tool>=0 and g.owners[killer.tool]==g.culprit)
		assert(killer.started<killer.taken and killer.taken<g.incident)
		assert(killer.grudge[g.victim]>0 and killer.pos.distance_to(g.people[g.victim].pos)<=65)
		if g.phase!="Search":
			for actor in g.people: print(actor.pos)
			quit(1)
			return
		var v=g.people[g.victim].pos
		g.advance(0.05)
		assert(g.people[g.victim].pos==v)
		for r in range(4): g.inspect_room(r)
		g._save()
		g.change("Title")
		g._load()
		assert(g.phase=="Search" and g.found.size()==4)
		g.change("Trial")
		var answer=[]
		for i in range(6):
			if i==g.victim: continue
			g.choice=i
			var parts=g.badge(i).split(" / ")
			if parts[0] in g.notes[(g.meeting+1)%4] and parts[1] in g.notes[(g.meeting+2)%4]: answer.append(i)
		assert(answer==[g.culprit])
		g.verdict(answer[0])
		assert(g.result_text.begins_with("Correct"))
		await process_frame
	assert(cases>0 and cases<100)
	print(totals)
	print("NIGHTWATCH PASS ",cases)
	quit()
