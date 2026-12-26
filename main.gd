extends Node2D
var sim=preload("res://core/Simulation.gd").new()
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
	if sim.phase == "Search" and event is InputEventMouseButton and event.pressed:
		for r in range(4):
			if sim.ROOMS[r].has_point(event.position): sim.inspect_room(r)
	if sim.phase != "Watch" or sim.culprit >= 0: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE: sim._pause()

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
		action("Begin new watch",func(): sim.start_case(Time.get_ticks_usec()))
	elif sim.phase=="Watch":
		story.text="Select crew or drag furniture. Space pauses. Confirm rescue guarantees a peaceful ending."
		info=copy_line("",16,TEAL)
		var ops=row()
		action("Call meeting",sim.gather,ops)
		action("Confirm rescue",sim.rescue,ops).disabled=sim.rescued or sim.culprit>=0
		action("Inspect",recall,ops)
		var h=row()
		action("Pause / play",sim._pause,h)
		action("Speed ×1–4",sim._speed,h)
		if not api_key.is_empty() and not api_model.is_empty():
			action("DeepSeek • "+("on" if sim.online else "off"),func(): sim.online=not sim.online; page())
		log_label=RichTextLabel.new()
		log_label.custom_minimum_size=Vector2(390,192)
		log_label.scroll_following=true
		log_label.text="\n".join(sim.events)
		panel.add_child(log_label)
	elif sim.phase=="Search":
		story.text=sim.cast[sim.victim]+" is dead in the "+sim.scene_name()+". Select each room to collect and review evidence."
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
		draw_rect(r,Color("203541"))
		for j in range(1,17):
			draw_line(r.position+Vector2(j*20,0),r.position+Vector2(j*20,240),Color("263d49"))
		draw_rect(r,TEAL if i in sim.found else Color("63818a"),false,3)
		lettering(r.position.x+13,r.position.y+26,sim.NAMES[i].to_upper()+("   ✓" if i in sim.found else ""),16,TEAL)
		draw_rect(Rect2(sim.DOORS[i]-Vector2(22,5),Vector2(44,10)),TEAL if sim.doors[i] else Color.CORAL)
		draw_rect(sim.furniture[i],Color("87654c"))
		draw_rect(sim.furniture[i].grow(-4),GOLD,false,1)
		lettering(sim.furniture[i].position.x+7,sim.furniture[i].position.y+27,("EMPTY" if sim.owners[i]>=0 else ["CLOCK","BOOKS","TRAY","CASE"][i]),13)
	for i in range(6):
		var v=sim.people[i].pos
		if i==sim.victim:
			draw_arc(v,21,0,TAU,32,Color.CORAL,3)
			lettering(v.x-10,v.y+8,"×",26,Color.CORAL)
		else:
			draw_circle(v,13,palette[i])
			draw_circle(v+Vector2(-4,-2),2,Color.BLACK)
			draw_circle(v+Vector2(4,-2),2,Color.BLACK)
			if i==sim.selected: draw_arc(v,17,0,TAU,32,INK,2)
		lettering(v.x-20,v.y-21,sim.cast[i],14)
	lettering(30,675,("RESCUE CONFIRMED" if sim.rescued else "RADIO DEADLINE   /   03:00") if sim.phase=="Watch" else "SCENE SEALED    /    "+sim.scene_name().to_upper(),17,GOLD)
	lettering(30,710,"Six crew   ·   Five seats   ·   One crossing",16,TEAL)
	if sim.phase=="Watch" and sim.library_dark():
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

