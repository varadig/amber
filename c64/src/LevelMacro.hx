#if macro
import haxe.Json;
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.io.File;

using StringTools;

/**
	Fordítási idejű pálya-konverter: a Tiled pályákból (levels/levelN.tmj) C64-es adat lesz.

	A térkép csempénként 4 bit (T_* értékek), oszlopfolytonosan (x * 56 + y), RLE-vel tömörítve:
	bájt = ((ismétlés - 1) << 4) | csempe. A tárgyak (gyémánt, szív, akku, kulcs, alkatrész, ellenőrzőpont, ajtók, tüske,
	leszakadó híd) magába a térképbe kerülnek csempeként, így a felvételük csak egy csempe-csere.
	Kimarad (kompromisszum): kapuk, nyomólapok, ládák, kapcsolók, terminálok (mini-játékok), lámpák, mozgó platformok, feliratok.
**/
class LevelMacro {
	// csempe-típusok (a Main / World ugyanezeket használja)
	static inline final T_EMPTY = 0;
	static inline final T_GROUND_TOP = 1;
	static inline final T_GROUND = 2;
	static inline final T_BRICK = 3;
	static inline final T_PLATFORM = 4;
	static inline final T_SPIKE = 5;
	static inline final T_GEM = 6;
	static inline final T_HEART = 7;
	static inline final T_BATTERY = 8;
	static inline final T_KEY = 9;
	static inline final T_PART = 10;
	static inline final T_CHECKPOINT = 11;
	static inline final T_DOOR = 12;
	static inline final T_BDOOR = 13;
	static inline final T_CRUMBLE = 14;

	static final PART_LABELS = ["LEGS", "CORE", "VISOR", "THRUSTER", "CLAWS", "BLASTER", "CHIP", "GEAR", "ANTENNA", "JET CELL", "FRAME", "MOTOR", "HEAD", "APU"];
	static final PART_ALIASES = ["GPU" => 2, "CPU" => 6, "PROCESSOR" => 6, "SERVOS" => 7, "JET" => 9];

