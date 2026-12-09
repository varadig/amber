import c64.*;
import haxe64.Types;

/**
	Ellenségek: a jelenlegi szobában legfeljebb 6 (a 2-7. hardveres sprite).
	WALKER: őrjárat, a perem előtt megfordul, rálépve legyőzhető; FLYER: hullámzó repülés, rálépve legyőzhető;
	CRAWLER: tüskés, rá nem lehet ugrani (csak dash / lövés győzi le).
	A legyőzött ellenség a pálya végéig halott marad (`dead` bitek); a szobából kilépve a többi visszaáll a helyére.
**/
class Enemies {
	public static inline final MAX = 6;
	public static inline final WALKER = 0;
	public static inline final FLYER = 1;
	public static inline final CRAWLER = 2;
	static inline final EW = 12;
	static inline final EH = 10;

	@:size(6) static var ex:Array<Int>;
	@:size(6) static var ey:Array<Int>;
	@:size(6) static var baseY:Array<Int>;
	@:size(6) static var exs:Array<U8>;
	@:size(6) static var dir:Array<I8>;
	@:size(6) static var kind:Array<U8>;
	@:size(6) static var state:Array<U8>; // 0 nincs, 1 él, 2+ haldoklik (visszaszámol)
	@:size(6) static var src:Array<U8>; // index a pálya ellenséglistájában
	@:size(6) static var phase:Array<U8>;

	/** Pályánként legfeljebb 64 ellenség halott-bitje. **/
	@:size(8) static var dead:Array<U8>;

	@:size(16) static var wave:Array<I8> = [0, 3, 6, 7, 8, 7, 6, 3, 0, -3, -6, -7, -8, -7, -6, -3];

	public static function resetLevel() {
		for (i in 0...8) dead[i] = 0;
		clear();
	}

	public static function clear() {
		for (i in 0...MAX) {
			state[i] = 0;
			Sprite.enable(i + 2, false);
		}
	}

	/** A szobába lépéskor: a szobán belüli élő ellenségek elhelyezése. **/
	public static function spawnRoom() {
		clear();
		var lv = World.level;
		var i = Levels.EN_START[lv];
		var e = Levels.EN_START[lv + 1];
		var left = World.roomLeft();
		var top = World.roomTop();
		var slot = 0;
		var n = 0;
		while (i < e && slot < MAX) {
			var tx = Levels.EN_X[i];
			var ty:Int = Levels.EN_Y[i];
			if ((dead[n >> 3] & (1 << (n & 7))) == 0 && tx >= left && tx < left + World.ROOM_W && ty >= top && ty < top + World.ROOM_H) {
				ex[slot] = tx * 16 + 2;
				ey[slot] = ty * 16 + 16 - EH;
				baseY[slot] = ey[slot];
				exs[slot] = 0;
				dir[slot] = (n & 1) == 0 ? -1 : 1;
				kind[slot] = Levels.EN_KIND[i];
				state[slot] = 1;
				src[slot] = n;
				phase[slot] = n * 5;
				slot++;
			}
			i++;
			n++;
		}
	}

	static function kill(i:Int) {
		state[i] = 25;
		var n = src[i];
		dead[n >> 3] = dead[n >> 3] | (1 << (n & 7));
	}

	public static function update() {
		for (i in 0...MAX) {
			var s = state[i];
			if (s == 0) continue;
			if (s > 1) {
				// haldoklik: a lelapult kép látszik, aztán eltűnik
				state[i] = s - 1;
				if (s - 1 == 1) {
					state[i] = 0;
					Sprite.enable(i + 2, false);
				}
				continue;
			}
			move(i);
			collide(i);
		}
	}

	static function move(i:Int) {
		var k = kind[i];
		var speed = k == CRAWLER ? 7 : 11;
		var t:Int = exs[i] + dir[i] * speed;
		exs[i] = t & 15;
		var d = t >> 4;
		if (d == 0) return;
		var nx = ex[i] + d;
		var ahead = dir[i] > 0 ? (nx + EW - 1) >> 4 : nx >> 4;
		var row = (ey[i] + EH - 1) >> 4;
		var turn = World.solid(World.get(ahead, row)) || World.get(ahead, row) == World.T_SPIKE;
		if (k != FLYER) {
			// a perem előtt megfordul
			var below = World.get(ahead, row + 1);
			if (!World.solid(below) && !World.platform(below)) turn = true;
		} else {
			phase[i] = phase[i] + 1;
			ey[i] = baseY[i] + wave[(phase[i] >> 2) & 15];
		}
		// a szoba szélén is visszafordul (különben átmenne a szomszéd szobába)
		var left = World.roomLeft() * 16;
		if (nx < left || nx + EW > left + 320) turn = true;
		if (turn) dir[i] = -dir[i]; else ex[i] = nx;
	}

	static inline function overlap(ax:Int, ay:Int, aw:Int, ah:Int, bx:Int, by:Int, bw:Int, bh:Int):Bool {
		return ax < bx + bw && bx < ax + aw && ay < by + bh && by < ay + ah;
	}

	static function collide(i:Int) {
		var x = ex[i], y = ey[i];
		// lövedék
		if (Hero.bulletOn && overlap(Hero.bx, Hero.by, 8, 2, x, y, EW, EH)) {
			Hero.bulletOn = false;
			kill(i);
			Sfx.boom();
			Main.addScore(50);
			return;
		}
		if (!overlap(Hero.x, Hero.y, Hero.W, Hero.HGT, x, y, EW, EH)) return;
		if (Hero.dashT > 0) {
			kill(i);
			Sfx.boom();
			Main.addScore(50);
			return;
		}
		// rálépés: esés közben, a talp az ellenség felső részén
		if (kind[i] != CRAWLER && Hero.vy > 0 && Hero.y + Hero.HGT - y < 8) {
			kill(i);
			Hero.bounce();
			Sfx.stomp();
			Main.addScore(25);
			return;
		}
		if (Hero.invuln == 0) Main.hurt(x);
	}

	public static function draw() {
		for (i in 0...MAX) {
			var s = state[i];
			if (s == 0) continue;
			var k = kind[i];
			var f = 0;
			var yo = 11;
			if (k == WALKER) f = s > 1 ? Gfx.WALKER_DEAD : Gfx.WALKER + ((ex[i] >> 2) & 1);
			else if (k == FLYER) {
				f = Gfx.FLYER + ((phase[i] >> 3) & 1);
				yo = 13;
			} else f = Gfx.CRAWLER + ((ex[i] >> 2) & 1);
			if (s > 1 && k != WALKER) f = Gfx.SPARK;
			Main.setSprite(i + 2, f, ex[i] - 5, ey[i] - yo);
			Sprite.enable(i + 2, true);
		}
	}
}
