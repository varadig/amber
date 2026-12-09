import c64.*;
import haxe64.Types;

/**
	A pálya: 4 bites csempetérkép a RAM-ban (oszlopfolytonosan: x * 56 + y), és a képernyőnyi szobák kirajzolása.

	Szobák (flip-screen, a görgetés helyett): 20 x 12 csempe (2 x 2 karakter / csempe = 40 x 24 karakter).
	A szobasorok egy horgonysorhoz igazodnak (`y0`): a felszínen a kezdőpont fölött 8 sorral (a talaj a szoba alsó harmadába esik),
	az épületek belsejében a benti ajtó fölött 10 sorral (a terem egy szobába esik).
**/
class World {
	public static inline final H = 56;
	public static inline final ROOM_W = 20;
	public static inline final ROOM_H = 12;
	public static inline final SCREEN = 0xC000;
	public static inline final COLOR = 0xD800;

	// csempék (LevelMacro)
	public static inline final T_EMPTY = 0;
	public static inline final T_GROUND_TOP = 1;
	public static inline final T_GROUND = 2;
	public static inline final T_BRICK = 3;
	public static inline final T_PLATFORM = 4;
	public static inline final T_SPIKE = 5;
	public static inline final T_ATOM = 6;
	public static inline final T_HEART = 7;
	public static inline final T_BATTERY = 8;
	public static inline final T_KEY = 9;
	public static inline final T_PART = 10;
	public static inline final T_CHECKPOINT = 11;
	public static inline final T_DOOR = 12;
	public static inline final T_BDOOR = 13;
	public static inline final T_CRUMBLE = 14;
	public static inline final T_CHECKPOINT_ON = 15;

	/** 294 x 56 csempe / 2 (a leghosszabb betöltött pálya), 4 bit csempénként. **/
	@:size(8300) static var map:Array<U8>;

	public static var level = 0;
	public static var width = 0;
	public static var roomX = 0;
	public static var roomY = 0;
	/** A szobasorok horgonya (csempesor). **/
	public static var y0 = 0;

	/** A csempe-típusok első karaktere (a 2 x 2-es blokk bal felső karaktere). **/
	@:size(16) static var tileChar:Array<U8>;

	public static function init() {
		tileChar[T_EMPTY] = 32;
		tileChar[T_GROUND_TOP] = Gfx.CH_GROUND_TOP;
		tileChar[T_GROUND] = Gfx.CH_GROUND;
		tileChar[T_BRICK] = Gfx.CH_BRICK;
		tileChar[T_PLATFORM] = Gfx.CH_PLATFORM;
		tileChar[T_SPIKE] = Gfx.CH_SPIKE;
		tileChar[T_ATOM] = Gfx.CH_ATOM;
		tileChar[T_HEART] = Gfx.CH_HEART;
		tileChar[T_BATTERY] = Gfx.CH_BATTERY;
		tileChar[T_KEY] = Gfx.CH_KEY;
		tileChar[T_PART] = Gfx.CH_PART0;
		tileChar[T_CHECKPOINT] = Gfx.CH_CHECKPOINT;
		tileChar[T_DOOR] = Gfx.CH_DOOR;
		tileChar[T_BDOOR] = Gfx.CH_BDOOR;
		tileChar[T_CRUMBLE] = Gfx.CH_CRUMBLE;
		tileChar[T_CHECKPOINT_ON] = Gfx.CH_CHECKPOINT_ON;
	}

	/** A pálya kicsomagolása (RLE -> 4 bites térkép). **/
	public static function load(lv:Int) {
		level = lv;
		width = Levels.W[lv];
		var src = Levels.MAP_START[lv];
		var end = Levels.MAP_START[lv + 1];
		var idx:U16 = 0;
		while (src < end) {
			var b:U8 = Levels.MAP[src];
			src++;
			var run:U8 = (b >> 4) + 1;
			var t:U8 = b & 15;
			while (run > 0) {
				var o:U16 = idx >> 1;
				if ((idx & 1) == 0) map[o] = t; else map[o] = map[o] | (t << 4);
				idx++;
				run--;
			}
		}
	}

	/** Csempe a pálya-koordinátán; a pálya szélén kívül fal, fölötte levegő, alatta talaj. **/
	public static function get(tx:Int, ty:Int):U8 {
		if (tx < 0 || tx >= width) return T_BRICK;
		if (ty < 0) return T_EMPTY;
		if (ty >= H) return T_GROUND;
		var idx:U16 = tx * H + ty;
		var b:U8 = map[idx >> 1];
		return (idx & 1) != 0 ? b >> 4 : b & 15;
	}

