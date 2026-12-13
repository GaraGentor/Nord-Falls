#!/usr/bin/env node
// Baut wiki/index.html aus dem Spiel-Quellcode (GDScript + Übersetzungen).
// Aufruf aus dem Projektordner:  node tools/wiki/build_wiki.js
//
// Die Daten werden direkt aus den Konstanten/Listen der Skripte gelesen (Monmap.mons, Skills.*,
// Relics.RELICS, Gems.STATS, ColorMap, Map.map_settings, ...). Kommen dort neue Einträge dazu,
// reicht es, das Skript erneut auszuführen. Nur wenn sich die *Struktur* ändert (neue Datei,
// umbenannte Variable), muss hier etwas angepasst werden.

const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "..", "..");
const OUT_DIR = path.join(ROOT, "wiki");
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), "utf8").replace(/\r\n/g, "\n");
const warnings = [];

// ─────────────────────────
// GDScript-Helfer

// Entfernt #-Kommentare, ohne Strings ("#CFEFFF") zu zerstören.
function stripComments(src) {
	let out = "";
	let quote = null;
	for (let i = 0; i < src.length; i++) {
		const c = src[i];
		if (quote) {
			out += c;
			if (c === "\\") out += src[++i] ?? "";
			else if (c === quote) quote = null;
		} else if (c === '"' || c === "'") {
			quote = c;
			out += c;
		} else if (c === "#") {
			while (i < src.length && src[i] !== "\n") i++;
			out += "\n";
		} else {
			out += c;
		}
	}
	return out;
}

// Liest ab start einen geklammerten Ausdruck ([...], {...}, (...)) inkl. verschachtelter Klammern.
function readBracketed(src, start) {
	const open = src[start];
	const close = { "[": "]", "{": "}", "(": ")" }[open];
	let depth = 0;
	let quote = null;
	for (let i = start; i < src.length; i++) {
		const c = src[i];
		if (quote) {
			if (c === "\\") i++;
			else if (c === quote) quote = null;
			continue;
		}
		if (c === '"' || c === "'") quote = c;
		else if (c === "[" || c === "{" || c === "(") depth++;
		else if (c === "]" || c === "}" || c === ")") {
			depth--;
			if (depth === 0) return src.slice(start, i + 1);
		}
	}
	throw new Error("Klammer nicht geschlossen: " + src.slice(start, start + 60));
}

// Rohtext des Werts von `var/const NAME = ...` (Literal mit Klammern oder Rest der Zeile).
function rawValue(src, name) {
	const m = new RegExp(`^\\s*(?:var|const)\\s+${name}\\s*(?::\\s*[\\w\\[\\]]+\\s*)?:?=\\s*`, "m").exec(src);
	if (!m) return null;
	const start = m.index + m[0].length;
	if ("[{(".includes(src[start])) return readBracketed(src, start);
	return src.slice(start, src.indexOf("\n", start)).trim();
}

// enum NAME { A, B = 1 << 2, ... } -> { A: 0, B: 4 }
function parseEnum(src, name) {
	const m = new RegExp(`enum\\s+${name}\\s*\\{`).exec(src);
	if (!m) return {};
	const body = stripComments(readBracketed(src, m.index + m[0].length - 1).slice(1, -1));
	const result = {};
	let next = 0;
	for (const part of body.split(",").map((s) => s.trim()).filter(Boolean)) {
		const [key, expr] = part.split("=").map((s) => s.trim());
		const value = expr !== undefined ? Function(`return (${expr})`)() : next;
		result[key] = value;
		next = value + 1;
	}
	return result;
}

// Kontext, in dem GDScript-Ausdrücke als JS ausgewertet werden.
const ctx = { enums: {}, helpers: {} };

