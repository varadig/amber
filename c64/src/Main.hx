import c64.*;
import haxe64.Types;

/**
	ÄMBER 64: az Amber C64-es változata, Haxe-ban (haxe64 fordító).

	Kompromisszumok az eredetihez képest: flip-screen (szobánként vált, nincs görgetés), egy robot (nincsenek társak),
	nincsenek kapuk / ládák / mini-játékok (a kapuk nyitva), a látás (GPU) csak a kép tompaságát változtatja,
	a zene helyett csak hangeffektek, az első két pálya.

	Memória: a VIC a 3. bankban ($C000-$FFFF): képernyő $C000, karakterkészlet $D000 (az I/O alatti RAM), sprite-ok $E000.
**/
enum GameState {
	Title;
	Play;
	Clear;
	Over;
	End;
}

class Main {
	static inline final SCREEN = 0xC000;
	static inline final CHARSET = 0xD000;
	static inline final SPRITES = 0xE000;
	static inline final SPRITE_PTR = 0xC3F8;
	static inline final HUD_ROW = 24;

	static var state:GameState = Title;
	static var frame:U16 = 0;
	static var score = 0;
	static var hasKey = false;
	static var partsGot:U8 = 0;
	static var partsNeeded:U8 = 0;
	static var cpX = 0;
	static var cpY = 0;
	static var inBuilding = false;
	static var levelStartBattery = 0;
	static var doorOpen = false;
	static var stateT:U16 = 0;
	static var hudDirty = true;
	static var msgT:U16 = 0;
	static var msgA:String = "";
	static var msgB:String = "";
	static var flashT:U8 = 0;
	static var vision = false;

	// leszakadó hidak (legfeljebb 4 egyszerre)
	@:size(4) static var crX:Array<Int>;
	@:size(4) static var crY:Array<U8>;
	@:size(4) static var crT:Array<U8>; // 0 szabad; 1..40 repedezik; 41..200 leesett (vissza fog jönni)

	static function main() {
		initHardware();
		World.init();
		Sfx.init();
		showTitle();
		while (true) {
			Vic.waitFrame();
			frame++;
			Input.poll();
			Sfx.update();
			switch state {
				case Title:
					animateTitle();
					if (Input.anyPressed) newGame();
				case Play:
					updatePlay();
				case Clear:
					stateT--;
					if (stateT == 0) {
						if (World.level + 1 < Levels.COUNT) startLevel(World.level + 1); else showEnd();
					}
				case Over, End:
					stateT++;
					if (stateT > 50 && Input.anyPressed) showTitle();
			}
		}
	}

	// ------------------------------------------------------------------ hardver

	static function initHardware() {
		Vic.border = Color.BLACK;
		Vic.background = Color.BLACK;
		Vic.spriteEnable = 0;
		// betűk a karakter-ROM-ból (0-63), utánuk a konvertált csempék és HUD-ikonok
		Mem.copyCharRom(CHARSET, 0, 512);
		Mem.copyUnderIO(CHARSET + 64 * 8, Gfx.CHARS, Gfx.CHAR_COUNT * 8);
		Mem.copy(SPRITES, Gfx.SPRITES, Gfx.SPRITE_COUNT * 64);
		// VIC: 3. bank, képernyő $C000, karakterek $D000, multicolor karakterek
		Mem.poke(0xDD00, Mem.peek(0xDD00) & 0xFC);
		Vic.memorySetup = 0x04; // képernyő +$0000, karakterek +$1000 (2 KB-os egységek: 2 << 1)
		Screen.setBase(SCREEN);
		// sprite-ok: multicolor, barna / sárga közös színek, narancs saját szín (borostyán)
		Vic.spriteMulticolor = 0xFF;
		Vic.spriteMulticolor0 = Color.BROWN;
		Vic.spriteMulticolor1 = Color.YELLOW;
		for (i in 0...8) Sprite.setColor(i, Color.ORANGE);
		Sprite.setColor(1, Color.YELLOW);
	}

