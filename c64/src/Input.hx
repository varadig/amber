import c64.*;
import haxe64.Types;

/**
	Bemenet: billentyűzet (A / D mozgás, W / SPACE ugrás, S le, E ajtó, K dash, J lövés)
	vagy joystick a 2-es porton (fel = ugrás, le = ajtó / leejtés, tűz = dash, le + tűz = lövés).
	Képkockánként egyszer olvassuk (`poll`), az élváltásokat is itt számoljuk.
**/
class Input {
	public static var left = false;
	public static var right = false;
	public static var jump = false;
	public static var down = false;
	public static var door = false;
	public static var dash = false;
	public static var shoot = false;

	public static var jumpPressed = false;
	public static var dashPressed = false;
	public static var shootPressed = false;
	public static var doorPressed = false;
	public static var anyPressed = false;

	static var prevJump = false;
	static var prevDash = false;
	static var prevShoot = false;
	static var prevDoor = false;
	static var prevAny = true;

	#if autoplay
	static var autoT:U16 = 0;
	#end

	public static function poll() {
		#if autoplay
		// fejnélküli teszt: jobbra fut, rendszeresen ugrik, néha dash
		autoT++;
		left = false;
		right = (autoT & 255) < 230;
		left = !right;
		jump = (autoT % 40) < 12;
		down = false;
		door = (autoT % 90) < 3;
		dash = (autoT % 70) < 2;
		shoot = false;
		jumpPressed = jump && !prevJump;
		dashPressed = dash && !prevDash;
		doorPressed = door && !prevDoor;
		shootPressed = false;
		anyPressed = autoT == 60;
		prevJump = jump;
		prevDash = dash;
		prevDoor = door;
		return;
		#end
		var j = Joy.read();
		var fire = (j & 16) != 0;
		var jdown = (j & 2) != 0;
		left = (j & 4) != 0 || Keyboard.isDown(Keyboard.A);
		right = (j & 8) != 0 || Keyboard.isDown(Keyboard.D);
		jump = (j & 1) != 0 || Keyboard.isDown(Keyboard.W) || Keyboard.isDown(Keyboard.SPACE);
		down = jdown || Keyboard.isDown(Keyboard.S);
		door = jdown || Keyboard.isDown(Keyboard.E);
		dash = (fire && !jdown) || Keyboard.isDown(Keyboard.K);
		shoot = (fire && jdown) || Keyboard.isDown(Keyboard.J);

		jumpPressed = jump && !prevJump;
		dashPressed = dash && !prevDash;
		shootPressed = shoot && !prevShoot;
		doorPressed = door && !prevDoor;
		var any = jump || fire || dash || shoot || Keyboard.isDown(Keyboard.RETURN);
		anyPressed = any && !prevAny;
		prevJump = jump;
		prevDash = dash;
		prevShoot = shoot;
		prevDoor = door;
		prevAny = any;
	}
}
