#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

using StringTools;

/**
	Fordítási idejű grafika-konverter: az Amber `Art.hx` szürke-lépcsős pixel-rajzaiból ('.', '0'..'4') C64-es
	multicolor sprite-ok és karakterek.

	- Vízszintesen 2:1-re kicsinyít (a C64 multicolor pixele dupla széles), így az arányok megmaradnak:
	  az eredeti 16 px-es csempe a C64-en is 16 képpont (2x2 karakter), a 12 px széles hős 12 képpont.
	- Pár-szabály: ha a pár egyik fele '0' (fekete részlet, pl. a szem), fekete marad; különben a világosabb nyer.
	- Színek: '.' és '0' = háttér (fekete), '1','2' = barna, '3' = narancs, '4' = sárga (borostyán monitor).
**/
class ArtMacro {
	// ---------------------------------------------------------------- rajzok (az Art.hx-ből)

	static final BODY = [
		".....44.....", "..33333333..", "..34422443..", "..34022043..", "..32222223..", "..33333333..", ".2233333322.", ".2232442322.",
		".2232332322.", "..22222222.."
	];

	static function mirror(a:Array<String>):Array<String>
		return [for (s in a) [for (k in 0...s.length) s.charAt(s.length - 1 - k)].join("")];

	/** A hős képkockái (12x14): 0 állás, 1-4 futás, 5 ugrás, 6 esés, 7 fal, 8 dash, 9 sérülés, 10-11 a futás vége. **/
	static function heroFrames(legsOn:Bool):Array<Array<String>> {
		var stand = ["...22..22...", "...32..23...", "...22..22...", "..333..333.."];
		var contact = ["..22....22..", ".42.....24..", "33......333."];
		var passing = ["...22..22...", "...22..42...", "...32...33..", "..333......."];
		var reach = ["..22....22..", "..32....24..", ".32.....33..", ".3.........."];
		var jump = ["..32....23..", "...33..33...", "............", "............"];
		var fall = ["..32....23..", "..22....22..", "..22....22..", "..33....33.."];
		var dash = ["..22....22..", "..32....23..", "...22..22...", "..333..333.."];
		var stub = ["............", "............", "...22..22...", "...22..22..."];
		var legs = [stand, contact, passing, reach, mirror(contact), jump, fall, stand, dash, fall, mirror(passing), mirror(reach)];
		var bobs = [false, true, false, false, true, false, false, false, false, false, false, false];
		var frames = [];
		for (i in 0...legs.length) {
			var bob = legsOn && bobs[i];
			var body = BODY.copy();
			if (i == 9) body[3] = "..34422443..";
			var rows = (bob ? ["............"] : []).concat(body).concat(legsOn ? legs[i] : stub);
			if (i == 7) {
				// kapaszkodás: a fal felőli kar felnyúl
				function setc(r:Int, c:Int, ch:String) rows[r] = rows[r].substr(0, c) + ch + rows[r].substr(c + 1);
				setc(1, 10, "4");
				setc(1, 11, "4");
				setc(2, 11, "3");
				setc(3, 11, "3");
				setc(4, 11, "3");
				setc(5, 10, "3");
				setc(5, 11, "3");
			}
			frames.push(rows);
		}
		return frames;
	}

	static final WALKER_A = [".333333333333.", "33333333333333", "33444433444333", "33400433404333", "33400433404333", "33444433444333", "33333333333333", "33333333333333", "22..22..22..22", "22..22..22..22"];
	static final WALKER_B = [".333333333333.", "33333333333333", "33444433444333", "33400433404333", "33400433404333", "33444433444333", "33333333333333", "33333333333333", ".22..22..22..2", "22..22..22..22"];
	static final WALKER_DEAD = ["..............", "..............", "..............", "..............", "..............", "..............", "..............", "..333333333333", ".330333333033.", "22222222222222"];
	static final FLYER_A = ["..3...44...3..", "..33..3...33..", "...33333333...", "...34033043...", "...33333333...", "......22......", "......22......", "......33......"];
	static final FLYER_B = ["......44......", "......3.......", "...33333333...", "...34033043...", "33.33333333.33", "3.....22.....3", "......22......", "......33......"];
	static final CRAWLER_A = ["..............", ".333333333333.", "33333333333333", "33344333344333", "33330333303333", "33333000033333", "33333333333333", ".222222222222.", ".232232232232.", ".322322322322."];
	static final CRAWLER_B = ["..............", ".333333333333.", "33333333333333", "33344333344333", "33330333303333", "33333000033333", "33333333333333", ".222222222222.", ".223223223223.", ".232232232232."];
	static final BULLET = ["44444444", "33333333"];
	static final SPARK = ["4.......4", ".4..4..4.", "..4.4.4..", "...444...", "4444.4444", "...444...", "..4.4.4..", ".4..4..4.", "4.......4"];

