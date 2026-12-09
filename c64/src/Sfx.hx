import c64.*;
import haxe64.Types;

/**
	Hangeffektek a SID-en: 0. hang = dallamos effektek (ugrás, felvétel), 1. hang = zaj (sérülés, robbanás).
	Az effekt képkockánként lép (`update`): frekvencia-csúszás + időzített kapu-elengedés.
	APU nélkül halkabb (mint az eredetiben a "digitális romlás").
**/
class Sfx {
	static var t0:U8 = 0;
	static var f0:Int = 0;
	static var df0:Int = 0;
	static var w0:U8 = 0;
	static var t1:U8 = 0;

	public static function init() {
		Sid.volume(15);
		Sid.setPulseWidth(0, 0x0800);
		Sid.setEnvelope(0, 0, 8, 6, 4);
		Sid.setEnvelope(1, 0, 9, 0, 6);
	}

	public static function volume(v:Int) {
		Sid.volume(v);
	}

	static function tone(freq:Int, slide:Int, frames:Int, wave:Int) {
		f0 = freq;
		df0 = slide;
		t0 = frames;
		w0 = wave;
		Sid.setFreq(0, freq);
		Sid.noteOff(0, wave);
		Sid.noteOn(0, wave);
	}

	public static function jump() tone(0x0C00, 0x0180, 6, Sid.PULSE);

	public static function land() tone(0x0500, -0x0080, 3, Sid.TRIANGLE);

	public static function atom() tone(0x3000, 0x0400, 5, Sid.TRIANGLE);

	public static function battery() tone(0x1800, 0x0300, 12, Sid.SAW);

	public static function part() tone(0x1000, 0x0200, 30, Sid.SAW);

	public static function key() tone(0x2400, 0x0600, 10, Sid.TRIANGLE);

	public static function dash() tone(0x2000, -0x0300, 8, Sid.SAW);

	public static function shoot() tone(0x2800, -0x0500, 5, Sid.PULSE);

	public static function stomp() tone(0x1400, -0x0200, 6, Sid.TRIANGLE);

	public static function door() tone(0x0800, 0x0100, 25, Sid.PULSE);

	public static function checkpoint() tone(0x1A00, 0x0300, 14, Sid.TRIANGLE);

	public static function noise(freq:Int, frames:Int) {
		t1 = frames;
		Sid.setFreq(1, freq);
		Sid.noteOff(1, Sid.NOISE);
		Sid.noteOn(1, Sid.NOISE);
	}

	public static function hurt() noise(0x0A00, 10);

	public static function boom() noise(0x0400, 18);

	public static function update() {
		if (t0 > 0) {
			t0--;
			f0 += df0;
			if (f0 < 0x0100) f0 = 0x0100;
			Sid.setFreq(0, f0);
			if (t0 == 0) Sid.noteOff(0, w0);
		}
		if (t1 > 0) {
			t1--;
			if (t1 == 0) Sid.noteOff(1, Sid.NOISE);
		}
	}
}
