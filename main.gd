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
var save_path = "user://nightwatch-v2.save"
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
	var start = Vector2i((p.pos/10.0).round())
	var destination: Vector2 = ROOMS[goal].get_center() + Vector2((people.find(p)%3-1)*56, -30 if people.find(p)<3 else 30)
	if p.target>=0 and p.tool<0 and p.supply>=0 and goal==p.supply:
		destination=furniture[goal].get_center()
	elif p.target>=0 and p.tool>=0 and p.last.has(p.target):
		destination=p.last[p.target].pos
	var key=[doors.duplicate(),furniture.duplicate()]
	if key!=layout_key:
		layout_key=key
		grid.region=Rect2i(0,0,74,64)
		grid.cell_size=Vector2(10,10)
		grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER
		grid.update()
		for y in range(64):
			for x in range(74):
				grid.set_point_solid(Vector2i(x,y),not _walkable(Vector2(x,y)*10))
	var occupied=[]
	for other in people:
		if other.name==p.name: continue
		var cell=Vector2i((other.pos/10.0).round())
		for y in range(-3,4):
			for x in range(-3,4):
				var v=cell+Vector2i(x,y)
				if v!=start and grid.is_in_boundsv(v) and not grid.is_point_solid(v) and other.pos.distance_to(Vector2(v)*10)<27:
					grid.set_point_solid(v,true)
					occupied.append(v)
	var best=INF
	var finish=start
	var origin=Vector2i(ROOMS[goal].position/10)
	for y in range(1,24):
		for x in range(1,34):
			var v=origin+Vector2i(x,y)
			if grid.is_point_solid(v): continue
			var d=destination.distance_squared_to(Vector2(v)*10)
			if d<best:
				best=d
				finish=v
	p.route=[]
	if best<INF and not grid.is_point_solid(start):
		for point in grid.get_point_path(start,finish): p.route.append(point)
	for v in occupied: grid.set_point_solid(v,false)
	if p.route.is_empty(): p.wait=1.5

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
			think()
			if phase!="Watch": return

	var p: Dictionary = people[selected]
	info.text = "%s   /   %s\n%s  ·  %s\nHunger %d   Social %d   Stress %d\n%s" % [p.name, TRAITS[selected],p.objective,NAMES[p.goal],p.need,p.social,p.stress,"No conversations yet" if p.mem.is_empty() else str(p.mem.back()).left(33)]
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
	if p.target>=0:
		if p.tool<0:
			p.supply=-1
			var cost=INF
			for r in range(4):
				if owners[r]!=-1 or (not doors[r] and zone(p.pos)!=r): continue
				var distance=p.pos.distance_to(furniture[r].get_center())
				if distance<cost:
					cost=distance
					p.supply=r
			if p.supply>=0:
				p.objective="Check supplies"
				return p.supply
		elif p.last.has(p.target) and clock-p.last[p.target].time<25:
			p.objective="Look for "+cast[p.target]
			return p.last[p.target].room
	if p.invite>=0 and clock<p.until_time and doors[p.invite]:
		p.objective="Join crew meeting"
		return p.invite
	if p.need > 35:
		p.objective = "Find food"
		return 2
	if p.social > 35:
		var best = -INF
		var goal = rng.randi_range(0,3)
		for j in p.last:
			var memory=p.last[j]
			if clock-memory.time>30 or not doors[memory.room]: continue
			var score = float(p.relationships[j])*2.0-float(clock-memory.time)/10
			if score > best:
				best = score
				goal = memory.room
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
			if dark_at(p) or dark_at(q) or not _visible(p.pos,q.pos) or p.pos.distance_to(q.pos)>100: continue
			if clock-float(cooldowns.get(key,-30.0))<20.0: continue
			cooldowns[key] = clock
			p.social = maxf(0,p.social-25)
			q.social = maxf(0,q.social-25)
			var a = i if rng.randf()<0.5 else j
			var b = j if a == i else i
			encounter(a,b)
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
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or epoch != generation or paused or phase != "Watch" or culprit>=0 or not online: return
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
var grid=AStarGrid2D.new()
var layout_key=[]
var owners=[]
var history=[]
var rescued=false
var blackout=false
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
	page()
	_record("The relief launch has five seats. Six of us are stranded.")
	_record("Radio deadline 03:00. Try to keep everyone alive or investigate a death.")

func zone(v):
	for r in range(4):
		if ROOMS[r].grow(-10).has_point(v): return r
	return -1

func badge(i):
	return ["Amber","Indigo","Jade"][int(tags[i])%3]+" / "+["wave","star"][int(tags[i]) / 3]

func inspect_room(r):
	if phase!="Search": return
	if r not in found: found.append(r)
	page()
	story.text = notes[r]

