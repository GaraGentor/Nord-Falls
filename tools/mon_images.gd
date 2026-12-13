extends SceneTree
## Bereitet neue Monsterbilder auf: Für jeden Ordner unter assets/mons/<nr>/ ohne <nr>_front.png wird das
## Rohbild (jpg/png, z. B. aus einem Bildgenerator) freigestellt, quadratisch zugeschnitten und in allen Größen
## gespeichert, die Monmap.texture() erwartet (FRONT_SIZES / BACK_SIZES). Die Rückansicht ist vorerst das Frontbild.
##
## Aufruf aus dem Projektordner:
##   godot --headless --path . --script res://tools/mon_images.gd            (nur Ordner ohne Frontbild)
##   godot --headless --path . --script res://tools/mon_images.gd -- --force 17 18   (diese Ordner neu erzeugen)
##   godot --headless --path . --script res://tools/mon_images.gd -- --back 10 11     (nur Rückansichten aus <nr>_back.jpg)
##   ... -- --back --tol 0.02 17 33   (schwarzer Hintergrund hinter dunklem Monster: engere Toleranz)
##
## Rückansichten (--back): Rohbild <nr>_back.jpg/.jpeg/.png wird freigestellt und als <nr>_back[xN].png in den
## BACK_SIZES gespeichert. Ohne Ordnernummern alle Ordner, die so ein Rohbild haben. Die Rohbilder haben oft ein
## gemaltes Schachbrett (hell oder grau) oder Schwarz als Hintergrund: Freigestellt wird jeder ungesättigte Pixel,
## dessen Helligkeit im Bereich der grauen Randpixel liegt (_detect_neutral_range), wieder per Flood-Fill vom Rand.
##
## Freistellen: Vom Bildrand aus wird jeder fast weiße, ungesättigte Pixel transparent (Flood-Fill). Umrandete
## weiße Flächen im Monster (Dampf, Augenglanz) bleiben so erhalten. Pixel am Rand werden je nach Helligkeit
## halbtransparent, damit keine weißen Säume bleiben. Ist der Hintergrund nicht weiß (Ecken des Bilds), wird stattdessen
## die Eckfarbe freigestellt (BG_COLOR_TOLERANCE).

const MONS_DIR := "res://assets/mons"
const FRONT_SIZES := [64, 128, 256, 512, 1024]
const BACK_SIZES := [256, 512, 1024]
## So hell (kleinster Farbkanal) und so wenig gesättigt muss ein Pixel sein, um als Hintergrund zu gelten
const BG_MIN_CHANNEL := 0.86
const BG_MAX_SATURATION := 0.10
## Freiraum um das Monster, Anteil der Bildgröße
const MARGIN := 0.03
## Farbiger Hintergrund (z. B. dunkelgrau): Ist der Mittelwert der Bildecken nicht fast weiß, gilt jeder Pixel als
## Hintergrund, dessen Farbkanäle höchstens so weit von dieser Eckfarbe abweichen. Der Umriss des Monsters stoppt die Flut.
const BG_COLOR_TOLERANCE := 0.07

