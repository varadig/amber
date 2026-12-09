import c64.*;
import haxe64.Types;

/**
	A hős (AMBER) mozgása, az eredeti Player.hx alapján, 50 Hz-es fixpontos lépésekkel.
	Egység: pozíció pixelben + 1/16 pixeles maradék, sebesség 1/16 pixel / képkocka.
	(Eredeti -> C64: GRAV 960 px/s² = 6, ugrás 332 px/s = 106, csupaszon 215 = 69, futás 118 = 38 / 78 = 25, esés max 360 = 115.)

	Az alkatrészek hatása: LEGS teljes ugrás + gyors futás, THRUSTER dash, CLAWS fal-kapaszkodás / fal-ugrás,
	BLASTER lövés, CHIP (CPU) nélkül késve reagáló ugrás, GEAR (SERVOS) nélkül alig irányítható a levegőben.
**/
class Hero {
	public static inline final W = 10;
	public static inline final HGT = 14;

	public static var x = 0;
	public static var y = 0;
	static var xs:U8 = 0;
	static var ys:U8 = 0;
	public static var vx = 0;
	public static var vy = 0;
	public static var face = 1;
	public static var onFloor = false;
	static var wasOnFloor = false;
	static var coyote:U8 = 0;
	static var buffer:U8 = 0;
	static var jumpDelay:U8 = 0;
	static var dropT:U8 = 0;
	public static var dashT:U8 = 0;
	static var dashesLeft:U8 = 0;
	static var wallL = false;
	static var wallR = false;
	static var clinging = false;
	static var lastWallJump = 0;
	static var wallLock:U8 = 0;
	public static var invuln:U8 = 0;
	public static var stun:U8 = 0;
	static var anim:U8 = 0;
	static var animT:U8 = 0;

	// lövedék
	public static var bulletOn = false;
	public static var bx = 0;
	public static var by = 0;
	static var bdir = 1;

	@:size(6) static var runCycle:Array<U8> = [1, 2, 3, 4, 10, 11];

	public static function place(tx:Int, footRow:Int) {
		x = tx * 16 + 3;
		y = footRow * 16 + 16 - HGT;
		xs = 0;
		ys = 0;
		vx = 0;
		vy = 0;
		dashT = 0;
		stun = 0;
		bulletOn = false;
	}

	static inline function jumpPower():Int {
		return Parts.has(Parts.LEGS) ? 106 : 69;
	}

	static inline function runSpeed():Int {
		return Parts.has(Parts.LEGS) ? 38 : 25;
	}

	// ------------------------------------------------------------------ ütközés

	static function solidAt(px:Int, py:Int):Bool {
		return World.solid(World.get(px >> 4, py >> 4));
	}

	/** Vízszintes mozgás `d` pixellel, falnál megáll. **/
	static function moveX(d:Int) {
		if (d == 0) return;
		var nx = x + d;
		var top = y >> 4;
		var bot = (y + HGT - 1) >> 4;
		if (d > 0) {
			var col = (nx + W - 1) >> 4;
			for (r in top...bot + 1) if (World.solid(World.get(col, r))) {
				nx = col * 16 - W;
				xs = 0;
				vx = 0;
				wallR = true;
				break;
			}
		} else {
			var col = nx >> 4;
			for (r in top...bot + 1) if (World.solid(World.get(col, r))) {
				nx = col * 16 + 16;
				xs = 0;
				vx = 0;
				wallL = true;
				break;
			}
		}
		x = nx;
	}

	/** Függőleges mozgás `d` pixellel: talaj / egyirányú platform felülről, plafon alulról. **/
	static function moveY(d:Int) {
		if (d == 0) return;
		var ny = y + d;
		var c0 = x >> 4;
		var c1 = (x + W - 1) >> 4;
		if (d > 0) {
			var oldBottom = y + HGT;
			var row = (ny + HGT - 1) >> 4;
			for (c in c0...c1 + 1) {
				var t = World.get(c, row);
				if (World.solid(t) || (World.platform(t) && dropT == 0 && oldBottom <= row * 16)) {
					ny = row * 16 - HGT;
					ys = 0;
					vy = 0;
					onFloor = true;
					if (t == World.T_CRUMBLE) Main.touchCrumble(c, row);
					break;
				}
			}
		} else {
			var row = ny >> 4;
			for (c in c0...c1 + 1) if (World.solid(World.get(c, row))) {
				ny = row * 16 + 16;
				ys = 0;
				vy = 0;
				break;
			}
		}
		y = ny;
	}

	// ------------------------------------------------------------------ frissítés

