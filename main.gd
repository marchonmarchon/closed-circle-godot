extends Node2D

const ROOMS = [Rect2(30,70,340,240),Rect2(390,70,340,240),Rect2(30,390,340,240),Rect2(390,390,340,240)]
const NAMES = ["Lounge","Library","Dining room","Infirmary"]
const DOORS = [Vector2(200,310),Vector2(560,310),Vector2(200,390),Vector2(560,390)]
const COLORS = [Color.CORAL,Color.SKY_BLUE,Color.PALE_GREEN,Color.KHAKI]
var people: Array = []
var events: Array[String] = []
var doors = [true,true,true,true]
var furniture = [Rect2(65,110,85,45),Rect2(440,110,85,45),Rect2(65,530,85,45),Rect2(440,530,85,45)]
var clock = 0.0
var paused = false
var speed = 1.0
var selected = 0
var rng = RandomNumberGenerator.new()
var log_label: RichTextLabel
var info: Label
var drag = -1
var save_path = "user://nightwatch-v1.save"
const TRAITS = ["outgoing organizer","reserved reader","practical caretaker","curious observer","night porter","radio technician"]
var social_tick = 0.0
var cooldowns = {}
var requests = {}
var generation = 0
var api_key = OS.get_environment("DEEPSEEK_API_KEY")
var api_model = OS.get_environment("DEEPSEEK_MODEL")

func _pause():
	paused = not paused
func _speed():
	speed = 1.0 if speed >= 4.0 else speed * 2.0
func _record(s: String):
	events.append("%05.1f  %s" % [clock,s])
	if events.size() > 150: events.pop_front()
	if is_instance_valid(log_label): log_label.text = "\n".join(events)

func _walkable(v: Vector2) -> bool:
	if not Rect2(43,83,674,534).has_point(v): return false
	var inside = Rect2(43,310,674,80).has_point(v)
	for r in ROOMS:
		if r.grow(-13).has_point(v): inside = true
	for i in range(4):
		if doors[i] and Rect2(DOORS[i]-Vector2(15,20),Vector2(30,40)).has_point(v): inside = true
	if not inside: return false
	for r in furniture:
		if r.grow(13).has_point(v): return false
	return true

func _plan(p: Dictionary, goal: int):
	p.goal = goal
	var grid = AStarGrid2D.new()
	grid.region = Rect2i(0,0,74,64)
	grid.cell_size = Vector2(10,10)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	var start = Vector2i((p.pos/10.0).round())
	var finish = Vector2i((ROOMS[goal].get_center()/10.0).round())
	var destination: Vector2 = ROOMS[goal].get_center() + Vector2((people.find(p)%3-1)*56, -30 if people.find(p)<3 else 30)
	var best = INF
	for y in range(64):
		for x in range(74):
			var cell = Vector2i(x,y)
			var ok = _walkable(Vector2(cell)*10)
			if ok and clock>28 and cell!=start:
				for other in people:
					if other.name!=p.name and other.pos.distance_to(Vector2(cell)*10)<27:
						ok=false
						break
			grid.set_point_solid(cell,not ok)
			if ok and ROOMS[goal].has_point(Vector2(cell)*10):
				var d = Vector2(cell).distance_squared_to(destination/10)
				if d < best:
					best = d
					finish = cell
	p.route = []
	if grid.is_in_boundsv(start) and not grid.is_point_solid(start) and not grid.is_point_solid(finish):
		for point in grid.get_point_path(start,finish): p.route.append(point)
	if p.route.is_empty(): p.wait = 2.0

func _visible(a: Vector2,b: Vector2) -> bool:
	if a.distance_to(b)>160: return false
	var steps = maxi(1,ceili(a.distance_to(b)/5))
	for i in range(steps+1):
		var v = a.lerp(b,float(i)/steps)
		var clear = Rect2(30,310,700,80).has_point(v)
		for r in ROOMS:
			if r.grow(-2).has_point(v): clear = true
		for j in range(4):
			if doors[j] and Rect2(DOORS[j]-Vector2(22,5),Vector2(44,10)).has_point(v): clear = true
		for r in furniture:
			if r.has_point(v): clear = false
		if not clear: return false
	return true

func _replan_all():
	for p in people:
		if not p.route.is_empty(): _plan(p,p.goal)