## Rückansicht-Modus: so wenig gesättigt muss ein Hintergrundpixel sein (größter minus kleinster Kanal, 0..1)
const NEUTRAL_MAX_SATURATION := 0.07
## und so weit darf seine Helligkeit außerhalb des Bereichs der Randpixel liegen
const NEUTRAL_TOLERANCE := 0.09
## Eingeschlossene Lücken (zwischen Beinen, nicht mit dem Rand verbunden): zusammenhängende Flächen, die fast genau
## die Hintergrundfarbe haben (_neutral_distance höchstens HOLE_MAX_DISTANCE) und mindestens so groß sind
## (Anteil der Bildfläche), werden auch freigestellt. Dünne Umrisse und kleine dunkle Stellen bleiben.
const HOLE_MAX_DISTANCE := 0.35
const HOLE_MIN_AREA := 0.0004
## --sat 0.25: höhere Sättigungsgrenze für den Hintergrund (Schachbrett unter farbigem Leuchten)
var _neutral_max_sat := NEUTRAL_MAX_SATURATION
## --tol 0.03: engere Helligkeitstoleranz (schwarzer Hintergrund hinter dunklem Monster, sonst frisst die Flut dunkle Stellen)
var _neutral_tol := NEUTRAL_TOLERANCE

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--back"):
		var rest := Array(args).filter(func(a): return a != "--back")
		var sat_index := rest.find("--sat")
		if sat_index >= 0 and sat_index + 1 < rest.size():
			_neutral_max_sat = float(rest[sat_index + 1])
			rest = rest.slice(0, sat_index) + rest.slice(sat_index + 2)
		var tol_index := rest.find("--tol")
		if tol_index >= 0 and tol_index + 1 < rest.size():
			_neutral_tol = float(rest[tol_index + 1])
			rest = rest.slice(0, tol_index) + rest.slice(tol_index + 2)
		_run_back(rest)
		quit()
		return
	var force := args.has("--force")
	var only := Array(args).filter(func(a): return a != "--force")
	var dirs := DirAccess.get_directories_at(MONS_DIR)
	var done := 0
	for name in dirs:
		if not only.is_empty() and not only.has(name):
			continue
		var folder := "%s/%s" % [MONS_DIR, name]
		if FileAccess.file_exists("%s/%s_front.png" % [folder, name]) and not force:
			continue
		var source := _find_source(folder, name)
		if source == "":
			print("%s: kein Rohbild gefunden" % name)
			continue
		_prepare(folder, name, source)
		done += 1
	print("fertig, %d Monster aufbereitet" % done)
	quit()

## Erstes jpg/png im Ordner, das nicht selbst ein erzeugtes <nr>_front/back-Bild ist
func _find_source(folder: String, name: String) -> String:
	for file in DirAccess.get_files_at(folder):
		var ext := file.get_extension().to_lower()
		if (ext == "jpg" or ext == "jpeg" or ext == "png") and not file.begins_with(name + "_"):
			return "%s/%s" % [folder, file]
	return ""

func _prepare(folder: String, name: String, source: String) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(source))
	img.convert(Image.FORMAT_RGBA8)
	_remove_background(img)
	var square := _square(img)
	for size in FRONT_SIZES:
		_save_scaled(square, size, "%s/%s_front%s.png" % [folder, name, _suffix(size)])
	for size in BACK_SIZES:
		_save_scaled(square, size, "%s/%s_back%s.png" % [folder, name, _suffix(size)])
	print("%s: aus %s, %dx%d -> %d" % [name, source.get_file(), img.get_width(), img.get_height(), FRONT_SIZES.back()])

## Rückansichten aus <nr>_back.jpg/.jpeg/.png (nur die Ordner in only, leer = alle mit Rohbild)
func _run_back(only: Array) -> void:
	var done := 0
	for name in DirAccess.get_directories_at(MONS_DIR):
		if not only.is_empty() and not only.has(name):
			continue
		var folder := "%s/%s" % [MONS_DIR, name]
		var source := ""
		for ext in ["jpg", "jpeg", "png"]:
			var path := "%s/%s_back.%s" % [folder, name, ext]
			# ein schon erzeugtes <nr>_back.png zählt nur, wenn ausdrücklich nach dem Ordner gefragt wurde
			if FileAccess.file_exists(path) and (ext != "png" or not only.is_empty()):
				source = path
				break
		if source == "":
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(source))
		img.convert(Image.FORMAT_RGBA8)
		_neutral_range = _detect_neutral_range(img)
		print("%s: Hintergrund-Helligkeit %d..%d" % [name, roundi(_neutral_range.x * 255.0), roundi(_neutral_range.y * 255.0)])
		_remove_background(img)
		_neutral_range = null
		var square := _square(img)
		for size in BACK_SIZES:
			_save_scaled(square, size, "%s/%s_back%s.png" % [folder, name, _suffix(size)])
		done += 1
	print("fertig, %d Rückansichten aufbereitet" % done)

