extends Node

## Hintergrundmusik: der Soundtrack läuft im ganzen Spiel in Dauerschleife, zwischen zwei Durchläufen 3 Sekunden Stille.
## Stummschalten läuft über GameSettings.sound_muted (Master-Bus), umgeschaltet mit dem SoundButton.

const TRACK := preload("res://assets/sound/track/Sketchbook 2024-11-07.ogg")
## Pause zwischen zwei Durchläufen in Sekunden
const LOOP_GAP := 3.0
const VOLUME_DB := -6.0

var _player: AudioStreamPlayer
var _gap: Timer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var stream: AudioStream = TRACK.duplicate()
	# selbst wiederholen, sonst fehlt die Pause dazwischen
	if "loop" in stream:
		stream.loop = false
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.volume_db = VOLUME_DB
	add_child(_player)
	_gap = Timer.new()
	_gap.one_shot = true
	_gap.wait_time = LOOP_GAP
	# der Kampf beschleunigt über Engine.time_scale, die Pause bleibt trotzdem 3 echte Sekunden
	_gap.ignore_time_scale = true
	add_child(_gap)
	_player.finished.connect(_gap.start)
	_gap.timeout.connect(_player.play)
	_player.play()
