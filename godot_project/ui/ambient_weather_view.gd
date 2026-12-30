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
## nie) - `_process()` porusza każdą cząsteczkę, a `_draw()` rysuje te, które
## widać.
##
## Położenia, prędkości i rozmiary są w pikselach MAPY ("liście powinny
## renderować się względem mapy a nie kamery"): cząsteczki są rozsiane nad całą
## mapą i przy przesuwaniu czy przybliżaniu kamery zostają nad swoim miejscem,
## tak jak smugi wiatru. Która wyleci poza mapę, wraca po drugiej stronie -
## tam i tak jest mgła, więc przeskoku nie widać.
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
## 4. Wiosna -> przelotne deszcze (RAIN): kilka niewielkich chmur deszczu
##    wędruje z wiatrem po mapie i pada tylko pod nimi. Każda kropla ma swoje
##    miejsce na ziemi, w którym na koniec rozchodzi się małe kółko.
## 5. Lato: brak cząsteczek (NONE) - zostaje sam wiatr.
##
## Trzy "warstwy głębi" (`_depths`): bliższe cząsteczki są większe, szybsze i
## wyraźniejsze, dalsze małe i blade.
##
## Cząsteczki widać WYŁĄCZNIE nad odkrytym terenem ("zrób aby particles
## (liście) nie generowały się nad fog of war") - lecą dalej, ale nad mgłą
## gasną do zera (`FogOfWarView.clearness_at()`), płynnie na jej krawędzi.
##
## Niezależnie od trybu, przez cały rok, nad mapą przelatują białe smugi
## wiatru ("dodać jeszcze takie paski białe aby wyglądało że jest wiatr"):
## falujące linie, część z zawijasem, wiejące w tę samą stronę, w którą lecą
## liście i śnieg. Tor smugi jest zapisany w pikselach MAPY, więc przy
## przesuwaniu kamery zostaje nad swoim miejscem.

enum Mode { NONE, SNOW, EMBER, LEAVES, RAIN }

## Ile cząsteczek przypada na całą mapę (na ekranie widać naraz część).
const COUNTS = {Mode.NONE: 0, Mode.SNOW: 600, Mode.EMBER: 170, Mode.LEAVES: 160, Mode.RAIN: 0}

const SHOWERS = 7
const DROPS_PER_SHOWER = 110
const SHOWER_RADIUS = Vector2(150.0, 105.0)     # wszystko w pikselach mapy
const SHOWER_VELOCITY = Vector2(13.0, 5.0)
const RAIN_PATH = Vector2(20.0, 84.0)           # droga kropli do ziemi
const RAIN_FALL_TIME = 0.45
const RAIN_SPLASH_TIME = 0.28
const RAIN_COLOR = Color(0.88, 0.95, 1.0, 0.55)
const MAP_MARGIN = 80.0
const LEAF_COLORS = [Color(0.85, 0.45, 0.13), Color(0.92, 0.66, 0.18), Color(0.70, 0.27, 0.12)]

## Średnia przerwa między kolejnymi smugami wiatru, w sekundach (jesienią,
## gdy lecą liście, wieje częściej).
const GUST_INTERVAL = 0.9
const GUST_INTERVAL_AUTUMN = 0.55
const GUST_SPEED = 330.0          # piksele ekranu na sekundę
const GUST_STEP = 9.0             # odstęp punktów toru, w pikselach ekranu
const GUST_VISIBLE_POINTS = 26    # długość widocznej smugi, w punktach toru
const GUST_LOOP_POINTS = 27       # ile punktów toru zajmuje zawijas
const GUST_ALPHA = 0.8
const GUSTS_ON_TREES = 6          # jak rozmiar tablicy w ui/tree_sway.gdshader

## Mapa, nad którą pada - ustawiana przez game_map_controller.gd.
var map_view: HexMapView