	/** Sprite elhelyezése pálya-koordinátán (a jelenlegi szobához képest); a képen kívül elrejtve. **/
	public static function setSprite(n:Int, frameIdx:Int, wx:Int, wy:Int) {
		Mem.poke(SPRITE_PTR + n, 128 + frameIdx);
		var sx = 24 + wx - World.roomLeft() * 16;
		var sy = 50 + wy - World.roomTop() * 16;
		if (sx < 0 || sx > 343 || sy < 0 || sy > 249) {
			sx = 0;
			sy = 0;
		}
		Sprite.setPos(n, sx, sy);
	}

	// ------------------------------------------------------------------ képernyők

	static function textScreen() {
		Vic.spriteEnable = 0;
		Vic.control2 = Vic.control2 & 0xEF; // szöveges képernyő: hires karakterek, minden szín használható
		Screen.setTextColor(Color.YELLOW);
		Screen.clear();
		Vic.background1 = Color.BROWN;
		Vic.background2 = Color.ORANGE;
	}

	static function showTitle() {
		state = Title;
		stateT = 0;
		textScreen();
		Screen.setTextColor(Color.YELLOW);
		Screen.print(16, 4, "A M B E R");
		Screen.put(16, 3, 58, Color.YELLOW); // umlaut pontok az A felett
		Screen.setTextColor(Color.ORANGE);
		Screen.print(15, 6, "COMMODORE 64");
		Screen.setTextColor(Color.BROWN);
		Screen.print(11, 7, "WRITTEN IN HAXE (HAXE64)");
		Screen.setTextColor(Color.YELLOW);
		Screen.print(4, 14, "A / D  MOVE     W / SPACE  JUMP");
		Screen.print(4, 15, "K      DASH     J          SHOOT");
		Screen.print(4, 16, "E      DOOR     S + JUMP   DROP");
		Screen.setTextColor(Color.ORANGE);
		Screen.print(4, 18, "JOYSTICK 2:  UP JUMP   FIRE DASH");
		Screen.print(4, 19, "DOWN DOOR    DOWN + FIRE SHOOT");
		Screen.setTextColor(Color.YELLOW);
		Screen.print(11, 23, "PRESS FIRE OR SPACE");
		// a robot a címképernyőn (dupla méretben)
		Vic.spriteExpandX = 1;
		Vic.spriteExpandY = 1;
		Mem.poke(SPRITE_PTR, 128 + Gfx.HERO_LEGS_R);
		Sprite.setPos(0, 172 - 12, 50 + 52);
		Sprite.enable(0, true);
	}

	static function animateTitle() {
		var f = Std.int((frame & 63) / 8);
		var anim = f < 6 ? f + 1 : 0;
		if (anim == 5) anim = 10;
		if (anim == 6) anim = 11;
		Mem.poke(SPRITE_PTR, 128 + Gfx.HERO_LEGS_R + anim);
	}

	static function newGame() {
		Vic.spriteExpandX = 0;
		Vic.spriteExpandY = 0;
		Parts.reset();
		score = 0;
		startLevel(0);
	}

	static function showEnd() {
		state = End;
		stateT = 0;
		textScreen();
		Screen.print(12, 6, "SYSTEMS ASSEMBLED");
		Screen.setTextColor(Color.ORANGE);
		Screen.print(4, 9, "AMBER IS WHOLE AGAIN - BUT THE");
		Screen.print(4, 10, "MACHINE CITY STILL HIDES HER FRIENDS.");
		Screen.setTextColor(Color.YELLOW);
		Screen.print(12, 13, "TO BE CONTINUED...");
		Screen.print(13, 16, "ATOMS");
		Screen.printNum(20, 16, Parts.atoms, 4);
		Screen.print(13, 17, "SCORE");
		Screen.printNum(20, 17, score, 5);
		Screen.print(11, 22, "THANKS FOR PLAYING!");
	}

	static function gameOver() {
		state = Over;
		stateT = 0;
		textScreen();
		Screen.print(15, 10, "GAME OVER");
		Screen.setTextColor(Color.ORANGE);
		Screen.print(11, 13, "SIGNAL LOST: NO LIVES");
		Screen.setTextColor(Color.YELLOW);
		Screen.print(11, 22, "PRESS FIRE OR SPACE");
	}