func verdict(i):
	if phase!="Trial" or i==victim or i<0 or i>=6: return
	phase = "Aftermath"
	result_text = ("Correct verdict" if i==culprit else "Wrong verdict")+"\n\nYou accused "+cast[i]+". "+cast[culprit]+" killed "+cast[victim]+" in the "+scene_name()+" with the "+weapon_name()+".\n\nOnly "+cast[culprit]+" wore "+badge(culprit)+". The equipment trace and distress scan identify the same badge. " +people[culprit].reason+""
	result_text+="\n\n%ds   Decision   ·   %ds   Item taken   ·   %ds   Attack"%[people[culprit].started,people[culprit].taken,incident]
	page()

func _save():
	var f = FileAccess.open(save_path,FileAccess.WRITE)
	if not f:
		story.text = "Cannot write checkpoint."
		return
	f.store_var([2,phase,people,clock,doors,furniture,events,social_tick,cooldowns,meeting,culprit,victim,incident,found,tags,notes,choice,result_text,selected,speed,paused,owners,history,rescued,blackout,rng.state])
	f.close()
	page()
	story.text = "Checkpoint saved on this device."

func _load():
	var f = FileAccess.open(save_path,FileAccess.READ)
	if not f: return
	var d = f.get_var(false)
	if not d is Array or d.size()!=26 or d[0]!=2:
		story.text="Unreadable checkpoint."
		return
	generation+=1
	online=false
	drag=-1
	for k in ["phase","people","clock","doors","furniture","events","social_tick","cooldowns","meeting","culprit","victim","incident","found","tags","notes","choice","result_text","selected","speed","paused","owners","history","rescued","blackout"]:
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
		story.text="The last boat leaves at dawn. Six people wait at the weather station. Only five can board.\n\nObserve the crew, search the station after a death and question the survivors. You have one vote.\n"
		action("Begin new watch",func(): start_case(Time.get_ticks_usec()))
	elif phase=="Watch":
		story.text="Select crew or drag furniture. Space pauses. Confirm rescue guarantees a peaceful ending."
		info=copy_line("",16,TEAL)
		var ops=row()
		action("Call meeting",gather,ops)
		action("Confirm rescue",rescue,ops).disabled=rescued or culprit>=0
		action("Memories",recall,ops)
		var h=row()
		action("Pause / play",_pause,h)
		action("Speed ×1–4",_speed,h)
		if not api_key.is_empty() and not api_model.is_empty():
			action("DeepSeek • "+("on" if online else "off"),func(): online=not online; page())
		log_label=RichTextLabel.new()
		log_label.custom_minimum_size=Vector2(390,192)
		log_label.scroll_following=true
		log_label.text="\n".join(events)
		panel.add_child(log_label)
	elif phase=="Search":
		story.text=cast[victim]+" is dead in the "+scene_name()+". Select each room to collect and review evidence."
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
		lettering(furniture[i].position.x+7,furniture[i].position.y+27,("EMPTY" if owners[i]>=0 else ["CLOCK","BOOKS","TRAY","CASE"][i]),13)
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
	lettering(30,675,("RESCUE CONFIRMED" if rescued else "RADIO DEADLINE   /   03:00") if phase=="Watch" else "SCENE SEALED    /    "+scene_name().to_upper(),17,GOLD)
	lettering(30,710,"Six crew   ·   Five seats   ·   One crossing",16,TEAL)
	if phase=="Watch" and library_dark():
		draw_rect(ROOMS[1],Color("0c151eef"))
		lettering(416,185,"LIBRARY   /   POWER OUT",18,GOLD)
	if culprit>=0 and blackout and phase=="Watch":
		draw_rect(Rect2(0,0,732,760),Color("080e14"))
		lettering(240,378,"SIGNAL LOST",33,GOLD)

func scene_name():
	return "central corridor" if victim>=0 and zone(people[victim].pos)<0 else NAMES[meeting]

func weapon_name():
	return TOOLS[people[culprit].tool]

func recall():
	paused=true
	var box=AcceptDialog.new()
	box.title=cast[selected]+"  /  Personal log"
	var lines=[]
	for ob in people[selected].observations.slice(-10):
		lines.append("%03d  %s  ·  %s"%[ob.time,ob.subject,str(ob.detail).left(62)])
	box.dialog_text="\n".join(lines) if lines else "No observations yet."
	add_child(box)
	box.canceled.connect(box.queue_free)
	box.confirmed.connect(box.queue_free)
	box.popup_centered()

func invite(i,r):
	var p=people[i]
	p.invite=r
	p.until_time=clock+18
	if p.target<0:
		p.route.clear()
		p.wait=0.3