	public static function set(tx:Int, ty:Int, t:Int) {
		if (tx < 0 || tx >= width || ty < 0 || ty >= H) return;
		var idx:U16 = tx * H + ty;
		var o:U16 = idx >> 1;
		if ((idx & 1) != 0) map[o] = (map[o] & 15) | (t << 4); else map[o] = (map[o] & 0xF0) | t;
		redrawTile(tx, ty);
	}

	public static inline function solid(t:Int):Bool {
		return t >= T_GROUND_TOP && t <= T_BRICK;
	}

	/** Felülről járható (egyirányú platform, leszakadó híd). **/
	public static inline function platform(t:Int):Bool {
		return t == T_PLATFORM || t == T_CRUMBLE;
	}

	// ------------------------------------------------------------------ szobák

	public static inline function roomLeft():Int {
		return roomX * ROOM_W;
	}

	public static inline function roomTop():Int {
		return roomY * ROOM_H + y0;
	}

	/** A szoba, amelyben a pálya-pixel van. **/
	public static function roomOfX(px:Int):Int {
		return Std.int(px / (ROOM_W * 16));
	}

	public static function roomOfY(py:Int):Int {
		var r = py - y0 * 16;
		if (r < 0) return -1 - Std.int((-r - 1) / (ROOM_H * 16));
		return Std.int(r / (ROOM_H * 16));
	}

	/** Az alkatrész ikonja (melyik alkatrész fekszik ezen a csempén). **/
	public static function partAt(tx:Int, ty:Int):Int {
		var i = Levels.PT_START[level];
		var e = Levels.PT_START[level + 1];
		while (i < e) {
			if (Levels.PT_X[i] == tx && Levels.PT_Y[i] == ty) return Levels.PT_ID[i];
			i++;
		}
		return 0;
	}

	/** Egy csempe kirajzolása (ha a jelenlegi szobában van). **/
	public static function redrawTile(tx:Int, ty:Int) {
		var sx = tx - roomLeft();
		var sy = ty - roomTop();
		if (sx < 0 || sx >= ROOM_W || sy < 0 || sy >= ROOM_H) return;
		drawTile(sx, sy, tx, ty);
	}

	static function drawTile(sx:Int, sy:Int, tx:Int, ty:Int) {
		var t = get(tx, ty);
		var c:U8 = tileChar[t];
		switch t {
			case T_EMPTY:
				var o:U16 = sy * 80 + sx * 2;
				Mem.poke(SCREEN + o, 32);
				Mem.poke(SCREEN + o + 1, 32);
				Mem.poke(SCREEN + o + 40, 32);
				Mem.poke(SCREEN + o + 41, 32);
				return;
			case T_GROUND:
				if (((tx + ty) & 1) != 0) c = Gfx.CH_GROUND2;
			case T_PART:
				c = Gfx.CH_PART0 + partAt(tx, ty) * 4;
			case T_DOOR, T_BDOOR:
				if (get(tx, ty - 1) == t) c += 4; // az ajtó alsó fele
			case _:
		}
		var o:U16 = sy * 80 + sx * 2;
		Mem.poke(SCREEN + o, c);
		Mem.poke(SCREEN + o + 1, c + 1);
		Mem.poke(SCREEN + o + 40, c + 2);
		Mem.poke(SCREEN + o + 41, c + 3);
	}

	/** A szoba teljes kirajzolása. **/
	public static function drawRoom() {
		var left = roomLeft();
		var top = roomTop();
		for (sy in 0...ROOM_H) for (sx in 0...ROOM_W) drawTile(sx, sy, left + sx, top + sy);
	}

	/** A játéktér színe: multicolor karakterek; látás (VISOR / GPU) nélkül tompa, sötét kép. **/
	public static function setVision(clear:Bool) {
		if (clear) {
			Vic.background1 = Color.BROWN;
			Vic.background2 = Color.ORANGE;
			Mem.fill(COLOR, 960, 8 + Color.YELLOW);
		} else {
			Vic.background1 = Color.BROWN;
			Vic.background2 = Color.BROWN;
			Mem.fill(COLOR, 960, 8 + Color.RED);
		}
	}
}
