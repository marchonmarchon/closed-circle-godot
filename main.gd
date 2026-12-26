extends Node2D
var sim=preload("res://core/Simulation.gd").new()
var deck=0
var log_label: RichTextLabel

var info: Label

var panel: VBoxContainer

var story: Label

var requests = {}

var api_key = OS.get_environment("DEEPSEEK_API_KEY")

var api_model = OS.get_environment("DEEPSEEK_MODEL")

func _ready():
	sim.refresh.connect(page)
	sim.dialogue.connect(_request_dialogue)
	sim.notice.connect(show_notice)
	sim.logged.connect(update_log)
	panel = VBoxContainer.new()
	panel.position = Vector2(755,43)
	panel.size = Vector2(399,675)
	panel.add_theme_constant_override("separation",9)
	add_child(panel)
	page()

func _request_dialogue(i: int,j: int):
	if not sim.online or sim.phase != "Watch" or api_key.is_empty() or api_model.is_empty() or requests.size()>=1: return
	var req = HTTPRequest.new()
	add_child(req)
	req.timeout = 20
	req.max_redirects = 0
	requests[req] = true
	req.request_completed.connect(_dialogue_result.bind(req,i,j,sim.generation))
	var prompt = "Write one short in-character conversational sentence. No actions or narration. Personality: "+sim.TRAITS[i]+". You are speaking to "+sim.people[j].name+". Recent personal memories: "+str(sim.people[i].mem.slice(-5))
	var body = JSON.stringify({"model":api_model,"messages":[{"role":"user","content":prompt}],"max_tokens":80,"stream":false})
	var err = req.request("https://api.deepseek.com/chat/completions",["Content-Type: application/json","Authorization: Bearer "+api_key],HTTPClient.METHOD_POST,body)
	if err != OK:
		requests.erase(req)
		req.queue_free()

func _dialogue_result(result: int,code: int,_headers: PackedStringArray,body: PackedByteArray,req: HTTPRequest,i: int,j: int,epoch: int):
	requests.erase(req)
	req.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or epoch != sim.generation or sim.paused or sim.phase != "Watch" or sim.culprit>=0 or not sim.online: return
	if not sim._visible(sim.people[i].pos,sim.people[j].pos): return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary: return
	var choices = data.get("choices",[])
	if not choices is Array or choices.is_empty(): return
	if not choices[0] is Dictionary or not choices[0].get("message") is Dictionary: return
	var line = str(choices[0].get("message",{}).get("content","")).strip_edges().left(240)
	if not line.is_empty(): sim._say(i,j,line)

func _unhandled_input(event):
	if deck==0 and sim.phase == "Search" and event is InputEventMouseButton and event.pressed:
		for r in range(4):
			if sim.ROOMS[r].has_point(event.position): sim.inspect_room(r)
	if sim.phase != "Watch" or sim.culprit >= 0: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE: sim._pause()

	if event is InputEventKey and event.pressed and event.keycode==KEY_TAB:
		switch_deck()
	if event is InputEventMouseButton and event.pressed:
		for i in range(6):
			if event.position.distance_to(sim.people[i].pos-Vector2(800*deck,0))<20:
				sim.selected=i
				return
		if event.button_index==MOUSE_BUTTON_RIGHT and deck==0:
			for i in range(4):
				if event.position.distance_to(sim.DOORS[i])<25: sim.lock_door(i)
	if deck==1: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			sim.drag = -1
			return
		for i in range(4):
			if event.position.distance_to(sim.DOORS[i])<25:
				sim.toggle(i)
				return
			if event.position.distance_to(sim.people[i].pos)<20:
				sim.selected = i
				return
			if sim.furniture[i].has_point(event.position):
				sim.drag = i
				return
		for i in range(4,sim.people.size()):
			if event.position.distance_to(sim.people[i].pos)<20: sim.selected = i
	if event is InputEventMouseMotion and sim.drag >= 0:
		var r: Rect2 = sim.furniture[sim.drag]
		r.position += event.relative
		sim.move_prop(sim.drag,r)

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

