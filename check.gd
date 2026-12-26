extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	var g=load("res://Main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.save_path="user://test-nightwatch.save"
	for n in range(32):
		g.start_case(n)
		for t in range(1800):
			g._process(0.05)
			if g.phase=="Search": break
		print(n," ",g.phase," ",g.clock," ",g.culprit," ",g.victim)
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
	print("NIGHTWATCH PASS")
	quit()
