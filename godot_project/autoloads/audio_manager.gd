extends Node
## Autoload: AudioManager
## Wszystkie dźwięki gry: krótkie efekty (`play("coins")`), szum wiatru nad mapą
## i muzyka w pętli. Pliki w assets/audio/ generuje tools/audio/make_audio.py.
##
## Głośność muzyki i efektów (0..1) jest osobna i pamiętana w UserSettings;
## zmienia ją scenes/settings_panel.gd. Klik każdego przycisku podpina się sam
## (`_on_node_added()`), więc nowe okna nie muszą nic o dźwiękach wiedzieć.

const SOUNDS = {
	"click": preload("res://assets/audio/click.ogg"),
	"step": preload("res://assets/audio/step.ogg"),
	"annex": preload("res://assets/audio/annex.ogg"),
	"repair": preload("res://assets/audio/repair.ogg"),
	"harvest": preload("res://assets/audio/harvest.ogg"),
	"coins": preload("res://assets/audio/coins.ogg"),
	"unlock": preload("res://assets/audio/unlock.ogg"),
	"notify": preload("res://assets/audio/notify.ogg"),
	"round_end": preload("res://assets/audio/round_end.ogg"),
	"takeover": preload("res://assets/audio/takeover.ogg"),
	"extinguish": preload("res://assets/audio/extinguish.ogg"),
	"message": preload("res://assets/audio/message.ogg"),
	"error": preload("res://assets/audio/error.ogg"),
}
const MUSIC = preload("res://assets/audio/music.ogg")
const WIND = preload("res://assets/audio/wind.ogg")

const MUSIC_BUS = "Music"
const EFFECTS_BUS = "Effects"
const DEFAULT_VOLUME = {MUSIC_BUS: 0.5, EFFECTS_BUS: 0.7}

const VOICES = 8
## Ten sam efekt nie nakłada się na siebie częściej niż co tyle milisekund.
const MIN_REPEAT_MSEC = 60
const WIND_VOLUME_DB = -14.0
const SILENT_DB = -60.0

var _voices: Array[AudioStreamPlayer] = []
var _next_voice = 0
var _last_played = {}  # nazwa efektu -> Time.get_ticks_msec()
var _wind_player: AudioStreamPlayer
var _wind_tween: Tween


func _ready() -> void:
	for bus in DEFAULT_VOLUME:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		_apply_volume(bus, get_volume(bus))

	for i in range(VOICES):
		_voices.append(_make_player(null, EFFECTS_BUS))
	_wind_player = _make_player(WIND, EFFECTS_BUS)
	_wind_player.volume_db = SILENT_DB
	var music_player = _make_player(MUSIC, MUSIC_BUS)
	for player in [_wind_player, music_player]:
		player.stream.loop = true
	music_player.play()

	get_tree().node_added.connect(_on_node_added)


func play(sound: String) -> void:
	var now = Time.get_ticks_msec()
	if now - _last_played.get(sound, -MIN_REPEAT_MSEC) < MIN_REPEAT_MSEC:
		return
	_last_played[sound] = now
	var voice = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = SOUNDS[sound]
	# Kroki brzmią naturalniej, gdy każdy jest odrobinę inny.
	voice.pitch_scale = randf_range(0.9, 1.1) if sound == "step" else 1.0
	voice.play()


## Szum wiatru tylko nad mapą (nie w menu), z łagodnym wejściem i wyjściem.
func set_wind(on: bool) -> void:
	if _wind_tween != null:
		_wind_tween.kill()
	if on and not _wind_player.playing:
		_wind_player.play()
	_wind_tween = create_tween()
	_wind_tween.tween_property(_wind_player, "volume_db", WIND_VOLUME_DB if on else SILENT_DB, 2.0)
	if not on:
		_wind_tween.tween_callback(_wind_player.stop)


func get_volume(bus: String) -> float:
	return UserSettings.read(bus.to_lower() + "_volume", DEFAULT_VOLUME[bus])


## `volume` 0..1. `remember` = false w trakcie przeciągania suwaka, żeby nie
## zapisywać pliku przy każdym ruchu myszy.
func set_volume(bus: String, volume: float, remember: bool = true) -> void:
	_apply_volume(bus, volume)
	if remember:
		UserSettings.write(bus.to_lower() + "_volume", volume)


func _apply_volume(bus: String, volume: float) -> void:
	var index = AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, volume <= 0.0)
	# Kwadrat: połowa suwaka brzmi mniej więcej jak połowa głośności.
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume * volume, 0.0001)))


func _make_player(stream: AudioStream, bus: String) -> AudioStreamPlayer:
	var player = AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	add_child(player)
	return player


func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_on_button_pressed):
		node.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play("click")
