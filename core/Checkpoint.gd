extends RefCounted
const FIELDS=["equipment","items","groups","activities","queue","power","weather","locks","peaceful","initial_seed","frame","carry","journal","phase","people","clock","doors","furniture","events","social_tick","cooldowns","meeting","culprit","victim","incident","found","tags","notes","choice","result_text","selected","speed","paused","owners","history","rescued","blackout"]
static func snapshot(s):
	var d={"version":4,"random":s.rng.state}
	for key in FIELDS: d[key]=s.get(key)
	return d
static func write(s):
	var file=FileAccess.open(s.save_path,FileAccess.WRITE)
	if not file: return false
	file.store_var(snapshot(s))
	file.flush()
	return file.get_error()==OK
static func read(s):
	if not FileAccess.file_exists(s.save_path): return false
	var f=FileAccess.open(s.save_path,FileAccess.READ)
	if not f: return false
	var data=f.get_var(false)
	if not data is Dictionary or data.get("version")!=4 or not data.has_all(FIELDS) or not data.has("random"): return false
	if not data.people is Array or data.people.size()!=6: return false
	for key in FIELDS: s.set(key,data[key])
	s.rng.state=data.random
	s.online=false
	s.generation+=1
	s.drag=-1
	s.layout_key=[]
	return true