	static final ATOM = [".3....3.", "3.3..3.3", ".3.33.3.", "..3443..", "..3443..", ".3.33.3.", "3.3..3.3", ".3....3."];
	static final ATOM_B = [".4....3.", "3.3..3.3", ".3.33.3.", "..3443..", "..3443..", ".3.33.3.", "3.3..3.4", ".3....3."];
	static final KEY = [".444......", "4...4.....", "4...444444", "4...4.4.4.", ".444......"];
	static final HEART = [".33..33.", "33333333", "33333333", ".333333.", "..3333..", "...33..."];
	static final BATTERY = ["..4444..", ".433334.", ".432234.", ".432234.", ".433334.", ".432234.", ".432234.", ".433334.", ".444444."];
	static final PART_ICONS = [
		["..444444..", "..4....4..", "...4444...", "..4....4..", "...4444...", "..4....4..", "...4444...", "..444444..", "..4....4..", ".44....44."],
		["...4444...", "..433334..", ".43444434.", ".43422434.", ".43422434.", ".43444434.", "..433334..", "...4444...", "..........", ".........."],
		["..........", "..444444..", ".43333334.", "4332442334", "4332442334", ".43333334.", "..444444..", "..........", "..........", ".........."],
		["..444444..", "..433334..", "...4334...", "...4334...", "..433334..", "..444444..", "...3333...", "....33....", "....3.....", ".........."],
		["4444......", "4..44.....", "4....44...", ".....44...", "....44....", "...44.....", "..44......", "..4.......", ".44.......", ".4........"],
		["..........", "..........", ".44444444.", "4333333344", ".4444433..", "....4334..", "....4334..", "....444...", "..........", ".........."],
		["..4.4.4.4.", ".44444444.", "4433333344", ".43444434.", "4433333344", ".43444434.", "4433333344", ".44444444.", "..4.4.4.4.", ".........."],
		["...4444...", ".44.44.44.", "..444444..", "4443333444", "4443443444", "4443333444", "..444444..", ".44.44.44.", "...4444...", ".........."],
		["....4.....", "...4.4....", "..4...4...", "....4.....", "....4.....", "....4.....", "...444....", "..43334...", "..44444...", ".........."],
		["...4444...", "..433334..", "..433334..", "..434434..", "..433334..", "..433334..", "...4444...", "...3333...", "....33....", "....3....."],
		["4444444444", "4........4", "4.44..44.4", "4.44..44.4", "4........4", "4.444444.4", "4........4", "4.44..44.4", "4........4", "4444444444"],
		["...4444...", "..433334..", ".43333334.", "4332222334", "4332442334", "4332442334", "4332222334", ".43333334.", "..433334..", "...4444..."],
		["....44....", "....44....", ".44444444.", ".43333334.", ".43444434.", ".43444434.", ".43333334.", ".44444444.", "..44..44..", ".........."],
		["......4...", "...4...4..", "..44.4..4.", "4444..4.4.", "4334..4..4", "4334..4..4", "4444..4.4.", "..44.4..4.", "...4...4..", "......4..."]
	];

	static function grid(w:Int, h:Int, f:(Int, Int) -> String):Array<String>
		return [for (y in 0...h) [for (x in 0...w) f(x, y)].join("")];