var _mode: Mode = Mode.NONE
var _map_area: Rect2
var _positions: PackedVector2Array = []   # piksele mapy
var _velocities: PackedVector2Array = []
var _depths: PackedFloat32Array = []   # 0 = daleko, 1 = blisko
var _phases: PackedFloat32Array = []   # indywidualne przesunięcie kołysania/migotania
var _time = 0.0
var _soft_dot: GradientTexture2D
var _showers: PackedVector2Array = []     # środki chmur deszczu
## Krople: x, y = miejsce na ziemi, z = czas od początku spadania (ujemny =
## jeszcze czeka). Kolejne DROPS_PER_SHOWER należą do kolejnych chmur.
var _drops: PackedVector3Array = []
## Lecące smugi: {"path": PackedVector2Array (piksele mapy), "head": float
## (indeks czoła smugi w torze), "width": float}.
var _gusts: Array[Dictionary] = []
var _next_gust = 0.4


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
	if not _map_area.has_area():
		_map_area = _measure_map()
	_reset_particles()


func _pick_mode() -> Mode:
	for hex: HexData in MapData.hexes.values():
		if hex.is_on_fire:
			return Mode.EMBER
	if TurnManager.get_current_season() == GameBalance.Season.WINTER:
		return Mode.SNOW
	if TurnManager.get_current_season() == GameBalance.Season.AUTUMN:
		return Mode.LEAVES
	if TurnManager.get_current_season() == GameBalance.Season.SPRING:
		return Mode.RAIN
	return Mode.NONE


func _measure_map() -> Rect2:
	var area = Rect2(HexGridUtils.offset_to_pixel(0, 0, GameBalance.HEX_SIZE), Vector2.ZERO)
	for hex: HexData in MapData.hexes.values():
		area = area.expand(HexGridUtils.offset_to_pixel(hex.axial_q, hex.axial_r, GameBalance.HEX_SIZE))
	return area.grow(MAP_MARGIN)


func _reset_particles() -> void:
	var count = COUNTS[_mode]
	for array in [_positions, _velocities, _depths, _phases]:
		array.resize(count)
	for i in range(count):
		var depth = randf()
		_depths[i] = depth
		_phases[i] = randf() * TAU
		_positions[i] = _map_area.position + Vector2(randf(), randf()) * _map_area.size
		match _mode:
			Mode.SNOW:
				_velocities[i] = Vector2(10.0, 33.0) * lerpf(0.6, 1.8, depth)
			Mode.EMBER:
				_velocities[i] = Vector2(8.0, -29.0) * lerpf(0.6, 1.8, depth)
			Mode.LEAVES:
				_velocities[i] = Vector2(29.0, 26.0) * lerpf(0.7, 1.5, depth)


	_showers.resize(SHOWERS if _mode == Mode.RAIN else 0)
	_drops.resize(_showers.size() * DROPS_PER_SHOWER)
	for i in range(_showers.size()):
		_showers[i] = _map_area.position + Vector2(randf(), randf()) * _map_area.size
	for i in range(_drops.size()):
		_drops[i] = _new_drop(i, -randf() * (RAIN_FALL_TIME + RAIN_SPLASH_TIME))


func _new_drop(i: int, time: float) -> Vector3:
	var spot = _showers[i / DROPS_PER_SHOWER] + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * SHOWER_RADIUS
	return Vector3(spot.x, spot.y, time)


func _process_rain(delta: float) -> void:
	for i in range(_showers.size()):
		var moved = _showers[i] + SHOWER_VELOCITY * delta
		_showers[i] = Vector2(
			wrapf(moved.x, _map_area.position.x, _map_area.end.x), wrapf(moved.y, _map_area.position.y, _map_area.end.y)
		)
	for i in range(_drops.size()):
		_drops[i].z += delta
		if _drops[i].z > RAIN_FALL_TIME + RAIN_SPLASH_TIME:
			_drops[i] = _new_drop(i, -randf() * 0.25)


func _process(delta: float) -> void:
	_time += delta
	_process_gusts(delta)
	_process_rain(delta)
	for i in range(_positions.size()):
		var sway = sin(_time * 1.3 + _phases[i]) * lerpf(7.0, 19.0, _depths[i])
		var moved = _positions[i] + (_velocities[i] + Vector2(sway, 0.0)) * delta
		_positions[i] = Vector2(
			wrapf(moved.x, _map_area.position.x, _map_area.end.x), wrapf(moved.y, _map_area.position.y, _map_area.end.y)
		)
	# Co klatkę, także w trybie NONE - inaczej ostatnio narysowane cząsteczki
	# zostałyby na ekranie na stałe.
	queue_redraw()


