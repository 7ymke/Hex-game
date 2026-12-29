class_name PanelMotion
extends RefCounted
## Wspólna animacja pojawiania się okien i kart: krótkie "wyskoczenie" ze
## środka z rozjaśnieniem. Jedno miejsce, żeby każde okno ruszało się tak samo.

const DURATION = 0.18


static func pop_in(panel: Control) -> void:
	# Klatka zwłoki: rozmiar kontenera jest znany dopiero po ułożeniu treści.
	panel.modulate.a = 0.0
	await panel.get_tree().process_frame
	# W tej klatce scena mogła się zmienić (np. powrót do menu).
	if not is_instance_valid(panel) or not panel.is_inside_tree():
		return
	panel.pivot_offset = panel.size / 2.0
	panel.scale = Vector2.ONE * 0.93
	var tween = panel.create_tween().set_parallel()
	tween.tween_property(panel, "modulate:a", 1.0, DURATION)
	tween.tween_property(panel, "scale", Vector2.ONE, DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