	/** A csempék (Art.tiles): 1 talaj teteje, 2 talaj (két változat), 3 tégla, 4 egyirányú platform. **/
	static function tileArt():Array<Array<String>> {
		var seed = 12345;
		function rnd():Int {
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			return seed >> 8;
		}
		var top = [for (_ in 0...16) [for (_ in 0...16) "."]];
		var fill = [for (_ in 0...16) [for (_ in 0...16) "."]];
		var fill2 = [for (_ in 0...16) [for (_ in 0...16) "."]];
		var brick = [for (_ in 0...16) [for (_ in 0...16) "."]];
		var plat = [for (_ in 0...16) [for (_ in 0...16) "."]];
		for (y in 0...16) for (x in 0...16) {
			var t = y == 0 ? "4" : (y == 1 ? "3" : (y == 2 ? "2" : "1"));
			if (y > 2 && rnd() % 16 == 0) t = "2";
			top[y][x] = t;
			var f = "1";
			var r = rnd() % 26;
			if (r == 0) f = "2" else if (r == 1) f = "0";
			fill[y][x] = f;
			var f2 = "1";
			var r2 = rnd() % 22;
			if (r2 == 0) f2 = "2" else if (r2 == 1) f2 = "0";
			fill2[y][x] = f2;
			brick[y][x] = (y % 8 == 7 || (x + (Std.int(y / 8) >= 1 ? 8 : 0)) % 16 == 15) ? "0" : (y % 8 == 0 ? "3" : "2");
			if (y < 4) plat[y][x] = y == 0 ? "4" : (y == 1 ? "3" : (y == 2 ? "2" : "1"));
		}
		return [for (g in [top, fill, fill2, brick, plat]) [for (row in g) row.join("")]];
	}

	static function spikesArt():Array<String>
		return grid(16, 16, (x, y) -> y < 8 ? "." : (y < 10 ? ".44.".charAt(x % 4) : (y < 12 ? "3" : "2")));

	static function crumbleArt():Array<String>
		return grid(16, 16, (x, y) -> y >= 10 ? "." : ((y >= 2 && y < 8 && ((x + y * 5) % 11 == 0 || (x % 16 == 8 && y % 2 == 0))) ? "0" : (y == 0 ? "4" : (y == 1 ? "3" : (y < 8 ? "2" : "1")))));

	static function checkpointArt(c:String):Array<String>
		return grid(16, 16, (x, y) -> {
			var lx = x - 4;
			if (lx < 0 || lx > 7) return ".";
			if (lx == 1) return "3";
			if (y >= 1 && y <= 5 && lx >= 2 && lx <= 7 - (y > 3 ? y - 3 : 0)) return c;
			if (y == 15 && lx <= 3) return "2";
			return ".";
		});

	/** Kijárati ajtó 16x32 (felül 8 üres sor, alatta az eredeti 16x24): csukva, illetve nyitva (kavargó pontok). **/
	static function doorArt(open:Bool):Array<String>
		return grid(16, 32, (x, y0) -> {
			if (y0 < 8) return ".";
			var y = y0 - 8;
			var edge = x < 2 || x > 13 || y < 2;
			var arch = y < 6 && ((x - 7.5) * (x - 7.5) + (y - 6) * (y - 6) > 56);
			if (arch) return ".";
			if (edge) return "3";
			if (!open) return (x == 7 || x == 8) && y > 10 && y < 15 ? "0" : "1";
			if ((x * 3 + y * 5) % 7 == 0) return "4";
			if ((x * 5 + y * 3) % 11 == 0) return "2";
			return "0";
		});

	static function bdoorArt():Array<String>
		return grid(16, 32, (x, y0) -> {
			if (y0 < 8) return ".";
			var y = y0 - 8;
			if (x < 2 || x > 13 || y < 2) return "3";
			if (x == 11 && y > 11 && y < 15) return "4";
			if ((x == 4 || x == 5 || x == 9 || x == 10) && y > 4 && y < 20) return "1";
			return "2";
		});

	/** Kis tárgy (8..10 px) a 16x16-os csempe közepére, alulra igazítva (mint a játékban a földön ülő tárgyak). **/
	static function centered(img:Array<String>, ?w:Int = 16, ?h:Int = 16):Array<String> {
		var iw = img[0].length, ih = img.length;
		var ox = (w - iw) >> 1, oy = (h - ih) >> 1;
		return grid(w, h, (x, y) -> {
			var ix = x - ox, iy = y - oy;
			return (ix >= 0 && iy >= 0 && ix < iw && iy < ih) ? img[iy].charAt(ix) : ".";
		});
	}

