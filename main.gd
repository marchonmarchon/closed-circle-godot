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
var save_path = "user://circle04.json"
const TRAITS = ["outgoing organizer","reserved reader","practical caretaker","curious observer"]
var social_tick = 0.0
var cooldowns = {}
var requests = {}
var generation = 0
var api_key = OS.get_environment("DEEPSEEK_API_KEY")
var api_model = OS.get_environment("DEEPSEEK_MODEL")

func _ready():
	rng.seed = 42
	for i in range(4):
		people.append({"name":["Avery","Morgan","Riley","Quinn"][i],"pos":ROOMS[i].get_center(),"room":i,"goal":i,"route":[],"wait":float(i),"need":0.0,"mem":[],"relationships":[0,0,0,0],"social":20.0,"observations":[],"objective":"Explore"})
	var panel = VBoxContainer.new()
	panel.position = Vector2(755,65)
	panel.size = Vector2(325,630)
	add_child(panel)
	for item in [["Pause / resume",_pause],["Change speed",_speed],["Save simulation",_save],["Load simulation",_load]]:
		var b = Button.new()
		b.text = item[0]
		b.pressed.connect(item[1])
		panel.add_child(b)
	info = Label.new()
	info.custom_minimum_size.y = 125
	panel.add_child(info)
	log_label = RichTextLabel.new()
	log_label.custom_minimum_size = Vector2(320,340)
	log_label.scroll_following = true
	panel.add_child(log_label)
	_record("Simulation started.")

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
	var destination: Vector2 = ROOMS[goal].get_center() + Vector2(-65 if people.find(p)%2 == 0 else 65, -45 if people.find(p)<2 else 45)
	var best = INF
	for y in range(64):
		for x in range(74):
			var cell = Vector2i(x,y)
			var ok = _walkable(Vector2(cell)*10)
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
	if not paused:
		var dt = minf(delta,0.05)*speed
		clock += dt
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
					if p.wait > 3:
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
						_record(p.name+" entered "+NAMES[p.room])
		social_tick += dt
		if social_tick >= 1.0:
			social_tick -= 1.0
			_social_step()

	var p: Dictionary = people[selected]
	info.text = "Time %.1f | Speed %.0fx %s\n%s | Hunger %.0f\nMemories: %d | Social need: %.0f\n%s\nClick character to inspect.\nClick doors to toggle; drag furniture." % [clock,speed,"PAUSED" if paused else "",p.name,p.need,p.mem.size(),p.social,p.objective]
	queue_redraw()

func _draw():
	draw_rect(Rect2(0,0,1100,720),Color("171c26"))
	var font = ThemeDB.fallback_font
	draw_string(font,Vector2(30,42),"CLOSED CIRCLE / GODOT 0.4",HORIZONTAL_ALIGNMENT_LEFT,-1,25,Color.WHITE)
	draw_rect(Rect2(30,310,700,80),Color("343c48"))
	for i in range(4):
		draw_rect(ROOMS[i],Color("283342"))
		draw_rect(ROOMS[i],Color("8290a0"),false,3)
		draw_string(font,ROOMS[i].position+Vector2(12,25),NAMES[i],HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
		draw_rect(Rect2(DOORS[i]-Vector2(22,5),Vector2(44,10)),Color.PALE_GREEN if doors[i] else Color.INDIAN_RED)
		draw_rect(furniture[i],Color("795e49"))
	for i in range(people.size()):
		var p: Dictionary = people[i]
		draw_circle(p.pos,13,COLORS[i])
		if i == selected: draw_arc(p.pos,18,0,TAU,32,Color.WHITE,2)
		draw_string(font,p.pos+Vector2(-22,-20),p.name,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)

func _unhandled_input(event):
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
	if event is InputEventMouseMotion and drag >= 0:
		var r: Rect2 = furniture[drag]
		r.position += event.relative
		if not ROOMS[drag].grow(-15).encloses(r): return
		for p in people:
			if r.grow(15).has_point(p.pos): return
		furniture[drag] = r

func _save():
	var data = []
	for p in people:
		data.append({"room":p.room,"pos":[p.pos.x,p.pos.y],"need":p.need,"mem":p.mem,"relationships":p.relationships,"social":p.social,"observations":p.observations,"objective":p.objective})
	var layout = []
	for r in furniture: layout.append([r.position.x,r.position.y,r.size.x,r.size.y])
	var f = FileAccess.open(save_path,FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"clock":clock,"furniture":layout,"people":data,"doors":doors,"events":events}))
	_record("Checkpoint saved.")
func _load():
	if not FileAccess.file_exists(save_path): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not data is Dictionary: return
	if not data.has("people") or data.people.size() != 4: return
	if data.has("furniture") and data.furniture.size() == 4:
		for i in range(4):
			var r = data.furniture[i]
			furniture[i] = Rect2(r[0],r[1],r[2],r[3])
	generation += 1
	cooldowns.clear()
	clock = data.clock
	doors = data.doors
	events.assign(data.events)
	for i in range(4):
		var p: Dictionary = people[i]
		var q: Dictionary = data.people[i]
		p.room = int(q.room)
		p.pos = Vector2(q.pos[0],q.pos[1]) if q.has("pos") else ROOMS[p.room].get_center()
		p.route = []
		p.need = q.need
		p.mem = q.mem
		p.relationships = q.relationships
		p.social = q.get("social",20.0)
		p.observations = q.get("observations",[])
		p.objective = q.get("objective","Explore")
	_record("Checkpoint restored.")

func _choose_goal(i: int) -> int:
	var p: Dictionary = people[i]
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
	var preferred = [0,1,3,0][i]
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
		p.social = minf(100,p.social+float([1.4,0.5,0.9,1.1][i]))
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
			var line: String = ["How is everyone doing?","I could use some quiet.","Have you eaten yet?","Anything interesting happening?"][i]
			_say(i,j,line)
			_request_dialogue(i,j)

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
	if api_key.is_empty() or api_model.is_empty() or requests.size()>=1: return
	var req = HTTPRequest.new()
	add_child(req)
	req.timeout = 20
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
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or epoch != generation or paused: return
	if not _visible(people[i].pos,people[j].pos): return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary: return
	var choices = data.get("choices",[])
	if not choices is Array or choices.is_empty(): return
	var line = str(choices[0].get("message",{}).get("content","")).strip_edges().left(240)
	if not line.is_empty(): _say(i,j,line)