func _process_gusts(delta: float) -> void:
	for gust in _gusts:
		gust["head"] += GUST_SPEED / GUST_STEP * delta
	_gusts = _gusts.filter(func(gust): return gust["head"] < gust["path"].size() + GUST_VISIBLE_POINTS)
	_next_gust -= delta
	if _next_gust <= 0.0:
		_next_gust = (GUST_INTERVAL_AUTUMN if _mode == Mode.LEAVES else GUST_INTERVAL) * randf_range(0.5, 1.5)
		_spawn_gust()
	map_view.set_wind_gusts(_gusts_on_trees())


## Gdzie i jak mocno wieją teraz smugi - drzewa pod nimi mocniej się gną.
func _gusts_on_trees() -> PackedVector3Array:
	var result = PackedVector3Array()
	for gust in _gusts.slice(-GUSTS_ON_TREES):
		var path: PackedVector2Array = gust["path"]
		var along = (gust["head"] - GUST_VISIBLE_POINTS * 0.4) / (path.size() - 1)
		var at = path[clampi(roundi(along * (path.size() - 1)), 0, path.size() - 1)]
		result.append(Vector3(at.x, at.y, sin(PI * clampf(along, 0.0, 1.0))))
	result.resize(GUSTS_ON_TREES)
	return result


## Nowa smuga, której środek toru wypada nad odkrytym terenem. Gdy kilka
## losowań trafi w mgłę (mało odkrytej mapy), smuga po prostu nie powstaje.
func _spawn_gust() -> void:
	var screen_to_map = map_view.get_global_transform_with_canvas().affine_inverse()
	var viewport_size = get_viewport_rect().size
	for attempt in range(8):
		var middle = Vector2(randf(), randf()) * viewport_size
		if map_view.fog_view.clearness_at(screen_to_map * middle) <= 0.0:
			continue
		var path = _make_gust_path()
		var offset = middle - path[path.size() / 2]
		for i in range(path.size()):
			path[i] = screen_to_map * (path[i] + offset)
		_gusts.append({"path": path, "head": 0.0, "width": randf_range(2.0, 3.4)})
		return


## Tor smugi: krok po kroku z lekko falującym kierunkiem, a w co trzeciej
## dodatkowo pełny obrót (zawijas) w drugiej połowie.
func _make_gust_path() -> PackedVector2Array:
	var count = randi_range(38, 56)
	var base_angle = randf_range(0.02, 0.22)
	var phase = randf() * TAU
	var loop_start = int(count * 0.5) if randf() < 0.34 else -1
	var total = count + (GUST_LOOP_POINTS if loop_start >= 0 else 0)
	var path = PackedVector2Array([Vector2.ZERO])
	for i in range(1, total):
		var angle = base_angle + 0.28 * sin(phase + i * 0.16)
		if loop_start >= 0 and i >= loop_start:
			angle -= TAU * smoothstep(0.0, 1.0, float(i - loop_start) / GUST_LOOP_POINTS)
		path.append(path[i - 1] + Vector2.from_angle(angle) * GUST_STEP)
	return path


func _draw() -> void:
	var map_to_screen = map_view.get_global_transform_with_canvas()
	var screen_to_map = map_to_screen.affine_inverse()
	var zoom = map_to_screen.get_scale().x
	var visible_map = (screen_to_map * get_viewport_rect()).grow(12.0)
	for i in range(_positions.size()):
		if not visible_map.has_point(_positions[i]):
			continue
		var clearness = map_view.fog_view.clearness_at(_positions[i])
		if clearness <= 0.0:
			continue
		var depth = _depths[i]
		var center = map_to_screen * _positions[i]
		match _mode:
			Mode.SNOW:
				_draw_dot(center, lerpf(1.7, 5.4, depth * depth) * zoom, Color(1, 1, 1, lerpf(0.45, 0.95, depth) * clearness))
			Mode.EMBER:
				var flicker = 0.65 + 0.35 * sin(_time * 5.0 + _phases[i] * 3.0)
				_draw_dot(center, lerpf(4.2, 11.0, depth) * zoom, Color(1.0, 0.45, 0.10, 0.28 * flicker * clearness))
				_draw_dot(center, lerpf(1.4, 3.4, depth) * zoom, Color(1.0, 0.85, 0.45, flicker * clearness))
			Mode.LEAVES:
				_draw_leaf(i, center, lerpf(3.8, 7.6, depth) * zoom, clearness)
	_draw_rain(map_to_screen, visible_map.grow(RAIN_PATH.y), zoom)
	draw_set_transform(Vector2.ZERO)
	for gust in _gusts:
		_draw_gust(gust, screen_to_map)