	// ------------------------------------------------------------------ pálya

	static function startLevel(lv:Int) {
		state = Play;
		Vic.control2 = Vic.control2 | 0x10; // játéktér: multicolor karakterek (a HUD sora hires: szín < 8)
		Screen.setTextColor(Color.YELLOW);
		Screen.clear();
		World.load(lv);
		Parts.commit();
		if (Parts.battery < 6000) Parts.battery = 6000;
		levelStartBattery = Parts.battery;
		if (lv > 0 && Parts.lives < 5) Parts.lives++;
		hasKey = false;
		partsGot = 0;
		partsNeeded = Levels.PARTS_NEEDED[lv];
		inBuilding = false;
		doorOpen = false;
		setDoorChars(false);
		for (i in 0...4) crT[i] = 0;
		cpX = Levels.SPAWN_X[lv];
		cpY = Levels.SPAWN_Y[lv];
		Enemies.resetLevel();
		Hero.place(cpX, cpY);
		Hero.face = 1;
		World.y0 = cpY - 8;
		vision = !Parts.has(Parts.VISOR);
		enterRoom();
		message("LEVEL", Levels.NAME[lv], 150);
		Sfx.volume(Parts.has(Parts.AUDIO) ? 15 : 8);
	}

	static function enterRoom() {
		World.roomX = World.roomOfX(Hero.x + 5);
		World.roomY = World.roomOfY(Hero.y + 7);
		Vic.spriteEnable = 0;
		var v = Parts.has(Parts.VISOR);
		if (v != vision) {
			vision = v;
			World.setVision(v);
		}
		World.drawRoom();
		Enemies.spawnRoom();
		Hero.bulletOn = false;
		hudDirty = true;
	}

	static function updatePlay() {
		#if rastertime
		Vic.border = Color.WHITE;
		#end
		Hero.update();
		// szobaváltás
		if (World.roomOfX(Hero.x + 5) != World.roomX || World.roomOfY(Hero.y + 7) != World.roomY) enterRoom();
		Enemies.update();
		checkTiles();
		updateCrumbles();
		updateBattery();
		checkFall();
		if ((frame & 15) == 0) animateAtoms();
		if (flashT > 0) {
			flashT--;
			if (flashT == 0) Vic.border = Color.BLACK;
		}
		if (state != Play) return;
		Hero.draw();
		Enemies.draw();
		drawHud();
		#if rastertime
		Vic.border = Color.BLACK;
		#end
	}

	static function updateBattery() {
		// ~0,7 % / mp (CORE-ral 0,6)
		var drain = 1;
		var m = frame % 5;
		if (Parts.has(Parts.CORE)) {
			if (m == 0) drain++;
		} else if (m < 2) drain++;
		Parts.battery -= drain;
		if ((frame & 63) == 0) hudDirty = true;
		if (Parts.battery <= 0) loseLife();
	}

	static function checkFall() {
		if (inBuilding) return;
		if ((Hero.y >> 4) > Levels.KILL_ROW[World.level]) {
			Parts.battery -= Parts.hitCost() + 500;
			Sfx.hurt();
			flash(Color.RED);
			if (Parts.battery <= 0) loseLife(); else respawn();
		}
	}

	public static function hurt(fromX:Int) {
		Parts.battery -= Parts.hitCost();
		Hero.knock(fromX);
		Sfx.hurt();
		flash(Color.RED);
		hudDirty = true;
		if (Parts.battery <= 0) loseLife();
	}

	static function loseLife() {
		Parts.lives--;
		if (Parts.lives == 0) {
			gameOver();
			return;
		}
		Parts.battery = levelStartBattery;
		message("BATTERY EMPTY", "REBOOT AT CHECKPOINT", 120);
		respawn();
	}

	static function respawn() {
		Hero.place(cpX, cpY);
		inBuilding = cpY > Levels.KILL_ROW[World.level];
		World.y0 = inBuilding ? cpY - 10 : Levels.SPAWN_Y[World.level] - 8;
		enterRoom();
	}