	// ---------------------------------------------------------------- konverzió

	static function lum(c:String):Int
		return switch c {
			case "0": 0;
			case "1": 1;
			case "2": 2;
			case "3": 3;
			case "4", "5", "6": 4;
			case _: -1;
		}

	/** Egy pixelpár multicolor értéke: 0 háttér, 1 barna, 2 narancs, 3 sárga. **/
	static function pair(a:String, b:String):Int {
		var la = lum(a), lb = lum(b);
		if (la < 0 && lb < 0) return 0;
		if (la == 0 || lb == 0) return 0;
		var l = la > lb ? la : lb;
		return switch l {
			case 1, 2: 1;
			case 3: 2;
			case _: 3;
		}
	}

	/** Sprite (63 + 1 bájt): a rajz vízszintesen kicsinyítve, középre és alulra igazítva a 12x21-es multicolor rácsban. **/
	static function sprite(img:Array<String>):Array<Int> {
		var mw = (img[0].length + 1) >> 1;
		var ox = (12 - mw) >> 1;
		var oy = 21 - img.length;
		var px = [for (_ in 0...21) [for (_ in 0...12) 0]];
		for (y in 0...img.length) {
			var row = img[y];
			if (row.length % 2 == 1) row += ".";
			for (mx in 0...mw) px[oy + y][ox + mx] = pair(row.charAt(mx * 2), row.charAt(mx * 2 + 1));
		}
		var out = [];
		for (y in 0...21) for (b in 0...3) {
			var v = 0;
			for (k in 0...4) v = (v << 2) | px[y][b * 4 + k];
			out.push(v);
		}
		out.push(0);
		return out;
	}

	/** 16 px széles rajzból 2 karakteroszlop (multicolor, 4 dupla-pixel / karakter), soronként 8 karakter-sor. Sorrend: bal felső, jobb felső, bal alsó, jobb alsó... **/
	static function chars(img:Array<String>):Array<Int> {
		var h = img.length;
		var out = [];
		var cy = 0;
		while (cy < h) {
			for (cx in 0...2) for (r in 0...8) {
				var row = img[cy + r];
				var v = 0;
				for (k in 0...4) {
					var x = cx * 8 + k * 2;
					v = (v << 2) | pair(row.charAt(x), row.charAt(x + 1));
				}
				out.push(v);
			}
			cy += 8;
		}
		return out;
	}

	/** Hires (egyszínű) 8x8 karakter a HUD-hoz: minden nem üres pixel be. **/
	static function hires(img:Array<String>):Array<Int> {
		var c = centered(img, 8, 8);
		return [for (row in c) {
			var v = 0;
			for (x in 0...8) v = (v << 1) | (lum(row.charAt(x)) > 0 ? 1 : 0);
			v;
		}];
	}

	// ---------------------------------------------------------------- build