// Ersetzt Lambdas `func(a): body` durch ihren Quelltext als String (nur zur Anzeige).
// Der Body endet am Zeilenende, an einem Komma oder an einer schließenden Klammer auf oberster Ebene.
function lambdasToStrings(src, store) {
	const re = /\bfunc\s*\(/g;
	let out = "";
	let last = 0;
	for (let m; (m = re.exec(src)); ) {
		const args = readBracketed(src, m.index + m[0].length - 1);
		let i = m.index + m[0].length - 1 + args.length;
		const colon = src.indexOf(":", i);
		let depth = 0, quote = null, j = colon + 1;
		// mehrzeiliges Lambda (nach dem Doppelpunkt nichts mehr in der Zeile): alle tiefer eingerückten Folgezeilen,
		// ein Komma am Ende der letzten gehört schon zum umgebenden Dictionary
		const lineEnd = src.indexOf("\n", colon);
		if (lineEnd > -1 && src.slice(colon + 1, lineEnd).trim() === "") {
			const lineStart = src.lastIndexOf("\n", m.index) + 1;
			const indent = /^[\t ]*/.exec(src.slice(lineStart))[0].length;
			let end = lineEnd;
			while (end < src.length) {
				const next = src.indexOf("\n", end + 1);
				const line = src.slice(end + 1, next === -1 ? src.length : next);
				if (line.trim() !== "" && /^[\t ]*/.exec(line)[0].length <= indent) break;
				end = next === -1 ? src.length : next;
			}
			j = end;
			while (j > colon && /\s/.test(src[j - 1])) j--;
			if (src[j - 1] === ",") j--;
			const text = ("func" + args + src.slice(i, j)).replace(/\s+/g, " ").trim();
			store.push(text);
			out += src.slice(last, m.index) + `"@@LAMBDA${store.length - 1}@@"`;
			last = j;
			re.lastIndex = j;
			continue;
		}
		for (; j < src.length; j++) {
			const c = src[j];
			if (quote) { if (c === "\\") j++; else if (c === quote) quote = null; continue; }
			if (c === '"' || c === "'") quote = c;
			else if ("([{".includes(c)) depth++;
			else if (")]}".includes(c)) { if (depth === 0) break; depth--; }
			else if ((c === "," && depth === 0) || c === "\n") break;
		}
		const text = ("func" + args + src.slice(i, j)).replace(/\s+/g, " ").trim();
		store.push(text);
		out += src.slice(last, m.index) + `"@@LAMBDA${store.length - 1}@@"`;
		last = j;
		re.lastIndex = j;
	}
	return out + src.slice(last);
}

// Wendet fn nur auf Code an, nicht auf String-Literale.
function mapCode(src, fn) {
	return src.split(/("(?:[^"\\]|\\.)*")/).map((part, i) => (i % 2 ? part : fn(part))).join("");
}

// Übersetzt ein GDScript-Literal so weit nach JS, dass es ausgewertet werden kann.
function gdToJs(expr) {
	const lambdas = [];
	let js = lambdasToStrings(stripComments(expr), lambdas);
	js = js.replace(/\b(?:pre)?load\(\s*("[^"]*")\s*\)/g, "$1");
	js = mapCode(js, (code) => {
		code = code.replace(/\bColor\(([^)]*)\)/g, "[$1]");
		code = code.replace(/\b(\w+)\.(\w+)\.(\w+)\b|\b(Rarity|PATH_TYPE)\.(\w+)\b/g, (all, a, b, c, d, e) => {
			const [group, key] = a ? [b, c] : [d, e];
			const values = ctx.enums[group];
			if (!values || !(key in values)) return all;
			// Elemente sind Bitmasken (werden mit | kombiniert), alles andere als Name lesbarer
			return group === "MON_TYPES" ? String(values[key]) : JSON.stringify(key);
		});
		code = code.replace(/\band\b/g, "&&").replace(/\bor\b/g, "||").replace(/\bnot\b/g, "!");
		return code;
	});
	// "a" if cond else "b"  ->  ((cond) ? "a" : "b")
	js = js.replace(/("[^"\n]*"|[\w.]+)[ \t]+if[ \t]+([^\n]+?)[ \t]+else[ \t]+("[^"\n]*"|[\w.]+)/g, "(($2) ? $1 : $3)");
	return js.replace(/"@@LAMBDA(\d+)@@"/g, (_, i) => JSON.stringify(lambdas[i]));
}

function evalGd(expr, label) {
	const js = gdToJs(expr);
	try {
		const names = Object.keys(ctx.helpers);
		return Function(...names, `"use strict"; return (${js});`)(...names.map((n) => ctx.helpers[n]));
	} catch (err) {
		warnings.push(`${label}: konnte nicht gelesen werden (${err.message})`);
		return null;
	}
}

function readVar(src, name, label) {
	const raw = rawValue(src, name);
	if (raw === null) {
		warnings.push(`${label}: Variable ${name} nicht gefunden`);
		return null;
	}
	return evalGd(raw, `${label} ${name}`);
}

// func NAME(a: T, b: T) -> Dictionary:\n\treturn {...}  ->  JS-Funktion (für Skill-Baukästen wie _egg_skill)
function readBuilder(src, name) {
	const m = new RegExp(`func\\s+${name}\\s*\\(([^)]*)\\)[^:]*:\\s*return\\s*`).exec(src);
	if (!m) {
		warnings.push(`Funktion ${name} nicht gefunden`);
		return () => ({});
	}
	const params = m[1].split(",").map((p) => p.split(":")[0].trim()).filter(Boolean);
	const body = gdToJs(readBracketed(src, m.index + m[0].length));
	// Baukästen dürfen andere Helfer aufrufen (z. B. _skill_cost), die stehen erst beim Aufruf fest
	return (...args) => {
		const names = Object.keys(ctx.helpers);
		return Function(...names, ...params, `"use strict"; return (${body});`)(...names.map((n) => ctx.helpers[n]), ...args);
	};
}

// ─────────────────────────
// Skins: Bilder mit Skin vorab rechnen (wie apply_skin in monster_living.gdshader).
// Im Browser ginge das per Canvas nicht, weil das Wiki als file:// geöffnet wird (Bilder sind dann "tainted").

const zlib = require("zlib");

// Minimaler PNG-Leser: 8 Bit, RGBA (Farbtyp 6) oder RGB (Farbtyp 2), ohne Interlacing
function readPng(file) {
	const buf = fs.readFileSync(file);
	let pos = 8, width = 0, height = 0, colorType = 0, depth = 0, interlace = 0;
	const idat = [];
	while (pos < buf.length) {
		const len = buf.readUInt32BE(pos);
		const type = buf.toString("ascii", pos + 4, pos + 8);
		const data = buf.subarray(pos + 8, pos + 8 + len);
		if (type === "IHDR") {
			width = data.readUInt32BE(0); height = data.readUInt32BE(4);
			depth = data[8]; colorType = data[9]; interlace = data[12];
		} else if (type === "IDAT") idat.push(data);
		else if (type === "IEND") break;
		pos += 12 + len;
	}
	if (depth !== 8 || ![2, 6].includes(colorType) || interlace) throw new Error(`PNG-Format nicht unterstützt (Tiefe ${depth}, Farbtyp ${colorType})`);
	const bpp = colorType === 6 ? 4 : 3;
	const raw = zlib.inflateSync(Buffer.concat(idat));
	const stride = width * bpp;
	const px = Buffer.alloc(width * height * 4);
	let prev = Buffer.alloc(stride), cur = Buffer.alloc(stride);
	for (let y = 0; y < height; y++) {
		const filter = raw[y * (stride + 1)];
		const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
		for (let x = 0; x < stride; x++) {
			const a = x >= bpp ? cur[x - bpp] : 0, b = prev[x], c = x >= bpp ? prev[x - bpp] : 0;
			let v = line[x];
			if (filter === 1) v += a;
			else if (filter === 2) v += b;
			else if (filter === 3) v += (a + b) >> 1;
			else if (filter === 4) {
				const p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
				v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
			}
			cur[x] = v & 255;
		}
		for (let x = 0; x < width; x++) {
			for (let k = 0; k < 3; k++) px[(y * width + x) * 4 + k] = cur[x * bpp + k];
			px[(y * width + x) * 4 + 3] = bpp === 4 ? cur[x * bpp + 3] : 255;
		}
		[prev, cur] = [cur, prev];
	}
	return { width, height, px };
}

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
	let c = n;
	for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
	return c >>> 0;
});
function crc32(buf) {
	let c = 0xffffffff;
	for (const b of buf) c = CRC_TABLE[(c ^ b) & 255] ^ (c >>> 8);
	return (c ^ 0xffffffff) >>> 0;
}
function pngChunk(type, data) {
	const out = Buffer.alloc(12 + data.length);
	out.writeUInt32BE(data.length, 0);
	out.write(type, 4, "ascii");
	data.copy(out, 8);
	out.writeUInt32BE(crc32(out.subarray(4, 8 + data.length)), 8 + data.length);
	return out;
}
function writePng(file, { width, height, px }) {
	const raw = Buffer.alloc(height * (width * 4 + 1));
	for (let y = 0; y < height; y++) px.copy(raw, y * (width * 4 + 1) + 1, y * width * 4, (y + 1) * width * 4);
	const ihdr = Buffer.alloc(13);
	ihdr.writeUInt32BE(width, 0); ihdr.writeUInt32BE(height, 4);
	ihdr[8] = 8; ihdr[9] = 6;
	fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
		pngChunk("IHDR", ihdr), pngChunk("IDAT", zlib.deflateSync(raw, { level: 9 })), pngChunk("IEND", Buffer.alloc(0))]));
}

