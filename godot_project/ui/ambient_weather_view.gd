class_name AmbientWeatherView
extends Control
## Ambientowa pogoda (nowość: "delikatny efekt wizualny na mapie (ogień,
## śnieg) odpowiadający ostatniemu wydarzeniu losowemu albo aktualnemu
## sezonowi z Sezonowej szaty mapy — czysto atmosferyczne dopełnienie").
##
## Ręcznie rysowane cząsteczki (ten sam wzorzec co reszta niestandardowego
## rysowania w tym projekcie - hex_shape.gd/hex_map_view.gd/
## skill_graph_view.gd/price_chart_view.gd - żaden z nich nie używa
## wbudowanego CPUParticles2D/GPUParticles2D silnika, więc ten plik też
## nie) - `_process()` porusza każdą cząsteczkę i zawija ją na drugą stronę
## ekranu, gdy wyjdzie poza widoczny obszar, `_draw()` rysuje bieżące
## pozycje jako małe koła. Screen-space (zwykły `Control`, nie coś
## parentowane pod kamerą mapy) - gęstość efektu jest więc stała
## niezależnie od aktualnego przybliżenia/przesunięcia widoku.
##
## Priorytet trybu (`_pick_mode()`, wołane z `refresh()` - NIE co klatkę,
## tylko przy tych samych zdarzeniach, przy których faktycznie może się
## zmienić: koniec rundy i zmiana aktywnego gracza (game_map_controller.gd)
## - żeby nie przeszukiwać wszystkich heksów pod kątem ognia 60 razy na
## sekundę bez potrzeby):
## 1. Którykolwiek heks płonie (`HexData.is_on_fire`, prawdziwy stan gry,
##    trwały dopóki pożar faktycznie płonie - dokładniejszy, bardziej
##    aktualny sygnał niż "ostatnie wydarzenie losowe było pożarem", bo
##    pożar może trwać przez wiele rund po samym wylosowaniu wydarzenia)
##    -> żar/dym unoszący się w górę (EMBER).
## 2. W przeciwnym razie: zima (ta sama pora roku co "Sezonowa szata mapy",
##    `TurnManager.get_current_season()`) -> opadający śnieg (SNOW).
## 3. Jesień -> pojedyncze spadające liście (LEAVES).
## 4. W przeciwnym razie: brak efektu (NONE).
##
## Trzy "warstwy głębi" (`_depths`): bliższe cząsteczki są większe, szybsze i
## wyraźniejsze, dalsze małe i blade.
##
## Cząsteczki widać WYŁĄCZNIE nad odkrytym terenem ("zrób aby particles
## (liście) nie generowały się nad fog of war") - lecą dalej, ale nad mgłą
## gasną do zera (`FogOfWarView.clearness_at()`), płynnie na jej krawędzi.

enum Mode { NONE, SNOW, EMBER, LEAVES }

const COUNTS = {Mode.NONE: 0, Mode.SNOW: 130, Mode.EMBER: 45, Mode.LEAVES: 26}
const LEAF_COLORS = [Color(0.85, 0.45, 0.13), Color(0.92, 0.66, 0.18), Color(0.70, 0.27, 0.12)]

## Mapa, nad którą pada - ustawiana przez game_map_controller.gd.
var map_view: HexMapView

var _mode: Mode = Mode.NONE
var _positions: PackedVector2Array = []
var _velocities: PackedVector2Array = []
var _depths: PackedFloat32Array = []   # 0 = daleko, 1 = blisko
var _phases: PackedFloat32Array = []   # indywidualne przesunięcie kołysania/migotania
var _time = 0.0
var _soft_dot: GradientTexture2D


func _ready() -> void:
	var gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	_soft_dot = GradientTexture2D.new()
	_soft_dot.width = 32
	_soft_dot.height = 32
	_soft_dot.gradient = gradient
	_soft_dot.fill = GradientTexture2D.FILL_RADIAL
	_soft_dot.fill_from = Vector2(0.5, 0.5)
	_soft_dot.fill_to = Vector2(1.0, 0.5)
	refresh()


## Wołane z game_map_controller.gd przy końcu rundy i przy zmianie
## aktywnego gracza - jedyne momenty, w których pożar/pora roku faktycznie
## mogą się zmienić. Nie robi nic (nie resetuje cząsteczek), jeśli tryb
## wychodzi taki sam jak poprzednio, żeby ustalona pogoda nie "skakała" po
## ekranie przy każdym odświeżeniu.
func refresh() -> void:
	var new_mode = _pick_mode()
	if new_mode == _mode:
		return
	_mode = new_mode
	_reset_particles()
	# Bez tego: gdy tryb zmienia się na NONE, _process() od razu wraca (patrz
	# niżej) i nigdy więcej nie woła queue_redraw() - ostatnia narysowana
	# klatka (z cząsteczkami) zostawałaby na ekranie NA STAŁE, bo nic by już
	# nie powiedziało silnikowi, żeby przerysować (i tym samym wyczyścić)
	# tę warstwę. Jedno jawne wywołanie tutaj gwarantuje, że _draw() odpali
	# się jeszcze raz zaraz po zmianie trybu, niezależnie od tego, czy
	# _process() w ogóle je zawoła.
	queue_redraw()