## Helligkeitsbereich (0..1) der ungesättigten Randpixel (äußere 6 Pixel), ohne die hellsten und dunkelsten 3 %
func _detect_neutral_range(img: Image) -> Vector2:
	var w := img.get_width()
	var h := img.get_height()
	var values := PackedFloat32Array()
	for y in h:
		for x in w:
			if x >= 6 and x < w - 6 and y >= 6 and y < h - 6:
				continue
			var c := img.get_pixel(x, y)
			if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) <= NEUTRAL_MAX_SATURATION:
				values.append((c.r + c.g + c.b) / 3.0)
	values.sort()
	if values.is_empty():
		return Vector2(1.0, 1.0)
	return Vector2(values[int(values.size() * 0.03)], values[int(values.size() * 0.97)])

## Rückansicht-Modus: Helligkeitsbereich des Hintergrunds, null = normales Freistellen
var _neutral_range = null

## Wie weit ein Pixel vom grauen Hintergrund entfernt ist (0 = Hintergrund)
func _neutral_distance(data: PackedByteArray, i: int) -> float:
	var r := data[i * 4] / 255.0
	var g := data[i * 4 + 1] / 255.0
	var b := data[i * 4 + 2] / 255.0
	var sat := maxf(r, maxf(g, b)) - minf(r, minf(g, b))
	var light := (r + g + b) / 3.0
	var range: Vector2 = _neutral_range
	var outside := maxf(0.0, maxf(range.x - light, light - range.y))
	return maxf(outside / _neutral_tol, sat / _neutral_max_sat)

## Rückansicht-Modus: große eingeschlossene Flächen in Hintergrundfarbe zusätzlich als Hintergrund markieren
func _mark_holes(data: PackedByteArray, bg: PackedByteArray, w: int, h: int) -> void:
	var seen := PackedByteArray()
	seen.resize(w * h)
	var min_area := int(HOLE_MIN_AREA * w * h)
	for start in w * h:
		if bg[start] or seen[start] or _neutral_distance(data, start) > HOLE_MAX_DISTANCE:
			continue
		var region := PackedInt32Array()
		var stack := PackedInt32Array([start])
		seen[start] = 1
		while not stack.is_empty():
			var i := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			region.append(i)
			var x := i % w
			for n in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
				if n < 0 or n >= w * h or seen[n] or bg[n] or _neutral_distance(data, n) > HOLE_MAX_DISTANCE:
					continue
				seen[n] = 1
				stack.append(n)
		if region.size() >= min_area:
			for i in region:
				bg[i] = 1

## Benutzter Bereich mit etwas Rand, quadratisch und mittig
func _square(img: Image) -> Image:
	var used := img.get_used_rect()
	var side := int(maxi(used.size.x, used.size.y) * (1.0 + 2.0 * MARGIN))
	var square := Image.create(side, side, false, Image.FORMAT_RGBA8)
	square.blit_rect(img, used, Vector2i((side - used.size.x) / 2, (side - used.size.y) / 2))
	# Farbe transparenter Pixel an die Nachbarn angleichen, sonst bluten beim Verkleinern weiße Säume ein
	square.fix_alpha_edges()
	return square

func _suffix(size: int) -> String:
	return "" if size == FRONT_SIZES.back() else "x%d" % size

func _save_scaled(square: Image, size: int, path: String) -> void:
	var scaled := square.duplicate() as Image
	scaled.resize(size, size, Image.INTERPOLATE_LANCZOS)
	scaled.save_png(ProjectSettings.globalize_path(path))

## Hintergrundfarbe aus den Ecken, null = weißer Hintergrund (Standardfall der Bildgeneratoren)
var _bg_color = null