	public static function build():Array<Field> {
		var fields = Context.getBuildFields();
		var pos = Context.currentPos();

		// --- sprite-ok ($E000-tól, 64 bájtonként) ---
		var spr:Array<Int> = [];
		var consts = new Map<String, Int>();
		var n = 0;
		function addSprite(name:String, img:Array<String>) {
			if (name != null) consts.set(name, n);
			spr = spr.concat(sprite(img));
			n++;
		}
		// hős: [lábbal / láb nélkül] x [jobbra / balra] x 12 kép
		for (legsOn in [true, false]) for (left in [false, true]) {
			var fr = heroFrames(legsOn);
			consts.set("HERO_" + (legsOn ? "LEGS" : "STUB") + (left ? "_L" : "_R"), n);
			for (f in fr) addSprite(null, left ? mirror(f) : f);
		}
		addSprite("WALKER", WALKER_A);
		addSprite(null, WALKER_B);
		addSprite("WALKER_DEAD", WALKER_DEAD);
		addSprite("FLYER", FLYER_A);
		addSprite(null, FLYER_B);
		addSprite("CRAWLER", CRAWLER_A);
		addSprite(null, CRAWLER_B);
		addSprite("BULLET", BULLET);
		addSprite("SPARK", SPARK);

		// --- karakterek (a 64-es karaktertől: multicolor csempék, majd hires HUD-ikonok) ---
		var ch:Array<Int> = [];
		var next = 64;
		function addChars(name:String, data:Array<Int>) {
			consts.set(name, next);
			ch = ch.concat(data);
			next += Std.int(data.length / 8);
		}
		var t = tileArt();
		addChars("CH_GROUND_TOP", chars(t[0]));
		addChars("CH_GROUND", chars(t[1]));
		addChars("CH_GROUND2", chars(t[2]));
		addChars("CH_BRICK", chars(t[3]));
		addChars("CH_PLATFORM", chars(t[4]));
		addChars("CH_SPIKE", chars(spikesArt()));
		addChars("CH_ATOM", chars(centered(ATOM)));
		addChars("CH_HEART", chars(centered(HEART)));
		addChars("CH_BATTERY", chars(centered(BATTERY)));
		addChars("CH_KEY", chars(centered(KEY)));
		addChars("CH_CHECKPOINT", chars(checkpointArt("1")));
		addChars("CH_CHECKPOINT_ON", chars(checkpointArt("4")));
		addChars("CH_DOOR", chars(doorArt(false))); // 8 karakter: felső csempe, alsó csempe
		addChars("CH_BDOOR", chars(bdoorArt()));
		addChars("CH_CRUMBLE", chars(crumbleArt()));
		for (i in 0...PART_ICONS.length) addChars("CH_PART" + i, chars(centered(PART_ICONS[i])));
		// HUD (hires)
		addChars("CH_HUD_BATT", hires(["44444444", "4......4", "4......4", "4......4", "44444444", "........"]));
		addChars("CH_HUD_CELL", hires(["........", "4444444.", "4444444.", "4444444.", "........"]));
		addChars("CH_HUD_CELL_EMPTY", hires(["........", "4.....4.", "4.....4.", "4444444.", "........"]));
		addChars("CH_HUD_ATOM", hires(ATOM));
		addChars("CH_HUD_KEY", hires(["........", ".444....", "4...4444", "4...4.4.", ".444...."]));
		addChars("CH_HUD_LIFE", hires(["..4444..", ".444444.", ".4.44.4.", ".444444.", "..4..4..", ".44..44."]));
		addChars("CH_HUD_SLOT", hires(["44444444", "4......4", "4......4", "4......4", "4......4", "44444444"]));
		addChars("CH_HUD_SLOT_FULL", hires(["44444444", "44444444", "44444444", "44444444", "44444444", "44444444"]));
		if (next > 256) Context.error('ArtMacro: too many characters ($next > 256)', pos);
		// a nyitott ajtó karakterei külön (futás közben ezek kerülnek a CH_DOOR helyére)
		var doorOpen = chars(doorArt(true));
		var atomB = chars(centered(ATOM_B));
		var atomA = chars(centered(ATOM));

		Sys.println('[ArtMacro] ${n} sprites (${spr.length} bytes), ${next - 64} chars (${ch.length} bytes)');

		function arr(name:String, vals:Array<Int>) {
			fields.push({
				name: name,
				access: [APublic, AStatic, AFinal],
				kind: FVar(macro :Array<haxe64.Types.U8>, {expr: EArrayDecl([for (v in vals) macro $v{v}]), pos: pos}),
				pos: pos
			});
		}
		arr("SPRITES", spr);
		arr("CHARS", ch);
		arr("DOOR_OPEN", doorOpen);
		arr("ATOM_A", atomA);
		arr("ATOM_B", atomB);
		for (k => v in consts)
			fields.push({name: k, access: [APublic, AStatic, AInline, AFinal], kind: FVar(macro :Int, macro $v{v}), pos: pos});
		fields.push({name: "SPRITE_COUNT", access: [APublic, AStatic, AInline, AFinal], kind: FVar(macro :Int, macro $v{n}), pos: pos});
		fields.push({name: "CHAR_COUNT", access: [APublic, AStatic, AInline, AFinal], kind: FVar(macro :Int, macro $v{next - 64}), pos: pos});
		return fields;
	}
}
#end