func _pick_mode() -> Mode:
	for hex: HexData in MapData.hexes.values():
		if hex.is_on_fire:
			return Mode.EMBER
	if TurnManager.get_current_season() == GameBalance.Season.WINTER:
		return Mode.SNOW
	if TurnManager.get_current_season() == GameBalance.Season.AUTUMN:
		return Mode.LEAVES
	return Mode.NONE


func _reset_particles() -> void:
	var count = COUNTS[_mode]
	for array in [_positions, _velocities, _depths, _phases]:
		array.resize(count)
	var viewport_size = get_viewport_rect().size
	for i in range(count):
		var depth = randf()
		_depths[i] = depth
		_phases[i] = randf() * TAU
		_positions[i] = Vector2(randf(), randf()) * viewport_size
		match _mode:
			Mode.SNOW:
				_velocities[i] = Vector2(12.0, 38.0) * lerpf(0.6, 1.8, depth)
			Mode.EMBER:
				_velocities[i] = Vector2(9.0, -34.0) * lerpf(0.6, 1.8, depth)
			Mode.LEAVES:
				_velocities[i] = Vector2(34.0, 30.0) * lerpf(0.7, 1.5, depth)


func _process(delta: float) -> void:
	if _mode == Mode.NONE:
		return
	_time += delta
	var viewport_size = get_viewport_rect().size
	for i in range(_positions.size()):
		var sway = sin(_time * 1.3 + _phases[i]) * lerpf(8.0, 22.0, _depths[i])
		_positions[i] += (_velocities[i] + Vector2(sway, 0.0)) * delta
		_wrap_particle(i, viewport_size)
	queue_redraw()


## Zawija cząsteczkę na przeciwną krawędź ekranu, gdy wyjdzie poza widoczny
## obszar - w pionie tylko w kierunku, w którym ten tryb faktycznie się
## porusza (śnieg opada -> zawija u dołu, żar unosi się -> zawija u góry).
func _wrap_particle(i: int, viewport_size: Vector2) -> void:
	var pos = _positions[i]
	if pos.x < 0.0:
		pos.x = viewport_size.x
	elif pos.x > viewport_size.x:
		pos.x = 0.0
	if _mode != Mode.EMBER and pos.y > viewport_size.y:
		pos.y = 0.0
	elif _mode == Mode.EMBER and pos.y < 0.0:
		pos.y = viewport_size.y
	_positions[i] = pos


func _draw() -> void:
	var screen_to_map = map_view.get_global_transform_with_canvas().affine_inverse()
	for i in range(_positions.size()):
		var clearness = map_view.fog_view.clearness_at(screen_to_map * _positions[i])
		if clearness <= 0.0:
			continue
		var depth = _depths[i]
		match _mode:
			Mode.SNOW:
				_draw_dot(_positions[i], lerpf(2.0, 6.5, depth * depth), Color(1, 1, 1, lerpf(0.45, 0.95, depth) * clearness))
			Mode.EMBER:
				var flicker = 0.65 + 0.35 * sin(_time * 5.0 + _phases[i] * 3.0)
				_draw_dot(_positions[i], lerpf(5.0, 13.0, depth), Color(1.0, 0.45, 0.10, 0.28 * flicker * clearness))
				_draw_dot(_positions[i], lerpf(1.6, 4.0, depth), Color(1.0, 0.85, 0.45, flicker * clearness))
			Mode.LEAVES:
				_draw_leaf(i, lerpf(5.0, 10.0, depth), clearness)
	draw_set_transform(Vector2.ZERO)


func _draw_dot(center: Vector2, radius: float, color: Color) -> void:
	draw_texture_rect(_soft_dot, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## Liść to romb z ogonkiem; zmienna szerokość udaje obracanie się w locie.
func _draw_leaf(i: int, length: float, alpha: float) -> void:
	var spin = _time * 1.6 + _phases[i]
	draw_set_transform(_positions[i], spin * 0.5, Vector2(1.0, 0.35 + 0.65 * absf(sin(spin))))
	var color = Color(LEAF_COLORS[i % LEAF_COLORS.size()], alpha)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-length, 0), Vector2(-length * 0.2, -length * 0.55), Vector2(length, 0), Vector2(-length * 0.2, length * 0.55),
	]), color)
	draw_line(Vector2(-length * 1.45, 0), Vector2(length * 0.7, 0), color.darkened(0.4), 1.2)