const fract = (x) => x - Math.floor(x);
const smoothstep = (a, b, x) => { const t = Math.min(Math.max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t); };
function rgbToHsv(r, g, b) {
	const max = Math.max(r, g, b), d = max - Math.min(r, g, b);
	let h = 0;
	if (d > 0) h = max === r ? fract((g - b) / d / 6) : max === g ? ((b - r) / d + 2) / 6 : ((r - g) / d + 4) / 6;
	return [h, d / (max + 1e-10), max];
}
function hsvToRgb(h, s, v) {
	return [1, 2 / 3, 1 / 3].map((o) => v * (1 + (Math.min(Math.max(Math.abs(fract(h + o) * 6 - 3) - 1, 0), 1) - 1) * s));
}
// entry = MonSkins.SKINS[Art]: [Mitte (Grad), halbe Breite (Grad), Verschiebung (Grad), Tönung ("" = keine)]
function applySkin(img, entry, tintAmount) {
	const center = entry[0] / 360, width = entry[1] / 360, shift = entry[2] / 360;
	const tint = entry[3] ? [0, 2, 4].map((i) => parseInt(entry[3].slice(i, i + 2), 16) / 255) : null;
	const px = Buffer.from(img.px);
	for (let i = 0; i < px.length; i += 4) {
		if (px[i + 3] === 0) continue;
		const rgb = [px[i] / 255, px[i + 1] / 255, px[i + 2] / 255];
		const [h, s, v] = rgbToHsv(...rgb);
		const colored = smoothstep(0.12, 0.3, s);
		const dist = Math.abs(fract(h - center + 0.5) - 0.5);
		const inBand = (1 - smoothstep(width * 0.75, width, dist)) * colored;
		const shifted = hsvToRgb(fract(h + shift), s, v);
		let out = rgb.map((c, k) => c + (shifted[k] - c) * inBand);
		if (tint) {
			const lum = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2];
			const t = tintAmount * (1 - colored);
			out = out.map((c, k) => c + (tint[k] * lum * 1.35 - c) * t);
		}
		for (let k = 0; k < 3; k++) px[i + k] = Math.round(Math.min(Math.max(out[k], 0), 1) * 255);
	}
	return { ...img, px };
}

