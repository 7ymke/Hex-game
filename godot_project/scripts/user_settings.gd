class_name UserSettings
extends RefCounted
## Ustawienia gracza niezależne od zapisu gry (głośność, obejrzany samouczek) -
## jeden plik user://settings.cfg.

const PATH = "user://settings.cfg"
const SECTION = "settings"


static func read(key: String, default_value: Variant) -> Variant:
	var config = ConfigFile.new()
	config.load(PATH)  # brak pliku = same wartości domyślne
	return config.get_value(SECTION, key, default_value)


static func write(key: String, value: Variant) -> void:
	var config = ConfigFile.new()
	config.load(PATH)
	config.set_value(SECTION, key, value)
	config.save(PATH)