	public static function update() {
		if (invuln > 0) invuln--;
		if (dropT > 0) dropT--;
		if (wallLock > 0) wallLock--;

		if (onFloor) {
			if (!wasOnFloor && vy >= 0) Sfx.land();
			coyote = 5;
			dashesLeft = 1;
			lastWallJump = 0;
		} else if (coyote > 0) coyote--;
		wasOnFloor = onFloor;

		var dir = 0;
		if (stun == 0) {
			if (Input.left) dir = -1;
			if (Input.right) dir = 1;
		} else stun--;
		if (dir != 0 && !clinging) face = dir;

		// ugrás: puffer (6 képkocka); CPU nélkül 4 képkockával késve hat
		if (stun == 0 && Input.jumpPressed) {
			if (Parts.has(Parts.CHIP)) buffer = 6; else jumpDelay = 4;
		} else if (buffer > 0) buffer--;
		if (jumpDelay > 0) {
			jumpDelay--;
			if (jumpDelay == 0) buffer = 6;
		}

		// dash (THRUSTER)
		if (dashT > 0) {
			dashT--;
			vx = face * 96;
			vy = 0;
		} else if (Input.dashPressed && stun == 0 && Parts.has(Parts.THRUSTER) && dashesLeft > 0) {
			dashT = 8;
			dashesLeft--;
			vx = face * 96;
			vy = 0;
			Sfx.dash();
		}

		// lövés (BLASTER)
		if (Input.shootPressed && stun == 0 && Parts.has(Parts.BLASTER) && !bulletOn) {
			bulletOn = true;
			bx = face > 0 ? x + W : x - 8;
			by = y + 6;
			bdir = face;
			Sfx.shoot();
		}

		if (dashT == 0) {
			// vízszintes: a levegőben SERVOS nélkül lomhán
			var target = dir * runSpeed();
			var acc = onFloor ? 6 : (Parts.has(Parts.GEAR) ? 5 : 2);
			if (wallLock > 0) acc = 0;
			if (vx < target) {
				vx += acc;
				if (vx > target) vx = target;
			} else if (vx > target) {
				vx -= acc;
				if (vx < target) vx = target;
			}

			// fal-kapaszkodás (CLAWS)
			var touchingWall = !onFloor && ((wallL && dir < 0) || (wallR && dir > 0));
			var wallDir = wallL ? -1 : 1;
			clinging = Parts.has(Parts.CLAWS) && touchingWall && vy > -30;
			if (clinging) face = wallDir;

			// gravitáció: elengedett ugrásnál erősebb, a csúcson lebegés
			var g = 6;
			if (vy < 0 && !Input.jump) g = 16; else if (vy > -16 && vy < 16 && Input.jump) g = 3;
			vy += g;
			if (clinging && vy > 13) vy = 13;
			if (vy > 115) vy = 115;

			if (buffer > 0) {
				if (onFloor || coyote > 0) {
					if (Input.down && onPlatform()) {
						dropT = 10;
					} else {
						vy = -jumpPower();
						Sfx.jump();
					}
					buffer = 0;
					coyote = 0;
				} else if (clinging && lastWallJump != wallDir) {
					vy = -jumpPower() + 5;
					vx = -wallDir * 48;
					face = -wallDir;
					lastWallJump = wallDir;
					wallLock = 8;
					buffer = 0;
					Sfx.jump();
				}
			}
		}

		// mozgás (1/16 pixeles maradékkal)
		wallL = false;
		wallR = false;
		onFloor = false;
		var tx:Int = xs + vx;
		xs = tx & 15;
		moveX(tx >> 4);
		var ty:Int = ys + vy;
		ys = ty & 15;
		moveY(ty >> 4);
		if (onFloor) dashT = 0;

		updateBullet();
		animate(dir);
	}

	static function onPlatform():Bool {
		var row = (y + HGT) >> 4;
		return World.platform(World.get(x >> 4, row)) || World.platform(World.get((x + W - 1) >> 4, row));
	}

	static function updateBullet() {
		if (!bulletOn) return;
		bx += bdir * 5;
		if (solidAt(bx + 4, by) || bx < World.roomLeft() * 16 - 8 || bx > World.roomLeft() * 16 + 320) bulletOn = false;
	}

	/** Felpattanás ellenségre ugráskor (nyomva tartott ugrással magasabbra). **/
	public static function bounce() {
		vy = Input.jump ? -(jumpPower() * 92 >> 7) : -(jumpPower() * 62 >> 7) - 8;
		dashesLeft = 1;
	}

	/** Sérülés: visszalökés + rövid irányíthatatlanság + villogó sérthetetlenség. **/
	public static function knock(fromX:Int) {
		vx = fromX > x ? -40 : 40;
		vy = -50;
		stun = 10;
		invuln = 90;
		dashT = 0;
	}

	// ------------------------------------------------------------------ rajz

	static function animate(dir:Int) {
		if (stun > 0) anim = 9;
		else if (dashT > 0) anim = 8;
		else if (clinging) anim = 7;
		else if (!onFloor) anim = vy < 0 ? 5 : 6;
		else if (dir != 0) {
			animT++;
			if (animT >= 30) animT = 0;
			anim = runCycle[Std.int(animT / 5)];
		} else {
			anim = 0;
			animT = 0;
		}
	}

	public static function draw() {
		var base = Parts.has(Parts.LEGS) ? (face > 0 ? Gfx.HERO_LEGS_R : Gfx.HERO_LEGS_L) : (face > 0 ? Gfx.HERO_STUB_R : Gfx.HERO_STUB_L);
		Main.setSprite(0, base + anim, x - 7, y - 7);
		// sérülés után villog
		Sprite.enable(0, (invuln & 4) == 0);
		if (bulletOn) {
			Main.setSprite(1, Gfx.BULLET, bx - 8, by - 19);
			Sprite.enable(1, true);
		} else Sprite.enable(1, false);
	}
}
