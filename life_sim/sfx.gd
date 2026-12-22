extends RefCounted
## Sound effects. Files are audio/sfx/<name>_<number>.ogg; extra numbers are random variants.

# Volume of each sound in dB. 0 is the file as recorded, more negative is quieter.
# Footsteps and birds also have settings at the top of house.gd.
const VOLUME := {
	"door_open": -28.0,
	"door_close": -24.0,
	"cabinet_open": 0.0,
	"cabinet_close": 0.0,
	"fridge_open": 0.0,
	"fridge_close": 0.0,
	"hatch_open": 0.0,
	"hatch_close": 0.0,
	"oven_open": -22.0,
	"oven_close": -22.0,
	"drawer_open": -22.0,
	"drawer_close": -22.0,
	"window": 0.0,
	"switch": 0.0,
	"screen_on": 0.0,
	"screen_off": 0.0,
	"cloth": 0.0,
	"lid": 0.0,
	"duck": 0.0,
	"drain": 0.0,
	"splash": 0.0,
	"tap": 0.0,
	"shower": 0.0,
	"sizzle": 0.0,
	"washer": 0.0,
	"vinyl": 0.0,
	"step_wood": 0.0,
	"step_grass": -16.0,
	"step_hard": 0.0,
}


static func setup_buses() -> void:
	for bus: String in ["Effects","Ambience"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus)


static func stream(id: String) -> AudioStream:
	var found: Array[AudioStream] = []
	for i in 5:
		var path := "res://audio/sfx/%s_%d.ogg" % [id,i]
		if ResourceLoader.exists(path):
			found.append(load(path))
	if found.is_empty():
		return null
	return found[randi() % found.size()]


static func play(at: Node3D, id: String, db := 0.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream(id)
	player.volume_db = db + float(VOLUME.get(id,0.0))
	player.bus = "Effects"
	player.max_distance = 14
	at.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func loop(at: Node3D, id: String, on: bool) -> void:
	var player := at.get_node_or_null("Loop_"+id) as AudioStreamPlayer3D
	if player == null:
		var sound := stream(id) as AudioStreamOggVorbis
		if not on or sound == null:
			return
		sound.loop = true
		player = AudioStreamPlayer3D.new()
		player.name = "Loop_"+id
		player.stream = sound
		player.volume_db = float(VOLUME.get(id,0.0))
		player.max_distance = 12
		player.bus = "Effects"
		at.add_child(player)
	if on != player.playing:
		player.playing = on


# One place that turns an accepted interaction into sound.
static func use(target: Node3D, title: String, verb: String, on: bool) -> void:
	var sustained := ""
	if title in ["tap","bath tap"]:
		sustained = "tap"
	elif title == "shower":
		sustained = "shower"
	elif title == "hob":
		sustained = "sizzle"
	elif title in ["TV","computer"]:
		play(target,"screen_on" if on else "screen_off")
		return
	elif title == "turntable":
		sustained = "vinyl"
	elif verb in ["Start","Stop"]:
		sustained = "washer"
	if sustained != "":
		if sustained == "sizzle":
			play(target,"switch")
		loop(target,sustained,on)
		return
	var id := "switch"
	var way := "_open" if on else "_close"
	if title == "oven" and verb in ["Open","Close"]:
		id = "oven_open" if on else "oven_close"
	elif title in ["washer door","dryer door"]:
		id = "hatch"+way
	elif title in ["console","china cabinet","cupboard","wardrobe"]:
		id = "cabinet"+way
	elif title == "fridge":
		id = "fridge"+way
	elif title.ends_with(" door"):
		id = "door_open" if on else "door_close"
	elif title == "window":
		id = "window"
	elif title == "drawer":
		id = "drawer_open" if on else "drawer_close"
	elif title in ["quilt","curtain","June"] or verb == "Sit down":
		id = "cloth"
	elif title in ["duck","lid","drain"]:
		id = title
	elif title == "bath":
		id = "splash"
	play(target,id)