func _draw_rain(map_to_screen: Transform2D, visible_map: Rect2, zoom: float) -> void:
	# Na oddalonej mapie kółek i tak nie widać, a krople zlewają się w szum.
	var is_far = zoom < 0.7
	for i in range(0, _drops.size(), 2 if is_far else 1):
		var spot = Vector2(_drops[i].x, _drops[i].y)
		var time = _drops[i].z
		if time < 0.0 or (is_far and time >= RAIN_FALL_TIME) or not visible_map.has_point(spot):
			continue
		# Im dalej od środka chmury, tym rzadszy deszcz.
		var from_middle = ((spot - _showers[i / DROPS_PER_SHOWER]) / SHOWER_RADIUS).length()
		var alpha = RAIN_COLOR.a * map_view.fog_view.clearness_at(spot) * (1.0 - smoothstep(0.45, 1.05, from_middle))
		if alpha <= 0.01:
			continue
		if time < RAIN_FALL_TIME:
			var progress = time / RAIN_FALL_TIME
			var tip = spot - RAIN_PATH * (1.0 - progress)
			var tail = tip - RAIN_PATH * 0.17
			draw_line(
				map_to_screen * tail, map_to_screen * tip,
				Color(RAIN_COLOR, alpha * minf(1.0, progress * 3.0)), maxf(1.2, 1.0 * zoom), true
			)
		else:
			var spread = (time - RAIN_FALL_TIME) / RAIN_SPLASH_TIME
			draw_set_transform(map_to_screen * spot, 0.0, Vector2(1.0, 0.55) * zoom)
			draw_arc(Vector2.ZERO, lerpf(0.6, 3.2, spread), 0.0, TAU, 10, Color(RAIN_COLOR, alpha * (1.0 - spread)), 0.7)
			draw_set_transform(Vector2.ZERO)


## Widoczny odcinek toru: najjaśniejszy pośrodku, oba końce zanikają; do tego
## cała smuga łagodnie pojawia się i gaśnie na początku i końcu toru.
func _draw_gust(gust: Dictionary, screen_to_map: Transform2D) -> void:
	var path: PackedVector2Array = gust["path"]
	var head: float = gust["head"]
	var map_to_screen = screen_to_map.affine_inverse()
	var points = PackedVector2Array()
	var colors = PackedColorArray()
	for i in range(maxi(0, ceili(head - GUST_VISIBLE_POINTS)), mini(path.size(), floori(head) + 1)):
		var along = (head - i) / GUST_VISIBLE_POINTS
		var path_fade = sin(PI * float(i) / (path.size() - 1))
		var alpha = GUST_ALPHA * sin(PI * along) * minf(1.0, path_fade * 2.0)
		points.append(map_to_screen * path[i])
		colors.append(Color(1, 1, 1, alpha * map_view.fog_view.clearness_at(path[i])))
	if points.size() >= 2:
		draw_polyline_colors(points, colors, gust["width"], true)


func _draw_dot(center: Vector2, radius: float, color: Color) -> void:
	draw_texture_rect(_soft_dot, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## Liść to romb z ogonkiem; zmienna szerokość udaje obracanie się w locie.
func _draw_leaf(i: int, center: Vector2, length: float, alpha: float) -> void:
	var spin = _time * 1.6 + _phases[i]
	draw_set_transform(center, spin * 0.5, Vector2(1.0, 0.35 + 0.65 * absf(sin(spin))))
	var color = Color(LEAF_COLORS[i % LEAF_COLORS.size()], alpha)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-length, 0), Vector2(-length * 0.2, -length * 0.55), Vector2(length, 0), Vector2(-length * 0.2, length * 0.55),
	]), color)
	draw_line(Vector2(-length * 1.45, 0), Vector2(length * 0.7, 0), color.darkened(0.4), length * 0.14)