	public static function build(files:Array<String>):Array<Field> {
		var fields = Context.getBuildFields();
		var pos = Context.currentPos();

		var widths = [], mapStart = [], map = [], spawnX = [], spawnY = [], killRow = [], names = [], partsNeeded = [];
		var enStart = [], enX = [], enY = [], enKind = [];
		var ptStart = [], ptX = [], ptY = [], ptId = [];
		var bdStart = [], bdX = [], bdY = [], bdTx = [], bdTy = [];

		for (file in files) {
			var d:Dynamic = Json.parse(File.getContent(file));
			var W:Int = d.width, H:Int = d.height;
			if (H != 56) Context.error('$file: height must be 56 (is $H)', pos);
			var tiles = [for (i in 0...W * H) 0];
			inline function idx(x:Int, y:Int) return y * W + x;
			function get(x:Int, y:Int):Int return (x < 0 || y < 0 || x >= W || y >= H) ? -1 : tiles[idx(x, y)];
			function set(x:Int, y:Int, t:Int) if (x >= 0 && y >= 0 && x < W && y < H) tiles[idx(x, y)] = t;

			// tileset: gid -> objektum-osztály / alap-tulajdonságok
			var objFirst = 5;
			for (ts in (d.tilesets : Array<Dynamic>)) if ((ts.source : String).indexOf("objects") >= 0) objFirst = ts.firstgid;
			var tsj:Dynamic = Json.parse(File.getContent(haxe.io.Path.directory(file) + "/objects.tsj"));
			var tileClass = new Map<Int, String>(), tileImage = new Map<Int, String>(), tileProps = new Map<Int, Map<String, Dynamic>>();
			for (t in (tsj.tiles : Array<Dynamic>)) {
				var id:Int = t.id;
				tileClass.set(id, t.type != null ? t.type : Reflect.field(t, "class"));
				tileImage.set(id, t.image);
				var pm = new Map<String, Dynamic>();
				if (t.properties != null) for (p in (t.properties : Array<Dynamic>)) pm.set(p.name, p.value);
				tileProps.set(id, pm);
			}

			var props = new Map<String, Dynamic>();
			if (d.properties != null) for (p in (d.properties : Array<Dynamic>)) props.set(p.name, p.value);

			var objects:Array<Dynamic> = [];
			for (l in (d.layers : Array<Dynamic>)) {
				if (l.type == "tilelayer") {
					var data:Array<Int> = l.data;
					for (i in 0...data.length) {
						var g = data[i];
						if (g == 0) continue;
						if (l.name == "platforms") {
							if (tiles[i] == 0) tiles[i] = T_PLATFORM;
						} else if (g >= 1 && g <= 3) tiles[i] = g;
						else if (g == 4 && tiles[i] == 0) tiles[i] = T_PLATFORM;
					}
				} else if (l.type == "objectgroup") {
					for (o in (l.objects : Array<Dynamic>)) objects.push(o);
				}
			}

			var spawn = [2, 17];
			var enemies = [], parts = [], bdoors:Array<Dynamic> = [];
			var needed = 0;

			for (o in objects) {
				var cls:String = o.type != null && o.type != "" ? o.type : (Reflect.field(o, "class") != null ? Reflect.field(o, "class") : "");
				var p = new Map<String, Dynamic>();
				var img:String = null;
				if (o.gid != null) {
					var tid:Int = (o.gid : Int) - objFirst;
					if (cls == "" && tileClass.exists(tid)) cls = tileClass.get(tid);
					img = tileImage.get(tid);
					if (tileProps.exists(tid)) for (k => v in tileProps.get(tid)) p.set(k, v);
				}
				if (o.properties != null) for (pp in (o.properties : Array<Dynamic>)) p.set(pp.name, pp.value);
				var ox:Float = o.x, oy:Float = o.y, ow:Float = o.width, oh:Float = o.height;
				// a csempe-objektumoknál (gid) az y az alsó él
				var top = o.gid != null ? oy - oh : oy;
				var cx = Std.int((ox + ow / 2) / 16), cy = Std.int((top + oh / 2) / 16);
				var footY = Std.int((top + oh - 1) / 16);

				function placeItem(t:Int) {
					var y = cy;
					if (get(cx, y) != 0 && get(cx, y - 1) == 0) y--;
					if (get(cx, y) == 0) set(cx, y, t);
					return y;
				}

				switch cls {
					case "Spawn":
						spawn = [cx, footY];
					case "Gem":
						placeItem(T_GEM);
					case "Heart":
						placeItem(T_HEART);
					case "Battery":
						placeItem(T_BATTERY);
					case "Key":
						placeItem(T_KEY);
					case "Part":
						var label:String = p.get("label");
						var id = -1;
						if (label != null) {
							id = PART_LABELS.indexOf(label);
							if (id < 0 && PART_ALIASES.exists(label)) id = PART_ALIASES.get(label);
						}
						if (id < 0 && p.get("icon") != null) id = p.get("icon");
						if (id < 0 && img != null) {
							var r = ~/part(\d+)/;
							if (r.match(img)) id = Std.parseInt(r.matched(1));
						}
						if (id < 0) id = 0;
						var y = placeItem(T_PART);
						parts.push([cx, y, id]);
						needed++;
					case "Checkpoint":
						set(cx, footY, T_CHECKPOINT);
					case "Door":
						set(cx, footY, T_DOOR);
						set(cx, footY - 1, T_DOOR);
					case "BuildingDoor":
						set(cx, footY, T_BDOOR);
						set(cx, footY - 1, T_BDOOR);
						bdoors.push({x: cx, y: footY, room: p.get("room"), inside: p.get("inside") == true});
					case "Spike":
						var y = Std.int((top + oh - 1) / 16);
						var x0 = Std.int(ox / 16), x1 = Std.int((ox + ow - 1) / 16);
						for (x in x0...x1 + 1) if (get(x, y) == 0) set(x, y, T_SPIKE);
					case "Crumble":
						var y = Std.int(top / 16);
						var x0 = Std.int(ox / 16), x1 = Std.int((ox + ow - 1) / 16);
						for (x in x0...x1 + 1) if (get(x, y) == 0) set(x, y, T_CRUMBLE);
					case "Enemy":
						var kind:String = p.get("kind");
						var k = switch kind {
							case "FLYER": 1;
							case "CRAWLER": 2;
							case _: 0; // WALKER, HUNTER
						}
						enemies.push([cx, footY, k]);
					case _:
				}
			}

			// épület-ajtópárok: a kinti és a benti ajtó ugyanazzal a room azonosítóval
			var pairs = [];
			for (a in bdoors) for (b in bdoors) if (a != b && a.room == b.room && a.inside != b.inside) pairs.push([a.x, a.y, b.x, b.y]);

			// RLE, oszlopfolytonosan
			var start = map.length;
			var run = 0, cur = -1;
			function flush() {
				if (run > 0) map.push(((run - 1) << 4) | cur);
				run = 0;
			}
			for (x in 0...W) for (y in 0...H) {
				var t = tiles[idx(x, y)];
				if (t == cur && run < 16) run++; else {
					flush();
					cur = t;
					run = 1;
				}
			}
			flush();

			widths.push(W);
			mapStart.push(start);
			spawnX.push(spawn[0]);
			spawnY.push(spawn[1]);
			killRow.push(props.exists("killRow") ? props.get("killRow") : 54);
			names.push(props.exists("name") ? props.get("name") : "LEVEL");
			partsNeeded.push(needed);
			enStart.push(enX.length);
			for (e in enemies) {
				enX.push(e[0]);
				enY.push(e[1]);
				enKind.push(e[2]);
			}
			ptStart.push(ptX.length);
			for (pt in parts) {
				ptX.push(pt[0]);
				ptY.push(pt[1]);
				ptId.push(pt[2]);
			}
			bdStart.push(bdX.length);
			for (b in pairs) {
				bdX.push(b[0]);
				bdY.push(b[1]);
				bdTx.push(b[2]);
				bdTy.push(b[3]);
			}
			Sys.println('[LevelMacro] $file: ${W}x$H, ${map.length - start} bytes RLE, ${enemies.length} enemies, ${parts.length} parts, ${pairs.length} building doors');
		}
		enStart.push(enX.length);
		ptStart.push(ptX.length);
		bdStart.push(bdX.length);
		mapStart.push(map.length);

		function ints(name:String, vals:Array<Int>, u8:Bool) {
			var t = u8 ? macro :haxe64.Types.U8 : macro :Int;
			var e = {expr: EArrayDecl([for (v in vals) macro $v{v}]), pos: pos};
			fields.push({
				name: name,
				access: [APublic, AStatic, AFinal],
				kind: FVar(TPath({pack: [], name: "Array", params: [TPType(t)]}), e),
				pos: pos
			});
		}
		fields.push({name: "COUNT", access: [APublic, AStatic, AInline, AFinal], kind: FVar(macro :Int, macro $v{files.length}), pos: pos});
		ints("W", widths, false);
		ints("MAP_START", mapStart, false);
		ints("MAP", map, true);
		ints("SPAWN_X", spawnX, false);
		ints("SPAWN_Y", spawnY, false);
		ints("KILL_ROW", killRow, false);
		ints("PARTS_NEEDED", partsNeeded, true);
		ints("EN_START", enStart, false);
		ints("EN_X", enX.length > 0 ? enX : [0], false);
		ints("EN_Y", enY.length > 0 ? enY : [0], true);
		ints("EN_KIND", enKind.length > 0 ? enKind : [0], true);
		ints("PT_START", ptStart, false);
		ints("PT_X", ptX.length > 0 ? ptX : [0], false);
		ints("PT_Y", ptY.length > 0 ? ptY : [0], true);
		ints("PT_ID", ptId.length > 0 ? ptId : [0], true);
		ints("BD_START", bdStart, false);
		ints("BD_X", bdX.length > 0 ? bdX : [0], false);
		ints("BD_Y", bdY.length > 0 ? bdY : [0], true);
		ints("BD_TX", bdTx.length > 0 ? bdTx : [0], false);
		ints("BD_TY", bdTy.length > 0 ? bdTy : [0], true);
		fields.push({
			name: "NAME",
			access: [APublic, AStatic, AFinal],
			kind: FVar(macro :Array<String>, {expr: EArrayDecl([for (n in names) macro $v{n}]), pos: pos}),
			pos: pos
		});
		return fields;
	}
}
#end
