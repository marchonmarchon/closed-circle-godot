extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	var g=load("res://Main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.save_path="user://test-nightwatch.save"
	var cases=0
	var totals={}
	for n in range(33):
		g.start_case(n)
		if n==32: g.rescue()
		if n==0:
			for t in range(200): g._process(0.05)
			g._save()
			for t in range(100): g._process(0.05)
			var snapshot=var_to_bytes([g.people,g.history,g.rng.state])
			g._load()
			for t in range(100): g._process(0.05)
			assert(snapshot==var_to_bytes([g.people,g.history,g.rng.state]))
		for t in range(3800):
			g._process(0.05)
			if g.phase!="Watch": break
		for e in g.history: totals[e[1]]=totals.get(e[1],0)+1
		print(n," ",g.phase," ",g.clock," ",g.culprit," ",g.victim)
		if g.phase=="Aftermath":
			assert(g.culprit==-1 and g.clock>=180)
			continue
		assert(n!=32)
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
		g._process(0.05)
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
			g.hear(i)
			var parts=g.badge(i).split(" / ")
			if parts[0] in g.notes[(g.meeting+1)%4] and parts[1] in g.notes[(g.meeting+2)%4]: answer.append(i)
		assert(answer==[g.culprit])
		g.verdict(answer[0])
		assert(g.result_text.begins_with("Correct"))
		await process_frame
	assert(cases>0 and cases<32)
	print(totals)
	print("NIGHTWATCH PASS ",cases)
	quit()