func page():
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	log_label=null
	panel.size=Vector2(399,675)
	copy_line({"Title":"NIGHT WATCH","Watch":"Station log","Search":"Investigate","Trial":"Crew tribunal","Aftermath":"Case closed"}[sim.phase],29,GOLD)
	story=copy_line("")
	if sim.phase=="Title":
		story.text="The last boat leaves at dawn. Six people wait at the weather station. Only five can board.\n\nObserve the crew, search the station after a death and question the survivors. You have one vote.\n"
		deck=0
		action("Begin new watch",func(): sim.start_case(Time.get_ticks_usec()))
		action("Peaceful sandbox",func(): sim.start_case(Time.get_ticks_usec(),true))
		copy_line("Sandbox runs until you leave. No attacks or evacuation deadline.",15,TEAL)
	elif sim.phase=="Watch":
		story.text="Select crew. Drag furniture. Click doors to toggle, right-click to lock. Space pauses."
		info=copy_line("",16,TEAL)
		var ops=row()
		action("Call meeting",sim.gather,ops)
		if not sim.peaceful: action("Rescue all",sim.rescue,ops).disabled=sim.rescued or sim.culprit>=0
		action("Inspect",recall,ops)
		var tools=row()
		action("Switch floor",switch_deck,tools)
		action("Society",society_view,tools)
		action("Power",sim.toggle_power,tools)
		var h=row()
		action("Pause / play",sim._pause,h)
		action("Speed ×1–4",sim._speed,h)
		if not api_key.is_empty() and not api_model.is_empty():
			action("DeepSeek • "+("on" if sim.online else "off"),func(): sim.online=not sim.online; page())
		log_label=RichTextLabel.new()
		log_label.custom_minimum_size=Vector2(390,149)
		log_label.scroll_following=true
		log_label.text="\n".join(sim.events)
		panel.add_child(log_label)
	elif sim.phase=="Search":
		deck=0
		story.text=sim.cast[sim.victim]+" is dead in the "+sim.scene_name()+". Search the four station records downstairs."
		copy_line("Evidence   %d / 4"%sim.found.size(),18,TEAL)
		for r in range(4): action(("Review   " if r in sim.found else "Search   ")+sim.NAMES[r],sim.inspect_room.bind(r))
		action("Convene tribunal",sim.change.bind("Trial")).disabled=sim.found.size()!=4
	elif sim.phase=="Trial":
		story.text="Select a survivor to hear testimony. Compare the enamel and stamp before voting."
		for i in range(6):
			if i==sim.victim: continue
			action(sim.cast[i]+"    ·    "+sim.badge(i),hear.bind(i))
		if sim.choice>=0:
			story.text=sim.cast[sim.choice]+"   /   "+sim.testimony(sim.choice)
			action("Accuse "+sim.cast[sim.choice],sim.verdict.bind(sim.choice))
		action("Review evidence",sim.change.bind("Search"))
	else:
		story.text=sim.result_text
		action("Play another case",func(): sim.start_case(Time.get_ticks_usec()))
	var buttons=row()
	if sim.phase in ["Watch","Search","Trial"]: action("Save",sim._save,buttons)
	action("Load",sim._load,buttons).disabled=not FileAccess.file_exists(sim.save_path)
	if sim.phase!="Title": action("Title",sim.change.bind("Title"),buttons)
	queue_redraw()

func hear(i):
	sim.choice=i
	page()

func lettering(x,y,t,size=17,color=INK):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),t,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _draw():
	draw_rect(Rect2(0,0,1180,760),Color("101c25"))
	draw_rect(Rect2(732,0,448,760),Color("182934"))
	if sim.phase=="Title":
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
	lettering(550,45,"%02d:%02d   ×%d %s"%[int(sim.clock)/60,int(sim.clock)%60,sim.speed,"Ⅱ" if sim.paused else ""],18,GOLD)
	draw_rect(Rect2(30,310,700,80),Color("354853"))
	for i in range(4):
		var r=sim.ROOMS[i]
		var room=i+deck*4
		draw_rect(r,Color("23504e") if room==5 else Color("203541"))
		for j in range(1,17):
			draw_line(r.position+Vector2(j*20,0),r.position+Vector2(j*20,240),Color("263d49"))
		draw_rect(r,TEAL if i in sim.found else Color("63818a"),false,3)
		lettering(r.position.x+13,r.position.y+26,sim.NAMES[room].to_upper()+("   ✓" if i in sim.found else ""),16,TEAL)
		draw_rect(Rect2(sim.DOORS[i]-Vector2(22,5),Vector2(44,10)),TEAL if sim.doors[i] else Color.CORAL)
		if deck==1:
			if i==1:
				draw_rect(Rect2(390,70,88,92),Color("101c25"))
				lettering(494,103,"ROOF DECK",16,TEAL)
			for j in range(3):
				draw_rect(Rect2(r.position+Vector2(106+j*63,168),Vector2(53,31)),Color("436773"),false,2)
			continue
		if sim.locks[i]: lettering(sim.DOORS[i].x-32,sim.DOORS[i].y+20,"LOCKED",13,GOLD)
		draw_rect(sim.furniture[i],Color("87654c"))
		draw_rect(sim.furniture[i].grow(-4),GOLD,false,1)
		lettering(sim.furniture[i].position.x+7,sim.furniture[i].position.y+27,("EMPTY" if not sim.equipment[i].docked else ["CLOCK","BOOKS","TRAY","CASE"][i]),13)
	lettering(45,355,"STAIRS",14,GOLD)
	lettering(650,355,"LIFT" if sim.power else "OFF",14,GOLD)
	for k in range(4):
		var tool=sim.equipment[k]
		if not tool.docked and sim.owners[k]<0 and int(tool.pos.x>=800)==deck:
			var loc=tool.pos-Vector2(800*deck,0)
			draw_circle(loc,5,TEAL)
			lettering(loc.x+6,loc.y,sim.TOOLS[k],13)
	for item in sim.items:
		if item.holder>=0 or int(item.pos.x>=800)!=deck: continue
		var point=item.pos-Vector2(800*deck,0)
		draw_circle(point,5,GOLD)
		lettering(point.x+7,point.y+4,item.type,13,GOLD)
	for i in range(6):
		var v=sim.people[i].pos-Vector2(800*deck,0)
		if v.x<0 or v.x>730: continue
		if i==sim.victim:
			draw_arc(v,21,0,TAU,32,Color.CORAL,3)
			lettering(v.x-10,v.y+8,"×",26,Color.CORAL)
		else:
			draw_circle(v,13,palette[i])
			draw_circle(v+Vector2(-4,-2),2,Color.BLACK)
			draw_circle(v+Vector2(4,-2),2,Color.BLACK)
			if i==sim.selected: draw_arc(v,17,0,TAU,32,INK,2)
		lettering(v.x-20,v.y-21,sim.cast[i],14)
	lettering(30,675,("FREE WATCH" if sim.peaceful else "RESCUE CONFIRMED" if sim.rescued else "RADIO DEADLINE   /   03:00") if sim.phase=="Watch" else "SCENE SEALED    /    "+sim.scene_name().to_upper(),17,GOLD)
	lettering(30,710,("UPPER FLOOR" if deck else "MAIN FLOOR")+"    /    "+sim.weather+"    /    "+("Power on" if sim.power else "Power off")+"    /    "+str(sim.groups.size())+" groups",16,TEAL)
	if deck==0 and sim.phase=="Watch" and (sim.library_dark() or not sim.power):
		draw_rect(sim.ROOMS[1],Color("0c151eef"))
		lettering(416,185,"LIBRARY   /   POWER OUT",18,GOLD)
	if sim.culprit>=0 and sim.blackout and sim.phase=="Watch":
		draw_rect(Rect2(0,0,732,760),Color("080e14"))
		lettering(240,378,"SIGNAL LOST",33,GOLD)