	static function flash(c:Int) {
		Vic.border = c;
		flashT = 6;
	}

	public static function addScore(n:Int) {
		score += n;
	}

	// ------------------------------------------------------------------ csempék a hős alatt

	static function checkTiles() {
		var c0 = Hero.x >> 4, c1 = (Hero.x + Hero.W - 1) >> 4;
		var r0 = Hero.y >> 4, r1 = (Hero.y + Hero.HGT - 1) >> 4;
		for (r in r0...r1 + 1) for (c in c0...c1 + 1) {
			var t = World.get(c, r);
			switch t {
				case World.T_ATOM:
					World.set(c, r, World.T_EMPTY);
					Parts.atoms++;
					Parts.battery += 300;
					if (Parts.battery > 10000) Parts.battery = 10000;
					score += 10;
					Sfx.atom();
					hudDirty = true;
				case World.T_HEART, World.T_BATTERY:
					World.set(c, r, World.T_EMPTY);
					Parts.battery += 3500;
					if (Parts.battery > 10000) Parts.battery = 10000;
					Sfx.battery();
					message("BATTERY PACK", "+35%", 80);
				case World.T_KEY:
					World.set(c, r, World.T_EMPTY);
					hasKey = true;
					Sfx.key();
					message("KEY FOUND", "", 80);
					checkDoor();
				case World.T_PART:
					var id = World.partAt(c, r);
					World.set(c, r, World.T_EMPTY);
					Parts.add(id);
					partsGot++;
					score += 250;
					Sfx.part();
					flash(Color.YELLOW);
					message(Parts.NAMES[id], Parts.INFO[id], 200);
					if (id == Parts.VISOR) {
						vision = true;
						World.setVision(true);
					}
					if (id == Parts.AUDIO) Sfx.volume(15);
					checkDoor();
				case World.T_CHECKPOINT:
					World.set(c, r, World.T_CHECKPOINT_ON);
					cpX = c;
					cpY = r;
					Sfx.checkpoint();
					message("CHECKPOINT", "", 60);
				case World.T_SPIKE:
					if (Hero.y + Hero.HGT > r * 16 + 9 && Hero.invuln == 0) hurt(Hero.x + (Hero.face > 0 ? 8 : -8));
				case World.T_DOOR:
					if (doorOpen) {
						levelClear();
						return;
					}
					if (msgT == 0) {
						if (partsGot < partsNeeded) message("DOOR LOCKED", "FIND ALL PARTS", 90); else message("DOOR LOCKED", "FIND THE KEY", 90);
					}
				case World.T_BDOOR:
					if (Input.doorPressed) {
						useBuildingDoor(c, World.get(c, r + 1) == World.T_BDOOR ? r + 1 : r);
						return;
					}
					if (msgT == 0) message("E / DOWN", "ENTER", 40);
				case _:
			}
		}
	}

	static function useBuildingDoor(tx:Int, ty:Int) {
		var lv = World.level;
		var i = Levels.BD_START[lv];
		var e = Levels.BD_START[lv + 1];
		while (i < e) {
			if (Levels.BD_X[i] == tx && Levels.BD_Y[i] == ty) {
				var dx = Levels.BD_TX[i];
				var dy:Int = Levels.BD_TY[i];
				Hero.place(dx, dy);
				inBuilding = dy > Levels.KILL_ROW[lv];
				World.y0 = inBuilding ? dy - 10 : Levels.SPAWN_Y[lv] - 8;
				Sfx.door();
				enterRoom();
				return;
			}
			i++;
		}
	}

	static function checkDoor() {
		if (!doorOpen && hasKey && partsGot >= partsNeeded) {
			doorOpen = true;
			setDoorChars(true);
			Sfx.door();
			message("EXIT DOOR OPEN", "", 120);
		}
	}