func _process(delta):
	if phase!="Watch": return
	if phase == "Watch" and not paused:
		if culprit >= 0:
			clock += minf(delta,0.05)*speed
			_case_tick()
			queue_redraw()
			return
		var dt = minf(delta,0.05)*speed
		clock += dt
		_case_tick()
		if phase != "Watch" or culprit >= 0: return
		for i in range(people.size()):
			var p: Dictionary = people[i]
			p.need = minf(100,p.need+dt*0.8)
			if p.route.is_empty():
				p.wait -= dt
				if p.wait <= 0:
					var g = _choose_goal(i)
					_plan(p,g)
			else:
				var target: Vector2 = p.route[0]
				var door = DOORS.find(target)
				if door >= 0 and not doors[door]: continue
				var next: Vector2 = p.pos.move_toward(target,70*dt)
				if not _walkable(next):
					_plan(p,p.goal)
					continue
				var blocked = false
				for j in range(people.size()):
					if j != i and next.distance_to(people[j].pos)<26 and next.distance_to(people[j].pos)<p.pos.distance_to(people[j].pos): blocked = true
				if blocked:
					p.wait += dt
					if p.wait > 1.5:
						p.route = []
						p.wait = 1.0
					continue
				p.pos = next
				if p.pos.distance_to(target)<0.5:
					p.route.pop_front()
					if p.route.is_empty():
						p.room = p.goal
						p.wait = rng.randf_range(3,8)
						if p.room == 2: p.need = 0
						if p.room == 3: p.social = maxf(0,p.social-8)
						if p.room == 1: _observe(i,"read","Logbook","The relief ship is late.")
						_record(p.name+" entered "+NAMES[p.room])
		social_tick += dt
		if social_tick >= 1.0:
			social_tick -= 1.0
			_social_step()

	var p: Dictionary = people[selected]
	info.text = "%s   /   %s\n%s  ·  %s\nHunger %d    Company %d\n%s" % [p.name, TRAITS[selected],p.objective,NAMES[p.goal],p.need,p.social,"No conversations yet" if p.mem.is_empty() else str(p.mem.back()).left(33)]
	queue_redraw()

func _unhandled_input(event):
	if phase == "Search" and event is InputEventMouseButton and event.pressed:
		for r in range(4):
			if ROOMS[r].has_point(event.position): inspect_room(r)
	if phase != "Watch" or culprit >= 0: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE: _pause()

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			drag = -1
			_replan_all()
			return
		for i in range(4):
			if event.position.distance_to(DOORS[i])<25:
				var occupied = false
				for p in people:
					if p.pos.distance_to(DOORS[i])<30: occupied = true
				if occupied and doors[i]: return
				doors[i] = not doors[i]
				_replan_all()
				_record(NAMES[i]+" door toggled")
				return
			if event.position.distance_to(people[i].pos)<20:
				selected = i
				return
			if furniture[i].has_point(event.position):
				drag = i
				return
		for i in range(4,people.size()):
			if event.position.distance_to(people[i].pos)<20: selected = i
	if event is InputEventMouseMotion and drag >= 0:
		var r: Rect2 = furniture[drag]
		r.position += event.relative
		if r.grow(24).has_point(DOORS[drag]): return
		if not ROOMS[drag].grow(-15).encloses(r): return
		for p in people:
			if r.grow(15).has_point(p.pos): return
		furniture[drag] = r

func _choose_goal(i: int) -> int:
	var p: Dictionary = people[i]
	if clock > 19 and fmod(clock-19,22)<12 and culprit < 0 and doors[meeting]:
		p.objective = "Attend briefing"
		return meeting
	if p.need > 35:
		p.objective = "Find food"
		return 2
	if p.social > 35:
		var best = -INF
		var goal: int = p.room
		for j in range(people.size()):
			if j == i: continue
			var q: Dictionary = people[j]
			var score = float(p.relationships[j])*2.0-p.pos.distance_to(q.pos)/100.0
			if score > best:
				best = score
				goal = q.room
		p.objective = "Seek company"
		return goal
	p.objective = "Personal routine"
	var preferred = [0,1,3,0,2,1][i]
	return preferred if p.room != preferred else (p.room+rng.randi_range(1,3))%4