func recall():
	sim.paused=true
	var box=AcceptDialog.new()
	box.title=sim.cast[sim.selected]+"  /  Personal log"
	var lines=sim.explain(sim.selected)
	var actor=sim.people[sim.selected]
	var bag=[]
	if actor.tool>=0: bag.append(sim.TOOLS[actor.tool])
	for id in actor.inventory: bag.append(sim.items[id].type)
	lines.append("Injury %d   •   Carrying %s"%[actor.injury,", ".join(bag) if bag else "nothing"])
	lines.append("Scores   "+str(actor.scores.values().map(func(x): return roundi(x)))+"   (food, rest, study, company, explore)")
	lines.append("Relationships • trust / affection / suspicion")
	for i in range(6):
		if i==sim.selected: continue
		var b=actor.bonds[i]
		lines.append("%s    %d / %d / %d"%[sim.cast[i],b.trust,b.affection,b.suspicion])
	for ob in sim.people[sim.selected].observations.slice(-6):
		lines.append("%03d  %s  ·  %s"%[ob.time,ob.subject,str(ob.detail).left(62)])
	box.dialog_text="\n".join(lines) if lines else "No observations yet."
	add_child(box)
	box.canceled.connect(box.queue_free)
	box.confirmed.connect(box.queue_free)
	box.popup_centered()

const INK = Color("ecede2")

const GOLD = Color("f8bd79")

const TEAL = Color("88dccc")

const COLORS = [Color.CORAL,Color.SKY_BLUE,Color.PALE_GREEN,Color.KHAKI]

var palette = COLORS + [Color("dcaaff"),Color("f791b2")]

func _process(delta):
	sim.advance(delta)
	if sim.phase!="Watch": return
	var p: Dictionary = sim.people[sim.selected]
	info.text = "%s   /   %s\n%s  ·  %s\nHunger %d   Social %d   Stress %d\n%s" % [p.name, sim.TRAITS[sim.selected],p.objective,sim.NAMES[p.goal],p.need,p.social,p.stress,"No conversations yet" if p.mem.is_empty() else str(p.mem.back()).left(33)]
	queue_redraw()

func show_notice(t):
	story.text=t

func update_log():
	if is_instance_valid(log_label): log_label.text="\n".join(sim.events)


func switch_deck():
	deck=1-deck
	sim.drag=-1
	queue_redraw()

func society_view():
	sim.paused=true
	var view=AcceptDialog.new()
	view.title="Society • paused"
	var lines=["Ongoing groups"]
	for group in sim.groups.slice(-6):
		var members=[]
		for i in group.members: members.append(sim.cast[i])
		lines.append(group.name+" ("+sim.cast[group.leader]+")   "+", ".join(members))
	if sim.groups.is_empty(): lines.append("No groups have formed yet.")
	lines.append("Recent invitations")
	for e in sim.activities.slice(-8):
		lines.append("%s   •   %s   •   %s"%[sim.cast[e.host],sim.Society.CATALOG[e.kind][0],e.stage])
	view.dialog_text="\n".join(lines)
	add_child(view)
	view.canceled.connect(view.queue_free)
	view.confirmed.connect(view.queue_free)
	view.popup_centered()