func gather():
	if culprit>=0: return
	for i in range(6): invite(i,0)
	_record("Intercom • All crew to the lounge.")

func abandon(i):
	var p=people[i]
	if p.tool>=0: owners[p.tool]=-1
	p.tool=-1
	p.switch_time=-1.0
	p.target=-1
	p.supply=-1
	p.route.clear()
	p.wait=1
	history.append([clock,"cancel",i])

func rescue():
	if culprit>=0: return
	rescued=true
	for i in range(6):
		if people[i].target>=0: abandon(i)
		people[i].stress=0
	_record("Intercom • A second boat is confirmed. Everyone has a seat.")
	page()

func encounter(a,b):
	var p=people[a]
	var q=people[b]
	var tension=0.24+(p.stress+q.stress)/350.0-p.relationships[b]*0.035
	if not rescued and rng.randf()<tension:
		_say(a,b,["I need you off the list.","Your name wasn't on the original roster.","I need that seat for a patient.","Who put you ahead of me?","Your luggage is already off the boat.","The mainland cleared me first."][a])
		_say(b,a,["We agreed to draw lots.","I've got a copy of the list.","I won't be left here.","Who told you that?","Don't touch my things.","I'll check with the mainland."][b])
		q.grudge[a]+=2
		q.losses+=1
		q.clash=clock
		q.stress=mini(100,q.stress+24)
		p.stress=mini(100,p.stress+8)
		p.relationships[b]-=1
		q.relationships[a]-=3
		history.append([clock,"dispute",b,a])
		for k in range(6):
			if k!=a and k!=b and _audible(p.pos,people[k].pos):
				_observe(k,"dispute",p.name,"I heard "+p.name+" challenge "+q.name+"'s place.")
				people[k].relationships[a]-=1
	elif p.grudge[b]>0 or q.grudge[a]>0:
		_say(a,b,"I'm sorry. Let's take our chances together.")
		_say(b,a,"All right. Put both names back.")
		for pair in [[a,b],[b,a]]:
			var u=people[pair[0]]
			u.grudge[pair[1]]=0
			u.stress=maxi(0,u.stress-30)
			u.relationships[pair[1]]+=3
			if u.target==pair[1]: abandon(pair[0])
	else:
		var topic=rng.randi_range(0,1)
		_say(a,b,OPENERS[a][topic])
		_say(b,a,REPLIES[b][topic])
		p.relationships[b]+=2
		q.relationships[a]+=2
		q.stress=maxi(0,q.stress-9)
		if not rescued and a in [3,4] and share_rumor(a,b):
			return
		if (a==5 or a==0) and clock-float(cooldowns.get("music",-60))>45 and p.stress<65:
			cooldowns.music=clock
			cooldowns.artist=a
			_say(a,b,"I'm playing a set in the lounge. Bring anyone who needs a break.")
			for k in range(6):
				if k==a or (_audible(p.pos,people[k].pos) and people[k].relationships[a]>=0):
					invite(k,0)
			history.append([clock,"concert",a])
		elif p.social>15 or a==0:
			_say(a,b,"Let's compare notes in the library.")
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
		people[b].relationships[subject]-=2
		people[b].stress=mini(100,people[b].stress+6)
		history.append([clock,"rumor",a,b,subject])
		return true
	return false