func _audible(a: Vector2,b: Vector2) -> bool:
	if a.distance_to(b)>220: return false
	var steps = maxi(1,ceili(a.distance_to(b)/4))
	for i in range(steps+1):
		var v = a.lerp(b,float(i)/steps)
		var clear = Rect2(30,310,700,80).has_point(v)
		for r in ROOMS:
			if r.grow(-2).has_point(v): clear = true
		for j in range(4):
			if doors[j] and Rect2(DOORS[j]-Vector2(22,5),Vector2(44,10)).has_point(v): clear = true
		if not clear: return false
	return true

func _observe(i: int,kind: String,subject: String,detail: String):
	var p: Dictionary = people[i]
	p.observations.append({"time":clock,"kind":kind,"subject":subject,"detail":detail})
	if p.observations.size()>200: p.observations.pop_front()

func _social_step():
	for i in range(people.size()):
		var p: Dictionary = people[i]
		p.social = minf(100,p.social+float([1.4,0.5,0.9,1.1,0.7,1.2][i]))
		for j in range(i+1,people.size()):
			var q: Dictionary = people[j]
			var key = "%d:%d" % [i,j]
			if not _visible(p.pos,q.pos) or p.pos.distance_to(q.pos)>100: continue
			if clock-float(cooldowns.get(key,-30.0))<20.0: continue
			cooldowns[key] = clock
			p.social = maxf(0,p.social-25)
			q.social = maxf(0,q.social-25)
			p.relationships[j] = mini(100,p.relationships[j]+1)
			q.relationships[i] = mini(100,q.relationships[i]+1)
			var a = i if rng.randf()<0.5 else j
			var b = j if a == i else i
			var topic = rng.randi_range(0,1)
			_say(a,b,OPENERS[a][topic])
			_say(b,a,REPLIES[b][topic])
			_request_dialogue(a,b)
			break

func _say(i: int,j: int,line: String):
	var p: Dictionary = people[i]
	var q: Dictionary = people[j]
	var msg: String = p.name+" to "+q.name+": "+line
	_record(msg)
	for k in range(people.size()):
		if k == i or _audible(p.pos,people[k].pos):
			people[k].mem.append(msg)
			if people[k].mem.size()>200: people[k].mem.pop_front()
			_observe(k,"speech",p.name,line)

func _request_dialogue(i: int,j: int):
	if not online or phase != "Watch" or api_key.is_empty() or api_model.is_empty() or requests.size()>=1: return
	var req = HTTPRequest.new()
	add_child(req)
	req.timeout = 20
	req.max_redirects = 0
	requests[req] = true
	req.request_completed.connect(_dialogue_result.bind(req,i,j,generation))
	var prompt = "Write one short in-character conversational sentence. No actions or narration. Personality: "+TRAITS[i]+". You are speaking to "+people[j].name+". Recent personal memories: "+str(people[i].mem.slice(-5))
	var body = JSON.stringify({"model":api_model,"messages":[{"role":"user","content":prompt}],"max_tokens":80,"stream":false})
	var err = req.request("https://api.deepseek.com/chat/completions",["Content-Type: application/json","Authorization: Bearer "+api_key],HTTPClient.METHOD_POST,body)
	if err != OK:
		requests.erase(req)
		req.queue_free()

func _dialogue_result(result: int,code: int,_headers: PackedStringArray,body: PackedByteArray,req: HTTPRequest,i: int,j: int,epoch: int):
	requests.erase(req)
	req.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or epoch != generation or paused or phase != "Watch" or not online: return
	if not _visible(people[i].pos,people[j].pos): return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary: return
	var choices = data.get("choices",[])
	if not choices is Array or choices.is_empty(): return
	if not choices[0] is Dictionary or not choices[0].get("message") is Dictionary: return
	var line = str(choices[0].get("message",{}).get("content","")).strip_edges().left(240)
	if not line.is_empty(): _say(i,j,line)

const OPENERS = [
	["Who else signed the evacuation list?","Can we keep the crew together?"],
	["A page is missing from the log.","I can hear the generator from my bunk."],
	["The launch only seats five.","Has anyone checked on the night shift?"],
	["Did you see the captain's stamp?","Why did the foghorn stop?"],
	["Someone moved my bags to the dock.","I left the spare lantern here."],
	["The mainland wants a head count.","I can't raise the lighthouse."]]