// Leitfarbe wie MonSkins.accent: Tönung, sonst die Mitte des Bands nach der Verschiebung
function skinAccent(entry) {
	if (entry[3]) return "#" + entry[3];
	const rgb = hsvToRgb(fract((entry[0] + entry[2]) / 360), 0.65, 1);
	return "#" + rgb.map((c) => Math.round(c * 255).toString(16).padStart(2, "0")).join("");
}

// Schreibt wiki/skins/<Art>_front.png und _back.png, nur wenn das Quellbild neuer ist oder die Werte sich geändert haben
function buildSkinImages(skins, tintAmount) {
	const dir = path.join(OUT_DIR, "skins");
	fs.mkdirSync(dir, { recursive: true });
	const stampFile = path.join(dir, "stamp.json");
	let stamp = {};
	try { stamp = JSON.parse(fs.readFileSync(stampFile, "utf8")); } catch {}
	const result = {};
	for (const [name, entry] of Object.entries(skins)) {
		const info = { entry, accent: skinAccent(entry) };
		// x256 für Karten und Detailansicht, x512 (falls vorhanden) für die Vergrößerung (frontLarge / backLarge)
		for (const view of ["front", "back"]) {
			for (const [size, suffix, field] of [["256", "", view], ["512", "x512", view + "Large"]]) {
				const src = path.join(ROOT, `assets/mons/${name}/${name}_${view}x${size}.png`);
				if (!fs.existsSync(src)) {
					if (view === "front" && !suffix) warnings.push(`Skin ${name}: Bild ${path.relative(ROOT, src)} nicht gefunden`);
					continue;
				}
				const file = `${name}_${view}${suffix}.png`;
				const out = path.join(dir, file);
				const key = `${name}_${view}${suffix}`;
				const sig = JSON.stringify([entry, tintAmount, fs.statSync(src).mtimeMs]);
				try {
					if (stamp[key] !== sig || !fs.existsSync(out)) writePng(out, applySkin(readPng(src), entry, tintAmount));
					stamp[key] = sig;
					info[field] = `skins/${file}`;
				} catch (err) {
					if (!suffix) warnings.push(`Skin ${name} (${view}): ${err.message}`);
				}
			}
		}
		result[name] = info;
	}
	fs.writeFileSync(stampFile, JSON.stringify(stamp));
	return result;
}

