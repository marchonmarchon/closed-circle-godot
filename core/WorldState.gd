extends RefCounted
const ROOMS = [Rect2(30,70,340,240),Rect2(390,70,340,240),Rect2(30,390,340,240),Rect2(390,390,340,240),Rect2(830,70,340,240),Rect2(1190,70,340,240),Rect2(830,390,340,240),Rect2(1190,390,340,240)]

const NAMES = ["Lounge","Library","Dining room","Infirmary","Studio","Roof deck","Bunks","Radio room"]

const DOORS = [Vector2(200,310),Vector2(560,310),Vector2(200,390),Vector2(560,390)]

var people: Array = []

var events: Array[String] = []

var doors = [true,true,true,true]

var furniture = [Rect2(65,110,85,45),Rect2(440,110,85,45),Rect2(65,530,85,45),Rect2(440,530,85,45)]

var clock = 0.0

var paused = false

var speed = 1.0

var selected = 0

var rng = RandomNumberGenerator.new()

var drag = -1

var save_path = "user://nightwatch-v4.save"

const TRAITS = ["outgoing organizer","reserved reader","practical caretaker","curious observer","night porter","radio technician"]

var social_tick = 0.0

var cooldowns = {}

var generation = 0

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

var choice = -1

var result_text = ""

var cast = ["Avery","Morgan","Riley","Quinn","Ellis","June"]

var initial_seed=0
var carry=0.0
var frame=0
var journal=[]
signal logged
signal notice(message)
signal refresh
signal dialogue(a,b)

func emit_event(kind,actor,values):
	journal.append([frame,kind,actor,values.duplicate(true)])

var groups=[]
var activities=[]
var items=[]
var queue=[[],[]]
var weather="Clear"
var power=true
var locks=[]
var peaceful=false
var equipment=[]