const REPLIES = [
	["We'll count again before boarding.","Stay close. I'll take the first watch."],
	["I want to read the original orders.","I'd like ten minutes of silence."],
	["Nobody gets left on the island.","I'll bring a blanket and a lamp."],
	["The handwriting changes halfway down.","Listen. There's a click before it cuts out."],
	["I packed six cases myself.","I can check the hall."],
	["I'll send the list again.","Give me a minute at the switchboard."]]
const TOOLS = ["brass clock","marble bookend","iron serving tray","steel case"]
const INK = Color("ecede2")
const GOLD = Color("f8bd79")
const TEAL = Color("88dccc")
var phase = "Title"
var meeting = 0
var culprit = -1
var victim = -1
var incident = 0.0
var found = []
var tags = []
var notes = {}
var online = false
var panel: VBoxContainer
var story: Label
var choice = -1
var result_text = ""
var cast = ["Avery","Morgan","Riley","Quinn","Ellis","June"]
var palette = COLORS + [Color("dcaaff"),Color("f791b2")]

func _ready():
	panel = VBoxContainer.new()
	panel.position = Vector2(755,43)
	panel.size = Vector2(399,675)
	panel.add_theme_constant_override("separation",9)
	add_child(panel)
	page()

func start_case(seed_value):
	rng.seed = seed_value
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
	meeting = rng.randi_range(0,3)
	tags = [0,1,2,3,4,5]
	for i in range(6):
		var j = rng.randi_range(i,5)
		var tmp = tags[i]
		tags[i] = tags[j]
		tags[j] = tmp
		var room = i%4
		people.append({"name":cast[i],"pos":ROOMS[room].get_center()+Vector2(60 if i>=4 else 0,0),"room":room,"goal":room,"route":[],"wait":float(i)+2,"need":0.0,"mem":[],"relationships":[0,0,0,0,0,0],"social":20.0,"observations":[],"objective":"On watch"})
	page()
	_record("The relief launch has five seats. Six of us are stranded.")
	_record("Crew briefing in the "+scene_name()+" at 00:20.")

func zone(v):
	for r in range(4):
		if ROOMS[r].grow(-10).has_point(v): return r
	return -1

func badge(i):
	return ["Amber","Indigo","Jade"][int(tags[i])%3]+" / "+["wave","star"][int(tags[i]) / 3]

func _case_tick():
	if culprit >= 0:
		if clock-incident >= 3:
			phase = "Search"
			drag = -1
			page()
		return
	if clock < 24: return
	var pairs = []
	for i in range(6):
		var r = zone(people[i].pos)
		if r < 0 and (clock < 36 or people[i].pos.y<310 or people[i].pos.y>390): continue
		for j in range(6):
			if j == i or zone(people[j].pos)!=r: continue
			if r<0 and (people[j].pos.y<310 or people[j].pos.y>390): continue
			if not _visible(people[i].pos,people[j].pos): continue
			if people[i].pos.distance_to(people[j].pos)>150: continue
			pairs.append([i,j,r])
	if pairs.is_empty():
		if int(clock)%10==0 and int(clock*10)%100==0 and not events.back().contains("briefing delayed"):
			_record("Crew briefing delayed. Open doors to let people meet.")
		return
	var pair = pairs[rng.randi_range(0,pairs.size()-1)]
	culprit = pair[0]
	victim = pair[1]
	meeting = pair[2] if pair[2]>=0 else (0 if people[victim].pos.x<380 else 1)
	incident = clock
	for p in people: p.route.clear()
	_record("Power lost. A crash cuts through the dark.")
	var mark = badge(culprit).split(" / ")
	notes[meeting] = "Scene • "+cast[victim]+" lies beside the "+weapon_name()+". A broken clasp from the assailant's badge is caught in their hand."
	notes[(meeting+1)%4] = "Lab report • Pigment on the broken clasp matches the "+mark[0]+" enamel batch. Several crew members wear it."
	notes[(meeting+2)%4] = "Recovered scan • At the instant of the crash a second badge was pressed against "+cast[victim]+"'s distress sensor. Its stamp was a "+mark[1]+"."
	notes[(meeting+3)%4] = "Manifest • Each crew member was issued a unique enamel and stamp combination. The original evacuation order says five seats."
	for i in range(6):
		if i==victim or i==culprit: continue
		if _audible(people[i].pos,people[victim].pos):
			_observe(i,"sound","Crash","I heard a crash as the lights failed.")