func _is_background(data: PackedByteArray, i: int) -> bool:
	var r := data[i * 4]
	var g := data[i * 4 + 1]
	var b := data[i * 4 + 2]
	if _neutral_range != null:
		return _neutral_distance(data, i) <= 1.0
	if _bg_color != null:
		return _color_distance(data, i) <= BG_COLOR_TOLERANCE
	var lo := mini(r, mini(g, b))
	var hi := maxi(r, maxi(g, b))
	return lo >= BG_MIN_CHANNEL * 255.0 and hi - lo <= BG_MAX_SATURATION * 255.0

## Größte Abweichung eines Farbkanals von der Hintergrundfarbe (0..1)
func _color_distance(data: PackedByteArray, i: int) -> float:
	var c: Color = _bg_color
	return maxf(absf(data[i * 4] / 255.0 - c.r), maxf(absf(data[i * 4 + 1] / 255.0 - c.g), absf(data[i * 4 + 2] / 255.0 - c.b)))

## Mittelwert der vier Ecken (je 8x8 Pixel). Fast weiß: null, sonst diese Farbe als Hintergrund.
func _detect_background(img: Image) -> Variant:
	var w := img.get_width()
	var h := img.get_height()
	var sum := Color(0, 0, 0, 0)
	var count := 0
	for corner in [Vector2i(0, 0), Vector2i(w - 8, 0), Vector2i(0, h - 8), Vector2i(w - 8, h - 8)]:
		for dx in 8:
			for dy in 8:
				var c := img.get_pixel(corner.x + dx, corner.y + dy)
				sum += Color(c.r, c.g, c.b, 0)
				count += 1
	var avg := Color(sum.r / count, sum.g / count, sum.b / count)
	if minf(avg.r, minf(avg.g, avg.b)) >= BG_MIN_CHANNEL:
		return null
	return avg

func _remove_background(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	_bg_color = null if _neutral_range != null else _detect_background(img)
	if _bg_color != null:
		print("  farbiger Hintergrund erkannt: %s" % (_bg_color as Color).to_html(false))
	var data := img.get_data()
	var bg := PackedByteArray()
	bg.resize(w * h)
	var stack := PackedInt32Array()
	for x in w:
		stack.append(x)
		stack.append((h - 1) * w + x)
	for y in h:
		stack.append(y * w)
		stack.append(y * w + w - 1)
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if bg[i] or not _is_background(data, i):
			continue
		bg[i] = 1
		var x := i % w
		if x > 0: stack.append(i - 1)
		if x < w - 1: stack.append(i + 1)
		if i >= w: stack.append(i - w)
		if i < (h - 1) * w: stack.append(i + w)
	if _neutral_range != null:
		_mark_holes(data, bg, w, h)
	for i in w * h:
		if bg[i]:
			data[i * 4 + 3] = 0
			continue
		# Randpixel neben dem Hintergrund: je heller, desto durchsichtiger (Kantenglättung gegen weiße Säume)
		var x := i % w
		var edge := (x > 0 and bg[i - 1]) or (x < w - 1 and bg[i + 1]) or (i >= w and bg[i - w]) or (i < (h - 1) * w and bg[i + w])
		if edge and _neutral_range != null:
			# grauer Hintergrund: knapp außerhalb des Bereichs halbtransparent
			data[i * 4 + 3] = int(clampf(_neutral_distance(data, i) - 1.0, 0.0, 1.0) * 255.0)
		elif edge and _bg_color != null:
			# farbiger Hintergrund: je näher an der Hintergrundfarbe, desto durchsichtiger
			data[i * 4 + 3] = int(clampf(_color_distance(data, i) / (2.0 * BG_COLOR_TOLERANCE), 0.0, 1.0) * 255.0)
		elif edge:
			var lo := mini(data[i * 4], mini(data[i * 4 + 1], data[i * 4 + 2])) / 255.0
			data[i * 4 + 3] = int(clampf((1.0 - lo) / (1.0 - BG_MIN_CHANNEL), 0.0, 1.0) * 255.0)
	img.set_data(w, h, false, Image.FORMAT_RGBA8, data)