	static function setDoorChars(open:Bool) {
		var dest = CHARSET + Gfx.CH_DOOR * 8;
		if (open) Mem.copyUnderIO(dest, Gfx.DOOR_OPEN, 64);
		else untyped __c__("h64_copy_under_io((uint16_t)({0}), Gfx_CHARS + ({1}), 64)", dest, (Gfx.CH_DOOR - 64) * 8);
	}

	static function animateAtoms() {
		var dest = CHARSET + Gfx.CH_ATOM * 8;
		if ((frame & 16) != 0) Mem.copyUnderIO(dest, Gfx.ATOM_B, 32); else Mem.copyUnderIO(dest, Gfx.ATOM_A, 32);
	}

	static function levelClear() {
		state = Clear;
		stateT = 100;
		score += 1000;
		Vic.spriteEnable = 0;
		Sfx.part();
		message("LEVEL CLEAR", "", 100);
		drawHud();
	}

	// ------------------------------------------------------------------ leszakadó híd

	public static function touchCrumble(c:Int, r:Int) {
		for (i in 0...4) if (crT[i] > 0 && crX[i] == c && crY[i] == r) return;
		for (i in 0...4) if (crT[i] == 0) {
			crX[i] = c;
			crY[i] = r;
			crT[i] = 1;
			return;
		}
	}

	static function updateCrumbles() {
		for (i in 0...4) {
			var t = crT[i];
			if (t == 0) continue;
			t++;
			if (t == 30) {
				World.set(crX[i], crY[i], World.T_EMPTY);
				Sfx.noise(0x0300, 8);
			}
			if (t == 200) {
				if (World.get(crX[i], crY[i]) == World.T_EMPTY) World.set(crX[i], crY[i], World.T_CRUMBLE);
				t = 0;
			}
			crT[i] = t;
		}
	}

	// ------------------------------------------------------------------ HUD (24. sor)

	static function message(a:String, b:String, frames:Int) {
		msgA = a;
		msgB = b;
		msgT = frames;
		hudDirty = true;
	}

	static function drawHud() {
		if (msgT > 0) {
			msgT--;
			if (msgT == 0) hudDirty = true;
		}
		if (!hudDirty) return;
		hudDirty = false;
		Mem.fill(SCREEN + HUD_ROW * 40, 40, 32);
		Mem.fill(0xD800 + HUD_ROW * 40, 40, Color.YELLOW);
		if (msgT > 0) {
			Screen.setTextColor(Color.YELLOW);
			Screen.print(1, HUD_ROW, msgA);
			Screen.setTextColor(Color.RED);
			Screen.print(2 + msgA.length, HUD_ROW, msgB);
			return;
		}
		// akku: ikon + 10 cella
		var cells = Std.int((Parts.battery + 999) / 1000);
		Screen.put(0, HUD_ROW, Gfx.CH_HUD_BATT, Color.YELLOW);
		for (i in 0...10) {
			if (i < cells) Screen.put(1 + i, HUD_ROW, Gfx.CH_HUD_CELL, cells <= 2 ? Color.RED : Color.YELLOW);
			else Screen.put(1 + i, HUD_ROW, Gfx.CH_HUD_CELL_EMPTY, Color.RED);
		}
		// életek
		Screen.put(13, HUD_ROW, Gfx.CH_HUD_LIFE, Color.YELLOW);
		Screen.setTextColor(Color.YELLOW);
		Screen.printNum(14, HUD_ROW, Parts.lives, 1);
		// atomok
		Screen.put(17, HUD_ROW, Gfx.CH_HUD_ATOM, Color.YELLOW);
		Screen.printNum(18, HUD_ROW, Parts.atoms, 3);
		// kulcs
		if (hasKey) Screen.put(23, HUD_ROW, Gfx.CH_HUD_KEY, Color.YELLOW);
		// alkatrészek: foglalatok
		Screen.setTextColor(Color.YELLOW);
		Screen.print(26, HUD_ROW, "PARTS");
		for (i in 0...partsNeeded) Screen.put(32 + i, HUD_ROW, i < partsGot ? Gfx.CH_HUD_SLOT_FULL : Gfx.CH_HUD_SLOT, Color.YELLOW);
	}
}