func inspect_room(r):
	if phase!="Search": return
	if r not in found: found.append(r)
	page()
	story.text = notes[r]

func testimony(i):
	if i==culprit: return "I was nowhere near the scene. My badge never left my coat."
	for ob in people[i].observations:
		if ob.kind=="sound": return ob.detail
	return "I heard no crash. The lights went out before I could see anything."

func verdict(i):
	if phase!="Trial" or i==victim or i<0 or i>=6: return
	phase = "Aftermath"
	result_text = ("Correct verdict" if i==culprit else "Wrong verdict")+"\n\nYou accused "+cast[i]+". "+cast[culprit]+" killed "+cast[victim]+" in the "+scene_name()+" with the "+weapon_name()+".\n\nOnly "+cast[culprit]+" wore "+badge(culprit)+". The clasp and distress scan identify the same badge. The killer wanted a guaranteed seat on the launch."
	page()

func _save():
	var f = FileAccess.open(save_path,FileAccess.WRITE)
	if not f:
		story.text = "Cannot write checkpoint."
		return
	f.store_var([1,phase,people,clock,doors,furniture,events,social_tick,cooldowns,meeting,culprit,victim,incident,found,tags,notes,choice,result_text,selected,speed,paused,rng.state])
	f.close()
	page()
	story.text = "Checkpoint saved on this device."

func _load():
	var f = FileAccess.open(save_path,FileAccess.READ)
	if not f: return
	var d = f.get_var(false)
	if not d is Array or d.size()!=22 or d[0]!=1:
		story.text="Unreadable checkpoint."
		return
	generation+=1
	online=false
	drag=-1
	for k in ["phase","people","clock","doors","furniture","events","social_tick","cooldowns","meeting","culprit","victim","incident","found","tags","notes","choice","result_text","selected","speed","paused"]:
		set(k,d.pop_at(1))
	rng.state=d.back()
	page()

func copy_line(t,size=17,color=INK):
	var l=Label.new()
	l.text=t
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size",size)
	l.modulate=color
	panel.add_child(l)
	return l

func action(t,fn,parent=panel):
	var b=Button.new()
	b.text=t
	b.custom_minimum_size.y=37
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func row():
	var h=HBoxContainer.new()
	panel.add_child(h)
	return h

func change(next_phase):
	phase=next_phase
	page()

func page():
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	log_label=null
	panel.size=Vector2(399,675)
	copy_line({"Title":"NIGHT WATCH","Watch":"Station log","Search":"Investigate","Trial":"Crew tribunal","Aftermath":"Case closed"}[phase],29,GOLD)
	story=copy_line("")
	if phase=="Title":
		story.text="The last boat leaves at dawn. Six people wait at the weather station. Only five can board.\n\nObserve the crew, search the station after the blackout and question the survivors. You have one vote.\n"
		action("Begin new watch",func(): start_case(Time.get_ticks_usec()))
	elif phase=="Watch":
		story.text="Click crew to inspect. Toggle doors or drag furniture. Space pauses the watch."
		info=copy_line("",16,TEAL)
		var h=row()
		action("Pause / play",_pause,h)
		action("Speed ×1–4",_speed,h)
		if not api_key.is_empty() and not api_model.is_empty():
			action("DeepSeek • "+("on" if online else "off"),func(): online=not online; page())
		log_label=RichTextLabel.new()
		log_label.custom_minimum_size=Vector2(390,248)
		log_label.scroll_following=true
		log_label.text="\n".join(events)
		panel.add_child(log_label)
	elif phase=="Search":
		story.text="The lights return. "+cast[victim]+" is dead in the "+scene_name()+". Select each room to collect and review evidence."
		copy_line("Evidence   %d / 4"%found.size(),18,TEAL)
		for r in range(4): action(("Review   " if r in found else "Search   ")+NAMES[r],inspect_room.bind(r))
		action("Convene tribunal",change.bind("Trial")).disabled=found.size()!=4
	elif phase=="Trial":
		story.text="Select a survivor to hear testimony. Compare the enamel and stamp before voting."
		for i in range(6):
			if i==victim: continue
			action(cast[i]+"    ·    "+badge(i),hear.bind(i))
		if choice>=0:
			story.text=cast[choice]+"   /   "+testimony(choice)
			action("Accuse "+cast[choice],verdict.bind(choice))
		action("Review evidence",change.bind("Search"))
	else:
		story.text=result_text
		action("Play another case",func(): start_case(Time.get_ticks_usec()))
	var buttons=row()
	if phase in ["Watch","Search","Trial"]: action("Save",_save,buttons)
	action("Load",_load,buttons).disabled=not FileAccess.file_exists(save_path)
	if phase!="Title": action("Title",change.bind("Title"),buttons)
	queue_redraw()