// ─────────────────────────
// Übersetzungen (CSV mit Anführungszeichen und Zeilenumbrüchen)

function parseCsv(text) {
	const rows = [];
	let row = [], field = "", quoted = false;
	for (let i = 0; i < text.length; i++) {
		const c = text[i];
		if (quoted) {
			if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
			else if (c === '"') quoted = false;
			else field += c;
		} else if (c === '"') quoted = true;
		else if (c === ",") { row.push(field); field = ""; }
		else if (c === "\n") { row.push(field); rows.push(row); row = []; field = ""; }
		else field += c;
	}
	if (field || row.length) { row.push(field); rows.push(row); }
	return rows;
}

function readTranslations() {
	const [header, ...rows] = parseCsv(read("localization/translations.csv"));
	const langs = header.slice(1).map((l) => l.trim());
	const tr = {};
	for (const lang of langs) tr[lang] = {};
	for (const row of rows) {
		if (!row[0]) continue;
		langs.forEach((lang, i) => (tr[lang][row[0].trim()] = (row[i + 1] ?? "").trim()));
	}
	return { langs, tr };
}

// ─────────────────────────
// Daten sammeln

function collect() {
	const enumsSrc = read("script/globals/enums.gd");
	for (const name of ["MON_TYPES", "CARD_TARGETS", "SKILL_DAMAGE_TYPE", "MON_RARITY"]) ctx.enums[name] = parseEnum(enumsSrc, name);

	const relicsSrc = read("script/globals/relics.gd");
	ctx.enums.Rarity = parseEnum(relicsSrc, "Rarity");
	const mapSrc = read("script/globals/map.gd");
	ctx.enums.PATH_TYPE = parseEnum(mapSrc, "PATH_TYPE");

	// Elemente + Kombinationen aus ColorMap.get_combo (match-Zweige)
	const colorSrc = stripComments(read("script/globals/color_map.gd"));
	const combos = [];
	const caseRe = /^\s*([^\n]+?):\s*\n\s*return\s*(\{[^}]*\})/gm;
	for (let m; (m = caseRe.exec(colorSrc)); ) {
		if (m[1].trim() === "_") continue;
		const mask = evalGd(m[1], "ColorMap-Zweig");
		const info = evalGd(m[2], "ColorMap-Wert");
		if (typeof mask === "number" && info && mask > 0) combos.push({ mask, ...info });
	}

	// Element-Effekte (ElementEffects): Konstanten der Reihe nach auswerten, Masken bauen auf EARTH/FIRE/... auf
	const effectsSrc = stripComments(read("script/globals/element_effects.gd"));
	const effectConsts = {};
	for (const m of effectsSrc.matchAll(/^const\s+([A-Z_]+)\s*(?::\s*\w+\s*)?:?=\s*([^\n]+)$/gm)) {
		if (m[2].trim().startsWith("{")) continue;
		try {
			const names = Object.keys(effectConsts);
			const value = Function(...names, `"use strict"; return (${gdToJs(m[2])});`)(...names.map((n) => effectConsts[n]));
			if (typeof value === "number" || typeof value === "string") effectConsts[m[1]] = value;
		} catch {
			// Color(...) und Ähnliches braucht das Wiki nicht
		}
	}
	const effectKeysRaw = rawValue(effectsSrc, "EFFECT_KEYS");
	const effectKeys = {};
	if (effectKeysRaw === null) warnings.push("ElementEffects: Variable EFFECT_KEYS nicht gefunden");
	else for (const m of effectKeysRaw.matchAll(/([A-Z_]+)\s*:\s*"(\w+)"/g)) {
		if (m[1] in effectConsts) effectKeys[effectConsts[m[1]]] = m[2];
		else warnings.push(`ElementEffects: Konstante ${m[1]} nicht gefunden`);
	}

	// Skills
	const skillsSrc = read("script/globals/skills.gd");
	// Element- und Schadensart-Kürzel (const EARTH := Enums.MON_TYPES.EARTH, const STEAM := FIRE | WATER, const PHYS := ...)
	for (const m of stripComments(skillsSrc).matchAll(/^const\s+([A-Z_]+)\s*:=\s*([^\n\[{]+)$/gm)) {
		try {
			const names = Object.keys(ctx.helpers);
			const value = Function(...names, `"use strict"; return (${gdToJs(m[2])});`)(...names.map((n) => ctx.helpers[n]));
			if (typeof value === "number" || typeof value === "string") ctx.helpers[m[1]] = value;
		} catch {
			// Konstanten, die das Wiki nicht braucht
		}
	}
	// Alle Skill-Baukästen (func _xyz_skill(...): return ...) und Extras (_extra), so laufen neue Baukästen automatisch mit
	for (const m of skillsSrc.matchAll(/^func\s+(_\w*skill|_extra)\s*\([^)]*\)[^:\n]*:\s*return\b/gm)) {
		ctx.helpers[m[1]] = readBuilder(skillsSrc, m[1]);
	}
	ctx.helpers._with = (skill, extra) => Object.assign(skill, extra);
	// Welche Listen es gibt, steht in get_skill(); so tauchen neue Listen automatisch auf
	const listNames = (/for list in \[([^\]]*)\]/.exec(skillsSrc)?.[1] ?? "standard_skills, egg_skills, defensive_skills, buff_skills")
		.split(",").map((s) => s.trim()).filter(Boolean);
	const skills = [];
	for (const list of listNames) {
		for (const skill of readVar(skillsSrc, list, "Skills") ?? []) {
			const { handle, ...rest } = skill;
			skills.push({ ...rest, list });
		}
	}

	const monmapSrc = read("script/globals/monmap.gd");
	const helperSrc = read("script/globals/helper.gd");
	const gemsSrc = read("script/scenes/gems/gems.gd");
	const debugSettingsSrc = read("script/globals/debug_settings.gd");

	// Bildpfad wie in Monmap.texture(), dort steht er nicht als Feld in den Daten
	const mons = readVar(monmapSrc, "mons", "Monmap") ?? [];
	for (const mon of mons) {
		const image = `assets/mons/${mon.name}/${mon.name}_frontx256.png`;
		if (fs.existsSync(path.join(ROOT, image))) mon.image = "res://" + image;
		else warnings.push(`Monster ${mon.name}: Bild ${image} nicht gefunden`);
		// größere Variante für die Detailansicht
		const large = `assets/mons/${mon.name}/${mon.name}_frontx512.png`;
		mon.imageLarge = fs.existsSync(path.join(ROOT, large)) ? "res://" + large : mon.image;
		// Rückansicht (Spieler-Seite im Kampf), umschaltbar im Wiki; fehlt sie, bleibt das Frontbild
		const back = `assets/mons/${mon.name}/${mon.name}_backx256.png`;
		const backLarge = `assets/mons/${mon.name}/${mon.name}_backx512.png`;
		mon.backImage = fs.existsSync(path.join(ROOT, back)) ? "res://" + back : mon.image;
		mon.backImageLarge = fs.existsSync(path.join(ROOT, backLarge)) ? "res://" + backLarge : mon.backImage;
	}
	// Start-Monster (State.INITIAL_MONS), weitere Arten kommen im Spiel erst durch Fangen dazu
	const starters = readVar(read("script/globals/state.gd"), "INITIAL_MONS", "State") ?? [];

	const relics = readVar(relicsSrc, "RELICS", "Relics") ?? {};
	for (const relic of Object.values(relics)) {
		relic.hooks = Object.fromEntries(Object.entries(relic.hooks ?? {}).map(([k, v]) => [k, String(v)]));
	}
	const knownHooks = [...relicsSrc.matchAll(/^##\s*-\s*"(\w+)":\s*(.+)$/gm)].map((m) => ({ key: m[1], desc: m[2] }));

	// Boss-Relikte: Werte stehen als Ausdrücke aus den Konstanten der Datei (roundi(X_SHARE * 100))
	const bossSrc = read("script/globals/boss_relics.gd");
	const bossConsts = {};
	for (const m of stripComments(bossSrc).matchAll(/^const\s+([A-Z_]+)\s*(?::\s*\w+\s*)?:?=\s*([-\d.]+|\[[^\]\n]*\])\s*$/gm)) {
		bossConsts[m[1]] = evalGd(m[2], `BossRelics ${m[1]}`);
	}
	Object.assign(ctx.helpers, bossConsts, { roundi: Math.round });
	const bossRelics = readVar(bossSrc, "RELICS", "BossRelics") ?? {};

	// One-Way-Items: eigenes Rarity-Enum (wird als Name gelesen), Werte aus den Konstanten der Datei (BAIT_BONUS * 100)
	const itemsSrc = read("script/globals/items.gd");
	Object.assign(ctx.enums.Rarity, parseEnum(itemsSrc, "Rarity"));
	const itemConsts = {};
	for (const m of stripComments(itemsSrc).matchAll(/^const\s+([A-Z_]+)\s*(?::\s*\w+\s*)?:?=\s*([-\d.]+|"[^"\n]*"|\[[^\]\n]*\])\s*$/gm)) {
		itemConsts[m[1]] = evalGd(m[2], `Items ${m[1]}`);
	}
	Object.assign(ctx.helpers, itemConsts);
	const items = readVar(itemsSrc, "ITEMS", "Items") ?? {};

	// Skins (MonSkins.SKINS): pro Art Werte und vorgerechnete Bilder (wiki/skins)
	const skinsSrc = read("script/globals/mon_skins.gd");
	const skinConst = (name) => Number((new RegExp(`^const\\s+${name}\\s*:?=\\s*([\\d.]+)`, "m").exec(skinsSrc) || [])[1]);
	const tintAmount = skinConst("TINT_AMOUNT");
	const skins = buildSkinImages(readVar(skinsSrc, "SKINS", "MonSkins") ?? {}, Number.isFinite(tintAmount) ? tintAmount : 0.45);

	return {
		enums: ctx.enums,
		elements: {
			base: ctx.enums.MON_TYPES,
			combos,
			strongAgainst: readVar(skillsSrc, "STRONG_AGAINST", "Skills"),
			elementBonus: readVar(skillsSrc, "ELEMENT_BONUS", "Skills"),
			// Maske -> Übersetzungsschlüssel EFFECT_<KEY>_DESC, dazu die Werte für die Platzhalter
			effectKeys,
			effects: effectConsts,
		},
		skills,
		skillLists: listNames,
		tierWeights: readVar(skillsSrc, "TIER_WEIGHTS", "Skills"),
		depthTierBonus: readVar(skillsSrc, "DEPTH_TIER_BONUS", "Skills"),
		maxSkills: readVar(skillsSrc, "MAX_SKILLS", "Skills"),
		dormantBasePower: readVar(skillsSrc, "DORMANT_BASE_POWER", "Skills"),
		// Skills.standard_rarity_bonus: Standard-Skills pro Seltenheitsstufe stärker ({"damage": 1.0, "shield": 2.0})
		milestones: readVar(skillsSrc, "MILESTONES", "Skills") ?? [],
		bounties: readVar(skillsSrc, "BOUNTIES", "Skills") ?? [],
		bountyChance: readVar(skillsSrc, "BOUNTY_CHANCE", "Skills"),
		mons,
		starters,
		catch: {
			rarityBase: readVar(helperSrc, "CATCH_RARITY_BASE", "Helper"),
			hpWeight: readVar(helperSrc, "CATCH_HP_WEIGHT", "Helper"),
			levelStep: readVar(helperSrc, "CATCH_LEVEL_STEP", "Helper"),
			chanceRange: readVar(helperSrc, "CATCH_CHANCE_RANGE", "Helper"),
		},
		relics,
		relicHooks: knownHooks,
		bossRelics,
		bossRelicSettings: {
			perBattle: bossConsts.RELICS_PER_BATTLE,
			finalPerBattle: bossConsts.FINAL_RELICS_PER_BATTLE,
			buddyLevel: (bossSrc.match(/BUDDY_LEVEL\s*:?=\s*Vector2i\((\d+),\s*(\d+)\)/) || []).slice(1).map(Number),
			rarityWeights: readVar(bossSrc, "BOSS_RARITY_WEIGHTS", "BossRelics") ?? {},
			wildWeights: readVar(mapSrc, "RARITY_SPAWN_WEIGHTS", "Map") ?? {},
			unlocks: readVar(mapSrc, "RARITY_UNLOCKS", "Map") ?? {},
			mythicChance: bossConsts.MYTHIC_BOSS_CHANCE ?? [],
		},
		items,
		skins,
		skinSettings: {
			wildChance: skinConst("WILD_CHANCE"),
		},
		itemSettings: {
			rarityWeights: readVar(itemsSrc, "RARITY_WEIGHTS", "Items") ?? {},
			bossRarityWeights: readVar(itemsSrc, "BOSS_RARITY_WEIGHTS", "Items") ?? {},
			treasureRarityWeights: readVar(itemsSrc, "TREASURE_RARITY_WEIGHTS", "Items") ?? {},
			maxDrops: itemConsts.MAX_DROPS_PER_BATTLE,
			slotsPerMon: itemConsts.SLOTS_PER_MON,
			shopAssortment: itemConsts.SHOP_ASSORTMENT,
			shopPrice: itemConsts.SHOP_PRICE,
		},
		gems: {
			stats: readVar(gemsSrc, "STATS", "Gems") ?? {},
			bonusByDepth: readVar(debugSettingsSrc, "DEFAULT_TROPHY_BONUS", "DebugSettings") ?? [],
			choices: readVar(gemsSrc, "GEM_CHOICES", "Gems"),
		},
		map: {
			settings: readVar(mapSrc, "map_settings", "Map") ?? {},
			maxRows: readVar(mapSrc, "max_rows", "Map"),
			maxCols: readVar(mapSrc, "max_cols", "Map"),
		},
		...readTranslations(),
	};
}

// ─────────────────────────
// Ausgabe

function build() {
	const data = collect();
	data.generatedAt = new Date().toISOString();
	data.git = (() => {
		try {
			return require("child_process").execSync("git rev-parse --short HEAD", { cwd: ROOT }).toString().trim();
		} catch {
			return "";
		}
	})();
	data.warnings = warnings;

	const template = fs.readFileSync(path.join(__dirname, "template.html"), "utf8");
	// </script im JSON würde den Script-Block beenden
	const json = JSON.stringify(data).replace(/</g, "\\u003c");
	const html = template.replace("/*__WIKI_DATA__*/null", () => json);

	fs.mkdirSync(OUT_DIR, { recursive: true });
	// Godot soll den Ordner nicht importieren
	fs.writeFileSync(path.join(OUT_DIR, ".gdignore"), "");
	fs.writeFileSync(path.join(OUT_DIR, "index.html"), html);

	console.log(`Wiki gebaut: ${path.relative(ROOT, path.join(OUT_DIR, "index.html"))}`);
	console.log(`  ${data.mons.length} Monster, ${data.skills.length} Skills, ${Object.keys(data.relics).length} Relikte, ` +
		`${Object.keys(data.bossRelics).length} Boss-Relikte, ${Object.keys(data.items).length} Items, ` +
		`${Object.keys(data.gems.stats).length} Trophäen, ${data.elements.combos.length} Elemente, ${Object.keys(data.skins).length} Skins`);
	for (const w of warnings) console.warn("  WARNUNG: " + w);
}

build();