func think():
	if cooldowns.has("music") and clock-cooldowns.music>=12 and cooldowns.get("played",-1)!=cooldowns.music:
		cooldowns.played=cooldowns.music
		var audience=[]
		for i in range(6):
			if zone(people[i].pos)==0: audience.append(i)
		if audience.size()>=2 and cooldowns.artist in audience:
			_record(cast[cooldowns.artist]+" leads a song in the lounge. %d crew unwind."%audience.size())
			for i in audience:
				people[i].stress=maxi(0,people[i].stress-22)
				_observe(i,"gathering","Lounge","I stayed for the song.")
				for j in audience:
					if i!=j: people[i].relationships[j]+=1
			history.append([clock,"performance",audience])

	for i in range(6):
		var p=people[i]
		for j in range(6):
			if i==j: continue
			var q=people[j]
			var r=zone(q.pos)
			if r>=0 and not dark_at(q) and _visible(p.pos,q.pos):
				p.last[j]={"pos":q.pos,"room":r,"time":clock}
		if rescued: continue
		p.stress=clampi(p.stress+(1 if p.need>35 or p.social>45 else 0),0,100)
		if p.target<0:
			var best=114
			for j in range(6):
				if p.grudge[j]<=0 or p.losses<2: continue
				var score=p.stress+p.nerve+12*p.grudge[j]-p.relationships[j]*2
				if score>best:
					best=score
					p.target=j
			if p.target>=0:
				p.reason=p.name+" feared losing a seat after "+cast[p.target]+" challenged their place."
				p.started=clock
				p.route.clear()
				p.wait=0
				history.append([clock,"intent",i,p.target])
			continue
		if clock-p.started>60 or p.stress<30:
			p.grudge[p.target]=0
			abandon(i)
			continue
		if p.tool<0:
			var r=p.supply
			if r<0 or owners[r]!=-1 or zone(p.pos)!=r: continue
			if p.pos.distance_to(furniture[r].get_center())>72: continue
			owners[r]=i
			p.tool=r
			p.taken=clock
			p.route.clear()
			p.wait=0
			history.append([clock,"pickup",i,r])
			for k in range(6):
				if k!=i and not dark_at(p) and _visible(people[k].pos,p.pos):
					_observe(k,"pickup",p.name,"I saw "+p.name+" take the "+TOOLS[r]+".")
			continue
		var q=people[p.target]
		if not _visible(p.pos,q.pos) or p.pos.distance_to(q.pos)>65: continue
		var observers=[]
		for k in range(6):
			if k!=i and k!=p.target and _visible(people[k].pos,p.pos): observers.append(k)
		if not observers.is_empty() and zone(p.pos)==1 and p.nerve>=12 and p.switch_time<0:
			p.switch_time=clock
			history.append([clock,"lights",i])
			_record("Library circuit tripped. Emergency lights in five seconds.")
			for k in observers: _observe(k,"switch",p.name,"I saw "+p.name+" at the light controls.")
			continue
		if not observers.is_empty() and not dark_at(p) and p.stress+p.nerve<114:
			if clock-p.spoken>10 and _audible(p.pos,q.pos):
				p.spoken=clock
				_say(i,p.target,"Can we settle this in the infirmary?")
				if q.relationships[i]>=-3:
					invite(p.target,3)
					p.last[p.target]={"room":3,"pos":ROOMS[3].get_center(),"time":clock}
					p.route.clear()
					p.wait=1
			continue
		resolve_case(i,p.target,observers)
		return
	if clock>=180:
		phase="Aftermath"
		result_text="Everyone survived.\n\n"+("The second boat brought all six home." if rescued else "The crew held out until radio contact returned. The station arranged a second crossing.")
		page()

func resolve_case(i,j,observers):
	var p=people[i]
	culprit=i
	victim=j
	incident=clock
	meeting=maxi(0,zone(people[j].pos))
	blackout=dark_at(p)
	history.append([clock,"incident",i,j,p.tool])
	var erased=p.nerve>12 and observers.is_empty()
	if erased: history.append([clock,"wipe",i,p.tool])
	for k in range(6):
		if k in [i,j]: continue
		if k in observers and not blackout:
			_observe(k,"sight",cast[i],"I saw "+cast[i]+" strike "+cast[j]+" with the "+weapon_name()+".")
		elif _audible(people[k].pos,people[j].pos):
			_observe(k,"sound","Impact","I heard an impact near "+scene_name()+". I couldn't see who did it.")
	var mark=badge(i).split(" / ")
	notes[meeting]="Scene • "+cast[j]+" was found in the "+scene_name()+" beside the "+weapon_name()+". "+("The handle has been wiped." if erased else "The handle carries a partial print.")
	notes[(meeting+1)%4]="Equipment record • At %ds the %s left the %s. "%[p.taken,weapon_name(),NAMES[p.tool]]+("The handle is clean, but the checkout pad retained " if erased else "The handle retained ")+mark[0]+" enamel."
	notes[(meeting+2)%4]="Distress recorder • At %ds the second badge pressed against %s's sensor bore a %s stamp."%[clock,cast[j],mark[1]]
	notes[(meeting+3)%4]="Station log • "+("Library lights failed during the struggle. " if blackout else "Power remained on. ")+"Each crew badge has a unique enamel and stamp. Compare both with the crew roster."
	_record("An impact. The crew calls for help.")
	drag=-1
	page()

func _case_tick():
	if culprit>=0 and clock-incident>=3:
		phase="Search"
		page()

func testimony(i):
	if i==culprit: return "I never touched the "+weapon_name()+". I was looking for the others."
	for kind in ["sight","switch","pickup","sound","dispute","speech"]:
		for ob in people[i].observations.slice(-30):
			if ob.kind==kind:
				return ("I heard "+ob.subject+" say: " if kind=="speech" else "")+str(ob.detail).left(115)
	return "I didn't see enough to name anyone."

func library_dark():
	for p in people:
		if p.switch_time>=0 and clock-p.switch_time<5: return true
	return false

func dark_at(p):
	return zone(p.pos)==1 and library_dark()