func hear(i):
	choice=i
	page()

func lettering(x,y,t,size=17,color=INK):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),t,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _draw():
	draw_rect(Rect2(0,0,1180,760),Color("101c25"))
	draw_rect(Rect2(732,0,448,760),Color("182934"))
	if phase=="Title":
		draw_circle(Vector2(480,250),112,GOLD)
		for i in range(15):
			draw_line(Vector2(0,370+i*22),Vector2(724,370+i*22),Color("254351"),12)
			draw_line(Vector2(440-i*4+sin(i)*28,370+i*22),Vector2(520+i*4+sin(i)*28,370+i*22),Color("936e53"),3)
		draw_colored_polygon(PackedVector2Array([Vector2(0,420),Vector2(211,335),Vector2(337,371),Vector2(425,425),Vector2(0,490)]),Color("101c25"))
		draw_rect(Rect2(175,210,43,150),Color("38505b"))
		draw_rect(Rect2(166,190,61,26),TEAL)
		draw_colored_polygon(PackedVector2Array([Vector2(155,190),Vector2(196,158),Vector2(237,190)]),INK)
		for i in range(3): draw_rect(Rect2(192,232+37*i,9,15),GOLD)
		lettering(38,92,"CLOSED CIRCLE",58)
		lettering(42,134,"S T A T I O N    0 6     /     N O R T H   A T L A N T I C",15,TEAL)
		return
	lettering(30,45,"CLOSED CIRCLE    /    NIGHT WATCH",21)
	lettering(550,45,"%02d:%02d   ×%d %s"%[int(clock)/60,int(clock)%60,speed,"Ⅱ" if paused else ""],18,GOLD)
	draw_rect(Rect2(30,310,700,80),Color("354853"))
	for i in range(4):
		var r=ROOMS[i]
		draw_rect(r,Color("203541"))
		for j in range(1,17):
			draw_line(r.position+Vector2(j*20,0),r.position+Vector2(j*20,240),Color("263d49"))
		draw_rect(r,TEAL if i in found else Color("63818a"),false,3)
		lettering(r.position.x+13,r.position.y+26,NAMES[i].to_upper()+("   ✓" if i in found else ""),16,TEAL)
		draw_rect(Rect2(DOORS[i]-Vector2(22,5),Vector2(44,10)),TEAL if doors[i] else Color.CORAL)
		draw_rect(furniture[i],Color("87654c"))
		draw_rect(furniture[i].grow(-4),GOLD,false,1)
		lettering(furniture[i].position.x+7,furniture[i].position.y+27,["CLOCK","BOOKS","TRAY","CASE"][i],13)
	for i in range(6):
		var v=people[i].pos
		if i==victim:
			draw_arc(v,21,0,TAU,32,Color.CORAL,3)
			lettering(v.x-10,v.y+8,"×",26,Color.CORAL)
		else:
			draw_circle(v,13,palette[i])
			draw_circle(v+Vector2(-4,-2),2,Color.BLACK)
			draw_circle(v+Vector2(4,-2),2,Color.BLACK)
			if i==selected: draw_arc(v,17,0,TAU,32,INK,2)
		lettering(v.x-20,v.y-21,cast[i],14)
	lettering(30,675,"BRIEFING   /   "+NAMES[meeting].to_upper() if phase=="Watch" else "SCENE SEALED    /    "+scene_name().to_upper(),17,GOLD)
	lettering(30,710,"Six crew   ·   Five seats   ·   One crossing",16,TEAL)
	if culprit>=0 and phase=="Watch":
		draw_rect(Rect2(0,0,732,760),Color("080e14"))
		lettering(240,378,"SIGNAL LOST",33,GOLD)

func scene_name():
	return "central corridor" if victim>=0 and zone(people[victim].pos)<0 else NAMES[meeting]

func weapon_name():
	return "emergency torch" if scene_name()=="central corridor" else TOOLS[meeting]
