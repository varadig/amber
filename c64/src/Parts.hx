import haxe64.Types;

/** A birtokolt alkatrészek (bitmaszk, mint az eredeti Parts.mask), az akku, az életek és az atomok. **/
class Parts {
	public static inline final LEGS = 0;
	public static inline final CORE = 1;
	public static inline final VISOR = 2;
	public static inline final THRUSTER = 3;
	public static inline final CLAWS = 4;
	public static inline final BLASTER = 5;
	public static inline final CHIP = 6;
	public static inline final GEAR = 7;
	public static inline final ANTENNA = 8;
	public static inline final JET = 9;
	public static inline final AUDIO = 13;

	public static var mask:U16 = 0;
	/** Akku, század-százalékban (0..10000). **/
	public static var battery:Int = 10000;
	public static var lives:U8 = 3;
	public static var atoms:Int = 0;

	static var savedMask:U16 = 0;
	static var savedAtoms:Int = 0;

	public static var NAMES:Array<String> = ["LEGS", "CORE", "GPU", "THRUSTER", "CLAWS", "BLASTER", "CPU", "SERVOS", "ANTENNA", "JET CELL", "FRAME", "MOTOR", "HEAD", "APU"];
	public static var INFO:Array<String> = [
		"FULL JUMP + FAST RUN", "BATTERY DRAINS SLOWER", "CLEAR SIGHT", "DASH: K / FIRE", "CLING TO WALLS + WALL JUMP",
		"SHOOT: J / DOWN+FIRE", "QUICK CONTROLS", "AIR CONTROL", "RADAR", "JET", "FRAME", "MOTOR", "HEAD", "CLEAN SOUND"
	];

	public static inline function has(id:Int):Bool {
		return (mask & (1 << id)) != 0;
	}

	public static function add(id:Int) {
		mask = mask | (1 << id);
	}

	/** Egy találat ára (CORE-ral kevesebb). **/
	public static inline function hitCost():Int {
		return has(CORE) ? 2400 : 2600;
	}

	/** A pálya elején: mentés (GAME OVER-nél ide nem, hanem a nulláról indul). **/
	public static function commit() {
		savedMask = mask;
		savedAtoms = atoms;
	}

	public static function reset() {
		mask = 0;
		atoms = 0;
		battery = 10000;
		lives = 3;
		commit();
	}
}
